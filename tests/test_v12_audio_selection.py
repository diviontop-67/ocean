"""Exact final selected cleanup-derived audio allowlist/provenance verification.
No audio upload or Studio actions; source gate is not a native import or publish authorization.
"""
from pathlib import Path
import json, hashlib
ROOT=Path(__file__).resolve().parents[1]
P=ROOT/'docs/overhaul/AUDIO_SELECTION_MANIFEST.json'
m=json.loads(P.read_text());assert m['Status']=='Selected78CueEffects_LocalSourceOnly'
assert len(m['NativeTemplates'])==79 and len({r['TemplateName']for r in m['NativeTemplates']})==79
assert all(r['RobloxSoundId']is None and r['NativeStatus']=='NotUploaded'for r in m['NativeTemplates'])
assert sum(r['Looped']for r in m['NativeTemplates'])==12
assert len({r['SHA256']for r in m['NativeTemplates']})==79
banned={'Sub.EngineLoop','Sub.EngineGuppyLoop','Sub.EngineMantaLoop','Sub.EngineTortoiseLoop','Sub.EngineKrakenLoop','Sub.HullCurrentLoop','Sub.Thruster'}
assert not banned.intersection(r['Cue']for r in m['NativeTemplates'])
assert m['PendingCues']==[] and {'Miremaw.TellWarning','Miremaw.DeepSignal'}<={r['Cue']for r in m['NativeTemplates']}
for row in m['SelectedPaths']:
    p=ROOT/row['Path'];assert p.is_file() and p.resolve().is_relative_to(ROOT)
    data=p.read_bytes();assert len(data)==row['Bytes']and hashlib.sha256(data).hexdigest()==row['SHA256'],row['Path']
for row in m['NativeTemplates']:
    p=ROOT/row['File'];assert p.is_file();assert hashlib.sha256(p.read_bytes()).hexdigest()==row['SHA256']
# preserve original clean guard and exact single local music mapping
client=(ROOT/'src/submarine/SubmarineClient.client.luau').read_text()
assert 'game.PlaceId==98704929584390' in client and 'game.GameId==10791409101'in client
assert client.count('local WorldMusic=mod(')==1
map=json.loads((ROOT/'tools/v12_deployment_manifest.json').read_text());music=[r for r in map['sources']if 'WorldMusic' in r['source']];assert music==[{'source':'src/overhaul_world/WorldMusic.luau','destination':'game.ReplicatedStorage.OverhaulWorldShared.WorldMusic','class':'ModuleScript'}]
audio=ROOT/'assets/models/overhaul_world/audio';mf=json.loads((audio/'audio_manifest.json').read_text());assert len(mf['Cues'])==78 and mf['AuditionStoredSeparately']
assert {p.name for p in audio.iterdir()if p.is_file()}=={'audio_manifest.json'}|{r['File']for r in mf['Cues'].values()}
source=ROOT/'assets/models/overhaul_world/source';assert {p.name for p in source.glob('*.py')}=={'build_mechanics_sfx_refit.py','build_reward_sfx_refit.py','build_environment_sfx_refit.py','build_creature_vocals.py','build_sfx_refit.py','build_reward_sfx_pop.py','reward_sfx_materials.py','build_miremaw_approved.py','build_miremaw_pressure_layers.py'}
creature=(source/'build_creature_vocals.py').read_text();assert 'def boss_roar('not in creature and 'def distant_call('not in creature and "add('Miremaw.TellWarning'"not in creature and "add('Miremaw.DeepSignal'"not in creature
print(f'PASS exact final source selection {len(m["SelectedPaths"])} staged file hashes; 79 unique source native templates, selected authentic whale and pop bank; no retired engine or rejected vocal assets')
