# Storm thunder audibility fix

> Historical original Ocean reference (pre-cleanup). Later V1.2-only setup is [README](../README.md); any listed legacy asset paths and deployment commands belong to the preserved previous commit, not the active game. Title media provenance remains relevant only where used.


Scope: `src/storm/StormAudio.luau` (plus asset verification). `StormLightningClient.luau`,
`StormLightningData.luau`, `StormWeather.luau` were not modified.

## Evidence gathered

- `assets/audio/final/thunder_*.wav` are valid 44.1 kHz mono 16-bit PCM:
  duration 6.2–16.0 s, peak 0.708–0.891, RMS 0.069–0.127 (not silent / not clipped).
- `_asset_ids_audio.json` and `src/shared/StormAudioAssetOverrides.luau` match. Open Cloud
  `GET /assets/v1/assets/<id>` for all seven override ids
  (`103516960482192`, `135934763853991`, `91379128775848`, `100894652962105`,
  `129822760772205`, `110461749787332`, `129960995906866`) returns `assetType: Audio`,
  `moderationState: Approved`. Synth fallback ids (`84198463508203`, `134514352078486`,
  `92779888263479`, `78826967648300`) are also `Audio` / `Approved`.
  -> Thunder asset ids/moderation were **not** the cause; no override changes were needed.
- `StormLightningClient` passes the correct `playThunder` spec
  (`category`, `delay = remaining`, `position`, `intensity`, `seed`, `eventId`); no client
  call change is required.

## Root causes in `StormAudio.luau`

1. **Thunder was routed through the spatial AudioEmitter/AudioListener graph and that path
   was silent.** Whenever any `AudioListener` existed (or one was created under the camera),
   `playThunder` played to pooled `AudioPlayer -> AudioEmitter` slots. That path is fragile:
   - `_findExistingListener()` adopted any `AudioListener` found on the camera or in
     `SoundService` without checking that it was wired to an `AudioDeviceOutput`. Roblox
     docs: an `AudioListener` only hears emitters when its parent is a Camera / Attachment /
     PVInstance, and it only outputs if wired; SoundService-parented or unwired listeners hear
     nothing.
   - `makeWire` set `SourceInstance`/`TargetInstance` before parenting the `Wire` and never
     checked `Wire.Connected`; a disconnected wire is silent with no error.
   - `_wireThunderToEmitter` returned early on a cached target and did not re-validate the
     listener, so a destroyed/replaced listener left thunder routed to emitters nobody heard.
   Beds kept playing because they were wired directly 2D to the bed bus -> output; thunder was
   the only layer dependent on the listener graph.
2. **`fire()` could skip `Play()` entirely.** `player:Stop()`, `TimePosition = 0` and `Play()`
   were in the same `pcall`; if `TimePosition` threw (or anything before `Play()` errored) the
   error was swallowed and `Play()` never ran. This is consistent with the earlier runtime
   snapshot of 14 AudioPlayers with only the ~8 bed/gust players playing and all 6 thunder
   slots stopped.
3. **No asset readiness / fallback handling.** `player.Asset` was assigned at schedule time
   with no `AutoLoad` guarantee, no check that `Asset` assignment succeeded, no retry when
   `Play()` was issued before the stream was ready, and no runtime fallback to the built-in
   synth id if an override asset failed to load. `slot.assetId` was also cached even if the
   `Asset` assignment errored.
4. **Minor hardening gaps:** rate limit was 10 schedules / 10 s (server ceiling is 48/min plus
   cluster bursts) and could drop clustered strikes; delay clamp was 16 s vs client's 15 s;
   pending duck entries were never removed if a slot was rescheduled/aborted, and `stop()`
   did not reset `_currentDuck` / `_duckUntil` / `_duckDepth`, leaving the bed bus ducked
   until the next tick/restart. Master/duck faders were also only applied at the next 8 Hz tick.

## Fix implemented (`src/storm/StormAudio.luau`)

- **Thunder is now always 2D, independent of any AudioListener/AudioEmitter.** Modern rig:
  each thunder `AudioPlayer` -> `Wire` -> dedicated `ThunderBus` `AudioFader`
  (`masterVolume * 1.25`, e.g. 0.85 at master 0.68) -> `AudioDeviceOutput`. If the fader cannot
  be wired, players are wired directly to `AudioDeviceOutput` with master folded into their
  volume (`"2d-direct"`). The AudioListener adoption/ownership code, `StormAudioEmitters`
  folder/parts and `AudioEmitter` slots were removed. Legacy fallback stays 2D (`Sound` +
  `SoundGroup`).
- **Wiring hardened.** `makeWire` sets `SourceName = "Output"`, `TargetName = "Input"`, parents
  the `Wire` before assigning `SourceInstance`/`TargetInstance`, and verifies
  `Wire.Connected ~= false`; a failed wire returns nil so the constructor falls back to legacy
  instead of running a silent modern graph.
