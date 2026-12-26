"""Original refit exact source/mechanical context acceptance (numeric, not perceived taste)."""
from pathlib import Path
import importlib.util
import numpy as np
from scipy.signal import welch

ROOT=Path(__file__).resolve().parents[1]
p=ROOT/'assets/models/overhaul_world/source/build_mechanics_sfx_refit.py'
spec=importlib.util.spec_from_file_location('mechanics_refit',p);m=importlib.util.module_from_spec(spec);spec.loader.exec_module(m)
A=m.build();B=m.build();N=0

def assert_(x,desc):
    global N
    N+=1
    assert x,desc

keys={'Sonar.Ping','Sonar.HeavySignal','Sonar.SpecialEcho','Capture.TargetConfirm','Capture.Servo','Capture.Grab','Capture.Secure','Capture.Perfect','Capture.Miss','Capture.WindowExpired','Ability.SteadyGrip','Ability.FlashSnap','Ability.WideSweep','Ability.AnchorLock','Vehicle.ShieldHit','Vehicle.ShieldRecharge','Vehicle.HullHit','Vehicle.CurrentStress','Vehicle.Crash','Miremaw.TetherStrain','Miremaw.TetherSnap','Control.Bubble','Control.Sonic','Control.PaddedTether','Control.Arc','Vehicle.DockLatch','Cargo.DockUnload','Cargo.Recovered','Cargo.Left'}
assert_(set(A)==keys==set(B),'exact purpose-driven catalogue, no motor hum or ordinary movement sounds')
Y={};S={}
for k,(raw,loop,peak,purpose) in A.items():
    assert_(not loop and raw.ndim==1 and np.isfinite(raw).all(),k+' finite one-shot')
    assert_(np.array_equal(raw,B[k][0]),k+' deterministic original DSP')
    x=m.normalize(raw,peak);Y[k]=x
    assert_(x[0]==0 and x[-1]==0 and abs(np.mean(x))<.00001,k+' fades and zero DC')
    assert_(.01<np.max(np.abs(x))<.75,k+' nonempty headroom')
    assert_(abs(20*np.log10(np.max(np.abs(x)))-peak)<.001,k+' measured headroom target')
    assert_(.05<=len(x)/m.SR<=3.0 and len(purpose)>35,k+' actual meaningful duration and purpose')
    f,ps=welch(x,fs=m.SR,nperseg=min(4096,len(x)));S[k]=(np.sum(f*ps)/np.sum(ps),np.sum(ps[(f>=200)&(f<=6500)])/np.sum(ps),np.sum(ps[(f>=1000)&(f<=6500)])/np.sum(ps))
assert_(len({A[k][3]for k in keys})==len(keys),'unique semantic descriptions')
assert_(len({Y[k].tobytes()for k in keys})==len(keys),'unique actual sound waveforms')
# Exact closing event has 3 separately timed material contact peaks, not a
# single held pure tone. Subtle foreground resonances are selected by action.
def rms_window(k,a,b):
    x=Y[k][round(a*m.SR):round(b*m.SR)];return np.sqrt(np.mean(x*x))
for a,b in ((.065,.115),(.185,.235),(.322,.372)):
    assert_(rms_window('Capture.Grab',a,b)>rms_window('Capture.Grab',.006,.035)*2.2,'three real individual contact transients')
assert_(len(Y['Vehicle.Crash'])>len(Y['Vehicle.HullHit'])*2,'actual zero-hull crash sustained structural progression')
assert_(len(Y['Cargo.DockUnload'])>len(Y['Vehicle.DockLatch']),'rolling multiple capsules longer than single coupler')
assert_(S['Capture.Perfect'][2]>S['Capture.Miss'][2]*2.5 and S['Capture.Perfect'][0]>S['Capture.Miss'][0],'bright perfect strike versus muted failure')
assert_(S['Vehicle.ShieldHit'][0]>S['Vehicle.HullHit'][0]*1.5,'protective ripple versus sheet-metal body')
assert_(S['Ability.FlashSnap'][0]>S['Ability.AnchorLock'][0]*1.5,'quick crisp activation versus heavy lock')
assert_(len(Y['Ability.WideSweep'])>len(Y['Ability.FlashSnap'])*2,'unfolding larger soft material versus instantaneous precision')
assert_(np.max(abs(Y['Vehicle.CurrentStress']))<np.max(abs(Y['Vehicle.HullHit']))*.4,'short gentle environmental stress cue, never crash-level')
for k in ('Capture.Grab','Capture.Secure','Capture.Perfect','Vehicle.HullHit','Vehicle.Crash','Vehicle.ShieldHit','Ability.SteadyGrip','Ability.FlashSnap','Ability.WideSweep','Ability.AnchorLock'):
    assert_(S[k][1]>.20,k+' actual useful phone-band energy, not solely deep bass')
print(f'PASS {N} deterministic material/cue checks; {len(keys)} distinct original non-musical one-shots; no engine/driving beds')
