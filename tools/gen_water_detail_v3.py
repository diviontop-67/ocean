#!/usr/bin/env python3
"""Water look overhaul V3: fine ripple-detail overlay + stronger normal/roughness.

Outputs (assets/textures/):
  Storm_WaterDetail.png    1024 RGBA seamless: subtle wind-ripple brush lines
                           (light + dark, alpha .03-.15) + sparse tiny foam
                           flecks (no giant white ribbons/blobs).
  StormWater_NormalV3.png  stronger seamless OpenGL tangent-space normal map
  StormWater_RoughnessV3.png glossier varying roughness map
  WaterV3_preview.png      2x2 tiled overlay + normal + roughness preview sheet
"""
from __future__ import annotations

import math
import sys
from pathlib import Path

import numpy as np
from PIL import Image

sys.path.insert(0, str(Path(__file__).resolve().parent))
from gen_storm_water_pbr import spectral_field  # noqa: E402

ROOT = Path(__file__).resolve().parent.parent
OUT = ROOT / "assets" / "textures"
S = 1024
WIND = math.radians(-14.0)


def stamp(canvas, cx, cy, length, width, angle, color, strength, taper_pow=1.6, bend=0.0):
    """Composite one soft tapered streak onto RGBA float canvas with wrap."""
    dx_c, dy_c = math.cos(angle), math.sin(angle)
    rad = int(length * 0.5 + width * 3 + 3)
    xs = np.arange(int(cx) - rad, int(cx) + rad + 1)
    ys = np.arange(int(cy) - rad, int(cy) + rad + 1)
    gx, gy = np.meshgrid(xs, ys)
    rx = ((gx - cx + S * 0.5) % S) - S * 0.5
    ry = ((gy - cy + S * 0.5) % S) - S * 0.5
    along = rx * dx_c + ry * dy_c
    across = -rx * dy_c + ry * dx_c - bend * np.sin(along / max(length * 0.35, 1.0)) * (width * 1.2)
    lat = np.exp(-(across / max(width, 0.25)) ** 2)
    taper = np.clip(1.0 - np.abs(along) / (length * 0.5 + 1e-6), 0.0, 1.0) ** taper_pow
    a = lat * taper * strength
    if a.max() <= 1e-4:
        return
    ix = (gx % S).astype(np.int64)
    iy = (gy % S).astype(np.int64)
    dst = canvas[iy, ix]
    src_a = a[..., None]
    src_rgb = np.asarray(color, dtype=np.float64)[None, None, :]
    out_a = src_a + dst[..., 3:4] * (1.0 - src_a)
    out_rgb = np.where(
        out_a > 1e-6,
        (src_rgb * src_a + dst[..., :3] * dst[..., 3:4] * (1.0 - src_a)) / np.maximum(out_a, 1e-6),
        dst[..., :3],
    )
    canvas[iy, ix, 0:3] = out_rgb
    canvas[iy, ix, 3:4] = out_a


def build_overlay():
    rng = np.random.default_rng(20261224)
    canvas = np.zeros((S, S, 4), dtype=np.float64)
    # 1) Fine wind-ripple brush detail: many short, soft light/dark streaks.
    for _ in range(1500):
        ang = WIND + rng.normal(0.0, math.radians(7.0))
        length = rng.uniform(7.0, 34.0)
        width = rng.uniform(1.0, 2.6)
        if rng.random() < 0.55:
            col = (rng.uniform(0.58, 0.72), rng.uniform(0.68, 0.80), rng.uniform(0.75, 0.86))
            strength = rng.uniform(0.06, 0.20)
        else:
            col = (0.015, 0.045, 0.070)
            strength = rng.uniform(0.06, 0.18)
        stamp(canvas, rng.uniform(0, S), rng.uniform(0, S), length, width, ang, col, strength, 1.5)
    # 2) Sparse fine foam flecks / tiny wind streaks (small: 0.2-1.1 studs at 70-stud tile).
    for _ in range(250):
        ang = WIND + rng.normal(0.0, math.radians(5.0))
        length = rng.uniform(2.5, 12.0)
        width = rng.uniform(0.8, 1.6)
        col = (0.86, 0.90, 0.92)
        strength = rng.uniform(0.34, 0.72)
        stamp(canvas, rng.uniform(0, S), rng.uniform(0, S), length, width, ang, col, strength, 1.3)
    # 3) Tiny lacy whitecap clusters: 4-8 small torn flecks clustered together.
    for _ in range(36):
        cx, cy = rng.uniform(0, S), rng.uniform(0, S)
        n = rng.integers(4, 9)
        spread = rng.uniform(4.0, 10.0)
        for _ in range(n):
            ang = WIND + rng.normal(0.0, math.radians(12.0))
            ox, oy = rng.normal(0, spread, 2)
            stamp(canvas, (cx + ox) % S, (cy + oy) % S,
                  rng.uniform(3.0, 10.0), rng.uniform(0.7, 1.5), ang,
                  (0.89, 0.925, 0.94), rng.uniform(0.32, 0.68), 1.4)
    # Mip-safe RGB for transparent pixels.
    empty = canvas[..., 3] <= 1e-6
    canvas[empty, 0:3] = np.array([0.72, 0.78, 0.82])
    rgba8 = np.clip(canvas * 255.0 + 0.5, 0, 255).astype(np.uint8)
    img = Image.fromarray(rgba8, "RGBA")
    img.save(OUT / "Storm_WaterDetail.png", optimize=True)
    a = canvas[..., 3]
    print("detail overlay: alpha==0 %.1f%%  >0.5 %.2f%%  mean %.3f  max %.2f" % (
        100 * (a <= 0.008).mean(), 100 * (a > 0.5).mean(), a.mean(), a.max()))
    return img


