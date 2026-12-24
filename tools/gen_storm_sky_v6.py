#!/usr/bin/env python3
"""Generate StormSky V6 — a seamless six-face cinematic storm skybox at output resolution.

V6 keeps the V5 storm composition, palette and lighting direction (layered dark
slate-North-Atlantic ceiling, cumulonimbus masses/anvils ahead and around the
horizon, flattened storm base, low shelf wedge, restrained silver/warm light
break ahead) and upgrades the rendering pipeline:

  * the cloud field is evaluated directly at output resolution — default
    2048x2048, or --size 4096 — never upscaled from a lower compute size;
  * multiscale fBm detail: broad masses + mid billows + anisotropic strata
    (V5 core) plus restrained high-frequency edge wisps evaluated natively at
    the target resolution; fine octaves are kept low-amplitude and smooth
    (no pepper noise);
  * the six faces are sampled from one continuous 360-degree direction field
    using the standard cubemap mapping, then Up/Dn are rotated 90 deg CW/CCW
    to Roblox's SkyboxUp/SkyboxDn pole convention, so all cube edges and
    corners match in-engine;
  * base and flash sets share one geometry pass: lightning only changes
    intensity/light color, never cloud shape;
  * subtle deterministic triangular dither before 8-bit RGB quantization to
    kill gradient banding;
  * bounded-memory row-chunked evaluation so 4096x4096 stays practical.

Outputs (assets/sky_v6/):
  StormSkyV6_{Bk,Dn,Ft,Lf,Rt,Up}.png          base RGB at output resolution
  StormSkyV6Flash_{Bk,Dn,Ft,Lf,Rt,Up}.png     lightning-lit RGB, same geometry
  panorama_equirect.png                       360x180 equirectangular preview
  contact_sheet.png                           all faces (top base, bottom flash)
  seam_report.json                            numeric shared-edge/corner check
  manifest.json                               resolution, generator hash, files,
                                              asset IDs (read from
                                              _asset_ids_storm_sky_v6.json)

CLI:
  python tools/gen_storm_sky_v6.py                 # default 2048x2048
  python tools/gen_storm_sky_v6.py --size 4096     # 4096x4096
  python tools/gen_storm_sky_v6.py --manifest-only # refresh manifest/report/sheet
                                                   # from existing PNGs + asset IDs
"""
from __future__ import annotations

import argparse
import hashlib
import json
import os
import sys

import numpy as np
from PIL import Image

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
OUT = os.path.join(ROOT, "assets", "sky_v6")
ASSET_IDS_PATH = os.path.join(ROOT, "records", "asset_ids", "_asset_ids_storm_sky_v6.json")
SEED = 20261223
DEFAULT_SIZE = 2048
CHUNK_ROWS = 256

# Standard OpenGL/Roblox cubemap mapping: s (right) and t (down) in [-1, 1].
FACES = {
    "Rt": lambda s, t: (1.0, -t, -s),
    "Lf": lambda s, t: (-1.0, -t, s),
    "Up": lambda s, t: (s, 1.0, t),
    "Dn": lambda s, t: (s, -1.0, -t),
    "Bk": lambda s, t: (s, -t, 1.0),
    "Ft": lambda s, t: (-s, -t, -1.0),
}
ROBLOX_ORDER = ["Bk", "Dn", "Ft", "Lf", "Rt", "Up"]

# Roblox Sky applies its own pole convention on top of the standard cubemap
# face order: relative to raw OpenGL cube faces, SkyboxUp is rotated 90 deg CW
# and SkyboxDn 90 deg CCW (Roblox Staff "Custom Skyboxes 101"). Rendering in
# OpenGL direction space and rotating the two pole faces at export keeps every
# shared edge continuous in the engine.
def orient_for_roblox(face: str, arr: np.ndarray) -> np.ndarray:
    if face == "Up":
        return np.rot90(arr, k=-1)  # 90 deg clockwise
    if face == "Dn":
        return np.rot90(arr, k=1)   # 90 deg counter-clockwise
    return arr


