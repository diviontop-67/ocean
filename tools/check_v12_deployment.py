#!/usr/bin/env python3
"""Offline audit of the exact source enumeration used by sync_storm_ocean.sh.

Never invokes the Studio bridge, edits a place, starts Play, or uploads assets.
The local sync script is the single source of truth for paths; only a tiny,
read-only declarative Python subset is evaluated, not the shell or push loop.
"""
from __future__ import annotations

import argparse
import ast
import collections
import glob
import json
import os
from pathlib import Path, PurePosixPath
from types import SimpleNamespace

ROOT = Path(__file__).resolve().parents[1]
V12_FOLDERS = ("aquarium", "submarine", "subcapture", "overhaul_ui", "overhaul_world")
CLASSES = {"ModuleScript", "Script", "LocalScript"}
SERVER_AUTHORITY = {
    "aquarium": {"ProfileStore", "AquariumService", "LegacyMigration",
                 "ResearchProgressionService", "EnvironmentalEventService", "GameplayMetrics"},
    "subcapture": {"CreatureEncounterService", "SubCaptureService", "ArcadeControlService"},
    "submarine": {"SubmarineSessionService", "SubmarineWorldAdapter", "SubmarineCosmeticGear"},
    "overhaul_world": {"VisitorAvatarFactory"},
}
SERVICES = {"ReplicatedStorage", "ReplicatedFirst", "StarterPlayer", "ServerScriptService"}
NODES = {
    "Add", "Assign", "Attribute", "BinOp", "BoolOp", "Call", "Compare",
    "Constant", "Eq", "Expr", "For", "If", "In", "List", "ListComp", "Load",
    "Module", "Name", "Not", "Or", "Slice", "Store", "Subscript", "Tuple",
    "USub", "UnaryOp", "comprehension",
}
NAMES = {"base", "glob", "it", "items", "len", "name", "os", "path", "sorted"}
ATTRS = {"append", "basename", "endswith", "environ", "exists", "extend", "get",
         "glob", "path", "splitext", "startswith"}


def enumeration(root: Path) -> list[tuple[str, str, str]]:
    script = (root / "tools/sync_storm_ocean.sh").read_text(encoding="utf-8")
    # Bound the parse to the manifest data builder, before any payload writes.
    before, start, rest = script.partition("\nitems=[")
    src, end, _ = rest.partition("\nmanifest=[]")
    if not before or not start or not end:
        raise ValueError("Sync enumeration boundaries changed: audit must be updated")
    tree = ast.parse("items=[" + src, mode="exec")
    for node in ast.walk(tree):
        if type(node).__name__ not in NODES:
            raise ValueError(f"Unexpected enumeration construct: {type(node).__name__}")
        if isinstance(node, ast.Name) and node.id not in NAMES:
            raise ValueError(f"Unexpected enumeration name: {node.id}")
        if isinstance(node, ast.Attribute) and node.attr not in ATTRS:
            raise ValueError(f"Unexpected enumeration attribute: {node.attr}")

    def safe_source(rel: str) -> Path:
        p = PurePosixPath(rel)
        if not p.parts or p.parts[0] != "src" or ".." in p.parts or p.is_absolute():
            raise ValueError(f"Non-source manifest path: {rel}")
        absolute = root.joinpath(*p.parts)
        if not absolute.resolve().is_relative_to(root / "src"):
            raise ValueError(f"Manifest path resolves outside source: {rel}")
        return absolute

    def source_glob(pattern: str) -> list[str]:
        p = safe_source(pattern)
        return [Path(x).relative_to(root).as_posix() for x in glob.glob(str(p))]

    safe_os = SimpleNamespace(
        path=SimpleNamespace(
            basename=os.path.basename,
            splitext=os.path.splitext,
            exists=lambda p: safe_source(p).is_file(),
        ),
        # Always audit the full deployment, even if caller selected SKIP_SKY.
        environ={},
    )
    env = {"__builtins__": {}, "os": safe_os, "glob": SimpleNamespace(glob=source_glob),
           "sorted": sorted, "len": len}
    exec(compile(tree, "<sync enumeration only>", "exec"), env, env)
    return env["items"]


