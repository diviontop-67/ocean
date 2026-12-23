#!/usr/bin/env python3
"""Generate upload-ready storm textures and the concept mockup preview.

Run from the project root:
    python tools/storm_preview.py              # all assets + previews
    python tools/storm_preview.py --no-preview # textures only (fast)

Requires Pillow and numpy. Every asset is deterministic (fixed seeds).

The PNGs in assets/storm/ are optional source art: StormWeather.luau runs
without them (geometry-only cloud fallback, default-sparkle rain fallback) and
uses them when uploaded asset IDs are passed in via options.textures:

    rain_streak.png      -> textures.rain          (near + mid rain streaks)
    rain_sheet.png       -> textures.rainFar       (far rain curtain sprites)
    rain_splash.png      -> textures.splash        (flat sea-surface splash rings)
    cloud_strip.png      -> textures.cloudBank     (horizon bank cards)
    cloud_puff.png       -> textures.cloudPuff     (mid tower + canopy cards)
    cloud_wisp.png       -> textures.cloudWisp     (foreground scud cards)
    cloud_ceiling.png    -> textures.cloudCeiling  (overhead ceiling cards)
    sky_side/up/down.png -> textures.skySide / skyUp / skyDown (optional Sky)
    lightning_core.png   -> textures.lightningCore
    lightning_glow.png   -> textures.lightningGlow
    glow.png             -> general-purpose radial glow (not wired)
    preview.png          -> concept mockup (not uploaded)
    preview_textures.png -> contact sheet of every generated texture (not uploaded)
"""

from __future__ import annotations

import math
import random
import sys
from pathlib import Path

import numpy as np
from PIL import Image, ImageDraw, ImageFilter, ImageFont

ROOT = Path(__file__).resolve().parents[1]
OUT = ROOT / "assets" / "storm"
OUT.mkdir(parents=True, exist_ok=True)

FONT_DIR = Path("C:/Windows/Fonts")

# Palette anchors (keep in sync with StormPresets.luau and docs/STORM_DESIGN.md).
CLOUD_BANDS = ["#142647", "#1F3A6E", "#3D5E99", "#7FA6D9", "#C9E2FF"]
CLOUD_HORIZON = ["#1B3157", "#2C4C7F", "#4C74AC", "#8FB4E0", "#D8E9FF"]
CLOUD_CANOPY = ["#0B1832", "#152B50", "#244476", "#3E64A0", "#7A9FD2"]
SKY_HAZE = "#5C8EC4"
RAIN_NEAR = "#C4DBF2"
RAIN_MID = "#A9C6E8"
RAIN_FAR = "#9BB9D9"


# ---------------------------------------------------------------------------
# Small colour / raster helpers
# ---------------------------------------------------------------------------


def rgb(value: str) -> tuple[int, int, int]:
    value = value.lstrip("#")
    return int(value[0:2], 16), int(value[2:4], 16), int(value[4:6], 16)


def rgb01(value: str) -> np.ndarray:
    return np.array(rgb(value), np.float32) / 255.0


def mixc(a: np.ndarray, b: np.ndarray, t: float) -> np.ndarray:
    return a * (1.0 - t) + b * t


def rgba(value: str, alpha: int = 255) -> tuple[int, int, int, int]:
    r, g, b = rgb(value)
    return r, g, b, alpha


def smoothstep(edge0, edge1, x):
    t = np.clip((x - edge0) / (edge1 - edge0), 0.0, 1.0)
    return t * t * (3.0 - 2.0 * t)


def gradient_rgb(width: int, height: int, stops: list[tuple[float, str]]) -> np.ndarray:
    """Vertical gradient as float32 HxWx3 array (0..255)."""
    ys = np.linspace(0.0, 1.0, height, dtype=np.float32)
    color = np.zeros((height, 3), dtype=np.float32)
    for i in range(len(stops) - 1):
        t0, c0 = stops[i]
        t1, c1 = stops[i + 1]
        c0v, c1v = np.array(rgb(c0), np.float32), np.array(rgb(c1), np.float32)
        m = (ys >= t0) & (ys <= t1 if i == len(stops) - 2 else ys < t1)
        if not np.any(m):
            continue
        local = (ys[m] - t0) / max(t1 - t0, 1e-6)
        color[m] = c0v[None, :] + (c1v - c0v)[None, :] * local[:, None]
    return np.repeat(color[:, None, :], width, axis=1)


_GLOW_GRID_CACHE: dict[tuple[int, int], tuple[np.ndarray, np.ndarray]] = {}


def screen_blend(base: np.ndarray, color: np.ndarray, alpha: np.ndarray) -> np.ndarray:
    """Screen a colour (0..255) over base float array with alpha 0..1."""
    src = np.clip(color, 0.0, 255.0)
    a = np.clip(alpha, 0.0, 1.0)[..., None]
    screened = 255.0 - (255.0 - base) * (255.0 - src) / 255.0
    return base * (1.0 - a) + screened * a


def apply_glow(arr: np.ndarray, cx: float, cy: float, rx: float, ry: float, color: str, strength: float, power: float = 2.0) -> None:
    h, w = arr.shape[:2]
    grid = _GLOW_GRID_CACHE.get((h, w))
    if grid is None:
        yy, xx = np.mgrid[0:h, 0:w].astype(np.float32)
        grid = (yy, xx)
        _GLOW_GRID_CACHE[(h, w)] = grid
    yy, xx = grid
    r2 = ((xx - cx) / rx) ** 2 + ((yy - cy) / ry) ** 2
    falloff = np.clip(1.0 - np.sqrt(r2), 0.0, 1.0) ** power
    col = np.array(rgb(color), np.float32)
    arr[:] = screen_blend(arr, col, falloff * strength)


def paste_rgba(base: Image.Image, sprite: Image.Image, x: float, y: float, opacity: float = 1.0) -> None:
    """Alpha-composite sprite onto base RGBA, clipping at the canvas edges."""
    if opacity < 1.0:
        sprite = sprite.copy()
        a = sprite.getchannel("A").point(lambda v: int(v * opacity))
        sprite.putalpha(a)
    ix, iy = int(round(x)), int(round(y))
    sx0, sy0 = max(0, -ix), max(0, -iy)
    sx1 = min(sprite.width, base.width - ix)
    sy1 = min(sprite.height, base.height - iy)
    if sx1 <= sx0 or sy1 <= sy0:
        return
    base.alpha_composite(sprite.crop((sx0, sy0, sx1, sy1)), (max(0, ix), max(0, iy)))


def screen_sprite(base: Image.Image, sprite: Image.Image, opacity: float = 1.0) -> Image.Image:
    b = np.asarray(base.convert("RGB"), dtype=np.float32)
    o = np.asarray(sprite.convert("RGBA"), dtype=np.float32)
    a = (o[..., 3:4] / 255.0) * opacity
    b = screen_blend(b, o[..., :3], a[..., 0])
    return Image.fromarray(np.clip(b, 0, 255).astype(np.uint8), "RGB").convert("RGBA")


def tint_image(img: Image.Image, tint: tuple[float, float, float], scale: float = 1.0) -> Image.Image:
    arr = np.asarray(img.convert("RGBA"), dtype=np.float32)
    arr[..., 0] *= tint[0] * scale
    arr[..., 1] *= tint[1] * scale
    arr[..., 2] *= tint[2] * scale
    return Image.fromarray(np.clip(arr, 0, 255).astype(np.uint8), "RGBA")


def resize_rgba(img: Image.Image, w: float, h: float) -> Image.Image:
    return img.resize((max(1, int(round(w))), max(1, int(round(h)))), Image.Resampling.LANCZOS)


def border_fade(X: np.ndarray, Y: np.ndarray, x_margin: float = 0.055, y_margin: float = 0.055, power: float = 1.0) -> np.ndarray:
    m = np.minimum(np.minimum(X, 1.0 - X) / x_margin, np.minimum(Y, 1.0 - Y) / y_margin)
    return np.clip(m, 0.0, 1.0) ** power


# ---------------------------------------------------------------------------
# Noise + fast power-of-two FFT blur
# ---------------------------------------------------------------------------