def build_normal_rough():
    rng = np.random.default_rng(20261225)
    fine = spectral_field(rng, 420, 12.0, 55.0, 26.0, 0.38, 1.0)
    med = spectral_field(rng, 190, 48.0, 180.0, 34.0, 0.45, 1.25)
    h = 0.62 * fine + 0.38 * med
    h = h / max(h.std(), 1e-9)
    h = np.tanh(h * 0.9) / 0.85
    dh_dx = (np.roll(h, -1, axis=1) - np.roll(h, 1, axis=1)) * 0.5
    dh_drow = (np.roll(h, -1, axis=0) - np.roll(h, 1, axis=0)) * 0.5
    strength = 5.4
    nx = -dh_dx * strength
    ny = dh_drow * strength
    nz = np.ones_like(nx)
    inv = 1.0 / np.sqrt(nx * nx + ny * ny + nz * nz)
    nx *= inv; ny *= inv; nz *= inv
    rgb = np.stack([nx * 0.5 + 0.5, ny * 0.5 + 0.5, nz * 0.5 + 0.5], -1)
    n8 = np.clip(rgb * 255.0 + 0.5, 0, 255).astype(np.uint8)
    nimg = Image.fromarray(n8, "RGB")
    nimg.save(OUT / "StormWater_NormalV3.png", optimize=True)

    slick = spectral_field(rng, 160, 90.0, 520.0, 12.0, 0.10, 1.6)
    choppy = spectral_field(rng, 150, 20.0, 140.0, 60.0, 0.7, 1.2)
    rough = 0.165 + 0.038 * slick - 0.030 * choppy + 0.012 * np.tanh(h)
    lanes = np.clip((slick - 0.9) * 0.8, 0.0, 1.0)
    rough -= 0.055 * lanes
    patches = np.clip((med - 0.9) * 0.5, 0.0, 1.0)
    rough += 0.085 * patches
    rough = np.clip(rough, 0.055, 0.42)
    r8 = np.clip(rough * 255.0 + 0.5, 0, 255).astype(np.uint8)
    rrgb = np.stack([r8, r8, r8], -1)
    rimg = Image.fromarray(rrgb, "RGB")
    rimg.save(OUT / "StormWater_RoughnessV3.png", optimize=True)
    print("normal slopes std:", round(float(nx.std()), 3), round(float(ny.std()), 3))
    print("roughness min/mean/max:", round(float(rough.min()), 3), round(float(rough.mean()), 3), round(float(rough.max()), 3))
    return nimg, rimg


def main():
    overlay = build_overlay()
    nimg, rimg = build_normal_rough()
    # preview sheet: 2x2 overlay on dark slate, normal, roughness
    base = Image.new("RGBA", (S * 2, S * 2), (12, 28, 38, 255))
    for oy in (0, S):
        for ox in (0, S):
            base.alpha_composite(overlay, (ox, oy))
    sheet = Image.new("RGB", (1536, 768), (18, 22, 26))
    sheet.paste(base.convert("RGB").resize((768, 768), Image.Resampling.LANCZOS), (0, 0))
    sheet.paste(nimg.resize((384, 384), Image.Resampling.LANCZOS), (768, 0))
    sheet.paste(rimg.resize((384, 384), Image.Resampling.LANCZOS), (1152, 0))
    sheet.save(OUT / "WaterV3_preview.png", optimize=True)
    print("preview saved")


if __name__ == "__main__":
    main()
