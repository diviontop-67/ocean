#!/usr/bin/env python3
"""Storm water V4: restrained PBR maps + subtle brush detail + lacy foam texture.

Outputs (assets/textures/):
  StormWater_NormalV4.png     1024 seamless OpenGL normal map (gentler ripples)
  StormWater_RoughnessV4.png  1024 seamless roughness map (rough storm water, no hot mirror)
  Storm_WaterDetailV4.png     1024 RGBA seamless overlay: subtle ripple brush lines only
                              (no white foam flecks; foam must come from breaking crests)
  Storm_FoamLaceV4.png        512 RGBA seamless lacy whitewater texture for pooled
                              crest/impact foam quads
  WaterV4_preview.png         preview sheet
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


def build_detail_v4():
    rng = np.random.default_rng(20261231)
    canvas = np.zeros((S, S, 4), dtype=np.float64)
    # Subtle wind-ripple brush lines only (no foam flecks).
    for _ in range(1350):
        ang = WIND + rng.normal(0.0, math.radians(8.0))
        length = rng.uniform(9.0, 42.0)
        width = rng.uniform(1.2, 3.4)
        if rng.random() < 0.52:
            col = (rng.uniform(0.50, 0.66), rng.uniform(0.60, 0.75), rng.uniform(0.68, 0.82))
            strength = rng.uniform(0.045, 0.155)
        else:
            col = (0.012, 0.035, 0.055)
            strength = rng.uniform(0.05, 0.16)
        stamp(canvas, rng.uniform(0, S), rng.uniform(0, S), length, width, ang, col, strength, 1.6)
    empty = canvas[..., 3] <= 1e-6
    canvas[empty, 0:3] = np.array([0.58, 0.66, 0.72])
    rgba8 = np.clip(canvas * 255.0 + 0.5, 0, 255).astype(np.uint8)
    img = Image.fromarray(rgba8, "RGBA")
    img.save(OUT / "Storm_WaterDetailV4.png", optimize=True)
    a = canvas[..., 3]
    print("detail V4: alpha==0 %.1f%% >0.5 %.2f%% mean %.3f max %.2f" % (
        100 * (a <= 0.008).mean(), 100 * (a > 0.5).mean(), a.mean(), a.max()))
    return img


def build_pbr_v4():
    rng = np.random.default_rng(20261232)
    fine = spectral_field(rng, 460, 10.0, 48.0, 26.0, 0.36, 1.05)
    med = spectral_field(rng, 190, 45.0, 180.0, 34.0, 0.46, 1.25)
    h = 0.64 * fine + 0.36 * med
    h = h / max(h.std(), 1e-9)
    h = np.tanh(h * 0.85) / 0.85
    dh_dx = (np.roll(h, -1, axis=1) - np.roll(h, 1, axis=1)) * 0.5
    dh_drow = (np.roll(h, -1, axis=0) - np.roll(h, 1, axis=0)) * 0.5
    # Restrained normal strength: target slope std ~0.16/0.15 (vs 0.37/0.33 V3).
    strength = 2.15
    nx = -dh_dx * strength
    ny = dh_drow * strength
    nz = np.ones_like(nx)
    inv = 1.0 / np.sqrt(nx * nx + ny * ny + nz * nz)
    nx *= inv
    ny *= inv
    nz *= inv
    rgb = np.stack([nx * 0.5 + 0.5, ny * 0.5 + 0.5, nz * 0.5 + 0.5], -1)
    n8 = np.clip(rgb * 255.0 + 0.5, 0, 255).astype(np.uint8)
    nimg = Image.fromarray(n8, "RGB")
    nimg.save(OUT / "StormWater_NormalV4.png", optimize=True)

    # Rougher dielectric storm water: broader soft highlights instead of sharp sparks.
    slick = spectral_field(rng, 150, 90.0, 520.0, 12.0, 0.10, 1.6)
    choppy = spectral_field(rng, 150, 20.0, 140.0, 60.0, 0.7, 1.2)
    rough = 0.30 + 0.032 * slick - 0.028 * choppy + 0.012 * np.tanh(h)
    lanes = np.clip((slick - 0.95) * 0.7, 0.0, 1.0)
    rough -= 0.045 * lanes
    patches = np.clip((med - 0.9) * 0.5, 0.0, 1.0)
    rough += 0.075 * patches
    rough = np.clip(rough, 0.205, 0.47)
    r8 = np.clip(rough * 255.0 + 0.5, 0, 255).astype(np.uint8)
    rrgb = np.stack([r8, r8, r8], -1)
    rimg = Image.fromarray(rrgb, "RGB")
    rimg.save(OUT / "StormWater_RoughnessV4.png", optimize=True)
    print("normal V4 slopes std:", round(float(nx.std()), 3), round(float(ny.std()), 3))
    print("roughness V4 min/mean/max:", round(float(rough.min()), 3),
          round(float(rough.mean()), 3), round(float(rough.max()), 3))
    return nimg, rimg


def build_foam_lace_v4():
    """Seamless lacy foam texture: torn filaments, bubbles, transparent holes."""
    N = 512
    rng = np.random.default_rng(20261233)
    # Use periodic FFT fields scaled to 512 by generating at 512 modes via spectral_field N override.
    import gen_storm_water_pbr as pbr
    old_n = pbr.N
    pbr.N = N
    try:
        f_broad = pbr.spectral_field(rng, 110, 22.0, 140.0, 80.0, 0.85, 1.25)
        f_mid = pbr.spectral_field(rng, 180, 9.0, 42.0, 80.0, 0.90, 1.0)
        f_fine = pbr.spectral_field(rng, 220, 4.0, 16.0, 80.0, 0.95, 0.85)
    finally:
        pbr.N = old_n
    # Filament ridges are where a field crosses zero; combine with porous coverage.
    ridge_broad = np.exp(-(f_broad / 0.42) ** 2)
    ridge_mid = np.exp(-(f_mid / 0.52) ** 2)
    ridge_fine = np.exp(-(f_fine / 0.62) ** 2)
    coverage = 0.55 + 0.28 * np.tanh(f_broad * 0.8) + 0.16 * np.tanh(f_mid * 0.8)
    mask = np.clip(coverage, 0, 1) * (0.42 + 0.58 * ridge_mid) + 0.34 * ridge_broad * ridge_fine
    # Carve holes (dark water visible through gaps).
    holes = np.clip((f_fine * 0.75 + f_mid * 0.35 - 0.15), 0, 1)
    mask = np.clip(mask - 0.44 * holes, 0, 1)
    mask = np.clip((mask - 0.16) / 0.62, 0, 1)
    mask = mask * mask * (3.0 - 2.0 * mask)
    alpha = np.clip(mask * 0.94, 0, 1)
    # Slight cool grey-white variation, no emissive look.
    tint = 0.86 + 0.10 * np.tanh(f_mid * 0.6) + 0.04 * ridge_fine
    tint = np.clip(tint, 0.72, 0.99)
    rgb = np.stack([tint * 0.92, tint * 0.95, tint * 0.97], axis=-1)
    rgba = np.concatenate([rgb, alpha[..., None]], axis=-1)
    rgba8 = np.clip(rgba * 255.0 + 0.5, 0, 255).astype(np.uint8)
    img = Image.fromarray(rgba8, "RGBA")
    img.save(OUT / "Storm_FoamLaceV4.png", optimize=True)
    print("foam lace V4: alpha==0 %.1f%% >0.5 %.1f%% mean %.3f" % (
        100 * (alpha <= 0.02).mean(), 100 * (alpha > 0.5).mean(), alpha.mean()))
    return img


def main():
    OUT.mkdir(parents=True, exist_ok=True)
    detail = build_detail_v4()
    nimg, rimg = build_pbr_v4()
    foam = build_foam_lace_v4()
    sheet = Image.new("RGB", (1024, 512), (14, 20, 26))
    base = Image.new("RGBA", (512, 512), (16, 34, 46, 255))
    for oy in (0, 512, -512, 0):
        for ox in (0, 512, -512, 0):
            base.alpha_composite(detail.resize((512, 512), Image.Resampling.LANCZOS), (ox, oy)) if False else None
    small_detail = detail.resize((512, 512), Image.Resampling.LANCZOS)
    base.alpha_composite(small_detail, (0, 0))
    sheet.paste(base.convert("RGB").resize((256, 256), Image.Resampling.LANCZOS), (0, 0))
    sheet.paste(nimg.resize((256, 256), Image.Resampling.LANCZOS), (256, 0))
    sheet.paste(rimg.resize((256, 256), Image.Resampling.LANCZOS), (512, 0))
    # foam lace over dark slate
    foam_bg = Image.new("RGBA", (256, 256), (16, 34, 46, 255))
    foam_bg.alpha_composite(foam.resize((256, 256), Image.Resampling.LANCZOS), (0, 0))
    sheet.paste(foam_bg.convert("RGB"), (768, 0))
    sheet.save(OUT / "WaterV4_preview.png", optimize=True)
    # 2x2 tile seam checks for detail and foam
    chk = Image.new("RGBA", (512, 512), (16, 34, 46, 255))
    fd = foam.resize((256, 256), Image.Resampling.LANCZOS)
    for oy in (0, 256):
        for ox in (0, 256):
            chk.alpha_composite(fd, (ox, oy))
    chk.convert("RGB").save(OUT / "WaterV4_foam_tile_check.png", optimize=True)
    print("saved previews")


if __name__ == "__main__":
    main()
