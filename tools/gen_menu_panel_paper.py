#!/usr/bin/env python3
"""Generate assets/menu/PanelPaper_Coffee.png - TEMPEST TIDE Settings/Credits backdrop.

Opaque RGB 1536x1152 (4:3) aged parchment sheet marked up like a well-used chart
table after a long night of coffee:
  * organic coffee splashes: lobed, elongated spills with thin splatter fingers,
    satellite droplets and dried tide-line rims (NOT simple circles),
  * gravity drips running down from spills and spilling over the curled top edge,
  * warped translucent coffee wash blotches plus two broken cup rings,
  * uneven deckled / curling sheet edges with embossed highlights,
  * fold creases, fine wrinkle web and fibrous paper grain.

Layout-safe: the central text zone stays light enough that MainInk (#29221B)
keeps high contrast (>= 7:1 mean, >= 4.5:1 worst case); the coffee strengthens
toward the corners and edges where no labels sit.

Usage: python tools/gen_menu_panel_paper.py [--seed N] [--out PATH]
"""
from __future__ import annotations

import argparse
import math
from pathlib import Path

import numpy as np
from PIL import Image

ROOT = Path(__file__).resolve().parent.parent
DEFAULT_OUT = ROOT / "assets" / "menu" / "PanelPaper_Coffee.png"

WIDTH = 1536
HEIGHT = 1152

# Palette tokens (MenuTheme.Hex)
PARCHMENT_HIGHLIGHT = np.array([233, 219, 188], dtype=np.float32)
PARCHMENT_BASE = np.array([217, 201, 165], dtype=np.float32)
PARCHMENT_DEEP = np.array([203, 183, 143], dtype=np.float32)
PARCHMENT_SHADOW = np.array([143, 124, 91], dtype=np.float32)
COFFEE_LIGHT = np.array([158, 114, 66], dtype=np.float32)
COFFEE_MID = np.array([120, 80, 40], dtype=np.float32)
COFFEE_DARK = np.array([76, 46, 22], dtype=np.float32)
COFFEE_RIM = np.array([64, 38, 18], dtype=np.float32)
EDGE_BROWN = np.array([84, 60, 36], dtype=np.float32)
MAIN_INK = (41, 34, 27)


def smoothstep(edge0: float, edge1: float, x):
    t = np.clip((x - edge0) / (edge1 - edge0), 0.0, 1.0)
    return t * t * (3.0 - 2.0 * t)


def gauss_blur(a: np.ndarray, sigma_x: float, sigma_y: float | None = None) -> np.ndarray:
    """FFT gaussian blur (pixel sigmas). Periodic wrap; fine for noise fields."""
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


def lerp_color(img: np.ndarray, color: np.ndarray, alpha: np.ndarray) -> np.ndarray:
    a = alpha[..., None]
    return img * (1.0 - a) + color[None, None, :] * a


def _slice(px_grid, py_grid, x0: int, y0: int, x1: int, y1: int):
    return px_grid[y0:y1, x0:x1], py_grid[y0:y1, x0:x1], (slice(y0, y1), slice(x0, x1))