class Noise3D:
    """Periodic 3D value-noise lattice (vectorised, seamless)."""

    def __init__(self, seed: int):
        self.rng = np.random.default_rng(seed)
        self._grids: dict[int, np.ndarray] = {}

    def grid(self, n: int) -> np.ndarray:
        g = self._grids.get(n)
        if g is None:
            # Flat 1-D lattice: one linear gather per corner is ~2.7x faster
            # than 3-array fancy indexing on Windows/NumPy.
            g = self.rng.random(n * n * n, dtype=np.float32)
            self._grids[n] = g
        return g

    def value(self, p: np.ndarray, n: int) -> np.ndarray:
        g = self.grid(n)
        x, y, z = p[..., 0], p[..., 1], p[..., 2]
        x0 = np.floor(x).astype(np.int32)
        y0 = np.floor(y).astype(np.int32)
        z0 = np.floor(z).astype(np.int32)
        fx = x - x0
        fy = y - y0
        fz = z - z0
        ux = fx * fx * fx * (fx * (fx * 6.0 - 15.0) + 10.0)
        uy = fy * fy * fy * (fy * (fy * 6.0 - 15.0) + 10.0)
        uz = fz * fz * fz * (fz * (fz * 6.0 - 15.0) + 10.0)
        xa = x0 % n
        ya = y0 % n
        za = z0 % n
        xb = (x0 + 1) % n
        yb = (y0 + 1) % n
        zb = (z0 + 1) % n
        nn = np.int32(n * n)
        i000 = (xa * n + ya) * n + za
        i100 = i000 + (xb - xa) * nn
        i010 = i000 + (yb - ya) * n
        i001 = i000 + (zb - za)
        i110 = i100 + (yb - ya) * n
        i101 = i100 + (zb - za)
        i011 = i010 + (zb - za)
        i111 = i110 + (zb - za)
        c000 = g[i000]
        c100 = g[i100]
        c010 = g[i010]
        c110 = g[i110]
        c001 = g[i001]
        c101 = g[i101]
        c011 = g[i011]
        c111 = g[i111]
        c00 = c000 + (c100 - c000) * ux
        c10 = c010 + (c110 - c010) * ux
        c01 = c001 + (c101 - c001) * ux
        c11 = c011 + (c111 - c011) * ux
        c0 = c00 + (c10 - c00) * uy
        c1 = c01 + (c11 - c01) * uy
        return c0 + (c1 - c0) * uz


NOISE = Noise3D(SEED)


def fbm(p: np.ndarray, base_n: int, octaves: int, lacunarity: float = 2.0,
        gain: float = 0.5, offset: tuple[float, float, float] = (0.0, 0.0, 0.0)) -> np.ndarray:
    total = np.zeros(p.shape[:-1], dtype=np.float32)
    amp = 1.0
    norm = 0.0
    freq = 1.0
    n = base_n
    off = np.array(offset, dtype=np.float32)
    for _ in range(octaves):
        total += amp * NOISE.value(p * freq + off, n)
        norm += amp
        amp *= gain
        freq *= lacunarity
        n = int(round(n * lacunarity))
    return total / max(norm, 1e-6)


def smoothstep(edge0: float, edge1: float, x: np.ndarray) -> np.ndarray:
    den = edge1 - edge0
    if abs(den) < 1e-9:
        den = 1e-6 if den >= 0 else -1e-6
    t = np.clip((x - edge0) / den, 0.0, 1.0)
    return t * t * (3.0 - 2.0 * t)


def wrap_angle(a: np.ndarray) -> np.ndarray:
    return (a + np.pi) % (2.0 * np.pi) - np.pi


def mix(a: np.ndarray, b: np.ndarray, t: np.ndarray) -> np.ndarray:
    return a * (1.0 - t)[..., None] + b * t[..., None]


