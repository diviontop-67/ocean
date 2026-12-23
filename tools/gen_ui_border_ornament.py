#!/usr/bin/env python3
"""Generate the TEMPEST TIDE ornate 2D UI border ornament set.

Flat-2D procedural art matching the menu's DarkWood / SecondaryWood / AgedGold /
LightAntiqueGold palette and the reference frame (dark wood with grain, aged
brass corner brackets and rivets, carved wave-scroll ornaments, central compass
star medallion, thin aged-gold inner hairline).

Outputs (transparent RGBA, 2x supersampled then LANCZOS-downsampled):
  assets/menu/UIBorder_Corner_TL.png  512x512  (arm thickness 80 px -> 6.4:1)
  assets/menu/UIBorder_Corner_TR.png  512x512  (mirrored)
  assets/menu/UIBorder_Corner_BL.png  512x512  (mirrored)
  assets/menu/UIBorder_Corner_BR.png  512x512  (mirrored)
  assets/menu/UIBorder_Bar_Top.png    512x80   (stretchable horizontal bar)
  assets/menu/UIBorder_Bar_Bottom.png 512x80   (mirrored)
  assets/menu/UIBorder_Bar_Left.png   80x512   (transposed)
  assets/menu/UIBorder_Bar_Right.png  80x512   (mirrored)
  assets/menu/UIBorder_Medallion.png  512x512  (compass-star medallion)

Usage: python tools/gen_ui_border_ornament.py [--seed N] [--out-dir DIR]
"""
from __future__ import annotations

import argparse
import math
from pathlib import Path

import numpy as np
from PIL import Image, ImageDraw

ROOT = Path(__file__).resolve().parent.parent
DEFAULT_OUT_DIR = ROOT / "assets" / "menu"

SS = 2  # supersample factor
ARM = 80  # final-pixel thickness of the wood frame bars
CORNER_SIZE = 512
BAR_LEN = 512
MEDALLION_SIZE = 512
ARM_SS = ARM * SS

# Palette tokens (MenuTheme.Hex)
WOOD_DARK = np.array([22, 15, 13], dtype=np.float32)
WOOD_MID = np.array([46, 34, 28], dtype=np.float32)
WOOD_LIGHT = np.array([96, 68, 50], dtype=np.float32)

BRASS_DARK = (40, 28, 12, 245)
BRASS_SHADOW = (100, 72, 28, 255)
BRASS_MID = (152, 110, 48, 255)
BRASS_LIGHT = (198, 160, 90, 255)
BRASS_HI = (220, 184, 114, 255)
BRASS_SPEC = (238, 212, 148, 255)
BRASS_OUTLINE = (26, 18, 8, 235)


def smoothstep(edge0: float, edge1: float, x):
    t = np.clip((x - edge0) / (edge1 - edge0), 0.0, 1.0)
    return t * t * (3.0 - 2.0 * t)


def gauss_blur(a: np.ndarray, sigma_x: float, sigma_y: float | None = None) -> np.ndarray:
    if sigma_y is None:
        sigma_y = sigma_x
    h, w = a.shape
    fy = np.fft.fftfreq(h)[:, None]
    fx = np.fft.rfftfreq(w)[None, :]
    k = np.exp(-2.0 * (math.pi ** 2) * ((sigma_x * fx) ** 2 + (sigma_y * fy) ** 2))
    return np.fft.irfft2(np.fft.rfft2(a) * k, s=a.shape).astype(np.float32)


def norm(a: np.ndarray) -> np.ndarray:
    s = float(a.std())
    if s < 1e-6:
        return a - float(a.mean())
    return (a - float(a.mean())) / s


# ---------------------------------------------------------------------------
# Wood grain strip (RGBA, supersampled)
# ---------------------------------------------------------------------------

