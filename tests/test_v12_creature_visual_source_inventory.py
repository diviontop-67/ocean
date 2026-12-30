"""Portable exact source-only creature visual inventory. No native admission."""
from __future__ import annotations

from collections import Counter
from hashlib import sha256
import json
from pathlib import Path, PurePosixPath
import re
import struct

ROOT = Path(__file__).resolve().parents[1]
PACK = PurePosixPath("art/creature_visual_motion_source_v1")
MANIFEST = PACK / "reports/PORTABLE_ACTUAL_CREATURE_VISUAL_SOURCE_MANIFEST.json"
RAW_PROOF = PACK / "reports/INDEPENDENT_ACTUAL_CREATURE_RAW_SKIN_VISUAL_CURVE_INTEGRITY_PROOF.json"
CATALOG = PACK / "catalog/CreatureVisualMotionSourceCatalog.json"
CURVES = PACK / "catalog/CreatureVisualCurves.json"
DISPLAY = PACK / "catalog/CreatureVisualSpecimenDisplayOverlay.json"
DISPLAY_CURVES = PACK / "catalog/CreatureVisualSpecimenDisplayCurves.json"
NEW_TIERS = {
    "AmericanLobster": {"Near"},
    "AtlanticBlueCrab": {"Near"},
    "BigfinReefSquid": {"Near", "LOD1", "LOD2"},
    "CommonBottlenoseDolphin": {"Near"},
    "CommonCuttlefish": {"Near", "LOD1", "LOD2"},
    "DumboOctopus": {"Near", "LOD1", "LOD2"},
    "GiantPacificOctopus": {"Near", "LOD1", "LOD2"},
    "GreenTurtle": {"Near", "LOD1", "LOD2"},
    "HarborSeal": {"Near"},
}
ALL_TIERS = {"Near", "LOD1", "LOD2"}


def require_path(text: str) -> PurePosixPath:
    assert isinstance(text, str) and "\\" not in text and "\x00" not in text
    path = PurePosixPath(text)
    assert not path.is_absolute() and all(p not in (".", "..") for p in path.parts)
    assert path.as_posix() == text and path.parts and path.parts[0] == "art"
    return path


def digest(raw: bytes) -> str:
    return sha256(raw).hexdigest()


def assert_sha(text: str) -> None:
    assert re.fullmatch(r"[0-9a-f]{64}", text), text


def read_json(path: PurePosixPath) -> tuple[dict, str]:
    raw = (ROOT / path).read_bytes()
    return json.loads(raw), digest(raw)


def inspect_glb(raw: bytes, label: str) -> None:
    # Strict local source identity/header validation. Actual decoded skin/geometry
    # and fresh-import motion are separate art acceptance receipts.
    magic, version, total = struct.unpack_from("<4sII", raw)
    assert magic == b"glTF" and version == 2 and total == len(raw), label
    cursor = 12
    gltf = None
    kinds = []
    while cursor < len(raw):
        assert cursor + 8 <= len(raw), label
        n, kind = struct.unpack_from("<I4s", raw, cursor)
        cursor += 8
        assert n % 4 == 0 and cursor + n <= len(raw), label
        kinds.append(kind)
        if kind == b"JSON":
            assert gltf is None and len(kinds) == 1, label
            gltf = json.loads(raw[cursor:cursor+n])
        cursor += n
    assert cursor == len(raw) and kinds == [b"JSON", b"BIN\x00"] and gltf is not None, label
    assert gltf["asset"]["version"] == "2.0", label
    assert gltf.get("skins") and gltf.get("animations"), label
    # No file/network dependency for any accepted raw source.
    assert all("uri" not in r or r["uri"].startswith("data:")
               for k in ("buffers", "images") for r in gltf.get(k, [])), label


def descriptor_payload(descriptor: dict, rig: str, payloads: dict) -> None:
    key = descriptor["CurvePayloadSHA256"]
    assert_sha(key)
    payload = payloads[key]
    assert payload["RigSignature"] == rig
    assert payload["DurationSeconds"] == descriptor["Seconds"] > 0
    assert payload["Loop"] is descriptor["Loop"]
    assert isinstance(descriptor["ExactClipName"], str) and descriptor["ExactClipName"]
    assert payload["Curves"]


