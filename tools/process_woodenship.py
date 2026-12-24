"""Optimize and normalize the user-supplied wooden ship and fishing rod holder GLBs.

- WoodenShip_A.glb: bow rotated to -Z, Y-up, centered pivot, 56-stud length,
  PBR maps re-encoded (basecolor 2048 JPEG, normal/RM 1024 JPEG).
- FishRodHolder_A.glb: grounded pivot (min Y=0), centered XZ, 5-stud width,
  basecolor/normal re-encoded to 1024 JPEG.
Never modifies the source GLBs.
"""
import io
import json
import os
import struct

import numpy as np
from PIL import Image

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
OUT_DIR = os.path.join(ROOT, "assets", "models", "woodenship")
TEX_DIR = os.path.join(OUT_DIR, "textures")
os.makedirs(TEX_DIR, exist_ok=True)


def read_glb(path):
    data = open(path, "rb").read()
    magic, version, length = struct.unpack_from("<4sII", data, 0)
    assert magic == b"glTF" and version == 2
    off = 12
    chunks = []
    while off < length:
        clen, ctype = struct.unpack_from("<II", data, off)
        off += 8
        chunks.append((ctype, data[off:off + clen]))
        off += clen
    j = json.loads(chunks[0][1].decode("utf-8"))
    bin_chunk = chunks[1][1] if len(chunks) > 1 else b""
    return j, bytearray(bin_chunk)


def write_glb(path, j, bin_data):
    while len(bin_data) % 4:
        bin_data.append(0)
    j["buffers"] = [{"byteLength": len(bin_data)}]
    jbytes = json.dumps(j, separators=(",", ":")).encode("utf-8")
    while len(jbytes) % 4:
        jbytes += b" "
    total = 12 + 8 + len(jbytes) + 8 + len(bin_data)
    with open(path, "wb") as f:
        f.write(struct.pack("<4sII", b"glTF", 2, total))
        f.write(struct.pack("<II", len(jbytes), 0x4E4F534A))
        f.write(jbytes)
        f.write(struct.pack("<II", len(bin_data), 0x004E4942))
        f.write(bin_data)


def accessor_array(j, bin_data, acc_index):
    acc = j["accessors"][acc_index]
    bv = j["bufferViews"][acc["bufferView"]]
    comps = {"SCALAR": 1, "VEC2": 2, "VEC3": 3, "VEC4": 4}[acc["type"]]
    dtype = {5126: np.float32, 5125: np.uint32, 5123: np.uint16, 5121: np.uint8}[acc["componentType"]]
    start = bv.get("byteOffset", 0) + acc.get("byteOffset", 0)
    count = acc["count"]
    stride = bv.get("byteStride", 0) or comps * np.dtype(dtype).itemsize
    if stride == comps * np.dtype(dtype).itemsize:
        arr = np.frombuffer(bin_data, dtype=dtype, count=count * comps, offset=start).reshape(count, comps).astype(np.float32 if dtype == np.float32 else np.int64).copy()
    else:
        arr = np.zeros((count, comps), dtype=np.float32)
        item = comps * np.dtype(dtype).itemsize
        for i in range(count):
            arr[i] = np.frombuffer(bin_data, dtype=dtype, count=comps, offset=start + i * stride)
    return arr, acc, bv


def write_accessor_array(j, bin_data, acc_index, arr):
    acc = j["accessors"][acc_index]
    bv = j["bufferViews"][acc["bufferView"]]
    comps = {"SCALAR": 1, "VEC2": 2, "VEC3": 3, "VEC4": 4}[acc["type"]]
    dtype = {5126: np.float32, 5125: np.uint32, 5123: np.uint16, 5121: np.uint8}[acc["componentType"]]
    start = bv.get("byteOffset", 0) + acc.get("byteOffset", 0)
    stride = bv.get("byteStride", 0) or comps * np.dtype(dtype).itemsize
    raw = arr.astype(dtype).tobytes()
    if stride == comps * np.dtype(dtype).itemsize:
        bin_data[start:start + len(raw)] = raw
    else:
        item = comps * np.dtype(dtype).itemsize
        for i in range(arr.shape[0]):
            bin_data[start + i * stride:start + i * stride + item] = raw[i * item:(i + 1) * item]
    acc["min"] = [float(x) for x in arr.min(axis=0)]
    acc["max"] = [float(x) for x in arr.max(axis=0)]


