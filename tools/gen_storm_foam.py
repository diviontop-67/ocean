#!/usr/bin/env python3
"""Generate a seamless 1024x1024 RGBA storm wind-foam overlay.

RGB is bright foam (#E8EDEF, bled across all pixels including alpha=0 so mipmaps
never pick up dark fringes); alpha is foam density. Everything is drawn with
periodic wrap-around so the texture tiles cleanly in all directions.

Layers (screened together):
  - wind-combed foam ribbons: long thin meandering filaments (~8-20:1)
  - comet streaks: feathery comet tails streaming downwind (~8-14:1)
  - torn foam patches: small shredded whitecaps, eroded by wind-fiber noise and
    carved with small irregular lace holes (never round polka dots)
  - spindrift: short wind-aligned dashes / specks
  - sparse bright cores only where foam is thickest
  - faint wispy haze in the densest foam bands

Deterministic seed. Run:  python tools/gen_storm_foam.py
"""
from pathlib import Path
import math
import numpy as np
from PIL import Image

ROOT = Path(__file__).resolve().parent.parent
OUT_TEX = ROOT / "assets" / "textures"
OUT_TEX.mkdir(parents=True, exist_ok=True)
OUT_MAIN = OUT_TEX / "Storm_FoamOverlay.png"
OUT_PREVIEW = OUT_TEX / "Storm_FoamOverlay_preview.png"

S = 1024
SEED = 20261221
# Integer wind lattice vector (a, b). Wind blows along (a, b) = right and
# slightly up. The orthogonal wind coordinates
#   u = a*x + b*y (mod S),  v = -b*x + a*y (mod S)
# are exactly periodic across the tile, so anisotropic wind-aligned noise is
# seamless in both axes.
WA, WB = 4, -1
WIND_ANGLE_DEG = math.degrees(math.atan2(WB, WA))  # -14.04 deg
BASE_RGB = np.array([232, 237, 239], dtype=np.float32)  # #E8EDEF
BG_RGB = np.array([16, 30, 42], dtype=np.float32)       # #101E2A preview slate
ALPHA_CUT = 0.045

# ----------------------------------------------------------------------------
# Periodic noise helpers
# ----------------------------------------------------------------------------


def _hash2(ix, iy, seed):
    ix = ix.astype(np.int64)
    iy = iy.astype(np.int64)
    n = (ix * np.int64(374761393) + iy * np.int64(668265263) + np.int64(seed) * np.int64(1442695041)) & np.int64(0xFFFFFFFF)
    n = ((n ^ (n >> np.int64(13))) * np.int64(1274126177)) & np.int64(0xFFFFFFFF)
    n = n ^ (n >> np.int64(16))
    return (n & np.int64(0xFFFF)).astype(np.float32) / 65535.0


def periodic_value_noise(size, cells, seed):
    """Tileable bilinear smoothstep value noise; `cells` must divide `size`."""
    g = _hash2(*np.meshgrid(np.arange(cells), np.arange(cells), indexing="xy"), seed)
    coords = np.arange(size, dtype=np.float32) * (cells / float(size))
    i0 = np.floor(coords).astype(np.int64)
    f = coords - i0
    u = f * f * (3.0 - 2.0 * f)
    x0 = i0 % cells
    x1 = (i0 + 1) % cells
    g00 = g[np.ix_(x0, x0)]
    g10 = g[np.ix_(x0, x1)]
    g01 = g[np.ix_(x1, x0)]
    g11 = g[np.ix_(x1, x1)]
    uy = u[:, None]
    ux = u[None, :]
    a = g00 + (g10 - g00) * ux
    b = g01 + (g11 - g01) * ux
    return (a + (b - a) * uy).astype(np.float32)


def periodic_fbm(size, base_cells, octaves, seed, persistence=0.55):
    total = np.zeros((size, size), dtype=np.float32)
    amp = 1.0
    norm = 0.0
    cells = base_cells
    for o in range(octaves):
        total += amp * periodic_value_noise(size, cells, seed + o * 101)
        norm += amp
        amp *= persistence
        cells *= 2
    total /= norm
    lo, hi = float(total.min()), float(total.max())
    if hi - lo > 1e-6:
        total = (total - lo) / (hi - lo)
    return total


