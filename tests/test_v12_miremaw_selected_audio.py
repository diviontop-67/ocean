"""Selected two real NOAA-only public-domain animal calls, exact provenance
and derivative sample identity; no live upload or protected musical material."""
from pathlib import Path
import json,hashlib,sys,wave
import numpy as np
from scipy.signal import welch
ROOT=Path(__file__).resolve().parents[1];src=ROOT/'assets/models/overhaul_world/source';sys.dont_write_bytecode=True;sys.path.insert(0,str(src))
import build_miremaw_approved as g
p=src/'audio_sources/noaa_whale';m=json.loads((p/'PROVENANCE.json').read_text())
assert set(m['RawRecordings'])=={'Humpback','RightWhaleMoans'}
assert {r['CreditPDFPage']for r in m['RawRecordings'].values()}=={4,7}
assert {z.name for z in p.iterdir()}=={r['File']for r in m['RawRecordings'].values()}|{'PROVENANCE.json'}
for k,r in m['RawRecordings'].items():
 assert r['URL'].startswith('https://www.fisheries.noaa.gov/')and 'NOAA' in r['Credit']and 'federal government' in r['Rights']
 assert hashlib.sha256((p/r['File']).read_bytes()).hexdigest()==r['SHA256']
assert set(g.REFINED_EDITS[0]['Source'] for _ in [0])=={'Humpback'}
assert {r['Source']for r in g.REFINED_EDITS}=={'Humpback','RightWhaleMoans'}
C=g.build();assert set(C)=={'Miremaw.TellWarning','Miremaw.DeepSignal'}
for k,(raw,loop,peak,purpose)in C.items():
 f=(src/'audio_sources/owner_miremaw/prior_approved/Miremaw_TellWarning.wav' if k=='Miremaw.TellWarning' else ROOT/'assets/models/overhaul_world/audio'/(k.replace('.','_')+'.wav'));q=g.master(raw,peak);meta=m['Cues'][k]
 assert not loop and np.all(np.isfinite(raw)) and 'whale' in purpose.lower()
 assert hashlib.sha256(f.read_bytes()).hexdigest()==meta['SHA256']
 with wave.open(str(f),'rb')as w:assert w.getframerate()==48000 and w.getsampwidth()==2 and w.getnchannels()==1;z=np.frombuffer(w.readframes(w.getnframes()),dtype='<i2')
 assert np.array_equal(z,q) and z[0]==z[-1]==0 and len(z)==meta['Samples']
 assert np.max(np.abs(z.astype(np.int32)))<32767
 if k=='Miremaw.TellWarning':
  x=z.astype(float)/32767;rms=20*np.log10(np.sqrt(np.mean(x*x)));hz,ps=welch(x,fs=48000,nperseg=8192)
  assert -14<rms<-11 and np.sum(ps[(hz>=200)&(hz<=6500)])/np.sum(ps)>.8
  cutoff=round(1.76*48000);assert np.sum(x[cutoff:]**2)/np.sum(x**2)<.002
print('PASS selected whale source credits/raw hashes, exactly two derived local WAVs, deterministic sample identity, authentic loud warning within actual tell beat and no clipping')
