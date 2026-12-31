"""Strict byte-linked nonmodel successor; keep every historic ledger and helper pinned.

The reviewed allowlist and newest ledger digest are immutable trust anchors.
The actual source tree is verified from live bytes, then each exact
historical source tree is reconstructed in order without needing git/network.
"""
import hashlib
import json
from . import owner_private_playtest_successor as private_stage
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
BASE_COMMIT = "dfc894fa6bbfcaff68958b5cb747b22d36459637"
REVIEWED_REMOTE_HEAD = BASE_COMMIT
PREVIOUS_LEDGER = private_stage.LEDGER
PREVIOUS_SHA = private_stage.LEDGER_SHA
OLD_HELPER = "tests/helpers/owner_private_playtest_successor.py"
OLD_HELPER_SHA = "47df8659bbd39b598aaeeb9542588f678f4d592b107ca41ca0adbd5fd37cfa18"
RUNTIME_LEDGER, RUNTIME_HELPER = perf.RUNTIME_LEDGER, perf.RUNTIME_HELPER
LEDGER = "docs/overhaul/V12_OWNER_ROUNDED_ENTRY_MIREMAW_SOURCE_SUCCESSOR.json"
LEDGER_SHA = '1e6ebd4dfd3ebae5cd8d4a47aa1f5b049ed3d5b300136031b9b770c42589f8b2'
SOURCE_TREE_SHA256 = '409ee32623f796afd8a00b03694aec2217d46d9b45ffd9a1913691b3887e31b7'
CURRENT_SOURCE_COUNT = 204
APPROVED_FILES = ('art/ocean_miremaw_optional_visual_motion_source/EXACT_MIREMAW_OPTIONAL_VISUAL_MOTION_APPEND_PATCH.json', 'art/ocean_miremaw_optional_visual_motion_source/PORTABLE_MIREMAW_OPTIONAL_IDLE_GLIDE_SOURCE_MANIFEST.json', 'art/ocean_miremaw_optional_visual_motion_source/README.md', 'art/ocean_miremaw_optional_visual_motion_source/apply_exact_visual_motion_append_patch.py', 'art/ocean_miremaw_optional_visual_motion_source/build_and_verify_idle_glide.py', 'art/ocean_miremaw_optional_visual_motion_source/fresh_blender_motion_reader.py', 'art/ocean_miremaw_optional_visual_motion_source/reports/ACTUAL_FRESH_BLENDER_MIREMAW_OPTIONAL_MOTION_PARITY.json', 'art/ocean_miremaw_optional_visual_motion_source/reports/ACTUAL_MIREMAW_OPTIONAL_VISUAL_IDLE_GLIDE_PROOF.json', 'art/ocean_miremaw_optional_visual_motion_source/verify_fresh_blender_points.py', 'art/owner_historical_public_entry_source_v1/ACTUAL_CANONICAL_PUBLIC_ENTRY_RIGHTS_AND_EVIDENCE_NEGATIVES.json', 'art/owner_historical_public_entry_source_v1/ACTUAL_ENTRY_HEADER_V3_EXACT_PREVIOUS_RAW_DELTA_AND_FULL_F01_HEIGHT_OVERLAP_PROOF.json', 'art/owner_historical_public_entry_source_v1/ACTUAL_F01_HISTORICAL_ENTRY_FRESH_IMPORT_NEUTRAL_FOOTING_AND_PAID_FINISH_PROOF.json', 'art/owner_historical_public_entry_source_v1/ACTUAL_HISTORICAL_ENTRY_THREE_ROLE_DERIVED_RAW_GEOMETRY_AND_ROUTE_CANDIDATE.json', 'art/owner_historical_public_entry_source_v1/ACTUAL_HISTORICAL_PUBLIC_ENTRY_DORMANT_CANONICAL_BFS_AND_RIGHTS_ACCEPTANCE.json', 'art/owner_historical_public_entry_source_v1/DORMANT_F01_ENTRY_HISTORICAL_THRESHOLD_SIDE_RESERVATION_CANDIDATE.json', 'art/owner_historical_public_entry_source_v1/EXACT_PRIVATE_NATIVE_ENTRY_IMPORT_COMMISSIONING_HANDOFF.json', 'art/owner_historical_public_entry_source_v1/HISTORICAL_PUBLIC_ENTRY_THREE_ROLE_DORMANT_RIGHTS_CANDIDATE.json', 'art/owner_historical_public_entry_source_v1/INDEPENDENT_FINAL_V3_ENTRY_FULL_HEIGHT_ACTUAL_SOURCE_CLEARANCE_PROOF.json', 'art/owner_historical_public_entry_source_v1/INDEPENDENT_FUTURE_HISTORICAL_ENTRY_THREE_ROLE_RAW_FOOTING_RIGHTS_GATE.json', 'art/owner_historical_public_entry_source_v1/PORTABLE_EXACT_HISTORICAL_PUBLIC_ENTRY_SOURCE_MANIFEST.json', 'art/owner_historical_public_entry_source_v1/README_ACTUAL_PUBLIC_ENTRY_SOURCE_ONLY.md', 'art/owner_historical_public_entry_source_v1/raw/HistoricalEntry_Frame_F01_ParkedOpen_SharedNearLOD1.glb', 'art/owner_historical_public_entry_source_v1/raw/HistoricalEntry_LeftDoorLeaf_F01_ParkedOpen_SharedNearLOD1.glb', 'art/owner_historical_public_entry_source_v1/raw/HistoricalEntry_RightDoorLeaf_F01_ParkedOpen_SharedNearLOD1.glb', 'art/tidelight_rounded_public_campus_source_v3/ACTUAL_ROUNDED_FINAL_GROUPED_VISUAL_REVIEW_RECEIPT.json', 'art/tidelight_rounded_public_campus_source_v3/ACTUAL_ROUNDED_RETAINED_VISUAL_RAW_AND_STATIONARY_BASE_QUALIFICATION.json', 'art/tidelight_rounded_public_campus_source_v3/ACTUAL_ROUNDED_VISUAL_CAP_SOURCE_AND_RAW_PROOF.json', 'art/tidelight_rounded_public_campus_source_v3/COASTAL_NATURAL_SRGB_PALETTE.json', 'art/tidelight_rounded_public_campus_source_v3/INDEPENDENT_ACTUAL_ROUNDED_RADIAL_PUBLIC_SOURCE_GEOMETRY_QA.json', 'art/tidelight_rounded_public_campus_source_v3/INDEPENDENT_ROUNDED_ACTUAL_DIRECT_RAW_GEOMETRY_AND_CAP_PARENT_TOP_PARITY_PROOF.json', 'art/tidelight_rounded_public_campus_source_v3/INDEPENDENT_ROUNDED_V2_TERRAIN_PROTECTED_NOTCH_PROPOSAL.json', 'art/tidelight_rounded_public_campus_source_v3/INDEPENDENT_ROUNDED_V3_ACTUAL_COAST_AND_OLD_UNDERWATER_PROOF.json', 'art/tidelight_rounded_public_campus_source_v3/INDEPENDENT_ROUNDED_V3_ACTUAL_OWNER_AND_BOTH_REFUGE_SEAM_PROOF.json', 'art/tidelight_rounded_public_campus_source_v3/OWNER_ROUNDED_RADIAL_MINIMUM_PLAYABLE_ACTUAL_SOURCE_MANIFEST.json', 'art/tidelight_rounded_public_campus_source_v3/OWNER_ROUNDED_RADIAL_MINIMUM_PLAYABLE_MEASURED_SITE_PLAN_V3.json', 'art/tidelight_rounded_public_campus_source_v3/PORTABLE_EXACT_ROUNDED_SOURCE_ART_WHITELIST.json', 'art/tidelight_rounded_public_campus_source_v3/PORTABLE_ROUNDED_CAMPUS_FINAL_SOURCE_QUALIFICATION_AND_OLD_RAW_REFS.json', 'art/tidelight_rounded_public_campus_source_v3/README.md', 'art/tidelight_rounded_public_campus_source_v3/ROUNDED_CAMPUS_ACTUAL_NONCOLLISION_VISUAL_PAVING_CAPS.glb', 'art/tidelight_rounded_public_campus_source_v3/ROUNDED_CAMPUS_ACTUAL_NONCOLLISION_VISUAL_PAVING_CAPS_MANIFEST.json', 'art/tidelight_rounded_public_campus_source_v3/raw_actual/RoundedCampus_ActualHarborNeutralAboveWaterSupport.glb', 'art/tidelight_rounded_public_campus_source_v3/raw_actual/RoundedCampus_ActualNeutralPublicPavingAndRoadSupport.glb', 'art/tidelight_rounded_public_campus_source_v3/raw_actual/RoundedCampus_ActualRetainedStationaryMerchantAndShopVisualSource.glb', 'art/tidelight_rounded_public_campus_source_v3/raw_actual/RoundedCampus_ActualUnchangedHarborDockVisualSource.glb', 'art/tidelight_rounded_public_campus_source_v3/raw_actual/RoundedCampus_ActualVisualMarkingsOnly.glb', 'art/tidelight_rounded_public_campus_source_v3/raw_actual/RoundedIsland_ActualDryLandPhysicalAndVisual.glb', 'tests/test_v12_audio_selection.py', 'tests/test_v12_handoff_provenance.py', 'tests/test_v12_historical_public_entry_source_only.py', 'tests/test_v12_miremaw_optional_cosmetic_motion_source.py', 'tests/test_v12_rounded_public_campus_source_only.py', 'tests/test_v12_ui_selection.py')
EXACT_ADDED_FILES = ('art/ocean_miremaw_optional_visual_motion_source/EXACT_MIREMAW_OPTIONAL_VISUAL_MOTION_APPEND_PATCH.json', 'art/ocean_miremaw_optional_visual_motion_source/PORTABLE_MIREMAW_OPTIONAL_IDLE_GLIDE_SOURCE_MANIFEST.json', 'art/ocean_miremaw_optional_visual_motion_source/README.md', 'art/ocean_miremaw_optional_visual_motion_source/apply_exact_visual_motion_append_patch.py', 'art/ocean_miremaw_optional_visual_motion_source/build_and_verify_idle_glide.py', 'art/ocean_miremaw_optional_visual_motion_source/fresh_blender_motion_reader.py', 'art/ocean_miremaw_optional_visual_motion_source/reports/ACTUAL_FRESH_BLENDER_MIREMAW_OPTIONAL_MOTION_PARITY.json', 'art/ocean_miremaw_optional_visual_motion_source/reports/ACTUAL_MIREMAW_OPTIONAL_VISUAL_IDLE_GLIDE_PROOF.json', 'art/ocean_miremaw_optional_visual_motion_source/verify_fresh_blender_points.py', 'art/owner_historical_public_entry_source_v1/ACTUAL_CANONICAL_PUBLIC_ENTRY_RIGHTS_AND_EVIDENCE_NEGATIVES.json', 'art/owner_historical_public_entry_source_v1/ACTUAL_ENTRY_HEADER_V3_EXACT_PREVIOUS_RAW_DELTA_AND_FULL_F01_HEIGHT_OVERLAP_PROOF.json', 'art/owner_historical_public_entry_source_v1/ACTUAL_F01_HISTORICAL_ENTRY_FRESH_IMPORT_NEUTRAL_FOOTING_AND_PAID_FINISH_PROOF.json', 'art/owner_historical_public_entry_source_v1/ACTUAL_HISTORICAL_ENTRY_THREE_ROLE_DERIVED_RAW_GEOMETRY_AND_ROUTE_CANDIDATE.json', 'art/owner_historical_public_entry_source_v1/ACTUAL_HISTORICAL_PUBLIC_ENTRY_DORMANT_CANONICAL_BFS_AND_RIGHTS_ACCEPTANCE.json', 'art/owner_historical_public_entry_source_v1/DORMANT_F01_ENTRY_HISTORICAL_THRESHOLD_SIDE_RESERVATION_CANDIDATE.json', 'art/owner_historical_public_entry_source_v1/EXACT_PRIVATE_NATIVE_ENTRY_IMPORT_COMMISSIONING_HANDOFF.json', 'art/owner_historical_public_entry_source_v1/HISTORICAL_PUBLIC_ENTRY_THREE_ROLE_DORMANT_RIGHTS_CANDIDATE.json', 'art/owner_historical_public_entry_source_v1/INDEPENDENT_FINAL_V3_ENTRY_FULL_HEIGHT_ACTUAL_SOURCE_CLEARANCE_PROOF.json', 'art/owner_historical_public_entry_source_v1/INDEPENDENT_FUTURE_HISTORICAL_ENTRY_THREE_ROLE_RAW_FOOTING_RIGHTS_GATE.json', 'art/owner_historical_public_entry_source_v1/PORTABLE_EXACT_HISTORICAL_PUBLIC_ENTRY_SOURCE_MANIFEST.json', 'art/owner_historical_public_entry_source_v1/README_ACTUAL_PUBLIC_ENTRY_SOURCE_ONLY.md', 'art/owner_historical_public_entry_source_v1/raw/HistoricalEntry_Frame_F01_ParkedOpen_SharedNearLOD1.glb', 'art/owner_historical_public_entry_source_v1/raw/HistoricalEntry_LeftDoorLeaf_F01_ParkedOpen_SharedNearLOD1.glb', 'art/owner_historical_public_entry_source_v1/raw/HistoricalEntry_RightDoorLeaf_F01_ParkedOpen_SharedNearLOD1.glb', 'art/tidelight_rounded_public_campus_source_v3/ACTUAL_ROUNDED_FINAL_GROUPED_VISUAL_REVIEW_RECEIPT.json', 'art/tidelight_rounded_public_campus_source_v3/ACTUAL_ROUNDED_RETAINED_VISUAL_RAW_AND_STATIONARY_BASE_QUALIFICATION.json', 'art/tidelight_rounded_public_campus_source_v3/ACTUAL_ROUNDED_VISUAL_CAP_SOURCE_AND_RAW_PROOF.json', 'art/tidelight_rounded_public_campus_source_v3/COASTAL_NATURAL_SRGB_PALETTE.json', 'art/tidelight_rounded_public_campus_source_v3/INDEPENDENT_ACTUAL_ROUNDED_RADIAL_PUBLIC_SOURCE_GEOMETRY_QA.json', 'art/tidelight_rounded_public_campus_source_v3/INDEPENDENT_ROUNDED_ACTUAL_DIRECT_RAW_GEOMETRY_AND_CAP_PARENT_TOP_PARITY_PROOF.json', 'art/tidelight_rounded_public_campus_source_v3/INDEPENDENT_ROUNDED_V2_TERRAIN_PROTECTED_NOTCH_PROPOSAL.json', 'art/tidelight_rounded_public_campus_source_v3/INDEPENDENT_ROUNDED_V3_ACTUAL_COAST_AND_OLD_UNDERWATER_PROOF.json', 'art/tidelight_rounded_public_campus_source_v3/INDEPENDENT_ROUNDED_V3_ACTUAL_OWNER_AND_BOTH_REFUGE_SEAM_PROOF.json', 'art/tidelight_rounded_public_campus_source_v3/OWNER_ROUNDED_RADIAL_MINIMUM_PLAYABLE_ACTUAL_SOURCE_MANIFEST.json', 'art/tidelight_rounded_public_campus_source_v3/OWNER_ROUNDED_RADIAL_MINIMUM_PLAYABLE_MEASURED_SITE_PLAN_V3.json', 'art/tidelight_rounded_public_campus_source_v3/PORTABLE_EXACT_ROUNDED_SOURCE_ART_WHITELIST.json', 'art/tidelight_rounded_public_campus_source_v3/PORTABLE_ROUNDED_CAMPUS_FINAL_SOURCE_QUALIFICATION_AND_OLD_RAW_REFS.json', 'art/tidelight_rounded_public_campus_source_v3/README.md', 'art/tidelight_rounded_public_campus_source_v3/ROUNDED_CAMPUS_ACTUAL_NONCOLLISION_VISUAL_PAVING_CAPS.glb', 'art/tidelight_rounded_public_campus_source_v3/ROUNDED_CAMPUS_ACTUAL_NONCOLLISION_VISUAL_PAVING_CAPS_MANIFEST.json', 'art/tidelight_rounded_public_campus_source_v3/raw_actual/RoundedCampus_ActualHarborNeutralAboveWaterSupport.glb', 'art/tidelight_rounded_public_campus_source_v3/raw_actual/RoundedCampus_ActualNeutralPublicPavingAndRoadSupport.glb', 'art/tidelight_rounded_public_campus_source_v3/raw_actual/RoundedCampus_ActualRetainedStationaryMerchantAndShopVisualSource.glb', 'art/tidelight_rounded_public_campus_source_v3/raw_actual/RoundedCampus_ActualUnchangedHarborDockVisualSource.glb', 'art/tidelight_rounded_public_campus_source_v3/raw_actual/RoundedCampus_ActualVisualMarkingsOnly.glb', 'art/tidelight_rounded_public_campus_source_v3/raw_actual/RoundedIsland_ActualDryLandPhysicalAndVisual.glb', 'tests/test_v12_historical_public_entry_source_only.py', 'tests/test_v12_miremaw_optional_cosmetic_motion_source.py', 'tests/test_v12_rounded_public_campus_source_only.py')
EXACT_ADDED_SOURCE = ()
EXACT_ADDED_ART = ('art/ocean_miremaw_optional_visual_motion_source/EXACT_MIREMAW_OPTIONAL_VISUAL_MOTION_APPEND_PATCH.json', 'art/ocean_miremaw_optional_visual_motion_source/PORTABLE_MIREMAW_OPTIONAL_IDLE_GLIDE_SOURCE_MANIFEST.json', 'art/ocean_miremaw_optional_visual_motion_source/README.md', 'art/ocean_miremaw_optional_visual_motion_source/apply_exact_visual_motion_append_patch.py', 'art/ocean_miremaw_optional_visual_motion_source/build_and_verify_idle_glide.py', 'art/ocean_miremaw_optional_visual_motion_source/fresh_blender_motion_reader.py', 'art/ocean_miremaw_optional_visual_motion_source/reports/ACTUAL_FRESH_BLENDER_MIREMAW_OPTIONAL_MOTION_PARITY.json', 'art/ocean_miremaw_optional_visual_motion_source/reports/ACTUAL_MIREMAW_OPTIONAL_VISUAL_IDLE_GLIDE_PROOF.json', 'art/ocean_miremaw_optional_visual_motion_source/verify_fresh_blender_points.py', 'art/owner_historical_public_entry_source_v1/ACTUAL_CANONICAL_PUBLIC_ENTRY_RIGHTS_AND_EVIDENCE_NEGATIVES.json', 'art/owner_historical_public_entry_source_v1/ACTUAL_ENTRY_HEADER_V3_EXACT_PREVIOUS_RAW_DELTA_AND_FULL_F01_HEIGHT_OVERLAP_PROOF.json', 'art/owner_historical_public_entry_source_v1/ACTUAL_F01_HISTORICAL_ENTRY_FRESH_IMPORT_NEUTRAL_FOOTING_AND_PAID_FINISH_PROOF.json', 'art/owner_historical_public_entry_source_v1/ACTUAL_HISTORICAL_ENTRY_THREE_ROLE_DERIVED_RAW_GEOMETRY_AND_ROUTE_CANDIDATE.json', 'art/owner_historical_public_entry_source_v1/ACTUAL_HISTORICAL_PUBLIC_ENTRY_DORMANT_CANONICAL_BFS_AND_RIGHTS_ACCEPTANCE.json', 'art/owner_historical_public_entry_source_v1/DORMANT_F01_ENTRY_HISTORICAL_THRESHOLD_SIDE_RESERVATION_CANDIDATE.json', 'art/owner_historical_public_entry_source_v1/EXACT_PRIVATE_NATIVE_ENTRY_IMPORT_COMMISSIONING_HANDOFF.json', 'art/owner_historical_public_entry_source_v1/HISTORICAL_PUBLIC_ENTRY_THREE_ROLE_DORMANT_RIGHTS_CANDIDATE.json', 'art/owner_historical_public_entry_source_v1/INDEPENDENT_FINAL_V3_ENTRY_FULL_HEIGHT_ACTUAL_SOURCE_CLEARANCE_PROOF.json', 'art/owner_historical_public_entry_source_v1/INDEPENDENT_FUTURE_HISTORICAL_ENTRY_THREE_ROLE_RAW_FOOTING_RIGHTS_GATE.json', 'art/owner_historical_public_entry_source_v1/PORTABLE_EXACT_HISTORICAL_PUBLIC_ENTRY_SOURCE_MANIFEST.json', 'art/owner_historical_public_entry_source_v1/README_ACTUAL_PUBLIC_ENTRY_SOURCE_ONLY.md', 'art/owner_historical_public_entry_source_v1/raw/HistoricalEntry_Frame_F01_ParkedOpen_SharedNearLOD1.glb', 'art/owner_historical_public_entry_source_v1/raw/HistoricalEntry_LeftDoorLeaf_F01_ParkedOpen_SharedNearLOD1.glb', 'art/owner_historical_public_entry_source_v1/raw/HistoricalEntry_RightDoorLeaf_F01_ParkedOpen_SharedNearLOD1.glb', 'art/tidelight_rounded_public_campus_source_v3/ACTUAL_ROUNDED_FINAL_GROUPED_VISUAL_REVIEW_RECEIPT.json', 'art/tidelight_rounded_public_campus_source_v3/ACTUAL_ROUNDED_RETAINED_VISUAL_RAW_AND_STATIONARY_BASE_QUALIFICATION.json', 'art/tidelight_rounded_public_campus_source_v3/ACTUAL_ROUNDED_VISUAL_CAP_SOURCE_AND_RAW_PROOF.json', 'art/tidelight_rounded_public_campus_source_v3/COASTAL_NATURAL_SRGB_PALETTE.json', 'art/tidelight_rounded_public_campus_source_v3/INDEPENDENT_ACTUAL_ROUNDED_RADIAL_PUBLIC_SOURCE_GEOMETRY_QA.json', 'art/tidelight_rounded_public_campus_source_v3/INDEPENDENT_ROUNDED_ACTUAL_DIRECT_RAW_GEOMETRY_AND_CAP_PARENT_TOP_PARITY_PROOF.json', 'art/tidelight_rounded_public_campus_source_v3/INDEPENDENT_ROUNDED_V2_TERRAIN_PROTECTED_NOTCH_PROPOSAL.json', 'art/tidelight_rounded_public_campus_source_v3/INDEPENDENT_ROUNDED_V3_ACTUAL_COAST_AND_OLD_UNDERWATER_PROOF.json', 'art/tidelight_rounded_public_campus_source_v3/INDEPENDENT_ROUNDED_V3_ACTUAL_OWNER_AND_BOTH_REFUGE_SEAM_PROOF.json', 'art/tidelight_rounded_public_campus_source_v3/OWNER_ROUNDED_RADIAL_MINIMUM_PLAYABLE_ACTUAL_SOURCE_MANIFEST.json', 'art/tidelight_rounded_public_campus_source_v3/OWNER_ROUNDED_RADIAL_MINIMUM_PLAYABLE_MEASURED_SITE_PLAN_V3.json', 'art/tidelight_rounded_public_campus_source_v3/PORTABLE_EXACT_ROUNDED_SOURCE_ART_WHITELIST.json', 'art/tidelight_rounded_public_campus_source_v3/PORTABLE_ROUNDED_CAMPUS_FINAL_SOURCE_QUALIFICATION_AND_OLD_RAW_REFS.json', 'art/tidelight_rounded_public_campus_source_v3/README.md', 'art/tidelight_rounded_public_campus_source_v3/ROUNDED_CAMPUS_ACTUAL_NONCOLLISION_VISUAL_PAVING_CAPS.glb', 'art/tidelight_rounded_public_campus_source_v3/ROUNDED_CAMPUS_ACTUAL_NONCOLLISION_VISUAL_PAVING_CAPS_MANIFEST.json', 'art/tidelight_rounded_public_campus_source_v3/raw_actual/RoundedCampus_ActualHarborNeutralAboveWaterSupport.glb', 'art/tidelight_rounded_public_campus_source_v3/raw_actual/RoundedCampus_ActualNeutralPublicPavingAndRoadSupport.glb', 'art/tidelight_rounded_public_campus_source_v3/raw_actual/RoundedCampus_ActualRetainedStationaryMerchantAndShopVisualSource.glb', 'art/tidelight_rounded_public_campus_source_v3/raw_actual/RoundedCampus_ActualUnchangedHarborDockVisualSource.glb', 'art/tidelight_rounded_public_campus_source_v3/raw_actual/RoundedCampus_ActualVisualMarkingsOnly.glb', 'art/tidelight_rounded_public_campus_source_v3/raw_actual/RoundedIsland_ActualDryLandPhysicalAndVisual.glb')
EXACT_ADDED_ASSET = ()
HISTORICAL_NEW_SOURCE = harbor.NEW_SOURCE
NEW_SOURCE = frozenset(private_stage.NEW_SOURCE) | frozenset(EXACT_ADDED_SOURCE)
NEW_ART = frozenset(private_stage.NEW_ART) | frozenset(EXACT_ADDED_ART)
NEW_ASSET = frozenset(private_stage.NEW_ASSET) | frozenset(EXACT_ADDED_ASSET)


