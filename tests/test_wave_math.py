#!/usr/bin/env python3
"""Reference numerical tests for src/shared/OceanWaves.luau.

This file intentionally has no third-party dependencies.  It ports the wave
generator and Gerstner sampler from OceanWaves.luau -- including the 32-bit
LCG, JONSWAP weights, cos^(2s) directional sampling, steepness budget,
shallow-water dispersion/shoaling, fixed-point inversion + Newton polish, and
Jacobian/foam calculation -- so the physics can be checked with plain Python.

Run:  python tests/test_wave_math.py
Exit code is 0 only when every check passes.
"""

from __future__ import annotations

import math
import sys
import traceback

# ---------------------------------------------------------------------------
# Shared constants (must match OceanWaves.luau)
# ---------------------------------------------------------------------------

GRAVITY = 35.0357  # studs / s^2 (9.81 m/s^2 at 0.28 m per stud)
TWO_PI = 2.0 * math.pi
RNG_MODULUS = 4294967296.0
RNG_MULTIPLIER = 1664525.0
RNG_INCREMENT = 1013904223.0

DEFAULT_PRESET = "normal"
DEFAULT_SEED = 74021
DEFAULT_WAVE_COUNT = 8
DEFAULT_WIND_DIRECTION = 0.47  # radians; 0 = +X, pi/2 = +Z
DEFAULT_BASE_AMPLITUDE = 2.1   # sum of component amplitudes at scale 1, studs
DEFAULT_SEA_DEPTH = 1000.0     # deep water for all supported wavelengths
DEFAULT_MAX_STEEPNESS = 0.96
HARD_MAX_STEEPNESS = 0.98
DEFAULT_PER_WAVE_STEEPNESS_CAP = 0.25
DEFAULT_SHOAL_TRANSITION = 2.0  # k*d at which shoaling begins (tanh transition)
DEFAULT_ITERATIONS = 3
MAX_SOLVER_ITERATIONS = 20
MAX_POLISH_STEPS = 2
POLISH_RESIDUAL_TOLERANCE = 1.0e-6
HEIGHT_CONFIDENCE_RESIDUAL = 0.25

SPREAD_S_MIN = 1.5
SPREAD_S_MAX = 14.0
SPREAD_FREQ_FLOOR = 0.7
DIRECTION_MAX_ATTEMPTS = 64

GROUPS = (
    ("long", 60.0, 200.0),
    ("mid", 18.0, 50.0),
    ("short", 3.5, 12.0),
)

# Each preset defines a sea state.  Count/amplitude mixes are fractions:
#   (long swell, mid waves, short chop); they sum to 1.
# windSpeed is in studs/s (1 m/s ~= 3.571 studs/s).
# JONSWAP peak frequency is represented by peakWavelength:
#   omega_p = sqrt(g * 2*pi / peakWavelength).
PRESETS = {
    "calm": {
        "windSpeed": 20.0,
        "gamma": 3.6,
        "steepness": 0.52,
        "amplitudeScale": 0.45,
        "timeScale": 0.90,
        "peakWavelength": 140.0,
        "foamThreshold": 0.68,
        "foamFalloff": 0.22,
        "countMix": (0.50, 0.30, 0.20),
        "ampMix": (0.66, 0.24, 0.10),
        "directionalSpreadPeak": 8.0,
        "maxShoalGain": 1.40,
        "shoalSteepnessBoost": 0.25,
    },
    "normal": {
        "windSpeed": 34.0,
        "gamma": 3.3,
        "steepness": 0.64,
        "amplitudeScale": 1.0,
        "timeScale": 1.0,
        "peakWavelength": 115.0,
        "foamThreshold": 0.72,
        "foamFalloff": 0.26,
        "countMix": (0.375, 0.375, 0.25),
        "ampMix": (0.58, 0.27, 0.15),
        "directionalSpreadPeak": 5.0,
        "maxShoalGain": 1.55,
        "shoalSteepnessBoost": 0.35,
    },
    "stormy": {
        "windSpeed": 58.0,
        "gamma": 2.4,
        "steepness": 0.78,
        "amplitudeScale": 1.75,
        "timeScale": 1.12,
        "peakWavelength": 135.0,
        "foamThreshold": 0.80,
        "foamFalloff": 0.30,
        "countMix": (0.30, 0.35, 0.35),
        "ampMix": (0.46, 0.29, 0.25),
        "directionalSpreadPeak": 3.2,
        "maxShoalGain": 1.70,
        "shoalSteepnessBoost": 0.45,
    },
}


# ---------------------------------------------------------------------------
# Small helpers
# ---------------------------------------------------------------------------

def clamp(value: float, low: float, high: float) -> float:
    return low if value < low else high if value > high else value


def smoothstep01(value: float) -> float:
    x = clamp(value, 0.0, 1.0)
    return x * x * (3.0 - 2.0 * x)


def finite_or(value, fallback: float) -> float:
    if value is None:
        return fallback
    try:
        number = float(value)
    except (TypeError, ValueError):
        return fallback
    if not math.isfinite(number):
        return fallback
    return number


def v_add(a, b):
    return (a[0] + b[0], a[1] + b[1], a[2] + b[2])


def v_sub(a, b):
    return (a[0] - b[0], a[1] - b[1], a[2] - b[2])


def v_scale(a, s):
    return (a[0] * s, a[1] * s, a[2] * s)


def v_dot(a, b):
    return a[0] * b[0] + a[1] * b[1] + a[2] * b[2]


def v_cross(a, b):
    return (
        a[1] * b[2] - a[2] * b[1],
        a[2] * b[0] - a[0] * b[2],
        a[0] * b[1] - a[1] * b[0],
    )


def v_len(a):
    return math.sqrt(v_dot(a, a))


def v_unit(a):
    length = v_len(a)
    if length <= 0.0:
        return (0.0, 0.0, 0.0)
    return (a[0] / length, a[1] / length, a[2] / length)


def v_dist(a, b):
    return v_len(v_sub(a, b))


def wrap_angle(angle: float) -> float:
    return math.atan2(math.sin(angle), math.cos(angle))


# ---------------------------------------------------------------------------
# Deterministic PRNG (32-bit LCG, identical in Luau)
# ---------------------------------------------------------------------------

class LCG:
    """Numerical Recipes LCG.  All intermediate products stay below 2^53."""

    __slots__ = ("state",)

    def __init__(self, seed: float):
        state = int(math.floor(finite_or(seed, DEFAULT_SEED))) % 4294967296
        self.state = state

    def next(self) -> float:
        self.state = int((RNG_MULTIPLIER * self.state + RNG_INCREMENT) % RNG_MODULUS)
        return self.state / RNG_MODULUS


def allocate_group_counts(n: int, mix) -> list[int]:
    """Largest-remainder allocation; ties go to earlier groups."""
    counts = [0, 0, 0]
    fracs = [0.0, 0.0, 0.0]
    used = 0
    for i in range(3):
        raw = mix[i] * n
        floor = math.floor(raw)
        counts[i] = floor
        fracs[i] = raw - floor
        used += floor
    remaining = n - used
    while remaining > 0:
        best = 0
        for i in range(1, 3):
            if fracs[i] > fracs[best] + 1.0e-12:
                best = i
        counts[best] += 1
        fracs[best] = -1.0
        remaining -= 1
    for i in range(3):
        if counts[i] < 1:
            donor = 0
            for j in range(1, 3):
                if counts[j] > counts[donor]:
                    donor = j
            counts[donor] -= 1
            counts[i] += 1
    return counts


# ---------------------------------------------------------------------------
# JONSWAP spectrum + directional distribution
# ---------------------------------------------------------------------------

def jonswap_shape(r: float, gamma: float) -> float:
    """JONSWAP frequency shape S(r) / (omega_p^-5 scaling constant).

    r = omega / omega_p.  The factor exp(-1.25*r^-4) is the
    Pierson-Moskowitz base; gamma^peak gives JONSWAP peak enhancement.
    gamma = 1 therefore reproduces Pierson-Moskowitz.
    """
    sigma = 0.07 if r <= 1.0 else 0.09
    offset = r - 1.0
    peak = math.exp(-(offset * offset) / (2.0 * sigma * sigma))
    base = (r ** -5.0) * math.exp(-1.25 * (r ** -4.0))
    return base * (gamma ** peak)