def image_bytes(j, bin_data, img):
    bv = j["bufferViews"][img["bufferView"]]
    off = bv.get("byteOffset", 0)
    return bytes(bin_data[off:off + bv["byteLength"]])


def reencode(data, out_path, size, quality=90, force_rgb=True):
    im = Image.open(io.BytesIO(data))
    if force_rgb:
        im = im.convert("RGB")
    if im.size != (size, size):
        im = im.resize((size, size), Image.LANCZOS)
    im.save(out_path, "JPEG", quality=quality, optimize=True)
    return open(out_path, "rb").read(), im.size


def optimize_glb(src, dst, transforms, texture_specs, manifest_extra):
    j, bin_data = read_glb(src)
    prim = j["meshes"][0]["primitives"][0]
    pos_idx = prim["attributes"]["POSITION"]
    norm_idx = prim["attributes"].get("NORMAL")
    # triangles count
    if "indices" in prim:
        tris = j["accessors"][prim["indices"]]["count"] // 3
    else:
        tris = j["accessors"][pos_idx]["count"] // 3
    pos, _, _ = accessor_array(j, bin_data, pos_idx)
    pos2 = transforms(pos.astype(np.float64)).astype(np.float32)
    write_accessor_array(j, bin_data, pos_idx, pos2)
    if norm_idx is not None:
        nrm, _, _ = accessor_array(j, bin_data, norm_idx)
        nrm2 = transforms(nrm.astype(np.float64), normal=True)
        nrm2 /= np.maximum(np.linalg.norm(nrm2, axis=1, keepdims=True), 1e-8)
        write_accessor_array(j, bin_data, norm_idx, nrm2.astype(np.float32))

    # Replace image bufferViews.
    replacements = {}
    img_info = {}
    for img in j.get("images", []):
        name = (img.get("name") or "").lower()
        spec = None
        for key, s in texture_specs.items():
            if key in name:
                spec = s
                break
        if spec is None:
            continue
        raw = image_bytes(j, bin_data, img)
        out_tex = os.path.join(TEX_DIR, spec["out"])
        new_bytes, dims = reencode(raw, out_tex, spec["size"], spec.get("quality", 90), spec.get("rgb", True))
        replacements[img["bufferView"]] = new_bytes
        img["mimeType"] = "image/jpeg"
        img["name"] = spec["out"]
        img_info[spec["out"]] = {"size": list(dims), "bytes": len(new_bytes)}

    # Rebuild binary buffer with aligned bufferViews.
    new_bin = bytearray()
    old_views = j["bufferViews"]
    new_views = []
    for idx, bv in enumerate(old_views):
        off = bv.get("byteOffset", 0)
        data = replacements.get(idx, bytes(bin_data[off:off + bv["byteLength"]]))
        while len(new_bin) % 4:
            new_bin.append(0)
        nbv = dict(bv)
        nbv["byteOffset"] = len(new_bin)
        nbv["byteLength"] = len(data)
        new_bin.extend(data)
        new_views.append(nbv)
    j["bufferViews"] = new_views
    write_glb(dst, j, new_bin)

    info = {
        "logicalKey": manifest_extra["logicalKey"],
        "file": os.path.relpath(dst, ROOT).replace("\\", "/"),
        "source": os.path.relpath(src, ROOT).replace("\\", "/"),
        "sourceTouched": False,
        "triangles": tris,
        "vertices": int(pos2.shape[0]),
        "bboxMin": [round(float(v), 4) for v in pos2.min(axis=0)],
        "bboxMax": [round(float(v), 4) for v in pos2.max(axis=0)],
        "dimensions": [round(float(v), 4) for v in (pos2.max(axis=0) - pos2.min(axis=0))],
        "glbBytes": os.path.getsize(dst),
        "textures": img_info,
    }
    info.update(manifest_extra.get("meta", {}))
    return info


