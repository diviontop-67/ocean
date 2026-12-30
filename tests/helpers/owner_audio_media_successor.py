"""Exact sealed media successor: validates all postimages and reconstructs
the full old asset witness. This pins an actual independently verified predecessor without native activation.
"""
import hashlib,json
from pathlib import PurePosixPath
LEDGER='docs/overhaul/V12_OWNER_AUDIO_MEDIA_SUCCESSOR.json'
LEDGER_SHA256='e591a83828ef529fa9ce372f0076ce99721c28025e760bbe64a2dd9ec02e749c'
EXPECTED_REPLACEMENTS=['assets/models/overhaul_world/audio/Miremaw_TellWarning.wav', 'assets/models/overhaul_world/audio/audio_manifest.json']
EXPECTED_ADDITIONS=['assets/models/overhaul_world/audio/Aquarium_Gallery_Bubbles_elevenlabs.io.wav', 'assets/models/overhaul_world/audio/Giant_Fish_Close_Breath_elevenlabs.io.wav', 'assets/models/overhaul_world/audio/Giant_Fish_Distant_Call_elevenlabs.io.wav', 'assets/models/overhaul_world/audio/Giant_Fish_Passing_Water_elevenlabs.io.wav', 'assets/models/overhaul_world/audio/Lift_Arrival_Chime_elevenlabs.io.wav', 'assets/models/overhaul_world/source/audio_sources/elevenlabs_giant_sfx/Giant_Fish_Close_Breath_elevenlabs.io.mp3', 'assets/models/overhaul_world/source/audio_sources/elevenlabs_giant_sfx/Giant_Fish_Close_Breath_elevenlabs.io.pcm32le', 'assets/models/overhaul_world/source/audio_sources/elevenlabs_giant_sfx/Giant_Fish_Distant_Call_elevenlabs.io.mp3', 'assets/models/overhaul_world/source/audio_sources/elevenlabs_giant_sfx/Giant_Fish_Distant_Call_elevenlabs.io.pcm32le', 'assets/models/overhaul_world/source/audio_sources/elevenlabs_giant_sfx/Giant_Fish_Passing_Water_elevenlabs.io.mp3', 'assets/models/overhaul_world/source/audio_sources/elevenlabs_giant_sfx/Giant_Fish_Passing_Water_elevenlabs.io.pcm32le', 'assets/models/overhaul_world/source/audio_sources/elevenlabs_giant_sfx/PROVENANCE.json', 'assets/models/overhaul_world/source/audio_sources/elevenlabs_owner_sfx/ATTRIBUTION_README.txt', 'assets/models/overhaul_world/source/audio_sources/elevenlabs_owner_sfx/Aquarium_Gallery_Bubbles_elevenlabs.io.mp3', 'assets/models/overhaul_world/source/audio_sources/elevenlabs_owner_sfx/Aquarium_Gallery_Bubbles_elevenlabs.io.pcm32le', 'assets/models/overhaul_world/source/audio_sources/elevenlabs_owner_sfx/Lift_Arrival_Chime_elevenlabs.io.mp3', 'assets/models/overhaul_world/source/audio_sources/elevenlabs_owner_sfx/Lift_Arrival_Chime_elevenlabs.io.pcm32le', 'assets/models/overhaul_world/source/audio_sources/elevenlabs_owner_sfx/PROVENANCE.json', 'assets/models/overhaul_world/source/audio_sources/owner_miremaw/Miremaw_Owner_LongCall_8s.wav', 'assets/models/overhaul_world/source/audio_sources/owner_miremaw/PROVENANCE.json', 'assets/models/overhaul_world/source/audio_sources/owner_miremaw/decoded_stereo_48000_f32le.pcm', 'assets/models/overhaul_world/source/audio_sources/owner_miremaw/miremaw.mp3', 'assets/models/overhaul_world/source/audio_sources/owner_miremaw/prior_approved/Miremaw_TellWarning.wav', 'assets/models/overhaul_world/source/audio_sources/owner_miremaw/prior_approved/audio_manifest.json', 'assets/models/overhaul_world/source/build_owner_elevenlabs_giant_sfx.py', 'assets/models/overhaul_world/source/build_owner_elevenlabs_sfx.py', 'assets/models/overhaul_world/source/build_owner_miremaw.py']
BASE_ASSET_TREE={'Files': 488, 'Bytes': 289012964, 'SHA256': '0ee9eb08abeb941d86850ee2bf471b4c5b6b0b6123fcbe72058530d033181d1c'}
CANDIDATE_ASSET_TREE={'Files': 515, 'Bytes': 301874176, 'SHA256': 'c0f3dc072fed51a7b9fdef2dbf13fda99cbe5ebbaff6588c28f4be45b10fe788'}
def measured(data):return hashlib.sha256(data).hexdigest(),len(data)

def safe_path(root,name):
    rel=PurePosixPath(name)
    assert name==rel.as_posix() and not rel.is_absolute() and ".." not in rel.parts and chr(92) not in name
    p=root/name
    assert p.is_file() and p.resolve(strict=True)==p and p.is_relative_to(root),name
    return p

