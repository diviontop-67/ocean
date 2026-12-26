"""Designed organic creature sound effects for Tempest Tide V1.2.

Every waveform is original seeded synthesis: no recordings, external material,
music, trained voice imitation, or real-world weapon sounds. Creature calls use
irregular pulse excitation passing through moving, broad resonant cavities;
water wakes use independently patterned turbulent pressure/noise and bubble
clusters. Import is pure; build() returns raw wave arrays for the SFX lead's
normalizer. CLI writes only an explicitly chosen isolated audition directory.
"""
from pathlib import Path
import argparse, json, math, wave, hashlib
import numpy as np
from scipy import signal
SR=48000
TAU=math.tau


def grid(d): return np.arange(round(d*SR),dtype=np.float64)/SR

def uniform_knots(t, rate, seed):
    rng=np.random.default_rng(seed)
    k=np.arange(0,t[-1]+2/rate,1/rate)
    return np.interp(t,k,rng.uniform(-1,1,len(k)))

def curve(t, points):
    # Piecewise smoothstep interpolation, no discontinuous pitch/volume steps.
    x=np.array([a for a,b in points]); y=np.array([b for a,b in points]);u=np.clip(t/max(t[-1],1/SR),0,1)
    i=np.clip(np.searchsorted(x,u,side='right')-1,0,len(x)-2)
    q=np.clip((u-x[i])/np.maximum(x[i+1]-x[i],1e-8),0,1);q=q*q*(3-2*q)
    return y[i]+(y[i+1]-y[i])*q

def shape(t, a=.06, r=.12):
    d=t[-1]+1/SR
    return np.sin(np.pi/2*np.clip(t/a,0,1))**1.2*np.sin(np.pi/2*np.clip((d-t)/r,0,1))**1.6

def rms(x): return float(np.sqrt(np.mean(x*x)))

def norm(x): return x/(rms(x)+1e-9)

def bandnoise(d,lo,hi,seed):
    t=grid(d);f=np.fft.rfftfreq(len(t),1/SR);rng=np.random.default_rng(seed)
    # Smooth broad spectral band; random independent bins reduce static cyclic fizz.
    middle=np.sqrt(lo*hi);w=max(.22,np.log2(hi/lo)*.53)
    amp=np.exp(-.5*(np.log2(np.maximum(f,1)/middle)/w)**2);amp[0]=0
    z=amp*(rng.normal(size=len(f))+1j*rng.normal(size=len(f)));z[0]=0;z[-1]=z[-1].real
    return norm(np.fft.irfft(z,n=len(t)))

def lowpass(x,hz): return signal.sosfilt(signal.butter(2,hz,'lowpass',fs=SR,output='sos'),x)
def highpass(x,hz): return signal.sosfilt(signal.butter(2,hz,'highpass',fs=SR,output='sos'),x)
def resonance(x,f,q):
    b,a=signal.iirpeak(f,q,fs=SR)
    return signal.lfilter(b,a,x)

def formant_track(x,t,points,q):
    # Crossfade independent linear resonators; stable despite fast articulations.
    out=np.zeros_like(x);positions=[p[0] for p in points]
    samples=[norm(resonance(x,f,q)) for _,f in points]
    u=t/max(t[-1],1/SR)
    for i in range(len(points)-1):
        mask=(u>=positions[i])&(u < positions[i+1] if i<len(points)-2 else u<=positions[i+1])
        r=(u[mask]-positions[i])/max(1e-8,positions[i+1]-positions[i]);r=r*r*(3-2*r)
        out[mask]=samples[i][mask]*(1-r)+samples[i+1][mask]*r
    return out

def mix(d,events):
    x=np.zeros_like(grid(d))
    for at,v,g in events:
        i=round(at*SR);n=min(len(v),len(x)-i)
        if n>0:x[i:i+n]+=v[:n]*g
    return x

