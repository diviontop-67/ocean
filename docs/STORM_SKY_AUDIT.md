# Storm Sky Implementation Audit (read-only)

> Historical original Ocean reference (pre-cleanup). Later V1.2-only setup is [README](../README.md); any listed legacy asset paths and deployment commands belong to the preserved previous commit, not the active game. Title media provenance remains relevant only where used.


Date: 2026-12-22. Scope: current storm sky implementation vs. the visual /
performance objective, plus duplicate lightning scheduling review.

Method: static read of all files listed under "Sources"; live Studio check in
**Edit** mode (`81bc1f57-d52a-4813-92af-dfab000c3563`) for current scripts and
Lighting baseline. Runtime hierarchy is inferred from code (Studio is in Edit,
no play DataModel live). Known live playtest result supplied by main agent:
`Lighting.EnvironmentDiffuseScale / EnvironmentSpecularScale` read **1.00 / 1.00**
in storm. Items marked `[INFERENCE]` are code-derived, not measured.

Sources read:
`src/storm/StormWeather.luau`, `src/storm/StormSkyMotion.luau`,
`src/storm/StormSkyConfig.luau`, `src/storm/StormPresets.luau`,
`src/storm/StormAudio.luau`, `src/client/StormOceanClient.luau`,
`src/client/StormLightningClient.luau`, `src/server/StormLightningServer.luau`,
`src/shared/StormLightningData.luau`, `src/water/StormOceanRenderer.luau`
(only flash-attribute consumers), `tools/sync_storm_ocean.sh`,
`docs/STORM_SKY.md`, `docs/STORM_OCEAN.md`, `docs/STORM_DESIGN.md`.

### Snapshot note — files changed during the audit (in flight)

Other workers modified files while this audit ran:
`src/storm/StormWeather.luau` (04:27, **3731 → 3873 lines**; 04:35 added the
`ReplicatedStorage` import; 04:40 fixed the `startT` strict type),
`src/client/StormOceanClient.luau` (04:30, +`resolveQualityTier`),
`src/client/StormLightningClient.luau` (04:29, distant C2C bolt style).
Unchanged during the audit: `StormPresets.luau` (03:42), `StormSkyConfig.luau`
(02:48), `StormSkyMotion.luau` (01:48), `StormAudio.luau`, `StormLightningServer.luau`,
`StormLightningData.luau`, `tools/sync_storm_ocean.sh`.

Sections 1.1–1.6 and defect entries in §2 cite StormWeather line numbers from
the first full read unless explicitly marked in-flight/04:35/04:40 (the file
grew after line ~2054, so later function line numbers are shifted in the live
file; function names are unchanged). Current in-flight locations (04:40):
`ensureExternalLightning` `:3216-3243`, `disconnectExternalLightning`
`:3245-3252`, `applyExternalLightning` `:3254-3289`, `consumeExternalLightning`
`:3291-3306`, unified-mode switch in `refresh` `:3363-3390`;
`ActiveBolt.external` `:318-324`;
`resolveQualityTier` in `StormOceanClient.luau:33-40`; distant C2C bolt styling
in `StormLightningClient.luau:409-418,514-571,765-773`. Where a finding has
already been addressed in flight, the defect entry below says so explicitly;
the audit records the state found and residual gaps.

---


## 1. Current implementation audit

### 1.1 Quality tiers and card counts

Tier table: `src/storm/StormWeather.luau:528-588`. `resolveQuality`
(`StormWeather.luau:622-634`): explicit `high|medium|low` honored; otherwise
touch-only → medium, else high. Quality is resolved once in `new`
(`StormWeather.luau:1915`); no runtime setter.

Counts below are the cards actually built with the textures passed by
`StormOceanClient.luau:43-60` (all required textures non-empty; `mammatus=""`
and `scudRagged=""` disable those two layers, and their tier counts are already 0).

| Layer / Part name | Folder | Tier high / med / low | Placeholder / geometry (code) |
|---|---|---|---|
| `CanopyCeiling` (ceiling) | CloudCards | **0 / 0 / 0** | builder at `StormWeather.luau:1322-1370`, unreachable |
| `HorizonBank` (horizon) | CloudCards | **5 / 4 / 3** | ring 1240–1500 studs, 1200–1720 wide, 3–4:1 (`:1375-1409`) |
| `StormWallTower` (wall) | CloudCards | **5 / 4 / 3** | ring 1060–1320 studs, 350–740 wide (focus-weighted −Z) (`:1414-1448`) |
| `StormWallAnvil` (anvil) | CloudCards | **3 / 3 / 2** | arc ±1.35 rad around −Z, radius 1150–1420, y 880–1140 (`:1452-1485`) |
| `StormWallRainCore` (core) | RainCurtains | **3 / 3 / 2** | radius 900–1080, 170–340 × 360–600, dark slate tint (`:1491-1522`) |
| `CanopyMass` (canopy) | CloudCards | **3 / 3 / 2** | radius 660–900, bases y 330–470, 1500–1950 wide (`:1526-1561`) |
| `ShelfFront` (shelf) | CloudCards | **2 / 2 / 2** | arc 4.2 rad, radius 760–960, 1650–2000 wide, 3:1 (`:1569-1599`) |
| `MammatusPatch` (mammatus) | CloudCards | **0 / 0 / 0** | builder `:1603-1633`, texture also `""` |
| `ScudRagged` (scud) | CloudCards | **0 / 0 / 0** | builder `:1637-1671`, texture also `""` |
| `RainCurtain` (curtain) | RainCurtains | **3 / 2 / 2** | radius 300–460, 70–140 × 150–260 (`:1674-1709`) |
| `FarRainCurtain` (farCurtain) | RainCurtains | **4 / 4 / 3** | radius 620–900, 54–260 wide (`:1711-1751`) |
| **Cloud cards total** | | **18 / 16 / 12** | |
| **Curtain cards total** | | **10 / 9 / 7** | |
| **All cards total** | | **28 / 25 / 19** | |

Note: `docs/STORM_SKY.md:42-60,138-141` documents 44/29/20 (cloud 31/20/13,
curtain 13/9/7), `CanopyCeiling 2/1/1`, `ScudRagged 4/2/0`, `MammatusPatch 2/1/0`
— all stale (see §2.4).

### 1.2 How cards are built, tinted, flashed

- **Host part + SurfaceGui**: `newCardPart` (`StormWeather.luau:927-967`) makes a
  0.2-stud-thick Part (`Anchored=true`, `CanCollide/CanQuery/CanTouch=false`,
  `CastShadow=false`, `Transparency=1`, SmoothPlastic), a `SurfaceGui`
  (`Face=Front` or `Bottom` for ceiling, `AlwaysOnTop=false`,
  `ClipsDescendants=false`, `LightInfluence=0`, `Brightness=1`,
  `SizingMode=FixedSize`, `CanvasSize` per layer, `MaxDistance=0`,
  `PixelsPerStud=1`) and one `ImageLabel` (`ScaleType=Stretch`,
  `BackgroundTransparency=1`, initial `ImageTransparency=1`).
  Curtains use the same builder with `CurtainGui` (`:1276-1280`).
- **Canvas sizes** (`StormWeather.luau:447-457`): horizon 1024×256, canopy/shelf
  fallback 768×384, tower 512×1024, anvil 1024×384, shelf 1536×512, mammatus
  1024×512, scud 1024×256, curtain 512×1024, canopy-ceiling 1024×1024.
  `cardCanvas(aspect)` picks by aspect (`:1188-1197`).
- **Textures**: `StormOceanClient.luau:43-60` passes `rain`, `rainFar`,
  `splash`, `rainCurtain`, `cloudBank`, `cloudPuff`, `cloudWisp`,
  `cloudCeiling`, `skySide/Up/Down`, `lightningCore/Glow`; new composition keys
  fall back to `StormSkyConfig.Assets` (`StormSkyConfig.luau:79-88`) for
  `canopyCeiling`, `stormTower`, `stormAnvil`, `shelfCloud`, `rainCurtainWide`.
  `mammatus=""` and `scudRagged=""` at `StormOceanClient.luau:57-60`.
