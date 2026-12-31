"""Exact final selected cleanup-derived audio allowlist/provenance verification.
No audio upload or Studio actions; source gate is not a native import or publish authorization.
"""
from pathlib import Path
import copy, json, hashlib, struct, re
ROOT=Path(__file__).resolve().parents[1]
P=ROOT/'docs/overhaul/AUDIO_SELECTION_MANIFEST.json'
# This remains the historical exact selected audio milestone. The later
# visual/merchant integration explicitly documents limited current source
# deltas without rewriting the original hashes or granting media exceptions.
assert hashlib.sha256(P.read_bytes()).hexdigest()=='5cf0eb72394ef836d370fc6d1d038622d3d84942c730222c64a5ea020de1e72e'
m=json.loads(P.read_text());assert m['Status']=='Selected78CueEffects_LocalSourceOnly'
S=ROOT/'docs/overhaul/AUDIO_VISUAL_SUCCESSOR_MANIFEST.json'
assert hashlib.sha256(S.read_bytes()).hexdigest()=='abcfc2f887159fc2842ee9b98a85ccaed6fbd58cbd969ba106eb745d225f5683'
successor=json.loads(S.read_text())
# The dedicated UI milestone changes six of the previously selected
# source/test paths. Keep both historical manifests byte-identical; the
# exact reviewed UI delta lists their visual-base and new hashes.
UI=ROOT/'docs/overhaul/UI_SELECTION_MANIFEST.json'
HISTORICAL_UI_SHA='7e6b10e40ed53f5355c3c21b52d5a659c6290d0dc8b7cfd868182c8cc68cb01e'
assert hashlib.sha256(UI.read_bytes()).hexdigest()==HISTORICAL_UI_SHA
ui_successor=json.loads(UI.read_text())
REFINEMENT=ROOT/'docs/overhaul/UI_REFINEMENT_SUCCESSOR_MANIFEST.json'
assert hashlib.sha256(REFINEMENT.read_bytes()).hexdigest()=='1212e75d08544ca28d4db7c96c1f129d065d588172880ce06eca4a69c0afaaf1'
ui_refinement=json.loads(REFINEMENT.read_text())
RETENTION=ROOT/'docs/overhaul/RETENTION_SUCCESSOR_MANIFEST.json'
assert hashlib.sha256(RETENTION.read_bytes()).hexdigest()=='34b0b6c26af4aae3709a0798b4cf54ec3a598184458f286262053d44d1111361'
retention_successor=json.loads(RETENTION.read_text())
COMBAT=ROOT/'docs/overhaul/CAPTURE_SUCCESSOR_MANIFEST.json'
assert hashlib.sha256(COMBAT.read_bytes()).hexdigest()=='f08f7ac65c52dd9ae69b7a3e306acb5b87e5f0b7d98f78e0a1a73480eed09df2'
combat_successor=json.loads(COMBAT.read_text())
ECOLOGY=ROOT/'docs/overhaul/ECOLOGY_SUCCESSOR_MANIFEST.json'
assert hashlib.sha256(ECOLOGY.read_bytes()).hexdigest()=='cb7f047f211857e7e17537878c0f82e5774fad57a1de66ac225e7bf4523ee8fe'
ecology_successor=json.loads(ECOLOGY.read_text())
AUDIT=ROOT/'docs/overhaul/AUDIT_SUCCESSOR_MANIFEST.json'
assert hashlib.sha256(AUDIT.read_bytes()).hexdigest()=='5c5de3dc6ed1db68aeee1a97fb45e5620dcb90f6834a4bbd5187b602b8bcd7f6'
audit_successor=json.loads(AUDIT.read_text())
PERFORMANCE=ROOT/'docs/overhaul/PERFORMANCE_SUCCESSOR_MANIFEST.json'
assert hashlib.sha256(PERFORMANCE.read_bytes()).hexdigest()=='dbaaa10652715f4df168c9c4ea7ef957262bdd69350ca32a6c36afca4d7a987d'
performance_successor=json.loads(PERFORMANCE.read_text())
HUD1=ROOT/'docs/overhaul/HUD_WAVE1_SUCCESSOR_MANIFEST.json'
assert hashlib.sha256(HUD1.read_bytes()).hexdigest()=='d440ba34689e291e1b4c65fe658112515c6e54b6cf217b55ffdeca3aadc765ca'
hud1_successor=json.loads(HUD1.read_text())
HUD2=ROOT/'docs/overhaul/HUD_WAVE2_SUCCESSOR_MANIFEST.json'
assert hashlib.sha256(HUD2.read_bytes()).hexdigest()=='891b2949e58fad037ac698f1496d7315ab76926ef9b085cbd3d5158265f00dc4'
hud2_successor=json.loads(HUD2.read_text())
RADIAL=ROOT/'docs/overhaul/RADIAL_SUCCESSOR_MANIFEST.json'
radial_successor=json.loads(RADIAL.read_text())
STYLE_B=ROOT/'docs/overhaul/HUD_STYLE_B_SUCCESSOR_MANIFEST.json'
assert hashlib.sha256(STYLE_B.read_bytes()).hexdigest()=='c59aa60a1ca5b55d62afc4cc362a0a6d46cec3716120b20b9b1dd213b023496f'
style_b_successor=json.loads(STYLE_B.read_text())
AMBIENT=ROOT/'docs/overhaul/OCEAN_AMBIENT_SUCCESSOR_MANIFEST.json'
ambient_successor=json.loads(AMBIENT.read_text())
assert hashlib.sha256(AMBIENT.read_bytes()).hexdigest()=='d66fe2362dc718cf403418cd778146912a78a9d3723cc177c91a5de8dd249c16'
NATIVE=ROOT/'docs/overhaul/OCEAN_NATIVE_SOURCE_SUCCESSOR_MANIFEST.json'
native_successor=json.loads(NATIVE.read_text())
assert hashlib.sha256(NATIVE.read_bytes()).hexdigest()=='c18e79d7587b0c002e2a774f2564e0583eca73b28c7f836394537f0f06be71f5'
ADMISSION=ROOT/'docs/overhaul/OCEAN_ART_ADMISSION_SUCCESSOR_MANIFEST.json'
admission_successor=json.loads(ADMISSION.read_text())
assert hashlib.sha256(ADMISSION.read_bytes()).hexdigest()=='93e22d2afc1d409426a6caae5b14d3d42b3f6cf14ca4ba72b36731d7cd645030'
GUARD=ROOT/'docs/overhaul/OCEAN_PRIVATE_NATIVE_GUARD_SUCCESSOR_MANIFEST.json'
guard_successor=json.loads(GUARD.read_text())
# Exact fixed-frame loadout successor. The historical source and media
# ledgers are untouched; predecessor witness is pinned from actual caac066
# Git blobs, including fixtures not in the older UI/audio chains.
FIXED_BASE='caac066c813309084d178e0190ed21ae823a3130'
HISTORICAL_GUARD_SHA='276db192a4b7d3f1a798b487272af4ac9e962ee4c4d51cf9610fcefbbe1163fa'
FIXED_BASE_FILE_WITNESS='a7d0939b9afbc0f38afcfcc9b01d4238a355efba2dbf19925b7e1c445081a681'
FIXED_BASESOURCETREE={'Files': 166, 'Bytes': 5891764, 'SHA256': '5741556ca9a0a37a73a083e9d9d49c3f93b6b852d72654c39d9700a46b88cb59'}
FIXED_BASEASSETTREE={'Files': 488, 'Bytes': 289012964, 'SHA256': '0ee9eb08abeb941d86850ee2bf471b4c5b6b0b6123fcbe72058530d033181d1c'}
FIXED_BASEARTTREE={'Files': 1035, 'Bytes': 720275776, 'SHA256': 'b7b1ab744548ba480db75ab2a45b19ce45101af2c2b5519205cdd4ab5ae18e88'}
FIXED_BASEEXTRAMEDIATREE={'Files': 49, 'Bytes': 23928225, 'SHA256': '8cddbfb40d6df43e42025959088e57277fa72006b47b69bb7e77fb1a1cbcb32d'}
EXPECTED_FIXED_PATHS={
    'docs/overhaul/FIXED_FRAME_LOADOUTS.md',
    'src/aquarium/AquariumCatalog.luau',
    'src/aquarium/AquariumProfile.luau',
    'src/aquarium/AquariumRules.luau',
    'src/aquarium/AquariumService.luau',
    'src/aquarium/GearCatalog.luau',
    'src/aquarium/MerchantCatalog.luau',
    'src/overhaul_ui/OverhaulUIController.luau',
    'src/overhaul_ui/OverhaulUIGarageViews.luau',
    'src/overhaul_ui/OverhaulUIHudComponents.luau',
    'src/overhaul_ui/OverhaulUIModel.luau',
    'src/overhaul_ui/OverhaulUIViews.luau',
    'src/submarine/SubmarineCosmeticGear.luau',
    'src/submarine/SubmarineHangarPreview.luau',
    'tests/test_aquarium_v12_cargo_crash.luau',
    'tests/test_aquarium_v12_gear_inventory.luau',
    'tests/test_aquarium_v12_retention_economy.luau',
    'tests/test_overhaul_v12_ui.luau',
    'tests/test_submarine_v12_bootstrap_integration.luau',
    'tests/test_submarine_v12_hangar_preview.luau',
    'tests/test_submarine_v12_module_client_integration.luau',
    'tests/test_v12_arcade_control.luau',
    'tests/test_v12_audio_selection.py',
    'tests/test_v12_audit_progression_loss.luau',
    'tests/test_v12_audit_ui_return_board.luau',
    'tests/test_v12_capture_challenge_durable.luau',
    'tests/test_v12_client_ui_entry.luau',
    'tests/test_v12_dock_receipt_presentation.luau',
    'tests/test_v12_garage_loadout_views.luau',
    'tests/test_v12_hud_components.luau',
    'tests/test_v12_journal_rules.luau',
    'tests/test_v12_journal_views.luau',
    'tests/test_v12_lure_authority_integration.luau',
    'tests/test_v12_merchant_access.luau',
    'tests/test_v12_ui_selection.py',
    'tools/overhaul_ui_fixture/render_fixture.luau',
    'tests/test_v12_stylized_module_art.luau',
}
EXPECTED_FIXED_NEW_PATHS={'docs/overhaul/FIXED_FRAME_LOADOUTS.md'}
FIXED=ROOT/'docs/overhaul/FIXED_FRAME_LOADOUT_SUCCESSOR_MANIFEST.json'
fixed_successor=json.loads(FIXED.read_text())
EXPECTED_FIXED_AUDIO_DELTAS={
    'src/overhaul_ui/OverhaulUIController.luau',
    'src/overhaul_ui/OverhaulUIViews.luau',
    'tests/test_v12_audio_selection.py',
    'tools/overhaul_ui_fixture/render_fixture.luau',
}
EXPECTED_GUARD_AUDIO_DELTAS={
    'tests/test_v12_audio_selection.py',
}
EXPECTED_ADMISSION_AUDIO_DELTAS={
    'src/overhaul_world/WorldAudio.luau',
    'src/submarine/SubmarineClient.client.luau',
    'tests/test_v12_audio_selection.py',
    'tools/v12_deployment_manifest.json',
}
EXPECTED_ADMISSION_ADDED_ASSETS={
    'assets/collection_previews_extensions/zebra/ZEBRAANGELFISH.png',
    'assets/collection_previews_extensions/zebra/artwork_manifest.json',
    'assets/models/overhaul_world/audio_extensions/zebra/Fish_ZebraFlee.wav',
    'assets/models/overhaul_world/audio_extensions/zebra/Fish_ZebraTell.wav',
    'assets/models/overhaul_world/audio_extensions/zebra/audio_manifest.json',
}
EXPECTED_NATIVE_AUDIO_DELTAS={
    'src/submarine/SubmarineClient.client.luau',
    'tests/test_v12_audio_selection.py',
    'tools/v12_deployment_manifest.json',
}
EXPECTED_AMBIENT_AUDIO_DELTAS={
    'src/submarine/SubmarineClient.client.luau',
    'tests/test_v12_audio_selection.py',
    'tools/v12_deployment_manifest.json',
}
assert hashlib.sha256(RADIAL.read_bytes()).hexdigest()=='fea8146ace310eb0d2879c3a5484cdaf0d0a497dc31ea0170eeef9ce656f4eed'
EXPECTED_STYLE_B_AUDIO_DELTAS={
    'src/overhaul_ui/OverhaulUIController.luau',
    'src/submarine/SubmarineClient.client.luau',
    'tests/test_v12_audio_selection.py',
    'tools/overhaul_ui_fixture/render_fixture.luau',
    'tools/v12_deployment_manifest.json',
}
EXPECTED_RADIAL_AUDIO_DELTAS = {
    'src/overhaul_ui/OverhaulUIController.luau',
    'src/overhaul_world/WorldAmbience.luau',
    'src/submarine/SubmarineClient.client.luau',
    'tests/test_v12_audio_regions.luau',
    'tests/test_v12_audio_selection.py',
    'tests/test_v12_world_presentation_runtime.luau',
    'tools/overhaul_ui_fixture/render_fixture.luau',
    # FINAL_RADIAL_AUDIO_PATHS
}
EXPECTED_HUD2_AUDIO_DELTAS = {
    'src/overhaul_ui/OverhaulUIController.luau',
    'src/overhaul_ui/OverhaulUIViews.luau',
    'src/submarine/SubmarineClient.client.luau',
    'tests/test_v12_audio_selection.py',
    'tools/overhaul_ui_fixture/render_fixture.luau',
    'tools/v12_deployment_manifest.json',
    # FINAL_HUD2_AUDIO_PATHS
}
EXPECTED_HUD1_AUDIO_DELTAS = {
    'src/overhaul_ui/OverhaulUIController.luau',
    'src/overhaul_ui/OverhaulUIViews.luau',
    'src/submarine/SubmarineClient.client.luau',
    'tests/test_v12_audio_selection.py',
    'tools/overhaul_ui_fixture/render_fixture.luau',
    'tools/v12_deployment_manifest.json',
    # FINAL_HUD1_AUDIO_PATHS
}
EXPECTED_PERF_AUDIO_DELTAS = {
    'src/overhaul_ui/OverhaulUIController.luau',
    'src/overhaul_world/WorldAmbience.luau',
    'src/submarine/SubmarineClient.client.luau',
    'tests/test_v12_audio_regions.luau',
    'tests/test_v12_audio_selection.py',
    'tests/test_v12_world_music_lifecycle.luau',
    'tools/overhaul_ui_fixture/render_fixture.luau',
    'tools/v12_deployment_manifest.json',
    # FINAL_PERF_AUDIO_PATHS
}
EXPECTED_AUDIT_AUDIO_DELTAS = {
    'src/menu/MenuExperience.client.luau',
    'src/overhaul_ui/OverhaulUIController.luau',
    'tests/test_v12_audio_selection.py',
    'tools/overhaul_ui_fixture/render_fixture.luau',
    'tools/v12_deployment_manifest.json',
    # FINAL_AUDIT_AUDIO_PATHS
}
EXPECTED_ECOLOGY_AUDIO_DELTAS = {
    'src/overhaul_ui/OverhaulUIController.luau',
    'src/overhaul_ui/OverhaulUIViews.luau',
    'src/submarine/SubmarineClient.client.luau',
    'tests/test_v12_audio_selection.py',
    'tools/overhaul_ui_fixture/render_fixture.luau',
    'tools/v12_deployment_manifest.json',
}  # FINAL_ECOLOGY_AUDIO_PATHS
EXPECTED_COMBAT_AUDIO_DELTAS={
    'src/overhaul_ui/OverhaulUIController.luau',
    'src/submarine/SubmarineClient.client.luau',
    'tests/test_v12_audio_selection.py',
    'tools/overhaul_ui_fixture/render_fixture.luau',
    'tools/v12_deployment_manifest.json',
}  # FINAL_COMBAT_AUDIO_PATHS
EXPECTED_RETENTION_AUDIO_DELTAS={
    'src/overhaul_ui/OverhaulUIController.luau',
    'src/overhaul_ui/OverhaulUIViews.luau',
    'src/submarine/SubmarineClient.client.luau',
    'tests/test_v12_audio_selection.py',
    'tools/overhaul_ui_fixture/render_fixture.luau',
    'tools/v12_deployment_manifest.json',
}
EXPECTED_REFINEMENT_AUDIO_DELTAS = {
    'src/overhaul_ui/OverhaulUIController.luau',
    'src/overhaul_ui/OverhaulUIViews.luau',
    'src/submarine/SubmarineClient.client.luau',
    'tests/test_v12_audio_selection.py',
    'tools/overhaul_ui_fixture/render_fixture.luau',
}  # FINAL_REFINEMENT_PATHS
EXPECTED_UI_AUDIO_DELTAS={
    'src/overhaul_ui/OverhaulUIController.luau',
    'src/overhaul_ui/OverhaulUIViews.luau',
    'src/submarine/SubmarineClient.client.luau',
    'tools/overhaul_ui_fixture/render_fixture.luau',
    'tools/v12_deployment_manifest.json',
    'tests/test_v12_audio_selection.py',
}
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

