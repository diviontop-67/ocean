#!/usr/bin/env python3
"""Storm water V6 PBR maps: elongated irregular ripple normal + broad roughness.

Section 7.8/7.9 brief:
  * Replace the gravel-like high-frequency normal detail with stretched,
    irregular ripple ridges (long coherent ripples + softer crossing fine
    ripples), blended offline with Reoriented Normal Mapping (RNM) and
    renormalised.  Single SurfaceAppearance NormalMap, no dual-normal shader.
  * Blend the RNM result strongly toward flat (0,0,1) and keep slope strength
    restrained (~0.25-0.40 of authored full strength).
  * Roughness: broad, soft, dielectric reflection variation (no razor
    glitter), derived coherently from the same long/fine fields.
  * Seamless periodic generation via FFT Hermitian fields; seam stats printed.

Outputs:
  assets/textures/StormOcean_NormalV6.png
  assets/textures/StormOcean_RoughnessV6.png
  assets/textures/StormOcean_PBRV6_preview.png
"""
from __future__ import annotations

import math
import sys
from pathlib import Path

import numpy as np
from PIL import Image

sys.path.insert(0, str(Path(__file__).resolve().parent))
from gen_storm_water_pbr import N, WIND_ANGLE  # noqa: E402

ROOT = Path(__file__).resolve().parent.parent
OUT = ROOT / "assets" / "textures"


def directed_field(
    rng: np.random.Generator,
    modes: int,
    lam_min: float,
    lam_max: float,
    spread_deg: float,
    isotropic_fraction: float,
    slope_alpha: float,
    cross_fraction: float = 0.18,
) -> np.ndarray:
    """Seamless FFT field with k-magnitudes high enough that integer rounding
    keeps the ripple direction coherent (elongated ridges, not axis blobs)."""
    spec = np.zeros((N, N), dtype=np.complex128)
    placed = set()
    attempts = 0
    while len(placed) < modes and attempts < modes * 40:
        attempts += 1
        lam = math.exp(rng.uniform(math.log(lam_min), math.log(lam_max)))
        k_mag = N / lam
        if k_mag < 2.5 or k_mag > N / 2 - 1:
            continue
        if rng.random() < isotropic_fraction:
            ang = rng.uniform(0.0, 2.0 * math.pi)
        else:
            ang = WIND_ANGLE + rng.normal(0.0, math.radians(spread_deg))
            if rng.random() < cross_fraction:
                ang += rng.choice([-1.0, 1.0]) * math.radians(rng.uniform(24.0, 48.0))
        kx = int(round(k_mag * math.cos(ang)))
        ky = int(round(k_mag * math.sin(ang)))
        if kx == 0 and ky == 0:
            continue
        key = (kx, ky) if (ky > 0 or (ky == 0 and kx > 0)) else (-kx, -ky)
        if key in placed:
            continue
        placed.add(key)
        amp = (k_mag ** (-slope_alpha)) * rng.uniform(0.55, 1.35)
        phase = rng.uniform(0.0, 2.0 * math.pi)
        c = amp * np.exp(1j * phase)
        spec[key[1] % N, key[0] % N] = c * (N * N)
        spec[(-key[1]) % N, (-key[0]) % N] = np.conj(c) * (N * N)
    field = np.fft.ifft2(spec).real
    field -= field.mean()
    return field / max(field.std(), 1e-12)


def normalize(v: np.ndarray) -> np.ndarray:
    inv = 1.0 / np.maximum(np.linalg.norm(v, axis=-1, keepdims=True), 1e-12)
    return v * inv


def normal_from_height_float(height: np.ndarray, strength: float) -> np.ndarray:
    """OpenGL tangent-space normal (float, +Y up) from periodic height."""
    dh_dx = (np.roll(height, -1, axis=1) - np.roll(height, 1, axis=1)) * 0.5
    dh_drow = (np.roll(height, -1, axis=0) - np.roll(height, 1, axis=0)) * 0.5
    nx = -dh_dx * strength
    ny = dh_drow * strength
    nz = np.ones_like(nx)
    return normalize(np.stack([nx, ny, nz], axis=-1))