- **Tint**: per-card `tintMul = tintMulFor(scale, cool)` (random ±0.025, cool
  channel bias; `StormWeather.luau:1250-1258`), multiplied by
  `preset.cloud.cardTint` (`StormSkyMotion.luau:344-357`). Curtains/core cards
  set `usePresetTint=false` with fixed grey/slate tints
  (`StormWeather.luau:373-380`).
- **Visibility**: `alpha = coverageAlpha(coverage, threshold) * baseOpacity`
  (`StormSkyMotion.luau:44-47,317-319`), applied as uniform
  `label.ImageTransparency = 1 - alpha`. `rainCoupled` cards multiply by
  `rainFactor = clamp(preset.rain.farRate/220, 0, 1)` (`StormSkyMotion.luau:271,319-320`).
  Storm coverage 0.84 (`StormPresets.luau:480`) saturates all thresholds
  (0.06–0.58), so every built card sits at its full `baseOpacity` in storm.
- **Flash**: `StormSkyMotion.update` lifts `gui.Brightness`:
  `Brightness = 1 + clamp(boltEnv*0.34*flashWeight + sheetEnv*facing²*sheetWeight*0.62, 0, 1.2) * boost`
  with `boost = 1.15` cloud / `0.55` curtain (`StormSkyMotion.luau:331-372`,
  `StormSkyConfig.luau:90-97`). Wall/anvil have highest weights
  (`StormWeather.luau:1432-1433,1468-1469`). Only written when
  `visualDirty` and delta ≥ 0.004 (`StormSkyMotion.luau:316,339-371`).
- **Motion**: `StormSkyMotion.update` (`StormSkyMotion.luau:253-376`) runs one
  flat loop; ring cards orbit camera (`CFrame.lookAt`), curtains are rolled to
  `fallDirection(preset)` (`:301-305`), ceiling cards lock above the camera;
  drift is closed-form from `windClock`/`windClockBetween` (`:183-197`) with
  `gustWave` (`:141-146`). Layer drift/bob/roll table: `StormSkyConfig.luau:106-118`.
  `updateEvery` skips CFrame publication (not loop iteration) on high/medium/low
  (`StormSkyMotion.luau:281-312`).

### 1.3 Lighting / Atmosphere / Bloom / ColorCorrection / Skybox

Storm preset: `src/storm/StormPresets.luau:476-596`. `applyEnvironment`
(`StormWeather.luau:2334-2415`) applies these values (with flash lift) plus
`LightingStyle=Realistic` and `PrioritizeLightingQuality=true`
(`StormWeather.luau:2262-2277`).

| Area | Storm preset value | Source |
|---|---|---|
| ClockTime / Brightness | 15.20 / 2.05 | `StormPresets.luau:494-495` |
| Ambient / OutdoorAmbient | `#2C3A4A` / `#708498` | `:496-497` |
| ColorShift Top / Bottom | `#BACCDE` / `#1A2838` | `:498-499` |
| EnvironmentDiffuseScale / Specular | **54 / 23** (clamped 1.0 / 1.0) | `:500-501` |
| GlobalShadows | true | `:502` |
| Atmosphere | density 0.32, offset 0.09, color `#8C9EB0`, decay `#526274`, glare 0.03, haze 2.20, startDistance 85 | `:504-511` |
| Bloom | intensity 0.055, size 20, threshold 2.55 | `:513-517` |
| ColorCorrection | brightness 0, contrast 0.14, saturation −0.08, tint `#D6E2EE` | `:519-523` |
| SunRays | disabled, intensity 0, spread 0.70 | `:525-528` |
| DepthOfField | enabled, far 0.05, focus 80, inFocus 160, near 0 | `:530-534` |
| Sky | stars 0, celestial false, sun/moon angular 0; if `skySide/Up/Down` passed, all four side faces + up + down are overwritten with those textures | `:536-541`, `StormWeather.luau:2403-2425` |
| Flash response | Brightness +2.6·lift; Ambient/Outdoor/ColorShiftTop/Atmosphere color/Bloom intensity+1.6/threshold−0.75/CC brightness+0.17/DOF untouched | `StormWeather.luau:2339-2400` |

Overcast (`StormPresets.luau:336-462`): coverage 0.72, brightness 1.70,
diffuse 0.42, specular 0.16, haze 2.15, bloom 0.11/threshold 1.95, lightning
26–50 s; calm (`:205-330`): daylight, rain/lightning off, diffuse 0.55, spec 0.60.

Live Edit baseline (no play running): the place already contains an existing
`Sky` (default Roblox skybox `SkyboxUp=rbxassetid://6412503613`,
`SkyboxBk=rbxassetid://6444884337`, `StarCount=3000`,
`CelestialBodiesShown=true`), `SunRays` (enabled 0.08), `Atmosphere`
(density 0.28, haze 1.6, startDistance 0), `Bloom` (0.45 / 1.75), disabled
`DepthOfField`, and `ColorCorrectionEffect` named `OceanColorCorrection`.
`resolveEnvironment` (`StormWeather.luau:2122-2215`) adopts these existing
instances (`owned=false`), overwrites them while running, snapshots and restores
on stop (`:2237-2259`, `:2281-2300`).

### 1.4 Rain emitters and curtains

Built in `ensureBuilt` (`StormWeather.luau:2243-2257`), configured in
`applyRainState` / `applySplashState` / `applyMistState` (`:2476-2648`).

| Node (Weather/) | Shape / placement | Emitter config (storm + high tier) |
|---|---|---|
| `RainNear` | box 120×84×16, 30 studs forward, y+26 (`:428-431`) | `RainNearEmitter`, VelocityParallel squash −6.5, speed 200, lifetime 0.34–0.48, size 0.44, rate clamp(200×0.82,0,320)=164/s, texture `rain_streak` (`:2476-2502`) |
| `RainMid` | box 220×120×28, 48 forward, y+32 (`:432-433`) | `RainMidEmitter`, same streak setup but preset mid values, rate 229.6/s (`:2520-2529`) |
| `RainSheet` | box 300×150×40, 74 forward, y+36 (`:434-435`) | `RainSheetEmitter`, FacingCamera when `rainFar` texture present, Rotation tracks fall slant minus 16.5° (`:2504-2529`, `:2678-2692`), rate 114.8/s high / 0 low |
| `SplashPad_1..4` | 72×0.2×72 pads around camera, sea+0.24 (`:1073-1102`, `:2700-2705`) | `SplashEmitter`, VelocityPerpendicular flat rings, total rate 36.1/s split 4, short lifespan (`:2569-2600`) |
| `MistVolume` | 180×2×180, y=sea+3, oriented to wind, gust drift ±10 studs (`:1104-1142`, `:2707-2724`) | `MistEmitter` (rate 9.84/s, life 3.6–5.4, size 20) + `MistNearEmitter` (rate 14.76/s, life 1.2–2.0, size 11–12) (`:2602-2648`) |
| `RainCurtain` / `FarRainCurtain` / `StormWallRainCore` | camera-facing cards, rolled to fall vector (`:1674-1751`) | SurfaceGui alpha; no particles |

### 1.5 Audio

- `StormAudio.luau` is the active soundscape, started by `StormLightningClient.luau:183-196`.
  Modern Audio API (`AudioPlayer/AudioEmitter/AudioListener/AudioDeviceOutput/Wire/AudioFader/AudioCompressor`)
  with legacy `Sound`/`SoundGroup` fallback (`StormAudio.luau:19-24,437-806`).
- Continuous beds: `wind_low`, `wind_high`, `storm_rumble`, `rain_far`,
  `rain_near` (high quality only), `ocean_bed`, `interior_rain` (high only)
  (`StormAudio.luau:118-126,482,750`); controlled at 8 Hz (`UPDATE_INTERVAL=0.125`,
  `:166,873-886`) with per-preset gains (`PRESET_GAINS` storm at `:154-163`)
  and noise-based gust modulation (`:1210-1290`).