def verify() -> None:
    manifest, manifest_hash = read_json(MANIFEST)
    raw_proof, _ = read_json(RAW_PROOF)
    catalog, catalog_hash = read_json(CATALOG)
    curves, curve_hash = read_json(CURVES)
    display, display_hash = read_json(DISPLAY)
    display_curves, display_curve_hash = read_json(DISPLAY_CURVES)
    for row in (manifest, catalog, display, raw_proof):
        assert row["SourceOnly"] is True
        assert row["GameplayActivated"] is False
        assert row["NativeStudioVerified"] is False
    assert manifest["NoSourceCatalogueRuntimeAuthority"] is True
    assert manifest["LargeSourceCurvesNotRuntimeReplicated"] is True
    assert manifest["RuntimeCodeModuleOnly"] == "src/overhaul_world/CreatureVisualMotionSourceResolver.luau"
    assert catalog["NativeAnimationIdsFabricated"] is False
    assert catalog_hash == manifest["PortableCatalogSHA256"] == display["BaseRichCatalogSHA256"]
    assert curve_hash == manifest["ActualUnchangedCurveSHA256"] == catalog["CompiledCurveFileSHA256"]
    assert display_hash == manifest["PortableDisplayOverlaySHA256"]
    assert display_curve_hash == manifest["ActualUnchangedDisplayCurvesSHA256"] == display["DisplayCurvesSHA256"]
    assert raw_proof["Pass"] is True and raw_proof["ActualIssues"] == []
    assert raw_proof["ExactManifestSHA256"] == manifest_hash
    assert raw_proof["ExactPortableBaseCatalogSHA256"] == catalog_hash
    assert raw_proof["ExactCompiledCurvesSHA256"] == curve_hash
    assert raw_proof["ExactSpecimenDisplayOverlaySHA256"] == display_hash
    assert raw_proof["ExactSpecimenDisplayCurvesSHA256"] == display_curve_hash
    assert raw_proof["ActualDistinctAllRawBlobHashes"] == 145
    assert raw_proof["ActualOriginalOldRawHashesDirectComparison"] == 126
    assert raw_proof["ActualNewRawCount"] == 19
    assert catalog["Schema"] == 1 and len(catalog["Families"]) == 51
    assert len(manifest["Rows"]) == 145
    family_keys = [x["Key"] for x in catalog["Families"]]
    assert len(set(family_keys)) == 51
    tiers = {(family["Key"], tier): row
             for family in catalog["Families"] for tier, row in family["Tiers"].items()}
    assert len(tiers) == 145
    decoded = {(row["VisualKey"], row["Tier"]): row
               for row in raw_proof["ActualAllRawRowsGeometryAndRig"]}
    assert len(decoded) == len(raw_proof["ActualAllRawRowsGeometryAndRig"]) == 145
    assert decoded.keys() == tiers.keys()
    seen_ids: set[tuple[str, str]] = set()
    seen_paths: set[PurePosixPath] = set()
    seen_hashes: set[str] = set()
    old, new = {}, {}
    new_bytes = 0
    for row in manifest["Rows"]:
        key, tier = row["VisualKey"], row["Tier"]
        raw_path = require_path(row["RepositoryRelativeSourcePath"])
        identity = (key, tier)
        assert identity not in seen_ids and raw_path not in seen_paths
        assert row["SourceSHA256"] not in seen_hashes
        seen_ids.add(identity)
        seen_paths.add(raw_path)
        seen_hashes.add(row["SourceSHA256"])
        assert row["NativeStudioVerified"] is False and raw_path.suffix == ".glb"
        assert_sha(row["SourceSHA256"])
        assert_sha(row["RigBindSHA256"])
        expected = tiers[identity]
        assert expected["NativeStudioVerified"] is False and expected["NativeAnimationIds"] == {}
        assert expected["VisualKey"] == key and expected["Tier"] == tier
        assert expected["SourceRelativePath"] == raw_path.as_posix()
        assert expected["SourceSHA256"] == row["SourceSHA256"]
        assert expected["RigBindSHA256"] == row["RigBindSHA256"]
        assert 0 < expected["ActualTriangles"] <= 20_000
        assert expected["JointCount"] == len(expected["JointNames"]) > 0
        checked = decoded[identity]
        assert checked["RawSHA256"] == row["SourceSHA256"]
        assert checked["RigBindSHA256"] == row["RigBindSHA256"]
        assert checked["ActualSkinnedVertices"] == expected["ActualSkinnedVertices"]
        assert checked["ActualSkinnedTriangles"] == expected["ActualTriangles"]
        assert 0 < checked["ActualIndividualMeshMaximumTriangles"] <= 20_000
        assert checked["ActualRawPrimitiveDegenerateFaces"] == 0
        actual = ROOT / raw_path
        assert actual.is_file() and not actual.is_symlink(), raw_path
        assert actual.resolve().is_relative_to(ROOT.resolve()), raw_path
        raw = actual.read_bytes()
        assert len(raw) == row["Bytes"] and digest(raw) == row["SourceSHA256"], raw_path
        inspect_glb(raw, raw_path.as_posix())
        if row["ReceiptScope"] == "ExistingExactRepositoryRawNoCopy":
            assert raw_path.parts[1] in ("ocean_checkpoint_11", "ocean_checkpoint_12", "ocean_checkpoint_13")
            old.setdefault(key, set()).add(tier)
        else:
            assert row["ReceiptScope"] == "NewSelectedVisualRawSourceOnly"
            assert raw_path.parent == PACK / "raw"
            new.setdefault(key, set()).add(tier)
            new_bytes += len(raw)
    assert seen_ids == tiers.keys()
    assert len(old) == 42 and all(value == ALL_TIERS for value in old.values())
    assert new == NEW_TIERS and set(new).isdisjoint(old)
    assert manifest["ExistingExactFishRawReferencesNotCopied"] == 126
    assert manifest["ActualNewSelectedNonfishSourceTiers"] == 19
    assert new_bytes == manifest["ActualNewSelectedNonfishRawBytes"] == 101_471_716
    # No accidental duplicate source/fish paths inside the new raw package.
    assert {x.relative_to(ROOT).as_posix() for x in (ROOT / PACK / "raw").iterdir()
            if x.is_file()} == {p.as_posix() for p in seen_paths if p.parent == PACK / "raw"}
    payloads = curves["Payloads"]
    extra = display_curves["Payloads"]
    assert not (payloads.keys() & extra.keys())
    count = 0
    for row in tiers.values():
        for clip in row["Modes"].values():
            descriptor_payload(clip, row["RigBindSHA256"], payloads)
            count += 1
    assert count == 326
    combined = {**payloads, **extra}
    observed = set()
    generated = 0
    for patch in display["Rows"]:
        identity = (patch["VisualKey"], patch["Tier"])
        assert identity not in observed and patch["Mode"] == "VisualDisplay"
        observed.add(identity)
        assert "VisualDisplay" not in tiers[identity]["Modes"]
        descriptor = patch["Descriptor"]
        descriptor_payload(descriptor, tiers[identity]["RigBindSHA256"], combined)
        generated += descriptor["RequiresGeneratedClipExport"] is True
    assert observed == tiers.keys() and generated == 142 and len(observed) == 145
    # Every actual asset is known; untrusted path escape remains rejected.
    for bad in ("../private.glb", "/private.glb", "art/../private.glb", "art//bad.glb", "art\\bad.glb"):
        try:
            require_path(bad)
        except AssertionError:
            continue
        raise AssertionError(f"invalid source path accepted: {bad}")
    print("PASS exact 51 source families, 145 rig tiers, 126 immutable old raw references, 19 new selected GLBs, 326 base clips, 145 display source modes; no native activation")


if __name__ == "__main__":
    verify()