def sky_field(d: np.ndarray) -> tuple[np.ndarray, np.ndarray]:
    """Returns (base_rgb, flash_rgb) in 0..1 for direction vectors d (...,3).

    V5 composition + palette, plus restrained high-frequency wisp detail that
    is evaluated at the output resolution. Flash shares the exact same
    geometry and only changes luminance / light mix.
    """
    d = d / np.maximum(np.linalg.norm(d, axis=-1, keepdims=True), 1e-6)
    x, y, z = d[..., 0], d[..., 1], d[..., 2]
    elev_deg = np.degrees(np.arcsin(np.clip(y, -1.0, 1.0)))
    # azimuth 0 at -Z (ship exit / forward view), +/-pi at +Z (behind)
    az = np.arctan2(x, -z)

    # --- V5 core field (broad masses, billows, strata, domain warp) --------
    warp = np.stack([
        fbm(d * 1.2 + 11.0, 4, 2, offset=(1.1, 3.7, 2.2)),
        fbm(d * 1.2 + 23.0, 4, 2, offset=(5.4, 0.6, 4.8)),
        fbm(d * 1.2 + 37.0, 4, 2, offset=(2.5, 6.3, 1.4)),
    ], axis=-1) - 0.5
    dw = d + warp * 0.55

    n_big = fbm(dw * 1.45 + 0.0, 4, 3, offset=(1.0, 2.0, 3.0))
    n_mid = fbm(dw * 3.00 + 7.0, 8, 3, offset=(4.0, 6.0, 1.0))
    n_fine = fbm(dw * 6.20 + 19.0, 16, 2, offset=(3.0, 1.0, 8.0))
    strata_p = np.stack([dw[..., 0] * 1.7, dw[..., 1] * 6.8, dw[..., 2] * 1.7], axis=-1)
    strata = fbm(strata_p + 31.0, 8, 3, offset=(2.0, 5.0, 7.0))
    n_big = np.clip((n_big - 0.5) * 1.9 + 0.5, 0.0, 1.0)
    n_mid = np.clip((n_mid - 0.5) * 1.7 + 0.5, 0.0, 1.0)
    n_fine = np.clip((n_fine - 0.5) * 1.4 + 0.5, 0.0, 1.0)
    strata = np.clip((strata - 0.5) * 1.8 + 0.5, 0.0, 1.0)

    # --- V6 multiscale edge wisps (evaluated at output resolution) ---------
    # 14x angular frequency, 3 low-gain octaves: ~4 deg / ~2 deg / ~1 deg
    # features. Cubic value noise keeps gradients smooth; amplitude stays
    # restrained so there is no single-pixel pepper noise at 2048 or 4096.
    wisp_p = dw * 14.0
    n_wisp = fbm(wisp_p + 43.0, 32, 3, lacunarity=2.0, gain=0.46,
                 offset=(6.1, 2.3, 9.4))
    n_wisp = np.clip((n_wisp - 0.5) * 1.45 + 0.5, 0.0, 1.0)
    wisp_ridge = 1.0 - np.abs(n_wisp * 2.0 - 1.0)
    wisp_edge = smoothstep(0.42, 0.96, wisp_ridge)
    wisp_mask = smoothstep(-6.0, 12.0, elev_deg)

    def lobe(az_target: float, elev_target: float, az_sigma: float, elev_sigma: float) -> np.ndarray:
        da = wrap_angle(az - az_target) / az_sigma
        de = (elev_deg - elev_target) / elev_sigma
        return np.exp(-0.5 * (da * da + de * de))

    # --- Storm anatomy (identical V5 layout) -------------------------------
    tower_main = lobe(-0.24, 18.0, 0.50, 15.5)
    tower_right = lobe(0.86, 16.0, 0.42, 12.5)
    tower_left = lobe(-1.25, 20.0, 0.48, 13.0)
    tower_back_a = lobe(2.35, 19.0, 0.55, 14.0)
    tower_back_b = lobe(-2.55, 17.0, 0.52, 13.0)
    towers = tower_main + 0.72 * tower_right + 0.55 * tower_left + 0.78 * tower_back_a + 0.66 * tower_back_b
    anvil_main = lobe(0.16, 33.0, 0.95, 7.8) + 0.55 * lobe(-0.55, 31.0, 0.62, 6.6)
    anvil_back = lobe(2.85, 31.0, 0.80, 7.2) + 0.45 * lobe(-2.85, 33.0, 0.7, 6.8)
    anvis = anvil_main + 0.7 * anvil_back
    base_band = np.exp(-((elev_deg - 4.5) / 6.2) ** 2) * (0.74 + 0.26 * lobe(0.0, 4.0, 1.25, 90.0))
    shelf = lobe(0.05, 6.0, 0.95, 3.6) + 0.55 * lobe(2.25, 6.5, 0.75, 3.4)
    light_break = lobe(0.14, 10.8, 0.44, 5.4)
    mammatus = lobe(-0.82, 26.5, 0.32, 3.8)

    # --- Cloud density -----------------------------------------------------
    shape = n_big * 0.54 + n_mid * 0.28 + strata * 0.18
    density = (
        shape * 0.95
        + towers * 0.16
        + anvis * 0.14
        + base_band * 0.22
        + shelf * 0.18
        - light_break * 0.85
        + (n_wisp - 0.5) * 0.045 * wisp_mask
    )
    pouch = 0.5 + 0.5 * np.cos((np.degrees(az) * 1.15 + np.degrees(elev_deg) * 0.55) * 3.1)
    density -= mammatus * (0.14 + 0.18 * pouch)

    deck = smoothstep(0.0, 14.0, elev_deg)
    alpha = np.clip(0.42 + 0.50 * smoothstep(0.30, 0.78, density) + 0.38 * deck, 0.0, 1.0)

    # --- Palette (V5 low-saturation storm greys) ---------------------------
    def c(r: int, g: int, b: int) -> np.ndarray:
        return np.array([r, g, b], dtype=np.float32) / 255.0

    deep = c(24, 29, 37)
    shadow = c(38, 46, 56)
    mid = c(62, 73, 86)
    slate = c(94, 106, 120)
    lit = c(132, 142, 154)
    silver = c(182, 188, 196)
    warm = c(212, 202, 184)
    haze_low = c(88, 98, 110)
    sky_top = c(44, 53, 66)
    sky_mid = c(76, 87, 100)
    sky_horizon = c(132, 140, 149)

    e01 = np.clip((elev_deg + 6.0) / 96.0, 0.0, 1.0)
    sky_bg = mix(sky_horizon[None, :], sky_mid[None, :], smoothstep(0.0, 0.32, e01))
    sky_bg = mix(sky_bg, sky_top[None, :], smoothstep(0.38, 1.0, e01))

    # --- Cloud shading -----------------------------------------------------
    tone = np.clip(
        0.50
        + 0.72 * (n_big - 0.5)
        + 0.62 * (strata - 0.5)
        + 0.26 * (n_mid - 0.5)
        + 0.10 * (tower_main + anvil_main * 0.8 - 0.4 * tower_right)
        + 0.16 * (n_wisp - 0.5) * wisp_mask,
        0.0,
        1.0,
    )
    body = mix(shadow[None, :], deep[None, :], smoothstep(0.42, 0.05, tone))
    body = mix(body, mid[None, :], smoothstep(0.42, 0.76, tone))
    body = mix(body, slate[None, :], smoothstep(0.72, 0.95, tone))

    # Soft silver crowns on tower/anvil shoulders + gentle upper ceiling lift,
    # plus restrained filament highlights on cloud edges.
    crown = smoothstep(0.62, 0.95, tone * 0.65 + n_fine * 0.35)
    crown_lift = np.clip(
        crown * (0.22 + 0.34 * towers + 0.30 * anvis + 0.18 * smoothstep(12.0, 58.0, elev_deg)),
        0.0,
        1.0,
    )
    body = mix(body, lit[None, :], crown_lift * 0.52)
    wisp_lift = np.clip(
        wisp_edge * wisp_mask * (0.06 + 0.16 * towers + 0.14 * anvis + 0.10 * shelf + 0.12 * light_break),
        0.0,
        1.0,
    )
    body = mix(body, silver[None, :], wisp_lift * 0.24)

    # Flat heavy storm base near the horizon (darker, compressed).
    body = mix(body, shadow[None, :], base_band * 0.46)

    # Diffused light break: soft silver/warm glow filtering through the deck.
    glow = np.clip(light_break * (0.68 + 0.32 * smoothstep(0.45, 0.20, n_big)), 0.0, 1.0)
    body = mix(body, warm[None, :], glow * 0.56)
    body = mix(body, silver[None, :], glow * 0.46 * smoothstep(0.35, 0.80, n_mid))
    sky_bg = mix(sky_bg, warm[None, :], glow * 0.55)

    # Horizon haze: layers lose contrast into slate haze near the horizon.
    haze_amt = np.clip(np.exp(-np.clip(elev_deg, -10.0, 90.0) / 8.5) * 0.74, 0.0, 0.80)
    body = mix(body, haze_low[None, :], haze_amt)
    sky_bg = mix(sky_bg, haze_low[None, :], haze_amt * 0.70)

    # Light break reveals the paler sky behind the deck, horizon softens.
    alpha = alpha * (1.0 - 0.86 * smoothstep(0.08, 0.80, light_break))
    rgb = mix(sky_bg, body, alpha)

    # Below the horizon: smooth dark cloud underside fading out gradually from
    # the hazy horizon (no hard horizontal line in the cubemap).
    below = smoothstep(1.0, -32.0, elev_deg)
    under = mix(deep[None, :], shadow[None, :], np.full_like(below, 0.35))
    under = mix(under, haze_low[None, :], np.clip(haze_amt * 0.42, 0.0, 1.0))
    rgb = mix(rgb, under, below * 0.95)

    rgb = np.clip(rgb, 0.0, 1.0)

    # Lightning-lit variant: identical geometry, pale neutral silver lift.
    lift = np.clip(alpha * 0.70 + 0.14, 0.0, 1.0)
    flash_col = np.array([214, 220, 226], dtype=np.float32) / 255.0
    flash = mix(rgb, flash_col[None, :], lift * 0.34)
    flash = np.clip(flash * 1.07 + 0.012, 0.0, 1.0)
    return rgb, flash