# Selected original art checkpoint08 is add-only. The fixed-release ledger
# and every earlier source/art manifest remain historical immutable bytes.
ART08_BASE='30ac5a28356bad03c5175f6623a4b68ee63fbfa1'
ART08_FIXED_SHA='3cd35f5c42ceea5b3a8326ca90fa40b4215e79f19dd31367a4937db0cbfeb021'
ART08_PREFIX='art/ocean_checkpoint_08/'
ART08_WITNESS='869b7ec8427e540092e643906b618b5d067df6aa1163f6527dc47c4ecdabcbf1'
ART08_CHECKPOINT_SHA='3d067327aaf8cb699e05aacebea3e2ca50c92dafd53d9af312d81aab956bbecd'
ART08_COUNT=838
ART08_BYTES=167826330
ART08_TEST_BASE={'tests/test_v12_audio_selection.py': {'SHA256': '03622fdbdcdbc6bae9905e52b6033dac6a59cb29795bc3425572a4442a4d0fb3', 'Bytes': 36543}, 'tests/test_v12_ui_selection.py': {'SHA256': 'afe8d3068331b081c06c689500b89bd2f3250e16e35d6791ab2520452b8f68d5', 'Bytes': 106156}}
ART08_DOCUMENT=ROOT/'docs/overhaul/ART_CHECKPOINT_08_SUCCESSOR_MANIFEST.json'
ART08_DOC=json.loads(ART08_DOCUMENT.read_text())
# Exact add-only art checkpoint09; reconstruct entire historical checkpoint08 before its validation.
ART09_BASE='e4cc6c7d69a7da9aa4df428b7efdd6ccf0db5a05'
ART09_HISTORICAL_SHA='e616842cce919d99e3d45504f648259be6a191d2fce39692ab27a2eb607b9954'
ART09_PREFIX='art/ocean_checkpoint_09/'
ART09_WITNESS='e2f7fee4d9b89de085e174945a6c92d06773927df7ff41daadc8ffee3f25dc56'
ART09_CHECKPOINT_SHA='35484da9a1684c6e09be7834fca914041c49ef7138588c6d029a00be9bdc4b8e'
ART09_COUNT=15
ART09_BYTES=2507718
ART09_BASE_ART={'Files': 1873, 'Bytes': 888102106, 'SHA256': 'ea40b22feb9ebd1c395658b59f73161a929b6ca47d10595a0ac5b654f26f03d9'}
ART09_BASE_SOURCE={'Files': 166, 'Bytes': 5901914, 'SHA256': 'd2bc42aa9476c3a34a75525d9fe0796e134b4f989a3d51f5ea1953eb5a06872d'}
ART09_BASE_ASSET={'Files': 488, 'Bytes': 289012964, 'SHA256': '0ee9eb08abeb941d86850ee2bf471b4c5b6b0b6123fcbe72058530d033181d1c'}
ART09_BASE_EXTRA={'Files': 49, 'Bytes': 23928225, 'SHA256': '8cddbfb40d6df43e42025959088e57277fa72006b47b69bb7e77fb1a1cbcb32d'}
ART09_TEST_BASE={'tests/test_v12_audio_selection.py': {'SHA256': '7618831eaf520b441965c2a0cc21ab277d345c2cb07fda1fc0930fd635483d83', 'Bytes': 48451}, 'tests/test_v12_ui_selection.py': {'SHA256': 'e2ae210a1918316784e5aab11727d70c314c6dc521c3effc3c04ab9f41210bcb', 'Bytes': 117973}}
ART09_OWNER_SHA='33b8a88fb5fc697ba086bb798e561532ab1b146e945d69d53beedb73b9b3b5ae'
ART09_OWNER_PREFIX='art/ocean_checkpoint_09/east_deep_cathedral_root/'
ART09_DOC=json.loads((ROOT/'docs/overhaul/ART_CHECKPOINT_09_SUCCESSOR_MANIFEST.json').read_text())
# Exact reviewed, disabled-by-default granular construction source successor.
CONSTRUCTION_BASE='2db1086fe33a60bf3f23196f598e746a7084a80c'
CONSTRUCTION_HISTORICAL_ART09_SHA='1357c104545c47edcd8d701dfc25315419f05729e2d78372483bcfd5bc9d21ce'
CONSTRUCTION_ISOLATED_TRANSFER_SHA='4601ee121385c6a8b919d5eecf982511080191bafb8f748cfd396ae60456c1c6'
CONSTRUCTION_PREIMAGE_WITNESS='011916941133ac41c4e865ca303adddf4be3dca958038aa9259c6b26c93795e5'
CONSTRUCTION_TRANSFER_WITNESS='29656105c00ebff14f50a1b351340cb57d4b5691d6ae384d3309ca5c52cd8f37'
CONSTRUCTION_BASE_SOURCE={'Files': 166, 'Bytes': 5901914, 'SHA256': 'd2bc42aa9476c3a34a75525d9fe0796e134b4f989a3d51f5ea1953eb5a06872d'}
CONSTRUCTION_POST_SOURCE={'Files': 170, 'Bytes': 6250921, 'SHA256': '8f9ab2751038f1039648e325ceecfe065e958ce843965b53ac4223e1b319f494'}
CONSTRUCTION_BASE_ART={'Files': 1888, 'Bytes': 890609824, 'SHA256': 'c2c7f8f61d896e5e13a17decf5ed401fd372ebc49dc5e1aec9d907db292b0f95'}
CONSTRUCTION_BASE_ASSET={'Files': 488, 'Bytes': 289012964, 'SHA256': '0ee9eb08abeb941d86850ee2bf471b4c5b6b0b6123fcbe72058530d033181d1c'}
CONSTRUCTION_BASE_EXTRA={'Files': 49, 'Bytes': 23928225, 'SHA256': '8cddbfb40d6df43e42025959088e57277fa72006b47b69bb7e77fb1a1cbcb32d'}
CONSTRUCTION_EXPECTED_PATHS=['docs/overhaul/GRANULAR_CONSTRUCTION_MEASURED_SUPPORT_PROVENANCE.json', 'docs/overhaul/GRANULAR_CONSTRUCTION_SOURCE_HANDOFF.md', 'src/aquarium/AquariumCatalog.luau', 'src/aquarium/AquariumConstructionDomain.luau', 'src/aquarium/AquariumConstructionKitData.luau', 'src/aquarium/AquariumConstructionNativeConfig.luau', 'src/aquarium/AquariumConstructionNativeRuntime.luau', 'src/aquarium/AquariumProfile.luau', 'src/aquarium/AquariumRules.luau', 'src/aquarium/AquariumService.luau', 'src/aquarium/MerchantCatalog.luau', 'src/aquarium/ProfileStore.luau', 'src/overhaul_ui/OverhaulUIModel.luau', 'src/overhaul_ui/OverhaulUIViews.luau', 'src/overhaul_world/VisitorPresentation.luau', 'src/overhaul_world/WorldBuilder.luau', 'src/submarine/SubmarineBootstrap.server.luau', 'src/submarine/SubmarineClient.client.luau', 'src/submarine/SubmarineInteractionContext.luau', 'tests/test_v12_audio_selection.py', 'tests/test_v12_granular_construction_authority.luau', 'tests/test_v12_granular_construction_full_dag.luau', 'tests/test_v12_granular_construction_ui.luau', 'tests/test_v12_granular_construction_world.luau', 'tests/test_v12_ui_selection.py', 'tools/check_v12_deployment.py', 'tools/generate_v12_construction_kit.py', 'tools/v12_deployment_manifest.json']
CONSTRUCTION_NEW_PATHS=['docs/overhaul/GRANULAR_CONSTRUCTION_MEASURED_SUPPORT_PROVENANCE.json', 'docs/overhaul/GRANULAR_CONSTRUCTION_SOURCE_HANDOFF.md', 'src/aquarium/AquariumConstructionDomain.luau', 'src/aquarium/AquariumConstructionKitData.luau', 'src/aquarium/AquariumConstructionNativeConfig.luau', 'src/aquarium/AquariumConstructionNativeRuntime.luau', 'tests/test_v12_granular_construction_authority.luau', 'tests/test_v12_granular_construction_full_dag.luau', 'tests/test_v12_granular_construction_ui.luau', 'tests/test_v12_granular_construction_world.luau', 'tools/generate_v12_construction_kit.py']
CONSTRUCTION_NEW_SOURCE=['src/aquarium/AquariumConstructionDomain.luau', 'src/aquarium/AquariumConstructionKitData.luau', 'src/aquarium/AquariumConstructionNativeConfig.luau', 'src/aquarium/AquariumConstructionNativeRuntime.luau']
CONSTRUCTION_TEST_BASE={'tests/test_v12_audio_selection.py': {'SHA256': '79ef0b6ba377e336a72b8634f3155186f59ca122488ef9750e336114d674a4e5', 'Bytes': 59770}, 'tests/test_v12_ui_selection.py': {'SHA256': '84593e26b0ccf8fb1bcfa1cbb0d29195fae92e2937b54319728d7b0fa4e17aaf', 'Bytes': 129129}}
CONSTRUCTION_EXPECTED_PATHS=set(CONSTRUCTION_EXPECTED_PATHS)
CONSTRUCTION_NEW_PATHS=set(CONSTRUCTION_NEW_PATHS)
CONSTRUCTION_NEW_SOURCE=set(CONSTRUCTION_NEW_SOURCE)
CONSTRUCTION_DOC=json.loads((ROOT/'docs/overhaul/GRANULAR_CONSTRUCTION_SOURCE_SUCCESSOR_MANIFEST.json').read_text())
# Exact source-only add-only aquarium art checkpoint10; validate before reconstructing prior ledgers.
ART10_BASE='ef2a71b60df05b9d8838d2790dc12c804bbb38b6'
ART10_HISTORICAL_CONSTRUCTION_SHA='9b093e580b1be3a7f27a325d331eb52ed095b372a02dc842775c029983ed80d8'
ART10_HISTORICAL_MULTIFISH_SHA='572e3728686d483b2636ef70ced0fbf2bd068ddc0f0bb411647bc331f24fb12f'
ART10_PREFIX='art/ocean_checkpoint_10/'
ART10_WITNESS='75867e59a50afe250765a91c747ae460bdca018e7d9261272c52eab11b24c16e'
ART10_CHECKPOINT_SHA='aa05f17926a9f32796e80fb85a07bd60091f764b8806fcdcada6d5c6c7bde86c'
ART10_COUNT=2026
ART10_BYTES=164091059
ART10_BASE_ART={'Files': 1888, 'Bytes': 890609824, 'SHA256': 'c2c7f8f61d896e5e13a17decf5ed401fd372ebc49dc5e1aec9d907db292b0f95'}
ART10_BASE_SOURCE={'Files': 171, 'Bytes': 6312693, 'SHA256': '6fa708bb92c42b2f65c460ac02f63e48cdbb4b8d8f6ff6439be4616c245ba3b0'}
ART10_BASE_ASSET={'Files': 488, 'Bytes': 289012964, 'SHA256': '0ee9eb08abeb941d86850ee2bf471b4c5b6b0b6123fcbe72058530d033181d1c'}
ART10_BASE_EXTRA={'Files': 49, 'Bytes': 23928225, 'SHA256': '8cddbfb40d6df43e42025959088e57277fa72006b47b69bb7e77fb1a1cbcb32d'}
ART10_TEST_BASE={'tests/test_v12_audio_selection.py': {'SHA256': '4a1bf0a81e46d6918eeec87b047d254f54086b1b6ecc8faa0438e10a3ea16005', 'Bytes': 79230}, 'tests/test_v12_ui_selection.py': {'SHA256': '6c88b5feca2e5f14eba9278dbceabeee0ca8933eeb07c6f600ac3a57ce568b7b', 'Bytes': 148364}}
ART10_APPROVED_SYSTEM_COUNT=34
ART10_ASSOCIATION_SHA='76c5389170f0d700be2f56834c57abd3dbfb281f3f9fee8a7c86d2ec710b9758'
ART10_ASSOCIATION_PATH='art/ocean_checkpoint_10/proofs/UNIFIED884_MEASURED_EXPANDED_APEX_FINAL_SOURCE_ONLY.json'
ART10_APPROVED_PNG_DERIVATIVES=['art/ocean_checkpoint_10/aquarium_unified_shell_entrance_final/previews/UnifiedAquarium_Approach_Actual.png', 'art/ocean_checkpoint_10/aquarium_unified_shell_entrance_final/previews/UnifiedAquarium_Exterior_Actual.png']
ART10_DOC=json.loads((ROOT/'docs/overhaul/ART_CHECKPOINT_10_SUCCESSOR_MANIFEST.json').read_text())
# Exact approved additive reef15 checkpoint (no live/native activation).
ART11_BASE='37f9be0117ca8d213a755d0b623380a079793405'
ART11_PRIOR_ART10_SHA='6980019d090a46a74abdbe25107d1a0675fcbb719ef6bc4f78a322aef77749ea'
ART11_PREFIX='art/ocean_checkpoint_11/'
ART11_WITNESS='fd71a0d8eef57bbd66f057581c3cd262b1388625509a7bcfc05ebb1b678e2c27'
ART11_CHECKPOINT_SHA='55b1a8521e42893aefbf88e298b87f73627ac6169f0a9b3d339dc5765630b800'
ART11_COUNT=344
ART11_BYTES=63128426
ART11_BASE_ART={'Files': 3914, 'Bytes': 1054700883, 'SHA256': '7ed85b824eeab38889cc97e16765661b0fb549ffebf4bb56bc908267b736796d'}
ART11_BASE_SOURCE={'Files': 171, 'Bytes': 6312693, 'SHA256': '6fa708bb92c42b2f65c460ac02f63e48cdbb4b8d8f6ff6439be4616c245ba3b0'}
ART11_BASE_ASSET={'Files': 488, 'Bytes': 289012964, 'SHA256': '0ee9eb08abeb941d86850ee2bf471b4c5b6b0b6123fcbe72058530d033181d1c'}
ART11_BASE_EXTRA={'Files': 49, 'Bytes': 23928225, 'SHA256': '8cddbfb40d6df43e42025959088e57277fa72006b47b69bb7e77fb1a1cbcb32d'}
ART11_TEST_BASE={'tests/test_v12_audio_selection.py': {'SHA256': 'e5ae61a4d0d48f3767f2dd3d50b1dae36561eacba789809f4309dc7b596f13ec', 'Bytes': 91147}, 'tests/test_v12_ui_selection.py': {'SHA256': 'abd17020eea636771710d821400916caf1724b77d6e6cd2e90169428ef696c3e', 'Bytes': 160118}}
ART11_DERIVATIVE_PROOF_SHA='60d6f970c0204547f6e9ef317e9c07244485c8ebc6755d694a82b2a207e8866e'
ART11_DERIVATIVE_PROOF_PATH='art/ocean_checkpoint_11/proofs/REEF15_FINAL_EDITABLE_MASTER_METADATA_ONLY_PROOF.json'
ART11_DERIVATIVE_ROWS={'art/ocean_checkpoint_11/marine_fish_rudder_original/models/Fish_OcellarisClownfish_A/Fish_OcellarisClownfish_A.blend': {'OriginalSHA256': 'aa0c7a846591e48aa9a86b373967adba352d5fdb9697aea4bb46fc6dff77c0d0', 'OriginalBytes': 1607440, 'DerivativeSHA256': 'e26580aeedb53816e8f41c5abc92ea2cac6d1412a6ac1430325d39f6a0415f03', 'DerivativeBytes': 1607440, 'AllNonMetadataAuthorDataExact': True, 'IndependentActualBlenderReadbackVerified': True, 'ExactChangedOnlyMetadataBytes': 192, 'IndependentMaskedFullDataSHA256': '0927cd20af1f1d85009a57dd561397a3cc3b512a2a952e2c4f3cae2dd1342667', 'ActualReopenProofSHA256': '9f158ae166259ad07d5aa5226919e5bf7a022765a632b91bdc663acba4c3bacb'}, 'art/ocean_checkpoint_11/marine_fish_rudder_original/models/Fish_RegalBlueTang_A/Fish_RegalBlueTang_A.blend': {'OriginalSHA256': '7e4eb6d9d61beb2d5a978c6c8254123009fd09b96bb8def4edc0af8677703e28', 'OriginalBytes': 1503884, 'DerivativeSHA256': '44dcd81df891f5e1bbec832e3e029c36132d92c2a19cb1a2102bec3c27ad7222', 'DerivativeBytes': 1503884, 'AllNonMetadataAuthorDataExact': True, 'IndependentActualBlenderReadbackVerified': True, 'ExactChangedOnlyMetadataBytes': 183, 'IndependentMaskedFullDataSHA256': '83c4cd7d7d8452f7f82eafe8052b7a432e8cad09605a96cc3fd74e275c61fad1', 'ActualReopenProofSHA256': '9f158ae166259ad07d5aa5226919e5bf7a022765a632b91bdc663acba4c3bacb'}, 'art/ocean_checkpoint_11/marine_fish_rudder_original/models/Fish_YellowTang_A/Fish_YellowTang_A.blend': {'OriginalSHA256': '13c2bb4eaffd0cf25225a7c362473625ed9b6125e75760fab5d1ee5a4932bc96', 'OriginalBytes': 1550228, 'DerivativeSHA256': 'd6861bebf71edecedf719c34fd1eb1f78b7135fa7ea85cf37c5385b255c00e72', 'DerivativeBytes': 1550228, 'AllNonMetadataAuthorDataExact': True, 'IndependentActualBlenderReadbackVerified': True, 'ExactChangedOnlyMetadataBytes': 177, 'IndependentMaskedFullDataSHA256': 'd3dc6be7ead12dd9dba8f14414dccb3cf9f09cd7a4feb818a54b5b43f76ed99e', 'ActualReopenProofSHA256': '9f158ae166259ad07d5aa5226919e5bf7a022765a632b91bdc663acba4c3bacb'}, 'art/ocean_checkpoint_11/marine_fish_rudder_original/models/Fish_ReefButterflyfish_A/Fish_ReefButterflyfish_A.blend': {'OriginalSHA256': '7700ed0cd235ce76c59c7e40e2df686c54aee63f31bb5207b6ea40420cb5e0c4', 'OriginalBytes': 1586576, 'DerivativeSHA256': '77194938dedf2cb1df7173049f5d1a6dde5ab211ec72911d322af02be0c0ef37', 'DerivativeBytes': 1586576, 'AllNonMetadataAuthorDataExact': True, 'IndependentActualBlenderReadbackVerified': True, 'ExactChangedOnlyMetadataBytes': 189, 'IndependentMaskedFullDataSHA256': '320d365b97f94a806b3804e790ae3ac5200fcd48a9936f4f9e6369bf1ebbce67', 'ActualReopenProofSHA256': '9f158ae166259ad07d5aa5226919e5bf7a022765a632b91bdc663acba4c3bacb'}, 'art/ocean_checkpoint_11/marine_fish_rudder_original/models/Fish_RedLionfish_A/Fish_RedLionfish_A.blend': {'OriginalSHA256': 'eac6910a1a594a2a55687e12f93782002022cda7c8b9a9446134ff10511ec997', 'OriginalBytes': 1921232, 'DerivativeSHA256': '7f794c10d9ecd7caa499f37cf9f8ee31a29532576ed1ca7ccaa0bd20be28e6b8', 'DerivativeBytes': 1921232, 'AllNonMetadataAuthorDataExact': True, 'IndependentActualBlenderReadbackVerified': True, 'ExactChangedOnlyMetadataBytes': 179, 'IndependentMaskedFullDataSHA256': '83a984746a1e6c74b6df78fd34baf9c2ae58d7b17c2f16db64e2ec6f4e5eacb9', 'ActualReopenProofSHA256': '9f158ae166259ad07d5aa5226919e5bf7a022765a632b91bdc663acba4c3bacb'}, 'art/ocean_checkpoint_11/marine_fish_rudder_original/models/Fish_StoplightParrotfish_A/Fish_StoplightParrotfish_A.blend': {'OriginalSHA256': '43e4e130de2efb3df1edfb23c55aeb3c95e1cd9760ec61e636d3ed5c854737e7', 'OriginalBytes': 1590068, 'DerivativeSHA256': 'cedf49727b06e44cd91fd4802d1c8b9ad7e9ad94ebfce6111891fb6c004ccdb4', 'DerivativeBytes': 1590068, 'AllNonMetadataAuthorDataExact': True, 'IndependentActualBlenderReadbackVerified': True, 'ExactChangedOnlyMetadataBytes': 193, 'IndependentMaskedFullDataSHA256': '6b6e2247805a7fe7316ec59ac0eaa3d35d758198de664385d2dba508e884f578', 'ActualReopenProofSHA256': '9f158ae166259ad07d5aa5226919e5bf7a022765a632b91bdc663acba4c3bacb'}, 'art/ocean_checkpoint_11/marine_fish_rudder_original/models/Fish_HoneycombMoray_A/Fish_HoneycombMoray_A.blend': {'OriginalSHA256': '308eb916e60762b87317014e52aeb67b4caaec92d2c230625b51ff1eb9359275', 'OriginalBytes': 1480184, 'DerivativeSHA256': 'ac5b08472dbb5ef4fa901e3a1de34953edcf65c46e528a3984c50d278b03f476', 'DerivativeBytes': 1480184, 'AllNonMetadataAuthorDataExact': True, 'IndependentActualBlenderReadbackVerified': True, 'ExactChangedOnlyMetadataBytes': 185, 'IndependentMaskedFullDataSHA256': '13dcb945acd91f93143573f1abeacdda5481ab3bcf9b6a9af22dcf59994d71f9', 'ActualReopenProofSHA256': '9f158ae166259ad07d5aa5226919e5bf7a022765a632b91bdc663acba4c3bacb'}, 'art/ocean_checkpoint_11/marine_fish_rudder_original/models/Fish_WartyFrogfish_A/Fish_WartyFrogfish_A.blend': {'OriginalSHA256': 'd6d9144cecdeb97c158399ba71276cc97ff19e521c839f1bcfc5ff15177756c7', 'OriginalBytes': 1726144, 'DerivativeSHA256': '4b094da46e697ff8b951b6a677b8dc0a93087e2f7a5c023b24d2b14f02b17c4a', 'DerivativeBytes': 1726144, 'AllNonMetadataAuthorDataExact': True, 'IndependentActualBlenderReadbackVerified': True, 'ExactChangedOnlyMetadataBytes': 183, 'IndependentMaskedFullDataSHA256': 'ad0bc223889600c9ef5b5ffcd961dc02174a944293e4efacd14bab0b95bc011c', 'ActualReopenProofSHA256': '9f158ae166259ad07d5aa5226919e5bf7a022765a632b91bdc663acba4c3bacb'}, 'art/ocean_checkpoint_11/marine_fish_rudder_collection2/models/Fish_FlameAngelfish_A/Fish_FlameAngelfish_A.blend': {'OriginalSHA256': 'cac77b01ef79ee57963d4a6d9a5d8cfb37c7d71ff96197a3255ef967d55ed562', 'OriginalBytes': 1598712, 'DerivativeSHA256': '36f6b4c5b21f4a983e4d6c4b1538b3fe752dd6ed9a983e01e10226ab5e23fd3d', 'DerivativeBytes': 1598712, 'AllNonMetadataAuthorDataExact': True, 'IndependentActualBlenderReadbackVerified': True, 'ExactChangedOnlyMetadataBytes': 188, 'IndependentMaskedFullDataSHA256': 'abb608067d189cb3d7e30c3c93853679f45d9ae5b5cf83d588185429ffdff157', 'ActualReopenProofSHA256': '9f158ae166259ad07d5aa5226919e5bf7a022765a632b91bdc663acba4c3bacb'}, 'art/ocean_checkpoint_11/marine_fish_rudder_collection2/models/Fish_LongnoseHawkfish_A/Fish_LongnoseHawkfish_A.blend': {'OriginalSHA256': '709679782db5e4cafc4e4c48e153abd9e87ca70ed43b396b06b87716e8d55d14', 'OriginalBytes': 1747552, 'DerivativeSHA256': '5b9510c632938b7794003b980c90addf161fbdcf955d84398c969ab864cca3a5', 'DerivativeBytes': 1747552, 'AllNonMetadataAuthorDataExact': True, 'IndependentActualBlenderReadbackVerified': True, 'ExactChangedOnlyMetadataBytes': 192, 'IndependentMaskedFullDataSHA256': '90c1a9a30c93fca109b267dfd1351d76fd68ec770cded4c85c110dac34387d94', 'ActualReopenProofSHA256': '9f158ae166259ad07d5aa5226919e5bf7a022765a632b91bdc663acba4c3bacb'}, 'art/ocean_checkpoint_11/marine_fish_rudder_collection2/models/Fish_OrangeSpottedFilefish_A/Fish_OrangeSpottedFilefish_A.blend': {'OriginalSHA256': '0b1685e6aa7e0078864da6a55dd4f716d872c68c85c3658717ceb6c28fb2ff34', 'OriginalBytes': 1529028, 'DerivativeSHA256': '0e8828ce7be78abcdda2b18a73a957bb17e829c0b4ccd0e69f1dea9a4f9d0261', 'DerivativeBytes': 1529028, 'AllNonMetadataAuthorDataExact': True, 'IndependentActualBlenderReadbackVerified': True, 'ExactChangedOnlyMetadataBytes': 200, 'IndependentMaskedFullDataSHA256': '9db68fc3004b83bc1c57834a68c9bae52d98b00ea580d95708a029b3cbe1b9fb', 'ActualReopenProofSHA256': '9f158ae166259ad07d5aa5226919e5bf7a022765a632b91bdc663acba4c3bacb'}, 'art/ocean_checkpoint_11/marine_fish_rudder_collection2/models/Fish_Mandarinfish_A/Fish_Mandarinfish_A.blend': {'OriginalSHA256': 'f5b64a7e61c47ff14353a519e618ef8da1676073df3aaf86c99cfb40ae22136f', 'OriginalBytes': 1908212, 'DerivativeSHA256': '0e0ddb0c2c994ccfb667a8f3c1f84d22a422f16da777dfbe4df150b123808733', 'DerivativeBytes': 1908212, 'AllNonMetadataAuthorDataExact': True, 'IndependentActualBlenderReadbackVerified': True, 'ExactChangedOnlyMetadataBytes': 182, 'IndependentMaskedFullDataSHA256': 'ec1aaac440a47b7cf6a58da3fe1d1a9af79c4368662aeaf3b0e6e909262b6064', 'ActualReopenProofSHA256': '9f158ae166259ad07d5aa5226919e5bf7a022765a632b91bdc663acba4c3bacb'}, 'art/ocean_checkpoint_11/marine_fish_rudder_collection2/models/Fish_BluestripePipefish_A/Fish_BluestripePipefish_A.blend': {'OriginalSHA256': '59f67b5cf657925a22201ed8c9160c4fa736faeeb53e38e2983fd188c613116f', 'OriginalBytes': 1442660, 'DerivativeSHA256': '7fb39a410a8a8b0e0ffe37adc637aa21664b27b4c7224ecad6f9cdaf74141031', 'DerivativeBytes': 1442660, 'AllNonMetadataAuthorDataExact': True, 'IndependentActualBlenderReadbackVerified': True, 'ExactChangedOnlyMetadataBytes': 195, 'IndependentMaskedFullDataSHA256': '897490bf3493902a463f4231426c15d2c854b1a020034ed69a08c5b5e797cb32', 'ActualReopenProofSHA256': '9f158ae166259ad07d5aa5226919e5bf7a022765a632b91bdc663acba4c3bacb'}, 'art/ocean_checkpoint_11/marine_fish_rudder_collection2/models/Fish_BanggaiCardinalfish_A/Fish_BanggaiCardinalfish_A.blend': {'OriginalSHA256': '80a164ed19faf94747e8de167161956e1efd8403557bb3f2e0f3e025befc681c', 'OriginalBytes': 1683668, 'DerivativeSHA256': '4e07de237c8323853d6bd210c441109d172906aa2fee7777e15687c9cf4095e0', 'DerivativeBytes': 1683668, 'AllNonMetadataAuthorDataExact': True, 'IndependentActualBlenderReadbackVerified': True, 'ExactChangedOnlyMetadataBytes': 194, 'IndependentMaskedFullDataSHA256': '0818c7f20353d8f51ce2cae5a10dd8daa8a1a6a4b048ca29f0be1f698a3ca679', 'ActualReopenProofSHA256': '9f158ae166259ad07d5aa5226919e5bf7a022765a632b91bdc663acba4c3bacb'}, 'art/ocean_checkpoint_11/marine_fish_rudder_collection2/models/Fish_HarlequinTuskfish_A/Fish_HarlequinTuskfish_A.blend': {'OriginalSHA256': 'e47cb59c69ae842581c63007a0f394490357a76d9bf08fb8790adc454c4670eb', 'OriginalBytes': 1720764, 'DerivativeSHA256': 'a5a02af42b92221f58ddb0c472a8d27c388e9bba48a498d32ffb2441d257ba14', 'DerivativeBytes': 1720764, 'AllNonMetadataAuthorDataExact': True, 'IndependentActualBlenderReadbackVerified': True, 'ExactChangedOnlyMetadataBytes': 192, 'IndependentMaskedFullDataSHA256': '9d4a94bd638c4a1c69f78ae872dfee493dbdedc6f0f53085004e68888816d479', 'ActualReopenProofSHA256': '9f158ae166259ad07d5aa5226919e5bf7a022765a632b91bdc663acba4c3bacb'}}
ART11_ROPE_PROOF_SHA='ca657a657b7900739ea91c443f7224bec54971ef985841d336e8c1fecfe743a2'
ART11_ROPE_PROOF_PATH='art/ocean_checkpoint_11/ocean_import_readiness/IndependentMarineReef15ExactRawAndCurrentExhibitSourceProof.json'
ART11_OWNER_MANIFESTS={'art/ocean_checkpoint_11/marine_fish_rudder_original/MARINE_REEF_8_ART_DELIVERY_MANIFEST.json': '97152607eaad7ef0ea446b84e39ae31dea811bf1f979fadf6c6122fc4e38c1eb', 'art/ocean_checkpoint_11/marine_fish_rudder_collection2/MARINE_REEF_7_ART_DELIVERY_MANIFEST.json': '4529d38f7afa9d6597731e25a6d7c4e67916f6afd889bf52ad9da49bfcdd132d'}
ART11_DOC=json.loads((ROOT/'docs/overhaul/ART_CHECKPOINT_11_SUCCESSOR_MANIFEST.json').read_text())
# Exact approved additive next14 checkpoint (no live/native activation).
ART12_BASE='eb06b9beb0d146544c0599e2c34496b2de4ca4c9'
ART12_PRIOR_ART11_SHA='590dcaad9105657060d1c7b9aa7b3ed6f95537daf316eed022d980871f3070c9'
ART12_PREFIX='art/ocean_checkpoint_12/'
ART12_WITNESS='842b2175d74b0b949fa7d5cd2ea45f6297a1c8b0bd1cd30fd9fe2d827ad16570'
ART12_CHECKPOINT_SHA='0fe1843f14f699e2e2b842c9b27c90e275de7a86ab3b973eeb00ae5372c84d13'
ART12_COUNT=245
ART12_BYTES=55139808
ART12_BASE_ART={'Files': 4258, 'Bytes': 1117829309, 'SHA256': 'd298e2e9b79240ea7be5ac34265935ab0a78a900b10432d04d6ceee956d2c639'}
ART12_BASE_SOURCE={'Files': 171, 'Bytes': 6312693, 'SHA256': '6fa708bb92c42b2f65c460ac02f63e48cdbb4b8d8f6ff6439be4616c245ba3b0'}
ART12_BASE_ASSET={'Files': 488, 'Bytes': 289012964, 'SHA256': '0ee9eb08abeb941d86850ee2bf471b4c5b6b0b6123fcbe72058530d033181d1c'}
ART12_BASE_EXTRA={'Files': 49, 'Bytes': 23928225, 'SHA256': '8cddbfb40d6df43e42025959088e57277fa72006b47b69bb7e77fb1a1cbcb32d'}
ART12_TEST_BASE={'tests/test_v12_audio_selection.py': {'SHA256': 'acddc317efa5ec83427c05d2cbc439c8af08141cab5ca80ed79a898ef94250e9', 'Bytes': 112913}, 'tests/test_v12_ui_selection.py': {'SHA256': '37baacd40a9151810f56ae315b5b03782560b89fda35d6bde7d90fd00560f81b', 'Bytes': 181721}}
ART12_DERIVATIVE_PROOF_SHA='e82730f451e0dda0c13958b91b7b8f6db63132355ea5cac289f54ad1913fddf0'
ART12_DERIVATIVE_PROOF_PATH='art/ocean_checkpoint_12/proofs/NEXT14_FINAL_EDITABLE_MASTER_METADATA_ONLY_PROOF.json'
ART12_DERIVATIVE_ROWS={'art/ocean_checkpoint_12/marine_advanced_specialists/models/Fish_BluefinTuna_A/Fish_BluefinTuna_A.blend': {'OriginalSHA256': '2d6e3301db430e90fe6522216a988a5a19a33ee43b6036ffd19ea8ea7824bd1e', 'OriginalBytes': 408780, 'DerivativeSHA256': '3e2bc1bbb0df77bd17523671332aac8eef1bd45c6a2133212de350b93cf67cc8', 'DerivativeBytes': 406667, 'AllNonMetadataAuthorDataExact': True, 'IndependentActualBlenderReadbackVerified': True, 'ExactChangedOnlyMetadataBytesDecoded': 171, 'IndependentMaskedFullDataSHA256': 'cbe1704de91385b699d4edf8cee6fe82583c34ce125135340979f55c645f69d5', 'ActualReopenProofSHA256': 'e77c5087f07218f5402ea105d73683ab1aea1833577a179c44191c96a7014fcc'}, 'art/ocean_checkpoint_12/marine_advanced_specialists/models/Fish_GiantMantaRay_A/Fish_GiantMantaRay_A.blend': {'OriginalSHA256': '292d44cc779ad4602a952adc0407fd47088be69a4fa28b5fd97a5b851950994a', 'OriginalBytes': 511756, 'DerivativeSHA256': '509846a6b9d0d72e3deaea3e8c62e3e72335ec626278e0891545509486278a71', 'DerivativeBytes': 507963, 'AllNonMetadataAuthorDataExact': True, 'IndependentActualBlenderReadbackVerified': True, 'ExactChangedOnlyMetadataBytesDecoded': 174, 'IndependentMaskedFullDataSHA256': '97e18a3d512bc40cda0071a0067765c887ce129847b10ee1224925f3574f5f54', 'ActualReopenProofSHA256': 'e77c5087f07218f5402ea105d73683ab1aea1833577a179c44191c96a7014fcc'}, 'art/ocean_checkpoint_12/marine_advanced_specialists/models/Fish_GreatBarracuda_A/Fish_GreatBarracuda_A.blend': {'OriginalSHA256': '3bf224a3c2f73b129b8a248cf5ec1273bf4a09c4e61f993e00e7560400debb48', 'OriginalBytes': 426559, 'DerivativeSHA256': '16deaa222a1fccb0b2a6438ab35c5af1c044fba74f133db2f8cf38ff1e4c2689', 'DerivativeBytes': 423490, 'AllNonMetadataAuthorDataExact': True, 'IndependentActualBlenderReadbackVerified': True, 'ExactChangedOnlyMetadataBytesDecoded': 176, 'IndependentMaskedFullDataSHA256': '9cb27ef3e86567e71f56926345590c3875e69367f047b29af3f1d0a1fc49bddf', 'ActualReopenProofSHA256': 'e77c5087f07218f5402ea105d73683ab1aea1833577a179c44191c96a7014fcc'}, 'art/ocean_checkpoint_12/marine_advanced_specialists/models/Fish_HammerheadShark_A/Fish_HammerheadShark_A.blend': {'OriginalSHA256': 'a53d449039c00a576e53014d269dbe6fa3818ff65fd547c8d001ea2087c22504', 'OriginalBytes': 498654, 'DerivativeSHA256': '6d390436b0f59c20ae1e41a39517451fe789ffead46a2a2c2dd8a26b1920b960', 'DerivativeBytes': 498286, 'AllNonMetadataAuthorDataExact': True, 'IndependentActualBlenderReadbackVerified': True, 'ExactChangedOnlyMetadataBytesDecoded': 176, 'IndependentMaskedFullDataSHA256': 'b14468b735cc5b37b15213743c19ee25e7b84db5efe9b2fcef841b9a6e1c071f', 'ActualReopenProofSHA256': 'e77c5087f07218f5402ea105d73683ab1aea1833577a179c44191c96a7014fcc'}, 'art/ocean_checkpoint_12/marine_advanced_specialists/models/Fish_LeopardShark_A/Fish_LeopardShark_A.blend': {'OriginalSHA256': 'fbb8f1efeef9bf91744e5f7de086cfd5e55c9f9b44d50f42875c20a2cb7b6888', 'OriginalBytes': 483319, 'DerivativeSHA256': '0f3b02b82dc16223966125c985c87961fde2057b84441e6e4a833366512fa5cd', 'DerivativeBytes': 481891, 'AllNonMetadataAuthorDataExact': True, 'IndependentActualBlenderReadbackVerified': True, 'ExactChangedOnlyMetadataBytesDecoded': 173, 'IndependentMaskedFullDataSHA256': 'f3866980a5034a72f4082483479a3a868c00dca501308ef245c3c8c0b8aa3b0f', 'ActualReopenProofSHA256': 'e77c5087f07218f5402ea105d73683ab1aea1833577a179c44191c96a7014fcc'}, 'art/ocean_checkpoint_12/marine_advanced_specialists/models/Fish_LinedSeahorse_A/Fish_LinedSeahorse_A.blend': {'OriginalSHA256': '2b05dae3cae1fef587e0d5ba816d0c6bff81eb239c94dd5f3412994b4281c116', 'OriginalBytes': 746448, 'DerivativeSHA256': 'cb92e0ef3ab8a896e7e1cdbb7c4d3b450c4ed3f749d6fe2679a81f68daa7cdb6', 'DerivativeBytes': 744339, 'AllNonMetadataAuthorDataExact': True, 'IndependentActualBlenderReadbackVerified': True, 'ExactChangedOnlyMetadataBytesDecoded': 174, 'IndependentMaskedFullDataSHA256': 'aec8a662cb00dea8d53573780170bcc8a2d5c03e45d007f9ab98335a6c819058', 'ActualReopenProofSHA256': 'e77c5087f07218f5402ea105d73683ab1aea1833577a179c44191c96a7014fcc'}, 'art/ocean_checkpoint_12/marine_advanced_specialists/models/Fish_NassauGrouper_A/Fish_NassauGrouper_A.blend': {'OriginalSHA256': '1334e74175d073807c32309009c93c199fb47826592c01bce5c25284a42e7990', 'OriginalBytes': 458045, 'DerivativeSHA256': '9bb43a3cc4daf67da06d04ab83fea1b0f3ffe76d88547948bbed309cc0fefd9b', 'DerivativeBytes': 456069, 'AllNonMetadataAuthorDataExact': True, 'IndependentActualBlenderReadbackVerified': True, 'ExactChangedOnlyMetadataBytesDecoded': 175, 'IndependentMaskedFullDataSHA256': 'cbdf0a24798abc657a304702734ec3ce466f674ef36fd4bbef41a62f074577b5', 'ActualReopenProofSHA256': 'e77c5087f07218f5402ea105d73683ab1aea1833577a179c44191c96a7014fcc'}, 'art/ocean_checkpoint_12/advanced_river_fish_original/models/Fish_AlligatorGar_A/Fish_AlligatorGar_A.blend': {'OriginalSHA256': '7fd75e1bc4a3f6ff67576a146705aad53a25fd7557a23dadb7a7645435235896', 'OriginalBytes': 1487764, 'DerivativeSHA256': '8d5879b07f132e778cabb0484929166494e78eaffa7962f7d13b593ff53c9da9', 'DerivativeBytes': 1487764, 'AllNonMetadataAuthorDataExact': True, 'IndependentActualBlenderReadbackVerified': True, 'ExactChangedOnlyMetadataBytesDecoded': 180, 'IndependentMaskedFullDataSHA256': 'd8d951629e9be95f38f40fa5b470254f83a3719f0c7cb6d73dcd4d51372c4f15', 'ActualReopenProofSHA256': 'c22de4a87bf320a6027f68dc885a379375956e70b3b457b36a38cd0f15146cac'}, 'art/ocean_checkpoint_12/advanced_river_fish_original/models/Fish_Arapaima_A/Fish_Arapaima_A.blend': {'OriginalSHA256': '8262925388833c3abc84c5375b949e72219ed0ce02addb6a35f3bf411dce0918', 'OriginalBytes': 1536896, 'DerivativeSHA256': '27d64c22761e27c9caef8fad5bb0448847d42165a3cef8359e92ecc5b23d9ef3', 'DerivativeBytes': 1536896, 'AllNonMetadataAuthorDataExact': True, 'IndependentActualBlenderReadbackVerified': True, 'ExactChangedOnlyMetadataBytesDecoded': 173, 'IndependentMaskedFullDataSHA256': '9956201b33ff6bf986012708e039d8661af369d489d43fc5867cd8185c2920b9', 'ActualReopenProofSHA256': 'c22de4a87bf320a6027f68dc885a379375956e70b3b457b36a38cd0f15146cac'}, 'art/ocean_checkpoint_12/advanced_river_fish_original/models/Fish_ElectricEel_A/Fish_ElectricEel_A.blend': {'OriginalSHA256': '48cabdad6bc9947b816fafa0f2081736de8bb3f1950e8e68090cacf41ca7466c', 'OriginalBytes': 1847628, 'DerivativeSHA256': '3cf43ef004a1d662f63103afe72a1ae9f74ccdaeb4fe93bc76ea2f8c06436c57', 'DerivativeBytes': 1847628, 'AllNonMetadataAuthorDataExact': True, 'IndependentActualBlenderReadbackVerified': True, 'ExactChangedOnlyMetadataBytesDecoded': 180, 'IndependentMaskedFullDataSHA256': '6a0178a2d9f0905e4f61d0c31093b283db67bdef42ec8b6603c531dbb62adc76', 'ActualReopenProofSHA256': 'c22de4a87bf320a6027f68dc885a379375956e70b3b457b36a38cd0f15146cac'}, 'art/ocean_checkpoint_12/advanced_river_fish_original/models/Fish_FreshwaterStingray_A/Fish_FreshwaterStingray_A.blend': {'OriginalSHA256': '702517371081954c8096a855b269d55352bd59b9d6ee5ba9bb90b63a56807927', 'OriginalBytes': 1397448, 'DerivativeSHA256': '88effbed27efd3d2ae11fca380af157397248952c12a0c79c0ffb712cb39539d', 'DerivativeBytes': 1397448, 'AllNonMetadataAuthorDataExact': True, 'IndependentActualBlenderReadbackVerified': True, 'ExactChangedOnlyMetadataBytesDecoded': 193, 'IndependentMaskedFullDataSHA256': '4ff0a688efeb8089ce20db7c0b6cb3639982abb19151f3341118ec961c9d3ff5', 'ActualReopenProofSHA256': 'c22de4a87bf320a6027f68dc885a379375956e70b3b457b36a38cd0f15146cac'}, 'art/ocean_checkpoint_12/advanced_river_fish_original/models/Fish_LakeSturgeon_A/Fish_LakeSturgeon_A.blend': {'OriginalSHA256': '4da3feef5b4ba2fbac049ed578f8af909ef924e4f48a82da2d4acbb431160a2f', 'OriginalBytes': 2115680, 'DerivativeSHA256': '9ebd9ea10f061ea86bdf2f8d67f1b49bdb11139cdb826c496be4c650892e3ec7', 'DerivativeBytes': 2115680, 'AllNonMetadataAuthorDataExact': True, 'IndependentActualBlenderReadbackVerified': True, 'ExactChangedOnlyMetadataBytesDecoded': 180, 'IndependentMaskedFullDataSHA256': '04a7d9fadfe5f8923055623995cac384c447c03467b88a8c29dfbec0681fb221', 'ActualReopenProofSHA256': 'c22de4a87bf320a6027f68dc885a379375956e70b3b457b36a38cd0f15146cac'}, 'art/ocean_checkpoint_12/advanced_river_fish_original/models/Fish_RedBelliedPiranha_A/Fish_RedBelliedPiranha_A.blend': {'OriginalSHA256': 'db70eb223cd9a071f5e945b44f1ba2254dc95181c0b18a53d336c7994f891a76', 'OriginalBytes': 1345208, 'DerivativeSHA256': '23f5a08f07e2c5f6d418674e1fbbce19f28578347002fc9999ffed159eec2777', 'DerivativeBytes': 1345208, 'AllNonMetadataAuthorDataExact': True, 'IndependentActualBlenderReadbackVerified': True, 'ExactChangedOnlyMetadataBytesDecoded': 189, 'IndependentMaskedFullDataSHA256': 'f646722902e7a32549c84e883e41667680d6b872813665882b3a7f30f41c0ea4', 'ActualReopenProofSHA256': 'c22de4a87bf320a6027f68dc885a379375956e70b3b457b36a38cd0f15146cac'}, 'art/ocean_checkpoint_12/advanced_river_fish_original/models/Fish_SilverArowana_A/Fish_SilverArowana_A.blend': {'OriginalSHA256': '5ed6417bf8d41c58706075c228c0fb8a0755ea84a0d1c33fc4b66c4c0735f327', 'OriginalBytes': 1441996, 'DerivativeSHA256': '8070c84f06ac0d9a51bdcde7ef9602917cbb919c30a26e09a1fcb3f43e447098', 'DerivativeBytes': 1441996, 'AllNonMetadataAuthorDataExact': True, 'IndependentActualBlenderReadbackVerified': True, 'ExactChangedOnlyMetadataBytesDecoded': 184, 'IndependentMaskedFullDataSHA256': '5eab8f93159645909b9a361422c7a9c861f5fced6ffa781c27c3813bde818cef', 'ActualReopenProofSHA256': 'c22de4a87bf320a6027f68dc885a379375956e70b3b457b36a38cd0f15146cac'}}
ART12_ROPE_PROOF_SHA='12fce730dbaeeb07683bd9e455f6cd75513be2b19d1abfe4cec34658f58a4c6c'
ART12_ROPE_PROOF_PATH='art/ocean_checkpoint_12/ocean_import_readiness/IndependentMarineAdvancedAndRiver14ExactRawAndCurrentExhibitSourceProof.json'
ART12_OWNER_MANIFESTS={'art/ocean_checkpoint_12/marine_advanced_specialists/MARINE_ADVANCED_ART_DELIVERY_MANIFEST.json': '07227fd3141a78ace81f99d611811fe9335596b3b0054a347bba429222cef6a1', 'art/ocean_checkpoint_12/advanced_river_fish_original/ADVANCED_RIVER_7_EXACT_SOURCE_ART_MANIFEST.json': '8564b67437087adce81bdb8eef34bffd6cdcd7441fefa4bc13b69f32dacba136', 'art/ocean_checkpoint_12/advanced_river_fish_original/ADVANCED_RIVER_7_EXACT_TRANSFER_ALLOWLIST.json': '5756a477191dd7ab09bf09262018f62fe45935df10bc05d9de1f1984301ad407'}
ART12_DOC=json.loads((ROOT/'docs/overhaul/ART_CHECKPOINT_12_SUCCESSOR_MANIFEST.json').read_text())
# Exact approved additive third13 checkpoint (no live/native activation).
ART13_BASE='1285470a5e0a9a0ab9365af7dec9d92bc1483921'
ART13_PRIOR_ART12_SHA='8207163e06f706dd9644b8e493e7f2a1487d281a39b0c2bd6e9453b2a71a8e94'
ART13_PREFIX='art/ocean_checkpoint_13/'
ART13_WITNESS='ff5131c3c67ff42e4e88b6dd397ee42bbe3ef3b32140f3a8c750e02f0077931f'
ART13_CHECKPOINT_SHA='67a46a9ad73a1381b2b6bc40288e7c4d8f51ef5d157d26bb9db8e30632b7414c'
ART13_COUNT=347
ART13_BYTES=53793901
ART13_BASE_ART={'Files': 4503, 'Bytes': 1172969117, 'SHA256': 'fdba83734590e761127d6f70245510b0c8de93aacacba1cd6a439123ee8d7f52'}
ART13_BASE_SOURCE={'Files': 171, 'Bytes': 6312693, 'SHA256': '6fa708bb92c42b2f65c460ac02f63e48cdbb4b8d8f6ff6439be4616c245ba3b0'}
ART13_BASE_ASSET={'Files': 488, 'Bytes': 289012964, 'SHA256': '0ee9eb08abeb941d86850ee2bf471b4c5b6b0b6123fcbe72058530d033181d1c'}
ART13_BASE_EXTRA={'Files': 49, 'Bytes': 23928225, 'SHA256': '8cddbfb40d6df43e42025959088e57277fa72006b47b69bb7e77fb1a1cbcb32d'}
ART13_TEST_BASE={'tests/test_v12_audio_selection.py': {'SHA256': '1e45c1cc85d63a98784e33e24ae3be3e8589b432ff0ecdee720302ab7863cded', 'Bytes': 134209}, 'tests/test_v12_ui_selection.py': {'SHA256': '9f9c4ad7892510cdbdea3597252a7190b28995965b9b7b403242d7618306488c', 'Bytes': 202854}}
ART13_DERIVATIVE_PROOF_SHA='dbf2ceb9216747125e9beebf3cfcfe12447375d16d2eb98ae8bb5c25a61a2ab8'
ART13_DERIVATIVE_PROOF_PATH='art/ocean_checkpoint_13/proofs/THIRD13_FINAL_PORTABLE_DERIVATIVE_PROOF.json'
ART13_DERIVATIVE_ROWS={'art/ocean_checkpoint_13/open_ocean_fish_helm/models/Fish_Swordfish_A/Fish_Swordfish_A.blend': {'OriginalSHA256': 'a85ad79695cdebb4eb1c980d28d8df8ed7c80d96e7c70851df0f0651ef45f901', 'OriginalBytes': 1356949, 'DerivativeSHA256': '567968ca06fe2b0513b808c9d2a90253e65608c0b3145e82fd8a37eb112787fd', 'DerivativeBytes': 1356949, 'AllNonMetadataAuthorDataExact': True, 'IndependentActualBlenderReadbackVerified': True, 'ExactChangedOnlyMetadataBytesDecoded': 251, 'IndependentMaskedFullDataSHA256': 'fff5f34f9ce661fd6d1bc99f36936a310ef84f9142f3f9988d6980bcb36d2388', 'ActualReopenProofSHA256': 'f3b5d1b41b1cd3c689afd1a47da0204b5acec7c76fdee90bca45f4ae6973dd62'}, 'art/ocean_checkpoint_13/open_ocean_fish_helm/models/Fish_MahiMahi_A/Fish_MahiMahi_A.blend': {'OriginalSHA256': '4c1d21d7d0cf0e6ba12b8da71b090ef8e6dc6d5e240288c15f26ee782df90597', 'OriginalBytes': 1301989, 'DerivativeSHA256': 'f2a198928a7487f1230a5772b4fda42b16c00a4e4e9714eda85b08dce08a516e', 'DerivativeBytes': 1301989, 'AllNonMetadataAuthorDataExact': True, 'IndependentActualBlenderReadbackVerified': True, 'ExactChangedOnlyMetadataBytesDecoded': 247, 'IndependentMaskedFullDataSHA256': 'df48a474ae69a777fd537b865da1a778db4daf16fef15210403c110166606e80', 'ActualReopenProofSHA256': 'f3b5d1b41b1cd3c689afd1a47da0204b5acec7c76fdee90bca45f4ae6973dd62'}, 'art/ocean_checkpoint_13/open_ocean_fish_helm/models/Fish_AtlanticCod_A/Fish_AtlanticCod_A.blend': {'OriginalSHA256': '233a39b308be1ac201ec1e9061da1542da9494c2d8499c6e5bc22b2c0670468c', 'OriginalBytes': 1448189, 'DerivativeSHA256': '0bb9c918ec288b0da170489f6232973f4b043a66a130fc132cb36ec14a56c615', 'DerivativeBytes': 1448189, 'AllNonMetadataAuthorDataExact': True, 'IndependentActualBlenderReadbackVerified': True, 'ExactChangedOnlyMetadataBytesDecoded': 258, 'IndependentMaskedFullDataSHA256': '1d2da23f12a1ed6c1909802d056fb1e2f11d156781d59ef5f7a91cad7d8da1ad', 'ActualReopenProofSHA256': 'f3b5d1b41b1cd3c689afd1a47da0204b5acec7c76fdee90bca45f4ae6973dd62'}, 'art/ocean_checkpoint_13/open_ocean_fish_helm/models/Fish_Halibut_A/Fish_Halibut_A.blend': {'OriginalSHA256': 'fdd47b0d3bc14faef2fd55a6bef1faef7f2ff17007ae1d27ca70b5ad6c052a31', 'OriginalBytes': 1603293, 'DerivativeSHA256': 'eb455cc6e4e54039339e267cb263c8afbf9c7c7972f7c7a412595771792243af', 'DerivativeBytes': 1603293, 'AllNonMetadataAuthorDataExact': True, 'IndependentActualBlenderReadbackVerified': True, 'ExactChangedOnlyMetadataBytesDecoded': 244, 'IndependentMaskedFullDataSHA256': '2790911f80b1f754b6639281a50c2625de0c68c39ee9bdc87255cfe75c4353f0', 'ActualReopenProofSHA256': 'f3b5d1b41b1cd3c689afd1a47da0204b5acec7c76fdee90bca45f4ae6973dd62'}, 'art/ocean_checkpoint_13/open_ocean_fish_helm/models/Fish_Monkfish_A/Fish_Monkfish_A.blend': {'OriginalSHA256': '9fda5519683282cd09ab7d2f126bfefb014614ac4b314d34d88406c3dcdfe474', 'OriginalBytes': 1549381, 'DerivativeSHA256': '1a348bb823a2971f0a292f30fd355988572e6903d44086cf026e985af3794cd1', 'DerivativeBytes': 1549381, 'AllNonMetadataAuthorDataExact': True, 'IndependentActualBlenderReadbackVerified': True, 'ExactChangedOnlyMetadataBytesDecoded': 247, 'IndependentMaskedFullDataSHA256': '49b4658410d62591f8208ec944935dfd279695cc5a11de39045d3b96a0b2ef53', 'ActualReopenProofSHA256': 'f3b5d1b41b1cd3c689afd1a47da0204b5acec7c76fdee90bca45f4ae6973dd62'}, 'art/ocean_checkpoint_13/open_ocean_fish_helm/models/Fish_Porcupinefish_A/Fish_Porcupinefish_A.blend': {'OriginalSHA256': '4d87705a90d08b9c0b1ab1183f502752636866639ff24417b1dc8a6b2961d26e', 'OriginalBytes': 1415457, 'DerivativeSHA256': 'a0b19e5fbf8be8738ca98f2f011adc5bc788087539903aa9658df34a476d52b5', 'DerivativeBytes': 1415457, 'AllNonMetadataAuthorDataExact': True, 'IndependentActualBlenderReadbackVerified': True, 'ExactChangedOnlyMetadataBytesDecoded': 268, 'IndependentMaskedFullDataSHA256': 'bc615fc0396467fdcd1d5d3639dba71b31def02a61e1753695d6d026a1019d56', 'ActualReopenProofSHA256': 'f3b5d1b41b1cd3c689afd1a47da0204b5acec7c76fdee90bca45f4ae6973dd62'}, 'art/ocean_checkpoint_13/open_ocean_fish_helm/models/Fish_Boxfish_A/Fish_Boxfish_A.blend': {'OriginalSHA256': '2fd937da2ef6f9036c95c1f107ee7a351baecf03a0f5fcf4cd2391c93a0252b4', 'OriginalBytes': 1367937, 'DerivativeSHA256': 'bd0b40f331296502a39058f7ce6be50895d4662c6fcc22d69546222ebb0931be', 'DerivativeBytes': 1367937, 'AllNonMetadataAuthorDataExact': True, 'IndependentActualBlenderReadbackVerified': True, 'ExactChangedOnlyMetadataBytesDecoded': 244, 'IndependentMaskedFullDataSHA256': 'bd2ff0f52f00fcdbddb01d4882e3f49eebee8785b4c532c148da880046cdae17', 'ActualReopenProofSHA256': 'f3b5d1b41b1cd3c689afd1a47da0204b5acec7c76fdee90bca45f4ae6973dd62'}}
ART13_HELPER_PATH='art/ocean_checkpoint_13/open_ocean_fish_helm/source/verify_native_motion.py'
ART13_HELPER_ROW={'OriginalSHA256': 'f59d3b1461bf2956f2166beee24d21b8679060df383a1d521e7da71749dc27cf', 'OriginalBytes': 5257, 'DerivativeSHA256': '56b0281f468f0de8b44bbcdf82e5d0d9738e336f887996e22417abc056327b57', 'DerivativeBytes': 6069, 'OnlyLocalSourceLookupChanged': True, 'AllMotionAndValidationASTExactlyIdentical': True, 'ExactNumericRotationChecks': 11200, 'WrongOrMissingSourceFailsClosed': True, 'PinnedRuntimeSourceSHA256': 'c9ee877de0c80b6f7b79c56cd80028dbf223236bae05663195dbce5c373b1a7a', 'ExactIndependentPortableHelperProofSHA256': '186af4651ff6185485d68968cdcc896997fbfef11e5c195c8cf7d38602f1a913'}
ART13_TEXT_DERIVATIVES={'art/ocean_checkpoint_13/deep_sea_specialty/source/raw_gate.py': {'OriginalSHA256': 'e2741bb6f5187d98fc779d6c83cead07901033e504ede732017c8616c432546b', 'OriginalBytes': 5443, 'DerivativeSHA256': 'b78624956a4b49d0c44d6ad78b89f69a6fce53cda6ed61024f905244beb74dad', 'DerivativeBytes': 5442, 'WhitespaceOnlyChangedLines': [{'Line': 50, 'RemovedTrailingCharacters': 1}], 'IdenticalASTAndCompiledSemantics': True, 'OriginalFrozenUnchanged': True}, 'art/ocean_checkpoint_13/deep_sea_specialty/source/verify_eye_topology.py': {'OriginalSHA256': '4969db2790a4452d17210eeda5f4ccb1e3de06c8f35650016f9f0c5543908c0b', 'OriginalBytes': 4287, 'DerivativeSHA256': 'e16bf1fe975f999f4e75ebbfb74f4ae4db6a96dba1e5c17279f0aa734c9d2310', 'DerivativeBytes': 4285, 'WhitespaceOnlyChangedLines': [{'Line': 40, 'RemovedTrailingCharacters': 2}], 'IdenticalASTAndCompiledSemantics': True, 'OriginalFrozenUnchanged': True}}
ART13_ROPE_PROOF_SHA='2c1d5a93e27a0187c1145e4f804fa4a237c3b210c498ba5050f29afc39f3f7fb'
ART13_ROPE_PROOF_PATH='art/ocean_checkpoint_13/ocean_import_readiness/IndependentDeepMarineAndOpenOcean13ExactRawAndCurrentExhibitSourceProof.json'
ART13_OWNER_MANIFESTS={'art/ocean_checkpoint_13/deep_sea_specialty/DEEP_SEA_SIX_ACTUAL_SOURCE_DELIVERY_MANIFEST.json': '772cdc0cad99e887a577aed77dc10d40cb8fdcd2906e2674d26369af4ff015d5', 'art/ocean_checkpoint_13/open_ocean_fish_helm/reports/HELM_MARINE_FISH_FINAL_DELIVERY_MANIFEST.json': '4cb73455feea7172b9f481bfcd12f60c1076d2c1920e5f90dc2b4a49ca57880e', 'art/ocean_checkpoint_13/open_ocean_fish_helm_repo_safe/HELM_MARINE_REPO_SAFE_TRANSFER_189.json': '84d9149cd421e8ba65edd203bcfdb7b82e6a1e93ac8a3c3939345f68dc0d97c3'}
ART13_DOC=json.loads((ROOT/'docs/overhaul/ART_CHECKPOINT_13_SUCCESSOR_MANIFEST.json').read_text())

