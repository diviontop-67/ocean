#!/usr/bin/env python3
"""Generate the additional layered storm-sky card textures (assets/sky).

These complement the existing painted cloud cards (assets/storm_brighter:
cloud_strip / cloud_puff / cloud_wisp / cloud_ceiling) rather than replacing
them. Every texture is a soft, matte, cold blue-grey RGBA billboard card whose
RGB values sit in the same range as the existing cards (~95-160 mean, slightly
cool) so StormWeather's cardTint / lightning Brightness lift behaves the same
on old and new layers. Shapes are built from noise-warped metaball lobes
(cauliflower cumulus masses) so silhouettes stay lumpy and scalloped, matching
the existing billow cards instead of reading as flat noise.

Outputs (assets/sky):
  sky_canopy_ceiling.png    1024x1024  dark overhead canopy underside (top-down)
  sky_stormwall_tower.png    768x1024  tall cumulonimbus tower, anvil cap, dark base
  sky_stormwall_anvil.png   1024x384   wide anvil / incus top segment
  sky_shelf_wedge.png       1536x512   broad low shelf / gust-front wedge
  sky_mammatus.png          1024x512   restrained hanging mammatus patch
  sky_scud_ragged.png       1024x256   ragged fractus shreds (fast scud layer)
  sky_rain_curtain_wide.png  512x1024  distant rain/squall shaft (white, tinted in code)

Run:  python tools/gen_storm_sky_textures.py
"""
from __future__ import annotations

import sys
from pathlib import Path

import numpy as np
from PIL import Image

ROOT = Path(__file__).resolve().parent.parent
OUT = ROOT / "assets" / "sky"


# ---------------------------------------------------------------------------
# Helpers
# ---------------------------------------------------------------------------
def smoothstep(e0: float, e1: float, x: np.ndarray) -> np.ndarray:
    t = np.clip((x - e0) / (e1 - e0 + 1e-9), 0.0, 1.0)
    return t * t * (3.0 - 2.0 * t)


def value_noise(w: int, h: int, cells_x: int, cells_y: int, rng: np.random.Generator) -> np.ndarray:
    """Smooth bicubic value noise in [0, 1] with separate x/y cell counts."""
    grid = rng.random((max(2, cells_y), max(2, cells_x))).astype(np.float32)
    img = Image.fromarray(grid, mode="F").resize((w, h), Image.BICUBIC)
    arr = np.asarray(img, dtype=np.float64)
    lo, hi = float(arr.min()), float(arr.max())
    if hi - lo < 1e-6:
        return np.zeros((h, w))
    return np.clip((arr - lo) / (hi - lo), 0.0, 1.0)


def fbm(
    w: int,
    h: int,
    seed: int,
    base_x: int,
    base_y: int,
    octaves: int = 4,
    persistence: float = 0.55,
    lacunarity: float = 2.0,
) -> np.ndarray:
    rng = np.random.default_rng(seed)
    total = np.zeros((h, w))
    amp = 1.0
    norm = 0.0
    cx, cy = float(base_x), float(base_y)
    for _ in range(octaves):
        total += amp * value_noise(w, h, int(round(cx)), int(round(cy)), rng)
        norm += amp
        amp *= persistence
        cx *= lacunarity
        cy *= lacunarity
    return total / norm


def billow(w: int, h: int, seed: int, base_x: int, base_y: int, octaves: int = 4) -> np.ndarray:
    """Cauliflower-style billow field 0..1 (rounded bumps, soft creases)."""
    n = fbm(w, h, seed, base_x, base_y, octaves=octaves, persistence=0.52)
    n2 = fbm(w, h, seed + 977, base_x * 2, base_y * 2, octaves=max(2, octaves - 1), persistence=0.5)
    lobes = 1.0 - np.abs(2.0 * n - 1.0)
    return np.clip(0.66 * lobes + 0.34 * n2, 0.0, 1.0)


def grid_xy(w: int, h: int) -> tuple[np.ndarray, np.ndarray]:
    """Normalised coordinates: x 0..1 across width, y 0..1 down height."""
    y = np.linspace(0.0, 1.0, h)[:, None] + np.zeros((1, w))
    x = np.linspace(0.0, 1.0, w)[None, :] + np.zeros((h, 1))
    return x, y


