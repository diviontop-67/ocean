# V1.2 radial world geometry (source/native-shaped proof)

This is the actual **gameplay geometry** migration, not a new chart decal or
a final imported environment model. The old rectangle-only floor GLBs remain
in the project as historical source art. They are no longer spawned or
required by `WorldBuilder.ValidateTemplates`; every other actual required
mesh/template remains strict, and QA-only visual fallback remains guarded.
Every world mode builds and verifies the canonical native bed and water
facets before setting `RadialGeometryReady`. Final textured terrain/art and
native Roblox Studio visual/performance verification remain separate.

## Shape and access

- Stormglass's six physical aquarium plots, plot/merchant/station IDs, all
  twelve fresh/salt berth markers, harbor and island are unchanged. The
  occupied land column is the union of the actual 250×202 core proxy and
  shared authored 64-vertex coastline. Its native submerged foundation
  closes the old water-under-island shortcut; above-water routes are intact.
- The southern freshwater half-disc is centered at world X/Z = (0,0),
  has radius 580, and admits Z ≥ 0. Its navigable near-island shallows end at
  radius 180. Sunlit Shelf spans 180–285, Rootmaze 285–405, and Deep Grotto
  405–580. Exact radius 285/405 belongs to the outer band. Underwater habitat
  species remain vertically bounded by each canonical zone.
- The northern freshwater apron is X −165..415, Z −145..0. Saltglass is a
  separately gated northern cove X 155..415, Z −365..−145, with the retained
  reef footprint X 182..388, Z −345..−175. There is no salt ring blocking
  freshwater progression; the north cove remains the truthful rectangular
  geographic footprint for this stage (no cosmetic fake rounded boundary).
- Gate center (235,−14,−145), aperture X 219..251 / Y −24..−4.4 and half
  length 5 unchanged. The actual salinity wall ends at the apron, not at
  the larger southern AABB. Equality on center Z −145 is freshwater;
  hull movement across it requires the whole certified aperture and both
  water certifications. Existing center-rated depth limits remain
  unchanged. Actual hull extents—not a point alone—govern floor, surface,
  region, gate and deep pressure safety.
- Southern bed slope anchors (radius:Y) are 0:−27, 270:−27, 300:−55,
  380:−55, 430:−125, 580:−125. North/salt ramp/grid cells use one immutable
  piecewise planar source per cell and its exact lower diagonal; the
  gate floor is −25 with a continuous salt transition into the −48 reef
  and deeper outside bed. Deep pressure is required for any hull portion
  below −64 within the Deep Grotto horizontal band. The relocated upper
  grotto research point (279.61,−48,333.23) retains pre-KRAKEN access.
  The private Miremaw center (461.33,−78.5,205.4) retains the full arena
  and encounter-body constraints without chart disclosure.

## Canonical API (WorldConfig)

`RegionFootprintAt` / `ZoneFootprintAt` are horizontal, exclude occupied
land, and accept a position or X/Z scalars. `RegionAt` / `ZoneAt` additionally
check signed depth against the actual bed and habitat range. `FloorAt`
returns the bed datum, including below the island for native foundation
construction. `MaxFloorInBox` checks the full projected rectangle;
`MaxFloorInDisk` uses exact nearest radial distance in the south and
conservative bounded rectangle extrema in the apron/cove.
`RegionContainsDisk/Box` and `ZoneContainsDisk/Box` check complete horizontal
footprints, independent of broad AABBs. Region and zone ID namespaces are
separate so the shared Saltglass ID remains unambiguous.
`CanOccupy` / `CanTraverse` support actual nonnegative 3D hull half-extents;
whole swept-volume certification uses midpoint envelopes expanded by half
the local displacement at ≤1.4 stud intervals, not endpoint sampling or
inferred collision art. `LevelHullExtent` provides conservative level
all-yaw guidance bounds. `WaterSegment` applies the canonical region/body
path to ecology without introducing submarine certificate authority.
Native server collision still retains actual solid casts/overlaps; the
known generated floor and island face metadata enables avoiding *only*
false positives from their non-filled rotated AABB corners after actual
canonical certification.

`HorizontalWaterIntervals(z)` and `FootprintIntervals(z0,z1)` expose
ordered disjoint actual region/habitat spans to chart and circular map.
The complete-strip version conservatively fills only actual water across
the whole strip; ambiguous curved transition pixels may stay the ordinary
water tint instead of falsely labeling a region. The map does not receive
private creature locations. Frame certificates, local waypoint intent,
published landmark IDs, and actual accepted timed anonymous sonar
remain separate from cosmetic geometry.

## Native geometry, budgets and evidence

- Exact 64 south sloped sectors; flat surfaces are merged into co-planar
  inscribed half-disc trapezoid strips, with lower inner underfill *below*
  the visible shallower bed. Apron and cove use exact canonical native
  planes. Direct parts expose actual top/bottom face names and three/four
  world-space vertices. Water uses 80-stud bounded cells clipped to the
  real inscribed outer arc; no rectilinear water beyond the actual basin.
  A thin surface under the central occupied foundation is visually
  occluded; the shared authoritative water footprint excludes it.
- Initial 944 bed facets optimized to 717 (−24%); 333 local surface tiles,
  129 native foundation facets. 1,179 newly generated physical/visual
  primitives, 837 wedges + 342 rectangular parts (10,800 simple triangle
  estimate, not a GPU measurement). No per-frame allocation of terrain.
- Actual all-loaded native six-fully-expanded plots with all 144 decor
  sockets: predecessor 6,960 descendants / 5,861 BaseParts / 366 collidable;
  optimized radial 8,121 / 7,028 / 1,206. The collision count reflects real
  generated bed geometry, not one old inaccurate rectangle. This is why
  bounded surface/optic updates and shared repeated asset LOD matter.
  Existing authored metadata estimate (all meshes without visual culling)
  3,309,084 → 3,306,076 triangles, 391 → 387 placements. At sampled actual
  region references, existing authored LOD policy worst mobile all-loaded
  603,072 → 601,180; desktop 860,664 → 854,188. These estimates exclude
  new native primitive triangles, are not actual FPS and assume current
  all-loaded/non-streaming configuration.
- `test_v12_radial_geometry_contract.luau` reconstructs top face vertices
  from actual native Part/WedgePart CFrames/dimensions; checks 3,389 sampled
  support points, no facet above the actual bed and maximum **visible
  conservative bed difference 0.17983 studs** (<0.25). 33,443 checks pass.
  It also checks whole event disks, all 32 spawn and 60 habitat site IDs,
  all six fresh/salt berth sets, true ring seams, strict template missing
  actual required mesh vs obsolete floors, private boss pressure and
  upper survey access. `test_v12_world_config`: 320 checks.
  `test_v12_world_physical_routes`: 9,559 actual native proxy/route checks,
  48,639/44,487/35,037 reachable walking-grid samples at starter/mid/full
  plot expansion. `test_v12_world_instance_budget`: 9,788 authored
  placement and LOD policy checks at actual reference positions.
  Native Studio raycast, rendered water seam, controller/multiplayer,
  mobile FPS and imported final art QA are still required.