def sample_direction_offset(rng: LCG, spread_s: float) -> float:
    """Rejection sample delta from p(delta) proportional to cos(delta/2)^(2s).

    delta is in [-pi, pi).  cos^(2s)(delta/2) = ((1 + cos(delta))/2)^s,
    whose maximum is 1 at delta = 0, so it is a valid rejection envelope.
    """
    delta = 0.0
    accepted = False
    for _ in range(DIRECTION_MAX_ATTEMPTS):
        u = rng.next()
        v = rng.next()
        delta = (u * 2.0 - 1.0) * math.pi
        probability = ((1.0 + math.cos(delta)) * 0.5) ** spread_s
        if v <= probability:
            accepted = True
            break
    if not accepted:
        delta = delta / (1.0 + math.sqrt(spread_s))
    return delta


# ---------------------------------------------------------------------------
# Config resolution + wave-set builder
# ---------------------------------------------------------------------------

def copy_depth_grid(grid):
    if grid is None:
        return None
    return {
        "values": [list(row) for row in grid["values"]],
        "originX": grid.get("originX"),
        "originZ": grid.get("originZ"),
        "cellSize": grid.get("cellSize"),
        "outsideDepth": grid.get("outsideDepth"),
    }


def resolve_config(preset: str = DEFAULT_PRESET, opts=None) -> dict:
    opts = opts or {}
    key = str(preset).lower()
    if key not in PRESETS:
        raise ValueError(f"unknown preset {preset!r}; expected calm, normal, stormy")
    p = PRESETS[key]

    max_steepness = clamp(
        finite_or(opts.get("maxSteepness"), DEFAULT_MAX_STEEPNESS),
        0.05,
        HARD_MAX_STEEPNESS,
    )
    wind_speed = max(0.001, finite_or(opts.get("windSpeed"), p["windSpeed"]))
    wind_ratio = wind_speed / p["windSpeed"]
    default_spread_peak = p["directionalSpreadPeak"] / math.sqrt(max(wind_ratio, 1.0e-3))
    spread_peak = clamp(
        finite_or(opts.get("directionalSpreadPeak"), default_spread_peak),
        1.0,
        14.0,
    )
    wave_count = int(
        clamp(
            math.floor(finite_or(opts.get("waveCount"), DEFAULT_WAVE_COUNT) + 0.5),
            6,
            10,
        )
    )
    seed = int(math.floor(finite_or(opts.get("seed"), DEFAULT_SEED))) % 4294967296

    return {
        "preset": key,
        # Generation inputs
        "seed": seed,
        "waveCount": wave_count,
        "windDirection": finite_or(opts.get("windDirection"), DEFAULT_WIND_DIRECTION),
        "windSpeed": wind_speed,
        "gamma": clamp(finite_or(opts.get("gamma"), p["gamma"]), 1.0, 10.0),
        "steepness": clamp(
            finite_or(opts.get("steepness"), p["steepness"]),
            0.0,
            max_steepness,
        ),
        "amplitudeScale": max(0.0, finite_or(opts.get("amplitudeScale"), p["amplitudeScale"])),
        "timeScale": max(0.0, finite_or(opts.get("timeScale"), p["timeScale"])),
        "seaDepth": max(0.0, finite_or(opts.get("seaDepth"), DEFAULT_SEA_DEPTH)),
        "baseAmplitude": max(0.0, finite_or(opts.get("baseAmplitude"), DEFAULT_BASE_AMPLITUDE)),
        "peakWavelength": clamp(
            finite_or(opts.get("peakWavelength"), p["peakWavelength"]),
            1.0,
            100000.0,
        ),
        "maxSteepness": max_steepness,
        "perWaveSteepnessCap": clamp(
            finite_or(opts.get("perWaveSteepnessCap"), DEFAULT_PER_WAVE_STEEPNESS_CAP),
            0.01,
            0.5,
        ),
        "foamThreshold": clamp(
            finite_or(opts.get("foamThreshold"), p["foamThreshold"]),
            0.0,
            1.0,
        ),
        "foamFalloff": clamp(
            finite_or(opts.get("foamFalloff"), p["foamFalloff"]),
            0.01,
            2.0,
        ),
        "shoalTransition": clamp(
            finite_or(opts.get("shoalTransition"), DEFAULT_SHOAL_TRANSITION),
            0.1,
            20.0,
        ),
        "maxShoalGain": clamp(
            finite_or(opts.get("maxShoalGain"), p["maxShoalGain"]),
            1.0,
            4.0,
        ),
        "shoalSteepnessBoost": clamp(
            finite_or(opts.get("shoalSteepnessBoost"), p["shoalSteepnessBoost"]),
            0.0,
            2.0,
        ),
        "directionalSpreadPeak": spread_peak,
        "depthFunction": opts.get("depthFunction"),
        "depthGrid": copy_depth_grid(opts.get("depthGrid")),
        # Derived values (filled by create_wave_set)
        "maxAmplitude": 0.0,
        "minWavelength": 0.0,
        "maxWavelength": 0.0,
        "actualSteepnessSum": 0.0,
        "groupCounts": [0, 0, 0],
    }


def create_wave_set(preset: str = DEFAULT_PRESET, **opts) -> dict:
    cfg = resolve_config(preset, opts)
    p = PRESETS[cfg["preset"]]
    n = cfg["waveCount"]
    counts = allocate_group_counts(n, p["countMix"])
    cfg["groupCounts"] = list(counts)

    rng = LCG(cfg["seed"])
    omega_peak = math.sqrt(GRAVITY * TWO_PI / cfg["peakWavelength"])
    waves = []

    for group_index, (group_name, lam_min, lam_max) in enumerate(GROUPS):
        count = counts[group_index]
        log_min = math.log(lam_min)
        log_span = math.log(lam_max / lam_min)
        for slot in range(count):
            # Stratified log-uniform wavelength, seeded jitter inside each slot.
            q = (slot + 0.2 + 0.6 * rng.next()) / count
            wavelength = math.exp(log_min + log_span * q)
            wavenumber = TWO_PI / wavelength
            omega_deep = math.sqrt(GRAVITY * wavenumber)
            r = omega_deep / omega_peak

            freq_ratio = max(r, SPREAD_FREQ_FLOOR)
            spread_s = clamp(
                cfg["directionalSpreadPeak"] * (freq_ratio ** -2.0),
                SPREAD_S_MIN,
                SPREAD_S_MAX,
            )
            delta = sample_direction_offset(rng, spread_s)
            phase = rng.next() * TWO_PI

            direction_angle = cfg["windDirection"] + delta
            direction_x = math.cos(direction_angle)
            direction_z = math.sin(direction_angle)
            shape = jonswap_shape(r, cfg["gamma"])
            spectral_weight = math.sqrt(shape * max(r, 1.0e-9))

            waves.append(
                {
                    "index": len(waves) + 1,
                    "group": group_name,
                    "groupIndex": group_index,
                    "slot": slot + 1,
                    "wavelength": wavelength,
                    "wavenumber": wavenumber,
                    "frequencyRatio": r,
                    "amplitude": 0.0,
                    "directionX": direction_x,
                    "directionZ": direction_z,
                    "directionAngle": math.atan2(direction_z, direction_x),
                    "directionOffset": delta,
                    "spreadS": spread_s,
                    "phase": phase,
                    "angularFrequency": omega_deep,
                    "period": TWO_PI / omega_deep,
                    "spectralWeight": spectral_weight,
                    "Q": 0.0,
                    "steepness": 0.0,
                }
            )

    # 1. Distribute each group's amplitude budget by JONSWAP spectral weight.
    for group_index in range(3):
        weight_sum = 0.0
        for wave in waves:
            if wave["groupIndex"] == group_index:
                weight_sum += wave["spectralWeight"]
        group_amplitude = (
            cfg["amplitudeScale"] * cfg["baseAmplitude"] * p["ampMix"][group_index]
        )
        count = counts[group_index]
        fallback_share = 1.0 / count if count > 0 else 0.0
        for wave in waves:
            if wave["groupIndex"] == group_index:
                share = wave["spectralWeight"] / weight_sum if weight_sum > 0.0 else fallback_share
                wave["amplitude"] = group_amplitude * share

    # 2. Allocate the steepness budget proportionally to each wave's physical
    #    steepness k*A, then cap each component.  sum(Q_i*k_i*A_i) <= Q <= 1.
    total_physical = 0.0
    for wave in waves:
        total_physical += wave["wavenumber"] * wave["amplitude"]
    steepness_sum = 0.0
    for wave in waves:
        physical = wave["wavenumber"] * wave["amplitude"]
        if total_physical > 1.0e-12 and physical > 1.0e-12 and cfg["steepness"] > 0.0:
            raw_steepness = cfg["steepness"] * physical / total_physical
            steepness = min(raw_steepness, cfg["perWaveSteepnessCap"])
            wave["steepness"] = steepness
            wave["Q"] = steepness / physical
        else:
            wave["steepness"] = 0.0
            wave["Q"] = 0.0
        steepness_sum += wave["steepness"]

    cfg["maxAmplitude"] = max(wave["amplitude"] for wave in waves)
    cfg["minWavelength"] = min(wave["wavelength"] for wave in waves)
    cfg["maxWavelength"] = max(wave["wavelength"] for wave in waves)
    cfg["actualSteepnessSum"] = steepness_sum

    return {
        "preset": cfg["preset"],
        "seed": cfg["seed"],
        "waveCount": cfg["waveCount"],
        "config": cfg,
        "waves": waves,
        "maxAmplitude": cfg["maxAmplitude"],
        "minWavelength": cfg["minWavelength"],
        "maxWavelength": cfg["maxWavelength"],
        "steepnessSum": steepness_sum,
    }


