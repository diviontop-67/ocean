#!/usr/bin/env python3
"""Render original Tempest Tide exploration theme. No external samples or music.

The arrangement, instrument models and ambience below are all newly composed
for this project. Deterministic circular event/reverb mixing preserves the
musical phrase and reverb across the native Sound.Looped sample boundary.
Requires Python + NumPy + SciPy and FFmpeg. Run from any directory.
"""
from pathlib import Path
import hashlib
import json
import math
import re
import subprocess
import wave
import numpy as np
from scipy.signal import butter, sosfilt, oaconvolve

SR = 48000
BPM = 60
BARS = 24
TRANSPOSE_SEMITONES = -2 # User-approved lower register, same exact composition/tempo.
BAR = 4 * 60 / BPM
DURATION = int(BARS * BAR)
N = SR * DURATION
RNG = np.random.default_rng(741921)
OUT = Path(__file__).resolve().parents[1] / 'assets/models/overhaul_world/music'
OUT.mkdir(parents=True, exist_ok=True)
PI2 = 2 * np.pi
# Original D-centred score transposed to C at synthesis; open add-note colours.
# Bass note, four gently voice-led string voices, piano voicing.
BARSCORE = [
    ('D2',  ['A3','D4','F#4','E5'], ['D3','A3','F#4','E4']),
    ('G2',  ['B3','D4','F#4','A4'], ['G3','D4','B4','A4']),
    ('B2',  ['A3','D4','F#4','E5'], ['B3','F#4','A4','D4']),
    ('A2',  ['A3','C#4','F#4','B4'], ['A3','E4','B4','F#4']),
    ('E2',  ['G3','D4','F#4','B4'], ['E3','B3','G4','F#4']),
    ('G2',  ['G3','D4','E4','B4'], ['G3','D4','B4','E4']),
    ('F#2', ['A3','D4','F#4','A4'], ['F#3','A3','D4','F#4']),
    ('A2',  ['A3','C#4','E4','B4'], ['A3','E4','B4','C#4']),
    ('D2',  ['A3','D4','F#4','E5'], ['D3','A3','F#4','E4']),
    ('C#3', ['A3','C#4','E4','F#4'], ['C#3','A3','E4','F#4']),
    ('B2',  ['A3','D4','F#4','B4'], ['B3','F#4','D4','A4']),
    ('G2',  ['B3','D4','F#4','A4'], ['G3','D4','A4','B4']),
    ('F#2', ['A3','D4','F#4','A4'], ['F#3','A3','E4','D4']),
    ('E2',  ['G3','D4','F#4','B4'], ['E3','B3','G4','F#4']),
    ('G2',  ['G3','B3','D4','E4'], ['G3','B3','E4','D4']),
    ('D2',  ['A3','D4','F#4','A4'], ['D3','A3','D4','F#4']),
    ('B2',  ['A3','D4','F#4','B4'], ['B3','F#4','A4','D4']),
    ('G2',  ['B3','D4','E4','A4'], ['G3','D4','B4','E4']),
    ('F#2', ['A3','D4','F#4','A4'], ['F#3','A3','D4','E4']),
    ('A2',  ['A3','C#4','F#4','B4'], ['A3','E4','C#4','B4']),
    ('E2',  ['G3','D4','F#4','B4'], ['E3','B3','F#4','G4']),
    ('G2',  ['B3','D4','E4','A4'], ['G3','D4','A4','E4']),
    ('D2',  ['A3','D4','F#4','E5'], ['D3','A3','F#4','E4']),
    ('A2',  ['A3','D4','F#4','E5'], ['A3','D4','E4','F#4']),
]
# A sparse original, unhurried melody, articulated in the gaps between
# accompaniment. Each tuple is (beat offset, note, hold seconds, velocity).
MELODY = {
 0:[(.55,'F#5',1.5,.48),(2.72,'E5',1.10,.37)],
 1:[(.78,'D5',1.7,.42),(3.10,'A4',.70,.32)],
 2:[(.33,'B4',1.55,.42),(2.47,'F#5',1.18,.40)],
 3:[(1.02,'E5',2.25,.38)],
 4:[(.80,'B4',1.5,.38),(2.64,'G4',1.13,.36)],
 5:[(1.55,'D5',2.01,.41)],
 6:[(.43,'A4',1.06,.40),(1.93,'E5',.92,.41),(3.29,'F#5',.65,.37)],
 7:[(.33,'E5',2.15,.38)],
 8:[(.48,'A5',1.15,.42),(2.41,'F#5',1.03,.42)],
 9:[(.57,'E5',1.72,.42),(3.02,'C#5',.63,.31)],
 10:[(.68,'D5',2.15,.43)],
 11:[(.48,'B4',.94,.42),(2.10,'A4',1.46,.38)],
 12:[(.85,'F#5',1.63,.43),(2.8,'E5',1.05,.36)],
 13:[(.31,'D5',1.51,.40),(2.71,'B4',1.05,.37)],
 14:[(1.42,'E5',1.90,.39)],
 15:[(.35,'F#5',1.6,.42),(2.75,'A4',1.08,.33)],
 16:[(.65,'B4',1.4,.40),(2.84,'D5',.8,.35)],
 17:[(.83,'E5',1.8,.37)],
 18:[(.18,'F#5',1.38,.43),(2.18,'A5',.88,.38),(3.51,'E5',.39,.30)],
 19:[(.6,'F#5',2.2,.39)],
 20:[(.58,'D5',1.95,.37)],
 21:[(.38,'B4',1.13,.37),(2.38,'A4',1.26,.34)],
 22:[(.65,'E5',1.52,.38)],
 23:[(1.15,'D5',1.90,.35)],
}
# Quiet glints, not continuous ostinato or a drum groove.
GLINTS = [
 (1,1.80,'F#5'),(2,3.50,'A5'),(4,1.90,'D5'),(6,2.80,'A5'),
 (8,3.15,'E6'),(9,2.45,'B5'),(11,3.13,'F#5'),(14,3.22,'B5'),
 (15,1.65,'E5'),(17,2.30,'D6'),(18,3.76,'A5'),(21,1.65,'E5'),
 (23,3.33,'F#5'),
]

