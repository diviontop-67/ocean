#!/usr/bin/env python3
"""Generate an original procedural 1024x1024 RGBA lunar disc texture for the
Tempest Tide title skybox (Sky.MoonTextureId).

Output: assets/sky_moon/StormMoon_1024.png
- neutral grey, slightly warm regolith
- darker maria basins
- many crater rings (bowl + bright rim) distributed on the sphere
- soft limb (edge) shading
- transparent outside the disc (alpha 0), NO baked glow/halo or black backdrop
"""
from __future__ import annotations

import math
from pathlib import Path

import numpy as np
from PIL import Image

ROOT = Path(__file__).resolve().parent.parent
OUT = ROOT / "assets" / "sky_moon" / "StormMoon_1024.png"

SIZE = 1024
NOISE_SIZE = 384
RNG = np.random.default_rng(20261222)


def smoothstep(a, b, x):
    t = np.clip((x - a) / (b - a), 0.0, 1.0)
    return t * t * (3.0 - 2.0 * t)


_LATTICES = {}


def _lattice(seed: int) -> np.ndarray:
    lat = _LATTICES.get(seed)
    if lat is None:
        lat = np.random.default_rng(seed).random((24, 24, 24)).astype(np.float32)
        _LATTICES[seed] = lat
    return lat


def value_noise_3d(p: np.ndarray, seed: int) -> np.ndarray:
    """Smooth 3D value noise evaluated at unit-sphere points p (..., 3)."""
    lattice = _lattice(seed)
    n = lattice.shape[0]
    q = p * 6.0
    i = np.floor(q).astype(np.int64)
    f = (q - i).astype(np.float32)
    u = f * f * (3.0 - 2.0 * f)

    ix = i[..., 0] % n
    iy = i[..., 1] % n
    iz = i[..., 2] % n
    ix1 = (ix + 1) % n
    iy1 = (iy + 1) % n
    iz1 = (iz + 1) % n
    ux, uy, uz = u[..., 0], u[..., 1], u[..., 2]

    c000 = lattice[ix, iy, iz]
    c100 = lattice[ix1, iy, iz]
    c010 = lattice[ix, iy1, iz]
    c110 = lattice[ix1, iy1, iz]
    c001 = lattice[ix, iy, iz1]
    c101 = lattice[ix1, iy, iz1]
    c011 = lattice[ix, iy1, iz1]
    c111 = lattice[ix1, iy1, iz1]

    x00 = c000 + (c100 - c000) * ux
    x10 = c010 + (c110 - c010) * ux
    x01 = c001 + (c101 - c001) * ux
    x11 = c011 + (c111 - c011) * ux
    y0 = x00 + (x10 - x00) * uy
    y1 = x01 + (x11 - x01) * uy
    return y0 + (y1 - y0) * uz


def fbm(p: np.ndarray, seed: int, octaves: int = 5) -> np.ndarray:
    total = np.zeros(p.shape[:-1], dtype=np.float32)
    amp = 1.0
    norm = 0.0
    freq_seed = seed
    for _ in range(octaves):
        total += amp * value_noise_3d(p, freq_seed)
        norm += amp
        amp *= 0.5
        freq_seed += 101
    return total / norm


def upscale_noise(arr: np.ndarray) -> np.ndarray:
    im = Image.fromarray(arr.astype(np.float32), mode="F")
    return np.asarray(im.resize((SIZE, SIZE), Image.Resampling.BICUBIC), dtype=np.float32)


def sphere_samples(size: int):
    yy, xx = np.mgrid[0:size, 0:size].astype(np.float32)
    cx = cy = (size - 1) * 0.5
    u = (xx - cx) / (size * 0.5 - 6.0)
    v = (yy - cy) / (size * 0.5 - 6.0)
    r2 = u * u + v * v
    r = np.sqrt(np.clip(r2, 0.0, 1.0))
    nz = np.sqrt(np.clip(1.0 - r2, 0.0, 1.0))
    return u, v, r, nz, np.stack([u, -v, nz], axis=-1).astype(np.float32)


