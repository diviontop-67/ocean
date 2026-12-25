"""Process the six custom marine source GLBs into runtime-optimized Roblox assets.

TEMPEST TIDE - Agent C (Asset Pipeline).

Pipeline:
  1. Parse each root GLB, extract its embedded textures and re-encode them with PIL
     to assets/models/underwater/textures/custom/ (hero 1024, LOD1 512, LOD2 256).
  2. Invoke Blender 5.3 in background with assets/models/_build_custom_marine/
     build_runtime_assets.py to rotate/pivot/scale, decimate into the frozen
     triangle windows, rebuild clean PBR materials and export self-contained GLBs.
  3. Re-import every exported GLB in Blender (in the build script) and re-parse the
     GLB binary here; both must agree on triangle/vertex counts and bbox.
  4. Additively extend assets/models/underwater/asset_manifest.json, write
     custom_marine_upload_manifest.json and records/asset_ids/assets_custom_marine.json.

Usage:  python tools/process_custom_marine_assets.py [--skip-blender]
Never modifies the root source GLBs or existing manifest entries.
"""
import argparse
import datetime
import hashlib
import io
import json
import os
import struct
import subprocess
import sys
import tempfile

from PIL import Image

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
UW_DIR = os.path.join(ROOT, "assets", "models", "underwater")
TEX_DIR = os.path.join(UW_DIR, "textures", "custom")
BUILD_DIR = os.path.join(ROOT, "assets", "models", "_build_custom_marine")
BUILD_SCRIPT = os.path.join(BUILD_DIR, "build_runtime_assets.py")
MANIFEST_PATH = os.path.join(UW_DIR, "asset_manifest.json")
UPLOAD_MANIFEST_PATH = os.path.join(UW_DIR, "custom_marine_upload_manifest.json")
RECORDS_PATH = os.path.join(ROOT, "records", "asset_ids", "assets_custom_marine.json")
BLENDER = r"C:/Program Files/Blender Foundation/Blender 5.3/blender.exe"