from helpers import owner_rounded_entry_miremaw_successor as runtime
RUNTIME_ROWS = runtime.read_successor(ROOT)
from helpers import owner_audio_media_successor as owner_media
OWNER_MEDIA_DOC, OWNER_MEDIA_ROWS = owner_media.read_successor(ROOT)
assert all(RUNTIME_ROWS[name] == row for name,row in OWNER_MEDIA_ROWS.items())


def art13_verify_deltas(doc,override=None):
    assert doc['BaseCommit']==ART13_BASE and doc['HistoricalArt12SuccessorSHA256']==ART13_PRIOR_ART12_SHA
    assert digest((ROOT/'docs/overhaul/ART_CHECKPOINT_12_SUCCESSOR_MANIFEST.json').read_bytes())==ART13_PRIOR_ART12_SHA
    x=doc['VerificationDeltas']
    assert all(set(r)=={'Path','BaseSHA256','BaseBytes','SHA256','Bytes','Reason'}for r in x)
    by={r['Path']:r for r in x};assert len(by)==len(x)==2 and set(by)==set(ART13_TEST_BASE)
    for p,r in by.items():
        assert (r['BaseSHA256'],r['BaseBytes'])==(ART13_TEST_BASE[p]['SHA256'],ART13_TEST_BASE[p]['Bytes']) and r['Reason'] and r['SHA256']!=r['BaseSHA256'],p
        data=override[p]if override and p in override else(ROOT/p).read_bytes()
        expected=runtime.current(RUNTIME_ROWS,p,r)
        assert (digest(data),len(data))==(expected['SHA256'],expected['Bytes']),p
    return by
