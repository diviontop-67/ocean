# StormWeather — Grey Storm Sky, Canopy, Lightning & Heavy Rain Design

> Historical original Ocean reference (pre-cleanup). Later V1.2-only setup is [README](../README.md); any listed legacy asset paths and deployment commands belong to the preserved previous commit, not the active game. Title media provenance remains relevant only where used.


Client-side cosmetic weather slice for the stormy ocean. It owns the sky mood, grey cumulonimbus canopy cards, lightning, heavy layered rain, sea splashes, low mist, distant rain-curtain cards, optional delayed local thunder, `Workspace.GlobalWind`, and the Lighting/Atmosphere/post response. It does **not** own the ocean mesh, wave simulation, foam shading, or gameplay; it only publishes wind/storm hints.

| Deliverable | Path |
| --- | --- |
| Client ModuleScript (main) | `src/storm/StormWeather.luau` |
| Presets / tuning data | `src/storm/StormPresets.luau` |
| Grey storm cloud/sky PNGs + rain curtain | `assets/storm_grey/*.png` |
| Rain/splash/lightning sprites (previous set) | `assets/storm/*.png` |
| Design + integration doc (this file) | `docs/STORM_DESIGN.md` |

Direction (2026-12 rebuild): **realistic grey-blue storm**, not stylised blue fantasy. One cohesive, massive dark blue-grey turbulent canopy fills the upper sky (a few large overlapping cards instead of a ring of scattered toy clouds), cold silver-blue upper highlights, deep navy/charcoal bases, heavy cool grey fog, darker-but-readable daytime (not night), intense grey rain. The 3D hero clouds (Blender) are handled separately by the parent; this module's painted card deck can be disabled with `cloudsEnabled = false`.

---

## 1. Palette and look

Fixed sRGB values shared by `StormPresets.luau` and this doc.

### 1.1 Grey storm palette

| Role | Hex | RGB | Where |
| --- | --- | --- | --- |
| Cloud shadow 1 | `#111D30` | 17, 29, 48 | Deep charcoal navy bases (band 1) |
| Cloud shadow 2 | `#1C2B40` | 28, 43, 64 | Navy-grey shoulders/base (band 2) |
| Cloud mid | `#3D5068` | 61, 80, 104 | Mid slate billows (band 3; palette range `#35485F..#52677D`) |
| Cloud highlight | `#91A9BE` | 145, 169, 190 | Cold silver-blue upper rims (band 4; range `#91A9BE..#C2D2DF`) |
| Cloud opening | `#DCEAF3` | 220, 234, 243 | Pale grey-white gaps / brightest caps (band 5) |
| Horizon haze derive target | `#8FA3B5` | 143, 163, 181 | `FAR_HAZE_COLOR`, mixes horizon bands 30% |
| Canopy dark derive target | `#0D1622` | 13, 22, 34 | `CANOPY_DARK_COLOR`, mixes canopy bands 36% |
| Storm `cardTint` | `#D2D9DF` | 210, 217, 223 | Neutral grey-blue multiplier on painted cloud cards |
| Overcast `cardTint` | `#E2E6EA` | 226, 230, 234 | — |
| Calm `cardTint` | `#F0F3F6` | 240, 243, 246 | — |
| Storm fog `Atmosphere.Color` / `Decay` | `#8B9CAC` / `#4E5D6C` | 139, 156, 172 / 78, 93, 108 | Heavy cool grey fog |
| Storm CC tint | `#D4DEE6` | 212, 222, 230 | Cool neutral grey grade |
| Rain — near | `#CAD6E2` | 202, 214, 226 | Near streak layer |
| Rain — mid | `#B0BECE` | 176, 190, 206 | Mid streak layer |
| Rain — far sheet | `#A0B0C2` | 160, 176, 194 | Far `rainFar` sprites |
| Splash | `#E2EAF0` | 226, 234, 240 | Flat splash rings |
| Mist | `#A4B2C0` | 164, 178, 192 | Low drifting mist |
| Rain curtain card | `#60788D` | 96, 120, 141 | `CURTAIN_COLOR` ImageColor3 on `rainCurtain` cards |
| Water anchors (unchanged) | `#8FD3FF` / `#3D8BFF` / `#1F5FD0` / `#0A2A78` / `#4FD9E0` / `#F4FBFF` | — | Ocean hints + lightning colours |
| Flash targets | ambient `#C4DEFF`, outdoor `#EDF7FF`, cloud `#E8F5FF`, top `#F4FAFF`, atmosphere `#C9E2FF` | — | Lightning lift only |
| Bolt core / mid / halo | `#F2FBFF` / `#8FD3FF` / `#3D8BFF` | — | Beam stack |

Preset cloud `bands`:

