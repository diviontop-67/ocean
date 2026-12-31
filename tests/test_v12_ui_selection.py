"""Exact UI successor provenance. No native Studio actions or external assets."""
from pathlib import Path
import hashlib
import json
import copy
import struct, re
from PIL import Image

ROOT = Path(__file__).resolve().parents[1]
BASE = '809d2b7d06f25eeac3fa764c3cd1ed408aa94b7a'
REFINEMENT_BASE = '17fd268c8f5875a83cefbb0bf0027ce6f891c40f'
RETENTION_BASE = '2d9f2b63c8d88c6d502c4b6ece66321b9444c6c9'
ECOLOGY_BASE = '48ab8a7637200a45a3261157544fcbd95effa499'
HISTORICAL_COMBAT_SHA = 'f08f7ac65c52dd9ae69b7a3e306acb5b87e5f0b7d98f78e0a1a73480eed09df2'
ECOLOGY_BASE_ASSETS = {'Files':442,'Bytes':288250723,'SHA256':'596c40242a07cba21b37f267723fb889f40a222695647bbae5960d127211d070'}
ECOLOGY_BASE_SOURCE = {'Files':102,'Bytes':2540376,'SHA256':'533f961a8c4b0b83ee23f4ab3ba08fbf0d3bab88850270765e3e466406f16664'}
EXPECTED_ECOLOGY_PATHS = {
    'docs/overhaul/BAIT_PROFILE_EVIDENCE.md',
    'docs/overhaul/CREATURE_ECOLOGY_HANDOFF.md',
    'docs/overhaul/ECOLOGY_PRESENTATION_CONTRACT.md',
    'docs/overhaul/ECOLOGY_RUNTIME_QA.md',
    'docs/overhaul/SONAR_LURE_AUTHORITY.md',
    'src/aquarium/AquariumRules.luau',
    'src/aquarium/AquariumService.luau',
    'src/aquarium/ProfileStore.luau',
    'src/overhaul_ui/OverhaulUIController.luau',
    'src/overhaul_ui/OverhaulUILayout.luau',
    'src/overhaul_ui/OverhaulUIModel.luau',
    'src/overhaul_ui/OverhaulUIViews.luau',
    'src/subcapture/CreatureAttackRules.luau',
    'src/subcapture/CreatureEncounterService.luau',
    'src/subcapture/CreatureLureRules.luau',
    'src/subcapture/CreatureReactionVfxClient.luau',
    'src/subcapture/CreatureReactionVfxRules.luau',
    'src/subcapture/CreatureRules.luau',
    'src/subcapture/SonarCueRules.luau',
    'src/subcapture/SubCaptureClient.luau',
    'src/subcapture/SubCaptureService.luau',
    'src/submarine/SubmarineBootstrap.server.luau',
    'src/submarine/SubmarineClient.client.luau',
    'src/submarine/SubmarineFlightMath.luau',
    'src/submarine/SubmarineRigClient.luau',
    'src/submarine/SubmarineSessionService.luau',
    'tests/test_submarine_v12_bootstrap_integration.luau',
    'tests/test_submarine_v12_rig_client_integration.luau',
    'tests/test_v12_audio_selection.py',
    'tests/test_v12_bait_ui.luau',
    'tests/test_v12_bait_unlocks.luau',
    'tests/test_v12_bounded_sonar.luau',
    'tests/test_v12_capture_devices.luau',
    'tests/test_v12_capture_flight_endtoend.luau',
    'tests/test_v12_client_ui_entry.luau',
    'tests/test_v12_creature_attack_ecology.luau',
    'tests/test_v12_creature_choreography.luau',
    'tests/test_v12_creature_ecology.luau',
    'tests/test_v12_creature_hold_motion.luau',
    'tests/test_v12_creature_reaction_vfx.luau',
    'tests/test_v12_deployment.py',
    'tests/test_v12_ecology_client_presentation.luau',
    'tests/test_v12_lure_authority_integration.luau',
    'tests/test_v12_lure_service_route.luau',
    'tests/test_v12_retention_quest_proofs.luau',
    'tests/test_v12_sonar_specials.luau',
    'tests/test_v12_subcapture.luau',
    'tests/test_v12_timed_capture_windows.luau',
    'tests/test_v12_ui_selection.py',
    'tools/overhaul_ui_fixture/render_fixture.luau',
    'tools/v12_deployment_manifest.json',
}  # FINAL_ECOLOGY_PATHS
EXPECTED_NEW_ECOLOGY_SOURCE = {
    'src/subcapture/CreatureAttackRules.luau',
    'src/subcapture/CreatureLureRules.luau',
    'src/subcapture/SonarCueRules.luau',
}
COMBAT_BASE = '0b0bae61c930961fc3f698eaa66e0c8d89f90ca9'
HISTORICAL_RETENTION_SHA = '34b0b6c26af4aae3709a0798b4cf54ec3a598184458f286262053d44d1111361'
COMBAT_BASE_ASSETS = {'Files':442,'Bytes':288250723,'SHA256':'596c40242a07cba21b37f267723fb889f40a222695647bbae5960d127211d070'}
COMBAT_BASE_SOURCE = {'Files':100,'Bytes':2478683,'SHA256':'f1cfd6b5b8740e36cb32afe4ba7462679033b7b1d2784c5fa335aa8cac11795f'}
EXPECTED_COMBAT_PATHS = {
    'docs/overhaul/CAPTURE_PRESENTATION_CONTRACT.md',
    'docs/overhaul/CAPTURE_RUNTIME_QA.md',
    'docs/overhaul/CAPTURE_SKILL_HANDOFF.md',
    'docs/overhaul/SUBMARINE_SOFT_FOCUS.md',
    'src/overhaul_ui/OverhaulUIController.luau',
    'src/overhaul_ui/OverhaulUILayout.luau',
    'src/overhaul_ui/OverhaulUIModel.luau',
    'src/subcapture/ArcadeControlService.luau',
    'src/subcapture/CaptureSkillRules.luau',
    'src/subcapture/CreatureEncounterService.luau',
    'src/subcapture/CreatureReactionVfxRules.luau',
    'src/subcapture/CreatureRules.luau',
    'src/subcapture/CreatureVfxClient.luau',
    'src/subcapture/CreatureVfxTiming.luau',
    'src/subcapture/SubCaptureClient.luau',
    'src/subcapture/SubCaptureService.luau',
    'src/submarine/SubmarineBootstrap.server.luau',
    'src/submarine/SubmarineCameraController.luau',
    'src/submarine/SubmarineClient.client.luau',
    'src/submarine/SubmarineClientController.luau',
    'src/submarine/SubmarineRigClient.luau',
    'src/submarine/SubmarineSessionService.luau',
    'src/submarine/SubmarineSoftFocusRules.luau',
    'src/submarine/SubmarineVisualRig.luau',
    'tests/helpers/CompleteCaptureChallenge.luau',
    'tests/test_submarine_v12_bootstrap_integration.luau',
    'tests/test_submarine_v12_rig_client_integration.luau',
    'tests/test_v12_arcade_control.luau',
    'tests/test_v12_audio_selection.py',
    'tests/test_v12_bubble_bead_presentation.luau',
    'tests/test_v12_capture_aquarium_integration.luau',
    'tests/test_v12_capture_challenge_durable.luau',
    'tests/test_v12_capture_devices.luau',
    'tests/test_v12_capture_flight_endtoend.luau',
    'tests/test_v12_capture_mass_escrow_contract.luau',
    'tests/test_v12_capture_skill_rules.luau',
    'tests/test_v12_capture_skill_ui.luau',
    'tests/test_v12_client_ui_entry.luau',
    'tests/test_v12_creature_choreography.luau',
    'tests/test_v12_deployment.py',
    'tests/test_v12_subcapture.luau',
    'tests/test_v12_submarine_soft_focus.luau',
    'tests/test_v12_timed_capture_windows.luau',
    'tests/test_v12_ui_selection.py',
    'tests/test_v12_winning_transfer_focus.luau',
    'tools/overhaul_ui_fixture/render_fixture.luau',
    'tools/v12_deployment_manifest.json',
}  # FINAL_COMBAT_PATHS
EXPECTED_NEW_COMBAT_SOURCE = {
    'src/subcapture/CaptureSkillRules.luau',
    'src/submarine/SubmarineSoftFocusRules.luau',
}
HISTORICAL_REFINEMENT_SHA = '1212e75d08544ca28d4db7c96c1f129d065d588172880ce06eca4a69c0afaaf1'
RETENTION_OLD_ASSET_TREE = {'Files':440,'Bytes':287907416,'SHA256':'36154073f0b45d5d81e7dbd219e004ad57969bf3fe1b096dbebc000f8b170ab0'}
RETENTION_OLD_SOURCE_TREE = {'Files':97,'Bytes':2390408,'SHA256':'43e5b8cdc542d75848d7f50fa715738bb19fb0b648a5737d47fd1c256b587653'}
EXPECTED_RETENTION_PATHS = {
    'docs/overhaul/MONETIZATION_PASS_CONTRACT.md',
    'docs/overhaul/RETENTION_ECONOMY.md',
    'docs/overhaul/RETENTION_MEASUREMENT.md',
    'docs/overhaul/RETENTION_RUNTIME_QA.md',
    'src/aquarium/AquariumCatalog.luau',
    'src/aquarium/AquariumProfile.luau',
    'src/aquarium/AquariumRules.luau',
    'src/aquarium/AquariumService.luau',
    'src/aquarium/GameplayMetrics.luau',
    'src/aquarium/MonetizationCatalog.luau',
    'src/aquarium/PassEntitlementService.luau',
    'src/aquarium/ProfileStore.luau',
    'src/aquarium/ResearchProgressionService.luau',
    'src/aquarium/RetentionQuestRules.luau',
    'src/overhaul_ui/OverhaulUICollectionViews.luau',
    'src/overhaul_ui/OverhaulUIController.luau',
    'src/overhaul_ui/OverhaulUILayout.luau',
    'src/overhaul_ui/OverhaulUIModel.luau',
    'src/overhaul_ui/OverhaulUIViews.luau',
    'src/subcapture/SubCaptureService.luau',
    'src/submarine/SubmarineBootstrap.server.luau',
    'src/submarine/SubmarineClient.client.luau',
    'tests/test_aquarium_v12_retention_economy.luau',
    'tests/test_submarine_v12_bootstrap_integration.luau',
    'tests/test_v12_audio_selection.py',
    'tests/test_v12_capture_aquarium_integration.luau',
    'tests/test_v12_client_ui_entry.luau',
    'tests/test_v12_collection_ui.luau',
    'tests/test_v12_deployment.py',
    'tests/test_v12_pass_entitlements.luau',
    'tests/test_v12_retention_metrics.luau',
    'tests/test_v12_retention_quest_proofs.luau',
    'tests/test_v12_retention_ui.luau',
    'tests/test_v12_ui_selection.py',
    'tools/check_v12_deployment.py',
    'tools/overhaul_ui_fixture/render_fixture.luau',
    'tools/v12_deployment_manifest.json',
}  # FINAL_RETENTION_PATHS
EXPECTED_PASS_ASSETS = {
    'assets/ui/pass_icons/PassDoubleMoney.png',
    'assets/ui/pass_icons/manifest.json',
}
EXPECTED_NEW_RETENTION_SOURCE = {
    'src/aquarium/MonetizationCatalog.luau',
    'src/aquarium/PassEntitlementService.luau',
    'src/aquarium/RetentionQuestRules.luau',
}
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
        data = p.read_bytes();name=p.relative_to(ROOT).as_posix();sha,size=digest(data),len(data)
        if name.startswith('assets/'):
            sha,size=runtime.predecessor(RUNTIME_ROWS,name,sha,size)
            if sha is None:
                assert name in runtime.NEW_ASSET
                continue
        h.update(name.encode() + b'\0' + sha.encode() + b'\n')
        count += 1
        total += size
    return count, total, h.hexdigest()


def read_path(path):
    p = ROOT / path
    assert p.is_file() and p.resolve().is_relative_to(ROOT), path
    return p.read_bytes()


