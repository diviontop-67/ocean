#!/usr/bin/env python3
"""Cold-temperate North Atlantic underwater asset pack generator.

Run through tools/gen_underwater_models.py (headless Blender 5.3) or directly:

  "C:/Program Files/Blender Foundation/Blender 5.3/blender.exe" --background \
      --factory-startup --python blender/underwater/build_underwater_assets.py -- [--only Key1,Key2]

Outputs (all under assets/models/underwater/):
  reef/*.glb, coral/*.glb, kelp/*.glb, fauna/*.glb, wreck/*.glb
  textures/<material>_{albedo,normal,roughness}.png  (procedural PBR, 256px, tiling)
  asset_manifest.json

Conventions: modelled in studs (1 unit = 1 stud), exported +Y up / front -Z
(Blender +Z up, nose +Y). Static props pivot at base centre (min Y = 0, XY
bbox centred); fauna pivot at bbox centre. Reef rocks and fish ship with an
`_LOD1` variant. Manifest entries keep `assetId: null` because this repo's
only asset upload path goes through Studio MCP (`open_cloud_invoke`), which
is off-limits to this generator.
"""

from __future__ import annotations

import argparse
import datetime
import hashlib
import json
import math
import sys
import zlib
from pathlib import Path

import numpy as np

HERE = Path(__file__).resolve().parent
ROOT = HERE.parents[1]
if str(HERE) not in sys.path:
    sys.path.insert(0, str(HERE))

import uw_geometry as ug  # noqa: E402

try:
    import bpy  # noqa: E402
    import bmesh  # noqa: E402
    from mathutils import Vector  # noqa: E402
except ImportError as exc:  # pragma: no cover - launcher gives a clearer error
    raise SystemExit(
        "build_underwater_assets.py must run inside Blender's Python "
        "(bash tools/gen_underwater_models.py). Import error: %s" % exc
    )

OUT_DIR = ROOT / "assets" / "models" / "underwater"
TEX_DIR = OUT_DIR / "textures"
MANIFEST_PATH = OUT_DIR / "asset_manifest.json"

# ---------------------------------------------------------------------------
# Materials (cold, muted North Atlantic palette)
# ---------------------------------------------------------------------------

MAT_SPECS = {
    "rock": dict(base="#575e62", pattern="rock", rough=0.86, normal_strength=1.5),
    "coral_branch": dict(base="#9a7f78", pattern="coral", rough=0.72, normal_strength=1.2),
    "coral_fan": dict(base="#8f6f5a", pattern="fan", rough=0.66, normal_strength=1.0),
    "coral_mound": dict(base="#8a8a6e", pattern="mound", rough=0.75, normal_strength=1.4),
    "sponge": dict(base="#8a773f", pattern="sponge", rough=0.82, normal_strength=1.3),
    "anemone": dict(base="#a08f97", pattern="organic", rough=0.55, normal_strength=0.6),
    "urchin": dict(base="#3a2f47", pattern="organic", rough=0.62, normal_strength=0.7),
    "shell": dict(base="#b3b0a2", pattern="shell", rough=0.48, normal_strength=0.9),
    "kelp": dict(base="#4d5727", pattern="kelp", rough=0.58, normal_strength=0.7),
    "chitin_crab": dict(base="#6e4630", pattern="chitin", rough=0.45, normal_strength=0.9),
    "chitin_lobster": dict(base="#66362a", pattern="chitin", rough=0.42, normal_strength=0.9),
    "fish_herring": dict(base="#8e9ba3", pattern="scales", rough=0.32, normal_strength=0.5),
    "fish_cod": dict(base="#7c7857", pattern="mottled", rough=0.42, normal_strength=0.7),
    "fish_ling": dict(base="#686356", pattern="mottled", rough=0.42, normal_strength=0.7),
    "fish_mackerel": dict(base="#3f6b78", pattern="mackerel", rough=0.34, normal_strength=0.55),
    "fish_angler": dict(base="#3a352f", pattern="mottled", rough=0.48, normal_strength=0.8),
    "wood": dict(base="#5c5043", pattern="wood", rough=0.82, normal_strength=1.2),
    "crate": dict(base="#6b6558", pattern="wood", rough=0.80, normal_strength=1.2),
    "rope": dict(base="#8b7a5a", pattern="rope", rough=0.90, normal_strength=1.5),
}
# Simple factor-only materials (no textures).
SIMPLE_MATS = {
    "eye": dict(base="#0a0b0c", rough=0.18),
    "lure": dict(base="#c9d48e", rough=0.35, emission=0.35),
}


def rng_for(name, salt=0):
    return np.random.default_rng(zlib.crc32(f"{name}:{salt}".encode("utf-8")))


# ---------------------------------------------------------------------------
# Asset builders (Blender space: Z up, +Y = front)
# ---------------------------------------------------------------------------

def finish_static(geo):
    geo.ground_and_center_xy()
    return geo


# --- Reef -------------------------------------------------------------------

def build_reef_rock_shelf_a(lod=0):
    geo = ug.Geo(["rock"])
    rng = rng_for("ReefRock_Shelf_A", lod)
    if lod == 0:
        geo.add(ug.blob((13.0, 9.5, 5.8), (0.0, 0.0), 2, rng, amp=0.26, rot=(0, 0, 0.2)), 0)
        geo.add(ug.blob((7.5, 6.0, 3.8), (5.2, 2.3), 2, rng, amp=0.28, rot=(0, 0, -0.5)), 0)
        geo.add(ug.blob((6.5, 5.2, 3.2), (-5.4, -1.2), 2, rng, amp=0.25, rot=(0, 0, 0.7)), 0)
        geo.add(ug.blob((3.6, 3.0, 1.9), (-1.6, 4.1), 1, rng, amp=0.25, rot=(0, 0, 0.3)), 0)
    else:
        geo.add(ug.blob((13.0, 9.5, 5.6), (0.0, 0.0), 1, rng, amp=0.24, rot=(0, 0, 0.2)), 0)
        geo.add(ug.blob((7.5, 6.0, 3.6), (5.2, 2.3), 1, rng, amp=0.26, rot=(0, 0, -0.5)), 0)
    return finish_static(geo)


def build_reef_rock_shelf_b(lod=0):
    geo = ug.Geo(["rock"])
    rng = rng_for("ReefRock_Shelf_B", lod)
    if lod == 0:
        geo.add(ug.blob((11.0, 13.0, 7.8), (0.0, 0.0), 2, rng, amp=0.28, rot=(0, 0, 0.1)), 0)
        geo.add(ug.blob((5.6, 5.6, 4.2), (4.0, -4.4), 2, rng, amp=0.26, rot=(0, 0, 0.9)), 0)
        geo.add(ug.blob((5.0, 5.0, 3.4), (-4.2, 4.2), 1, rng, amp=0.26, rot=(0, 0, -0.4)), 0)
        geo.add(ug.blob((3.2, 3.6, 2.4), (0.5, 5.6), 1, rng, amp=0.24, rot=(0, 0, 0.5)), 0)
    else:
        geo.add(ug.blob((11.0, 13.0, 7.4), (0.0, 0.0), 1, rng, amp=0.26, rot=(0, 0, 0.1)), 0)
        geo.add(ug.blob((5.6, 5.6, 4.0), (4.0, -4.4), 1, rng, amp=0.24, rot=(0, 0, 0.9)), 0)
    return finish_static(geo)