def fbm(w: int, h: int, cells_x: int, cells_y: int, octaves: int, seed: int, *, periodic_x: bool = True, persistence: float = 0.52, stretch_x: float = 1.0) -> np.ndarray:
    rng = np.random.default_rng(seed)
    out = np.zeros((h, w), np.float32)
    amp = 1.0
    total = 0.0
    cx, cy = float(cells_x), float(cells_y)
    for _ in range(octaves):
        gx = max(1, int(round(cx)))
        gy = max(1, int(round(cy)))
        grid = rng.random((gy + 2, gx + 2), dtype=np.float32)
        xs = np.linspace(0.0, gx / stretch_x, w, endpoint=False, dtype=np.float32)
        ys = np.linspace(0.0, gy, h, endpoint=False, dtype=np.float32)
        x0 = np.floor(xs).astype(int)
        y0 = np.floor(ys).astype(int)
        tx = xs - x0
        ty = ys - y0
        sx = tx * tx * (3.0 - 2.0 * tx)
        sy = ty * ty * (3.0 - 2.0 * ty)
        if periodic_x:
            xa = x0 % gx
            xb = (x0 + 1) % gx
        else:
            xa = np.clip(x0, 0, gx - 1)
            xb = np.clip(x0 + 1, 0, gx - 1)
        ya = np.clip(y0, 0, gy + 1)
        yb = np.clip(y0 + 1, 0, gy + 1)
        g00 = grid[np.ix_(ya, xa)]
        g10 = grid[np.ix_(ya, xb)]
        g01 = grid[np.ix_(yb, xa)]
        g11 = grid[np.ix_(yb, xb)]
        top = g00 + (g10 - g00) * sx[None, :]
        bot = g01 + (g11 - g01) * sx[None, :]
        out += amp * (top + (bot - top) * sy[:, None])
        total += amp
        amp *= persistence
        cx *= 2.0
        cy *= 2.0
    return out / max(total, 1e-6)


def blur_fft(a: np.ndarray, sigma: float) -> np.ndarray:
    """Zero-padded gaussian blur on a power-of-two FFT grid (keeps borders clean)."""
    a = a.astype(np.float32)
    pad = int(math.ceil(sigma * 3.0)) + 2
    a = np.pad(a, ((pad, pad), (pad, pad)), mode="constant")
    h, w = a.shape
    H = 1 << (h - 1).bit_length()
    W = 1 << (w - 1).bit_length()
    if H != h or W != w:
        buf = np.zeros((H, W), np.float32)
        buf[:h, :w] = a
        a = buf
    fy = np.fft.fftfreq(H)[:, None]
    fx = np.fft.rfftfreq(W)[None, :]
    filt = np.exp(-2.0 * (np.pi**2) * (sigma**2) * (fx * fx + fy * fy))
    out = np.fft.irfft2(np.fft.rfft2(a) * filt, s=(H, W)).astype(np.float32)[:h, :w]
    return out[pad:-pad, pad:-pad]


# ---------------------------------------------------------------------------
# Painterly cloud canvas: stacked soft blob brushes + global top-lit finish
# ---------------------------------------------------------------------------


class CloudCanvas:
    """Straight-alpha RGBA float canvas (colours 0..1, y_up = 1 at the top).

    Each blob is a soft feathered ellipse filled with a vertical gradient
    (dark underside -> lighter top) and an optional soft top glow. Blobs are
    painted back-to-front like digital cloud brushes; overlapping heavily so
    no circular outlines remain. Global directional light, top rims, noise
    texture and fog are applied afterwards in `finish_cloud`.
    """

    def __init__(self, w: int, h: int, base_color: np.ndarray):
        self.w = w
        self.h = h
        self.col = np.empty((h, w, 3), np.float32)
        self.col[:] = base_color
        self.alpha = np.zeros((h, w), np.float32)

    def blob(self, cx: float, cy: float, rx: float, ry: float, c_bot: np.ndarray, c_top: np.ndarray, *, core: float = 1.0, rot: float = 0.0, top_glow: float = 0.0, c_glow: np.ndarray | None = None) -> None:
        w, h = self.w, self.h
        x0 = max(0, int((cx - rx) * w) - 1)
        x1 = min(w, int((cx + rx) * w) + 2)
        y0 = max(0, int((1.0 - (cy + ry)) * h) - 1)
        y1 = min(h, int((1.0 - (cy - ry)) * h) + 2)
        if x1 <= x0 or y1 <= y0:
            return
        xs = (np.arange(x0, x1, dtype=np.float32) + 0.5) / w
        ys = 1.0 - (np.arange(y0, y1, dtype=np.float32) + 0.5) / h
        X, Y = np.meshgrid(xs, ys)
        dx = (X - cx) / rx
        dy = (Y - cy) / ry
        if rot != 0.0:
            ct, st = math.cos(rot), math.sin(rot)
            dx, dy = dx * ct + dy * st, -dx * st + dy * ct
        r2 = np.clip(dx * dx + dy * dy, 0.0, 1.0)
        q = 1.0 - r2
        mask = np.clip((q**1.75) / (0.62**1.75), 0.0, 1.0) * core
        t = np.clip(dy * 0.5 + 0.5, 0.0, 1.0)
        t = t * t * (3.0 - 0.75 * t)
        col = c_bot[None, None, :] * (1.0 - t[..., None]) + c_top[None, None, :] * t[..., None]
        if top_glow > 0.0 and c_glow is not None:
            g = np.exp(-(((dx * 0.8) ** 2 + ((dy - 0.42) / 0.55) ** 2)) * 1.7) * top_glow
            col = col * (1.0 - g[..., None]) + c_glow[None, None, :] * g[..., None]
        a = mask
        da = self.alpha[y0:y1, x0:x1]
        dc = self.col[y0:y1, x0:x1]
        out_a = a + da * (1.0 - a)
        ws = a / np.maximum(out_a, 1e-6)
        dc[:] = dc * (1.0 - ws[..., None]) + col * ws[..., None]
        da[:] = out_a

    def to_image(self) -> Image.Image:
        out = np.zeros((self.h, self.w, 4), dtype=np.uint8)
        out[..., :3] = np.clip(np.rint(self.col * 255.0), 0, 255).astype(np.uint8)
        out[..., 3] = np.clip(np.rint(np.clip(self.alpha, 0.0, 1.0) * 255.0), 0, 255).astype(np.uint8)
        return Image.fromarray(out, "RGBA")


def grid_xy(w: int, h: int) -> tuple[np.ndarray, np.ndarray]:
    xs = (np.arange(w, dtype=np.float32) + 0.5) / w
    ys = 1.0 - (np.arange(h, dtype=np.float32) + 0.5) / h
    return np.meshgrid(xs, ys)


def finish_cloud(
    cv: CloudCanvas,
    palette: list[str],
    *,
    seed: int,
    rim_gain: float = 0.85,
    bottom_mist: float = 0.0,
    top_fade: float = 0.035,
    lr_margin: float = 0.05,
    tb_margin: float = 0.035,
    under_dark: float = 0.26,
    side_light: float = 0.26,
    under_y: tuple[float, float] = (0.34, 0.05),
) -> Image.Image:
    w, h = cv.w, cv.h
    X, Y = grid_xy(w, h)
    C = [rgb01(c) for c in palette]
    white = np.array([0.965, 0.985, 1.0], np.float32)
    n1 = fbm(w, h, 5, 5, 4, seed + 301, periodic_x=False)
    n2 = fbm(w, h, 22, 12, 3, seed + 302, periodic_x=False)
    # directional key light (right side brighter) + painted texture variation
    side = 1.0 - side_light * 0.5 + side_light * smoothstep(0.05, 0.95, X)
    cv.col *= side[..., None]
    cv.col *= 0.93 + 0.14 * n1[..., None]
    cv.col *= 0.96 + 0.08 * n2[..., None]
    # silver rim along upward-facing silhouette edges
    Ab = blur_fft(cv.alpha, 0.045 * h)
    off = max(1, int(0.038 * h))
    Ab_up = np.zeros_like(Ab)
    Ab_up[off:] = Ab[:-off]
    sil = np.clip((Ab - Ab_up) * 3.6, 0.0, 1.0)
    lit = 0.55 + 0.45 * smoothstep(0.10, 0.92, X)
    rim = sil * lit * (0.55 + 0.45 * smoothstep(0.25, 0.75, n1)) * rim_gain
    hi = 0.42 * C[4] + 0.58 * white
    cv.col = cv.col * (1.0 - rim[..., None]) + hi[None, None, :] * rim[..., None]
    # deep underside darkening
    under = smoothstep(under_y[0], under_y[1], Y) * under_dark
    deep = C[0] * 0.60
    cv.col = cv.col * (1.0 - under[..., None]) + deep[None, None, :] * under[..., None]
    # alpha envelopes
    a = cv.alpha
    if bottom_mist > 0.0:
        a *= 0.08 + 0.92 * smoothstep(0.0, 0.11, Y)
    a *= smoothstep(0.995, 1.0 - top_fade, Y)
    a *= border_fade(X, Y, lr_margin, tb_margin, 1.15)
    a *= 0.94 + 0.06 * n2
    if bottom_mist > 0.0:
        haze = rgb01(SKY_HAZE)
        mist = np.clip(1.0 - Y / 0.15, 0.0, 1.0) * bottom_mist
        cv.col = cv.col * (1.0 - mist[..., None]) + haze[None, None, :] * mist[..., None]
    return cv.to_image()