- **Playback hardened.** `Play()` is in its own `pcall`, separate from `Stop()` and
  `TimePosition = 0`. Thunder players get `AutoLoad = true`. `playThunder` assigns
  `player.Asset` immediately at schedule time (so it loads during the 0–15 s delay),
  keeps the slot `assetId` only on successful assignment, and a per-slot generation `token`
  prevents a rescheduled slot's old `task.delay` from firing the wrong strike.
  `_verifyThunderPlay` polls `IsPlaying` (8 × 0.12 s), retries `Play()`, and if the override
  asset still never plays marks that id invalid, rewrites that semantic key to its synth id
  and replays it. `start()` also preloads/validates thunder ids via a temporary `Sound` probe
  and demotes `Failure` assets to synth fallbacks.
- **Gain staging.** Thunder category bases are close 1.0 / mid 0.90 / distant 0.82, intensity
  scale `0.80 + 0.20 * min(intensity, 1.25)`, multiplied by 0.85 bus headroom (master 0.68 ×
  1.25) -> effective close peak ≈ 0.8–0.9 × WAV peak (WAV peak 0.89), mid ≈ 0.58, distant
  ≈ 0.47. Beds duck only on close/mid onset, so thunder is never ducked and sits louder over
  a quiet bed, so thunder sits clearly above the beds; no clipping at typical single-strike levels.
- **Rate limit / delay / ducking.** Rate limit raised to 36 schedules / 10 s (overflow counted
  in `StormAudioThunderDropped`), delay clamped to 0–15 s. Pending ducks are tied to
  `slot`/`token`, dropped when stale/superseded, `_duckUntil`/`_duckDepth` reset when expired,
  `_currentDuck` snapped back to 1.0, and `stop()`/`destroy()` clear ducks and reset
  `_currentDuck = 1`. Master/duck fader values are applied immediately on `start()`, `stop()`,
  `setMasterVolume()` and at the end of each `_update` tick. A `_runId` guard prevents
  duplicate update loops after quick stop/start.
- **Debug attributes** (Workspace, updated at 8 Hz and on thunder events):
  - `StormAudioThunderCount` (played), `StormAudioThunderScheduled`,
    `StormAudioThunderDropped`, `StormAudioThunderFailed`, `StormAudioThunderFallbacks`,
    `StormAudioThunderMode` (`2d-bus` | `2d-direct` | `2d-legacy`)
  - `StormAudioThunderLastAssetId`, `StormAudioThunderLastCategory`,
    `StormAudioThunderLastSlot`, `StormAudioThunderLastDelay`,
    `StormAudioThunderLastVolume`
  - `StormAudioThunderMasterVolume`, `StormAudioThunderDuck`,
    `StormAudioThunderBusVolume`
  - Per slot 1–6: `StormAudioThunderSlot<N>Playing`, `...Ready`, `...AssetId`,
    `...Volume`, `...Category`
  - `getDebugState()` also returns `thunderSlots`, `thunderMode`, `duckUntil`, `duckDepth`,
    `pendingDucks`, counts and last values.

## Required `StormLightningClient` changes

None. Its bootstrap (`StormAudio.new({ preset, masterVolume = 0.68, quality, assets })`,
`audio:start()`) and `audio:playThunder({ category, delay = remaining, position, intensity,
seed, eventId })` call are correct for the hardened module.

## Runtime verification checklist (main agent)

1. Sync `src/storm/StormAudio.luau` to `ReplicatedStorage.OceanShared.StormAudio` and restart
   play. Confirm `Workspace.StormAudioStarted == true`, `StormAudioMode == "modern"` (or
   `"legacy"` if the place truly lacks AudioFader/Wire), and `StormAudioThunderMode` is
   `"2d-bus"` (or `"2d-direct"`/`"2d-legacy"`).
2. Confirm `Workspace.StormAudioThunderBusVolume` ≈ 0.85 and `StormLightningEvents` increments
   in storm preset; watch `StormAudioThunderScheduled` and `StormAudioThunderCount` increase.
3. On each strike, check the reported slot: `StormAudioThunderSlot<N>Playing == true`,
   `...Ready == true`, `StormAudioThunderLastAssetId` is an `rbxaudio...`/override id (or synth
   id if `StormAudioThunderFallbacks > 0`), `StormAudioThunderDuck` dips only on close/mid and
   returns to 1.0. Listen for close/mid/far thunder with ~0.3–1 s visual-to-sound delay.
4. Verify `StormAudioThunderDropped == 0` through a storm cluster; if the place has no
   AudioFader/Wire, confirm `StormAudioMode == "legacy"` still plays thunder.
5. No `StormAudioEmitters` folder should be created anymore; `StormFoley` owns its own listener.
   Note: `docs/STORM_AUDIO.md` still describes the old emitter path and is outside this ticket's
   write scope — update it when convenient.
