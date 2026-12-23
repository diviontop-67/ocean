# TEMPEST TIDE — Menu Audio

Unified loading-screen → title-reveal → Begin Voyage audio identity for the menu experience.
Everything here is **100% original procedural synthesis** generated offline by `tools/gen_menu_audio.py`
(numpy + Python stdlib `wave`; no scipy, no external samples, no copyrighted melodies or Sea of Thieves audio).

> Owner scope: `assets/menu_audio/**`, `tools/gen_menu_audio.py`, `_asset_ids_menu_audio.json`,
> `src/menu/MenuAudio.luau`, `docs/MENU_AUDIO.md`. Gameplay storm beds stay in `src/storm/StormAudio.luau`.

---

## 1. Files

| Path | Purpose |
|---|---|
| `assets/menu_audio/menu_amb_wind_surf.wav` | Continuous loading/title bed (32 s seamless loop) |
| `assets/menu_audio/menu_amb_harbor.wav` | Title ambience layer — lapping water, wood creaks, lantern tinks (24 s seamless loop) |
| `assets/menu_audio/menu_music_loop.wav` | Restrained nautical menu cue — pad, horn, lute plucks, frame drum (36 s seamless loop) |
| `assets/menu_audio/ui_select.wav` | Quiet paper/wood hover + select tick |
| `assets/menu_audio/ui_confirm.wav` | Map/paper/wood confirm + soft D-minor swell |
| `assets/menu_audio/ui_panel_open.wav` | Parchment rustle + lift |
| `assets/menu_audio/ui_panel_close.wav` | Parchment settle + soft wood thud |
| `assets/menu_audio/ui_slider.wav` | Tiny wood tick for settings sliders/steppers |
| `assets/menu_audio/ui_skip.wav` | Paper flick + wood click for skipping the loading intro |
| `assets/menu_audio/voyage_transition.wav` | Map fold / page turn / route wipe whoosh + soft swell + closing wood thump |
| `assets/menu_audio/menu_audio_manifest.json` | Raw local file manifest with measured metrics |
| `_asset_ids_menu_audio.json` | Uploaded Roblox asset IDs + duration / loop / gain / mix metadata |
| `tools/gen_menu_audio.py` | Deterministic WAV generator, validator, reindexer |
| `src/menu/MenuAudio.luau` | Runtime controller (modern Audio API with legacy fallback) |
| `docs/MENU_AUDIO.md` | This document |

All WAV files: **44.1 kHz, 16-bit PCM, stereo**, TPDF-dithered on write.
No font files are involved in the audio deliverable.

---

## 2. Asset IDs, loop lengths and mix gains

Uploaded via Open Cloud Assets API (`POST /assets/v1/assets`, creator `2891065471`) on 2026-12-21.
IDs are baked into `MenuAudio.BUILTIN_ASSETS` and mirrored in `_asset_ids_menu_audio.json`.

