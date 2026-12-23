#!/usr/bin/env python3
"""Generate original seamless waterfall / foam / mist textures for StormWaterfallVfx.

All outputs are neutral grey-white / blue-grey (no neon pure white) and are
tileable in both axes unless noted.  Run from repo root:

    python tools/gen_waterfall_assets.py
"""
from __future__ import annotations

import os
import numpy as np
from PIL import Image

OUT = os.path.join("assets", "waterfall")
os.makedirs(OUT, exist_ok=True)


def tile_noise(h: int, w: int, gy: int, gx: int, rng: np.random.Generator) -> np.ndarray:
    """Periodic bilinear value noise in [0, 1], tileable on both axes."""
    gy = max(2, int(gy))
    gx = max(2, int(gx))
    grid = rng.random((gy, gx)).astype(np.float32)
    ys = np.linspace(0, gy, h, endpoint=False)
    xs = np.linspace(0, gx, w, endpoint=False)
    y0 = np.floor(ys).astype(int)
    x0 = np.floor(xs).astype(int)
    fy = (ys - y0).astype(np.float32)
    fx = (xs - x0).astype(np.float32)
    fy = fy * fy * (3 - 2 * fy)
    fx = fx * fx * (3 - 2 * fx)
    y1 = (y0 + 1) % gy
    x1 = (x0 + 1) % gx
    y0 %= gy
    x0 %= gx
    a = grid[y0][:, x0]
    b = grid[y0][:, x1]
    c = grid[y1][:, x0]
    d = grid[y1][:, x1]
    top = a + (b - a) * fx[None, :]
    bot = c + (d - c) * fx[None, :]
    return top + (bot - top) * fy[:, None]


def fbm(h: int, w: int, gy: int, gx: int, rng: np.random.Generator, octaves: int = 4, gain: float = 0.5) -> np.ndarray:
    total = np.zeros((h, w), dtype=np.float32)
    norm = 0.0
    amp = 1.0
    for o in range(octaves):
        total += amp * tile_noise(h, w, gy * (2 ** o), gx * (2 ** o), rng)
        norm += amp
        amp *= gain
    return total / norm


def smoothstep(e0: float, e1: float, x: np.ndarray) -> np.ndarray:
    t = np.clip((x - e0) / (e1 - e0 + 1e-6), 0.0, 1.0)
    return t * t * (3 - 2 * t)


def save_rgba(name: str, rgb: np.ndarray, alpha: np.ndarray) -> None:
    rgb = np.clip(rgb, 0, 255).astype(np.uint8)
    a = np.clip(alpha * 255.0, 0, 255).astype(np.uint8)
    img = np.dstack([rgb, a])
    Image.fromarray(img, "RGBA").save(os.path.join(OUT, name), optimize=True)
    print("wrote", os.path.join(OUT, name), img.shape)


def curtain(name: str, w: int, h: int, seed: int, dark_gap: float, speed_bias: float, cool: float) -> None:
    """Broad falling curtain with vertical streaks and darker broken gaps."""
    rng = np.random.default_rng(seed)
    ys = np.arange(h, dtype=np.float32)[:, None] / h
    xs = np.arange(w, dtype=np.float32)[None, :] / w

    # Thin vertical thread columns (warped slightly along Y so threads wobble).
    warp = (fbm(h, w, 4, 8, rng, 3) - 0.5) * 0.035
    warp2 = (fbm(h, w, 3, 10, rng, 2) - 0.5) * 0.02
    long_cols = np.zeros((h, w), dtype=np.float32)
    for k, (freq, amp) in enumerate([(13, 0.40), (29, 0.28), (47, 0.22), (71, 0.16), (103, 0.10)]):
        phase = rng.random() * 6.283
        long_cols += amp * np.sin(6.283 * (freq * (xs + warp) + phase) + speed_bias * 6.283 * ys * (1 + k))
    long_cols = long_cols * 0.5 + 0.5

    # Moving vertical dashes: high-frequency in Y, medium in X.
    dash = fbm(h, w, 26, 40, rng, 3)
    dash2 = fbm(h, w, 7, 64, rng, 2)
    fine = fbm(h, w, 48, 96 + int(32 * cool), rng, 2)

    thickness = np.clip(0.55 * long_cols + 0.30 * dash2 + 0.15 * fine, 0, 1)
    # Gaps: large dark breaks (recessed water) where sheet thins.
    gap_n = fbm(h, w, 5, 14, rng, 3)
    gap_warp = (fbm(h, w, 3, 6, rng, 2) - 0.5) * 0.25
    gap = smoothstep(dark_gap, dark_gap + 0.20, gap_n + gap_warp)
    # Whitewater bursts along threads.
    burst = smoothstep(0.62, 0.86, dash * (0.65 + 0.35 * long_cols))

    # Palette: steel blue-grey body -> pale grey-white crest.
    body_dark = np.array([96, 114, 128], dtype=np.float32)
    body_mid = np.array([158, 174, 184], dtype=np.float32)
    body_lit = np.array([214, 222, 226], dtype=np.float32)
    foam = np.array([230, 235, 237], dtype=np.float32)

    t = np.clip(thickness * (0.55 + 0.45 * gap), 0, 1)[..., None]
    rgb = body_dark + (body_mid - body_dark) * t
    lift = np.clip(burst * (0.6 + 0.4 * gap), 0, 1)[..., None]
    rgb = rgb + (body_lit - rgb) * np.clip(t * 0.75 + lift * 0.55, 0, 1)
    rgb = rgb + (foam - rgb) * (lift * 0.45)
    # Darker recessed gaps keep blue-grey tint, never black.
    shade = (0.38 + 0.62 * gap)[..., None]
    rgb = body_dark * (1 - shade) + rgb * shade
    # Subtle vertical luminance variation so the texture reads as motion.
    vshade = 0.88 + 0.12 * np.sin(6.283 * (3 * ys + 0.25 * np.sin(6.283 * ys)))
    rgb = rgb * vshade[..., None]

    alpha = np.clip((0.46 + 0.54 * thickness) * (0.30 + 0.70 * gap), 0, 1)
    alpha *= 0.86 + 0.14 * burst
    save_rgba(name, rgb, alpha)


