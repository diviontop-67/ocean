#!/usr/bin/env python3
"""Asset readiness audit for TEMPEST TIDE.

Reads the real source manifests and asset-ID ledgers (never invents IDs) and
renders docs/ASSET_READINESS_REPORT.md.

Sources parsed:
  * src/shared/EnvironmentAssetCatalog.luau        (keys, tiers, template paths, IDs)
  * src/shared/StormRockFormationCatalog.luau      (formation -> SeaStack visual keys)
  * assets/models/underwater/asset_manifest.json
  * assets/models/underwater/custom_marine_upload_manifest.json
  * assets/models/shipprops/manifest.json
  * records/asset_ids/*.json                       (ID ledger cross-check)
  * src/underwater/UnderwaterAssetManifest.luau    (underwater TemplateRoot)
  * assets/models/underwater/** and shipprops/**   (local file checks)

Usage:
  python tools/audit_assets.py                 # regenerate the report
  python tools/audit_assets.py --check         # fail if report stale / collision / missing file
  python tools/audit_assets.py --check --strict  # also fail on known required gaps
"""
from __future__ import annotations

import argparse
import json
import re
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent

REPORT_REL = "docs/ASSET_READINESS_REPORT.md"
CATALOG_REL = "src/shared/EnvironmentAssetCatalog.luau"
ROCK_CATALOG_REL = "src/shared/StormRockFormationCatalog.luau"
UNDERWATER_MODULE_REL = "src/underwater/UnderwaterAssetManifest.luau"
UNDERWATER_MANIFEST_REL = "assets/models/underwater/asset_manifest.json"
UNDERWATER_UPLOAD_REL = "assets/models/underwater/custom_marine_upload_manifest.json"
SHIPPROPS_MANIFEST_REL = "assets/models/shipprops/manifest.json"
LEDGER_DIR_REL = "records/asset_ids"

UNDERWATER_ROOT_REL = "assets/models/underwater"

# Ordered breakdown of EnvironmentAssetCatalog categories (matches the Luau table).
CATEGORY_LABELS = {
    "Surface": "Surface events",
    "Wrecks": "Wrecks",
    "Wildlife": "Wildlife",
    "SeaStacks": "Sea stacks",
    "ShipProps": "Ship props",
    "Monsters": "Monster",
    "Existing": "Existing templates",
}

# Roblox asset IDs are 10+ digit integers. Values under these top-level keys are
# universe/place IDs, not assets, and are skipped during ledger scanning.
NON_ASSET_KEYS = {
    "universeId",
    "placeId",
    "menuPlaceId",
    "lobbyPlaceId",
    "templatePlaceId",
    "creator_user_id",
    "creatorUserId",
}
MIN_ASSET_ID = 10**10


# ---------------------------------------------------------------------------
# Luau source parsing (comment/string aware; never executes Luau)
# ---------------------------------------------------------------------------


def strip_luau_comments(text: str) -> str:
    """Blank out -- line comments and --[[ ]] block comments, preserving newlines."""
    out: list[str] = []
    i = 0
    n = len(text)
    while i < n:
        ch = text[i]
        if ch in ('"', "'"):
            quote = ch
            out.append(ch)
            i += 1
            while i < n:
                c = text[i]
                out.append(c)
                if c == "\\" and i + 1 < n:
                    out.append(text[i + 1])
                    i += 2
                    continue
                i += 1
                if c == quote:
                    break
            continue
        if ch == "-" and text.startswith("--", i):
            if text.startswith("--[[", i):
                end = text.find("]]", i + 4)
                if end == -1:
                    end = n
                # keep newlines for stable brace reporting (not needed, but tidy)
                out.append("\n" * text.count("\n", i, end))
                i = end + 2 if end < n else n
            else:
                end = text.find("\n", i)
                if end == -1:
                    end = n
                out.append(" " * (end - i))
                i = end
            continue
        out.append(ch)
        i += 1
    return "".join(out)


def find_matching_brace(text: str, open_index: int) -> int:
    """Return index of the '}' matching text[open_index] == '{'; -1 if unbalanced."""
    assert text[open_index] == "{"
    depth = 0
    i = open_index
    n = len(text)
    while i < n:
        c = text[i]
        if c in ('"', "'"):
            quote = c
            i += 1
            while i < n:
                if text[i] == "\\":
                    i += 2
                    continue
                if text[i] == quote:
                    i += 1
                    break
                i += 1
            continue
        if c == "{":
            depth += 1
        elif c == "}":
            depth -= 1
            if depth == 0:
                return i
        i += 1
    return -1


def parse_luau_fields(block: str) -> dict:
    """Extract simple table fields (strings, numbers, booleans) from a table body."""
    fields: dict = {}
    for match in re.finditer(r'(\w+)\s*=\s*"((?:[^"\\]|\\.)*)"', block):
        fields[match.group(1)] = match.group(2)
    no_strings = re.sub(r'"(?:[^"\\]|\\.)*"', '""', block)
    for match in re.finditer(r"\b(\w+)\s*=\s*(true|false)\b", no_strings):
        fields[match.group(1)] = match.group(2) == "true"
    for match in re.finditer(r"\b(\w+)\s*=\s*(-?\d+(?:\.\d+)?)\b", no_strings):
        raw = match.group(2)
        fields[match.group(1)] = float(raw) if "." in raw else int(raw)
    return fields


def parse_catalog_categories(text: str) -> dict:
    """Parse EnvironmentAssetCatalog.Categories.<Name>.{folder,rootPath}."""
    stripped = strip_luau_comments(text)
    match = re.search(r"EnvironmentAssetCatalog\.Categories\s*=\s*\{", stripped)
    if not match:
        return {}
    open_idx = stripped.index("{", match.start())
    close_idx = find_matching_brace(stripped, open_idx)
    if close_idx == -1:
        return {}
    body = stripped[open_idx + 1 : close_idx]
    categories: dict = {}
    for cat_match in re.finditer(r"\b([A-Za-z_]\w*)\s*=\s*\{", body):
        cat_open = body.index("{", cat_match.start())
        cat_close = find_matching_brace(body, cat_open)
        if cat_close == -1:
            continue
        fields = parse_luau_fields(body[cat_open + 1 : cat_close])
        root = fields.get("rootPath")
        if isinstance(root, str):
            categories[cat_match.group(1)] = {
                "folder": fields.get("folder") if isinstance(fields.get("folder"), str) else None,
                "rootPath": root,
                "label": fields.get("label", ""),
            }
    return categories