def make_cloud_bank(w: int = 1024, h: int = 512, seed: int = 21, palette: list[str] = CLOUD_HORIZON) -> Image.Image:
    """Horizon storm bank card: soft-edged on all sides so overlapping ring
    cards merge with no vertical seams. Far haze billows, dark wide base,
    connector billows, overlapping storm towers with lumpy lit crowns, dark
    front stratus rolls and a mist fade at the very bottom."""
    C = [rgb01(c) for c in palette]
    deep = C[0] * 0.56
    white = np.array([0.965, 0.985, 1.0], np.float32)
    cv = CloudCanvas(w, h, C[1])
    rng = random.Random(seed)

    # 0) far haze billows behind the bank
    for i in range(8):
        cx = 0.11 + i * 0.111 + rng.uniform(-0.025, 0.025)
        rx = rng.uniform(0.085, 0.12)
        ry = rng.uniform(0.14, 0.19)
        cy = 0.48 + ry * 0.35 + rng.uniform(-0.02, 0.04)
        cv.blob(cx, cy, rx, ry, C[1], mixc(C[2], C[3], 0.28), core=0.82)

    # 1) wide dark base mass
    for i in range(7):
        cx = 0.10 + i * 0.133 + rng.uniform(-0.02, 0.02)
        rx = rng.uniform(0.11, 0.145)
        ry = rng.uniform(0.16, 0.20)
        cy = rng.uniform(0.28, 0.34)
        cv.blob(cx, cy, rx, ry, deep, mixc(C[1], C[0], 0.20), core=1.0)

    # 2) connector billows across the range
    for i in range(10):
        cx = 0.10 + i * 0.088 + rng.uniform(-0.025, 0.025)
        rx = rng.uniform(0.062, 0.088)
        ry = rng.uniform(0.095, 0.13)
        cy = rng.uniform(0.41, 0.52)
        cv.blob(cx, cy, rx, ry, mixc(C[1], C[0], 0.28), mixc(C[2], C[1], 0.35), core=0.98)

    # 3) storm towers (varied heights, heavily overlapping)
    towers = [(0.15, 0.00), (0.30, 0.09), (0.44, 0.03), (0.60, 0.12), (0.75, 0.05), (0.88, 0.08)]
    for tx, hgt in towers:
        cx = tx + rng.uniform(-0.018, 0.018)
        lrx = rng.uniform(0.088, 0.105)
        lry = rng.uniform(0.15, 0.18)
        lcy = 0.49 + hgt * 0.35
        cv.blob(cx, lcy, lrx, lry, mixc(C[1], C[0], 0.24), mixc(C[2], C[3], 0.16), core=0.99)
        mrx = rng.uniform(0.070, 0.086)
        mry = rng.uniform(0.105, 0.130)
        mcx = cx + rng.uniform(0.006, 0.020)
        mcy = lcy + lry * 0.62 + hgt * 0.25
        cv.blob(mcx, mcy, mrx, mry, mixc(C[2], C[1], 0.22), mixc(C[3], C[2], 0.25), core=0.98, top_glow=0.20, c_glow=mixc(C[4], C[3], 0.45))
        krx = rng.uniform(0.058, 0.074)
        kry = rng.uniform(0.085, 0.103)
        kcx = mcx + rng.uniform(0.008, 0.022)
        kcy = min(mcy + mry * 0.62 + hgt * 0.12, 0.915 - kry)
        cv.blob(kcx, kcy, krx, kry, mixc(C[3], C[2], 0.28), mixc(C[4], C[3], 0.28), core=0.96, top_glow=0.28, c_glow=mixc(C[4], white, 0.30))
        for side, sz, dyf in ((-1.0, 0.80, -0.28), (1.0, 0.72, -0.20)):
            srx = krx * sz * rng.uniform(0.85, 1.05)
            sry = kry * sz * rng.uniform(0.82, 1.02)
            scx = kcx + side * krx * rng.uniform(0.62, 0.84)
            scy = min(kcy + kry * dyf, 0.905 - sry)
            cv.blob(scx, scy, srx, sry, mixc(C[2], C[1], 0.22), mixc(C[3], C[2], 0.30), core=0.94, top_glow=0.20, c_glow=mixc(C[4], C[3], 0.35))

    # 4) dark front stratus rolls overlapping the base
    for i in range(6):
        cx = 0.13 + i * 0.148 + rng.uniform(-0.03, 0.03)
        rx = rng.uniform(0.10, 0.14)
        ry = rng.uniform(0.062, 0.082)
        cy = rng.uniform(0.19, 0.27)
        cv.blob(cx, cy, rx, ry, deep, mixc(C[1], C[0], 0.25), core=0.88)

    # 5) soft dark pockets for interior depth
    for _ in range(4):
        cx = rng.uniform(0.16, 0.84)
        cy = rng.uniform(0.30, 0.40)
        cv.blob(cx, cy, rng.uniform(0.07, 0.11), rng.uniform(0.035, 0.055), deep * 0.9, C[0], core=0.34)

    return finish_cloud(
        cv, palette, seed=seed, rim_gain=0.88, bottom_mist=0.36, top_fade=0.03,
        lr_margin=0.05, tb_margin=0.03, under_dark=0.26, side_light=0.26,
    )


def make_cloud_puff(w: int = 1024, h: int = 512, seed: int = 33, palette: list[str] = CLOUD_BANDS) -> Image.Image:
    """Free-floating towering cumulus cluster (soft edges on all sides)."""
    C = [rgb01(c) for c in palette]
    deep = C[0] * 0.56
    white = np.array([0.965, 0.985, 1.0], np.float32)
    cv = CloudCanvas(w, h, C[1])
    rng = random.Random(seed)

    # far haze billows
    for cx, cy, rx, ry in [(0.30, 0.46, 0.16, 0.15), (0.50, 0.52, 0.185, 0.175), (0.70, 0.46, 0.145, 0.14)]:
        cv.blob(cx, cy, rx, ry, C[1], mixc(C[2], C[3], 0.26), core=0.82)

    # dark overlapping base slab
    for cx, cy, rx, ry in [(0.27, 0.30, 0.20, 0.125), (0.47, 0.275, 0.23, 0.12), (0.68, 0.30, 0.19, 0.125), (0.39, 0.33, 0.16, 0.11), (0.58, 0.33, 0.16, 0.11)]:
        cv.blob(cx + rng.uniform(-0.01, 0.01), cy, rx, ry, deep, mixc(C[1], C[0], 0.22), core=1.0)

    # mid billows
    for cx, cy, rx, ry in [(0.23, 0.42, 0.115, 0.105), (0.36, 0.465, 0.135, 0.13), (0.505, 0.49, 0.145, 0.14), (0.65, 0.525, 0.135, 0.135), (0.785, 0.44, 0.105, 0.10)]:
        cv.blob(cx + rng.uniform(-0.012, 0.012), cy + rng.uniform(-0.01, 0.01), rx, ry, mixc(C[1], C[0], 0.26), mixc(C[2], C[1], 0.32), core=0.99)

    # upper billows climbing toward the lit tower
    for cx, cy, rx, ry in [(0.335, 0.59, 0.10, 0.105), (0.465, 0.65, 0.112, 0.118), (0.60, 0.70, 0.108, 0.122), (0.72, 0.595, 0.09, 0.095), (0.30, 0.51, 0.075, 0.078), (0.815, 0.515, 0.065, 0.065)]:
        cv.blob(cx + rng.uniform(-0.01, 0.01), cy + rng.uniform(-0.008, 0.008), rx, ry, mixc(C[2], C[1], 0.26), mixc(C[3], C[2], 0.26), core=0.98, top_glow=0.16, c_glow=mixc(C[4], C[3], 0.4))

    # crown billows (wide, tucked into the mass below)
    for cx, cy, rx, ry in [(0.40, 0.705, 0.088, 0.085), (0.525, 0.755, 0.088, 0.092), (0.635, 0.785, 0.080, 0.088), (0.605, 0.70, 0.080, 0.078), (0.725, 0.655, 0.072, 0.074), (0.335, 0.645, 0.070, 0.072)]:
        cv.blob(cx + rng.uniform(-0.008, 0.008), cy + rng.uniform(-0.006, 0.006), rx, ry, mixc(C[3], C[2], 0.32), mixc(C[4], C[3], 0.22), core=0.96, top_glow=0.18, c_glow=mixc(C[4], white, 0.22))

    # dark front wisps blended into the base
    for cx, cy, rx, ry in [(0.27, 0.255, 0.185, 0.075), (0.50, 0.23, 0.225, 0.075), (0.72, 0.26, 0.15, 0.066)]:
        cv.blob(cx, cy, rx, ry, deep * 0.95, mixc(C[0], C[1], 0.40), core=0.72)

    # subtle dark pockets
    for cx, cy, rx, ry in [(0.36, 0.34, 0.13, 0.07), (0.60, 0.37, 0.14, 0.07), (0.47, 0.45, 0.10, 0.055)]:
        cv.blob(cx, cy, rx, ry, deep * 0.9, C[0], core=0.22)

    return finish_cloud(
        cv, palette, seed=seed, rim_gain=0.98, bottom_mist=0.0, top_fade=0.045,
        lr_margin=0.045, tb_margin=0.045, under_dark=0.24, side_light=0.30, under_y=(0.30, 0.04),
    )


