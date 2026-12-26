"""Exact final selected cleanup-derived audio allowlist/provenance verification.
No audio upload or Studio actions; source gate is not a native import or publish authorization.
"""
from pathlib import Path
import copy, json, hashlib
ROOT=Path(__file__).resolve().parents[1]
P=ROOT/'docs/overhaul/AUDIO_SELECTION_MANIFEST.json'
# This remains the historical exact selected audio milestone. The later
# visual/merchant integration explicitly documents limited current source
# deltas without rewriting the original hashes or granting media exceptions.
assert hashlib.sha256(P.read_bytes()).hexdigest()=='5cf0eb72394ef836d370fc6d1d038622d3d84942c730222c64a5ea020de1e72e'
m=json.loads(P.read_text());assert m['Status']=='Selected78CueEffects_LocalSourceOnly'
S=ROOT/'docs/overhaul/AUDIO_VISUAL_SUCCESSOR_MANIFEST.json'
successor=json.loads(S.read_text())
EXPECTED_DELTAS={
    'src/overhaul_ui/OverhaulUIController.luau',
    'src/overhaul_ui/OverhaulUIViews.luau',
    'src/overhaul_world/WorldAmbience.luau',
    'src/submarine/SubmarineClient.client.luau',
    'tests/test_v12_world_presentation_runtime.luau',
    'tools/overhaul_ui_fixture/render_fixture.luau',
    'tools/v12_deployment_manifest.json',
    'tests/test_v12_audio_selection.py',
}
EXPECTED_VISUAL_GENERATORS={
 'assets/models/overhaul_world/source/'+name for name in [
   'build_creature_vfx_atlas.py','build_environment_vfx_refit.py','preview_environment_optics.py','build_world_art.py','recolor_seabed_materials.py'
 ]
}
def digest(data):return hashlib.sha256(data).hexdigest()
def selection_integrity(historical,current,override=None):
    assert current['BaseAudioCommit']=='7c36ae9e06ae345fadc749ebdefb26f68e17dc7d'
    assert current['OriginalSelectionManifestSHA256']==digest(P.read_bytes())
    selected={row['Path']:row for row in historical['SelectedPaths']}
    assert len(selected)==117
    deltas={row['Path']:row for row in current['AuthorizedSourceDeltas']}
    assert set(deltas)==EXPECTED_DELTAS and len(current['AuthorizedSourceDeltas'])==len(deltas)
    assert set(deltas)<=set(selected)
    added={row['Path']:row for row in current['AddedVisualGenerators']}
    assert set(added)==EXPECTED_VISUAL_GENERATORS and len(current['AddedVisualGenerators'])==len(added)
    changed=set()
    def read(path):
        assert (ROOT/path).is_file() and (ROOT/path).resolve().is_relative_to(ROOT)
        return override[path] if override and path in override else (ROOT/path).read_bytes()
    for path,old in selected.items():
        data=read(path)
        if path in deltas:
            d=deltas[path]
            assert d['OriginalSHA256']==old['SHA256'] and d['OriginalBytes']==old['Bytes']
            assert d['CurrentSHA256']!=d['OriginalSHA256'] and d['Reason'] and digest(data)==d['CurrentSHA256'] and len(data)==d['CurrentBytes'],path
            assert not path.startswith('assets/') # no audio/raw-source exceptions
            changed.add(path)
        else:
            assert digest(data)==old['SHA256'] and len(data)==old['Bytes'],path
    assert changed==EXPECTED_DELTAS
    for path,row in added.items():
        data=read(path);assert digest(data)==row['SHA256'] and len(data)==row['Bytes'],path
    return selected
selected=selection_integrity(m,successor)
# Exercise strict rejection against actual immutable media, a changed
# source, and an unknown exception without corrupting any repository file.
wav=next(path for path in selected if path.endswith('.wav'))
data=(ROOT/wav).read_bytes()
def must_fail(fn):
    try:fn()
    except AssertionError:return
    raise AssertionError('Tampered audio selection was accepted')
must_fail(lambda:selection_integrity(m,successor,{wav:bytes([data[0]^1])+data[1:]}))
path=next(iter(EXPECTED_DELTAS))
must_fail(lambda:selection_integrity(m,successor,{path:(ROOT/path).read_bytes()+b'\n'}))
wrong=copy.deepcopy(successor);wrong['AuthorizedSourceDeltas'].append({'Path':wav})
must_fail(lambda:selection_integrity(m,wrong))

assert len(m['NativeTemplates'])==79 and len({r['TemplateName']for r in m['NativeTemplates']})==79
assert all(r['RobloxSoundId']is None and r['NativeStatus']=='NotUploaded'for r in m['NativeTemplates'])
assert sum(r['Looped']for r in m['NativeTemplates'])==12
assert len({r['SHA256']for r in m['NativeTemplates']})==79
banned={'Sub.EngineLoop','Sub.EngineGuppyLoop','Sub.EngineMantaLoop','Sub.EngineTortoiseLoop','Sub.EngineKrakenLoop','Sub.HullCurrentLoop','Sub.Thruster'}
assert not banned.intersection(r['Cue']for r in m['NativeTemplates'])
assert m['PendingCues']==[] and {'Miremaw.TellWarning','Miremaw.DeepSignal'}<={r['Cue']for r in m['NativeTemplates']}
for row in m['NativeTemplates']:
    p=ROOT/row['File'];assert p.is_file();assert hashlib.sha256(p.read_bytes()).hexdigest()==row['SHA256']
# preserve original clean guard and exact single local music mapping
client=(ROOT/'src/submarine/SubmarineClient.client.luau').read_text()
assert 'game.PlaceId==98704929584390' in client and 'game.GameId==10791409101'in client
assert client.count('local WorldMusic=mod(')==1
map=json.loads((ROOT/'tools/v12_deployment_manifest.json').read_text());music=[r for r in map['sources']if 'WorldMusic' in r['source']];assert music==[{'source':'src/overhaul_world/WorldMusic.luau','destination':'game.ReplicatedStorage.OverhaulWorldShared.WorldMusic','class':'ModuleScript'}]
audio=ROOT/'assets/models/overhaul_world/audio';mf=json.loads((audio/'audio_manifest.json').read_text());assert len(mf['Cues'])==78 and mf['AuditionStoredSeparately']
assert {p.name for p in audio.iterdir()if p.is_file()}=={'audio_manifest.json'}|{r['File']for r in mf['Cues'].values()}
source=ROOT/'assets/models/overhaul_world/source';audio_generators={'build_mechanics_sfx_refit.py','build_reward_sfx_refit.py','build_environment_sfx_refit.py','build_creature_vocals.py','build_sfx_refit.py','build_reward_sfx_pop.py','reward_sfx_materials.py','build_miremaw_approved.py','build_miremaw_pressure_layers.py'}
def validate_generators(names):
    assert names==audio_generators|{Path(p).name for p in EXPECTED_VISUAL_GENERATORS}
validate_generators({p.name for p in source.glob('*.py')})
must_fail(lambda:validate_generators(audio_generators|{Path(p).name for p in EXPECTED_VISUAL_GENERATORS}|{'build_unknown_rejected_vocal.py'}))
creature=(source/'build_creature_vocals.py').read_text();assert 'def boss_roar('not in creature and 'def distant_call('not in creature and "add('Miremaw.TellWarning'"not in creature and "add('Miremaw.DeepSignal'"not in creature
print(f'PASS exact final source selection {len(m["SelectedPaths"])} historical rows / 8 exact authorized successor source deltas; 79 unchanged native source templates, selected authentic whale and pop bank; no retired engine or rejected vocal assets')
