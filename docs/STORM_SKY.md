# Storm Sky Composition — Implementation & Handoff Notes

> Historical original Ocean reference (pre-cleanup). Later V1.2-only setup is [README](../README.md); any listed legacy asset paths and deployment commands belong to the preserved previous commit, not the active game. Title media provenance remains relevant only where used.


> **Historical design notes (superseded for counts/asset wiring).** The delivered, verified
> build (V2 soft-art layers, UV-dense 3D hero cloud meshes, single authoritative lightning
> scheduler, low/high tiers, MicroProfiler evidence, place v132) is documented in
> [`STORM_SKY_FINAL.md`](STORM_SKY_FINAL.md). The pre-change audit is
> [`STORM_SKY_AUDIT.md`](STORM_SKY_AUDIT.md). The card/mesh counts below describe the earlier
> card-only pass (44/29/20) and no longer match the runtime hierarchy.

Scope: `src/storm/StormWeather.luau`, `src/storm/StormPresets.luau`, new
`src/storm/StormSkyConfig.luau`, new `src/storm/StormSkyMotion.luau`,
`tools/gen_storm_sky_textures.py`, generated cards in `assets/sky/`.
No changes to `StormOceanClient.luau`, ocean/wave/renderer/server scripts or
`tools/sync_storm_ocean.sh` (deploy notes for the main agent are below).

Offline verification performed (no Studio play/execute_luau/save calls):
- Lune 0.11 `luau.compile` on all four Luau modules: compile OK.
- `luau-lsp analyze` with Roblox global definitions + sourcemap: 0 errors /
  0 lint warnings (strict-mode types checked).
- Lune math test of `StormSkyMotion` + `StormPresets` (roblox datatypes):
  wind-clock vs numeric integration error 4e-10; identical CFrames for equal
  server time; session-start azimuth anchoring 5/5; layer separation
  canopy -0.0175 / wall -0.0247 / shelf -0.0515 / scud -0.139 rad per 10 s;
  curtain up-axis aligned to fall vector; bolt/sheet Brightness lift and clean
  return to 1.0; `updateEvery=3` publishes 3/9 frames.
- Not verified in Studio (left to main agent): visual result, Atmosphere
  density vs wall visibility, frame time, texture streaming.

---

## 1. Audit: what existed and what changed

| Area | Preserved | Changed / new |
|---|---|---|
| Existing cloud cards | `StormBright_*` textures (storm_brighter cloud_strip/puff/wisp/ceiling), `rain_curtain.png`, `rain_sheet/streak/splash.png`, lightning textures; `newCardPart` SurfaceGui billboard approach (unlit, `LightInfluence=0`, `CastShadow=false`, `Anchored`, `CanQuery/CanTouch=false`); camera-following ring cards | Old horizon/tower/canopy/ceiling/scud builder replaced by the layered builder below; dead lobe-volume clusters (`CloudVolumes`, ~250 lines) removed (quality tables already had all cluster counts at 0) |
| Existing skybox | `skySide/Up/Down` wiring + owned Sky snapshot/restore unchanged | Storm/overcast `celestialBodiesShown=false`, angular sizes 0, stars 0; Atmosphere haze raised |
| Lighting / post | `applyEnvironment` structure, lightning flash lift, effect ownership/tagging, property snapshots | Storm preset retuned (see §4); overcast/calm lightly tuned |
| Rain | 3 streak/sheet rigs, 4 splash pads, splash pool, far-sheet rotation math, `GlobalWind` write, hint attrs + `onOceanHint`, `Workspace.GlobalWind` snapshot | Storm rates/sizes tuned; added second `MistNearEmitter` on the existing `MistVolume` part (wind-driven, gust-responsive) + mist rig gust drift; `Storm*` rain direction now calls `StormSkyMotion.fallDirection` so rain/curtains/clouds share one fall vector |
| Lightning | Deterministic scheduler, beams, bolts, sheet flashes, thunder pool, `StormLightningFlash` / `StormSheetFlash` Workspace attrs | Spark/flash attrs still published every frame as before; card Brightness lift now passes through `StormSkyMotion.update` (per-card `flashWeight` / `sheetWeight`, wall/anvil highest). Storm preset timing now 9-20 s with `sheetChance 0.58` (mostly internal flashes, rare visible bolts) |
| Motion | `opts.autoUpdate`, `:update(dt)`, camera-following cards | All cards (clouds + curtains) in ONE `StormSkyMotion.update()` loop per refresh; closed-form server-time motion rather than accumulated per-card phases |
| Public API | `StormWeather.new(workspace, opts)`, `:start()`, `:stop()`, `:setPreset(name, blend)`, `:update(dt)`, `:triggerLightning(target)`, `:getWind()`, `:getPreset()`, `:isRunning()`, `:destroy()`, `opts.preset/seed/transitionTime/autoUpdate/seaLevel/quality/textures/onOceanHint/cloudsEnabled/thunderClose/thunderFar` | Added `:getStats()`; `TextureOptions` gained `canopyCeiling`, `stormTower`, `stormAnvil`, `shelfCloud`, `mammatus`, `scudRagged`, `rainCurtainWide` (nil = built-in uploaded id, `""` = disable layer) |