def make_cloud_ceiling(size: int = 1024, seed: int = 47, palette: list[str] = CLOUD_CANOPY) -> Image.Image:
    """Dense churning overhead storm ceiling (square, soft borders)."""
    C = [rgb01(c) for c in palette]
    deep = C[0] * 0.62
    cv = CloudCanvas(size, size, C[1])
    rng = random.Random(seed)

    # 0) huge dark base billows covering the frame
    for cx, cy, rx, ry in [(0.25, 0.28, 0.44, 0.36), (0.72, 0.26, 0.44, 0.36), (0.28, 0.72, 0.44, 0.36), (0.74, 0.74, 0.44, 0.36), (0.50, 0.50, 0.46, 0.40)]:
        cv.blob(cx + rng.uniform(-0.03, 0.03), cy + rng.uniform(-0.03, 0.03), rx, ry, deep, mixc(C[1], C[2], 0.18), core=0.96)

    # 1) big rolling billows
    for _ in range(14):
        cx = rng.uniform(0.14, 0.86)
        cy = rng.uniform(0.14, 0.86)
        rx = rng.uniform(0.14, 0.24)
        ry = rng.uniform(0.11, 0.18)
        cv.blob(cx, cy, rx, ry, mixc(C[0], C[1], 0.40), mixc(C[2], C[1], 0.28), core=0.82, rot=rng.uniform(-0.5, 0.5))

    # 2) mid billows with a faint lit top
    for _ in range(16):
        cx = rng.uniform(0.15, 0.85)
        cy = rng.uniform(0.15, 0.85)
        rx = rng.uniform(0.07, 0.13)
        ry = rng.uniform(0.05, 0.10)
        cv.blob(cx, cy, rx, ry, mixc(C[1], C[2], 0.18), mixc(C[3], C[2], 0.25), core=0.72, rot=rng.uniform(-0.6, 0.6), top_glow=0.10, c_glow=mixc(C[4], C[3], 0.3))

    # 3) steel crests where the ceiling breaks
    for _ in range(9):
        cx = rng.uniform(0.16, 0.84)
        cy = rng.uniform(0.16, 0.84)
        rx = rng.uniform(0.045, 0.08)
        ry = rng.uniform(0.03, 0.055)
        cv.blob(cx, cy, rx, ry, mixc(C[2], C[1], 0.25), mixc(C[3], C[4], 0.12), core=0.55, rot=rng.uniform(-0.6, 0.6), top_glow=0.22, c_glow=mixc(C[4], C[3], 0.4))

    # 4) dark torn chasms
    for _ in range(9):
        cx = rng.uniform(0.15, 0.85)
        cy = rng.uniform(0.15, 0.85)
        rx = rng.uniform(0.07, 0.14)
        ry = rng.uniform(0.045, 0.085)
        cv.blob(cx, cy, rx, ry, deep * 0.85, C[0], core=0.55, rot=rng.uniform(-0.8, 0.8))

    return finish_cloud(
        cv, palette, seed=seed, rim_gain=0.55, bottom_mist=0.0, top_fade=0.05,
        lr_margin=0.13, tb_margin=0.13, under_dark=0.22, side_light=0.18, under_y=(0.24, 0.03),
    )


def make_cloud_wisp(w: int = 512, h: int = 256, seed: int = 59, palette: list[str] = CLOUD_CANOPY) -> Image.Image:
    """Low torn scud fragment: stretched dark billows with a faint top light."""
    C = [rgb01(c) for c in palette]
    deep = C[0] * 0.62
    cv = CloudCanvas(w, h, C[1])
    rng = random.Random(seed)

    for cx, cy, rx, ry in [(0.30, 0.45, 0.19, 0.10), (0.47, 0.47, 0.22, 0.11), (0.64, 0.45, 0.17, 0.095), (0.40, 0.56, 0.13, 0.07), (0.58, 0.55, 0.12, 0.065)]:
        cv.blob(cx + rng.uniform(-0.02, 0.02), cy + rng.uniform(-0.015, 0.015), rx, ry, mixc(C[0], C[1], 0.42), mixc(C[2], C[1], 0.30), core=0.86)
    for cx, cy, rx, ry in [(0.36, 0.62, 0.085, 0.036), (0.55, 0.635, 0.095, 0.040), (0.69, 0.585, 0.065, 0.032)]:
        cv.blob(cx, cy, rx, ry, mixc(C[1], C[2], 0.30), mixc(C[3], C[2], 0.25), core=0.70, top_glow=0.16, c_glow=mixc(C[4], C[3], 0.3))
    for cx, cy, rx, ry in [(0.42, 0.32, 0.20, 0.05), (0.62, 0.34, 0.13, 0.045)]:
        cv.blob(cx, cy, rx, ry, deep * 0.95, mixc(C[0], C[1], 0.35), core=0.50)

    img = finish_cloud(
        cv, palette, seed=seed, rim_gain=0.62, bottom_mist=0.26, top_fade=0.05,
        lr_margin=0.10, tb_margin=0.11, under_dark=0.30, side_light=0.24, under_y=(0.30, 0.05),
    )
    arr = np.asarray(img, dtype=np.float32) / 255.0
    _, Y = grid_xy(w, h)
    arr[..., 3] *= smoothstep(0.0, 0.20, Y) * 0.35 + 0.65
    return Image.fromarray(np.clip(arr * 255.0, 0, 255).astype(np.uint8), "RGBA")


# ---------------------------------------------------------------------------
# Rain / splash / lightning / sky textures
# ---------------------------------------------------------------------------


def make_rain_streak(w: int = 64, h: int = 128) -> Image.Image:
    """Soft-edged vertical streak sprite. The emitter's negative Squash creates
    the long thin geometry; this texture supplies soft edges + tapered ends."""
    x = np.linspace(-1.0, 1.0, w, dtype=np.float32)[None, :]
    y = np.linspace(0.0, 1.0, h, dtype=np.float32)[:, None]
    x_profile = smoothstep(1.0, 0.40, np.abs(x))
    tail = smoothstep(0.0, 0.30, y)
    head = 1.0 - smoothstep(0.82, 1.0, y)
    body = 0.72 + 0.28 * smoothstep(0.18, 0.82, y)
    alpha = np.clip(x_profile * tail * head * body, 0.0, 1.0)
    core = 0.86 + 0.14 * np.exp(-((np.abs(x) / 0.30) ** 2))
    out = np.zeros((h, w, 4), dtype=np.uint8)
    out[..., 0] = np.clip(250.0 * core, 0, 255).astype(np.uint8)
    out[..., 1] = np.clip(253.0 * core, 0, 255).astype(np.uint8)
    out[..., 2] = 255
    out[..., 3] = np.clip(alpha * 255.0, 0, 255).astype(np.uint8)
    return Image.fromarray(out, "RGBA")


def make_rain_sheet(w: int = 256, h: int = 256, seed: int = 73) -> Image.Image:
    """Far rain curtain sprite: fine slanted streaks at varied depth/opacity.
    Drawn in world space as FacingCamera particles in the far layer."""
    rng = random.Random(seed)
    ss = 2
    layer = Image.new("RGBA", (w * ss, h * ss), (0, 0, 0, 0))
    d = ImageDraw.Draw(layer)
    slant = 0.30
    for _ in range(26):
        x0 = rng.uniform(w * 0.10, w * 0.90)
        y0 = rng.uniform(0.0, h * 0.80)
        length = rng.uniform(h * 0.20, h * 0.74)
        y1 = min(h * 0.97, y0 + length)
        y0 = max(h * 0.03, y1 - length)
        x1 = x0 - (y1 - y0) * slant
        if not (w * 0.05 < x1 < w * 0.95):
            continue
        alpha = int(rng.uniform(55, 150))
        width = rng.choice((1.0, 1.0, 1.2, 1.5))
        col = rgba("#DCEBFF" if rng.random() < 0.7 else "#BFD7F2", alpha)
        d.line((x0 * ss, y0 * ss, x1 * ss, y1 * ss), fill=col, width=max(1, int(round(width * ss))))
        d.line(
            (x0 * ss, (y0 + (y1 - y0) * 0.18) * ss, x1 * ss, (y1 - (y1 - y0) * 0.18) * ss),
            fill=rgba("#FFFFFF", int(alpha * 0.50)),
            width=1,
        )
    layer = layer.filter(ImageFilter.GaussianBlur(0.45 * ss))
    img = layer.resize((w, h), Image.Resampling.LANCZOS)
    arr = np.asarray(img, dtype=np.float32) / 255.0
    xs = (np.arange(w, dtype=np.float32) + 0.5) / w
    ys = (np.arange(h, dtype=np.float32) + 0.5) / h
    X, Y = np.meshgrid(xs, ys)
    arr[..., 3] *= border_fade(X, Y, 0.05, 0.05)
    return Image.fromarray(np.clip(arr * 255.0, 0, 255).astype(np.uint8), "RGBA")


