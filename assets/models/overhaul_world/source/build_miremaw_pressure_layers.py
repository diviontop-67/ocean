"""Original procedural nonmusic body-water pressure layers for selected Miremaw sound.
Derived from independent stochastic short-pressure synthesis, no external samples.
These are only supporting layers, not standalone selectable SFX or alternate drafts.
"""
import numpy as np
from scipy import signal
from build_creature_vocals import SR,grid,curve,shape,bandnoise,lowpass,highpass

def peaknorm(x):return x/(np.max(np.abs(x))+1e-12)

def add_at(x,y,t,g=1):
    i=round(t*SR);n=min(len(y),len(x)-i)
    if n>0:x[i:i+n]+=g*y[:n]

def smooth_gate(t,d,attack,release):
    # Independent damped pulse onset, no audible discontinuity.
    return (1-np.exp(-np.maximum(t,0)/attack))*np.clip((d-t)/release,0,1)**1.4

def pressure_response(d,seed,scale=1.,force=1.,tone=1.,texture=.18):
    """An asymmetric forced pressure twitch rather than a periodically
    generated oscillator. Each pulse has separate shape/relaxation, irregular
    low modes and short stochastic tissue/water texture. Low-Q response is
    deliberately damped rather than a resonating electronic sine tone.
    """
    r=np.random.default_rng(seed);t=grid(d)
    # Force is a biphasic compression/relaxation with independent widths.
    # Variation in force, relaxation, and geometry makes every pulse different.
    w=float(r.uniform(.0038,.0085))*scale
    w2=w*float(r.uniform(2.0,3.8)); onset=float(r.uniform(.004,.009))*scale
    c=np.exp(-.5*((t-onset-w)/w)**2)
    rec=np.exp(-.5*((t-onset-w*2.25-w2*.62)/w2)**2)
    pulse=c-rec*w/w2*float(r.uniform(.82,1.1))
    wobble=np.exp(-.5*((t-onset-w*2.75)/max(.002,w*.55))**2)*float(r.uniform(-.21,.30))
    drive=pulse+wobble
    # Forced response in several broad coupled body cavities, not harmonic
    # partials. Mode frequencies and Q vary each muscle twitch; decays are short.
    centers=np.array([50,115,210,355,625],float)*tone*r.uniform(.80,1.23,5)
    qs=np.array([2.3,1.9,1.65,1.35,1.08])*r.uniform(.70,1.28,5)
    relative=np.array([.95,.75,.60,.38,.18])*r.uniform(.76,1.22,5)
    out=np.zeros_like(t)
    for f,q,g in zip(centers,qs,relative):
        b,a=signal.iirpeak(f,q,fs=SR)
        branch=signal.lfilter(b,a,drive)
        out+=g*peaknorm(branch)
    # The faint brief broadband ripples are water/tissue deformation, not
    # land-animal breath, throat rasp, metallic clicks or air hiss.
    grain=bandnoise(d,105*tone,820*tone,seed+10077)
    g_env=np.exp(-t/(float(r.uniform(.019,.041))*scale))*(1-np.exp(-t/max(.0018,w*.43)))
    out+=texture*peaknorm(grain*g_env)
    out+=.12*peaknorm(lowpass(drive,600))
    # Non-periodic forced decay, ensuring no long ringing tail.
    g=np.exp(-t/(float(r.uniform(.055,.118))*scale))*smooth_gate(t,d,.0028,min(d*.34,.044))
    out=highpass(out*g,19)
    # Smaller independently forced tissue/plate relaxation occurs inside the
    # same animal pulse: fast but heavily damped, broadband 180-850 Hz. This
    # provides mobile-speaker presence without a synthetic sustained pitch,
    # and remains subordinate to the body pressure on full-range playback.
    ow=float(r.uniform(.0014,.0028))*scale;od=onset+float(r.uniform(.003,.013))*scale
    m=np.exp(-.5*((t-od)/ow)**2)-.68*np.exp(-.5*((t-od-ow*2.1)/(ow*1.65))**2)
    detail=np.zeros_like(t)
    for hz,weight in [(220,.8),(385,.73),(585,.42),(870,.15)]:
        f=hz*max(.72,tone)*float(r.uniform(.76,1.28));b,a=signal.iirpeak(f,float(r.uniform(1.0,2.0)),fs=SR)
        detail+=weight*peaknorm(signal.lfilter(b,a,m))
    detail*=np.exp(-t/(.037*scale))*smooth_gate(t,d,.0018,min(.035,d*.25))
    chest=lowpass(out,138);audible=highpass(lowpass(out*.52+detail*.69,1250),170)
    def rr(v):return v/(np.sqrt(np.mean(v*v))+1e-9)
    # Actual biological dominant low frequency retained, with controlled
    # harmonics/transients elevated solely for in-game translation to phones.
    presence=.62 if tone>=.8 else .48
    return peaknorm(.80*rr(chest)+presence*rr(audible))*force

def contraction_burst(d,seed,start,stop,rate_start,rate_end,level,body,texture,mode='roll'):
    """Seeded nonuniform twitch train. Pulse interval CV is substantial,
    and local gaps/repeated sub-bursts break electronic regularity. There is
    no running oscillator or fundamental pitch sweep. Overlapping pulses
    produce a continuous fish-like rumble with real microstructure.
    """
    rng=np.random.default_rng(seed);x=np.zeros_like(grid(d));ages=[];t=start;i=0
    while t<stop:
        u=(t-start)/max(.01,stop-start)
        # Asymmetric force envelope; individual strokes and interval irregularity.
        env=np.interp(u,[0,.10,.34,.55,.70,.85,1],[.29,.54,.94,1,.76,.47,.12])
        amp=level*env*float(rng.uniform(.34,1.15))
        if i%5==1:amp*=float(rng.uniform(1.05,1.38))
        tone=body*float(rng.uniform(.81,1.19));dur=float(rng.uniform(.085,.175))
        add_at(x, pressure_response(dur,int(rng.integers(1,2**30)),scale=float(rng.uniform(.67,1.17)),force=1,tone=tone,texture=texture),t,amp)
        ages.append((t,amp,tone))
        rate=rate_start+(rate_end-rate_start)*u
        # CV ~.30-.55 under natural tension; occasional muscle relaxation gap.
        dt=float(np.clip(rng.lognormal(mean=-.07,sigma=.46),.48,1.87))/max(rate,1)
        if rng.random()<.09:dt+=float(rng.uniform(.026,.065))
        t+=dt;i+=1
    return x,ages

