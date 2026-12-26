"""Tempest Tide V1.2 — original ecological water/ambient SFX, not music.

Reference is physical acoustics, not copied recordings: broadband wave-bubble
breakers (DOSITS), rain splash/drop cavitation (DOSITS), reef shrimp crackle
(NOAA/WHOI), filtered distant current and quiet aquarium returns. All waveform
content is seeded noise, fluid impulse acoustics and procedural envelopes. No
external samples, melodic tones, continuous engine sounds or fabricated IDs.

build() is side-effect-free. Returns semantic key -> (48k mono float, loop,
target peak dBFS, gameplay reason). CLI exports isolated auditions; importing
this module does not overwrite the canonical sound registry.
"""
from __future__ import annotations
import argparse, hashlib, json, math, wave
from pathlib import Path
import numpy as np
from scipy.interpolate import CubicSpline
from scipy.signal import butter, sosfilt

SR=48000
TAU=2*math.pi

def tgrid(d):
    return np.arange(round(d*SR),dtype=np.float64)/SR

def band(d,lo,hi,seed,tilt=0.):
    """Original circular stochastic pressure/air noise; shape spectra, not tones."""
    n=round(d*SR)
    r=np.random.default_rng(seed)
    f=np.fft.rfftfreq(n,1/SR)
    safe=np.maximum(f,1)
    hp=(1+(max(lo,1)/safe)**6)**-.5
    lp=(1+(safe/max(hi,lo+1))**8)**-.5
    shape=hp*lp*(safe/max(1,math.sqrt(lo*hi)))**tilt
    z=(r.standard_normal(len(f))+1j*r.standard_normal(len(f)))*shape
    z[0]=0;z[-1]=0
    x=np.fft.irfft(z,n)
    return x/(np.std(x)+1e-12)

def drift(d,seed,interval=2.4):
    """Smooth nonuniform periodic low-frequency motion, no regular tremolo."""
    n=max(5,round(d/interval))
    r=np.random.default_rng(seed)
    kn=np.linspace(0,d,n+1); y=r.uniform(-1,1,n)
    y=np.r_[y,y[0]]
    s=CubicSpline(kn,y,bc_type="periodic")(tgrid(d))
    return np.clip(s,-1,1)

def swell(d,seed,count,attack=(.12,.45),release=(.7,2.0)):
    """Uneven wave groups: steep onset, feathered decaying wash, wrap-safe."""
    r=np.random.default_rng(seed)
    t=tgrid(d);out=np.zeros_like(t)
    # Stratified broadly over loop but avoid repeated exact wave interval.
    for i in range(count):
        start=(d/count*(i+r.uniform(.12,.88)))%d
        a=r.uniform(*attack); rel=r.uniform(*release)
        u=(t-start)%d
        e=np.minimum(u/max(a,1e-4),1)**1.6*np.exp(-np.maximum(u-a,0)/rel)
        out+=r.uniform(.45,1.0)*e
    return out/max(out.max(),.4)

def gauss_env(d,seed,num):
    """Irregular rotating/current eddies rather than a repetitive periodic beat."""
    r=np.random.default_rng(seed);t=tgrid(d);x=np.zeros_like(t)
    for i in range(num):
        c=(i+r.uniform(.15,.9))*d/num
        dx=(t-c+d/2)%d-d/2
        x+=r.uniform(.5,1)*np.exp(-.5*(dx/r.uniform(.65,1.8))**2)
    return x/max(x.max(),.01)

def circ_add(dst,src,offset,gain=1.):
    i=int(offset)%len(dst);n=len(src)
    a=min(n,len(dst)-i)
    dst[i:i+a]+=src[:a]*gain
    if a<n:dst[:n-a]+=src[a:]*gain

