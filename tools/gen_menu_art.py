#!/usr/bin/env python3
"""Tempest Tide menu art generator.

Original procedural 2D art for the TEMPEST TIDE loading/title experience.
All artwork is generated from code and the bundled SIL OFL fonts; nothing is
traced or copied from any commercial game.

Usage:
    python tools/gen_menu_art.py [--only key1,key2,...]

Outputs live in assets/menu/. The manifest _asset_ids_menu.json is written by
tools/upload_menu_assets.py after Open Cloud upload.
"""
from __future__ import annotations

import argparse
import json
import math
import os
import sys
import time
from pathlib import Path

import cv2
import numpy as np
from PIL import Image, ImageChops, ImageDraw, ImageFilter, ImageFont

ROOT = Path(__file__).resolve().parent.parent
OUT = ROOT / "assets" / "menu"
FONTS = OUT / "fonts"

# ----------------------------------------------------------------------------
# Fixed palette tokens (strict brief palette)
# ----------------------------------------------------------------------------
PAL = {
    "midnight": (0x07, 0x1A, 0x20),
    "deep_teal": (0x10, 0x2B, 0x31),
    "dark_wood": (0x24, 0x1B, 0x18),
    "secondary_wood": (0x49, 0x33, 0x29),
    "parchment_shadow": (0x8F, 0x7C, 0x5B),
    "parchment_base": (0xD8, 0xC8, 0xA4),
    "parchment_highlight": (0xE7, 0xD9, 0xB9),
    "main_ink": (0x29, 0x22, 0x1B),
    "muted_ink": (0x5B, 0x4C, 0x38),
    "aged_gold": (0x9A, 0x70, 0x2F),
    "light_gold": (0xD6, 0xB3, 0x6C),
    "warm_amber": (0xC8, 0x78, 0x3E),
    "moon_teal": (0x66, 0x8B, 0x95),
}


WHITE_CREAM = np.array([1.0, 0.985, 0.935], dtype=np.float32)
WHITE_WARM = np.array([1.0, 0.965, 0.895], dtype=np.float32)
WHITE_PARCH = np.array([1.0, 0.94, 0.84], dtype=np.float32)


def P(name: str) -> np.ndarray:
    """Palette token as normalized 0..1 float RGB (all compositing is 0..1)."""
    return np.array(PAL[name], dtype=np.float32) / 255.0


def mix(a, b, t) -> np.ndarray:
    a = np.asarray(a, np.float32)
    b = np.asarray(b, np.float32)
    t = np.asarray(t, np.float32)
    if t.ndim == 2 and (a.ndim == 3 or a.ndim == 1):
        t = t[..., None]
    return a * (1.0 - t) + b * t


def clip01(x):
    return np.clip(x, 0.0, 1.0)


def smoothstep(e0, e1, x):
    t = clip01((x - e0) / (e1 - e0 + 1e-9))
    return t * t * (3.0 - 2.0 * t)


# ----------------------------------------------------------------------------
# Fonts
# ----------------------------------------------------------------------------
_FONT_CACHE: dict[tuple[str, int, str | None], ImageFont.FreeTypeFont] = {}


def font(name: str, size: int, weight: str | None = None) -> ImageFont.FreeTypeFont:
    key = (name, size, weight)
    if key not in _FONT_CACHE:
        f = ImageFont.truetype(str(FONTS / f"{name}.ttf"), size)
        if weight:
            try:
                f.set_variation_by_name(weight)
            except Exception:
                pass
        _FONT_CACHE[key] = f
    return _FONT_CACHE[key]


# ----------------------------------------------------------------------------
# Noise / raster helpers
# ----------------------------------------------------------------------------
def fbm(w: int, h: int, seed: int, base: tuple[int, int] = (4, 3), octaves: int = 5,
        persistence: float = 0.52, lacunarity: float = 2.0) -> np.ndarray:
    """Smooth multi-octave value noise in [0,1]."""
    rng = np.random.default_rng(seed)
    total = np.zeros((h, w), np.float32)
    amp = 1.0
    norm = 0.0
    gw, gh = base
    for _ in range(octaves):
        grid = rng.random((max(2, gh), max(2, gw)), dtype=np.float32)
        img = Image.fromarray(grid, mode="F").resize((w, h), Image.Resampling.BICUBIC)
        total += np.asarray(img, np.float32) * amp
        norm += amp
        amp *= persistence
        gw = int(math.ceil(gw * lacunarity))
        gh = int(math.ceil(gh * lacunarity))
    out = total / norm
    return (out - out.min()) / (out.max() - out.min() + 1e-9)


def blur_mask(a: np.ndarray, radius: float) -> np.ndarray:
    if radius <= 0:
        return a.astype(np.float32)
    return cv2.GaussianBlur(a.astype(np.float32), (0, 0), sigmaX=radius, sigmaY=radius,
                            borderType=cv2.BORDER_CONSTANT)


def shift2d(a: np.ndarray, dx: int, dy: int) -> np.ndarray:
    dx, dy = int(round(dx)), int(round(dy))
    out = np.zeros_like(a)
    h, w = a.shape[:2]
    xs0, xs1 = max(0, -dx), min(w, w - dx)
    ys0, ys1 = max(0, -dy), min(h, h - dy)
    xd0, yd0 = xs0 + dx, ys0 + dy
    out[yd0:yd0 + (ys1 - ys0), xd0:xd0 + (xs1 - xs0)] = a[ys0:ys1, xs0:xs1]
    return out


_KERNEL_CACHE: dict[int, np.ndarray] = {}


def dilate_mask(a: np.ndarray, r: float) -> np.ndarray:
    """Round disk dilation (cv2, fast) for crisp outlines."""
    if r <= 0:
        return a.astype(np.float32)
    ri = int(math.ceil(r))
    k = _KERNEL_CACHE.get(ri)
    if k is None:
        k = cv2.getStructuringElement(cv2.MORPH_ELLIPSE, (2 * ri + 1, 2 * ri + 1))
        _KERNEL_CACHE[ri] = k
    out = cv2.dilate(a.astype(np.float32), k)
    if r > ri:  # fractional remainder handled by gentle blur
        out = blur_mask(out, (r - ri) * 0.9)
    return clip01(out)


def erode_mask(a: np.ndarray, r: float) -> np.ndarray:
    return 1.0 - dilate_mask(1.0 - a, r)


def over(premul: np.ndarray, alpha: np.ndarray, rgb, a) -> tuple[np.ndarray, np.ndarray]:
    """Alpha-over a premultiplied 0..1 float canvas (in-place on premul)."""
    a = np.clip(np.asarray(a, np.float32), 0.0, 1.0)
    rgb = np.asarray(rgb, np.float32)
    a3 = a[..., None]
    inv = 1.0 - a3
    premul *= inv
    premul += rgb * a3
    alpha = a + alpha * (1.0 - a)
    return premul, alpha


def premul_to_image(premul: np.ndarray, alpha: np.ndarray) -> Image.Image:
    rgb = premul / np.maximum(alpha[..., None], 1e-6)
    rgba = np.dstack([clip01(rgb) * 255.0 + 0.5, clip01(alpha) * 255.0 + 0.5]).astype(np.uint8)
    return Image.fromarray(rgba, mode="RGBA")


def save_png(img: Image.Image, name: str, optimize: bool = True) -> Path:
    path = OUT / name
    img.save(path, "PNG", optimize=optimize, compress_level=9)
    return path


def vgradient(h: int, w: int, stops: list[tuple[float, tuple[float, float, float]]]) -> np.ndarray:
    """Vertical gradient; stops are (position 0..1, rgb)."""
    ys = np.linspace(0.0, 1.0, h, dtype=np.float32)
    out = np.zeros((h, 3), np.float32)
    pos = [s[0] for s in stops]
    cols = [np.asarray(s[1], np.float32) for s in stops]
    for c in range(3):
        out[:, c] = np.interp(ys, pos, [col[c] for col in cols])
    return np.broadcast_to(out[:, None, :], (h, w, 3)).copy()


def band_vgradient(h: int, w: int, y0: float, y1: float,
                   stops: list[tuple[float, tuple[float, float, float]]]) -> np.ndarray:
    """Vertical gradient mapped onto a horizontal band [y0, y1]."""
    ys = clip01((np.arange(h, dtype=np.float32) - y0) / (y1 - y0))
    out = np.zeros((h, 3), np.float32)
    pos = [s_[0] for s_ in stops]
    cols = [np.asarray(s_[1], np.float32) for s_ in stops]
    for c in range(3):
        out[:, c] = np.interp(ys, pos, [col[c] for col in cols])
    return np.broadcast_to(out[:, None, :], (h, w, 3)).copy()


def rgradient(h: int, w: int, cx: float, cy: float, rx: float, ry: float,
              stops: list[tuple[float, tuple[float, float, float]]]) -> np.ndarray:
    yy, xx = np.mgrid[0:h, 0:w].astype(np.float32)
    t = np.sqrt(((xx - cx) / rx) ** 2 + ((yy - cy) / ry) ** 2)
    t = clip01(t)
    pos = [s[0] for s in stops]
    cols = [np.asarray(s[1], np.float32) for s in stops]
    out = np.zeros((h, w, 3), np.float32)
    for c in range(3):
        out[..., c] = np.interp(t, pos, [col[c] for col in cols])
    return out


def bevel_light(mask: np.ndarray, hi_rgb, lo_rgb, hi_amt=0.35, lo_amt=0.45,
                shift=(3, 4), blur=1.6, interior_only=True) -> tuple[np.ndarray, np.ndarray]:
    """Return (highlight_mask, shadow_mask) for an embossed edge from a mask."""
    mb = blur_mask(mask, blur)
    hi = clip01(mask - shift2d(mb, shift[0], shift[1])) * 1.6
    lo = clip01(mask - shift2d(mb, -shift[0], -shift[1])) * 1.6
    if interior_only:
        hi *= mask
        lo *= mask
    return clip01(hi) * hi_amt, clip01(lo) * lo_amt


# ----------------------------------------------------------------------------
# Vector drawing helpers (rendered supersampled then downsampled)
# ----------------------------------------------------------------------------
def _finish_mask(arr: np.ndarray, w: int, h: int) -> np.ndarray:
    if arr.shape[1] != w or arr.shape[0] != h:
        arr = cv2.resize(arr, (w, h), interpolation=cv2.INTER_AREA)
    return arr.astype(np.float32) / 255.0


def mask_polygon(w: int, h: int, pts, ss: int = 2, existing: np.ndarray | None = None) -> np.ndarray:
    arr = np.zeros((h * ss, w * ss), np.uint8)
    p = np.round(np.asarray(pts, np.float32) * ss * 16.0).astype(np.int32)  # 4-bit subpixel
    cv2.fillPoly(arr, [p], 255, lineType=cv2.LINE_AA, shift=4)
    m = _finish_mask(arr, w, h)
    return m if existing is None else np.maximum(existing, m)


def mask_ellipse(w: int, h: int, cx: float, cy: float, rx: float, ry: float | None = None,
                 ss: int = 2, existing: np.ndarray | None = None) -> np.ndarray:
    ry = rx if ry is None else ry
    arr = np.zeros((h * ss, w * ss), np.uint8)
    cv2.ellipse(arr, (int(round(cx * ss * 16)), int(round(cy * ss * 16))),
                (int(round(rx * ss * 16)), int(round(ry * ss * 16))), 0, 0, 360, 255, -1,
                lineType=cv2.LINE_AA, shift=4)
    m = _finish_mask(arr, w, h)
    return m if existing is None else np.maximum(existing, m)


def mask_ring(w: int, h: int, cx: float, cy: float, r_out: float, r_in: float, ss: int = 2,
              existing: np.ndarray | None = None) -> np.ndarray:
    outer = mask_ellipse(w, h, cx, cy, r_out, r_out, ss)
    inner = mask_ellipse(w, h, cx, cy, r_in, r_in, ss)
    m = clip01(outer - inner)
    return m if existing is None else np.maximum(existing, m)