def parse_catalog_entries(text: str) -> list[dict]:
    """Parse every add(key, category, required, { ... }) call in the catalog."""
    stripped = strip_luau_comments(text)
    categories = parse_catalog_categories(text)
    entries: list[dict] = []
    pattern = re.compile(r'\badd\(\s*"([^"]+)"\s*,\s*"([^"]+)"\s*,\s*(true|false)\s*,\s*\{')
    for match in pattern.finditer(stripped):
        key, category, required_raw = match.group(1), match.group(2), match.group(3)
        open_idx = stripped.index("{", match.end() - 1)
        close_idx = find_matching_brace(stripped, open_idx)
        if close_idx == -1:
            raise ValueError(f"unbalanced add() block for catalog key {key}")
        extra = parse_luau_fields(stripped[open_idx + 1 : close_idx])
        virtual = extra.get("virtual") is True
        asset_id = extra.get("assetId")
        if not isinstance(asset_id, int):
            asset_id = None
        mesh_id = extra.get("meshId")
        if not isinstance(mesh_id, int):
            mesh_id = None
        source_asset_id = extra.get("sourceAssetId")
        if not isinstance(source_asset_id, int):
            source_asset_id = None
        cat = categories.get(category, {})
        root_path = cat.get("rootPath", "ReplicatedStorage")
        explicit_template = extra.get("templatePath")
        if virtual:
            template_path = None
        elif isinstance(explicit_template, str) and explicit_template:
            template_path = explicit_template
        else:
            template_path = f"{root_path}.{key}"
        status = extra.get("status")
        if not isinstance(status, str) or not status:
            if virtual:
                status = "runtime_composed"
            elif category == "Existing":
                status = "existing"
            elif asset_id is not None:
                status = "uploaded"
            else:
                status = "pending_upload"
        entries.append(
            {
                "key": key,
                "category": category,
                "category_label": CATEGORY_LABELS.get(category, category),
                "required": required_raw == "true",
                "virtual": virtual,
                "source_file": CATALOG_REL,
                "template_path": template_path,
                "asset_id": asset_id,
                "mesh_id": mesh_id,
                "source_asset_id": source_asset_id,
                "status": status,
                "display_name": extra.get("displayName") or key,
                "note": extra.get("note") if isinstance(extra.get("note"), str) else "",
                "source_note": extra.get("source") if isinstance(extra.get("source"), str) else "",
            }
        )
    entries.sort(key=lambda e: e["key"])
    return entries


def parse_catalog_aliases(text: str) -> dict:
    stripped = strip_luau_comments(text)
    match = re.search(r"EnvironmentAssetCatalog\.Aliases\s*=\s*\{", stripped)
    if not match:
        return {}
    open_idx = stripped.index("{", match.start())
    close_idx = find_matching_brace(stripped, open_idx)
    if close_idx == -1:
        return {}
    body = stripped[open_idx + 1 : close_idx]
    return {m.group(1): m.group(2) for m in re.finditer(r'(\w+)\s*=\s*"([^"]+)"', body)}


def parse_rock_formations(text: str) -> list[dict]:
    """Parse StormRockFormationCatalog.Formations into [{key, kind, visual_key, ...}]."""
    stripped = strip_luau_comments(text)
    match = re.search(r"StormRockFormationCatalog\.Formations\s*=\s*\{", stripped)
    if not match:
        return []
    open_idx = stripped.index("{", match.start())
    close_idx = find_matching_brace(stripped, open_idx)
    if close_idx == -1:
        return []
    body = stripped[open_idx + 1 : close_idx]
    formations: list[dict] = []
    i = 0
    while i < len(body):
        if body[i] == "{":
            end = find_matching_brace(body, i)
            if end == -1:
                break
            fields = parse_luau_fields(body[i + 1 : end])
            if isinstance(fields.get("Key"), str):
                formations.append(
                    {
                        "key": fields["Key"],
                        "kind": fields.get("Kind", ""),
                        "visual_key": fields.get("VisualAssetKey", ""),
                        "x": fields.get("X"),
                        "z": fields.get("Z"),
                    }
                )
            i = end + 1
        else:
            i += 1
    return formations


def parse_underwater_root(module_text: str) -> str:
    match = re.search(r'UnderwaterAssetManifest\.TemplateRoot\s*=\s*"([^"]+)"', module_text)
    return match.group(1) if match else "ReplicatedStorage.TempestTideAssets.Underwater"


# ---------------------------------------------------------------------------
# Manifest / ledger loading
# ---------------------------------------------------------------------------


def load_json(path: Path) -> dict:
    return json.loads(path.read_text(encoding="utf-8"))


def collect_ledger_ids(node, path: str = "", out: list | None = None) -> list[tuple[int, str]]:
    """Collect (assetId, json_path) pairs from a ledger JSON document."""
    if out is None:
        out = []
    if isinstance(node, dict):
        for key, value in node.items():
            if key in NON_ASSET_KEYS:
                continue
            child = f"{path}.{key}" if path else key
            if isinstance(value, int) and not isinstance(value, bool) and value >= MIN_ASSET_ID:
                out.append((value, child))
            else:
                collect_ledger_ids(value, child, out)
    elif isinstance(node, list):
        for idx, value in enumerate(node):
            child = f"{path}[{idx}]"
            if isinstance(value, int) and not isinstance(value, bool) and value >= MIN_ASSET_ID:
                out.append((value, child))
            else:
                collect_ledger_ids(value, child, out)
    return out


def load_ledgers(root: Path) -> dict:
    ledger_dir = root / LEDGER_DIR_REL
    files: list[dict] = []
    all_locations: dict[int, list[tuple[str, str]]] = {}
    for path in sorted(ledger_dir.glob("*.json"), key=lambda p: p.name):
        data = load_json(path)
        pairs = collect_ledger_ids(data)
        rel = f"{LEDGER_DIR_REL}/{path.name}"
        for asset_id, json_path in pairs:
            all_locations.setdefault(asset_id, []).append((rel, json_path))
        files.append({"file": rel, "ids": pairs})
    return {"files": files, "locations": all_locations}


# ---------------------------------------------------------------------------
# Validation helpers (pure; exercised directly by tests)
# ---------------------------------------------------------------------------


def find_duplicate_id_collisions(entries: list[dict]) -> list[dict]:
    """Return groups of distinct keys sharing one assetId without a shared-source marker.

    A key that explicitly declares sourceAssetId == assetId (a live template
    derived from an uploaded source model) is an intentional shared reference,
    not a collision.
    """
    by_id: dict[int, list[dict]] = {}
    for entry in entries:
        asset_id = entry.get("asset_id")
        if isinstance(asset_id, int):
            by_id.setdefault(asset_id, []).append(entry)
    collisions: list[dict] = []
    for asset_id, group in sorted(by_id.items()):
        if len(group) < 2:
            continue
        keys = sorted({e["key"] for e in group})
        if len(keys) < 2:
            continue
        shared_reference = any(
            e.get("source_asset_id") == asset_id for e in group
        )
        collisions.append(
            {
                "asset_id": asset_id,
                "keys": keys,
                "shared_reference": shared_reference,
                "unexpected": not shared_reference,
            }
        )
    return collisions


