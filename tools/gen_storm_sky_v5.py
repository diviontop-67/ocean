#!/usr/bin/env python3
"""Generate StormSky V5 — a seamless six-face cinematic storm skybox.

Original procedural art built from one coherent 360-degree sky field sampled on
standard cubemap directions (all twelve cube edges match mathematically):

  * broad layered dark slate-grey storm ceiling across the whole sky,
  * huge cumulonimbus masses / anvils ahead (-Z, Roblox SkyboxFt) and around
    the horizon (Bk/Lf/Rt) so every look direction reads as heavy weather,
  * a flattened darker storm base hugging the hazy horizon, low shelf/arcus
    wedge ahead, subtle mammatus pockets under the anvil,
  * one restrained diffused silver-grey / faint warm light break ahead near
    the horizon (no sun disc, no hard rays, no bright blue).

Outputs (assets/sky_v5/):
  StormSkyV5_{Bk,Dn,Ft,Lf,Rt,Up}.png          base (1024x1024)
  StormSkyV5Flash_{Bk,Dn,Ft,Lf,Rt,Up}.png     lightning-lit, same geometry
  panorama_equirect.png                       360x180 preview (equirectangular)
  contact_sheet.png                           all faces (top base, bottom flash)
  seam_report.json                            numeric shared-edge check
"""
from __future__ import annotations

import json
import math
import os
import sys

import numpy as np
from PIL import Image, ImageFilter

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
OUT = os.path.join(ROOT, "assets", "sky_v5")
SEED = 20261223

# Standard OpenGL/Roblox cubemap mapping: s (right) and t (down) in [-1, 1].
FACES = {
    "Rt": lambda s, t: (1.0, -t, -s),
    "Lf": lambda s, t: (-1.0, -t, s),
    "Up": lambda s, t: (s, 1.0, t),
    "Dn": lambda s, t: (s, -1.0, -t),
    "Bk": lambda s, t: (s, -t, 1.0),
    "Ft": lambda s, t: (-s, -t, -1.0),
}
ROBLOX_ORDER = ["Bk", "Dn", "Ft", "Lf", "Rt", "Up"]


class Noise3D:
    """Periodic 3D value-noise lattice (vectorised, seamless)."""

    def __init__(self, seed: int):
        self.rng = np.random.default_rng(seed)
        self._grids: dict[int, np.ndarray] = {}

    def grid(self, n: int) -> np.ndarray:
        g = self._grids.get(n)
        if g is None:
            g = self.rng.random((n, n, n), dtype=np.float32)
            self._grids[n] = g
        return g

    def value(self, p: np.ndarray, n: int) -> np.ndarray:
        g = self.grid(n)
        x, y, z = p[..., 0], p[..., 1], p[..., 2]
        x0 = np.floor(x).astype(np.int32)
        y0 = np.floor(y).astype(np.int32)
        z0 = np.floor(z).astype(np.int32)
        fx = x - x0
        fy = y - y0
        fz = z - z0
        ux = fx * fx * fx * (fx * (fx * 6.0 - 15.0) + 10.0)
        uy = fy * fy * fy * (fy * (fy * 6.0 - 15.0) + 10.0)
        uz = fz * fz * fz * (fz * (fz * 6.0 - 15.0) + 10.0)
        xa = x0 % n
        xb = (x0 + 1) % n
        ya = y0 % n
        yb = (y0 + 1) % n
        za = z0 % n
        zb = (z0 + 1) % n
        c000 = g[xa, ya, za]
        c100 = g[xb, ya, za]
        c010 = g[xa, yb, za]
        c110 = g[xb, yb, za]
        c001 = g[xa, ya, zb]
        c101 = g[xb, ya, zb]
        c011 = g[xa, yb, zb]
        c111 = g[xb, yb, zb]
        c00 = c000 + (c100 - c000) * ux
        c10 = c010 + (c110 - c010) * ux
        c01 = c001 + (c101 - c001) * ux
        c11 = c011 + (c111 - c011) * ux
        c0 = c00 + (c10 - c00) * uy
        c1 = c01 + (c11 - c01) * uy
        return c0 + (c1 - c0) * uz


NOISE = Noise3D(SEED)


