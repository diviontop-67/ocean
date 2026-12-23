#!/usr/bin/env python3
"""Generate a seamless six-face grey-blue storm skybox (1024x1024 faces).

Visual target: dark daytime under a mature cumulonimbus canopy - heavy slate-blue
cloud masses, cold silver highlights on upper billows, dark ragged undersides,
and soft grey fog at the horizon. No lightning baked in.
"""
from pathlib import Path
import math
import numpy as np
from PIL import Image

OUT = Path("assets/storm_grey")
OUT.mkdir(parents=True, exist_ok=True)
S = 1024


def hash3(ix, iy, iz, seed):
    ix = ix.astype(np.int64)
    iy = iy.astype(np.int64)
    iz = iz.astype(np.int64)
    n = ix * np.int64(374761393) + iy * np.int64(668265263) + iz * np.int64(2147483647) + np.int64(seed * 1442695041)
    n = (n ^ (n >> np.int64(13))) * np.int64(1274126177)
    n = n ^ (n >> np.int64(16))
    return (n & np.int64(0xFFFF)).astype(np.float32) / 65535.0


def vnoise3(x, y, z, seed):
    xi = np.floor(x).astype(np.int64)
    yi = np.floor(y).astype(np.int64)
    zi = np.floor(z).astype(np.int64)
    xf = (x - xi).astype(np.float32)
    yf = (y - yi).astype(np.float32)
    zf = (z - zi).astype(np.float32)
    u = xf * xf * (3 - 2 * xf)
    v = yf * yf * (3 - 2 * yf)
    w = zf * zf * (3 - 2 * zf)
    c000 = hash3(xi, yi, zi, seed)
    c100 = hash3(xi + 1, yi, zi, seed)
    c010 = hash3(xi, yi + 1, zi, seed)
    c110 = hash3(xi + 1, yi + 1, zi, seed)
    c001 = hash3(xi, yi, zi + 1, seed)
    c101 = hash3(xi + 1, yi, zi + 1, seed)
    c011 = hash3(xi, yi + 1, zi + 1, seed)
    c111 = hash3(xi + 1, yi + 1, zi + 1, seed)
    x00 = c000 + (c100 - c000) * u
    x10 = c010 + (c110 - c010) * u
    x01 = c001 + (c101 - c001) * u
    x11 = c011 + (c111 - c011) * u
    y0 = x00 + (x10 - x00) * v
    y1 = x01 + (x11 - x01) * v
    return y0 + (y1 - y0) * w


def fbm3(dx, dy, dz, scale, octaves, seed, lacunarity=2.03, gain=0.5):
    amp = 1.0
    total = 0.0
    norm = 0.0
    freq = scale
    for o in range(octaves):
        total += amp * vnoise3(dx * freq + 17.3 * o, dy * freq - 9.1 * o, dz * freq + 4.7 * o, seed + o * 131)
        norm += amp
        amp *= gain
        freq *= lacunarity
    return total / norm


def smoothstep(e0, e1, x):
    t = np.clip((x - e0) / (e1 - e0), 0.0, 1.0)
    return t * t * (3 - 2 * t)


# Face vector mapping: return direction components (x, y up, z) for each face pixel.
def face_dirs(face):
    lin = np.linspace(-1.0, 1.0, S, dtype=np.float32)
    u, v = np.meshgrid(lin, lin)  # u right, v down; image up = -v
    up = -v
    if face == "+X":
        x, y, z = np.ones_like(u), up, -u
    elif face == "-X":
        x, y, z = -np.ones_like(u), up, u
    elif face == "+Z":
        x, y, z = u, up, np.ones_like(u)
    elif face == "-Z":
        x, y, z = -u, up, -np.ones_like(u)
    elif face == "+Y":
        x, y, z = u, np.ones_like(u), -v
    else:  # -Y
        x, y, z = u, -np.ones_like(u), v
    ln = np.sqrt(x * x + y * y + z * z)
    return x / ln, y / ln, z / ln


# Palette (sRGB 0..1)
ZENITH = np.array([48, 62, 82], dtype=np.float32) / 255.0
HORIZON = np.array([150, 162, 176], dtype=np.float32) / 255.0
FOG = np.array([156, 165, 176], dtype=np.float32) / 255.0
C_SHADOW = np.array([20, 30, 46], dtype=np.float32) / 255.0
C_DARK = np.array([32, 46, 66], dtype=np.float32) / 255.0
C_MID = np.array([70, 88, 112], dtype=np.float32) / 255.0
C_LIT = np.array([146, 166, 188], dtype=np.float32) / 255.0
C_CAP = np.array([218, 231, 242], dtype=np.float32) / 255.0
LIGHT = np.array([-0.55, 0.72, -0.42], dtype=np.float32)
LIGHT /= np.linalg.norm(LIGHT)

