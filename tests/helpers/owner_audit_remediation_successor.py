"""Strict byte-linked nonmodel successor; keep every historic ledger and helper pinned.

The reviewed allowlist and newest ledger digest are immutable trust anchors.
The actual source tree is verified from live bytes, then each exact
historical source tree is reconstructed in order without needing git/network.
"""
import hashlib
import json
from . import owner_private_playtest_successor as private_stage
from . import owner_benign_media_successor as benign
from . import creature_visual_successor as fish
from . import owner_modular_successor as modular
from . import blue_water_successor as blue
from . import pdf_lighting_successor as pdf
from . import integration_successor as integration
from . import economy_successor as economy
from . import performance_successor as perf, harbor_successor as harbor, objective_successor as objective, loop_successor as loop

current, predecessor = perf.current, perf.predecessor
read_file, measured = perf.read_file, perf.measured
from . import owner_rounded_entry_miremaw_successor as rounded
BASE_COMMIT = '3e00aacafe12c991fef362b512dc3127f0a9b106'
REVIEWED_REMOTE_HEAD = '3e00aacafe12c991fef362b512dc3127f0a9b106'
PREVIOUS_LEDGER = 'docs/overhaul/V12_OWNER_ROUNDED_ENTRY_MIREMAW_SOURCE_SUCCESSOR.json'
PREVIOUS_SHA = '1e6ebd4dfd3ebae5cd8d4a47aa1f5b049ed3d5b300136031b9b770c42589f8b2'
OLD_HELPER = 'tests/helpers/owner_rounded_entry_miremaw_successor.py'
OLD_HELPER_SHA = '1ee9a74b045914f3b330c3e14f6e0a50ea21d1d798beea98946cedb2e143adcd'
LEDGER = 'docs/overhaul/V12_OWNER_AUDIT_REMEDIATION_SOURCE_SUCCESSOR.json'
LEDGER_SHA = '2e14b579a7e8a9c1e1ed2c9aefdc005498df9d586fe615639fec12dac1801e5b'
SOURCE_TREE_SHA256 = '74ec040424a85251f968f57927a9cbd1d2732091a5b3c2190d408ddc5de046ba'
CURRENT_SOURCE_COUNT = 204
APPROVED_FILES = ('.gitattributes', 'docs/QUALITY_GATES.md', 'docs/V12_NAVIGATION_CHART.md', 'docs/overhaul/HUD_DOCK_RECEIPT_PRESENTATION.md', 'docs/overhaul/NATIVE_IMPORT_HANDOFF.md', 'docs/overhaul/PRIVATE_HUD_RASTER_QA.md', 'src/aquarium/GameplayMetrics.luau', 'src/aquarium/LegacyMigration.luau', 'src/aquarium/OwnerAquariumFloorPresentationPolicy.luau', 'src/aquarium/OwnerAquariumModularFloorPolicy.luau', 'src/aquarium/OwnerAquariumSourceIntegration.luau', 'src/aquarium/OwnerAquariumUsernameBoard.luau', 'src/aquarium/PassEntitlementService.luau', 'src/aquarium/ProfileStore.luau', 'src/aquarium/ResearchProgressionService.luau', 'src/boot/MenuBoot.client.luau', 'src/menu/MenuBootLoader.luau', 'src/menu/MenuExperience.client.luau', 'src/menu/MenuStormVfx.luau', 'src/menu/MenuUI.luau', 'src/overhaul_ui/HudRasterPreview.luau', 'src/overhaul_ui/OverhaulAquariumDesignController.luau', 'src/overhaul_ui/OverhaulDockReceiptView.luau', 'src/overhaul_ui/OverhaulUICollectionViews.luau', 'src/overhaul_ui/OverhaulUIMapRules.luau', 'src/overhaul_ui/OverhaulUIMapView.luau', 'src/overhaul_ui/OverhaulUIMiniMapRules.luau', 'src/overhaul_ui/OwnerLiftClientPresentationBridge.luau', 'src/overhaul_world/AmbientSchoolPresentation.luau', 'src/overhaul_world/AquariumExhibitPresentation.luau', 'src/overhaul_world/HarborMotion.luau', 'src/overhaul_world/OceanDecorativePresentation.luau', 'src/overhaul_world/OwnerAquariumSoundPresentation.luau', 'src/overhaul_world/OwnerLiftStreamingPolicy.luau', 'src/overhaul_world/OwnerTidelightVisitorTourPolicy.luau', 'src/overhaul_world/TerrainAdmission.luau', 'src/overhaul_world/TerrainPlacementValidator.luau', 'src/overhaul_world/VisitorPresentation.luau', 'src/overhaul_world/WorldAmbience.luau', 'src/overhaul_world/WorldBuilder.luau', 'src/overhaul_world/WorldEventVisualRules.luau', 'src/overhaul_world/WorldSurfacePresentation.luau', 'src/overhaul_world/WorldVisualLOD.luau', 'src/subcapture/CreatureArtTemplates.luau', 'src/submarine/SubmarineInteractionContext.luau', 'src/submarine/SubmarineMapNavigation.luau', 'src/voyage/VoyageData.luau', 'src/voyage/VoyageGameValidator.luau', 'src/voyage/VoyageLobbyServer.luau', 'src/voyage/VoyageMenuServer.luau', 'tests/helpers/isolated_bridge_shell.py', 'tests/test_owner_aquarium_modular_exact_world_plan.luau', 'tests/test_owner_aquarium_source_integration.luau', 'tests/test_owner_lift_streaming_policy.luau', 'tests/test_owner_tidelight_visitor_tour_policy.luau', 'tests/test_submarine_v12_loading_gate.luau', 'tests/test_v12_audio_selection.py', 'tests/test_v12_audit_minimap_band_memo.luau', 'tests/test_v12_audit_ui_independent_repairs.luau', 'tests/test_v12_creature_art_rigs.luau', 'tests/test_v12_creature_vfx_assets.py', 'tests/test_v12_deployment.py', 'tests/test_v12_enclosed_wall_source_only.py', 'tests/test_v12_handoff_provenance.py', 'tests/test_v12_hud_raster_provider.luau', 'tests/test_v12_luau_diagnostics.py', 'tests/test_v12_menu_boot_cancellation.luau', 'tests/test_v12_owner_actual_visual_source_integration.luau', 'tests/test_v12_owner_aquarium_sound_presentation.luau', 'tests/test_v12_owner_aquarium_username_board.luau', 'tests/test_v12_owner_context_and_chart_failure_bounds.luau', 'tests/test_v12_perf_boot_preload.luau', 'tests/test_v12_persistence_audit_regressions.luau', 'tests/test_v12_persistence_transport_backoff.luau', 'tests/test_v12_private_hud_atlas_split.py', 'tests/test_v12_studio_stop.py', 'tests/test_v12_syntax_inventory.py', 'tests/test_v12_terrain_native_preflight.luau', 'tests/test_v12_terrain_placement_candidate.luau', 'tests/test_v12_title_import_preload.luau', 'tests/test_v12_ui_map_view.luau', 'tests/test_v12_ui_selection.py', 'tests/test_voyage_audit_reliability.luau', 'tests/test_world_presentation_audit_regressions.luau', 'tools/audit_v12_vfx_textures.py', 'tools/check_luau_diagnostics.py', 'tools/check_luau_syntax.py', 'tools/check_v12_deployment.py', 'tools/luau_lsp_baseline_sites.json', 'tools/prepare_private_hud_raster_place.py', 'tools/v12_deployment_manifest.json', 'tools/validate.sh')
EXACT_ADDED_FILES = ('.gitattributes', 'docs/overhaul/PRIVATE_HUD_RASTER_QA.md', 'tests/helpers/isolated_bridge_shell.py', 'tests/test_v12_audit_minimap_band_memo.luau', 'tests/test_v12_audit_ui_independent_repairs.luau', 'tests/test_v12_menu_boot_cancellation.luau', 'tests/test_v12_owner_context_and_chart_failure_bounds.luau', 'tests/test_v12_persistence_audit_regressions.luau', 'tests/test_v12_persistence_transport_backoff.luau', 'tests/test_v12_private_hud_atlas_split.py', 'tests/test_v12_syntax_inventory.py', 'tests/test_world_presentation_audit_regressions.luau', 'tools/check_luau_syntax.py', 'tools/luau_lsp_baseline_sites.json', 'tools/prepare_private_hud_raster_place.py')
EXACT_ADDED_SOURCE = ()
EXACT_ADDED_ART = ()
EXACT_ADDED_ASSET = ()
RUNTIME_LEDGER, RUNTIME_HELPER = rounded.RUNTIME_LEDGER, rounded.RUNTIME_HELPER
HISTORICAL_NEW_SOURCE = rounded.HISTORICAL_NEW_SOURCE
NEW_SOURCE = frozenset(rounded.NEW_SOURCE) | frozenset(EXACT_ADDED_SOURCE)
NEW_ART = frozenset(rounded.NEW_ART) | frozenset(EXACT_ADDED_ART)
NEW_ASSET = frozenset(rounded.NEW_ASSET) | frozenset(EXACT_ADDED_ASSET)


