"""Exact cumulative source-only successor for the measured performance pass.

Keep both predecessor validators, both historic ledgers and all raw art/media
checks intact. Compose the byte-linked deltas only after verifying each row
and reconstructing the two immediate preceding full source trees.
"""
import hashlib
import json

from . import handoff_successor as prior

BASE_COMMIT = "edb86f22eaeb24f0421dc33aeddf8e878d8aca3f"
PREVIOUS_LEDGER = prior.LEDGER
PREVIOUS_SHA = "f7eb257beef10144cee7d1cf159088ecd5c596d4f077783ec5f44247d3b8ab44"
OLD_HELPER = "tests/helpers/handoff_successor.py"
OLD_HELPER_SHA = "facba550fbdcea8d5657f743b0242deb0f25a189ab07b7ede74c6fd180107053"
RUNTIME_LEDGER = prior.PREVIOUS_LEDGER
RUNTIME_HELPER = prior.OLD_HELPER
LEDGER = "docs/overhaul/V12_MEASURED_PERFORMANCE_SUCCESSOR.json"
LEDGER_SHA = "9574765d60d9464f838aeb323b2b578ddd6ea4958d993c8c1aa7a774b27e2812"
SOURCE_TREE_SHA256 = "75ecf94de6684ec36f0407b9c1842daf6ad1ace76888d0efe206dbdee23f8a1b"
current = prior.current
predecessor = prior.predecessor
measured = prior.measured
read_file = prior.read_file


def read_known(root, path, digest, size):
    blob = read_file(root, path)
    assert measured(blob) == (digest, size), path
    return blob


def parse_rows(doc):
    rows = {row["Path"]: row for row in doc["Files"]}
    assert len(rows) == len(doc["Files"])
    return rows


def compose(root, latest, earlier):
    result = dict(latest)
    for path, older in earlier.items():
        digest, size = predecessor(latest, path, *measured(read_file(root, path)))
        assert (digest, size) == (older["SHA256"], older["Bytes"]), path
        if path in latest:
            result[path] = dict(latest[path], BaseSHA256=older["BaseSHA256"], BaseBytes=older["BaseBytes"])
        else:
            result[path] = older
    return result


def tree_digest(root, latest, handoff):
    """Check live, immediate edb86f2 and pre-handoff full source identities."""
    live, middle, older = hashlib.sha256(), hashlib.sha256(), hashlib.sha256()
    count = 0
    for source in sorted(file for file in (root / "src").rglob("*") if file.is_file()):
        name = source.relative_to(root).as_posix()
        digest, size = measured(read_file(root, name))
        mid_digest, mid_size = predecessor(latest, name, digest, size)
        old_digest, _ = predecessor(handoff, name, mid_digest, mid_size)
        prefix = name.encode() + b"\0"
        for target, value in ((live, digest), (middle, mid_digest), (older, old_digest)):
            assert value is not None, name  # no source modules added or removed
            target.update(prefix + value.encode() + b"\n")
        count += 1
    assert count == 171
    assert live.hexdigest() == SOURCE_TREE_SHA256
    assert middle.hexdigest() == prior.SOURCE_TREE_SHA256
    assert older.hexdigest() == prior.old.SOURCE_TREE_SHA256


def read_successor(root):
    assert root.is_absolute() and root.resolve() == root
    assert PREVIOUS_SHA == prior.LEDGER_SHA
    read_known(root, OLD_HELPER, OLD_HELPER_SHA, 4213)
    handoff = json.loads(read_known(root, PREVIOUS_LEDGER, PREVIOUS_SHA, 9746))
    assert handoff["BaseCommit"] == prior.BASE_COMMIT
    assert handoff["PreviousLedgerSHA256"] == prior.PREVIOUS_SHA
    assert handoff["BaseSourceTreeSHA256"] == prior.old.SOURCE_TREE_SHA256
    assert handoff["CurrentSourceTreeSHA256"] == prior.SOURCE_TREE_SHA256
    handoff_rows = parse_rows(handoff)
    assert len(handoff_rows) == 34

    read_known(root, RUNTIME_HELPER, prior.OLD_HELPER_SHA, 1675)
    runtime = json.loads(read_known(root, RUNTIME_LEDGER, prior.PREVIOUS_SHA, 5585))
    assert runtime["BaseCommit"] == prior.old.BASE_COMMIT
    assert runtime["SourceTreeSHA256"] == prior.old.SOURCE_TREE_SHA256
    runtime_rows = parse_rows(runtime)
    assert len(runtime_rows) == 19

    blob = read_file(root, LEDGER)
    assert measured(blob)[0] == LEDGER_SHA
    doc = json.loads(blob)
    assert set(doc) == {"BaseCommit", "PreviousLedgerSHA256", "BaseSourceTreeSHA256", "CurrentSourceTreeSHA256",
                        "SourceOnly", "NativeStudioVerified", "Files"}
    assert doc["BaseCommit"] == BASE_COMMIT and doc["PreviousLedgerSHA256"] == PREVIOUS_SHA
    assert doc["BaseSourceTreeSHA256"] == prior.SOURCE_TREE_SHA256
    assert doc["CurrentSourceTreeSHA256"] == SOURCE_TREE_SHA256
    assert doc["SourceOnly"] is True and doc["NativeStudioVerified"] is False
    delta = parse_rows(doc)
    assert list(delta) == sorted(delta)
    for path, row in delta.items():
        assert set(row) == {"Path", "BaseSHA256", "BaseBytes", "SHA256", "Bytes"}
        assert path.startswith(("src/", "tests/", "docs/overhaul/")) and path not in {
            OLD_HELPER, PREVIOUS_LEDGER, RUNTIME_HELPER, RUNTIME_LEDGER, LEDGER}
        assert row["BaseSHA256"] != row["SHA256"] and (row["BaseSHA256"] is None) == (row["BaseBytes"] is None)
        if row["BaseSHA256"] is None:
            assert path.startswith("tests/"), path
        assert measured(read_file(root, path)) == (row["SHA256"], row["Bytes"]), path

    tree_digest(root, delta, handoff_rows)
    return compose(root, compose(root, delta, handoff_rows), runtime_rows)
