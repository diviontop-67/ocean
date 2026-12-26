"""Selected reward-pop source, deterministic exact installed PCM and mix.
Only selected material primitives retained; no unselected alternate bank.
"""
from pathlib import Path
import sys,hashlib,wave
import numpy as np
sys.dont_write_bytecode=True
ROOT=Path(__file__).resolve().parents[1];sys.path.insert(0,str(ROOT/'assets/models/overhaul_world/source'))
import build_reward_sfx_pop as g
import build_reward_sfx_refit as b
expected={'Aquarium.CoinCollect':'d3868d367098cc77b212afc1a242e7ede6c44280c4749ff37a19ff20d89a7f3f','Reward.Discovery':'a9db98c876d12bbfe904b9e3c480b3df77626a939e122c3d797142e19f9a4f47','Aquarium.Accreditation':'8766d6521ce37aed631311ec6561cc5292e8f33af0741bc4e021b99a94bc85a7','UI.PanelOpen':'70f8312d4a1eb0f7992a7455fa6222ced729dfd3c9db4b2895ffe0dca2c068dc','UI.PanelClose':'e44e69fd174139d4b488761704784b0ba49eaa3c779b84fc9eacfa79c40d669c','UI.Select':'6e04ce3407a280a8f4a62a5ef8a0d5c4f76a6209b4c3d1fa91aa29c27162f340','UI.Confirm':'f4864a101cb680d52d8bc0e7c1ee7569f670ef3bc7ba5d096f837c7aec46190e'}
count=0
def check(ok,msg):
 global count
 count+=1;assert ok,msg
x=g.build();y=g.build();check(set(x)==set(expected),'seven exact existing selected sound roles')
mastered={}
for k,(raw,loop,peak,purpose)in x.items():
 check(not loop and np.array_equal(raw,y[k][0])and raw.dtype==np.float64 and np.isfinite(raw).all()and bool(purpose),k+' deterministic finite nonloop')
 n=g.master(raw,peak);q=np.rint(n*32767).astype('<i2');n=q.astype(float)/32767
 f=ROOT/'assets/models/overhaul_world/audio'/(k.replace('.','_')+'.wav')
 check(hashlib.sha256(f.read_bytes()).hexdigest()==expected[k],k+' exact chosen audition SHA')
 with wave.open(str(f),'rb')as wav:installed=np.frombuffer(wav.readframes(wav.getnframes()),dtype='<i2')
 check(np.array_equal(installed,q),k+' source regeneration exact sample match')
 check(q[0]==q[-1]==0 and abs(np.mean(n))<.0001 and abs(b.db(np.max(abs(n)))-peak)<.065,k+' endpoint/DC calibrated peak')
 check(.0008<np.std(n)<.16 and np.max(abs(n))<.5 and .05<len(n)/g.SR<1.3,k+' headroom and nonempty short audio')
 fr=np.fft.rfftfreq(len(n),1/g.SR);X=np.fft.rfft(n);ff=np.maximum(fr,1);h=1/np.sqrt(1+(300/ff)**4)/np.sqrt(1+(ff/5500)**4);z=np.fft.irfft(X*h,n=len(n))
 check(b.db(np.std(z))-b.db(np.std(n))>-5,k+' approximate phone band preserves detail');mastered[k]=n
check(len({n.tobytes()for n in mastered.values()})==7,'no reused waveform')
check(b.stats(mastered['UI.Select'])['EnergyDuration90Ms']<22,'quick ceramic selection avoids accumulating ring')
check(b.stats(mastered['UI.PanelOpen'])['CentroidHz']>1.6*b.stats(mastered['UI.PanelClose'])['CentroidHz'],'open close distinct')
check(len(mastered['Aquarium.CoinCollect'])<len(mastered['Reward.Discovery'])<len(mastered['Aquarium.Accreditation']),'normal/rare/major progression duration distinct')
rare=mastered['Reward.Discovery'];check(np.sum(rare[:round(.12*g.SR)]**2)/np.sum(rare**2)<.12,'discovery leaves actual capture transient room')
secure=b.read_wav(ROOT/'assets/models/overhaul_world/audio/Capture_Secure.wav');z=np.zeros(round(1.6*g.SR));z[:len(rare)]+=rare*.34*.65;z[:len(secure)]+=secure*.34*.90;check(np.max(abs(z))<.45,'actual secure/discovery runtime layer headroom')
peak=sum(np.max(abs(n))*.34*b.GAINS[k]for k,n in mastered.items());check(peak<.65,'all-seven max volume conservative bound')
print(f'PASS {count} selected pop exact sample/SHA, role hierarchy, phone-band and capture-layer headroom checks; peak bound {peak:.3f}')