def natural_voice(d,seed,pitch,formants,expression,*,rough=.25,breath=.18,weight=.28):
    """Irregular glottal pressure wave, moving cavities, breath/growl, not a
    fixed note or oscillator chirp. Pitch is one animal gesture, not melody.
    """
    t=grid(d);rng=np.random.default_rng(seed)
    f=curve(t,pitch)*(1+.045*uniform_knots(t,23,seed+1)+.016*uniform_knots(t,97,seed+3))
    # Subharmonic roughness and nonlinear pulse timing create natural growl.
    phase=np.cumsum(np.maximum(15,f))*TAU/SR
    slow=uniform_knots(t,9,seed+33)
    source=np.zeros_like(t)
    for h in range(1,33):
        tilt=h**-.87*np.exp(-h/27)
        ph=(h-1)*.17+rng.uniform(-.20,.20)
        source+=tilt*np.sin(h*phase+ph+rough*.17*np.sqrt(h)*slow)
    source*=1+rough*.28*uniform_knots(t,47,seed+41)
    # Alternating pressure pulses and vocal fry; short chaotic throat texture.
    source*=1-rough*.33*(.5+.5*np.cos(phase*.5+.6+slow*.8))
    source=np.tanh(source*.85)+rough*.34*np.tanh(np.sin(phase*.5-oldphase(phase,slow))*.8)
    air=bandnoise(d,280,4200,seed+54)
    air*=.30+.70*(.5+.5*np.cos(phase-.8))**2
    source=norm(source)+breath*air
    vocal=np.zeros_like(t)
    for points,q,g in formants:
        vocal+=formant_track(source,t,points,q)*g
    vocal+=weight*norm(lowpass(source,160))
    vocal+=breath*.42*bandnoise(d,120,1450,seed+72)
    ex=curve(t,expression)*shape(t,.055,d*.20)
    # Breath follows the syllable, not a static hiss; clipping intentionally soft.
    y=np.tanh(vocal*(.79+.20*curve(t,[(0,.1),(.42,1),(.8,.65),(1,.2)])))*ex
    return highpass(y,19)

def oldphase(phase,slow):return .17*slow+.025*np.sin(phase*.31)

def breath(d,seed,lo,hi,expression,*,depth=.5):
    t=grid(d);n=bandnoise(d,lo,hi,seed);low=bandnoise(d,max(25,lo*.30),max(90,lo*1.10),seed+1)
    y=n*.66+low*depth
    y*=curve(t,expression)*shape(t,min(.05,d*.18),d*.18)*(1+.16*uniform_knots(t,32,seed+8))
    return highpass(y,23)

def bubble(d,seed,f,size=.6):
    t=grid(d);u=t/max(t[-1],1/SR);rng=np.random.default_rng(seed)
    # Resonance rises as a small bubble contracts and breaks, then stalls.
    freq=f*(1+.30*np.sqrt(u)-.10*u*u)+f*.03*uniform_knots(t,50,seed+11)
    phase=np.cumsum(freq)*TAU/SR
    x=(np.sin(phase)+.18*np.sin(2.04*phase+.7))*(np.exp(-u*5.7))
    x+=size*.20*bandnoise(d,max(130,f*.8),max(900,f*5),seed)*np.exp(-u*11)
    return highpass(x*shape(t,.003,d*.22),32)

def gurgle(d,seed,fmin,fmax,density=10,gain=.5):
    rng=np.random.default_rng(seed);events=[]
    cursor=.007
    while cursor<d-.025:
        length=float(rng.uniform(.045,.14));freq=float(np.exp(rng.uniform(np.log(fmin),np.log(fmax))))
        events.append((cursor,bubble(length,int(rng.integers(5,999999)),freq),float(rng.uniform(.25,.9))*gain))
        cursor+=float(rng.uniform(.32,1.7))/density
    return mix(d,events)