ART13_VERIFIER=art13_verify_deltas(ART13_DOC)
def art13_current(path,old):
    if path not in ART13_VERIFIER:return old
    row=ART13_VERIFIER[path];assert (row['BaseSHA256'],row['BaseBytes'])==(old['SHA256'],old['Bytes']),path
    return runtime.current(RUNTIME_ROWS,path,row)


def art12_verify_deltas(doc,override=None):
    assert doc['BaseCommit']==ART12_BASE and doc['HistoricalArt11SuccessorSHA256']==ART12_PRIOR_ART11_SHA
    assert digest((ROOT/'docs/overhaul/ART_CHECKPOINT_11_SUCCESSOR_MANIFEST.json').read_bytes())==ART12_PRIOR_ART11_SHA
    x=doc['VerificationDeltas']
    assert all(set(r)=={'Path','BaseSHA256','BaseBytes','SHA256','Bytes','Reason'}for r in x)
    by={r['Path']:r for r in x};assert len(by)==len(x)==2 and set(by)==set(ART12_TEST_BASE)
    for p,r in by.items():
        assert (r['BaseSHA256'],r['BaseBytes'])==(ART12_TEST_BASE[p]['SHA256'],ART12_TEST_BASE[p]['Bytes']) and r['Reason'] and r['SHA256']!=r['BaseSHA256'],p
        data=override[p]if override and p in override else(ROOT/p).read_bytes()
        expected=art13_current(p,r)
        assert (digest(data),len(data))==(expected['SHA256'],expected['Bytes']),p
    return by
ART12_VERIFIER=art12_verify_deltas(ART12_DOC)
def art12_current(path,old):
    if path not in ART12_VERIFIER:return old
    row=ART12_VERIFIER[path];assert (row['BaseSHA256'],row['BaseBytes'])==(old['SHA256'],old['Bytes']),path
    return art13_current(path,row)


def art11_verify_deltas(doc,override=None):
    assert doc['BaseCommit']==ART11_BASE and doc['HistoricalArt10SuccessorSHA256']==ART11_PRIOR_ART10_SHA
    assert digest((ROOT/'docs/overhaul/ART_CHECKPOINT_10_SUCCESSOR_MANIFEST.json').read_bytes())==ART11_PRIOR_ART10_SHA
    x=doc['VerificationDeltas']
    assert all(set(r)=={'Path','BaseSHA256','BaseBytes','SHA256','Bytes','Reason'}for r in x)
    by={r['Path']:r for r in x};assert len(by)==len(x)==2 and set(by)==set(ART11_TEST_BASE)
    for p,r in by.items():
        assert (r['BaseSHA256'],r['BaseBytes'])==(ART11_TEST_BASE[p]['SHA256'],ART11_TEST_BASE[p]['Bytes']) and r['Reason'] and r['SHA256']!=r['BaseSHA256'],p
        data=override[p]if override and p in override else(ROOT/p).read_bytes()
        expected=art12_current(p,r)
        assert (digest(data),len(data))==(expected['SHA256'],expected['Bytes']),p
    return by
ART11_VERIFIER=art11_verify_deltas(ART11_DOC)
def art11_current(path,old):
    if path not in ART11_VERIFIER:return old
    row=ART11_VERIFIER[path];assert (row['BaseSHA256'],row['BaseBytes'])==(old['SHA256'],old['Bytes']),path
    return art12_current(path,row)


def art10_verify_deltas(doc,override=None):
    assert doc['BaseCommit']==ART10_BASE and doc['HistoricalConstructionSuccessorSHA256']==ART10_HISTORICAL_CONSTRUCTION_SHA and doc['HistoricalMultiFishSuccessorSHA256']==ART10_HISTORICAL_MULTIFISH_SHA
    assert digest((ROOT/'docs/overhaul/GRANULAR_CONSTRUCTION_SOURCE_SUCCESSOR_MANIFEST.json').read_bytes())==ART10_HISTORICAL_CONSTRUCTION_SHA
    assert digest((ROOT/'docs/overhaul/AQUARIUM_MULTIFISH_SUPPORT_SOURCE_SUCCESSOR_MANIFEST.json').read_bytes())==ART10_HISTORICAL_MULTIFISH_SHA
    x=doc['VerificationDeltas'];assert all(set(r)=={'Path','BaseSHA256','BaseBytes','SHA256','Bytes','Reason'}for r in x)
    by={r['Path']:r for r in x};assert len(by)==len(x)==2 and set(by)==set(ART10_TEST_BASE)
    for p,r in by.items():
        assert (r['BaseSHA256'],r['BaseBytes'])==(ART10_TEST_BASE[p]['SHA256'],ART10_TEST_BASE[p]['Bytes']) and r['Reason'] and r['SHA256']!=r['BaseSHA256'],p
        data=override[p] if override and p in override else (ROOT/p).read_bytes()
        expected=art11_current(p,r)
        assert (digest(data),len(data))==(expected['SHA256'],expected['Bytes']),p
    return by
ART10_VERIFIER=art10_verify_deltas(ART10_DOC)
def art10_current(path,old):
    if path not in ART10_VERIFIER:return runtime.current(RUNTIME_ROWS,path,old)
    row=ART10_VERIFIER[path]
    assert (row['BaseSHA256'],row['BaseBytes'])==(old['SHA256'],old['Bytes']),path
    return art11_current(path,row)

# Exact reviewed multi-fish and glass-support successor; source-only default off.
MULTI_BASE='7a85eafbd4aa8e50d27073702ee7de20982c5172'
MULTI_HISTORICAL_CONSTRUCTION_SHA='9b093e580b1be3a7f27a325d331eb52ed095b372a02dc842775c029983ed80d8'
MULTI_ISOLATED_TRANSFER_SHA='e52735c129d02f5d0bcb0f5441b9807ae8b4d4f71d9c5f94af82d7587d0402d8'
MULTI_PREIMAGE_WITNESS='0ce24315baa3bbac321ce67c684adcc640dbb59301104f67495f239f560b518c'
MULTI_TRANSFER_WITNESS='d6321fa47fb4ad4e80bd0f29dda6f1a525c4da5706672781698d568a2571bb43'
MULTI_BASE_SOURCE={'Files': 170, 'Bytes': 6250921, 'SHA256': '8f9ab2751038f1039648e325ceecfe065e958ce843965b53ac4223e1b319f494'}
MULTI_POST_SOURCE={'Files': 171, 'Bytes': 6312693, 'SHA256': '6fa708bb92c42b2f65c460ac02f63e48cdbb4b8d8f6ff6439be4616c245ba3b0'}
MULTI_BASE_ART={'Files': 1888, 'Bytes': 890609824, 'SHA256': 'c2c7f8f61d896e5e13a17decf5ed401fd372ebc49dc5e1aec9d907db292b0f95'}
MULTI_BASE_ASSET={'Files': 488, 'Bytes': 289012964, 'SHA256': '0ee9eb08abeb941d86850ee2bf471b4c5b6b0b6123fcbe72058530d033181d1c'}
MULTI_BASE_EXTRA={'Files': 49, 'Bytes': 23928225, 'SHA256': '8cddbfb40d6df43e42025959088e57277fa72006b47b69bb7e77fb1a1cbcb32d'}
MULTI_EXPECTED_PATHS=['docs/overhaul/GRANULAR_CONSTRUCTION_GLASS_SUPPORT_SUCCESSOR.json', 'docs/overhaul/MULTIFISH_GLASS_SUPPORT_HANDOFF.md', 'src/aquarium/AquariumCatalog.luau', 'src/aquarium/AquariumConstructionDomain.luau', 'src/aquarium/AquariumConstructionKitData.luau', 'src/aquarium/AquariumProfile.luau', 'src/aquarium/AquariumRules.luau', 'src/aquarium/AquariumTankOccupancy.luau', 'src/aquarium/LateAquariumGrowth.luau', 'src/aquarium/ProfileStore.luau', 'src/overhaul_ui/OverhaulUICollectionViewRules.luau', 'src/overhaul_ui/OverhaulUICollectionViews.luau', 'src/overhaul_ui/OverhaulUIController.luau', 'src/overhaul_ui/OverhaulUIModel.luau', 'src/overhaul_ui/OverhaulUIViews.luau', 'src/overhaul_world/AquariumExhibitPresentation.luau', 'src/overhaul_world/AquariumExhibitRules.luau', 'src/overhaul_world/WorldBuilder.luau', 'src/submarine/SubmarineClient.client.luau', 'tests/fixtures/v12_multifish_actual_weighted_mesh_envelopes.json', 'tests/test_aquarium_v12_foundation.luau', 'tests/test_v12_audio_selection.py', 'tests/test_v12_audit_profile_efficiency.luau', 'tests/test_v12_collection_ui.luau', 'tests/test_v12_collection_view_rules.luau', 'tests/test_v12_glass_support_dag_successor.luau', 'tests/test_v12_granular_construction_authority.luau', 'tests/test_v12_granular_construction_world.luau', 'tests/test_v12_multifish_occupancy.luau', 'tests/test_v12_ui_selection.py', 'tests/test_v12_world_presentation_runtime.luau', 'tools/generate_v12_construction_kit.py', 'tools/v12_deployment_manifest.json']
MULTI_NEW_PATHS=['docs/overhaul/GRANULAR_CONSTRUCTION_GLASS_SUPPORT_SUCCESSOR.json', 'docs/overhaul/MULTIFISH_GLASS_SUPPORT_HANDOFF.md', 'src/aquarium/AquariumTankOccupancy.luau', 'tests/fixtures/v12_multifish_actual_weighted_mesh_envelopes.json', 'tests/test_v12_glass_support_dag_successor.luau', 'tests/test_v12_multifish_occupancy.luau']
MULTI_NEW_SOURCE=['src/aquarium/AquariumTankOccupancy.luau']
MULTI_TEST_BASE={'tests/test_v12_audio_selection.py': {'SHA256': '62d5d8c37449839f4392af80d08d730178577a5507bfc4e7d42dbeb76217d3f0', 'Bytes': 70290}, 'tests/test_v12_ui_selection.py': {'SHA256': '742dac60a444e7f4bd47cb7f2c4dc95119446f254b3815bdb0da36ea38509216', 'Bytes': 139414}}
MULTI_EXPECTED_PATHS=set(MULTI_EXPECTED_PATHS)
MULTI_NEW_PATHS=set(MULTI_NEW_PATHS)
MULTI_NEW_SOURCE=set(MULTI_NEW_SOURCE)
MULTI_DOC=json.loads((ROOT/"docs/overhaul/AQUARIUM_MULTIFISH_SUPPORT_SOURCE_SUCCESSOR_MANIFEST.json").read_text())

def exact_multifish(doc,override=None):
    assert set(doc)=={'BaseCommit','HistoricalConstructionSuccessorSHA256','IsolatedTransferManifestSHA256','Scope','BaseSourceTree','CurrentSourceTree','BaseAssetTree','BaseArtTree','BaseExtraMediaTree','ExactPreimageWitnessSHA256','ExactTransferWitnessSHA256','NativeEnabled','NativeStudioVerified','Files'}
    assert doc['BaseCommit']==MULTI_BASE and doc['HistoricalConstructionSuccessorSHA256']==MULTI_HISTORICAL_CONSTRUCTION_SHA and doc['IsolatedTransferManifestSHA256']==MULTI_ISOLATED_TRANSFER_SHA and doc['Scope']
    assert digest((ROOT/'docs/overhaul/GRANULAR_CONSTRUCTION_SOURCE_SUCCESSOR_MANIFEST.json').read_bytes())==MULTI_HISTORICAL_CONSTRUCTION_SHA
    assert doc['BaseSourceTree']==MULTI_BASE_SOURCE and doc['CurrentSourceTree']==MULTI_POST_SOURCE and doc['BaseAssetTree']==MULTI_BASE_ASSET and doc['BaseArtTree']==MULTI_BASE_ART and doc['BaseExtraMediaTree']==MULTI_BASE_EXTRA
    assert doc['ExactPreimageWitnessSHA256']==MULTI_PREIMAGE_WITNESS and doc['ExactTransferWitnessSHA256']==MULTI_TRANSFER_WITNESS and doc['NativeEnabled'] is False and doc['NativeStudioVerified'] is False
    rows={r['Path']:r for r in doc['Files']};assert len(rows)==len(doc['Files']) and set(rows)==MULTI_EXPECTED_PATHS
    assert {p for p,r in rows.items()if r['BaseSHA256']is None}==MULTI_NEW_PATHS and {p for p in MULTI_NEW_PATHS if p.startswith('src/')}==MULTI_NEW_SOURCE
    pre=hashlib.sha256();transfer=hashlib.sha256()
    for p,r in sorted(rows.items()):
        assert not p.startswith(('assets/','art/','archive/')) and set(r)=={'Path','BaseSHA256','BaseBytes','SHA256','Bytes','Reason'}and r['Reason']
        assert Path(p).as_posix()==p and '..'not in Path(p).parts and '\\'not in p
        assert (r['BaseSHA256'] is None)==(r['BaseBytes']is None) and r['SHA256']!=r['BaseSHA256']
        prefix=p.encode()+b'\0'+(r['BaseSHA256']or '-').encode()+b'\0'+(str(r['BaseBytes'])if r['BaseBytes']is not None else '-').encode()
        pre.update(prefix+b'\n')
        if p in MULTI_TEST_BASE:assert (r['BaseSHA256'],r['BaseBytes'])==(MULTI_TEST_BASE[p]['SHA256'],MULTI_TEST_BASE[p]['Bytes'])
        else:transfer.update(prefix+b'\0'+r['SHA256'].encode()+b'\0'+str(r['Bytes']).encode()+b'\n')
        f=ROOT/p;assert f.is_file()and not f.is_symlink()and f.resolve().is_relative_to(ROOT)
        actual=override[p]if override and p in override else f.read_bytes()
        expected=art10_current(p,r)
        assert (digest(actual),len(actual))==(expected['SHA256'],expected['Bytes']),p
    assert pre.hexdigest()==MULTI_PREIMAGE_WITNESS and transfer.hexdigest()==MULTI_TRANSFER_WITNESS
    config=override['src/aquarium/AquariumConstructionNativeConfig.luau']if override and 'src/aquarium/AquariumConstructionNativeConfig.luau'in override else (ROOT/'src/aquarium/AquariumConstructionNativeConfig.luau').read_bytes()
    assert b'return table.freeze({Enabled=false})'in config and b'Enabled=true'not in config
    return rows
MULTI_ROWS=exact_multifish(MULTI_DOC)
def multi_current(path,old):
    if path not in MULTI_ROWS:return runtime.current(RUNTIME_ROWS,path,old)
    row=MULTI_ROWS[path];assert (row['BaseSHA256'],row['BaseBytes'])==(old['SHA256'],old['Bytes']),path
    return art10_current(path,row)


def exact_construction(doc,override=None):
    assert set(doc)=={'BaseCommit','HistoricalArt09SuccessorSHA256','IsolatedTransferManifestSHA256','Scope','BaseSourceTree','CurrentSourceTree','BaseAssetTree','BaseArtTree','BaseExtraMediaTree','ExactPreimageWitnessSHA256','ExactTransferWitnessSHA256','NativeEnabled','NativeStudioVerified','Files'}
    assert doc['BaseCommit']==CONSTRUCTION_BASE and doc['HistoricalArt09SuccessorSHA256']==CONSTRUCTION_HISTORICAL_ART09_SHA and doc['IsolatedTransferManifestSHA256']==CONSTRUCTION_ISOLATED_TRANSFER_SHA and doc['Scope']
    assert digest((ROOT/'docs/overhaul/ART_CHECKPOINT_09_SUCCESSOR_MANIFEST.json').read_bytes())==CONSTRUCTION_HISTORICAL_ART09_SHA
    assert doc['BaseSourceTree']==CONSTRUCTION_BASE_SOURCE and doc['CurrentSourceTree']==CONSTRUCTION_POST_SOURCE and doc['BaseAssetTree']==CONSTRUCTION_BASE_ASSET and doc['BaseArtTree']==CONSTRUCTION_BASE_ART and doc['BaseExtraMediaTree']==CONSTRUCTION_BASE_EXTRA
    assert doc['ExactPreimageWitnessSHA256']==CONSTRUCTION_PREIMAGE_WITNESS and doc['ExactTransferWitnessSHA256']==CONSTRUCTION_TRANSFER_WITNESS and doc['NativeEnabled'] is False and doc['NativeStudioVerified'] is False
    rows={r['Path']:r for r in doc['Files']};assert len(rows)==len(doc['Files']) and set(rows)==CONSTRUCTION_EXPECTED_PATHS
    assert {p for p,r in rows.items() if r['BaseSHA256'] is None}==CONSTRUCTION_NEW_PATHS
    assert {p for p in CONSTRUCTION_NEW_PATHS if p.startswith('src/')}==CONSTRUCTION_NEW_SOURCE
    pre=hashlib.sha256();transfer=hashlib.sha256()
    for p,r in sorted(rows.items()):
        assert not p.startswith(('assets/','art/','archive/')) and set(r)=={'Path','BaseSHA256','BaseBytes','SHA256','Bytes','Reason'} and r['Reason']
        assert Path(p).as_posix()==p and '..' not in Path(p).parts and '\\' not in p
        assert (r['BaseSHA256'] is None)==(r['BaseBytes'] is None) and r['SHA256']!=r['BaseSHA256']
        prefix=p.encode()+b'\0'+(r['BaseSHA256']or '-').encode()+b'\0'+(str(r['BaseBytes']) if r['BaseBytes'] is not None else '-').encode()
        pre.update(prefix+b'\n')
        if p in CONSTRUCTION_TEST_BASE:
            assert (r['BaseSHA256'],r['BaseBytes'])==(CONSTRUCTION_TEST_BASE[p]['SHA256'],CONSTRUCTION_TEST_BASE[p]['Bytes'])
        else:
            transfer.update(prefix+b'\0'+r['SHA256'].encode()+b'\0'+str(r['Bytes']).encode()+b'\n')
        f=ROOT/p;assert f.is_file() and not f.is_symlink() and f.resolve().is_relative_to(ROOT)
        data=override[p] if override and p in override else f.read_bytes()
        expected=multi_current(p,r)
        assert (digest(data),len(data))==(expected['SHA256'],expected['Bytes']),p
        if p=='src/aquarium/AquariumConstructionNativeConfig.luau':
            assert b'return table.freeze({Enabled=false})' in data and b'Enabled=true' not in data
    assert pre.hexdigest()==CONSTRUCTION_PREIMAGE_WITNESS and transfer.hexdigest()==CONSTRUCTION_TRANSFER_WITNESS
    return rows
CONSTRUCTION_ROWS=exact_construction(CONSTRUCTION_DOC)
def construction_current(path,old):
    if path not in CONSTRUCTION_ROWS:return multi_current(path,old)
    row=CONSTRUCTION_ROWS[path];assert (row['BaseSHA256'],row['BaseBytes'])==(old['SHA256'],old['Bytes']),path
    return multi_current(path,row)
def construction_prior_sources():
    # Only the exact ledger-verified new source files are removed when
    # reconstructing older milestones. No unknown source/addition is ignored.
    return [p for p in (ROOT/'src').rglob('*') if p.is_file() and p.relative_to(ROOT).as_posix() not in CONSTRUCTION_NEW_SOURCE|MULTI_NEW_SOURCE|runtime.NEW_SOURCE]



def observe_art08():
    # Inspect actual bytes once. No phantom paths, symlinks or generated cache
    # exceptions inside the new checkpoint; previous tree policy preserved.
    observed={};models={}
    private=re.compile(rb'/workspace/|/home/agent/|libfile_[A-Za-z0-9_-]+|[Ss]entinel_[A-Za-z0-9_]+|sandbox:/|ccarenv_|[.]codex/|personal-root:v[0-9]+|file_000[0-9A-Za-z]{8,}|chatgpt[.]com/(?:c|share)/|(?:ghp_|github_pat_)[A-Za-z0-9_]{10,}')
    for f in (ROOT/'art').rglob('*'):
        relative=f.relative_to(ROOT).as_posix()
        if relative.startswith((ART08_PREFIX,ART09_PREFIX,ART10_PREFIX,ART11_PREFIX,ART12_PREFIX,ART13_PREFIX)):assert not f.is_symlink(),relative
        if not f.is_file() or ('__pycache__' in f.parts and f.suffix=='.pyc' and not relative.startswith((ART08_PREFIX,ART09_PREFIX,ART10_PREFIX,ART11_PREFIX,ART12_PREFIX,ART13_PREFIX))):continue
        assert not f.is_symlink() and f.resolve().is_relative_to(ROOT),relative
        data=f.read_bytes();observed[relative]=(digest(data),len(data))
        if relative in runtime.NEW_ART:
            # This is only an exact new approved source-art path. Actual live
            # bytes, immutable predecessor and private/raw safety checks are
            # required; no directory/prefix exemption for unknown additions.
            assert runtime.predecessor(RUNTIME_ROWS, relative, digest(data), len(data)) == (None, None), relative
            assert not private.search(data), relative
            if f.suffix=='.glb':
                assert data[:4]==b'glTF' and struct.unpack_from('<I',data,4)[0]==2 and struct.unpack_from('<I',data,8)[0]==len(data)
                length=struct.unpack_from('<I',data,12)[0];assert data[16:20]==b'JSON';gltf=json.loads(data[20:20+length]);acc=gltf['accessors'];counts=[]
                for mesh in gltf['meshes']:
                    triangles=0
                    for primitive in mesh['primitives']:
                        assert primitive.get('mode',4)==4
                        n=acc[primitive['indices']]['count'] if 'indices' in primitive else acc[primitive['attributes']['POSITION']]['count']
                        assert n%3==0;triangles+=n//3
                    counts.append(triangles)
                assert counts and max(counts)<20000,relative
            del observed[relative]
            continue
        if relative.startswith((ART08_PREFIX,ART09_PREFIX,ART10_PREFIX,ART11_PREFIX,ART12_PREFIX,ART13_PREFIX)):
            assert not private.search(data),relative
            if f.suffix=='.glb':
                assert data[:4]==b'glTF' and struct.unpack_from('<I',data,4)[0]==2 and struct.unpack_from('<I',data,8)[0]==len(data)
                n=struct.unpack_from('<I',data,12)[0];assert data[16:20]==b'JSON';g=json.loads(data[20:20+n]);acc=g['accessors'];triangles=[]
                for mesh in g['meshes']:
                    total=0
                    for primitive in mesh['primitives']:
                        assert primitive.get('mode',4)==4
                        count=acc[primitive['indices']]['count'] if 'indices' in primitive else acc[primitive['attributes']['POSITION']]['count']
                        assert count%3==0;total+=count//3
                    triangles.append(total)
                assert triangles and max(triangles)<20000,relative
                models[relative]={'Triangles':sum(triangles),'MaxIndividualMeshTriangles':max(triangles),'MeshCount':len(triangles)}
    return observed,models