def fluid_impulse(d,r,f,ring=.16,noise_low=220,noise_high=4000,decay=.018):
    """A tiny pressure-cavity impact + rapidly damped noisy bubble resonance.
    Individual impulses are non-musical, detuned, nonharmonic and stochastic.
    """
    t=tgrid(d); n=len(t);q=r.standard_normal(n)
    # Little fluid grain with instant soft impact, not a pitched notification.
    filt=butter(2,[max(40,noise_low),min(18000,noise_high)],btype='bandpass',fs=SR,output='sos')
    q=sosfilt(filt,q);q/=max(np.std(q),1e-9)
    a=np.minimum(t/.0009,1)*np.exp(-t/max(decay,.001))
    phase=TAU*(f*t-.24*f*t*t/(max(d,.001)))+r.uniform(0,TAU)
    x=(q+ring*np.sin(phase))*a
    x[-max(2,round(.002*SR)):]*=np.linspace(1,0,max(2,round(.002*SR)))
    return x

def grain_bed(d,seed,rate,scale=.035,mode='bubble'):
    """Random pressure grains distributed across the *whole* loop, not 9 repeats."""
    r=np.random.default_rng(seed); n=round(d*SR);x=np.zeros(n)
    slots=r.uniform(0,d,round(rate*d));slots.sort()
    cluster=.65+.35*np.sin(TAU*(slots/d)*(1+r.integers(2,5))+r.uniform(0,TAU))**2
    for at,weight in zip(slots,cluster):
        if mode=='shrimp':
            dur=r.uniform(.009,.024);f=r.uniform(1250,4800);lo=r.uniform(650,1600);hi=r.uniform(3000,7800);ring=.035;dec=r.uniform(.0013,.004)
        elif mode=='rain':
            dur=r.uniform(.009,.032);f=r.uniform(850,3700);lo=r.uniform(550,1250);hi=r.uniform(2800,7800);ring=.13;dec=r.uniform(.002,.009)
        elif mode=='sand':
            dur=r.uniform(.020,.074);f=r.uniform(180,700);lo=160;hi=r.uniform(1400,2700);ring=0.;dec=r.uniform(.009,.028)
        else:
            dur=r.uniform(.034,.12);f=r.uniform(240,1550);lo=r.uniform(130,420);hi=r.uniform(1200,3100);ring=.10;dec=r.uniform(.009,.033)
        # amplitude distribution naturally contains rare nearby pressure grains.
        g=scale*weight*r.uniform(.22,1.)*(.30+.70*r.random()**2)
        circ_add(x,fluid_impulse(dur,r,f,ring,lo,hi,dec),at*SR,g)
    return x

def harbor():
    d=34.;s=swell(d,1101,9,(.09,.24),(.27,.95))
    soft=drift(d,1102,3)
    # Small, near-water laps under pilings and brief fizz on the retreat.
    x=band(d,72,520,1103,-.18)*(.15+.35*s)
    x+=band(d,430,2400,1104,.1)*(.05+.28*s**.85)
    x+=band(d,1300,5300,1105,-.18)*(.018+.09*s**1.6)
    x*=.87+.12*soft
    x+=grain_bed(d,1106,3.4,.15)
    return x

def freshwater():
    d=36.;a=.77+.23*drift(d,1201,2.8);s=gauss_env(d,1202,10)
    # Gentle broad shallow stream noise; no fictitious snapping marine colony.
    x=band(d,90,780,1203,-.18)*(.28+.13*s)*a
    x+=band(d,490,2000,1204,-.3)*(.055+.14*s)
    x+=grain_bed(d,1205,1.6,.19,'bubble')+grain_bed(d,1206,2.0,.07,'sand')
    return x

def rootmaze():
    d=33.;a=gauss_env(d,1211,8)
    # Nearby sheltered passage, filtered buffets through root channels.
    x=band(d,58,360,1212,-.1)*(.29+.23*a)
    x+=band(d,240,1060,1213,-.4)*(.09+.14*a)*(.8+.2*drift(d,1214,3.4))
    x+=grain_bed(d,1215,1.2,.12,'sand')+grain_bed(d,1216,.9,.13)
    # Sparse quiet reflections from irregular enclosed water passage.
    x+=.08*np.roll(x,int(.086*SR))+.035*np.roll(x,int(.17*SR))
    return x