def fbm(p: np.ndarray, base_n: int, octaves: int, lacunarity: float = 2.0,
        gain: float = 0.5, offset: tuple[float, float, float] = (0.0, 0.0, 0.0)) -> np.ndarray:
    total = np.zeros(p.shape[:-1], dtype=np.float32)
    amp = 1.0
    norm = 0.0
    freq = 1.0
    n = base_n
    off = np.array(offset, dtype=np.float32)
    for _ in range(octaves):
        total += amp * NOISE.value(p * freq + off, n)
        norm += amp
        amp *= gain
        freq *= lacunarity
        n = int(round(n * lacunarity))
    return total / max(norm, 1e-6)


def smoothstep(edge0: float, edge1: float, x: np.ndarray) -> np.ndarray:
    den = edge1 - edge0
    if abs(den) < 1e-9:
        den = 1e-6 if den >= 0 else -1e-6
    t = np.clip((x - edge0) / den, 0.0, 1.0)
    return t * t * (3.0 - 2.0 * t)


def wrap_angle(a: np.ndarray) -> np.ndarray:
    return (a + np.pi) % (2.0 * np.pi) - np.pi


def mix(a: np.ndarray, b: np.ndarray, t: np.ndarray) -> np.ndarray:
    return a * (1.0 - t)[..., None] + b * t[..., None]