ASSETS = [
    {
        "key": "FishingRod_Basic_A",
        "slug": "fishingrod_basic_a",
        "category": "equipment",
        "folder": "equipment",
        "source": "fishing rod.glb",
        "mode": "rod",
        "rotationZ": 90.0,
        "targetLength": 6.5,
        "gripFractionFromButt": 0.18,
        "uvLayer": "UVMap",
        "materialName": "fishingrod_basic",
        "roughness": 0.88,
        "metallic": 0.05,
        "sourceImages": {
            "albedo": "fishing_rod_basecolor.jpg",
            "normal": "fishing_rod_normal.jpg",
            "orm": "fishing_rod_rm.jpg",
        },
        "lods": [
            {"suffix": "", "lod": 0, "target": 5000, "range": (4000, 6000), "texSize": 1024, "withOrm": True},
            {"suffix": "_LOD1", "lod": 1, "target": 2000, "range": (1500, 2500), "texSize": 512, "withOrm": False},
        ],
        "ids": {"itemId": "fishing_rod_basic"},
        "displayName": "Fishing Rod - Basic A",
        "description": "Hero bamboo fishing rod with reel, line and hook. Grip pivot at origin; rod extends toward -Z, arcs +Y, hook hangs below tip. Static mesh.",
    },
    {
        "key": "Fish_LongBass_A",
        "slug": "fish_longbass_a",
        "category": "fauna",
        "folder": "fauna",
        "source": "longbass.glb",
        "mode": "centre",
        "rotationZ": 90.0,
        "targetLength": 4.5,
        "uvLayer": "UVMap",
        "materialName": "fish_longbass",
        "roughness": 0.65,
        "metallic": 0.0,
        "sourceImages": {
            "albedo": "bass_fish_3d_model_Clone1_basecolor.jpg",
            "normal": "bass_fish_3d_model_Clone1_normal.jpg",
        },
        "lods": [
            {"suffix": "", "lod": 0, "target": 3600, "range": (2500, 5000), "texSize": 1024},
            {"suffix": "_LOD1", "lod": 1, "target": 1000, "range": (800, 1200), "texSize": 512},
            {"suffix": "_LOD2", "lod": 2, "target": 260, "range": (150, 350), "texSize": 256},
        ],
        "ids": {"speciesId": "longbass"},
        "displayName": "Long Bass",
        "description": "Long slender bass game fish, preserved fins. Centered pivot, +Y up, -Z forward.",
        "recommendedStudLength": 4.5,
    },
    {
        "key": "Fish_LargemouthBass_A",
        "slug": "fish_largemouthbass_a",
        "category": "fauna",
        "folder": "fauna",
        "source": "largemouthbass.glb",
        "mode": "centre",
        "rotationZ": -90.0,
        "targetLength": 4.2,
        "uvLayer": "UVMap",
        "materialName": "fish_largemouthbass",
        "roughness": 0.65,
        "metallic": 0.0,
        "sourceImages": {
            "albedo": "largemouth_bass_3d_model_Clone1_basecolor.jpg",
            "normal": "largemouth_bass_3d_model_Clone1_normal.jpg",
        },
        "lods": [
            {"suffix": "", "lod": 0, "target": 4200, "range": (2500, 5000), "texSize": 1024},
            {"suffix": "_LOD1", "lod": 1, "target": 1100, "range": (800, 1200), "texSize": 512},
            {"suffix": "_LOD2", "lod": 2, "target": 280, "range": (150, 350), "texSize": 256},
        ],
        "ids": {"speciesId": "largemouthbass"},
        "displayName": "Largemouth Bass",
        "description": "Chunky largemouth bass with red fins and open mouth. Centered pivot, +Y up, -Z forward.",
        "recommendedStudLength": 4.2,
    },
    {
        "key": "Fish_Koi_A",
        "slug": "fish_koi_a",
        "category": "fauna",
        "folder": "fauna",
        "source": "koifish.glb",
        "mode": "centre",
        "rotationZ": 90.0,
        "targetLength": 3.0,
        "uvLayer": "UVMap",
        "materialName": "fish_koi",
        "roughness": 0.60,
        "metallic": 0.0,
        "sourceImages": {
            "albedo": "koi_fish_3d_model_Clone1_basecolor.jpg",
            "normal": "koi_fish_3d_model_Clone1_normal.jpg",
        },
        "lods": [
            {"suffix": "", "lod": 0, "target": 3400, "range": (2500, 5000), "texSize": 1024},
            {"suffix": "_LOD1", "lod": 1, "target": 1000, "range": (800, 1200), "texSize": 512},
            {"suffix": "_LOD2", "lod": 2, "target": 240, "range": (150, 350), "texSize": 256},
        ],
        "ids": {"speciesId": "koi"},
        "displayName": "Koi Fish",
        "description": "Red-and-white koi in an arched leaping pose. Centered pivot, +Y up, head toward -Z.",
        "recommendedStudLength": 3.0,
    },
    {
        "key": "Fish_ReefFish_A",
        "slug": "fish_reeffish_a",
        "category": "fauna",
        "folder": "fauna",
        "source": "realisticfish1.glb",
        "mode": "centre",
        "rotationZ": 0.0,
        "targetLength": 2.6,
        "uvLayer": "UVMap.002",
        "materialName": "fish_reeffish",
        "roughness": 0.20,
        "metallic": 0.0,
        "sourceImages": {
            "albedo": "realisticfish1_basecolor.jpg",
            "normal": "realisticfish1_normal.jpg",
            "orm": "realisticfish1_rm.png",
        },
        "lods": [
            {"suffix": "", "lod": 0, "target": 4200, "range": (2500, 5000), "texSize": 1024, "withOrm": True},
            {"suffix": "_LOD1", "lod": 1, "target": 1100, "range": (800, 1200), "texSize": 512, "withOrm": False},
            {"suffix": "_LOD2", "lod": 2, "target": 300, "range": (150, 350), "texSize": 256, "withOrm": False},
        ],
        "ids": {"speciesId": "reef_fish"},
        "displayName": "Reef Fish (Realisticfish1)",
        "description": "Mottled realistic reef fish (source realisticfish1.glb) with wet-sheen roughness map on hero. Centered pivot, +Y up, -Z forward.",
        "recommendedStudLength": 2.6,
    },
    {
        "key": "Coral_ReefCluster_A",
        "slug": "coral_reefcluster_a",
        "category": "coral",
        "folder": "coral",
        "source": "coralreef.glb",
        "mode": "base",
        "rotationZ": 180.0,
        "targetHeight": 16.0,
        "uvLayer": "UVMap",
        "materialName": "coral_reefcluster",
        "roughness": 0.85,
        "metallic": 0.0,
        "sourceImages": {
            "albedo": "coralreef_basecolor.jpg",
            "normal": "coralreef_normal.jpg",
        },
        "lods": [
            {"suffix": "", "lod": 0, "target": 5200, "range": (4000, 6000), "texSize": 1024},
            {"suffix": "_LOD1", "lod": 1, "target": 1600, "range": (1000, 2000), "texSize": 512},
        ],
        "ids": {"clusterId": "coral_reef"},
        "displayName": "Reef Coral Cluster",
        "description": "Mixed branching/sea-fan coral reef centerpiece on rock base. Grounded base pivot (min Y=0, XY centered), +Y up, front faces -Z. Sized for a 12-20 stud reef centerpiece.",
        "recommendedStudHeight": 16.0,
    },
]


# ----------------------------------------------------------------------------- GLB helpers
def read_glb(path):
    with open(path, "rb") as f:
        data = f.read()
    magic, version, length = struct.unpack("<4sII", data[:12])
    if magic != b"glTF":
        raise RuntimeError("not a GLB: %s" % path)
    off = 12
    chunks = []
    while off < length:
        clen, ctype = struct.unpack("<II", data[off:off + 8])
        chunks.append((ctype, data[off + 8:off + 8 + clen]))
        off += 8 + clen
    j = json.loads(chunks[0][1].decode("utf-8"))
    bin_chunk = b""
    for ctype, cdata in chunks[1:]:
        if ctype == 0x004E4942:
            bin_chunk = cdata
            break
    return j, bin_chunk, data