ART13_FULL_OBSERVED,ART_ALL_MODELS=observe_art08()
ART13_MODELS={p:r for p,r in ART_ALL_MODELS.items() if p.startswith(ART13_PREFIX)}
def exact_art13(doc,observed=ART13_FULL_OBSERVED,verify_override=None):
    assert set(doc)=={'BaseCommit','HistoricalArt12SuccessorSHA256','Scope','BaseSourceTree','BaseAssetTree','BaseArtTree','BaseExtraMediaTree','ExactAddedArtWitnessSHA256','ExactAddedFileCount','ExactAddedBytes','CheckpointManifestSHA256','AddedArtFiles','VerificationDeltas','NativeStudioVerified','GameplayActivated'}
    assert doc['BaseCommit']==ART13_BASE and doc['HistoricalArt12SuccessorSHA256']==ART13_PRIOR_ART12_SHA and doc['Scope']
    assert doc['BaseSourceTree']==ART13_BASE_SOURCE and doc['BaseAssetTree']==ART13_BASE_ASSET and doc['BaseArtTree']==ART13_BASE_ART and doc['BaseExtraMediaTree']==ART13_BASE_EXTRA
    assert doc['NativeStudioVerified'] is False and doc['GameplayActivated'] is False
    assert (doc['ExactAddedArtWitnessSHA256'],doc['ExactAddedFileCount'],doc['ExactAddedBytes'],doc['CheckpointManifestSHA256'])==(ART13_WITNESS,ART13_COUNT,ART13_BYTES,ART13_CHECKPOINT_SHA)
    added={r['Path']:r for r in doc['AddedArtFiles']};assert len(added)==len(doc['AddedArtFiles'])==ART13_COUNT and set(added)=={p for p in observed if p.startswith(ART13_PREFIX)}
    witness=hashlib.sha256();size=0
    for p,r in sorted(added.items()):
        assert set(r)=={'Path','SHA256','Bytes'} and Path(p).as_posix()==p and p.startswith(ART13_PREFIX)and '..'not in Path(p).parts and '\\'not in p
        assert observed.get(p)==(r['SHA256'],r['Bytes']),p
        witness.update(p.encode()+b'\0'+r['SHA256'].encode()+b'\0'+str(r['Bytes']).encode()+b'\n');size+=r['Bytes']
    assert witness.hexdigest()==ART13_WITNESS and size==ART13_BYTES
    assert added[ART13_PREFIX+'MANIFEST.json']['SHA256']==ART13_CHECKPOINT_SHA
    old=hashlib.sha256();n=total=0
    for p,(h,l) in sorted(observed.items()):
        if p in added:continue
        old.update(p.encode()+b'\0'+h.encode()+b'\n');n+=1;total+=l
    assert {'Files':n,'Bytes':total,'SHA256':old.hexdigest()}==ART13_BASE_ART
    return added,art13_verify_deltas(doc,verify_override)
ART13_ADDED,_art13_deltas=exact_art13(ART13_DOC);assert _art13_deltas==ART13_VERIFIER
# Historical art12 verifier receives the reconstructed actual complete previous tree.
ART12_FULL_OBSERVED={p:r for p,r in ART13_FULL_OBSERVED.items() if p not in ART13_ADDED}
def verify_art13_current_reef_source():
    m=json.loads((ROOT/(ART13_PREFIX+'MANIFEST.json')).read_text())
    assert m['ActualAcceptedGenuineFamiliesOrSystems']==13 and m['ActualNewRawGLBCount']==39 and m['NativeStudioVerified'] is False and m['GameplayActivated'] is False
    assert m['ActualAuthoredRawLoops']==273 and m['ActualCurrentExhibitWeightedPoses']==19968 and m['ActualWeightedVertexEvaluations']==131458048
    assert max(x['MaxIndividualMeshTriangles'] for x in ART13_MODELS.values())==m['MaxIndividualNewMeshTriangles']==8280
    raw={r['Path']:r for r in m['Models']};assert len(raw)==len(m['Models'])==39 and set(raw)==set(ART13_MODELS)
    assert {r['Path']:{k:r[k]for k in ('Triangles','MaxIndividualMeshTriangles','MeshCount')}for r in m['Models']}==ART13_MODELS
    families={}
    for p,r in raw.items():
        assert p.startswith(ART13_PREFIX) and r['NativeVerified'] is False and r['ActualSkins']==1 and r['ActualClips']==7
        t=families.setdefault(r['ModelKey'],set());assert r['Tier']not in t;t.add(r['Tier'])
        glb=(ROOT/p).read_bytes();size=struct.unpack_from('<I',glb,12)[0];g=json.loads(glb[20:20+size])
        assert len(g['skins'])==r['ActualSkins'] and len(g['animations'])==r['ActualClips'] and len(g['skins'][0]['joints'])==r['ActualBones']
        assert not any('uri'in b for b in g['buffers'])
    assert len(families)==13 and all(x=={0,1,2}for x in families.values())
    assert len({r['CommonName'].casefold()for r in raw.values()})==13
    assert all(r['OriginalArtistDisplayName']==r['CommonName'] or (r['ModelKey'],r['OriginalArtistDisplayName'],r['CommonName'])==('Fish_AtlanticCod_A','Atlantic Cod','Cod')for r in raw.values())
    allfiles={r['Path']:r for r in m['Files']};assert len(allfiles)==len(m['Files'])==ART13_COUNT-1 and set(allfiles)==set(ART13_ADDED)-{ART13_PREFIX+'MANIFEST.json'}
    derivatives={p:r for p,r in allfiles.items()if 'EditableMasterMetadataOnlyDerivative'in r}
    assert set(derivatives)==set(ART13_DERIVATIVE_ROWS) and len(derivatives)==7
    assert {p for p,r in allfiles.items()if 'PortableProofHelperLookupOnlyDerivative'in r}=={ART13_HELPER_PATH}
    assert {p for p,r in allfiles.items()if 'WhitespaceOnlyProofScriptDerivative'in r}==set(ART13_TEXT_DERIVATIVES)and len(ART13_TEXT_DERIVATIVES)==2
    for p,r in allfiles.items():
        assert r['NativeVerified'] is False and (r['SHA256'],r['Bytes'])==(ART13_ADDED[p]['SHA256'],ART13_ADDED[p]['Bytes']),p
        if p in derivatives:
            x=ART13_DERIVATIVE_ROWS[p];assert r['EditableMasterMetadataOnlyDerivative']==x and (r['OriginalSourceSHA256'],r['OriginalSourceBytes'])==(x['OriginalSHA256'],x['OriginalBytes'])and (r['SHA256'],r['Bytes'])==(x['DerivativeSHA256'],x['DerivativeBytes'])
            assert x['AllNonMetadataAuthorDataExact'] is True and x['IndependentActualBlenderReadbackVerified'] is True
        elif p==ART13_HELPER_PATH:
            x=ART13_HELPER_ROW;assert r['PortableProofHelperLookupOnlyDerivative']==x and (r['OriginalSourceSHA256'],r['OriginalSourceBytes'])==(x['OriginalSHA256'],x['OriginalBytes'])and (r['SHA256'],r['Bytes'])==(x['DerivativeSHA256'],x['DerivativeBytes'])
            assert x['OnlyLocalSourceLookupChanged'] and x['AllMotionAndValidationASTExactlyIdentical'] and x['ExactNumericRotationChecks']==11200 and x['WrongOrMissingSourceFailsClosed']
        elif p in ART13_TEXT_DERIVATIVES:
            x=ART13_TEXT_DERIVATIVES[p];assert r['WhitespaceOnlyProofScriptDerivative']==x and (r['OriginalSourceSHA256'],r['OriginalSourceBytes'])==(x['OriginalSHA256'],x['OriginalBytes'])and (r['SHA256'],r['Bytes'])==(x['DerivativeSHA256'],x['DerivativeBytes'])
            assert x['IdenticalASTAndCompiledSemantics'] and x['OriginalFrozenUnchanged'] and len(x['WhitespaceOnlyChangedLines'])==1
        else:assert (r['OriginalSourceSHA256'],r['OriginalSourceBytes'])==(r['SHA256'],r['Bytes']),p
    assert digest((ROOT/ART13_DERIVATIVE_PROOF_PATH).read_bytes())==ART13_DERIVATIVE_PROOF_SHA==m['ExactEditableMasterMetadataOnlyProofSHA256']
    assert digest((ROOT/ART13_ROPE_PROOF_PATH).read_bytes())==ART13_ROPE_PROOF_SHA==m['ExactIndependentCurrentExhibitSourceProofSHA256']
    rp=json.loads((ROOT/ART13_ROPE_PROOF_PATH).read_text());assert rp['SourceOnly'] and rp['NativeStudioVerified'] is False and rp['NoGameplayCatalogStatsSpawnOrLootChange']
    assert (rp['Families'],rp['ExactRawVariants'],rp['ActualAuthoredRawLoops'],rp['ActualCurrentExhibitPoseEvaluations'],rp['ActualWeightedVertexEvaluations'],rp['ActualMaxSingleMeshTriangles'])==(13,39,273,19968,131458048,8280)
    observed={r['SHA256'] for pack in rp['Packs'] for family in pack['Families'] for r in family['Variants']}
    assert len(observed)==39 and observed=={r['SHA256']for r in raw.values()}
    assert {p:r['SHA256']for p,r in allfiles.items()if p in ART13_OWNER_MANIFESTS}==ART13_OWNER_MANIFESTS
    assert all(digest((ROOT/p).read_bytes())==h for p,h in ART13_OWNER_MANIFESTS.items())
    assert ART13_BASE_SOURCE==ART12_BASE_SOURCE and ART13_BASE_ASSET==ART12_BASE_ASSET and ART13_BASE_EXTRA==ART12_BASE_EXTRA
    assert rp['ExactCurrentSourceMotionSHA256']==digest((ROOT/'src/subcapture/CreatureMotion.luau').read_bytes())
verify_art13_current_reef_source()

ART12_MODELS={p:r for p,r in ART_ALL_MODELS.items() if p.startswith(ART12_PREFIX)}
def exact_art12(doc,observed=ART12_FULL_OBSERVED,verify_override=None):
    assert set(doc)=={'BaseCommit','HistoricalArt11SuccessorSHA256','Scope','BaseSourceTree','BaseAssetTree','BaseArtTree','BaseExtraMediaTree','ExactAddedArtWitnessSHA256','ExactAddedFileCount','ExactAddedBytes','CheckpointManifestSHA256','AddedArtFiles','VerificationDeltas','NativeStudioVerified','GameplayActivated'}
    assert doc['BaseCommit']==ART12_BASE and doc['HistoricalArt11SuccessorSHA256']==ART12_PRIOR_ART11_SHA and doc['Scope']
    assert doc['BaseSourceTree']==ART12_BASE_SOURCE and doc['BaseAssetTree']==ART12_BASE_ASSET and doc['BaseArtTree']==ART12_BASE_ART and doc['BaseExtraMediaTree']==ART12_BASE_EXTRA
    assert doc['NativeStudioVerified'] is False and doc['GameplayActivated'] is False
    assert (doc['ExactAddedArtWitnessSHA256'],doc['ExactAddedFileCount'],doc['ExactAddedBytes'],doc['CheckpointManifestSHA256'])==(ART12_WITNESS,ART12_COUNT,ART12_BYTES,ART12_CHECKPOINT_SHA)
    added={r['Path']:r for r in doc['AddedArtFiles']};assert len(added)==len(doc['AddedArtFiles'])==ART12_COUNT and set(added)=={p for p in observed if p.startswith(ART12_PREFIX)}
    witness=hashlib.sha256();size=0
    for p,r in sorted(added.items()):
        assert set(r)=={'Path','SHA256','Bytes'} and Path(p).as_posix()==p and p.startswith(ART12_PREFIX)and '..'not in Path(p).parts and '\\'not in p
        assert observed.get(p)==(r['SHA256'],r['Bytes']),p
        witness.update(p.encode()+b'\0'+r['SHA256'].encode()+b'\0'+str(r['Bytes']).encode()+b'\n');size+=r['Bytes']
    assert witness.hexdigest()==ART12_WITNESS and size==ART12_BYTES
    assert added[ART12_PREFIX+'MANIFEST.json']['SHA256']==ART12_CHECKPOINT_SHA
    old=hashlib.sha256();n=total=0
    for p,(h,l) in sorted(observed.items()):
        if p in added:continue
        old.update(p.encode()+b'\0'+h.encode()+b'\n');n+=1;total+=l
    assert {'Files':n,'Bytes':total,'SHA256':old.hexdigest()}==ART12_BASE_ART
    return added,art12_verify_deltas(doc,verify_override)
ART12_ADDED,_art12_deltas=exact_art12(ART12_DOC);assert _art12_deltas==ART12_VERIFIER
# Historical art11 verifier receives the reconstructed actual complete previous tree.
ART11_FULL_OBSERVED={p:r for p,r in ART12_FULL_OBSERVED.items() if p not in ART12_ADDED}
def verify_art12_current_reef_source():
    m=json.loads((ROOT/(ART12_PREFIX+'MANIFEST.json')).read_text())
    assert m['ActualAcceptedGenuineFamiliesOrSystems']==14 and m['ActualNewRawGLBCount']==42 and m['NativeStudioVerified'] is False and m['GameplayActivated'] is False
    assert m['ActualAuthoredRawLoops']==294 and m['ActualCurrentExhibitWeightedPoses']==21504 and m['ActualWeightedVertexEvaluations']==174269952
    assert max(x['MaxIndividualMeshTriangles'] for x in ART12_MODELS.values())==m['MaxIndividualNewMeshTriangles']==7272
    raw={r['Path']:r for r in m['Models']};assert len(raw)==len(m['Models'])==42 and set(raw)==set(ART12_MODELS)
    assert {r['Path']:{k:r[k]for k in ('Triangles','MaxIndividualMeshTriangles','MeshCount')}for r in m['Models']}==ART12_MODELS
    families={}
    for p,r in raw.items():
        assert p.startswith(ART12_PREFIX) and r['NativeVerified'] is False and r['ActualSkins']==1 and r['ActualClips']==7
        t=families.setdefault(r['ModelKey'],set());assert r['Tier']not in t;t.add(r['Tier'])
        glb=(ROOT/p).read_bytes();size=struct.unpack_from('<I',glb,12)[0];g=json.loads(glb[20:20+size])
        assert len(g['skins'])==r['ActualSkins'] and len(g['animations'])==r['ActualClips'] and len(g['skins'][0]['joints'])==r['ActualBones']
        assert not any('uri'in b for b in g['buffers'])
    assert len(families)==14 and all(x=={0,1,2}for x in families.values())
    assert len({r['CommonName'].casefold()for r in raw.values()})==14
    allfiles={r['Path']:r for r in m['Files']};assert len(allfiles)==len(m['Files'])==ART12_COUNT-1 and set(allfiles)==set(ART12_ADDED)-{ART12_PREFIX+'MANIFEST.json'}
    derivatives={p:r for p,r in allfiles.items()if 'EditableMasterMetadataOnlyDerivative'in r}
    assert set(derivatives)==set(ART12_DERIVATIVE_ROWS) and len(derivatives)==14
    for p,r in allfiles.items():
        assert r['NativeVerified'] is False and (r['SHA256'],r['Bytes'])==(ART12_ADDED[p]['SHA256'],ART12_ADDED[p]['Bytes']),p
        if p in derivatives:
            x=ART12_DERIVATIVE_ROWS[p];assert r['EditableMasterMetadataOnlyDerivative']==x and (r['OriginalSourceSHA256'],r['OriginalSourceBytes'])==(x['OriginalSHA256'],x['OriginalBytes'])and (r['SHA256'],r['Bytes'])==(x['DerivativeSHA256'],x['DerivativeBytes'])
            assert x['AllNonMetadataAuthorDataExact'] is True and x['IndependentActualBlenderReadbackVerified'] is True
        else:assert (r['OriginalSourceSHA256'],r['OriginalSourceBytes'])==(r['SHA256'],r['Bytes']),p
    assert digest((ROOT/ART12_DERIVATIVE_PROOF_PATH).read_bytes())==ART12_DERIVATIVE_PROOF_SHA==m['ExactEditableMasterMetadataOnlyProofSHA256']
    assert digest((ROOT/ART12_ROPE_PROOF_PATH).read_bytes())==ART12_ROPE_PROOF_SHA==m['ExactIndependentCurrentExhibitSourceProofSHA256']
    rp=json.loads((ROOT/ART12_ROPE_PROOF_PATH).read_text());assert rp['SourceOnly'] and rp['NativeStudioVerified'] is False and rp['NoGameplayCatalogStatsSpawnOrLootChange']
    assert (rp['Families'],rp['ExactRawVariants'],rp['ActualAuthoredRawLoops'],rp['ActualCurrentExhibitPoseEvaluations'],rp['ActualWeightedVertexEvaluations'],rp['ActualMaxSingleMeshTriangles'])==(14,42,294,21504,174269952,7272)
    observed={r['SHA256'] for pack in rp['Packs'] for family in pack['Families'] for r in family['Variants']}
    assert len(observed)==42 and observed=={r['SHA256']for r in raw.values()}
    assert {p:r['SHA256']for p,r in allfiles.items()if p in ART12_OWNER_MANIFESTS}==ART12_OWNER_MANIFESTS
    assert all(digest((ROOT/p).read_bytes())==h for p,h in ART12_OWNER_MANIFESTS.items())
    assert ART12_BASE_SOURCE==ART11_BASE_SOURCE and ART12_BASE_ASSET==ART11_BASE_ASSET and ART12_BASE_EXTRA==ART11_BASE_EXTRA
    assert rp['ExactCurrentSourceMotionSHA256']==digest((ROOT/'src/subcapture/CreatureMotion.luau').read_bytes())
verify_art12_current_reef_source()

ART11_MODELS={p:r for p,r in ART_ALL_MODELS.items() if p.startswith(ART11_PREFIX)}
def exact_art11(doc,observed=ART11_FULL_OBSERVED,verify_override=None):
    assert set(doc)=={'BaseCommit','HistoricalArt10SuccessorSHA256','Scope','BaseSourceTree','BaseAssetTree','BaseArtTree','BaseExtraMediaTree','ExactAddedArtWitnessSHA256','ExactAddedFileCount','ExactAddedBytes','CheckpointManifestSHA256','AddedArtFiles','VerificationDeltas','NativeStudioVerified','GameplayActivated'}
    assert doc['BaseCommit']==ART11_BASE and doc['HistoricalArt10SuccessorSHA256']==ART11_PRIOR_ART10_SHA and doc['Scope']
    assert doc['BaseSourceTree']==ART11_BASE_SOURCE and doc['BaseAssetTree']==ART11_BASE_ASSET and doc['BaseArtTree']==ART11_BASE_ART and doc['BaseExtraMediaTree']==ART11_BASE_EXTRA
    assert doc['NativeStudioVerified'] is False and doc['GameplayActivated'] is False
    assert (doc['ExactAddedArtWitnessSHA256'],doc['ExactAddedFileCount'],doc['ExactAddedBytes'],doc['CheckpointManifestSHA256'])==(ART11_WITNESS,ART11_COUNT,ART11_BYTES,ART11_CHECKPOINT_SHA)
    added={r['Path']:r for r in doc['AddedArtFiles']};assert len(added)==len(doc['AddedArtFiles'])==ART11_COUNT and set(added)=={p for p in observed if p.startswith(ART11_PREFIX)}
    witness=hashlib.sha256();size=0
    for p,r in sorted(added.items()):
        assert set(r)=={'Path','SHA256','Bytes'} and Path(p).as_posix()==p and p.startswith(ART11_PREFIX)and '..'not in Path(p).parts and '\\'not in p
        assert observed.get(p)==(r['SHA256'],r['Bytes']),p
        witness.update(p.encode()+b'\0'+r['SHA256'].encode()+b'\0'+str(r['Bytes']).encode()+b'\n');size+=r['Bytes']
    assert witness.hexdigest()==ART11_WITNESS and size==ART11_BYTES
    assert added[ART11_PREFIX+'MANIFEST.json']['SHA256']==ART11_CHECKPOINT_SHA
    old=hashlib.sha256();n=total=0
    for p,(h,l) in sorted(observed.items()):
        if p in added:continue
        old.update(p.encode()+b'\0'+h.encode()+b'\n');n+=1;total+=l
    assert {'Files':n,'Bytes':total,'SHA256':old.hexdigest()}==ART11_BASE_ART
    return added,art11_verify_deltas(doc,verify_override)
ART11_ADDED,_art11_deltas=exact_art11(ART11_DOC);assert _art11_deltas==ART11_VERIFIER
# Historical art10 verifier receives the reconstructed actual complete previous tree.
ART10_FULL_OBSERVED={p:r for p,r in ART11_FULL_OBSERVED.items() if p not in ART11_ADDED}
def verify_art11_current_reef_source():
    m=json.loads((ROOT/(ART11_PREFIX+'MANIFEST.json')).read_text())
    assert m['ActualAcceptedGenuineFamiliesOrSystems']==15 and m['ActualNewRawGLBCount']==45 and m['NativeStudioVerified'] is False and m['GameplayActivated'] is False
    assert m['ActualAuthoredRawLoops']==315 and m['ActualCurrentExhibitWeightedPoses']==23040 and m['ActualWeightedVertexEvaluations']==176983040
    assert max(x['MaxIndividualMeshTriangles'] for x in ART11_MODELS.values())==m['MaxIndividualNewMeshTriangles']==6396
    raw={r['Path']:r for r in m['Models']};assert len(raw)==len(m['Models'])==45 and set(raw)==set(ART11_MODELS)
    assert {r['Path']:{k:r[k]for k in ('Triangles','MaxIndividualMeshTriangles','MeshCount')}for r in m['Models']}==ART11_MODELS
    families={}
    for p,r in raw.items():
        assert p.startswith(ART11_PREFIX) and r['NativeVerified'] is False and r['ActualSkins']==1 and r['ActualClips']==7
        t=families.setdefault(r['ModelKey'],set());assert r['Tier']not in t;t.add(r['Tier'])
        glb=(ROOT/p).read_bytes();size=struct.unpack_from('<I',glb,12)[0];g=json.loads(glb[20:20+size])
        assert len(g['skins'])==r['ActualSkins'] and len(g['animations'])==r['ActualClips'] and len(g['skins'][0]['joints'])==r['ActualBones']
        assert not any('uri'in b for b in g['buffers'])
    assert len(families)==15 and all(x=={0,1,2}for x in families.values())
    assert len({r['CommonName'].casefold()for r in raw.values()})==15
    allfiles={r['Path']:r for r in m['Files']};assert len(allfiles)==len(m['Files'])==ART11_COUNT-1 and set(allfiles)==set(ART11_ADDED)-{ART11_PREFIX+'MANIFEST.json'}
    derivatives={p:r for p,r in allfiles.items()if 'EditableMasterMetadataOnlyDerivative'in r}
    assert set(derivatives)==set(ART11_DERIVATIVE_ROWS) and len(derivatives)==15
    for p,r in allfiles.items():
        assert r['NativeVerified'] is False and (r['SHA256'],r['Bytes'])==(ART11_ADDED[p]['SHA256'],ART11_ADDED[p]['Bytes']),p
        if p in derivatives:
            x=ART11_DERIVATIVE_ROWS[p];assert r['EditableMasterMetadataOnlyDerivative']==x and (r['OriginalSourceSHA256'],r['OriginalSourceBytes'])==(x['OriginalSHA256'],x['OriginalBytes'])and (r['SHA256'],r['Bytes'])==(x['DerivativeSHA256'],x['DerivativeBytes'])
            assert x['AllNonMetadataAuthorDataExact'] is True and x['IndependentActualBlenderReadbackVerified'] is True
        else:assert (r['OriginalSourceSHA256'],r['OriginalSourceBytes'])==(r['SHA256'],r['Bytes']),p
    assert digest((ROOT/ART11_DERIVATIVE_PROOF_PATH).read_bytes())==ART11_DERIVATIVE_PROOF_SHA==m['ExactEditableMasterMetadataOnlyProofSHA256']
    assert digest((ROOT/ART11_ROPE_PROOF_PATH).read_bytes())==ART11_ROPE_PROOF_SHA==m['ExactIndependentCurrentExhibitSourceProofSHA256']
    rp=json.loads((ROOT/ART11_ROPE_PROOF_PATH).read_text());assert rp['SourceOnly'] and rp['NativeStudioVerified'] is False and rp['NoGameplayCatalogStatsSpawnOrLootChange']
    assert (rp['Families'],rp['ExactRawVariants'],rp['ActualAuthoredRawLoops'],rp['ActualCurrentExhibitPoseEvaluations'],rp['ActualWeightedVertexEvaluations'],rp['ActualMaxSingleMeshTriangles'])==(15,45,315,23040,176983040,6396)
    observed={r['SHA256'] for pack in rp['Packs'] for family in pack['Families'] for r in family['Variants']}
    assert len(observed)==45 and observed=={r['SHA256']for r in raw.values()}
    assert {p:r['SHA256']for p,r in allfiles.items()if p in ART11_OWNER_MANIFESTS}==ART11_OWNER_MANIFESTS
    assert all(digest((ROOT/p).read_bytes())==h for p,h in ART11_OWNER_MANIFESTS.items())
    assert ART11_BASE_SOURCE==ART10_BASE_SOURCE and ART11_BASE_ASSET==ART10_BASE_ASSET and ART11_BASE_EXTRA==ART10_BASE_EXTRA
    assert rp['ExactCurrentSourceMotionSHA256']==digest((ROOT/'src/subcapture/CreatureMotion.luau').read_bytes())
verify_art11_current_reef_source()

