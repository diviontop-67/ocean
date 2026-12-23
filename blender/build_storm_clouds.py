#!/usr/bin/env python3
"""Procedural storm-cloud builder for Roblox (Blender 5.3 headless).

Builds five sculpted cloud modules from ico-ellipsoid clusters, voxel-remeshes
them into single closed shells, smooths, applies multi-scale 3D noise, fits
them to the design bounds, decimates under Roblox's 20k triangle limit, box-UV
maps them, assigns one embedded 1024px storm albedo texture and exports GLB
(plus optional FBX). Also renders per-asset and assembled previews.

Run from the project root:
  blender --background --factory-startup --python blender/build_storm_clouds.py
  blender --background --factory-startup --python blender/build_storm_clouds.py -- --skip-render
  python blender/build_storm_clouds.py --only-texture

Units:
  Design sizes are in Roblox studs. 1 stud = 1/3.5 m, so Blender geometry is
  exported at studs / 3.5. Scale the imported MeshParts by 3.5 in Studio to get
  the design stud dimensions.

Axes (Blender, Z up):
  +X = screen right, +Y = away from camera (depth), +Z = up.
  After glTF Y-up conversion this matches a Roblox camera at the origin looking
  toward -Z (+X right, +Y up, -Z depth); Blender +Y -> Roblox -Z.
"""

from __future__ import annotations

import argparse
import math
import struct
import sys
import time
import zlib
from pathlib import Path

import numpy as np

try:  # Allows texture-only generation with system Python (no bpy needed).
    import bpy
    import bmesh
    from mathutils import Vector, Matrix, Euler

    IN_BLENDER = True
except ImportError:  # pragma: no cover - texture tooling only
    bpy = None
    bmesh = None
    Vector = Matrix = Euler = None
    IN_BLENDER = False

ROOT = Path(__file__).resolve().parent.parent
MODEL_DIR = ROOT / "assets" / "models"
ALBEDO_DIR = ROOT / "assets" / "storm_grey"
ALBEDO_PATH = ALBEDO_DIR / "StormCloud_Albedo.png"
STUDS_PER_METER = 3.5
METER_PER_STUD = 1.0 / STUDS_PER_METER
TEXTURE_SIZE = 1024

# Render / assembly settings (Roblox studs, camera at origin looking -Z).
PREVIEW_ASSEMBLY = [
    # (module, (X, Y_up, Z_depth), yaw_deg, scale)
    ("StormBase", (0.0, 130.0, -320.0), 0.0, 1.0),
    ("StormTower", (-20.0, 132.0, -318.0), 0.0, 1.0),
    ("StormAnvil", (5.0, 222.0, -325.0), 0.0, 1.0),
    ("StormBillows", (-95.0, 232.0, -268.0), 8.0, 1.0),
    ("StormBillows", (98.0, 222.0, -284.0), 188.0, 0.80),
    ("StormMammatus", (-142.0, 131.0, -252.0), 12.0, 1.0),
    ("StormMammatus", (126.0, 128.0, -263.0), 196.0, 0.92),
]

# ---------------------------------------------------------------------------
# Small math helpers
# ---------------------------------------------------------------------------


def smoothstep(edge0, edge1, x):
    t = np.clip((x - edge0) / (edge1 - edge0), 0.0, 1.0)
    return t * t * (3.0 - 2.0 * t)


def srgb_to_linear(rgb):
    c = np.asarray(rgb, dtype=np.float64) / 255.0
    return np.where(c <= 0.04045, c / 12.92, ((c + 0.055) / 1.055) ** 2.4)


# ---------------------------------------------------------------------------
# Texture generation (pure numpy + stdlib PNG; seamless, opaque 1024x1024)
# ---------------------------------------------------------------------------


def write_png_rgb(path: Path, rgb: np.ndarray) -> None:
    """Write an HxWx3 uint8 array as an opaque 8-bit RGB PNG."""
    rgb = np.ascontiguousarray(rgb, dtype=np.uint8)
    h, w, _ = rgb.shape
    raw = b"".join(b"\x00" + rgb[y].tobytes() for y in range(h))

    def chunk(tag: bytes, data: bytes) -> bytes:
        return (
            struct.pack(">I", len(data))
            + tag
            + data
            + struct.pack(">I", zlib.crc32(tag + data) & 0xFFFFFFFF)
        )

    png = (
        b"\x89PNG\r\n\x1a\n"
        + chunk(b"IHDR", struct.pack(">IIBBBBB", w, h, 8, 2, 0, 0, 0))
        + chunk(b"IDAT", zlib.compress(raw, 7))
        + chunk(b"IEND", b"")
    )
    path.parent.mkdir(parents=True, exist_ok=True)
    path.write_bytes(png)


def _pnoise(size: int, cells: int, seed: int) -> np.ndarray:
    """Seamlessly tiling value noise on a `cells` x `cells` periodic grid."""
    rng = np.random.default_rng(seed)
    grid = rng.random((cells, cells), dtype=np.float32)
    coords = (np.arange(size, dtype=np.float32) + 0.5) / size * cells
    x = coords[None, :]
    y = coords[:, None]
    ix = np.floor(x).astype(np.int32)
    iy = np.floor(y).astype(np.int32)
    fx = x - ix
    fy = y - iy
    ux = fx * fx * (3.0 - 2.0 * fx)
    uy = fy * fy * (3.0 - 2.0 * fy)
    x0 = ix % cells
    x1 = (ix + 1) % cells
    y0 = iy % cells
    y1 = (iy + 1) % cells
    v00 = grid[y0, x0]
    v10 = grid[y0, x1]
    v01 = grid[y1, x0]
    v11 = grid[y1, x1]
    top = v00 + (v10 - v00) * ux
    bot = v01 + (v11 - v01) * ux
    return top + (bot - top) * uy


def _pfbm(size: int, base_cells: int, octaves: int, seed: int, gain: float = 0.5) -> np.ndarray:
    out = np.zeros((size, size), dtype=np.float32)
    amp = 1.0
    norm = 0.0
    cells = base_cells
    for o in range(octaves):
        out += amp * _pnoise(size, cells, seed + o * 101)
        norm += amp
        amp *= gain
        cells *= 2
    return out / norm


def _pworley(size: int, cells: int, seed: int, warp_x=None, warp_y=None, warp_amount=0.55):
    """Seamless tiling Worley F1/F2 distances (in cell units)."""
    rng = np.random.default_rng(seed)
    # Local feature point per cell in [0,1); neighbor offsets supply cell index.
    px = rng.random((cells, cells), dtype=np.float32)
    py = rng.random((cells, cells), dtype=np.float32)
    coords = (np.arange(size, dtype=np.float32) + 0.5) / size * cells
    xc = np.broadcast_to(coords[None, :], (size, size)).copy()
    yc = np.broadcast_to(coords[:, None], (size, size)).copy()
    if warp_x is not None:
        xc += warp_x * warp_amount
        yc += warp_y * warp_amount
    ix = np.floor(xc).astype(np.int32)
    iy = np.floor(yc).astype(np.int32)
    fx = (xc - ix).astype(np.float32)
    fy = (yc - iy).astype(np.float32)
    f1 = np.full((size, size), 1e9, dtype=np.float32)
    f2 = np.full((size, size), 1e9, dtype=np.float32)
    for dj in (-1, 0, 1):
        cy = (iy + dj) % cells
        for di in (-1, 0, 1):
            cx = (ix + di) % cells
            dx = (di + px[cy, cx]) - fx
            dy = (dj + py[cy, cx]) - fy
            dist = np.sqrt(dx * dx + dy * dy)
            new_f1 = np.minimum(f1, dist)
            f2 = np.minimum(f2, np.maximum(f1, dist))
            f1 = new_f1
    return f1, f2