def face_directions_rows(face: str, size: int, y0: int, y1: int) -> np.ndarray:
    """Cube directions for rows [y0, y1) of a face at output resolution."""
    u = (np.arange(size, dtype=np.float32) + 0.5) / size
    v = (np.arange(y0, y1, dtype=np.float32) + 0.5) / size
    uu, vv = np.meshgrid(u, v)
    s = uu * 2.0 - 1.0
    t = vv * 2.0 - 1.0
    dx, dy, dz = FACES[face](s, t)
    ones = np.ones_like(s)
    dx = np.where(np.isscalar(dx), dx * ones, dx)
    dy = np.where(np.isscalar(dy), dy * ones, dy)
    dz = np.where(np.isscalar(dz), dz * ones, dz)
    return np.stack([dx, dy, dz], axis=-1).astype(np.float32)


def dither_face_rng(face: str, kind: int) -> np.random.Generator:
    """Deterministic per-face dither stream (kind 0=base, 1=flash; shared per row block)."""
    tag = sum((i + 1) * ord(ch) for i, ch in enumerate(face))
    return np.random.default_rng(SEED + 7919 * tag + 104729 * kind)


def quantize_dither(rgb: np.ndarray, rng: np.random.Generator) -> np.ndarray:
    """Subtle triangular dither (+/- ~0.5 LSB) before 8-bit RGB quantization."""
    shape = rgb.shape
    dither = (rng.random(shape, dtype=np.float32) - rng.random(shape, dtype=np.float32)) * (0.5 / 255.0)
    q = np.floor(np.clip(rgb + dither, 0.0, 1.0) * 255.0 + 0.5)
    return np.clip(q, 0.0, 255.0).astype(np.uint8)