def read_successor(root):
    assert root.is_absolute() and root.resolve() == root
    for path, expected in ((OLD_HELPER, OLD_HELPER_SHA),
                           (private_stage.OLD_HELPER, private_stage.OLD_HELPER_SHA),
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
              (private_stage.LEDGER, private_stage.LEDGER_SHA, private_stage.SOURCE_TREE_SHA256, private_stage.BASE_COMMIT),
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
        if index < 14:
            assert doc["PreviousLedgerSHA256"] == stages[index+1][1]
            assert doc["BaseSourceTreeSHA256"] == stages[index+1][2]
            assert doc["CurrentSourceTreeSHA256"] == expected
        else:
            assert doc["SourceTreeSHA256"] == expected
        if index <= 12:
            assert doc["SourceOnly"] is True and doc["NativeStudioVerified"] is False
        assert len(tree) == (CURRENT_SOURCE_COUNT if index == 0 else 204 if index == 1 else 202 if index == 2 else 197 if index == 3 else 196 if index == 4 else 174 if index <= 11 else 171), path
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
            assert doc["ReviewedRemoteHead"] == private_stage.REVIEWED_REMOTE_HEAD
            assert tuple(rows) == private_stage.APPROVED_FILES and len(rows) == len(private_stage.APPROVED_FILES)
            assert private_stage.APPROVED_FILES == tuple(sorted(set(private_stage.APPROVED_FILES)))
            assert tuple(name for name,row in rows.items() if row["BaseSHA256"] is None) == private_stage.EXACT_ADDED_FILES
            assert tuple(name for name in private_stage.EXACT_ADDED_FILES if name.startswith("src/")) == private_stage.EXACT_ADDED_SOURCE
            assert tuple(name for name in private_stage.EXACT_ADDED_FILES if name.startswith("art/")) == private_stage.EXACT_ADDED_ART
            assert tuple(name for name in private_stage.EXACT_ADDED_FILES if name.startswith("assets/")) == private_stage.EXACT_ADDED_ASSET
            for name, row in rows.items():
                assert set(row) == {"Path", "BaseSHA256", "BaseBytes", "SHA256", "Bytes"}, name
                assert type(row["Bytes"]) is int and row["Bytes"] >= 0
                assert row["BaseBytes"] is None or (type(row["BaseBytes"]) is int and row["BaseBytes"] >= 0)
                assert len(row["SHA256"]) == 64 and all(c in "0123456789abcdef" for c in row["SHA256"])
                assert row["BaseSHA256"] is None or (len(row["BaseSHA256"]) == 64 and all(c in "0123456789abcdef" for c in row["BaseSHA256"]))
        if index == 2:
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
        if index == 3:
            assert doc["ReviewedRemoteHead"] == fish.REVIEWED_REMOTE_HEAD
            assert tuple(rows) == fish.APPROVED_FILES
            assert tuple(name for name,row in rows.items() if row["BaseSHA256"] is None) == fish.EXACT_ADDED_FILES
            for name, row in rows.items():
                assert set(row) == {"Path", "BaseSHA256", "BaseBytes", "SHA256", "Bytes"}, name
                assert type(row["Bytes"]) is int and row["Bytes"] >= 0
                assert row["BaseBytes"] is None or (type(row["BaseBytes"]) is int and row["BaseBytes"] >= 0)
                assert len(row["SHA256"]) == 64 and all(c in "0123456789abcdef" for c in row["SHA256"])
                assert row["BaseSHA256"] is None or (len(row["BaseSHA256"]) == 64 and all(c in "0123456789abcdef" for c in row["BaseSHA256"]))
        if index == 4:
            assert doc["ReviewedRemoteHead"] == modular.REVIEWED_REMOTE_HEAD
            assert tuple(rows) == modular.APPROVED_FILES
            assert tuple(name for name,row in rows.items() if row["BaseSHA256"] is None) == modular.EXACT_ADDED_FILES
            for name,row in rows.items():
                assert set(row) == {"Path", "BaseSHA256", "BaseBytes", "SHA256", "Bytes"}, name
                assert type(row["Bytes"]) is int and row["Bytes"] >= 0
                assert row["BaseBytes"] is None or (type(row["BaseBytes"]) is int and row["BaseBytes"] >= 0)
                assert len(row["SHA256"]) == 64 and all(c in "0123456789abcdef" for c in row["SHA256"])
                assert row["BaseSHA256"] is None or (len(row["BaseSHA256"]) == 64 and all(c in "0123456789abcdef" for c in row["BaseSHA256"]))
        if index in (5, 6, 7):
            stage = blue if index == 5 else pdf if index == 6 else integration
            assert doc["ReviewedRemoteHead"] == stage.REVIEWED_REMOTE_HEAD
            assert tuple(rows) == stage.APPROVED_FILES and len(rows) == len(stage.APPROVED_FILES)
            assert stage.APPROVED_FILES == tuple(sorted(set(stage.APPROVED_FILES)))
            for name, row in rows.items():
                assert set(row) == {"Path", "BaseSHA256", "BaseBytes", "SHA256", "Bytes"}, name
                assert type(row["Bytes"]) is int and row["Bytes"] >= 0
                assert row["BaseBytes"] is None or (type(row["BaseBytes"]) is int and row["BaseBytes"] >= 0)
                assert len(row["SHA256"]) == 64 and all(c in "0123456789abcdef" for c in row["SHA256"])
                assert row["BaseSHA256"] is None or (len(row["BaseSHA256"]) == 64 and all(c in "0123456789abcdef" for c in row["BaseSHA256"]))
        if index == 8:
            assert list(rows) == sorted(rows) and len(rows) == 29
            assert all(row["BaseSHA256"] is not None for row in rows.values())
        if index == 9:
            assert list(rows) == sorted(rows) and len(rows) == 25
            assert all(r["BaseSHA256"] is not None or n.startswith("tests/test_") for n, r in rows.items())
        if index == 10:
            assert list(rows) == sorted(rows) and len(rows) == 8
            assert all(row["BaseSHA256"] is not None for row in rows.values())
        if index == 11:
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
                    assert (index == 0 and name in EXACT_ADDED_SOURCE) or (index == 1 and name in private_stage.EXACT_ADDED_SOURCE) or (index == 2 and name in benign.EXACT_ADDED_SOURCE) or (index == 3 and name in fish.EXACT_ADDED_SOURCE) or (index == 4 and name in modular.EXACT_ADDED_SOURCE) or (index == 6 and name in pdf.APPROVED_FILES) or (index == 11 and name in HISTORICAL_NEW_SOURCE)
                    del tree[name]
                else:
                    tree[name] = base
        accumulated = perf.compose(root, accumulated, rows)
    return accumulated