- Thunder: distance-delayed 3 categories (close/mid/distant) through a 6-slot
  pool (`THUNDER_POOL_SIZE=6`, `:167`), 10 per 10 s rate cap (`:168-169,1063-1070`),
  bed ducking on close/mid onset (`:114-115,1155-1175`). Assets:
  `SYNTH_ASSETS` IDs at `:44-62`.
- `StormWeather`'s own thunder pool (`StormWeather.luau:1753-1772,2764-2841`) is
  **inactive in production**: `StormOceanClient` passes no `thunderClose`/
  `thunderFar` (`StormOceanClient.luau:139-153`), so `buildThunderPool` returns
  nil and `scheduleThunder` exits at `:2765-2767`.
- Audio quality: `StormLightningClient.luau:190` uses `low` on mobile, `high`
  otherwise; separate from weather's `medium`/`high` (`StormOceanClient.luau:33`).

### 1.6 Motion / update cadence

- `StormWeather` connects `RunService.Heartbeat` every frame (`StormWeather.luau:3459-3463`);
  `refresh` clamps dt 0.1, advances preset transition, integrates
  `skyClock`, fires scheduled lightning, steps bolt/sheet envelopes, and
  updates environment/cards/rain (`:3203-3390`).
- Adaptive motion frame: full rate when `motionAvgDt <= 0.030` (~33 FPS),
  otherwise alternate frames (`StormWeather.luau:3344-3358`).
- Card CFrame cadence via `updateEvery`: high far 2 / mid 2; medium 3 / 2;
  low 4 / 3 (`StormWeather.luau:546-547,566-567,586-587`); scud (0 cards) 1.
  Loop iterates all cards every motion frame (`StormSkyMotion.luau:279-314`).
- `StormSkyMotion.update` param `sheetAzimuth` drives facing lift; `published`
  return value is ignored (`StormWeather.luau:2421-2438`).
- Environment (`applyEnvironment`) re-applied only when `visualDirty`
  (preset transition or active lightning envelope) or first frame
  (`StormWeather.luau:3327-3335`).
- Hints/GlobalWind: 10 Hz (`OCEAN_HINT_INTERVAL=0.1`, `StormWeather.luau:379,3366-3375`),
  allocates a new `OceanHint` table and writes 8 Workspace attributes plus
  `Workspace.GlobalWind` each tick (`:3144-3183`).
- Perf attributes published to `PoolDebug` every 15 frames: `StormRefreshMs`,
  `StormSkyMs`, `StormRainMs`, `StormHintMs` (`:3378-3386`).
- `StormLightningClient`: one Heartbeat, early-outs when no pending/active bolt
  (`StormLightningClient.luau:767-780`).
- `StormLightningServer`: task loop polling `mainDue`, `task.wait` clamped
  0.02–0.5 s (`StormLightningServer.luau:403-437`).
- `StormAudio`: 8 Hz task loop (`StormAudio.luau:873-886`).
- `StormOceanClient`: camera/swim/glow/VFX on `RenderStepped`; QA debug attrs
  every 0.2 s (`StormOceanClient.luau:962-1052`).

### 1.7 Lightning schedulers and ownership

Two independent systems run concurrently:

| System | Scheduler | Events | Visuals | Cloud/ocean flash attributes | Thunder |
|---|---|---|---|---|---|
| `StormWeather` (client-local) | Deterministic server-time block grid, 120 s blocks, seed 314159 (`StormWeather.luau:867-901,3087-3140,3253-3274`) | storm gap 9–20 s + 58% inserted sheet (`StormPresets.luau:588-596`); overcast 26–50 s; calm off | Own pooled bolts: 24 segments × 3 beams + 26 attachments + PointLight (`:1774-1855,2843-3065`); sheet envelope (`:3067-3083`) | Writes `StormLightningFlash` / `StormSheetFlash` (`:3186-3196`); consumed by StormSkyMotion and `StormOceanRenderer.luau:897-898,1015-1016` | Optional local pool only; **disabled** (no SoundIds passed) |
| `StormLightningServer` + `StormLightningClient` (authoritative) | Server seeded loop (`StormLightningServer.luau:403-437`) | storm gap 5–19 s, 26% clusters, weights Internal .62 / C2C .31 / Rare .07, rare ≤3/min at ≥12 s (`StormLightningData.luau:153-171`); overcast 14–34 s, calm 42–95 s | Client pooled beams: `RareNearbyStrike` + (in flight) dimmed `DistantCloudToCloud`; 2 slots × 9 segments × 3 beams + 20 attachments + 2 PointLights (`StormLightningClient.luau:279-370,471-571`) | Writes `StormLightningBoltFlash` / `StormLightningBoltDir` (`:118-119,409-415,740-743`) — **no consumer found in `src/`** | `StormAudio:playThunder` with closest-point polyline timing (`StormLightningClient.luau:695-732`) |

Result (state found before in-flight edits): cloud/card/sky/ocean flashes came
only from `StormWeather`'s local schedule; thunder and rare hero bolts came only
from the server schedule; both rendered visible bolts on independent clocks;
server events never brightened clouds and local events never made sound.

**In-flight update (StormWeather 04:27, StormLightningClient 04:29):**
`StormWeather` now checks for `ReplicatedStorage.StormLightningEvent` in
`ensureExternalLightning()` (`StormWeather.luau:3215-3244`). When present,
`refresh` switches to external mode (`:3360-3367`): the local schedule is
disabled, and server payloads are queued and applied by
`applyExternalLightning` (`:3255-3290`) — `RareNearbyStrike` starts an
`external = true` bolt envelope that only lifts cloud/lighting/ocean flash
(beams owned by `StormLightningClient`), while
`InternalCloudFlash`/`DistantCloudToCloud` drive the sheet envelope. The local
schedule + own bolt pool remain as fallback when the remote is absent
(`:3368-3387`). `StormLightningClient` (`:765-773,514-571`) now also renders a
dimmer `DistantCloudToCloud` bolt (no halo/light) in addition to
`RareNearbyStrike`. Residual exception: `StormWeather` currently references
`ReplicatedStorage` without importing the service (D11).

---

## 2. Defects / bugs (with citations)

### D1 — Out-of-range Lighting preset values (confirmed by live audit)
`src/storm/StormPresets.luau:500-501` sets `environmentDiffuseScale = 54` and
`environmentSpecularScale = 23`. Roblox clamps both to `[0, 1]`; live playtest
reported **1.00 / 1.00**. Intended values are documented as 0.60 / 0.58
(`docs/STORM_SKY.md:114`) and earlier specular 0.23 (`docs/STORM_OCEAN.md:173-174`).
Effects: (1) storm is stuck at maximum diffuse/specular, opposite of "tamed
sheen"; (2) blending storm→overcast (`0.42/0.16`, `StormPresets.luau:359-360`)
or storm→calm (`0.55/0.60`, `:229-230`) stays clamped at 1.0 for much of the
transition, producing a non-linear lighting pop/blend plateau.

### D2 — Duplicate, inconsistent lightning schedulers
**Status: primary duplication addressed in flight (see Snapshot note); residual
issues below remain.**

State found:
- `StormWeather` ran its own local scheduler and bolt pool
  (`StormWeather.luau:867-901,1774-1855,2843-3083,3253-3274` at first read)
  while `StormLightningServer` (`StormLightningServer.luau:403-437`) and
  `StormLightningClient` (`StormLightningClient.luau:681-780`) ran a second
  authoritative schedule with different gaps, event mix and geometry.
- Attribute contract was split: `StormLightningFlash`/`StormSheetFlash` came
  only from `StormWeather.luau:3190,3194` and drive cards + ocean
  (`StormOceanRenderer.luau:897-898,1015-1016`); server events published
  `StormLightningBoltFlash` (`StormLightningClient.luau:409-415`), which still
  has **no reader** in `src/`. Server `InternalCloudFlash`/`DistantCloudToCloud`
  produced thunder with zero cloud/ocean flash; local bolts/sheets produced
  flashes/bolts with zero thunder (no SoundIds passed by
  `StormOceanClient.luau` `textures` block; `StormWeather.luau:2776-2779`).