def glb_stats(path):
    j, binary, data = read_glb(path)
    tris = 0
    verts = 0
    mn = [1e18, 1e18, 1e18]
    mx = [-1e18, -1e18, -1e18]
    for mesh in j.get("meshes", []):
        for prim in mesh.get("primitives", []):
            pos = j["accessors"][prim["attributes"]["POSITION"]]
            verts += pos["count"]
            if "indices" in prim:
                tris += j["accessors"][prim["indices"]]["count"] // 3
            else:
                tris += pos["count"] // 3
            for i in range(3):
                mn[i] = min(mn[i], pos["min"][i])
                mx[i] = max(mx[i], pos["max"][i])
    images = []
    for im in j.get("images", []):
        entry = {"name": im.get("name"), "mimeType": im.get("mimeType"), "embedded": "bufferView" in im}
        if "bufferView" in im:
            bv = j["bufferViews"][im["bufferView"]]
            start = bv.get("byteOffset", 0)
            raw = binary[start:start + bv["byteLength"]]
            with Image.open(io.BytesIO(raw)) as pil:
                entry["width"], entry["height"] = pil.size
            entry["bytes"] = len(raw)
        images.append(entry)
    mats = j.get("materials", [])
    mat_info = []
    for m in mats:
        pbr = m.get("pbrMetallicRoughness", {})
        mat_info.append({
            "name": m.get("name"),
            "baseColorTexture": "baseColorTexture" in pbr,
            "normalTexture": "normalTexture" in m,
            "metallicRoughnessTexture": "metallicRoughnessTexture" in pbr,
            "roughnessFactor": pbr.get("roughnessFactor", 1.0),
            "metallicFactor": pbr.get("metallicFactor", 1.0),
        })
    return {
        "triangles": tris,
        "vertices": verts,
        "bboxMin": [round(v, 4) for v in mn],
        "bboxMax": [round(v, 4) for v in mx],
        "dimensions": {"x": round(mx[0] - mn[0], 3), "y": round(mx[1] - mn[1], 3), "z": round(mx[2] - mn[2], 3)},
        "glbBytes": len(data),
        "sha256": hashlib.sha256(data).hexdigest(),
        "sha256_16": hashlib.sha256(data).hexdigest()[:16],
        "images": images,
        "materials": mat_info,
        "extensionsUsed": j.get("extensionsUsed", []),
        "generator": j.get("asset", {}).get("generator"),
    }


# ----------------------------------------------------------------------------- textures
def extract_source_images(src_path):
    j, binary, _ = read_glb(src_path)
    out = {}
    for im in j.get("images", []):
        if "bufferView" not in im:
            continue
        bv = j["bufferViews"][im["bufferView"]]
        start = bv.get("byteOffset", 0)
        raw = binary[start:start + bv["byteLength"]]
        out[im.get("name")] = Image.open(io.BytesIO(raw)).convert("RGB")
    return out


def texture_filename(slug, role, lod):
    prefix = slug if lod == 0 else "%s_lod%d" % (slug, lod)
    ext = "jpg" if role == "albedo" else "png"
    return "%s_%s.%s" % (prefix, role, ext)


def prepare_textures(asset, src_images):
    """Returns {variantKey: {role: {"abs": abspath, "rel": path relative to UW_DIR, "bytes": n, "size": [w,h]}}}"""
    os.makedirs(TEX_DIR, exist_ok=True)
    result = {}
    for lod_cfg in asset["lods"]:
        vkey = asset["key"] + lod_cfg["suffix"]
        size = lod_cfg["texSize"]
        roles = ["albedo", "normal"]
        if lod_cfg.get("withOrm"):
            roles.append("orm")
        entry = {}
        for role in roles:
            src_name = asset["sourceImages"][role]
            if src_name not in src_images:
                raise RuntimeError("%s: source image %s not found (have %s)" % (asset["source"], src_name, list(src_images)))
            im = src_images[src_name]
            if im.size != (size, size):
                im = im.resize((size, size), Image.LANCZOS)
            fn = texture_filename(asset["slug"], role, lod_cfg["lod"])
            dst = os.path.join(TEX_DIR, fn)
            if role == "albedo":
                im.save(dst, "JPEG", quality=88, optimize=True)
            else:
                im.save(dst, "PNG", optimize=True)
            entry[role] = {
                "abs": dst.replace("\\", "/"),
                "rel": "textures/custom/" + fn,
                "bytes": os.path.getsize(dst),
                "size": [size, size],
                "sourceImage": src_name,
            }
        result[vkey] = entry
    return result


# ----------------------------------------------------------------------------- build config
def make_build_config():
    tex_by_variant = {}
    cfg = {"variants": []}
    sources = {}
    for asset in ASSETS:
        src_path = os.path.join(ROOT, asset["source"])
        with open(src_path, "rb") as f:
            src_bytes = f.read()
        src_sha = hashlib.sha256(src_bytes).hexdigest()
        sources[asset["source"]] = {"bytes": len(src_bytes), "sha256": src_sha}
        src_images = extract_source_images(src_path)
        texs = prepare_textures(asset, src_images)
        tex_by_variant.update(texs)
        all_rel = {asset["key"] + lc["suffix"]: os.path.join(asset["folder"], asset["key"] + lc["suffix"] + ".glb").replace("\\", "/")
                   for lc in asset["lods"]}
        for lc in asset["lods"]:
            vkey = asset["key"] + lc["suffix"]
            out_rel = all_rel[vkey]
            out_abs = os.path.join(UW_DIR, out_rel).replace("\\", "/")
            v = {
                "key": vkey,
                "sourcePath": src_path.replace("\\", "/"),
                "outPath": out_abs,
                "mode": asset["mode"],
                "rotationZ": asset["rotationZ"],
                "uvLayer": asset["uvLayer"],
                "materialName": asset["materialName"],
                "roughness": asset["roughness"],
                "metallic": asset["metallic"],
                "target": lc["target"],
                "range": list(lc["range"]),
                "textures": {r: tex_by_variant[vkey][r]["abs"] for r in tex_by_variant[vkey]},
            }
            if "targetLength" in asset:
                v["targetLength"] = asset["targetLength"]
            if "targetHeight" in asset:
                v["targetHeight"] = asset["targetHeight"]
            if "gripFractionFromButt" in asset:
                v["gripFractionFromButt"] = asset["gripFractionFromButt"]
            cfg["variants"].append(v)
    return cfg, sources, tex_by_variant


