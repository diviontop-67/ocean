"""Verify the next source-only handoff without rewriting any historic ledger.

The trusted digest binds the exact reviewed file set, old/new lengths and
bytes, not an extensible glob. No git history or network is required in CI.
The historical UI/audio verifiers receive a composed, strictly linked delta.
"""
import hashlib
import json
from pathlib import PurePosixPath

from . import runtime_successor as old

BASE_COMMIT = "cb5625bb7abe4f73bfb87305e77a89816623f838"
PREVIOUS_LEDGER = "docs/overhaul/V12_RUNTIME_SUCCESSOR.json"
PREVIOUS_SHA = "709fc79e9d769163ced9fb07999960d3e50f257dcacd2486a813a2b55970f143"
OLD_HELPER = "tests/helpers/runtime_successor.py"
OLD_HELPER_SHA = "3256ccceb81032a5f5f21a5151855be7a52e4f61d0a167567f5b2a02e0857a4b"
LEDGER = "docs/overhaul/V12_HANDOFF_SUCCESSOR.json"
LEDGER_SHA = "f7eb257beef10144cee7d1cf159088ecd5c596d4f077783ec5f44247d3b8ab44"
SOURCE_TREE_SHA256 = "d6564c957e5ce93e879552bc685fb3cc85cd728f8312a9ec355f6bcc274b807c"
current = old.current
predecessor = old.predecessor


def measured(data):
    return hashlib.sha256(data).hexdigest(), len(data)


def read_file(root, name):
    rel = PurePosixPath(name)
    assert rel.as_posix() == name and not rel.is_absolute() and ".." not in rel.parts and "\\" not in name, name
    file = root / name
    assert file.resolve(strict=True) == file and file.is_file() and file.is_relative_to(root), name
    return file.read_bytes()


def read_successor(root):
    assert root.is_absolute() and root.resolve() == root
    prior_blob = read_file(root, PREVIOUS_LEDGER)
    assert measured(prior_blob) == (PREVIOUS_SHA, 5585)
    assert measured(read_file(root, OLD_HELPER)) == (OLD_HELPER_SHA, 1675)
    prior = json.loads(prior_blob)
    assert prior["BaseCommit"] == old.BASE_COMMIT and prior["SourceTreeSHA256"] == old.SOURCE_TREE_SHA256
    previous = {row["Path"]: row for row in prior["Files"]}
    assert len(previous) == len(prior["Files"]) == 19

    blob = read_file(root, LEDGER)
    assert measured(blob)[0] == LEDGER_SHA
    doc = json.loads(blob)
    assert doc["BaseCommit"] == BASE_COMMIT and doc["PreviousLedgerSHA256"] == PREVIOUS_SHA
    assert doc["BaseSourceTreeSHA256"] == old.SOURCE_TREE_SHA256
    assert doc["CurrentSourceTreeSHA256"] == SOURCE_TREE_SHA256
    assert doc["NativeStudioVerified"] is False and doc["SourceOnly"] is True
    delta = {row["Path"]: row for row in doc["Files"]}
    assert len(delta) == len(doc["Files"]) and list(delta) == sorted(delta)
    for path, row in delta.items():
        assert set(row) == {"Path","BaseSHA256","BaseBytes","SHA256","Bytes"}
        assert path.startswith(("docs/","src/","tests/","tools/")) or path == "HANDOFF.md"
        assert row["BaseSHA256"] != row["SHA256"] and (row["BaseSHA256"] is None) == (row["BaseBytes"] is None)
        if row["BaseSHA256"] is None:
            assert path.startswith("tests/"), path
        assert measured(read_file(root, path)) == (row["SHA256"], row["Bytes"]), path

    # Reconstruct the immediate predecessor source tree, not just the oldest
    # tree seen by the extensive existing history checks. New sources are not
    # part of this change. Actual raw assets are checked by those suites.
    before, after = hashlib.sha256(), hashlib.sha256()
    for file in sorted(p for p in (root / "src").rglob("*") if p.is_file()):
        name = file.relative_to(root).as_posix()
        digest, size = measured(read_file(root, name))
        prior_digest, _ = predecessor(delta, name, digest, size)
        before.update(name.encode() + b"\0" + prior_digest.encode() + b"\n")
        after.update(name.encode() + b"\0" + digest.encode() + b"\n")
    assert before.hexdigest() == old.SOURCE_TREE_SHA256
    assert after.hexdigest() == SOURCE_TREE_SHA256

    result = dict(delta)
    for path, prior_row in previous.items():
        old_digest, old_size = predecessor(delta, path, *measured(read_file(root, path)))
        assert (old_digest, old_size) == (prior_row["SHA256"], prior_row["Bytes"]), path
        if path in delta:
            result[path] = dict(delta[path], BaseSHA256=prior_row["BaseSHA256"], BaseBytes=prior_row["BaseBytes"])
        else:
            result[path] = prior_row
    return result