def saltreef():
    d=38.;a=.79+.21*drift(d,1301,3.9);s=swell(d,1302,7,(.25,.65),(.7,1.8))
    # Distant breaker bed + many tiny irregular shrimp-like cavitation snaps.
    x=band(d,110,670,1303,-.16)*(.15+.11*s)
    x+=band(d,550,2300,1304,-.23)*(.025+.06*s)
    # A living reef is recognizably fine crackling, not the same freshwater
    # wash. Many far micro-snaps and sparse closer ones (no directional target).
    x+=a*grain_bed(d,1305,80,.92,'shrimp')
    x+=grain_bed(d,1307,8,1.22,'shrimp')
    x+=grain_bed(d,1306,.65,.17)
    return x

def deepgrotto():
    d=41.;s=gauss_env(d,1401,8)
    # Broad filtered water movement, with quiet subtle distance reflections,
    # not bass music, monster growls or a constant engine-like tonal hum.
    x=band(d,42,190,1402,-.08)*(.22+.19*s)
    x+=band(d,125,580,1403,-.3)*(.07+.085*s)*(.86+.14*drift(d,1404,4.0))
    b=grain_bed(d,1405,.55,.16)
    x+=.62*b+.14*np.roll(b,int(.13*SR))+.08*np.roll(b,int(.26*SR))
    return x

def aquarium():
    d=31.;a=.83+.17*drift(d,1501,4.4)
    # Quiet close filter-return/surface trickle. No motor hum, footsteps,
    # fabricated crowd chatter, or repetitive bleeps.
    x=band(d,210,1250,1502,-.2)*(.18+.035*drift(d,1503,2.4))
    x+=band(d,780,3900,1504,-.4)*.045*a
    x+=grain_bed(d,1505,13,.38,'bubble')*a
    x+=grain_bed(d,1506,5,.19,'rain')
    return x

def openwater():
    d=39.;s=swell(d,1511,8,(.28,.70),(1.1,2.8))
    a=.70+.30*drift(d,1512,3.2)
    # Open atmosphere, greater wave-bubble wash and a gentle diffuse wind.
    x=band(d,63,570,1513,-.10)*(.10+.31*s)
    x+=band(d,230,1950,1514,-.25)*(.07+.20*s)
    x+=band(d,1020,5200,1515,-.30)*(.025+.11*s)*a
    x+=grain_bed(d,1516,1.8,.13)*s
    return x

def stormfront_under():
    d=34.;s=swell(d,1601,8,(.18,.8),(1.,2.8))
    a=.78+.22*drift(d,1602,2.6)
    # Underwater overhead wave bubble sheets: broader low-mid pressure and
    # distant filtered spray/rain, no explosive crash or continuous vibration.
    x=band(d,64,550,1603,-.10)*(.22+.44*s)
    x+=band(d,270,1450,1604,-.22)*(.08+.20*s)*a
    x+=band(d,920,3100,1605,-.45)*(.035+.075*s)
    x+=grain_bed(d,1606,12,.12,'rain')*.65
    return x

def stormfront_rain():
    d=37.;gust=gauss_env(d,1701,12);s=swell(d,1702,8,(.35,.7),(1.2,2.4))
    a=.70+.30*drift(d,1703,2.)
    # Above-water air/rain impacts distinctly bright and grainy, with variable
    # wind and distant wave swell; no thunder unless a real event cue exists.
    x=band(d,450,6500,1704,-.16)*(.22+.18*gust)*a
    x+=band(d,1100,9200,1705,-.10)*(.08+.12*gust)
    x+=band(d,75,620,1706,-.25)*(.065+.17*s)
    x+=grain_bed(d,1707,92,.20,'rain')*(.65+.35*gust)
    return x

