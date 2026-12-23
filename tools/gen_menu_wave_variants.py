#!/usr/bin/env python3
"""
Original procedural SPLASHY wave ambience loops for the TEMPEST TIDE title screen.

Generates three seamless stereo 44.1 kHz 16-bit WAV loops under
assets/menu_audio/wave_variants/ using only numpy + stdlib wave writer (no
scipy, no external samples, no copyrighted material):

  wave_splash_a.wav  26.0 s  "Splash A"  calm lapping water, gentle foamy splashes
  wave_splash_b.wav  30.0 s  "Splash B"  medium rolling harbor breakers, bright fizz
  wave_splash_c.wav  26.0 s  "Splash C"  lively choppy water, frequent small splashes

Sound design (deliberately NO low drone / rumble / hum):
  * surf body      band-limited pink noise (high-passed >= 150 Hz) with slow,
                   asymmetric rolling swells -> soft, round water body
  * foam hiss      band-passed hiss (~1.8-8.5 kHz, rolled off above ~9.5 kHz)
                   driven by a delayed, sharper copy of the swell envelope so
                   each swell ends in a clear splashy wash
  * break bursts   band-passed noise bursts (fast attack / exp decay) sitting on
                   swell peaks, with decorrelated L/R for stereo splash
  * laps/ticks     short band-passed plashing ticks (choppier in C)
  * bubbles        resonant upward-chirping sine bubbles (>= 420 Hz) clustered
                   inside the bursts and scattered across the loop

Seamless loop:
  1. Synthesize a continuous raw buffer of N + X seconds (X = 1.8-2.2 s) with
     circularly filtered noise and circularly wrapped events.
  2. Equal-power crossfade the extra X-second tail into the head:
       out[i] = raw[N+i]*cos(theta) + raw[i]*sin(theta),  i in [0, X)
       out[i] = raw[i],                                   i in [X, N)
  3. RMS-normalise to the target loudness (~0.09-0.13), soft-limit below 0.88,
     then pick a loop rotation whose wrap step and edge RMS best match the
     interior (seamRatio and edgeRmsRatio near 1.0). Rotation preserves the
     periodic seam, it only moves where the loop starts.

Usage:
  python tools/gen_menu_wave_variants.py
  python tools/gen_menu_wave_variants.py --validate
"""
from __future__ import annotations

import argparse
import json
import math
import sys
import time
import wave
from pathlib import Path

import numpy as np

SR = 44100
TWO_PI = 2.0 * math.pi
ROOT = Path(__file__).resolve().parent.parent
OUT_DIR = ROOT / "assets" / "menu_audio" / "wave_variants"


# ---------------------------------------------------------------------------
# DSP helpers (numpy only)
# ---------------------------------------------------------------------------


def rng(seed: int) -> np.random.Generator:
    return np.random.default_rng(seed)


def nsamp(duration: float) -> int:
    return int(round(duration * SR))


def lp(fc: float, order: float = 2.0):
    return lambda f: 1.0 / np.sqrt(1.0 + (f / fc) ** (2.0 * order))


def hp(fc: float, order: float = 2.0):
    return lambda f: 1.0 - 1.0 / np.sqrt(1.0 + (f / fc) ** (2.0 * order))


def bp(lo: float, hi: float, order: float = 2.0):
    return lambda f: hp(lo, order)(f) * lp(hi, order)(f)


def pinkish(f, f0: float = 40.0, tilt: float = 1.0):
    return 1.0 / np.power(np.maximum(f, f0) / f0, tilt)


def gauss_band(fc: float, width_oct: float):
    return lambda f: np.exp(-0.5 * (np.log2(np.maximum(f, 1.0) / fc) / width_oct) ** 2)


def circular_noise(n: int, r: np.random.Generator, gain_fn, highpass_hz: float = 40.0) -> np.ndarray:
    """White noise shaped in the frequency domain -> strictly periodic over n, RMS 1."""
    white = r.standard_normal(n)
    spec = np.fft.rfft(white)
    freqs = np.fft.rfftfreq(n, 1.0 / SR)
    response = gain_fn(freqs)
    if highpass_hz > 0:
        response = response * hp(highpass_hz, 2.0)(freqs)
    y = np.fft.irfft(spec * response, n)
    y -= float(np.mean(y))
    rms = float(np.sqrt(np.mean(y * y)))
    return y / max(rms, 1e-12)


def shaped_noise_event(duration: float, r: np.random.Generator, gain_fn) -> np.ndarray:
    """Short zero-phase noise event; trimmed to duration, RMS 1, DC removed."""
    n = max(8, nsamp(duration))
    return circular_noise(n, r, gain_fn, highpass_hz=60.0)


def norm_rms(st: np.ndarray, target: float = 1.0) -> np.ndarray:
    rms = float(np.sqrt(np.mean(st * st)))
    return st * (target / max(rms, 1e-12))


def norm_peak(st: np.ndarray, peak: float) -> np.ndarray:
    m = float(np.max(np.abs(st)))
    if m <= 1e-12:
        return st
    return st * (peak / m)


