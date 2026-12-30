"""Generate exact immutable source-only modular layout data; no native activation."""
import argparse
import hashlib
import json
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
SOURCE = ROOT / "docs/overhaul/OWNER_LARGE_MODULAR_LAYOUT_POLICY_INPUT_V2.json"
OUTPUT = ROOT / "src/aquarium/OwnerAquariumModularLayoutData.luau"
SOURCE_SHA256 = "a5ba54ec6b353de10790c785b86971dbf83fe31fcab494ea8d1d780ae5aad48c"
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
    assert len(v["Floors"]) == 5 and len(v["Defaults"]) == 34
    text = (
        "--!nonstrict\n"
        "-- Generated exact source-only measured layout V2. Never activates native.\n"
        "-- Layout-only candidate: no user-fixed placements, prices, grants or boot.\n"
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
        assert OUTPUT.read_bytes() == data, "Generated exact modular layout must match frozen source"
    else:
        OUTPUT.write_bytes(data)
    print("PASS source-only modular layout generated from exact measured V2 JSON SHA", SOURCE_SHA256)