def generate_albedo(out_path: Path = ALBEDO_PATH, size: int = TEXTURE_SIZE) -> Path:
    """Generate the seamless StormCloud_Albedo.png (opaque, RGB, 1024x1024).

    Palette: deep navy/charcoal cavities (#111D30..#1C2B40), slate-blue body,
    cold silver-blue lit billows (#91A9BE..#C2D2DF).
    """
    t0 = time.time()
    seed = 20261221
    # Multi-octave seamless fBm stack: broad masses -> mid billows -> soft grain.
    low = _pfbm(size, 2, 4, seed + 31, gain=0.55)
    mid = _pfbm(size, 4, 4, seed + 32, gain=0.52)
    coarse = _pfbm(size, 9, 3, seed + 33, gain=0.50)
    fine = _pfbm(size, 26, 2, seed + 34, gain=0.50)
    micro = _pfbm(size, 64, 1, seed + 35, gain=0.50)

    field = 0.48 * low + 0.32 * mid + 0.20 * coarse
    fn = (field - field.mean()) / (field.std() + 1e-6)

    # Baked relief shading from the same smooth cloud height field.
    h = 0.46 * low + 0.30 * mid + 0.17 * coarse + 0.07 * fine
    hn = (h - h.mean()) / (h.std() + 1e-6)
    gx = (np.roll(hn, -1, axis=1) - np.roll(hn, 1, axis=1)) * 0.5
    gy = (np.roll(hn, -1, axis=0) - np.roll(hn, 1, axis=0)) * 0.5
    slope = 0.85
    nx = -gx * slope
    ny = -gy * slope
    inv = 1.0 / np.sqrt(nx * nx + ny * ny + 1.0)
    lx, ly, lz = -0.48, -0.56, 0.675  # cold key from upper-left
    ndotl = np.clip((nx * lx + ny * ly + lz) * inv, 0.0, 1.0)
    nlo, nhi = np.percentile(ndotl, [4.0, 97.0])
    ndotl_n = np.clip((ndotl - nlo) / (nhi - nlo + 1e-6), 0.0, 1.0)

    # Continuous tonal field: broad soft cloud masses and gentle baked relief.
    tone = (
        0.48 * fn
        + 0.20 * (ndotl_n - 0.5) * 2.0
        + 0.30 * (low - 0.5) * 2.0
        + 0.05 * (mid - 0.5) * 2.0
        + 0.02 * (micro - 0.5) * 2.0
    )
    tone_std = float(tone.std()) + 1e-6
    # Centered slightly below 0.5 so body sits in mid blue-grey; tanh keeps
    # transitions smooth and avoids clipped flat patches.
    t = 0.46 + 0.52 * np.tanh(tone / (tone_std * 1.45))

    stops = [0.00, 0.26, 0.52, 0.77, 0.92, 1.00]
    palette = np.array(
        [
            [28, 43, 64],    # #1C2B40 shadow (no near-black crevices)
            [46, 64, 87],    # #2E4057
            [62, 82, 104],   # #3E5268 body
            [84, 106, 128],  # #546A80 body high (#52677D family)
            [145, 169, 190], # #91A9BE silver-blue highlight
            [194, 210, 223], # #C2D2DF bright highlight
        ],
        dtype=np.float32,
    )
    col = np.empty((size, size, 3), dtype=np.float32)
    for c in range(3):
        col[..., c] = np.interp(t, stops, palette[:, c])

    # Pale caps (#DCEAF3) on only the most exposed, brightest billow crests.
    top = smoothstep(0.80, 1.00, t)
    top = np.clip(top * 0.50, 0.0, 0.50)
    pale = np.array([220, 234, 243], dtype=np.float32)  # #DCEAF3
    col = col * (1.0 - top[..., None]) + pale * top[..., None]

    # Subtle 8-bit grain (keeps the 1024 map from banding on large surfaces).
    grain = (fine[..., None] - 0.5) * 3.0 + (micro[..., None] - 0.5) * 2.0
    col = np.clip(col + grain, 0.0, 255.0)
    rgb = np.rint(col).astype(np.uint8)
    write_png_rgb(out_path, rgb)
    print(
        f"[texture] {out_path} {size}x{size} mean RGB={rgb.reshape(-1, 3).mean(0).round(1).tolist()} "
        f"min={rgb.reshape(-1, 3).min(0).tolist()} max={rgb.reshape(-1, 3).max(0).tolist()} "
        f"({time.time() - t0:.2f}s)"
    )
    return out_path


# ---------------------------------------------------------------------------
# 3D value noise for mesh displacement
# ---------------------------------------------------------------------------


def _hash3(ix, iy, iz, seed):
    h = (
        ix * 374761393
        + iy * 668265263
        + iz * 1274126177
        + int(seed) * 1442695041
    ) & 0x7FFFFFFF
    h = ((h ^ (h >> 13)) * 1274126177) & 0x7FFFFFFF
    h = h ^ (h >> 16)
    return (h & 0xFFFF).astype(np.float64) / 32767.5 - 1.0


def _vnoise3(q: np.ndarray, seed: int) -> np.ndarray:
    i = np.floor(q).astype(np.int64)
    f = q - i
    u = f * f * (3.0 - 2.0 * f)
    x0, y0, z0 = i[:, 0], i[:, 1], i[:, 2]
    ux, uy, uz = u[:, 0], u[:, 1], u[:, 2]
    x1, y1, z1 = x0 + 1, y0 + 1, z0 + 1

    c000 = _hash3(x0, y0, z0, seed)
    c100 = _hash3(x1, y0, z0, seed)
    c010 = _hash3(x0, y1, z0, seed)
    c110 = _hash3(x1, y1, z0, seed)
    c001 = _hash3(x0, y0, z1, seed)
    c101 = _hash3(x1, y0, z1, seed)
    c011 = _hash3(x0, y1, z1, seed)
    c111 = _hash3(x1, y1, z1, seed)

    x00 = c000 + (c100 - c000) * ux
    x10 = c010 + (c110 - c010) * ux
    x01 = c001 + (c101 - c001) * ux
    x11 = c011 + (c111 - c011) * ux
    y0_ = x00 + (x10 - x00) * uy
    y1_ = x01 + (x11 - x01) * uy
    return y0_ + (y1_ - y0_) * uz


def fbm3(co: np.ndarray, freq, seed: int, octaves: int = 4, gain: float = 0.5, lac: float = 2.03):
    freq = np.asarray(freq, dtype=np.float64)
    if freq.ndim == 0:
        freq = np.array([float(freq)] * 3)
    q = co * freq[None, :]
    total = np.zeros(co.shape[0], dtype=np.float64)
    amp = 1.0
    norm = 0.0
    for o in range(octaves):
        total += amp * _vnoise3(q + (o * 17.31 + seed * 0.37), seed + o * 131)
        norm += amp
        amp *= gain
        q = q * lac
    return total / norm


# ---------------------------------------------------------------------------
# Ellipsoid cluster definitions (all numbers in design studs; origin = cloud
# pivot; +X right, +Y depth away from camera, +Z up). Rotations are degrees.
# ---------------------------------------------------------------------------


def ell(cx, cy, cz, rx, ry, rz, rx_deg=0.0, ry_deg=0.0, rz_deg=0.0):
    return (cx, cy, cz, rx, ry, rz, rx_deg, ry_deg, rz_deg)


