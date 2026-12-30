"""Deterministic owner-authorized Miremaw source master. Decode retained as exact
float32 PCM so source identity tests need not depend on a different MP3 decoder.
No native upload, game timing change, or externally fetched audio.
"""
from pathlib import Path
import hashlib,json,wave
import numpy as np
SR=48000
ROOT=Path(__file__).resolve().parent/'audio_sources'/'owner_miremaw'
sha=lambda f:hashlib.sha256(f.read_bytes()).hexdigest()
def source_mono(root=ROOT):
 r=json.loads((root/'PROVENANCE.json').read_text())
 assert sha(root/r['OriginalMP3']['File'])==r['OriginalMP3']['SHA256']
 pcm=root/r['ExactDecodedPCM']['File'];assert sha(pcm)==r['ExactDecodedPCM']['SHA256'] and pcm.stat().st_size==384000*2*4
 x=np.fromfile(pcm,dtype='<f4').reshape(-1,2).astype(np.float64)
 assert len(x)==384000 and np.isfinite(x).all()
 return (x[:,0]+x[:,1])*.5
def master(src,fade_in,fade_out,duration,peak_db=-4.0):
 y=src.astype(np.float64).copy()-np.mean(src);n_in=round(fade_in*SR);n_out=round(fade_out*SR)
 y[:n_in]*=.5-.5*np.cos(np.linspace(0,np.pi,n_in));y[-n_out:]*=.5+.5*np.cos(np.linspace(0,np.pi,n_out))
 y*=10**(peak_db/20)/np.max(np.abs(y));n=round(duration*SR);assert len(y)<=n
 y=np.pad(y,(0,n-len(y)));q=np.rint(y*32767).astype('<i2')
 assert q[0]==0 and q[-1]==0 and np.max(np.abs(q.astype(np.int32)))<32767
 return q
def build(root=ROOT):
 m=source_mono(root)
 return {'Miremaw.TellWarning':master(m[round(3.3*SR):round(5.0*SR)],.040,.180,2.10),
         'OwnerLongCallAlternate':master(m,.025,.10,8.0)}
def write_wave(path,z):
 with wave.open(str(path),'wb')as w:w.setnchannels(1);w.setsampwidth(2);w.setframerate(SR);w.writeframes(z.tobytes())
