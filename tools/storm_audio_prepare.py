#!/usr/bin/env python3
"""
Storm ocean sound library: reproducible fetch -> edit -> ledger pipeline.

Owned by the SoundLibrary worker. Outputs live under assets/audio/final/ plus:
  _asset_ids_audio.json
  docs/STORM_AUDIO_LEDGER.md
  docs/STORM_AUDIO_MANIFEST.md

Design notes
------------
* Sources are real recordings from Mixkit (Sound Effects Free License; commercial
  use and video games allowed, no attribution required) and Freesound (CC0 1.0
  verified on each sound page). No NC/ND/SA material is used.
* Freesound preview MP3s (HQ) are downloaded because the original WAV downloads
  require a Freesound login; they are decoded to 44.1 kHz stereo PCM with ffmpeg.
* Every bed is made seamless with an equal-power (cos/sin) crossfade loop:
      out[n]     = s[L+n]*cos(theta) + s[n]*sin(theta), theta = (pi/2)*n/X
      out[X:L]   = s[X:L]
  so at the wrap point the signal continues s[L-1] -> s[L] with no discontinuity.
* EQ is gentle, zero-phase FFT magnitude shaping (RBJ biquad responses for
  shelves/peaks, Butterworth for HP/LP). Loops are filtered circularly, so the
  seam stays mathematically periodic.
* One-shots are mono (positional events), peak-normalised with headroom (no
  compression -> thunder dynamics are preserved). Leading silence is trimmed;
  playback delay should be applied in code.
* Final files are 44.1 kHz, 16-bit PCM WAV, <= 20 MB, < 7 min each.

Usage
-----
  python tools/storm_audio_prepare.py --fetch            # download sources, verify sha256
  python tools/storm_audio_prepare.py --build            # edit + write WAVs + registry + docs
  python tools/storm_audio_prepare.py --build --only wind_low thunder_close_1
  python tools/storm_audio_prepare.py --validate         # sanity-check finals
  python tools/storm_audio_prepare.py --register KEY ASSET_ID [--operation OP_ID]
  python tools/storm_audio_prepare.py --all              # fetch + build + validate

The script never talks to the Roblox Open Cloud API itself: uploads are done via
the Studio MCP tool (mcp__roblox_studio_open_cloud_invoke), then --register
records the returned asset IDs into _asset_ids_audio.json.
"""
from __future__ import annotations

import argparse
import datetime as _dt
import hashlib
import json
import math
import os
import re
import shutil
import subprocess
import sys
import wave
from pathlib import Path

import numpy as np

ROOT = Path(__file__).resolve().parents[1]
AUDIO_DIR = ROOT / "assets" / "audio"
RAW_DIR = AUDIO_DIR / "_raw"
FINAL_DIR = AUDIO_DIR / "final"
REGISTRY_PATH = ROOT / "records" / "asset_ids" / "_asset_ids_audio.json"
LEDGER_PATH = ROOT / "docs" / "STORM_AUDIO_LEDGER.md"
MANIFEST_PATH = ROOT / "docs" / "STORM_AUDIO_MANIFEST.md"

SR = 44100
# All sources were downloaded and licence pages verified on 2026-12-21.
DOWNLOAD_DATE = "2026-12-21"
GENERATED_DATE = _dt.date.today().isoformat()
MIXKIT_LICENCE = "Mixkit Sound Effects Free License"
MIXKIT_LICENCE_URL = "https://mixkit.co/license/ (modal: https://mixkit.co/license/modal/sfxFree/)"
FREESOUND_CC0 = "CC0 1.0 Universal (Public Domain Dedication)"
FREESOUND_CC0_URL = "https://creativecommons.org/publicdomain/zero/1.0/"
UA = ("Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 "
      "(KHTML, like Gecko) Chrome/126.0 Safari/537.36")

# ---------------------------------------------------------------------------
# Source registry (verified 2026-12-21)
# ---------------------------------------------------------------------------
# Mixkit item page slug = lowercase title with non-alphanumerics collapsed to '-'.
# Mixkit ID -> (title, category page tag). Titles/durations verified from the
# listing cards on 2026-12-21 (card title + duration matches the fetched WAV).
MIXKIT_ITEMS = {
    400: ("Stones and rocks falling", "rock"),
    403: ("Stone debris falling", "rock"),
    1177: ("Deep cinematic wind hum", "wind"),
    1180: ("Jump into the water", "sea"),
    1189: ("Sea waves ambience", "sea"),
    1190: ("Sea waves on a rocky shore", "sea"),
    1194: ("Rough sea waves loop", "waves"),
    1198: ("Sea water splash", "sea"),
    1199: ("Stormy sea waves loop", "sea"),
    1202: ("Sea wave noise", "sea"),
    1248: ("Heavy rain on car glass interior", "rain"),
    1265: ("Heavy rain over metal roof", "rain"),
    1278: ("Distant thunder explosion", "thunder"),
    1279: ("Fast thunder impact", "thunder"),
    1292: ("Distant thunder storm explosion", "thunder"),
    1296: ("Thunder deep rumble", "thunder"),
    1297: ("Big thunder rumble", "thunder"),
    1298: ("Mid strength single thunder", "thunder"),
    1300: ("Strong close thunder explosion", "thunder"),
    2182: ("Wood hard hit", "wood"),
    2399: ("Heavy rain drops", "rain"),
    3076: ("Ship hull creak", "boat"),
}

FREESOUND_ITEMS = {
    518092: {
        "title": "Strong Wind 01.wav", "creator": "Tim_Verberne", "user_id": "4838691",
        "page": "https://freesound.org/people/Tim_Verberne/sounds/518092/",
        "preview": "https://cdn.freesound.org/previews/518/518092_4838691-hq.mp3",
        "tags": "wind; strong wind; gale; storm",
    },
    518091: {
        "title": "Strong Wind 02.wav", "creator": "Tim_Verberne", "user_id": "4838691",
        "page": "https://freesound.org/people/Tim_Verberne/sounds/518091/",
        "preview": "https://cdn.freesound.org/previews/518/518091_4838691-hq.mp3",
        "tags": "wind; strong wind; gust; whistling",
    },
    861757: {
        "title": "Wind - Low Frequency, Warm and Strong", "creator": "bassimat", "user_id": "15636277",
        "page": "https://freesound.org/people/bassimat/sounds/861757/",
        "preview": "https://cdn.freesound.org/previews/861/861757_15636277-hq.mp3",
        "tags": "wind; low frequency; rumble",
    },
    735350: {
        "title": "Wind - Hurricane Typhoon Storm", "creator": "Vrymaa", "user_id": "13973196",
        "page": "https://freesound.org/people/Vrymaa/sounds/735350/",
        "preview": "https://cdn.freesound.org/previews/735/735350_13973196-hq.mp3",
        "tags": "hurricane; typhoon; storm wind",
    },
    113361: {
        "title": "shipcreaks1.wav", "creator": "deleted_user_1371021", "user_id": "1371021",
        "page": "https://freesound.org/people/deleted_user_1371021/sounds/113361/",
        "preview": "https://cdn.freesound.org/previews/113/113361_1371021-hq.mp3",
        "tags": "ship; creak; wood",
    },
    145721: {
        "title": "Mooring Rope.wav", "creator": "Rmutt", "user_id": "981371",
        "page": "https://freesound.org/people/Rmutt/sounds/145721/",
        "preview": "https://cdn.freesound.org/previews/145/145721_981371-hq.mp3",
        "tags": "rope; creak; mooring; ferry; dock",
    },
    500143: {
        "title": "liner mooring hawsers creak, gangplank groans.WAV", "creator": "phonoflora",
        "user_id": "401348",
        "page": "https://freesound.org/people/phonoflora/sounds/500143/",
        "preview": "https://cdn.freesound.org/previews/500/500143_401348-hq.mp3",
        "tags": "mooring; rope; creak; strain; boat",
    },
}