visual = load_exact('VISUAL_MERCHANT_SELECTION_MANIFEST.json', VISUAL_SHA)
load_exact('AUDIO_SELECTION_MANIFEST.json', AUDIO_SHA)
load_exact('AUDIO_VISUAL_SUCCESSOR_MANIFEST.json', AUDIO_VISUAL_SHA)
ui = load_exact('UI_SELECTION_MANIFEST.json', HISTORICAL_UI_SHA)
refinement = load_exact('UI_REFINEMENT_SUCCESSOR_MANIFEST.json', HISTORICAL_REFINEMENT_SHA)
retention = load_exact('RETENTION_SUCCESSOR_MANIFEST.json', HISTORICAL_RETENTION_SHA)
combat = load_exact('CAPTURE_SUCCESSOR_MANIFEST.json', HISTORICAL_COMBAT_SHA)
# The audit repairs only reviewed source/test/tool/docs and three archival
# filename corrections; all approved art/audio bytes remain immutable.
AUDIT_BASE = '86d41a74a97d5fcd1d7da7a20e5c5474eda33da3'
HISTORICAL_ECOLOGY_SHA = 'cb7f047f211857e7e17537878c0f82e5774fad57a1de66ac225e7bf4523ee8fe'
AUDIT_BASE_SOURCE = {'Files':105,'Bytes':2606185,'SHA256':'982ca8280649865890c3b3e8f0dad6b331cdb09be05deb68466e0107db2b1b4b'}
AUDIT_BASE_ASSETS = {'Files':442,'Bytes':288250723,'SHA256':'596c40242a07cba21b37f267723fb889f40a222695647bbae5960d127211d070'}
EXPECTED_AUDIT_PATHS = {
    '.github/workflows/validate.yml',
    '_ocean_look_uploads.psv',
    '_sky_v6_roblox_uploads.psv',
    'archive/uploads/FORMAT_NOTES.md',
    'archive/uploads/perms.raw.txt',
    'docs/QUALITY_GATES.md',
    'docs/overhaul/AUDIT_PROFILE_INTEGRITY_AND_READS.md',
    'docs/overhaul/AUDIT_RUNTIME_QA.md',
    'records/asset_ids/_asset_ids_ocean_looks.json',
    'src/aquarium/AquariumProfile.luau',
    'src/aquarium/AquariumRules.luau',
    'src/aquarium/AquariumService.luau',
    'src/aquarium/ProfileStore.luau',
    'src/aquarium/ResearchProgressionService.luau',
    'src/menu/MenuExperience.client.luau',
    'src/menu/MenuReturnOverlay.luau',
    'src/menu/MenuUI.luau',
    'src/overhaul_ui/OverhaulUIController.luau',
    'src/overhaul_ui/OverhaulUILayout.luau',
    'src/overhaul_ui/OverhaulUIModel.luau',
    'src/subcapture/ArcadeControlService.luau',
    'src/subcapture/SubCaptureService.luau',
    'src/submarine/SubmarineBootstrap.server.luau',
    'src/submarine/SubmarineSessionService.luau',
    'src/submarine/SubmarineWorldAdapter.luau',
    'src/voyage/VoyageConfig.luau',
    'src/voyage/VoyageData.luau',
    'src/voyage/VoyageGameValidator.luau',
    'src/voyage/VoyageLobbyServer.luau',
    'src/voyage/VoyageMenuServer.luau',
    'tests/test_aquarium_v12_capture_view.luau',
    'tests/test_aquarium_v12_growth_durable.luau',
    'tests/test_overhaul_v12_ui.luau',
    'tests/test_submarine_v12_bootstrap_integration.luau',
    'tests/test_submarine_v12_rig_ability.luau',
    'tests/test_v12_archive_formats.py',
    'tests/test_v12_audio_selection.py',
    'tests/test_v12_audit_crash_registry.luau',
    'tests/test_v12_audit_profile_efficiency.luau',
    'tests/test_v12_audit_profile_integrity.luau',
    'tests/test_v12_audit_progression_loss.luau',
    'tests/test_v12_audit_ui_return_board.luau',
    'tests/test_v12_bait_unlocks.luau',
    'tests/test_v12_bounded_sonar.luau',
    'tests/test_v12_capture_aquarium_integration.luau',
    'tests/test_v12_capture_flight_endtoend.luau',
    'tests/test_v12_luau_diagnostics.py',
    'tests/test_v12_lure_authority_integration.luau',
    'tests/test_v12_retention_quest_proofs.luau',
    'tests/test_v12_sonar_specials.luau',
    'tests/test_v12_studio_stop.py',
    'tests/test_v12_ui_selection.py',
    'tests/test_voyage_audit_reliability.luau',
    'tools/check_luau_diagnostics.py',
    'tools/luau_lsp_baseline.json',
    'tools/overhaul_ui_fixture/render_fixture.luau',
    'tools/sync_storm_ocean.sh',
    'tools/v12_deployment_manifest.json',
    'tools/validate.sh',
    # FINAL_AUDIT_PATHS
}
EXPECTED_NEW_AUDIT_SOURCE = {'src/menu/MenuReturnOverlay.luau'}
ARCHIVAL_RENAMES = {'_ocean_look_uploads.jsonl':'_ocean_look_uploads.psv', '_sky_v6_roblox_uploads.jsonl':'_sky_v6_roblox_uploads.psv', 'archive/uploads/perms.json':'archive/uploads/perms.raw.txt'}
# Performance successor: actual measured cosmetic/runtime improvement only.
PERF_BASE = 'ab96d0dbf96425d2839b9e0bb95d57263605755c'
HISTORICAL_AUDIT_SHA = '5c5de3dc6ed1db68aeee1a97fb45e5620dcb90f6834a4bbd5187b602b8bcd7f6'
PERF_BASE_SOURCE = {'Files':106,'Bytes':2690434,'SHA256':'b9ad6ced5138a7429b884a9143ccac2c9edae6f128a51b91e79b11676a449441'}
PERF_BASE_ASSETS = {'Files':442,'Bytes':288250723,'SHA256':'596c40242a07cba21b37f267723fb889f40a222695647bbae5960d127211d070'}
EXPECTED_PERF_PATHS = {
    'docs/overhaul/PERFORMANCE_BASELINE.md',
    'docs/overhaul/PERFORMANCE_CREATURE_VISIBILITY.md',
    'docs/overhaul/PERFORMANCE_RUNTIME_QA.md',
    'docs/overhaul/PERFORMANCE_WATER_OPTICS.md',
    'docs/overhaul/PERFORMANCE_WORLD_ART_VISITORS.md',
    'src/menu/MenuBootLoader.luau',
    'src/overhaul_ui/OverhaulUIController.luau',
    'src/overhaul_ui/OverhaulUIMapView.luau',
    'src/overhaul_world/AmbientSchoolPresentation.luau',
    'src/overhaul_world/AquariumExhibitPresentation.luau',
    'src/overhaul_world/VisitorPresentation.luau',
    'src/overhaul_world/VisualFrustum.luau',
    'src/overhaul_world/WorldAmbience.luau',
    'src/overhaul_world/WorldBuilder.luau',
    'src/overhaul_world/WorldEventPresentation.luau',
    'src/overhaul_world/WorldSurfacePresentation.luau',
    'src/overhaul_world/WorldVisualLOD.luau',
    'src/subcapture/CreatureMotion.luau',
    'src/subcapture/SubCaptureClient.luau',
    'src/submarine/SubmarineClient.client.luau',
    'src/submarine/SubmarineClientController.luau',
    'src/submarine/SubmarineWorldAdapter.luau',
    'tests/test_submarine_v12_roles_bindings.luau',
    'tests/test_v12_audio_regions.luau',
    'tests/test_v12_audio_selection.py',
    'tests/test_v12_audit_ui_return_board.luau',
    'tests/test_v12_capture_client_boundaries.luau',
    'tests/test_v12_client_ui_entry.luau',
    'tests/test_v12_creature_visual_performance.luau',
    'tests/test_v12_ecology_client_presentation.luau',
    'tests/test_v12_environment_optics_refit.luau',
    'tests/test_v12_map_navigation_input.luau',
    'tests/test_v12_performance_capture_sweep.luau',
    'tests/test_v12_performance_world_sweep.luau',
    'tests/test_v12_ui_selection.py',
    'tests/test_v12_visual_frustum.luau',
    'tests/test_v12_visual_frustum_adversarial.luau',
    'tests/test_v12_winning_transfer_focus.luau',
    'tests/test_v12_world_music_lifecycle.luau',
    'tests/test_v12_world_performance.luau',
    'tools/overhaul_ui_fixture/render_fixture.luau',
    'tools/v12_deployment_manifest.json',
    # FINAL_PERF_PATHS
}
EXPECTED_NEW_PERF_SOURCE = {
    'src/overhaul_world/VisualFrustum.luau',
    # FINAL_PERF_NEW_SOURCE
}
# HUD Wave 1 successor: reference-led actual exploration controls, instruments,
# minimap, and authenticated dock result presentation. No new art or economy.
HUD_BASE = 'f3547661a60c2e1bd92b932cc5d6ca78899ea092'
HISTORICAL_PERF_SHA = 'dbaaa10652715f4df168c9c4ea7ef957262bdd69350ca32a6c36afca4d7a987d'
HUD_BASE_SOURCE = {'Files':107,'Bytes':2734730,'SHA256':'5b77344ecec0f167f5d338d0cac73a34fb36e01566f811eaae8d6e3466166def'}
HUD_BASE_ASSETS = {'Files':442,'Bytes':288250723,'SHA256':'596c40242a07cba21b37f267723fb889f40a222695647bbae5960d127211d070'}
EXPECTED_HUD1_PATHS = {
    'docs/overhaul/HUD_DOCK_RECEIPT_PRESENTATION.md',
    'docs/overhaul/HUD_SCOPE_AND_PLAYER_REVIEW.md',
    'docs/overhaul/HUD_WAVE1_RUNTIME_QA.md',
    'docs/overhaul/RUNTIME_CONTRACT.md',
    'src/aquarium/AquariumCatalog.luau',
    'src/overhaul_ui/OverhaulDockReceiptRules.luau',
    'src/overhaul_ui/OverhaulDockReceiptView.luau',
    'src/overhaul_ui/OverhaulUIController.luau',
    'src/overhaul_ui/OverhaulUIHudComponents.luau',
    'src/overhaul_ui/OverhaulUIHudIconArt.luau',
    'src/overhaul_ui/OverhaulUILayout.luau',
    'src/overhaul_ui/OverhaulUIMiniMapRules.luau',
    'src/overhaul_ui/OverhaulUIMiniMapView.luau',
    'src/overhaul_ui/OverhaulUIModel.luau',
    'src/overhaul_ui/OverhaulUIViews.luau',
    'src/subcapture/CaptureSkillRules.luau',
    'src/subcapture/SubCaptureClient.luau',
    'src/subcapture/SubCaptureService.luau',
    'src/submarine/SubmarineBootstrap.server.luau',
    'src/submarine/SubmarineClient.client.luau',
    'src/submarine/SubmarineClientController.luau',
    'tests/test_aquarium_v12_map_binding_migration.luau',
    'tests/test_overhaul_v12_ui.luau',
    'tests/test_submarine_v12_bootstrap_integration.luau',
    'tests/test_v12_audio_selection.py',
    'tests/test_v12_bounded_sonar.luau',
    'tests/test_v12_capture_client_boundaries.luau',
    'tests/test_v12_capture_skill_rules.luau',
    'tests/test_v12_capture_skill_ui.luau',
    'tests/test_v12_client_ui_entry.luau',
    'tests/test_v12_creature_visual_performance.luau',
    'tests/test_v12_dock_receipt_presentation.luau',
    'tests/test_v12_ecology_client_presentation.luau',
    'tests/test_v12_flight_hud_icon_art.luau',
    'tests/test_v12_hud_capture_contract.luau',
    'tests/test_v12_hud_components.luau',
    'tests/test_v12_performance_capture_sweep.luau',
    'tests/test_v12_primary_sonar_cue.luau',
    'tests/test_v12_ui_minimap_rules.luau',
    'tests/test_v12_ui_minimap_view.luau',
    'tests/test_v12_ui_selection.py',
    'tests/test_v12_winning_transfer_focus.luau',
    'tools/overhaul_ui_fixture/render_fixture.luau',
    'tools/v12_deployment_manifest.json',
    # FINAL_HUD1_PATHS
}
EXPECTED_NEW_HUD1_SOURCE = {
    'src/overhaul_ui/OverhaulDockReceiptRules.luau',
    'src/overhaul_ui/OverhaulDockReceiptView.luau',
    'src/overhaul_ui/OverhaulUIHudComponents.luau',
    'src/overhaul_ui/OverhaulUIHudIconArt.luau',
    'src/overhaul_ui/OverhaulUIMiniMapRules.luau',
    'src/overhaul_ui/OverhaulUIMiniMapView.luau',
    # FINAL_HUD1_NEW_SOURCE
}
# HUD Wave 2 successor: actual owner, public, Journal, aquarium and title UI.
HUD2_BASE = 'eec2c625266bb9212aa18fcfbf24dc0cff916c13'
HISTORICAL_HUD1_SHA = 'd440ba34689e291e1b4c65fe658112515c6e54b6cf217b55ffdeca3aadc765ca'
HUD2_BASE_SOURCE = {'Files':113,'Bytes':2871226,'SHA256':'e46a63d30c84997dd87e5b2ee4ff811d1345aca7f1ee02481a83210e5628cf70'}
HUD2_BASE_ASSETS = {'Files':442,'Bytes':288250723,'SHA256':'596c40242a07cba21b37f267723fb889f40a222695647bbae5960d127211d070'}
EXPECTED_HUD2_PATHS = {
    'docs/overhaul/HUD_WAVE2_COLLECTION.md',
    'docs/overhaul/HUD_WAVE2_JOURNAL.md',
    'docs/overhaul/HUD_WAVE2_RUNTIME_QA.md',
    'docs/overhaul/HUD_WAVE2_TITLE_NAVIGATION.md',
    'src/aquarium/ResearchProgressionService.luau',
    'src/menu/MenuUI.luau',
    'src/overhaul_ui/OverhaulUICollectionViewRules.luau',
    'src/overhaul_ui/OverhaulUICollectionViews.luau',
    'src/overhaul_ui/OverhaulUIController.luau',
    'src/overhaul_ui/OverhaulUIGarageViews.luau',
    'src/overhaul_ui/OverhaulUIJournalRules.luau',
    'src/overhaul_ui/OverhaulUIJournalViews.luau',
    'src/overhaul_ui/OverhaulUIMapView.luau',
    'src/overhaul_ui/OverhaulUIModel.luau',
    'src/overhaul_ui/OverhaulUIViews.luau',
    'src/submarine/SubmarineClient.client.luau',
    'tests/test_overhaul_v12_ui.luau',
    'tests/test_v12_audio_selection.py',
    'tests/test_v12_audit_ui_return_board.luau',
    'tests/test_v12_client_ui_entry.luau',
    'tests/test_v12_collection_ui.luau',
    'tests/test_v12_collection_view_rules.luau',
    'tests/test_v12_garage_loadout_views.luau',
    'tests/test_v12_journal_rules.luau',
    'tests/test_v12_journal_views.luau',
    'tests/test_v12_title_touch_lobbies.luau',
    'tests/test_v12_ui_map_view.luau',
    'tests/test_v12_ui_selection.py',
    'tools/overhaul_ui_fixture/render_fixture.luau',
    'tools/v12_deployment_manifest.json',
    # FINAL_HUD2_PATHS
}
EXPECTED_NEW_HUD2_SOURCE = {
    'src/overhaul_ui/OverhaulUICollectionViewRules.luau',
    'src/overhaul_ui/OverhaulUIGarageViews.luau',
    'src/overhaul_ui/OverhaulUIJournalRules.luau',
    'src/overhaul_ui/OverhaulUIJournalViews.luau',
    # FINAL_HUD2_NEW_SOURCE
}
# Radial world successor: canonical actual geometry, ecology, routes, weather, chart and reviewed HUD fixes.
RADIAL_BASE = '4f31a5860404a62a68b204b8ae38d98acfab2565'
HISTORICAL_HUD2_SHA = '891b2949e58fad037ac698f1496d7315ab76926ef9b085cbd3d5158265f00dc4'
RADIAL_BASE_SOURCE = {'Files':117,'Bytes':2952725,'SHA256':'ff1594e0a70b5cb817034fc80416f2e926361fab5681673ab36ebe6cce9891cf'}
RADIAL_BASE_ASSETS = {'Files':442,'Bytes':288250723,'SHA256':'596c40242a07cba21b37f267723fb889f40a222695647bbae5960d127211d070'}
EXPECTED_RADIAL_PATHS = {
    'docs/overhaul/RADIAL_CHART_PRESENTATION.md',
    'docs/overhaul/RADIAL_ECOLOGY.md',
    'docs/overhaul/RADIAL_RUNTIME_QA.md',
    'docs/overhaul/RADIAL_VEHICLE_NAVIGATION.md',
    'docs/overhaul/RADIAL_WATER_PRESENTATION.md',
    'docs/overhaul/RADIAL_WORLD_GEOMETRY.md',
    'src/aquarium/EnvironmentalEventService.luau',
    'src/aquarium/ResearchProgressionService.luau',
    'src/overhaul_ui/OverhaulUICollectionViews.luau',
    'src/overhaul_ui/OverhaulUIController.luau',
    'src/overhaul_ui/OverhaulUILayout.luau',
    'src/overhaul_ui/OverhaulUIMapRules.luau',
    'src/overhaul_ui/OverhaulUIMapView.luau',
    'src/overhaul_ui/OverhaulUIMiniMapRules.luau',
    'src/overhaul_ui/OverhaulUIMiniMapView.luau',
    'src/overhaul_world/AmbientSchoolPresentation.luau',
    'src/overhaul_world/WorldAmbience.luau',
    'src/overhaul_world/WorldBuilder.luau',
    'src/overhaul_world/WorldConfig.luau',
    'src/overhaul_world/WorldEventPresentation.luau',
    'src/overhaul_world/WorldEventVisualRules.luau',
    'src/overhaul_world/WorldOpticsRules.luau',
    'src/overhaul_world/WorldSurfacePresentation.luau',
    'src/subcapture/CreatureEncounterService.luau',
    'src/subcapture/CreatureRules.luau',
    'src/subcapture/SubCaptureService.luau',
    'src/submarine/SubmarineBootstrap.server.luau',
    'src/submarine/SubmarineClient.client.luau',
    'src/submarine/SubmarineMapNavigation.luau',
    'src/submarine/SubmarineWorldAdapter.luau',
    'tests/test_overhaul_v12_ui.luau',
    'tests/test_v12_audio_regions.luau',
    'tests/test_v12_audio_selection.py',
    'tests/test_v12_capture_flight_endtoend.luau',
    'tests/test_v12_collection_ui.luau',
    'tests/test_v12_creature_ecology.luau',
    'tests/test_v12_creature_hold_motion.luau',
    'tests/test_v12_event_visual_rules.luau',
    'tests/test_v12_lure_authority_integration.luau',
    'tests/test_v12_map_navigation_input.luau',
    'tests/test_v12_radial_ecology.luau',
    'tests/test_v12_radial_geometry_contract.luau',
    'tests/test_v12_radial_vehicle_navigation.luau',
    'tests/test_v12_retention_quest_proofs.luau',
    'tests/test_v12_seabed_palette.luau',
    'tests/test_v12_ui_map_rules.luau',
    'tests/test_v12_ui_map_view.luau',
    'tests/test_v12_ui_minimap_rules.luau',
    'tests/test_v12_ui_minimap_view.luau',
    'tests/test_v12_ui_selection.py',
    'tests/test_v12_world_config.luau',
    'tests/test_v12_world_instance_budget.luau',
    'tests/test_v12_world_physical_routes.luau',
    'tests/test_v12_world_presentation_runtime.luau',
    'tools/overhaul_ui_fixture/render_fixture.luau',
    # FINAL_RADIAL_PATHS
}
EXPECTED_NEW_RADIAL_SOURCE = set()
# Approved Style B exact source-only successor. Earlier manifests and original media remain immutable.
STYLE_B_BASE='334ec9bc2c0b815fe2ed2ac3c9e9ac89ce85fc56'
HISTORICAL_RADIAL_SHA='fea8146ace310eb0d2879c3a5484cdaf0d0a497dc31ea0170eeef9ce656f4eed'
STYLE_B_BASE_SOURCE={'Files':117,'Bytes':3036410,'SHA256':'8bd8c85419f408ea01de09fb18f3b4bb1913ee36a7d1294fa08b4f8da2545784'}
STYLE_B_BASE_ASSETS={'Files':442,'Bytes':288250723,'SHA256':'596c40242a07cba21b37f267723fb889f40a222695647bbae5960d127211d070'}
EXPECTED_STYLE_B_PATHS={
    'docs/overhaul/HUD_STYLE_B.md',
    'src/overhaul_ui/HudAtlasManifest.luau',
    'src/overhaul_ui/HudAtlasPage1.luau',
    'src/overhaul_ui/HudAtlasPage2.luau',
    'src/overhaul_ui/HudAtlasPayload1_1.luau',
    'src/overhaul_ui/HudAtlasPayload1_2.luau',
    'src/overhaul_ui/HudAtlasPayload1_3.luau',
    'src/overhaul_ui/HudAtlasPayload1_4.luau',
    'src/overhaul_ui/HudAtlasPayload2_1.luau',
    'src/overhaul_ui/HudAtlasPayload2_2.luau',
    'src/overhaul_ui/HudAtlasPayload2_3.luau',
    'src/overhaul_ui/HudRasterPreview.luau',
    'src/overhaul_ui/OverhaulUIController.luau',
    'src/overhaul_ui/OverhaulUIHudComponents.luau',
    'src/overhaul_ui/OverhaulUIHudIconArt.luau',
    'src/overhaul_ui/OverhaulUILayout.luau',
    'src/overhaul_ui/OverhaulUITheme.luau',
    'src/submarine/SubmarineClient.client.luau',
    'tests/test_overhaul_v12_ui.luau',
    'tests/test_v12_audio_selection.py',
    'tests/test_v12_client_ui_entry.luau',
    'tests/test_v12_flight_hud_icon_art.luau',
    'tests/test_v12_hud_components.luau',
    'tests/test_v12_hud_raster_provider.luau',
    'tests/test_v12_hud_style_b_assets.py',
    'tests/test_v12_style_b_layout.luau',
    'tests/test_v12_ui_selection.py',
    'tools/overhaul_ui_fixture/render_fixture.luau',
    'tools/overhaul_ui_fixture/render_style_b_fixture.py',
    'tools/v12_deployment_manifest.json',
}
EXPECTED_STYLE_B_NEW_SOURCE={
    'src/overhaul_ui/HudAtlasManifest.luau',
    'src/overhaul_ui/HudAtlasPage1.luau',
    'src/overhaul_ui/HudAtlasPage2.luau',
    'src/overhaul_ui/HudAtlasPayload1_1.luau',
    'src/overhaul_ui/HudAtlasPayload1_2.luau',
    'src/overhaul_ui/HudAtlasPayload1_3.luau',
    'src/overhaul_ui/HudAtlasPayload1_4.luau',
    'src/overhaul_ui/HudAtlasPayload2_1.luau',
    'src/overhaul_ui/HudAtlasPayload2_2.luau',
    'src/overhaul_ui/HudAtlasPayload2_3.luau',
    'src/overhaul_ui/HudRasterPreview.luau',
}
EXPECTED_STYLE_B_ASSETS={
    'assets/ui/hud_style_b/HudAtlas1.png',
    'assets/ui/hud_style_b/HudAtlas2.png',
    'assets/ui/hud_style_b/atlas_manifest.json',
    'assets/ui/hud_style_b/source_svg/Ability.svg',
    'assets/ui/hud_style_b/source_svg/Aim.svg',
    'assets/ui/hud_style_b/source_svg/ArcLance.svg',
    'assets/ui/hud_style_b/source_svg/AttackFist.svg',
    'assets/ui/hud_style_b/source_svg/BubbleRepeater.svg',
    'assets/ui/hud_style_b/source_svg/Cargo.svg',
    'assets/ui/hud_style_b/source_svg/Claw.svg',
    'assets/ui/hud_style_b/source_svg/Close.svg',
    'assets/ui/hud_style_b/source_svg/Coin.svg',
    'assets/ui/hud_style_b/source_svg/Dock.svg',
    'assets/ui/hud_style_b/source_svg/Down.svg',
    'assets/ui/hud_style_b/source_svg/Fish.svg',
    'assets/ui/hud_style_b/source_svg/Grab.svg',
    'assets/ui/hud_style_b/source_svg/Health.svg',
    'assets/ui/hud_style_b/source_svg/Home.svg',
    'assets/ui/hud_style_b/source_svg/Index.svg',
    'assets/ui/hud_style_b/source_svg/Inventory.svg',
    'assets/ui/hud_style_b/source_svg/LookStick.svg',
    'assets/ui/hud_style_b/source_svg/Map.svg',
    'assets/ui/hud_style_b/source_svg/Merchant.svg',
    'assets/ui/hud_style_b/source_svg/More.svg',
    'assets/ui/hud_style_b/source_svg/MoveStick.svg',
    'assets/ui/hud_style_b/source_svg/Net.svg',
    'assets/ui/hud_style_b/source_svg/Quest.svg',
    'assets/ui/hud_style_b/source_svg/ReLevel.svg',
    'assets/ui/hud_style_b/source_svg/RollLeft.svg',
    'assets/ui/hud_style_b/source_svg/RollRight.svg',
    'assets/ui/hud_style_b/source_svg/Settings.svg',
    'assets/ui/hud_style_b/source_svg/Shield.svg',
    'assets/ui/hud_style_b/source_svg/SkillFish.svg',
    'assets/ui/hud_style_b/source_svg/Sonar.svg',
    'assets/ui/hud_style_b/source_svg/SonicDisruptor.svg',
    'assets/ui/hud_style_b/source_svg/Sub.svg',
    'assets/ui/hud_style_b/source_svg/TetherHarpoon.svg',
    'assets/ui/hud_style_b/source_svg/Up.svg',
    'assets/ui/hud_style_b/source_svg/Upgrade.svg',
    'assets/ui/hud_style_b/source_svg/Weapon1.svg',
    'assets/ui/hud_style_b/source_svg/Weapon2.svg',
}
# Exact local-only authored ocean decoration successor; no new server authority.
OCEAN_AMBIENT_BASE='ac078a11b2d0d491677f84aab02426d2b9e0571c'
HISTORICAL_STYLE_B_SHA='c59aa60a1ca5b55d62afc4cc362a0a6d46cec3716120b20b9b1dd213b023496f'
AMBIENT_BASE_SOURCE={'Files':128,'Bytes':3510537,'SHA256':'0f0d5dc65e96cf857ad9f270afb1d726bce060b2985d5be39414ca216b797d55'}
EXPECTED_AMBIENT_PATHS={
    'docs/V12_OCEAN_DECORATIVE_IMPORT.md',
    'src/overhaul_world/OceanDecorativePresentation.luau',
    'src/overhaul_world/WorldVisualLOD.luau',
    'src/submarine/SubmarineClient.client.luau',
    'tests/fixtures/v12_jellyfish_authored_rig.json',
    'tests/test_v12_audio_selection.py',
    'tests/test_v12_client_ui_entry.luau',
    'tests/test_v12_ocean_checkpoint_integrity.py',
    'tests/test_v12_ocean_decorative_presentation.luau',
    'tests/test_v12_ui_selection.py',
    'tests/test_v12_world_performance.luau',
    'tools/v12_deployment_manifest.json',
}
EXPECTED_AMBIENT_NEW_SOURCE={'src/overhaul_world/OceanDecorativePresentation.luau'}
# Exact opt-in authored native source successor. No published IDs/activation.
OCEAN_NATIVE_BASE='807398ca4871a8a07fbf3cf486e75b45e4bc161a'
HISTORICAL_AMBIENT_SHA='d66fe2362dc718cf403418cd778146912a78a9d3723cc177c91a5de8dd249c16'
NATIVE_BASE_SOURCE={'Files': 129, 'Bytes': 3531449, 'SHA256': '0f0618c960a4819b8360d21158a906e0e3ea00e2ee9a62509c8a6d07c06bda2f'}
EXPECTED_NATIVE_PATHS={
    'docs/overhaul/ADAPTIVE_INTERNAL_NET_VISUAL_HANDOFF.md',
    'docs/overhaul/CREATURE_ART_NATIVE_HANDOFF.md',
    'docs/overhaul/CREATURE_ART_RUNTIME_POSE_PROOF.json',
    'docs/overhaul/TERRAIN_ADMISSION_STAGE1.md',
    'docs/overhaul/TERRAIN_SOURCE_DATA_MANIFEST.json',
    'docs/overhaul/native_source_transfer/AdaptiveInternalNet_Transfer_Manifest.json',
    'docs/overhaul/native_source_transfer/CreaturePresentation_Transfer_Manifest.json',
    'docs/overhaul/native_source_transfer/TerrainStage1_Transfer_Manifest.json',
    'src/overhaul_world/TerrainAdmission.luau',
    'src/overhaul_world/TerrainArtLOD1_DeepGrotto.luau',
    'src/overhaul_world/TerrainArtLOD1_Rootmaze.luau',
    'src/overhaul_world/TerrainArtLOD1_SaltglassReach.luau',
    'src/overhaul_world/TerrainArtLOD1_Sunlit_and_Apron.luau',
    'src/overhaul_world/TerrainArtNear_DeepGrotto.luau',
    'src/overhaul_world/TerrainArtNear_Rootmaze.luau',
    'src/overhaul_world/TerrainArtNear_SaltglassReach.luau',
    'src/overhaul_world/TerrainArtNear_Sunlit_and_Apron.luau',
    'src/overhaul_world/TerrainChunkManifest.luau',
    'src/overhaul_world/TerrainConvexPage01.luau',
    'src/overhaul_world/TerrainConvexPage02.luau',
    'src/overhaul_world/TerrainConvexPage03.luau',
    'src/overhaul_world/TerrainConvexPage04.luau',
    'src/overhaul_world/TerrainConvexPage05.luau',
    'src/overhaul_world/TerrainConvexPage06.luau',
    'src/overhaul_world/TerrainConvexPage07.luau',
    'src/overhaul_world/TerrainConvexPage08.luau',
    'src/overhaul_world/TerrainConvexPage09.luau',
    'src/overhaul_world/TerrainConvexPage10.luau',
    'src/overhaul_world/TerrainConvexPage11.luau',
    'src/overhaul_world/TerrainConvexPage12.luau',
    'src/overhaul_world/TerrainConvexPage13.luau',
    'src/overhaul_world/TerrainConvexPage14.luau',
    'src/overhaul_world/TerrainConvexRules.luau',
    'src/overhaul_world/TerrainDataLoader.luau',
    'src/overhaul_world/TerrainGeometryIndex.luau',
    'src/overhaul_world/TerrainPlacementValidator.luau',
    'src/subcapture/CreatureArtManifest.luau',
    'src/subcapture/CreatureArtTemplates.luau',
    'src/subcapture/CreatureMotion.luau',
    'src/subcapture/CreatureReactionVfxRules.luau',
    'src/subcapture/SubCaptureClient.luau',
    'src/submarine/SubmarineAdaptiveNetRules.luau',
    'src/submarine/SubmarineAdaptiveRigFrames.luau',
    'src/submarine/SubmarineAdaptiveRigManifest.luau',
    'src/submarine/SubmarineBootstrap.server.luau',
    'src/submarine/SubmarineClient.client.luau',
    'src/submarine/SubmarineHangarPreview.luau',
    'src/submarine/SubmarineRigClient.luau',
    'src/submarine/SubmarineVisualRig.luau',
    'src/submarine/SubmarineWorldAdapter.luau',
    'tests/fixtures/terrain_reference_cases.json',
    'tests/test_submarine_v12_bootstrap_integration.luau',
    'tests/test_v12_adaptive_internal_net_visual.luau',
    'tests/test_v12_audio_selection.py',
    'tests/test_v12_capture_client_boundaries.luau',
    'tests/test_v12_client_ui_entry.luau',
    'tests/test_v12_creature_art_rigs.luau',
    'tests/test_v12_creature_visual_performance.luau',
    'tests/test_v12_ecology_client_presentation.luau',
    'tests/test_v12_hud_capture_contract.luau',
    'tests/test_v12_ocean_additive_art.py',
    'tests/test_v12_performance_capture_sweep.luau',
    'tests/test_v12_terrain_convex_source.luau',
    'tests/test_v12_terrain_native_preflight.luau',
    'tests/test_v12_terrain_placement_candidate.luau',
    'tests/test_v12_terrain_source_data.py',
    'tests/test_v12_ui_selection.py',
    'tests/test_v12_winning_transfer_focus.luau',
    'tools/build_v12_creature_art_contract.py',
    'tools/check_v12_deployment.py',
    'tools/export_v12_boss_art_poses.luau',
    'tools/generate_adaptive_submarine_rig.py',
    'tools/generate_terrain_admission.py',
    'tools/generate_terrain_reference_cases.py',
    'tools/v12_deployment_manifest.json',
    'tools/verify_v12_boss_optional_pose.py',
}
EXPECTED_NATIVE_NEW_SOURCE={
    'src/overhaul_world/TerrainAdmission.luau',
    'src/overhaul_world/TerrainArtLOD1_DeepGrotto.luau',
    'src/overhaul_world/TerrainArtLOD1_Rootmaze.luau',
    'src/overhaul_world/TerrainArtLOD1_SaltglassReach.luau',
    'src/overhaul_world/TerrainArtLOD1_Sunlit_and_Apron.luau',
    'src/overhaul_world/TerrainArtNear_DeepGrotto.luau',
    'src/overhaul_world/TerrainArtNear_Rootmaze.luau',
    'src/overhaul_world/TerrainArtNear_SaltglassReach.luau',
    'src/overhaul_world/TerrainArtNear_Sunlit_and_Apron.luau',
    'src/overhaul_world/TerrainChunkManifest.luau',
    'src/overhaul_world/TerrainConvexPage01.luau',
    'src/overhaul_world/TerrainConvexPage02.luau',
    'src/overhaul_world/TerrainConvexPage03.luau',
    'src/overhaul_world/TerrainConvexPage04.luau',
    'src/overhaul_world/TerrainConvexPage05.luau',
    'src/overhaul_world/TerrainConvexPage06.luau',
    'src/overhaul_world/TerrainConvexPage07.luau',
    'src/overhaul_world/TerrainConvexPage08.luau',
    'src/overhaul_world/TerrainConvexPage09.luau',
    'src/overhaul_world/TerrainConvexPage10.luau',
    'src/overhaul_world/TerrainConvexPage11.luau',
    'src/overhaul_world/TerrainConvexPage12.luau',
    'src/overhaul_world/TerrainConvexPage13.luau',
    'src/overhaul_world/TerrainConvexPage14.luau',
    'src/overhaul_world/TerrainConvexRules.luau',
    'src/overhaul_world/TerrainDataLoader.luau',
    'src/overhaul_world/TerrainGeometryIndex.luau',
    'src/overhaul_world/TerrainPlacementValidator.luau',
    'src/subcapture/CreatureArtManifest.luau',
    'src/subcapture/CreatureArtTemplates.luau',
    'src/submarine/SubmarineAdaptiveNetRules.luau',
    'src/submarine/SubmarineAdaptiveRigFrames.luau',
    'src/submarine/SubmarineAdaptiveRigManifest.luau',
}
# Exact optional authored import/extension successor; old live asset tree remains immutable.
OCEAN_ADMISSION_BASE='20a206d2d3874ab6f8edc32f86e109987dbb53d5'
HISTORICAL_NATIVE_SHA='c18e79d7587b0c002e2a774f2564e0583eca73b28c7f836394537f0f06be71f5'
ADMISSION_BASE_SOURCE={'Files': 162, 'Bytes': 5493790, 'SHA256': '6dbf3cc192c2a108e49a289848c973ea9ec50760c7bfd8b18d8367efea3fc65b'}
EXPECTED_ADMISSION_PATHS={
    'docs/overhaul/CREATURE_ART_RUNTIME_POSE_PROOF.json',
    'docs/overhaul/OCEAN_STATIC_ART_ADMISSION.md',
    'docs/overhaul/OCEAN_STATIC_ART_BUILD_PROOF.json',
    'docs/overhaul/OCEAN_STATIC_ART_SOURCES.json',
    'docs/overhaul/OCEAN_STATIC_DECORATIVE_FAUNA_SOURCES.json',
    'docs/overhaul/STYLIZED_FLEET_NATIVE_VISUAL_HANDOFF.md',
    'docs/overhaul/STYLIZED_MODULE_NATIVE_HANDOFF.md',
    'docs/overhaul/ZEBRA_ANGELFISH_STAGED_EXTENSION.md',
    'docs/overhaul/ZEBRA_ART_RUNTIME_POSE_PROOF.json',
    'docs/overhaul/native_source_transfer/EquipmentCosmetic_Transfer_Manifest.json',
    'docs/overhaul/native_source_transfer/StaticArt_Transfer_Manifest.json',
    'docs/overhaul/native_source_transfer/StylizedFleet_Transfer_Manifest.json',
    'docs/overhaul/native_source_transfer/ZebraExtension_Transfer_Manifest.json',
    'src/aquarium/AquariumCatalog.luau',
    'src/aquarium/AquariumProfile.luau',
    'src/aquarium/AquariumRules.luau',
    'src/aquarium/RetentionQuestRules.luau',
    'src/overhaul_ui/OverhaulUICollectionViews.luau',
    'src/overhaul_world/AquariumExhibitPresentation.luau',
    'src/overhaul_world/OceanStaticArtAdmission.luau',
    'src/overhaul_world/OceanStaticArtManifest.luau',
    'src/overhaul_world/WorldAudio.luau',
    'src/overhaul_world/WorldConfig.luau',
    'src/subcapture/CaptureSkillRules.luau',
    'src/subcapture/CreatureCatalog.luau',
    'src/subcapture/CreatureEncounterService.luau',
    'src/subcapture/CreatureMotion.luau',
    'src/subcapture/CreatureReactionVfxRules.luau',
    'src/subcapture/SubCaptureClient.luau',
    'src/submarine/SubmarineClient.client.luau',
    'src/submarine/SubmarineCosmeticGear.luau',
    'src/submarine/SubmarineModuleRig.luau',
    'src/submarine/SubmarineRigClient.luau',
    'src/submarine/SubmarineStylizedModuleManifest.luau',
    'src/submarine/SubmarineStylizedRigManifest.luau',
    'src/submarine/SubmarineVisualRig.luau',
    'tests/test_v12_audio_selection.py',
    'tests/test_v12_capture_skill_rules.luau',
    'tests/test_v12_client_ui_entry.luau',
    'tests/test_v12_collection_ui.luau',
    'tests/test_v12_collection_view_rules.luau',
    'tests/test_v12_creature_art_rigs.luau',
    'tests/test_v12_ocean_additive_art.py',
    'tests/test_v12_ocean_static_art_admission.luau',
    'tests/test_v12_ocean_static_art_source.py',
    'tests/test_v12_stylized_fleet_native_visual.luau',
    'tests/test_v12_stylized_module_art.luau',
    'tests/test_v12_terrain_source_data.py',
    'tests/test_v12_ui_selection.py',
    'tests/test_v12_zebra_audio.luau',
    'tests/test_v12_zebra_extension.luau',
    'tests/test_v12_zebra_extension_assets.py',
    'tools/build_v12_zebra_sfx.py',
    'tools/check_v12_deployment.py',
    'tools/export_v12_zebra_art_poses.luau',
    'tools/finalize_v12_zebra_card.py',
    'tools/generate_ocean_static_art_manifest.py',
    'tools/generate_stylized_fleet_visual_manifest.py',
    'tools/generate_stylized_module_art_manifest.py',
    'tools/native_studio/NativeStylizedEquipmentImportVerifier.luau',
    'tools/overhaul_ui_fixture/render_collection_fixture.py',
    'tools/render_v12_zebra_card.py',
    'tools/v12_deployment_manifest.json',
    'tools/verify_v12_zebra_art_motion.py',
    'tools/verify_v12_zebra_prior_reader.luau',
    'tools/world_geometry_provenance.py',
}
EXPECTED_ADMISSION_NEW_SOURCE={
    'src/overhaul_world/OceanStaticArtAdmission.luau',
    'src/overhaul_world/OceanStaticArtManifest.luau',
    'src/submarine/SubmarineStylizedModuleManifest.luau',
    'src/submarine/SubmarineStylizedRigManifest.luau',
}
EXPECTED_ADMISSION_ASSETS={
    'assets/collection_previews_extensions/zebra/ZEBRAANGELFISH.png',
    'assets/collection_previews_extensions/zebra/artwork_manifest.json',
    'assets/models/overhaul_world/audio_extensions/zebra/Fish_ZebraFlee.wav',
    'assets/models/overhaul_world/audio_extensions/zebra/Fish_ZebraTell.wav',
    'assets/models/overhaul_world/audio_extensions/zebra/audio_manifest.json',
}
# Exact private-native safety successor; no live art updates, prior assets immutable.
OCEAN_GUARD_BASE='211d353bbc2725c42e3ab65dc7594fbd5b9d1d81'
HISTORICAL_ADMISSION_SHA='93e22d2afc1d409426a6caae5b14d3d42b3f6cf14ca4ba72b36731d7cd645030'
GUARD_BASE_SOURCE={'Files': 166, 'Bytes': 5888478, 'SHA256': '9bad3c492e05a8dbcd652aee31990ce97a10ddb3c5348ee54a1891d5b31db6b8'}
EXPECTED_GUARD_PATHS={
    'docs/overhaul/GUPPY_ADAPTIVE_NATIVE_WITNESS_SUCCESSOR.md',
    'docs/overhaul/STYLIZED_MODULE_NATIVE_HANDOFF.md',
    'docs/overhaul/native_source_transfer/EquipmentPrivate00Guard_Transfer_Manifest.json',
    'docs/overhaul/native_source_transfer/GuppyAdaptiveNativeWitness_Transfer_Manifest.json',
    'src/submarine/SubmarineRigClient.luau',
    'src/submarine/SubmarineVisualRig.luau',
    'tests/test_v12_adaptive_internal_net_visual.luau',
    'tests/test_v12_audio_selection.py',
    'tests/test_v12_stylized_module_art.luau',
    'tests/test_v12_ui_selection.py',
    'tools/native_studio/NativeStylizedEquipmentImportVerifier.luau',
}
EXPECTED_GUARD_NEW_SOURCE=set([
])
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
fixed=json.loads(read_path('docs/overhaul/FIXED_FRAME_LOADOUT_SUCCESSOR_MANIFEST.json'))
fixed_changes=exact_fixed(fixed)
def fixed_current(path,old):
    if path not in fixed_changes:return construction_current(path,old)
    row=fixed_changes[path]
    assert row['BaseSHA256']==old['SHA256'] and row['BaseBytes']==old['Bytes'],path
    return art08_current(path,row)