def whirlpool():
    d=32.;turn=gauss_env(d,1801,10);s=swell(d,1802,7,(.21,.55),(.45,1.4))
    # Irregular rolling current and bubble entrainment, with broad low-mid
    # rush & short diffuse swirls, never an engine loop or periodic pitch.
    x=band(d,82,700,1803,-.05)*(.19+.38*turn)
    x+=band(d,245,1800,1804,-.25)*(.055+.25*s)
    x+=grain_bed(d,1805,5.5,.18)*(.2+.8*turn)
    x+=.08*np.roll(x,int(.042*SR))+.035*np.roll(x,int(.103*SR))
    return x

def siltbloom():
    d=33.;a=.78+.22*drift(d,1901,3.2);s=gauss_env(d,1902,7)
    # Suspended silt is not itself loud: occluded gentle current & fine
    # settling sediment scuffs. This is a quiet environmental state layer.
    x=band(d,115,530,1903,-.24)*(.22+.14*s)*a
    x+=band(d,330,1120,1904,-.45)*(.04+.08*s)
    x+=grain_bed(d,1905,4,.16,'sand')*a
    return x

def asym(d,a,rel):
    t=tgrid(d);x=np.minimum(t/a,1)**1.5*np.exp(-np.maximum(t-a,0)/rel)
    n=round(.07*SR);x[-n:]*=np.linspace(1,0,n)**2
    return x

def warning_storm():
    d=.97;e=asym(d,.31,.18)
    # Short diffuse wet wind wash approaching, no alarm or fake lightning.
    return (band(d,110,580,2101,-.14)*.54+band(d,580,2800,2102,-.1)*.23)*e

def start_storm():
    d=1.26;e=asym(d,.20,.39)
    t=tgrid(d);s=np.exp(-.5*((t-.42)/.26)**2)*np.minimum(t/.05,1)
    return (.56*band(d,78,750,2103,-.05)+.22*band(d,430,2750,2104,-.16))*e+.17*band(d,1000,5000,2105,-.1)*s*e

def warning_whirl():
    d=.91;t=tgrid(d);e=np.exp(-.5*((t-.32)/.14)**2)+.7*np.exp(-.5*((t-.62)/.12)**2)
    return (.57*band(d,88,640,2201,-.1)+.14*band(d,520,1800,2202,-.2))*e*asym(d,.16,.5)

def start_whirl():
    d=1.17;t=tgrid(d);e=asym(d,.27,.35)
    x=(.62*band(d,69,760,2203,-.1)+.18*band(d,380,1700,2204,-.3))*e
    r=np.random.default_rng(2205)
    for at,f in ((.19,460),(.32,280),(.56,190)):
        circ_add(x,fluid_impulse(.15,r,f,.11,120,1400,.038),at*SR,.26)
    return x

def warning_silt():
    d=.80;t=tgrid(d);e=asym(d,.23,.19)
    x=.45*band(d,180,1030,2301,-.1)*e
    r=np.random.default_rng(2302)
    for at in (.17,.24,.37,.45):
        circ_add(x,fluid_impulse(.055,r,340,0,190,1900,.018),at*SR,.09)
    return x

def start_silt():
    d=1.02;e=asym(d,.17,.28)
    x=.50*band(d,150,1250,2303,-.15)*e
    r=np.random.default_rng(2304)
    for at in np.linspace(.15,.52,7)+r.uniform(-.02,.02,7):
        circ_add(x,fluid_impulse(.055,r,290,0,130,2100,.015),at*SR,.13)
    return x

