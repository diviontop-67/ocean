# Storm Cloud Modules (Blender 5.3 procedural assets)

Procedural, volumetric storm-cloud meshes for the storm-weather rebuild. The set
is built from one headless Blender script and exported as textured GLB + FBX
modules, with a seamless 1024x1024 storm albedo texture embedded in every GLB.

Visual target: a mature cumulonimbus seen edge-on from below. A tall, lumpy
convective tower rises out of a wide ragged dark base; a broad flattened anvil
with fibrous/feathered wings spreads horizontally above it; dense top-lit
cauliflower billows overlap the upper front shoulders; teardrop mammatus pouches
hang under the dark base. Palette is cold water-vapour blue-grey: shadow
`#1C2B40`, mid body `#35485F`..`#52677D`, silver-blue highlights `#91A9BE`..
`#C2D2DF`, and pale caps up to `#DCEAF3`.

## Files

| File | Purpose |
| --- | --- |
| `blender/build_storm_clouds.py` | Single source script: texture, geometry, UVs, GLB/FBX export, previews |
| `assets/storm_grey/StormCloud_Albedo.png` | 1024x1024 opaque seamless storm albedo (RGB PNG) |
| `assets/models/StormTower.glb` / `.fbx` | Tall main convective tower |
| `assets/models/StormAnvil.glb` / `.fbx` | Broad flattened spreading canopy |
| `assets/models/StormBillows.glb` / `.fbx` | Overlapping top-lit billow cluster |
| `assets/models/StormBase.glb` / `.fbx` | Wide low dark ragged cloud shelf |
| `assets/models/StormMammatus.glb` / `.fbx` | Hanging pouch cluster |
| `assets/models/preview_storm_assembly.png` | Assembled formation preview (Cycles, 1280x720) |
| `assets/models/preview_Storm*.png` | Per-module 3/4 preview renders (Cycles, 800x450) |
| `docs/STORM_CLOUDS_BLENDER.md` | This document |

Preview-only object: the thin dark ocean plane in `preview_storm_assembly.png`
is added by the render stage for horizon context and is **not** part of any
exported mesh.

### Pending asset IDs

`_asset_ids.json` was empty when these assets were built, so the albedo upload
key is pending:

- `StormCloud_Albedo`: `PENDING_ASSET_ID_STORM_CLOUD_ALBEDO` (the PNG is embedded
  in each GLB; if Studio's importer does not keep embedded glTF images on this
  host, upload `assets/storm_grey/StormCloud_Albedo.png` and write its
  `rbxassetid://...` into `_asset_ids.json` / the mesh BaseColor map).

## Regenerate

Run from the project root. The `--` separates Blender flags from script flags.

```bash
# Full rebuild: texture check, 5 meshes, GLB+FBX, 6 Cycles preview renders
"C:/Program Files/Blender Foundation/Blender 5.3/blender.exe" --background --factory-startup \
  --python blender/build_storm_clouds.py --

# Geometry + exports only (no renders), fast iteration
"C:/Program Files/Blender Foundation/Blender 5.3/blender.exe" --background --factory-startup \
  --python blender/build_storm_clouds.py -- --skip-render

# Assembly preview only (skips the five per-module renders)
"C:/Program Files/Blender Foundation/Blender 5.3/blender.exe" --background --factory-startup \
  --python blender/build_storm_clouds.py -- --skip-mesh-renders

# Texture only (works in system Python 3.12 + numpy; no bpy needed)
python blender/build_storm_clouds.py --only-texture --force-texture
```

Options: `--samples N` (per-mesh Cycles samples, default 8), `--assembly-samples N`
(default 12), `--force-texture`, `--skip-render`, `--skip-mesh-renders`.
The preview renderer uses **Cycles CPU** because Eevee hung in a background
Windows session on this machine.

## Units, axes, pivots

- Design sizes are in **Roblox studs**. The script converts with
  `1 stud = 1/3.5 m`, so each GLB/FBX is exported at `studs / 3.5` metres.
