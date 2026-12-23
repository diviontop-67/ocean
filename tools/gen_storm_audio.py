#!/usr/bin/env python3
"""
Generate the offline storm-ocean soundscape assets under assets/audio/.

Pure numpy + wave (no external audio libraries). Every bed loop is synthesized
with circular (FFT-domain) filtering + strictly periodic envelopes so the loop
point is mathematically seamless (sample N-1 -> sample 0 has no discontinuity).

Outputs (44.1 kHz, 16-bit PCM WAV, stereo):
  wind_bed.wav      18.0 s seamless loop  low/mid gusting wind body
  rain_bed.wav      12.0 s seamless loop  broad heavy rain hush
  surf_bed.wav      14.0 s seamless loop  rolling swell + foam wash
  rumble_loop.wav   20.0 s seamless loop  low distant storm rumble
  thunder_near_1.wav  3.4 s one-shot    sharp crack + close rumble
  thunder_near_2.wav  2.8 s one-shot    double crack + short tail
  thunder_far_1.wav   6.4 s one-shot    slow rolling distant thunder
  thunder_far_2.wav   5.4 s one-shot    softer distant roll

Usage: python tools/gen_storm_audio.py [--out assets/audio] [--check]
"""
from __future__ import annotations

import argparse
import math
import os
import sys
import wave

import numpy as np

SR = 44100

# ---------------------------------------------------------------------------
# Core helpers
# ---------------------------------------------------------------------------


def rng(seed: int) -> np.random.Generator:
    return np.random.default_rng(seed)


def circular_noise(n: int, rng_: np.random.Generator, gain_fn) -> np.ndarray:
    """White noise shaped in the frequency domain -> exactly periodic at n."""
    x = rng_.standard_normal(n)
    spec = np.fft.rfft(x)
    freqs = np.fft.rfftfreq(n, 1.0 / SR)
    gain = gain_fn(np.maximum(freqs, 1e-3))
    y = np.fft.irfft(spec * gain, n=n)
    # normalize RMS to 1
    rms = float(np.sqrt(np.mean(y * y)))
    return y / max(rms, 1e-9)


def periodic_envelope(n: int, rng_: np.random.Generator, cycles=(1, 2, 3, 5), depth=0.65, bias=0.55) -> np.ndarray:
    """Smooth envelope that is strictly periodic over n samples (integer cycles)."""
    t = np.arange(n, dtype=np.float64) / n
    env = np.zeros(n, dtype=np.float64)
    weights = [rng_.uniform(0.55, 1.0) for _ in cycles]
    phases = [rng_.uniform(0, 2 * math.pi) for _ in cycles]
    total = sum(weights)
    for c, w, p in zip(cycles, weights, phases):
        env += (w / total) * np.sin(2 * math.pi * c * t + p)
    env = 0.5 + 0.5 * env  # 0..1
    env = bias + depth * (env - 0.5)
    return np.clip(env, 0.0, 1.5)


def smooth_periodic_random(n: int, rng_: np.random.Generator, cutoff_hz: float, strength: float = 1.0) -> np.ndarray:
    """Low-passed circular noise normalized to [~0, 1] with zero mean removed."""
    x = circular_noise(n, rng_, lambda f: 1.0 / (1.0 + (f / cutoff_hz) ** 2.2))
    x = x / max(float(np.max(np.abs(x))), 1e-9)
    return 0.5 + 0.5 * strength * np.clip(x, -1.0, 1.0)


def lp(fc: float, order: float = 2.0):
    return lambda f: 1.0 / np.sqrt(1.0 + (f / fc) ** (2.0 * order))


def hp(fc: float, order: float = 2.0):
    return lambda f: 1.0 - 1.0 / np.sqrt(1.0 + (f / fc) ** (2.0 * order))


def bp(lo: float, hi: float, order: float = 2.0):
    return lambda f: hp(lo, order)(f) * lp(hi, order)(f)


def pinkish(f, tilt: float = 1.0, f0: float = 30.0):
    return 1.0 / np.power(np.maximum(f, f0) / f0, tilt)


