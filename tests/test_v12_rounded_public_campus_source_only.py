"""Exact rounded campus new-source candidate; no deployed map authority."""
from pathlib import Path
import hashlib
import json
import struct
ROOT = Path(__file__).resolve().parents[1]
PACK = ROOT / "art/tidelight_rounded_public_campus_source_v3"
def sha(data):
    return hashlib.sha256(data).hexdigest()
def read(name):
    return json.loads((PACK / name).read_bytes())
def raw_stats(name, expected):
    data = (PACK / name).read_bytes()
    assert sha(data) == expected
    assert struct.unpack_from("<4sII", data) == (b"glTF", 2, len(data))
    n, kind = struct.unpack_from("<I4s", data, 12)
    assert kind == b"JSON"
    d = json.loads(data[20:20 + n])
    assert not any("uri" in x for x in d.get("buffers", []) + d.get("images", []))
    assert not any(d.get(x) for x in ("skins", "animations", "cameras"))
    triangles = []
    for mesh in d["meshes"]:
        count = 0
        for pr in mesh["primitives"]:
            assert pr.get("mode", 4) == 4
            n = d["accessors"][pr.get("indices", pr["attributes"]["POSITION"])]["count"]
            assert n % 3 == 0
            count += n // 3
        triangles.append(count)
    actual = [node for node in d["nodes"] if "mesh" in node]
    return len(actual), sum(triangles[node["mesh"]] for node in actual)
whitelist = read("PORTABLE_EXACT_ROUNDED_SOURCE_ART_WHITELIST.json")
qual = read("PORTABLE_ROUNDED_CAMPUS_FINAL_SOURCE_QUALIFICATION_AND_OLD_RAW_REFS.json")
assert whitelist["NoNativeOrRuntimeActivation"] and whitelist["NoPrivateOriginalMasterOrPaths"]
assert qual["RootApprovedCorrectedRenderedSourceCandidateOnly"]
assert not qual["NativeStudioVerified"] and not qual["NativeGameplayActivated"] and qual["NoNativePlotOrStationAssignment"]
assert sha((PACK / "PORTABLE_EXACT_ROUNDED_SOURCE_ART_WHITELIST.json").read_bytes()) == qual["ExactOriginalPortableSourceWhitelistSHA256"]
assert sha((PACK / "ACTUAL_ROUNDED_FINAL_GROUPED_VISUAL_REVIEW_RECEIPT.json").read_bytes()) == qual["ExactActualFinalGroupedReviewReceiptSHA256"]
rows = whitelist["Files"]
assert len(rows) == len({r["Path"] for r in rows}) == 18
for row in rows:
    p = ROOT / row["Path"]
    assert p.resolve().is_relative_to(PACK.resolve())
    data = p.read_bytes()
    assert sha(data) == row["SHA256"] and len(data) == row["Bytes"]
expected_extra = {"PORTABLE_EXACT_ROUNDED_SOURCE_ART_WHITELIST.json", "ACTUAL_ROUNDED_FINAL_GROUPED_VISUAL_REVIEW_RECEIPT.json",
                  "PORTABLE_ROUNDED_CAMPUS_FINAL_SOURCE_QUALIFICATION_AND_OLD_RAW_REFS.json",
                  "INDEPENDENT_ROUNDED_ACTUAL_DIRECT_RAW_GEOMETRY_AND_CAP_PARENT_TOP_PARITY_PROOF.json"}
assert {str(p.relative_to(PACK)) for p in PACK.rglob("*") if p.is_file()} == {str((ROOT/r["Path"]).relative_to(PACK)) for r in rows} | expected_extra
m = read("OWNER_ROUNDED_RADIAL_MINIMUM_PLAYABLE_ACTUAL_SOURCE_MANIFEST.json")
assert m["NoDuplicateOwnerExteriorOrInteriorSource"] and m["NoNativeOrWorldOwnershipOrSpawnOrVehicleActivation"]
assert m["OneStarterMVPSourcePlotId"] == "Plot02" and m["OtherFiveReserveAndNeutralPathsOnly"]
assert len(m["ActualSourceRawGroups"]) == 6
nodes, tris = 0, 0
for row in m["ActualSourceRawGroups"]:
    count, t = raw_stats(row["RawRelativePath"], row["ExactRawSHA256"])
    assert t == row["ActualTriangles"]
    nodes += count
    tris += t
