"""Pure-Python low-poly geometry + procedural PBR texture helpers.

No bpy / PIL dependency: safe to import from Blender's bundled Python or
system Python. All coordinates are Blender space (Z up, front = +Y so that
glTF export with +Y up yields front = -Z, up = +Y).
"""

from __future__ import annotations

import math
import struct
import zlib
from pathlib import Path

import numpy as np

# ---------------------------------------------------------------------------
# Small vector helpers (tuples / mathutils-free math)
# ---------------------------------------------------------------------------

def vadd(a, b):
    return (a[0] + b[0], a[1] + b[1], a[2] + b[2])


def vsub(a, b):
    return (a[0] - b[0], a[1] - b[1], a[2] - b[2])


def vmul(a, s):
    return (a[0] * s, a[1] * s, a[2] * s)


def vdot(a, b):
    return a[0] * b[0] + a[1] * b[1] + a[2] * b[2]


def vcross(a, b):
    return (
        a[1] * b[2] - a[2] * b[1],
        a[2] * b[0] - a[0] * b[2],
        a[0] * b[1] - a[1] * b[0],
    )


def vlen(a):
    return math.sqrt(max(vdot(a, a), 0.0))


def vnorm(a):
    length = vlen(a)
    if length < 1e-9:
        return (0.0, 0.0, 1.0)
    return (a[0] / length, a[1] / length, a[2] / length)


def vlerp(a, b, t):
    return (a[0] + (b[0] - a[0]) * t, a[1] + (b[1] - a[1]) * t, a[2] + (b[2] - a[2]) * t)


def rot_x(p, a):
    c, s = math.cos(a), math.sin(a)
    return (p[0], p[1] * c - p[2] * s, p[1] * s + p[2] * c)


def rot_y(p, a):
    c, s = math.cos(a), math.sin(a)
    return (p[0] * c + p[2] * s, p[1], -p[0] * s + p[2] * c)


def rot_z(p, a):
    c, s = math.cos(a), math.sin(a)
    return (p[0] * c - p[1] * s, p[0] * s + p[1] * c, p[2])


def rot_axis(p, axis, a):
    """Rodrigues rotation of p around unit axis by angle a."""
    ax = vnorm(axis)
    c, s = math.cos(a), math.sin(a)
    d = vdot(ax, p)
    cr = vcross(ax, p)
    return (
        p[0] * c + cr[0] * s + ax[0] * d * (1 - c),
        p[1] * c + cr[1] * s + ax[1] * d * (1 - c),
        p[2] * c + cr[2] * s + ax[2] * d * (1 - c),
    )


# ---------------------------------------------------------------------------
# Geometry accumulator
# ---------------------------------------------------------------------------

class Geo:
    """Vertex/face accumulator with per-face material slot indices."""

    def __init__(self, materials):
        self.mats = list(materials)
        self.verts = []
        self.faces = []
        self.fmat = []
        self.face_groups = []  # optional tag per face (e.g. 'eye')

    def add(self, vf, mat=0, tag=""):
        verts, faces = vf
        off = len(self.verts)
        self.verts.extend((float(v[0]), float(v[1]), float(v[2])) for v in verts)
        for f in faces:
            self.faces.append(tuple(int(i) + off for i in f))
            self.fmat.append(mat)
            self.face_groups.append(tag)

    def bounds(self):
        xs = [v[0] for v in self.verts]
        ys = [v[1] for v in self.verts]
        zs = [v[2] for v in self.verts]
        return (min(xs), min(ys), min(zs)), (max(xs), max(ys), max(zs))

    def translate(self, dx, dy, dz):
        self.verts = [(v[0] + dx, v[1] + dy, v[2] + dz) for v in self.verts]

    def ground_and_center_xy(self):
        lo, hi = self.bounds()
        self.translate(-(lo[0] + hi[0]) * 0.5, -(lo[1] + hi[1]) * 0.5, -lo[2])
        return self

    def center_all(self):
        lo, hi = self.bounds()
        self.translate(
            -(lo[0] + hi[0]) * 0.5,
            -(lo[1] + hi[1]) * 0.5,
            -(lo[2] + hi[2]) * 0.5,
        )
        return self


