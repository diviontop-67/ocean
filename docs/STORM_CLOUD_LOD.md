# Storm Cloud LOD Modules (Blender 5.3)

Low-poly LOD versions of the five sculpted storm-cloud hero meshes, built from
the preserved high-res GLBs by `blender/build_storm_clouds_lod.py`. They keep
the source silhouette, asymmetric lobes, pivots, design stud dimensions,
seamless box UVs, smooth normals, watertight closed shells and the embedded
1024x1024 `StormCloud_Albedo.png` material, while cutting triangle counts
from 15-17K to 2.9-5.5K per module (24,500 tris total vs 78,996 for the core
rig, a 69% reduction).

Source assets (`assets/models/Storm*.glb/.fbx`, `blender/build_storm_clouds.py`,
`assets/storm_grey/StormCloud_Albedo.png`, `docs/STORM_CLOUDS_BLENDER.md`) are
untouched.

## Files

| File | Purpose |
| --- | --- |
| `blender/build_storm_clouds_lod.py` | LOD generator: import source GLB -> collapse decimate -> refit bounds/pivot -> UV + material -> GLB/FBX export -> metrics manifest -> optional preview |
| `assets/models/lod/StormTower_LOD.glb` / `.fbx` | LOD tall convective tower |
| `assets/models/lod/StormAnvil_LOD.glb` / `.fbx` | LOD broad anvil canopy |
| `assets/models/lod/StormBillows_LOD.glb` / `.fbx` | LOD lit billow cluster |
| `assets/models/lod/StormBase_LOD.glb` / `.fbx` | LOD dark ragged base shelf |
| `assets/models/lod/StormMammatus_LOD.glb` / `.fbx` | LOD hanging mammatus pouches |
| `assets/models/lod/lod_metrics.json` | Machine-readable metrics manifest written by the generator |
| `assets/models/lod/preview_lod_assembly.png` | Quick Cycles assembly preview of all five LODs in the documented formation |
| `docs/STORM_CLOUD_LOD.md` | This document |

## LOD metrics (verified from exported GLBs)

| Module | Source tris | LOD tris | Verts | Bbox (m, Blender X/Y/Z) | Design size (studs, X/Y/Z) | Pivot | GLB | FBX | Intended usage / tier |
| --- | ---: | ---: | ---: | --- | --- | --- | ---: | ---: | --- |
| `StormTower_LOD` | 15,998 | **5,400** | 2,702 | X -31.43..31.43, Y -20.00..20.00, Z 0.00..31.43 (62.86 x 40.00 x 31.43) | 220 x 140 x 110 | bottom-center | 654 KB | 714 KB | Hero warm-wall core: tall central tower, near/mid tier (3.0x reduction) |
| `StormAnvil_LOD` | 17,000 | **5,500** | 2,752 | X -60.00..60.00, Y -25.71..25.71, Z 0.00..20.00 (120.00 x 51.43 x 20.00) | 420 x 180 x 70 | bottom-center | 656 KB | 717 KB | Hero canopy: widest silhouette, near/mid tier (3.1x reduction) |
| `StormBillows_LOD` | 14,998 | **5,200** | 2,602 | X -28.57..28.57, Y -12.86..12.86, Z 0.00..20.00 (57.14 x 25.71 x 20.00) | 200 x 90 x 70 | bottom-center | 649 KB | 708 KB | Hero lit shoulder: near/mid tier; reuse as both front shoulders (2nd at 0.8x scale) |
| `StormBase_LOD` | 17,000 | **5,500** | 2,742 | X -68.57..68.57, Y -22.86..22.86, Z 0.00..14.29 (137.14 x 45.71 x 14.29) | 480 x 160 x 50 | bottom-center | 656 KB | 718 KB | Hero dark base shelf: near/mid tier, spans full formation width |
| `StormMammatus_LOD` | 14,000 | **2,900** | 1,444 | X -22.86..22.86, Y -11.43..11.43, Z -10.00..0.00 (45.71 x 22.86 x 10.00) | 160 x 80 x 35 | top-center (z=0, pouches hang below) | 600 KB | 641 KB | Mid/far hanging pouches; best duplicate/mobile tier (4.8x reduction) |
| **Total** | **78,996** | **24,500** | 12,242 | | | | **3.14 MB** | **3.42 MB** | |