def make_rain_splash(size: int = 128) -> Image.Image:
    """Flat circular splash ring for VelocityPerpendicular particles lying on
    the sea surface: thin wobbly outer ring + inner ripple + tiny crown."""
    ss = 4
    s = size * ss
    layer = Image.new("RGBA", (s, s), (0, 0, 0, 0))
    d = ImageDraw.Draw(layer)
    cx = cy = s / 2.0
    rng = random.Random(91)
    radius = 0.39 * s
    segs = 24
    phase = rng.uniform(0, math.tau)
    for i in range(segs):
        a0 = i / segs * math.tau
        a1 = (i + 1.25) / segs * math.tau
        wob = 1.0 + 0.05 * math.sin(a0 * 3.0 + phase) + 0.028 * math.sin(a0 * 5.0 + phase * 1.7)
        r = radius * wob
        alpha = int(135 + 75 * (0.5 + 0.5 * math.sin(a0 * 2.0 + phase)))
        width = int((0.024 + 0.008 * math.sin(a0 * 4.0 + phase)) * s)
        d.arc((cx - r, cy - r, cx + r, cy + r), math.degrees(a0), math.degrees(a1), fill=rgba("#EAF5FF", alpha), width=max(2, width))
    r = radius * 0.58
    d.arc((cx - r, cy - r, cx + r, cy + r), 205, 338, fill=rgba("#C9E2FF", 110), width=max(2, int(0.011 * s)))
    d.arc((cx - r, cy - r, cx + r, cy + r), 24, 148, fill=rgba("#C9E2FF", 85), width=max(2, int(0.010 * s)))
    for k in range(6):
        ang = k / 6.0 * math.tau + rng.uniform(-0.25, 0.25)
        length = rng.uniform(0.07, 0.12) * s
        r0 = 0.022 * s
        x0, y0 = cx + math.cos(ang) * r0, cy + math.sin(ang) * r0
        x1, y1 = cx + math.cos(ang) * length, cy + math.sin(ang) * length
        d.line((x0, y0, x1, y1), fill=rgba("#F4FBFF", rng.randint(150, 220)), width=max(2, int(0.009 * s)))
        dr = rng.uniform(0.008, 0.015) * s
        d.ellipse((x1 - dr, y1 - dr, x1 + dr, y1 + dr), fill=rgba("#FFFFFF", 220))
    cr = 0.028 * s
    d.ellipse((cx - cr, cy - cr, cx + cr, cy + cr), fill=rgba("#FFFFFF", 215))
    img = layer.resize((size, size), Image.Resampling.LANCZOS)
    arr = np.asarray(img, dtype=np.float32) / 255.0
    xs = (np.arange(size, dtype=np.float32) + 0.5) / size
    X, Y = np.meshgrid(xs, xs)
    arr[..., 3] *= border_fade(X, Y, 0.04, 0.04)
    return Image.fromarray(np.clip(arr * 255.0, 0, 255).astype(np.uint8), "RGBA")


def make_lightning_core() -> Image.Image:
    w, h = 32, 128
    x = np.linspace(-1.0, 1.0, w, dtype=np.float32)[None, :]
    alpha = np.exp(-((np.abs(x) / 0.30) ** 2.4))
    out = np.zeros((h, w, 4), dtype=np.float32)
    out[..., :3] = 255.0
    out[..., 3] = np.clip(alpha, 0.0, 1.0) * 255.0
    return Image.fromarray(out.astype(np.uint8), "RGBA")


def make_lightning_glow() -> Image.Image:
    """Soft cross-beam glow, uniform along the beam length (y) and falling to
    exactly zero alpha at both x edges so textured beams never show a quad."""
    w, h = 128, 64
    x = np.linspace(-1.0, 1.0, w, dtype=np.float32)[None, :]
    alpha = np.clip(np.cos(x * (np.pi / 2.0)), 0.0, 1.0) ** 2.1
    out = np.zeros((h, w, 4), dtype=np.float32)
    out[..., :3] = 255.0
    out[..., 3] = np.clip(alpha, 0.0, 1.0) * 255.0
    return Image.fromarray(out.astype(np.uint8), "RGBA")


def make_glow() -> Image.Image:
    w, h = 128, 128
    yy, xx = np.mgrid[0:h, 0:w].astype(np.float32)
    r = np.sqrt(((xx - (w - 1) / 2) / (w / 2)) ** 2 + ((yy - (h - 1) / 2) / (h / 2)) ** 2)
    r = np.clip(r, 0.0, 1.0)
    alpha = (1.0 - r) ** 2.1
    c_white = rgb01("#FFFFFF")
    c_cyan = rgb01("#C9E2FF")
    c_blue = rgb01("#8FD3FF")
    c_deep = rgb01("#3D8BFF")
    t = r[..., None]
    col = np.zeros((h, w, 3), dtype=np.float32)
    col = np.where(t < 0.28, c_white * (1 - t / 0.28) + c_cyan * (t / 0.28), col)
    col = np.where((t >= 0.28) & (t < 0.62), c_cyan * (1 - (t - 0.28) / 0.34) + c_blue * ((t - 0.28) / 0.34), col)
    col = np.where(t >= 0.62, c_blue * (1 - (t - 0.62) / 0.38) + c_deep * ((t - 0.62) / 0.38), col)
    out = np.zeros((h, w, 4), dtype=np.float32)
    out[..., :3] = col * 255.0
    out[..., 3] = np.clip(alpha, 0.0, 1.0) * 255.0
    return Image.fromarray(np.clip(out, 0, 255).astype(np.uint8), "RGBA")


SKY_STOPS = [
    (-1.000, "#0C1B36"),
    (-0.35, "#142C52"),
    (-0.10, "#214473"),
    (-0.015, "#3A689F"),
    (0.030, "#4C80B8"),
    (0.115, "#33619B"),
    (0.32, "#1E4379"),
    (0.62, "#12284F"),
    (1.00, "#081530"),
]


def sky_gradient_lut(n: int = 2048) -> np.ndarray:
    ts = np.linspace(-1.0, 1.0, n)
    stops = [(t, rgb01(c)) for t, c in SKY_STOPS]
    out = np.zeros((n, 3), dtype=np.float32)
    for i in range(len(stops) - 1):
        t0, c0 = stops[i]
        t1, c1 = stops[i + 1]
        m = (ts >= t0) & (ts <= t1 if i == len(stops) - 2 else ts < t1)
        u = ((ts[m] - t0) / (t1 - t0))[:, None]
        u = u * u * (3 - 2 * u)
        out[m] = c0[None, :] * (1 - u) + c1[None, :] * u
    return out


def make_sky_face(face: str, size: int = 512) -> Image.Image:
    """Cube-face sky image painted from a y-only gradient, so it is seamless
    regardless of Roblox's face-rotation convention."""
    u = np.linspace(-1.0, 1.0, size, dtype=np.float32)
    v = np.linspace(1.0, -1.0, size, dtype=np.float32)
    U, V = np.meshgrid(u, v)
    if face == "side":
        ny = V / np.sqrt(U * U + V * V + 1.0)
    elif face == "up":
        ny = 1.0 / np.sqrt(U * U + V * V + 1.0)
    else:
        ny = -1.0 / np.sqrt(U * U + V * V + 1.0)
    lut = sky_gradient_lut(2048)
    idx = np.clip(((ny + 1.0) * 0.5 * 2047.0).astype(np.int32), 0, 2047)
    col = lut[idx]
    rng = np.random.default_rng(5 if face == "side" else (6 if face == "up" else 7))
    col = np.clip(col + (rng.random((size, size, 1)).astype(np.float32) - 0.5) / 255.0, 0.0, 1.0)
    out = np.zeros((size, size, 4), dtype=np.uint8)
    out[..., :3] = np.clip(np.rint(col * 255.0), 0, 255).astype(np.uint8)
    out[..., 3] = 255
    return Image.fromarray(out, "RGBA").convert("RGB")


# ---------------------------------------------------------------------------
# Concept mockup
# ---------------------------------------------------------------------------