def warp(x: np.ndarray, y: np.ndarray, seed: int, amp: float, cells_x: int = 4, cells_y: int = 4) -> tuple[np.ndarray, np.ndarray]:
    """Noise-domain warp for organic, non-elliptical silhouettes."""
    h, w = x.shape
    dx = (fbm(w, h, seed, cells_x, cells_y, octaves=3, persistence=0.5) - 0.5) * 2.0 * amp
    dy = (fbm(w, h, seed + 7919, cells_x, cells_y, octaves=3, persistence=0.5) - 0.5) * 2.0 * amp
    return x + dx * (h / w), y + dy


def metaballs(x: np.ndarray, y: np.ndarray, balls: list[tuple[float, float, float, float, float]], smooth: float = 0.35) -> np.ndarray:
    """Noise-warped metaball union. Balls are (cx, cy, rx, ry, weight) where
    rx is in image-HEIGHT units (so shapes stay round in pixel space)."""
    h, w = x.shape
    aspect = w / h
    x32 = x.astype(np.float32)
    y32 = y.astype(np.float32)
    field = np.zeros_like(x32)
    for cx, cy, rx, ry, wt in balls:
        dx = (x32 - np.float32(cx)) * np.float32(aspect / rx)
        dy = (y32 - np.float32(cy)) * np.float32(1.0 / ry)
        g = np.float32(wt) * np.maximum(np.float32(0.0), np.float32(1.0) - (dx * dx + dy * dy))
        hi = np.maximum(field, g)
        lo = np.minimum(field, g)
        field = hi + np.float32(smooth) * lo
    return field.astype(np.float64)


def emboss(height: np.ndarray, light: tuple[float, float], slope_scale: float = 90.0) -> np.ndarray:
    """Directional relief lighting from a height field (light = (lx, ly))."""
    gy, gx = np.gradient(height)
    nx = -gx * slope_scale
    ny = -gy * slope_scale
    nz = np.ones_like(height)
    inv = 1.0 / np.sqrt(nx * nx + ny * ny + nz * nz)
    lx, ly, lz = light[0], light[1], 0.80
    ln = (lx * lx + ly * ly + lz * lz) ** 0.5
    shade = (nx * lx + ny * ly + nz * lz) * inv / ln
    return np.clip(shade * 1.12, 0.0, 1.35)


def gradient_map(lum: np.ndarray, stops: list[tuple[float, tuple[int, int, int]]]) -> np.ndarray:
    lum = np.clip(lum, 0.0, 1.0)
    out = np.zeros(lum.shape + (3,), dtype=np.float64)
    ts = [s[0] for s in stops]
    cs = [np.array(s[1], dtype=np.float64) / 255.0 for s in stops]
    for ch in range(3):
        out[..., ch] = np.interp(lum, ts, [c[ch] for c in cs])
    return out


def border_fade(w: int, h: int, margin_x: float, margin_y: float, seed: int = 0, ragged: float = 0.0) -> np.ndarray:
    y = np.linspace(0.0, 1.0, h)[:, None]
    x = np.linspace(0.0, 1.0, w)[None, :]
    jitter = (fbm(w, h, seed, 6, 6, octaves=3) - 0.5) * ragged if ragged > 0 else 0.0
    fx = smoothstep(0.0, margin_x, x + jitter) * smoothstep(1.0, 1.0 - margin_x, x + jitter)
    fy = smoothstep(0.0, margin_y, y + jitter) * smoothstep(1.0, 1.0 - margin_y, y + jitter)
    return np.clip(fx * fy, 0.0, 1.0)


# Cloud palette matching the existing storm_brighter cards (cold blue-grey).
CLOUD_STOPS = [
    (0.00, (36, 45, 60)),
    (0.20, (58, 69, 86)),
    (0.42, (92, 105, 124)),
    (0.64, (131, 144, 162)),
    (0.84, (168, 180, 196)),
    (1.00, (204, 213, 225)),
]