def main() -> None:
    OUT.parent.mkdir(parents=True, exist_ok=True)
    u, v, r, nz, sphere = sphere_samples(SIZE)
    us, vs, rs, nzs, sphere_s = sphere_samples(NOISE_SIZE)

    lum = np.full((SIZE, SIZE), 0.80, dtype=np.float32)

    # Multi-scale regolith mottling (computed at NOISE_SIZE then bicubic upscaled).
    f_hi = upscale_noise(fbm(sphere_s * 5.0, 11, octaves=3))
    f_mid = fbm(sphere_s * 1.6, 23, octaves=3)
    f_lo = fbm(sphere_s * 0.7, 37, octaves=3)
    lum += (f_hi - 0.5) * 0.10
    lum += (upscale_noise(f_mid) - 0.5) * 0.09
    lum += (upscale_noise(f_lo) - 0.5) * 0.07

    # Maria: large dark basaltic basins biased toward the upper-left / center.
    basin = fbm(sphere_s * 0.72 + np.array([0.35, 0.10, 0.0], dtype=np.float32), 71, octaves=3)
    basin_bias = 0.06 + 0.10 * np.clip(0.55 - sphere[..., 0] * 0.35 + sphere[..., 1] * 0.20, 0.0, 1.0)
    maria_mask = upscale_noise(smoothstep(0.50, 0.63, basin + 0.0))
    maria_mask = np.clip(maria_mask + basin_bias * smoothstep(0.40, 0.55, upscale_noise(basin)), 0.0, 1.0)
    maria_detail = 0.86 + (f_hi - 0.5) * 0.14
    lum = lum * (1.0 - 0.30 * maria_mask * maria_detail)

    # Craters: random points on the visible hemisphere, angular radii (degrees).
    # Evaluated only inside each crater's local pixel window for speed.
    cx = cy = (SIZE - 1) * 0.5
    disc_r = SIZE * 0.5 - 6.0

    def stamp_crater(x, y, z, ang_deg, depth, brightness, ejecta_amt, add_ray):
        ang = math.radians(ang_deg)
        px = cx + x * disc_r
        py = cy - y * disc_r
        # Screen-space radius: tan(ang) projected + perspective slack.
        rad_px = disc_r * math.tan(min(ang * 1.9, 1.15)) + 3.0
        x0 = max(0, int(px - rad_px))
        x1 = min(SIZE, int(px + rad_px) + 1)
        y0 = max(0, int(py - rad_px))
        y1 = min(SIZE, int(py + rad_px) + 1)
        if x1 <= x0 or y1 <= y0:
            return
        sp = sphere[y0:y1, x0:x1]
        cosd = np.clip(sp[..., 0] * x + sp[..., 1] * y + sp[..., 2] * z, -1.0, 1.0)
        d = np.arccos(cosd)
        t = d / ang
        patch = lum[y0:y1, x0:x1]
        bowl = 1.0 - smoothstep(0.55, 1.0, t)
        rim = np.exp(-((t - 1.0) / 0.17) ** 2)
        patch -= depth * bowl * (1.0 - 0.35 * smoothstep(0.0, 0.55, t))
        patch += brightness * rim
        if add_ray:
            ejecta = np.exp(-((t - 1.5) / 0.5) ** 2)
            patch += 0.05 * ejecta_amt * ejecta
        elif ejecta_amt > 0:
            ejecta = np.exp(-((t - 1.42) / 0.42) ** 2)
            patch += 0.02 * ejecta_amt * ejecta

    for _ in range(240):
        while True:
            x, y, z = RNG.normal(size=3)
            n = math.sqrt(x * x + y * y + z * z)
            x, y, z = x / n, y / n, z / n
            if z > 0.12:
                break
        ang_deg = float(np.clip(RNG.gamma(2.1, 1.35), 0.45, 11.5))
        stamp_crater(x, y, z, ang_deg, 0.13 + 0.10 * RNG.random(), 0.08 + 0.11 * RNG.random(), RNG.random(), False)

    # A couple of prominent ray craters for character (subtle, no glow).
    for (rx, ry, rz, ang_deg, strength) in [
        (-0.34, 0.42, 0.84, 4.2, 1.0),
        (0.46, -0.30, 0.83, 2.6, 0.7),
    ]:
        rl = math.sqrt(rx * rx + ry * ry + rz * rz)
        stamp_crater(rx / rl, ry / rl, rz / rl, ang_deg, 0.16 * strength, 0.14 * strength, strength, True)

    # Soft limb shading: spherical falloff toward the edge + gentle lighting from upper-right.
    limb = 0.55 + 0.45 * np.power(np.clip(nz, 0.0, 1.0), 0.5)
    directional = 0.84 + 0.16 * np.clip(sphere[..., 0] * 0.45 + sphere[..., 1] * 0.55 + nz * 0.35, 0.0, 1.0)
    lum = np.clip(lum * limb * directional, 0.05, 1.0)

    # Neutral grey with a very slight warm cast; subtle cool tint in maria.
    regolith_warm = np.array([1.02, 0.985, 0.93], dtype=np.float32)
    maria_cool = np.array([0.92, 0.95, 1.00], dtype=np.float32)
    tint = regolith_warm[None, None, :] * (1.0 - maria_mask[..., None]) + maria_cool[None, None, :] * maria_mask[..., None]
    rgb = np.clip(lum[..., None] * tint * 0.86, 0.0, 1.0)

    # Anti-aliased disc edge: alpha 255 inside, 0 outside, no halo.
    aa = 1.5 / (SIZE * 0.5)
    alpha = 1.0 - smoothstep(1.0 - aa, 1.0, r)
    rgba = np.zeros((SIZE, SIZE, 4), dtype=np.float32)
    rgba[..., :3] = rgb
    rgba[..., 3] = alpha
    img = Image.fromarray(np.round(rgba * 255.0).astype(np.uint8), "RGBA")
    img.save(OUT, "PNG")
    print("wrote", OUT.relative_to(ROOT), img.size, img.mode)


if __name__ == "__main__":
    main()