# SHA-256 of the exact downloaded source files (original bytes).
SOURCE_SHA256 = {
    "mixkit:400": "efca7eaed665906a6cee5e81699ad31a187efd640b0177f3295b9ee99e186890",
    "mixkit:403": "741074e83164c8dfe87ae57e1af8f2679a4a5f22b15f5a06246805c2ccf6a7c5",
    "mixkit:1177": "385ee63dc94817297bc9d20f362078cd2cbfa11de76263fb50290bf36677729c",
    "mixkit:1180": "060787c23dfaecf5e852038b924a0ded347ebea307de77b1713629d2de004941",
    "mixkit:1189": "ae75026f2c1e8bd6d453ea9ff46c3717cabfd43f6fc05bccde6e51f4d2fd48da",
    "mixkit:1190": "e80054b74a6b781cdf37b6b31d8931b5cbb02f8835538c34ea9bdb344bd5a19b",
    "mixkit:1194": "d032ca4cf1eac434d340114af6e5b8a77bb1773bec32cf39c2b3b72f41b5621c",
    "mixkit:1198": "5cc708b6f9acabeca1c1ccc2f8b43e8da80a624d227cb6eaf511cb57a0865208",
    "mixkit:1199": "3d144541a3f0135d0ef79f3d5fe0fe967548e4eb44ddbf110c3eb685939a720d",
    "mixkit:1202": "5aca135eb8b3fe5b57c48009c9d8c6e3fd957bcf512c5f6dfae11e4970c420c8",
    "mixkit:1248": "c1fa38467f94407519e1d49d043cdfdee92d698fd45b66354ac654262689a398",
    "mixkit:1265": "f3989ba6eb100b9a61b18fb408eb576ef1889a7805b563bd72d325645eb39e48",
    "mixkit:1278": "1a1166892298244e794ebeabb9b0ef52321498434b975a54d641f360836aadd5",
    "mixkit:1279": "b105f1706bf183232fd4d8b1b5ab6891542afe67c8484fbf4f2258fa5d400d5d",
    "mixkit:1292": "24578b0fcb31cfaa64b73c4622ed287cf17f7a1563a2bf45da46382d73680877",
    "mixkit:1296": "b5edb9649bc153cf517757ed53a2f3fd51264a6cb73d6895c140586612ec00fc",
    "mixkit:1297": "9a2f96945fff214732bd416d97ed0269e822bc0a811108e32e12c422e6dda67f",
    "mixkit:1298": "5f279616378a8f54cf4653419c289a1e0277e5916e509f7164f7a2963b891b96",
    "mixkit:1300": "ba0d4ae8ea85d55544f34273224367eae1d2e2b1afff3ba2c7927b3ce2ff1757",
    "mixkit:2182": "3076e618e5402652e2d978ec6285d990f8529fda52f59e451464104fe7f96dd4",
    "mixkit:2399": "4917056d6e09b32045cfc1207047a84c524265a33b0d5d8970d1fe59a47260c0",
    "mixkit:3076": "23f47cd6fff8739657c7bdb3f2103d1f1993082f56cc7d289e1ac85160d57ebf",
    "freesound:518092": "0b91ff90cb21536d097fefe2b58b8b867303e87aadd9d4f055e1f8f774a3b23b",
    "freesound:861757": "0599670f4492c5a774a7ec6ab79ef882fb9657d15781daa9a69f3420ef4d8f04",
    "freesound:518091": "d57b79c32200cfc43cbdfcbb9da2ec39d6fac2a50c112018e0a9d688dd8f6091",
    "freesound:735350": "7c3249b87612922f54b543f637a77afae5922c83c017c65320b91e71f7afaa27",
    "freesound:113361": "1a076c00601137f595ca632b4c32d9f7a4de6850d5f25a3f2bc72bcd496aaf56",
    "freesound:145721": "d39da21ae76711d201ed98af48c8f5bddc5164b9abbf2380d6c07ef33f948032",
    "freesound:500143": "a5c7d77f17ce9179959e718c025e8c14f379e9cd42550e32b1d5d40114130129",
}


def mixkit_slug(title: str) -> str:
    return re.sub(r"[^a-z0-9]+", "-", title.lower()).strip("-")


def source_info(src: str) -> dict:
    kind, sid = src.split(":")
    sid = int(sid)
    if kind == "mixkit":
        title, _tag = MIXKIT_ITEMS[sid]
        slug = mixkit_slug(title)
        return {
            "site": "Mixkit", "id": sid, "title": title,
            "original_filename": f"{sid}.wav",
            "page_url": f"https://mixkit.co/free-sound-effects/{slug}-{sid}/",
            "listing_url": f"https://mixkit.co/free-sound-effects/{mixkit_slug(_tag)}/",
            "download_url": f"https://assets.mixkit.co/active_storage/sfx/{sid}/{sid}.wav",
            "creator": "Mixkit / Envato (Mixkit Sound Effects Free License)",
            "licence": MIXKIT_LICENCE, "licence_url": MIXKIT_LICENCE_URL,
            "attribution": "Not required (courtesy credit: Mixkit)",
            "permission_checked": ("Yes - licence page verified 2026-12-21: commercial projects, "
                                   "video games, modify & embed in an end product allowed; no standalone redistribution"),
            "raw_path": RAW_DIR / "mixkit" / f"{sid}.wav",
        }
    if kind == "freesound":
        it = FREESOUND_ITEMS[sid]
        return {
            "site": "Freesound", "id": sid, "title": it["title"],
            "original_filename": f"{sid}-hq.mp3",
            "page_url": it["page"],
            "listing_url": it["page"],
            "download_url": it["preview"],
            "creator": it["creator"],
            "licence": FREESOUND_CC0, "licence_url": FREESOUND_CC0_URL,
            "attribution": f"Not required under CC0 (courtesy credit: {it['creator']})",
            "permission_checked": ("Yes - sound page CC0 badge verified 2026-12-21; HQ preview stream "
                                   "used because original WAV download requires a Freesound login"),
            "raw_path": RAW_DIR / "freesound" / f"{sid}.mp3",
        }
    raise KeyError(src)


# ---------------------------------------------------------------------------
# Audio I/O and DSP (numpy only; ffmpeg only to decode MP3 sources)
# ---------------------------------------------------------------------------
def read_wav(path: Path) -> tuple[int, np.ndarray]:
    with wave.open(str(path), "rb") as w:
        sr, ch, sw, n = w.getframerate(), w.getnchannels(), w.getsampwidth(), w.getnframes()
        raw = w.readframes(n)
    if sw == 1:
        a = (np.frombuffer(raw, dtype=np.uint8).astype(np.float32) - 128.0) / 128.0
    elif sw == 2:
        a = np.frombuffer(raw, dtype="<i2").astype(np.float32) / 32768.0
    elif sw == 3:
        b = np.frombuffer(raw, dtype=np.uint8).reshape(-1, 3)
        v = (b[:, 0].astype(np.int32) | (b[:, 1].astype(np.int32) << 8)
             | (b[:, 2].astype(np.int8).astype(np.int32) << 16))
        a = v.astype(np.float32) / 8388608.0
    elif sw == 4:
        a = np.frombuffer(raw, dtype="<i4").astype(np.float32) / 2147483648.0
    else:
        raise ValueError(f"unsupported sample width {sw}")
    return sr, a.reshape(-1, ch)


def write_wav16(path: Path, sr: int, x: np.ndarray) -> None:
    path.parent.mkdir(parents=True, exist_ok=True)
    if x.ndim == 1:
        x = x[:, None]
    pcm = np.clip(np.rint(x * 32767.0), -32768, 32767).astype("<i2")
    with wave.open(str(path), "wb") as w:
        w.setnchannels(x.shape[1])
        w.setsampwidth(2)
        w.setframerate(sr)
        w.writeframes(pcm.tobytes())


def read_source(src: str, sr_expected: int = SR) -> tuple[int, np.ndarray]:
    info = source_info(src)
    raw = info["raw_path"]
    if not raw.exists():
        raise FileNotFoundError(f"missing raw source {raw}; run --fetch first")
    if raw.suffix.lower() == ".wav":
        sr, x = read_wav(raw)
    else:
        dec = RAW_DIR / "dec" / f"fs_{info['id']}.wav"
        if not dec.exists():
            if shutil.which("ffmpeg") is None:
                raise RuntimeError("ffmpeg is required to decode Freesound MP3 sources")
            dec.parent.mkdir(parents=True, exist_ok=True)
            subprocess.run(["ffmpeg", "-v", "error", "-y", "-i", str(raw), "-ar", str(SR),
                            "-ac", "2", "-c:a", "pcm_s16le", str(dec)], check=True)
        sr, x = read_wav(dec)
    if sr != sr_expected:
        raise ValueError(f"{src}: expected {sr_expected} Hz, got {sr}")
    return sr, x.astype(np.float64)


def db_to_lin(db: float) -> float:
    return 10.0 ** (db / 20.0)


def lin_to_db(v: float) -> float:
    return 20.0 * math.log10(max(float(v), 1e-12))


def rms_db(x: np.ndarray) -> float:
    return lin_to_db(float(np.sqrt(np.mean(np.square(x)) + 1e-20)))


def peak_db(x: np.ndarray) -> float:
    return lin_to_db(float(np.max(np.abs(x)) + 1e-20))


def _biquad_mag(kind: str, fc: float, gain_db: float, q: float, sr: int, freqs: np.ndarray) -> np.ndarray:
    """Magnitude response of an RBJ biquad (lowshelf/highshelf/peaking)."""
    A = 10.0 ** (gain_db / 40.0)
    w0 = 2.0 * math.pi * fc / sr
    cw, sw = math.cos(w0), math.sin(w0)
    alpha = sw / (2.0 * q)
    if kind == "ls":
        b0 = A * ((A + 1) - (A - 1) * cw + 2 * math.sqrt(A) * alpha)
        b1 = 2 * A * ((A - 1) - (A + 1) * cw)
        b2 = A * ((A + 1) - (A - 1) * cw - 2 * math.sqrt(A) * alpha)
        a0 = (A + 1) + (A - 1) * cw + 2 * math.sqrt(A) * alpha
        a1 = -2 * ((A - 1) + (A + 1) * cw)
        a2 = (A + 1) + (A - 1) * cw - 2 * math.sqrt(A) * alpha
    elif kind == "hs":
        b0 = A * ((A + 1) + (A - 1) * cw + 2 * math.sqrt(A) * alpha)
        b1 = -2 * A * ((A - 1) + (A + 1) * cw)
        b2 = A * ((A + 1) + (A - 1) * cw - 2 * math.sqrt(A) * alpha)
        a0 = (A + 1) - (A - 1) * cw + 2 * math.sqrt(A) * alpha
        a1 = 2 * ((A - 1) - (A + 1) * cw)
        a2 = (A + 1) - (A - 1) * cw - 2 * math.sqrt(A) * alpha
    elif kind == "peak":
        b0 = 1 + alpha * A
        b1 = -2 * cw
        b2 = 1 - alpha * A
        a0 = 1 + alpha / A
        a1 = -2 * cw
        a2 = 1 - alpha / A
    else:
        raise ValueError(kind)
    z1 = np.exp(-2j * math.pi * freqs / sr)
    z2 = z1 * z1
    h = (b0 + b1 * z1 + b2 * z2) / (a0 + a1 * z1 + a2 * z2)
    return np.abs(h)


