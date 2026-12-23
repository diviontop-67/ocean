#!/usr/bin/env python3
"""Seamless stylized swimming-pool caustic seabed tile (1024x1024 RGB).

Layers match the user's reference tutorial:
  1. Rich turquoise-blue base with a concentrated bright turquoise patch.
  2. Blurred irregular medium-blue cell distortions (duplicated, lighter,
     shifted toward upper-left for depth).
  3. Dense, warped, irregular white-cyan caustic network with varying line
     thickness/brightness, soft glow and bright junction hotspots.
All functions are periodic on the torus so the tile wraps seamlessly.
"""
from __future__ import annotations

import math
from pathlib import Path

import numpy as np
from PIL import Image, ImageFilter

OUT = Path("assets/textures")
OUT.mkdir(parents=True, exist_ok=True)
W = 1024


def smoothstep(e0, e1, x):
    t = np.clip((x - e0) / (e1 - e0), 0.0, 1.0)
    return t * t * (3 - 2 * t)


def wrap_delta(a):
    """Shortest signed delta on a unit torus (values expected in -1..1)."""
    return (a + 0.5) % 1.0 - 0.5


def tile_blur(arr, radius):
    """Gaussian blur with wrap-around edges (works on HxW or HxWxC float arrays)."""
    h, w = arr.shape[:2]
    if arr.ndim == 2:
        im = Image.fromarray(np.clip(arr * 255, 0, 255).astype(np.uint8), "L")
        tiled = np.tile(np.array(im), (3, 3))
        bl = Image.fromarray(tiled, "L").filter(ImageFilter.GaussianBlur(radius))
        return np.array(bl)[h:2 * h, w:2 * w].astype(np.float32) / 255.0
    im = Image.fromarray(np.clip(arr * 255, 0, 255).astype(np.uint8), "RGB")
    tiled = np.tile(np.array(im), (3, 3, 1))
    bl = Image.fromarray(tiled, "RGB").filter(ImageFilter.GaussianBlur(radius))
    return np.array(bl)[h:2 * h, w:2 * w].astype(np.float32) / 255.0


def voronoi_fields(u, v, N, seed, jitter=0.36):
    """Periodic jittered-grid Voronoi. u,v in [0,1) warped coords.
    Returns (d1,d2,d3,cell_id) distances in cell units."""
    rng = np.random.default_rng(seed)
    jx = rng.uniform(-jitter, jitter, size=(N, N)).astype(np.float32)
    jy = rng.uniform(-jitter, jitter, size=(N, N)).astype(np.float32)
    uu = u * N
    vv = v * N
    cx = np.floor(uu).astype(np.int32)
    cy = np.floor(vv).astype(np.int32)
    best1 = np.full(uu.shape, 1e9, dtype=np.float32)
    best2 = np.full(uu.shape, 1e9, dtype=np.float32)
    best3 = np.full(uu.shape, 1e9, dtype=np.float32)
    cell_id = np.zeros(uu.shape, dtype=np.int32)
    for dj in (-1, 0, 1):
        for di in (-1, 0, 1):
            nx = (cx + di) % N
            ny = (cy + dj) % N
            # site coordinates on torus size N
            sx = nx + 0.5 + jx[ny, nx]
            sy = ny + 0.5 + jy[ny, nx]
            dx = uu - sx
            dy = vv - sy
            dx -= N * np.round(dx / N)
            dy -= N * np.round(dy / N)
            d = np.sqrt(dx * dx + dy * dy)
            # insertion into top-3
            m1 = d < best1
            m2 = (~m1) & (d < best2)
            m3 = (~m1) & (~m2) & (d < best3)
            best3 = np.where(m1, best2, np.where(m2, best2, np.where(m3, d, best3)))
            best2 = np.where(m1, best1, np.where(m2, d, best2))
            best1 = np.where(m1, d, best1)
            cell_id = np.where(m1, ny * N + nx, cell_id)
    return best1, best2, best3, cell_id


def periodic_noise(x, y, terms):
    out = np.zeros_like(x, dtype=np.float32)
    for kx, ky, amp, phase in terms:
        out += amp * np.sin(2 * math.pi * (kx * x + ky * y) + phase)
    return out


