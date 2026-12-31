# Native V1.2 import / private playtest handoff

This is a preparation checklist, not a completed native test. The source
branch's provisional art contracts and the user's approved title sources are
separate from the full local authoring workspace. No new Roblox asset ID is
invented and no upload/publish is implied.

## What is actually in this checkout

- The [approved creature handoff](CREATURE_ART_NATIVE_HANDOFF.md) covers 24
  genuine sculpts/LOD files in `art/ocean_checkpoint_02/creatures`: 21 current
  canonical variants (seven species × three) plus three source-only zebra
  variants. The previously reported 15 missing files described an older
  provisional folder layout, not the current source inventory.
- [Aquarium and island checkpoint 10](../../art/ocean_checkpoint_10/README.md)
  records 34 source families/systems, 884 individual purchase-piece bindings
  and 1,628 GLB files, including 22 proof-only GLBs. The assembled aquarium
  cutaway is not a native title template or evidence that 884 pieces were
  bought, loaded or rendered in Studio.
- The [reef](../../art/ocean_checkpoint_11/README.md),
  [marine/river](../../art/ocean_checkpoint_12/README.md) and
  [deep/open-ocean](../../art/ocean_checkpoint_13/README.md) checkpoints
  contain 15 + 14 + 13 additional fish families: 126 skinned GLBs with
  882 authored source clips across the three LODs. These are **not** extra
  active species or native templates; do not auto-register them.
- The checkout also includes the original local 78-cue bank and exploration
  theme, 19 selected VFX PNGs, six water-effect GLBs and eight revised
  seabed GLBs. Local bytes do not establish Roblox permission or playback.
- Runtime template paths below describe required Studio Instances, not files
  to invent or rename. A reviewed source file, an assembled art proof, or a
  successful raw preflight is not a MeshId, native import, or visual approval.

## Safe private setup
- A new **private experience/universe** (not another place of the original
  Ocean universe), local backup, exact Studio ID and verified Edit PlaceId
  and GameId. Unsaved separate baseplate uses 0/0. The old Ocean place
  98704929584390 and universe 10791409101 are blocked by sync and active
  server entrypoints. Do not use them as deployment targets.
- Run the exact private command in the [README](../../README.md). It only
  edits the selected private local project when authorized, never publishes.
  A successful Edit sync is not persistence: in the selected private place,
  manually save a local copy, reopen that copy, and read back the exact
  place/universe identity and Workspace TT_GameplayExperience value
  (SubmarineV12) before starting the private test. A missing attribute
  means this deployment is not ready; do not silently assume Play will
  start the V1.2 experience. Do not publish as part of this check.
  Optional exact offline readback: run the following on the newly saved local
  .rbxl or .rbxlx file with the pinned Lune 0.11.0 executable. It checks only
  the persisted Workspace marker and records the actual saved-byte SHA-256.
  An optional --expected-sha256 ties the check to a separately known saved
  file digest. The separate synthetic F01-only rehearsal is not a full
  V1.2 place and does not require this marker. A serialized pass is not
  proof of private PlaceId/GameId, reopened native state, asset permissions,
  successful Play, or live publication. The manual Edit identity recheck
  remains mandatory.

  python tools/check_private_saved_experience.py PATH_TO_SAVED_PRIVATE_PLACE --lune PATH_TO_PINNED_LUNE
  Review explicit default Baseplate deletion separately: the sync does not
  delete user terrain or unknown geometry. Gravity 196.2, streaming off for
  baseline, native R15 and six player capacity. QA fixture is memory-only
  direct entry. Strict asset mode and actual DataStore must be tested later
  only in a separate authorized real private test experience.
- Keep actual original title board, frame, main/secondary pier geometry,
  parchment/logo/sky/rain/lightning/title thunder and camera/menu assets
  from the user's existing project and imported content with permission.
  Four active preload templates are MenuPierModel, MenuFrameModel,
  MenuGuppyModel and MenuAquariumModel. The two new heroes are separate
  whole model clones, not the former pirate ship or hut.

## Canonical template hierarchy
```text
ReplicatedStorage
  MenuPierModel, MenuFrameModel (existing approved title assets)
  TempestTide/V12/Templates/
    MenuGuppyModel
    MenuAquariumModel
    Submarines/GUPPY-01, MANTA-02, TORTOISE-03, KRAKEN-04
    Modules/ (four optional fictional decorative gameplay skins)
    Creatures/ (seven species × near/LOD1/LOD2 = 21)
    World/ (54 required models + authored LOD1 and optional props)
    Audio/ (verified actual Sound objects)
    VFX/ (19 selected local PNG sources; actual verified runtime texture templates)
    VisitorOutfits/ (optional verified garments)
    VisitorAvatars/ (native runtime R15 templates)
```

