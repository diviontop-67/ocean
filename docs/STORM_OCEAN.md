# Storm Ocean — Final Build & Acceptance Report (2026-12-21, place v90)

User-directed final look: dark cold Sea-of-Thieves/North-Sea storm water — dark
slate-navy troughs, silver-slate crests, realistic per-pixel PBR ripple sheen,
sparse fine foam flecks/whitecaps (no giant white streaks), neutral
unidirectional rain, far varied storm clouds, rocky island surf, and one
buoyant sailing boat. (The initial bright-blue Valorant illustration direction
was superseded by the user's later Sea-of-Thieves storm + realistic lighting
feedback; calm/normal presets restore a brighter blue daylight look.)

## Runtime architecture (installed in Studio place v90)

| Piece | Location | Role |
|---|---|---|
| `StormOceanConfig` | ReplicatedStorage.OceanShared | Palette, 4-band ramp, waves, island bathymetry, presets, PBR UV tiling, foam/flash settings |
| `StormWaveSet` | ReplicatedStorage.OceanShared | Shared wave-set builder: 10 JONSWAP components → 5 visible swell/wind-sea waves with redistributed steepness + island shoaling/dispersion. Used by client renderer AND server |
| `StormOceanRenderer` | ReplicatedStorage.OceanShared | Single warped-grid `EditableMesh` (40×40 cells, 1,681 verts / 3,200 tris, ±1,000 studs), analytic Gerstner normals, PBR SurfaceAppearance, Jacobian foam buffer, shore slow-path sampling, lightning response |
| `StormOceanClient` | StarterPlayerScripts | Swimming, underwater tint, small bubbles, crest spray, shore spray, boat VFX, sunbreak glow, preset listener, debug attributes |
| `StormOceanServer` | ServerScriptService | Authoritative storm sea + island/boat builder, 8-sample buoyancy (VectorForce + Torque + ballast), impact relay, preset relay, `StormOceanVerify` remote |
| `StormOceanConfig.Island` / `StormIsland` | Workspace (server-built) | Rocky crag island at (30, -26) R=12; depth function shoals waves and drives procedural shore foam ring |
| `StormBoat` | Workspace (server-built) | 8.4×1.8×3.7 hull, sails, lantern, invisible ballast, 8 buoyancy samples (4 corners, port/starboard mid, bow/stern, centreline) |
| `StormWeather` / `StormPresets` | ReplicatedStorage.OceanShared | Distant painted cloud deck, single-direction neutral rain, lightning, lighting/post presets (calm/overcast/storm) |
| `StormSpray` | ReplicatedStorage.OceanShared | Pooled crest spindrift emitters (<=90/s desktop, <=35/s mobile) |
| `StormShoreVfx` | ReplicatedStorage.OceanShared | Pooled island breaker spray driven by local crest height (3 breaker points, <=18/s each) |
| `StormBoatVfx` | ReplicatedStorage.OceanShared | Tuned stern wake rings (8/s), bow spray (6/s), pooled impact splash bursts via `StormBoatImpact` |
| `OceanHeroVfx` | ReplicatedStorage.OceanShared | Optional small curl meshes; **disabled** (`HeroCurlsEnabled=false`) because flat plate look read poorly; shore break uses shoaling geometry + whitewater + spray |
| `StormWaterAppearance` | ReplicatedStorage | SurfaceAppearance template attached to the ocean mesh |

### Ocean & physics
- Single continuous warped grid: ~4.5-stud cells near camera stretching to
  ~136 studs at the horizon; no LOD rings/cracks/popping. Underlay `OceanUnderlay`
  at y=-14 masks horizon extent.
- Canonical wind heading `(-0.88, 0, +0.47)` drives waves, rain, spray, and
  texture/foam advection (rotated UVs align foam detail axis, scroll advects
  downwind at ~1.2 studs/s).
- Shoaling: `StormWaveSet` installs island depth function (Slope 0.85,
  ShoalTransition 0.85, MaxShoalGain 1.35, SteepnessBoost 0.35) and
  `OceanWaves` smoothly blends deep→shallow dispersion inside the shoal band
  (matches deep-water fast evaluator at the band boundary). Renderer uses the
  exact `OceanWaves.sampleInto` slow path only for vertices inside the shoal
  band; deep vertices use the fast analytic arrays.
- Geometry updates 30 Hz; shading/UV updates 15 Hz alternating passes.
- Jacobian foam feedback buffer (threshold 0.70, falloff 0.26, 2.3 s decay,
  opacity 0.82, grey-blue foam palette) + procedural breathing shoreline foam
  ring (width 5.8, lift 0.68).