def set_depth_at(wave_set: dict, depth_function):
    wave_set["config"]["depthFunction"] = depth_function
    return wave_set


# ---------------------------------------------------------------------------
# Depth field + Gerstner evaluator
# ---------------------------------------------------------------------------

def sample_depth_grid(grid: dict, x: float, z: float, fallback: float) -> float:
    values = grid["values"]
    rows = len(values)
    if rows == 0:
        return fallback
    cols = len(values[0])
    if cols == 0:
        return fallback
    cell = grid.get("cellSize")
    if cell is None or cell <= 0.0:
        cell = 1.0
    origin_x = grid.get("originX")
    if origin_x is None:
        origin_x = 0.0
    origin_z = grid.get("originZ")
    if origin_z is None:
        origin_z = 0.0
    gx = (x - origin_x) / cell
    gz = (z - origin_z) / cell
    if gx < 0.0 or gz < 0.0 or gx > cols - 1 or gz > rows - 1:
        outside = grid.get("outsideDepth")
        if outside is not None:
            outside = finite_or(outside, fallback)
            return max(0.0, outside)
        return fallback
    x0 = math.floor(gx)
    z0 = math.floor(gz)
    x1 = min(x0 + 1, cols - 1)
    z1 = min(z0 + 1, rows - 1)
    tx = gx - x0
    tz = gz - z0
    v00 = values[z0][x0]
    v10 = values[z0][x1]
    v01 = values[z1][x0]
    v11 = values[z1][x1]
    depth = (v00 * (1.0 - tx) + v10 * tx) * (1.0 - tz) + (
        v01 * (1.0 - tx) + v11 * tx
    ) * tz
    return max(0.0, depth)


def resolve_depth(cfg: dict, x: float, z: float) -> float:
    depth_function = cfg.get("depthFunction")
    if depth_function is not None:
        depth = depth_function(x, z)
        if depth is None or not math.isfinite(depth):
            return cfg["seaDepth"]
        return max(0.0, depth)
    grid = cfg.get("depthGrid")
    if grid is not None:
        return sample_depth_grid(grid, x, z, cfg["seaDepth"])
    return cfg["seaDepth"]


def evaluate(
    wave_set: dict,
    base_x: float,
    base_z: float,
    t: float,
    need_normal: bool = False,
    need_velocity: bool = False,
    need_horizontal_jacobian: bool = False,
) -> dict:
    """Evaluate Gerstner displacement and requested derivatives at base XZ."""
    cfg = wave_set["config"]
    waves = wave_set["waves"]
    depth = resolve_depth(cfg, base_x, base_z)
    t_scaled = t * cfg["timeScale"]
    transition = cfg["shoalTransition"]
    base_steepness_sum = wave_set["steepnessSum"]

    # Pass 1: compute the budget scale only when at least one wave feels bottom.
    raw_steepness_sum = 0.0
    max_shoal = 0.0
    any_shoal = False
    for wave in waves:
        kd = wave["wavenumber"] * depth
        if kd < transition:
            shoal = smoothstep01(1.0 - kd / transition)
            amp_gain = 1.0 + (cfg["maxShoalGain"] - 1.0) * shoal
            steep_gain = 1.0 + cfg["shoalSteepnessBoost"] * shoal
            raw_steepness_sum += wave["steepness"] * amp_gain * steep_gain
            if shoal > max_shoal:
                max_shoal = shoal
            any_shoal = True
        else:
            raw_steepness_sum += wave["steepness"]

    steepness_scale = 1.0
    if any_shoal and raw_steepness_sum > 0.0 and max_shoal > 0.0:
        allowed = base_steepness_sum + (cfg["maxSteepness"] - base_steepness_sum) * max_shoal
        if raw_steepness_sum > allowed:
            steepness_scale = allowed / raw_steepness_sum

    disp_x = disp_y = disp_z = 0.0
    yx = yz = 0.0
    xx = zz = 1.0
    xz = zx = 0.0
    vx = vy = vz = 0.0
    steepness_sum_eff = 0.0
    max_wave_steepness = 0.0
    want_horizontal = need_normal or need_horizontal_jacobian

    for wave in waves:
        k = wave["wavenumber"]
        kd = k * depth
        amplitude = wave["amplitude"]
        steepness = wave["steepness"]
        if kd < transition:
            shoal = smoothstep01(1.0 - kd / transition)
            amp_gain = 1.0 + (cfg["maxShoalGain"] - 1.0) * shoal
            steep_gain = 1.0 + cfg["shoalSteepnessBoost"] * shoal
            amplitude *= amp_gain
            steepness = min(
                steepness * amp_gain * steep_gain * steepness_scale,
                cfg["perWaveSteepnessCap"],
            )
        elif steepness_scale < 1.0:
            # The budget scale applies to every component so the total stays
            # <= allowed even when some waves are still in deep water.
            steepness = min(steepness * steepness_scale, cfg["perWaveSteepnessCap"])
        if steepness > max_wave_steepness:
            max_wave_steepness = steepness
        steepness_sum_eff += steepness
        horizontal = steepness / k
        if kd >= 20.0:
            omega = wave["angularFrequency"]
        else:
            omega = math.sqrt(GRAVITY * k * math.tanh(kd))
        theta = (
            k * (wave["directionX"] * base_x + wave["directionZ"] * base_z)
            - omega * t_scaled
            + wave["phase"]
        )
        sin_theta = math.sin(theta)
        cos_theta = math.cos(theta)
        disp_x += horizontal * wave["directionX"] * cos_theta
        disp_y += amplitude * sin_theta
        disp_z += horizontal * wave["directionZ"] * cos_theta

        if want_horizontal:
            sinned = steepness * sin_theta
            dx2 = wave["directionX"] * wave["directionX"]
            dz2 = wave["directionZ"] * wave["directionZ"]
            dxdz = wave["directionX"] * wave["directionZ"]
            xx -= sinned * dx2
            xz -= sinned * dxdz
            zx -= sinned * dxdz
            zz -= sinned * dz2
            if need_normal:
                amp_k_cos = amplitude * k * cos_theta
                yx += amp_k_cos * wave["directionX"]
                yz += amp_k_cos * wave["directionZ"]

        if need_velocity:
            omega_scaled = omega * cfg["timeScale"]
            h_omega_sin = horizontal * omega_scaled * sin_theta
            vx += wave["directionX"] * h_omega_sin
            vz += wave["directionZ"] * h_omega_sin
            vy -= amplitude * omega_scaled * cos_theta

    return {
        "dx": disp_x,
        "dy": disp_y,
        "dz": disp_z,
        "yx": yx,
        "yz": yz,
        "xx": xx,
        "xz": xz,
        "zx": zx,
        "zz": zz,
        "vx": vx,
        "vy": vy,
        "vz": vz,
        "depth": depth,
        "steepnessSum": steepness_sum_eff,
        "maxWaveSteepness": max_wave_steepness,
    }


def basis_from_evaluation(ev: dict):
    """Return geometric basis and Jacobian for the Gerstner surface.

    In Roblox's cross-product convention (x cross z = -y), the +Y normal is
    cross(dP/dz, dP/dx), not cross(dP/dx, dP/dz).
    """
    dPdx = (ev["xx"], ev["yx"], ev["zx"])
    dPdz = (ev["xz"], ev["yz"], ev["zz"])
    normal = v_unit(v_cross(dPdz, dPdx))
    tangent = v_unit(dPdx)
    bitangent = v_unit(dPdz)
    jacobian = ev["xx"] * ev["zz"] - ev["xz"] * ev["zx"]
    return dPdx, dPdz, normal, tangent, bitangent, jacobian