def sky_field(d: np.ndarray) -> tuple[np.ndarray, np.ndarray]:
    """Returns (base_rgb, flash_rgb) in 0..1 for direction vectors d (...,3)."""
    d = d / np.maximum(np.linalg.norm(d, axis=-1, keepdims=True), 1e-6)
    x, y, z = d[..., 0], d[..., 1], d[..., 2]
    elev_deg = np.degrees(np.arcsin(np.clip(y, -1.0, 1.0)))
    # azimuth 0 at -Z (ship exit / forward view), +/-pi at +Z (behind)
    az = np.arctan2(x, -z)

    # Domain warp -> natural curved weather systems.
    warp = np.stack([
        fbm(d * 1.2 + 11.0, 4, 2, offset=(1.1, 3.7, 2.2)),
        fbm(d * 1.2 + 23.0, 4, 2, offset=(5.4, 0.6, 4.8)),
        fbm(d * 1.2 + 37.0, 4, 2, offset=(2.5, 6.3, 1.4)),
    ], axis=-1) - 0.5
    dw = d + warp * 0.55

    # Three scales: huge cloud masses, rolling billows, fibrous edges + strata.
    n_big = fbm(dw * 1.45 + 0.0, 4, 3, offset=(1.0, 2.0, 3.0))
    n_mid = fbm(dw * 3.00 + 7.0, 8, 3, offset=(4.0, 6.0, 1.0))
    n_fine = fbm(dw * 6.20 + 19.0, 16, 2, offset=(3.0, 1.0, 8.0))
    strata_p = np.stack([dw[..., 0] * 1.7, dw[..., 1] * 6.8, dw[..., 2] * 1.7], axis=-1)
    strata = fbm(strata_p + 31.0, 8, 3, offset=(2.0, 5.0, 7.0))
    n_big = np.clip((n_big - 0.5) * 1.9 + 0.5, 0.0, 1.0)
    n_mid = np.clip((n_mid - 0.5) * 1.7 + 0.5, 0.0, 1.0)
    n_fine = np.clip((n_fine - 0.5) * 1.4 + 0.5, 0.0, 1.0)
    strata = np.clip((strata - 0.5) * 1.8 + 0.5, 0.0, 1.0)

    def lobe(az_target: float, elev_target: float, az_sigma: float, elev_sigma: float) -> np.ndarray:
        da = wrap_angle(az - az_target) / az_sigma
        de = (elev_deg - elev_target) / elev_sigma
        return np.exp(-0.5 * (da * da + de * de))

    # --- Storm anatomy -----------------------------------------------------
    # Main cumulonimbus tower ahead (-Z), secondary tower + flanks + behind.
    tower_main = lobe(-0.24, 18.0, 0.50, 15.5)
    tower_right = lobe(0.86, 16.0, 0.42, 12.5)
    tower_left = lobe(-1.25, 20.0, 0.48, 13.0)
    tower_back_a = lobe(2.35, 19.0, 0.55, 14.0)
    tower_back_b = lobe(-2.55, 17.0, 0.52, 13.0)
    towers = tower_main + 0.72 * tower_right + 0.55 * tower_left + 0.78 * tower_back_a + 0.66 * tower_back_b
    # Overhanging anvils (broad, flattened tops spreading downwind).
    anvil_main = lobe(0.16, 33.0, 0.95, 7.8) + 0.55 * lobe(-0.55, 31.0, 0.62, 6.6)
    anvil_back = lobe(2.85, 31.0, 0.80, 7.2) + 0.45 * lobe(-2.85, 33.0, 0.7, 6.8)
    anvis = anvil_main + 0.7 * anvil_back
    # Flat heavy storm base near the horizon (stronger ahead) + low shelf wedge.
    base_band = np.exp(-((elev_deg - 4.5) / 6.2) ** 2) * (0.74 + 0.26 * lobe(0.0, 4.0, 1.25, 90.0))
    shelf = lobe(0.05, 6.0, 0.95, 3.6) + 0.55 * lobe(2.25, 6.5, 0.75, 3.4)
    # Restrained light break ahead near horizon (diffused silver + faint warm).
    light_break = lobe(0.14, 10.8, 0.44, 5.4)
    # Subtle mammatus pouches under the forward anvil (left side sector).
    mammatus = lobe(-0.82, 26.5, 0.32, 3.8)

    # --- Cloud density -----------------------------------------------------
    shape = n_big * 0.54 + n_mid * 0.28 + strata * 0.18
    density = (
        shape * 0.95
        + towers * 0.16
        + anvis * 0.14
        + base_band * 0.22
        + shelf * 0.18
        - light_break * 0.85
    )
    # Mammatus ripple: soft round pouches carved out of the anvil underside.
    pouch = 0.5 + 0.5 * np.cos((np.degrees(az) * 1.15 + np.degrees(elev_deg) * 0.55) * 3.1)
    density -= mammatus * (0.14 + 0.18 * pouch)

    # Nearly continuous layered storm deck: the upper sky is solid cloud with
    # soft tonal masses (no isolated puffs, no holes); only the restrained
    # forward light break and the hazy horizon open up.
    deck = smoothstep(0.0, 14.0, elev_deg)
    alpha = np.clip(0.42 + 0.50 * smoothstep(0.30, 0.78, density) + 0.38 * deck, 0.0, 1.0)

    # --- Palette (low-saturation storm greys) -----------------------------
    def c(r: int, g: int, b: int) -> np.ndarray:
        return np.array([r, g, b], dtype=np.float32) / 255.0

    deep = c(24, 29, 37)
    shadow = c(38, 46, 56)
    mid = c(62, 73, 86)
    slate = c(94, 106, 120)
    lit = c(132, 142, 154)
    silver = c(182, 188, 196)
    warm = c(212, 202, 184)
    haze_low = c(88, 98, 110)
    sky_top = c(44, 53, 66)
    sky_mid = c(76, 87, 100)
    sky_horizon = c(132, 140, 149)

    # Background sky gradient (only visible near the horizon / light break).
    e01 = np.clip((elev_deg + 6.0) / 96.0, 0.0, 1.0)
    sky_bg = mix(sky_horizon[None, :], sky_mid[None, :], smoothstep(0.0, 0.32, e01))
    sky_bg = mix(sky_bg, sky_top[None, :], smoothstep(0.38, 1.0, e01))

    # --- Cloud shading -----------------------------------------------------
    # Soft layered tonal structure: huge masses + horizontal strata + billows.
    tone = np.clip(
        0.50
        + 0.72 * (n_big - 0.5)
        + 0.62 * (strata - 0.5)
        + 0.26 * (n_mid - 0.5)
        + 0.10 * (tower_main + anvil_main * 0.8 - 0.4 * tower_right),
        0.0,
        1.0,
    )
    body = mix(shadow[None, :], deep[None, :], smoothstep(0.42, 0.05, tone))
    body = mix(body, mid[None, :], smoothstep(0.42, 0.76, tone))
    body = mix(body, slate[None, :], smoothstep(0.72, 0.95, tone))

    # Soft silver crowns on tower/anvil shoulders + gentle upper ceiling lift.
    crown = smoothstep(0.62, 0.95, tone * 0.65 + n_fine * 0.35)
    crown_lift = np.clip(
        crown * (0.22 + 0.34 * towers + 0.30 * anvis + 0.18 * smoothstep(12.0, 58.0, elev_deg)),
        0.0,
        1.0,
    )
    body = mix(body, lit[None, :], crown_lift * 0.52)

    # Flat heavy storm base near the horizon (darker, compressed).
    body = mix(body, shadow[None, :], base_band * 0.46)

    # Diffused light break: soft silver/warm glow filtering through the deck.
    glow = np.clip(light_break * (0.68 + 0.32 * smoothstep(0.45, 0.20, n_big)), 0.0, 1.0)
    body = mix(body, warm[None, :], glow * 0.56)
    body = mix(body, silver[None, :], glow * 0.46 * smoothstep(0.35, 0.80, n_mid))
    sky_bg = mix(sky_bg, warm[None, :], glow * 0.55)

    # Horizon haze: layers lose contrast into slate haze near the horizon.
    haze_amt = np.clip(np.exp(-np.clip(elev_deg, -10.0, 90.0) / 8.5) * 0.74, 0.0, 0.80)
    body = mix(body, haze_low[None, :], haze_amt)
    sky_bg = mix(sky_bg, haze_low[None, :], haze_amt * 0.70)

    # Light break reveals the paler sky behind the deck, horizon softens.
    alpha = alpha * (1.0 - 0.86 * smoothstep(0.08, 0.80, light_break))
    rgb = mix(sky_bg, body, alpha)

    # Below the horizon: smooth dark cloud underside fading out gradually from
    # the hazy horizon (no hard horizontal line in the cubemap).
    below = smoothstep(1.0, -32.0, elev_deg)
    under = mix(deep[None, :], shadow[None, :], np.full_like(below, 0.35))
    under = mix(under, haze_low[None, :], np.clip(haze_amt * 0.42, 0.0, 1.0))
    rgb = mix(rgb, under, below * 0.95)

    rgb = np.clip(rgb, 0.0, 1.0)

    # Lightning-lit variant: identical geometry, pale neutral silver lift.
    lift = np.clip(alpha * 0.70 + 0.14, 0.0, 1.0)
    flash_col = np.array([214, 220, 226], dtype=np.float32) / 255.0
    flash = mix(rgb, flash_col[None, :], lift * 0.34)
    flash = np.clip(flash * 1.07 + 0.012, 0.0, 1.0)
    return rgb, flash