### Water surface look (V3 realistic pass)
- `SurfaceAppearance` maps on the whole mesh:
  - ColorMap `StormOcean_DetailV3` (103460126307086): 1024² seamless detail —
    88.4% alpha zero, subtle wind-aligned light/dark ripple brush lines
    (alpha 0.06–0.20) + tiny sparse foam flecks/torn specks (no big ribbons).
    Tile period 70 studs, wind-advected, UV jitter.
  - NormalMap `StormOcean_NormalV3` (84918197920240): 1024² seamless OpenGL
    tangent-space ripple normal map, slope std 0.37/0.33 — clearly visible
    per-pixel sky reflections and glints.
  - RoughnessMap `StormOcean_RoughnessV3` (90911370619156): mean 0.165,
    range 0.055–0.353 (glossy slick lanes + rougher chop patches).
- Lighting: `LightingStyle=Realistic`, storm brightness 2.0,
  EnvironmentSpecularScale 0.58, EnvironmentDiffuseScale 0.60, bloom 0.15 /
  threshold 2.10, cool desaturated grade. Vertex 4-band ramp (`#050D15` →
  `#AABEC6`), sunbreak-direction key light, FresnelStrength 0.38, 3 micro-chop
  shading wavelets, lightning/sheet-flash cold-white lift.
- Neutral spray/droplet texture `StormOcean_SprayDrop` (84982838027897) used
  by shore spray, bow spray and crest spray (replaces old blue droplet asset).

### Presets (server-relayed via `StormOceanPreset` → `StormOceanPresetChanged`)
| Request | Wave set | StormWeather | Storm lighting | Observed |
|---|---|---|---|---|
| `calm` | OceanWaves calm, 7 visible waves, scale 0.52 | calm | B 2.30, spec 0.60 | brighter blue daylight sea, small swells, shore foam |
| `normal` | OceanWaves normal, 6 visible waves, scale 1.08 | overcast | B 1.70, spec 0.16 | blue-grey overcast, medium chop |
| `stormy` (default) | OceanWaves stormy, 5 visible waves, scale 2.45 steep 0.78 | storm | B 2.00, spec 0.58 | dark storm sea, lightning, rain, whitewater |

Boat server wave set rebuilds on preset change; client renderer rebuilds its
wave arrays, clears foam, updates swimming/crest/shore sampling wave set, and
forwards lighting to StormWeather. Server/client height parity verified
`maxDiff = 0.000000` studs at 5 sample points.

## Verified in Studio (current playtest, desktop Studio viewport)
- `SamplerOk = true`, `SamplerMaxPosErr ≈ 1.1e-6` studs (deep-water fast path
  vs OceanWaves reference; shoal band excluded and evaluated directly).
- `Vertices = 1681`, `Triangles = 3200`, `WaveCount = 5 (stormy)`, `7 (calm)`,
  `6 (normal)`; all `SamplerOk = true` after preset switches.
- Studio FPS 30–36; renderer `UpdateMs` 5.7–8.5 ms smoothed (`NearMs` 7–12 ms).
- Boat buoyancy: 8 hull samples, server-owned (`NetworkOwner = nil`),
  equilibrium target offset -0.14 studs; over 30 samples in storm:
  **avg root-height error 0.237 studs, max 0.453 studs** (< 0.5 requirement).
  Calm preset error ≈ 0.02 studs.
- Player swimming follows same analytic wave field (`SamplerOk`), floats at
  waterline; underwater test confirmed `Underwater=true`, tint enabled, bubble
  rig at camera, small bubbles visible.
- Preset switching tested end-to-end: `calm` / `normal` / `stormy` applied on
  server and client; screenshots captured.
- Shore breaking: island shoaling slow-path + shoreline foam ring + 3 shore
  breaker spray points active (`ShoreVfx = true`).
- Boat VFX active (`BoatVfx = true`): wake rings, bow spray, impact burst
  remote tested; hero curl meshes disabled (see limits).
- Screenshots (current V3 build):
  - `assets/final/hero_storm_v3.png`
  - `assets/final/storm_close_v3.png`
  - `assets/final/lightning_storm_v3.png`
  - `assets/final/preset_calm_v3.png`
  - `assets/final/preset_normal_v3.png`
  - `assets/final/underwater.png` (earlier underwater verification)