def foam_from_jacobian(jacobian: float, cfg: dict) -> float:
    threshold = cfg["foamThreshold"]
    if jacobian >= threshold or threshold <= 0.0:
        return 0.0
    t = clamp((threshold - jacobian) / max(cfg["foamFalloff"], 1.0e-4), 0.0, 1.0)
    return t * t * (3.0 - 2.0 * t)


def write_sample(
    out: dict | None,
    *,
    base_x: float,
    base_z: float,
    x: float,
    y: float,
    z: float,
    normal,
    tangent,
    bitangent,
    jacobian: float,
    foam_source: float,
    depth: float,
    iterations: int = 0,
    polish_iterations: int = 0,
    residual: float = 0.0,
    height_confidence: float = 1.0,
) -> dict:
    result = out if out is not None else {}
    result.update(
        baseX=base_x,
        baseZ=base_z,
        x=x,
        y=y,
        z=z,
        normal=normal,
        tangent=tangent,
        bitangent=bitangent,
        jacobian=jacobian,
        foamSource=foam_source,
        depth=depth,
        iterations=iterations,
        polishIterations=polish_iterations,
        residual=residual,
        heightConfidence=height_confidence,
    )
    return result


def sample_surface(wave_set: dict, base_x: float, base_z: float, t: float, out=None) -> dict:
    """Sample at Lagrangian base (x,z).  Returns displaced point + basis."""
    cfg = wave_set["config"]
    ev = evaluate(wave_set, base_x, base_z, t, need_normal=True)
    _, _, normal, tangent, bitangent, jacobian = basis_from_evaluation(ev)
    foam = foam_from_jacobian(jacobian, cfg)
    return write_sample(
        out,
        base_x=base_x,
        base_z=base_z,
        x=base_x + ev["dx"],
        y=ev["dy"],
        z=base_z + ev["dz"],
        normal=normal,
        tangent=tangent,
        bitangent=bitangent,
        jacobian=jacobian,
        foam_source=foam,
        depth=ev["depth"],
        iterations=0,
        polish_iterations=0,
        residual=0.0,
        height_confidence=1.0,
    )


# ---------------------------------------------------------------------------
# Eulerian inversion + wrappers
# ---------------------------------------------------------------------------

def resolve_solver_options(opts) -> tuple[int, bool]:
    opts = opts or {}
    iterations = finite_or(opts.get("iterations"), float(DEFAULT_ITERATIONS))
    iterations = int(clamp(math.floor(iterations), 1, MAX_SOLVER_ITERATIONS))
    polish = opts.get("polish")
    if polish is None:
        polish = True
    return iterations, bool(polish)


def invert_horizontal(wave_set: dict, target_x: float, target_z: float, t: float, opts=None):
    """Solve p + D(p) = target by fixed-point passes, then up to 2 Newton steps.

    Fixed point: p <- target - D(p).
    Newton polish uses the analytic horizontal Jacobian of p + D(p); this
    removes the residual contraction error of 3 fixed-point passes at stormy
    steepness.  Disable with opts["polish"] = False.
    """
    iterations, polish = resolve_solver_options(opts)
    px, pz = target_x, target_z
    for _ in range(iterations):
        ev = evaluate(wave_set, px, pz, t, need_normal=False, need_velocity=False)
        px = target_x - ev["dx"]
        pz = target_z - ev["dz"]

    polish_used = 0
    if polish:
        prev_px = px
        prev_pz = pz
        prev_res = math.inf
        for _ in range(MAX_POLISH_STEPS):
            ev = evaluate(
                wave_set, px, pz, t, need_normal=False, need_velocity=False,
                need_horizontal_jacobian=True,
            )
            fx = px + ev["dx"] - target_x
            fz = pz + ev["dz"] - target_z
            residual = math.hypot(fx, fz)
            if polish_used > 0 and residual > prev_res:
                px, pz = prev_px, prev_pz
                polish_used -= 1
                break
            if residual <= POLISH_RESIDUAL_TOLERANCE:
                break
            xx, xz, zx, zz = ev["xx"], ev["xz"], ev["zx"], ev["zz"]
            det = xx * zz - xz * zx
            if abs(det) <= 1.0e-9:
                break
            step_x = (zz * fx - xz * fz) / det
            step_z = (-zx * fx + xx * fz) / det
            prev_px, prev_pz, prev_res = px, pz, residual
            px -= step_x
            pz -= step_z
            polish_used += 1

    return px, pz, iterations, polish_used


def height_confidence_from_residual(residual: float) -> float:
    return clamp(1.0 - residual / HEIGHT_CONFIDENCE_RESIDUAL, 0.0, 1.0)


def get_height(wave_set: dict, x: float, z: float, t: float, opts=None) -> float:
    px, pz, _, _ = invert_horizontal(wave_set, x, z, t, opts)
    ev = evaluate(wave_set, px, pz, t)
    return ev["dy"]


def get_normal(wave_set: dict, x: float, z: float, t: float, opts=None):
    px, pz, _, _ = invert_horizontal(wave_set, x, z, t, opts)
    ev = evaluate(wave_set, px, pz, t, need_normal=True)
    _, _, normal, _, _, _ = basis_from_evaluation(ev)
    return normal


def get_flow(wave_set: dict, x: float, z: float, t: float, opts=None):
    px, pz, _, _ = invert_horizontal(wave_set, x, z, t, opts)
    ev = evaluate(wave_set, px, pz, t, need_velocity=True)
    return (ev["vx"], ev["vy"], ev["vz"])


def get_surface_info(wave_set: dict, x: float, z: float, t: float, opts=None, out=None) -> dict:
    px, pz, iterations, polish_used = invert_horizontal(wave_set, x, z, t, opts)
    sample = sample_surface(wave_set, px, pz, t, out)
    displaced_x, displaced_z = sample["x"], sample["z"]
    residual = math.hypot(displaced_x - x, displaced_z - z)
    sample["x"] = x
    sample["z"] = z
    sample["iterations"] = iterations
    sample["polishIterations"] = polish_used
    sample["residual"] = residual
    sample["heightConfidence"] = height_confidence_from_residual(residual)
    return sample


def get_config(wave_set: dict) -> dict:
    cfg = dict(wave_set["config"])
    cfg["groupCounts"] = list(cfg["groupCounts"])
    cfg["depthGrid"] = copy_depth_grid(cfg.get("depthGrid"))
    return cfg


def list_waves(wave_set: dict) -> list[dict]:
    return [dict(wave) for wave in wave_set["waves"]]


# ---------------------------------------------------------------------------
# Test harness
# ---------------------------------------------------------------------------

class Runner:
    def __init__(self):
        self.passed = 0
        self.failed = 0
        self.failures = []

    def check(self, label: str, condition: bool, detail: str):
        if condition:
            self.passed += 1
            print(f"PASS  {label} :: {detail}")
        else:
            self.failed += 1
            self.failures.append(label)
            print(f"FAIL  {label} :: {detail}")

    def run(self, label: str, fn):
        try:
            fn(self)
        except Exception as exc:  # noqa: BLE001 - test harness reports all failures
            self.failed += 1
            self.failures.append(label)
            print(f"FAIL  {label} :: raised {exc!r}")
            traceback.print_exc()

    def finish(self) -> int:
        total = self.passed + self.failed
        print(f"\nRESULT: {self.passed}/{total} checks passed, {self.failed} failed")
        if self.failed:
            print("FAILED CHECKS: " + ", ".join(self.failures))
            return 1
        return 0


# Shared sample
PRESET_NAMES = ("calm", "normal", "stormy")


def sample_grid():
    xs = (-37.3, 0.0, 11.1, 29.7, 53.2)
    zs = (-41.7, -7.3, 0.0, 18.4, 46.9)
    times = (0.0, 1.7, 5.3, 13.1)
    for x in xs:
        for z in zs:
            for t in times:
                yield x, z, t