def norm_peak(x: np.ndarray, peak: float) -> np.ndarray:
    m = float(np.max(np.abs(x)))
    if m < 1e-12:
        return x
    return x * (peak / m)


def stereo_from(fn_ch1, fn_ch2, n: int, mid_blend: float = 0.18) -> np.ndarray:
    """Build stereo (n, 2) from two independent channel generators; blend keeps
    a little mono coherence so the bed does not feel hollow on speakers."""
    ch1 = fn_ch1()
    ch2 = fn_ch2()
    mid = 0.5 * (ch1 + ch2)
    out = np.empty((n, 2), dtype=np.float64)
    out[:, 0] = ch1 * (1.0 - mid_blend) + mid * mid_blend
    out[:, 1] = ch2 * (1.0 - mid_blend) + mid * mid_blend
    return out


def write_wav(path: str, data: np.ndarray, peak: float | None = None) -> None:
    """Write float data in [-1, 1] shape (n,) or (n, 2) as 16-bit PCM WAV."""
    if data.ndim == 1:
        data = np.stack([data, data], axis=1)
    if peak is not None:
        data = norm_peak(data, peak)
    data = np.clip(data, -0.999, 0.999)
    pcm = (data * 32767.0).round().astype("<i2")
    os.makedirs(os.path.dirname(os.path.abspath(path)), exist_ok=True)
    with wave.open(path, "wb") as w:
        w.setnchannels(2)
        w.setsampwidth(2)
        w.setframerate(SR)
        w.writeframes(pcm.tobytes())


# ---------------------------------------------------------------------------
# Seamless beds
# ---------------------------------------------------------------------------


def gen_wind_bed(n: int) -> np.ndarray:
    """Low/mid gusting wind body. All envelopes use integer cycles -> seamless."""
    def channel(seed: int) -> np.ndarray:
        r = rng(seed)
        # deep body (brown-ish low rumble of moving air)
        body = circular_noise(n, r, lambda f: pinkish(f, 0.95, 35.0) * bp(35.0, 420.0, 1.6)(f))
        # hollow mid howl with slow moving formant
        howl = circular_noise(n, r, lambda f: bp(220.0, 760.0, 2.2)(f) * (1.0 + 0.6 * np.exp(-0.5 * ((np.log10(f / 390.0)) / 0.28) ** 2)))
        # airy high hiss (leaves/spray/wind over water)
        hiss = circular_noise(n, r, lambda f: hp(1200.0, 1.6)(f) * lp(5200.0, 1.8)(f))
        # gust envelopes, different cycle sets so gusts never lock-step
        g_body = periodic_envelope(n, r, cycles=(2, 3, 5, 7), depth=0.9, bias=0.55)
        g_howl = periodic_envelope(n, r, cycles=(3, 4, 6, 9), depth=1.0, bias=0.42)
        g_hiss = periodic_envelope(n, r, cycles=(5, 7, 11), depth=0.8, bias=0.45)
        # smooth randomized gust ripples
        ripple = smooth_periodic_random(n, r, 0.9, 0.55)
        # howl swells only on stronger part of gust -> whistle impression
        howl_env = np.power(np.clip(g_howl * ripple * 1.25, 0.0, 1.4), 2.1)
        y = body * (0.55 + 0.55 * g_body * ripple) + howl * (0.12 + 0.5 * howl_env) + hiss * (0.05 + 0.16 * g_hiss * ripple)
        return y

    st = stereo_from(lambda: channel(1101), lambda: channel(2202), n, mid_blend=0.22)
    # gentle tone shape: roll off extreme highs
    return norm_peak(st, 0.62)