| Band | `calm` | `overcast` | `storm` |
| --- | --- | --- | --- |
| 1 | `#4A5F78` | `#1E2D40` | `#111D30` |
| 2 | `#6C8299` | `#2C3E54` | `#1C2B40` |
| 3 | `#9CB0C2` | `#4E6278` | `#3D5068` |
| 4 | `#C6D5E1` | `#93A7BA` | `#91A9BE` |
| 5 | `#ECF3F8` | `#D3E0EA` | `#DCEAF3` |
| `cardTint` | `#F0F3F6` | `#E2E6EA` | `#D2D9DF` |

### 1.2 Rules

- **Cohesive canopy, fewer cards.** The storm tier builds ~14 large cards total; overlap + coverage 0.62 keeps a continuous canopy with narrow grey openings. `QUALITY` cluster counts are 0 (no geometry lobe clusters).
- **Neutral tint, no blue cast.** `cardTint` is near-neutral grey (`#D2D9DF` storm); painted cloud art carries the grey palette. Lightning is the only saturated-blue/white light event.
- **Restrained glow.** Storm idle Bloom is 0.18 @ threshold 1.70 so only lightning and flash-lit cloud edges bloom. CC saturation is `-0.08` (cool grey grade) while the turquoise pool water stays readable.
- **Heavy grey fog.** Storm Atmosphere density 0.45, haze 3.0, `#8B9CAC`/`#4E5D6C`, startDistance 70; `LightingStyle = Soft` via guarded set.
- **Intense rain, no glow.** Near 400/s, mid 400/s, far sheet 240/s (each at the 400/s emitter cap), splash 100/s, mist 10/s; large sizes, low transparency, `LightEmission = 0`.
- **No hard quads.** Wide lightning beams only enable with a gradient texture; optional rain curtains are soft alpha-gradient PNGs tinted `#60788D` and kept subtle (base alpha 0.34–0.50 × rain factor).

---

## 2. Public API

```lua
local StormWeather = require(game.ReplicatedStorage.OceanShared.StormWeather)

local storm = StormWeather.new(workspace, {
    preset = "storm",            -- "calm" | "overcast" | "storm"
    seed = 314159,               -- same on every client => synced strike timing
    transitionTime = 2.4,
    autoUpdate = true,
    seaLevel = 0,
    quality = "auto",            -- "auto" | "high" | "medium" | "low"
    cloudsEnabled = true,        -- false => skip painted cloud card deck + lobes (e.g. Blender hero clouds)
    thunderClose = "",           -- optional SoundId for near strikes (<= 420 studs)
    thunderFar = "",             -- optional SoundId for far strikes (> 420 studs); both empty => no audio
    textures = {
        rain = "rbxassetid://96239191594774",
        rainFar = "rbxassetid://113339478225988",
        splash = "rbxassetid://109512877850536",
        rainCurtain = "",        -- PENDING upload: assets/storm_grey/rain_curtain.png
        cloudBank = "rbxassetid://110612097648761",
        cloudPuff = "rbxassetid://73255385541025",
        cloudWisp = "rbxassetid://88741848256677",
        cloudCeiling = "rbxassetid://121313455807034",
        skySide = "rbxassetid://88441351756671",
        skyUp = "rbxassetid://80154768900085",
        skyDown = "rbxassetid://130165588077738",
        lightningCore = "rbxassetid://140500783287783",
        lightningGlow = "rbxassetid://110529699924620",
    },
    onOceanHint = function(hint) end,
})
storm:start()
```

### 2.1 Controller methods

| Method | Returns | Behaviour |
| --- | --- | --- |
| `:start()` | `boolean` | Builds lazily, snapshots Lighting/GlobalWind/attributes, applies preset, connects `Heartbeat` when `autoUpdate`. Idempotent; `false` after destroy. |
| `:stop()` | `()` | Disables/clears emitters, stops thunder + clears pending queue, hides bolts, restores Lighting/GlobalWind/attributes, detaches owned effects, hides root, disconnects Heartbeat. Reusable. |
| `:setPreset(name, blendTime?)` | `boolean` | Smooth blend (default `transitionTime` 2.4 s; `0` snaps); re-primes lightning schedule. Unknown names return `false`. |
| `:update(dt)` | `()` | Manual advance for `autoUpdate = false`; no-op stopped/destroyed; `dt` clamped `[0, 0.1]`. |
| `:triggerLightning(target?)` | `boolean` | Local demo strike (camera-framed or explicit finite `Vector3`); also schedules local thunder if configured. |
| `:getWind()` | `WindSample` | `{ direction, speed, storminess, gust }`, gust −1..1. |
| `:getPreset()` | `PresetName` | Current target preset. |
| `:isRunning()` | `boolean` | True between start and stop/destroy. |
| `:destroy()` | `()` | Stop + restore + destroy root folder and owned Lighting effects; inert afterwards. |