def fixed_base_bytes(path):
    if path in fixed_changes:
        row=fixed_changes[path];assert row['BaseSHA256'] is not None,path
        return row['BaseSHA256'],row['BaseBytes']
    if path in CONSTRUCTION_ROWS:
        row=CONSTRUCTION_ROWS[path];assert row['BaseSHA256'] is not None,path
        return row['BaseSHA256'],row['BaseBytes']
    if path in MULTI_ROWS:
        row=MULTI_ROWS[path];assert row['BaseSHA256'] is not None,path
        return row['BaseSHA256'],row['BaseBytes']
    data=read_path(path);return runtime.predecessor(RUNTIME_ROWS,path,digest(data),len(data))
def fixed_predecessor_tree(paths):
    h=hashlib.sha256();count=total=0
    for p in sorted(paths,key=lambda item:item.relative_to(ROOT).as_posix()):
        path=p.relative_to(ROOT).as_posix();sha,n=fixed_base_bytes(path)
        h.update(path.encode()+b'\0'+sha.encode()+b'\n');count+=1;total+=n
    return count,total,h.hexdigest()
assert fixed_predecessor_tree(construction_prior_sources())==tuple(FIXED_BASESOURCETREE[k]for k in ('Files','Bytes','SHA256'))
# No asset, art, archive or standalone media changes in this source-only
# milestone. Full prior tracked trees pinned from exact Git object bytes.
def visible_files(directory):
    return [p for p in (ROOT/directory).rglob('*') if p.is_file() and not ('__pycache__' in p.parts and p.suffix=='.pyc')]