def add_splash(body, rim, pool, px, py, aspect, rng, u, v, radius, stretch, angle_deg, strength, fingers):
    """Irregular coffee spill: lobed outline + splatter fingers + dried rim."""
    cx, cy = u * aspect, v
    sx, sy = stretch
    band = radius * max(sx, sy) * 2.15
    x0 = max(int((cx - band) * HEIGHT), 0)
    x1 = min(int((cx + band) * HEIGHT) + 1, WIDTH)
    y0 = max(int((cy - band) * HEIGHT), 0)
    y1 = min(int((cy + band) * HEIGHT) + 1, HEIGHT)
    if x1 <= x0 or y1 <= y0:
        return
    lpx, lpy, sl = _slice(px, py, x0, y0, x1, y1)
    dx = lpx - cx
    dy = lpy - cy
    a = math.radians(angle_deg)
    ca, sa = math.cos(a), math.sin(a)
    rx = dx * ca + dy * sa
    ry = -dx * sa + dy * ca
    ux = rx / max(sx, 0.05)
    uy = ry / max(sy, 0.05)
    r = np.sqrt(ux * ux + uy * uy) + 1e-6
    theta = np.arctan2(uy, ux)

    # Lobed, asymmetric boundary (harmonic lobes, never a perfect circle).
    b = np.ones_like(r)
    for k, amp in ((2, 0.13), (3, 0.15), (4, 0.07), (5, 0.10), (7, 0.06), (10, 0.035)):
        b = b + amp * float(rng.uniform(0.55, 1.25)) * np.sin(k * theta + float(rng.uniform(0, 6.283)))
    # Splatter fingers: narrow pointed tongues shooting outward.
    for _ in range(fingers):
        fang = float(rng.uniform(0, 6.283))
        fw = float(rng.uniform(0.12, 0.34))
        fl = float(rng.uniform(0.35, 1.05))
        dth = np.abs(np.arctan2(np.sin(theta - fang), np.cos(theta - fang)))
        spike = np.clip(1.0 - dth / fw, 0.0, 1.0) ** 2.6
        b = b + fl * spike
    b = np.maximum(b, 0.35) * radius

    inside = 1.0 - smoothstep(b * 0.90, b * 1.015, r)
    rim_outer = np.exp(-(((r - b * 0.975) / (radius * 0.052)) ** 2))
    rim_inner = np.exp(-(((r - b * 0.74) / (radius * 0.045)) ** 2)) * 0.40
    pooled = np.exp(-((r / (radius * 1.5)) ** 2)) * inside
    # Mottled deposits toward the rim (coffee grounds settle).
    settle = inside * np.clip(0.35 + 0.65 * (r / np.maximum(b, 1e-3)) ** 2.0, 0.0, 1.0)
    body[sl] += (inside * 0.70 + pooled * 0.55 + settle * 0.22) * strength
    rim[sl] += (rim_outer + rim_inner) * strength
    pool[sl] += (pooled * 0.75 + settle * 0.5) * strength


def add_drip(body, rim, px, py, aspect, rng, u, v0, length, width, strength, wobble_amp=0.008):
    """Gravity drip: wavy tapered streak ending in a rounded bead, dried rim."""
    cx = u * aspect
    xpad = wobble_amp + width * 3.2
    x0 = max(int((cx - xpad) * HEIGHT), 0)
    x1 = min(int((cx + xpad) * HEIGHT) + 1, WIDTH)
    y0 = max(int((v0 - width * 2.5) * HEIGHT), 0)
    y1 = min(int((v0 + length + width * 5.0) * HEIGHT) + 1, HEIGHT)
    if x1 <= x0 or y1 <= y0:
        return
    lpx, lpy, sl = _slice(px, py, x0, y0, x1, y1)
    t = (lpy - v0) / max(length, 1e-4)
    tc = np.clip(t, 0.0, 1.0)
    ph = float(rng.uniform(0, 6.283))
    center = cx + wobble_amp * np.sin(tc * float(rng.uniform(3.0, 5.5)) + ph) * tc
    w = width * (1.0 - 0.55 * tc) * (1.0 + 0.16 * np.sin(tc * 8.0 + ph))
    w = np.maximum(w, width * 0.22)
    dx = lpx - center
    along = (t >= -0.05) & (t <= 1.0)
    streak = np.where(along, 1.0 - smoothstep(w * 0.55, w * 1.05, np.abs(dx)), 0.0)
    # Rounded bead where the drip stops.
    end_y = v0 + length - width * 0.6
    bead_r = width * 0.95
    bead_d = np.sqrt(dx * dx + (lpy - end_y) ** 2)
    bead = 1.0 - smoothstep(bead_r * 0.72, bead_r * 1.03, bead_d)
    shape = np.maximum(streak, bead)
    edge = np.where(along, np.exp(-(((np.abs(dx) - w) / (width * 0.30)) ** 2)), 0.0)
    edge = np.maximum(edge, np.exp(-(((bead_d - bead_r) / (width * 0.28)) ** 2)) * 0.75)
    body[sl] += shape * strength * 0.88
    rim[sl] += edge * strength


