#!/usr/bin/env python3
"""Generate neutral grey-white unidirectional rain sprites.

Outputs (assets/storm/):
  rain_streak.png 64x128 RGBA  soft vertical streak sprite (squashed by emitter)
  rain_sheet.png  256x256 RGBA  parallel streaks baked at +16.5 deg clockwise from
                               vertical (matches StormWeather SHEET_TEXTURE_TILT_DEG)
  rain_splash.png 128x128 RGBA neutral soft ring
"""
from __future__ import annotations

import math
from pathlib import Path

import numpy as np
from PIL import Image

ROOT = Path(__file__).resolve().parent.parent
OUT = ROOT / "assets" / "storm"
NEUTRAL = np.array([228.0, 233.0, 238.0])  # neutral cool grey-white, no blue cast


def make_streak() -> None:
    w, h = 64, 128
    y, x = np.mgrid[0:h, 0:w].astype(np.float64)
    cx = (w - 1) / 2
    cy = (h - 1) / 2
    dx = (x - cx) / (w * 0.5)
    dy = (y - cy) / (h * 0.5)
    # narrow soft column, tapered at both ends, slightly brighter core
    horiz = np.exp(-(dx / 0.26) ** 2)
    vert = np.clip(1.0 - np.abs(dy) ** 1.7, 0.0, 1.0) ** 0.85
    vert *= 0.55 + 0.45 * np.exp(-(dy / 0.75) ** 2)
    a = np.clip(horiz * vert, 0.0, 1.0)
    a[a < 0.015] = 0.0
    rgb = np.ones((h, w, 3)) * NEUTRAL[None, None, :]
    core = np.exp(-(dx / 0.13) ** 2) * vert
    rgb = rgb * (1.0 - core[..., None] * 0.35) + 255.0 * (core[..., None] * 0.35)
    rgba = np.concatenate([rgb / 255.0, a[..., None]], axis=-1)
    Image.fromarray(np.clip(rgba * 255.0 + 0.5, 0, 255).astype(np.uint8), "RGBA").save(
        OUT / "rain_streak.png", optimize=True
    )
    print("rain_streak saved")


def make_sheet() -> None:
    S = 256
    theta = math.radians(16.5)  # clockwise from vertical: top leans right
    dxu, dyu = math.sin(theta), -math.cos(theta)  # unit along streak (x right, y down)
    nx, ny = math.cos(theta), math.sin(theta)  # perpendicular
    yy, xx = np.mgrid[0:S, 0:S].astype(np.float64)
    alpha = np.zeros((S, S), dtype=np.float64)
    rng = np.random.default_rng(20261222)
    # 20 parallel streaks, wrapped periodically across all tile edges.
    for _ in range(20):
        cx = rng.uniform(0, S)
        cy = rng.uniform(0, S)
        length = rng.uniform(46, 150)
        halfw = rng.uniform(0.55, 1.05)
        strength = rng.uniform(0.42, 0.95)
        # perpendicular coordinate relative to streak center
        px = (xx - cx) * nx + (yy - cy) * ny
        py = (xx - cx) * dxu + (yy - cy) * dyu
        # soft lateral profile, tapered ends
        lat = np.exp(-(px / halfw) ** 2)
        along = np.clip(1.0 - (np.abs(py) / (length * 0.5 + 1e-6)) ** 2.2, 0.0, 1.0)
        a = lat * along * strength
        # wrap copies at +/-S in x and y
        for ox in (-S, 0, S):
            for oy in (-S, 0, S):
                cxw, cyw = cx + ox, cy + oy
                if cxw < -length or cxw > S + length or cyw < -length or cyw > S + length:
                    continue
                pxw = (xx - cxw) * nx + (yy - cyw) * ny
                pyw = (xx - cxw) * dxu + (yy - cyw) * dyu
                latw = np.exp(-(pxw / halfw) ** 2)
                alongw = np.clip(1.0 - (np.abs(pyw) / (length * 0.5 + 1e-6)) ** 2.2, 0.0, 1.0)
                alpha = np.maximum(alpha, latw * alongw * strength)
    a = np.clip(alpha * 0.72, 0.0, 0.78)
    a[a < 0.012] = 0.0
    rgb = np.ones((S, S, 3)) * NEUTRAL[None, None, :]
    rgba = np.concatenate([rgb / 255.0, a[..., None]], axis=-1)
    Image.fromarray(np.clip(rgba * 255.0 + 0.5, 0, 255).astype(np.uint8), "RGBA").save(
        OUT / "rain_sheet.png", optimize=True
    )
    # confirm PCA tilt
    ys, xs = np.nonzero(a > 0.1)
    X = np.stack([xs - xs.mean(), ys - ys.mean()], 1)
    w, v = np.linalg.eigh(X.T @ X)
    d = v[:, np.argmax(w)]
    ang = math.degrees(math.atan2(d[0], -d[1]))
    print("rain_sheet saved; principal tilt deg = %.2f" % ang)


def make_splash() -> None:
    S = 128
    y, x = np.mgrid[0:S, 0:S].astype(np.float64)
    r = np.sqrt((x - 63.5) ** 2 + (y - 63.5) ** 2) / 63.5
    ring = np.exp(-((r - 0.72) / 0.075) ** 2) * (1.0 - np.clip((r - 0.86) / 0.14, 0, 1))
    inner = np.exp(-((r - 0.45) / 0.16) ** 2) * 0.25
    a = np.clip(ring * 0.85 + inner, 0, 1)
    a[r > 0.97] = 0.0
    rgb = np.ones((S, S, 3)) * NEUTRAL[None, None, :]
    rgba = np.concatenate([rgb / 255.0, a[..., None]], axis=-1)
    Image.fromarray(np.clip(rgba * 255.0 + 0.5, 0, 255).astype(np.uint8), "RGBA").save(
        OUT / "rain_splash.png", optimize=True
    )
    print("rain_splash saved")


if __name__ == "__main__":
    OUT.mkdir(parents=True, exist_ok=True)
    make_streak()
    make_sheet()
    make_splash()
