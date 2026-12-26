# Tempest Tide v1.2 environment optics / effect refit

## Actual deliverable
Original procedural RGBA source images, client-only visual implementation and
native-Instance integration tests. No new 3D models, no Studio session, no upload,
no third-party reference pixels or music. This change must not be advertised as
a screenshot or final GPU rendering test.

* Source: `assets/models/overhaul_world/source/build_environment_vfx_refit.py`
* Source texture records with exact SHA-256 and null publication IDs:
  `assets/models/overhaul_world/vfx_textures/vfx_manifest.json`
* Offline animation composer: `assets/models/overhaul_world/source/preview_environment_optics.py`
* In scratch `v12_environment_vfx_refit/previews`: actual original alpha contact
  sheet, water clarity composite, looping comparison GIF and
  `Tempest_Tide_Water_Optics_Offline_Demo_Final.mp4` (12.000s, 896×504, 15 fps,
  180 frames, H.264, no audio; full decode verified). These show actual source
  texture animation on mathematically projected test surfaces, **not** native
  Roblox footage or final island art.

The 11 manifest images total 1,142,431 compressed bytes; estimated ideal
uncompressed RGBA plus full mip chain 5.979 MiB, before engine-specific texture
compression or residency. All dimensions/modes/files/hashes checked. These
records exclude the separate 2-texture submarine motion manifest and separate
creature effect atlas. Existing former water contact sheet is a legacy preview,
not a canonical asset record.

## Runtime implementation and bounds

- `WorldOpticsRules.SurfaceProfile`: Schlick-style R0=.0204, grazing-angle
  reflectance heuristic, deeper surface alpha and darkening during actual local
  Stormfront. Only owned local transparency modifiers and texture layers are
  changed. Preserve shared water planes, collisions and original local alpha.
  This is not an implementation of a programmable Fresnel shader.
- `WorldSurfacePresentation`: original irregular multiscale 512² freshwater,
  saltwater and highlight images, continuous staggered counterflow; mobile
  3 texture layers per water plane, desktop 4. Reduced motion slows scrolling.
  6/12 pooled shore strips registered at the actual source island's
  64 segment waterline, near-camera only, excluding launch pier opening.
  No shoreline foam on native fallback island. If island geometry changes
  tomorrow, update the exact waterline function to match the rebuilt ring.
  One billboarded original distant storm bank only from real matching
  Warning/Active descriptor and above-surface viewer, invisible after
  expiration/wrong region/submergence. No global weather authority change.
- `WorldAmbience`: shallow teal attenuation, refracted actual sun shafts with
  stretched soft longitudinal/transverse mask, 4 mobile/8 desktop beams,
  refraction geometry blocked by real habitat ray hits and bounded to current
  water region. Ray paths update only on cell/region/habitat change or
  0.65s/0.50s cache expiry; actual time-varying opacity/width, not geometric
  drift through more walls. One cast each path; ~6/16 casts per second
  stationary camera worst normal case. Existing floor projection checks
  center + at most 4 corner rays per patch: 4/9 patches, regular 0.45s refresh
  (~45/~100 casts/sec max regular case, plus grid transitions). Separate
  coarse and fine caustic textures on desktop, world-stable counterflow and
  depth/event attenuation; none in deep zone, on invalid hits or dry.
- Soft particle source replaces old fallback when verified imported; no
  overlapping fallback spheres/streaks. Water micro-motes and rising bubbles
  each use one emitter sharing one local volume. Rate×max lifetime at full
  quality ≤8.96 mobile/19.88 desktop theoretical steady-state live count.
  Above-surface storm rain uses one emitter ≤16 mobile/34.56 desktop at full
  actual intensity, reduced motion halves rates. Old capped native fallback
  kept when no verified source/engine property failure; exact current storm
  and actual camera gating, clear on camera loss, withdrawal or stop.
- New native effect instances are local, anchored/noncollision/CanQuery=false,
  no physics or gameplay input. No new network events, no audio changes.
  Canonical `WorldEventVisualRules.SurfaceStorm` remains the actual weather
  footprint gate.

## Native checks and visual validation
`lune run tests/test_v12_environment_optics_refit.luau`: 2,397 checks, exact
native classes plus injected strict deterministic ray/service adapters,
Fresnel/depth/region, original local alpha, 64-ring continuity, real sourced
shoreline vs QA graybox, storm warning/expiry/view, ray occlusion/cached
cast counts, distinct fine texture, particle object count/gating, teardown.

`test_v12_world_optics`: 15,303 checks. Combined actual existing
`test_v12_world_presentation_runtime`: 408 checks at this checkpoint.
Separate merchant world fixture now 246 checks (see below).
Actual image/manifest and video decode proof passed. No FPS benchmark claimed.
Need real Studio visual validation after verified import of exact image IDs:
near-water alpha/panel ordering, texture-on-transparent-Part shading, caustic
surface readability, beams against rock ledges, cloud-card horizon/terrain
Clouds coherence, particle sprite blend, low-end device GPU/frame budget,
reduced motion and actual surface/underwater transition. Native Roblox cannot
implement custom flow-map shader, true screen-space reflection, physical
planar reflection, volumetric multiple scattering or custom tone mapper via these
instances. These are useful authored engine-supported approximations. Docs:
[BasePart](https://create.roblox.com/docs/reference/engine/classes/BasePart),
[Texture](https://create.roblox.com/docs/reference/engine/classes/Texture),
[Beam](https://create.roblox.com/docs/reference/engine/classes/Beam),
[ParticleEmitter](https://create.roblox.com/docs/reference/engine/classes/ParticleEmitter),
[performance](https://create.roblox.com/docs/performance-optimization/improve).

Exact import keys require verified Texture/Decal with real ID under
`ReplicatedStorage.TempestTide.V12.Templates.VFX` and
`TT_VerifiedVFX=true`. No asset ID is invented in production. Null source
records indicate import required; source-free native fallbacks remain available.

## Shared physical merchant world (separate later user request)
Four shared markers `World.Merchants/<id>/Interact`: FrameDealer(-88,6.3,-6),
FrameEngineer(-29,6.3,6), UtilityDealer(29,6.3,-6), GearDealer(88,6.3,6);
NPC ground stand ±10 Z at same X, central walkway remains unobstructed.
Six own-plot contractors `Plots/<PlotId>/Markers/AquariumContractor`,
plot-local (10,3,-36) marker and (10,.16,-38) ground stand, both orientations.
Existing authentic R15 synthetic visitor factory supplies verified mesh rig
clones, distinct outfits/role name and BillboardGui sign; no fake block body,
no fetched real user's outfit, no new mesh model. Native clone and noncollision
tested; actual Roblox avatar generation and visible rig quality pending Studio.
60-second bounded initial mount retry; actual template ChildAdded/ReadyCount
subscriptions for late generation and cancellation/cleanup. No duplicated rigs,
wrong same-name model not overwritten, marker readiness false when missing or
wrong. Central Context strict actual NPC validation and UI authorization are
owned by the central/commerce agents. The native integration fixture
`tests/test_v12_merchant_world.luau` passed 246 checks including delayed 17s
template appearance, actual 10 rig clones, name signs, spacing, collision and
shutdown. Native Model pivot and external avatar acquisition remain explicit
engine operations/fixture adapters, not fabricated Studio proof.