def central_difference_basis(ws, x, z, t, h=1.0e-3):
    """Finite-difference dP/dx, dP/dz and Jacobian in base coordinates."""
    evxp = evaluate(ws, x + h, z, t)
    evxm = evaluate(ws, x - h, z, t)
    evzp = evaluate(ws, x, z + h, t)
    evzm = evaluate(ws, x, z - h, t)
    inv = 0.5 / h
    dPdx = (
        (evxp["dx"] - evxm["dx"]) * inv + 1.0,
        (evxp["dy"] - evxm["dy"]) * inv,
        (evxp["dz"] - evxm["dz"]) * inv,
    )
    dPdz = (
        (evzp["dx"] - evzm["dx"]) * inv,
        (evzp["dy"] - evzm["dy"]) * inv,
        (evzp["dz"] - evzm["dz"]) * inv + 1.0,
    )
    normal = v_unit(v_cross(dPdz, dPdx))
    tangent = v_unit(dPdx)
    bitangent = v_unit(dPdz)
    jacobian = dPdx[0] * dPdz[2] - dPdz[0] * dPdx[2]
    return dPdx, dPdz, normal, tangent, bitangent, jacobian


# ---------------------------------------------------------------------------
# Individual checks
# ---------------------------------------------------------------------------

def check_structure(r: Runner):
    ws = create_wave_set("normal")
    ws_again = create_wave_set("normal")
    cfg = ws["config"]
    required_fields = (
        "windDirection", "windSpeed", "gamma", "steepness", "amplitudeScale",
        "timeScale", "seaDepth", "waveCount", "seed", "preset",
        "maxAmplitude", "minWavelength", "maxWavelength",
    )
    missing = [field for field in required_fields if field not in cfg]
    wave_fields = (
        "wavelength", "wavenumber", "amplitude", "directionX", "directionZ",
        "phase", "angularFrequency", "Q", "steepness", "group",
    )
    waves = list_waves(ws)
    waves_again = list_waves(ws_again)
    deterministic = (
        all(waves[i][field] == waves_again[i][field] for i in range(len(waves)) for field in wave_fields)
        and sample_surface(ws, 12.3, -4.5, 2.2)["y"] == sample_surface(ws_again, 12.3, -4.5, 2.2)["y"]
    )
    p1 = sample_surface(ws, 12.3, -4.5, 1.0)
    p2 = sample_surface(ws, 12.3, -4.5, 1.0)
    pure = p1["x"] == p2["x"] and p1["y"] == p2["y"] and p1["normal"] == p2["normal"]
    groups = [w["group"] for w in waves]
    ok = (
        not missing
        and deterministic
        and pure
        and cfg["preset"] == "normal"
        and ws["waveCount"] == 8
        and len(waves) == 8
        and {"long", "mid", "short"}.issubset(set(groups))
        and cfg["maxAmplitude"] == ws["maxAmplitude"]
    )
    r.check(
        "deterministic structure/config",
        ok,
        f"count={len(waves)} groups={cfg['groupCounts']} seed={cfg['seed']} "
        f"maxA={cfg['maxAmplitude']:.4f} lam=[{cfg['minWavelength']:.2f},{cfg['maxWavelength']:.2f}] "
        f"missing={missing}",
    )

    # Different seeds must produce different phases/directions, same constraints.
    ws_b = create_wave_set("normal", seed=991)
    other = [w["phase"] for w in ws_b["waves"]] != [w["phase"] for w in ws["waves"]]
    r.check(
        "seed changes realization",
        other and ws_b["waveCount"] == 8,
        f"seed {cfg['seed']} vs {ws_b['seed']} phase[0]={waves[0]['phase']:.4f} vs {ws_b['waves'][0]['phase']:.4f}",
    )


def check_counts_and_ranges(r: Runner):
    ranges = {"long": (60.0, 200.0), "mid": (18.0, 50.0), "short": (3.5, 12.0)}
    ok = True
    details = []
    for n in (6, 7, 8, 9, 10):
        ws = create_wave_set("normal", waveCount=n)
        counts = ws["config"]["groupCounts"]
        group_counts = {g: 0 for g in ranges}
        in_range = True
        for w in ws["waves"]:
            g = w["group"]
            group_counts[g] += 1
            lo, hi = ranges[g]
            if not (lo <= w["wavelength"] <= hi):
                in_range = False
        ok = ok and sum(counts) == n and all(c >= 1 for c in counts) and in_range
        details.append(f"N={n}:{counts}")
    # Preset mixes differ for N=8.
    mixes = {p: tuple(create_wave_set(p)["config"]["groupCounts"]) for p in PRESET_NAMES}
    ok = ok and len(set(mixes.values())) > 1
    r.check(
        "wave count 6-10 and 3 wavelength groups",
        ok,
        " ".join(details) + f" presetCounts={mixes}",
    )


def check_flat_water(r: Runner):
    ws = create_wave_set("normal", amplitudeScale=0.0, seed=7)
    max_y = max_n_err = max_j_err = max_h = 0.0
    max_foam = 0.0
    all_positive = True
    for x, z, t in sample_grid():
        sample = sample_surface(ws, x * 0.1, z * 0.1, t)
        max_y = max(max_y, abs(sample["y"]))
        max_n_err = max(max_n_err, v_dist(sample["normal"], (0.0, 1.0, 0.0)))
        max_j_err = max(max_j_err, abs(sample["jacobian"] - 1.0))
        max_foam = max(max_foam, sample["foamSource"])
        max_h = max(max_h, abs(get_height(ws, x, z, t)))
        all_positive = all_positive and sample["normal"][1] > 0.0
    ok = (
        max_y < 1.0e-12
        and max_n_err < 1.0e-12
        and max_j_err < 1.0e-12
        and max_h < 1.0e-12
        and max_foam == 0.0
        and all_positive
    )
    r.check(
        "flat zero-amplitude water",
        ok,
        f"max|y|={max_y:.2e} max|normal-(0,1,0)|={max_n_err:.2e} "
        f"max|J-1|={max_j_err:.2e} max|getHeight|={max_h:.2e} maxFoam={max_foam:.2f}",
    )


def check_jonswap_gamma(r: Runner):
    ws_pm = create_wave_set("normal", gamma=1.0)
    ws_j = create_wave_set("normal", gamma=3.3)
    same_geometry = all(
        ws_pm["waves"][i]["wavelength"] == ws_j["waves"][i]["wavelength"]
        and ws_pm["waves"][i]["directionOffset"] == ws_j["waves"][i]["directionOffset"]
        for i in range(len(ws_pm["waves"]))
    )
    long_pm = [w for w in ws_pm["waves"] if w["group"] == "long"]
    long_j = [w for w in ws_j["waves"] if w["group"] == "long"]
    ratio_pm = max(w["amplitude"] for w in long_pm) / min(w["amplitude"] for w in long_pm)
    ratio_j = max(w["amplitude"] for w in long_j) / min(w["amplitude"] for w in long_j)
    peak_j = max(long_j, key=lambda w: w["amplitude"])
    shape_pm_at_peak = jonswap_shape(peak_j["frequencyRatio"], 1.0)
    shape_j_at_peak = jonswap_shape(peak_j["frequencyRatio"], 3.3)
    ok = (
        same_geometry
        and ratio_j > ratio_pm * 1.3
        and shape_j_at_peak > shape_pm_at_peak * 2.0
    )
    r.check(
        "JONSWAP gamma peak enhancement (gamma=1 == PM)",
        ok,
        f"long max/min amp: PM={ratio_pm:.3f}, gamma=3.3={ratio_j:.3f}; "
        f"peak wave lam={peak_j['wavelength']:.2f} r={peak_j['frequencyRatio']:.3f} "
        f"S_pm={shape_pm_at_peak:.4g} S_3.3={shape_j_at_peak:.4g} "
        f"peakA PM={max(w['amplitude'] for w in long_pm):.3f} -> {peak_j['amplitude']:.3f}",
    )