def render_face(face: str, size: int) -> tuple[np.ndarray, np.ndarray]:
    """Render one face at full output resolution in bounded-memory row chunks.

    The same dither field is applied to base and flash so their pixel-level
    geometry stays aligned.
    """
    base_u8 = np.empty((size, size, 3), dtype=np.uint8)
    flash_u8 = np.empty((size, size, 3), dtype=np.uint8)
    rng = dither_face_rng(face, 0)
    for y0 in range(0, size, CHUNK_ROWS):
        y1 = min(size, y0 + CHUNK_ROWS)
        d = face_directions_rows(face, size, y0, y1)
        base, flash = sky_field(d)
        dither = (rng.random(base.shape, dtype=np.float32) - rng.random(base.shape, dtype=np.float32)) * (0.5 / 255.0)
        for src, dst in ((base, base_u8), (flash, flash_u8)):
            q = np.floor(np.clip(src + dither, 0.0, 1.0) * 255.0 + 0.5)
            dst[y0:y1] = np.clip(q, 0.0, 255.0).astype(np.uint8)
    return base_u8, flash_u8


def render_panorama(w: int = 2048, h: int = 1024, chunk_rows: int = 128) -> np.ndarray:
    lon = (np.arange(w, dtype=np.float32) + 0.5) / w * 2.0 * np.pi - np.pi
    out = np.empty((h, w, 3), dtype=np.uint8)
    rng = np.random.default_rng(SEED + 31337)
    for y0 in range(0, h, chunk_rows):
        y1 = min(h, y0 + chunk_rows)
        lat = (0.5 - (np.arange(y0, y1, dtype=np.float32) + 0.5) / h) * np.pi
        ll, bb = np.meshgrid(lon, lat)
        d = np.stack([np.cos(bb) * np.sin(ll), np.sin(bb), -np.cos(bb) * np.cos(ll)], axis=-1).astype(np.float32)
        base, _ = sky_field(d)
        out[y0:y1] = quantize_dither(base, rng)
    return out


def edge_line(img: np.ndarray, side: str) -> np.ndarray:
    if side == "L":
        return img[:, 0, :]
    if side == "R":
        return img[:, -1, :]
    if side == "T":
        return img[0, :, :]
    return img[-1, :, :]