ART10_MODELS={p:r for p,r in ART_ALL_MODELS.items()if p.startswith(ART10_PREFIX)}
def exact_art10(doc,observed=ART10_FULL_OBSERVED,verify_override=None):
    assert set(doc)=={'BaseCommit','HistoricalConstructionSuccessorSHA256','HistoricalMultiFishSuccessorSHA256','Scope','BaseSourceTree','BaseAssetTree','BaseArtTree','BaseExtraMediaTree','ExactAddedArtWitnessSHA256','ExactAddedFileCount','ExactAddedBytes','CheckpointManifestSHA256','AddedArtFiles','VerificationDeltas','NativeStudioVerified','GameplayActivated'}
    assert doc['BaseCommit']==ART10_BASE and doc['HistoricalConstructionSuccessorSHA256']==ART10_HISTORICAL_CONSTRUCTION_SHA and doc['HistoricalMultiFishSuccessorSHA256']==ART10_HISTORICAL_MULTIFISH_SHA and doc['Scope']
    assert doc['BaseSourceTree']==ART10_BASE_SOURCE and doc['BaseAssetTree']==ART10_BASE_ASSET and doc['BaseArtTree']==ART10_BASE_ART and doc['BaseExtraMediaTree']==ART10_BASE_EXTRA
    assert doc['NativeStudioVerified'] is False and doc['GameplayActivated'] is False
    assert (doc['ExactAddedArtWitnessSHA256'],doc['ExactAddedFileCount'],doc['ExactAddedBytes'],doc['CheckpointManifestSHA256'])==(ART10_WITNESS,ART10_COUNT,ART10_BYTES,ART10_CHECKPOINT_SHA)
    assert all(set(r)=={'Path','SHA256','Bytes'}for r in doc['AddedArtFiles'])
    added={r['Path']:r for r in doc['AddedArtFiles']};assert len(added)==len(doc['AddedArtFiles'])==ART10_COUNT
    assert set(added)=={p for p in observed if p.startswith(ART10_PREFIX)}
    witness=hashlib.sha256();size=0
    for path,row in sorted(added.items()):
        assert path.startswith(ART10_PREFIX) and Path(path).as_posix()==path and '..'not in Path(path).parts and '\\'not in path
        assert observed.get(path)==(row['SHA256'],row['Bytes']),path
        witness.update(path.encode()+b'\0'+row['SHA256'].encode()+b'\0'+str(row['Bytes']).encode()+b'\n');size+=row['Bytes']
    assert witness.hexdigest()==ART10_WITNESS and size==ART10_BYTES
    assert added[ART10_PREFIX+'MANIFEST.json']['SHA256']==ART10_CHECKPOINT_SHA
    old=hashlib.sha256();count=total=0
    for path,(h,n)in sorted(observed.items()):
        if path in added:continue
        old.update(path.encode()+b'\0'+h.encode()+b'\n');count+=1;total+=n
    assert {'Files':count,'Bytes':total,'SHA256':old.hexdigest()}==ART10_BASE_ART
    return added,art10_verify_deltas(doc,verify_override)
ART10_ADDED,_art10_deltas=exact_art10(ART10_DOC);assert _art10_deltas==ART10_VERIFIER
# Exact source-only checkpoint adds only its approved tree. Earlier art
# observers receive the true reconstructed immutable 1,888-art preimage.
ART09_FULL_OBSERVED={p:r for p,r in ART10_FULL_OBSERVED.items()if p not in ART10_ADDED}
def verify_art10_current_authoring_associations():
    checkpoint10=json.loads((ROOT/(ART10_PREFIX+'MANIFEST.json')).read_text())
    assert checkpoint10['ActualAcceptedGenuineFamiliesOrSystems']==ART10_APPROVED_SYSTEM_COUNT
    assert checkpoint10['NativeStudioVerified'] is False and checkpoint10['GameplayActivated'] is False
    assert checkpoint10['ActualNewRawGLBCount']==len(ART10_MODELS)
    assert max(r['MaxIndividualMeshTriangles']for r in ART10_MODELS.values())==checkpoint10['MaxIndividualNewMeshTriangles']<20000
    assert {r['Path']:{k:r[k]for k in ('Triangles','MaxIndividualMeshTriangles','MeshCount')}for r in checkpoint10['Models']}==ART10_MODELS
    art10_files={r['Path']:r for r in checkpoint10['Files']}
    assert len(art10_files)==len(checkpoint10['Files'])==ART10_COUNT-1 and set(art10_files)==set(ART10_ADDED)-{ART10_PREFIX+'MANIFEST.json'}
    for path,r in art10_files.items():
        assert (r['SHA256'],r['Bytes'])==(ART10_ADDED[path]['SHA256'],ART10_ADDED[path]['Bytes']) and r['NativeVerified'] is False,path
        if 'LosslessPNGSourceMetadataDerivative'not in r:
            assert (r['OriginalSourceSHA256'],r['OriginalSourceBytes'])==(r['SHA256'],r['Bytes']),path
    # Only two explicit approved rendered PNG derivatives may differ from
    # original artist bytes: actual image IDAT remains byte-identical.
    derivatives={p:r['LosslessPNGSourceMetadataDerivative']for p,r in art10_files.items()if 'LosslessPNGSourceMetadataDerivative'in r}
    assert set(derivatives)==set(ART10_APPROVED_PNG_DERIVATIVES)
    for p,d in derivatives.items():
        raw=(ROOT/p).read_bytes();assert raw[:8]==b'\x89PNG\r\n\x1a\n';a=8;idat=[]
        while a<len(raw):
            n,t=struct.unpack_from('>I4s',raw,a);pl=raw[a+8:a+8+n]
            if t==b'IDAT':idat.append(digest(pl))
            a+=12+n
        assert a==len(raw) and idat==d['OriginalIDATChunkSHA256s']==d['DerivativeIDATChunkSHA256s']
        assert d['DecodedRGBAIdentical'] is True and d['RemovedOnlyOneScenePathTEXTChunk'] is True and len(d['DecodedPixelSHA256_RGBA'])==64
    # Genuine source-only mapping proof must cover exact 884 independent paid
    # IDs with no native IDs, whole-room proof-only purchase binding or activation.
    a=(ROOT/ART10_ASSOCIATION_PATH).read_bytes();assert digest(a)==ART10_ASSOCIATION_SHA
    assoc=json.loads(a);assert assoc['ExactPaidPieceIds']==884 and len(assoc['ExactRows'])==884 and assoc['NativeVerified'] is False and assoc['NativeActivated'] is False and assoc['All10VisualApprovalComplete'] is True
    assert sum(1 for r in assoc['ExactRows'].values()if r['CorePrivate'])==27 and sum(1 for r in assoc['ExactRows'].values()if r['CorePublic'])==74
    assert all(r['NativeVerified'] is False and r['NativeAssetIds'] is None for r in assoc['ExactRows'].values())
    assert ART10_BASE_SOURCE==MULTI_POST_SOURCE and ART10_BASE_ASSET==MULTI_BASE_ASSET and ART10_BASE_ART==MULTI_BASE_ART and ART10_BASE_EXTRA==MULTI_BASE_EXTRA
    assert len({r['FutureUniqueTemplateName']for r in assoc['ExactRows'].values()})==884
    for pid,r in assoc['ExactRows'].items():
        assert r['PieceId']==pid
        for tier in ('Near','LOD1'):
            a=r[tier];rel=a['RelativeRaw'];assert '..'not in Path(rel).parts and not Path(rel).is_absolute()and 'ProofOnly'not in rel
            p=(ART08_PREFIX if rel.startswith('aquarium_starter_floor_kit/')else ART10_PREFIX)+rel
            assert ART10_FULL_OBSERVED.get(p)==(a['SHA256'],a['Bytes']),p
            m=ART_ALL_MODELS[p];assert m['Triangles']==a['Triangles'] and m['MaxIndividualMeshTriangles']==a['MaxMeshTriangles'] and m['MeshCount']==a['Meshes'],p
verify_art10_current_authoring_associations()


ART09_MODELS={p:r for p,r in ART_ALL_MODELS.items() if p.startswith(ART09_PREFIX)}
ART08_MODELS={p:r for p,r in ART_ALL_MODELS.items() if p.startswith(ART08_PREFIX)}
def art09_tree(paths,construction_preimage=False,multi_preimage=False,*,live=False):
    total=count=0;h=hashlib.sha256()
    for p in sorted(paths,key=lambda q:q.relative_to(ROOT).as_posix()):
        assert p.is_file() and not p.is_symlink() and p.resolve().is_relative_to(ROOT)
        data=p.read_bytes();name=p.relative_to(ROOT).as_posix();sha,n=digest(data),len(data)
        if not live:
            sha,n=runtime.predecessor(RUNTIME_ROWS,name,sha,n)
            if sha is None:
                assert name in runtime.NEW_SOURCE or name in runtime.NEW_ASSET
                continue
        if (construction_preimage or multi_preimage)and name in MULTI_ROWS:
            row=MULTI_ROWS[name];assert (sha,n)==(row['SHA256'],row['Bytes'])
            if row['BaseSHA256'] is None:continue
            sha,n=row['BaseSHA256'],row['BaseBytes']
        if construction_preimage and name in CONSTRUCTION_ROWS:
            row=CONSTRUCTION_ROWS[name];assert (sha,n)==(row['SHA256'],row['Bytes'])
            if row['BaseSHA256'] is None:continue
            sha,n=row['BaseSHA256'],row['BaseBytes']
        h.update(name.encode()+b'\0'+sha.encode()+b'\n');count+=1;total+=n
    return {'Files':count,'Bytes':total,'SHA256':h.hexdigest()}
def art09_visible(directory):
    return [p for p in (ROOT/directory).rglob('*') if p.is_file() and not ('__pycache__' in p.parts and p.suffix=='.pyc')]
assert art09_tree(art09_visible('src'),True)==ART09_BASE_SOURCE==CONSTRUCTION_BASE_SOURCE
assert art09_tree(art09_visible('src'),multi_preimage=True)==CONSTRUCTION_POST_SOURCE==MULTI_BASE_SOURCE
assert art09_tree(art09_visible('src'),live=True)['SHA256']==runtime.SOURCE_TREE_SHA256
assert art09_tree(art09_visible('src'))==MULTI_POST_SOURCE
assert art09_tree(art09_visible('assets'))==ART09_BASE_ASSET==CONSTRUCTION_BASE_ASSET
assert art09_tree(art09_visible('archive')+[ROOT/p for p in ('frame.glb','hut.glb','lighthouse.glb','titlemenuwoodenpier.zip')])==ART09_BASE_EXTRA==CONSTRUCTION_BASE_EXTRA
def exact_art09(doc,observed=ART09_FULL_OBSERVED,verify_override=None):
    assert set(doc)=={'BaseCommit','HistoricalArt08SuccessorSHA256','Scope','BaseSourceTree','BaseAssetTree','BaseArtTree','BaseExtraMediaTree','ExactAddedArtWitnessSHA256','ExactAddedFileCount','ExactAddedBytes','CheckpointManifestSHA256','AddedArtFiles','VerificationDeltas','NativeStudioVerified','GameplayActivated'}
    assert doc['BaseCommit']==ART09_BASE and doc['HistoricalArt08SuccessorSHA256']==ART09_HISTORICAL_SHA and doc['Scope']
    assert digest(ART08_DOCUMENT.read_bytes())==ART09_HISTORICAL_SHA
    assert doc['BaseSourceTree']==ART09_BASE_SOURCE and doc['BaseAssetTree']==ART09_BASE_ASSET and doc['BaseArtTree']==ART09_BASE_ART and doc['BaseExtraMediaTree']==ART09_BASE_EXTRA
    assert doc['NativeStudioVerified'] is False and doc['GameplayActivated'] is False
    assert (doc['ExactAddedArtWitnessSHA256'],doc['ExactAddedFileCount'],doc['ExactAddedBytes'],doc['CheckpointManifestSHA256'])==(ART09_WITNESS,ART09_COUNT,ART09_BYTES,ART09_CHECKPOINT_SHA)
    assert all(set(r)=={'Path','SHA256','Bytes'} for r in doc['AddedArtFiles'])
    added={r['Path']:r for r in doc['AddedArtFiles']};assert len(added)==len(doc['AddedArtFiles'])==ART09_COUNT
    assert set(added)=={p for p in observed if p.startswith(ART09_PREFIX)}
    witness=hashlib.sha256();size=0
    for path,row in sorted(added.items()):
        assert path.startswith(ART09_PREFIX) and Path(path).as_posix()==path and '..' not in Path(path).parts and '\\' not in path
        assert observed.get(path)==(row['SHA256'],row['Bytes']),path
        witness.update(path.encode()+b'\0'+row['SHA256'].encode()+b'\0'+str(row['Bytes']).encode()+b'\n');size+=row['Bytes']
    assert witness.hexdigest()==ART09_WITNESS and size==ART09_BYTES
    assert added[ART09_PREFIX+'MANIFEST.json']['SHA256']==ART09_CHECKPOINT_SHA
    old=hashlib.sha256();count=total=0
    for path,(h,n) in sorted(observed.items()):
        if path in added:continue
        old.update(path.encode()+b'\0'+h.encode()+b'\n');count+=1;total+=n
    assert {'Files':count,'Bytes':total,'SHA256':old.hexdigest()}==ART09_BASE_ART
    changes=doc['VerificationDeltas'];assert all(set(r)=={'Path','BaseSHA256','BaseBytes','SHA256','Bytes','Reason'} for r in changes)
    by={r['Path']:r for r in changes};assert len(by)==len(changes)==2 and set(by)==set(ART09_TEST_BASE)
    for p,row in by.items():
        assert (row['BaseSHA256'],row['BaseBytes'])==(ART09_TEST_BASE[p]['SHA256'],ART09_TEST_BASE[p]['Bytes']) and row['Reason'] and row['SHA256']!=row['BaseSHA256']
        expected=construction_current(p,row)
        data=verify_override[p] if verify_override and p in verify_override else (ROOT/p).read_bytes()
        assert (digest(data),len(data))==(expected['SHA256'],expected['Bytes']),p
    return added,by
ART09_ADDED,ART09_VERIFIER=exact_art09(ART09_DOC)
# The latest source-only milestone preserves ALL 1,888 actual prior art paths.
con_art=hashlib.sha256();con_art_n=0
for con_path,(con_sha,con_size) in sorted(ART09_FULL_OBSERVED.items()):
    con_art.update(con_path.encode()+b'\0'+con_sha.encode()+b'\n');con_art_n+=con_size
assert {'Files':len(ART09_FULL_OBSERVED),'Bytes':con_art_n,'SHA256':con_art.hexdigest()}==CONSTRUCTION_BASE_ART==MULTI_BASE_ART

# Only exact successor-verified additions are excluded from the historical
# checkpoint08 witness; any unknown path fails exact_art09 before this.
ART08_OBSERVED={p:r for p,r in ART09_FULL_OBSERVED.items() if p not in ART09_ADDED}
art09_checkpoint=json.loads((ROOT/(ART09_PREFIX+'MANIFEST.json')).read_text())
assert art09_checkpoint['DistinctModelFamiliesOrSystems']==1 and art09_checkpoint['AcceptedFamily']=='East Deep Crystalbound Ruin' and art09_checkpoint['NativeStudioVerified'] is False and art09_checkpoint['GameplayActivated'] is False
assert art09_checkpoint['OriginalOwnerDeliveryManifestSHA256']==ART09_OWNER_SHA and len(ART09_MODELS)==art09_checkpoint['ActualNewRawGLBCount']==2
assert {r['Triangles'] for r in ART09_MODELS.values()}=={4996,3080}
assert max(r['MaxIndividualMeshTriangles'] for r in ART09_MODELS.values())==art09_checkpoint['MaxIndividualNewMeshTriangles']<20000
assert {r['Path']:{k:r[k]for k in ('Triangles','MaxIndividualMeshTriangles','MeshCount')}for r in art09_checkpoint['Models']}==ART09_MODELS
art09_owner_path=ART09_OWNER_PREFIX+'EAST_DEEP_CRYSTALBOUND_RUIN_DELIVERY_MANIFEST.json'
assert digest((ROOT/art09_owner_path).read_bytes())==ART09_OWNER_SHA
art09_owner=json.loads((ROOT/art09_owner_path).read_text());assert len(art09_owner['rows'])==13
art09_files={r['Path']:r for r in art09_checkpoint['Files']}
assert len(art09_files)==len(art09_checkpoint['Files'])==ART09_COUNT-1 and set(art09_files)==set(ART09_ADDED)-{ART09_PREFIX+'MANIFEST.json'}
assert set(art09_files)=={ART09_OWNER_PREFIX+r['path'] for r in art09_owner['rows']}|{art09_owner_path}
for r in art09_owner['rows']:
    f=art09_files[ART09_OWNER_PREFIX+r['path']]
    assert (f['OriginalSourceSHA256'],f['OriginalSourceBytes'])==(r['sha256'],r['bytes'])
for p,r in art09_files.items():
    assert (r['SHA256'],r['Bytes'])==(ART09_ADDED[p]['SHA256'],ART09_ADDED[p]['Bytes']) and r['NativeVerified'] is False,p
    if 'SourceWhitespaceOnlyDerivative' not in r:assert (r['OriginalSourceSHA256'],r['OriginalSourceBytes'])==(r['SHA256'],r['Bytes']),p
# Reconstruct exact original source from two whitespace-only edits and prove AST.
import ast
art09_ws={p:r['SourceWhitespaceOnlyDerivative']for p,r in art09_files.items()if 'SourceWhitespaceOnlyDerivative'in r};p=ART09_OWNER_PREFIX+'source/build_east_deep_cathedral.py'
assert set(art09_ws)=={p} and art09_checkpoint['SourceWhitespaceOnlyDerivatives']==1
d=art09_ws[p];assert d['Kind']=='ExactTrailingASCIIWhitespaceRemoval' and d['BehaviorASTUnchanged'] is True and d['Edits']==[{'Line':10,'RemovedTrailingWhitespace':' '},{'Line':147,'RemovedTrailingWhitespace':' '}]
normalized=(ROOT/p).read_bytes();lines=normalized.splitlines(keepends=True)
for edit in d['Edits']:
    i=edit['Line']-1;line=lines[i];assert line.endswith(b'\n')and line[:-1]==line[:-1].rstrip(b' \t');lines[i]=line[:-1]+edit['RemovedTrailingWhitespace'].encode()+b'\n'
original=b''.join(lines);r=art09_files[p];assert (digest(original),len(original))==(r['OriginalSourceSHA256'],r['OriginalSourceBytes'])
before=ast.dump(ast.parse(original),include_attributes=False);assert before==ast.dump(ast.parse(normalized),include_attributes=False)and digest(before.encode())==d['BehaviorASTSHA256']
assert len(art09_checkpoint['CompressedEditableMasterDecompressedPrivacyChecks'])==2
for r in art09_checkpoint['CompressedEditableMasterDecompressedPrivacyChecks']:
    assert r['PrivatePatternMatches']==0 and art09_files[ART09_OWNER_PREFIX+r['SourceRelative']]['SHA256']==r['OriginalSHA256']


def exact_art08(doc,observed=ART08_OBSERVED,verify_override=None):
    assert set(doc)=={'BaseCommit','HistoricalFixedSuccessorSHA256','Scope','BaseSourceTree','BaseAssetTree','BaseArtTree','BaseExtraMediaTree','ExactAddedArtWitnessSHA256','ExactAddedFileCount','ExactAddedBytes','CheckpointManifestSHA256','AddedArtFiles','VerificationDeltas','NativeStudioVerified','GameplayActivated'}
    assert doc['BaseCommit']==ART08_BASE and doc['HistoricalFixedSuccessorSHA256']==ART08_FIXED_SHA and doc['Scope']
    assert digest((ROOT/'docs/overhaul/FIXED_FRAME_LOADOUT_SUCCESSOR_MANIFEST.json').read_bytes())==ART08_FIXED_SHA
    assert doc['BaseSourceTree']==FIXED_BASESOURCETREE and doc['BaseAssetTree']==FIXED_BASEASSETTREE and doc['BaseArtTree']==FIXED_BASEARTTREE and doc['BaseExtraMediaTree']==FIXED_BASEEXTRAMEDIATREE
    assert doc['NativeStudioVerified'] is False and doc['GameplayActivated'] is False
    assert doc['ExactAddedArtWitnessSHA256']==ART08_WITNESS and doc['CheckpointManifestSHA256']==ART08_CHECKPOINT_SHA and doc['ExactAddedFileCount']==ART08_COUNT and doc['ExactAddedBytes']==ART08_BYTES
    assert all(set(r)=={'Path','SHA256','Bytes'} for r in doc['AddedArtFiles'])
    added={r['Path']:r for r in doc['AddedArtFiles']};assert len(added)==len(doc['AddedArtFiles'])==ART08_COUNT
    assert set(added)=={p for p in observed if p.startswith(ART08_PREFIX)}
    witness=hashlib.sha256();size=0
    for path,row in sorted(added.items()):
        assert path.startswith(ART08_PREFIX) and Path(path).as_posix()==path and '..' not in Path(path).parts and '\\' not in path
        assert observed.get(path)==(row['SHA256'],row['Bytes']),path
        witness.update(path.encode()+b'\0'+row['SHA256'].encode()+b'\0'+str(row['Bytes']).encode()+b'\n');size+=row['Bytes']
    assert witness.hexdigest()==ART08_WITNESS and size==ART08_BYTES
    assert added[ART08_PREFIX+'MANIFEST.json']['SHA256']==ART08_CHECKPOINT_SHA
    # Reconstruct the exact 1,035 old art files, including bytes and original
    # path/hash witness. Removing a prior file or masquerading as an add fails.
    old=hashlib.sha256();count=total=0
    for path,(h,n) in sorted(observed.items()):
        if path in added:continue
        old.update(path.encode()+b'\0'+h.encode()+b'\n');count+=1;total+=n
    assert {'Files':count,'Bytes':total,'SHA256':old.hexdigest()}==FIXED_BASEARTTREE
    changes=doc['VerificationDeltas'];assert all(set(r)=={'Path','BaseSHA256','BaseBytes','SHA256','Bytes','Reason'} for r in changes)
    by={r['Path']:r for r in changes};assert len(by)==len(changes)==2 and set(by)==set(ART08_TEST_BASE)
    for p,row in by.items():
        assert (row['BaseSHA256'],row['BaseBytes'])==(ART08_TEST_BASE[p]['SHA256'],ART08_TEST_BASE[p]['Bytes']) and row['Reason'] and row['SHA256']!=row['BaseSHA256']
        successor=ART09_VERIFIER[p];assert (successor['BaseSHA256'],successor['BaseBytes'])==(row['SHA256'],row['Bytes']),p
        expected=construction_current(p,successor)
        data=verify_override[p] if verify_override and p in verify_override else (ROOT/p).read_bytes()
        assert (digest(data),len(data))==(expected['SHA256'],expected['Bytes']),p
    return added,by
ART08_ADDED,ART08_VERIFIER=exact_art08(ART08_DOC)
art08_checkpoint=json.loads((ROOT/(ART08_PREFIX+'MANIFEST.json')).read_text())
assert art08_checkpoint['DistinctModelFamiliesOrSystems']==35 and art08_checkpoint['StarterFishFamilies']==29 and art08_checkpoint['ActualStarterFishNearLODCount']==87 and art08_checkpoint['NativeStudioVerified'] is False and art08_checkpoint['GameplayActivated'] is False
assert len(ART08_MODELS)==art08_checkpoint['ActualNewRawGLBCount']==172 and max(v['MaxIndividualMeshTriangles'] for v in ART08_MODELS.values())==art08_checkpoint['MaxIndividualNewMeshTriangles']==8630
assert {m['Path']:{k:m[k] for k in ('Triangles','MaxIndividualMeshTriangles','MeshCount')} for m in art08_checkpoint['Models']}==ART08_MODELS
# Exact original-source aliases and metadata-only derivatives are also
# independently reconciled to their actual physical Git-ready art files.
art08_files={r['Path']:r for r in art08_checkpoint['Files']};assert len(art08_files)==len(art08_checkpoint['Files'])==ART08_COUNT-1 and set(art08_files)==set(ART08_ADDED)-{ART08_PREFIX+'MANIFEST.json'}
for p,r in art08_files.items():
    assert (r['SHA256'],r['Bytes'])==(ART08_ADDED[p]['SHA256'],ART08_ADDED[p]['Bytes']) and r['NativeVerified'] is False,p
    if p in ART08_MODELS:assert r['OriginalSourceSHA256']==r['SHA256'] and r['OriginalSourceBytes']==r['Bytes'],p
assert sum('RepoSafeMetadataDerivative' in r for r in art08_files.values())==41 and art08_checkpoint['EditableMasterReimportsPreserved']==29
# The only non-privacy source derivatives are two exact trailing-whitespace
# cleanups. Reinsert removed bytes to recover original source hash and AST.
import ast
art08_whitespace={p:r['SourceWhitespaceOnlyDerivative'] for p,r in art08_files.items() if 'SourceWhitespaceOnlyDerivative' in r}
assert art08_checkpoint['SourceWhitespaceOnlyDerivatives']==len(art08_whitespace)==2
expected_whitespace={'art/ocean_checkpoint_08/aquarium_exhibits_modern/starter_a_clear_revision/source/render_starter_a.py':(90,'    '),'art/ocean_checkpoint_08/creatures_starter_specialty/source/raw_gate.py':(45,' ')}
assert set(art08_whitespace)==set(expected_whitespace)
for p,d in art08_whitespace.items():
    n,ws=expected_whitespace[p];assert (d['Line'],d['RemovedTrailingWhitespace'])==(n,ws) and d['Kind']=='SingleLineTrailingASCIIWhitespaceRemoval' and d['BehaviorASTUnchanged'] is True
    normalized=(ROOT/p).read_bytes();lines=normalized.splitlines(keepends=True);line=lines[n-1];assert line.endswith(b'\n') and line[:-1]==line[:-1].rstrip(b' \t')
    lines[n-1]=line[:-1]+ws.encode()+b'\n';original=b''.join(lines);r=art08_files[p]
    assert (digest(original),len(original))==(r['OriginalSourceSHA256'],r['OriginalSourceBytes']),p
    before=ast.dump(ast.parse(original),include_attributes=False);after=ast.dump(ast.parse(normalized),include_attributes=False)
    assert before==after and digest(before.encode())==d['BehaviorASTSHA256'],p
