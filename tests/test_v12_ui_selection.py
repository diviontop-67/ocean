"""Exact UI successor provenance. No native Studio actions or external assets."""
from pathlib import Path
import hashlib
import json
import copy
from PIL import Image

ROOT = Path(__file__).resolve().parents[1]
BASE = '809d2b7d06f25eeac3fa764c3cd1ed408aa94b7a'
REFINEMENT_BASE = '17fd268c8f5875a83cefbb0bf0027ce6f891c40f'
HISTORICAL_UI_SHA = '7e6b10e40ed53f5355c3c21b52d5a659c6290d0dc8b7cfd868182c8cc68cb01e'
EXPECTED_REFINEMENT_PATHS = {
    'docs/V12_NAVIGATION_CHART.md',
    'docs/overhaul/COLLECTION_UI_HANDOFF.md',
    'docs/overhaul/UI_RUNTIME_INTEGRATION_QA.md',
    'docs/overhaul/UI_VISUAL_REFINEMENT.md',
    'src/overhaul_ui/OverhaulUICollectionViews.luau',
    'src/overhaul_ui/OverhaulUIController.luau',
    'src/overhaul_ui/OverhaulUILayout.luau',
    'src/overhaul_ui/OverhaulUIMapRules.luau',
    'src/overhaul_ui/OverhaulUIMapView.luau',
    'src/overhaul_ui/OverhaulUIViews.luau',
    'src/submarine/SubmarineClient.client.luau',
    'tests/test_overhaul_v12_ui.luau',
    'tests/test_v12_audio_selection.py',
    'tests/test_v12_client_ui_entry.luau',
    'tests/test_v12_collection_ui.luau',
    'tests/test_v12_ui_map_rules.luau',
    'tests/test_v12_ui_map_view.luau',
    'tests/test_v12_ui_selection.py',
    'tools/overhaul_ui_fixture/render_collection_fixture.py',
    'tools/overhaul_ui_fixture/render_fixture.luau',
    'tools/overhaul_ui_fixture/render_fixture.py',
    'tools/overhaul_ui_fixture/render_map_view_fixture.py',
}  # FINAL_REFINEMENT_PATHS
EXPECTED_REFINEMENT_ASSET_ADDITIONS = {
    'assets/collection_previews/ANCHORJAW.png',
    'assets/collection_previews/BRISTLEBACK.png',
    'assets/collection_previews/DARTFIN.png',
    'assets/collection_previews/GLOWGILL.png',
    'assets/collection_previews/MIREMAW.png',
    'assets/collection_previews/NEEDLEFIN.png',
    'assets/collection_previews/PEBBLEFIN.png',
    'assets/collection_previews/artwork_manifest.json',
}  # FINAL_ADDED_ART_PATHS
VISUAL_SHA = '14a924a17f506c5eb96c98735e91fbb32a2df55ab75cc5ac29c1c06ea2f75e75'
AUDIO_SHA = '5cf0eb72394ef836d370fc6d1d038622d3d84942c730222c64a5ea020de1e72e'
AUDIO_VISUAL_SHA = 'abcfc2f887159fc2842ee9b98a85ccaed6fbd58cbd969ba106eb745d225f5683'
ASSET_SHA = '008534303275c029fff53cbde21485bd901108896eea3a6b6393ea4e27a55174'
PROTECTED_SOURCE_SHA = '2d33b7adbb66bdfb54f3c0c10d1ecd3214dc7753369633e0f2617f13f8f84488'
# Exact authorized runtime changes, including a local coordinate correction
# but excluding all server authority, gameplay and physical simulation.
SOURCE_CHANGES = {
    'src/aquarium/AquariumCatalog.luau',
    'src/aquarium/AquariumProfile.luau',
    'src/overhaul_ui/OverhaulUIController.luau',
    'src/overhaul_ui/OverhaulUILayout.luau',
    'src/overhaul_ui/OverhaulUIModel.luau',
    'src/overhaul_ui/OverhaulUITheme.luau',
    'src/overhaul_ui/OverhaulUIViews.luau',
    'src/overhaul_ui/OverhaulUICollectionViews.luau',
    'src/overhaul_ui/OverhaulUIIconArt.luau',
    'src/overhaul_ui/OverhaulUIMapRules.luau',
    'src/overhaul_ui/OverhaulUIMapView.luau',
    'src/submarine/SubmarineClient.client.luau',
    'src/submarine/SubmarineClientController.luau',
    'src/submarine/SubmarineMapNavigation.luau',
    'src/subcapture/SubCaptureClient.luau',
}
# Filled from the reviewed exact final UI patch, not a broad path exemption.
EXPECTED_PATHS = {
    'README.md',
    'docs/V12_NAVIGATION_CHART.md',
    'docs/overhaul/COLLECTION_UI_HANDOFF.md',
    'docs/overhaul/MAP_BINDING_MIGRATION.md',
    'docs/overhaul/UI_RUNTIME_INTEGRATION_QA.md',
    'docs/overhaul/UI_VISUAL_REFINEMENT.md',
    'src/aquarium/AquariumCatalog.luau',
    'src/aquarium/AquariumProfile.luau',
    'src/overhaul_ui/OverhaulUICollectionViews.luau',
    'src/overhaul_ui/OverhaulUIController.luau',
    'src/overhaul_ui/OverhaulUIIconArt.luau',
    'src/overhaul_ui/OverhaulUILayout.luau',
    'src/overhaul_ui/OverhaulUIMapRules.luau',
    'src/overhaul_ui/OverhaulUIMapView.luau',
    'src/overhaul_ui/OverhaulUIModel.luau',
    'src/overhaul_ui/OverhaulUITheme.luau',
    'src/overhaul_ui/OverhaulUIViews.luau',
    'src/subcapture/SubCaptureClient.luau',
    'src/submarine/SubmarineClient.client.luau',
    'src/submarine/SubmarineClientController.luau',
    'src/submarine/SubmarineMapNavigation.luau',
    'tests/test_aquarium_v12_map_binding_migration.luau',
    'tests/test_overhaul_v12_ui.luau',
    'tests/test_v12_audio_selection.py',
    'tests/test_v12_capture_client_boundaries.luau',
    'tests/test_v12_client_ui_entry.luau',
    'tests/test_v12_collection_ui.luau',
    'tests/test_v12_illustrated_icon_art.luau',
    'tests/test_v12_map_navigation_input.luau',
    'tests/test_v12_ui_map_rules.luau',
    'tests/test_v12_ui_map_view.luau',
    'tests/test_v12_ui_selection.py',
    'tools/overhaul_ui_fixture/render_collection_fixture.py',
    'tools/overhaul_ui_fixture/render_fixture.luau',
    'tools/overhaul_ui_fixture/render_fixture.py',
    'tools/overhaul_ui_fixture/render_icon_contact.py',
    'tools/overhaul_ui_fixture/render_map_view_fixture.py',
    'tools/v12_deployment_manifest.json',
}  # FINAL_UI_PATHS

