# Storm Foley — Positional Storm One-Shots (`StormFoley`)

Client-side, positional (3D) storm foley layer for the ocean storm experience.
`StormFoley` plays **only bounded short one-shots** on top of the continuous beds
owned by `StormAudio` and the delayed thunder owned by `StormAudio` /
`StormLightningClient`. It never loops, never plays thunder, and never creates
instances per frame or per raindrop.

| File | Role |
|---|---|
| `src/audio/StormFoleyConfig.luau` | All tunables: categories, curves, thresholds, pool size, presets, indoor/wind/duck config |
| `src/audio/StormFoley.luau` | Runtime class (build rig, centralized tick, pooled playback, public API) |
| `docs/STORM_FOLEY.md` | This document |

Source assets, licences and uploads are owned by `SoundLibrary`:
`_asset_ids_audio.json`, `docs/STORM_AUDIO_MANIFEST.md`, `docs/STORM_AUDIO_LEDGER.md`,
`tools/storm_audio_prepare.py`, `assets/audio/**`. This module never invents asset IDs.

---

## 1. Asset key requirements

`StormFoley.new({ assets = ... })` accepts either:
- `key -> assetId` (`"rbxassetid://123"`, `"123"`, or number `123`), or
- `key -> { assetId, gain }` (extra fields such as `path`, `duration`, `channels`,
  `loop`, `category` from `_asset_ids_audio.json` are ignored),
- a raw `_asset_ids_audio.json` map directly (`assetId: null` entries are skipped).

`gain` is treated as a **linear multiplier** in `(0, 4]`; values `<= 0`, `NaN` or
missing fall back to `1.0` (matches the `gain` column semantics in
`docs/STORM_AUDIO_MANIFEST.md`). Missing or `null` keys degrade **silently** —
that category simply never plays (counted in `FoleyMissing`).

Assets the module reads (all mono one-shots for spatial emitters, leading silence
trimmed, no baked delay/reverb, <= 7 min, <= 48 kHz per the SoundLibrary manifest):

| Category | Primary keys | Fallback keys | Playback spec |
|---|---|---|---|
| `waveImpact` | `wave_impact_1..3` | — | Large breaking wave / whitewater crash (7.5–8.8 s) |
| `rockImpact` | `rock_impact_1..2` | — | Water/rock slam against a formation face (2.3–2.8 s) |
| `hullCreak` | `hull_creak_1..2` | — | Long timber hull groan (5.8–7.5 s) |
| `rigging` | `rigging_1..2` | — | Rope / hawser strain (3.6–4.1 s) |
| `wake` | `wake_slosh_1..2` | `wave_impact_3` (gain x0.42, vol x0.40, pitch x1.16) | Bow / wake water slosh (1.0–1.45 s) |
| `deckRain` | `deck_rain_1..2` | — | Deck rain splashes / burst (1.0–3.6 s) |
| `gustSpray` | `wind_spray_1..2` | `wind_gust` (gain x0.45, vol x0.55, pitch x1.04) | Wind-driven spray / gust surface burst (1.25–2.65 s) |

Not used here (owned elsewhere): `wind_low`, `wind_high`, `storm_rumble`,
`rain_far`, `rain_near`, `ocean_bed`, `interior_rain` (beds → `StormAudio`) and
`thunder_close_*`, `thunder_mid_*`, `thunder_far_*` (delayed thunder →
`StormAudio` / `StormLightningClient`).

---

## 2. Integration (main agent)

Deploy both modules adjacent in `ReplicatedStorage.OceanShared`
(`StormFoley` requires its sibling `StormFoleyConfig` via
`script.Parent:WaitForChild("StormFoleyConfig")`; it also resolves
`StormOceanConfig` from `options.config` or the same folder).

### 2.1 Asset table

Bake `_asset_ids_audio.json` into a Luau table at build time (only `assetId` and
`gain` matter), or pass the decoded JSON map unchanged:

