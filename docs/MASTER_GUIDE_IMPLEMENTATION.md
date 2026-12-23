# TEMPEST TIDE — Master guide implementation status (2026-12-23)

Source spec: `C:/Users/divya/downloads/Tempest_Tide_Master_Ship_Physics_Fog_Clouds_SeaStates_Guide_1.md`
Scope executed: every non-ship system in the guide. Ship model import, collision proxy,
buoyancy probes/controller, sailing controls/wind-rudder propulsion, crest response,
capsizing, transit approach through tunnel, and ship crossing detection were intentionally
NOT implemented because the user has not added a ship model yet.

## Implemented

### Far-distance fog (Part XXVII)
- `StormWeatherDirector` owns one `TempestAtmosphere` under Lighting: FullStorm Density
  `0.13`, Haze `1.0`, StartDistance `280`, Offset `.22`, Glare `0`, Color `(105,116,126)`,
  Decay `(48,58,69)`; Lull/StormBuilding/Squall/Extreme/EyeRelief/VisibilityPocket profiles
  with cancelable smoothstep transitions (Lull→Storm 10 s, Storm→Squall 6 s, Squall→Storm 14 s).
- `StormWeather` and `StormPresets` no longer write legacy FogStart/FogEnd/FogColor; lightning
  flashes never alter fog.
- State replicated once per change via Workspace attrs + `ReplicatedStorage.StormWeatherStateChanged`;
  server bootstrap: `ServerScriptService.StormWeatherDirectorServer`.

### Sky-integrated storm clouds (Part XXIX)
- No 3D cloud models/cards/spheres: skybox (`StormSkyConfig.SkyFaces`, skybox-only mode) plus one
  native `Clouds` instance under `Workspace.Terrain` (`StormCloudLayer`).
- Skybox: 1024² edge-feathered storm cloud faces; horizontal banded storm deck on the forward
  face and isotropic turbulent cloud faces on the other five faces (removes zenith/cube-edge
  streaks), lightning-lit flash variants. Title uses `SkyFacesTitle`; native Clouds are
  client-suppressed while the title menu is active so skybox + moon stay unobstructed.
- Native Clouds: Cover/Density/Color profiles blended by stage, brief pale flash tint during
  lightning, driven by coherent `Workspace.GlobalWind` (`(22,0,-10)` FullStorm; 2.5–8 s blends).
  Tuned subtle (FullStorm Cover `.28`, Density `.14`) because the guide's `.82/.62` trial rendered
  as dark diagonal slabs that hid the skybox clouds and moon in Roblox Studio.
- Rain/mist/sheet lean follows the same wind vector.

### Visibility & optimization (Part XXVIII)
- `DecorativeVfxCuller` (client-local, 0.25 s interval, enable <500 / disable >620 studs hysteresis)
  for tagged optional shore-spray emitters only; never touches ocean/ship/lightning/gameplay.
- `StormRockFormations` visual Models set `LevelOfDetail = SLIM` (collision proxies remain in
  `StormRockProxies`).
- `Workspace.StreamingEnabled` left unchanged (recommended follow-up: validate runtime-created
  Workspace systems, e.g. tunnel/ocean/rocks, then enable streaming where safe).

### Sea-state system & waves (Parts XXX, XXXII)
- New `SeaStateProfiles` + `SeaStateController` under `OceanShared`: Small, Moderate, Rough,
  VeryRough, Huge, VeryHuge, Phenomenal with guide multipliers, shared-clock deterministic
  smoothstep transitions, phase continuity, retargetable transitions, foldover budgets
  `.30/.42/.55/.68/.78/.82/.85`.
- 10-component deliberate five-layer field (long swell, cross swell, wind sea, short chop,
  micro detail) with stable distinct wavelengths/directions/phases and deep-water dispersion
  frequencies; 7–10 components per preset. Fast/slow sampler agreement `<3.2e-12`.
- Rare long-swell escalation set every 180–225 s (configurable boost/hold/release, phase
  continuous) with QA attributes.
- Localized breaking/foam via Jacobian compression; foam only on steep crests scaled by
  state Foam/BreakThreshold; detached `StormFoamVfx` card quads disabled (`FoamVfx=false`)
  because they read as floating white stickers.
- Water PBR V6: `StormOcean_NormalV6` 118584742704503, `StormOcean_RoughnessV6` 99490818682928,
  ColorMap V3 `103460126307086`: seamless elongated irregular ripple normal (RNM pre-blended,
  slope std .047/.033), broad subdued roughness `.515`, no dual-normal shader/second plane.

### Weather director (Part XXXIII) & extra immersion (Part XXXIV)
- `StormWeatherDirector` single source of truth: stages Lull / StormBuilding / FullStorm /
  Squall / Extreme / EyeRelief; drives fog, Clouds, GlobalWind, rain/lightning multipliers
  via StormWeather/StormPresets, SeaStateController, visibility profiles, rare squalls and
  storm-grey visibility pockets; API SetStormStage/SetSeaState/SetSquall/GetCurrentWind/
  GetCurrentSeaState/GetCurrentVisibilityProfile.

