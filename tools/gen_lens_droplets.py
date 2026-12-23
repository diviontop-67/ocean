#!/usr/bin/env python3
"""Generate original transparent screen-space water droplet sprites.

Outputs (RGBA, transparent background, neutral/clear colour, subtle white
highlight + dark refractive edge, never bright blue / opaque panel):

    assets/lens/DropletSmall_01.png
    assets/lens/DropletSmall_02.png
    assets/lens/DropletLarge_01.png
    assets/lens/DropletLarge_02.png
    assets/lens/DropletCluster_01.png
    assets/lens/DropletStreak_01.png
    assets/lens/WaterSmear_Subtle.png

Run from repo root:  python tools/gen_lens_droplets.py
"""
from __future__ import annotations

import os
import numpy as np
from PIL import Image

OUT = os.path.join("assets", "lens")
os.makedirs(OUT, exist_ok=True)


class Layer:
    """Straight-alpha RGBA accumulator."""

    def __init__(self, h: int, w: int) -> None:
        self.rgb = np.zeros((h, w, 3), dtype=np.float32)
        self.a = np.zeros((h, w), dtype=np.float32)

    def over(self, rgb, a) -> None:
        rgb = np.asarray(rgb, dtype=np.float32)
        if rgb.ndim == 1:
            rgb = np.ones_like(self.rgb) * rgb
        a = np.clip(a.astype(np.float32), 0, 1)
        out_a = a + self.a * (1 - a)
        safe = np.maximum(out_a, 1e-5)
        self.rgb = (rgb * a[..., None] + self.rgb * self.a[..., None] * (1 - a[..., None])) / safe[..., None]
        self.a = out_a

    def save(self, name: str) -> None:
        img = np.dstack([np.clip(self.rgb, 0, 255).astype(np.uint8), np.clip(self.a * 255, 0, 255).astype(np.uint8)])
        Image.fromarray(img, "RGBA").save(os.path.join(OUT, name), optimize=True)
        print("wrote", os.path.join(OUT, name), img.shape)


def blob_geometry(h: int, w: int, cx: float, cy: float, rx: float, ry: float, rng, irr: float = 0.10, rot: float = 0.0):
    yy, xx = np.mgrid[0:h, 0:w].astype(np.float32)
    dx = (xx / (w - 1) * 2 - 1) - cx
    dy = (yy / (h - 1) * 2 - 1) - cy
    # Keep aspect consistent by normalising in pixel units for both axes.
    scale = min(w, h) / 2.0
    px = dx * (w / (w - 1)) * (w / min(w, h))
    py = dy * (h / (h - 1)) * (h / min(w, h))
    c, s = np.cos(rot), np.sin(rot)
    qx = (px * c + py * s) / max(rx, 1e-3)
    qy = (-px * s + py * c) / max(ry, 1e-3)
    r = np.sqrt(qx * qx + qy * qy)
    theta = np.arctan2(qy, qx)
    wobble = np.zeros_like(theta)
    for k in (2, 3, 5, 7):
        amp = irr * rng.uniform(0.35, 1.0) / k ** 0.55
        wobble += amp * np.cos(k * theta + rng.uniform(0, 6.283))
    rn = r / np.maximum(1.0 + wobble, 0.3)
    inside = 1.0 - np.clip((rn - 0.985) / 0.035, 0, 1)
    inside = inside * inside * (3 - 2 * inside)
    return rn, inside, scale