### 2.2 Options

| Key | Type | Default | Notes |
| --- | --- | --- | --- |
| `preset` | `"calm" \| "overcast" \| "storm"` | `"storm"` | Invalid falls back to `"storm"`. |
| `seed` | `number` | `314159` | Must match across clients for synced strikes. |
| `transitionTime` | `number` | `2.4` | Seconds. |
| `autoUpdate` | `boolean` | `true` | `false` => caller drives `:update(dt)`. |
| `seaLevel` | `number` | `0` | Splash/mist/lightning/curtain reference Y. |
| `quality` | `"auto" \| "high" \| "medium" \| "low"` | `"auto"` | `"auto"` => `"medium"` on touch-only devices, else `"high"`. |
| `cloudsEnabled` | `boolean` | `true` | `false` skips cloud cards, lobes and cloud deck updates (folders not created). Rain, splashes, mist, curtains, lightning, thunder and hints still run. |
| `thunderClose` | `string?` | `""` | Optional SoundId. Near strikes (<= 420 studs) or all strikes when `thunderFar` empty. Empty => skipped. |
| `thunderFar` | `string?` | `""` | Optional SoundId for strikes > 420 studs. Both empty => no `ThunderAudio` folder or Sounds created. |
| `textures` | `TextureOptions` | `{}` | Empty string = absent. |
| `onOceanHint` | `(OceanHint) -> ()` | `nil` | Max 10 Hz; throwing callback warned once then disabled. |

### 2.3 Texture keys

| Key | Source PNG | Used for | Fallback when absent |
| --- | --- | --- | --- |
| `rain` | `assets/storm/rain_streak.png` | Near + mid streak emitters | Default sparkle squashed |
| `rainFar` | `assets/storm/rain_sheet.png` | Far sheet emitter (`FacingCamera`) | Far emitter uses streak mode + `rain` |
| `splash` | `assets/storm/rain_splash.png` | 4 splash-ring emitters | Default sparkle on flat pads |
| `rainCurtain` | `assets/storm_grey/rain_curtain.png` | 4–6 distant vertical rain-curtain cards (ring 260–420 studs) | Curtain layer skipped entirely |
| `cloudBank` | `assets/storm_grey/cloud_strip.png` | Horizon ring cards | Horizon cards skipped |
| `cloudPuff` | `assets/storm_grey/cloud_puff.png` | Tower + canopy cards | Uses `cloudBank` |
| `cloudWisp` | `assets/storm_grey/cloud_wisp.png` | Foreground scud card | Uses `cloudPuff` -> `cloudBank` |
| `cloudCeiling` | `assets/storm_grey/cloud_ceiling.png` | Overhead ceiling card | Uses `cloudBank` |
| `skySide` / `skyUp` / `skyDown` | `assets/storm_grey/sky_side.png`, `sky_up.png`, `sky_down.png` | Sky cube faces (side fills 4 faces) | Requires all three; otherwise untouched |
| `lightningCore` | `assets/storm/lightning_core.png` | Core beams | Solid white narrow beam |
| `lightningGlow` | `assets/storm/lightning_glow.png` | Mid + halo beams | Halo disabled if glow missing; mid solid cyan |

**Upload status / asset IDs** (read from `_asset_ids.json` on 2026-12-21):
- Ready: `StormGrey_cloudBank` 110612097648761 · `StormGrey_cloudCeiling` 121313455807034 · `StormGrey_cloudPuff` 73255385541025 · `StormGrey_cloudWisp` 88741848256677 · `StormGrey_skySide` 88441351756671 · `StormGrey_skyUp` 80154768900085 · `StormGrey_skyDown` 130165588077738
- Existing rain/lightning: `rain` 96239191594774 · `rainFar` 113339478225988 · `splash` 109512877850536 · `lightningCore` 140500783287783 · `lightningGlow` 110529699924620
- **PENDING upload:** `assets/storm_grey/rain_curtain.png` (512×1024 RGBA) → `textures.rainCurtain` (leave `""` until uploaded; parent to add e.g. `StormGrey_rainCurtain` to `_asset_ids.json`).

---

## 3. Architecture

### 3.1 Lifecycle, ownership, restoration

