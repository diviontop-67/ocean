"""Check actual handoff bytes, old ledger identity and strict failure cases."""
from pathlib import Path
from unittest.mock import patch

from helpers import owner_audit_final_closure_successor as handoff

root = Path(__file__).resolve().parents[1]
rows = handoff.read_successor(root)
for path in ("src/aquarium/LegacyMigration.luau", "src/aquarium/ProfileStore.luau",
             "tests/test_v12_handoff_deployment_boundaries.luau",
             "src/voyage/VoyageData.luau", "tests/test_voyage_lobby_summary_work.luau"):
    row = rows[path]
    data = (root / path).read_bytes()
    assert handoff.predecessor(rows, path, *handoff.measured(data)) == (row["BaseSHA256"], row["BaseBytes"])
    if row["BaseSHA256"] is not None:
        assert handoff.current(rows, path, {"SHA256": row["BaseSHA256"], "Bytes": row["BaseBytes"]}) == row
    try:
        handoff.predecessor(rows, path, row["SHA256"], row["Bytes"]+1)
    except AssertionError:
        pass
    else:
        raise AssertionError(f"Wrong postimage length accepted: {path}")

# Include previous ledger, helper and all monetary authority sources.
for path in ("tests/helpers/objective_successor.py", "docs/overhaul/V12_OBJECTIVE_SUCCESSOR.json",
             "tests/helpers/loop_successor.py", "docs/overhaul/V12_LOOP_SUCCESSOR.json",
             "src/aquarium/AquariumRules.luau", "src/aquarium/AquariumCatalog.luau",
             "src/subcapture/CreatureCatalog.luau", "src/aquarium/LateAquariumGrowth.luau",
             "src/overhaul_world/AquariumExhibitPresentation.luau", "tests/test_loop_metrics.luau",
             "src/aquarium/EnvironmentalEventService.luau", "src/overhaul_ui/OverhaulUICollectionViews.luau",
             ".github/workflows/validate.yml", "tests/helpers/harbor_successor.py", "docs/overhaul/V12_HARBOR_SUCCESSOR.json",
             "src/overhaul_ui/OverhaulUIController.luau", "src/overhaul_ui/OverhaulUIModel.luau",
             "src/submarine/SubmarineClient.client.luau", "tests/test_v12_client_ui_entry.luau",
             handoff.perf.PREVIOUS_LEDGER, handoff.perf.OLD_HELPER,
             "src/overhaul_world/HarborMotion.luau", "src/overhaul_ui/HarborDialogue.luau",
             "src/overhaul_world/HarborScenes.luau", "tools/v12_deployment_manifest.json",
             handoff.RUNTIME_LEDGER, handoff.RUNTIME_HELPER,
             handoff.PREVIOUS_LEDGER, handoff.OLD_HELPER, handoff.LEDGER,
             "src/aquarium/LegacyMigration.luau", "tests/test_v12_handoff_deployment_boundaries.luau",
             "src/voyage/VoyageData.luau", "tests/test_voyage_lobby_summary_work.luau") + (handoff.economy.LEDGER, handoff.OLD_HELPER, handoff.perf.LEDGER, handoff.economy.OLD_HELPER) + (handoff.pdf.LEDGER, handoff.OLD_HELPER, handoff.integration.LEDGER, "tests/helpers/integration_successor.py") + handoff.integration.APPROVED_FILES + handoff.pdf.APPROVED_FILES + (handoff.blue.LEDGER, handoff.OLD_HELPER) + handoff.blue.APPROVED_FILES + (handoff.modular.LEDGER, handoff.OLD_HELPER, handoff.modular.OLD_HELPER) + handoff.modular.APPROVED_FILES + (handoff.fish.LEDGER, handoff.fish.OLD_HELPER) + handoff.fish.APPROVED_FILES + (handoff.benign.LEDGER, handoff.benign.OLD_HELPER) + handoff.benign.APPROVED_FILES + (handoff.private_stage.LEDGER, handoff.private_stage.OLD_HELPER) + handoff.private_stage.APPROVED_FILES + (handoff.rounded.LEDGER, handoff.rounded.OLD_HELPER) + handoff.rounded.APPROVED_FILES + (handoff.audit.LEDGER, handoff.audit.OLD_HELPER) + handoff.audit.APPROVED_FILES + (handoff.round2.LEDGER, handoff.round2.OLD_HELPER) + handoff.round2.APPROVED_FILES + (handoff.mini.LEDGER, handoff.mini.OLD_HELPER) + handoff.mini.APPROVED_FILES + handoff.APPROVED_FILES:
    original = handoff.read_file
    def altered(root_, name):
        data = original(root_, name)
        return data+b"\n" if name == path else data
    with patch.object(handoff, "read_file", altered):
        try:
            handoff.read_successor(root)
        except AssertionError:
            pass
        else:
            raise AssertionError(f"Changed bytes accepted: {path}")
print("PASS exact handoff successor; immediate and older source preimages, live postimages and immutable ledger tamper negatives")