assert len(art08_checkpoint['LogicalSourceAliases'])==1001
for alias in art08_checkpoint['LogicalSourceAliases']:
    p=alias['ExactRepoContentPath'];assert p.startswith('art/') and Path(p).as_posix()==p and '..' not in Path(p).parts
    assert ART08_OBSERVED[p]==(alias['RepoContentSHA256'],alias['RepoContentBytes']),p
    if alias['SHA256']!=alias['RepoContentSHA256']:assert p in art08_files and ('RepoSafeMetadataDerivative' in art08_files[p] or p in art08_whitespace) and (alias['SHA256'],alias['Bytes'])==(art08_files[p]['OriginalSourceSHA256'],art08_files[p]['OriginalSourceBytes']),p

def art08_current(path,old):
    if path not in ART08_VERIFIER:return construction_current(path,old)
    row=ART08_VERIFIER[path];assert (row['BaseSHA256'],row['BaseBytes'])==(old['SHA256'],old['Bytes']),path
    successor=ART09_VERIFIER[path];assert (successor['BaseSHA256'],successor['BaseBytes'])==(row['SHA256'],row['Bytes']),path
    return construction_current(path,successor)

def exact_fixed(doc,override=None):
    assert set(doc)=={'BaseCommit','HistoricalGuardManifestSHA256','Scope','BaseFileWitnessSHA256','BaseSourceTree','BaseAssetTree','BaseArtTree','BaseExtraMediaTree','Files'}
    assert doc['BaseCommit']==FIXED_BASE and doc['HistoricalGuardManifestSHA256']==HISTORICAL_GUARD_SHA and doc['Scope']
    assert digest((ROOT/'docs/overhaul/OCEAN_PRIVATE_NATIVE_GUARD_SUCCESSOR_MANIFEST.json').read_bytes())==HISTORICAL_GUARD_SHA
    assert doc['BaseFileWitnessSHA256']==FIXED_BASE_FILE_WITNESS
    assert doc['BaseSourceTree']==FIXED_BASESOURCETREE and doc['BaseAssetTree']==FIXED_BASEASSETTREE
    assert doc['BaseArtTree']==FIXED_BASEARTTREE and doc['BaseExtraMediaTree']==FIXED_BASEEXTRAMEDIATREE
    rows={row['Path']:row for row in doc['Files']}
    assert len(rows)==len(doc['Files']) and set(rows)==EXPECTED_FIXED_PATHS
    assert {p for p,r in rows.items() if r['BaseSHA256'] is None}==EXPECTED_FIXED_NEW_PATHS
    preimages=hashlib.sha256()
    for path,row in sorted(rows.items()):
        assert not path.startswith(('assets/','art/','archive/')) and set(row)=={'Path','BaseBytes','BaseSHA256','Bytes','SHA256','Reason'} and row['Reason']
        assert (row['BaseSHA256'] is None)==(row['BaseBytes'] is None) and row['SHA256']!=row['BaseSHA256']
        if row['BaseSHA256'] is not None:
            assert isinstance(row['BaseSHA256'],str) and len(row['BaseSHA256'])==64 and isinstance(row['BaseBytes'],int) and row['BaseBytes']>=0
        preimages.update(path.encode()+b'\0'+(row['BaseSHA256'] or '-').encode()+b'\0'+(str(row['BaseBytes']) if row['BaseBytes'] is not None else '-').encode()+b'\n')
        source=ROOT/path
        assert source.is_file() and source.resolve().is_relative_to(ROOT)
        data=override[path] if override and path in override else source.read_bytes()
        expected=art08_current(path,row);assert digest(data)==expected['SHA256'] and len(data)==expected['Bytes'],path
    assert preimages.hexdigest()==FIXED_BASE_FILE_WITNESS
    return rows
def selection_integrity(historical,current,override=None,ui=ui_successor,refinement=ui_refinement,retention=retention_successor,combat=combat_successor,ecology=ecology_successor,audit=audit_successor,performance=performance_successor,hud1=hud1_successor,hud2=hud2_successor,radial=radial_successor,style_b=style_b_successor,ambient=ambient_successor,native=native_successor,admission=admission_successor,guard=guard_successor,fixed=fixed_successor):
    assert current['BaseAudioCommit']=='7c36ae9e06ae345fadc749ebdefb26f68e17dc7d'
    assert current['OriginalSelectionManifestSHA256']==digest(P.read_bytes())
    selected={row['Path']:row for row in historical['SelectedPaths']}
    assert len(selected)==117
    assert ui['BaseVisualCommit']=='809d2b7d06f25eeac3fa764c3cd1ed408aa94b7a'
    assert ui['HistoricalAudioSuccessorSHA256']==digest(S.read_bytes())
    ui_files={row['Path']:row for row in ui['Files']}
    assert len(ui_files)==len(ui['Files'])
    ui_audio={p:r for p,r in ui_files.items() if p in selected}
    assert set(ui_audio)==EXPECTED_UI_AUDIO_DELTAS
    assert refinement['BaseUICommit']=='17fd268c8f5875a83cefbb0bf0027ce6f891c40f'
    assert refinement['HistoricalUISelectionManifestSHA256']==HISTORICAL_UI_SHA
    ref={row['Path']:row for row in refinement['Files']};assert len(ref)==len(refinement['Files'])
    ref_audio={p:r for p,r in ref.items() if p in selected}
    assert set(ref_audio)==EXPECTED_REFINEMENT_AUDIO_DELTAS and set(ref_audio)<=set(ui_audio)
    # The add-only collection-card ledger can never supersede original audio
    # or other historical selected bytes, even if its JSON is tampered.
    art={r['Path'] for r in refinement['AddedCollectionArt']};assert not art.intersection(selected) and not art.intersection(ref)
    assert retention['BaseUIRefinementCommit']=='2d9f2b63c8d88c6d502c4b6ece66321b9444c6c9'
    assert retention['HistoricalUIRefinementManifestSHA256']==digest(REFINEMENT.read_bytes())
    ret={row['Path']:row for row in retention['Files']};assert len(ret)==len(retention['Files'])
    ret_audio={p:r for p,r in ret.items() if p in selected}
    assert set(ret_audio)==EXPECTED_RETENTION_AUDIO_DELTAS and set(ret_audio)<=set(ui_audio)
    pass_art={r['Path'] for r in retention['AddedPassArt']}
    assert pass_art=={'assets/ui/pass_icons/PassDoubleMoney.png','assets/ui/pass_icons/manifest.json'}
    assert not pass_art.intersection(selected) and not pass_art.intersection(ret)
    assert combat['BaseRetentionCommit']=='0b0bae61c930961fc3f698eaa66e0c8d89f90ca9'
    assert combat['HistoricalRetentionManifestSHA256']==digest(RETENTION.read_bytes())
    co={row['Path']:row for row in combat['Files']};assert len(co)==len(combat['Files'])
    co_audio={p:r for p,r in co.items() if p in selected}
    assert set(co_audio)==EXPECTED_COMBAT_AUDIO_DELTAS and set(co_audio)<=set(ret_audio)
    assert all(not p.startswith('assets/') for p in co)
    assert ecology['BaseCaptureCommit']=='48ab8a7637200a45a3261157544fcbd95effa499'
    assert ecology['HistoricalCaptureManifestSHA256']==digest(COMBAT.read_bytes())
    eco={row['Path']:row for row in ecology['Files']};assert len(eco)==len(ecology['Files'])
    eco_audio={p:r for p,r in eco.items() if p in selected}
    assert set(eco_audio)==EXPECTED_ECOLOGY_AUDIO_DELTAS and set(eco_audio)<=set(ret_audio)
    assert all(not p.startswith('assets/') for p in eco)
    assert audit['BaseEcologyCommit']=='86d41a74a97d5fcd1d7da7a20e5c5474eda33da3'
    assert audit['HistoricalEcologyManifestSHA256']==digest(ECOLOGY.read_bytes())
    audited={r['Path']:r for r in audit['Files']};assert len(audited)==len(audit['Files'])
    audit_audio={p:r for p,r in audited.items() if p in selected}
    assert set(audit_audio)==EXPECTED_AUDIT_AUDIO_DELTAS
    assert all(not p.startswith('assets/') for p in audited)
    assert performance['BaseAuditCommit']=='ab96d0dbf96425d2839b9e0bb95d57263605755c'
    assert performance['HistoricalAuditManifestSHA256']==digest(AUDIT.read_bytes())
    perf={r['Path']:r for r in performance['Files']};assert len(perf)==len(performance['Files'])
    perf_audio={p:r for p,r in perf.items() if p in selected}
    assert set(perf_audio)==EXPECTED_PERF_AUDIO_DELTAS
    assert all(not p.startswith('assets/') for p in perf)
    assert hud1['BasePerformanceCommit']=='f3547661a60c2e1bd92b932cc5d6ca78899ea092'
    assert hud1['HistoricalPerformanceManifestSHA256']==digest(PERFORMANCE.read_bytes())
    hud={r['Path']:r for r in hud1['Files']};assert len(hud)==len(hud1['Files'])
    hud_audio={p:r for p,r in hud.items() if p in selected}
    assert set(hud_audio)==EXPECTED_HUD1_AUDIO_DELTAS
    assert all(not p.startswith('assets/') for p in hud)
    assert hud2['BaseHudWave1Commit']=='eec2c625266bb9212aa18fcfbf24dc0cff916c13'
    assert hud2['HistoricalHudWave1ManifestSHA256']==digest(HUD1.read_bytes())
    hud2rows={r['Path']:r for r in hud2['Files']};assert len(hud2rows)==len(hud2['Files'])
    hud2_audio={p:r for p,r in hud2rows.items() if p in selected}
    assert set(hud2_audio)==EXPECTED_HUD2_AUDIO_DELTAS
    assert all(not p.startswith('assets/') for p in hud2rows)
    assert radial['BaseHudWave2Commit']=='4f31a5860404a62a68b204b8ae38d98acfab2565'
    assert radial['HistoricalHudWave2ManifestSHA256']==digest(HUD2.read_bytes())
    radialrows={r['Path']:r for r in radial['Files']};assert len(radialrows)==len(radial['Files'])
    radial_audio={p:r for p,r in radialrows.items() if p in selected}
    assert set(radial_audio)==EXPECTED_RADIAL_AUDIO_DELTAS
    assert all(not p.startswith('assets/') for p in radialrows)
    assert style_b['BaseRadialCommit']=='334ec9bc2c0b815fe2ed2ac3c9e9ac89ce85fc56'
    assert style_b['HistoricalRadialManifestSHA256']==digest(RADIAL.read_bytes())
    stylerows={r['Path']:r for r in style_b['Files']};assert len(stylerows)==len(style_b['Files'])
    style_audio={p:r for p,r in stylerows.items() if p in selected}
    assert set(style_audio)==EXPECTED_STYLE_B_AUDIO_DELTAS
    assert all(not p.startswith('assets/') for p in stylerows)
    style_art={r['Path'] for r in style_b['AddedHUDArt']}
    assert not style_art.intersection(selected) and not style_art.intersection(stylerows)
    assert ambient['BaseCommit']=='ac078a11b2d0d491677f84aab02426d2b9e0571c'
    assert ambient['HistoricalStyleBManifestSHA256']==digest(STYLE_B.read_bytes())
    ambientrows={r['Path']:r for r in ambient['Files']};assert len(ambientrows)==len(ambient['Files'])
    ambient_audio={p:r for p,r in ambientrows.items() if p in selected}
    assert set(ambient_audio)==EXPECTED_AMBIENT_AUDIO_DELTAS
    assert all(not p.startswith('assets/') for p in ambientrows)
    assert native['BaseCommit']=='807398ca4871a8a07fbf3cf486e75b45e4bc161a'
    assert native['HistoricalAmbientManifestSHA256']==digest(AMBIENT.read_bytes())
    native_rows={r['Path']:r for r in native['Files']};assert len(native_rows)==len(native['Files'])
    native_audio={p:r for p,r in native_rows.items() if p in selected}
    assert set(native_audio)==EXPECTED_NATIVE_AUDIO_DELTAS
    assert all(not p.startswith(('assets/','art/')) for p in native_rows)
    assert admission['BaseCommit']=='20a206d2d3874ab6f8edc32f86e109987dbb53d5'
    assert admission['HistoricalNativeManifestSHA256']==digest(NATIVE.read_bytes())
    admission_rows={r['Path']:r for r in admission['Files']};assert len(admission_rows)==len(admission['Files'])
    admission_audio={p:r for p,r in admission_rows.items() if p in selected}
    assert set(admission_audio)==EXPECTED_ADMISSION_AUDIO_DELTAS
    assert all(not p.startswith(('assets/','art/')) for p in admission_rows)
    added_admission={r['Path']:r for r in admission['AddedAssets']}
    assert len(added_admission)==len(admission['AddedAssets']) and set(added_admission)==EXPECTED_ADMISSION_ADDED_ASSETS
    assert not set(added_admission)&set(selected)
    for path,row in added_admission.items():
        data=override[path] if override and path in override else (ROOT/path).read_bytes()
        assert digest(data)==row['SHA256'] and len(data)==row['Bytes'],path
    assert guard['BaseCommit']=='211d353bbc2725c42e3ab65dc7594fbd5b9d1d81'
    assert guard['HistoricalAdmissionManifestSHA256']==digest(ADMISSION.read_bytes())
    guardrows={r['Path']:r for r in guard['Files']};assert len(guardrows)==len(guard['Files'])
    guard_audio={p:r for p,r in guardrows.items() if p in selected}
    assert set(guard_audio)==EXPECTED_GUARD_AUDIO_DELTAS
    assert all(not p.startswith(('assets/','art/')) for p in guardrows)
    fixed_rows=exact_fixed(fixed,override);fixed_audio={p:r for p,r in fixed_rows.items()if p in selected}
    assert set(fixed_audio)==EXPECTED_FIXED_AUDIO_DELTAS
    def exact_current(path,data,sha,n):
        if path in ret_audio:
            r=ret_audio[path]
            assert r['BaseSHA256']==sha and r['BaseBytes']==n and r['Reason'] and r['SHA256']!=sha
            assert not path.startswith('assets/')
            sha,n=r['SHA256'],r['Bytes']
        if path in co_audio:
            r=co_audio[path]
            assert r['BaseSHA256']==sha and r['BaseBytes']==n and r['Reason'] and r['SHA256']!=sha,path
            sha,n=r['SHA256'],r['Bytes']
        if path in eco_audio:
            r=eco_audio[path]
            assert r['BaseSHA256']==sha and r['BaseBytes']==n and r['Reason'] and r['SHA256']!=sha,path
            sha,n=r['SHA256'],r['Bytes']
        if path in audit_audio:
            row=audit_audio[path]
            assert row['BaseSHA256']==sha and row['BaseBytes']==n and row['Reason'] and row['SHA256']!=sha,path
            sha,n=row['SHA256'],row['Bytes']
        if path in perf_audio:
            row=perf_audio[path]
            assert row['BaseSHA256']==sha and row['BaseBytes']==n and row['Reason'] and row['SHA256']!=sha,path
            sha,n=row['SHA256'],row['Bytes']
        if path in hud_audio:
            row=hud_audio[path]
            assert row['BaseSHA256']==sha and row['BaseBytes']==n and row['Reason'] and row['SHA256']!=sha,path
            sha,n=row['SHA256'],row['Bytes']
        if path in hud2_audio:
            row=hud2_audio[path]
            assert row['BaseSHA256']==sha and row['BaseBytes']==n and row['Reason'] and row['SHA256']!=sha,path
            sha,n=row['SHA256'],row['Bytes']
        if path in radial_audio:
            row=radial_audio[path]
            assert row['BaseSHA256']==sha and row['BaseBytes']==n and row['Reason'] and row['SHA256']!=sha,path
            sha,n=row['SHA256'],row['Bytes']
        if path in style_audio:
            row=style_audio[path]
            assert row['BaseSHA256']==sha and row['BaseBytes']==n and row['Reason'] and row['SHA256']!=sha,path
            sha,n=row['SHA256'],row['Bytes']
        if path in ambient_audio:
            row=ambient_audio[path]
            assert row['BaseSHA256']==sha and row['BaseBytes']==n and row['Reason'] and row['SHA256']!=sha,path
            sha,n=row['SHA256'],row['Bytes']
        if path in native_audio:
            row=native_audio[path]
            assert row['BaseSHA256']==sha and row['BaseBytes']==n and row['Reason'] and row['SHA256']!=sha,path
            sha,n=row['SHA256'],row['Bytes']
        if path in admission_audio:
            row=admission_audio[path]
            assert row['BaseSHA256']==sha and row['BaseBytes']==n and row['Reason'] and row['SHA256']!=sha,path
            sha,n=row['SHA256'],row['Bytes']
        if path in guard_audio:
            row=guard_audio[path]
            assert row['BaseSHA256']==sha and row['BaseBytes']==n and row['Reason'] and row['SHA256']!=sha,path
            sha,n=row['SHA256'],row['Bytes']
        if path in fixed_audio:
            row=fixed_audio[path]
            assert row['BaseSHA256']==sha and row['BaseBytes']==n and row['Reason'] and row['SHA256']!=sha,path
            sha,n=row['SHA256'],row['Bytes']
        if path in ART08_VERIFIER:
            row=ART08_VERIFIER[path];assert (row['BaseSHA256'],row['BaseBytes'])==(sha,n),path;sha,n=row['SHA256'],row['Bytes']
        if path in ART09_VERIFIER:
            row=ART09_VERIFIER[path];assert (row['BaseSHA256'],row['BaseBytes'])==(sha,n),path;sha,n=row['SHA256'],row['Bytes']
        if path in CONSTRUCTION_ROWS:
            row=CONSTRUCTION_ROWS[path];assert (row['BaseSHA256'],row['BaseBytes'])==(sha,n),path;sha,n=row['SHA256'],row['Bytes']
        if path in MULTI_ROWS:
            row=MULTI_ROWS[path];assert (row['BaseSHA256'],row['BaseBytes'])==(sha,n),path;sha,n=row['SHA256'],row['Bytes']
        if path in ART10_VERIFIER:
            row=ART10_VERIFIER[path];assert (row['BaseSHA256'],row['BaseBytes'])==(sha,n),path;sha,n=row['SHA256'],row['Bytes']
        if path in ART11_VERIFIER:
            row=ART11_VERIFIER[path];assert (row['BaseSHA256'],row['BaseBytes'])==(sha,n),path;sha,n=row['SHA256'],row['Bytes']
        if path in ART12_VERIFIER:
            row=ART12_VERIFIER[path];assert (row['BaseSHA256'],row['BaseBytes'])==(sha,n),path;sha,n=row['SHA256'],row['Bytes']
        if path in ART13_VERIFIER:
            row=ART13_VERIFIER[path];assert (row['BaseSHA256'],row['BaseBytes'])==(sha,n),path;sha,n=row['SHA256'],row['Bytes']
        expected=runtime.current(RUNTIME_ROWS,path,{'SHA256':sha,'Bytes':n})
        assert digest(data)==expected['SHA256'] and len(data)==expected['Bytes'],path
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
            assert d['CurrentSHA256']!=d['OriginalSHA256'] and d['Reason'],path
            if path in ui_audio:
                u=ui_audio[path]
                assert u['BaseSHA256']==d['CurrentSHA256'] and u['BaseBytes']==d['CurrentBytes'] and u['Reason'],path
                if path in ref_audio:
                    r=ref_audio[path];assert r['BaseSHA256']==u['SHA256'] and r['BaseBytes']==u['Bytes'] and r['Reason'] and r['SHA256']!=r['BaseSHA256'],path
                    exact_current(path,data,r['SHA256'],r['Bytes'])
                else:
                    exact_current(path,data,u['SHA256'],u['Bytes'])
                assert u['BaseSHA256']!=u['SHA256'],path
            else:
                exact_current(path,data,d['CurrentSHA256'],d['CurrentBytes'])
            assert not path.startswith('assets/') # no audio/raw-source exceptions
            changed.add(path)
        else:
            exact_current(path,data,old['SHA256'],old['Bytes'])
    assert changed==EXPECTED_DELTAS and set(ui_audio)<=changed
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
wrong_ui=copy.deepcopy(ui_successor);wrong_ui['Files'].append({'Path':wav})
must_fail(lambda:selection_integrity(m,successor,ui=wrong_ui))
wrong_ref=copy.deepcopy(ui_refinement);wrong_ref['AddedCollectionArt'].append({'Path':wav})
must_fail(lambda:selection_integrity(m,successor,refinement=wrong_ref))
wrong_ref=copy.deepcopy(ui_refinement);wrong_ref['Files'].append({'Path':wav})
must_fail(lambda:selection_integrity(m,successor,refinement=wrong_ref))

wrong_ret=copy.deepcopy(retention_successor);wrong_ret['Files'].append({'Path':wav})
must_fail(lambda:selection_integrity(m,successor,retention=wrong_ret))
wrong_ret=copy.deepcopy(retention_successor);wrong_ret['AddedPassArt'].append({'Path':wav})
must_fail(lambda:selection_integrity(m,successor,retention=wrong_ret))
wrong_co=copy.deepcopy(combat_successor);wrong_co['Files'].append({'Path':wav})
must_fail(lambda:selection_integrity(m,successor,combat=wrong_co))
wrong_eco=copy.deepcopy(ecology_successor);wrong_eco['Files'].append({'Path':wav})
must_fail(lambda:selection_integrity(m,successor,ecology=wrong_eco))
wrong_audit=copy.deepcopy(audit_successor);wrong_audit['Files'].append({'Path':wav})
must_fail(lambda:selection_integrity(m,successor,audit=wrong_audit))
wrong_perf=copy.deepcopy(performance_successor);wrong_perf['Files'].append({'Path':wav})
must_fail(lambda:selection_integrity(m,successor,performance=wrong_perf))
wrong_hud=copy.deepcopy(hud1_successor);wrong_hud['Files'].append({'Path':wav})
must_fail(lambda:selection_integrity(m,successor,hud1=wrong_hud))
wrong_hud2=copy.deepcopy(hud2_successor);wrong_hud2['Files'].append({'Path':wav})
must_fail(lambda:selection_integrity(m,successor,hud2=wrong_hud2))
wrong_radial=copy.deepcopy(radial_successor);wrong_radial['Files'].append({'Path':wav})
must_fail(lambda:selection_integrity(m,successor,radial=wrong_radial))
assert len(m['NativeTemplates'])==79 and len({r['TemplateName']for r in m['NativeTemplates']})==79
assert all(r['RobloxSoundId']is None and r['NativeStatus']=='NotUploaded'for r in m['NativeTemplates'])
assert sum(r['Looped']for r in m['NativeTemplates'])==12
assert len({r['SHA256']for r in m['NativeTemplates']})==79
banned={'Sub.EngineLoop','Sub.EngineGuppyLoop','Sub.EngineMantaLoop','Sub.EngineTortoiseLoop','Sub.EngineKrakenLoop','Sub.HullCurrentLoop','Sub.Thruster'}
assert not banned.intersection(r['Cue']for r in m['NativeTemplates'])
assert m['PendingCues']==[] and {'Miremaw.TellWarning','Miremaw.DeepSignal'}<={r['Cue']for r in m['NativeTemplates']}
for row in m['NativeTemplates']:
    p=ROOT/row['File'];assert p.is_file()
    if row['File'] in OWNER_MEDIA_ROWS:
        changed=OWNER_MEDIA_ROWS[row['File']]
        assert row['Cue']=='Miremaw.TellWarning' and changed['BaseSHA256']==row['SHA256']
        archived=ROOT/'assets/models/overhaul_world/source/audio_sources/owner_miremaw/prior_approved/Miremaw_TellWarning.wav'
        assert owner_media.measured(archived.read_bytes())==(row['SHA256'],changed['BaseBytes'])
        assert owner_media.measured(p.read_bytes())==(changed['SHA256'],changed['Bytes'])
    else:
        assert hashlib.sha256(p.read_bytes()).hexdigest()==row['SHA256']
