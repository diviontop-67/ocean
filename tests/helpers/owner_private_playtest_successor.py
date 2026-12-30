"""Strict byte-linked nonmodel successor; keep every historic ledger and helper pinned.

The reviewed allowlist and newest ledger digest are immutable trust anchors.
The actual source tree is verified from live bytes, then each exact
historical source tree is reconstructed in order without needing git/network.
"""
import hashlib
import json
from . import owner_benign_media_successor as benign
from . import creature_visual_successor as fish
from . import owner_modular_successor as modular
from . import blue_water_successor as blue
from . import pdf_lighting_successor as pdf
from . import integration_successor as integration
from . import economy_successor as economy
from . import performance_successor as perf, harbor_successor as harbor, objective_successor as objective, loop_successor as loop

current, predecessor = perf.current, perf.predecessor
read_file, measured = perf.read_file, perf.measured
BASE_COMMIT = "624a4658ffe58361b7c6818e4da894fd0df943be"
REVIEWED_REMOTE_HEAD = BASE_COMMIT
PREVIOUS_LEDGER = benign.LEDGER
PREVIOUS_SHA = benign.LEDGER_SHA
OLD_HELPER = "tests/helpers/owner_benign_media_successor.py"
OLD_HELPER_SHA = "5bef6d21bbd93ae1801289bc5ef7d435f7f836ea6d9c84b7a0e834d1a937357f"
RUNTIME_LEDGER, RUNTIME_HELPER = perf.RUNTIME_LEDGER, perf.RUNTIME_HELPER
LEDGER = "docs/overhaul/V12_OWNER_PRIVATE_PLAYTEST_SOURCE_SUCCESSOR.json"
LEDGER_SHA = '658e5b9fa83a58c80ac66c60bd8f35493b45ae87ebd568c08ba588760e561608'
SOURCE_TREE_SHA256 = '409ee32623f796afd8a00b03694aec2217d46d9b45ffd9a1913691b3887e31b7'
CURRENT_SOURCE_COUNT = 204
APPROVED_FILES = ('art/owner_enclosed_room_wall_source_v3/ACTUAL_ENCLOSED_ROOM_V3_GROUPED_REVIEW_RECEIPT.json', 'art/owner_enclosed_room_wall_source_v3/ACTUAL_FINAL_SOURCE_BOUND_V3_EXTENDED_CANONICAL_ACCEPTANCE_PROOF.json', 'art/owner_enclosed_room_wall_source_v3/ACTUAL_FINAL_SOURCE_BOUND_WALL_V3_CANONICAL_DORMANT_POLICY_BFS_PROOF.json', 'art/owner_enclosed_room_wall_source_v3/ACTUAL_FINAL_V3_ELEVEN_REVISED_HISTORICAL_DECOR_SOURCE_CLEARANCE_QA.json', 'art/owner_enclosed_room_wall_source_v3/ACTUAL_FINAL_V3_NEW_WALL_DECLARED_SAFE_SCOPE_SCHEMA_QA.json', 'art/owner_enclosed_room_wall_source_v3/INDEPENDENT_ENCLOSED_V3_ACTUAL_BOTH_LIFT_TIERS_DOCK_PROOF.json', 'art/owner_enclosed_room_wall_source_v3/INDEPENDENT_ENCLOSED_V3_ALL95_ACTUAL_GRAPH_AND_TILE_PROOF.json', 'art/owner_enclosed_room_wall_source_v3/INDEPENDENT_FINAL_V3_ELEVEN_RELOCATED_HISTORICAL_WITNESS_ACTUAL_CLEARANCE_PROOF.json', 'art/owner_enclosed_room_wall_source_v3/INDEPENDENT_FINAL_V3_ENCLOSED_ROOM_WALL_NEUTRAL_SEAT_AND_WET_DELTA_PROOF.json', 'art/owner_enclosed_room_wall_source_v3/INDEPENDENT_FINAL_V3_NEW_RAW_EXACT_SOURCE_TRIANGLE_UV_MATERIAL_PRIVACY_PROOF.json', 'art/owner_enclosed_room_wall_source_v3/INDEPENDENT_FINAL_V3_WALL_HISTORICAL_GEOMETRY_PARTITION_QA.json', 'art/owner_enclosed_room_wall_source_v3/OWNER_ENCLOSED_ROOMS_FINAL_V3_NEW_RAW_SOURCE_EXPORT_AND_ROUNDTRIP_PROOF.json', 'art/owner_enclosed_room_wall_source_v3/OWNER_ENCLOSED_ROOMS_ORIGINAL_SIGNAGE_ATLAS_BINDINGS.json', 'art/owner_enclosed_room_wall_source_v3/OWNER_ENCLOSED_ROOM_PARTITION_MEASURED_PLAN_V3.json', 'art/owner_enclosed_room_wall_source_v3/OWNER_ENCLOSED_WALL_V3_FINAL_ACTUAL_HISTORICAL_WITNESS_RELOCATION_PROOF.json', 'art/owner_enclosed_room_wall_source_v3/OWNER_FULL_HEIGHT_ROOM_WALL_V3_FINAL_ACTUAL_WITNESS_DORMANT_POLICY_PROPOSAL.json', 'art/owner_enclosed_room_wall_source_v3/OWNER_TIDELIGHT_FULL_HEIGHT_ENCLOSED_ROOMS_FINAL_V3_ACTUAL_BINDINGS.json', 'art/owner_enclosed_room_wall_source_v3/PORTABLE_EXACT_WALL_SOURCE_MANIFEST.json', 'art/owner_enclosed_room_wall_source_v3/README.md', 'art/owner_enclosed_room_wall_source_v3/raw_final_v3/F01_EnclosedGallery_OpaqueNeutralWallStructure_NearFarSameSource.glb', 'art/owner_enclosed_room_wall_source_v3/raw_final_v3/F01_EnclosedGallery_PrintedSignsVisualOnly_NearFarSameSource.glb', 'art/owner_enclosed_room_wall_source_v3/raw_final_v3/F02_EnclosedGallery_OpaqueNeutralWallStructure_NearFarSameSource.glb', 'art/owner_enclosed_room_wall_source_v3/raw_final_v3/F02_EnclosedGallery_PrintedSignsVisualOnly_NearFarSameSource.glb', 'art/owner_enclosed_room_wall_source_v3/raw_final_v3/F03_EnclosedGallery_OpaqueNeutralWallStructure_NearFarSameSource.glb', 'art/owner_enclosed_room_wall_source_v3/raw_final_v3/F03_EnclosedGallery_PrintedSignsVisualOnly_NearFarSameSource.glb', 'art/owner_enclosed_room_wall_source_v3/raw_final_v3/F04_EnclosedGallery_OpaqueNeutralWallStructure_NearFarSameSource.glb', 'art/owner_enclosed_room_wall_source_v3/raw_final_v3/F04_EnclosedGallery_PrintedSignsVisualOnly_NearFarSameSource.glb', 'art/owner_enclosed_room_wall_source_v3/raw_final_v3/F05_EnclosedGallery_OpaqueNeutralWallStructure_NearFarSameSource.glb', 'art/owner_enclosed_room_wall_source_v3/raw_final_v3/F05_EnclosedGallery_PrintedSignsVisualOnly_NearFarSameSource.glb', 'art/visitor_native_roster_source_v1/ACTUAL_FREE_NATIVE_VISITOR_ROSTER_SOURCE_ONLY.json', 'art/visitor_native_roster_source_v1/NATIVE_VISITOR_ROSTER_36_INERT_DESCRIPTION_DATA_TEST_ONLY.rbxmx', 'art/visitor_native_roster_source_v1/OFFICIAL_FREE_BUNDLE_REFERENCE_PREVIEW_RECEIPTS.json', 'art/visitor_native_roster_source_v1/OFFICIAL_PUBLIC_NATIVE_ROSTER_CATALOG_RECEIPTS.json', 'src/overhaul_world/VisitorNativeRosterAdmission.luau', 'src/overhaul_world/VisitorNativeRosterSourceData.luau', 'tests/fixtures/owner_private_mvp/ACTUAL_CANONICAL_STARTER_CORE_27_PUBLIC_74_SOURCE_REQUIREMENTS.json', 'tests/fixtures/owner_private_mvp/ACTUAL_MVP_STARTER_LOOP_SYNTHETIC_AUTHORITY_TEST_RECEIPT.json', 'tests/fixtures/owner_private_mvp/ACTUAL_NARROW_SYNTHETIC_NATIVE_TEST_DRIVER_FULL_PARITY_RECEIPT.json', 'tests/fixtures/owner_private_mvp/OwnerMVPNarrowSyntheticAuthority.luau', 'tests/fixtures/owner_private_mvp/OwnerMVPStarterLoopSyntheticFixture.luau', 'tests/fixtures/owner_private_mvp/README.md', 'tests/test_v12_audio_selection.py', 'tests/test_v12_deployment.py', 'tests/test_v12_enclosed_wall_source_only.py', 'tests/test_v12_handoff_provenance.py', 'tests/test_v12_native_visitor_roster_admission.luau', 'tests/test_v12_private_mvp_narrow_parity.luau', 'tests/test_v12_private_mvp_starter_loop.luau', 'tests/test_v12_ui_selection.py', 'tools/check_v12_deployment.py', 'tools/v12_deployment_manifest.json')
EXACT_ADDED_FILES = ('art/owner_enclosed_room_wall_source_v3/ACTUAL_ENCLOSED_ROOM_V3_GROUPED_REVIEW_RECEIPT.json', 'art/owner_enclosed_room_wall_source_v3/ACTUAL_FINAL_SOURCE_BOUND_V3_EXTENDED_CANONICAL_ACCEPTANCE_PROOF.json', 'art/owner_enclosed_room_wall_source_v3/ACTUAL_FINAL_SOURCE_BOUND_WALL_V3_CANONICAL_DORMANT_POLICY_BFS_PROOF.json', 'art/owner_enclosed_room_wall_source_v3/ACTUAL_FINAL_V3_ELEVEN_REVISED_HISTORICAL_DECOR_SOURCE_CLEARANCE_QA.json', 'art/owner_enclosed_room_wall_source_v3/ACTUAL_FINAL_V3_NEW_WALL_DECLARED_SAFE_SCOPE_SCHEMA_QA.json', 'art/owner_enclosed_room_wall_source_v3/INDEPENDENT_ENCLOSED_V3_ACTUAL_BOTH_LIFT_TIERS_DOCK_PROOF.json', 'art/owner_enclosed_room_wall_source_v3/INDEPENDENT_ENCLOSED_V3_ALL95_ACTUAL_GRAPH_AND_TILE_PROOF.json', 'art/owner_enclosed_room_wall_source_v3/INDEPENDENT_FINAL_V3_ELEVEN_RELOCATED_HISTORICAL_WITNESS_ACTUAL_CLEARANCE_PROOF.json', 'art/owner_enclosed_room_wall_source_v3/INDEPENDENT_FINAL_V3_ENCLOSED_ROOM_WALL_NEUTRAL_SEAT_AND_WET_DELTA_PROOF.json', 'art/owner_enclosed_room_wall_source_v3/INDEPENDENT_FINAL_V3_NEW_RAW_EXACT_SOURCE_TRIANGLE_UV_MATERIAL_PRIVACY_PROOF.json', 'art/owner_enclosed_room_wall_source_v3/INDEPENDENT_FINAL_V3_WALL_HISTORICAL_GEOMETRY_PARTITION_QA.json', 'art/owner_enclosed_room_wall_source_v3/OWNER_ENCLOSED_ROOMS_FINAL_V3_NEW_RAW_SOURCE_EXPORT_AND_ROUNDTRIP_PROOF.json', 'art/owner_enclosed_room_wall_source_v3/OWNER_ENCLOSED_ROOMS_ORIGINAL_SIGNAGE_ATLAS_BINDINGS.json', 'art/owner_enclosed_room_wall_source_v3/OWNER_ENCLOSED_ROOM_PARTITION_MEASURED_PLAN_V3.json', 'art/owner_enclosed_room_wall_source_v3/OWNER_ENCLOSED_WALL_V3_FINAL_ACTUAL_HISTORICAL_WITNESS_RELOCATION_PROOF.json', 'art/owner_enclosed_room_wall_source_v3/OWNER_FULL_HEIGHT_ROOM_WALL_V3_FINAL_ACTUAL_WITNESS_DORMANT_POLICY_PROPOSAL.json', 'art/owner_enclosed_room_wall_source_v3/OWNER_TIDELIGHT_FULL_HEIGHT_ENCLOSED_ROOMS_FINAL_V3_ACTUAL_BINDINGS.json', 'art/owner_enclosed_room_wall_source_v3/PORTABLE_EXACT_WALL_SOURCE_MANIFEST.json', 'art/owner_enclosed_room_wall_source_v3/README.md', 'art/owner_enclosed_room_wall_source_v3/raw_final_v3/F01_EnclosedGallery_OpaqueNeutralWallStructure_NearFarSameSource.glb', 'art/owner_enclosed_room_wall_source_v3/raw_final_v3/F01_EnclosedGallery_PrintedSignsVisualOnly_NearFarSameSource.glb', 'art/owner_enclosed_room_wall_source_v3/raw_final_v3/F02_EnclosedGallery_OpaqueNeutralWallStructure_NearFarSameSource.glb', 'art/owner_enclosed_room_wall_source_v3/raw_final_v3/F02_EnclosedGallery_PrintedSignsVisualOnly_NearFarSameSource.glb', 'art/owner_enclosed_room_wall_source_v3/raw_final_v3/F03_EnclosedGallery_OpaqueNeutralWallStructure_NearFarSameSource.glb', 'art/owner_enclosed_room_wall_source_v3/raw_final_v3/F03_EnclosedGallery_PrintedSignsVisualOnly_NearFarSameSource.glb', 'art/owner_enclosed_room_wall_source_v3/raw_final_v3/F04_EnclosedGallery_OpaqueNeutralWallStructure_NearFarSameSource.glb', 'art/owner_enclosed_room_wall_source_v3/raw_final_v3/F04_EnclosedGallery_PrintedSignsVisualOnly_NearFarSameSource.glb', 'art/owner_enclosed_room_wall_source_v3/raw_final_v3/F05_EnclosedGallery_OpaqueNeutralWallStructure_NearFarSameSource.glb', 'art/owner_enclosed_room_wall_source_v3/raw_final_v3/F05_EnclosedGallery_PrintedSignsVisualOnly_NearFarSameSource.glb', 'art/visitor_native_roster_source_v1/ACTUAL_FREE_NATIVE_VISITOR_ROSTER_SOURCE_ONLY.json', 'art/visitor_native_roster_source_v1/NATIVE_VISITOR_ROSTER_36_INERT_DESCRIPTION_DATA_TEST_ONLY.rbxmx', 'art/visitor_native_roster_source_v1/OFFICIAL_FREE_BUNDLE_REFERENCE_PREVIEW_RECEIPTS.json', 'art/visitor_native_roster_source_v1/OFFICIAL_PUBLIC_NATIVE_ROSTER_CATALOG_RECEIPTS.json', 'src/overhaul_world/VisitorNativeRosterAdmission.luau', 'src/overhaul_world/VisitorNativeRosterSourceData.luau', 'tests/fixtures/owner_private_mvp/ACTUAL_CANONICAL_STARTER_CORE_27_PUBLIC_74_SOURCE_REQUIREMENTS.json', 'tests/fixtures/owner_private_mvp/ACTUAL_MVP_STARTER_LOOP_SYNTHETIC_AUTHORITY_TEST_RECEIPT.json', 'tests/fixtures/owner_private_mvp/ACTUAL_NARROW_SYNTHETIC_NATIVE_TEST_DRIVER_FULL_PARITY_RECEIPT.json', 'tests/fixtures/owner_private_mvp/OwnerMVPNarrowSyntheticAuthority.luau', 'tests/fixtures/owner_private_mvp/OwnerMVPStarterLoopSyntheticFixture.luau', 'tests/fixtures/owner_private_mvp/README.md', 'tests/test_v12_enclosed_wall_source_only.py', 'tests/test_v12_native_visitor_roster_admission.luau', 'tests/test_v12_private_mvp_narrow_parity.luau', 'tests/test_v12_private_mvp_starter_loop.luau')
EXACT_ADDED_SOURCE = ('src/overhaul_world/VisitorNativeRosterAdmission.luau', 'src/overhaul_world/VisitorNativeRosterSourceData.luau')
EXACT_ADDED_ART = ('art/owner_enclosed_room_wall_source_v3/ACTUAL_ENCLOSED_ROOM_V3_GROUPED_REVIEW_RECEIPT.json', 'art/owner_enclosed_room_wall_source_v3/ACTUAL_FINAL_SOURCE_BOUND_V3_EXTENDED_CANONICAL_ACCEPTANCE_PROOF.json', 'art/owner_enclosed_room_wall_source_v3/ACTUAL_FINAL_SOURCE_BOUND_WALL_V3_CANONICAL_DORMANT_POLICY_BFS_PROOF.json', 'art/owner_enclosed_room_wall_source_v3/ACTUAL_FINAL_V3_ELEVEN_REVISED_HISTORICAL_DECOR_SOURCE_CLEARANCE_QA.json', 'art/owner_enclosed_room_wall_source_v3/ACTUAL_FINAL_V3_NEW_WALL_DECLARED_SAFE_SCOPE_SCHEMA_QA.json', 'art/owner_enclosed_room_wall_source_v3/INDEPENDENT_ENCLOSED_V3_ACTUAL_BOTH_LIFT_TIERS_DOCK_PROOF.json', 'art/owner_enclosed_room_wall_source_v3/INDEPENDENT_ENCLOSED_V3_ALL95_ACTUAL_GRAPH_AND_TILE_PROOF.json', 'art/owner_enclosed_room_wall_source_v3/INDEPENDENT_FINAL_V3_ELEVEN_RELOCATED_HISTORICAL_WITNESS_ACTUAL_CLEARANCE_PROOF.json', 'art/owner_enclosed_room_wall_source_v3/INDEPENDENT_FINAL_V3_ENCLOSED_ROOM_WALL_NEUTRAL_SEAT_AND_WET_DELTA_PROOF.json', 'art/owner_enclosed_room_wall_source_v3/INDEPENDENT_FINAL_V3_NEW_RAW_EXACT_SOURCE_TRIANGLE_UV_MATERIAL_PRIVACY_PROOF.json', 'art/owner_enclosed_room_wall_source_v3/INDEPENDENT_FINAL_V3_WALL_HISTORICAL_GEOMETRY_PARTITION_QA.json', 'art/owner_enclosed_room_wall_source_v3/OWNER_ENCLOSED_ROOMS_FINAL_V3_NEW_RAW_SOURCE_EXPORT_AND_ROUNDTRIP_PROOF.json', 'art/owner_enclosed_room_wall_source_v3/OWNER_ENCLOSED_ROOMS_ORIGINAL_SIGNAGE_ATLAS_BINDINGS.json', 'art/owner_enclosed_room_wall_source_v3/OWNER_ENCLOSED_ROOM_PARTITION_MEASURED_PLAN_V3.json', 'art/owner_enclosed_room_wall_source_v3/OWNER_ENCLOSED_WALL_V3_FINAL_ACTUAL_HISTORICAL_WITNESS_RELOCATION_PROOF.json', 'art/owner_enclosed_room_wall_source_v3/OWNER_FULL_HEIGHT_ROOM_WALL_V3_FINAL_ACTUAL_WITNESS_DORMANT_POLICY_PROPOSAL.json', 'art/owner_enclosed_room_wall_source_v3/OWNER_TIDELIGHT_FULL_HEIGHT_ENCLOSED_ROOMS_FINAL_V3_ACTUAL_BINDINGS.json', 'art/owner_enclosed_room_wall_source_v3/PORTABLE_EXACT_WALL_SOURCE_MANIFEST.json', 'art/owner_enclosed_room_wall_source_v3/README.md', 'art/owner_enclosed_room_wall_source_v3/raw_final_v3/F01_EnclosedGallery_OpaqueNeutralWallStructure_NearFarSameSource.glb', 'art/owner_enclosed_room_wall_source_v3/raw_final_v3/F01_EnclosedGallery_PrintedSignsVisualOnly_NearFarSameSource.glb', 'art/owner_enclosed_room_wall_source_v3/raw_final_v3/F02_EnclosedGallery_OpaqueNeutralWallStructure_NearFarSameSource.glb', 'art/owner_enclosed_room_wall_source_v3/raw_final_v3/F02_EnclosedGallery_PrintedSignsVisualOnly_NearFarSameSource.glb', 'art/owner_enclosed_room_wall_source_v3/raw_final_v3/F03_EnclosedGallery_OpaqueNeutralWallStructure_NearFarSameSource.glb', 'art/owner_enclosed_room_wall_source_v3/raw_final_v3/F03_EnclosedGallery_PrintedSignsVisualOnly_NearFarSameSource.glb', 'art/owner_enclosed_room_wall_source_v3/raw_final_v3/F04_EnclosedGallery_OpaqueNeutralWallStructure_NearFarSameSource.glb', 'art/owner_enclosed_room_wall_source_v3/raw_final_v3/F04_EnclosedGallery_PrintedSignsVisualOnly_NearFarSameSource.glb', 'art/owner_enclosed_room_wall_source_v3/raw_final_v3/F05_EnclosedGallery_OpaqueNeutralWallStructure_NearFarSameSource.glb', 'art/owner_enclosed_room_wall_source_v3/raw_final_v3/F05_EnclosedGallery_PrintedSignsVisualOnly_NearFarSameSource.glb', 'art/visitor_native_roster_source_v1/ACTUAL_FREE_NATIVE_VISITOR_ROSTER_SOURCE_ONLY.json', 'art/visitor_native_roster_source_v1/NATIVE_VISITOR_ROSTER_36_INERT_DESCRIPTION_DATA_TEST_ONLY.rbxmx', 'art/visitor_native_roster_source_v1/OFFICIAL_FREE_BUNDLE_REFERENCE_PREVIEW_RECEIPTS.json', 'art/visitor_native_roster_source_v1/OFFICIAL_PUBLIC_NATIVE_ROSTER_CATALOG_RECEIPTS.json')
EXACT_ADDED_ASSET = ()
HISTORICAL_NEW_SOURCE = harbor.NEW_SOURCE
NEW_SOURCE = frozenset(benign.NEW_SOURCE) | frozenset(EXACT_ADDED_SOURCE)
NEW_ART = frozenset(benign.NEW_ART) | frozenset(EXACT_ADDED_ART)
NEW_ASSET = frozenset(benign.NEW_ASSET) | frozenset(EXACT_ADDED_ASSET)


