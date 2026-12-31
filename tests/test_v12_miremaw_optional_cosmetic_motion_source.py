"""Recreate the two benign optional visual-only source loops, never runtime."""
from pathlib import Path
import hashlib
import json
import subprocess
import sys
ROOT = Path(__file__).resolve().parents[1]
PACK = ROOT / "art/ocean_miremaw_optional_visual_motion_source"
manifest = json.loads((PACK / "PORTABLE_MIREMAW_OPTIONAL_IDLE_GLIDE_SOURCE_MANIFEST.json").read_bytes())
assert manifest["SourceOnly"] and not manifest["NativeStudioVerified"] and not manifest["GameplayActivated"]
assert manifest["OriginalArtNotDuplicated"] and manifest["NoRuntimeStateBinding"]
paths = {row["RelativePath"]: row for row in manifest["Files"]}
assert len(paths) == len(manifest["Files"]) == 8
for name, row in paths.items():
    p = PACK / name
    assert p.resolve().is_relative_to(PACK.resolve()) and p.is_file()
    data = p.read_bytes()
    assert len(data) == row["Bytes"] and hashlib.sha256(data).hexdigest() == row["SHA256"]
assert {str(p.relative_to(PACK)) for p in PACK.rglob("*") if p.is_file()} == set(paths) | {"PORTABLE_MIREMAW_OPTIONAL_IDLE_GLIDE_SOURCE_MANIFEST.json"}
patch = json.loads((PACK / "EXACT_MIREMAW_OPTIONAL_VISUAL_MOTION_APPEND_PATCH.json").read_bytes())
assert patch["SourceOnly"] and not patch["NativeStudioVerified"] and not patch["GameplayActivated"]
assert set(patch["Rows"]) == {"Near", "LOD1", "LOD2"}
for row in patch["Rows"].values():
    assert set(a["name"] for a in row["AppendAnimations"]) == {
        "Creature_Miremaw_A_VisualIdleHover", "Creature_Miremaw_A_VisualSlowGlide"}
    assert len(row["AppendAnimations"]) == 2
# The original exact immutable source is required; the vetted reconstruction
# script with no destination verifies the derivative bytes in memory only.
result = subprocess.run(
    [sys.executable, "-B", str(PACK / "apply_exact_visual_motion_append_patch.py"),
     "--source-dir", str(ROOT / "art/miremaw_visual_successor_v1/raw")],
    check=True, capture_output=True, text=True,
)
for row in patch["Rows"].values():
    assert row["DerivedSHA256"] in result.stdout
print("PASS exact immutable original Miremaw with only two new cosmetic loop source append records; 3 verified reconstructed derivative hashes, no runtime or native.")
