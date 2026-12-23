#!/usr/bin/env python3
"""Generate the V2 dark storm-sky texture set (assets/sky_v2).

Procedural numpy + Pillow art: smooth spectral fbm, gentle domain warping,
soft-density alpha, 2.5D relief shading and a cold charcoal/slate/navy palette.
No network or external image inputs.

Usage:
  python tools/gen_storm_sky_v2.py              # all textures + contact sheet
  python tools/gen_storm_sky_v2.py SkyUp Shelf  # subset
"""
from __future__ import annotations

import sys
from pathlib import Path

import numpy as np
from PIL import Image, ImageDraw, ImageFont

ROOT = Path(__file__).resolve().parent.parent
OUT = ROOT / "assets" / "sky_v2"

# Cold storm palette. Every stop has R < G < B (no green/warm/cyan casts).
CLOUD_RAMP = [
    (0.00, (8, 13, 20)),
    (0.16, (15, 23, 34)),
    (0.34, (25, 36, 51)),
    (0.52, (38, 52, 70)),
    (0.68, (54, 70, 90)),
    (0.82, (78, 96, 116)),
    (0.93, (108, 126, 146)),
    (1.00, (140, 158, 178)),
]

SKY_UP_RAMP = [
    (0.00, (17, 25, 36)),
    (0.24, (25, 36, 50)),
    (0.48, (36, 50, 68)),
    (0.70, (49, 65, 85)),
    (0.88, (64, 82, 103)),
    (1.00, (82, 100, 122)),
]

SKY_SIDE_RAMP = [
    (0.00, (17, 25, 36)),
    (0.20, (25, 36, 50)),
    (0.38, (34, 47, 63)),
    (0.52, (43, 58, 77)),
    (0.64, (55, 72, 91)),
    (0.74, (70, 86, 104)),
    (0.80, (78, 94, 112)),
    (0.86, (68, 84, 102)),
    (0.92, (52, 67, 85)),
    (1.00, (36, 48, 63)),
]

SKY_DOWN_RAMP = [
    (0.00, (8, 12, 19)),
    (0.22, (13, 20, 30)),
    (0.46, (20, 30, 43)),
    (0.70, (29, 41, 57)),
    (0.88, (40, 54, 72)),
    (1.00, (52, 67, 86)),
]


# ---------------------------------------------------------------------------
# Noise / field helpers
# ---------------------------------------------------------------------------
def smoothstep(e0: float, e1: float, x: np.ndarray) -> np.ndarray:
    t = np.clip((x - e0) / (e1 - e0 + 1e-9), 0.0, 1.0)
    return (t * t * (3.0 - 2.0 * t)).astype(np.float32)


def grid_xy(w: int, h: int) -> tuple[np.ndarray, np.ndarray]:
    x = ((np.arange(w, dtype=np.float32) + 0.5) / w)[None, :] + np.zeros((h, 1), np.float32)
    y = ((np.arange(h, dtype=np.float32) + 0.5) / h)[:, None] + np.zeros((1, w), np.float32)
    return x, y


def _smooth_norm(field: np.ndarray) -> np.ndarray:
    """Robustly map a zero-mean field to (0, 1) with soft tails."""
    lo, med, hi = np.percentile(field, (2.0, 50.0, 98.0))
    scale = max(float(med - lo), float(hi - med), 1e-6)
    z = (field - med) / scale * 1.3
    return (0.5 + 0.5 * np.tanh(z)).astype(np.float32)


def _spectral(w: int, h: int, seed: int, cx: float, cy: float, octaves: int,
              persistence: float) -> np.ndarray:
    """Exact-periodic band-limited fractal field in [0, 1] via FFT shaping.

    cx / cy are base feature counts across width / height; energy follows a
    power law down to octaves with a Gaussian high cut, so it tiles seamlessly
    on both axes and has no grid-aligned value-noise artefacts.
    """
    rng = np.random.default_rng(seed)
    noise = rng.standard_normal((h, w)).astype(np.float32)
    spec = np.fft.rfft2(noise)
    fx = np.fft.rfftfreq(w, d=1.0 / w)[None, :]
    fy = np.fft.fftfreq(h, d=1.0 / h)[:, None]
    cx = max(float(cx), 1e-3)
    cy = max(float(cy), 1e-3)
    f = np.sqrt((fx / cx) ** 2 + (fy / cy) ** 2)
    alpha = -np.log2(np.clip(persistence, 0.08, 0.95))
    filt = np.zeros_like(f)
    nz = f > 1e-6
    filt[nz] = f[nz] ** (-alpha)
    filt *= smoothstep(0.28, 0.85, f)
    # Highest octave is the band edge; clamp to below Nyquist on both axes.
    high = float(2 ** max(0, octaves - 1))
    high = min(high, 0.45 * w / cx, 0.45 * h / cy)
    high = max(high, 1.0)
    filt *= np.exp(-0.5 * (f / high) ** 2)
    out = np.fft.irfft2(spec * filt, s=(h, w)).astype(np.float32)
    return _smooth_norm(out)


def fbm(w: int, h: int, seed: int, cx: float, cy: float, octaves: int = 5,
        persistence: float = 0.52) -> np.ndarray:
    return _spectral(w, h, seed, cx, cy, octaves, persistence)


def bilinear_wrap(field: np.ndarray, xs: np.ndarray, ys: np.ndarray) -> np.ndarray:
    h, w = field.shape
    x0f = np.floor(xs)
    y0f = np.floor(ys)
    tx = (xs - x0f).astype(np.float32)
    ty = (ys - y0f).astype(np.float32)
    x0 = x0f.astype(np.int32) % w
    y0 = y0f.astype(np.int32) % h
    x1 = (x0 + 1) % w
    y1 = (y0 + 1) % h
    a = field[y0, x0]
    b = field[y0, x1]
    c = field[y1, x0]
    d = field[y1, x1]
    top = a + (b - a) * tx
    bot = c + (d - c) * tx
    return (top + (bot - top) * ty).astype(np.float32)


def warp_field(field: np.ndarray, dx: np.ndarray, dy: np.ndarray,
               amp_x: float, amp_y: float) -> np.ndarray:
    """Periodic domain warp. amp_x/amp_y are peak offset fractions of size."""
    h, w = field.shape
    xs = np.arange(w, dtype=np.float32)[None, :] + (dx - 0.5) * (2.0 * amp_x * w)
    ys = np.arange(h, dtype=np.float32)[:, None] + (dy - 0.5) * (2.0 * amp_y * h)
    return bilinear_wrap(field, xs, ys)