- **Studio: scale every imported MeshPart by 3.5x** (or set MeshPart Size to the
  design stud dimensions below; verify one mesh after import).
- Blender authoring axes: `+X` = screen right, `+Y` = depth away from camera,
  `+Z` = up. Authoring front is `-Y`.
- glTF/GLB is Y-up: `(x, y, z)_blender -> (x, z, -y)_gltf`. In Roblox that is
  `+X` right, `+Y` up, `+Z` toward camera (glTF/Blender +Y maps to Roblox -Z).
  Put the camera at the origin looking toward **-Z** and the modules face it
  with their sculpted front side.
- Pivot/origin:
  - `StormTower`, `StormAnvil`, `StormBillows`, `StormBase`: **bottom-center**
    (X/Y bounds centered, Z min = 0).
  - `StormMammatus`: **top-center** (attachment sheet plane Z = 0, pouches hang
    down to Z = -height). In Roblox, set its position Y to the underside of the
    base and its body hangs below that Y.

## Module metrics (final exported bounds)

All numbers below were read from the final exported meshes and GLBs.

| Module | Role | Tris | Verts | Blender/GLB bbox (m) | Exported size (m) | Design size (studs) | Pivot | UV tile (m) |
| --- | --- | ---: | ---: | --- | --- | --- | --- | ---: |
| `StormTower` | Tall asymmetric convective tower, 3 upper turrets, wrapped shelves | 15,998 | 8,001 | X -31.42..31.42, Y -19.99..20.01, Z -0.02..31.44 | 62.85 x 40.00 x 31.45 | 220 x 140 x 110 | bottom-center | 36 |
| `StormAnvil` | Broad flattened canopy, crown bumps + feathered wing tips | 17,000 | 8,502 | X -60.00..60.00, Y -25.71..25.71, Z 0.00..20.02 | 120.00 x 51.42 x 20.02 | 420 x 180 x 70 | bottom-center | 50 |
| `StormBillows` | Dense overlapping top-lit cauliflower billows | 14,998 | 7,501 | X -28.57..28.57, Y -12.84..12.85, Z -0.01..20.00 | 57.14 x 25.69 x 20.01 | 200 x 90 x 70 | bottom-center | 32 |
| `StormBase` | Wide low ragged dark shelf with front/back tongues and hanging scud | 17,000 | 8,492 | X -68.57..68.57, Y -22.86..22.83, Z 0.00..14.30 | 137.14 x 45.69 x 14.30 | 480 x 160 x 50 | bottom-center | 56 |
| `StormMammatus` | Hanging teardrop pouch cluster (top-attached) | 14,000 | 6,994 | X -22.85..22.86, Y -11.44..11.43, Z -10.02..0.00 | 45.71 x 22.87 x 10.02 | 160 x 80 x 35 | top-center (z=0) | 26 |
| **Total** | | **78,996** | | | | | | |

All meshes are under Roblox's 20,000 triangle limit (max 17,000). Bounds are
normalized to the design dimensions; small 0.1-stud differences are float/decimate
rounding.

Final file sizes: GLB `StormTower` 881 KB, `StormAnvil` 903 KB,
`StormBillows` 860 KB, `StormBase` 903 KB, `StormMammatus` 838 KB; each GLB
contains one primitive (`POSITION`, `NORMAL`, `TEXCOORD_0`), one
`StormCloud_Mat` material and the embedded 549 KB PNG. Companion FBX files are
972-1059 KB. Albedo PNG is ~0.54 MB on disk.

Order in the table: width X, depth Y, height Z (Blender/glTF local axes).
Roblox local Size after 3.5x scale: `Size = (X, Z, Y)` in Roblox `(X, Y-up, Z)`
order, e.g. `StormTower` Size ~ `(220, 110, 140)` studs, `StormBase` ~
`(480, 50, 160)` studs.

