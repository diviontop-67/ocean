"""Actual additive original Entry three-role source proof; native public held."""
from pathlib import Path
import hashlib
import json
import math
import struct

ROOT = Path(__file__).resolve().parents[1]
PACK = ROOT / "art/owner_historical_public_entry_source_v1"
def sha(b):
    return hashlib.sha256(b).hexdigest()
def read(name):
    return json.loads((PACK / name).read_bytes())
def gltf(data):
    assert struct.unpack_from("<4sII", data) == (b"glTF", 2, len(data))
    size, kind = struct.unpack_from("<I4s", data, 12)
    assert kind == b"JSON"
    doc = json.loads(data[20:20 + size])
    size_bin, kind_bin = struct.unpack_from("<I4s", data, 20 + size)
    assert kind_bin == b"BIN\0"
    return doc, data[28 + size:28 + size + size_bin]
def access(doc, data, i):
    a = doc["accessors"][i]
    v = doc["bufferViews"][a["bufferView"]]
    fmt = "<" + {5126: "f", 5123: "H", 5125: "I"}[a["componentType"]] * {"SCALAR": 1, "VEC3": 3}[a["type"]]
    width = struct.calcsize(fmt)
    start = v.get("byteOffset", 0) + a.get("byteOffset", 0)
    stride = v.get("byteStride", width)
    return [struct.unpack_from(fmt, data, start + j * stride) for j in range(a["count"])]
manifest = read("PORTABLE_EXACT_HISTORICAL_PUBLIC_ENTRY_SOURCE_MANIFEST.json")
assert manifest["SourceOnly"] and not manifest["NativeStudioVerified"] and not manifest["NativeGameplayActivated"]
assert manifest["NoNewPriceOrRights"] and manifest["NoForcedLayoutMigration"] and manifest["NoHistoricalSourceReplacement"]
assert manifest["AllOriginal884RightsAnd10TankIdsRetained"] and manifest["AllThreeRemainHeldForActualNativePublicCommission"]
paths = {r["RelativePath"]: r for r in manifest["ExactFiles"]}
assert len(paths) == len(manifest["ExactFiles"]) and sum(p.endswith(".glb") for p in paths) == 3
assert {str(p.relative_to(PACK)) for p in PACK.rglob("*") if p.is_file()} == set(paths) | {"PORTABLE_EXACT_HISTORICAL_PUBLIC_ENTRY_SOURCE_MANIFEST.json"}
for path, row in paths.items():
    data = (PACK / path).read_bytes()
    assert (PACK / path).resolve().is_relative_to(PACK.resolve())
    assert len(data) == row["Bytes"] and sha(data) == row["SHA256"]
raw = read("ACTUAL_HISTORICAL_ENTRY_THREE_ROLE_DERIVED_RAW_GEOMETRY_AND_ROUTE_CANDIDATE.json")
assert raw["ActualFullProtectedPathIntersectionCount"] == 0 and raw["ActualMinimumLowProjectionToProtectedPlanDistance"] > .23
assert raw["AllObservedOtherActiveLowSourceBoundsOverlapCount"] == 0 and raw["EachActualPrimitiveExtentGreaterThanPoint05"]
assert raw["NoExteriorOrGuardOrLiftSourceAlias"] and raw["NoMechanicalClosureOrCollisionFromCandidate"]
# Clip the actual transformed triangles to the 16-wide front arrival rectangle.
# Looking only for low vertices misses sloping triangles crossing its boundary.
def clip(poly, axis, limit, sign):
    out = []
    for v, w in zip(poly, poly[1:] + poly[:1]):
        iv, iw = sign * (v[axis] - limit) >= 0, sign * (w[axis] - limit) >= 0
        if iv:
            out.append(v)
        if iv != iw:
            f = (limit - v[axis]) / (w[axis] - v[axis])
            out.append(tuple(a + f * (b - a) for a, b in zip(v, w)))
    return out

def v3_y(y):
    raised = y + .17 * max(0, min(1, y - 7))
    crown_scale = (12.42 - 10.07) / (15.971179962158203 + .17 - 10.07)
    return min(raised, 10.07) + max(0, raised - 10.07) * crown_scale

triangles = 0
all_bounds = {}
arrival_min = {}