assert tree_digest(visible_files('assets'))==tuple(FIXED_BASEASSETTREE[k]for k in ('Files','Bytes','SHA256'))
# Exact old 1035-file art tree reconstructed from actual bytes in exact_art08.
assert len(ART08_OBSERVED)-len(ART08_ADDED)==FIXED_BASEARTTREE['Files']
assert tree_digest(visible_files('archive')+[ROOT/name for name in ('frame.glb','hut.glb','lighthouse.glb','titlemenuwoodenpier.zip')])==tuple(FIXED_BASEEXTRAMEDIATREE[k]for k in ('Files','Bytes','SHA256'))
guard=json.loads(read_path('docs/overhaul/OCEAN_PRIVATE_NATIVE_GUARD_SUCCESSOR_MANIFEST.json'))
assert digest(read_path('docs/overhaul/OCEAN_ART_ADMISSION_SUCCESSOR_MANIFEST.json'))==HISTORICAL_ADMISSION_SHA
def exact_guard(doc,override=None):
    assert set(doc)=={'BaseCommit','HistoricalAdmissionManifestSHA256','Scope','BaseSourceTree','Files'}
    assert doc['BaseCommit']==OCEAN_GUARD_BASE and doc['HistoricalAdmissionManifestSHA256']==HISTORICAL_ADMISSION_SHA
    assert doc['BaseSourceTree']==GUARD_BASE_SOURCE and doc['Scope']
    rows={r['Path']:r for r in doc['Files']}
    assert len(rows)==len(doc['Files']) and set(rows)==EXPECTED_GUARD_PATHS
    assert {p for p,v in rows.items() if p.startswith('src/') and v['BaseSHA256'] is None}==EXPECTED_GUARD_NEW_SOURCE
    for path,row in rows.items():
        assert not path.startswith(('assets/','art/')) and set(row)=={'Path','BaseBytes','BaseSHA256','Bytes','SHA256','Reason'} and row['Reason']
        assert (row['BaseBytes'] is None)==(row['BaseSHA256'] is None) and row['SHA256']!=row['BaseSHA256']
        data=override[path] if override and path in override else read_path(path)
        expected=fixed_current(path,row);assert digest(data)==expected['SHA256'] and len(data)==expected['Bytes'],path
    return rows