def observe_assets(root):
    root=root.resolve();out={}
    for p in (root/'assets').rglob('*'):
        if not p.is_file() or ('__pycache__' in p.parts and p.suffix=='.pyc'):continue
        name=p.relative_to(root).as_posix()
        assert safe_path(root,name)==p
        out[name]=measured(p.read_bytes())
    return out

def tree(observed):
    h=hashlib.sha256();total=0
    for name,(sha,n) in sorted(observed.items()):
        h.update(name.encode()+b'\0'+sha.encode()+b'\n');total+=n
    return {'Files':len(observed),'Bytes':total,'SHA256':h.hexdigest()}

def verify_observed(doc,observed):
    assert set(doc)=={'Status','BaseCommit','ReviewedRemoteHead','SourceOnly','NativeStudioVerified','NativeActivationAllowed','GameplayTimingChanged','Scope','HistoricalAudioSelectionManifestSHA256','HistoricalNOAAProvenanceSHA256','BaseAssetTree','CandidateAssetTree','Replacements','AddedSourceFiles'}
    assert doc['Status']=='ExactSourceOnlyMediaSuccessor' and doc['BaseCommit']=='17582c5b6e43739826086811a28e9e03c31463c7' and doc['ReviewedRemoteHead']=='17582c5b6e43739826086811a28e9e03c31463c7' and doc['SourceOnly'] is True
    assert doc['NativeActivationAllowed'] is False and doc['NativeStudioVerified'] is False and doc['GameplayTimingChanged'] is False
    assert doc['BaseAssetTree']==BASE_ASSET_TREE and doc['CandidateAssetTree']==CANDIDATE_ASSET_TREE
    assert all(set(row)=={'Path','BaseSHA256','BaseBytes','SHA256','Bytes'}for row in doc['Replacements'])
    assert all(set(row)=={'Path','SHA256','Bytes'}for row in doc['AddedSourceFiles'])
    replaced={r['Path']:r for r in doc['Replacements']};added={r['Path']:r for r in doc['AddedSourceFiles']}
    assert sorted(replaced)==EXPECTED_REPLACEMENTS and len(replaced)==len(doc['Replacements'])
    assert sorted(added)==EXPECTED_ADDITIONS and len(added)==len(doc['AddedSourceFiles'])
    assert not set(replaced)&set(added)
    old=dict(observed)
    for name,row in replaced.items():
        assert observed[name]==(row['SHA256'],row['Bytes']) and row['SHA256']!=row['BaseSHA256'],name
        old[name]=(row['BaseSHA256'],row['BaseBytes'])
    for name,row in added.items():
        assert observed[name]==(row['SHA256'],row['Bytes']),name
        del old[name]
    assert tree(old)==BASE_ASSET_TREE and tree(observed)==CANDIDATE_ASSET_TREE
    return {**replaced,**{name:dict(row,BaseSHA256=None,BaseBytes=None)for name,row in added.items()}}

def read_successor(root):
    root=root.resolve();blob=safe_path(root,LEDGER).read_bytes();assert measured(blob)[0]==LEDGER_SHA256
    doc=json.loads(blob);rows=verify_observed(doc,observe_assets(root))
    for name,row in rows.items():
        assert measured(safe_path(root,name).read_bytes())==(row['SHA256'],row['Bytes']),name
    assert measured(safe_path(root,'docs/overhaul/AUDIO_SELECTION_MANIFEST.json').read_bytes())[0]==doc['HistoricalAudioSelectionManifestSHA256']
    assert measured(safe_path(root,'assets/models/overhaul_world/source/audio_sources/noaa_whale/PROVENANCE.json').read_bytes())[0]==doc['HistoricalNOAAProvenanceSHA256']
    prefix='assets/models/overhaul_world/source/audio_sources/owner_miremaw/prior_approved/'
    for filename in ('Miremaw_TellWarning.wav','audio_manifest.json'):
        old=rows['assets/models/overhaul_world/audio/'+filename]
        assert measured(safe_path(root,prefix+filename).read_bytes())==(old['BaseSHA256'],old['BaseBytes'])
    return doc,rows

def predecessor(rows,path,sha,n):
    """Call only after read_successor verified ALL current postimages and trees."""
    if path not in rows:return sha,n
    row=rows[path];assert (sha,n)==(row['SHA256'],row['Bytes']),path
    return row['BaseSHA256'],row['BaseBytes']

def current(rows,path,sha,n):
    """Exact one-row successor mapping; unknown paths are unchanged."""
    if path not in rows:return sha,n
    row=rows[path];assert (sha,n)==(row['BaseSHA256'],row['BaseBytes']),path
    return row['SHA256'],row['Bytes']

def predecessor_tree(root,paths,rows):
    old={}
    for p in paths:
        name=p.relative_to(root).as_posix()
        sha,n=predecessor(rows,name,*measured(safe_path(root,name).read_bytes()))
        if sha is None:
            assert name in EXPECTED_ADDITIONS
            continue
        old[name]=(sha,n)
    return tree(old)
