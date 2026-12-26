"""Tempest Tide original mechanical + capture sonic redesign (48 kHz mono).

These are non-musical procedural sound effects. Distinct material Foley palettes
and explicit layer/event timing replace repetitive short chirp/swishes; nothing
is sampled from protected recordings. `build()` returns float PCM arrays and
semantics without touching the approved asset manifest. `--out` renders only
an isolated candidate. No engine beds or routine drive sounds.
"""
from pathlib import Path
import argparse, hashlib, json, math, wave
import numpy as np
from scipy import signal

SR=48_000; TAU=2*np.pi

def time(d):return np.arange(round(d*SR),dtype=np.float64)/SR

def gate(x,attack=.005,release=.06):
    x=np.array(x,dtype=float,copy=True);n=min(len(x)//2,max(1,round(attack*SR)));x[:n]*=np.sin(np.linspace(0,np.pi/2,n))**2
    n=min(len(x)//2,max(1,round(release*SR)));x[-n:]*=np.cos(np.linspace(0,np.pi/2,n))**2
    return x

def noise(d,seed,lo=80,hi=4000,rough=.8):
    n=len(time(d));f=np.fft.rfftfreq(n,1/SR);rng=np.random.default_rng(seed)
    lo=max(20,lo);hi=max(lo*1.1,hi);m=np.sqrt(lo*hi)
    s=np.exp(-.5*(np.log2(np.maximum(f,1)/m)/(rough*max(.25,np.log2(hi/lo)/2)))**2);s[0]=0
    y=np.fft.irfft(s*np.exp(1j*rng.uniform(0,TAU,len(f))),n)
    return y/(np.std(y)+1.e-9)

def filtered(x,lo=None,hi=None):
    if lo is not None and hi is not None:cut=[lo,hi];mode='bandpass'
    elif lo is not None:cut=lo;mode='highpass'
    else:cut=hi;mode='lowpass'
    return signal.sosfilt(signal.butter(2,cut,fs=SR,btype=mode,output='sos'),x)

def pack(d,*layers):
    y=np.zeros(len(time(d)))
    for at,x,g in layers:
        i=round(at*SR);n=min(len(x),len(y)-i)
        if n>0:y[i:i+n]+=g*x[:n]
    return y

def damped(d,seed,modes,attack=.0015,noisebody=0,band=(220,6500)):
    t=time(d);rng=np.random.default_rng(seed);x=np.zeros_like(t)
    for f,dec,weight in modes:
        # Irregular inharmonic material modes, not a pitched note progression.
        drift=rng.uniform(-.018,.018)*f
        ph=TAU*(f*t+drift*.05*(1-np.exp(-t/.05)))+rng.uniform(-.4,.4)
        x+=weight*np.sin(ph)*np.exp(-t/max(.003,dec))
    if noisebody:x+=noisebody*noise(d,seed+1,*band)*np.exp(-t/.015)
    return gate(x,attack,min(.12,d*.5))

def contact(d,seed,material='steel',size=1):
    """Physically inspired damped impacts with different actual materials."""
    modes={
      'steel':[(172,.095,.65),(593,.075,.39),(1188,.041,.22),(2549,.023,.12),(4183,.012,.06)],
      'ceramic':[(864,.036,.55),(1971,.042,.48),(3336,.022,.18),(5710,.012,.06)],
      'rubber':[(97,.05,.64),(188,.025,.27),(313,.018,.09)],
      'brass':[(423,.22,.55),(1019,.17,.35),(1697,.10,.20),(2671,.064,.10)],
      'glass':[(1173,.20,.46),(2619,.16,.33),(4178,.097,.12),(6923,.041,.06)],
      'hollow':[(135,.15,.59),(248,.093,.32),(789,.059,.12),(1542,.044,.05)],
      'grit':[(207,.045,.32),(811,.022,.15),(1747,.012,.08)],
    }[material]
    x=damped(d,seed,[(f*size,dc,g)for f,dc,g in modes],noisebody=.33 if material in ('steel','grit') else .19 if material!='rubber' else .035,band=(150,5500)if material!='rubber' else (65,450))
    return x

def air(d,seed,lo,hi,attack=.045,tail=.24,curve=1):
    t=time(d);e=np.minimum(1,t/max(.002,attack))**.85*(1-np.clip((t-max(.02,d-tail))/max(.001,tail),0,1))**curve
    x=noise(d,seed,lo,hi)*e
    return gate(x,.003,min(.08,d*.3))

def bubble(d,seed,f=180,strong=.8):
    t=time(d);rng=np.random.default_rng(seed);drift=.34*f*(1-np.exp(-t/.032));ph=TAU*np.cumsum((f+drift)/SR)+rng.uniform(-.3,.3)
    wave=np.tanh(1.25*(np.sin(ph)+.11*np.sin(2.3*ph)))
    return gate((strong*wave*np.exp(-t/(d*.27))+.05*noise(d,seed+2,f*.9,f*4)*np.exp(-t/.018)),.002,min(d*.35,.055))

def water(d,seed,low=90,high=2150,drops=15,mass=.6):
    """Irregular water agitation + droplets, with separate broad pressure body."""
    t=time(d);rng=np.random.default_rng(seed);e=np.sin(np.pi*np.clip(t/d,0,1))**.7
    y=(.27*noise(d,seed,low,high)+mass*.18*noise(d,seed+1,max(35,low*.42),max(160,low*1.7)))*e
    for i in range(drops):
        at=float(rng.beta(1.3,2.5)*d*.9);bd=min(d-at,float(rng.uniform(.035,.16)));f=float(rng.uniform(160,950))
        if bd<.009:continue
        z=bubble(bd,seed+7+i,f)*float(rng.uniform(.018,.12))
        ix=round(at*SR);n=min(len(y)-ix,len(z));y[ix:ix+n]+=z[:n]
    return gate(y,.006,min(.12,d*.25))

def room(x,seed,wet=.12,scale=1,dark=2500):
    """Early cavity reflection + short diffuse tail, bounded to cue duration."""
    if wet<=0:return x
    y=np.array(x,dtype=float,copy=True);rng=np.random.default_rng(seed)
    taps=[(.018,.42),(.043,-.28),(.069,.19),(.101,.16),(.151,-.13),(.217,.09)]
    reflected=np.zeros_like(y);m=filtered(x,hi=dark)
    for at,g in taps:
        j=round(at*scale*SR)
        if 0<j<len(y):reflected[j:]+=m[:-j]*g
    duration=min(.32*scale,len(y)/SR*.75);t=time(duration)
    if len(t)>16:
        impulse=noise(duration,seed+7,120,max(160,dark*.8)) * np.exp(-t/max(.01,duration*.18))
        impulse[:min(150,len(impulse))]*=np.linspace(0,1,min(150,len(impulse)))
        impulse/=np.sqrt(np.sum(impulse**2))+1e-9
        z=signal.fftconvolve(m,impulse)[:len(y)];reflected+=z*.17
    return gate(y+wet*reflected,.001,min(.07,len(y)/SR*.15))

def friction(d,seed,kind='gear',pitch=220):
    t=time(d);rng=np.random.default_rng(seed)
    if kind=='gear':
        # Mechanical contact has discrete tooth texture and a speed change.
        q=TAU*(pitch*t+(pitch*.20/d)*t*t);speed=.58+.42*np.sin(np.pi*t/d)**.6
        raw=.20*np.tanh(2.5*(np.sin(q)+.37*np.sin(2*q)))+.28*noise(d,seed,250,4300)*(.55+.45*np.sin(q*.61)**2)
        return gate(raw*speed,.013,.045)
    if kind=='fabric':
        e=np.sin(np.pi*t/d)**1.25;return gate((.30*noise(d,seed,380,3300)+.12*noise(d,seed+1,100,600))*e,.012,.08)
    if kind=='stretch':
        e=np.sin(np.pi*t/d)**.6;p=TAU*(pitch*t+pitch*.22/d*t*t)
        return gate((.34*noise(d,seed,90,860)*(.50+.50*np.sin(TAU*19*t+2*np.sin(TAU*3.2*t))**2)+.11*np.tanh(2*np.sin(p)))*e,.03,.08)
    raise ValueError(kind)

def sonar(d,seed,f,echoes,body=.08):
    # One physically motivated active sonar pulse and spaced attenuating
    # reflections. Not a tune or a succession of unrelated oscillator pips.
    impulse=damped(min(.31,d),seed,[(f,.048,1),(f*1.007,.042,.46),(f*.49,.035,.12)],noisebody=.09,band=(f*.5,f*2.5))
    layers=[(0,impulse,1)]
    for i,(at,g) in enumerate(echoes):layers.append((at,filtered(impulse,hi=max(180,f*(1.3-i*.3))),g))
    layers.append((.004,air(min(.33,d),seed+1,58,max(120,f*.7),attack=.015,tail=.28),body))
    return room(pack(d,*layers),seed+2,.20,1.5,dark=min(2900,f*1.6))

def build():
    C={}
    def add(k,y,peak,purpose):C[k]=(y,False,peak,purpose)
    # Sensor families: physically damped ping, heavy pressure return, and
    # delicate anomalous wet reflection. They intentionally share sonar
    # provenance but not the same spectrum/time/weight.
    add('Sonar.Ping',sonar(.79,201,1085,[(.162,.27),(.31,.105),(.47,.035)],.075),-10,'An actual transmitted sensor pulse plus separated water reflections: player knows sonar fired')
    add('Sonar.HeavySignal',room(pack(1.38,(0,sonar(1.23,204,292,[(.24,.28),(.51,.14),(.79,.09)],.42),.75),(.15,water(.95,208,52,480,5,1.1),.33)),201,.25,2,550),-10,'A heavier, longer low pressure return: larger approximate signal, not a boss reveal')
    add('Sonar.SpecialEcho',room(pack(.84,(0,contact(.09,211,'ceramic',.65),.42),(.14,sonar(.66,213,735,[(.19,.25),(.41,.12)],.10),.42),(.31,bubble(.12,216,252),.10)),217,.26,1.6,1800),-15,'An unusual glassy wet reflection from the actual anonymous research/event echo')
    # Capture: target catches, servo motion, three distinct contact stages,
    # secure vs empty closure, and earned perfect confirmation.
    add('Capture.TargetConfirm',room(pack(.24,(0,contact(.067,221,'ceramic',.85),.73),(.035,contact(.115,222,'rubber',1.15),.6),(.081,damped(.11,224,[(1247,.037,.18),(2179,.025,.10)]),.30)),223,.06,.65,5100),-15,'Short tactile magnetic switch closes when the server accepts a new target; no reward implied')
    add('Capture.Servo',room(pack(.68,(0,contact(.12,230,'ceramic',.64),.38),(.055,friction(.40,232,'gear',413),.83),(.185,air(.36,235,600,2700,.13,.18),.25),(.44,contact(.20,239,'steel',1.25),.47)),240,.12,.9,2800),-10,'Starting actuator, textured travelling teeth, then end-stop: the claw visibly extends')
    add('Capture.Grab',room(pack(.62,(0,air(.42,242,170,1100,.07,.16),.20),(.065,contact(.15,243,'steel',1.28),.40),(.185,contact(.16,244,'ceramic',.55),.52),(.322,contact(.25,245,'steel',.72),.83),(.344,contact(.15,246,'rubber',.9),.63)),247,.11,.85,3300),-8,'Three different finger contacts left/middle/final with a heavier last compression; readable real closing animation')
    add('Capture.Secure',room(pack(.90,(0,water(.41,250,230,2200,19,.35),.40),(.06,bubble(.29,251,156,1.1),.59),(.12,air(.28,253,450,3100,.035,.21),.31),(.35,contact(.27,252,'hollow',.98),.50),(.359,contact(.20,254,'steel',1.12),.78),(.49,damped(.26,255,[(943,.085,.28),(2018,.059,.14)]),.38)),256,.17,1.1,2500),-7,'Suction into capsule and large damped locking clasp only on durable catch; satisfying physical weight')
    add('Capture.Perfect',room(pack(.92,(0,contact(.24,259,'steel',.95),.48),(.042,contact(.62,260,'brass',1.15),.83),(.055,damped(.73,261,[(1573,.26,.30),(2771,.18,.2),(4213,.11,.12)]),.52),(.19,water(.44,262,400,4500,7,.08),.16)),263,.24,1.2,6000),-8,'A one-strike polished-metal/glass resonance layered on a latch for a real perfect grab, not repeated musical notes')
    add('Capture.Miss',room(pack(.48,(0,air(.35,266,115,920,.018,.28),.55),(.055,bubble(.23,267,111,.48),.61),(.155,contact(.10,265,'rubber',1.1),.20),(.19,air(.25,268,320,1500,.04,.20),.18)),268,.08,.72,980),-17,'A soft empty compression and escaping air when the grab misses; gentle failure, not a buzzer')
    add('Capture.WindowExpired',room(pack(.70,(0,air(.45,270,510,3180,.02,.37),.51),(.06,friction(.27,271,'gear',187),.32),(.34,contact(.17,272,'steel',1.3),.35),(.39,contact(.22,273,'rubber',1),.54)),274,.13,.8,3000),-13,'Distinct short pressure vent and retract end-stop: time ran out versus ordinary failed contact')
    # Four signature abilities: actual accepted activation is a single brief
    # mechanical/acoustic event, never an always-on propulsion sound.
    add('Ability.SteadyGrip',room(pack(.66,(0,contact(.20,279,'rubber',1.4),.58),(.07,contact(.28,280,'steel',.78),.78),(.18,contact(.15,281,'ceramic',.9),.53),(.30,air(.30,282,130,520,.03,.27),.19)),283,.13,.85,2400),-9,'GUPPY grip stabilises: restrained brace snaps into place and a low settling cushion, precision not power')
    add('Ability.FlashSnap',room(pack(.38,(0,air(.145,286,900,5800,.006,.12),.38),(.025,contact(.12,287,'ceramic',1.2),.82),(.057,contact(.19,288,'steel',1.10),.56),(.12,water(.24,290,580,3800,5,.09),.24)),291,.09,.7,5200),-8,'MANTA precision speed: fast airy intake and crisp double mechanical engagement, brief unmistakable readiness')
    add('Ability.WideSweep',room(pack(.94,(0,friction(.66,295,'fabric'),.78),(.12,water(.64,296,130,1850,18,.50),.60),(.30,contact(.30,298,'hollow',1.25),.46),(.56,air(.36,299,140,950,.04,.30),.38)),300,.14,1.3,2350),-9,'TORTOISE scoop unfolds wide: broad canvas/net brush, water displaced over a longer arc and frame catch')
    add('Ability.AnchorLock',room(pack(.91,(0,contact(.36,302,'hollow',.62),.65),(.09,friction(.34,304,'stretch',106),.33),(.28,contact(.43,305,'steel',.52),.78),(.293,contact(.24,309,'steel',1.08),.39),(.33,contact(.24,306,'rubber',.70),.69),(.52,air(.36,307,56,390,.06,.30),.24)),308,.18,1.25,1250),-8,'KRAKEN steady anchor lock: massive low bracket clamp with structural damping, distinct from collision or failure')
    # Actual incoming damage/repair-like state tones. No shooting/real-world
    # effects or physical weapon instructions: purely fictional game Foley.
    add('Vehicle.ShieldHit',room(pack(.58,(0,air(.30,311,1150,7300,.004,.24),.44),(.011,damped(.39,312,[(381,.125,.37),(1429,.09,.37),(3981,.045,.23)]),.58),(.075,water(.39,313,420,3300,9,.16),.32)),314,.22,1.15,3900),-8,'Brief crackling protective layer ripple and glassy resonance: shield absorbed damage, not hull metal')
    t=time(1.03);ramp=np.sin(np.pi*np.clip(t/1.03,0,1))**1.2;charge=filtered(noise(1.03,315,350,5400)*ramp,hi=3600)
    add('Vehicle.ShieldRecharge',room(pack(1.20,(0,charge,.28),(.16,damped(.89,316,[(473,.42,.24),(1717,.34,.12)]),.25),(.75,contact(.39,318,'glass',.82),.56)),319,.23,1.1,4600),-12,'A smooth filling electrical/water swell culminates in a single glass seal only when shield fully replenishes')
    add('Vehicle.HullHit',room(pack(.94,(0,contact(.55,321,'steel',.52),.82),(.004,contact(.18,320,'steel',1.32),.35),(.018,noise(.14,322,180,4700)*np.exp(-time(.14)/.035),.31),(.067,contact(.31,323,'hollow',.8),.45),(.19,friction(.53,325,'stretch',128),.22),(.36,water(.51,326,70,780,5,.7),.17)),327,.26,1.35,2200),-6,'Actual steel body contact, weighty dull impact and short structural flex: clearly more serious than shield ripple')
    # One rare structural event warning, deliberately not an engine or loop.
    add('Vehicle.CurrentStress',room(pack(.81,(0,air(.63,328,78,520,.11,.45),.28),(.11,friction(.53,329,'stretch',115),.35),(.48,contact(.22,330,'hollow',.75),.13)),331,.16,1.1,1250),-17,'A gentle hull flex only upon first verified strong current exposure this voyage; not ambient rumble')
    # Catastrophic real hull zero transition, layered structural body rather
    # than a generic explosive pop. Sound recedes into water pressure/bubbles.
    add('Vehicle.Crash',room(pack(2.82,(0,contact(.94,333,'steel',.43),.85),(.025,water(1.28,334,43,1000,18,1.15),.78),(.09,friction(.86,336,'stretch',83),.45),(.33,contact(.67,338,'hollow',.59),.69),(.56,air(1.66,340,80,2700,.075,1.27),.46),(.65,contact(.60,342,'steel',.71),.52),(.90,water(1.81,343,115,2100,43,.55),.52)),344,.32,1.6,2000),-5,'Actual zero-hull crash: progressive metal collapse, pressure displacement, secondary compartment clunks and long bubble escape')
    # Tether is a stylized capture tool in the game, acoustic only.
    add('Miremaw.TetherStrain',room(pack(.91,(0,friction(.82,347,'stretch',101),.79),(.21,air(.54,348,85,1100,.10,.39),.33),(.33,contact(.25,349,'hollow',.83),.29)),350,.14,1,1900),-9,'Actual warning/danger stage of capture restraint: irregular rubbing tension and low structural flex')
    add('Miremaw.TetherSnap',room(pack(.81,(0,friction(.15,351,'stretch',165),.47),(.135,contact(.13,352,'grit',1.3),.90),(.152,contact(.305,353,'rubber',1.35),.62),(.20,water(.53,354,160,2600,12,.28),.36)),355,.19,1.1,2600),-8,'Actual failed/released restraint: abrupt material snap and wet recoil, not an attack hit')
    # Fictional nonlethal control feedback distinct from vehicle damage.
    add('Control.Bubble',room(pack(.48,(0,bubble(.16,359,310,.7),.72),(.035,water(.38,360,300,2400,11,.16),.37),(.08,bubble(.17,361,215),.29)),362,.14,1.0,2500),-13,'Stylized accepted bubble control contact: soft air envelope and underwater pop')
    add('Control.Sonic',sonar(.58,364,627,[(.14,.30),(.32,.10)],.15),-11,'Fictional accepted acoustic control charge: short rounded pressure pulse, no implied hit')
    add('Control.PaddedTether',room(pack(.51,(0,friction(.39,367,'fabric'),.64),(.15,contact(.27,368,'rubber',1.35),.74),(.20,water(.26,369,160,1450,7,.20),.33)),370,.09,.9,1900),-12,'Accepted padded capture contact: broad soft material brush/stop, not metallic damage')
    add('Control.Arc',room(pack(.45,(0,air(.24,372,1550,8800,.004,.19),.42),(.032,damped(.32,373,[(811,.055,.38),(2911,.034,.21),(5183,.019,.12)]),.63),(.115,bubble(.20,374,412),.19)),375,.15,.8,4200),-11,'Accepted fictional electrical control charge: contained fizz and glassy electrical accent, not collision')
    # Docking and cargo logistics are deliberately different materials and
    # timing: hard docking coupler, unloading rolling hardware, recovery
    # pressure seal / positive receipt, and decline opening release.
    add('Vehicle.DockLatch',room(pack(.82,(0,friction(.28,378,'gear',124),.30),(.10,contact(.31,379,'hollow',.92),.54),(.30,contact(.38,380,'steel',.69),.78),(.303,contact(.12,384,'steel',1.08),.44),(.36,contact(.23,381,'rubber',.83),.56),(.54,air(.25,382,80,500,.018,.21),.20)),383,.18,.9,1800),-9,'Actual Docked transition: coupler rolls home, substantial metal catch, cushioning final seat')
    add('Cargo.DockUnload',room(pack(1.17,(0,friction(.49,386,'gear',201),.54),(.105,contact(.15,387,'ceramic',.64),.58),(.225,contact(.16,388,'hollow',1.45),.48),(.44,contact(.26,390,'ceramic',.54),.62),(.61,water(.48,391,300,1950,7,.23),.29),(.82,contact(.27,392,'rubber',1.30),.72)),393,.10,.8,3500),-9,'Actual nonempty durable unload: several rolling capsule contacts, hydraulic release and gentle tray settling; unlike ship coupler')
    add('Cargo.Recovered',room(pack(1.04,(0,water(.39,396,185,1700,17,.27),.38),(.17,bubble(.27,397,134,.83),.29),(.34,contact(.32,398,'hollow',.99),.54),(.45,contact(.58,399,'brass',.91),.79),(.47,damped(.52,400,[(1337,.18,.15),(2473,.09,.08)]),.26)),401,.22,1.15,4200),-8,'Actual paid retrieval of escrow: rising water, closing capsule and warm single medallion-like resonance; success rather than dock unload')
    add('Cargo.Left',room(pack(.76,(0,contact(.14,403,'ceramic',.47),.28),(.06,contact(.28,404,'rubber',.69),.63),(.14,air(.55,405,63,430,.07,.43),.43),(.32,water(.39,406,85,740,4,.64),.15)),407,.06,.75,850),-15,'Explicit accepted cargo release: muted unlocked lid and dissipating pressure; not a success or punishment jingle')
    return C

def normalize(x,peak_db,headroom=-1.0):
    x=np.asarray(x,dtype=np.float64).copy();assert x.ndim==1 and np.isfinite(x).all() and len(x)>32
    x-=np.mean(x);x=gate(x,.002,.045)
    # Gentle saturating peak control, not a loudness trick. Preserve texture.
    pk=np.max(np.abs(x))+1e-12;x=np.tanh(x/pk*1.05);x/=np.max(np.abs(x))+1e-12;x*=10**(min(peak_db,headroom)/20)
    w=gate(np.ones_like(x),.005,.045);x-=np.sum(x)/np.sum(w)*w
    x*=10**(min(peak_db,headroom)/20)/(np.max(np.abs(x))+1e-12)
    x[0]=x[-1]=0
    return x

def pcm(path,x):
    q=np.rint(np.clip(x,-1,1)*32767).astype('<i2')
    with wave.open(str(path),'wb') as f:f.setnchannels(1);f.setsampwidth(2);f.setframerate(SR);f.writeframes(q.tobytes())
    return q

def main():
    pa=argparse.ArgumentParser();pa.add_argument('--out',type=Path,required=True);pa.add_argument('--old',type=Path);args=pa.parse_args();out=args.out;out.mkdir(parents=True,exist_ok=True)
    C=build();metadata={};waves={}
    for k,(y,loop,peak,purpose) in C.items():
        x=normalize(y,peak);f=out/(k.replace('.','_')+'.wav');q=pcm(f,x);waves[k]=q.astype(float)/32767
        metadata[k]={'File':f.name,'Duration':len(q)/SR,'Loop':loop,'PeakDbFS':round(20*np.log10(np.max(np.abs(waves[k]))),2),'RmsDbFS':round(20*np.log10(np.sqrt(np.mean(waves[k]**2))),2),'Bytes':f.stat().st_size,'SHA256':hashlib.sha256(f.read_bytes()).hexdigest(),'Purpose':purpose}
    (out/'candidate_metadata.json').write_text(json.dumps(metadata,indent=2)+'\n')
    chosen=['Capture.Grab','Capture.Secure','Capture.Perfect','Capture.Miss','Vehicle.ShieldHit','Vehicle.HullHit','Vehicle.Crash','Vehicle.DockLatch','Cargo.DockUnload','Cargo.Recovered','Ability.SteadyGrip','Ability.FlashSnap','Ability.WideSweep','Ability.AnchorLock','Vehicle.CurrentStress']
    # Compare dynamics at a matching RMS, limited to safe peak, then audition
    # actual new distinct context events. Old/new pairs separated by silence.
    def match(x):return x*min(.072/(np.sqrt(np.mean(x*x))+1e-12),.67/(np.max(np.abs(x))+1e-12))
    clips=[];timeline=[];cursor=0
    for k in chosen:
        old=args.old/(k.replace('.','_')+'.wav') if args.old else None
        variants=[]
        if old and old.exists():
            with wave.open(str(old),'rb') as f:y=np.frombuffer(f.readframes(f.getnframes()),dtype='<i2').astype(float)/32767
            variants.append(('OLD',match(y)))
        variants.append(('NEW',match(waves[k])))
        for which,x in variants:
            timeline.append({'Cue':k,'Take':which,'StartSeconds':round(cursor/SR,3),'Duration':round(len(x)/SR,3),'Purpose':metadata[k]['Purpose']})
            gap=np.zeros(round((.18 if which=='OLD' else .32)*SR));clips.extend([x,gap]);cursor+=len(x)+len(gap)
    pcm(out/'Mechanical_AB_Audition.wav',np.concatenate(clips));(out/'Mechanical_AB_Timeline.json').write_text(json.dumps(timeline,indent=2)+'\n')
    print('Mechanics/Capture redesign',len(C),'distinct cues,',round(cursor/SR,3),'s A/B audition; isolated only')

if __name__=='__main__':main()
