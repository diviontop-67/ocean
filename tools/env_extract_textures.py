#!/usr/bin/env python3
"""Extract embedded textures from source GLBs and write resized runtime maps.

Usage: python tools/env_extract_textures.py <out_dir>
Outputs per-asset <name>_<slot>_<res>.<ext> and a manifest of sources.
"""
import io, json, os, struct, sys
from PIL import Image

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
SOURCES = {
    "lighthouse": {"glb": "lighthouse.glb", "slots": {"basecolor": ("jpg", 1024, 512), "rm": ("jpg", 1024, 512), "normal": ("jpg", 1024, 512)}},
    "hut": {"glb": "hut.glb", "slots": {"basecolor": ("jpg", 1024, 512), "normal": ("jpg", 1024, 512)}},
    "ship": {"glb": "shipreplacement.glb", "slots": {"basecolor": ("jpg", 1024, 512), "normal": ("jpg", 1024, 512)}},
    "frame": {"glb": "frame.glb", "slots": {"basecolor": ("png", 1024, 512), "normal": ("png", 1024, 512), "metallic_roughness": ("png", 1024, 512)}},
}

def read_glb(path):
    b = open(path, "rb").read()
    magic, ver, length = struct.unpack("<III", b[:12])
    assert magic == 0x46546C67, path
    off, js, bin_ = 12, None, b""
    while off < length:
        clen, ctype = struct.unpack("<I4s", b[off:off + 8])
        data = b[off + 8:off + 8 + clen]
        if ctype == b"JSON":
            js = json.loads(data)
        elif ctype == b"BIN\x00":
            bin_ = data
        off += 8 + clen
    return js, bin_

def extract(name, out_dir):
    cfg = SOURCES[name]
    js, bin_ = read_glb(os.path.join(ROOT, cfg["glb"]))
    mat = js["materials"][0]
    pbr = mat.get("pbrMetallicRoughness", {})
    binding = {
        "basecolor": pbr.get("baseColorTexture", {}).get("index"),
        "metallic_roughness": pbr.get("metallicRoughnessTexture", {}).get("index"),
        "rm": pbr.get("metallicRoughnessTexture", {}).get("index"),
        "normal": mat.get("normalTexture", {}).get("index"),
    }
    out = {"source": cfg["glb"], "sourceBytes": os.path.getsize(os.path.join(ROOT, cfg["glb"])), "images": [], "maps": {}}
    slot_dir = os.path.join(out_dir, name)
    os.makedirs(slot_dir, exist_ok=True)
    for img_def in js.get("images", []):
        bv = js["bufferViews"][img_def["bufferView"]]
        raw = bin_[bv.get("byteOffset", 0):bv.get("byteOffset", 0) + bv["byteLength"]]
        im = Image.open(io.BytesIO(raw))
        out["images"].append({"name": img_def.get("name"), "mime": img_def.get("mimeType"), "size": list(im.size), "mode": im.mode, "bytes": len(raw)})
    for slot, (ext, hero, lod1) in cfg["slots"].items():
        idx = binding.get(slot)
        assert idx is not None, f"{name}: no {slot} binding"
        img_def = js["images"][js["textures"][idx]["source"]]
        bv = js["bufferViews"][img_def["bufferView"]]
        raw = bin_[bv.get("byteOffset", 0):bv.get("byteOffset", 0) + bv["byteLength"]]
        im = Image.open(io.BytesIO(raw))
        mode = "RGB" if slot in ("basecolor", "rm", "metallic_roughness", "normal") else None
        if im.mode in ("RGBA", "P", "L", "LA") and slot in ("basecolor", "rm", "metallic_roughness"):
            im = im.convert("RGB")
        if slot == "normal" and im.mode != "RGB":
            im = im.convert("RGB")
        files = {}
        for label, res in (("hero", hero), ("lod1", lod1)):
            im2 = im.resize((res, res), Image.LANCZOS)
            fn = f"{slot}_{label}_{res}.{ext}"
            p = os.path.join(slot_dir, fn)
            if ext == "jpg":
                im2.save(p, "JPEG", quality=88, optimize=True)
            else:
                im2.save(p, "PNG", optimize=True)
            files[label] = {"file": f"{name}/{fn}", "size": [res, res], "bytes": os.path.getsize(p)}
        out["maps"][slot] = files
    return out

def main():
    out_dir = sys.argv[1] if len(sys.argv) > 1 else os.path.join(ROOT, "assets/models/_build_environment/textures")
    os.makedirs(out_dir, exist_ok=True)
    summary = {}
    for name in SOURCES:
        summary[name] = extract(name, out_dir)
    with open(os.path.join(out_dir, "extracted.json"), "w") as f:
        json.dump(summary, f, indent=2)
    print(json.dumps(summary, indent=2))

if __name__ == "__main__":
    main()