| Semantic key | Roblox asset ID | File | Duration | Loop | Gain | Category | Peak / RMS | Role |
|---|---|---:|---|---:|---|---:|---|---|---|
| `menu_amb_wind_surf` | `93393539976415` | `menu_amb_wind_surf.wav` | 32.00 s | yes | 0.72 | ambience | 0.620 / 0.104 | Continuous bed: distant harbor wind, four low surf swells, very soft D/A drone |
| `menu_amb_harbor` | `100971866390981` | `menu_amb_harbor.wav` | 24.00 s | yes | 0.38 | ambience | 0.550 / 0.054 | Title layer: 11 water-lap events with bubbles, 3 wood creaks, 3 faint lantern tinks, distant wind |
| `menu_music_loop` | `101627463299383` | `menu_music_loop.wav` | 36.00 s | yes | 0.30 | music | 0.520 / 0.117 | 80 BPM / 12 bars / D minor: detuned string pad, horn root+octave, sparse original pluck motif, quiet frame drum |
| `ui_select` | `80757028949005` | `ui_select.wav` | 0.18 s | no | 0.42 | effects | 0.420 / 0.055 | Select / hover tick; module debounce 35 ms |
| `ui_confirm` | `96728942563940` | `ui_confirm.wav` | 1.60 s | no | 0.52 | effects | 0.620 / 0.093 | Confirm / Begin Voyage: paper folds, wood knock, soft D-minor swell; debounce 250 ms |
| `ui_panel_open` | `91556178056703` | `ui_panel_open.wav` | 0.52 s | no | 0.46 | effects | 0.440 / 0.073 | Opening settings / panels |
| `ui_panel_close` | `136112473625529` | `ui_panel_close.wav` | 0.48 s | no | 0.46 | effects | 0.440 / 0.064 | Closing settings / panels |
| `ui_slider` | `134233496706391` | `ui_slider.wav` | 0.08 s | no | 0.30 | effects | 0.300 / 0.042 | Slider / stepper tick; debounce 25 ms |
| `ui_skip` | `88573908330109` | `ui_skip.wav` | 0.22 s | no | 0.42 | effects | 0.440 / 0.053 | Skip intro / loading |
| `voyage_transition` | `124286743921218` | `voyage_transition.wav` | 1.90 s | no | 0.72 | effects | 0.680 / 0.088 | Begin Voyage handoff cue (map fold + route wipe + chime + swell + rudder thump) |

> Authoritative gain values live in `MIX_GAINS` in `tools/gen_menu_audio.py`, the `gain` fields in
> `_asset_ids_menu_audio.json`, and `UI_CUES` in `src/menu/MenuAudio.luau`.

### Effective mix intent

With defaults (`volume = 0.85`, all categories `1.0`):

- Bed continuous RMS at master: `0.104 × 0.72 × 0.85 ≈ 0.064` (peak ≈ 0.379)
- Harbor layer at full reveal: `0.054 × 0.38 × 0.85 ≈ 0.017` (about 1/4 of bed RMS, peak ≈ 0.178)
- Music at full reveal: `0.117 × 0.30 × 0.85 ≈ 0.030` (about 1/2 of bed RMS, peak ≈ 0.133)
- UI one-shots after mix gains (RMS / peak): select `0.020 / 0.150`, confirm `0.041 / 0.274`,
  panel open `0.029 / 0.172`, panel close `0.025 / 0.172`, slider `0.011 / 0.077`, skip `0.019 / 0.157`.
  All remain below the bed peak/RMS; `voyage_transition` (`0.054 / 0.416`) is the one deliberate handoff
  accent played while the menu layers fade to zero.

### Loop / seam QA (measured from files)

| Loop | Duration | `seamRatio` (seam step / inner step RMS; lower is better) | `edgeRmsRatio` (first 2048 / last 2048 samples) | Seamless |
|---|---:|---:|---:|---|
| `menu_amb_wind_surf` | 32.00 s | 1.243 | 0.926 | yes |
| `menu_amb_harbor` | 24.00 s | 0.341 | 0.970 | yes |
| `menu_music_loop` | 36.00 s | 0.423 | 1.451 | yes |

- Loops are built with circular FFT-shaped noise and circularly wrapped events; modulators use integer
  cycles per loop. No edge fades are applied to loops (edge fades would create an audible dip).
- One-shots are trimmed so the first and last samples are exact zero and start/end with raised-cosine edges.
- One-shots passed `--validate`: exact expected durations, peak ≤ 0.68, sample rate 44.1 kHz ≤ 48 kHz.

> Moderation note: all 10 assets were verified through Open Cloud
> `GET /assets/v1/assets/{id}` after upload: `state: "Active"`, `moderationState: "Approved"`.
> Engine playback in Studio still needs to be verified live by the main agent.

---

## 3. Sound design notes

- **Bed (`menu_amb_wind_surf`)**: two decorrelated distant wind layers with slow 3/5-cycle gusts, an
  optional faint rigging/mast resonance around 392 Hz, four broad low-surf swells per 32 s with delayed
  higher foam wash, and an exactly periodic low D/A/D/A drone with slow 1-cycle beat pairs. No impulse
  events — designed to sit unchanged under both loading UI and the title camera reveal.