def water_pressure(d,seed,env,amount):
    t=grid(d)
    pressure=.73*bandnoise(d,24,130,seed)+.27*bandnoise(d,145,560,seed+11)
    # Micro-variation as water is displaced; intentionally quiet under the fish
    # body pressure. No continuous airy hiss, no pitch or tonal sweeps.
    return amount*pressure*curve(t,env)*shape(t,.055,.24)

def diffuse_underwater(x,seed,distant=False):
    rng=np.random.default_rng(seed);y=x.copy()
    # Reflections lose upper band, irregular delay/spread, never a rhythmic echo.
    if distant:taps=[(.031,.19,820),(.067,.16,640),(.123,.13,530),(.188,.10,420),(.276,.085,330),(.393,.060,260),(.521,.042,210)]
    else:taps=[(.018,.12,1140),(.039,.10,910),(.074,.09,730),(.116,.064,575),(.174,.045,460),(.243,.03,350)]
    for dt,g,cut in taps:
        i=round((dt+float(rng.uniform(-.003,.003)))*SR)
        if 0<i<len(x):y[i:]+=g*lowpass(x[:-i],cut)
    return y

def translation_eq(x,mix):
    # Rebalance *actual generated* forced-response body signal for audible
    # consumer speakers. No added notes, oscillators, or synthesized vocal layer.
    body=lowpass(x,178);mid=highpass(lowpass(x,1500),205)
    def rr(v):return v/(np.sqrt(np.mean(v*v))+1e-9)
    return highpass(.86*rr(body)+mix*rr(mid),19)

def threat_call():
    # Three uneven body contractions that merge into a close, sustained
    # rolling threat. Brief separation of two phrases keeps the listener's
    # sense of a living huge fish rather than a uniform motor noise.
    d=2.10;t=grid(d);x=np.zeros_like(t);events=[]
    # Deliberately audible single broad booms at start, no build-up delay.
    for i,(at,amp,tone,dur) in enumerate([(.025,.66,.88,.19),(.18,.46,.92,.16),(.360,.90,.83,.23),(.785,.81,.87,.22),(1.125,.74,.86,.21),(1.44,.48,.80,.23)]):
        add_at(x,pressure_response(dur,9011+i,scale=1.23,force=1.,tone=tone,texture=.27),at,amp)
        events.append((at,amp,tone))
    a,ta=contraction_burst(d,9020,.21,.76,11.,26.,.65,1.01,.35)
    b,tb=contraction_burst(d,9030,.635,1.24,21.,34.,.74,1.01,.30)
    c,tc=contraction_burst(d,9040,1.18,1.59,19.,9.,.43,.93,.27)
    x+=a+b+c;events+=ta+tb+tc
    # Thin broad low rattle synchronized with body, the high component is
    # deliberately short and damped; no mammal breath and no strident growl.
    wet=water_pressure(d,9052,[(0,0),(.08,.14),(.18,.44),(.36,.75),(.50,1),(.71,.51),(.82,.10),(1,0)],.12)
    x+=wet
    x=np.tanh(x*.71) # gentle compression of overcrowded pressure events
    x=diffuse_underwater(x,9058,False)
    # No long lead-in or lingering warning after the real 2 s active time.
    x*=curve(t,[(0,0),(.027,.94),(.09,1),(.72,1),(.79,.82),(.85,.28),(.91,.025),(1,0)])*shape(t,.024,.24)
    return translation_eq(highpass(lowpass(x,2950),19),.64),events

def distant_call():
    # A distant imposing fish presence is recognizably related biologically,
    # but the body warning is not copied/pitched down. Two loose large-pulse
    # groups, lower transfer bandwidth and spacious irregular propagation.
    d=2.65;t=grid(d);x=np.zeros_like(t);events=[]
    for i,(at,amp,tone,dur) in enumerate([(.065,.60,.67,.30),(.315,.81,.65,.29),(.96,.45,.63,.24),(1.29,.74,.69,.30),(1.58,.67,.65,.29),(1.88,.41,.60,.27)]):
        add_at(x,pressure_response(dur,9100+i,scale=1.62,tone=tone,texture=.17),at,amp);events.append((at,amp,tone))
    a,ta=contraction_burst(d,9110,.24,.69,8,12,.42,.75,.19)
    b,tb=contraction_burst(d,9120,1.23,1.86,12,9,.40,.71,.16)
    x+=a+b;events+=ta+tb
    x+=water_pressure(d,9130,[(0,0),(.14,.26),(.28,.75),(.40,.37),(.55,.12),(.64,.52),(.73,.74),(.86,.32),(1,0)],.12)
    # Distant waterborne call loses sharp edges; mid response remains to be
    # perceptible on consumer speakers without pretending to reproduce real SPL.
    x=lowpass(x,1450);x=np.tanh(x*.83);x=diffuse_underwater(x,9138,True)
    x*=shape(t,.05,.41)
    return translation_eq(highpass(x,19),.47),events