def find_required_gaps(entries: list[dict]) -> list[dict]:
    """Required, non-virtual entries with no uploaded asset ID."""
    gaps = []
    for entry in sorted(entries, key=lambda e: e["key"]):
        if not entry.get("required") or entry.get("virtual"):
            continue
        if entry.get("asset_id") is None:
            gaps.append(
                {
                    "key": entry["key"],
                    "category": entry.get("category", ""),
                    "category_label": entry.get("category_label", ""),
                    "template_path": entry.get("template_path"),
                    "source_file": entry.get("source_file", ""),
                    "reason": "required asset has no uploaded asset ID / template",
                }
            )
    return gaps


def classify_catalog_tier(entry: dict) -> str:
    """required / recommended / optional.

    recommended = non-required catalog key already backed by a real uploaded
    asset ID (existing template) or an authored local source file.
    """
    if entry.get("required"):
        return "required"
    if entry.get("virtual"):
        return "optional"
    if entry.get("asset_id") is not None or entry.get("local_source_present"):
        return "recommended"
    return "optional"


# ---------------------------------------------------------------------------
# Audit
# ---------------------------------------------------------------------------


def rel_exists(root: Path, rel: str) -> bool:
    if not isinstance(rel, str) or not rel:
        return False
    return (root / rel).is_file()