- Root folder `StormWeather_<serial>_<serverTimeStamp>` tagged `StormWeather` under `parent` while running; children: `CloudCards/`, `CloudVolumes/` (only when `cloudsEnabled`), `RainCurtains/` (only when `rainCurtain` supplied), `Weather/` (`RainNear`, `RainMid`, `RainSheet`, `SplashPad_1..4`, `MistVolume`, `Lightning/`, `ThunderAudio/` only when thunder IDs supplied).
- Owned Lighting effects (`Atmosphere`, `BloomEffect`, `ColorCorrectionEffect`, `DepthOfFieldEffect`, optional `Sky`) are tagged `StormWeather`, parented to `Lighting` only while running, detached (`Parent = nil`) while stopped, destroyed only on `:destroy()`. Existing ones are reused, snapshotted and restored.
- Snapshots include `Lighting` properties, owned/reused effect properties, Sky textures, `Workspace` attributes written by this module, and `Workspace.GlobalWind`. All restored on `:stop()`/`:destroy()`.
- Built geometry persists across `:stop()`/`:start()`; `:start()` snapshots fresh values each session.

### 3.2 Cloud deck (painted cards)

Each card = transparent anchored `Part` + `SurfaceGui` (Front; ceiling Bottom; `LightInfluence = 0`, `Brightness = 1` for flash multiplier, small fixed `CanvasSize`) + `ImageLabel` (`ScaleType = Stretch`, `ImageTransparency = 1 - alpha`, `ImageColor3 = cloud.cardTint`). Deck follows the camera in XZ; cards face the camera; ceiling spins slowly; cards breathe/roll/drift.

| Layer | Kind | Texture key | Canvas | Cards high / med / low | Orbit radius | Centre Y | Card W × H | Threshold | Base opacity |
| --- | --- | --- | --- | --- | --- | --- | --- | --- | --- |
| Horizon bank | ring Front | `cloudBank` | 768×384 | **7 / 5 / 4** | 360–405 | 106–124 | 440–520 × 0.5W | 0.08 | 0.97 |
| Mid towers | ring Front | `cloudPuff` | 512×256 | **3 / 2 / 0** | 186–228 | 116–150 | 215–275 × 0.5W | 0.40 | 0.90–0.96 |
| Upper canopy | ring Front | `cloudPuff` | 512×256 | **2 / 1 / 1** | 104–140 | 188–212 | 290–360 × 0.5W | 0.52 | 0.92–0.97 |
| Overhead ceiling | horizontal Bottom | `cloudCeiling` | 768×768 | **1 / 1 / 0** | overhead | 212 (spin +0.0050) | 640 × 0.2 × 640 | 0.44 | 0.95 |
| Foreground scud | ring Front | `cloudWisp` | 512×256 | **1 / 0 / 0** | 84–126 | 56–84 | 150–205 × 0.5W | 0.58 | 0.82–0.92 |
| **Total cards** | — | — | — | **14 / 9 / 5** | — | — | — | — | — |

Visibility: `alpha = coverageAlpha(coverage, threshold) × baseOpacity`, `coverageAlpha = smoothstep(clamp((coverage − threshold + 0.12) / 0.24, 0, 1))`. Cards hide via `ImageTransparency = 1` (never destroyed). With storm coverage 0.62: horizon/tower/ceiling1 full, canopy ~0.98, ceiling2 n/a, scud ~0.62 × base. Overcast 0.56: horizon/tower full, canopy ~0.74, ceiling ~0.74, scud ~0.26. Calm 0.42: horizon full, tower ~0.5, canopy/ceiling tiny, scud hidden. Geometry lobe clusters (`QUALITY.*Clusters = 0`) are unused by default; templates remain for opt-in.

Lightning lift (dirty frames only): `globalLift = boltEnv × 0.34`; sheet adds `sheetEnv × facing² × 0.62`. Cards get `SurfaceGui.Brightness = 1 + clamp(localLift, 0, 1.2) × 1.15`; lobe volumes lerp toward `#E8F5FF`.

### 3.3 Distant rain-curtain cards (`textures.rainCurtain`)

- 6 / 5 / 4 cards (high/medium/low) under `<root>/RainCurtains`, each `Part ("RainCurtain")` + `SurfaceGui` (`CanvasSize = 256×512`, `LightInfluence = CURTAIN_LIGHT_INFLUENCE` (0; unlit, change to 1 to test lit response), `LightInfluence` constant at top of module) + `ImageLabel` (`ImageColor3 = #60788D`, `ScaleType = Stretch`).
- Ring radius 260–420 studs around camera, card width 60–120, height 150–260, bottom Y 0–20, top clamped near cloud base 120–200 (so they hang from the cloud deck toward the sea). Wind-slanted roll −0.07..−0.15 rad, slow drift 0.0012–0.0026 rad/s, gentle sway/breathing, always facing camera horizontally (upright billboards).
- Alpha = `coverageAlpha(coverage, threshold 0.28–0.42) × baseOpacity (0.34–0.50) × rainFactor`, `rainFactor = clamp(rain.farRate / 220, 0, 1) × quality.rateScale` → full in storm high, faint in overcast, hidden in calm. Hidden cards set `ImageTransparency = 1`. Sheet/bolt lifts brighten them slightly (`CURTAIN_FLASH_BOOST = 0.55`).
- The gradient (fade in at top under cloud base, strongest upper-middle, fade to sea, zero-alpha borders) is baked in `rain_curtain.png`; RGB is near-white so `ImageColor3` supplies `#60788D`.
- Skipped completely if `textures.rainCurtain` is empty.