def mask_line_pts(w: int, h: int, pts, width: float, ss: int = 2, cap: str = "round",
                  existing: np.ndarray | None = None) -> np.ndarray:
    arr = np.zeros((h * ss, w * ss), np.uint8)
    sp = np.round(np.asarray(pts, np.float32) * ss * 16.0).astype(np.int32)
    th = max(1, int(round(width * ss)))
    if len(sp) >= 2:
        cv2.polylines(arr, [sp], False, 255, th, lineType=cv2.LINE_AA, shift=4)
    if cap == "round":
        for x, y in sp:
            cv2.circle(arr, (int(x), int(y)), max(1, th // 2), 255, -1, lineType=cv2.LINE_AA, shift=4)
    m = _finish_mask(arr, w, h)
    return m if existing is None else np.maximum(existing, m)


def mask_arc(w: int, h: int, cx: float, cy: float, r: float, a0: float, a1: float,
             width: float, ss: int = 2, steps: int | None = None,
             existing: np.ndarray | None = None) -> np.ndarray:
    n = steps or max(12, int(abs(a1 - a0) * r / 2.0) + 8)
    ang = np.linspace(math.radians(a0), math.radians(a1), n)
    pts = [(cx + r * math.cos(a), cy + r * math.sin(a)) for a in ang]
    return mask_line_pts(w, h, pts, width, ss, existing=existing)


def catmull_rom(points, samples_per_seg: int = 28) -> np.ndarray:
    P_ = np.asarray(points, np.float32)
    if len(P_) < 2:
        return P_
    ext = np.vstack([P_[0] * 2 - P_[1], P_, P_[-1] * 2 - P_[-2]])
    out = []
    for i in range(1, len(ext) - 2):
        p0, p1, p2, p3 = ext[i - 1], ext[i], ext[i + 1], ext[i + 2]
        t = np.linspace(0, 1, samples_per_seg, endpoint=False, dtype=np.float32)[:, None]
        t2, t3 = t * t, t * t * t
        pt = 0.5 * ((2 * p1) + (-p0 + p2) * t + (2 * p0 - 5 * p1 + 4 * p2 - p3) * t2 +
                    (-p0 + 3 * p1 - 3 * p2 + p3) * t3)
        out.append(pt)
    out.append(P_[-1][None, :])
    return np.vstack(out)


def mask_variable_stroke(w: int, h: int, pts: np.ndarray, radii: np.ndarray, ss: int = 2,
                         existing: np.ndarray | None = None) -> np.ndarray:
    """Stamp discs along pts with per-point radii (both in final pixels)."""
    arr = np.zeros((h * ss, w * ss), np.uint8)
    pts = np.asarray(pts, np.float32)
    radii = np.asarray(radii, np.float32)
    if len(radii) == 1:
        radii = np.full(len(pts), radii[0], np.float32)
    for (x, y), r in zip(pts, radii):
        if r <= 0.04:
            continue
        cv2.circle(arr, (int(round(x * ss * 16)), int(round(y * ss * 16))),
                   max(1, int(round(r * ss * 16))), 255, -1, lineType=cv2.LINE_AA, shift=4)
    m = _finish_mask(arr, w, h)
    return m if existing is None else np.maximum(existing, m)


def polygon_star_points(cx: float, cy: float, n: int, r_tip: float, r_inner: float,
                        rot: float = -math.pi / 2) -> list[tuple[float, float]]:
    pts = []
    for i in range(n * 2):
        r = r_tip if i % 2 == 0 else r_inner
        a = rot + i * math.pi / n
        pts.append((cx + r * math.cos(a), cy + r * math.sin(a)))
    return pts


def rounded_rect_mask(w: int, h: int, x0: float, y0: float, x1: float, y1: float,
                      radius: float, ss: int = 2, existing: np.ndarray | None = None) -> np.ndarray:
    im = Image.new('L', (w * ss, h * ss), 0); d = ImageDraw.Draw(im)
    d.rounded_rectangle([x0 * ss, y0 * ss, x1 * ss, y1 * ss], radius=radius * ss, fill=255)
    m = _finish_mask(np.asarray(im, np.float32), w, h)
    return m if existing is None else np.maximum(existing, m)


def add_grain(rgb: np.ndarray, seed: int, amount: float = 0.025, coarse: float = 0.0) -> np.ndarray:
    rng = np.random.default_rng(seed)
    h, w = rgb.shape[:2]
    fine = rng.normal(0.0, 1.0, (h, w)).astype(np.float32)
    n = fine
    if coarse > 0:
        n = n * (1 - coarse) + (fbm(w, h, seed + 11, base=(40, 24), octaves=4) - 0.5) * 2.4 * coarse
    if rgb.ndim == 2:
        return rgb + n * amount
    return rgb + n[..., None] * amount


def drop_shadow_alpha(mask: np.ndarray, offset=(4, 7), blur=8.0, opacity=0.5) -> np.ndarray:
    return blur_mask(shift2d(mask, offset[0], offset[1]), blur) * opacity


# ============================================================================
# 1. TEMPEST TIDE illustrated wordmark
# ============================================================================
def _spiral_pts(cx, cy, r0, r1, a0, a1, n=70):
    a = np.linspace(a0, a1, n)
    r = np.linspace(r0, r1, n)
    return np.stack([cx + r * np.cos(a), cy + r * np.sin(a)], axis=1)


def _draw_T_with_scrolls(w, h, cx, cap_top, cap_bot, half_w, ss=2, overshoot=58.0):
    """Custom elongated T crossbar with upturned wave-crest terminals."""
    yb = cap_top + 19.0
    xl, xr = cx - half_w - overshoot, cx + half_w + overshoot
    u = np.linspace(0.0, 1.0, 260)
    xs = xl + (xr - xl) * u
    flick_l = smoothstep(0.26, 0.0, u) ** 1.35
    flick_r = smoothstep(0.74, 1.0, u) ** 1.35
    ys = yb - 16.0 * (flick_l + flick_r) + 2.4 * np.sin(u * math.pi * 2.0) * np.sin(u * math.pi)
    rad = 1.25 + 18.6 * np.sin(np.pi * u) ** 0.30
    return mask_variable_stroke(w, h, np.stack([xs, ys], 1), rad, ss=ss)


def _compass_star_masks(w, h, cx, cy, R, short_ratio=0.64, inner_r=0.24, ss=2):
    """Engraved 8-point compass star masks: (all, light_facets, dark_facets)."""
    valleys = []
    tips = []
    for k in range(8):
        ang = -math.pi / 2 + k * math.pi / 4
        tip_r = R if k % 2 == 0 else R * short_ratio
        tips.append((cx + tip_r * math.cos(ang), cy + tip_r * math.sin(ang), ang, tip_r))
        va = ang + math.pi / 8
        vr = R * inner_r
        valleys.append((cx + vr * math.cos(va), cy + vr * math.sin(va)))
    # tip k sits between valley k-1 and valley k
    all_m = np.zeros((h, w), np.float32)
    light_m = np.zeros((h, w), np.float32)
    dark_m = np.zeros((h, w), np.float32)
    for k in range(8):
        tx, ty, ang, tip_r = tips[k]
        v_prev = valleys[(k - 1) % 8]
        v_next = valleys[k]
        # two facets per tip
        tri_light = [(cx, cy), (tx, ty), v_next]
        tri_dark = [(cx, cy), v_prev, (tx, ty)]
        ml = mask_polygon(w, h, tri_light, ss)
        md = mask_polygon(w, h, tri_dark, ss)
        light_m = np.maximum(light_m, ml)
        dark_m = np.maximum(dark_m, md)
        all_m = np.maximum(all_m, np.maximum(ml, md))
    return all_m, clip01(light_m - dark_m), clip01(dark_m - light_m)


def make_logo():
    t0 = time.time()
    # Layout is computed on a generously sized transparent canvas then trimmed.
    W, H = 3600, 920
    SIZE = 404
    TRACK = 10.0
    GAP = 296.0
    BASELINE = 656.0
    f = font("Cinzel", SIZE, "Bold")
    cap_top = BASELINE - 291.0  # Cinzel cap height for this size
    words = ["TEMPEST", "TIDE"]

    def word_width(word: str) -> float:
        return sum(f.getlength(ch) for ch in word) + TRACK * (len(word) - 1)

    w1, w2 = word_width(words[0]), word_width(words[1])
    total_w = w1 + GAP + w2
    x_start = (W - total_w) / 2.0
    star_cx = x_start + w1 + GAP / 2.0
    star_cy = cap_top + 146.0

    glyph_boxes: dict[str, list[tuple]] = {}
    for wi, word in enumerate(words):
        x = x_start if wi == 0 else x_start + w1 + GAP
        boxes = []
        for ch in word:
            bb = f.getbbox(ch, anchor="ls")
            boxes.append((ch, x, x + bb[0], x + bb[2], bb[1], bb[3]))
            x += f.getlength(ch) + TRACK
        glyph_boxes[word] = boxes

    # Letters: every glyph except the two T's; the T's are rebuilt with custom wave bars.
    letters = np.zeros((H, W), np.float32)
    yy_full = np.arange(H, dtype=np.float32)[:, None]
    xx_full = np.arange(W, dtype=np.float32)[None, :]
    for word in words:
        for (ch, x_draw, gx0, gx1, gy0, gy1) in glyph_boxes[word]:
            gim = Image.new("L", (W, H), 0)
            ImageDraw.Draw(gim).text((x_draw, BASELINE), ch, font=f, fill=255, anchor="ls")
            ga = np.asarray(gim, np.float32) / 255.0
            if ch == "T":
                # keep only the central stem above the custom bar, and the full stem below it
                cx_g = (gx0 + gx1) / 2.0
                keep = ((yy_full >= cap_top + 44.0) | (np.abs(xx_full - cx_g) <= 35.0)).astype(np.float32)
                ga *= keep
            letters = np.maximum(letters, ga)

    custom_T = np.zeros((H, W), np.float32)
    for word in words:
        for (ch, x_draw, gx0, gx1, gy0, gy1) in glyph_boxes[word]:
            if ch != "T":
                continue
            cx = (gx0 + gx1) / 2.0
            half_w = (gx1 - gx0) / 2.0 + 4.0
            m = _draw_T_with_scrolls(W, H, cx, cap_top, BASELINE, half_w, ss=2)
            custom_T = np.maximum(custom_T, m)

    ivory_mask = np.maximum(letters, custom_T)

    # Compass star separator (gold/ivory faceted) placed in the word gap.
    star_R = 122.0
    star_all, star_light, star_dark = _compass_star_masks(W, H, star_cx, star_cy, star_R,
                                                         short_ratio=0.64, inner_r=0.305, ss=2)

    # Storm-wave undercurrent swash linking both words (tapered brass ribbon).
    word_l = x_start
    word_r = x_start + total_w
    xs = np.linspace(word_l - 76.0, word_r + 92.0, 460)
    u = (xs - xs[0]) / (xs[-1] - xs[0])
    yb = BASELINE + 60.0 + 22.0 * np.sin(u * 2 * math.pi * 1.45 - 0.65) - 16.0 * u
    thick = 23.0 * np.sin(clip01(u * 1.04) * math.pi) ** 0.52 * (0.62 + 0.38 * np.sin(u * math.pi) ** 0.3)
    thick = np.maximum(thick, 0.9)
    swash = mask_variable_stroke(W, H, np.stack([xs, yb], 1), thick / 2.0, ss=2)
    # rolling curl at the right end
    xe, ye = float(xs[-1]), float(yb[-1])
    Cx, Cy = xe - 4.0, ye - 36.0
    r0 = math.hypot(xe - Cx, ye - Cy)
    a0 = math.atan2(ye - Cy, xe - Cx)
    curl = _spiral_pts(Cx, Cy, r0, 5.0, a0, a0 + 1.12 * 2 * math.pi, n=90)
    tt = np.linspace(0, 1, len(curl))
    curl_rad = np.maximum(12.5 * (1 - 0.86 * tt), 1.2)
    swash = np.maximum(swash, mask_variable_stroke(W, H, curl, curl_rad, ss=2))
    # small entry flick on the far left
    CxL, CyL = float(xs[0]) + 2.0, float(yb[0]) - 30.0
    r0L = math.hypot(xs[0] - CxL, yb[0] - CyL)
    a0L = math.atan2(yb[0] - CyL, xs[0] - CxL)
    curlL = _spiral_pts(CxL, CyL, r0L, 5.0, a0L, a0L - 0.95 * 2 * math.pi, n=70)
    ttL = np.linspace(0, 1, len(curlL))
    swash = np.maximum(swash, mask_variable_stroke(W, H, curlL, np.maximum(8.5 * (1 - 0.8 * ttL), 1.1), ss=2))
    # secondary hairline echo under the swash
    xs2 = np.linspace(word_l - 16.0, word_r - 86.0, 260)
    u2 = (xs2 - xs2[0]) / (xs2[-1] - xs2[0])
    y2 = BASELINE + 92.0 + 11.0 * np.sin(u2 * 2 * math.pi * 1.45 - 0.65) - 12.0 * u2
    hair = mask_variable_stroke(W, H, np.stack([xs2, y2], 1), np.full(len(xs2), 2.0), ss=2)

    # Brass rivets at the centre of each custom T crossbar.
    rivets = np.zeros((H, W), np.float32)
    for word in words:
        for (ch, x_draw, gx0, gx1, gy0, gy1) in glyph_boxes[word]:
            if ch != "T":
                continue
            rcx = (gx0 + gx1) / 2.0
            rivets = np.maximum(rivets, mask_polygon(W, H, [
                (rcx, cap_top + 19 - 15), (rcx + 12, cap_top + 19),
                (rcx, cap_top + 19 + 15), (rcx - 12, cap_top + 19)], ss=2))

    # ---------------- Materials / compositing ----------------
    premul = np.zeros((H, W, 3), np.float32)
    alpha = np.zeros((H, W), np.float32)
    ink = P("main_ink")
    ink_deep = mix(P("dark_wood"), P("main_ink"), 0.35)

    # 1) Soft contact shadow (letters + swash share the chunky keyline; star is finer)
    union_sil = np.maximum(ivory_mask, swash)
    sh = drop_shadow_alpha(union_sil, offset=(6, 11), blur=11.0, opacity=0.46)
    premul, alpha = over(premul, alpha, ink_deep, sh)
    sh_star = drop_shadow_alpha(star_all, offset=(5, 9), blur=9.0, opacity=0.42)
    premul, alpha = over(premul, alpha, ink_deep, sh_star)

    # 2) Outer dark ink keyline around the wordmark and swash
    sil_dil = dilate_mask(clip01(union_sil), 12.0)
    premul, alpha = over(premul, alpha, ink, blur_mask(sil_dil, 0.55))

    # 3) Hairline echo under swash (ink, subtle)
    premul, alpha = over(premul, alpha, ink, blur_mask(hair, 0.35) * 0.55)

    # 4) Brass outer rim for lettering + custom T scrolls
    ivory_dil = dilate_mask(ivory_mask, 7.0)
    rim_grad = rgradient(H, W, W * 0.42, H * 0.20, W * 0.72, H * 0.85,
                         [(0.0, mix(P("light_gold"), WHITE_WARM, 0.22)), (0.35, P("light_gold")),
                          (0.78, P("aged_gold")), (1.0, mix(P("aged_gold"), P("dark_wood"), 0.35))])
    premul, alpha = over(premul, alpha, rim_grad, blur_mask(ivory_dil, 0.45))

    # 5) Brass swash ribbon
    swash_fill = band_vgradient(H, W, cap_top + 150, BASELINE + 130, [
        (0.0, mix(P("light_gold"), WHITE_WARM, 0.30)), (0.35, P("light_gold")),
        (0.72, P("aged_gold")), (1.0, mix(P("aged_gold"), P("dark_wood"), 0.32))])
    hi_m, lo_m = bevel_light(swash, None, None, hi_amt=0.55, lo_amt=0.55, shift=(2, 3), blur=1.1)
    swash_rgb = clip01(swash_fill * (1.0 + hi_m[..., None] * 0.45) * (1.0 - lo_m[..., None] * 0.5))
    premul, alpha = over(premul, alpha, swash_rgb, blur_mask(swash, 0.3))

    # Compass star: finer ink keyline, gold/ivory faceted, ink separator line & boss.
    premul, alpha = over(premul, alpha, ink, blur_mask(dilate_mask(star_all, 8.5), 0.5))
    star_light_rgb = band_vgradient(H, W, star_cy - star_R, star_cy + star_R, [
        (0.0, mix(P("parchment_highlight"), WHITE_CREAM, 0.32)),
        (0.45, P("parchment_highlight")),
        (0.78, P("light_gold")),
        (1.0, mix(P("light_gold"), P("aged_gold"), 0.30))])
    star_dark_rgb = band_vgradient(H, W, star_cy - star_R, star_cy + star_R, [
        (0.0, P("light_gold")), (0.42, P("aged_gold")),
        (0.80, mix(P("aged_gold"), P("warm_amber"), 0.15)),
        (1.0, mix(P("aged_gold"), P("dark_wood"), 0.36))])
    s_l_in = erode_mask(star_light, 2.6) * star_light
    s_d_in = erode_mask(star_dark, 2.6) * star_dark
    premul, alpha = over(premul, alpha, star_light_rgb, s_l_in)
    premul, alpha = over(premul, alpha, star_dark_rgb, s_d_in)
    # central brass ring + amber boss
    boss_r = star_R * 0.255
    m_boss = mask_ellipse(W, H, star_cx, star_cy, boss_r, boss_r, ss=2)
    m_ring = clip01(m_boss - mask_ellipse(W, H, star_cx, star_cy, boss_r - 5.0, boss_r - 5.0, ss=2))
    m_gem = mask_ellipse(W, H, star_cx, star_cy, boss_r - 6.5, boss_r - 6.5, ss=2)
    premul, alpha = over(premul, alpha, ink, dilate_mask(m_boss, 3.0))
    premul, alpha = over(premul, alpha, P("light_gold"), m_ring)
    gem_rgb = rgradient(H, W, star_cx - 4, star_cy - 5, boss_r * 1.2, boss_r * 1.2,
                        [(0.0, mix(P("warm_amber"), P("parchment_highlight"), 0.45)), (0.55, P("warm_amber")),
                         (1.0, mix(P("warm_amber"), P("dark_wood"), 0.45))])
    premul, alpha = over(premul, alpha, gem_rgb, m_gem)
    spec = mask_ellipse(W, H, star_cx - 4.5, star_cy - 5.5, 3.2, 2.2, ss=2) * m_gem
    premul, alpha = over(premul, alpha, P("parchment_highlight"), spec * 0.8)

    # 6) Ivory letters fill (mapped to the cap-height band so ivory sits on top)
    letter_grad = band_vgradient(H, W, cap_top - 26, BASELINE + 26, [
        (0.00, mix(P("parchment_highlight"), WHITE_CREAM, 0.32)),
        (0.22, P("parchment_highlight")),
        (0.58, mix(P("parchment_highlight"), P("parchment_base"), 0.55)),
        (0.84, mix(P("parchment_base"), P("parchment_shadow"), 0.24)),
        (1.00, mix(P("parchment_base"), P("aged_gold"), 0.42)),
    ])
    yy, xx = np.mgrid[0:H, 0:W].astype(np.float32)
    hatch = 0.5 + 0.5 * np.sin((xx * 0.72 + yy * 1.15) * 0.36)
    hatch_amt = 0.065 * clip01(smoothstep(0.50, 0.95, hatch))
    tooth = (fbm(W, H, 9021, base=(90, 30), octaves=3) - 0.5) * 0.085
    letter_rgb = letter_grad * (1.0 - hatch_amt[..., None] + tooth[..., None])
    hi_m, lo_m = bevel_light(ivory_mask, None, None, hi_amt=0.62, lo_amt=0.55, shift=(3, 4), blur=2.0)
    letter_rgb = clip01(letter_rgb * (1.0 + hi_m[..., None] * 0.72) * (1.0 - lo_m[..., None] * 0.62))
    premul, alpha = over(premul, alpha, letter_rgb, blur_mask(ivory_mask, 0.3))
    # inner engraved pinstripe just inside the brass rim
    inner_line = clip01(ivory_mask - erode_mask(ivory_mask, 8.5)) * ivory_mask
    premul, alpha = over(premul, alpha, mix(P("main_ink"), P("aged_gold"), 0.35), inner_line * 0.42)

    # 7) Brass rivets on T bars
    riv_grad = vgradient(H, W, [(0.0, P("parchment_highlight")), (0.4, P("light_gold")),
                                (0.8, P("aged_gold")), (1.0, mix(P("aged_gold"), P("dark_wood"), 0.4))])
    premul, alpha = over(premul, alpha, ink, dilate_mask(rivets, 2.2) * 0.9)
    premul, alpha = over(premul, alpha, riv_grad, rivets)

    img = premul_to_image(premul, alpha)
    # Trim to content with 48 px breathing room (keeps transparent margins)
    bbox = img.getbbox()
    pad = 44
    x0, y0, x1, y1 = bbox
    img = img.crop((max(0, x0 - pad), max(0, y0 - pad), min(W, x1 + pad), min(H, y1 + pad)))
    path = save_png(img, "TEMPEST_TIDE_Logo.png")
    print(f"[logo] {path.name} {img.size} {path.stat().st_size/1e6:.2f} MB ({time.time()-t0:.1f}s)")
    return img


# ============================================================================
# 2. Emblem (storm-compass / wave-crest medallion)
# ============================================================================
def make_emblem():
    t0 = time.time()
    S = 1024
    ss = 2
    cx = cy = S / 2.0
    premul = np.zeros((S, S, 3), np.float32)
    alpha = np.zeros((S, S), np.float32)
    ink = P("main_ink")

    # geometry
    r_outer = 474.0
    r_enamel = 404.0

    outer_disc = mask_ellipse(S, S, cx, cy, r_outer, r_outer, ss)
    enamel_disc = mask_ellipse(S, S, cx, cy, r_enamel, r_enamel, ss)

    # soft shadow
    premul, alpha = over(premul, alpha, mix(P("midnight"), P("main_ink"), 0.3),
                         drop_shadow_alpha(outer_disc, offset=(0, 10), blur=12, opacity=0.45))

    # outer ink keyline
    premul, alpha = over(premul, alpha, ink, dilate_mask(outer_disc, 8.0) * 0.98)

    # outer brass ring gradient
    ring_grad = rgradient(S, S, cx - 150, cy - 190, 760, 760, [
        (0.0, mix(P("light_gold"), WHITE_WARM, 0.30)),
        (0.30, P("light_gold")),
        (0.62, P("aged_gold")),
        (0.86, mix(P("aged_gold"), P("dark_wood"), 0.42)),
        (1.0, mix(P("aged_gold"), P("dark_wood"), 0.55)),
    ])
    # subtle hammered/grain texture on ring
    ring_noise = (fbm(S, S, 4411, base=(40, 40), octaves=4) - 0.5) * 0.14
    ring_rgb = clip01(ring_grad * (1.0 + ring_noise[..., None]))
    premul, alpha = over(premul, alpha, ring_rgb, outer_disc)

    # ring bevel highlights
    hi_m, lo_m = bevel_light(outer_disc, None, None, hi_amt=0.8, lo_amt=0.75, shift=(4, 5), blur=3.0)
    # apply bevel as additive/subtractive overlay clipped to ring only
    ring_only = clip01(outer_disc - enamel_disc)
    premul, alpha = over(premul, alpha, mix(P("parchment_highlight"), WHITE_WARM, 0.3),
                         blur_mask(hi_m * ring_only, 1.0) * 0.75)
    premul, alpha = over(premul, alpha, mix(P("dark_wood"), P("main_ink"), 0.4),
                         blur_mask(lo_m * ring_only, 1.0) * 0.85)

    # engraved ring grooves
    grooves = np.zeros((S, S), np.float32)
    grooves = np.maximum(grooves, mask_ring(S, S, cx, cy, 461, 456, ss))
    grooves = np.maximum(grooves, mask_ring(S, S, cx, cy, 430, 425, ss))
    premul, alpha = over(premul, alpha, mix(P("aged_gold"), P("dark_wood"), 0.55), grooves * 0.85)
    # groove highlight lips
    gl = np.maximum(mask_ring(S, S, cx, cy, 455, 452.5, ss), mask_ring(S, S, cx, cy, 424, 421.5, ss))
    premul, alpha = over(premul, alpha, P("light_gold"), gl * 0.55)

    # ring tick engravings (72 around the outer band)
    ticks = np.zeros((S, S), np.float32)
    tick_hi = np.zeros((S, S), np.float32)
    for i in range(72):
        a = i * 2 * math.pi / 72 + math.pi / 72
        long_tick = (i % 9 == 0)
        r_a = 438.0
        r_b = 452.0 if long_tick else 447.0
        x0, y0 = cx + r_a * math.cos(a), cy + r_a * math.sin(a)
        x1, y1 = cx + r_b * math.cos(a), cy + r_b * math.sin(a)
        ticks = np.maximum(ticks, mask_line_pts(S, S, [(x0, y0), (x1, y1)], 2.6 if long_tick else 1.8, ss))
        r_a2, r_b2 = r_a + 2, r_b + 2
        tick_hi = np.maximum(tick_hi, mask_line_pts(S, S, [
            (cx + r_a2 * math.cos(a), cy + r_a2 * math.sin(a)),
            (cx + r_b2 * math.cos(a), cy + r_b2 * math.sin(a))], 1.4, ss))
    premul, alpha = over(premul, alpha, mix(P("aged_gold"), P("dark_wood"), 0.62), ticks * 0.72)
    premul, alpha = over(premul, alpha, P("parchment_highlight"), tick_hi * 0.38)

    # four ring studs at cardinals (diamond rivets)
    studs = np.zeros((S, S), np.float32)
    for k in range(4):
        a = k * math.pi / 2
        sx, sy = cx + 445 * math.cos(a), cy + 445 * math.sin(a)
        if k % 2 == 0:
            pts = [(sx, sy - 15), (sx + 13, sy), (sx, sy + 15), (sx - 13, sy)]
        else:
            pts = [(sx, sy - 13), (sx + 15, sy), (sx, sy + 13), (sx - 15, sy)]
        studs = np.maximum(studs, mask_polygon(S, S, pts, ss))
    premul, alpha = over(premul, alpha, ink, dilate_mask(studs, 3.2) * 0.95)
    stud_grad = vgradient(S, S, [(0.0, P("parchment_highlight")), (0.35, P("light_gold")),
                                 (0.75, P("aged_gold")), (1.0, mix(P("aged_gold"), P("dark_wood"), 0.35))])
    premul, alpha = over(premul, alpha, stud_grad, studs)

    # inner ink ring then teal enamel field
    premul, alpha = over(premul, alpha, ink, dilate_mask(enamel_disc, 6.5))
    enamel_grad = rgradient(S, S, cx, cy - 40, 520, 520, [
        (0.0, mix(P("deep_teal"), P("moon_teal"), 0.22)),
        (0.42, P("deep_teal")),
        (0.80, mix(P("deep_teal"), P("midnight"), 0.60)),
        (1.0, P("midnight")),
    ])
    # subtle concentric & radial bathymetry lines in the enamel
    yy, xx = np.mgrid[0:S, 0:S].astype(np.float32)
    dx, dy = xx - cx, yy - cy
    rr = np.sqrt(dx * dx + dy * dy)
    ang = np.arctan2(dy, dx)
    rings = (0.5 + 0.5 * np.sin(rr * 0.23)) ** 10
    rhumb = (0.5 + 0.5 * np.cos(ang * 16.0)) ** 24
    enamel_rgb = enamel_grad * (1.0 + rings[..., None] * 0.055 + rhumb[..., None] * 0.045)
    enamel_rgb *= 0.94 + 0.12 * fbm(S, S, 7701, base=(20, 20), octaves=4)[..., None]
    premul, alpha = over(premul, alpha, clip01(enamel_rgb), enamel_disc)
    # inner shadow inside enamel rim
    inner_sh = blur_mask(1.0 - erode_mask(enamel_disc, 28.0), 10.0) * enamel_disc
    premul, alpha = over(premul, alpha, P("midnight"), inner_sh * 0.55)
    # thin gold pinstripe just inside the enamel
    pin = mask_ring(S, S, cx, cy, r_enamel - 16, r_enamel - 20.5, ss)
    premul, alpha = over(premul, alpha, P("light_gold"), pin * 0.78)
    pin_ink = mask_ring(S, S, cx, cy, r_enamel - 21.5, r_enamel - 24.5, ss)
    premul, alpha = over(premul, alpha, P("midnight"), pin_ink * 0.7)

    # -------------------- Compass rose inside enamel --------------------
    comp_cx, comp_cy = cx, cy - 28.0
    R = 252.0
    star_all, star_light, star_dark = _compass_star_masks(S, S, comp_cx, comp_cy, R,
                                                         short_ratio=0.62, inner_r=0.205)
    # secondary dark-teal long-shadow rose (engraved echo behind)
    echo = np.zeros((S, S), np.float32)
    for k in range(8):
        a = -math.pi / 2 + k * math.pi / 4
        r_tip = (R * 0.92) if k % 2 == 0 else (R * 0.56)
        v0a, v1a = a - math.pi / 8, a + math.pi / 8
        vr = R * 0.20
        pts = [(comp_cx, comp_cy),
               (comp_cx + vr * math.cos(v0a), comp_cy + vr * math.sin(v0a)),
               (comp_cx + r_tip * math.cos(a), comp_cy + r_tip * math.sin(a)),
               (comp_cx + vr * math.cos(v1a), comp_cy + vr * math.sin(v1a))]
        echo = np.maximum(echo, mask_polygon(S, S, pts, ss))
    premul, alpha = over(premul, alpha, P("midnight"), dilate_mask(echo, 7.0) * 0.65)
    premul, alpha = over(premul, alpha, mix(P("deep_teal"), P("moon_teal"), 0.35), erode_mask(echo, 3.5) * 0.55)

    # hairline rhumb guides behind the rose
    guides = np.zeros((S, S), np.float32)
    for k in range(8):
        a = k * math.pi / 4 + math.pi / 8
        guides = np.maximum(guides, mask_line_pts(S, S, [
            (comp_cx + 70 * math.cos(a), comp_cy + 70 * math.sin(a)),
            (comp_cx + 386 * math.cos(a), comp_cy + 386 * math.sin(a))], 1.8, ss))
    premul, alpha = over(premul, alpha, P("muted_ink"), guides * 0.42)

    # base star ink silhouette + outline
    premul, alpha = over(premul, alpha, ink, dilate_mask(star_all, 6.5) * 0.96)

    # facets: light side = warm parchment-gold; dark side = aged gold with warm amber low
    light_rgb = vgradient(S, S, [(0.0, mix(P("parchment_highlight"), WHITE_CREAM, 0.15)),
                                 (0.38, P("parchment_highlight")),
                                 (0.72, P("light_gold")),
                                 (1.0, P("aged_gold"))])
    dark_rgb = vgradient(S, S, [(0.0, P("light_gold")), (0.35, P("aged_gold")),
                                (0.78, mix(P("aged_gold"), P("warm_amber"), 0.22)),
                                (1.0, mix(P("aged_gold"), P("dark_wood"), 0.42))])
    hi_l, lo_l = bevel_light(star_light, None, None, hi_amt=0.55, lo_amt=0.35, shift=(2, 3), blur=1.2)
    light_rgb = clip01(light_rgb * (1.0 + hi_l[..., None] * 0.35) * (1.0 - lo_l[..., None] * 0.38))
    premul, alpha = over(premul, alpha, light_rgb, star_light)
    premul, alpha = over(premul, alpha, dark_rgb, star_dark)
    # facet divider ink lines (center to valleys)
    facet_lines = np.zeros((S, S), np.float32)
    for k in range(8):
        a = -math.pi / 2 + k * math.pi / 4 + math.pi / 8
        vr = R * 0.205
        facet_lines = np.maximum(facet_lines, mask_line_pts(S, S, [
            (comp_cx, comp_cy), (comp_cx + vr * math.cos(a), comp_cy + vr * math.sin(a))], 3.2, ss))
    premul, alpha = over(premul, alpha, ink, facet_lines * 0.72)

    # hub: brass boss + amber jewel
    hub_out = 46.0
    m_hub = mask_ellipse(S, S, comp_cx, comp_cy, hub_out, hub_out, ss)
    premul, alpha = over(premul, alpha, ink, dilate_mask(m_hub, 5.0))
    hub_grad = rgradient(S, S, comp_cx - 14, comp_cy - 16, 80, 80, [
        (0.0, P("parchment_highlight")), (0.3, P("light_gold")), (0.7, P("aged_gold")),
        (1.0, mix(P("aged_gold"), P("dark_wood"), 0.45))])
    premul, alpha = over(premul, alpha, hub_grad, m_hub)
    m_jewel = mask_ellipse(S, S, comp_cx, comp_cy, 27.0, 27.0, ss)
    premul, alpha = over(premul, alpha, ink, dilate_mask(m_jewel, 3.6))
    jewel_grad = rgradient(S, S, comp_cx - 8, comp_cy - 9, 40, 40, [
        (0.0, mix(P("warm_amber"), P("parchment_highlight"), 0.55)),
        (0.35, mix(P("warm_amber"), P("light_gold"), 0.25)),
        (0.75, P("warm_amber")),
        (1.0, mix(P("warm_amber"), P("dark_wood"), 0.55))])
    premul, alpha = over(premul, alpha, jewel_grad, m_jewel)
    spark = mask_ellipse(S, S, comp_cx - 9, comp_cy - 10, 7.0, 4.6, ss) * m_jewel
    premul, alpha = over(premul, alpha, P("parchment_highlight"), spark * 0.85)

    # -------------------- Stylised storm wave crests --------------------
    # Masked to inside the enamel disc so they never break the brass ring.
    wave_mask = np.zeros((S, S), np.float32)
    wave_back = np.zeros((S, S), np.float32)
    wave_front = np.zeros((S, S), np.float32)
    foam = np.zeros((S, S), np.float32)

    # Back swell: cool moon-teal band riding across the lower enamel
    xw = np.linspace(cx - 430, cx + 430, 300)
    y_back = 668.0 + 18.0 * np.sin((xw - cx) / 190.0 + 0.4) + 9.0 * np.sin((xw - cx) / 68.0)
    back_poly = np.vstack([np.stack([xw, y_back + 160], 1), np.stack([xw[::-1], y_back[::-1]], 1)])
    wave_back = mask_polygon(S, S, back_poly, ss)
    # Front swell: two cresting curls drawn with variable strokes, filled belly below
    xsF = np.linspace(cx - 450, cx + 450, 320)
    y_front = 724.0 - 36.0 * np.sin((xsF - cx) / 205.0 + 0.1) - 10.0 * np.sin((xsF - cx) / 72.0 + 0.7)
    front_poly = np.vstack([np.stack([xsF, y_front + 190], 1), np.stack([xsF[::-1], y_front[::-1]], 1)])
    wave_front = mask_polygon(S, S, front_poly, ss)

    # Big left curl (wave crest rising and curling right), ivory/gold.
    left_pts = catmull_rom([
        (330, 742), (352, 690), (398, 648), (455, 632), (505, 646), (532, 678), (520, 706),
        (486, 712), (466, 690), (482, 668), (506, 670)
    ], 26)
    t = np.linspace(0, 1, len(left_pts))
    left_rad = 15.0 * np.sin(clip01(t * 1.12) * math.pi) ** 0.35 * (1.0 - 0.52 * t) + 1.6
    curl_left = mask_variable_stroke(S, S, left_pts, left_rad, ss)

    # Right curl (smaller, mirrored rhythm)
    right_pts = catmull_rom([
        (704, 756), (716, 716), (752, 684), (798, 678), (828, 700), (826, 728),
        (798, 738), (780, 720), (790, 702), (810, 704)
    ], 26)
    t2 = np.linspace(0, 1, len(right_pts))
    right_rad = 12.5 * np.sin(clip01(t2 * 1.12) * math.pi) ** 0.35 * (1.0 - 0.50 * t2) + 1.5
    curl_right = mask_variable_stroke(S, S, right_pts, right_rad, ss)

    crest_mask = np.maximum(curl_left, curl_right)
    waves_all = np.maximum(np.maximum(wave_back, wave_front), crest_mask)

    # ink outline + layered fills, clipped to enamel disc
    clip_en = erode_mask(enamel_disc, 4.0)
    premul, alpha = over(premul, alpha, ink, dilate_mask(waves_all, 7.0) * clip_en * 0.95)

    # back swell: moonlit teal with a pale foam lip
    back_rgb = band_vgradient(S, S, 620, 880, [
        (0.0, mix(P("moon_teal"), P("deep_teal"), 0.18)),
        (0.45, mix(P("moon_teal"), P("deep_teal"), 0.48)),
        (1.0, P("deep_teal"))])
    back_lip = clip01(wave_back - shift2d(wave_back, 0, 11))
    back_rgb = clip01(back_rgb * (1.0 - back_lip[..., None] * 0.15)
                      + back_lip[..., None] * mix(P("moon_teal"), P("parchment_highlight"), 0.55) * 0.5)
    premul, alpha = over(premul, alpha, back_rgb, wave_back * clip_en)

    # front swell: deep storm-teal body with a crisp ivory-gold foam band along its crest
    front_rgb = band_vgradient(S, S, 680, 900, [
        (0.0, mix(P("moon_teal"), P("deep_teal"), 0.22)),
        (0.38, mix(P("deep_teal"), P("moon_teal"), 0.18)),
        (0.76, mix(P("deep_teal"), P("midnight"), 0.45)),
        (1.0, P("midnight"))])
    # rolling swell linework (thin lighter arcs inside the front swell)
    swell1 = mask_line_pts(S, S, catmull_rom([(212, 790), (330, 772), (452, 784), (540, 806)], 18), 4.0, ss)
    swell2 = mask_line_pts(S, S, catmull_rom([(560, 792), (672, 776), (790, 790), (860, 812)], 18), 3.4, ss)
    premul, alpha = over(premul, alpha, front_rgb, wave_front * clip_en)
    premul, alpha = over(premul, alpha, mix(P("moon_teal"), P("parchment_base"), 0.25),
                         np.maximum(swell1, swell2) * wave_front * clip_en * 0.35)
    # foam band along top of front swell
    foam_band = clip01(wave_front - shift2d(wave_front, 0, 20)) * wave_front
    foam_grad = band_vgradient(S, S, 700, 820, [
        (0.0, mix(P("parchment_highlight"), WHITE_CREAM, 0.25)),
        (0.55, P("parchment_highlight")), (1.0, P("light_gold"))])
    premul, alpha = over(premul, alpha, foam_grad, clip01(foam_band * 1.25) * clip_en * 0.95)
    # cool underside right under foam band
    under = clip01(shift2d(foam_band, 0, 11) - foam_band) * wave_front * clip_en
    premul, alpha = over(premul, alpha, mix(P("deep_teal"), P("midnight"), 0.35), under * 0.45)
    # ambient occlusion under the front wave lip onto back wave
    ao = blur_mask(shift2d(wave_front, 0, 8), 6.0) * wave_back * clip01(1 - wave_front)
    premul, alpha = over(premul, alpha, P("midnight"), ao * 0.5)

    # crest curls: parchment ivory foam with a teal shaded underside
    crest_grad = band_vgradient(S, S, 600, 790, [
        (0.0, mix(P("parchment_highlight"), WHITE_CREAM, 0.30)),
        (0.45, P("parchment_highlight")),
        (0.78, P("parchment_base")),
        (1.0, mix(P("parchment_base"), P("moon_teal"), 0.42))])
    premul, alpha = over(premul, alpha, ink, dilate_mask(crest_mask, 6.0) * clip_en * 0.9)
    hi_c, lo_c = bevel_light(crest_mask, None, None, hi_amt=0.6, lo_amt=0.5, shift=(2, 3), blur=1.4)
    crest_rgb = clip01(crest_grad * (1.0 + hi_c[..., None] * 0.34) * (1.0 - lo_c[..., None] * 0.42))
    premul, alpha = over(premul, alpha, crest_rgb, crest_mask * clip_en)
    # inner curl spiral grooves (teal ink, evokes the eye of the wave)
    for (pts, wd) in [([(492, 700), (474, 690), (480, 674), (498, 672)], 2.6),
                      ([(796, 730), (786, 716), (795, 704), (808, 706)], 2.4)]:
        sg = mask_line_pts(S, S, catmull_rom(pts, 14), wd, ss)
        premul, alpha = over(premul, alpha, mix(P("deep_teal"), P("muted_ink"), 0.30), sg * clip_en * 0.72)

    # spray droplets
    drops = np.zeros((S, S), np.float32)
    for (dx_, dy_, rr_, stretch) in [(556, 620, 10, 1.0), (590, 644, 7, 1.0), (612, 610, 5.5, 1.0),
                                     (844, 664, 8, 1.0), (870, 686, 5, 1.0), (312, 700, 7, 1.0)]:
        drops = np.maximum(drops, mask_ellipse(S, S, dx_, dy_, rr_, rr_ * stretch, ss))
    premul, alpha = over(premul, alpha, ink, dilate_mask(drops, 3.0) * clip_en * 0.9)
    premul, alpha = over(premul, alpha, P("parchment_highlight"), drops * clip_en)

    # Top-of-wave foam cap highlights (thin dashes)
    cap = clip01(wave_front - shift2d(wave_front, 0, 4.5)) * (0.5 + 0.5 * np.sin(xx * 0.35 + yy * 0.1))
    premul, alpha = over(premul, alpha, P("parchment_highlight"), cap * clip_en * 0.38)

    # darkening at bottom edge of enamel for grounding
    bottom_fade = smoothstep(cy + 190, cy + 420, yy) * enamel_disc
    premul, alpha = over(premul, alpha, P("midnight"), bottom_fade * 0.48)

    # outer ring edge crisp: re-stroke outer ink keyline on top for clean silhouette
    edge_line = clip01(dilate_mask(outer_disc, 7.5) - erode_mask(outer_disc, 5.0))
    premul, alpha = over(premul, alpha, ink, edge_line * 0.92)

    img = premul_to_image(premul, alpha)
    path = save_png(img, "Emblem.png")
    print(f"[emblem] {path.name} {img.size} {path.stat().st_size/1e6:.2f} MB ({time.time()-t0:.1f}s)")
    return img



# ============================================================================
# 3. ParchmentBase (aged chart paper, 2048x1536, opaque)
# ============================================================================
def _wobble(pts, amp=2.0, seed=0, n_per=24, freq=0.03):
    dense = catmull_rom(pts, n_per).astype(np.float32)
    if len(dense) < 3 or amp <= 0:
        return dense
    rng = np.random.default_rng(seed)
    # smooth normal-ish wobble from summed sines + random walk smoothed
    t = np.linspace(0, 1, len(dense))
    off = (np.sin(t * 17 + rng.uniform(0, 6)) * 0.5 + np.sin(t * 31 + rng.uniform(0, 6)) * 0.3 +
           np.sin(t * 7 + rng.uniform(0, 6)) * 0.2) * amp
    tang = np.gradient(dense, axis=0)
    nrm = np.stack([-tang[:, 1], tang[:, 0]], 1)
    nrm /= (np.linalg.norm(nrm, axis=1, keepdims=True) + 1e-6)
    return dense + nrm * off[:, None]


def _ink_mask(w: int, h: int) -> np.ndarray:
    return np.zeros((h, w), np.uint8)


def _ink_poly(mask: np.ndarray, pts, width: float, val: int = 255, closed: bool = False, ss: int = 1):
    """Draw an antialiased polyline into a uint8 ink mask."""
    h, w = mask.shape
    if ss == 1:
        tmp = np.zeros((h, w), np.uint8)
        p = np.round(np.asarray(pts, np.float32) * 16.0).astype(np.int32)
        cv2.polylines(tmp, [p], closed, int(val), max(1, int(round(width))), cv2.LINE_AA, shift=4)
        np.maximum(mask, tmp, out=mask)
        return
    arr = np.zeros((h * ss, w * ss), np.uint8)
    p = np.round(np.asarray(pts, np.float32) * ss * 16.0).astype(np.int32)
    cv2.polylines(arr, [p], closed, int(val), max(1, int(round(width * ss))), cv2.LINE_AA, shift=4)
    m = _finish_mask(arr, w, h)
    np.maximum(mask, np.clip(m * 255.0, 0, 255).astype(np.uint8), out=mask)


def _ink_circle(mask: np.ndarray, cx: float, cy: float, r: float, val: int = 255, width: float = 0,
                ss: int = 1):
    h, w = mask.shape
    if ss == 1:
        tmp = np.zeros((h, w), np.uint8)
        center = (int(round(cx * 16)), int(round(cy * 16)))
        th = -1 if width <= 0 else max(1, int(round(width)))
        cv2.circle(tmp, center, int(round(r * 16)), int(val), th, cv2.LINE_AA, shift=4)
        np.maximum(mask, tmp, out=mask)
        return
    arr = np.zeros((h * ss, w * ss), np.uint8)
    center = (int(round(cx * ss * 16)), int(round(cy * ss * 16)))
    if width <= 0:
        cv2.circle(arr, center, int(round(r * ss * 16)), int(val), -1, cv2.LINE_AA, shift=4)
    else:
        cv2.circle(arr, center, int(round(r * ss * 16)), int(val), max(1, int(round(width * ss))), cv2.LINE_AA, shift=4)
    m = _finish_mask(arr, w, h)
    np.maximum(mask, np.clip(m * 255.0, 0, 255).astype(np.uint8), out=mask)


def _ink_fill_poly(mask: np.ndarray, pts, val: int = 255, ss: int = 1):
    h, w = mask.shape
    if ss == 1:
        tmp = np.zeros((h, w), np.uint8)
        p = np.round(np.asarray(pts, np.float32) * 16.0).astype(np.int32)
        cv2.fillPoly(tmp, [p], int(val), cv2.LINE_AA, shift=4)
        np.maximum(mask, tmp, out=mask)
        return
    arr = np.zeros((h * ss, w * ss), np.uint8)
    p = np.round(np.asarray(pts, np.float32) * ss * 16.0).astype(np.int32)
    cv2.fillPoly(arr, [p], int(val), cv2.LINE_AA, shift=4)
    m = _finish_mask(arr, w, h)
    np.maximum(mask, np.clip(m * 255.0, 0, 255).astype(np.uint8), out=mask)


def _text_alpha(w: int, h: int, text: str, font_name: str, size: int, x: float, y: float,
                weight: str | None = None, tracking: float = 0.0, anchor: str = "mm",
                rotate: float = 0.0) -> np.ndarray:
    """Render tracked text into an alpha mask at (x, y)."""
    f = font(font_name, size, weight)
    widths = [f.getlength(ch) for ch in text]
    total = sum(widths) + tracking * max(0, len(text) - 1)
    asc, desc = f.getmetrics()
    pad = 12
    tw = int(math.ceil(total)) + pad * 2
    th = asc + desc + pad * 2
    tim = Image.new("L", (tw, th), 0)
    d = ImageDraw.Draw(tim)
    cx = pad
    for ch, cw in zip(text, widths):
        d.text((cx, pad + asc), ch, font=f, fill=255, anchor="ls")
        cx += cw + tracking
    # crop to ink bounds
    bb = tim.getbbox()
    if bb is None:
        return np.zeros((h, w), np.float32)
    tim = tim.crop(bb)
    if abs(rotate) > 1e-3:
        tim = tim.rotate(rotate, resample=Image.Resampling.BICUBIC, expand=True)
    mw, mh = tim.size
    if anchor == "mm":
        px, py = int(round(x - mw / 2)), int(round(y - mh / 2))
    elif anchor == "lm":
        px, py = int(round(x)), int(round(y - mh / 2))
    elif anchor == "rm":
        px, py = int(round(x - mw)), int(round(y - mh / 2))
    elif anchor == "mt":
        px, py = int(round(x - mw / 2)), int(round(y))
    else:
        px, py = int(round(x - mw / 2)), int(round(y - mh / 2))
    out = np.zeros((h, w), np.float32)
    x0, y0 = max(0, px), max(0, py)
    x1, y1 = min(w, px + mw), min(h, py + mh)
    if x1 <= x0 or y1 <= y0:
        return out
    src = np.asarray(tim, np.float32) / 255.0
    out[y0:y1, x0:x1] = src[y0 - py:y1 - py, x0 - px:x1 - px]
    return out


def make_parchment_base():
    t0 = time.time()
    W, H = 2048, 1536
    rng = np.random.default_rng(1847)
    yy, xx = np.mgrid[0:H, 0:W].astype(np.float32)
    xn, yn = xx / (W - 1), yy / (H - 1)

    base_c, hi_c, sh_c = P("parchment_base"), P("parchment_highlight"), P("parchment_shadow")
    ink_c, mut_c, ag_c = P("main_ink"), P("muted_ink"), P("aged_gold")

    n_macro = fbm(W, H, 5101, base=(5, 4), octaves=5) - 0.5
    n_med = fbm(W, H, 5102, base=(17, 13), octaves=5) - 0.5
    n_fine = fbm(W, H, 5103, base=(110, 84), octaves=3) - 0.5

    # board-shaped elliptical falloff, organically warped so edges are not a perfect oval
    dx, dy = (xn - 0.5) / 0.62, (yn - 0.48) / 0.58
    t = np.sqrt(dx * dx + dy * dy)
    tw = t + n_macro * 0.24 + n_med * 0.07

    center_f = smoothstep(0.86, 0.08, tw)
    edge_f = smoothstep(0.60, 1.10, tw)
    corner_f = smoothstep(0.94, 1.24, tw)

    col = np.empty((H, W, 3), np.float32)
    col[:] = base_c
    col = mix(col, hi_c, (0.10 + 0.38 * center_f))              # warm illuminated centre
    col = mix(col, base_c, 0.35)                                 # keep token base dominant
    col = mix(col, sh_c, clip01(edge_f) * 0.60)                  # uneven darker rim
    col = mix(col, mix(sh_c, ink_c, 0.20), clip01(corner_f) * 0.56)

    # ---------------- water stains / damp tide marks near margins ----------------
    stains = [
        (0.105, 0.23, 0.165, 0.21, 0.90),
        (0.905, 0.74, 0.175, 0.22, 0.82),
        (0.215, 0.905, 0.21, 0.125, 0.78),
        (0.805, 0.115, 0.17, 0.14, 0.68),
        (0.035, 0.63, 0.115, 0.18, 0.82),
        (0.965, 0.35, 0.125, 0.19, 0.75),
        (0.56, 0.035, 0.28, 0.085, 0.55),
        (0.42, 0.97, 0.25, 0.085, 0.55),
        (0.33, 0.08, 0.11, 0.09, 0.50),
    ]
    stain_col = mix(sh_c, mut_c, 0.28)
    for i, (scx, scy, srx, sry, st) in enumerate(stains):
        r = np.sqrt(((xn - scx) / srx) ** 2 + ((yn - scy) / sry) ** 2)
        warp = (fbm(W, H, 6200 + i, base=(9, 7), octaves=4) - 0.5) * 0.62
        rw = r + warp
        body = smoothstep(1.08, 0.62, rw)
        rim = np.exp(-((rw - 0.88) / 0.075) ** 2)
        halo = smoothstep(1.34, 1.04, rw) * smoothstep(0.94, 1.06, rw)
        fine = 0.72 + 0.56 * fbm(W, H, 6300 + i, base=(24, 18), octaves=3)
        amt = clip01(body * 0.42 + rim * 0.68) * st * fine
        col = mix(col, stain_col, clip01(amt) * 0.46)
        col = mix(col, hi_c, clip01(halo * st * 0.22))           # pale bleached halo outside the tide line

    # ---------------- mottled tone + paper tooth ----------------
    mott = 1.0 + n_macro * 0.115 + n_med * 0.085 + n_fine * 0.055
    col *= mott[..., None]
    col[..., 0] += n_macro * 0.014 + n_med * 0.006
    col[..., 2] -= n_macro * 0.020 + n_med * 0.007

    # laid paper micro-lines (very subtle regular ribbing, warped by noise)
    laid = (np.sin(yy * (2 * math.pi / 5.6) + n_med * 5.0) * 0.0052 +
            np.sin(xx * (2 * math.pi / 4.9) + n_fine * 4.0) * 0.0029)
    col += laid[..., None]

    # ---------------- foxing specks, clustered toward the edges ----------------
    fox = np.zeros((H, W), np.uint8)
    n_fox = 560
    for i in range(n_fox):
        # bias toward margins by sampling with rejection near the centre
        for _ in range(8):
            fx, fy = rng.uniform(0.02, 0.98), rng.uniform(0.02, 0.98)
            dd = math.sqrt(((fx - 0.5) / 0.5) ** 2 + ((fy - 0.5) / 0.5) ** 2)
            if rng.random() < 0.2 + 0.85 * min(1.0, dd ** 2):
                break
        rad = 0.7 + 2.9 * rng.random() ** 2.4
        val = int(40 + 135 * rng.random())
        cv2.circle(fox, (int(fx * W * 16), int(fy * H * 16)), max(1, int(rad * 16)), val, -1, cv2.LINE_AA, shift=4)
        if rng.random() < 0.35:  # small satellite speck
            sx_, sy_ = fx * W + rng.normal(0, 4), fy * H + rng.normal(0, 4)
            cv2.circle(fox, (int(sx_ * 16), int(sy_ * 16)), max(1, int(rad * 0.45 * 16)), int(val * 0.8), -1,
                       cv2.LINE_AA, shift=4)
    fox_a = blur_mask(fox.astype(np.float32) / 255.0, 0.45)
    col = mix(col, mix(sh_c, mut_c, 0.45), fox_a * 0.52)

    # ---------------- fibres ----------------
    light_m = np.zeros((H, W), np.uint8)
    dark_m = np.zeros((H, W), np.uint8)
    for i in range(4200):
        x0, y0 = rng.uniform(0, W), rng.uniform(0, H)
        ang = rng.normal(0.0, 0.58) + (math.pi / 2 if rng.random() < 0.25 else 0.0)
        ln = 3.0 + 26.0 * rng.random() ** 2.1
        bend = rng.normal(0, ln * 0.09)
        x1 = x0 + math.cos(ang) * ln
        y1 = y0 + math.sin(ang) * ln
        xm = (x0 + x1) / 2 - math.sin(ang) * bend
        ym = (y0 + y1) / 2 + math.cos(ang) * bend
        target = light_m if rng.random() < 0.55 else dark_m
        val = int(26 + 92 * rng.random())
        p0 = (int(x0 * 16), int(y0 * 16))
        pm = (int(xm * 16), int(ym * 16))
        p1 = (int(x1 * 16), int(y1 * 16))
        cv2.line(target, p0, pm, val, 1, cv2.LINE_AA, shift=4)
        cv2.line(target, pm, p1, val, 1, cv2.LINE_AA, shift=4)
    light_a = blur_mask(light_m.astype(np.float32) / 255.0, 0.42)
    dark_a = blur_mask(dark_m.astype(np.float32) / 255.0, 0.42)
    col = mix(col, mix(hi_c, WHITE_CREAM, 0.30), light_a * 0.52)
    col = mix(col, mix(sh_c, mut_c, 0.32), dark_a * 0.40)

    # ---------------- creases / fold lines (kept out of the calm centre) ----------------
    creases = [
        ([(0.158, 0.015), (0.152, 0.24), (0.161, 0.50), (0.151, 0.76), (0.158, 0.985)], 0.62, 3),
        ([(0.015, 0.842), (0.30, 0.836), (0.56, 0.847), (0.80, 0.838), (0.985, 0.835)], 0.50, 3),
        ([(0.805, 0.012), (0.865, 0.060), (0.930, 0.104), (0.986, 0.172)], 0.74, 3),
        ([(0.012, 0.902), (0.065, 0.932), (0.118, 0.985)], 0.66, 3),
        ([(0.028, 0.120), (0.095, 0.148), (0.175, 0.154)], 0.45, 4),
        ([(0.345, 0.028), (0.500, 0.055), (0.648, 0.036)], 0.40, 4),
        ([(0.615, 0.945), (0.745, 0.925), (0.885, 0.955)], 0.42, 4),
        ([(0.975, 0.53), (0.94, 0.56), (0.915, 0.61)], 0.36, 4),
        ([(0.075, 0.415), (0.10, 0.44), (0.13, 0.45)], 0.34, 4),
    ]
    crease_dark = np.zeros((H, W), np.float32)
    crease_light = np.zeros((H, W), np.float32)
    for pts, strength, wd in creases:
        m = _ink_mask(W, H)
        _ink_poly(m, _wobble(pts, amp=3.0, seed=len(creases) * 7 + int(pts[0][0] * 1000), n_per=30), wd, 255)
        ma = m.astype(np.float32) / 255.0
        crease_dark = np.maximum(crease_dark, blur_mask(ma, 1.5) * strength)
        crease_light = np.maximum(crease_light, shift2d(blur_mask(ma, 1.9), 3, 3) * strength)
        col = mix(col, mix(sh_c, mut_c, 0.35), blur_mask(ma, 9.0) * strength * 0.055)
    col = mix(col, mix(sh_c, ink_c, 0.28), clip01(crease_dark) * 0.36)
    col = mix(col, hi_c, clip01(crease_light) * 0.34)

    # ---------------- faded baked cartography hints (margins only) ----------------
    hint = _ink_mask(W, H)
    # graticule
    for gx in np.linspace(150, W - 150, 10):
        pts = [(gx + 6 * math.sin(yy_ / 170.0 + gx * 0.01), yy_) for yy_ in np.linspace(40, H - 40, 16)]
        _ink_poly(hint, pts, 1.4, 150)
    for gy in np.linspace(130, H - 130, 8):
        pts = [(xx_, gy + 5 * math.sin(xx_ / 210.0 + gy * 0.012)) for xx_ in np.linspace(40, W - 40, 16)]
        _ink_poly(hint, pts, 1.4, 150)
    # rough coast fragments in corners / edges
    def rough_island(cx, cy, rx, ry, seed, n=110, strength=200):
        r = np.random.default_rng(seed)
        a = np.linspace(0, 2 * math.pi, n, endpoint=False)
        rad = 1 + 0.20 * np.sin(3 * a + r.uniform(0, 6)) + 0.12 * np.sin(5 * a + r.uniform(0, 6)) + \
              0.07 * np.sin(9 * a + r.uniform(0, 6)) + 0.04 * np.sin(15 * a + r.uniform(0, 6))
        xs_ = cx + rx * rad * np.cos(a)
        ys_ = cy + ry * rad * np.sin(a)
        pts = np.stack([xs_, ys_], 1)
        _ink_poly(hint, pts, 2.2, strength, closed=True)
        _ink_poly(hint, pts * 0.985 + np.array([cx, cy]) * 0.015, 1.3, int(strength * 0.7), closed=True)
        return pts
    rough_island(120, 470, 190, 250, 71)
    rough_island(1900, 990, 230, 300, 72)
    rough_island(1560, 1480, 240, 125, 73)
    rough_island(450, 1480, 170, 90, 74)
    rough_island(760, 70, 180, 70, 75)
    # faint wind rose bottom-left (echo of the overlay)
    rcx, rcy, rr_ = 275.0, 1220.0, 190.0
    for k in range(16):
        a = k * math.pi / 8
        _ink_poly(hint, [(rcx, rcy), (rcx + rr_ * 1.65 * math.cos(a), rcy + rr_ * 1.65 * math.sin(a))], 1.3, 125)
    _ink_circle(hint, rcx, rcy, rr_, val=165, width=2.2)
    _ink_circle(hint, rcx, rcy, rr_ * 0.82, val=130, width=1.4)
    for k in range(8):
        a = -math.pi / 2 + k * math.pi / 4
        r_tip = rr_ * (0.94 if k % 2 == 0 else 0.6)
        va = a + math.pi / 8
        vr = rr_ * 0.24
        pts = [(rcx, rcy), (rcx + vr * math.cos(va - math.pi / 4), rcy + vr * math.sin(va - math.pi / 4)),
               (rcx + r_tip * math.cos(a), rcy + r_tip * math.sin(a)),
               (rcx + vr * math.cos(va + math.pi / 4), rcy + vr * math.sin(va + math.pi / 4))]
        _ink_poly(hint, pts, 1.9, 180, closed=True)
    # protect the central reading zone and fade edges
    protect = 1.0 - 0.92 * smoothstep(0.62, 0.28, t)
    hint_f = protect * (0.78 + 0.32 * fbm(W, H, 8111, base=(18, 14), octaves=3))
    hint_a = hint.astype(np.float32) / 255.0 * hint_f
    col = mix(col, mix(sh_c, mut_c, 0.50), hint_a * 0.21)

    # ---------------- edge wear, deckle shadow & final tooth ----------------
    edge_px = np.minimum.reduce([xx, W - 1 - xx, yy, H - 1 - yy]) + n_med * 30.0
    rim = smoothstep(30.0, -2.0, edge_px)
    deck_hi = np.exp(-((edge_px - 42.0) / 11.0) ** 2)
    col = mix(col, mix(sh_c, ink_c, 0.42), clip01(rim) * 0.58)
    col = mix(col, hi_c, clip01(deck_hi) * 0.10)
    # gentle corner vignette
    cdx, cdy = (xn - 0.5) * 2.0, (yn - 0.5) * 2.0
    corner_v = clip01((cdx * cdx + cdy * cdy) * 0.5 - 0.35)
    col = mix(col, mix(sh_c, ink_c, 0.35), corner_v * 0.20)

    grain = rng.normal(0.0, 1.0, (H, W)).astype(np.float32) * 0.0105
    col += grain[..., None]
    col = clip01(col)

    img = Image.fromarray((col * 255.0 + 0.5).astype(np.uint8), "RGB")
    path = save_png(img, "ParchmentBase.png")
    print(f"[parchment] {path.name} {img.size} {path.stat().st_size/1e6:.2f} MB ({time.time()-t0:.1f}s)")
    return img



# ============================================================================
# 4. CartographyOverlay (faded chart markings, 2048x1536 transparent RGBA)
# ============================================================================
def _island_poly(cx, cy, rx, ry, seed, n=150):
    rng = np.random.default_rng(seed)
    a = np.linspace(0.0, 2.0 * math.pi, n, endpoint=False)
    rad = (1.0
           + 0.19 * np.sin(3 * a + rng.uniform(0, 6.28))
           + 0.12 * np.sin(5 * a + rng.uniform(0, 6.28))
           + 0.075 * np.sin(8 * a + rng.uniform(0, 6.28))
           + 0.045 * np.sin(13 * a + rng.uniform(0, 6.28))
           + 0.028 * np.sin(21 * a + rng.uniform(0, 6.28)))
    # tangent shear for a less oval silhouette
    xs = rx * rad * np.cos(a)
    ys = ry * rad * np.sin(a)
    shear = 0.12 * np.sin(2 * a + rng.uniform(0, 6.28))
    xs = xs + shear * ys
    return np.stack([cx + xs, cy + ys], 1).astype(np.float32)


def _hatch_inside(w, h, pts, spacing, angle_deg, width, val):
    pts = np.asarray(pts, np.float32)
    x0 = int(max(0, math.floor(pts[:, 0].min()) - 2))
    x1 = int(min(w, math.ceil(pts[:, 0].max()) + 3))
    y0 = int(max(0, math.floor(pts[:, 1].min()) - 2))
    y1 = int(min(h, math.ceil(pts[:, 1].max()) + 3))
    out = np.zeros((h, w), np.uint8)
    if x1 <= x0 or y1 <= y0:
        return out
    bw, bh = x1 - x0, y1 - y0
    poly = np.zeros((bh, bw), np.uint8)
    pp = np.round((pts - np.array([x0, y0], np.float32)) * 16.0).astype(np.int32)
    cv2.fillPoly(poly, [pp], 255, cv2.LINE_AA, shift=4)
    hatch = np.zeros((bh, bw), np.uint8)
    ang = math.radians(angle_deg)
    dx, dy = math.cos(ang), math.sin(ang)
    nx, ny = -dy, dx
    ccx, ccy = bw / 2.0, bh / 2.0
    span = math.hypot(bw, bh) / 2.0 + 12.0
    for off in np.arange(-span, span, spacing):
        wx, wy = ccx + nx * off, ccy + ny * off
        ax, ay = wx - dx * span, wy - dy * span
        bx, by = wx + dx * span, wy + dy * span
        cv2.line(hatch, (int(ax * 16), int(ay * 16)), (int(bx * 16), int(by * 16)), int(val),
                 max(1, int(round(width))), cv2.LINE_AA, shift=4)
    cut = cv2.bitwise_and(hatch, poly)
    out[y0:y1, x0:x1] = cut
    return out


def _dash_curve(mask, pts, dash, gap, width, val):
    pts = np.asarray(pts, np.float32)
    seg = np.linalg.norm(np.diff(pts, axis=0), axis=1)
    s = np.concatenate([[0.0], np.cumsum(seg)])
    total = float(s[-1])
    tmp = np.zeros_like(mask)
    pos = 0.0
    while pos < total:
        a, b = pos, min(pos + dash, total)
        if b - a > 1.0:
            ss_ = np.linspace(a, b, max(3, int((b - a) / 2.5) + 2))
            xs = np.interp(ss_, s, pts[:, 0])
            ys = np.interp(ss_, s, pts[:, 1])
            p = np.round(np.stack([xs, ys], 1) * 16.0).astype(np.int32)
            cv2.polylines(tmp, [p], False, int(val), max(1, int(round(width))), cv2.LINE_AA, shift=4)
        pos += dash + gap
    np.maximum(mask, tmp, out=mask)


def _dash_closed(mask, pts, on=12, off=7, width=1.8, val=95):
    pts = np.asarray(pts, np.float32)
    n = len(pts)
    tmp = np.zeros_like(mask)
    i = 0
    while i < n:
        j = min(n, i + on)
        seg = pts[i:j]
        if len(seg) >= 2:
            p = np.round(seg * 16.0).astype(np.int32)
            cv2.polylines(tmp, [p], False, int(val), max(1, int(round(width))), cv2.LINE_AA, shift=4)
        i += on + off
    np.maximum(mask, tmp, out=mask)


def _clip_ray(cx, cy, ang, x0, y0, x1, y1):
    dx, dy = math.cos(ang), math.sin(ang)
    best = None
    for bound, comp, other, oc in [
        (x1, dx, cy, 0), (x0, dx, cy, 0), (y1, dy, cx, 1), (y0, dy, cx, 1)
    ]:
        if abs(comp) < 1e-8:
            continue
        t = (bound - (cx if oc == 0 else cy)) / comp
        if t <= 0:
            continue
        px, py = cx + dx * t, cy + dy * t
        if x0 - 1 <= px <= x1 + 1 and y0 - 1 <= py <= y1 + 1:
            if best is None or t < best[0]:
                best = (t, px, py)
    if best is None:
        return None
    return (cx + dx * best[0], cy + dy * best[0])


def _draw_compass_rose(art, cx, cy, R, labels=True, val_scale=1.0, tick_count=64):
    V = lambda x: int(max(0, min(255, round(x * val_scale))))

    def line(pts, wd, val, closed=False):
        _ink_poly(art, pts, wd, V(val), closed=closed)

    def circ(r, wd, val):
        _ink_circle(art, cx, cy, r, val=V(val), width=wd)

    circ(R, max(2.2, R * 0.017), 232)
    circ(R * 0.925, max(1.3, R * 0.009), 155)
    circ(R * 0.40, max(1.5, R * 0.011), 195)
    circ(R * 0.33, 1.3, 130)

    # degree ticks around the outer band
    for i in range(tick_count):
        a = i * 2 * math.pi / tick_count
        major = (i % (tick_count // 8) == 0)
        r1 = R * (0.865 if major else 0.89)
        r2 = R * 0.922
        line([(cx + r1 * math.cos(a), cy + r1 * math.sin(a)),
              (cx + r2 * math.cos(a), cy + r2 * math.sin(a))],
             max(1.3, R * (0.010 if major else 0.006)), 215 if major else 165)

    # main 8-point rose with faceted ink washes
    valleys, tips = [], []
    for k in range(8):
        a = -math.pi / 2 + k * math.pi / 4
        cardinal = (k % 2 == 0)
        tip_r = R * (1.10 if cardinal else 0.77)
        tips.append((cx + tip_r * math.cos(a), cy + tip_r * math.sin(a), a))
        va = a + math.pi / 8
        vr = R * 0.27
        valleys.append((cx + vr * math.cos(va), cy + vr * math.sin(va)))
    # soft fills first
    for k in range(8):
        tx, ty, a = tips[k]
        vp, vn = valleys[(k - 1) % 8], valleys[k]
        _ink_fill_poly(art, [(cx, cy), vp, (tx, ty)], val=V(95))
        _ink_fill_poly(art, [(cx, cy), (tx, ty), vn], val=V(50))
    # inner minor 8-point star rotated 22.5 degrees
    tips2, val2 = [], []
    for k in range(8):
        a = -math.pi / 2 + math.pi / 8 + k * math.pi / 4
        tr = R * 0.53
        tips2.append((cx + tr * math.cos(a), cy + tr * math.sin(a), a))
        va = a + math.pi / 8
        vr = R * 0.15
        val2.append((cx + vr * math.cos(va), cy + vr * math.sin(va)))
    for k in range(8):
        tx, ty, a = tips2[k]
        vp, vn = val2[(k - 1) % 8], val2[k]
        line([vp, (tx, ty), vn], max(1.4, R * 0.010), 175)
    # outer point outlines
    for k in range(8):
        tx, ty, a = tips[k]
        vp, vn = valleys[(k - 1) % 8], valleys[k]
        line([vp, (tx, ty), vn], max(2.0, R * 0.015), 245)
        line([(cx, cy), (tx, ty)], max(1.2, R * 0.008), 190)
    # small north finial diamond beyond the ring
    nt = R * 1.19
    line([(cx, cy - nt - R * 0.07), (cx + R * 0.045, cy - nt), (cx, cy - nt + R * 0.07),
          (cx - R * 0.045, cy - nt)], max(1.8, R * 0.012), 225, closed=True)
    # hub
    _ink_circle(art, cx, cy, R * 0.085, val=V(225))
    circ(R * 0.14, max(1.6, R * 0.012), 235)
    circ(R * 0.20, 1.1, 150)
    if labels:
        fs = int(round(R * 0.30))
        for ch, dx_, dy_ in [("N", 0, -R * 1.37), ("E", R * 1.36, 0), ("S", 0, R * 1.34), ("W", -R * 1.34, 0)]:
            ta = _text_alpha(art.shape[1], art.shape[0], ch, "EBGaramond", fs, cx + dx_, cy + dy_,
                             weight="SemiBold", anchor="mm")
            np.maximum(art, np.clip(ta * V(238), 0, 255).astype(np.uint8), out=art)


def _draw_ship(art, x, y, scale=1.0, angle=-9.0, val=245):
    """Original tiny antique chart ship marker (local coordinates -> rotated -> canvas)."""
    ca, sa = math.cos(math.radians(angle)), math.sin(math.radians(angle))

    def T(pts):
        out = []
        for px, py in pts:
            px *= scale
            py *= scale
            out.append((x + px * ca - py * sa, y + px * sa + py * ca))
        return out

    def poly(pts, wd, v, closed=False):
        _ink_poly(art, T(pts), wd * scale, int(v * val / 255.0), closed=closed)

    def fill(pts, v):
        _ink_fill_poly(art, T(pts), int(v * val / 255.0))

    # hull (crescent, raised stern & bow)
    hull = [(-44, 12), (-36, 26), (-12, 31), (18, 30), (40, 17), (50, 5), (36, 12), (14, 17),
            (-10, 18), (-32, 14)]
    fill(hull, 60)
    poly(hull, 3.4, 255, closed=True)
    # stern castle
    poly([(-38, 14), (-38, -1), (-22, -1), (-22, 15)], 2.6, 240, closed=True)
    # masts
    poly([(-8, 16), (-8, -56)], 3.0, 245)
    poly([(16, 16), (16, -44)], 2.8, 245)
    # bowsprit
    poly([(36, 8), (58, -10)], 2.6, 230)
    # sails (billowing curves)
    sail_big = catmull_rom([(-46, -42), (-22, -47), (-1, -44), (-3, -20), (-18, -12), (-42, -17), (-46, -42)], 8)
    fill(sail_big, 55)
    poly(sail_big, 2.8, 245, closed=True)
    sail_mid = catmull_rom([(-4, -36), (18, -40), (34, -34), (33, -11), (18, -7), (-2, -9), (-4, -36)], 8)
    fill(sail_mid, 45)
    poly(sail_mid, 2.8, 245, closed=True)
    # sail seams
    poly([(-25, -44), (-24, -14)], 1.6, 165)
    poly([(14, -38), (15, -9)], 1.6, 165)
    # pennant
    poly([(-8, -56), (-24, -61), (-9, -66)], 2.4, 235)
    # small flags at mastheads
    poly([(16, -44), (29, -47), (16, -51)], 2.2, 225)
    # wake & sea ticks
    for pts in [[(-56, 34), (-32, 38), (-8, 35)], [(0, 40), (22, 42), (44, 36)],
                [(50, 28), (66, 22)], [(-68, 24), (-56, 23)]]:
        poly(pts, 2.0, 185)


def make_cartography():
    t0 = time.time()
    W, H = 2048, 1536
    art = np.zeros((H, W), np.uint8)      # main sepia ink art
    rhumb = np.zeros((H, W), np.uint8)    # faint rhumb rays (attenuated in the centre)
    route = np.zeros((H, W), np.uint8)    # dashed route line
    ship = np.zeros((H, W), np.uint8)     # ship marker
    rng = np.random.default_rng(31415)

    # ---------------- neatline / chart border ----------------
    X0, Y0, X1, Y1 = 72.0, 72.0, W - 72.0, H - 72.0
    IX0, IY0, IX1, IY1 = 90.0, 90.0, W - 90.0, H - 90.0

    def wobbly_rect(x0, y0, x1, y1, seed, amp=1.8):
        base = [(x0, y0), (x1, y0), (x1, y1), (x0, y1), (x0, y0)]
        pts = _wobble(base, amp=amp, seed=seed, n_per=34)
        return pts
    _ink_poly(art, wobbly_rect(X0, Y0, X1, Y1, 1, 1.8), 3.4, 236, closed=True)
    _ink_poly(art, wobbly_rect(IX0, IY0, IX1, IY1, 2, 1.4), 1.7, 160, closed=True)
    # border ticks
    tmp = np.zeros_like(art)
    for x in np.arange(IX0 + 16, IX1 - 8, 32.0):
        major = (int((x - IX0) // 32) % 5 == 0)
        ln = 15 if major else 8
        v = 215 if major else 150
        yy_ = IY0 - 2
        cv2.line(tmp, (int(x * 16), int(yy_ * 16)), (int(x * 16), int((yy_ + ln) * 16)), v, 2 if major else 1, cv2.LINE_AA, shift=4)
        cv2.line(tmp, (int(x * 16), int((Y1 + 2) * 16)), (int(x * 16), int((Y1 - ln) * 16)), v, 2 if major else 1, cv2.LINE_AA, shift=4)
    for y in np.arange(IY0 + 16, IY1 - 8, 32.0):
        major = (int((y - IY0) // 32) % 5 == 0)
        ln = 15 if major else 8
        v = 215 if major else 150
        cv2.line(tmp, (int(IX0 * 16), int(y * 16)), (int((IX0 + ln) * 16), int(y * 16)), v, 2 if major else 1, cv2.LINE_AA, shift=4)
        cv2.line(tmp, (int(X1 * 16), int(y * 16)), (int((X1 - ln) * 16), int(y * 16)), v, 2 if major else 1, cv2.LINE_AA, shift=4)
    np.maximum(art, tmp, out=art)
    # corner lozenges
    for cxx, cyy in [(IX0, IY0), (IX1, IY0), (IX1, IY1), (IX0, IY1)]:
        pts = [(cxx, cyy - 14), (cxx + 14, cyy), (cxx, cyy + 14), (cxx - 14, cyy)]
        _ink_poly(art, pts, 2.4, 220, closed=True)
        _ink_circle(art, cxx, cyy, 3.6, val=210)

    # ---------------- rhumb line networks ----------------
    comp1 = (312.0, 1196.0, 172.0)
    c1x, c1y, R1 = comp1
    rect = (98.0, 98.0, W - 98.0, H - 98.0)
    tmp = np.zeros_like(rhumb)
    for k in range(32):
        ang = k * 2 * math.pi / 32
        end = _clip_ray(c1x, c1y, ang, *rect)
        if not end:
            continue
        major = (k % 4 == 0)
        v = 255 if major else 185
        wd = 2.0 if major else 1.35
        cv2.line(tmp, (int(c1x * 16), int(c1y * 16)), (int(end[0] * 16), int(end[1] * 16)), v, int(round(wd)), cv2.LINE_AA, shift=4)
    np.maximum(rhumb, tmp, out=rhumb)

    # ---------------- islands & coastlines ----------------
    islands = [
        # left landmass / islets (kept clear of compass rose below)
        (66, 500, 180, 270, 11, 36, 0.85),
        (326, 322, 72, 42, 12, 38, 1.0),
        (374, 438, 44, 27, 13, 30, 1.0),
        (305, 704, 88, 45, 14, 34, 1.0),
        (214, 866, 54, 30, 15, 38, 1.0),
        # top margin islets
        (718, 142, 66, 30, 21, 32, 1.0),
        (1452, 132, 48, 24, 22, 36, 1.0),
        # right landmass & keys
        (1970, 800, 254, 322, 31, 42, 0.9),
        (1848, 512, 46, 68, 32, 38, 1.0),
        (1768, 666, 56, 33, 33, 30, 1.0),
        (1708, 1150, 66, 42, 34, 34, 1.0),
        (1898, 1296, 102, 58, 35, 40, 1.0),
        (1706, 1358, 38, 23, 36, 28, 1.0),
        # bottom centre small rock
        (1190, 1398, 38, 20, 41, 32, 1.0),
    ]
    for (cx, cy, rx, ry, seed, hang, hs) in islands:
        pts = _island_poly(cx, cy, rx, ry, seed)
        c = np.array([cx, cy], np.float32)
        # shallow-water ripple rings (dashed)
        for sc, on, off, wd, v in [(1.065, 15, 9, 1.8, 92), (1.14, 10, 14, 1.4, 66)]:
            p2 = c + (pts - c) * sc
            _dash_closed(art, p2, on=on, off=off, width=wd, val=v)
        # interior hatching clipped to island
        hatch = _hatch_inside(W, H, pts, spacing=10.5 * hs, angle_deg=hang, width=1.15, val=122)
        np.maximum(art, hatch, out=art)
        # inner contour
        pin = c + (pts - c) * 0.82
        _ink_poly(art, np.vstack([pin, pin[:1]]), 1.5, 118, closed=True)
        # coastline (slightly doubled, hand-inked)
        _ink_poly(art, np.vstack([pts, pts[:1]]), 3.3, 250, closed=True)
        p_echo = c + (pts - c) * 1.006 + np.array([1.4, 1.2], np.float32)
        _ink_poly(art, np.vstack([p_echo, p_echo[:1]]), 1.2, 145, closed=True)
        # tiny interior hill humps for larger islands
        if rx * ry > 3000:
            for _ in range(3):
                hx = cx + rng.uniform(-0.45, 0.45) * rx
                hy = cy + rng.uniform(-0.45, 0.45) * ry
                s_ = 9 + 5 * rng.random()
                _ink_poly(art, [(hx - s_, hy + s_ * 0.5), (hx, hy - s_ * 0.5), (hx + s_, hy + s_ * 0.5)], 1.9, 165)

    # ---------------- compass roses ----------------
    _draw_compass_rose(art, c1x, c1y, R1, labels=True, tick_count=64)

    # ---------------- labels, stamps & soundings ----------------
    def label(text, x, y, fname, size, weight, tracking, val, rot=0.0, anchor="mm"):
        ta = _text_alpha(W, H, text, fname, size, x, y, weight=weight, tracking=tracking, anchor=anchor, rotate=rot)
        np.maximum(art, np.clip(ta * val, 0, 255).astype(np.uint8), out=art)

    label("N 31° 14′", 128, 111, "EBGaramond", 27, "SemiBold", 1.5, 228, anchor="lm")
    label("W 07° 42′", W - 152, 111, "EBGaramond", 27, "SemiBold", 1.5, 228, anchor="rm")
    label("GALE REACH", 332, 246, "EBGaramond", 29, "SemiBold", 5.0, 226, rot=-3.0)
    label("SABLE SHOAL", 300, 812, "EBGaramond", 25, "SemiBold", 4.0, 208, rot=-4.0)
    label("THE LANTERN KEYS", 1638, 566, "EBGaramond", 25, "SemiBold", 3.6, 226, rot=2.5)
    label("MOURNING DEEP", 1730, 1208, "EBGaramond", 25, "SemiBold", 4.0, 208, rot=-2.5)
    label("WRECKER'S PASSAGE", 1010, 1430, "EBGaramond", 23, "SemiBold", 6.0, 200)
    label("SHEET IV", 126, 1430, "EBGaramond", 19, "SemiBold", 4.0, 190, anchor="lm")
    # soundings
    for (sx, sy, txt) in [(404, 566, "12"), (396, 752, "7"), (420, 930, "9"), (1608, 832, "24"),
                          (1592, 1040, "31"), (1660, 1300, "18"), (1650, 268, "6"), (470, 1062, "14"),
                          (1650, 1085, "8")]:
        label(txt, sx, sy, "EBGaramond", 20, "Medium", 0.5, 150, rot=rng.uniform(-4, 4))
    # reef crosses & dots
    for (rx_, ry_) in [(466, 1002), (1376, 1386), (1608, 948), (582, 1376)]:
        _ink_poly(art, [(rx_ - 6, ry_ - 6), (rx_ + 6, ry_ + 6)], 2.0, 185)
        _ink_poly(art, [(rx_ - 6, ry_ + 6), (rx_ + 6, ry_ - 6)], 2.0, 185)
        _ink_circle(art, rx_ + 12, ry_, 1.6, val=165)
        _ink_circle(art, rx_ - 11, ry_ + 3, 1.4, val=150)

    # scale bar bottom-right
    sbx, sby = 1246.0, 1428.0
    _ink_poly(art, [(sbx, sby), (sbx + 216, sby)], 2.2, 205)
    for i in range(5):
        tx = sbx + 54 * i
        _ink_poly(art, [(tx, sby - 7), (tx, sby + 7)], 2.0, 205)
    _ink_fill_poly(art, [(sbx, sby - 4), (sbx + 54, sby - 4), (sbx + 54, sby + 4), (sbx, sby + 4)], val=175)
    _ink_fill_poly(art, [(sbx + 108, sby - 4), (sbx + 162, sby - 4), (sbx + 162, sby + 4), (sbx + 108, sby + 4)], val=175)
    label("0", sbx - 3, sby + 22, "EBGaramond", 17, "Medium", 0, 190)
    label("10", sbx + 108, sby + 22, "EBGaramond", 17, "Medium", 0, 190)
    label("20", sbx + 216, sby + 22, "EBGaramond", 17, "Medium", 0, 190)
    label("LEAGUES", sbx + 258, sby + 20, "EBGaramond", 16, "Medium", 3.0, 175, anchor="lm")

    # ---------------- dashed route, waypoints & ship ----------------
    route_ctrl = [(512, 1222), (640, 1296), (790, 1318), (960, 1298), (1120, 1318),
                  (1290, 1296), (1430, 1276), (1548, 1258), (1632, 1232)]
    rpts = _wobble(route_ctrl, amp=3.0, seed=77, n_per=34)
    _dash_curve(route, rpts, dash=34.0, gap=19.0, width=4.4, val=255)
    # start ring + destination target
    _ink_circle(route, 512, 1222, 11, val=255, width=3.2)
    _ink_circle(route, 512, 1222, 3.8, val=255)
    _ink_circle(route, 1632, 1232, 15, val=255, width=3.2)
    _ink_circle(route, 1632, 1232, 8.5, val=235, width=2.0)
    _ink_circle(route, 1632, 1232, 3.2, val=255)
    # intermediate waypoints
    for wx, wy in [(960, 1298), (1290, 1296)]:
        _ink_circle(route, wx, wy, 8.0, val=235, width=2.6)
        _ink_circle(route, wx, wy, 2.4, val=255)
    # small direction chevrons on the route
    si = np.concatenate([[0.0], np.cumsum(np.linalg.norm(np.diff(rpts, axis=0), axis=1))])
    for target_s in [0.20, 0.62]:
        ss_ = target_s * si[-1]
        idx = int(np.searchsorted(si, ss_))
        idx = min(max(idx, 3), len(rpts) - 4)
        p = rpts[idx]
        t = rpts[idx + 3] - rpts[idx - 3]
        t = t / (np.linalg.norm(t) + 1e-6)
        n = np.array([-t[1], t[0]])
        chev = [p - t * 9 + n * 10, p + t * 7, p - t * 9 - n * 10]
        _ink_poly(route, chev, 3.2, 240)
    # ship marker riding just above the route bend
    _draw_ship(ship, 838, 1238, scale=0.90, angle=-8.0, val=250)

    # ---------------- alpha assembly ----------------
    yy, xx = np.mgrid[0:H, 0:W].astype(np.float32)
    xn, yn = xx / (W - 1), yy / (H - 1)
    tcenter = np.sqrt(((xn - 0.5) / 0.58) ** 2 + ((yn - 0.46) / 0.50) ** 2)
    protect = 1.0 - 0.62 * smoothstep(0.62, 0.20, tcenter)
    fade = 0.80 + 0.34 * fbm(W, H, 9101, base=(30, 22), octaves=4)
    fine = 0.88 + 0.16 * fbm(W, H, 9102, base=(130, 98), octaves=2)

    main_a = (art.astype(np.float32) / 255.0) * 0.455 * fade * fine * (0.88 + 0.12 * protect)
    rhumb_a = (rhumb.astype(np.float32) / 255.0) * 0.155 * fade * protect
    route_fade = 0.86 + 0.22 * fbm(W, H, 9103, base=(36, 26), octaves=3)
    route_a = (route.astype(np.float32) / 255.0) * 0.68 * route_fade
    ship_a = (ship.astype(np.float32) / 255.0) * 0.80 * (0.88 + 0.16 * fade)

    ink_col = mix(P("muted_ink"), P("main_ink"), 0.14)
    route_col = mix(P("aged_gold"), P("muted_ink"), 0.42)
    ship_col = mix(P("muted_ink"), P("main_ink"), 0.28)

    premul = np.zeros((H, W, 3), np.float32)
    alpha = np.zeros((H, W), np.float32)
    premul, alpha = over(premul, alpha, ink_col, rhumb_a)
    premul, alpha = over(premul, alpha, ink_col, main_a)
    premul, alpha = over(premul, alpha, route_col, route_a)
    premul, alpha = over(premul, alpha, ship_col, ship_a)

    img = premul_to_image(premul, alpha)
    path = save_png(img, "CartographyOverlay.png")
    print(f"[cartography] {path.name} {img.size} {path.stat().st_size/1e6:.2f} MB ({time.time()-t0:.1f}s)")
    return img


# ============================================================================
# 5. Reusable ornaments: RouteLine, CompassMarker, ButtonDivider, ButtonSelectionMarker, Vignette
# ============================================================================
def make_route_line():
    t0 = time.time()
    W, H = 1024, 256
    ctrl = [(78, 166), (205, 204), (352, 118), (512, 152), (672, 118), (822, 94), (944, 108)]
    pts = catmull_rom(ctrl, 70)
    seg = np.linalg.norm(np.diff(pts, axis=0), axis=1)
    s = np.concatenate([[0.0], np.cumsum(seg)])
    total = float(s[-1])

    def at(sv):
        return np.array([np.interp(sv, s, pts[:, 0]), np.interp(sv, s, pts[:, 1])], np.float32)

    dash_mask = np.zeros((H, W), np.float32)
    pos = 30.0
    dash_len, gap_len = 44.0, 24.0
    while pos < total - 40.0:
        a, b = pos, min(pos + dash_len, total - 40.0)
        n = max(10, int((b - a) / 2.2))
        sv = np.linspace(a, b, n)
        seg_pts = np.stack([np.interp(sv, s, pts[:, 0]), np.interp(sv, s, pts[:, 1])], 1)
        u = np.linspace(0, 1, n)
        rad = 5.7 * np.sin(clip01(u * 0.98 + 0.01) * math.pi) ** 0.12
        dash_mask = np.maximum(dash_mask, mask_variable_stroke(W, H, seg_pts, rad, ss=2))
        pos += dash_len + gap_len

    # start waypoint ring and destination arrowhead
    p0 = at(26.0)
    ring = clip01(mask_ellipse(W, H, p0[0], p0[1], 15.0, 15.0, ss=2) -
                  mask_ellipse(W, H, p0[0], p0[1], 8.2, 8.2, ss=2))
    dot0 = mask_ellipse(W, H, p0[0], p0[1], 3.8, 3.8, ss=2)
    pe = at(total - 26.0)
    pe_prev = at(total - 46.0)
    tdir = pe - pe_prev
    tdir /= (np.linalg.norm(tdir) + 1e-6)
    ndir = np.array([-tdir[1], tdir[0]], np.float32)
    tip = pe + tdir * 20.0
    c1 = pe - tdir * 6.0 + ndir * 15.0
    c2 = pe - tdir * 6.0 - ndir * 15.0
    arrow = mask_polygon(W, H, [tuple(tip), tuple(c1), tuple(pe - tdir * 1.5), tuple(c2)], ss=2)
    body = np.maximum(dash_mask, ring)
    body = np.maximum(body, arrow)
    all_mask = np.maximum(body, dot0)

    premul = np.zeros((H, W, 3), np.float32)
    alpha = np.zeros((H, W), np.float32)
    ink = P("main_ink")
    premul, alpha = over(premul, alpha, ink, drop_shadow_alpha(all_mask, offset=(0, 6), blur=6.0, opacity=0.48))
    premul, alpha = over(premul, alpha, ink, blur_mask(dilate_mask(body, 5.0), 0.55))
    # inner dot gets its own small keyline so the gap in the ring reads clean
    premul, alpha = over(premul, alpha, ink, dilate_mask(dot0, 3.4))

    grad = band_vgradient(H, W, 30, 230, [
        (0.0, mix(P("light_gold"), WHITE_WARM, 0.34)),
        (0.30, P("light_gold")),
        (0.62, P("aged_gold")),
        (1.0, mix(P("aged_gold"), P("dark_wood"), 0.34))])
    hi_m, lo_m = bevel_light(body, None, None, hi_amt=0.56, lo_amt=0.5, shift=(2, 3), blur=1.2)
    fill = clip01(grad * (1.0 + hi_m[..., None] * 0.52) * (1.0 - lo_m[..., None] * 0.5))
    premul, alpha = over(premul, alpha, fill, blur_mask(body, 0.35))
    premul, alpha = over(premul, alpha, P("light_gold"), dot0)

    img = premul_to_image(premul, alpha)
    path = save_png(img, "RouteLine.png")
    print(f"[route] {path.name} {img.size} {path.stat().st_size/1e6:.2f} MB ({time.time()-t0:.1f}s)")
    return img


def make_compass_marker():
    t0 = time.time()
    S = 512
    cx = cy = 256.0
    premul = np.zeros((S, S, 3), np.float32)
    alpha = np.zeros((S, S), np.float32)
    ink = P("main_ink")

    # slender two-tone brass needle (north up)
    tipN, tipS = (cx, 54.0), (cx, 458.0)
    shN_r, shN_l = (cx + 46.0, 264.0), (cx - 46.0, 264.0)
    shS_r, shS_l = (cx + 42.0, 252.0), (cx - 42.0, 252.0)
    cN, cS = (cx, 294.0), (cx, 222.0)
    n_left = mask_polygon(S, S, [tipN, shN_l, cN], ss=2)
    n_right = mask_polygon(S, S, [tipN, shN_r, cN], ss=2)
    s_left = mask_polygon(S, S, [tipS, shS_l, cS], ss=2)
    s_right = mask_polygon(S, S, [tipS, shS_r, cS], ss=2)
    needle_all = np.maximum(np.maximum(n_left, n_right), np.maximum(s_left, s_right))

    # outer brass ring + engraved ticks
    r_out, r_in = 192.0, 176.0
    ring = clip01(mask_ellipse(S, S, cx, cy, r_out, r_out, ss=2) - mask_ellipse(S, S, cx, cy, r_in, r_in, ss=2))
    ticks = np.zeros((S, S), np.float32)
    for k in range(32):
        a = k * 2 * math.pi / 32
        rr0, rr1 = 158.0, (172.0 if k % 4 == 0 else 165.0)
        ticks = np.maximum(ticks, mask_line_pts(S, S, [
            (cx + rr0 * math.cos(a), cy + rr0 * math.sin(a)),
            (cx + rr1 * math.cos(a), cy + rr1 * math.sin(a))], 3.2 if k % 4 == 0 else 2.0, ss=2))
    studs = np.zeros((S, S), np.float32)
    for k in range(4):
        a = k * math.pi / 2 + math.pi / 4
        sx, sy = cx + 184.0 * math.cos(a), cy + 184.0 * math.sin(a)
        studs = np.maximum(studs, mask_polygon(S, S, [
            (sx, sy - 9), (sx + 9, sy), (sx, sy + 9), (sx - 9, sy)], ss=2))
    silhouette = np.maximum(np.maximum(ring, needle_all), studs)

    # contact shadow + global ink keyline
    premul, alpha = over(premul, alpha, mix(P("dark_wood"), ink, 0.35),
                         drop_shadow_alpha(silhouette, offset=(0, 8), blur=9.0, opacity=0.44))
    premul, alpha = over(premul, alpha, ink, blur_mask(dilate_mask(silhouette, 6.5), 0.55))

    # ring
    ring_rgb = rgradient(S, S, cx - 110, cy - 125, 330, 330, [
        (0.0, mix(P("light_gold"), WHITE_WARM, 0.34)),
        (0.30, P("light_gold")), (0.62, P("aged_gold")),
        (1.0, mix(P("aged_gold"), P("dark_wood"), 0.42))])
    hi_m, lo_m = bevel_light(ring, None, None, hi_amt=0.62, lo_amt=0.56, shift=(3, 4), blur=1.8)
    ring_rgb = clip01(ring_rgb * (1.0 + hi_m[..., None] * 0.5) * (1.0 - lo_m[..., None] * 0.45))
    premul, alpha = over(premul, alpha, ring_rgb, ring)
    premul, alpha = over(premul, alpha, mix(P("aged_gold"), P("dark_wood"), 0.55), ticks * 0.62)
    # re-open the ring center to transparency
    alpha *= (1.0 - clip01(mask_ellipse(S, S, cx, cy, r_in - 2.0, r_in - 2.0, ss=2)))
    premul *= (1.0 - clip01(mask_ellipse(S, S, cx, cy, r_in - 2.0, r_in - 2.0, ss=2)))[..., None]
    # ticks sit inside the opening, so draw them again above the cut
    premul, alpha = over(premul, alpha, mix(P("aged_gold"), P("dark_wood"), 0.40), ticks * 0.78)
    # studs
    premul, alpha = over(premul, alpha, ink, dilate_mask(studs, 3.2))
    premul, alpha = over(premul, alpha, P("light_gold"), studs)

    # needle keyline, then faceted fills
    premul, alpha = over(premul, alpha, ink, blur_mask(dilate_mask(needle_all, 5.8), 0.55))
    n_left_rgb = band_vgradient(S, S, 54, 300, [
        (0.0, mix(P("parchment_highlight"), WHITE_CREAM, 0.36)),
        (0.34, P("parchment_highlight")), (0.68, P("light_gold")), (1.0, P("aged_gold"))])
    n_right_rgb = band_vgradient(S, S, 54, 300, [
        (0.0, P("light_gold")), (0.42, P("aged_gold")),
        (0.82, mix(P("aged_gold"), P("warm_amber"), 0.30)),
        (1.0, mix(P("aged_gold"), P("dark_wood"), 0.34))])
    s_left_rgb = band_vgradient(S, S, 220, 458, [
        (0.0, P("light_gold")), (0.45, P("aged_gold")),
        (1.0, mix(P("aged_gold"), P("warm_amber"), 0.18))])
    s_right_rgb = band_vgradient(S, S, 220, 458, [
        (0.0, P("aged_gold")), (0.55, mix(P("aged_gold"), P("dark_wood"), 0.22)),
        (1.0, mix(P("aged_gold"), P("dark_wood"), 0.48))])

    def facet(mask, rgb, shrink=2.4):
        m = erode_mask(mask, shrink) * mask
        hi_, lo_ = bevel_light(m, None, None, hi_amt=0.55, lo_amt=0.45, shift=(2, 3), blur=1.4)
        r2 = clip01(rgb * (1.0 + hi_[..., None] * 0.48) * (1.0 - lo_[..., None] * 0.48))
        return m, r2
    for m_, rgb_ in [(n_left, n_left_rgb), (n_right, n_right_rgb), (s_left, s_left_rgb), (s_right, s_right_rgb)]:
        fm, frgb = facet(m_, rgb_)
        premul, alpha = over(premul, alpha, frgb, fm)
    # crisp dark centre ridge
    ridge = mask_line_pts(S, S, [(cx, 64), (cx, 292)], 2.0, ss=2)
    premul, alpha = over(premul, alpha, ink, ridge * 0.45)

    # brass hub + warm amber jewel
    hub = mask_ellipse(S, S, cx, cy, 48.0, 48.0, ss=2)
    premul, alpha = over(premul, alpha, ink, dilate_mask(hub, 5.0))
    hub_rgb = rgradient(S, S, cx - 15, cy - 17, 85, 85, [
        (0.0, mix(P("light_gold"), WHITE_WARM, 0.36)), (0.32, P("light_gold")),
        (0.70, P("aged_gold")), (1.0, mix(P("aged_gold"), P("dark_wood"), 0.45))])
    premul, alpha = over(premul, alpha, hub_rgb, hub)
    h_in = mask_ring(S, S, cx, cy, 38.0, 34.0, ss=2)
    premul, alpha = over(premul, alpha, mix(P("aged_gold"), P("dark_wood"), 0.5), h_in * 0.72)
    gem = mask_ellipse(S, S, cx, cy, 21.0, 21.0, ss=2)
    premul, alpha = over(premul, alpha, ink, dilate_mask(gem, 3.4))
    gem_rgb = rgradient(S, S, cx - 6, cy - 7, 32, 32, [
        (0.0, mix(P("warm_amber"), P("parchment_highlight"), 0.55)),
        (0.42, mix(P("warm_amber"), P("light_gold"), 0.25)),
        (0.80, P("warm_amber")), (1.0, mix(P("warm_amber"), P("dark_wood"), 0.50))])
    premul, alpha = over(premul, alpha, gem_rgb, gem)
    sp = mask_ellipse(S, S, cx - 7, cy - 8, 5.5, 3.6, ss=2) * gem
    premul, alpha = over(premul, alpha, P("parchment_highlight"), sp * 0.85)

    img = premul_to_image(premul, alpha)
    path = save_png(img, "CompassMarker.png")
    print(f"[marker] {path.name} {img.size} {path.stat().st_size/1e6:.2f} MB ({time.time()-t0:.1f}s)")
    return img


def _gold_ornament_finish(mask: np.ndarray, W: int, H: int, ink_px: float, y0: float, y1: float,
                          shadow_blur: float, shadow_dy: int):
    premul = np.zeros((H, W, 3), np.float32)
    alpha = np.zeros((H, W), np.float32)
    ink = P("main_ink")
    ink_deep = mix(P("dark_wood"), ink, 0.35)
    premul, alpha = over(premul, alpha, ink_deep,
                         drop_shadow_alpha(mask, offset=(0, shadow_dy), blur=shadow_blur, opacity=0.42))
    premul, alpha = over(premul, alpha, ink, blur_mask(dilate_mask(mask, ink_px), 0.55))
    grad = band_vgradient(H, W, y0, y1, [
        (0.0, mix(P("light_gold"), WHITE_WARM, 0.34)),
        (0.30, P("light_gold")),
        (0.62, P("aged_gold")),
        (1.0, mix(P("aged_gold"), P("dark_wood"), 0.30))])
    hi_m, lo_m = bevel_light(mask, None, None, hi_amt=0.5, lo_amt=0.45, shift=(1, 2), blur=1.0)
    rgb = clip01(grad * (1.0 + hi_m[..., None] * 0.45) * (1.0 - lo_m[..., None] * 0.48))
    premul, alpha = over(premul, alpha, rgb, blur_mask(mask, 0.3))
    return premul, alpha


def make_button_divider():
    t0 = time.time()
    W, H, cy = 1024, 72, 36.0
    mask = np.zeros((H, W), np.float32)
    cx = W / 2.0
    # tapered flanking rules
    for side in (-1, 1):
        xs = np.linspace(cx + side * 34.0, cx + side * 458.0, 160)
        u = np.linspace(0.0, 1.0, len(xs))
        # monotonic taper: thick near the centre, thin at the outer end
        rad = 0.65 + 2.45 * (1.0 - u) ** 0.72 * (0.35 + 0.65 * np.sin(clip01(u * 6.0) * math.pi * 0.5))
        ys = np.full(len(xs), cy)
        mask = np.maximum(mask, mask_variable_stroke(W, H, np.stack([xs, ys], 1), rad, ss=2))
        # outer diamond finial + dot
        fx = cx + side * 474.0
        mask = np.maximum(mask, mask_polygon(W, H, [
            (fx, cy - 8), (fx + 8, cy), (fx, cy + 8), (fx - 8, cy)], ss=2))
        dx_ = cx + side * 496.0
        mask = np.maximum(mask, mask_ellipse(W, H, dx_, cy, 3.4, 3.4, ss=2))
        # small inter-dot near centre
        mask = np.maximum(mask, mask_ellipse(W, H, cx + side * 30.0, cy, 3.0, 3.0, ss=2))

    # central open diamond cartouche with inner jewel
    outer = mask_polygon(W, H, [(cx, cy - 29), (cx + 25, cy), (cx, cy + 29), (cx - 25, cy)], ss=2)
    inner_cut = mask_polygon(W, H, [(cx, cy - 16), (cx + 14, cy), (cx, cy + 16), (cx - 14, cy)], ss=2)
    frame = clip01(outer - inner_cut)
    jewel = mask_polygon(W, H, [(cx, cy - 7.5), (cx + 7.5, cy), (cx, cy + 7.5), (cx - 7.5, cy)], ss=2)
    mask = np.maximum(mask, frame)
    mask = np.maximum(mask, jewel)

    premul, alpha = _gold_ornament_finish(mask, W, H, ink_px=3.8, y0=cy - 32, y1=cy + 32,
                                          shadow_blur=4.5, shadow_dy=3)
    # warm amber jewel center
    jc = mask_polygon(W, H, [(cx, cy - 5.5), (cx + 5.5, cy), (cx, cy + 5.5), (cx - 5.5, cy)], ss=2)
    premul, alpha = over(premul, alpha, P("warm_amber"), jc)
    img = premul_to_image(premul, alpha)
    path = save_png(img, "ButtonDivider.png")
    print(f"[divider] {path.name} {img.size} {path.stat().st_size/1e6:.2f} MB ({time.time()-t0:.1f}s)")
    return img


def make_button_selection_marker():
    t0 = time.time()
    W, H, cy = 768, 84, 42.0
    cx = W / 2.0
    mask = np.zeros((H, W), np.float32)

    # long thin antique-gold rules that curl upward at both ends
    for side in (-1, 1):
        xs = np.linspace(cx + side * 48.0, cx + side * 330.0, 180)
        u = np.linspace(0.0, 1.0, len(xs))
        rad = 0.7 + 2.0 * (1.0 - u) ** 0.75 * (0.35 + 0.65 * np.sin(clip01(u * 6.0) * math.pi * 0.5))
        mask = np.maximum(mask, mask_variable_stroke(W, H, np.stack([xs, np.full_like(xs, cy)], 1), rad, ss=2))
        # outward rising scroll tail
        tail = catmull_rom([
            (cx + side * 326.0, cy), (cx + side * 354.0, cy - 2.0),
            (cx + side * 380.0, cy - 10.0), (cx + side * 398.0, cy - 22.0),
            (cx + side * 408.0, cy - 31.0)
        ], 20)
        ut = np.linspace(0, 1, len(tail))
        rt = np.maximum(2.4 * (1.0 - ut) ** 0.8, 0.55)
        mask = np.maximum(mask, mask_variable_stroke(W, H, tail, rt, ss=2))
        # outer accent dot
        mask = np.maximum(mask, mask_ellipse(W, H, cx + side * 416.0, cy - 34.0, 2.8, 2.8, ss=2))
        # inner pair of dots beside the star
        mask = np.maximum(mask, mask_ellipse(W, H, cx + side * 40.0, cy, 2.8, 2.8, ss=2))

    # central 8-point compass star
    star_pts = []
    for k in range(16):
        ang = -math.pi / 2 + k * math.pi / 8
        rr = 31.0 if k % 4 == 0 else (13.5 if k % 4 == 2 else 6.5)
        star_pts.append((cx + rr * math.cos(ang), cy + rr * math.sin(ang)))
    star = mask_polygon(W, H, star_pts, ss=2)
    mask = np.maximum(mask, star)

    premul, alpha = _gold_ornament_finish(mask, W, H, ink_px=3.6, y0=cy - 36, y1=cy + 36,
                                          shadow_blur=5.0, shadow_dy=3)
    # small amber boss at the star centre
    boss = mask_ellipse(W, H, cx, cy, 4.6, 4.6, ss=2)
    premul, alpha = over(premul, alpha, P("warm_amber"), boss)
    img = premul_to_image(premul, alpha)
    path = save_png(img, "ButtonSelectionMarker.png")
    print(f"[selector] {path.name} {img.size} {path.stat().st_size/1e6:.2f} MB ({time.time()-t0:.1f}s)")
    return img


def make_vignette():
    t0 = time.time()
    W, H = 1920, 1080
    yy, xx = np.mgrid[0:H, 0:W].astype(np.float32)
    xn, yn = xx / (W - 1), yy / (H - 1)
    t = np.sqrt(((xn - 0.5) / 0.66) ** 2 + ((yn - 0.485) / 0.60) ** 2)
    warp = (fbm(W, H, 401, base=(4, 3), octaves=3) - 0.5) * 0.10
    tw = t + warp
    a = smoothstep(0.52, 1.16, tw) ** 1.22 * 0.90
    # a little extra weight in the extreme corners and top/bottom edges
    corner_extra = smoothstep(0.95, 1.30, tw) * 0.10
    edge_band = (smoothstep(0.80, 1.0, np.abs(yn - 0.5) * 2.0) * 0.07 +
                 smoothstep(0.86, 1.0, np.abs(xn - 0.5) * 2.0) * 0.06)
    a = clip01(a + corner_extra + edge_band)
    col = mix(P("deep_teal"), P("midnight"), smoothstep(0.48, 1.02, tw))
    # cool moon-teal whisper on the upper-right rim
    moon = smoothstep(0.25, 0.75, xn) * smoothstep(0.55, 0.02, yn) * 0.16
    col = mix(col, mix(P("deep_teal"), P("moon_teal"), 0.35), moon)
    img = premul_to_image(col * a[..., None], a)
    path = save_png(img, "Vignette.png")
    print(f"[vignette] {path.name} {img.size} {path.stat().st_size/1e6:.2f} MB ({time.time()-t0:.1f}s)")
    return img


# ============================================================================
# 6. FrameOrnament.png (top-left carved wood & brass corner bracket, 512x512)
# ============================================================================
def make_frame_ornament():
    t0 = time.time()
    S = 512
    cx = cy = 66.0
    premul = np.zeros((S, S, 3), np.float32)
    alpha = np.zeros((S, S), np.float32)
    ink = P("main_ink")
    ink_deep = mix(P("dark_wood"), ink, 0.30)

    # geometry: L-shaped frame band (top & left), outer margin 6, thickness 62
    outer_a, outer_b = 6.0, 504.0
    inner = 76.0
    block = 124.0

    top_band = mask_polygon(S, S, [(outer_a, outer_a), (outer_b, outer_a), (outer_b, inner), (outer_a, inner)], ss=2)
    left_band = mask_polygon(S, S, [(outer_a, outer_a), (inner, outer_a), (inner, outer_b), (outer_a, outer_b)], ss=2)
    wood_l = np.maximum(top_band, left_band)

    # contact shadow (casts softly onto the chart inside the frame)
    premul, alpha = over(premul, alpha, ink_deep,
                         drop_shadow_alpha(wood_l, offset=(5, 6), blur=7.0, opacity=0.42))
    # outer ink keyline
    premul, alpha = over(premul, alpha, ink, blur_mask(dilate_mask(wood_l, 5.5), 0.55))

    # wood field with diagonal lighting, grain and bevel
    yy, xx = np.mgrid[0:S, 0:S].astype(np.float32)
    wood_base = rgradient(S, S, 10, 10, 560, 560, [
        (0.0, mix(P("secondary_wood"), P("parchment_shadow"), 0.16)),
        (0.28, P("secondary_wood")),
        (0.62, mix(P("dark_wood"), P("secondary_wood"), 0.45)),
        (1.0, P("dark_wood"))])
    gn1 = fbm(S, S, 771, base=(6, 42), octaves=3) - 0.5
    gn2 = fbm(S, S, 772, base=(42, 6), octaves=3) - 0.5
    grain_h = np.sin(yy * 0.95 + gn1 * 15.0)
    grain_v = np.sin(xx * 0.95 + gn2 * 15.0)
    grain = np.where(yy < 150, grain_h, np.where(xx < 150, grain_v, (grain_h + grain_v) * 0.5))
    wood_rgb = clip01(wood_base * (1.0 + grain[..., None] * 0.065 + gn1[..., None] * 0.10))
    hi_m, lo_m = bevel_light(wood_l, None, None, hi_amt=0.62, lo_amt=0.55, shift=(3, 4), blur=2.0)
    wood_rgb = clip01(wood_rgb * (1.0 + hi_m[..., None] * 0.9) * (1.0 - lo_m[..., None] * 0.6))
    premul, alpha = over(premul, alpha, wood_rgb, wood_l)
    # outer highlight bevel + inner shadow line
    outer_hi = clip01(wood_l - shift2d(blur_mask(wood_l, 1.6), 4, 4)) * wood_l
    premul, alpha = over(premul, alpha, mix(P("secondary_wood"), P("parchment_shadow"), 0.35), outer_hi * 0.55)
    # carved recessed groove along the band centre
    groove = np.zeros((S, S), np.float32)
    groove = np.maximum(groove, mask_line_pts(S, S, [(128, 47), (498, 47)], 3.0, ss=2))
    groove = np.maximum(groove, mask_line_pts(S, S, [(47, 128), (47, 498)], 3.0, ss=2))
    premul, alpha = over(premul, alpha, ink_deep, groove * 0.62)
    groove_hi = np.maximum(mask_line_pts(S, S, [(128, 50.5), (498, 50.5)], 1.4, ss=2),
                           mask_line_pts(S, S, [(50.5, 128), (50.5, 498)], 1.4, ss=2))
    premul, alpha = over(premul, alpha, mix(P("secondary_wood"), P("parchment_shadow"), 0.30), groove_hi * 0.46)

    # ---------------- raised corner block ----------------
    block_mask = mask_polygon(S, S, [(outer_a, outer_a), (block, outer_a), (block, block), (outer_a, block)], ss=2)
    # slightly lighter inset face
    premul, alpha = over(premul, alpha, ink_deep, dilate_mask(block_mask, 2.4) * 0.85)
    block_rgb = rgradient(S, S, 18, 18, 240, 240, [
        (0.0, mix(P("secondary_wood"), P("parchment_shadow"), 0.24)),
        (0.36, P("secondary_wood")),
        (0.78, mix(P("secondary_wood"), P("dark_wood"), 0.55)),
        (1.0, P("dark_wood"))])
    block_rgb = clip01(block_rgb * (1.0 + grain[..., None] * 0.055))
    hi_b, lo_b = bevel_light(block_mask, None, None, hi_amt=0.65, lo_amt=0.55, shift=(3, 4), blur=2.2)
    block_rgb = clip01(block_rgb * (1.0 + hi_b[..., None] * 0.85) * (1.0 - lo_b[..., None] * 0.62))
    premul, alpha = over(premul, alpha, block_rgb, block_mask)

    # brass frame around block face
    def rrect_mask(x0, y0, x1, y1, rad):
        im = Image.new("L", (S * 2, S * 2), 0)
        ImageDraw.Draw(im).rounded_rectangle([x0 * 2, y0 * 2, x1 * 2, y1 * 2], radius=rad * 2, fill=255)
        return np.asarray(im.resize((S, S), Image.Resampling.LANCZOS), np.float32) / 255.0
    bf_out = rrect_mask(16, 16, 114, 114, 11)
    bf_in = rrect_mask(22, 22, 108, 108, 7)
    brass_block_frame = clip01(bf_out - bf_in)
    premul, alpha = over(premul, alpha, ink, dilate_mask(brass_block_frame, 3.0) * 0.95)
    brass_grad_full = rgradient(S, S, 40, 30, 620, 620, [
        (0.0, mix(P("light_gold"), WHITE_WARM, 0.36)), (0.28, P("light_gold")),
        (0.62, P("aged_gold")), (1.0, mix(P("aged_gold"), P("dark_wood"), 0.40))])
    premul, alpha = over(premul, alpha, brass_grad_full, brass_block_frame)

    # ---------------- brass inner edge strip ----------------
    strip = np.zeros((S, S), np.float32)
    strip = np.maximum(strip, mask_polygon(S, S, [(124, 63), (504, 63), (504, 76), (124, 76)], ss=2))
    strip = np.maximum(strip, mask_polygon(S, S, [(63, 124), (76, 124), (76, 504), (63, 504)], ss=2))
    # small tapered spear ends
    strip = np.maximum(strip, mask_polygon(S, S, [(124, 63), (134, 69.5), (124, 76)], ss=2))
    strip = np.maximum(strip, mask_polygon(S, S, [(63, 124), (69.5, 134), (76, 124)], ss=2))
    premul, alpha = over(premul, alpha, ink, blur_mask(dilate_mask(strip, 4.0), 0.55))
    strip_grad = band_vgradient(S, S, 56, 504, [
        (0.0, mix(P("light_gold"), WHITE_WARM, 0.34)), (0.22, P("light_gold")),
        (0.60, P("aged_gold")), (1.0, mix(P("aged_gold"), P("dark_wood"), 0.34))])
    # add horizontal lighting to vertical leg
    strip_rgb = np.where((xx < 90)[..., None], strip_grad, strip_grad)
    hi_s, lo_s = bevel_light(strip, None, None, hi_amt=0.55, lo_amt=0.5, shift=(2, 2), blur=1.2)
    strip_rgb = clip01(strip_rgb * (1.0 + hi_s[..., None] * 0.45) * (1.0 - lo_s[..., None] * 0.45))
    premul, alpha = over(premul, alpha, strip_rgb, strip)

    # ---------------- brass wave filigree on bands ----------------
    fil = np.zeros((S, S), np.float32)
    # top band: spiral curl near the medallion, then a long rolling wave that tapers
    sp = _spiral_pts(136.0, 34.0, 15.0, 4.0, 0.2, 0.2 + 1.05 * 2 * math.pi, n=64)
    tt = np.linspace(0, 1, len(sp))
    fil = np.maximum(fil, mask_variable_stroke(S, S, sp, np.maximum(6.6 * (1 - 0.72 * tt), 1.4), ss=2))
    xs = np.linspace(150.0, 476.0, 220)
    u = (xs - 150.0) / (476.0 - 150.0)
    ys = 34.0 + 9.5 * np.sin(u * 2 * math.pi * 2.0 + 0.35) * (0.35 + 0.65 * np.sin(clip01(u * 1.04) * math.pi) ** 0.5)
    rad = 0.7 + 5.4 * np.sin(clip01(u * 0.97 + 0.01) * math.pi) ** 0.5
    fil = np.maximum(fil, mask_variable_stroke(S, S, np.stack([xs, ys], 1), rad, ss=2))
    # mirrored on the left band (swap x/y)
    spL = _spiral_pts(34.0, 136.0, 15.0, 4.0, math.pi / 2 - 0.2, math.pi / 2 - 0.2 - 1.05 * 2 * math.pi, n=64)
    fil = np.maximum(fil, mask_variable_stroke(S, S, spL, np.maximum(6.6 * (1 - 0.72 * tt), 1.4), ss=2))
    ys2 = np.linspace(150.0, 476.0, 220)
    u2 = (ys2 - 150.0) / (476.0 - 150.0)
    xs2 = 34.0 + 9.5 * np.sin(u2 * 2 * math.pi * 2.0 + 0.35) * (0.35 + 0.65 * np.sin(clip01(u2 * 1.04) * math.pi) ** 0.5)
    fil = np.maximum(fil, mask_variable_stroke(S, S, np.stack([xs2, ys2], 1), rad, ss=2))
    # end diamonds on the filigree
    for fx, fy in [(486, 34), (34, 486)]:
        fil = np.maximum(fil, mask_polygon(S, S, [(fx, fy - 7), (fx + 7, fy), (fx, fy + 7), (fx - 7, fy)], ss=2))
    premul, alpha = over(premul, alpha, ink, blur_mask(dilate_mask(fil, 3.4), 0.5))
    hi_f, lo_f = bevel_light(fil, None, None, hi_amt=0.55, lo_amt=0.45, shift=(1, 2), blur=0.9)
    fil_rgb = clip01(brass_grad_full * (1.0 + hi_f[..., None] * 0.5) * (1.0 - lo_f[..., None] * 0.5))
    premul, alpha = over(premul, alpha, fil_rgb, fil)

    # ---------------- compass medallion at corner ----------------
    m_out = mask_ellipse(S, S, cx, cy, 38.0, 38.0, ss=3)
    premul, alpha = over(premul, alpha, ink, dilate_mask(m_out, 4.0))
    premul, alpha = over(premul, alpha, brass_grad_full, m_out)
    m_bevel_hi, m_bevel_lo = bevel_light(m_out, None, None, hi_amt=0.6, lo_amt=0.55, shift=(2, 3), blur=1.6)
    premul, alpha = over(premul, alpha, WHITE_WARM, m_bevel_hi * 0.42)
    premul, alpha = over(premul, alpha, P("dark_wood"), m_bevel_lo * 0.40)
    en_disc = mask_ellipse(S, S, cx, cy, 28.0, 28.0, ss=3)
    premul, alpha = over(premul, alpha, ink, dilate_mask(en_disc, 2.4))
    en_rgb = rgradient(S, S, cx - 9, cy - 10, 46, 46, [
        (0.0, mix(P("deep_teal"), P("moon_teal"), 0.24)), (0.55, P("deep_teal")), (1.0, P("midnight"))])
    premul, alpha = over(premul, alpha, en_rgb, en_disc)
    # tiny 8-point compass star
    star_pts = []
    for k in range(16):
        ang = -math.pi / 2 + k * math.pi / 8
        rr = 25.0 if k % 4 == 0 else (13.0 if k % 4 == 2 else 6.2)
        star_pts.append((cx + rr * math.cos(ang), cy + rr * math.sin(ang)))
    starm = mask_polygon(S, S, star_pts, ss=3)
    premul, alpha = over(premul, alpha, ink, dilate_mask(starm, 2.2))
    sgrad = band_vgradient(S, S, cy - 25, cy + 25, [
        (0.0, mix(P("parchment_highlight"), WHITE_CREAM, 0.25)), (0.42, P("light_gold")),
        (0.75, P("aged_gold")), (1.0, mix(P("aged_gold"), P("warm_amber"), 0.20))])
    premul, alpha = over(premul, alpha, sgrad, starm)
    boss = mask_ellipse(S, S, cx, cy, 6.8, 6.8, ss=3)
    premul, alpha = over(premul, alpha, ink, dilate_mask(boss, 1.8))
    premul, alpha = over(premul, alpha, P("warm_amber"), boss)
    premul, alpha = over(premul, alpha, P("parchment_highlight"),
                         mask_ellipse(S, S, cx - 2.0, cy - 2.2, 2.2, 1.5, ss=3) * 0.8)

    # rivets in the block corners
    for rx_, ry_ in [(27, 27), (103, 27), (27, 103), (103, 103)]:
        rm = mask_ellipse(S, S, rx_, ry_, 4.6, 4.6, ss=3)
        premul, alpha = over(premul, alpha, ink, dilate_mask(rm, 2.0))
        premul, alpha = over(premul, alpha, P("light_gold"), rm)
        premul, alpha = over(premul, alpha, P("parchment_highlight"),
                             mask_ellipse(S, S, rx_ - 1.3, ry_ - 1.4, 1.6, 1.1, ss=3) * 0.75)

    img = premul_to_image(premul, alpha)
    path = save_png(img, "FrameOrnament.png")
    print(f"[frame] {path.name} {img.size} {path.stat().st_size/1e6:.2f} MB ({time.time()-t0:.1f}s)")
    return img


# ============================================================================
# 7. LoadingSeal.png (wax/brass seal with engraved progress track, 640x640)
# ============================================================================
def make_loading_seal():
    t0 = time.time()
    S = 640
    cx = cy = 320.0
    premul = np.zeros((S, S, 3), np.float32)
    alpha = np.zeros((S, S), np.float32)
    ink = P("main_ink")
    ink_deep = mix(P("dark_wood"), ink, 0.30)

    # scalloped wax-seal silhouette
    n = 360
    a = np.linspace(0.0, 2.0 * math.pi, n, endpoint=False)
    rad = (296.0 * (1.0 + 0.034 * np.cos(18.0 * a) + 0.011 * np.cos(36.0 * a + 1.1) +
                    0.014 * np.sin(7.0 * a + 0.6) + 0.006 * np.sin(11.0 * a)))
    outer_pts = np.stack([cx + rad * np.cos(a), cy + rad * np.sin(a)], 1)
    outer = mask_polygon(S, S, outer_pts, ss=2)

    # shadow
    premul, alpha = over(premul, alpha, ink_deep,
                         drop_shadow_alpha(outer, offset=(0, 10), blur=11.0, opacity=0.46))
    # keyline
    premul, alpha = over(premul, alpha, ink, blur_mask(dilate_mask(outer, 8.0), 0.6))

    # wax / brass scalloped rim
    wax_rgb = rgradient(S, S, cx - 135, cy - 160, 520, 520, [
        (0.0, mix(P("parchment_highlight"), P("light_gold"), 0.45)),
        (0.18, P("light_gold")),
        (0.46, P("aged_gold")),
        (0.72, mix(P("aged_gold"), P("warm_amber"), 0.34)),
        (0.90, mix(P("aged_gold"), P("dark_wood"), 0.40)),
        (1.0, mix(P("warm_amber"), P("dark_wood"), 0.52)),
    ])
    wax_noise = (fbm(S, S, 9901, base=(28, 28), octaves=4) - 0.5) * 0.16
    wax_rgb = clip01(wax_rgb * (1.0 + wax_noise[..., None]))
    hi_w, lo_w = bevel_light(outer, None, None, hi_amt=0.8, lo_amt=0.7, shift=(5, 6), blur=4.0)
    wax_rgb = clip01(wax_rgb * (1.0 + hi_w[..., None] * 0.85) * (1.0 - lo_w[..., None] * 0.55))
    premul, alpha = over(premul, alpha, wax_rgb, outer)
    # radial lobe shading: bright crests of each scallop
    yy, xx = np.mgrid[0:S, 0:S].astype(np.float32)
    rr = np.sqrt((xx - cx) ** 2 + (yy - cy) ** 2)
    aa = np.arctan2(yy - cy, xx - cx)
    lobe_hi = clip01(np.cos(18.0 * aa)) ** 2 * smoothstep(262.0, 292.0, rr) * outer
    premul, alpha = over(premul, alpha, mix(P("parchment_highlight"), WHITE_WARM, 0.3), lobe_hi * 0.20)
    lobe_lo = clip01(-np.cos(18.0 * aa)) ** 2 * smoothstep(262.0, 292.0, rr) * outer
    premul, alpha = over(premul, alpha, mix(P("dark_wood"), P("warm_amber"), 0.25), lobe_lo * 0.26)
    # engraved groove just inside the wax rim
    groove = mask_ring(S, S, cx, cy, 263.0, 268.0, ss=2)
    premul, alpha = over(premul, alpha, ink_deep, groove * 0.72)
    groove_hi = mask_ring(S, S, cx, cy, 268.0, 270.5, ss=2)
    premul, alpha = over(premul, alpha, P("light_gold"), groove_hi * 0.42)
    # cardinal studs on the wax rim
    studs = np.zeros((S, S), np.float32)
    for k in range(4):
        ang = k * math.pi / 2
        sx_, sy_ = cx + 281.0 * math.cos(ang), cy + 281.0 * math.sin(ang)
        studs = np.maximum(studs, mask_polygon(S, S, [(sx_, sy_ - 9), (sx_ + 9, sy_), (sx_, sy_ + 9), (sx_ - 9, sy_)], ss=2))
    premul, alpha = over(premul, alpha, ink, dilate_mask(studs, 2.8))
    premul, alpha = over(premul, alpha, P("light_gold"), studs)

    # brass progress ring (r 226..258) with engraved ticks
    ring = clip01(mask_ellipse(S, S, cx, cy, 258.0, 258.0, ss=2) - mask_ellipse(S, S, cx, cy, 226.0, 226.0, ss=2))
    ring_grad = rgradient(S, S, cx - 90, cy - 105, 380, 380, [
        (0.0, mix(P("light_gold"), WHITE_WARM, 0.38)), (0.28, P("light_gold")),
        (0.62, P("aged_gold")), (0.88, mix(P("aged_gold"), P("dark_wood"), 0.35)),
        (1.0, mix(P("aged_gold"), P("dark_wood"), 0.48))])
    hi_r, lo_r = bevel_light(ring, None, None, hi_amt=0.6, lo_amt=0.5, shift=(3, 3), blur=1.6)
    ring_rgb = clip01(ring_grad * (1.0 + hi_r[..., None] * 0.42) * (1.0 - lo_r[..., None] * 0.45))
    premul, alpha = over(premul, alpha, ink, dilate_mask(ring, 4.0))
    premul, alpha = over(premul, alpha, ring_rgb, ring)
    # tick marks (72) inside the progress ring
    ticks = np.zeros((S, S), np.float32)
    for k in range(72):
        ang = k * 2 * math.pi / 72
        major = (k % 9 == 0)
        r0 = 231.0
        r1 = 251.0 if major else 244.0
        ticks = np.maximum(ticks, mask_line_pts(S, S, [
            (cx + r0 * math.cos(ang), cy + r0 * math.sin(ang)),
            (cx + r1 * math.cos(ang), cy + r1 * math.sin(ang))], 3.4 if major else 2.2, ss=2))
    premul, alpha = over(premul, alpha, mix(P("aged_gold"), P("dark_wood"), 0.58), ticks * 0.78)
    tick_hi = shift2d(ticks, 1.2, 1.4)
    premul, alpha = over(premul, alpha, P("parchment_highlight"), clip01(tick_hi - ticks * 0.6) * 0.25)
    # small brass rivets at each major tick on the outer lip
    for k in range(8):
        ang = k * math.pi / 4 + math.pi / 8
        bx, by = cx + 258.0 * math.cos(ang), cy + 258.0 * math.sin(ang)
        rv = mask_ellipse(S, S, bx, by, 5.0, 5.0, ss=2)
        premul, alpha = over(premul, alpha, ink, dilate_mask(rv, 2.0))
        premul, alpha = over(premul, alpha, P("light_gold"), rv)

    # inner ink line + enamel face
    enamel = mask_ellipse(S, S, cx, cy, 221.0, 221.0, ss=2)
    premul, alpha = over(premul, alpha, ink, dilate_mask(enamel, 6.0))
    enamel_rgb = rgradient(S, S, cx, cy - 30, 300, 300, [
        (0.0, mix(P("deep_teal"), P("moon_teal"), 0.24)), (0.44, P("deep_teal")),
        (0.80, mix(P("deep_teal"), P("midnight"), 0.58)), (1.0, P("midnight"))])
    dx_, dy_ = xx - cx, yy - cy
    rr2 = np.sqrt(dx_ * dx_ + dy_ * dy_)
    ang2 = np.arctan2(dy_, dx_)
    rings_ = (0.5 + 0.5 * np.sin(rr2 * 0.18)) ** 10
    rhumb_ = (0.5 + 0.5 * np.cos(ang2 * 16.0)) ** 24
    enamel_rgb = enamel_rgb * (1.0 + rings_[..., None] * 0.05 + rhumb_[..., None] * 0.04)
    enamel_rgb *= 0.94 + 0.12 * fbm(S, S, 9920, base=(18, 18), octaves=4)[..., None]
    premul, alpha = over(premul, alpha, clip01(enamel_rgb), enamel)
    inner_sh = blur_mask(1.0 - erode_mask(enamel, 26.0), 9.0) * enamel
    premul, alpha = over(premul, alpha, P("midnight"), inner_sh * 0.55)
    pin = mask_ring(S, S, cx, cy, 208.0, 203.5, ss=2)
    premul, alpha = over(premul, alpha, P("light_gold"), pin * 0.80)
    pin_ink = mask_ring(S, S, cx, cy, 203.0, 200.0, ss=2)
    premul, alpha = over(premul, alpha, P("midnight"), pin_ink * 0.7)

    # ---------------- central compass star ----------------
    comp_cx, comp_cy, R = cx, cy - 20.0, 146.0
    star_all, star_light, star_dark = _compass_star_masks(S, S, comp_cx, comp_cy, R,
                                                         short_ratio=0.64, inner_r=0.305, ss=2)
    # faint echo star shadow
    premul, alpha = over(premul, alpha, P("midnight"), dilate_mask(star_all, 6.0) * 0.55)
    premul, alpha = over(premul, alpha, ink, dilate_mask(star_all, 4.4) * 0.96)
    light_rgb = band_vgradient(S, S, comp_cy - R, comp_cy + R, [
        (0.0, mix(P("parchment_highlight"), WHITE_CREAM, 0.30)), (0.36, P("parchment_highlight")),
        (0.72, P("light_gold")), (1.0, P("aged_gold"))])
    dark_rgb = band_vgradient(S, S, comp_cy - R, comp_cy + R, [
        (0.0, P("light_gold")), (0.36, P("aged_gold")),
        (0.76, mix(P("aged_gold"), P("warm_amber"), 0.24)),
        (1.0, mix(P("aged_gold"), P("dark_wood"), 0.40))])
    sl = erode_mask(star_light, 2.0) * star_light
    sd = erode_mask(star_dark, 2.0) * star_dark
    hi_l, lo_l = bevel_light(star_light, None, None, hi_amt=0.55, lo_amt=0.35, shift=(2, 2), blur=1.2)
    light_rgb = clip01(light_rgb * (1.0 + hi_l[..., None] * 0.30) * (1.0 - lo_l[..., None] * 0.34))
    premul, alpha = over(premul, alpha, light_rgb, sl)
    premul, alpha = over(premul, alpha, dark_rgb, sd)
    fl = np.zeros((S, S), np.float32)
    for k in range(8):
        ang = -math.pi / 2 + k * math.pi / 4 + math.pi / 8
        vr = R * 0.305
        fl = np.maximum(fl, mask_line_pts(S, S, [(comp_cx, comp_cy),
                                                 (comp_cx + vr * math.cos(ang), comp_cy + vr * math.sin(ang))], 2.4, ss=2))
    premul, alpha = over(premul, alpha, ink, fl * 0.72)
    # hub
    hub = mask_ellipse(S, S, comp_cx, comp_cy, 29.0, 29.0, ss=2)
    premul, alpha = over(premul, alpha, ink, dilate_mask(hub, 4.0))
    hub_rgb = rgradient(S, S, comp_cx - 9, comp_cy - 10, 52, 52, [
        (0.0, P("parchment_highlight")), (0.32, P("light_gold")), (0.72, P("aged_gold")),
        (1.0, mix(P("aged_gold"), P("dark_wood"), 0.44))])
    premul, alpha = over(premul, alpha, hub_rgb, hub)
    gem = mask_ellipse(S, S, comp_cx, comp_cy, 17.5, 17.5, ss=2)
    premul, alpha = over(premul, alpha, ink, dilate_mask(gem, 3.0))
    gem_rgb = rgradient(S, S, comp_cx - 5, comp_cy - 6, 26, 26, [
        (0.0, mix(P("warm_amber"), P("parchment_highlight"), 0.55)),
        (0.40, mix(P("warm_amber"), P("light_gold"), 0.25)), (0.80, P("warm_amber")),
        (1.0, mix(P("warm_amber"), P("dark_wood"), 0.50))])
    premul, alpha = over(premul, alpha, gem_rgb, gem)
    premul, alpha = over(premul, alpha, P("parchment_highlight"),
                         mask_ellipse(S, S, comp_cx - 5.5, comp_cy - 6.0, 4.4, 2.9, ss=2) * gem * 0.85)

    # ---------------- stylised waves along the bottom of the enamel ----------------
    clip_en = erode_mask(enamel, 5.0)
    xw = np.linspace(cx - 300, cx + 300, 260)
    y_back = 404.0 + 13.0 * np.sin((xw - cx) / 62.0 + 0.3) + 5.0 * np.sin((xw - cx) / 25.0)
    back_poly = np.vstack([np.stack([xw, y_back + 170], 1), np.stack([xw[::-1], y_back[::-1]], 1)])
    wave_back = mask_polygon(S, S, back_poly, ss=2)
    y_front = 444.0 - 22.0 * np.sin((xw - cx) / 67.0 + 0.15) - 6.0 * np.sin((xw - cx) / 26.0 + 0.6)
    front_poly = np.vstack([np.stack([xw, y_front + 160], 1), np.stack([xw[::-1], y_front[::-1]], 1)])
    wave_front = mask_polygon(S, S, front_poly, ss=2)

    left_pts = catmull_rom([
        (182, 462), (195, 428), (228, 404), (262, 398), (288, 412), (296, 434), (282, 446),
        (266, 440), (262, 426), (274, 418), (288, 421)], 22)
    tt = np.linspace(0, 1, len(left_pts))
    left_rad = 11.0 * np.sin(clip01(tt * 1.12) * math.pi) ** 0.35 * (1.0 - 0.52 * tt) + 1.3
    curl_l = mask_variable_stroke(S, S, left_pts, left_rad, ss=2)
    right_pts = catmull_rom([
        (384, 476), (394, 450), (420, 432), (448, 432), (466, 446), (464, 463), (448, 468),
        (439, 457), (446, 447), (458, 449)], 22)
    tt2 = np.linspace(0, 1, len(right_pts))
    right_rad = 9.2 * np.sin(clip01(tt2 * 1.12) * math.pi) ** 0.35 * (1.0 - 0.5 * tt2) + 1.2
    curl_r = mask_variable_stroke(S, S, right_pts, right_rad, ss=2)
    crest = np.maximum(curl_l, curl_r)
    waves = np.maximum(np.maximum(wave_back, wave_front), crest)
    premul, alpha = over(premul, alpha, ink, dilate_mask(waves, 5.0) * clip_en * 0.95)

    back_rgb = band_vgradient(S, S, 390, 520, [
        (0.0, mix(P("moon_teal"), P("deep_teal"), 0.18)),
        (0.45, mix(P("moon_teal"), P("deep_teal"), 0.48)), (1.0, P("deep_teal"))])
    premul, alpha = over(premul, alpha, back_rgb, wave_back * clip_en)
    front_rgb = band_vgradient(S, S, 420, 560, [
        (0.0, mix(P("moon_teal"), P("deep_teal"), 0.22)),
        (0.38, mix(P("deep_teal"), P("moon_teal"), 0.18)),
        (0.76, mix(P("deep_teal"), P("midnight"), 0.45)), (1.0, P("midnight"))])
    premul, alpha = over(premul, alpha, front_rgb, wave_front * clip_en)
    foam_band = clip01(wave_front - shift2d(wave_front, 0, 14)) * wave_front
    foam_grad = band_vgradient(S, S, 420, 520, [
        (0.0, mix(P("parchment_highlight"), WHITE_CREAM, 0.25)), (0.55, P("parchment_highlight")),
        (1.0, P("light_gold"))])
    premul, alpha = over(premul, alpha, foam_grad, clip01(foam_band * 1.25) * clip_en * 0.95)
    under = clip01(shift2d(foam_band, 0, 8) - foam_band) * wave_front * clip_en
    premul, alpha = over(premul, alpha, mix(P("deep_teal"), P("midnight"), 0.35), under * 0.45)

    crest_grad = band_vgradient(S, S, 392, 486, [
        (0.0, mix(P("parchment_highlight"), WHITE_CREAM, 0.30)), (0.45, P("parchment_highlight")),
        (0.78, P("parchment_base")), (1.0, mix(P("parchment_base"), P("moon_teal"), 0.42))])
    premul, alpha = over(premul, alpha, ink, dilate_mask(crest, 4.6) * clip_en * 0.9)
    hi_c, lo_c = bevel_light(crest, None, None, hi_amt=0.6, lo_amt=0.5, shift=(2, 3), blur=1.1)
    crest_rgb = clip01(crest_grad * (1.0 + hi_c[..., None] * 0.34) * (1.0 - lo_c[..., None] * 0.42))
    premul, alpha = over(premul, alpha, crest_rgb, crest * clip_en)
    # curl eye grooves
    for pts, wd in [([(286, 438), (272, 432), (268, 422), (277, 418)], 2.0),
                    ([(461, 461), (451, 453), (453, 444), (461, 446)], 1.8)]:
        sg = mask_line_pts(S, S, catmull_rom(pts, 12), wd, ss=2)
        premul, alpha = over(premul, alpha, mix(P("deep_teal"), P("muted_ink"), 0.30), sg * clip_en * 0.72)
    # spray dots
    drops = np.zeros((S, S), np.float32)
    for dx_, dy_, rr_ in [(310, 386, 5.2), (326, 400, 3.8), (338, 380, 3.0), (480, 422, 4.2), (494, 436, 2.8), (162, 438, 3.6)]:
        drops = np.maximum(drops, mask_ellipse(S, S, dx_, dy_, rr_, rr_, ss=2))
    premul, alpha = over(premul, alpha, ink, dilate_mask(drops, 2.4) * clip_en * 0.85)
    premul, alpha = over(premul, alpha, P("parchment_highlight"), drops * clip_en)

    # bottom grounding shade
    premul, alpha = over(premul, alpha, P("midnight"), smoothstep(cy + 80, cy + 215, yy) * enamel * 0.42)
    # crisp outer ink edge again for a clean seal silhouette
    edge_line = clip01(dilate_mask(outer, 7.5) - erode_mask(outer, 5.5))
    premul, alpha = over(premul, alpha, ink, edge_line * 0.92)

    img = premul_to_image(premul, alpha)
    path = save_png(img, "LoadingSeal.png")
    print(f"[seal] {path.name} {img.size} {path.stat().st_size/1e6:.2f} MB ({time.time()-t0:.1f}s)")
    return img


# ============================================================================
# 8. Composition: harbor background, framed chart board, close-up, title & loading mockups
# ============================================================================
MENU_DIR = OUT  # assets/menu


def _load_asset(name: str) -> Image.Image:
    return Image.open(MENU_DIR / name).convert("RGBA")


def _resize_rgba_premul(img: Image.Image, w: int, h: int) -> Image.Image:
    """Premultiplied-alpha resize (avoids dark fringes on transparent artwork)."""
    arr = np.asarray(img.convert("RGBA"), np.float32) / 255.0
    a = arr[..., 3:4]
    pm = np.concatenate([arr[..., :3] * a, a], axis=2)
    # cv2 works on straight float; resize premultiplied channels with INTER_AREA/LANCZOS4
    interp = cv2.INTER_AREA if (w < img.width or h < img.height) else cv2.INTER_LANCZOS4
    pm2 = cv2.resize(pm, (w, h), interpolation=interp)
    a2 = np.clip(pm2[..., 3:4], 0.0, 1.0)
    rgb2 = np.clip(pm2[..., :3] / np.maximum(a2, 1e-5), 0.0, 1.0)
    out = np.concatenate([rgb2, a2], axis=2)
    return Image.fromarray((out * 255.0 + 0.5).astype(np.uint8), "RGBA")


def _pil_overlay(canvas: Image.Image, layer: Image.Image) -> Image.Image:
    return Image.alpha_composite(canvas, layer)


def _float_to_pil(canvas: np.ndarray) -> Image.Image:
    return Image.fromarray((clip01(canvas) * 255.0 + 0.5).astype(np.uint8), "RGB")


def _pil_to_float(img: Image.Image) -> np.ndarray:
    return np.asarray(img.convert("RGB"), np.float32) / 255.0


def _blend_pil_layer(canvas: np.ndarray, layer: Image.Image, opacity: float = 1.0):
    arr = np.asarray(layer.convert("RGBA"), np.float32) / 255.0
    a = arr[..., 3:4] * opacity
    return canvas * (1.0 - a) + arr[..., :3] * a


def draw_tracked_text(layer: Image.Image, text: str, cx: float, cy: float, font_name: str, size: int,
                      weight: str | None, tracking: float, fill: tuple, alpha: int = 255,
                      canvas_size: tuple[int, int] = (1920, 1080)) -> float:
    """Draw letter-spaced text centered on (cx, cy) by cap-height mid; returns total width."""
    f = font(font_name, size, weight)
    widths = [f.getlength(ch) for ch in text]
    total = sum(widths) + tracking * max(0, len(text) - 1)
    bb = f.getbbox("H", anchor="ls")
    cap_h = -bb[1]
    baseline = cy + cap_h / 2.0
    x = cx - total / 2.0
    d = ImageDraw.Draw(layer)
    col = (int(fill[0]), int(fill[1]), int(fill[2]), int(alpha))
    for ch, w in zip(text, widths):
        d.text((x, baseline), ch, font=f, fill=col, anchor="ls")
        x += w + tracking
    return total


def draw_tracked_text_left(layer: Image.Image, text: str, x0: float, baseline: float, font_name: str, size: int,
                           weight: str | None, tracking: float, fill: tuple, alpha: int = 255) -> float:
    f = font(font_name, size, weight)
    x = x0
    d = ImageDraw.Draw(layer)
    col = (int(fill[0]), int(fill[1]), int(fill[2]), int(alpha))
    for ch in text:
        d.text((x, baseline), ch, font=f, fill=col, anchor="ls")
        x += f.getlength(ch) + tracking
    return x - x0


def _build_harbor_background(W: int = 1920, H: int = 1080, seed: int = 7301) -> np.ndarray:
    """Painterly dark-teal storm harbor mood: moonlit clouds, sea, sea stacks, wooden foreground."""
    yy, xx = np.mgrid[0:H, 0:W].astype(np.float32)
    xn, yn = xx / (W - 1), yy / (H - 1)
    mid, teal, moon = P("midnight"), P("deep_teal"), P("moon_teal")
    parch_hi, light_gold = P("parchment_highlight"), P("light_gold")
    wood, wood2, ink, shadow = P("dark_wood"), P("secondary_wood"), P("main_ink"), P("parchment_shadow")

    horizon_y = int(round(H * 0.606))
    hf = horizon_y / (H - 1.0)

    # ---------------- sky ----------------
    sky = band_vgradient(H, W, 0.0, float(horizon_y + 12), [
        (0.0, mix(mid, teal, 0.12)),
        (0.38, mix(mid, teal, 0.48)),
        (0.74, mix(teal, mid, 0.25)),
        (0.92, mix(teal, moon, 0.20)),
        (1.0, mix(teal, moon, 0.34)),
    ])

    # moon positioned in the right-hand margin so it stays visible beside the board
    mx, my = W * 0.888, H * 0.158
    moon_d = np.sqrt((xx - mx) ** 2 + (yy - my) ** 2)
    glow_wide = np.exp(-(moon_d / 560.0) ** 1.6)
    glow_mid = np.exp(-(moon_d / 270.0) ** 1.7)
    glow_core = np.exp(-(moon_d / 92.0) ** 1.8)
    moon_light = mix(moon, parch_hi, 0.42)

    # clouds: two layered fbm banks with moon-facing rim light
    c1 = fbm(W, H, seed + 1, base=(5, 4), octaves=6, persistence=0.55) - 0.5
    c2 = fbm(W, H, seed + 2, base=(9, 6), octaves=5, persistence=0.52) - 0.5
    c3 = fbm(W, H, seed + 3, base=(18, 11), octaves=4, persistence=0.5) - 0.5
    dens = 0.46 + 1.85 * (0.68 * c1 + 0.32 * c2)
    # heavier cloud bank to the upper-left; clearer patch near the moon
    bank_bias = 0.10 * smoothstep(0.85, 0.05, xn) - 0.08 * np.exp(-((xn - 0.89) / 0.12) ** 2) * np.exp(-((yn - 0.15) / 0.15) ** 2)
    bank = smoothstep(0.44, 0.68, dens + bank_bias + 0.13 * c3)
    bank *= smoothstep(1.02, 0.80, yn / hf)  # fade at horizon
    # second thinner scud layer
    dens2 = 0.50 + 2.1 * (0.65 * c2 + 0.35 * c3)
    bank2 = smoothstep(0.53, 0.72, dens2 + 0.16 * c1) * smoothstep(1.0, 0.80, yn / hf) * 0.65

    # sky glow behind clouds
    sky = clip01(sky + moon_light[None, None, :] * (glow_wide * 0.13 + glow_mid * 0.24)[..., None])

    # moon disc with soft veiling
    r_moon = 43.0
    disc = smoothstep(r_moon + 3.0, r_moon - 3.0, moon_d)
    blotch = (fbm(W, H, seed + 9, base=(9, 9), octaves=4) - 0.5) * 0.26
    moon_rgb = clip01(mix(parch_hi, moon, 0.36)[None, None, :] * (1.0 + blotch[..., None]) + glow_core[..., None] * 0.08)
    # moon halo ring
    halo = np.exp(-((moon_d - r_moon - 10.0) / 16.0) ** 2) * 0.20
    sky = clip01(sky + moon_light[None, None, :] * halo[..., None])

    # cloud shading
    cloud_dark_map = mix(mid, teal, 0.32 + 0.22 * clip01(0.5 + 1.6 * c2))
    cloud_lit_map = mix(teal, moon, 0.30 + 0.55 * clip01(glow_wide * 1.2))
    # rim lighting toward the moon (gradient of cloud density dotted with direction to moon)
    gx, gy = np.gradient(bank)
    dirx, diry = (mx - xx), (my - yy)
    dlen = np.sqrt(dirx * dirx + diry * diry) + 1.0
    rim = clip01((gx * dirx + gy * diry) / dlen * 26.0)
    rim = blur_mask(rim, 1.2)
    cloud_rgb = mix(cloud_dark_map, cloud_lit_map, clip01(rim * 0.85 + glow_mid * 0.45))
    sky = mix(sky, cloud_rgb, clip01(bank * 0.90))
    # thin scud clouds (also drift over the moon)
    gx2, gy2 = np.gradient(bank2)
    rim2 = clip01((gx2 * dirx + gy2 * diry) / dlen * 22.0)
    cloud2_rgb = mix(mix(mid, teal, 0.50), mix(teal, moon, 0.62), clip01(rim2 * 0.8 + glow_mid * 0.35))
    sky = mix(sky, cloud2_rgb, clip01(bank2 * 0.72))
    # moon disc sits between cloud layers, then a light veil over it
    disc_alpha = disc * (1.0 - 0.20 * bank2)
    sky = mix(sky, moon_rgb, clip01(disc_alpha))
    sky = mix(sky, cloud2_rgb, clip01(smoothstep(0.56, 0.74, dens2) * disc * 0.55 * (1.0 - glow_core * 0.6)))

    # ---------------- sea ----------------
    sea_t = clip01((yn - hf) / (1.0 - hf))
    sea_stops = [
        (0.0, mix(teal, moon, 0.42)),
        (0.10, mix(teal, moon, 0.24)),
        (0.28, mix(teal, mid, 0.25)),
        (0.62, mix(teal, mid, 0.62)),
        (1.0, mix(mid, ink, 0.28)),
    ]
    sea = band_vgradient(H, W, hf * H, float(H), sea_stops)
    # wave bands: stretched noise, finer near horizon, wider toward camera
    wav = fbm(W, H, seed + 11, base=(36, 150), octaves=4, persistence=0.55)
    wav2 = fbm(W, H, seed + 12, base=(18, 70), octaves=4, persistence=0.55)
    streak = smoothstep(0.56, 0.8, wav) * (1.0 - 0.35 * sea_t)
    swell = smoothstep(0.52, 0.78, wav2)
    sea = clip01(sea + mix(teal, moon, 0.55)[None, None, :] * (streak * 0.13 + swell * 0.06)[..., None])
    # moon glitter path
    path_x = np.exp(-((xx - mx * 0.985) / (48.0 + 250.0 * sea_t ** 1.15)) ** 2)
    glint = smoothstep(0.60, 0.82, fbm(W, H, seed + 14, base=(60, 180), octaves=3, persistence=0.55))
    glint2 = smoothstep(0.58, 0.80, fbm(W, H, seed + 15, base=(30, 120), octaves=3))
    moon_glitter = path_x * (glint * smoothstep(0.0, 0.12, sea_t) * 0.55 + glint2 * smoothstep(0.05, 0.30, sea_t) * 0.32)
    sea = clip01(sea + mix(moon, parch_hi, 0.42)[None, None, :] * moon_glitter[..., None])
    # horizon mist glow
    band_mist = np.exp(-((yy - horizon_y) / 24.0) ** 2)
    mist_col = mix(teal, moon, 0.40)
    sea = mix(sea, mist_col, clip01(band_mist * (0.36 + 0.25 * np.exp(-((xx - mx) / 360.0) ** 2))))

    # combine sky / sea
    sea_mask = smoothstep(horizon_y - 4.0, horizon_y + 5.0, yy)
    col = sky * (1.0 - sea_mask[..., None]) + sea * sea_mask[..., None]

    # ---------------- distant silhouettes (sea stacks & headlands) ----------------
    sil_color = mix(mid, ink, 0.30)
    sil_color2 = mix(mid, teal, 0.22)
    # left headland (sits in the left margin beside the board)
    left_pts = [(0, horizon_y + 12), (0, horizon_y - 96), (26, horizon_y - 118), (52, horizon_y - 102),
                (78, horizon_y - 142), (104, horizon_y - 168), (132, horizon_y - 150), (158, horizon_y - 170),
                (188, horizon_y - 138), (218, horizon_y - 150), (242, horizon_y - 112), (278, horizon_y - 118),
                (306, horizon_y - 84), (336, horizon_y - 70), (366, horizon_y - 38), (396, horizon_y + 8)]
    left_poly = _wobble(left_pts, amp=3.0, seed=311, n_per=10)
    # draw directly at native with cv2 AA for speed
    def poly_mask(pts, ss=1):
        arr = np.zeros((H, W), np.uint8)
        p = np.round(np.asarray(pts, np.float32) * 16.0).astype(np.int32)
        cv2.fillPoly(arr, [p], 255, cv2.LINE_AA, shift=4)
        return arr.astype(np.float32) / 255.0
    lm = poly_mask(left_poly)
    # craggy right-hand sea stacks (in the right margin)
    stack1 = [(1632, horizon_y + 18), (1642, horizon_y - 34), (1660, horizon_y - 58), (1680, horizon_y - 50),
              (1696, horizon_y - 16), (1706, horizon_y + 18)]
    stack2 = [(1708, horizon_y + 20), (1718, horizon_y - 70), (1740, horizon_y - 112), (1762, horizon_y - 128),
              (1784, horizon_y - 104), (1802, horizon_y - 62), (1818, horizon_y - 20), (1832, horizon_y + 22)]
    stack3 = [(1846, horizon_y + 20), (1862, horizon_y - 48), (1884, horizon_y - 80), (1912, horizon_y - 66),
              (1920, horizon_y - 40), (1920, horizon_y + 20)]
    r_stack = np.maximum(np.maximum(poly_mask(stack1), poly_mask(stack2)), poly_mask(stack3))
    # sea arch through stack2
    arch_hole = mask_ellipse(W, H, 1768, horizon_y + 4, 20, 34, ss=1)
    r_stack = clip01(r_stack - arch_hole * 0.98)
    # distant low reef line on the horizon behind the board edges
    reef = [(0, horizon_y + 6), (0, horizon_y - 4), (280, horizon_y - 8), (520, horizon_y - 2),
            (720, horizon_y + 6), (900, horizon_y + 1), (1100, horizon_y + 7), (1320, horizon_y + 2),
            (1500, horizon_y + 5), (1630, horizon_y + 4), (1630, horizon_y + 12)]
    rm = poly_mask(reef) * 0.72

    # haze-weighted composite so distant silhouettes sit in the mist
    haze = 0.26 + 0.30 * np.exp(-((xx - mx) / 420.0) ** 2)
    col = mix(col, mix(teal, moon, 0.20), rm[..., None] * 0.65)
    lm_col = mix(col, sil_color2, 0.82)
    # moon rim on right edge of left headland? add subtle top-edge light
    l_edge = clip01(lm - shift2d(lm, -5, 4)) * lm
    col = col * (1.0 - lm[..., None]) + lm_col * lm[..., None]
    col = clip01(col + mix(teal, moon, 0.55)[None, None, :] * (l_edge * 0.10)[..., None])
    rs_col = mix(mix(mid, ink, 0.28), mix(teal, moon, 0.22), 0.22 + 0.35 * np.exp(-((xx - mx) / 300.0) ** 2))
    r_edge = clip01(r_stack - shift2d(r_stack, -5, 3)) * r_stack
    col = col * (1.0 - r_stack[..., None]) + np.broadcast_to(rs_col[:, :, :], (H, W, 3)) * r_stack[..., None] if rs_col.ndim == 3 else col * (1.0 - r_stack[..., None]) + rs_col * r_stack[..., None]
    col = clip01(col + mix(moon, teal, 0.25)[None, None, :] * (r_edge * 0.20)[..., None])
    # dark reflections beneath sea stacks / headland
    refl_l = blur_mask(shift2d(lm, 0, 46), 22.0) * smoothstep(horizon_y - 6, horizon_y + 20, yy) * (1.0 - lm) * 0.32
    refl_r = blur_mask(shift2d(r_stack, 0, 40), 18.0) * smoothstep(horizon_y - 2, horizon_y + 20, yy) * (1.0 - r_stack) * 0.38
    col = mix(col, mix(mid, ink, 0.4), clip01(refl_l + refl_r))
    # base mist over the waterline of the stacks
    base_mist = np.exp(-((yy - horizon_y - 4.0) / 15.0) ** 2) * (r_stack + lm)
    col = mix(col, mix(teal, moon, 0.45), clip01(base_mist * 0.34))

    # ---------------- foreground wooden ledge & mooring post ----------------
    dy0 = H * 0.868
    edge_y = dy0 + 8.0 * np.sin(xn * 5.2 + 0.4) + (fbm(W, H, seed + 21, base=(12, 3), octaves=3) - 0.5) * 10.0
    dock = smoothstep(edge_y - 3.0, edge_y + 3.0, yy)
    dock_rgb = band_vgradient(H, W, dy0, float(H), [
        (0.0, mix(wood2, shadow, 0.28)),
        (0.12, mix(wood, wood2, 0.48)),
        (0.55, wood),
        (1.0, mix(wood, ink, 0.45)),
    ])
    g1 = fbm(W, H, seed + 22, base=(70, 8), octaves=3) - 0.5
    g2 = fbm(W, H, seed + 23, base=(10, 40), octaves=3) - 0.5
    wood_mul = 1.0 + 0.16 * np.sin(yy * 0.22 + g1 * 12.0) * 0.35 + 0.22 * g2 + 0.18 * g1
    dock_rgb = clip01(dock_rgb * wood_mul[..., None])
    # warm rim highlight along the top edge of the ledge catching the moon
    rim_line = np.exp(-((yy - edge_y - 2.0) / 3.2) ** 2) * (0.5 + 0.5 * np.exp(-((xx - mx) / 520.0) ** 2))
    dock_rgb = clip01(dock_rgb + mix(shadow, light_gold, 0.35)[None, None, :] * (rim_line * 0.32)[..., None])
    # plank seams in the visible margins
    for px in (176.0, 322.0, 1600.0, 1762.0):
        seam = np.exp(-((xx - px) / 2.2) ** 2) * dock
        dock_rgb = mix(dock_rgb, mix(ink, wood, 0.3), seam * 0.55)
        hi_s = np.exp(-((xx - px - 4.0) / 2.0) ** 2) * dock
        dock_rgb = mix(dock_rgb, mix(wood2, shadow, 0.25), hi_s * 0.30)
    col = col * (1.0 - dock[..., None]) + dock_rgb * dock[..., None]

    # mooring post silhouette on the far left of the foreground
    post = [(30, H + 10), (36, 824), (54, 796), (98, 792), (116, 818), (122, H + 10)]
    pm = poly_mask(_wobble(post, amp=1.6, seed=888, n_per=12))
    post_rgb = band_vgradient(H, W, 790, float(H), [
        (0.0, mix(wood2, shadow, 0.32)), (0.25, mix(wood, wood2, 0.42)), (0.75, wood), (1.0, mix(wood, ink, 0.5))])
    grain_p = 1.0 + 0.16 * np.sin(yy * 0.075 + fbm(W, H, seed + 31, base=(6, 30), octaves=3) * 10.0)
    post_rgb = clip01(post_rgb * grain_p[..., None])
    p_rim = clip01(pm - shift2d(pm, -5, 2)) * pm
    post_rgb = clip01(post_rgb + mix(shadow, moon, 0.45)[None, None, :] * (p_rim * 0.38)[..., None])
    # rope wraps around the post
    rope = np.zeros((H, W), np.float32)
    for ry in (846, 862, 878, 896):
        rope = np.maximum(rope, mask_line_pts(W, H, [(24, ry + 7), (62, ry), (92, ry + 3), (126, ry + 10)], 7.0, ss=1))
    rope_rgb = mix(wood2, shadow, 0.44)
    r_hi = clip01(rope - shift2d(rope, 0, 2.6)) * rope
    rope_shade = clip01(rope - shift2d(rope, 0, -2.4)) * rope
    rope_col = clip01(rope_rgb[None, None, :] + mix(shadow, light_gold, 0.35)[None, None, :] * (r_hi * 0.55)[..., None]
                      - ink[None, None, :] * (rope_shade * 0.35)[..., None])
    # post first, rope wraps over it
    col = col * (1.0 - pm[..., None]) + post_rgb * pm[..., None]
    rope_a = clip01(rope * 0.95)
    col = col * (1.0 - rope_a[..., None]) + rope_col * rope_a[..., None]
    # shadow cast by post on dock
    psh = blur_mask(shift2d(pm, 44, 10), 16.0) * dock * (1.0 - pm) * 0.38
    col = mix(col, mix(ink, mid, 0.3), clip01(psh))

    # atmospheric top haze & subtle light shafts from the moon
    ray = np.exp(-((xn - 0.888) / 0.46) ** 2) * smoothstep(hf + 0.02, 0.08, yn) * 0.05
    col = clip01(col + moon_light[None, None, :] * ray[..., None])

    # cinematic edge darkening
    vx, vy = (xn - 0.5) / 0.62, (yn - 0.5) / 0.60
    vt = np.sqrt(vx * vx + vy * vy)
    vig = smoothstep(0.62, 1.18, vt) ** 1.15
    col = mix(col, mix(mid, ink, 0.20), clip01(vig) * 0.55)
    # cool shadow grade
    col = clip01(col + (fbm(W, H, seed + 41, base=(90, 60), octaves=2) - 0.5)[..., None] * 0.022)
    return col


def _board_shading_board_rgb() -> np.ndarray:
    """Return 1152x864 RGB showing CartographyOverlay over ParchmentBase with inner shadows/lighting."""
    bw, bh = 1152, 864
    parch = _resize_rgba_premul(_load_asset("ParchmentBase.png"), bw, bh)
    overlay = _resize_rgba_premul(_load_asset("CartographyOverlay.png"), bw, bh)
    board_rgba = Image.alpha_composite(parch, overlay)
    rgb = np.asarray(board_rgba.convert("RGB"), np.float32) / 255.0
    yy, xx = np.mgrid[0:bh, 0:bw].astype(np.float32)
    xn, yn = xx / (bw - 1), yy / (bh - 1)
    # gentle directional illumination: warmer / lighter top-left, darker bottom-right
    light = 1.035 - 0.085 * (0.55 * xn + 0.45 * yn)
    rgb = clip01(rgb * light[..., None])
    # inner frame shadow (cast from the wood lip onto the parchment)
    d_top = yy
    d_left = xx
    d_right = (bw - 1) - xx
    d_bot = (bh - 1) - yy
    sh_top = smoothstep(34.0, 0.0, d_top) ** 1.6 * 0.42
    sh_left = smoothstep(26.0, 0.0, d_left) ** 1.6 * 0.32
    sh_right = smoothstep(22.0, 0.0, d_right) ** 1.6 * 0.26
    sh_bot = smoothstep(26.0, 0.0, d_bot) ** 1.6 * 0.30
    inner_sh = clip01(sh_top + sh_left + sh_right + sh_bot)
    rgb = mix(rgb, mix(P("dark_wood"), P("main_ink"), 0.45), inner_sh * 0.70)
    # paper edge catch-light just inside the shadow
    catch = np.exp(-((np.minimum(np.minimum(d_top, d_bot), np.minimum(d_left, d_right)) - 42.0) / 8.0) ** 2)
    rgb = clip01(rgb + P("parchment_highlight")[None, None, :] * (catch * 0.05)[..., None])
    return clip01(rgb)


def _add_frame_and_board(canvas: np.ndarray, W: int, H: int) -> np.ndarray:
    """Composite the shadow, wooden frame and parchment board onto the harbor canvas (float RGB)."""
    bx0, by0, bx1, by1 = 348.0, 68.0, 1572.0, 1004.0
    ix0, iy0, ix1, iy1 = 384.0, 104.0, 1536.0, 968.0
    outer_m = rounded_rect_mask(W, H, bx0, by0, bx1, by1, 16.0, ss=2)
    inner_m = rounded_rect_mask(W, H, ix0, iy0, ix1, iy1, 4.0, ss=2)
    frame_m = clip01(outer_m - inner_m)

    # deep cast shadow + tight contact shadow on the harbor
    ink_deep = mix(P("midnight"), P("main_ink"), 0.35)
    sh1 = blur_mask(shift2d(outer_m, 0, 24), 36.0) * 0.58
    sh2 = blur_mask(shift2d(outer_m, 0, 8), 10.0) * 0.50
    sh = clip01(sh1 + sh2 * (1.0 - outer_m * 0.0))
    canvas = mix(canvas, ink_deep, clip01(sh))

    # paste parchment board inside the opening
    board_rgb = _board_shading_board_rgb()
    yi, xi = int(iy0), int(ix0)
    canvas[yi:yi + 864, xi:xi + 1152] = board_rgb

    # frame wood: diagonal gradient + grain + carved bevels
    yy, xx = np.mgrid[0:H, 0:W].astype(np.float32)
    wood_grad = rgradient(H, W, 360, 70, 1700, 1300, [
        (0.0, mix(P("secondary_wood"), P("parchment_shadow"), 0.24)),
        (0.22, P("secondary_wood")),
        (0.55, mix(P("secondary_wood"), P("dark_wood"), 0.55)),
        (0.82, P("dark_wood")),
        (1.0, mix(P("dark_wood"), P("main_ink"), 0.35)),
    ])
    gn = fbm(W, H, 8123, base=(18, 110), octaves=3) - 0.5
    gn2 = fbm(W, H, 8124, base=(120, 10), octaves=3) - 0.5
    grain = np.where(np.abs(yy - 104) < 70, np.sin(xx * 0.42 + gn * 20.0) * 0.45 + gn2 * 1.2,
                     np.sin(yy * 0.42 + gn2 * 20.0) * 0.45 + gn * 1.2)
    wood_rgb = clip01(wood_grad * (1.0 + grain[..., None] * 0.075 + gn[..., None] * 0.10))
    # bevels: highlight outer top/left, inner lip
    hi_f, lo_f = bevel_light(outer_m, None, None, hi_amt=0.75, lo_amt=0.65, shift=(4, 5), blur=3.0)
    wood_rgb = clip01(wood_rgb * (1.0 + hi_f[..., None] * 0.55 * frame_m[..., None]) * (1.0 - lo_f[..., None] * 0.40 * frame_m[..., None]))
    canvas = canvas * (1.0 - frame_m[..., None]) + wood_rgb * frame_m[..., None]

    # outer ink edge
    outer_edge = clip01(dilate_mask(outer_m, 4.0) - erode_mask(outer_m, 4.0)) * 0.92
    canvas = mix(canvas, P("main_ink"), outer_edge)

    # brass outer fillet inlaid just inside the keyline
    fil_out = clip01(erode_mask(outer_m, 4.5) - erode_mask(outer_m, 10.0))
    fil_sep = clip01(dilate_mask(fil_out, 1.7))
    brass_stops = [
        (0.0, mix(P("light_gold"), WHITE_WARM, 0.34)),
        (0.30, P("light_gold")),
        (0.65, P("aged_gold")),
        (1.0, mix(P("aged_gold"), P("dark_wood"), 0.36)),
    ]
    fil_grad = rgradient(H, W, 380, 70, 1550, 1200, brass_stops)
    hi_o, lo_o = bevel_light(fil_out, None, None, hi_amt=0.55, lo_amt=0.5, shift=(2, 3), blur=1.4)
    fil_rgb = clip01(fil_grad * (1.0 + hi_o[..., None] * 0.55) * (1.0 - lo_o[..., None] * 0.48))
    canvas = mix(canvas, mix(P("dark_wood"), P("main_ink"), 0.45), fil_sep * 0.55)
    canvas = mix(canvas, fil_rgb, fil_out * 0.97)

    # inner brass lip trim around the parchment opening
    trim_ink = clip01(dilate_mask(inner_m, 2.8) - inner_m)
    canvas = mix(canvas, P("main_ink"), trim_ink * 0.88)
    trim = clip01(dilate_mask(inner_m, 7.4) - dilate_mask(inner_m, 2.8))
    trim_grad = rgradient(H, W, 420, 80, 1550, 1200, brass_stops)
    hi_i, lo_i = bevel_light(trim, None, None, hi_amt=0.55, lo_amt=0.5, shift=(2, 3), blur=1.4)
    trim_rgb = clip01(trim_grad * (1.0 + hi_i[..., None] * 0.55) * (1.0 - lo_i[..., None] * 0.48))
    canvas = mix(canvas, trim_rgb, trim * 0.96)
    # inner edge ink hairline on top of the lip
    inner_edge = clip01(dilate_mask(inner_m, 1.4) - inner_m)
    canvas = mix(canvas, P("main_ink"), inner_edge * 0.90)

    # small brass diamond studs along the frame mid-spans (between corner brackets)
    studs_m = np.zeros((H, W), np.float32)
    for sx, sy, horiz in [(654, 86, True), (960, 86, True), (1266, 86, True),
                          (654, 986, True), (960, 986, True), (1266, 986, True),
                          (366, 536, False), (1554, 536, False)]:
        rx, ry = (10.5, 7.0) if horiz else (7.0, 10.5)
        studs_m = np.maximum(studs_m, mask_polygon(W, H, [(sx - rx, sy), (sx, sy - ry), (sx + rx, sy), (sx, sy + ry)], ss=2))
    stud_grad = rgradient(H, W, 420, 80, 1550, 1200, brass_stops)
    hi_s, lo_s = bevel_light(studs_m, None, None, hi_amt=0.6, lo_amt=0.5, shift=(1, 2), blur=0.9)
    stud_rgb = clip01(stud_grad * (1.0 + hi_s[..., None] * 0.6) * (1.0 - lo_s[..., None] * 0.5))
    canvas = mix(canvas, mix(P("main_ink"), P("dark_wood"), 0.35), dilate_mask(studs_m, 2.6) * 0.92)
    canvas = mix(canvas, stud_rgb, studs_m)
    return clip01(canvas)


def _compose_board_scene(mode: str = "closeup") -> np.ndarray:
    """mode: 'closeup' (backdrop), 'title' (title mockup), 'loading' (loading preview)."""
    t0 = time.time()
    W, H = 1920, 1080
    canvas = _build_harbor_background(W, H)

    # Board + frame on the harbor
    canvas = _add_frame_and_board(canvas, W, H)
    scene = _float_to_pil(canvas).convert("RGBA")

    # ---------------- corner ornaments ----------------
    frame = _load_asset("FrameOrnament.png")
    fsz = 260
    fr = _resize_rgba_premul(frame, fsz, fsz)
    placements = [
        (348, 68, None),
        (1572 - fsz, 68, Image.Transpose.FLIP_LEFT_RIGHT),
        (348, 1004 - fsz, Image.Transpose.FLIP_TOP_BOTTOM),
        (1572 - fsz, 1004 - fsz, Image.Transpose.ROTATE_180),
    ]
    for px, py, tr in placements:
        im = fr.transpose(tr) if tr is not None else fr
        layer = Image.new("RGBA", (W, H), (0, 0, 0, 0))
        layer.paste(im, (int(px), int(py)))
        scene = Image.alpha_composite(scene, layer)

    # ---------------- emblem + logo ----------------
    emb_sz = 104
    emb = _resize_rgba_premul(_load_asset("Emblem.png"), emb_sz, emb_sz)
    layer = Image.new("RGBA", (W, H), (0, 0, 0, 0))
    layer.paste(emb, ((W - emb_sz) // 2, 132))
    scene = Image.alpha_composite(scene, layer)

    logo_w = 828
    logo = _resize_rgba_premul(_load_asset("TEMPEST_TIDE_Logo.png"), logo_w, int(round(logo_w * 531 / 3600)))
    layer = Image.new("RGBA", (W, H), (0, 0, 0, 0))
    layer.paste(logo, ((W - logo.width) // 2, 242))
    scene = Image.alpha_composite(scene, layer)

    # ---------------- typography / UI (title, loading preview) ----------------
    if mode in ("title", "loading"):
        # subtitle + flanking rules
        text_layer = Image.new("RGBA", (W, H), (0, 0, 0, 0))
        sub_y = 385.0
        sub_col = mix(P("muted_ink"), P("main_ink"), 0.12) * 255.0
        tw = draw_tracked_text(text_layer, "A STORMBOUND VOYAGE", W / 2.0, sub_y, "EBGaramond", 21,
                               "SemiBold", 6.2, tuple(sub_col.astype(int)), alpha=246)
        # gold rules flanking the subtitle
        d = ImageDraw.Draw(text_layer)
        rule_col = (154, 112, 47, 185)
        gold_hi = (214, 179, 108, 195)
        for side in (-1, 1):
            x0 = W / 2.0 + side * (tw / 2.0 + 26)
            x1 = W / 2.0 + side * (tw / 2.0 + 166)
            d.line([(x0, sub_y + 0.5), (x1, sub_y + 0.5)], fill=rule_col, width=2)
            dx_ = x0
            d.polygon([(dx_, sub_y - 5), (dx_ + 5.5, sub_y + 0.5), (dx_, sub_y + 6), (dx_ - 5.5, sub_y + 0.5)], fill=gold_hi)
            d.ellipse([x1 - 3, sub_y - 2.5, x1 + 3, sub_y + 3.5], fill=gold_hi)
        scene = Image.alpha_composite(scene, text_layer)

    if mode == "title":
        # ornamental divider asset
        div = _resize_rgba_premul(_load_asset("ButtonDivider.png"), 486, 35)
        layer = Image.new("RGBA", (W, H), (0, 0, 0, 0))
        layer.paste(div, ((W - 486) // 2, 409))
        scene = Image.alpha_composite(scene, layer)

        # selected row bar
        bx0, by0, bx1, by1 = 736, 474, 1184, 532
        bw, bh = bx1 - bx0, by1 - by0
        bar = Image.new("RGBA", (W, H), (0, 0, 0, 0))
        # soft shadow under bar
        sh_layer = Image.new("RGBA", (W, H), (0, 0, 0, 0))
        ImageDraw.Draw(sh_layer).rounded_rectangle([bx0 + 2, by0 + 6, bx1 + 2, by1 + 6], radius=11,
                                                   fill=(7, 26, 32, 95))
        sh_layer = sh_layer.filter(ImageFilter.GaussianBlur(6))
        scene = Image.alpha_composite(scene, sh_layer)
        # gradient fill clipped by rounded mask
        bar_arr = np.zeros((H, W, 4), np.float32)
        grad = band_vgradient(H, W, by0, by1, [
            (0.0, mix(P("deep_teal"), P("moon_teal"), 0.10)),
            (0.45, P("deep_teal")),
            (1.0, mix(P("deep_teal"), P("midnight"), 0.62))])
        mask_bar = rounded_rect_mask(W, H, bx0, by0, bx1, by1, 11.0, ss=2)
        bar_arr[..., :3] = grad * 255.0
        bar_arr[..., 3] = mask_bar * 246.0
        bar_img = Image.fromarray(bar_arr.astype(np.uint8), "RGBA")
        scene = Image.alpha_composite(scene, bar_img)
        # gold border + top inner highlight
        bl = Image.new("RGBA", (W, H), (0, 0, 0, 0))
        bd = ImageDraw.Draw(bl)
        bd.rounded_rectangle([bx0, by0, bx1 - 1, by1 - 1], radius=11, outline=(214, 179, 108, 205), width=2)
        bd.rounded_rectangle([bx0 + 4, by0 + 4, bx1 - 5, by1 - 5], radius=8, outline=(214, 179, 108, 55), width=1)
        scene = Image.alpha_composite(scene, bl)

        # selected label shadow + gold text
        sh_txt = Image.new("RGBA", (W, H), (0, 0, 0, 0))
        draw_tracked_text(sh_txt, "BEGIN VOYAGE", W / 2.0, 503 + 1.6, "CormorantGaramond", 33, "SemiBold", 3.6,
                          (7, 16, 18), alpha=200)
        scene = Image.alpha_composite(scene, sh_txt)
        main_txt = Image.new("RGBA", (W, H), (0, 0, 0, 0))
        tw_sel = draw_tracked_text(main_txt, "BEGIN VOYAGE", W / 2.0, 503, "CormorantGaramond", 33, "SemiBold", 3.6,
                                   (214, 179, 108), alpha=255)
        d = ImageDraw.Draw(main_txt)
        for dx_ in (-tw_sel / 2.0 - 26, tw_sel / 2.0 + 26):
            cx_ = W / 2.0 + dx_
            d.polygon([(cx_, 498), (cx_ + 5.5, 503), (cx_, 508), (cx_ - 5.5, 503)], fill=(214, 179, 108, 230))
        # unselected labels (dark ink with tiny gold diamond markers)
        row_col = tuple((P("main_ink") * 255.0).astype(int))
        for label, yc in [("CONTINUE", 592.0), ("SETTINGS", 660.0), ("CREDITS", 728.0)]:
            lw = draw_tracked_text(main_txt, label, W / 2.0, yc, "CormorantGaramond", 33, "SemiBold", 3.6,
                                   row_col, alpha=248)
            for dx_ in (-lw / 2.0 - 26, lw / 2.0 + 26):
                cx_ = W / 2.0 + dx_
                d.polygon([(cx_, yc - 4.2), (cx_ + 4.6, yc), (cx_, yc + 4.2), (cx_ - 4.6, yc)],
                          fill=(154, 112, 47, 185))
        scene = Image.alpha_composite(scene, main_txt)

        # selection ornament under the selected row
        sel = _resize_rgba_premul(_load_asset("ButtonSelectionMarker.png"), 318, 35)
        layer = Image.new("RGBA", (W, H), (0, 0, 0, 0))
        layer.paste(sel, ((W - 318) // 2, 535))
        scene = Image.alpha_composite(scene, layer)

    if mode == "loading":
        # divider under subtitle
        div = _resize_rgba_premul(_load_asset("ButtonDivider.png"), 480, 34)
        layer = Image.new("RGBA", (W, H), (0, 0, 0, 0))
        layer.paste(div, ((W - 480) // 2, 408))
        scene = Image.alpha_composite(scene, layer)

        # loading seal + progress ring
        seal_cx, seal_cy, seal_sz = W / 2.0, 742.0, 152
        seal = _resize_rgba_premul(_load_asset("LoadingSeal.png"), seal_sz, seal_sz)
        # progress ring behind seal
        ring_layer = Image.new("RGBA", (W, H), (0, 0, 0, 0))
        rd = ImageDraw.Draw(ring_layer)
        r_out = 96
        bbox = [seal_cx - r_out, seal_cy - r_out, seal_cx + r_out, seal_cy + r_out]
        rd.arc(bbox, start=-90, end=270, fill=(154, 112, 47, 80), width=5)
        rd.arc(bbox, start=-90, end=-90 + int(360 * 0.64), fill=(214, 179, 108, 235), width=5)
        # end cap bead
        ea = math.radians(-90 + 360 * 0.64)
        ex, ey = seal_cx + r_out * math.cos(ea), seal_cy + r_out * math.sin(ea)
        rd.ellipse([ex - 7, ey - 7, ex + 7, ey + 7], fill=(214, 179, 108, 255))
        rd.ellipse([ex - 3, ey - 3, ex + 3, ey + 3], fill=(200, 120, 62, 255))
        # cardinal ticks around ring
        for ang in (-90, 0, 90, 180):
            a_ = math.radians(ang)
            rd.ellipse([seal_cx + (r_out + 12) * math.cos(a_) - 3, seal_cy + (r_out + 12) * math.sin(a_) - 3,
                        seal_cx + (r_out + 12) * math.cos(a_) + 3, seal_cy + (r_out + 12) * math.sin(a_) + 3],
                       fill=(214, 179, 108, 210))
        scene = Image.alpha_composite(scene, ring_layer)
        layer = Image.new("RGBA", (W, H), (0, 0, 0, 0))
        layer.paste(seal, (int(seal_cx - seal_sz / 2), int(seal_cy - seal_sz / 2)))
        scene = Image.alpha_composite(scene, layer)

        # soft parchment wash so the loading caption stays clear of the chart markings below it
        wash = Image.new("RGBA", (W, H), (0, 0, 0, 0))
        wcol = mix(P("parchment_base"), P("parchment_highlight"), 0.35) * 255.0
        ImageDraw.Draw(wash).ellipse([W / 2.0 - 445, 832, W / 2.0 + 445, 920],
                                     fill=(int(wcol[0]), int(wcol[1]), int(wcol[2]), 205))
        wash = wash.filter(ImageFilter.GaussianBlur(26))
        scene = Image.alpha_composite(scene, wash)

        t_layer = Image.new("RGBA", (W, H), (0, 0, 0, 0))
        cap_col = tuple((mix(P("main_ink"), P("muted_ink"), 0.22) * 255.0).astype(int))
        draw_tracked_text(t_layer, "CHARTING THE STRAIT  ·  64%", W / 2.0, 858, "EBGaramond", 25, "SemiBold", 4.0,
                          cap_col, 250)
        tip_col = tuple((mix(P("muted_ink"), P("main_ink"), 0.18) * 255.0).astype(int))
        draw_tracked_text(t_layer, "The storm remembers every ship that sails beneath it.", W / 2.0, 890,
                          "EBGaramond", 21, "Medium", 0.6, tip_col, 236)
        scene = Image.alpha_composite(scene, t_layer)

    # ---------------- footer outside board (on the dark ledge) ----------------
    if mode in ("title", "loading"):
        f_layer = Image.new("RGBA", (W, H), (0, 0, 0, 0))
        foot_col = mix(P("moon_teal"), P("parchment_highlight"), 0.42)
        ftxt = "CHAPTER I   ·   THE TEMPEST STRAIT"
        fw = draw_tracked_text(f_layer, ftxt, W / 2.0, 1045, "EBGaramond", 17, "SemiBold", 4.2,
                               tuple((foot_col * 255.0).astype(int)), 220)
        d = ImageDraw.Draw(f_layer)
        for side in (-1, 1):
            cx_ = W / 2.0 + side * (fw / 2.0 + 26)
            d.polygon([(cx_, 1040.5), (cx_ + 4.5, 1045), (cx_, 1049.5), (cx_ - 4.5, 1045)],
                      fill=(214, 179, 108, 190))
        scene = Image.alpha_composite(scene, f_layer)

    # ---------------- global vignette from the baked asset ----------------
    out = _pil_to_float(scene)
    vig_layer = _resize_rgba_premul(_load_asset("Vignette.png"), W, H)
    vstrength = 0.85 if mode == "title" else 0.90
    out = _blend_pil_layer(out, vig_layer, opacity=vstrength)
    # subtle unifying film grain
    rng = np.random.default_rng(5150)
    out = clip01(out + rng.normal(0.0, 1.0, (H, W, 1)).astype(np.float32) * 0.006)
    print(f"[{mode}] composed in {time.time()-t0:.1f}s")
    return out


def make_parchment_closeup():
    t0 = time.time()
    out = _compose_board_scene("closeup")
    img = _float_to_pil(out)
    path = save_png(img, "ParchmentCloseup.png")
    print(f"[closeup] {path.name} {img.size} {path.stat().st_size/1e6:.2f} MB ({time.time()-t0:.1f}s)")
    return img


def make_title_mockup():
    t0 = time.time()
    out = _compose_board_scene("title")
    img = _float_to_pil(out)
    path = save_png(img, "TitleScreenMockup_16x9.png")
    print(f"[title] {path.name} {img.size} {path.stat().st_size/1e6:.2f} MB ({time.time()-t0:.1f}s)")
    return img


def make_loading_mockup():
    t0 = time.time()
    out = _compose_board_scene("loading")
    img = _float_to_pil(out)
    path = save_png(img, "LoadingScreenMockup_16x9.png")
    print(f"[loading] {path.name} {img.size} {path.stat().st_size/1e6:.2f} MB ({time.time()-t0:.1f}s)")
    return img


# ============================================================================
# 9. FontSpecimen.png (OFL candidate comparison sheet, 1920x1200)
# ============================================================================
def _spec_pill(layer: Image.Image, x0: int, y0: int, x1: int, y1: int, radius: int,
               top_rgb=None, bot_rgb=None):
    bw, bh = x1 - x0, y1 - y0
    m = rounded_rect_mask(bw, bh, 0, 0, bw - 1, bh - 1, radius, ss=2)
    top_rgb = P("deep_teal") if top_rgb is None else top_rgb
    bot_rgb = mix(P("deep_teal"), P("midnight"), 0.62) if bot_rgb is None else bot_rgb
    grad = band_vgradient(bh, bw, 0, bh, [(0.0, mix(top_rgb, P("moon_teal"), 0.10)), (0.5, top_rgb), (1.0, bot_rgb)])
    arr = np.dstack([clip01(grad) * 255.0, m * 250.0]).astype(np.uint8)
    reg = Image.fromarray(arr, "RGBA")
    layer.paste(reg, (x0, y0), reg)
    d = ImageDraw.Draw(layer)
    d.rounded_rectangle([x0, y0, x1 - 1, y1 - 1], radius=radius, outline=(214, 179, 108), width=2)
    d.rounded_rectangle([x0 + 3, y0 + 3, x1 - 4, y1 - 4], radius=max(2, radius - 3), outline=(214, 179, 108), width=1)


def _spec_diamond(d: ImageDraw.ImageDraw, cx: float, cy: float, r: float, fill):
    d.polygon([(cx, cy - r), (cx + r, cy), (cx, cy + r), (cx - r, cy)], fill=fill)


def make_font_specimen():
    t0 = time.time()
    W, H = 1920, 1200
    yy, xx = np.mgrid[0:H, 0:W].astype(np.float32)
    xn, yn = xx / (W - 1), yy / (H - 1)
    # dark atlas background with a soft teal glow behind the header
    bg = np.broadcast_to(mix(P("midnight"), P("deep_teal"), 0.22), (H, W, 3)).copy()
    glow = np.exp(-(((xn - 0.5) / 0.52) ** 2 + ((yn - 0.10) / 0.34) ** 2))
    bg = clip01(bg + mix(P("deep_teal"), P("moon_teal"), 0.30)[None, None, :] * (glow * 0.32)[..., None])
    n = fbm(W, H, 3301, base=(8, 6), octaves=4) - 0.5
    bg = clip01(bg + n[..., None] * 0.035)
    vt = np.sqrt(((xn - 0.5) / 0.62) ** 2 + ((yn - 0.5) / 0.62) ** 2)
    bg = mix(bg, P("midnight"), clip01(smoothstep(0.6, 1.15, vt)) * 0.55)
    bg += np.random.default_rng(3311).normal(0, 1, (H, W, 1)).astype(np.float32) * 0.004
    canvas = _float_to_pil(clip01(bg)).convert("RGBA")

    # ---------------- header ----------------
    emb = _resize_rgba_premul(_load_asset("Emblem.png"), 78, 78)
    hl = Image.new("RGBA", (W, H), (0, 0, 0, 0))
    hl.paste(emb, (70, 42))
    canvas = Image.alpha_composite(canvas, hl)

    txt = Image.new("RGBA", (W, H), (0, 0, 0, 0))
    f_title = font("Cinzel", 46, "Bold")
    ImageDraw.Draw(txt).text((170, 88), "TEMPEST TIDE", font=f_title, fill=(231, 217, 185, 255), anchor="ls")
    draw_tracked_text_left(txt, "TYPOGRAPHY SPECIMEN  ·  SIL OFL SERIF CANDIDATES", 172, 118, "EBGaramond", 17,
                           "SemiBold", 3.0, (160, 178, 178), 245)
    # right-side header meta
    f_meta = font("EBGaramond", 16, "Medium")
    d = ImageDraw.Draw(txt)
    d.text((W - 72, 78), "LIVE UI TARGET: Enum.Font.Garamond", font=f_meta, fill=(200, 190, 165, 230), anchor="rs")
    d.text((W - 72, 104), "DESKTOP 34 px  ·  MOBILE 27 px  ·  TRACKING +2.4…+3.2", font=f_meta,
           fill=(140, 166, 172, 235), anchor="rs")
    # header rule
    d.line([(72, 144), (W - 72, 144)], fill=(143, 124, 91, 230), width=2)
    _spec_diamond(d, W / 2.0, 144, 5.5, (214, 179, 108, 255))
    d.line([(72, 148), (W - 72, 148)], fill=(73, 51, 41, 230), width=1)
    canvas = Image.alpha_composite(canvas, txt)

    # ---------------- candidate cards ----------------
    candidates = [
        dict(name="Cinzel", weight="Bold", cat="CANDIDATE 01  ·  DISPLAY CAPITALS",
             meta="Google Fonts  ·  SIL OFL 1.1  ·  Cinzel[wght] Regular / Bold / Black",
             notes=["High-contrast Roman capitals for the wordmark and", "headings. Keep to short labels; pair with generous", "tracking and avoid long reading lines."]),
        dict(name="CormorantGaramond", display="Cormorant Garamond", weight="SemiBold",
             cat="CANDIDATE 02  ·  LIVE UI (RECOMMENDED)",
             meta="Google Fonts  ·  SIL OFL 1.1  ·  CormorantGaramond[wght]",
             notes=["Closest visual match to Roblox Enum.Font.Garamond.", "Recommended for live menu buttons, subtitles and", "selected-row labels at 28–36 px."]),
        dict(name="EBGaramond", display="EB Garamond", weight="SemiBold",
             cat="CANDIDATE 03  ·  ALTERNATE UI / CAPTIONS",
             meta="Google Fonts  ·  SIL OFL 1.1  ·  EBGaramond[wght]",
             notes=["Sturdier old-style Garamond with stronger hairlines.", "Good fallback for captions, coordinate stamps and", "small metadata where ink must stay crisp."]),
    ]
    cw, ch, gap = 580, 884, 22
    x0s = [64, 64 + cw + gap, 64 + 2 * (cw + gap)]
    y0 = 170
    card_fill_col = P("parchment_base")
    for idx, cand in enumerate(candidates):
        ox, oy = x0s[idx], y0
        # card shadow
        sh = Image.new("RGBA", (W, H), (0, 0, 0, 0))
        ImageDraw.Draw(sh).rounded_rectangle([ox + 2, oy + 12, ox + cw + 2, oy + ch + 12], radius=16,
                                             fill=(3, 12, 15, 160))
        sh = sh.filter(ImageFilter.GaussianBlur(14))
        canvas = Image.alpha_composite(canvas, sh)
        # textured parchment card
        cm = rounded_rect_mask(cw, ch, 0, 0, cw - 1, ch - 1, 13, ss=2)
        cy_, cx_ = np.mgrid[0:ch, 0:cw].astype(np.float32)
        cxn, cyn = cx_ / (cw - 1), cy_ / (ch - 1)
        tn = fbm(cw, ch, 4100 + idx * 17, base=(5, 6), octaves=4) - 0.5
        tcr = mix(P("parchment_base"), P("parchment_highlight"), 0.28 - 0.26 * cyn + tn * 0.35)
        tcr = mix(tcr, P("parchment_shadow"), clip01(smoothstep(0.55, 1.05, np.sqrt((cxn - 0.5) ** 2 + (cyn - 0.45) ** 2) * 1.35)) * 0.24)
        tcr = clip01(tcr + tn[..., None] * 0.05 + np.random.default_rng(4200 + idx).normal(0, 1, (ch, cw, 1)).astype(np.float32) * 0.008)
        card_arr = np.dstack([tcr * 255.0, cm * 255.0]).astype(np.uint8)
        card_img = Image.fromarray(card_arr, "RGBA")
        layer = Image.new("RGBA", (W, H), (0, 0, 0, 0))
        layer.paste(card_img, (ox, oy), card_img)
        canvas = Image.alpha_composite(canvas, layer)

        # card borders
        l2 = Image.new("RGBA", (W, H), (0, 0, 0, 0))
        d2 = ImageDraw.Draw(l2)
        d2.rounded_rectangle([ox + 1, oy + 1, ox + cw - 2, oy + ch - 2], radius=13, outline=(41, 34, 27, 255), width=3)
        d2.rounded_rectangle([ox + 9, oy + 9, ox + cw - 10, oy + ch - 10], radius=8, outline=(122, 104, 77, 255), width=1)
        canvas = Image.alpha_composite(canvas, l2)

        # card content on an overlay layer
        cl = Image.new("RGBA", (W, H), (0, 0, 0, 0))
        cd = ImageDraw.Draw(cl)
        ink = (41, 34, 27, 255)
        muted = (91, 76, 56, 255)
        gold_dark = (154, 112, 47, 255)
        gold_light = (214, 179, 108, 255)
        rule_col = (122, 104, 77, 255)
        lx = ox + 34

        # category
        draw_tracked_text_left(cl, cand["cat"], lx, oy + 44, "EBGaramond", 14, "SemiBold", 3.0, gold_dark, 255)
        # candidate name in its own typeface
        fname = cand.get("display", cand["name"]).replace("CormorantGaramond", "Cormorant Garamond")
        f_big = font(cand["name"], 56, cand["weight"])
        cd.text((lx - 2, oy + 106), fname, font=f_big, fill=ink, anchor="ls")
        # meta
        cd.text((lx, oy + 136), cand["meta"], font=font("EBGaramond", 15, "Medium"), fill=muted, anchor="ls")
        cd.line([(lx, oy + 156), (ox + cw - 34, oy + 156)], fill=rule_col, width=2)

        # glyph set
        draw_tracked_text_left(cl, "GLYPH SET  ·  CAPITALS & NUMERALS", lx, oy + 190, "EBGaramond", 13, "SemiBold", 2.6, gold_dark, 255)
        f_glyph = font(cand["name"], 22, cand["weight"])
        draw_tracked_text_left(cl, "ABCDEFGHIJKLMNOPQRSTUVWXYZ", lx, oy + 224, cand["name"], 22, cand["weight"], 0.4, ink, 255)
        draw_tracked_text_left(cl, "abcdefghijklmnopqrstuvwxyz  0123456789", lx, oy + 254, cand["name"], 19,
                               cand["weight"], 0.3, muted, 255)

        # ---- desktop 34px ----
        draw_tracked_text_left(cl, "MENU LABELS  ·  DESKTOP 34 PX", lx, oy + 298, "EBGaramond", 13, "SemiBold", 2.6, gold_dark, 255)
        pill_top = oy + 316
        _spec_pill(cl, ox + 32, pill_top, ox + cw - 32, pill_top + 52, 9)
        cd = ImageDraw.Draw(cl)

        def baseline_for(fnt, cy_):
            bb = fnt.getbbox("H", anchor="ls")
            return cy_ - (bb[1] + bb[3]) / 2.0

        fD = font(cand["name"], 34, cand["weight"])
        bbD = fD.getbbox("H", anchor="ls")
        capD = -bbD[1]
        baseD = pill_top + 52 / 2.0 + capD / 2.0
        _spec_diamond(cd, ox + 56, pill_top + 26, 5.5, gold_light)
        draw_tracked_text_left(cl, "BEGIN VOYAGE", ox + 76, baseD, cand["name"], 34, cand["weight"], 3.0, gold_light, 255)
        for k, lbl in enumerate(["CONTINUE", "SETTINGS", "CREDITS"]):
            yc = oy + 396 + k * 36
            _spec_diamond(cd, ox + 56, yc, 4.6, (154, 112, 47, 255))
            bb = fD.getbbox("H", anchor="ls")
            draw_tracked_text_left(cl, lbl, ox + 76, yc - (bb[1] + bb[3]) / 2.0, cand["name"], 34,
                                   cand["weight"], 3.0, ink, 255)

        cd.line([(lx, oy + 500), (ox + cw - 34, oy + 500)], fill=rule_col, width=1)

        # ---- mobile 27px ----
        draw_tracked_text_left(cl, "MENU LABELS  ·  MOBILE 27 PX", lx, oy + 528, "EBGaramond", 13, "SemiBold", 2.6, gold_dark, 255)
        mp = oy + 546
        _spec_pill(cl, ox + 32, mp, ox + cw - 32, mp + 42, 8)
        cd = ImageDraw.Draw(cl)
        fM = font(cand["name"], 27, cand["weight"])
        bbM = fM.getbbox("H", anchor="ls")
        capM = -bbM[1]
        baseM = mp + 21 + capM / 2.0
        _spec_diamond(cd, ox + 52, mp + 21, 4.6, gold_light)
        draw_tracked_text_left(cl, "BEGIN VOYAGE", ox + 69, baseM, cand["name"], 27, cand["weight"], 2.4, gold_light, 255)
        for k, lbl in enumerate(["CONTINUE", "SETTINGS", "CREDITS"]):
            yc = oy + 616 + k * 33
            _spec_diamond(cd, ox + 52, yc, 3.8, (154, 112, 47, 255))
            draw_tracked_text_left(cl, lbl, ox + 69, yc - (bbM[1] + bbM[3]) / 2.0, cand["name"], 27,
                                   cand["weight"], 2.4, ink, 255)

        cd.line([(lx, oy + 712), (ox + cw - 34, oy + 712)], fill=rule_col, width=1)

        # usage notes
        draw_tracked_text_left(cl, "USAGE NOTES", lx, oy + 740, "EBGaramond", 13, "SemiBold", 2.6, gold_dark, 255)
        for k, line in enumerate(cand["notes"]):
            cd.text((lx, oy + 767 + k * 23), line, font=font("EBGaramond", 16, "Medium"), fill=muted, anchor="ls")
        cd.text((lx, oy + ch - 22), "OFL 1.1  ·  bundled in assets/menu/fonts/", font=font("EBGaramond", 14, "Medium"),
                fill=(112, 96, 72, 255), anchor="ls")
        canvas = Image.alpha_composite(canvas, cl)

    # ---------------- footer strip ----------------
    ft = Image.new("RGBA", (W, H), (0, 0, 0, 0))
    fd = ImageDraw.Draw(ft)
    fd.line([(64, 1086), (W - 64, 1086)], fill=(73, 51, 41, 255), width=1)
    _spec_diamond(fd, W / 2.0, 1086, 4.5, (154, 112, 47, 255))
    f_foot = font("EBGaramond", 15, "Medium")
    fd.text((64, 1118), "PALETTE  ·  Midnight #071A20  ·  Deep Teal #102B31  ·  Parchment Base #D8C8A4  ·  Main Ink #29221B  ·  "
                        "Aged Gold #9A702F  ·  Light Gold #D6B36C", font=f_foot, fill=(168, 172, 158, 235), anchor="ls")
    fd.text((64, 1144), "SOURCE  ·  Google Fonts GitHub (github.com/google/fonts, ofl/cinzel, ofl/cormorantgaramond, ofl/ebgaramond)  ·  "
                        "SIL Open Font License 1.1 (OFL_*.txt beside the TTFs)", font=f_foot, fill=(110, 140, 148, 240), anchor="ls")
    fd.text((W - 64, 1118), "LIVE UI  ·  Roblox Enum.Font.Garamond", font=f_foot, fill=(200, 190, 165, 235), anchor="rs")
    fd.text((W - 64, 1144), "MENU WORDMARK  ·  pre-rendered PNG (TEMPEST_TIDE_Logo.png)", font=f_foot,
            fill=(200, 190, 165, 235), anchor="rs")
    canvas = Image.alpha_composite(canvas, ft)

    img = canvas.convert("RGB")
    path = save_png(img, "FontSpecimen.png")
    print(f"[specimen] {path.name} {img.size} {path.stat().st_size/1e6:.2f} MB ({time.time()-t0:.1f}s)")
    return img

# ============================================================================
# Registry / CLI
# ============================================================================
GENERATORS = {
    "logo": make_logo,
    "emblem": make_emblem,
    "parchment": make_parchment_base,
    "cartography": make_cartography,
    "route": make_route_line,
    "marker": make_compass_marker,
    "divider": make_button_divider,
    "selector": make_button_selection_marker,
    "vignette": make_vignette,
    "frame": make_frame_ornament,
    "seal": make_loading_seal,
    "closeup": make_parchment_closeup,
    "title": make_title_mockup,
    "loading": make_loading_mockup,
    "specimen": make_font_specimen,
}


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--only", default="", help="comma separated generator keys")
    args = ap.parse_args()
    OUT.mkdir(parents=True, exist_ok=True)
    keys = [k.strip() for k in args.only.split(",") if k.strip()] or list(GENERATORS)
    for k in keys:
        if k not in GENERATORS:
            print(f"unknown key {k}; available: {', '.join(GENERATORS)}", file=sys.stderr)
            sys.exit(2)
        GENERATORS[k]()


if __name__ == "__main__":
    main()
