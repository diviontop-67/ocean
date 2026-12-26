# Neutral seabed only: existing material derivatives

The user asked to retain current water/caustics and visible bubbles, but
avoid inconsistent green seabed patches. These eight **existing** original
V1.2 floor meshes are carried forward as material-only derivatives, not
newly modeled, re-exported or remeshed assets.

- Hero and LOD1 for `HabitatFloor_SunlitShelf`, `HabitatFloor_Rootmaze`,
  `HabitatFloor_DeepGrotto`, and `HabitatFloor_SaltglassReach`.
- Exact existing geometry, positions, indices, UVs, normals, transforms,
  nodes, materials' names/slots and all other GLB JSON preserved.
- Approved neutral sand / gray-blue bed palettes only; vegetation, reefs,
  coral, collision proxies, water and caustic textures are not recolored.
- Original procedural art source provenance and dedicated palette refit
  script remain; no Blender invocation was made for this transfer.

The candidate's `assets/models/overhaul_world/seabed_native_import_registry.json`
records exact original and derivative hashes, identical BIN chunk and
non-color JSON hashes, original geometric metadata, current raw bytes,
actual PBR factor and sRGB before/after, and each exact
`TempestTide.V12.Templates.World.<key>` import name. The separate
`seabed_material_refit_manifest.json` is the exact authoring-stage proof
(the historical `models/` output paths are mapped to the present paths
by the native registry). Runtime generated art-bounds metadata updates
only those eight raw file byte counts; bounds, triangles, mesh counts
and LOD fit remain unchanged.

All eight actual source files total 424,728 bytes. 195 independent raw GLB
checks (SHA, identical BIN/non-color JSON, color values, mesh/triangle
counts and bounds) and 184 native-shaped fallback bed-only palette
checks pass. The 19 original water/reaction texture hashes and six
previously selected water-effect raw GLBs remain exact. No published ID,
native engine color render, asset import or permission claim is made.