def midi(note):
    m = re.fullmatch(r'([A-G])(#?)(-?\d+)', note)
    return (int(m[3])+1)*12 + dict(C=0,D=2,E=4,F=5,G=7,A=9,B=11)[m[1]] + bool(m[2])

def freq(note):
    return 440 * 2**((midi(note)+TRANSPOSE_SEMITONES-69)/12)

def sm(x):
    x=np.clip(x,0,1)
    return x*x*(3-2*x)

def tt(length):
    return np.arange(int(SR*length),dtype=np.float64)/SR

def norm(x):
    return np.asarray(x/(max(1e-8,float(np.max(np.abs(x))))),dtype=np.float32)

def panning(pan):
    return np.array([np.cos((pan+1)*np.pi/4),np.sin((pan+1)*np.pi/4)],dtype=np.float32)

def mix_at(dst, signal, start, gain=1, pan=0):
    s=int(round(start*SR))%N
    a=np.asarray(signal,dtype=np.float32)
    if a.ndim==1:
        a=a[:,None]*panning(pan)[None,:]*np.float32(gain)
    else:
        a=a*np.float32(gain)
    first=min(N-s,len(a))
    dst[s:s+first]+=a[:first]
    if first<len(a): dst[:len(a)-first]+=a[first:]

def felt(note,hold,vel):
    """Quiet felted struck string model: inharmonic multi-string partials,
    staggered decays, mild soundboard transient, finite pedal-like release."""
    f=freq(note)
    length=hold+2.7
    t=tt(length)
    y=np.zeros_like(t)
    B=.00012 * (1 + max(0,(f-400)/800))
    attack=1-np.exp(-t/.006)
    off=np.maximum(0,t-hold)
    release=np.exp(-off/(.43+ .16*(400/(400+f)))) * sm((length-t)/.14)
    strengths=[1,.52,.29,.19,.145,.095,.065,.048,.030,.022,.014,.011,.008,.005]
    for i,a in enumerate(strengths,1):
        hz=i*f*np.sqrt(1+B*i*i)
        if hz>SR*.45: break
        # Lower struck-string partials ring, upper felted partials decay
        # substantially more quickly, especially at soft velocities.
        tau=(1.65+.52*(200/(200+f)))/(i**.63)
        bright=a*np.exp(-i*(1-vel)*.12)
        phase=RNG.uniform(-.22,.22)
        detune=.65 + .063*hz**.46
        mode=np.sin(PI2*hz*t+phase)*.73
        mode+=np.sin(PI2*(hz+detune*.38)*t+phase+.25)*.18
        mode+=np.sin(PI2*(hz-detune*.57)*t+phase-.21)*.09
        y+=bright*mode*np.exp(-t/tau)
    n=RNG.normal(0,1,len(t))
    hammer=sosfilt(butter(2,[200,2400], btype='bandpass', fs=SR,output='sos'),n)
    # Smooth non-percussive felt attack, no audible click.
    y=y*attack*release+hammer*.027*sm(t/.0035)*np.exp(-t/.022)
    return norm(y)

