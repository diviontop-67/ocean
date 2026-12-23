#!/usr/bin/env python3
"""StormSkyV4 - seamless six-face storm skybox built from an equirect panorama.

Pipeline:
  1. Synthesize horizontally periodic (FFT) spectral noise fields on a
     3072x1536 equirectangular grid, with anisotropic stretching for
     wind-sheared stratiform bands / cirrus streaks.
  2. Compose 5 altitude-banded cloud layers (zenith wisps, high veil,
     mid-high stratus, main band, distant low band) that undulate with
     longitude, break up through low-frequency coverage gaps, and carry
     gradient-based edge lighting plus cold blue-grey shading.
     Clouds are faded out below ~10 deg elevation so the horizon stays clean.
  3. Project the equirect panorama onto the six cube faces (1024x1024)
     using the Roblox face convention (Ft=-Z, Bk=+Z, Rt=+X, Lf=-X, Up=+Y,
     Dn=-Y), with bilinear sampling and triangular dither.
  4. Emit baseline + lightning-lit ("Flash") sets, a contact sheet and
     coverage / mean / seam metrics.

Outputs (assets/sky_v3/):
  StormSkyV4_{Rt,Lf,Up,Dn,Bk,Ft}.png
  StormSkyV4Flash_{Rt,Lf,Up,Dn,Bk,Ft}.png
  contact_sheet_v4.png
"""
from __future__ import annotations

import sys
import time
from pathlib import Path

import numpy as np
from PIL import Image, ImageDraw, ImageFont

ROOT = Path(__file__).resolve().parent.parent
OUT = ROOT / "assets" / "sky_v3"
W, H = 3072, 1536          # equirect panorama (lon x lat)
FACE = 1024                # cube face size
SEED = 20261224
FACES = ["Rt", "Lf", "Up", "Dn", "Bk", "Ft"]
SIDE_FACES = ["Rt", "Lf", "Bk", "Ft"]


def C(hexcolor: str) -> np.ndarray:
    return np.array([int(hexcolor[i:i + 2], 16) for i in (1, 3, 5)], dtype=np.float32) / 255.0


def smoothstep(a, b, x):
    t = np.clip((x - a) / (b - a), 0.0, 1.0)
    return t * t * (3.0 - 2.0 * t)


def mix3(a, b, t):
    """Mix colour arrays (..,3) with scalar/2D weight."""
    return a + (b - a) * t[..., None]


# ----------------------------------------------------------------------------
# Palette
# ----------------------------------------------------------------------------
ZENITH = C("#0D1B2D")
HORIZON = C("#162740")
BELOW = C("#0D1828")
C_SHADOW = C("#263C54")
C_MID = C("#48637E")
C_HIGH = C("#819BB5")

F_SKY_LIFT = np.array([0.010, 0.020, 0.034], dtype=np.float32)
F_SKY_GLOW = np.array([0.040, 0.062, 0.090], dtype=np.float32)
F_SHADOW = C("#4F7298")
F_MID = C("#B5CFE7")
F_HIGH = C("#E4F0FB")

LIGHT_X, LIGHT_Y = -0.26, -0.966     # image-space vector pointing toward light (up, slightly left)
FLASH_LON, FLASH_ELEV = -np.pi / 2.0, np.radians(32.0)   # lightning source near -Z, 32 deg up


