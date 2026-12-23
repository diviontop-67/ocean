#!/usr/bin/env python3
"""Generate original cave / waterfall / ship crossing audio for TEMPEST TIDE.

Outputs (assets/ship_audio/):
  cave_ambience_loop.wav   6.0 s seamless loop  (enclosed cave rumble + water wash + drips)
  waterfall_roar_loop.wav  6.0 s seamless loop  (broad falling-water roar)
  waterfall_crossing.wav   3.2 s one-shot       (curtain swell + heavy splash)
  bow_splash.wav           1.8 s one-shot       (bow parts the falling water)
  hull_wash.wav            2.2 s one-shot       (water running along the hull)
All files are original procedural synthesis (numpy) — no third-party samples.
"""
from __future__ import annotations

import os
import wave

import numpy as np

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
OUT = os.path.join(ROOT, "assets", "ship_audio")
SR = 44100


def write_wav(name: str, samples: np.ndarray) -> str:
    os.makedirs(OUT, exist_ok=True)
    data = np.clip(samples, -1.0, 1.0)
    pcm = (data * 32767.0).astype(np.int16)
    path = os.path.join(OUT, name)
    with wave.open(path, "wb") as w:
        w.setnchannels(1)
        w.setsampwidth(2)
        w.setframerate(SR)
        w.writeframes(pcm.tobytes())
    return path


def periodic_noise(n: int, rng: np.random.Generator, slope: float,
                   low: float, high: float, tilt: float = 0.0) -> np.ndarray:
    """Circularly periodic filtered noise (exactly loopable)."""
    white = rng.standard_normal(n).astype(np.float64)
    spec = np.fft.rfft(white)
    freqs = np.fft.rfftfreq(n, 1.0 / SR)
    f = np.maximum(freqs, 20.0)
    gain = (f / 1000.0) ** (-slope)
    if tilt != 0.0:
        gain *= (f / 1000.0) ** tilt
    # smooth band edges (in log-frequency)
    edge = np.ones_like(f)
    lf = np.log2(np.maximum(f, 10.0))
    llo, lhi = np.log2(low), np.log2(high)
    edge = 1.0 / (1.0 + np.exp(-(lf - llo) * 6.0)) / (1.0 + np.exp((lf - lhi) * 5.0))
    spec *= gain * edge
    out = np.fft.irfft(spec, n)
    peak = np.max(np.abs(out))
    return out / peak if peak > 1e-9 else out


def smooth_env(x: np.ndarray) -> np.ndarray:
    return x * x * (3.0 - 2.0 * x)


def add_wrapped(buf: np.ndarray, start_sec: float, clip: np.ndarray) -> None:
    n = len(buf)
    s = int(start_sec * SR) % n
    idx = (s + np.arange(len(clip))) % n
    np.add.at(buf, idx, clip)


def drip(rng: np.random.Generator, f0: float = 900.0, dur: float = 0.11) -> np.ndarray:
    t = np.arange(int(dur * SR)) / SR
    f = f0 * np.exp(-t * 9.0) + 380.0
    phase = 2.0 * np.pi * np.cumsum(f) / SR
    env = np.exp(-t * 34.0) * (1.0 - np.exp(-t * 900.0))
    tone = np.sin(phase) * 0.7 + np.sin(phase * 2.02) * 0.2
    click = rng.standard_normal(len(t)) * np.exp(-t * 180.0) * 0.35
    return (tone + click) * env


def cave_ambience() -> np.ndarray:
    rng = np.random.default_rng(101)
    n = int(6.0 * SR)
    t = np.arange(n) / SR
    # Deep enclosed rumble + slow breathing (integer cycles over 6 s).
    rumble = periodic_noise(n, rng, slope=1.4, low=28.0, high=170.0)
    rumble *= 0.55 + 0.18 * np.sin(2.0 * np.pi * (2.0 / 6.0) * t + 0.6) + 0.08 * np.sin(2.0 * np.pi * (5.0 / 6.0) * t)
    # Mid cave body / distant water wash.
    body = periodic_noise(n, rng, slope=0.8, low=220.0, high=1100.0)
    body *= 0.35 + 0.12 * np.sin(2.0 * np.pi * (3.0 / 6.0) * t + 2.1)
    # High airy hiss.
    air = periodic_noise(n, rng, slope=0.3, low=1800.0, high=6000.0) * 0.10
    mix = rumble * 0.62 + body * 0.34 + air
    # Sparse drips placed away from the loop seam and wrapping naturally.
    for start, f0, amp in [(0.85, 980, 0.22), (2.35, 760, 0.16), (3.9, 1180, 0.18), (5.15, 840, 0.14)]:
        add_wrapped(mix, start, drip(rng, f0) * amp)
    peak = np.max(np.abs(mix))
    return mix / peak * 0.82