### Non-ship tunnel, waterfall VFX, lens droplets (Parts III, XI, XII)
- `TunnelEnvironmentServer` builds `Workspace.Tunnel` at origin `(-420,4,420)` (entrance
  z=420, portal z=270): 350+ parts across VisualShell/EntranceRim/PortalRim/RockRibs/
  SourceLedge/WaterChannel/CollisionProxies/CameraMarkers; chunky irregular slate sea-cave
  arch with reference clearance 34×58 studs (future ship: ~56L×18B×40H), visible source
  ledge, collision proxies separate, local cave lights. (Deterministic rotated slate chunk
  assembly because no usable Blender cave GLB existed.)
- `StormWaterfallVfx`: 19 textured Beam ribbons (main cascade, source spill, side rivulets,
  broken mid streams), 7 curtain panels/sheets, plunge pool/whitewater patches, 9 bounded
  emitters/two particle classes, impact/side/rise mist, backlight pulse; max ~238 particles;
  API setCascade/burstBowSplash/burstHullPass/setSternClear/clearEffects/update; idle active
  in tunnel, bursts bounded, distance-culled >420 studs.
- `WaterLensDroplets`: per-player local ScreenGui `WaterLensDropletsGui`, 7 uploaded transparent
  droplet sprites, 3 layers (specks, larger beads, runoff streaks/smear), reduced-motion aware,
  auto-clears ~2.3–2.7 s after stern clear; API onBowCross/onHullCross/onSternClear/clearDrops/
  triggerFullDemo; QA RemoteEvent `TunnelLensDroplets` / `TunnelIntegration` BindableEvent.
  Verified via real demo remote: 8 active droplets, screen beads visible, HUD readable.
- No cave/waterfall audio uploaded (none existed; hooks exposed).

## Verified in Studio Play (final build, saved place version 165)
- Title: stage=title, VFX active, native Clouds suppressed (cloudsTitle=false), no full-screen
  border, wordmark complete/unclipped, board upright, moon detailed at 2.2°, storm sky clouds
  visible, water bright enough, 0 script errors; menu buttons stable (no jitter), 13 voyage
  remotes created.
- Gameplay: Fps 31–34, UpdateMs 5.5–7.9 ms, SamplerOk=true, WaveCount=10, WaveHs≈21.96,
  SeaState=Huge, Weather=FullStorm, Fog .13/1.0/280, GlobalWind (22,0,-10), SkyboxOnly=true,
  StormCloudCards=0, BoatHeightError≈0.003–0.23, FoamVfx=false.
- Gameplay visuals: clean banded storm sky + subtle native clouds (no diagonal slabs), V6
  elongated ripple water (no gravel sparkle), multi-scale waves, 12 outcrops + island bases
  down to ocean floor, rocks not floating.
- Voyage UI: Choose Voyage, Multiplayer lobby browser, Create Crew (themed brass arrow
  selectors for Max Crew/Visibility, uploaded `ui_arrow_left/right`), Crew Room and 15 s
  Countdown verified in Studio; Crew/Countdown verified by real server RemoteEvent simulation.
- Tunnel/waterfall built at runtime (19 beams); tunnel interior screenshot verified.
- Lens droplets demo verified via server RemoteEvent.

## Honest limitations / deviations
- **Ship, buoyancy, sailing, crest response, ship transit/crossing** not built per user's
  explicit instruction (no ship model yet). Tunnel dimensions use reference clearance and can
  be revisited when the real ship arrives.
- **Dedicated Lobby/Game places were not created**: Open Cloud place creation returned 403
  (Resources not authorized). VoyageConfig uses same-place reserved-server fallback with fresh
  `TeleportOptions.ReservedServerId` GUIDs; a published multi-client test (4 players) could not
  be run from Studio. Server logic validated via Lune tests; UI via Studio + simulated events.
- **Published multi-client teleports** remain unverified; in Studio Play, TeleportAsync causes
  session restart and does not exercise real reserved-server arrival.
- **Skybox art** is procedural banded/isotropic storm clouds rather than a hand-authored
  single cumulonimbus tower/anvil; it is seamless and readable but not a literal supercell
  painting. Native Clouds values are lower than guide's initial `.82/.62` trial to preserve
  visibility of the skybox/moon.
- **StreamingEnabled** not toggled; SLIM is set on rock Models and decorative VFX culling is
  active, but SLIM benefits require streaming enabled after validating runtime Workspace systems.
- **Cave shell** uses deterministic slate chunks (non-collidable) + invisible proxies, not a
  Blender-sculpted organic mesh, because no usable tunnel GLB existed in the repo.
- **Tunnel interior global waves**: the storm ocean mesh still exists under the tunnel; a
  local plunge-pool plane covers most of it, and a future renderer exclusion mask is needed
  for full separation.
- **Cave/waterfall audio** not added; no suitable audio assets existed and none were uploaded.
- **Sea state Hs cap**: on the playable Hs18 storm baseline, Phenomenal resolves to ≈29 studs
  (~8 m), below the guide's >14 m Phenomenal reference; giant moments come from rare
  long-swell escalation rather than a permanent 50-stud sea.
- **WeatherDirector cloud flash** briefly tints native Clouds; skybox lightning swap handled
  by existing MenuStormVfx/StormWeather flash systems.
