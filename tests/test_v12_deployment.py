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
errors, _ = audit.audit(ROOT, rows + [("src/missing.luau", "game.ServerScriptService.Missing", "Script")])
assert any("Missing or invalid Luau source" in e for e in errors), errors
with tempfile.TemporaryDirectory() as d:
    root = Path(d)
    (root / "tools").mkdir()
    (root / "src").mkdir()
    (root / "tools/sync_storm_ocean.sh").write_text(
        'header\nitems=[]\nimport subprocess\nmanifest=[]\n', encoding="utf-8"
    )
    try:
        audit.enumeration(root)
    except ValueError as e:
        assert "Import" in str(e)
    else:
        raise AssertionError("Unexpected executable imports must fail closed")
print(f"PASS actual deployment map {len(rows)} paths; duplicate, missing, server visibility and executable-code guards")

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
    def guard(studio_id, place_id):
        return subprocess.run(["bash", str(ROOT/"tools/sync_storm_ocean.sh")],
                              env=dict(env, STUDIO_ID=studio_id, TT_EXPECT_PLACE_ID=place_id),
                              capture_output=True, text=True, timeout=5)
    assert guard("", "0").returncode == 2
    assert not log.exists(), "Unselected Studio must not call any bridge"
    assert guard("test-only", "98704929584390").returncode == 2
    assert not log.exists(), "Original Ocean must not call any bridge"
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
    for name in ("sync_storm_ocean.sh", "check_v12_deployment.py"):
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
               'case "$*" in *TT_PLACE_ID:*) echo TT_PLACE_ID:123;; *) echo cleanup_done;; esac')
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
             TT_EXPECT_PLACE_ID="123",STUDIO_ID="mock-test-only",SKIP_SKY="0")
    result=subprocess.run(["bash",str(repo/"tools/sync_storm_ocean.sh"),"play"],
                          env=env,capture_output=True,text=True,timeout=60)
    assert result.returncode==1, (result.returncode,result.stdout[-400:],result.stderr[-400:])
    assert "deployment incomplete; Play will not start" in result.stdout, result.stdout[-500:]
    logtext=log.read_text()
    assert "PLAY --studio-id mock-test-only --no-is-start" in logtext
    assert "PLAY --studio-id mock-test-only --is-start" not in logtext
    assert logtext.count("SCRIPT @_push_000.json")==4
    assert not list(repo.glob("_push_*.json")) and not (repo/"_tmp_push_list.txt").exists()
print("PASS partial deployment blocks Play, cleans temporary payloads (all simulated)")
