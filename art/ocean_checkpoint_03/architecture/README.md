# Original underwater exploration architecture

Seven distinct original stylized landmark families, not duplicate portals,
docks, living reefs or giant fossil. Every file is locally authored in Blender
with original procedural geometry, deliberately broad readable stone/wood/mineral
forms, restrained coherent colors, soft low-amplitude material variation and
small ecology accents. No photos, copied assets, external texture libraries,
public asset IDs, or content publication.

These are **offline art/court arrangement candidates only**. They are not
currently placed in the Roblox game and do not create discoverable quests,
loot, capture species, sonar contacts or gameplay affordances. The larger
structures are designed as readable distant/local scenery with open views, but
are not certified traversable spaces. Do not blindly import a solid visual
mesh as collision or construct an invisible whole-model box. Any live solid
must have separate actual source convex collision agreement and native hull
clearance validation (Rope owns future admission). Keep actual map events,
protected paths, fish, and game authority unchanged.

## Models and actual authored dimensions

| Exact optional key | Color / silhouette | Near triangles | LOD1 triangles | Max individual near mesh | LOD1 reduction |
|---|---|---:|---:|---:|---:|
| Landmark_SunkenTerrace_A | Warm low stepped crescent, broken masonry, turquoise mosaic court | 14,852 | 7,996 | 8,316 | 46.2% |
| Landmark_RootmazeMonolith_A | Tall tapering slate relic, fallen companion, root-clasped base | 6,086 | 2,664 | 4,504 | 56.2% |
| Landmark_SaltglassShrine_A | Pale fluted standing/broken colonnade, open court, coral encrustation | 11,966 | 7,836 | 6,924 | 34.5% |
| Landmark_SunkenSkiff_A | Broad long weathered actual open wooden wreck, bent ribs, broken planks, supported gunwale remnants | 10,924 | 4,600 | 5,648 | 57.9% |
| Landmark_DeepGeode_A | Closed-back broken open-faced mineral cavity, irregular layered basalt rim, luminous cyan/blue crystals | 9,242 | 3,888 | 6,292 | 57.9% |
| Landmark_FallenStela_A | Compact angled broken broad carved tablet, partially buried stone and nonverbal relief | 3,090 | 1,446 | 2,016 | 53.2% |
| Landmark_BrokenPedestal_A | Compact round layered memorial drum, fallen capstone and small plants | 4,472 | 2,032 | 2,544 | 54.6% |

**Actual total** 60,632 near / 30,462 LOD1 triangles across the seven full
optional landmarks, ~49.8% reduction. Every actual mesh and GLB primitive is
strictly below 20,000 triangles (largest 8,316). LODs are re-generated using
coarser radial sampling, ring offsets and detail budgets, not destructive
blanket remeshing that loses the stone/wood UVs or architectural forms.
All near/LOD pivot (0,0,0) matches source; measured GLB bound deviations per
pair ≤0.293 studs. Geometry remains editable in the separate packed .blend.

architecture_binary_report.json independently parses actual GLB POSITION,
NORMAL, TEXCOORD_0, index buffers and image data, validates finite unit normals,
in-range UV and indices, confirms zero degenerate triangles, checks actual
embedded map sizes and material evidence. architecture_reimport_report.json
is an independent **fresh Blender 4.3.2 import** of all fourteen exports:
actual triangle counts match exactly and max bound deviation is 0 in these
source imports. Renderer/Roblox moderation, permissions, native appearance,
collision or device FPS are not measured here.

## Original shared textures and visual intent

- One 4×4 curated material atlas at 1024² (near) and 512² (LOD).
  Authored broad sandstone, limestone, slate, patina, wet wood, sand, moss,
  roots, basalt, small coral/ecology and cyan/blue/violet crystal palette.
  Original low-amplitude macro noise, actual layered striations, subdued grain.
  Near and LOD images have shared atlas layout; reuse native texture content
  rather than upload one duplicated atlas per model.