```lua
-- From _asset_ids_audio.json (uploaded IDs; null entries omitted or nil -> skipped)
local STORM_FOLEY_ASSETS = {
	wave_impact_1 = { assetId = "rbxassetid://<id>", gain = 0.95 },
	wave_impact_2 = { assetId = "rbxassetid://<id>", gain = 0.95 },
	wave_impact_3 = { assetId = "rbxassetid://<id>", gain = 0.90 },
	rock_impact_1 = { assetId = "rbxassetid://<id>", gain = 0.85 },
	rock_impact_2 = { assetId = "rbxassetid://<id>", gain = 0.95 },
	hull_creak_1 = { assetId = "rbxassetid://<id>", gain = 0.80 },
	hull_creak_2 = { assetId = "rbxassetid://<id>", gain = 0.80 },
	rigging_1 = { assetId = "rbxassetid://<id>", gain = 0.80 },
	rigging_2 = { assetId = "rbxassetid://<id>", gain = 0.80 },
	wake_slosh_1 = { assetId = "rbxassetid://<id>", gain = 0.75 },
	wake_slosh_2 = { assetId = "rbxassetid://<id>", gain = 0.75 },
	deck_rain_1 = { assetId = "rbxassetid://<id>", gain = 0.65 },
	deck_rain_2 = { assetId = "rbxassetid://<id>", gain = 0.60 },
	wind_spray_1 = { assetId = "rbxassetid://<id>", gain = 0.70 },
	wind_spray_2 = { assetId = "rbxassetid://<id>", gain = 0.70 },
	wind_gust = { assetId = "rbxassetid://<id>", gain = 0.80 },
}
```

### 2.2 Start in `StormOceanClient` (after `surfaceYAt` is defined)

`surfaceYAt(x, z, now)` already exists in `StormOceanClient` (~line 491); pass it
as `surfaceHeightFn` so the module samples the same analytic wave set as
swimming/boat physics. Nothing else in `StormOceanClient` needs to change except
the two hook lines below.

```lua
-- StormFoley: positional storm one-shots (waves on rocks/shore, boat creak/rigging/wake, gust spray)
local stormFoley = nil
do
	local okMod, mod = pcall(function()
		return require(sharedFolder:WaitForChild("StormFoley", 5))
	end)
	if okMod and mod ~= nil then
		local okNew = pcall(function()
			stormFoley = mod.new({
				assets = STORM_FOLEY_ASSETS,
				config = StormOceanConfig,
				surfaceHeightFn = surfaceYAt, -- (x, z, serverNow) -> surface height (studs)
				preset = renderer:getPreset(),
				-- optional hooks:
				-- surfaceSteepnessFn = function(x, z, now) return slope end, -- rise/run slope
				-- onDuck = function(amount) end,      -- 0..1 duck request for StormAudio beds
				-- onIndoor = function(factor, roomName, indoors) end,
			})
			stormFoley:start()
		end)
		if not okNew then
			warn("[StormOceanClient] StormFoley failed: " .. tostring(stormFoley))
			stormFoley = nil
		end
	end
end
```

In the existing `StormOceanPresetChanged` handler, add:

```lua
if stormFoley ~= nil then
	stormFoley:setPreset(presetName)
end
```

In the debug block (`poolDebug`), optionally add:

```lua
poolDebug:SetAttribute("Foley", stormFoley ~= nil and stormFoley.Supported or false)
```

Notes:
- `StormFoley` reads the preset remote itself as well; the explicit
  `setPreset` call keeps it deterministic if it starts after a remote fire.
- If the preset remote is absent, the module falls back to the
  `Workspace` attribute `StormPreset` (`calm` / `overcast` / `storm`).
- **Listener sharing:** if an `AudioListener` already exists (e.g. `StormAudio`
  created one), `StormFoley` adopts it instead of creating a second one, so
  emitters are never heard twice. If `StormFoley` starts first it creates and
  wires its own listener + `AudioDeviceOutput` (`Player = LocalPlayer`), which
  `StormAudio` then adopts. Only instances `StormFoley` owns are destroyed by
  `destroy()`.