def eq_gain_curve(bands: list[tuple], sr: int, freqs: np.ndarray) -> np.ndarray:
    """Multiply magnitude curves for [(kind, fc, gain_db, q_or_order), ...]."""
    g = np.ones_like(freqs, dtype=np.float64)
    f = np.maximum(freqs, 1e-3)
    for band in bands:
        kind, fc = band[0], float(band[1])
        if kind == "hp":
            order = int(band[2]) if len(band) > 2 and band[2] else 2
            g *= 1.0 / np.sqrt(1.0 + (fc / f) ** (2 * order))
        elif kind == "lp":
            order = int(band[2]) if len(band) > 2 and band[2] else 2
            g *= 1.0 / np.sqrt(1.0 + (f / fc) ** (2 * order))
        elif kind in ("ls", "hs", "peak"):
            gain_db = float(band[2]) if len(band) > 2 else 0.0
            q = float(band[3]) if len(band) > 3 else 0.707
            if abs(gain_db) > 1e-9:
                g *= _biquad_mag(kind, fc, gain_db, q, sr, freqs)
        else:
            raise ValueError(f"unknown EQ band {band}")
    return g


def apply_eq(x: np.ndarray, sr: int, bands: list[tuple], circular: bool) -> np.ndarray:
    """Zero-phase FFT EQ. circular=True for periodic loops, else reflection-padded."""
    if not bands:
        return x
    x = np.asarray(x, dtype=np.float64)
    if circular:
        n = x.shape[0]
        freqs = np.fft.rfftfreq(n, 1.0 / sr)
        g = eq_gain_curve(bands, sr, freqs)
        if x.ndim == 1:
            return np.fft.irfft(np.fft.rfft(x) * g, n=n)
        return np.stack([np.fft.irfft(np.fft.rfft(x[:, c]) * g, n=n) for c in range(x.shape[1])], axis=1)
    pad = min(int(sr * 0.5), x.shape[0] - 1)
    pad = max(pad, 0)
    result = np.empty_like(x)
    for c in range(x.shape[1] if x.ndim > 1 else 1):
        ch = x if x.ndim == 1 else x[:, c]
        padded = np.concatenate([ch[:pad][::-1], ch, ch[-pad:][::-1]]) if pad else ch
        n = padded.shape[0]
        freqs = np.fft.rfftfreq(n, 1.0 / sr)
        g = eq_gain_curve(bands, sr, freqs)
        y = np.fft.irfft(np.fft.rfft(padded) * g, n=n)[pad:pad + ch.shape[0]]
        if x.ndim == 1:
            return y
        result[:, c] = y
    return result


def crossfade_loop(seg: np.ndarray, loop_s: float, xfade_s: float, sr: int = SR) -> np.ndarray:
    """Equal-power crossfade loop. seg must supply loop_s + xfade_s seconds."""
    L = int(round(loop_s * sr))
    X = int(round(xfade_s * sr))
    if seg.shape[0] < L + X:
        raise ValueError(f"segment too short: {seg.shape[0]} < {L + X}")
    head = seg[:L + X].copy()
    theta = (math.pi / 2.0) * (np.arange(X, dtype=np.float64) / max(X, 1))
    c, s = np.cos(theta), np.sin(theta)
    if head.ndim == 1:
        head[:X] = head[L:L + X] * c + head[:X] * s
    else:
        head[:X] = head[L:L + X] * c[:, None] + head[:X] * s[:, None]
    return head[:L]


def raised_cos(n: int, up: bool = True) -> np.ndarray:
    if n <= 0:
        return np.zeros(0)
    t = (np.arange(n, dtype=np.float64) + 0.5) / n
    return 0.5 - 0.5 * np.cos(math.pi * t) if up else 0.5 + 0.5 * np.cos(math.pi * t)


def apply_fade(x: np.ndarray, sr: int, fin_s: float, fout_s: float) -> np.ndarray:
    y = x.copy()
    ni = min(int(round(fin_s * sr)), len(y))
    no = min(int(round(fout_s * sr)), len(y))
    if ni > 0:
        w = raised_cos(ni, True)
        y[:ni] = y[:ni] * (w[:, None] if y.ndim > 1 else w)
    if no > 0:
        w = raised_cos(no, False)
        y[-no:] = y[-no:] * (w[:, None] if y.ndim > 1 else w)
    return y


def normalize(x: np.ndarray, target_rms: float | None = None,
              peak_ceiling: float = -3.0, target_peak: float | None = None) -> tuple[np.ndarray, float]:
    """Return (scaled signal, applied gain in dB). Never clips; no dynamics processing."""
    rms0, pk0 = rms_db(x), peak_db(x)
    if target_peak is not None:
        gain = target_peak - pk0
    else:
        gain = (target_rms if target_rms is not None else rms0) - rms0
        if pk0 + gain > peak_ceiling:
            gain = peak_ceiling - pk0
    return x * db_to_lin(gain), gain


def to_channels(x: np.ndarray, channels: int) -> np.ndarray:
    """Convert stereo->mono by averaging; mono->stereo by duplication."""
    if x.ndim == 1:
        x = x[:, None]
    if channels == 1:
        return x.mean(axis=1)
    if channels == 2:
        return x if x.shape[1] == 2 else np.repeat(x, 2, axis=1)
    raise ValueError(channels)


def auto_trim(x: np.ndarray, sr: int, onset_db: float = -42.0, tail_db: float = -55.0,
              pre_s: float = 0.03, post_s: float = 0.05, max_s: float | None = None) -> tuple[float, float, float]:
    """Find (start_s, end_s, peak_s) of the main event relative to the 10 ms RMS envelope peak."""
    mono = x.mean(axis=1) if x.ndim > 1 else x
    hop = max(1, int(0.01 * sr))
    n = len(mono) // hop
    env = np.sqrt(np.mean(mono[:n * hop].reshape(n, hop) ** 2 + 1e-20, axis=1))
    edb = 20 * np.log10(env + 1e-12)
    pk = float(edb.max())
    first = int(np.argmax(edb > pk + onset_db))
    end_idx = n - 1
    # walk back from the end to the last envelope block above the tail threshold
    below = np.where(edb > pk + tail_db)[0]
    if len(below):
        end_idx = int(below[-1])
    start_s = max(0.0, first * 0.01 - pre_s)
    end_s = min(len(mono) / sr, (end_idx + 1) * 0.01 + post_s)
    if max_s is not None:
        end_s = min(end_s, start_s + max_s)
    return start_s, end_s, float(np.argmax(edb) * 0.01)