### 3.4 Lightning

Deterministic, server-clock synced, no server scripts: schedule blocks of 120 s seeded from `seed` and `Workspace:GetServerTimeNow()`, events after `now + 0.02 s` primed on start/preset change; max 3 events/frame, > 1.6 s late skipped. `storm` 7.5–16 s gaps, sheet chance 0.34; `overcast` 24–44 s, sheet chance 0.62; `calm` disabled.

- Pooled rig under `Weather/Lightning`: `BoltAnchor`, 26 `Attachment`s, 24 segments × 3 `Beam`s (72 total), `StrikeLight` + `PointLight` (Range 240, no shadows). Zero per-strike instance creation.
- Bolt path: camera-framed target 290–660 studs, cloud start radius clamp 290–440, Y 150–184 (clamped target+80..280), 9–11 main segments, 2–4 branches × 3 segments, bounded by `MAX_POINTS = 26`, `MAX_SEGMENTS = 24`.
- Beam stack widths (at widthScale 1): Core 6.4 white `#F2FBFF`, Mid 19 cyan `#8FD3FF`, Halo 46 blue `#3D8BFF`. Halo only renders when `lightningGlow` or `lightningCore` texture is present (`pool.hasHalo`), preventing hard quads. Textures use `TextureMode = Stretch`.
- Multi-stage pulse: bolt total 0.52 s, beams hidden at 0.40 s, 3 flicker pulses (envelope in `BOLT_ENVELOPE`); sheet flash 0.90 s (`SHEET_ENVELOPE`), directional cloud brightening, no beams. Flash lift = `clamp(boltEnv + 0.75 × sheetEnv, 0, 1.6)` drives Lighting/Atmosphere/Bloom/CC/Sky/cloud brightness/tint.
- `triggerLightning(target?)` fires a local manual bolt (also schedules thunder if configured).

### 3.5 Optional local thunder

- Enabled only when `thunderClose` and/or `thunderFar` is a non-empty SoundId; otherwise no `ThunderAudio` folder, Sounds, or per-frame work (early return).
- 4 pooled `Sound` instances under `Weather/ThunderAudio`; round-robin reuse; no per-strike Instance creation.
- On each bolt start (`startBolt`), distance from camera to strike target is computed:
  - delay = `distance / 1225` seconds (sound ≈ 1225 studs/s),
  - SoundId = `thunderClose` if `distance <= 420` (or if `thunderFar` empty), else `thunderFar` (fallback to whichever is provided),
  - volume = `clamp(1.05 − distance/950 × 0.78, 0.22, 1.0) × (0.85 + 0.15 × energy)`,
  - PlaybackSpeed = 0.94 for far (> 420), else 1.0.
- Refresh ticks decrement pending delays (queue capped at 8) and play due entries with `SoundService:PlayLocalSound(sound)` (pcall; falls back to `sound:Play()`). `:stop()`/`:destroy()` clear the queue and stop all pool sounds.
- Sheet flashes do not schedule thunder; only lightning bolts do.

### 3.6 Rain, splashes, mist

Three camera-local rain hosts rotated to the slanted fall direction, four flat splash pads, one mist host at `seaLevel + 3.0`. All emitters `LightEmission = 0`, `LightInfluence = 0.4–0.5`, `LockedToPart = false`.

| Layer | Host | Placement | Key | Rate storm high | Size | Transparency (storm) |
| --- | --- | --- | --- | --- | --- | --- |
| Near streaks | `RainNear` 140×84×26 | cam + fwd 16 + Y26 | `rain` | 400/s | 0.68 (`Squash` −4.4) | 0.40 |
| Mid streaks | `RainMid` 220×120×40 | cam + fwd 30 + Y32 | `rain` | 400/s | 0.58 (`Squash` −5.0) | 0.52 |
| Far sheet | `RainSheet` 280×140×50 | cam + fwd 46 + Y36 | `rainFar` | 240/s | 18 stud sprite | 0.62 |
| Splash rings (4 pads) | `SplashPad_1..4` 72×0.2×72 | 2×2 grid around cam | `splash` | 100/s total (25/pad) | 1.55 ring | 0.22 |
| Low mist | `MistVolume` 180×2×180 | `seaLevel + 3` | — | 10/s | 16 | 0.88 |