def raised_cos_env(n: int, attack_s: float, release_s: float, sr: int = SR) -> np.ndarray:
    env = np.ones(n, dtype=np.float64)
    a = min(n, max(0, int(round(attack_s * sr))))
    rlen = min(n, max(0, int(round(release_s * sr))))
    if a > 1:
        env[:a] = 0.5 - 0.5 * np.cos(np.pi * np.arange(a) / (a - 1))
    if rlen > 1:
        env[-rlen:] = 0.5 + 0.5 * np.cos(np.pi * np.arange(rlen) / (rlen - 1))
    return env


def fade_edges(st: np.ndarray, fade_in_s: float, fade_out_s: float) -> np.ndarray:
    env = raised_cos_env(len(st), fade_in_s, fade_out_s)
    out = st * env[:, None]
    out[0, :] = 0.0
    out[-1, :] = 0.0
    return out


def equal_power_pan(pan: float) -> tuple[float, float]:
    ang = (float(np.clip(pan, -1.0, 1.0)) + 1.0) * math.pi * 0.25
    return math.cos(ang), math.sin(ang)


def stereo_from(mono: np.ndarray, pan: float = 0.0) -> np.ndarray:
    gl, gr = equal_power_pan(pan)
    out = np.empty((len(mono), 2), dtype=np.float64)
    out[:, 0] = mono * gl
    out[:, 1] = mono * gr
    return out


def add_circular(buf: np.ndarray, event: np.ndarray, start_s: float, gain: float = 1.0) -> None:
    """Add a stereo event into a circular stereo buffer; wraps past the end."""
    n = len(buf)
    if event.ndim == 1:
        event = np.stack([event, event], axis=1)
    m = len(event)
    if m > n:
        raise ValueError("event longer than loop")
    start = int(round(start_s * SR)) % n
    idx = (start + np.arange(m)) % n
    buf[idx, 0] += event[:, 0] * gain
    buf[idx, 1] += event[:, 1] * gain


def soft_limit(x: np.ndarray, ceiling: float = 0.86) -> np.ndarray:
    """Gentle tanh knee only near the ceiling, preserving quiet detail."""
    peak = float(np.max(np.abs(x)))
    if peak <= ceiling * 0.9:
        return x
    knee = ceiling * 0.9
    sign = np.sign(x)
    over = np.maximum(np.abs(x) - knee, 0.0)
    span = ceiling - knee
    limited = knee + span * np.tanh(over / max(span, 1e-9))
    return np.where(np.abs(x) > knee, sign * limited, x)


def highpass_circular(st: np.ndarray, fc: float, order: float = 3.0) -> np.ndarray:
    n = len(st)
    freqs = np.fft.rfftfreq(n, 1.0 / SR)
    response = hp(fc, order)(freqs) * lp(11000.0, 3.0)(freqs)
    out = np.empty_like(st)
    for ch in range(2):
        spec = np.fft.rfft(st[:, ch])
        out[:, ch] = np.fft.irfft(spec * response, n)
        out[:, ch] -= float(np.mean(out[:, ch]))
    return out


def write_wav(path: Path, st: np.ndarray, r: np.random.Generator | None = None) -> None:
    """Write float stereo [-1, 1] as 16-bit PCM WAV (TPDF dithered)."""
    path.parent.mkdir(parents=True, exist_ok=True)
    x = np.asarray(st, dtype=np.float64)
    if x.ndim == 1:
        x = np.stack([x, x], axis=1)
    if x.shape[1] != 2:
        raise ValueError("write_wav expects stereo")
    dither = np.zeros_like(x)
    if r is not None:
        dither = (r.random(x.shape) - r.random(x.shape)) * (0.5 / 32768.0)
    pcm = np.clip(np.round((x + dither) * 32767.0), -32768, 32767).astype("<i2")
    with wave.open(str(path), "wb") as w:
        w.setnchannels(2)
        w.setsampwidth(2)
        w.setframerate(SR)
        w.writeframes(pcm.tobytes())


# ---------------------------------------------------------------------------
# Variant content builders
# ---------------------------------------------------------------------------


def _swell_envelope(n: int, events: list[tuple[float, float, float, float]], base: float, power: float = 1.0) -> np.ndarray:
    """Smooth asymmetric swell envelope built from overlapping events.

    events: (start_s, dur_s, amp, attack_frac). Each event rises like a raised
    cosine to its peak then decays exponentially and is windowed to zero at the
    end so the envelope is C1-smooth (no clicks).
    """
    env = np.full(n, base, dtype=np.float64)
    for start, dur, amp, af in events:
        m = min(n, nsamp(dur))
        if m < 8:
            continue
        tt = np.arange(m, dtype=np.float64) / SR
        peak_t = max(0.05, dur * af)
        attack = 0.5 - 0.5 * np.cos(np.pi * np.clip(tt / peak_t, 0.0, 1.0))
        decay = np.exp(-np.maximum(tt - peak_t, 0.0) / max(0.08, dur * (1.0 - af) * 0.40))
        tail = np.clip((dur - tt) / max(0.05, dur * 0.16), 0.0, 1.0)
        tail = tail * tail * (3.0 - 2.0 * tail)
        ev = attack * decay * tail
        ev /= max(float(np.max(ev)), 1e-9)
        idx = (int(round(start * SR)) + np.arange(m)) % n
        env[idx] = np.maximum(env[idx], base + amp * ev)
    if power != 1.0:
        env = np.power(np.maximum(env, 0.0), power)
    return env


