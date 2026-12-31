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
from . import owner_rounded_entry_miremaw_successor as rounded
from . import owner_audit_remediation_successor as audit
from . import owner_audit_followup_successor as round2
from . import owner_audit_final_small_successor as mini
BASE_COMMIT = '7a8731be2fb6a2b57431e9e9c14a01952b7e3489'
REVIEWED_REMOTE_HEAD = '7a8731be2fb6a2b57431e9e9c14a01952b7e3489'
PREVIOUS_LEDGER = 'docs/overhaul/V12_OWNER_AUDIT_FINAL_SMALL_SUCCESSOR.json'
PREVIOUS_SHA = '9ee5e3b520c2131cfc10719813f46a762ddf768c861037ba273a00b85be6399d'
OLD_HELPER = 'tests/helpers/owner_audit_final_small_successor.py'
OLD_HELPER_SHA = '574fec17cc545ac7fa3ac03335d492b910942bd8e9022aa36352a99c2716325b'
LEDGER = 'docs/overhaul/V12_OWNER_AUDIT_FINAL_CLOSURE_SOURCE_SUCCESSOR.json'
LEDGER_SHA = 'badf9368386971aedb5f1e9230c50f2759dc33aad6614511907fcfe1401e1787'
SOURCE_TREE_SHA256 = '47d10370ed06a8ff20dc507b8212fc8ff6d02024e97dbade86dacbe922351a82'
CURRENT_SOURCE_COUNT = 204
APPROVED_FILES = ('docs/QUALITY_GATES.md', 'src/aquarium/ProfileStore.luau', 'tests/test_v12_audio_selection.py', 'tests/test_v12_gate_timeout.py', 'tests/test_v12_granular_construction_authority.luau', 'tests/test_v12_handoff_provenance.py', 'tests/test_v12_profile_window_measured_accounting.luau', 'tests/test_v12_ui_selection.py', 'tools/v12_gate_timeout.sh', 'tools/validate.sh')
EXACT_ADDED_FILES = ('tests/test_v12_gate_timeout.py', 'tests/test_v12_profile_window_measured_accounting.luau', 'tools/v12_gate_timeout.sh')
EXACT_ADDED_SOURCE = ()
EXACT_ADDED_ART = ()
EXACT_ADDED_ASSET = ()
RUNTIME_LEDGER, RUNTIME_HELPER = mini.RUNTIME_LEDGER, mini.RUNTIME_HELPER
HISTORICAL_NEW_SOURCE = mini.HISTORICAL_NEW_SOURCE
NEW_SOURCE = frozenset(mini.NEW_SOURCE) | frozenset(EXACT_ADDED_SOURCE)
NEW_ART = frozenset(mini.NEW_ART) | frozenset(EXACT_ADDED_ART)
NEW_ASSET = frozenset(mini.NEW_ASSET) | frozenset(EXACT_ADDED_ASSET)


