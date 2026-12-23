#!/usr/bin/env python3
"""Generate painted two-to-three-tone bubble sprites for the Roblox ocean.

Outputs under assets/textures/bubbles/ (all deterministic, no external assets):
  bubble_single.png          256x256 RGBA  hero single bubble
  bubble_flipbook.png        1024x1024 RGBA 4x4 grid (16 frames x 256) rising loop
  bubble_cluster_static.png  512x512 RGBA  tiny bubble cluster for hero/foreground
  bubble_ring.png            128x128 RGBA  bubble pop ring
  preview_bubbles.png        contact sheet composited on deep blue

Style (ART_BIBLE §Bubbles): white/icy highlight upper-left, translucent cyan
body, deep navy-blue crescent lower-right rim, thin pale bounce light inside
the shadow edge, crisp rim arc, subtle outer cyan glow (analytic soft falloff;
only the glow is blurred). Drawn analytically at 3-4x supersampling and box
filtered down so tiny billboard sizes stay crisp.
"""
from __future__ import annotations

import math
from pathlib import Path

import numpy as np
from PIL import Image, ImageDraw

ROOT = Path(__file__).resolve().parent.parent
OUT = ROOT / "assets" / "textures" / "bubbles"
OUT.mkdir(parents=True, exist_ok=True)

F = np.float32


def hexc(h: str) -> np.ndarray:
    h = h.lstrip("#")
    return np.array([int(h[i : i + 2], 16) / 255.0 for i in (0, 2, 4)], dtype=F)


def sstep(e0: float, e1: float, x):
    t = np.clip((x - e0) / (e1 - e0), 0.0, 1.0)
    return t * t * (3.0 - 2.0 * t)


def mix(a, b, t):
    return a * (1.0 - t) + b * t


# Palette (ART_BIBLE §2.1)
C_GLOW = hexc("#63EBFF")      # cool cyan halo (MintHalo hue-shifted)
C_DEEP = hexc("#0E6E9C")      # deep translucent body side
C_LIGHT = hexc("#BDF3FF")     # lit body side
C_RIM = hexc("#E0FAFF")       # CausticWhite fresnel rim
C_STROKE = hexc("#0B405F")    # crisp outer contour on bright water
C_CRES_HI = hexc("#154A9C")   # crescent inner side
C_CRES_LO = hexc("#02264F")   # DeepestNavy crescent core
C_INNER = hexc("#C9FAFF")     # internal reflection
C_BOUNCE = hexc("#D8FFF5")    # pale bounce light
C_WHITE = np.array([1.0, 1.0, 1.0], dtype=F)


