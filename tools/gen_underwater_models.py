#!/usr/bin/env python3
"""Launcher for the cold-temperate North Atlantic underwater GLB asset pack.

Finds a local headless Blender executable and runs
blender/underwater/build_underwater_assets.py, which generates:

  assets/models/underwater/{reef,coral,kelp,fauna,wreck}/*.glb
  assets/models/underwater/textures/*.png
  assets/models/underwater/asset_manifest.json

Blender 5.3 is installed on this workstation, so the Blender route is used
(real geometry, box-projected UVs, PBR node materials, GLB export with +Y up /
front -Z). No pure-Python fallback is shipped: if Blender is absent the script
exits non-zero with a clear error instead of writing placeholder geometry.

Usage:
  python tools/gen_underwater_models.py
  python tools/gen_underwater_models.py --only Fish_Cod_A,ReefRock_Arch_A
  BLENDER_EXE="C:/path/to/blender.exe" python tools/gen_underwater_models.py
"""

from __future__ import annotations

import argparse
import glob
import json
import os
import shutil
import subprocess
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
BUILD_SCRIPT = ROOT / "blender" / "underwater" / "build_underwater_assets.py"
MANIFEST = ROOT / "assets" / "models" / "underwater" / "asset_manifest.json"


def find_blender() -> str | None:
    env = os.environ.get("BLENDER_EXE")
    if env and Path(env).is_file():
        return env
    found = shutil.which("blender")
    if found:
        return found
    patterns = [
        "C:/Program Files/Blender Foundation/*/blender.exe",
        "C:/Program Files (x86)/Steam/steamapps/common/Blender/blender.exe",
        str(Path.home() / "scoop/apps/blender/current/blender.exe"),
    ]
    candidates: list[str] = []
    for pat in patterns:
        candidates.extend(glob.glob(pat))
    if candidates:
        candidates.sort(reverse=True)
        return candidates[0]
    return None


def main(argv=None) -> int:
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("--only", default="", help="Comma-separated logical keys or LOD keys to regenerate")
    parser.add_argument("--skip-textures", action="store_true", help="Reuse existing textures/ PNGs")
    parser.add_argument("--blender", default="", help="Explicit path to blender executable")
    args = parser.parse_args(argv)

    if not BUILD_SCRIPT.exists():
        print(f"ERROR: missing builder {BUILD_SCRIPT}", file=sys.stderr)
        return 2

    blender = args.blender or find_blender()
    if not blender:
        print(
            "ERROR: Blender executable not found. Install Blender 5.3+ or set BLENDER_EXE; "
            "this generator requires real Blender geometry export (no placeholder fallback).",
            file=sys.stderr,
        )
        return 3

    cmd = [
        blender,
        "--background",
        "--factory-startup",
        "--python",
        str(BUILD_SCRIPT),
        "--",
    ]
    if args.only:
        cmd += ["--only", args.only]
    if args.skip_textures:
        cmd += ["--skip-textures"]
    print(f"[gen_underwater] {blender}", flush=True)
    result = subprocess.run(cmd, cwd=str(ROOT))
    if result.returncode != 0:
        print(f"ERROR: Blender build failed with exit code {result.returncode}", file=sys.stderr)
        return result.returncode
    if not MANIFEST.exists():
        print(f"ERROR: build finished but manifest is missing: {MANIFEST}", file=sys.stderr)
        return 4
    data = json.loads(MANIFEST.read_text(encoding="utf-8"))
    assets = data.get("assets", {})
    glb = sum(1 for v in assets.values() if str(v.get("file", "")).endswith(".glb"))
    tex = len(list((ROOT / "assets" / "models" / "underwater" / "textures").glob("*.png")))
    print(
        f"[gen_underwater] OK manifest entries={len(assets)} (logical={data.get('logicalKeyCount')}) "
        f"glb={glb} textures={tex} -> {MANIFEST.relative_to(ROOT).as_posix()}",
        flush=True,
    )
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