def build_reef_rock_arch_a(lod=0):
    geo = ug.Geo(["rock"])
    rng = rng_for("ReefRock_Arch_A", lod)
    sub = 2 if lod == 0 else 1
    geo.add(ug.blob((4.9, 4.7, 9.6), (-4.6, 0.0), sub, rng, amp=0.20, rot=(0.04, 0, 0.1)), 0)
    geo.add(ug.blob((4.7, 4.8, 9.3), (4.7, 0.1), sub, rng, amp=0.22, rot=(-0.05, 0, -0.12)), 0)
    geo.add(ug.blob((14.6, 4.6, 4.2), (0.1, 0.0, 7.5), sub, rng, amp=0.18, ground=False, rot=(0, 0.03, 0.05)), 0)
    if lod == 0:
        geo.add(ug.blob((4.0, 3.6, 2.8), (2.1, 2.5), 1, rng, amp=0.24, rot=(0, 0, 0.6)), 0)
        geo.add(ug.blob((3.4, 3.2, 2.2), (-2.4, -2.4), 1, rng, amp=0.24, rot=(0, 0, -0.3)), 0)
        geo.add(ug.blob((2.6, 1.9, 1.5), (0.4, 0.2, 5.25), 1, rng, amp=0.2, ground=False), 0)
    return finish_static(geo)


def build_reef_rock_boulder_a(lod=0):
    geo = ug.Geo(["rock"])
    rng = rng_for("ReefRock_Boulder_A", lod)
    sub = 2 if lod == 0 else 1
    geo.add(ug.blob((7.4, 6.2, 6.0), (0.0, 0.0), sub, rng, amp=0.25, rot=(0, 0, 0.35)), 0)
    geo.add(ug.blob((3.2, 2.8, 2.2), (2.8, 1.7), 1, rng, amp=0.24, rot=(0, 0, -0.5)), 0)
    if lod == 0:
        geo.add(ug.blob((2.2, 2.0, 1.4), (-2.6, -1.6), 1, rng, amp=0.22, rot=(0, 0, 0.8)), 0)
    return finish_static(geo)


# --- Coral ------------------------------------------------------------------

def coral_branch(geo, start, direction, length, radius, depth, rng, sides,
                 mat=0, planar=False, spread=0.6, up=0.22):
    n = 3 if depth > 0 else 2
    pts = [start]
    d = ug.vnorm(direction)
    for _ in range(n):
        if planar:
            jit = (float(rng.normal(0, 0.10)), float(rng.normal(0, 0.05)), float(rng.normal(0, 0.10)))
        else:
            jit = (float(rng.normal(0, 0.16)), float(rng.normal(0, 0.16)), float(rng.normal(0, 0.10)))
        d = ug.vnorm(ug.vadd(ug.vadd(d, jit), (0.0, 0.0, up * 0.12)))
        pts.append(ug.vadd(pts[-1], ug.vmul(d, length / n)))
    radii = [radius * (1.0 - 0.30 * i / n) for i in range(n + 1)]
    radii[-1] = radius * 0.48
    geo.add(ug.tube_path(pts, radii, sides), mat)
    tail = pts[-1]
    if depth <= 0:
        geo.add(ug.uv_sphere(tail, radii[-1] * 1.02, u=sides, v=3), mat)
        return
    base_dir = ug.vnorm(ug.vsub(pts[-1], pts[-2]))
    for k in range(2):
        if planar:
            ang = (k - 0.5) * spread * 1.1 + float(rng.normal(0, 0.08))
            nd = ug.rot_axis(base_dir, (0.0, 1.0, 0.0), ang)
            nd = ug.vnorm(ug.vadd(nd, (float(rng.normal(0, 0.04)), float(rng.normal(0, 0.08)), 0.14)))
        else:
            az = k * math.pi + rng.uniform(-0.4, 0.4) + depth * 0.9
            radial = (math.cos(az), math.sin(az), 0.0)
            nd = ug.vnorm((
                base_dir[0] * 0.35 + radial[0] * spread,
                base_dir[1] * 0.35 + radial[1] * spread,
                base_dir[2] * 0.30 + up,
            ))
        origin = ug.vsub(tail, ug.vmul(base_dir, radii[-1] * 0.6))
        coral_branch(geo, origin, nd, length * 0.72, radius * 0.66, depth - 1,
                     rng, max(sides - 1, 4), mat, planar, spread, up)


def build_coral_branching(name, stems, height, spread, depth, mat="coral_branch", planar=False):
    def builder(lod=0):
        geo = ug.Geo([mat])
        rng = rng_for(name, lod)
        geo.add(ug.blob((0.78, 0.78, 0.36), (0.0, 0.0), 1, rng, amp=0.2, flat=0.3), 0)
        geo.add(ug.tube_path([(0.0, 0.0, 0.22), (0.0, 0.0, 0.74)], [0.27, 0.22], 6), 0)
        for i in range(stems):
            if planar:
                ang = (i - (stems - 1) * 0.5) * 0.44
                d = (math.sin(ang), float(rng.normal(0, 0.06)), math.cos(ang))
            else:
                az = 2.0 * math.pi * i / stems + rng.uniform(-0.25, 0.25)
                tilt = spread * rng.uniform(0.7, 1.0)
                d = (math.cos(az) * tilt, math.sin(az) * tilt, 1.0)
            coral_branch(geo, (0.0, 0.0, 0.70), ug.vnorm(d), height * 0.30, 0.18,
                         depth, rng, 6, 0, planar=planar, spread=spread * 0.85 + 0.38, up=0.30)
        return finish_static(geo)
    return builder


def build_coral_mound(lod=0):
    geo = ug.Geo(["coral_mound"])
    rng = rng_for("Coral_Mound_A", lod)
    sub = 2 if lod == 0 else 1
    geo.add(ug.blob((5.0, 4.6, 3.0), (0.0, 0.0), sub, rng, amp=0.12, flat=0.45), 0)
    geo.add(ug.blob((2.2, 2.0, 1.5), (1.7, 0.8), 1, rng, amp=0.16, flat=0.35), 0)
    geo.add(ug.blob((1.9, 1.8, 1.25), (-1.6, -1.0), 1, rng, amp=0.16, flat=0.35), 0)
    return finish_static(geo)


def build_sponge(lod=0):
    geo = ug.Geo(["sponge"])
    rng = rng_for("Sponge_TubeCluster_A", lod)
    sides = 8 if lod == 0 else 6
    tubes = [
        (0.0, 0.0, 0.78, 0.98, 4.5, (0.25, 0.10)),
        (-0.85, 0.35, 0.62, 0.80, 3.3, (-0.30, 0.15)),
        (0.70, 0.75, 0.55, 0.72, 2.7, (0.25, 0.30)),
        (0.55, -0.75, 0.60, 0.78, 3.6, (0.10, -0.30)),
        (-0.60, -0.70, 0.50, 0.65, 2.2, (-0.20, -0.25)),
        (-0.15, 0.95, 0.45, 0.60, 1.9, (0.0, 0.35)),
    ]
    for cx, cy, rb, rt, h, lean in tubes:
        geo.add(ug.hollow_tube((cx, cy), rb, rt, h, 0.16, sides, lean), 0)
    return finish_static(geo)