### 2.3 Optional hooks

- **Duck requests** (for `StormAudio` beds / mixer): pass `onDuck = function(amount) ... end`.
  `StormFoley` raises `self.Duck` (0..1, e.g. `0.30` for a wave crash, `0.24`
  rock impact, `0.22` hull creak, `0.16` gust, all from `Config.Categories[*].duck`)
  for `Config.Duck.Hold = 1.6 s` and decays it at `0.6/s`. Read `stormFoley.Duck`
  or `stormFoley:getStats().duck` at any time. `StormAudio` currently has no
  external duck API, so this hook is ready for a mixer/bed-gain callback.
- **Indoor muffle of the beds** (kept by `StormAudio`): `StormAudio` reads the
  `Workspace` attribute `StormAudioMuffle` (0..1) every update. If cabins are
  added later, mirror the indoor factor:
  `onIndoor = function(factor) Workspace:SetAttribute("StormAudioMuffle", factor) end`.
- **Manual control:** `stormFoley:setListenerPosition(pos)` (Vector3; `nil` to
  follow the camera again), `stormFoley:setEnvironment(indoors, roomName?)`
  (alias `setInterior`; boolean, 0..1 number, or `nil` to clear the manual
  override), `stormFoley:notifyGust(strength0to1, direction?)`,
  `stormFoley:requestDuck(amount, hold?)`, `stormFoley:trigger(category, position?, { gain?, pitch? })`
  for QA, `stormFoley:setAssets(assets)` to hot-swap IDs,
  `stormFoley:getStats()` for counters.

---

## 3. Audio graph and pooling

- Chain per pooled slot: `AudioPlayer -> [AudioFader] -> [AudioEqualizer] -> AudioEmitter`,
  wired once at rig creation through persistent `Wire` instances
  (`SourceInstance` / `TargetInstance` set in `pcall`). Credits: emitter parts
  are invisible, anchored, `CanCollide/CanQuery/CanTouch/CastShadow = false`.
- Listener: adopted existing `AudioListener`, or owned `AudioListener` on
  `Workspace.CurrentCamera` wired `AudioListener -> AudioDeviceOutput`.
  `CurrentCamera` swaps are handled (`GetPropertyChangedSignal("CurrentCamera")`).
- Pool: **16 slots** (`StormFoleyConfig.PoolSize`), 16 reusable `Part` +
  `AudioEmitter` + `AudioPlayer` (+ up to 16 `AudioFader` + 16 `AudioEqualizer`
  when available) + up to 49 `Wire`s. Instances are created once in `start()`,
  never per trigger.
- Slot reuse: pick the least-recently-used inactive slot, `Stop()` before
  assigning `Asset` (only when the ID changed), set `Looping=false`,
  `PlaybackSpeed`, `Volume`, `TimePosition=0`, then `Play()`. Release happens on
  the `AudioPlayer.Ended` event (guarded against stale events) or when the
  timeout (`TimeLength / pitch + 0.3 s`, fallback `maxDuration`) expires in the
  centralized tick; release calls `Stop()` again so a slot is always reset.
- `destroy()` stops everything, disconnects all signals (frame, preset remote,
  slam remote, camera, slot `Ended`), destroys the owned listener/output and the
  `StormFoley` folder.
- Everything Audio-API-specific is feature-detected (`Instance.new` probe) and
  every property/method write is wrapped in `pcall`; missing classes make the
  module inert (`Supported = false`), never error.