# ---------------------------------------------------------------------------
# Track definitions
# ---------------------------------------------------------------------------
# Each track:
#   src        source key 'mixkit:<id>' / 'freesound:<id>' (composite tracks use 'parts')
#   type       'loop' (bed) or 'event' (one-shot)
#   channels   2 for beds, 1 for positional events
#   seg        (start_s, end_s) explicit source window
#   loop       (loop_s, xfade_s) for loops
#   trim       'auto' or None (explicit seg) for events
#   eq         [(kind, fc, gain_or_order, q), ...]
#   norm       ('rms', target_db, peak_ceiling) or ('peak', target_db)
#   fade       (fade_in_s, fade_out_s)
#   gain       recommended linear playback gain (0..1) used in the registry
TRACKS: dict[str, dict] = {
    # ---------------- CONTINUOUS BEDS (stereo seamless loops) ----------------
    "wind_low": dict(
        src="freesound:518092", type="loop", channels=2, category="wind",
        seg=(2.0, 60.0), loop=(52.0, 6.0),
        layers=[dict(src="freesound:861757", seg=(4.0, 62.0),
                     eq=[("lp", 70, 2), ("ls", 45, 2.0, 0.7)], gain_db=-9.0)],
        eq=[("hp", 28, 2), ("ls", 95, 2.5, 0.7), ("peak", 420, -1.5, 0.8), ("hs", 5500, -2.5, 0.7)],
        norm=("rms", -24.5, -3.0), gain=0.85,
        desc="Low storm wind body: natural gale with pressure swells plus a sub-low wind layer (CC0 Strong Wind 01 + low-frequency wind); 52 s seamless stereo loop."),
    "wind_high": dict(
        src="freesound:518091", type="loop", channels=2, category="wind",
        seg=(6.0, 40.0), loop=(30.0, 4.0),
        eq=[("hp", 200, 2), ("ls", 200, -2.0, 0.7), ("hs", 3000, 2.5, 0.7)],
        norm=("rms", -25.5, -3.0), gain=0.75,
        desc="High wind detail: whistling, buffeting gale layer from CC0 Strong Wind 02; 30 s seamless stereo loop."),
    "storm_rumble": dict(
        src="mixkit:1177", type="loop", channels=2, category="ambience",
        seg=(2.0, 48.0), loop=(40.0, 6.0),
        eq=[("hp", 22, 2), ("lp", 110, 2), ("ls", 45, 3.0, 0.7)],
        norm=("rms", -24.0, -3.0), gain=0.9,
        desc="Low distant storm rumble: sub-heavy pressure bed from Mixkit 'Deep cinematic wind hum'; 40 s seamless stereo loop."),
    "rain_far": dict(
        src="mixkit:1265", type="loop", channels=2, category="rain",
        seg=(50.0, 87.0), loop=(32.0, 5.0),
        eq=[("hp", 250, 2), ("lp", 3800, 2), ("ls", 300, -2.0, 0.7), ("hs", 6000, -4.0, 0.7)],
        norm=("rms", -28.0, -2.0), gain=0.85,
        desc="Distant heavy rain wash: constant broad rain curtain from a different segment of 'Heavy rain over metal roof', rolled off for distance; 32 s seamless stereo loop."),
    "rain_near": dict(
        src="mixkit:1265", type="loop", channels=2, category="rain",
        seg=(20.0, 60.0), loop=(36.0, 4.0),
        eq=[("hp", 75, 2), ("ls", 150, 1.5, 0.7), ("hs", 7500, -1.5, 0.7)],
        norm=("rms", -22.5, -3.0), gain=0.7,
        desc="Near heavy rain: dense full-band downpour (Mixkit 'Heavy rain over metal roof'); 36 s seamless stereo loop."),
    "ocean_bed": dict(
        src="mixkit:1199", type="loop", channels=2, category="ocean",
        seg=(22.0, 84.0), loop=(56.0, 6.0),
        eq=[("hp", 30, 2), ("ls", 90, 2.0, 0.7), ("hs", 5000, -1.5, 0.7)],
        norm=("rms", -22.0, -3.0), gain=0.7,
        desc="Rough sea surf bed: rolling storm swells and constant whitewater (Mixkit 'Stormy sea waves loop'); 56 s seamless stereo loop."),
    "interior_rain": dict(
        src="mixkit:1248", type="loop", channels=2, category="rain",
        seg=(0.0, 39.0), loop=(34.0, 5.0),
        eq=[("hp", 50, 2), ("lp", 2800, 2), ("ls", 180, 2.0, 0.7)],
        norm=("rms", -27.0, -3.0), gain=0.6,
        desc="Optional interior rain: heavy rain on car glass heard from inside, muffled (Mixkit 'Heavy rain on car glass interior'); 34 s seamless stereo loop."),

    # ---------------- WIND / SPRAY ONE-SHOTS (mono) ----------------
    "wind_gust": dict(
        src="freesound:735350", type="event", channels=1, category="wind", seg=(0.7, 7.2),
        eq=[("hp", 50, 2), ("ls", 120, 2.0, 0.7)], fade=(0.5, 1.5),
        norm=("peak", -4.0), gain=0.8,
        desc="Single rising storm-gust swell cut from a hurricane wind recording (CC0, 6.5 s)."),
    "wind_spray_1": dict(
        src="freesound:518091", type="event", channels=1, category="wind", seg=(8.4, 11.6),
        eq=[("hp", 350, 2), ("hs", 2500, 2.0, 0.7)], fade=(0.15, 0.7),
        norm=("peak", -4.0), gain=0.7,
        desc="Short high-wind gust / spray whip cut from CC0 Strong Wind 02, high-passed (3.2 s)."),
    "wind_spray_2": dict(
        src="freesound:518091", type="event", channels=1, category="wind", seg=(12.6, 16.2),
        eq=[("hp", 300, 2), ("hs", 2000, 1.5, 0.7)], fade=(0.2, 0.8),
        norm=("peak", -4.0), gain=0.7,
        desc="Second high-wind gust / spray accent from CC0 Strong Wind 02 (3.6 s)."),

    # ---------------- WAKE / DECK RAIN ONE-SHOTS (mono) ----------------
    "wake_slosh_1": dict(
        src="mixkit:1198", type="event", channels=1, category="ocean", seg=(0.0, 1.2),
        eq=[("hp", 80, 2), ("ls", 200, 1.5, 0.7)], fade=(0.005, 0.35),
        norm=("peak", -4.0), gain=0.75,
        desc="Short hull wake slosh / water slap against hull (Mixkit 'Sea water splash', 1.2 s)."),
    "wake_slosh_2": dict(
        src="mixkit:1180", type="event", channels=1, category="ocean", seg=(0.0, 1.7),
        eq=[("hp", 80, 2), ("ls", 180, 1.5, 0.7)], fade=(0.005, 0.4),
        norm=("peak", -4.0), gain=0.75,
        desc="Heavier bow-wave plunge / slosh (Mixkit 'Jump into the water', 1.7 s)."),
    "deck_rain_1": dict(
        src="mixkit:1265", type="event", channels=1, category="rain", seg=(8.0, 9.7),
        eq=[("hp", 250, 2)], fade=(0.02, 0.4),
        norm=("peak", -4.0), gain=0.65,
        desc="Short heavy rain burst on a metal deck/roof surface (1.7 s, cut from 'Heavy rain over metal roof')."),
    "deck_rain_2": dict(
        src="mixkit:2399", type="event", channels=1, category="rain", seg=(2.0, 5.6),
        eq=[("hp", 200, 2)], fade=(0.3, 0.8),
        norm=("peak", -4.0), gain=0.6,
        desc="3.6 s heavy rain-drops wash burst for deck/close emitter (Mixkit 'Heavy rain drops'; faded, not for hard looping)."),

    # ---------------- WAVE IMPACTS (mono) ----------------
    "wave_impact_1": dict(
        src="mixkit:1190", type="event", channels=1, category="ocean", seg=(93.2, 100.2),
        eq=[("hp", 35, 2), ("ls", 100, 2.5, 0.7), ("peak", 350, 1.0, 0.8)], fade=(0.4, 1.8),
        norm=("peak", -2.5), gain=0.95,
        desc="Large wave crash on a rocky shore: crest, break and whitewater wash from Mixkit 'Sea waves on a rocky shore' (7.0 s)."),
    "wave_impact_2": dict(
        src="mixkit:1189", type="event", channels=1, category="ocean", seg=(62.3, 69.8),
        eq=[("hp", 32, 2), ("ls", 100, 2.0, 0.7)], fade=(0.25, 1.8),
        norm=("peak", -3.0), gain=0.95,
        desc="Heavy breaking wave / churning whitewater crash from Mixkit 'Sea waves ambience' (7.5 s)."),
    "wave_impact_3": dict(
        src="mixkit:1194", type="event", channels=1, category="ocean", seg=(11.8, 19.3),
        eq=[("hp", 35, 2), ("ls", 100, 2.0, 0.7), ("peak", 500, 1.0, 0.8)], fade=(0.4, 1.8),
        norm=("peak", -3.0), gain=0.9,
        desc="Rough-sea breaker with foamy run-off from Mixkit 'Rough sea waves loop' (7.5 s)."),

    # ---------------- ROCK / WATER IMPACTS (mono) ----------------
    "rock_impact_1": dict(
        parts=[("mixkit:2182", 0.0, 0.42, 0.0, -3.0, [("hp", 35, 2), ("lp", 350, 2), ("ls", 80, 4.0, 0.7)]),
               ("mixkit:403", 1.5, 4.2, 0.0, 0.0, [("hp", 80, 2), ("ls", 130, 3.0, 0.7)]),
               ("mixkit:400", 0.3, 1.8, 0.15, -3.0, [("hp", 80, 2), ("ls", 130, 2.0, 0.7)])],
        type="event", channels=1, category="impact", seg=(0.0, 2.8),
        eq=[("peak", 300, 1.5, 0.8)], fade=(0.003, 0.5), drive_db=12.0,
        norm=("peak", -1.5), gain=0.85,
        desc="Rock impact: heavy knock/thud + stone debris cascade and falling stones, soft-clipped (+12 dB drive) for density (2.8 s composite)."),
    "rock_impact_2": dict(
        parts=[("mixkit:1202", 0.0, 2.55, 0.0, -1.0, [("hp", 45, 2), ("ls", 110, 2.5, 0.7)]),
               ("mixkit:2182", 0.0, 0.42, 0.02, -5.0, [("hp", 35, 2), ("lp", 350, 2), ("ls", 80, 4.0, 0.7)]),
               ("mixkit:403", 1.5, 4.0, 0.15, -4.0, [("hp", 80, 2), ("ls", 130, 3.0, 0.7)]),
               ("mixkit:400", 0.3, 1.5, 0.25, -6.0, [("hp", 80, 2)])],
        type="event", channels=1, category="impact", seg=(0.0, 2.9),
        eq=[("peak", 300, 1.0, 0.8)], fade=(0.003, 0.6),
        norm=("peak", -3.0), gain=0.95,
        desc="Heavy rock/water impact: stone debris into a large water slam with low thud (2.9 s composite)."),

    # ---------------- HULL CREAKS (mono) ----------------
    "hull_creak_1": dict(
        src="mixkit:3076", type="event", channels=1, category="foley", seg=(0.15, 7.65),
        eq=[("hp", 35, 2), ("ls", 80, 2.0, 0.7), ("peak", 300, 1.0, 0.8)], fade=(0.08, 0.5),
        norm=("peak", -3.0), gain=0.8,
        desc="Long low ship hull creak / timber groan (Mixkit 'Ship hull creak', 7.5 s)."),
    "hull_creak_2": dict(
        src="freesound:113361", type="event", channels=1, category="foley", seg=(0.0, 2.1),
        eq=[("hp", 40, 2), ("ls", 90, 2.0, 0.7), ("peak", 400, 1.0, 0.8)], fade=(0.008, 0.35),
        norm=("peak", -3.0), gain=0.8,
        desc="Short sharp ship timber creak (Freesound CC0 'shipcreaks1', 2.1 s)."),

    # ---------------- RIGGING / ROPE STRAIN (mono) ----------------
    "rigging_1": dict(
        src="freesound:145721", type="event", channels=1, category="foley", seg=(31.05, 34.65),
        eq=[("hp", 70, 2), ("ls", 140, 2.0, 0.7), ("peak", 900, 1.5, 0.8)], fade=(0.05, 0.4),
        norm=("peak", -3.0), gain=0.8,
        desc="Mooring rope strain / fibres creaking against a cleat (3.6 s)."),
    "rigging_2": dict(
        src="freesound:500143", type="event", channels=1, category="foley", seg=(17.5, 21.6),
        eq=[("hp", 70, 2), ("ls", 140, 2.0, 0.7), ("peak", 900, 1.5, 0.8)], fade=(0.08, 0.5),
        norm=("peak", -3.0), gain=0.8,
        desc="Heavy mooring hawser creak/groan under strain (4.1 s)."),

    # ---------------- THUNDER: CLOSE (mono, dynamics preserved) ----------------
    "thunder_close_1": dict(
        src="mixkit:1300", type="event", channels=1, category="thunder", trim="auto", max_s=6.5,
        eq=[("hp", 25, 2)], fade=(0.004, 1.0),
        norm=("peak", -1.0), gain=1.0,
        desc="Close thunder crack + boom (Mixkit 'Strong close thunder explosion'), leading silence trimmed (peak -1 dBFS, no compression)."),
    "thunder_close_2": dict(
        src="mixkit:1279", type="event", channels=1, category="thunder", trim="auto", max_s=6.5,
        eq=[("hp", 25, 2)], fade=(0.004, 1.2),
        norm=("peak", -1.0), gain=1.0,
        desc="Close fast thunder impact/crack with short boom (Mixkit 'Fast thunder impact'), leading silence trimmed (peak -1 dBFS)."),

    # ---------------- THUNDER: MEDIUM (mono) ----------------
    "thunder_mid_1": dict(
        src="mixkit:1298", type="event", channels=1, category="thunder", trim="auto", max_s=8.0,
        eq=[("hp", 25, 2)], fade=(0.005, 1.0),
        norm=("peak", -2.0), gain=0.95,
        desc="Mid-distance single thunder strike with roll (Mixkit 'Mid strength single thunder'), leading silence trimmed (peak -2 dBFS)."),
    "thunder_mid_2": dict(
        src="mixkit:1296", type="event", channels=1, category="thunder", seg=(0.0, 10.5),
        eq=[("hp", 25, 2)], fade=(0.004, 1.5),
        norm=("peak", -2.0), gain=0.95,
        desc="Medium-distance deep thunder rumble/boom (Mixkit 'Thunder deep rumble'), trimmed to 10.5 s (peak -2 dBFS)."),

    # ---------------- THUNDER: DISTANT (mono) ----------------
    "thunder_far_1": dict(
        src="mixkit:1278", type="event", channels=1, category="thunder", trim="auto", max_s=7.0,
        eq=[("hp", 22, 2), ("lp", 850, 2), ("ls", 70, 2.0, 0.7)], fade=(0.01, 1.4),
        norm=("peak", -3.0), gain=0.9,
        desc="Distant thunder explosion / deep roll (Mixkit 'Distant thunder explosion'), low-passed for distance (peak -3 dBFS)."),
    "thunder_far_2": dict(
        src="mixkit:1292", type="event", channels=1, category="thunder", trim="auto", max_s=7.5,
        eq=[("hp", 22, 2), ("lp", 800, 2), ("ls", 70, 2.5, 0.7)], fade=(0.01, 1.2),
        norm=("peak", -3.0), gain=0.9,
        desc="Distant thunder-storm explosion with a second roll (Mixkit 'Distant thunder storm explosion'), distance-filtered (peak -3 dBFS)."),
    "thunder_far_3": dict(
        src="mixkit:1297", type="event", channels=1, category="thunder", trim="auto", max_s=16.0,
        eq=[("hp", 22, 2), ("lp", 750, 2), ("ls", 60, 2.5, 0.7)], fade=(0.01, 2.2),
        norm=("peak", -3.0), gain=0.9,
        desc="Long rolling distant thunder rumble (Mixkit 'Big thunder rumble'), low-passed, up to 16 s (peak -3 dBFS)."),
}