def build_anemone(lod=0):
    geo = ug.Geo(["anemone"])
    rng = rng_for("Anemone_Cluster_A", lod)
    domes = [
        ((0.0, 0.0, 0.0), (1.8, 1.55, 1.0)),
        ((1.15, 0.55, 0.0), (1.2, 1.15, 0.72)),
        ((-0.80, 0.90, 0.0), (1.1, 1.05, 0.64)),
    ]
    for center, size in domes:
        geo.add(ug.blob(size, center, 2 if lod == 0 else 1, rng, amp=0.10, flat=0.3), 0)
        count = 14 if lod == 0 else 8
        for k in range(count):
            az = k * 2.39996 + rng.uniform(-0.15, 0.15)
            el = rng.uniform(0.15, 1.2)
            bx = center[0] + math.cos(az) * math.cos(el) * size[0] * 0.30
            by = center[1] + math.sin(az) * math.cos(el) * size[1] * 0.30
            bz = size[2] * (0.62 + 0.28 * math.sin(el))
            ox, oy = math.cos(az), math.sin(az)
            L = rng.uniform(0.75, 1.25)
            pts = [
                (bx, by, bz),
                (bx + ox * 0.22 * L, by + oy * 0.22 * L, bz + L * 0.50),
                (bx + ox * 0.42 * L, by + oy * 0.42 * L, bz + L * 0.86),
                (bx + ox * 0.48 * L, by + oy * 0.48 * L, bz + L * 1.00 + 0.06),
            ]
            geo.add(ug.tube_path(pts, [0.085, 0.07, 0.055, 0.035], 5 if lod == 0 else 4), 0)
    return finish_static(geo)


def build_urchin(lod=0):
    geo = ug.Geo(["urchin", "rock"])
    rng = rng_for("Urchin_Cluster_A", lod)
    geo.add(ug.blob((2.6, 2.2, 0.78), (0.0, 0.0), 2 if lod == 0 else 1, rng, amp=0.22, flat=0.35), 1)
    spots = [
        (0.0, 0.1, 0.66, 0.58),
        (0.78, 0.35, 0.54, 0.42),
        (-0.62, -0.55, 0.54, 0.36),
    ]
    for cx, cy, base_z, r in spots:
        geo.add(ug.blob((r * 2, r * 2, r * 1.5), (cx, cy, base_z), 2 if lod == 0 else 1, rng, amp=0.06, ground=False), 0)
        n_sp = 30 if lod == 0 else 14
        for k in range(n_sp):
            zf = 1.0 - 2.0 * (k + 0.5) / n_sp
            if zf < -0.25:
                continue
            rr = math.sqrt(max(1.0 - zf * zf, 0.0))
            ang = k * 2.39996
            d = ug.vnorm((math.cos(ang) * rr, math.sin(ang) * rr, zf))
            start = (cx + d[0] * r * 0.82, cy + d[1] * r * 0.82, base_z + d[2] * r * 0.72)
            ln = rng.uniform(0.5, 0.78)
            end = (start[0] + d[0] * ln, start[1] + d[1] * ln, start[2] + d[2] * ln)
            geo.add(ug.tube_path([start, end], [0.048, 0.008], 4), 0)
    return finish_static(geo)


def scallop_mesh(radius, height, thickness=0.06, ridges=6, half_angle=1.0, nu=12, nv=5):
    rows_t, rows_b = [], []
    for j in range(nv + 1):
        s = 0.10 + 0.90 * j / nv
        rt, rb = [], []
        for i in range(nu + 1):
            th = -half_angle + 2.0 * half_angle * i / nu
            r = radius * s
            x = math.sin(th) * r
            y = math.cos(th) * r * 0.9
            ridge = 0.72 + 0.28 * math.cos(ridges * th)
            zt = height * (math.sin(math.pi * (0.10 + 0.82 * s)) ** 0.6) * ridge + 0.015
            zb = -thickness * (0.25 + 0.75 * s) * math.sin(math.pi * (0.12 + 0.8 * s)) + 0.01
            rt.append((x, y, zt))
            rb.append((x, y, zb))
        rows_t.append(rt)
        rows_b.append(rb)
    ncols = nu + 1

    def idx(j, i):
        return j * ncols + i

    verts = []
    for row in rows_t:
        verts.extend(row)
    off = len(verts)
    for row in rows_b:
        verts.extend(row)
    faces = []
    for j in range(nv):
        for i in range(nu):
            a, b, c, d = idx(j, i), idx(j, i + 1), idx(j + 1, i + 1), idx(j + 1, i)
            faces.append((a, d, c, b))
            faces.append((off + a, off + b, off + c, off + d))

    def wall(a, b):
        faces.append((a, b, off + b, off + a))

    for j in range(nv):
        wall(idx(j, 0), idx(j + 1, 0))
        wall(idx(j + 1, nu), idx(j, nu))
    for i in range(nu):
        wall(idx(0, i + 1), idx(0, i))
        wall(idx(nv, i), idx(nv, i + 1))
    return verts, faces


def build_shell_cluster(lod=0):
    geo = ug.Geo(["shell", "rock"])
    rng = rng_for("ShellCluster_A", lod)
    geo.add(ug.blob((2.5, 2.1, 0.42), (0.0, 0.0), 1, rng, amp=0.2, flat=0.4), 1)
    shells = [
        (0.0, -0.35, 0.86, 0.62, 1.02, 0.05),
        (0.68, -0.05, 0.72, 0.52, 0.95, -0.42),
        (-0.62, 0.10, 0.70, 0.50, 0.98, 0.55),
        (0.30, 0.48, 0.65, 0.46, 1.1, 0.22),
        (-0.42, 0.62, 0.62, 0.44, 1.08, -0.30),
    ]
    for cx, cy, rad, h, tilt, yaw in shells:
        verts, faces = scallop_mesh(rad, h, 0.055, ridges=6, half_angle=1.0,
                                    nu=14 if lod == 0 else 8, nv=5 if lod == 0 else 3)
        out = []
        for p in verts:
            p = ug.rot_x(p, tilt)
            p = ug.rot_z(p, yaw)
            out.append((p[0] + cx, p[1] + cy, p[2] + 0.04))
        geo.add((out, faces), 0)
    return finish_static(geo)


# --- Kelp -------------------------------------------------------------------

def build_kelp_cluster(name, blades, height_range, width_range, spread, lod=0):
    geo = ug.Geo(["kelp"])
    rng = rng_for(name, lod)
    geo.add(ug.blob((1.15, 1.05, 0.55), (0.0, 0.0), 1, rng, amp=0.22, flat=0.4), 0)
    for i in range(blades):
        ang = 2.0 * math.pi * i / blades + rng.uniform(-0.35, 0.35)
        r = rng.uniform(0.20, spread)
        bx, by = math.cos(ang) * r * 0.55, math.sin(ang) * r * 0.55
        h = rng.uniform(*height_range)
        w = rng.uniform(*width_range)
        lean_mag = rng.uniform(0.6, 1.9)
        geo.add(ug.ribbon(
            (bx, by, 0.08), h, w, rng,
            lean=(math.cos(ang) * lean_mag, math.sin(ang) * lean_mag),
            twist=rng.uniform(0.6, 1.3),
            segs=9 if lod == 0 else 6,
            thick=0.055,
            phase=rng.uniform(0.0, 6.28),
            sway=rng.uniform(0.25, 0.5),
        ), 0)
    return finish_static(geo)


def build_kelp_blade_single(lod=0):
    geo = ug.Geo(["kelp"])
    rng = rng_for("Kelp_Blade_Single", lod)
    geo.add(ug.blob((0.75, 0.70, 0.42), (0.0, 0.0), 1, rng, amp=0.2, flat=0.4), 0)
    geo.add(ug.ribbon((0.0, 0.0, 0.08), 11.5, 1.05, rng, lean=(0.9, 0.35),
                      twist=0.85, segs=11 if lod == 0 else 7, thick=0.06, phase=0.7, sway=0.42), 0)
    return finish_static(geo)