def add_blob(layer: Layer, h: int, w: int, cx: float, cy: float, rx: float, ry: float, rng, irr=0.10, rot=0.0, strength=1.0, streak=0.0):
    rn, inside, _scale = blob_geometry(h, w, cx, cy, rx, ry, rng, irr=irr, rot=rot)
    # 1. Clear refractive body: very low alpha, slightly brighter centre.
    body_a = inside * 0.055 * strength
    layer.over(np.array([226, 234, 238], dtype=np.float32), body_a)

    # 2. Dark refractive edge ring (sits just inside the rim).
    edge_band = np.exp(-((rn - 0.86) / 0.15) ** 2) * inside
    layer.over(np.array([22, 34, 44], dtype=np.float32), edge_band * 0.34 * strength)

    # 3. Bright caustic rim on lower right / trailing edge.
    yy, xx = np.mgrid[0:h, 0:w].astype(np.float32)
    nx = xx / (w - 1) * 2 - 1
    ny = yy / (h - 1) * 2 - 1
    cx2, cy2 = nx - cx, ny - cy
    dirn = (cx2 * 0.55 + cy2 * 0.83) / (np.sqrt(cx2 * cx2 + cy2 * cy2) + 1e-4)
    rim = np.exp(-((rn - 0.90) / 0.075) ** 2) * inside * np.clip(dirn, 0, 1)
    layer.over(np.array([238, 244, 247], dtype=np.float32), rim * 0.50 * strength)

    # 4. Soft upper-left window highlight.
    hx = cx - rx * 0.34
    hy = cy - ry * 0.38
    hdx = (nx - hx) * (w / min(w, h))
    hdy = (ny - hy) * (h / min(w, h))
    hr = np.sqrt((hdx / (rx * 0.42 + 1e-3)) ** 2 + (hdy / (ry * 0.30 + 1e-3)) ** 2)
    hl = np.exp(-(hr ** 2) * 1.8) * inside
    layer.over(np.array([250, 253, 255], dtype=np.float32), hl * 0.62 * strength)

    # 5. Tiny specular catch-light.
    sx = cx - rx * 0.20
    sy = cy - ry * 0.44
    sdx = (nx - sx) * (w / min(w, h)) / max(rx * 0.12, 1e-3)
    sdy = (ny - sy) * (h / min(w, h)) / max(ry * 0.09, 1e-3)
    spec = np.exp(-(sdx * sdx + sdy * sdy) * 1.4) * inside
    layer.over(np.array([255, 255, 255], dtype=np.float32), spec * 0.85 * strength)

    # 6. Optional runoff tail downward.
    if streak > 0:
        tail_len = ry * (1.0 + streak)
        ty0 = cy
        ty1 = cy + tail_len * 1.15
        t = np.clip((ny - ty0) / max(ty1 - ty0, 1e-3), 0, 1)
        tail_w = rx * (0.42 * (1 - t) ** 0.7 + 0.06)
        dx_abs = np.abs(nx - cx)
        tail_mask = (1 - np.clip((dx_abs - tail_w * 0.55) / (tail_w * 0.55 + 1e-4), 0, 1))
        along = ((ny >= ty0) & (ny <= ty1)).astype(np.float32)
        tail = tail_mask * along * (1 - t) ** 0.6 * 0.30 * strength
        layer.over(np.array([210, 222, 230], dtype=np.float32), tail)
        # Bright thin line on tail.
        line_mask = np.exp(-((dx_abs - tail_w * 0.35) / (tail_w * 0.28 + 1e-4)) ** 2)
        line = line_mask * along * (1 - t) ** 1.1 * 0.42 * strength
        layer.over(np.array([240, 246, 250], dtype=np.float32), line)


def small(name: str, seed: int, blobs) -> None:
    h = w = 128
    rng = np.random.default_rng(seed)
    layer = Layer(h, w)
    for (cx, cy, rx, ry, rot, irr, strength) in blobs:
        add_blob(layer, h, w, cx, cy, rx, ry, rng, irr=irr, rot=rot, strength=strength)
    layer.save(name)


def large(name: str, seed: int) -> None:
    h = w = 256
    rng = np.random.default_rng(seed)
    layer = Layer(h, w)
    add_blob(layer, h, w, 0.0, 0.02, 0.52, 0.62, rng, irr=0.11, rot=rng.uniform(-0.4, 0.4), strength=1.0)
    # One tiny satellite bead just outside the rim.
    ang = rng.uniform(0, 6.283)
    add_blob(layer, h, w, np.cos(ang) * 0.62, np.sin(ang) * 0.62, 0.14, 0.16, rng, irr=0.10, rot=0.0, strength=0.85)
    layer.save(name)