# ---------------------------------------------------------------------------
# Fetch
# ---------------------------------------------------------------------------
def download(url: str, dest: Path) -> None:
    dest.parent.mkdir(parents=True, exist_ok=True)
    cmd = ["curl", "-sS", "-L", "-m", "180", "-A", UA, "-o", str(dest), "-w", "%{http_code}", url]
    r = subprocess.run(cmd, capture_output=True, text=True)
    if r.returncode != 0 or r.stdout.strip() != "200":
        raise RuntimeError(f"download failed ({r.returncode}, http {r.stdout.strip()}): {url}")


def sha256_file(path: Path) -> str:
    h = hashlib.sha256()
    with open(path, "rb") as f:
        for chunk in iter(lambda: f.read(1 << 20), b""):
            h.update(chunk)
    return h.hexdigest()


def cmd_fetch(force: bool = False) -> None:
    RAW_DIR.mkdir(parents=True, exist_ok=True)
    for src, expected in SOURCE_SHA256.items():
        info = source_info(src)
        dest = info["raw_path"]
        if force or not dest.exists() or dest.stat().st_size < 3000:
            print(f"fetch {src}: {info['download_url']}")
            download(info["download_url"], dest)
        got = sha256_file(dest)
        if got != expected:
            raise RuntimeError(f"{src}: sha256 mismatch\n  expected {expected}\n  got      {got}")
        # Freesound MP3 sources also need an ffmpeg decode to 44.1 kHz stereo WAV.
        if dest.suffix.lower() == ".mp3":
            dec = RAW_DIR / "dec" / f"fs_{info['id']}.wav"
            if force or not dec.exists():
                dec.parent.mkdir(parents=True, exist_ok=True)
                subprocess.run(["ffmpeg", "-v", "error", "-y", "-i", str(dest), "-ar", str(SR),
                                "-ac", "2", "-c:a", "pcm_s16le", str(dec)], check=True)
        print(f"  ok {src} ({dest.stat().st_size / 1e6:.1f} MB, sha256 verified)")
    # Verify Mixkit titles against the category listing cards (title + download id inside one card).
    if "--verify-pages" in sys.argv:
        import html as _html
        cache: dict[str, dict] = {}
        for sid, (title, tag) in MIXKIT_ITEMS.items():
            listing = f"https://mixkit.co/free-sound-effects/{tag}/"
            if listing not in cache:
                r = subprocess.run(["curl", "-sS", "-L", "-m", "40", "-A", UA, listing],
                                   capture_output=True, text=True)
                cards: dict[str, str] = {}
                for m in re.finditer(r'data-audio-player-item-id-value="(\d+)"', r.stdout):
                    seg = r.stdout[m.end():]
                    nxt = seg.find("data-audio-player-item-id-value")
                    card = seg[:nxt] if nxt > 0 else seg[:6000]
                    if f"/download/{m.group(1)}/" not in card:
                        continue
                    t = re.search(r"item-grid-card__title[^>]*>\s*([^<]+)", card)
                    if t:
                        cards[m.group(1)] = _html.unescape(t.group(1).strip())
                cache[listing] = cards
            got = cache[listing].get(str(sid), "?")
            ok = got.lower() == title.lower()
            print(f"  card {sid}: {'OK' if ok else 'CHECK'} | {got}")


