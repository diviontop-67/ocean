#!/usr/bin/env python3
"""Deterministic seamless 1024x1024 PBR map packs for Revision 4 ocean looks.

Generates the two new SurfaceAppearance texture packs described in Sections
51.5 / 52.5 and the pipeline in Section 53:

  assets/textures/ocean/abyssal_glass/
    StormOcean_AbyssalGlass_Color.png       RGB   24-bit neutral cool-grey detail
    StormOcean_AbyssalGlass_Normal.png      RGB   24-bit OpenGL tangent-space normal
    StormOcean_AbyssalGlass_Roughness.png   8-bit grayscale roughness
    metadata.json
  assets/textures/ocean/wind_combed_steel/
    StormOcean_WindCombedSteel_Color.png    RGB   24-bit neutral slate detail
    StormOcean_WindCombedSteel_Normal.png   RGB   24-bit OpenGL tangent-space normal
    StormOcean_WindCombedSteel_Roughness.png 8-bit grayscale roughness
    metadata.json

Everything is produced in the periodic Fourier domain from fixed seeds, so the
same script + seed always produces byte-identical PNGs. No ocean colour, foam,
lighting, metalness or alpha is baked into any map.

Conventions:
  * OpenGL tangent-space normals: X = +U tangent (red), Y = +V-up tangent
    (green, NOT inverted), Z = +normal (blue). Flat normal encodes to
    (127, 127, 255) using floor encoding ((n * 0.5 + 0.5) * 255).
  * Texture space U = image right, V = image down. Existing renderer base UV
    angle is -14.04 deg; primary streak axes are authored relative to it:
    AbyssalGlass = -14.04 + 4.0 deg, WindCombedSteel = -14.04 deg.
  * Every height field uses integer wavevectors (Hermitian FFT), so opposite
    edges are continuous in value and derivative by construction. The script
    re-measures seam continuity on the final 8-bit PNG arrays and exits 1 if a
    seam check fails.

Run: python tools/generate_ocean_surface_maps.py
"""
from __future__ import annotations

import hashlib
import json
import math
import sys
from pathlib import Path

import numpy as np
from PIL import Image

ROOT = Path(__file__).resolve().parent.parent
OUT_ROOT = ROOT / "assets" / "textures" / "ocean"
N = 1024
BASE_UV_ANGLE_DEG = -14.04  # matches StormOceanRenderer.BASE_UV_ANGLE

ABYSSAL_SEED = 20261251
STEEL_SEED = 20261252

TWO_PI = 2.0 * math.pi


# ---------------------------------------------------------------------------
# Deterministic periodic field synthesis
# ---------------------------------------------------------------------------

def normalize_field(field: np.ndarray) -> np.ndarray:
    field = field - float(field.mean())
    std = float(field.std())
    if std < 1e-12:
        return np.zeros_like(field)
    return field / std


def spectral_field(
    rng: np.random.Generator,
    modes: int,
    lam_min: float,
    lam_max: float,
    angle_deg: float,
    spread_deg: float,
    slope_alpha: float = 0.9,
    isotropic_fraction: float = 0.0,
) -> np.ndarray:
    """Seamless periodic field from integer wavevectors around `angle_deg`.

    `angle_deg` is the wavevector direction in texture space (U right, V down):
    crests/ridges run perpendicular to the wavevector. Integer kx, ky guarantee
    exact periodic wrapping on the N x N torus.
    """
    spec = np.zeros((N, N), dtype=np.complex128)
    placed: set[tuple[int, int]] = set()
    attempts = 0
    max_attempts = max(modes * 60, 1000)
    angle = math.radians(angle_deg)
    spread = math.radians(spread_deg)
    while len(placed) < modes and attempts < max_attempts:
        attempts += 1
        lam = math.exp(rng.uniform(math.log(lam_min), math.log(lam_max)))
        k_mag = N / lam
        if k_mag < 1.5 or k_mag > N / 2 - 2:
            continue
        if isotropic_fraction > 0.0 and rng.random() < isotropic_fraction:
            k_angle = rng.uniform(0.0, TWO_PI)
        else:
            k_angle = angle + rng.normal(0.0, spread)
        kx = int(round(k_mag * math.cos(k_angle)))
        ky = int(round(k_mag * math.sin(k_angle)))
        if kx == 0 and ky == 0:
            continue
        key = (kx, ky) if (ky > 0 or (ky == 0 and kx > 0)) else (-kx, -ky)
        if key in placed:
            continue
        placed.add(key)
        amp = (k_mag ** (-slope_alpha)) * rng.uniform(0.55, 1.35)
        phase = rng.uniform(0.0, TWO_PI)
        c = amp * np.exp(1j * phase) * (N * N)
        spec[key[1] % N, key[0] % N] = c
        spec[(-key[1]) % N, (-key[0]) % N] = np.conj(c)
    field = np.fft.ifft2(spec).real
    return normalize_field(field)


