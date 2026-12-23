#!/usr/bin/env python3
"""Compose the final near-water RGBA ColorMap overlay:
crisp wind-ripple light/dark brush + sparse glints + refined foam streaks.

Run AFTER FoamOverlayRefine writes assets/textures/Storm_FoamOverlay.png.
Outputs assets/textures/Storm_WaterOverlay.png + _preview.png (1024, seamless).
"""
from __future__ import annotations

import sys
from pathlib import Path

import numpy as np
from PIL import Image

sys.path.insert(0, str(Path(__file__).resolve().parent))
from gen_storm_water_pbr import spectral_field  # noqa: E402

ROOT = Path(__file__).resolve().parent.parent
TEX = ROOT / "assets" / "textures"
N = 1024


def smoothstep(e0: float, e1: float, x: np.ndarray) -> np.ndarray:
    t = np.clip((x - e0) / (e1 - e0), 0.0, 1.0)
    return t * t * (3.0 - 2.0 * t)


def main() -> None:
    rng = np.random.default_rng(991177)
    foam_path = TEX / "Storm_FoamOverlay.png"
    foam = np.asarray(Image.open(foam_path).convert("RGBA")).astype(np.float64) / 255.0
    f_rgb, f_a = foam[..., :3], foam[..., 3]

    # Crisp wind-aligned ripple ridges (medium/fine scales, periodic).
    wind = spectral_field(rng, 420, 11.0, 120.0, 13.0, 0.16, 1.22)
    cross = spectral_field(rng, 260, 13.0, 80.0, 42.0, 0.55, 1.15)
    h = 0.70 * wind + 0.30 * cross
    h = h / max(h.std(), 1e-9)

    # Slopes for glint edges.
    gx = (np.roll(h, -1, axis=1) - np.roll(h, 1, axis=1)) * 0.5
    gy = (np.roll(h, -1, axis=0) - np.roll(h, 1, axis=0)) * 0.5
    slope = np.sqrt(gx * gx + gy * gy)
    slope = slope / max(slope.mean() + 1e-9, 1e-9)

    light_body = smoothstep(0.25, 1.45, h) * 0.34
    dark_body = smoothstep(0.20, 1.35, -h) * 0.30
    # Bright little crease glints on the lit shoulders of ripples.
    glint = smoothstep(0.95, 2.30, slope * np.clip(h + 0.45, 0.0, 1.6)) * 0.42
    light_a = np.clip(light_body + glint, 0.0, 0.58)
    dark_a = dark_body

    # Compose detail over foam (foam is the brightest, most opaque layer).
    d_a = light_a + dark_a * (1.0 - light_a)
    light_rgb = np.array([0.60, 0.72, 0.78])  # silver-blue ripple faces
    glint_rgb = np.array([0.88, 0.94, 0.97])  # tiny cold glints
    dark_rgb = np.array([0.022, 0.055, 0.080])
    wl = np.where(d_a > 1e-6, np.clip(light_body + glint, 0, 0.58) / np.maximum(d_a, 1e-6), 0.0)
    wg = np.where(d_a > 1e-6, glint / np.maximum(light_a + 1e-9, 1e-6), 0.0)
    light_mix = light_rgb[None, None, :] * (1.0 - 0.65 * wg[..., None]) + glint_rgb[None, None, :] * (0.65 * wg[..., None])
    w_light = np.clip(wl, 0.0, 1.0)[..., None]
    d_rgb = light_mix * w_light + dark_rgb[None, None, :] * (1.0 - w_light)

    out_a = f_a + d_a * (1.0 - f_a)
    wf = np.where(out_a > 1e-6, f_a / np.maximum(out_a, 1e-6), 0.0)[..., None]
    out_rgb = f_rgb * wf + d_rgb * (1.0 - wf)
    out_rgb[out_a <= 1e-6] = np.array([0.91, 0.925, 0.933])

    rgba = np.concatenate([out_rgb, out_a[..., None]], axis=-1)
    rgba8 = np.clip(rgba * 255.0 + 0.5, 0, 255).astype(np.uint8)
    img = Image.fromarray(rgba8, "RGBA")
    img.save(TEX / "Storm_WaterOverlay.png", optimize=True)

    # preview 2x2 on dark slate base
    base = Image.new("RGBA", (N * 2, N * 2), (14, 30, 40, 255))
    for oy in (0, N):
        for ox in (0, N):
            base.alpha_composite(img, (ox, oy))
    base.convert("RGB").resize((1024, 1024), Image.Resampling.LANCZOS).save(
        TEX / "Storm_WaterOverlay_preview.png", optimize=True
    )
    a = rgba8[..., 3].astype(np.float64) / 255.0
    print("overlay alpha==0 %.1f%%  >0.85 %.1f%%  mean %.3f" % (100 * (a == 0).mean(), 100 * (a > 0.85).mean(), a.mean()))


if __name__ == "__main__":
    main()