# --- Fauna ------------------------------------------------------------------

def profile_at(profile, s):
    if s <= profile[0][0]:
        return profile[0][1], profile[0][2], profile[0][3]
    for i in range(len(profile) - 1):
        s0, s1 = profile[i][0], profile[i + 1][0]
        if s <= s1:
            t = (s - s0) / max(s1 - s0, 1e-9)
            return tuple(profile[i][j + 1] + (profile[i + 1][j + 1] - profile[i][j + 1]) * t for j in range(3))
    return profile[-1][1], profile[-1][2], profile[-1][3]


FISH_SPECS = {
    "Fish_Herring_A": dict(
        L=1.6, mat="fish_herring",
        profile=[(0.0, 0.014, 0.009, 0.0), (0.08, 0.085, 0.045, -0.005), (0.25, 0.140, 0.066, 0.0),
                 (0.45, 0.155, 0.074, 0.006), (0.65, 0.135, 0.064, 0.004), (0.85, 0.075, 0.036, 0.0),
                 (1.0, 0.036, 0.019, 0.0)],
        tail_len=0.17, tail_h=0.155, fork=0.60,
        dorsal=[(0.44, 0.060, 0.11)], anal=(0.62, 0.050, 0.09),
        eye=dict(s=0.10, r=0.030), tail_down=0.85,
    ),
    "Fish_Cod_A": dict(
        L=2.6, mat="fish_cod",
        profile=[(0.0, 0.020, 0.012, -0.018), (0.07, 0.110, 0.072, -0.018), (0.20, 0.170, 0.102, -0.012),
                 (0.42, 0.200, 0.118, 0.0), (0.62, 0.170, 0.094, 0.004), (0.82, 0.086, 0.050, 0.0),
                 (1.0, 0.042, 0.027, 0.0)],
        tail_len=0.12, tail_h=0.135, fork=0.22,
        dorsal=[(0.28, 0.070, 0.11), (0.50, 0.065, 0.11), (0.72, 0.055, 0.09)],
        anal=(0.58, 0.055, 0.16),
        eye=dict(s=0.09, r=0.031), barbel=True, tail_down=0.90,
    ),
    "Fish_Ling_A": dict(
        L=3.2, mat="fish_ling",
        profile=[(0.0, 0.016, 0.010, -0.014), (0.06, 0.076, 0.058, -0.010), (0.18, 0.112, 0.080, 0.0),
                 (0.38, 0.124, 0.084, 0.0), (0.62, 0.106, 0.070, 0.0), (0.84, 0.060, 0.040, 0.0),
                 (1.0, 0.028, 0.019, 0.0)],
        tail_len=0.085, tail_h=0.090, fork=0.35,
        dorsal=[(0.30, 0.050, 0.22), (0.58, 0.045, 0.20)],
        anal=(0.55, 0.040, 0.20),
        eye=dict(s=0.075, r=0.023), tail_down=0.85,
    ),
    "Fish_Mackerel_A": dict(
        L=1.8, mat="fish_mackerel",
        profile=[(0.0, 0.014, 0.009, 0.0), (0.07, 0.080, 0.040, -0.004), (0.22, 0.130, 0.056, 0.0),
                 (0.42, 0.146, 0.062, 0.004), (0.65, 0.116, 0.050, 0.0), (0.85, 0.060, 0.028, 0.0),
                 (1.0, 0.030, 0.016, 0.0)],
        tail_len=0.16, tail_h=0.160, fork=0.65,
        dorsal=[(0.32, 0.055, 0.10), (0.52, 0.050, 0.07)],
        anal=(0.60, 0.045, 0.07),
        eye=dict(s=0.09, r=0.027), tail_down=0.85,
    ),
    "Fish_Angler_A": dict(
        L=2.2, mat="fish_angler",
        profile=[(0.0, 0.032, 0.022, -0.032), (0.06, 0.175, 0.120, -0.028), (0.20, 0.238, 0.158, -0.012),
                 (0.40, 0.242, 0.155, 0.0), (0.60, 0.190, 0.120, 0.004), (0.82, 0.086, 0.054, 0.0),
                 (1.0, 0.034, 0.023, 0.0)],
        tail_len=0.10, tail_h=0.100, fork=0.30,
        dorsal=[(0.42, 0.060, 0.10)], anal=(0.62, 0.050, 0.09),
        eye=dict(s=0.16, r=0.040), angler=True, tail_down=0.90,
    ),
}