def wave_crest(x, base: float, amp: float, wl: float, phase: float) -> np.ndarray:
    return (
        base
        + amp * np.sin(2.0 * np.pi * x / wl + phase)
        + amp * 0.36 * np.sin(2.0 * np.pi * x / (wl * 0.43) + phase * 1.7 + 0.8)
        + amp * 0.12 * np.sin(x / 63.0 + phase * 3.1)
    )


def paint_wave(arr: np.ndarray, base: float, amp: float, wl: float, phase: float, top_color: str, bottom_color: str) -> np.ndarray:
    h, w = arr.shape[:2]
    xs = np.arange(w, dtype=np.float32)
    crest = wave_crest(xs, base, amp, wl, phase).astype(np.float32)[None, :]
    ys = np.arange(h, dtype=np.float32)[:, None]
    depth = np.clip((ys - crest) / max(1.0, (h - base)), 0.0, 1.0)
    mask = np.clip(ys - crest + 1.2, 0.0, 1.0)[..., None]
    c0 = np.array(rgb(top_color), np.float32)[None, None, :]
    c1 = np.array(rgb(bottom_color), np.float32)[None, None, :]
    g = (depth**0.75)[..., None]
    col = c0 * (1.0 - g) + c1 * g
    arr[:] = arr * (1.0 - mask) + col * mask
    return crest[0]


def build_bolt_paths() -> list[list[tuple[float, float]]]:
    rng = random.Random(1947)
    start = (812.0, 296.0)
    end = (704.0, 640.0)

    def segment_path(p0, p1, n, jit0, jit1):
        dx, dy = p1[0] - p0[0], p1[1] - p0[1]
        length = max(math.hypot(dx, dy), 1e-6)
        nx, ny = -dy / length, dx / length
        ux, uy = dx / length, dy / length
        pts = [p0]
        for i in range(1, n):
            f = i / n
            amp = jit1 + (jit0 - jit1) * ((1.0 - f) ** 1.35)
            zig = (1.0 if i % 2 == 0 else -1.0) * (0.52 + rng.random() * 0.48) + rng.uniform(-0.32, 0.32)
            lateral = amp * zig
            along = rng.uniform(-0.16, 0.16) * amp
            pts.append((p0[0] + dx * f + nx * lateral + ux * along, p0[1] + dy * f + ny * lateral * 0.22 + uy * along))
        pts.append(p1)
        return pts

    main = segment_path(start, end, 11, 58.0, 5.0)
    paths = [main]
    forks = [(3, -1.0, 0.72), (5, 1.0, 0.58), (7, -1.0, 0.45)]
    for idx, side, size in forks:
        fork = main[idx]
        dx = end[0] - start[0]
        dy = end[1] - start[1]
        length = math.hypot(dx, dy)
        ux, uy = dx / length, dy / length
        nx, ny = -uy, ux
        blen = length * (0.22 + 0.20 * size)
        bend = side * (0.62 + 0.22 * size)
        tip = (fork[0] + (nx * bend + ux * 0.42) * blen, fork[1] + (ny * bend * 0.35 + uy * 0.84) * blen)
        if tip[1] > 648:
            tip = (tip[0], 648.0)
        paths.append(segment_path(fork, tip, 4, 22.0 * size, 3.0))
        if size > 0.6:
            fork2 = paths[-1][2]
            tip2 = (fork2[0] + side * 66.0 + rng.uniform(-12, 12), fork2[1] + rng.uniform(52, 86))
            paths.append(segment_path(fork2, tip2, 3, 13.0, 2.0))
    return paths


def draw_lightning_layer(size, paths, width, color, alpha, blur):
    w, h = size
    ss = 2
    big = Image.new("RGBA", (w * ss, h * ss), (0, 0, 0, 0))
    d = ImageDraw.Draw(big)
    for pi, path in enumerate(paths):
        factor = 1.0 if pi == 0 else (0.58 if pi < 4 else 0.40)
        lw = max(1, int(round(width * factor * ss)))
        pts = [(x * ss, y * ss) for x, y in path]
        d.line(pts, fill=rgba(color, alpha), width=lw, joint="curve")
        for px, py in pts[1:-1]:
            r = lw / 2.0
            d.ellipse((px - r, py - r, px + r, py + r), fill=rgba(color, alpha))
    if blur > 0:
        big = big.filter(ImageFilter.GaussianBlur(blur * ss))
    return big.resize((w, h), Image.Resampling.LANCZOS)


def draw_text_with_shadow(draw, xy, text, font_, fill, shadow=(4, 12, 28, 170)):
    x, y = xy
    draw.text((x + 2, y + 2), text, font=font_, fill=shadow)
    draw.text((x, y), text, font=font_, fill=fill)


def font(name: str, size: int):
    for candidate in (name, "segoeui.ttf", "arial.ttf"):
        p = FONT_DIR / candidate
        if p.exists():
            try:
                return ImageFont.truetype(str(p), size)
            except OSError:
                continue
    return ImageFont.load_default()


