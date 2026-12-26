# Storm Sky Final Delivery — Terrifying Storm Pass

> Historical original Ocean reference (pre-cleanup). Later V1.2-only setup is [README](../README.md); any listed legacy asset paths and deployment commands belong to the preserved previous commit, not the active game. Title media provenance remains relevant only where used.


Date: 2026-12-22. Roblox Studio place "Ocean in progress" (placeId 98704929584390),
saved **version 132** after final verification. Companion audit (pre-change):
`docs/STORM_SKY_AUDIT.md`. V2 art manifest: `assets/sky_v2/README.md`.
Cloud LOD manifest: `docs/STORM_CLOUD_LOD.md`.
Evidence: `assets/sky_evidence/README.md`, `assets/sky_evidence/microprofiler_{high,low}.txt`.

---

## 1. Audit summary (what was wrong)

Full read-only audit in `docs/STORM_SKY_AUDIT.md`. Key confirmed defects:

| # | Finding | Status now |
|---|---|---|
| D1 | `StormPresets.storm` used `environmentDiffuseScale=54`, `environmentSpecularScale=23`; Roblox clamps both to **1.00**, so storm lighting stayed bright/washed and blends stalled | **Fixed** → 0.42 diffuse / 0.20 specular (valid range) |
| D2 | Two independent lightning schedulers (`StormWeather` local 9–20 s + local 72-beam pool; `StormLightningServer/Client` 5–19 s + pooled beams + thunder) caused duplicate/inconsistent strikes | **Fixed** → single authoritative server scheduler; `StormWeather` consumes `StormLightningEvent` envelopes for cloud/lighting/ocean flash; local scheduler/pool retained only as offline fallback and skipped when remote exists |
| D3 | Quality tier hardcoded `medium` mobile / `high` desktop; low tier unreachable | **Fixed** → `Workspace.StormQualityTier` override (`low`/`medium`/`high`) feeds StormWeather + StormAudio; low tier verified |
| D4 | Ceiling/mammatus/scud layers disabled after hard-cutout textures rendered as black silhouettes; stale docs counts 44/29/20 | **Fixed** → V2 soft-alpha art + 3D hero clouds restore all layers; docs updated |
| D5 | Preset transition completion frame not marked visual-dirty | **Fixed** (`presetJustFinished`) |
| D6 | Curtain alpha over-attenuated (`rainFactor = farRate/220` → 0.64×) | **Fixed** (`/140`, full storm opacity) + brighter V2 rain curtains |
| D7 | Visible bolts started at y 150–265 below cloud base | **Fixed** → altitude bands 330–680 aligned to cloud bases (local fallback 340–480) |
| D8 | Card-only flat cutouts, hard alpha blobs, visible rectangular Overhead panels | **Fixed** → 19 sculpted 3D hero cloud MeshParts (19 high / 10 low) + V2 feathered card layers + V2 skybox |
| D9 | Preset listener `FindFirstChild` race | **Fixed** → `WaitForChild` fallback |
| D10 | Per-flash rewrite of ~25 constant Lighting/Atmosphere props; per-0.1s redundant hint attrs; non-staggered updates; idle local beam pool | **Optimized** → `applyEnvironment(flashOnly)` updates 11 changing props only; `hintCache` skips unchanged attrs/GlobalWind; hero cloud updates staggered + CFrame cadence split from tint cadence; local beam pool not built in external mode; camera guard sample table preallocated |
| D11/12 | Missing `ReplicatedStorage` import / `number?` narrowing in external lightning intake | **Fixed** (caught by audit agent during implementation) |

---

## 2. Preserved vs changed

### Preserved
- Existing `StormBright_*` cloud textures (assets/storm_brighter) and `assets/sky/*`,
  `assets/storm_grey/*`, rain textures (`rain_streak/sheet/splash`), lightning textures
  (`lightning_core/glow`) — original `cloudBank/cloudPuff/cloudWisp` cards still form the
  horizon-bank depth layer; all original files untouched.
- `StormWeather` public API (`new/start/stop/setPreset/update/triggerLightning/getWind/getPreset/isRunning/getStats/destroy`)
  and its preset blend/environment snapshot/restore system.
- Existing deterministic `StormSkyMotion` single-loop card motion + analytic wind clock.
- Existing `StormLightningData` payload schema, closest-point thunder timing
  (1 stud = 0.28 m, 343 m/s), 3 thunder categories, pooled hero Beams, rare-strike cap.
- Existing `StormAudio` modern Audio-API soundscape, `StormFoley`, menu/title/loading flow.
- Existing ocean renderer, Gerstner storm wave set, presets, boat/server systems.