# ---------------------------------------------------------------------------
# Build
# ---------------------------------------------------------------------------
def build_track(key: str, cfg: dict) -> dict:
    if "parts" in cfg:
        # Composite event: mix several source windows.
        seg_s = cfg["seg"]
        out_len = int(round((seg_s[1] - seg_s[0]) * SR))
        mix = np.zeros(out_len, dtype=np.float64)
        parts_src = []
        for (src, t0, t1, offset, gain_db, eq) in cfg["parts"]:
            sr, x = read_source(src)
            chunk = x[int(round(t0 * sr)):int(round(t1 * sr))].mean(axis=1)
            chunk = apply_eq(chunk, sr, eq, circular=False) * db_to_lin(gain_db)
            o = int(round((offset - seg_s[0]) * sr))
            e = min(out_len, o + len(chunk))
            if o < 0:
                chunk = chunk[-o:]; o = 0
            mix[o:e] += chunk[:e - o]
            parts_src.append(src)
        x = mix
        src_list = parts_src
        trim_info = "composite"
    else:
        src = cfg["src"]
        sr, x = read_source(src)
        x = to_channels(x, cfg["channels"])
        src_list = [src]
        trim_info = ""
        if cfg["type"] == "loop":
            loop_s, xfade_s = cfg["loop"]
            t0, t1 = cfg["seg"]
            seg = x[int(round(t0 * sr)):int(round(t1 * sr))]
            x = crossfade_loop(seg, loop_s, xfade_s, sr)
            for layer in cfg.get("layers", []):
                lsr, ly = read_source(layer["src"])
                ly = to_channels(ly, cfg["channels"])
                l0, l1 = layer["seg"]
                ly = crossfade_loop(ly[int(round(l0 * lsr)):int(round(l1 * lsr))], loop_s, xfade_s, lsr)
                ly = apply_eq(ly, lsr, layer.get("eq", []), circular=True) * db_to_lin(layer.get("gain_db", 0.0))
                x = x + ly
                src_list.append(layer["src"])
        else:
            if cfg.get("trim") == "auto":
                t0, t1, pk_t = auto_trim(x, sr, max_s=cfg.get("max_s"))
                trim_info = f"auto {t0:.2f}-{t1:.2f}s (peak@{pk_t:.2f}s)"
            else:
                t0, t1 = cfg["seg"]
                trim_info = f"seg {t0:.2f}-{t1:.2f}s"
            x = x[int(round(t0 * sr)):int(round(t1 * sr))].copy()

    is_loop = cfg["type"] == "loop"
    x = apply_eq(x, SR, cfg.get("eq", []), circular=is_loop)
    if not is_loop:
        fin, fout = cfg.get("fade", (0.01, 0.2))
        x = apply_fade(x, SR, fin, fout)
        if cfg.get("drive_db"):
            # Optional soft saturation for sparse impacts (raises density; not used on thunder/beds).
            x = np.tanh(x * db_to_lin(cfg["drive_db"]))
    norm = cfg["norm"]
    if norm[0] == "rms":
        x, applied = normalize(x, target_rms=norm[1], peak_ceiling=norm[2])
    else:
        x, applied = normalize(x, target_peak=norm[1])

    out_path = FINAL_DIR / f"{key}.wav"
    write_wav16(out_path, SR, x)
    ch = 1 if x.ndim == 1 else x.shape[1]
    return {
        "key": key, "path": f"assets/audio/final/{key}.wav", "abs_path": str(out_path),
        "duration": round(len(x) / SR, 3), "channels": ch, "sample_rate": SR,
        "loop": is_loop, "category": cfg["category"], "gain": cfg["gain"],
        "peak_dbfs": round(peak_db(x), 2), "rms_dbfs": round(rms_db(x), 2),
        "applied_gain_db": round(applied, 2), "bytes": out_path.stat().st_size,
        "sha256": sha256_file(out_path), "sources": src_list, "trim_info": trim_info,
    }


def load_registry() -> dict:
    if REGISTRY_PATH.exists():
        try:
            return json.loads(REGISTRY_PATH.read_text(encoding="utf-8"))
        except Exception:
            return {}
    return {}


def save_registry(reg: dict) -> None:
    REGISTRY_PATH.write_text(json.dumps(reg, indent=2) + "\n", encoding="utf-8")


def cmd_build(only: list[str] | None = None) -> list[dict]:
    FINAL_DIR.mkdir(parents=True, exist_ok=True)
    reg = load_registry()
    results = []
    keys = only if only else list(TRACKS.keys())
    for key in keys:
        if key not in TRACKS:
            raise KeyError(f"unknown track {key}")
        cfg = TRACKS[key]
        r = build_track(key, cfg)
        prev = reg.get(key, {}) if isinstance(reg.get(key), dict) else {}
        reg[key] = {
            "assetId": prev.get("assetId"),
            "path": r["path"],
            "duration": r["duration"],
            "channels": r["channels"],
            "loop": r["loop"],
            "category": r["category"],
            "gain": r["gain"],
        }
        results.append(r)
        print(f"{key:16s} {r['duration']:7.2f}s ch={r['channels']} loop={str(r['loop']):5s} "
              f"peak={r['peak_dbfs']:6.2f} rms={r['rms_dbfs']:6.2f} gain={r['applied_gain_db']:+6.2f}dB "
              f"{r['bytes']/1e6:.2f}MB  {r['trim_info']}")
    # Keep registry ordered like TRACKS, dropping stale keys.
    ordered = {k: reg[k] for k in TRACKS if k in reg}
    save_registry(ordered)
    build_index = FINAL_DIR / "_build_stats.json"
    stats = {}
    if build_index.exists():
        try:
            stats = json.loads(build_index.read_text(encoding="utf-8"))
        except Exception:
            stats = {}
    for r in results:
        stats[r["key"]] = {k: r[k] for k in ("duration", "channels", "sample_rate", "loop", "category",
                                             "peak_dbfs", "rms_dbfs", "applied_gain_db", "bytes",
                                             "sha256", "sources", "trim_info")}
    build_index.write_text(json.dumps(stats, indent=2) + "\n", encoding="utf-8")
    write_ledger(reg, stats)
    write_manifest(reg, stats)
    return results


# ---------------------------------------------------------------------------
# Ledger + manifest
# ---------------------------------------------------------------------------
def write_ledger(reg: dict, stats: dict) -> None:
    lines = []
    lines.append("# Storm Audio Licence Ledger")
    lines.append("")
    lines.append(f"Generated: {GENERATED_DATE} (sources downloaded {DOWNLOAD_DATE}) by `tools/storm_audio_prepare.py`. "
                 "Every shipped sound is derived from the sources below; raw downloads are kept out of the "
                 "shipped asset registry and are not redistributed.")
    lines.append("")
    lines.append("## Licence summary")
    lines.append("")
    lines.append("- **Mixkit — Mixkit Sound Effects Free License** (https://mixkit.co/license/, modal "
                 "https://mixkit.co/license/modal/sfxFree/). Verified 2026-12-21: *\"Items under the Mixkit Sound "
                 "Effects Free License can be used in your commercial and non-commercial projects for free... "
                 "video games... permitted to download, copy, modify, distribute and publicly perform the Sound "
                 "Effect Items\"*. It forbids redistributing the Item on its own / as stock / with source files. "
                 "Attribution is **not required**.")
    lines.append("- **Freesound — CC0 1.0 Universal (Public Domain Dedication)** "
                 "(https://creativecommons.org/publicdomain/zero/1.0/). Verified on each sound page "
                 "2026-12-21 (CC0 badge + `creativecommons.org/publicdomain/zero/1.0/` licence link). "
                 "Attribution is **not required**; credited as a courtesy.")
    lines.append("- No NC / ND / SA, no YouTube/game rips, no AI-generated or synthetic audio is used. "
                 "HQ preview streams from Freesound were used because original WAV downloads require a login.")
    lines.append("")
    lines.append("## Tracks")
    lines.append("")
    lines.append("| internal name | original filename | source site / URL | creator | licence + URL | attribution required | download date | sha256 (original) | edited filename | Roblox asset ID | permission checked |")
    lines.append("|---|---|---|---|---|---|---|---|---|---|---|")
    for key, cfg in TRACKS.items():
        srcs = cfg.get("parts") and [p[0] for p in cfg["parts"]] or [cfg["src"]]
        seen = []
        for s in srcs:
            if s not in seen:
                seen.append(s)
        for idx, s in enumerate(seen):
            info = source_info(s)
            name = key if idx == 0 else f"{key} (part {idx + 1})"
            edited = f"assets/audio/final/{key}.wav"
            aid = reg.get(key, {}).get("assetId")
            aid_s = f"`{aid}`" if aid else "_(pending upload)_"
            sha = info.get("sha256") or SOURCE_SHA256.get(s, "")
            lines.append(
                f"| `{name}` | `{info['original_filename']}` ({info['title']}) | {info['site']} — {info['page_url']} | "
                f"{info['creator']} | {info['licence']} — {info['licence_url']} | {info['attribution']} | "
                f"{DOWNLOAD_DATE} | `{sha}` | `{edited}` | {aid_s} | {info['permission_checked']} |")
    lines.append("")
    lines.append("## Per-file provenance and edit summary")
    lines.append("")
    lines.append("| key | source id(s) | edit summary | output duration | channels | peak dBFS | RMS dBFS | output sha256 |")
    lines.append("|---|---|---|---|---|---|---|---|")
    for key, cfg in TRACKS.items():
        st = stats.get(key, {})
        srcs = ", ".join(st.get("sources", []))
        if cfg["type"] == "loop":
            L, X = cfg["loop"]
            edit = (f"segment {cfg['seg'][0]:.1f}-{cfg['seg'][1]:.1f}s -> equal-power crossfade loop "
                    f"{L:.1f}s (X={X:.1f}s); zero-phase EQ {cfg.get('eq')}; {cfg['norm']}")
            for layer in cfg.get("layers", []):
                edit += (f"; + layer {layer['src']} seg {layer['seg'][0]:.1f}-{layer['seg'][1]:.1f}s "
                         f"(loop {L:.1f}s/X={X:.1f}s, EQ {layer.get('eq')}, {layer.get('gain_db', 0.0):+.1f} dB)")
        elif "parts" in cfg:
            edit = ("composite mix: " + "; ".join(f"{p[0]} {p[1]}-{p[2]}s @ +{p[3]}s ({p[4]} dB)" for p in cfg["parts"])
                    + f"; EQ {cfg.get('eq')}; fades {cfg.get('fade')}; {cfg['norm']}")
        else:
            edit = (f"{st.get('trim_info', '')}; EQ {cfg.get('eq')}; fades {cfg.get('fade')}; {cfg['norm']}")
        lines.append(f"| `{key}` | {srcs} | {edit} | {st.get('duration', '')} s | {st.get('channels', '')} | "
                     f"{st.get('peak_dbfs', '')} | {st.get('rms_dbfs', '')} | `{st.get('sha256', '')}` |")
    lines.append("")
    lines.append("## Source hashes (exact downloaded bytes)")
    lines.append("")
    lines.append("| source key | download URL | sha256 |")
    lines.append("|---|---|---|")
    for s, h in SOURCE_SHA256.items():
        info = source_info(s)
        lines.append(f"| `{s}` | {info['download_url']} | `{h}` |")
    lines.append("")
    lines.append("## Notes")
    lines.append("")
    lines.append("- Mixkit downloads are full 44.1 kHz PCM WAV masters from `assets.mixkit.co` (the same files served "
                 "by the item download modal); items with 24-bit masters were converted to float for DSP and "
                 "exported as 16-bit PCM WAV.")
    lines.append("- Freesound CC0 items were fetched as the public HQ MP3 previews "
                 "(`cdn.freesound.org/previews/...-hq.mp3`) and decoded with ffmpeg to 44.1 kHz stereo PCM because "
                 "original WAV downloads require a Freesound login. They are used for wind (518092, 518091, 861757, "
                 "735350), hull creak 2 (113361) and rigging/rope strain (145721, 500143).")
    lines.append("- Roblox audio moderation rejected earlier edits built from Mixkit 'Thunderstorm and rain loop' "
                 "(2402), 'Rain long loop' (2394), 'Light rain looping' (1249), 'Rain loop' (1250), 'Sea coast "
                 "breaking waves' (1206) and 'Sea waves loop' (1196). Those recordings were dropped and replaced "
                 "with other licensed sources; every asset ID recorded in this ledger is from the approved final "
                 "file listed on the same row.")
    lines.append("- `_raw/` downloads are working files only; delete them before publishing the repo if desired "
                 "(`--fetch` re-downloads and re-verifies every hash).")
    LEDGER_PATH.parent.mkdir(parents=True, exist_ok=True)
    LEDGER_PATH.write_text("\n".join(lines) + "\n", encoding="utf-8")


