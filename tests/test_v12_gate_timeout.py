"""Actual shell runner regression: no unbounded fallback, real timeout and fail-closed preflight."""
import os
from pathlib import Path
import subprocess
import tempfile
import time
from helpers.isolated_bridge_shell import bash_path, clean_env, write_stub

ROOT = Path(__file__).resolve().parents[1]
HELPER = ROOT / "tools/v12_gate_timeout.sh"
bash = bash_path()
env = clean_env(os.environ)
def run(body, *args, timeout=12):
    return subprocess.run([bash,"--noprofile","--norc","-c",
                           'source "$1" || exit 99\n'+body,"fixture",HELPER.as_posix(),*args],
                          env=env,capture_output=True,text=True,timeout=timeout)

# Reproduces the former missing-runner silent success without actually
# executing a child: the marker must never appear in output.
result = run('TIMEOUT_BIN=""; run_with_timeout 0.05 /usr/bin/printf SHOULD_NOT_RUN; printf "status=%s" "$?"')
assert result.returncode==0 and result.stdout=="status=125" and "command was not run" in result.stderr
with tempfile.TemporaryDirectory() as tmp:
    fake=Path(tmp)/"timeout"
    write_stub(fake,'printf "%s\\n" "Windows-like delay utility (not a command supervisor)"')
    result=run('is_gnu_timeout "$2"; s=$?; test "$s" -ne 0',fake.as_posix())
    assert result.returncode==0,"unrelated timeout utility incorrectly qualified"

result=run('''
TIMEOUT_BIN="$(find_gnu_timeout)" || exit 88
run_with_timeout 2 /usr/bin/printf OK || exit 89
for v in 0 0.0 -1 inf nan 1m nope; do
  if valid_timeout_seconds "$v"; then exit 90; fi
done
valid_timeout_seconds 300 && valid_timeout_seconds 0.05 && valid_timeout_seconds .5
''')
assert result.returncode==0 and result.stdout=="OK",result
result=run("TIMEOUT_BIN=\"$(find_gnu_timeout)\"; run_with_timeout 2 /usr/bin/bash -c 'exit 7'; printf 'status=%s' \"$?\"")
assert result.returncode==0 and result.stdout=="status=7", "ordinary child nonzero status must be preserved"
result=run('TIMEOUT_BIN="$(find_gnu_timeout)"; run_with_timeout 0 /usr/bin/printf SHOULD_NOT_RUN; printf "status=%s" "$?"')
assert result.returncode==0 and result.stdout=="status=125"
t=time.monotonic()
result=run('TIMEOUT_BIN="$(find_gnu_timeout)" || exit 88; run_with_timeout 0.05 /usr/bin/sleep 1; printf "status=%s" "$?"')
elapsed=time.monotonic()-t
assert result.returncode==0 and result.stdout=="status=124" and elapsed<8,(result,elapsed)
# POSIX negative independently verifies hard-stop instead of a first-signal
# timeout that can be ignored indefinitely. No native process groups claimed.
if os.name!="nt":
    t=time.monotonic()
    result=run("""TIMEOUT_BIN="$(find_gnu_timeout)" || exit 88
run_with_timeout 0.05 /usr/bin/bash -c 'trap "" TERM; exec /usr/bin/sleep 25'
printf "status=%s" "$?"
""",timeout=12)
    elapsed=time.monotonic()-t
    assert result.returncode==0 and result.stdout in ("status=137","status=124") and elapsed<11,(result,elapsed)
    print(f"PASS actual POSIX hard-stop after ignored TERM in {elapsed:.3f}s")
print("PASS compatible timeout runner, invalid budgets, wrong utility, normal success, actual timeout and missing-runner no-execution")