- Rate per emitter = `clamp(presetRate × quality.rateScale, 0, quality.maxEmitterRate)`: high scale 1.0 cap 400; medium scale 0.55 cap 180; low scale 0.28 cap 96 (`enableFarSheet = false`, `enableMist = false` on low).
- Prewarm on emitter enable via `FastForward` with `Emit` fallback. Rate blending with preset transitions fades layers in/out.
- Storm high spawn total ≈ 400 + 400 + 240 + 100 + 10 = 1150/s; overcast 100 + 150 + 55 + 22 + 2 = 329/s (× rateScale on lower tiers).

### 3.7 Lighting, Atmosphere, post

Applied only on first frame, preset transitions, and flashes (steady-state frames do no environment writes). `LightingStyle = Soft` and `PrioritizeLightingQuality = true` set via pcall/existence guards and snapshotted.

| Property | `calm` | `overcast` | `storm` |
| --- | --- | --- | --- |
| `ClockTime` | 14.0 | 15.2 | 16.2 |
| `Brightness` | 2.30 | 1.70 | 1.28 |
| `Ambient` | `#8DA3B8` | `#6E8196` | `#4A5A6C` |
| `OutdoorAmbient` | `#C2D3E2` | `#A3B5C6` | `#7B8C9E` |
| `ColorShift_Top` / `Bottom` | `#DCE9F3` / `#3E5A72` | `#C6D4E0` / `#2E4052` | `#A9BAC9` / `#1B2836` |
| `EnvironmentDiffuseScale` / `SpecularScale` | 0.55 / 0.60 | 0.42 / 0.16 | 0.28 / 0.06 |
| Atmosphere `Density` / `Offset` | 0.16 / 0.04 | 0.28 / 0.07 | **0.45 / 0.08** |
| Atmosphere `Color` / `Decay` | `#B4CBDD` / `#6B859C` | `#A9BAC8` / `#687A8B` | `#8B9CAC` / `#4E5D6C` |
| Atmosphere `Glare` / `Haze` / `StartDistance` | 0.06 / 1.30 / 230 | 0.05 / 2.00 / 140 | 0.02 / **3.00 / 70** |
| Bloom `Intensity` / `Size` / `Threshold` | 0.20 / 24 / 1.20 | 0.22 / 24 / 1.50 | 0.18 / 24 / 1.70 |
| CC `Brightness` / `Contrast` / `Saturation` / `Tint` | 0.02 / 0.05 / 0.00 / `#EBF2F7` | 0.01 / 0.08 / −0.02 / `#E0E7ED` | −0.02 / 0.12 / **−0.08** / `#D4DEE6` |
| SunRays `Enabled` / `Intensity` / `Spread` | true / 0.08 / 0.95 | true / 0.05 / 0.90 | true / 0.02 / 0.85 |
| DoF `Enabled` | false | false | true (far 0.05, focus 80, radius 160) |
| Sky | stars 0, celestial off, angular sizes 0 | same | same |

Flash lift: Brightness +2.6×lift; Ambient/Outdoor/Top lerp to flash targets; Bloom +1.6×lift and threshold `max(0.55, preset − 0.75×lift)`; CC brightness +0.17×lift, tint→`#F4FAFF`; Atmosphere color→`#C9E2FF`, Glare +0.22×lift, Haze +1.10×lift; SunRays +0.04×lift.

### 3.8 Wind, GlobalWind, ocean handshake

- `sampleWind(preset, simTime)`: `gust = 0.6 sin(0.72t) + 0.4 sin(1.93t + 1.3)`; direction rotated ±5.5°×gust; speed = `wind.speed × (1 + gustAmplitude × gust)`.
- `Workspace.GlobalWind` is set on each 10 Hz hint tick while running to `Vector3(dir.X, 0, dir.Z) * speed` (horizontal gusting wind). Previous value is snapshotted on first write and restored on stop/destroy. `GLOBAL_WIND_SCALE = 1.0` at top of module.
- Workspace attributes (client-local, restored on stop): `StormWindDir`, `StormWindSpeed`, `Storminess`, `StormPreset`, `StormOceanTint`, `StormOceanTintStrength`, `StormFoamBoost`, `StormWaveBoost`, `StormLightningFlash`, `StormSheetFlash`.
- `onOceanHint(hint)` callback at same cadence: `{ preset, tint, tintStrength, foamBoost, waveBoost, windDirection, windSpeed, storminess }`.

Preset summary (wind/ocean/lightning):