def cool_tint(rgb: np.ndarray) -> np.ndarray:
    out = rgb.copy()
    out[..., 0] *= 0.975
    out[..., 2] *= 1.045
    return np.clip(out, 0.0, 1.0)


def save_rgba(name: str, rgb: np.ndarray, alpha: np.ndarray) -> None:
    alpha = np.clip(alpha, 0.0, 1.0)
    rgba = np.concatenate([np.clip(rgb, 0.0, 1.0), alpha[..., None]], axis=-1)
    img = Image.fromarray(np.clip(rgba * 255.0 + 0.5, 0, 255).astype(np.uint8), "RGBA")
    img.save(OUT / name)
    opaque = alpha > 0.5
    mean = (rgb[opaque].mean(axis=0) * 255.0).round().astype(int) if opaque.any() else [0, 0, 0]
    print(f"{name:28s} {img.size[0]}x{img.size[1]} meanRGB={tuple(int(v) for v in mean)} a_mean={alpha.mean():.3f} opaque={opaque.mean():.2f}")


# ---------------------------------------------------------------------------
# 1) Overhead canopy underside (top-down sheet, mostly opaque with sky gaps)
# ---------------------------------------------------------------------------
def make_canopy_ceiling() -> None:
    w = h = 1024
    rng = np.random.default_rng(101)
    x, y = grid_xy(w, h)
    wx, wy = warp(x, y, 110, 0.06, cells_x=4, cells_y=4)
    balls: list[tuple[float, float, float, float, float]] = []
    # Large overlapping billow masses covering the sheet, irregular sizes.
    for gy in range(-1, 6):
        for gx in range(-1, 6):
            cx = (gx + 0.5) / 5.0 + rng.uniform(-0.07, 0.07)
            cy = (gy + 0.5) / 5.0 + rng.uniform(-0.07, 0.07)
            r = rng.uniform(0.11, 0.21)
            balls.append((cx, cy, r * rng.uniform(0.9, 1.25), r, rng.uniform(0.75, 1.05)))
    field = metaballs(wx, wy, balls, smooth=0.40)
    bil = billow(w, h, 111, 5, 5, octaves=4)
    bil2 = billow(w, h, 112, 10, 10, octaves=4)
    n_fine = fbm(w, h, 113, 20, 20, octaves=3, persistence=0.5)
    # Rounded heavy deck with occasional lighter sky gaps punched through.
    gap_seed = fbm(w, h, 114, 3, 3, octaves=4, persistence=0.5)
    gap = smoothstep(0.74, 0.88, gap_seed + 0.16 * (bil2 - 0.5))
    mass = np.maximum(np.clip(field * 1.15, 0.0, 1.0), 0.52) * (0.56 + 0.62 * bil) + 0.10 * (bil2 - 0.5)
    mass = mass * (1.0 - 0.90 * gap)
    height = 0.55 * np.clip(field, 0.0, 1.0) + 0.30 * bil + 0.15 * bil2
    relief = emboss(height, (-0.55, -0.72), slope_scale=120.0)
    lum = 0.14 + 0.30 * smoothstep(0.25, 0.95, height) + 0.30 * (relief - 0.55) + 0.05 * (n_fine - 0.5)
    lum = lum + 0.26 * gap + 0.06 * bil2 * gap
    lum = np.clip(lum, 0.02, 0.94)
    rgb = cool_tint(gradient_map(lum, CLOUD_STOPS))
    edge = border_fade(w, h, 0.09, 0.09, seed=115, ragged=0.08)
    alpha = smoothstep(0.16, 0.44, mass) * (0.90 + 0.10 * bil2) * edge
    alpha = np.clip(alpha + 0.10 * smoothstep(0.42, 0.70, mass) * edge, 0.0, 1.0)
    save_rgba("sky_canopy_ceiling.png", rgb, alpha)


