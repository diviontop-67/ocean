"""Exact original noncommercial large-creature ambient source, no native claims."""
import hashlib,json,sys,wave
from pathlib import Path
import numpy as np
from helpers import owner_audio_media_successor as media
ROOT=Path(__file__).resolve().parents[1]
doc,rows=media.read_successor(ROOT)
a=ROOT/'assets/models/overhaul_world/audio';src=a.parent/'source';p=src/'audio_sources/elevenlabs_giant_sfx'
sha=lambda f:hashlib.sha256(f.read_bytes()).hexdigest()
assert sha(p/'PROVENANCE.json')=='a10269f83b4d613f068bebb3260cb5e070680c0ff45312617022c511cef76061'
assert sha(src/'build_owner_elevenlabs_giant_sfx.py')=='563936f2cdf0d6a73e9f0023614b313fc1c2f6ef843790a2cb93131898c36173'
r=json.loads((p/'PROVENANCE.json').read_text());m=json.loads((a/'audio_manifest.json').read_text())
assert r['OwnerAuthorizedNoncommercial'] is True and r['NativeActivationAllowed'] is False and r['NoNativeAssetIds'] is True and r['NoOriginalMusic'] is True
expected={
 'Wildlife.LargeDistantCall':('826f7ea698938346f772c5d48f55b1e03f47ca2373eddfb3a74a875947cabbf6',65244,'095a738775c7ccf1a6c27089ba0f8d187071079b89e09cc8f5d1cbe61518d5a1',192000,-12.5,-25.96),
 'Wildlife.LargeCloseBreath':('92da6185cbda548f21275e621ac40dba6298d60ae5d30cccae5dbe2bc53eaf0b',40585,'400d5cf67d1379a977d579ab03be7de78e93fc2343850dd7a7bb895683705fd3',119040,-13.,-29.76),
 'Wildlife.LargePassingWater':('2d5bc72932d4b5b1f61edab0a4b595b0ee16584480524c9b392580a975e778e2',56885,'7e5087bbe3ae546ba51a99b53de386651b7e015ffd1d49572359f868a7d9ad0b',167040,-12.,-33.89)}
sys.dont_write_bytecode=True;sys.path.insert(0,str(src));import build_owner_elevenlabs_giant_sfx as g
built=g.build();assert set(built)==set(expected)==set(r['Sources'])
for k,(h,size,wh,frames,pk,rms) in expected.items():
 v=r['Sources'][k];o=v['Original'];pcm=v['DecodedFloat32Stereo'];w=v['Master'];cue=m['Cues'][k]
 assert sha(p/o['File'])==o['SHA256']==h and (p/o['File']).stat().st_size==o['Bytes']==size
 assert sha(p/pcm['File'])==pcm['SHA256'] and (p/pcm['File']).stat().st_size==pcm['Bytes']==8*frames
 assert sha(a/w['File'])==w['SHA256']==cue['SHA256']==wh and cue['Duration']==frames/48000
 assert cue['DistributionTitle']==w['ImportTitle'] and 'elevenlabs.io' in cue['DistributionTitle'] and 'noncommercial' in cue['License']
 assert cue['RobloxSoundId'] is None and cue['Loop'] is False and cue['SeamSamples'] is None and cue['TemplateName']==k.replace('.','_')
 assert cue['Source']=='source/build_owner_elevenlabs_giant_sfx.py' and cue['SourceProvenance']=='source/audio_sources/elevenlabs_giant_sfx/PROVENANCE.json'
 with wave.open(str(a/w['File']),'rb') as f:
  assert (f.getframerate(),f.getnchannels(),f.getsampwidth(),f.getnframes())==(48000,1,2,frames)
  z=np.frombuffer(f.readframes(frames),dtype='<i2')
 assert np.array_equal(z,built[k]) and z[0]==z[-1]==0
 x=z.astype(float)/32767
 assert abs(x.mean())<.00001 and abs(20*np.log10(np.max(abs(x)))-pk)<.01 and abs(20*np.log10(np.sqrt(np.mean(x*x)))-rms)<.01
assert len(m['Cues'])==83 and sum(v['Loop']for v in m['Cues'].values())==11
assert m['Cues']['Miremaw.TellWarning']['SHA256']=='2005a2a8f403ef7fda65b71a7856c78ec00458101ff7263bfc5319ae7fc33c5d'
assert m['Cues']['Miremaw.DeepSignal']['SHA256']=='636a8db14239c5f45807453245294421b4d30d2b0d72f975c59543a7b9ff1a4e'
obs=media.observe_assets(ROOT)
for k in rows:
 if 'elevenlabs_giant_sfx' not in k and not ('Giant_Fish_' in k and 'elevenlabs.io' in k):continue
 bad=dict(obs);bad[k]=('0'*64,bad[k][1])
 try:media.verify_observed(doc,bad)
 except (AssertionError,KeyError):continue
 raise AssertionError('unapproved giant audio source accepted')
print('PASS exact owner-authorized 3 generic large-creature source SFX, 478080 exact samples, no warning or mechanics replacement, 83 cues and 11 preserved loops.')
