"""Exact static edition source/no-default-client-deployment proof."""
import hashlib, importlib.util, json, pathlib, subprocess, sys
ROOT=pathlib.Path(__file__).resolve().parents[1]
src=ROOT/'docs/overhaul/OCEAN_STATIC_ART_SOURCES.json'
fauna=ROOT/'docs/overhaul/OCEAN_STATIC_DECORATIVE_FAUNA_SOURCES.json'
m=json.loads(src.read_text());d=json.loads(fauna.read_text());p=json.loads((ROOT/'docs/overhaul/OCEAN_STATIC_ART_BUILD_PROOF.json').read_text())
sha=lambda x:hashlib.sha256(x.read_bytes()).hexdigest()
assert m['SchemaVersion']==d['SchemaVersion']==p['SchemaVersion']==1
assert d['SourceBase']==m['SourceBase']=='531d4c7b821ec2fc8a8271f471de4bf1959b751b'
assert m['LatestArtCheckpoint']==d['LatestArtCheckpoint']==p['ExactArtArchiveCheckpoint']=='20a206d2d3874ab6f8edc32f86e109987dbb53d5'
assert p['SourceLedgerSHA256']==sha(src) and p['DecorativeFaunaLedgerSHA256']==sha(fauna)
f=ROOT/p['GeneratedPath'];assert f.stat().st_size==p['GeneratedBytes']==143383 and sha(f)==p['GeneratedSHA256']
assert p['ManifestDigest']=='9d2a5d33e47c0ea7229a7137c0c2f8baa5f67cd67577a6781a217a849feeb974'
assert p['NativeVerified'] is False and p['RegisteredActive'] is False and p['RawSourceEdits'] is False
sys.path.insert(0,str(ROOT/'tools'))
from world_geometry_provenance import verify_world_geometry
verify_world_geometry(ROOT/'src/overhaul_world/WorldConfig.luau',m['CanonicalWorldSHA256'])
assert sha(ROOT/'src/overhaul_world/WorldArtBounds.luau')==m['HistoricalArtBoundsSHA256']
assert len(m['Rows'])==77 and len(d['Rows'])==4
rows=m['Rows']+d['Rows'];assert len(rows)==p['Variants']==81 and len({r['Key']for r in rows})==p['Families']==41
assert len({(r['Key'],r['Tier'])for r in rows})==81
canonical={r['Key']for r in rows if r['Policy']=='CanonicalExisting'}
scenic={r['Key']for r in rows if r['Policy']=='ScenicProposed'}
exterior={r['Key']for r in rows if r['Policy']=='ExteriorVisualCandidate'}
assert len(canonical)==28 and len(scenic)==10 and exterior=={'Distant_Leviathan_Fossil_A'}
assert {r['Key']for r in d['Rows']}=={'Habitat_GiantClam_A','Habitat_SpongeChimneys_A'} and all(r['Policy']=='DecorativeNoncollidableCandidate' for r in d['Rows'])
assert len({r['Key']for r in rows if r['Tier']=='Near'})==41
assert len({r['Key']for r in rows if r['Tier']=='LOD1'})==40
assert not {'IslandShrub_A','StormglassIslandBase','Habitat_FreshBoulder_A'}-canonical
assert not p['PendingArchivePathsAtGeneration']
assert sum(r['Path'].startswith('art/ocean_checkpoint_04/') for r in rows)==16
assert all(r['Path'].startswith('art/ocean_checkpoint_04/shop_revision/assets/') for r in rows if r['Key'] in {'IslandResearchKiosk','IslandServiceKiosk'})
assert all(r['Path'].startswith('art/ocean_checkpoint_02/landmarks/') for r in rows if r['Key']=='AquaForgeHangar')
raw=0
for r in rows:
    f=ROOT/r['Path']
    assert f.is_file() and sha(f)==r['SHA256'] and f.stat().st_size==r['Bytes'],r['NativeName']
    raw+=1
assert raw==81
subprocess.run([sys.executable,str(ROOT/'tools/generate_ocean_static_art_manifest.py'),'--check'],cwd=ROOT,check=True)
# Dormant static data/validation belongs only to the server, not all phones.
spec=importlib.util.spec_from_file_location('static_deploy',ROOT/'tools/check_v12_deployment.py')
audit=importlib.util.module_from_spec(spec);spec.loader.exec_module(audit)
rr=audit.enumeration(ROOT);errors,_=audit.audit(ROOT,rr);assert not errors,errors
for name in ('OceanStaticArtAdmission','OceanStaticArtManifest'):
    path=f'src/overhaul_world/{name}.luau'
    truth=(path,f'game.ServerScriptService.OverhaulWorldServer.{name}','ModuleScript')
    assert truth in rr and [r for r in rr if r[0]==path]==[truth]
    wrong=(path,f'game.ReplicatedStorage.OverhaulWorldShared.{name}','ModuleScript')
    errors,_=audit.audit(ROOT,[r for r in rr if r[0]!=path]+[wrong])
    assert any('Server authority module exposed' in e and path in e for e in errors)
print(f'PASS exact static art edition: {raw}/81 committed raw checked, zero pending archive; 41 families, two server-only modules, old geometry untouched; not native verification')
