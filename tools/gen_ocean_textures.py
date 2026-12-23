#!/usr/bin/env python3
"""Generate hand-painted anime-water textures for the Roblox ocean.

Outputs (assets/textures):
  ocean_anime_overlay.png  1024x1024 RGBA seamless overlay of sweeping cyan
                           washes, soft glow strokes and broken white/aqua
                           highlights (used as SurfaceAppearance ColorMap with
                           AlphaMode=Overlay on the ocean mesh).
  sparkle_star.png         128x128 RGBA 4-point star sparkle.
  droplet.png              64x64 RGBA two-tone anime water bead.
  preview_overlay.png      composite preview on the 4-band palette.

Everything is deterministic and drawn from clean Bezier strokes (no noise).
"""
from __future__ import annotations

import math
import random
from pathlib import Path

import numpy as np
from PIL import Image, ImageDraw, ImageFilter

OUT = Path("assets/textures")
OUT.mkdir(parents=True, exist_ok=True)

PALETTE = {
    "LightCyan": (143, 211, 255),
    "SkyCyan": (110, 208, 248),
    "MidBlue": (61, 139, 255),
    "DeepBlue": (31, 95, 208),
    "DeepNavy": (1, 40, 71),
    "AbyssNavy": (1, 35, 57),
    "Mint": (20, 230, 217),
    "MintHalo": (90, 242, 227),
    "MintPale": (154, 250, 241),
    "CausticWhite": (224, 250, 255),
    "FoamWhite": (242, 250, 251),
    "White": (255, 255, 255),
    "GlowCyan": (39, 178, 231),
    "Teal": (4, 163, 145),
    "TealLight": (44, 170, 150),
    "Royal": (31, 95, 208),
}


# ---------------------------------------------------------------------------
# Geometry helpers
# ---------------------------------------------------------------------------

def bezier(p0, p1, p2, p3, steps=80):
    pts = []
    for i in range(steps + 1):
        t = i / steps
        u = 1 - t
        x = u * u * u * p0[0] + 3 * u * u * t * p1[0] + 3 * u * t * t * p2[0] + t * t * t * p3[0]
        y = u * u * u * p0[1] + 3 * u * u * t * p1[1] + 3 * u * t * t * p2[1] + t * t * t * p3[1]
        pts.append((x, y))
    return pts


def make_arc(rng, size, length, base_angle, bend_range=0.55, curl=0.35):
    """Generate a graceful sweeping S/arc curve with control points."""
    x0 = rng.uniform(0, size)
    y0 = rng.uniform(0, size)
    ang = base_angle + rng.uniform(-0.75, 0.75)
    dx, dy = math.cos(ang), math.sin(ang)
    px, py = -dy, dx
    # gentle S curve / curl via two control offsets
    bend1 = rng.uniform(-bend_range, bend_range) * length
    bend2 = rng.uniform(-bend_range, bend_range) * length
    if rng.random() < curl:
        # stronger asymmetrical curl on one side
        bend1 *= rng.uniform(1.1, 1.8)
        bend2 *= rng.uniform(-0.5, 0.35)
    p0 = (x0, y0)
    p1 = (x0 + dx * length * 0.30 + px * bend1, y0 + dy * length * 0.30 + py * bend1)
    p2 = (x0 + dx * length * 0.68 + px * bend2, y0 + dy * length * 0.68 + py * bend2)
    p3 = (x0 + dx * length, y0 + dy * length)
    return bezier(p0, p1, p2, p3, steps=90)


def ribbon_polygon(pts, halfwidth_fn):
    """Build a tapered ribbon polygon around a polyline."""
    left = []
    right = []
    n = len(pts)
    for i, (x, y) in enumerate(pts):
        if i == 0:
            x2, y2 = pts[1]
            tx, ty = x2 - x, y2 - y
        elif i == n - 1:
            x0, y0 = pts[i - 1]
            tx, ty = x - x0, y - y0
        else:
            x0, y0 = pts[i - 1]
            x2, y2 = pts[i + 1]
            tx, ty = x2 - x0, y2 - y0
        ln = math.hypot(tx, ty) or 1.0
        nx, ny = -ty / ln, tx / ln
        w = halfwidth_fn(i / (n - 1))
        left.append((x + nx * w, y + ny * w))
        right.append((x - nx * w, y - ny * w))
    return left + right[::-1]


def wrap_draw_polygon(draw, poly, fill, size):
    for ox in (-size, 0, size):
        for oy in (-size, 0, size):
            # quick bbox reject for speed
            xs = [p[0] + ox for p in poly]
            ys = [p[1] + oy for p in poly]
            if max(xs) < 0 or min(xs) > size or max(ys) < 0 or min(ys) > size:
                continue
            draw.polygon([(p[0] + ox, p[1] + oy) for p in poly], fill=fill)


# ---------------------------------------------------------------------------
# Soft glow via wrapped gaussian stamps
# ---------------------------------------------------------------------------

_GAUSS_CACHE = {}