def build_fish(name, lod=0):
    spec = FISH_SPECS[name]
    geo = ug.Geo([spec["mat"], "eye", "lure"])
    rng = rng_for(name, lod * 7 + 1)
    L = spec["L"]
    profile = spec["profile"]
    tail_len = spec["tail_len"] * L
    tail_h = spec["tail_h"] * L
    fork = spec["fork"]
    sides = 10 if lod == 0 else 6
    stations = 10 if lod == 0 else 6
    y_nose = 0.5 * L
    y_ped = -0.5 * L + tail_len
    rings = []
    for i in range(stations):
        s = i / (stations - 1)
        h, w, zc = profile_at(profile, s)
        h = max(h * L, 0.012 * L)
        w = max(w * L, 0.008 * L)
        zc *= L
        y = y_nose + (y_ped - y_nose) * s
        ring = []
        for k in range(sides):
            a = 2.0 * math.pi * k / sides
            ring.append((math.cos(a) * w, y, zc + math.sin(a) * h))
        rings.append(ring)
    geo.add(ug.loft_rings(rings, True, True), 0)

    h_p, w_p, zc_p = profile_at(profile, 1.0)
    zc_p *= L
    tail_thick = (0.035 if lod == 0 else 0.05) * L
    p_hub = (0.0, y_ped + tail_len * 0.35, zc_p)
    n_notch = (0.0, y_ped - tail_len * (1.0 - fork), zc_p)
    up_tip = (0.0, y_ped - tail_len, zc_p + tail_h)
    lo_tip = (0.0, y_ped - tail_len * 0.92, zc_p - tail_h * spec.get("tail_down", 0.85))
    geo.add(ug.tri_prism(p_hub, up_tip, n_notch, (tail_thick * 0.5, 0.0, 0.0)), 0)
    geo.add(ug.tri_prism(p_hub, n_notch, lo_tip, (tail_thick * 0.5, 0.0, 0.0)), 0)

    for s_pos, dh, dl in spec.get("dorsal", []):
        h0, w0, z0 = profile_at(profile, s_pos)
        top_z = (z0 + h0) * L
        y0 = y_nose + (y_ped - y_nose) * s_pos
        ln, hh = dl * L, dh * L
        a = (0.0, y0 + ln * 0.55, top_z - 0.035 * L)
        b = (0.0, y0 - ln * 0.55, top_z - 0.045 * L)
        c = (0.0, y0 - ln * 0.45, top_z + hh)
        geo.add(ug.tri_prism(a, b, c, (0.022 * L, 0.0, 0.0)), 0)

    if spec.get("anal"):
        s_pos, dh, dl = spec["anal"]
        h0, w0, z0 = profile_at(profile, s_pos)
        bot_z = (z0 - h0) * L
        y0 = y_nose + (y_ped - y_nose) * s_pos
        ln, hh = dl * L, dh * L
        a = (0.0, y0 + ln * 0.5, bot_z + 0.035 * L)
        b = (0.0, y0 - ln * 0.5, bot_z + 0.040 * L)
        c = (0.0, y0 - ln * 0.4, bot_z - hh)
        geo.add(ug.tri_prism(a, b, c, (0.020 * L, 0.0, 0.0)), 0)

    if lod == 0 and spec.get("pectoral", True):
        s_pos = 0.30
        h0, w0, z0 = profile_at(profile, s_pos)
        y0 = y_nose + (y_ped - y_nose) * s_pos
        for sign in (-1.0, 1.0):
            px = sign * w0 * L * 0.88
            a = (px, y0, z0 * L - 0.03 * L)
            b = (px + sign * 0.20 * L, y0 - 0.10 * L, z0 * L - 0.09 * L)
            c = (px + sign * 0.16 * L, y0 + 0.04 * L, z0 * L - 0.14 * L)
            geo.add(ug.tri_prism(a, b, c, (0.0, 0.0, 0.022 * L)), 0)

    if lod == 0 and spec.get("eye"):
        s_pos = spec["eye"].get("s", 0.11)
        h0, w0, z0 = profile_at(profile, s_pos)
        y0 = y_nose + (y_ped - y_nose) * s_pos
        er = spec["eye"].get("r", 0.030) * L
        ez = (z0 + h0 * 0.42) * L
        ex = w0 * L * 0.80
        for sign in (-1.0, 1.0):
            geo.add(ug.uv_sphere((sign * ex, y0, ez), er, u=6, v=4), 1)

    if lod == 0 and spec.get("barbel"):
        h0, w0, z0 = profile_at(profile, 0.06)
        y0 = y_nose + (y_ped - y_nose) * 0.06
        zc = (z0 - h0 * 0.85) * L
        pts = [(0.0, y0, zc), (0.0, y0 - 0.03 * L, zc - 0.07 * L), (0.0, y0 - 0.09 * L, zc - 0.10 * L)]
        geo.add(ug.tube_path(pts, [0.014 * L, 0.009 * L, 0.004 * L], 4), 0)

    if lod == 0 and spec.get("angler"):
        h0, w0, z0 = profile_at(profile, 0.04)
        zc = z0 * L
        hh = h0 * L
        a = (0.0, y_nose + 0.012 * L, zc - 0.01 * L)
        b = (0.0, y_nose - 0.16 * L, zc - hh * 0.55)
        c = (0.0, y_nose - 0.12 * L, zc + hh * 0.18)
        geo.add(ug.tri_prism(a, b, c, (0.05 * L, 0.0, 0.0)), 1)
        h1, w1, z1 = profile_at(profile, 0.20)
        y1 = y_nose + (y_ped - y_nose) * 0.20
        z1 = (z1 + h1) * L
        pts = [
            (0.0, y1, z1 - 0.03 * L),
            (0.03 * L, y1 + 0.07 * L, z1 + 0.15 * L),
            (0.0, y1 + 0.15 * L, z1 + 0.20 * L),
            (0.0, y1 + 0.18 * L, z1 + 0.11 * L),
        ]
        geo.add(ug.tube_path(pts, [0.018 * L, 0.015 * L, 0.012 * L, 0.015 * L], 5), 0)
        geo.add(ug.uv_sphere(pts[-1], 0.052 * L, u=7, v=5), 2)

    geo.center_all()
    return geo


def build_crab(lod=0):
    geo = ug.Geo(["chitin_crab", "eye"])
    rng = rng_for("Crab_A", lod)
    geo.add(ug.blob((1.95, 1.25, 0.60), (0.0, 0.0, 0.12), 2 if lod == 0 else 1, rng, amp=0.10, ground=False), 0)
    for sign in (-1.0, 1.0):
        arm = [(sign * 0.50, 0.42, 0.08), (sign * 0.78, 0.68, 0.14), (sign * 0.66, 0.95, 0.08)]
        geo.add(ug.tube_path(arm, [0.15, 0.13, 0.12], 6 if lod == 0 else 5), 0)
        geo.add(ug.blob((0.62, 0.72, 0.34), (sign * 0.68, 1.12, 0.08), 2 if lod == 0 else 1,
                        rng, amp=0.10, ground=False, rot=(0, 0, -sign * 0.2)), 0)
        geo.add(ug.blob((0.26, 0.42, 0.20), (sign * 0.55, 1.42, 0.06), 1, rng, amp=0.08, ground=False), 0)
        for yb in (-0.32, 0.0, 0.32):
            pts = [(sign * 0.82, yb, 0.08), (sign * 1.28, yb + 0.05, 0.34), (sign * 1.56, yb - 0.04, -0.42)]
            geo.add(ug.tube_path(pts, [0.085, 0.07, 0.035], 5 if lod == 0 else 4), 0)
        if lod == 0:
            geo.add(ug.tube_path([(sign * 0.22, 0.52, 0.3), (sign * 0.24, 0.60, 0.5)], [0.055, 0.05], 5), 0)
            geo.add(ug.uv_sphere((sign * 0.24, 0.62, 0.54), 0.085, u=6, v=4), 1)
    geo.center_all()
    return geo


def build_lobster(lod=0):
    geo = ug.Geo(["chitin_lobster", "eye"])
    rng = rng_for("Lobster_A", lod)
    geo.add(ug.blob((0.88, 1.40, 0.56), (0.0, 0.35, 0.05), 2 if lod == 0 else 1, rng, amp=0.07, ground=False), 0)
    tail = [(-0.42, 0.76, 0.44), (-0.62, 0.68, 0.40), (-0.80, 0.60, 0.36), (-0.96, 0.52, 0.32), (-1.10, 0.44, 0.28)]
    for i, (y, w, h) in enumerate(tail):
        geo.add(ug.blob((w, 0.30, h), (0.0, y, 0.04 - i * 0.008), 1, rng, amp=0.06, ground=False), 0)
    for ang, dx in ((0.0, 0.0), (0.5, 0.24), (-0.5, -0.24)):
        geo.add(ug.blob((0.36, 0.56, 0.12), (dx, -1.34, 0.0), 1, rng, amp=0.06, ground=False, rot=(0, 0, ang)), 0)
    for sign in (-1.0, 1.0):
        arm = [(sign * 0.38, 0.85, 0.05), (sign * 0.62, 1.25, 0.10), (sign * 0.50, 1.55, 0.04)]
        geo.add(ug.tube_path(arm, [0.13, 0.115, 0.10], 6 if lod == 0 else 5), 0)
        geo.add(ug.blob((0.34, 0.68, 0.26), (sign * 0.48, 1.72, 0.04), 2 if lod == 0 else 1,
                        rng, amp=0.08, ground=False, rot=(0, 0, -sign * 0.15)), 0)
        geo.add(ug.blob((0.18, 0.34, 0.16), (sign * 0.42, 2.02, 0.04), 1, rng, amp=0.06, ground=False), 0)
        ant = [(sign * 0.16, 0.98, 0.16), (sign * 0.36, 1.36, 0.32), (sign * 0.62, 1.50, 0.46), (sign * 0.84, 1.32, 0.52)]
        geo.add(ug.tube_path(ant, [0.038, 0.030, 0.022, 0.008], 4), 0)
        geo.add(ug.tube_path([(sign * 0.10, 1.02, 0.10), (sign * 0.18, 1.24, 0.20)], [0.025, 0.008], 4), 0)
        for yb in (0.55, 0.32, 0.09, -0.14):
            pts = [(sign * 0.36, yb, 0.0), (sign * 0.68, yb + 0.06, 0.16), (sign * 0.78, yb - 0.04, -0.28)]
            geo.add(ug.tube_path(pts, [0.06, 0.048, 0.025], 5 if lod == 0 else 4), 0)
        if lod == 0:
            geo.add(ug.uv_sphere((sign * 0.15, 0.96, 0.26), 0.06, u=6, v=4), 1)
    geo.center_all()
    return geo