- Fleet/rig GLBs preserve exact case-sensitive names, hierarchy and origin.
  Source-authored +X forward / +Y up in glTF converts once to runtime -Z
  forward via actual root marker. Set `TT_SubAxis=AuthorPosX` for raw imported
  model or `RuntimeNegZ` only when fully normalized. Use actual SubRoot /
  ModuleRoot, preserve individual meshes and material boundaries, no blind
  joint welding. Strict runtime rejects missing or mismatched actual nodes.
  At future revised GUPPY dual visual net/claw preserve authoritative reach
  14, minimum forward 7.5, neutral Y -1.25 and collision body proxy. The
  artist needs actual claw-contact, net-receive, net-stow and transfer poses;
  fish presentation follows real marker timing, not a second hit/reward.
  Capture timing is a future acceptance decision after real authored art;
  do not alter released gameplay to guess visuals.
- Generate native actor data from verified approved art using
  `tools/generate_submarine_rig_manifest.py --root <full-art-root> --require-all`
  and `tools/generate_submarine_module_rig_manifest.py --root <full-art-root>`.
  Existing exact visual tool audit `tools/audit_submarine_art_contract.py
  --root <full-art-root>` checks artist/model data; new
  `tools/audit_v12_native_assets.py --root <full-art-root>` additionally
  independently reads actual GLB scene/index/accessor/animation and image
  bytes, real skin weights, world bounds and local media hashes. No network.
  To audit this checkout directly, run
  `python -B tools/audit_v12_native_assets.py --root .`; use
  `--require-complete` when unresolved native blockers must fail the command.
  The checked-in source has no full-world/outfit manifests at those authoring
  paths. Missing required manifests/models are reported individually without
  discarding other checked assets; corrupt present inputs are errors. The
  canonical creature fallback checks only exact approved names and source
  hashes. There is no generic filename search and no promotion of inactive
  fish or aquarium pieces. Optional outfit assets remain optional. Source
  appearance, actual native materials, moderation and permissions remain
  unverified in Studio.
- Import local original SFX WAVs and VFX PNGs only after approval. Use
  actual registered Roblox IDs and verified permission; set
  `TT_VerifiedCue` on real Sound and `TT_VerifiedVFX` on actual texture only
  after checking. New art is local and unregistered, not playable by an
  invented numeric ID. Original title audio provenance retained.
- Actual source-only test required before native setup:
  `bash tools/validate.sh`. Native device/Studio work remains deferred.

## Native acceptance
1. Real title to safe private Solo/lobby: approved title screenshots and
   actual loader readiness; no obsolete gameplay scripts or wrong
   experience teleport. QA and strict real asset paths distinct.
2. Real one-owner loop: board, 360° multi-axis flight, manual capture aim
   and timing, creature behavior, actual retrieved receipt, return to own
   physical dock, own tank exhibit, collect income, Garage upgrade and
   next dive. Hull-zero crash staged sink, exact current voyage cargo
   Recover/Leave quote and durable safe rejoin. Prior exhibits safe.
3. Six separate owners with six plots and carriers; wrong-owner/old epoch
   and stale receipt rejection; concurrent targets/departures; no cross-owner
   private state. Test actual R15 hide/restore, visitors, native animations,
   camera collision and underwater optical/LOD boundaries.
4. Phone/tablet/controller/PC emulator, then real low-end devices, mobile
   input reach, FPS/memory/CPU/network at 1 and 6 users, sustained sessions,
   all actual content resident, reduced motion/audio controls. No Studio
   emulator claim substitutes for real hardware/published private testing.

Official references: [Importer](https://create.roblox.com/docs/studio/importer),
[Testing modes](https://create.roblox.com/docs/studio/testing-modes),
[Data stores](https://create.roblox.com/docs/cloud-services/data-stores),
[MicroProfiler](https://create.roblox.com/docs/performance-optimization/microprofiler),
[Test hardware](https://create.roblox.com/docs/performance-optimization/test-on-hardware).

## Selected visual media and NPC readiness

- [Combined VFX registry](VFX_IMPORT_REGISTRY.json) defines exact case-sensitive
  texture template keys and original raw hashes. The six `FX_WaterCrest_A`,
  `FX_WaterSwirl_A`, `FX_WaterSplash_A` and LOD1 geometry files belong in
  `Templates.World`, not `Templates.VFX`.
- [Seabed material refit](SEABED_MATERIAL_REFIT.md) specifies the eight
  current floor import paths, unchanged geometric contracts and exact raw
  derivative hashes. Do not reimport the old green/violet source floors.
- [Merchant runtime](MERCHANT_RUNTIME_HANDOFF.md) requires five exact
  merchant categories and all ten actual genuine R15 avatars before
  strict purchases. QA marker-only is not native model readiness.
- Verify every craft's actual `Searchlight_L`/`Searchlight_R` direct root
  marker and useful forward cone in native low-light gameplay. The actual
  accepted lamp mode alone is public; no new input or physics authority.
- The existing private guard still refuses the original Ocean identity.
  Actual asset registration/permissions, GPU/mobile profile and native
  six-player end-to-end interaction remain later private Studio checks.