def breakup(field: np.ndarray, modulator: np.ndarray, floor: float) -> np.ndarray:
    """Irregularly interrupt ridges using a broad periodic modulator."""
    gate = np.clip(0.5 + 0.5 * modulator, 0.0, 1.0)
    gate = floor + (1.0 - floor) * gate
    return normalize_field(field * gate)


def periodic_gradients(height: np.ndarray) -> tuple[np.ndarray, np.ndarray]:
    """Central-difference gradients on the periodic grid (row = +V down)."""
    dh_dx = (np.roll(height, -1, axis=1) - np.roll(height, 1, axis=1)) * 0.5
    dh_drow = (np.roll(height, -1, axis=0) - np.roll(height, 1, axis=0)) * 0.5
    return dh_dx, dh_drow


def normal_from_height(height: np.ndarray, slope_rms_target: float) -> tuple[np.ndarray, float]:
    """OpenGL tangent-space normal RGB (uint8) from a periodic height field.

    nx = -dh/dx, ny = +dh/drow (OpenGL green up, not inverted), nz = 1.
    Gradients are scaled so RMS sqrt(nx^2 + ny^2) == slope_rms_target.
    """
    dh_dx, dh_drow = periodic_gradients(height)
    nx = -dh_dx
    ny = dh_drow
    raw_rms = float(np.sqrt(np.mean(nx * nx + ny * ny)))
    strength = slope_rms_target / max(raw_rms, 1e-12)
    nx *= strength
    ny *= strength
    nz = np.ones_like(nx)
    inv_len = 1.0 / np.sqrt(nx * nx + ny * ny + nz * nz)
    n = np.stack([nx * inv_len, ny * inv_len, nz * inv_len], axis=-1)
    # Floor encoding maps (0, 0, 1) -> (127, 127, 255) exactly.
    rgb = np.floor((n * 0.5 + 0.5) * 255.0 + 1e-6)
    return np.clip(rgb, 0, 255).astype(np.uint8), strength


def verify_normal_encoding() -> None:
    """Self-test OpenGL orientation and exact flat reference."""
    flat = np.zeros((16, 16), dtype=np.float64)
    rgb, _ = normal_from_height(flat, 0.1)
    assert tuple(int(v) for v in rgb[8, 8]) == (127, 127, 255), f"flat normal {rgb[8, 8]}"
    # Positive slope in +U and +V(row down) must give -X (red<127) and +Y
    # (green>127) in OpenGL convention.
    ramp = np.add.outer(np.arange(16, dtype=np.float64) * 0.05,
                        np.arange(16, dtype=np.float64) * 0.05)
    ramp_rgb, _ = normal_from_height(ramp, 0.25)
    r, g, b = (int(v) for v in ramp_rgb[8, 8])
    assert r < 127 and g > 127 and b > 200, f"orientation check r={r} g={g} b={b}"