# ----------------------------------------------------------------------------- verification
def verify_variant(asset, lc, vkey, out_rel, report_res, tex_entry):
    out_abs = os.path.join(UW_DIR, out_rel)
    st = glb_stats(out_abs)
    lo, hi = lc["range"]
    checks = []
    if not (lo <= st["triangles"] <= hi):
        raise RuntimeError("%s: triangles %d outside [%d,%d]" % (vkey, st["triangles"], lo, hi))
    if report_res["triangles"] != st["triangles"]:
        raise RuntimeError("%s: Blender reload tris %d != GLB %d" % (vkey, report_res["triangles"], st["triangles"]))
    if report_res["vertices"] != st["vertices"]:
        raise RuntimeError("%s: Blender reload verts %d != GLB %d" % (vkey, report_res["vertices"], st["vertices"]))
    for i in range(3):
        if abs(report_res["bboxMin"][i] - st["bboxMin"][i]) > 0.002 or abs(report_res["bboxMax"][i] - st["bboxMax"][i]) > 0.002:
            raise RuntimeError("%s: bbox mismatch Blender %s vs GLB %s" % (vkey, report_res["bboxMin"], st["bboxMin"]))
    # textures embedded + within budget
    if not st["images"]:
        raise RuntimeError("%s: no embedded images" % vkey)
    for im in st["images"]:
        if not im["embedded"]:
            raise RuntimeError("%s: external image %s" % (vkey, im["name"]))
        if im.get("width", 0) > lc["texSize"] or im.get("height", 0) > lc["texSize"]:
            raise RuntimeError("%s: embedded image %s exceeds %d" % (vkey, im, lc["texSize"]))
    mat = st["materials"][0] if st["materials"] else {}
    if not mat.get("baseColorTexture") or not mat.get("normalTexture"):
        raise RuntimeError("%s: missing baseColor/normal texture in material %s" % (vkey, mat))
    expect_orm = bool(lc.get("withOrm"))
    if bool(mat.get("metallicRoughnessTexture")) != expect_orm:
        raise RuntimeError("%s: metallicRoughnessTexture=%s expected %s (mat=%s)" % (vkey, mat.get("metallicRoughnessTexture"), expect_orm, mat))
    # orientation / pivot checks (allow small decimation drift, larger on LODs)
    mn, mx = st["bboxMin"], st["bboxMax"]
    lod = int(lc.get("lod", 0) or 0)
    if asset["mode"] == "rod":
        if abs((mx[2] - mn[2]) - asset["targetLength"]) > 0.25:
            raise RuntimeError("%s: rod length %.3f != %.3f" % (vkey, mx[2] - mn[2], asset["targetLength"]))
        anc = report_res["anchors"]
        if max(abs(v) for v in anc["grip"]) > 0.05:
            raise RuntimeError("%s: grip anchor not at origin: %s" % (vkey, anc["grip"]))
        if not (mn[2] < -asset["targetLength"] * 0.6 and mx[2] > 0):
            raise RuntimeError("%s: rod does not extend toward -Z from grip: z %s..%s" % (vkey, mn[2], mx[2]))
        if not (mx[1] > 1.0 and mx[1] > abs(mn[1])):
            raise RuntimeError("%s: rod not +Y up: y %s..%s" % (vkey, mn[1], mx[1]))
    elif asset["mode"] == "centre":
        cx, cy, cz = ((mn[i] + mx[i]) * 0.5 for i in range(3))
        # Decimation redistributes vertices, so the bbox center drifts more on
        # coarser LODs; allow a small fraction of the asset's largest dimension.
        maxDim = max(mx[i] - mn[i] for i in range(3))
        centerTol = max(0.15, maxDim * (0.09 if lod >= 2 else 0.03)) if lod > 0 else 0.06
        if max(abs(cx), abs(cy), abs(cz)) > centerTol:
            raise RuntimeError("%s: not centered at origin: %s..%s (tol %.3f)" % (vkey, mn, mx, centerTol))
        lenTol = max(0.25, asset["targetLength"] * (0.18 if lod >= 2 else 0.08))
        if abs((mx[2] - mn[2]) - asset["targetLength"]) > lenTol:
            raise RuntimeError("%s: length %.3f != %.3f" % (vkey, mx[2] - mn[2], asset["targetLength"]))
    elif asset["mode"] == "base":
        if abs(mn[1]) > 0.25:
            raise RuntimeError("%s: base not grounded: minY=%.4f" % (vkey, mn[1]))
        cx, cz = (mn[0] + mx[0]) * 0.5, (mn[2] + mx[2]) * 0.5
        # 1% of the footprint allows for decimation drift on wide reef pieces.
        baseTol = max(0.06, max(mx[0] - mn[0], mx[2] - mn[2]) * 0.01)
        if max(abs(cx), abs(cz)) > baseTol:
            raise RuntimeError("%s: base XY not centered: cx=%.4f cz=%.4f (tol %.3f)" % (vkey, cx, cz, baseTol))
        if abs((mx[1] - mn[1]) - asset["targetHeight"]) > max(0.3, asset["targetHeight"] * 0.05):
            raise RuntimeError("%s: height %.3f != %.3f" % (vkey, mx[1] - mn[1], asset["targetHeight"]))
    # texture files exist
    for role, te in tex_entry.items():
        if not os.path.isfile(os.path.join(UW_DIR, te["rel"])):
            raise RuntimeError("%s: texture file missing %s" % (vkey, te["rel"]))
    return st