def _lowres_fbm(w: int, h: int, seed: int, cx: float, cy: float,
                octaves: int = 2) -> np.ndarray:
    """Quarter-resolution smooth field resampled upward (for gentle warps)."""
    sw = max(48, w // 4)
    sh = max(48, h // 4)
    small = fbm(sw, sh, seed, cx, cy, octaves, 0.35)
    xs = (((np.arange(w, dtype=np.float32) + 0.5) * sw / w) - 0.5)[None, :]
    ys = (((np.arange(h, dtype=np.float32) + 0.5) * sh / h) - 0.5)[:, None]
    return bilinear_wrap(small, xs, ys)


def warped_noise(w: int, h: int, seed: int, cx: float, cy: float, octaves: int,
                 amp_x: float, amp_y: float, warp_cx: float = 1.6,
                 warp_cy: float = 1.6, persistence: float = 0.27) -> np.ndarray:
    base = fbm(w, h, seed, cx, cy, octaves, persistence)
    dx = _lowres_fbm(w, h, seed + 101, warp_cx, warp_cy, 2)
    dy = _lowres_fbm(w, h, seed + 202, warp_cx, warp_cy, 2)
    return warp_field(base, dx, dy, amp_x, amp_y)


def gaussian_blur(a: np.ndarray, sigma: float, wrap: bool = True) -> np.ndarray:
    if sigma <= 0:
        return a
    pad = 0 if wrap else int(3 * sigma) + 1
    src = a if wrap else np.pad(a, pad, mode="reflect")
    h, w = src.shape
    fy = np.fft.fftfreq(h)[:, None]
    fx = np.fft.rfftfreq(w)[None, :]
    filt = np.exp(-2.0 * (np.pi * sigma) ** 2 * (fx * fx + fy * fy))
    out = np.fft.irfft2(np.fft.rfft2(src) * filt, s=(h, w)).astype(np.float32)
    return out if wrap else out[pad:pad + a.shape[0], pad:pad + a.shape[1]]


def gaussian_blur_xwrap(a: np.ndarray, sigma: float) -> np.ndarray:
    pad = int(3 * sigma) + 2
    ap = np.concatenate([a[:, -pad:], a, a[:, :pad]], axis=1)
    return gaussian_blur(ap, sigma, wrap=False)[:, pad:-pad]


def relief_dev(height: np.ndarray, light: tuple[float, float] = (-0.55, -0.66),
               scale: float | None = None, wrap: bool = False,
               wrap_x: bool = False) -> np.ndarray:
    """Slope-based directional light deviation from a flat surface (~[-0.5, 0.5])."""
    h, w = height.shape
    if scale is None:
        scale = 0.075 * min(w, h)
    if wrap:
        gx = (np.roll(height, -1, axis=1) - np.roll(height, 1, axis=1)) * 0.5 * scale
        gy = (np.roll(height, -1, axis=0) - np.roll(height, 1, axis=0)) * 0.5 * scale
    elif wrap_x:
        gx = (np.roll(height, -1, axis=1) - np.roll(height, 1, axis=1)) * 0.5 * scale
        gy, _ = np.gradient(height)
        gy = gy * scale
    else:
        gy, gx = np.gradient(height)
        gx = gx * scale
        gy = gy * scale
    lx, ly, lz = light[0], light[1], 0.78
    ln = (lx * lx + ly * ly + lz * lz) ** 0.5
    nx, ny, nz = -gx, -gy, np.ones_like(height)
    inv = 1.0 / np.sqrt(nx * nx + ny * ny + nz * nz)
    dot = (nx * lx + ny * ly + nz * lz) * inv / ln
    flat = lz / ln
    return (dot - flat).astype(np.float32)


def ridge_shadow(height: np.ndarray, sigma: float, wrap: bool = False) -> np.ndarray:
    """Positive in local valleys (cavities), negative on local crests."""
    return (gaussian_blur(height, sigma, wrap=wrap) - height).astype(np.float32)


def norm_quantile(field: np.ndarray, lo: float = 2.0, hi: float = 98.0) -> np.ndarray:
    a, b = np.percentile(field, (lo, hi))
    return np.clip((field - a) / (b - a + 1e-9), 0.0, 1.0).astype(np.float32)


def ramp(lum: np.ndarray, stops: list[tuple[float, tuple[int, int, int]]]) -> np.ndarray:
    lum = np.clip(lum, 0.0, 1.0)
    ts = np.array([s[0] for s in stops], np.float32)
    cs = np.array([s[1] for s in stops], np.float32) / 255.0
    out = np.empty(lum.shape + (3,), np.float32)
    for ch in range(3):
        out[..., ch] = np.interp(lum, ts, cs[:, ch])
    return out


def border_fade(w: int, h: int, mx: float, my: float) -> np.ndarray:
    """Exact-zero-at-border smooth feather; mx/my are half-fade fractions."""
    x = (np.arange(w, dtype=np.float32) + 0.5) / w
    y = (np.arange(h, dtype=np.float32) + 0.5) / h
    fx = smoothstep(0.0, mx, x) * smoothstep(1.0, 1.0 - mx, x)
    fy = smoothstep(0.0, my, y) * smoothstep(1.0, 1.0 - my, y)
    return (fy[:, None] * fx[None, :]).astype(np.float32)


def gaussian_lobe(x: np.ndarray, y: np.ndarray, cx: float, cy: float,
                  rx: float, ry: float, power: float = 1.5) -> np.ndarray:
    dx = (x - cx) / rx
    dy = (y - cy) / ry
    return np.exp(-0.5 * (dx * dx + dy * dy) ** (power * 0.5)).astype(np.float32)


def soft_union(fields: list[np.ndarray], k: float = 0.12) -> np.ndarray:
    m = fields[0]
    for f in fields[1:]:
        m = np.maximum(m, f)
    s = np.zeros_like(m)
    for f in fields:
        s += np.exp((f - m) / k)
    return (m + k * np.log(s)).astype(np.float32)


def lobe_union(x: np.ndarray, y: np.ndarray,
               lobes: list[tuple[float, float, float, float, float]],
               k: float = 0.12, power: float = 1.5) -> np.ndarray:
    fields = [wt * gaussian_lobe(x, y, cx, cy, rx, ry, power) for cx, cy, rx, ry, wt in lobes]
    return soft_union(fields, k=k)


def calibrated_alpha(mass: np.ndarray, edge: np.ndarray, target_cov: float,
                     width: float = 0.22) -> tuple[np.ndarray, float]:
    """Pick the smoothstep threshold that hits target alpha>0.5 coverage.

    If the geometry cannot reach the target, stay slightly under the maximum
    edge coverage so the threshold never saturates and hardens the silhouette.
    """
    max_cov = float((edge > 0.5).mean())
    target_cov = min(target_cov, max_cov * 0.95)
    lo = float(mass.min()) - width
    hi = float(mass.max())
    for _ in range(32):
        mid = 0.5 * (lo + hi)
        a = smoothstep(mid, mid + width, mass) * edge
        cov = float((a > 0.5).mean())
        if cov > target_cov:
            lo = mid
        else:
            hi = mid
    t = 0.5 * (lo + hi)
    alpha = smoothstep(t, t + width, mass) * edge
    return alpha.astype(np.float32), t


def cool_clip(rgb: np.ndarray) -> np.ndarray:
    rgb = rgb.copy()
    rgb[..., 0] *= 0.975
    rgb[..., 2] *= 1.025
    return np.clip(rgb, 0.0, 1.0)


# ---------------------------------------------------------------------------
# Save + verification
# ---------------------------------------------------------------------------
STATS: dict[str, dict] = {}


def save_image(name: str, rgb: np.ndarray | None, alpha: np.ndarray | None,
               opaque: bool = False, extra: dict | None = None) -> None:
    h, w = (alpha if alpha is not None else rgb).shape[:2]
    if opaque:
        rgb8 = np.clip(rgb * 255.0 + 0.5, 0, 255).astype(np.uint8)
        img = Image.fromarray(rgb8, "RGB")
        img.save(OUT / f"{name}.png")
        stats = {
            "file": f"{name}.png",
            "size": [w, h],
            "mode": "RGB (opaque)",
            "coverage": 1.0,
            "mean_rgb": tuple(int(round(v)) for v in rgb8.reshape(-1, 3).mean(axis=0)),
            "edge_alpha": {"top": 1.0, "bottom": 1.0, "left": 1.0, "right": 1.0},
        }
    else:
        a = np.clip(alpha, 0.0, 1.0).astype(np.float32)
        a[0, :] = a[-1, :] = 0.0
        a[:, 0] = a[:, -1] = 0.0
        rgba = np.concatenate([np.clip(rgb, 0.0, 1.0), a[..., None]], axis=-1)
        rgba8 = np.clip(rgba * 255.0 + 0.5, 0, 255).astype(np.uint8)
        img = Image.fromarray(rgba8, "RGBA")
        img.save(OUT / f"{name}.png")
        opaque_mask = a > 0.5
        mean = (rgba8[..., :3][opaque_mask].mean(axis=0) if opaque_mask.any()
                else np.zeros(3))
        stats = {
            "file": f"{name}.png",
            "size": [w, h],
            "mode": "RGBA",
            "coverage": float(opaque_mask.mean()),
            "mean_rgb": tuple(int(round(v)) for v in mean),
            "edge_alpha": {
                "top": float(a[0, :].mean()),
                "bottom": float(a[-1, :].mean()),
                "left": float(a[:, 0].mean()),
                "right": float(a[:, -1].mean()),
            },
        }
    if extra:
        stats.update(extra)
    STATS[name] = stats
    ea = stats["edge_alpha"]
    extra_txt = ""
    if "seam_h" in stats:
        extra_txt += f" seamH={stats['seam_h']:.2f}"
    if "seam_v" in stats:
        extra_txt += f" seamV={stats['seam_v']:.2f}"
    if "pouches" in stats:
        extra_txt += f" pouches={stats['pouches']}"
    print(
        f"{name:26s} {w:4d}x{h:<4d} cov={stats['coverage']:.3f} "
        f"meanRGB={stats['mean_rgb']} edge(a)="
        f"{ea['top']:.3f}/{ea['bottom']:.3f}/{ea['left']:.3f}/{ea['right']:.3f}"
        f"{extra_txt}"
    )


def seam_metrics(rgb: np.ndarray, horizontal: bool = True, vertical: bool = True) -> dict:
    """Wrap-seam discontinuity vs typical adjacent-pixel difference."""
    u8 = np.clip(rgb * 255.0 + 0.5, 0, 255).astype(np.float32)
    out = {}
    if horizontal:
        dseam = float(np.abs(u8[:, 0] - u8[:, -1]).mean())
        dint = float(np.abs(u8[:, 1:] - u8[:, :-1]).mean())
        out["seam_h"] = dseam / (dint + 1e-6)
        out["seam_h_abs"] = dseam
    if vertical:
        dseam = float(np.abs(u8[0, :] - u8[-1, :]).mean())
        dint = float(np.abs(u8[1:, :] - u8[:-1, :]).mean())
        out["seam_v"] = dseam / (dint + 1e-6)
        out["seam_v_abs"] = dseam
    return out


# ---------------------------------------------------------------------------
# 1) SkyUp - seamless opaque storm cloud ceiling
# ---------------------------------------------------------------------------
def make_sky_up() -> None:
    w = h = 1024
    big = warped_noise(w, h, 1141, 1.8, 1.8, 3, 0.030, 0.030, 1.4, 1.4, persistence=0.28)
    base = warped_noise(w, h, 1101, 2.8, 2.8, 5, 0.028, 0.028, 1.6, 1.6, persistence=0.26)
    mid = warped_noise(w, h, 1111, 6.0, 6.0, 4, 0.022, 0.022, 1.6, 1.6, persistence=0.25)
    fine = warped_noise(w, h, 1121, 12.0, 12.0, 2, 0.015, 0.015, 1.6, 1.6, persistence=0.25)

    mass = 0.56 * base + 0.20 * big + 0.16 * (mid - 0.5) + 0.08 * (fine - 0.5)
    height = 0.55 * base + 0.20 * big + 0.17 * mid + 0.08 * fine
    hs = gaussian_blur(height, 10.0, wrap=True)
    rel = relief_dev(hs, (-0.55, -0.65), scale=0.11 * w, wrap=True)
    cav = ridge_shadow(hs, 26.0, wrap=True)

    lum_raw = (
        0.50
        + 0.50 * (mass - 0.5)
        + 0.62 * rel
        - 0.50 * cav
        + 0.05 * (fine - 0.5)
        + 0.04 * (mid - 0.5)
    )
    lum = norm_quantile(lum_raw, 1.0, 99.0) * 0.82 + 0.10
    rgb = ramp(lum, SKY_UP_RAMP)
    extra = seam_metrics(rgb, True, True)
    save_image("StormSkyV2_SkyUp", rgb, None, opaque=True, extra=extra)


# ---------------------------------------------------------------------------
# 2) SkySide - horizontally seamless 2:1 side skybox face
# ---------------------------------------------------------------------------
def make_sky_side() -> None:
    w, h = 2048, 1024
    seed = 1201
    big = warped_noise(w, h, seed + 50, 1.6, 2.0, 3, 0.026, 0.018, 1.2, 1.5, persistence=0.28)
    base = warped_noise(w, h, seed, 3.0, 3.8, 5, 0.022, 0.016, 1.4, 1.6, persistence=0.26)
    mid = warped_noise(w, h, seed + 10, 6.0, 7.5, 4, 0.018, 0.012, 1.4, 1.6, persistence=0.25)
    fine = warped_noise(w, h, seed + 20, 12.0, 15.0, 2, 0.012, 0.010, 1.4, 1.6, persistence=0.25)
    wisp = warped_noise(w, h, seed + 30, 4.5, 17.0, 3, 0.014, 0.010, 1.4, 2.0, persistence=0.27)

    y = ((np.arange(h, dtype=np.float32) + 0.5) / h)[:, None] + np.zeros((1, w), np.float32)
    deck_env = 1.0 - smoothstep(0.58, 0.90, y)
    wisp_env = np.exp(-((y - 0.735) / 0.095) ** 2)
    glow_env = np.exp(-((y - 0.655) / 0.11) ** 2)

    # Vertical luminance spine: dark deck -> cold horizon haze -> darker bottom.
    y_stops = np.array([0.00, 0.22, 0.48, 0.64, 0.74, 0.82, 0.88, 0.93, 0.975, 1.00], np.float32)
    l_stops = np.array([0.12, 0.20, 0.31, 0.41, 0.52, 0.64, 0.78, 0.70, 0.48, 0.37], np.float32)
    base_lum = np.interp(y, y_stops, l_stops).astype(np.float32)

    mass_z = 0.56 * (base - 0.5) + 0.20 * (big - 0.5) + 0.16 * (mid - 0.5) + 0.08 * (fine - 0.5)
    height = 0.54 * base + 0.20 * big + 0.17 * mid + 0.09 * fine
    hs = gaussian_blur_xwrap(height, 10.0)
    rel = relief_dev(hs, (-0.52, -0.64), scale=0.12 * h, wrap_x=True)
    cav = (gaussian_blur_xwrap(hs, 26.0) - hs).astype(np.float32)

    lum = (
        base_lum
        + deck_env * (0.38 * mass_z + 0.42 * rel - 0.32 * cav)
        + 0.045 * wisp_env * (wisp - 0.5)
        + 0.065 * glow_env * (0.45 + 0.55 * base)
        + 0.025 * (fine - 0.5) * deck_env
    )
    rgb = ramp(lum, SKY_SIDE_RAMP)
    rgb = cool_clip(rgb)
    extra = seam_metrics(rgb, True, False)
    save_image("StormSkyV2_SkySide", rgb, None, opaque=True, extra=extra)


# ---------------------------------------------------------------------------
# 3) SkyDown - seamless opaque dark abyss / sea haze
# ---------------------------------------------------------------------------
def make_sky_down() -> None:
    w = h = 1024
    big = warped_noise(w, h, 1341, 1.8, 1.8, 3, 0.030, 0.030, 1.4, 1.4, persistence=0.28)
    base = warped_noise(w, h, 1301, 2.8, 2.8, 5, 0.028, 0.028, 1.6, 1.6, persistence=0.26)
    mid = warped_noise(w, h, 1311, 6.0, 6.0, 4, 0.022, 0.022, 1.6, 1.6, persistence=0.25)
    fine = warped_noise(w, h, 1321, 12.0, 12.0, 2, 0.015, 0.015, 1.6, 1.6, persistence=0.25)

    mass = 0.56 * base + 0.20 * big + 0.16 * (mid - 0.5) + 0.08 * (fine - 0.5)
    height = 0.55 * base + 0.20 * big + 0.17 * mid + 0.08 * fine
    hs = gaussian_blur(height, 12.0, wrap=True)
    rel = relief_dev(hs, (-0.52, -0.64), scale=0.10 * w, wrap=True)
    cav = ridge_shadow(hs, 28.0, wrap=True)

    lum_raw = (
        0.50
        + 0.46 * (mass - 0.5)
        + 0.52 * rel
        - 0.42 * cav
        + 0.05 * (fine - 0.5)
        + 0.04 * (mid - 0.5)
    )
    lum = norm_quantile(lum_raw, 1.0, 99.0) * 0.82 + 0.07
    rgb = ramp(lum, SKY_DOWN_RAMP)
    extra = seam_metrics(rgb, True, True)
    save_image("StormSkyV2_SkyDown", rgb, None, opaque=True, extra=extra)


# ---------------------------------------------------------------------------
# 4/5) Canopy A/B - overhead soft storm-cloud sheets (65-80% coverage)
# ---------------------------------------------------------------------------
def make_canopy(variant: str) -> None:
    w = h = 1024
    seed = 2101 if variant == "A" else 2207
    x, y = grid_xy(w, h)
    dx = _lowres_fbm(w, h, seed + 1, 1.6, 1.6, 2)
    dy = _lowres_fbm(w, h, seed + 2, 1.6, 1.6, 2)

    big = warped_noise(w, h, seed + 40, 1.8, 1.8, 4, 0.032, 0.032, 1.5, 1.5, persistence=0.28)
    base = warped_noise(w, h, seed, 2.8, 2.8, 5, 0.030, 0.030, 1.5, 1.5, persistence=0.27)
    mid = warped_noise(w, h, seed + 10, 5.2, 5.2, 4, 0.024, 0.024, 1.5, 1.5, persistence=0.26)
    fine = warped_noise(w, h, seed + 20, 9.5, 9.5, 2, 0.014, 0.014, 1.5, 1.5, persistence=0.25)
    holes = warped_noise(w, h, seed + 30, 2.2, 2.2, 3, 0.030, 0.030, 1.5, 1.5, persistence=0.28)

    # Smooth additive billow field: big overlapping lumps (no sharp union creases).
    xw = x + (dx - 0.5) * 0.10
    yw = y + (dy - 0.5) * 0.10
    rng = np.random.default_rng(seed)
    lsum = np.zeros((h, w), np.float32)
    for gy in range(4):
        for gx in range(4):
            cx = (gx + 0.5) / 4.0 + rng.uniform(-0.08, 0.08)
            cy = (gy + 0.5) / 4.0 + rng.uniform(-0.08, 0.08)
            r = rng.uniform(0.150, 0.245)
            wt = rng.uniform(0.68, 1.00)
            lsum += wt * gaussian_lobe(xw, yw, cx, cy, r * rng.uniform(0.9, 1.2),
                                        r * rng.uniform(0.85, 1.15), power=1.3)
    lsum = gaussian_blur(lsum, 2.5, wrap=True)
    lsum = lsum / (float(lsum.max()) + 1e-6)
    lsum = np.power(np.clip(lsum, 0.0, 1.0), 1.25).astype(np.float32)

    # Irregular rounded-square (superellipse) cloud envelope + wide border feather.
    u = 2.0 * x - 1.0
    v = 2.0 * y - 1.0
    rr = (np.abs(u) ** 2.2 + np.abs(v) ** 2.2) ** (1.0 / 2.2)
    radial = smoothstep(1.42, 0.72, rr + 0.28 * (holes - 0.5))
    edge = radial * border_fade(w, h, 0.065, 0.065)
    target = 0.72 if variant == "A" else 0.69

    mass_raw = (
        0.32 * base + 0.14 * big + 0.14 * (mid - 0.5) + 0.42 * lsum
        + 0.10 * (holes - 0.5) + 0.04 * (fine - 0.5)
    )
    mass = norm_quantile(mass_raw, 0.5, 99.5)
    alpha, thr = calibrated_alpha(mass, edge, target, width=0.34)
    alpha = gaussian_blur(alpha, 2.2, wrap=False)

    height = 0.28 * base + 0.12 * big + 0.12 * mid + 0.44 * lsum + 0.04 * fine
    hs = gaussian_blur(height, 6.0, wrap=True)
    rel = relief_dev(hs, (-0.55, -0.65), scale=0.16 * w, wrap=True)
    cav = ridge_shadow(hs, 20.0, wrap=True)
    deep = smoothstep(0.50, 0.22, big + 0.20 * (base - 0.5))
    lum_raw = (
        0.50
        + 0.42 * (height - 0.5)
        + 0.46 * rel
        - 0.58 * cav
        - 0.08 * deep
        + 0.05 * (mid - 0.5)
        + 0.02 * (fine - 0.5)
    )
    n = norm_quantile(lum_raw, 1.5, 98.5)
    lum = 0.06 + 0.82 * n
    rgb = cool_clip(ramp(lum, CLOUD_RAMP))
    save_image(f"StormSkyV2_Canopy_{variant}", rgb, alpha,
               extra={"threshold": round(float(thr), 4)})


# ---------------------------------------------------------------------------
# 6) Shelf - broad low gust-front wedge
# ---------------------------------------------------------------------------
def make_shelf() -> None:
    w, h = 1536, 512
    x, y = grid_xy(w, h)
    dx = _lowres_fbm(w, h, 3101, 1.7, 1.4, 2)
    dy = _lowres_fbm(w, h, 3102, 1.7, 1.4, 2)
    xw = x + 0.050 * (dx - 0.5)
    yw = y + 0.100 * (dy - 0.5)

    lobes = [
        (0.16, 0.39, 0.17, 0.23, 1.06),
        (0.28, 0.36, 0.20, 0.21, 1.02),
        (0.43, 0.40, 0.22, 0.18, 1.00),
        (0.59, 0.43, 0.23, 0.16, 0.97),
        (0.74, 0.46, 0.20, 0.13, 0.94),
        (0.88, 0.50, 0.14, 0.09, 0.88),
        (0.09, 0.51, 0.09, 0.14, 0.95),
        (0.22, 0.56, 0.16, 0.12, 0.95),
        (0.23, 0.28, 0.15, 0.08, 0.90),
        (0.40, 0.30, 0.17, 0.072, 0.90),
        (0.58, 0.34, 0.17, 0.065, 0.88),
        (0.74, 0.38, 0.15, 0.055, 0.84),
        (0.37, 0.55, 0.18, 0.09, 0.92),
        (0.54, 0.57, 0.19, 0.085, 0.90),
        (0.70, 0.58, 0.15, 0.07, 0.84),
    ]
    field = lobe_union(xw, yw, lobes, k=0.20, power=1.25)
    fringe_lobes = [
        (0.16, 0.65, 0.08, 0.12, 0.78),
        (0.27, 0.68, 0.09, 0.13, 0.82),
        (0.39, 0.69, 0.085, 0.12, 0.80),
        (0.51, 0.70, 0.10, 0.125, 0.80),
        (0.63, 0.69, 0.085, 0.11, 0.76),
        (0.74, 0.66, 0.07, 0.095, 0.70),
        (0.83, 0.62, 0.06, 0.08, 0.62),
    ]
    ffield = lobe_union(xw, yw, fringe_lobes, k=0.14, power=1.15)

    strata = warped_noise(w, h, 3121, 5.5, 2.2, 4, 0.020, 0.015, 1.4, 1.3, persistence=0.27)
    strata2 = fbm(w, h, 3122, 10.0, 3.5, 3, 0.26)
    mid = warped_noise(w, h, 3131, 3.5, 3.5, 4, 0.022, 0.020, 1.4, 1.4, persistence=0.26)
    vstreak = warped_noise(w, h, 3141, 12.0, 1.8, 4, 0.016, 0.012, 1.4, 1.8, persistence=0.27)
    fine = fbm(w, h, 3151, 14.0, 6.0, 2, 0.25)

    edge = border_fade(w, h, 0.025, 0.070)
    streakmod = np.clip(0.22 + 1.5 * (vstreak - 0.5), 0.05, 1.25)
    dens = (
        field * (0.82 + 0.26 * (strata - 0.5) + 0.14 * (mid - 0.5))
        + 0.42 * ffield * streakmod
        + 0.06 * (fine - 0.5)
        + 0.06 * (strata2 - 0.5)
    )
    dens = norm_quantile(dens, 0.5, 99.5)
    alpha, _ = calibrated_alpha(dens, edge, 0.36, width=0.36)
    alpha = gaussian_blur(alpha, 2.0, wrap=False)
    alpha = np.clip(alpha, 0.0, 1.0).astype(np.float32)

    field_n = norm_quantile(field, 0.2, 99.8)
    height = 0.62 * field_n + 0.20 * strata + 0.12 * mid + 0.06 * fine
    hs = gaussian_blur(height, 10.0, wrap=False)
    rel = relief_dev(hs, (-0.55, -0.66), scale=0.22 * h)
    cav = ridge_shadow(hs, 22.0, wrap=False)
    top_lit = smoothstep(0.60, 0.24, yw)
    underside = smoothstep(0.42, 0.70, yw)
    lum_raw = (
        0.48
        + 0.38 * (height - 0.5)
        + 0.52 * rel
        - 0.48 * cav
        + 0.13 * top_lit * smoothstep(0.25, 0.75, field_n)
        - 0.18 * underside
        + 0.05 * (strata - 0.5)
        + 0.03 * (mid - 0.5)
    )
    fmix = smoothstep(0.52, 0.72, yw)
    lum_fringe = 0.36 + 0.16 * (vstreak - 0.5) + 0.10 * (mid - 0.5)
    lum_raw = lum_raw * (1.0 - 0.55 * fmix) + lum_fringe * 0.55 * fmix
    n = norm_quantile(lum_raw, 1.5, 98.5)
    lum = 0.055 + 0.82 * n
    rgb = cool_clip(ramp(lum, CLOUD_RAMP))
    save_image("StormSkyV2_Shelf", rgb, alpha)


# ---------------------------------------------------------------------------
# 7/8) Scud A/B - torn fractus shreds
# ---------------------------------------------------------------------------
def make_scud(variant: str) -> None:
    w, h = 1024, 256
    seed = 4103 if variant == "A" else 4211
    x, y = grid_xy(w, h)
    dx = _lowres_fbm(w, h, seed + 1, 1.8, 1.6, 2)
    dy = _lowres_fbm(w, h, seed + 2, 1.8, 1.6, 2)
    xw = x + 0.060 * (dx - 0.5)
    yw = y + 0.16 * (dy - 0.5)

    if variant == "A":
        strands = [
            (0.15, 0.40, 0.11, 0.115, 0.90), (0.26, 0.36, 0.12, 0.105, 0.95),
            (0.37, 0.43, 0.10, 0.10, 0.86), (0.51, 0.37, 0.12, 0.115, 0.94),
            (0.64, 0.42, 0.11, 0.10, 0.88), (0.78, 0.38, 0.12, 0.105, 0.92),
            (0.88, 0.45, 0.08, 0.085, 0.76),
            (0.29, 0.66, 0.10, 0.105, 0.80), (0.43, 0.71, 0.09, 0.09, 0.74),
            (0.55, 0.64, 0.11, 0.085, 0.78), (0.69, 0.71, 0.085, 0.08, 0.70),
        ]
    else:
        strands = [
            (0.12, 0.47, 0.10, 0.10, 0.84), (0.24, 0.54, 0.12, 0.115, 0.92),
            (0.38, 0.48, 0.11, 0.10, 0.88), (0.52, 0.56, 0.10, 0.105, 0.84),
            (0.66, 0.49, 0.12, 0.115, 0.92), (0.80, 0.55, 0.11, 0.09, 0.82),
            (0.90, 0.48, 0.075, 0.08, 0.68),
            (0.22, 0.30, 0.09, 0.08, 0.68), (0.40, 0.29, 0.10, 0.075, 0.72),
            (0.61, 0.30, 0.09, 0.075, 0.68), (0.78, 0.32, 0.08, 0.07, 0.60),
        ]
    field = lobe_union(xw, yw, strands, k=0.12, power=1.2)
    turb = warped_noise(w, h, seed + 10, 5.2, 4.6, 4, 0.022, 0.040, 1.5, 1.6, persistence=0.26)
    ridg = warped_noise(w, h, seed + 20, 8.2, 5.5, 3, 0.018, 0.030, 1.5, 1.6, persistence=0.25)
    vstreak = warped_noise(w, h, seed + 30, 18.0, 4.0, 3, 0.012, 0.020, 1.5, 1.5, persistence=0.27)
    fine = fbm(w, h, seed + 40, 22.0, 8.0, 2, 0.25)

    mass = (
        field * (0.58 + 0.72 * (turb - 0.5) + 0.28 * (ridg - 0.5))
        + 0.08 * (vstreak - 0.5)
        + 0.03 * (fine - 0.5)
    )
    mass = norm_quantile(mass, 0.5, 99.5)
    edge = border_fade(w, h, 0.040, 0.130)
    target_cov = 0.34 if variant == "A" else 0.30
    alpha, _ = calibrated_alpha(mass, edge, target_cov, width=0.34)
    alpha = gaussian_blur(alpha, 1.2, wrap=False)

    field_n = norm_quantile(field, 0.2, 99.8)
    height = 0.72 * field_n + 0.18 * turb + 0.10 * ridg
    hs = gaussian_blur(height, 3.0, wrap=False)
    rel = relief_dev(hs, (-0.52, -0.68), scale=0.30 * h)
    cav = ridge_shadow(hs, 6.0, wrap=False)
    lum_raw = (
        0.48
        + 0.36 * (height - 0.5)
        + 0.55 * rel
        - 0.38 * cav
        + 0.06 * (turb - 0.5)
        - 0.08 * smoothstep(0.55, 0.85, y)
    )
    n = norm_quantile(lum_raw, 1.5, 98.5)
    lum = 0.06 + 0.82 * n
    rgb = cool_clip(ramp(lum, CLOUD_RAMP))
    save_image(f"StormSkyV2_Scud_{variant}", rgb, alpha)


# ---------------------------------------------------------------------------
# 9) Mammatus - restrained hanging pouches under one anvil portion
# ---------------------------------------------------------------------------
def make_mammatus() -> None:
    w, h = 1024, 512
    x, y = grid_xy(w, h)
    dx = _lowres_fbm(w, h, 5101, 1.8, 1.8, 2)
    dy = _lowres_fbm(w, h, 5102, 1.8, 1.8, 2)
    xw = x + 0.030 * (dx - 0.5)
    yw = y + 0.050 * (dy - 0.5)

    # 11 explicit hanging pouches: 5 + 4 + 2, overlapping vertically like real bags.
    pouches: list[tuple[float, float, float, float, float]] = [
        (0.22, 0.35, 0.095, 0.160, 1.00),
        (0.36, 0.34, 0.100, 0.165, 1.04),
        (0.50, 0.355, 0.097, 0.160, 1.02),
        (0.64, 0.34, 0.100, 0.162, 1.04),
        (0.78, 0.36, 0.092, 0.150, 0.97),
        (0.29, 0.475, 0.090, 0.150, 0.98),
        (0.43, 0.49, 0.094, 0.152, 1.02),
        (0.57, 0.475, 0.092, 0.150, 1.00),
        (0.71, 0.49, 0.086, 0.142, 0.94),
        (0.42, 0.61, 0.083, 0.138, 0.95),
        (0.58, 0.62, 0.080, 0.136, 0.93),
    ]
    pfields = [wt * gaussian_lobe(xw, yw, cx, cy, rx, ry, power=1.2)
               for cx, cy, rx, ry, wt in pouches]
    pouch_union = soft_union(pfields, k=0.065)

    anvil_lobes = [
        (0.50, 0.125, 0.42, 0.085, 1.04),
        (0.25, 0.15, 0.18, 0.075, 0.94),
        (0.75, 0.145, 0.20, 0.075, 0.94),
        (0.43, 0.20, 0.26, 0.065, 0.96),
        (0.62, 0.21, 0.23, 0.060, 0.92),
        (0.17, 0.21, 0.11, 0.050, 0.82),
        (0.84, 0.20, 0.11, 0.050, 0.80),
    ]
    afield = lobe_union(xw, yw, anvil_lobes, k=0.20, power=1.35)
    field = np.clip(soft_union([pouch_union, afield], k=0.10), 0.0, 1.3)

    mid = warped_noise(w, h, 5111, 4.5, 5.5, 4, 0.020, 0.022, 1.4, 1.5, persistence=0.26)
    fine = fbm(w, h, 5121, 14.0, 9.0, 2, 0.25)
    big = warped_noise(w, h, 5131, 2.0, 2.0, 3, 0.022, 0.020, 1.4, 1.4, persistence=0.28)

    mass = (0.84 * field
            + 0.14 * (mid - 0.5) * np.clip(field * 1.5, 0.0, 1.0)
            + 0.05 * (fine - 0.5))
    mass = norm_quantile(mass, 0.5, 99.5)
    edge = border_fade(w, h, 0.050, 0.050)
    alpha, _ = calibrated_alpha(mass, edge, 0.35, width=0.34)
    alpha = gaussian_blur(alpha, 2.2, wrap=False)

    field_n = norm_quantile(field, 0.2, 99.8)
    height = 0.76 * field_n + 0.14 * mid + 0.06 * fine + 0.04 * big
    hs = gaussian_blur(height, 7.0, wrap=False)
    rel = relief_dev(hs, (-0.72, -0.42), scale=0.50 * h)
    cav = ridge_shadow(hs, 20.0, wrap=False)
    top_anvil = smoothstep(0.28, 0.06, yw)
    gx = np.gradient(hs, axis=1)
    side_rim = smoothstep(-0.0012, -0.0050, gx) * smoothstep(0.15, 0.40, field_n)
    lum_raw = (
        0.50
        + 0.34 * (height - 0.5)
        + 0.52 * rel
        - 0.72 * cav
        + 0.10 * side_rim
        - 0.12 * top_anvil
        + 0.05 * (mid - 0.5)
    )
    n = norm_quantile(lum_raw, 1.5, 98.5)
    lum = 0.06 + 0.82 * n
    rgb = cool_clip(ramp(lum, CLOUD_RAMP))
    rgb = np.clip(rgb * (1.0 - 0.10 * top_anvil)[..., None], 0.0, 1.0)
    save_image("StormSkyV2_Mammatus", rgb, alpha, extra={"pouches": len(pouches)})


# ---------------------------------------------------------------------------
# 10) Tower - towering cumulonimbus, billowing top, dark rain core base
# ---------------------------------------------------------------------------
def make_tower() -> None:
    w, h = 768, 1024
    x, y = grid_xy(w, h)
    dx = _lowres_fbm(w, h, 6101, 1.8, 1.8, 2)
    dy = _lowres_fbm(w, h, 6102, 1.8, 1.8, 2)
    xw = x + 0.045 * (dx - 0.5)
    yw = y + 0.030 * (dy - 0.5)

    lobes = [
        # broad dark base skirt
        (0.50, 0.80, 0.32, 0.130, 1.04),
        (0.30, 0.78, 0.18, 0.100, 0.92),
        (0.70, 0.78, 0.18, 0.100, 0.92),
        (0.42, 0.72, 0.22, 0.110, 1.00),
        (0.59, 0.71, 0.22, 0.110, 1.00),
        # ascending turret (fuller waist)
        (0.47, 0.63, 0.22, 0.115, 1.02),
        (0.58, 0.56, 0.20, 0.108, 1.00),
        (0.42, 0.52, 0.21, 0.105, 1.00),
        (0.34, 0.56, 0.16, 0.090, 0.94),
        (0.66, 0.54, 0.15, 0.088, 0.92),
        (0.53, 0.46, 0.22, 0.105, 1.02),
        (0.58, 0.39, 0.19, 0.095, 0.98),
        (0.44, 0.38, 0.20, 0.095, 1.00),
        (0.51, 0.33, 0.23, 0.095, 1.02),
        # broad billowing crown
        (0.36, 0.275, 0.165, 0.095, 0.98),
        (0.55, 0.250, 0.175, 0.095, 1.00),
        (0.46, 0.190, 0.160, 0.085, 0.98),
        (0.64, 0.220, 0.120, 0.075, 0.90),
        (0.29, 0.300, 0.130, 0.080, 0.90),
        (0.73, 0.280, 0.115, 0.070, 0.86),
        (0.26, 0.235, 0.120, 0.070, 0.86),
        (0.77, 0.245, 0.105, 0.062, 0.82),
        (0.44, 0.130, 0.105, 0.065, 0.86),
        (0.58, 0.140, 0.090, 0.060, 0.82),
    ]
    field = lobe_union(xw, yw, lobes, k=0.20, power=1.3)
    mid = warped_noise(w, h, 6111, 4.0, 5.0, 5, 0.018, 0.020, 1.5, 1.6, persistence=0.26)
    fine = warped_noise(w, h, 6121, 12.0, 15.0, 2, 0.012, 0.014, 1.5, 1.6, persistence=0.25)
    big = warped_noise(w, h, 6131, 1.8, 2.2, 3, 0.020, 0.020, 1.4, 1.5, persistence=0.28)

    field_n = norm_quantile(field, 0.2, 99.8)
    mass = (0.84 * field
            + 0.16 * (mid - 0.5) * np.clip(field * 1.5, 0.0, 1.0)
            + 0.05 * (fine - 0.5)
            + 0.05 * (big - 0.5))
    mass = norm_quantile(mass, 0.5, 99.5)
    edge = border_fade(w, h, 0.050, 0.040)
    alpha_cloud, _ = calibrated_alpha(mass, edge, 0.36, width=0.34)
    alpha_cloud = gaussian_blur(alpha_cloud, 2.0, wrap=False)
    alpha_cloud *= (1.0 - 0.58 * smoothstep(0.80, 0.93, y))

    height = 0.72 * field_n + 0.16 * mid + 0.07 * fine + 0.05 * big
    hs = gaussian_blur(height, 9.0, wrap=False)
    rel = relief_dev(hs, (-0.60, -0.58), scale=0.22 * h)
    cav = ridge_shadow(hs, 26.0, wrap=False)
    top_light = smoothstep(0.92, 0.15, yw)
    base_dark = smoothstep(0.58, 0.86, yw)
    lum_raw = (
        0.48
        + 0.38 * (height - 0.5)
        + 0.52 * rel
        - 0.48 * cav
        + 0.14 * top_light * smoothstep(0.25, 0.75, field_n)
        - 0.20 * base_dark
        + 0.05 * (mid - 0.5)
    )
    n = norm_quantile(lum_raw, 1.5, 98.5)
    lum = 0.055 + 0.80 * n
    rgb_cloud = cool_clip(ramp(lum, CLOUD_RAMP))

    # Soft dark rain core below the base (gaussian falloff, no box edge).
    clumps = warped_noise(w, h, 6132, 2.2, 2.5, 3, 0.024, 0.018, 1.4, 1.5, persistence=0.28)
    vs = warped_noise(w, h, 6141, 6.0, 1.3, 4, 0.018, 0.014, 1.5, 1.8, persistence=0.27)
    vs2 = warped_noise(w, h, 6142, 13.0, 2.2, 3, 0.014, 0.012, 1.5, 1.8, persistence=0.26)
    gx = np.exp(-((x - 0.50 - 0.04 * (y - 0.80)) / 0.27) ** 2 * 1.15)
    vf = smoothstep(0.60, 0.80, y) * smoothstep(1.02, 0.84, y)
    rain_base = np.clip(gx * vf * (0.68 + 0.50 * (clumps - 0.5))
                        * (0.72 + 0.42 * (vs - 0.5)), 0.0, 1.0)
    alpha_rain = 0.62 * smoothstep(0.08, 0.66, rain_base) * edge
    alpha_rain = np.clip(alpha_rain, 0.0, 0.64).astype(np.float32)

    rl = 0.50 + 0.35 * (vs - 0.5) + 0.22 * (vs2 - 0.5) + 0.15 * (clumps - 0.5)
    rl = norm_quantile(rl, 2.0, 98.0) * 0.30 + 0.04
    rgb_rain = cool_clip(ramp(rl, CLOUD_RAMP))

    a_c = alpha_cloud[..., None]
    a_r = alpha_rain[..., None]
    total_a = 1.0 - (1.0 - a_c) * (1.0 - a_r)
    rgb = (rgb_cloud * a_c + rgb_rain * a_r * (1.0 - a_c)) / np.maximum(total_a, 1e-5)
    alpha = total_a[..., 0]
    save_image("StormSkyV2_Tower", np.clip(rgb, 0.0, 1.0), alpha)


# ---------------------------------------------------------------------------
# 11) Anvil - broad fibrous anvil top
# ---------------------------------------------------------------------------
def make_anvil() -> None:
    w, h = 1024, 384
    x, y = grid_xy(w, h)
    dx = _lowres_fbm(w, h, 7101, 1.8, 1.8, 2)
    dy = _lowres_fbm(w, h, 7102, 1.8, 1.8, 2)
    xw = x + 0.035 * (dx - 0.5)
    yw = y + 0.080 * (dy - 0.5)

    lobes = [
        (0.40, 0.42, 0.25, 0.215, 1.05),
        (0.37, 0.29, 0.21, 0.135, 1.00),
        (0.52, 0.33, 0.20, 0.120, 0.96),
        (0.47, 0.21, 0.15, 0.080, 0.88),
        (0.19, 0.48, 0.13, 0.130, 0.94),
        (0.67, 0.44, 0.22, 0.135, 0.96),
        (0.82, 0.47, 0.15, 0.095, 0.90),
        (0.92, 0.50, 0.085, 0.060, 0.80),
        (0.36, 0.60, 0.22, 0.085, 0.92),
        (0.56, 0.62, 0.23, 0.080, 0.90),
        (0.75, 0.585, 0.16, 0.065, 0.84),
        (0.20, 0.58, 0.11, 0.065, 0.82),
    ]
    field = lobe_union(xw, yw, lobes, k=0.16, power=1.6)
    fib = warped_noise(w, h, 7111, 9.0, 11.0, 4, 0.018, 0.030, 1.4, 1.5, persistence=0.27)
    fib2 = warped_noise(w, h, 7121, 18.0, 20.0, 3, 0.015, 0.020, 1.4, 1.5, persistence=0.26)
    mid = warped_noise(w, h, 7131, 4.5, 5.5, 4, 0.020, 0.030, 1.4, 1.5, persistence=0.26)
    fine = fbm(w, h, 7141, 24.0, 16.0, 2, 0.25)

    field_n = norm_quantile(field, 0.2, 99.8)
    mass = (field * (0.74 + 0.48 * (fib - 0.5) + 0.16 * (mid - 0.5))
            + 0.08 * (fib2 - 0.5) + 0.04 * (fine - 0.5))
    mass = norm_quantile(mass, 0.5, 99.5)
    edge = border_fade(w, h, 0.030, 0.080)
    alpha, _ = calibrated_alpha(mass, edge, 0.33, width=0.22)

    height = 0.76 * field_n + 0.12 * fib + 0.08 * mid + 0.04 * fib2
    hs = gaussian_blur(height, 2.5, wrap=False)
    rel = relief_dev(hs, (-0.55, -0.66), scale=0.22 * h)
    cav = ridge_shadow(hs, 8.0, wrap=False)
    top_light = smoothstep(0.74, 0.24, yw)
    base_dark = smoothstep(0.50, 0.78, yw)
    lum_raw = (
        0.46
        + 0.38 * (height - 0.5)
        + 0.80 * rel
        - 0.58 * cav
        + 0.20 * top_light * smoothstep(0.20, 0.70, field_n)
        - 0.22 * base_dark
        + 0.08 * (fib - 0.5)
        + 0.05 * (fib2 - 0.5)
        + 0.04 * (mid - 0.5)
    )
    lum = norm_quantile(lum_raw, 1.2, 98.8) * 0.88 + 0.045
    rgb = cool_clip(ramp(lum, CLOUD_RAMP))
    save_image("StormSkyV2_Anvil", rgb, alpha)


# ---------------------------------------------------------------------------
# 12) RainCurtain - distant soft vertical rain shaft
# ---------------------------------------------------------------------------
def make_rain_curtain() -> None:
    w, h = 512, 1024
    x, y = grid_xy(w, h)
    dx = _lowres_fbm(w, h, 8101, 1.6, 1.8, 2)
    clumps = warped_noise(w, h, 8102, 2.5, 2.5, 4, 0.020, 0.020, 1.4, 1.4, persistence=0.27)
    streaks = warped_noise(w, h, 8103, 9.0, 1.6, 4, 0.016, 0.014, 1.4, 1.5, persistence=0.27)
    streaks2 = warped_noise(w, h, 8104, 18.0, 3.0, 3, 0.012, 0.012, 1.4, 1.5, persistence=0.26)
    edge_n = warped_noise(w, h, 8105, 3.0, 2.5, 3, 0.015, 0.015, 1.4, 1.4, persistence=0.28)
    fine = fbm(w, h, 8106, 28.0, 4.0, 2, 0.25)

    shear = 0.030 * (y - 0.5) + 0.012 * np.sin(y * 5.2 + 0.4)
    shafts = [(0.27, 0.105, 0.95), (0.53, 0.135, 1.05), (0.76, 0.085, 0.88)]
    env = np.zeros((h, w), np.float32)
    for cx, width, strength in shafts:
        drift = (clumps - 0.5) * 0.08
        env += strength * np.exp(-((x - cx - shear + drift) / width) ** 2 * 1.35)
    env = env * (0.68 + 0.42 * (clumps - 0.5)) + 0.12 * (edge_n - 0.5)
    env = np.clip(env, 0.0, 1.6)

    y_irr = y + 0.09 * (edge_n - 0.5)
    vfade = smoothstep(0.015, 0.34, y_irr) * smoothstep(0.995, 0.72, y_irr)
    edge = border_fade(w, h, 0.035, 0.018)
    body = env * (0.60 + 0.62 * (streaks - 0.5) + 0.30 * (streaks2 - 0.5)) * vfade
    body = norm_quantile(body, 0.5, 99.5)
    alpha, _ = calibrated_alpha(body, edge, 0.25, width=0.26)
    alpha = np.clip(alpha * 0.88, 0.0, 0.88)

    lum_raw = (
        0.46
        + 0.38 * (streaks - 0.5)
        + 0.24 * (streaks2 - 0.5)
        + 0.22 * (clumps - 0.5)
        + 0.14 * np.exp(-((y - 0.50) / 0.32) ** 2)
        - 0.08 * smoothstep(0.72, 1.0, y)
        + 0.05 * (fine - 0.5)
    )
    lum = norm_quantile(lum_raw, 2.0, 98.0) * 0.46 + 0.28
    rgb = cool_clip(ramp(lum, CLOUD_RAMP))
    save_image("StormSkyV2_RainCurtain", rgb, alpha)


# ---------------------------------------------------------------------------
# Contact sheet
# ---------------------------------------------------------------------------
LAYOUT = [
    ("SkyUp", (20, 48, 280, 280)),
    ("SkyDown", (320, 48, 280, 280)),
    ("SkySide", (620, 48, 560, 280)),
    ("Canopy_A", (20, 378, 250, 250)),
    ("Canopy_B", (290, 378, 250, 250)),
    ("Tower", (560, 378, 188, 250)),
    ("RainCurtain", (768, 378, 125, 250)),
    ("Anvil", (913, 378, 327, 123)),
    ("Mammatus", (913, 527, 327, 164)),
    ("Shelf", (20, 712, 540, 180)),
    ("Scud_A", (590, 712, 640, 160)),
    ("Scud_B", (590, 892, 640, 160)),
]


def _font(size: int):
    for cand in ("segoeui.ttf", "arial.ttf", "DejaVuSans.ttf"):
        try:
            return ImageFont.truetype(cand, size)
        except OSError:
            continue
    return ImageFont.load_default()


def make_checker(w: int, h: int, cell: int = 28) -> Image.Image:
    yy, xx = np.mgrid[0:h, 0:w]
    chk = ((xx // cell + yy // cell) % 2).astype(np.uint8)
    a = np.array([203, 208, 214], np.uint8)
    b = np.array([238, 241, 244], np.uint8)
    arr = np.where(chk[..., None] == 0, a, b)
    return Image.fromarray(arr, "RGB")


def make_contact_sheet() -> None:
    panel_w, panel_h = 1280, 1100
    gap = 24
    W = panel_w * 2 + gap
    H = panel_h
    sheet = Image.new("RGB", (W, H), (11, 16, 23))
    slate = Image.new("RGB", (panel_w, panel_h), (20, 29, 42))
    checker = make_checker(panel_w, panel_h, 28)
    sheet.paste(slate, (0, 0))
    sheet.paste(checker, (panel_w + gap, 0))
    draw = ImageDraw.Draw(sheet)
    f_head = _font(17)
    f_lbl = _font(14)
    f_small = _font(12)

    for panel_idx, (x0, title) in enumerate([
        (0, "DARK SLATE BACKGROUND  #141D2A"),
        (panel_w + gap, "LIGHT GREY CHECKER  (alpha edges)"),
    ]):
        color = (222, 230, 240) if panel_idx == 0 else (22, 30, 42)
        draw.text((x0 + 20, 16), title, fill=color, font=f_head)
        for short, (bx, by, bw, bh) in LAYOUT:
            path = OUT / f"StormSkyV2_{short}.png"
            im = Image.open(path).convert("RGBA").resize((bw, bh), Image.LANCZOS)
            if panel_idx == 0:
                draw.rectangle([x0 + bx - 1, by - 1, x0 + bx + bw, by + bh],
                               outline=(34, 47, 64), width=1)
            else:
                draw.rectangle([x0 + bx - 1, by - 1, x0 + bx + bw, by + bh],
                               outline=(150, 158, 168), width=1)
            sheet.paste(im, (x0 + bx, by), im)
            st = STATS.get(f"StormSkyV2_{short}", {})
            cov = st.get("coverage", 0.0)
            label = f"StormSkyV2_{short}  {bw}x{bh} view"
            if short in ("SkyUp", "SkyDown", "SkySide"):
                label += "  opaque"
            else:
                label += f"  cov={cov:.2f}"
            draw.text((x0 + bx, by + bh + 4), label, fill=color, font=f_lbl)

        if panel_idx == 0:
            lx = x0 + 20
            ly = 910
            draw.text((lx, ly), "PALETTE / NOTES", fill=(210, 220, 232), font=f_head)
            swatches = [(20, 29, 42), (26, 37, 51), (38, 52, 70), (58, 74, 94),
                        (74, 90, 108), (108, 126, 146), (140, 158, 178)]
            sx = lx
            for c in swatches:
                draw.rectangle([sx, ly + 30, sx + 58, ly + 66], fill=c, outline=(60, 74, 92))
                sx += 64
            notes = [
                "Procedural spectral fbm + gentle domain warping + 2.5D relief lighting.",
                "Opaque sky faces are seamless (SkySide wraps left/right).",
                "RGBA cards feather to alpha 0 at all four borders.",
                "No stars, sun, warm/green/cyan hues, or external downloads.",
            ]
            for i, line in enumerate(notes):
                draw.text((lx, ly + 82 + i * 20), line, fill=(188, 201, 216), font=f_small)
            sx = x0 + 690
            draw.text((sx, ly), "VERIFICATION", fill=(210, 220, 232), font=f_head)
            draw.text((sx, ly + 30), "name                 coverage  meanRGB", fill=(160, 176, 194), font=f_small)
            yy = ly + 50
            for short in ("SkyUp", "SkyDown", "SkySide", "Canopy_A", "Canopy_B",
                          "Shelf", "Scud_A", "Scud_B"):
                st = STATS.get(f"StormSkyV2_{short}")
                if not st:
                    continue
                r, g_, b = st["mean_rgb"]
                draw.text((sx, yy), f"{short:12s}  {st['coverage']:.3f}   ({r:3d},{g_:3d},{b:3d})",
                          fill=(190, 203, 218), font=f_small)
                yy += 18

    x0 = panel_w + gap
    sx = x0 + 690
    ly = 910
    draw.text((sx, ly), "VERIFICATION (cont.)", fill=(22, 30, 42), font=f_head)
    yy = ly + 32
    for short in ("Mammatus", "Tower", "Anvil", "RainCurtain"):
        st = STATS.get(f"StormSkyV2_{short}")
        if not st:
            continue
        r, g_, b = st["mean_rgb"]
        draw.text((sx, yy), f"{short:12s}  {st['coverage']:.3f}   ({r:3d},{g_:3d},{b:3d})",
                  fill=(28, 38, 52), font=f_small)
        yy += 18
    draw.text((x0 + 20, 910), "Checklist:", fill=(22, 30, 42), font=f_head)
    checklist = [
        "Canopy coverage in 65-80% band; irregular gaps + soft border feather.",
        "All RGBA outer border alpha = 0 (top/bottom/left/right edge means ~0).",
        "SkySide horizontally seamless; SkyUp/SkyDown seamless on both axes.",
        "Dark cold palette only; no pure white, cyan, green or warm colors.",
    ]
    for i, t in enumerate(checklist):
        draw.text((x0 + 20, 944 + i * 20), t, fill=(28, 38, 52), font=f_small)

    sheet.save(OUT / "contact_sheet.png")
    print("contact_sheet.png")


# ---------------------------------------------------------------------------
# Entrypoint
# ---------------------------------------------------------------------------
GENERATORS = {
    "SkyUp": make_sky_up,
    "SkySide": make_sky_side,
    "SkyDown": make_sky_down,
    "Canopy_A": lambda: make_canopy("A"),
    "Canopy_B": lambda: make_canopy("B"),
    "Shelf": make_shelf,
    "Scud_A": lambda: make_scud("A"),
    "Scud_B": lambda: make_scud("B"),
    "Mammatus": make_mammatus,
    "Tower": make_tower,
    "Anvil": make_anvil,
    "RainCurtain": make_rain_curtain,
}


def main(argv: list[str]) -> None:
    OUT.mkdir(parents=True, exist_ok=True)
    names = [a.replace("StormSkyV2_", "") for a in argv] if argv else list(GENERATORS)
    unknown = [n for n in names if n not in GENERATORS]
    if unknown:
        raise SystemExit(f"unknown texture(s): {unknown}; choose from {list(GENERATORS)}")
    for n in names:
        GENERATORS[n]()
    if not argv:
        make_contact_sheet()
        print("\nSUMMARY")
        for n, st in STATS.items():
            ea = st["edge_alpha"]
            print(f"{n:26s} cov={st['coverage']:.3f} meanRGB={st['mean_rgb']} "
                  f"edge={ea['top']:.3f}/{ea['bottom']:.3f}/{ea['left']:.3f}/{ea['right']:.3f}")


if __name__ == "__main__":
    main(sys.argv[1:])