def gauss_blob(radius):
    r = max(1, int(round(radius)))
    if r in _GAUSS_CACHE:
        return _GAUSS_CACHE[r]
    grid = np.arange(-r * 2, r * 2 + 1, dtype=np.float32)
    gx, gy = np.meshgrid(grid, grid)
    sigma = r * 0.55
    blob = np.exp(-(gx * gx + gy * gy) / (2 * sigma * sigma)).astype(np.float32)
    _GAUSS_CACHE[r] = blob
    return blob


def stamp_soft(canvas, pts, radius_fn, strength, size):
    """Accumulate a soft stroke into float canvas (HxW) with wrap-around."""
    n = len(pts)
    H, W = canvas.shape
    for i in range(n):
        x, y = pts[i]
        r = radius_fn(i / max(1, n - 1))
        if r <= 0.3:
            continue
        blob = gauss_blob(r)
        bh, bw = blob.shape
        cx, cy = int(round(x)), int(round(y))
        x0 = cx - bw // 2
        y0 = cy - bh // 2
        # wrapped indices
        ys = (np.arange(y0, y0 + bh) % H)
        xs = (np.arange(x0, x0 + bw) % W)
        ix = np.ix_(ys, xs)
        canvas[ix] = np.maximum(canvas[ix], blob * strength)


def mask_to_rgba(mask, rgb):
    h, w = mask.shape
    arr = np.zeros((h, w, 4), dtype=np.uint8)
    arr[..., 0] = rgb[0]
    arr[..., 1] = rgb[1]
    arr[..., 2] = rgb[2]
    arr[..., 3] = np.clip(mask * 255.0, 0, 255).astype(np.uint8)
    return Image.fromarray(arr, "RGBA")


def composite(base: Image.Image, layer: Image.Image) -> Image.Image:
    return Image.alpha_composite(base, layer)


# ---------------------------------------------------------------------------
# Overlay tile
# ---------------------------------------------------------------------------

def draw_gradient_ribbon(draw, pts, width_fn, color_a, color_b, alpha, size, ss=2):
    """Draw a crisp tapered ribbon with a color gradient along its length."""
    n = len(pts)
    for i in range(n - 1):
        t0 = i / max(1, n - 1)
        t1 = (i + 1) / max(1, n - 1)
        tm = (t0 + t1) * 0.5
        f = tm
        col = tuple(int(round(color_a[k] + (color_b[k] - color_a[k]) * f)) for k in range(3))
        seg = [pts[i], pts[i + 1]]
        w0 = width_fn(t0) * ss
        w1 = width_fn(t1) * ss
        x0, y0 = seg[0][0] * ss, seg[0][1] * ss
        x1, y1 = seg[1][0] * ss, seg[1][1] * ss
        tx, ty = x1 - x0, y1 - y0
        ln = math.hypot(tx, ty) or 1.0
        nx, ny = -ty / ln, tx / ln
        poly = [(x0 + nx * w0, y0 + ny * w0), (x1 + nx * w1, y1 + ny * w1),
                (x1 - nx * w1, y1 - ny * w1), (x0 - nx * w0, y0 - ny * w0)]
        wrap_draw_polygon(draw, poly, col + (alpha,), size * ss)


def stratified_points(rng, cols, rows, jitter=0.34):
    pts = []
    for r in range(rows):
        for c in range(cols):
            x = (c + 0.5 + rng.uniform(-jitter, jitter)) * (1024 / cols)
            y = (r + 0.5 + rng.uniform(-jitter, jitter)) * (1024 / rows)
            # stagger alternate rows
            if r % 2 == 1:
                x = (x + (1024 / cols) * 0.5) % 1024
            pts.append((x, y))
    rng.shuffle(pts)
    return pts


def arc_from(rng, x0, y0, length, base_angle, ang_var=0.32, bend_range=0.34, curl_prob=0.35):
    ang = base_angle + rng.uniform(-ang_var, ang_var)
    dx, dy = math.cos(ang), math.sin(ang)
    px, py = -dy, dx
    b1 = rng.uniform(-bend_range, bend_range) * length
    b2 = rng.uniform(-bend_range, bend_range) * length
    if rng.random() < curl_prob:
        b1 *= rng.uniform(1.2, 1.8)
        b2 *= rng.uniform(-0.5, 0.3)
    p0 = (x0, y0)
    p1 = (x0 + dx * length * 0.30 + px * b1, y0 + dy * length * 0.30 + py * b1)
    p2 = (x0 + dx * length * 0.68 + px * b2, y0 + dy * length * 0.68 + py * b2)
    p3 = (x0 + dx * length, y0 + dy * length)
    return bezier(p0, p1, p2, p3, steps=100)