- **Harbor layer (`menu_amb_harbor`)**: 11 irregular lapping events (stereo low body + decorrelated mid/high
  wash + sparse rising bubble chirps), three low wood creak events with stick-slip amplitude modulation,
  three faint inharmonic lantern tinks and a very quiet distant wind bed. Runs under the bed; fades in only
  at `startMenuReveal`.
- **Music (`menu_music_loop`)**: original 12-bar D-minor progression
  `Dm Dm Bb F | Dm C Bb A | Dm F Bb C` at 80 BPM. Warm detuned string pad (3 voices/note, low harmonic
  rolloff), soft horn root + octave, sparse original plucked lute-like motif, and a very quiet frame drum
  on beat 1 with occasional beat-3 / pickup taps. No borrowed melodies or Sea of Thieves motifs.
- **UI palette**: paper/parchment band-limited noise with crackle modulation + wooden resonant knocks.
  `ui_confirm` adds a soft D-minor swell (`D3 A3 D4 F4` + quiet `A4`).
- **`voyage_transition`**: three page-fold/paper layers, layered band sweep (low → mid → high) for the
  route wipe, quiet `E5/B5/E6` chime, soft open-fifth swell (`D2 A2 D3 A3 E4`), closing wooden/rudder
  thump and a 0.32 s zero fade.

---

## 4. Generator / validation commands

```bash
python tools/gen_menu_audio.py                 # regenerate all 10 WAVs + raw manifest + validate
python tools/gen_menu_audio.py --validate      # verify existing files only
python tools/gen_menu_audio.py --reindex       # rebuild raw manifest from existing WAVs
python tools/gen_menu_audio.py --only shots    # regenerate UI/transition one-shots only
python tools/gen_menu_audio.py --only loops    # regenerate the three loops only
```

- Generation is deterministic (fixed seeds per asset).
- After changing source audio or manifests, rerun `--reindex` (and update `_asset_ids_menu_audio.json`
  with new uploaded IDs) if files are regenerated.
- Dependency: Python 3 + numpy. `scipy` is not required; `ffmpeg` is not required.

---

## 5. Runtime module: `src/menu/MenuAudio.luau`

### 5.1 Audio graph

- **2D by design**: no `AudioListener` and no `AudioEmitter` are created, so the module can never steal or
  duplicate the spatial listener owned by `StormAudio` / `StormFoley`.
- **Modern path** (preferred, every step pcall-guarded):
  ```
  AudioPlayer (loop layer or pooled UI slot)
      -> AudioFader (category: ambience / music / effects)
      -> AudioFader (master)
      -> [AudioEqualizer: gentle HighGain = -1.2 dB, MidRange = 500..1500 Hz]
      -> AudioDeviceOutput
  ```
  All nodes are joined with `Wire`. `AudioEqualizer` and the faders are optional; if the fader graph cannot
  be built, players wire directly to `AudioDeviceOutput` and category × master gains are folded into
  `AudioPlayer.Volume`.
- **Legacy fallback**: if `AudioPlayer` / `AudioDeviceOutput` / `Wire` are unavailable or rig setup throws,
  the rig is rebuilt with `Sound` + `SoundGroup` per category (master × category folded into group volume),
  or direct volume scaling if `SoundGroup` is unavailable. If `Sound` itself is unavailable, the module
  runs in `silent` mode and still performs all state transitions and `beginVoyage` callbacks without error.
- **No per-frame creation**: 3 looping players and 8 pooled one-shot players are created once in `.new()`.
  A centralized 30 Hz task tick exists only while a fade or voyage handoff is active.
- **Nil / missing assets**: missing or malformed asset IDs simply omit that layer or return `false` from
  `playUi`; no errors. Empty `_pool` is handled. `ContentProvider:PreloadAsync` is best-effort and pcall-wrapped.