# ---------------------------------------------------------------------------
# Primitives
# ---------------------------------------------------------------------------

def make_icosphere(subdiv=1):
    t = (1.0 + math.sqrt(5.0)) * 0.5
    raw = [
        (-1, t, 0), (1, t, 0), (-1, -t, 0), (1, -t, 0),
        (0, -1, t), (0, 1, t), (0, -1, -t), (0, 1, -t),
        (t, 0, -1), (t, 0, 1), (-t, 0, -1), (-t, 0, 1),
    ]
    verts = [vnorm(v) for v in raw]
    faces = [
        (0, 11, 5), (0, 5, 1), (0, 1, 7), (0, 7, 10), (0, 10, 11),
        (1, 5, 9), (5, 11, 4), (11, 10, 2), (10, 7, 6), (7, 1, 8),
        (3, 9, 4), (3, 4, 2), (3, 2, 6), (3, 6, 8), (3, 8, 9),
        (4, 9, 5), (2, 4, 11), (6, 2, 10), (8, 6, 7), (9, 8, 1),
    ]
    for _ in range(subdiv):
        cache = {}
        new_faces = []

        def mid(a, b):
            key = (a, b) if a < b else (b, a)
            if key not in cache:
                p = vnorm(vadd(verts[a], verts[b]))
                cache[key] = len(verts)
                verts.append(p)
            return cache[key]

        for a, b, c in faces:
            ab, bc, ca = mid(a, b), mid(b, c), mid(c, a)
            new_faces.extend([
                (a, ab, ca), (b, bc, ab), (c, ca, bc), (ab, bc, ca),
            ])
        faces = new_faces
    return verts, faces


def _noise3(d, ph):
    x, y, z = d
    return (
        math.sin(x * 3.1 + ph[0]) * math.cos(y * 2.7 + ph[1])
        + 0.60 * math.sin(z * 4.3 + ph[2] + x * 1.9)
        + 0.35 * math.cos(y * 6.1 + ph[3] + z * 2.3)
        + 0.25 * math.sin(x * 8.3 + ph[4] + y * 3.7)
    ) / 2.2


def blob(
    size,
    center=(0.0, 0.0, 0.0),
    subdiv=2,
    rng=None,
    amp=0.22,
    flat=0.34,
    rot=(0.0, 0.0, 0.0),
    ground=True,
    base_z=0.0,
):
    """Icosphere shaped/displaced into a rock or organic lobe.

    ground=True clamps the lobe's local minimum to z=base_z and squashes the
    bottom flat fraction so it sits cleanly on the seabed. ground=False keeps
    the lobe centred on center.
    """
    vs, fs = make_icosphere(subdiv)
    ph = rng.uniform(0.0, 2.0 * math.pi, 5) if rng is not None else np.zeros(5)
    sx, sy, sz = size[0] * 0.5, size[1] * 0.5, size[2] * 0.5
    pts = []
    for x, y, z in vs:
        n = _noise3((x, y, z), ph)
        r = 1.0 + amp * n
        p = (x * sx * r, y * sy * r, z * sz * r)
        if rot[0]:
            p = rot_x(p, rot[0])
        if rot[1]:
            p = rot_y(p, rot[1])
        if rot[2]:
            p = rot_z(p, rot[2])
        pts.append(p)
    if ground:
        minz = min(p[2] for p in pts)
        pts = [(p[0], p[1], p[2] - minz) for p in pts]
        lim = max(flat * size[2], 1e-3)
        if flat > 0.0:
            pts = [
                (p[0], p[1], p[2] * (p[2] / lim) if p[2] < lim else p[2])
                for p in pts
            ]
        pts = [(p[0] + center[0], p[1] + center[1], p[2] + base_z) for p in pts]
    else:
        pts = [(p[0] + center[0], p[1] + center[1], p[2] + center[2]) for p in pts]
    return pts, fs