# Verified shared-edge adjacencies for the exported Roblox-oriented faces
# (OpenGL side faces; Up rotated 90 deg CW; Dn rotated 90 deg CCW).
EDGE_CHECKS = [
    ("Rt", "R", "Ft", "L", False),
    ("Rt", "L", "Bk", "R", False),
    ("Lf", "L", "Ft", "R", False),
    ("Lf", "R", "Bk", "L", False),
    ("Bk", "T", "Up", "L", False),
    ("Ft", "T", "Up", "R", True),
    ("Lf", "T", "Up", "T", True),
    ("Rt", "T", "Up", "B", False),
    ("Bk", "B", "Dn", "L", True),
    ("Ft", "B", "Dn", "R", False),
    ("Rt", "B", "Dn", "T", False),
    ("Lf", "B", "Dn", "B", True),
]


def corner_pixels(face: str, cx: int, cy: int, cz: int, size: int) -> tuple[int, int]:
    """(row, col) of the corner pixel on an incident face for cube corner (cx,cy,cz)."""
    if face == "Rt":
        s, t = -cz, -cy
    elif face == "Lf":
        s, t = cz, -cy
    elif face == "Up":
        s, t = -cz, cx
    elif face == "Dn":
        s, t = -cz, -cx
    elif face == "Bk":
        s, t = cx, -cy
    else:  # Ft
        s, t = -cx, -cy
    col = 0 if s < 0 else size - 1
    row = 0 if t < 0 else size - 1
    return row, col


def seam_report(size: int, imgs: dict[str, np.ndarray]) -> dict:
    worst = 0.0
    pairs = []
    imgsf = {f: imgs[f].astype(np.float32) / 255.0 for f in ROBLOX_ORDER}
    for a, sa, b, sb, transpose in EDGE_CHECKS:
        ea = edge_line(imgsf[a], sa)
        eb = edge_line(imgsf[b], sb)
        if transpose:
            eb = eb[::-1]
        n = ea.shape[0]
        k0, k1 = int(n * 0.02), int(n * 0.98)
        diff = float(np.max(np.abs(ea[k0:k1] - eb[k0:k1])))
        worst = max(worst, diff)
        pairs.append({"a": a, "side": sa, "b": b, "side": sb,
                      "transpose": transpose, "maxDiff": round(diff, 5)})

    corners = []
    worst_corner = 0.0
    incident = {
        (1, 1, 1): ["Rt", "Up", "Bk"],
        (1, 1, -1): ["Rt", "Up", "Ft"],
        (1, -1, 1): ["Rt", "Dn", "Bk"],
        (1, -1, -1): ["Rt", "Dn", "Ft"],
        (-1, 1, 1): ["Lf", "Up", "Bk"],
        (-1, 1, -1): ["Lf", "Up", "Ft"],
        (-1, -1, 1): ["Lf", "Dn", "Bk"],
        (-1, -1, -1): ["Lf", "Dn", "Ft"],
    }
    for (cx, cy, cz), faces in incident.items():
        vals = {}
        for f in faces:
            row, col = corner_pixels(f, cx, cy, cz, size)
            vals[f] = imgsf[f][row, col, :]
        stack = np.stack([vals[f] for f in faces], axis=0)
        spread = float(np.max(np.max(stack, axis=0) - np.min(stack, axis=0)))
        worst_corner = max(worst_corner, spread)
        corners.append({"corner": [cx, cy, cz], "faces": faces,
                        "maxChannelSpread": round(spread, 5)})
    return {
        "size": size,
        "worstEdgeDiff": round(worst, 5),
        "worstCornerSpread": round(worst_corner, 5),
        "edges": pairs,
        "corners": corners,
    }


def contact_sheet(images: dict[str, Image.Image], out_path: str) -> None:
    cell = 512
    sheet = Image.new("RGB", (6 * cell, 2 * cell), (10, 12, 15))
    for i, name in enumerate(ROBLOX_ORDER):
        base = images[name].resize((cell, cell), Image.LANCZOS)
        flash = images[name + "_flash"].resize((cell, cell), Image.LANCZOS)
        sheet.paste(base, (i * cell, 0))
        sheet.paste(flash, (i * cell, cell))
    sheet.save(out_path)


def render_face_job(job: tuple) -> tuple:
    """Worker: render one face at output resolution and write base+flash PNGs."""
    face, size, out_dir = job
    base_arr, flash_arr = render_face(face, size)
    base_arr = orient_for_roblox(face, base_arr)
    flash_arr = orient_for_roblox(face, flash_arr)
    Image.fromarray(base_arr, "RGB").save(os.path.join(out_dir, f"StormSkyV6_{face}.png"))
    Image.fromarray(flash_arr, "RGB").save(os.path.join(out_dir, f"StormSkyV6Flash_{face}.png"))
    return ("face", face)