# --- Wreck ------------------------------------------------------------------

def build_wreck_timber(lod=0):
    geo = ug.Geo(["wood"])
    rng = rng_for("WreckTimber_A", lod)
    geo.add(ug.box((0.0, 0.0, 0.34), (9.4, 1.5, 0.46), rot=(0.04, 0.0, 0.07)), 0)
    geo.add(ug.box((1.1, 1.35, 0.24), (7.0, 1.15, 0.38), rot=(-0.06, 0.03, -0.17)), 0)
    geo.add(ug.box((-1.7, -1.2, 0.20), (5.6, 1.05, 0.34), rot=(0.10, -0.04, 0.33)), 0)
    geo.add(ug.box((1.9, -1.55, 0.16), (3.6, 0.85, 0.28), rot=(-0.08, 0.06, -0.45)), 0)
    geo.add(ug.box((2.3, -0.15, 0.48), (0.8, 3.9, 0.60), rot=(0.0, 0.05, 0.10)), 0)
    geo.add(ug.tri_prism((-4.7, 0.05, 0.34), (-5.5, 0.60, 0.28), (-5.35, -0.25, 0.36), (0.0, 0.0, 0.17)), 0)
    geo.add(ug.tri_prism((4.7, 0.20, 0.34), (5.6, 0.75, 0.26), (5.3, -0.10, 0.30), (0.0, 0.0, 0.15)), 0)
    for rx, ry, rr, rr2 in ((-2.6, 0.0, 1.5, 2.05), (1.7, 0.2, 1.35, 1.85)):
        pts = []
        for i in range(9):
            a = math.pi * i / 8
            pts.append((rx, ry + math.cos(a) * rr, 0.05 + math.sin(a) * rr2))
        geo.add(ug.tube_path(pts, [0.19] * 9, 6 if lod == 0 else 5), 0)
    return finish_static(geo)


def build_wreck_rope(lod=0):
    geo = ug.Geo(["rope"])
    rng = rng_for("WreckRope_A", lod)
    pts = []
    turns = 2.6
    n = 64 if lod == 0 else 40
    for i in range(n + 1):
        t = i / n
        ang = 2.0 * math.pi * turns * t + 0.4
        rad = 1.15 - 0.28 * t + 0.05 * math.sin(t * 9.0)
        z = 0.16 + 0.26 * (t ** 1.35)
        pts.append((math.cos(ang) * rad, math.sin(ang) * rad, z))
    tail_ang = 2.0 * math.pi * turns + 0.4
    sx, sy = math.cos(tail_ang) * 0.87, math.sin(tail_ang) * 0.87
    for k in range(1, 9 if lod == 0 else 5):
        t = k / (8.0 if lod == 0 else 4.0)
        pts.append((sx + (1.25 - sx) * t, sy + 0.75 * t, 0.15 + 0.03 * math.sin(t * 6.0)))
    radii = [0.155 - 0.03 * (i / len(pts)) for i in range(len(pts))]
    geo.add(ug.tube_path(pts, radii, 8 if lod == 0 else 6), 0)
    geo.add(ug.blob((0.55, 0.55, 0.34), (0.10, 0.10, 0.30), 1, rng, amp=0.12, ground=False), 0)
    return finish_static(geo)


def build_broken_crate(lod=0):
    geo = ug.Geo(["crate"])
    rng = rng_for("BrokenCrate_A", lod)
    geo.add(ug.box((0.0, 0.0, 0.18), (3.3, 2.7, 0.24), rot=(0.0, 0.02, 0.05)), 0)
    posts = [
        (-1.45, -1.15, 2.70, 0.06),
        (1.45, -1.15, 2.55, -0.05),
        (1.45, 1.15, 2.75, 0.04),
        (-1.45, 1.15, 1.15, 0.10),
    ]
    for px, py, ph, tilt in posts:
        geo.add(ug.box((px, py, ph * 0.5 + 0.08), (0.30, 0.30, ph), rot=(tilt * 0.5, tilt, 0.0)), 0)
    for z in (0.95, 1.95):
        geo.add(ug.box((0.0, -1.16, z), (2.9, 0.16, 0.52), rot=(0.0, 0.0, 0.03)), 0)
    for z in (0.90, 1.85):
        geo.add(ug.box((-1.46, 0.0, z), (0.16, 2.5, 0.50), rot=(0.04, 0.0, 0.0)), 0)
    geo.add(ug.box((1.47, -0.35, 1.15), (0.16, 1.8, 0.50), rot=(0.22, 0.05, 0.05)), 0)
    geo.add(ug.box((1.50, 0.55, 0.72), (0.16, 1.5, 0.48), rot=(-0.35, 0.12, 0.08)), 0)
    geo.add(ug.box((-0.40, 1.62, 0.52), (2.6, 0.16, 0.50), rot=(1.15, 0.0, 0.12)), 0)
    geo.add(ug.box((0.65, 1.85, 0.16), (1.9, 0.45, 0.15), rot=(0.0, 0.0, -0.3)), 0)
    geo.add(ug.box((-0.90, -1.24, 1.45), (0.14, 0.14, 2.0), rot=(0.0, 0.72, 0.0)), 0)
    return finish_static(geo)


# ---------------------------------------------------------------------------
# Registry
# ---------------------------------------------------------------------------