def check_directions(r: Runner):
    wind = 0.83
    ws = create_wave_set("normal", windDirection=wind)
    ws_rot = create_wave_set("normal", windDirection=wind + 1.234)
    offsets = []
    rotated_ok = True
    for w, wr in zip(ws["waves"], ws_rot["waves"]):
        offsets.append(abs(wrap_angle(math.atan2(w["directionZ"], w["directionX"]) - wind)))
        delta_rot = wrap_angle(
            math.atan2(wr["directionZ"], wr["directionX"])
            - math.atan2(w["directionZ"], w["directionX"])
            - 1.234
        )
        rotated_ok = rotated_ok and abs(delta_rot) < 1.0e-9 and abs(w["directionOffset"] - wr["directionOffset"]) < 1.0e-12
    mean_deg = math.degrees(sum(offsets) / len(offsets))
    max_deg = math.degrees(max(offsets))
    within_90 = sum(1 for value in offsets if value <= math.pi / 2.0 + 1.0e-12)
    long_s = [w["spreadS"] for w in ws["waves"] if w["group"] == "long"]
    short_s = [w["spreadS"] for w in ws["waves"] if w["group"] == "short"]
    ok = (
        mean_deg < 50.0
        and within_90 >= len(offsets) - 1
        and rotated_ok
        and (sum(long_s) / len(long_s)) > (sum(short_s) / len(short_s))
    )
    r.check(
        "directions clustered around wind direction",
        ok,
        f"mean|offset|={mean_deg:.1f}deg max={max_deg:.1f}deg within90={within_90}/{len(offsets)} "
        f"meanS long={sum(long_s)/len(long_s):.2f} short={sum(short_s)/len(short_s):.2f} "
        f"rotationInvariant={rotated_ok}",
    )
    # Stormy should be directionally broader than calm at the peak.
    calm_s = create_wave_set("calm")["config"]["directionalSpreadPeak"]
    stormy_s = create_wave_set("stormy")["config"]["directionalSpreadPeak"]
    r.check(
        "wind/sea-state directional spread ordering",
        calm_s > create_wave_set("normal")["config"]["directionalSpreadPeak"] > stormy_s,
        f"spreadPeak calm={calm_s:.2f} normal={create_wave_set('normal')['config']['directionalSpreadPeak']:.2f} stormy={stormy_s:.2f}",
    )


def check_steepness_budget(r: Runner):
    max_sum = 0.0
    max_single = 0.0
    ok = True
    details = []
    for name in PRESET_NAMES:
        ws = create_wave_set(name)
        total = sum(w["steepness"] for w in ws["waves"])
        max_wave = max(w["steepness"] for w in ws["waves"])
        identity_err = max(
            abs(w["Q"] * w["wavenumber"] * w["amplitude"] - w["steepness"]) for w in ws["waves"]
        )
        ok = (
            ok
            and abs(total - ws["steepnessSum"]) < 1.0e-12
            and total <= 1.0 + 1.0e-12
            and total <= ws["config"]["steepness"] + 1.0e-12
            and max_wave <= ws["config"]["perWaveSteepnessCap"] + 1.0e-12
            and identity_err < 1.0e-12
        )
        max_sum = max(max_sum, total)
        max_single = max(max_single, max_wave)
        details.append(f"{name}={total:.4f}")
    # Over-budget input must clamp below 1.
    ws_clamped = create_wave_set("stormy", steepness=2.5, maxSteepness=5.0)
    clamped_sum = ws_clamped["steepnessSum"]
    ok = (
        ok
        and ws_clamped["config"]["maxSteepness"] <= 0.98 + 1.0e-12
        and clamped_sum <= 0.98 + 1.0e-12
        and clamped_sum <= 1.0 + 1.0e-12
    )
    details.append(f"clamped(steepness=2.5)={clamped_sum:.4f}")
    r.check(
        "steepness budget sum(Q*k*A) <= 1 and per-wave cap",
        ok,
        " ".join(details) + f" maxWaveShare={max_single:.4f}",
    )


def check_analytic_finite_difference(r: Runner):
    h = 1.0e-3
    max_normal = max_tangent = max_bitangent = max_jacobian = 0.0
    worst_normal_preset = ""
    for name in PRESET_NAMES:
        ws = create_wave_set(name)
        for x, z, t in sample_grid():
            sample = sample_surface(ws, x, z, t)
            _, _, n_fd, t_fd, b_fd, j_fd = central_difference_basis(ws, x, z, t, h)
            n_err = v_dist(sample["normal"], n_fd)
            if n_err > max_normal:
                max_normal = n_err
                worst_normal_preset = name
            max_tangent = max(max_tangent, v_dist(sample["tangent"], t_fd))
            max_bitangent = max(max_bitangent, v_dist(sample["bitangent"], b_fd))
            max_jacobian = max(max_jacobian, abs(sample["jacobian"] - j_fd))
    ok = max_normal < 1.0e-4 and max_tangent < 1.0e-4 and max_bitangent < 1.0e-4 and max_jacobian < 1.0e-4
    r.check(
        "analytic normal/tangent/bitangent/J match finite differences",
        ok,
        f"h={h:g}: max|dn|={max_normal:.3e} ({worst_normal_preset}) max|dt|={max_tangent:.3e} "
        f"max|db|={max_bitangent:.3e} max|dJ|={max_jacobian:.3e}",
    )


def check_jacobian_and_world_normal(r: Runner):
    ok = True
    min_j = {}
    max_world_normal_err = 0.0
    max_world_j_err = 0.0
    h = 2.0e-3
    for name in PRESET_NAMES:
        ws = create_wave_set(name)
        local_min = math.inf
        for x, z, t in sample_grid():
            sample = sample_surface(ws, x, z, t)
            local_min = min(local_min, sample["jacobian"])
            ok = ok and sample["normal"][1] > 0.0
            if abs(sample["normal"][1]) > 0.0:
                ok = ok and abs(v_len(sample["normal"]) - 1.0) < 1.0e-9
        min_j[name] = local_min
        ok = ok and local_min > 0.0
        # Eulerian world finite differences using getHeight after inversion.
        for x, z, t in ((-18.7, 9.2, 1.1), (24.4, -31.6, 4.7), (7.3, 21.8, 9.4)):
            info = get_surface_info(ws, x, z, t)
            dhdx = (get_height(ws, x + h, z, t) - get_height(ws, x - h, z, t)) / (2.0 * h)
            dhdz = (get_height(ws, x, z + h, t) - get_height(ws, x, z - h, t)) / (2.0 * h)
            n_world = v_unit((-dhdx, 1.0, -dhdz))
            max_world_normal_err = max(max_world_normal_err, v_dist(info["normal"], n_world))
            # Eulerian Jacobian implied by n_world.y: J = n_y * sqrt(...)?  Check sign/positivity only.
            ok = ok and n_world[1] > 0.0
    ok = ok and max_world_normal_err < 5.0e-4
    r.check(
        "Jacobian positive everywhere and +Y normals (base + world FD)",
        ok,
        "minJ " + " ".join(f"{k}={v:.4f}" for k, v in min_j.items())
        + f" maxWorldNormalErr={max_world_normal_err:.3e}",
    )


def check_height_inversion(r: Runner):
    # Solver iterations are clamped to 20 in the reference; 20 pure fixed-point
    # passes leave ~1e-5 stud horizontal residual, plenty for a reference y.
    ref_opts = {"iterations": 20, "polish": False}
    max_height_err = 0.0
    max_residual = 0.0
    max_ref_residual = 0.0
    max_info_x_err = 0.0
    min_confidence = 1.0
    pure3_err = {name: 0.0 for name in PRESET_NAMES}
    iter_errs = {2: 0.0, 3: 0.0, 4: 0.0}
    worst = ""
    for name in PRESET_NAMES:
        ws = create_wave_set(name)
        for x, z, t in sample_grid():
            y3 = get_height(ws, x, z, t)
            y_ref = get_height(ws, x, z, t, ref_opts)
            err = abs(y3 - y_ref)
            if err > max_height_err:
                max_height_err = err
                worst = name
            y_pure3 = get_height(ws, x, z, t, {"iterations": 3, "polish": False})
            pure3_err[name] = max(pure3_err[name], abs(y_pure3 - y_ref))
            for it in (2, 3, 4):
                y_it = get_height(ws, x, z, t, {"iterations": it})
                iter_errs[it] = max(iter_errs[it], abs(y_it - y_ref))
            info = get_surface_info(ws, x, z, t)
            max_residual = max(max_residual, info["residual"])
            max_info_x_err = max(max_info_x_err, abs(info["x"] - x), abs(info["z"] - z))
            min_confidence = min(min_confidence, info["heightConfidence"])
            # Reference residual (pure fixed point) should be tiny.
            px, pz, _, _ = invert_horizontal(ws, x, z, t, ref_opts)
            ev = evaluate(ws, px, pz, t)
            max_ref_residual = max(max_ref_residual, math.hypot(px + ev["dx"] - x, pz + ev["dz"] - z))
    ok = (
        max_height_err < 1.0e-3
        and max_residual < 1.0e-3
        and max_info_x_err == 0.0
        and min_confidence > 0.999
        and max_ref_residual < 1.0e-5
        and max(iter_errs.values()) < 1.0e-3
    )
    r.check(
        "getHeight inversion error < 1e-3 studs (default fixed-point + polish)",
        ok,
        f"maxHeightErr={max_height_err:.3e} ({worst}) maxHorizResidual={max_residual:.3e} "
        f"maxRefResidual(20fp)={max_ref_residual:.3e} minConfidence={min_confidence:.6f} "
        f"iter2/3/4={iter_errs[2]:.2e}/{iter_errs[3]:.2e}/{iter_errs[4]:.2e} "
        f"pure3WithoutPolish calm={pure3_err['calm']:.2e} normal={pure3_err['normal']:.2e} stormy={pure3_err['stormy']:.2e}",
    )