def body_swish(d,seed,lo,hi,shape_points,weight=.60):
    t=grid(d);slow=curve(t,shape_points)
    pressure=bandnoise(d,max(25,lo*.28),lo*1.18,seed+1)
    body=bandnoise(d,lo,hi,seed)
    fine=bandnoise(d,max(100,hi*.51),min(12500,hi*2.4),seed+29)
    turbulent=(.70*body+pressure*weight)+.17*fine*(.40+slow*.6)
    turbulent*=slow*shape(t,min(.035,d*.18),d*.20)*(1+.20*uniform_knots(t,37,seed+41))
    return highpass(turbulent,23)

def granular_rattle(d,seed,f,rate,force):
    t=grid(d);rng=np.random.default_rng(seed);events=[];at=.012
    while at<d-.025:
        strength=float(np.interp(at/d,[0,.16,.7,1],[.15,.7,1,.08]))
        dur=float(rng.uniform(.016,.052));q=grid(dur)
        n=bandnoise(dur,f*.75,f*3.8,seed+int(at*48000));
        sound=(.74*n+.26*np.sin(TAU*f*rng.uniform(.7,1.3)*q))*np.exp(-q/dur*7)*shape(q,.0018,dur*.38)
        events.append((at,sound,strength*float(rng.uniform(.45,1))*force))
        at+=float(rng.uniform(.60,1.50))/rate
    return mix(d,events)

def deep_echo(x,delay_gain):
    # Diffuse underwater return paths, each slightly darker than source;
    # the original remains clearly articulated and the late tail dissipates.
    y=x.copy()
    for dt,g,cut in delay_gain:
        i=round(dt*SR)
        if i<len(x):y[i:]+=lowpass(x[:-i],cut)*g
    return y

# Moving cavity tracks in Hz; broad resonances retain upper mids on small
# speakers while the sub-bass gives headphones the scale of the creature.
BOSS_FORMANTS=[([(0,180),(.25,290),(.62,405),(.86,244),(1,158)],2.2,.70),
               ([(0,420),(.24,620),(.60,910),(.83,505),(1,365)],3.0,.50),
               ([(0,940),(.38,1320),(.73,1080),(1,610)],3.6,.23),
               ([(0,1700),(.55,2050),(1,1080)],3.7,.13)]
BOSS_DISTANT=[([(0,118),(.35,235),(.70,175),(1,110)],2.0,.75),
              ([(0,345),(.32,540),(.70,360),(1,258)],2.8,.65),
              ([(0,720),(.35,1040),(.76,650),(1,540)],2.8,.30)]
ANCHOR_FORMANTS=[([(0,214),(.35,320),(.7,390),(1,220)],2.2,.75),
                 ([(0,490),(.35,718),(.7,820),(1,440)],3.2,.56),
                 ([(0,1130),(.6,1470),(1,1030)],3.1,.23)]
GLOW_FORMANTS=[([(0,460),(.25,610),(.68,530),(1,350)],3.1,.70),
               ([(0,875),(.35,1250),(.73,920),(1,690)],3.6,.44),
               ([(0,1610),(.5,1920),(1,1300)],4.0,.16)]
DART_FORMANTS=[([(0,510),(.45,700),(1,390)],2.5,.65),
               ([(0,1150),(.5,1900),(1,960)],3.0,.48)]


def anchor_grunt(d,seed,kind='tell'):
    path=([(0,84),(.23,96),(.47,130),(.69,91),(1,63)] if kind=='tell' else
          [(0,73),(.21,117),(.45,89),(.68,79),(1,56)])
    return natural_voice(d,seed,path,ANCHOR_FORMANTS,
      [(0,.03),(.14,.64),(.34,.88),(.50,.59),(.71,1),(.83,.62),(1,0)],rough=.61,breath=.35,weight=.31)

