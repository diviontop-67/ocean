"""Byte-linked source successor. Every historical tree, ledger and helper stays pinned."""
import hashlib
import json
from . import performance_successor as perf

current, predecessor = perf.current, perf.predecessor
read_file, measured = perf.read_file, perf.measured
PREVIOUS_LEDGER, OLD_HELPER = perf.LEDGER, "tests/helpers/performance_successor.py"
RUNTIME_LEDGER, RUNTIME_HELPER = perf.RUNTIME_LEDGER, perf.RUNTIME_HELPER
LEDGER = "docs/overhaul/V12_HARBOR_SUCCESSOR.json"
LEDGER_SHA = "ac11abd9d96830e72d0976a027f4f36aa46d6c2f4db63c59afd965eb20a2ca37"
SOURCE_TREE_SHA256 = "68a1e20b090c9267c23960b9c5b9825f9d389693bdd029002e9d4bd8657cc338"
NEW_SOURCE = {"src/overhaul_ui/HarborDialogue.luau",
              "src/overhaul_world/HarborMotion.luau",
              "src/overhaul_world/HarborScenes.luau"}


def read_successor(root):
    assert root.is_absolute() and root.resolve() == root
    for path, expected in ((OLD_HELPER, "d284fbf44baf2c8ddfdb52dbd9e0e324f7e73231df59c934ad77c66a7a9e1cbb"),
                           (perf.OLD_HELPER, perf.OLD_HELPER_SHA),
                           (RUNTIME_HELPER, perf.prior.OLD_HELPER_SHA)):
        assert measured(read_file(root, path))[0] == expected, path
    stages = [(LEDGER, LEDGER_SHA, SOURCE_TREE_SHA256, "2d67d107ccc1c981c50a3adbdb32907e1d63e4c0"),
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
        if index < 3:
            assert doc["PreviousLedgerSHA256"] == stages[index+1][1]
            assert doc["BaseSourceTreeSHA256"] == stages[index+1][2]
            assert doc["CurrentSourceTreeSHA256"] == expected
        else:
            assert doc["SourceTreeSHA256"] == expected
        if index <= 1:
            assert doc["SourceOnly"] is True and doc["NativeStudioVerified"] is False
        assert len(tree) == (174 if index == 0 else 171)
        h = hashlib.sha256()
        for name, (sha, _) in sorted(tree.items()):
            h.update(name.encode()+b"\0"+sha.encode()+b"\n")
        assert h.hexdigest() == expected, path
        rows = perf.parse_rows(doc)
        if index == 0:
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
                    assert index == 0 and name in NEW_SOURCE
                    del tree[name]
                else:
                    tree[name] = base
        accumulated = perf.compose(root, accumulated, rows)
    return accumulated