def audit_repo(root: Path = ROOT) -> dict:
    root = Path(root).resolve()
    paths = {
        "catalog": root / CATALOG_REL,
        "rock_catalog": root / ROCK_CATALOG_REL,
        "underwater_manifest": root / UNDERWATER_MANIFEST_REL,
        "underwater_upload": root / UNDERWATER_UPLOAD_REL,
        "shipprops_manifest": root / SHIPPROPS_MANIFEST_REL,
    }
    missing_sources = [str(p.relative_to(root)).replace("\\", "/") for p in paths.values() if not p.is_file()]
    if missing_sources:
        raise FileNotFoundError("missing audit source(s): " + ", ".join(missing_sources))

    catalog_text = paths["catalog"].read_text(encoding="utf-8")
    rock_text = paths["rock_catalog"].read_text(encoding="utf-8")
    underwater_root = (
        parse_underwater_root((root / UNDERWATER_MODULE_REL).read_text(encoding="utf-8"))
        if (root / UNDERWATER_MODULE_REL).is_file()
        else "ReplicatedStorage.TempestTideAssets.Underwater"
    )

    catalog_entries = parse_catalog_entries(catalog_text)
    aliases = parse_catalog_aliases(catalog_text)
    formations = parse_rock_formations(rock_text)

    underwater_manifest = load_json(paths["underwater_manifest"])
    underwater_upload = load_json(paths["underwater_upload"])
    shipprops_manifest = load_json(paths["shipprops_manifest"])
    ledgers = load_ledgers(root)

    warnings: list[str] = []
    missing_local_files: list[dict] = []
    local_files_checked = 0

    def check_local(entry_key: str, source_file: str, rel_path: str, kind: str) -> None:
        nonlocal local_files_checked
        local_files_checked += 1
        if not rel_exists(root, rel_path):
            missing_local_files.append(
                {"key": entry_key, "kind": kind, "file": rel_path, "source": source_file}
            )

    # ---- Ship props manifest -------------------------------------------------
    shipprops_by_key: dict[str, dict] = {}
    for key in sorted(shipprops_manifest.get("models", {}).keys()):
        model = shipprops_manifest["models"][key]
        shipprops_by_key[key] = model
        for field, kind in (("outputGlb", "glb"), ("preview", "preview")):
            rel = model.get(field)
            if isinstance(rel, str) and rel:
                check_local(key, SHIPPROPS_MANIFEST_REL, rel, kind)
            elif field == "outputGlb":
                missing_local_files.append(
                    {"key": key, "kind": kind, "file": "(not declared)", "source": SHIPPROPS_MANIFEST_REL}
                )

    # ---- Catalog entries -----------------------------------------------------
    catalog_ids = {e["key"]: e["asset_id"] for e in catalog_entries if e["asset_id"] is not None}
    catalog_keys = {e["key"] for e in catalog_entries}

    # Verify rock formation visual keys resolve to catalog SeaStack keys.
    formation_visual_keys = sorted({f["visual_key"] for f in formations if f["visual_key"]})
    unknown_visual_keys = [k for k in formation_visual_keys if k not in catalog_keys]
    if unknown_visual_keys:
        warnings.append("StormRockFormationCatalog visual keys missing from EnvironmentAssetCatalog: " + ", ".join(unknown_visual_keys))

    catalog_rows: list[dict] = []
    for entry in catalog_entries:
        row = dict(entry)
        ship = shipprops_by_key.get(entry["key"])
        local_files: list[str] = []
        if ship is not None:
            row["source_file"] = f"{CATALOG_REL}; {SHIPPROPS_MANIFEST_REL}"
            for field in ("outputGlb", "preview"):
                rel = ship.get(field)
                if isinstance(rel, str) and rel:
                    local_files.append(rel)
            row["local_source_present"] = bool(ship.get("outputGlb") and rel_exists(root, ship["outputGlb"]))
            model_asset_id = ship.get("modelAssetId")
            if entry["asset_id"] is not None and model_asset_id != entry["asset_id"]:
                warnings.append(
                    f"{entry['key']}: catalog assetId {entry['asset_id']} != shipprops manifest modelAssetId {model_asset_id}"
                )
            if entry["mesh_id"] is not None and ship.get("meshId") != entry["mesh_id"]:
                warnings.append(
                    f"{entry['key']}: catalog meshId {entry['mesh_id']} != shipprops manifest meshId {ship.get('meshId')}"
                )
            map_ids = ship.get("importerMapIds") or {}
            color_map = map_ids.get("color") if isinstance(map_ids, dict) else None
            tris = ship.get("triangles")
            row["texture_note"] = (
                f"Model asset {model_asset_id}; mesh {ship.get('meshId')}; SurfaceAppearance ColorMap={color_map}; "
                f"triangles={tris}; preview={'present' if rel_exists(root, ship.get('preview', '')) else 'missing'}"
            )
            row["lod_note"] = "single processed GLB (no LOD variants declared)"
            if not isinstance(row.get("template_path"), str) or not row["template_path"]:
                row["template_path"] = ship.get("templatePath")
            if ship.get("uploadStatus") == "published" and entry["asset_id"] is None:
                warnings.append(f"{entry['key']}: shipprops manifest published but catalog assetId is null")
        else:
            row["local_source_present"] = False
            if entry["virtual"]:
                row["texture_note"] = "n/a (virtual runtime composition)"
                row["lod_note"] = "n/a"
            elif entry["category"] == "Existing":
                row["texture_note"] = "existing Studio template; no local manifest texture metadata"
                row["lod_note"] = "single runtime template"
            else:
                row["texture_note"] = "catalog-only (no authored local source yet)"
                row["lod_note"] = "not authored"
        row["local_files"] = sorted(local_files)
        row["tier"] = classify_catalog_tier(row)
        if entry["virtual"]:
            row["status"] = "virtual (runtime_composed)"
        elif entry["asset_id"] is not None:
            row["status"] = "uploaded (existing)" if entry["category"] == "Existing" else "uploaded"
        else:
            row["status"] = "pending_upload (missing template)"
        row["ledger_match"] = (
            sorted(
                {
                    rel_file
                    for rel_file, _ in ledgers["locations"].get(entry["asset_id"], [])
                }
            )
            if entry["asset_id"] is not None
            else []
        )
        if entry["asset_id"] is not None and not row["ledger_match"]:
            warnings.append(f"{entry['key']}: assetId {entry['asset_id']} not found in {LEDGER_DIR_REL}/*.json")
        if ship is not None and entry["asset_id"] is not None:
            color_map = (ship.get("importerMapIds") or {}).get("color")
            if isinstance(color_map, int) and not ledgers["locations"].get(color_map):
                warnings.append(f"{entry['key']}: shipprops ColorMap {color_map} not found in {LEDGER_DIR_REL}/*.json")
        catalog_rows.append(row)

    # ---- Underwater manifest -------------------------------------------------
    underwater_items = {
        item["logicalKey"]: item for item in underwater_upload.get("items", []) if isinstance(item, dict)
    }
    manifest_assets = underwater_manifest.get("assets", {})
    unknown_upload_keys = sorted(set(underwater_items) - set(manifest_assets))
    if unknown_upload_keys:
        warnings.append(
            "custom_marine_upload_manifest keys missing from asset_manifest: " + ", ".join(unknown_upload_keys)
        )

    underwater_rows: list[dict] = []
    for key in sorted(manifest_assets.keys()):
        entry = manifest_assets[key]
        custom = underwater_items.get(key)
        base_dir = UNDERWATER_ROOT_REL
        entry_file = f"{base_dir}/{entry.get('file', '')}"
        if not rel_exists(root, entry_file):
            missing_local_files.append(
                {"key": key, "kind": "glb", "file": entry_file, "source": UNDERWATER_MANIFEST_REL}
            )
        local_files_checked += 1

        lod_map = entry.get("lods") or {}
        lod_files = sorted({v for v in lod_map.values() if isinstance(v, str)})
        for lod_file in lod_files:
            local_files_checked += 1
            rel = f"{base_dir}/{lod_file}"
            if not rel_exists(root, rel):
                missing_local_files.append(
                    {"key": key, "kind": "lod", "file": rel, "source": UNDERWATER_MANIFEST_REL}
                )

        texture_paths: list[str] = []
        tex_maps = entry.get("textures") or {}
        for map_name in sorted(tex_maps):
            paths = tex_maps[map_name]
            if isinstance(paths, str):
                paths = [paths]
            for rel_tex in paths or []:
                if not isinstance(rel_tex, str):
                    continue
                texture_paths.append(rel_tex)
                local_files_checked += 1
                rel = f"{base_dir}/{rel_tex}"
                if not rel_exists(root, rel):
                    missing_local_files.append(
                        {"key": key, "kind": "texture", "file": rel, "source": UNDERWATER_MANIFEST_REL}
                    )
        if custom is not None:
            custom_tex = custom.get("textures") or {}
            for map_name in sorted(custom_tex):
                rel_tex = custom_tex[map_name]
                if isinstance(rel_tex, str):
                    texture_paths.append(rel_tex)
            for lod_file in custom.get("manifestLods") or []:
                if isinstance(lod_file, str):
                    loc = f"{base_dir}/{lod_file}"
                    # manifestLods usually repeat lods; only check if not already checked
                    if f"{base_dir}/{lod_file}" not in lod_files and loc:
                        local_files_checked += 1
                        if not rel_exists(root, loc):
                            missing_local_files.append(
                                {
                                    "key": key,
                                    "kind": "lod",
                                    "file": loc,
                                    "source": UNDERWATER_UPLOAD_REL,
                                }
                            )

        asset_id = entry.get("assetId")
        if not isinstance(asset_id, int):
            asset_id = None
        custom_asset_id = custom.get("assetId") if custom is not None else None
        if isinstance(custom_asset_id, int):
            if asset_id is not None and custom_asset_id != asset_id:
                warnings.append(
                    f"{key}: asset_manifest assetId {asset_id} != custom upload manifest assetId {custom_asset_id}"
                )
            if asset_id is None:
                warnings.append(
                    f"{key}: custom upload manifest has assetId {custom_asset_id} but asset_manifest is null"
                )
        status = "uploaded" if asset_id is not None else "pending_upload"
        if custom is not None:
            custom_status = custom.get("uploadStatus")
            if custom_status == "uploaded" and asset_id is None:
                warnings.append(f"{key}: custom upload manifest status uploaded but asset_manifest assetId is null")
            if custom_status == "pending" and asset_id is not None:
                warnings.append(f"{key}: custom upload manifest status pending but asset_manifest has assetId")

        tex_names = ", ".join(sorted(tex_maps.keys())) if tex_maps else "none"
        if custom is not None:
            custom_maps = ", ".join(sorted((custom.get("textures") or {}).keys()))
            tex_note = f"textures: {tex_names}" + (f"; custom maps: {custom_maps}" if custom_maps else "")
            tex_note += f"; embedded={entry.get('texturesEmbedded')}"
        else:
            tex_note = f"textures: {tex_names}"

        lod_keys = sorted(lod_map.keys(), key=lambda x: int(x) if str(x).isdigit() else str(x))
        lod_note = f"LODs: {', '.join(lod_keys)}" if len(lod_keys) > 1 else ("LOD0 only" if lod_keys else "no LOD map")
        lod_parts = []
        if entry.get("lod1File"):
            lod_parts.append(f"lod1={entry['lod1File']}")
        if entry.get("lod2File"):
            lod_parts.append(f"lod2={entry['lod2File']}")
        if lod_parts:
            lod_note += "; " + "; ".join(lod_parts)
        if entry.get("baseKey"):
            lod_note += f"; variant of {entry['baseKey']}"
        if custom is not None and custom.get("manifestLods"):
            lod_note += f"; manifest LOD files={len(custom['manifestLods'])}"

        underwater_rows.append(
            {
                "key": key,
                "category": f"underwater:{entry.get('category', 'unknown')}",
                "category_raw": entry.get("category", ""),
                "tier": "optional",
                "required": False,
                "virtual": False,
                "lod": entry.get("lod"),
                "base_key": entry.get("baseKey"),
                "logical": entry.get("lod") == 0 and entry.get("baseKey") is None,
                "source_file": UNDERWATER_MANIFEST_REL
                + (f"; {UNDERWATER_UPLOAD_REL}" if custom is not None else ""),
                "template_path": f"{underwater_root}.{key}",
                "asset_id": asset_id,
                "mesh_id": entry.get("meshId") if isinstance(entry.get("meshId"), int) else None,
                "status": status,
                "texture_note": tex_note,
                "lod_note": lod_note,
                "local_files": sorted({f"{base_dir}/{entry.get('file', '')}"} | {f"{base_dir}/{f}" for f in lod_files}),
                "ledger_match": sorted({rel for rel, _ in ledgers["locations"].get(asset_id, [])}) if asset_id is not None else [],
            }
        )
        if asset_id is not None and not underwater_rows[-1]["ledger_match"]:
            warnings.append(f"{key}: assetId {asset_id} not found in {LEDGER_DIR_REL}/*.json")

    # ---- Duplicate ID checks -------------------------------------------------
    catalog_collisions = find_duplicate_id_collisions(catalog_rows)
    underwater_collisions = find_duplicate_id_collisions(underwater_rows)

    # Ship props manifest model IDs / mesh IDs across distinct models
    ship_id_groups: dict[int, list[str]] = {}
    ship_mesh_groups: dict[int, list[str]] = {}
    for key, model in sorted(shipprops_by_key.items()):
        if isinstance(model.get("modelAssetId"), int):
            ship_id_groups.setdefault(model["modelAssetId"], []).append(key)
        if isinstance(model.get("meshId"), int):
            ship_mesh_groups.setdefault(model["meshId"], []).append(key)
    shipprops_model_collisions = [
        {"asset_id": aid, "keys": sorted(keys)} for aid, keys in sorted(ship_id_groups.items()) if len(keys) > 1
    ]
    shipprops_mesh_collisions = [
        {"mesh_id": mid, "keys": sorted(keys)} for mid, keys in sorted(ship_mesh_groups.items()) if len(keys) > 1
    ]

    unexpected_collisions: list[dict] = []
    for col in catalog_collisions:
        if col["unexpected"]:
            unexpected_collisions.append({"scope": "EnvironmentAssetCatalog", **col})
    for col in underwater_collisions:
        if col["unexpected"]:
            unexpected_collisions.append({"scope": "underwater asset_manifest", **col})
    for col in shipprops_model_collisions:
        unexpected_collisions.append({"scope": "shipprops manifest modelAssetId", **col, "unexpected": True})
    for col in shipprops_mesh_collisions:
        unexpected_collisions.append({"scope": "shipprops manifest meshId", **col, "unexpected": True})

    shared_references = [
        {"scope": "EnvironmentAssetCatalog", **col}
        for col in catalog_collisions
        if not col["unexpected"]
    ] + [
        {"scope": "underwater asset_manifest", **col}
        for col in underwater_collisions
        if not col["unexpected"]
    ]

    # Ledger reuse reporting (mirrors/references are informational, not conflicts)
    ledger_distinct_ids = len(ledgers["locations"])
    ledger_mirrored_ids = sorted(
        aid for aid, locs in ledgers["locations"].items() if len({f for f, _ in locs}) > 1
    )
    ledger_repeated_within_file = sorted(
        aid
        for aid, locs in ledgers["locations"].items()
        if len(locs) > 1 and len(locs) == len([1 for f, _ in locs if f == locs[0][0]])
    )

    # ---- Required gaps -------------------------------------------------------
    required_gaps = find_required_gaps(catalog_rows)
    catalog_by_key = {row["key"]: row for row in catalog_rows}
    gaps_detail = []
    for gap in required_gaps:
        row = catalog_by_key[gap["key"]]
        gaps_detail.append({**gap, "display_name": row.get("display_name"), "status": row["status"]})

    # ---- Totals --------------------------------------------------------------
    catalog_total = len(catalog_rows)
    required_total = sum(1 for r in catalog_rows if r["tier"] == "required")
    recommended_total = sum(1 for r in catalog_rows if r["tier"] == "recommended")
    optional_total = sum(1 for r in catalog_rows if r["tier"] == "optional")
    virtual_keys = sorted(r["key"] for r in catalog_rows if r["virtual"])

    category_totals: list[dict] = []
    for category in ("Surface", "Wrecks", "Wildlife", "SeaStacks", "ShipProps", "Monsters", "Existing"):
        rows = [r for r in catalog_rows if r["category"] == category]
        if not rows and category not in ("Surface", "Wrecks", "Wildlife", "SeaStacks", "ShipProps", "Monsters", "Existing"):
            continue
        category_totals.append(
            {
                "category": category,
                "label": CATEGORY_LABELS.get(category, category),
                "total": len(rows),
                "required": sum(1 for r in rows if r["tier"] == "required"),
                "recommended": sum(1 for r in rows if r["tier"] == "recommended"),
                "optional": sum(1 for r in rows if r["tier"] == "optional"),
                "virtual": sum(1 for r in rows if r["virtual"]),
                "ready": sum(1 for r in rows if r["asset_id"] is not None or r["virtual"]),
                "missing": sum(1 for r in rows if r["asset_id"] is None and not r["virtual"]),
            }
        )

    underwater_total = len(underwater_rows)
    underwater_logical = sum(1 for r in underwater_rows if r["logical"])
    underwater_variants = underwater_total - underwater_logical
    underwater_uploaded = sum(1 for r in underwater_rows if r["asset_id"] is not None)
    underwater_pending = underwater_total - underwater_uploaded
    shipprops_total = len(shipprops_by_key)
    shipprops_published = sum(1 for m in shipprops_by_key.values() if m.get("uploadStatus") == "published")
    shipprops_keys_in_catalog = sum(1 for key in shipprops_by_key if key in catalog_keys)

    ship_required = sum(
        1 for key in shipprops_by_key if catalog_by_key.get(key, {}).get("tier") == "required"
    )
    ship_recommended = sum(
        1 for key in shipprops_by_key
        if catalog_by_key.get(key) is not None and catalog_by_key[key].get("tier") == "recommended"
    )
    ship_optional = max(0, shipprops_total - ship_required - ship_recommended)

    rock_counts = {
        "total": len(formations),
        "island": sum(1 for f in formations if f.get("kind") == "Island"),
        "outcrop": sum(1 for f in formations if f.get("kind") == "Outcrop"),
        "visual_keys": formation_visual_keys,
    }

    duplicate_pass = len(unexpected_collisions) == 0
    local_pass = len(missing_local_files) == 0

    data = {
        "root": str(root),
        "catalog_rows": catalog_rows,
        "underwater_rows": underwater_rows,
        "underwater_root": underwater_root,
        "shipprops": shipprops_by_key,
        "shipprops_rows": [
            {
                "key": key,
                "model": shipprops_by_key[key],
                "catalog_row": catalog_by_key.get(key),
                "exists": rel_exists(root, shipprops_by_key[key].get("outputGlb", "")),
            }
            for key in sorted(shipprops_by_key)
        ],
        "aliases": aliases,
        "formations": formations,
        "rock_counts": rock_counts,
        "ledger_files": [f["file"] for f in ledgers["files"]],
        "ledger_file_count": len(ledgers["files"]),
        "ledger_distinct_ids": ledger_distinct_ids,
        "ledger_mirrored_ids_count": len(ledger_mirrored_ids),
        "ledger_repeated_within_file_count": len(ledger_repeated_within_file),
        "catalog_collisions": catalog_collisions,
        "underwater_collisions": underwater_collisions,
        "shipprops_model_collisions": shipprops_model_collisions,
        "shipprops_mesh_collisions": shipprops_mesh_collisions,
        "shared_references": shared_references,
        "unexpected_collisions": unexpected_collisions,
        "duplicate_pass": duplicate_pass,
        "missing_local_files": sorted(missing_local_files, key=lambda x: (x["key"], x["kind"], x["file"])),
        "local_files_checked": local_files_checked,
        "local_pass": local_pass,
        "warnings": sorted(set(warnings)),
        "required_gaps": gaps_detail,
        "virtual_keys": virtual_keys,
        "totals": {
            "catalog_total": catalog_total,
            "required": required_total,
            "recommended": recommended_total,
            "optional": optional_total,
            "virtual": len(virtual_keys),
            "underwater_total": underwater_total,
            "underwater_logical": underwater_logical,
            "underwater_variants": underwater_variants,
            "underwater_uploaded": underwater_uploaded,
            "underwater_pending": underwater_pending,
            "shipprops_total": shipprops_total,
            "shipprops_published": shipprops_published,
            "shipprops_catalog_keys": shipprops_keys_in_catalog,
            "shipprops_required": ship_required,
            "shipprops_recommended": ship_recommended,
            "shipprops_optional": ship_optional,
            "monster": next((c["total"] for c in category_totals if c["category"] == "Monsters"), 0),
            "surface_events": next((c["total"] for c in category_totals if c["category"] == "Surface"), 0),
            "wrecks": next((c["total"] for c in category_totals if c["category"] == "Wrecks"), 0),
            "wildlife": next((c["total"] for c in category_totals if c["category"] == "Wildlife"), 0),
            "sea_stacks": next((c["total"] for c in category_totals if c["category"] == "SeaStacks"), 0),
            "existing": next((c["total"] for c in category_totals if c["category"] == "Existing"), 0),
        },
        "category_totals": category_totals,
        "rock_formations": formations,
    }
    return data


