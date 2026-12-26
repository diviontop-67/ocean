"""Selected final Miremaw warning and distant cue; approved whale direction.
Original processed NOAA-only U.S. federal public-domain natural whale vocalizations
(17 USC §105); no human music, no third-party recording credit, no NOAA endorsement.
Actual raw data and exact credits in audio_sources/noaa_whale/PROVENANCE.json.
Source credit document https://www.fisheries.noaa.gov/s3/2023-06/SoundsPageCitations-2023-0.pdf pp4,7.
The user-liked authentic A voice is preserved, with a stronger earlier bellow.
Import is pure. build() needs local verified raw source MP3s and ffmpeg.
"""
from pathlib import Path
from fractions import Fraction
import hashlib,subprocess
import numpy as np
from scipy import signal
from build_creature_vocals import SR,grid,curve,shape,lowpass,highpass,preview_quantize
from build_miremaw_pressure_layers import threat_call,distant_call,pressure_response

SOURCE={'Humpback': {'File': 'Meno-song-NOAA-PAGroup-13-humpback-clip.mp3', 'SHA256': '054cae822fbd96792aecf9cf1f198748c4bad3b7292290ac96b53bfdba5c6693', 'Title': 'Humpback Whale (Megaptera novaeangliae)', 'CreditPDFPage': 4, 'URL': 'https://www.fisheries.noaa.gov/s3/2023-04/Meno-song-NOAA-PAGroup-13-humpback-clip.mp3', 'Credit': 'Courtesy: National Oceanic and Atmospheric Administration. NOAA Fisheries, Northeast Fisheries Science Center, Passive Acoustics Branch. 2023. Humpback Whale (Megaptera novaeangliae).', 'Rights': 'US federal government work, exact NOAA-only recording credit; no nonfederal recording co-credit.'}, 'RightWhaleMoans': {'File': 'Eugl-multisound-NOAA-PAGroup-01-right-whale-clip.mp3', 'SHA256': 'df810729632f7e99ed69dab10370586e0af424f4424283de7a4a7d0d93d4f42c', 'Title': 'North Atlantic Right Whale 2 (Eubalaena glacialis)', 'CreditPDFPage': 7, 'URL': 'https://www.fisheries.noaa.gov/s3/2023-04/Eugl-multisound-NOAA-PAGroup-01-right-whale-clip.mp3', 'Credit': 'Courtesy: National Oceanic and Atmospheric Administration. NOAA Fisheries, Northeast Fisheries Science Center, Passive Acoustics Branch. 2023. North Atlantic Right Whale 2 (Eubalaena glacialis).', 'Rights': 'US federal government work, exact NOAA-only recording credit; no nonfederal recording co-credit.'}}
EDITS={'Distant': [{'Source': 'Humpback', 'Start': 43.81, 'End': 45.2, 'Speed': 0.78, 'At': 0.06, 'Role': 'natural deep whale moan, dark distant environment'}]}
REFINED_EDITS=[{'Source': 'Humpback', 'Start': 38.94, 'End': 40.015, 'Speed': 0.79, 'At': 0.012, 'Role': 'same A real individual humpback call, already-assertive sustained body arrives earlier; slight natural pitch reduction'}, {'Source': 'RightWhaleMoans', 'Start': 2.66, 'End': 3.99, 'Speed': 0.95, 'At': 0.028, 'Role': 'same A real low right whale moan strengthened slightly, no impulsive sounds'}]

def load(src,which):
    q=SOURCE[which];p=Path(src)/q['File'];assert p.is_file() and hashlib.sha256(p.read_bytes()).hexdigest()==q['SHA256'],q['File']
    raw=subprocess.check_output(['ffmpeg','-v','error','-i',str(p),'-ac','1','-ar',str(SR),'-f','f32le','-']);x=np.frombuffer(raw,dtype='<f4').astype(float);assert len(x)>SR and np.isfinite(x).all();return x

def peaknorm(x):return x/(np.max(abs(x))+1e-10)

def rms(x):return float(np.sqrt(np.mean(x*x)))

def rms_match(x,target):return x*rms(target)/(rms(x)+1e-10)

