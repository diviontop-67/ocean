#!/usr/bin/env python3
"""Tempest Tide ornate-frame menu board art generator (wide 1.623:1 opening).

Regenerates the parchment base and cartography overlay for the wider inner
opening of the user-supplied ornate frame model (15.526 x 9.567 studs, aspect
1.6228). Reuses the raster/vector helpers from tools/gen_menu_art.py so the
palette, paper grain and antique chart ink stay identical to the rest of the
menu art.

Usage:
    python tools/gen_menu_frame_art.py [--only parchment,cartography,mockup]

Outputs (assets/menu/):
    frame_parchment_wide.png    2048x1262 opaque aged chart paper
    frame_cartography_wide.png  2048x1262 transparent chart overlay
    frame_mockup.png            1553x957 reference composite (logo/emblem/UI safe zone)
"""
from __future__ import annotations

import argparse
import math
import sys
import time
from pathlib import Path

import cv2
import numpy as np
from PIL import Image

ROOT = Path(__file__).resolve().parent.parent
sys.path.insert(0, str(ROOT / "tools"))
import gen_menu_art as G  # noqa: E402

OUT = ROOT / "assets" / "menu"
W, H = 2048, 1262  # exact 1.62282 aspect (frame inner opening)

# Board art layout constants shared with src/menu/MenuSceneConfig.luau.
LOGO_ASPECT = 3600 / 531
LOGO_CENTER = (0.500, 0.195)
LOGO_WIDTH_FRAC = 0.63119  # 9.8 studs on the 15.526-stud opening
LOGO_HEIGHT_FRAC = LOGO_WIDTH_FRAC * (W / H) / LOGO_ASPECT  # 0.15109
EMBLEM_CENTER = (0.500, 0.066)
EMBLEM_PX = 64  # square pixels


def _text(art: np.ndarray, text: str, x: float, y: float, size: int, val: int,
          weight: str = "SemiBold", tracking: float = 0.0, rot: float = 0.0,
          anchor: str = "mm", fname: str = "EBGaramond"):
    ta = G._text_alpha(art.shape[1], art.shape[0], text, fname, size, x, y,
                       weight=weight, tracking=tracking, anchor=anchor, rotate=rot)
    np.maximum(art, np.clip(ta * val, 0, 255).astype(np.uint8), out=art)