def _splash_burst(duration: float, r: np.random.Generator, pan: float, bright: float = 1.0, body: float = 1.0) -> np.ndarray:
    """Band-passed noise splash: fast foamy attack + decaying wash, stereo."""
    n = nsamp(duration)
    tt = np.arange(n, dtype=np.float64) / SR
    atk = float(r.uniform(0.020, 0.060))
    dec = float(r.uniform(0.20, 0.42)) * duration
    env = (1.0 - np.exp(-tt / atk)) * np.exp(-tt / dec)
    env *= np.clip((duration - tt) / max(0.04, duration * 0.14), 0.0, 1.0) ** 1.5
    env /= max(float(np.max(env)), 1e-9)

    # low-mid plash body (still high-passed well above hum/rumble)
    lo_l = shaped_noise_event(duration, r, lambda f: bp(260, 1300, 1.5)(f) * pinkish(f, 300, 0.45))[:n]
    lo_r = shaped_noise_event(duration, r, lambda f: bp(280, 1400, 1.5)(f) * pinkish(f, 320, 0.45))[:n]
    # bright foam splash / fizz
    hi_l = shaped_noise_event(duration, r, lambda f: bp(1400, 5800, 1.5)(f) * pinkish(f, 1500, 0.34) * lp(7500, 3)(f))[:n]
    hi_r = shaped_noise_event(duration, r, lambda f: bp(1500, 6200, 1.5)(f) * pinkish(f, 1600, 0.34) * lp(7500, 3)(f))[:n]

    hi_env = np.clip((tt - 0.012) / max(0.03, duration * 0.10), 0.0, 1.0)
    hi_env = hi_env * np.exp(-tt / (dec * 0.72))
    hi_env *= np.clip((duration - tt) / max(0.04, duration * 0.16), 0.0, 1.0) ** 1.5
    hi_env /= max(float(np.max(hi_env)), 1e-9)

    gl, gr = equal_power_pan(pan * 0.6)
    ev = np.empty((n, 2), dtype=np.float64)
    ev[:, 0] = norm_rms(lo_l * env, 1.0) * 0.62 * body
    ev[:, 1] = norm_rms(lo_r * env, 1.0) * 0.62 * body
    ev[:, 0] += norm_rms(hi_l * hi_env, 1.0) * 0.52 * bright
    ev[:, 1] += norm_rms(hi_r * hi_env, 1.0) * 0.52 * bright
    ev[:, 0] *= gl * 1.414
    ev[:, 1] *= gr * 1.414
    ev = fade_edges(ev, 0.010, min(0.12, duration * 0.25))
    return norm_peak(ev, 1.0)


def _splash_tick(duration: float, r: np.random.Generator, pan: float) -> np.ndarray:
    """Short plashing / lapping tick (small splash, no tone)."""
    n = nsamp(duration)
    tt = np.arange(n, dtype=np.float64) / SR
    atk = float(r.uniform(0.004, 0.014))
    dec = float(r.uniform(0.045, 0.12))
    env = (1.0 - np.exp(-tt / atk)) * np.exp(-tt / dec)
    env /= max(float(np.max(env)), 1e-9)
    fc = float(r.uniform(1400.0, 3200.0))
    width_oct = float(r.uniform(0.9, 1.5))
    sig = shaped_noise_event(duration, r, lambda f: gauss_band(fc, width_oct)(f) * lp(6000, 3)(f))[:n] * env
    st = stereo_from(sig, pan=pan)
    # decorrelated side for width
    side = shaped_noise_event(duration, r, lambda f: gauss_band(fc * 1.12, width_oct)(f) * lp(6000, 3)(f))[:n] * env * 0.30
    st[:, 0] += side
    st[:, 1] -= side
    st = fade_edges(st, 0.003, min(0.06, duration * 0.3))
    return norm_peak(st, 1.0)


