# World art and visitor performance

Compared against the audited parent `ab96d0dbf96425d2839b9e0bb95d57263605755c` with Lune 0.11.0. These are source operation counts, **not FPS, GPU draw calls, memory savings, native Studio measurements, or asset import verification**. Native Roblox already culls offscreen rendering and instances shared mesh assets. The changes reduce avoidable Luau work and cosmetic property writes.

## Changes

- `WorldVisualLOD`: exact original distance thresholds, hysteresis, structural visibility, optional/structural clone caps and sorting priorities stay unchanged. At the same camera position a settled policy is reused, including yaw-only turns. Removal, new or changed tag metadata, optional variant source identity, failed retries and lost clone instances invalidate it. Each distinct actual art key shares one variant lookup per tick. Two world descendant signals mark changed original parts; one staggered quarter integrity sweep per tag scan catches missed notifications. Metadata reconciliation remains at the original cadence (~1.95 seconds); absent signal support retains the original full scan. Restore original local transparency even after a deferred removal, hide newly arrived originals when necessary, and never rewrite an already hidden part. Optional failed imports retain the existing visible detailed fallback. Local LOD/crest clones skip unrelated replicated-world-art tag registration.
- `WorldBuilder`: compare-before-set only for actual authoritative plot display fields/labels and world display counters. No altered owner, topology, receipt, collision, revision, or stale-state checks; actual changed values replicate normally.
- `VisitorPresentation`: compare actual streamed route marker positions, unlocked rooms and occupied tanks before rebuilding path arrays/signatures; same public revision can still invalidate missing/changed/restored geometry. Preserve every route sample, time increment, continuous rotation, proximity feedback, reaction callback and actor identity. Shared conservative camera test sleeps only optional model transform/joint writes if both current and last displayed full body bounds lie safely outside the same padded camera plane. Near guard preserves feedback; unsupported projection/VR/missing bounds fails open. New front-facing pose is committed on the next actual update with current continuous phase. No visitor model is removed because of camera yaw, no gameplay visibility or authority changes.

## Measured paired scenarios

Actual WorldBuilder-built six mature plots, all rooms and tanks, 144 coral decorations, 391 authored placement records and 3,053 source mesh nodes from exact committed GLB metadata. The headless LOD fixture uses corresponding native-shaped MeshPart nodes and an explicit model clone/transform adapter because Lune does not implement native imported-model bounds/ScaleTo; the stream signal branch is explicitly adapted. Same 60Hz step, 20s settled camera, then yaw twice at fixed position, then 144-stud translation; the two runs have identical measured settled states and authored triangle estimates, not rendered-visible triangle counts. Visitor cameras matched at a real Plot01 front-side position, six/eight active native-shaped genuine R15 visitors.

| Work | Mobile baseline -> candidate | Desktop baseline -> candidate |
|---|---:|---:|
| Settled/yaw LOD policy decisions per 20s | 12,121 -> 0 | 12,121 -> 0 |
| Settled/yaw LOD sort comparisons | 103,788 -> 0 | 103,943 -> 0 |
| Settled variant source lookups | 13,857 -> 1,147 | 14,229 -> 1,147 |
| Descendant scans (signal-shaped adapter) | 3,128 -> 782 | 3,128 -> 782 |
| Descendant visits (signal-shaped adapter) | 24,424 -> 6,106 | 24,424 -> 6,106 |
| Unchanged hidden modifier writes | 20,584 -> 0 | 19,072 -> 0 |
| Actual travel clone creations (144 studs) | 52 -> 52 | 69 -> 69 |
| Actual travel restores | 510 -> 510 | 636 -> 636 |
| Opposite-view visitor model pivots | 7,200 -> 2,420 | 9,600 -> 3,032 |
| Opposite-view visitor joint write attempts | 86,400 -> 29,040 | 115,200 -> 36,384 |
| Opposite-view visitor samples | 7,200 -> 7,200 | 9,600 -> 9,600 |
| Stable route candidate/signature preparations (20s) | 430 -> 0 | 430 -> 0 |

Front-facing visitor transform/joint counts are unchanged (7,200/86,400 mobile, 9,600/115,200 desktop). WorldBuilder 72 actual accepted mature-plot revisions with one changed forecast metric and new revision each (unchanged geometry/storage): 5,040 -> 144 actual attribute setter calls, 216 -> 0 other property writes, zero new art requests in both.

A separate diagnostic using actual authored placement bounds tested yaw-based optional allocation only within existing priority class, not actual engine occlusion. Mobile Reef gained ~2.58 potentially visible optional instances on average but added 28 clone replacements per 350-degree turn; desktop Harbor gained ~3.03 on average with 31 replacements; most other camera samples gained none. This is why existing distance allocation is retained rather than adding yaw-driven clone churn.

## Verification and next native QA

- `lune run tests/test_v12_world_performance.luau`: 1,253 actual native-shaped checks covering fixed-position/yaw policy reuse, late hidden part, deferred reparent, bounded missed-signal recovery, optional source replacement/lost clone, original modifier restore, mandatory silhouette and cleanup; two simultaneous actual visitor presenters compare exact continuous sample/root path/rotation and feedback with fail-open reference, measured behind-view pivot reductions, immediate front/VR wake and same-revision moved/removed/restored path markers.
- `test_v12_world_presentation_runtime.luau`: existing native-shaped presentation + strict engine-only adapters, 409 checks before later parallel edits.
- `test_v12_world_visual_budget.luau`: 8,055 checks.
- `test_v12_visitor_routes.luau`: 2,554 checks.
- Existing six-owner authored placement budget test remains applicable (9,834 checks on parent). No mesh, palette, collision, economic data or gameplay ownership changed.

Sources: [Roblox MicroProfiler tag reference](https://create.roblox.com/docs/performance-optimization/microprofiler/tag-table) explains existing engine frustum work; [Roblox Streaming techniques](https://create.roblox.com/docs/workspace/streaming/techniques) covers streamed instance arrivals/loss; [BasePart LocalTransparencyModifier](https://create.roblox.com/docs/reference/engine/classes/BasePart#LocalTransparencyModifier) is local-only. Native cold/late stream, actual imported variants and R15 animations, real camera projection property availability, rapid camera motion, mobile/desktop MicroProfiler and memory remain explicit private Studio/device QA. The shared camera helper fails open when native shape metadata is unsupported instead of making unsafe visibility assumptions.
