# Optional local ocean life and imported crystal glow

**Scope:** This source-only candidate is based on selected HUD B commit
`598ff9ebfed9cac480086bcf21548f49ec2c9c83`. It changes no server session,
creature catalog, species, loot, sonar, capture, map, physical world, HUD,
aquarium, audio, or global water/lighting settings. It performs no upload and
contains no new asset IDs. The fully authored original ocean art package is
separate; none of its GLBs, packed Blender projects, original textures, hero
renders, manifests, or SHA-256 files have been modified or replaced here.

## The two opt-in imports

Use approved local Studio import and inspect the actual imported content before
setting either verification attribute. These are **verification gates**, not
substitutes for native model/skin/texture inspection. Do not grant the marker to
a missing or placeholder mesh. No runtime fabricates a model, material, animation
ID, or asset permission.

| Existing authored art | Native destination / evidence |
|---|---|
| `optional_jellyfish/Ambient_Jellyfish_A_LOD1.glb` | `ReplicatedStorage.TempestTide.V12.Templates.World.Ambient_Jellyfish_A_LOD1`; Model or MeshPart root with verified actual skinned art and `TT_AmbientJellyfishVerified=true` |
| `optional_jellyfish/Ambient_Jellyfish_A.glb` | Same registry, exact key `Ambient_Jellyfish_A`, optional desktop-only fallback if LOD1 absent; same verified marker |
| `models/Habitat_GrottoGlow_A.glb`, `..._LOD1.glb` | Existing World template keys; verify exact crystalline MeshPart names `Habitat_GrottoGlow_A_Crystal_1` / `Habitat_GrottoGlow_A_LOD1_Crystal_1` |
| `models/Habitat_GrottoGarden_A.glb`, `..._LOD1.glb` | Existing World template keys; verify exact crystalline MeshPart names `Habitat_GrottoGarden_A_Crystal_1` / `Habitat_GrottoGarden_A_LOD1_Crystal_1` |

The crystal material update is **separate from the optional light**: import
the actual blue/cyan albedo and real grayscale emissive mask, along with the
other approved PBR maps. Use the exact source art package's
`DeepCrystal_StudioIntegration.json` and
`DeepCrystalMaterialVerification.json`; geometry BIN/nodes were unchanged
during the glow-only edit. Native `SurfaceAppearance.EmissiveMaskContent`
assignment is Studio/plugin-security work, **not** ordinary LocalScript
work. Inspect the actual mask and `EmissiveStrength` readback, then place
the boolean `TT_DeepCrystalGlowVerified=true` on only the exact imported
crystal MeshPart (near and LOD independently). Native brightness and color
calibration remain a visual QA requirement.

The original model's emissive RGB/strength is actual glTF material evidence,
not a promise of identical native lighting. A verified crystal contributes
one optional client-only blue PointLight (range 12 studs, brightness 0.65,
shadows disabled) only near the actually displayed scene art. It is not a
blue floating proxy, not baked into the world, and not a second BloomEffect.
The existing water optics, environmental effects, caustics and surface
system are untouched. The native mask and existing grade are what should
provide the primary visible radiance; the light is a restrained local accent.

### Jellyfish rig acceptance

The actual originals are 3,770 / 1,694 triangles (near/LOD1), with a 19-bone
rig and genuine exported 3.0-second `GentlePulse_3s` animation. The existing
asset validation measured maximum deformation of approximately 0.717 studs
and zero endpoint drift in fresh Blender imports. These are source-art
results, **not native Studio measurements**.

Native initial rest dimensions across both variants are approximately
2.64 × 2.962 × 2.63 studs (glTF Y up); ensure import unit normalization and
upright neutral pose. Keep exact authored `BodyRoot` → `Bell` / `Oral`
and eight named `Tentacle_01_A/B` to `Tentacle_08_A/B` chains. A
primitive-split importer may produce up to four complete duplicated
19-bone skeletons in 1–4 real MeshParts. Numeric Blender suffixes on bones
are tolerated; partial, wrong-hierarchy, giant-offset, block-only, or
interactive/executable imports are not. A native import that produces a
different hierarchy requires a verified conversion or a re-export, not
invented bones. Keep imported optional models inert (no animation controllers,
scripts, humanoids, prompts, sounds, particles, lights, or extra physical
parts). Skin evidence and weights must be visually checked; a LocalScript
cannot inspect glTF weights or reliably attest content moderation/permissions.