def rnm_blend(base: np.ndarray, detail: np.ndarray) -> np.ndarray:
    """Reoriented Normal Mapping: blend detail over base, both float unit vecs.

    t = base + (0,0,1)
    u = detail * (-1,-1,1)
    out = normalize(t * dot(t,u)/t.z - u)
    """
    t = base + np.array([0.0, 0.0, 1.0], dtype=np.float64)
    u = detail * np.array([-1.0, -1.0, 1.0], dtype=np.float64)
    tz = np.maximum(t[..., 2], 1e-6)
    dot = np.sum(t * u, axis=-1, keepdims=True)
    out = t * (dot / tz[..., None]) - u
    return normalize(out)


def blend_to_flat(n: np.ndarray, strength: float) -> np.ndarray:
    flat = np.array([0.0, 0.0, 1.0], dtype=np.float64)
    return normalize(flat + (n - flat) * strength)


def seam_metric(arr: np.ndarray) -> float:
    """Ratio of wrap-edge discontinuity to mean interior neighbour difference."""
    f = arr.astype(np.float64)
    col_seam = np.mean(np.abs(f[:, 0] - f[:, -1]))
    row_seam = np.mean(np.abs(f[0, :] - f[-1, :]))
    col_int = np.mean(np.abs(f[:, 1:] - f[:, :-1]))
    row_int = np.mean(np.abs(f[1:, :] - f[:-1, :]))
    return float(0.5 * ((col_seam / max(col_int, 1e-9)) + (row_seam / max(row_int, 1e-9))))


def directional_ratio(height: np.ndarray) -> float:
    """Power ratio of gradient along wind vs across wind (elongation check)."""
    dh_dx = (np.roll(height, -1, axis=1) - np.roll(height, 1, axis=1)) * 0.5
    dh_dy = (np.roll(height, -1, axis=0) - np.roll(height, 1, axis=0)) * 0.5
    wx, wy = math.cos(WIND_ANGLE), math.sin(WIND_ANGLE)
    along = dh_dx * wx + dh_dy * wy
    across = -dh_dx * wy + dh_dy * wx
    return float(np.var(along) / max(np.var(across), 1e-12))