def cluster(name: str, seed: int) -> None:
    h = w = 256
    rng = np.random.default_rng(seed)
    layer = Layer(h, w)
    specs = [
        (0.0, -0.06, 0.42, 0.48, 1.0),
        (0.47, 0.28, 0.22, 0.25, 0.9),
        (-0.44, 0.34, 0.18, 0.20, 0.85),
        (0.16, -0.50, 0.16, 0.17, 0.8),
        (-0.38, -0.28, 0.12, 0.13, 0.75),
        (0.44, -0.22, 0.10, 0.11, 0.7),
    ]
    for (cx, cy, rx, ry, st) in specs:
        add_blob(layer, h, w, cx, cy, rx, ry, rng, irr=0.12, rot=rng.uniform(-0.6, 0.6), strength=st)
    layer.save(name)


def streak(name: str, seed: int) -> None:
    h, w = 256, 128
    rng = np.random.default_rng(seed)
    layer = Layer(h, w)
    add_blob(layer, h, w, 0.0, -0.52, 0.34, 0.30, rng, irr=0.10, rot=0.0, strength=1.0, streak=1.7)
    # Small trailing beads.
    add_blob(layer, h, w, 0.06, 0.52, 0.13, 0.15, rng, irr=0.12, strength=0.8, streak=0.35)
    add_blob(layer, h, w, -0.12, 0.80, 0.075, 0.09, rng, irr=0.12, strength=0.7)
    layer.save(name)


def smear(name: str, seed: int) -> None:
    h, w = 256, 512
    rng = np.random.default_rng(seed)
    layer = Layer(h, w)
    yy, xx = np.mgrid[0:h, 0:w].astype(np.float32)
    nx = xx / (w - 1) * 2 - 1
    ny = yy / (h - 1) * 2 - 1
    # Faint curved film band.
    warp = 0.18 * np.sin(nx * 2.1 + 0.6) * np.cos(nx * 0.9)
    band = np.exp(-((ny - warp - 0.05) / 0.42) ** 2)
    # Tileable-ish fine noise for uneven film.
    rng_photo = rng.random((8, 16)).astype(np.float32)
    n = np.kron(rng_photo, np.ones((h // 8, w // 16), dtype=np.float32))
    n2 = np.kron(rng.random((32, 64)).astype(np.float32), np.ones((h // 32, w // 64), dtype=np.float32))
    film = band * (0.55 + 0.35 * n + 0.15 * n2)
    edge = np.clip(1.0 - np.maximum(np.abs(nx), np.abs(ny) * 0.9), 0, 1) ** 0.6
    edge_band = np.exp(-((np.abs(ny - warp - 0.05) - 0.40) / 0.07) ** 2)
    a = (film * 0.10 + edge_band * 0.16) * edge
    layer.over(np.array([222, 231, 236], dtype=np.float32), np.clip(a, 0, 1))
    # Thin run-down rivulet lines.
    for k in range(4):
        x = rng.uniform(-0.8, 0.8)
        width = rng.uniform(0.012, 0.03)
        line = np.exp(-((nx - x) / width) ** 2) * (0.4 + 0.6 * rng.random())
        fade = 0.5 + 0.5 * np.sin(ny * 2.2 + rng.uniform(0, 6.0))
        layer.over(np.array([236, 243, 247], dtype=np.float32), np.clip(line * fade * 0.22, 0, 1))
    layer.save(name)


def main() -> None:
    small(
        "DropletSmall_01.png",
        11,
        [
            (0.0, 0.0, 0.62, 0.66, 0.2, 0.10, 1.0),
            (0.62, 0.55, 0.22, 0.24, 0.0, 0.12, 0.8),
        ],
    )
    small(
        "DropletSmall_02.png",
        23,
        [
            (0.0, -0.1, 0.55, 0.74, -0.5, 0.13, 1.0),
            (-0.58, 0.52, 0.24, 0.22, 0.4, 0.12, 0.8),
            (0.54, 0.32, 0.18, 0.20, 0.0, 0.12, 0.7),
        ],
    )
    large("DropletLarge_01.png", 31)
    large("DropletLarge_02.png", 47)
    cluster("DropletCluster_01.png", 59)
    streak("DropletStreak_01.png", 71)
    smear("WaterSmear_Subtle.png", 83)


if __name__ == "__main__":
    main()