def _bubble_event(duration: float, r: np.random.Generator, pan: float) -> np.ndarray:
    """Resonant upward-chirping bubble (soft sine 'bloop' / 'plik')."""
    n = max(16, nsamp(duration))
    tt = np.arange(n, dtype=np.float64) / SR
    f0 = float(r.uniform(520.0, 1500.0))
    rise = float(r.uniform(1.16, 1.62))
    f = f0 * (1.0 + (rise - 1.0) * (tt / duration) ** float(r.uniform(0.7, 1.2)))
    phase = TWO_PI * np.cumsum(f) / SR
    env = np.exp(-tt / (duration * 0.32)) * np.minimum(1.0, tt / 0.0022)
    tail = max(2, n // 7)
    env[-tail:] *= np.linspace(1.0, 0.0, tail)
    sig = (np.sin(phase) + 0.16 * np.sin(2.0 * phase + 0.4)) * env
    st = stereo_from(sig, pan=pan)
    return st


def _make_loop(
    duration: float,
    xfade: float,
    seed: int,
    *,
    swell_events: list[tuple[float, float, float, float]],
    base_body: float,
    base_foam: float,
    body_gain: float,
    foam_gain: float,
    burst_specs: list[tuple[float, float, float, float]],
    tick_count: int,
    tick_gain: float,
    bubble_count: int,
    bubble_gain: float,
    foam_band: tuple[float, float],
    chop_hz: float = 0.0,
    chop_depth: float = 0.0,
    target_rms: float = 0.11,
    xfade_seed_step: float = 0.0,
) -> tuple[np.ndarray, dict]:
    """Build one seamless stereo wave loop of `duration` seconds."""
    n_out = nsamp(duration)
    n_raw = nsamp(duration + xfade)
    r = rng(seed)
    raw_t = np.arange(n_raw, dtype=np.float64) / SR
    d_raw = len(raw_t) / SR

    # --- surf body: band-limited pink-ish noise, L/R decorrelated via mid/side
    #     (never below ~150 Hz: no low drone, no rumble, no hum) ---------------
    def body_shape(f):
        return bp(120.0, 1800.0, 1.7)(f) * pinkish(f, 150.0, 0.90)

    def foam_shape(f):
        lo, hi = foam_band
        return bp(lo, hi, 1.6)(f) * pinkish(f, lo, 0.30) * lp(5200.0, 3.0)(f)

    body_mid = circular_noise(n_raw, r, body_shape, highpass_hz=150.0)
    body_side = circular_noise(n_raw, r, lambda f: body_shape(f) * hp(260.0, 1.5)(f), highpass_hz=150.0)

    # --- envelopes -----------------------------------------------------------
    env_body = _swell_envelope(n_raw, swell_events, base_body, power=1.05)
    # foam wash lags the body swell slightly (water piles up, then fizzes out)
    lag = int(round(0.16 * SR))
    env_foam_base = np.roll(_swell_envelope(n_raw, swell_events, base_foam, power=1.6), lag)
    # gentle slow drift so nothing sounds static
    drift_l = 1.0 + 0.10 * np.cos(TWO_PI * 3.0 * raw_t / d_raw + 0.4) + 0.06 * np.cos(TWO_PI * 7.0 * raw_t / d_raw + 1.7)
    drift_r = 1.0 + 0.10 * np.cos(TWO_PI * 3.0 * raw_t / d_raw + 0.8) + 0.06 * np.cos(TWO_PI * 7.0 * raw_t / d_raw + 2.4)
    if chop_hz > 0.0 and chop_depth > 0.0:
        chop_l = 1.0 + chop_depth * np.sin(TWO_PI * chop_hz * raw_t + 0.3) * (0.6 + 0.4 * np.sin(TWO_PI * 0.37 * raw_t))
        chop_r = 1.0 + chop_depth * np.sin(TWO_PI * chop_hz * raw_t + 0.9) * (0.6 + 0.4 * np.sin(TWO_PI * 0.41 * raw_t + 1.1))
        drift_l = drift_l * chop_l
        drift_r = drift_r * chop_r

    body = np.empty((n_raw, 2), dtype=np.float64)
    body[:, 0] = (body_mid * 0.78 + body_side * 0.50) * env_body * drift_l
    body[:, 1] = (body_mid * 0.78 - body_side * 0.50) * env_body * drift_r
    body = norm_rms(body, 1.0)

    # --- foam hiss: spightly granular fizz riding the delayed swell peaks -----
    foam_mid = circular_noise(n_raw, r, foam_shape, highpass_hz=1200.0)
    foam_side = circular_noise(n_raw, r, foam_shape, highpass_hz=1500.0)
    grain_l = circular_noise(n_raw, r, lambda f: lp(26.0, 2.0)(f) * hp(1.5, 1.0)(f), highpass_hz=0.0)
    grain_r = circular_noise(n_raw, r, lambda f: lp(22.0, 2.0)(f) * hp(1.5, 1.0)(f), highpass_hz=0.0)
    grain_l = np.clip(0.78 + 0.34 * grain_l, 0.35, 1.45)
    grain_r = np.clip(0.78 + 0.34 * grain_r, 0.35, 1.45)
    foam_env = env_foam_base * (1.0 if chop_hz <= 0.0 else (1.0 + 0.5 * chop_depth * np.sin(TWO_PI * chop_hz * raw_t + 0.9)))
    foam = np.empty((n_raw, 2), dtype=np.float64)
    foam[:, 0] = (foam_mid * 0.72 + foam_side * 0.56) * foam_env * grain_l
    foam[:, 1] = (foam_mid * 0.72 - foam_side * 0.56) * foam_env * grain_r
    foam = norm_rms(foam, 1.0)

    # --- mix body + foam ------------------------------------------------------
    mix = body * body_gain + foam * foam_gain

    # --- break bursts (list of (time_s, pan, gain, bright)) -------------------
    bursts = np.zeros((n_raw, 2), dtype=np.float64)
    for t0, pan, gain, bright in burst_specs:
        dur = float(r.uniform(0.75, 1.35))
        ev = _splash_burst(dur, r, pan, bright=bright, body=1.0)
        add_circular(bursts, ev, (t0 + float(r.uniform(-0.10, 0.10))) % d_raw, gain)
        # bubbles tucked right after the splash break
        nb = int(r.integers(2, 6))
        for _ in range(nb):
            bt = t0 + float(r.uniform(0.05, max(0.12, dur * 0.75)))
            bdur = float(r.uniform(0.022, 0.062))
            bpan = float(np.clip(pan + r.uniform(-0.35, 0.35), -0.85, 0.85))
            add_circular(bursts, _bubble_event(bdur, r, bpan), bt % d_raw, gain * 0.26 * bubble_gain * 2.0)

    # --- scattered watery ticks (small plashing) ------------------------------
    ticks = np.zeros((n_raw, 2), dtype=np.float64)
    for _ in range(tick_count):
        t0 = float(r.uniform(0.0, d_raw))
        dur = float(r.uniform(0.075, 0.24))
        pan = float(r.uniform(-0.75, 0.75))
        gain = float(r.uniform(0.35, 1.0)) ** 1.4
        add_circular(ticks, _splash_tick(dur, r, pan), t0, gain)

    # --- scattered bubbles ----------------------------------------------------
    bubbles = np.zeros((n_raw, 2), dtype=np.float64)
    for _ in range(bubble_count):
        t0 = float(r.uniform(0.0, d_raw))
        dur = float(r.uniform(0.020, 0.065))
        pan = float(r.uniform(-0.85, 0.85))
        gain = float(r.uniform(0.25, 1.0)) ** 1.5
        add_circular(bubbles, _bubble_event(dur, r, pan), t0, gain)

    if float(np.max(np.abs(bursts))) > 0:
        bursts = norm_rms(bursts, 1.0)
    if float(np.max(np.abs(ticks))) > 0:
        ticks = norm_rms(ticks, 1.0)
    if float(np.max(np.abs(bubbles))) > 0:
        bubbles = norm_rms(bubbles, 1.0)
    # Use peak-ish gating for bursts/ticks so sparse events don't dominate by RMS:
    # normalize each event pool to a robust (99.9th percentile) level.
    def robust_norm(x: np.ndarray, bag: float) -> np.ndarray:
        m = float(np.percentile(np.abs(x), 99.9))
        if m <= 1e-12:
            return x
        return x * (bag / m)

    events = robust_norm(bursts, 0.68) * 0.92 + robust_norm(ticks, 0.36) + robust_norm(bubbles, 0.30) * 2.2
    mix = mix * 0.62 + events * 0.38

    # --- loop seam construction: equal-power crossfade of the extra tail -------
    theta = (np.arange(nsamp(xfade), dtype=np.float64) + 0.5) / nsamp(xfade) * (math.pi * 0.25)
    tail = mix[n_out : n_out + len(theta), :]
    head = mix[: len(theta), :]
    out = np.empty((n_out, 2), dtype=np.float64)
    out[: len(theta), :] = tail * np.cos(theta)[:, None] + head * np.sin(theta)[:, None]
    out[len(theta) :, :] = mix[len(theta) : n_out, :]

    # --- final conditioning: hard circular high-pass (no rumble), RMS + limit -
    # Never pre-limit at RMS 1.0 (that would squash the noise into a flat wall):
    # scale to the target loudness first and only soft-knee the rare peaks above
    # ~0.77 so normal dynamic range and crest factor are preserved.
    out = highpass_circular(out, 150.0, order=3.0)
    out -= np.mean(out, axis=0, keepdims=True)
    cur_rms = float(np.sqrt(np.mean(out * out)))
    out = out * (target_rms / max(cur_rms, 1e-12))
    if float(np.max(np.abs(out))) > 0.88:
        out = soft_limit(out, ceiling=0.86)
        out = norm_rms(out, target_rms)
        peak = float(np.max(np.abs(out)))
        if peak > 0.88:
            out *= 0.88 / peak

    # --- pick a loop rotation whose seam step & edge RMS best match interior --
    out = _rotate_for_seam(out)
    return out, {}


def _rotate_for_seam(x: np.ndarray) -> np.ndarray:
    """Rotate a periodic loop so the wrap step and edge RMS sit near typical."""
    n = len(x)
    step_fwd = np.abs(x - np.roll(x, 1, axis=0))  # step_fwd[k] = |x[k] - x[k-1]|
    jump = np.max(step_fwd, axis=1)
    inner_steps = np.diff(x, axis=0)
    inner_rms = float(np.sqrt(np.mean(inner_steps * inner_steps)))
    ratio = jump / max(inner_rms, 1e-12)

    win = 2048
    sq = np.sum(x * x, axis=1)
    ext = np.concatenate([sq[-win:], sq, sq[:win]])
    csum = np.concatenate([[0.0], np.cumsum(ext)])
    starts = np.arange(n) + win
    # rms of the `win` samples starting at k (circular) -> first edge after wrap
    first = np.sqrt((csum[starts + win] - csum[starts]) / (win * 2))
    # rms of the `win` samples ending at k-1 (circular)
    last = np.sqrt((csum[starts] - csum[starts - win]) / (win * 2))
    edge_ratio = first / np.maximum(last, 1e-12)

    score = np.abs(ratio - 1.0) + 1.6 * np.abs(edge_ratio - 1.0)
    # require a clean step and clean edge match when possible
    ok = (ratio > 0.85) & (ratio < 1.15) & (edge_ratio > 0.92) & (edge_ratio < 1.08)
    if np.any(ok):
        cand = np.where(ok)[0]
        k = int(cand[np.argmin(score[cand])])
    else:
        k = int(np.argmin(np.abs(ratio - 1.0)))
    if k == 0:
        return x
    return np.roll(x, -k, axis=0)


# ---------------------------------------------------------------------------
# Variant definitions
# ---------------------------------------------------------------------------


def _make_swells(duration: float, count: int, seed_rng: np.random.Generator, amp_lo: float, amp_hi: float,
                 dur_range: tuple[float, float], attack_frac: float = 0.36, jitter: float = 0.12) -> list[tuple[float, float, float, float]]:
    step = duration / count
    out = []
    for i in range(count):
        t0 = (i * step + float(seed_rng.uniform(-jitter, jitter)) * step) % duration
        dur = float(seed_rng.uniform(*dur_range))
        amp = float(seed_rng.uniform(amp_lo, amp_hi))
        af = float(np.clip(attack_frac + seed_rng.uniform(-0.05, 0.05), 0.18, 0.55))
        out.append((t0, dur, amp, af))
    return out


def gen_wave_splash_a() -> np.ndarray:
    """Splash A - slow, calm lapping swells with soft distinct breaks (26 s)."""
    duration = 26.0
    xfade = 2.0
    r_plan = rng(4101)
    d = duration + xfade
    swells = _make_swells(d, 7, r_plan, 0.55, 0.92, (3.2, 4.3), attack_frac=0.30, jitter=0.08)
    bursts = []
    for k, (t0, _dur, amp, _af) in enumerate(swells):
        if k % 2 == 0:
            bursts.append((t0 + 1.10 + float(r_plan.uniform(-0.12, 0.12)), float(r_plan.uniform(-0.25, 0.25)), 0.72 + 0.35 * amp, 0.75))
    return _make_loop(
        duration, xfade, 4102,
        swell_events=swells,
        base_body=0.10, base_foam=0.015,
        body_gain=0.92, foam_gain=0.10,
        burst_specs=bursts,
        tick_count=18, tick_gain=0.22,
        bubble_count=70, bubble_gain=0.42,
        foam_band=(1300.0, 4600.0),
        target_rms=0.092,
    )[0]


def gen_wave_splash_b() -> np.ndarray:
    """Splash B - big rolling harbor breakers with long quiet gaps (30 s)."""
    duration = 30.0
    xfade = 2.2
    r_plan = rng(4201)
    d = duration + xfade
    swells = _make_swells(d, 5, r_plan, 0.72, 1.0, (5.0, 6.8), attack_frac=0.32, jitter=0.07)
    bursts = []
    for t0, _dur, amp, _af in swells:
        bursts.append((t0 + 1.55 + float(r_plan.uniform(-0.15, 0.15)), float(r_plan.uniform(0.35, 0.65)), 0.85 + 0.30 * amp, 1.15))
        bursts.append((t0 + 2.55 + float(r_plan.uniform(-0.18, 0.18)), float(r_plan.uniform(-0.60, -0.25)), 0.42 + 0.18 * amp, 0.95))
    return _make_loop(
        duration, xfade, 4202,
        swell_events=swells,
        base_body=0.045, base_foam=0.01,
        body_gain=1.0, foam_gain=0.11,
        burst_specs=bursts,
        tick_count=28, tick_gain=0.26,
        bubble_count=150, bubble_gain=0.48,
        foam_band=(1400.0, 5000.0),
        target_rms=0.096,
    )[0]


def gen_wave_splash_c() -> np.ndarray:
    """Splash C - brisk choppy lapping with frequent small splashes (22 s)."""
    duration = 22.0
    xfade = 1.8
    r_plan = rng(4301)
    d = duration + xfade
    swells = _make_swells(d, 21, r_plan, 0.38, 0.68, (1.0, 1.55), attack_frac=0.26, jitter=0.20)
    bursts = []
    for t0, _dur, amp, _af in swells:
        if float(r_plan.uniform()) < 0.66:
            bursts.append((t0 + 0.42 + float(r_plan.uniform(-0.10, 0.10)), float(r_plan.uniform(-0.55, 0.55)), 0.55 + 0.32 * amp, 1.20))
    return _make_loop(
        duration, xfade, 4302,
        swell_events=swells,
        base_body=0.20, base_foam=0.04,
        body_gain=0.72, foam_gain=0.17,
        burst_specs=bursts,
        tick_count=150, tick_gain=0.46,
        bubble_count=260, bubble_gain=0.52,
        foam_band=(1300.0, 5000.0),
        chop_hz=2.05, chop_depth=0.34,
        target_rms=0.094,
    )[0]


VARIANTS = [
    ("Splash A", "wave_splash_a", "TempestTide_WaveSplashA", gen_wave_splash_a, 26.0,
     "Slow calm wave swells with gentle foamy breaks; quiet gaps between waves, no low drone."),
    ("Splash B", "wave_splash_b", "TempestTide_WaveSplashB", gen_wave_splash_b, 30.0,
     "Big rolling harbor breakers crashing about every six seconds with long quiet gaps; no low drone."),
    ("Splash C", "wave_splash_c", "TempestTide_WaveSplashC", gen_wave_splash_c, 22.0,
     "Brisk choppy water with frequent small splashes, ticks and bubbles; no low drone."),
]


# ---------------------------------------------------------------------------
# Metrics / validation
# ---------------------------------------------------------------------------


def wav_metrics(path: Path) -> dict:
    with wave.open(str(path), "rb") as w:
        ch = w.getnchannels()
        sr = w.getframerate()
        width = w.getsampwidth()
        n = w.getnframes()
        raw = w.readframes(n)
    assert width == 2 and ch == 2, f"{path.name}: expected 16-bit stereo"
    data = np.frombuffer(raw, dtype="<i2").astype(np.float64).reshape(-1, 2) / 32768.0
    peak = float(np.max(np.abs(data)))
    rms = float(np.sqrt(np.mean(data * data)))

    seam = float(np.max(np.abs(data[0] - data[-1])))
    inner = float(np.sqrt(np.mean(np.diff(data, axis=0) ** 2)))
    # local adjacent-sample tolerance around the seam (periodic roll)
    rolled = np.roll(data, 1, axis=0)
    local_steps = np.max(np.abs(np.roll(data - rolled, 1024, axis=0)), axis=1)
    # steps within +/-1024 samples of the wrap
    near = np.concatenate([np.abs(data[0] - data[-1]), np.abs(np.diff(data[:1024], axis=0))[:1024].max(axis=1),
                           np.abs(np.diff(data[-1025:], axis=0))[-1024:].max(axis=1)])
    local_peak_step = float(max(float(np.max(near)), 1e-12))

    win = 2048
    first = float(np.sqrt(np.mean(data[:win] ** 2)))
    last = float(np.sqrt(np.mean(data[-win:] ** 2)))

    # spectral balance (channel-averaged)
    mono = data.mean(axis=1)
    spec = np.abs(np.fft.rfft(mono)) ** 2
    freqs = np.fft.rfftfreq(n, 1.0 / sr)
    total = float(np.sum(spec)) + 1e-30
    low_ratio = float(np.sum(spec[freqs < 110.0])) / total
    sub_ratio = float(np.sum(spec[freqs < 60.0])) / total
    high_ratio = float(np.sum(spec[freqs > 10_000.0])) / total
    centroid = float(np.sum(freqs * spec)) / total

    # short-time envelope dynamics: 50 ms RMS frames
    frame = 2205
    nframes = n // frame
    frames = data[: nframes * frame].reshape(nframes, frame, 2)
    frame_rms = np.sqrt(np.mean(frames * frames, axis=(1, 2)))
    active = frame_rms[frame_rms > 1e-9]
    mod_p95_p20 = 20.0 * math.log10(max(float(np.percentile(active, 95)), 1e-9) / max(float(np.percentile(active, 20)), 1e-9)) if len(active) else 0.0

    return {
        "sampleRate": sr,
        "channels": ch,
        "bitDepth": width * 8,
        "frames": n,
        "duration": round(n / sr, 4),
        "peak": round(peak, 5),
        "rms": round(rms, 5),
        "peakDbfs": round(20.0 * math.log10(max(peak, 1e-9)), 2),
        "rmsDbfs": round(20.0 * math.log10(max(rms, 1e-9)), 2),
        "crestDb": round(20.0 * math.log10(max(peak, 1e-9) / max(rms, 1e-9)), 2),
        "envelopeMod50msP95overP20Db": round(mod_p95_p20, 2),
        "shortTimeRms50msP95": round(float(np.percentile(active, 95)) if len(active) else 0.0, 5),
        "shortTimeRms50msP20": round(float(np.percentile(active, 20)) if len(active) else 0.0, 5),
        "bytes": path.stat().st_size,
        "maxStep": round(float(np.max(np.abs(np.diff(data, axis=0)))), 5),
        "seamJump": round(seam, 6),
        "innerStepRms": round(inner, 6),
        "seamRatio": round(seam / max(inner, 1e-9), 3),
        "localSeamRatio": round(seam / local_peak_step, 3),
        "edgeRmsRatio": round(first / max(last, 1e-9), 3),
        "lowBandRatioBelow110Hz": round(low_ratio, 5),
        "subBandRatioBelow60Hz": round(sub_ratio, 6),
        "highBandRatioAbove10kHz": round(high_ratio, 5),
        "spectralCentroidHz": round(centroid, 1),
        "loopSeamless": bool(seam <= max(inner * 2.0, 0.01) and 0.7 <= (first / max(last, 1e-9)) <= 1.4),
    }


def generate(out_dir: Path = OUT_DIR) -> dict:
    out_dir.mkdir(parents=True, exist_ok=True)
    manifest = {
        "title": "TEMPEST TIDE - title wave ambience variants (raw local files)",
        "generatedBy": "tools/gen_menu_wave_variants.py",
        "generatedAt": time.strftime("%Y-%m-%dT%H:%M:%SZ", time.gmtime()),
        "sampleRate": SR,
        "channels": 2,
        "bitDepth": 16,
        "origin": "100% original offline procedural synthesis (numpy); no external samples or copyrighted material; no low drone/rumble/hum",
        "variants": {},
    }
    t0 = time.time()
    for name, key, display, fn, duration_s, desc in VARIANTS:
        ts = time.time()
        data = fn()
        if len(data) != nsamp(duration_s):
            raise RuntimeError(f"{key}: generated {len(data)} frames, expected {nsamp(duration_s)}")
        path = out_dir / f"{key}.wav"
        write_wav(path, data, rng(9000 + len(manifest["variants"])))
        m = wav_metrics(path)
        manifest["variants"][key] = {
            "variant": name,
            "displayName": display,
            "file": f"assets/menu_audio/wave_variants/{key}.wav",
            "duration": m["duration"],
            "loop": True,
            "description": desc,
            "metrics": m,
        }
        print(
            f"[gen] {key:14s} {m['duration']:6.2f}s peak={m['peak']:.3f} rms={m['rms']:.3f} "
            f"seamRatio={m['seamRatio']} localSeam={m['localSeamRatio']} edgeRatio={m['edgeRmsRatio']} "
            f"low<110Hz={m['lowBandRatioBelow110Hz']:.4f} hi>10k={m['highBandRatioAbove10kHz']:.4f} "
            f"centroid={m['spectralCentroidHz']:.0f}Hz crest={m['crestDb']}dB envMod={m['envelopeMod50msP95overP20Db']}dB maxStep={m['maxStep']} ({time.time() - ts:.2f}s)"
        )
        if not m["loopSeamless"]:
            raise RuntimeError(f"{key}: seamless check failed: {m}")
        if not (0.09 <= m["rms"] <= 0.13):
            raise RuntimeError(f"{key}: rms {m['rms']} outside 0.09-0.13")
        if m["peak"] > 0.88:
            raise RuntimeError(f"{key}: peak {m['peak']} > 0.88")
        if m["lowBandRatioBelow110Hz"] > 0.02:
            raise RuntimeError(f"{key}: too much low-band content ({m['lowBandRatioBelow110Hz']})")

    manifest["generationSeconds"] = round(time.time() - t0, 2)
    (out_dir / "wave_variants_manifest.json").write_text(json.dumps(manifest, indent=2) + "\n", encoding="utf-8")
    print(f"[gen] wrote {out_dir / 'wave_variants_manifest.json'} in {manifest['generationSeconds']:.2f}s")
    return manifest


def validate(out_dir: Path = OUT_DIR) -> int:
    failures = []
    for name, key, _display, _fn, duration_s, _desc in VARIANTS:
        path = out_dir / f"{key}.wav"
        if not path.exists():
            failures.append(f"{key}: missing {path}")
            continue
        m = wav_metrics(path)
        if abs(m["duration"] - duration_s) > 0.01 or not (20.0 <= m["duration"] <= 32.0):
            failures.append(f"{key}: duration {m['duration']} not in range for {duration_s}")
        if m["sampleRate"] != 44100 or m["channels"] != 2 or m["bitDepth"] != 16:
            failures.append(f"{key}: format not 44.1k/16-bit/stereo")
        if m["peak"] > 0.88:
            failures.append(f"{key}: peak {m['peak']} > 0.88")
        if not (0.09 <= m["rms"] <= 0.13):
            failures.append(f"{key}: rms {m['rms']} outside 0.09-0.13")
        if not m["loopSeamless"] or not (0.7 <= m["seamRatio"] <= 1.4) or not (0.85 <= m["edgeRmsRatio"] <= 1.15):
            failures.append(f"{key}: seam check failed (seamRatio={m['seamRatio']} edgeRatio={m['edgeRmsRatio']})")
        if m["lowBandRatioBelow110Hz"] > 0.02:
            failures.append(f"{key}: low band too hot ({m['lowBandRatioBelow110Hz']})")
        if m["maxStep"] > 0.75:
            failures.append(f"{key}: harsh single-sample step {m['maxStep']} (> 0.75)")
        print(
            f"[check] {key:14s} {m['duration']:6.2f}s peak={m['peak']:.3f} rms={m['rms']:.3f} "
            f"seamRatio={m['seamRatio']} localSeam={m['localSeamRatio']} edgeRatio={m['edgeRmsRatio']} "
            f"low<110Hz={m['lowBandRatioBelow110Hz']:.4f}"
        )
    if failures:
        print("VALIDATION FAILED:")
        for f in failures:
            print("  -", f)
        return 1
    print("All wave variant loops passed validation.")
    return 0


def main() -> int:
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("--out", default=str(OUT_DIR))
    ap.add_argument("--validate", action="store_true")
    args = ap.parse_args()
    out_dir = Path(args.out)
    if args.validate:
        return validate(out_dir)
    generate(out_dir)
    return validate(out_dir)


if __name__ == "__main__":
    sys.exit(main())