def build_overlay(seed=20261220):
    rng = random.Random(seed)
    S = 1024
    SS = 2
    S2 = S * SS
    out = Image.new("RGBA", (S, S), (0, 0, 0, 0))
    base_angle = 0.50  # sweeping diagonal flow (~29 deg)

    # --- Layer A: a few broad deep-royal fold washes (soft, calm) ---
    fold_seeds = stratified_points(rng, 2, 3, jitter=0.3)
    for color_name, count, alpha_scale, wrange in (("DeepNavy", 5, 0.58, (26, 46)), ("DeepBlue", 6, 0.46, (20, 38))):
        mask = np.zeros((S, S), dtype=np.float32)
        for i in range(count):
            x0, y0 = fold_seeds[(i * 2 + (0 if color_name == "DeepNavy" else 1)) % len(fold_seeds)]
            L = rng.uniform(320, 560)
            pts = arc_from(rng, x0, y0, L, base_angle + 0.25, ang_var=0.25, bend_range=0.30, curl_prob=0.25)
            maxw = rng.uniform(*wrange)
            stamp_soft(mask, pts, lambda t, mw=maxw: mw * (math.sin(math.pi * min(1, max(0, t))) ** 0.6 + 0.12),
                       rng.uniform(0.7, 1.0), S)
        out = composite(out, mask_to_rgba(mask * alpha_scale, PALETTE[color_name]))

    # --- Layer B: broad lit turquoise / cyan washes (soft, sweeping) ---
    wash_seeds = stratified_points(rng, 3, 3, jitter=0.36)
    for color_name, count, alpha_scale, wrange in (
        ("Teal", 5, 0.48, (18, 34)),
        ("Mint", 6, 0.52, (14, 28)),
        ("SkyCyan", 6, 0.46, (14, 26)),
    ):
        mask = np.zeros((S, S), dtype=np.float32)
        for i in range(count):
            x0, y0 = wash_seeds[(i * 3 + len(color_name)) % len(wash_seeds)]
            L = rng.uniform(240, 470)
            pts = arc_from(rng, x0, y0, L, base_angle, ang_var=0.35, bend_range=0.36, curl_prob=0.35)
            maxw = rng.uniform(*wrange)
            stamp_soft(mask, pts, lambda t, mw=maxw: mw * (math.sin(math.pi * min(1, max(0, t))) ** 0.72 + 0.06),
                       rng.uniform(0.65, 1.0), S)
        out = composite(out, mask_to_rgba(mask * alpha_scale, PALETTE[color_name]))

    # --- Layer C: crisp cel-shaded body ribbons (gradients + soft glow) ---
    body_seeds = stratified_points(rng, 3, 4, jitter=0.32)
    crisp_body = Image.new("RGBA", (S2, S2), (0, 0, 0, 0))
    cdraw = ImageDraw.Draw(crisp_body)
    body_pairs = [("MidBlue", "SkyCyan"), ("SkyCyan", "LightCyan"), ("Mint", "MintPale"),
                  ("Teal", "TealLight"), ("DeepBlue", "MidBlue"), ("SkyCyan", "MintHalo")]
    body_strokes = []
    for i, (x0, y0) in enumerate(body_seeds):
        if i % 3 == 2:  # leave some negative space
            continue
        L = rng.uniform(170, 380)
        pts = arc_from(rng, x0, y0, L, base_angle, ang_var=0.30, bend_range=0.36, curl_prob=0.35)
        body_strokes.append(pts)
        ca, cb = rng.choice(body_pairs)
        maxw = rng.uniform(5.5, 13.0)
        draw_gradient_ribbon(cdraw, pts, lambda t, mw=maxw: mw * (math.sin(math.pi * t) ** 0.68) + 0.6,
                             PALETTE[ca], PALETTE[cb], rng.randint(165, 225), S, SS)
    glow_l = crisp_body.filter(ImageFilter.GaussianBlur(9 * SS)).resize((S, S), Image.LANCZOS)
    garr = np.array(glow_l, dtype=np.float32)
    garr[..., 3] *= 0.24
    out = composite(out, Image.fromarray(np.clip(garr, 0, 255).astype(np.uint8), "RGBA"))
    out = composite(out, crisp_body.resize((S, S), Image.LANCZOS))

    # --- Layer D: hero highlights grouped near body ribbons (glow + broken white core + echo) ---
    hero = []
    for i, pts in enumerate(body_strokes):
        if i % 2 == 1:
            continue
        # offset a parallel highlight near the body crest
        n = len(pts)
        off = rng.uniform(-10, 10)
        hp = []
        for k, (x, y) in enumerate(pts):
            x2, y2 = pts[min(k + 1, n - 1)]
            x0, y0 = pts[max(k - 1, 0)]
            tx, ty = x2 - x0, y2 - y0
            ln = math.hypot(tx, ty) or 1
            nx, ny = -ty / ln, tx / ln
            hp.append((x + nx * off, y + ny * off))
        # shorten to a graceful section of the ribbon
        i0 = int(n * rng.uniform(0.05, 0.25))
        i1 = int(n * rng.uniform(0.62, 0.92))
        hero.append(hp[i0:i1])
    # add a few standalone graceful highlight strokes in empty areas
    extra_seeds = stratified_points(rng, 3, 3, jitter=0.38)
    for i in range(6):
        x0, y0 = extra_seeds[i]
        L = rng.uniform(150, 300)
        hero.append(arc_from(rng, x0, y0, L, base_angle, ang_var=0.32, bend_range=0.36, curl_prob=0.4))

    glow_mask = np.zeros((S, S), dtype=np.float32)
    for pts in hero:
        maxw = rng.uniform(9, 18)
        stamp_soft(glow_mask, pts, lambda t, mw=maxw: mw * (math.sin(math.pi * min(1, max(0, t))) ** 0.6 + 0.06),
                   rng.uniform(0.5, 0.9), S)
    out = composite(out, mask_to_rgba(glow_mask * 0.48, PALETTE["MintHalo"]))

    crisp = Image.new("RGBA", (S2, S2), (0, 0, 0, 0))
    draw = ImageDraw.Draw(crisp)
    core_pairs = [("White", "MintPale"), ("CausticWhite", "LightCyan"), ("FoamWhite", "SkyCyan"),
                  ("MintPale", "LightCyan"), ("White", "FoamWhite")]
    for pts in hero:
        n = len(pts)
        if n < 8:
            continue
        # dark royal under-stroke on the shadow side (cel-shaded depth)
        if rng.random() < 0.6:
            off = rng.uniform(6, 12)
            under = []
            for k, (x, y) in enumerate(pts):
                x2, y2 = pts[min(k + 1, n - 1)]
                x0, y0 = pts[max(k - 1, 0)]
                tx, ty = x2 - x0, y2 - y0
                ln = math.hypot(tx, ty) or 1
                nx, ny = -ty / ln, tx / ln
                under.append((x - nx * off, y - ny * off))
            draw_gradient_ribbon(draw, under, lambda t: 3.2 * (math.sin(math.pi * t) ** 0.7) + 0.5,
                                 PALETTE["DeepBlue"], PALETTE["Royal"], rng.randint(130, 190), S, SS)
        chunks = rng.choice([1, 2, 2, 3])
        cuts = sorted(rng.uniform(0.08, 0.92) for _ in range(chunks - 1))
        bounds = [0.0] + cuts + [1.0]
        for a, b in zip(bounds[:-1], bounds[1:]):
            if b - a < 0.14:
                continue
            i0 = int(a * (n - 1))
            i1 = int(b * (n - 1))
            seg = pts[i0:i1 + 1]
            if len(seg) < 3:
                continue
            maxw = rng.uniform(3.2, 8.5)
            ca, cb = rng.choice(core_pairs)
            draw_gradient_ribbon(draw, seg, lambda t, mw=maxw: mw * (math.sin(math.pi * t) ** 0.6) + 0.7,
                                 PALETTE[ca], PALETTE[cb], rng.randint(220, 255), S, SS)
            if rng.random() < 0.65:
                side = rng.choice([-1, 1])
                echo_off = rng.uniform(5, 11)
                echo = []
                for k in range(len(seg)):
                    x, y = seg[k]
                    x2, y2 = seg[min(k + 1, len(seg) - 1)]
                    x0, y0 = seg[max(k - 1, 0)]
                    tx, ty = x2 - x0, y2 - y0
                    ln = math.hypot(tx, ty) or 1
                    nx, ny = -ty / ln, tx / ln
                    echo.append((x + nx * echo_off * side, y + ny * echo_off * side))
                ew = rng.uniform(1.1, 2.2)
                draw_gradient_ribbon(draw, echo, lambda t, mw=ew: mw * (math.sin(math.pi * t) ** 0.75) + 0.4,
                                     PALETTE["MintPale"], PALETTE["LightCyan"], rng.randint(150, 220), S, SS)
    out = composite(out, crisp.resize((S, S), Image.LANCZOS))

    # --- Layer E: a handful of thin ripple echoes ---
    ripple = Image.new("RGBA", (S2, S2), (0, 0, 0, 0))
    rdraw = ImageDraw.Draw(ripple)
    for _ in range(12):
        L = rng.uniform(60, 150)
        x0, y0 = stratified_points(rng, 1, 1)[0]
        pts = arc_from(rng, x0, y0, L, base_angle + rng.choice([-0.3, 0.3]), ang_var=0.2, bend_range=0.40, curl_prob=0.25)
        cname = rng.choice(["MintPale", "MintHalo", "LightCyan", "SkyCyan"])
        ew = rng.uniform(1.0, 2.0)
        draw_gradient_ribbon(rdraw, pts, lambda t, mw=ew: mw * (math.sin(math.pi * t) ** 0.75) + 0.4,
                             PALETTE[cname], PALETTE["LightCyan"], rng.randint(130, 200), S, SS)
    out = composite(out, ripple.resize((S, S), Image.LANCZOS))

    # --- Layer F: sparse sparkles, dashes, small foam flakes ---
    spark = Image.new("RGBA", (S2, S2), (0, 0, 0, 0))
    sdraw = ImageDraw.Draw(spark)
    star_pts = stratified_points(rng, 6, 6, jitter=0.4)
    for i in range(16):
        cx, cy = star_pts[i][0] * SS, star_pts[i][1] * SS
        if i % 3 == 0:
            r = rng.uniform(6, 11) * SS
            rv = r * rng.uniform(0.55, 0.72)
            th = r * 0.15
            poly = [(cx, cy - r), (cx + th, cy - th), (cx + rv, cy), (cx + th, cy + th),
                    (cx, cy + r), (cx - th, cy + th), (cx - rv, cy), (cx - th, cy - th)]
            col = PALETTE[rng.choice(["White", "CausticWhite", "MintPale"])] + (rng.randint(210, 255),)
            for ox in (-S2, 0, S2):
                for oy in (-S2, 0, S2):
                    sdraw.polygon([(x + ox, y + oy) for x, y in poly], fill=col)
        else:
            L = rng.uniform(8, 22) * SS
            ang = base_angle + rng.uniform(-0.45, 0.45)
            dx, dy = math.cos(ang) * L, math.sin(ang) * L
            pts = bezier((cx, cy), (cx + dx * 0.33, cy + dy * 0.33), (cx + dx * 0.66, cy + dy * 0.66), (cx + dx, cy + dy), steps=10)
            w = rng.uniform(1.3, 2.6) * SS
            poly = ribbon_polygon(pts, lambda t, mw=w: mw * math.sin(math.pi * t) + 0.3)
            col = PALETTE[rng.choice(["FoamWhite", "LightCyan", "MintPale"])] + (rng.randint(180, 235),)
            wrap_draw_polygon(sdraw, poly, col, S2)
    # foam flake clusters trailing near highlight mid/ends
    for _ in range(10):
        pts = rng.choice(hero)
        if len(pts) < 6:
            continue
        x0, y0 = pts[int(len(pts) * rng.uniform(0.55, 0.9))]
        ang = base_angle + rng.uniform(-0.35, 0.35)
        for k in range(rng.randint(2, 4)):
            t = k * rng.uniform(13, 19) * SS
            px = (x0 + math.cos(ang) * t) * SS + rng.uniform(-5, 5) * SS
            py = (y0 + math.sin(ang) * t) * SS + rng.uniform(-5, 5) * SS
            r1 = rng.uniform(2.0, 4.5) * SS
            r2 = r1 * rng.uniform(0.45, 0.8)
            col = PALETTE[rng.choice(["FoamWhite", "CausticWhite", "MintPale"])] + (rng.randint(200, 250),)
            wrap_draw_polygon(sdraw, [(px - r1, py), (px - r1 * 0.2, py - r2), (px + r1, py - r2 * 0.2),
                                      (px + r1 * 0.4, py + r2), (px - r1 * 0.5, py + r2 * 0.8)], col, S2)
    out = composite(out, spark.resize((S, S), Image.LANCZOS))
    out.save(OUT / "ocean_anime_overlay_v3.png")
    return out