def read_successor(root):
    assert root.is_absolute() and root.resolve() == root
    for path, expected in ((rounded.OLD_HELPER, rounded.OLD_HELPER_SHA),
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
    stages = [(rounded.LEDGER, rounded.LEDGER_SHA, rounded.SOURCE_TREE_SHA256, rounded.BASE_COMMIT),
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
    # Validate the new audit layer from current bytes *before* walking every
    # unmodified historical stage. No git, network or skip-bypasses in CI.
    assert measured(read_file(root, OLD_HELPER))[0] == OLD_HELPER_SHA
    blob = read_file(root, LEDGER)
    assert measured(blob)[0] == LEDGER_SHA
    current_doc = json.loads(blob)
    assert current_doc["BaseCommit"] == current_doc["ReviewedRemoteHead"] == BASE_COMMIT
    assert current_doc["SourceOnly"] is True and current_doc["NativeStudioVerified"] is False
    assert current_doc["PreviousLedgerSHA256"] == mini.LEDGER_SHA == PREVIOUS_SHA
    assert current_doc["BaseSourceTreeSHA256"] == mini.SOURCE_TREE_SHA256
    assert current_doc["CurrentSourceTreeSHA256"] == SOURCE_TREE_SHA256
    assert len(tree) == CURRENT_SOURCE_COUNT
    digest = hashlib.sha256()
    for name, (sha, _) in sorted(tree.items()):
        digest.update(name.encode()+b"\0"+sha.encode()+b"\n")
    assert digest.hexdigest() == SOURCE_TREE_SHA256
    rows = perf.parse_rows(current_doc)
    assert APPROVED_FILES == tuple(sorted(set(APPROVED_FILES))) == tuple(rows)
    assert tuple(name for name,row in rows.items() if row["BaseSHA256"] is None) == EXACT_ADDED_FILES
    assert tuple(n for n in EXACT_ADDED_FILES if n.startswith("src/")) == EXACT_ADDED_SOURCE
    assert tuple(n for n in EXACT_ADDED_FILES if n.startswith("art/")) == EXACT_ADDED_ART
    assert tuple(n for n in EXACT_ADDED_FILES if n.startswith("assets/")) == EXACT_ADDED_ASSET
    for name,row in rows.items():
        assert set(row) == {"Path","BaseSHA256","BaseBytes","SHA256","Bytes"}
        assert type(row["Bytes"]) is int and row["Bytes"] >= 0
        assert row["BaseBytes"] is None or (type(row["BaseBytes"]) is int and row["BaseBytes"] >= 0)
        base = row["BaseSHA256"],row["BaseBytes"]
        assert (base[0] is None) == (base[1] is None) and base[0] != row["SHA256"]
        for h in (row["SHA256"],base[0]):
            assert h is None or (len(h)==64 and all(c in "0123456789abcdef" for c in h))
        actual = measured(read_file(root,name))
        assert actual == (row["SHA256"],row["Bytes"]),name
        if name.startswith("src/"):
            assert tree[name] == actual
            if base[0] is None:
                assert name in EXACT_ADDED_SOURCE
                del tree[name]
            else:
                tree[name] = base
    accumulated = perf.compose(root, accumulated, rows)
    # Validate the new audit layer from current bytes *before* walking every
    # unmodified historical stage. No git, network or skip-bypasses in CI.
    assert measured(read_file(root, mini.OLD_HELPER))[0] == mini.OLD_HELPER_SHA
    blob = read_file(root, mini.LEDGER)
    assert measured(blob)[0] == mini.LEDGER_SHA
    current_doc = json.loads(blob)
    assert current_doc["BaseCommit"] == current_doc["ReviewedRemoteHead"] == mini.BASE_COMMIT
    assert current_doc["SourceOnly"] is True and current_doc["NativeStudioVerified"] is False
    assert current_doc["PreviousLedgerSHA256"] == round2.LEDGER_SHA == mini.PREVIOUS_SHA
    assert current_doc["BaseSourceTreeSHA256"] == round2.SOURCE_TREE_SHA256
    assert current_doc["CurrentSourceTreeSHA256"] == mini.SOURCE_TREE_SHA256
    assert len(tree) == mini.CURRENT_SOURCE_COUNT
    digest = hashlib.sha256()
    for name, (sha, _) in sorted(tree.items()):
        digest.update(name.encode()+b"\0"+sha.encode()+b"\n")
    assert digest.hexdigest() == mini.SOURCE_TREE_SHA256
    rows = perf.parse_rows(current_doc)
    assert mini.APPROVED_FILES == tuple(sorted(set(mini.APPROVED_FILES))) == tuple(rows)
    assert tuple(name for name,row in rows.items() if row["BaseSHA256"] is None) == mini.EXACT_ADDED_FILES
    assert tuple(n for n in mini.EXACT_ADDED_FILES if n.startswith("src/")) == mini.EXACT_ADDED_SOURCE
    assert tuple(n for n in mini.EXACT_ADDED_FILES if n.startswith("art/")) == mini.EXACT_ADDED_ART
    assert tuple(n for n in mini.EXACT_ADDED_FILES if n.startswith("assets/")) == mini.EXACT_ADDED_ASSET
    for name,row in rows.items():
        assert set(row) == {"Path","BaseSHA256","BaseBytes","SHA256","Bytes"}
        assert type(row["Bytes"]) is int and row["Bytes"] >= 0
        assert row["BaseBytes"] is None or (type(row["BaseBytes"]) is int and row["BaseBytes"] >= 0)
        base = row["BaseSHA256"],row["BaseBytes"]
        assert (base[0] is None) == (base[1] is None) and base[0] != row["SHA256"]
        for h in (row["SHA256"],base[0]):
            assert h is None or (len(h)==64 and all(c in "0123456789abcdef" for c in h))
        actual = predecessor(accumulated,name,*measured(read_file(root,name)))
        assert actual == (row["SHA256"],row["Bytes"]),name
        if name.startswith("src/"):
            assert tree[name] == actual
            if base[0] is None:
                assert name in mini.EXACT_ADDED_SOURCE
                del tree[name]
            else:
                tree[name] = base
    accumulated = perf.compose(root, accumulated, rows)
    # Validate the new audit layer from current bytes *before* walking every
    # unmodified historical stage. No git, network or skip-bypasses in CI.
    assert measured(read_file(root, round2.OLD_HELPER))[0] == round2.OLD_HELPER_SHA
    blob = read_file(root, round2.LEDGER)
    assert measured(blob)[0] == round2.LEDGER_SHA
    current_doc = json.loads(blob)
    assert current_doc["BaseCommit"] == current_doc["ReviewedRemoteHead"] == round2.BASE_COMMIT
    assert current_doc["SourceOnly"] is True and current_doc["NativeStudioVerified"] is False
    assert current_doc["PreviousLedgerSHA256"] == audit.LEDGER_SHA == round2.PREVIOUS_SHA
    assert current_doc["BaseSourceTreeSHA256"] == audit.SOURCE_TREE_SHA256
    assert current_doc["CurrentSourceTreeSHA256"] == round2.SOURCE_TREE_SHA256
    assert len(tree) == round2.CURRENT_SOURCE_COUNT
    digest = hashlib.sha256()
    for name, (sha, _) in sorted(tree.items()):
        digest.update(name.encode()+b"\0"+sha.encode()+b"\n")
    assert digest.hexdigest() == round2.SOURCE_TREE_SHA256
    rows = perf.parse_rows(current_doc)
    assert round2.APPROVED_FILES == tuple(sorted(set(round2.APPROVED_FILES))) == tuple(rows)
    assert tuple(name for name,row in rows.items() if row["BaseSHA256"] is None) == round2.EXACT_ADDED_FILES
    assert tuple(n for n in round2.EXACT_ADDED_FILES if n.startswith("src/")) == round2.EXACT_ADDED_SOURCE
    assert tuple(n for n in round2.EXACT_ADDED_FILES if n.startswith("art/")) == round2.EXACT_ADDED_ART
    assert tuple(n for n in round2.EXACT_ADDED_FILES if n.startswith("assets/")) == round2.EXACT_ADDED_ASSET
    for name,row in rows.items():
        assert set(row) == {"Path","BaseSHA256","BaseBytes","SHA256","Bytes"}
        assert type(row["Bytes"]) is int and row["Bytes"] >= 0
        assert row["BaseBytes"] is None or (type(row["BaseBytes"]) is int and row["BaseBytes"] >= 0)
        base = row["BaseSHA256"],row["BaseBytes"]
        assert (base[0] is None) == (base[1] is None) and base[0] != row["SHA256"]
        for h in (row["SHA256"],base[0]):
            assert h is None or (len(h)==64 and all(c in "0123456789abcdef" for c in h))
        actual = predecessor(accumulated,name,*measured(read_file(root,name)))
        assert actual == (row["SHA256"],row["Bytes"]),name
        if name.startswith("src/"):
            assert tree[name] == actual
            if base[0] is None:
                assert name in round2.EXACT_ADDED_SOURCE
                del tree[name]
            else:
                tree[name] = base
    accumulated = perf.compose(root, accumulated, rows)
    # Validate the new audit layer from current bytes *before* walking every
    # unmodified historical stage. No git, network or skip-bypasses in CI.
    assert measured(read_file(root, audit.OLD_HELPER))[0] == audit.OLD_HELPER_SHA
    blob = read_file(root, audit.LEDGER)
    assert measured(blob)[0] == audit.LEDGER_SHA
    current_doc = json.loads(blob)
    assert current_doc["BaseCommit"] == current_doc["ReviewedRemoteHead"] == audit.BASE_COMMIT
    assert current_doc["SourceOnly"] is True and current_doc["NativeStudioVerified"] is False
    assert current_doc["PreviousLedgerSHA256"] == rounded.LEDGER_SHA == audit.PREVIOUS_SHA
    assert current_doc["BaseSourceTreeSHA256"] == rounded.SOURCE_TREE_SHA256
    assert current_doc["CurrentSourceTreeSHA256"] == audit.SOURCE_TREE_SHA256
    assert len(tree) == audit.CURRENT_SOURCE_COUNT
    digest = hashlib.sha256()
    for name, (sha, _) in sorted(tree.items()):
        digest.update(name.encode()+b"\0"+sha.encode()+b"\n")
    assert digest.hexdigest() == audit.SOURCE_TREE_SHA256
    rows = perf.parse_rows(current_doc)
    assert audit.APPROVED_FILES == tuple(sorted(set(audit.APPROVED_FILES))) == tuple(rows)
    assert tuple(name for name,row in rows.items() if row["BaseSHA256"] is None) == audit.EXACT_ADDED_FILES
    assert tuple(n for n in audit.EXACT_ADDED_FILES if n.startswith("src/")) == audit.EXACT_ADDED_SOURCE
    assert tuple(n for n in audit.EXACT_ADDED_FILES if n.startswith("art/")) == audit.EXACT_ADDED_ART
    assert tuple(n for n in audit.EXACT_ADDED_FILES if n.startswith("assets/")) == audit.EXACT_ADDED_ASSET
    for name,row in rows.items():
        assert set(row) == {"Path","BaseSHA256","BaseBytes","SHA256","Bytes"}
        assert type(row["Bytes"]) is int and row["Bytes"] >= 0
        assert row["BaseBytes"] is None or (type(row["BaseBytes"]) is int and row["BaseBytes"] >= 0)
        base = row["BaseSHA256"],row["BaseBytes"]
        assert (base[0] is None) == (base[1] is None) and base[0] != row["SHA256"]
        for h in (row["SHA256"],base[0]):
            assert h is None or (len(h)==64 and all(c in "0123456789abcdef" for c in h))
        actual = predecessor(accumulated,name,*measured(read_file(root,name)))
        assert actual == (row["SHA256"],row["Bytes"]),name
        if name.startswith("src/"):
            assert tree[name] == actual
            if base[0] is None:
                assert name in audit.EXACT_ADDED_SOURCE
                del tree[name]
            else:
                tree[name] = base
    accumulated = perf.compose(root, accumulated, rows)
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
        assert len(tree) == (rounded.CURRENT_SOURCE_COUNT if index == 0 else 204 if index == 1 else 202 if index == 2 else 197 if index == 3 else 196 if index == 4 else 174 if index <= 11 else 171), path
        h = hashlib.sha256()
        for name, (sha, _) in sorted(tree.items()):
            h.update(name.encode()+b"\0"+sha.encode()+b"\n")
        assert h.hexdigest() == expected, path
        rows = perf.parse_rows(doc)
        if index == 0:
            assert doc["ReviewedRemoteHead"] == rounded.REVIEWED_REMOTE_HEAD
            assert tuple(rows) == rounded.APPROVED_FILES and len(rows) == len(rounded.APPROVED_FILES)
            assert rounded.APPROVED_FILES == tuple(sorted(set(rounded.APPROVED_FILES)))
            assert tuple(name for name,row in rows.items() if row["BaseSHA256"] is None) == rounded.EXACT_ADDED_FILES
            assert tuple(name for name in rounded.EXACT_ADDED_FILES if name.startswith("src/")) == rounded.EXACT_ADDED_SOURCE
            assert tuple(name for name in rounded.EXACT_ADDED_FILES if name.startswith("art/")) == rounded.EXACT_ADDED_ART
            assert tuple(name for name in rounded.EXACT_ADDED_FILES if name.startswith("assets/")) == rounded.EXACT_ADDED_ASSET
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
                    assert (index == 0 and name in rounded.EXACT_ADDED_SOURCE) or (index == 1 and name in private_stage.EXACT_ADDED_SOURCE) or (index == 2 and name in benign.EXACT_ADDED_SOURCE) or (index == 3 and name in fish.EXACT_ADDED_SOURCE) or (index == 4 and name in modular.EXACT_ADDED_SOURCE) or (index == 6 and name in pdf.APPROVED_FILES) or (index == 11 and name in HISTORICAL_NEW_SOURCE)
                    del tree[name]
                else:
                    tree[name] = base
        accumulated = perf.compose(root, accumulated, rows)
    return accumulated