### Changed / new
- **Sky rendering**: 5 in-house Blender cloud modules decimated to 2,900–5,500 tris
  (`assets/models/lod/*_LOD_UV3.glb`) uploaded as Roblox Models and cloned from
  `ReplicatedStorage.StormCloudTemplates` at runtime (`HeroCloudMeshes/`).
  19 opaque matte Concrete MeshParts at high, 16 medium, 10 low: overhead canopy bases,
  4–5 cumulonimbus towers, 1–3 anvils, shelf front, boiling billows, low ragged scud,
  1 restrained mammatus patch.
- **V2 storm art** (`assets/sky_v2/`, uploaded IDs in `assets/sky_v2/asset_ids.json`):
  soft-feathered Canopy A/B, Tower, Anvil, Shelf, Scud A/B, Mammatus, RainCurtain,
  plus opaque seamless dark storm skybox (Up/Side/Down; Side darkened horizon band).
- **Composition**: uneven mass toward default -Z; LOW_GAP sector stays rain-dominated;
  canopy ring at 520–570 studs + high central base at 840 + ceiling card at 760–830 +
  opaque dark skybox close the zenith; shelf at r≈760; wall towers 1040–1240;
  anvils 1100–1240; scud 540–720; mammatus under left anvil at r=860.
- **Lighting/atmosphere** (`StormPresets.storm`): brightness 2.02, ambient #344252,
  outdoorAmbient #6C7E92, colorShiftTop #A0B0C2, colorShiftBottom #1C2836,
  EnvironmentDiffuseScale 0.42, EnvironmentSpecularScale 0.20, Atmosphere density 0.32 /
  haze 2.40 / offset 0.10 / color #66768A / decay #303C4C / startDistance 65,
  Bloom 0.04 threshold 2.65 (lifts on flash), ColorCorrection 0 / 0.14 / -0.10 / #D0DCEA,
  sun/stars off.
- **Unified lightning**: `StormLightningServer` is the single scheduler. Its payloads drive
  `StormWeather` cloud/sheet/bolt envelopes (cloud cards + 3D mesh tint + lighting +
  `StormLightningFlash`/`StormSheetFlash` → ocean/renderer) and `StormLightningClient`
  visible bolts/thunder. Distant CloudToCloud payloads now render as thin, dim, halo-free,
  light-free deep-wall Beams; rare strikes use full hero Beams + point light. Local
  `StormWeather` schedule only runs if `ReplicatedStorage.StormLightningEvent` is absent.
- **Rain / wind / curtains**: storm rainFactor full opacity; V2 far rain curtains + wall
  cores; near streaks/splash/mist retained; all share `fallDirection` + `GlobalWind`.
