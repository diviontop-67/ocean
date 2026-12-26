"""All actual source VFX texture bytes and exact runtime template keys."""
from pathlib import Path
import importlib.util,json
ROOT=Path(__file__).resolve().parents[1]
spec=importlib.util.spec_from_file_location("vfx_audit",ROOT/"tools/audit_v12_vfx_textures.py")
audit=importlib.util.module_from_spec(spec);spec.loader.exec_module(audit)
actual=audit.inspect(ROOT,require_geometry=True)
record=json.loads((ROOT/"docs/overhaul/VFX_IMPORT_REGISTRY.json").read_text())
assert actual["Status"]=="PASS" and actual["TextureCount"]==19
for key in ("TextureKeys","RuntimeTextureReferences","RawPNGBytes","DecodedRGBABytes","NotYetReferenced","ExistingGeometryAssets"):
    assert actual[key]==record[key],f"stale local VFX registry {key}"
assert not actual["NotYetReferenced"]
assert len(actual["ExistingGeometryReferences"])==3 and len(actual["ExistingGeometryAssets"])==6
assert all(row["RobloxAssetId"] is None and row["MaxBoundsErrorStuds"]<.0001 for row in actual["ExistingGeometryAssets"].values())
assert all(x["Key"] in {"FX_WaterCrest_A","FX_WaterSplash_A","FX_WaterSwirl_A"} for x in actual["ExistingGeometryReferences"])
print("V12 actual combined texture registry:",actual["Checks"],"checks, 19 local original PNGs and six exact existing source GLBs including LOD; native Roblox import separately unverified")