def waterfall_roar(loop: bool = True, duration: float = 6.0) -> np.ndarray:
    rng = np.random.default_rng(202)
    n = int(duration * SR)
    t = np.arange(n) / SR
    # Broad low roar + bright aerated hiss + low rumble.
    low = periodic_noise(n, rng, slope=1.05, low=35.0, high=190.0)
    wide = periodic_noise(n, rng, slope=0.55, low=140.0, high=2600.0)
    spray = periodic_noise(n, rng, slope=0.25, low=2400.0, high=8500.0)
    # Periodic shimmer (integer cycles) so loop seams remain continuous.
    mod1 = 0.78 + 0.14 * np.sin(2.0 * np.pi * (2.0 / duration) * t + 0.4)
    mod2 = 0.5 + 0.5 * np.sin(2.0 * np.pi * (7.0 / duration) * t + 1.3)
    mix = low * 0.42 + wide * (0.56 * mod1) + spray * (0.16 + 0.06 * mod2)
    if not loop:
        env = np.ones(n)
        atk = int(0.35 * SR)
        rel = int(0.8 * SR)
        env[:atk] = smooth_env(np.linspace(0, 1, atk))
        env[-rel:] = smooth_env(np.linspace(1, 0, rel))
        mix *= env
    peak = np.max(np.abs(mix))
    return mix / peak * 0.86


def burst_noise(rng: np.random.Generator, n: int, slope: float, low: float, high: float,
                attack: float, decay: float) -> np.ndarray:
    x = periodic_noise(n, rng, slope=slope, low=low, high=high)
    t = np.arange(n) / SR
    env = (1.0 - np.exp(-t / max(attack, 1e-4))) * np.exp(-t / max(decay, 1e-4))
    return x * env


def bow_splash() -> np.ndarray:
    rng = np.random.default_rng(303)
    dur = 1.8
    n = int(dur * SR)
    t = np.arange(n) / SR
    # Heavy initial water burst + low thump + trailing spray.
    crash = burst_noise(rng, n, 0.35, 160.0, 5200.0, 0.012, 0.28)
    hiss = burst_noise(rng, n, 0.15, 2400.0, 9500.0, 0.02, 0.55) * 0.55
    # Bubbling tail (few delayed small bursts)
    tail = np.zeros(n)
    for t0, amp, dec in [(0.18, 0.55, 0.30), (0.42, 0.38, 0.34), (0.74, 0.26, 0.36)]:
        s = int(t0 * SR)
        seg = n - s
        if seg > 0:
            tail[s:] += burst_noise(rng, seg, 0.5, 250.0, 2200.0, 0.02, dec) * amp
    # Low boom body
    f = 88.0 * np.exp(-t * 4.5) + 42.0
    phase = 2.0 * np.pi * np.cumsum(f) / SR
    boom = np.sin(phase) * np.exp(-t * 7.5) * (1.0 - np.exp(-t * 180.0)) * 0.7
    mix = crash * 0.75 + hiss * 0.5 + tail * 0.5 + boom
    peak = np.max(np.abs(mix))
    return mix / peak * 0.9


def hull_wash() -> np.ndarray:
    rng = np.random.default_rng(404)
    dur = 2.2
    n = int(dur * SR)
    t = np.arange(n) / SR
    base = burst_noise(rng, n, 0.65, 220.0, 3600.0, 0.22, 0.85)
    foam = burst_noise(rng, n, 0.3, 1900.0, 8000.0, 0.30, 0.75) * 0.36
    # modulated sloshing
    mod = 0.72 + 0.28 * np.sin(2.0 * np.pi * 2.7 * t + 0.9)
    mix = base * mod * 0.8 + foam * mod
    peak = np.max(np.abs(mix))
    return mix / peak * 0.82


def waterfall_crossing() -> np.ndarray:
    rng = np.random.default_rng(505)
    dur = 3.2
    n = int(dur * SR)
    t = np.arange(n) / SR
    roar = burst_noise(rng, n, 0.55, 90.0, 5200.0, 0.10, 1.15)
    hiss = burst_noise(rng, n, 0.2, 2100.0, 9000.0, 0.06, 1.35) * 0.55
    f = 72.0 * np.exp(-t * 2.6) + 38.0
    phase = 2.0 * np.pi * np.cumsum(f) / SR
    boom = np.sin(phase) * np.exp(-t * 3.2) * (1.0 - np.exp(-t * 90.0)) * 0.75
    # second splash swell as hull passes
    swell = np.zeros(n)
    s = int(0.9 * SR)
    seg = n - s
    if seg > 0:
        swell[s:] += burst_noise(rng, seg, 0.45, 180.0, 4200.0, 0.12, 0.6) * 0.5
    mix = roar * 0.72 + hiss + boom + swell
    # fade tail cleanly
    rel = int(0.6 * SR)
    mix[-rel:] *= smooth_env(np.linspace(1, 0, rel))
    peak = np.max(np.abs(mix))
    return mix / peak * 0.92


def main() -> int:
    items = {
        "cave_ambience_loop.wav": cave_ambience(),
        "waterfall_roar_loop.wav": waterfall_roar(True, 6.0),
        "waterfall_crossing.wav": waterfall_crossing(),
        "bow_splash.wav": bow_splash(),
        "hull_wash.wav": hull_wash(),
    }
    for name, samples in items.items():
        path = write_wav(name, samples)
        print(f"wrote {name} ({len(samples) / SR:.2f}s)")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