def uv_sphere(center, radius, u=8, v=5, scale=(1.0, 1.0, 1.0)):
    verts = [(0.0, 0.0, 1.0)]
    for i in range(1, v):
        theta = math.pi * i / v
        st, ct = math.sin(theta), math.cos(theta)
        for k in range(u):
            phi = 2.0 * math.pi * k / u
            verts.append((st * math.cos(phi), st * math.sin(phi), ct))
    bottom = len(verts)
    verts.append((0.0, 0.0, -1.0))
    faces = []
    for k in range(u):
        faces.append((0, 1 + k, 1 + (k + 1) % u))
    for i in range(v - 2):
        r0 = 1 + i * u
        r1 = r0 + u
        for k in range(u):
            faces.append((r0 + k, r1 + k, r1 + (k + 1) % u, r0 + (k + 1) % u))
    last = 1 + (v - 2) * u
    for k in range(u):
        faces.append((bottom, last + (k + 1) % u, last + k))
    out = [
        (
            center[0] + x * radius * scale[0],
            center[1] + y * radius * scale[1],
            center[2] + z * radius * scale[2],
        )
        for x, y, z in verts
    ]
    return out, faces


def tube_path(points, radii, sides=6, cap_start=True, cap_end=True):
    """Tapered tube along a polyline with parallel-transport frames."""
    pts = [tuple(float(c) for c in p) for p in points]
    n = len(pts)
    if n < 2:
        raise ValueError("tube_path needs >= 2 points")
    if not isinstance(radii, (list, tuple)):
        radii = [radii] * n
    rings = []
    prev_u = None
    for i, p in enumerate(pts):
        if i == 0:
            t = vnorm(vsub(pts[1], pts[0]))
        elif i == n - 1:
            t = vnorm(vsub(pts[-1], pts[-2]))
        else:
            t = vnorm(vsub(pts[i + 1], pts[i - 1]))
        if prev_u is None:
            ref = (0.0, 0.0, 1.0) if abs(t[2]) < 0.9 else (1.0, 0.0, 0.0)
            u = vnorm(vcross(t, ref))
            v = vnorm(vcross(t, u))
        else:
            proj = vsub(prev_u, vmul(t, vdot(prev_u, t)))
            u = vnorm(proj) if vlen(proj) > 1e-5 else vnorm(vcross(t, (1.0, 0.0, 0.0)))
            v = vnorm(vcross(t, u))
        prev_u = u
        r = radii[i]
        ring = []
        for k in range(sides):
            a = 2.0 * math.pi * k / sides
            ca, sa = math.cos(a) * r, math.sin(a) * r
            ring.append((
                p[0] + u[0] * ca + v[0] * sa,
                p[1] + u[1] * ca + v[1] * sa,
                p[2] + u[2] * ca + v[2] * sa,
            ))
        rings.append(ring)
    verts = []
    for ring in rings:
        verts.extend(ring)
    faces = []
    for i in range(n - 1):
        for k in range(sides):
            a = i * sides + k
            b = i * sides + (k + 1) % sides
            c = (i + 1) * sides + (k + 1) % sides
            d = (i + 1) * sides + k
            faces.append((a, b, c, d))
    if cap_start:
        ci = len(verts)
        verts.append(pts[0])
        for k in range(sides):
            faces.append((ci, (k + 1) % sides, k))
    if cap_end:
        ci = len(verts)
        verts.append(pts[-1])
        base = (n - 1) * sides
        for k in range(sides):
            faces.append((ci, base + k, base + (k + 1) % sides))
    return verts, faces


