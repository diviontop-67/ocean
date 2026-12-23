#!/usr/bin/env python3
"""Brighten CloudComposition's dark storm-sky card textures for gameplay
readability (they were authored ~RGB 85-100 and read as black ink blots against
the storm sky gap once multiplied by the storm preset's card tint)."""
from __future__ import annotations

from pathlib import Path

import numpy as np
from PIL import Image

ROOT = Path(__file__).resolve().parent.parent
SRC = ROOT / "assets" / "sky"
OUT = SRC
FILES = {
    "sky_canopy_ceiling.png": "sky_canopy_ceiling_bright.png",
    "sky_stormwall_tower.png": "sky_stormwall_tower_bright.png",
    "sky_stormwall_anvil.png": "sky_stormwall_anvil_bright.png",
    "sky_shelf_wedge.png": "sky_shelf_wedge_bright.png",
    "sky_mammatus.png": "sky_mammatus_bright.png",
    "sky_scud_ragged.png": "sky_scud_ragged_bright.png",
}
GAIN = 1.72
LIFT = 10.0


def main() -> None:
    for src_name, dst_name in FILES.items():
        im = Image.open(SRC / src_name).convert("RGBA")
        a = np.asarray(im).astype(np.float64)
        rgb = a[..., :3]
        rgb = np.clip(rgb * GAIN + LIFT, 0, 255)
        a[..., :3] = rgb
        out = Image.fromarray(np.clip(a + 0.5, 0, 255).astype(np.uint8), "RGBA")
        out.save(OUT / dst_name, optimize=True)
        m = a[..., 3] > 20
        print(dst_name, "mean rgb", np.round(a[..., :3][m].mean(0), 1))


if __name__ == "__main__":
    main()