## 2. Composition (Explorer nodes under `StormWeather_<id>/`)

`CloudCards/`:

| Node name(s) | Layer | Texture | Count high/med/low | Placement |
|---|---|---|---|---|
| `CanopyCeiling_1..2` | ceiling | `canopyCeiling` (fallback `cloudCeiling` -> `cloudBank`) | 2/1/1 | Two 1980x1360 & 1960x1320 underside sheets at world y ~800-910 and 910-1020, rotating slowly |
| `HorizonBank` | horizon | existing `cloudBank`/`cloudPuff`/`cloudWisp` | 6/4/3 | Ring at 1240-1500 studs except the `LOW_GAP_AZ` sector; 1200-1720 wide, aspect 3-4:1 |
| `StormWallTower` | wall | `stormTower` (fallback `cloudPuff`/`cloudBank`) | 6/4/3 | Ring at 1060-1320 studs (closer near focus); heavier/taller around `WALL_FOCUS_AZ` (-Z); 350-740 wide, 1.45-1.85:1 tall |
| `StormWallAnvil` | anvil | `stormAnvil` (fallback `cloudBank`) | 4/3/2 | Arc of ±1.35 rad around `WALL_FOCUS_AZ`, radius 1150-1420, y ~880-1140, 960-1470 wide |
| `CanopyMass` | canopy | existing `cloudBank`/`cloudPuff`/`cloudWisp` | 4/3/2 | Golden-angle ring at 660-900 studs, bases y 330-470, 1500-1950 wide, aspect 1.7-2.4 |
| `ShelfFront` | shelf | `shelfCloud` (fallback `cloudBank`) | 3/2/2 | 4.2-rad arc centred on `SHELF_FOCUS_AZ`, radius 760-960, y bottom ~70-130, 1650-2000 wide, 3:1 |
| `MammatusPatch` | mammatus | `mammatus` | 2/1/0 | One sector around `MAMMATUS_AZ` (-Z, left), radius 820-960, y 560-690, 950-1250 wide |
| `ScudRagged` | scud | `scudRagged` (fallback `wisp`/`puff`) | 4/2/0 | Ring at 540-760 studs, y 150-260, 520-860 wide, fastest drift |

`RainCurtains/` (all `isCurtain`, unlit, `usePresetTint=false`, rolled onto the
shared rain fall slant; alpha x rain intensity):

| Node name | Layer | Texture | Count high/med/low | Placement |
|---|---|---|---|---|
| `StormWallRainCore` | core | `rainCurtainWide` (fallback `rainCurtain`) | 4/3/2 | Under the wall ring, radius 900-1080, width 170-340, height 360-600, dark slate-blue `#344254` tint, hangs from cloud base to sea |
| `RainCurtain` | curtain | existing `rainCurtain` | 4/2/2 | 300-460 studs out, 70-140 wide, 150-260 tall, `#767A7E` neutral grey |
| `FarRainCurtain` | farCurtain | `rainCurtainWide` (fallback `rainCurtain`) | 5/4/3 | 620-900 studs out around full ring (alternating wide/narrow 54-260 wide, 190-500 tall), opacities 0.30-0.62, `#7C8896`-`#767A7E` |

Total cards: **44 high / 29 medium / 20 low** (cloud cards 31/20/13, curtain
cards 13/9/7). No `CloudVolumes` folder anymore.

`Weather/`: `RainNear`, `RainMid`, `RainSheet`, `SplashPad_1..4`,
`MistVolume` (with `MistEmitter` + new `MistNearEmitter`), `ThunderAudio`
(only with SoundIds), lightning pool parts/beams (unchanged).

Composition weights come from the constants near the top of `StormWeather`:
`WALL_FOCUS_AZ = -pi/2`, `SHELF_FOCUS_AZ = -pi/2 - 0.15`,
`MAMMATUS_AZ = -pi/2 - 0.85`, `LOW_GAP_AZ = 0.95`, `GAP_HALF_ANGLE = 0.55`.

## 3. Motion (single centralized loop)

`StormSkyMotion.update(cards, camPosition, time, driftClock, preset, frame,
boltEnv, sheetEnv, sheetAzimuth, visualDirty)` is called once per `refresh()`
from `StormWeather.updateSky`. It:

- Iterates the single flat `skyCards` list (no per-mesh loops, no per-frame
  instance creation, no per-frame table creation).
