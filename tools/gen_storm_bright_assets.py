#!/usr/bin/env python3
"""Generate brighter storm cloud card textures + storm skybox faces.

Cloud cards were nearly invisible because source RGB means were ~40-75 and the
skybox was ~26-45. This lifts/brightens them while preserving alpha silhouettes
and texture detail, and synthesizes a brighter cohesive storm sky (pale grey
horizon glow under dark blue-grey cumulonimbus canopy).
"""
from __future__ import annotations

import sys
from pathlib import Path

import numpy as np
from PIL import Image

sys.path.insert(0, str(Path(__file__).resolve().parent))
from gen_storm_water_pbr import spectral_field  # noqa: E402

ROOT = Path(__file__).resolve().parent.parent
SRC = ROOT / "assets" / "storm_grey"
OUT = ROOT / "assets" / "storm_brighter"
N = 1024


def brighten_cloud(name: str, scale: float, gamma: float) -> None:
    im = Image.open(SRC / name).convert("RGBA")
    a = np.asarray(im).astype(np.float64) / 255.0
    rgb = a[..., :3]
    # Lift and apply cool storm tint, keeping alpha untouched.
    lifted = np.clip((rgb * scale) ** gamma, 0.0, 1.0)
    lifted = np.clip(lifted * np.array([0.93, 0.98, 1.07])[None, None, :], 0.0, 1.0)
    out = np.concatenate([lifted, a[..., 3:4]], axis=-1)
    Image.fromarray(np.clip(out * 255.0 + 0.5, 0, 255).astype(np.uint8), "RGBA").save(
        OUT / name, optimize=True
    )
    print(name, "mean rgb", np.round((lifted * 255).mean((0, 1)), 0))


def smoothstep(e0: float, e1: float, x: np.ndarray) -> np.ndarray:
    t = np.clip((x - e0) / (e1 - e0), 0.0, 1.0)
    return t * t * (3.0 - 2.0 * t)


def make_sky_side() -> None:
    rng = np.random.default_rng(4455)
    yy = np.linspace(0.0, 1.0, N)[:, None]  # 0 top, 1 bottom
    # Storm sky vertical gradient: dark blue-grey zenith -> pale grey horizon glow.
    stops = [
        (0.00, np.array([0.20, 0.27, 0.37])),
        (0.38, np.array([0.33, 0.42, 0.53])),
        (0.68, np.array([0.53, 0.62, 0.71])),
        (0.86, np.array([0.68, 0.76, 0.82])),
        (0.93, np.array([0.56, 0.65, 0.73])),
        (1.00, np.array([0.36, 0.45, 0.53])),
    ]
    grad = np.zeros((N, 1, 3))
    for i in range(len(stops) - 1):
        t0, c0 = stops[i]
        t1, c1 = stops[i + 1]
        m = (yy >= t0) & (yy <= t1)
        w = np.clip((yy - t0) / max(t1 - t0, 1e-6), 0, 1)
        grad = np.where(m[..., None], c0 * (1 - w[..., None]) + c1 * w[..., None], grad)

    # Periodic horizontally-tileable cloud masses, more contrast in upper sky.
    c1 = spectral_field(rng, 130, 160.0, 640.0, 18.0, 0.25, 1.4)
    c2 = spectral_field(rng, 120, 55.0, 220.0, 22.0, 0.35, 1.2)
    clouds = 0.74 * c1 + 0.26 * c2
    # Dark cloud bases / pale gap openings; fade detail into horizon haze.
    envelope = np.clip((0.88 - yy) / 0.55, 0.0, 1.0)
    dark = smoothstep(0.10, 1.55, clouds) * envelope
    light = smoothstep(0.10, 1.60, -clouds) * envelope
    img = grad + np.zeros((N, N, 3))
    img = img * (1.0 - 0.38 * dark[..., None]) + 0.16 * dark[..., None]
    img = img * (1.0 - 0.30 * light[..., None]) + np.array([0.76, 0.82, 0.87])[None, None, :] * (0.30 * light[..., None])
    # subtle noise grain
    img += rng.normal(0.0, 0.008, size=(N, N, 1))
    img = np.clip(img, 0.0, 1.0)
    Image.fromarray(np.clip(img * 255.0 + 0.5, 0, 255).astype(np.uint8), "RGB").save(
        OUT / "sky_side.png", optimize=True
    )
    print("sky_side mean", np.round(img.mean((0, 1)) * 255, 0))


def make_sky_up() -> None:
    rng = np.random.default_rng(7788)
    c1 = spectral_field(rng, 170, 180.0, 720.0, 45.0, 0.55, 1.45)
    c2 = spectral_field(rng, 150, 70.0, 240.0, 50.0, 0.55, 1.25)
    f = 0.72 * c1 + 0.28 * c2
    base = np.array([0.23, 0.30, 0.40])
    dark = smoothstep(0.25, 1.5, f)
    light = smoothstep(0.15, 1.55, -f)
    img = base[None, None, :] + np.zeros((N, N, 3))
    img = img * (1.0 - 0.36 * dark[..., None]) + np.array([0.10, 0.14, 0.20])[None, None, :] * (0.36 * dark[..., None])
    img = img * (1.0 - 0.42 * light[..., None]) + np.array([0.55, 0.64, 0.73])[None, None, :] * (0.42 * light[..., None])
    img = np.clip(img + rng.normal(0.0, 0.008, size=(N, N, 1)), 0.0, 1.0)
    Image.fromarray(np.clip(img * 255.0 + 0.5, 0, 255).astype(np.uint8), "RGB").save(
        OUT / "sky_up.png", optimize=True
    )
    print("sky_up mean", np.round(img.mean((0, 1)) * 255, 0))


def make_sky_down() -> None:
    yy = np.linspace(0.0, 1.0, N)[:, None, None]
    top = np.array([0.14, 0.21, 0.29])
    bot = np.array([0.05, 0.09, 0.14])
    img = top * (1 - yy) + bot * yy
    img = np.clip(np.broadcast_to(img, (N, N, 3)), 0.0, 1.0)
    Image.fromarray(np.clip(img * 255.0 + 0.5, 0, 255).astype(np.uint8), "RGB").save(
        OUT / "sky_down.png", optimize=True
    )
    print("sky_down mean", np.round(img.mean((0, 1)) * 255, 0))


def main() -> None:
    OUT.mkdir(parents=True, exist_ok=True)
    brighten_cloud("cloud_strip.png", 2.15, 0.86)
    brighten_cloud("cloud_puff.png", 2.30, 0.86)
    brighten_cloud("cloud_wisp.png", 2.55, 0.88)
    brighten_cloud("cloud_ceiling.png", 2.40, 0.88)
    make_sky_side()
    make_sky_up()
    make_sky_down()


if __name__ == "__main__":
    main()
