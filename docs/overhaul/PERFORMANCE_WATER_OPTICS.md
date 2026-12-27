# v1.2 water, weather and ambience presentation optimization

## Scope and unchanged behavior

This is a cosmetic client-path optimization against audit successor
`ab96d0dbf96425d2839b9e0bb95d57263605755c`. It does **not** change the
physical water, region/progression, collision, authoritative environmental event,
capture, sonar, server/network, art asset or streaming settings. No new art or
published content IDs are required.

- Water: clone-part references cached once for isolated authored crest/splash/swirl
  visuals; identical alpha skipped. Immutable shore segments, tangents and tile
  lengths precomputed. Water profile and comfort state reused per update. Real
  verified texture reconciliation, continuous flow offsets and weather footprint
  remain intact.
- Ambience: inactive pooled motion/burst effects hide only once; native beam,
  emitter, grade and texture setters run only on meaningful changes. Visual grade
  is paced at approximately 20 Hz desktop/12–15 Hz mobile and time-adjusted;
  genuine region/event/current audio routes are not visual-culling decisions.
  No extra propulsion sounds or removed accepted crash/upgrade cues.
- Exact optical validation: actual local seabed center and four corner hits
  still validate large projected cards. The worst optical update now does no more
  than eight/four sun rays plus ten/five caustic rays, desktop/mobile. Whole
  validated floor tiles are staggered; adjacent short-lived cells reuse their
  actual hit evidence. Max 36 cached cells. Freshness 0.55/0.64s with 0.30s maximum
  grace only for unchanged, still-present hit geometry; new or invalid tiles
  remain invisible until validated. Actual habitat identity and descendant
  additions/removals invalidate cached paths, and hit parent/pose/size/query
  changes invalidate affected records. Streams/camera loss/texture withdrawal
  restore or retire only the owned visual state.
- Environmental event boundary uses its exact accepted descriptor and time;
  static full warning ring geometry is not recomputed each optical tick.
  Event identity, phase, radius, opacity, cue timing and all actual active
  ribbons/clouds/motes remain. Critical event outlines never camera-cull.
- Frustum helper may sleep only optional crest transform, vegetation sway and
  small buoy bob updates. Actual full old/new bounding sphere must lie outside
  the same padded separating plane; near geometry, missing metadata and VR
  fail open. Streamed world art uses at least full authored conservative bounds
  as well as its observed mesh bounds. An object is never hidden, despawned or
  removed from collision, navigation, gameplay or audio solely because the
  camera is turned. Raw server-time phase resumes as the viewport can see it.

## Offline operation-count evidence

An instrumented Lune 0.11 native-property-backed fixture executed the **actual
modules**, with explicit native-missing Model pivot/scale/bounds, service and
deterministic raycast adapters. Same camera paths and server-clock event
timelines, 12 simulated seconds measured after 3 seconds of warm-up. Compared
60 cases covering desktop/mobile at 15/30/60 simulated Hz, including camera
loss/recovery, moving shelf, fast camera turns, ReducedMotion, verified and
fallback storm/sediment/whirlpool, and real verified texture withdrawal/rebind.
Matching fixture camera metadata enables the conservative frustum helper.
The baseline does not consume that metadata. No native property setter errors.

Selected 60 Hz source-operation counts (attempts per simulated second, **not
FPS or a measured GPU frame-time estimate**):

| Scenario | Desktop baseline → candidate | Mobile baseline → candidate |
|---|---:|---:|
| Calm shore | 7,165 → 420 | 3,354 → 180 |
| Calm underwater | 8,101 → 1,368 | 3,454 → 372 |
| Moving shelf | 8,302 → 1,434 | 3,584 → 410 |
| Storm surface (verified rain) | 10,979 → 3,357 | 4,282 → 1,001 |
| Whirlpool | 13,850 → 2,797 | 5,134 → 800 |
| Camera loss (includes 2s visible prefix) | 8,657 → 234 | 4,079 → 65 |

All 60 cases had a 52.0–98.4% reduction in counted source setter attempts.
In the moving shelf scenario, actual injected optical casts over 12s fell
1,696→1,311 desktop and 720→505 mobile. Peak optical queries in any one
frame fell **53→18 desktop / 24→9 mobile**. In steady underwater,
desktop 12s model pivots fell 2,820→1,310, mobile 1,320→458.
Repeated steady crest descendant walks fell 1,620→0 desktop and 600→0
mobile. These are executed source operation counters, not estimates of
published asset memory or Roblox rendering performance.

Phase/cue counts, visible crest/beam counts, boundary/event part counts,
water transparency modifiers, shelf/swirl and texture availability matched
baseline checkpoints except deliberate short caustic convergence:
at 15/30 Hz the moving mobile fixture briefly had 3/4 rather than 4/4
validated tiles; immediately after camera recovery it had 2/9 desktop or
1/4 mobile before all actual tiles validated at following checkpoints.
No stale or unvalidated cards were shown to force parity. Both true storm
phase transitions emitted exactly the same two accepted cues. Worst sampled
FogEnd difference was 0.952 stud during a mobile warning transition,
normally below 0.08 stud while settled. Local water modifiers matched exactly.

## Regression and native follow-up

From the project root with pinned `lune`:

```sh
lune run tests/test_v12_environment_optics_refit.luau
lune run tests/test_v12_world_presentation_runtime.luau
lune run tests/test_v12_world_optics.luau
lune run tests/test_v12_submarine_motion_vfx.luau
lune run tests/test_v12_audio_regions.luau
lune run tests/test_v12_primary_sonar_cue.luau
```

The expanded native-shaped test validates ray burst bounds, all actual floor
cards converging, invalidated native hit removal, bounded verified rebind,
real behind-camera crest sleep without alpha loss, fast turn recovery,
actual buoy/plant pivot-only sleep, missing camera/VR fail-open, and exact
teardown. Full pipeline tests are separately required.

Roblox already frustum- and occlusion-culls rendering; this change eliminates
unnecessary **script** update work, not engine draw calls by manually deleting
objects. Later native Studio and published-device testing must compare the same
camera path, quality tier and verified assets with the MicroProfiler and render
stats (p50/p95 CPU/graphics frame time, draw calls, particles, memory and mobile
thermals). Do not infer native FPS from Lune operations or enable StreamingEnabled
without independent six-plot/late-replication validation.

Primary engineering references: [Roblox performance guidance](https://create.roblox.com/docs/performance-optimization/improve),
[MicroProfiler](https://create.roblox.com/docs/performance-optimization/microprofiler),
[Camera](https://create.roblox.com/docs/reference/engine/classes/Camera),
[ParticleEmitter](https://create.roblox.com/docs/reference/engine/classes/ParticleEmitter).