def read_successor(root):
    assert root.is_absolute() and root.resolve() == root
    for path, expected in ((OLD_HELPER, OLD_HELPER_SHA),
                           (benign.OLD_HELPER, benign.OLD_HELPER_SHA),
                           (fish.OLD_HELPER, fish.OLD_HELPER_SHA),
                           (modular.OLD_HELPER, modular.OLD_HELPER_SHA),
                           (blue.OLD_HELPER, blue.OLD_HELPER_SHA),
                           (pdf.OLD_HELPER, pdf.OLD_HELPER_SHA),
                           (integration.OLD_HELPER, integration.OLD_HELPER_SHA),
                           ("tests/helpers/loop_successor.py", "f4cdf17020482c40b5060fec166cfe3d886472d644fa45f14f971de03caf6ddd"),
                           ("tests/helpers/objective_successor.py", "1a30ac04ef6f6ac2c3873634bf9bee341b694b6ec239b5b63502452a236973c5"),
                           ("tests/helpers/harbor_successor.py", "9d167b2c72f11f44da84e8dee04c468f6b7c2da97d3e4538d97a27d290b781a6"),
                           (economy.OLD_HELPER, "d284fbf44baf2c8ddfdb52dbd9e0e324f7e73231df59c934ad77c66a7a9e1cbb"),
                           (perf.OLD_HELPER, perf.OLD_HELPER_SHA),
                           (RUNTIME_HELPER, perf.prior.OLD_HELPER_SHA)):
        assert measured(read_file(root, path))[0] == expected, path
    stages = [(LEDGER, LEDGER_SHA, SOURCE_TREE_SHA256, BASE_COMMIT),
              (benign.LEDGER, benign.LEDGER_SHA, benign.SOURCE_TREE_SHA256, benign.BASE_COMMIT),
              (fish.LEDGER, fish.LEDGER_SHA, fish.SOURCE_TREE_SHA256, fish.BASE_COMMIT),
              (modular.LEDGER, modular.LEDGER_SHA, modular.SOURCE_TREE_SHA256, modular.BASE_COMMIT),
              (blue.LEDGER, blue.LEDGER_SHA, blue.SOURCE_TREE_SHA256, blue.BASE_COMMIT),
              (pdf.LEDGER, pdf.LEDGER_SHA, pdf.SOURCE_TREE_SHA256, pdf.BASE_COMMIT),
              (integration.LEDGER, integration.LEDGER_SHA, integration.SOURCE_TREE_SHA256, integration.BASE_COMMIT),
              (economy.LEDGER, economy.LEDGER_SHA, economy.SOURCE_TREE_SHA256, "dc82642fef70df5c87a2b3e2e5b96c411d7ffc65"),
              (loop.LEDGER, loop.LEDGER_SHA, loop.SOURCE_TREE_SHA256, "697fd49a1547172666334395d64dedbc643f0a00"),
              (objective.LEDGER, objective.LEDGER_SHA, objective.SOURCE_TREE_SHA256, "10167859b20d4cc3e277ecb12a1fc6b07cc7d395"),
              (harbor.LEDGER, harbor.LEDGER_SHA, harbor.SOURCE_TREE_SHA256, "2d67d107ccc1c981c50a3adbdb32907e1d63e4c0"),
              (perf.LEDGER, perf.LEDGER_SHA, perf.SOURCE_TREE_SHA256, perf.BASE_COMMIT),
              (perf.prior.LEDGER, perf.prior.LEDGER_SHA, perf.prior.SOURCE_TREE_SHA256, perf.prior.BASE_COMMIT),
              (RUNTIME_LEDGER, perf.prior.PREVIOUS_SHA, perf.prior.old.SOURCE_TREE_SHA256, perf.prior.old.BASE_COMMIT)]
    accumulated = {}
    tree = {p.relative_to(root).as_posix(): measured(read_file(root, p.relative_to(root).as_posix()))
            for p in (root/"src").rglob("*") if p.is_file()}
    for index, (path, digest, expected, commit) in enumerate(stages):
        blob = read_file(root, path)
        assert measured(blob)[0] == digest, path
        doc = json.loads(blob)
        assert doc["BaseCommit"] == commit
        if index < 13:
            assert doc["PreviousLedgerSHA256"] == stages[index+1][1]
            assert doc["BaseSourceTreeSHA256"] == stages[index+1][2]
            assert doc["CurrentSourceTreeSHA256"] == expected
        else:
            assert doc["SourceTreeSHA256"] == expected
        if index <= 11:
            assert doc["SourceOnly"] is True and doc["NativeStudioVerified"] is False
        assert len(tree) == (CURRENT_SOURCE_COUNT if index == 0 else 202 if index == 1 else 197 if index == 2 else 196 if index == 3 else 174 if index <= 10 else 171), path
        h = hashlib.sha256()
        for name, (sha, _) in sorted(tree.items()):
            h.update(name.encode()+b"\0"+sha.encode()+b"\n")
        assert h.hexdigest() == expected, path
        rows = perf.parse_rows(doc)
        if index == 0:
            assert doc["ReviewedRemoteHead"] == REVIEWED_REMOTE_HEAD
            assert tuple(rows) == APPROVED_FILES and len(rows) == len(APPROVED_FILES)
            assert APPROVED_FILES == tuple(sorted(set(APPROVED_FILES)))
            assert tuple(name for name,row in rows.items() if row["BaseSHA256"] is None) == EXACT_ADDED_FILES
            assert tuple(name for name in EXACT_ADDED_FILES if name.startswith("src/")) == EXACT_ADDED_SOURCE
            assert tuple(name for name in EXACT_ADDED_FILES if name.startswith("art/")) == EXACT_ADDED_ART
            assert tuple(name for name in EXACT_ADDED_FILES if name.startswith("assets/")) == EXACT_ADDED_ASSET
            for name, row in rows.items():
                assert set(row) == {"Path", "BaseSHA256", "BaseBytes", "SHA256", "Bytes"}, name
                assert type(row["Bytes"]) is int and row["Bytes"] >= 0
                assert row["BaseBytes"] is None or (type(row["BaseBytes"]) is int and row["BaseBytes"] >= 0)
                assert len(row["SHA256"]) == 64 and all(c in "0123456789abcdef" for c in row["SHA256"])
                assert row["BaseSHA256"] is None or (len(row["BaseSHA256"]) == 64 and all(c in "0123456789abcdef" for c in row["BaseSHA256"]))
        if index == 1:
            assert doc["ReviewedRemoteHead"] == benign.REVIEWED_REMOTE_HEAD
            assert tuple(rows) == benign.APPROVED_FILES and len(rows) == len(benign.APPROVED_FILES)
            assert benign.APPROVED_FILES == tuple(sorted(set(benign.APPROVED_FILES)))
            assert tuple(name for name,row in rows.items() if row["BaseSHA256"] is None) == benign.EXACT_ADDED_FILES
            assert tuple(name for name in benign.EXACT_ADDED_FILES if name.startswith("src/")) == benign.EXACT_ADDED_SOURCE
            assert tuple(name for name in benign.EXACT_ADDED_FILES if name.startswith("art/")) == benign.EXACT_ADDED_ART
            assert tuple(name for name in benign.EXACT_ADDED_FILES if name.startswith("assets/")) == benign.EXACT_ADDED_ASSET
            for name, row in rows.items():
                assert set(row) == {"Path", "BaseSHA256", "BaseBytes", "SHA256", "Bytes"}, name
                assert type(row["Bytes"]) is int and row["Bytes"] >= 0
                assert row["BaseBytes"] is None or (type(row["BaseBytes"]) is int and row["BaseBytes"] >= 0)
                assert len(row["SHA256"]) == 64 and all(c in "0123456789abcdef" for c in row["SHA256"])
                assert row["BaseSHA256"] is None or (len(row["BaseSHA256"]) == 64 and all(c in "0123456789abcdef" for c in row["BaseSHA256"]))
        if index == 2:
            assert doc["ReviewedRemoteHead"] == fish.REVIEWED_REMOTE_HEAD
            assert tuple(rows) == fish.APPROVED_FILES
            assert tuple(name for name,row in rows.items() if row["BaseSHA256"] is None) == fish.EXACT_ADDED_FILES
            for name, row in rows.items():
                assert set(row) == {"Path", "BaseSHA256", "BaseBytes", "SHA256", "Bytes"}, name
                assert type(row["Bytes"]) is int and row["Bytes"] >= 0
                assert row["BaseBytes"] is None or (type(row["BaseBytes"]) is int and row["BaseBytes"] >= 0)
                assert len(row["SHA256"]) == 64 and all(c in "0123456789abcdef" for c in row["SHA256"])
                assert row["BaseSHA256"] is None or (len(row["BaseSHA256"]) == 64 and all(c in "0123456789abcdef" for c in row["BaseSHA256"]))
        if index == 3:
            assert doc["ReviewedRemoteHead"] == modular.REVIEWED_REMOTE_HEAD
            assert tuple(rows) == modular.APPROVED_FILES
            assert tuple(name for name,row in rows.items() if row["BaseSHA256"] is None) == modular.EXACT_ADDED_FILES
            for name,row in rows.items():
                assert set(row) == {"Path", "BaseSHA256", "BaseBytes", "SHA256", "Bytes"}, name
                assert type(row["Bytes"]) is int and row["Bytes"] >= 0
                assert row["BaseBytes"] is None or (type(row["BaseBytes"]) is int and row["BaseBytes"] >= 0)
                assert len(row["SHA256"]) == 64 and all(c in "0123456789abcdef" for c in row["SHA256"])
                assert row["BaseSHA256"] is None or (len(row["BaseSHA256"]) == 64 and all(c in "0123456789abcdef" for c in row["BaseSHA256"]))
        if index in (4, 5, 6):
            stage = blue if index == 4 else pdf if index == 5 else integration
            assert doc["ReviewedRemoteHead"] == stage.REVIEWED_REMOTE_HEAD
            assert tuple(rows) == stage.APPROVED_FILES and len(rows) == len(stage.APPROVED_FILES)
            assert stage.APPROVED_FILES == tuple(sorted(set(stage.APPROVED_FILES)))
            for name, row in rows.items():
                assert set(row) == {"Path", "BaseSHA256", "BaseBytes", "SHA256", "Bytes"}, name
                assert type(row["Bytes"]) is int and row["Bytes"] >= 0
                assert row["BaseBytes"] is None or (type(row["BaseBytes"]) is int and row["BaseBytes"] >= 0)
                assert len(row["SHA256"]) == 64 and all(c in "0123456789abcdef" for c in row["SHA256"])
                assert row["BaseSHA256"] is None or (len(row["BaseSHA256"]) == 64 and all(c in "0123456789abcdef" for c in row["BaseSHA256"]))
        if index == 7:
            assert list(rows) == sorted(rows) and len(rows) == 29
            assert all(row["BaseSHA256"] is not None for row in rows.values())
        if index == 8:
            assert list(rows) == sorted(rows) and len(rows) == 25
            assert all(r["BaseSHA256"] is not None or n.startswith("tests/test_") for n, r in rows.items())
        if index == 9:
            assert list(rows) == sorted(rows) and len(rows) == 8
            assert all(row["BaseSHA256"] is not None for row in rows.values())
        if index == 10:
            assert list(rows) == sorted(rows)
            assert {n for n,r in rows.items() if n.startswith("src/") and r["BaseSHA256"] is None} == HISTORICAL_NEW_SOURCE
        for name, row in rows.items():
            post = measured(read_file(root, name))
            assert predecessor(accumulated, name, *post) == (row["SHA256"], row["Bytes"]), name
            base = row["BaseSHA256"], row["BaseBytes"]
            assert base[0] != row["SHA256"] and (base[0] is None) == (base[1] is None)
            if name.startswith("src/"):
                assert tree[name] == (row["SHA256"], row["Bytes"])
                if base[0] is None:
                    assert (index == 0 and name in EXACT_ADDED_SOURCE) or (index == 1 and name in benign.EXACT_ADDED_SOURCE) or (index == 2 and name in fish.EXACT_ADDED_SOURCE) or (index == 3 and name in modular.EXACT_ADDED_SOURCE) or (index == 5 and name in pdf.APPROVED_FILES) or (index == 10 and name in HISTORICAL_NEW_SOURCE)
                    del tree[name]
                else:
                    tree[name] = base
        accumulated = perf.compose(root, accumulated, rows)
    return accumulated
