"""Deterministic mastering of two exact owner-authorized ElevenLabs nonmusical
SFX sources. Retained decoded float32 samples permit exact rebuild independent
of MP3 decoder version. No generation, upload, runtime timing or music changes.
"""
from pathlib import Path
import hashlib,json,wave
import numpy as np
SR=48000
ROOT=Path(__file__).resolve().parent/'audio_sources'/'elevenlabs_owner_sfx'
SPECS={
 'Aquarium.GalleryBubbles':{'stem':'Aquarium_Gallery_Bubbles_elevenlabs.io','frames':288000,'fadeIn':.08,'fadeOut':.18,'targetRMS':-34.,'peakCap':-14.},
 'Lift.Arrival':{'stem':'Lift_Arrival_Chime_elevenlabs.io','frames':61440,'fadeIn':.012,'fadeOut':.06,'targetPeak':-12.}
}
def sha(path):return hashlib.sha256(path.read_bytes()).hexdigest()
def master(x,spec):
 x=np.asarray(x,dtype=np.float64).reshape(-1,2)
 assert len(x)==spec['frames'] and np.isfinite(x).all()
 mono=x.mean(axis=1);mono-=mono.mean()
 fi=round(spec['fadeIn']*SR);fo=round(spec['fadeOut']*SR)
 mono[:fi]*=.5-.5*np.cos(np.linspace(0,np.pi,fi))
 mono[-fo:]*=.5+.5*np.cos(np.linspace(0,np.pi,fo))
 # Re-remove tiny fade-induced DC only within the envelope, preserving exact
 # endpoint zeros and all original timing.
 env=np.ones(len(mono));env[:fi]=.5-.5*np.cos(np.linspace(0,np.pi,fi));env[-fo:]=.5+.5*np.cos(np.linspace(0,np.pi,fo))
 mono-=mono.sum()/env.sum()*env
 peak=np.max(np.abs(mono));rms=np.sqrt(np.mean(mono*mono));assert peak>0 and rms>0
 gain=10**(spec['targetPeak']/20)/peak if 'targetPeak'in spec else min(10**(spec['targetRMS']/20)/rms,10**(spec['peakCap']/20)/peak)
 out=np.rint(mono*gain*32767).astype('<i2')
 assert len(out)==spec['frames'] and out[0]==out[-1]==0 and np.max(np.abs(out.astype(np.int32)))<32767
 return out,float(gain)
def build(root=ROOT):
 provenance=json.loads((root/'PROVENANCE.json').read_text())
 result={}
 for k,spec in SPECS.items():
  r=provenance['Sources'][k];mp3=root/r['Original']['File'];pcm=root/r['DecodedFloat32Stereo']['File']
  assert sha(mp3)==r['Original']['SHA256'] and mp3.stat().st_size==r['Original']['Bytes']
  assert sha(pcm)==r['DecodedFloat32Stereo']['SHA256'] and pcm.stat().st_size==8*spec['frames']
  result[k]=master(np.fromfile(pcm,dtype='<f4'),spec)[0]
 return result
def write_wave(path,z):
 with wave.open(str(path),'wb')as w:w.setnchannels(1);w.setsampwidth(2);w.setframerate(SR);w.writeframes(z.tobytes())