## Acceptance checklist
| Requirement | Result | Evidence |
|---|---|---|
| Matches reference color bands & foam style at day and dusk | **Partial / direction changed** | User later requested dark Sea-of-Thieves storm + realistic lighting instead of bright blue illustrative bands. Calm = brighter daylight blue sea, storm = dark storm; no separate dusk preset. |
| No visible tiling from above, no LOD popping, no shimmer at distance | **Pass (LOD) / Partial (tiling)** | Single continuous mesh = zero LOD popping/cracks. Detail overlay is 88% transparent fine texture; no giant foam repeat; subtle 70-stud normal/rough tiles may show on close inspection from far above. |
| Boat and player height match visible surface (<0.5 stud error) | **Pass** | Boat avg 0.237 / max 0.453 studs over storm samples; server/client wave height diff 0.000000 studs; player uses same sampled wave set. |
| Boats float | **Pass** | `StormBoat` with 8 samples, ballast, VectorForce+Torque; floats in storm/calm; wake/splash VFX tested. |
| Players swim / underwater look | **Pass** | Custom swim state, underwater tint, small bubbles, fill light verified. |
| Waves break on shores | **Pass (stylized)** | Island depth shoaling/dispersion, whitewater shore foam ring, 3 shore spray columns. No large curling tube mesh (see limits). |
| Foam fades/disperses (not static) | **Pass** | Jacobian foam feedback buffer decays (2.3 s) + breathing shoreline pulse + scrolling detail superposed. |
| Shoreline / obstacle foam | **Pass** | Procedural shore foam ring around rocky island; boat wake rings/impact splashes. |
| Calm/normal/stormy presets | **Pass** | Wave height, foam opacity, weather and lighting all switch via server-relayed preset remote. |
| Hero VFX: splashes, wakes, bubbles, foam rings | **Pass (substituted)** | Crest spray, shore spray, boat wake rings/bow spray/impact bursts, bubbles, rain splashes, lightning. Wave-curl mesh module exists but disabled due poor visual fit. |
| Performance target 60 FPS desktop / mobile playable | **Fail / Partial** | 30–36 FPS in Studio desktop (single-mesh CPU + Studio overhead); mobile 32-cell warped config exists but untested on real device. |
| Honest list of what is NOT achievable / substituted | **Pass** | This table + limits below. |

## Honest limits
- No custom shaders, GPU FFT, planar/SSR reflections, screen-space refraction,
  depth-buffer object foam, or true volumetric clouds. Normal/roughness PBR
  maps now drive visible sky reflections/glints across the surface, but shading
  detail stops at Roblox's SurfaceAppearance PBR model.
- SurfaceAppearance textures can take several seconds to stream after a fresh
  play start; early screenshots may show un-textured SmoothPlastic glare.
- Cloud deck is painted cards/lobes; silhouettes are soft/painterly, and calm
  preset shows layered slab-like cloud banks up close.
- Hero wave-curl meshes (`OceanHeroVfx`) are installed but disabled: the legacy
  curled sheet reads as a flat plate in the dark storm palette. Shore breaks
  are represented by shoaling wave geometry + whitewater + spray instead.
- Boat uses **server-authoritative network ownership** rather than
  client-owned physics: attempts to assign client ownership made server-applied
  VectorForce/Torque updates unreliable. Peak boat error in extreme storm slams
  is 0.45 studs (average 0.24).
- Shoaling dispersion is smoothly blended only inside the shoal band rather
  than across all kd (keeps the fast deep-water evaluator seam-free).
- No separate dusk preset; calm acts as brighter day look, storm as dark storm.
- Fastest measured Studio FPS ≈ 36; 60 FPS desktop was not reached. Mobile
  config exists (32-cell mesh, filtered waves) but was not profiled on hardware.
- Initial Blender ocean-tile/LOD-ring mesh pipeline & Unreal lookdev assets were
  superseded by the single warped EditableMesh + procedural/Python-generated
  textures; existing Blender storm-cloud GLBs remain unused in this build.

---

## Final delivery pass — TEMPEST TIDE menu + v6 storm build (2026-12-21/22)

This pass added the unified loading → title → voyage experience and one more
visual/performance/audio pass on the storm ocean. The Studio place was saved
after this build (Edit mode, version 118).

### New in this pass
- **Loading screen** (`ReplicatedFirst.Menu.MenuBootLoader` via
  `StarterPlayer.StarterPlayerScripts.MenuBoot`): original parchment chart
  close-up with baked TEMPEST TIDE wordmark (overlay branding disabled so the
  logo is not doubled), route progress track, single title, harbour backdrop.