for row in raw["ActualNewPieces"]:
    original = [(ROOT / p).read_bytes() for p in row["OriginalExactNearAndLOD1RepoPaths"]]
    assert original[0] == original[1] and sha(original[0]) == row["OldBothTierSameSHA256"]
    derived = (PACK / row["ActualSharedDerivativeRelativePath"]).read_bytes()
    assert sha(derived) == row["DerivedSHA256"]
    j, old_bin = gltf(original[0])
    k, new_bin = gltf(derived)
    assert j["meshes"] == k["meshes"] and j["materials"] == k["materials"]
    assert j["nodes"][0]["extras"]["PieceId"] == row["HistoricalReceiptId"]
    assert k["nodes"][0]["extras"]["OriginalHistoricalReceiptId"] == row["HistoricalReceiptId"]
    mutable = set()
    actual_count = 0
    frame = row["HistoricalReceiptId"].endswith(":Frame")
    depth_scale = 0.55 if frame else 1.5
    vertices = []
    crossing = []
    ox, oy, oz = row["SourceLocalPivotWorldXYZ"]
    assert row["SourceYawDegrees"] == 180
    for mesh in j["meshes"]:
        for pr in mesh["primitives"]:
            index = pr["indices"]
            old_index = access(j, old_bin, index)
            assert access(k, new_bin, index) == old_index
            actual_count += len(old_index) // 3
            pos = pr["attributes"]["POSITION"]
            norm = pr["attributes"]["NORMAL"]
            for acc in (pos, norm):
                view = j["bufferViews"][j["accessors"][acc]["bufferView"]]
                off = view.get("byteOffset", 0)
                mutable.update(range(off, off + view["byteLength"]))
            p = access(j, old_bin, pos)
            q = access(k, new_bin, pos)
            m = access(k, new_bin, norm)
            world = [(ox - x, oy + y, oz - z) for x, y, z in q]
            vertices.extend(world)
            for i in range(0, len(old_index), 3):
                poly = [world[old_index[i + v][0]] for v in range(3)]
                for axis, limit, sign in ((0, -8, 1), (0, 8, -1), (2, 38, 1), (2, 52, -1)):
                    poly = clip(poly, axis, limit, sign)
                if poly:
                    crossing.append(min(point[1] for point in poly))
            for (x, y, z), (a, b, c), normal in zip(p, q, m):
                expected_x = (math.copysign(abs(x) * (8.3 / 4.015) if abs(x) <= 4.015 else abs(x) + 4.285, x) if frame else x)
                assert max(abs(a - expected_x), abs(b - (v3_y(y) if frame else y)), abs(c - z * depth_scale)) < 3e-6
                assert abs(math.sqrt(sum(i * i for i in normal)) - 1) < 2e-6
            assert all(max(x[i] for x in q) - min(x[i] for x in q) > .05 for i in range(3))
    assert len(old_bin) == len(new_bin)
    assert all(a == b for i, (a, b) in enumerate(zip(old_bin, new_bin)) if i not in mutable)
    assert actual_count == row["ActualTriangles"]
    triangles += actual_count
    rid = row["HistoricalReceiptId"]
    all_bounds[rid] = [[fn(p[i] for p in vertices) for i in range(3)] for fn in (min, max)]
    arrival_min[rid] = min(crossing) if crossing else None
assert triangles == 372
rights = read("HISTORICAL_PUBLIC_ENTRY_THREE_ROLE_DORMANT_RIGHTS_CANDIDATE.json")
assert rights["NoForcedLayoutMigration"] and rights["AllPriorDefaultWitnessesIdentical"] and rights["NoNewPriceChargeOrGrant"]
for i, role in enumerate(rights["ThreePublicCoreHistoricalReceiptRoles"], 485):
    historical = role["ExactHistoricalReceipt"]
    assert historical["Index"] == i and historical["Price"]["Coins"] == 2 and historical["Price"]["BossCredit"] == 0
    assert role["NativeInstalledVisualProofStillRequired"]