def build_tower_ellipsoids():
    """Tall asymmetric convective tower: broad root, cinched waist, 3 turrets."""
    E = []
    a = E.append
    # Root mass / shoulders (z 0..~60), wide and lumpy.
    a(ell(-32, 0, 30, 56, 44, 31, 4, -6, 8))
    a(ell(26, 5, 31, 54, 42, 31, -3, 5, -10))
    a(ell(-2, 14, 40, 50, 42, 33, 5, 2, 3))
    a(ell(-72, -4, 25, 36, 32, 23, 0, 8, 12))
    a(ell(70, 4, 25, 35, 31, 22, 0, -7, -14))
    a(ell(-36, -42, 25, 34, 27, 22, 8, 0, 6))
    a(ell(44, -40, 24, 33, 26, 21, -6, 0, -8))
    a(ell(-22, 42, 27, 36, 27, 23, -8, 0, 5))
    a(ell(38, 39, 29, 33, 26, 23, 7, 0, 4))
    a(ell(4, -48, 19, 28, 21, 16, 12, 0, 0))
    a(ell(-60, 44, 22, 28, 23, 19, -6, 0, 12))
    a(ell(60, -42, 20, 27, 21, 18, 9, 0, -9))
    # Cinched middle column with wrapped front/back shelves.
    a(ell(-48, -4, 55, 36, 33, 28, 3, -5, 4))
    a(ell(2, -8, 58, 44, 37, 30, -4, 3, -3))
    a(ell(46, 6, 54, 36, 33, 27, 4, 6, 7))
    a(ell(-78, 2, 44, 26, 26, 21, 0, 8, 0))
    a(ell(81, -3, 43, 25, 25, 20, 0, -8, 0))
    a(ell(-30, -29, 49, 27, 23, 23, 7, 0, 5))
    a(ell(18, -31, 47, 29, 23, 23, -7, 0, -4))
    a(ell(-10, 29, 49, 31, 23, 25, -7, 0, 0))
    a(ell(48, 27, 46, 27, 22, 22, 6, 0, 4))
    a(ell(-62, 20, 46, 25, 22, 22, -5, 0, 8))
    a(ell(65, -24, 42, 23, 21, 20, 6, 0, -8))
    # Left upper turret.
    a(ell(-58, -1, 77, 27, 25, 22, 3, -8, 0))
    a(ell(-68, 9, 92, 18, 17, 15, 0, -10, 0))
    a(ell(-44, -9, 85, 19, 18, 16, 5, 5, 0))
    a(ell(-86, -2, 68, 16, 15, 14, 0, 8, 0))
    a(ell(-40, 10, 69, 21, 19, 18, -4, 4, 0))
    # Central tallest turret.
    a(ell(1, 0, 80, 31, 27, 23, 0, 2, 5))
    a(ell(4, 4, 95, 21, 20, 15, 0, -4, 0))
    a(ell(-17, -8, 88, 21, 20, 16, 4, 8, 0))
    a(ell(23, 5, 89, 21, 19, 16, -3, -7, 0))
    a(ell(4, -23, 79, 20, 17, 17, 8, 0, 0))
    a(ell(10, 22, 82, 20, 17, 17, -7, 0, 0))
    # Right upper turret.
    a(ell(54, 4, 73, 26, 23, 21, -3, 7, 0))
    a(ell(67, 9, 85, 18, 17, 15, 0, 10, 0))
    a(ell(43, -9, 81, 18, 17, 15, 4, -5, 0))
    a(ell(83, 2, 64, 16, 15, 13, 0, -8, 0))
    a(ell(37, 12, 68, 20, 18, 17, -3, -4, 0))
    # Small irregular knobs that break the outline.
    a(ell(-100, 2, 52, 11, 11, 10, 0, 6, 0))
    a(ell(99, -2, 48, 11, 11, 10, 0, -6, 0))
    a(ell(-72, -18, 78, 13, 13, 12, 0, 6, 0))
    a(ell(72, 18, 76, 13, 13, 12, 0, -6, 0))
    a(ell(-28, 4, 68, 18, 17, 16, 0, 0, 5))
    a(ell(30, -10, 65, 17, 16, 15, 0, 0, -4))
    a(ell(-12, 18, 62, 18, 16, 16, 0, 0, 4))
    a(ell(14, -20, 61, 17, 15, 15, 0, 0, -4))
    a(ell(-50, 20, 60, 17, 16, 15, 5, 0, 3))
    a(ell(58, 18, 58, 17, 15, 14, -5, 0, -3))
    return E


def build_anvil_ellipsoids():
    """Broad, flattened spreading canopy with three overlapping layers."""
    E = []
    a = E.append
    # Thick central crown.
    a(ell(-45, -5, 38, 58, 52, 28, 3, -3, 4))
    a(ell(25, 8, 40, 62, 54, 30, -2, 3, -3))
    a(ell(85, -6, 34, 46, 42, 24, 2, 5, 3))
    a(ell(-105, 6, 34, 42, 40, 22, -2, -5, -2))
    a(ell(-10, -25, 42, 50, 42, 23, 6, 0, 0))
    a(ell(40, 30, 42, 52, 40, 23, -6, 0, 0))
    # Lit upper crown bumps.
    a(ell(-55, -10, 54, 32, 30, 17, 5, 0, 0))
    a(ell(-8, 10, 59, 36, 32, 15, -4, 0, 0))
    a(ell(42, -8, 60, 34, 30, 14, 4, 3, 0))
    a(ell(92, 12, 51, 28, 26, 15, -3, -4, 0))
    a(ell(-96, 20, 48, 28, 26, 14, -4, 4, 0))
    a(ell(10, -35, 50, 30, 24, 16, 7, 0, 0))
    # Left wing shelf.
    a(ell(-135, 8, 34, 40, 38, 18, 2, -5, 4))
    a(ell(-170, -6, 33, 36, 32, 14, -2, -4, -3))
    a(ell(-185, 12, 33, 25, 26, 10, 0, 3, 0))
    a(ell(-150, 30, 33, 36, 25, 13, 4, -3, 5))
    a(ell(-165, -28, 32, 34, 23, 12, -4, -3, -5))
    a(ell(-120, -32, 32, 36, 24, 14, 5, 0, -3))
    a(ell(-196, -18, 32, 20, 20, 8, 0, 4, 0))
    a(ell(-178, 30, 31, 22, 18, 8, 3, 0, 0))
    a(ell(-200, 2, 34, 17, 14, 6, 0, 6, 0))
    a(ell(-188, -26, 30, 18, 12, 6, 0, -4, 0))
    a(ell(-190, 22, 38, 16, 12, 6, 0, 5, 0))
    # Right wing shelf (slightly longer/heavier).
    a(ell(130, 2, 35, 42, 38, 19, -2, 5, -3))
    a(ell(168, 14, 34, 36, 32, 15, 2, 5, 3))
    a(ell(190, -4, 33, 25, 26, 11, 0, -3, 0))
    a(ell(150, -30, 32, 36, 24, 14, -5, 3, 4))
    a(ell(165, 34, 33, 34, 24, 13, 4, 3, 5))
    a(ell(115, 36, 33, 36, 24, 15, -5, 0, 3))
    a(ell(195, 22, 31, 20, 18, 8, 0, -4, 0))
    a(ell(182, -26, 31, 20, 16, 8, -3, 0, 0))
    a(ell(202, 4, 34, 16, 14, 6, 0, -6, 0))
    # Fibrous shear streaks: long, thin, rotated ellipsoids along the edges.
    a(ell(-160, 0, 22, 30, 14, 6, 0, 9, 6))
    a(ell(-140, 18, 46, 28, 16, 7, 0, -7, 8))
    a(ell(-120, -12, 22, 30, 16, 7, 0, 6, -6))
    a(ell(-198, 10, 36, 18, 12, 5, 0, -5, 4))
    a(ell(-175, -8, 42, 22, 13, 6, 0, 8, 4))
    a(ell(140, 10, 22, 30, 15, 7, 0, -8, -6))
    a(ell(155, -8, 45, 28, 16, 7, 0, 8, -8))
    a(ell(125, -10, 50, 26, 18, 8, 0, -5, -5))
    a(ell(170, 5, 46, 24, 14, 6, 0, 6, 4))
    a(ell(198, -12, 36, 18, 12, 5, 0, 5, -4))
    a(ell(160, -4, 42, 22, 13, 6, 0, -8, 4))
    # Front/back skirt shelves for depth.
    a(ell(-30, -55, 32, 48, 28, 18, 4, 0, -4))
    a(ell(55, 52, 34, 46, 26, 17, -4, 0, 5))
    a(ell(-110, 48, 32, 36, 22, 14, -4, 0, 6))
    a(ell(100, -48, 32, 36, 22, 14, 4, 0, -6))
    a(ell(0, -42, 28, 32, 22, 13, 6, 0, 0))
    a(ell(20, 44, 28, 32, 20, 12, -6, 0, 0))
    # Ragged underside lumps.
    a(ell(-70, 4, 22, 34, 28, 12, 0, 4, 0))
    a(ell(65, -6, 23, 34, 28, 12, 0, -4, 0))
    a(ell(-135, 2, 23, 26, 24, 8, 0, 5, 0))
    a(ell(140, -2, 24, 26, 24, 8, 0, -5, 0))
    a(ell(180, 8, 26, 18, 16, 6, 0, 3, 0))
    return E


