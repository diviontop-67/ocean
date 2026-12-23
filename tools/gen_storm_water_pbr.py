#!/usr/bin/env python3
"""Generate seamless storm-water micro-detail PBR maps for Roblox SurfaceAppearance.

Outputs (assets/textures/):
  StormWater_Normal.png    1024x1024 OpenGL tangent-space normal map (RGB)
  StormWater_Roughness.png 1024x1024 roughness map (grayscale RGB; G channel used by Roblox)

The maps add wind-aligned fine ripples, cross chop, and slick/rough variation
that the 5-stud vertex grid cannot resolve. All fields are synthesized in the
Fourier domain (Hermitian symmetry) so they tile seamlessly in both axes.
"""
from __future__ import annotations

import math
from pathlib import Path

import numpy as np
from PIL import Image

ROOT = Path(__file__).resolve().parent.parent
OUT = ROOT / "assets" / "textures"
N = 1024
SEED = 20261221
# Wind blows roughly along screen-up-right in texture space.
WIND_ANGLE = math.radians(-28.0)
WIND = np.array([math.cos(WIND_ANGLE), math.sin(WIND_ANGLE)], dtype=np.float64)


def spectral_field(rng: np.random.Generator, modes: int, lam_min: float, lam_max: float,
                   crest_spread_deg: float, isotropic_fraction: float,
                   slope_alpha: float) -> np.ndarray:
    """Seamless 2D field via inverse FFT of N integer frequency modes."""
    spec = np.zeros((N, N), dtype=np.complex128)
    placed = set()
    attempts = 0
    while len(placed) < modes and attempts < modes * 30:
        attempts += 1
        # log-uniform wavelength in pixels -> frequency magnitude
        lam = math.exp(rng.uniform(math.log(lam_min), math.log(lam_max)))
        k_mag = N / lam
        if k_mag < 1.0 or k_mag > N / 2 - 1:
            continue
        if rng.random() < isotropic_fraction:
            ang = rng.uniform(0.0, 2.0 * math.pi)
        else:
            # crests mostly perpendicular to wind: wavevector along wind +/- spread
            ang = WIND_ANGLE + rng.normal(0.0, math.radians(crest_spread_deg))
            # occasionally add cross swell
            if rng.random() < 0.28:
                ang += rng.choice([-1.0, 1.0]) * math.radians(rng.uniform(38.0, 72.0))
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
    std = field.std()
    return field / (std if std > 1e-12 else 1.0)


def normal_from_height(height: np.ndarray, strength: float) -> np.ndarray:
    """OpenGL tangent-space normal map from a periodic height field (+Y up)."""
    dh_dx = (np.roll(height, -1, axis=1) - np.roll(height, 1, axis=1)) * 0.5
    dh_drow = (np.roll(height, -1, axis=0) - np.roll(height, 1, axis=0)) * 0.5
    nx = -dh_dx * strength
    ny = dh_drow * strength  # image rows go down, OpenGL +Y is up
    nz = np.ones_like(nx)
    inv = 1.0 / np.sqrt(nx * nx + ny * ny + nz * nz)
    nx *= inv
    ny *= inv
    nz *= inv
    rgb = np.stack([nx * 0.5 + 0.5, ny * 0.5 + 0.5, nz * 0.5 + 0.5], axis=-1)
    return np.clip(rgb * 255.0 + 0.5, 0, 255).astype(np.uint8)


def main() -> None:
    OUT.mkdir(parents=True, exist_ok=True)
    rng = np.random.default_rng(SEED)

    # Fine wind ripples + medium chop + broad oily patches.
    fine = spectral_field(rng, 520, 9.0, 46.0, 24.0, 0.34, 1.15)
    medium = spectral_field(rng, 220, 42.0, 190.0, 34.0, 0.42, 1.30)
    broad = spectral_field(rng, 90, 150.0, 520.0, 50.0, 0.55, 1.55)

    height = 0.58 * fine + 0.34 * medium + 0.16 * broad
    height = height / max(height.std(), 1e-9)

    # Subtle crest sharpening: sharpen positive peaks, flatten troughs.
    height = np.tanh(height * 0.92) / 0.85
    strength = 2.35
    normal_img = Image.fromarray(normal_from_height(height, strength), mode="RGB")
    normal_img.save(OUT / "StormWater_Normal.png", optimize=True)

    # Roughness: smoother (darker) slick streaks, rougher (brighter) aerated chop.
    # Use same periodic fields for coherent sheen patterns.
    slick = spectral_field(rng, 160, 80.0, 520.0, 12.0, 0.10, 1.6)
    choppy = spectral_field(rng, 140, 20.0, 140.0, 60.0, 0.70, 1.2)
    rough = 0.255 + 0.040 * slick - 0.036 * choppy + 0.016 * np.tanh(height)
    # a few genuinely smooth wind-slick lanes for sharper silver glints
    lanes = np.clip((slick - 0.85) * 0.9, 0.0, 1.0)
    rough -= 0.085 * lanes
    # a few rougher whitecap-prone zones (broad)
    patches = np.clip((broad - 0.9) * 0.55, 0.0, 1.0)
    rough += 0.085 * patches
    rough = np.clip(rough, 0.075, 0.52)
    r8 = np.clip(rough * 255.0 + 0.5, 0, 255).astype(np.uint8)
    rough_rgb = np.stack([r8, r8, r8], axis=-1)
    Image.fromarray(rough_rgb, mode="RGB").save(OUT / "StormWater_Roughness.png", optimize=True)

    # Preview: normal map + roughness side-by-side, tiled 2x2 check in corners
    prev_h = 512
    n_small = normal_img.resize((prev_h, prev_h), Image.Resampling.LANCZOS)
    r_small = Image.fromarray(rough_rgb, mode="RGB").resize((prev_h, prev_h), Image.Resampling.LANCZOS)
    prev = Image.new("RGB", (prev_h * 2, prev_h))
    prev.paste(n_small, (0, 0))
    prev.paste(r_small, (prev_h, 0))
    prev.save(OUT / "StormWater_PBR_preview.png", optimize=True)

    n_arr = np.asarray(normal_img).astype(np.float64) / 255.0 * 2.0 - 1.0
    print("normal mean rgb:", np.round(n_arr.reshape(-1, 3).mean(0), 3))
    print("normal slope std xy:", round(float(n_arr[..., 0].std()), 3), round(float(n_arr[..., 1].std()), 3))
    print("roughness min/mean/max:", round(float(rough.min()), 3), round(float(rough.mean()), 3), round(float(rough.max()), 3))
    print("saved", OUT / "StormWater_Normal.png")
    print("saved", OUT / "StormWater_Roughness.png")


if __name__ == "__main__":
    main()