def build():
    return {
      'Ambience.Dock':(harbor(),True,-13,'Quiet nearby lapping water around the actual open dock/promenade.'),
      'Ambience.Freshwater':(freshwater(),True,-14,'Soft shallow freshwater flow for the SunlitShelf.'),
      'Ambience.Saltwater':(saltreef(),True,-14,'Shallow reef acoustic texture: soft break-wash and tiny stochastic wildlife-like pressure snaps; not capture targets.'),
      'Ambience.DeepGrotto':(deepgrotto(),True,-16,'Deep protected water, subdued broad movement; no fake monster warning.'),
      'Ambience.Aquarium':(aquarium(),True,-17,'Quiet living exhibit water return/trickle; no motor hum or crowds.'),
      'Ambience.Rootmaze':(rootmaze(),True,-15,'Sheltered root gallery flow, subtly enclosed, only if runtime supports this actual region.'),
      'Ambience.OpenWater':(openwater(),True,-14,'Open-water air and wave wash, away from island/tank, only when actual surface position qualifies.'),
      'Event.StormfrontLoop':(stormfront_under(),True,-12,'Accepted actual underwater Stormfront: intermittent distant breaking-wave pressure.'),
      'Event.StormfrontRainLoop':(stormfront_rain(),True,-12,'Actual above-water Stormfront rainfall; distinctly airy raindrop/splash layer.'),
      'Event.WhirlpoolLoop':(whirlpool(),True,-13,'Actual active vortex current; turbulent water and irregular bubble swirls.'),
      'Event.SiltBloomLoop':(siltbloom(),True,-17,'Accepted occluded current and subtle sediment scuffs, not a fake loud event.'),
      'Event.StormfrontWarning':(warning_storm(),False,-13,'One accepted storm warning: a brief distant rising wet-air wash.'),
      'Event.StormfrontStart':(start_storm(),False,-12,'One actual storm activation: stronger wet wave/spray swell, not thunder.'),
      'Event.WhirlpoolWarning':(warning_whirl(),False,-13,'One accepted vortex warning: short approaching turbulent draw.'),
      'Event.WhirlpoolStart':(start_whirl(),False,-12,'One active vortex transition: fluid turn with entrained cavity-bubble wash.'),
      'Event.SiltBloomWarning':(warning_silt(),False,-17,'One accepted silt warning: restrained granular scuff of moving sediment.'),
      'Event.SiltBloomStart':(start_silt(),False,-15,'One actual plume activation: soft occluded sediment-water swish.'),
    }

