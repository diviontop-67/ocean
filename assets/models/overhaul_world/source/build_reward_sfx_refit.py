"""Original tactile reward/UI sound design for Tempest Tide V1.2.

No recordings, song phrases, musical sequences, or sample libraries. These are
short non-musical sound objects: machine detents, cushioned locks, ceramic and
brass, glass surfaces, coins and bubbles. Independent physically inspired modal
banks and deterministic noise create each object. Importing this module writes
nothing; build() returns the exact shared SFX generator contract (48 kHz mono).
The optional review command writes ONLY a specified review directory; it
never changes canonical game WAVs, manifest or source registry.
"""
from pathlib import Path
import argparse
import hashlib
import json
import math
import wave
import numpy as np

SR = 48_000
TAU = 2*math.pi


def time(d):
    return np.arange(round(d*SR), dtype=np.float64) / SR


def band(d, low, high, seed):
    """Seeded smooth band-limited stochastic contact texture."""
    n = len(time(d)); f = np.fft.rfftfreq(n, 1/SR)
    rng = np.random.default_rng(seed)
    z = np.log2(np.maximum(f,1)/math.sqrt(low*high))
    mag = np.exp(-.5*(z/(max(.11, math.log2(high/low)*.43)))**2)
    mag[0] = 0
    x = np.fft.irfft(mag*np.exp(1j*rng.uniform(0,TAU,len(f))), n)
    return x/max(np.std(x), 1e-9)


def ramp(t, attack=.002):
    return np.sin(np.pi*.5*np.clip(t/max(attack,.0002), 0,1))**2


def modes(d, specs, seed, attack=.0018):
    """Independent damped modal response. No equal-tempered note choices.

    Each (frequency, decay-seconds, amplitude) mode belongs to the same
    physical-ish object, with individually randomized but deterministic phase.
    """
    t = time(d); rng = np.random.default_rng(seed); x = 0*t
    for freq, decay, amp in specs:
        phase = rng.uniform(-.18,.18)
        x += amp*np.sin(TAU*freq*t+phase)*np.exp(-t/decay)
    return x*ramp(t, attack)


def contact(d, seed, low=700, high=5800, decay=.007, attack=.0007):
    t=time(d)
    return band(d,low,high,seed)*np.exp(-t/decay)*ramp(t,attack)


def swish(d, seed, lo, hi, direction=1, grain=.17):
    """Short brush or slide: non-tonal movement across two changing bands."""
    t=time(d); u=t/max(d,1/SR)
    pan=u if direction>0 else 1-u
    shape=np.sin(np.pi*np.clip(u,0,1))**1.5
    # Fine mechanical texture and irregular bristle flutter, never a beat.
    flutter=1+grain*(.62*np.sin(TAU*(33*t+13*t*t))+.38*np.sin(TAU*74*t+.37))
    a=band(d,lo,hi*.62,seed); b=band(d,lo*1.65,hi,seed+1)
    return ((1-pan)*a+pan*b)*shape*flutter


def piston(d, seed):
    t=time(d); u=t/d
    # Non-periodic release/pressure foley; dense mid-range and no sine sweep.
    pressure=band(d,92,600,seed)*(.52+.48*np.sin(np.pi*u))
    valve=band(d,540,2800,seed+1)*.19*(1-u)**.7
    uneven=.82+.13*np.sin(TAU*(16*t+31*t*t))+.05*np.sin(TAU*47*t)
    return (pressure+valve)*np.sin(np.pi*u)**.8*uneven


def coin(d, seed, kind):
    # Three different disc diameters/materials. Inharmonic bending modes,
    # plus dry metal edge impact and short unpitched micro-contact.
    banks=((701,1163,2111,3277,4820,7193),(882,1441,2549,3817,5641,7953),(543,934,1736,2923,4189,6659))
    f=banks[kind%3]
    specs=[(v, .073/(1+i*.38), a) for i,(v,a) in enumerate(zip(f,(.37,.70,.48,.31,.23,.11)))]
    return modes(d,specs,seed,.0008)+.32*contact(d,seed+91,1500,9800,.0033)


def bubble(d, freq, seed, strength=1):
    # Pressure transient from one spherical bubble, with modest upward glide
    # as radius changes. Never used as a generic UI synthesizer beep.
    t=time(d); u=t/d
    f=freq*(1+.18*u)
    p=TAU*np.cumsum(f)/SR
    x=(np.sin(p)+.055*np.sin(p*2.07+.31))*np.exp(-t/(d*.20))
    return strength*(x*ramp(t,.0024)+.10*contact(d,seed,900,4100,.011))