- **Singleton**: `MenuAudio.new()` destroys any previous active controller first. `MenuAudio.getActive()`
  returns the current controller.

### 5.2 API

```lua
local MenuAudio = require(path.to.MenuAudio)

local audio = MenuAudio.new({
    assets = manifest,        -- optional: _asset_ids_menu_audio.json, its assetIds map, or semantic -> id
    volume = 0.85,            -- master 0..1 (default 0.85)
    reducedMotion = false,    -- true disables UI pitch / gain micro-variation
    -- optional extras:
    loadFadeDuration = 1.6,   -- bed fade-in at loading start (clamped 0.1..8)
    revealDuration = 2.4,     -- default for startMenuReveal if arg omitted (clamped 0.3..8)
    voyageFadeDuration = 1.5, -- Begin Voyage fade (clamped 1.2..1.8)
    categories = { music = 1, effects = 1, ambience = 1 },
    enableModernApi = true,
})
```

| Method | Behavior |
|---|---|
| `startLoading()` | Idempotent. Enters `loading`, `interactive = false`, starts `menu_amb_wind_surf` once with a 1.6 s fade-in. |
| `startMenuReveal(duration?)` | If idle, auto-calls `startLoading()`. Fades in `menu_amb_harbor` over `duration` (default 2.4 s) and `menu_music_loop` over `duration × 1.15` after ≤ 0.45 s delay. **Never touches the bed player or its volume.** Sets `interactive = true` (so the title controls can make sound). |
| `setInteractive(bool)` | Gates `playUi`; default is `false` during loading, `true` after `startMenuReveal`. |
| `playUi(name, opts?)` | Plays a pooled one-shot. Returns `true` only if actually started. `name` accepts semantic keys (`ui_select`, …) or aliases: `select`/`hover`, `confirm`/`begin`/`play`, `panel_open`/`open`, `panel_close`/`close`, `slider`/`tick`, `skip`, `transition`/`voyage`. `opts.force = true` bypasses the interactive gate (e.g. loading Skip button). Blocked in `voyage`/`gameplay`/`destroyed`. Per-cue debounce + 8-slot pool with busy-timeout recycling. |
| `beginVoyage(onFadeComplete?)` | Idempotent/coalescing. Enters `voyage`, blocks UI, plays `voyage_transition` immediately through the effects pool, fades **all active layers** (bed, harbor, music) to zero together over 1.5 s (clamped 1.2–1.8), stops them at zero, sets state `gameplay`, then invokes `onFadeComplete()` once. Duplicate calls while fading append additional callbacks for the same handoff. If already in `gameplay`, a newly supplied callback is invoked asynchronously. |
| `setVolumeCategory(name, value)` | Sets `"music"`, `"effects"` (`sfx`/`ui` aliases), `"ambience"`, or `"master"` to `0..1` (clamped); updates live buses immediately. Returns `self`. |
| `setMasterVolume(value)` | Alias for `setVolumeCategory("master", value)`. |
| `getVolumeCategory(name)` | Returns the stored 0..1 value. |
| `destroy()` | Idempotent. Stops players, disconnects `Ended` handlers, destroys the rig folder and owned nodes, clears active singleton, sets state `destroyed`. Cancels pending voyage callbacks. |

Diagnostics helpers: `getState()`, `isModern()`, `getDebugState()`, `MenuAudio.BUILTIN_ASSETS`,
`MenuAudio.SEMANTIC_KEYS`, `MenuAudio.CUE_KEYS`, `MenuAudio.normalizeAssets(raw)`.

Workspace attributes mirrored for integration/QA:

- `MenuAudioActive` — `true` in `loading` / `menu` / `voyage`, `false` otherwise
- `MenuAudioState` — `"idle" | "loading" | "menu" | "voyage" | "gameplay" | "destroyed"`
- `MenuAudioMode` — `"modern" | "legacy" | "silent"`
- `MenuAudioInteractive` — boolean