| Category | Keys | Concurrency | Cooldown (s + jitter) | Attenuation curve (studs → gain) | Base vol | Pitch range |
|---|---|---|---|---|---|---|
| `waveImpact` | 3 | 2 | 2.6 + 0..0.9 | mediumLarge: 12→1, 45→0.80, 105→0.46, 210→0.16, 330→0 | 0.85 | 0.90–1.08 |
| `rockImpact` | 2 | 2 | 1.5 + 0..0.6 | shortMedium: 6→1, 26→0.74, 65→0.40, 130→0.12, 185→0 | 0.80 | 0.90–1.08 |
| `hullCreak` | 2 | 2 | 2.2 + 0..0.8 | boat: 4→1, 16→0.82, 42→0.46, 85→0.16, 120→0 | 0.72 | 0.86–1.06 |
| `rigging` | 2 | 1 | 1.7 + 0..0.8 | boat | 0.56 | 0.90–1.12 |
| `wake` | 2 (+fallback) | 1 | 1.1 + 0..0.6 | boat | 0.55 | 0.92–1.10 |
| `deckRain` | 2 | 1 | 3.2 + 0..2.2 | deck: 3→1, 14→0.55, 36→0.16, 55→0 | 0.34 | 0.94–1.06 |
| `gustSpray` | 2 (+fallback) | 1 | 3.0 + 0..1.2 | medium: 10→1, 40→0.74, 90→0.42, 160→0.16, 230→0 | 0.48 | 0.92–1.08 |

All categories additionally roll a random volume (`volumeVar`, e.g. 0.78–1.0)
and pitch within `pitchVar`; variations use a per-category **no-repeat bag**
(shuffled order, never repeats the last key across a refill). Cooldown is
multiplied by the preset `cooldownScale`; total concurrent one-shots are capped
per preset (`maxConcurrent`: calm 4, normal 7, stormy 10, never above the pool
of 16). Categories are per-key: `per-category concurrency` rejects a trigger if
that category is already at its own cap.

### Loop throttling

One `RenderStepped` connection accumulates `dt` and runs `_tick()` at
`UpdateHz = 9` (≈111 ms). A tick does: listener position, indoor factor, wind,
duck decay, boat evaluation, wave sites (nearest formation + island shore +
player), pool reap, and debug attributes (throttled to 2 Hz). No per-emitter or
per-frame loops; typical tick cost is ≤ 9 wave height evaluations (3 sites ×
3 samples; 1 sample when `surfaceSteepnessFn` is supplied), 16 slot checks and
1 boat read.

---

## 4. Trigger thresholds

### 4.1 Wave / shore / rock (needs `surfaceHeightFn`)

Crest = sampled surface height in studs at the site; steepness = rise/run slope,
estimated from `max(|h(x+5,z)-h|, |h(x,z+5)-h|) / 5` unless
`surfaceSteepnessFn(x, z, serverNow)` returns a slope directly.

| Site | Position | Crest threshold (stormy) | Slope threshold | Category |
|---|---|---|---|---|
| Nearest rock formation windward face | `center - windDir * Radius * 0.82` (same convention as `StormShoreVfx` / `StormFoamVfx`), evaluated within 150 studs | `WaveCrestBase 5.0 * waveScale * BreakMultiplier 1.2` = 6.0 for `waveImpact`; else `RockCrestBase 2.4 * waveScale` | 0.24 × 1.05 for `waveImpact`; 0.17 for `rockImpact` | `waveImpact` if both break thresholds pass, otherwise `rockImpact` |
| Island windward shore point | `Island.center - windDir * Radius * 0.95`, evaluated within 170 studs | `ShoreCrestBase 4.0 * waveScale` | 0.24 | `waveImpact` |
| Listener XZ | current listener position (camera unless overridden) | `WaveCrestPlayerBase 6.0 * waveScale` | 0.24 × 1.1 | `waveImpact` (emitter offset 3 studs downwind) |

- `preset.waveScale`: calm **0.30**, normal **0.62**, stormy **1.00**. So in
  calm, rock crest = 0.72 studs, shore = 1.2 studs, listener = 1.8 studs; in
  normal 1.49 / 2.48 / 3.72 studs.
- **Rising-edge arming:** each site is armed once the crest falls below
  `crestMin * RearmFraction (0.55)`; a trigger disarms it until the next wave
  cycle, so one crest never spams. Cooldowns are checked before disarming (a
  crest arriving during cooldown is retried on the next tick while still above
  threshold, then disarmed once attempted).