def make_wood(w: int, h: int, rng, grain_scale: float = 1.0, brightness: float = 1.0) -> Image.Image:
    """Horizontal-grain dark wood strip of size (w, h)."""
    base = rng.standard_normal((h, w)).astype(np.float32)
    streaks = norm(gauss_blur(base, 22.0 * grain_scale, 1.1))
    fine = norm(gauss_blur(rng.standard_normal((h, w)).astype(np.float32), 6.0 * grain_scale, 0.55))
    warp = norm(gauss_blur(rng.standard_normal((h, w)).astype(np.float32), 48.0 * grain_scale, 5.0))
    yy, xx = np.mgrid[0:h, 0:w].astype(np.float32)
    rings = np.sin((yy / max(h, 1) * 10.0 + warp * 1.7 + xx / max(w, 1) * 1.2) * 2.2)
    v = np.clip(0.48 + 0.22 * streaks + 0.10 * fine + 0.12 * rings, 0.0, 1.0)
    t = v[..., None]
    col = np.where(t < 0.5, WOOD_DARK + (WOOD_MID - WOOD_DARK) * (t / 0.5), WOOD_MID + (WOOD_LIGHT - WOOD_MID) * ((t - 0.5) / 0.5))
    col = np.clip(col * brightness, 0.0, 255.0)
    rgba = np.dstack([col, np.full((h, w), 255.0, dtype=np.float32)])
    return Image.fromarray(rgba.astype(np.uint8), "RGBA")


def apply_bar_profile(img: Image.Image, mirror_vertical: bool = False) -> Image.Image:
    """Bevel + recessed groove + aged-gold inner lip along a horizontal bar."""
    arr = np.asarray(img).astype(np.float32).copy()
    h, w = arr.shape[:2]
    y = np.linspace(0.0, 1.0, h, dtype=np.float32)[:, None]
    if mirror_vertical:
        y = 1.0 - y
    rgb = arr[..., :3]

    # Outer edge highlight (lit bevel top face).
    hi_band = np.exp(-(((y - 0.035) / 0.030) ** 2))
    rgb += hi_band[..., None] * np.array([62, 42, 28], dtype=np.float32)
    bevel = smoothstep(0.03, 0.11, y) * (1.0 - smoothstep(0.14, 0.205, y))
    rgb *= 1.0 + 0.34 * bevel[..., None]
    # Secondary soft bevel ridge.
    ridge = np.exp(-(((y - 0.22) / 0.02) ** 2))
    rgb *= 1.0 - 0.28 * ridge[..., None]
    # Recessed groove just outside the gold lip.
    groove = np.exp(-(((y - 0.795) / 0.036) ** 2))
    rgb *= 1.0 - 0.62 * groove[..., None]
    # Aged-gold inner lip.
    lip_mask = smoothstep(0.850, 0.868, y) * (1.0 - smoothstep(0.922, 0.945, y))
    lip_t = np.clip((y - 0.858) / 0.075, 0.0, 1.0)
    gold_hi = np.array([216, 180, 108], dtype=np.float32)[None, None, :]
    gold_mid = np.array([154, 112, 47], dtype=np.float32)[None, None, :]
    gold_lo = np.array([96, 68, 26], dtype=np.float32)[None, None, :]
    lt = lip_t[..., None]
    lip_col = np.where(
        lt < 0.34,
        gold_hi + (gold_mid - gold_hi) * (lt / 0.34),
        gold_mid + (gold_lo - gold_mid) * ((lt - 0.34) / 0.66),
    )
    rgb = rgb * (1.0 - lip_mask[..., None]) + lip_col * lip_mask[..., None]
    # Dark inner bevel toward the content edge (keeps the frame reading as wood).
    inner_dark = smoothstep(0.935, 1.0, y)
    rgb *= 1.0 - 0.78 * inner_dark[..., None]
    # Subtle outer dark keyline.
    outer_key = smoothstep(0.0, 0.018, y)
    rgb *= 0.82 + 0.18 * outer_key[..., None]

    arr[..., :3] = np.clip(rgb, 0.0, 255.0)
    return Image.fromarray(arr.astype(np.uint8), "RGBA")


