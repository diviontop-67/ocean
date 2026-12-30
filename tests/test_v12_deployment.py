"""Test deployment auditor against the actual repository plus deliberate failures."""
import importlib.util
from pathlib import Path
import tempfile

ROOT = Path(__file__).resolve().parents[1]
spec = importlib.util.spec_from_file_location("check_v12_deployment", ROOT / "tools/check_v12_deployment.py")
audit = importlib.util.module_from_spec(spec)
spec.loader.exec_module(audit)

rows = audit.enumeration(ROOT)
errors, tree = audit.audit(ROOT, rows)
assert not errors, errors
assert tree["className"] == "DataModel"
assert len({r[1] for r in rows}) == len(rows)
source = next(r for r in rows if r[0] == "src/aquarium/ProfileStore.luau")
errors, _ = audit.audit(ROOT, rows + [source])
assert any("Duplicate destination" in e for e in errors), errors
errors, _ = audit.audit(ROOT, [r for r in rows if r != source])
assert any("expected exactly 1" in e and "ProfileStore" in e for e in errors), errors
errors, _ = audit.audit(ROOT, [r for r in rows if r != source] +
                        [(source[0], "game.ReplicatedStorage.AquariumShared.ProfileStore", "ModuleScript")])
assert any("Server authority module exposed" in e for e in errors), errors
pass_authority = next(r for r in rows if r[0] == "src/aquarium/PassEntitlementService.luau")
assert pass_authority == ("src/aquarium/PassEntitlementService.luau","game.ServerScriptService.AquariumServer.PassEntitlementService","ModuleScript")
errors,_=audit.audit(ROOT,[r for r in rows if r!=pass_authority]+[(pass_authority[0],"game.ReplicatedStorage.AquariumShared.PassEntitlementService","ModuleScript")])
assert any("Server authority module exposed" in e for e in errors),errors
# Every new source-only server authority module has one exact destination.
# A manifest mistake must not replicate private owner/route/care policy.
for folder,service,shared,names in (
    ("aquarium","AquariumServer","AquariumShared",("OwnerAquariumModularFloorPolicy","OwnerAquariumFloorPresentationPolicy","OwnerAquariumDesignServerProjection","OwnerAquariumModularLayoutData","AquariumConservationCareHealth","OwnerAquariumSourceIntegration","OwnerAquariumActualVisualManifestData","OwnerAquariumUsernameBoard","OwnerAquariumCanonicalDependencies", "OwnerAquariumDesignPreviewBridge")),
    ("overhaul_world","OverhaulWorldServer","OverhaulWorldShared",("OwnerTidelightProtectedVisitorGraphData","OwnerTidelightVisitorTourPolicy","VisitorNativeRosterAdmission","VisitorNativeRosterSourceData")),
):
    for name in names:
        src=f"src/{folder}/{name}.luau"
        original=(src,f"game.ServerScriptService.{service}.{name}","ModuleScript")
        assert original in rows
        wrong=(src,f"game.ReplicatedStorage.{shared}.{name}","ModuleScript")
        errors,_=audit.audit(ROOT,[r for r in rows if r!=original]+[wrong])
        assert any("Server authority module exposed" in e for e in errors),errors
# The roster is inert server-only source, never an executable entrypoint.
for roster_name in ("VisitorNativeRosterAdmission", "VisitorNativeRosterSourceData"):
    roster=(f"src/overhaul_world/{roster_name}.luau",f"game.ServerScriptService.OverhaulWorldServer.{roster_name}","ModuleScript")
    for wrong_class in ("Script","LocalScript"):
        errors,_=audit.audit(ROOT,[r for r in rows if r!=roster]+[(roster[0],roster[1],wrong_class)])
        assert any("Server authority module exposed or wrong class" in e for e in errors),errors
for source,group,name in (("subcapture","SubcaptureShared","CaptureSkillRules"),("submarine","SubmarineShared","SubmarineSoftFocusRules"),("subcapture","SubcaptureShared","CreatureAttackRules"),("subcapture","SubcaptureShared","CreatureLureRules"),("subcapture","SubcaptureShared","SonarCueRules")):
    assert (f"src/{source}/{name}.luau",f"game.ReplicatedStorage.{group}.{name}","ModuleScript") in rows
for name in ("RetentionQuestRules","MonetizationCatalog"):
    assert (f"src/aquarium/{name}.luau",f"game.ReplicatedStorage.AquariumShared.{name}","ModuleScript") in rows
shared = next(r for r in rows if r[0] == "src/submarine/SubmarineFlightMath.luau")
errors, _ = audit.audit(ROOT, [r for r in rows if r != shared] +
                        [(shared[0], "game.ReplicatedStorage.SubmarineShared.FlightWrongName", "ModuleScript")])
assert any("incorrect exact destination" in e for e in errors), errors

errors, _ = audit.audit(ROOT, rows + [("src/missing.luau", "game.ServerScriptService.Missing", "Script")])
assert any("Missing or invalid Luau source" in e for e in errors), errors
with tempfile.TemporaryDirectory() as d:
    root = Path(d)
    (root / "tools").mkdir()
    (root / "src").mkdir()
    # The map is inert data, never executable Python/shell.
    (root / "tools/v12_deployment_manifest.json").write_text("import subprocess")
    try:
        audit.enumeration(root)
    except ValueError:
        pass
    else:
        raise AssertionError("Non-JSON manifest must fail closed")
for protected in audit.PROTECTED_SHARED:
    errors,_=audit.audit(ROOT, [row for row in rows if row[0]!=protected])
    assert any("Missing retained title/school dependency" in e for e in errors), errors
print(f"PASS V1.2-only deployment map {len(rows)} paths; duplicate, missing, visibility, inert-data and retained title/school guards")