def nylon(note,hold=1.0):
    f=freq(note);L=hold+2.2;t=tt(L);y=np.zeros_like(t)
    # Rounded finger pluck; no bright steel edge.
    for k,a in enumerate([1,.31,.25,.105,.087,.055,.041,.021,.010],1):
        y+=a*np.sin(PI2*f*k*t+RNG.uniform(-.27,.27))*np.exp(-t/(1.32/(k**.62)))
    env=(1-np.exp(-t/.012))*np.exp(-np.maximum(0,t-hold)/.36)*sm((L-t)/.14)
    return norm(y*env)

def mallet(note):
    f=freq(note);t=tt(3.7);y=np.zeros_like(t)
    # Damped wooden/vibraphone hybrid, soft pitched body and a tiny resonant halo.
    for ratio,amp,tau in [(1,1,1.4),(2.001,.17,.64),(3.998,.10,.36),(7.03,.027,.14)]:
        y+=amp*np.sin(PI2*f*ratio*t)*np.exp(-t/tau)
    env=(1-np.exp(-t/.019))*sm((3.7-t)/.20)
    return norm(y*env)

def strings(note,hold,voice,start):
    """Airy bowed/ambient ensemble. Independent slowly moving phase and
    stereo placement, naturally cross-faded harmonics instead of block chords."""
    f=freq(note); L=hold+2.2; t=tt(L); y=np.zeros((len(t),2),np.float32)
    env=sm(t/(1.15+voice*.1))*sm((L-t)/2.2)
    motion=1+.055*np.sin(PI2*(.087+voice*.018)*(t+start)+voice*.77)
    for ii,cents in enumerate([-5.2,.25,5.4]):
        hz=f*2**(cents/1200); rate=.19+.063*(ii+voice%3)
        mod=.23*np.sin(PI2*rate*t+RNG.uniform(0,PI2))
        wavev=np.zeros_like(t)
        for k,amp in enumerate([1,.30,.15,.082,.038,.022,.010],1):
            wavev+=amp*np.sin(PI2*hz*k*t + k*mod + RNG.uniform(0,PI2))
        pan=(-.52 + .52*ii) + (-.12+.08*voice)
        y+=(wavev*env*motion).astype(np.float32)[:,None]*panning(float(np.clip(pan,-.94,.94)))[None,:]
    return norm(y)

def bass(note):
    f=freq(note);L=5.5;t=tt(L)
    y=.84*np.sin(PI2*f*t)+.23*np.sin(PI2*2*f*t+.2)+.075*np.sin(PI2*3*f*t+.9)
    env=sm(t/.8)*sm((L-t)/1.95)*(.95+.05*np.sin(PI2*.26*t))
    return norm(y*env)

def periodic_convolve(x,h):
    rendered=oaconvolve(x,h,mode='full').astype(np.float32)
    out=rendered[:N].copy()
    out[:len(rendered)-N]+=rendered[N:]
    return out
def periodic_filter(x,sos):
    # Filter including preceding loop state, avoiding synthetic start transient.
    tail=x[-SR*2:]
    return sosfilt(sos, np.concatenate([tail,x],axis=0),axis=0)[len(tail):].astype(np.float32)

def reverb_ir(ch):
    t=tt(4.8);nr=RNG.normal(0,1,len(t))
    body=sosfilt(butter(2,[170,4900],btype='bandpass',fs=SR,output='sos'),nr)
    low=sosfilt(butter(2,[110,1000],btype='bandpass',fs=SR,output='sos'),RNG.normal(0,1,len(t)))
    ir=(body*np.exp(-t/0.62)+.35*low*np.exp(-t/.84))*sm((t-.025)/.085)*sm((4.8-t)/.55)
    ir=ir/(np.sqrt(np.sum(ir*ir))+1e-12)*.76
    for j,(d,g) in enumerate([(.038,.12),(.061,.10),(.084,.074),(.119,.058),(.151,.043),(.206,.031)]):
        idx=int(SR*(d+(ch*2-1)*(.0027+j*.00035)))
        ir[idx]+=g*(1 if j%2==0 else -.78)
    return ir.astype(np.float32)