- A per-trigger probability roll (`preset.chance`: calm 0.55, normal 0.80,
  stormy 1.00, reduced by `Indoor.ChanceCut` when indoors) adds natural
  irregularity.
- Without `surfaceHeightFn` all wave/shore/rock triggers are skipped; boat and
  gust/rain triggers still work. Without `OceanConfig` only the listener site
  remains.

### 4.2 Boat (`Workspace.StormBoat`, root = `PrimaryPart` or `Hull`)

Read at 9 Hz: `CFrame`, `AssemblyLinearVelocity`, `AssemblyAngularVelocity`,
plus optional `ReplicatedStorage.StormBoatImpact` remote `(position, strength)`
fired by `StormOceanServer` (`strength` 0.4..2.2). Boat triggers only evaluate
when the boat is within `AudibleRange = 130` studs of the listener.

Normalized 0..1 scores:
- `aScore = clamp((|Δv/dt| - 12) / 55, 0, 1)`
- `yScore = clamp((max(0, -ΔvY/dt) - 22) / 55, 0, 1)` (downward slam deceleration)
- `angScore = clamp((|Δω/dt| - 0.35) / 2.4, 0, 1)`
- `remoteScore = clamp((strength - 0.35) / 1.85, 0, 1)`
- `impact = max(aScore, yScore, angScore, remoteScore)`

| Trigger | Condition | Cooldown | Notes |
|---|---|---|---|
| `hullCreak` (slam) | `impact >= 0.34` | 2.2 + 0..0.8 s, max 2 concurrent | Volume `0.55 + 0.6*impact`; pitch dips ~10% with slam |
| `hullCreak` (deep heel) | tilt from upright `acos(UpVector.Y) >= 0.30 rad (~17°)` rising edge | same category cooldown | Releases at `<= 0.18 rad`; quiet, lower pitch (0.88) |
| `rigging` | `angScore >= 0.38`, or `impact >= 0.50`, or (`Gust >= 0.62` and `|ω| >= 0.35 rad/s`) | 1.7 + 0..0.8 s, max 1 concurrent | Position at mast offset `(-0.4, 4.8, 0)` |
| `wake` | horizontal speed `> 2.5 studs/s` (full at 14) | 1.1 + 0..0.6 s, max 1 concurrent | Bow position `(4.6, 0.2, 0)`, volume/roll scale with speed |
| `deckRain` | preset rain `> 0.2` (calm 0, normal 0.55, stormy 1.0) and listener within 46 studs of hull | 3.2 + 0..2.2 s, max 1 concurrent | Deck offset `(0, 1.1, 0)`, volume scales with rain |

Slam/heel creaks are drive by actual accelerations and the server slam relay —
there is no timer-driven random creak.

### 4.3 Wind / gust coupling

- Reads `Workspace:GetAttribute("StormWindSpeed")` (written by `StormWeather`
  every hint tick; fallback `Workspace.GlobalWind.Magnitude`) and
  `Workspace:GetAttribute("StormWindDir")` for direction.
- Normalizes: `raw = clamp(0.5 + (speed / baseSpeed - 1) / (2 * gustAmplitude), 0, 1)`
  using `StormPresets` values (`calm` 10 / 0.12, `normal` 20 / 0.24, `stormy`
  30 / 0.36), then applies the preset's `windGustScale` around 0.5 (calm 0.4,
  normal 0.85, stormy 1.0).
- Rising edge at `Gust >= 0.78` (re-arm at `<= 0.60`) plays one `gustSpray`
  one-shot at listener + `windDir * 8..18` studs at water height (from
  `surfaceHeightFn`, or `listenerY - 2` if unknown), volume scaled by strength,
  and requests a `0.16` duck.
- Local gusts: `stormFoley:notifyGust(strength0to1, direction?)` forces
  `Gust = max(attrGust, strength)` for 1.2 s and feeds the same rising-edge path.
