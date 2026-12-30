"""Strict byte-linked nonmodel successor; keep every historic ledger and helper pinned.

The reviewed allowlist and newest ledger digest are immutable trust anchors.
The actual source tree is verified from live bytes, then each exact
historical source tree is reconstructed in order without needing git/network.
"""
import hashlib
import json
from . import economy_successor as economy
from . import performance_successor as perf, harbor_successor as harbor, objective_successor as objective, loop_successor as loop

current, predecessor = perf.current, perf.predecessor
read_file, measured = perf.read_file, perf.measured
BASE_COMMIT = "a2e5f4963229d4c5df1423877b95224bd0614d5a"
REVIEWED_REMOTE_HEAD = "bd2cc6044dcee3e36719dbcb9599c7aebe289914"
PREVIOUS_LEDGER = economy.LEDGER
PREVIOUS_SHA = economy.LEDGER_SHA
OLD_HELPER = "tests/helpers/economy_successor.py"
OLD_HELPER_SHA = "ad9609013c18b79d456a18743462921b9dc46a61f4b0db5206729cf5ec1a01a6"
RUNTIME_LEDGER, RUNTIME_HELPER = perf.RUNTIME_LEDGER, perf.RUNTIME_HELPER
LEDGER = "docs/overhaul/V12_NONMODEL_INTEGRATION_SUCCESSOR.json"
LEDGER_SHA = 'eb2742e7eab50166489fcb25aa858b136d122558520bb15d882abb2d71cf8161'
SOURCE_TREE_SHA256 = '540adfaa6f878d8d22ba11773b00e1e8816f9d6a716115b00f504400b695a9c8'
CURRENT_SOURCE_COUNT = 174
APPROVED_FILES = ('src/aquarium/AquariumCatalog.luau', 'src/aquarium/AquariumRules.luau', 'src/aquarium/EnvironmentalEventService.luau', 'src/aquarium/ResearchProgressionService.luau', 'src/overhaul_ui/OverhaulUICollectionViews.luau', 'src/overhaul_world/HarborMotion.luau', 'src/overhaul_world/HarborScenes.luau', 'src/overhaul_world/VisitorPresentation.luau', 'src/subcapture/CreatureCatalog.luau', 'tests/test_aquarium_v12_cargo_crash.luau', 'tests/test_aquarium_v12_foundation.luau', 'tests/test_aquarium_v12_research_events.luau', 'tests/test_aquarium_v12_weight_pricing.luau', 'tests/test_harbor_cleanup_faults.luau', 'tests/test_harbor_ten_minutes.luau', 'tests/test_v12_audio_selection.py', 'tests/test_v12_collection_ui.luau', 'tests/test_v12_collection_view_rules.luau', 'tests/test_v12_granular_construction_authority.luau', 'tests/test_v12_handoff_provenance.py', 'tests/test_v12_subcapture.luau', 'tests/test_v12_ui_selection.py')
NEW_SOURCE = harbor.NEW_SOURCE


def read_successor(root):
    assert root.is_absolute() and root.resolve() == root
    for path, expected in ((OLD_HELPER, OLD_HELPER_SHA),
                           ("tests/helpers/loop_successor.py", "f4cdf17020482c40b5060fec166cfe3d886472d644fa45f14f971de03caf6ddd"),
                           ("tests/helpers/objective_successor.py", "1a30ac04ef6f6ac2c3873634bf9bee341b694b6ec239b5b63502452a236973c5"),
                           ("tests/helpers/harbor_successor.py", "9d167b2c72f11f44da84e8dee04c468f6b7c2da97d3e4538d97a27d290b781a6"),
                           (economy.OLD_HELPER, "d284fbf44baf2c8ddfdb52dbd9e0e324f7e73231df59c934ad77c66a7a9e1cbb"),
                           (perf.OLD_HELPER, perf.OLD_HELPER_SHA),
                           (RUNTIME_HELPER, perf.prior.OLD_HELPER_SHA)):
        assert measured(read_file(root, path))[0] == expected, path
    stages = [(LEDGER, LEDGER_SHA, SOURCE_TREE_SHA256, BASE_COMMIT),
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
        if index < 7:
            assert doc["PreviousLedgerSHA256"] == stages[index+1][1]
            assert doc["BaseSourceTreeSHA256"] == stages[index+1][2]
            assert doc["CurrentSourceTreeSHA256"] == expected
        else:
            assert doc["SourceTreeSHA256"] == expected
        if index <= 5:
            assert doc["SourceOnly"] is True and doc["NativeStudioVerified"] is False
        assert len(tree) == (CURRENT_SOURCE_COUNT if index == 0 else 174 if index <= 4 else 171), path
        h = hashlib.sha256()
        for name, (sha, _) in sorted(tree.items()):
            h.update(name.encode()+b"\0"+sha.encode()+b"\n")
        assert h.hexdigest() == expected, path
        rows = perf.parse_rows(doc)
        if index == 0:
            assert doc["ReviewedRemoteHead"] == REVIEWED_REMOTE_HEAD
            assert tuple(rows) == APPROVED_FILES and len(rows) == len(APPROVED_FILES)
            assert APPROVED_FILES == tuple(sorted(set(APPROVED_FILES)))
            for name, row in rows.items():
                assert set(row) == {"Path", "BaseSHA256", "BaseBytes", "SHA256", "Bytes"}, name
                assert type(row["Bytes"]) is int and row["Bytes"] >= 0
                assert row["BaseBytes"] is None or (type(row["BaseBytes"]) is int and row["BaseBytes"] >= 0)
                assert len(row["SHA256"]) == 64 and all(c in "0123456789abcdef" for c in row["SHA256"])
                assert row["BaseSHA256"] is None or (len(row["BaseSHA256"]) == 64 and all(c in "0123456789abcdef" for c in row["BaseSHA256"]))
        if index == 1:
            assert list(rows) == sorted(rows) and len(rows) == 29
            assert all(row["BaseSHA256"] is not None for row in rows.values())
        if index == 2:
            assert list(rows) == sorted(rows) and len(rows) == 25
            assert all(r["BaseSHA256"] is not None or n.startswith("tests/test_") for n, r in rows.items())
        if index == 3:
            assert list(rows) == sorted(rows) and len(rows) == 8
            assert all(row["BaseSHA256"] is not None for row in rows.values())
        if index == 4:
            assert list(rows) == sorted(rows)
            assert {n for n,r in rows.items() if n.startswith("src/") and r["BaseSHA256"] is None} == NEW_SOURCE
        for name, row in rows.items():
            post = measured(read_file(root, name))
            assert predecessor(accumulated, name, *post) == (row["SHA256"], row["Bytes"]), name
            base = row["BaseSHA256"], row["BaseBytes"]
            assert base[0] != row["SHA256"] and (base[0] is None) == (base[1] is None)
            if name.startswith("src/"):
                assert tree[name] == (row["SHA256"], row["Bytes"])
                if base[0] is None:
                    assert (index == 0 and name in APPROVED_FILES) or (index == 4 and name in NEW_SOURCE)
                    del tree[name]
                else:
                    tree[name] = base
        accumulated = perf.compose(root, accumulated, rows)
    return accumulated