- **3D title menu** (`src/menu/`, `MenuExperience`): live 3D harbour with
  hero board, ship, crag silhouettes, lantern lighting; parchment board
  aligned to the 3D board via screen-space projection; BEGIN VOYAGE / SETTINGS
  / CREDITS; settings (music/effects/ambience, graphics, camera, reduced
  motion, subtitles) and scrollable credits panels; gamepad/touch focus,
  reduced-motion path; Begin Voyage wipe + title jingle handoff into gameplay.
- **Menu audio**: continuous loading → title → voyage ambience and UI foley.
- **Storm sky repair**: removed the overhead canopy-ceiling, mammatus and scud
  cutout cards that rendered as hard black silhouette blobs under the dark
  storm palette; remaining storm wall/anvil/shelf/horizon-bank/rain-curtain
  layers give soft layered blue-grey storm clouds. Lightning scheduler, bolt
  beams, sheet flashes and audio remain active (server: `StormLightningServer`).
- **Water V5b PBR**: tamed normal map (`89497433873843`, slope std 0.092/0.079)
  and higher dielectric roughness (`94781486775244`, mean 0.501, range
  0.38–0.64) removed white sliding sparkle fields; `environmentSpecularScale`
  0.23. Dense-camera grid trimmed to 36×36 (1,369 verts / 2,592 tris).
- **Storm audio**: modern Audio API ambience (wind, rain, ocean), nearest-
  segment delayed thunder (3 categories), localized foley (rock/wave impacts,
  boat creaks/rigging/bow water, deck rain); `Foley=true`, `FoleyMissing=0`
  observed in playtests.
- **Rocks**: 8 rock formations (main crag PeakHeight 52, two north stacks,
  West/SouthEast/Far reefs, South stacks, East crag) plus preserved 16 legacy
  island boulders; all boulders extended 18 studs downward (tops unchanged) so
  deep storm troughs no longer expose floating bases; palette lifted for
  readable slate silhouettes.
- **Boat heave**: gravity-compensated PD servo (W = 14, ζ = 1.0, ±2 mg
  correction clamp) with vertical torque from 8 hull samples and horizontal
  sample drag; see measured error below.

### Final playtest metrics (Studio desktop, storm preset)
- `SamplerOk = true`; `Vertices = 1369`, `Triangles = 2592`; `WaveCount = 13`
  (4-band storm spectrum + rogue packet); `StormRefreshMs = 0.65–1.0 ms`.
- Studio FPS **19–21** (up from 13–15 before optimization; empty-place Studio
  baseline is ~42 FPS in this environment). Renderer `UpdateMs` ≈ 6.0 ms
  (`GeoMs` ≈ 4.6–5.0 ms, `ShadeMs` ≈ 1.1–1.4 ms). 60 FPS was not reached.
- `FoamAvg` 0.01–0.11 across wave phases (crest/Jacobian foam appears when
  steep crests pass).
- Boat storm height error (current giant 48-stud swell set, W=14 verified
  build): **avg 0.37–0.56 studs, max 0.79–1.48** across two 30-sample windows
  (phase/rogue dependent); earlier stress tuning with W=9–18 was worse and
  was reverted. Boat floats, follows swells and produces wake/impact VFX; the
  strict <0.5-stud average/max target is only met on favorable windows.
- Foley active, 0 missing assets; lightning server ready; no Lua script errors
  in console (only legacy ContentId notices).
- Title/settings/credits/loading/gameplay captured:
  - `assets/final/menu_loading_final.png`
  - `assets/final/menu_title_final.png`
  - `assets/final/menu_settings_v1.png`
  - `assets/final/menu_credits_v1.png`
  - `assets/final/gameplay_default_final.png`

### Honest remaining limits after final pass
- 60 FPS desktop not achieved in Studio (21 FPS measured with full menu/audio/
  sky/VFX; Studio itself caps empty scene at ~42 FPS here). Mobile config is
  built but untested on device.
- No custom shaders/GPU FFT/SSR/volumetric clouds; cloud deck is painted cards
  (now soft layered cards without hard black cutouts).
- Hero curl meshes remain disabled (`HeroCurlsEnabled=false`); shore breaks use
  shoaling geometry + whitewater + spray.
- Boat height error on the largest rogue crests exceeds 0.5 studs (see above).
- Boat is server-authoritative (`NetworkOwner=nil`) so server forces drive it
  reliably.
- SurfaceAppearance maps may stream in a few seconds after fresh play start.
- No separate dusk preset (calm = brighter daylight sea, normal = overcast,
  stormy = dark storm).
