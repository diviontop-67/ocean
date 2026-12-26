"""Selected reward/UI contact material DSP helpers. No alternate cue banks,
external samples or automatic asset installation. Exact original primitives
used by the selected seven pop cues."""
import math
import numpy as np
import build_reward_sfx_refit as base

SR=base.SR;TAU=2*math.pi
T=base.time;band=base.band;mix=base.mix;brush=base.swish

def convolve(x,h,length=None):
    n=len(x)+len(h)-1;k=1<<(n-1).bit_length()
    z=np.fft.irfft(np.fft.rfft(x,k)*np.fft.rfft(h,k),k)[:n]
    return z if length is None else z[:length]

def impact_force(d,seed,hardness=.5):
    """One compact, asymmetric collision force, then tiny surface roughness."""
    t=T(d);a=.00065+.001*(1-hardness);b=.0022+.005*(1-hardness)
    stop=(t/b).clip(0,1);pulse=(1-np.exp(-t/a))*np.exp(-t/max(a,b*.33))
    rough=band(d,600+900*hardness,3600+5000*hardness,seed)*np.exp(-t/(b*.56))
    v=(pulse+.13*rough)*np.sin(np.pi*.5*np.clip(t/.0003,0,1))**2
    return v/max(np.sum(abs(v)),1e-9)

def body(d,frequencies,decays,amplitudes,seed,hardness=.5,texture=.12):
    """Modal object impulse response excited by the same actual collision.

    Frequencies are intentionally inharmonic dimensional resonances, not notes.
    Spring/damping differs across the object modes. Short contact noise keeps
    collision audible at tiny speakers instead of artificial oscillator chirps.
    """
    t=T(d);rng=np.random.default_rng(seed);h=0*t
    for f,tau,a in zip(frequencies,decays,amplitudes):
        h+=a*np.sin(TAU*f*t+float(rng.uniform(-.05,.05)))*np.exp(-t/tau)
    v=convolve(impact_force(.016,seed+7,hardness),h,len(t))
    z=band(d,500+600*hardness,3600+3400*hardness,seed+8)*np.exp(-t/(.005+.009*(1-hardness)))
    z*=np.sin(np.pi*.5*np.clip(t/.0006,0,1))**2
    return v+texture*z

def coin(d,seed,scale=1,hardness=.9,decay=1):
    f=np.array([621,1073,1819,2631,3971,5363,7741,10259])*scale
    a=[.47,.68,.54,.45,.27,.16,.11,.065]
    q=np.array([.067,.084,.071,.038,.029,.019,.010,.006])*decay
    return body(d,f,q,a,seed,hardness,.25)

def strike(d,seed,timbre='oak'):
    if timbre=='tray':
        return body(d,[169,326,691,1133,2479],[.064,.048,.032,.019,.013],[.67,.57,.35,.22,.12],seed,.49,.23)
    if timbre=='stamp':
        return body(d,[112,231,475,883,1819,3247],[.079,.062,.042,.028,.016,.012],[.65,.61,.48,.32,.20,.15],seed,.45,.31)
    if timbre=='ceramic':
        return body(d,[873,1943,3299,5561,9011],[.016,.012,.007,.004,.0025],[.23,.49,.53,.40,.21],seed,.82,.43)
    if timbre=='hardstop':
        return body(d,[267,589,1297,2459,3803],[.047,.030,.019,.009,.006],[.57,.49,.28,.23,.13],seed,.62,.20)
    if timbre=='leather':
        return body(d,[181,343,727,1489,2711],[.038,.031,.022,.013,.008],[.58,.52,.31,.20,.11],seed,.27,.25)
    return body(d,[183,389,791,1531,2939],[.062,.051,.028,.018,.009],[.63,.47,.24,.13,.08],seed,.44,.19)

def glints(d,seed,count=12,lo=1800,hi=5400,decay=.11,weight=.2):
    """Irregular simultaneous surface microcontacts, a dense material sparkle.
    No arpeggio or ordered pitch. Frequency, offset and level uncorrelated.
    """
    rng=np.random.default_rng(seed);layers=[]
    for i in range(count):
        start=float(rng.uniform(0,d*.72));f=float(rng.uniform(lo,hi));dur=min(d-start,max(.05,decay*2.4))
        x=body(dur,[f,f*1.337,f*1.883],[decay*.57,decay*.37,decay*.18],[.30,.22,.13],seed+13*i,.85,.09)
        layers.append((start,x,weight*float(rng.uniform(.36,1.0))))
    return mix(d,layers)

def glass(d,seed,kind='crystal'):
    if kind=='crystal':
        f=[443,1031,1741,2767,3877,5297,7313];q=[.13,.29,.24,.17,.13,.082,.045];a=[.23,.55,.58,.33,.20,.14,.08]
    elif kind=='shell':
        f=[287,673,1289,2101,3361,4691,6491];q=[.18,.23,.29,.19,.13,.085,.052];a=[.44,.47,.52,.36,.20,.12,.08]
    else:
        f=[329,811,1463,2389,3491,4877,6829];q=[.19,.25,.22,.17,.105,.061,.031];a=[.54,.59,.46,.36,.20,.13,.065]
    return body(d,f,q,a,seed,.71,.15)

def diffuse(x,amount=.10):
    """Three tiny early reflections for depth, not reverb wash or music."""
    y=x.copy()
    for idx,(seconds,a) in enumerate(((.0063,.39),(.0131,.25),(.0247,.19),(.0329,.11))):
        n=round(seconds*SR)
        if n<len(x):y[n:]+=x[:-n]*amount*a*(-1 if idx==1 else 1)
    return y

def coin_cascade(d,seed,count,spacing,bright):
    rng=np.random.default_rng(seed);t=.018;lay=[]
    for n in range(count):
        scale=float(rng.uniform(.76,1.28));gain=float(rng.uniform(.52,1.0))
        lay.append((t,coin(min(.34,d-t),seed+41+n,scale,.95,bright),gain*(.83 if n>count-2 else 1)))
        if n<count-1:t+=float(spacing[n])+float(rng.uniform(-.004,.004))
    return mix(d,lay)