def render_pano_job(job: tuple) -> tuple:
    w, h, out_dir = job
    Image.fromarray(render_panorama(w, h), "RGB").save(os.path.join(out_dir, "panorama_equirect.png"))
    return ("pano", "panorama_equirect.png")


def rel(path: str) -> str:
    return os.path.relpath(path, ROOT).replace("\\", "/")


def generator_hash() -> str:
    with open(os.path.abspath(__file__), "rb") as f:
        return hashlib.sha256(f.read()).hexdigest()


def load_asset_ids() -> dict:
    if not os.path.isfile(ASSET_IDS_PATH):
        return {}
    try:
        with open(ASSET_IDS_PATH, "r", encoding="utf-8") as f:
            data = json.load(f)
        return data if isinstance(data, dict) else {}
    except Exception:
        return {}


def resolve_asset_id(ids: dict, group: str, face: str):
    entry = ids.get(group, {}).get(face) if isinstance(ids.get(group), dict) else None
    if isinstance(entry, dict):
        aid = entry.get("assetId")
    elif isinstance(entry, (int, str)):
        aid = entry
    else:
        aid = None
    if isinstance(aid, str):
        aid = aid.replace("rbxassetid://", "").strip()
        if not aid.isdigit():
            return None
        return int(aid)
    if isinstance(aid, int) and aid > 0:
        return aid
    return None


def build_manifest(size: int, out_dir: str, ids: dict) -> dict:
    base_files = {f: rel(os.path.join(out_dir, f"StormSkyV6_{f}.png")) for f in ROBLOX_ORDER}
    flash_files = {f: rel(os.path.join(out_dir, f"StormSkyV6Flash_{f}.png")) for f in ROBLOX_ORDER}
    base_entries = {}
    flash_entries = {}
    for f in ROBLOX_ORDER:
        base_entries[f] = {
            "file": base_files[f],
            "displayName": f"TempestTide_StormSkyV6_{f}",
            "assetId": resolve_asset_id(ids, "base", f),
            "rbxAssetId": (f"rbxassetid://{resolve_asset_id(ids, 'base', f)}"
                           if resolve_asset_id(ids, "base", f) else None),
        }
        flash_entries[f] = {
            "file": flash_files[f],
            "displayName": f"TempestTide_StormSkyV6Flash_{f}",
            "assetId": resolve_asset_id(ids, "flash", f),
            "rbxAssetId": (f"rbxassetid://{resolve_asset_id(ids, 'flash', f)}"
                           if resolve_asset_id(ids, "flash", f) else None),
        }
    pending = any(e["assetId"] is None for e in list(base_entries.values()) + list(flash_entries.values()))
    manifest = {
        "generator": "tools/gen_storm_sky_v6.py",
        "generatorSha256": generator_hash(),
        "seed": SEED,
        "resolution": {"width": size, "height": size},
        "faceOrder": ROBLOX_ORDER,
        "files": {"base": base_files, "flash": flash_files},
        "assets": {"base": base_entries, "flash": flash_entries},
        "assetIds": {
            "base": {f: base_entries[f]["assetId"] for f in ROBLOX_ORDER},
            "flash": {f: flash_entries[f]["assetId"] for f in ROBLOX_ORDER},
        },
        "uploadStatus": "pending" if pending else "uploaded",
        "assetIdSource": rel(ASSET_IDS_PATH),
        "contactSheet": rel(os.path.join(out_dir, "contact_sheet.png")),
        "seamReport": rel(os.path.join(out_dir, "seam_report.json")),
        "panorama": rel(os.path.join(out_dir, "panorama_equirect.png")),
    }
    return manifest