def add_droplet(body, rim, px, py, aspect, rng, u, v, radius, strength, stretch=1.0, angle_deg=0.0):
    """Small spatter droplet (slightly elliptical, with a darker rim)."""
    cx, cy = u * aspect, v
    band = radius * 3.2
    x0 = max(int((cx - band) * HEIGHT), 0)
    x1 = min(int((cx + band) * HEIGHT) + 1, WIDTH)
    y0 = max(int((cy - band) * HEIGHT), 0)
    y1 = min(int((cy + band) * HEIGHT) + 1, HEIGHT)
    if x1 <= x0 or y1 <= y0:
        return
    lpx, lpy, sl = _slice(px, py, x0, y0, x1, y1)
    a = math.radians(angle_deg)
    ca, sa = math.cos(a), math.sin(a)
    dx = lpx - cx
    dy = lpy - cy
    rx = (dx * ca + dy * sa) / max(stretch, 0.2)
    ry = -dx * sa + dy * ca
    d = np.sqrt(rx * rx + ry * ry)
    shape = 1.0 - smoothstep(radius * 0.72, radius * 1.04, d)
    edge = np.exp(-(((d - radius * 0.94) / (radius * 0.28)) ** 2))
    body[sl] += shape * strength * 0.85
    rim[sl] += edge * strength * 0.9