def render_storm_scene(cloud_assets: dict[str, Image.Image], rain_assets: dict[str, Image.Image], *, title: bool = True, size=(1600, 900)) -> Image.Image:
    W, H = size
    HORIZON = 566
    EYE = 12.0
    F = 830.0

    # --- sky + sea base ---------------------------------------------------
    arr = np.zeros((H, W, 3), dtype=np.float32)
    sky = gradient_rgb(
        W, HORIZON,
        [(0.00, "#06122A"), (0.20, "#0B1D40"), (0.44, "#143166"), (0.66, "#275694"), (0.85, "#5589C2"), (1.00, "#8FBBE3")],
    )
    arr[:HORIZON] = sky
    sea = gradient_rgb(
        W, H - HORIZON,
        [(0.00, "#5CA6E2"), (0.10, "#3D8BFF"), (0.34, "#1F5FD0"), (0.68, "#123C98"), (1.00, "#0A2A78")],
    )
    arr[HORIZON:] = sea
    apply_glow(arr, 1130, 548, 560, 330, "#9FCBF2", 0.42, 1.8)
    apply_glow(arr, 1130, 544, 250, 170, "#D8EBFF", 0.34, 2.2)
    base = Image.fromarray(np.clip(arr, 0, 255).astype(np.uint8), "RGB").convert("RGBA")

    # --- ocean swells ------------------------------------------------------
    layers = [
        (588, 4.0, 420, 0.3, "#72CCEA", "#3D8BFF", "#D4F5FF", 2.0, 135, 0),
        (620, 8.0, 340, 2.0, "#46A0F2", "#2B78E0", "#A6E5FF", 2.5, 160, 1),
        (660, 13.0, 300, 4.2, "#2C78E4", "#1F5FD0", "#56D9E0", 3.5, 200, 2),
        (714, 18.0, 372, 1.1, "#1F5FD0", "#123F9D", "#7CE4EC", 4.5, 210, 3),
        (780, 25.0, 452, 3.4, "#1648B0", "#0C2E7E", "#8FD3FF", 5.5, 215, 4),
        (848, 21.0, 544, 5.1, "#0D3288", "#081C54", "#52D5E4", 6.0, 205, 5),
    ]
    sea_arr = np.asarray(base.convert("RGB"), dtype=np.float32).copy()
    line_layer = Image.new("RGBA", (W * 2, H * 2), (0, 0, 0, 0))
    ld = ImageDraw.Draw(line_layer)
    rng_w = random.Random(31)
    for b_base, amp, wl, phase, top, bottom, crest_col, cw, ca, foam_n in layers:
        crest = paint_wave(sea_arr, b_base, amp, wl, phase, top, bottom)
        if foam_n == 0:
            continue
        pts = [(float(x) * 2, float(crest[int(x)]) * 2) for x in range(0, W, 4)]
        ld.line(pts, fill=rgba(crest_col, ca), width=max(1, int(cw * 2)), joint="curve")
        for _ in range(foam_n):
            fx = rng_w.uniform(30, W - 90)
            fy = float(wave_crest(np.array([fx]), b_base, amp, wl, phase)[0])
            seg = rng_w.uniform(26, 86)
            slope = float(wave_crest(np.array([fx + seg]), b_base, amp, wl, phase)[0]) - fy
            dabs = []
            for k in range(5):
                t = k / 4.0
                dabs.append((float(fx + seg * t) * 2, float(fy + slope * t + math.sin(t * 9.0 + fx) * 2.0) * 2))
            ld.line(dabs, fill=rgba("#F4FBFF", int(rng_w.uniform(110, 200))), width=int(rng_w.uniform(4, 9)), joint="curve")
            for k in (0, -1):
                px, py = dabs[k]
                r = rng_w.uniform(2.0, 5.0) * 2
                ld.ellipse((px - r, py - r * 0.6, px + r, py + r * 0.6), fill=rgba("#F4FBFF", 190))
    ocean_img = Image.fromarray(np.clip(sea_arr, 0, 255).astype(np.uint8), "RGB").convert("RGBA")
    ocean_img.alpha_composite(line_layer.resize((W, H), Image.Resampling.LANCZOS))
    base = ocean_img

    bank_tex = cloud_assets["bank"]
    puff_tex = cloud_assets["puff"]
    ceiling_tex = cloud_assets["ceiling"]
    wisp_tex = cloud_assets["wisp"]

    def proj(az_deg: float, radius: float, y_world: float):
        th = math.radians(az_deg)
        depth = radius * math.cos(th)
        if depth < 25:
            return None
        x = W / 2.0 + F * math.tan(th)
        y = HORIZON - F * (y_world - EYE) / depth
        return x, y, depth

    def paste_card(tex, az, radius, y_center, width_w, opacity, tint, scale=1.0):
        pr = proj(az, radius, y_center)
        if pr is None:
            return
        cx_s, cy_s, depth = pr
        if depth < 70:
            return
        w_px = min(1350.0, width_w * F / depth)
        h_px = w_px * (tex.height / tex.width) * scale
        img = tint_image(tex, tint)
        img = resize_rgba(img, w_px, h_px)
        paste_rgba(base, img, cx_s - w_px / 2.0, cy_s - h_px / 2.0, opacity)

    # --- overhead ceiling sheet (simulated horizontal ceiling card) ---------
    cw, ch = 1500, 760
    ceil_img = resize_rgba(ceiling_tex.rotate(180), cw, ch)
    c_arr = np.asarray(ceil_img, dtype=np.float32) / 255.0
    cy_lin = np.linspace(0.0, 1.0, ch, dtype=np.float32)[:, None]
    c_arr[..., 3] *= np.clip(1.35 - cy_lin * 1.55, 0.0, 1.0) * 0.98
    c_arr[..., :3] *= np.array([0.80, 0.86, 0.99], np.float32)[None, None, :]
    paste_rgba(base, Image.fromarray(np.clip(c_arr * 255.0, 0, 255).astype(np.uint8), "RGBA"), -50, -190, 1.0)

    # --- canopy cards behind the towers --------------------------------------
    for az, rad, cy_w, wid in [(-58, 152, 190, 300), (-26, 140, 204, 320), (12, 134, 214, 330), (48, 144, 204, 315), (72, 156, 192, 295)]:
        paste_card(puff_tex, az, rad, cy_w, wid, 0.94, (0.62, 0.70, 0.88), scale=1.05)

    # --- far horizon ring (cloud_strip cards at radius ~392) ---------------
    for az in range(-70, 71, 14):
        paste_card(bank_tex, az, 392.0, 104.0, 430.0, 0.97, (0.96, 0.98, 1.03))

    # --- mid tower cards (cloud_puff at r ~ 205) ---------------------------
    for az, rad, cy_w, wid in [(-56, 214, 122, 235), (-28, 226, 106, 205), (22, 208, 128, 240), (50, 220, 118, 228), (70, 230, 106, 205)]:
        paste_card(puff_tex, az, rad, cy_w, wid, 0.95, (0.88, 0.92, 1.0), scale=1.0)

    # --- foreground scud wisps (r ~ 105, low) ------------------------------
    for az, rad, cy_w, wid in [(-46, 112, 66, 185), (-12, 130, 50, 160), (32, 104, 58, 175), (58, 128, 72, 165)]:
        paste_card(wisp_tex, az, rad, cy_w, wid, 0.88, (0.78, 0.84, 0.95), scale=1.0)

    # --- sheet lightning glow inside the cloud mass ------------------------
    b = np.asarray(base.convert("RGB"), dtype=np.float32)
    apply_glow(b, 400, 348, 380, 200, "#C9E2FF", 0.24, 2.1)
    apply_glow(b, 400, 344, 170, 96, "#E8F6FF", 0.26, 2.2)
    base = Image.fromarray(np.clip(b, 0, 255).astype(np.uint8), "RGB").convert("RGBA")

    # --- lightning strike ---------------------------------------------------
    paths = build_bolt_paths()
    bolt_target = (704, 640)
    b = np.asarray(base.convert("RGB"), dtype=np.float32)
    apply_glow(b, bolt_target[0], bolt_target[1] + 4, 150, 54, "#8FD3FF", 0.55, 2.0)
    apply_glow(b, bolt_target[0], bolt_target[1] + 2, 72, 28, "#E8F6FF", 0.72, 2.0)
    base = Image.fromarray(np.clip(b, 0, 255).astype(np.uint8), "RGB").convert("RGBA")
    refl = Image.new("RGBA", (W * 2, H * 2), (0, 0, 0, 0))
    rd = ImageDraw.Draw(refl)
    rng_r = random.Random(404)
    for i in range(46):
        t = i / 45.0
        yy = bolt_target[1] + 8 + t * 200.0
        spread = 16 + t * 62.0
        width = (70 - t * 34.0) * rng_r.uniform(0.25, 0.9)
        xx = bolt_target[0] + rng_r.uniform(-spread, spread) * (0.4 + 0.6 * t)
        alpha = int((1.0 - t) ** 1.4 * 185)
        col = rgba("#F2FAFF" if i % 4 == 0 else ("#8FD3FF" if i % 3 else "#C9E2FF"), alpha)
        rd.line((xx * 2, yy * 2, (xx + width) * 2, (yy + 5) * 2), fill=col, width=int((3.4 - t * 2.0) * 2), joint="curve")
    base.alpha_composite(refl.resize((W, H), Image.Resampling.LANCZOS))
    for width, color, alpha, blur, opacity in [
        (56.0, "#3D8BFF", 135, 27.0, 0.70),
        (21.0, "#8FD3FF", 220, 10.0, 0.95),
        (6.8, "#E8F6FF", 255, 2.3, 1.0),
    ]:
        layer = draw_lightning_layer((W, H), paths, width, color, alpha, blur)
        base = screen_sprite(base, layer, opacity)
    crisp = draw_lightning_layer((W, H), paths, 3.0, "#FFFFFF", 255, 0.30)
    base = screen_sprite(base, crisp, 1.0)
    b = np.asarray(base.convert("RGB"), dtype=np.float32)
    apply_glow(b, bolt_target[0], bolt_target[1], 28, 16, "#FFFFFF", 0.95, 1.8)
    base = Image.fromarray(np.clip(b, 0, 255).astype(np.uint8), "RGB").convert("RGBA")

    # --- sea splash rings ---------------------------------------------------
    splash_tex = rain_assets["splash"]
    rng_s = random.Random(77)
    for _ in range(58):
        depth = rng_s.uniform(34.0, 128.0)
        lateral = rng_s.uniform(-1.15, 1.15) * depth
        x = W / 2.0 + F * lateral / depth
        if not (0 <= x <= W):
            continue
        base_y = HORIZON - F * (0.12 - EYE) / depth
        if base_y > H - 12:
            continue
        diam = rng_s.uniform(0.85, 1.25) * F / depth
        hpx = max(1.5, diam * 0.34)
        sp = resize_rgba(splash_tex, diam, hpx)
        a = np.asarray(sp, dtype=np.float32) / 255.0
        a[..., 3] *= rng_s.uniform(0.30, 0.70) * (0.30 + 0.70 * (1.0 - depth / 140.0))
        paste_rgba(base, Image.fromarray(np.clip(a * 255.0, 0, 255).astype(np.uint8), "RGBA"), x - diam / 2.0, base_y - hpx / 2.0, 1.0)

    b = np.asarray(base.convert("RGB"), dtype=np.float32)
    apply_glow(b, W * 0.5, HORIZON - 2, W * 0.75, 46, "#A8C6E6", 0.22, 2.2)
    base = Image.fromarray(np.clip(b, 0, 255).astype(np.uint8), "RGB").convert("RGBA")

    # --- rain: far sheet sprites, then fine 1px streaks --------------------
    sheet = rain_assets["sheet"]
    rng_rain = random.Random(1234)
    slant = 0.32
    for _ in range(16):
        depth = rng_rain.uniform(95.0, 180.0)
        lateral = rng_rain.uniform(-1.05, 1.05) * depth
        x = W / 2.0 + F * lateral / depth
        y = rng_rain.uniform(-30, H + 30)
        spx = F * 16.0 / depth
        if spx < 26:
            continue
        sp = resize_rgba(sheet, spx, spx)
        sp = tint_image(sp, (0.90, 0.94, 1.0), 0.90)
        paste_rgba(base, sp, x - spx / 2.0, y - spx / 2.0, 0.58)

    rain_layer = Image.new("RGBA", (W, H), (0, 0, 0, 0))
    rdl = ImageDraw.Draw(rain_layer)
    for _ in range(460):
        depth = rng_rain.uniform(52.0, 130.0)
        lateral = rng_rain.uniform(-1.15, 1.15) * depth
        x = W / 2.0 + F * lateral / depth
        y = rng_rain.uniform(-90, H + 30)
        length = rng_rain.uniform(1.5, 2.4) * F / depth
        alpha = int(rng_rain.uniform(22, 56))
        x2 = x - length * slant * 0.92
        rdl.line((x, y, x2, y + length), fill=rgba(RAIN_MID, alpha), width=1)
    for _ in range(230):
        depth = rng_rain.uniform(12.0, 48.0)
        lateral = rng_rain.uniform(-1.15, 1.15) * depth
        x = W / 2.0 + F * lateral / depth
        y = rng_rain.uniform(-160, H + 40)
        length = rng_rain.uniform(1.7, 2.7) * F / depth
        alpha = int(rng_rain.uniform(40, 92) * (1.0 - 0.30 * depth / 48.0))
        x2 = x - length * slant
        rdl.line((x, y, x2, y + length), fill=rgba(RAIN_NEAR, alpha), width=1)
        if depth < 28:
            rdl.line((x + 1, y + length * 0.18, x2 + 1, y + length * 0.82), fill=rgba("#E8F2FF", min(88, alpha + 12)), width=1)
    base.alpha_composite(rain_layer)

    # --- vignette / grade ---------------------------------------------------
    fin = np.asarray(base.convert("RGB"), dtype=np.float32)
    yy, xx = np.mgrid[0:H, 0:W].astype(np.float32)
    dist = np.sqrt(((xx - W * 0.52) / (W * 0.68)) ** 2 + ((yy - H * 0.48) / (H * 0.68)) ** 2)
    vig = np.clip((dist - 0.62) / 0.55, 0.0, 1.0) ** 1.7
    fin *= 1.0 - 0.36 * vig[..., None]
    top_weight = np.clip((110.0 - yy) / 110.0, 0.0, 1.0) ** 1.5
    fin *= 1.0 - 0.16 * top_weight[..., None]
    base = Image.fromarray(np.clip(fin, 0, 255).astype(np.uint8), "RGB").convert("RGBA")

    if not title:
        return base

    ui = Image.new("RGBA", (W, H), (0, 0, 0, 0))
    d = ImageDraw.Draw(ui)
    f_kicker = font("bahnschrift.ttf", 14)
    f_title = font("bahnschrift.ttf", 36)
    f_sub = font("segoeui.ttf", 15)
    f_small = font("bahnschrift.ttf", 12)
    f_hex = font("consola.ttf", 11)

    draw_text_with_shadow(d, (48, 30), "STORMWEATHER  /  CLIENT COSMETIC PRESET", f_kicker, rgba("#9DBFE6", 240))
    draw_text_with_shadow(d, (46, 48), "'storm' — layered cloudscape + fine rain", f_title, rgba("#F2FAFF", 250))
    draw_text_with_shadow(
        d, (49, 96),
        "horizon bank · billowing towers · overhead canopy · scud wisps · three-layer fine rain · flat sea splashes",
        f_sub, rgba("#B6D4F2", 225),
    )

    px0, py0, px1, py1 = 48, 822, 1552, 880
    d.rounded_rectangle((px0, py0, px1, py1), radius=14, fill=rgba("#06142C", 205), outline=rgba("#7FA6D9", 110), width=1)
    x = px0 + 20
    y_mid = py0 + 30
    d.text((x, y_mid - 8), "CLOUD", font=f_small, fill=rgba("#9DBFE6", 230))
    x += 58
    for i, c in enumerate(CLOUD_BANDS):
        d.rounded_rectangle((x, py0 + 16, x + 46, py0 + 36), radius=4, fill=rgba(c, 255), outline=rgba("#C9E2FF", 80 if i < 4 else 150), width=1)
        d.text((x, py0 + 42), c.upper(), font=f_hex, fill=rgba("#CFE2F6", 220))
        x += 86
    x += 8
    d.line((x, py0 + 14, x, py1 - 12), fill=rgba("#7FA6D9", 90), width=1)
    x += 18
    d.text((x, y_mid - 8), "WATER", font=f_small, fill=rgba("#9DBFE6", 230))
    x += 58
    for c in ["#8FD3FF", "#3D8BFF", "#1F5FD0", "#0A2A78", "#4FD9E0", "#F4FBFF"]:
        d.rounded_rectangle((x, py0 + 16, x + 46, py0 + 36), radius=4, fill=rgba(c, 255), outline=rgba("#FFFFFF", 110))
        d.text((x, py0 + 42), c.upper(), font=f_hex, fill=rgba("#CFE2F6", 220))
        x += 78
    base.alpha_composite(ui)
    return base