def excerpt(raw,s,lo,hi):
    x=raw[round(s['Start']*SR):round(s['End']*SR)].copy();assert len(x)>1000
    z=Fraction(1/s['Speed']).limit_denominator(4000);x=signal.resample_poly(x,z.numerator,z.denominator)
    x=signal.sosfiltfilt(signal.butter(2,[lo,hi],'bandpass',fs=SR,output='sos'),x)
    f=min(round(.014*SR),len(x)//5);g=min(round(.07*SR),len(x)//4)
    x[:f]*=np.sin(np.linspace(0,np.pi/2,f))**2;x[-g:]*=np.cos(np.linspace(0,np.pi/2,g))**2
    return peaknorm(x)

def place(d,x,at):
    z=np.zeros_like(grid(d));i=round(at*SR);n=min(len(x),len(z)-i);z[i:i+n]=x[:n];return z

def vocal_level(x,amount=.26):
    # Moderate compression and attack audibility without flattening natural
    # animal changes. Dynamics are derived from the real recording, no new
    # oscillator or synthesized imitation. Natural pitches are kept intact.
    env=np.sqrt(np.maximum(1e-14,signal.sosfiltfilt(signal.butter(2,24,'lowpass',fs=SR,output='sos'),x*x)))
    ref=np.percentile(env[env>np.max(env)*.10],69) if np.any(env>np.max(env)*.10) else .01
    gain=np.clip((ref/np.maximum(env,ref*.16))**amount,.74,1.48)
    return x*gain

def wet_bellow(x,seed,distant=False):
    # Additional water movement is deliberately minor. The decisive sound is
    # the actual whale call, not land growls or a synthetic electronic sweep.
    taps=([(.042,.12,1900),(.087,.11,1510),(.143,.10,1190),(.216,.07,820),(.318,.035,610)] if not distant else
          [(.046,.17,1350),(.102,.17,1020),(.185,.14,825),(.274,.10,650),(.388,.07,480),(.532,.035,380)])
    y=x.copy();rng=np.random.default_rng(seed)
    for sec,g,hz in taps:
        i=round((sec+rng.uniform(-.002,.002))*SR)
        y[i:]+=g*lowpass(x[:-i],hz)
    return y

def distant(raws):
    d=2.65;t=grid(d);s=EDITS['Distant'][0]
    x=place(d,excerpt(raws[s['Source']],s,24,1350),s['At']);x=vocal_level(x,.15)
    body,_=distant_call();x+=.09*rms_match(lowpass(body,400),x)
    x=wet_bellow(x,9333,True)*shape(t,.045,.33)
    return highpass(x,20)

def refined_warning(raws):
    d=2.10;t=grid(d);s0,s1=REFINED_EDITS
    main=place(d,excerpt(raws[s0['Source']],s0,35,2850),s0['At']);main=vocal_level(main,.34)
    lower=place(d,excerpt(raws[s1['Source']],s1,28,1500),s1['At']);lower=rms_match(lower,main)
    x=main+.40*lower
    body,_=threat_call();x+=.10*rms_match(lowpass(body,370),main)
    initial=place(d,pressure_response(.25,9707,scale=1.28,tone=.90,texture=.20),.006)
    x+=.10*rms_match(lowpass(initial,430),main)
    # Mild nonlinear weight on actual recorded voice, not a generated oscillator.
    x=np.tanh(peaknorm(x)*1.22)
    x=wet_bellow(x,9310,False)
    x*=curve(t,[(0,0),(.010,1),(.62,1),(.68,.96),(.75,.75),(.81,.36),(.87,.025),(.95,0),(1,0)])*shape(t,.012,.235)
    return highpass(np.tanh(peaknorm(x)*1.72),23)

def master(x,peak):return preview_quantize(x,peak)

def build():
    source_dir=Path(__file__).resolve().parent/'audio_sources'/'noaa_whale'
    raws={k:load(source_dir,k) for k in SOURCE}
    return {'Miremaw.TellWarning':(refined_warning(raws),False,-3.55,'User-liked real NOAA whale A bellow, refined assertive earlier attack body, deeper natural lower layer, slightly louder'),
            'Miremaw.DeepSignal':(distant(raws),False,-7.0,'Same user-auditioned natural low whale distant presence')}