# ---------------------------------------------------------------------------
# 2) Storm-wall cumulonimbus tower (tall, anvil cap, dark base)
# ---------------------------------------------------------------------------
def make_stormwall_tower() -> None:
    w, h = 768, 1024
    x, y = grid_xy(w, h)
    wx, wy = warp(x, y, 210, 0.045, cells_x=4, cells_y=5)
    balls: list[tuple[float, float, float, float, float]] = [
        # broad dark base skirt
        (0.50, 0.86, 0.34, 0.13, 1.00),
        (0.30, 0.83, 0.17, 0.10, 0.95),
        (0.70, 0.83, 0.18, 0.10, 0.95),
        (0.42, 0.76, 0.22, 0.11, 1.00),
        (0.60, 0.76, 0.22, 0.11, 1.00),
        # ascending turret column (slight lean, no pinched waist)
        (0.47, 0.65, 0.22, 0.12, 1.05),
        (0.57, 0.56, 0.20, 0.115, 1.05),
        (0.40, 0.50, 0.20, 0.11, 1.02),
        (0.52, 0.47, 0.21, 0.11, 1.05),
        (0.56, 0.40, 0.19, 0.10, 1.05),
        (0.43, 0.36, 0.19, 0.10, 1.05),
        (0.42, 0.585, 0.215, 0.11, 1.00),
        # shoulder bulges under the anvil
        (0.31, 0.26, 0.14, 0.08, 0.95),
        (0.63, 0.25, 0.15, 0.08, 0.95),
        (0.47, 0.245, 0.20, 0.085, 1.05),
        # anvil / incus cap spreading wide
        (0.47, 0.155, 0.29, 0.062, 1.05),
        (0.22, 0.165, 0.14, 0.052, 0.95),
        (0.73, 0.160, 0.16, 0.055, 0.95),
        (0.48, 0.100, 0.21, 0.050, 1.00),
        (0.33, 0.115, 0.13, 0.045, 0.95),
        (0.63, 0.110, 0.13, 0.045, 0.95),
        (0.15, 0.175, 0.11, 0.040, 0.85),
        (0.81, 0.172, 0.11, 0.040, 0.85),
    ]
    field = metaballs(wx, wy, balls, smooth=0.32)
    bil = billow(w, h, 211, 5, 6, octaves=4)
    bil_fine = billow(w, h, 212, 10, 12, octaves=4)
    n_edge = fbm(w, h, 213, 9, 12, octaves=4, persistence=0.55)
    density = field * (0.50 + 0.82 * bil) * (0.86 + 0.28 * bil_fine) + 0.10 * (n_edge - 0.5)
    alpha = smoothstep(0.20, 0.48, density)
    base_dissolve = smoothstep(0.03, 0.115, y + 0.10 * (n_edge - 0.5))
    alpha = np.clip(alpha * (0.30 + 0.70 * base_dissolve), 0.0, 1.0)
    height = np.clip(field, 0.0, 1.0) * 0.66 + 0.30 * bil + 0.12 * bil_fine
    relief = emboss(height, (-0.55, -0.75), slope_scale=115.0)
    lum = 0.12 + 0.40 * smoothstep(0.98, 0.06, y) + 0.30 * (relief - 0.55) + 0.11 * (bil - 0.5)
    lum = lum + 0.08 * smoothstep(0.35, 0.95, field) * smoothstep(0.65, 0.1, y)
    lum = np.clip(lum, 0.02, 0.95)
    rgb = cool_tint(gradient_map(lum, CLOUD_STOPS))
    edge = border_fade(w, h, 0.03, 0.012, seed=214, ragged=0.02)
    save_rgba("sky_stormwall_tower.png", rgb, alpha * edge)