def stereo_reverb(bus):
    l,r=bus[:,0],bus[:,1]
    h0,h1=reverb_ir(0),reverb_ir(1)
    return np.column_stack([
        periodic_convolve(.82*l+.18*r,h0),periodic_convolve(.18*l+.82*r,h1)
    ])

piano=np.zeros((N,2),dtype=np.float32)
pad=np.zeros_like(piano);details=np.zeros_like(piano);bottom=np.zeros_like(piano)
# Play independent piano accompaniment with modest human timing/velocity.
patterns=[
   [(0.02,0,2.9,.41),(1.20,1,1.9,.32),(2.57,2,1.18,.28)],
   [(0.02,0,3.1,.39),(.28,2,2.65,.29),(2.48,1,1.35,.32)],
   [(0.03,0,2.7,.40),(1.47,1,1.8,.31),(2.85,3,.96,.29)],
   [(0.04,0,3.1,.37),(.86,1,2.2,.31),(2.20,2,1.52,.28)],
]
for bar,(low,voices,keys) in enumerate(BARSCORE):
    t=bar*BAR
    arc=.92+.08*np.sin(PI2*(bar-3)/24)
    # Start bowed ensemble before chord boundary; overlap only with smooth tails.
    for v,n in enumerate(voices):
        mix_at(pad, strings(n,3.62,v,t),
               t-.65+v*.08, gain=arc*[.041,.031,.028,.020][v])
    mix_at(bottom,bass(low),t-.22,.069*arc,0)
    for offset,which,hold,vel in patterns[bar%4]:
        n=keys[which]
        mix_at(piano,felt(n,hold,vel),t+offset+RNG.uniform(-.014,.014),
               .152*vel*arc,pan=-.16-.13*(which==0)+.055*which)
    for offset,n,hold,vel in MELODY[bar]:
        mix_at(piano,felt(n,hold,vel),t+offset+RNG.uniform(-.019,.019),.192*vel*arc,pan=.11)
    # Sparse nylon-like counter-colour on offbeats, never a regular groove.
    if bar in (0,3,5,7,9,11,13,16,19,20,22):
        n=keys[1 if bar%2 else 3]
        mix_at(details,nylon(n,1.05),t+3.12+RNG.uniform(-.09,.07),.026*arc,pan=-.36)
for bar,offset,n in GLINTS:
    mix_at(details,mallet(n),bar*BAR+offset,.0295*(.87+RNG.uniform(0,.18)),pan=.43)

dry=piano+pad+details+bottom
bus=.38*piano+.20*pad+.43*details+.07*bottom
mix=dry + stereo_reverb(bus)
del piano,pad,details,bottom,dry,bus
# Natural warm tone, gentle headroom for dialogue/SFX. No rhythmic pumping.
mix=periodic_filter(mix,butter(2,48,btype='highpass',fs=SR,output='sos'))
mix=periodic_filter(mix,butter(2,11000,btype='lowpass',fs=SR,output='sos'))
mix-=np.mean(mix,axis=0)
# Measure from the actual loop waveform with FFmpeg EBU R128, then apply only
# a global transparent gain; the arrangement's original dynamics stay intact.
master_temp=OUT/'_theme_premeasure.wav'
def write_wav(path,samples):
    with wave.open(str(path),'wb') as w:
        w.setnchannels(2);w.setsampwidth(2);w.setframerate(SR)
        w.writeframes(np.clip(np.rint(samples*32767),-32767,32767).astype('<i2').tobytes())

def measure(path):
    result=subprocess.run(['ffmpeg','-hide_banner','-nostats','-i',str(path),'-af','ebur128=peak=true','-f','null','-'],
                          stdout=subprocess.DEVNULL,stderr=subprocess.PIPE,text=True,check=True)
    summary=result.stderr.rsplit('Summary:',1)[-1]
    def value(regex):
        m=re.search(regex,summary)
        return float(m.group(1)) if m else None
    return {'IntegratedLUFS':value(r'I:\s+(-?[\d.]+) LUFS'),
            'LoudnessRangeLU':value(r'LRA:\s+(-?[\d.]+) LU'),
            'TruePeakDBTP':value(r'Peak:\s+(-?[\d.]+) dBFS')}