def offset_curve(pts, dist):
    out = []
    n = len(pts)
    for i, (x, y) in enumerate(pts):
        x2, y2 = pts[min(i + 1, n - 1)]
        x0, y0 = pts[max(i - 1, 0)]
        tx, ty = x2 - x0, y2 - y0
        ln = math.hypot(tx, ty) or 1.0
        nx, ny = -ty / ln, tx / ln
        out.append((x + nx * dist, y + ny * dist))
    return out


def band_color_alpha(stops, s):
    """stops: list of (pos, (r,g,b), alpha) sorted by pos."""
    if s <= stops[0][0]:
        return stops[0][1], stops[0][2]
    for i in range(len(stops) - 1):
        p0, c0, a0 = stops[i]
        p1, c1, a1 = stops[i + 1]
        if s <= p1:
            f = (s - p0) / max(1e-6, p1 - p0)
            c = tuple(int(round(c0[k] + (c1[k] - c0[k]) * f)) for k in range(3))
            a = int(round(a0 + (a1 - a0) * f))
            return c, a
    return stops[-1][1], stops[-1][2]


def draw_gradient_band(draw, pts, halfwidth_fn, stops, size, ss=2, subbands=10, s_min=0.0, s_max=1.0):
    """Draw a wide ribbon whose colour+alpha gradient runs across its width
    (s=0 shadow side -> s=1 lit side) and tapers along its length."""
    n = len(pts)
    # Precompute normals pointing to the 'lit' side: choose the side with negative y (up)
    normals = []
    for i, (x, y) in enumerate(pts):
        x2, y2 = pts[min(i + 1, n - 1)]
        x0, y0 = pts[max(i - 1, 0)]
        tx, ty = x2 - x0, y2 - y0
        ln = math.hypot(tx, ty) or 1.0
        nx, ny = -ty / ln, tx / ln
        if ny > 0.15:  # prefer upward-facing normal as lit side
            nx, ny = -nx, -ny
        normals.append((nx, ny))
    for i in range(n - 1):
        t0 = i / max(1, n - 1)
        t1 = (i + 1) / max(1, n - 1)
        w0 = halfwidth_fn(t0)
        w1 = halfwidth_fn(t1)
        if w0 <= 0.05 and w1 <= 0.05:
            continue
        x0, y0 = pts[i]
        x1, y1 = pts[i + 1]
        n0x, n0y = normals[i]
        n1x, n1y = normals[i + 1]
        for k in range(subbands):
            sa = s_min + (s_max - s_min) * (k / subbands)
            sb = s_min + (s_max - s_min) * ((k + 1) / subbands)
            sm = (sa + sb) * 0.5
            # sample gradient at sm
            col, alpha = band_color_alpha(stops, sm)
            # tiny overlap to avoid seams between subbands
            oa0, oa1 = -1 + 2 * sa, -1 + 2 * sb
            bot = 1e-4 if k > 0 else 0
            pA = (x0 + n0x * w0 * (oa0 - bot), y0 + n0y * w0 * (oa0 - bot))
            pB = (x0 + n0x * w0 * (oa1 + bot), y0 + n0y * w0 * (oa1 + bot))
            pC = (x1 + n1x * w1 * (oa1 + bot), y1 + n1y * w1 * (oa1 + bot))
            pD = (x1 + n1x * w1 * (oa0 - bot), y1 + n1y * w1 * (oa0 - bot))
            poly = [(pA[0] * ss, pA[1] * ss), (pB[0] * ss, pB[1] * ss),
                    (pC[0] * ss, pC[1] * ss), (pD[0] * ss, pD[1] * ss)]
            wrap_draw_polygon(draw, poly, col + (alpha,), size * ss)


