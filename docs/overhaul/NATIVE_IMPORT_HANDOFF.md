# Native V1.2 import / private playtest handoff

This is a preparation checklist, not a completed native test. The source
branch's provisional art contracts and the user's approved title sources are
separate from the full local authoring workspace. No new Roblox asset ID is
invented and no upload/publish is implied.

The selected source branch now carries the actual approved local 78 cue
audio bank and one exploration theme, 19 original VFX PNGs, six previously
authored water-effect geometry files (including LOD1), and eight
material-only revised seabed GLBs. All remain unregistered source files.
Remaining complete fleet, world, title hero and creature art belongs to the
separate authorized full-art workspace; source and raw-file checks do not
prove actual Studio import, runtime permissions or native rendering.


## Safe private setup
- A new **private experience/universe** (not another place of the original
  Ocean universe), local backup, exact Studio ID and verified Edit PlaceId
  and GameId. Unsaved separate baseplate uses 0/0. The old Ocean place
  98704929584390 and universe 10791409101 are blocked by sync and active
  server entrypoints. Do not use them as deployment targets.
- Run the exact private command in the [README](../../README.md). It only
  edits the selected private local project when authorized, never publishes.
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
  Provisional strict preflight presently has 15 missing creature GLBs;
  native appearance, materials, moderation and permissions unverified.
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