def periodic_blur(arr, sigma):
    """Gaussian blur with wrap-around via FFT (keeps tiling seamless)."""
    fy = np.fft.fftfreq(S)[:, None]
    fx = np.fft.rfftfreq(S)[None, :]
    k = np.exp(-2.0 * (math.pi * sigma) ** 2 * (fx * fx + fy * fy))
    return np.fft.irfft2(np.fft.rfft2(arr) * k, s=arr.shape).astype(np.float32)


def smoothstep(e0, e1, x):
    t = np.clip((x - e0) / (e1 - e0), 0.0, 1.0)
    return t * t * (3.0 - 2.0 * t)


# ----------------------------------------------------------------------------
# Wind-coordinate anisotropic noise (seamless)
# ----------------------------------------------------------------------------


def wind_coords():
    """Return periodic wind-aligned coordinates (u along wind, v across)."""
    yy, xx = np.mgrid[0:S, 0:S]
    u = (WA * xx + WB * yy) % S
    v = (-WB * xx + WA * yy) % S
    return u.astype(np.float32), v.astype(np.float32)


def wind_noise(u, v, cells_along, cells_across, seed):
    """Periodic value noise stretched along wind (u).

    `cells_along` cells span one along-wind period (248.4 px for WA,WB=4,-1),
    `cells_across` cells span one across-wind period (same 248.4 px).
    So along feature size ~= 248.4/cells_along px, across ~= 248.4/cells_across.
    """
    ca = max(2, int(round(cells_along)))
    cb = max(2, int(round(cells_across)))
    gx, gy = np.meshgrid(np.arange(ca), np.arange(cb), indexing="xy")
    g = _hash2(gx, gy, seed)  # shape (cb, ca)
    sx = u * (ca / float(S))
    sy = v * (cb / float(S))
    ix = np.floor(sx).astype(np.int64)
    iy = np.floor(sy).astype(np.int64)
    tx = (sx - ix).astype(np.float32)
    ty = (sy - iy).astype(np.float32)
    tx = tx * tx * (3.0 - 2.0 * tx)
    ty = ty * ty * (3.0 - 2.0 * ty)
    x0 = ix % ca
    x1 = (ix + 1) % ca
    y0 = iy % cb
    y1 = (iy + 1) % cb
    g00 = g[y0, x0]
    g10 = g[y0, x1]
    g01 = g[y1, x0]
    g11 = g[y1, x1]
    a = g00 + (g10 - g00) * tx
    b = g01 + (g11 - g01) * tx
    return (a + (b - a) * ty).astype(np.float32)


def wind_fbm(u, v, cells_along, cells_across, octaves, seed, persistence=0.55):
    total = np.zeros((S, S), dtype=np.float32)
    amp = 1.0
    norm = 0.0
    ca, cb = float(cells_along), float(cells_across)
    for o in range(octaves):
        total += amp * wind_noise(u, v, ca, cb, seed + o * 131)
        norm += amp
        amp *= persistence
        ca *= 2.0
        cb *= 2.0
    total /= norm
    lo, hi = float(total.min()), float(total.max())
    if hi - lo > 1e-6:
        total = (total - lo) / (hi - lo)
    return total


def normalise01(a):
    lo, hi = float(a.min()), float(a.max())
    if hi - lo > 1e-6:
        a = (a - lo) / (hi - lo)
    return a.astype(np.float32)


# ----------------------------------------------------------------------------
# Wrapped stamping
# ----------------------------------------------------------------------------


def _wrap_slices(cx, cy, R_y, R_x):
    ys = (np.arange(cy - R_y, cy + R_y + 1)) % S
    xs = (np.arange(cx - R_x, cx + R_x + 1)) % S
    return np.ix_(ys, xs)


def screen_patch(canvas, cx, cy, kernel):
    R_y = kernel.shape[0] // 2
    R_x = kernel.shape[1] // 2
    idx = _wrap_slices(cx, cy, R_y, R_x)
    cur = canvas[idx]
    canvas[idx] = cur + kernel * (1.0 - cur)