def build_overlay_v4(seed=20261221):
    rng = random.Random(seed)
    S = 1024
    SS = 2
    S2 = S * SS
    out = Image.new("RGBA", (S, S), (0, 0, 0, 0))
    base_angle = 0.46

    # --- Major cel-shaded wave bands: layered dark fold -> royal/ocean body -> cyan lit edge ---
    band_seeds = stratified_points(rng, 2, 3, jitter=0.30)
    bands = []
    for bi, (x0, y0) in enumerate(band_seeds):
        L = rng.uniform(480, 760)
        # Start before the seed so the band sweeps across the tile
        pts = arc_from(rng, x0 - math.cos(base_angle) * L * 0.35, y0 - math.sin(base_angle) * L * 0.35,
                       L, base_angle, ang_var=0.22, bend_range=0.30, curl_prob=0.35)
        halfw = rng.uniform(38, 72)
        bands.append((pts, halfw, bi))
    bands.sort(key=lambda b: -b[1])

    band_stops = [
        (0.00, PALETTE["DeepNavy"], 190),
        (0.18, PALETTE["DeepBlue"], 215),
        (0.45, PALETTE["Royal"], 228),
        (0.66, PALETTE["MidBlue"], 225),
        (0.82, PALETTE["SkyCyan"], 220),
        (0.93, PALETTE["LightCyan"], 225),
        (1.00, PALETTE["MintPale"], 215),
    ]
    highlighter = Image.new("RGBA", (S2, S2), (0, 0, 0, 0))
    hdraw = ImageDraw.Draw(highlighter)
    glow_mask = np.zeros((S, S), dtype=np.float32)

    for pts, halfw, bi in bands:
        # soft deep shadow under the dark side first
        shadow_mask = np.zeros((S, S), dtype=np.float32)
        under = offset_curve(pts, +halfw * 0.55)  # lit side normal points up; + pushes down/shadow
        stamp_soft(shadow_mask, under, lambda t, mw=halfw * 0.72: mw * (math.sin(math.pi * min(1, max(0, t))) ** 0.6 + 0.08),
                   0.80, S)
        out = composite(out, mask_to_rgba(shadow_mask * 0.62, PALETTE["DeepNavy"]))

        # main gradient band layer (crisp, slightly blurred after downsample)
        layer = Image.new("RGBA", (S2, S2), (0, 0, 0, 0))
        ldraw = ImageDraw.Draw(layer)
        wfn = lambda t, mw=halfw: mw * (math.sin(math.pi * min(1, max(0, t))) ** 0.58 + 0.06)
        draw_gradient_band(ldraw, pts, wfn, band_stops, S, SS, subbands=12)
        layer_small = layer.resize((S, S), Image.LANCZOS)
        out = composite(out, layer_small)

        # lit edge line: bright cyan / mint rim (soft then crisp)
        lit_edge = offset_curve(pts, -halfw * 0.80)
        n = len(lit_edge)
        # broken highlight sections along the lit edge
        sections = rng.choice([2, 3, 3])
        cuts = sorted(rng.uniform(0.12, 0.88) for _ in range(sections - 1))
        bounds = [0.04] + cuts + [0.94]
        for a, b in zip(bounds[:-1], bounds[1:]):
            if b - a < 0.12:
                continue
            i0, i1 = int(a * (n - 1)), int(b * (n - 1))
            seg = lit_edge[i0:i1 + 1]
            # glow halo
            stamp_soft(glow_mask, seg, lambda t, mw=halfw * 0.22: mw * (math.sin(math.pi * t) ** 0.6 + 0.1),
                       rng.uniform(0.55, 0.9) * 0.7, S)
            # dark royal under-stroke just below the highlight
            under_pts = offset_curve(seg, 7.0)
            draw_gradient_ribbon(hdraw, under_pts,
                                 lambda t, mw=max(1.8, halfw * 0.065): mw * (math.sin(math.pi * t) ** 0.75) + 0.5,
                                 PALETTE["DeepBlue"], PALETTE["Royal"], rng.randint(150, 205), S, SS)
            # main white-cyan highlight stroke
            hw = max(2.4, halfw * rng.uniform(0.085, 0.15))
            ca, cb = rng.choice([("White", "MintPale"), ("CausticWhite", "LightCyan"),
                                 ("FoamWhite", "MintHalo"), ("White", "FoamWhite")])
            draw_gradient_ribbon(hdraw, seg,
                                 lambda t, mw=hw: mw * (math.sin(math.pi * t) ** 0.62) + 0.8,
                                 PALETTE[ca], PALETTE[cb], rng.randint(225, 255), S, SS)
            # echo line on lit side
            if rng.random() < 0.75:
                echo = offset_curve(seg, -rng.uniform(5, 10))
                ew = rng.uniform(1.0, 2.2)
                draw_gradient_ribbon(hdraw, echo,
                                     lambda t, mw=ew: mw * (math.sin(math.pi * t) ** 0.75) + 0.4,
                                     PALETTE["MintPale"], PALETTE["LightCyan"], rng.randint(160, 225), S, SS)

    # glow layer under highlights
    out = composite(out, mask_to_rgba(glow_mask * 0.34, PALETTE["MintHalo"]))

    # --- Secondary flowing ribbons (turquoise / cyan / royal accents) ---
    med_layer = Image.new("RGBA", (S2, S2), (0, 0, 0, 0))
    mdraw = ImageDraw.Draw(med_layer)
    med_seeds = stratified_points(rng, 3, 4, jitter=0.36)
    med_pairs = [("Mint", "MintPale"), ("SkyCyan", "LightCyan"), ("Teal", "Mint"),
                 ("DeepBlue", "MidBlue"), ("MidBlue", "SkyCyan"), ("TealLight", "MintHalo")]
    for i, (x0, y0) in enumerate(med_seeds):
        if i % 4 == 3:
            continue
        L = rng.uniform(150, 330)
        pts = arc_from(rng, x0, y0, L, base_angle + rng.choice([-0.22, 0.0, 0.22]),
                       ang_var=0.22, bend_range=0.34, curl_prob=0.4)
        ca, cb = rng.choice(med_pairs)
        mw = rng.uniform(5.0, 13.0)
        draw_gradient_ribbon(mdraw, pts,
                             lambda t, w=mw: w * (math.sin(math.pi * t) ** 0.68) + 0.6,
                             PALETTE[ca], PALETTE[cb], rng.randint(150, 215), S, SS)
        # occasional slim white glint near the tip of a medium ribbon
        if rng.random() < 0.45 and len(pts) > 12:
            n = len(pts)
            i0 = int(n * rng.uniform(0.18, 0.45))
            i1 = int(n * rng.uniform(0.62, 0.9))
            seg = offset_curve(pts[i0:i1], -rng.uniform(4, 9))
            gw = rng.uniform(1.7, 3.6)
            draw_gradient_ribbon(mdraw, seg,
                                 lambda t, w=gw: w * (math.sin(math.pi * t) ** 0.7) + 0.5,
                                 PALETTE["FoamWhite"], PALETTE["MintPale"], rng.randint(200, 250), S, SS)
    out = composite(out, med_layer.resize((S, S), Image.LANCZOS))

    # highlights crisp layer
    out = composite(out, highlighter.resize((S, S), Image.LANCZOS))

    # --- Sparse sparkles, dashes, and foam chips near lit edges ---
    spark = Image.new("RGBA", (S2, S2), (0, 0, 0, 0))
    sdraw = ImageDraw.Draw(spark)
    star_pts = stratified_points(rng, 5, 5, jitter=0.4)
    for i in range(16):
        cx, cy = star_pts[i][0] * SS, star_pts[i][1] * SS
        if i % 3 == 0:
            r = rng.uniform(5, 10) * SS
            rv = r * rng.uniform(0.55, 0.7)
            th = r * 0.14
            poly = [(cx, cy - r), (cx + th, cy - th), (cx + rv, cy), (cx + th, cy + th),
                    (cx, cy + r), (cx - th, cy + th), (cx - rv, cy), (cx - th, cy - th)]
            col = PALETTE[rng.choice(["White", "CausticWhite", "MintPale"])] + (rng.randint(215, 255),)
            for ox in (-S2, 0, S2):
                for oy in (-S2, 0, S2):
                    sdraw.polygon([(x + ox, y + oy) for x, y in poly], fill=col)
        else:
            L = rng.uniform(7, 20) * SS
            ang = base_angle + rng.uniform(-0.5, 0.5)
            dx, dy = math.cos(ang) * L, math.sin(ang) * L
            pts = bezier((cx, cy), (cx + dx * 0.33, cy + dy * 0.33), (cx + dx * 0.66, cy + dy * 0.66), (cx + dx, cy + dy), steps=10)
            w = rng.uniform(1.2, 2.4) * SS
            poly = ribbon_polygon(pts, lambda t, mw=w: mw * math.sin(math.pi * t) + 0.3)
            col = PALETTE[rng.choice(["FoamWhite", "LightCyan", "MintPale"])] + (rng.randint(180, 235),)
            wrap_draw_polygon(sdraw, poly, col, S2)
    # foam chip clusters near some band lit edges
    for _ in range(16):
        pts, halfw, bi = rng.choice(bands)
        lit = offset_curve(pts, -halfw * 0.92)
        if len(lit) < 12:
            continue
        idx = rng.randint(4, len(lit) - 5)
        x0, y0 = lit[idx][0] * SS, lit[idx][1] * SS
        ang = base_angle + rng.uniform(-0.3, 0.3)
        for k in range(rng.randint(2, 4)):
            t = k * rng.uniform(12, 18) * SS
            px = x0 + math.cos(ang) * t + rng.uniform(-4, 4) * SS
            py = y0 + math.sin(ang) * t + rng.uniform(-4, 4) * SS
            r1 = rng.uniform(1.8, 4.2) * SS
            r2 = r1 * rng.uniform(0.5, 0.8)
            col = PALETTE[rng.choice(["FoamWhite", "CausticWhite", "MintPale"])] + (rng.randint(205, 250),)
            wrap_draw_polygon(sdraw, [(px - r1, py), (px - r1 * 0.2, py - r2), (px + r1, py - r2 * 0.2),
                                      (px + r1 * 0.4, py + r2), (px - r1 * 0.5, py + r2 * 0.8)], col, S2)
    out = composite(out, spark.resize((S, S), Image.LANCZOS))
    out.save(OUT / "ocean_anime_overlay_v4.png")
    return out