def build_billows_ellipsoids():
    """Dense cluster of overlapping, top-lit cauliflower billows."""
    E = []
    a = E.append
    # Lower/front carry layer.
    a(ell(-55, 0, 24, 36, 29, 25, 3, -4, 6))
    a(ell(0, 4, 27, 40, 32, 27, -3, 3, -4))
    a(ell(55, -2, 22, 34, 28, 23, 3, 4, 5))
    a(ell(-20, -20, 23, 30, 22, 22, 7, 0, -3))
    a(ell(30, -18, 24, 30, 22, 22, -7, 0, 4))
    a(ell(-40, 22, 25, 32, 22, 22, -6, 0, 0))
    a(ell(42, 22, 24, 30, 22, 22, 6, 0, 0))
    # Upper domes.
    a(ell(-62, -2, 45, 27, 24, 20, 3, -5, 0))
    a(ell(-22, 2, 50, 30, 26, 21, -3, 4, 4))
    a(ell(25, -4, 47, 28, 25, 20, 3, -4, -3))
    a(ell(66, 4, 42, 24, 22, 18, -3, 5, 0))
    a(ell(-82, 2, 34, 19, 18, 16, 0, 6, 0))
    a(ell(85, -4, 32, 18, 17, 15, 0, -6, 0))
    # Top crown knobs.
    a(ell(-45, 5, 60, 20, 18, 14, 0, -4, 0))
    a(ell(-6, -4, 63, 22, 19, 13, 0, 3, 0))
    a(ell(35, 8, 59, 19, 17, 13, 0, -3, 0))
    a(ell(-76, 8, 52, 15, 14, 11, 0, 6, 0))
    a(ell(65, -6, 54, 16, 15, 11, 0, -6, 0))
    # Side/front/back pouches for a full 3D cluster.
    a(ell(-30, -33, 32, 24, 16, 17, 8, 0, 0))
    a(ell(20, -34, 31, 23, 16, 17, -8, 0, 0))
    a(ell(52, 30, 31, 22, 15, 16, 7, 0, 0))
    a(ell(-55, 30, 32, 23, 15, 17, -7, 0, 0))
    a(ell(5, 34, 38, 24, 15, 17, -8, 0, 0))
    a(ell(-72, -22, 34, 18, 16, 15, 4, 0, 0))
    a(ell(74, 20, 32, 17, 15, 14, -4, 0, 0))
    # Mid-scale knobs filling valleys.
    a(ell(-10, -20, 42, 18, 15, 15, 0, 0, 0))
    a(ell(48, -18, 39, 17, 14, 14, 0, 0, 0))
    a(ell(-50, 16, 42, 18, 15, 15, 0, 0, 0))
    a(ell(12, 18, 45, 18, 15, 15, 0, 0, 0))
    a(ell(60, 18, 46, 16, 14, 13, 0, 0, 0))
    a(ell(-30, -8, 68, 14, 13, 10, 0, 0, 0))
    a(ell(24, 6, 67, 14, 13, 10, 0, 0, 0))
    return E


def build_base_ellipsoids():
    """Wide low dark shelf with overlapping tongues and hanging scud lobes."""
    E = []
    a = E.append
    # Main shelf spine.
    a(ell(-190, 10, 27, 46, 34, 15, 0, 3, 5))
    a(ell(-140, -5, 30, 50, 38, 16, -2, -3, 4))
    a(ell(-85, 10, 31, 52, 40, 17, 2, 2, -3))
    a(ell(-25, 0, 32, 56, 42, 18, -2, -2, 3))
    a(ell(40, 8, 32, 56, 42, 18, 2, 2, -3))
    a(ell(100, -5, 31, 52, 40, 17, -2, -2, 3))
    a(ell(155, 8, 29, 48, 36, 16, 2, 2, -4))
    a(ell(200, -2, 26, 38, 32, 14, 0, -3, -4))
    # Upper lumps breaking the top silhouette.
    a(ell(-160, 14, 39, 38, 28, 12, 0, 2, 4))
    a(ell(-90, 6, 42, 40, 30, 11, 0, -2, -3))
    a(ell(-20, 12, 43, 42, 30, 11, 0, 2, 3))
    a(ell(55, 4, 42, 40, 30, 11, 0, -2, -3))
    a(ell(120, 12, 40, 38, 28, 11, 0, 2, 4))
    a(ell(175, 2, 36, 30, 24, 10, 0, -2, -3))
    a(ell(-70, 22, 36, 30, 24, 12, 4, 0, 0))
    a(ell(145, -10, 36, 30, 24, 12, -4, 0, 0))
    a(ell(-220, 5, 24, 24, 24, 12, 0, 2, 5))
    a(ell(215, 8, 26, 22, 22, 11, 0, -2, -5))
    # Front shelf tongues (toward camera).
    a(ell(-205, -22, 23, 34, 26, 13, 5, 0, 3))
    a(ell(-150, -38, 25, 36, 26, 13, -4, 3, 4))
    a(ell(-90, -46, 24, 34, 26, 13, 5, 0, -3))
    a(ell(-25, -52, 22, 36, 24, 12, -3, -2, 3))
    a(ell(40, -48, 25, 36, 26, 13, 4, 2, -3))
    a(ell(105, -42, 24, 34, 25, 12, -5, 0, 4))
    a(ell(165, -35, 24, 32, 24, 12, 4, -2, -3))
    a(ell(215, -18, 22, 26, 22, 11, -4, 0, -4))
    # Back shelf tongues.
    a(ell(-180, 42, 24, 34, 26, 13, -4, 0, 4))
    a(ell(-110, 50, 25, 36, 26, 13, 5, -2, 3))
    a(ell(-40, 54, 23, 36, 25, 12, -5, 2, -4))
    a(ell(30, 52, 25, 36, 26, 13, 4, -2, 3))
    a(ell(100, 48, 24, 34, 25, 12, -4, 0, 4))
    a(ell(165, 40, 24, 32, 25, 13, 5, 2, -3))
    # Hanging dark lower lobes (ragged underside).
    a(ell(-185, -8, 15, 28, 24, 12, 5, 0, 3))
    a(ell(-115, 18, 13, 26, 22, 11, -4, 2, -3))
    a(ell(-45, -18, 12, 30, 24, 11, 5, 0, 3))
    a(ell(20, 22, 14, 28, 22, 11, -4, -2, 3))
    a(ell(75, -12, 12, 28, 24, 11, 5, 2, -3))
    a(ell(135, 16, 14, 26, 22, 11, -4, 0, 4))
    a(ell(185, -10, 15, 24, 20, 10, 4, -2, -3))
    # Small hanging scud bags.
    a(ell(-150, -20, 10, 16, 16, 10, 0, 3, 0))
    a(ell(-70, 25, 9, 16, 15, 9, -3, 0, 0))
    a(ell(0, -8, 8, 18, 16, 9, 3, 0, 0))
    a(ell(60, 25, 10, 15, 14, 9, -3, 0, 0))
    a(ell(120, -18, 9, 16, 15, 9, 3, 0, 0))
    a(ell(170, 8, 11, 14, 14, 9, -2, 0, 0))
    return E


def build_mammatus_ellipsoids():
    """Hanging pouch cluster; pivot is TOP-CENTER (z=0), geometry z < 0."""
    E = []
    a = E.append
    # Irregular attachment sheet just under z=0.
    a(ell(-52, 0, -5, 20, 18, 6, 0, 3, 0))
    a(ell(-22, 2, -4, 24, 20, 6, 0, -2, 0))
    a(ell(14, -2, -5, 24, 20, 6, 0, 2, 0))
    a(ell(48, 0, -4, 20, 18, 6, 0, -3, 0))
    a(ell(-26, 20, -5, 20, 14, 5, 0, 0, 0))
    a(ell(20, 18, -5, 20, 14, 5, 0, 0, 0))
    a(ell(-20, -20, -5, 20, 14, 5, 0, 0, 0))
    a(ell(25, -20, -5, 20, 14, 5, 0, 0, 0))

    # (x, y, bulb radius, total drop from z=0, sideways lean, aspect)
    pouches = [
        (-62, 4, 10.5, 23.0, -2.5, 1.05),
        (-40, -10, 11.5, 29.5, 2.0, 1.00),
        (-19, 8, 12.5, 34.2, -1.5, 1.08),
        (3, -14, 11.0, 27.5, 2.5, 0.98),
        (25, 8, 12.5, 32.0, 1.5, 1.05),
        (47, -8, 11.5, 28.0, -2.0, 1.00),
        (65, 5, 9.5, 21.5, 2.0, 1.02),
        (-52, 24, 9.5, 22.5, 2.0, 0.96),
        (-25, 28, 10.5, 27.0, -2.0, 1.02),
        (4, 26, 10.0, 23.5, 1.5, 0.98),
        (30, 28, 10.5, 26.0, -1.5, 1.04),
        (53, 22, 8.8, 19.5, 1.8, 0.96),
        (-45, -24, 9.8, 24.0, -2.0, 1.00),
        (-8, -28, 10.8, 28.0, 2.0, 1.04),
        (27, -25, 9.8, 24.0, -1.5, 0.98),
        (54, -20, 8.6, 19.0, 1.5, 0.96),
    ]
    for x, y, r, drop, lean, z_asp in pouches:
        # Teardrop pouch sized so bulb bottom sits at -drop and shoulder tucks
        # into the attachment sheet near z = -1..0 (pre-normalization stays ~35).
        rz = min(r * 0.95 * z_asp, drop * 0.46)
        z_bulb = -drop + rz
        a(ell(x + lean, y, z_bulb, r, r * 0.94, rz, 0, lean * 1.2, 0))
        sh_rz = min(r * 0.86, (drop - rz) * 0.60)
        z_sh = -sh_rz - 1.2
        a(ell(x + lean * 0.55, y, z_sh, r * 0.82, r * 0.80, sh_rz, 0, lean * 0.7, 0))
        a(ell(x + lean * 0.2, y, -2.6, r * 0.64, r * 0.62, 3.0, 0, 0, 0))
    return E