File sizes are KiB read from the exported files: GLB 614-672 KB on disk (the
embedded 1024 PNG is ~549 KB; exact byte counts are in `lod_metrics.json`),
FBX 641-718 KB with the embedded 1024 PNG. Totals: GLB 3,291,368 bytes
(3.14 MiB), FBX 3,581,884 bytes (3.42 MiB).
Bbox tolerance vs design dimensions is < 0.01 stud (design bounds are restored
exactly after decimation); axes follow the source convention: Blender `+X`
right, `+Y` depth, `+Z` up. glTF/GLB is Y-up `(x, z, -y)`, so Roblox
`Size = (X, Z, Y)` studs after the standard **3.5x** MeshPart scale — e.g.
`StormTower_LOD` Size ≈ `(220, 110, 140)`, `StormMammatus_LOD` ≈ `(160, 35, 80)`.

### Tier guidance

- **Hero warm-wall (5-part core rig)**: `StormBase_LOD` + `StormTower_LOD` +
  `StormAnvil_LOD` + one `StormBillows_LOD` + one `StormMammatus_LOD` =
  **24,500 tris** total (source rig was 78,996). Uses the exact assembly
  pivots/yaws/scales from `docs/STORM_CLOUDS_BLENDER.md`.
- **Full 7-instance formation** (both Billows + both Mammatus) = **33,300
  tris** vs 107,994 for the source modules; comfortably mobile/console-safe
  for a single skybox cloud bank with single-material meshes.
- **Mid/far or repeated background banks**: clone the same LODs (especially
  `StormMammatus_LOD` at 2.9K and `StormBillows_LOD` at 5.2K); no separate
  lower tier is required because all five are already single-material, < 5.6K
  tris, and ~650 KB with the embedded texture. For distant copies, reuse the
  same MeshPart/material asset (or strip the texture via SurfaceAppearance and
  share the uploaded albedo asset ID).
- **Per-module tier**: Tower/Anvil/Billows/Base are the hero warm-wall set;
  Mammatus is the lightest and is suitable for hero, duplicate or far/mobile
  instances alike.

## Mesh construction (LOD pipeline)

For each module, `blender/build_storm_clouds_lod.py`:

1. Imports the preserved high-res source GLB (`assets/models/{Name}.glb`,
   14,998-17,000 tris) and applies object transforms.
2. Clears imported custom split normals so smooth vertex normals are rebuilt
   from the final LOD topology.
3. **Decimates** with a `DECIMATE` COLLAPSE modifier (`use_collapse_triangulate`,
   ratio = target / current tris) to the per-module budget in `LOD_TARGETS`
   (Tower 5,400, Anvil 5,500, Billows 5,200, Base 5,500, Mammatus 2,900).
4. **Refits to exact design bounds** and pivot with the original
   `fit_to_bounds` (X/Y centered, Z min = 0 for the four base-pivot modules;
   Z max = 0 for Mammatus), guaranteeing the documented stud dimensions.
5. Recalculates face normals outward (bmesh `recalc_face_normals`) and sets all
   polygons smooth.
6. Rebuilds the **canonical seamless front-planar UVs** with the original
   `box_uv_project` formula (`u = x / tile`, `v = (z + 0.28 y) / tile` plus the
   deterministic per-module offset; tile sizes unchanged: Tower 36 m,
   Anvil 50 m, Billows 32 m, Base 56 m, Mammatus 26 m). Because the mapping is
   global and continuous, decimation introduces no UV seams.
7. Assigns a fresh `StormCloud_Mat` Principled BSDF with
   `assets/storm_grey/StormCloud_Albedo.png` (sRGB, packed; Roughness 0.9,
   Metallic 0, Specular 0.12, double-sided) and exports:
   - GLB: single primitive with `POSITION`, `NORMAL`, `TEXCOORD_0` and the
     embedded 1024x1024 PNG (self-contained, ~650 KB).
   - FBX: companion export with embedded texture (`embed_textures=True`).
8. Writes/merges `assets/models/lod/lod_metrics.json`.

## Verification (independent GLB parse, system Python + numpy)

Every exported GLB was parsed directly (chunk JSON + binary accessors; trimesh
is not installed on this machine) and checked:

| Check | Result |
| --- | --- |
| GLB exists, valid header/length, non-empty | Pass - all 5 GLBs, 600-656 KB |
| Triangle count within LOD budget | Pass - Tower 5,400; Anvil 5,500; Billows 5,200; Base 5,500; Mammatus 2,900 |
| Bbox matches design dimensions (studs, tolerance 0.2) | Pass - exact X/Y/Z dims after 3.5x conversion, e.g. Tower 220 x 110 x 140 (Y-up) |
| Bbox matches source GLB extents | Pass - source vs LOD differ by < 0.1 stud per axis (matches normalization) |
| Pivot placement | Pass - bottom-center (Z min = 0, X/Z centered) for Tower/Anvil/Billows/Base; top-center (Z max = 0, geometry hangs to -35 studs) for Mammatus |
| Attributes present | Pass - `POSITION`, `NORMAL`, `TEXCOORD_0`; 1 UV layer with non-zero spread (UV ranges ~ -1.2..1.35) |
| Normals | Pass - unit-length vertex normals (max error < 0.02), all faces smooth |
| Material + texture | Pass - single `StormCloud_Mat` primitive with baseColorTexture; embedded PNG 1024x1024, mime `image/png` |
| Watertightness | Pass - 0 non-manifold edges, 0 boundary edges, 0 degenerate tris, 1 connected island, positive signed volume (3,039-41,610 m^3) |
| FBX companion | Pass - valid `Kaydara FBX Binary` files, 640-717 KB, each embeds 1 PNG and references `StormCloud_Mat` / `StormCloud_Albedo` |

Silhouette preservation (vertex-to-surface distance between source and LOD
vertex sets, studs, max cloud dimension):

| Module | LOD->source mean / p95 / max | Source->LOD mean / p95 / max | Max deviation as % of largest dimension |
| --- | --- | --- | --- |
| `StormTower` | 0.84 / 1.59 / 2.47 | 1.77 / 3.74 / 6.32 | 1.1% |
| `StormAnvil` | 1.05 / 2.07 / 3.86 | 2.29 / 5.00 / 9.59 | 0.9% |
| `StormBillows` | 0.62 / 1.24 / 1.99 | 1.31 / 2.83 / 4.44 | 1.0% |
| `StormBase` | 1.13 / 2.36 / 4.16 | 2.45 / 5.50 / 10.30 | 0.9% |
| `StormMammatus` | 0.60 / 1.18 / 2.19 | 1.53 / 3.37 / 8.09 | 1.4% |

(Max deviations are localized at thin anvil wing tips / base tongues / pouch
necks; the bulk silhouette, lobe layout and valleys are retained.)

### Preview

`assets/models/lod/preview_lod_assembly.png` (1280x720, Cycles CPU, 8 samples,
72 s) renders the five LOD GLBs re-imported from disk in the exact documented
assembly transforms and camera (`docs/STORM_CLOUDS_BLENDER.md`). Observed:
the same layered storm formation as the source preview — lit Billows shoulder
upper-left, Anvil wing sweeping right, Tower shoulder through the centre gap,
dark Base shelf spanning the middle and hanging Mammatus pouches below —
without visible faceting or breaks at LOD budgets. Lighting is the original
cold/dim preview rig, so the image reads dark like the source assembly.

## Regenerate

Run from the project root. The `--` separates Blender flags from script flags.

```bash
# Rebuild all five LOD GLB + FBX + manifest (no render, ~30 s)
"C:/Program Files/Blender Foundation/Blender 5.3/blender.exe" --background --factory-startup \
  --python blender/build_storm_clouds_lod.py --

# Rebuild and render the quick LOD assembly preview (~100 s total; Cycles CPU)
"C:/Program Files/Blender Foundation/Blender 5.3/blender.exe" --background --factory-startup \
  --python blender/build_storm_clouds_lod.py -- --preview --preview-samples 8

# Rebuild a subset (merges into lod_metrics.json)
"C:/Program Files/Blender Foundation/Blender 5.3/blender.exe" --background --factory-startup \
  --python blender/build_storm_clouds_lod.py -- --only StormTower,StormMammatus
```

Options: `--preview` (render `assets/models/lod/preview_lod_assembly.png`),
`--preview-samples N` (default 12), `--only A,B` (subset; other manifest rows
are kept). The script reads the source GLBs and `StormCloud_Albedo.png` and
only writes inside `assets/models/lod/`; it is independent of the source
generator (imports it read-only for shared constants/helpers) and never
modifies `assets/models/Storm*` or `blender/build_storm_clouds.py`.

## UV-dense variants (`*_LOD_UV3`, close/large hero placement)