guard_changes=exact_guard(guard)
def guard_current(path,old):
    if path in guard_changes:
        row=guard_changes[path];assert row['BaseSHA256']==old['SHA256'] and row['BaseBytes']==old['Bytes'],path
        old=row
    return fixed_current(path,old)
def guard_base_bytes(path):
    if path in guard_changes:
        row=guard_changes[path];assert row['BaseSHA256'] is not None,path
        return row['BaseSHA256'],row['BaseBytes']
    return fixed_base_bytes(path)
def guard_predecessor_tree(paths):
    h=hashlib.sha256();count=total=0
    for p in sorted(paths,key=lambda item:item.relative_to(ROOT).as_posix()):
        path=p.relative_to(ROOT).as_posix()
        if path in EXPECTED_GUARD_NEW_SOURCE:continue
        sha,n=guard_base_bytes(path)
        h.update(path.encode()+b'\0'+sha.encode()+b'\n');count+=1;total+=n
    return count,total,h.hexdigest()
assert guard_predecessor_tree(construction_prior_sources())==(GUARD_BASE_SOURCE['Files'],GUARD_BASE_SOURCE['Bytes'],GUARD_BASE_SOURCE['SHA256'])
admission=json.loads(read_path('docs/overhaul/OCEAN_ART_ADMISSION_SUCCESSOR_MANIFEST.json'))
assert digest(read_path('docs/overhaul/OCEAN_NATIVE_SOURCE_SUCCESSOR_MANIFEST.json'))==HISTORICAL_NATIVE_SHA
def exact_admission(doc,override=None):
    assert set(doc)=={'BaseCommit','HistoricalNativeManifestSHA256','Scope','BaseSourceTree','Files','AddedAssets'}
    assert doc['BaseCommit']==OCEAN_ADMISSION_BASE and doc['HistoricalNativeManifestSHA256']==HISTORICAL_NATIVE_SHA
    assert doc['BaseSourceTree']==ADMISSION_BASE_SOURCE and doc['Scope']
    changes={r['Path']:r for r in doc['Files']};assets={r['Path']:r for r in doc['AddedAssets']}
    assert len(changes)==len(doc['Files']) and set(changes)==EXPECTED_ADMISSION_PATHS
    assert len(assets)==len(doc['AddedAssets']) and set(assets)==EXPECTED_ADMISSION_ASSETS
    assert {p for p,v in changes.items() if p.startswith('src/') and v['BaseSHA256'] is None}==EXPECTED_ADMISSION_NEW_SOURCE
    for path,row in changes.items():
        assert not path.startswith(('assets/','art/')) and set(row)=={'Path','BaseBytes','BaseSHA256','Bytes','SHA256','Reason'} and row['Reason']
        assert (row['BaseBytes'] is None)==(row['BaseSHA256'] is None) and row['SHA256']!=row['BaseSHA256']
        data=override[path] if override and path in override else read_path(path)
        expected=guard_current(path,row);assert digest(data)==expected['SHA256'] and len(data)==expected['Bytes'],path
    for path,row in assets.items():
        assert path.startswith('assets/') and set(row)=={'Path','Bytes','SHA256','Reason'} and row['Reason']
        data=override[path] if override and path in override else read_path(path)
        assert digest(data)==row['SHA256'] and len(data)==row['Bytes'],path
    return changes,assets
admission_changes,admission_assets=exact_admission(admission)
def admission_current(path,old):
    if path in admission_changes:
        row=admission_changes[path]
        assert row['BaseSHA256']==old['SHA256'] and row['BaseBytes']==old['Bytes'],path
        old=row
    return guard_current(path,old)
def admission_base_bytes(path):
    if path in admission_changes:
        row=admission_changes[path];assert row['BaseSHA256'] is not None,path
        return row['BaseSHA256'],row['BaseBytes']
    return guard_base_bytes(path)
def admission_predecessor_tree(paths):
    h=hashlib.sha256();count=total=0
    for p in sorted(paths,key=lambda item:item.relative_to(ROOT).as_posix()):
        path=p.relative_to(ROOT).as_posix()
        if path in EXPECTED_ADMISSION_NEW_SOURCE or path in EXPECTED_GUARD_NEW_SOURCE:continue
        sha,n=admission_base_bytes(path)
        h.update(path.encode()+b'\0'+sha.encode()+b'\n');count+=1;total+=n
    return count,total,h.hexdigest()
assert admission_predecessor_tree(construction_prior_sources())==(ADMISSION_BASE_SOURCE['Files'],ADMISSION_BASE_SOURCE['Bytes'],ADMISSION_BASE_SOURCE['SHA256'])
native=json.loads(read_path('docs/overhaul/OCEAN_NATIVE_SOURCE_SUCCESSOR_MANIFEST.json'))
assert digest(read_path('docs/overhaul/OCEAN_AMBIENT_SUCCESSOR_MANIFEST.json'))==HISTORICAL_AMBIENT_SHA
def exact_native(doc,override=None):
    assert set(doc)=={'BaseCommit','HistoricalAmbientManifestSHA256','Scope','BaseSourceTree','Files'}
    assert doc['BaseCommit']==OCEAN_NATIVE_BASE and doc['HistoricalAmbientManifestSHA256']==HISTORICAL_AMBIENT_SHA
    assert doc['BaseSourceTree']==NATIVE_BASE_SOURCE and doc['Scope']
    changes={r['Path']:r for r in doc['Files']}
    assert len(changes)==len(doc['Files']) and set(changes)==EXPECTED_NATIVE_PATHS
    assert {p for p,v in changes.items() if p.startswith('src/') and v['BaseSHA256'] is None}==EXPECTED_NATIVE_NEW_SOURCE
    for path,row in changes.items():
        assert not path.startswith(('assets/','art/')) and set(row)=={'Path','BaseBytes','BaseSHA256','Bytes','SHA256','Reason'} and row['Reason']
        assert (row['BaseBytes'] is None)==(row['BaseSHA256'] is None) and row['SHA256']!=row['BaseSHA256']
        data=override[path] if override and path in override else read_path(path)
        expected=admission_current(path,row);assert digest(data)==expected['SHA256'] and len(data)==expected['Bytes'],path
    return changes
native_changes=exact_native(native)
def native_current(path,old):
    if path in native_changes:
        row=native_changes[path]
        assert row['BaseSHA256']==old['SHA256'] and row['BaseBytes']==old['Bytes'],path
        old=row
    return admission_current(path,old)
def native_base_bytes(path):
    if path in native_changes:
        row=native_changes[path];assert row['BaseSHA256'] is not None,path
        return row['BaseSHA256'],row['BaseBytes']
    return admission_base_bytes(path)
def native_predecessor_tree(paths):
    h=hashlib.sha256();count=total=0
    for p in sorted(paths,key=lambda item:item.relative_to(ROOT).as_posix()):
        path=p.relative_to(ROOT).as_posix()
        if path in EXPECTED_NATIVE_NEW_SOURCE or path in EXPECTED_ADMISSION_NEW_SOURCE or path in EXPECTED_GUARD_NEW_SOURCE:continue
        sha,n=native_base_bytes(path)
        h.update(path.encode()+b'\0'+sha.encode()+b'\n');count+=1;total+=n
    return count,total,h.hexdigest()
assert native_predecessor_tree(construction_prior_sources())==(NATIVE_BASE_SOURCE['Files'],NATIVE_BASE_SOURCE['Bytes'],NATIVE_BASE_SOURCE['SHA256'])
ambient=json.loads(read_path('docs/overhaul/OCEAN_AMBIENT_SUCCESSOR_MANIFEST.json'))
def exact_ambient(doc,override=None):
    assert set(doc)=={'BaseCommit','HistoricalStyleBManifestSHA256','Scope','BaseSourceTree','Files'}
    assert doc['BaseCommit']==OCEAN_AMBIENT_BASE and doc['HistoricalStyleBManifestSHA256']==HISTORICAL_STYLE_B_SHA
    assert doc['BaseSourceTree']==AMBIENT_BASE_SOURCE and doc['Scope']
    changes={r['Path']:r for r in doc['Files']}
    assert len(changes)==len(doc['Files']) and set(changes)==EXPECTED_AMBIENT_PATHS
    assert {p for p,v in changes.items() if p.startswith('src/') and v['BaseSHA256'] is None}==EXPECTED_AMBIENT_NEW_SOURCE
    for path,row in changes.items():
        assert not path.startswith('assets/') and set(row)=={'Path','BaseBytes','BaseSHA256','Bytes','SHA256','Reason'} and row['Reason']
        assert (row['BaseBytes'] is None)==(row['BaseSHA256'] is None) and row['SHA256']!=row['BaseSHA256']
        data=override[path] if override and path in override else read_path(path)
        expected=native_current(path,row);assert digest(data)==expected['SHA256'] and len(data)==expected['Bytes'],path
    return changes
ambient_changes=exact_ambient(ambient)
def ambient_current(path,old):
    if path in ambient_changes:
        row=ambient_changes[path]
        assert row['BaseSHA256']==old['SHA256'] and row['BaseBytes']==old['Bytes'],path
        old=row
    return native_current(path,old)
def ambient_base_bytes(path):
    if path in ambient_changes:
        row=ambient_changes[path];assert row['BaseSHA256'] is not None,path
        return row['BaseSHA256'],row['BaseBytes']
    return native_base_bytes(path)
def ambient_predecessor_tree(paths):
    h=hashlib.sha256();count=total=0
    for p in sorted(paths,key=lambda item:item.relative_to(ROOT).as_posix()):
        path=p.relative_to(ROOT).as_posix()
        if path in EXPECTED_AMBIENT_NEW_SOURCE or path in EXPECTED_NATIVE_NEW_SOURCE or path in EXPECTED_ADMISSION_NEW_SOURCE or path in EXPECTED_GUARD_NEW_SOURCE:continue
        sha,n=ambient_base_bytes(path)
        h.update(path.encode()+b'\0'+sha.encode()+b'\n');count+=1;total+=n
    return count,total,h.hexdigest()
assert ambient_predecessor_tree(construction_prior_sources())==(AMBIENT_BASE_SOURCE['Files'],AMBIENT_BASE_SOURCE['Bytes'],AMBIENT_BASE_SOURCE['SHA256'])
style_b=load_exact('HUD_STYLE_B_SUCCESSOR_MANIFEST.json',HISTORICAL_STYLE_B_SHA)

def exact_style_b(doc, override=None):
    assert set(doc)=={'BaseRadialCommit','HistoricalRadialManifestSHA256','Scope','BaseAssetTree','BaseSourceTree','Files','AddedHUDArt'}
    assert doc['BaseRadialCommit']==STYLE_B_BASE and doc['HistoricalRadialManifestSHA256']==HISTORICAL_RADIAL_SHA
    assert doc['BaseAssetTree']==STYLE_B_BASE_ASSETS and doc['BaseSourceTree']==STYLE_B_BASE_SOURCE and doc['Scope']
    changes={r['Path']:r for r in doc['Files']};art={r['Path']:r for r in doc['AddedHUDArt']}
    assert set(changes)==EXPECTED_STYLE_B_PATHS and len(changes)==len(doc['Files'])
    assert set(art)==EXPECTED_STYLE_B_ASSETS and len(art)==len(doc['AddedHUDArt'])
    assert {p for p,r in changes.items() if p.startswith('src/') and r['BaseSHA256'] is None}==EXPECTED_STYLE_B_NEW_SOURCE
    for path,r in changes.items():
        assert not path.startswith('assets/') and set(r)=={'Path','BaseBytes','BaseSHA256','Bytes','SHA256','Reason'} and r['Reason']
        assert (r['BaseBytes'] is None)==(r['BaseSHA256'] is None) and r['BaseSHA256']!=r['SHA256']
        data=override[path] if override and path in override else read_path(path)
        expected=ambient_current(path,r);assert digest(data)==expected['SHA256'] and len(data)==expected['Bytes'],path
    for path,r in art.items():
        assert set(r)=={'Path','Bytes','SHA256','Reason'} and r['Reason']
        data=override[path] if override and path in override else read_path(path)
        assert digest(data)==r['SHA256'] and len(data)==r['Bytes'],path
    return changes,art
style_b_changes,style_b_art=exact_style_b(style_b)
def style_b_current(path,old):
    if path in style_b_changes:
        row=style_b_changes[path]
        assert row['BaseSHA256']==old['SHA256'] and row['BaseBytes']==old['Bytes'],path
        old=row
    return ambient_current(path,old)
def style_b_base_bytes(path):
    if path in style_b_changes:
        row=style_b_changes[path];assert row['BaseSHA256'] is not None,path
        return row['BaseSHA256'],row['BaseBytes']
    return ambient_base_bytes(path)