def build():
    """Return (raw float64 waveform, loop=False, target peak dBFS, purpose)."""
    out={}
    def add(k,x,peak,purpose):out[k]=(np.asarray(x,np.float64),False,peak,purpose)
    # PEBBLEFIN: quiet rounded irregular swimbladder chatter + tiny bubbles.
    add('Fish.BubbleChirp',mix(.40,[(.01,bubble(.10,6301,575,.45),.52),(.095,bubble(.075,6302,810,.35),.26),(.155,gurgle(.225,6303,380,1150,17,.34),.65)]),-16,'Pebblefin gentle wet bubble chatter; quiet nearby calm school')
    # DARTFIN: compact fast tail-flutter preparation, then high-frequency water flick.
    add('Fish.DartTell',mix(.82,[(.01,body_swish(.22,6311,380,2200,[(0,0),(.3,.58),(.66,1),(1,0)],.20),.42),(.24,body_swish(.25,6312,620,3400,[(0,0),(.4,.69),(.78,1),(1,0)],.25),.60),(.51,body_swish(.25,6313,850,4100,[(0,0),(.33,.9),(.58,1),(1,0)],.18),.80),(.38,natural_voice(.36,6318,[(0,185),(.55,240),(1,125)],DART_FORMANTS,[(0,0),(.38,.72),(.66,.45),(1,0)],rough=.44,breath=.49,weight=.12),.17)]),-13,'Dartfin fast escalating tail beats, recognizable wind-up before lunge')
    add('Fish.DartWhoosh',mix(.47,[(0,body_swish(.40,6321,450,3500,[(0,0),(.13,.55),(.30,1),(.5,.67),(1,0)],.34),.78),(.13,body_swish(.29,6322,1200,7300,[(0,0),(.22,1),(.6,.5),(1,0)],.17),.48),(.17,gurgle(.27,6324,540,1600,22,.40),.40)]),-10,'Dartfin sudden directional tail thrust, high sharp water turbulence')
    # BRISTLEBACK: inflation pressure, clustered keratin-like wet rattles,
    # abrupt burst puff. No electronic caution buzzer.
    d=1.24;t=grid(d)
    inflate=natural_voice(.97,6331,[(0,70),(.4,104),(.68,136),(1,190)], [([(0,165),(.4,310),(.75,620),(1,450)],2.3,.7), ([(0,580),(.45,850),(.83,1350),(1,1000)],3.2,.36)],[(0,0),(.17,.45),(.44,.7),(.75,.95),(1,0)],rough=.42,breath=.45,weight=.28)
    add('Fish.BristleTell',mix(d,[(.03,inflate,.47),(.08,breath(1.1,6332,95,1300,[(0,0),(.21,.3),(.7,.95),(1,0)],depth=.64),.45),(.25,granular_rattle(.91,6333,1100,32,.88),.62),(.70,gurgle(.45,6334,285,760,22,.50),.35)]),-12,'Bristleback rough hiss-inflate and accelerating spine rattle')
    add('Fish.BristlePuff',mix(.56,[(.01,body_swish(.48,6341,180,2600,[(0,0),(.08,1),(.31,.69),(.6,.32),(1,0)],.73),.9),(.03,granular_rattle(.24,6342,1400,62,.94),.50),(.045,gurgle(.47,6343,175,810,29,.63),.61)]),-9,'Bristleback abrupt organic water puff and short bristle chatter')
    # NEEDLEFIN: narrow rising watery nasal hiss followed by a sharply drawn
    # blade-like movement of water, not a technical projectile sound.
    d=1.08;t=grid(d)
    rasp=breath(d,6352,590,4100,[(0,0),(.16,.25),(.42,.57),(.65,.8),(.83,1),(1,0)],depth=.18)
    buzz=natural_voice(.92,6351,[(0,218),(.25,285),(.6,335),(.83,303),(1,180)], [([(0,680),(.6,1080),(1,630)],3.8,.64), ([(0,1750),(.7,2600),(1,1450)],3.2,.42)],[(0,0),(.16,.25),(.47,.72),(.73,1),(1,0)],rough=.38,breath=.69,weight=.04)
    add('Fish.NeedleTell',mix(d,[(.02,rasp,.59),(.14,buzz,.34),(.72,granular_rattle(.29,6354,2150,30,.45),.32)]),-13,'Needlefin taut thin-gill hiss and serrated warning rasp')
    add('Fish.NeedleFlick',mix(.59,[(.01,body_swish(.48,6361,840,6200,[(0,0),(.10,.69),(.31,1),(.6,.33),(1,0)],.08),.74),(.07,body_swish(.25,6362,2100,9500,[(0,0),(.22,1),(.70,.30),(1,0)],.05),.44),(.28,gurgle(.26,6363,800,1750,18,.46),.25)]),-10,'Needlefin rapid thin water-slice release and trailing bubbles')
    # ANCHORJAW: compact threatened throat grunts, heavy suction-lunge,
    # actual latch/body pressure and a wet release, each physically distinct.
    add('Fish.AnchorTell',mix(1.22,[(.02,anchor_grunt(.86,6371,'tell'),.83),(.46,anchor_grunt(.69,6372,'grip'),.57),(.1,body_swish(1.08,6373,70,920,[(0,0),(.3,.4),(.54,.75),(.82,1),(1,0)],.75),.23),(.20,gurgle(.85,6374,110,430,11,.38),.25)]),-11,'Anchorjaw low double-throat territorial gurgle, actual pre-hold warning')
    add('Fish.AnchorLunge',mix(.62,[(0,body_swish(.56,6381,100,1850,[(0,0),(.11,.47),(.34,1),(.62,.62),(1,0)],.90),.92),(.08,anchor_grunt(.44,6382,'grip'),.55),(.13,gurgle(.43,6383,110,530,23,.47),.35)]),-9,'Anchorjaw heavy wet lunge, no false latch sound')
    add('Fish.AnchorLatch',mix(.50,[(.00,body_swish(.24,6391,75,820,[(0,0),(.08,1),(.29,.58),(1,0)],.96),.68),(.055,anchor_grunt(.40,6392,'grip'),.79),(.05,gurgle(.40,6393,95,395,24,.50),.54)]),-9,'Anchorjaw actual body clamp with wet pressure and resonant grunt')
    add('Fish.HoldRelease',mix(.55,[(0,body_swish(.25,6394,240,2200,[(0,0),(.15,1),(.5,.35),(1,0)],.32),.6),(.055,gurgle(.49,6395,220,900,22,.68),.80),(.14,bubble(.23,6396,290,.78),.38)]),-13,'Actual hold releases: wet suction relaxation and collapsing bubbles')
    # GLOWGILL: restrained airy resonant throat warble and glitter-like water
    # bubbles, no repeated pitched musical pattern or electronics.
    add('Fish.GlowTell',mix(.67,[(.01,natural_voice(.61,6401,[(0,150),(.2,181),(.49,215),(.73,180),(1,114)],GLOW_FORMANTS,[(0,0),(.14,.3),(.44,.75),(.72,1),(1,0)],rough=.18,breath=.36,weight=.15),.77),(.13,gurgle(.49,6402,470,1220,15,.35),.24)]),-16,'Glowgill airy, uneasy liquid resonance before luminous retreat')
    add('Fish.GlowSignal',mix(.82,[(.015,natural_voice(.66,6405,[(0,131),(.27,155),(.49,145),(.71,120),(1,97)],GLOW_FORMANTS,[(0,0),(.15,.45),(.48,1),(.68,.62),(1,0)],rough=.13,breath=.43,weight=.10),.57),(.16,bubble(.25,6406,690,.37),.33),(.36,gurgle(.43,6407,610,1620,14,.30),.43)]),-17,'Glowgill soft hollow living-fish resonance and tiny water bubbles, calm or escape')
    # MIREMAW: distinctly living giant. Long distant sonar encounter call,
    # a physically articulated near-field bellow, and giant action Foley.
    add('Miremaw.TailSweep',mix(.92,[(0,body_swish(.86,6431,62,1700,[(0,0),(.11,.20),(.35,.9),(.52,1),(.79,.42),(1,0)],1.0),.86),(.14,body_swish(.62,6432,490,3600,[(0,0),(.29,.94),(.63,.52),(1,0)],.30),.46),(.17,anchor_grunt(.50,6434,'grip'),.19),(.33,gurgle(.50,6435,120,590,27,.48),.39)]),-8,'Huge body and tail force a rolling wall of rushing water')
    add('Miremaw.MudBurst',mix(1.05,[(0,body_swish(.79,6441,45,760,[(0,0),(.10,1),(.34,.67),(.66,.46),(1,0)],1.1),.93),(.055,granular_rattle(.83,6442,520,39,.82),.45),(.10,gurgle(.85,6443,80,410,35,.58),.45),(.28,body_swish(.73,6444,240,1450,[(0,0),(.25,.86),(.56,.51),(1,0)],.64),.43)]),-8,'Dense giant mud eruption: broad pressure, silt grains and trapped gas')
    add('Miremaw.CoilSweep',mix(.84,[(0,body_swish(.78,6451,70,1250,[(0,0),(.19,.52),(.47,1),(.81,.66),(1,0)],1.04),.73),(.04,natural_voice(.73,6452,[(0,37),(.35,49),(.61,42),(1,29)],BOSS_DISTANT,[(0,0),(.2,.54),(.45,.9),(.73,.67),(1,0)],rough=.64,breath=.33,weight=.45),.66),(.15,gurgle(.64,6453,90,420,30,.42),.47)]),-8,'Massive living body coils with sustained fluid growl, before any confirmed hold')
    add('Miremaw.CoilClamp',mix(.59,[(0,body_swish(.29,6461,70,900,[(0,0),(.09,1),(.29,.63),(1,0)],1.22),.66),(.073,natural_voice(.50,6462,[(0,44),(.19,52),(.44,37),(1,26)],BOSS_FORMANTS,[(0,0),(.13,.78),(.33,1),(.50,.65),(1,0)],rough=.69,breath=.47,weight=.48),.70),(.066,gurgle(.48,6463,95,350,26,.60),.57)]),-8,'Actual Miremaw successful hold: enormous wet clamp, body croak and compressed bubbles')
    # Containment is not an attack. Finish with two tactile shell-lock thuds,
    # a quieter surrendered living breath; no reward music or identical roar.
    add('Miremaw.Containment',mix(1.12,[(.00,body_swish(.58,6471,90,1120,[(0,0),(.24,.75),(.52,1),(1,0)],.45),.44),(.13,natural_voice(.73,6472,[(0,42),(.30,37),(.62,29),(1,24)],BOSS_DISTANT,[(0,0),(.16,.49),(.42,.73),(.67,.30),(1,0)],rough=.25,breath=.40,weight=.42),.53),(.44,granular_rattle(.16,6473,660,19,.95),.84),(.70,granular_rattle(.15,6474,1040,18,.80),.67),(.61,gurgle(.43,6475,170,680,16,.45),.37)]),-8,'Durable giant capsule seal: tactile locks and subdued living exhale')
    return out