faces = ["+X", "-X", "+Z", "-Z", "+Y", "-Y"]
previews = []
for face in faces:
    dx, dy, dz = face_dirs(face)
    # Large-scale cloud masses + billow detail
    macro = fbm3(dx, dy, dz, 2.1, 4, 11)
    detail = fbm3(dx, dy, dz, 5.6, 3, 23)
    fine = fbm3(dx, dy, dz, 12.5, 2, 41)
    density_raw = macro * 0.68 + detail * 0.24 + fine * 0.08

    # The cloud canopy is densest overhead and forms a ragged base near the horizon.
    overhead = smoothstep(-0.15, 0.55, dy)
    coverage = 0.34 + 0.40 * overhead
    density = smoothstep(1.0 - coverage - 0.16, 1.0 - coverage + 0.16, density_raw)

    # Directional lighting from upper-left: sample density shifted toward the light
    # to get silver rims on the light-facing lobes.
    sx, sy, sz = dx + LIGHT[0] * 0.055, dy + LIGHT[1] * 0.055, dz + LIGHT[2] * 0.055
    ln = np.sqrt(sx * sx + sy * sy + sz * sz)
    macro_l = fbm3(sx / ln, sy / ln, sz / ln, 2.1, 4, 11)
    detail_l = fbm3(sx / ln, sy / ln, sz / ln, 5.6, 3, 23)
    density_l_raw = macro_l * 0.68 + detail_l * 0.24 + fine * 0.08
    edge = np.clip((density_raw - density_l_raw) * 4.2 + 0.18 * (detail - 0.5) + 0.25 * (macro - 0.5), -1.0, 1.0)
    lit = smoothstep(0.02, 0.70, edge) * density
    cap = smoothstep(0.40, 0.85, edge) * density * (0.45 + 0.55 * overhead)

    # Vertical body shading inside the cloud (darker undersides, lighter folds)
    body_t = smoothstep(0.28, 0.78, density_raw)
    cloud_col = C_SHADOW[None, None, :] * (1 - body_t[..., None]) + C_DARK[None, None, :] * body_t[..., None]
    mid_t = smoothstep(0.48, 0.82, detail * 0.6 + macro * 0.4)
    cloud_col = cloud_col * (1 - 0.55 * mid_t[..., None]) + C_MID[None, None, :] * (0.55 * mid_t[..., None])
    cloud_col = cloud_col * (1 - 0.86 * lit[..., None]) + C_LIT[None, None, :] * (0.86 * lit[..., None])
    cloud_col = cloud_col * (1 - 0.75 * cap[..., None]) + C_CAP[None, None, :] * (0.75 * cap[..., None])

    # Base sky gradient (mostly hidden overhead, visible through gaps & at horizon)
    sky_t = smoothstep(-0.12, 0.85, dy)
    sky = HORIZON[None, None, :] * (1 - sky_t[..., None]) + ZENITH[None, None, :] * sky_t[..., None]

    # Horizon fog band (soft, thick grey-blue haze)
    horizon_band = np.exp(-(dy / 0.16) ** 2)
    fog_t = np.clip(horizon_band * 0.92 + 0.06, 0.0, 1.0)
    sky = sky * (1 - fog_t[..., None]) + FOG[None, None, :] * fog_t[..., None]

    # Clouds fade into the horizon haze (less contrast near horizon)
    cloud_alpha = np.clip(density * (0.94 - 0.52 * horizon_band), 0.0, 1.0)
    col = sky * (1 - cloud_alpha[..., None]) + cloud_col * cloud_alpha[..., None]

    # Subtle lighter open glow near horizon for depth
    glow = np.exp(-((dy - 0.02) / 0.08) ** 2) * 0.12
    col = col + glow[..., None] * np.array([0.82, 0.88, 0.95], dtype=np.float32)

    col = np.clip(col, 0.0, 1.0)
    img = Image.fromarray((col * 255 + 0.5).astype(np.uint8), "RGB")
    img.save(OUT / f"sky2_{face.replace('+','p').replace('-','n')}.png")
    previews.append(img.resize((340, 340), Image.LANCZOS))

# Contact sheet preview
sheet = Image.new("RGB", (340 * 3, 340 * 2))
for i, im in enumerate(previews):
    sheet.paste(im, ((i % 3) * 340, (i // 3) * 340))
sheet.save(OUT / "sky2_preview.png")
print("storm skybox faces saved")