def face_directions(face: str, size: int) -> np.ndarray:
    u = (np.arange(size, dtype=np.float32) + 0.5) / size
    v = (np.arange(size, dtype=np.float32) + 0.5) / size
    uu, vv = np.meshgrid(u, v)
    s = uu * 2.0 - 1.0
    t = vv * 2.0 - 1.0
    dx, dy, dz = FACES[face](s, t)
    ones = np.ones_like(s)
    dx = np.where(np.isscalar(dx), dx * ones, dx)
    dy = np.where(np.isscalar(dy), dy * ones, dy)
    dz = np.where(np.isscalar(dz), dz * ones, dz)
    return np.stack([dx, dy, dz], axis=-1).astype(np.float32)


def render_face(face: str, size: int) -> tuple[np.ndarray, np.ndarray]:
    d = face_directions(face, size)
    base, flash = sky_field(d)
    b = Image.fromarray((np.clip(base, 0.0, 1.0) * 255.0 + 0.5).astype(np.uint8), "RGB")
    f = Image.fromarray((np.clip(flash, 0.0, 1.0) * 255.0 + 0.5).astype(np.uint8), "RGB")
    blur = max(0.6, size / 260.0)
    b = b.filter(ImageFilter.GaussianBlur(blur))
    f = f.filter(ImageFilter.GaussianBlur(blur))
    return np.asarray(b), np.asarray(f)


def render_panorama(w: int = 1024, h: int = 512) -> np.ndarray:
    lon = (np.arange(w, dtype=np.float32) + 0.5) / w * 2.0 * np.pi - np.pi
    lat = (0.5 - (np.arange(h, dtype=np.float32) + 0.5) / h) * np.pi
    ll, bb = np.meshgrid(lon, lat)
    d = np.stack([np.cos(bb) * np.sin(ll), np.sin(bb), -np.cos(bb) * np.cos(ll)], axis=-1).astype(np.float32)
    base, _ = sky_field(d)
    img = Image.fromarray((np.clip(base, 0.0, 1.0) * 255.0 + 0.5).astype(np.uint8), "RGB")
    return np.asarray(img.filter(ImageFilter.GaussianBlur(1.0)))