def hollow_tube(center, r_base, r_top, height, wall, sides=8, lean=(0.0, 0.0)):
    """Sponge tube: outer wall, rolled rim, inner cavity with a floor."""
    cx, cy = center[0], center[1]

    def cx_at(z):
        r = z / max(height, 1e-6)
        return (cx + lean[0] * r, cy + lean[1] * r)

    levels = [
        (r_base, 0.0),
        (r_base + (r_top - r_base) * 0.55, height * 0.5),
        (r_top, height),
        (max(r_top - wall, 0.14), height),
        (max(r_top - wall * 1.18, 0.12), max(height - wall * 2.8, 0.22)),
    ]
    rings = []
    for r, z in levels:
        ox, oy = cx_at(z)
        rings.append([
            (ox + math.cos(2.0 * math.pi * k / sides) * r,
             oy + math.sin(2.0 * math.pi * k / sides) * r,
             z)
            for k in range(sides)
        ])
    verts = []
    for ring in rings:
        verts.extend(ring)
    faces = []
    for i in range(len(rings) - 1):
        for k in range(sides):
            a = i * sides + k
            b = i * sides + (k + 1) % sides
            c = (i + 1) * sides + (k + 1) % sides
            d = (i + 1) * sides + k
            faces.append((a, b, c, d))
    # bottom cap (outer) and inner floor cap
    bot = len(verts)
    verts.append((cx, cy, 0.0))
    for k in range(sides):
        faces.append((bot, (k + 1) % sides, k))
    top = len(verts)
    ox, oy = cx_at(levels[-1][1])
    verts.append((ox, oy, levels[-1][1]))
    base = (len(rings) - 1) * sides
    for k in range(sides):
        faces.append((top, base + k, base + (k + 1) % sides))
    return verts, faces


def prism(poly, offset):
    """Extrude a (convex/simple) planar polygon by ±offset into a closed solid."""
    n = len(poly)
    off = tuple(offset)
    verts = [vadd(p, off) for p in poly] + [vsub(p, off) for p in poly]
    faces = [tuple(range(n)), tuple(range(2 * n - 1, n - 1, -1))]
    for i in range(n):
        j = (i + 1) % n
        faces.append((i, j, n + j, n + i))
    return verts, faces


def tri_prism(a, b, c, offset):
    return prism([a, b, c], offset)


def box(center, size, rot=(0.0, 0.0, 0.0)):
    """Axis-aligned box with optional XYZ Euler rotation (bevel via modifier)."""
    hx, hy, hz = size[0] * 0.5, size[1] * 0.5, size[2] * 0.5
    raw = [
        (-hx, -hy, -hz), (hx, -hy, -hz), (hx, hy, -hz), (-hx, hy, -hz),
        (-hx, -hy, hz), (hx, -hy, hz), (hx, hy, hz), (-hx, hy, hz),
    ]
    verts = []
    for p in raw:
        if rot[0]:
            p = rot_x(p, rot[0])
        if rot[1]:
            p = rot_y(p, rot[1])
        if rot[2]:
            p = rot_z(p, rot[2])
        verts.append((p[0] + center[0], p[1] + center[1], p[2] + center[2]))
    faces = [
        (0, 3, 2, 1), (4, 5, 6, 7),
        (0, 1, 5, 4), (1, 2, 6, 5), (2, 3, 7, 6), (3, 0, 4, 7),
    ]
    return verts, faces