def read_successor(root):
    assert root.is_absolute() and root.resolve() == root
    for path, expected in ((rounded.OLD_HELPER, rounded.OLD_HELPER_SHA),
                           (private_stage.OLD_HELPER, private_stage.OLD_HELPER_SHA),
                           (benign.OLD_HELPER, benign.OLD_HELPER_SHA),
                           (fish.OLD_HELPER, fish.OLD_HELPER_SHA),
                           (modular.OLD_HELPER, modular.OLD_HELPER_SHA),
                           (blue.OLD_HELPER, blue.OLD_HELPER_SHA),
                           (pdf.OLD_HELPER, pdf.OLD_HELPER_SHA),
                           (integration.OLD_HELPER, integration.OLD_HELPER_SHA),
                           ("tests/helpers/loop_successor.py", "f4cdf17020482c40b5060fec166cfe3d886472d644fa45f14f971de03caf6ddd"),
                           ("tests/helpers/objective_successor.py", "1a30ac04ef6f6ac2c3873634bf9bee341b694b6ec239b5b63502452a236973c5"),
                           ("tests/helpers/harbor_successor.py", "9d167b2c72f11f44da84e8dee04c468f6b7c2da97d3e4538d97a27d290b781a6"),
                           (economy.OLD_HELPER, "d284fbf44baf2c8ddfdb52dbd9e0e324f7e73231df59c934ad77c66a7a9e1cbb"),
                           (perf.OLD_HELPER, perf.OLD_HELPER_SHA),
                           (RUNTIME_HELPER, perf.prior.OLD_HELPER_SHA)):
        assert measured(read_file(root, path))[0] == expected, path
    stages = [(rounded.LEDGER, rounded.LEDGER_SHA, rounded.SOURCE_TREE_SHA256, rounded.BASE_COMMIT),
              (private_stage.LEDGER, private_stage.LEDGER_SHA, private_stage.SOURCE_TREE_SHA256, private_stage.BASE_COMMIT),
              (benign.LEDGER, benign.LEDGER_SHA, benign.SOURCE_TREE_SHA256, benign.BASE_COMMIT),
              (fish.LEDGER, fish.LEDGER_SHA, fish.SOURCE_TREE_SHA256, fish.BASE_COMMIT),
              (modular.LEDGER, modular.LEDGER_SHA, modular.SOURCE_TREE_SHA256, modular.BASE_COMMIT),
              (blue.LEDGER, blue.LEDGER_SHA, blue.SOURCE_TREE_SHA256, blue.BASE_COMMIT),
              (pdf.LEDGER, pdf.LEDGER_SHA, pdf.SOURCE_TREE_SHA256, pdf.BASE_COMMIT),
              (integration.LEDGER, integration.LEDGER_SHA, integration.SOURCE_TREE_SHA256, integration.BASE_COMMIT),
              (economy.LEDGER, economy.LEDGER_SHA, economy.SOURCE_TREE_SHA256, "dc82642fef70df5c87a2b3e2e5b96c411d7ffc65"),
              (loop.LEDGER, loop.LEDGER_SHA, loop.SOURCE_TREE_SHA256, "697fd49a1547172666334395d64dedbc643f0a00"),
              (objective.LEDGER, objective.LEDGER_SHA, objective.SOURCE_TREE_SHA256, "10167859b20d4cc3e277ecb12a1fc6b07cc7d395"),
              (harbor.LEDGER, harbor.LEDGER_SHA, harbor.SOURCE_TREE_SHA256, "2d67d107ccc1c981c50a3adbdb32907e1d63e4c0"),
              (perf.LEDGER, perf.LEDGER_SHA, perf.SOURCE_TREE_SHA256, perf.BASE_COMMIT),
              (perf.prior.LEDGER, perf.prior.LEDGER_SHA, perf.prior.SOURCE_TREE_SHA256, perf.prior.BASE_COMMIT),
              (RUNTIME_LEDGER, perf.prior.PREVIOUS_SHA, perf.prior.old.SOURCE_TREE_SHA256, perf.prior.old.BASE_COMMIT)]
    accumulated = {}
    tree = {p.relative_to(root).as_posix(): measured(read_file(root, p.relative_to(root).as_posix()))
            for p in (root/"src").rglob("*") if p.is_file()}
    # Validate the new audit layer from current bytes *before* walking every
    # unmodified historical stage. No git, network or skip-bypasses in CI.
    assert measured(read_file(root, OLD_HELPER))[0] == OLD_HELPER_SHA
    blob = read_file(root, LEDGER)
    assert measured(blob)[0] == LEDGER_SHA
    current_doc = json.loads(blob)
    assert current_doc["BaseCommit"] == current_doc["ReviewedRemoteHead"] == BASE_COMMIT
    assert current_doc["SourceOnly"] is True and current_doc["NativeStudioVerified"] is False
    assert current_doc["PreviousLedgerSHA256"] == rounded.LEDGER_SHA == PREVIOUS_SHA
    assert current_doc["BaseSourceTreeSHA256"] == rounded.SOURCE_TREE_SHA256
    assert current_doc["CurrentSourceTreeSHA256"] == SOURCE_TREE_SHA256
    assert len(tree) == CURRENT_SOURCE_COUNT
    digest = hashlib.sha256()
    for name, (sha, _) in sorted(tree.items()):
        digest.update(name.encode()+b"\0"+sha.encode()+b"\n")
    assert digest.hexdigest() == SOURCE_TREE_SHA256
    rows = perf.parse_rows(current_doc)
    assert APPROVED_FILES == tuple(sorted(set(APPROVED_FILES))) == tuple(rows)
    assert tuple(name for name,row in rows.items() if row["BaseSHA256"] is None) == EXACT_ADDED_FILES
    assert tuple(n for n in EXACT_ADDED_FILES if n.startswith("src/")) == EXACT_ADDED_SOURCE
    assert tuple(n for n in EXACT_ADDED_FILES if n.startswith("art/")) == EXACT_ADDED_ART
    assert tuple(n for n in EXACT_ADDED_FILES if n.startswith("assets/")) == EXACT_ADDED_ASSET
    for name,row in rows.items():
        assert set(row) == {"Path","BaseSHA256","BaseBytes","SHA256","Bytes"}
        assert type(row["Bytes"]) is int and row["Bytes"] >= 0
        assert row["BaseBytes"] is None or (type(row["BaseBytes"]) is int and row["BaseBytes"] >= 0)
        base = row["BaseSHA256"],row["BaseBytes"]
        assert (base[0] is None) == (base[1] is None) and base[0] != row["SHA256"]
        for h in (row["SHA256"],base[0]):
            assert h is None or (len(h)==64 and all(c in "0123456789abcdef" for c in h))
        actual = measured(read_file(root,name))
        assert actual == (row["SHA256"],row["Bytes"]),name
        if name.startswith("src/"):
            assert tree[name] == actual
            if base[0] is None:
                assert name in EXACT_ADDED_SOURCE
                del tree[name]
            else:
                tree[name] = base
    accumulated = perf.compose(root, {}, rows)
    for index, (path, digest, expected, commit) in enumerate(stages):
        blob = read_file(root, path)
        assert measured(blob)[0] == digest, path
        doc = json.loads(blob)
        assert doc["BaseCommit"] == commit
        if index < 14:
            assert doc["PreviousLedgerSHA256"] == stages[index+1][1]
            assert doc["BaseSourceTreeSHA256"] == stages[index+1][2]
            assert doc["CurrentSourceTreeSHA256"] == expected
        else:
            assert doc["SourceTreeSHA256"] == expected
        if index <= 12:
            assert doc["SourceOnly"] is True and doc["NativeStudioVerified"] is False
        assert len(tree) == (rounded.CURRENT_SOURCE_COUNT if index == 0 else 204 if index == 1 else 202 if index == 2 else 197 if index == 3 else 196 if index == 4 else 174 if index <= 11 else 171), path
        h = hashlib.sha256()
        for name, (sha, _) in sorted(tree.items()):
            h.update(name.encode()+b"\0"+sha.encode()+b"\n")
        assert h.hexdigest() == expected, path
        rows = perf.parse_rows(doc)
        if index == 0:
            assert doc["ReviewedRemoteHead"] == rounded.REVIEWED_REMOTE_HEAD
            assert tuple(rows) == rounded.APPROVED_FILES and len(rows) == len(rounded.APPROVED_FILES)
            assert rounded.APPROVED_FILES == tuple(sorted(set(rounded.APPROVED_FILES)))
            assert tuple(name for name,row in rows.items() if row["BaseSHA256"] is None) == rounded.EXACT_ADDED_FILES
            assert tuple(name for name in rounded.EXACT_ADDED_FILES if name.startswith("src/")) == rounded.EXACT_ADDED_SOURCE
            assert tuple(name for name in rounded.EXACT_ADDED_FILES if name.startswith("art/")) == rounded.EXACT_ADDED_ART
            assert tuple(name for name in rounded.EXACT_ADDED_FILES if name.startswith("assets/")) == rounded.EXACT_ADDED_ASSET
            for name, row in rows.items():
                assert set(row) == {"Path", "BaseSHA256", "BaseBytes", "SHA256", "Bytes"}, name
                assert type(row["Bytes"]) is int and row["Bytes"] >= 0
                assert row["BaseBytes"] is None or (type(row["BaseBytes"]) is int and row["BaseBytes"] >= 0)
                assert len(row["SHA256"]) == 64 and all(c in "0123456789abcdef" for c in row["SHA256"])
                assert row["BaseSHA256"] is None or (len(row["BaseSHA256"]) == 64 and all(c in "0123456789abcdef" for c in row["BaseSHA256"]))
        if index == 1:
            assert doc["ReviewedRemoteHead"] == private_stage.REVIEWED_REMOTE_HEAD
            assert tuple(rows) == private_stage.APPROVED_FILES and len(rows) == len(private_stage.APPROVED_FILES)
            assert private_stage.APPROVED_FILES == tuple(sorted(set(private_stage.APPROVED_FILES)))
            assert tuple(name for name,row in rows.items() if row["BaseSHA256"] is None) == private_stage.EXACT_ADDED_FILES
            assert tuple(name for name in private_stage.EXACT_ADDED_FILES if name.startswith("src/")) == private_stage.EXACT_ADDED_SOURCE
            assert tuple(name for name in private_stage.EXACT_ADDED_FILES if name.startswith("art/")) == private_stage.EXACT_ADDED_ART
            assert tuple(name for name in private_stage.EXACT_ADDED_FILES if name.startswith("assets/")) == private_stage.EXACT_ADDED_ASSET
            for name, row in rows.items():
                assert set(row) == {"Path", "BaseSHA256", "BaseBytes", "SHA256", "Bytes"}, name
                assert type(row["Bytes"]) is int and row["Bytes"] >= 0
                assert row["BaseBytes"] is None or (type(row["BaseBytes"]) is int and row["BaseBytes"] >= 0)
                assert len(row["SHA256"]) == 64 and all(c in "0123456789abcdef" for c in row["SHA256"])
                assert row["BaseSHA256"] is None or (len(row["BaseSHA256"]) == 64 and all(c in "0123456789abcdef" for c in row["BaseSHA256"]))
        if index == 2:
            assert doc["ReviewedRemoteHead"] == benign.REVIEWED_REMOTE_HEAD
            assert tuple(rows) == benign.APPROVED_FILES and len(rows) == len(benign.APPROVED_FILES)
            assert benign.APPROVED_FILES == tuple(sorted(set(benign.APPROVED_FILES)))
            assert tuple(name for name,row in rows.items() if row["BaseSHA256"] is None) == benign.EXACT_ADDED_FILES
            assert tuple(name for name in benign.EXACT_ADDED_FILES if name.startswith("src/")) == benign.EXACT_ADDED_SOURCE
            assert tuple(name for name in benign.EXACT_ADDED_FILES if name.startswith("art/")) == benign.EXACT_ADDED_ART
            assert tuple(name for name in benign.EXACT_ADDED_FILES if name.startswith("assets/")) == benign.EXACT_ADDED_ASSET
            for name, row in rows.items():
                assert set(row) == {"Path", "BaseSHA256", "BaseBytes", "SHA256", "Bytes"}, name
                assert type(row["Bytes"]) is int and row["Bytes"] >= 0
                assert row["BaseBytes"] is None or (type(row["BaseBytes"]) is int and row["BaseBytes"] >= 0)
                assert len(row["SHA256"]) == 64 and all(c in "0123456789abcdef" for c in row["SHA256"])
                assert row["BaseSHA256"] is None or (len(row["BaseSHA256"]) == 64 and all(c in "0123456789abcdef" for c in row["BaseSHA256"]))
        if index == 3:
            assert doc["ReviewedRemoteHead"] == fish.REVIEWED_REMOTE_HEAD
            assert tuple(rows) == fish.APPROVED_FILES
            assert tuple(name for name,row in rows.items() if row["BaseSHA256"] is None) == fish.EXACT_ADDED_FILES
            for name, row in rows.items():
                assert set(row) == {"Path", "BaseSHA256", "BaseBytes", "SHA256", "Bytes"}, name
                assert type(row["Bytes"]) is int and row["Bytes"] >= 0
                assert row["BaseBytes"] is None or (type(row["BaseBytes"]) is int and row["BaseBytes"] >= 0)
                assert len(row["SHA256"]) == 64 and all(c in "0123456789abcdef" for c in row["SHA256"])
                assert row["BaseSHA256"] is None or (len(row["BaseSHA256"]) == 64 and all(c in "0123456789abcdef" for c in row["BaseSHA256"]))
        if index == 4:
            assert doc["ReviewedRemoteHead"] == modular.REVIEWED_REMOTE_HEAD
            assert tuple(rows) == modular.APPROVED_FILES
            assert tuple(name for name,row in rows.items() if row["BaseSHA256"] is None) == modular.EXACT_ADDED_FILES
            for name,row in rows.items():
                assert set(row) == {"Path", "BaseSHA256", "BaseBytes", "SHA256", "Bytes"}, name
                assert type(row["Bytes"]) is int and row["Bytes"] >= 0
                assert row["BaseBytes"] is None or (type(row["BaseBytes"]) is int and row["BaseBytes"] >= 0)
                assert len(row["SHA256"]) == 64 and all(c in "0123456789abcdef" for c in row["SHA256"])
                assert row["BaseSHA256"] is None or (len(row["BaseSHA256"]) == 64 and all(c in "0123456789abcdef" for c in row["BaseSHA256"]))
        if index in (5, 6, 7):
            stage = blue if index == 5 else pdf if index == 6 else integration
            assert doc["ReviewedRemoteHead"] == stage.REVIEWED_REMOTE_HEAD
            assert tuple(rows) == stage.APPROVED_FILES and len(rows) == len(stage.APPROVED_FILES)
            assert stage.APPROVED_FILES == tuple(sorted(set(stage.APPROVED_FILES)))
            for name, row in rows.items():
                assert set(row) == {"Path", "BaseSHA256", "BaseBytes", "SHA256", "Bytes"}, name
                assert type(row["Bytes"]) is int and row["Bytes"] >= 0
                assert row["BaseBytes"] is None or (type(row["BaseBytes"]) is int and row["BaseBytes"] >= 0)
                assert len(row["SHA256"]) == 64 and all(c in "0123456789abcdef" for c in row["SHA256"])
                assert row["BaseSHA256"] is None or (len(row["BaseSHA256"]) == 64 and all(c in "0123456789abcdef" for c in row["BaseSHA256"]))
        if index == 8:
            assert list(rows) == sorted(rows) and len(rows) == 29
            assert all(row["BaseSHA256"] is not None for row in rows.values())
        if index == 9:
            assert list(rows) == sorted(rows) and len(rows) == 25
            assert all(r["BaseSHA256"] is not None or n.startswith("tests/test_") for n, r in rows.items())
        if index == 10:
            assert list(rows) == sorted(rows) and len(rows) == 8
            assert all(row["BaseSHA256"] is not None for row in rows.values())
        if index == 11:
            assert list(rows) == sorted(rows)
            assert {n for n,r in rows.items() if n.startswith("src/") and r["BaseSHA256"] is None} == HISTORICAL_NEW_SOURCE
        for name, row in rows.items():
            post = measured(read_file(root, name))
            assert predecessor(accumulated, name, *post) == (row["SHA256"], row["Bytes"]), name
            base = row["BaseSHA256"], row["BaseBytes"]
            assert base[0] != row["SHA256"] and (base[0] is None) == (base[1] is None)
            if name.startswith("src/"):
                assert tree[name] == (row["SHA256"], row["Bytes"])
                if base[0] is None:
                    assert (index == 0 and name in rounded.EXACT_ADDED_SOURCE) or (index == 1 and name in private_stage.EXACT_ADDED_SOURCE) or (index == 2 and name in benign.EXACT_ADDED_SOURCE) or (index == 3 and name in fish.EXACT_ADDED_SOURCE) or (index == 4 and name in modular.EXACT_ADDED_SOURCE) or (index == 6 and name in pdf.APPROVED_FILES) or (index == 11 and name in HISTORICAL_NEW_SOURCE)
                    del tree[name]
                else:
                    tree[name] = base
        accumulated = perf.compose(root, accumulated, rows)
    return accumulated