def composite_bubble(pr, pa, W, H, cx, cy, r, seed=0, alpha=1.0, ss=None, clip=None):
    """Composite one analytic bubble layer onto premultiplied (pr, pa).

    clip=(x0, y0, x1, y1) confines the layer to one flipbook cell so a bubble
    never bleeds into its neighbour frame.
    """
    if alpha <= 0.002 or r < 1.5:
        return
    if ss is None:
        ss = 4 if r < 34 else 3
    rng = np.random.default_rng(seed)

    pad = 1.44 * r + 2.0
    cx0, cy0, cx1, cy1 = clip if clip is not None else (0, 0, W, H)
    cx0, cy0 = max(0, cx0), max(0, cy0)
    cx1, cy1 = min(W, cx1), min(H, cy1)
    bx0 = max(cx0, int(math.floor(cx - pad)))
    bx1 = min(cx1, int(math.ceil(cx + pad)))
    by0 = max(cy0, int(math.floor(cy - pad)))
    by1 = min(cy1, int(math.ceil(cy + pad)))
    if bx1 - bx0 < 2 or by1 - by0 < 2:
        return
    w, h = bx1 - bx0, by1 - by0

    xs = (bx0 + (np.arange(w * ss, dtype=F) + 0.5) / ss)[None, :]
    ys = (by0 + (np.arange(h * ss, dtype=F) + 0.5) / ss)[:, None]
    u = (xs - cx) / r
    v = (cy - ys) / r  # y up
    rho = np.sqrt(u * u + v * v)
    d = rho - 1.0

    # Size-aware line widths so hairlines survive tiny billboard sizes.
    tiny = 1.0 - float(sstep(10.0, 44.0, r))  # 1 at tiny, 0 at large
    lw = 1.0 + 0.95 * tiny

    bb = 1.05 / (r * ss)  # antialias half-width (~1 hi-res px)
    cov = 1.0 - sstep(-bb, bb, d)

    # Per-bubble character jitter (keeps the family look while avoiding clones)
    jx = float(rng.uniform(-0.035, 0.035))
    jy = float(rng.uniform(-0.035, 0.035))
    ca = float(rng.uniform(-0.10, 0.10))
    cdx, cdy = math.cos(ca) * 0.60 + math.sin(ca) * 0.80, math.sin(ca) * 0.60 - math.cos(ca) * 0.80
    cl = math.hypot(cdx, cdy)
    cdx, cdy = cdx / cl, cdy / cl  # lower-right crescent axis

    # --- local premult accumulator (hi-res) ---
    lpr = np.zeros((h * ss, w * ss, 3), dtype=F)
    lpa = np.zeros((h * ss, w * ss), dtype=F)

    def over(rgb, a):
        nonlocal lpr, lpa
        a = np.clip(a, 0.0, 1.0).astype(F)
        if np.ndim(rgb) == 1:
            lpr = rgb[None, None, :] * a[..., None] + lpr * (1.0 - a[..., None])
        else:
            lpr = rgb * a[..., None] + lpr * (1.0 - a[..., None])
        lpa = a + lpa * (1.0 - a)

    # 1) soft outer cyan glow (only blurred element)
    glow = np.exp(-0.5 * (np.maximum(d, 0.0) / 0.095) ** 2) * (1.0 - cov)
    over(C_GLOW, 0.27 * glow)

    # 2) crisp thin outer contour (keeps the bead readable on bright water)
    stroke = np.exp(-0.5 * ((d - 0.016 * lw) / (0.020 * lw)) ** 2) * (1.0 - cov)
    over(C_STROKE, 0.46 * stroke)

    # 3) translucent glassy body (lit upper-left -> deeper lower-right) + fresnel
    L = np.clip(0.52 + 0.42 * (-0.60 * u + 0.72 * v), 0.0, 1.0)
    body_rgb = mix(C_DEEP[None, None, :], C_LIGHT[None, None, :], L[..., None])
    fres = sstep(-0.30, -0.012, d)
    body_rgb = mix(body_rgb, C_RIM[None, None, :], (0.50 * fres)[..., None])
    body_a = (0.34 + 0.22 * L + 0.40 * fres) * cov
    over(body_rgb, body_a)

    # 4) lower-right volume shadow (broad, soft, gives sphere read)
    proj = u * cdx + v * cdy
    f = sstep(0.10, 0.92, proj)
    over(hexc("#0A3A7C"), 0.26 * f * sstep(-0.66, -0.14, d) * cov)

    # 5) deep navy-blue crescent hugging the lower-right rim
    cres_band = sstep(-0.36 - 0.04 * tiny, -0.12, d) * cov
    cres = (f ** 1.15) * cres_band
    cres_rgb = mix(C_CRES_HI[None, None, :], C_CRES_LO[None, None, :], (f ** 0.8)[..., None])
    over(cres_rgb, 0.82 * cres)

    # 6) internal reflections: broad lower-left kidney + faint upper-right arc
    blx, bly = -0.785, -0.620
    dotb = u * blx + v * bly
    refl = np.exp(-0.5 * ((rho - 0.66) / (0.085 * lw)) ** 2) * sstep(0.28, 0.95, dotb) * cov
    over(C_INNER, 0.44 * refl * (1.0 - 0.75 * f))
    dotu = u * 0.58 + v * 0.52
    refl2 = np.exp(-0.5 * ((rho - 0.80) / (0.055 * lw)) ** 2) * sstep(0.35, 0.98, dotu) * cov
    over(C_INNER, 0.16 * refl2)

    # 7) thin pale bounce light inside the shadow edge (lower-left)
    bounce = np.exp(-0.5 * ((rho - 0.885) / (0.036 * lw)) ** 2) * sstep(0.42, 0.98, dotb) * cov
    over(C_BOUNCE, 0.88 * bounce)

    # 8) crisp hot rim arc upper-left
    hlx, hly = -0.62, 0.785
    doth = u * hlx + v * hly
    rimhot = np.exp(-0.5 * ((rho - 0.955) / (0.030 * lw)) ** 2) * sstep(0.30, 0.99, doth) * cov
    over(mix(C_RIM, C_WHITE, 0.35), 0.90 * rimhot)

    # 9) main specular highlight (upper-left, rotated oval, crisp core + halo)
    hx, hy = -0.40 + jx, 0.42 + jy
    ang = math.radians(38.0)
    ca_, sa_ = math.cos(ang), math.sin(ang)
    du, dv = u - hx, v - hy
    a_ = ca_ * du + sa_ * dv
    b_ = -sa_ * du + ca_ * dv
    grow = 1.0 + 0.12 * tiny
    halo = np.exp(-0.5 * ((a_ / (0.31 * grow)) ** 2 + (b_ / (0.145 * grow)) ** 2))
    q = np.sqrt((a_ / (0.205 * grow)) ** 2 + (b_ / (0.080 * grow)) ** 2)
    core = 1.0 - sstep(0.72, 1.04, q)
    over(mix(C_RIM[None, None, :], C_WHITE[None, None, :], core[..., None]), cov * np.clip(0.48 * halo + 0.88 * core, 0.0, 0.98))

    # 10) secondary round highlight (upper, slightly right) + tiny glint
    sx, sy = 0.03 - jx * 0.5, 0.67 - jy * 0.5
    d2 = np.sqrt((u - sx) ** 2 + (v - sy) ** 2)
    over(C_WHITE, cov * 0.88 * np.exp(-0.5 * (d2 / (0.080 * grow)) ** 2))
    d3 = np.sqrt((u + 0.69) ** 2 + (v - 0.06) ** 2)
    over(C_WHITE, cov * 0.55 * np.exp(-0.5 * (d3 / (0.040 * grow)) ** 2))

    # box filter down to final resolution
    pr_lo = lpr.reshape(h, ss, w, ss, 3).mean(axis=(1, 3)) * alpha
    pa_lo = lpa.reshape(h, ss, w, ss).mean(axis=(1, 3)) * alpha

    dst_pr = pr[by0:by1, bx0:bx1]
    dst_pa = pa[by0:by1, bx0:bx1]
    dst_pr[:] = pr_lo + dst_pr * (1.0 - pa_lo[..., None])
    dst_pa[:] = pa_lo + dst_pa * (1.0 - pa_lo)