| Key | `calm` | `overcast` | `storm` |
| --- | --- | --- | --- |
| Cloud coverage | 0.42 | 0.56 | **0.62** |
| Cloud drift / breath amp / speed | 0.55 / 1.1 / 0.28 | 0.80 / 1.9 / 0.36 | 1.0 / 2.8 / 0.46 |
| Wind speed / storminess / gustAmplitude | 10 / 0.18 / 0.12 | 20 / 0.52 / 0.24 | 30 / 0.92 / 0.36 |
| Wind direction | `(-0.86, 0, 0.50).Unit` | `(-0.84, 0, 0.54).Unit` | `(-0.88, 0, 0.47).Unit` |
| Lightning enabled / gap (s) | false / 38–70 | true / 24–44 | true / 7.5–16.0 |
| Lightning energy / sheetEnergy / sheetChance | 0.75 / 0.50 / 0.30 | 0.84 / 0.72 / 0.62 | 1.00 / 0.90 / 0.34 |
| Bolt distance / yaw jitter | 320–640 / ±40° | 310–650 / ±48° | 290–660 / ±52° |
| Ocean tint strength / foam / wave | 0.08 / 0.90 / 0.82 | 0.12 / 1.15 / 1.15 | 0.16 / 1.50 / 1.35 |
| Rain near / mid / far (raw rates) | 0 / 0 / 0 | 100 / 150 / 55 | **400 / 400 / 240** |
| Splash / mist | 0 / 0 | 22 / 2 | **100 / 10** |

---

## 4. Performance budgets

| Resource (storm, textures present) | `high` | `medium` | `low` |
| --- | --- | --- | --- |
| Cloud cards (Part + SurfaceGui + ImageLabel) | **14** (7/3/2/1/1) | **9** (5/2/1/1/0) | **5** (4/0/1/0/0) |
| Cloud lobe volumes | 0 | 0 | 0 |
| Rain curtain cards (when `rainCurtain` supplied) | 6 | 5 | 4 |
| Rain/splash/mist hosts | 8 | 8 | 8 |
| Lightning parts | 2 (+26 Attachments, 72 pooled Beams) | same | same |
| Thunder pool Sounds (only if IDs supplied) | 4 | 4 | 4 |
| **BaseParts total (cards + curtains + hosts + lightning)** | **30** | **24** | **19** |
| Emitters | 8 (near, mid, far, 4 splash, mist) | 8 (mist off) | 8 (far+mist off) |
| Rate caps per emitter | 400/s | 180/s | 96/s |
| Storm spawn rate | 1150/s | ~633/s | ~252/s (near+mid+splash × 0.28; far/mist off) |
| Live particles storm (approx) | ~620 | ~340 | ~120 |
| SurfaceGui canvases high | 14 cloud (≤768²) + 6 curtains (256×512) | 9 + 5 | 5 + 4 |
| Post effects | up to 6 (Atmosphere/Bloom/CC/DoF/existing SunRays/optional Sky) | same | same |

- Per-frame steady state (high, storm): 14 card CFrames + 6 curtain CFrames = 20 transforms, 8 rain/splash/mist host CFrames, 10 Hz hint/GlobalWind writes. No cloud/flash property writes unless a flash or preset blend is active.
- Allocations: no per-frame tables added beyond existing small iteration tables; thunder only allocates a pending entry per bolt and only when IDs are supplied; no per-strike Instances.
- Fill rate is the main cost: fewer cards (14 vs 33 previously) roughly halves card overdraw. Use `quality = "medium"`/`"low"` if a device is fill-bound; `cloudsEnabled = false` removes card cost entirely.

---

## 5. Assets

| File | Size | Key | Purpose |
| --- | --- | --- | --- |
| `assets/storm_grey/cloud_strip.png` | 1024×512 | `cloudBank` | Grey horizon storm bank (uploaded) |
| `assets/storm_grey/cloud_puff.png` | 1024×512 | `cloudPuff` | Grey cumulonimbus cluster for tower/canopy (uploaded) |
| `assets/storm_grey/cloud_wisp.png` | 512×256 | `cloudWisp` | Low torn dark scud (uploaded) |
| `assets/storm_grey/cloud_ceiling.png` | 1024×1024 | `cloudCeiling` | Overhead grey canopy sheet (uploaded) |
| `assets/storm_grey/sky_side.png` / `sky_up.png` / `sky_down.png` | 512×512 | `skySide` / `skyUp` / `skyDown` | Grey-blue storm sky cube gradient (uploaded) |
| `assets/storm_grey/rain_curtain.png` | 512×1024 RGBA | `rainCurtain` | **NEW, upload pending**: soft vertical rain-curtain card (alpha max ~0.6, zero-alpha borders, near-white RGB for `#60788D` tint) |
| `assets/storm/rain_streak.png` / `rain_sheet.png` / `rain_splash.png` / `lightning_core.png` / `lightning_glow.png` | — | rain keys / lightning keys | Existing sprites (IDs above) |

