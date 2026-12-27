# Authored ocean terrain: Stage-1 private import and geometric admission preflight

**Status: source verified; no live terrain admission.** This is a strictly non-activating
successor to the authored ocean checkpoint `ac078a11b2d0d491677f84aab02426d2b9e0571c`.
The production builder, canonical floor/region/gate envelopes, voyage rules, native
collision and visible world are unchanged. No model was imported into Roblox, no
new asset ID was created, no API/experience setting was changed, and no source
proxy is registered as a live solid. This handoff covers ocean terrain only.

## Immutable, actual source basis

- Actual source: eight regional GLBs under `art/ocean_checkpoint/terrain/regions/{Near,LOD1}`
  plus `terrain/proposed_collision/ProposedTerrainCollisionOnly.glb`. All nine
  exact SHA256s are in `TERRAIN_SOURCE_DATA_MANIFEST.json`; no GLB bytes changed.
- Existing radial `WorldConfig.luau` SHA256
  `d191faa97beaff179b275a20520ad3d6d1a1e4e863d044fc9af94f1dd57f517d`;
  artist source basis `598ff9ebfed9cac480086bcf21548f49ec2c9c83`.
- 312 formations (229 potentially traversable solid interior formations, 83
  exterior), 1,850 original convex components, 123,810 convex extreme vertices;
  672 near / 447 LOD1 actual visual nodes and 1,210 / 760 raw glTF primitives.
  Actual terrain totals 1,055,642 near / 378,006 LOD1 triangles. 
- `TerrainChunkManifest`: 166 deterministic region + 80-stud horizontal cell
  ownership chunks with original node names, full world union bounds and actual
  near/far triangle counts. It is a package/scheduling map, not a live distance
  or camera-culling subsystem and not collision geometry.
- 25 generated Luau modules totaling 1,705,045 textual bytes, mapped only to
  `ServerScriptService.OverhaulWorldServer`, lazily loaded only when explicit
  staging runs. No client replication of the optional source package. Fourteen exact component pages store per-formation
  signed 16-bit original convex vertices at Q256 (per-coordinate error ≤0.001953125
  studs). No decimated box or guessed rock silhouette. All generated output hashes
  are checked against the actual committed bytes. Candidate digest:
  `f9c57f58506890c8047cf5d74b65f3b4c7bfd549e2387c1a533ae9fc6a34fff7`.

Earlier audited original near mesh vertices were all covered by the proposed
convex union within 0.00149 stud tested plane margin. LOD1 is not identically
shaped: 8,682 / 93,369 sampled LOD1 vertices were >.05 outside that union and
worst plane lower-bound departure was .773. Coarse 6/18/26-plane compound
envelopes also introduce material excess (p95 13.11/6.55/5.92 studs); never use
these as narrowphase hulls. A live contact-range formation needs the verified
near visual, not the coarse/different far silhouette.

## Explicit native staging registry

Create this separately in a private Studio import/test *only after* the correct
GLBs have actually been imported and inspected. Do not relabel ordinary synthetic
Parts, placeholder meshes, or old world geometry as verified source. The current
ordinary world does not attempt to find, clone or load any of these templates.

- `ReplicatedStorage.TempestTide.V12.Templates.TerrainVisuals` (Folder) with
  direct `Near` and `LOD1` (Folder) children. Each contains exactly four direct
  Models named `Sunlit_and_Apron`, `Rootmaze`, `DeepGrotto`,
  `SaltglassReach`. Import each corresponding raw GLB in authored absolute
  world X/Y/Z, preserving scale, orientation and all source pieces. Do not call
  generic Model:PivotTo or fit whole geometry to a bounding box.
- `ReplicatedStorage.TempestTide.V12.Templates.TerrainCollisionCandidate`
  (Model), holding the 1,850 genuine convex proxy source meshes, separate from
  render art. Hull is the proposed native collision fidelity, not yet proof.