# ---------------------------------------------------------------------------
# 3) Anvil / incus top segment (wide)
# ---------------------------------------------------------------------------
def make_stormwall_anvil() -> None:
    w, h = 1024, 384
    x, y = grid_xy(w, h)
    wx, wy = warp(x, y, 310, 0.055, cells_x=5, cells_y=4)
    balls: list[tuple[float, float, float, float, float]] = [
        # central dome
        (0.50, 0.44, 0.52, 0.25, 1.05),
        (0.48, 0.28, 0.40, 0.20, 1.05),
        (0.44, 0.16, 0.22, 0.11, 0.95),
        (0.57, 0.15, 0.24, 0.11, 0.95),
        (0.51, 0.10, 0.17, 0.075, 0.90),
        # spreading shelf wings
        (0.29, 0.45, 0.36, 0.14, 1.00),
        (0.71, 0.45, 0.40, 0.14, 1.00),
        (0.14, 0.51, 0.22, 0.095, 0.92),
        (0.87, 0.49, 0.24, 0.095, 0.92),
        (0.05, 0.58, 0.10, 0.055, 0.72),
        (0.96, 0.57, 0.10, 0.055, 0.72),
        # lumpy underside shelf
        (0.34, 0.63, 0.27, 0.10, 0.95),
        (0.63, 0.65, 0.29, 0.10, 0.95),
        (0.48, 0.71, 0.23, 0.075, 0.90),
        (0.21, 0.67, 0.16, 0.07, 0.85),
        (0.79, 0.66, 0.18, 0.07, 0.85),
    ]
    field = metaballs(wx, wy, balls, smooth=0.32)
    bil = billow(w, h, 311, 7, 4, octaves=4)
    bil_fine = billow(w, h, 312, 14, 8, octaves=4)
    n_edge = fbm(w, h, 313, 10, 5, octaves=4, persistence=0.55)
    density = field * (0.50 + 0.82 * bil) * (0.86 + 0.28 * bil_fine) + 0.10 * (n_edge - 0.5)
    alpha = smoothstep(0.18, 0.46, density)
    height = np.clip(field, 0.0, 1.0) * 0.62 + 0.30 * bil + 0.14 * bil_fine
    relief = emboss(height, (-0.5, -0.8), slope_scale=105.0)
    lum = 0.17 + 0.34 * smoothstep(0.86, 0.10, y) + 0.30 * (relief - 0.55) + 0.10 * (bil - 0.5)
    lum = np.clip(lum, 0.02, 0.94)
    rgb = cool_tint(gradient_map(lum, CLOUD_STOPS))
    edge = border_fade(w, h, 0.035, 0.03, seed=314, ragged=0.04)
    save_rgba("sky_stormwall_anvil.png", rgb, alpha * edge)


# ---------------------------------------------------------------------------
# 4) Broad low shelf / gust-front wedge (wide)
# ---------------------------------------------------------------------------
def make_shelf_wedge() -> None:
    w, h = 1536, 512
    x, y = grid_xy(w, h)
    wx, wy = warp(x, y, 410, 0.050, cells_x=6, cells_y=4)
    balls: list[tuple[float, float, float, float, float]] = [
        # bulbous leading roll (left)
        (0.125, 0.35, 0.23, 0.20, 1.10),
        (0.10, 0.46, 0.15, 0.13, 1.00),
        (0.18, 0.27, 0.17, 0.12, 1.05),
        (0.07, 0.37, 0.09, 0.11, 0.90),
        # long trailing shelf body (thins to the right)
        (0.25, 0.42, 0.26, 0.19, 1.05),
        (0.39, 0.44, 0.30, 0.17, 1.05),
        (0.53, 0.46, 0.32, 0.15, 1.05),
        (0.67, 0.48, 0.30, 0.13, 1.00),
        (0.80, 0.50, 0.28, 0.105, 1.00),
        (0.92, 0.53, 0.20, 0.080, 0.95),
        (0.985, 0.56, 0.10, 0.05, 0.85),
        # lumpy top ridge
        (0.22, 0.27, 0.15, 0.095, 1.00),
        (0.37, 0.30, 0.18, 0.095, 1.00),
        (0.53, 0.33, 0.18, 0.085, 0.98),
        (0.69, 0.36, 0.18, 0.078, 0.95),
        (0.83, 0.40, 0.14, 0.066, 0.90),
        # ragged hanging tendrils fused to the underside of the shelf
        (0.22, 0.60, 0.14, 0.115, 0.98),
        (0.34, 0.63, 0.14, 0.115, 0.95),
        (0.47, 0.64, 0.13, 0.105, 0.94),
        (0.60, 0.64, 0.13, 0.100, 0.92),
        (0.73, 0.62, 0.11, 0.085, 0.90),
        (0.86, 0.61, 0.09, 0.070, 0.88),
        (0.40, 0.73, 0.072, 0.090, 0.88),
        (0.56, 0.74, 0.066, 0.085, 0.88),
        (0.68, 0.71, 0.050, 0.065, 0.80),
    ]
    field = metaballs(wx, wy, balls, smooth=0.34)
    bil = billow(w, h, 411, 6, 4, octaves=4)
    bil_fine = billow(w, h, 412, 13, 8, octaves=4)
    n_edge = fbm(w, h, 413, 14, 6, octaves=4, persistence=0.55)
    tend = fbm(w, h, 414, 24, 4, octaves=3, persistence=0.5)
    density = field * (0.55 + 0.80 * bil) * (0.86 + 0.28 * bil_fine) + 0.09 * (n_edge - 0.5) + 0.10 * (tend - 0.5)
    alpha = smoothstep(0.18, 0.46, density)
    height = np.clip(field, 0.0, 1.0) * 0.64 + 0.28 * bil + 0.14 * bil_fine
    relief = emboss(height, (-0.45, -0.86), slope_scale=115.0)
    top_lit = smoothstep(0.62, 0.24, y)
    lum = 0.12 + 0.36 * top_lit + 0.30 * (relief - 0.55) + 0.11 * (bil - 0.5)
    lum = lum + 0.10 * np.exp(-(((x - 0.13) / 0.09) ** 2 + ((y - 0.31) / 0.16) ** 2))
    lum = np.clip(lum, 0.02, 0.94)
    rgb = cool_tint(gradient_map(lum, CLOUD_STOPS))
    edge = border_fade(w, h, 0.025, 0.025, seed=415, ragged=0.04)
    save_rgba("sky_shelf_wedge.png", rgb, alpha * edge)