def add_patch(canvas, cx, cy, kernel):
    R_y = kernel.shape[0] // 2
    R_x = kernel.shape[1] // 2
    idx = _wrap_slices(cx, cy, R_y, R_x)
    canvas[idx] += kernel


# ----------------------------------------------------------------------------
# Primitive shapes
# ----------------------------------------------------------------------------


def comet_profile(xx, yy, length, width, intensity, curvature, dx, dy, hp):
    """Wind-aligned comet kernel on local pixel offsets (xx right, yy down)."""
    half_l = 0.5 * length
    u = xx * dx + yy * dy
    v = -xx * dy + yy * dx
    un = u / half_l
    # gentle lateral bend so streaks are not ruler-straight
    v = v - curvature * half_l * (un * un)
    t = (u + half_l) / length
    valid = (t > 0.0) & (t < 1.0)
    t = np.clip(t, 0.0, 1.0)

    # long tapering tail, rounded nose just past the head
    tail = (t / hp) ** 2.3
    nose = (np.clip(1.0 - ((t - hp) / (1.0 - hp)) ** 2, 0.0, 1.0)) ** 0.72
    along = np.where(t < hp, tail, nose)

    half_w = np.maximum(0.40, 0.5 * width * (0.22 + 0.78 * t ** 1.35))
    vn2 = (v / half_w) ** 2
    core = np.exp(-vn2 * 3.4)
    halo = np.exp(-vn2 * 1.15) * 0.34
    k = np.clip(core + halo, 0.0, 1.0) * along * intensity
    return np.where(valid, k, 0.0).astype(np.float32)


def stamp_comet(canvas, rng, cx, cy, length, width, intensity, dx, dy, additive=False):
    curvature = rng.uniform(-0.075, 0.075)
    hp = rng.uniform(0.70, 0.84)
    half_l = 0.5 * length
    R = int(math.ceil(half_l + width * 1.7 + 0.08 * half_l)) + 2
    xs = np.arange(-R, R + 1, dtype=np.float32)
    xx, yy = np.meshgrid(xs, xs, indexing="xy")
    k = comet_profile(xx, yy, length, width, intensity, curvature, dx, dy, hp)
    if additive:
        add_patch(canvas, int(cx), int(cy), k)
    else:
        screen_patch(canvas, int(cx), int(cy), k)


def stamp_dash(canvas, rng, cx, cy, sigma_along, sigma_across, intensity, dx, dy):
    """Elongated spume speck / short dash (additive)."""
    R = int(math.ceil(2.8 * max(sigma_along, sigma_across))) + 2
    xs = np.arange(-R, R + 1, dtype=np.float32)
    xx, yy = np.meshgrid(xs, xs, indexing="xy")
    u = xx * dx + yy * dy
    v = -xx * dy + yy * dx
    k = intensity * np.exp(-0.5 * ((u / sigma_along) ** 2 + (v / sigma_across) ** 2))
    add_patch(canvas, int(cx), int(cy), k.astype(np.float32))


def stamp_lobe(raw, cx, cy, rx, ry, ang, amp):
    """Soft anisotropic lobe added into a raw metaball field."""
    R = int(math.ceil(2.8 * max(rx, ry))) + 2
    xs = np.arange(-R, R + 1, dtype=np.float32)
    xx, yy = np.meshgrid(xs, xs, indexing="xy")
    ca, sa = math.cos(ang), math.sin(ang)
    u = xx * ca + yy * sa
    v = -xx * sa + yy * ca
    k = amp * np.exp(-0.5 * ((u / rx) ** 2 + (v / ry) ** 2))
    add_patch(raw, int(cx), int(cy), k.astype(np.float32))


# ----------------------------------------------------------------------------
# Main build
# ----------------------------------------------------------------------------