MODULE_SPECS = {
    "StormTower": dict(
        builder=build_tower_ellipsoids,
        # (width_x, depth_y, height_z) in design studs
        size_studs=(220.0, 140.0, 110.0),
        target_tris=16000,
        voxel=0.62,
        smooth_iters=6,
        post_smooth_iters=2,
        uv_tile_m=36.0,
        pivot="bottom-center",
        view_dir=(-0.46, -1.0, 0.11),
        view_target_z=0.48,
        view_dist_factor=1.65,
    ),
    "StormAnvil": dict(
        builder=build_anvil_ellipsoids,
        size_studs=(420.0, 180.0, 70.0),
        target_tris=17000,
        voxel=0.62,
        smooth_iters=8,
        post_smooth_iters=2,
        uv_tile_m=50.0,
        pivot="bottom-center",
        view_dir=(-0.34, -1.0, -0.07),
        view_target_z=0.50,
        view_dist_factor=1.52,
    ),
    "StormBillows": dict(
        builder=build_billows_ellipsoids,
        size_studs=(200.0, 90.0, 70.0),
        target_tris=15000,
        voxel=0.48,
        smooth_iters=6,
        post_smooth_iters=2,
        uv_tile_m=32.0,
        pivot="bottom-center",
        view_dir=(-0.38, -1.0, 0.20),
        view_target_z=0.48,
        view_dist_factor=1.62,
    ),
    "StormBase": dict(
        builder=build_base_ellipsoids,
        size_studs=(480.0, 160.0, 50.0),
        target_tris=17000,
        voxel=0.80,
        smooth_iters=8,
        post_smooth_iters=2,
        uv_tile_m=56.0,
        pivot="bottom-center",
        view_dir=(-0.26, -1.0, -0.13),
        view_target_z=0.50,
        view_dist_factor=1.52,
    ),
    "StormMammatus": dict(
        builder=build_mammatus_ellipsoids,
        size_studs=(160.0, 80.0, 35.0),
        target_tris=14000,
        voxel=0.30,
        smooth_iters=3,
        post_smooth_iters=1,
        uv_tile_m=26.0,
        pivot="top-center (z=0, pouches hang below)",
        view_dir=(-0.32, -1.0, -0.12),
        view_target_z=-0.50,  # fraction of height relative to bottom (negative -> below pivot)
        view_dist_factor=1.70,
    ),
}

MODULE_ORDER = ["StormTower", "StormAnvil", "StormBillows", "StormBase", "StormMammatus"]


# ---------------------------------------------------------------------------
# Blender geometry build pipeline
# ---------------------------------------------------------------------------


def clear_scene():
    bpy.ops.object.select_all(action="SELECT")
    bpy.ops.object.delete(use_global=False)
    for datablocks in (
        bpy.data.meshes,
        bpy.data.curves,
        bpy.data.materials,
        bpy.data.textures,
        bpy.data.images,
        bpy.data.cameras,
        bpy.data.lights,
    ):
        for block in list(datablocks):
            if block.users == 0:
                datablocks.remove(block)


def apply_modifier(obj, mod_name):
    bpy.context.view_layer.objects.active = obj
    obj.select_set(True)
    result = bpy.ops.object.modifier_apply(modifier=mod_name)
    if "FINISHED" not in result:
        raise RuntimeError(f"modifier apply failed: {mod_name} -> {result}")


def mesh_tri_count(mesh):
    return sum(len(p.vertices) - 2 for p in mesh.polygons)


def get_coords(mesh):
    co = np.empty(len(mesh.vertices) * 3, dtype=np.float32)
    mesh.vertices.foreach_get("co", co)
    return co.reshape(-1, 3).astype(np.float64)


def set_coords(mesh, co):
    mesh.vertices.foreach_set("co", np.ascontiguousarray(co, dtype=np.float32).ravel())
    mesh.update()


def get_normals(mesh):
    no = np.empty(len(mesh.vertices) * 3, dtype=np.float32)
    mesh.vertices.foreach_get("normal", no)
    return no.reshape(-1, 3).astype(np.float64)


def keep_largest_island(obj):
    bm = bmesh.new()
    bm.from_mesh(obj.data)
    bm.verts.ensure_lookup_table()
    visited = np.zeros(len(bm.verts), dtype=bool)
    comps = []
    for v in bm.verts:
        if visited[v.index]:
            continue
        stack = [v]
        visited[v.index] = True
        comp = []
        while stack:
            cur = stack.pop()
            comp.append(cur)
            for e in cur.link_edges:
                other = e.other_vert(cur)
                if not visited[other.index]:
                    visited[other.index] = True
                    stack.append(other)
        comps.append(comp)
    removed = 0
    if len(comps) > 1:
        comps.sort(key=len, reverse=True)
        doomed = [v for c in comps[1:] for v in c]
        removed = len(doomed)
        bmesh.ops.delete(bm, geom=doomed, context="VERTS")
        bm.to_mesh(obj.data)
        obj.data.update()
    bm.free()
    return len(comps), removed


