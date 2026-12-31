#!/usr/bin/env python3
"""Offline audit of the V1.2-only declarative deployment map.

No Studio bridge, scripts, network or assets are invoked. The exact JSON map
is shared by deployment, source-map generation and tests.
"""
from __future__ import annotations

import argparse
import collections
import json
from pathlib import Path, PurePosixPath

ROOT = Path(__file__).resolve().parents[1]
V12_FOLDERS = ("aquarium", "submarine", "subcapture", "overhaul_ui", "overhaul_world")
CLASSES = {"ModuleScript", "Script", "LocalScript"}
SERVER_AUTHORITY = {
    "aquarium": {"ProfileStore", "AquariumService", "LegacyMigration",
                 "AquariumConstructionKitData", "AquariumConstructionDomain", "AquariumConstructionNativeRuntime", "AquariumConstructionNativeConfig",
                 "ResearchProgressionService", "EnvironmentalEventService", "GameplayMetrics", "MerchantAccessService", "PassEntitlementService",
                 "OwnerAquariumModularFloorPolicy", "OwnerAquariumFloorPresentationPolicy", "OwnerAquariumDesignServerProjection",
                 "OwnerAquariumModularLayoutData", "AquariumConservationCareHealth", "OwnerAquariumSourceIntegration", "OwnerAquariumActualVisualManifestData", "OwnerAquariumUsernameBoard", "OwnerAquariumCanonicalDependencies", "OwnerAquariumDesignPreviewBridge"},
    "subcapture": {"CreatureEncounterService", "SubCaptureService", "ArcadeControlService"},
    "submarine": {"SubmarineSessionService", "SubmarineWorldAdapter", "SubmarineCosmeticGear"},
    # Stage-1 terrain data and exact admission checks are server-only; never
    # ship the dormant ~1.7 MB authored geometry package to mobile clients.
    "overhaul_world": {"VisitorAvatarFactory", "OceanStaticArtAdmission", "OceanStaticArtManifest", "TerrainAdmission", "TerrainConvexRules",
                       "TerrainPlacementValidator", "TerrainGeometryIndex", "TerrainChunkManifest",
                       "TerrainDataLoader", "OwnerTidelightProtectedVisitorGraphData", "OwnerTidelightVisitorTourPolicy",
                       "VisitorNativeRosterAdmission", "VisitorNativeRosterSourceData"} |
        {f"TerrainConvexPage{i:02d}" for i in range(1, 15)} |
        {f"TerrainArt{tier}_{region}" for tier in ("Near", "LOD1") for region in
         ("Sunlit_and_Apron", "Rootmaze", "DeepGrotto", "SaltglassReach")},
}
HUD_PRIVATE_RASTER_DATA = frozenset(('HudAtlasPage1', 'HudAtlasPage2', 'HudAtlasPayload1_1', 'HudAtlasPayload1_2', 'HudAtlasPayload1_3', 'HudAtlasPayload1_4', 'HudAtlasPayload2_1', 'HudAtlasPayload2_2', 'HudAtlasPayload2_3'))
SERVICES = {"ReplicatedStorage", "ReplicatedFirst", "StarterPlayer", "ServerScriptService"}
PROTECTED_SHARED = {
    "src/storm/StormCloudDeck.luau": "game.ReplicatedStorage.OceanShared.StormCloudDeck",
    "src/storm/StormSkyConfig.luau": "game.ReplicatedStorage.OceanShared.StormSkyConfig",
    "src/underwater/UnderwaterFishSchool.luau": "game.ReplicatedStorage.UnderwaterShared.UnderwaterFishSchool",
    "src/underwater/UnderwaterAssetManifest.luau": "game.ReplicatedStorage.UnderwaterShared.UnderwaterAssetManifest",
}
ACTIVE_FOLDERS = set(V12_FOLDERS) | {"boot", "menu", "voyage"}
DUAL_MENU_THEME = {"game.ReplicatedStorage.Menu.MenuTheme", "game.ReplicatedFirst.Menu.MenuTheme"}
ENTRYPOINTS = {
    "game.ServerScriptService.VoyageMenuServer",
    "game.ServerScriptService.VoyageLobbyServer",
    "game.ServerScriptService.VoyageGameValidator",
    "game.ReplicatedFirst.MenuBoot",
    "game.StarterPlayer.StarterPlayerScripts.MenuExperience",
    "game.ServerScriptService.SubmarineServer.SubmarineBootstrap",
    "game.StarterPlayer.StarterPlayerScripts.SubmarineClient",
}
SHARED_NAMES = {
    "aquarium": "AquariumShared", "submarine": "SubmarineShared",
    "subcapture": "SubcaptureShared", "overhaul_world": "OverhaulWorldShared",
    "overhaul_ui": "OverhaulUI",
}
SERVER_NAMES = {
    "aquarium": "AquariumServer", "submarine": "SubmarineServer",
    "subcapture": "SubcaptureServer", "overhaul_world": "OverhaulWorldServer",
}
def expected_slots(source: str) -> set[tuple[str,str]]:
    if source in PROTECTED_SHARED:
        return {(PROTECTED_SHARED[source],"ModuleScript")}
    rel=PurePosixPath(source)
    if len(rel.parts)!=3:
        return set()
    folder,stem=rel.parts[1],rel.stem
    if source=="src/menu/MenuTheme.luau":
        return {(path,"ModuleScript") for path in DUAL_MENU_THEME}
    if folder=="boot" and stem=="MenuBoot.client":
        return {("game.ReplicatedFirst.MenuBoot","LocalScript")}
    if folder=="menu":
        if stem=="MenuExperience.client":
            return {("game.StarterPlayer.StarterPlayerScripts.MenuExperience","LocalScript")}
        service="ReplicatedFirst" if stem in {"MenuBootLoader","MenuAssets"} else "ReplicatedStorage"
        return {(f"game.{service}.Menu.{stem}","ModuleScript")}
    if folder=="voyage":
        if stem in {"VoyageConfig","VoyageData"}:
            return {(f"game.ReplicatedStorage.VoyageShared.{stem}","ModuleScript")}
        return {(f"game.ServerScriptService.{stem}","Script")}
    # Only the small live manifest belongs in OverhaulUI. Packed pixel pages
    # are offline Studio QA inputs. Use an existing private deploy folder;
    # this does not add an executable, remote, loader or interactive authority.
    if folder=="overhaul_ui" and stem in HUD_PRIVATE_RASTER_DATA:
        return {(f"game.ServerScriptService.OverhaulWorldServer.{stem}","ModuleScript")}
    if folder in SHARED_NAMES:
        if folder=="submarine" and stem=="SubmarineBootstrap.server":
            return {("game.ServerScriptService.SubmarineServer.SubmarineBootstrap","Script")}
        if folder=="submarine" and stem=="SubmarineClient.client":
            return {("game.StarterPlayer.StarterPlayerScripts.SubmarineClient","LocalScript")}
        if stem in SERVER_AUTHORITY.get(folder,()):
            return {(f"game.ServerScriptService.{SERVER_NAMES[folder]}.{stem}","ModuleScript")}
        return {(f"game.ReplicatedStorage.{SHARED_NAMES[folder]}.{stem}","ModuleScript")}
    return set()