def seam_metrics(arr: np.ndarray) -> tuple[float, float]:
    """Wrap-edge value + derivative discontinuity ratios (1.0 == periodic)."""
    f = arr.astype(np.float64)
    if f.ndim == 3:
        f = f.mean(axis=-1)
    col_edge = float(np.mean(np.abs(f[:, 0] - f[:, -1])))
    row_edge = float(np.mean(np.abs(f[0, :] - f[-1, :])))
    col_int = float(np.mean(np.abs(f[:, 1:] - f[:, :-1])))
    row_int = float(np.mean(np.abs(f[1:, :] - f[:-1, :])))
    edge_ratio = 0.5 * (col_edge / max(col_int, 1e-9) + row_edge / max(row_int, 1e-9))

    # Second differences at the wrap boundary vs the interior: the two
    # stencils that straddle the seam must look like any interior stencil.
    d2_col_seam_last = f[:, 0] - 2.0 * f[:, -1] + f[:, -2]
    d2_col_seam_first = f[:, 1] - 2.0 * f[:, 0] + f[:, -1]
    d2_col_edge = 0.5 * (float(np.mean(np.abs(d2_col_seam_last)))
                         + float(np.mean(np.abs(d2_col_seam_first))))
    d2_row_seam_last = f[0, :] - 2.0 * f[-1, :] + f[-2, :]
    d2_row_seam_first = f[1, :] - 2.0 * f[0, :] + f[-1, :]
    d2_row_edge = 0.5 * (float(np.mean(np.abs(d2_row_seam_last)))
                         + float(np.mean(np.abs(d2_row_seam_first))))
    d2_col_int = float(np.mean(np.abs(f[:, 2:] - 2.0 * f[:, 1:-1] + f[:, :-2])))
    d2_row_int = float(np.mean(np.abs(f[2:, :] - 2.0 * f[1:-1, :] + f[:-2, :])))
    deriv_ratio = 0.5 * (d2_col_edge / max(d2_col_int, 1e-9) + d2_row_edge / max(d2_row_int, 1e-9))
    return float(edge_ratio), float(deriv_ratio)


# ---------------------------------------------------------------------------
# Look-specific map synthesis
# ---------------------------------------------------------------------------