def style_b_predecessor_tree(paths):
    h=hashlib.sha256();count=total=0
    for p in sorted(paths,key=lambda item:item.relative_to(ROOT).as_posix()):
        path=p.relative_to(ROOT).as_posix()
        if path in EXPECTED_STYLE_B_NEW_SOURCE or path in EXPECTED_AMBIENT_NEW_SOURCE or path in EXPECTED_NATIVE_NEW_SOURCE or path in EXPECTED_ADMISSION_NEW_SOURCE or path in EXPECTED_GUARD_NEW_SOURCE:continue
        sha,n=style_b_base_bytes(path)
        h.update(path.encode()+b'\0'+sha.encode()+b'\n');count+=1;total+=n
    return count,total,h.hexdigest()
assert style_b_predecessor_tree(construction_prior_sources())==(STYLE_B_BASE_SOURCE['Files'],STYLE_B_BASE_SOURCE['Bytes'],STYLE_B_BASE_SOURCE['SHA256'])
radial=load_exact('RADIAL_SUCCESSOR_MANIFEST.json',HISTORICAL_RADIAL_SHA)
def exact_radial(doc, override=None):
    assert set(doc)=={'BaseHudWave2Commit','HistoricalHudWave2ManifestSHA256','Scope','BaseAssetTree','BaseSourceTree','Files'}
    assert doc['BaseHudWave2Commit']==RADIAL_BASE and doc['HistoricalHudWave2ManifestSHA256']==HISTORICAL_HUD2_SHA
    assert doc['BaseAssetTree']==RADIAL_BASE_ASSETS and doc['BaseSourceTree']==RADIAL_BASE_SOURCE and doc['Scope']
    changes={r['Path']:r for r in doc['Files']}
    assert set(changes)==EXPECTED_RADIAL_PATHS and len(changes)==len(doc['Files'])
    assert {p for p,r in changes.items() if p.startswith('src/') and r['BaseSHA256'] is None}==EXPECTED_NEW_RADIAL_SOURCE
    for path,r in changes.items():
        assert not path.startswith('assets/') and set(r)=={'Path','BaseBytes','BaseSHA256','Bytes','SHA256','Reason'} and r['Reason']
        assert (r['BaseBytes'] is None)==(r['BaseSHA256'] is None) and r['BaseSHA256']!=r['SHA256']
        data=override[path] if override and path in override else read_path(path)
        expected=style_b_current(path,r);assert digest(data)==expected['SHA256'] and len(data)==expected['Bytes'],path
    return changes
radial_changes=exact_radial(radial)
def radial_current(path, old):
    if path not in radial_changes:return style_b_current(path,old)
    row=radial_changes[path]
    assert row['BaseSHA256']==old['SHA256'] and row['BaseBytes']==old['Bytes'],path
    return style_b_current(path,row)

def radial_base_bytes(path):
    if path in radial_changes:
        row=radial_changes[path];assert row['BaseSHA256'] is not None,path
        return row['BaseSHA256'],row['BaseBytes']
    return style_b_base_bytes(path)

def radial_predecessor_tree(paths):
    h=hashlib.sha256();count=total=0
    for p in sorted(paths,key=lambda item:item.relative_to(ROOT).as_posix()):
        path=p.relative_to(ROOT).as_posix()
        if path in EXPECTED_NEW_RADIAL_SOURCE or path in EXPECTED_STYLE_B_NEW_SOURCE or path in EXPECTED_AMBIENT_NEW_SOURCE or path in EXPECTED_NATIVE_NEW_SOURCE or path in EXPECTED_ADMISSION_NEW_SOURCE or path in EXPECTED_GUARD_NEW_SOURCE:continue
        sha,n=radial_base_bytes(path)
        h.update(path.encode()+b'\0'+sha.encode()+b'\n');count+=1;total+=n
    return count,total,h.hexdigest()
assert radial_predecessor_tree(construction_prior_sources())==(RADIAL_BASE_SOURCE['Files'],RADIAL_BASE_SOURCE['Bytes'],RADIAL_BASE_SOURCE['SHA256'])
hud2 = load_exact('HUD_WAVE2_SUCCESSOR_MANIFEST.json', HISTORICAL_HUD2_SHA)
def exact_hud2(doc, override=None):
    assert set(doc)=={'BaseHudWave1Commit','HistoricalHudWave1ManifestSHA256','Scope','BaseAssetTree','BaseSourceTree','Files'}
    assert doc['BaseHudWave1Commit']==HUD2_BASE and doc['HistoricalHudWave1ManifestSHA256']==HISTORICAL_HUD1_SHA
    assert doc['BaseAssetTree']==HUD2_BASE_ASSETS and doc['BaseSourceTree']==HUD2_BASE_SOURCE and doc['Scope']
    changes={r['Path']:r for r in doc['Files']}
    assert set(changes)==EXPECTED_HUD2_PATHS and len(changes)==len(doc['Files'])
    assert {p for p,r in changes.items() if p.startswith('src/') and r['BaseSHA256'] is None}==EXPECTED_NEW_HUD2_SOURCE
    for path,r in changes.items():
        assert not path.startswith('assets/') and set(r)=={'Path','BaseBytes','BaseSHA256','Bytes','SHA256','Reason'} and r['Reason']
        assert (r['BaseBytes'] is None)==(r['BaseSHA256'] is None) and r['BaseSHA256']!=r['SHA256']
        data=override[path] if override and path in override else read_path(path)
        expected=radial_current(path,r);assert digest(data)==expected['SHA256'] and len(data)==expected['Bytes'],path
    return changes
hud2_changes=exact_hud2(hud2)
def hud2_current(path, old):
    if path in hud2_changes:
        row=hud2_changes[path]
        assert row['BaseSHA256']==old['SHA256'] and row['BaseBytes']==old['Bytes'],path
        old=row
    return radial_current(path,old)

def hud2_base_bytes(path):
    if path in hud2_changes:
        row=hud2_changes[path];assert row['BaseSHA256'] is not None,path
        return row['BaseSHA256'],row['BaseBytes']
    return radial_base_bytes(path)

def hud2_predecessor_tree(paths):
    h=hashlib.sha256();count=total=0
    for p in sorted(paths,key=lambda item:item.relative_to(ROOT).as_posix()):
        path=p.relative_to(ROOT).as_posix()
        if path in EXPECTED_NEW_HUD2_SOURCE or path in EXPECTED_NEW_RADIAL_SOURCE or path in EXPECTED_STYLE_B_NEW_SOURCE or path in EXPECTED_AMBIENT_NEW_SOURCE or path in EXPECTED_NATIVE_NEW_SOURCE or path in EXPECTED_ADMISSION_NEW_SOURCE or path in EXPECTED_GUARD_NEW_SOURCE:continue
        sha,n=hud2_base_bytes(path)
        h.update(path.encode()+b'\0'+sha.encode()+b'\n');count+=1;total+=n
    return count,total,h.hexdigest()
assert hud2_predecessor_tree(construction_prior_sources())==(HUD2_BASE_SOURCE['Files'],HUD2_BASE_SOURCE['Bytes'],HUD2_BASE_SOURCE['SHA256'])
hud1 = load_exact('HUD_WAVE1_SUCCESSOR_MANIFEST.json', HISTORICAL_HUD1_SHA)
def exact_hud1(doc, override=None):
    assert set(doc)=={'BasePerformanceCommit','HistoricalPerformanceManifestSHA256','Scope','BaseAssetTree','BaseSourceTree','Files'}
    assert doc['BasePerformanceCommit']==HUD_BASE and doc['HistoricalPerformanceManifestSHA256']==HISTORICAL_PERF_SHA
    assert doc['BaseAssetTree']==HUD_BASE_ASSETS and doc['BaseSourceTree']==HUD_BASE_SOURCE and doc['Scope']
    changes={r['Path']:r for r in doc['Files']}
    assert set(changes)==EXPECTED_HUD1_PATHS and len(changes)==len(doc['Files'])
    assert {p for p,r in changes.items() if p.startswith('src/') and r['BaseSHA256'] is None}==EXPECTED_NEW_HUD1_SOURCE
    for path,r in changes.items():
        assert not path.startswith('assets/') and set(r)=={'Path','BaseBytes','BaseSHA256','Bytes','SHA256','Reason'} and r['Reason']
        assert (r['BaseBytes'] is None)==(r['BaseSHA256'] is None) and r['BaseSHA256']!=r['SHA256']
        data=override[path] if override and path in override else read_path(path)
        expected=hud2_current(path,r);assert digest(data)==expected['SHA256'] and len(data)==expected['Bytes'],path
    return changes
hud1_changes=exact_hud1(hud1)
def hud1_current(path, old):
    if path in hud1_changes:
        row=hud1_changes[path]
        assert row['BaseSHA256']==old['SHA256'] and row['BaseBytes']==old['Bytes'],path
        old=row
    return hud2_current(path,old)

def hud1_base_bytes(path):
    if path in hud1_changes:
        row=hud1_changes[path];assert row['BaseSHA256'] is not None,path
        return row['BaseSHA256'],row['BaseBytes']
    return hud2_base_bytes(path)

def hud1_predecessor_tree(paths):
    h=hashlib.sha256();count=total=0
    for p in sorted(paths,key=lambda item:item.relative_to(ROOT).as_posix()):
        path=p.relative_to(ROOT).as_posix()
        if path in EXPECTED_NEW_HUD1_SOURCE or path in EXPECTED_NEW_HUD2_SOURCE or path in EXPECTED_NEW_RADIAL_SOURCE or path in EXPECTED_STYLE_B_NEW_SOURCE or path in EXPECTED_AMBIENT_NEW_SOURCE or path in EXPECTED_NATIVE_NEW_SOURCE or path in EXPECTED_ADMISSION_NEW_SOURCE or path in EXPECTED_GUARD_NEW_SOURCE:continue
        sha,n=hud1_base_bytes(path)
        h.update(path.encode()+b'\0'+sha.encode()+b'\n');count+=1;total+=n
    return count,total,h.hexdigest()
assert hud1_predecessor_tree(construction_prior_sources())==(HUD_BASE_SOURCE['Files'],HUD_BASE_SOURCE['Bytes'],HUD_BASE_SOURCE['SHA256'])
performance = load_exact('PERFORMANCE_SUCCESSOR_MANIFEST.json', HISTORICAL_PERF_SHA)
def exact_performance(doc, override=None):
    assert set(doc)=={'BaseAuditCommit','HistoricalAuditManifestSHA256','Scope','BaseAssetTree','BaseSourceTree','Files'}
    assert doc['BaseAuditCommit']==PERF_BASE and doc['HistoricalAuditManifestSHA256']==HISTORICAL_AUDIT_SHA
    assert doc['BaseAssetTree']==PERF_BASE_ASSETS and doc['BaseSourceTree']==PERF_BASE_SOURCE and doc['Scope']
    changes={r['Path']:r for r in doc['Files']}
    assert set(changes)==EXPECTED_PERF_PATHS and len(changes)==len(doc['Files'])
    assert {p for p,r in changes.items() if p.startswith('src/') and r['BaseSHA256'] is None}==EXPECTED_NEW_PERF_SOURCE
    for path,r in changes.items():
        assert not path.startswith('assets/') and set(r)=={'Path','BaseBytes','BaseSHA256','Bytes','SHA256','Reason'} and r['Reason']
        assert (r['BaseBytes'] is None)==(r['BaseSHA256'] is None) and r['BaseSHA256']!=r['SHA256']
        data=override[path] if override and path in override else read_path(path)
        expected=hud1_current(path,r);assert digest(data)==expected['SHA256'] and len(data)==expected['Bytes'],path
    return changes
perf_changes=exact_performance(performance)
def perf_current(path, old):
    if path in perf_changes:
        row=perf_changes[path]
        assert row['BaseSHA256']==old['SHA256'] and row['BaseBytes']==old['Bytes'],path
        old=row
    return hud1_current(path,old)

def perf_base_bytes(path):
    if path in perf_changes:
        row=perf_changes[path];assert row['BaseSHA256'] is not None,path
        return row['BaseSHA256'],row['BaseBytes']
    return hud1_base_bytes(path)

def perf_predecessor_tree(paths):
    h=hashlib.sha256();count=total=0
    for p in sorted(paths,key=lambda item:item.relative_to(ROOT).as_posix()):
        path=p.relative_to(ROOT).as_posix()
        if path in EXPECTED_NEW_PERF_SOURCE or path in EXPECTED_NEW_HUD1_SOURCE or path in EXPECTED_NEW_HUD2_SOURCE or path in EXPECTED_NEW_RADIAL_SOURCE or path in EXPECTED_STYLE_B_NEW_SOURCE or path in EXPECTED_AMBIENT_NEW_SOURCE or path in EXPECTED_NATIVE_NEW_SOURCE or path in EXPECTED_ADMISSION_NEW_SOURCE or path in EXPECTED_GUARD_NEW_SOURCE:continue
        sha,n=perf_base_bytes(path)
        h.update(path.encode()+b'\0'+sha.encode()+b'\n');count+=1;total+=n
    return count,total,h.hexdigest()
assert perf_predecessor_tree(construction_prior_sources())==(PERF_BASE_SOURCE['Files'],PERF_BASE_SOURCE['Bytes'],PERF_BASE_SOURCE['SHA256'])
audit = load_exact('AUDIT_SUCCESSOR_MANIFEST.json', HISTORICAL_AUDIT_SHA)
def exact_audit(doc, override=None):
    assert set(doc)=={'BaseEcologyCommit','HistoricalEcologyManifestSHA256','Scope','BaseAssetTree','BaseSourceTree','Files','ArchivalRenames'}
    assert doc['BaseEcologyCommit']==AUDIT_BASE and doc['HistoricalEcologyManifestSHA256']==HISTORICAL_ECOLOGY_SHA
    assert doc['BaseAssetTree']==AUDIT_BASE_ASSETS and doc['BaseSourceTree']==AUDIT_BASE_SOURCE and doc['Scope']
    changes={r['Path']:r for r in doc['Files']}
    assert set(changes)==EXPECTED_AUDIT_PATHS and len(changes)==len(doc['Files'])
    assert {p for p,r in changes.items() if p.startswith('src/') and r['BaseSHA256'] is None}==EXPECTED_NEW_AUDIT_SOURCE
    for path,r in changes.items():
        assert not path.startswith('assets/') and set(r)=={'Path','BaseBytes','BaseSHA256','Bytes','SHA256','Reason'} and r['Reason']
        assert (r['BaseBytes'] is None)==(r['BaseSHA256'] is None) and r['BaseSHA256']!=r['SHA256']
        data=override[path] if override and path in override else read_path(path)
        expected=perf_current(path,r);assert digest(data)==expected['SHA256'] and len(data)==expected['Bytes'],path
    renames={r['OldPath']:r for r in doc['ArchivalRenames']}
    assert set(renames)==set(ARCHIVAL_RENAMES) and len(renames)==len(doc['ArchivalRenames'])
    for old,new in ARCHIVAL_RENAMES.items():
        r=renames[old];assert set(r)=={'OldPath','NewPath','SHA256','Bytes'} and r['NewPath']==new
        assert not (ROOT/old).exists() and changes[new]['BaseSHA256'] is None and changes[new]['SHA256']==r['SHA256'] and changes[new]['Bytes']==r['Bytes']
    return changes