## Mesh construction pipeline

For each module:

1. **Blockout as ellipsoid lobes**: 32-56 ico-sphere ellipsoids placed in studs
   with varied radii, positions and tilts. No primitive is left as a separate
   ball; every cluster is asymmetric and overlapping.
2. **Voxel remesh** (`REMESH` modifier, voxel mode) unions the ellipsoids into
   one watertight shell with soft fillets:
   - Tower 0.62 m, Anvil 0.62 m, Billows 0.48 m, Base 0.80 m, Mammatus 0.30 m.
   - Only the largest connected island is kept (Tower drops one tiny stray).
3. **Pre-smooth** (`SMOOTH` modifier) blends the unions: 6 / 8 / 6 / 8 / 3
   iterations for Tower / Anvil / Billows / Base / Mammatus.
4. **Multi-scale displacement** along vertex normals using animated-free 3D
   value-noise fBm (noise hash implemented in numpy; no external textures):
   - Tower: 4 octaves at 0.070 m^-1 (1.55 m), 0.205 (0.85 m), 0.36 (0.50 m),
     0.70 (0.16 m).
   - Anvil: anisotropic frequencies stretched in X `(0.032, 0.11, 0.135)` and
     finer; plus edge mask (`|x|`/`|y|` near tips) that feathers tips outward
     in X, Y and Z with noise for fibrous wing edges.
   - Billows: 1.20 m low + 0.65 m mid + 0.35 m + 0.16 m fine, preserving
     already-sculpted overlapping domes.
   - Base: anisotropic X-stretched noise; lower-third mask drops a ragged
     hanging underside up to ~1.0 m and drifts the far side tongues outward.
   - Mammatus: low-amplitude noise (0.35 / 0.16 / 0.04 m) so teardrop bulbs and
     necks remain readable.
5. **Post-relax** smooth (2 iterations except Mammatus 1) removes displacement
   cusps before decimation.
6. **Fit to bounds**: non-uniform normalization to the exact design size and
   pivot placement.
7. **Decimate** (`DECIMATE` COLLAPSE, triangulate) to the target triangle count.
8. **Normals + shading**: `recalc_face_normals` via bmesh, all polygons smooth,
   positive signed volume verified for every mesh.
9. **UVs**: continuous seamless front-planar projection with depth shear:
   `u = x / tile`, `v = (z + 0.28 * y) / tile`, with a deterministic
   per-module offset and tile sizes Tower 36 m, Anvil 50 m, Billows 32 m,
   Base 56 m, Mammatus 26 m. Because the formation is viewed from the front
   (-Y) and below, `x/z` mapping is undistorted on all camera-facing faces,
   and the `0.28*y` shear stops top and underside surfaces from collapsing to a
   constant-v strip. Every corner uses the same global formula, so there are
   no UV seams, chart islands or triangle-aligned texture jumps anywhere; the
   seamless albedo tiles cleanly beyond 0..1.
10. **Material**: one `StormCloud_Mat` Principled BSDF (Base Color = embedded
    `StormCloud_Albedo.png`, Roughness 0.9, Metallic 0, Specular IOR Level 0.12,
    double-sided). GLB export: `export_format='GLB'`, `export_apply=True`,
    `export_image_format='AUTO'`, Y-up, normals/UVs/materials, no animations.
11. **FBX**: optional companion export with embedded textures, generated right
    after each GLB (prefer GLB for Roblox).

### Why it reads as a cloud rather than spheres

- Each module starts from layered, overlapping lobes at multiple scales: broad
  shelf bodies, mid lobes, and small crown/side knobs that break the outline.
- Voxel remesh + smooth gives continuous fused volumes with valleys between
  lobes, not separate balls.
- Displacement adds irregular billows, sheared anvil flow, ragged base skirts
  and hanging base lumps; bounds are then fitted.
