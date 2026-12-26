"""Exact UI successor provenance. No native Studio actions or external assets."""
from pathlib import Path
import hashlib
import json

ROOT = Path(__file__).resolve().parents[1]
BASE = '809d2b7d06f25eeac3fa764c3cd1ed408aa94b7a'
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
ui = json.loads((ROOT / 'docs/overhaul/UI_SELECTION_MANIFEST.json').read_text())
assert ui['BaseVisualCommit'] == BASE
assert ui['HistoricalVisualManifestSHA256'] == VISUAL_SHA
assert ui['HistoricalAudioManifestSHA256'] == AUDIO_SHA
assert ui['HistoricalAudioSuccessorSHA256'] == AUDIO_VISUAL_SHA
assert ui['ImmutableAssetTree'] == {'Files':432, 'Bytes':286769926, 'SHA256':ASSET_SHA}
assert ui['ProtectedSourceTree'] == {'Files':82, 'Bytes':1836462, 'SHA256':PROTECTED_SOURCE_SHA}

# Exclude only ordinary interpreted-Python caches; every source media file,
# original authoring file and ledger under assets is otherwise immutable.
assets = [p for p in (ROOT / 'assets').rglob('*') if p.is_file()
          and not ('__pycache__' in p.parts and p.suffix == '.pyc')]
assert tree_digest(assets) == (432, 286769926, ASSET_SHA), 'Raw asset tree changed'
protected = [p for p in (ROOT / 'src').rglob('*.luau')
             if p.relative_to(ROOT).as_posix() not in SOURCE_CHANGES]
assert tree_digest(protected) == (82, 1836462, PROTECTED_SOURCE_SHA), 'Unreviewed runtime/server authority change'

rows = {r['Path']:r for r in ui['Files']}
assert len(rows) == len(ui['Files'])
assert set(rows) == EXPECTED_PATHS, (set(rows) - EXPECTED_PATHS, EXPECTED_PATHS - set(rows))
assert {p for p in rows if p.startswith('src/')} == SOURCE_CHANGES
for path, row in rows.items():
    assert not path.startswith('assets/') and row['Reason'], path
    assert set(row) == {'Path','BaseBytes','BaseSHA256','Bytes','SHA256','Reason'}, path
    data = read_path(path)
    assert digest(data) == row['SHA256'] and len(data) == row['Bytes'], path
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
print(f'PASS full UI scope: {len(rows)} exact successor paths, 432 immutable source assets, 82 protected runtime files; prior visual/audio manifests byte-identical')