# ---------------------------------------------------------------------------
# Drawing helpers (coordinates in final pixels, scaled by SS)
# ---------------------------------------------------------------------------

class Pen:
    def __init__(self, img: Image.Image, s: int = SS):
        self.img = img
        self.d = ImageDraw.Draw(img)
        self.s = s

    def rect(self, x0, y0, x1, y1, fill, outline=None, width=0.0):
        s = self.s
        self.d.rectangle([x0 * s, y0 * s, x1 * s, y1 * s], fill=fill, outline=outline, width=max(int(round(width * s)), 0))

    def ellipse(self, cx, cy, rx, ry, fill, outline=None, width=0.0):
        s = self.s
        self.d.ellipse(
            [(cx - rx) * s, (cy - ry) * s, (cx + rx) * s, (cy + ry) * s],
            fill=fill,
            outline=outline,
            width=max(int(round(width * s)), 0),
        )

    def circle(self, cx, cy, r, fill, outline=None, width=0.0):
        self.ellipse(cx, cy, r, r, fill, outline, width)

    def line(self, pts, fill, width):
        s = self.s
        self.d.line([(x * s, y * s) for x, y in pts], fill=fill, width=max(int(round(width * s)), 1), joint="curve")

    def polygon(self, pts, fill, outline=None):
        s = self.s
        self.d.polygon([(x * s, y * s) for x, y in pts], fill=fill, outline=outline)


def bezier(p0, p1, p2, n=42):
    pts = []
    for i in range(n + 1):
        t = i / n
        x = (1 - t) ** 2 * p0[0] + 2 * (1 - t) * t * p1[0] + t * t * p2[0]
        y = (1 - t) ** 2 * p0[1] + 2 * (1 - t) * t * p1[1] + t * t * p2[1]
        pts.append((x, y))
    return pts


def spiral(cx, cy, r0, r1, turns, a0, ccw=True, n=54):
    pts = []
    for i in range(n + 1):
        t = i / n
        ang = a0 + (1 if ccw else -1) * turns * 2.0 * math.pi * t
        r = r0 + (r1 - r0) * t
        pts.append((cx + r * math.cos(ang), cy + r * math.sin(ang)))
    return pts


def stamp_curve(pen: Pen, pts, r0, r1, fill):
    n = len(pts)
    for i in range(n - 1):
        t0 = i / max(n - 1, 1)
        t1 = (i + 1) / max(n - 1, 1)
        x0, y0 = pts[i]
        x1, y1 = pts[i + 1]
        ra = r0 + (r1 - r0) * t0
        rb = r0 + (r1 - r0) * t1
        dist = math.hypot(x1 - x0, y1 - y0)
        steps = max(1, int(math.ceil(dist / max(min(ra, rb) * 0.45, 0.30))))
        for k in range(steps):
            s = k / steps
            pen.circle(x0 + (x1 - x0) * s, y0 + (y1 - y0) * s, ra + (rb - ra) * s, fill)
    pen.circle(pts[-1][0], pts[-1][1], r1, fill)


def draw_rivet(pen: Pen, cx, cy, r):
    pen.circle(cx, cy + 0.9, r + 2.0, (18, 12, 6, 210))          # seat shadow
    pen.circle(cx, cy, r + 1.4, BRASS_OUTLINE)                   # dark outline
    pen.circle(cx, cy, r, BRASS_MID)                             # brass body
    pen.circle(cx - 0.26 * r, cy - 0.30 * r, r * 0.62, BRASS_LIGHT)  # top-left highlight
    pen.circle(cx + 0.32 * r, cy + 0.34 * r, r * 0.40, BRASS_SHADOW)  # bottom-right shade
    pen.circle(cx - 0.34 * r, cy - 0.40 * r, r * 0.24, BRASS_SPEC)    # specular dot