# ============================================================================
# Parchment base (wide)
# ============================================================================
def make_parchment_wide() -> Image.Image:
    t0 = time.time()
    rng = np.random.default_rng(1847)
    yy, xx = np.mgrid[0:H, 0:W].astype(np.float32)
    xn, yn = xx / (W - 1), yy / (H - 1)

    base_c, hi_c, sh_c = G.P("parchment_base"), G.P("parchment_highlight"), G.P("parchment_shadow")
    ink_c, mut_c = G.P("main_ink"), G.P("muted_ink")

    n_macro = G.fbm(W, H, 5101, base=(5, 4), octaves=5) - 0.5
    n_med = G.fbm(W, H, 5102, base=(19, 13), octaves=5) - 0.5
    n_fine = G.fbm(W, H, 5103, base=(120, 78), octaves=3) - 0.5

    # Board-shaped falloff, warped so edges are not a perfect oval.
    dx, dy = (xn - 0.5) / 0.66, (yn - 0.49) / 0.62
    t = np.sqrt(dx * dx + dy * dy)
    tw = t + n_macro * 0.24 + n_med * 0.07
    center_f = G.smoothstep(0.86, 0.08, tw)
    edge_f = G.smoothstep(0.60, 1.10, tw)
    corner_f = G.smoothstep(0.94, 1.24, tw)

    col = np.empty((H, W, 3), np.float32)
    col[:] = base_c
    col = G.mix(col, hi_c, 0.10 + 0.38 * center_f)
    col = G.mix(col, base_c, 0.35)
    col = G.mix(col, sh_c, G.clip01(edge_f) * 0.60)
    col = G.mix(col, G.mix(sh_c, ink_c, 0.20), G.clip01(corner_f) * 0.56)

    # Water stains / damp tide marks kept near the margins.
    stains = [
        (0.075, 0.20, 0.115, 0.24, 0.88),
        (0.935, 0.74, 0.105, 0.24, 0.84),
        (0.185, 0.945, 0.155, 0.10, 0.72),
        (0.845, 0.075, 0.145, 0.14, 0.70),
        (0.025, 0.64, 0.075, 0.19, 0.78),
        (0.975, 0.32, 0.075, 0.19, 0.74),
        (0.56, 0.025, 0.22, 0.075, 0.50),
        (0.42, 0.975, 0.20, 0.075, 0.52),
        (0.70, 0.06, 0.09, 0.09, 0.46),
        (0.27, 0.06, 0.08, 0.08, 0.42),
    ]
    stain_col = G.mix(sh_c, mut_c, 0.28)
    for i, (scx, scy, srx, sry, st) in enumerate(stains):
        r = np.sqrt(((xn - scx) / srx) ** 2 + ((yn - scy) / sry) ** 2)
        warp = (G.fbm(W, H, 6200 + i, base=(9, 7), octaves=4) - 0.5) * 0.62
        rw = r + warp
        body = G.smoothstep(1.08, 0.62, rw)
        rim = np.exp(-((rw - 0.88) / 0.075) ** 2)
        halo = G.smoothstep(1.34, 1.04, rw) * G.smoothstep(0.94, 1.06, rw)
        fine = 0.72 + 0.56 * G.fbm(W, H, 6300 + i, base=(24, 18), octaves=3)
        amt = G.clip01(body * 0.42 + rim * 0.68) * st * fine
        col = G.mix(col, stain_col, G.clip01(amt) * 0.46)
        col = G.mix(col, hi_c, G.clip01(halo * st * 0.22))

    # Mottled tone + paper tooth.
    mott = 1.0 + n_macro * 0.115 + n_med * 0.085 + n_fine * 0.055
    col *= mott[..., None]
    col[..., 0] += n_macro * 0.014 + n_med * 0.006
    col[..., 2] -= n_macro * 0.020 + n_med * 0.007

    laid = (np.sin(yy * (2 * math.pi / 5.6) + n_med * 5.0) * 0.0052 +
            np.sin(xx * (2 * math.pi / 4.9) + n_fine * 4.0) * 0.0029)
    col += laid[..., None]

    # Foxing specks, clustered toward the edges.
    fox = np.zeros((H, W), np.uint8)
    for _ in range(520):
        for _ in range(8):
            fx, fy = rng.uniform(0.02, 0.98), rng.uniform(0.02, 0.98)
            dd = math.sqrt(((fx - 0.5) / 0.5) ** 2 + ((fy - 0.5) / 0.5) ** 2)
            if rng.random() < 0.2 + 0.85 * min(1.0, dd ** 2):
                break
        rad = 0.7 + 2.9 * rng.random() ** 2.4
        val = int(40 + 135 * rng.random())
        cv2.circle(fox, (int(fx * W * 16), int(fy * H * 16)), max(1, int(rad * 16)), val, -1,
                   cv2.LINE_AA, shift=4)
        if rng.random() < 0.35:
            sx_, sy_ = fx * W + rng.normal(0, 4), fy * H + rng.normal(0, 4)
            cv2.circle(fox, (int(sx_ * 16), int(sy_ * 16)), max(1, int(rad * 0.45 * 16)),
                       int(val * 0.8), -1, cv2.LINE_AA, shift=4)
    fox_a = G.blur_mask(fox.astype(np.float32) / 255.0, 0.45)
    col = G.mix(col, G.mix(sh_c, mut_c, 0.45), fox_a * 0.52)

    # Paper fibres.
    light_m = np.zeros((H, W), np.uint8)
    dark_m = np.zeros((H, W), np.uint8)
    for _ in range(3800):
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
    light_a = G.blur_mask(light_m.astype(np.float32) / 255.0, 0.42)
    dark_a = G.blur_mask(dark_m.astype(np.float32) / 255.0, 0.42)
    col = G.mix(col, G.mix(hi_c, G.WHITE_CREAM, 0.30), light_a * 0.52)
    col = G.mix(col, G.mix(sh_c, mut_c, 0.32), dark_a * 0.40)

    # Creases / fold lines kept to the margins and corners.
    creases = [
        ([(0.105, 0.015), (0.100, 0.24), (0.108, 0.50), (0.100, 0.76), (0.106, 0.985)], 0.58, 3),
        ([(0.895, 0.012), (0.900, 0.26), (0.893, 0.52), (0.899, 0.78), (0.894, 0.988)], 0.50, 3),
        ([(0.015, 0.885), (0.24, 0.878), (0.50, 0.890), (0.76, 0.880), (0.985, 0.886)], 0.50, 3),
        ([(0.015, 0.085), (0.20, 0.078), (0.44, 0.090), (0.62, 0.082)], 0.40, 4),
        ([(0.805, 0.012), (0.865, 0.055), (0.930, 0.095), (0.986, 0.158)], 0.70, 3),
        ([(0.012, 0.902), (0.060, 0.932), (0.108, 0.985)], 0.62, 3),
        ([(0.028, 0.130), (0.085, 0.152), (0.140, 0.158)], 0.42, 4),
        ([(0.975, 0.55), (0.942, 0.58), (0.918, 0.62)], 0.34, 4),
    ]
    crease_dark = np.zeros((H, W), np.float32)
    crease_light = np.zeros((H, W), np.float32)
    for pts, strength, wd in creases:
        m = G._ink_mask(W, H)
        G._ink_poly(m, G._wobble(pts, amp=3.0, seed=len(creases) * 7 + int(pts[0][0] * 1000), n_per=30),
                    wd, 255)
        ma = m.astype(np.float32) / 255.0
        crease_dark = np.maximum(crease_dark, G.blur_mask(ma, 1.5) * strength)
        crease_light = np.maximum(crease_light, G.shift2d(G.blur_mask(ma, 1.9), 3, 3) * strength)
        col = G.mix(col, G.mix(sh_c, mut_c, 0.35), G.blur_mask(ma, 9.0) * strength * 0.055)
    col = G.mix(col, G.mix(sh_c, ink_c, 0.28), G.clip01(crease_dark) * 0.36)
    col = G.mix(col, hi_c, G.clip01(crease_light) * 0.34)

    # Faded baked cartography hints (margins only, protected centre/lower zone).
    hint = G._ink_mask(W, H)
    for gx in np.linspace(120, W - 120, 12):
        pts = [(gx + 6 * math.sin(yy_ / 150.0 + gx * 0.01), yy_) for yy_ in np.linspace(36, H - 36, 16)]
        G._ink_poly(hint, pts, 1.4, 150)
    for gy in np.linspace(110, H - 110, 8):
        pts = [(xx_, gy + 5 * math.sin(xx_ / 210.0 + gy * 0.012)) for xx_ in np.linspace(36, W - 36, 16)]
        G._ink_poly(hint, pts, 1.4, 150)

    def rough_island(cx, cy, rx, ry, seed, n=110, strength=200):
        r = np.random.default_rng(seed)
        a = np.linspace(0, 2 * math.pi, n, endpoint=False)
        rad = (1 + 0.20 * np.sin(3 * a + r.uniform(0, 6)) + 0.12 * np.sin(5 * a + r.uniform(0, 6)) +
               0.07 * np.sin(9 * a + r.uniform(0, 6)) + 0.04 * np.sin(15 * a + r.uniform(0, 6)))
        pts = np.stack([cx + rx * rad * np.cos(a), cy + ry * rad * np.sin(a)], 1)
        G._ink_poly(hint, pts, 2.2, strength, closed=True)
        G._ink_poly(hint, pts * 0.985 + np.array([cx, cy]) * 0.015, 1.3, int(strength * 0.7), closed=True)
        return pts

    rough_island(78, 430, 135, 185, 71)
    rough_island(1975, 860, 165, 235, 72)
    rough_island(1660, 1210, 185, 86, 73)
    rough_island(390, 1210, 140, 70, 74)
    rough_island(860, 58, 140, 52, 75)
    rough_island(1420, 56, 110, 44, 76)
    # faint wind rose bottom-left
    rcx, rcy, rr_ = 260.0, 985.0, 172.0
    for k in range(16):
        a = k * math.pi / 8
        G._ink_poly(hint, [(rcx, rcy), (rcx + rr_ * 1.68 * math.cos(a), rcy + rr_ * 1.68 * math.sin(a))],
                    1.3, 125)
    G._ink_circle(hint, rcx, rcy, rr_, val=165, width=2.2)
    G._ink_circle(hint, rcx, rcy, rr_ * 0.82, val=130, width=1.4)
    for k in range(8):
        a = -math.pi / 2 + k * math.pi / 4
        r_tip = rr_ * (0.94 if k % 2 == 0 else 0.6)
        va = a + math.pi / 8
        vr = rr_ * 0.24
        pts = [(rcx, rcy),
               (rcx + vr * math.cos(va - math.pi / 4), rcy + vr * math.sin(va - math.pi / 4)),
               (rcx + r_tip * math.cos(a), rcy + r_tip * math.sin(a)),
               (rcx + vr * math.cos(va + math.pi / 4), rcy + vr * math.sin(va + math.pi / 4))]
        G._ink_poly(hint, pts, 1.9, 180, closed=True)

    quiet_t = np.sqrt(((xn - 0.5) / 0.40) ** 2 + ((yn - 0.50) / 0.30) ** 2)
    protect = 1.0 - 0.94 * G.smoothstep(1.0, 0.42, quiet_t)
    hint_f = protect * (0.78 + 0.32 * G.fbm(W, H, 8111, base=(18, 14), octaves=3))
    hint_a = hint.astype(np.float32) / 255.0 * hint_f
    col = G.mix(col, G.mix(sh_c, mut_c, 0.50), hint_a * 0.21)

    # Edge wear, deckle shadow & final tooth.
    edge_px = np.minimum.reduce([xx, W - 1 - xx, yy, H - 1 - yy]) + n_med * 30.0
    rim = G.smoothstep(30.0, -2.0, edge_px)
    deck_hi = np.exp(-((edge_px - 42.0) / 11.0) ** 2)
    col = G.mix(col, G.mix(sh_c, ink_c, 0.42), G.clip01(rim) * 0.58)
    col = G.mix(col, hi_c, G.clip01(deck_hi) * 0.10)
    cdx, cdy = (xn - 0.5) * 2.0, (yn - 0.5) * 2.0
    corner_v = G.clip01((cdx * cdx + cdy * cdy) * 0.5 - 0.35)
    col = G.mix(col, G.mix(sh_c, ink_c, 0.35), corner_v * 0.20)
    grain = rng.normal(0.0, 1.0, (H, W)).astype(np.float32) * 0.0105
    col += grain[..., None]
    col = G.clip01(col)

    img = Image.fromarray((col * 255.0 + 0.5).astype(np.uint8), "RGB")
    path = G.save_png(img, "frame_parchment_wide.png")
    print(f"[frame_parchment_wide] {path.name} {img.size} {path.stat().st_size / 1e6:.2f} MB "
          f"({time.time() - t0:.1f}s)")
    return img


