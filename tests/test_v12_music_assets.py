#!/usr/bin/env python3
"""Offline validation of the actual original theme files; no Roblox upload.

Uses the Python standard library only, so the CI gate does not need an audio
synthesizer, FFmpeg or SciPy just to validate committed audio. The generator
additionally checks EBU R128 and true peak when rendering.
"""
from array import array
from hashlib import sha256
import json
import math
from pathlib import Path
import sys
import wave

ROOT = Path(__file__).resolve().parents[1]
path = ROOT / 'assets/models/overhaul_world/music'
m = json.loads((path / 'music_manifest.json').read_text())
assert m['Category'] == 'Music' and m['Key'] == 'Music.ExplorationLoop'
assert m['TemplateName'] == 'Music_ExplorationLoop' and m['Looped'] is True
assert m['DurationSeconds'] == 96 and m['SampleRate'] == 48000 and m['Channels'] == 2
assert m['TransposeSemitones'] == -2 and m['TempoBPM'] == 60
assert (ROOT / m['Source']).is_file()
for key in ('WAV','AuditionMP3'):
    entry = m[key]
    d = (path / entry['File']).read_bytes()
    assert len(d) == entry['Bytes'], f'{key} size'
    assert sha256(d).hexdigest() == entry['SHA256'], f'{key} hash'

with wave.open(str(path / m['WAV']['File']), 'rb') as w:
    assert (w.getnchannels(),w.getsampwidth(),w.getframerate(),w.getnframes()) == (2,2,48000,96*48000)
    pcm = array('h', w.readframes(w.getnframes()))
if sys.byteorder != 'little':
    pcm.byteswap()
assert max(pcm) < 32767 and min(pcm) > -32768
# Deterministic low-cost RMS sample: stride includes both channels.
sample = pcm[::29]
rms = 20*math.log10(math.sqrt(sum(x*x for x in sample)/len(sample))/32768)
assert -29 < rms < -17, rms
# Actual sample transition vs local natural waveform variation at the seam.
# Compare within each channel, not between interleaved stereo samples.
for c in range(2):
    track = pcm[c::2]
    local = track[-24000:] + track[:24000]
    d = sorted(abs(b-a) for a,b in zip(local,local[1:]))
    assert abs(track[0]-track[-1]) <= d[int(.99*len(d))], 'discontinuous loop'
assert -26 <= m['MixValidation']['IntegratedLUFS'] <= -18
assert m['MixValidation']['TruePeakDBTP'] <= -5
assert m['MixValidation']['ClippedSamples'] == 0
print(f'PASS original V12 music: 96s PCM16 stereo, actual RMS {rms:.2f}dBFS, file hashes, no clipping, local loop boundary continuity')
