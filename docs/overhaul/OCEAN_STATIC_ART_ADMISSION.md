# Static original ocean art edition: server-only private preflight

**Source-only; no world activation.** Exact current source basis
`531d4c7b821ec2fc8a8271f471de4bf1959b751b` (checkpoint04 art seal `20a206d2d3874ab6f8edc32f86e109987dbb53d5`; all earlier art remains immutable); existing canonical
WorldConfig and historical WorldArtBounds source are byte-identical.
The currently working WorldBuilder, legacy `Templates.World`, avatar
and vehicle core/native collision, canonical habitat/site positions,
old LOD, and strict production aquarium dependency are all untouched.

## Actual binary metadata, per-edition identity and source regeneration

The existing historical static Bounds/Stats fit cannot silently be reused for
the newly modeled shapes. Independent raw source analysis found 11 revised
near models fail the old 12% ratio gate, 17 other models may still be incorrectly
normalized by its old extents (several would enlarge by ~33%).
Six new LOD1 keys are absent from the old metadata entirely.
Do not replace the original global WorldArtBounds table while historical
native templates can still be present.

- `OCEAN_STATIC_ART_SOURCES.json` lists exactly **39** original ocean
  families, **77** genuine static source GLB variants: 28 existing canonical
  ocean families/55 variants; 10 optional new scenery families/20 variants;
  one exterior-only optional fossil/2 variants. Separately
  `OCEAN_STATIC_DECORATIVE_FAUNA_SOURCES.json` adds two optional static
  noncatchable noncollidable original decorative families /4 variants,
  Habitat_GiantClam_A and Habitat_SpongeChimneys_A. In total 41 families,
  81 variants. No spawn/placement/sonar/reward/mechanics from these props.
  Nothing aquarium, no weapon authority, no fabricated MeshId or publishing.
- All 81 genuine raw source SHA256s are verified against actual committed
  binary bytes (65 from prior immutable checkpoints and sixteen from
  checkpoint04). Latest revised IslandShrub_A near/far use the actual
  `island_revision/models` archive directory; three scenic pairs, two final
  exterior shop pairs and two optional fauna pairs use exact checkpoint04
  art. Zero raw sources are pending or substituted. Older checkpoint03 shrub
  stays unchanged, not a substitute for the latest revised edition.
  Research and Service kiosks use exact owner-frozen 10,770-check exterior
  revision; AQUAPORT Hangar remains the exact owner-approved checkpoint02
  source, not a rewritten model.
- Generator reads every raw POSITION sample and verifies accessor min/max,
  actual glTF scene nodes and identity-rotation/unit-scale static transform
  chain for canonical art. The optional two decorative models alone each
  include three exact yaw-rotated rigid foundation-stone leaves per tier;
  their real yaw/local vertex bounds and actual transformed AABBs are retained.
  Exact combined and per-material-primitive local bounds, source
  triangle counts and node names. It rejects skins/animation/externally
  referenced buffers or textures for this rigid static edition; animated
  creatures/submarines are separate contracts. Generated Luau contains 344
  exact mesh nodes /464 primitive rows, 143,383 bytes. Manifest digest
  `9d2a5d33e47c0ea7229a7137c0c2f8baa5f67cd67577a6781a217a849feeb974`.
- Every variant has an independent `EditionDigest` plus its original
  GLB `SourceSHA256`; unchanged asset's individual edition identity
  needn't be invalidated when another model changes. `GetSourceMetadata`
  returns detached exact bounds/stats, not an Instance or authority.
- Both generated and preflight modules are strictly in
  `ServerScriptService.OverhaulWorldServer`, never client replicated.
  The deployment auditor rejects a client mapping for either. No active
  entrypoint automatically requires or runs them. No new per-frame work.

`tools/generate_ocean_static_art_manifest.py --check` recomputes exact
metadata from all 81 committed raw GLBs, no author path required.
An explicitly supplied `--author-root` is a separate future author-time
regeneration aid, not an allowed substitute for missing committed assets
in this final source test.