# preserve original clean guard and exact single local music mapping
client=(ROOT/'src/submarine/SubmarineClient.client.luau').read_text()
assert 'game.PlaceId==98704929584390' in client and 'game.GameId==10791409101'in client
assert client.count('local WorldMusic=mod(')==1
map=json.loads((ROOT/'tools/v12_deployment_manifest.json').read_text());music=[r for r in map['sources']if 'WorldMusic' in r['source']];assert music==[{'source':'src/overhaul_world/WorldMusic.luau','destination':'game.ReplicatedStorage.OverhaulWorldShared.WorldMusic','class':'ModuleScript'}]
audio=ROOT/'assets/models/overhaul_world/audio';mf=json.loads((audio/'audio_manifest.json').read_text())
# Preserve the exact original 78-cue manifest as audited predecessor; the current
# approved bank alone contains the five additional attributed SFX and one replacement.
prior_file=ROOT/'assets/models/overhaul_world/source/audio_sources/owner_miremaw/prior_approved/audio_manifest.json'
prior_manifest=json.loads(prior_file.read_text());old_row=OWNER_MEDIA_ROWS['assets/models/overhaul_world/audio/audio_manifest.json']
assert owner_media.measured(prior_file.read_bytes())==(old_row['BaseSHA256'],old_row['BaseBytes'])
assert len(prior_manifest['Cues'])==78 and prior_manifest['AuditionStoredSeparately']
assert len(mf['Cues'])==83 and mf['AuditionStoredSeparately']
assert set(mf['Cues'])-set(prior_manifest['Cues'])=={'Aquarium.GalleryBubbles','Lift.Arrival','Wildlife.LargeDistantCall','Wildlife.LargeCloseBreath','Wildlife.LargePassingWater'}
assert all(mf['Cues'][k]==v for k,v in prior_manifest['Cues'].items() if k!='Miremaw.TellWarning')
assert sum(v['Loop'] for v in mf['Cues'].values())==sum(v['Loop'] for v in prior_manifest['Cues'].values())==11
assert {p.name for p in audio.iterdir()if p.is_file()}=={'audio_manifest.json'}|{r['File']for r in mf['Cues'].values()}
source=ROOT/'assets/models/overhaul_world/source';audio_generators={'build_mechanics_sfx_refit.py','build_reward_sfx_refit.py','build_environment_sfx_refit.py','build_creature_vocals.py','build_sfx_refit.py','build_reward_sfx_pop.py','reward_sfx_materials.py','build_miremaw_approved.py','build_miremaw_pressure_layers.py','build_owner_miremaw.py','build_owner_elevenlabs_sfx.py','build_owner_elevenlabs_giant_sfx.py'}
def validate_generators(names):
    assert names==audio_generators|{Path(p).name for p in EXPECTED_VISUAL_GENERATORS}
validate_generators({p.name for p in source.glob('*.py')})
must_fail(lambda:validate_generators(audio_generators|{Path(p).name for p in EXPECTED_VISUAL_GENERATORS}|{'build_unknown_rejected_vocal.py'}))
creature=(source/'build_creature_vocals.py').read_text();assert 'def boss_roar('not in creature and 'def distant_call('not in creature and "add('Miremaw.TellWarning'"not in creature and "add('Miremaw.DeepSignal'"not in creature
print(f'PASS exact final source selection {len(m["SelectedPaths"])} historical rows / 8 visual / 6 UI / 5 refinement / 6 retention / {len(EXPECTED_COMBAT_AUDIO_DELTAS)} capture / {len(EXPECTED_ECOLOGY_AUDIO_DELTAS)} ecology successor source deltas; 79 historical native-source template identities, one exact archived/replaced warning, selected authentic whale and pop bank; no retired engine or rejected vocal assets')

wrong_style=copy.deepcopy(style_b_successor);wrong_style['AddedHUDArt'].append({'Path':wav})
must_fail(lambda:selection_integrity(m,successor,style_b=wrong_style))

wrong_ambient=copy.deepcopy(ambient_successor);wrong_ambient['Files'].append({'Path':wav})
must_fail(lambda:selection_integrity(m,successor,ambient=wrong_ambient))

wrong_native=copy.deepcopy(native_successor);wrong_native['Files'].append({'Path':wav})
must_fail(lambda:selection_integrity(m,successor,native=wrong_native))

wrong_admission=copy.deepcopy(admission_successor);wrong_admission['AddedAssets'].append({'Path':wav})
must_fail(lambda:selection_integrity(m,successor,admission=wrong_admission))

wrong_guard=copy.deepcopy(guard_successor);wrong_guard['Files'].append({'Path':wav})
must_fail(lambda:selection_integrity(m,successor,guard=wrong_guard))

wrong_fixed=copy.deepcopy(fixed_successor);wrong_fixed['Files'].append({'Path':wav})
must_fail(lambda:selection_integrity(m,successor,fixed=wrong_fixed))
wrong_fixed=copy.deepcopy(fixed_successor);next(r for r in wrong_fixed['Files']if r['Path']=='src/overhaul_ui/OverhaulUIController.luau')['BaseSHA256']='0'*64
must_fail(lambda:selection_integrity(m,successor,fixed=wrong_fixed))
wrong_fixed=copy.deepcopy(fixed_successor);wrong_fixed['Files'].append(copy.deepcopy(wrong_fixed['Files'][0]))
must_fail(lambda:selection_integrity(m,successor,fixed=wrong_fixed))
fixed_path='src/overhaul_ui/OverhaulUIGarageViews.luau'
must_fail(lambda:selection_integrity(m,successor,{fixed_path:(ROOT/fixed_path).read_bytes()+b'\n'}))
for lifecycle_path in ('src/submarine/SubmarineCosmeticGear.luau','tests/test_submarine_v12_module_client_integration.luau'):
    must_fail(lambda:exact_fixed(fixed_successor,{lifecycle_path:(ROOT/lifecycle_path).read_bytes()+b'\n'}))
    wrong_lifecycle=copy.deepcopy(fixed_successor);next(r for r in wrong_lifecycle['Files']if r['Path']==lifecycle_path)['BaseSHA256']='0'*64
    must_fail(lambda:exact_fixed(wrong_lifecycle))
print('PASS fixed-frame loadout audio successor: exact predecessor source chain, selected audio media unchanged')


# New artifact-specific negatives exercise exact immutable predecessor and
# additions without mutating any real files.
old_art_path=next(p for p in ART08_OBSERVED if p not in ART08_ADDED)
new_art_path=next(iter(ART08_ADDED))
wrong_observed=dict(ART08_OBSERVED);wrong_observed[old_art_path]=('0'*64,wrong_observed[old_art_path][1]);must_fail(lambda:exact_art08(ART08_DOC,wrong_observed))
wrong_observed=dict(ART08_OBSERVED);wrong_observed.pop(old_art_path);must_fail(lambda:exact_art08(ART08_DOC,wrong_observed))
wrong_observed=dict(ART08_OBSERVED);wrong_observed[ART08_PREFIX+'unexpected.png']=('0'*64,1);must_fail(lambda:exact_art08(ART08_DOC,wrong_observed))
wrong_observed=dict(ART08_OBSERVED);wrong_observed[new_art_path]=('0'*64,wrong_observed[new_art_path][1]);must_fail(lambda:exact_art08(ART08_DOC,wrong_observed))
wrong_art=copy.deepcopy(ART08_DOC);wrong_art['AddedArtFiles'].append(copy.deepcopy(wrong_art['AddedArtFiles'][0]));must_fail(lambda:exact_art08(wrong_art))
wrong_art=copy.deepcopy(ART08_DOC);wrong_art['AddedArtFiles'][0]['Path']=old_art_path;must_fail(lambda:exact_art08(wrong_art))
wrong_art=copy.deepcopy(ART08_DOC);wrong_art['AddedArtFiles'][0]['Path']=ART08_PREFIX+'../forged.glb';must_fail(lambda:exact_art08(wrong_art))
wrong_art=copy.deepcopy(ART08_DOC);wrong_art['AddedArtFiles'][0]['Path']='assets/unauthorized.glb';must_fail(lambda:exact_art08(wrong_art))
wrong_art=copy.deepcopy(ART08_DOC);wrong_art['VerificationDeltas'][0]['BaseSHA256']='0'*64;must_fail(lambda:exact_art08(wrong_art))
wrong_art=copy.deepcopy(ART08_DOC);wrong_art['NativeStudioVerified']=True;must_fail(lambda:exact_art08(wrong_art))
new_verifier=next(iter(ART08_VERIFIER));must_fail(lambda:exact_art08(ART08_DOC,verify_override={new_verifier:(ROOT/new_verifier).read_bytes()+b'\n'}))
print(f'PASS exact art checkpoint08: {len(ART08_ADDED)} approved add-only files, 172 actual GLBs under 20k, 35 families/systems incl 29 fish; all original 1035 art files preserved, no native activation; exact tamper negatives passed')

# Exact successor negative cases: altered/omitted prior or new rows, unknown
# additions, path escapes, changed predecessor/verifier and false native claim.
old09=next(p for p in ART09_FULL_OBSERVED if p not in ART09_ADDED)
new09=next(iter(ART09_ADDED))
bad=dict(ART09_FULL_OBSERVED);bad[old09]=('0'*64,bad[old09][1]);must_fail(lambda:exact_art09(ART09_DOC,bad))
bad=dict(ART09_FULL_OBSERVED);bad.pop(old09);must_fail(lambda:exact_art09(ART09_DOC,bad))
bad=dict(ART09_FULL_OBSERVED);bad[new09]=('0'*64,bad[new09][1]);must_fail(lambda:exact_art09(ART09_DOC,bad))
bad=dict(ART09_FULL_OBSERVED);bad.pop(new09);must_fail(lambda:exact_art09(ART09_DOC,bad))
bad=dict(ART09_FULL_OBSERVED);bad[ART09_PREFIX+'unauthorized.png']=('0'*64,1);must_fail(lambda:exact_art09(ART09_DOC,bad))
bad=dict(ART09_FULL_OBSERVED);bad['art/unreviewed_extra.png']=('0'*64,1);must_fail(lambda:exact_art09(ART09_DOC,bad))
wrong=copy.deepcopy(ART09_DOC);wrong['AddedArtFiles'].append(copy.deepcopy(wrong['AddedArtFiles'][0]));must_fail(lambda:exact_art09(wrong))
wrong=copy.deepcopy(ART09_DOC);wrong['AddedArtFiles'][0]['Path']=old09;must_fail(lambda:exact_art09(wrong))
wrong=copy.deepcopy(ART09_DOC);wrong['AddedArtFiles'][0]['Path']=ART09_PREFIX+'../forged.glb';must_fail(lambda:exact_art09(wrong))
wrong=copy.deepcopy(ART09_DOC);wrong['AddedArtFiles'][0]['Path']='assets/unapproved.glb';must_fail(lambda:exact_art09(wrong))
wrong=copy.deepcopy(ART09_DOC);wrong['VerificationDeltas'][0]['BaseSHA256']='0'*64;must_fail(lambda:exact_art09(wrong))
wrong=copy.deepcopy(ART09_DOC);wrong['NativeStudioVerified']=True;must_fail(lambda:exact_art09(wrong))
q=next(iter(ART09_VERIFIER));must_fail(lambda:exact_art09(ART09_DOC,verify_override={q:(ROOT/q).read_bytes()+b'\n'}))
print('PASS exact art checkpoint09: one genuine selected East Deep landmark, 2 actual GLBs under 20k, all 1873 prior art rows and runtime trees preserved, no native activation; 13 exact tamper negatives')

# Construction source-specific tamper negatives, no real file mutations.
con_doc=copy.deepcopy(CONSTRUCTION_DOC);con_doc['NativeEnabled']=True;must_fail(lambda:exact_construction(con_doc))
con_doc=copy.deepcopy(CONSTRUCTION_DOC);con_doc['HistoricalArt09SuccessorSHA256']='0'*64;must_fail(lambda:exact_construction(con_doc))
con_doc=copy.deepcopy(CONSTRUCTION_DOC);con_doc['Files'].append(copy.deepcopy(con_doc['Files'][0]));must_fail(lambda:exact_construction(con_doc))
con_doc=copy.deepcopy(CONSTRUCTION_DOC);con_doc['Files'].pop();must_fail(lambda:exact_construction(con_doc))
con_doc=copy.deepcopy(CONSTRUCTION_DOC);con_doc['Files'][0]['Path']='assets/unreviewed.glb';must_fail(lambda:exact_construction(con_doc))
con_doc=copy.deepcopy(CONSTRUCTION_DOC);con_doc['Files'][0]['Path']='art/unreviewed.glb';must_fail(lambda:exact_construction(con_doc))
con_doc=copy.deepcopy(CONSTRUCTION_DOC);next(r for r in con_doc['Files'] if r['BaseSHA256'] is not None)['BaseSHA256']='0'*64;must_fail(lambda:exact_construction(con_doc))
con_doc=copy.deepcopy(CONSTRUCTION_DOC);next(r for r in con_doc['Files'] if r['Path']=='src/aquarium/AquariumConstructionDomain.luau')['SHA256']='0'*64;must_fail(lambda:exact_construction(con_doc))
con_cfg='src/aquarium/AquariumConstructionNativeConfig.luau';must_fail(lambda:exact_construction(CONSTRUCTION_DOC,{con_cfg:(ROOT/con_cfg).read_bytes().replace(b'Enabled=false',b'Enabled=true')}))
con_path='src/aquarium/AquariumProfile.luau';must_fail(lambda:exact_construction(CONSTRUCTION_DOC,{con_path:(ROOT/con_path).read_bytes()+b'\n'}))
con_test=next(iter(CONSTRUCTION_TEST_BASE));must_fail(lambda:exact_construction(CONSTRUCTION_DOC,{con_test:(ROOT/con_test).read_bytes()+b'\n'}))
print('PASS exact granular construction source successor: 26 scoped source/test/tool/doc changes plus 2 verification deltas, 4 new source modules, all 1888 art and historical source preimages preserved; native configuration remains disabled, 11 exact negatives')

# New exact multi-fish and support-specific tamper negatives.
m=copy.deepcopy(MULTI_DOC);m['NativeEnabled']=True;must_fail(lambda:exact_multifish(m))
m=copy.deepcopy(MULTI_DOC);m['HistoricalConstructionSuccessorSHA256']='0'*64;must_fail(lambda:exact_multifish(m))
m=copy.deepcopy(MULTI_DOC);m['Files'].append(copy.deepcopy(m['Files'][0]));must_fail(lambda:exact_multifish(m))
m=copy.deepcopy(MULTI_DOC);m['Files'].pop();must_fail(lambda:exact_multifish(m))
m=copy.deepcopy(MULTI_DOC);m['Files'][0]['Path']='assets/unreviewed.glb';must_fail(lambda:exact_multifish(m))
m=copy.deepcopy(MULTI_DOC);m['Files'][0]['Path']='art/unreviewed.glb';must_fail(lambda:exact_multifish(m))
m=copy.deepcopy(MULTI_DOC);next(r for r in m['Files']if r['BaseSHA256'] is not None)['BaseSHA256']='0'*64;must_fail(lambda:exact_multifish(m))
m=copy.deepcopy(MULTI_DOC);next(r for r in m['Files']if r['Path']=='src/aquarium/AquariumConstructionDomain.luau')['SHA256']='0'*64;must_fail(lambda:exact_multifish(m))
q='src/aquarium/AquariumConstructionNativeConfig.luau';must_fail(lambda:exact_multifish(MULTI_DOC,{q:(ROOT/q).read_bytes().replace(b'Enabled=false',b'Enabled=true')}))
q='src/aquarium/AquariumProfile.luau';must_fail(lambda:exact_multifish(MULTI_DOC,{q:(ROOT/q).read_bytes()+b'\n'}))
q=next(iter(MULTI_TEST_BASE));must_fail(lambda:exact_multifish(MULTI_DOC,{q:(ROOT/q).read_bytes()+b'\n'}))
print('PASS exact multi-fish/glass support source successor, historical construction/art/media preimages preserved, native disabled, 11 tamper negatives')

# Exact final art10 negative probes: do not weaken historical tests or allow
# extra files, old content drift, source/native assertion, or verifier mutation.
old10=next(p for p in ART10_FULL_OBSERVED if p not in ART10_ADDED)
new10=next(iter(ART10_ADDED))
bad=dict(ART10_FULL_OBSERVED);bad[old10]=('0'*64,bad[old10][1]);must_fail(lambda:exact_art10(ART10_DOC,bad))
bad=dict(ART10_FULL_OBSERVED);bad.pop(old10);must_fail(lambda:exact_art10(ART10_DOC,bad))
bad=dict(ART10_FULL_OBSERVED);bad[new10]=('0'*64,bad[new10][1]);must_fail(lambda:exact_art10(ART10_DOC,bad))
bad=dict(ART10_FULL_OBSERVED);bad.pop(new10);must_fail(lambda:exact_art10(ART10_DOC,bad))
bad=dict(ART10_FULL_OBSERVED);bad[ART10_PREFIX+'unauthorized.png']=('0'*64,1);must_fail(lambda:exact_art10(ART10_DOC,bad))
bad=dict(ART10_FULL_OBSERVED);bad['art/unreviewed_extra.png']=('0'*64,1);must_fail(lambda:exact_art10(ART10_DOC,bad))
wrong=copy.deepcopy(ART10_DOC);wrong['AddedArtFiles'].append(copy.deepcopy(wrong['AddedArtFiles'][0]));must_fail(lambda:exact_art10(wrong))
wrong=copy.deepcopy(ART10_DOC);wrong['AddedArtFiles'][0]['Path']=old10;must_fail(lambda:exact_art10(wrong))
wrong=copy.deepcopy(ART10_DOC);wrong['AddedArtFiles'][0]['Path']=ART10_PREFIX+'../forged.glb';must_fail(lambda:exact_art10(wrong))
wrong=copy.deepcopy(ART10_DOC);wrong['AddedArtFiles'][0]['Path']='assets/unapproved.glb';must_fail(lambda:exact_art10(wrong))
wrong=copy.deepcopy(ART10_DOC);wrong['VerificationDeltas'][0]['BaseSHA256']='0'*64;must_fail(lambda:exact_art10(wrong))
wrong=copy.deepcopy(ART10_DOC);wrong['NativeStudioVerified']=True;must_fail(lambda:exact_art10(wrong))
q=next(iter(ART10_VERIFIER));must_fail(lambda:exact_art10(ART10_DOC,verify_override={q:(ROOT/q).read_bytes()+b'\n'}))
print('PASS exact full aquarium art checkpoint10: all prior multi-fish runtime and 1888 art rows immutable, 884 source-only bindings, all new raw meshes under 20k, 13 strict tamper negatives; no native activation')

# Exact add-only reef15 negative checks; old art guards remain active.
old11=next(p for p in ART11_FULL_OBSERVED if p not in ART11_ADDED)
new11=next(iter(ART11_ADDED))
bad11=dict(ART11_FULL_OBSERVED);bad11[old11]=('0'*64,bad11[old11][1]);must_fail(lambda:exact_art11(ART11_DOC,bad11))
bad11=dict(ART11_FULL_OBSERVED);bad11.pop(old11);must_fail(lambda:exact_art11(ART11_DOC,bad11))
bad11=dict(ART11_FULL_OBSERVED);bad11[new11]=('0'*64,bad11[new11][1]);must_fail(lambda:exact_art11(ART11_DOC,bad11))
bad11=dict(ART11_FULL_OBSERVED);bad11.pop(new11);must_fail(lambda:exact_art11(ART11_DOC,bad11))
bad11=dict(ART11_FULL_OBSERVED);bad11[ART11_PREFIX+'unauthorized.png']=('0'*64,1);must_fail(lambda:exact_art11(ART11_DOC,bad11))
bad11=dict(ART11_FULL_OBSERVED);bad11['art/unreviewed_extra.png']=('0'*64,1);must_fail(lambda:exact_art11(ART11_DOC,bad11))
wrong11=copy.deepcopy(ART11_DOC);wrong11['AddedArtFiles'].append(copy.deepcopy(wrong11['AddedArtFiles'][0]));must_fail(lambda:exact_art11(wrong11))
wrong11=copy.deepcopy(ART11_DOC);wrong11['AddedArtFiles'][0]['Path']=old11;must_fail(lambda:exact_art11(wrong11))
wrong11=copy.deepcopy(ART11_DOC);wrong11['AddedArtFiles'][0]['Path']=ART11_PREFIX+'../forged.glb';must_fail(lambda:exact_art11(wrong11))
wrong11=copy.deepcopy(ART11_DOC);wrong11['AddedArtFiles'][0]['Path']='assets/unapproved.glb';must_fail(lambda:exact_art11(wrong11))
wrong11=copy.deepcopy(ART11_DOC);wrong11['VerificationDeltas'][0]['BaseSHA256']='0'*64;must_fail(lambda:exact_art11(wrong11))
wrong11=copy.deepcopy(ART11_DOC);wrong11['NativeStudioVerified']=True;must_fail(lambda:exact_art11(wrong11))
q11=next(iter(ART11_VERIFIER));must_fail(lambda:exact_art11(ART11_DOC,verify_override={q11:(ROOT/q11).read_bytes()+b'\n'}))
print('PASS exact source-only 15 reef fish checkpoint11: 45 actual raw variants under20k; 315 loops and 23040 independent current weighted poses; 3914 prior art rows preserved; 13 exact tamper negatives, no activation')

# Exact add-only next14 negative checks; old art guards remain active.
old11=next(p for p in ART12_FULL_OBSERVED if p not in ART12_ADDED)
new11=next(iter(ART12_ADDED))
bad11=dict(ART12_FULL_OBSERVED);bad11[old11]=('0'*64,bad11[old11][1]);must_fail(lambda:exact_art12(ART12_DOC,bad11))
bad11=dict(ART12_FULL_OBSERVED);bad11.pop(old11);must_fail(lambda:exact_art12(ART12_DOC,bad11))
bad11=dict(ART12_FULL_OBSERVED);bad11[new11]=('0'*64,bad11[new11][1]);must_fail(lambda:exact_art12(ART12_DOC,bad11))
bad11=dict(ART12_FULL_OBSERVED);bad11.pop(new11);must_fail(lambda:exact_art12(ART12_DOC,bad11))
bad11=dict(ART12_FULL_OBSERVED);bad11[ART12_PREFIX+'unauthorized.png']=('0'*64,1);must_fail(lambda:exact_art12(ART12_DOC,bad11))
bad11=dict(ART12_FULL_OBSERVED);bad11['art/unreviewed_extra.png']=('0'*64,1);must_fail(lambda:exact_art12(ART12_DOC,bad11))
wrong11=copy.deepcopy(ART12_DOC);wrong11['AddedArtFiles'].append(copy.deepcopy(wrong11['AddedArtFiles'][0]));must_fail(lambda:exact_art12(wrong11))
wrong11=copy.deepcopy(ART12_DOC);wrong11['AddedArtFiles'][0]['Path']=old11;must_fail(lambda:exact_art12(wrong11))
wrong11=copy.deepcopy(ART12_DOC);wrong11['AddedArtFiles'][0]['Path']=ART12_PREFIX+'../forged.glb';must_fail(lambda:exact_art12(wrong11))
wrong11=copy.deepcopy(ART12_DOC);wrong11['AddedArtFiles'][0]['Path']='assets/unapproved.glb';must_fail(lambda:exact_art12(wrong11))
wrong11=copy.deepcopy(ART12_DOC);wrong11['VerificationDeltas'][0]['BaseSHA256']='0'*64;must_fail(lambda:exact_art12(wrong11))
wrong11=copy.deepcopy(ART12_DOC);wrong11['NativeStudioVerified']=True;must_fail(lambda:exact_art12(wrong11))
q11=next(iter(ART12_VERIFIER));must_fail(lambda:exact_art12(ART12_DOC,verify_override={q11:(ROOT/q11).read_bytes()+b'\n'}))
print('PASS exact source-only 14 marine/river fish checkpoint12: 42 actual raw variants under20k; 294 loops and 21504 independent current weighted poses; 4258 prior art rows preserved; 13 exact tamper negatives, no activation')

# Exact add-only third13 negative checks; old art guards remain active.
old11=next(p for p in ART13_FULL_OBSERVED if p not in ART13_ADDED)
new11=next(iter(ART13_ADDED))
bad11=dict(ART13_FULL_OBSERVED);bad11[old11]=('0'*64,bad11[old11][1]);must_fail(lambda:exact_art13(ART13_DOC,bad11))
bad11=dict(ART13_FULL_OBSERVED);bad11.pop(old11);must_fail(lambda:exact_art13(ART13_DOC,bad11))
bad11=dict(ART13_FULL_OBSERVED);bad11[new11]=('0'*64,bad11[new11][1]);must_fail(lambda:exact_art13(ART13_DOC,bad11))
bad11=dict(ART13_FULL_OBSERVED);bad11.pop(new11);must_fail(lambda:exact_art13(ART13_DOC,bad11))
bad11=dict(ART13_FULL_OBSERVED);bad11[ART13_PREFIX+'unauthorized.png']=('0'*64,1);must_fail(lambda:exact_art13(ART13_DOC,bad11))
bad11=dict(ART13_FULL_OBSERVED);bad11['art/unreviewed_extra.png']=('0'*64,1);must_fail(lambda:exact_art13(ART13_DOC,bad11))
wrong11=copy.deepcopy(ART13_DOC);wrong11['AddedArtFiles'].append(copy.deepcopy(wrong11['AddedArtFiles'][0]));must_fail(lambda:exact_art13(wrong11))
wrong11=copy.deepcopy(ART13_DOC);wrong11['AddedArtFiles'][0]['Path']=old11;must_fail(lambda:exact_art13(wrong11))
wrong11=copy.deepcopy(ART13_DOC);wrong11['AddedArtFiles'][0]['Path']=ART13_PREFIX+'../forged.glb';must_fail(lambda:exact_art13(wrong11))
wrong11=copy.deepcopy(ART13_DOC);wrong11['AddedArtFiles'][0]['Path']='assets/unapproved.glb';must_fail(lambda:exact_art13(wrong11))
wrong11=copy.deepcopy(ART13_DOC);wrong11['VerificationDeltas'][0]['BaseSHA256']='0'*64;must_fail(lambda:exact_art13(wrong11))
wrong11=copy.deepcopy(ART13_DOC);wrong11['NativeStudioVerified']=True;must_fail(lambda:exact_art13(wrong11))
q11=next(iter(ART13_VERIFIER));must_fail(lambda:exact_art13(ART13_DOC,verify_override={q11:(ROOT/q11).read_bytes()+b'\n'}))
print('PASS exact source-only 13 deep/open-ocean fish checkpoint13: 39 actual raw variants under20k; 273 loops and 19968 independent current weighted poses; 4503 prior art rows preserved; 13 exact tamper negatives, no activation')
