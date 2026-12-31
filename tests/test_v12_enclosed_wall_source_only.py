"""Exact owner-approved additive wall source; no native import or rights migration."""
from pathlib import Path
import hashlib
import json
import struct

ROOT = Path(__file__).resolve().parents[1]
PACK = ROOT / "art" / "owner_enclosed_room_wall_source_v3"
def digest(data):
    return hashlib.sha256(data).hexdigest()
def read(name):
    return json.loads((PACK / name).read_bytes())
manifest = read("PORTABLE_EXACT_WALL_SOURCE_MANIFEST.json")
assert manifest["SourceOnly"] and manifest["OwnerApprovedWallRoomSystemSourceOnly"]
assert not manifest["NativeStudioVerified"] and not manifest["NativeGameplayActivated"]
assert manifest["NoNewPurchaseOrGrant"] and manifest["NoForcedMigration"]
assert manifest["HistoricalDomainReceiptsRetained"] == 884 and manifest["LogicalTanksRetained"] == 10
assert manifest["NoPriorRawOrCurrentRuntimeGeometryReplacement"]
paths = {row["Path"]: row for row in manifest["ExactFiles"]}
assert len(paths) == len(manifest["ExactFiles"])
for relative, row in paths.items():
    p = PACK / relative
    assert p.resolve().is_relative_to(PACK.resolve()) and p.is_file()
    assert len(p.read_bytes()) == row["Bytes"] and digest(p.read_bytes()) == row["SHA256"]
assert {p.relative_to(PACK).as_posix() for p in PACK.rglob("*") if p.is_file()} == set(paths) | {"README.md", "PORTABLE_EXACT_WALL_SOURCE_MANIFEST.json"}
raw = read("OWNER_ENCLOSED_ROOMS_FINAL_V3_NEW_RAW_SOURCE_EXPORT_AND_ROUNDTRIP_PROOF.json")
assert raw["Pass"] and not raw["Issues"]
assert raw["ExactActualSourceSHA256"] == manifest["ExactActualWallSourceBlendSHA256"]
assert raw["SourceOnlyNoNativeOrEconomyActivation"] and raw["AllPriorRawSourceAssetsExcludedFromNewExport"]
assert raw["ActualNewOnlySharedNearFarRawCount"] == 10 and raw["ActualExportedNewMeshCount"] == 107
assert raw["ActualExportedNewTriangles"] == 3808
assert len({row["SHA256"] for row in raw["RawGroups"]}) == 10
assert len({(row["FloorIndex"], row["SourceRole"]) for row in raw["RawGroups"]}) == 10
assert {row["File"] for row in raw["RawGroups"]} == {p for p in paths if p.endswith(".glb")}
node_names, tris = set(), 0
for row in raw["RawGroups"]:
    data = (PACK / row["File"]).read_bytes()
    assert digest(data) == row["SHA256"] and len(data) == row["Bytes"]
    magic, version, total = struct.unpack_from("<4sII", data)
    assert (magic, version, total) == (b"glTF", 2, len(data))
    length, kind = struct.unpack_from("<I4s", data, 12)
    assert kind == b"JSON"
    gltf = json.loads(data[20:20 + length])
    assert all("uri" not in x for x in gltf.get("buffers", []) + gltf.get("images", []))
    assert not any(gltf.get(k) for k in ("animations", "skins", "cameras"))
    names = {node["name"] for node in gltf["nodes"] if "mesh" in node}
    assert names == set(row["ActualNodeNames"]) and not node_names & names
    node_names |= names
    mesh_tris = []
    for mesh in gltf["meshes"]:
        count = 0
        for prim in mesh["primitives"]:
            assert prim.get("mode", 4) == 4
            n = gltf["accessors"][prim["indices"]]["count"]
            assert n % 3 == 0
            count += n // 3
        mesh_tris.append(count)
    count = sum(mesh_tris[node["mesh"]] for node in gltf["nodes"] if "mesh" in node)
    assert count == row["ActualTriangles"]
    tris += count
    assert row["ActualSourceOnlySharedNearFarNoDuplicateRaw"] and row["NoNativeAssetIdentityOrActivation"]
    if row["SourceRole"] == "PrintedSignsVisualOnly":
        assert row["NoPhysicsFromPrintedSigns"]
assert len(node_names) == 107 and tris == 3808
plan = read("OWNER_ENCLOSED_ROOM_PARTITION_MEASURED_PLAN_V3.json")
assert digest((PACK / "OWNER_ENCLOSED_ROOM_PARTITION_MEASURED_PLAN_V3.json").read_bytes()) == manifest["ExactMeasuredRoomPlanSHA256"]
assert plan["NoNativePublicationOrGameplayActivation"] is True
assert plan["NoTankWaterOrHistoricalReceiptChange"]
layout = read("OWNER_FULL_HEIGHT_ROOM_WALL_V3_FINAL_ACTUAL_WITNESS_DORMANT_POLICY_PROPOSAL.json")
assert layout["LayoutSHA256"] == manifest["ExactDormantCandidateLayoutSHA256"]
assert layout["NativeCommissioned"] is False and len(layout["Defaults"]) == 34 and len(layout["Floors"]) == 5
accept = read("ACTUAL_FINAL_SOURCE_BOUND_V3_EXTENDED_CANONICAL_ACCEPTANCE_PROOF.json")
assert accept["Pass"] and accept["Assertions"] == 13113 and accept["HistoricalReceiptRows"] == 884 and accept["LogicalTankIds"] == 10
assert accept["ExactActualFinalPhysicalSourceBoundToDormantPolicy"] and accept["NativeLayoutCommitStillDisabled"]
assert accept["PriorLayoutRefusesAutomaticMigration"] and accept["FreshNoGrant"]
assert accept["F01OptionalConnectorNoPermanentCanonicalProtected"]
assert accept["ExactDormantCandidateSpecSHA256"] == digest((PACK / "OWNER_FULL_HEIGHT_ROOM_WALL_V3_FINAL_ACTUAL_WITNESS_DORMANT_POLICY_PROPOSAL.json").read_bytes())
assert not accept["NativeGeometryCommissioned"] and not accept["NativeEconomyActivated"]
print("PASS: ten exact additive actual raw wall/sign groups; 107 nodes, 3808 triangles, 884 unchanged historical rights and independent dormant source proof. Native off.")
