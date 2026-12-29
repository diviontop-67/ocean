"""Verify the reviewed runtime delta after art checkpoint 13."""
import hashlib
import json

SOURCE_TREE_SHA256 = "9f59fc1d85f4f4b58f6aebbc0e5173a7ac05658a633e6bdb5662808e3cfd8baf"
BASE_COMMIT = "70403b04c4385bd4cf870ca132fc4c70eb30ae39"


def read_successor(root):
    doc = json.loads((root / "docs/overhaul/V12_RUNTIME_SUCCESSOR.json").read_bytes())
    assert doc["BaseCommit"] == BASE_COMMIT
    assert doc["SourceTreeSHA256"] == SOURCE_TREE_SHA256
    rows = {r["Path"]: r for r in doc["Files"]}
    assert len(rows) == len(doc["Files"]) == 19
    tests = {"tests/test_v12_audio_selection.py", "tests/test_v12_ui_selection.py"}
    other = {"README.md", ".github/workflows/validate.yml", "tests/test_v12_subcapture.luau"}
    assert {p for p in rows if not p.startswith("src/")} == tests | other
    for path, row in rows.items():
        file = root / path
        assert file.resolve().is_relative_to(root) and not file.is_symlink(), path
        assert file.relative_to(root).as_posix() == path and ".." not in file.parts
        data = file.read_bytes()
        assert row["BaseSHA256"] != row["SHA256"], path
        assert (hashlib.sha256(data).hexdigest(), len(data)) == (row["SHA256"], row["Bytes"]), path
    return rows


def current(rows, path, prior):
    if path not in rows:
        return prior
    row = rows[path]
    assert (row["BaseSHA256"], row["BaseBytes"]) == (prior["SHA256"], prior["Bytes"]), path
    return row


def predecessor(rows, path, digest, size):
    if path not in rows:
        return digest, size
    row = rows[path]
    assert (row["SHA256"], row["Bytes"]) == (digest, size), path
    return row["BaseSHA256"], row["BaseBytes"]