def displace_mesh(obj, name, spec):
    """Multi-scale normal displacement + module-specific silhouette sculpting."""
    mesh = obj.data
    co = get_coords(mesh)
    no = get_normals(mesh)
    target = np.array(spec["size_studs"], dtype=np.float64) * METER_PER_STUD
    W, D, H = target

    if name == "StormTower":
        low = fbm3(co, 0.070, 11, 4, 0.52)
        med = fbm3(co, 0.205, 23, 3, 0.5)
        wa = fbm3(co, 0.36, 29, 3, 0.5)
        fine = fbm3(co, 0.70, 41, 2, 0.5)
        d = 1.55 * low + 0.85 * med + 0.50 * wa + 0.16 * fine
        co += no * d[:, None]
    elif name == "StormAnvil":
        # Stretched along X so lumps read as sheared, fibrous anvil flow.
        low = fbm3(co, (0.032, 0.11, 0.135), 51, 4, 0.52)
        med = fbm3(co, (0.100, 0.30, 0.36), 52, 3, 0.5)
        fine = fbm3(co, (0.25, 0.80, 0.90), 54, 2, 0.5)
        d = 1.65 * low + 0.85 * med + 0.20 * fine
        co += no * d[:, None]
        # Feather and draw out the wing tips and skirt edges.
        xn = np.abs(co[:, 0]) / (0.5 * W)
        yn = np.abs(co[:, 1]) / (0.5 * D)
        edge = np.clip(smoothstep(0.56, 0.98, xn) + 0.45 * smoothstep(0.72, 1.0, yn), 0.0, 1.0)
        n1 = fbm3(co, (0.022, 0.20, 0.24), 61, 3, 0.55)
        n2 = fbm3(co, (0.060, 0.30, 0.36), 62, 2, 0.5)
        co[:, 0] += np.sign(co[:, 0]) * edge * (1.2 + 2.5 * n1)
        co[:, 1] += edge * 1.4 * n2
        co[:, 2] += edge * (1.0 * n1 + 1.0 * n2)
    elif name == "StormBillows":
        low = fbm3(co, 0.085, 111, 4, 0.52)
        med = fbm3(co, 0.24, 123, 3, 0.5)
        wa = fbm3(co, 0.40, 129, 3, 0.5)
        fine = fbm3(co, 0.72, 141, 2, 0.5)
        d = 1.20 * low + 0.65 * med + 0.35 * wa + 0.16 * fine
        co += no * d[:, None]
    elif name == "StormBase":
        low = fbm3(co, (0.030, 0.090, 0.14), 71, 4, 0.52)
        med = fbm3(co, (0.090, 0.27, 0.40), 72, 3, 0.5)
        wa = fbm3(co, (0.16, 0.45, 0.60), 73, 3, 0.5)
        fine = fbm3(co, (0.20, 0.70, 1.00), 74, 2, 0.5)
        d = 1.35 * low + 0.70 * med + 0.35 * wa + 0.14 * fine
        co += no * d[:, None]
        # Ragged hanging underside from the lower third of the shelf.
        z_norm = np.clip(co[:, 2] / H, 0.0, 1.0)
        bottom = 1.0 - smoothstep(0.04, 0.40, z_norm)
        nb = fbm3(co, (0.050, 0.19, 0.30), 75, 3, 0.55)
        co[:, 2] -= bottom * (0.18 + 0.85 * (0.5 + 0.5 * nb))
        # Side tongues drifting out at the far ends.
        xn = np.abs(co[:, 0]) / (0.5 * W)
        edge = smoothstep(0.82, 1.0, xn)
        n1 = fbm3(co, (0.03, 0.16, 0.24), 76, 2, 0.55)
        co[:, 0] += np.sign(co[:, 0]) * edge * (0.5 + 1.0 * n1)
        co[:, 2] += edge * 0.6 * n1
    elif name == "StormMammatus":
        low = fbm3(co, 0.15, 181, 3, 0.5)
        med = fbm3(co, 0.40, 182, 2, 0.5)
        fine = fbm3(co, 1.00, 183, 2, 0.5)
        d = 0.35 * low + 0.16 * med + 0.04 * fine
        co += no * d[:, None]
    else:
        raise ValueError(name)

    set_coords(mesh, co)


def fit_to_bounds(obj, spec):
    """Normalize mesh to exact design bounds and place pivot; returns actual dims."""
    mesh = obj.data
    co = get_coords(mesh)
    mn = co.min(axis=0)
    mx = co.max(axis=0)
    cur = mx - mn
    target = np.array(spec["size_studs"], dtype=np.float64) * METER_PER_STUD
    co = (co - mn[None, :]) / np.maximum(cur[None, :], 1e-9) * target[None, :]
    co[:, 0] -= 0.5 * target[0]
    co[:, 1] -= 0.5 * target[1]
    if "top" in spec["pivot"]:
        co[:, 2] -= target[2]  # top at z=0, pouches hang below
    # else bottom at z=0
    set_coords(mesh, co)
    return cur, target


def box_uv_project(obj, tile_m):
    """Seamless front-planar UV with depth shear.

    u = x / tile
    v = (z + 0.28 * y) / tile

    The camera views the formation from the front (-Y) and below, so x/z
    planar mapping gives undistorted cloud flow on every camera-facing face,
    while the 0.28*y shear keeps top and underside surfaces from collapsing to
    a single constant-v strip. Because every corner is mapped by one continuous
    global formula, there are no UV seams or island brightness jumps anywhere
    on the mesh (unlike Smart UV charts or per-face box projection). The
    seamless albedo tiles cleanly across the UV range.
    """
    mesh = obj.data
    if len(mesh.uv_layers) == 0:
        mesh.uv_layers.new(name="UVMap")
    uv_layer = mesh.uv_layers.active.data
    stable = sum(ord(c) * (i + 1) for i, c in enumerate(obj.name))
    off_u = 0.137 * (stable % 11) / 11.0
    off_v = 0.263 * (stable % 7) / 7.0
    inv = 1.0 / tile_m
    n_loops = len(mesh.loops)
    loop_verts = np.empty(n_loops, dtype=np.int32)
    mesh.loops.foreach_get("vertex_index", loop_verts)
    co = get_coords(mesh)
    px = co[loop_verts, 0]
    py = co[loop_verts, 1]
    pz = co[loop_verts, 2]
    uv = np.empty((n_loops, 2), dtype=np.float32)
    uv[:, 0] = px * inv + off_u
    uv[:, 1] = (pz + 0.28 * py) * inv + off_v
    uv_layer.foreach_set("uv", uv.ravel())
    mesh.update()


def recalc_normals_and_smooth(obj):
    mesh = obj.data
    bm = bmesh.new()
    bm.from_mesh(mesh)
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    bm.to_mesh(mesh)
    bm.free()
    mesh.update()
    flags = np.ones(len(mesh.polygons), dtype=bool)
    mesh.polygons.foreach_set("use_smooth", flags)
    mesh.update()


def make_cloud_material(img):
    mat = bpy.data.materials.new("StormCloud_Mat")
    mat.use_nodes = True
    nt = mat.node_tree
    bsdf = nt.nodes.get("Principled BSDF")
    if bsdf is None:
        bsdf = nt.nodes.new("ShaderNodeBsdfPrincipled")
        out = nt.nodes.get("Material Output") or nt.nodes.new("ShaderNodeOutputMaterial")
        nt.links.new(bsdf.outputs[0], out.inputs["Surface"])
    tex = nt.nodes.new("ShaderNodeTexImage")
    tex.name = "StormCloud_Albedo_Tex"
    tex.image = img
    tex.interpolation = "Linear"
    tex.extension = "REPEAT"
    nt.links.new(tex.outputs["Color"], bsdf.inputs["Base Color"])
    bsdf.inputs["Roughness"].default_value = 0.90
    bsdf.inputs["Metallic"].default_value = 0.0
    for name in ("Specular IOR Level", "Specular"):
        if name in bsdf.inputs:
            bsdf.inputs[name].default_value = 0.12
            break
    if "Coat Weight" in bsdf.inputs:
        bsdf.inputs["Coat Weight"].default_value = 0.0
    mat.use_backface_culling = False
    return mat