- Decimation keeps silhouette and valley forms while landing under 18k tris.
- One continuous cold palette texture adds lighter silver-blue exposed areas
  and navy recesses on top of direct lighting.

## Albedo texture

`assets/storm_grey/StormCloud_Albedo.png`:

- 1024x1024, opaque 8-bit RGB PNG (~0.54 MB on disk), seamless (tileable).
- Generated in-script with pure numpy + stdlib PNG writer (runs in system
  Python too): 4-octave value-noise fBm stack (2, 4, 9, 26, 64 cell octaves),
  normalized tonal field passed through `tanh` (no flat clipping, no hard cell
  walls or contour lines), gentle baked relief lighting computed from the same
  smooth height field (cold key from upper-left), smoothstep pale caps on the
  brightest crests, and colour-ramp palette:
  - `#1C2B40` shadow (no near-black crevices) -> `#2E4057` -> `#3E5268` body ->
    `#546A80` body high (`#35485F`..`#52677D` family) -> `#91A9BE` silver-blue
    -> `#C2D2DF` highlight; `#DCEAF3` pale caps blended in only at the highest
    crests.
  - Actual generated stats: mean RGB ~ (70, 89, 111), min (27, 42, 63), max
    (197, 213, 226).
- Embedded in every GLB (1024x1024 PNG, ~549 KB module buffer view), so the
  GLB is self-contained. FBX files also use `embed_textures=True`.
- Roughness 0.9 / low specular keeps it matte water-vapour cloud rather than
  plastic or wet rock.

## Studio import and placement

### Import

1. Import `StormTower.glb`, `StormAnvil.glb`, `StormBillows.glb`,
   `StormBase.glb`, `StormMammatus.glb` through Studio's 3D Importer or upload
   as MeshParts. GLB is preferred over FBX.
2. Verify the first import's orientation and scale:
   - Local axes after glTF import: Y up, X width, Z depth; sculpted front is
     toward +Z (camera side when camera looks -Z).
   - Scale each MeshPart by **3.5** (uniform) to convert exported metres to
     design studs. Check `StormTower` lands near Size `(220, 110, 140)` studs.
   - If scale/orientation differs on this Studio version, correct once and
     apply the same transform convention to all five.
3. Set each cloud MeshPart: `Anchored = true`, `CanCollide = false`,
   `CanQuery = false`, `CanTouch = false`, `CastShadow = false` (or true only
   if the scene wants cloud shadows on the sea), `DoubleSided = true`,
   `Material = SmoothPlastic`, `Color = white` (texture carries colour).
4. Confirm the embedded albedo appears. If not, upload
   `StormCloud_Albedo.png` and assign its asset ID as BaseColor texture /
   SurfaceAppearance.
5. Keep lighting cool and directional: sun/Key Light from upper-left-front
   (camera side) so top lobes catch silver-blue; blue-grey ambient fills the
   navy underside. Texture already contains baked relief light, so avoid
   blowing out the albedo with excessive brightness.

### Assembly placement (Roblox studs, camera at origin looking -Z)

These are the exact transforms used in `preview_storm_assembly.png`. Position
is the MeshPart pivot position **after** 3.5x scaling; yaw is rotation about
Roblox +Y.

| Instance | Pivot position (X, Y, Z) | Yaw | Scale | Notes |
| --- | --- | ---: | ---: | --- |
| `StormBase` | `(0, 130, -320)` | 0° | 1.00 | Lowest dark ragged band across lower-middle; spans X +/-240, Y 130..180, Z -400..-240 |
| `StormTower` | `(-20, 132, -318)` | 0° | 1.00 | Root buried in base, rises to Y ~242; slightly left of center |
| `StormAnvil` | `(5, 222, -325)` | 0° | 1.00 | Sits over tower top (overlap ~20 studs), spans Y 222..292, X -205..215 |
| `StormBillows` #1 | `(-95, 232, -268)` | 8° | 1.00 | Front-left lit shoulder; sits in front of tower/anvil, Y 232..302 |
| `StormBillows` #2 | `(98, 222, -284)` | 188° | 0.80 | Optional front-right lit shoulder, rotated to avoid repetition |
| `StormMammatus` #1 | `(-142, 131, -252)` | 12° | 1.00 | Top at Y 131 under base front; pouches hang to Y ~96 |
| `StormMammatus` #2 | `(126, 128, -263)` | 196° | 0.92 | Second pouch cluster under right side |