# ---------------------------------------------------------------------------
# Report rendering
# ---------------------------------------------------------------------------


def md_cell(value) -> str:
    if value is None:
        return "—"
    if isinstance(value, bool):
        return "yes" if value else "no"
    if isinstance(value, (list, tuple)):
        text = ", ".join(str(v) for v in value)
    else:
        text = str(value)
    text = text.replace("|", "\\|").replace("\n", " ").strip()
    return text if text else "—"


def asset_id_cell(asset_id) -> str:
    return str(asset_id) if isinstance(asset_id, int) else "—"


def render_report(data: dict) -> str:
    t = data["totals"]
    rock = data["rock_counts"]
    lines: list[str] = []

    def add(line: str = "") -> None:
        lines.append(line)

    add("# ASSET READINESS REPORT")
    add()
    add("> Generated by `tools/audit_assets.py` from repository source manifests and asset-ID ledgers.")
    add("> Do not hand-edit; rerun `python tools/audit_assets.py` (or `python tools/audit_assets.py --check`).")
    add("> No asset IDs are invented: every ID below is copied from a parsed source file, otherwise shown as `—` (pending).")
    add()
    add("## Summary")
    add()
    add(f"- **EnvironmentAssetCatalog:** {t['catalog_total']} logical keys — {t['required']} required, {t['recommended']} recommended, {t['optional']} optional ({t['virtual']} virtual exception).")
    add(f"- **Required gaps:** {len(data['required_gaps'])} required keys without an uploaded asset ID/template: "
        + (", ".join(f"`{g['key']}`" for g in data["required_gaps"]) if data["required_gaps"] else "none") + ".")
    add(f"- **Underwater manifest:** {t['underwater_total']} entries ({t['underwater_logical']} logical + {t['underwater_variants']} LOD variants), "
        f"{t['underwater_uploaded']} uploaded, {t['underwater_pending']} pending.")
    add(f"- **Ship props manifest:** {t['shipprops_total']} models, {t['shipprops_published']} published; "
        f"{t['shipprops_catalog_keys']} of {t['shipprops_total']} also registered in EnvironmentAssetCatalog.")
    add(f"- **Asset-ID ledgers:** {data['ledger_file_count']} files in `{LEDGER_DIR_REL}/`, {data['ledger_distinct_ids']} distinct ID values; "
        f"{data['ledger_mirrored_ids_count']} IDs mirrored across ledgers, {data['ledger_repeated_within_file_count']} repeated within one ledger (informational).")
    add(f"- **StormRockFormationCatalog:** {rock['total']} formations parsed ({rock['island']} island + {rock['outcrop']} outcrops); "
        f"{len(rock['visual_keys'])} distinct SeaStack visual keys: {', '.join(f'`{k}`' for k in rock['visual_keys']) or '—'}.")
    add(f"- **Local file checks:** {'PASS' if data['local_pass'] else 'FAIL'} — {data['local_files_checked']} referenced files checked, "
        f"{len(data['missing_local_files'])} missing.")
    add(f"- **Duplicate ID checks:** {'PASS' if data['duplicate_pass'] else 'FAIL'} — {len(data['unexpected_collisions'])} unexpected collisions, "
        f"{len(data['shared_references'])} intentional shared references.")
    add(f"- **Cross-check warnings:** {len(data['warnings'])}"
        + ("." if not data["warnings"] else " (see Cross-check warnings)."))
    add()
    add("## Totals")
    add()
    add("| Metric | Total | Required | Recommended | Optional | Ready | Missing | Notes |")
    add("|---|---:|---:|---:|---:|---:|---:|---|")
    add(f"| EnvironmentAssetCatalog (all keys) | {t['catalog_total']} | {t['required']} | {t['recommended']} | {t['optional']} | "
        f"{sum(c['ready'] for c in data['category_totals'])} | {sum(c['missing'] for c in data['category_totals'])} | {t['virtual']} virtual |")
    for cat in data["category_totals"]:
        add(f"| {cat['label']} (`{cat['category']}`) | {cat['total']} | {cat['required']} | {cat['recommended']} | {cat['optional']} | "
            f"{cat['ready']} | {cat['missing']} | {cat['virtual']} virtual |")
    add(f"| Underwater manifest entries | {t['underwater_total']} | 0 | 0 | {t['underwater_total']} | {t['underwater_uploaded']} | {t['underwater_pending']} | "
        f"{t['underwater_logical']} logical + {t['underwater_variants']} LOD variants |")
    add(f"| Ship props manifest models | {t['shipprops_total']} | {t['shipprops_required']} | {t['shipprops_recommended']} | {t['shipprops_optional']} | "
        f"{t['shipprops_published']} | {t['shipprops_total'] - t['shipprops_published']} | "
        f"supplied models: {t['shipprops_required']} required ShipProps keys, "
        f"{t['shipprops_recommended']} recommended (Ship_Cannon_A, existing Ship_Hull_A) |")
    add()
    add("Tier rules: `required` is the catalog's explicit `required=true` flag. `recommended` is a non-required catalog key that is already backed by a real uploaded asset ID or an authored local source file. "
        "`optional` is every remaining catalog key (including the virtual exception). Underwater manifest keys are all non-required optional content and are counted separately.")
    add()
    add("## FISH_SHOAL virtual exception")
    add()
    fish_key = "FishShoal_A"
    fish_row = next((r for r in data["catalog_rows"] if r["key"] == fish_key), None)
    fish_aliases = sorted(a for a, target in data["aliases"].items() if target == fish_key)
    add("- **Key:** `FishShoal_A` (aliases: " + (", ".join(f"`{a}`" for a in fish_aliases) or "none") + ")")
    if fish_row is not None:
        add(f"- **Category:** {fish_row['category_label']} (`{fish_row['category']}`); **Required:** {'yes' if fish_row['required'] else 'no'}; **Virtual:** yes")
        add(f"- **Source:** `{fish_row['source_file']}` declares `virtual = true`; status `{fish_row['status']}`.")
        add(f"- **Template path:** — (no authored template; runtime composes the surface shoal event from fish assets)")
        add(f"- **Asset ID:** {asset_id_cell(fish_row['asset_id'])} (not applicable; no upload required)")
        add(f"- **Note:** {fish_row['note']}")
    add("- **Exception handling:** `FishShoal_A` is excluded from required gaps, missing-template counts, duplicate-ID checks and local-file checks. It is counted as 1 virtual in the totals above.")
    add()
    add("## Required gaps (missing required templates)")
    add()
    if data["required_gaps"]:
        add("| Key | Display name | Category | Template path | Source file | Status | Reason |")
        add("|---|---|---|---|---|---|---|")
        for gap in data["required_gaps"]:
            add(f"| `{gap['key']}` | {md_cell(gap.get('display_name'))} | {md_cell(gap.get('category_label'))} | "
                f"`{md_cell(gap.get('template_path'))}` | `{md_cell(gap.get('source_file'))}` | {md_cell(gap.get('status'))} | {md_cell(gap.get('reason'))} |")
    else:
        add("None — every `required=true` catalog key has a real uploaded asset ID.")
    add()
    add("## Local file checks")
    add()
    add(f"- Referenced local files checked: **{data['local_files_checked']}**")
    add(f"- Missing local files: **{len(data['missing_local_files'])}**")
    add(f"- Result: **{'PASS' if data['local_pass'] else 'FAIL'}**")
    add()
    if data["missing_local_files"]:
        add("| Key | Kind | Missing file | Declared in |")
        add("|---|---|---|---|")
        for item in data["missing_local_files"]:
            add(f"| `{item['key']}` | {item['kind']} | `{item['file']}` | `{item['source']}` |")
    else:
        add("All GLBs, LOD files, texture maps, ship prop GLBs and previews referenced by the parsed manifests exist on disk.")
    add()
    add("## Duplicate ID checks")
    add()
    add(f"- Result: **{'PASS' if data['duplicate_pass'] else 'FAIL'}**")
    add(f"- Unexpected collisions: **{len(data['unexpected_collisions'])}**")
    add(f"- Intentional shared references: **{len(data['shared_references'])}**")
    add("- Scope: distinct keys sharing one `assetId` in EnvironmentAssetCatalog, the underwater `asset_manifest.json`, and `modelAssetId`/`meshId` in `assets/models/shipprops/manifest.json`. "
        "A shared reference is a key that explicitly declares `sourceAssetId == assetId` (existing template derived from one uploaded source model).")
    add()
    if data["unexpected_collisions"]:
        add("| Scope | Asset ID | Keys |")
        add("|---|---:|---|")
        for col in data["unexpected_collisions"]:
            add(f"| {md_cell(col['scope'])} | {col.get('asset_id', col.get('mesh_id'))} | {', '.join(f'`{k}`' for k in col['keys'])} |")
    if data["shared_references"]:
        add()
        add("Intentional shared references (not collisions):")
        add()
        add("| Scope | Asset ID | Keys |")
        add("|---|---:|---|")
        for col in data["shared_references"]:
            add(f"| {md_cell(col['scope'])} | {col['asset_id']} | {', '.join(f'`{k}`' for k in col['keys'])} |")
    add()
    add("Ledger note: `records/asset_ids/*.json` intentionally mirror IDs across append-only upload records and reuse maps across variants; "
        f"{data['ledger_mirrored_ids_count']} IDs appear in more than one ledger and {data['ledger_repeated_within_file_count']} repeat within one ledger. "
        "These mirrors are informational and are not key-level collisions.")
    add()
    add("## Cross-check warnings")
    add()
    if data["warnings"]:
        for warning in data["warnings"]:
            add(f"- {warning}")
    else:
        add("None — catalog, ship props manifest, underwater manifest, custom upload manifest and asset-ID ledgers agree.")
    add()
    add("## Storm rock formations (StormRockFormationCatalog)")
    add()
    add(f"Parsed **{rock['total']}** formations: {rock['island']} island, {rock['outcrop']} outcrop. Visual keys resolve against EnvironmentAssetCatalog: "
        f"**{'PASS' if all(f['visual_key'] in {r['key'] for r in data['catalog_rows']} for f in data['rock_formations'] if f['visual_key']) else 'FAIL'}**.")
    add()
    add("| Formation | Kind | X | Z | Visual asset key | Catalog status |")
    add("|---|---|---:|---:|---|---|")
    catalog_by_key = {r["key"]: r for r in data["catalog_rows"]}
    for f in data["rock_formations"]:
        row = catalog_by_key.get(f["visual_key"])
        status = row["status"] if row else "UNKNOWN KEY"
        x = "—" if f.get("x") is None else f["x"]
        z = "—" if f.get("z") is None else f["z"]
        add(f"| `{f['key']}` | {f['kind']} | {x} | {z} | `{f['visual_key']}` | {status} |")
    add()
    add(f"## EnvironmentAssetCatalog keys ({len(data['catalog_rows'])} logical keys)")
    add()
    add("| Key | Category | Tier | Required | Virtual | Source file | Template path | Asset ID | Status | Texture / LOD notes | Local files |")
    add("|---|---|---|---|---|---|---|---|---|---|---|")
    for row in data["catalog_rows"]:
        notes = row["texture_note"]
        if row.get("lod_note"):
            notes += "; " + row["lod_note"]
        if row.get("ledger_match"):
            notes += "; ledger: " + ", ".join(row["ledger_match"])
        add(f"| `{row['key']}` | {row['category']} | {row['tier']} | {md_cell(row['required'])} | {md_cell(row['virtual'])} | "
            f"`{row['source_file']}` | `{md_cell(row['template_path'])}` | {asset_id_cell(row['asset_id'])} | {md_cell(row['status'])} | "
            f"{md_cell(notes)} | {md_cell(row['local_files'])} |")
    add()
    add(f"## Underwater manifest keys ({len(data['underwater_rows'])} entries)")
    add()
    add("| Key | Category | Tier | LOD | Source file | Template path | Asset ID | Status | Texture / LOD notes | Local files |")
    add("|---|---|---|---:|---|---|---|---|---|---|")
    for row in data["underwater_rows"]:
        notes = row["texture_note"] + "; " + row["lod_note"]
        if row.get("ledger_match"):
            notes += "; ledger: " + ", ".join(row["ledger_match"])
        lod = "—" if row.get("lod") is None else row["lod"]
        add(f"| `{row['key']}` | {row['category']} | {row['tier']} | {lod} | `{row['source_file']}` | `{row['template_path']}` | "
            f"{asset_id_cell(row['asset_id'])} | {md_cell(row['status'])} | {md_cell(notes)} | {md_cell(row['local_files'])} |")
    add()
    add(f"## Ship props manifest models ({len(data['shipprops_rows'])} models)")
    add()
    add("| Key | Category | Template path | Model asset ID | Mesh ID | Importer maps | Triangles | Status | Local files |")
    add("|---|---|---|---:|---:|---|---:|---|---|")
    for item in data["shipprops_rows"]:
        key = item["key"]
        model = item["model"]
        row = item["catalog_row"]
        category = row["category"] if row else "—"
        template = row["template_path"] if row else model.get("templatePath")
        maps = model.get("importerMapIds") or {}
        maps_text = ", ".join(f"{k}={v}" for k, v in sorted(maps.items())) if isinstance(maps, dict) else "—"
        local_files = [p for p in (model.get("outputGlb"), model.get("preview")) if isinstance(p, str) and p]
        add(f"| `{key}` | {category} | `{md_cell(template)}` | {asset_id_cell(model.get('modelAssetId'))} | "
            f"{asset_id_cell(model.get('meshId'))} | {md_cell(maps_text)} | {md_cell(model.get('triangles'))} | "
            f"{md_cell(model.get('uploadStatus'))} | {md_cell(local_files)} |")
    add()
    add("## Source files parsed")
    add()
    for rel in (
        CATALOG_REL,
        ROCK_CATALOG_REL,
        UNDERWATER_MODULE_REL,
        UNDERWATER_MANIFEST_REL,
        UNDERWATER_UPLOAD_REL,
        SHIPPROPS_MANIFEST_REL,
    ):
        add(f"- `{rel}`")
    add(f"- `{LEDGER_DIR_REL}/*.json` ({data['ledger_file_count']} files)")
    add()
    return "\n".join(lines)