# Run the guard with an isolated fake Studio bridge, never the actual tool.
# Even a broken guard cannot touch a real Studio during this test.
import os
import subprocess
with tempfile.TemporaryDirectory() as d:
    fake = Path(d)
    log = fake / "invocations"
    for executable in ("mcp__roblox_studio_execute_luau", "mcp__roblox_studio_list_roblox_studios",
                       "mcp__roblox_studio_start_stop_play", "mcp__roblox_studio_get_studio_state",
                       "mcp__roblox_studio_multi_edit"):
        entry = fake / executable
        entry.write_text("#!/bin/sh\nprintf '%s\\n' \"$0 $*\" >> \"$TT_BRIDGE_TEST_LOG\"\nprintf 'TT_PLACE_ID:777\\n'\nexit 1\n", encoding="utf-8")
        entry.chmod(0o755)
    env = dict(os.environ, PATH=str(fake)+os.pathsep+"/usr/bin:/bin", TT_BRIDGE_TEST_LOG=str(log),
               TT_EXPERIENCE="SubmarineV12", TT_SUBMARINE_QA="0")
    def guard(studio_id, place_id, game_id="44", experience="SubmarineV12"):
        return subprocess.run(["bash", str(ROOT/"tools/sync_storm_ocean.sh")],
                              env=dict(env, STUDIO_ID=studio_id, TT_EXPECT_PLACE_ID=place_id, TT_EXPECT_GAME_ID=game_id, TT_EXPERIENCE=experience),
                              capture_output=True, text=True, timeout=5)
    assert guard("", "0", "0").returncode == 2
    assert not log.exists(), "Unselected Studio must not call any bridge"
    assert guard("test-only", "98704929584390").returncode == 2
    assert not log.exists(), "Original Ocean must not call any bridge"
    assert guard("test-only", "123", "10791409101").returncode == 2
    assert guard("test-only", "123", "44", "Legacy").returncode == 2
    assert not log.exists(), "Original universe and Legacy profile rejected before bridge"
    result = guard("test-only", "123")
    assert result.returncode == 2, result.stdout
    invocations = log.read_text().splitlines()
    assert len(invocations) == 1 and "execute_luau" in invocations[0] and "TT_PLACE_ID" in invocations[0], invocations
    assert "no edits applied" in result.stdout
print("PASS isolated private Studio preflight guards (no real Studio bridge)")

# Exercise a partially failed sync in a separate temporary checkout with a
# fake local bridge. It must remove payload files and refuse to start Play.
import shutil
import sys
with tempfile.TemporaryDirectory() as d:
    temp = Path(d)
    repo = temp / "private_test_copy"
    repo.mkdir()
    shutil.copytree(ROOT/"src", repo/"src")
    (repo/"tools").mkdir()
    for name in ("sync_storm_ocean.sh", "check_v12_deployment.py","v12_deployment_manifest.json"):
        shutil.copy2(ROOT/"tools"/name, repo/"tools"/name)
    fake = temp/"bin"
    fake.mkdir()
    (fake/"python").symlink_to(sys.executable)
    def executable(name, body):
        p=fake/name
        p.write_text("#!/bin/sh\n" + body + "\n",encoding="utf-8")
        p.chmod(0o755)
    executable("sleep", "exit 0")
    executable("mcp__roblox_studio_execute_luau",
               'printf "%s\\n" "READ_OR_EDIT" >> "$TT_BRIDGE_TEST_LOG"\n'
               'case "$*" in *TT_PLACE_ID:*) echo "TT_PLACE_ID:123 TT_GAME_ID:44";; *) echo cleanup_done;; esac')
    executable("mcp__roblox_studio_start_stop_play",
               'printf "%s\\n" "PLAY $*" >> "$TT_BRIDGE_TEST_LOG"\nexit 0')
    executable("mcp__roblox_studio_get_studio_state", 'echo "Current Studio Mode: Edit"')
    executable("mcp__roblox_studio_multi_edit",
               'printf "%s\\n" "SCRIPT $*" >> "$TT_BRIDGE_TEST_LOG"\n'
               'case "$*" in *"_push_000.json"*) echo "Edit failed";exit 1;; *) echo Created;; esac')
    executable("mcp__roblox_studio_list_roblox_studios", "exit 1")
    log = temp/"bridge.log"
    env=dict(os.environ, PATH=str(fake)+os.pathsep+"/usr/bin:/bin",
             TT_BRIDGE_TEST_LOG=str(log),TT_EXPERIENCE="SubmarineV12",TT_SUBMARINE_QA="1",
             TT_EXPECT_PLACE_ID="123",TT_EXPECT_GAME_ID="44",STUDIO_ID="mock-test-only",SKIP_SKY="0")
    result=subprocess.run(["bash",str(repo/"tools/sync_storm_ocean.sh"),"play"],
                          env=env,capture_output=True,text=True,timeout=60)
    assert result.returncode==1, (result.returncode,result.stdout[-400:],result.stderr[-400:])
    assert "deployment incomplete; Play will not start" in result.stdout, result.stdout[-500:]
    logtext=log.read_text()
    assert "PLAY --studio-id mock-test-only --no-is-start" in logtext
    assert "PLAY --studio-id mock-test-only --is-start" not in logtext
    assert sum(line.endswith("/_push_000.json") for line in logtext.splitlines() if line.startswith("SCRIPT @"))==4
    assert not list(repo.glob("_push_*.json")) and not (repo/"_tmp_push_list.txt").exists()
    for line in logtext.splitlines():
        if line.startswith("SCRIPT @"):
            assert not Path(line.removeprefix("SCRIPT @")).exists(), "temporary payload must be removed"
print("PASS partial deployment blocks Play, cleans temporary payloads (all simulated)")