def generate(seed: int) -> Image.Image:
    rng = np.random.default_rng(seed)
    aspect = WIDTH / HEIGHT  # x spans 0..aspect, y spans 0..1 (1 unit = HEIGHT px)

    yy, xx = np.mgrid[0:HEIGHT, 0:WIDTH].astype(np.float32)
    u = (xx + 0.5) / WIDTH
    v = (yy + 0.5) / HEIGHT
    px = u * aspect
    py = v

    # Text-safe centre zone (labels live in x 0.08..0.90, y 0.18..0.93 of the panel).
    centre_x = 1.0 - smoothstep(0.37, 0.48, np.abs(u - 0.5))
    centre_y = 1.0 - smoothstep(0.40, 0.485, np.abs(v - 0.5))
    centre = centre_x * centre_y
    protect_body = 1.0 - 0.80 * centre
    protect_rim = 1.0 - 0.86 * centre

    # ------------------------------------------------------------------ height
    # 1. Paper cockle / gentle undulation.
    n_big = rng.standard_normal((HEIGHT, WIDTH)).astype(np.float32)
    macro = norm(gauss_blur(n_big, 150.0)) * 0.7 + norm(gauss_blur(n_big, 64.0)) * 0.3
    macro = norm(macro)

    # 2. Fold / crease lines handled by hand.
    folds = np.zeros((HEIGHT, WIDTH), dtype=np.float32)
    fold_specs = [
        (6.0, 3.6, 1.00, 0.035),
        (-11.0, 3.0, -0.85, -0.045),
        (92.0, 3.8, 0.95, 0.030),
        (84.0, 3.2, -0.80, -0.036),
        (24.0, 4.4, 0.80, 0.020),
        (-66.0, 3.4, -0.75, 0.028),
        (172.0, 4.0, 0.70, 0.022),
    ]
    for ang_deg, width, amp, bend in fold_specs:
        ang = math.radians(ang_deg + float(rng.uniform(-3.0, 3.0)))
        cxf = float(rng.uniform(0.30, 0.70)) * aspect
        cyf = float(rng.uniform(0.30, 0.70))
        cos_a, sin_a = math.cos(ang), math.sin(ang)
        relx = px - cxf
        rely = py - cyf
        along = relx * cos_a + rely * sin_a
        perp = -relx * sin_a + rely * cos_a
        d = perp + bend * along * along + 0.012 * np.sin(along * float(rng.uniform(2.2, 4.0)) + float(rng.uniform(0, 6.28)))
        w = width / HEIGHT
        ridge = np.exp(-((d / w) ** 2))
        shoulder = np.exp(-(((d - w * 1.6) / (w * 1.8)) ** 2))
        along_mod = 0.55 + 0.45 * (0.5 + 0.5 * np.sin(along * float(rng.uniform(1.2, 2.6)) + float(rng.uniform(0, 6.28))))
        folds += amp * 0.52 * (ridge - 0.35 * shoulder) * along_mod
    folds = norm(folds)

    # 3. Delicate hairline wrinkle network.
    n_web = rng.standard_normal((HEIGHT, WIDTH)).astype(np.float32)
    web_src = norm(gauss_blur(n_web, 26.0, 14.0))
    ridges = norm(np.exp(-((np.abs(web_src) / 0.30) ** 2)))

    # 4. Short buckled wrinkles along the sheet edges.
    edge_local = np.zeros((HEIGHT, WIDTH), dtype=np.float32)
    for _ in range(14):
        side = int(rng.integers(0, 4))
        if side == 0:
            cxw, cyw = float(rng.uniform(0, aspect)), float(rng.uniform(0.0, 0.10))
        elif side == 1:
            cxw, cyw = float(rng.uniform(0, aspect)), float(rng.uniform(0.90, 1.0))
        elif side == 2:
            cxw, cyw = float(rng.uniform(0.0, 0.08)) * aspect, float(rng.uniform(0, 1))
        else:
            cxw, cyw = float(rng.uniform(0.92, 1.0)) * aspect, float(rng.uniform(0, 1))
        ang = float(rng.uniform(0, math.pi))
        length = float(rng.uniform(0.08, 0.20))
        width = float(rng.uniform(0.004, 0.009))
        amp = float(rng.choice([-1.0, 1.0])) * float(rng.uniform(0.6, 1.0))
        relx = px - cxw
        rely = py - cyw
        along = relx * math.cos(ang) + rely * math.sin(ang)
        perp = -relx * math.sin(ang) + rely * math.cos(ang)
        along_window = np.exp(-((along / (length * 0.5)) ** 2))
        d = perp + 0.10 * along * along
        edge_local += amp * np.exp(-((d / width) ** 2)) * along_window
    edge_local = norm(edge_local) if edge_local.std() > 1e-5 else edge_local

    # 5. Fibrous paper grain: thread noise + fine tooth.
    fiber_h = norm(gauss_blur(rng.standard_normal((HEIGHT, WIDTH)).astype(np.float32), 9.0, 0.7))
    fiber_v = norm(gauss_blur(rng.standard_normal((HEIGHT, WIDTH)).astype(np.float32), 0.7, 9.0))
    fibers = (fiber_h + fiber_v) * 0.5
    grain = rng.standard_normal((HEIGHT, WIDTH)).astype(np.float32)
    mottle = norm(gauss_blur(rng.standard_normal((HEIGHT, WIDTH)).astype(np.float32), 14.0)) * 0.6 + norm(
        gauss_blur(rng.standard_normal((HEIGHT, WIDTH)).astype(np.float32), 4.0)
    ) * 0.4

    relief = macro * 0.55 + folds * 0.90 + ridges * 0.16 + edge_local * 0.34 + fibers * 0.10
    gy, gx = np.gradient(relief)
    shade = gx * (-0.62) + gy * (-0.78)
    relief_s = gauss_blur(relief, 3.5)
    gy2, gx2 = np.gradient(relief_s)
    shade = (shade * 0.35 + (gx2 * (-0.62) + gy2 * (-0.78)) * 0.65) * 0.42
    shade = np.clip(shade, -0.075, 0.06)
    shade += grain * 0.006 + fibers * 0.004

    # ------------------------------------------------------------- base colour
    n_col = norm(gauss_blur(rng.standard_normal((HEIGHT, WIDTH)).astype(np.float32), 140.0))
    n_col2 = norm(gauss_blur(rng.standard_normal((HEIGHT, WIDTH)).astype(np.float32), 48.0))
    t = np.clip(0.5 + 0.24 * n_col + 0.14 * n_col2, 0.0, 1.0)
    img = PARCHMENT_HIGHLIGHT[None, None, :] * (1.0 - t[..., None]) + PARCHMENT_BASE[None, None, :] * t[..., None]
    pocket = smoothstep(
        0.58,
        0.92,
        np.clip(0.5 + 0.30 * norm(gauss_blur(rng.standard_normal((HEIGHT, WIDTH)).astype(np.float32), 85.0)), 0, 1),
    )
    img = lerp_color(img, PARCHMENT_DEEP, pocket * 0.50)

    # --------------------------------------------------- coffee: warped washes
    n_wash1 = rng.standard_normal((HEIGHT, WIDTH)).astype(np.float32)
    n_wash2 = rng.standard_normal((HEIGHT, WIDTH)).astype(np.float32)
    wash_field = norm(gauss_blur(n_wash1, 95.0)) * 0.72 + norm(gauss_blur(n_wash2, 34.0)) * 0.28
    wash_field = norm(wash_field)
    wash_mask = smoothstep(0.10, 1.35, wash_field)
    edge_bias = 0.24 + 0.76 * (1.0 - centre)
    wash_alpha = np.clip(wash_mask * edge_bias * 0.49, 0.0, 0.52)
    img = lerp_color(img, COFFEE_LIGHT, wash_alpha)

    # ---------------------------------------- coffee: splashes / drips / spatter
    body = np.zeros((HEIGHT, WIDTH), dtype=np.float32)
    rim = np.zeros((HEIGHT, WIDTH), dtype=np.float32)
    pool = np.zeros((HEIGHT, WIDTH), dtype=np.float32)

    # (u, v, radius, (stretch x, y), angle deg, strength, splatter fingers)
    splashes = [
        (0.020, 0.070, 0.235, (1.25, 0.85), 24.0, 1.00, 5),
        (0.985, 0.095, 0.200, (0.95, 1.15), -32.0, 0.95, 4),
        (0.030, 0.945, 0.215, (1.15, 0.90), -18.0, 0.98, 5),
        (0.975, 0.930, 0.230, (1.10, 0.95), 38.0, 1.00, 5),
        (0.520, 0.990, 0.150, (1.55, 0.78), 6.0, 0.90, 4),
        (0.585, 0.012, 0.140, (1.50, 0.80), -8.0, 0.88, 4),
        (0.945, 0.520, 0.135, (0.82, 1.35), 12.0, 0.92, 4),
        (0.060, 0.500, 0.130, (0.85, 1.30), -14.0, 0.90, 4),
        (0.210, 0.780, 0.150, (1.35, 0.82), -36.0, 0.86, 5),
        (0.790, 0.215, 0.145, (1.30, 0.80), 28.0, 0.84, 5),
        (0.125, 0.260, 0.105, (1.10, 0.90), 52.0, 0.62, 3),
        (0.880, 0.740, 0.115, (1.05, 0.95), -48.0, 0.62, 3),
    ]
    for su, sv, radius, stretch, ang, strength, fingers in splashes:
        add_splash(body, rim, pool, px, py, aspect, rng, su, sv, radius, stretch, ang, strength, fingers)

    # Drips: (u, v0, length, width, strength) - coffee running down from spills
    drips = [
        (0.075, 0.205, 0.200, 0.0125, 0.90),
        (0.145, 0.150, 0.110, 0.0085, 0.72),
        (0.930, 0.205, 0.185, 0.0110, 0.85),
        (0.968, 0.280, 0.095, 0.0080, 0.66),
        (0.095, 0.995, -0.150, 0.0115, 0.84),
        (0.245, 0.855, 0.165, 0.0120, 0.82),
        (0.295, 0.830, 0.095, 0.0075, 0.64),
        (0.885, 0.950, -0.140, 0.0110, 0.82),
        (0.820, 0.265, 0.120, 0.0095, 0.70),
        (0.955, 0.560, 0.150, 0.0105, 0.80),
        (0.045, 0.560, 0.120, 0.0090, 0.72),
        # spills running in from the curled top edge
        (0.180, 0.004, 0.185, 0.0120, 0.88),
        (0.355, 0.004, 0.110, 0.0085, 0.74),
        (0.665, 0.004, 0.150, 0.0105, 0.82),
        (0.855, 0.004, 0.205, 0.0115, 0.86),
        (0.455, 0.998, -0.095, 0.0085, 0.70),
        (0.720, 0.998, -0.125, 0.0095, 0.74),
    ]
    for du, dv0, dlen, dwidth, dstrength in drips:
        add_drip(body, rim, px, py, aspect, rng, du, dv0, dlen, dwidth, dstrength)

    # Spatter droplets clustered around the spills; keep the text centre clear.
    for _ in range(170):
        if rng.random() < 0.86:
            side = int(rng.integers(0, 4))
            if side == 0:
                du, dv = float(rng.uniform(0.01, 0.99)), float(rng.uniform(0.01, 0.22))
            elif side == 1:
                du, dv = float(rng.uniform(0.01, 0.99)), float(rng.uniform(0.78, 0.99))
            elif side == 2:
                du, dv = float(rng.uniform(0.01, 0.15)), float(rng.uniform(0.01, 0.99))
            else:
                du, dv = float(rng.uniform(0.85, 0.99)), float(rng.uniform(0.01, 0.99))
        else:
            du, dv = float(rng.uniform(0.04, 0.96)), float(rng.uniform(0.06, 0.94))
        dr = float(rng.uniform(0.0016, 0.0056))
        add_droplet(
            body,
            rim,
            px,
            py,
            aspect,
            rng,
            du,
            dv,
            dr,
            float(rng.uniform(0.45, 1.0)),
            stretch=float(rng.uniform(1.0, 1.9)),
            angle_deg=float(rng.uniform(0, 180)),
        )

    # -------------------------------------------------- broken cup ring stains
    ring_color = np.zeros((HEIGHT, WIDTH), dtype=np.float32)
    rings = [
        # (centre u, centre v, radius, thickness, strength, gap-angle)
        (0.835, 0.170, 0.135, 0.0098, 1.00, 0.8),
        (0.150, 0.845, 0.120, 0.0092, 0.95, 2.1),
        (0.905, 0.640, 0.095, 0.0080, 0.72, 4.0),
    ]
    for ru, rv, radius, thick, strength, gap_ang in rings:
        cxr, cyr = ru * aspect, rv
        relx = px - cxr
        rely = py - cyr
        r = np.sqrt(relx * relx + rely * rely) + 1e-6
        theta = np.arctan2(rely, relx)
        p1, p2, p3, p4 = rng.uniform(0, 6.28, size=4)
        r_eff = radius * (1.0 + 0.035 * np.sin(3.0 * theta + p1) + 0.018 * np.sin(5.0 * theta + p2))
        # Cup rims dry in broken arcs, not a closed circle.
        arc = 0.30 + 0.70 * np.clip(
            0.55 + 0.34 * np.sin(2.0 * theta + p3) + 0.22 * np.sin(5.0 * theta + p4), 0.0, 1.0
        )
        gap_dist = np.abs(np.arctan2(np.sin(theta - gap_ang), np.cos(theta - gap_ang)))
        arc = arc * smoothstep(0.10, 0.55, gap_dist)
        outer = np.exp(-(((r - r_eff) / thick) ** 2))
        inner_ring = np.exp(-(((r - r_eff * 0.93) / (thick * 0.7)) ** 2)) * 0.36
        rim_prox = np.where(r < r_eff, np.exp(-((r_eff - r) / (radius * 0.22))), 0.0)
        inner_fill = np.where(r < r_eff, 0.06 + 0.16 * rim_prox, 0.0) * (1.0 - smoothstep(r_eff * 0.985, r_eff * 1.005, r))
        ring_color += ((outer + inner_ring) * arc * strength + inner_fill * strength).astype(np.float32)
    ring_color = np.clip(ring_color, 0.0, 1.35)

    # ------------------------------------------------------- coffee compositing
    body_c = np.clip(body, 0.0, 1.5)
    rim_c = np.clip(rim, 0.0, 1.6)
    pool_c = np.clip(pool, 0.0, 1.4)
    stain_noise = np.clip(0.88 + 0.16 * mottle, 0.62, 1.18)
    img = lerp_color(img, COFFEE_LIGHT, np.clip(body_c * 0.44 * stain_noise * protect_body, 0.0, 0.56))
    img = lerp_color(img, COFFEE_MID, np.clip(pool_c * 0.46 * stain_noise * protect_body, 0.0, 0.60))
    img = lerp_color(img, COFFEE_DARK, np.clip((body_c - 0.70) * 0.50 * protect_body, 0.0, 0.44))
    img = lerp_color(img, COFFEE_RIM, np.clip(rim_c * 0.70 * protect_rim, 0.0, 0.88))
    img = lerp_color(img, COFFEE_DARK, np.clip(ring_color * 0.42 * (1.0 - 0.74 * centre), 0.0, 0.60))

    # ---------------------------------------- uneven curled / deckled sheet edge
    edge_noise = norm(gauss_blur(rng.standard_normal((HEIGHT, WIDTH)).astype(np.float32), 16.0))
    d_edge = np.minimum(np.minimum(px, aspect - px), np.minimum(py, 1.0 - py))
    d_edge_w = d_edge + edge_noise * 0.022
    band = 0.105 * (0.88 + 0.12 * np.clip(edge_noise * 0.5 + 0.5, 0.0, 1.0))
    vig = (1.0 - smoothstep(0.0, 1.0, d_edge_w / band)) ** 1.45
    vig += (1.0 - smoothstep(0.0, 0.05, np.minimum(py, 1.0 - py) + edge_noise * 0.015)) * 0.14
    dxe = np.minimum(px, aspect - px)
    dye = np.minimum(py, 1.0 - py)
    corner = np.sqrt(dxe * dxe + dye * dye)
    vig += (1.0 - smoothstep(0.0, 0.32, corner + edge_noise * 0.02)) * 0.22
    vig = np.clip(vig, 0.0, 1.0) * 0.46
    img = lerp_color(img, EDGE_BROWN, vig)

    # Embossed curl highlight just inside the deckled edge (paper lifting off).
    curl = np.exp(-(((d_edge_w - 0.042) / 0.018) ** 2)) * (0.55 + 0.45 * np.clip(edge_noise * 0.5 + 0.5, 0.0, 1.0))
    img = lerp_color(img, PARCHMENT_HIGHLIGHT + 10.0, np.clip(curl * 0.32, 0.0, 0.36))

    # Warm inner shadow just inside the edge band.
    inner_band = np.exp(-(((d_edge_w - band * 1.05) / (band * 0.55)) ** 2)) * 0.10
    img = lerp_color(img, PARCHMENT_SHADOW, np.clip(inner_band, 0.0, 0.16))

    # -------------------------------------------------------------- relief pass
    img = img * (1.0 + shade[..., None])
    highlight = np.clip(shade, 0.0, 0.06) / 0.06
    img += (highlight * 3.5)[..., None] * np.array([1.0, 0.86, 0.62], dtype=np.float32)[None, None, :]
    crevice = np.clip(-shade, 0.0, 0.075) / 0.075
    img -= (crevice * 6.0)[..., None] * np.array([0.85, 0.95, 1.15], dtype=np.float32)[None, None, :]
    # coffee settles into creases slightly darker
    crease_darken = np.clip((folds < -0.4).astype(np.float32) * 0.0 + np.abs(crevice) * 1.0, 0.0, 1.0)
    img -= (crease_darken * 2.0)[..., None]
    img += grain[..., None] * 2.2

    img = np.clip(img, 0.0, 255.0).astype(np.uint8)
    return Image.fromarray(img, mode="RGB")


