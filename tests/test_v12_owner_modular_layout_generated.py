"""Exact measured immutable modular layout generator, native remains disabled."""
import importlib.util
from pathlib import Path
ROOT = Path(__file__).resolve().parents[1]
spec = importlib.util.spec_from_file_location("generate_owner_modular_layout_data", ROOT / "tools/generate_owner_modular_layout_data.py")
g = importlib.util.module_from_spec(spec)
spec.loader.exec_module(g)
assert g.OUTPUT.read_bytes() == g.generate()
print("PASS deterministic exact source-only modular layout fixture; no native activation")
