"""Exercise GLB byte preflight with deterministic geometry-only fixtures."""
import copy
import importlib.util
import json
from pathlib import Path
import struct
import tempfile

ROOT=Path(__file__).resolve().parents[1]
spec=importlib.util.spec_from_file_location("native_audit",ROOT/"tools/audit_v12_native_assets.py")
audit=importlib.util.module_from_spec(spec)
spec.loader.exec_module(audit)
g={"asset":{"version":"2.0"},"scene":0,"scenes":[{"nodes":[0]}],
   "nodes":[{"name":"Fixture","mesh":0,"translation":[1,2,3]}],
   "meshes":[{"primitives":[{"attributes":{"POSITION":0},"indices":1}]}],
   "buffers":[{"byteLength":42}],
   "bufferViews":[{"buffer":0,"byteOffset":0,"byteLength":36},{"buffer":0,"byteOffset":36,"byteLength":6}],
   "accessors":[{"bufferView":0,"componentType":5126,"count":3,"type":"VEC3","min":[0,0,0],"max":[1,1,0]},
                {"bufferView":1,"componentType":5123,"count":3,"type":"SCALAR"}]}

def packed(payload,index=(0,1,2)):
    j=json.dumps(payload,separators=(",",":")).encode()
    j+=b" "*(-len(j)%4)
    b=struct.pack("<9f3H",0,0,0,1,0,0,0,1,0,*index)+b"\0\0"
    return struct.pack("<III",0x46546c67,2,12+16+len(j)+len(b))+struct.pack("<II",len(j),0x4e4f534a)+j+struct.pack("<II",len(b),0x004e4942)+b

with tempfile.TemporaryDirectory() as temp:
    path=Path(temp)/"fixture.glb"
    path.write_bytes(packed(g))
    report=audit.GLB(path).geometry()
    assert report["triangles"]==report["meshLeaves"]==report["maxLeafTriangles"]==1
    assert report["worldBounds"]==[[1,2,3],[2,3,3]]
    assert report["rows"][0]["runtimeLocal"]==[[0,0,-1],[0,1,0]]
    wrong=copy.deepcopy(g)
    wrong["accessors"][0]["max"]=[4,1,0]
    for payload,indices,expected in ((wrong,(0,1,2),"declared POSITION bounds"),(g,(0,1,3),"index exceeds POSITION")):
        path.write_bytes(packed(payload,indices))
        try:audit.GLB(path).geometry()
        except audit.AuditError as e:assert expected in str(e),str(e)
        else:raise AssertionError("Corrupt actual GLB must fail")
    path.write_bytes(packed(g)[:-1])
    try:audit.GLB(path)
    except audit.AuditError as e:assert "header/length" in str(e)
    else:raise AssertionError("Truncated actual GLB must fail")
print("PASS raw GLB fixture bounds/axis, invalid index, false declared bounds and truncation")

# A repo checkout is not a full private art workspace. Missing authoring inputs
# must not erase independently verified source evidence, or imply native access.
with tempfile.TemporaryDirectory() as tmp:
    root=Path(tmp)
    bounds=root/"src/overhaul_world/WorldArtBounds.luau"
    bounds.parent.mkdir(parents=True)
    bounds.write_text("b.Bounds.MenuAquariumModel={Vector3.new(0,0,0),Vector3.new(1,1,1)}")
    result=audit.audit(root)
    assert result["status"]=="BLOCKED_NATIVE_ASSETS" and not result["errors"]
    assert not result["nativeStudioImportProven"] and not result["publicationPerformed"]
    assert any("asset_manifest.json" in s for s in result["blockers"])
    assert any("MenuAquariumModel" in s for s in result["blockers"])
    assert any("outfit_manifest.json" in s for s in result["warnings"])

    manifest=root/"assets/models/overhaul_world/asset_manifest.json"
    manifest.parent.mkdir(parents=True)
    manifest.write_text("{")
    result=audit.audit(root)
    assert result["status"]=="FAIL" and any("asset_manifest.json" in s for s in result["errors"])
    assert any("MenuAquariumModel" in s for s in result["blockers"])

    # A matching filename alone is not approved source provenance.
    impostor=root/"art/ocean_checkpoint_02/creatures/Fish_Pebblefin_A/Fish_Pebblefin_A.glb"
    impostor.parent.mkdir(parents=True)
    impostor.write_bytes(packed(g))
    result=audit.audit(root)
    assert "Fish_Pebblefin_A" not in result["creatures"]
    assert any("approved checkpoint source SHA" in s for s in result["errors"])
print("PASS partial checkout retains blockers; corrupt manifests and unverified checkpoint assets fail closed")