assert (nodes, tris) == (237, 111906) == (m["ActualSourceMeshCount"], m["ActualSourceTriangleCount"])
cap = read("ROUNDED_CAMPUS_ACTUAL_NONCOLLISION_VISUAL_PAVING_CAPS_MANIFEST.json")
assert cap["ExactImmutablePriorPhysicalMasterSHA256"] == m["ExactModelSHA256"] and cap["AllPriorSourcePhysicalProofsApplyUnchanged"]
assert cap["AllNewMeshesExplicitNoncollisionAndNoOwnershipOrSpawnAuthority"]
assert raw_stats(cap["ExactRawGLB"], cap["ExactRawSHA256"]) == (15, 1538)
cap_proof = read("ACTUAL_ROUNDED_VISUAL_CAP_SOURCE_AND_RAW_PROOF.json")
assert cap_proof["AllParentPhysicalRawAndSupportGeometryUnchanged"] and cap_proof["ActualAllPass"]
assert cap_proof["ActualCapsAreSourceOnlyNeverPhysicsOrOwnership"]
independent = read(qual["IndependentFinalCapAndPhysicalRawProofFilename"])
assert sha((PACK / qual["IndependentFinalCapAndPhysicalRawProofFilename"]).read_bytes()) == qual["ExactIndependentFinalCapAndPhysicalRawProofSHA256"]
assert qual["IndependentDirectCapAndPhysicalRawParityPassed"] and independent["Pass"] and independent["SourceOnly"]
assert independent["NoPhysicsSupportOrSourceGeometryChanged"] and independent["NoNativeCollisionOrAuthorityFromVisualCap"]
assert independent["ActualPhysicalAndRetainedVisualTriangles"] == 111906 and independent["ActualVisualCapOnlyTriangles"] == 1538
assert independent["ExactCorrectedVisualCapRawSHA256"] == cap["ExactRawSHA256"]

p = read("OWNER_ROUNDED_RADIAL_MINIMUM_PLAYABLE_MEASURED_SITE_PLAN_V3.json")
assert p["SourceOnly"] and not p["NativeOrLiveWorldActivation"]
assert {row["PlotId"] for row in p["ActualPlotReservations"]} == {f"Plot{i:02d}" for i in range(1, 7)}
assert len(p["PublicFootRouteGraph"]) == 15
routes = read("INDEPENDENT_ACTUAL_ROUNDED_RADIAL_PUBLIC_SOURCE_GEOMETRY_QA.json")
assert routes["ActualAllPublicRouteChecksPass"] and not routes["ActualRouteFailures"]
assert len(routes["ActualPublicRouteChecks"]) == 15
assert all(row["ActualUnsupported"] == row["ActualHeadroomBlocked"] == row["ActualContinuousObstacleIntrusions"] == 0 for row in routes["ActualPublicRouteChecks"])
seams = read("INDEPENDENT_ROUNDED_V3_ACTUAL_OWNER_AND_BOTH_REFUGE_SEAM_PROOF.json")
assert seams["Pass"] and not seams["NativePhysicsStudioOrGameplayVerified"]
assert len(seams["ActualCombinedOwnerAndPublicRoutes"]) == 12
assert {row["PlotId"] for row in seams["ActualCombinedOwnerAndPublicRoutes"]} == {f"Plot{i:02d}" for i in range(1, 7)}
assert all(row["Unsupported"] == row["BlockedHeadroom"] == 0 for row in seams["ActualCombinedOwnerAndPublicRoutes"])
coast = read("INDEPENDENT_ROUNDED_V3_ACTUAL_COAST_AND_OLD_UNDERWATER_PROOF.json")
assert coast["Pass"] and not coast["NativePhysicsOrLandWaterMembershipChanges"]
assert sha((PACK / "INDEPENDENT_ROUNDED_V3_ACTUAL_COAST_AND_OLD_UNDERWATER_PROOF.json").read_bytes()) == qual["ExactHistoricalUnderwaterProofSHA256"]
old = qual["CanonicalRepoRelativePreservedOldRawSources"]
assert len(old) == len(coast["ExactPreservedUnderwaterRawRegionSources"]) == 8
for a, b in zip(old, coast["ExactPreservedUnderwaterRawRegionSources"]):
    assert a["ExactOldRawSHA256"] == b["SHA256"]
    data = (ROOT / a["CanonicalRepoRelativePath"]).read_bytes()
    assert sha(data) == a["ExactOldRawSHA256"] and len(data) == a["ExactOldRawBytes"]
visual = read("ACTUAL_ROUNDED_FINAL_GROUPED_VISUAL_REVIEW_RECEIPT.json")
assert visual["VisualQAActualSourceRenderInspected"]["PriorCoplanarBlackArtifactRemoved"] and visual["NoNativeOrCurrentWorldActivation"]
print("PASS exact seven rounded-camp site raws (237 physical/visual mesh +15 cap nodes;113444 triangles), all6 sites/15 routes/12 refuge seam checks, preserved eight old underwater raw identities, no native or map authority.")