When the LOD MeshParts are scaled 3.5-5x in Studio for close hero placement,
the default UV tiling makes the albedo look stretched. The `--variant uv3`
preset rebuilds the exact same five LOD meshes with **2.8x higher UV density**
(each module's `uv_tile_m` is divided by 2.8: Tower 12.857 m, Anvil 17.857 m,
Billows 11.429 m, Base 20.000 m, Mammatus 9.286 m) and writes them alongside
the originals without overwriting them:

| File | Tris | Verts | UV tile (m) | UV span (u, v) base -> UV3 | UV ratio | GLB | FBX |
| --- | ---: | ---: | ---: | --- | --- | ---: | ---: |
| `StormTower_LOD_UV3.glb/.fbx` | 5,400 | 2,702 | 12.857 | [1.75, 0.96] -> [4.89, 2.70] | 2.80x | 654 KB | 714 KB |
| `StormAnvil_LOD_UV3.glb/.fbx` | 5,500 | 2,752 | 17.857 | [2.40, 0.51] -> [6.72, 1.44] | 2.80x | 656 KB | 718 KB |
| `StormBillows_LOD_UV3.glb/.fbx` | 5,200 | 2,602 | 11.429 | [1.79, 0.65] -> [5.00, 1.83] | 2.80x | 649 KB | 708 KB |
| `StormBase_LOD_UV3.glb/.fbx` | 5,500 | 2,742 | 20.000 | [2.45, 0.32] -> [6.86, 0.91] | 2.80x | 656 KB | 718 KB |
| `StormMammatus_LOD_UV3.glb/.fbx` | 2,900 | 1,444 | 9.286 | [1.76, 0.48] -> [4.92, 1.35] | 2.80x | 600 KB | 641 KB |
| **Total** | **24,500** | 12,242 | | | | **3.14 MiB** | **3.42 MiB** |

Verified against the base `*_LOD.glb` files (independent GLB parse): triangle
counts, vertex counts, positions, indices, normals and bbox are **bit-identical**
(`geom==LOD`, `bbox==LOD`); only the UVs change - every loop satisfies
`uv_uv3 - 2.8 * uv_base = constant` (pure 2.8x rescale about the fixed tile
offset, no re-seam or offset drift); `StormCloud_Mat` and the embedded 1024x1024
PNG are identical; FBX companions embed the PNG. Base `*_LOD.glb/.fbx` and
`lod_metrics.json` were not overwritten (sizes match the base manifest; see
`assets/models/lod/lod_uv3_metrics.json` for the UV3 manifest). Geometry,
bounds, pivots, smooth normals, watertightness and material are unchanged, so
UV3 files are drop-in replacements at the same transforms/scale.

```bash
# Rebuild all five UV-dense variants (no render, ~20 s build)
"C:/Program Files/Blender Foundation/Blender 5.3/blender.exe" --background --factory-startup \
  --python blender/build_storm_clouds_lod.py -- --variant uv3

# Other densities: --variant uv3 --uv-divisor 4 --suffix _LOD_UV4
```

## Studio import notes

Same as `docs/STORM_CLOUDS_BLENDER.md`, with `*_LOD.glb` selected instead:

1. Import/upload the GLBs from `assets/models/lod/` (GLB preferred; albedo is
   embedded, so referencing `assets/storm_grey/StormCloud_Albedo.png` is not
   required). FBX copies are provided for pipelines that want them.
2. Scale each MeshPart by **3.5** uniformly; verify `StormTower_LOD` Size ≈
   `(220, 110, 140)` studs.
3. `Anchored = true`, `CanCollide = false`, `CanQuery = false`,
   `CanTouch = false`, `CastShadow = false` (optional), `DoubleSided = true`,
   `Material = SmoothPlastic` (or `Color = white` with SurfaceAppearance),
   texture carries the blue-grey palette.
4. Place with the same pivots/yaws/scales as the source assembly table; the
   LOD bboxes and pivots are identical to the source modules.

## Open Cloud Model upload

**Not attempted.** Generating and validating the LOD files was the priority,
and the Open Cloud Models upload (or an asset upload via Studio MCP) was
optional and could interfere with the active Studio session. All files are
ready for upload as-is:

- GLB embeds the albedo, so each GLB can be imported directly through Studio's
  3D Importer / Asset Manager or Open Cloud Models API (`POST /v1/models` or
  assets flow), or
- upload `assets/storm_grey/StormCloud_Albedo.png` once and assign its
  `rbxassetid://...` as the BaseColor/SurfaceAppearance texture if the host's
  importer drops embedded glTF images.

No asset IDs have been created for the LODs yet.