- Cloud base band sits at **Y = 130-180 studs** at the front edge, upper
  billows reach **Y ~302 studs** (anvil to ~292), spanning Z -400..-220 and
  X -240..240 studs.
- Preview camera for the reference composition: Blender camera at
  `(0, 0, 1.8 m)` (eye height 6.3 studs), pitched up **25.7°**, 21 mm lens on
  36 mm sensor at 16:9 => horizontal FOV ~81.2°, vertical FOV ~51.5°; the
  horizon sits right at the bottom edge with a thin ocean sliver.
- In Studio using a standard 70° vertical FOV camera, start at the same
  placement and pitch the camera up ~18-28° (or raise cloud anchors / scale the
  whole formation about the origin) until the dark base sits across
  lower-middle and the anvil/billows fill the upper sky. Single instances can
  be nudged in Z/Y independently; modules overlap intentionally.
- Minimum suggested rig: Base + Tower + Anvil + one Billows + one Mammatus (5
  MeshParts, ~78,996 tris total if all modules once; duplicated Billows/
  Mammatus add 14,998 and 14,000 tris respectively). With all 7 instances in
  the preview: 107,994 tris; suitable for desktop/high-end, and the 5-part rig
  is ~79k for mobile-friendly use. Meshes are single-material; disable
  unnecessary collision/queries; at most two duplicate clusters are recommended.

## Preview renders

All previews use Cycles CPU, AgX view transform, and diffuse/wrap lighting:
soft cold key sun (energy 2.35, 34 deg angular size) from upper-left-front,
broad cool fill (1.40, 52 deg) from lower-right-front to wrap onto undersides,
soft frontal wrap sun (0.80, 60 deg), and a blue-grey gradient world (strength
0.95, exposure 0.60). Sun colours are near-neutral cool white so the cloud
body stays blue-grey rather than saturating cyan. No HDRI or external assets
are used.

- `preview_StormTower.png` - 3/4 front-left slightly above center.
- `preview_StormAnvil.png` - 3/4 front-left slightly below canopy to show
  underside and feathering.
- `preview_StormBillows.png` - 3/4 front-left above to show top-lit domes.
- `preview_StormBase.png` - 3/4 front-left slightly below shelf for ragged
  underside.
- `preview_StormMammatus.png` - 3/4 front-left below the pouch cluster.
- `preview_storm_assembly.png` - full composition described above.

### Preview observations (final renders inspected)

- `preview_StormTower.png`: tall asymmetric lumpy tower with three readable
  upper turrets and fused root shelves; soft blue-grey body, silver/pale caps
  where the key catches upper lobes. The 38 mm camera is a tight 3/4 study, so
  the far left/right lobes touch the frame edges.
- `preview_StormAnvil.png`: broad anvil silhouette with central crown bumps,
  long tapered wings and feathered tips, plus a ragged underside; reads as a
  cloud canopy, not a disc. Tonal variation is soft with no hard veins.
- `preview_StormBillows.png`: dense overlapping cauliflower domes with one
  broad lit crest; wrap fill keeps shadowed undersides blue-grey rather than
  black. Close-up framing crops the outermost lobes.
- `preview_StormBase.png`: wide low ragged shelf with hanging scud lobes and
  tongues; the front 3/4 silhouette is slightly lenticular but the top/underside
  lumps break the outline. Reads soft, not wet rock.
- `preview_StormMammatus.png`: readable hanging teardrop pouches of varied
  lengths and widths under a shelf, with rounded bulbs and tucked necks. Camera
  sits under the cluster so the top/sides are cropped.