def luminance(rgb: np.ndarray) -> np.ndarray:
    c = rgb.astype(np.float64) / 255.0
    lin = np.where(c <= 0.03928, c / 12.92, ((c + 0.055) / 1.055) ** 2.4)
    return 0.2126 * lin[..., 0] + 0.7152 * lin[..., 1] + 0.0722 * lin[..., 2]


def against_ink(rgb: np.ndarray, ink=MAIN_INK) -> np.ndarray:
    la = luminance(rgb[None, None, :])[0, 0] if rgb.ndim == 1 else luminance(rgb)
    ink_rgb = np.array(ink, dtype=np.float64) / 255.0
    li = np.where(ink_rgb <= 0.03928, ink_rgb / 12.92, ((ink_rgb + 0.055) / 1.055) ** 2.4)
    lum_ink = 0.2126 * li[0] + 0.7152 * li[1] + 0.0722 * li[2]
    hi = np.maximum(la, lum_ink)
    lo = np.minimum(la, lum_ink)
    return (hi + 0.05) / (lo + 0.05)


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--seed", type=int, default=20261222)
    parser.add_argument("--out", type=Path, default=DEFAULT_OUT)
    args = parser.parse_args()

    image = generate(args.seed)
    assert image.mode == "RGB" and image.size == (WIDTH, HEIGHT)
    args.out.parent.mkdir(parents=True, exist_ok=True)
    image.save(args.out, format="PNG", optimize=True)

    arr = np.asarray(image, dtype=np.float32)
    # text-safe zone: settings/credits rows live roughly x 0.08..0.90, y 0.18..0.93
    region = arr[int(0.18 * HEIGHT):int(0.93 * HEIGHT), int(0.08 * WIDTH):int(0.90 * WIDTH)]
    ratios = against_ink(region)
    print(f"wrote {args.out} ({image.size[0]}x{image.size[1]} {image.mode}, {args.out.stat().st_size / 1024:.0f} KB)")
    print(f"text zone mean RGB: {region.reshape(-1, 3).mean(axis=0).round(1)}")
    print(f"text zone contrast vs MainInk: mean {ratios.mean():.2f}:1  p05 {np.percentile(ratios, 5):.2f}:1  min {ratios.min():.2f}:1")
    whole = against_ink(arr)
    print(f"whole image contrast vs MainInk: p05 {np.percentile(whole, 5):.2f}:1  min {whole.min():.2f}:1")


if __name__ == "__main__":
    main()