# ---------------------------------------------------------------------------
# CLI
# ---------------------------------------------------------------------------


def main(argv: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser(description="Audit TEMPEST TIDE asset readiness and render docs/ASSET_READINESS_REPORT.md")
    parser.add_argument("--root", default=str(ROOT), help="Repository root (default: this repo)")
    parser.add_argument("--out", default=REPORT_REL, help="Report path relative to root")
    parser.add_argument("--check", action="store_true", help="Do not write; fail if report is stale or has issues")
    parser.add_argument("--strict", action="store_true", help="With --check, also fail on known required gaps")
    args = parser.parse_args(argv)

    root = Path(args.root).resolve()
    try:
        data = audit_repo(root)
    except Exception as exc:  # parse/IO error
        print(f"FAIL audit_assets: {exc}", file=sys.stderr)
        return 1

    rendered = render_report(data)
    out_path = root / args.out
    t = data["totals"]

    print(
        f"audit_assets: catalog={t['catalog_total']} (required={t['required']} recommended={t['recommended']} optional={t['optional']}) "
        f"underwater={t['underwater_total']} shipprops={t['shipprops_total']} required_gaps={len(data['required_gaps'])} "
        f"missing_local={len(data['missing_local_files'])} unexpected_duplicates={len(data['unexpected_collisions'])} "
        f"warnings={len(data['warnings'])}"
    )

    issues: list[str] = []
    if data["unexpected_collisions"]:
        issues.append(f"{len(data['unexpected_collisions'])} unexpected duplicate asset ID collision(s)")
    if data["missing_local_files"]:
        issues.append(f"{len(data['missing_local_files'])} missing local file(s)")
    if data["warnings"]:
        issues.append(f"{len(data['warnings'])} cross-check warning(s)")

    if args.check:
        if not out_path.is_file():
            issues.append(f"report missing: {args.out}")
        elif out_path.read_text(encoding="utf-8") != rendered:
            issues.append(f"report is stale: {args.out} (run python tools/audit_assets.py)")
        if args.strict and data["required_gaps"]:
            issues.append(f"{len(data['required_gaps'])} required key gap(s) (strict mode)")
        if issues:
            for issue in issues:
                print(f"FAIL audit_assets: {issue}", file=sys.stderr)
            return 1
        print(f"PASS audit_assets: report up to date at {args.out}")
        return 0

    out_path.parent.mkdir(parents=True, exist_ok=True)
    out_path.write_text(rendered, encoding="utf-8", newline="\n")
    try:
        shown = out_path.relative_to(root).as_posix()
    except ValueError:
        shown = str(out_path)
    print(f"audit_assets: wrote {shown} ({len(rendered.splitlines())} lines)")
    for issue in issues:
        print(f"WARN audit_assets: {issue}", file=sys.stderr)
    if data["required_gaps"]:
        print("audit_assets: known required gaps (authoring backlog): " + ", ".join(g["key"] for g in data["required_gaps"]))
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
