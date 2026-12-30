"""Validate every local original V12 PCM cue, hash and audition; no live audio IDs."""
from array import array
from pathlib import Path
import hashlib
import json
import math
import sys
import argparse
import wave

ROOT = Path(__file__).resolve().parents[1]
args = argparse.ArgumentParser();args.add_argument('--directory',type=Path,default=ROOT/'assets/models/overhaul_world/audio');args.add_argument('--allow-pending',action='store_true');opts=args.parse_args()
AUDIO = opts.directory.resolve()
M = json.loads((AUDIO / 'audio_manifest.json').read_text())
C = M['Cues']
SR = 48_000
refit = M.get('Generator') == 'source/build_sfx_refit.py'
checks = 0

def check(condition, name):
    global checks
    checks += 1
    assert condition, name

def pcm(path):
    with wave.open(str(path), 'rb') as w:
        check((w.getnchannels(), w.getsampwidth(), w.getframerate(), w.getcomptype()) == (1, 2, SR, 'NONE'), path.name + ' PCM format')
        frames = w.getnframes()
        data = w.readframes(frames)
    samples = array('h')
    samples.frombytes(data)
    if sys.byteorder != 'little':
        samples.byteswap()
    check(len(samples) == frames and frames > 0, path.name + ' exact sample count')
    return samples

def db(x):
    return 20 * math.log10(max(x, 1e-9))

check(M['SampleRate'] == SR, 'authored sample rate')
if refit:
    retired={'Sub.EngineLoop','Sub.EngineGuppyLoop','Sub.EngineMantaLoop','Sub.EngineTortoiseLoop','Sub.EngineKrakenLoop','Sub.HullCurrentLoop','Sub.Thruster'}
    pending=set(M.get('PendingCues',[]))
    check(not retired.intersection(C) and set(M.get('RetiredCues',[])) == retired, 'quiet refit explicitly retired all engine and drive cues')
    new_owner_sfx={'Aquarium.GalleryBubbles':'Aquarium_Gallery_Bubbles_elevenlabs.io.wav','Lift.Arrival':'Lift_Arrival_Chime_elevenlabs.io.wav','Wildlife.LargeDistantCall':'Giant_Fish_Distant_Call_elevenlabs.io.wav','Wildlife.LargeCloseBreath':'Giant_Fish_Close_Breath_elevenlabs.io.wav','Wildlife.LargePassingWater':'Giant_Fish_Passing_Water_elevenlabs.io.wav'}
    new_present=set(C)&set(new_owner_sfx)
    check((not pending and (len(C)==78 and not new_present or len(C)==83 and new_present==set(new_owner_sfx))) or (opts.allow_pending and pending=={'Miremaw.TellWarning','Miremaw.DeepSignal'} and len(C)==76), 'complete accepted refit or explicitly pending isolated candidate')
    check(all('Ability.'+k in C for k in ('SteadyGrip','FlashSnap','WideSweep','AnchorLock')) and 'Vehicle.CurrentStress' in C, 'real ability/current warning authored cues')
else:
    # Historical rejected draft: binary/source integrity only, NOT approval.
    check(len(C) >= 78, 'historical source cue inventory')
check(len({r['File'] for r in C.values()}) == len(C), 'unique files')
check(len({r['TemplateName'] for r in C.values()}) == len(C), 'unique template names')
check(len({r['SHA256'] for r in C.values()}) == len(C), 'no copied waveform masquerading as separate cues')
peak_db = []
rms_db = []
loops = 0
max_dc = 0.0
sizes = 0
supp = set()
for key, r in C.items():
    check(r['TemplateName'] == key.replace('.', '_'), key + ' template key')
    expected_name=new_owner_sfx[key] if refit and key in new_owner_sfx else r['TemplateName'] + '.wav'
    check(r['File'] == expected_name, key + ' basename')
    if refit and key in new_owner_sfx:
        check('elevenlabs.io' in r['DistributionTitle'] and 'noncommercial' in r['License'],key+' exact required free-plan attribution')
    f = AUDIO / r['File']
    check(f.resolve().parent == AUDIO.resolve() and f.is_file(), key + ' local file')
    raw = f.read_bytes()
    check(len(raw) == r['Bytes'] and hashlib.sha256(raw).hexdigest() == r['SHA256'], key + ' bytes/SHA')
    sizes += len(raw)
    # This source-only pack intentionally has no published IDs. A separate
    # verified native template registry, not fabricated IDs, controls playback.
    check(r['RobloxSoundId'] is None, key + ' unpublished source only')
    x = pcm(f)
    dur = len(x) / SR
    check(abs(dur - r['Duration']) <= 5.1e-5 and dur <= ((60 if r['Loop']else 8) if refit else 15), key + ' duration')
    peak = max(abs(v) for v in x) / 32767
    rms = math.sqrt(sum(v * v for v in x) / len(x)) / 32767
    dc = abs(sum(x) / len(x)) / 32767
    max_dc = max(max_dc, dc)
    peak_db.append(db(peak)); rms_db.append(db(rms))
    check(0.01 < peak < 0.8 and 0.001 < rms < (.24 if key=="Miremaw.TellWarning"and refit else .2), key + ' headroom/nonempty')
    check(abs(peak_db[-1] - r['PeakDbFS']) <= .03 and abs(rms_db[-1] - r['RmsDbFS']) <= .03, key + ' measured manifest levels')
    check(dc < (.00015 if refit else .0001), key + ' bounded DC')
    if r['Loop']:
        loops += 1
        check(x[0] == x[-1] and r['SeamSamples'] == 0, key + ' loop endpoint seam')
    else:
        # Legacy authored clips remove DC after fading, leaving <= 15 equal
        # integer endpoint samples (below -66 dBFS). New clips are exact zero.
        limit = 0 if refit or r.get('Source') == 'source/build_sfx_supplement.py' else 16
        check(x[0] == x[-1] and abs(x[0]) <= limit and r['SeamSamples'] is None, key + ' one-shot fades')
    if r.get('Source') == 'source/build_sfx_supplement.py':
        supp.add(key)
        check(bool(r.get('Purpose')), key + ' semantic purpose')