def build():
    rng = np.random.default_rng(SEED)
    ang = math.radians(WIND_ANGLE_DEG)
    dx, dy = math.cos(ang), math.sin(ang)       # wind axis (along streak)
    nx, ny = -dy, dx                             # cross-wind axis
    U, V = wind_coords()

    # --- periodic fields -----------------------------------------------------
    cluster = periodic_fbm(S, 3, 4, SEED + 11, persistence=0.55)      # where foam gathers
    fine = periodic_fbm(S, 32, 3, SEED + 23, persistence=0.6)         # breakup / tone
    tone = periodic_fbm(S, 6, 3, SEED + 53, persistence=0.55)         # subtle RGB variation
    mist_n = periodic_fbm(S, 4, 4, SEED + 37, persistence=0.58)
    meander_a = periodic_fbm(S, 5, 3, SEED + 41, persistence=0.55)    # long stream meander
    meander_b = periodic_fbm(S, 9, 3, SEED + 43, persistence=0.55)    # tight fiber meander
    grain = 0.84 + 0.16 * periodic_fbm(S, 96, 2, SEED + 97, persistence=0.55)

    # Meandered cross-wind coordinates keep fibers organic, never ruler-straight.
    V_long = (V + (meander_a - 0.5) * 72.0) % S
    V_tight = (V + (meander_b - 0.5) * 30.0) % S

    def accept(power=1.0, field=None):
        src = cluster if field is None else field
        for _ in range(400):
            x = int(rng.integers(0, S))
            y = int(rng.integers(0, S))
            p = float(smoothstep(0.32, 0.74, src[y, x]))
            if rng.random() < p ** power:
                return x, y
        return int(rng.integers(0, S)), int(rng.integers(0, S))

    # --- 1. wind-combed foam ribbons (long thin filament bands) --------------
    # ~100 px long by ~7 px wide base features, meandering across wind; the
    # upper tail of the field selects thin, torn, wispy ribbons.
    comb_n = wind_fbm(U, V_long, 2.4, 34.0, 3, SEED + 61, persistence=0.52)
    comb_zone = smoothstep(0.32, 0.68, periodic_fbm(S, 4, 3, SEED + 47, persistence=0.55))
    comb = smoothstep(0.54, 0.74, comb_n) * comb_zone
    comb_fib = wind_fbm(U, V_tight, 6.5, 58.0, 2, SEED + 63, persistence=0.5)
    fib_s = wind_fbm(U, V_tight, 12.0, 96.0, 2, SEED + 71, persistence=0.5)  # ~21 px x 2.6 px threads
    comb *= smoothstep(0.10, 0.56, comb_fib) * (
        0.52 + 0.36 * smoothstep(0.60, 0.86, comb_n) + 0.20 * smoothstep(0.22, 0.80, fib_s))
    comb = np.clip(comb, 0.0, 0.95)

    # --- 2. comet streaks (8-14:1 elongated, tapering tails) -----------------
    raw_streaks = np.zeros((S, S), dtype=np.float32)
    layers = [
        # (count, len_lo, len_hi, ratio_lo, ratio_hi, int_lo, int_hi)
        (58, 66.0, 140.0, 9.5, 14.0, 0.44, 0.78),
        (128, 32.0, 70.0, 8.8, 13.0, 0.36, 0.68),
        (230, 13.0, 32.0, 8.0, 12.0, 0.32, 0.62),
    ]
    for count, l_lo, l_hi, r_lo, r_hi, i_lo, i_hi in layers:
        for _ in range(count):
            cx, cy = accept(0.85)
            length = rng.uniform(l_lo, l_hi)
            width = float(np.clip(length / rng.uniform(r_lo, r_hi), 1.3, 8.2))
            stamp_comet(raw_streaks, rng, cx, cy, length, width, rng.uniform(i_lo, i_hi), dx, dy, additive=True)

    # --- 3. torn foam patches (small, shredded, lacy - no big blobs) ---------
    cap_raw = np.zeros((S, S), dtype=np.float32)
    cap_centers = []
    caps = [
        # (count, len_lo, len_hi, wid_lo, wid_hi, lobes_lo, lobes_hi)
        (34, 42.0, 92.0, 7.5, 14.5, 5, 8),
        (58, 22.0, 46.0, 5.2, 9.8, 4, 7),
        (50, 9.0, 22.0, 3.2, 6.2, 3, 5),
    ]
    for count, l_lo, l_hi, w_lo, w_hi, n_lo, n_hi in caps:
        for _ in range(count):
            cx, cy = accept(0.95)
            clen = rng.uniform(l_lo, l_hi)
            cwid = rng.uniform(w_lo, w_hi)
            nlobes = int(rng.integers(n_lo, n_hi + 1))
            cap_centers.append((cx, cy, clen, cwid))
            d_ang = ang + rng.normal(0.0, math.radians(6.0))
            ldx, ldy = math.cos(d_ang), math.sin(d_ang)
            lnx, lny = -ldy, ldx
            bend = rng.uniform(-0.22, 0.22) * clen * rng.choice([-1.0, 1.0])
            wave = rng.uniform(0.0, 2.0) * math.pi
            wave_amp = rng.uniform(0.0, 0.20) * cwid
            lobe_rx = max(2.2, (clen / nlobes) * 1.55)
            for j in range(nlobes):
                if 0 < j < nlobes - 1 and rng.random() < 0.12:
                    continue  # torn gap in the patch
                s = (j + rng.uniform(0.15, 0.85)) / nlobes
                env = math.sin(math.pi * s) ** 0.55
                along = (s - 0.5) * clen
                lat = bend * ((s - 0.5) * 2.0) ** 2
                lat += wave_amp * math.sin(wave + s * 5.6)
                lat += rng.normal(0.0, 0.20) * cwid * (0.4 + 0.6 * env)
                px = cx + ldx * along + lnx * lat
                py = cy + ldy * along + lny * lat
                rx = max(2.2, lobe_rx * rng.uniform(0.9, 1.45))
                ry = max(1.7, cwid * 0.42 * rng.uniform(0.55, 0.92) * (0.55 + 0.45 * env))
                ang_l = d_ang + rng.uniform(-0.28, 0.28)
                stamp_lobe(cap_raw, px, py, rx, ry, ang_l, rng.uniform(0.86, 1.14))
            # trailing foam comets streaming downwind behind the patch
            for _ in range(int(rng.integers(1, 4))):
                tlen = clen * rng.uniform(0.7, 1.8)
                twid = float(np.clip(cwid * rng.uniform(0.12, 0.24), 1.7, 4.4))
                lat_off = rng.normal(0.0, 0.22) * cwid
                back = 0.5 * clen + 0.5 * tlen
                tcx = cx - dx * back + nx * lat_off
                tcy = cy - dy * back + ny * lat_off
                stamp_comet(raw_streaks, rng, tcx, tcy, tlen, twid, rng.uniform(0.30, 0.58), dx, dy, additive=True)

    # --- feather / comb the comet field with wind-aligned fiber noise --------
    fib_m = wind_fbm(U, V_tight, 8.0, 62.0, 2, SEED + 67, persistence=0.5)
    fib_l = wind_fbm(U, V_tight, 4.0, 38.0, 2, SEED + 69, persistence=0.5)
    streaks = raw_streaks * (0.46 + 0.40 * smoothstep(0.22, 0.80, fib_m)
                             + 0.30 * smoothstep(0.22, 0.80, fib_s))
    # soft threshold tears low-alpha edges into feathery wind-aligned filaments
    streaks = smoothstep(0.035, 0.56, streaks + (fib_l - 0.5) * 0.20
                         + (fib_s - 0.5) * 0.14 + (fine - 0.5) * 0.02)
    streaks = np.clip(streaks * 1.04, 0.0, 0.96)

    # --- torn patch shaping --------------------------------------------------
    cap_raw = periodic_blur(cap_raw, 0.9)
    # Fractal wind-aligned tear field. Subtracting its midpoint keeps the
    # threshold percolation-style: patch interiors keep thick foam, fringes
    # dissolve into ragged lacy fingers, and empty water can never ghost-spawn
    # (max noise lift 0.42 + 0.07 stays below the 0.62 threshold base).
    tear = wind_fbm(U, V_tight, 6.0, 40.0, 3, SEED + 73, persistence=0.58)
    tear_fine = wind_fbm(U, V_tight, 14.0, 78.0, 2, SEED + 75, persistence=0.5)
    field = cap_raw + 0.95 * (tear - 0.56) + 0.14 * (tear_fine - 0.5)
    body = smoothstep(0.62, 0.80, field)
    # combed fiber erosion: fine wind threads + broader streams + frayed rim
    combed = 0.60 * fib_s + 0.40 * fib_m
    fthr = 0.06 + 0.60 * (1.0 - combed) + 0.06 * (1.0 - fine)
    body = smoothstep(fthr, fthr + 0.30, body)

    # delicate irregular lace holes: two cross-scale wind noises + fine wobble
    lace_a = wind_fbm(U, V_tight, 16.0, 74.0, 2, SEED + 79, persistence=0.55)
    lace_b = wind_fbm(U, (V + (meander_b - 0.5) * 64.0) % S, 26.0, 36.0, 2, SEED + 81, persistence=0.55)
    lace = normalise01(0.55 * lace_a + 0.45 * lace_b)
    hole_zone = smoothstep(0.40, 0.66, periodic_fbm(S, 17, 2, SEED + 83, persistence=0.55))
    hole_fine = periodic_fbm(S, 44, 2, SEED + 85, persistence=0.55)
    holes_big = smoothstep(0.535, 0.60, lace + (hole_fine - 0.5) * 0.12) * hole_zone
    # tiny elongated pores only inside laced zones (lace depth, never dots)
    pin = (smoothstep(0.64, 0.72, wind_fbm(U, V_tight, 30.0, 108.0, 2, SEED + 87, persistence=0.5))
           * smoothstep(0.42, 0.68, hole_zone))
    holes = np.maximum(holes_big, 0.70 * pin)
    deep = smoothstep(0.30, 1.05, cap_raw)
    holes_eff = holes * (0.42 + 0.58 * deep)
    sheet = body * (1.0 - 0.93 * holes_eff)
    density = (0.62 + 0.22 * smoothstep(0.16, 0.78, fib_l)
               + 0.22 * smoothstep(0.22, 0.80, fib_s)) * grain
    patches = sheet * density

    # sparse bright cores only where the raw foam is thickest and un-holed
    core_env = (smoothstep(1.10, 1.95, cap_raw)
                * (1.0 - holes_eff) * smoothstep(0.34, 0.70, tear) * smoothstep(0.30, 0.70, combed))
    patches = np.clip(patches * (0.82 + 0.36 * core_env), 0.0, 0.995)

    # --- 4. spindrift flecks: short wind dashes and specks -------------------
    raw_flecks = np.zeros((S, S), dtype=np.float32)
    n_fleck = 940
    for i in range(n_fleck):
        if i % 5 < 3 and cap_centers:
            ccx, ccy, clen, cwid = cap_centers[int(rng.integers(0, len(cap_centers)))]
            along = rng.normal(-0.15 * clen, 0.6 * clen)
            lat = rng.normal(0.0, 0.5 * cwid + 4.0)
            px = int(round(ccx + dx * along + nx * lat + rng.normal(0, 10)))
            py = int(round(ccy + dy * along + ny * lat + rng.normal(0, 10)))
        else:
            px, py = accept(0.85)
        if i % 4 == 0:
            stamp_dash(raw_flecks, rng, px, py, rng.uniform(1.2, 2.8), rng.uniform(0.55, 0.95),
                       rng.uniform(0.55, 0.95), dx, dy)
        else:
            length = rng.uniform(3.6, 13.0)
            width = rng.uniform(1.0, 1.9)
            stamp_comet(raw_flecks, rng, px, py, length, width, rng.uniform(0.65, 1.15), dx, dy, additive=True)
    flecks = smoothstep(0.04, 0.48, raw_flecks + (fib_m - 0.5) * 0.05)
    flecks = np.clip(flecks * 0.90, 0.0, 0.94)

    # --- 5. faint wispy haze only in the densest foam bands -------------------
    halo = periodic_blur(np.clip(raw_streaks + 0.8 * comb, 0.0, 2.0), 7.0)
    halo = halo / (float(np.percentile(halo, 99.5)) + 1e-6)
    wisp = (smoothstep(0.42, 0.92, halo) * smoothstep(0.40, 0.72, mist_n)
            * smoothstep(0.30, 0.70, comb_zone) * (0.55 + 0.45 * fine) * 0.075)
    wisp = np.clip(wisp, 0.0, 0.09)

    # --- 6. assemble via screen blending -------------------------------------
    foam = np.zeros((S, S), dtype=np.float32)
    for layer in (wisp, comb, streaks, patches, flecks):
        foam = foam + layer * (1.0 - foam)
    foam = np.clip(foam, 0.0, 1.0)

    # cut faint film so large open-water areas are truly transparent
    foam = np.where(foam < ALPHA_CUT, 0.0, foam)
    foam = np.where(foam > 0.0, (foam - ALPHA_CUT) / (1.0 - ALPHA_CUT), 0.0)
    alpha = np.clip(foam, 0.0, 1.0)

    # --- 7. RGB: #E8EDEF with slight off-white variation only on foam -------
    a_blend = np.clip(alpha * 5.0, 0.0, 1.0)
    mod = 1.0 + (tone - 0.5) * 0.07 * a_blend + (fine - 0.5) * 0.03 * a_blend
    rgb = np.clip(BASE_RGB[None, None, :] * mod[..., None], 0.0, 255.0)

    alpha_u8 = np.round(alpha * 255.0).astype(np.uint8)
    rgb_u8 = np.round(rgb).astype(np.uint8)
    # bleed exact base RGB into fully transparent pixels (mip-safe)
    rgb_u8[alpha_u8 == 0] = BASE_RGB.astype(np.uint8)

    rgba = np.dstack([rgb_u8, alpha_u8])
    Image.fromarray(rgba, mode="RGBA").save(OUT_MAIN, optimize=True)

    # --- 8. 2x2 tiled preview on dark navy slate -----------------------------
    af = alpha_u8.astype(np.float32) / 255.0
    comp = rgb_u8.astype(np.float32) * af[..., None] + BG_RGB[None, None, :] * (1.0 - af[..., None])
    comp_u8 = np.round(np.clip(comp, 0, 255)).astype(np.uint8)
    tiled = np.tile(comp_u8, (2, 2, 1))
    Image.fromarray(tiled, mode="RGB").save(OUT_PREVIEW, optimize=True)

    # --- stats ---------------------------------------------------------------
    af_full = rgba[..., 3].astype(np.float32) / 255.0
    nonzero = af_full > 0
    stats = {
        "size": f"{rgba.shape[1]}x{rgba.shape[0]}, mode RGBA",
        "alpha_zero_pct": 100.0 * float(np.mean(alpha_u8 == 0)),
        "alpha_gt_0_85_pct": 100.0 * float(np.mean(af_full > 0.85)),
        "alpha_ge_0_5_pct": 100.0 * float(np.mean(af_full >= 0.5)),
        "nonzero_mean_alpha": float(af_full[nonzero].mean()) if nonzero.any() else 0.0,
        "nonzero_count": int(nonzero.sum()),
        "rgb_min": [int(rgb_u8[..., c].min()) for c in range(3)],
        "rgb_max": [int(rgb_u8[..., c].max()) for c in range(3)],
        "rgb_base": "#%02X%02X%02X" % tuple(BASE_RGB.astype(int)),
        "rgb_at_alpha0_unique": int(len(np.unique(rgb_u8[alpha_u8 == 0].reshape(-1, 3), axis=0))),
        "seam_h_vs_interior_x": [round(float(np.mean(np.abs(af_full[:, 0] - af_full[:, -1]))), 4),
                                 round(float(np.mean(np.abs(af_full[:, 1] - af_full[:, 0]))), 4)],
        "seam_v_vs_interior_y": [round(float(np.mean(np.abs(af_full[0, :] - af_full[-1, :]))), 4),
                                 round(float(np.mean(np.abs(af_full[1, :] - af_full[0, :]))), 4)],
    }
    return stats


if __name__ == "__main__":
    st = build()
    print(f"Wrote {OUT_MAIN} ({OUT_MAIN.stat().st_size / 1024:.1f} KB)")
    print(f"Wrote {OUT_PREVIEW} ({OUT_PREVIEW.stat().st_size / 1024:.1f} KB)")
    for k, v in st.items():
        print(f"  {k}: {v}")
