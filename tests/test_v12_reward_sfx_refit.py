"""Actual deterministic nonmusic effect synthesis, physical material/mix tests.
No external recordings, playback API, publishing, or perceptual claims."""
from pathlib import Path
import importlib.util
import sys
import numpy as np

sys.dont_write_bytecode=True
ROOT=Path(__file__).resolve().parents[1]
SOURCE=ROOT/'assets/models/overhaul_world/source/build_reward_sfx_refit.py'
spec=importlib.util.spec_from_file_location('reward_sfx_refit',SOURCE)
g=importlib.util.module_from_spec(spec);spec.loader.exec_module(g)
checks=0
def check(ok,what):
    global checks
    checks+=1;assert ok,what

keys={'UI.PanelOpen','UI.PanelClose','UI.Select','UI.Error','UI.Confirm','Reward.Discovery',
  'Aquarium.CoinCollect','Aquarium.RoomUnlock','Aquarium.Treat','Aquarium.VisitorReact','Aquarium.RareExhibit','Aquarium.Accreditation'}
a=g.build();b=g.build();check(set(a)==keys and set(g.GAINS)==keys,'assigned sources complete');compiled={};measurements={}
for k in sorted(keys):
    raw,loop,peak,purpose=a[k]
    check(np.array_equal(raw,b[k][0]),k+' exact deterministic raw')
    check(raw.dtype==np.float64 and raw.ndim==1 and np.isfinite(raw).all(),k+' finite mono source')
    check(not loop and bool(purpose),k+' non-loop actual semantic role')
    x=g.finish(raw,peak);q=np.rint(x*32767).astype('<i2');y=q.astype(float)/32767
    check(np.isfinite(x).all() and q[0]==q[-1]==0,k+' clean endpoints')
    check(abs(np.mean(y))<.0001 and np.max(abs(y))<.5,k+' DC/headroom')
    check(.0007<np.std(y)<.13,k+' nonempty RMS/headroom')
    check(abs(g.db(np.max(abs(y)))-peak)<.055,k+' exact peak calibration')
    check(.055<len(y)/g.SR<1.5,k+' short effect, not music/loop')
    compiled[k]=y;measurements[k]=g.stats(y)
check(len({x.tobytes() for x in compiled.values()})==len(keys),'no reused waveform')
# Hierarchy is audible in event length (no slow panel UI) and distinct spectral
# signatures. These compare actual generated signal, not the written metadata.
for k in ['UI.PanelOpen','UI.PanelClose','UI.Select']:
    check(measurements[k]['Duration']<.25,k+' direct interaction ends quickly')
check(measurements['UI.Select']['EnergyDuration90Ms']<25,'rapid selection detent does not ring on')
check(measurements['UI.PanelOpen']['CentroidHz']>2*measurements['UI.PanelClose']['CentroidHz'],'slide vs padded stop distinct')
check(measurements['UI.Error']['BandEnergyPercent'][0]>2*measurements['UI.Confirm']['BandEnergyPercent'][0],'dull rejection vs resonant commit')
check(measurements['Reward.Discovery']['Duration']>measurements['Aquarium.RareExhibit']['Duration']+.2,'first discovery distinct from repeat placement')
check(measurements['Aquarium.CoinCollect']['CentroidHz']>2*measurements['Aquarium.RoomUnlock']['CentroidHz'],'metal coins vs heavier assembly')
check(measurements['Aquarium.Accreditation']['EnergyDuration90Ms']>measurements['UI.Confirm']['EnergyDuration90Ms']+80,'prestige distinct from routine commit')
# Approximate phone bandwidth without erasing actual low body. FFT high pass
# and low pass are intentionally a test model, not real device reproduction.
for k,y in compiled.items():
    f=np.fft.rfftfreq(len(y),1/g.SR);X=np.fft.rfft(y);f0=np.maximum(f,1)
    h=1/np.sqrt(1+(300/f0)**4)/np.sqrt(1+(f0/5500)**4)
    z=np.fft.irfft(X*h,n=len(y));loss=g.db(np.std(z))-g.db(np.std(y))
    check(loss>-5,k+' approximate small-speaker band retains body')
# Mix bounds using actual current per-cue gain and maximum user setting. A
# deliberately pessimistic algebraic sum of distinct voices at coincident
# peak includes all 12 UI/reward voices, more than actual 5/9 runtime limit.
peak_bound=sum(float(np.max(abs(y)))*.34*g.GAINS[k] for k,y in compiled.items())
check(peak_bound<.75,'upper bound of 12 simultaneous UI/reward sounds at master100%')
base=g.read_wav(ROOT/'assets/models/overhaul_world/audio/Capture_Secure.wav')
x=np.zeros(round(1.6*g.SR));capture=base*.34*.9;discovery=compiled['Reward.Discovery']*.34*.65
x[:len(capture)]+=capture;x[:len(discovery)]+=discovery
check(np.max(abs(x))<.4,'real secure+first discovery simultaneous headroom')
# Discovery builds naturally over first clasp; no duplicate capture beep in
# the first 120 ms. Exact transient-energy check rather than subjective claim.
y=compiled['Reward.Discovery'];i=int(.12*g.SR);check(sum(y[:i]**2)/sum(y**2)<.16,'first discovery leaves capture opening transient room')
print(f'PASS {checks} actual reward/UI PCM synthesis, hierarchy, phone-band and max-volume layering checks; 12 unique effects; conservative all-12 peak bound {peak_bound:.3f}')
