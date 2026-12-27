#!/usr/bin/env python3
"""Original nonmusical waterborne fin-motion Foley for the staged angelfish.
No animal recordings, sampled library phrases, electronic chirps or music."""
from pathlib import Path
import numpy as np
from scipy.signal import butter,sosfilt
import hashlib,json,math,wave
ROOT=Path(__file__).resolve().parents[1]
OUT=ROOT/"assets/models/overhaul_world/audio_extensions/zebra"
SR=48000
def band(rng,n,a,b):
    x=sosfilt(butter(2,[a,b],btype="bandpass",fs=SR,output="sos"),rng.standard_normal(n))
    return x/max(1e-8,np.std(x))
def env(t,center,attack,decay):
    # Realistic asymmetric fluid pulse: short fin onset, slower flow tail.
    k=t-center
    return np.exp(-0.5*(k/np.where(k<0,attack,decay))**2)
def make(key,duration,seed):
    n=round(SR*duration);t=np.arange(n)/SR;rng=np.random.default_rng(seed)
    low=band(rng,n,90,240);water=band(rng,n,250,900);surface=band(rng,n,750,2600)
    wobble=band(rng,n,8,29)
    if key=="Fish.ZebraTell":
        pulse=.45*env(t,.16,.042,.085)+.58*env(t,.33,.034,.075)+.36*env(t,.49,.038,.080)
        x=(.18*low+.20*water+.060*surface)*pulse*(.90+.10*np.tanh(wobble))
    else:
        pulse=.70*env(t,.12,.024,.085)+.49*env(t,.27,.031,.105)
        x=(.20*low+.34*water+.09*surface)*pulse*(.90+.10*np.tanh(wobble))
        # A different transient on the rapid tail turn, not a pitched tone.
        x+=.11*band(rng,n,220,480)*env(t,.10,.017,.11)
    # Small pressure propagation reflections remain wet, quiet and finite.
    for offset,gain in ((.034,.14),(.071,.075)):
        shift=round(offset*SR);x[shift:]+=gain*x[:-shift].copy()
    fade=min(round(.035*SR),n//6);r=np.sin(np.linspace(0,math.pi*.5,fade))**2
    x[:fade]*=r;x[-fade:]*=r[::-1]
    x=np.tanh(x*1.35)
    x*=10**(-12/20)/max(abs(x));i=np.round(x*32767).astype("<i2");i[0]=0;i[-1]=0
    return i
def db(a):return 20*math.log10(max(float(a),1e-10))
def main():
    OUT.mkdir(parents=True,exist_ok=True)
    cues={}
    for key,duration,seed,purpose in (("Fish.ZebraTell",.78,73021,"Quiet irregular fin rustle: actual accepted passive Escape warning only."),("Fish.ZebraFlee",.61,73037,"Different quick underwater tail swish: actual accepted ESCAPE phase only.")):
        pcm=make(key,duration,seed);file=key.replace(".","_")+".wav";path=OUT/file
        with wave.open(str(path),"wb")as w:w.setparams((1,2,SR,len(pcm),"NONE","not compressed"));w.writeframes(pcm.tobytes())
        x=pcm.astype(float)/32768
        assert pcm[0]==pcm[-1]==0 and max(abs(pcm))<32767
        calc=np.fft.rfft(x*np.hanning(len(x)));power=abs(calc)**2;freq=np.fft.rfftfreq(len(x),1/SR)
        cues[key]={"File":file,"TemplateName":key.replace(".","_"),"SHA256":hashlib.sha256(path.read_bytes()).hexdigest(),"Bytes":path.stat().st_size,"Duration":len(pcm)/SR,"SampleRate":SR,"Channels":1,"Bits":16,"Loop":False,"NativeSoundId":None,"PeakDbFS":round(db(max(abs(x))),3),"RmsDbFS":round(db(np.sqrt(np.mean(x*x))),3),"Energy250To2500Hz":round(float(power[(freq>=250)&(freq<=2500)].sum()/power.sum()),4),"Purpose":purpose}
    manifest={"SchemaVersion":1,"Status":"DefaultDisabledExtensionSourceOnly","NativePublished":False,"Generator":"tools/build_v12_zebra_sfx.py","License":"Original procedural nonmusic water-motion sound effects; no recordings or external audio.","RuntimeContract":"Only exact unique verified native Sound templates Fish_ZebraTell / Fish_ZebraFlee can play. Missing remains silent; same trip, actual state/timing, existing dedupe/budget. No new SFX or gameplay when extension disabled.","Cues":cues}
    (OUT/"audio_manifest.json").write_text(json.dumps(manifest,indent=2)+"\n")
    print(cues)
if __name__=="__main__":main()