- Set `TT_TerrainCandidateDigest` exact string above and
  `TT_TerrainImportVerified=true` on the visual registry root, each regional
  Model and collision candidate Model. Each regional and collision Model also
  needs `TT_TerrainSourceSHA256` equal to its actual source GLB SHA, not the
  digest for a different tier. Never set attestations before inspecting source
  identity, transforms, materials, geometry and primitive mappings.
- Each actual MeshPart requires `TT_TerrainNodeId` exact authored glTF node
  name and `TT_TerrainPrimitiveOrdinal` integer. Ordinal 0 is allowed **only**
  for a verified combined complete node; alternatively assign 1 through the
  exact complete source primitive set where the importer splits materials.
  No fuzzy suffix or geometry fallback. Set `TT_TerrainMeshVerified=true` only
  for the corresponding real inspected native imported mesh. The source
  validator checks all expected names/ordinals and world AABBs; an empty
  MeshPart, fake ID, unverified or ambiguous node fails.
- Imported staging MeshParts must be Anchored, Archivable, with CanCollide,
  CanTouch and CanQuery all false. Proxy MeshParts must use Hull collision
  fidelity candidate. The preflight rejects active script/controller/joint/
  interactive descendants and limits descendants. Its bounds tolerance .08–.12
  studs covers importer rounding/thickness only, **not** native hull fidelity.
  Nonempty native MeshId syntax is just a preflight requirement. It cannot
  verify a referenced asset's actual bytes or access permissions by itself.

`TerrainAdmission.Preflight` accepts only a deliberate private request and
never clones, writes templates, changes visibility, or installs an authority.
Explicit private Studio QA can set `Workspace.TT_TerrainPreflightRequested=true`
before boot; the existing private QA gate plus this request controls a single
read-only preflight after the normal old builder succeeds. If not requested,
there is no terrain module load or recurring terrain work. An incomplete private
server sync reports `MissingTerrainPreflightModule` rather than waiting indefinitely
or blocking the old world, and clears stale diagnostic proof from any earlier request. The actual old world
can show diagnostic attributes `TT_TerrainAdmissionActive=false`,
`TT_TerrainPreflightStatus`, candidate digest and checked counts. Disabled,
missing, mismatch, unsafe, errors and even
`TemplatesAndSourcePassed_NativeParityPending` **all remain Admitted=false**.

## Real geometric preflight, not broadphase collision

`TerrainConvexRules` uses conservative horizontal spatial cells plus formation/
component bounds to enumerate candidates. These cheap boxes are not a collision
response. For actual narrowphase it uses support-mapped GJK simplex closest-point
separation with genuine convex source vertices and a 0.012 stud conservative
query margin. Swept fixed-world-axis boxes are the exact Minkowski sum of
a box and a segment; not a sampled endpoint shortcut. Numerical uncertainty
or unavailable source cannot certify clearance. Pages and individual decoded
vertex buffers are loaded only as first needed by this optional instance, which
supports explicit teardown. The separate prospective `TerrainPlacementValidator`
overlay calls original canonical occupancy/traverse/spawn/gate/cert/floor
functions first and then applies the exact new source geometry to box and
continuous water-segment queries. It does not mutate the original config.

`ValidateCanonical` proves the original 32 encounter spawn sites, 30 full
legal fresh/salt whole-hull berth variants, deep/salt survey, actual full
KRAKEN gate transit, source-only full boss arena, 30 geometry-only artist
reserved route edges and all nine event center points plus one locally
certified 6x6 loop per event. Reserved geographical paths are not additional
runtime movement authority, and a local sampled event loop does not certify
whole event disks or actual event-current dynamics.

## Verification performed

- Independent exact static/sweep SAT reference against original raw convex
  GLB, deterministic 9,756 queries: 6,590 hits, 3,143 clear and 23 explicit
  .035 stud numerical-margin samples (7,382 static / 2,374 sweeps). Actual
  Luau source: zero missed or false results outside margins, 3 conservative
  indecisions only; 10,311 visited cells, 48,105 formation candidates,
  35,467 component tests, 46,414 support calls, 532,362 decoded vertex bytes
  across 1,257 used components. This is an independent source-level SAT vs
  GJK check, not a native Roblox collision measurement.