def build_preview(overlay):
    """Composite the overlay over a 4-band palette backdrop for review."""
    S = 1024
    arr = np.zeros((S, S, 4), dtype=np.uint8)
    bands = [
        (PALETTE["DeepNavy"], PALETTE["Royal"], 0.0, 0.26),
        (PALETTE["Royal"], PALETTE["MidBlue"], 0.26, 0.52),
        (PALETTE["MidBlue"], PALETTE["SkyCyan"], 0.52, 0.76),
        (PALETTE["SkyCyan"], PALETTE["LightCyan"], 0.76, 1.0),
    ]
    # wavy band boundaries
    yy = np.linspace(0, 1, S)[:, None]
    xx = np.linspace(0, 1, S)[None, :]
    for (c0, c1, a, b) in bands:
        mask = (yy >= a) & (yy < b)
        f = ((yy - a) / (b - a))
        for k in range(3):
            arr[..., k] = np.where(mask, (c0[k] + (c1[k] - c0[k]) * f).astype(np.uint8), arr[..., k])
    arr[..., 3] = 255
    base = Image.fromarray(arr, "RGBA")
    base = Image.alpha_composite(base, overlay)
    import sys
    tag = sys.argv[1] if len(sys.argv) > 1 else "v4"
    base.convert("RGB").save(OUT / f"preview_overlay_{tag}.png")


