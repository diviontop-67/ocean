#!/usr/bin/env python3
"""Storm water V5b: tames bright sun sparkle further on tilted wave faces:
lower normal-map slope strength and higher dielectric roughness, keeping fine
storm-water ripple detail."""
from __future__ import annotations

import sys
from pathlib import Path

import numpy as np
from PIL import Image

sys.path.insert(0, str(Path(__file__).resolve().parent))
from gen_storm_water_pbr import spectral_field  # noqa: E402

ROOT = Path(__file__).resolve().parent.parent
OUT = ROOT / "assets" / "textures"


def main() -> None:
    rng = np.random.default_rng(20261234)
    fine = spectral_field(rng, 460, 10.0, 48.0, 26.0, 0.38, 1.05)
    med = spectral_field(rng, 190, 45.0, 180.0, 34.0, 0.48, 1.25)
    h = 0.60 * fine + 0.40 * med
    h = h / max(h.std(), 1e-9)
    h = np.tanh(h * 0.8) / 0.8
    dh_dx = (np.roll(h, -1, axis=1) - np.roll(h, 1, axis=1)) * 0.5
    dh_drow = (np.roll(h, -1, axis=0) - np.roll(h, 1, axis=0)) * 0.5
    strength = 0.86
    nx = -dh_dx * strength
    ny = dh_drow * strength
    nz = np.ones_like(nx)
    inv = 1.0 / np.sqrt(nx * nx + ny * ny + nz * nz)
    nx *= inv
    ny *= inv
    nz *= inv
    rgb = np.stack([nx * 0.5 + 0.5, ny * 0.5 + 0.5, nz * 0.5 + 0.5], -1)
    n8 = np.clip(rgb * 255.0 + 0.5, 0, 255).astype(np.uint8)
    Image.fromarray(n8, "RGB").save(OUT / "StormWater_NormalV5b.png", optimize=True)

    slick = spectral_field(rng, 150, 90.0, 520.0, 12.0, 0.10, 1.6)
    choppy = spectral_field(rng, 150, 20.0, 140.0, 60.0, 0.7, 1.2)
    rough = 0.50 + 0.035 * slick - 0.030 * choppy + 0.012 * np.tanh(h)
    lanes = np.clip((slick - 1.0) * 0.6, 0.0, 1.0)
    rough -= 0.035 * lanes
    patches = np.clip((med - 0.95) * 0.5, 0.0, 1.0)
    rough += 0.055 * patches
    rough = np.clip(rough, 0.38, 0.64)
    r8 = np.clip(rough * 255.0 + 0.5, 0, 255).astype(np.uint8)
    rrgb = np.stack([r8, r8, r8], -1)
    Image.fromarray(rrgb, "RGB").save(OUT / "StormWater_RoughnessV5b.png", optimize=True)
    print("normal V5b slopes std:", round(float(nx.std()), 3), round(float(ny.std()), 3))
    print("roughness V5b min/mean/max:", round(float(rough.min()), 3),
          round(float(rough.mean()), 3), round(float(rough.max()), 3))


if __name__ == "__main__":
    main()