- Two pooled beam rigs still exist on disk: `StormWeather` 72 beams (24×3) + 26
  attachments (`StormWeather.luau:1775-1855`) and `StormLightningClient` 54
  beams (2×9×3) + 20 attachments (`StormLightningClient.luau:279-370`). In
  external mode the local pool is built and parented idle (`ensureBuilt`
  always calls `buildLightningPool`), while the client pool is lazy; the
  fallback path can still fire local visible bolts (every local main event,
  9–20 s storm) alongside server hero/C2C bolts.
- Constants duplicated: `CORE/MID/HALO_WIDTH/COLOR` at `StormWeather.luau:384-392`
  and `StormLightningClient.luau:95-101`; beam builders duplicated at
  `StormWeather.luau:1800-1836` and `StormLightningClient.luau:294-320`.
- Header/contract text in `StormWeather.luau:4-16,62-67,98-101` still says
  "no server script / same timestamps"; `StormLightningData.luau:20-23` still
  describes both systems running. Needs updating to the unified contract.
- Residual timing mismatch `[INFERENCE]`: for `DistantCloudToCloud`,
  `StormWeather.applyExternalLightning` drives a 0.90 s double-swell
  `SHEET_ENVELOPE` (`StormWeather.luau:516-524,3282-3287`) while
  `StormLightningClient` renders a ~0.25 s multi-pulse visible bolt
  (`StormLightningClient.luau:555-573`); cloud flash and bolt may not feel
  onset-synchronized. Hero `RareNearbyStrike` uses the 0.52 s `BOLT_ENVELOPE`
  in `StormWeather` (`:3273-3280`) vs the client's pulse timeline —
  approximately aligned, needs playback verification.

### D3 — Quality tier hardcoded; low tier unreachable; no live override
**Status: partially addressed in flight (`StormQualityTier` attribute); residual
gaps below.**

State found: `src/client/StormOceanClient.luau:32-33` hardcoded
`quality = if isMobile then "medium" else "high"`, passed at `:145`; no tier
override existed. `StormWeather` resolved quality once in `new`
(`StormWeather.luau:1915,622-634`), so `low` was never used in production and
high-tier mobile / low-tier screenshots required code edits.
`StormLightningClient.luau:96,190` separately picked `low` audio on mobile
while weather used `medium`.

In-flight change: `StormOceanClient.luau:33-40` adds `resolveQualityTier()`
reading `Workspace:GetAttribute("StormQualityTier")` (`low|medium|high`),
falling back to touch-only → medium / else high; used for initial `quality`
(`:40`) and when starting weather (`:152`). Residual gaps:
- `StormLightningClient.luau:190` audio quality still ignores the attribute
  (`low` on mobile, `high` otherwise) — weather and audio can disagree.
- `StormWeather` snapshots quality at construction (no re-tier while running
  without stop/start); the attribute must be set before voyage start.
- Attribute is undocumented; `docs/STORM_SKY.md` still describes only
  `quality="auto"` semantics.
- `StormQualityTier` is read in `Workspace`, but no PoolDebug mirror/QA display
  was added yet.
- `local quality = resolveQualityTier()` at `StormOceanClient.luau:40` is now
  unused (weather start re-reads the attribute at `:152`); dead local.

### D4 — Dead/disabled layers and stale docs/comments
- `ceilingCards`, `mammatusCards`, `scudCards` are `0` in all tiers
  (`StormWeather.luau:536-538,556-558,576-578`): builder branches
  `:1322-1370` (ceiling), `:1603-1633` (mammatus), `:1637-1671` (scud) are
  unreachable; `CANVAS_CANOPY_CEILING` (`:452`), `Layers.ceiling`
  (`StormSkyConfig.luau:107`), and the `cloudCeiling` texture
  (`StormOceanClient.luau:50`) are unused.
- `StormOceanClient.luau:57-60` passes `mammatus=""`, `scudRagged=""` (with
  comment that cutout cards read as hard black silhouettes), doubly disabling
  those layers.
- Card counts in `docs/STORM_SKY.md:42-60,138-141` (44/29/20, cloud 31/20/13,
  curtain 13/9/7; ceiling 2/1/1; scud 4/2/0; mammatus 2/1/0) do not match
  current QUALITY (28/25/19, cloud 18/16/12, curtain 10/9/7; all three layers 0).
- Update cadence in `docs/STORM_SKY.md:96-97` (far 1/2/3, mid 1/1/2) vs actual
  2/3/4 and 2/2/3 (`StormWeather.luau:546-547,566-567,586-587`).
- Rate scale/cap and active-particle table in `docs/STORM_SKY.md:140,147-155`
  (high 1.0/400; ~416 active) vs actual high 0.82/320
  (`StormWeather.luau:542-543`) and ~341 active (§5). Same stale claim in
  `StormPresets.luau:472-473`.
- `docs/STORM_SKY.md:169-171` says `StormOceanClient.luau` needs no edit;
  it was edited (`StormOceanClient.luau:57-60`; `docs/STORM_OCEAN.md:166-169`
  records the repair pass).
- Stale comments: `StormWeather.luau:2367` says "threshold ~1.55 in storm" vs
  preset 2.55 (`StormPresets.luau:516`); `StormSkyMotion.luau:28` says scud
  always refreshes every frame (0 scud cards); `StormPresets.luau:469-475`
  describes a painted canopy/ceiling/mammatus hierarchy that is mostly disabled.
- `docs/STORM_DESIGN.md:60` still says "~14 large cards … coverage 0.62".

### D5 — Preset transition final frame not applied
`StormWeather.luau:3230-3241`: when `raw >= 1`, code sets
`currentPreset = activeTransition.to; transition = nil` but leaves
`transitioning = false`. At `:3327-3328`, `presetDirty = force or transitioning`
is false, so `visualDirty` is false unless a lightning envelope is active.
The last blended value (from the previous frame) is therefore not replaced by
the exact target preset, and `applyEnvironment` is skipped. With calm/overcast
(no local lightning), this can persist until another transition or manifest
`force` frame. Fix: mark the completion frame dirty (e.g.
`transitioning = raw >= 1` / `completed = true`).

### D6 — Curtain alpha silently reduced by `rainFactor`
`StormSkyMotion.luau:271,319-320` multiplies curtain alpha by
`preset.rain.farRate / 220`. Storm `farRate = 140` (`StormPresets.luau:567`)
gives **0.636**, overcast `farRate = 50` (`:425`) gives **0.227** — yet the
comment at `:269-271` claims "every tier keeps the rain silhouettes" and the
per-card opacities (far 0.30–0.62, near 0.36–0.52) assume full strength
(`StormWeather.luau:1692-1693,1737-1738`). Effective far-curtain alpha in storm
is ~0.19–0.39 (and ~0.05–0.13 in overcast), weakening the swallowed-horizon
rain veil.

### D7 — Local bolt origin sits below the cloud deck
`StormWeather.luau:2911-2921` clamps bolt cloud-start Y to 150–280 at
radius ≈ target distance 290–440; canopy cards have bases at y 330–470 at
radius 660–900 (`:1548-1550`) and ceiling (disabled) at 800–910. Server
polylines use `yMin/yMax` 175–265 for `RareNearbyStrike`, 190–430 Internal,
230–620 C2C (`StormLightningData.luau:168-171`), also below the wall/canopy top
band. `[INFERENCE]` visible bolts start in open air rather than from a painted
cloud mass, especially in the 3D void between shelf (y 70–130) and wall tops.