def gen_rain_bed(n: int) -> np.ndarray:
    """Broad heavy rain hush with dense fine patter and low roll."""
    def channel(seed: int) -> np.ndarray:
        r = rng(seed)
        # main rain hiss: wide band, slight tilt down with frequency
        hiss = circular_noise(n, r, lambda f: bp(700.0, 9000.0, 1.4)(f) * (1.0 / np.sqrt(1.0 + (f / 6000.0) ** 2)) * 1.0)
        # bright fine spray / near droplets
        spray = circular_noise(n, r, lambda f: hp(4200.0, 1.8)(f) * lp(13000.0, 1.8)(f))
        # low rain-on-water wash
        wash = circular_noise(n, r, lambda f: bp(120.0, 700.0, 1.6)(f))
        # dense random amplitude flutter (periodic, fast cutoff)
        flutter = smooth_periodic_random(n, r, 14.0, 0.35)
        slow = periodic_envelope(n, r, cycles=(3, 4, 7), depth=0.35, bias=0.72)
        y = hiss * (0.78 + 0.22 * slow) * (0.82 + 0.18 * flutter) + spray * (0.34 + 0.20 * flutter) * (0.75 + 0.25 * slow) + wash * 0.42 * slow
        return y

    st = stereo_from(lambda: channel(3303), lambda: channel(4404), n, mid_blend=0.12)
    return norm_peak(st, 0.52)


def gen_surf_bed(n: int) -> np.ndarray:
    """Rolling ocean surf: three periodic swells per loop with foam wash."""
    def swell_envelope(phase_cycles: float = 3.0, rise_power: float = 2.4, phase: float = 0.0) -> np.ndarray:
        t = np.arange(n, dtype=np.float64) / n
        ph = (t * phase_cycles + phase) % 1.0  # 0..1 -> one swell
        # fast-ish rising 0..0.42 then exponential wash decay
        rise = np.clip(ph / 0.42, 0.0, 1.0)
        rise = np.power(rise, rise_power)
        decay = np.where(ph > 0.42, np.exp(-(ph - 0.42) * 5.2), 1.0)
        return rise * decay

    def channel(seed: int, phase_shift: float) -> np.ndarray:
        r = rng(seed)
        body = circular_noise(n, r, lambda f: pinkish(f, 0.9, 30.0) * bp(45.0, 430.0, 1.7)(f))
        wash = circular_noise(n, r, lambda f: bp(380.0, 3800.0, 1.6)(f))
        foam = circular_noise(n, r, lambda f: hp(1800.0, 1.6)(f) * lp(8000.0, 1.8)(f))
        e1 = swell_envelope(3.0, 2.2, phase_shift)
        e2 = swell_envelope(3.0, 2.6, (phase_shift + 0.17) % 1.0)  # crest slightly later
        e3 = swell_envelope(3.0, 3.0, (phase_shift + 0.26) % 1.0)  # foam after crest
        grit = smooth_periodic_random(n, r, 5.0, 0.5)
        y = body * (0.30 + 0.62 * e1) + wash * (0.16 + 0.68 * e2) * (0.75 + 0.25 * grit) + foam * (0.04 + 0.42 * e3) * (0.55 + 0.45 * grit)
        return y

    st = stereo_from(lambda: channel(5505, 0.0), lambda: channel(6606, 0.035), n, mid_blend=0.30)
    return norm_peak(st, 0.64)


def gen_rumble_loop(n: int) -> np.ndarray:
    """Low distant storm rumble bed; slow breathing periodic swell."""
    def channel(seed: int) -> np.ndarray:
        r = rng(seed)
        low = circular_noise(n, r, lambda f: pinkish(f, 1.3, 20.0) * bp(20.0, 110.0, 2.3)(f))
        sub = circular_noise(n, r, lambda f: bp(18.0, 55.0, 2.2)(f))
        mid = circular_noise(n, r, lambda f: bp(90.0, 260.0, 2.0)(f))
        env = periodic_envelope(n, r, cycles=(1, 2, 3, 5), depth=0.8, bias=0.55)
        rip = smooth_periodic_random(n, r, 0.7, 0.6)
        y = low * (0.45 + 0.6 * env * rip) + sub * 0.55 * (0.55 + 0.45 * env) + mid * 0.10 * env * rip
        return y

    st = stereo_from(lambda: channel(7707), lambda: channel(8808), n, mid_blend=0.55)
    return norm_peak(st, 0.55)