audit_changes=exact_audit(audit)
def audit_current(path, old):
    if path in audit_changes:
        row=audit_changes[path]
        assert row['BaseSHA256']==old['SHA256'] and row['BaseBytes']==old['Bytes'],path
        old=row
    return perf_current(path,old)

def audit_base_bytes(path):
    if path in audit_changes:
        row=audit_changes[path];assert row['BaseSHA256'] is not None,path
        return row['BaseSHA256'],row['BaseBytes']
    return perf_base_bytes(path)

# New source files are explicitly enumerated, never accepted by wildcard.
def audit_predecessor_tree(paths):
    h=hashlib.sha256();count=total=0
    for p in sorted(paths,key=lambda item:item.relative_to(ROOT).as_posix()):
        path=p.relative_to(ROOT).as_posix()
        if path in EXPECTED_NEW_AUDIT_SOURCE or path in EXPECTED_NEW_PERF_SOURCE or path in EXPECTED_NEW_HUD1_SOURCE or path in EXPECTED_NEW_HUD2_SOURCE or path in EXPECTED_NEW_RADIAL_SOURCE or path in EXPECTED_STYLE_B_NEW_SOURCE or path in EXPECTED_AMBIENT_NEW_SOURCE or path in EXPECTED_NATIVE_NEW_SOURCE or path in EXPECTED_ADMISSION_NEW_SOURCE or path in EXPECTED_GUARD_NEW_SOURCE:continue
        sha,n=audit_base_bytes(path)
        h.update(path.encode()+b'\0'+sha.encode()+b'\n');count+=1;total+=n
    return count,total,h.hexdigest()
assert audit_predecessor_tree(construction_prior_sources())==(AUDIT_BASE_SOURCE['Files'],AUDIT_BASE_SOURCE['Bytes'],AUDIT_BASE_SOURCE['SHA256'])
ecology = load_exact('ECOLOGY_SUCCESSOR_MANIFEST.json', HISTORICAL_ECOLOGY_SHA)
def exact_ecology(doc, override=None):
    assert set(doc)=={'BaseCaptureCommit','HistoricalCaptureManifestSHA256','Scope','BaseAssetTree','BaseSourceTree','Files'}
    assert doc['BaseCaptureCommit']==ECOLOGY_BASE and doc['HistoricalCaptureManifestSHA256']==HISTORICAL_COMBAT_SHA
    assert doc['BaseAssetTree']==ECOLOGY_BASE_ASSETS and doc['BaseSourceTree']==ECOLOGY_BASE_SOURCE and doc['Scope']
    changes={r['Path']:r for r in doc['Files']}
    assert set(changes)==EXPECTED_ECOLOGY_PATHS and len(changes)==len(doc['Files'])
    assert {p for p,r in changes.items() if p.startswith('src/') and r.get('BaseSHA256') is None}==EXPECTED_NEW_ECOLOGY_SOURCE
    for path,r in changes.items():
        assert not path.startswith('assets/') and set(r)=={'Path','BaseBytes','BaseSHA256','Bytes','SHA256','Reason'} and r['Reason']
        assert (r['BaseBytes'] is None)==(r['BaseSHA256'] is None) and r['BaseSHA256']!=r['SHA256']
        data=override[path] if override and path in override else read_path(path)
        expected=audit_current(path,r);assert digest(data)==expected['SHA256'] and len(data)==expected['Bytes'],path
    return changes
ecology_changes=exact_ecology(ecology)
def ecology_current(path,old):
    if path in ecology_changes:
        new=ecology_changes[path]
        assert new['BaseSHA256']==old['SHA256'] and new['BaseBytes']==old['Bytes'],path
        old=new
    return audit_current(path,old)
def ecology_predecessor_tree(paths):
    h=hashlib.sha256();count=total=0
    for p in sorted(paths,key=lambda item:item.relative_to(ROOT).as_posix()):
        path=p.relative_to(ROOT).as_posix()
        if path in EXPECTED_NEW_AUDIT_SOURCE or path in EXPECTED_NEW_PERF_SOURCE or path in EXPECTED_NEW_HUD1_SOURCE or path in EXPECTED_NEW_HUD2_SOURCE or path in EXPECTED_NEW_RADIAL_SOURCE or path in EXPECTED_STYLE_B_NEW_SOURCE or path in EXPECTED_AMBIENT_NEW_SOURCE or path in EXPECTED_NATIVE_NEW_SOURCE or path in EXPECTED_ADMISSION_NEW_SOURCE or path in EXPECTED_GUARD_NEW_SOURCE:continue
        if path in ecology_changes:
            row=ecology_changes[path]
            if row['BaseSHA256'] is None:
                assert path in EXPECTED_NEW_ECOLOGY_SOURCE;continue
            sha,n=row['BaseSHA256'],row['BaseBytes']
        else:
            sha,n=audit_base_bytes(path)
        h.update(path.encode()+b'\0'+sha.encode()+b'\n');count+=1;total+=n
    return count,total,h.hexdigest()
assert ecology_predecessor_tree(construction_prior_sources())==(
    ECOLOGY_BASE_SOURCE['Files'],ECOLOGY_BASE_SOURCE['Bytes'],ECOLOGY_BASE_SOURCE['SHA256'])

def exact_combat(doc, override=None):
    assert set(doc)=={'BaseRetentionCommit','HistoricalRetentionManifestSHA256','Scope','BaseAssetTree','BaseSourceTree','Files'}
    assert doc['BaseRetentionCommit']==COMBAT_BASE and doc['HistoricalRetentionManifestSHA256']==HISTORICAL_RETENTION_SHA
    assert doc['BaseAssetTree']==COMBAT_BASE_ASSETS and doc['BaseSourceTree']==COMBAT_BASE_SOURCE and doc['Scope']
    changes={r['Path']:r for r in doc['Files']}
    assert set(changes)==EXPECTED_COMBAT_PATHS and len(changes)==len(doc['Files'])
    assert {p for p,r in changes.items() if p.startswith('src/') and r.get('BaseSHA256') is None}==EXPECTED_NEW_COMBAT_SOURCE
    for path,r in changes.items():
        assert not path.startswith('assets/') and set(r)=={'Path','BaseBytes','BaseSHA256','Bytes','SHA256','Reason'} and r['Reason']
        assert (r['BaseBytes'] is None)==(r['BaseSHA256'] is None)
        assert r['BaseSHA256']!=r['SHA256']
        data=override[path] if override and path in override else read_path(path)
        expected=ecology_current(path,r);assert digest(data)==expected['SHA256'] and len(data)==expected['Bytes'],path
    return changes
combat_changes=exact_combat(combat)
def combat_current(path,old):
    if path in combat_changes:
        new=combat_changes[path]
        assert new['BaseSHA256']==old['SHA256'] and new['BaseBytes']==old['Bytes'],path
        old=new
    return ecology_current(path,old)
def combat_predecessor_tree(paths):
    h=hashlib.sha256();count=total=0
    for p in sorted(paths,key=lambda item:item.relative_to(ROOT).as_posix()):
        path=p.relative_to(ROOT).as_posix()
        if path in EXPECTED_NEW_AUDIT_SOURCE or path in EXPECTED_NEW_PERF_SOURCE or path in EXPECTED_NEW_HUD1_SOURCE or path in EXPECTED_NEW_HUD2_SOURCE or path in EXPECTED_NEW_RADIAL_SOURCE or path in EXPECTED_STYLE_B_NEW_SOURCE or path in EXPECTED_AMBIENT_NEW_SOURCE or path in EXPECTED_NATIVE_NEW_SOURCE or path in EXPECTED_ADMISSION_NEW_SOURCE or path in EXPECTED_GUARD_NEW_SOURCE:continue
        if path in combat_changes:
            row=combat_changes[path]
            if row['BaseSHA256'] is None:
                assert path in EXPECTED_NEW_COMBAT_SOURCE;continue
            sha,n=row['BaseSHA256'],row['BaseBytes']
        elif path in ecology_changes:
            row=ecology_changes[path]
            if row['BaseSHA256'] is None:
                assert path in EXPECTED_NEW_ECOLOGY_SOURCE;continue
            sha,n=row['BaseSHA256'],row['BaseBytes']
        else:
            sha,n=audit_base_bytes(path)
        h.update(path.encode()+b'\0'+sha.encode()+b'\n');count+=1;total+=n
    return count,total,h.hexdigest()
assert combat_predecessor_tree(construction_prior_sources())==(
    COMBAT_BASE_SOURCE['Files'],COMBAT_BASE_SOURCE['Bytes'],COMBAT_BASE_SOURCE['SHA256'])

def exact_retention(doc, override=None):
    assert set(doc)=={'BaseUIRefinementCommit','HistoricalUIRefinementManifestSHA256','HistoricalUISelectionManifestSHA256','Scope','BaseAssetTree','BaseSourceTree','Files','AddedPassArt'}
    assert doc['BaseUIRefinementCommit']==RETENTION_BASE
    assert doc['HistoricalUIRefinementManifestSHA256']==HISTORICAL_REFINEMENT_SHA
    assert doc['HistoricalUISelectionManifestSHA256']==HISTORICAL_UI_SHA
    assert doc['BaseAssetTree']==RETENTION_OLD_ASSET_TREE and doc['BaseSourceTree']==RETENTION_OLD_SOURCE_TREE
    assert doc['Scope']
    changes={r['Path']:r for r in doc['Files']}
    art={r['Path']:r for r in doc['AddedPassArt']}
    assert set(changes)==EXPECTED_RETENTION_PATHS and len(changes)==len(doc['Files'])
    assert set(art)==EXPECTED_PASS_ASSETS and len(art)==len(doc['AddedPassArt'])
    assert not set(changes).intersection(art)
    assert {p for p,r in changes.items() if p.startswith('src/') and r.get('BaseSHA256') is None}==EXPECTED_NEW_RETENTION_SOURCE
    def read(path):
        return override[path] if override and path in override else read_path(path)
    for path,r in changes.items():
        assert not path.startswith('assets/') and set(r)=={'Path','BaseBytes','BaseSHA256','Bytes','SHA256','Reason'} and r['Reason']
        assert (r['BaseBytes'] is None)==(r['BaseSHA256'] is None)
        assert r['BaseSHA256']!=r['SHA256']
        expected=combat_current(path,r);data=read(path);assert digest(data)==expected['SHA256'] and len(data)==expected['Bytes'],path
    for path,r in art.items():
        assert set(r)=={'Path','Bytes','SHA256','Reason'} and r['Reason']
        data=read(path);assert digest(data)==r['SHA256'] and len(data)==r['Bytes'],path
    return changes,art
ret_changes,pass_art=exact_retention(retention)
def current_row(path,old):
    if path in ret_changes:
        new=ret_changes[path]
        assert new['BaseSHA256']==old['SHA256'] and new['BaseBytes']==old['Bytes'],path
        old=new
    return combat_current(path,old)
def reconstructed_source_tree(paths):
    h=hashlib.sha256();count=total=0
    for p in sorted(paths,key=lambda item:item.relative_to(ROOT).as_posix()):
        path=p.relative_to(ROOT).as_posix()
        if path in EXPECTED_NEW_AUDIT_SOURCE or path in EXPECTED_NEW_PERF_SOURCE or path in EXPECTED_NEW_HUD1_SOURCE or path in EXPECTED_NEW_HUD2_SOURCE or path in EXPECTED_NEW_RADIAL_SOURCE or path in EXPECTED_STYLE_B_NEW_SOURCE or path in EXPECTED_AMBIENT_NEW_SOURCE or path in EXPECTED_NATIVE_NEW_SOURCE or path in EXPECTED_ADMISSION_NEW_SOURCE or path in EXPECTED_GUARD_NEW_SOURCE:continue
        if path in ret_changes:
            row=ret_changes[path]
            if row['BaseSHA256'] is None:
                assert path in EXPECTED_NEW_RETENTION_SOURCE
                continue
            sha,n=row['BaseSHA256'],row['BaseBytes']
        elif path in combat_changes:
            row=combat_changes[path]
            if row['BaseSHA256'] is None:
                assert path in EXPECTED_NEW_COMBAT_SOURCE;continue
            sha,n=row['BaseSHA256'],row['BaseBytes']
        elif path in ecology_changes:
            row=ecology_changes[path]
            if row['BaseSHA256'] is None:
                assert path in EXPECTED_NEW_ECOLOGY_SOURCE;continue
            sha,n=row['BaseSHA256'],row['BaseBytes']
        else:
            sha,n=audit_base_bytes(path)
        h.update(path.encode()+b'\0'+sha.encode()+b'\n');count+=1;total+=n
    return count,total,h.hexdigest()

# The exact predecessor source tree is reconstructed with the reviewed old
# hashes, not with a directory-wide exception. Any unmapped source is fatal.
assert reconstructed_source_tree(construction_prior_sources())==(
    RETENTION_OLD_SOURCE_TREE['Files'],RETENTION_OLD_SOURCE_TREE['Bytes'],RETENTION_OLD_SOURCE_TREE['SHA256'])

assert ui['BaseVisualCommit'] == BASE
assert ui['HistoricalVisualManifestSHA256'] == VISUAL_SHA
assert ui['HistoricalAudioManifestSHA256'] == AUDIO_SHA
assert ui['HistoricalAudioSuccessorSHA256'] == AUDIO_VISUAL_SHA
assert ui['ImmutableAssetTree'] == {'Files':432, 'Bytes':286769926, 'SHA256':ASSET_SHA}
assert ui['ProtectedSourceTree'] == {'Files':82, 'Bytes':1836462, 'SHA256':PROTECTED_SOURCE_SHA}

