# Approved creature art: source-only native handoff

Exact base checkpoint: `0caf7b5d5ac856d73d4dfa5d9363f7c7d6fcc6c7`. The 24 authored final GLBs in `art/ocean_checkpoint_02/creatures/` match the artist's reviewed source package byte-for-byte. There are six canonical ordinary fish, private Miremaw, and the separate visual-only zebra angelfish. No new gameplay species, spawn, rarity, gear, catch geometry, currency, profile, quest, capture, or reward modification is part of this change.

## Import and operator verification

This source package does **not** contain real Roblox asset IDs and has not been imported or tested in native Studio. Work in the separately authorized private test place, not the older Ocean experience. Do not publish automatically.

Use Studio's [Importer](https://create.roblox.com/docs/studio/importer) and [Rigging and skinning](https://create.roblox.com/docs/art/modeling/rigging) documentation. Keep each original GLB variant as a custom skinned model, preserving source +X nose/+Y up and scene-origin pivot. Use **Keep Zero Influence Bones**, **Set Pivot to Scene Origin**, and **Merge Meshes disabled**. Keep the exact two skin leaves on Miremaw. glTF imports may wrap primitives inside nested Models; retain those valid parents, identify genuine MeshParts from the actual file, and name each MeshPart as its exact `Meshes` source-node key from `CreatureArtManifest.luau`. Do not include helper widgets, collision proxies, scripts, or invented mesh identities. Imported animation playback should be stopped at neutral rest before verification.

Keep exact wrapper Model names under `ReplicatedStorage.TempestTide.V12.Templates.Creatures`, e.g. `Fish_Pebblefin_A`, `Fish_Pebblefin_A_LOD1`, `Fish_Pebblefin_A_LOD2`. All 21 existing canonical keys are required by the existing production readiness gate. The three zebra keys are known source-art entries, not registered gameplay templates.

For each authorized, genuine import, compare its local source file SHA with the generated manifest. Record the actual native MeshIds per exact leaf; supply them to the **read-only** `CreatureArtTemplates.VerifyNativeImport(model, model.Name, actualLeafMeshIds)`. Never pass guessed or stub IDs. A result requires actual engine-reported skinned mesh flag ([MeshPart](https://create.roblox.com/docs/reference/engine/classes/MeshPart)), native MeshId match, exact leaf count/names and bounds, complete duplicated neutral Bone hierarchy, rest pivot/bone coordinates, and no executable descendants. A pass does not prove that Roblox's remote asset data is cryptographically the original GLB; the human/operator source-to-import evidence is still required.

Only after visually inspecting the genuine local/native import and matching the approved source:
- wrapper `TT_CreatureArtVerified = true`
- wrapper `TT_CreatureArtSourceSHA256 = <the exact source variant SHA>`
- wrapper `TT_CreatureArtAxis = "AuthorPosX"`
- each exact MeshPart `TT_CreatureArtMeshId = <that actual genuine native MeshId>`

No source code auto-stamps these attributes. Readiness is separate:

- `SubCaptureClient.ValidateTemplates(folder)`: existing full structural registry requirement. Untagged legacy skinned templates can retain legacy body/fin playback; they are not newly approved art.
- `SubCaptureClient.ValidateApprovedTemplates(folder)`: all 21 current canonical variants must have valid matching source/operator/native evidence. Wrong/partial attestations, duplicate keys, mismatching assets, preposed rig, missing/shifted bones, missing skin or mismatched leaves fail closed. No promoted fallback.
- The existing explicit Studio QA mode alone may show the old neutral procedural fallback if native art is absent. Production readiness rules are not weakened. If actual importer outputs different axis, zero influence pruning or read-only skin flag while content is still loading, keep the new capability unavailable and resolve in the authorized private import/QA session. Do not relax source geometry checks to make an unverified asset appear ready.

## Runtime

`CreatureArtTemplates.Resolve` prefers valid requested approved LOD, then a validated approved alternative; only in the absence of approved alternatives may a structural legacy import be displayed. The body/fin bones continue the same absolute-time, bounded measured rest-axis motion and mobile/LOD/culling behavior. Actual ordinary rig names match the existing twelve recognized bones per leaf. Miremaw's two exact leaves contribute 24 standard entries plus four optional entries.

Optional boss jaw and lure rotation uses actual cloned rest-basis transforms, never an uploaded animation ID. Only a fresh accepted server TELL, ACTIVE, private hold/release, idle, recovery, or stunned state produces the corresponding bounded pose. A stale/wrong/missing accepted cue, an accepted retrieval, a legacy or incomplete optional rig produces no optional attack pose. It does **not** add physical jaw constraints, damage, grab reach, a fake breach or a new success cue. The original authoritative tether and plate points remain unchanged. During an actual eligible recovery/plate state, a single cosmetic glint light may illuminate the actual plate only when both verified transformed bone anchors agree with the existing server point; otherwise the original server point marker alone remains. Actual [Bone.TransformedWorldCFrame](https://create.roblox.com/docs/reference/engine/classes/Bone) is read-only and optional.

## Reproducible gates

Run from the candidate root:
- `python tools/build_v12_creature_art_contract.py --check`
- `lune run tests/test_v12_creature_art_rigs.luau`
- `lune run tools/export_v12_boss_art_poses.luau /tmp/boss_poses.json`
- `blender -b -t 2 --python tools/verify_v12_boss_optional_pose.py -- --poses /tmp/boss_poses.json --out /tmp/boss_proof.json`

The focused actual source/native-shaped fixture passes 4,050 assertions across every 24 source rig, three uniform scales, invalid imports, exact sample states, original authority marker retention and actual client stale cleanup. Its synthetic MeshIds are fixture-only, never runtime data.

`CREATURE_ART_RUNTIME_POSE_PROOF.json` is a genuine clean Blender 4.3.2 reimport of all three actual giant binaries and 1,152 real Luau-exported combined body+jaw+lure weighted skin poses. Maximum horizontal radius 30.063697 (<31.7189), maximum absolute vertical half 9.831239 (<10.3), plate error at most .011024 studs. Actual weighted jaw and lure vertices move 1.516 and .166 studs, respectively. This is offline geometry validation, not native animation/FPS, published mesh approval, or a new gameplay claim. Native client skin deformation, colors, exact asset permission, armature importer format, mobile performance and two-skin visual continuity still require private Studio validation.