def brass_strap_h(pen: Pen, x0, x1, y0, y1):
    pen.rect(x0, y0, x1, y1, fill=BRASS_OUTLINE)
    pen.rect(x0 + 1.0, y0 + 1.0, x1 - 1.0, y1 - 1.0, fill=BRASS_MID)
    pen.rect(x0 + 2.0, y0 + 2.0, x1 - 2.0, y0 + (y1 - y0) * 0.40, fill=BRASS_LIGHT)
    pen.rect(x0 + 2.0, y1 - (y1 - y0) * 0.34, x1 - 2.0, y1 - 2.0, fill=BRASS_SHADOW)
    pen.line([(x0 + 3.0, (y0 + y1) * 0.5), (x1 - 3.0, (y0 + y1) * 0.5)], fill=(88, 62, 24, 150), width=1.0)


def draw_wave_scroll(pen: Pen, x_start: float, y_mid: float):
    """Carved aged-gold wave scroll along a horizontal bar (final px coords)."""
    crest = bezier((x_start + 16, y_mid + 20), (x_start + 56, y_mid - 26), (x_start + 114, y_mid - 6), 40)
    tail = bezier((x_start + 114, y_mid - 6), (x_start + 140, y_mid + 10), (x_start + 162, y_mid - 4), 20)
    curl = spiral(x_start + 166, y_mid + 4, 22, 5, 1.38, -0.75, ccw=True, n=50)
    lower = bezier((x_start + 38, y_mid + 26), (x_start + 92, y_mid + 10), (x_start + 142, y_mid + 26), 28)
    small_curl = spiral(x_start + 22, y_mid - 6, 10, 3, 1.15, 2.5, ccw=False, n=28)

    def stroke(pts, r0, r1, fill, dx=0.0, dy=0.0, rscale=1.0):
        moved = [(x + dx, y + dy) for x, y in pts]
        stamp_curve(pen, moved, r0 * rscale, r1 * rscale, fill)

    strokes = [
        (crest, 6.6, 3.4),
        (tail, 3.4, 3.0),
        (curl, 5.2, 2.2),
        (lower, 2.6, 1.6),
        (small_curl, 3.4, 1.6),
    ]
    # Soft carved shadow underneath
    for pts, r0, r1 in strokes:
        stroke(pts, r0, r1, (14, 9, 5, 190), dx=1.3, dy=1.8, rscale=1.12)
    # Brass body
    for pts, r0, r1 in strokes:
        stroke(pts, r0, r1, BRASS_MID)
    # Upper-left bevel highlight
    for pts, r0, r1 in strokes:
        stroke(pts, r0, r1, BRASS_LIGHT, dx=-0.5, dy=-0.7, rscale=0.52)
    # Pinpoint specular
    for pts, r0, r1 in strokes[:3]:
        stroke(pts, r0, r1, BRASS_HI, dx=-1.0, dy=-1.2, rscale=0.22)


# ---------------------------------------------------------------------------
# Horizontal frame bar with ornament (supersampled RGBA, height ARM_SS)
# ---------------------------------------------------------------------------

def make_bar(seed: int, with_corner_art: bool) -> Image.Image:
    rng = np.random.default_rng(seed)
    w_ss = BAR_LEN * SS
    wood = make_wood(w_ss, ARM_SS, rng, grain_scale=1.0, brightness=1.0)
    base = apply_bar_profile(wood)

    if not with_corner_art:
        return base

    pen = Pen(base)
    # Brass L-strap running along the outer side of the arm.
    brass_strap_h(pen, 0, 156, 17, 43)

    # Carved wave scroll ornament on the bar.
    scroll_layer = Image.new("RGBA", base.size, (0, 0, 0, 0))
    draw_wave_scroll(Pen(scroll_layer), 166, 40)
    base = Image.alpha_composite(base, scroll_layer)

    pen = Pen(base)
    for rx in (22, 66, 116, 138):
        draw_rivet(pen, rx, 30, 6.2)
    return base