# ---------------------------------------------------------------------------
# 5) Mammatus patch (restrained, hanging pouches under a dark base)
# ---------------------------------------------------------------------------
def make_mammatus() -> None:
    w, h = 1024, 512
    rng = np.random.default_rng(510)
    x, y = grid_xy(w, h)
    wx, wy = warp(x, y, 511, 0.030, cells_x=5, cells_y=4)
    balls: list[tuple[float, float, float, float, float]] = []
    # Dark cloud base across the top (irregular overlapping lobes).
    for i in range(12):
        cx = (i + 0.5) / 12.0 + rng.uniform(-0.03, 0.03)
        balls.append((cx, 0.075 + rng.uniform(-0.025, 0.025), rng.uniform(0.11, 0.16), rng.uniform(0.09, 0.12), rng.uniform(0.9, 1.05)))
        balls.append((cx + rng.uniform(-0.04, 0.04), 0.16 + rng.uniform(-0.03, 0.03), rng.uniform(0.075, 0.12), rng.uniform(0.07, 0.10), rng.uniform(0.85, 1.0)))
    # Hanging pouches: rows narrow toward the bottom -> patch shape tapers.
    rows = [
        (0.27, 0.035, 0.965, 0.125, 0.050, 0.085),  # (y, xmin, xmax, rx, ry_min, ry_max)
        (0.43, 0.070, 0.930, 0.135, 0.055, 0.095),
        (0.60, 0.140, 0.860, 0.140, 0.060, 0.105),
        (0.77, 0.280, 0.720, 0.135, 0.055, 0.090),
    ]
    for row_idx, (yc, xmin, xmax, rx_base, ry_min, ry_max) in enumerate(rows):
        x0 = xmin
        while x0 < xmax:
            rx = rng.uniform(rx_base * 0.75, rx_base * 1.15)
            cx = x0 + rx * 0.55
            if cx > xmax:
                break
            cy = yc + rng.uniform(-0.035, 0.035) + 0.05 * ((cx - 0.5) ** 2) * 2.0
            ry = rng.uniform(ry_min, ry_max)
            balls.append((cx, cy, rx, ry, rng.uniform(0.85, 1.08)))
            # connector lobe merges neighbours into a continuous hanging bag row
            if x0 + rx * 1.1 < xmax:
                balls.append((cx + rx * 0.58, cy - ry * 0.20, rx * 0.72, ry * 0.80, 0.92))
            x0 += rx * rng.uniform(0.98, 1.14)
    field = metaballs(wx, wy, balls, smooth=0.44)
    bil = billow(w, h, 512, 8, 5, octaves=4)
    bil_fine = billow(w, h, 513, 16, 9, octaves=3)
    n_edge = fbm(w, h, 514, 12, 7, octaves=4, persistence=0.55)
    density = field * (0.60 + 0.72 * bil) * (0.88 + 0.24 * bil_fine) + 0.09 * (n_edge - 0.5)
    alpha = smoothstep(0.14, 0.42, density)
    height = np.clip(field, 0.0, 1.0) * 0.68 + 0.22 * bil + 0.10 * bil_fine
    # Pouches are lit from below-left (pale hanging rims, dark creases above).
    relief = emboss(height, (-0.30, 0.86), slope_scale=105.0)
    base_dark = 1.0 - smoothstep(0.02, 0.26, y)
    lum = 0.25 + 0.26 * smoothstep(0.20, 0.90, field) + 0.30 * (relief - 0.55) - 0.17 * base_dark + 0.08 * (bil - 0.5)
    lum = np.clip(lum, 0.02, 0.93)
    rgb = cool_tint(gradient_map(lum, CLOUD_STOPS))
    edge = border_fade(w, h, 0.04, 0.035, seed=515, ragged=0.04)
    save_rgba("sky_mammatus.png", rgb, alpha * edge)