- **Ocean / camera coordination (wave work)**: `StormOceanConfig.StormHorizonHaze`
  (start 360, end 980, strength 0.88, color #384656) blends distant wave vertices into
  horizon haze in `StormOceanRenderer` so sea/horizon/sky meet without a hard line;
  renderer also reads `StormLightningBoltFlash` for rare-bolt sea reflection; storm
  camera guard clears nearby swell crests (5 preallocated samples, vertical lift with
  smoothing, deliberate dive preserved).
- **Observability**: StormWeather publishes `StormQuality`, `StormCards`, `StormCloudCards`,
  `StormCurtainCards`, `StormHeroClouds`, `StormHeroTris`, `StormActiveParticles`,
  `StormLightningMode/Seen/Consumed`; MicroProfiler scopes `StormWeather.Refresh`,
  `StormWeather.Sky`, `StormOcean.Update/GeometryCommit/ShadeSlices`; client publishes
  `CameraSwellLift`.

---

## 3. Explorer hierarchy (verified in Studio Edit mode, place v132)

```
ReplicatedStorage
├─ OceanShared
│  ├─ StormWeather (ModuleScript)       StormPresets, StormSkyConfig, StormSkyMotion,
│  ├─ StormSkyConfig                     StormLightningData, StormAudio,
│  ├─ StormSkyMotion                     StormAudioAssetOverrides, StormFoleyConfig, StormFoley
│  ├─ StormPresets                      + ocean modules (OceanWaves, StormOceanConfig,
│  ├─ StormLightningData                  StormOceanRenderer, StormWaveSet, spray/foam/boat VFX)
│  ├─ StormAudio
│  └─ …
├─ StormCloudTemplates (Folder)         ← required runtime MeshPart templates (MeshId read-only)
│  ├─ tower    MeshPart rbxassetid://103521059295618
│  ├─ anvil    MeshPart rbxassetid://102346099242193
│  ├─ base     MeshPart rbxassetid://121343129309371
│  ├─ billows  MeshPart rbxassetid://116510529732615
│  └─ mammatus MeshPart rbxassetid://125925211517604  (all TextureID //77144676795949, Concrete)
├─ StormWaterAppearance (SurfaceAppearance — ocean V5b maps)
├─ StormLightningEvent / StormBoatImpact / StormOceanPreset / StormOceanPresetChanged (RemoteEvents)
ReplicatedFirst
├─ Menu (Folder: MenuTheme, MenuBootLoader, MenuAssets)
└─ MenuBoot (LocalScript)
StarterPlayer.StarterPlayerScripts
├─ StormOceanClient (LocalScript)
├─ StormLightningClient (LocalScript)
└─ MenuExperience (LocalScript)
ServerScriptService
├─ StormOceanServer (Script)
└─ StormLightningServer (Script)
Lighting
├─ Sky, Atmosphere, BloomEffect, DepthOfFieldEffect, SunRaysEffect, OceanColorCorrection
└─ (runtime StormWeather effects tagged "StormWeather", detached on stop)
Workspace (runtime during playtest)
├─ StormWeather_<id>/
│  ├─ CloudCards/       13 high / 9 medium / 7 low soft cloud cards
│  ├─ RainCurtains/     10 high / 8 medium / 7 low (wall cores + near + far)
│  ├─ HeroCloudMeshes/  19 high / 16 medium / 10 low opaque MeshParts
│  └─ Weather/          RainNear, RainMid, RainFar, SplashPad_1..4, MistVolume(+2 emitters),
│                       Thunderaudio pool disabled without SoundIds; lightning pool only in fallback mode
├─ StormAudioRig (SoundService), StormAudioEmitters (Workspace)
├─ StormLightningVFX/   pooled beams (created lazily on first visible bolt)
├─ StormOceanClient/OceanNear, StormSunGlow, StormIsland, StormRockFormations, StormBoat,
│  StormFoamVfx, StormShoreBreakers, StormSprayRig, StormBoatVfx, StormFoley
└─ PoolDebug (attributes)
```

---

## 4. Quality tiers (verified counts)

| Tier | Cloud cards | Curtain cards | Total cards | Hero MeshParts | Hero tris | Active particles (storm) | Update cadence |
|---|---:|---:|---:|---:|---:|---:|---|
| high (desktop default) | 13 | 10 | 23 | 19 | 100,500 | 341 | far 2, mid 2 |
| medium (touch default) | 9 | 8 | 17 | 16 | 84,400 | ~174 (cap 100/emitter) | far 3, mid 2 |
| low (`StormQualityTier=low`) | 7 | 7 | 14 | 10 | 52,100 | 61 | far 4, mid 3 |

`Workspace:SetAttribute("StormQualityTier", "low"|"medium"|"high")` before voyage start overrides
the default (client + StormAudio + StormWeather); `StormLightningClient` audio tier honors it.

---

## 5. Scripts & asset instructions

### Scripts
| File | Role |
|---|---|
| `src/storm/StormWeather.luau` | Weather controller; now includes `buildHeroClouds`/`updateHeroClouds`, V2 card deck, unified external lightning intake, flashOnly environment path, hint cache, QA attrs, MicroProfiler scopes |
| `src/storm/StormSkyConfig.luau` | Data-only sky layers + `HeroClouds` mesh/group composition (19 groups, tier 1/2/3) + V2 asset defaults |
| `src/storm/StormSkyMotion.luau` | Single-loop card motion/tint/flash; `rainFactor` fix |
| `src/storm/StormPresets.luau` | Storm lighting/atmosphere/lightning/ocean values fixed & retuned |
| `src/storm/StormLightningData.luau` | Payload schema + alt bands aligned to cloud deck |
| `src/server/StormLightningServer.luau` | Single authoritative scheduler (unchanged logic; now sole scheduler) |
| `src/client/StormLightningClient.luau` | Thunder timing + pooled hero Beams; distant CloudToCloud thin/dim style; QA tier for audio |
| `src/client/StormOceanClient.luau` | V2 texture/skybox wiring, `resolveQualityTier`, camera swell guard, QA attrs |
| `src/water/StormOceanRenderer.luau` | Horizon haze blend, bolt flash reflection, MicroProfiler scopes |
| `src/water/StormOceanConfig.luau` | `StormHorizonHaze` config |
| `tools/sync_storm_ocean.sh` | Deploys all scripts/templates (adds StormSkyConfig/Motion/Data/Audio etc. — already in list) |
| `tools/gen_storm_sky_v2.py` | Reproducible V2 sky art generator (outputs `assets/sky_v2/*.png`) |
| `blender/build_storm_clouds_lod.py` | LOD + `--variant uv3` generator for cloud MeshParts (`assets/models/lod/`) |

### Asset IDs (all Approved)
- V2 images: see `assets/sky_v2/asset_ids.json` (SkyUp 127344491363175, SkySide 120849034874469,
  SkyDown 119101972174739, Canopy A/B 79569834969344 / 86398411790655, Tower 72743609054169,
  Anvil 85200644667976, Shelf 76429580408721, Mammatus 122186625716945,
  Scud A/B 81462545643466 / 133983600267275, RainCurtain 109414703704387).
- Cloud LOD Models: Tower 88631788934117, Anvil 75194628706537, Base 94279206259024,
  Billows 86600000412343, Mammatus 76117427853852. Shared albedo image 77144676795949.
- Full ledger: `_asset_ids.json`.

### Required asset setup / reproducibility
1. Upload V2 PNGs as Image assets (or reuse IDs above).
2. Upload the five `*_LOD_UV3.glb` files as Model assets; insert each into Studio once and
   clone its MeshPart into `ReplicatedStorage.StormCloudTemplates` named
   `tower/anvil/base/billows/mammatus` (MeshPart.MeshId is **NotAccessible** at runtime —
   runtime code clones these templates and only changes Size/CFrame/Color/Material/TextureID).
   Remove the inserted wrapper models afterwards (temporary `ServerStorage.StormCloudImportQA` already removed).
3. `bash tools/sync_storm_ocean.sh noplay` installs scripts and sets template map/lighting.
4. Save place. (Place v132 already contains all of the above.)

---

## 6. Verification evidence (2026-12-22)

### Before / after fixed camera
- Before: `assets/sky_evidence/before/{wall,zenith,side,default}.png` — flat cutout blobs, bright
  horizontal horizon, washed lighting (env 1.00/1.00), disabled ceiling/mammatus/scud, 28 cards.
- After high: `assets/sky_evidence/after/high_wall.png`, `high_zenith.png`, `high_default.png`,
  `high_lightning.png`, `high_flash_peak.png`, `high_rare_bolt.png`.
- After low: `after/low_wall.png`, `after/low_default.png`, `after/graphics_low_wall.png` (engine QualityLevel.Level02, high storm tier).
- Cameras identical for before/after wall & zenith (see `assets/sky_evidence/README.md`).

### Lightning (single authoritative scheduler)
- Forced InternalCloudFlash: `StormLightningSeen` +1; `StormSheetFlash` 0.095 mid envelope;
  `StormLightningConsumed` advanced (debug every 15 frames); cloud/sea illumination captured
  (`high_lightning.png`, `high_flash_peak.png`).
- Forced DistantCloudToCloud: `StormLightningEvents` +1, `StormLightningBoltRendered` +1,
  `StormLightningLastType=DistantCloudToCloud`; thin dim halo-free beams.
- RareNearbyStrike burst: `StormLightningBoltRendered=25`, `StormLightningLastType=RareNearbyStrike`,
  visible cloud-to-sea bolt captured with sea reflection (`high_rare_bolt.png`).
- Natural scheduler ran throughout (`StormLightningMode=external`; local beam pool not allocated).

### Rain, wind, motion, audio
- Active particles: 341 high (near 82 + mid 143 + far 89 + splash 19 + mist 83), 174 medium,
  61 low — from Rate×Lifetime.
- Slanted near/mid/far rain rigs share `fallDirection` with GlobalWind, cards, curtains.
- Hero clouds sampled over 1.2 s: distinct layer movement (dy 0.52/1.21/2.15/1.22 studs;
  angular delta 0.0005/0.0013/0.0012/0.0004) + card movement 0.422 studs.
- Audio: SoundService.StormAudioRig 14 AudioPlayers, 8 playing; Workspace.StormAudioEmitters
  6 emitters; `Foley=true`, `FoleyMissing=0`; no console errors.

### Presets
- `normal`: OceanPreset=normal, B=1.70, Diff=.42, Spec=.16, AtmoD=.27, Haz=2.15, particles=143.
- `stormy`: OceanPreset=stormy, B=2.02, Diff=.42, Spec=.20, AtmoD=.32, Haz=2.40, particles=341.

### Performance (Studio desktop, storm, same host)
Client telemetry:
| Build | FPS | UpdateMs | StormRefreshMs | StormSkyMs | Cards | Hero meshes/tris | Particles |
|---|---:|---:|---:|---:|---:|---:|---:|
| Baseline (prior build) | 17 | 8.11 | 0.98 | 1.00 | 28 | 0 / 0 | 341 |
| First V2 hero build (pre-opt) | 17 | 8.52 | 2.69 | 1.90 | 23 | 19 / 100.5k | 341 |
| Final high (optimized) | 18 | 5.59–6.25 | 1.00–1.46 | 1.28–1.62 | 23 | 19 / 100.5k | 341 |
| Final low (`StormQualityTier=low`) | 18 | 6.50 | 0.56 | 0.51 | 14 | 10 / 52.1k | 61 |
| High tier at engine **Level02** (Play quality simulator) | **35** | 5.10 | — | 1.15 | 23 | 19 / 100.5k | 341 |

True low-graphics-quality test (`StudioDeviceSimulatorService:SetSimulatorControlAsync("Performance","graphics-play-quality","2")`,
restored to Level21 afterwards): at QualityLevel.Level02 the storm keeps its 3D cloud wall,
textured ceiling, rain, rocks and lightning response (`assets/sky_evidence/after/graphics_low_wall.png`)
while FPS rises from 18 to **35** (StormSkyMs 1.59→1.15). This separates the engine-render
bottleneck from storm script cost.

MicroProfiler via LibMP (`require("@rbx/LibMP")`, Studio MCP Client execute_luau; full
outputs in `assets/sky_evidence/microprofiler_{high,low}.txt`):
- High: frame median **73.14 ms**, p95 **82.88 ms**; `StormOcean.Update` 6.71 ms,
  `StormOcean.ShadeSlices` 1.27 ms, `StormOcean.GeometryCommit` 0.86 ms,
  `StormWeather.Refresh` 1.74 ms, `StormWeather.Sky` 1.13 ms, `Script_StormOceanClient` 17.80 ms,
  engine `PrepareBound` 27.53 ms / `Scene` 20.30 ms / FMOD 18.3 ms dominate.
- Low: frame median **53.17 ms** (-27%), p95 **70.79 ms** (-15%); `StormWeather.Refresh`
  0.62 ms (-64%), `StormWeather.Sky` 0.25 ms (-78%), `Script_StormOceanClient` 13.32 ms (-25%).
- MicroProfiler instrumentation itself raises frame times vs normal 18 FPS; use for attribution/relative deltas.
- Optimization effects: hero CFrame update staggered and separated from flash tint; flash-only
  env updates trimmed 25→11 property writes; redundant hint attrs skipped; local 72-beam pool
  skipped in external mode; preallocated camera guard buffers; card count reduced 28→23.
- Bottleneck after optimization is engine rendering/FMOD/Studio host, not storm script logic.

---

## 7. Objective checklist (§15)

### Sky composition
- [x] Cloud ceiling fills most of visible sky (3D canopy bases + ceiling card + dark skybox; high_zenith).
- [x] Player feels underneath (high_wall/high_zenith).
- [x] Large storm wall covers distant horizon (towers/anvils + V2 cards + haze; high_wall).
- [x] At least one cumulonimbus tower rises above mass (WallTowerMain + Left/Right).
- [x] Shelf-like low cloud edge visible (ShelfFront 3D + V2 shelf card).
- [x] Ragged lower fragments add depth, not cotton balls (V2 Scud A/B cards + low billows meshes on high/medium).
- [x] Near/mid/far layers (3D volumes at 520–1240 studs + cards 540–1500 + skybox).
- [x] No visible skybox seams/bright blue gaps (opaque V2 skybox; dark side horizon).
- [x] Sun/stars/cheerful blue gaps hidden (skybox opaque, celestial off, sun angular 0).

### Lighting & atmosphere
- [x] Base storm dark but detailed (B 2.02, Diff .42, Spec .20; verified captures).
- [x] Undersides darker than lit edges (matte Concrete 3D + light/flash tinting).
- [x] Structure readable in dark regions (ambient #344252 + outdoor #6C7E92).
- [x] Horizon blends into precipitation/haze (ocean horizon fade + dark side skybox + curtains).
- [x] Haze creates depth, not flat wall (Atmosphere haze 2.40; scene layers remain visible).
- [x] Bloom restrained (0.04 baseline, threshold 2.65; lifts on flash).
- [x] Lightning briefly reveals cloud depth (high_lightning, high_flash_peak, high_rare_bolt).
- [x] Returns to dark baseline (bounded 0.52 s / 0.90 s envelopes; attrs return 0).

### Weather effects
- [x] Distant rain curtains visible under wall (V2 RainCurtain cards + wall cores; high_wall).
- [x] Near rain slanted by wind (shared fallDirection; 341 high / 61 low active particles).
- [x] Wind consistent across clouds/rain/sea/audio (canonical heading -0.88,0,0.47; GlobalWind).
- [x] Lightning irregular, not fixed timer (seeded 5–19 s gaps, cluster chance .26, rare cap 3/min, 12 s spacing).
- [x] Thunder synchronized + distance delayed (StormLightningData/Client closest-point delay; runtime active; audible quality not human-verified).
- [x] Sea/environment react to gusts & lightning (flash/bolt attrs → ocean renderer; foam boost hints; cards/meshes tint lift).

### Performance
- [x] No per-frame server cloud CFrame replication (all motion client-local; server sends event payloads only).
- [x] Decorative motion local & deterministic (server-time + analytic wind clock; verified movement).
- [x] Overlapping transparency controlled (28→23 cards high, 14 low; 3D hero clouds opaque; shadows off).
- [x] Small/distant pieces do not cast shadows (CastShadow=false on all cards + hero MeshParts).
- [x] Only a few reusable lightning Beams (external local pool not built; StormLightningClient 2 slots × 24 reusable segments).
- [x] Rain counts derived from Rate×Lifetime (341 / ~174 / 61).
- [x] No per-frame instance creation/destruction (only per-strike payload tables; pooled beams/sounds).
- [x] One RunService connection per controller (StormWeather Heartbeat; StormOceanClient RenderStepped + one guard; StormLightningClient one Heartbeat).
- [x] Profiled at low/high tiers (LibMP captures + high/low StormQualityTier + true engine
  QualityLevel.Level02 capture: FPS 18→35, storm composition preserved).
- [~] Storm frightening on mobile: low graphics quality (engine Level02) and low storm tier
  both preserve the full storm silhouette and were captured; **real mobile hardware** was
  not available, so touch-device CPU/GPU/memory and medium tier remain unmeasured on device.

---

## 8. Honest limits / remaining items
- Hero cloud volumes are opaque sculpted LOD meshes (not true translucent volumetrics);
  lightning is revealed through lighting + per-mesh tint lift, not volumetric scattering.
- Large hero meshes are scaled 3–5×, so the opaque LOD texture uses 2.8× denser UV3 variants;
  silhouette detail is bounded by the 5.4k-triangle LODs. On very close inspection clouds read
  as stylised sculpted masses rather than film VFX.
- Low tier is deliberately simpler/ darker (no scud cards, 10 hero meshes); mobile/medium tier
  was not captured separately in this run (counts are code-verified, tiers 1/2/3).
- Studio desktop runs ~18 FPS at high tier on this host (empty-scene baseline here is ~42 FPS);
  Studio MicroProfiler instrumentation reduces FPS further, so relative scope deltas are the
  performance evidence, not absolute 60 FPS. Real-device mobile performance is unmeasured.
- Thunder delay and audio playback were verified through event/audio instance state and
  console checks; audible mix quality cannot be verified by the AI.
- `applyEnvironment` still runs the full preset blend table while a preset transition is active
  (~2.6 s) and card CFrames still update in Heartbeat from the previous camera frame; both are
  small and left as-is.
- No Terrain dynamic Clouds were added: existing painted/3D cloud system retains exact
  composition/lightning-response control and avoids generic dynamic-cloud look; the guide's
  "preserve existing clouds; dynamic clouds only as optional base" constraint is respected.

---

## 9. Final commands / reproduction
```bash
bash tools/sync_storm_ocean.sh noplay   # deploy scripts + lighting style
# Studio MCP:
#   start_stop_play --is-start=true
#   execute_luau Client: fire ReplicatedFirst.HandoffSignals.QABeginVoyage
#   screen_capture Client with fixed camera flags
#   execute_luau Client: LibMP capture snippet (see assets/sky_evidence/microprofiler_high.txt)
#   start_stop_play --is-start=false
#   save_place  (saved version 132)
```
QA hooks: `Workspace.StormQualityTier` = low/medium/high; `ReplicatedFirst.HandoffSignals`
QA events; `PoolDebug` attributes listed in §2.

---

## 10. Revisions (2026-12-23): open gradient sky + partial CloudCards, darker sailing light, waterfall blue-block fix

- **Sky mechanism (supersedes earlier full-cloud skybox reverts)**: user rejected full-cloud
  skybox imagery ("the whole sky shouldn't be clouds, only some parts") and asked for the
  pre-3D-cloud painted CloudCards mechanism. `StormSkyConfig`:
  - `SkyboxOnly = false` so `StormWeather` builds the painted `CloudCards/` deck again;
    `HeroClouds.Enabled = false` and the hero-builder call is gated on
    `StormSkyConfig.HeroClouds.Enabled == true` (no 3D cloud meshes ever run).
  - `SkyFacesTitle` and `SkyFaces` (base AND flash) are the plain gradient StormGrey sky
    textures (verified in `_asset_ids.json`):
    sides Rt/Lf/Bk/Ft = `rbxassetid://88441351756671` (StormGrey_skySide),
    Up = `rbxassetid://80154768900085` (StormGrey_skyUp),
    Dn = `rbxassetid://130165588077738` (StormGrey_skyDown). No cloud images and no
    flash face swap; lightning flashes through Lighting/cards/beams. `CaveSkyFace`
    unchanged (`rbxassetid://74824568540475`).
  - `StormSkyConfig.Assets` re-enabled approved soft V2 art: Canopy_A 79569834969344,
    Canopy_B 86398411790655, Tower 72743609054169, Anvil 85200644667976, Shelf
    76429580408721, Mammatus 122186625716945, Scud_A 81462545643466, Scud_B
    133983600267275, RainCurtain 109414703704387. Generic `cloudBank/cloudPuff/
    cloudWisp/cloudCeiling` defaults resolve to approved StormGrey IDs (110612097648761,
    73255385541025, 88741848256677, 121313455807034) via `skyTexture()` in StormWeather.
- **Partial sky coverage (StormWeather)**: cloud cards are clustered in two sectors -
  primary storm wall around `WALL_FOCUS_AZ` (-Z) and one secondary side/back bank at
  `SECONDARY_FOCUS_AZ = WALL_FOCUS_AZ + 2.2`. Overhead ceiling sheet removed
  (`ceilingCards = 0` all tiers), horizon banks/towers/anvils/rain cores/canopy/scud are
  sector-limited (no 2pi rings), shelf arc shortened to 1.4 rad, canopy widths reduced to
  1150-1500 on wall flanks. Counts: high 2 horizon / 2 tower / 1 anvil / 2 core / 2 canopy /
  1 shelf / 1 mammatus / 2 scud; medium 1/1/1/1/1/1/0/1; low 1/1/1/1/1/1/0/0. Open
  sky/zenith/opposite sector left as gradient (~50-70% open).
- **Title menu (`MenuStormVfx`)**: builds a 6-card partial CloudCards deck on `start()`
  (camera-facing SurfaceGui/ImageLabels using approved V2 Tower/Canopy/Shelf/Scud/Anvil
  art, LightInfluence 0, dark cool tint, no CanCollide/Query/Touch, no 3D meshes / no
  skybox cloud images), placed in left upper/low and right high flank sectors around the
  title board with centre/zenith/moon sector clear; gently drifts/follows the camera,
  brightens on cloud flash via `_applyCloudFlash`, destroyed on `stop()`/`destroy()`.
  Sky base/flash application is safe (identical gradient faces).
- **Sailing lighting (preserved)**: `StormPresets.storm` `brightness` 1.65,
  `exposureCompensation` -0.2, `ambient` #3A3D40, `outdoorAmbient` #484A4B,
  `colorShiftTop` #8E8E8E, `colorShiftBottom` #24282C, diffuse 0.30, specular 0.48,
  ColorCorrection brightness -0.04; lightning flash lift unchanged. Title lighting untouched.
- **Blue block fixes (preserved)**: `StormWaterfallVfx` curtain backing panels are dark
  neutral slate (26,30,34 / 24,28,32) at Transparency 0.86-0.90 with front/back decals and
  scrolling Beams carrying the waterfall; `TunnelEnvironment` `StillSurface` confined to
  cave bounds (108 x 196, local z -198..-2), Transparency 0.10, Reflectance 0.06.

---

## 11. Revision (2026-12-24): gameplay sky matches the approved title look

- **Shared sparse deck module**: new `src/storm/StormCloudDeck.luau` (sync map to
  `game.ReplicatedStorage.OceanShared.StormCloudDeck`). Builds the same 6 camera-facing
  Soft V2 SurfaceGui/ImageLabel cards used by the title menu (TowerLeft, CanopyLeft,
  ShelfLowLeft, ScudLowLeft, AnvilRight, TowerFarLeft; same offsets, radii, heights,
  dark cool tints, opacities and drift), with camera-following motion, gentle bob,
  cloud-flash brightening (`setFlash`), `setVisible`, `getCardCount`, `destroy`.
  `MenuStormVfx` now requires this module; title appearance unchanged.
- **Gameplay**: `StormWeather` retires the dense full-ring `buildCloudDeck` output and
  builds `StormCloudDeck` under its root instead (`visible = false` until
  `Workspace.WorldRevealed == true`, then visible for NormalSailing; flash envelope
  from `boltEnv + sheetEnv * 0.75`). No StormGrey low-res cloud textures (removed from
  `StormSkyConfig.Assets`), no 3D hero meshes (`HeroClouds.Enabled = false`).
  `StormCards`/`stats.cards` now report 6 sparse cards.
- **Native Terrain.Clouds disabled everywhere**: `StormWeatherDirector` `CLOUD_PROFILES`
  are all Cover 0 / Density 0 and `_applyVisuals` forces `Enabled=false, Cover=0,
  Density=0` every frame (Atmosphere/fog + lightning lighting flashes remain).
  `WorldRevealClient` no longer enables clouds on reveal (`REVEAL_CLOUDS` Cover/Density
  0; `setNativeCloudsEnabled(false)` also zeroes Cover/Density). `applyAuthoritativeSky`
  runs in `buildFallbackSky`, `replaceLocalSky` and `copySkyFromTemplate` (both paths):
  StormOceanSky always gets the six plain StormGrey gradient faces from
  `StormSkyConfig.SkyFaces.base` and CaveSky always gets `StormSkyConfig.CaveSkyFace`,
  with celestial bodies/stars off, ignoring any stale template face IDs (the sync
  script's WeatherAssets `StormOceanSky` still had old V6 2048 cloud faces).
- **Skybox faces** remain plain StormGrey gradient (sides `88441351756671`, Up
  `80154768900085`, Dn `130165588077738`), base = flash; title lighting unchanged;
  `StormPresets.storm` stays slightly dark-but-readable (brightness 1.65, exposure -0.2,
  ambient #3A3D40, outdoorAmbient #484A4B, diffuse 0.30, specular 0.48, CC brightness -0.04).

---

## 12. Revision (2026-12-24): more storm clouds in the shared sparse deck

User request: "add more of those storm clouds to the sky." `StormCloudDeck` expanded
from 6 to 11 soft V2 camera-facing cards (V2 IDs only, no StormGrey, no 3D meshes),
used automatically by title (`MenuStormVfx`) and gameplay (`StormWeather` after reveal).
Original 6 unchanged; added: `MenuCloud_HorizonRight` (Shelf low-right horizon bank),
`MenuCloud_ScudRight` (Scud mid-right), `MenuCloud_TowerRight` (Tower mid-right),
`MenuCloud_AnvilFarLeft` (far upper-left anvil wisp), `MenuCloud_FrontLowLeft`
(Canopy_B small low-left/front bank). Varied radius (340-740), size, tint and opacity
(0.80-0.90) for layered depth; open forward centre gap (~17 degrees), open zenith,
open opposite sky, and low moon sector clear (low right bank below ~4 deg elevation,
higher right cards above ~9 deg; far-right tower angular span starts past +0.70).
Native Terrain Clouds remain disabled (Cover/Density 0); camera-follow drift/bob,
flash brightening, reveal-gated visibility and destroy logic unchanged.

---

## 13. Revision (2026-12-24): gameplay clouds world-fixed sky dome (no screen-stick)

- `StormCloudDeck` gained `worldFixed` mode options: `worldFixed=true`,
  `referenceForward=Vector3.new(0,0,-1)`, `radiusScale`, `sizeScale`, `yScale`
  (defaults 2.4 when worldFixed). In world-fixed mode card azimuth = fixed world
  reference + `def.offset` (+ slow small sway), radius = `def.radius * radiusScale`,
  height = `def.y * yScale` (+ bob), positions = cameraPos + world direction * radius,
  cards face the camera. Turning the camera reveals other fixed clouds instead of
  rotating the deck with the view; camera translation keeps the dome far/infinite-ish.
- `StormWeather` gameplay deck now uses `worldFixed=true, referenceForward=(0,0,-1),
  radiusScale=2.4, sizeScale=2.4, yScale=2.4`: same 11 V2 cards/layout relative to
  world -Z (default forward view matches title composition), radii 816-1776 studs and
  card sizes ~456-1032 studs so they read as distant sky clouds in gameplay FOV 68 and
  never sit near the ship/waves; open gaps/zenith preserved. Visible only after
  `WorldRevealed`; flash/bob/destroy unchanged.
- `MenuStormVfx` title deck stays camera-relative (`worldFixed` unset, scales 1): same
  approved title look, no visual regression. Native Terrain Clouds remain disabled.
