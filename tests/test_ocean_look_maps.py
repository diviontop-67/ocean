"""PBR map validation for Revision 4 Abyssal Glass / Wind-Combed Steel packs.

Run: python tests/test_ocean_look_maps.py
Checks 1024x1024 RGB/L modes, SHA-256 against metadata/registry, normalized
OpenGL normals, roughness median/range targets, seamless wrap ratios, and that
no forge/fabricated map IDs are present in the registry.
"""
from __future__ import annotations

import hashlib
import json
import sys
from pathlib import Path

import numpy as np
from PIL import Image

ROOT = Path(__file__).resolve().parent.parent
PACKS = {
    "AbyssalGlass": "assets/textures/ocean/abyssal_glass",
    "WindCombedSteel": "assets/textures/ocean/wind_combed_steel",
}
ROUGH_TARGETS = {
    "AbyssalGlass": (0.36, 0.08, (0.28, 0.52)),
    "WindCombedSteel": (0.68, 0.10, (0.55, 0.82)),
}
passed = 0
failed = 0


def check(cond: bool, msg: str) -> None:
    global passed, failed
    if cond:
        passed += 1
    else:
        failed += 1
        print("FAIL:", msg)


def seam_ratio(a: np.ndarray, axis: int) -> float:
    if axis == 0:
        edge = np.abs(a[:, 0].astype(np.int16) - a[:, -1].astype(np.int16)).mean()
        inner = np.abs(a[:, 1:].astype(np.int16) - a[:, :-1].astype(np.int16)).mean()
    else:
        edge = np.abs(a[0, :].astype(np.int16) - a[-1, :].astype(np.int16)).mean()
        inner = np.abs(a[1:, :].astype(np.int16) - a[:-1, :].astype(np.int16)).mean()
    return float(edge / (inner + 1e-9))


def main() -> int:
    registry_path = ROOT / "records/asset_ids/_asset_ids_ocean_looks.json"
    registry = json.loads(registry_path.read_text(encoding="utf-8"))
    check(registry.get("templates", {}).get("NorthAtlanticV6") == "ReplicatedStorage.TT_OceanLooks.NorthAtlanticV6", "V6 template path")
    check(registry.get("templates", {}).get("AbyssalGlass") == "ReplicatedStorage.TT_OceanLooks.AbyssalGlass", "Abyssal template path")
    check(registry.get("templates", {}).get("WindCombedSteel") == "ReplicatedStorage.TT_OceanLooks.WindCombedSteel", "Steel template path")

    for look_id, rel in PACKS.items():
        base = ROOT / rel
        meta = json.loads((base / "metadata.json").read_text(encoding="utf-8"))
        check(meta.get("lookId") == look_id, f"{look_id} metadata lookId")
        check(meta["resolution"] == {"width": 1024, "height": 1024}, f"{look_id} metadata resolution 1024")
        reg = registry.get(look_id, {})
        reg_maps = reg.get("maps", {})
        check(reg.get("metadataFile") == rel + "/metadata.json", f"{look_id} registry metadata path")

        expected = {"Color": ("RGB", "ColorMap"), "Normal": ("RGB", "NormalMap"), "Roughness": ("L", "RoughnessMap")}
        for kind, (mode, reg_key) in expected.items():
            entry = meta["maps"][kind]
            fpath = base / entry["file"]
            check(fpath.exists(), f"{look_id} {kind} file exists")
            data = fpath.read_bytes()
            sha = hashlib.sha256(data).hexdigest()
            check(sha == entry["sha256"], f"{look_id} {kind} sha matches metadata")
            check(len(data) == entry["bytes"], f"{look_id} {kind} byte size matches metadata")
            reg_entry = reg_maps.get(reg_key, {})
            check(reg_entry.get("sha256") == sha, f"{look_id} {kind} sha matches registry")
            check(isinstance(reg_entry.get("assetId"), str) and reg_entry["assetId"].isdigit(), f"{look_id} {kind} real uploaded assetId recorded")
            check(str(reg_entry.get("id", "")).startswith("rbxassetid://"), f"{look_id} {kind} rbxassetid recorded")
            image = Image.open(fpath)
            check(image.size == (1024, 1024), f"{look_id} {kind} dimensions 1024x1024")
            check(image.mode == mode, f"{look_id} {kind} mode {mode}")
            arr = np.asarray(image)
            rx = seam_ratio(arr, 0)
            ry = seam_ratio(arr, 1)
            check(rx <= 1.35 and ry <= 1.35, f"{look_id} {kind} seamless edges x={rx:.3f} y={ry:.3f}")
            if kind == "Normal":
                n = arr.astype(np.float32) / 127.5 - 1.0
                mag = np.sqrt((n * n).sum(-1))
                check(float(mag.min()) > 0.95 and float(mag.max()) < 1.05, f"{look_id} normal vectors normalized")
                check(float(arr[..., 2].mean()) > 230, f"{look_id} normal blue channel dominant (OpenGL tangent-space)")
                check(float(arr[..., 1].mean()) < 150, f"{look_id} OpenGL green channel sane (not inverted flat 255)")
            if kind == "Roughness":
                target_med, tol, (lo, hi) = ROUGH_TARGETS[look_id]
                med = float(np.median(arr) / 255.0)
                check(abs(med - target_med) <= tol, f"{look_id} roughness median {med:.3f} near {target_med}")
                frac = float(((arr >= lo * 255) & (arr <= hi * 255)).mean())
                check(frac >= 0.80, f"{look_id} roughness range coverage {frac:.3f} >= 0.80")

        check(meta["maps"]["Color"]["file"].endswith(f"StormOcean_{look_id}_Color.png"), f"{look_id} color filename")
        check(meta["maps"]["Normal"]["file"].endswith(f"StormOcean_{look_id}_Normal.png"), f"{look_id} normal filename")
        check(meta["maps"]["Roughness"]["file"].endswith(f"StormOcean_{look_id}_Roughness.png"), f"{look_id} roughness filename")
        check(meta.get("metalnessMap") is None, f"{look_id} dielectric: no metalness map")
        check(reg_maps.get("MetalnessMap", {}).get("enabled") is False, f"{look_id} registry metalness disabled")
        check("normalOrientationSelfTest" in meta.get("noise", {}), f"{look_id} normal orientation self-test recorded")
        check(meta.get("seamSummary", {}).get("allPass") is True, f"{look_id} metadata seam summary pass")

    print(f"test_ocean_look_maps: {passed} passed, {failed} failed")
    return 1 if failed else 0


if __name__ == "__main__":
    sys.exit(main())