### D8 — Hard cutout alpha is an architectural limit of card rendering
Cards apply only per-card uniform `ImageTransparency`
(`StormSkyMotion.luau:339-343`) with `ScaleType=Stretch`
(`StormWeather.luau:958-960`) and no mask/gradient/feather layer. Opaque cutout
PNGs therefore show straight card edges and dark cutout blobs against the
atmosphere; the mitigation was disabling mammatus/scud
(`StormOceanClient.luau:57-60`, `docs/STORM_OCEAN.md:166-169`), not fixing
alpha. `[INFERENCE]` any remaining cutout asset (`stormTower`, `stormAnvil`,
`shelfCloud`, `rainCurtainWide`) has the same risk unless its PNG has feathered
alpha; this must be checked in fixed-camera screenshots.

### D9 — Remote-event listener race for preset switching
`StormOceanClient.luau:174-176` uses `ReplicatedStorage:FindFirstChild("StormOceanPresetChanged")`
with no wait; if the server-created RemoteEvent has not replicated at
LocalScript start, the handler is never connected and calm/normal/stormy
switching silently stops driving the renderer/weather (compare
`StormLightningClient.luau:211-221`, which uses `WaitForChild(..., 5)`).

### D10 — Perf/hygiene issues
- `StormWeather:3144-3183` allocates a new `OceanHint` table and writes 8
  Workspace attributes + `GlobalWind` every 0.1 s regardless of change
  (attribute replication/event churn; `rememberAttribute` + `SetAttribute`).
- `applyEnvironment` (`StormWeather.luau:2334-2415`) performs ~25 `safeSet`
  (pcall-wrapped) property writes every frame during any lightning envelope
  (`visualDirty` true every frame while `flashLift > 0.0005`,
  `:3325-3335`). Most values are constant during the flash (only Brightness,
  Ambient, OutdoorAmbient, ColorShiftTop, Atmosphere Color/Glare/Haze, Bloom
  Intensity/Threshold, CC Brightness/Tint change).
- `blendPresets` builds a complete Preset table every frame during a
  transition (`StormWeather.luau:712-866`) — bounded to ~2.6 s per switch.
- `StormWeather` polls `Workspace:GetServerTimeNow()` and `os.clock()` several
  times per frame, minor.
- `SurfaceGui` `MaxDistance=0` (`StormWeather.luau:953`) disables distance
  culling; all 28 cards + 10 SurfaceGuis remain render candidates at
  540–1500 studs. `[INFERENCE]` large transparent cards (up to 2000×680–1400
  studs, 1024²/1536×512 canvases) are fill-rate heavy on mobile.
- Card CFrames are written in `RunService.Heartbeat`
  (`StormWeather.luau:3459-3463`) using the camera CFrame from the previous
  frame (camera is updated in RenderStepped), `[INFERENCE]` one-frame lag when
  the camera rotates, visible as card edge parallax in fast turns.
- `StormLightningServer.luau:413-417` resets `mainDue` only in the inner loop
  when no players; harmless but couples liveness to a 0.5 s poll.
- Both lightning pools pre-build idle Beam instances (`StormWeather` 72,
  `StormLightningClient` lazily 54 on first bolt); duplicates maintenance +
  instance count.

### D11 — In-flight unified lightning references undeclared `ReplicatedStorage`
**Status: fixed by Main at 04:35** (`local ReplicatedStorage = game:GetService("ReplicatedStorage")`
now at `StormWeather.luau:117`, verified). Originally `StormWeather.luau:3219`
inside `ensureExternalLightning()` called `ReplicatedStorage:FindFirstChild("StormLightningEvent")`
with only CollectionService/Lighting/RunService/SoundService/UserInputService/Workspace
declared at `:116-121`; the first running `refresh` (`:3363`) would have errored.
Kept here for the audit trail; verify the module still compiles in Studio.

### D12 — Strict type error in `ensureExternalLightning` (luau-lsp; fixed 04:40)
**Status: fixed by Main at 04:40 and verified** — `rawStart` / `local startT: number`
now at `StormWeather.luau:3228-3229`; re-running `luau-lsp analyze` on the
current file with `globalTypes.d.luau` leaves only the expected unresolved-require
cascades (no sourcemap) — no local type errors. Originally:
`src/storm/StormWeather.luau(3239,41): TypeError: Expected this to be exactly
'{ arrivedAt: number, payload: any, triggerAt: number }' but got
'{ arrivedAt: number, payload: any, triggerAt: number? }'` — `local startT = tonumber(raw.StartTime)`
stayed `number?` and was not narrowed for the table literal assigned into
`externalLightningQueue` (`triggerAt: number`). Kept for the audit trail.
`StormPresets.luau` and `StormSkyConfig.luau` analyze clean; `StormSkyMotion.luau`
shows only the expected unresolved-require error without a sourcemap.
Lune `luau.compile` also accepted `StormWeather.luau` at 04:41.

---

## 3. Preserve vs. change list (for the implementation phase)

### Preserve
- **Existing sky art/systems**: `assets/sky/*.png` + uploaded IDs in
  `StormSkyConfig.luau:79-88`; `assets/storm_brighter` IDs (`cloudBank/Puff/Wisp/Ceiling`)
  and `assets/storm` rain/lightning texture IDs in `StormOceanClient.luau:43-60`;
  `assets/storm_grey/rain_curtain.png`.
- **3D hero cloud art already on disk**: `assets/models/StormBase.glb`,
  `StormBillows.glb`, `StormTower.glb`, `StormAnvil.glb`, `StormMammatus.glb`
  (+ `.fbx`, `lod/`) and `docs/STORM_CLOUDS_BLENDER.md`; currently **not
  referenced** by `src/` or `tools/` (grep of `src`, `tools` returns none).
- **Architecture**: `StormWeather` public API and snapshot/restore + owned
  `StormWeather_<id>` folder/tag; `StormSkyMotion` single flat-card loop,
  closed-form server-time wind clock, `fallDirection` single fall vector;
  `StormSkyConfig` data-only layer/motion/flash config; rain rigs/splash/mist;
  quality tier structure; `Workspace.GlobalWind`/hints; `StormLightningServer`
  authority, `StormLightningData` specs, `StormLightningClient` thunder timing +
  `StormAudio` modern-API soundscape/beds/ducking; `StormOceanRenderer` flash
  consumers (`StormLightningFlash`/`StormSheetFlash`).

### Change
1. **Fix env scales** to valid `[0,1]` values in `StormPresets.luau:500-501`
   (storm diffuse ~0.60, specular ~0.23–0.58 choosing one documented target),
   keeping `applyEnvironment` and preset blending consistent.
2. **Unify lightning**: make `StormLightningServer` the single authority;
   route `InternalCloudFlash`/`DistantCloudToCloud`/`RareNearbyStrike` through
   `StormLightningClient` to write the cloud-flash envelope (`StormLightningFlash`/
   `StormSheetFlash`) and ocean flash, drive the single pooled beam rig, and
   schedule `StormAudio` thunder from the same event. Remove `StormWeather`'s
   local scheduler (`:867-901,3087-3140,3253-3274`), local bolt pool
   (`:1774-1855,2843-3065`), and optional local thunder pool
   (`:1753-1772,2764-2841`); keep `triggerLightning` as an explicit local
   override that emits the same client presentation path. Retire duplicate
   `StormLightningBoltFlash` (or make it the shared envelope consumed by
   StormWeather/ocean) and duplicated beam constants/builders.
3. **Low continuous canopy**: add a dedicated low-canopy layer (new
   `StormSkyConfig.Layers` entry + `QUALITY` count + builder) that fills the
   band between canopy ring (bases y 330–470, r 660–900) and wall/shelf,
   continuous around the ring aside from the intentional gap; re-enable a
   (reworked/soft-alpha) overhead ceiling sheet if needed. Keep existing
   cards/assets.
4. **3D hero cloud forms**: wire the existing `assets/models/Storm*.glb`
   meshes into a `CloudForms/` (or `CloudMesh/`) folder under
   `StormWeather_<id>` as anchored, non-shadow-casting MeshParts at the wall/
   anvil/canopy positions, tiered LOD (high = all hero forms, medium = reduced,
   low = cards only or reduced). Coordinate with `CloudMeshLOD` owner; do not
   duplicate uploads.