- `preview_storm_assembly.png`: layered storm formation - upper lit Billows on
  the front-left shoulder, the Anvil wing sweeping right, Tower shoulder
  peeking through the central gap, dark Base shelf across the middle, and
  Mammatus clusters hanging under the base ends. The whole mass reads as soft
  blue-grey storm cloud with pale highlights. In this camera the formation
  occupies the upper/middle frame and the lowest ~35% is open sky gradient
  (the pitch places the horizon just below the frame); the underside-facing
  camera also makes the assembly darker than the per-mesh 3/4 studies. In
  Studio, add blue-grey ambient/fill and a sun from upper-left-front, and
  consider pitching up or moving the formation closer if a fuller-frame canopy
  is wanted.

### Iteration history (what changed after inspection)

1. First build: geometry and silhouettes were good, but per-face box UVs made
   triangle-aligned texture patches and the high-contrast albedo read as dark
   rock/obsidian with hard pale veins in Cycles previews.
2. Softened albedo: removed Worley cell walls/thresholded highlights; final map
   is smooth multi-octave fBm with `#1C2B40` minimum shadow, mid blue-grey
   body, silver-blue highlights and rare `#DCEAF3` caps.
3. UVs: tried Smart UV Project, but chart islands still produced visible
   brightness jumps with a cloud-noise texture; replaced with one continuous
   seamless front-planar (x/z + 0.28*y shear) projection per module - zero UV
   seams and smooth cloud shading in the final renders.
4. Mammatus geometry: rebuilt pouches so bulb bottom and shoulder top match the
   35-stud design height (prefit 10.3 m vs target 10 m) instead of being
   over-compressed.
5. Preview lighting: switched to diffuse/wrap setup (three very soft suns plus
   blue-grey world) and raised exposure so the body reads mid blue-grey rather
   than near-black.

## Validation performed / not performed

Performed by this worker:

- Headless Blender 5.3 (`--background --factory-startup`) build of all five
  modules, GLB and FBX exports.
- Independent GLB JSON parse: each file contains one primitive with
  `POSITION`, `NORMAL`, `TEXCOORD_0`; one material `StormCloud_Mat`; an embedded
  `image/png` named `StormCloud_Albedo`; correct triangle counts; Y-up bounds.
- Texture file inspected as an image (1024x1024, opaque, seamless fBm cloud
  palette). PNG stats verified in the generator output.
- Preview renders inspected with the image reader; geometry/preview iterations
  documented below.

Not performed by this worker (left to parent/Studio):

- Roblox Studio upload, 3D Importer scale/assets, lighting and mobile
  performance testing.
- Dynamic weather tinting/lightning flash integration (use SurfaceAppearance/
  BaseColor or Color tint on the MeshPart as needed).

## Limitations / notes

- The albedo is a single shared tileable noise texture, not unique UV bakes per
  module; variation comes from geometry, per-module UV tile/offsets, lighting
  and per-instance yaw/scale.
- UVs are a single seamless front-planar (x/z with 0.28*y shear) projection
  per module, chosen for the front-below camera used by the cloud deck. This
  guarantees zero UV seams/patches, at the cost of stretching on surfaces
  nearly parallel to the view plane (top faces and undersides stretch along
  depth Y); on clouds this reads as soft layered flow/streaking rather than an
  obvious defect. No lightmap UV2 (not needed for Roblox MeshParts).
- FBX is a convenience export; Roblox's glTF/GLB import is the primary path and
  is the one validated for embedded texture and node structure here.
- No LOD meshes, collision hulls or skeleton are provided (clouds should be
  non-colliding, anchored decor).
- Preview images are 8-12 sample Cycles CPU renders; they are for form/colour
  review, not final in-game screenshots.
- `StormCloud_Albedo` asset ID is pending until the parent uploads the PNG.
