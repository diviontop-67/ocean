"""Strict byte-linked nonmodel successor; keep every historic ledger and helper pinned.

The reviewed allowlist and newest ledger digest are immutable trust anchors.
The actual source tree is verified from live bytes, then each exact
historical source tree is reconstructed in order without needing git/network.
"""
import hashlib
import json
from . import owner_modular_successor as modular
from . import blue_water_successor as blue
from . import pdf_lighting_successor as pdf
from . import integration_successor as integration
from . import economy_successor as economy
from . import performance_successor as perf, harbor_successor as harbor, objective_successor as objective, loop_successor as loop

current, predecessor = perf.current, perf.predecessor
read_file, measured = perf.read_file, perf.measured
BASE_COMMIT = "2755793acda5de9d00e60420ab0085e2362b36a8"
REVIEWED_REMOTE_HEAD = BASE_COMMIT
PREVIOUS_LEDGER = modular.LEDGER
PREVIOUS_SHA = modular.LEDGER_SHA
OLD_HELPER = "tests/helpers/owner_modular_successor.py"
OLD_HELPER_SHA = "feba43a67340ed964e342631f18fef6ca1f0ca910b86d884fa764b5a3d6f1fb5"
RUNTIME_LEDGER, RUNTIME_HELPER = perf.RUNTIME_LEDGER, perf.RUNTIME_HELPER
LEDGER = "docs/overhaul/V12_CREATURE_VISUAL_SOURCE_SUCCESSOR.json"
LEDGER_SHA = '905b3dd193a648f3e8158378676ac1d3e70f84eab9fa6d3cafc3100e5a6221b6'
SOURCE_TREE_SHA256 = '2e24db49c83bbdd58b1fc1f5237ff1ca98117ba8052afe209eba27762ee65263'
CURRENT_SOURCE_COUNT = 197
APPROVED_FILES = ('art/creature_visual_motion_source_v1/README.md', 'art/creature_visual_motion_source_v1/catalog/CreatureVisualCurves.json', 'art/creature_visual_motion_source_v1/catalog/CreatureVisualMotionSourceCatalog.json', 'art/creature_visual_motion_source_v1/catalog/CreatureVisualSpecimenDisplayCurves.json', 'art/creature_visual_motion_source_v1/catalog/CreatureVisualSpecimenDisplayOverlay.json', 'art/creature_visual_motion_source_v1/raw/AmericanLobster_Realistic_LocomotionRig_Lean_RichNatural.glb', 'art/creature_visual_motion_source_v1/raw/AtlanticBlueCrab_Realistic_LocomotionRig_Lean_RichNatural.glb', 'art/creature_visual_motion_source_v1/raw/BigfinReefSquid_Realistic_LOD1_RichPigment.glb', 'art/creature_visual_motion_source_v1/raw/BigfinReefSquid_Realistic_LOD2_RichPigment.glb', 'art/creature_visual_motion_source_v1/raw/BigfinReefSquid_Realistic_Near_RichPigment.glb', 'art/creature_visual_motion_source_v1/raw/CommonBottlenoseDolphin_Realistic_SwimRig_RichNatural.glb', 'art/creature_visual_motion_source_v1/raw/CommonCuttlefish_Realistic_LOD1_RichPigment.glb', 'art/creature_visual_motion_source_v1/raw/CommonCuttlefish_Realistic_LOD2_RichPigment.glb', 'art/creature_visual_motion_source_v1/raw/CommonCuttlefish_Realistic_Near_RichPigment.glb', 'art/creature_visual_motion_source_v1/raw/DumboOctopus_Realistic_LOD1_RichPigment.glb', 'art/creature_visual_motion_source_v1/raw/DumboOctopus_Realistic_LOD2_RichPigment.glb', 'art/creature_visual_motion_source_v1/raw/DumboOctopus_Realistic_Near_RichPigment.glb', 'art/creature_visual_motion_source_v1/raw/GiantPacificOctopus_Realistic_LOD1_RichPigment.glb', 'art/creature_visual_motion_source_v1/raw/GiantPacificOctopus_Realistic_LOD2_RichPigment.glb', 'art/creature_visual_motion_source_v1/raw/GiantPacificOctopus_Realistic_Near_RichPigment.glb', 'art/creature_visual_motion_source_v1/raw/GreenTurtle_Chosen_GuidedAndHistorical_LOD1.glb', 'art/creature_visual_motion_source_v1/raw/GreenTurtle_Chosen_GuidedAndHistorical_LOD2.glb', 'art/creature_visual_motion_source_v1/raw/GreenTurtle_Chosen_GuidedAndHistorical_Near.glb', 'art/creature_visual_motion_source_v1/raw/HarborSeal_Realistic_SwimRig_RichNatural.glb', 'art/creature_visual_motion_source_v1/reports/INDEPENDENT_ACTUAL_CREATURE_RAW_SKIN_VISUAL_CURVE_INTEGRITY_PROOF.json', 'art/creature_visual_motion_source_v1/reports/PORTABLE_ACTUAL_CREATURE_VISUAL_SOURCE_MANIFEST.json', 'src/overhaul_world/CreatureVisualMotionSourceResolver.luau', 'src/overhaul_world/OwnerLiftStreamingPolicy.luau', 'tests/test_creature_visual_motion_source.luau', 'tests/test_creature_visual_specimen_display_source.luau', 'tests/test_owner_lift_streaming_policy.luau', 'tests/test_v12_audio_selection.py', 'tests/test_v12_creature_visual_source_inventory.py', 'tests/test_v12_handoff_provenance.py', 'tests/test_v12_ui_selection.py', 'tools/v12_deployment_manifest.json')
EXACT_ADDED_FILES = ('art/creature_visual_motion_source_v1/README.md', 'art/creature_visual_motion_source_v1/catalog/CreatureVisualCurves.json', 'art/creature_visual_motion_source_v1/catalog/CreatureVisualMotionSourceCatalog.json', 'art/creature_visual_motion_source_v1/catalog/CreatureVisualSpecimenDisplayCurves.json', 'art/creature_visual_motion_source_v1/catalog/CreatureVisualSpecimenDisplayOverlay.json', 'art/creature_visual_motion_source_v1/raw/AmericanLobster_Realistic_LocomotionRig_Lean_RichNatural.glb', 'art/creature_visual_motion_source_v1/raw/AtlanticBlueCrab_Realistic_LocomotionRig_Lean_RichNatural.glb', 'art/creature_visual_motion_source_v1/raw/BigfinReefSquid_Realistic_LOD1_RichPigment.glb', 'art/creature_visual_motion_source_v1/raw/BigfinReefSquid_Realistic_LOD2_RichPigment.glb', 'art/creature_visual_motion_source_v1/raw/BigfinReefSquid_Realistic_Near_RichPigment.glb', 'art/creature_visual_motion_source_v1/raw/CommonBottlenoseDolphin_Realistic_SwimRig_RichNatural.glb', 'art/creature_visual_motion_source_v1/raw/CommonCuttlefish_Realistic_LOD1_RichPigment.glb', 'art/creature_visual_motion_source_v1/raw/CommonCuttlefish_Realistic_LOD2_RichPigment.glb', 'art/creature_visual_motion_source_v1/raw/CommonCuttlefish_Realistic_Near_RichPigment.glb', 'art/creature_visual_motion_source_v1/raw/DumboOctopus_Realistic_LOD1_RichPigment.glb', 'art/creature_visual_motion_source_v1/raw/DumboOctopus_Realistic_LOD2_RichPigment.glb', 'art/creature_visual_motion_source_v1/raw/DumboOctopus_Realistic_Near_RichPigment.glb', 'art/creature_visual_motion_source_v1/raw/GiantPacificOctopus_Realistic_LOD1_RichPigment.glb', 'art/creature_visual_motion_source_v1/raw/GiantPacificOctopus_Realistic_LOD2_RichPigment.glb', 'art/creature_visual_motion_source_v1/raw/GiantPacificOctopus_Realistic_Near_RichPigment.glb', 'art/creature_visual_motion_source_v1/raw/GreenTurtle_Chosen_GuidedAndHistorical_LOD1.glb', 'art/creature_visual_motion_source_v1/raw/GreenTurtle_Chosen_GuidedAndHistorical_LOD2.glb', 'art/creature_visual_motion_source_v1/raw/GreenTurtle_Chosen_GuidedAndHistorical_Near.glb', 'art/creature_visual_motion_source_v1/raw/HarborSeal_Realistic_SwimRig_RichNatural.glb', 'art/creature_visual_motion_source_v1/reports/INDEPENDENT_ACTUAL_CREATURE_RAW_SKIN_VISUAL_CURVE_INTEGRITY_PROOF.json', 'art/creature_visual_motion_source_v1/reports/PORTABLE_ACTUAL_CREATURE_VISUAL_SOURCE_MANIFEST.json', 'src/overhaul_world/CreatureVisualMotionSourceResolver.luau', 'tests/test_creature_visual_motion_source.luau', 'tests/test_creature_visual_specimen_display_source.luau', 'tests/test_v12_creature_visual_source_inventory.py')
EXACT_ADDED_SOURCE = ('src/overhaul_world/CreatureVisualMotionSourceResolver.luau',)
EXACT_ADDED_ART = ('art/creature_visual_motion_source_v1/README.md', 'art/creature_visual_motion_source_v1/catalog/CreatureVisualCurves.json', 'art/creature_visual_motion_source_v1/catalog/CreatureVisualMotionSourceCatalog.json', 'art/creature_visual_motion_source_v1/catalog/CreatureVisualSpecimenDisplayCurves.json', 'art/creature_visual_motion_source_v1/catalog/CreatureVisualSpecimenDisplayOverlay.json', 'art/creature_visual_motion_source_v1/raw/AmericanLobster_Realistic_LocomotionRig_Lean_RichNatural.glb', 'art/creature_visual_motion_source_v1/raw/AtlanticBlueCrab_Realistic_LocomotionRig_Lean_RichNatural.glb', 'art/creature_visual_motion_source_v1/raw/BigfinReefSquid_Realistic_LOD1_RichPigment.glb', 'art/creature_visual_motion_source_v1/raw/BigfinReefSquid_Realistic_LOD2_RichPigment.glb', 'art/creature_visual_motion_source_v1/raw/BigfinReefSquid_Realistic_Near_RichPigment.glb', 'art/creature_visual_motion_source_v1/raw/CommonBottlenoseDolphin_Realistic_SwimRig_RichNatural.glb', 'art/creature_visual_motion_source_v1/raw/CommonCuttlefish_Realistic_LOD1_RichPigment.glb', 'art/creature_visual_motion_source_v1/raw/CommonCuttlefish_Realistic_LOD2_RichPigment.glb', 'art/creature_visual_motion_source_v1/raw/CommonCuttlefish_Realistic_Near_RichPigment.glb', 'art/creature_visual_motion_source_v1/raw/DumboOctopus_Realistic_LOD1_RichPigment.glb', 'art/creature_visual_motion_source_v1/raw/DumboOctopus_Realistic_LOD2_RichPigment.glb', 'art/creature_visual_motion_source_v1/raw/DumboOctopus_Realistic_Near_RichPigment.glb', 'art/creature_visual_motion_source_v1/raw/GiantPacificOctopus_Realistic_LOD1_RichPigment.glb', 'art/creature_visual_motion_source_v1/raw/GiantPacificOctopus_Realistic_LOD2_RichPigment.glb', 'art/creature_visual_motion_source_v1/raw/GiantPacificOctopus_Realistic_Near_RichPigment.glb', 'art/creature_visual_motion_source_v1/raw/GreenTurtle_Chosen_GuidedAndHistorical_LOD1.glb', 'art/creature_visual_motion_source_v1/raw/GreenTurtle_Chosen_GuidedAndHistorical_LOD2.glb', 'art/creature_visual_motion_source_v1/raw/GreenTurtle_Chosen_GuidedAndHistorical_Near.glb', 'art/creature_visual_motion_source_v1/raw/HarborSeal_Realistic_SwimRig_RichNatural.glb', 'art/creature_visual_motion_source_v1/reports/INDEPENDENT_ACTUAL_CREATURE_RAW_SKIN_VISUAL_CURVE_INTEGRITY_PROOF.json', 'art/creature_visual_motion_source_v1/reports/PORTABLE_ACTUAL_CREATURE_VISUAL_SOURCE_MANIFEST.json')
HISTORICAL_NEW_SOURCE = harbor.NEW_SOURCE
NEW_SOURCE = frozenset(modular.NEW_SOURCE) | frozenset(EXACT_ADDED_SOURCE)
NEW_ART = frozenset(EXACT_ADDED_ART)


