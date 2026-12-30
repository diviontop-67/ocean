"""Owner-approved exact local warning derivative plus retained prior media.
No native ID, no encounter changes, full source and old NOAA receipts intact.
"""
import copy,json,hashlib,sys,wave
from pathlib import Path
import numpy as np
from helpers import owner_audio_media_successor as media
ROOT=Path(__file__).resolve().parents[1]
doc,rows=media.read_successor(ROOT)
audio=ROOT/'assets/models/overhaul_world/audio';source=audio.parent/'source'
owner=source/'audio_sources/owner_miremaw';meta=json.loads((owner/'PROVENANCE.json').read_text())
sha=lambda p:hashlib.sha256(p.read_bytes()).hexdigest()
assert sha(owner/'miremaw.mp3')=='5a7b062f22cee9216e0c4dd43a38b5bbaa8c15e0745583789da36df30b7ea0ea'
assert sha(owner/'decoded_stereo_48000_f32le.pcm')=='d78ac7472911fa983e5b58a690cf00a2759f7bbbc1f30ffaa58b477716e61b66'
assert sha(owner/'prior_approved/Miremaw_TellWarning.wav')=='c70a51f9872a41c50d2974697744663bfc5422cfd3350755031629e55eaa0db2'
assert sha(owner/'prior_approved/audio_manifest.json')=='4adfc6abe3db51eaff2f288d45ed4235d7f5709b7b224bfa762db630707f4fdc'
assert sha(audio/'Miremaw_DeepSignal.wav')=='636a8db14239c5f45807453245294421b4d30d2b0d72f975c59543a7b9ff1a4e'
assert meta['OwnerAuthorizedUseForMiremaw'] is True and meta['SourceOnly'] is True and meta['NoGameplayOrTimingChange'] is True
assert 'libfile_' not in (owner/'PROVENANCE.json').read_text() and '/workspace/' not in (owner/'PROVENANCE.json').read_text()
old=json.loads((owner/'prior_approved/audio_manifest.json').read_text());new=json.loads((audio/'audio_manifest.json').read_text())
assert old.keys()==new.keys() and set(new['Cues'])-set(old['Cues'])=={'Lift.Arrival', 'Wildlife.LargeDistantCall', 'Wildlife.LargePassingWater', 'Aquarium.GalleryBubbles', 'Wildlife.LargeCloseBreath'} and len(new['Cues'])==83
assert all(v==new['Cues'][k]for k,v in old['Cues'].items() if k!='Miremaw.TellWarning')
assert all(v==new[k]for k,v in old.items()if k not in ('Cues','License','UserAcceptance'))
assert all(v==new['UserAcceptance'][k]for k,v in old['UserAcceptance'].items()if k!='BossCalls')
warning=new['Cues']['Miremaw.TellWarning']
assert warning['File']=='Miremaw_TellWarning.wav'and warning['TemplateName']=='Miremaw_TellWarning'and warning['Duration']==2.1==old['Cues']['Miremaw.TellWarning']['Duration']
assert warning['Loop'] is False and warning['SeamSamples'] is None and warning['RobloxSoundId'] is None
assert warning['SHA256']==sha(audio/warning['File']) and warning['SHA256']=='2005a2a8f403ef7fda65b71a7856c78ec00458101ff7263bfc5319ae7fc33c5d'
assert warning['Source']=='source/build_owner_miremaw.py' and warning['SourceProvenance']=='source/audio_sources/owner_miremaw/PROVENANCE.json'
assert (audio/warning['File']).stat().st_size==warning['Bytes']==201644
sys.dont_write_bytecode=True;sys.path.insert(0,str(source));import build_owner_miremaw as g
built=g.build();pairs={'Miremaw.TellWarning':audio/'Miremaw_TellWarning.wav','OwnerLongCallAlternate':owner/'Miremaw_Owner_LongCall_8s.wav'}
for key,f in pairs.items():
    with wave.open(str(f),'rb')as w:
        assert w.getframerate()==48000 and w.getnchannels()==1 and w.getsampwidth()==2
        z=np.frombuffer(w.readframes(w.getnframes()),dtype='<i2')
    assert np.array_equal(z,built[key]) and z[0]==z[-1]==0
    assert np.max(np.abs(z.astype(np.int32)))<32767
    x=z.astype(float)/32767
    assert abs(x.mean())<.00015 and abs(20*np.log10(np.max(abs(x)))+4)<.01
    assert len(z)==(100800 if key=='Miremaw.TellWarning'else 384000)
    if key=='Miremaw.TellWarning':
        assert np.all(z[81600:]==0) and np.all(z[round(1.76*48000):]==0)
        rms=20*np.log10(np.sqrt(np.mean(x*x)));assert -16.5<rms<-14.5
    else:assert sha(f)=='1aefa5c769a42db2c51a5c3c2940296247d0f17929d2268dc947a01e1e9fd137'
# Strict media witness tamper negatives, without modifying any actual file.
observed=media.observe_assets(ROOT);original=copy.deepcopy(observed)
def must_fail(fn):
    try:fn()
    except (AssertionError,KeyError):return
    raise AssertionError('Unapproved media mutation accepted')
warning_path='assets/models/overhaul_world/audio/Miremaw_TellWarning.wav'
backup_path='assets/models/overhaul_world/source/audio_sources/owner_miremaw/prior_approved/Miremaw_TellWarning.wav'
for path in (warning_path,backup_path,media.EXPECTED_ADDITIONS[0]):
    bad=dict(observed);bad[path]=('0'*64,bad[path][1]);must_fail(lambda:media.verify_observed(doc,bad))
bad=dict(observed);del bad[backup_path];must_fail(lambda:media.verify_observed(doc,bad))
bad=dict(observed);bad['assets/unapproved.wav']=('0'*64,32);must_fail(lambda:media.verify_observed(doc,bad))
unrelated=next(p for p in observed if p not in rows);bad=dict(observed);bad[unrelated]=('0'*64,bad[unrelated][1]);must_fail(lambda:media.verify_observed(doc,bad))
wrong=copy.deepcopy(doc);wrong['AddedSourceFiles'].append({'Path':unrelated,'SHA256':observed[unrelated][0],'Bytes':observed[unrelated][1]});must_fail(lambda:media.verify_observed(wrong,observed))
wrong=copy.deepcopy(doc);wrong['NativeActivationAllowed']=True;must_fail(lambda:media.verify_observed(wrong,observed))
assert observed==original
assert media.predecessor_tree(ROOT,[p for p in (ROOT/'assets').rglob('*')if p.is_file()and not ('__pycache__'in p.parts and p.suffix=='.pyc')],rows)==media.BASE_ASSET_TREE
print('PASS exact owner Miremaw warning media successor candidate; all 484800 PCM samples, retained old NOAA source/manifest, 78 retained historical cues plus five exact owner additions, 8 tamper guards; no timing/native change.')