LAYERING = {
    "wind_low": "Always-on base wind body. 0.75-0.9 (approx -22 dBFS bus).",
    "wind_high": "On top of wind_low for exposed decks/masts; modulate by altitude/exposure 0.4-0.75.",
    "storm_rumble": "Constant sub/low pressure bed under everything; 0.5-0.9, keep sub energy restrained on phones.",
    "ocean_bed": "Primary sea surface layer; 0.6-0.75, crossfade with interior mixes.",
    "rain_far": "Distance-veiled rain curtain; 0.4-0.8 depending on camera/player exposure.",
    "rain_near": "Close heavy rain on player; 0.5-0.7 outdoors, 0 indoors.",
    "interior_rain": "Optional muffled rain under deck/cabin; 0.5-0.7 interior only.",
    "thunder_close_1": "Close strike: play at 1.0, no delay; pair with brief screen flash; randomize pitch 0.97-1.03.",
    "thunder_close_2": "Close strike variant: 1.0, no delay; use for nearer/large bolts (9 s boom).",
    "thunder_mid_1": "Mid strike: 0.9-0.95, delay = distance/343 m (e.g. 1-3 s), LP by distance optional.",
    "thunder_mid_2": "Mid strike variant: 0.9-0.95, delay 1-4 s.",
    "thunder_far_1": "Distant strike: 0.8-0.9, delay 3-9 s; already low-passed.",
    "thunder_far_2": "Distant roll: 0.8-0.9, delay 4-10 s; natural 0.7 s rise is the approach rumble.",
    "thunder_far_3": "Far long rolling rumble: 0.8-0.9, delay 5-12 s (up to 16 s).",
    "wave_impact_1": "Large wave slam on hull/rocks: 0.9-1.0 at 12-40 studs; add slight pitch variation 0.94-1.04.",
    "wave_impact_2": "Whitewater crash follow-up / different breaker: 0.85-0.95.",
    "wave_impact_3": "Rocky-shore breaker: 0.9-1.0 on cliffs/rocks.",
    "rock_impact_1": "Rock debris/stonefall impact: 0.7-0.85, short roll-off (25-60 studs).",
    "rock_impact_2": "Heavy rock/water slam: 0.9-1.0, short roll-off; layer under wave_impact_1 for big hits.",
    "hull_creak_1": "Hull timber stress: 0.65-0.85, played from hull points every 8-25 s.",
    "hull_creak_2": "Hull timber stress variant: 0.65-0.85.",
    "rigging_1": "Rope strain: 0.6-0.8 from mast/rigging points; randomize pitch 0.95-1.06.",
    "rigging_2": "Hawser creak variant: 0.6-0.8.",
    "wind_gust": "Random gust accents over wind_low/wind_high every 6-20 s: 0.6-0.8 (6.5 s natural gust swell).",
    "wind_spray_1": "Short gust/spray accent near breaking crests: 0.5-0.7 (3.2 s).",
    "wind_spray_2": "Short gust/spray accent near breaking crests: 0.5-0.7 (3.6 s).",
    "wake_slosh_1": "Bow/wake slosh near hull waterline: 0.6-0.8.",
    "wake_slosh_2": "Heavier water plunge/slosh: 0.6-0.8.",
    "deck_rain_1": "Short hard-surface rain burst for deck emitters: 0.55-0.7.",
    "deck_rain_2": "Heavier 3.6 s rain burst on deck/metal: 0.55-0.7 (retrigger, don't hard-loop).",
}


def write_manifest(reg: dict, stats: dict) -> None:
    lines = []
    lines.append("# Storm Audio Manifest")
    lines.append("")
    lines.append(f"Generated: {GENERATED_DATE} (sources downloaded {DOWNLOAD_DATE}) by `tools/storm_audio_prepare.py`. "
                 "Machine-readable registry: `_asset_ids_audio.json`; licences: `docs/STORM_AUDIO_LEDGER.md`.")
    lines.append("")
    lines.append("## Registry schema (`_asset_ids_audio.json`)")
    lines.append("")
    lines.append("`key -> { assetId, path, duration, channels, loop, category, gain }`")
    lines.append("")
    lines.append("- `assetId`: Roblox audio asset ID as a **string** (or `null` if upload did not complete).")
    lines.append("- `path`: project-relative path of the edited final WAV (`assets/audio/final/<key>.wav`).")
    lines.append("- `duration`: seconds; `channels`: 1 (mono positional events) or 2 (stereo beds); "
                 "`loop`: `true` for seamless beds.")
    lines.append("- `category`: `wind` | `rain` | `ocean` | `ambience` | `impact` | `foley` | `thunder`.")
    lines.append("- `gain`: **linear playback volume multiplier** (0.0-1.0) calibrated so the recommended stack sums "
                 "with headroom; multiply by your mixer's master/bus gain (e.g. `sound.Volume = baseBus * key.gain`).")
    lines.append("")
    lines.append("## Semantic keys")
    lines.append("")
    lines.append("| key | assetId | loop | ch | dur (s) | category | gain | peak dBFS | RMS dBFS | description |")
    lines.append("|---|---|---|---|---|---|---|---|---|---|")
    for key, cfg in TRACKS.items():
        e = reg.get(key, {})
        st = stats.get(key, {})
        aid = e.get("assetId")
        aid_s = f"`{aid}`" if aid else "_(pending)_"
        lines.append(f"| `{key}` | {aid_s} | {str(cfg['type'] == 'loop').lower()} | {st.get('channels', '')} | "
                     f"{st.get('duration', '')} | `{cfg['category']}` | {cfg['gain']} | {st.get('peak_dbfs', '')} | "
                     f"{st.get('rms_dbfs', '')} | {cfg['desc']} |")
    lines.append("")
    lines.append("## Intended layering")
    lines.append("")
    lines.append("**Continuous bed stack (all `Looped = true`, stereo, non-positional):**")
    lines.append("1. `storm_rumble` — sub/low pressure bed.")
    lines.append("2. `wind_low` + `wind_high` — storm wind body plus high whistling detail.")
    lines.append("3. `ocean_bed` — rolling rough-sea surf.")
    lines.append("4. `rain_far` + `rain_near` (swap `rain_near` -> `interior_rain` below deck) — rain layers.")
    lines.append("")
    lines.append("**One-shot / accent layer (all mono for positional 3D emitters; thunder may be played 2D/global):**")
    lines.append("- Waves: `wave_impact_1..3` on hull/rock/sea-surface emitters, staggered 4-12 s apart.")
    lines.append("- Impacts: `rock_impact_1..2` on rocks/debris, optionally layered under `wave_impact_1`.")
    lines.append("- Foley: `hull_creak_1..2`, `rigging_1..2`, `wake_slosh_1..2`, `deck_rain_1..2`, `wind_gust`, `wind_spray_1..2`.")
    lines.append("- Thunder: choose `thunder_close_*` / `thunder_mid_*` / `thunder_far_*` by strike distance; "
                 "**all leading silence is trimmed, so schedule the strike, then delay playback in code** "
                 "(`delay_s = distance_m / 343`, roughly 0-1 s close, 1-4 s mid, 3-12 s far). "
                 "Do not time-stretch thunder; pitch variance of +/-3% is safe.")
    lines.append("")
    lines.append("## Volume / gain recommendations")
    lines.append("")
    lines.append("| key | recommended linear gain | usage note |")
    lines.append("|---|---|---|")
    for key in TRACKS:
        lines.append(f"| `{key}` | {TRACKS[key]['gain']} | {LAYERING.get(key, '')} |")
    lines.append("")
    lines.append("- `gain` is already encoded per key in `_asset_ids_audio.json`; the values assume the asset files' "
                 "normalised levels (beds -22 to -29 dBFS RMS, one-shots peak -1 to -4 dBFS).")
    lines.append("- Start with master bus ~0.75 and the table gains; duck `wind_high` slightly during close thunder "
                 "if needed. Thunder close files peak at -1 dBFS by design (dynamics preserved, no compression).")
    lines.append("- Roblox usage: create `Sound` instances, set `SoundId = \"rbxassetid://<assetId>\"`, `Looped = true` "
                 "for beds, `RollOffMode = Enum.RollOffMode.InverseTapered`, `RollOffMaxDistance` 60-180 studs for "
                 "positional one-shots, 150-350 for wave impacts; set each `Sound.Volume = busGain * key.gain`.")
    lines.append("- For gapless beds, start all looped bed sounds at the same time (or stagger arbitrarily - loops are "
                 "seamless with equal-power crossfades) and never set `PlaybackSpeed` on beds.")
    lines.append("")
    lines.append("## Upload / format policy")
    lines.append("")
    lines.append("- All finals: 44.1 kHz 16-bit PCM WAV, mono events / stereo beds, <= 20 MB and < 7 min per file.")
    lines.append("- Uploaded with Studio MCP `mcp__roblox_studio_open_cloud_invoke` -> "
                 "`POST /assets/v1/assets` (`assetType: Audio`, creator userId `2891065471`, field `fileContent`), "
                 "polling `GET /assets/v1/operations/{id}`; asset IDs are written with `--register`.")
    lines.append("- Edited by `tools/storm_audio_prepare.py` (download, sha256 verify, EQ, equal-power loop "
                 "crossfade, silence trim, normalise, export).")
    lines.append("")
    lines.append("## Unverified / notes")
    lines.append("")
    pending = [k for k in TRACKS if not reg.get(k, {}).get("assetId")]
    if pending:
        lines.append(f"- **Pending Roblox asset IDs ({len(pending)}):** {', '.join('`' + k + '`' for k in pending)}.")
    else:
        lines.append("- All keys have Roblox asset IDs recorded in `_asset_ids_audio.json`.")
    lines.append("- Uploaded audio was not auditioned inside Roblox Studio by this worker (no Studio edits); "
                 "in-engine loudness/3D balance should be spot-checked in a playtest, especially thunder levels.")
    lines.append("- Freesound sources are HQ preview MP3s (transcoded by Freesound from the originals), used for "
                 "`wind_low`, `wind_high`, `wind_gust`, `wind_spray_1/2`, `hull_creak_2`, `rigging_1/2`; Mixkit "
                 "masters are 44.1 kHz PCM WAV.")
    lines.append("- Mixkit titles and durations were verified against the category listing cards (each used ID's "
                 "listed title and duration match the downloaded WAV); the licence was verified via the Mixkit "
                 "licence page/modal rather than per-item badges.")
    lines.append("- Six earlier candidates were rejected by Roblox audio moderation (Mixkit 'Thunderstorm and rain "
                 "loop', 'Rain long loop', 'Light rain looping', 'Rain loop', 'Sea coast breaking waves', 'Sea waves "
                 "loop') and were replaced with other licensed recordings; the IDs in `_asset_ids_audio.json` are "
                 "the approved replacements. Rejected/obsolete uploads are not referenced anywhere.")
    MANIFEST_PATH.parent.mkdir(parents=True, exist_ok=True)
    MANIFEST_PATH.write_text("\n".join(lines) + "\n", encoding="utf-8")