## Optional staging registry and explicit private preflight

Only after actual owner-authorized private Studio importer review, create
the following isolated candidate registry, **not** the current World registry:

- `ReplicatedStorage.TempestTide.V12.Templates.OceanStaticArtCandidates`
  (Folder), with optional direct `Near` and `LOD1` Folder children.
  Each exact source variant is a Model named by manifest NativeName:
  e.g. Near/IslandPalm_A and LOD1/IslandPalm_A_LOD1, combined/split
  geometry per actual source. Extra/duplicate names never stand in for
  missing authored geometry. One invalid/missing variant can't suppress
  independent exact source readiness of other valid templates.
- For each genuinely imported Model, normalize **the native model's
  actual pivot** to the source origin on intentional original author
  X/Y/Z axes and actual 1-stud scale, not the model bbox center. Do not
  scale the source to the historical template extents. Set
  `TT_StaticArtSourceSHA256` to the actual raw input hash,
  `TT_StaticArtEditionDigest` to the exact variant digest,
  `TT_StaticArtImportVerified=true` and `TT_StaticArtOriginVerified=true`
  only after inspecting actual source identity and transform. The preflight
  reads observed `Model:GetPivot()`, not a guessed manually stored
  arbitrary CFrame attribute. If native import legitimately uses a
  different mesh local axis convention, separate explicit normalization
  preserving geometry/visual orientation is required; do not weaken the
  exact source origin/basis test or set a marker blindly.
- Every genuine imported MeshPart must carry
  `TT_StaticArtNodeId` exact source glTF node name,
  `TT_StaticArtPrimitiveOrdinal` integer 0 for an actual complete
  combined node, or 1 through its exact complete real material-primitive
  list where the importer splits it. No fuzzy suffix/alias. Set
  `TT_StaticArtMeshVerified=true` only after actual native part
  identity proof; the source test also requires nonempty native MeshId
  reference syntax, source-axis-aligned pose and measured local size and
  extents .035–.06 stud endpoint tolerance (not historical fit).
  Only for the measured rotated foundation-stone nodes in the separate
  optional fauna ledger, require actual per-part
  `TT_StaticArtRepresentation="AuthoredNodeBasis"` with exact source yaw
  and local box/center, OR `"BakedRootBasis"` with actual source vertex AABB
  in root axes. This is explicit native import evidence, not arbitrary
  rotation or resizing; all other source nodes retain original identity
  basis checks.
  Neither attested SHA nor syntactic MeshId resolves or proves the actual
  uploaded asset's bytes/access permissions by itself. Static near/far
  visual coverage, material permissions and native collision still need
  genuine independent engine checks.
- All staging MeshParts Anchored/Archivable, CanCollide=false,
  CanQuery=false, CanTouch=false. No script/constraint/sound/particle/
  interactive/native rig/controller descendants. Allowed nonpart children
  are cloneable Model/Folder/material visuals only. No code is invoked
  from a template. Preflight never clones, mutates, translates, scales,
  reparents, installs, hides or replaces any model.

This standalone server module requires explicit `Requested=true`,
`PrivateStudio=true`, plus actual engine `RunService:IsStudio()`,
`Workspace.TT_SubmarineQA=true` and
`Workspace.TT_StaticArtPreflightRequested=true`. Do not change the
live game's flags/settings by running this source stage. Calling it
from a later authorized private Studio inspection is a **read-only**
operator action, not an entrypoint the current game executes automatically:

```lua
local registry = game.ReplicatedStorage.TempestTide.V12.Templates
local module = game.ServerScriptService.OverhaulWorldServer.OceanStaticArtAdmission
local result = require(module).Preflight({
    Requested=true,
    PrivateStudio=true,
    Templates=registry,
})
-- Inspect result.Reports[exactKey].Near / .LOD1, counts and specific errors.
-- Admitted remains false; nothing is cloned or registered in the world.
```