- 114 actual canonical and reserved-source route checks pass; separate
  22-check overlay fixture verifies obstruction, sweep and unchanged base.
- 39 native-shaped import gate assertions using 3,382 exact-shaped fixture
  MeshParts (including combined and split source nodes), actual 114 source
  checks, missing/mismatched/duplicate/active/wrong-fidelity cases. Fixture
  asset references are tests only, not deployed or verified Roblox IDs.
- Actual Bootstrap integration passes 389 checks, including ordinary no-work,
  nonprivate rejection, and explicit private QA missing-registry diagnostic,
  no active terrain or old world mutation. Existing gameplay first loop,
  crash/reconnect recovery and six-owner guards exercised in that fixture.
- Exact mapped deployment includes 28 terrain modules, all exact server-only; remapping any
  one to ReplicatedStorage is explicitly rejected. Pinned Roblox 1.70.1
  Luau analysis has no new blocking diagnostics. Reproduce focused tests:

```sh
lune run tests/test_v12_terrain_convex_source.luau
lune run tests/test_v12_terrain_placement_candidate.luau
lune run tests/test_v12_terrain_native_preflight.luau
lune run tests/test_submarine_v12_bootstrap_integration.luau
python tests/test_v12_terrain_source_data.py
python tools/check_v12_deployment.py
```

To independently regenerate author-time data from the exact committed GLBs
(NumPy/SciPy required, not a runtime dependency):

```sh
python tools/generate_terrain_admission.py --check
python tools/generate_terrain_reference_cases.py --check
```

## Required Stage-2 integration before any active authored terrain

1. Real native private import, inspect correct source materials/mesh splits,
   transform/axis, texture permission, all expected objects. Run explicit
   Stage-1 verifier. Do not treat its positive status as live admission.
2. For real Roblox imported native convex Hull meshes, compare exact
   native shape contact/query/blockcast to the independent source convex
   SAT corpus, dense near-surface/corner and actual six whole-hull travel
   sweeps. Roblox bounds-box queries are only broadphase, so treating
   convex MeshPart AABB overlap as contact creates invisible walls. Keep
   original native floor, land, reef/gate and other trusted solids.
3. Establish actual safe all-six routes, actor pitch/yaw and continuous
   movement, real fish/ambient swim envelopes and boss arena, event
   current dynamics/escape, sightline/sonar blockage, and chart waypoint
   paths. If a genuine native shape differs materially, quarantine exact
   component or correct source/import; no broad wall or unchecked fallback.
   The current shared prospective view must be installed atomically into
   server actor movement adapter, server creature/movement/lure/sonar
   decisions and LOS/placement checks, shared chart/path rules and world
   environmental consumers, with identical accepted version. Existing
   direct WorldConfig consumers and final native raycasts still use the
   unchanged old map in Stage-1; none are silently substituted.
4. Integrate actual visible native near/far chunk registry; retain verified
   near art for every authoritative collision-contact formation (near shape
   is not equivalently far LOD). Verify full six-player camera positions,
   native streaming/refresh/removal and route/visibility under real light
   and optical depth. Recompute strict actual `WorldArtBounds`/native LOD
   budgets and lifecycle against the same source; `TerrainChunkManifest`
   already records actual counts, not a promise of acceptable GPU draw.
5. Verify engine memory, CPU native shape count and broadphase/queries in
   actual representative six-player mobile and desktop performance. The
   1,850 proposed native proxy shapes and 166 overlapping art chunks have
   not been activated or budget-certified. Retain old fallback entirely on
   any missing required imported object, source id, proof or failing engine
   parity, and do not show new solid-looking terrain without collision
   agreement. Commit/publish only as a separately approved exact successor.

No aquarium work, external assets, purchase, native upload or live publication
is performed by this candidate.