def main() -> None:
    OUT.mkdir(parents=True, exist_ok=True)
    rng = np.random.default_rng(20261223)

    # 1) Long, stretched, irregular ripple source (dominant flow direction).
    long_field = directed_field(rng, 140, 34.0, 280.0, 7.0, 0.03, 1.22, cross_fraction=0.12)
    long_field = np.tanh(long_field * 0.88) / 0.88

    # 2) Softer crossing fine ripple source (shallower angle / weaker).
    fine_field = directed_field(rng, 280, 13.0, 68.0, 24.0, 0.12, 1.02, cross_fraction=0.28)
    fine_field = np.tanh(fine_field * 0.8) / 0.8

    # Authored normals then normal-aware RNM blend (not an RGB average).
    long_n = normal_from_height_float(long_field, 2.35)
    fine_n = normal_from_height_float(fine_field, 0.72)
    combined = rnm_blend(long_n, fine_n)
    # Blend strongly toward flat: single restrained normal map (~0.25-0.40 of
    # the authored full-strength ripple map).
    final_n = blend_to_flat(combined, 0.46)

    # Encode OpenGL tangent-space RGB.
    rgb = np.clip((final_n * 0.5 + 0.5) * 255.0 + 0.5, 0, 255).astype(np.uint8)
    normal_img = Image.fromarray(rgb, mode="RGB")
    normal_img.save(OUT / "StormOcean_NormalV6.png", optimize=True)

    # Roughness: broad, soft dielectric variation (no sharp sparkle field).
    slick = directed_field(rng, 80, 160.0, 620.0, 14.0, 0.08, 1.55, cross_fraction=0.10)
    chop = directed_field(rng, 110, 44.0, 210.0, 32.0, 0.22, 1.25, cross_fraction=0.30)
    rough = (
        0.515
        + 0.032 * slick
        - 0.026 * chop
        + 0.018 * np.tanh(long_field * 0.7)
        - 0.012 * np.tanh(fine_field * 0.6)
    )
    # Smooth wind-slick lanes (gentle) + slightly rougher aerated patches.
    lanes = np.clip((slick - 1.05) * 0.55, 0.0, 1.0)
    rough -= 0.035 * lanes
    patches = np.clip((chop - 1.10) * 0.50, 0.0, 1.0)
    rough += 0.040 * patches
    rough = np.clip(rough, 0.41, 0.64)
    r8 = np.clip(rough * 255.0 + 0.5, 0, 255).astype(np.uint8)
    rough_rgb = np.stack([r8, r8, r8], axis=-1)
    Image.fromarray(rough_rgb, mode="RGB").save(OUT / "StormOcean_RoughnessV6.png", optimize=True)

    # Stats / seam validation.
    decoded = rgb.astype(np.float64) / 255.0 * 2.0 - 1.0
    slope_x = float(decoded[..., 0].std())
    slope_y = float(decoded[..., 1].std())
    mean_rgb = np.round(rgb.astype(np.float64).reshape(-1, 3).mean(0) / 255.0, 4)
    seam_n = seam_metric(rgb)
    seam_r = seam_metric(r8)
    ratio = directional_ratio(long_field)
    print("V6 normal slope std x/y:", round(slope_x, 4), round(slope_y, 4))
    print("V6 normal mean rgb:", mean_rgb.tolist())
    print("V6 normal seam ratio (1.0 = periodic):", round(seam_n, 3))
    print("V6 roughness mean/min/max:", round(float(rough.mean()), 3),
          round(float(rough.min()), 3), round(float(rough.max()), 3))
    print("V6 roughness seam ratio:", round(seam_r, 3))
    print("V6 long ripple directional gradient ratio (along/across wind):", round(ratio, 3))

    # Preview: normal | roughness | 2x2 tiled normal crop | lit preview.
    half = 512
    n_small = normal_img.resize((half, half), Image.Resampling.LANCZOS)
    r_small = Image.fromarray(rough_rgb, mode="RGB").resize((half, half), Image.Resampling.LANCZOS)
    # 2x2 tile of a 512 crop to inspect seam + tiling at world scale.
    tile_src = normal_img.crop((0, 0, 512, 512))
    tile = Image.new("RGB", (1024, 1024))
    for ty in range(2):
        for tx in range(2):
            tile.paste(tile_src, (tx * 512, ty * 512))
    tile_small = tile.resize((half, half), Image.Resampling.LANCZOS)
    # Simple broad specular/lit preview from decoded normals.
    light = normalize(np.array([-0.35, 0.55, 0.75], dtype=np.float64))
    ndl = np.clip(np.sum(decoded * light, axis=-1), 0.0, 1.0)
    lit = np.stack([
        0.10 + 0.34 * ndl * ndl,
        0.16 + 0.42 * ndl * ndl,
        0.22 + 0.50 * ndl * ndl,
    ], axis=-1)
    lit8 = np.clip(lit * 255.0, 0, 255).astype(np.uint8)
    lit_small = Image.fromarray(lit8, mode="RGB").resize((half, half), Image.Resampling.LANCZOS)
    prev = Image.new("RGB", (half * 4, half))
    prev.paste(n_small, (0, 0))
    prev.paste(r_small, (half, 0))
    prev.paste(tile_small, (half * 2, 0))
    prev.paste(lit_small, (half * 3, 0))
    prev.save(OUT / "StormOcean_PBRV6_preview.png", optimize=True)
    print("saved", OUT / "StormOcean_NormalV6.png")
    print("saved", OUT / "StormOcean_RoughnessV6.png")
    print("saved", OUT / "StormOcean_PBRV6_preview.png")


if __name__ == "__main__":
    main()