Runtime motion uses the actual imported 18 movable Bones per complete skin:
bounded bell tilt, curling oral arms, eight phase-shifted two-joint
tentacles, and whole-model buoyancy pulse and slow upright drift. It uses
absolute server-synchronized time only as a cosmetic clock.
No published AnimationId or Animator is required; Roblox Bone.Transform is
a CFrame, so Blender's radial bell-scale track is **not** reproduced by
runtime bone scaling. The actual rig's rotations and body pulse give genuine
movement instead. A native skin bending check remains required.

## Finite budgets and exact eligibility

- Six fixed decorative-only sites in the actual marine Saltglass Reach.
  All six are certified by existing canonical habitat/landmark/floor
  checks and `WaterSegment` using the complete 10.5-stud swept envelope.
  Never included in CreatureCatalog, sonar, capture, spawn pools, rewards,
  or research. All local model parts anchored and non-colliding,
  non-touching, non-queryable, no shadows.
- Existing school + visible jellyfish combined count never exceeds the
  original 8 mobile / 18 desktop. Jelly caps 2/4; mobile requires LOD1
  (3,388 maximum extra active triangles), desktop prefers LOD1
  (6,776), or at most two exact near assets (7,540) if LOD1 absent.
  These are source estimates, not renderer/FPS claims. A complete
  duplicate skin counts against 72/144 visible bone transform cap; a
  four-copy import allows only one/two active jellyfish.
- Reuse bounded slots; no repeated full-world traversal. Discovery,
  source rebind and crystal candidate selection every 0.8s. Motion at
  12/18 Hz, conservative existing frustum sleep with fail-open unknown
  camera/VR metadata; actual return commits current absolute phase.
  Reduced motion becomes static with no repeated pose/bone writes.
- Immediate hide on absent actor/camera/actual world, wrong water, near
  actor, missing verification, combined budget use or excessive distance.
  Complete local slot cleanup on world change or owner Stop.
- Local lights limited to 2 mobile/4 desktop. Only actual visible
  current LOD evidence and verified positive-strength crystal material.
  No distant or hidden-art lights, no shadows. Lights reuse, detach on
  withdrawal, safely recreate if actual parent destruction destroyed the
  previous child, and destroy on Stop. No geometry, particles, rays,
  surface tiles, texture setters, or additional frame-render bindings.
  Existing Heartbeat owner lifecycle handles cleanup.

## Regression and remaining native checks

`tests/fixtures/v12_jellyfish_authored_rig.json` is detached test data
extracted from the real two GLB JSON chunks, including SHA-256,
primitive triangle count, accessor extents and original quaternion bone
transforms/names/parents. The fixture uses actual Lune native Instances
and real Bone.Transform/PointLight/SurfaceAppearance properties.
Only native Model bounds/pivot methods unavailable to Lune are explicitly
adapted. This is not a visual engine screenshot or native performance test.

Run the isolated source validation:

```sh
lune run tests/test_v12_ocean_decorative_presentation.luau
lune run tests/test_v12_world_performance.luau
lune run tests/test_v12_client_ui_entry.luau
python tools/check_v12_deployment.py
```

Actual Roblox import and device tests still required: actual texture
permissions and visible emission, transparent bell sorting on mobile
and desktop, actual weight skinning and motion, native source/LOD vertex
and pivot fit, visible local light result under the existing grade,
and device frame/memory cost. Absent/unverified optional visual art
must leave normal world functioning. Do not upload, enable a beta,
or modify platform settings without separate approval.

Official Creator Hub technical references:
- https://create.roblox.com/docs/studio/importer
- https://create.roblox.com/docs/reference/engine/classes/Bone
- https://create.roblox.com/docs/reference/engine/classes/SurfaceAppearance
- https://create.roblox.com/docs/art/modeling/surface-appearance
- https://create.roblox.com/docs/reference/engine/classes/PointLight