def build_module(name, spec, img, material):
    t0 = time.time()
    E = spec["builder"]()

    # Build a single mesh with all ellipsoid shells.
    bm = bmesh.new()
    for cx, cy, cz, rx, ry, rz, rxd, ryd, rzd in E:
        T = Matrix.Translation(Vector((cx, cy, cz)) * METER_PER_STUD)
        R = Euler((math.radians(rxd), math.radians(ryd), math.radians(rzd)), "XYZ").to_matrix().to_4x4()
        S = Matrix.Diagonal((rx * METER_PER_STUD, ry * METER_PER_STUD, rz * METER_PER_STUD, 1.0))
        bmesh.ops.create_icosphere(bm, subdivisions=2, radius=1.0, matrix=T @ R @ S, calc_uvs=False)
    mesh = bpy.data.meshes.new(name + "_mesh")
    bm.to_mesh(mesh)
    bm.free()
    obj = bpy.data.objects.new(name, mesh)
    bpy.context.collection.objects.link(obj)
    bpy.context.view_layer.objects.active = obj
    obj.select_set(True)
    print(f"[{name}] base ellipsoids={len(E)} raw tris={mesh_tri_count(mesh)}")

    # Voxel remesh -> watertight union with soft fillets.
    rem = obj.modifiers.new("VoxelRemesh", "REMESH")
    rem.mode = "VOXEL"
    rem.voxel_size = spec["voxel"]
    rem.use_smooth_shade = True
    apply_modifier(obj, rem.name)

    # Blend the sphere unions into continuous cloud forms.
    sm = obj.modifiers.new("Smooth", "SMOOTH")
    sm.factor = 0.5
    sm.iterations = spec["smooth_iters"]
    apply_modifier(obj, sm.name)

    comps, removed = keep_largest_island(obj)
    if removed:
        print(f"[{name}] removed {removed} verts in {comps - 1} stray islands")

    # Multi-scale displacement + silhouette sculpting, relax, then exact bounds.
    displace_mesh(obj, name, spec)
    post = obj.modifiers.new("PostRelax", "SMOOTH")
    post.factor = 0.45
    post.iterations = spec.get("post_smooth_iters", 2)
    apply_modifier(obj, post.name)
    pre_bounds, target = fit_to_bounds(obj, spec)

    # Decimate under the triangle target (Roblox max 20k).
    mesh = obj.data
    cur_tris = mesh_tri_count(mesh)
    ratio = min(1.0, float(spec["target_tris"]) / float(max(cur_tris, 1)))
    dec = obj.modifiers.new("Decimate", "DECIMATE")
    dec.decimate_type = "COLLAPSE"
    dec.ratio = ratio
    dec.use_collapse_triangulate = True
    apply_modifier(obj, dec.name)

    recalc_normals_and_smooth(obj)
    box_uv_project(obj, spec["uv_tile_m"])
    mesh.materials.clear()
    mesh.materials.append(material)
    obj.data.update()

    co = get_coords(mesh)
    mn, mx = co.min(axis=0), co.max(axis=0)
    tris = mesh_tri_count(mesh)
    # Signed volume (closed shell sanity check).
    vol = 0.0
    mesh.calc_loop_triangles()
    for lt in mesh.loop_triangles:
        a, b, c = (mesh.vertices[i].co for i in lt.vertices)
        vol += a.dot(b.cross(c)) / 6.0
    stats = dict(
        name=name,
        tris=tris,
        verts=len(mesh.vertices),
        bbox_min_m=[round(float(v), 4) for v in mn],
        bbox_max_m=[round(float(v), 4) for v in mx],
        dims_m=[round(float(v), 4) for v in (mx - mn)],
        dims_studs=[round(float(v) * STUDS_PER_METER, 2) for v in (mx - mn)],
        udims=len(mesh.uv_layers),
        signed_volume_m3=round(vol, 2),
        prefit_dims_m=[round(float(v), 2) for v in pre_bounds],
    )
    print(
        f"[{name}] tris={tris} verts={len(mesh.vertices)} dims_studs={stats['dims_studs']} "
        f"bbox_m={stats['bbox_min_m']}..{stats['bbox_max_m']} vol={stats['signed_volume_m3']} "
        f"prefit_m={stats['prefit_dims_m']} ({time.time() - t0:.1f}s)"
    )
    return obj, stats


def export_module(obj, name):
    MODEL_DIR.mkdir(parents=True, exist_ok=True)
    glb_path = MODEL_DIR / f"{name}.glb"
    bpy.ops.object.select_all(action="DESELECT")
    obj.select_set(True)
    bpy.context.view_layer.objects.active = obj
    bpy.ops.export_scene.gltf(
        filepath=str(glb_path),
        export_format="GLB",
        use_selection=True,
        export_apply=True,
        export_yup=True,
        export_texcoords=True,
        export_normals=True,
        export_tangents=False,
        export_materials="EXPORT",
        export_image_format="AUTO",
        export_animations=False,
        export_cameras=False,
        export_lights=False,
    )
    glb_size = glb_path.stat().st_size
    fbx_size = 0
    fbx_path = MODEL_DIR / f"{name}.fbx"
    try:
        bpy.ops.export_scene.fbx(
            filepath=str(fbx_path),
            use_selection=True,
            object_types={"MESH"},
            mesh_smooth_type="FACE",
            path_mode="COPY",
            embed_textures=True,
        )
        fbx_size = fbx_path.stat().st_size
    except Exception as exc:  # FBX is optional; GLB is the deliverable.
        print(f"[{name}] optional FBX export skipped: {exc}")
        if fbx_path.exists():
            fbx_path.unlink()
    print(f"[{name}] exported {glb_path.name} ({glb_size / 1024:.0f} KB) fbx={fbx_size / 1024:.0f} KB")
    return glb_path, fbx_path if fbx_size else None


# ---------------------------------------------------------------------------
# Preview rendering (Cycles CPU; Eevee is unreliable in headless Windows)
# ---------------------------------------------------------------------------


def make_preview_material(name, srgb, roughness=0.6):
    mat = bpy.data.materials.new(name)
    mat.use_nodes = True
    bsdf = mat.node_tree.nodes.get("Principled BSDF")
    lin = srgb_to_linear(srgb)
    bsdf.inputs["Base Color"].default_value = (*lin, 1.0)
    bsdf.inputs["Roughness"].default_value = roughness
    for key in ("Specular IOR Level", "Specular"):
        if key in bsdf.inputs:
            bsdf.inputs[key].default_value = 0.3
            break
    return mat


def setup_preview_world(scene):
    world = bpy.data.worlds.get("StormPreviewWorld") or bpy.data.worlds.new("StormPreviewWorld")
    scene.world = world
    world.use_nodes = True
    nt = world.node_tree
    nt.nodes.clear()
    out = nt.nodes.new("ShaderNodeOutputWorld")
    bg = nt.nodes.new("ShaderNodeBackground")
    ramp = nt.nodes.new("ShaderNodeValToRGB")
    mr = nt.nodes.new("ShaderNodeMapRange")
    sep = nt.nodes.new("ShaderNodeSeparateXYZ")
    tc = nt.nodes.new("ShaderNodeTexCoord")
    mr.inputs["From Min"].default_value = 0.0
    mr.inputs["From Max"].default_value = 0.60
    mr.inputs["To Min"].default_value = 0.0
    mr.inputs["To Max"].default_value = 1.0
    e0, e1 = ramp.color_ramp.elements[0], ramp.color_ramp.elements[1]
    # Horizon glow to zenith; moderate blue-grey so silhouette reads clearly.
    e0.position = 0.0
    e0.color = (*srgb_to_linear((64, 81, 100)), 1.0)
    e1.position = 1.0
    e1.color = (*srgb_to_linear((27, 38, 52)), 1.0)
    mid = ramp.color_ramp.elements.new(0.35)
    mid.color = (*srgb_to_linear((44, 58, 76)), 1.0)
    bg.inputs["Strength"].default_value = 0.95
    nt.links.new(tc.outputs["Generated"], sep.inputs["Vector"])
    nt.links.new(sep.outputs["Z"], mr.inputs["Value"])
    nt.links.new(mr.outputs["Result"], ramp.inputs["Fac"])
    nt.links.new(ramp.outputs["Color"], bg.inputs["Color"])
    nt.links.new(bg.outputs["Background"], out.inputs["Surface"])


def setup_preview_lights(scene):
    # Diffuse/wrap lighting: very soft key + broad cool fills from opposite,
    # front and below so cloud volumes stay soft and undersides keep form.
    key_data = bpy.data.lights.new("StormKeySun", "SUN")
    key_data.energy = 2.35
    key_data.color = (0.92, 0.96, 1.0)
    key_data.angle = math.radians(34.0)
    key = bpy.data.objects.new("StormKeySun", key_data)
    bpy.context.collection.objects.link(key)
    key_dir = Vector((0.42, 0.70, -0.72)).normalized()
    key.rotation_euler = key_dir.to_track_quat("-Z", "Y").to_euler()

    # Broad cool fill from right/front/below (wrap onto undersides).
    fill_data = bpy.data.lights.new("StormFill", "SUN")
    fill_data.energy = 1.40
    fill_data.color = (0.68, 0.78, 0.92)
    fill_data.angle = math.radians(52.0)
    fill = bpy.data.objects.new("StormFill", fill_data)
    bpy.context.collection.objects.link(fill)
    fill_dir = Vector((-0.50, 0.36, 0.34)).normalized()
    fill.rotation_euler = fill_dir.to_track_quat("-Z", "Y").to_euler()

    # Soft frontal wrap so camera-facing sides never fall into hard shadow.
    wrap_data = bpy.data.lights.new("StormWrap", "SUN")
    wrap_data.energy = 0.80
    wrap_data.color = (0.78, 0.84, 0.94)
    wrap_data.angle = math.radians(60.0)
    wrap = bpy.data.objects.new("StormWrap", wrap_data)
    bpy.context.collection.objects.link(wrap)
    wrap_dir = Vector((-0.08, 0.92, 0.16)).normalized()
    wrap.rotation_euler = wrap_dir.to_track_quat("-Z", "Y").to_euler()
    return key, fill