# ---------------------------------------------------------------------------
# 6) Ragged fractus / scud shreds (wide strip)
# ---------------------------------------------------------------------------
def make_scud_ragged() -> None:
    w, h = 1024, 256
    rng = np.random.default_rng(610)
    x, y = grid_xy(w, h)
    wx, wy = warp(x, y, 611, 0.075, cells_x=7, cells_y=4)
    balls: list[tuple[float, float, float, float, float]] = []
    # Three broken, ragged strands of torn scud with big gaps between them.
    aspect = w / h
    strands = [
        (0.42, 0.00, 0.42, 0.105),
        (0.58, 0.24, 0.74, 0.095),
        (0.36, 0.56, 1.00, 0.085),
    ]
    for yc, xa, xb, ry_base in strands:
        cx = xa + rng.uniform(0.0, 0.03)
        while cx < xb:
            rx_norm = rng.uniform(0.030, 0.085)  # half-width as fraction of image width
            rx_h = rx_norm * aspect
            cy = yc + rng.uniform(-0.065, 0.065)
            ry = ry_base * rng.uniform(0.72, 1.18)
            balls.append((cx + rx_norm * 0.9, cy, rx_h, ry, rng.uniform(0.95, 1.15)))
            if rng.random() < 0.7:
                balls.append((cx + rx_norm * 0.5, cy + rng.uniform(-0.05, 0.05), rx_h * 0.75, ry * 0.7, 0.92))
            cx += rx_norm * rng.uniform(1.05, 1.75)  # torn gaps between shreds
    field = metaballs(wx, wy, balls, smooth=0.42)
    bil = billow(w, h, 612, 6, 7, octaves=4)
    n_streak = fbm(w, h, 613, 9, 18, octaves=4, persistence=0.55)
    n_edge = fbm(w, h, 614, 14, 8, octaves=3, persistence=0.5)
    density = field * (0.64 + 0.58 * n_streak) * (0.80 + 0.36 * bil) + 0.10 * (n_edge - 0.5)
    alpha = smoothstep(0.12, 0.40, density)
    height = np.clip(field, 0.0, 1.0) * 0.60 + 0.28 * bil + 0.16 * n_streak
    relief = emboss(height, (-0.45, -0.86), slope_scale=80.0)
    lum = 0.18 + 0.26 * smoothstep(0.25, 0.90, field) + 0.28 * (relief - 0.55) + 0.09 * (bil - 0.5)
    lum = np.clip(lum, 0.02, 0.88)
    rgb = cool_tint(gradient_map(lum, CLOUD_STOPS))
    edge = border_fade(w, h, 0.03, 0.10, seed=615, ragged=0.07)
    save_rgba("sky_scud_ragged.png", rgb, alpha * edge)