if refit:
    check(loops == 11 and all(k.startswith(('Ambience.','Event.'))for k,r in C.items()if r['Loop']), 'only quiet environmental loops')
    for k,r in C.items():check(bool(r.get('Purpose') and r.get('Source')), k+' exact source and context purpose')
else:
    check(loops >= 15, 'original and supplemental loops')
    check(len(supp) >= 32, 'supplement authored source inventory')
# Verify actual audition has precisely these cues (each once) and the expected
# PCM cut boundaries and silent gaps, rather than relying on its filename.
if refit and M.get('AuditionStoredSeparately') is True:
    # Cleanup-derived runtime pack contains only the exact source WAVs +
    # manifest, not redundant audition clips or rejected draft audio.
    check({p.name for p in AUDIO.glob('*.wav')} == {r['File']for r in C.values()}, 'only exact selected runtime audio WAVs')
    check({p.name for p in AUDIO.iterdir() if p.is_file()} == {r['File']for r in C.values()}|{'audio_manifest.json'}, 'no unselected or redundant audio payloads')
    print(f'REFIT RUNTIME SOURCE PASS {checks} PCM/hash/manifest checks; {len(C)} cues / {loops} loops / {sizes:,} source bytes; boss pending {sorted(pending)}; auditions preserved separately. No native asset IDs.')
else:
    timeline = json.loads((AUDIO / ('TempestTide_V12_SFX_Refit_Audition_Timeline.json'if refit else 'supplement_audition_timeline.json')).read_text())
    expected=set(C)if refit else supp
    check(len(timeline) == len(expected) and {r['Cue'] for r in timeline} == expected, 'complete audition')
    a = pcm(AUDIO / ('TempestTide_V12_SFX_Refit_Audition.wav'if refit else 'TempestTide_V12_SFX_Supplement_Audition.wav'))
    cursor = 0
    gap = round(.25 * SR)
    for r in timeline:
        key = r['Cue']
        n = round(C[key]['Duration']*SR)
        if refit:
            if C[key]['Loop']:n=min(n,round(2.5*SR))
        else:n=min(n,2*SR)
        check(abs(r['StartSeconds'] - cursor / SR) < .00051, key + ' audition start')
        check(abs(r['LengthSeconds'] - n / SR) < .00051, key + ' audition duration')
        check(any(a[cursor:cursor+n]) and a[cursor] == a[cursor+n-1] == 0, key + ' audition nonempty with clean fade')
        check(len(a[cursor+n:cursor+n+gap]) == gap and not any(a[cursor+n:cursor+n+gap]), key + ' audition silent separation')
        cursor += n + gap
    check(cursor == len(a), 'audition complete length')
    print(('REFIT CANDIDATE'if refit else 'HISTORICAL DRAFT INTEGRITY ONLY') + f' PASS {checks} PCM/hash/manifest/audition checks; {len(C)} cues / {loops} loops / {len(expected)} in complete preview; {sizes:,} source bytes; {len(a)/SR:.3f}s audition; peak {min(peak_db):.2f}..{max(peak_db):.2f} dBFS, RMS {min(rms_db):.2f}..{max(rms_db):.2f} dBFS, max DC {max_dc:.8f}')