def wood(d, seed, light=False):
    if light:
        spec=[(231,.027,.45),(463,.019,.27),(1021,.011,.15),(2413,.008,.1)]
    else:
        spec=[(122,.054,.68),(273,.039,.47),(611,.024,.24),(1477,.015,.16)]
    return modes(d,spec,seed)+.26*contact(d,seed+3,380,2600,.014)


def seal(d, seed, heavy=False):
    # Soft enclosing lock: all modes strike together, no success jingle.
    spec=([(106,.067,.8),(223,.050,.6),(489,.032,.32),(1097,.018,.13)] if heavy else
          [(193,.038,.69),(431,.032,.43),(977,.018,.26),(2161,.011,.12)])
    return modes(d,spec,seed)+.30*contact(d,seed+9,450,3400,.013)


def glass(d, seed, kind):
    # Inharmonic resonant glass/shell material, one simultaneous bloom.
    # Frequencies are chosen as irregular modal resonances, not a scale/chord.
    if kind=='shell':
        spec=[(286,.23,.59),(731,.17,.33),(1199,.28,.33),(1831,.19,.25),(2909,.13,.16),(4283,.08,.11)]
    elif kind=='tank':
        spec=[(469,.21,.29),(1013,.30,.55),(1703,.27,.37),(2701,.17,.24),(3983,.12,.17),(5861,.065,.10)]
    else:
        spec=[(338,.16,.39),(827,.19,.46),(1379,.17,.34),(2483,.10,.20),(3599,.08,.14),(5303,.05,.08)]
    return modes(d,spec,seed,.010 if kind=='shell' else .004)+.13*contact(d,seed+9,950,6300,.018,.003)


def mix(d, layers):
    x=np.zeros(len(time(d)))
    for offset,waveform,gain in layers:
        start=round(offset*SR); n=min(len(x)-start,len(waveform))
        if n>0:x[start:start+n]+=gain*waveform[:n]
    return x