def build_abyssal_glass() -> dict:
    """Section 51.5: broad, restrained, smooth glassy ripple lanes."""
    rng = np.random.default_rng(ABYSSAL_SEED)
    streak_axis_deg = BASE_UV_ANGLE_DEG + 4.0  # +4 deg UV offset
    k_primary = streak_axis_deg + 90.0
    k_secondary = k_primary + 54.0
    k_mod = k_primary + 90.0

    # Primary broad ripple lanes (80-180 px repeat features), long and smooth.
    primary = spectral_field(rng, 150, 80.0, 180.0, k_primary, 11.0, slope_alpha=0.80)
    modulation = spectral_field(rng, 36, 240.0, 620.0, k_mod, 40.0, slope_alpha=1.0)
    primary = breakup(primary, modulation, floor=0.55)

    # Secondary crossing ripples at 15-22% of primary height amplitude.
    secondary = spectral_field(rng, 110, 140.0, 280.0, k_secondary, 20.0, slope_alpha=0.95)
    secondary = breakup(secondary, spectral_field(rng, 24, 300.0, 700.0, k_primary + 35.0, 50.0),
                        floor=0.6)

    height = 1.0 * primary + 0.185 * secondary
    height = normalize_field(height)

    # Normal: subtle, wide spacing, gentle slopes (slope RMS 0.11).
    normal_rgb, normal_strength = normal_from_height(height, slope_rms_target=0.11)

    # Color/detail: nearly neutral cool-grey, only broad low-contrast streaks.
    color_field = normalize_field(0.80 * primary + 0.20 * secondary)
    color_amp = 5.0
    color_base = np.array([128.0, 130.0, 132.0], dtype=np.float64)
    color_f = color_base[None, None, :] + color_amp * color_field[:, :, None]
    color_rgb = np.clip(np.floor(color_f + 0.5), 0, 255).astype(np.uint8)

    # Roughness: median ~0.36, mostly 0.28-0.52, sparse flecks up to ~0.62.
    rough_broad = spectral_field(rng, 80, 160.0, 420.0, k_primary, 26.0, slope_alpha=1.0)
    rough_mid = spectral_field(rng, 140, 56.0, 150.0, k_secondary, 34.0, slope_alpha=1.1)
    rough_fine = spectral_field(rng, 260, 14.0, 34.0, 0.0, 180.0, slope_alpha=0.7,
                                isotropic_fraction=1.0)
    flecks = np.clip((rough_fine - 1.85) / 1.1, 0.0, 1.0) ** 1.4
    rough = (
        0.352
        + 0.036 * rough_broad
        + 0.020 * rough_mid
        + 0.105 * flecks
    )
    rough = np.clip(rough, 0.24, 0.62)
    rough_u8 = np.clip(np.floor(rough * 255.0 + 0.5), 0, 255).astype(np.uint8)

    return {
        "Id": "AbyssalGlass",
        "displayName": "Abyssal Glass",
        "seed": ABYSSAL_SEED,
        "directory": "assets/textures/ocean/abyssal_glass",
        "uvAngleOffsetDeg": 4.0,
        "primaryStreakAxisDeg": streak_axis_deg,
        "primaryFeaturePx": [80.0, 180.0],
        "secondaryFeaturePx": [140.0, 280.0],
        "secondaryAmplitudeRatio": 0.185,
        "normalSlopeRmsTarget": 0.11,
        "normalStrength": normal_strength,
        "colorAmplitude": color_amp,
        "roughnessTarget": {"median": 0.36, "range": [0.28, 0.52], "fleckMax": 0.62},
        "maps": {
            "Color": {
                "file": "StormOcean_AbyssalGlass_Color.png",
                "array": color_rgb,
                "mode": "RGB",
                "pixelFormat": "RGB PNG, 24-bit (no alpha)",
                "seamThreshold": 1.35,
            },
            "Normal": {
                "file": "StormOcean_AbyssalGlass_Normal.png",
                "array": normal_rgb,
                "mode": "RGB",
                "pixelFormat": "RGB PNG, 24-bit (no alpha)",
                "seamThreshold": 1.35,
            },
            "Roughness": {
                "file": "StormOcean_AbyssalGlass_Roughness.png",
                "array": rough_u8,
                "mode": "L",
                "pixelFormat": "8-bit grayscale PNG (L)",
                "seamThreshold": 1.35,
            },
        },
    }