5. **Soft alpha fixes for cutout layers**: replace hard cutout usage with
   feathered-alpha variants (edge/bottom gradients baked into PNGs, or
   gradient/mask layers) before re-enabling `MammatusPatch`, `ScudRagged`,
   `CanopyCeiling`; verify no hard card rectangles/halos in fixed-camera shots.
   Keep `mammatus=""`/`scudRagged=""` only if soft assets are not approved.
6. **Dark-but-readable lighting**: validate storm ambient/outdoorAmbient/
   ColorShift/CC/Bloom/Atmosphere after fixing D1; tune haze 2.20 /
   startDistance 85 vs wall distance (1060–1500) in screenshots; ensure cloud
   mids/highlights stay visible (no crushed black), bloom baseline near
   invisible, flashes lift clouds without white-out; decide desired specular
   sheen explicitly (0.23 or 0.58).
7. **Swallowed horizon**: keep haze + `LOW_GAP_AZ` + far curtains, but fix D6
   (`rainFactor` denominator or curtain opacity table) so far curtains reach
   intended alpha; add low canopy/rain veil as needed; verify horizon contrast
   at yaw 0 and low-gap angle.
8. **Low/high quality tiers**: add a single live tier source readable by
   `StormOceanClient`, `StormLightningClient`/`StormAudio`, and `StormWeather`
   (e.g. Workspace attribute `StormSkyQuality` or PoolDebug debug attr,
   default auto; optional force `low`/`high` for screenshots). Reconcile
   weather `medium` vs audio `low` on mobile. Ensure `low` is actually
   exercised and documented.
9. **Cleanups**: fix D5 (transition final frame) and D9 (WaitForChild for
   preset remote); update `StormWeather`/`StormPresets`/docs counts, rates,
   cadence, env scales (§2.4); remove unreachable branches or keep them
   documented/enabled; update `docs/STORM_SKY.md` to match code; keep
   `tools/sync_storm_ocean.sh` manifest updated for any new modules.
10. **Perf**: avoid per-hint table/attribute writes when unchanged; split
    constant env properties out of per-frame flash updates; consider frustum/
    distance culling for far cards on low tier; verify draw/fill cost on mobile.

---

## 4. Explorer hierarchy

### 4.1 Current runtime hierarchy (inferred from code + live Edit script layout)

Live Edit verification: `OceanShared` contains `StormPresets, StormWeather,
StormSkyConfig, StormSkyMotion, StormLightningData, StormAudio,
StormAudioAssetOverrides, ...`; `StarterPlayerScripts` contains
`StormLightningClient, StormOceanClient, MenuExperience`;
`ServerScriptService` contains `StormOceanServer, StormLightningServer`;
`Workspace` has no `StormWeather_*` in Edit (runtime-created).

```
Workspace
├─ StormWeather_<instanceSerial>_<stamp>/        [tag StormWeather; Parent=Workspace while running, nil on stop]
│  ├─ CloudCards/
│  │  ├─ HorizonBank ×5/4/3                      Part "CloudCard" > SurfaceGui "CardGui" > ImageLabel "Art"
│  │  ├─ StormWallTower ×5/4/3
│  │  ├─ StormWallAnvil ×3/3/2
│  │  ├─ CanopyMass ×3/3/2
│  │  └─ ShelfFront ×2/2/2
│  ├─ RainCurtains/
│  │  ├─ StormWallRainCore ×3/3/2                Part > SurfaceGui "CurtainGui" > ImageLabel "Art"
│  │  ├─ RainCurtain ×3/2/2
│  │  └─ FarRainCurtain ×4/4/3
│  └─ Weather/
│     ├─ RainNear > ParticleEmitter "RainNearEmitter"
│     ├─ RainMid > "RainMidEmitter"
│     ├─ RainSheet > "RainSheetEmitter"
│     ├─ SplashPad_1..4 > "SplashEmitter"
│     ├─ MistVolume > "MistEmitter", "MistNearEmitter"
│     ├─ Lightning/
│     │  ├─ BoltAnchor > P1..P26 Attachments; Core/Mid/Halo Beams ×24 segments
│     │  └─ StrikeLight > PointLight "StrikePointLight"
│     └─ ThunderAudio/Thunder1..4                only if thunderClose/thunderFar provided (currently absent)
├─ StormLightningVfx/                            lazy (first RareNearbyStrike; StormLightningClient:279-370)
│  ├─ LightningAnchor_1..2 > P1..P10 Attachments; Core/Mid/Halo Beams ×9 each
│  └─ StrikeLight_1..2 > PointLight "StrikePointLight"
├─ StormAudioEmitters/                           StormAudio modern API emitter folder
├─ PoolDebug/                                    QA attributes (StormRefreshMs/SkyMs/RainMs/HintMs, Fps, ...)
└─ StormSunGlow/                                 StormOceanClient sunbreak card (out of sky core scope)
Lighting/
├─ Sky                                           existing (owned=false); overwritten skybox/stars in-play, restored on stop
├─ SunRays                                       existing (owned=false)
├─ Atmosphere                                    existing or StormWeather_Atmosphere (owned/tagged)
├─ BloomEffect / Bloom                           existing or StormWeather_Bloom
├─ ColorCorrectionEffect / OceanColorCorrection  existing or StormWeather_ColorCorrection
└─ DepthOfFieldEffect                            existing or StormWeather_DepthOfField
ReplicatedStorage/
├─ StormLightningEvent (RemoteEvent, server-created)
├─ StormOceanPreset, StormOceanPresetChanged (RemoteEvents)
└─ OceanShared/{StormWeather,StormPresets,StormSkyConfig,StormSkyMotion,StormLightningData,StormAudio,...}
Workspace attributes: StormLightningFlash, StormSheetFlash (StormWeather);
  StormLightningBoltFlash, StormLightningBoltDir (StormLightningClient);
  StormWindDir/Speed, Storminess, StormPreset, StormOceanTint*, StormFoamBoost,
  StormWaveBoost; GlobalWind; StormLightningEventCount/Preset/Last* (server).
```

### 4.2 Target hierarchy after integration (to document once implemented)

```
Workspace
├─ StormWeather_<id>/                            [tag StormWeather]
│  ├─ CloudCards/        painted card layers incl. LowCanopy, soft-alpha Mammatus/Scud, Ceiling sheet
│  ├─ CloudForms/        (or CloudMesh/) anchored MeshParts from assets/models/Storm*.glb, tiered LOD
│  ├─ RainCurtains/      cores, near curtains, far curtains
│  └─ Weather/           rain/mist/splash emitters (no duplicate Lightning/ThunderAudio; or one shared pool)
├─ StormLightningVfx/    single pooled bolt renderer driven by StormLightningClient
├─ StormAudioEmitters/   StormAudio modern API rig
└─ PoolDebug/            QA + StormSkyQuality + perf attributes
Lighting/
├─ StormWeather_Atmosphere / _Bloom / _ColorCorrection / _DepthOfField (owned/tagged; or explicit shared refs)
└─ Sky / StormWeather_Sky (existing snapshot/restore or owned)
ReplicatedStorage/
├─ StormLightningEvent   authoritative server events (cloud flash + hero bolt + thunder)
├─ StormOceanPreset / StormOceanPresetChanged
└─ OceanShared/{StormWeather,StormPresets,StormSkyConfig,StormSkyMotion,StormLightningData,StormAudio,...}
```
Target attributes: `StormLightningFlash` / `StormSheetFlash` published by the
client presentation layer from server events (cloud + ocean consume),
`StormSkyQuality` live tier, existing hints/GlobalWind; server sets
`StormLightningEnabled`/`StormLightningPreset`.

---

## 5. Performance findings

### 5.1 Expected active particles (storm preset, `Rate × mean Lifetime`)