def audit(root: Path, rows: list[tuple[str, str, str]]) -> tuple[list[str], dict]:
    errors: list[str] = []
    destinations = set()
    source_counts: collections.Counter[str] = collections.Counter()
    nodes = {"name": "Game", "className": "DataModel", "filePaths": [], "children": []}
    tree = {"game": nodes}
    for source, destination, cls in rows:
        rel = PurePosixPath(source)
        if (
            rel.is_absolute() or ".." in rel.parts or not rel.parts
            or rel.parts[0] != "src" or rel.suffix != ".luau"
            or not (root / source).is_file()
            or not (root / source).resolve().is_relative_to(root / "src")
        ):
            errors.append(f"Missing or invalid Luau source: {source}")
            continue
        parts = destination.split(".")
        if len(parts) < 3 or parts[0] != "game" or parts[1] not in SERVICES or not all(parts) or cls not in CLASSES:
            errors.append(f"Invalid destination: {destination} ({cls})")
            continue
        if destination in destinations:
            errors.append(f"Duplicate destination: {destination}")
            continue
        destinations.add(destination)
        source_counts[source] += 1
        if len(rel.parts) >= 3 and rel.stem in SERVER_AUTHORITY.get(rel.parts[1], ()):
            if parts[1] != "ServerScriptService" or cls != "ModuleScript":
                errors.append(f"Server authority module exposed or wrong class: {source} -> {destination}")
        if source.startswith(tuple(f"src/{p}/" for p in V12_FOLDERS)):
            if cls == "Script" and not source.endswith(".server.luau"):
                errors.append(f"V12 server wrong file class: {source}")
            if cls == "LocalScript" and not source.endswith(".client.luau"):
                errors.append(f"V12 client wrong file class: {source}")
            if source.endswith(".server.luau") and (cls != "Script" or parts[1] != "ServerScriptService"):
                errors.append(f"V12 server entrypoint exposed or wrong class: {destination}")
            if source.endswith(".client.luau") and cls != "LocalScript":
                errors.append(f"V12 client entrypoint wrong class: {destination}")
        parent = nodes
        for i in range(1, len(parts)):
            key = ".".join(parts[: i + 1])
            final = i == len(parts) - 1
            if key not in tree:
                child = {"name": parts[i], "className": cls if final else
                         parts[i] if i == 1 or parts[i] == "StarterPlayerScripts" else "Folder",
                         "filePaths": [], "children": []}
                tree[key] = child
                parent["children"].append(child)
            child = tree[key]
            if final:
                if child["children"] or child["filePaths"]:
                    errors.append(f"Destination class/path collision: {key}")
                child["className"] = cls
                child["filePaths"] = [str(root / source)]
            elif child["filePaths"]:
                errors.append(f"Script used as deployment folder: {key}")
            parent = child
    for folder in V12_FOLDERS:
        for p in sorted((root / "src" / folder).glob("*.luau")):
            rel = p.relative_to(root).as_posix()
            if source_counts[rel] != 1:
                errors.append(f"V12 source has {source_counts[rel]} destinations (expected exactly 1): {rel}")
    return errors, nodes


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--sourcemap", type=Path, help="Optional output for luau-lsp analyze")
    args = parser.parse_args()
    rows = enumeration(ROOT)
    errors, tree = audit(ROOT, rows)
    if errors:
        print("\n".join(f"FAIL {e}" for e in errors))
        return 1
    if args.sourcemap:
        args.sourcemap.write_text(json.dumps(tree, indent=2) + "\n", encoding="utf-8")
    print(f"PASS deployment: {len(rows)} unique destinations; every v1.2 source mapped once. No Studio actions.")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