def build_wind_combed_steel() -> dict:
    """Section 52.5: dense wind-combed ridges, cross-swell breaks, rough map."""
    rng = np.random.default_rng(STEEL_SEED)
    streak_axis_deg = BASE_UV_ANGLE_DEG + 0.0
    k_primary = streak_axis_deg + 90.0
    k_secondary = k_primary - 28.0
    k_third = k_primary + 64.0
    k_mod = k_primary + 78.0

    # Primary dense ridges (20-72 px repeat), dominant and wind aligned.
    primary = spectral_field(rng, 300, 20.0, 72.0, k_primary, 9.0, slope_alpha=0.72)
    modulation = spectral_field(rng, 70, 140.0, 420.0, k_mod, 32.0, slope_alpha=0.9)
    primary = breakup(primary, modulation, floor=0.38)

    # Secondary cross-swell family at 25-32% amplitude, ~-28 deg offset.
    secondary = spectral_field(rng, 170, 52.0, 116.0, k_secondary, 16.0, slope_alpha=0.82)
    secondary = breakup(secondary, spectral_field(rng, 46, 200.0, 520.0, k_primary + 12.0, 30.0),
                        floor=0.45)

    # Small third high-frequency family (8-12% amplitude) breaks the combing.
    third = spectral_field(rng, 260, 8.0, 18.0, k_third, 30.0, slope_alpha=0.65,
                           isotropic_fraction=0.30)

    height = 1.0 * primary + 0.285 * secondary + 0.10 * third
    height = normalize_field(height)

    # Normal: denser and slightly stronger than glass, still subtle.
    normal_rgb, normal_strength = normal_from_height(height, slope_rms_target=0.165)

    # Color/detail: neutral slate-grey, low/medium contrast streaks, no glints.
    color_field = normalize_field(0.72 * primary + 0.20 * secondary + 0.08 * third)
    color_amp = 13.5
    color_base = np.array([125.0, 128.0, 131.0], dtype=np.float64)
    color_f = color_base[None, None, :] + color_amp * color_field[:, :, None]
    color_rgb = np.clip(np.floor(color_f + 0.5), 0, 255).astype(np.uint8)

    # Roughness: median ~0.68, mostly 0.55-0.82, sparse smooth lanes down to .42.
    rough_lane = spectral_field(rng, 100, 90.0, 260.0, k_primary, 20.0, slope_alpha=0.85)
    rough_chop = spectral_field(rng, 220, 22.0, 70.0, k_secondary, 28.0, slope_alpha=0.9)
    rough_fine = spectral_field(rng, 260, 8.0, 24.0, k_third, 60.0, slope_alpha=0.7,
                                isotropic_fraction=0.35)
    smooth_source = spectral_field(rng, 54, 60.0, 150.0, k_primary, 7.0, slope_alpha=0.8)
    smooth_lanes = np.clip((smooth_source - 1.55) / 1.0, 0.0, 1.0) ** 1.25
    rough = (
        0.682
        + 0.062 * rough_lane
        + 0.032 * rough_chop
        + 0.016 * rough_fine
        - 0.24 * smooth_lanes
    )
    rough = np.clip(rough, 0.42, 0.84)
    rough_u8 = np.clip(np.floor(rough * 255.0 + 0.5), 0, 255).astype(np.uint8)

    return {
        "Id": "WindCombedSteel",
        "displayName": "Wind-Combed Steel",
        "seed": STEEL_SEED,
        "directory": "assets/textures/ocean/wind_combed_steel",
        "uvAngleOffsetDeg": 0.0,
        "primaryStreakAxisDeg": streak_axis_deg,
        "primaryFeaturePx": [20.0, 72.0],
        "secondaryFeaturePx": [52.0, 116.0],
        "secondaryAmplitudeRatio": 0.285,
        "secondaryAngleOffsetDeg": -28.0,
        "thirdAmplitudeRatio": 0.10,
        "normalSlopeRmsTarget": 0.165,
        "normalStrength": normal_strength,
        "colorAmplitude": color_amp,
        "roughnessTarget": {"median": 0.68, "range": [0.55, 0.82], "smoothLaneMin": 0.42},
        "maps": {
            "Color": {
                "file": "StormOcean_WindCombedSteel_Color.png",
                "array": color_rgb,
                "mode": "RGB",
                "pixelFormat": "RGB PNG, 24-bit (no alpha)",
                "seamThreshold": 1.35,
            },
            "Normal": {
                "file": "StormOcean_WindCombedSteel_Normal.png",
                "array": normal_rgb,
                "mode": "RGB",
                "pixelFormat": "RGB PNG, 24-bit (no alpha)",
                "seamThreshold": 1.35,
            },
            "Roughness": {
                "file": "StormOcean_WindCombedSteel_Roughness.png",
                "array": rough_u8,
                "mode": "L",
                "pixelFormat": "8-bit grayscale PNG (L)",
                "seamThreshold": 1.35,
            },
        },
    }


# ---------------------------------------------------------------------------
# Save + verify + metadata
# ---------------------------------------------------------------------------