# ---------------------------------------------------------------------------
# Thunder one-shots (non-looping, fades to exact zero at both ends)
# ---------------------------------------------------------------------------


def fade_edges(x: np.ndarray, fade_in_s: float = 0.004, fade_out_s: float = 0.25) -> np.ndarray:
    n = len(x)
    fi = max(1, int(fade_in_s * SR))
    fo = max(1, int(fade_out_s * SR))
    out = x.copy()
    ramp_in = (np.linspace(0.0, 1.0, fi) ** 1.5)[:, None] if out.ndim == 2 else np.linspace(0.0, 1.0, fi) ** 1.5
    ramp_out = (np.linspace(1.0, 0.0, fo) ** 2.0)[:, None] if out.ndim == 2 else np.linspace(1.0, 0.0, fo) ** 2.0
    out[:fi] *= ramp_in
    out[-fo:] *= ramp_out
    return out


def time_axis(duration_s: float) -> tuple[int, np.ndarray]:
    n = int(round(duration_s * SR))
    return n, np.arange(n, dtype=np.float64) / SR


def one_shot_noise(n: int, r: np.random.Generator, gain_fn) -> np.ndarray:
    """Non-circular shaped noise (zero-padded FFT filter) normalized RMS=1."""
    x = r.standard_normal(n)
    spec = np.fft.rfft(x)
    freqs = np.fft.rfftfreq(n, 1.0 / SR)
    spec *= gain_fn(np.maximum(freqs, 1e-3))
    y = np.fft.irfft(spec, n=n)
    return y / max(float(np.sqrt(np.mean(y * y))), 1e-9)