Rates = `clamp(presetRate × rateScale, 0, maxEmitterRate)`
(`StormWeather.luau:2469-2471`); lifetimes from `StormPresets.luau:551-583`;
mistNear rate × 1.5 (`StormWeather.luau:411`, `:2635`).

| Emitter | Preset rate | High (0.82, cap 320) | Medium (0.45, cap 100) | Low (0.25, cap 80) |
|---|---|---|---|---|
| `RainNear` (life 0.41 mean) | 200 | 164/s → **67.2** | 90/s → **36.9** | 50/s → **20.5** |
| `RainMid` (life 0.51) | 280 | 229.6/s → **117.1** | 100/s (clamped) → **51.0** | 70/s → **35.7** |
| `RainSheet` (life 0.635) | 140 | 114.8/s → **72.9** | 63/s → **40.0** | off → **0** |
| `Splash` ×4 pads (life 0.44) | 44 | 36.1/s → **15.9** | 19.8/s → **8.7** | 11/s → **4.8** |
| `MistFar` (life 4.5) | 12 | 9.84/s → **44.3** | 5.4/s → **24.3** | off → **0** |
| `MistNear` (life 1.6, ×1.5) | 18 | 14.76/s → **23.6** | 8.1/s → **13.0** | off → **0** |
| **Total active** | | **≈341** | **≈174** | **≈61** |

Overcast high (`StormPresets.luau:409-440`, scale 0.82): ≈143 active
(near 31.7, mid 58.5, far 25.0, splash 5.3, mistFar 14.8, mistNear 7.9).
Calm: 0. `getStats()` reports live values (`StormWeather.luau:3624-3672`).

### 5.2 Cards / draw-call exposure

| Item | High | Medium | Low |
|---|---|---|---|
| Cloud cards (ImageLabel draws) | 18 | 16 | 12 |
| Curtain/core cards | 10 | 9 | 7 |
| Total cards / SurfaceGui render quads | **28** | **25** | **19** |
| Far rain sheet emitter | on | on | off |
| Mist emitters | 2 | 2 | 0 |
| Card CFrame cadence far / mid | 2 / 2 | 3 / 2 | 4 / 3 |

- Each card is Part + SurfaceGui + ImageLabel; always parented; `MaxDistance=0`
  means no distance culling (`StormWeather.luau:953`). `[INFERENCE]` typical
  in-view fraction ~1/4–1/2 of ring cards, but large card sizes (1500–2000 studs
  wide; shelf 1536×512 canvas, tower 512×1024) create heavy transparent overdraw;
  splash/mist/rain add 7 host parts + emitters (low: 3 hosts).
- Lightning idle pools: `StormWeather` 72 Beam instances + 26 Attachments + 2 host
  parts (`:1774-1855`); `StormLightningClient` 54 Beam instances + 20 Attachments
  + 4 host parts + 2 PointLights, created lazily on first server hero bolt
  (`StormLightningClient.luau:279-370`). Active server bolt shows ≤9 segments
  (27 beams); active local bolt ≤24 segments (72 beams).
- No 3D hero mesh instances exist yet; adding `CloudForms/` MeshParts adds
  geometry draws, offset by cards/overdraw savings and LOD by tier.
- `RainSheet`/tips: far-sheet `Rotation` written only when slant changes
  >0.25° (`StormWeather.luau:2680-2692`).

### 5.3 What updates per frame vs throttled

| Work | Cadence | Source |
|---|---|---|
| Full `StormWeather.refresh` (clock, transition, schedule, envelopes) | Every Heartbeat while running | `StormWeather.luau:3459-3463,3203-3390` |
| Card CFrame loop (`StormSkyMotion.update`) | Motion frames (every frame when avg dt ≤ 0.030 s; else every 2nd) | `StormWeather.luau:3344-3358`, `StormSkyMotion.luau:253-314` |
| Per-card CFrame publication | Only on `updateEvery` (high 2/2, med 3/2, low 4/3) | `StormSkyMotion.luau:281-312` |
| Card visual state (transparency/tint/brightness) | Only when `visualDirty` (transition or flash), delta ≥ 0.004 | `StormSkyMotion.luau:316-372` |
| Environment write (25+ props, pcall-safeSet) | Only when `visualDirty` → **every frame during a flash** | `StormWeather.luau:2334-2415,3325-3335` |
| Rain/splash/mist host CFrames | Motion frames | `StormWeather.luau:2650-2724,3352-3354` |
| Rain emitter property reconfig | Preset apply / first run only | `StormWeather.luau:2650-2653` |
| Thunder pool update | Every refresh while running | `StormWeather.luau:3360-3362` (currently empty) |
| Hints/GlobalWind/8 attrs + callback table | 10 Hz | `StormWeather.luau:379,3144-3183,3366-3375` |
| PoolDebug perf attrs | Every 15 frames | `StormWeather.luau:3378-3386` |
| Client lightning Heartbeat | Every frame; idle early-out except `GetServerTimeNow` | `StormLightningClient.luau:767-780` |
| External lightning queue consume (`StormWeather`) | Every refresh (poll `FindFirstChild` until remote seen; then queue drain) | `StormWeather.luau:3215-3308,3360-3367` |
| Server scheduler | Poll `task.wait` 0.02–0.5 s | `StormLightningServer.luau:403-437` |
| StormAudio | 8 Hz | `StormAudio.luau:166,873-886` |
| Ocean/UI debug attrs | 0.2 s | `StormOceanClient.luau:1016-1051` |

### 5.4 MicroProfiler / screenshot evidence checklist

Fixed baseline for every capture: same place build, storm preset, seed 314159,
quality tier explicitly forced via `Workspace:SetAttribute("StormQualityTier","low"|"high")`
(in-flight `StormOceanClient.luau:33-40`; verify cached/restarted weather picks
it up), fixed camera CFrame/position, no menu overlay (post-voyage), note
`Workspace:GetServerTimeNow()` and whether a flash/sheet envelope is active
(`StormLightningFlash`, `StormSheetFlash`, `StormLightningBoltFlash`, plus new
`PoolDebug.StormLightningMode/Seen/Consumed`), and freeze lightning
(`StormLightningEnabled=false` + local-schedule off for clean frames, or
capture 3 frames and pick no-flash).

Cameras (proposed, fixed position on sea, eye height):
1. **Monument / wall**: pos `(0, 20, 28)`, look `(0, 60, -1000)` (default −Z wall focus).
2. **Low gap / horizon swallow**: same pos, look yaw toward `LOW_GAP_AZ` (approx
   `(sin(0.95), 0, cos(0.95))` from pos; capture horizon line + far curtains).
3. **Side/reverse ring**: same pos, look `(1000, 40, 28)` and `(0, 40, 1000)`.
4. **Zenith canopy**: same pos, pitch up (look `(0, 800, 28)` / ~80° up).
5. **Close shelf/rain curtains**: pos `(0, 20, 28)` looking low across shelf
   (yaw near `SHELF_FOCUS_AZ = -π/2 − 0.15`) for cutout-edge / hard-alpha check.

Per tier (at least **low** and **high**, medium optional):
- Screenshots named `storm_<tier>_<camera>_<ff|nobolt>.png`; save under an
  assigned evidence dir (e.g. `assets/sky_evidence/after/`), keep existing
  `assets/sky_evidence/before/{default,side,wall,zenith}.png` as before set.
- Dump `StormWeather:getStats()` → `cards`, `cloudCards`, `curtainCards`,
  per-emitter `rate/lifetime/active`, `totalActiveParticles`, plus
  `PoolDebug` attributes `StormRefreshMs`, `StormSkyMs`, `StormRainMs`,
  `StormHintMs`, `Fps`, `UpdateMs`, `GeoMs`, `Vertices`, `Triangles`,
  `OceanPreset`, `Underwater`.
- Verify `Lighting.EnvironmentDiffuseScale` / `EnvironmentSpecularScale` read
  in `[0,1]` and equal preset intent (not 1.00/1.00), plus
  `Atmosphere.Density/Haze/StartDistance`, `Bloom.Intensity/Threshold`,
  `ColorCorrection` values, `Sky.StarCount/CelestialBodiesShown`.
