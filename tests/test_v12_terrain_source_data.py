"""Stage-1 exact terrain data provenance; no native mesh/asset activation claim."""
from collections import Counter
import hashlib
import importlib.util
import json
import math
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
ART = ROOT / "art/ocean_checkpoint"
SRC = ROOT / "src/overhaul_world"
META = json.loads((ROOT / "docs/overhaul/TERRAIN_SOURCE_DATA_MANIFEST.json").read_text())
sha = lambda p: hashlib.sha256(p.read_bytes()).hexdigest()
regions = ("Sunlit_and_Apron", "Rootmaze", "DeepGrotto", "SaltglassReach")
assert META["SchemaVersion"] == 1 and META["Quantization"] == 256
assert META["Checkpoint"] == "ac078a11b2d0d491677f84aab02426d2b9e0571c"
assert META["IndexDigest"] == "f9c57f58506890c8047cf5d74b65f3b4c7bfd549e2387c1a533ae9fc6a34fff7"
assert META["Counts"] == dict(Interior=229, Exterior=83, Components=1850, Vertices=123810,
                             Pages=14, Chunks=166, NearNodes=672, FarNodes=447,
                             PrimitiveCountNear=1210, PrimitiveCountFar=760)
source_glb = {f"{r}.glb": ART / f"terrain/regions/Near/{r}.glb" for r in regions}
source_glb.update({f"{r}_LOD1.glb": ART / f"terrain/regions/LOD1/{r}_LOD1.glb" for r in regions})
source_glb["ProposedTerrainCollisionOnly.glb"] = ART / "terrain/proposed_collision/ProposedTerrainCollisionOnly.glb"
assert set(source_glb) == set(META["SourceFiles"])
for key, file in source_glb.items():
    assert sha(file) == META["SourceFiles"][key], key
assert sha(ART / "proof/terrain/Terrain_BinaryVerification_AllLODs.json") == META["SourceProofSHA256"]
import sys
sys.path.insert(0,str(ROOT/'tools'))
from world_geometry_provenance import verify_world_geometry,predecessor_geometry_sha,PREDECESSOR,CURRENT
verify_world_geometry(SRC / "WorldConfig.luau", "d191faa97beaff179b275a20520ad3d6d1a1e4e863d044fc9af94f1dd57f517d")
wc=(SRC / "WorldConfig.luau").read_bytes()
assert hashlib.sha256(wc).hexdigest()==CURRENT
assert predecessor_geometry_sha(wc)==PREDECESSOR
for tampered in (wc+b'\n',wc.replace(b'280,-30,185',b'281,-30,185'),wc.replace(b'FloorY=3',b'FloorY=4')):
    assert tampered!=wc
    try:predecessor_geometry_sha(tampered)
    except AssertionError:pass
    else:raise AssertionError("Unreviewed WorldConfig source was accepted")

data = {f"TerrainConvexPage{n:02d}" for n in range(1, 15)}
data |= {f"TerrainArt{tier}_{r}" for tier in ("Near", "LOD1") for r in regions}
data |= {"TerrainChunkManifest", "TerrainGeometryIndex", "TerrainDataLoader"}
assert len(data) == 25
assert set(META["Outputs"]) == {f"src/overhaul_world/{name}.luau" for name in data}
for file, record in META["Outputs"].items():
    actual = ROOT / file
    assert actual.stat().st_size == record["Bytes"] and sha(actual) == record["SHA256"], file
assert sum(r["Bytes"] for r in META["Outputs"].values()) == 1_705_045

cases_file = ROOT / "tests/fixtures/terrain_reference_cases.json"
assert sha(cases_file) == "fc5644b82c57c5c117170edf0a77bf8327c3dada3fd81b0cdf09c110bdc2830d"
cases = json.loads(cases_file.read_text())
assert cases["SchemaVersion"] == 1
assert cases["ProxySHA256"] == META["SourceFiles"]["ProposedTerrainCollisionOnly.glb"]
assert len(cases["Cases"]) == 9_756
counts = Counter()
for r in cases["Cases"]:
    assert len(r) == 10 and all(isinstance(x, (int, float)) and math.isfinite(x) for x in r)
    assert all(x >= 0 for x in r[6:9]) and r[9] in (0, 1, 2)
    counts[("clear", "hit", "margin")[r[9]]] += 1
    counts["static" if r[:3] == r[3:6] else "sweep"] += 1
assert dict(counts) == cases["Counts"] == dict(hit=6590, clear=3143, margin=23, static=7382, sweep=2374)
deployment = json.loads((ROOT / "tools/v12_deployment_manifest.json").read_text())["sources"]
names = data | {"TerrainAdmission", "TerrainConvexRules", "TerrainPlacementValidator"}
for name in names:
    path = f"src/overhaul_world/{name}.luau"
    matches = [r for r in deployment if r["source"] == path]
    assert len(matches) == 1 and matches[0]["class"] == "ModuleScript"
    assert matches[0]["destination"] == f"game.ServerScriptService.OverhaulWorldServer.{name}", name
assert len(names) == 28
spec = importlib.util.spec_from_file_location("terrain_deploy_audit", ROOT / "tools/check_v12_deployment.py")
auditor = importlib.util.module_from_spec(spec)
spec.loader.exec_module(auditor)
actual_rows = auditor.enumeration(ROOT)
errors, _ = auditor.audit(ROOT, actual_rows)
assert not errors, errors
# Genuine current auditor must reject an otherwise exact source package
# remapped into client replicated shared modules.
for name in names:
    file = f"src/overhaul_world/{name}.luau"
    wrong = (file, f"game.ReplicatedStorage.OverhaulWorldShared.{name}", "ModuleScript")
    assert auditor.expected_slots(file) == {(f"game.ServerScriptService.OverhaulWorldServer.{name}", "ModuleScript")}
    errors, _ = auditor.audit(ROOT, [r for r in actual_rows if r[0] != file] + [wrong])
    assert any("Server authority module exposed" in e and file in e for e in errors), name
print(f"PASS terrain exact raw source {len(source_glb)}, generated modules {len(data)}, deployment {len(names)}, independent SAT cases {len(cases['Cases'])}; not native admission")