def finish(x, level):
    """Master with common calibrated peak, transient-safe soft headroom.

    Matches the production shared finalizer's DC/fade/peak/RMS contract.
    """
    x=np.asarray(x,dtype=np.float64).copy()
    # Preserve the material's attack. Treat front and tail asymmetrically:
    # 1.2ms edge guard, 14ms tail guard, so a short ceramic click does
    # not accidentally become a thin resonant beep.
    n=min(round(.0012*SR),len(x)//4); tail=min(round(.014*SR),len(x)//4)
    x[:n]*=np.sin(np.linspace(0,np.pi*.5,n))**2
    x[-tail:]*=np.sin(np.linspace(np.pi*.5,0,tail))**2
    x-=np.mean(x)
    x*=10**(level/20)/max(np.max(np.abs(x)),1e-9)
    rms=np.sqrt(np.mean(x*x))
    if rms>.16:x*=.16/rms
    x[0]=x[-1]=0
    return x


def build():
    c={}
    def add(k,x,peak,purpose):
        c[k]=(np.asarray(x,dtype=np.float64),False,peak,purpose)
    # Navigation hierarchy: cloth slide, padded stop, tiny ceramic notch.
    # UI Select has no pitch glide and ends well before a second keypress.
    add('UI.PanelOpen',mix(.205,[(0,swish(.137,110,330,3450,1,.12),.48),
        (.008,wood(.09,112,True),.31),(.118,seal(.087,113),.43)]),-14.5,
        'Light cabinet-like slide resolves into one cushioned opening stop; explicit modal open only.')
    add('UI.PanelClose',mix(.152,[(0,swish(.101,210,170,1920,-1,.09),.30),
        (.068,seal(.083,212,True),.65),(.070,wood(.061,213,True),.30),(.093,contact(.046,214,520,2400,.009),.23)]),-15,
        'Lower softer padded stop after short closing motion; explicit close only, not another opening.')
    # Broadband ceramic strike and a smaller asymmetric mechanical rebound.
    # Short resonant material, no sustained oscillator/notification pitch.
    detent=modes(.061,[(986,.0038,.24),(2437,.0034,.38),(4681,.0027,.18)],310,.00045)
    add('UI.Select',mix(.068,[(.0015,detent,.60),(.001,contact(.06,311,1200,6300,.0038,.00045),.54),(.010,contact(.039,312,530,3150,.0045,.0005),.19)]),-15.3,
        'Single dry ceramic detent, almost no tail; actual changed slot/tab/navigation selection, safe to repeat.')
    # Two closures refuse to seat. Duller material and irregular timing signal
    # a rejected action without alarm bleeps, punitive harshness or score cue.
    add('UI.Error',mix(.279,[(0,wood(.095,410,True),.37),(.073,seal(.093,411,True),.46),
        (.078,wood(.097,414,True),.34),(.083,contact(.105,412,390,2300,.028),.48),(.164,wood(.104,413),.24)]),-11.6,
        'Two uneven muted blocked-latch impacts and a brief dry drag, terminal validated rejection only.')
    add('UI.Confirm',mix(.341,[(0,seal(.122,510),.72),(.029,wood(.09,512,True),.23),
        (.095,glass(.24,514,'stamp'),.35)]),-11.8,
        'Solid positive seat/lock followed by subtle single-object resonance; durable non-coin commit only.')
    # Metal money sounds like real discs landing, not generic rising tones.
    add('Aquarium.CoinCollect',mix(.66,[(0,wood(.18,615,True),.27),
        (.014,coin(.23,610,2),.66),(.058,coin(.25,611,1),.52),(.092,coin(.21,612,0),.75),
        (.157,coin(.20,613,2),.43),(.212,coin(.27,614,1),.52),
        (.295,coin(.29,616,0),.34),(.337,swish(.25,618,650,4200,-1),.14),
        (.395,seal(.15,619),.32)]),-9.2,
        'Asymmetric tumbling brass discs into a soft tray with last drawer seat; confirmed positive Coin receipt.')
    # Building is physical. Several load-bearing chunks and two lock stages,
    # with a weighty mechanical rise, instead of a coin-like flourish.
    ratchet=[(.16+j*.063,wood(.074,710+j,True),.35+.05*(j%2)) for j in range(4)]
    add('Aquarium.RoomUnlock',mix(1.10,[(0,piston(.42,701),.43),(.076,wood(.22,703),.51)]+ratchet+[
        (.449,seal(.25,718,True),.94),(.485,piston(.35,721),.22),(.708,glass(.37,723,'stamp'),.27)]),-8.7,
        'Rising construction mechanism, asymmetric wood assembly, heavy structural latch, brief completion resonance.')
    # Treat and visitors are low-priority physical aquarium interactions,
    # not additional currency or success pings.
    add('Aquarium.Treat',mix(.40,[(0,contact(.10,810,950,3300,.023),.16),(.029,bubble(.125,312,812),.55),
        (.096,bubble(.095,461,813),.31),(.154,bubble(.16,251,814),.40),
        (.040,swish(.24,816,240,1900,1),.17)]),-16.7,
        'Small pellet-water contacts and three unsynchronized air bubbles; actual local feeding interaction.')
    add('Aquarium.VisitorReact',mix(.33,[(0,swish(.20,910,380,2200,1,.07),.29),
        (.022,wood(.095,912,True),.17),(.127,contact(.16,914,620,1900,.034),.18)]),-21,
        'Tiny quiet fabric/footstep/gentle turn accent from visible visitor, non-vocal and never a reward.')
    # Discovery is rare: broad soft bloom, dense shell resonance, tiny
    # widely spread shimmer fragments. It may accompany a successful clamp
    # but must not compete with the physical capture sound in the same band.
    add('Reward.Discovery',mix(1.23,[(0,piston(.39,1001),.16),(.034,swish(.49,1002,200,3700,1,.09),.32),
        (.206,glass(.95,1004,'shell'),.78),(.227,swish(.57,1006,1450,6100,1,.07),.10),
        (.298,bubble(.16,386,1008),.13),(.383,bubble(.13,539,1009),.09),
        (.432,contact(.47,1010,2300,7600,.15,.013),.16),(.315,swish(.38,1013,750,4400,-1,.04),.11)]),-8.8,
        'Underwater shell-opening discovery bloom with broad inharmonic resonance and distant glints; first factual discovery only.')
    # Rare exhibition is placement into a glass habitat, not rediscovery.
    add('Aquarium.RareExhibit',mix(.82,[(0,swish(.30,1101,340,2200,-1,.09),.31),
        (.026,bubble(.14,238,1103),.23),(.158,glass(.65,1104,'tank'),.72),
        (.177,contact(.26,1105,1700,7100,.05,.003),.13),(.207,bubble(.16,675,1106),.16),
        (.316,swish(.41,1109,1100,4400,1,.06),.11)]),-10.8,
        'Submerged placement splash opens a bright glass tank resonance, shorter and lighter than first discovery.')
    # Accreditation is a high-importance official stamp and engraved plate;
    # lower dense transient distinct from rare fish and jingling currency.
    add('Aquarium.Accreditation',mix(1.15,[(0,swish(.24,1201,390,2100,1,.08),.16),
        (.114,wood(.21,1202),.61),(.127,seal(.30,1203,True),.86),
        (.171,contact(.16,1205,670,3600,.027),.21),(.263,glass(.86,1206,'stamp'),.57),
        (.280,swish(.52,1208,1400,5850,1,.06),.07),(.547,contact(.36,1210,1800,5100,.11,.009),.10)]),-8.8,
        'Heavy official seal stamps, engraved plate settles and rings once; actual paid prestige rank only.')
    return c

# Actual directional review at identical game gains. These are the current
# runtime callsite gains (Sfx master .8, WorldAudio one-shot .34).
GAINS={'UI.PanelOpen':.55,'UI.PanelClose':.55,'UI.Select':.48,'UI.Error':.56,'UI.Confirm':.54,
       'Reward.Discovery':.65,'Aquarium.CoinCollect':.80,'Aquarium.RoomUnlock':.78,
       'Aquarium.Treat':.60,'Aquarium.VisitorReact':.50,'Aquarium.RareExhibit':.63,'Aquarium.Accreditation':.78}


def read_wav(p):
    with wave.open(str(p),'rb') as w:
        assert (w.getnchannels(),w.getsampwidth(),w.getframerate())==(1,2,SR),p
        return np.frombuffer(w.readframes(w.getnframes()),dtype='<i2').astype(np.float64)/32767


def write_wav(p,x):
    assert np.max(np.abs(x))<1,p
    q=np.rint(x*32767).astype('<i2')
    with wave.open(str(p),'wb') as out:
        out.setnchannels(1);out.setsampwidth(2);out.setframerate(SR);out.writeframes(q.tobytes())


def playback(x, key):
    # Match actual RareExhibit callsite's .90 PlaybackSpeed, preserving
    # identical A/B treatment; source WAV itself stays at its own rate.
    speed=.90 if key=='Aquarium.RareExhibit' else 1.0
    if speed==1:return x
    return np.interp(np.arange(0,len(x),speed),np.arange(len(x)),x)

def db(v):return 20*np.log10(max(float(v),1e-9))
def stats(x):
    f=np.fft.rfftfreq(len(x),1/SR); p=np.abs(np.fft.rfft(x*np.hanning(len(x))))**2
    centroid=float(np.sum(f*p)/max(1e-9,np.sum(p)));energy=np.cumsum(x*x);dur=len(x)/SR
    ranges=[(70,250),(250,800),(800,2500),(2500,6500),(6500,12000)]
    return {'Duration':round(dur,3),'PeakDbFS':round(db(np.max(np.abs(x))),2),
        'RmsDbFS':round(db(np.sqrt(np.mean(x*x))),2),'CentroidHz':round(centroid),
        'EnergyDuration90Ms':round((np.searchsorted(energy,energy[-1]*.95)-np.searchsorted(energy,energy[-1]*.05))*1000/SR),
        'BandEnergyPercent':[round(float(np.sum(p[(f>=lo)&(f<hi)]))/max(1e-9,np.sum(p))*100,1) for lo,hi in ranges]}


def review(out):
    out=Path(out).resolve(); canonical=Path(__file__).resolve().parent.parent/'audio'
    if out==canonical or canonical in out.parents:raise ValueError('Review directory must not overwrite canonical audio')
    out.mkdir(parents=True,exist_ok=True)
    cues=build(); assert set(cues)==set(GAINS)
    originals={}; mastered={}; report={}; mix_master=10**(8/20) # common monitor boost, same A/B gain; not runtime
    seq=[]; cursor=0; timeline=[]; gap=np.zeros(round(.25*SR)); pair_gap=np.zeros(round(.43*SR))
    for key,(raw,loop,peak,purpose) in cues.items():
        filename=key.replace('.','_')+'.wav'; old=read_wav(canonical/filename); new=finish(raw,peak)
        assert not loop and new[0]==new[-1]==0 and np.isfinite(new).all()
        write_wav(out/filename,new); new=read_wav(out/filename); originals[key]=old;mastered[key]=new
        report[key]={'Purpose':purpose,'Previous':stats(old),'Refit':stats(new),'SHA256':hashlib.sha256((out/filename).read_bytes()).hexdigest()}
        play_gain=.34*.8*GAINS[key]*mix_master
        for tag,z in [('Previous',old),('Refit',new)]:
            z=playback(z,key)
            timeline.append({'Cue':key,'Version':tag,'StartSeconds':round(cursor/SR,3),'LengthSeconds':round(len(z)/SR,3),'CommonPlaybackGain':round(play_gain,5)})
            seq.extend([z*play_gain,gap]);cursor+=len(z)+len(gap)
        seq.append(pair_gap);cursor+=len(pair_gap)
    audition=np.concatenate(seq);write_wav(out/'Reward_UI_AB.wav',audition)
    (out/'Reward_UI_AB_timeline.json').write_text(json.dumps({'MonitorBoostDb':8,'SfxVolume':.8,'CueOrder':'Previous then refit; identical playback gain per cue','Segments':timeline},indent=2)+'\n')
    # Actual server/UI routes, composed with canonical harbor/underwater bed
    # and accepted capture mechanical source; this is a context audition, not
    # a running Studio capture. No music (old or new) is layered.
    scenario=[(.40,'UI.PanelOpen'),(.78,'UI.Select'),(1.06,'UI.Select'),(1.33,'UI.Select'),(1.70,'UI.Error'),
              (2.28,'UI.Confirm'),(2.79,'UI.PanelClose'),(3.28,'Aquarium.Treat'),(3.68,'Aquarium.VisitorReact'),
              (4.41,'Aquarium.CoinCollect'),(5.34,'Aquarium.RareExhibit'),(6.54,'Aquarium.RoomUnlock'),
              (8.14,'Aquarium.Accreditation'),(10.46,'Capture.Secure'),(10.48,'Reward.Discovery')]
    context=[]; scenario_log=[]
    for tag,wavs in [('Previous',originals),('Refit',mastered)]:
        x=np.zeros(round(12.5*SR)); ambient=read_wav(canonical/'Ambience_Aquarium.wav'); water=read_wav(canonical/'Ambience_Freshwater.wav')
        def loop(q,length):return np.resize(q,length)
        n=len(x); a=loop(ambient,n); w=loop(water,n); t=np.arange(n)/SR; blend=np.clip((t-9.6)/.7,0,1)
        x=.16*.7*(a*(1-blend)+w*blend)
        for at,k in scenario:
            y=read_wav(canonical/'Capture_Secure.wav') if k=='Capture.Secure' else wavs[k]
            gain=.34*.8*(.90 if k=='Capture.Secure' else GAINS[k]); start=round(at*SR)
            y=playback(y,k); x[start:start+len(y)]+=gain*y
        x*=np.minimum(1,t/.10)*np.minimum(1,(12.5-t)/.16)
        peak=float(np.max(abs(x))); mixed=x*mix_master
        assert peak<.45 and np.max(abs(mixed))<.85
        write_wav(out/f'Reward_UI_context_{tag}.wav',mixed); context.extend([mixed,np.zeros(SR)])
        scenario_log.append({'Version':tag,'PeakRuntimeDbFS':round(db(peak),2),'PeakMonitorDbFS':round(db(np.max(abs(mixed))),2),'LengthSeconds':12.5})
    write_wav(out/'Reward_UI_context_AB.wav',np.concatenate(context))
    assert len({v['SHA256'] for v in report.values()})==len(report)
    (out/'Reward_UI_metrics.json').write_text(json.dumps({'Cues':report,'Context':scenario_log,'Events':scenario},indent=2)+'\n')
    print('Refit review:',len(cues),'original cues;',round(len(audition)/SR,3),'s sequential A/B;',len(context)//2,'context versions;',out)

if __name__=='__main__':
    p=argparse.ArgumentParser();p.add_argument('--review-dir',required=True);args=p.parse_args();review(args.review_dir)
