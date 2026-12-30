"""Exact owner-authorized ElevenLabs noncommercial SFX source receipts.
No commercial approval, native import, runtime registration or playback claims.
"""
from pathlib import Path
import copy,hashlib,json,sys,wave
import numpy as np
from helpers import owner_audio_media_successor as media
ROOT=Path(__file__).resolve().parents[1]
d,rows=media.read_successor(ROOT)
audio=ROOT/'assets/models/overhaul_world/audio';source=audio.parent/'source';original=source/'audio_sources/elevenlabs_owner_sfx'
sha=lambda p:hashlib.sha256(p.read_bytes()).hexdigest()
r=json.loads((original/'PROVENANCE.json').read_text());manifest=json.loads((audio/'audio_manifest.json').read_text())
old=json.loads((source/'audio_sources/owner_miremaw/prior_approved/audio_manifest.json').read_text())
assert sha(original/'PROVENANCE.json')=='5432fcb13c14d06add6b39bf3183e1265de0bc452a5a3876fa45680f60ddb574'
assert sha(source/'build_owner_elevenlabs_sfx.py')=='74817926a16d7e0784ecf62ab846d5ce1eef49855cb05a0b3b4292a867885111'
attribution=(original/'ATTRIBUTION_README.txt').read_bytes()
assert len(attribution)==306 and attribution.endswith(b'\n') and b'\r' not in attribution and hashlib.sha256(attribution).hexdigest()=='3d483f469f744fd0ded1d6620bdfd5fec4791ee36037e63a41bee4c9de786203'
# The owner-approved original attribution receipt remains exact; only its Git text terminator is normalized.
original_crlf=attribution[:-1]+b'\r\n'
assert len(original_crlf)==307 and hashlib.sha256(original_crlf).hexdigest()=='62bb0788113a1dbc46557d3c2d66263a3d8e450b6bb6cc77df1c9d09bee1680c'
assert r['OriginalAttribution']=={'File':'ATTRIBUTION_README.txt','SHA256':hashlib.sha256(original_crlf).hexdigest(),'Bytes':len(original_crlf)}
assert r['OwnerAuthorizedNoncommercial'] is True and r['NativeActivationAllowed'] is False and r['NoNativeAssetIds'] is True and r['NoOriginalMusic'] is True
assert 'libfile_' not in (original/'PROVENANCE.json').read_text() and '/workspace/' not in (original/'PROVENANCE.json').read_text()
expected={
 'Aquarium.GalleryBubbles':('23e2b0083ace6bedf978261228ab4d576b1963330b752010fd8d813e73828b81',97009,
 'f7ba83bf87562a1708d42852fa03f8a5fc291057300f7d03a92dd5e04fe03066',288000,-14.77,-34.0),
 'Lift.Arrival':('19db6f8c89c51f6b04596fe266fb84dfbe2333dbb34ad410b660c89b10b4f77b',21358,
 'b9584265b93e8ff9ee076ab7c262086f63a26df526b9fdba27bd50e1724c5f49',61440,-12.,-28.92)}
assert set(r['Sources'])==set(expected) and set(manifest['Cues'])-set(old['Cues'])=={'Lift.Arrival', 'Wildlife.LargeDistantCall', 'Wildlife.LargePassingWater', 'Aquarium.GalleryBubbles', 'Wildlife.LargeCloseBreath'} and len(manifest['Cues'])==83
assert all(manifest['Cues'][k]==v for k,v in old['Cues'].items() if k!='Miremaw.TellWarning')
assert manifest['Cues']['Ambience.Aquarium']==old['Cues']['Ambience.Aquarium']
assert sum(v['Loop']for v in manifest['Cues'].values())==11
sys.dont_write_bytecode=True;sys.path.insert(0,str(source));import build_owner_elevenlabs_sfx as gen
built=gen.build();assert set(built)==set(expected)
for k,(original_hash,original_bytes,wave_hash,frames,peak,rms) in expected.items():
 z=r['Sources'][k];o=z['Original'];p=z['DecodedFloat32Stereo'];q=z['Master'];a=manifest['Cues'][k]
 assert o['SHA256']==sha(original/o['File'])==original_hash and o['Bytes']==original_bytes==(original/o['File']).stat().st_size
 assert p['Frames']==frames and p['Bytes']==frames*8==(original/p['File']).stat().st_size and sha(original/p['File'])==p['SHA256']
 assert q['File']==a['File'] and q['ImportTitle']==a['DistributionTitle'] and q['TemplateName']==a['TemplateName']==k.replace('.','_')
 assert 'elevenlabs.io' in q['ImportTitle'] and 'elevenlabs.io' in q['File'] and 'noncommercial' in a['License']
 assert a['SHA256']==q['SHA256']==sha(audio/q['File'])==wave_hash
 assert q['Bytes']==a['Bytes']==(audio/q['File']).stat().st_size
 assert a['RobloxSoundId'] is None and q['RobloxSoundId'] is None and a['Loop'] is False and q['Loop'] is False and a['SeamSamples'] is None and a['Duration']==q['Duration']==frames/48000
 assert a['Source']=='source/build_owner_elevenlabs_sfx.py' and a['SourceProvenance']=='source/audio_sources/elevenlabs_owner_sfx/PROVENANCE.json'
 with wave.open(str(audio/q['File']),'rb')as w:
  assert (w.getframerate(),w.getnchannels(),w.getsampwidth(),w.getnframes())==(48000,1,2,frames)
  pcm=np.frombuffer(w.readframes(frames),dtype='<i2')
 assert np.array_equal(pcm,built[k]) and pcm[0]==pcm[-1]==0
 x=pcm.astype(float)/32767
 assert abs(x.mean())<.00001 and abs(20*np.log10(np.max(abs(x)))-peak)<.01 and abs(20*np.log10(np.sqrt(np.mean(x*x)))-rms)<.01
observed=media.observe_assets(ROOT)
def reject(change):
 try:media.verify_observed(d,change)
 except (AssertionError,KeyError):return
 raise AssertionError('Unapproved newly added media accepted')
for path in sorted(k for k in rows if 'elevenlabs' in k.lower()):
 bad=dict(observed);bad[path]=('0'*64,bad[path][1]);reject(bad)
 bad=dict(observed);del bad[path];reject(bad)
print('PASS exact two ElevenLabs original/decoded/master/attributed source rows, 349440 samples; 78 retained historical cues and 11 original loops, native disabled.')