def check_wrappers(r: Runner):
    ws = create_wave_set("normal")
    max_info = max_norm = max_flow = max_surface_consistency = 0.0
    max_y_diff = 0.0
    h = 1.0e-3
    for x, z, t in ((12.3, -4.5, 2.2), (-31.4, 17.8, 6.1), (40.0, 33.3, 0.4)):
        info = get_surface_info(ws, x, z, t)
        n = get_normal(ws, x, z, t)
        h_val = get_height(ws, x, z, t)
        flow = get_flow(ws, x, z, t)
        max_info = max(max_info, info["residual"])
        max_norm = max(max_norm, v_dist(info["normal"], n))
        max_y_diff = max(max_y_diff, abs(info["y"] - h_val))
        max_surface_consistency = max(max_surface_consistency, abs(v_len(info["normal"]) - 1.0))
        # Flow = dP/dt at fixed material point (base coordinates).
        px, pz = info["baseX"], info["baseZ"]
        evp = evaluate(ws, px, pz, t + h, need_normal=True)
        evm = evaluate(ws, px, pz, t - h, need_normal=True)
        vel_fd = (
            (evp["dx"] - evm["dx"]) / (2.0 * h),
            (evp["dy"] - evm["dy"]) / (2.0 * h),
            (evp["dz"] - evm["dz"]) / (2.0 * h),
        )
        max_flow = max(max_flow, v_dist(flow, vel_fd))
        # Pure function: repeated call returns same point.
        again = get_surface_info(ws, x, z, t, out={"scratch": True})
        assert again["scratch"] is True
        max_info = max(max_info, abs(again["y"] - info["y"]) + v_dist(again["normal"], info["normal"]))
    ok = (
        max_info < 1.0e-3
        and max_norm < 1.0e-9
        and max_flow < 1.0e-4
        and max_surface_consistency < 1.0e-9
        and max_y_diff < 1.0e-12
    )
    r.check(
        "getSurfaceInfo/getNormal/getFlow wrappers + preallocated out",
        ok,
        f"maxInfoResidual={max_info:.3e} maxNormalDiff={max_norm:.2e} "
        f"maxFlowVsTimeFD={max_flow:.3e} max|y(info)-getHeight|={max_y_diff:.2e}",
    )


def check_presets_rms(r: Runner):
    analytic = {}
    sampled = {}
    max_crest = {}
    for name in PRESET_NAMES:
        ws = create_wave_set(name)
        sum_a = sum(w["amplitude"] for w in ws["waves"])
        analytic[name] = math.sqrt(0.5 * sum(w["amplitude"] ** 2 for w in ws["waves"]))
        max_crest[name] = sum_a
        total_sq = 0.0
        count = 0
        for ix in range(-8, 9, 2):
            for iz in range(-8, 9, 2):
                total_sq += sum(
                    get_height(ws, ix * 9.3 + 1.3, iz * 10.7 - 2.2, t) ** 2
                    for t in (0.0, 2.4, 7.1)
                )
                count += 3
        sampled[name] = math.sqrt(total_sq / count)
    ordered = analytic["calm"] < analytic["normal"] < analytic["stormy"] and sampled["calm"] < sampled["normal"] < sampled["stormy"]
    normal_crest_ok = 1.2 <= max_crest["normal"] <= 2.5
    ok = ordered and normal_crest_ok and max_crest["calm"] < max_crest["normal"] < max_crest["stormy"]
    r.check(
        "preset RMS heights calm < normal < stormy; normal crest amplitude 1.2-2.5",
        ok,
        "analyticRMS " + " ".join(f"{k}={analytic[k]:.3f}" for k in PRESET_NAMES)
        + " sampledRMS " + " ".join(f"{k}={sampled[k]:.3f}" for k in PRESET_NAMES)
        + " sumAmplitude " + " ".join(f"{k}={max_crest[k]:.3f}" for k in PRESET_NAMES),
    )


def check_phase_speed(r: Runner):
    ws = create_wave_set("normal")
    ordered = sorted(ws["waves"], key=lambda w: w["wavelength"])
    speeds = [(w["wavelength"], w["angularFrequency"] / w["wavenumber"]) for w in ordered]
    monotonic = all(speeds[i + 1][1] > speeds[i][1] for i in range(len(speeds) - 1))
    dispersion = max(
        abs(w["angularFrequency"] - math.sqrt(GRAVITY * w["wavenumber"])) for w in ws["waves"]
    )
    long_w = speeds[-1]
    short_w = speeds[0]
    r.check(
        "deep dispersion w=sqrt(g*k) and longer wavelengths have larger phase speed",
        monotonic and dispersion < 1.0e-12,
        f"max|w-sqrt(gk)|={dispersion:.2e}; lam={short_w[0]:.2f} c={short_w[1]:.2f} studs/s -> "
        f"lam={long_w[0]:.2f} c={long_w[1]:.2f} studs/s",
    )


def shallow_speed(k: float, depth: float) -> float:
    return math.sqrt(GRAVITY / k * math.tanh(k * depth))