Cloud-card PNG borders fade to alpha 0, so overlapping cards show no rectangular cut lines. `rain_curtain.png` has zero alpha at all four borders and its top/bottom fade baked in.

---

## 6. What the parent must wire / test in Studio

1. **Wire textures** from `_asset_ids.json` (see §2.3). Upload `assets/storm_grey/rain_curtain.png`, add its ID as `textures.rainCurtain` (e.g. key `StormGrey_rainCurtain`). All other keys are ready.
2. **Be aware of `cloudsEnabled`:** set `cloudsEnabled = false` when the Blender hero cloud meshes fully take over the sky; leave `true` otherwise. Rain, splashes, mist, rain curtains, lightning and thunder remain active either way.
3. **Tune `cardTint` / coverage** after seeing the grey PNGs in-engine: storm coverage 0.62, cardTint `#D2D9DF`. If clouds still read blue, lower Atmosphere `Color` blue component or `cardTint` toward neutral; if too dark, raise Lighting `Brightness` (currently 1.28) in small steps.
4. **Check `rainCurtain` cards** in storm: 6 subtle vertical grey-blue shafts at 260–420 studs, slanted, drifting slowly, hidden in calm. If they look too strong/weak, adjust `baseOpacity` range 0.34–0.50 in `buildRainCurtains`, or set `CURTAIN_LIGHT_INFLUENCE = 1` to test lit/fogged response.
5. **Thunder placeholders:** pass `thunderClose` / `thunderFar` SoundIds (not invented here). Until provided, verify no `ThunderAudio` folder exists and no errors occur. With IDs, verify delayed playback (`distance/1225` s) and volume rolloff, and that `:stop()` silences pending/playing thunder.
6. **GlobalWind:** verify `Workspace.GlobalWind` changes with gusts while running and is restored on `:stop()`.
7. **Lightning:** deterministic timing across two clients with same seed/preset; no hard halo quad (requires `lightningGlow`); cloud cards brighten on flash; bolts still emerge at cloud base in a 0.62-coverage canopy.
8. **Rain intensity:** near/mid emitters at 400/s cap on high (engine desktop limit), far 240/s; confirm frame rate on target devices and drop to `quality = "medium"` / `"low"` if needed.
9. **Preset blends / lifecycle / fallback:** `setPreset("overcast")`, `setPreset("calm")` smooth blends; `stop`/`start`/`destroy` clean up owned instances, effects, `GlobalWind`, attributes; `textures = {}` runs without errors (no clouds, no curtains, no halo).
10. **Static checks run here:** see §7.

---

## 7. Verification performed

| Check | Tool | Result |
| --- | --- | --- |
| Luau strict type check | `luau-lsp analyze` (Roblox global defs, Storm sourcemap) | 0 errors (after fixing optional Sound local) |
| Lint | `selene` (`std = "roblox"`, multiple_statements deny, shadowing warn, unscoped_variables deny) | 0 errors, 0 warnings, 0 parse errors |
| Curtain PNG | Pillow/NumPy generator | 512×1024 RGBA, alpha max ~153/255 (~0.6), zero-alpha borders, verified preview composited on dark sky |
| In-Studio runtime | — | Not run by this task (Studio untouched); parent verifies Play visually |

---

## 8. Caveats / limits

- **No Studio verification here:** rendering of grey cards, fog, curtain cards, GlobalWind and thunder must be confirmed in Play by the parent.
- **Rain curtain texture pending upload:** until `textures.rainCurtain` is supplied, the curtain layer is skipped silently.
- **Thunder has no bundled audio:** IDs are placeholders only; no sound assets were invented or uploaded.
- **SurfaceGui cards are unlit (`LightInfluence = 0`)** so they do not receive Atmosphere fog; the grey fog look comes from the painted grey palette + Atmosphere/Bloom/CC on the scene, and flash is applied via `SurfaceGui.Brightness`. Rain curtains also default to `LightInfluence = 0`.
- **Cards are billboards, not volumes:** depth comes from radius/altitude layers, drift, breathing and the optional separate 3D hero cloud meshes. `cloudsEnabled = false` cleanly removes the card deck when those are used.
- **Thunder is local and camera-distance-based:** client-side only, delayed by the local camera-to-strike distance; timing across clients matches for scheduled bolts because scheduling is deterministic, but sound selection/volume depends on each camera.
- **`Workspace.GlobalWind` overwrites any concurrent writer while running** and restores the captured value on stop/destroy.
- **Lightning schedule re-primes on local preset change;** clients must share seed/preset for synced timing. Strike positions are camera-framed per client.
- **Splash rings sit on a flat plane** at `seaLevel + 0.24` (may float/clip slightly on displaced waves); rain does not collide with geometry. Purely cosmetic.