def setup_render_settings(scene, width, height, samples):
    scene.render.engine = "CYCLES"
    scene.cycles.device = "CPU"
    scene.cycles.samples = samples
    scene.cycles.use_denoising = True
    scene.cycles.max_bounces = 3
    scene.cycles.diffuse_bounces = 2
    scene.cycles.glossy_bounces = 1
    scene.cycles.transmission_bounces = 0
    scene.cycles.transparent_max_bounces = 2
    scene.cycles.use_adaptive_sampling = True
    scene.cycles.adaptive_threshold = 0.05
    scene.render.resolution_x = width
    scene.render.resolution_y = height
    scene.render.resolution_percentage = 100
    scene.render.image_settings.file_format = "PNG"
    scene.render.image_settings.color_mode = "RGB"
    scene.render.image_settings.color_depth = "8"
    scene.render.film_transparent = False
    scene.render.use_file_extension = True
    scene.render.threads_mode = "AUTO"
    try:
        scene.view_settings.view_transform = "AgX"
        scene.view_settings.look = "AgX - Medium High Contrast"
    except Exception:
        pass
    scene.view_settings.exposure = 0.60


def make_camera(scene, name="StormPreviewCam", lens=21.0):
    cam_data = bpy.data.cameras.new(name)
    cam_data.lens = lens
    cam_data.sensor_width = 36.0
    cam_data.sensor_fit = "HORIZONTAL"
    cam_data.clip_start = 0.5
    cam_data.clip_end = 6000.0
    cam = bpy.data.objects.new(name, cam_data)
    bpy.context.collection.objects.link(cam)
    scene.camera = cam
    return cam


def aim_camera(cam, loc, target):
    cam.location = Vector(loc)
    direction = (Vector(target) - Vector(loc)).normalized()
    cam.rotation_euler = direction.to_track_quat("-Z", "Y").to_euler()


def render_per_mesh_previews(scene, objs, stats_by_name, samples=20):
    cam = scene.camera or make_camera(scene, lens=38.0)
    cam.data.lens = 38.0
    out_paths = []
    for name in MODULE_ORDER:
        obj = objs[name]
        spec = MODULE_SPECS[name]
        dims = np.array(stats_by_name[name]["dims_m"], dtype=np.float64)
        W, D, H = dims
        dist = spec["view_dist_factor"] * W
        vdir = np.array(spec["view_dir"], dtype=np.float64)
        vdir = vdir / np.linalg.norm(vdir)
        if "top" in spec["pivot"]:
            target = np.array([0.0, 0.0, -H * 0.5])
        else:
            target = np.array([0.0, 0.0, H * spec["view_target_z"]])
        loc = target + vdir * dist
        aim_camera(cam, loc, target)
        scene.render.resolution_x = 800
        scene.render.resolution_y = 450
        scene.cycles.samples = samples
        out = MODEL_DIR / f"preview_{name}.png"
        scene.render.filepath = str(out)
        t0 = time.time()
        bpy.ops.render.render(write_still=True)
        print(f"[render] {out.name} ({time.time() - t0:.1f}s)")
        out_paths.append(out)
    return out_paths


def build_assembly_duplicates(objs):
    """Instantiate the preview assembly; returns created objects."""
    created = []
    for module, (X, Y, Z), yaw_deg, scale in PREVIEW_ASSEMBLY:
        src = objs[module]
        dup = src.copy()  # shares mesh data and material
        dup.name = f"Asm_{module}_{len(created)}"
        bpy.context.collection.objects.link(dup)
        dup.location = Vector((X * METER_PER_STUD, -Z * METER_PER_STUD, Y * METER_PER_STUD))
        dup.rotation_euler = (0.0, 0.0, math.radians(yaw_deg))
        dup.scale = (scale, scale, scale)
        created.append(dup)
    return created


def render_assembly_preview(scene, objs, samples=32):
    # Park originals far away (still exported already).
    originals = []
    for name, obj in objs.items():
        originals.append((obj, obj.location.copy()))
        obj.location = Vector((0.0, -2000.0, 0.0))
    dup_objs = build_assembly_duplicates(objs)

    # Thin dark ocean sliver for horizon context (preview only, not exported).
    bpy.ops.mesh.primitive_plane_add(size=6000.0, location=(0.0, 700.0, 0.0))
    sea = bpy.context.active_object
    sea.name = "PreviewOceanPlane"
    sea.data.materials.append(make_preview_material("PreviewOceanMat", (20, 40, 55), roughness=0.35))

    cam = scene.camera or make_camera(scene, lens=21.0)
    cam.data.lens = 21.0
    cam.location = Vector((0.0, 0.0, 1.8))
    pitch_up_deg = 25.7
    cam.rotation_euler = (math.radians(90.0 + pitch_up_deg), 0.0, 0.0)

    scene.render.resolution_x = 1280
    scene.render.resolution_y = 720
    scene.cycles.samples = samples
    out = MODEL_DIR / "preview_storm_assembly.png"
    scene.render.filepath = str(out)
    t0 = time.time()
    bpy.ops.render.render(write_still=True)
    print(f"[render] {out.name} ({time.time() - t0:.1f}s)")

    # Cleanup preview-only objects.
    bpy.data.objects.remove(sea, do_unlink=True)
    for dup in dup_objs:
        bpy.data.objects.remove(dup, do_unlink=True)
    for obj, loc in originals:
        obj.location = loc
    return out


# ---------------------------------------------------------------------------
# Main
# ---------------------------------------------------------------------------


def parse_args(argv):
    p = argparse.ArgumentParser(description="Build storm cloud modules and previews")
    p.add_argument("--only-texture", action="store_true", help="Generate albedo PNG only and exit")
    p.add_argument("--skip-render", action="store_true", help="Skip all preview renders")
    p.add_argument("--skip-mesh-renders", action="store_true", help="Render assembly only")
    p.add_argument("--samples", type=int, default=8, help="Cycles samples for per-mesh previews")
    p.add_argument("--assembly-samples", type=int, default=12, help="Cycles samples for assembly preview")
    p.add_argument("--force-texture", action="store_true", help="Regenerate albedo even if present")
    return p.parse_args(argv)


def main(argv=None):
    if argv is None:
        if IN_BLENDER:
            argv = sys.argv[sys.argv.index("--") + 1 :] if "--" in sys.argv else []
        else:
            argv = sys.argv[1:]
    args = parse_args(argv)

    if args.only_texture or args.force_texture or not ALBEDO_PATH.exists():
        generate_albedo()
    else:
        print(f"[texture] using existing {ALBEDO_PATH}")
    if args.only_texture:
        if IN_BLENDER:
            pass
        return

    if not IN_BLENDER:
        print("This mode requires Blender: blender --background --factory-startup --python blender/build_storm_clouds.py")
        return

    t_start = time.time()
    clear_scene()
    scene = bpy.context.scene

    # Load albedo and force sRGB.
    img = bpy.data.images.load(str(ALBEDO_PATH), check_existing=True)
    img.colorspace_settings.name = "sRGB"
    img.name = "StormCloud_Albedo"
    material = make_cloud_material(img)

    objs = {}
    stats_by_name = {}
    for name in MODULE_ORDER:
        obj, stats = build_module(name, MODULE_SPECS[name], img, material)
        export_module(obj, name)
        objs[name] = obj
        stats_by_name[name] = stats

    if not args.skip_render:
        setup_preview_world(scene)
        setup_preview_lights(scene)
        setup_render_settings(scene, 960, 540, args.samples)
        cam = make_camera(scene, lens=38.0)
        if not args.skip_mesh_renders:
            render_per_mesh_previews(scene, objs, stats_by_name, samples=args.samples)
        setup_render_settings(scene, 1440, 810, args.assembly_samples)
        cam.data.lens = 21.0
        render_assembly_preview(scene, objs, samples=args.assembly_samples)

    print("\n===== STORM CLOUD BUILD SUMMARY =====")
    total_tris = 0
    for name in MODULE_ORDER:
        s = stats_by_name[name]
        total_tris += s["tris"]
        print(
            f"{name}: tris={s['tris']} verts={s['verts']} dims_studs={s['dims_studs']} "
            f"bbox_m={s['bbox_min_m']}..{s['bbox_max_m']} vol_m3={s['signed_volume_m3']} "
            f"uv_layers={s['udims']} pivot={MODULE_SPECS[name]['pivot']}"
        )
    print(f"TOTAL_TRIS={total_tris} elapsed={time.time() - t_start:.1f}s")


if __name__ == "__main__":
    main()
