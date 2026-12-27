# Candidate: two distinct warm wooden NPC-shop exteriors

This isolated art-only revision is built from the exact current four previously
approved Research and Services shop GLBs and a copy of the original procedural
Blender sources. It does not change the selected game repository, shared island
assets, position/scale, merchant logic, canonical collision, NPC access,
aquarium, asset IDs, publication, or user's local Studio.

**Design.** Research is a taller cedar coastal chart house: front-facing
triangular gable, actual depth-oriented ridge, wide warm wood roof boards,
timber rakes, physically cut round recessed wooden-framed porthole, genuinely projecting side chart-house bay window surrounds with timber corbels/hood, and slender carved front pilasters.
Services is a distinct lower, broad chestnut harbor workshop: genuine four
hip slopes, shorter widthwise roof ridge, clipped radial/tapered wood roof
panels and a separate projecting wooden verandah roof, actual flush open timber shutters, mounted decorative tool-relief plaque, stout exterior workshop post sleeves, wood joinery pegs/diagonal canopy braces and front timber header. Natural trim and
deliberate clean stylization rather than industrial metal, busy textures,
or tile-grid roof patterns. Both original sign objects and literal RESEARCH /
SERVICES lettering remain exact. No new commercial/quest promises.

## Exactly retained

All original accepted non-roof objects retain exact original local vertices,
object transforms, face topology, material slots, UVs and shading flags:
148 + 130 original Research non-roof objects, 92 + 84 original Services
non-roof objects (near/LOD independently). Original display shelves, specimen
jars, notebooks, chart, instruments, barrels, crates, service tools, notices,
counter, lower wall construction, NPC space, and warm lamps remain untouched.
The only replaced objects are explicitly named roof/pitched awning/roof-specific
overhead framing or roof closure. Services side-wall upper vertices may be
trimmed only above local Z=6.00 to the new actual hip slope, leaving original
window and lower wall intact. Fresh actual GLB reimport checks independently
prove exact occupied interior coordinate/material/UV multisets and retention of every original
triangle below Z=5.35. Added lower ornament triangles are verified only in the actual outer bands
(abs local X >=7.28 or front local Y>=4.90), outside central interior/occupied displays. Never scale or
regenerate the interior to make the exterior fit.

Four original immutable baseline GLB files are stored in baseline/ (SHA-256
matches Hatch's approved original proof). Original source snapshot
source/landmarks.py + source/surface_hub_refit.py is unmodified in this
candidate. source/revise_shop_exteriors.py creates only the new exterior.

| Asset | Triangles | Max individual exported mesh |
|---|---:|---:|
| IslandResearchKiosk | 20,054 | 2,448 |
| IslandResearchKiosk_LOD1 | 10,182 | 1,800 |
| IslandServiceKiosk | 19,064 | 3,152 |
| IslandServiceKiosk_LOD1 | 10,024 | 1,856 |

All four actual binary GLBs have individual mesh/primitive counts strictly
below 20,000 (max 3,152 mesh / 3,152 primitive). The 20,054 Research figure is the whole multi-mesh model; each individual mesh is strictly below the user limit. All image buffers embedded;
verified finite attributes and valid indices. Original inherited
degenerate face counts are unchanged, **no new degenerates**. Retained
original details were not destructively decimated. Each .blend remains
editable, each near/LOD has separate actual geometry; stable root-origin.

### Exact original bounds and access

Original local Blender bounds (X horizontal, Y front +Y, Z up):
Research min[-8.61,-6.01,-0.28]/max[8.61,6.226,8.91].
Services min[-8.525,-6.025,-0.28]/max[8.525,6.48,8.015].
Actual fresh reimport maximum bound deviation from original ≤9.6e-7 studs.
Both variants of both retain original KioskInteract (0,5.8,0), root pivot
(0,0,0), and exact sign names. Existing real player/NPC positions, physical
colliders and merchant interaction authority remain unchanged.

Fresh Blender 4.3.2 import verified **10,770 checks**:
- Exact entire approved occupied central geometry+material+UV multiset,
  5,106 / 2,934 Research and 4,106 / 2,246 Services triangles.
- Every original global triangle below Z=5.35 retained: 10,540 / 4,640 and 8,024 / 3,692 respectively. 7,028 new unique lower exterior-only triangle position checks prove no central-room intrusion.
- 364 actual central NPC/approach clear rays for each of four GLBs, and 72 additional shoulder approach ray comparisons per variant. Every formerly clear ray preserved.
- 441 Research actual complete roof-cover rays for each variant; 546
  Services each including actual wooden canopy.
- All four actual extents/markers exact, inherited baseline degenerate
  counts remain precisely unchanged.

This is offline model evidence, not Roblox Studio lighting, collision,
NPC pathing, or device FPS validation. No new collider or live action.

## Reproduction

From this isolated root:
    blender -b -t 3 --python-exit-code 1 -P source/revise_shop_exteriors.py
    blender -b -t 2 --python-exit-code 1 -P source/verify_exterior_revision.py
    python source/verify_binary.py
    SHOP_SAMPLES=48 blender -b -t 3 --python-exit-code 1 -P source/render_revision.py -- all

Actual individual renders fresh-import the exact final exported GLBs,
including a low front view to reveal retained approved shop contents.
Assembly uses the original canonical placement transforms from
island_shared/source/render_hub.py and read-only original island terrain,
benches, lamps and other decorative context. It does not place or publish
anything in Studio. Exact original camera and two closer pair views from opposite actual promenade angles supplied. Actual roof height proof (reports/actual_roof_profile_proof.json) measures revised Research front center-to-edge height rise of 1.968 studs vs Services horizontal canopy seam variation ≤0.0404 studs, rather than recolor-only appearance.

See reports/shop_exterior_exact_validation.json for fresh import
interior/marker/bounds/clearance/roof proof and
reports/shop_binary_validation.json for actual binary mesh evidence.
Individual reports include the exact original baseline and final hashes.