def digest(data):
    return hashlib.sha256(data).hexdigest()


def load_exact(name, sha):
    data = (ROOT / 'docs/overhaul' / name).read_bytes()
    assert digest(data) == sha, name
    return json.loads(data)


def tree_digest(paths):
    h = hashlib.sha256()
    count = total = 0
    for p in sorted(paths, key=lambda item: item.relative_to(ROOT).as_posix()):
        data = p.read_bytes()
        h.update(p.relative_to(ROOT).as_posix().encode() + b'\0' + digest(data).encode() + b'\n')
        count += 1
        total += len(data)
    return count, total, h.hexdigest()


def read_path(path):
    p = ROOT / path
    assert p.is_file() and p.resolve().is_relative_to(ROOT), path
    return p.read_bytes()


visual = load_exact('VISUAL_MERCHANT_SELECTION_MANIFEST.json', VISUAL_SHA)
load_exact('AUDIO_SELECTION_MANIFEST.json', AUDIO_SHA)
load_exact('AUDIO_VISUAL_SUCCESSOR_MANIFEST.json', AUDIO_VISUAL_SHA)
ui = load_exact('UI_SELECTION_MANIFEST.json', HISTORICAL_UI_SHA)
refinement = json.loads((ROOT / 'docs/overhaul/UI_REFINEMENT_SUCCESSOR_MANIFEST.json').read_text())
assert ui['BaseVisualCommit'] == BASE
assert ui['HistoricalVisualManifestSHA256'] == VISUAL_SHA
assert ui['HistoricalAudioManifestSHA256'] == AUDIO_SHA
assert ui['HistoricalAudioSuccessorSHA256'] == AUDIO_VISUAL_SHA
assert ui['ImmutableAssetTree'] == {'Files':432, 'Bytes':286769926, 'SHA256':ASSET_SHA}
assert ui['ProtectedSourceTree'] == {'Files':82, 'Bytes':1836462, 'SHA256':PROTECTED_SOURCE_SHA}

