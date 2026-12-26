# Tempest Tide v1.2 — shared world scripting and verification checkpoint

This is the **script-first checkpoint**, not a claim of imported production
art, GPU performance, published audio, or Roblox Studio playtesting. The
design document is the user's Tempest Tide v1.2 GDD; current user decisions
override the older personal-island and physical-garage descriptions: six
players, six sizeable personal aquarium plots on one shared island, a UI
garage, physical confirmed aquarium expansion, sophisticated normal stylized
art and animated underwater optics.

## Documented world paths

| Requirement | Actual source and state |
|---|---|
| Stormglass Dock, six independent buildable personal plots, social promenade, services and return point (§4, §14, §16) | `WorldConfig`, `WorldBuilder` and central `SubmarineBootstrap`: actual server plot allocations and independent model generation/revision; six safe fresh/compatible salt launch poses, walkable shore, services, and board/exit markers. Each visible underwater light-guide uses the corresponding exact server DockPose, never a new collider or docking authority. |
| Connected fresh/salt water with visible gate, depth and certification (§4) | Exact region box, visible reinforced arch, collision proxies, `CanOccupy` and `CanTraverse` plus actual server hull movement adapter. All four authentic frame catalog configurations tested at their compatible markers; KRAKEN can cross gate, wrong salinity and under/outside-gate paths denied without damage. |
| Traversable Sunlit Shelf, Rootmaze, Deep Grotto, Saltglass Reach; marine silhouettes and habitat (§4, §9) | Physical habitat floor/arch/log/boulder proxies and authored local clustered sites; 32 actual authoritative spawn sites, six species, private Miremaw arena. Body placement and open travel corridors tested. Ambient schools are distinct distant non-target visuals, only actual imported species; cull against real actor position and camera to avoid phantom capture-range targets. |
| Physical aquarium expansion and actual tank compatibility (§14) | Six room layouts, 10 tank sockets (two starter plus optional purchasable starter tank), 24 décor sockets per expanded plot, all room purchase doorways and visible actual catalog-priced pads. Only confirmed public DTOs create/remove rooms/tanks/decor; no touch-to-spend. Selectable DeepDome fresh/salt label follows actual persisted tank type. Native route proof covers every room/tank/visitor waypoint on all six plots. |
| Social visitors and moving exhibits (§14, §18, §20) | `VisitorAvatarFactory` uses real synthetic Roblox R15 HumanoidDescription generation, verifies structural mesh rig, no block fallback/person's avatar; `VisitorPresentation` pools one currently visited aquarium, 8 desktop/6 mobile and genuine walk/idle/inspect poses. Real owner slot generation/revision controls display, not economy-authoritative NPC transactions. `AquariumExhibitPresentation` uses real imported creature rigs, actual tank bounds and active specimen/enrichment state; bounded local clones, Miremaw fit uses intentional exhibit scale. |
| Shared major event state & legibility (§12, §20) | `EnvironmentalEventService` server owns Stormfront, Whirlpool, Silt Bloom, warning/active/end cadence, participant and current evidence. `WorldEventPresentation` consumes exact current session/event/revision, depth/region/radius/time; distinct spatial warnings, directional ribbons, whirl spiral/motes, silt cloud and depth/visibility grade, teardown on expiry. Stormfront additionally creates local above-water sky/cloud darkening, pooled native rain and increased original water crests/tint at the real surface footprint, synced to accepted warning/active/ended clock with ReducedMotion and exact restoration; underwater physics unchanged. No client-created damage or event reward. |
| Water surface, visible sunlight/caustic lines, rich optical ambience (§4, §18; latest request) | `WorldSurfacePresentation` animates exact two region planes via original verified imported texture assets: base top/bottom, additional desktop/mobile layer policy, scrolling offsets and optional actual event splash geometry. `WorldOpticsRules` uses normalized refracted sun direction, monotonic depth/turbidity/weather transmission; `WorldAmbience` pools rays and actual raycast-projected caustic surfaces, regional grade and color correction; actual foliage motion, buoy bob, motes. Source original textures are authored locally; cannot play as runtime maps until verified import. |
| Action-connected polished game feel (§19 and latest crash request) | Actual confirmed drive activity/thrust + authored BubbleExit/Searchlight markers, accepted sonar origin/range, accepted crash sequence, physical event phase, room unlock and treat burst. `WorldAudio` verifies imported Sound instances, separate ambience/SFX volume, pooled spatial cues, loops and stale/duplicate suppression. 46 original local WAVs (9 seam-zero loops), no fabricated/published IDs. Actual giant scan, close calm fish, Needlefin attack, boss tell/tether strain and durable rare exhibit cues use the original clips through distinct semantic aliases and independent dedupe/rate budgets. |
| Mobile/device scalability (§18, §38) | `WorldVisualBudgetRules` and `WorldVisualLOD`: repeated shared authored IDs, finite separate structural LOD reserve64, optional decorative LOD24/48 (mobile/desktop), near detail, distance hysteresis and distant exhibit/decoration culling. Distant structural silhouette never erased for optional cap. Server collision and interaction markers untouched. |

## Actual test evidence

All of the following use the exact source and local Lune 0.11.0; native
fixtures use real Lune Roblox Instance types with narrow explicit
supplements for engine-only APIs. They do not simulate actual Studio rendering.

| Test | Assertions passed |
|---|---:|
| `test_v12_world_config` | 320 |
| `test_v12_visitor_routes` | 2,554 |
| `test_v12_world_visual_budget` | 8,055 |
| `test_v12_world_instance_budget` | 9,834 |
| `test_v12_world_physical_routes` | 9,799 |
| `test_v12_aquarium_exhibit_fit` | 19,874 |
| `test_v12_event_visual_rules` | 4,253 |
| `test_v12_world_optics` | 15,303 |
| `test_v12_world_presentation_runtime` | 395 |