ASSET_REGISTRY = [
    dict(key="ReefRock_Shelf_A", category="reef", builder=build_reef_rock_shelf_a, smooth=False, bevel=0.0, uv=0.11, pivot="base", lod1=True),
    dict(key="ReefRock_Shelf_B", category="reef", builder=build_reef_rock_shelf_b, smooth=False, bevel=0.0, uv=0.11, pivot="base", lod1=True),
    dict(key="ReefRock_Arch_A", category="reef", builder=build_reef_rock_arch_a, smooth=False, bevel=0.0, uv=0.11, pivot="base", lod1=True),
    dict(key="ReefRock_Boulder_A", category="reef", builder=build_reef_rock_boulder_a, smooth=False, bevel=0.0, uv=0.11, pivot="base", lod1=True),
    dict(key="Coral_Branching_A", category="coral", builder=build_coral_branching("Coral_Branching_A", 3, 4.8, 0.55, 2), smooth=True, bevel=0.0, uv=0.30, pivot="base", lod1=False),
    dict(key="Coral_Branching_B", category="coral", builder=build_coral_branching("Coral_Branching_B", 4, 5.6, 0.72, 2), smooth=True, bevel=0.0, uv=0.30, pivot="base", lod1=False),
    dict(key="Coral_SeaFan_A", category="coral", builder=build_coral_branching("Coral_SeaFan_A", 3, 6.2, 0.68, 3, mat="coral_fan", planar=True), smooth=True, bevel=0.0, uv=0.32, pivot="base", lod1=False),
    dict(key="Coral_Mound_A", category="coral", builder=build_coral_mound, smooth=True, bevel=0.0, uv=0.24, pivot="base", lod1=False),
    dict(key="Sponge_TubeCluster_A", category="coral", builder=build_sponge, smooth=True, bevel=0.0, uv=0.28, pivot="base", lod1=False),
    dict(key="Anemone_Cluster_A", category="coral", builder=build_anemone, smooth=True, bevel=0.0, uv=0.35, pivot="base", lod1=False),
    dict(key="Urchin_Cluster_A", category="coral", builder=build_urchin, smooth=True, bevel=0.0, uv=0.35, pivot="base", lod1=False),
    dict(key="ShellCluster_A", category="coral", builder=build_shell_cluster, smooth=True, bevel=0.0, uv=0.45, pivot="base", lod1=False),
    dict(key="Kelp_Cluster_A", category="kelp", builder=lambda lod=0: build_kelp_cluster("Kelp_Cluster_A", 7, (10.0, 16.0), (0.85, 1.25), 1.5, lod), smooth=True, bevel=0.0, uv=0.30, pivot="base", lod1=False),
    dict(key="Kelp_Cluster_B", category="kelp", builder=lambda lod=0: build_kelp_cluster("Kelp_Cluster_B", 9, (7.0, 12.0), (1.0, 1.45), 1.9, lod), smooth=True, bevel=0.0, uv=0.30, pivot="base", lod1=False),
    dict(key="Kelp_Blade_Single", category="kelp", builder=build_kelp_blade_single, smooth=True, bevel=0.0, uv=0.30, pivot="base", lod1=False),
    dict(key="Fish_Herring_A", category="fauna", builder=lambda lod=0: build_fish("Fish_Herring_A", lod), smooth=True, bevel=0.0, uv=0.50, pivot="centre", lod1=True),
    dict(key="Fish_Cod_A", category="fauna", builder=lambda lod=0: build_fish("Fish_Cod_A", lod), smooth=True, bevel=0.0, uv=0.50, pivot="centre", lod1=True),
    dict(key="Fish_Ling_A", category="fauna", builder=lambda lod=0: build_fish("Fish_Ling_A", lod), smooth=True, bevel=0.0, uv=0.50, pivot="centre", lod1=True),
    dict(key="Fish_Mackerel_A", category="fauna", builder=lambda lod=0: build_fish("Fish_Mackerel_A", lod), smooth=True, bevel=0.0, uv=0.50, pivot="centre", lod1=True),
    dict(key="Fish_Angler_A", category="fauna", builder=lambda lod=0: build_fish("Fish_Angler_A", lod), smooth=True, bevel=0.0, uv=0.50, pivot="centre", lod1=True),
    dict(key="Crab_A", category="fauna", builder=build_crab, smooth=True, bevel=0.0, uv=0.35, pivot="centre", lod1=False),
    dict(key="Lobster_A", category="fauna", builder=build_lobster, smooth=True, bevel=0.0, uv=0.35, pivot="centre", lod1=False),
    dict(key="WreckTimber_A", category="wreck", builder=build_wreck_timber, smooth=False, bevel=0.045, uv=0.16, pivot="base", lod1=False),
    dict(key="WreckRope_A", category="wreck", builder=build_wreck_rope, smooth=True, bevel=0.0, uv=0.55, pivot="base", lod1=False),
    dict(key="BrokenCrate_A", category="wreck", builder=build_broken_crate, smooth=False, bevel=0.045, uv=0.22, pivot="base", lod1=False),
]

# ---------------------------------------------------------------------------
# Blender scene helpers
# ---------------------------------------------------------------------------

TEX_PATHS = {}
MAT_CACHE = {}


def clear_scene():
    for obj in list(bpy.data.objects):
        bpy.data.objects.remove(obj, do_unlink=True)
    for mesh in list(bpy.data.meshes):
        bpy.data.meshes.remove(mesh)
    for mat in list(bpy.data.materials):
        bpy.data.materials.remove(mat)
    for img in list(bpy.data.images):
        bpy.data.images.remove(img)
    MAT_CACHE.clear()


def generate_all_textures():
    TEX_PATHS.clear()
    TEX_DIR.mkdir(parents=True, exist_ok=True)
    for key, spec in MAT_SPECS.items():
        paths = ug.generate_material_textures(key, spec, TEX_DIR, size=256)
        TEX_PATHS[key] = {k: p for k, p in paths.items()}
    print(f"[underwater] textures generated: {len(TEX_PATHS)} materials -> {TEX_DIR}", flush=True)


def get_material(key):
    if key in MAT_CACHE:
        return MAT_CACHE[key]
    mat = bpy.data.materials.new("UW_" + key)
    mat.use_nodes = True
    mat.use_backface_culling = True
    nt = mat.node_tree
    bsdf = nt.nodes.get("Principled BSDF")
    if bsdf is None:
        for node in nt.nodes:
            if node.type == "BSDF_PRINCIPLED":
                bsdf = node
                break
    spec = MAT_SPECS.get(key, SIMPLE_MATS.get(key, dict(base="#808080", rough=0.6)))
    rgb = ug.hex_rgb(spec["base"])
    bsdf.inputs["Base Color"].default_value = (float(rgb[0]), float(rgb[1]), float(rgb[2]), 1.0)
    bsdf.inputs["Metallic"].default_value = 0.0
    bsdf.inputs["Roughness"].default_value = float(spec.get("rough", 0.7))
    mat.diffuse_color = (float(rgb[0]), float(rgb[1]), float(rgb[2]), 1.0)
    if key in TEX_PATHS:
        paths = TEX_PATHS[key]
        alb = bpy.data.images.load(str(paths["albedo"]), check_existing=True)
        alb.colorspace_settings.name = "sRGB"
        col = nt.nodes.new("ShaderNodeTexImage")
        col.image = alb
        col.location = (-620, 320)
        nt.links.new(col.outputs["Color"], bsdf.inputs["Base Color"])

        nimg = bpy.data.images.load(str(paths["normal"]), check_existing=True)
        nimg.colorspace_settings.name = "Non-Color"
        ntex = nt.nodes.new("ShaderNodeTexImage")
        ntex.image = nimg
        ntex.location = (-620, -260)
        nmap = nt.nodes.new("ShaderNodeNormalMap")
        nmap.location = (-260, -260)
        nmap.inputs["Strength"].default_value = 1.0
        nt.links.new(ntex.outputs["Color"], nmap.inputs["Color"])
        nt.links.new(nmap.outputs["Normal"], bsdf.inputs["Normal"])

        rimg = bpy.data.images.load(str(paths["roughness"]), check_existing=True)
        rimg.colorspace_settings.name = "Non-Color"
        rtex = nt.nodes.new("ShaderNodeTexImage")
        rtex.image = rimg
        rtex.location = (-620, -640)
        sep = nt.nodes.new("ShaderNodeSeparateColor")
        sep.location = (-260, -640)
        nt.links.new(rtex.outputs["Color"], sep.inputs["Color"])
        nt.links.new(sep.outputs["Green"], bsdf.inputs["Roughness"])
    elif "emission" in spec and key in SIMPLE_MATS:
        try:
            bsdf.inputs["Emission Color"].default_value = (float(rgb[0]), float(rgb[1]), float(rgb[2]), 1.0)
            bsdf.inputs["Emission Strength"].default_value = float(spec["emission"])
        except Exception:
            pass
    MAT_CACHE[key] = mat
    return mat