write_wav(master_temp,mix)
pre=measure(master_temp)
gain=min(10**((-21.5-pre['IntegratedLUFS'])/20),.49/max(1e-9,float(np.max(np.abs(mix)))))
mix*=np.float32(gain)
master_temp.unlink()
wav=OUT/'Music_ExplorationLoop.wav'
mp3=OUT/'Music_ExplorationLoop_Preview.mp3'
write_wav(wav,mix)
subprocess.run(['ffmpeg','-y','-hide_banner','-loglevel','error','-i',str(wav),
                '-codec:a','libmp3lame','-b:a','160k','-id3v2_version','3',
                '-metadata','title=Where Quiet Waters Meet',
                '-metadata','artist=Tempest Tide original soundtrack',
                '-metadata','comment=Lower-register revision (-2 semitones), original 60 BPM score',
                str(mp3)],check=True)
post=measure(wav);preview=measure(mp3)
# Validate actual quantized WAV, not only the intermediate floating-point mix.
with wave.open(str(wav),'rb') as w:
    assert w.getnchannels()==2 and w.getsampwidth()==2 and w.getframerate()==SR and w.getnframes()==N
    pcm=np.frombuffer(w.readframes(N),dtype='<i2').reshape((-1,2)).astype(np.float32)/32767.
step=np.abs(np.diff(pcm,axis=0))
boundary=np.abs(pcm[0]-pcm[-1])
stats={
    **post, 'RMSDBFS':float(20*np.log10(np.sqrt(np.mean(pcm*pcm)))),
    'SamplePeakDBFS':float(20*np.log10(np.max(np.abs(pcm)))),
    'ClippedSamples':int(np.count_nonzero(np.abs(pcm)>=.9999)),
    'DCOffset':np.mean(pcm,axis=0).tolist(),
    'StereoCorrelation':float(np.corrcoef(pcm[::16,0],pcm[::16,1])[0,1]),
    'BoundaryStep':boundary.tolist(),
    'OrdinaryStepP99':np.percentile(step,99,axis=0).tolist(),
    'BarRMSDBFS':[round(float(20*np.log10(np.sqrt(np.mean(pcm[i*SR*4:(i+1)*SR*4]**2)))),2) for i in range(BARS)],
    'PreviewMeasured':preview,
}
assert stats['ClippedSamples']==0 and max(stats['BoundaryStep'])<max(stats['OrdinaryStepP99'])
assert stats['IntegratedLUFS']<=-18 and stats['IntegratedLUFS']>=-26
assert stats['TruePeakDBTP']<=-5 and min(stats['BarRMSDBFS'])>-50
def info(p):
    data=p.read_bytes();return {'File':p.name,'Bytes':len(data),'SHA256':hashlib.sha256(data).hexdigest()}
manifest={
    'Schema':1,'Revision':2,'TransposeSemitones':TRANSPOSE_SEMITONES,'TempoBPM':BPM,'Title':'Where Quiet Waters Meet','Key':'Music.ExplorationLoop',
    'TemplateName':'Music_ExplorationLoop','RobloxSoundId':None,
    'Category':'Music','Looped':True,'DurationSeconds':DURATION,'SampleRate':SR,'Channels':2,
    'WAV':info(wav),'AuditionMP3':info(mp3),
    'Authoring':'Entirely original score and procedural instrument synthesis. No external musical works, protected melodies, samples, or recordings used.',
    'Source':'tools/gen_overhaul_theme_music.py',
    'MusicalDirection':'Calm peaceful open-ocean wonder; soft struck-string piano, warm ambient strings, sparse quiet wooden mallet and nylon notes, no vocals or drums. Constant base theme, not combat music.',
    'ImportNotes':'Import WAV only (PCM16); a verified Sound named Music_ExplorationLoop under V12 Templates Audio; set TT_VerifiedCue=true only after actual authorized upload/import, Looped=true under separate music bus. Preview MP3 is for audition, not the seamless master.',
    'MixValidation':stats,
}
(OUT/'music_manifest.json').write_text(json.dumps(manifest,indent=2)+'\n')
print(json.dumps(manifest,indent=2))
