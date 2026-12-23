#!/usr/bin/env python3
"""Build the near-water RGBA overlay for Roblox SurfaceAppearance.ColorMap.

Combines:
  * crisp wind-aligned foam streaks / whitecap patches (from Storm_FoamOverlay)
  * subtle two-tone painted wind-ripple streaks (light + dark, low alpha) that
    add fine water texture on top of the per-vertex base ramp without hiding it.

Output: assets/textures/Storm_WaterOverlay.png (1024, seamless RGBA)
Preview: assets/textures/Storm_WaterOverlay_preview.png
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
TEX = ROOT / "assets" / "textures"
N = 1024


def smoothstep(e0: float, e1: float, x: np.ndarray) -> np.ndarray:
    t = np.clip((x - e0) / (e1 - e0), 0.0, 1.0)
    return t * t * (3.0 - 2.0 * t)


def main() -> None:
    rng = np.random.default_rng(773311)
    foam = np.asarray(Image.open(TEX / "Storm_FoamOverlay.png").convert("RGBA")).astype(np.float64) / 255.0
    f_rgb = foam[..., :3]
    f_a = foam[..., 3]

    # Long wind-streaks: wavevectors mostly perpendicular to wind -> ridges along wind.
    streak_hi = spectral_field(rng, 300, 14.0, 180.0, 9.0, 0.05, 1.15)
    streak_lo = spectral_field(rng, 220, 18.0, 140.0, 11.0, 0.06, 1.20)
    fine = spectral_field(rng, 260, 8.0, 36.0, 26.0, 0.38, 1.0)

    light_src = 0.68 * streak_hi + 0.32 * fine
    light_mask = smoothstep(0.35, 1.65, light_src)
    dark_mask = smoothstep(0.30, 1.55, -0.70 * streak_lo + 0.30 * fine)

    light_a = light_mask * 0.16
    dark_a = dark_mask * 0.13

    # Compose detail layer (light streaks over dark troughs over transparent).
    out_a_detail = light_a + dark_a * (1.0 - light_a)
    light_rgb = np.array([0.56, 0.68, 0.73])  # cold silver-slate streaks
    dark_rgb = np.array([0.025, 0.062, 0.090])  # near-black navy trough brush
    w_light = np.where(out_a_detail > 1e-6, light_a / np.maximum(out_a_detail, 1e-6), 0.0)[..., None]
    w_dark = 1.0 - w_light
    d_rgb = light_rgb[None, None, :] * w_light + dark_rgb[None, None, :] * w_dark

    # Foam dominates where present; low-alpha detail fills open water.
    out_a = f_a + out_a_detail * (1.0 - f_a)
    wf = np.where(out_a > 1e-6, f_a / np.maximum(out_a, 1e-6), 0.0)[..., None]
    out_rgb = f_rgb * wf + d_rgb * (1.0 - wf)
    # Bleed foam RGB into fully transparent pixels (mip-safe), keep detail otherwise.
    transparent = out_a <= 1e-6
    out_rgb[transparent] = np.array([0.91, 0.925, 0.933])

    rgba = np.concatenate([out_rgb, out_a[..., None]], axis=-1)
    rgba8 = np.clip(rgba * 255.0 + 0.5, 0, 255).astype(np.uint8)
    img = Image.fromarray(rgba8, mode="RGBA")
    img.save(TEX / "Storm_WaterOverlay.png", optimize=True)

    # 2x2 tiled preview over dark slate water base #0E1E28.
    base = Image.new("RGBA", (N * 2, N * 2), (14, 30, 40, 255))
    for oy in (0, N):
        for ox in (0, N):
            base.alpha_composite(img, (ox, oy))
    base.convert("RGB").resize((1024, 1024), Image.Resampling.LANCZOS).save(
        TEX / "Storm_WaterOverlay_preview.png", optimize=True
    )

    a = rgba8[..., 3].astype(np.float64) / 255.0
    print("alpha==0: %.1f%%" % (100.0 * (a == 0).mean()))
    print("alpha>0.85: %.1f%%" % (100.0 * (a > 0.85).mean()))
    print("alpha mean: %.3f" % a.mean())
    print("saved", TEX / "Storm_WaterOverlay.png")


if __name__ == "__main__":
    main()