def ribbon(base, height, width, rng, lean=(0.0, 0.0), twist=0.9,
           segs=10, thick=0.05, phase=0.0, sway=0.35):
    """Twisted kelp blade: thin closed 4-vertex ribbon swept along a curve."""
    centers = []
    for i in range(segs + 1):
        t = i / segs
        x = base[0] + lean[0] * (t ** 1.55) + sway * math.sin(t * 3.0 + phase) * t
        y = base[1] + lean[1] * (t ** 1.55) + sway * 0.7 * math.cos(t * 2.4 + phase) * t
        z = base[2] + height * t
        centers.append((x, y, z))
    rings = []
    for i, c in enumerate(centers):
        t = i / segs
        if i == 0:
            tan = vsub(centers[1], centers[0])
        elif i == segs:
            tan = vsub(centers[-1], centers[-2])
        else:
            tan = vsub(centers[i + 1], centers[i - 1])
        tan = vnorm(tan)
        ang = twist * (0.35 + t * 1.35) + phase
        lat = (math.cos(ang), math.sin(ang), 0.0)
        lat = vnorm(vsub(lat, vmul(tan, vdot(lat, tan))))
        nor = vnorm(vcross(tan, lat))
        w = width * (0.30 + 0.70 * math.sin(math.pi * (0.10 + 0.86 * t))) * (1.0 - 0.72 * t ** 3)
        w = max(w, 0.06)
        th = thick * (1.0 - 0.55 * t ** 2)
        hw, ht = w * 0.5, th * 0.5
        ring = [
            vadd(c, vadd(vmul(lat, hw), vmul(nor, ht))),
            vadd(c, vadd(vmul(lat, -hw), vmul(nor, ht))),
            vadd(c, vadd(vmul(lat, -hw), vmul(nor, -ht))),
            vadd(c, vadd(vmul(lat, hw), vmul(nor, -ht))),
        ]
        rings.append(ring)
    verts = []
    for ring in rings:
        verts.extend(ring)
    faces = []
    for i in range(segs):
        for k in range(4):
            a = i * 4 + k
            b = i * 4 + (k + 1) % 4
            c = (i + 1) * 4 + (k + 1) % 4
            d = (i + 1) * 4 + k
            faces.append((a, b, c, d))
    faces.append((0, 1, 2, 3))
    base_i = segs * 4
    faces.append((base_i + 3, base_i + 2, base_i + 1, base_i))
    return verts, faces


def loft_rings(rings, cap_start=True, cap_end=True):
    """Closed lofted tube from explicit rings (each same vertex count)."""
    sides = len(rings[0])
    n = len(rings)
    verts = []
    for ring in rings:
        verts.extend(ring)
    faces = []
    for i in range(n - 1):
        for k in range(sides):
            a = i * sides + k
            b = i * sides + (k + 1) % sides
            c = (i + 1) * sides + (k + 1) % sides
            d = (i + 1) * sides + k
            faces.append((a, b, c, d))
    if cap_start:
        ci = len(verts)
        cen = tuple(sum(p[j] for p in rings[0]) / sides for j in range(3))
        verts.append(cen)
        for k in range(sides):
            faces.append((ci, (k + 1) % sides, k))
    if cap_end:
        ci = len(verts)
        cen = tuple(sum(p[j] for p in rings[-1]) / sides for j in range(3))
        verts.append(cen)
        base = (n - 1) * sides
        for k in range(sides):
            faces.append((ci, base + k, base + (k + 1) % sides))
    return verts, faces


# ---------------------------------------------------------------------------
# Deterministic procedural PBR texture generation (PNG via zlib, no PIL)
# ---------------------------------------------------------------------------

def write_png(path, arr):
    """Write HxWx3 uint8 array to an 8-bit RGB PNG."""
    path = Path(path)
    arr = np.ascontiguousarray(arr, dtype=np.uint8)
    h, w, _ = arr.shape
    raw = bytearray()
    for y in range(h):
        raw.append(0)
        raw.extend(arr[y].tobytes())

    def chunk(tag, data):
        c = struct.pack(">I", len(data)) + tag + data
        return c + struct.pack(">I", zlib.crc32(tag + data) & 0xFFFFFFFF)

    ihdr = struct.pack(">IIBBBBB", w, h, 8, 2, 0, 0, 0)
    png = b"\x89PNG\r\n\x1a\n" + chunk(b"IHDR", ihdr)
    png += chunk(b"IDAT", zlib.compress(bytes(raw), 6))
    png += chunk(b"IEND", b"")
    path.write_bytes(png)


def _periodic_noise(size, rng, freqs=(2, 4, 8), weights=None):
    yy, xx = np.mgrid[0:size, 0:size].astype(np.float32) / float(size)
    out = np.zeros((size, size), np.float32)
    for idx, f in enumerate(freqs):
        w = weights[idx] if weights else 1.0 / ((idx + 1) ** 0.7)
        for _ in range(3):
            kx = int(rng.integers(-f, f + 1))
            ky = int(rng.integers(-f, f + 1))
            if kx == 0 and ky == 0:
                kx = 1
            ph = float(rng.uniform(0.0, 2.0 * math.pi))
            out += w * np.sin(2.0 * math.pi * (kx * xx + ky * yy) + ph)
    peak = float(np.abs(out).max()) + 1e-6
    return out / peak