- Calm never triggers from the attribute (scaled peak 0.70 < 0.78); explicit
  `notifyGust(1)` still can.

### 4.4 Preset scaling (`setPreset`)

| Preset | Aliases | `waveScale` | `gain` | `cooldownScale` | `chance` | `maxConcurrent` | `rain` | `windGustScale` |
|---|---|---|---|---|---|---|---|---|
| `calm` | `calm` | 0.30 | 0.62 | 1.8 | 0.55 | 4 | 0.0 | 0.4 |
| `normal` | `normal`, `overcast`, `dusk` | 0.62 | 0.82 | 1.25 | 0.80 | 7 | 0.55 | 0.85 |
| `stormy` | `stormy`, `storm` | 1.00 | 1.00 | 1.0 | 1.00 | 10 | 1.0 | 1.0 |

---

## 5. Indoor / environment response

- **Attribute path (automatic, optional):** each tick reads
  `LocalPlayer:GetAttribute("StormIndoorFactor")`, then
  `Workspace:GetAttribute("StormIndoorFactor")`, then
  `Workspace.Hidden:GetAttribute("StormIndoorFactor")` (optional folder/model
  named `Hidden`). Value is clamped 0..1. (`ServerStorage` is server-only and
  does not replicate to clients, which is why the value is read from replicated
  attributes or a `Workspace.Hidden` container.)
- **Manual path:** `stormFoley:setEnvironment(true, "cabin")` /
  `setEnvironment(false)` / `setEnvironment(0.5)` / `setEnvironment(nil)` (clear
  manual override → attributes take over). Alias: `setInterior`. Manual value
  overrides the attribute while set.
- Factor ramps toward target at `FadeStep 0.15` per 9 Hz tick (~0.75 s).
- Effect on every slot (when effects are available):
  - `AudioFader`: `Volume = lerp(1, 0.45, factor)` (`Indoor.VolumeFactor`),
  - `AudioEqualizer`: `LowGain = 0`, `MidGain = -7 dB * factor`,
    `HighGain = -24 dB * factor`, `MidRange = 450..2600 Hz`,
  - both `Bypass = true` at factor < 0.01.
- Local trigger chance is multiplied by `1 - 0.5 * factor`.
- Core beds are intentionally **not** touched: `StormAudio` keeps ownership of
  ambience, and can be mirrored through `onIndoor` → `Workspace:SetAttribute("StormAudioMuffle", factor)`
  (read by `StormAudio`).
- Existing place has no interiors, so the module runs outdoors with factor 0;
  the hooks are ready for future cabins/decks.

---

## 6. Debug / QA attributes (`Workspace.PoolDebug`)

Written at 2 Hz when the folder exists (created by `StormOceanClient`):

| Attribute | Meaning |
|---|---|
| `FoleySupported` | `true` when the modern Audio API rig is active |
| `FoleyActive` | currently playing pooled one-shots |
| `FoleyPlayed` / `FoleyRejected` / `FoleyMissing` | trigger counters (played; concurrency/API rejected; missing asset) |
| `FoleyPreset` | normalized preset (`calm` / `normal` / `stormy`) |
| `FoleyIndoor` | current ramped indoor factor 0..1 |
| `FoleyGust` | current normalized gust 0..1 |
| `FoleyDuck` | current duck request 0..1 |
| `FoleyCrest` / `FoleySlope` | last listener-site crest (studs) and slope estimate — use to tune `Wave.Crest*` / `Wave.*SlopeThreshold` |
| `FoleyPool` | pool size (16) |

`stormFoley:getStats()` returns the same counters plus `hasAssets`, `active`,
`room`, `running`.

---

## 7. Tuning cheatsheet

All values live in `src/audio/StormFoleyConfig.luau`:
- Too few/many wave crashes: adjust `Wave.*CrestBase`, `Wave.*SlopeThreshold`,
  `Categories.waveImpact.cooldown`, `Presets[*].chance`.