def ship_transform(arr, normal=False):
    if normal:
        out = arr.copy()
        out[:, 0] = -out[:, 0]
        out[:, 2] = -out[:, 2]
        return out
    # Raw: bow at +Z, Y-up, Y in [0, 0.6746], length 1.0 along Z.
    out = arr.copy()
    out[:, 0] = -out[:, 0] * 56.0
    out[:, 2] = -out[:, 2] * 56.0
    out[:, 1] = out[:, 1] * 56.0 - 0.6746458411216736 * 56.0 * 0.5
    return out


def holder_transform(arr, normal=False):
    if normal:
        return arr.copy()
    return arr.copy() * 5.0


ship = optimize_glb(
    os.path.join(ROOT, "woodenshipfr.glb"),
    os.path.join(OUT_DIR, "WoodenShip_A.glb"),
    ship_transform,
    {
        "basecolor": {"out": "woodenship_basecolor_2048.jpg", "size": 2048, "quality": 88},
        "normal": {"out": "woodenship_normal_1024.jpg", "size": 1024, "quality": 92},
        "rm": {"out": "woodenship_orm_1024.jpg", "size": 1024, "quality": 90},
    },
    {
        "logicalKey": "WoodenShip_A",
        "meta": {
            "front": "-Z",
            "up": "+Y",
            "pivot": "centre",
            "units": "studs",
            "lengthStuds": 56.0,
            "attachMetadata": {
                "AttachYawDegrees": 0,
                "AttachDeckY": 2.2,
                "AttachProbePlaneY": -8.6,
                "AttachWaterlineLocalY": -5.4,
                "AttachDraft": 3.2,
                "rootLocalYAboveBottom": 9.444,
                "waterlineHeightAboveBottomStuds": 4.044,
                "waterlineBelowCenterStuds": 14.844,
                "gameplayLengthStuds": 56.0,
                "gameplayBeamStuds": 19.615,
                "gameplayHeightStuds": 37.78,
                "note": "Bow was +Z in source; rotated 180 about Y. Centered bbox pivot. Main deck peak at ~0.31 of height; sterncastle rises to ~0.56 height. Title scale ~0.8 recommended; waterline center offset = 14.844 * scale."
            },
        },
    },
)

holder = optimize_glb(
    os.path.join(ROOT, "fishrodholder.glb"),
    os.path.join(OUT_DIR, "FishRodHolder_A.glb"),
    holder_transform,
    {
        "basecolor": {"out": "fishrodholder_basecolor_1024.jpg", "size": 1024, "quality": 88},
        "normal": {"out": "fishrodholder_normal_1024.jpg", "size": 1024, "quality": 92},
    },
    {
        "logicalKey": "FishRodHolder_A",
        "meta": {
            "front": "-Z",
            "up": "+Y",
            "pivot": "base",
            "units": "studs",
            "widthStuds": 5.0,
            "note": "Grounded on min Y=0, centered XZ, scaled x5 (5.0 wide x 2.50 high x 1.55 deep). Wall/deck-mounted wooden rod rack."
        },
    },
)

manifest = {
    "generator": "tools/process_woodenship.py",
    "sourceTouched": False,
    "ship": ship,
    "rodHolder": holder,
    "rod": {
        "logicalKey": "FishingRod_Basic_A",
        "file": "assets/models/underwater/equipment/FishingRod_Basic_A.glb",
        "lods": {"0": "assets/models/underwater/equipment/FishingRod_Basic_A.glb", "1": "assets/models/underwater/equipment/FishingRod_Basic_A_LOD1.glb"},
        "note": "Already processed previously (6.5 studs long, grip pivot, rod extends -Z, arcs +Y, LOD1 available)."
    },
}
with open(os.path.join(OUT_DIR, "woodenship_manifest.json"), "w", encoding="utf-8") as f:
    json.dump(manifest, f, indent=2)
print("SHIP", json.dumps(ship))
print("HOLDER", json.dumps(holder))