# ----------------------------------------------------------------------------- manifest writing
def utc_now():
    return datetime.datetime.now(datetime.timezone.utc).strftime("%Y-%m-%dT%H:%M:%SZ")


WOODENSHIP_RECORD = os.path.join(ROOT, "records", "asset_ids", "_asset_ids_woodenship.json")


def load_known_asset_ids():
    """Return {baseKey: {assetId, meshId?, assetType, record}} for already-uploaded
    custom marine Models whose sourceGlb matches our exported hero GLB."""
    known = {}
    if not os.path.isfile(WOODENSHIP_RECORD):
        return known
    with open(WOODENSHIP_RECORD, "r", encoding="utf-8") as f:
        rec = json.load(f)
    out_rel_by_key = {
        a["key"]: "assets/models/underwater/%s/%s.glb" % (a["folder"], a["key"])
        for a in ASSETS
    }
    for name, model in rec.get("models", {}).items():
        src = model.get("sourceGlb")
        asset_id = model.get("assetId")
        if not isinstance(asset_id, int) or model.get("assetType") != "Model":
            continue
        for key, out_rel in out_rel_by_key.items():
            if src == out_rel:
                entry = {
                    "assetId": asset_id,
                    "assetType": "Model",
                    "recordName": name,
                    "record": "records/asset_ids/_asset_ids_woodenship.json",
                    "displayName": model.get("displayName"),
                }
                if isinstance(model.get("meshId"), int):
                    entry["meshId"] = model["meshId"]
                known[key] = entry
                break
    return known


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--skip-blender", action="store_true", help="reuse existing _build_report.json and exported GLBs, only verify + rewrite manifests")
    args = ap.parse_args()

    if not os.path.isfile(MANIFEST_PATH):
        raise SystemExit("manifest not found: " + MANIFEST_PATH)

    cfg, sources, tex_by_variant = make_build_config()

    if args.skip_blender:
        if not os.path.isfile(os.path.join(BUILD_DIR, "_build_report.json")):
            raise SystemExit("--skip-blender requires existing _build_report.json")
        with open(os.path.join(BUILD_DIR, "_build_report.json"), "r", encoding="utf-8") as f:
            report = json.load(f)
    else:
        tmp_cfg = os.path.join(BUILD_DIR, "_build_config.tmp.json")
        report_path = os.path.join(BUILD_DIR, "_build_report.json")
        with open(tmp_cfg, "w", encoding="utf-8") as f:
            json.dump(cfg, f, indent=1)
        cmd = [BLENDER, "-b", "--python", BUILD_SCRIPT, "--", tmp_cfg.replace("\\", "/"), report_path.replace("\\", "/")]
        print("Running Blender build (%d variants)..." % len(cfg["variants"]), flush=True)
        proc = subprocess.run(cmd, capture_output=True, text=True, timeout=1800)
        log_path = os.path.join(BUILD_DIR, "_build_blender.log")
        with open(log_path, "w", encoding="utf-8") as f:
            f.write(proc.stdout)
            f.write("\n--- STDERR ---\n")
            f.write(proc.stderr)
        os.remove(tmp_cfg)
        if proc.returncode != 0:
            sys.stderr.write(proc.stdout[-4000:] + "\n" + proc.stderr[-4000:] + "\n")
            raise SystemExit("Blender build failed; see " + log_path)
        with open(report_path, "r", encoding="utf-8") as f:
            report = json.load(f)
        print("Blender build done.", flush=True)

    # Verify every exported GLB
    stats_by_key = {}
    for asset in ASSETS:
        for lc in asset["lods"]:
            vkey = asset["key"] + lc["suffix"]
            out_rel = "%s/%s.glb" % (asset["folder"], vkey)
            if vkey not in report["variants"]:
                raise RuntimeError("missing report for " + vkey)
            st = verify_variant(asset, lc, vkey, out_rel, report["variants"][vkey], tex_by_variant[vkey])
            stats_by_key[vkey] = st
            print("VERIFIED %-28s tris=%5d verts=%5d dims=%s bytes=%d" % (
                vkey, st["triangles"], st["vertices"], st["dimensions"], st["glbBytes"]), flush=True)

    # -------- manifest update (additive)
    known_ids = load_known_asset_ids()
    with open(MANIFEST_PATH, "r", encoding="utf-8") as f:
        manifest = json.load(f)
    existing_keys = set(manifest["assets"].keys())
    added_entries = {}
    for asset in ASSETS:
        lods_map = {}
        for lc in asset["lods"]:
            vkey = asset["key"] + lc["suffix"]
            lods_map[str(lc["lod"])] = "%s/%s.glb" % (asset["folder"], vkey)
        for lc in asset["lods"]:
            vkey = asset["key"] + lc["suffix"]
            prev_asset_id = None
            if vkey in existing_keys:
                prev = manifest["assets"][vkey]
                if prev.get("origin") != "custom_marine_v1":
                    raise RuntimeError("refusing to overwrite foreign manifest key " + vkey)
                prev_asset_id = prev.get("assetId")
            known = known_ids.get(vkey) if lc["lod"] == 0 else None
            asset_id = known["assetId"] if known else prev_asset_id
            out_rel = "%s/%s.glb" % (asset["folder"], vkey)
            st = stats_by_key[vkey]
            rep = report["variants"][vkey]
            tex_entry = tex_by_variant[vkey]
            textures = {"albedo": [tex_entry["albedo"]["rel"]], "normal": [tex_entry["normal"]["rel"]]}
            if "orm" in tex_entry:
                textures["orm"] = [tex_entry["orm"]["rel"]]
            entry = {
                "category": asset["category"],
                "file": out_rel,
                "lod": lc["lod"],
                "dimensions": st["dimensions"],
                "pivot": "grip" if asset["mode"] == "rod" else ("centre" if asset["mode"] == "centre" else "base"),
                "front": "-Z",
                "up": "+Y",
                "materials": [asset["materialName"]],
                "textures": textures,
                "triangles": st["triangles"],
                "vertices": st["vertices"],
                "glbBytes": st["glbBytes"],
                "sha256": st["sha256_16"],
                "assetId": asset_id,
                "lods": dict(lods_map),
            }
            if asset["mode"] == "rod":
                entry["pivotNote"] = "origin at grip point; rod extends -Z, arcs +Y; hook hangs below tip"
            # additive fields
            if lc["lod"] > 0:
                entry["baseKey"] = asset["key"]
            entry["sourceFile"] = asset["source"]
            entry["sourceSha256"] = sources[asset["source"]]["sha256"][:16]
            entry["sourceTriangles"] = report["variants"][asset["key"]].get("sourceTriangles")
            entry["variant"] = "A"
            entry["forwardAxis"] = "-Z"
            entry["bboxMin"] = st["bboxMin"]
            entry["bboxMax"] = st["bboxMax"]
            entry["texturesEmbedded"] = True
            entry["textureBudgetPx"] = lc["texSize"]
            entry["origin"] = "custom_marine_v1"
            entry["glbGenerator"] = st.get("generator")
            if lc["lod"] == 0:
                entry.update(asset["ids"])
                sg = {
                    "sourceNormalized": True,
                    "uniformScaleFactor": rep["anchors"].get("scaleFactor"),
                }
                if asset["mode"] == "centre":
                    sg["targetLengthStuds"] = asset["targetLength"]
                    sg["recommendedStudLength"] = asset["targetLength"]
                    sg["note"] = "Source GLB max dimension was normalized to 1.0; uniform scale gives the recommended length in studs. Scale uniformly in Studio."
                elif asset["mode"] == "rod":
                    sg["targetLengthStuds"] = asset["targetLength"]
                    sg["gripFractionFromButt"] = asset["gripFractionFromButt"]
                    sg["note"] = "Grip pivot at origin; total bbox length along -Z is %.1f studs. Scale uniformly for different rod sizes." % asset["targetLength"]
                else:
                    sg["targetHeightStuds"] = asset["targetHeight"]
                    sg["recommendedStudFootprint"] = "12-20 stud reef centerpiece (16 studs tall)"
                    sg["note"] = "Grounded base pivot, XY centered. Uniform scale for other reef sizes."
                entry["scaleGuidance"] = sg
                if "recommendedStudLength" in asset:
                    entry["recommendedStudLength"] = asset["recommendedStudLength"]
                if "recommendedStudHeight" in asset:
                    entry["recommendedStudHeight"] = asset["recommendedStudHeight"]
                if asset["mode"] == "rod":
                    anc = rep["anchors"]
                    mn, mx = st["bboxMin"], st["bboxMax"]
                    def norm(p):
                        return {k: round((p[i] - mn[i]) / (mx[i] - mn[i]), 4) for i, k in enumerate(("x", "y", "z"))}
                    entry["gripMetadata"] = {
                        "pivot": "grip",
                        "gripAnchorLocal": anc["grip"],
                        "gripAnchorNormalized": norm(anc["grip"]),
                        "gripFractionFromButt": anc["gripFractionFromButt"],
                        "buttAnchorLocal": anc["butt"],
                        "buttAnchorNormalized": norm(anc["butt"]),
                        "tipAnchorLocal": anc["tip"],
                        "tipAnchorNormalized": norm(anc["tip"]),
                        "rodLengthStuds": asset["targetLength"],
                        "forwardAxis": "-Z",
                        "upAxis": "+Y",
                        "holdNotes": "Origin is the hand grip (grip wrap, 18% from butt). Butt sits at +Z behind the hand, rod arcs forward/up toward -Z, tip anchor is the rod tip above the hanging line/hook.",
                    }
            if lc["lod"] == 0:
                if "1" in lods_map:
                    entry["lod1File"] = lods_map["1"]
                if "2" in lods_map:
                    entry["lod2File"] = lods_map["2"]
            else:
                entry["lodSourceTexturePx"] = lc["texSize"]
            added_entries[vkey] = entry

    # preserve existing entries untouched, then insert new (existing dict is alphabetically sorted)
    merged = dict(manifest["assets"])
    merged.update(added_entries)
    was_sorted = list(manifest["assets"].keys()) == sorted(manifest["assets"].keys())
    if was_sorted:
        merged = {k: merged[k] for k in sorted(merged.keys())}
    manifest["assets"] = merged
    if "equipment" not in manifest.get("categories", []):
        manifest["categories"].append("equipment")
    manifest["logicalKeyCount"] = sum(1 for v in manifest["assets"].values() if v.get("lod", 0) == 0)
    manifest["fileCount"] = len(manifest["assets"])
    uploaded_keys = sorted(k for k in added_entries if added_entries[k].get("assetId") is not None)
    manifest["uploadedAssetIdsAvailable"] = len(uploaded_keys) > 0
    manifest["uploadedAssetIdCount"] = len(uploaded_keys)
    manifest["uploadNote"] = (
        "assetId is null for any GLB not yet uploaded (fill it after Studio MCP upload); "
        "FishingRod_Basic_A and any other keys listed in uploadedAssetIds come from existing upload records. "
        "Custom marine GLB upload status lives in custom_marine_upload_manifest.json."
    )
    manifest["customMarine"] = {
        "generator": "tools/process_custom_marine_assets.py",
        "blenderBackend": "assets/models/_build_custom_marine/build_runtime_assets.py",
        "addedUtc": utc_now(),
        "sources": {
            a["source"]: {"sha256": sources[a["source"]]["sha256"], "bytes": sources[a["source"]]["bytes"], "touched": False}
            for a in ASSETS
        },
        "note": "Custom Tripo-derived marine assets: hero 2500-6000 tris @<=1024, LOD1 800-2500 @512, LOD2 150-350 @256. Textures re-encoded under textures/custom/ and embedded in each GLB. assetId null until uploaded via Studio MCP (see custom_marine_upload_manifest.json); FishingRod_Basic_A reuses the existing uploaded Model id from records/asset_ids/_asset_ids_woodenship.json.",
        "customTextureDir": "textures/custom",
        "uploadedAssetIds": {k: added_entries[k]["assetId"] for k in uploaded_keys},
    }
    with open(MANIFEST_PATH, "w", encoding="utf-8") as f:
        json.dump(manifest, f, indent=2)
        f.write("\n")

    # -------- upload manifest
    upload_items = []
    for asset in ASSETS:
        for lc in asset["lods"]:
            vkey = asset["key"] + lc["suffix"]
            out_rel = "%s/%s.glb" % (asset["folder"], vkey)
            st = stats_by_key[vkey]
            tex_entry = tex_by_variant[vkey]
            label = asset["displayName"] + ("" if lc["lod"] == 0 else " (LOD%d)" % lc["lod"])
            desc = asset["description"]
            if lc["lod"] > 0:
                desc = "LOD%d for %s. %s" % (lc["lod"], asset["displayName"], asset["description"])
            upload_items.append({
                "uploadOrder": len(upload_items) + 1,
                "logicalKey": vkey,
                "baseKey": asset["key"],
                "lod": lc["lod"],
                "category": asset["category"],
                "file": out_rel,
                "absolutePath": os.path.join(UW_DIR, out_rel).replace("\\", "/"),
                "displayName": label,
                "description": desc,
                "tags": ["tempest-tide", "underwater", asset["category"], "custom-marine", "lod%d" % lc["lod"]],
                "triangles": st["triangles"],
                "vertices": st["vertices"],
                "glbBytes": st["glbBytes"],
                "sha256": st["sha256"],
                "textures": {r: te["rel"] for r, te in tex_entry.items()},
                "manifestLods": ["%s/%s%s.glb" % (asset["folder"], asset["key"], l["suffix"]) for l in asset["lods"]],
                "assetId": added_entries[vkey].get("assetId"),
                "uploadStatus": "uploaded" if added_entries[vkey].get("assetId") is not None else "pending",
            })
    pending_count = sum(1 for it in upload_items if it["uploadStatus"] == "pending")
    upload_manifest = {
        "generator": "tools/process_custom_marine_assets.py",
        "generatedUtc": utc_now(),
        "units": "studs",
        "coordinateSystem": manifest.get("coordinateSystem"),
        "note": "Upload each GLB via Studio MCP (open_cloud_invoke style asset upload) in uploadOrder: hero LODs first, then LOD1/LOD2. Embedded textures travel with the GLB; shared copies live under textures/custom/. Items with uploadStatus='uploaded' already have a real Roblox assetId (e.g. FishingRod_Basic_A hero Model from records/asset_ids/_asset_ids_woodenship.json) and must not be re-uploaded; pending items still need upload. After upload, set assetId on the matching entry in asset_manifest.json and in records/asset_ids/assets_custom_marine.json.",
        "assetIdPolicy": "assetId null = pending upload; fill integer Roblox asset id after Studio MCP upload.",
        "logicalKeys": [a["key"] for a in ASSETS],
        "count": len(upload_items),
        "pendingCount": pending_count,
        "uploadedCount": len(upload_items) - pending_count,
        "items": upload_items,
    }
    with open(UPLOAD_MANIFEST_PATH, "w", encoding="utf-8") as f:
        json.dump(upload_manifest, f, indent=2)
        f.write("\n")

    # -------- records/asset_ids/assets_custom_marine.json
    rec_assets = {}
    for asset in ASSETS:
        base_key = asset["key"]
        base_st = stats_by_key[base_key]
        lods_rec = {}
        for lc in asset["lods"]:
            vkey = base_key + lc["suffix"]
            st = stats_by_key[vkey]
            tex_entry = tex_by_variant[vkey]
            lods_rec[vkey] = {
                "lod": lc["lod"],
                "file": "assets/models/underwater/%s/%s.glb" % (asset["folder"], vkey),
                "triangles": st["triangles"],
                "vertices": st["vertices"],
                "bboxStuds": {"min": st["bboxMin"], "max": st["bboxMax"]},
                "dimensionsStuds": st["dimensions"],
                "glbBytes": st["glbBytes"],
                "sha256": st["sha256"],
                "textures": {r: {"path": "assets/models/underwater/" + te["rel"], "size": te["size"], "bytes": te["bytes"], "sourceImage": te["sourceImage"]} for r, te in tex_entry.items()},
                "embeddedTextures": st["images"],
                "material": st["materials"][0] if st["materials"] else None,
                "assetId": added_entries[vkey].get("assetId"),
                "uploadStatus": "uploaded" if added_entries[vkey].get("assetId") is not None else "pending",
            }
        base_asset_id = added_entries[base_key].get("assetId")
        rec = {
            "logicalKey": base_key,
            "category": asset["category"],
            "variant": "A",
            "ids": asset["ids"],
            "source": {
                "file": asset["source"],
                "path": asset["source"],
                "bytes": sources[asset["source"]]["bytes"],
                "sha256": sources[asset["source"]]["sha256"],
                "untouched": True,
            },
            "pivot": "grip" if asset["mode"] == "rod" else ("centre" if asset["mode"] == "centre" else "base"),
            "front": "-Z",
            "up": "+Y",
            "hero": {
                "file": "assets/models/underwater/%s/%s.glb" % (asset["folder"], base_key),
                "triangles": base_st["triangles"],
                "vertices": base_st["vertices"],
                "dimensionsStuds": base_st["dimensions"],
                "glbBytes": base_st["glbBytes"],
                "sha256": base_st["sha256"],
            },
            "lods": lods_rec,
            "assetId": base_asset_id,
            "assetIds": {k: added_entries[k].get("assetId") for k in lods_rec},
            "uploadStatus": "uploaded" if base_asset_id is not None else "pending",
        }
        if base_key in known_ids:
            known = known_ids[base_key]
            rec["assetType"] = "Model"
            rec["existingUpload"] = {
                "assetId": known["assetId"],
                "displayName": known.get("displayName"),
                "recordName": known["recordName"],
                "record": known["record"],
                "note": "Hero GLB was already uploaded as a Roblox Model; keep this id instead of re-uploading. LOD1 remains pending.",
            }
            if "meshId" in known:
                rec["modelMeshId"] = known["meshId"]
                rec["modelMeshIdNote"] = "Importer-generated MeshPart id inside the uploaded Model; kept separate from the Model assetId."
        if asset["mode"] == "rod":
            rec["gripMetadata"] = added_entries[base_key]["gripMetadata"]
        if asset["mode"] == "centre":
            rec["recommendedStudLength"] = asset["targetLength"]
        if asset["mode"] == "base":
            rec["recommendedStudHeight"] = asset["targetHeight"]
        rec_assets[base_key] = rec
    rec_pending = sum(1 for r in rec_assets.values() if r["uploadStatus"] == "pending")
    records = {
        "generator": "tools/process_custom_marine_assets.py",
        "generatedUtc": utc_now(),
        "status": "pending_upload" if rec_pending > 0 else "uploaded",
        "note": "Runtime-optimized custom marine assets derived from root source GLBs (sources untouched). assetId null until parent uploads the GLBs via Studio MCP and fills ids here and in assets/models/underwater/asset_manifest.json. FishingRod_Basic_A hero reuses the already-uploaded Model id 81466539814810 from records/asset_ids/_asset_ids_woodenship.json; its LOD1 and the other five hero GLBs remain pending.",
        "manifest": "assets/models/underwater/asset_manifest.json",
        "uploadManifest": "assets/models/underwater/custom_marine_upload_manifest.json",
        "texturesDir": "assets/models/underwater/textures/custom",
        "sources": sources,
        "assets": rec_assets,
        "assetIds": {k: r["assetId"] for k, r in rec_assets.items()},
        "pendingAssetCount": rec_pending,
        "uploadedAssetCount": len(rec_assets) - rec_pending,
    }
    os.makedirs(os.path.dirname(RECORDS_PATH), exist_ok=True)
    with open(RECORDS_PATH, "w", encoding="utf-8") as f:
        json.dump(records, f, indent=2)
        f.write("\n")

    print("MANIFEST_UPDATED logicalKeyCount=%d fileCount=%d" % (manifest["logicalKeyCount"], manifest["fileCount"]))
    print("WROTE", UPLOAD_MANIFEST_PATH)
    print("WROTE", RECORDS_PATH)


if __name__ == "__main__":
    main()