assert rights["ExactOriginalHistoricalRightCount"] == 884 and rights["ExactLogicalTankCount"] == 10
native = read("EXACT_PRIVATE_NATIVE_ENTRY_IMPORT_COMMISSIONING_HANDOFF.json")
assert native["HoldActualNativePublicCommission"] and not native["NativeStudioVerified"]
assert all(x["NativeMeshAssetIds"] is None and x["NativeImportReceipts"] is None for x in native["Rows"])
accept = read("ACTUAL_HISTORICAL_PUBLIC_ENTRY_DORMANT_CANONICAL_BFS_AND_RIGHTS_ACCEPTANCE.json")
assert accept["Pass"] and accept["Assertions"] == 13113 and accept["PriorLayoutRefusesAutomaticMigration"]
assert accept["HistoricalReceiptRows"] == 884 and accept["SeparateDerivedEntrySourceCandidateNotNative"]
gates = read("ACTUAL_CANONICAL_PUBLIC_ENTRY_RIGHTS_AND_EVIDENCE_NEGATIVES.json")
assert gates["Assertions"] == 57 and gates["MissingHistoricalBitNeverPublicApproval"] and gates["AllThreeBitsWithoutNativeDoorProofStillDenied"]
frame_id = "Portal:Entry:Frame"
assert abs(arrival_min[frame_id] - 8.25) < 1e-5
assert [rid for rid, height in arrival_min.items() if height is not None] == [frame_id]
seat = read("ACTUAL_F01_HISTORICAL_ENTRY_FRESH_IMPORT_NEUTRAL_FOOTING_AND_PAID_FINISH_PROOF.json")
finish_y = max(r["ActualFinishTopYRange"][1] for r in seat["SeatRows"])
assert arrival_min[frame_id] - finish_y >= 8.0499 and seat["ActualNeutralSeatRaySamples"] == 198
assert abs(all_bounds[frame_id][1][1] - 12.5) < 1e-5
high = read("INDEPENDENT_FINAL_V3_ENTRY_FULL_HEIGHT_ACTUAL_SOURCE_CLEARANCE_PROOF.json")
paid = read("INDEPENDENT_FUTURE_HISTORICAL_ENTRY_THREE_ROLE_RAW_FOOTING_RIGHTS_GATE.json")
delta = read("ACTUAL_ENTRY_HEADER_V3_EXACT_PREVIOUS_RAW_DELTA_AND_FULL_F01_HEIGHT_OVERLAP_PROOF.json")
raw_sha = paths["ACTUAL_HISTORICAL_ENTRY_THREE_ROLE_DERIVED_RAW_GEOMETRY_AND_ROUTE_CANDIDATE.json"]["SHA256"]
assert high["ExactFinalEntryV3RawManifestSHA256"] == paid["ExactThreeRoleRawCandidateSHA256"] == raw_sha
assert delta["ExactHeaderV3RawSourceProofSHA256"] == native["ExactActualDerivedRawProofSHA256"] == raw_sha
assert high["ActualF01FullHeightMeshBoundsExamined"] == 1212 and not high["ActualPositiveMeshAABBIntersectionsAbovePaidFinish"]
for gap, _, rid, underside, observed_top in high["ClosestActualOverheadRows"]:
    assert abs(observed_top - all_bounds[rid][1][1]) < 1e-5
    assert abs(underside - all_bounds[rid][1][1] - gap) < 1e-5 and gap >= .19999
assert paid["ActualFrameBottomRawVertexSeatChecks"] == 56 and paid["MeasuredPaidFinishHeadroomLowerBound"] >= 8.0499
assert delta["RawDeltaRows"][0]["ExactUpperDecorativeCrownVerticesCompressed"] == 56
assert delta["RawDeltaRows"][0]["ExactLowerVerticesUnchanged"] == 276
assert native["CandidateLayoutSHA256"] == manifest["ProposedDormantLayoutSHA256"] == rights["ProposedDormantLayoutSHA256"] == accept["ProposedLayoutSHA256"]
for role, piece in zip(native["Rows"], raw["ActualNewPieces"]):
    rid = role["HistoricalReceiptId"]
    assert rid == piece["HistoricalReceiptId"] and role["RawSHA256"] == piece["DerivedSHA256"] == paths[role["SourceFile"]]["SHA256"]
    assert role["ActualSourceMaterialPrimitiveExtents"] == piece["ActualEachMaterialPrimitiveBounds"]
    for actual, local, world in zip(all_bounds[rid], role["ExpectedLocalBoundsXYZ"], role["ExpectedWorldBoundsXYZ"]):
        assert max(abs(a - b) for a, b in zip(actual, local)) < 1e-5
        assert max(abs(a + o - b) for a, o, b in zip(actual, role["CandidatePlot02OriginXYZ"], world)) < 1e-5
print("PASS actual three historical Entry raw derivatives; 372 triangles, robust actual parked leaves, exact old bits, no native public commissioning.")