- Count active cloud/card renders and lightning pools in Explorer; confirm no
  `ThunderAudio` or duplicate local schedule in unified build.

MicroProfiler captures (Roblox MicroProfiler, 30–60 s each):
- One idle-storm capture and one during an active lightning envelope, per tier.
- Record: average FPS / frame time, p95 frame time, render vs script split,
  `Heartbeat` cost, `StormSkyMs` / `StormRainMs` / `StormRefreshMs` from
  `PoolDebug`, render-thread / GPU time, draw calls & triangles (perf stats /
  MicroProfiler counters), memory; note capture camera and tier.
- Acceptance targets to be set by main agent (e.g. p95 frame time no worse
  than baseline, no per-frame allocation spikes, `StormSkyMs` below budget,
  mobile/low tier within target).

Functional checks with evidence:
- Lightning unity: over 120 s, compare `Workspace.StormLightningEventCount`
  (server), `PoolDebug.StormLightningEvents`, `StormLightningBoltRendered`,
  `StormAudioThunderCount`; confirm exactly one schedule cadence, thunder
  matching visible cloud flashes, no simultaneous duplicate bolts, and single
  beam pool in Explorer.
- Horizon swallow: screenshot at camera 2 shows sea/horizon dissolved into haze
  / far curtains; measure horizon-line contrast.
- Readability: screenshot luminance histogram of cloud region (mid/highlights
  present, no crushed black); flash frames show lifted but not blown clouds.
- Cutout/soft alpha: zoomed crops at cameras 1/5 show no hard rectangular card
  edges or black cutout blobs.
- Low tier parity: same cameras at low tier show full silhouette hierarchy
  (canopy/wall/shelf/curtains) with rates/draw counts from table §5.1–5.2.

---

## 6. Deliverable checklist (objective → current evidence / gap)

| Objective deliverable | Current evidence | Status / gap |
|---|---|---|
| Read-only audit report | This document (`docs/STORM_SKY_AUDIT.md`) | **Done** |
| Preserved vs changed list | §3 above | **Done (plan)**; in-flight edits by Main cover part of items 2/8 (unified lightning, tier attr); low canopy, 3D hero forms, soft-alpha, env-scale fix not yet done |
| Explorer hierarchy | §4 current inferred + live Edit script/Lighting check | **Done (current)**; target hierarchy to re-verify after integration |
| Scripts / assets integration | Existing modules in `src/storm`, `src/client`, `src/server`, `src/shared`; sync manifest `tools/sync_storm_ocean.sh:87-118` includes StormSkyConfig/Motion, audio, lightning; 3D GLBs exist in `assets/models` but unreferenced. In flight as of 04:30: unified external lightning intake in StormWeather + StormLightningClient C2C bolt, `StormQualityTier` attr in StormOceanClient | **Gap**: low continuous canopy, 3D hero forms, soft-alpha rework, single tier source across weather/audio, remove/retire duplicate fallback pool + stale docs; update sync manifest if new modules |
| Before / after fixed-camera shots | `assets/sky_evidence/before/{default,side,wall,zenith}.png` exist; `assets/sky_evidence/after/` is **empty**; `assets/final/lightning_flash.png`, `lightning_storm_v3.png` are ad-hoc, not fixed-camera/tier-labeled | **Gap**: standardized after set + matching before set with lightning/tier metadata |
| Low / high quality shots | No tier override existed at audit start (`StormOceanClient.luau:32-33`; `StormWeather.luau:1915`); in-flight `Workspace.StormQualityTier` (`StormOceanClient.luau:33-40`) now enables it for weather at start, but audio tier (`StormLightningClient.luau:190`) still ignores it and no evidence shots exist | **Gap**: finish single tier source, capture low + high (and auto/medium) |
| MicroProfiler evidence | `PoolDebug` ms attrs exist (`StormWeather.luau:3378-3386`); no MicroProfiler captures or tier metrics recorded in repo | **Gap**: run/capture per §5.4, record metrics and perf comparison |
| Final checklist | — | **Gap**: complete only after integration, fixed-camera before/after, tier shots, MicroProfiler, and functional checks pass |

---

## Verification performed for this audit

- `luau-lsp analyze` (v1.70.1, `globalTypes.d.luau`, no sourcemap) on
  `StormWeather.luau`: after Main's 04:40 fix, only expected unresolved-require
  cascades remain (no sourcemap); `StormPresets.luau` and `StormSkyConfig.luau`
  clean; `StormSkyMotion.luau` only unresolved-require.
- Lune 0.11 `luau.compile` on `StormWeather`, `StormSkyMotion`,
  `StormSkyConfig`, `StormPresets`, `StormOceanClient`, `StormLightningClient`,
  `StormLightningServer`, `StormOceanServer`, `StormAudio`,
  `StormLightningData`: all compile.
- Live Studio Edit inspection (04:16): scripts/modules present; Lighting
  baseline (`Sky`, `SunRays`, `Atmosphere`, `Bloom`, `OceanColorCorrection`,
  disabled `DepthOfField`); no runtime `StormWeather_*` folder in Edit.
- Not run (out of read-only scope): Studio playtest, screenshots, MicroProfiler,
  visual/perf measurements.

---

## Post-implementation status (Main, 2026-12-22, place v132)

This audit was intentionally read-only and pre-change. Follow-up implementation is
documented with current evidence in `docs/STORM_SKY_FINAL.md`, `docs/STORM_SKY.md`
(historical banner), `assets/sky_evidence/README.md` and `assets/sky_v2/README.md`.

- **D1 fixed**: storm `environmentDiffuseScale=0.42`, `environmentSpecularScale=0.20`
  (verified live 0.42/0.20).
- **D2 fixed**: `StormWeather` now consumes `ReplicatedStorage.StormLightningEvent`
  payloads (external mode) for card/mesh/lighting/ocean envelopes; local scheduler + local
  72-beam pool are fallback-only and skipped when the remote exists. `StormLightningClient`
  also renders DistantCloudToCloud as thin/dim beams. Forced tests for all three event
  types verified counters and captured internal flash + visible rare bolt frames.
- **D3 fixed**: `Workspace.StormQualityTier` override (`low`/`medium`/`high`) feeds
  StormWeather + StormAudio; low tier verified end-to-end (14 cards, 10 hero meshes /
  52,100 tris, 61 particles, StormSkyMs 0.51).
- **D4 fixed**: V2 soft-feathered sky art + 19 sculpted 3D hero cloud MeshParts restore
  canopy/ceiling/scud/shelf/anvil/mammatus layers; stale STORM_SKY.md marked historical.
- **D5 fixed**: `presetJustFinished` forces visual/env application on transition end.
- **D6 fixed**: rainFactor denominator 140 (storm full opacity) + brighter V2 rain curtains.
- **D7 fixed**: lightning polyline altitude bands raised to 330–680 (local fallback 340–480).
- **D8 fixed**: V2 soft-alpha cards + opaque 3D hero volumes replace hard cutout blobs;
  skybox V2 opaque dark faces with horizon-darkened side.
- **D9 fixed**: preset RemoteEvent now uses WaitForChild fallback.
- **D10 partially optimized**: flashOnly environment path (25→11 property updates during
  flashes), cached hint attributes/GlobalWind, staggered hero-cloud CFrames separated from
  flash tint, local beam pool skipped in external mode, camera guard buffers preallocated.
  Remaining minor items (preset blend allocations only during 2.6 s switches, card
  MaxDistance=0, Heartbeat camera one-frame lag) are noted in STORM_SKY_FINAL §8.
- **D11/D12 fixed** during implementation (`ReplicatedStorage` import, strict `number`
  narrowing).
- **New evidence**: before/after fixed-camera screenshots, high/low tier screenshots,
  high/low LibMP MicroProfiler captures (`assets/sky_evidence/microprofiler_{high,low}.txt`),
  preset switch tests, motion/audio checks, and final Studio save v132.