- Color, normal (OpenGL +Y), roughness/ORM and zero metalness maps. Crystal
  material uses real original saturated emissive texture and
  KHR_materials_emissive_strength=1.65. Actual separate 8-bit grayscale
  ArchitectureAtlas_RobloxEmissiveMask.png and 512 version are provided for
  native SurfaceAppearance verification. Existing world grade only; no
  invented light locations, asset IDs, or new runtime glow system.
- The existing optional crystal controller only recognizes the two previous
  verified habitat crystal templates. This new Geode does **not** silently
  get runtime lights. Primary appearance depends on actual verified native
  emission material import. Native EmissiveMaskContent is an import/plugin
  security property; assign through authorized Studio import/setup, not
  ordinary runtime. Any future optional effect must be reviewed separately.
- Individual actual hero PNG renders come from the packed models through
  real Cycles rendering, with underwater-like contact-shadow lighting; Geode
  uses physically emitted light plus modest actual compositor fog glow.
  These are not in-engine screenshots or AI concept art. Previously rejected
  floating gunwale/too-pale terrace/smooth geode previews are not canonical.

## Exact prospective placement (scale 1, Roblox yaw)

| Key | Proposed position (X,Y,Z) | Yaw | Full conservative near+LOD reserve |
|---|---|---:|---:|
| SunkenTerrace | (-28,-26.96,190) | 19 | 9.35 |
| RootmazeMonolith | (204,-54.96,311) | -165 | 7.5 |
| SaltglassShrine | (245,-47.96,-262) | -54 | 9.5 |
| SunkenSkiff | (216,-47.96,-246) | 90 | 9 |
| DeepGeode | (-184,-124.96,412) | 30 | 9 |
| FallenStela | (-124,-26.96,144) | 123 | 5.5 |
| BrokenPedestal | (45,-26.96,184) | 94 | 5.5 |

The nearer Shelf terrace improves actual central exploration vista, not an
invented isolated distant location. Helm's terrain plan and the actual exact
canonical radial WorldConfig at 334ec9bc2c0b815fe2ed2ac3c9e9ac89ce85fc56
are referenced. architecture_placement_candidates.json contains exact
actual near/LOD SHA256s, whole oriented world visual AABBs, and per-component
world visual AABBs derived from real geometry. AABBs are visual evidence only,
not a proposed collection of invisible colliders. architecture_placement_source_validation.json
contains independent 2,775 actual assertions: whole radial/zone water disks,
actual level floor and 128 rim samples, 107 original protected points, six
optional jellyfish swept envelopes, six major corridors, 229 existing
proposed terrain reserves, mutual spacing, actual source bounds. Two salt
landmark reserves horizontally overlap the SaltNeedle01 protected point;
measured upper visual extents are vertically separated in the approved
preview-only layer check. This is **not** an authoritative dynamic spawn or
native collision certification. None overlap the nine existing environmental
event footprints. Scope remains art-only; no candidate is auto-installed.

## Reproduction and verification

From this art directory:

    python source/build_architecture_atlas.py
    blender -b -t 3 --python-exit-code 1 -P source/build_architecture.py -- all --export-only
    python source/verify_architecture.py
    blender -b -t 2 --python-exit-code 1 -P source/reimport_architecture.py
    python source/build_placement_manifest.py
    ARCH_RENDER_SAMPLES=48 blender -b -t 3 --python-exit-code 1 -P source/build_architecture.py -- Landmark_SunkenTerrace_A --render-only

Repeat actual hero rendering for each model key. The placement test requires
the exact canonical source checkout and Helm's terrain plan in the common
workspace; from workspace root:

    ./ocean_tools/lune run ocean_art_work/undersea_architecture/source/validate_placement_candidates.luau

See CANONICAL_FILES.txt and SHA256SUMS.txt for exact final artifacts.
No old .blend1, transient logs, rejected images or draft source exports are
canonical. No Studio/laptop changes, public uploads, git commits or pushes.