### 5.3 Continuity guarantees

1. **Loading → title reveal**: `startLoading()` starts the bed. `startMenuReveal()` only starts/fades the
   harbor layer and music; it never calls `Stop()`/`Play()` or re-targets the bed's volume. The bed player
   object and level remain identical through the 2D→3D handoff and title reveal.
2. **Title reveal → Begin Voyage**: `beginVoyage()` starts the transition cue immediately, then fades all
   active menu layers across one shared 1.5 s smoothstep envelope and stops them at zero. `onFadeComplete`
   fires only after the fade, so gameplay `StormAudio` starts against silence/tail rather than cutting a
   loud menu bed.
3. **No double audio**: `MenuAudio` does not create or touch `StormAudio`; it only signals completion via
   the callback and drops to `MenuAudioActive = false`.

---

## 6. Integration steps

1. **Create controller** once on the client when the menu/loading flow begins:
   ```lua
   local MenuAudio = require(ReplicatedStorage.Path.To.MenuAudio)
   local audio = MenuAudio.new({ volume = 0.85, reducedMotion = reducedMotionEnabled })
   -- assets optional: the uploaded IDs are baked in; pass manifest to override.
   ```
2. **Loading phase**:
   ```lua
   audio:startLoading()
   -- Skip button: audio:playUi("skip", { force = true }) (or audio:setInteractive(true) while skip is usable)
   ```
3. **Start of title reveal / camera pullback**:
   ```lua
   audio:startMenuReveal(2.4) -- match the visual reveal duration
   -- bed continues unchanged; harbor + music fade in under it
   ```
4. **Wire UI cues** (all quiet; hover/select debounced automatically):
   - button hover / focus / select → `audio:playUi("select")`
   - confirm / Begin Voyage press → `audio:playUi("confirm")`
   - settings panel open / close → `audio:playUi("panel_open")` / `audio:playUi("panel_close")`
   - settings slider change → `audio:playUi("slider")`
   - skip loading → `audio:playUi("skip", { force = true })` or ensure interactive
   - `audio:setInteractive(false)` while settings modal blocks the title buttons if you want to hard-gate sounds;
     `setInteractive(true)` when controls become usable again.
