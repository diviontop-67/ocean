#!/usr/bin/env python3
"""
Original procedural menu audio for TEMPEST TIDE.

Generates all assets under assets/menu_audio/ using only numpy + the stdlib
wave writer (no external samples, no scipy dependency, no copyrighted material):

  menu_amb_wind_surf.wav  32.0 s  seamless loop  quiet distant harbor wind + low surf + low drone
  menu_amb_harbor.wav     24.0 s  seamless loop  nearby water lapping + wood creaks + lantern tinks
  menu_music_loop.wav     36.0 s  seamless loop  restrained nautical pad / horn / lute / frame drum
  ui_select.wav            0.18 s one-shot        quiet paper/wood tick
  ui_confirm.wav           1.60 s one-shot        map/paper/wood confirmation + soft D-minor swell
  ui_panel_open.wav        0.52 s one-shot        parchment rustle + lift
  ui_panel_close.wav       0.48 s one-shot        parchment settle + wooden thud
  ui_slider.wav            0.08 s one-shot        tiny wood tick
  ui_skip.wav              0.22 s one-shot        paper flick + wood click
  voyage_transition.wav    1.90 s one-shot        map folds + route wipe whoosh + soft swell

Loop correctness:
  * Beds/music are built from circularly filtered noise (FFT) and circularly
    wrapped events. Modulators use integer cycles per loop, so frame N-1 joins
    frame 0 with no click and no gain discontinuity.
  * UI + transition one-shots start and end at exact zero with raised-cosine edges.

Usage:
  python tools/gen_menu_audio.py
  python tools/gen_menu_audio.py --out assets/menu_audio --only loops
  python tools/gen_menu_audio.py --validate

Writes assets/menu_audio/menu_audio_manifest.json (raw file metrics; the upload
step mirrors this into _asset_ids_menu_audio.json with Roblox asset IDs).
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
DEFAULT_OUT = ROOT / "assets" / "menu_audio"

# Recommended runtime mix gains (linear), mirrored in src/menu/MenuAudio.luau.
MIX_GAINS = {
    "menu_amb_wind_surf": 0.72,
    "menu_amb_harbor": 0.38,
    "menu_music_loop": 0.30,
    "ui_select": 0.42,
    "ui_confirm": 0.52,
    "ui_panel_open": 0.46,
    "ui_panel_close": 0.46,
    "ui_slider": 0.30,
    "ui_skip": 0.42,
    "voyage_transition": 0.72,
}

LOOP_KEYS = ("menu_amb_wind_surf", "menu_amb_harbor", "menu_music_loop")
SHOT_KEYS = ("ui_select", "ui_confirm", "ui_panel_open", "ui_panel_close", "ui_slider", "ui_skip", "voyage_transition")


# ---------------------------------------------------------------------------
# DSP helpers (numpy only)
# ---------------------------------------------------------------------------


def rng(seed: int) -> np.random.Generator:
    return np.random.default_rng(seed)


def nsamp(duration: float) -> int:
    return int(round(duration * SR))


def t_axis(n: int) -> np.ndarray:
    return np.arange(n, dtype=np.float64) / SR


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


def circular_noise(n: int, r: np.random.Generator, gain_fn, highpass_hz: float = 24.0) -> np.ndarray:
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
    """Short zero-phase noise for one-shots; trimmed to duration, RMS 1, DC removed."""
    n = nsamp(duration)
    y = circular_noise(n, r, gain_fn)
    return y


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
    n = len(st)
    env = raised_cos_env(n, fade_in_s, fade_out_s)
    st = st * env[:, None]
    st[0, :] = 0.0
    st[-1, :] = 0.0
    return st


def equal_power_pan(pan: float) -> tuple[float, float]:
    ang = (float(np.clip(pan, -1.0, 1.0)) + 1.0) * math.pi * 0.25
    return math.cos(ang), math.sin(ang)


def stereo_from(mono: np.ndarray, pan: float = 0.0, width: float = 0.0, r: np.random.Generator | None = None) -> np.ndarray:
    gl, gr = equal_power_pan(pan)
    out = np.empty((len(mono), 2), dtype=np.float64)
    out[:, 0] = mono * gl
    out[:, 1] = mono * gr
    if width > 0.0 and len(mono) > 16:
        side = np.roll(mono, 7) if r is None else mono - np.roll(mono, 11)
        out[:, 0] += side * width
        out[:, 1] -= side * width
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


def add_shot(buf: np.ndarray, event: np.ndarray, start_s: float, gain: float = 1.0) -> None:
    """Add a stereo event into a non-circular buffer, clipped at bounds."""
    n = len(buf)
    if event.ndim == 1:
        event = np.stack([event, event], axis=1)
    start = int(round(start_s * SR))
    if start >= n or start + len(event) <= 0:
        return
    src0 = max(0, -start)
    dst0 = max(0, start)
    count = min(len(event) - src0, n - dst0)
    if count <= 0:
        return
    buf[dst0 : dst0 + count, :] += event[src0 : src0 + count, :] * gain


def soft_limit(x: np.ndarray, ceiling: float = 0.97) -> np.ndarray:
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


def finalize_loop(st: np.ndarray, peak: float, dc_hz: float = 18.0) -> np.ndarray:
    """Circular high-pass + peak normalization; does NOT fade edges (seamless loop)."""
    n = len(st)
    freqs = np.fft.rfftfreq(n, 1.0 / SR)
    for ch in range(2):
        spec = np.fft.rfft(st[:, ch])
        spec *= hp(dc_hz, 2.0)(freqs)
        st[:, ch] = np.fft.irfft(spec, n)
        st[:, ch] -= float(np.mean(st[:, ch]))
    st = soft_limit(norm_peak(st, 1.0))
    return norm_peak(st, peak)


def finalize_shot(st: np.ndarray, peak: float, fade_in_s: float = 0.002, fade_out_s: float = 0.06) -> np.ndarray:
    st = st - np.mean(st, axis=0, keepdims=True)
    st = soft_limit(norm_peak(st, 1.0))
    st = fade_edges(st, fade_in_s, fade_out_s)
    return norm_peak(st, peak)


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
# 1. Continuous loading/title bed  (32 s seamless loop)
# ---------------------------------------------------------------------------


def gen_menu_amb_wind_surf(duration: float = 32.0) -> np.ndarray:
    n = nsamp(duration)
    t = np.arange(n, dtype=np.float64) / n  # 0..1 over the loop
    r = rng(101)

    # --- distant harbor wind (mid/side, slow periodic gusts) ---------------
    wind_mid = circular_noise(n, r, lambda f: bp(65, 820, 1.5)(f) * pinkish(f, 70, 0.55))
    wind_side = circular_noise(n, r, lambda f: bp(160, 1300, 1.5)(f) * pinkish(f, 160, 0.35))
    gust_l = 0.55 + 0.27 * np.cos(TWO_PI * 3 * t - 0.55) + 0.18 * np.cos(TWO_PI * 5 * t + 1.05)
    gust_r = 0.55 + 0.25 * np.cos(TWO_PI * 3 * t - 0.78) + 0.20 * np.cos(TWO_PI * 5 * t + 0.82)
    wind = np.empty((n, 2), dtype=np.float64)
    wind[:, 0] = wind_mid * 0.85 + wind_side * 0.42 * gust_l
    wind[:, 1] = wind_mid * 0.85 - wind_side * 0.42 * gust_r
    wind[:, 0] *= gust_l
    wind[:, 1] *= gust_r
    # faint mast/rigging resonance in the distance
    whistle = circular_noise(n, r, lambda f: gauss_band(392.0, 0.095)(f) * hp(200, 2)(f))
    whistle_env = np.clip(0.50 + 0.32 * np.cos(TWO_PI * 3 * t - 0.95) + 0.18 * np.cos(TWO_PI * 7 * t + 0.35), 0.05, 1.2)
    whistle_st = np.stack([whistle * whistle_env * 0.9, np.roll(whistle, 211) * whistle_env * 0.8], axis=1)
    wind = norm_peak(wind, 1.0)
    whistle_st = norm_peak(whistle_st, 1.0)

    # --- low surf: four very soft swells per loop + delayed foam wash -------
    low_l = circular_noise(n, r, lambda f: bp(26, 360, 1.5)(f) * pinkish(f, 35, 0.42))
    low_r = circular_noise(n, r, lambda f: bp(28, 390, 1.5)(f) * pinkish(f, 36, 0.42))
    wash_l = circular_noise(n, r, lambda f: bp(480, 2600, 1.5)(f) * pinkish(f, 500, 0.25))
    wash_r = circular_noise(n, r, lambda f: bp(520, 2800, 1.5)(f) * pinkish(f, 520, 0.25))
    swell_l = 0.28 + 0.72 * (0.5 - 0.5 * np.cos(TWO_PI * (4 * t + 0.06))) ** 1.30
    swell_r = 0.28 + 0.72 * (0.5 - 0.5 * np.cos(TWO_PI * (4 * t - 0.04))) ** 1.30
    micro_l = 1.0 + 0.10 * np.cos(TWO_PI * 13 * t + 0.2) + 0.05 * np.cos(TWO_PI * 7 * t + 1.4)
    micro_r = 1.0 + 0.10 * np.cos(TWO_PI * 13 * t + 0.9) + 0.05 * np.cos(TWO_PI * 7 * t + 2.1)
    wash_env_l = 0.06 + 0.94 * (0.5 - 0.5 * np.cos(TWO_PI * (4 * t - 0.030))) ** 2.4
    wash_env_r = 0.06 + 0.94 * (0.5 - 0.5 * np.cos(TWO_PI * (4 * t - 0.045))) ** 2.4
    surf = np.empty((n, 2), dtype=np.float64)
    surf[:, 0] = low_l * swell_l * micro_l + wash_l * wash_env_l * 0.17
    surf[:, 1] = low_r * swell_r * micro_r + wash_r * wash_env_r * 0.17
    surf = norm_peak(surf, 1.0)

    # --- very low tension drone (exactly circular partials) -----------------
    drone = np.zeros((n, 2), dtype=np.float64)
    t_samples = np.arange(n, dtype=np.float64) / n
    drone_notes = [(73.416, 0.115), (110.0, 0.060), (146.832, 0.030), (220.0, 0.014)]
    for idx, (freq, amp) in enumerate(drone_notes):
        k = int(round(freq * duration))
        f1 = k / duration
        f2 = (k + 1) / duration  # 1 cycle/loop beat
        ph_a = 0.71 * idx
        ph_b = 1.93 * idx + 0.4
        lfo_l = 0.72 + 0.28 * np.cos(TWO_PI * (2 + idx) * t + 0.4 * idx)
        lfo_r = 0.72 + 0.28 * np.cos(TWO_PI * (2 + idx) * t + 0.4 * idx + 0.8)
        car_l = np.sin(TWO_PI * k * t_samples + ph_a) + 0.85 * np.sin(TWO_PI * (k + 1) * t_samples + ph_b)
        car_r = np.sin(TWO_PI * k * t_samples + ph_a + 0.32) + 0.85 * np.sin(TWO_PI * (k + 1) * t_samples + ph_b + 0.28)
        if 2 * k < n // 2:
            car_l += 0.10 * np.sin(TWO_PI * (2 * k) * t_samples + 1.1)
            car_r += 0.10 * np.sin(TWO_PI * (2 * k) * t_samples + 1.5)
        drone[:, 0] += car_l * lfo_l * amp
        drone[:, 1] += car_r * lfo_r * amp
    drone = norm_peak(drone, 1.0)

    # --- mix ----------------------------------------------------------------
    mix = wind * 0.30 + surf * 0.62 + whistle_st * 0.055 + drone * 0.16
    return finalize_loop(mix, peak=0.62, dc_hz=18.0)


# ---------------------------------------------------------------------------
# 2. Title ambience layer  (24 s seamless loop)
# ---------------------------------------------------------------------------


def _bubble(buf: np.ndarray, r: np.random.Generator, start_s: float, pan: float, amp: float) -> None:
    dur = float(r.uniform(0.025, 0.065))
    m = nsamp(dur)
    tt = np.arange(m) / SR
    f0 = float(r.uniform(520.0, 1320.0))
    f1 = f0 * float(r.uniform(1.18, 1.55))
    f = f0 + (f1 - f0) * (tt / dur)
    phase = TWO_PI * np.cumsum(f) / SR
    env = np.exp(-tt / (dur * 0.34)) * np.minimum(1.0, tt / 0.0025)
    env[-max(2, m // 8):] *= np.linspace(1.0, 0.0, max(2, m // 8))
    sig = np.sin(phase) * env
    gl, gr = equal_power_pan(pan)
    ev = np.stack([sig * gl, sig * gr], axis=1) * amp
    add_circular(buf, ev, start_s)


def _lap_event(duration: float, r: np.random.Generator, pan: float, gain: float) -> np.ndarray:
    n = nsamp(duration)
    tt = t_axis(n)
    atk_lo = float(r.uniform(0.10, 0.19))
    dec_lo = float(r.uniform(0.36, 0.62))
    env_lo = (1.0 - np.exp(-tt / atk_lo)) * np.exp(-tt / dec_lo)
    env_lo /= max(float(np.max(env_lo)), 1e-9)

    atk_mid = atk_lo + float(r.uniform(0.03, 0.08))
    dec_mid = float(r.uniform(0.22, 0.42))
    env_mid = (1.0 - np.exp(-np.maximum(tt - 0.035, 0.0) / atk_mid)) * np.exp(-tt / dec_mid)
    env_mid /= max(float(np.max(env_mid)), 1e-9)

    env_hi = (1.0 - np.exp(-np.maximum(tt - 0.08, 0.0) / 0.11)) * np.exp(-tt / 0.20)
    env_hi /= max(float(np.max(env_hi)), 1e-9)

    lo_l = shaped_noise_event(duration, r, lambda f: bp(105, 520, 1.5)(f) * pinkish(f, 120, 0.45)) * env_lo
    lo_r = shaped_noise_event(duration, r, lambda f: bp(110, 560, 1.5)(f) * pinkish(f, 130, 0.45)) * env_lo
    mid_l = shaped_noise_event(duration, r, lambda f: bp(430, 1750, 1.5)(f)) * env_mid
    mid_r = shaped_noise_event(duration, r, lambda f: bp(470, 1900, 1.5)(f)) * env_mid
    hi_l = shaped_noise_event(duration, r, lambda f: bp(1500, 3800, 1.5)(f)) * env_hi
    hi_r = shaped_noise_event(duration, r, lambda f: bp(1650, 4200, 1.5)(f)) * env_hi

    mono_lo = norm_rms(lo_l, 1.0) * 0.68
    mono_mid_l = norm_rms(mid_l, 1.0) * 0.30
    mono_mid_r = norm_rms(mid_r, 1.0) * 0.30
    mono_hi_l = norm_rms(hi_l, 1.0) * 0.11
    mono_hi_r = norm_rms(hi_r, 1.0) * 0.11

    gl, gr = equal_power_pan(pan * 0.75)
    # Center low body with decorrelated upper wash for a wider near-shore feel.
    ev = np.empty((n, 2), dtype=np.float64)
    ev[:, 0] = norm_rms(lo_l * env_lo, 1.0) * 0.68 + mono_mid_l + mono_hi_l
    ev[:, 1] = norm_rms(lo_r * env_lo, 1.0) * 0.68 + mono_mid_r + mono_hi_r
    ev[:, 0] *= (1.0 + 0.22 * pan) * gl * 1.414 * 0.75
    ev[:, 1] *= (1.0 - 0.22 * pan) * gr * 1.414 * 0.75
    ev = fade_edges(ev, 0.015, 0.18)
    ev = norm_peak(ev, 1.0) * gain

    # sparse gurgling bubbles tucked inside the lap
    nb = int(r.integers(3, 8))
    for _ in range(nb):
        _bubble(ev, r, float(r.uniform(0.06, max(0.08, duration - 0.18))), float(np.clip(pan + r.uniform(-0.35, 0.35), -0.9, 0.9)), float(r.uniform(0.025, 0.075)))
    return ev


def _creak_event(duration: float, r: np.random.Generator, f_start: float, f_end: float, pan: float) -> np.ndarray:
    n = nsamp(duration)
    tt = t_axis(n)
    wobble = float(r.uniform(2.1, 3.4)) * np.sin(TWO_PI * float(r.uniform(1.4, 2.2)) * tt + float(r.uniform(0, TWO_PI)))
    f = f_start + (f_end - f_start) * (tt / duration) + wobble
    phase = TWO_PI * np.cumsum(f) / SR
    rate = float(r.uniform(7.5, 13.5))
    pulses = 0.30 + 0.70 * (0.5 + 0.5 * np.sin(TWO_PI * rate * tt + float(r.uniform(0, TWO_PI)))) ** 2.2
    env = np.sin(np.pi * tt / duration) ** 1.25
    tone = (
        np.sin(phase)
        + 0.42 * np.sin(2.0 * phase + 0.35)
        + 0.20 * np.sin(3.0 * phase + 1.05)
        + 0.09 * np.sin(4.0 * phase + 0.2)
    )
    grit = shaped_noise_event(duration, r, bp(f_start * 1.6, f_end * 3.0, 2.0)) * 0.28
    sig = (tone * 0.80 + grit) * pulses * env
    st = stereo_from(sig, pan=pan, width=0.08)
    st = fade_edges(st, 0.045, 0.09)
    return norm_peak(st, 1.0)


def _lantern_tink(duration: float, r: np.random.Generator, base_hz: float, pan: float) -> np.ndarray:
    n = nsamp(duration)
    tt = t_axis(n)
    env_main = np.minimum(1.0, tt / 0.002) * np.exp(-tt / (duration * 0.26))
    sig = (
        np.sin(TWO_PI * base_hz * tt + 0.2) * env_main
        + 0.34 * np.sin(TWO_PI * base_hz * 2.73 * tt + 1.1) * np.minimum(1.0, tt / 0.001) * np.exp(-tt / (duration * 0.14))
        + 0.12 * np.sin(TWO_PI * base_hz * 5.21 * tt + 0.7) * np.exp(-tt / (duration * 0.08))
    )
    st = stereo_from(sig, pan=pan, width=0.06)
    return norm_peak(fade_edges(st, 0.002, 0.08), 1.0)


def gen_menu_amb_harbor(duration: float = 24.0) -> np.ndarray:
    n = nsamp(duration)
    t = np.arange(n, dtype=np.float64) / n
    r = rng(202)
    buf = np.zeros((n, 2), dtype=np.float64)

    # --- distant wind bed ---------------------------------------------------
    w_mid = circular_noise(n, r, lambda f: bp(120, 780, 1.5)(f) * pinkish(f, 130, 0.5))
    w_side = circular_noise(n, r, lambda f: bp(280, 1400, 1.5)(f))
    gust_l = 0.55 + 0.28 * np.cos(TWO_PI * 3 * t - 0.2) + 0.16 * np.cos(TWO_PI * 4 * t + 1.2)
    gust_r = 0.55 + 0.26 * np.cos(TWO_PI * 3 * t - 0.45) + 0.18 * np.cos(TWO_PI * 4 * t + 0.9)
    wind = np.empty((n, 2), dtype=np.float64)
    wind[:, 0] = (w_mid * 0.9 + w_side * 0.36) * gust_l
    wind[:, 1] = (w_mid * 0.9 - w_side * 0.36) * gust_r
    wind_buf = norm_peak(wind, 1.0)

    # --- nearby water lapping ----------------------------------------------
    laps = np.zeros((n, 2), dtype=np.float64)
    lap_times = [0.35, 2.55, 4.75, 7.05, 9.15, 11.35, 13.55, 15.65, 17.95, 20.05, 22.15]
    for i, base_t in enumerate(lap_times):
        st = float(base_t + r.uniform(-0.28, 0.28)) % duration
        dur = float(r.uniform(1.35, 1.85))
        pan = float(r.uniform(-0.52, 0.52))
        gain = float(r.uniform(0.62, 1.0))
        ev = _lap_event(dur, r, pan, gain)
        add_circular(laps, ev, st)
    laps = norm_peak(laps, 1.0)

    # --- subtle wood creaks -------------------------------------------------
    creaks = np.zeros((n, 2), dtype=np.float64)
    creak_specs = [
        (5.55, 0.95, 182.0, 224.0, -0.36, 0.95),
        (13.15, 1.10, 158.0, 196.0, 0.31, 0.88),
        (21.35, 0.82, 205.0, 228.0, -0.16, 0.78),
    ]
    for t0, dur, f0, f1, pan, g in creak_specs:
        ev = _creak_event(dur, r, f0, f1, pan)
        add_circular(creaks, ev, t0, g)
    creaks = norm_peak(creaks, 1.0)

    # --- faint lantern tinks ------------------------------------------------
    lanterns = np.zeros((n, 2), dtype=np.float64)
    for t0, hz, pan, g in [(3.42, 1310.0, 0.42, 0.8), (12.05, 1480.0, -0.48, 0.65), (19.62, 1210.0, 0.3, 0.85)]:
        ev = _lantern_tink(0.55, r, hz, pan)
        add_circular(lanterns, ev, t0, g)
    lanterns = norm_peak(lanterns, 1.0)

    mix = wind_buf * 0.24 + laps * 0.78 + creaks * 0.22 + lanterns * 0.035
    return finalize_loop(mix, peak=0.55, dc_hz=22.0)


# ---------------------------------------------------------------------------
# 3. Gentle nautical menu music loop  (36 s, 80 BPM, 12 bars, seamless)
# ---------------------------------------------------------------------------

NOTE = {
    "A1": 55.000, "Bb1": 58.270, "C2": 65.406, "D2": 73.416, "E2": 82.407, "F2": 87.307, "G2": 97.999,
    "A2": 110.000, "Bb2": 116.541, "B2": 123.471, "C3": 130.813, "C#3": 138.591, "D3": 146.832,
    "E3": 164.814, "F3": 174.614, "G3": 195.998, "A3": 220.000, "Bb3": 233.082, "C4": 261.626,
    "C#4": 277.183, "D4": 293.665, "E4": 329.628, "F4": 349.228, "G4": 391.995, "A4": 440.000,
}

# Original 12-bar modal progression (D minor with a VI / VII / V lift, no borrowed melody).
PROGRESSION = [
    ("Dm", "D2", ("D3", "F3", "A3")),
    ("Dm", "D2", ("D3", "F3", "A3")),
    ("Bb", "Bb1", ("Bb2", "D3", "F3")),
    ("F", "F2", ("F3", "A3", "C4")),
    ("Dm", "D2", ("D3", "F3", "A3")),
    ("C", "C2", ("C3", "E3", "G3")),
    ("Bb", "Bb1", ("Bb2", "D3", "F3")),
    ("A", "A1", ("A2", "C#3", "E3")),
    ("Dm", "D2", ("D3", "F3", "A3")),
    ("F", "F2", ("F3", "A3", "C4")),
    ("Bb", "Bb1", ("Bb2", "D3", "F3")),
    ("C", "C2", ("C3", "E3", "G3")),
]

# Original sparse plucked motif (seconds into loop, note).
MOTIF = [
    (1.50, "A3"), (3.75, "D4"), (4.50, "F4"),
    (6.75, "D4"), (7.50, "Bb3"), (10.50, "C4"),
    (12.75, "A3"), (13.50, "D4"), (15.75, "G3"), (16.50, "E3"),
    (18.75, "F3"), (19.50, "A3"), (21.75, "E4"), (22.50, "C#4"),
    (24.75, "D4"), (25.50, "A3"), (27.75, "C4"), (28.50, "A3"),
    (30.75, "Bb3"), (31.50, "D4"), (33.75, "E3"), (34.50, "G3"),
]


def _strings_note(freq: float, dur: float, r: np.random.Generator, attack: float, release: float, gain: float = 1.0) -> np.ndarray:
    n = nsamp(dur)
    tt = t_axis(n)
    env = raised_cos_env(n, attack, release)
    # gentle bow breathing
    env = env * (0.90 + 0.10 * np.sin(np.pi * np.clip(tt / max(dur, 1e-6), 0.0, 1.0)))
    out = np.zeros((n, 2), dtype=np.float64)
    voices = [(-0.0027, -0.42, 0.0), (0.0014, 0.28, 1.3), (0.0042, 0.10, 2.4)]
    hmax = max(1, min(6, int(3800.0 // max(freq, 1.0))))
    for det, pan, ph0 in voices:
        f = freq * (1.0 + det)
        vib = 1.0 + 0.0020 * np.sin(TWO_PI * 4.6 * tt + ph0 * 1.7) * np.minimum(1.0, tt / 0.75)
        phase = TWO_PI * np.cumsum(f * vib) / SR + ph0
        sig = np.zeros(n, dtype=np.float64)
        norm = 0.0
        for h in range(1, hmax + 1):
            amp = (0.55 if h % 2 == 0 else 1.0) / (h ** 1.85)
            sig += amp * np.sin(h * phase + 0.31 * h + ph0)
            norm += amp * amp
        sig *= env * (0.85 / math.sqrt(max(norm, 1e-9)))
        gl, gr = equal_power_pan(pan)
        out[:, 0] += sig * gl
        out[:, 1] += sig * gr
    return out * gain


def _horn_note(freq: float, dur: float, r: np.random.Generator, attack: float, release: float, gain: float = 1.0) -> np.ndarray:
    n = nsamp(dur)
    tt = t_axis(n)
    env = raised_cos_env(n, attack, release)
    env = env * (0.88 + 0.12 * np.sin(np.pi * np.clip(tt / max(dur, 1e-6), 0.0, 1.0)))
    vib = 1.0 + 0.0014 * np.sin(TWO_PI * 4.1 * tt + 0.6) * np.minimum(1.0, tt / 1.0)
    phase = TWO_PI * np.cumsum(freq * vib) / SR
    hmax = max(1, min(5, int(2200.0 // max(freq, 1.0))))
    sig = np.zeros(n, dtype=np.float64)
    norm = 0.0
    for h in range(1, hmax + 1):
        amp = 1.0 / (h ** 2.05)
        sig += amp * np.sin(h * phase + 0.41 * h)
        norm += amp * amp
    sig *= env / math.sqrt(max(norm, 1e-9))
    # warm second voice, very slightly detuned
    det = 1.0018
    phase2 = TWO_PI * np.cumsum(freq * det * vib) / SR + 0.8
    sig2 = np.zeros(n, dtype=np.float64)
    for h in range(1, hmax + 1):
        amp = 1.0 / (h ** 2.05)
        sig2 += amp * np.sin(h * phase2 + 0.25 * h)
    sig2 *= env / math.sqrt(max(norm, 1e-9)) * 0.45
    out = np.empty((n, 2), dtype=np.float64)
    mono = sig + sig2
    gl, gr = equal_power_pan(0.0)
    out[:, 0] = mono * gl * 1.0
    out[:, 1] = mono * gr * 1.08
    return out * gain


def _pluck_note(freq: float, dur: float, r: np.random.Generator, pan: float = 0.0) -> np.ndarray:
    n = nsamp(dur)
    tt = t_axis(n)
    attack = np.minimum(1.0, tt / 0.004)
    tau = float(np.clip(0.58 - freq * 0.00035, 0.26, 0.52))
    sig = np.zeros(n, dtype=np.float64)
    for h in range(1, 6):
        detune = math.sqrt(1.0 + 0.00045 * h * h)
        decay = np.exp(-tt * (1.0 + 0.55 * (h - 1)) / tau)
        sig += (1.0 / (h ** 1.35)) * np.sin(TWO_PI * freq * h * detune * tt + 0.17 * h) * decay
    sig *= attack
    env_tail = np.ones(n, dtype=np.float64)
    tail = int(0.12 * SR)
    env_tail[-tail:] = 0.5 + 0.5 * np.cos(np.pi * np.arange(tail) / tail)
    sig *= env_tail
    return stereo_from(sig, pan=pan, width=0.07)


def _frame_drum(r: np.random.Generator, pitch: float = 1.0, accent: float = 1.0, pan: float = 0.0) -> np.ndarray:
    dur = 0.62
    n = nsamp(dur)
    tt = t_axis(n)
    f = (86.0 - 28.0 * np.minimum(tt / 0.10, 1.0)) * pitch
    phase = TWO_PI * np.cumsum(f) / SR
    body = np.sin(phase) * np.exp(-tt / 0.155)
    overtone = 0.24 * np.sin(1.53 * phase + 0.5) * np.exp(-tt / 0.075)
    skin_n = nsamp(0.12)
    skin = shaped_noise_event(0.12, r, bp(190, 1100, 1.5)) * np.exp(-t_axis(skin_n) / 0.026)
    sig = body + overtone
    sig[:skin_n] += skin * 0.22
    sig *= np.minimum(1.0, tt / 0.002)
    st = stereo_from(sig, pan=pan, width=0.05)
    st = fade_edges(st, 0.001, 0.10)
    return norm_peak(st, 1.0) * accent


def gen_menu_music_loop(duration: float = 36.0) -> np.ndarray:
    assert abs(duration - 36.0) < 1e-9
    n = nsamp(duration)
    r = rng(303)
    bar = 3.0
    beat = 0.75

    strings = np.zeros((n, 2), dtype=np.float64)
    horn = np.zeros((n, 2), dtype=np.float64)
    plucks = np.zeros((n, 2), dtype=np.float64)
    drums = np.zeros((n, 2), dtype=np.float64)

    # --- pads and horn ------------------------------------------------------
    for i, (_name, bass_note, pad_notes) in enumerate(PROGRESSION):
        start = i * bar - 0.12
        for j, name in enumerate(pad_notes):
            note_gain = (1.0, 0.80, 0.68)[j]
            if i in (3, 7, 9):  # tiny lift on the brighter bars
                note_gain *= 1.06
            ev = _strings_note(NOTE[name], 3.55, r, attack=0.78, release=1.20, gain=note_gain)
            add_circular(strings, ev, start)
        # soft octave halo on the top pad note (only on alternating bars)
        if i % 2 == 0:
            ev = _strings_note(NOTE[pad_notes[-1]] * 2.0, 3.30, r, attack=1.0, release=1.25, gain=0.20)
            add_circular(strings, ev, start + 0.05)
        # horn root + fifth-ish octave warmth
        bf = NOTE[bass_note]
        add_circular(horn, _horn_note(bf, 3.65, r, attack=0.95, release=1.30, gain=0.95), i * bar - 0.1)
        add_circular(horn, _horn_note(bf * 2.0, 3.55, r, attack=1.05, release=1.30, gain=0.34), i * bar - 0.05)
    strings = norm_peak(strings, 1.0)
    horn = norm_peak(horn, 1.0)

    # --- plucked motif ------------------------------------------------------
    for k, (when, name) in enumerate(MOTIF):
        pan = (-0.24 if k % 2 == 0 else 0.24) + 0.06 * math.sin(k * 1.7)
        ev = _pluck_note(NOTE[name], 1.25, r, pan=pan)
        add_circular(plucks, ev, when - 0.01, 0.62 + 0.15 * math.sin(k * 0.9))
    plucks = norm_peak(plucks, 1.0)

    # --- sparse frame drum --------------------------------------------------
    for i in range(12):
        add_circular(drums, _frame_drum(r, pitch=1.0, accent=0.95 if i % 4 == 0 else 0.78, pan=-0.05), i * bar)
        if i % 2 == 1:
            add_circular(drums, _frame_drum(r, pitch=1.12, accent=0.42, pan=0.10), i * bar + beat * 2.0)
        if i in (3, 7, 11):
            add_circular(drums, _frame_drum(r, pitch=1.18, accent=0.22, pan=-0.12), i * bar + beat * 3.0)
    drums = norm_peak(drums, 1.0)

    # --- mix: restrained; pads carry the loop, drums stay soft --------------
    mix = strings * 0.62 + horn * 0.20 + plucks * 0.27 + drums * 0.15
    return finalize_loop(mix, peak=0.52, dc_hz=24.0)


# ---------------------------------------------------------------------------
# 4. UI one-shots
# ---------------------------------------------------------------------------


def _paper_layer(duration: float, r: np.random.Generator, lo: float, hi: float, attack: float, decay: float, crackle: float = 0.0) -> np.ndarray:
    n = nsamp(duration)
    tt = t_axis(n)
    env = (1.0 - np.exp(-tt / max(attack, 1e-4))) * np.exp(-tt / max(decay, 1e-4))
    env /= max(float(np.max(env)), 1e-9)
    if crackle > 0.0:
        mod = np.zeros(n, dtype=np.float64)
        count = max(4, int(duration * 85))
        for _ in range(count):
            pos = int(r.uniform(0, n - 1))
            width = int(r.uniform(24, 130))
            seg = np.hanning(width) * float(r.uniform(0.25, 1.0))
            end = min(n, pos + width)
            mod[pos:end] += seg[: end - pos]
        mod = 0.55 + 0.45 * np.clip(mod / max(float(np.max(mod)), 1e-9), 0.0, 1.2) * crackle
        env = env * mod
    left = shaped_noise_event(duration, r, bp(lo, hi, 1.5)) * env
    right = shaped_noise_event(duration, r, bp(lo * 1.05, hi * 1.08, 1.5)) * env
    st = np.stack([left, right], axis=1)
    return norm_peak(st, 1.0)


def _wood_knock(duration: float, r: np.random.Generator, f_lo: float, f_hi: float, decay: float, pan: float = 0.0) -> np.ndarray:
    n = nsamp(duration)
    tt = t_axis(n)
    env = np.minimum(1.0, tt / 0.0015) * np.exp(-tt / decay)
    sig = (
        np.sin(TWO_PI * (f_lo + (f_hi - f_lo) * np.exp(-tt / (decay * 0.45))) * tt) * env
        + 0.42 * np.sin(TWO_PI * f_hi * 1.83 * tt + 0.4) * np.exp(-tt / (decay * 0.55)) * np.minimum(1.0, tt / 0.001)
    )
    tap = shaped_noise_event(duration, r, bp(500, 2600, 1.5)) * np.exp(-tt / 0.014) * 0.22
    sig = sig + tap
    st = stereo_from(sig, pan=pan, width=0.05)
    return norm_peak(fade_edges(st, 0.001, min(0.06, duration * 0.5)), 1.0)


def gen_ui_select() -> np.ndarray:
    dur = 0.18
    n = nsamp(dur)
    r = rng(401)
    buf = np.zeros((n, 2), dtype=np.float64)
    add_shot(buf, _paper_layer(0.09, r, 1300, 4200, 0.0015, 0.017, crackle=0.35), 0.0, 0.42)
    add_shot(buf, _wood_knock(0.10, r, 340, 420, 0.030, pan=0.04), 0.0, 0.62)
    add_shot(buf, _wood_knock(0.07, r, 520, 640, 0.017, pan=-0.05), 0.004, 0.18)
    return finalize_shot(buf, peak=0.42, fade_in_s=0.0015, fade_out_s=0.045)


def gen_ui_confirm() -> np.ndarray:
    dur = 1.60
    n = nsamp(dur)
    r = rng(402)
    buf = np.zeros((n, 2), dtype=np.float64)
    # map/paper confirmation folds
    add_shot(buf, _paper_layer(0.40, r, 700, 3100, 0.035, 0.10, crackle=0.75), 0.00, 0.32)
    add_shot(buf, _paper_layer(0.32, r, 1100, 4200, 0.020, 0.07, crackle=0.55), 0.17, 0.19)
    # wooden confirm knock
    add_shot(buf, _wood_knock(0.28, r, 150, 205, 0.075, pan=0.0), 0.02, 0.55)
    add_shot(buf, _wood_knock(0.16, r, 330, 410, 0.034, pan=0.10), 0.03, 0.22)
    # restrained warm D-minor swell (original voicing: D3 A3 D4 F4 + A4 shimmer)
    tt = t_axis(n)
    env = (1.0 - np.exp(-tt / 0.14)) * np.exp(-np.maximum(tt - 0.18, 0.0) / 0.52)
    env *= raised_cos_env(n, 0.05, 0.55)
    env /= max(float(np.max(env)), 1e-9)
    chord = [(146.832, 0.55, -0.18), (220.000, 0.42, 0.20), (293.665, 0.32, -0.06), (349.228, 0.22, 0.24), (440.000, 0.10, 0.0)]
    for freq, amp, pan in chord:
        sig = np.zeros(n, dtype=np.float64)
        for h, ha in ((1, 1.0), (2, 0.24), (3, 0.11), (4, 0.05)):
            sig += ha * np.sin(TWO_PI * freq * h * tt + 0.37 * h + freq * 0.01) * np.exp(-tt * 0.35 * (h - 1))
        gl, gr = equal_power_pan(pan)
        ev = np.stack([sig * gl, sig * gr], axis=1) * (env * amp * 0.35)[:, None]
        buf += ev
    return finalize_shot(buf, peak=0.62, fade_in_s=0.002, fade_out_s=0.22)


def gen_ui_panel_open() -> np.ndarray:
    dur = 0.52
    n = nsamp(dur)
    r = rng(403)
    buf = np.zeros((n, 2), dtype=np.float64)
    add_shot(buf, _paper_layer(0.50, r, 780, 3900, 0.085, 0.19, crackle=0.8), 0.0, 0.58)
    add_shot(buf, _paper_layer(0.26, r, 1200, 4800, 0.030, 0.10, crackle=0.5), 0.10, 0.24)
    add_shot(buf, _wood_knock(0.18, r, 175, 230, 0.060, pan=0.02), 0.035, 0.30)
    return finalize_shot(buf, peak=0.44, fade_in_s=0.003, fade_out_s=0.08)


def gen_ui_panel_close() -> np.ndarray:
    dur = 0.48
    n = nsamp(dur)
    r = rng(404)
    buf = np.zeros((n, 2), dtype=np.float64)
    add_shot(buf, _paper_layer(0.44, r, 650, 3300, 0.035, 0.13, crackle=0.75), 0.0, 0.54)
    add_shot(buf, _paper_layer(0.22, r, 950, 3600, 0.018, 0.07, crackle=0.45), 0.15, 0.20)
    add_shot(buf, _wood_knock(0.22, r, 135, 185, 0.070, pan=-0.02), 0.065, 0.42)
    return finalize_shot(buf, peak=0.44, fade_in_s=0.003, fade_out_s=0.09)


def gen_ui_slider() -> np.ndarray:
    dur = 0.08
    n = nsamp(dur)
    r = rng(405)
    buf = np.zeros((n, 2), dtype=np.float64)
    add_shot(buf, _paper_layer(0.055, r, 1500, 4600, 0.0010, 0.010, crackle=0.25), 0.0, 0.34)
    add_shot(buf, _wood_knock(0.065, r, 560, 690, 0.016, pan=-0.03), 0.0, 0.55)
    return finalize_shot(buf, peak=0.30, fade_in_s=0.001, fade_out_s=0.025)


def gen_ui_skip() -> np.ndarray:
    dur = 0.22
    n = nsamp(dur)
    r = rng(406)
    buf = np.zeros((n, 2), dtype=np.float64)
    add_shot(buf, _paper_layer(0.16, r, 1200, 5200, 0.006, 0.040, crackle=0.55), 0.0, 0.48)
    add_shot(buf, _wood_knock(0.10, r, 430, 560, 0.022, pan=0.04), 0.012, 0.45)
    add_shot(buf, _paper_layer(0.12, r, 800, 2600, 0.02, 0.05, crackle=0.4), 0.055, 0.18)
    return finalize_shot(buf, peak=0.44, fade_in_s=0.0015, fade_out_s=0.06)


def gen_voyage_transition() -> np.ndarray:
    dur = 1.90
    n = nsamp(dur)
    r = rng(407)
    buf = np.zeros((n, 2), dtype=np.float64)

    # --- map fold / page-turn flaps ----------------------------------------
    add_shot(buf, _paper_layer(0.44, r, 620, 3000, 0.030, 0.11, crackle=0.9), 0.02, 0.40)
    add_shot(buf, _paper_layer(0.38, r, 850, 3600, 0.040, 0.10, crackle=0.8), 0.20, 0.32)
    add_shot(buf, _paper_layer(0.44, r, 500, 2400, 0.050, 0.13, crackle=0.7), 0.42, 0.25)
    add_shot(buf, _wood_knock(0.22, r, 150, 210, 0.065, pan=-0.05), 0.05, 0.38)

    # --- route wipe whoosh: layered bands brightening then drifting down ----
    def sweep_env(center: float, width: float, peak_amp: float) -> np.ndarray:
        tt = t_axis(n)
        return peak_amp * np.exp(-0.5 * ((tt - center) / width) ** 2)

    layer_specs = [
        (0.55, 0.34, 0.32, bp(130, 520, 1.5)),
        (0.68, 0.32, 0.42, bp(420, 1700, 1.5)),
        (0.82, 0.28, 0.28, bp(1300, 4400, 1.5)),
    ]
    for center, width, amp, gain_fn in layer_specs:
        env = sweep_env(center, width, amp)
        wl = shaped_noise_event(dur, r, gain_fn) * env
        wr = shaped_noise_event(dur, r, gain_fn) * env
        buf[:, 0] += wl * 0.75
        buf[:, 1] += wr * 0.75
    # subtle stereo movement on the route wipe
    tt = t_axis(n)
    sweep_amt = np.exp(-0.5 * ((tt - 0.70) / 0.30) ** 2)
    swirl = shaped_noise_event(dur, r, bp(600, 2600, 1.5)) * sweep_amt * 0.16
    buf[:, 0] += swirl * (0.75 + 0.35 * np.sin(TWO_PI * 1.1 * tt))
    buf[:, 1] += swirl * (0.75 - 0.35 * np.sin(TWO_PI * 1.1 * tt))

    # --- soft warm swell (D2 A2 D3 A3 E4) starting mid-wipe -----------------
    tt = t_axis(n)
    env = np.zeros(n, dtype=np.float64)
    start = 0.40
    attack = 0.34
    hold_end = 1.03
    release = 0.62
    for i in range(n):
        if tt[i] < start:
            env[i] = 0.0
        elif tt[i] < start + attack:
            env[i] = 0.5 - 0.5 * math.cos(math.pi * (tt[i] - start) / attack)
        elif tt[i] < hold_end:
            env[i] = 1.0
        elif tt[i] < hold_end + release:
            env[i] = 0.5 + 0.5 * math.cos(math.pi * (tt[i] - hold_end) / release)
    swell_notes = [(73.416, 0.42, 0.0), (110.0, 0.36, 0.0), (146.832, 0.26, 0.0), (220.0, 0.20, 0.0), (329.628, 0.09, 0.0)]
    for freq, amp, pan in swell_notes:
        sig = np.zeros(n, dtype=np.float64)
        for h, ha in ((1, 1.0), (2, 0.22), (3, 0.08)):
            sig += ha * np.sin(TWO_PI * freq * h * tt + 0.25 * h + freq * 0.013)
        gl, gr = equal_power_pan(pan + 0.10 * math.sin(freq * 0.05))
        buf[:, 0] += sig * env * amp * gl * 0.30
        buf[:, 1] += sig * env * amp * gr * 0.30

    # --- quiet route-ink chime -------------------------------------------------
    chime_start = 0.92
    tt_c = tt
    for freq, amp, dec in [(659.255, 0.18, 0.62), (987.767, 0.11, 0.46), (1318.51, 0.055, 0.30)]:
        t_rel = np.maximum(tt_c - chime_start, 0.0)
        active = (tt_c >= chime_start).astype(np.float64)
        env_c = active * (0.5 - 0.5 * np.cos(np.pi * np.clip(t_rel / 0.012, 0.0, 1.0))) * np.exp(-t_rel * dec * 2.4)
        sig = np.sin(TWO_PI * freq * tt_c + 0.3) * env_c
        buf[:, 0] += sig * amp * 0.72
        buf[:, 1] += sig * amp * 0.76

    # --- closing wooden/rudder thump + soft tail -----------------------------
    add_shot(buf, _wood_knock(0.36, r, 95, 140, 0.10, pan=0.02), 1.20, 0.44)
    add_shot(buf, _paper_layer(0.30, r, 450, 1800, 0.04, 0.09, crackle=0.45), 1.24, 0.12)

    return finalize_shot(buf, peak=0.68, fade_in_s=0.004, fade_out_s=0.32)


# ---------------------------------------------------------------------------
# Registry, metrics, validation, manifest
# ---------------------------------------------------------------------------

GENERATORS = {
    "menu_amb_wind_surf": (lambda: gen_menu_amb_wind_surf(32.0), 32.0, True),
    "menu_amb_harbor": (lambda: gen_menu_amb_harbor(24.0), 24.0, True),
    "menu_music_loop": (lambda: gen_menu_music_loop(36.0), 36.0, True),
    "ui_select": (gen_ui_select, 0.18, False),
    "ui_confirm": (gen_ui_confirm, 1.60, False),
    "ui_panel_open": (gen_ui_panel_open, 0.52, False),
    "ui_panel_close": (gen_ui_panel_close, 0.48, False),
    "ui_slider": (gen_ui_slider, 0.08, False),
    "ui_skip": (gen_ui_skip, 0.22, False),
    "voyage_transition": (gen_voyage_transition, 1.90, False),
}


def wav_metrics(path: Path, loop: bool) -> dict:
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
    out = {
        "sampleRate": sr,
        "channels": ch,
        "bitDepth": width * 8,
        "frames": n,
        "duration": round(n / sr, 4),
        "peak": round(peak, 5),
        "rms": round(rms, 5),
        "peakDbfs": round(20.0 * math.log10(max(peak, 1e-9)), 2),
        "rmsDbfs": round(20.0 * math.log10(max(rms, 1e-9)), 2),
        "bytes": path.stat().st_size,
    }
    if loop:
        # seam jump relative to one-sample jump inside the loop, plus wrap RMS match
        seam = float(np.max(np.abs(data[0] - data[-1])))
        inner = float(np.sqrt(np.mean(np.diff(data, axis=0) ** 2)))
        first = float(np.sqrt(np.mean(data[: 2048] ** 2)))
        last = float(np.sqrt(np.mean(data[-2048:] ** 2)))
        out["seamJump"] = round(seam, 6)
        out["innerStepRms"] = round(inner, 6)
        out["seamRatio"] = round(seam / max(inner, 1e-9), 3)
        out["edgeRmsRatio"] = round(first / max(last, 1e-9), 3)
        out["loopSeamless"] = bool(seam <= max(inner * 4.0, 0.01) and 0.25 <= out["edgeRmsRatio"] <= 4.0)
    else:
        out["startAbsMax"] = round(float(np.max(np.abs(data[0]))), 6)
        out["endAbsMax"] = round(float(np.max(np.abs(data[-1]))), 6)
        out["trimmed"] = bool(out["startAbsMax"] <= 1e-4 and out["endAbsMax"] <= 1e-4)
    return out


def generate(out_dir: Path, only: str = "all") -> dict:
    out_dir.mkdir(parents=True, exist_ok=True)
    t0 = time.time()
    manifest_path = out_dir / "menu_audio_manifest.json"
    existing = {}
    if only != "all" and manifest_path.exists():
        try:
            prev = json.loads(manifest_path.read_text(encoding="utf-8"))
            if isinstance(prev, dict) and isinstance(prev.get("assets"), dict):
                existing = prev["assets"]
        except Exception:
            existing = {}
    results = dict(existing) if only != "all" else {}
    for key, (fn, duration_s, is_loop) in GENERATORS.items():
        if only == "loops" and not is_loop:
            continue
        if only == "shots" and is_loop:
            continue
        t_start = time.time()
        data = fn()
        expected = nsamp(duration_s)
        if len(data) != expected:
            raise RuntimeError(f"{key}: generated {len(data)} frames, expected {expected}")
        if is_loop:
            if float(np.max(np.abs(data))) > 0.98:
                raise RuntimeError(f"{key}: loop peak too hot before write")
        else:
            if float(np.max(np.abs(data[0]))) > 1e-4 or float(np.max(np.abs(data[-1]))) > 1e-4:
                raise RuntimeError(f"{key}: one-shot edges are not zero")
        path = out_dir / f"{key}.wav"
        write_wav(path, data, rng(900 + len(results)))
        metrics = wav_metrics(path, is_loop)
        results[key] = {
            "file": f"assets/menu_audio/{key}.wav",
            "duration": metrics["duration"],
            "loop": is_loop,
            "gain": MIX_GAINS[key],
            "metrics": metrics,
        }
        extra = ""
        if is_loop:
            extra = f" seamRatio={metrics['seamRatio']} edgeRmsRatio={metrics['edgeRmsRatio']} seamless={metrics['loopSeamless']}"
        else:
            extra = f" trimmed={metrics['trimmed']}"
        print(f"[gen] {key:20s} {metrics['duration']:6.2f}s peak={metrics['peak']:.3f} rms={metrics['rms']:.3f} ({time.time()-t_start:.2f}s){extra}")
    total = round(time.time() - t0, 2)
    ordered = {}
    for key in GENERATORS:
        if key in results:
            ordered[key] = results[key]
    manifest = {
        "title": "TEMPEST TIDE - menu audio manifest (raw local files)",
        "generatedBy": "tools/gen_menu_audio.py",
        "generatedAt": time.strftime("%Y-%m-%dT%H:%M:%SZ", time.gmtime()),
        "sampleRate": SR,
        "channels": 2,
        "bitDepth": 16,
        "origin": "100% original offline procedural synthesis (numpy); no external samples or copyrighted material",
        "generationSeconds": total,
        "assets": ordered,
    }
    manifest_path.write_text(json.dumps(manifest, indent=2) + "\n", encoding="utf-8")
    print(f"[gen] wrote {manifest_path} in {total:.2f}s")
    return manifest


def validate(out_dir: Path) -> int:
    failures = []
    for key, (_fn, duration_s, is_loop) in GENERATORS.items():
        path = out_dir / f"{key}.wav"
        if not path.exists():
            failures.append(f"{key}: missing file {path}")
            continue
        m = wav_metrics(path, is_loop)
        if abs(m["duration"] - duration_s) > 0.01:
            failures.append(f"{key}: duration {m['duration']} != {duration_s}")
        if m["sampleRate"] > 48000:
            failures.append(f"{key}: sample rate {m['sampleRate']} > 48000")
        if m["peak"] > 0.96:
            failures.append(f"{key}: peak too hot {m['peak']}")
        if is_loop and not m["loopSeamless"]:
            failures.append(f"{key}: loop seam failed ({m['seamRatio']}, {m['edgeRmsRatio']})")
        if not is_loop and not m["trimmed"]:
            failures.append(f"{key}: one-shot edges not zero")
        print(f"[check] {key:20s} {m['duration']:6.2f}s peak={m['peak']:.3f} rms={m['rms']:.3f}" + (f" seamRatio={m['seamRatio']} edgeRatio={m['edgeRmsRatio']}" if is_loop else f" trimmed={m['trimmed']}"))
    if failures:
        print("VALIDATION FAILED:")
        for f in failures:
            print("  -", f)
        return 1
    print("All menu audio files passed validation.")
    return 0


def reindex(out_dir: Path) -> dict:
    """Rebuild the raw manifest from existing WAV files (no regeneration)."""
    results = {}
    for key, (_fn, duration_s, is_loop) in GENERATORS.items():
        path = out_dir / f"{key}.wav"
        if not path.exists():
            print(f"[reindex] missing {path}")
            continue
        metrics = wav_metrics(path, is_loop)
        results[key] = {
            "file": f"assets/menu_audio/{key}.wav",
            "duration": metrics["duration"],
            "loop": is_loop,
            "gain": MIX_GAINS[key],
            "metrics": metrics,
        }
    manifest = {
        "title": "TEMPEST TIDE - menu audio manifest (raw local files)",
        "generatedBy": "tools/gen_menu_audio.py",
        "generatedAt": time.strftime("%Y-%m-%dT%H:%M:%SZ", time.gmtime()),
        "sampleRate": SR,
        "channels": 2,
        "bitDepth": 16,
        "origin": "100% original offline procedural synthesis (numpy); no external samples or copyrighted material",
        "assets": results,
    }
    manifest_path = out_dir / "menu_audio_manifest.json"
    manifest_path.write_text(json.dumps(manifest, indent=2) + "\n", encoding="utf-8")
    print(f"[reindex] wrote {manifest_path} ({len(results)} assets)")
    return manifest


def main() -> int:
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("--out", default=str(DEFAULT_OUT), help="output directory (default assets/menu_audio)")
    ap.add_argument("--only", choices=("all", "loops", "shots"), default="all")
    ap.add_argument("--validate", action="store_true", help="validate existing files without regenerating")
    ap.add_argument("--reindex", action="store_true", help="rebuild raw manifest from existing WAV files")
    args = ap.parse_args()
    out_dir = Path(args.out)
    if args.reindex:
        reindex(out_dir)
        return validate(out_dir)
    if args.validate:
        return validate(out_dir)
    generate(out_dir, args.only)
    if args.only == "all":
        return validate(out_dir)
    return 0


if __name__ == "__main__":
    sys.exit(main())
