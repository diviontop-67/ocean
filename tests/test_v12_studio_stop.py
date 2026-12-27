"""Exercise the actual private stop wrapper against isolated local stubs only."""
import os
from pathlib import Path
import subprocess
import sys
import tempfile

ROOT = Path(__file__).resolve().parents[1]
with tempfile.TemporaryDirectory() as tmp:
    fake = Path(tmp)
    (fake / "python").symlink_to(sys.executable)
    log = fake / "bridge.log"
    count = fake / "poll.count"
    ids = fake / "identity.count"

    def binfile(name, text):
        path = fake / name
        path.write_text("#!/bin/sh\n" + text + "\n", encoding="utf-8")
        path.chmod(0o755)

    binfile("sleep", "exit 0")
    binfile("mcp__roblox_studio_execute_luau",
            'case "$*" in *TT_PLACE_ID:*) ;; *) echo UNAUTHORIZED_EDIT >> "$STUB_LOG"; exit 99;; esac\n'
            'n=0; [ ! -f "$STUB_IDS" ] || n=$(cat "$STUB_IDS"); n=$((n+1)); echo "$n" > "$STUB_IDS"\n'
            'echo IDENTITY >> "$STUB_LOG"\n'
            'if [ "$n" -gt 1 ] && [ "$STUB_BAD_ID" = 1 ]; then echo "TT_PLACE_ID:999 TT_GAME_ID:44"; '
            'else echo "TT_PLACE_ID:123 TT_GAME_ID:44"; fi')
    binfile("mcp__roblox_studio_start_stop_play",
            'echo "STOP $*" >> "$STUB_LOG"\nexit "$STUB_STOP_EXIT"')
    binfile("mcp__roblox_studio_get_studio_state",
            'echo POLL >> "$STUB_LOG"\n'
            'n=0; [ ! -f "$STUB_COUNT" ] || n=$(cat "$STUB_COUNT"); n=$((n+1)); echo "$n" > "$STUB_COUNT"\n'
            'case "$STUB_STATE" in\n'
            'edit) echo "Current Studio Mode: Edit";;\n'
            'run) echo "Current Studio Mode: Play";;\n'
            'unreachable) echo "Current Studio Mode: Edit"; exit 9;;\n'
            'delayed) if [ "$n" -lt 3 ]; then echo "Current Studio Mode: Play"; else echo "Current Studio Mode: Edit"; fi;;\n'
            'esac')
    for name in ("mcp__roblox_studio_multi_edit", "mcp__roblox_studio_list_roblox_studios"):
        binfile(name, 'echo UNAUTHORIZED_BRIDGE >> "$STUB_LOG"; exit 99')

    def stop(state, stop_exit, changed=0):
        for f in (log, count, ids):
            f.unlink(missing_ok=True)
        env = dict(os.environ, PATH=str(fake)+os.pathsep+"/usr/bin:/bin",
                   STUDIO_ID="stub-private", TT_EXPECT_PLACE_ID="123", TT_EXPECT_GAME_ID="44",
                   TT_EXPERIENCE="SubmarineV12", TT_SUBMARINE_QA="0", SKIP_SKY="0",
                   STUB_LOG=str(log), STUB_COUNT=str(count), STUB_IDS=str(ids),
                   STUB_STATE=state, STUB_STOP_EXIT=str(stop_exit), STUB_BAD_ID=str(changed))
        result = subprocess.run(["bash", str(ROOT/"tools/sync_storm_ocean.sh"), "stop"],
                                env=env, capture_output=True, text=True, timeout=12)
        calls = log.read_text().splitlines()
        assert "STOP --studio-id stub-private --no-is-start" in calls
        assert not any("UNAUTHORIZED" in call for call in calls), calls
        assert len([x for x in calls if x.startswith("STOP")]) == 1
        return result, calls

    result, calls = stop("run", 7)
    assert result.returncode != 0, "failed stop + still Play must never report success"
    assert "Edit" in result.stdout and "7" in result.stdout, result.stdout
    assert calls.count("POLL") == 25, calls
    result, calls = stop("edit", 7)
    assert result.returncode == 0 and calls.count("IDENTITY") == 2, (result.stdout, calls)
    assert calls.count("POLL") == 1
    result, calls = stop("unreachable", 0)
    assert result.returncode != 0 and calls.count("POLL") == 25, (result.stdout, calls)
    result, calls = stop("delayed", 0)
    assert result.returncode == 0 and calls.count("POLL") == 3 and calls.count("IDENTITY") == 2
    result, calls = stop("edit", 0, changed=1)
    assert result.returncode == 2 and calls.count("IDENTITY") == 2, (result.stdout, calls)
    assert "identity changed" in result.stdout.lower()

print("PASS actual private stop wrapper: failed-running, already-Edit, unreachable, delayed-Edit, identity changed (local stubs only)")