The physical route proof builds the actual WorldBuilder with explicit
native QA fallback and actual authoritative room catalog. An avatar-clearance
four-connected 1-stud walk grid uses actual collidable surfaces and conservative
0.9-stud horizontal margin. It reaches the six plot spawns, every initial/later
expansion pad, public services and launch/exit, all 60 full-plot tank interaction
points, and all visitor routes. Connected grid cells: 48,639 initially,
44,487 mid-expansion, 35,037 fully expanded. A conservative whole-hull sweep
samples compatible launch-to-habitat routes at no more than 0.8-stud intervals,
including the deep route above the Rootmaze arch and beyond its shelf before
descending. It verifies the exact native collidable proxy geometry, not
Roblox's physics engine itself.

Native strict fixture rejects missing/mismatched required templates,
rejects fake block visitor rigs, checks pool cap/teardown,
room price markers, actual specimen display/treat state, exact accepted event,
bounded water/light/propulsion effects, accepted sonar, crash, sound and
durable-receipt dedup, verified animated water texture offsets, and ambient
school actor-distance guard. Independent review reproduced a production-only
recursive model pivot dispatch hidden by the original test adapter; actual
non-adapter `PivotTo` dispatch now passes exactly once. It also verifies late
and withdrawn/replaced authentic optical texture IDs, same-root late/removed
rig sockets without cloning stable lights, immediate event-session reset,
late water overlay without duplicates, 3-second retry bounds for missing
optional whirlpool art and all teardown paths. After separate reviewer
reproduction, strict import preflight rejects all 54 shape-correct basic Part
placeholders (requires actual cloneable MeshPart/FileMesh class evidence);
late tag/metadata and arriving mesh children reconcile at bounded cadence
with original visibility restore; invalid optional LOD retries bounded to
3 seconds and do not consume real clone slots; visitor routes now follow
complete actual same-revision streamed tank/predecessor waypoint availability,
including teardown and return. This is structural evidence, not a claim
of Roblox asset IDs/content acceptance.

## Full repeated asset estimate (not GPU or StreamingEnabled result)

Preliminary source art manifest: **109 authored GLBs**, including 45 LOD1
entries and 54 mandatory world base templates. Total unique manifest
triangles 600,612; largest individual mesh 15,280 triangles. This is a
procedural local art checkpoint still subject to user-directed art refinement.
No asset is falsely marked as published.

The instance test builds six fully expanded plots including 36 rooms, 60 tanks
and all 144 décor sockets filled with the most expensive existing coral.
It measures each actual repeated placement from Builder's exact origin and
metadata, then uses the same LOD policy as runtime. Raw authored repeated
total: **391 placements, 3,309,084 triangles, 3,053 mesh nodes** before any
visual culling. Worst sampled all-loaded potential visible authored triangle
totals after the distance/LOD correction:

* Mobile: **603,072** (previous 873,596, about 31% lower).
* Desktop: **860,664** (previous 1,759,780, about 51% lower).
* Mobile central promenade: **449,444** (previous 873,596).
* Mobile shelf/rootmaze/grotto: 335,532 / 355,824 / 337,012.
* Mandatory structural LOD demand at most 50 in these samples (reserved cap64);
  optional detail variants at most24/48.

These pessimistic counts assume **all actual world placements loaded**;
they are not frame-visible triangles after Roblox frustum/occlusion culling,
measured GPU memory, draw calls or FPS. Existing sync disables
StreamingEnabled, so that is the relevant first QA baseline. The test also
reports explicitly hypothetical radial placement filters (160 stud mobile,
256 stud desktop). They are not an engine streaming claim and no setting was
changed. Next real device profiling should evaluate LOD2 exterior shells,
material batching and streaming compatibility after final art/import.

## Remaining validation/limits

* Actual Studio asset import, scale/orientation/pivot/material review and
  production required world templates are pending. The strict Build path
  fails honestly if mandatory imported assets are absent; native fallback
  only exists for explicit QA. Actual modeled aquarium reference revisions
  and final region views are deferred during script-first work.
* The genuine Roblox R15 character-generation service and actual clothes/
  accessories require Studio / authorized uploaded clothing IDs to inspect.
  No invented avatar IDs or block substitutes.
* Original texture, authored water VFX GLBs and all WAVs are local source
  assets; Studio import/verified assigned asset IDs are required. No protected
  music added, no production audio publication asserted.
* Fine-grain audio routing is now implemented: one actual accepted Giant
  scan rumble from the own sonar origin (not hidden target coordinates),
  heavy nongiant echo, close actual calm species chirp/Glowgill resonance,
  accepted Ranged Needlefin accent, boss TELL and tether warning/danger
  changes, target-arm confirmation and actual successful rare/Apex exhibit
  receipt. Five semantic aliases intentionally reuse verified original
  sources at distinct pitch/gain (Needlefin water flick, target confirmation,
  boss tell/tether strain, rare exhibit). No invented asset IDs or separate
  unverified clips. Actual listening/game-mix adjustment still needs Studio.
* Some GDD environmental visual embellishments (fully textured region-specific
  art, historical wreck landmark detail, mature aquarium cabinet/glass
  reference fidelity, mobile framerate) are art or live render verification,
  not additional game-authority systems.
* Actual engine continuous six-client movement, capture-to-dock unload,
  R15 locomotion, sound and visual performance, map streaming, real asset
  permissions and title transition still require Studio. Keep the legacy
  rollback baseline and run full central source gate separately.