def enumeration(root: Path) -> list[tuple[str, str, str]]:
    path = root / "tools/v12_deployment_manifest.json"
    decoded = json.loads(path.read_text(encoding="utf-8"))
    if not isinstance(decoded, dict) or set(decoded) != {"version", "experience", "sources"} or decoded["version"] != 1 or decoded["experience"] != "SubmarineV12" or not isinstance(decoded["sources"], list):
        raise ValueError("Invalid V1.2 deployment manifest schema")
    rows=[]
    for r in decoded["sources"]:
        if not isinstance(r,dict) or set(r)!={"source","destination","class"} or not all(isinstance(v,str) for v in r.values()):
            raise ValueError("Invalid deployment row")
        rows.append((r["source"],r["destination"],r["class"]))
    return rows


def audit(root: Path, rows: list[tuple[str, str, str]]) -> tuple[list[str], dict]:
    errors: list[str] = []
    destinations = set()
    source_counts: collections.Counter[str] = collections.Counter()
    source_destinations: dict[str, set[str]] = collections.defaultdict(set)
    entrypoints=set()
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
        source_destinations[source].add(destination)
        if cls != "ModuleScript": entrypoints.add(destination)
        if source not in PROTECTED_SHARED and (len(rel.parts)<3 or rel.parts[1] not in ACTIVE_FOLDERS):
            errors.append(f"Legacy source cannot deploy in V1.2: {source}")
        if source in PROTECTED_SHARED and (destination != PROTECTED_SHARED[source] or cls!="ModuleScript"):
            errors.append(f"Protected shared dependency mapped incorrectly: {source}")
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
        if (destination,cls) not in expected_slots(source):
            errors.append(f"Source has incorrect exact destination or class: {source} -> {destination} ({cls})")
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
    for p in sorted((root / "src").rglob("*.luau")):
        rel = p.relative_to(root).as_posix()
        expected = 2 if rel == "src/menu/MenuTheme.luau" else 1
        if source_counts[rel] != expected:
            errors.append(f"Source has {source_counts[rel]} destinations (expected exactly {expected}): {rel}")
        if expected == 2 and source_destinations[rel] != DUAL_MENU_THEME:
            errors.append("MenuTheme must have both approved menu destinations")
    for source,destination in PROTECTED_SHARED.items():
        if not (root/source).is_file() or source_destinations[source]!={destination}:
            errors.append(f"Missing retained title/school dependency: {source}")
    if entrypoints != ENTRYPOINTS:
        errors.append(f"V1.2 entrypoint mismatch: missing={sorted(ENTRYPOINTS-entrypoints)} extra={sorted(entrypoints-ENTRYPOINTS)}")
    return errors, nodes


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--sourcemap", type=Path, help="Optional output for luau-lsp analyze")
    args = parser.parse_args()
    try:
        rows = enumeration(ROOT)
    except (ValueError, OSError) as exc:
        print(f"FAIL deployment manifest: {exc}")
        return 1
    errors, tree = audit(ROOT, rows)
    if errors:
        print("\n".join(f"FAIL {e}" for e in errors))
        return 1
    if args.sourcemap:
        args.sourcemap.write_text(json.dumps(tree, indent=2) + "\n", encoding="utf-8")
    print(f"PASS deployment: {len(rows)} unique destinations; all active sources mapped exactly (MenuTheme dual); 7 V1.2 entrypoints, no legacy runtime. No Studio actions.")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
