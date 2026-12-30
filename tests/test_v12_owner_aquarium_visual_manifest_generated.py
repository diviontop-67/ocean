"""Actual source candidate visibility registry: exact generated data, no native."""
import importlib.util
from pathlib import Path
ROOT = Path(__file__).resolve().parents[1]
spec = importlib.util.spec_from_file_location("generate_owner_aquarium_visual_manifest_data", ROOT / "tools/generate_owner_aquarium_visual_manifest_data.py")
g = importlib.util.module_from_spec(spec)
spec.loader.exec_module(g)
assert g.OUTPUT.read_bytes() == g.generate()
print("PASS deterministic actual source-only visual manifest; no native activation")