def sha256_file(path: Path) -> str:
    h = hashlib.sha256()
    with path.open("rb") as fh:
        for chunk in iter(lambda: fh.read(1 << 20), b""):
            h.update(chunk)
    return h.hexdigest()


def sha256_script() -> str:
    return hashlib.sha256(Path(__file__).resolve().read_bytes()).hexdigest()


def map_stats(kind: str, arr: np.ndarray) -> dict:
    if kind == "Normal":
        dec = arr.astype(np.float64) / 255.0 * 2.0 - 1.0
        x_std = float(dec[..., 0].std())
        y_std = float(dec[..., 1].std())
        z_min = float(dec[..., 2].min())
        mean = [round(float(v), 4) for v in arr.reshape(-1, 3).mean(axis=0) / 255.0]
        flat_ref = [int(v) for v in arr[arr.shape[0] // 2, arr.shape[1] // 2]]
        return {
            "slopeStdX": round(x_std, 4),
            "slopeStdY": round(y_std, 4),
            "minBlue": round(z_min, 4),
            "meanRGB01": mean,
            "sampleCenterRGB": flat_ref,
            "convention": "OpenGL tangent-space; green not inverted; flat reference (127,127,255)",
        }
    if kind == "Roughness":
        f = arr.astype(np.float64) / 255.0
        return {
            "mean": round(float(f.mean()), 4),
            "median": round(float(np.median(f)), 4),
            "min": round(float(f.min()), 4),
            "max": round(float(f.max()), 4),
            "p10": round(float(np.percentile(f, 10)), 4),
            "p25": round(float(np.percentile(f, 25)), 4),
            "p75": round(float(np.percentile(f, 75)), 4),
            "p90": round(float(np.percentile(f, 90)), 4),
            "std": round(float(f.std()), 4),
        }
    f = arr.astype(np.float64) / 255.0
    return {
        "meanRGB01": [round(float(v), 4) for v in f.reshape(-1, 3).mean(axis=0)],
        "stdRGB01": [round(float(v), 4) for v in f.reshape(-1, 3).std(axis=0)],
        "min": round(float(f.min()), 4),
        "max": round(float(f.max()), 4),
        "contrastStd": round(float(f.mean(axis=-1).std()), 4),
    }


def validate_pack(pack: dict) -> tuple[bool, list[str]]:
    """Validate dimensions, channel formats, roughness distribution, seams."""
    failures: list[str] = []
    maps = pack["maps"]
    for name in ("Color", "Normal", "Roughness"):
        arr = maps[name]["array"]
        if arr.shape[:2] != (N, N):
            failures.append(f"{pack['Id']} {name}: dimensions {arr.shape[:2]} != {(N, N)}")
        if name == "Roughness":
            if arr.ndim != 2 or arr.dtype != np.uint8:
                failures.append(f"{pack['Id']} Roughness: expected 2D uint8")
        else:
            if arr.ndim != 3 or arr.shape[2] != 3 or arr.dtype != np.uint8:
                failures.append(f"{pack['Id']} {name}: expected HxWx3 uint8")

    # Roughness distribution checks against 51.5 / 52.5 targets.
    r = maps["Roughness"]["array"].astype(np.float64) / 255.0
    median = float(np.median(r))
    if pack["Id"] == "AbyssalGlass":
        in_range = float(np.mean((r >= 0.28) & (r <= 0.52)))
        if not (0.34 <= median <= 0.38):
            failures.append(f"AbyssalGlass roughness median {median:.3f} outside 0.34-0.38")
        if in_range < 0.88:
            failures.append(f"AbyssalGlass roughness in 0.28-0.52 only {in_range:.3f}")
        if r.min() < 0.22 or r.max() > 0.62 + 1.0 / 255.0:
            failures.append(f"AbyssalGlass roughness range {r.min():.3f}-{r.max():.3f}")
    else:
        in_range = float(np.mean((r >= 0.55) & (r <= 0.82)))
        if not (0.65 <= median <= 0.71):
            failures.append(f"WindCombedSteel roughness median {median:.3f} outside 0.65-0.71")
        if in_range < 0.82:
            failures.append(f"WindCombedSteel roughness in 0.55-0.82 only {in_range:.3f}")
        if r.min() < 0.40 or r.max() > 0.86:
            failures.append(f"WindCombedSteel roughness range {r.min():.3f}-{r.max():.3f}")

    # Normal sanity: mostly facing +Z, OpenGL blue high, flat encoding preserved.
    n = maps["Normal"]["array"].astype(np.float64) / 255.0
    if float(n[..., 2].mean()) < 0.96:
        failures.append(f"{pack['Id']} normal blue mean {n[..., 2].mean():.3f} too low")
    if float(n[..., 0].std()) < 0.015 or float(n[..., 1].std()) < 0.015:
        failures.append(f"{pack['Id']} normal perturbation too weak")

    # Color neutrality: R/G/B means within 8/255 of each other, no near-white.
    c = maps["Color"]["array"].astype(np.float64) / 255.0
    means = c.reshape(-1, 3).mean(axis=0)
    if float(means.max() - means.min()) > 8.0 / 255.0:
        failures.append(f"{pack['Id']} color not neutral: means {means}")
    if float(c.max()) > 0.80:
        failures.append(f"{pack['Id']} color too bright (possible baked foam/glint)")

    # Seam continuity on the final quantized arrays.
    for name, meta in maps.items():
        edge_ratio, deriv_ratio = seam_metrics(meta["array"])
        meta["seam"] = {
            "edgeRatio": round(edge_ratio, 4),
            "derivativeRatio": round(deriv_ratio, 4),
            "threshold": meta["seamThreshold"],
            "pass": edge_ratio <= meta["seamThreshold"] and deriv_ratio <= meta["seamThreshold"],
        }
        if not meta["seam"]["pass"]:
            failures.append(
                f"{pack['Id']} {name} seam edge={edge_ratio:.3f} deriv={deriv_ratio:.3f} "
                f"exceeds {meta['seamThreshold']}"
            )
    return len(failures) == 0, failures


def save_pack(pack: dict) -> dict:
    out_dir = ROOT / pack["directory"]
    out_dir.mkdir(parents=True, exist_ok=True)
    maps_meta = {}
    for name in ("Color", "Normal", "Roughness"):
        meta = pack["maps"][name]
        arr = meta["array"]
        img = Image.fromarray(arr, mode=meta["mode"])
        path = out_dir / meta["file"]
        img.save(path, format="PNG", optimize=True)
        maps_meta[name] = {
            "file": meta["file"],
            "relativePath": str(path.relative_to(ROOT)).replace("\\", "/"),
            "sha256": sha256_file(path),
            "bytes": path.stat().st_size,
            "dimensions": [N, N],
            "mode": meta["mode"],
            "pixelFormat": meta["pixelFormat"],
            "seam": meta["seam"],
            "stats": map_stats(name, arr),
        }
    return maps_meta


def write_metadata(pack: dict, maps_meta: dict) -> Path:
    out_dir = ROOT / pack["directory"]
    r_meta = maps_meta["Roughness"]["stats"]
    target = pack["roughnessTarget"]
    lo, hi = target["range"]
    r_arr = pack["maps"]["Roughness"]["array"].astype(np.float64) / 255.0
    within = float(np.mean((r_arr >= lo) & (r_arr <= hi)))
    metadata = {
        "schema": "tempest_tide.ocean_look_maps.v1",
        "lookId": pack["Id"],
        "displayName": pack["displayName"],
        "generator": "tools/generate_ocean_surface_maps.py",
        "generatorSha256": sha256_script(),
        "seed": pack["seed"],
        "resolution": {"width": N, "height": N},
        "tileable": True,
        "deterministic": True,
        "metalnessMap": None,
        "metalnessNote": "Water is dielectric; no metalness map is generated or bound.",
        "uv": {
            "baseUvAngleDeg": BASE_UV_ANGLE_DEG,
            "uvAngleOffsetDeg": pack["uvAngleOffsetDeg"],
            "primaryStreakAxisDeg": pack["primaryStreakAxisDeg"],
            "textureSpace": "U right, V down; ridges run along the streak axis; wavevectors are perpendicular (axis + 90 deg)",
        },
        "noise": {
            "method": "periodic Hermitian FFT integer wavevectors (seamless in U and V), deterministic seeded",
            "primaryFeaturePx": pack["primaryFeaturePx"],
            "secondaryFeaturePx": pack["secondaryFeaturePx"],
            "secondaryAmplitudeRatio": pack["secondaryAmplitudeRatio"],
            "secondaryAngleOffsetDeg": pack.get("secondaryAngleOffsetDeg"),
            "thirdAmplitudeRatio": pack.get("thirdAmplitudeRatio", 0.0),
            "normalSlopeRmsTarget": pack["normalSlopeRmsTarget"],
            "normalStrength": round(pack["normalStrength"], 6),
            "normalEncoding": "OpenGL tangent-space, green NOT inverted, flat = (127,127,255)",
            "normalOrientationSelfTest": "pass",
            "colorAmplitude": pack["colorAmplitude"],
        },
        "roughnessTarget": {
            "median": target["median"],
            "range": target["range"],
            "fleckMax": target.get("fleckMax"),
            "smoothLaneMin": target.get("smoothLaneMin"),
            "measured": r_meta,
            "fractionWithinRange": round(within, 4),
        },
        "maps": maps_meta,
        "seamSummary": {
            "checkedMaps": ["Color", "Normal", "Roughness"],
            "allPass": all(m["seam"]["pass"] for m in maps_meta.values()),
        },
        "notes": (
            "Neutral detail only: no ocean stage colour, foam, lighting, silver "
            "glints, alpha or metalness is baked into these maps."
        ),
    }
    path = out_dir / "metadata.json"
    path.write_text(json.dumps(metadata, indent=2, sort_keys=False) + "\n", encoding="utf-8", newline="\n")
    return path


def main() -> int:
    verify_normal_encoding()
    packs = [build_abyssal_glass(), build_wind_combed_steel()]
    failures: list[str] = []
    for pack in packs:
        ok, pack_failures = validate_pack(pack)
        if not ok:
            failures.extend(pack_failures)
    if failures:
        for f in failures:
            print("FAIL:", f)
        return 1

    for pack in packs:
        maps_meta = save_pack(pack)
        meta_path = write_metadata(pack, maps_meta)
        print(f"[{pack['Id']}] generated {len(maps_meta)} maps + {meta_path.relative_to(ROOT)}")
        for name, m in maps_meta.items():
            print(f"  {name:9s} {m['file']} {m['sha256'][:16]}... "
                  f"seam edge={m['seam']['edgeRatio']:.3f} deriv={m['seam']['derivativeRatio']:.3f}")
        r = maps_meta["Roughness"]["stats"]
        print(f"  Roughness median={r['median']:.3f} p10={r['p10']:.3f} p90={r['p90']:.3f} "
              f"min={r['min']:.3f} max={r['max']:.3f}")
        n = maps_meta["Normal"]["stats"]
        print(f"  Normal slope std x={n['slopeStdX']:.3f} y={n['slopeStdY']:.3f} "
              f"minBlue={n['minBlue']:.3f} center={n['sampleCenterRGB']}")
        c = maps_meta["Color"]["stats"]
        print(f"  Color contrast std={c['contrastStd']:.4f} min={c['min']:.3f} max={c['max']:.3f}")
    return 0


if __name__ == "__main__":
    sys.exit(main())