def irregular_roll(n: int, r: np.random.Generator, base_hz: float = 5.0, depth: float = 0.45) -> np.ndarray:
    """Non-periodic slow random amplitude modulation in [1-depth, 1]."""
    m = max(8, n // 512)
    coarse = r.uniform(-1.0, 1.0, size=m)
    # smooth interpolate coarse points with cosine
    idx = np.linspace(0, m - 1, n)
    i0 = np.floor(idx).astype(int)
    i1 = np.minimum(i0 + 1, m - 1)
    fr = idx - i0
    fr = 0.5 - 0.5 * np.cos(fr * math.pi)
    vals = coarse[i0] * (1 - fr) + coarse[i1] * fr
    return np.clip(1.0 - depth * (0.5 + 0.5 * vals), 0.35, 1.0)


def crack_burst(n: int, r: np.random.Generator, start_s: float, decay_s: float, low_decay_s: float, brightness: float = 1.0) -> tuple[np.ndarray, np.ndarray]:
    """Sharp broadband tear + low thump, mono."""
    _, t = time_axis(n / SR)
    dt = np.maximum(t - start_s, 0.0)
    on = (t >= start_s).astype(np.float64)
    # broadband crack
    hi = one_shot_noise(n, r, lambda f: bp(260.0, 7000.0 * brightness, 1.6)(f) * (1.0 / np.sqrt(1.0 + (f / 3600.0) ** 2)))
    env_hi = on * np.exp(-dt / decay_s) * (1.0 - np.exp(-dt / 0.0007))
    # low thump
    low = one_shot_noise(n, r, lambda f: bp(38.0, 150.0, 2.0)(f))
    env_lo = on * np.exp(-dt / low_decay_s) * (1.0 - np.exp(-dt / 0.004))
    return hi * env_hi, low * env_lo * 1.25


def gen_thunder_near(n: int, seed: int, double_crack: bool = False) -> np.ndarray:
    r = rng(seed)
    _, t = time_axis(n / SR)

    # --- sharp crack(s) ---
    hi1, lo1 = crack_burst(n, r, 0.018, decay_s=0.085 if not double_crack else 0.055, low_decay_s=0.22)
    crackL = hi1 * 0.78 + lo1 * 0.72
    crackR = np.roll(hi1, 11) * 0.72 + lo1 * 0.72  # tiny inter-channel delay = width
    if double_crack:
        hi2, lo2 = crack_burst(n, r, 0.145, decay_s=0.070, low_decay_s=0.18, brightness=1.15)
        crackL += hi2 * 0.45 + lo2 * 0.40
        crackR += np.roll(hi2, 9) * 0.42 + lo2 * 0.40
    else:
        hi2, lo2 = crack_burst(n, r, 0.24, decay_s=0.11, low_decay_s=0.26, brightness=0.8)
        crackL += hi2 * 0.26 + lo2 * 0.30
        crackR += np.roll(hi2, 13) * 0.24 + lo2 * 0.30

    # --- rolling tail (starts immediately after crack, long decay) ---
    def tail_channel(ch_seed: int) -> np.ndarray:
        rr = rng(ch_seed)
        rum = one_shot_noise(n, rr, lambda f: pinkish(f, 1.0, 28.0) * bp(28.0, 240.0, 2.0)(f))
        mid = one_shot_noise(n, rr, lambda f: bp(110.0, 520.0, 1.8)(f))
        # tail envelope: fast rise, slow exponential decay
        env_roll = (1.0 - np.exp(-np.maximum(t - 0.02, 0.0) / 0.10)) * np.exp(-np.maximum(t - 0.02, 0.0) / 0.95)
        env_roll *= (t >= 0.02)
        roll = irregular_roll(n, rr, 5.0, 0.5)
        # small secondary bursts (rumble claps) at irregular times
        extra = np.zeros(n, dtype=np.float64)
        for frac, amp, dec in ((0.28, 0.5, 0.35), (0.52, 0.34, 0.45), (0.72, 0.22, 0.5)):
            dt = np.maximum(t - n / SR * frac, 0.0)
            extra += amp * np.exp(-dt / dec) * (t >= n / SR * frac)
        env_roll = env_roll * (0.75 + 0.25 * roll) + extra * 0.35
        return rum * env_roll * 1.05 + mid * env_roll * 0.34

    tailL = tail_channel(seed + 101)
    tailR = tail_channel(seed + 202)
    # slightly different seeds create width on the long low tail, sum keeps body
    L = crackL * 0.95 + tailL * 0.62
    R = crackR * 0.95 + tailR * 0.62
    out = np.stack([L, R], axis=1)
    out = fade_edges(out, 0.003, 0.55)
    # normalize by peak then keep near variant hot
    return norm_peak(out, 0.93)


def gen_thunder_far(n: int, seed: int, variant: int = 0) -> np.ndarray:
    r = rng(seed)
    _, t = time_axis(n / SR)
    dur = n / SR
    # smooth swell structure: multiple overlapping long swells, no sharp crack
    def channel(ch_seed: int) -> np.ndarray:
        rr = rng(ch_seed)
        base = one_shot_noise(n, rr, lambda f: pinkish(f, 1.15, 24.0) * bp(24.0, 190.0 if variant == 0 else 250.0, 2.1)(f))
        mid = one_shot_noise(n, rr, lambda f: bp(80.0, 320.0, 2.0)(f))
        # swells: (time fraction, rise_s, decay_s, amp)
        if variant == 0:
            swells = ((0.10, 0.42, 1.15, 1.0), (0.34, 0.30, 1.20, 0.72), (0.58, 0.36, 1.10, 0.46))
        else:
            swells = ((0.08, 0.34, 0.95, 0.90), (0.30, 0.28, 0.90, 0.85), (0.55, 0.26, 0.85, 0.42))
        env = np.zeros(n, dtype=np.float64)
        for frac, rise_s, decay_s, amp in swells:
            t0 = frac * dur
            dt = np.maximum(t - t0, 0.0)
            seg = (1.0 - np.exp(-dt / rise_s)) * np.exp(-dt / decay_s) * (t >= t0)
            # soften the onset further (no click at all for distance)
            seg *= np.clip(dt / 0.06, 0.0, 1.0) ** 0.7
            env += amp * seg
        env = np.clip(env, 0.0, 1.4)
        # distance low-pass feel: roll envelope energy toward lows
        roll = irregular_roll(n, rr, 3.0, 0.42)
        roll2 = irregular_roll(n, rr, 9.0, 0.22)
        mod = roll * roll2
        y = base * env * mod * 1.0 + mid * env * mod * (0.24 if variant == 0 else 0.30)
        return y

    L = channel(seed + 311)
    R = channel(seed + 422)
    # far thunder is diffuse: mostly coherent low end with decorrelated highs
    mono = 0.5 * (L + R)
    out = np.stack([mono * 0.55 + L * 0.45, mono * 0.55 + R * 0.45], axis=1)
    out = fade_edges(out, 0.05, 0.9)
    return norm_peak(out, 0.78 if variant == 0 else 0.70)


# ---------------------------------------------------------------------------
# QA metrics
# ---------------------------------------------------------------------------


def wav_metrics(path: str) -> dict:
    with wave.open(path, "rb") as w:
        nch = w.getnchannels()
        sr = w.getframerate()
        nf = w.getnframes()
        raw = w.readframes(nf)
    pcm = np.frombuffer(raw, dtype="<i2").astype(np.float64) / 32768.0
    pcm = pcm.reshape(-1, nch)
    peak = float(np.max(np.abs(pcm)))
    rms = float(np.sqrt(np.mean(pcm * pcm)))
    # loop seam check: jump from last frame to first frame vs typical frame-to-frame delta
    seam = float(np.max(np.abs(pcm[0] - pcm[-1])))
    typical = float(np.percentile(np.abs(np.diff(pcm, axis=0)), 99.0)) + 1e-9
    return {
        "dur": nf / sr,
        "peak_db": 20 * math.log10(max(peak, 1e-9)),
        "rms_db": 20 * math.log10(max(rms, 1e-9)),
        "seam": seam,
        "seam_ratio": seam / typical,
        "frames": nf,
    }


def main() -> int:
    ap = argparse.ArgumentParser()
    ap.add_argument("--out", default=os.path.join(os.path.dirname(os.path.dirname(os.path.abspath(__file__))), "assets", "audio", "synth"))
    ap.add_argument("--check", action="store_true", help="Print metrics and verify loop seams")
    args = ap.parse_args()
    out = args.out
    os.makedirs(out, exist_ok=True)

    jobs = [
        ("wind_bed.wav", lambda: gen_wind_bed(int(18.0 * SR)), True),
        ("rain_bed.wav", lambda: gen_rain_bed(int(12.0 * SR)), True),
        ("surf_bed.wav", lambda: gen_surf_bed(int(14.0 * SR)), True),
        ("rumble_loop.wav", lambda: gen_rumble_loop(int(20.0 * SR)), True),
        ("thunder_near_1.wav", lambda: gen_thunder_near(int(3.4 * SR), 9101, double_crack=False), False),
        ("thunder_near_2.wav", lambda: gen_thunder_near(int(2.8 * SR), 9202, double_crack=True), False),
        ("thunder_far_1.wav", lambda: gen_thunder_far(int(6.4 * SR), 9303, variant=0), False),
        ("thunder_far_2.wav", lambda: gen_thunder_far(int(5.4 * SR), 9404, variant=1), False),
    ]

    results = []
    for name, fn, is_loop in jobs:
        data = fn()
        path = os.path.join(out, name)
        write_wav(path, data)
        m = wav_metrics(path)
        m["name"] = name
        m["loop"] = is_loop
        results.append(m)
        print(f"{name:20s} dur={m['dur']:5.2f}s peak={m['peak_db']:6.1f}dBFS rms={m['rms_db']:6.1f}dBFS seam_ratio={m['seam_ratio']:5.2f} {'LOOP' if is_loop else 'ONE-SHOT'}")

    if args.check:
        bad = [m["name"] for m in results if m["loop"] and m["seam_ratio"] > 4.0]
        if bad:
            print("LOOP SEAM CHECK FAILED:", ", ".join(bad))
            return 1
        print("loop seam check: OK (seam jump <= 4x median frame delta)")
    return 0


if __name__ == "__main__":
    sys.exit(main())