def hex_rgb(h):
    h = h.lstrip("#")
    return np.array([int(h[i:i + 2], 16) for i in (0, 2, 4)], np.float32) / 255.0


def generate_material_textures(key, spec, tex_dir, size=256):
    """Return dict of albedo/normal/roughness paths for one material key."""
    tex_dir = Path(tex_dir)
    tex_dir.mkdir(parents=True, exist_ok=True)
    rng = np.random.default_rng(zlib.crc32(key.encode("utf-8")))
    two_pi = 2.0 * math.pi
    yy, xx = np.mgrid[0:size, 0:size].astype(np.float32) / float(size)
    n1 = _periodic_noise(size, rng, (2, 4, 8))
    n2 = _periodic_noise(size, rng, (4, 8, 16))
    n3 = _periodic_noise(size, rng, (8, 16, 32))
    base = hex_rgb(spec["base"])
    pat = spec["pattern"]
    height = 0.45 * n1 + 0.35 * n2 + 0.20 * n3

    if pat == "rock":
        ridge = np.clip(1.0 - np.abs(n2) * 1.9, 0.0, 1.0) ** 6
        val = (0.82 + 0.20 * n1 + 0.10 * n3) * (1.0 - 0.40 * ridge)
        col = base[None, None, :] * val[..., None]
        col += rng.normal(0.0, 0.022, (size, size, 1)).astype(np.float32)
        height = height * 0.6 + ridge * 0.5
    elif pat == "coral":
        pores = np.clip(np.sin(two_pi * xx * 14 + 2.0 * n1) * np.sin(two_pi * yy * 14 + 2.0 * n2), 0.0, 1.0) ** 3
        val = 0.86 + 0.18 * n1 - 0.24 * pores
        col = base[None, None, :] * val[..., None] + np.array([0.025, 0.008, 0.004], np.float32) * n3[..., None]
        height = height - pores * 0.35
    elif pat == "fan":
        stri = 0.5 + 0.5 * np.sin(two_pi * (xx * 9 + 0.6 * n1))
        val = 0.78 + 0.20 * n2 + 0.14 * stri
        col = base[None, None, :] * val[..., None]
        height = height + stri * 0.25
    elif pat == "mound":
        ridges = 0.5 + 0.5 * np.sin(two_pi * (xx * 4 + yy * 3) + 2.4 * n1)
        val = 0.74 + 0.28 * ridges + 0.10 * n2
        col = base[None, None, :] * val[..., None]
        height = ridges * 0.7 + height * 0.4
    elif pat == "sponge":
        holes = np.clip(np.sin(two_pi * xx * 8 + 1.5 * n1) * np.sin(two_pi * yy * 8 + 1.5 * n2), 0.0, 1.0) ** 4
        val = 0.90 + 0.15 * n1 - 0.38 * holes
        col = base[None, None, :] * val[..., None]
        height = height - holes * 0.6
    elif pat == "shell":
        growth = 0.5 + 0.5 * np.sin(two_pi * (yy * 7 + 0.4 * xx) + 0.8 * n1)
        val = 0.82 + 0.14 * n2 + 0.10 * growth
        col = base[None, None, :] * val[..., None]
        height = height + growth * 0.3
    elif pat == "kelp":
        streak = 0.5 + 0.5 * np.sin(two_pi * (xx * 5 + 0.35 * n1))
        val = 0.72 + 0.30 * streak + 0.14 * n2
        col = base[None, None, :] * val[..., None]
        height = streak * 0.6 + height * 0.3
    elif pat == "chitin":
        cells = np.clip(np.sin(two_pi * xx * 10 + 3.0 * n1) * np.sin(two_pi * yy * 10 + 3.0 * n2), 0.0, 1.0) ** 3
        val = 0.86 + 0.16 * n1 + 0.10 * n3 - 0.18 * cells
        col = base[None, None, :] * val[..., None]
        col += np.array([0.03, 0.012, 0.006], np.float32) * cells[..., None]
        height = height * 0.7 - cells * 0.2
    elif pat == "scales":
        sc = 0.5 + 0.5 * np.sin(two_pi * (yy * 14 + 0.5 * np.sin(two_pi * xx * 7))) * np.sin(two_pi * xx * 14)
        val = 0.80 + 0.18 * n1 + 0.15 * sc
        col = base[None, None, :] * val[..., None]
        height = sc * 0.5 + height * 0.35
    elif pat == "mottled":
        val = 0.72 + 0.34 * n1 + 0.18 * n2
        col = base[None, None, :] * val[..., None]
        col += n3[..., None] * np.array([0.028, 0.026, 0.018], np.float32)
    elif pat == "mackerel":
        bars = 0.5 + 0.5 * np.sin(two_pi * (xx * 2 + yy * 7) + 1.8 * np.sin(two_pi * yy * 2))
        dark = np.clip((bars - 0.45) * 3.0, 0.0, 1.0)
        val = 0.88 + 0.16 * n1
        col = base[None, None, :] * val[..., None] * (1.0 - 0.58 * dark[..., None])
        col += n2[..., None] * 0.028
        height = height * 0.6 + dark * 0.2
    elif pat == "wood":
        grain = 0.5 + 0.5 * np.sin(two_pi * (yy * 3 + xx * 1 + 0.8 * n1))
        val = 0.70 + 0.32 * grain + 0.14 * n2
        col = base[None, None, :] * val[..., None]
        height = grain * 0.65 + height * 0.3
    elif pat == "rope":
        twist = 0.5 + 0.5 * np.sin(two_pi * (xx * 3 + yy * 2) + 0.6 * n1)
        val = 0.68 + 0.38 * twist + 0.12 * n2
        col = base[None, None, :] * val[..., None]
        height = twist * 0.7 + height * 0.35
    else:  # organic / generic
        val = 0.88 + 0.16 * n1 + 0.08 * n2
        col = base[None, None, :] * val[..., None]
        height = height * 0.7 + n2 * 0.2

    col = np.clip(col, 0.0, 1.0)
    albedo = (col * 255.0 + 0.5).astype(np.uint8)

    # Tangent-space normal map (OpenGL +Y) from periodic height field.
    strength = float(spec.get("normal_strength", 1.0))
    dx = (np.roll(height, -1, axis=1) - np.roll(height, 1, axis=1)) * strength * 2.2
    dy = (np.roll(height, -1, axis=0) - np.roll(height, 1, axis=0)) * strength * 2.2
    nx, ny, nz = -dx, -dy, np.ones_like(height)
    inv = 1.0 / np.sqrt(nx * nx + ny * ny + nz * nz)
    normal = np.stack([
        (nx * inv * 0.5 + 0.5) * 255.0,
        (ny * inv * 0.5 + 0.5) * 255.0,
        (nz * inv * 0.5 + 0.5) * 255.0,
    ], axis=-1).astype(np.uint8)

    rough_base = float(spec.get("rough", 0.75))
    rough = np.clip(rough_base + 0.10 * n2 + 0.05 * n3, 0.15, 0.98)
    rough_rgb = np.repeat((rough * 255.0 + 0.5).astype(np.uint8)[..., None], 3, axis=2)

    albedo_path = tex_dir / f"{key}_albedo.png"
    normal_path = tex_dir / f"{key}_normal.png"
    rough_path = tex_dir / f"{key}_roughness.png"
    write_png(albedo_path, albedo)
    write_png(normal_path, normal)
    write_png(rough_path, rough_rgb)
    return {"albedo": albedo_path, "normal": normal_path, "roughness": rough_path}