def make_texture_sheet(textures: list[tuple[str, Image.Image]]) -> Image.Image:
    W, H = 1600, 1210
    grad = gradient_rgb(W, H, [(0.0, "#0A1830"), (1.0, "#16305A")])
    sheet = Image.fromarray(np.clip(grad, 0, 255).astype(np.uint8), "RGB").convert("RGBA")
    d = ImageDraw.Draw(sheet)
    f_lbl = font("consola.ttf", 13)
    f_head = font("bahnschrift.ttf", 22)
    d.text((36, 22), "assets/storm  —  generated textures (shown on dark sky)", font=f_head, fill=rgba("#E8F3FF", 245))
    cols, cell_w, cell_h = 3, 500, 262
    x0, y0 = 36, 70
    for idx, (name, img) in enumerate(textures):
        cx = x0 + (idx % cols) * (cell_w + 16)
        cy = y0 + (idx // cols) * (cell_h + 12)
        d.rounded_rectangle((cx, cy, cx + cell_w, cy + cell_h), radius=10, fill=rgba("#0C1D3A", 230), outline=rgba("#3D5E99", 140), width=1)
        thumb = img.convert("RGBA")
        max_w, max_h = cell_w - 20, cell_h - 46
        sc = min(max_w / thumb.width, max_h / thumb.height)
        tw, th = max(1, int(thumb.width * sc)), max(1, int(thumb.height * sc))
        thumb = thumb.resize((tw, th), Image.Resampling.LANCZOS)
        px, py = cx + (cell_w - tw) // 2, cy + 8 + (max_h - th) // 2
        bg = Image.new("RGBA", (tw, th), (22, 44, 86, 255))
        bg.alpha_composite(thumb)
        sheet.alpha_composite(bg.convert("RGBA"), (px, py))
        d.text((cx + 12, cy + cell_h - 28), f"{name}  {img.width}x{img.height}", font=f_lbl, fill=rgba("#CFE2F6", 235))
    return sheet


def make_preview() -> Image.Image:
    cloud_assets = {
        "bank": Image.open(OUT / "cloud_strip.png").convert("RGBA"),
        "puff": Image.open(OUT / "cloud_puff.png").convert("RGBA"),
        "ceiling": Image.open(OUT / "cloud_ceiling.png").convert("RGBA"),
        "wisp": Image.open(OUT / "cloud_wisp.png").convert("RGBA"),
    }
    rain_assets = {
        "splash": Image.open(OUT / "rain_splash.png").convert("RGBA"),
        "sheet": Image.open(OUT / "rain_sheet.png").convert("RGBA"),
    }
    return render_storm_scene(cloud_assets, rain_assets)


# ---------------------------------------------------------------------------
# Entry point
# ---------------------------------------------------------------------------


def save(img: Image.Image, name: str) -> None:
    path = OUT / name
    img.save(path, "PNG", optimize=True)
    print(f"{path.relative_to(ROOT)}  {img.width}x{img.height}  {path.stat().st_size / 1024:.1f} KiB")


def main() -> None:
    no_sheet = "--no-sheet" in sys.argv
    no_preview = "--no-preview" in sys.argv
    assets: list[tuple[str, Image.Image]] = []

    def emit(name: str, img: Image.Image) -> None:
        save(img, name)
        assets.append((name, img))

    emit("cloud_strip.png", make_cloud_bank())
    emit("cloud_puff.png", make_cloud_puff())
    emit("cloud_wisp.png", make_cloud_wisp())
    emit("cloud_ceiling.png", make_cloud_ceiling())
    emit("rain_streak.png", make_rain_streak())
    emit("rain_sheet.png", make_rain_sheet())
    emit("rain_splash.png", make_rain_splash())
    emit("lightning_core.png", make_lightning_core())
    emit("lightning_glow.png", make_lightning_glow())
    emit("glow.png", make_glow())
    emit("sky_side.png", make_sky_face("side"))
    emit("sky_up.png", make_sky_face("up"))
    emit("sky_down.png", make_sky_face("down"))

    if not no_preview:
        save(make_preview(), "preview.png")
    if not no_sheet and not no_preview:
        save(make_texture_sheet(assets), "preview_textures.png")


if __name__ == "__main__":
    main()