# Original 432 assets remain byte-identical; only exact newly authored
# collection-card source assets can be added. No replacement, ID, upload or
# generic media/source exception is granted.
assets = [p for p in (ROOT / 'assets').rglob('*') if p.is_file()
          and not ('__pycache__' in p.parts and p.suffix == '.pyc')]
original_assets = [p for p in assets if p.relative_to(ROOT).as_posix() not in EXPECTED_REFINEMENT_ASSET_ADDITIONS]
assert tree_digest(original_assets) == (432, 286769926, ASSET_SHA), 'Original raw asset tree changed'
assert len(assets) == 432 + len(EXPECTED_REFINEMENT_ASSET_ADDITIONS), 'Unexpected asset addition/removal'
protected = [p for p in (ROOT / 'src').rglob('*.luau')
             if p.relative_to(ROOT).as_posix() not in SOURCE_CHANGES]
assert tree_digest(protected) == (82, 1836462, PROTECTED_SOURCE_SHA), 'Unreviewed runtime/server authority change'

rows = {r['Path']:r for r in ui['Files']}
assert len(rows) == len(ui['Files'])
assert set(rows) == EXPECTED_PATHS, (set(rows) - EXPECTED_PATHS, EXPECTED_PATHS - set(rows))
assert {p for p in rows if p.startswith('src/')} == SOURCE_CHANGES

def exact_refinement(doc, override=None):
    assert set(doc) == {'BaseUICommit', 'HistoricalUISelectionManifestSHA256','Scope','Files','AddedCollectionArt'}
    assert doc['BaseUICommit'] == REFINEMENT_BASE and doc['HistoricalUISelectionManifestSHA256'] == HISTORICAL_UI_SHA
    changes = {r['Path']:r for r in doc['Files']}
    art = {r['Path']:r for r in doc['AddedCollectionArt']}
    assert set(changes) == EXPECTED_REFINEMENT_PATHS and len(changes)==len(doc['Files'])
    assert set(art) == EXPECTED_REFINEMENT_ASSET_ADDITIONS and len(art)==len(doc['AddedCollectionArt'])
    assert set(changes) <= set(rows) and not set(changes).intersection(art)
    def read(path):
        return override[path] if override and path in override else read_path(path)
    for path, r in changes.items():
        assert set(r)=={'Path','BaseBytes','BaseSHA256','Bytes','SHA256','Reason'} and r['Reason']
        assert not path.startswith('assets/') and r['BaseSHA256']==rows[path]['SHA256'] and r['BaseBytes']==rows[path]['Bytes']
        data=read(path);assert digest(data)==r['SHA256'] and len(data)==r['Bytes'] and r['SHA256']!=r['BaseSHA256'],path
    for path, r in art.items():
        assert set(r)=={'Path','Bytes','SHA256','Reason'} and r['Reason'] and path.startswith('assets/')
        data=read(path);assert digest(data)==r['SHA256'] and len(data)==r['Bytes'],path
    return changes,art