def save_premult(path: Path, pr, pa):
    pa = np.clip(pa, 0.0, 1.0)
    a8 = np.round(pa * 255.0).astype(np.uint8)
    safe = np.maximum(pa, 1e-5)
    rgb = np.clip(pr / safe[..., None], 0.0, 1.0)
    r8 = np.round(rgb * 255.0).astype(np.uint8)
    r8[a8 == 0] = 0
    Image.fromarray(np.dstack([r8, a8]), "RGBA").save(path, optimize=True)
    opaque = float((pa > 0.02).mean())
    print(f"  {path.name}: {pr.shape[1]}x{pr.shape[0]}  coverage={opaque*100:.1f}%  maxA={pa.max():.2f}")


def make_single():
    W = H = 256
    pr = np.zeros((H, W, 3), dtype=F)
    pa = np.zeros((H, W), dtype=F)
    composite_bubble(pr, pa, W, H, 128.0, 128.0, 88.0, seed=7, ss=4)
    save_premult(OUT / "bubble_single.png", pr, pa)


def make_flipbook():
    W = H = 1024
    C = 256
    pr = np.zeros((H, W, 3), dtype=F)
    pa = np.zeros((H, W), dtype=F)
    # Three bubbles per cell, phase-staggered rising loop (wraps cleanly).
    # Travel stays inside the cell while visible; fade in/out at the ends.
    specs = [
        # r range, x lane, sway amp, phase offset, drift, seed base
        (40.0, 52.0, 116.0, 17.0, 0.00, 6.0, 100),
        (19.0, 28.0, 76.0, 22.0, 0.37, -8.0, 200),
        (11.0, 16.0, 170.0, 14.0, 0.69, 5.0, 300),
    ]
    for fi in range(16):
        t0 = fi / 16.0
        cx0 = (fi % 4) * C
        cy0 = (fi // 4) * C
        cell_clip = (cx0, cy0, cx0 + C, cy0 + C)
        for k, (rmin, rmax, lane, sway, poff, drift, sbase) in enumerate(specs):
            rng = np.random.default_rng(sbase + fi * 13)
            r0 = float(rng.uniform(rmin, rmax))
            ph = float(rng.uniform(0.0, math.tau))
            lane_j = float(rng.uniform(-10.0, 10.0))
            t = (t0 + poff) % 1.0
            y = cy0 + C * (0.82 - 0.64 * t)
            x = cx0 + lane + lane_j + sway * math.sin(math.tau * t + ph) + drift * (t - 0.5)
            fade = float(sstep(0.0, 0.18, t) * (1.0 - sstep(0.80, 1.0, t)))
            r = r0 * (0.86 + 0.24 * t)
            composite_bubble(pr, pa, W, H, x, y, r, seed=sbase + fi * 13 + k, alpha=fade, clip=cell_clip)
    save_premult(OUT / "bubble_flipbook.png", pr, pa)


def make_cluster():
    W = H = 512
    pr = np.zeros((H, W, 3), dtype=F)
    pa = np.zeros((H, W), dtype=F)
    # Natural loose rising column: hero medium + satellites of falling size.
    bubbles = [
        (246.0, 268.0, 58.0, 401),
        (328.0, 208.0, 35.0, 402),
        (178.0, 190.0, 27.0, 403),
        (318.0, 336.0, 22.0, 404),
        (164.0, 330.0, 17.0, 405),
        (390.0, 278.0, 13.5, 406),
        (238.0, 128.0, 12.0, 407),
        (398.0, 372.0, 9.5, 408),
        (112.0, 254.0, 8.5, 409),
        (282.0, 408.0, 7.5, 410),
        (352.0, 132.0, 6.5, 411),
    ]
    for (x, y, r, s) in bubbles:
        composite_bubble(pr, pa, W, H, x, y, r, seed=s)
    save_premult(OUT / "bubble_cluster_static.png", pr, pa)


def make_ring():
    W = H = 128
    ss = 4
    hw = W * ss
    xs = ((np.arange(hw, dtype=F) + 0.5) / ss)[None, :]
    ys = ((np.arange(hw, dtype=F) + 0.5) / ss)[:, None]
    cx = cy = 64.0
    R = 46.0
    u = (xs - cx) / R
    v = (cy - ys) / R
    rho = np.sqrt(u * u + v * v)
    ang_dir = np.arctan2(v, u)
    # slightly irregular ring thickness (crisp, not wobbly noise)
    wob = 1.0 + 0.10 * np.sin(ang_dir * 3.0 + 0.7) + 0.06 * np.cos(ang_dir * 5.0 - 0.4)
    ring_r = 0.80 + 0.025 * np.sin(ang_dir * 3.0 + 0.7)
    width = 0.050 * wob
    ring = np.exp(-0.5 * ((rho - ring_r) / width) ** 2)
    hot = sstep(-0.1, 0.95, u * (-0.60) + v * 0.80)
    inner = np.exp(-0.5 * ((rho - ring_r) / 0.16) ** 2)
    outer = np.exp(-0.5 * (np.maximum(rho - ring_r, 0.0) / 0.12) ** 2) * (rho > ring_r)
    a = np.clip(0.80 * ring + 0.42 * hot * ring + 0.16 * inner + 0.16 * outer, 0.0, 1.0)
    # ring thins out toward the lower-right (pop break)
    a *= 0.55 + 0.45 * (1.0 - sstep(-0.2, 1.0, u * 0.60 + v * (-0.80)))
    rgb = mix(C_GLOW[None, None, :], C_WHITE[None, None, :], np.clip(0.35 + 0.65 * hot * ring, 0.0, 1.0)[..., None])
    # three tiny satellite droplets flicked outward
    for (dx, dy, rr) in [(-0.86, 0.62, 0.075), (0.88, -0.70, 0.060), (0.72, 0.76, 0.050)]:
        dd = np.sqrt((u - dx) ** 2 + (v - dy) ** 2)
        drop = np.exp(-0.5 * (dd / rr) ** 2)
        da = np.clip(0.78 * drop, 0.0, 1.0)
        lpr = rgb * a[..., None]
        la = a
        a = da + la * (1.0 - da)
        rgb = (C_WHITE[None, None, :] * da[..., None] + lpr * (1.0 - da[..., None])) / np.maximum(a, 1e-5)[..., None]
    a4 = a.reshape(H, ss, W, ss).mean(axis=(1, 3))
    pr4 = (rgb * a[..., None]).reshape(H, ss, W, ss, 3).mean(axis=(1, 3))
    save_premult(OUT / "bubble_ring.png", pr4, a4)


def make_preview():
    W, H = 1480, 960
    # deep blue gradient backdrop (underwater band 2 -> 4)
    yy = np.linspace(0.0, 1.0, H, dtype=F)[:, None]
    top = hexc("#0E6C96")
    bot = hexc("#042F52")
    bg = np.broadcast_to(mix(top[None, None, :], bot[None, None, :], yy[..., None]), (H, W, 3)).astype(F)
    # subtle light shafts so bubbles are judged in-context
    xx = np.linspace(-1.0, 1.0, W, dtype=F)[None, :]
    shafts = np.zeros((H, W), dtype=F)
    for c, wdt, st in [(-0.55, 0.10, 0.10), (-0.10, 0.13, 0.07), (0.42, 0.09, 0.06)]:
        xx_c = xx - c - yy * 0.18
        shafts += st * np.exp(-0.5 * (xx_c / wdt) ** 2) * (1.0 - yy * 0.75)
    bg = np.clip(bg + shafts[..., None] * hexc("#7FE9FF")[None, None, :], 0.0, 1.0)
    base = Image.fromarray(np.round(bg * 255).astype(np.uint8), "RGB").convert("RGBA")

    single = Image.open(OUT / "bubble_single.png").convert("RGBA")
    flip = Image.open(OUT / "bubble_flipbook.png").convert("RGBA")
    cluster = Image.open(OUT / "bubble_cluster_static.png").convert("RGBA")
    ring = Image.open(OUT / "bubble_ring.png").convert("RGBA")

    def paste(img, x, y, size=None):
        im = img if size is None else img.resize((size, size), Image.LANCZOS)
        base.alpha_composite(im, (int(x), int(y)))

    # column 1: hero single + size ladder + ring
    paste(single, 24, 48, 256)
    for i, sz in enumerate([64, 48, 32, 24, 16, 12]):
        paste(single, 40 + i * 78, 330, sz)
    paste(ring, 110, 400, 128)
    paste(ring.resize((64, 64), Image.LANCZOS), 250, 432)
    # column 2: flipbook full grid (512) + sampled frames
    paste(flip, 460, 30, 512)
    for i in range(4):
        fr = flip.crop((i * 256, 0, (i + 1) * 256, 256))
        paste(fr, 500 + i * 112, 560, 104)
    # column 3: cluster large + small in-context
    paste(cluster, 1000, 30, 440)
    paste(cluster.resize((128, 128), Image.LANCZOS), 1010, 520)
    paste(cluster.resize((72, 72), Image.LANCZOS), 1160, 545)
    paste(cluster.resize((40, 40), Image.LANCZOS), 1250, 562)
    # scatter small bubbles bottom to judge against water
    paste(single, 1020, 650, 56)
    paste(single, 1100, 720, 34)
    paste(single, 1160, 660, 22)
    paste(single, 1230, 730, 14)
    paste(single, 1290, 650, 44)

    d = ImageDraw.Draw(base)
    labels = [
        (24, 20, "bubble_single 256"),
        (460, 12, "bubble_flipbook 1024 (4x4, 256 cells)"),
        (1000, 12, "bubble_cluster_static 512"),
        (24, 310, "single @ 64/48/32/24/16/12 px"),
        (60, 545, "bubble_ring 128 / 64"),
        (400, 690, "flipbook frames 0-3 @ 104px"),
        (1000, 690, "cluster + single in context"),
    ]
    for (x, y, s) in labels:
        d.text((x + 1, y + 1), s, fill=(2, 24, 44, 220))
        d.text((x, y), s, fill=(224, 250, 255, 255))
    base.convert("RGB").save(OUT / "preview_bubbles.png")
    print(f"  preview_bubbles.png: {W}x{H}")


def main():
    print("Generating bubbles ->", OUT)
    make_single()
    make_flipbook()
    make_cluster()
    make_ring()
    make_preview()


if __name__ == "__main__":
    main()