def seam_report(size: int, imgs: dict[str, np.ndarray]) -> dict:
    worst = 0.0
    pairs = []
    imgsf = {f: imgs[f].astype(np.float32) / 255.0 for f in ROBLOX_ORDER}
    # Verified shared-edge adjacencies from the standard cubemap mapping.
    checks = [
        ("Rt", "R", "Ft", "L", False),
        ("Rt", "L", "Bk", "R", False),
        ("Lf", "L", "Ft", "R", False),
        ("Lf", "R", "Bk", "L", False),
        ("Ft", "T", "Up", "T", True),
        ("Ft", "B", "Dn", "B", False),
        ("Bk", "T", "Up", "B", False),
        ("Bk", "B", "Dn", "T", False),
        ("Rt", "T", "Up", "R", True),
        ("Rt", "B", "Dn", "R", False),
        ("Lf", "T", "Up", "L", False),
        ("Lf", "B", "Dn", "L", False),
    ]

    def edge_line(face: str, side: str) -> np.ndarray:
        img = imgsf[face]
        if side == "L":
            return img[:, 0, :]
        if side == "R":
            return img[:, -1, :]
        if side == "T":
            return img[0, :, :]
        return img[-1, :, :]

    for a, sa, b, sb, transpose in checks:
        ea = edge_line(a, sa)
        eb = edge_line(b, sb)
        if transpose:
            eb = eb[::-1]
        n = ea.shape[0]
        k0, k1 = int(n * 0.15), int(n * 0.85)
        diff = float(np.max(np.abs(ea[k0:k1] - eb[k0:k1])))
        worst = max(worst, diff)
        pairs.append({"a": a, "side": sa, "b": b, "side": sb, "maxDiff": round(diff, 5)})
    return {"size": size, "worstEdgeDiff": round(worst, 5), "edges": pairs}


def contact_sheet(paths: dict[str, Image.Image], out_path: str) -> None:
    cell = 384
    sheet = Image.new("RGB", (6 * cell, 2 * cell), (10, 12, 15))
    for i, name in enumerate(ROBLOX_ORDER):
        base = paths[name].resize((cell, cell), Image.LANCZOS)
        flash = paths[name + "_flash"].resize((cell, cell), Image.LANCZOS)
        sheet.paste(base, (i * cell, 0))
        sheet.paste(flash, (i * cell, cell))
    sheet.save(out_path)


def main() -> int:
    size = int(sys.argv[1]) if len(sys.argv) > 1 else 512
    out_size = int(sys.argv[2]) if len(sys.argv) > 2 else 1024
    os.makedirs(OUT, exist_ok=True)
    paths: dict[str, Image.Image] = {}
    base_arrays: dict[str, np.ndarray] = {}
    for face in ROBLOX_ORDER:
        base_arr, flash_arr = render_face(face, size)
        base_arrays[face] = base_arr
        base = Image.fromarray(base_arr, "RGB")
        flash = Image.fromarray(flash_arr, "RGB")
        if out_size != size:
            base = base.resize((out_size, out_size), Image.LANCZOS)
            flash = flash.resize((out_size, out_size), Image.LANCZOS)
        base.save(os.path.join(OUT, f"StormSkyV5_{face}.png"))
        flash.save(os.path.join(OUT, f"StormSkyV5Flash_{face}.png"))
        paths[face] = base
        paths[face + "_flash"] = flash
        print("rendered", face, size, "->", out_size, flush=True)
    pano = Image.fromarray(render_panorama(1024, 512), "RGB").resize((2048, 1024), Image.LANCZOS)
    pano.save(os.path.join(OUT, "panorama_equirect.png"))
    contact_sheet(paths, os.path.join(OUT, "contact_sheet.png"))
    rep = seam_report(size, base_arrays)
    rep["computeSize"] = size
    rep["outSize"] = out_size
    with open(os.path.join(OUT, "seam_report.json"), "w", encoding="utf-8") as f:
        json.dump(rep, f, indent=2)
    print("worst edge diff:", rep["worstEdgeDiff"], flush=True)
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