A successful individual check reports
`ExactMetadataAndNativeBoundsPassed_ParityPending`, with
`SourceAndBoundsPassed=true`, `NativeVerified=false`,
`Admitted=false`, `LegacyFallback=true`. It can report paired near/far
metadata readiness only when both pass; near-only input is not license
to show an unrelated far variant. Every result, even 81 successful reads,
is strictly nonadmitting. Missing/bad registries or flags leave original
native World registry fully intact. New scenic candidates remain visual-only
stage assets outside the active world until actual source/native solid
parity and placement approval. The existing optional exterior fossil
does not become a creature/reward/sonar/collider.

## Native shoreline support and full actual placement checks (future required)

The prior island audit measured 15,568 original source X/Z vertex
samples all inside canonical land; 1,621 are outside the old avatar
walking-solid rectangle X±125/Z±101, and all 14 current palm anchors
are at Z±102. The source island top visually reaches world Y=3
when placed at its authored (0,3,0) origin, while the existing native
submerged foundation top is Y=.20. Because visual MeshParts are
noncolliding, a visual flat-looking fringe may lack walking support
outside that rectangle. This is concrete source evidence, not proof
of actual Roblox character fall or permission to broaden physical land.

Before any native visual admission: ray-test actual character foot support
on the verified imported island against the real named physical
IslandCollision/SubmergedFoundation, measuring signed visual surface-to-
physical-support depth (not a bbox). Sample all required six plot
spawns/approaches, promenade paths, 12 lamp/2 bench/14 palm locations,
actual merchant standing positions, both kiosk routes, harbor approaches
and entire original four pontoon gaps. Probe the actual shoreline/top
triangles outside the core and paired step-in/step-out positions on
the real old WorldConfig land mask, including waterline continuity,
player fall, swim and return. Determine which fringe is intentional
nonwalkable shore versus visibly accessible land. If a support mismatch
is proven, propose separately scoped canonical polygon-matched physical
support or clearly nonwalkable styling and obtain approval; do not
move aquarium/merchant/launch markers or add a coarse platform extending
through seawater. Verify actual visual native old land column/new island
low-skirt seam without removing submerged shape authority.

For coastal and undersea art, compare exact accepted new-source art near
and far with existing native proxy silhouettes, true arch/gate openings,
source positions, frame swept volumes, fish/sonar/lure paths, streaming
and LOD; preserve existing physical source only until a proved per-family
solid can be admitted. Stage1 terrain exact convex geometry is a separate
mandatory gate. The 7 new undersea architecture families still need actual
component convex source/native parity before any solid declaration;
the 3 original scenic kits have proposal convex GLBs, never auto-activated.
Final scenic composition is one exact 29-court/34-placement artist plan,
not both initial 7 placements plus final plan. Any later selected source
runtime clone must use stored exact edition bounds and actual origin plus
**canonical placement's authored scale**, not historic fitting ratio or
hidden arbitrary offset. LOD and performance estimates use the matching
actual active edition statistics, preserve older stats for old assets.

## Validation

Native-shaped actual source fixture checks all 81 variants (245 checks), all actual
combined or split material geometry identities, observed arbitrary staging
world transforms, bad root pivot/scale/source hash/basis/stale identity,
duplicates/missing/active/unsafe/noncloneable parts, independent per-variant
readiness, no live/model cloning, missing far and strict private gate. This
fixture does not prove actual Roblox native asset content or geometry.

```sh
lune run tests/test_v12_ocean_static_art_admission.luau
python tests/test_v12_ocean_static_art_source.py
python tools/check_v12_deployment.py
python tools/generate_ocean_static_art_manifest.py --check
```

No source or native asset upload, public Roblox publish, current active
art, user device or game setting change is part of this candidate.