def assign_box_uv(mesh, uv_scale):
    uv = mesh.uv_layers.new(name="UVMap")
    for poly in mesh.polygons:
        n = poly.normal
        ax, ay, az = abs(n.x), abs(n.y), abs(n.z)
        if ax >= ay and ax >= az:
            axis = 0
        elif ay >= az:
            axis = 1
        else:
            axis = 2
        for li in poly.loop_indices:
            co = mesh.vertices[mesh.loops[li].vertex_index].co
            if axis == 0:
                u, v = co.y, co.z
            elif axis == 1:
                u, v = co.x, co.z
            else:
                u, v = co.x, co.y
            uv.data[li].uv = (u * uv_scale, v * uv_scale)


def export_asset(key, entry, lod):
    name = key if lod == 0 else f"{key}_LOD1"
    geo = entry["builder"](lod)
    mesh = bpy.data.meshes.new(name + "_mesh")
    mesh.from_pydata(geo.verts, [], geo.faces)
    for poly, mi in zip(mesh.polygons, geo.fmat):
        poly.material_index = mi
    mesh.validate(verbose=False)
    mesh.update()
    obj = bpy.data.objects.new(name, mesh)
    bpy.context.scene.collection.objects.link(obj)
    for mk in geo.mats:
        mesh.materials.append(get_material(mk))

    bm = bmesh.new()
    bm.from_mesh(mesh)
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    bm.to_mesh(mesh)
    bm.free()
    mesh.update()

    bevel = float(entry.get("bevel", 0.0))
    if bevel > 0.0 and lod == 0:
        mod = obj.modifiers.new("UWBevel", "BEVEL")
        mod.width = bevel
        mod.segments = 1
        mod.limit_method = "ANGLE"
        mod.angle_limit = math.radians(38.0)
        mod.use_clamp_overlap = True
        bpy.context.view_layer.objects.active = obj
        obj.select_set(True)
        bpy.ops.object.modifier_apply(modifier=mod.name)

    mesh = obj.data
    assign_box_uv(mesh, float(entry.get("uv", 0.3)))
    for poly in mesh.polygons:
        poly.use_smooth = bool(entry.get("smooth", True))

    xs = [v.co.x for v in mesh.vertices]
    ys = [v.co.y for v in mesh.vertices]
    zs = [v.co.z for v in mesh.vertices]
    dims = {
        "x": round(max(xs) - min(xs), 3),
        "y": round(max(zs) - min(zs), 3),  # glTF Y = Blender Z
        "z": round(max(ys) - min(ys), 3),  # glTF Z = -Blender Y
    }
    tris = sum(max(len(p.vertices) - 2, 0) for p in mesh.polygons)
    verts = len(mesh.vertices)

    subdir = entry["category"]
    out_path = OUT_DIR / subdir / f"{name}.glb"
    out_path.parent.mkdir(parents=True, exist_ok=True)
    bpy.ops.object.select_all(action="DESELECT")
    obj.select_set(True)
    bpy.context.view_layer.objects.active = obj
    bpy.ops.export_scene.gltf(
        filepath=str(out_path),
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
    bpy.ops.object.select_all(action="DESELECT")
    bpy.data.objects.remove(obj, do_unlink=True)
    bpy.data.meshes.remove(mesh)

    data = out_path.read_bytes()
    rel = out_path.relative_to(OUT_DIR).as_posix()
    printed_mats = [mk for mk in geo.mats if mk in MAT_SPECS]
    textures = {}
    for mk in printed_mats:
        if mk in TEX_PATHS:
            for mapname in ("albedo", "normal", "roughness"):
                textures.setdefault(mapname, []).append(
                    TEX_PATHS[mk][mapname].relative_to(OUT_DIR).as_posix()
                )
    record = {
        "category": subdir,
        "file": rel,
        "lod": lod,
        "dimensions": dims,
        "pivot": entry["pivot"],
        "front": "-Z",
        "up": "+Y",
        "materials": list(geo.mats),
        "textures": textures,
        "triangles": int(tris),
        "vertices": int(verts),
        "glbBytes": len(data),
        "sha256": hashlib.sha256(data).hexdigest()[:16],
        "assetId": None,
    }
    print(
        f"[underwater] {name}: tris={tris} verts={verts} dims(x,y,z)={dims['x']}x{dims['y']}x{dims['z']} "
        f"zmin_blender={min(zs):.3f} glb={len(data) // 1024}KB",
        flush=True,
    )
    return record


def main(argv=None):
    if argv is None:
        argv = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
    parser = argparse.ArgumentParser()
    parser.add_argument("--only", default="", help="Comma-separated logical keys to build")
    parser.add_argument("--skip-textures", action="store_true")
    args = parser.parse_args(argv)
    only = {s.strip() for s in args.only.split(",") if s.strip()}

    OUT_DIR.mkdir(parents=True, exist_ok=True)
    clear_scene()
    if not args.skip_textures or not TEX_DIR.exists():
        generate_all_textures()
    else:
        for key, spec in MAT_SPECS.items():
            TEX_PATHS[key] = {
                "albedo": TEX_DIR / f"{key}_albedo.png",
                "normal": TEX_DIR / f"{key}_normal.png",
                "roughness": TEX_DIR / f"{key}_roughness.png",
            }

    assets = {}
    if only and MANIFEST_PATH.exists():
        try:
            assets = json.loads(MANIFEST_PATH.read_text(encoding="utf-8")).get("assets", {})
        except Exception:
            assets = {}

    built = 0
    for entry in ASSET_REGISTRY:
        key = entry["key"]
        if only and key not in only and f"{key}_LOD1" not in only:
            continue
        rec0 = export_asset(key, entry, 0)
        lods = {"0": rec0["file"]}
        rec1 = None
        if entry.get("lod1"):
            rec1 = export_asset(key, entry, 1)
            lods["1"] = rec1["file"]
            rec0["lod1File"] = rec1["file"]
        rec0["lods"] = lods
        rec0["assetId"] = None
        assets[key] = rec0
        if rec1 is not None:
            rec1["baseKey"] = key
            rec1["lods"] = {"1": rec1["file"]}
            assets[f"{key}_LOD1"] = rec1
        built += 1

    ordered = {k: assets[k] for k in sorted(assets.keys())}
    manifest = {
        "generator": "blender/underwater/build_underwater_assets.py",
        "launcher": "tools/gen_underwater_models.py",
        "generatedUtc": datetime.datetime.now(datetime.timezone.utc).strftime("%Y-%m-%dT%H:%M:%SZ"),
        "blenderVersion": bpy.app.version_string,
        "units": "studs",
        "coordinateSystem": {"up": "+Y", "front": "-Z", "handedness": "right-handed glTF"},
        "pivots": {
            "base": "grounded on min Y = 0, XY bbox centred on origin",
            "centre": "bbox centred on origin",
        },
        "categories": ["reef", "coral", "kelp", "fauna", "wreck"],
        "texturesDir": "textures",
        "textureNote": "Procedural tiling 256px PBR maps (albedo sRGB, tangent-space normal +Y, roughness) shared by material family and embedded in each GLB.",
        "uploadedAssetIdsAvailable": False,
        "uploadNote": "No non-Studio upload pipeline exists in this repo (uploads go through Studio MCP open_cloud_invoke, which this generator must not call). assetId is null; upload local GLB files and fill assetId before runtime switches off local files.",
        "logicalKeyCount": len([k for k in ordered if not k.endswith("_LOD1")]),
        "fileCount": len(ordered),
        "assets": ordered,
    }
    MANIFEST_PATH.write_text(json.dumps(manifest, indent=2) + "\n", encoding="utf-8")
    print(
        f"[underwater] DONE built={built} manifest_entries={len(ordered)} -> {MANIFEST_PATH}",
        flush=True,
    )


if __name__ == "__main__":
    main()
