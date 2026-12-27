"""Archived malformed exports stay original; extensions describe actual data."""
import hashlib
import json
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
specs = {
    "_ocean_look_uploads.psv": ("f41df0c812999524da182d9c5eb3017c3f47124f8e200ac3fa279f89c4bcc91c", 6),
    "_sky_v6_roblox_uploads.psv": ("dc7a35dcc58c9f120ee1af9cfab4ff203f31c461facb21a2620326239fb58300", 4),
}
for name, (sha, number) in specs.items():
    archive = ROOT / name
    data = archive.read_bytes()
    assert hashlib.sha256(data).hexdigest() == sha, f"Original upload log bytes changed: {name}"
    records = [row.split(b"|") for row in data.splitlines()]
    assert len(records) == number and all(len(row) == 9 and row[0] == b"OK" for row in records)
    assert not archive.with_suffix(".jsonl").exists(), "misleading JSONL extension restored"

raw = ROOT / "archive/uploads/perms.raw.txt"
data = raw.read_bytes()
assert hashlib.sha256(data).hexdigest() == "0e9f49378ea5eaa7670f9a7fe1c3a357b35e07d792151bb27db20b3853568115"
assert not raw.with_name("perms.json").exists(), "do not claim an unverified historical export is JSON"
try:
    json.loads(data)
except json.JSONDecodeError:
    pass
else:
    raise AssertionError("Original evidence unexpectedly changed")
ledger = json.loads((ROOT / "records/asset_ids/_asset_ids_ocean_looks.json").read_text())
assert "_ocean_look_uploads.psv" in json.dumps(ledger)
assert (ROOT / "_ocean_look_uploads.psv").is_file()
print("PASS exact raw permission quarantine and 10 byte-identical PSV records, valid historical ledger reference")