def build_sparkle():
    S = 128
    ss = 4
    W = S * ss
    im = Image.new("RGBA", (W, W), (0, 0, 0, 0))
    d = ImageDraw.Draw(im)
    cx = cy = W // 2
    # outer glow
    glow = Image.new("RGBA", (W, W), (0, 0, 0, 0))
    gd = ImageDraw.Draw(glow)
    gd.ellipse((cx - W * 0.28, cy - W * 0.28, cx + W * 0.28, cy + W * 0.28), fill=(90, 242, 227, 120))
    glow = glow.filter(ImageFilter.GaussianBlur(W * 0.07))
    im = Image.alpha_composite(im, glow)
    d = ImageDraw.Draw(im)
    r = W * 0.44
    rv = r * 0.62
    th = r * 0.12
    # vertical needle + horizontal
    d.polygon([(cx, cy - r), (cx + th, cy - th), (cx + rv, cy), (cx + th, cy + th),
               (cx, cy + r), (cx - th, cy + th), (cx - rv, cy), (cx - th, cy - th)], fill=(224, 250, 255, 255))
    d.ellipse((cx - th * 1.8, cy - th * 1.8, cx + th * 1.8, cy + th * 1.8), fill=(255, 255, 255, 255))
    im.resize((S, S), Image.LANCZOS).save(OUT / "sparkle_star.png")