# Explicit aliases for the integrating generator. No import side effects.
build_creatures=build


def preview_quantize(x,level):
    x=x.copy();n=min(round(.012*SR),len(x)//4);x[:n]*=np.sin(np.linspace(0,np.pi/2,n))**2;x[-n:]*=np.sin(np.linspace(np.pi/2,0,n))**2
    x-=np.mean(x);x*=10**(level/20)/max(np.max(np.abs(x)),1e-9)
    # Allow richer non-musical foreground dynamics while retaining headroom.
    if rms(x)>.23:x*=.23/rms(x)
    x[0]=x[-1]=0
    return np.clip(np.rint(x*32767),-32767,32767).astype('<i2')

def write_wav(path,x):
    with wave.open(str(path),'wb') as w:w.setnchannels(1);w.setsampwidth(2);w.setframerate(SR);w.writeframes(x.tobytes())

def audit(q):
    x=q.astype(float)/32768;t=np.arange(len(x))/SR;f,p=signal.welch(x,SR,nperseg=min(8192,len(x)));p=np.maximum(p,0);total=np.sum(p)+1e-18
    return {'Duration':round(len(q)/SR,4),'PeakDbFS':round(20*np.log10(np.max(abs(x))+1e-15),2),'RmsDbFS':round(20*np.log10(rms(x)+1e-15),2),'CentroidHz':round(float(np.sum(f*p)/total),1),'MobileBandPct':round(float(np.sum(p[(f>=200)&(f<=6500)])/total)*100,2),'Sub80Pct':round(float(np.sum(p[f<80])/total)*100,2),'EndpointSamples':[int(q[0]),int(q[-1])],'DC':float(np.mean(x)),'Samples':len(q)}

def main():
    p=argparse.ArgumentParser();p.add_argument('--out',required=True,help='isolated audition output dir; never shared manifest');args=p.parse_args();o=Path(args.out).resolve();o.mkdir(parents=True,exist_ok=True)
    data=build();stats={};wavs={}
    for k,(x,loop,db,purpose) in data.items():
        q=preview_quantize(x,db);fn=k.replace('.','_')+'.wav';write_wav(o/fn,q);wavs[k]=q;stats[k]=audit(q)|{'Purpose':purpose,'File':fn,'SHA256':hashlib.sha256((o/fn).read_bytes()).hexdigest(),'Loop':False}
    def audition(fname,keys):
        chunks=[];timeline=[];total=0
        for k in keys:
            q=wavs[k];timeline.append({'Cue':k,'StartSeconds':round(total/SR,3),'Duration':round(len(q)/SR,3)});chunks.extend([q,np.zeros(round(.37*SR),dtype='<i2')]);total+=len(q)+round(.37*SR)
        write_wav(o/fname,np.concatenate(chunks));(o/(Path(fname).stem+'_timeline.json')).write_text(json.dumps(timeline,indent=2)+'\n')
    audition('Miremaw_Actual_Movement_Audition.wav',['Miremaw.CoilSweep','Miremaw.TailSweep','Miremaw.MudBurst','Miremaw.CoilClamp','Miremaw.Containment'])
    audition('Creature_Vocal_Refit_Audition.wav',list(data))
    # Objective separation on log-frequency distributions (not proof of taste).
    keys=list(data);features=[]
    for k in keys:
        x=wavs[k].astype(float)/32768;f,p=signal.welch(x,SR,nperseg=min(4096,len(x)));bins=np.geomspace(28,14000,40);z=np.array([p[(f>=a)&(f<b)].sum() for a,b in zip(bins[:-1],bins[1:])]);z=np.sqrt(z+1e-15);features.append(z/(np.linalg.norm(z)+1e-12))
    sim=np.asarray(features)@np.asarray(features).T;np.fill_diagonal(sim,-1)
    qa={'Cues':stats,'PairwiseSpectralCosineMedian':float(np.median(sim[np.triu_indices(len(keys),1)])),'ClosestPairs':[{'Cue':keys[i],'Closest':keys[int(j)],'Cosine':round(float(sim[i,j]),4)} for i,j in enumerate(np.argmax(sim,axis=1))],'Notes':'Procedural original game SFX. Mobile band and similarity are objective waveform diagnostics, native playback and subjective audio review required.'}
    (o/'Creature_Vocals_QA.json').write_text(json.dumps(qa,indent=2)+'\n')
    print(f'Authored {len(data)} original organic creature cue WAVs; previews: {o}')
    for k,z in stats.items(): print(f'{k:27} {z["Duration"]:4.2f}s peak={z["PeakDbFS"]:5.1f} rms={z["RmsDbFS"]:5.1f} centroid={z["CentroidHz"]:6.0f} mobile={z["MobileBandPct"]:5.1f}%')
    print('Median normalized spectral-band cosine',qa['PairwiseSpectralCosineMedian'])
if __name__=='__main__':main()