# Original 432 assets remain byte-identical; only exact newly authored
# collection-card source assets can be added. No replacement, ID, upload or
# generic media/source exception is granted.
all_assets = [p for p in (ROOT / 'assets').rglob('*') if p.is_file()
          and not ('__pycache__' in p.parts and p.suffix == '.pyc')]
# Authoritative predecessor tree remains exact; new add-only approved extension files are separately pinned.
owner_additions=[p for p in all_assets if p.relative_to(ROOT).as_posix() in runtime.NEW_ASSET]
assert {p.relative_to(ROOT).as_posix() for p in owner_additions} == runtime.NEW_ASSET
for p in owner_additions:
    data=p.read_bytes();assert runtime.predecessor(RUNTIME_ROWS,p.relative_to(ROOT).as_posix(),digest(data),len(data))==(None,None)
all_assets=[p for p in all_assets if p not in owner_additions]
assert {p.relative_to(ROOT).as_posix() for p in all_assets if p.relative_to(ROOT).as_posix() in EXPECTED_ADMISSION_ASSETS}==EXPECTED_ADMISSION_ASSETS
all_assets=[p for p in all_assets if p.relative_to(ROOT).as_posix() not in EXPECTED_ADMISSION_ASSETS]
assets=[p for p in all_assets if p.relative_to(ROOT).as_posix() not in EXPECTED_STYLE_B_ASSETS]
assert {p.relative_to(ROOT).as_posix() for p in all_assets if p not in assets}==EXPECTED_STYLE_B_ASSETS
assert len(all_assets)==442+len(EXPECTED_STYLE_B_ASSETS)
assert tree_digest(assets)==(442,288250723,COMBAT_BASE_ASSETS['SHA256']),'All 442 predecessor source assets are immutable in gameplay stage'
prior_assets = [p for p in assets if p.relative_to(ROOT).as_posix() not in EXPECTED_PASS_ASSETS]
assert tree_digest(prior_assets)==(440,287907416,RETENTION_OLD_ASSET_TREE['SHA256'])
original_assets = [p for p in prior_assets if p.relative_to(ROOT).as_posix() not in EXPECTED_REFINEMENT_ASSET_ADDITIONS]
assert tree_digest(original_assets) == (432, 286769926, ASSET_SHA), 'Original raw asset tree changed'
assert len(assets) == 432 + len(EXPECTED_REFINEMENT_ASSET_ADDITIONS) + len(EXPECTED_PASS_ASSETS), 'Unexpected asset addition/removal'
protected = [p for p in (ROOT / 'src').rglob('*.luau')
             if p.relative_to(ROOT).as_posix() not in SOURCE_CHANGES and p.relative_to(ROOT).as_posix() not in CONSTRUCTION_NEW_SOURCE|MULTI_NEW_SOURCE|runtime.NEW_SOURCE]
assert reconstructed_source_tree(protected) == (82, 1836462, PROTECTED_SOURCE_SHA), 'Unreviewed runtime/server authority change'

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
        expected=current_row(path,r);data=read(path);assert digest(data)==expected['SHA256'] and len(data)==expected['Bytes'] and r['SHA256']!=r['BaseSHA256'],path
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
# The only new pass art is a single original source badge; no Roblox ID or
# real item listing exists. The dormant mutation offer has no image or quote.
pass_path='assets/ui/pass_icons/PassDoubleMoney.png'
info=json.loads(read_path('assets/ui/pass_icons/manifest.json'))
assert info['SchemaVersion']==1 and info['SourceOnly'] is True and info['NativePublished'] is False
assert set(info['Artworks'])=={'PassDoubleMoney'}
badge=info['Artworks']['PassDoubleMoney']
assert badge['PassKey']=='DoubleMoney' and badge['File']=='PassDoubleMoney.png'
assert badge['RobloxImageId'] is None and badge['RobloxPassId'] is None
assert badge['Width']==badge['Height']==512 and badge['ColorMode']=='RGB'
assert badge['Bytes']==pass_art[pass_path]['Bytes']==342063
assert badge['SHA256']==pass_art[pass_path]['SHA256']=='990df3b6e48d2a6495d3d2d7ae364fde3122d77a88f9959c50db5ea5a46ca104'
assert badge['AuthoringMethod'] and badge['Normalization'] and badge['RuntimeContract']
with Image.open(ROOT/pass_path) as im:
    assert im.format=='PNG' and im.mode=='RGB' and im.size==(512,512)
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
fixed_path='src/overhaul_ui/OverhaulUIGarageViews.luau'
must_fail(lambda:exact_fixed(fixed,{fixed_path:read_path(fixed_path)+b'\n'}))
wrong=copy.deepcopy(fixed);wrong['Files'].append({'Path':pass_path})
must_fail(lambda:exact_fixed(wrong))
wrong=copy.deepcopy(fixed);next(r for r in wrong['Files']if r['Path']==fixed_path)['BaseSHA256']='0'*64
must_fail(lambda:exact_fixed(wrong))
wrong=copy.deepcopy(fixed);wrong['Files'].append(copy.deepcopy(wrong['Files'][0]))
must_fail(lambda:exact_fixed(wrong))
wrong=copy.deepcopy(fixed);wrong['BaseCommit']='0'*40
must_fail(lambda:exact_fixed(wrong))
for lifecycle_path in ('src/submarine/SubmarineCosmeticGear.luau','tests/test_submarine_v12_module_client_integration.luau'):
    must_fail(lambda:exact_fixed(fixed,{lifecycle_path:read_path(lifecycle_path)+b'\n'}))
    wrong_lifecycle=copy.deepcopy(fixed);next(r for r in wrong_lifecycle['Files']if r['Path']==lifecycle_path)['BaseSHA256']='0'*64
    must_fail(lambda:exact_fixed(wrong_lifecycle))
guard_path=next(iter(guard_changes))
must_fail(lambda:exact_guard(guard,{guard_path:read_path(guard_path)+b'\n'}))
wrong=copy.deepcopy(guard);wrong['Files'].append({'Path':pass_path})
must_fail(lambda:exact_guard(wrong))
admission_path=next(p for p in admission_changes if p.startswith('src/'))
must_fail(lambda:exact_admission(admission,{admission_path:read_path(admission_path)+b'\n'}))
if admission_assets:
    new_asset_path=next(iter(admission_assets))
    must_fail(lambda:exact_admission(admission,{new_asset_path:read_path(new_asset_path)+b'\n'}))
wrong=copy.deepcopy(admission);wrong['AddedAssets'].append({'Path':pass_path})
must_fail(lambda:exact_admission(wrong))
native_path=next(p for p in native_changes if p.startswith('src/'))
must_fail(lambda:exact_native(native,{native_path:read_path(native_path)+b'\n'}))
wrong=copy.deepcopy(native);wrong['Files'].append({'Path':pass_path})
must_fail(lambda:exact_native(wrong))
ambient_path=next(p for p in ambient_changes if p.startswith('src/'))
must_fail(lambda:exact_ambient(ambient,{ambient_path:read_path(ambient_path)+b'\n'}))
wrong=copy.deepcopy(ambient);wrong['Files'].append({'Path':pass_path})
must_fail(lambda:exact_ambient(wrong))
style_b_path=next(p for p in style_b_changes if p.startswith('src/'))
style_art_path=next(iter(style_b_art))
must_fail(lambda:exact_style_b(style_b,{style_b_path:read_path(style_b_path)+b'\n'}))
must_fail(lambda:exact_style_b(style_b,{style_art_path:read_path(style_art_path)+b'\n'}))
wrong=copy.deepcopy(style_b);wrong['AddedHUDArt'].append({'Path':pass_path})
must_fail(lambda:exact_style_b(wrong))
wrong=copy.deepcopy(style_b);wrong['Files'].append({'Path':'src/aquarium/PassEntitlementService.luau'})
must_fail(lambda:exact_style_b(wrong))
radial_path=next(p for p in radial_changes if p.startswith('src/'))
must_fail(lambda:exact_radial(radial,{radial_path:read_path(radial_path)+b'\n'}))
wrong=copy.deepcopy(radial);wrong['Files'].append({'Path':pass_path})
must_fail(lambda:exact_radial(wrong))
hud2_path=next(p for p in hud2_changes if p.startswith('src/'))
must_fail(lambda:exact_hud2(hud2,{hud2_path:read_path(hud2_path)+b'\n'}))
wrong=copy.deepcopy(hud2);wrong['Files'].append({'Path':pass_path})
must_fail(lambda:exact_hud2(wrong))
hud_path=next(p for p in hud1_changes if p.startswith('src/'))
must_fail(lambda:exact_hud1(hud1,{hud_path:read_path(hud_path)+b'\n'}))
wrong=copy.deepcopy(hud1);wrong['Files'].append({'Path':pass_path})
must_fail(lambda:exact_hud1(wrong))
wrong=copy.deepcopy(hud1);wrong['Files'].append({'Path':'src/aquarium/PassEntitlementService.luau'})
must_fail(lambda:exact_hud1(wrong))
perf_path=next(p for p in perf_changes if p.startswith('src/'))
must_fail(lambda:exact_performance(performance,{perf_path:read_path(perf_path)+b'\n'}))
wrong=copy.deepcopy(performance);wrong['Files'].append({'Path':pass_path})
must_fail(lambda:exact_performance(wrong))
wrong=copy.deepcopy(performance);wrong['Files'].append({'Path':'src/aquarium/PassEntitlementService.luau'})
must_fail(lambda:exact_performance(wrong))
audit_path=next(p for p in audit_changes if p.startswith('src/'))
must_fail(lambda:exact_audit(audit,{audit_path:read_path(audit_path)+b'\n'}))
wrong=copy.deepcopy(audit);wrong['Files'].append({'Path':pass_path})
must_fail(lambda:exact_audit(wrong))
wrong=copy.deepcopy(audit);wrong['Files'].append({'Path':'src/aquarium/PassEntitlementService.luau'})
must_fail(lambda:exact_audit(wrong))
wrong=copy.deepcopy(audit);wrong['ArchivalRenames'][0]['SHA256']='0'*64
must_fail(lambda:exact_audit(wrong))
eco_path=next(iter(ecology_changes))
must_fail(lambda:exact_ecology(ecology,{eco_path:read_path(eco_path)+b'\n'}))
wrong=copy.deepcopy(ecology);wrong['Files'].append({'Path':pass_path})
must_fail(lambda:exact_ecology(wrong))
wrong=copy.deepcopy(ecology);wrong['Files'].append({'Path':'src/aquarium/PassEntitlementService.luau'})
must_fail(lambda:exact_ecology(wrong))
combat_path=next(iter(combat_changes))
must_fail(lambda:exact_combat(combat,{combat_path:read_path(combat_path)+b'\n'}))
wrong=copy.deepcopy(combat);wrong['Files'].append({'Path':pass_path})
must_fail(lambda:exact_combat(wrong))
wrong=copy.deepcopy(combat);wrong['Files'].append({'Path':'src/aquarium/PassEntitlementService.luau'})
must_fail(lambda:exact_combat(wrong))
must_fail(lambda:exact_retention(retention,{pass_path:read_path(pass_path)+b'\n'}))
test_changed=next(iter(ret_changes))
must_fail(lambda:exact_retention(retention,{test_changed:read_path(test_changed)+b'\n'}))
wrong=copy.deepcopy(retention);wrong['Files'].append({'Path':'src/overhaul_world/WorldAmbience.luau'})
must_fail(lambda:exact_retention(wrong))
wrong=copy.deepcopy(retention);wrong['AddedPassArt'].append({'Path':next(p.relative_to(ROOT).as_posix() for p in original_assets if p.suffix=='.wav')})
must_fail(lambda:exact_retention(wrong))
for path, row in rows.items():
    assert not path.startswith('assets/') and row['Reason'], path
    assert set(row) == {'Path','BaseBytes','BaseSHA256','Bytes','SHA256','Reason'}, path
    current = current_row(path,refined.get(path, row))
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
        data = read_path(path);expected=current_row(path,row)
        assert digest(data) == expected['SHA256'] and len(data) == expected['Bytes'], path
print(f'PASS exact ecology successor: {len(ecology_changes)} approved code/test/doc paths; all 442 predecessor assets and 102 exact predecessor runtime sources preserved')
print(f'PASS exact capture successor: {len(combat_changes)} approved code/test/doc paths; all 442 predecessor assets and 100 exact predecessor runtime sources preserved')
print(f'PASS exact retention successor: {len(ret_changes)} approved code/test/doc paths, {len(pass_art)} add-only pass-art files; 440 immutable predecessor assets, 97 exact predecessor runtime sources')
print(f'PASS full UI refinement: {len(refined)} exact checkpoint source/test deltas, {len(added_art)} add-only collection art files; 432 immutable predecessor assets, 82 protected runtime files; historical UI/visual/audio manifests byte-identical')

print(f'PASS exact audit successor: {len(audit_changes)} reviewed changes; all 442 assets and 105 exact predecessor source files preserved')

print(f'PASS exact performance successor: {len(perf_changes)} reviewed changes; all 442 assets and 106 exact predecessor source files preserved')

print(f'PASS exact HUD wave 1 successor: {len(hud1_changes)} reviewed changes; all 442 assets and 107 exact predecessor source files preserved')

print(f'PASS exact HUD wave 2 successor: {len(hud2_changes)} reviewed changes; all 442 assets and 113 exact predecessor source files preserved')

print(f'PASS exact radial successor: {len(radial_changes)} reviewed changes; all 442 assets and 117 exact predecessor source files preserved')

print(f"PASS exact approved Style B successor: {len(style_b_changes)} exact reviewed source/test/doc files, {len(style_b_art)} add-only art sources; all 442 historical assets and all 117 predecessor source files preserved")

print(f'PASS exact optional ocean decoration successor: {len(ambient_changes)} reviewed paths, 128 prior sources and all 483 prior assets preserved')

print(f'PASS exact native-source successor: {len(native_changes)} reviewed paths, 129 predecessor sources and all prior live assets preserved')

print(f'PASS exact authored art-admission successor: {len(admission_changes)} reviewed paths and {len(admission_assets)} add-only protected extension assets; all 162 source preimages and 483 prior assets preserved')

print(f'PASS exact private native guard successor: {len(guard_changes)} source/test/doc paths, all 166 prior sources and 488 existing assets preserved')

print(f'PASS exact fixed-frame loadouts successor: {len(fixed_changes)} reviewed paths, all 166 predecessor sources, 488 assets, 1035 art files and 49 extra archive/media files preserved')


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
