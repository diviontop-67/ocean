# Freshwater specialty fish — art-only handoff

Six genuinely distinct researched species. The short proposed display labels are Pufferfish, Butterflyfish, Pencilfish, Gudgeon, Sparkling Gourami, and Black Skirt Tetra. Model keys remain stable and reference the scientific species in the manifest; none has been added to the active gameplay catalogue.

- Original Python- and Blender-authored meshes, atlas colors and actual integrated-eye surface topology.
- Each near/medium/far GLB contains one skinned mesh, the same per-species bind pose, and seven real authored animation loops. Pufferfish intentionally has no pelvic fins or corresponding bones. Butterflyfish supports four real filament rays per side and large pectorals.
- +X nose, +Y up in GLB (Blender +X nose/+Z up). Game units are candidate Roblox studs.
- All six editable near .blend masters pack own 512px atlas images. textures/ retains original atlas PNGs; no external graphics or asset IDs.
- GUPPY-01 is independently checked using its EXISTING capture aperture (1.8 × 1.8 × 2.2 radii) and existing Large visual factor 1.18. It is an all-rotation sampled visual body envelope benchmark, not a new authoritative capture/stat eligibility or native integration statement. Actual species profile, spawn, capture-research proof, economy, aquarium and UI assignment remain future explicit implementation.
- reports/SPECIALTY_SPECIES_RESEARCH.md cites actual morphology/biological references. None supplies texture pixels or models.
- Render files are actual offline Blender shots of these artist masters, not Studio screenshots. Contact sheet combines those exact images.

## Reproduce

From the original source checkout root (shared workspace):

1. blender -b -t 2 --python-exit-code 9 --python ocean_art_work/creatures_starter_specialty/source/build_creatures.py -- --no-render
2. python ocean_art_work/creatures_starter_specialty/source/raw_gate.py
3. To reproduce the complete clean GLB/skin/eye/fallback-motion gates and all final renders, run each species through the verification commands in source/run_final_gate.sh. The script avoids redoing the already-delivered Pufferfish skin/eye/hero; for a full clean rebuild generate Pufferfish without --no-render and run verify_creatures.py and verify_eye_topology.py with --species PEAPUFFER / --key Fish_PeaPuffer_A respectively.
4. The current source benchmark is the exact existing ocean_v12_ambient_integrated/src/subcapture/{CreatureMotion,CaptureRules,CreatureCatalog}.luau. verify_native_motion.py samples the actual legacy generic fallback formula on imported weighted skin and explicitly labels it as unintegrated. Lune verify_guppy_visual_envelope.luau uses existing source, no new source policy.
5. Run python ocean_art_work/creatures_starter_specialty/source/finalize_delivery.py after all actual proofs and images exist. It rejects mismatched hashes between raw GLB, reimport, eye topology report, fallback sample and GUPPY proof.

No Roblox Studio/publisher/native asset changes.