def check_shallow_water(r: Runner):
    ws_deep = create_wave_set("normal", seaDepth=1000.0)
    ws_shallow = create_wave_set("normal", seaDepth=8.0)
    geometry_same = all(
        ws_deep["waves"][i]["amplitude"] == ws_shallow["waves"][i]["amplitude"]
        and ws_deep["waves"][i]["wavelength"] == ws_shallow["waves"][i]["wavelength"]
        for i in range(len(ws_deep["waves"]))
    )
    # Pure dispersion: shallow phase speed is slower than deep for every wave.
    slower = True
    example = None
    for w in ws_deep["waves"]:
        k = w["wavenumber"]
        c_deep = w["angularFrequency"] / k
        c_shallow = shallow_speed(k, 8.0)
        slower = slower and c_shallow < c_deep
        if example is None and w["group"] == "long":
            example = (w["wavelength"], c_deep, c_shallow, shallow_speed(k, 1000.0))

    deep_sq = shallow_sq = 0.0
    count = 0
    max_shallow_steepness = 0.0
    min_shallow_j = math.inf
    ok_budget = True
    for ix in range(-6, 7):
        for iz in range(-6, 7):
            x = ix * 8.1 + 2.2
            z = iz * 8.7 - 1.4
            t = 3.3
            deep_ev = evaluate(ws_deep, x, z, t, need_normal=True)
            shal_ev = evaluate(ws_shallow, x, z, t, need_normal=True)
            deep_sq += deep_ev["dy"] ** 2
            shallow_sq += shal_ev["dy"] ** 2
            count += 1
            max_shallow_steepness = max(max_shallow_steepness, shal_ev["steepnessSum"])
            j = shal_ev["xx"] * shal_ev["zz"] - shal_ev["xz"] * shal_ev["zx"]
            min_shallow_j = min(min_shallow_j, j)
            ok_budget = (
                ok_budget
                and shal_ev["steepnessSum"] <= 1.0 + 1.0e-9
                and shal_ev["steepnessSum"] <= ws_shallow["config"]["maxSteepness"] + 1.0e-9
                and shal_ev["maxWaveSteepness"] <= ws_shallow["config"]["perWaveSteepnessCap"] + 1.0e-9
            )
    deep_rms = math.sqrt(deep_sq / count)
    shallow_rms = math.sqrt(shallow_sq / count)

    # Very shallow (2 studs) and zero-depth extremes must still honour the hard
    # steepness clamp and stay loop-free.
    extreme_ok = True
    extreme_max_steep = 0.0
    extreme_min_j = math.inf
    for depth in (2.0, 0.0):
        ws_extreme = create_wave_set("stormy", seaDepth=depth)
        for ix in range(-4, 5):
            for iz in range(-4, 5):
                ev = evaluate(ws_extreme, ix * 9.1 + 1.2, iz * 8.3 - 2.1, 2.4, need_normal=True)
                extreme_max_steep = max(extreme_max_steep, ev["steepnessSum"])
                j = ev["xx"] * ev["zz"] - ev["xz"] * ev["zx"]
                extreme_min_j = min(extreme_min_j, j)
                extreme_ok = (
                    extreme_ok
                    and ev["steepnessSum"] <= ws_extreme["config"]["maxSteepness"] + 1.0e-9
                    and ev["steepnessSum"] <= 1.0 + 1.0e-9
                    and ev["maxWaveSteepness"] <= ws_extreme["config"]["perWaveSteepnessCap"] + 1.0e-9
                    and j > 0.0
                )

    ok = (
        geometry_same
        and slower
        and shallow_rms > deep_rms * 1.05
        and max_shallow_steepness <= ws_shallow["config"]["maxSteepness"] + 1.0e-9
        and min_shallow_j > 0.0
        and ok_budget
        and extreme_ok
        and abs(example[1] - example[3]) < 0.01 * example[1]
    )
    r.check(
        "shallow water: slower dispersion, shoaling amplitude, steepness/J clamps",
        ok,
        f"longWave lam={example[0]:.1f} cDeep={example[1]:.3f} c(8)={example[2]:.3f} c(1000)={example[3]:.3f}; "
        f"RMSdeep={deep_rms:.3f} RMSshallow={shallow_rms:.3f}; "
        f"shallowMaxSteepSum={max_shallow_steepness:.4f} minJ={min_shallow_j:.3f}; "
        f"extreme(d=2,0) maxSteepSum={extreme_max_steep:.4f} minJ={extreme_min_j:.3f}",
    )

    # depthFunction and depthGrid hooks must behave like an equivalent seaDepth.
    ws_fn = create_wave_set("normal", seaDepth=1000.0)
    ws_const = create_wave_set("normal", seaDepth=8.0)
    ws_grid = create_wave_set(
        "normal",
        depthFunction=lambda x, z: 8.0,
        depthGrid={
            "values": [[1000.0, 1000.0], [1000.0, 1000.0]],
            "originX": 0.0,
            "originZ": 0.0,
            "cellSize": 1.0,
        },
    )
    ws_grid_value = create_wave_set(
        "normal",
        seaDepth=1000.0,
        depthGrid={
            "values": [[8.0, 8.0], [8.0, 8.0]],
            "originX": -10000.0,
            "originZ": -10000.0,
            "cellSize": 20000.0,
        },
    )
    # setDepthAt mutates only the depth hook.
    set_depth_at(ws_fn, lambda x, z: 8.0)
    max_diff_fn = max_diff_grid = max_diff_grid2 = 0.0
    for x, z, t in sample_grid():
        y_const = get_height(ws_const, x, z, t)
        max_diff_fn = max(max_diff_fn, abs(get_height(ws_fn, x, z, t) - y_const))
        max_diff_grid = max(max_diff_grid, abs(get_height(ws_grid, x, z, t) - y_const))
        max_diff_grid2 = max(max_diff_grid2, abs(get_height(ws_grid_value, x, z, t) - y_const))
    ok_hooks = max_diff_fn < 1.0e-12 and max_diff_grid < 1.0e-12 and max_diff_grid2 < 1.0e-12
    r.check(
        "depthFunction, setDepthAt and depthGrid hooks match constant seaDepth",
        ok_hooks,
        f"maxDiff depthFunction={max_diff_fn:.2e} depthGrid=8={max_diff_grid:.2e} wideGrid={max_diff_grid2:.2e}",
    )

    # Bilinear interpolation check (midpoint between four depths).
    ws_bilinear = create_wave_set(
        "normal",
        seaDepth=50.0,
        depthGrid={
            "values": [[2.0, 10.0], [10.0, 2.0]],
            "originX": 0.0,
            "originZ": 0.0,
            "cellSize": 10.0,
        },
    )
    d_mid = sample_depth_grid(ws_bilinear["config"]["depthGrid"], 5.0, 5.0, 50.0)
    d_out = resolve_depth(ws_bilinear["config"], 99.0, 99.0)
    r.check(
        "depthGrid bilinear interpolation and outside fallback",
        abs(d_mid - 6.0) < 1.0e-12 and abs(d_out - 50.0) < 1.0e-12,
        f"grid(5,5)={d_mid:.3f} expected=6.000; outside={d_out:.1f} fallback=50.0",
    )


def check_foam_source(r: Runner):
    thresholds_hit = True
    details = []
    ok_all = True
    foam_max_by_preset = {}
    for name in PRESET_NAMES:
        ws = create_wave_set(name)
        max_foam = 0.0
        foam_count = 0
        samples = 0
        below_ok = True
        for ix in range(-12, 13):
            for iz in range(-12, 13):
                x = ix * 7.7 + 1.1
                z = iz * 8.9 - 0.6
                t = 2.7
                sample = sample_surface(ws, x, z, t)
                samples += 1
                foam = sample["foamSource"]
                max_foam = max(max_foam, foam)
                if foam > 0.0:
                    foam_count += 1
                if not (0.0 <= foam <= 1.0):
                    ok_all = False
                if sample["jacobian"] >= ws["config"]["foamThreshold"] and foam != 0.0:
                    below_ok = False
                if sample["jacobian"] < ws["config"]["foamThreshold"] and foam <= 0.0:
                    below_ok = False
        thresholds_hit = thresholds_hit and below_ok
        foam_max_by_preset[name] = max_foam
        # Monotonic response at a fixed threshold: lower J -> >= foam.
        cfg = ws["config"]
        f_hi = foam_from_jacobian(cfg["foamThreshold"] - 0.02, cfg)
        f_lo = foam_from_jacobian(cfg["foamThreshold"] - 0.2, cfg)
        ok_all = ok_all and (0.0 <= f_hi <= f_lo <= 1.0)
        details.append(f"{name}:max={max_foam:.3f},area={foam_count}/{samples}")
    foam_ordering = (
        foam_max_by_preset["stormy"] > foam_max_by_preset["normal"] > foam_max_by_preset["calm"] > 0.0
    )
    r.check(
        "foamSource derived from Jacobian below threshold (0..1)",
        ok_all and thresholds_hit and foam_ordering,
        " ".join(details) + f" thresholdSemantics={thresholds_hit} stormy>normal>calm={foam_ordering}",
    )


def check_time_and_utilities(r: Runner):
    ws = create_wave_set("normal")
    # timeScale = 0 freezes the surface.
    ws_frozen = create_wave_set("normal", timeScale=0.0)
    max_frozen_diff = 0.0
    for x, z, _ in tuple(sample_grid())[:24]:
        s0 = sample_surface(ws_frozen, x, z, 0.0)
        s1 = sample_surface(ws_frozen, x, z, 123.4)
        max_frozen_diff = max(max_frozen_diff, abs(s0["y"] - s1["y"]), s0["x"] - s1["x"])
    # Utilities return copies.
    cfg_copy = get_config(ws)
    cfg_copy["seed"] = 1
    cfg_copy["groupCounts"][0] = 99
    waves_copy = list_waves(ws)
    waves_copy[0]["amplitude"] = 999.0
    unmutated = ws["config"]["seed"] == DEFAULT_SEED and ws["config"]["groupCounts"][0] != 99 and ws["waves"][0]["amplitude"] != 999.0
    r.check(
        "timeScale=0 freeze and config/list copies do not mutate wave set",
        max_frozen_diff < 1.0e-12 and unmutated,
        f"max|surface(t=0)-surface(t=123.4)|={max_frozen_diff:.2e} copiesIndependent={unmutated}",
    )


def main() -> int:
    print("OceanWaves Python reference tests")
    print(f"gravity={GRAVITY} studs/s^2, 1 m/s={1.0/0.28:.4f} studs/s\n")
    runner = Runner()
    checks = (
        ("deterministic structure/config", check_structure),
        ("wave counts/ranges", check_counts_and_ranges),
        ("flat water", check_flat_water),
        ("JONSWAP gamma", check_jonswap_gamma),
        ("directional spread", check_directions),
        ("steepness budget", check_steepness_budget),
        ("analytic vs finite difference", check_analytic_finite_difference),
        ("Jacobian & world normals", check_jacobian_and_world_normal),
        ("getHeight inversion", check_height_inversion),
        ("wrappers", check_wrappers),
        ("preset RMS", check_presets_rms),
        ("phase speed", check_phase_speed),
        ("shallow water", check_shallow_water),
        ("foam source", check_foam_source),
        ("timeScale & copies", check_time_and_utilities),
    )
    for label, fn in checks:
        runner.run(label, fn)
    return runner.finish()


if __name__ == "__main__":
    sys.exit(main())