# ----------------------------------------------------------------------------
# Periodic spectral fields on the equirect grid
# ----------------------------------------------------------------------------
def make_noise(k0, k1, beta, seed, stretch_x=1.0, h=H, w=W):
    """Zero-mean unit-std periodic fbm (synthesised directly in frequency space).

    k0/k1 are angular frequencies in cycles per 180 deg. stretch_x > 1
    elongates features along longitude (wind-sheared streaks / bands).
    """
    rng = np.random.default_rng(seed)
    shape = (h, w // 2 + 1)
    F = (rng.standard_normal(shape, dtype=np.float32)
         + 1j * rng.standard_normal(shape, dtype=np.float32))
    fy = np.fft.fftfreq(h, 1.0 / h).astype(np.float32)[:, None]          # cycles / height
    fx = (np.fft.rfftfreq(w, 1.0 / w).astype(np.float32) * 0.5)[None, :]  # cycles / 180 deg
    k = np.sqrt((fx * stretch_x) ** 2 + fy ** 2)
    kk = np.maximum(k, 1e-3)
    amp = kk ** (-beta)
    amp *= smoothstep(k0, k0 * 1.6, kk) * (1.0 - smoothstep(k1 * 0.72, k1, kk))
    amp[0, 0] = 0.0
    F *= amp
    out = np.fft.irfft2(F, s=(h, w)).astype(np.float32)
    out -= out.mean()
    out /= out.std() + 1e-6
    return out


def blur3(a):
    a = (np.roll(a, 1, axis=1) + a + np.roll(a, -1, axis=1)) * (1.0 / 3.0)
    a = (np.roll(a, 1, axis=0) + a + np.roll(a, -1, axis=0)) * (1.0 / 3.0)
    return a


# Equirect coordinate grids
_lon = ((np.arange(W, dtype=np.float32) + 0.5) / W * 2.0 - 1.0) * np.pi      # -pi..pi
_lat = (0.5 - (np.arange(H, dtype=np.float32) + 0.5) / H) * np.pi            # +pi/2..-pi/2
LON, LAT = np.meshgrid(_lon, _lat)
ELEV_DEG = np.degrees(LAT)
PX = (LON + np.pi) / (2.0 * np.pi) * W - 0.5
PY = (np.pi / 2.0 - LAT) / np.pi * H - 0.5


def sample(grid, x, y):
    """Bilinear sample of a periodic-in-x grid at pixel coords (x, y)."""
    h, w = grid.shape
    x = np.clip(np.mod(x, w), 0.0, w - 0.002)
    y = np.clip(y, 0.0, h - 1.002)
    x0 = np.floor(x).astype(np.int32)
    y0 = np.floor(y).astype(np.int32)
    tx = x - x0
    ty = y - y0
    x1 = (x0 + 1) % w
    y1 = np.minimum(y0 + 1, h - 1)
    top = grid[y0, x0] * (1.0 - tx) + grid[y0, x1] * tx
    bot = grid[y1, x0] * (1.0 - tx) + grid[y1, x1] * tx
    return top * (1.0 - ty) + bot * ty


# ----------------------------------------------------------------------------
# Noise field definitions (lazily built once)
# ----------------------------------------------------------------------------
SHAPE_CFG = [
    dict(k0=1.6, k1=13.0, beta=1.50, stretch=3.7, seed=SEED + 101),   # 0 high veil (long cirrus)
    dict(k0=2.0, k1=16.0, beta=1.55, stretch=2.8, seed=SEED + 102),   # 1 mid-high stratus
    dict(k0=1.9, k1=15.0, beta=1.52, stretch=2.3, seed=SEED + 103),   # 2 main band
    dict(k0=2.4, k1=19.0, beta=1.55, stretch=3.0, seed=SEED + 104),   # 3 distant low band
    dict(k0=1.7, k1=12.0, beta=1.50, stretch=3.5, seed=SEED + 105),   # 4 zenith wisps
]
DETAIL_CFG = [
    dict(k0=8.0, k1=46.0, beta=1.60, stretch=2.9, seed=SEED + 111),
    dict(k0=6.0, k1=34.0, beta=1.62, stretch=3.5, seed=SEED + 112),
]


class Fields:
    """Container lazily synthesising all noise grids once per run."""

    def __init__(self):
        self._cache = {}

    def get(self, key):
        if key in self._cache:
            return self._cache[key]
        if key == "wx":
            g = make_noise(1.5, 5.5, 1.8, SEED + 1, 1.3)
        elif key == "wy":
            g = make_noise(1.5, 5.5, 1.8, SEED + 2, 1.3)
        elif key == "gap":
            g = make_noise(1.1, 3.8, 1.7, SEED + 3, 1.2)
        elif key == "gap2":
            g = make_noise(2.0, 7.0, 1.8, SEED + 4, 1.0)
        elif key == "und":
            g = make_noise(1.2, 4.6, 1.8, SEED + 5, 1.5)
        elif key == "relief":
            g = make_noise(3.0, 20.0, 1.9, SEED + 6, 1.9)
        elif key == "wisp":
            g = make_noise(5.0, 28.0, 1.5, SEED + 7, 4.2)
        elif key.startswith("shape:"):
            cfg = SHAPE_CFG[int(key.split(":")[1])]
            g = make_noise(cfg["k0"], cfg["k1"], cfg["beta"], cfg["seed"], cfg["stretch"])
        elif key.startswith("detail:"):
            cfg = DETAIL_CFG[int(key.split(":")[1])]
            g = make_noise(cfg["k0"], cfg["k1"], cfg["beta"], cfg["seed"], cfg["stretch"])
        else:
            raise KeyError(key)
        self._cache[key] = g
        return g


# Layer stack, ordered far (high/zenith) -> near (low band, drawn last).
LAYERS = [
    dict(name="zenith", center=73.0, thick=7.0, up_tail=1.30, lo_tail=0.72, und=4.5, tilt=2.0, tilt_k=2, phase=1.2,
         ox=1200.0, oy=90.0, warp=100.0, warp_y=55.0, shape=4, detail=0, bias=0.52, amp=0.92, damp=0.30,
         lo=0.42, hi=1.02, amax=0.52, tone=0.92, s0=0.50, s_dir=0.18, s_rel=0.10, s_core=0.04,
         haze=0.0, gap_amt=0.8),
    dict(name="veil", center=59.5, thick=8.2, up_tail=1.36, lo_tail=0.72, und=6.2, tilt=2.6, tilt_k=2, phase=0.4,
         ox=0.0, oy=0.0, warp=95.0, warp_y=55.0, shape=0, detail=0, bias=0.66, amp=0.95, damp=0.36,
         lo=0.42, hi=1.04, amax=0.76, tone=0.95, s0=0.54, s_dir=0.20, s_rel=0.10, s_core=0.04,
         haze=0.25, gap_amt=0.55),
    dict(name="stratus", center=44.0, thick=6.2, up_tail=1.26, lo_tail=0.78, und=5.6, tilt=2.8, tilt_k=2, phase=1.9,
         ox=310.0, oy=140.0, warp=110.0, warp_y=60.0, shape=1, detail=1, bias=0.86, amp=0.95, damp=0.34,
         lo=0.46, hi=1.06, amax=0.90, tone=1.00, s0=0.46, s_dir=0.26, s_rel=0.12, s_core=0.06,
         haze=0.22, gap_amt=0.85),
    dict(name="main", center=29.0, thick=5.8, up_tail=1.28, lo_tail=0.74, und=4.6, tilt=3.2, tilt_k=3, phase=0.7,
         ox=620.0, oy=260.0, warp=125.0, warp_y=62.0, shape=2, detail=0, bias=0.94, amp=0.94, damp=0.32,
         lo=0.45, hi=1.04, amax=0.95, tone=1.04, s0=0.42, s_dir=0.30, s_rel=0.13, s_core=0.08,
         haze=0.30, gap_amt=1.0),
    dict(name="low", center=18.0, thick=3.4, up_tail=1.15, lo_tail=0.68, und=2.2, tilt=1.6, tilt_k=3, phase=2.8,
         ox=930.0, oy=420.0, warp=90.0, warp_y=40.0, shape=3, detail=1, bias=0.70, amp=0.88, damp=0.30,
         lo=0.46, hi=1.02, amax=0.78, tone=0.85, s0=0.44, s_dir=0.24, s_rel=0.10, s_core=0.05,
         haze=0.42, gap_amt=1.0),
]


def build_layer(cfg, F: Fields, cov):
    """Return density, alpha, directional light term, relief field for one band."""
    wx = sample(F.get("wx"), PX + cfg["ox"], PY + cfg["oy"])
    wy = sample(F.get("wy"), PX + cfg["ox"] * 1.7 + 77.0, PY + cfg["oy"] * 1.1 - 31.0)
    dx = wx * cfg["warp"]
    dy = wy * cfg["warp_y"]

    shape = sample(F.get(f"shape:{cfg['shape']}"), PX + dx, PY + dy)
    detail = sample(F.get(f"detail:{cfg['detail']}"), PX + dx * 1.55 + 37.0, PY + dy * 1.45 - 11.0)
    relief = sample(F.get("relief"), PX + dx * 1.2 + 91.0, PY + dy * 1.2 + 23.0)
    und = sample(F.get("und"), PX + cfg["ox"] * 2.3 + 211.0, PY + cfg["oy"]) * cfg["und"]
    und = und + cfg["tilt"] * np.sin(LON * cfg["tilt_k"] + cfg["phase"])

    de = ELEV_DEG - (cfg["center"] + und)
    t = de / cfg["thick"]
    tail = np.where(t > 0.0, cfg["up_tail"], cfg["lo_tail"])
    env = np.exp(-0.5 * (t / tail) ** 2)
    env = env.astype(np.float32)

    D = env * (cfg["bias"] + cfg["amp"] * shape + cfg["damp"] * detail)
    D = np.maximum(D, 0.0) * cov * cfg.get("gain", 1.0)

    alpha = smoothstep(cfg["lo"], cfg["hi"], D) * cfg["amax"]

    # Edge lighting from density gradient (blurred to keep normals soft).
    Ds = blur3(blur3(D))
    gx = (np.roll(Ds, -1, axis=1) - np.roll(Ds, 1, axis=1)) * 0.5
    gy = (np.roll(Ds, -1, axis=0) - np.roll(Ds, 1, axis=0)) * 0.5
    mag = np.sqrt(gx * gx + gy * gy) + 1e-7
    dirn = -(gx * LIGHT_X + gy * LIGHT_Y) / mag
    strength = smoothstep(0.0007, 0.010, mag)
    return D, alpha.astype(np.float32), dirn, strength, relief


def build_equirect(verbose=True):
    t0 = time.time()
    F = Fields()
    elev = ELEV_DEG

    # Global cloud presence masks.
    elev_fade = smoothstep(10.5, 16.0, elev) * (1.0 - 0.30 * smoothstep(68.0, 90.0, elev))
    gap = sample(F.get("gap"), PX, PY) * 0.85 + sample(F.get("gap2"), PX + 50.0, PY + 17.0) * 0.30

    # Base sky gradient + subtle large-scale drift + dark below-horizon haze.
    t = smoothstep(0.0, 68.0, elev) ** 0.85
    sky = mix3(HORIZON[None, None, :], ZENITH[None, None, :], t)
    drift = sample(F.get("gap2"), PX + 400.0, PY + 120.0) * 0.012 + sample(F.get("wx"), PX + 800.0, PY + 60.0) * 0.008
    sky = sky * (1.0 + drift[..., None])
    below_t = smoothstep(0.0, -18.0, elev) * 0.80
    sky = mix3(sky, BELOW[None, None, :], below_t)

    # Flash sky: slightly lifted + soft glow near the lightning source.
    cosang = (np.sin(LAT) * np.sin(FLASH_ELEV)
              + np.cos(LAT) * np.cos(FLASH_ELEV) * np.cos(LON - FLASH_LON))
    glowp = np.exp(-((np.arccos(np.clip(cosang, -1.0, 1.0)) / 0.95) ** 2)).astype(np.float32)
    fsky = sky * 1.07 + F_SKY_LIFT[None, None, :] + glowp[..., None] * F_SKY_GLOW[None, None, :]

    base = sky.copy()
    flash = fsky.copy()
    trans_base = np.ones((H, W), dtype=np.float32)
    trans_flash = np.ones((H, W), dtype=np.float32)

    for cfg in LAYERS:
        D, alpha, dirn, strength, relief = build_layer(cfg, F, elev_fade)
        ga = cfg["gap_amt"]
        cov_l = 1.0 - ga * (1.0 - smoothstep(-0.85, 0.38, gap))
        alpha = alpha * cov_l
        D = D * cov_l

        # --- baseline shading ---
        s = (cfg["s0"] + cfg["s_dir"] * dirn * strength + cfg["s_rel"] * relief
             + cfg["s_core"] * (0.65 - np.clip(D, 0.0, 1.25)))
        s = np.clip(s, 0.0, 1.0)
        col = mix3(C_SHADOW[None, None, :], C_MID[None, None, :], smoothstep(0.14, 0.60, s))
        col = mix3(col, C_HIGH[None, None, :], 0.90 * smoothstep(0.56, 0.94, s))
        col = col * cfg["tone"]
        if cfg["haze"] > 0.0:
            hz = cfg["haze"] * smoothstep(34.0, 12.0, elev)
            col = mix3(col, sky * 0.95, hz)
        a3 = alpha[..., None]
        base = base * (1.0 - a3) + col * a3
        trans_base *= (1.0 - alpha)

        # --- flash (internally lit cool silver-blue) ---
        sf = (0.36 + 0.30 * glowp + cfg["s_dir"] * 0.9 * dirn * strength + 0.12 * relief
              + 0.24 * (1.0 - np.clip(D, 0.0, 1.1)))
        sf = np.clip(sf, 0.0, 1.0)
        fcol = mix3(F_SHADOW[None, None, :], F_MID[None, None, :], smoothstep(0.08, 0.56, sf))
        fcol = mix3(fcol, F_HIGH[None, None, :], 0.92 * smoothstep(0.58, 0.96, sf))
        fcol = fcol * (0.86 + 0.18 * glowp[..., None]) * (0.90 + 0.10 * cfg["tone"])
        if cfg["haze"] > 0.0:
            hz = cfg["haze"] * 0.55 * smoothstep(34.0, 12.0, elev)
            fcol = mix3(fcol, fsky * 0.9, hz)
        fa = np.clip(alpha * 1.06, 0.0, 0.97)
        fa3 = fa[..., None]
        flash = flash * (1.0 - fa3) + fcol * fa3
        trans_flash *= (1.0 - fa)

    alpha_base = 1.0 - trans_base
    alpha_flash = 1.0 - trans_flash
    base = np.clip(base, 0.0, 1.0).astype(np.float32)
    flash = np.clip(flash, 0.0, 1.0).astype(np.float32)

    # Coverage metrics on the upper sky band 15..65 deg.
    band = (elev >= 15.0) & (elev <= 65.0)
    cov_frac = float((alpha_base[band] > 0.20).mean())
    mean_alpha = float(alpha_base[band].mean())
    stats = dict(
        coverage_15_65=cov_frac,
        mean_alpha_15_65=mean_alpha,
        cloud_frac_above10=float((alpha_base[elev >= 10.0] > 0.20).mean()),
        low_sky_alpha_max=float(alpha_base[elev < 10.0].max()),
        base_mean=float(base.mean(axis=(0, 1)).mean()),
        flash_mean=float(flash.mean(axis=(0, 1)).mean()),
    )
    if verbose:
        print(f"equirect built in {time.time() - t0:.1f}s | coverage(15-65deg)={cov_frac:.3f} "
              f"mean_alpha={mean_alpha:.3f} max_alpha_below10={stats['low_sky_alpha_max']:.4f} "
              f"base_mean={stats['base_mean']:.3f} flash_mean={stats['flash_mean']:.3f}")
    return base, flash, alpha_base, alpha_flash, stats


# ----------------------------------------------------------------------------
# Equirect -> cube faces
# ----------------------------------------------------------------------------
def face_dirs(face, size=FACE):
    lin = (np.arange(size, dtype=np.float32) + 0.5) / size * 2.0 - 1.0
    u, v = np.meshgrid(lin, lin)
    nz = np.ones_like(u)
    mapping = {
        "Rt": (nz, -v, -u),
        "Lf": (-nz, -v, u),
        "Up": (u, nz, v),
        "Dn": (u, -nz, -v),
        "Bk": (u, -v, nz),
        "Ft": (-u, -v, -nz),
    }
    d = np.stack(mapping[face], axis=-1).astype(np.float32)
    d /= np.linalg.norm(d, axis=-1, keepdims=True)
    return d


def bilinear_rgb(eq, px, py):
    h, w = eq.shape[:2]
    px = np.clip(np.mod(px, w), 0.0, w - 0.002)
    py = np.clip(py, 0.0, h - 1.002)
    x0 = np.floor(px).astype(np.int32)
    y0 = np.floor(py).astype(np.int32)
    tx = (px - x0)[..., None]
    ty = (py - y0)[..., None]
    x1 = (x0 + 1) % w
    y1 = np.minimum(y0 + 1, h - 1)
    c00 = eq[y0, x0]
    c10 = eq[y0, x1]
    c01 = eq[y1, x0]
    c11 = eq[y1, x1]
    return ((c00 * (1.0 - tx) + c10 * tx) * (1.0 - ty)
            + (c01 * (1.0 - tx) + c11 * tx) * ty)


_DIRS = {f: face_dirs(f) for f in FACES}
_PXPY = {}
for _f, _d in _DIRS.items():
    _lon_f = np.arctan2(_d[..., 2], _d[..., 0])
    _lat_f = np.arcsin(np.clip(_d[..., 1], -1.0, 1.0))
    _PXPY[_f] = ((_lon_f + np.pi) / (2.0 * np.pi) * W - 0.5,
                 (np.pi / 2.0 - _lat_f) / np.pi * H - 0.5)


def render_face(eq, face):
    px, py = _PXPY[face]
    return bilinear_rgb(eq, px, py).astype(np.float32)


def quantize(rgb, seed, dither=True):
    if dither:
        rng = np.random.default_rng(seed)
        n = (rng.random(rgb.shape, dtype=np.float32) - rng.random(rgb.shape, dtype=np.float32)) * (0.9 / 255.0)
        rgb = rgb + n
    return (np.clip(rgb, 0.0, 1.0) * 255.0 + 0.5).astype(np.uint8)


def angular_mask_elev(face):
    return np.degrees(np.arcsin(np.clip(_DIRS[face][..., 1], -1.0, 1.0)))


# ----------------------------------------------------------------------------
# Baked moon (menu skybox set): detailed disc + cold halo + thin veiling wisps
# ----------------------------------------------------------------------------
def _azel(az_deg, el_deg):
    az, el = np.radians(az_deg), np.radians(el_deg)
    return np.array([np.cos(el) * np.cos(az), np.sin(el), np.cos(el) * np.sin(az)], dtype=np.float32)


# Direction chosen from MenuSceneConfig: the reveal camera (REVEAL_POSITION_LOCAL
# (6.8, 13.6, -30.5) -> LOOK_AT_LOCAL) sees the legacy 3D MoonDisc at world
# azimuth ~122.2 deg, elevation ~12.5 deg = upper-right of the reveal frame
# (~0.75, 0.05).  Lifted slightly to 14.6 deg so the disc clears the clean
# horizon haze band while staying high in the reveal frame.
MOON_AZ_DEG, MOON_ELEV_DEG, MOON_RADIUS_DEG = 122.2, 14.6, 2.8
MOON_DIR = _azel(MOON_AZ_DEG, MOON_ELEV_DEG)
MOON_RIGHT = np.cross(MOON_DIR, np.array([0.0, 1.0, 0.0], dtype=np.float32))
MOON_RIGHT /= np.linalg.norm(MOON_RIGHT)
MOON_UP = np.cross(MOON_RIGHT, MOON_DIR)
MOON_UP /= np.linalg.norm(MOON_UP)
MOON_GLOW = np.array([0.58, 0.72, 0.89], dtype=np.float32)
WISP_DARK = np.array([0.34, 0.45, 0.60], dtype=np.float32)
WISP_LIGHT = np.array([0.66, 0.78, 0.90], dtype=np.float32)


def make_moon_texture(n=512, seed=SEED + 700):
    """Procedural full-disc moon albedo: highlands, maria, craters, limb shading."""
    rng = np.random.default_rng(seed)
    lin = (np.arange(n, dtype=np.float32) + 0.5) / n * 2.0 - 1.0
    xx, yy = np.meshgrid(lin, -lin)          # yy up
    r2 = xx * xx + yy * yy
    z = np.sqrt(np.clip(1.0 - r2, 0.0, 1.0))

    n1 = make_noise(1.2, 4.2, 1.7, seed + 1, h=n, w=n)
    n2 = make_noise(2.6, 9.0, 1.65, seed + 2, h=n, w=n)
    n3 = make_noise(10.0, 46.0, 1.45, seed + 3, h=n, w=n)
    n4 = make_noise(5.0, 22.0, 1.6, seed + 4, h=n, w=n)

    # Maria: large dark basalt plains, biased toward the upper-left / centre-left.
    field = 0.62 * n1 + 0.42 * n2 + 0.18 * n4
    bias = 0.42 * np.tanh((0.30 - xx * 0.55 + yy * 0.28) * 2.2)
    maria = smoothstep(0.10, 0.78, field * 0.82 + bias)
    albedo = 0.90 - 0.28 * maria + 0.030 * n3 + 0.028 * n4 * (1.0 - maria)

    # Craters: power-law radii, darker bowls, bright rims, faint ejecta, central peaks.
    for _ in range(110):
        cr = 0.013 + 0.135 * (rng.random() ** 3.2)
        ang = rng.random() * 2.0 * np.pi
        rad = np.sqrt(rng.random()) * 0.975
        cx, cy = rad * np.cos(ang), rad * np.sin(ang)
        if cx * cx + cy * cy > (0.985 - cr) ** 2:
            continue
        dx = (xx - cx) / cr
        dy = (yy - cy) / cr
        d = np.sqrt(dx * dx + dy * dy)
        m = d < 2.2
        if not np.any(m):
            continue
        rim = np.exp(-((d - 1.0) / 0.16) ** 2)
        bowl = smoothstep(1.0, 0.45, d) * smoothstep(0.0, 0.30, d)
        ejecta = np.exp(-np.maximum(d - 1.0, 0.0) / 0.55) * (d >= 1.0)
        # inner wall: shadow on the light-facing side, brighter on the far inner wall
        inner_shadow = bowl * smoothstep(0.05, 0.85, -(dx * 0.62 + dy * 0.55))
        inner_light = bowl * smoothstep(0.05, 0.85, (dx * 0.62 + dy * 0.55))
        delta = (-0.12 * bowl + 0.15 * rim + 0.05 * ejecta
                 - 0.09 * inner_shadow + 0.09 * inner_light)
        if cr > 0.075:
            delta = delta + 0.07 * np.exp(-(d / 0.16) ** 2)
        albedo += np.where(m, delta, 0.0)
    albedo = np.clip(albedo, 0.34, 1.08)

    # Sphere lighting (nearly full, light from upper-left-front) + limb darkening.
    L = np.array([-0.38, 0.30, 0.875], dtype=np.float32)
    L /= np.linalg.norm(L)
    lam = np.clip(xx * L[0] + yy * L[1] + z * L[2], 0.0, 1.0)
    shade = 0.46 + 0.54 * smoothstep(0.0, 0.92, lam)
    limb = 0.68 + 0.32 * (z ** 0.55)
    lum = albedo * shade * limb

    high = np.array([0.88, 0.92, 0.97], dtype=np.float32)
    mare = np.array([0.56, 0.65, 0.77], dtype=np.float32)
    tint = mare[None, None, :] + (high - mare)[None, None, :] * (1.0 - 0.85 * maria)[..., None]
    rgb = tint * (lum[..., None] / 0.86)
    # slight cool rim highlight
    rgb += (0.035 * np.clip(z - 0.55, 0.0, 1.0) ** 1.5)[..., None] * np.array([0.75, 0.85, 0.96], dtype=np.float32)
    return np.clip(rgb, 0.0, 1.0).astype(np.float32)


_MOON_TEX = None


def get_moon_tex():
    global _MOON_TEX
    if _MOON_TEX is None:
        _MOON_TEX = make_moon_texture()
    return _MOON_TEX


def sample_tex(tex, u, v):
    n = tex.shape[0]
    x = np.clip(u, 0.0, 1.0) * (n - 1)
    y = np.clip(v, 0.0, 1.0) * (n - 1)
    x0 = np.floor(x).astype(np.int32)
    y0 = np.floor(y).astype(np.int32)
    x1 = np.minimum(x0 + 1, n - 1)
    y1 = np.minimum(y0 + 1, n - 1)
    tx = (x - x0)[..., None]
    ty = (y - y0)[..., None]
    return ((tex[y0, x0] * (1.0 - tx) + tex[y0, x1] * tx) * (1.0 - ty)
            + (tex[y1, x0] * (1.0 - tx) + tex[y1, x1] * tx) * ty)


def bilinear_scalar(grid, px, py):
    h, w = grid.shape
    px = np.clip(np.mod(px, w), 0.0, w - 0.002)
    py = np.clip(py, 0.0, h - 1.002)
    x0 = np.floor(px).astype(np.int32)
    y0 = np.floor(py).astype(np.int32)
    tx = px - x0
    ty = py - y0
    x1 = (x0 + 1) % w
    y1 = np.minimum(y0 + 1, h - 1)
    return ((grid[y0, x0] * (1.0 - tx) + grid[y0, x1] * tx) * (1.0 - ty)
            + (grid[y1, x0] * (1.0 - tx) + grid[y1, x1] * tx) * ty)


def moon_overlay(dirs, rgb, alpha_vals, eq_px, eq_py, wisp_field, flash=False):
    """Composite moon disc, cold halo and thin veiling cirrus onto pixels.

    dirs (N,3) unit directions, rgb (N,3) current colour, alpha_vals (N,)
    baked cloud opacity at those pixels, eq_px/eq_py (N,) equirect pixel
    coords for sampling the periodic wisp field.
    """
    wgt = dirs @ MOON_DIR
    if not np.any(wgt > 0.55):
        return rgb
    out = rgb.copy()
    ww = np.maximum(wgt, 1e-4)
    tx = (dirs @ MOON_RIGHT) / ww
    ty = (dirs @ MOON_UP) / ww
    ang = np.arccos(np.clip(wgt, -1.0, 1.0)).astype(np.float32)
    R = np.tan(np.radians(MOON_RADIUS_DEG))
    rho = np.sqrt(tx * tx + ty * ty) / R
    near = wgt > 0.55

    # Cloud opacity in front of the moon (baked clouds veil it naturally).
    a_f = np.where(near, alpha_vals, 0.0).astype(np.float32)

    # Dedicated thin cirrus wisps drifting across the moon.
    wn = np.where(near, sample(wisp_field, eq_px + 40.0, eq_py - 25.0), 0.0).astype(np.float32)
    wenv = 1.15 * np.exp(-(ang / 0.105) ** 2) + 0.30 * np.exp(-(ang / 0.26) ** 2)
    wisp = smoothstep(0.05, 0.95, wn) * np.clip(wenv, 0.0, 1.0) * (0.56 if not flash else 0.48)
    wisp = np.where(near, wisp, 0.0).astype(np.float32)

    # Cold halo, slightly softened where clouds sit in front.
    gain = 1.10 if flash else 1.0
    halo = (0.42 * np.exp(-(ang / 0.050) ** 2) + 0.17 * np.exp(-(ang / 0.145) ** 2)
            + 0.048 * np.exp(-(ang / 0.40) ** 2)) * gain
    halo = np.where(near, halo, 0.0).astype(np.float32)
    out = out + halo[:, None] * MOON_GLOW[None, :] * (1.0 - 0.42 * a_f[:, None])

    # Moon disc (behind baked clouds, in front of sky).
    aa = 0.030
    disc = np.where(near, smoothstep(1.0 + aa, 1.0 - aa, rho), 0.0).astype(np.float32)
    if np.any(disc > 0.0):
        tex = get_moon_tex()
        mc = sample_tex(tex, 0.5 + 0.5 * (tx / R), 0.5 - 0.5 * (ty / R))
        if flash:
            mc = np.clip(mc * 1.05 + 0.025, 0.0, 1.0)
        vis = (disc * (1.0 - 0.87 * a_f))[:, None]
        out = out * (1.0 - vis) + mc * vis

    # Thin backlit cirrus over the moon: bright silver-blue, feathered.
    wt = smoothstep(0.10, 0.92, wn)
    back = np.exp(-(ang / 0.09) ** 2)
    wcol = WISP_DARK[None, :] + (WISP_LIGHT - WISP_DARK)[None, :] * np.clip(0.30 * wt + 0.55 * back, 0.0, 1.0)[:, None]
    if flash:
        wcol = np.clip(wcol * 1.08 + 0.03, 0.0, 1.0)
    wa = wisp[:, None]
    out = out * (1.0 - wa) + wcol * wa
    return np.clip(out, 0.0, 1.0).astype(np.float32)


def apply_moon_face(face_rgb, face, alpha_eq, flash=False):
    d = _DIRS[face]
    wgt = d @ MOON_DIR
    sel = wgt > 0.55
    if not np.any(sel):
        return face_rgb
    ys, xs = np.nonzero(sel)
    px, py = _PXPY[face]
    px_s = px[ys, xs]
    py_s = py[ys, xs]
    dirs = d[ys, xs]
    a_vals = bilinear_scalar(alpha_eq, px_s, py_s)
    wisp_field = Fields._shared_wisp
    rgb = moon_overlay(dirs, face_rgb[ys, xs], a_vals, px_s, py_s, wisp_field, flash=flash)
    out = face_rgb.copy()
    out[ys, xs] = rgb
    return out


def apply_moon_equirect(eq, alpha_eq, flash=False):
    """Moon composited on the equirect panorama (for the contact sheet strip)."""
    d = np.stack([np.cos(LAT) * np.cos(LON), np.sin(LAT), np.cos(LAT) * np.sin(LON)], axis=-1).astype(np.float32)
    wgt = d @ MOON_DIR
    sel = wgt > 0.55
    if not np.any(sel):
        return eq
    ys, xs = np.nonzero(sel)
    out = eq.copy()
    rgb = moon_overlay(d[ys, xs], eq[ys, xs], alpha_eq[ys, xs], PX[ys, xs], PY[ys, xs],
                       Fields._shared_wisp, flash=flash)
    out[ys, xs] = rgb
    return out


# ----------------------------------------------------------------------------
# Contact sheet
# ----------------------------------------------------------------------------
def _font(size=14):
    for name in ("arial.ttf", "segoeui.ttf", "DejaVuSans.ttf"):
        try:
            return ImageFont.truetype(name, size)
        except OSError:
            continue
    return ImageFont.load_default()


def _label(draw, xy, text, font):
    x, y = xy
    draw.rectangle([x - 1, y - 1, x + int(draw.textlength(text, font=font)) + 5, y + 16], fill=(8, 14, 22))
    draw.text((x + 3, y), text, fill=(205, 218, 232), font=font)


def make_contact_sheet(base_eq, flash_eq, faces_b, faces_f, path):
    SW = 1800
    M = 12
    G = 4
    BG = (7, 12, 20)
    font = _font(13)
    small = _font(11)

    # Panorama strip: elevation +82 deg down to -6 deg.
    r0 = int(round(H * (90.0 - 82.0) / 180.0))
    r1 = int(round(H * (90.0 + 6.0) / 180.0))
    strip_h = 300
    strip_w = SW - 2 * M

    cell = (SW - 2 * M - 5 * G) // 6
    front_cell = 440

    section_h = 18 + strip_h + 8 + 18 + cell + 8 + 18 + front_cell + 12
    total_h = M + section_h + 12 + section_h + M
    sheet = Image.new("RGB", (SW, total_h), BG)
    draw = ImageDraw.Draw(sheet)

    face_order = ["Lf", "Ft", "Rt", "Bk", "Up", "Dn"]
    y = M
    for tag, eq, fdict in (("BASE", base_eq, faces_b), ("FLASH", flash_eq, faces_f)):
        # panorama
        _label(draw, (M, y), f"{tag} — equirect panorama (elevation +82°..-6°, wraps 360°)", font)
        strip = Image.fromarray(quantize(eq[r0:r1], SEED + (11 if tag == "BASE" else 12)))
        strip = strip.resize((strip_w, strip_h), Image.Resampling.LANCZOS)
        sheet.paste(strip, (M, y + 18))
        y += 18 + strip_h + 8

        # six faces
        _label(draw, (M, y), f"{tag} — cube faces 1024×1024 (Lf, Ft, Rt, Bk, Up, Dn)", font)
        y += 18
        for i, face in enumerate(face_order):
            im = Image.fromarray(fdict[face]).resize((cell, cell), Image.Resampling.LANCZOS)
            x = M + i * (cell + G)
            sheet.paste(im, (x, y))
            _label(draw, (x + 3, y + 3), face, small)
        y += cell + 8

        # simulated front-view strip Lf | Ft | Rt
        _label(draw, (M, y), f"{tag} — simulated front view strip: Lf | Ft | Rt", font)
        y += 18
        fx0 = (SW - front_cell * 3) // 2
        for i, face in enumerate(["Lf", "Ft", "Rt"]):
            im = Image.fromarray(fdict[face]).resize((front_cell, front_cell), Image.Resampling.LANCZOS)
            sheet.paste(im, (fx0 + i * front_cell, y))
        # thin separators
        for i in (1, 2):
            draw.line([(fx0 + i * front_cell, y), (fx0 + i * front_cell, y + front_cell - 1)], fill=BG, width=2)
        y += front_cell + 12
        y += 12

    sheet.save(path, optimize=True)


# ----------------------------------------------------------------------------
# Metrics
# ----------------------------------------------------------------------------
def edge_checks(faces):
    """Mean abs difference (0..255) across the 12 cube edges."""
    pairs = [
        ("Ft-R", faces["Ft"][:, -1], "Rt-L", faces["Rt"][:, 0]),
        ("Rt-R", faces["Rt"][:, -1], "Bk-L", faces["Bk"][:, 0]),
        ("Bk-R", faces["Bk"][:, -1], "Lf-L", faces["Lf"][:, 0]),
        ("Lf-R", faces["Lf"][:, -1], "Ft-L", faces["Ft"][:, 0]),
        ("Up-B", faces["Up"][-1, :], "Bk-T", faces["Bk"][0, :]),
        ("Up-T(rev)", faces["Up"][0, ::-1], "Ft-T", faces["Ft"][0, :]),
        ("Up-R(rev)", faces["Up"][:, -1][::-1], "Rt-T", faces["Rt"][0, :]),
        ("Up-L", faces["Up"][:, 0], "Lf-T", faces["Lf"][0, :]),
        ("Dn-T", faces["Dn"][0, :], "Bk-B", faces["Bk"][-1, :]),
        ("Dn-B(rev)", faces["Dn"][-1, ::-1], "Ft-B", faces["Ft"][-1, :]),
        ("Dn-R", faces["Dn"][:, -1], "Rt-B", faces["Rt"][-1, :]),
        ("Dn-L(rev)", faces["Dn"][::-1, 0], "Lf-B", faces["Lf"][-1, :]),
    ]
    out = {}
    for na, a, nb, b in pairs:
        out[f"{na}|{nb}"] = float(np.abs(a.astype(np.float32) - b.astype(np.float32)).mean())
    return out


def face_metrics(faces):
    cov_by_face = {}
    for face in FACES:
        el = angular_mask_elev(face)
        im = faces[face].astype(np.float32)
        sky_ref = np.array([0.086, 0.153, 0.251], dtype=np.float32) * 255.0
        dist = np.abs(im - sky_ref[None, None, :]).max(axis=-1)
        band = (el >= 15.0) & (el <= 65.0)
        cov_by_face[face] = float((dist[band] > 10.0).mean())
    bottoms = {}
    for face in SIDE_FACES:
        im = faces[face].astype(np.float32)
        n = int(round(im.shape[0] * 0.12))
        strip = im[-n:, :, :]
        bottoms[face] = (float(strip.mean() / 255.0), float(strip.std() / 255.0))
    return cov_by_face, bottoms


# ----------------------------------------------------------------------------
# Main
# ----------------------------------------------------------------------------
def main():
    OUT.mkdir(parents=True, exist_ok=True)
    args = set(sys.argv[1:])

    base_eq, flash_eq, alpha_base, stats = build_equirect()

    if "--preview" in args:
        r1 = int(H * (90.0 + 8.0) / 180.0)
        pv = Image.fromarray(quantize(base_eq[:r1], SEED + 5)).resize((1536, int(1536 * r1 / W)), Image.Resampling.LANCZOS)
        pv.save(OUT.parent.parent / "_tmp_skyv4_preview_base.png")
        pf = Image.fromarray(quantize(flash_eq[:r1], SEED + 6)).resize((1536, int(1536 * r1 / W)), Image.Resampling.LANCZOS)
        pf.save(OUT.parent.parent / "_tmp_skyv4_preview_flash.png")
        print("preview written")
        return

    t0 = time.time()
    faces_b, faces_f = {}, {}
    f_b_eq, f_f_eq = {}, {}
    for i, face in enumerate(FACES):
        fb = quantize(render_face(base_eq, face), SEED + 900 + i)
        ff = quantize(render_face(flash_eq, face), SEED + 950 + i)
        faces_b[face] = fb
        faces_f[face] = ff
        f_b_eq[face] = render_face(base_eq, face)
        f_f_eq[face] = render_face(flash_eq, face)
        Image.fromarray(fb, "RGB").save(OUT / f"StormSkyV4_{face}.png", optimize=True)
        Image.fromarray(ff, "RGB").save(OUT / f"StormSkyV4Flash_{face}.png", optimize=True)
    print(f"faces rendered in {time.time() - t0:.1f}s")

    make_contact_sheet(base_eq, flash_eq, faces_b, faces_f, OUT / "contact_sheet_v4.png")

    # Metrics
    cov_face, bottoms = face_metrics(faces_b)
    print("coverage per face (15-65deg, vs horizon sky):", {k: round(v, 3) for k, v in cov_face.items()})
    print("bottom 12% of side faces (mean, std):", {k: (round(a, 3), round(b, 4)) for k, (a, b) in bottoms.items()})
    eb = edge_checks(faces_b)
    ef = edge_checks(faces_f)
    print("BASE edge mean diffs (0-255):", {k: round(v, 2) for k, v in eb.items()})
    print("FLASH edge mean diffs (0-255):", {k: round(v, 2) for k, v in ef.items()})
    print("edge worst base/flash:", round(max(eb.values()), 2), round(max(ef.values()), 2))
    print("face means base:", {f: round(float(faces_b[f].mean() / 255.0), 3) for f in FACES})
    print("face means flash:", {f: round(float(faces_f[f].mean() / 255.0), 3) for f in FACES})
    print("overall base mean", round(float(np.mean([faces_b[f].mean() for f in FACES]) / 255.0), 3),
          "flash mean", round(float(np.mean([faces_f[f].mean() for f in FACES]) / 255.0), 3))
    # face-local cloud pixel fraction (using shared equirect cloud alpha, band 15-65)
    print("upper-sky cloud pixel fraction (alpha>0.2, elev 15-65, equirect):", round(stats["coverage_15_65"], 3),
          "mean alpha:", round(stats["mean_alpha_15_65"], 3))
    # simple banding proxy: fraction of unique luma levels along a clean horizon column band
    col_std = float(np.std(faces_b["Bk"][-200:, :, :].astype(np.float32)))
    print("clean-horizon std (Bk bottom 200 rows, 0-255):", round(col_std, 2))
    print("contact sheet:", OUT / "contact_sheet_v4.png")


if __name__ == "__main__":
    main()