refined,added_art=exact_refinement(refinement)
# Known picture assets are compact original alpha PNGs rather than copied
# game screenshots, model IDs or any existing replaced source material.
pngs={p:r for p,r in added_art.items() if Path(p).suffix.lower()=='.png'}
assert len(pngs)==7 and len({r['SHA256'] for r in pngs.values()})==7
assert sum(r['Bytes'] for r in pngs.values())<=2*1024*1024
# The separate original authoring manifest (not a Roblox import registry)
# binds the exact seven canonical species and actual normalized image bytes.
card_path='assets/collection_previews/artwork_manifest.json'
card_info=json.loads(read_path(card_path));assert card_path in added_art
canonical={'PEBBLEFIN':('Pebblefin','Common','Freshwater'),'DARTFIN':('Dartfin','Uncommon','Freshwater'),'BRISTLEBACK':('Bristleback','Rare','Freshwater'),'NEEDLEFIN':('Needlefin','Rare','Saltwater'),'ANCHORJAW':('Anchorjaw','Rare','Freshwater'),'GLOWGILL':('Glowgill','Rare','Saltwater'),'MIREMAW':('Miremaw','Apex','Freshwater')}
assert card_info['SchemaVersion']==1 and card_info['SourceOnly'] is True and card_info['NativePublished'] is False
assert card_info['AuthoringMethod'] and card_info['Normalization'] and card_info['RuntimeContract']
assert set(card_info['Cards'])==set(canonical)
assert set(pngs)=={f'assets/collection_previews/{species}.png' for species in canonical}
assert set(added_art)==set(pngs)|{card_path}
assert card_info['TotalBytes']==sum(r['Bytes'] for r in pngs.values())
for species,info in card_info['Cards'].items():
    path=f'assets/collection_previews/{species}.png';row=pngs[path]
    assert info['File']==f'{species}.png' and info['SHA256']==row['SHA256'] and info['Bytes']==row['Bytes']
    assert info['RobloxImageId'] is None and info['Width']==512 and info['Height']==320
    assert (info['SpeciesName'],info['Rarity'],info['WaterType'])==canonical[species]
    assert len(info['SourceSHA256'])==64 and all(c in '0123456789abcdef' for c in info['SourceSHA256'])
    with Image.open(ROOT/path) as im:
        assert im.format=='PNG' and im.mode=='RGBA' and im.size==(512,320),path
        alpha=im.getchannel('A');assert alpha.getextrema()==(0,255) and alpha.getbbox() is not None,path
        hist=alpha.histogram();assert hist[0]==info['AlphaFullyTransparentPixels'] and hist[255]==info['AlphaFullyOpaquePixels'] and sum(hist[250:])==info['AlphaNearOpaquePixels']
        assert list(alpha.point(lambda v:255 if v>16 else 0).getbbox())==info['AlphaBounds'],path
        assert all(alpha.crop(box).getextrema()==(0,0) for box in ((0,0,512,1),(0,319,512,320),(0,0,1,320),(511,0,512,320))),path
        im.load()
# Exercise precise refusal of unknown or tampered media / successor paths.
def must_fail(fn):
    try:fn()
    except AssertionError:return
    raise AssertionError('Tampered UI refinement was accepted')
first_source=next(iter(refined));first_art=next(iter(added_art))
must_fail(lambda:exact_refinement(refinement,{first_source:read_path(first_source)+b'\n'}))
must_fail(lambda:exact_refinement(refinement,{first_art:read_path(first_art)+b'\n'}))
wrong=copy.deepcopy(refinement);wrong['Files'].append({'Path':'src/submarine/SubmarineBootstrap.server.luau'})
must_fail(lambda:exact_refinement(wrong))
wrong=copy.deepcopy(refinement);wrong['AddedCollectionArt'].append({'Path':next(p.relative_to(ROOT).as_posix() for p in original_assets if p.suffix=='.wav')})
must_fail(lambda:exact_refinement(wrong))
for path, row in rows.items():
    assert not path.startswith('assets/') and row['Reason'], path
    assert set(row) == {'Path','BaseBytes','BaseSHA256','Bytes','SHA256','Reason'}, path
    current = refined.get(path, row)
    data = read_path(path)
    assert digest(data) == current['SHA256'] and len(data) == current['Bytes'], path
    assert row['BaseSHA256'] != row['SHA256']
    assert (row['BaseSHA256'] is None) == (row['BaseBytes'] is None), path
# Preserve every earlier selected file. Only an exact reviewed source record
# can supersede a hash; its old hash/length must match the previous milestone.
previous = {r['Path']:r for r in visual['Files']}
assert len(previous) == 103
for path, row in previous.items():
    if path in rows:
        assert rows[path]['BaseSHA256'] == row['SHA256'] and rows[path]['BaseBytes'] == row['Bytes'], path
    else:
        data = read_path(path)
        assert digest(data) == row['SHA256'] and len(data) == row['Bytes'], path
print(f'PASS full UI refinement: {len(refined)} exact checkpoint source/test deltas, {len(added_art)} add-only collection art files; 432 immutable predecessor assets, 82 protected runtime files; historical UI/visual/audio manifests byte-identical')
