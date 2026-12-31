"""Run shell-wrapper fixtures without real bridge tooling or symlink privileges."""
import os
from pathlib import Path
import shutil
import subprocess
import sys

def write_stub(path, body):
    path.write_text("#!/bin/sh\n"+body+"\n", encoding="utf-8", newline="\n")
    path.chmod(0o755)

def mock_python(directory):
    # Git Bash can execute .exe via a native forward-slash path. Preserve
    # arguments; no symlinks needed on Windows and no system Python fallback.
    write_stub(directory / "python", 'exec "$TT_FIXTURE_PYTHON" "$@"')

def clean_env(env):
    ignored = {"BASH_ENV", "ENV", "CDPATH", "SHELLOPTS", "BASHOPTS",
               "MSYS2_ARG_CONV_EXCL", "MSYS2_ENV_CONV_EXCL"}
    return {k:v for k,v in env.items() if k not in ignored and not k.startswith("BASH_FUNC_")}


def bash_path():
    candidates = []
    if os.name == "nt":
        for var in ("ProgramFiles", "ProgramFiles(x86)", "LOCALAPPDATA"):
            base = os.environ.get(var)
            if base:
                candidates += [Path(base)/"Git/bin/bash.exe",Path(base)/"Programs/Git/bin/bash.exe"]
    found = shutil.which("bash")
    if found:
        system = Path(os.environ.get("SystemRoot", "C:/Windows"))
        candidate = Path(found)
        if os.name != "nt" or not candidate.resolve().is_relative_to(system.resolve()):
            candidates.append(candidate)
    for candidate in candidates:
        if not candidate.is_file():
            continue
        try:
            probe = subprocess.run([str(candidate), "--noprofile", "--norc", "-c",
                                    "/usr/bin/uname -s"], env=clean_env(os.environ),
                                   capture_output=True, text=True, timeout=10)
        except (OSError, subprocess.TimeoutExpired):
            continue
        if probe.returncode == 0 and (os.name != "nt" or probe.stdout.startswith(("MINGW", "MSYS"))):
            return str(candidate)
    raise RuntimeError("A native Bash (Git Bash on Windows) is required for isolated wrapper fixtures")

def run_wrapper(script, fake, env, args=(), timeout=12):
    # Keep the host PATH only to locate Bash itself. Set the child POSIX path
    # inside Bash using a real POSIX separator on every OS. A fixture stub
    # must exist for every bridge entrypoint before any script is evaluated.
    bridges=("execute_luau", "list_roblox_studios", "start_stop_play", "get_studio_state", "multi_edit")
    assert all((fake / ("mcp__roblox_studio_"+n)).is_file() for n in bridges)
    child = clean_env(env)
    child["PATH"] = os.environ["PATH"]
    child["TT_FIXTURE_PYTHON"] = Path(sys.executable).as_posix()
    child["TT_FIXTURE_BIN"] = fake.resolve().as_posix()
    child["TT_FIXTURE_SCRIPT"] = script.resolve().as_posix()
    # Convert only the fake bin path on MSYS; all executable resolution is
    # isolated, no host-specific directories and no real Studio bridge.
    wrapper = '''
set -eu
case "$(/usr/bin/uname -s)" in MINGW*|MSYS*) fake="$(/usr/bin/cygpath -u "$TT_FIXTURE_BIN")";; *) fake="$TT_FIXTURE_BIN";; esac
export PATH="$fake:/usr/bin:/bin"
for cmd in execute_luau list_roblox_studios start_stop_play get_studio_state multi_edit; do
    test "$(command -v "mcp__roblox_studio_$cmd")" = "$fake/mcp__roblox_studio_$cmd"
done
exec /usr/bin/bash --noprofile --norc "$TT_FIXTURE_SCRIPT" "$@"
'''
    return subprocess.run([bash_path(),"--noprofile","--norc","-c",wrapper,"fixture",*args],
                          env=child,capture_output=True,text=True,timeout=timeout)

def native_log_path(value):
    # Git Bash /tmp points to Windows temp and writes shell-form absolute
    # paths. Convert a fixture log path back before checking deletion.
    if os.name == "nt" and value.startswith("/"):
        result=subprocess.run([bash_path(),"--noprofile","--norc","-c",'/usr/bin/cygpath -w "$1"',"fixture",value], env=clean_env(os.environ),
                              check=True,capture_output=True,text=True,timeout=10)
        return Path(result.stdout.strip())
    return Path(value)