# ---------------------------------------------------------------------------
# Corner piece (512x512 final, arm thickness 80)
# ---------------------------------------------------------------------------

def make_corner(seed: int) -> Image.Image:
    size_ss = CORNER_SIZE * SS
    strip = make_bar(seed + 11, with_corner_art=True)
    arr = np.asarray(strip)

    canvas = Image.new("RGBA", (size_ss, size_ss), (0, 0, 0, 0))
    # Top arm (horizontal, outer edge at top).
    canvas.paste(strip, (0, 0))
    # Left arm: transpose of the horizontal strip (outer edge at left, scroll flows down).
    vertical = Image.fromarray(np.transpose(arr, (1, 0, 2)).copy(), "RGBA")
    canvas.paste(vertical, (0, 0))

    # Corner block with its own bevel, brass plate, rosette and rivets.
    rng = np.random.default_rng(seed + 7)
    block_ss = 112 * SS
    block_wood = make_wood(block_ss, block_ss, rng, grain_scale=0.8, brightness=1.06)
    block_arr = np.asarray(block_wood).astype(np.float32).copy()
    yy, xx = np.mgrid[0:block_ss, 0:block_ss].astype(np.float32)
    xn = xx / (block_ss - 1)
    yn = yy / (block_ss - 1)
    d = np.minimum(np.minimum(xn, 1.0 - xn), np.minimum(yn, 1.0 - yn))
    # Raised outer bevel, recessed panel inside.
    bevel = np.exp(-(((d - 0.055) / 0.05) ** 2))
    block_arr[..., :3] *= 1.0 + 0.38 * bevel[..., None]
    lit = np.clip(1.0 - (xn + yn) * 0.62, 0.0, 1.0)
    block_arr[..., :3] *= 0.72 + 0.52 * lit[..., None]
    inner = smoothstep(0.16, 0.20, d) * (1.0 - smoothstep(0.30, 0.34, d))
    block_arr[..., :3] *= 1.0 - 0.28 * inner[..., None]
    block = Image.fromarray(np.clip(block_arr, 0, 255).astype(np.uint8), "RGBA")
    canvas.paste(block, (0, 0))

    pen = Pen(canvas)
    # Dark edge keyline around the corner block.
    pen.rect(0, 0, 112, 112, fill=None, outline=(14, 9, 6, 235), width=3.0)

    # Brass square plate (bracket) at the corner.
    pen.rect(4, 4, 64, 64, fill=BRASS_OUTLINE)
    pen.rect(6, 6, 62, 62, fill=BRASS_MID)
    pen.rect(8, 8, 60, 26, fill=BRASS_LIGHT)
    pen.rect(8, 48, 60, 60, fill=BRASS_SHADOW)
    pen.rect(12, 12, 56, 56, fill=None, outline=(76, 54, 22, 190), width=1.6)
    pen.rect(16, 16, 52, 52, fill=(126, 90, 38, 255))
    pen.rect(16, 16, 52, 24, fill=(178, 140, 74, 255))
    pen.rect(16, 44, 52, 52, fill=(96, 68, 26, 255))

    # Rosette medallion in the corner plate.
    pen.circle(34, 34, 15.0, BRASS_OUTLINE)
    pen.circle(34, 34, 13.2, BRASS_MID)
    pen.circle(33.2, 33.0, 11.0, BRASS_LIGHT)
    pen.circle(34.6, 35.0, 8.0, BRASS_SHADOW)
    pen.circle(34, 34, 6.0, BRASS_LIGHT)
    pen.circle(34, 34, 3.2, BRASS_SPEC)
    for k in range(8):
        ang = k * math.pi / 4.0 + 0.2
        x0 = 34 + math.cos(ang) * 6.4
        y0 = 34 + math.sin(ang) * 6.4
        x1 = 34 + math.cos(ang) * 11.6
        y1 = 34 + math.sin(ang) * 11.6
        pen.line([(x0, y0), (x1, y1)], fill=(92, 66, 26, 210), width=1.4)

    # Extension straps on the corner block arms.
    brass_strap_h(pen, 64, 112, 20, 42)
    for ry in (20, 42):
        pass
    # Vertical strap segment via transpose coordinates.
    pen.rect(20, 64, 42, 112, fill=BRASS_OUTLINE)
    pen.rect(21, 65, 41, 111, fill=BRASS_MID)
    pen.rect(22, 66, 32, 110, fill=BRASS_LIGHT)
    pen.rect(33, 66, 41, 110, fill=BRASS_SHADOW)
    pen.line([(31.0, 67.0), (31.0, 109.0)], fill=(88, 62, 24, 150), width=1.0)

    # Rivets on the corner plate and arms.
    draw_rivet(pen, 14, 14, 5.6)
    draw_rivet(pen, 54, 14, 5.6)
    draw_rivet(pen, 14, 54, 5.6)
    draw_rivet(pen, 54, 54, 5.6)
    draw_rivet(pen, 84, 31, 5.4)
    draw_rivet(pen, 31, 84, 5.4)
    # Extra rivets along the arm (matching the bar rivets).
    for rx in (108, 138):
        draw_rivet(pen, rx, 30, 6.0)
        draw_rivet(pen, 30, rx, 6.0)

    # Inner-corner brass bracket (small scroll guard where the arms meet).
    pen.rect(72, 72, 118, 90, fill=BRASS_OUTLINE)
    pen.rect(74, 74, 116, 88, fill=BRASS_MID)
    pen.rect(75, 75, 115, 80, fill=BRASS_LIGHT)
    pen.rect(75, 84, 115, 87, fill=BRASS_SHADOW)
    pen.rect(72, 72, 90, 118, fill=BRASS_OUTLINE)
    pen.rect(74, 74, 88, 116, fill=BRASS_MID)
    pen.rect(75, 75, 80, 115, fill=BRASS_LIGHT)
    pen.rect(84, 75, 87, 115, fill=BRASS_SHADOW)
    pen.circle(82, 82, 9.0, BRASS_OUTLINE)
    pen.circle(82, 82, 7.4, BRASS_MID)
    pen.circle(81.4, 81.4, 5.6, BRASS_LIGHT)
    pen.circle(82, 82, 2.8, BRASS_SPEC)
    inner_curl = spiral(108, 108, 12, 3, 1.3, 3.4, ccw=False, n=32)
    shadow_curl = [(x + 1.0, y + 1.4) for x, y in inner_curl]
    stamp_curve(pen, shadow_curl, 3.6, 1.4, (14, 9, 5, 190))
    stamp_curve(pen, inner_curl, 3.2, 1.2, BRASS_MID)
    stamp_curve(pen, [(x - 0.4, y - 0.6) for x, y in inner_curl], 1.6, 0.6, BRASS_LIGHT)

    # Soft inner-edge falloff (darkening within the wood, never outside the frame).
    canvas_arr = np.asarray(canvas).astype(np.float32).copy()
    yy, xx = np.mgrid[0:size_ss, 0:size_ss].astype(np.float32)
    in_h_arm = (yy < ARM_SS) & (xx >= 100 * SS)
    in_v_arm = (xx < ARM_SS) & (yy >= 100 * SS)
    h_edge = np.clip(1.0 - (ARM_SS - yy) / (10.0 * SS), 0.0, 1.0) * in_h_arm
    v_edge = np.clip(1.0 - (ARM_SS - xx) / (10.0 * SS), 0.0, 1.0) * in_v_arm
    edge_dark = np.clip(np.maximum(h_edge, v_edge), 0.0, 1.0)
    canvas_arr[..., :3] *= 1.0 - 0.55 * (edge_dark ** 1.4)[..., None]
    canvas = Image.fromarray(np.clip(canvas_arr, 0, 255).astype(np.uint8), "RGBA")

    return canvas.resize((CORNER_SIZE, CORNER_SIZE), Image.LANCZOS)