def whitewater() -> None:
    """Tileable lacy webby whitewater (core impact sheet)."""
    h = w = 512
    rng = np.random.default_rng(4411)
    n1 = fbm(h, w, 5, 5, rng, 5)
    n2 = fbm(h, w, 11, 11, rng, 4)
    ridge1 = 1.0 - np.abs(2.0 * n1 - 1.0)
    ridge2 = 1.0 - np.abs(2.0 * n2 - 1.0)
    web = np.maximum(ridge1 ** 2.6, ridge2 ** 3.0 * 0.9)
    patch = smoothstep(0.42, 0.72, fbm(h, w, 3, 3, rng, 3))
    core = smoothstep(0.50, 0.78, web)
    holes = fbm(h, w, 9, 9, rng, 3)
    alpha = np.clip(core * (0.35 + 0.65 * patch) * smoothstep(0.18, 0.42, holes), 0, 1) * 0.92
    col_lo = np.array([150, 164, 174], dtype=np.float32)
    col_hi = np.array([226, 232, 234], dtype=np.float32)
    t = np.clip(core * 0.8 + patch * 0.35, 0, 1)[..., None]
    rgb = col_lo + (col_hi - col_lo) * t
    save_rgba("WaterfallWhitewater.png", rgb, alpha)


def foam() -> None:
    """Tileable irregular foam patches with broken lacy edges and dark gaps."""
    h = w = 512
    rng = np.random.default_rng(9077)
    base = fbm(h, w, 4, 4, rng, 4)
    lace = 1.0 - np.abs(2.0 * fbm(h, w, 13, 13, rng, 3) - 1.0)
    bubbles = fbm(h, w, 40, 40, rng, 2)
    blobs = smoothstep(0.48, 0.70, base + 0.12 * (lace - 0.5))
    breakup = smoothstep(0.30, 0.62, 0.55 * lace + 0.45 * bubbles)
    alpha = np.clip(blobs * breakup, 0, 1) * 0.88
    col_lo = np.array([140, 154, 164], dtype=np.float32)
    col_hi = np.array([222, 228, 230], dtype=np.float32)
    t = np.clip(0.35 + 0.65 * breakup, 0, 1)[..., None]
    rgb = col_lo + (col_hi - col_lo) * t
    save_rgba("WaterfallFoam.png", rgb, alpha)


def mist() -> None:
    """Soft mist puff sprite (radial falloff, tile-independent)."""
    size = 256
    rng = np.random.default_rng(611)
    yy, xx = np.mgrid[0:size, 0:size].astype(np.float32)
    nx = (xx / (size - 1)) * 2 - 1
    ny = (yy / (size - 1)) * 2 - 1
    r = np.sqrt(nx * nx + ny * ny)
    n = fbm(size, size, 4, 4, rng, 4)
    rad = np.clip(1.0 - r, 0, 1) ** 1.6
    alpha = np.clip(rad * (0.35 + 0.75 * n) * 1.15, 0, 1)
    alpha *= smoothstep(1.0, 0.72, r)
    col = np.array([186, 198, 206], dtype=np.float32)
    rgb = np.ones((size, size, 3), dtype=np.float32) * col
    save_rgba("WaterfallMist.png", rgb, alpha * 0.72)


def spray() -> None:
    """Fine spray/droplet sprite: soft cool-white blob, transparent edges."""
    size = 64
    yy, xx = np.mgrid[0:size, 0:size].astype(np.float32)
    nx = (xx / (size - 1)) * 2 - 1
    ny = (yy / (size - 1)) * 2 - 1
    r = np.sqrt(nx * nx + ny * ny)
    alpha = np.clip(1.0 - r, 0, 1) ** 2.0
    rgb = np.ones((size, size, 3), dtype=np.float32) * np.array([226, 233, 236], dtype=np.float32)
    save_rgba("WaterfallSpray.png", rgb, alpha)


def main() -> None:
    curtain("WaterfallCurtain_A.png", 256, 1024, seed=101, dark_gap=0.36, speed_bias=0.0, cool=0.0)
    curtain("WaterfallCurtain_B.png", 256, 1024, seed=202, dark_gap=0.48, speed_bias=0.25, cool=1.0)
    curtain("WaterfallCurtain_C.png", 128, 1024, seed=303, dark_gap=0.30, speed_bias=0.55, cool=0.5)
    whitewater()
    foam()
    mist()
    spray()


if __name__ == "__main__":
    main()