def master(x,loop,peakdb):
    x=np.array(x,dtype=np.float64,copy=True)
    if loop:
        # Circular source FFTs and wrapped events are already continuous; only
        # four milliseconds blend last/first samples to identical integer seam.
        n=round(.004*SR);mid=(x[0]+x[-1])*.5
        a=np.linspace(0,1,n)**1.5;x[:n]=mid*(1-a)+x[:n]*a;x[-n:]=x[-n:]*a[::-1]+mid*(1-a[::-1]);x[0]=mid;x[-1]=mid
    else:
        n=min(round(.005*SR),len(x)//4);a=np.linspace(0,1,n);x[:n]*=a;x[-n:]*=a[::-1]
    x-=x.mean()
    x*=10**(peakdb/20)/max(np.max(np.abs(x)),1e-9)
    # Keep comfortable background in a low-volume adventure, priority cues
    # clear. Same RMS restraint as parent integration, no aggressive compressor.
    rms=np.sqrt(np.mean(x*x));limit=.035 if loop else .13
    if rms>limit:x*=limit/rms
    if loop:x[-1]=x[0]
    else:x[0]=0;x[-1]=0
    return np.clip(np.rint(x*32767),-32767,32767).astype('<i2')

def write_wav(path,q):
    with wave.open(str(path),'wb') as w:
        w.setnchannels(1);w.setsampwidth(2);w.setframerate(SR);w.writeframes(q.tobytes())

def read_wav(path):
    with wave.open(str(path),'rb') as w:
        assert w.getframerate()==SR and w.getnchannels()==1 and w.getsampwidth()==2
        return np.frombuffer(w.readframes(w.getnframes()),dtype='<i2').copy()

def db(a):return round(20*math.log10(max(float(a),1e-10)),2)

def qc(q,loop):
    a=q.astype(np.float64)/32767
    # Analyze full periodic spectral centroid and coarse band fractions.
    z=np.fft.rfft(a);f=np.fft.rfftfreq(len(a),1/SR);p=abs(z)**2;p[0]=0;power=p.sum()
    bands={}
    for l,h in ((25,120),(120,350),(350,900),(900,2400),(2400,6000),(6000,20000)):
        bands[f'{l}-{h}']=round(float(p[(f>=l)&(f<h)].sum()/max(power,1e-9)),4)
    frame=round(.5*SR);n=len(a)//frame;segments=a[:n*frame].reshape(n,frame) if n else a[None,:]
    levels=np.sqrt(np.mean(segments**2,axis=1))
    return {'PeakDbFS':db(np.max(abs(a))), 'RmsDbFS':db(np.sqrt(np.mean(a*a))),
            'DCMean':float(a.mean()),'SpectralCentroidHz':round(float(np.sum(f*p)/max(power,1e-9)),1),
            'BandPower':bands,'HalfSecondRms5dB':db(np.percentile(levels,5)),'HalfSecondRms95dB':db(np.percentile(levels,95)),
            'SeamSamples':int(abs(int(q[0])-int(q[-1]))) if loop else None,'ClippedSamples':int(np.sum(abs(a)>=.9999))}

def excerpt(q,seconds=4.8,at=0.):
    z=q[int(at*SR):int((at+seconds)*SR)].copy()
    n=min(round(.14*SR),len(z)//5)
    z[:n]=(z[:n]*np.linspace(0,1,n)).astype('<i2');z[-n:]=(z[-n:]*np.linspace(1,0,n)).astype('<i2')
    return z

def sequence(path,clips):
    out=[];timeline=[];cursor=0
    for name,q in clips:
        timeline.append({'Cue':name,'StartSec':round(cursor/SR,3),'DurationSec':round(len(q)/SR,3)})
        out.extend([q,np.zeros(round(.28*SR),dtype='<i2')]);cursor+=len(q)+round(.28*SR)
    write_wav(path,np.concatenate(out))
    path.with_suffix('.json').write_text(json.dumps(timeline,indent=2)+'\n')

def main():
    ap=argparse.ArgumentParser();ap.add_argument('--out',type=Path,required=True);ap.add_argument('--old',type=Path)
    args=ap.parse_args();args.out.mkdir(parents=True,exist_ok=True)
    report={};data={}
    for key,(x,loop,dbfs,reason) in build().items():
        q=master(x,loop,dbfs);name=key.replace('.','_')+'.wav';path=args.out/name;write_wav(path,q)
        assert np.array_equal(read_wav(path),q)
        row={'File':name,'Duration':len(q)/SR,'Loop':loop,'Purpose':reason,'RobloxSoundId':None,'SHA256':hashlib.sha256(path.read_bytes()).hexdigest(),'Bytes':path.stat().st_size}|qc(q,loop)
        assert row['ClippedSamples']==0 and (not loop or row['SeamSamples']==0)
        report[key]=row;data[key]=q;print(key,row['Duration'],row['PeakDbFS'],row['RmsDbFS'],row['SpectralCentroidHz'],flush=True)
    (args.out/'environment_refit_qc.json').write_text(json.dumps(report,indent=2)+'\n')
    keys=list(data)
    sequence(args.out/'Environment_Loops_Audition.wav',[(k,excerpt(data[k],4.5,4.2)) for k in keys if report[k]['Loop']])
    sequence(args.out/'Environment_Transitions_Audition.wav',[(k,data[k]) for k in keys if not report[k]['Loop']])
    if args.old:
        compare=[]
        for k in keys:
            if report[k]['Loop'] and (args.old/report[k]['File']).exists():
                old=read_wav(args.old/report[k]['File'])
                compare.extend([(k+' old',excerpt(old,4.5)),(k+' new',excerpt(data[k],4.5,4.2))])
        sequence(args.out/'Environment_Loops_AB.wav',compare)
if __name__=='__main__':main()