# ---------------------------------------------------------------------------
# Validate + register
# ---------------------------------------------------------------------------
def cmd_validate() -> int:
    errors = []
    stats = {}
    if (FINAL_DIR / "_build_stats.json").exists():
        stats = json.loads((FINAL_DIR / "_build_stats.json").read_text(encoding="utf-8"))
    reg = load_registry()
    for key, cfg in TRACKS.items():
        p = FINAL_DIR / f"{key}.wav"
        if not p.exists():
            errors.append(f"{key}: missing {p}")
            continue
        sr, x = read_wav(p)
        mono = x.mean(axis=1)
        dur = len(x) / sr
        ch = 1 if x.ndim == 1 else x.shape[1]
        size_mb = p.stat().st_size / 1e6
        pk, rms = peak_db(x), rms_db(x)
        # leading silence: time before first sample above -45 dBFS
        above = np.where(np.abs(mono) > db_to_lin(-45.0))[0]
        lead_ms = (above[0] / sr * 1000.0) if len(above) else dur * 1000
        if sr != SR:
            errors.append(f"{key}: sample rate {sr}")
        if ch != cfg["channels"]:
            errors.append(f"{key}: channels {ch} != {cfg['channels']}")
        if size_mb > 20.0:
            errors.append(f"{key}: size {size_mb:.1f} MB > 20 MB")
        if dur > 420.0:
            errors.append(f"{key}: duration {dur:.1f}s > 7 min")
        if pk > -0.2:
            errors.append(f"{key}: peak {pk:.2f} dBFS too hot")
        if cfg["type"] == "loop":
            # seam continuity: jump at wrap vs typical sample step, and level continuity
            step = float(np.abs(np.diff(mono)).mean() + 1e-12)
            seam = float(abs(mono[0] - mono[-1]))
            n = int(0.05 * sr)
            e_tail = float(np.sqrt(np.mean(mono[-n:] ** 2) + 1e-20))
            e_head = float(np.sqrt(np.mean(mono[:n] ** 2) + 1e-20))
            lvl_step = abs(lin_to_db(e_head) - lin_to_db(e_tail))
            seam_ratio = seam / step
            flag = "" if seam_ratio < 12.0 and lvl_step < 3.0 else "  <-- CHECK SEAM"
            print(f"VALID {key:16s} loop {dur:6.2f}s ch={ch} sr={sr} peak={pk:6.2f} rms={rms:6.2f} "
                  f"seam/step={seam_ratio:5.2f} edgeLevel={lvl_step:4.2f}dB size={size_mb:5.2f}MB{flag}")
            if flag:
                errors.append(f"{key}: loop seam check failed ({seam_ratio:.2f}, {lvl_step:.2f} dB)")
        else:
            print(f"VALID {key:16s} event {dur:6.2f}s ch={ch} sr={sr} peak={pk:6.2f} rms={rms:6.2f} "
                  f"lead={lead_ms:5.1f}ms size={size_mb:5.2f}MB")
            if lead_ms > 120.0:
                errors.append(f"{key}: leading silence {lead_ms:.1f} ms")
        reg[key] = {
            "assetId": reg.get(key, {}).get("assetId"),
            "path": f"assets/audio/final/{key}.wav",
            "duration": round(dur, 3), "channels": ch,
            "loop": cfg["type"] == "loop", "category": cfg["category"], "gain": cfg["gain"],
        }
    save_registry({k: reg[k] for k in TRACKS if k in reg})
    write_ledger(reg, stats)
    write_manifest(reg, stats)
    if errors:
        print("\nVALIDATION ERRORS:")
        for e in errors:
            print(" -", e)
        return 1
    print(f"\nAll {len(TRACKS)} tracks validated OK.")
    return 0


def cmd_register(key: str, asset_id: str, operation: str | None = None) -> None:
    if key not in TRACKS:
        raise KeyError(key)
    reg = load_registry()
    p = FINAL_DIR / f"{key}.wav"
    sr, x = read_wav(p) if p.exists() else (SR, np.zeros((SR, 1)))
    entry = reg.get(key, {})
    entry.update({
        "assetId": str(asset_id),
        "path": f"assets/audio/final/{key}.wav",
        "duration": entry.get("duration", round(len(x) / sr, 3)),
        "channels": entry.get("channels", 1 if x.ndim == 1 else x.shape[1]),
        "loop": TRACKS[key]["type"] == "loop",
        "category": TRACKS[key]["category"],
        "gain": TRACKS[key]["gain"],
    })
    reg[key] = entry
    reg = {k: reg[k] for k in TRACKS if k in reg}
    save_registry(reg)
    stats = {}
    if (FINAL_DIR / "_build_stats.json").exists():
        stats = json.loads((FINAL_DIR / "_build_stats.json").read_text(encoding="utf-8"))
    write_ledger(reg, stats)
    write_manifest(reg, stats)
    print(f"registered {key} -> {asset_id}" + (f" (op {operation})" if operation else ""))


def main() -> int:
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("--fetch", action="store_true", help="download raw sources and verify sha256")
    ap.add_argument("--verify-pages", action="store_true", help="with --fetch, verify Mixkit listing-card titles")
    ap.add_argument("--force", action="store_true", help="with --fetch, re-download existing files")
    ap.add_argument("--build", action="store_true", help="edit sources, write finals, registry and docs")
    ap.add_argument("--only", nargs="+", help="with --build/--validate, restrict to these keys")
    ap.add_argument("--validate", action="store_true", help="validate finals, refresh registry and docs")
    ap.add_argument("--register", nargs=2, metavar=("KEY", "ASSET_ID"), help="record an uploaded asset ID")
    ap.add_argument("--operation", help="optional Open Cloud operation id for the record")
    ap.add_argument("--all", action="store_true", help="fetch + build + validate")
    args = ap.parse_args()

    if args.all:
        cmd_fetch(force=args.force)
        cmd_build(args.only)
        return cmd_validate()
    if args.fetch:
        cmd_fetch(force=args.force)
    if args.build:
        cmd_build(args.only)
    if args.validate:
        return cmd_validate()
    if args.register:
        cmd_register(args.register[0], args.register[1], args.operation)
    if not any([args.fetch, args.build, args.validate, args.register, args.all]):
        ap.print_help()
    return 0


if __name__ == "__main__":
    sys.exit(main())
