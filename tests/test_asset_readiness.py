#!/usr/bin/env python3
"""Tests for tools/audit_assets.py and docs/ASSET_READINESS_REPORT.md.

Verifies the audit is driven by the real manifests/catalogs (no invented IDs),
renders every required total/key, detects missing required assets, flags
duplicate IDs, handles the FISH_SHOAL virtual exception, and is deterministic.

Run: python tests/test_asset_readiness.py
Exit code is 0 only when every check passes.
"""
from __future__ import annotations

import importlib.util
import json
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
AUDIT_PATH = ROOT / "tools/audit_assets.py"
REPORT_PATH = ROOT / "docs/ASSET_READINESS_REPORT.md"

spec = importlib.util.spec_from_file_location("audit_assets", AUDIT_PATH)
audit = importlib.util.module_from_spec(spec)
assert spec.loader is not None
spec.loader.exec_module(audit)

passed = 0
failed = 0


def check(cond: bool, msg: str) -> None:
    global passed, failed
    if cond:
        passed += 1
    else:
        failed += 1
        print("FAIL:", msg)


def main() -> int:
    # 1. Report exists and matches a fresh render (stale check + determinism) ----
    check(REPORT_PATH.is_file(), "docs/ASSET_READINESS_REPORT.md exists")
    if not REPORT_PATH.is_file():
        print("RESULT: cannot continue without report")
        return 1
    report = REPORT_PATH.read_text(encoding="utf-8")

    data1 = audit.audit_repo(ROOT)
    render1 = audit.render_report(data1)
    data2 = audit.audit_repo(ROOT)
    render2 = audit.render_report(data2)
    check(render1 == render2, "audit_repo + render_report is deterministic across two runs")
    check(report == render1, "committed report matches fresh render (not stale)")
    check(len(render1.splitlines()) > 150, "report has substantive content")

    # 2. Totals: required / recommended / optional and separate category totals -
    t = data1["totals"]
    check(t["catalog_total"] == 46, "catalog total is 46 logical keys")
    check(t["required"] == 9, "required total is 9")
    check(t["recommended"] == 8, "recommended total is 8")
    check(t["optional"] == 29, "optional total is 29")
    check(t["required"] + t["recommended"] + t["optional"] == t["catalog_total"], "tiers partition catalog total")
    check(t["virtual"] == 1, "exactly one virtual key")
    check(t["underwater_total"] == 50, "underwater manifest total is 50 entries")
    check(t["underwater_logical"] == 31, "underwater logical keys = 31")
    check(t["underwater_variants"] == 19, "underwater LOD variants = 19")
    check(t["underwater_uploaded"] == 1, "underwater uploaded = 1 (FishingRod_Basic_A)")
    check(t["underwater_pending"] == 49, "underwater pending = 49")
    check(t["shipprops_total"] == 5, "ship props manifest total = 5")
    check(t["shipprops_published"] == 5, "ship props published = 5")
    check(t["monster"] == 2, "monster total = 2")
    check(t["surface_events"] == 8, "surface events total = 8")
    check(t["wrecks"] == 4, "wrecks total = 4")
    check(t["wildlife"] == 6, "wildlife total = 6")
    check(t["sea_stacks"] == 5, "sea stacks total = 5")
    check(t["existing"] == 7, "existing templates total = 7")

    check("## Totals" in report, "report has Totals section")
    check(
        "| EnvironmentAssetCatalog (all keys) | 46 | 9 | 8 | 29 |" in report,
        "report totals row shows 46 / 9 required / 8 recommended / 29 optional",
    )
    check("| Surface events (`Surface`) | 8 | 4 | 0 | 4 |" in report, "report has surface events total")
    check("| Wrecks (`Wrecks`) | 4 | 0 | 0 | 4 |" in report, "report has wrecks total")
    check("| Wildlife (`Wildlife`) | 6 | 1 | 0 | 5 |" in report, "report has wildlife total")
    check("| Sea stacks (`SeaStacks`) | 5 | 1 | 0 | 4 |" in report, "report has sea stacks total")
    check("| Ship props (`ShipProps`) | 14 | 3 | 1 | 10 |" in report, "report has ship props total")
    check("| Monster (`Monsters`) | 2 | 0 | 0 | 2 |" in report, "report has monster total")
    check("| Underwater manifest entries | 50 |" in report, "report has underwater total")

    # 3. Per-key rows and real IDs ----------------------------------------------
    for key in (
        "Surface_CargoRaft_A",
        "Surface_DistressLifeboat_A",
        "Bird_Gull_A",
        "SeaStack_Arch_A",
        "Ship_Cooker_A",
        "Ship_Cannon_A",
        "Ship_Hull_A",
        "Monster_Kraken_Hero_A",
        "Wreck_Brigantine_HalfSunk_A",
        "MenuShipModel",
        "FishShoal_A",
    ):
        check(f"| `{key}` |" in report, f"report has catalog row for {key}")
    for key in (
        "FishingRod_Basic_A",
        "Anemone_Cluster_A",
        "Fish_Koi_A_LOD2",
        "ReefRock_Arch_A_LOD1",
        "Coral_ReefCluster_A",
    ):
        check(f"| `{key}` |" in report, f"report has underwater row for {key}")
    for key in ("Ship_Cooker_A", "Ship_Anchor_A", "Ship_RepairBox_A", "Ship_Cannon_A", "Ship_Hull_A"):
        check(f"| `{key}` | ShipProps |" in report or f"| `{key}` | Existing |" in report,
              f"ship props manifest row present for {key}")

    catalog_by_key = {row["key"]: row for row in data1["catalog_rows"]}
    underwater_by_key = {row["key"]: row for row in data1["underwater_rows"]}

    # No invented IDs: every non-null catalog ID appears in the catalog source
    # and in at least one records/asset_ids ledger; underwater IDs mirror the manifest.
    catalog_text = (ROOT / audit.CATALOG_REL).read_text(encoding="utf-8")
    for row in data1["catalog_rows"]:
        if row["asset_id"] is not None:
            check(str(row["asset_id"]) in catalog_text, f"{row['key']} assetId exists in catalog source")
            check(len(row["ledger_match"]) > 0, f"{row['key']} assetId found in records/asset_ids ledgers")
        else:
            check(row["asset_id"] is None, f"{row['key']} has no invented assetId")

    underwater_raw = json.loads((ROOT / audit.UNDERWATER_MANIFEST_REL).read_text(encoding="utf-8"))
    for row in data1["underwater_rows"]:
        raw_asset_id = underwater_raw["assets"][row["key"]].get("assetId")
        check(row["asset_id"] == raw_asset_id, f"{row['key']} underwater assetId mirrors manifest")
    check(underwater_by_key["FishingRod_Basic_A"]["asset_id"] == 81466539814810,
          "FishingRod_Basic_A keeps the real uploaded ID 81466539814810")
    check(underwater_by_key["FishingRod_Basic_A_LOD1"]["asset_id"] is None,
          "FishingRod_Basic_A_LOD1 stays pending/null")

    # 4. Required gaps: real list + synthetic detection -------------------------
    gap_keys = {g["key"] for g in data1["required_gaps"]}
    expected_gaps = {
        "Surface_CargoRaft_A",
        "Surface_CargoCrate_A",
        "Surface_Barrel_A",
        "Surface_DistressLifeboat_A",
        "Bird_Gull_A",
        "SeaStack_Arch_A",
    }
    check(gap_keys == expected_gaps, f"required gaps are exactly the 6 unauthored required keys (got {sorted(gap_keys)})")
    check("## Required gaps (missing required templates)" in report, "report has required gaps section")
    for key in sorted(expected_gaps):
        check(f"| `{key}` |" in report, f"required gap listed in report: {key}")
    check("FishShoal_A" not in gap_keys, "virtual FishShoal_A is not a required gap")
    for key in ("Ship_Cooker_A", "Ship_Anchor_A", "Ship_RepairBox_A"):
        check(key not in gap_keys, f"uploaded required key not reported as missing: {key}")
    for g in data1["required_gaps"]:
        check(catalog_by_key[g["key"]]["required"] is True, f"gap {g['key']} is flagged required in catalog")
        check(catalog_by_key[g["key"]]["asset_id"] is None, f"gap {g['key']} has no assetId")
        check(catalog_by_key[g["key"]]["virtual"] is False, f"gap {g['key']} is not virtual")

    fake_required = {
        "key": "Fake_Required_A",
        "category": "Surface",
        "category_label": "Surface events",
        "required": True,
        "virtual": False,
        "asset_id": None,
        "template_path": "ReplicatedStorage.TempestTideAssets.Surface.Fake_Required_A",
        "source_file": audit.CATALOG_REL,
    }
    synthetic_gaps = audit.find_required_gaps(
        [
            fake_required,
            {**fake_required, "key": "Fake_Uploaded_A", "asset_id": 123456789012},
            {**fake_required, "key": "Fake_Virtual_A", "virtual": True},
            {**fake_required, "key": "Fake_Optional_A", "required": False},
        ]
    )
    check([g["key"] for g in synthetic_gaps] == ["Fake_Required_A"],
          "find_required_gaps detects a required key with no assetId and ignores uploaded/virtual/optional")
    check(audit.audit_repo(ROOT)["required_gaps"] == data1["required_gaps"],
          "missing-required detection is stable across runs")

    # 5. Virtual FISH_SHOAL exception -------------------------------------------
    fish = catalog_by_key.get("FishShoal_A")
    check(fish is not None, "FishShoal_A is present in parsed catalog")
    if fish is not None:
        check(fish["virtual"] is True, "FishShoal_A is virtual")
        check(fish["required"] is False, "FishShoal_A is not required")
        check(fish["asset_id"] is None, "FishShoal_A has no asset ID")
        check(fish["template_path"] is None, "FishShoal_A has no template path")
        check("virtual" in fish["status"], "FishShoal_A status is virtual/runtime_composed")
        check("runtime_composed" in fish["status"], "FishShoal_A status reports runtime_composed")
        check(fish["local_files"] == [], "FishShoal_A has no local files to check")
    check(data1["virtual_keys"] == ["FishShoal_A"], "virtual key list is exactly FishShoal_A")
    fish_alias_targets = {a for a, target in data1["aliases"].items() if target == "FishShoal_A"}
    check("FishShoal" in fish_alias_targets, "alias FishShoal -> FishShoal_A is parsed")
    check("## FISH_SHOAL virtual exception" in report, "report has explicit FISH_SHOAL virtual exception section")
    check("`FishShoal_A` (aliases: `FishShoal`)" in report, "report names FishShoal_A and its FishShoal alias")
    check("excluded from required gaps" in report, "report states the virtual exception handling")
    wildlife = next(c for c in data1["category_totals"] if c["category"] == "Wildlife")
    check(wildlife["virtual"] == 1, "wildlife total counts exactly one virtual key")

    # 6. Local file checks -------------------------------------------------------
    check(data1["local_pass"] is True, "no referenced local files are missing in repo")
    check(data1["missing_local_files"] == [], "missing local file list is empty")
    check("Local file checks:** PASS" in report, "report reports local file check PASS")
    check(audit.rel_exists(ROOT, "assets/models/underwater/fauna/Fish_Koi_A.glb"),
          "local file check finds a real GLB")
    check(not audit.rel_exists(ROOT, "assets/models/underwater/fauna/Does_Not_Exist.glb"),
          "local file check rejects a missing GLB")

    # 7. Duplicate ID checks -----------------------------------------------------
    check(data1["duplicate_pass"] is True, "duplicate ID check passes")
    check(data1["unexpected_collisions"] == [], "no unexpected duplicate ID collisions")
    shared = data1["shared_references"]
    check(len(shared) == 1, "one intentional shared reference is reported")
    if shared:
        check(shared[0]["asset_id"] == 99243161071346, "shared reference is WoodenShip_A model id")
        check(shared[0]["keys"] == ["MenuShipModel", "ShipVisualModel"], "shared reference keys are MenuShipModel/ShipVisualModel")
    check("Duplicate ID checks:** PASS" in report, "report states duplicate ID check PASS")
    check("Unexpected collisions: **0**" in report, "report states 0 unexpected collisions")
    check(len(data1["catalog_collisions"]) == 1 and data1["catalog_collisions"][0]["shared_reference"] is True,
          "only the intentional shared reference exists in catalog")
    check(data1["shipprops_model_collisions"] == [], "no duplicate ship props modelAssetId")
    check(data1["shipprops_mesh_collisions"] == [], "no duplicate ship props meshId")

    dup_entries = [
        {"key": "A_Key", "asset_id": 900000000001},
        {"key": "B_Key", "asset_id": 900000000001},
    ]
    synthetic_dups = audit.find_duplicate_id_collisions(dup_entries)
    check(len(synthetic_dups) == 1 and synthetic_dups[0]["unexpected"] is True,
          "find_duplicate_id_collisions detects unrelated keys sharing one ID")
    synthetic_shared = audit.find_duplicate_id_collisions(
        [
            {"key": "Source_Key", "asset_id": 900000000002},
            {"key": "Live_Key", "asset_id": 900000000002, "source_asset_id": 900000000002},
        ]
    )
    check(len(synthetic_shared) == 1 and synthetic_shared[0]["unexpected"] is False,
          "find_duplicate_id_collisions allows an explicit sourceAssetId shared reference")
    check(audit.find_duplicate_id_collisions([{"key": "Only", "asset_id": 900000000003}]) == [],
          "find_duplicate_id_collisions returns empty without duplicates")

    # 8. Storm rock formation catalog + shipprops cross-checks -------------------
    rock = data1["rock_counts"]
    check(rock["total"] == 13, "StormRockFormationCatalog parses 13 formations")
    check(rock["island"] == 1, "one island formation parsed")
    check(rock["outcrop"] == 12, "12 outcrop formations parsed")
    check(all(k in catalog_by_key for k in rock["visual_keys"]), "all rock visual keys resolve in EnvironmentAssetCatalog")
    check("| `StormIslandMain` | Island | 30 | -26 | `SeaStack_BasaltCluster_A` |" in report,
          "report lists StormIslandMain formation row")
    check("`StormOutcrop_12`" in report, "report lists StormOutcrop_12 formation row")
    check(data1["shipprops_rows"][0]["exists"] is True, "ship props manifest entry has local GLB")
    for key in ("Ship_Cooker_A", "Ship_Anchor_A", "Ship_RepairBox_A", "Ship_Cannon_A", "Ship_Hull_A"):
        ship = data1["shipprops"][key]
        check(isinstance(ship.get("modelAssetId"), int), f"{key} has integer modelAssetId")
        check(catalog_by_key[key]["asset_id"] == ship["modelAssetId"],
              f"{key} catalog assetId matches shipprops manifest")
    check(data1["warnings"] == [], "no cross-check warnings (catalog/manifests/ledgers agree)")
    check("Cross-check warnings:** 0" in report, "report states 0 cross-check warnings")

    # 9. Report determinism across subprocess invocation (temp output) -----------
    import subprocess
    import tempfile

    with tempfile.TemporaryDirectory() as tmp:
        out1 = Path(tmp) / "r1.md"
        out2 = Path(tmp) / "r2.md"
        for out in (out1, out2):
            proc = subprocess.run(
                [sys.executable, str(AUDIT_PATH), "--root", str(ROOT), "--out", str(out)],
                capture_output=True,
                text=True,
                timeout=120,
            )
            check(proc.returncode == 0, f"audit CLI exits 0 (got {proc.returncode}: {proc.stderr.strip()})")
        if out1.is_file() and out2.is_file():
            check(out1.read_bytes() == out2.read_bytes(), "CLI output is byte-identical across runs")
            check(out1.read_text(encoding="utf-8") == report, "CLI output matches committed report")

    # 10. --check mode passes on the committed report ----------------------------
    proc = subprocess.run(
        [sys.executable, str(AUDIT_PATH), "--root", str(ROOT), "--check"],
        capture_output=True,
        text=True,
        timeout=120,
    )
    check(proc.returncode == 0, f"audit --check exits 0 (got {proc.returncode}: {proc.stderr.strip()})")
    check("PASS audit_assets" in proc.stdout, "audit --check prints PASS summary")

    print(f"Asset readiness checks: {passed} passed, {failed} failed")
    if failed:
        print("FAILED:", failed)
        return 1
    print("ALL ASSET READINESS CHECKS PASSED")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