def read_successor(root):
    assert root.is_absolute() and root.resolve() == root
    for path, expected in ((OLD_HELPER, OLD_HELPER_SHA),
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
        if index < 11:
            assert doc["PreviousLedgerSHA256"] == stages[index+1][1]
            assert doc["BaseSourceTreeSHA256"] == stages[index+1][2]
            assert doc["CurrentSourceTreeSHA256"] == expected
        else:
            assert doc["SourceTreeSHA256"] == expected
        if index <= 9:
            assert doc["SourceOnly"] is True and doc["NativeStudioVerified"] is False
        assert len(tree) == (CURRENT_SOURCE_COUNT if index == 0 else 196 if index == 1 else 174 if index <= 8 else 171), path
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
            for name, row in rows.items():
                assert set(row) == {"Path", "BaseSHA256", "BaseBytes", "SHA256", "Bytes"}, name
                assert type(row["Bytes"]) is int and row["Bytes"] >= 0
                assert row["BaseBytes"] is None or (type(row["BaseBytes"]) is int and row["BaseBytes"] >= 0)
                assert len(row["SHA256"]) == 64 and all(c in "0123456789abcdef" for c in row["SHA256"])
                assert row["BaseSHA256"] is None or (len(row["BaseSHA256"]) == 64 and all(c in "0123456789abcdef" for c in row["BaseSHA256"]))
        if index == 1:
            assert doc["ReviewedRemoteHead"] == modular.REVIEWED_REMOTE_HEAD
            assert tuple(rows) == modular.APPROVED_FILES
            assert tuple(name for name,row in rows.items() if row["BaseSHA256"] is None) == modular.EXACT_ADDED_FILES
            for name,row in rows.items():
                assert set(row) == {"Path", "BaseSHA256", "BaseBytes", "SHA256", "Bytes"}, name
                assert type(row["Bytes"]) is int and row["Bytes"] >= 0
                assert row["BaseBytes"] is None or (type(row["BaseBytes"]) is int and row["BaseBytes"] >= 0)
                assert len(row["SHA256"]) == 64 and all(c in "0123456789abcdef" for c in row["SHA256"])
                assert row["BaseSHA256"] is None or (len(row["BaseSHA256"]) == 64 and all(c in "0123456789abcdef" for c in row["BaseSHA256"]))
        if index in (2, 3, 4):
            stage = blue if index == 2 else pdf if index == 3 else integration
            assert doc["ReviewedRemoteHead"] == stage.REVIEWED_REMOTE_HEAD
            assert tuple(rows) == stage.APPROVED_FILES and len(rows) == len(stage.APPROVED_FILES)
            assert stage.APPROVED_FILES == tuple(sorted(set(stage.APPROVED_FILES)))
            for name, row in rows.items():
                assert set(row) == {"Path", "BaseSHA256", "BaseBytes", "SHA256", "Bytes"}, name
                assert type(row["Bytes"]) is int and row["Bytes"] >= 0
                assert row["BaseBytes"] is None or (type(row["BaseBytes"]) is int and row["BaseBytes"] >= 0)
                assert len(row["SHA256"]) == 64 and all(c in "0123456789abcdef" for c in row["SHA256"])
                assert row["BaseSHA256"] is None or (len(row["BaseSHA256"]) == 64 and all(c in "0123456789abcdef" for c in row["BaseSHA256"]))
        if index == 5:
            assert list(rows) == sorted(rows) and len(rows) == 29
            assert all(row["BaseSHA256"] is not None for row in rows.values())
        if index == 6:
            assert list(rows) == sorted(rows) and len(rows) == 25
            assert all(r["BaseSHA256"] is not None or n.startswith("tests/test_") for n, r in rows.items())
        if index == 7:
            assert list(rows) == sorted(rows) and len(rows) == 8
            assert all(row["BaseSHA256"] is not None for row in rows.values())
        if index == 8:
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
                    assert (index == 0 and name in EXACT_ADDED_SOURCE) or (index == 1 and name in modular.EXACT_ADDED_SOURCE) or (index == 3 and name in pdf.APPROVED_FILES) or (index == 8 and name in HISTORICAL_NEW_SOURCE)
                    del tree[name]
                else:
                    tree[name] = base
        accumulated = perf.compose(root, accumulated, rows)
    return accumulated