- Boat creaks too frequent: raise `Boat.CreakImpactThreshold` or
  `Categories.hullCreak.cooldown`; too rare: lower the threshold or
  `Boat.LinearAccelDeadzone` / `Boat.SlamAccelDeadzone`.
- Rigging too anchor-heavy: raise `Boat.RiggingAccelThreshold` /
  `Boat.RiggingGustThreshold`.
- Indoor too muffled / not enough: `Indoor.VolumeFactor`, `*GainDb`,
  `Indoor.FadeStep`.
- Duck depth: `Categories.*.duck`, `Duck.Hold`, `Duck.DecayPerSecond`.

---

## 8. Unverified limitations (honest list)

- **Not playtested in Studio by the module author** (no `execute_luau` /
  `start_stop_play` / `save_place` in this worker's scope). All logic, syntax
  (`stylua`), static types (`luau-lsp analyze` with Roblox definitions) and
  lint (`selene`, 0 errors/warnings) were checked locally; runtime audio needs a
  playtest by the integrator. Exact trigger frequencies and threshold
  calibration (crest/slope/accel) are estimates from the wave spectrum and boat
  dimensions and should be verified with `FoleyCrest` / `FoleySlope` /
  `FoleyPlayed` attributes.
- **Audio API behavior verified from Roblox documentation, not runtime:**
  `AudioEmitter:SetDistanceAttenuation` requires `DistanceAttenuationMode =
  Custom` (the documented default; set in `pcall`), attenuation tables are
  `{ [studs] = gain }`, and wiring is `Player -> effects -> Emitter`,
  `Listener -> AudioDeviceOutput`. Every call is `pcall`-guarded so an API
  mismatch degrades to silence rather than a script error, but spatial loudness
  curves may need adjustment after listening.
- **Asset IDs pending at time of writing:** `_asset_ids_audio.json` had
  `assetId: null` for all foley keys while uploads were finishing. With null
  IDs the module silently plays nothing (`FoleyMissing` increments); inject the
  final IDs (same table or `setAssets`) after upload.
- **Listener sharing depends on start order:** if `StormAudio` and `StormFoley`
  both run, the first one creates the `AudioListener`; the second adopts it. If
  the adopting owner later destroys its listener, `StormFoley` detects the
  missing parent on the next tick and creates its own on the camera. This
  recovery path was not exercised at runtime.
- **Optional keys** (`wake_slosh_*`, `deck_rain_*`, `wind_spray_*`) are present
  in the SoundLibrary registry; if any is missing the documented fallbacks
  (`wave_impact_3`, `wind_gust`) or silence apply. The wake fallback uses a
  7.5 s wave clip at low volume/raised pitch and will sound coarser than the
  dedicated 1.0–1.45 s slosh clips.
- **Indoor response** is only meaningful once a future cabin/deck exists and
  sets `StormIndoorFactor` (player or Workspace/Hidden attribute) or calls
  `setEnvironment`; the current place is outdoors only. `AudioFader`/`Equalizer`
  are individually feature-detected: if the equalizer is missing, only the
  volume cut applies; if the fader is missing, the EQ cut reduces loudness only
  partially.
- **Duck requests** are advisory: `StormAudio` currently has no public duck
  API, so `onDuck` does nothing unless the integrator wires it to a mixer/bed
  gain. `StormFoley` also does not apply a limiter/compressor across its own
  one-shots; overlapping 7–9 s wave crashes (max 2 concurrent) plus creaks can
  sum above the bed level — rely on the SoundLibrary gains and `Duck` requests.
- **No dynamic wind speed** on wave triggers: wave triggers depend only on
  preset scaling and sampled crest/slope; `StormWindSpeed` only drives
  `gustSpray`/`deckRain` and ducking.
- **Set-up cost:** 16 slots create up to 16 Parts + 16 Emitters + 16 Players +
  16 Faders + 16 Equalizers + 49 Wires once on first `start()`; if the place
  runs on low-memory devices and this is a concern, lower `PoolSize` in config
  (`PoolSize` is read at rig build time).