# ---------------------------------------------------------------------------
# Compass-star medallion (512x512 final)
# ---------------------------------------------------------------------------

def make_medallion(seed: int) -> Image.Image:
    rng = np.random.default_rng(seed)
    size = MEDALLION_SIZE * SS
    canvas = Image.new("RGBA", (size, size), (0, 0, 0, 0))
    pen = Pen(canvas)
    c = MEDALLION_SIZE / 2.0

    # Soft drop shadow rings behind the disc.
    for i, a in enumerate((34, 58, 86)):
        pen.circle(c, c + 4.0, 236 - i, (0, 0, 0, a))

    # Outer aged-brass rim with bevel.
    pen.circle(c, c, 234, BRASS_OUTLINE)
    pen.circle(c, c, 230, BRASS_MID)
    pen.circle(c - 1.6, c - 2.0, 226, BRASS_LIGHT)
    pen.circle(c, c, 218, BRASS_MID)
    pen.circle(c + 1.0, c + 1.6, 213, BRASS_SHADOW)
    pen.circle(c, c, 207, BRASS_OUTLINE)
    # Dark wood inner disc (radial carved rings).
    pen.circle(c, c, 203, (38, 28, 23, 255))
    pen.circle(c - 2, c - 3, 196, (30, 22, 18, 255))
    pen.circle(c, c, 188, (44, 33, 27, 255))
    pen.circle(c, c, 184, (34, 25, 21, 255))

    # Inner thin gold ring.
    pen.circle(c, c, 180, BRASS_OUTLINE)
    pen.circle(c, c, 177, BRASS_MID)
    pen.circle(c - 0.8, c - 1.0, 174, BRASS_LIGHT)
    pen.circle(c, c, 170, BRASS_MID)
    pen.circle(c, c, 166, (32, 24, 20, 255))

    # Rivets around the outer rim.
    for k in range(8):
        ang = k * math.pi / 4.0 + math.pi / 8.0
        rx = c + math.cos(ang) * 221
        ry = c + math.sin(ang) * 221
        draw_rivet(pen, rx, ry, 7.2)

    # Compass star: 4 diagonal (shorter) then 4 cardinal (longer) two-tone facets.
    def star_point(angle, length, half_width, base_r=20.0):
        d = (math.cos(angle), math.sin(angle))
        p = (-math.sin(angle), math.cos(angle))
        tip = (c + d[0] * length, c + d[1] * length)
        base_c = (c + d[0] * base_r, c + d[1] * base_r)
        left = (c + d[0] * (base_r + 2) + p[0] * half_width, c + d[1] * (base_r + 2) + p[1] * half_width)
        right = (c + d[0] * (base_r + 4) - p[0] * half_width, c + d[1] * (base_r + 4) - p[1] * half_width)
        edge = (c + d[0] * (length * 0.30), c + d[1] * (length * 0.30))
        # Left facet lit, right facet shaded.
        pen.polygon([tip, left, base_c, edge], (30, 21, 10, 255))
        pen.polygon([tip, left, base_c, edge], (188, 150, 82, 255))
        pen.polygon([tip, edge, base_c, right], (30, 21, 10, 255))
        pen.polygon([tip, edge, base_c, right], (136, 98, 42, 255))
        # Bright centre ridge.
        pen.line([tip, base_c], fill=(224, 190, 122, 255), width=2.2)
        pen.polygon([(c + d[0] * (length * 0.30) - 1.2, c + d[1] * (length * 0.30)),
                     (tip[0], tip[1]),
                     (c + d[0] * (length * 0.30) + 1.2, c + d[1] * (length * 0.30))],
                    fill=(232, 202, 138, 255))

    for k in range(4):
        ang = math.pi / 4.0 + k * math.pi / 2.0
        star_point(ang, 116, 19)
    for k in range(4):
        ang = k * math.pi / 2.0
        star_point(ang, 166, 26)

    # Small wave curls engraved in the four diagonal quadrants of the wood disc.
    for k in range(4):
        ang = math.pi / 4.0 + k * math.pi / 2.0
        base_x = c + math.cos(ang) * 150
        base_y = c + math.sin(ang) * 150
        pts = spiral(base_x, base_y, 15, 3.5, 1.25, ang + 2.2, ccw=(k % 2 == 0), n=34)
        stamp_curve(pen, [(x + 1.0, y + 1.4) for x, y in pts], 3.4, 1.4, (14, 9, 5, 200))
        stamp_curve(pen, pts, 3.0, 1.2, BRASS_MID)
        stamp_curve(pen, [(x - 0.4, y - 0.6) for x, y in pts], 1.5, 0.6, BRASS_LIGHT)

    # Centre boss.
    pen.circle(c, c, 38, (24, 16, 9, 255))
    pen.circle(c, c, 35, BRASS_MID)
    pen.circle(c - 1.0, c - 1.4, 32, BRASS_LIGHT)
    pen.circle(c, c, 27, BRASS_MID)
    pen.circle(c, c, 23, (44, 33, 26, 255))
    pen.circle(c, c, 17, BRASS_OUTLINE)
    pen.circle(c, c, 15, BRASS_MID)
    pen.circle(c - 0.8, c - 1.2, 12, BRASS_LIGHT)
    pen.circle(c, c, 7.5, (44, 33, 26, 255))
    pen.circle(c, c, 4.6, BRASS_SPEC)

    return canvas.resize((MEDALLION_SIZE, MEDALLION_SIZE), Image.LANCZOS)


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--seed", type=int, default=20261222)
    parser.add_argument("--out-dir", type=Path, default=DEFAULT_OUT_DIR)
    args = parser.parse_args()
    args.out_dir.mkdir(parents=True, exist_ok=True)

    corner_tl = make_corner(args.seed)
    corner_tr = corner_tl.transpose(Image.FLIP_LEFT_RIGHT)
    corner_bl = corner_tl.transpose(Image.FLIP_TOP_BOTTOM)
    corner_br = corner_tl.transpose(Image.ROTATE_180)

    bar_h = make_bar(args.seed + 31, with_corner_art=False)
    bar_h_small = bar_h.resize((BAR_LEN, ARM), Image.LANCZOS)
    bar_top = bar_h_small
    bar_bottom = bar_h_small.transpose(Image.FLIP_TOP_BOTTOM)
    bar_left = bar_h_small.transpose(Image.TRANSPOSE)
    bar_right = bar_left.transpose(Image.FLIP_LEFT_RIGHT)

    medallion = make_medallion(args.seed + 53)

    outputs = {
        "UIBorder_Corner_TL.png": corner_tl,
        "UIBorder_Corner_TR.png": corner_tr,
        "UIBorder_Corner_BL.png": corner_bl,
        "UIBorder_Corner_BR.png": corner_br,
        "UIBorder_Bar_Top.png": bar_top,
        "UIBorder_Bar_Bottom.png": bar_bottom,
        "UIBorder_Bar_Left.png": bar_left,
        "UIBorder_Bar_Right.png": bar_right,
        "UIBorder_Medallion.png": medallion,
    }
    for name, image in outputs.items():
        path = args.out_dir / name
        image.save(path, format="PNG", optimize=True)
        print(f"wrote {path.relative_to(ROOT)} ({image.size[0]}x{image.size[1]} {image.mode}, {path.stat().st_size / 1024:.0f} KB)")


if __name__ == "__main__":
    main()