# ---------------------------------------------------------------------------
# 7) Wide distant rain / squall shaft (white RGB, alpha carries density)
# ---------------------------------------------------------------------------
def make_rain_curtain_wide() -> None:
    w, h = 512, 1024
    y = np.linspace(0.0, 1.0, h)[:, None]
    x = np.linspace(0.0, 1.0, w)[None, :]
    streaks = fbm(w, h, 711, 26, 2, octaves=4, persistence=0.55)
    clumps = fbm(w, h, 712, 7, 3, octaves=4, persistence=0.55)
    edge_n = fbm(w, h, 713, 5, 12, octaves=4, persistence=0.5)
    shafts = (
        0.50
        + 0.30 * np.exp(-(((x - 0.28) / 0.12) ** 2))
        + 0.44 * np.exp(-(((x - 0.56) / 0.10) ** 2))
        + 0.24 * np.exp(-(((x - 0.80) / 0.11) ** 2))
    )
    horizontal = smoothstep(0.0, 0.20, x + 0.16 * (edge_n - 0.5)) * smoothstep(1.0, 0.80, x + 0.16 * (edge_n - 0.5))
    vertical = smoothstep(0.0, 0.40, y + 0.12 * (clumps - 0.5)) * smoothstep(1.0, 0.90, y)
    body = (0.42 + 0.78 * clumps) * (0.52 + 0.68 * streaks)
    alpha = 0.62 * shafts * horizontal * vertical * body
    alpha = np.clip(alpha, 0.0, 0.72)
    rgb = np.ones((h, w, 3)) * np.array([236.0, 239.0, 243.0]) / 255.0
    rgb = rgb * (0.90 + 0.14 * streaks[..., None])
    save_rgba("sky_rain_curtain_wide.png", rgb, alpha)


def make_preview() -> None:
    """Dark contact sheet of the generated cards (not uploaded)."""
    files = [
        "sky_canopy_ceiling.png",
        "sky_stormwall_tower.png",
        "sky_stormwall_anvil.png",
        "sky_shelf_wedge.png",
        "sky_mammatus.png",
        "sky_scud_ragged.png",
        "sky_rain_curtain_wide.png",
    ]
    bg = np.zeros((780, 1560, 3)) + np.array([26.0, 34.0, 48.0]) / 255.0
    boxes = [
        (20, 20, 300, 300),
        (340, 20, 220, 300),
        (580, 20, 360, 140),
        (580, 180, 420, 140),
        (1020, 20, 300, 150),
        (1020, 190, 380, 95),
        (1420, 20, 120, 280),
    ]
    for name, (bx, by, bw, bh) in zip(files, boxes):
        im = Image.open(OUT / name).convert("RGBA").resize((bw, bh), Image.LANCZOS)
        arr = np.asarray(im).astype(np.float64) / 255.0
        a = arr[..., 3:4]
        region = bg[by : by + bh, bx : bx + bw, :]
        bg[by : by + bh, bx : bx + bw, :] = region * (1 - a) + arr[..., :3] * a
    Image.fromarray(np.clip(bg * 255 + 0.5, 0, 255).astype(np.uint8), "RGB").save(
        OUT / "preview_storm_sky_assets.png"
    )
    print("preview_storm_sky_assets.png")


def main() -> None:
    OUT.mkdir(parents=True, exist_ok=True)
    jobs = [
        ("canopy", make_canopy_ceiling),
        ("tower", make_stormwall_tower),
        ("anvil", make_stormwall_anvil),
        ("shelf", make_shelf_wedge),
        ("mammatus", make_mammatus),
        ("scud", make_scud_ragged),
        ("curtain", make_rain_curtain_wide),
    ]
    wanted = [a.lower() for a in sys.argv[1:]]
    if wanted:
        for name, fn in jobs:
            if name in wanted:
                fn()
    else:
        for _, fn in jobs:
            fn()
    make_preview()


if __name__ == "__main__":
    main()