def main():
    yy, xx = np.mgrid[0:W, 0:W].astype(np.float32) / W
    # ------------------------------------------------------------------
    # 1. Base gradient + concentrated turquoise patch (periodic)
    # ------------------------------------------------------------------
    deep = np.array([3, 74, 112], dtype=np.float32) / 255.0    # #034A70
    teal = np.array([9, 118, 152], dtype=np.float32) / 255.0   # #097698
    turq = np.array([41, 169, 195], dtype=np.float32) / 255.0  # #29A9C3
    bright = np.array([78, 200, 216], dtype=np.float32) / 255.0  # #4EC8D8

    g = 0.5 + 0.5 * np.sin(2 * math.pi * (xx + yy) + 0.8 + 0.35 * np.sin(2 * math.pi * yy))
    g = smoothstep(0.12, 0.92, g)
    base = deep[None, None, :] * (1 - g[..., None]) + teal[None, None, :] * g[..., None]
    # concentrated bright turquoise pool near upper-right, wraps seamlessly
    dxp = wrap_delta(xx - 0.80)
    dyp = wrap_delta(yy - 0.20)
    patch = np.exp(-((dxp / 0.30) ** 2 + (dyp / 0.32) ** 2) * 2.4)
    patch2 = np.exp(-((wrap_delta(xx - 0.22) / 0.28) ** 2 + (wrap_delta(yy - 0.72) / 0.30) ** 2) * 3.0)
    base = base * (1 - 0.68 * patch[..., None]) + bright[None, None, :] * (0.68 * patch[..., None])
    base = base * (1 - 0.30 * patch2[..., None]) + turq[None, None, :] * (0.30 * patch2[..., None])

    # ------------------------------------------------------------------
    # 2. Blurred irregular submerged cell distortions (tutorial step 2-4)
    # ------------------------------------------------------------------
    warp_x = (0.032 * np.sin(2 * math.pi * (yy + 0.22 * np.sin(2 * math.pi * xx)))
              + 0.014 * np.sin(2 * math.pi * (2 * yy + 0.3 * np.cos(2 * math.pi * xx)) + 1.3))
    warp_y = (0.034 * np.sin(2 * math.pi * (xx + 0.24 * np.cos(2 * math.pi * yy)) + 0.6)
              + 0.015 * np.sin(2 * math.pi * (2 * xx + 0.28 * np.sin(2 * math.pi * yy)) + 2.1))
    u1 = (xx + warp_x) % 1.0
    v1 = (yy + warp_y) % 1.0
    d1a, d2a, d3a, cid_a = voronoi_fields(u1, v1, 6, seed=11, jitter=0.36)
    # per-cell colour/brightness variation for the underlying pattern
    rng = np.random.default_rng(505)
    ncells = 36
    cell_bright = rng.uniform(0.0, 1.0, size=ncells).astype(np.float32)
    cb = cell_bright[cid_a]
    # soft rounded pools inside each cell (brighter near cell centre)
    pool = np.exp(-(d1a / 0.42) ** 2)
    cell_layer = (0.55 + 0.45 * cb) * (0.55 + 0.45 * pool)
    cell_layer_blur = tile_blur(cell_layer, 26)
    # duplicate lighter layer shifted toward upper-left and blend for depth
    shifted = np.roll(np.roll(cell_layer_blur, -14, axis=0), -14, axis=1)
    shifted_blur = tile_blur(np.clip(shifted * 1.15, 0, 1), 18)
    depth_mix = 0.62 * cell_layer_blur + 0.38 * shifted_blur
    # normalize roughly around 0.5
    depth_mix = (depth_mix - depth_mix.min()) / (depth_mix.max() - depth_mix.min() + 1e-6)
    medium_blue = np.array([14, 116, 156], dtype=np.float32) / 255.0
    light_cell = np.array([60, 178, 204], dtype=np.float32) / 255.0
    cell_col = medium_blue[None, None, :] + (light_cell - medium_blue)[None, None, :] * depth_mix[..., None]
    base = base * 0.80 + cell_col * 0.20
    # additional gentle turquoise glow pools underneath
    glow_cells = tile_blur(np.exp(-(d2a / 0.55) ** 2) * (0.4 + 0.6 * cb), 20)
    base = base + glow_cells[..., None] * np.array([0.05, 0.11, 0.12], dtype=np.float32)

    base_surface = np.clip(base.copy(), 0.0, 1.0)

    # ------------------------------------------------------------------
    # 3. Bright caustic networks (warped periodic Voronoi edges)
    # ------------------------------------------------------------------
    # low-frequency modulation (thickness, brightness, fade gaps)
    thick_mod = 0.62 + 0.38 * (0.5 + 0.5 * periodic_noise(xx, yy, [
        (1, 2, 0.55, 0.3), (2, -1, 0.35, 1.7), (3, 1, 0.22, 4.1)]))
    bright_mod = 0.55 + 0.45 * (0.5 + 0.5 * periodic_noise(xx, yy, [
        (1, -1, 0.45, 2.2), (2, 2, 0.35, 0.4), (-2, 1, 0.25, 3.3)]))
    gap_mod = periodic_noise(xx, yy, [(1, 1, 0.65, 1.1), (-1, 2, 0.35, 2.9), (2, -2, 0.25, 0.2)])
    gap_gate = smoothstep(-0.42, 0.08, gap_mod)

    def network(N, seed, w0, shift_x, shift_y, warp_amp, thick_scale=1.0):
        wx = warp_amp * np.sin(2 * math.pi * (yy * 1.0 + 0.23 * np.sin(2 * math.pi * xx) + shift_y))
        wy = warp_amp * np.sin(2 * math.pi * (xx * 1.0 + 0.21 * np.cos(2 * math.pi * yy) + shift_x) + 0.8)
        # add medium-scale wiggle for curvy, non-straight edges
        wx += warp_amp * 0.45 * np.sin(2 * math.pi * (3 * yy + 1.1 * np.sin(2 * math.pi * 2 * xx)) + 1.4)
        wy += warp_amp * 0.45 * np.sin(2 * math.pi * (3 * xx + 1.1 * np.cos(2 * math.pi * 2 * yy)) + 2.6)
        u = (xx + shift_x + wx) % 1.0
        v = (yy + shift_y + wy) % 1.0
        b1, b2, b3, _ = voronoi_fields(u, v, N, seed=seed, jitter=0.38)
        edge = b2 - b1
        width = w0 * thick_mod * thick_scale
        line = np.exp(-((edge / width) ** 2))
        # ragged / broken sections: vary intensity and fade lines in selected areas
        line_break = 0.72 + 0.28 * np.sin(2 * math.pi * (xx * (N + 1) + yy * (N - 2)) + seed)
        line = line * np.clip(line_break, 0.25, 1.0)
        # hotspots at 3-way junctions
        hotspot = np.exp(-(((b3 - b2) / (w0 * 0.95)) ** 2)) * smoothstep(0.04, 0.0, edge)
        return line, hotspot, edge

    main_line, main_hot, main_edge = network(5, 301, 0.055, 0.03, 0.11, 0.032)
    mid_line, mid_hot, mid_edge = network(8, 517, 0.034, 0.27, 0.19, 0.027)
    fine_line, fine_hot, fine_edge = network(12, 733, 0.020, 0.61, 0.43, 0.020, thick_scale=0.95)

    # Apply fade gates differently per network so sections dim/fade naturally.
    gate1 = gap_gate
    gate2 = smoothstep(-0.35, 0.15, -gap_mod + 0.15 * np.sin(2 * math.pi * (xx * 2 - yy * 3)))
    gate3 = smoothstep(-0.30, 0.20, gap_mod + 0.2 * np.sin(2 * math.pi * (xx * 3 + yy * 2)))

    line = np.maximum.reduce([
        main_line * gate1 * 1.00,
        mid_line * gate2 * (0.50 * bright_mod + 0.10),
        fine_line * gate3 * 0.16,
    ])
    line = np.clip(line, 0.0, 1.0)
    line_bright = np.clip(line * (0.72 + 0.42 * bright_mod), 0.0, 1.0)
    hot = np.clip(np.maximum.reduce([
        main_hot * gate1 * (0.6 + 0.7 * bright_mod),
        mid_hot * gate2 * 0.75,
        fine_hot * gate3 * 0.18,
    ]), 0.0, 1.0)

    # Soft cyan-blue glow under/around the network (wrap-aware blur)
    glow_mask = np.clip(line * 0.9 + hot * 0.8, 0.0, 1.0)
    glow1 = tile_blur(glow_mask, 5)
    glow2 = tile_blur(glow_mask, 16)

    # Compose caustics over base
    cyan = np.array([100, 224, 245], dtype=np.float32) / 255.0
    pale = np.array([170, 238, 252], dtype=np.float32) / 255.0
    white = np.array([236, 254, 255], dtype=np.float32) / 255.0

    out = base.copy()
    out = out + glow2[..., None] * cyan[None, None, :] * 0.28
    out = out + glow1[..., None] * cyan[None, None, :] * 0.36
    # crisp lines: bright cyan-white at low intensity, pure white at high intensity
    line_col = cyan[None, None, :] * (1 - line_bright[..., None]) + pale[None, None, :] * line_bright[..., None]
    alpha_line = np.clip(line_bright * 1.05, 0.0, 1.0)
    out = out * (1 - alpha_line[..., None]) + line_col * alpha_line[..., None]
    hot_col = white[None, None, :]
    a_hot = np.clip(hot * 0.95 + (line_bright ** 3) * 0.35, 0.0, 1.0)
    out = out * (1 - a_hot[..., None]) + hot_col * a_hot[..., None]

    # small concentrated light spots / reflective flecks (sparse)
    rng2 = np.random.default_rng(909)
    spot_layer = np.zeros((W, W), dtype=np.float32)
    for _ in range(34):
        cx = rng2.uniform(0, W)
        cy = rng2.uniform(0, W)
        rad = rng2.uniform(1.2, 3.4)
        amp = rng2.uniform(0.35, 0.85)
        x0 = int(max(0, cx - rad * 4)); x1 = int(min(W, cx + rad * 4 + 1))
        y0 = int(max(0, cy - rad * 4)); y1 = int(min(W, cy + rad * 4 + 1))
        xs = np.arange(x0, x1, dtype=np.float32) + 0.5
        ys = np.arange(y0, y1, dtype=np.float32) + 0.5
        gx, gy = np.meshgrid(xs, ys)
        # wrap centers near edges
        dx = (gx - cx + W / 2) % W - W / 2
        dy = (gy - cy + W / 2) % W - W / 2
        blob = np.exp(-((dx * dx + dy * dy) / (rad * rad))) * amp
        spot_layer[y0:y1, x0:x1] = np.maximum(spot_layer[y0:y1, x0:x1], blob)
    # short soft streaks
    for _ in range(10):
        cx = rng2.uniform(0, W); cy = rng2.uniform(0, W)
        ang = rng2.uniform(0, math.pi)
        length = rng2.uniform(8, 26)
        for t in np.linspace(-0.5, 0.5, 14):
            px = int((cx + math.cos(ang) * length * t) % W)
            py = int((cy + math.sin(ang) * length * t) % W)
            amp = 0.35 * (1 - abs(t) * 1.7)
            if amp > 0:
                for dx in (-1, 0, 1):
                    for dy in (-1, 0, 1):
                        spot_layer[(py + dy) % W, (px + dx) % W] = max(spot_layer[(py + dy) % W, (px + dx) % W], amp * (1.0 if dx == 0 and dy == 0 else 0.4))
    spot_glow = tile_blur(spot_layer, 3)
    out = out + spot_glow[..., None] * cyan[None, None, :] * 0.45
    out = out * (1 - (spot_layer * 0.9)[..., None]) + white[None, None, :] * (spot_layer * 0.9)[..., None]

    out = np.clip(out, 0.0, 1.0)
    img = Image.fromarray((out * 255 + 0.5).astype(np.uint8), "RGB")
    img.save(OUT / "pool_caustic_seabed.png")

    # ------------------------------------------------------------------
    # 4. Export top-down water surface layers following the blueprint:
    #    Water_BaseColor.png (opaque base + blurred cell distortions)
    #    Water_Caustics_A.png / _B.png (transparent animated highlights)
    #    Water_SoftShimmer.png (optional low-contrast secondary layer)
    #    Water_RippleRing.png (local interaction ripple sprite)
    # ------------------------------------------------------------------
    Image.fromarray((base_surface * 255 + 0.5).astype(np.uint8), "RGB").save(OUT / "Water_BaseColor.png")

    def compose_rgba(lines, hots, glow_wide, glow_tight, strength=1.0):
        core = np.clip(lines * 1.0 + hots * 0.92, 0.0, 1.0)
        glow = np.clip(glow_wide * 0.55 + glow_tight * 0.65, 0.0, 1.0)
        a_glow = glow * 0.50 * strength
        alpha = np.clip(a_glow + core * strength, 0.0, 1.0)
        lc = cyan[None, None, :] * (1 - np.clip(lines, 0, 1)[..., None]) + pale[None, None, :] * np.clip(lines, 0, 1)[..., None]
        num = cyan[None, None, :] * a_glow[..., None] + lc * (core * strength)[..., None] + white[None, None, :] * (hots * 0.92 * strength)[..., None]
        rgb = num / np.maximum(alpha[..., None], 1e-5)
        rgba = np.zeros((W, W, 4), dtype=np.uint8)
        rgba[..., :3] = np.clip(rgb * 255 + 0.5, 0, 255).astype(np.uint8)
        rgba[..., 3] = np.clip(alpha * 255 + 0.5, 0, 255).astype(np.uint8)
        return Image.fromarray(rgba, "RGBA")

    # Layer A uses the primary network already computed for the seabed tile.
    layer_a = compose_rgba(line_bright, hot, glow2, glow1, strength=1.0)
    layer_a.save(OUT / "Water_Caustics_A.png")

    # Layer B: independent network with different cells/warp for cross-moving depth.
    b1, bh1, _ = network(6, 811, 0.044, 0.43, 0.31, 0.030)
    b2, bh2, _ = network(9, 977, 0.028, 0.12, 0.57, 0.024)
    gate_b1 = smoothstep(-0.35, 0.16, -gap_mod + 0.18 * np.sin(2 * math.pi * (xx * 2 + yy * 3) + 1.1))
    gate_b2 = smoothstep(-0.30, 0.20, gap_mod + 0.20 * np.sin(2 * math.pi * (xx * 3 - yy * 2) + 0.4))
    b_lines = np.clip(np.maximum(b1 * gate_b1 * 0.88, b2 * gate_b2 * 0.38) * (0.72 + 0.35 * bright_mod), 0.0, 1.0)
    b_hots = np.clip(np.maximum(bh1 * gate_b1 * 0.6, bh2 * gate_b2 * 0.35), 0.0, 1.0)
    b_glow_wide = tile_blur(np.clip(b_lines + b_hots * 0.7, 0, 1), 15)
    b_glow_tight = tile_blur(np.clip(b_lines + b_hots * 0.7, 0, 1), 4)
    layer_b = compose_rgba(b_lines, b_hots, b_glow_wide, b_glow_tight, strength=0.60)
    layer_b.save(OUT / "Water_Caustics_B.png")

    # Soft shimmer layer from blurred submerged cell pools.
    shim = tile_blur(np.exp(-(d1a / 0.50) ** 2) * (0.45 + 0.55 * cb), 22)
    shim = np.clip((shim - 0.25) * 1.7, 0.0, 1.0)
    rgba_s = np.zeros((W, W, 4), dtype=np.uint8)
    rgba_s[..., 0] = 110; rgba_s[..., 1] = 232; rgba_s[..., 2] = 238
    rgba_s[..., 3] = np.clip(shim * 0.30 * 255, 0, 255).astype(np.uint8)
    Image.fromarray(rgba_s, "RGBA").save(OUT / "Water_SoftShimmer.png")

    # Preview composite of the top-down surface layers.
    surface_preview = Image.fromarray((base_surface * 255 + 0.5).astype(np.uint8), "RGB").convert("RGBA")
    surface_preview = Image.alpha_composite(surface_preview, Image.fromarray(rgba_s, "RGBA"))
    surface_preview = Image.alpha_composite(surface_preview, layer_b)
    surface_preview = Image.alpha_composite(surface_preview, layer_a)
    surface_preview.convert("RGB").save(OUT / "Water_Surface_Preview.png")

    # Local ripple ring sprite (soft expanding ring, transparent center/outside).
    rw = 256
    yy_r, xx_r = np.mgrid[0:rw, 0:rw].astype(np.float32)
    dx_r = (xx_r - rw / 2 + 0.5) / (rw / 2)
    dy_r = (yy_r - rw / 2 + 0.5) / (rw / 2)
    rr = np.sqrt(dx_r * dx_r + dy_r * dy_r)
    ring = np.exp(-((rr - 0.72) / 0.075) ** 2) * 0.9 + np.exp(-((rr - 0.72) / 0.17) ** 2) * 0.28
    ring *= (rr < 0.99)
    rgba_r = np.zeros((rw, rw, 4), dtype=np.uint8)
    rgba_r[..., 0] = 214; rgba_r[..., 1] = 250; rgba_r[..., 2] = 255
    rgba_r[..., 3] = np.clip(np.clip(ring, 0, 1) * 235, 0, 255).astype(np.uint8)
    Image.fromarray(rgba_r, "RGBA").save(OUT / "Water_RippleRing.png")
    # preview downscale + reference crop side-by-side for comparison
    ref_path = Path("assets/references/pool_reference_final_crop.png")
    if ref_path.exists():
        ref = Image.open(ref_path).convert("RGB").resize((512, 512), Image.LANCZOS)
        prev = img.resize((512, 512), Image.LANCZOS)
        sheet = Image.new("RGB", (1024, 512))
        sheet.paste(ref, (0, 0)); sheet.paste(prev, (512, 0))
        sheet.save(OUT / "pool_caustic_compare.png")
    img.resize((512, 512), Image.LANCZOS).save(OUT / "pool_caustic_seabed_preview.png")
    print("saved", OUT / "pool_caustic_seabed.png")


if __name__ == "__main__":
    main()