# ============================================================================
# Cartography overlay (wide)
# ============================================================================
def make_cartography_wide() -> Image.Image:
    t0 = time.time()
    art = np.zeros((H, W), np.uint8)
    rhumb = np.zeros((H, W), np.uint8)
    route = np.zeros((H, W), np.uint8)
    ship = np.zeros((H, W), np.uint8)
    rng = np.random.default_rng(31415)

    # Neatline / chart border.
    X0, Y0, X1, Y1 = 60.0, 58.0, W - 60.0, H - 58.0
    IX0, IY0, IX1, IY1 = 76.0, 74.0, W - 76.0, H - 74.0

    def wobbly_rect(x0, y0, x1, y1, seed, amp=1.8):
        base = [(x0, y0), (x1, y0), (x1, y1), (x0, y1), (x0, y0)]
        return G._wobble(base, amp=amp, seed=seed, n_per=34)

    G._ink_poly(art, wobbly_rect(X0, Y0, X1, Y1, 1, 1.8), 3.2, 236, closed=True)
    G._ink_poly(art, wobbly_rect(IX0, IY0, IX1, IY1, 2, 1.4), 1.6, 160, closed=True)
    tmp = np.zeros_like(art)
    for x in np.arange(IX0 + 16, IX1 - 8, 32.0):
        major = (int((x - IX0) // 32) % 5 == 0)
        ln = 14 if major else 8
        v = 215 if major else 150
        cv2.line(tmp, (int(x * 16), int((IY0 - 2) * 16)), (int(x * 16), int((IY0 - 2 + ln) * 16)),
                 v, 2 if major else 1, cv2.LINE_AA, shift=4)
        cv2.line(tmp, (int(x * 16), int((Y1 + 2) * 16)), (int(x * 16), int((Y1 + 2 - ln) * 16)),
                 v, 2 if major else 1, cv2.LINE_AA, shift=4)
    for y in np.arange(IY0 + 16, IY1 - 8, 32.0):
        major = (int((y - IY0) // 32) % 5 == 0)
        ln = 14 if major else 8
        v = 215 if major else 150
        cv2.line(tmp, (int(IX0 * 16), int(y * 16)), (int((IX0 + ln) * 16), int(y * 16)),
                 v, 2 if major else 1, cv2.LINE_AA, shift=4)
        cv2.line(tmp, (int(X1 * 16), int(y * 16)), (int((X1 - ln) * 16), int(y * 16)),
                 v, 2 if major else 1, cv2.LINE_AA, shift=4)
    np.maximum(art, tmp, out=art)
    for cxx, cyy in [(IX0, IY0), (IX1, IY0), (IX1, IY1), (IX0, IY1)]:
        pts = [(cxx, cyy - 13), (cxx + 13, cyy), (cxx, cyy + 13), (cxx - 13, cyy)]
        G._ink_poly(art, pts, 2.3, 220, closed=True)
        G._ink_circle(art, cxx, cyy, 3.4, val=210)

    # Rhumb line network radiating from the lower-left compass rose.
    c1x, c1y, R1 = 268.0, 982.0, 142.0
    rect = (IX0 + 4, IY0 + 4, IX1 - 4, IY1 - 4)
    tmp = np.zeros_like(rhumb)
    for k in range(32):
        ang = k * 2 * math.pi / 32
        end = G._clip_ray(c1x, c1y, ang, *rect)
        if not end:
            continue
        major = (k % 4 == 0)
        v = 255 if major else 185
        wd = 2.0 if major else 1.3
        cv2.line(tmp, (int(c1x * 16), int(c1y * 16)), (int(end[0] * 16), int(end[1] * 16)),
                 v, int(round(wd)), cv2.LINE_AA, shift=4)
    np.maximum(rhumb, tmp, out=rhumb)

    # Islands kept to the left/right margins and top corners so the centre
    # (wordmark + 2D menu options) stays calm.
    islands = [
        # far left
        (62, 430, 128, 190, 11, 36, 0.85),
        (232, 248, 62, 38, 12, 38, 1.0),
        (318, 152, 40, 25, 13, 30, 1.0),
        (176, 726, 66, 38, 14, 34, 1.0),
        (70, 1084, 94, 54, 15, 38, 1.0),
        # top margin islets
        (640, 118, 50, 24, 21, 32, 1.0),
        (940, 92, 38, 20, 22, 36, 1.0),
        (1640, 110, 54, 24, 23, 34, 1.0),
        # far right
        (1984, 550, 150, 228, 31, 42, 0.9),
        (1848, 274, 52, 36, 32, 38, 1.0),
        (1902, 826, 58, 38, 33, 30, 1.0),
        (1996, 1046, 100, 52, 34, 34, 1.0),
        (1722, 1126, 40, 24, 35, 40, 1.0),
        # bottom margin rocks
        (1364, 1184, 38, 20, 41, 32, 1.0),
        (560, 1198, 30, 17, 42, 34, 1.0),
    ]
    for (cx, cy, rx, ry, seed, hang, hs) in islands:
        pts = G._island_poly(cx, cy, rx, ry, seed)
        c = np.array([cx, cy], np.float32)
        for sc, on, off, wd, v in [(1.065, 15, 9, 1.8, 92), (1.14, 10, 14, 1.4, 66)]:
            p2 = c + (pts - c) * sc
            G._dash_closed(art, p2, on=on, off=off, width=wd, val=v)
        hatch = G._hatch_inside(W, H, pts, spacing=10.5 * hs, angle_deg=hang, width=1.15, val=122)
        np.maximum(art, hatch, out=art)
        pin = c + (pts - c) * 0.82
        G._ink_poly(art, np.vstack([pin, pin[:1]]), 1.5, 118, closed=True)
        G._ink_poly(art, np.vstack([pts, pts[:1]]), 3.2, 250, closed=True)
        p_echo = c + (pts - c) * 1.006 + np.array([1.4, 1.2], np.float32)
        G._ink_poly(art, np.vstack([p_echo, p_echo[:1]]), 1.2, 145, closed=True)
        if rx * ry > 3000:
            for _ in range(3):
                hx = cx + rng.uniform(-0.45, 0.45) * rx
                hy = cy + rng.uniform(-0.45, 0.45) * ry
                s_ = 9 + 5 * rng.random()
                G._ink_poly(art, [(hx - s_, hy + s_ * 0.5), (hx, hy - s_ * 0.5), (hx + s_, hy + s_ * 0.5)],
                            1.9, 165)

    # Compass rose, lower-left margin.
    G._draw_compass_rose(art, c1x, c1y, R1, labels=True, tick_count=64)

    # Labels, soundings, reef crosses.
    _text(art, "N 31° 14′", 108, 96, 26, 228, tracking=1.5, anchor="lm")
    _text(art, "W 07° 42′", W - 128, 96, 26, 228, tracking=1.5, anchor="rm")
    _text(art, "GALE REACH", 258, 184, 27, 226, tracking=4.6, rot=-3.0)
    _text(art, "SABLE SHOAL", 196, 806, 24, 208, tracking=3.8, rot=-4.0)
    _text(art, "THE LANTERN KEYS", 1752, 364, 24, 226, tracking=3.4, rot=2.5)
    _text(art, "MOURNING DEEP", 1848, 966, 23, 208, tracking=3.8, rot=-2.5)
    _text(art, "WRECKER'S PASSAGE", 1024, 1212, 22, 200, tracking=5.4)
    _text(art, "SHEET IV", 108, 1190, 19, 190, tracking=3.6, anchor="lm")
    for (sx, sy, txt) in [(272, 610, "12"), (250, 748, "7"), (282, 886, "9"), (1804, 630, "24"),
                          (1838, 1010, "31"), (1820, 1130, "18"), (1742, 226, "6"), (864, 1216, "14"),
                          (1566, 1152, "8")]:
        _text(art, txt, sx, sy, 19, 150, weight="Medium", tracking=0.5, rot=rng.uniform(-4, 4))
    for (rx_, ry_) in [(368, 1042), (1482, 1158), (1790, 700), (660, 1150)]:
        G._ink_poly(art, [(rx_ - 6, ry_ - 6), (rx_ + 6, ry_ + 6)], 2.0, 185)
        G._ink_poly(art, [(rx_ - 6, ry_ + 6), (rx_ + 6, ry_ - 6)], 2.0, 185)
        G._ink_circle(art, rx_ + 12, ry_, 1.6, val=165)
        G._ink_circle(art, rx_ - 11, ry_ + 3, 1.4, val=150)

    # Scale bar, bottom-right.
    sbx, sby = 1540.0, 1170.0
    G._ink_poly(art, [(sbx, sby), (sbx + 200, sby)], 2.2, 205)
    for i in range(5):
        tx = sbx + 50 * i
        G._ink_poly(art, [(tx, sby - 7), (tx, sby + 7)], 2.0, 205)
    G._ink_fill_poly(art, [(sbx, sby - 4), (sbx + 50, sby - 4), (sbx + 50, sby + 4), (sbx, sby + 4)], val=175)
    G._ink_fill_poly(art, [(sbx + 100, sby - 4), (sbx + 150, sby - 4), (sbx + 150, sby + 4), (sbx + 100, sby + 4)], val=175)
    _text(art, "0", sbx - 3, sby + 21, 16, 190, weight="Medium")
    _text(art, "10", sbx + 100, sby + 21, 16, 190, weight="Medium")
    _text(art, "20", sbx + 200, sby + 21, 16, 190, weight="Medium")
    _text(art, "LEAGUES", sbx + 240, sby + 19, 15, 175, weight="Medium", tracking=3.0, anchor="lm")

    # Dashed route along the bottom margin + ship.
    route_ctrl = [(560, 1108), (696, 1128), (840, 1118), (982, 1128), (1126, 1116),
                  (1270, 1126), (1410, 1112), (1530, 1106)]
    rpts = G._wobble(route_ctrl, amp=3.0, seed=77, n_per=34)
    G._dash_curve(route, rpts, dash=32.0, gap=18.0, width=4.2, val=255)
    G._ink_circle(route, 560, 1108, 10, val=255, width=3.0)
    G._ink_circle(route, 560, 1108, 3.6, val=255)
    G._ink_circle(route, 1530, 1106, 14, val=255, width=3.0)
    G._ink_circle(route, 1530, 1106, 8.0, val=235, width=2.0)
    G._ink_circle(route, 1530, 1106, 3.0, val=255)
    for wx, wy in [(982, 1128), (1270, 1126)]:
        G._ink_circle(route, wx, wy, 7.6, val=235, width=2.4)
        G._ink_circle(route, wx, wy, 2.3, val=255)
    G._draw_ship(ship, 806, 1122, scale=0.86, angle=-7.0, val=250)

    # Alpha assembly with a strongly protected central/lower reading zone.
    yy, xx = np.mgrid[0:H, 0:W].astype(np.float32)
    xn, yn = xx / (W - 1), yy / (H - 1)
    tcenter = np.sqrt(((xn - 0.5) / 0.42) ** 2 + ((yn - 0.50) / 0.30) ** 2)
    protect = 1.0 - 0.82 * G.smoothstep(0.92, 0.36, tcenter)
    fade = 0.80 + 0.34 * G.fbm(W, H, 9101, base=(30, 22), octaves=4)
    fine = 0.88 + 0.16 * G.fbm(W, H, 9102, base=(130, 98), octaves=2)

    main_a = (art.astype(np.float32) / 255.0) * 0.455 * fade * fine * (0.70 + 0.30 * protect)
    rhumb_a = (rhumb.astype(np.float32) / 255.0) * 0.150 * fade * protect
    route_fade = 0.86 + 0.22 * G.fbm(W, H, 9103, base=(36, 26), octaves=3)
    route_a = (route.astype(np.float32) / 255.0) * 0.64 * route_fade * (0.55 + 0.45 * protect)
    ship_a = (ship.astype(np.float32) / 255.0) * 0.76 * (0.88 + 0.16 * fade)

    ink_col = G.mix(G.P("muted_ink"), G.P("main_ink"), 0.14)
    route_col = G.mix(G.P("aged_gold"), G.P("muted_ink"), 0.42)
    ship_col = G.mix(G.P("muted_ink"), G.P("main_ink"), 0.28)

    premul = np.zeros((H, W, 3), np.float32)
    alpha = np.zeros((H, W), np.float32)
    premul, alpha = G.over(premul, alpha, ink_col, rhumb_a)
    premul, alpha = G.over(premul, alpha, ink_col, main_a)
    premul, alpha = G.over(premul, alpha, route_col, route_a)
    premul, alpha = G.over(premul, alpha, ship_col, ship_a)

    img = G.premul_to_image(premul, alpha)
    path = G.save_png(img, "frame_cartography_wide.png")
    print(f"[frame_cartography_wide] {path.name} {img.size} {path.stat().st_size / 1e6:.2f} MB "
          f"({time.time() - t0:.1f}s)")
    return img


# ============================================================================
# Reference mockup: opening + frame border + logo/emblem + UI safe zone
# ============================================================================
def make_mockup() -> Image.Image:
    CW, CH = 1553, 957  # 15.526 x 9.567 studs at 100 px/stud
    parch = Image.open(OUT / "frame_parchment_wide.png").convert("RGB").resize((CW, CH), Image.Resampling.LANCZOS)
    carto = Image.open(OUT / "frame_cartography_wide.png").convert("RGBA").resize((CW, CH), Image.Resampling.LANCZOS)

    canvas = np.asarray(parch, np.float32) / 255.0
    c_arr = np.asarray(carto, np.float32) / 255.0
    a = c_arr[..., 3:4] * (1.0 - 0.12)
    canvas = canvas * (1.0 - a) + c_arr[..., :3] * a

    # Dark ornate frame band around the opening (approximate border fractions).
    border_frac_x = 1.83 / 19.186
    border_frac_top = 2.538 / 14.0
    border_frac_bot = 1.895 / 14.0
    art_w_frac = 1.0 - border_frac_x * 2
    art_h_frac = 1.0 - border_frac_top - border_frac_bot
    pad_x = int(round(art_w_frac * CW))
    pad_top = int(round(art_h_frac * CH))  # not used directly; frame band rendered as border
    full_w = int(round(CW / art_w_frac))
    full_h = int(round(CH / art_h_frac))
    frame = np.zeros((full_h, full_w, 3), np.float32)
    frame[:] = G.P("secondary_wood")
    # subtle carved-light gradient
    yy = np.linspace(0, 1, full_h, dtype=np.float32)[:, None, None]
    frame = frame * (0.88 + 0.20 * (1.0 - yy))
    ox = int(round(CW * border_frac_x / art_w_frac * 1.0))
    oy_top = int(round(CH * border_frac_top / art_h_frac))
    frame[oy_top:oy_top + CH, ox:ox + CW] = canvas
    # gold inner lip
    lip = 8
    g = G.P("aged_gold")
    frame[oy_top - lip:oy_top, ox:ox + CW] = g
    frame[oy_top + CH:oy_top + CH + lip, ox:ox + CW] = g
    frame[oy_top:oy_top + CH, ox - lip:ox] = g
    frame[oy_top:oy_top + CH, ox + CW:ox + CW + lip] = g

    img = Image.fromarray((G.clip01(frame) * 255.0 + 0.5).astype(np.uint8), "RGB")
    from PIL import ImageDraw
    draw = ImageDraw.Draw(img, "RGBA")

    # Wordmark + emblem at their real placement fractions (art rect origin = ox, oy_top)
    def P_art(fx, fy):
        return (ox + fx * CW, oy_top + fy * CH)

    logo_w = LOGO_WIDTH_FRAC * CW
    logo_h = LOGO_HEIGHT_FRAC * CH
    lx, ly = P_art(*LOGO_CENTER)
    try:
        logo = Image.open(OUT / "TEMPEST_TIDE_Logo.png").convert("RGBA")
        logo = logo.resize((int(round(logo_w)), int(round(logo_h))), Image.Resampling.LANCZOS)
        img.paste(logo, (int(round(lx - logo_w / 2)), int(round(ly - logo_h / 2))), logo)
    except Exception as exc:  # logo missing -> outline placeholder
        print(f"[mockup] logo placeholder ({exc})")
        draw.rectangle([lx - logo_w / 2, ly - logo_h / 2, lx + logo_w / 2, ly + logo_h / 2],
                       outline=(41, 34, 27, 200), width=3)
    try:
        emb = Image.open(OUT / "Emblem.png").convert("RGBA").resize((EMBLEM_PX, EMBLEM_PX), Image.Resampling.LANCZOS)
        ex, ey = P_art(*EMBLEM_CENTER)
        img.paste(emb, (int(round(ex - EMBLEM_PX / 2)), int(round(ey - EMBLEM_PX / 2))), emb)
    except Exception as exc:
        print(f"[mockup] emblem placeholder ({exc})")
        ex, ey = P_art(*EMBLEM_CENTER)
        draw.ellipse([ex - EMBLEM_PX / 2, ey - EMBLEM_PX / 2, ex + EMBLEM_PX / 2, ey + EMBLEM_PX / 2],
                     outline=(41, 34, 27, 200), width=3)

    # UI safe zone: board-fraction 0.40..0.64 maps into art fractions (see config).
    art_top_board_frac = 0.181293
    art_h_board_frac = 0.683385
    def board_to_art_y(b):
        return (b - art_top_board_frac) / art_h_board_frac

    # options stack (top 0.40 board, 3 rows of 52px + 10 gaps on a ~790px canvas)
    y_stack_top = board_to_art_y(0.40)
    y_stack_bot = board_to_art_y(0.40 + 176 / 790)
    x0 = P_art(0.24, 0)[0]
    x1 = P_art(0.76, 0)[0]
    draw.rectangle([x0, P_art(0, y_stack_top)[1], x1, P_art(0, y_stack_bot)[1]],
                   outline=(154, 112, 47, 170), width=2)
    draw.line([P_art(0.2, board_to_art_y(0.383))[0], P_art(0, board_to_art_y(0.383))[1],
               P_art(0.8, board_to_art_y(0.383))[0], P_art(0, board_to_art_y(0.383))[1]],
              fill=(91, 76, 56, 120), width=2)

    img = img.resize((full_w, full_h), Image.Resampling.LANCZOS)
    path = G.save_png(img, "frame_mockup.png")
    print(f"[frame_mockup] {path.name} {img.size} {path.stat().st_size / 1e6:.2f} MB")
    return img


GENERATORS = {
    "parchment": make_parchment_wide,
    "cartography": make_cartography_wide,
    "mockup": make_mockup,
}


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--only", default="", help="comma separated keys: parchment,cartography,mockup")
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
