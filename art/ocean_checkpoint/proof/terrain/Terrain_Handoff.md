# Tempest Tide — radial ocean geology (art candidate, canonical v1.2)

Reviewed source: 334ec9bc2c0b815fe2ed2ac3c9e9ac89ce85fc56.
Blender axes (X,-Z,Y) map Roblox (X,Y,Z) at one unit = one stud; GLB exported native Y-up. Original procedural geometry and authored PBR stone/sand maps. No imported third-party art, map/data changes, Studio upload or live deployment.

## Coverage and verified budgets

All actual freshwater navigation and three radial habitats (Sunlit Shelf, Rootmaze, Deep Grotto), the northern apron, actual Saltglass cove and exact gate wall spans. Existing occupied island-column underwater art is constrained inside the canonical land predicate. Near and LOD floor geometry exactly preserves real radial knots and each northern/salt planar cell; only visible low relief is added within existing 0.25-stud collision margin. Four grouped world import bundles preserve individual mesh pivots instead of recentering the scene.

| Asset | Visual meshes | Triangles | Largest individual mesh |
|---|---:|---:|---:|
| Complete near | 672 | 1,055,642 | 4,896 |
| Complete LOD1 | 447 | 378,006 | 4,896 |
| Existing canonical boulder, near & LOD1 | 1 each | 960 each | 960 |
| Separate unenabled interior collider proposals | 1,850 | 240,354 | 230 |

Strict <20,000 triangles per individual mesh and per primitive verified from real GLB binary buffers. All 39 embedded material images have no external URIs. 312/313 authored rock groups accepted actual targeted Blender Decimate; the 960-triangle canonical boulder retained exact near mesh rather than accept a worse shape. Near-only low sediment groups omit at distance. Overall terrain visual triangles down about 64%; canonical bed/land/gate geometry unchanged. No blind remesh/decimation on authoritative floor. LOD acceptance tested closed components, materials, UVs, sampled bidirectional surface distances and exact original authored height/footprint envelopes.

Material-only revision for Emma's actual Abyss terrace references: pale sandy broad top faces, original darker steep sides, subtle authored stone fracture color, flat bed normals (no smooth tile-edge shading seams). All 2,524 source mesh geometry, topology and pivot hashes per master matched pre/post material revision exactly, including collision proposal geometry and separately delivered boulder.

## Deliverables

- exports/Full_OceanTerrain.blend and Full_OceanTerrain_LOD1.blend: editable source masters, including distinct collections for visual beds, each habitat, exterior cliffs, existing gate wall art, existing boulder, near-only floor accents, separate hidden proposed collision components and render-only cameras/lights.
- exports/Full_OceanTerrain.glb and Full_OceanTerrain_LOD1.glb: actual visual-only world scene GLBs, excluding all proposed collider objects, render-only environment and standalone boulder model.
- exports/regional_import/Near/ and LOD1/: import-friendly actual disjoint partitions in four logical regions. Every node keeps exact world transform; manifests list each exact node/mesh/triangle count and SHA. Use spatial streaming/LOD; do not create one giant render mesh or import all near details into every client's active render distance.
- exports/Habitat_FreshBoulder_A.glb and _LOD1.glb: existing template key replacement source, origin on ground, never substitute as an entire terrain wall.
- exports/ProposedTerrainCollisionOnly.glb: separate visual-derived convex candidate components. DO NOT enable without gameplay integration. Components are currently unregistered candidates, not canonical runtime collision.
- exports/Habitat_FreshBoulder_A_ProposedCollision.glb: separate optional stratified collision candidate. Existing native simple box stays as is; no changed live collision behavior. Runtime must validate actual shape.
- exports/Integrated_OceanArtPreview.blend: independent Blender preview assembly of real team-produced approved source GLBs and canonical placements; source manifest lists exact asset SHA, position/yaw/scale and any proposed art-only accent separately. All screenshots are real Blender renders, not Studio or generated image concepts.

## Proof and integration boundaries

- source/terrain_plan.json: explicit 229 proposed interior rock formations, 83 exterior-only silhouettes, 107 actual protected site/launch/arena points and six protected major art corridors. Verified 74,826 source assertions against actual canonical WorldConfig; max center floor discrepancy 0.000015 stud. All exterior candidate footprint samples outside playable region. No invented habitat IDs/creature spawn locations. All interior formations leave at least 3.15 studs additional level Kraken margin at shallow -10 cruise.
- exports/Terrain_BinaryVerification_AllLODs.json: exact raw near/LOD positions, UVs, embedded images, per-mesh/primitive counts and collision candidate envelopes. Near 189,660 bed top triangle samples within +0.018..+0.201 stud of actual datum (below floor collision margin), LOD +0.018..+0.109. Coast skirt 2,240 actual vertices checked inside exact occupied land source.
- exports/Terrain_RegionalVerification.json: both regional import families exact disjoint partitions of the full verified near/LOD world meshes, identical world bounds and pivots.
- exports/Terrain_LOD_Validation.json, MaterialStyleGeometryProof.json, LowSurfaceDetailManifest.json, Terrain_CollisionCandidateVerification.json, Boulder_CollisionCandidate.json: actual decimation acceptance, color-only geometry proof, low-detail floor placement, positive-volume convex proposal evidence. Native Roblox importer/runtime has not been exercised by this art workstream.

Existing canonical authority is unchanged. The visible bed can replace old native bed appearance only after verified model import and explicit owner integration. Keep authoritative native floor/land/gate collision and ray-query behavior; never delete it. Do not present interior rock proposals as active navigable geometry: each must enter authoritative route/nav obstacle and actual physical/creature clearance systems, with source tests and genuine native gameplay before enabling any new collider. Existing canonical spawn sites, deep boss arena and gate aperture remain unchanged. Exterior-only geometry has no additional in-water collision. Near sediment is visual-only within native floor tolerance. All flora terrace proposals are visual art, not a collectible species or paid reward. Freeze exact source/placement/asset versions before real integration.

## Rebuild order

Run from shared scratch root with Blender 4.3 and reviewed source checkout available:

1. ocean_tools/lune run ocean_art_work/terrain/source/export_contract.luau
2. python ocean_art_work/terrain/source/plan_terrain.py; then ocean_tools/lune run ocean_art_work/terrain/source/validate_plan.luau.
3. blender -b -t 2 --python ocean_art_work/terrain/source/build_terrain.py -- --full --no-render
4. Load near master; --python source/add_floor_detail.py (once).
5. Load near master; --python source/build_lod.py to accept actually measured targeted visual decimation.
6. Load respective near/LOD master and apply --python source/style_terrain_materials.py, with -- --lod for LOD.
7. Export regional bundles via export_regional.py, then verify_exports.py --lod, verify_regional.py and actual source land test.
8. Assemble actual selected team source art with assemble_preview.py; only final owner-approved current template bytes. Add carrier only when its current selected source is approved and frame is valid in actual water type. Preview only, not a runtime scene.

Original early exploratory render drafts are not final reviews; use actual final close-view and full-geometry images after current team assets/material versions are matched.
