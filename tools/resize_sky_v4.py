#!/usr/bin/env python3
"""Upscale the 768x768 StormSkyV4/V4Flash faces to 1024x1024 (Roblox Sky requires
power-of-two square textures) with LANCZOS, preserving cloud structure."""
from pathlib import Path
from PIL import Image

ROOT = Path(__file__).resolve().parent.parent
SRC = ROOT / "assets" / "sky_v3" / "enhanced"
DST = ROOT / "assets" / "sky_v3" / "enhanced_1024"

FACES = ["Rt", "Lf", "Up", "Dn", "Bk", "Ft"]
VARIANTS = ["StormSkyV4", "StormSkyV4Bg"]
VARIANTS = ["StormSkyV4", "StormSkyV4Flash"]


def main() -> None:
    DST.mkdir(parents=True, exist_ok=True)
    for prefix in VARIANTS:
        for face in FACES:
            src = SRC / f"{prefix}_{face}.png"
            dst = DST / f"{prefix}_{face}.png"
            if not src.exists():
                rel = src.relative_to(ROOT)
                pts = list((ROOT / "assets" / "sky_v3").rglob(f"{prefix}_{face}.png"))
                if not pts:
                    raise SystemExit(f"missing source {rel}")
                src = pts[0]
            src_img = Image.open(src).convert("RGB")
            if src_img.size != (768, 768):
                print(f"warn size {src}: {src_img.size}")
            im = src_img.resize((1024, 1024), Image.Resampling.LANCZOS)
            im = im.resize((1024, 1024))
            im.save(dst, "PNG", optimize=False)
            print("OK", dst.relative_to(ROOT), im.size)


if __name__ == "__main__":
    main()
