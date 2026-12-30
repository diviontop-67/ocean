"""Generate exact immutable actual owner visual candidate manifest; no native activation."""
import argparse
import hashlib
import json
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
SOURCE = ROOT / "docs/overhaul/OWNER_AQUARIUM_ACTUAL_VISUAL_CANDIDATE_MANIFEST_V1.json"
OUTPUT = ROOT / "src/aquarium/OwnerAquariumActualVisualManifestData.luau"
SOURCE_SHA256 = "fa9e8bb4e8d7f0773addd5b857a8bc5c860f425266edd9d7f6fea880b5e9d6dc"
LAYOUT_SHA256 = "48300d7101a0b4c16cdae45bd6f058b6f0443e32def18a7de3b6e31452adef6d"

def lua(v, depth=0):
    indent = " " * depth
    if isinstance(v, bool):
        return "true" if v else "false"
    if isinstance(v, (int, float)):
        return repr(v)
    if isinstance(v, str):
        return json.dumps(v, ensure_ascii=True)
    if isinstance(v, list):
        return "{ " + ", ".join(lua(x, depth + 1) for x in v) + " }"
    if isinstance(v, dict):
        return "{\n" + "".join(indent + " [" + json.dumps(k) + "] = " + lua(x, depth + 1) + ",\n" for k, x in sorted(v.items())) + indent + "}"
    raise TypeError(type(v))

def generate():
    raw = SOURCE.read_bytes()
    assert hashlib.sha256(raw).hexdigest() == SOURCE_SHA256
    v = json.loads(raw)
    assert v["NativeCommissioned"] is False and v["LayoutSHA256"] == LAYOUT_SHA256
    assert len(v["Groups"]) == 4534 and v["ExactHistoricalRightsContinuitySHA256"] == "c98124b9daa7009c3d2afb52be1051cbcf74c65b59d1b3ec6ba3f33b828e8a69"
    text = (
        "--!nonstrict\n"
        "-- Generated exact source-only actual visual candidate manifest V1. Never activates native.\n"
        "-- Only proposed independent cosmetic copies; physical sources never culled.\n"
        f"-- Exact JSON SHA256: {SOURCE_SHA256}\n"
        "local function freeze(t)\n"
        " for _,v in pairs(t)do if type(v)==\"table\"then freeze(v)end end\n"
        " return table.freeze(t)\nend\n"
        "return freeze(" + lua(v) + ")\n"
    )
    return text.encode()

if __name__ == "__main__":
    p = argparse.ArgumentParser()
    p.add_argument("--check", action="store_true")
    args = p.parse_args()
    data = generate()
    if args.check:
        assert OUTPUT.read_bytes() == data, "Generated actual visual manifest must match frozen source"
    else:
        OUTPUT.write_bytes(data)
    print("PASS source-only actual visual candidate manifest generated from exact evidence JSON SHA", SOURCE_SHA256)