def refresh_from_existing(size: int, out_dir: str) -> int:
    """Rebuild seam report, contact sheet and manifest from existing PNGs."""
    arrays: dict[str, np.ndarray] = {}
    images: dict[str, Image.Image] = {}
    missing = []
    for face in ROBLOX_ORDER:
        for prefix, key in ((f"StormSkyV6_{face}.png", face),
                            (f"StormSkyV6Flash_{face}.png", face + "_flash")):
            p = os.path.join(out_dir, prefix)
            if not os.path.isfile(p):
                missing.append(rel(p))
                continue
            img = Image.open(p).convert("RGB")
            images[key] = img
            arrays[key] = np.asarray(img)
    if missing:
        print("missing PNGs:", ", ".join(missing), file=sys.stderr)
        return 1
    contact_sheet(images, os.path.join(out_dir, "contact_sheet.png"))
    rep = seam_report(size, {f: arrays[f] for f in ROBLOX_ORDER})
    with open(os.path.join(out_dir, "seam_report.json"), "w", encoding="utf-8") as f:
        json.dump(rep, f, indent=2)
    manifest = build_manifest(size, out_dir, load_asset_ids())
    with open(os.path.join(out_dir, "manifest.json"), "w", encoding="utf-8") as f:
        json.dump(manifest, f, indent=2)
    print("manifest refreshed; worst edge diff:", rep["worstEdgeDiff"],
          "worst corner spread:", rep["worstCornerSpread"], flush=True)
    return 0


def main() -> int:
    parser = argparse.ArgumentParser(description="Generate StormSky V6 cubemap faces at output resolution.")
    parser.add_argument("--size", type=int, default=DEFAULT_SIZE,
                        help="Output face resolution (default 2048; e.g. 4096).")
    parser.add_argument("--out", default=OUT, help="Output directory (default assets/sky_v6).")
    parser.add_argument("--manifest-only", action="store_true",
                        help="Refresh contact sheet, seam report and manifest from existing PNGs.")
    parser.add_argument("--no-panorama", action="store_true", help="Skip equirectangular preview.")
    parser.add_argument("--workers", type=int, default=0,
                        help="Parallel render workers (default auto: up to 6 faces in parallel).")
    args = parser.parse_args()
    size = int(args.size)
    if size < 256 or size > 4096 or size % 16 != 0:
        print("--size must be 256..4096 and a multiple of 16", file=sys.stderr)
        return 2
    out_dir = os.path.abspath(args.out)
    if args.manifest_only:
        return refresh_from_existing(size, out_dir)

    os.makedirs(out_dir, exist_ok=True)
    workers = int(args.workers)
    if workers <= 0:
        workers = min(6, os.cpu_count() or 1) if size <= 2048 else min(4, os.cpu_count() or 1)
    workers = max(1, min(workers, 7))

    jobs = [("face", face, size, out_dir) for face in ROBLOX_ORDER]
    pano_path = os.path.join(out_dir, "panorama_equirect.png")
    if not args.no_panorama:
        jobs.append(("face", "__pano__", size, out_dir))

    if workers > 1:
        from concurrent.futures import ProcessPoolExecutor, as_completed
        with ProcessPoolExecutor(max_workers=workers) as pool:
            futures = []
            for job in jobs:
                if job[1] == "__pano__":
                    fut = pool.submit(render_pano_job, (2048, 1024, out_dir))
                else:
                    fut = pool.submit(render_face_job, (job[1], job[2], job[3]))
                futures.append(fut)
            for fut in as_completed(futures):
                kind, name = fut.result()
                print("rendered", name, size if kind == "face" else "panorama", flush=True)
    else:
        for face in ROBLOX_ORDER:
            render_face_job((face, size, out_dir))
            print("rendered", face, size, "x", size, flush=True)
        if not args.no_panorama:
            render_pano_job((2048, 1024, out_dir))
            print("panorama_equirect.png", flush=True)

    images: dict[str, Image.Image] = {}
    base_arrays: dict[str, np.ndarray] = {}
    for face in ROBLOX_ORDER:
        base_img = Image.open(os.path.join(out_dir, f"StormSkyV6_{face}.png")).convert("RGB")
        flash_img = Image.open(os.path.join(out_dir, f"StormSkyV6Flash_{face}.png")).convert("RGB")
        images[face] = base_img
        images[face + "_flash"] = flash_img
        base_arrays[face] = np.asarray(base_img)

    contact_sheet(images, os.path.join(out_dir, "contact_sheet.png"))
    rep = seam_report(size, base_arrays)
    with open(os.path.join(out_dir, "seam_report.json"), "w", encoding="utf-8") as f:
        json.dump(rep, f, indent=2)

    manifest = build_manifest(size, out_dir, load_asset_ids())
    with open(os.path.join(out_dir, "manifest.json"), "w", encoding="utf-8") as f:
        json.dump(manifest, f, indent=2)
    print("worst edge diff:", rep["worstEdgeDiff"],
          "worst corner spread:", rep["worstCornerSpread"], flush=True)
    print("manifest:", rel(os.path.join(out_dir, "manifest.json")), flush=True)
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