5. **Settings**:
   ```lua
   audio:setVolumeCategory("music", settings.musicVolume)      -- 0..1
   audio:setVolumeCategory("effects", settings.sfxVolume)      -- includes UI one-shots
   audio:setVolumeCategory("ambience", settings.ambienceVolume)
   ```
   Master volume (if separate from Roblox's own volume) is `volume` at construction or
   `setVolumeCategory("master", v)`.
6. **Begin Voyage handoff** (replace the direct gameplay start with the callback):
   ```lua
   audio:playUi("confirm") -- optional immediate press feedback
   audio:beginVoyage(function()
       -- 1.5 s fade is complete; menu beds are stopped and quiet.
       -- Start/fade in gameplay StormAudio here (its own beds/rain/surf).
       stormAudio:start()
       -- once the title UI is fully gone:
       -- audio:destroy()
   end)
   ```
   The 1.9 s `voyage_transition` cue overlaps 0.4 s past the 1.5 s menu fade, so the gameplay storm bed
   enters under the cue's soft tail. If the app tears down early, `audio:destroy()` cancels the callback.
7. **Cleanup**: `audio:destroy()` on menu exit / experience shutdown. The rig lives under
   `SoundService.MenuAudioRig` and stale copies are removed on the next `MenuAudio.new()`.

---

## 7. Verification performed

- **Generator + file validation**: `python tools/gen_menu_audio.py --reindex` regenerated metrics and
  validated all 10 files: exact durations, 44.1 kHz stereo 16-bit, loops seamless (`seamRatio`/`edgeRmsRatio`
  thresholds), one-shots exact-zero edges, peaks ≤ 0.68. (The initial full generation completed the three
  loops and `ui_select`; after fixing a stereo-broadcast bug in the confirm swell, `--only shots` generated
  the remaining one-shots and `--reindex` rebuilt the complete manifest.)
- **Luau type/lint check**: `luau-lsp analyze` with bundled Roblox API definitions
  (`skills/roblox-suite/types/globalTypes.None.d.luau`, `--platform roblox`) on `src/menu/MenuAudio.luau`:
  **0 errors, 0 warnings**.
- **Offline Lune harness** (fake Roblox Instances, virtual clock, no live Studio calls) covering:
  modern fader + equalizer graph, direct-to-output no-fader gain math, empty/nil assets, legacy
  Sound/SoundGroup fallback, legacy no-group fallback, silent fallback, singleton replacement, UI
  debounce/pool/aliases, bed untouched at reveal (no extra Play/Stop), 1.5 s voyage fade and callback
  timing, duplicate `beginVoyage` coalescing, callback error isolation, destroy cleanup, duration clamps.
  All 7 harness scenarios passed (harness kept outside the repo and removed after use).

- **Open Cloud upload verification**: all 10 Audio assets uploaded successfully (asset IDs in §2) and
  each `GET /assets/v1/assets/{id}` returned `state: "Active"`, `moderationState: "Approved"`.

Not performed by this worker (by design/scope): live Studio playtest of audio output, Studio
`execute_luau`/`start_stop_play`/`save_place`, edits to `StormAudio`/sync scripts, or integration with
`MenuUI`/`MenuScene3D` call sites.

---

## 8. Unverified risks / follow-ups

1. **Engine asset delivery / playback**: all 10 assets are Open Cloud `state: "Active"`,
   `moderationState: "Approved"`, so moderation is cleared. First playback in Studio is still unverified
   (not run by this worker); confirm with `ContentProvider:PreloadAsync` / a live playtest and monitor
   `MenuAudioMode` plus output. If any asset fails to load, replace its ID in `BUILTIN_ASSETS` and
   `_asset_ids_menu_audio.json`.
2. **Live audio balance is unheard**: offline metrics confirm seamless loops, trims, peaks and RMS, but
   subjective mix (bed vs harbor/music vs UI) has not been auditioned on headphones/speakers. Tune `gain`
   values in `LOOP_LAYERS` / `UI_CUES` (and manifest/docs) after listening.
3. **Equalizer semantics**: `AudioEqualizer.MidRange` was set as `NumberRange.new(500, 1500)` and
   `HighGain = -1.2` under the assumption of dB-like gain; the graph is pcall-guarded and falls back if any
   property differs, but the exact tonal effect is unverified live.
4. **Loop gaplessness in engine**: WAV loops are mathematically seamless at the sample boundary, but
   `AudioPlayer.Looping` / legacy `Sound.Looped` may introduce a tiny decode gap on some platforms; if
   audible, reduce by using a slightly longer crossfade or accept as ambient texture.
5. **Engine-specific asset loading**: `AudioPlayer:Play()` can succeed before the asset is fully decoded;
   the bed may start a fraction late on cold cache. `PreloadAsync` is best-effort. Preload at loading start
   or wait for title reveal (already ~1.6 s after start).
6. **Fallback path live coverage**: modern and legacy paths passed only the offline harness, not Studio
   runtime. The modern API in particular (`Wire` pin defaults, `AudioFader.Volume`, `AudioDeviceOutput.Player`)
   should be checked in the open playtest; if the rig exercises fallback, check `MenuAudioMode` attribute.
7. **Integration timing**: continuity depends on the menu flow calling `startLoading()` once during loading
   and `startMenuReveal()` at camera pullback, and starting `StormAudio` inside `beginVoyage`'s callback.
   Those call sites belong to the menu/client owners and were not modified here.
8. **OGG alternative not produced**: WAV is supplied (within upload limits; loops 4–6 MB local). Compressed
   OGG variants can be produced from the same generator with ffmpeg if download/streaming size becomes a
   concern, but the uploaded Open Cloud assets are already transcoded by Roblox.