def build_droplet():
    S = 64
    ss = 4
    W = S * ss
    im = Image.new("RGBA", (W, W), (0, 0, 0, 0))
    d = ImageDraw.Draw(im)
    # teardrop body: circle + pointed top
    cx, cy = W * 0.5, W * 0.58
    r = W * 0.28
    d.ellipse((cx - r, cy - r, cx + r, cy + r), fill=(143, 211, 255, 235))
    d.polygon([(cx, cy - r * 2.0), (cx + r * 0.72, cy - r * 0.25), (cx - r * 0.72, cy - r * 0.25)], fill=(110, 208, 248, 235))
    # dark lower-right crescent
    d.arc((cx - r * 0.9, cy - r * 0.9, cx + r * 0.9, cy + r * 0.9), 25, 125, fill=(31, 95, 208, 220), width=int(W * 0.07))
    # white highlight upper-left
    d.ellipse((cx - r * 0.55, cy - r * 0.62, cx - r * 0.05, cy - r * 0.12), fill=(255, 255, 255, 245))
    d.ellipse((cx + r * 0.1, cy - r * 0.05, cx + r * 0.26, cy + r * 0.11), fill=(224, 250, 255, 200))
    im.resize((S, S), Image.LANCZOS).save(OUT / "droplet.png")


def main():
    overlay = build_overlay_v4()
    build_preview(overlay)
    build_sparkle()
    build_droplet()
    for f in sorted(OUT.glob("*.png")):
        im = Image.open(f)
        print(f.name, im.size, im.mode, f.stat().st_size)


if __name__ == "__main__":
    main()