- Uses `time = Workspace:GetServerTimeNow() - sessionEpoch` (autoUpdate=true)
  or `manualClock` (autoUpdate=false). `driftClock` accumulates
  `StormSkyMotion.windClockBetween(currentPreset, t0, t1)` (analytic integral of
  the preset's gusting wind speed over the server-time delta), so motion is
  deterministic from server time, cannot drift, stays continuous across preset
  blends, and starts at the composed azimuths each session (no pop, no
  epoch-random rotation). Angles wrap seamlessly through sin/cos.
- Layer drift hierarchy (rad/s at 30 studs/s reference wind, storm
  `driftSpeed=1`): ceiling spin 0.0009, canopy 0.0017, mammatus 0.0016,
  anvil 0.0021, wall 0.0024, horizon 0.0035, farCurtain 0.0030, core 0.0030,
  shelf 0.0050, near curtain 0.0055, scud 0.0135. All ring layers drift in the
  logic sense that corresponds to the wind heading; gusts (`gustWave`, same
  wave as wind hints/GlobalWind) add radial/vertical sway and roll.
- Wind heading: `StormSkyConfig.WindHeading = Vector3.new(-0.88, 0, 0.47).Unit`,
  identical to the storm preset `wind.direction` (and overcast now uses the
  same vector). `fallDirection()` is the single source for rain rigs, far-sheet
  rotation, rain curtains and rain cores.
- Update tiers: slow/high layers (`farUpdateEvery`: 1 high, 2 medium, 3 low)
  refresh CFrames on staggered frames (`frameOffset`); shelf/mammatus/curtains
  use `midUpdateEvery` (1/1/2); scud always 1. Visual property writes
  (`ImageTransparency`, `ImageColor3`, `SurfaceGui.Brightness`) only occur when
  `visualDirty` (preset blend or active lightning flash) and only when the
  value actually changed by >= 0.004.
- Lightning response: `Brightness = 1 + clamp(boltEnv*0.34*flashWeight +
  sheetEnv*facing^2*sheetWeight*0.62, 0, 1.2) * boost` (boost 1.15 cloud, 0.55
  curtain). Wall towers 1.30/1.12, anvils 1.25/1.15, mammatus 1.05/0.92,
  canopy 1.00/0.82, ceiling 0.95/0.55, shelf 0.95/0.88, horizon 0.80/0.55,
  scud 0.55/0.42, cores 0.45/0.35, curtains 0.50-0.65/0.40-0.55. It consumes
  the existing `boltEnv`/`sheetEnv` and the published `StormLightningFlash` /
  `StormSheetFlash` attributes are unchanged.

## 4. Presets (lighting / atmosphere)

- **storm**: clockTime 15.2, brightness 2.05, ambient `#2C3A4A`,
  outdoorAmbient `#708498`, colorShiftTop `#BACCDE`, colorShiftBottom `#1A2838`,
  diffuse 0.60, spec 0.58, shadows on. Atmosphere density 0.32, offset 0.09,
  color `#8C9EB0`, decay `#526274`, glare 0.03, haze 2.20, startDistance 85.
  Bloom 0.055 / size 20 / threshold 2.55 (near invisible baseline; flashes lift
  it in `applyEnvironment`). ColorCorrection brightness 0 / contrast 0.14 /
  saturation -0.08 / tint `#D6E2EE`. SunRays disabled (0.0). Sky stars 0,
  celestial bodies off, sun/moon angular size 0. Cloud coverage 0.84,
  cardTint `#CCD6E2`, bands `#0A121D #182434 #34465C #7E94AA #C4D3E0`.
  Wind (-0.88,0,0.47) speed 30, storminess 0.92, gust 0.38.
- **overcast**: lighter grey-blue deck, coverage 0.72, haze 2.15, bloom 0.11 /
  1.95, sun rays off, canonical wind heading, lightning 26-50 s (sheetChance
  0.72), rain 90/140/50 + splash 16 + mist 4.
- **calm**: unchanged bright daylight except bloom 0.14 / threshold 1.45 and
  sun rays 0.06; rain/mist/lightning off; sky sun/stars already off.
- Lightning (storm): minGap 9.0, maxGap 20.0, sheetChance 0.58, energy 1.0,
  sheetEnergy 0.95, branches 2-4, bolt distance 290-660, angle jitter 52.
- Preset blend (`blendPresets`) still blends every numeric/Color3/Vector3 field
  including `cloud.bands`, `cardTint`, wind direction and rain params.

## 5. Quality tiers, card counts and expected active particles

`quality="auto"` resolves to **medium** on touch-only devices
(`TouchEnabled and not KeyboardEnabled`), **high** otherwise; explicit
`"high" | "medium" | "low"` honored.

| Tier | Cloud cards | Curtain cards | Total cards | Far-sheet | Mist | Update cadence (far/mid) | Rate scale / cap |
|---|---|---|---|---|---|---|---|
| high | 31 | 13 | 44 | on | both mist emitters | 1 / 1 | 1.0 / 400 per emitter |
| medium (auto mobile) | 20 | 9 | 29 | on | both (5.4 + 8.1/s) | 2 / 1 | 0.45 / 100 |
| low | 13 | 7 | 20 | off | off | 3 / 2 | 0.25 / 80 |

Expected active particles = Rate x mean Lifetime (storm preset; `:getStats()`
reports live values):

| Emitter | High rate -> active | Medium rate -> active | Low rate -> active |
|---|---|---|---|
| rainNear | 200 x 0.41 = 82.0 | 90 x 0.41 = 36.9 | 50 x 0.41 = 20.5 |
| rainMid | 280 x 0.51 = 142.8 | 100 x 0.51 = 51.0 | 70 x 0.51 = 35.7 |
| rainFar sheet | 140 x 0.635 = 88.9 | 63 x 0.635 = 40.0 | off |
| splash (4 pads) | 44 x 0.44 = 19.4 | 19.8 x 0.44 = 8.7 | 11 x 0.44 = 4.8 |
| mistFar | 12 x 4.5 = 54.0 | 5.4 x 4.5 = 24.3 | off |
| mistNear | 18 x 1.6 = 28.8 | 8.1 x 1.6 = 13.0 | off |
| **Total** | **~416** | **~174** | **~61** |

Overcast high: ~175 active (near 38.7, mid 71.4, far 30.5, splash 6.4, mistFar
18, mistNear 9.6). Calm: 0. Card parts: `CastShadow=false`, `CanCollide=false`,
`CanQuery=false`, `CanTouch=false`, `Anchored=true`.

## 6. Deploy / integration notes for the main agent

1. Sync two new ModuleScripts into `ReplicatedStorage.OceanShared` alongside
   `StormWeather` and `StormPresets`:
   - `src/storm/StormSkyConfig.luau` -> `game.ReplicatedStorage.OceanShared.StormSkyConfig`
   - `src/storm/StormSkyMotion.luau` -> `game.ReplicatedStorage.OceanShared.StormSkyMotion`
   Add both to the `items`/push list in `tools/sync_storm_ocean.sh` (they are
   `script.Parent` siblings, so they must land in the same folder).
2. `StormOceanClient.luau` needs no edit: omitted new texture keys default to
   the uploaded IDs in `StormSkyConfig.Assets`. Optional override: add the 7
   keys to `STORM_TEXTURES` (ids in `assets/sky/README.md`).
3. No new remotes/server logic/audio; `Workspace.GlobalWind`, ocean hint attrs
   and `StormLightningFlash` / `StormSheetFlash` keep their existing names.
4. Optional checks in Studio: `storm:getStats()` (cards, per-emitter rate,
   lifetime, active, total), Explorer under `StormWeather_<id>` folders above.

## 7. Known risks / unverified in Studio

- **Atmosphere haze vs wall visibility**: density 0.32 + haze 2.20 +
  startDistance 85 may over-fog the 1060-1500-stud wall depending on engine
  attenuation. If the wall washes out, lower `atmosphere.density`/`haze` in
  `StormPresets.storm` first; if the horizon stays too sharp, raise haze.
- **Brightness balance**: new textures mean RGB ~85-105 vs existing
  `cloud_*` ~148-167, so they rely on cardTint/tintMul; might read too dark or
  too flat next to the preserved cards. Per-layer `tintMulFor(scale, cool)` in
  `buildCloudDeck` is the tuning knob; cardTint also lifts flash brightness.
- **Composition orientation**: the wall/shelf/mammatus are massed toward world
  -Z (old default view). If the spawn camera faces elsewhere, the composition
  still rings 360 deg but the "hero" wall may start off-screen; rotate
  `WALL_FOCUS_AZ`/`SHELF_FOCUS_AZ`/`MAMMATUS_AZ`/`LOW_GAP_AZ` together if needed.
- **Overdraw**: 44 large SurfaceGui cards on high (only ~1/4-1/3 face the camera
  at once); silhouettes are opaque-ish (baseOpacity 0.68-1.0) except curtains.
  If GPU-bound, drop to medium tier or reduce `canopyCards`/`horizonCards`.
- **SurfaceGui canvas vs card aspect**: tower canvas is 1:2 while cards are
  ~0.47-0.59 wide:tall; other layers are close to their texture aspect.
- **Texture streaming**: 7 new images must be approved (they are) and may take
  a moment to stream after a fresh join; cards show blank/tinted until loaded.
- **Preset blend of rain rates**: mid rain rate 280 x 0.45 = 126 clamps to the
  100 mobile cap in medium tier (intended).
- **Manual driving**: with `autoUpdate=false`, pass real dt to `:update(dt)`;
  motion uses `manualClock` instead of server time (still smooth and
  deterministic per call sequence).
