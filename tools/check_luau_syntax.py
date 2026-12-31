#!/usr/bin/env python3
"""Compile exactly the nonempty repo Luau inventory using Lune, fail closed."""
import argparse
import json
import os
from pathlib import Path
import subprocess
import tempfile

CHECK = """
local fs = require("@lune/fs")
local luau = require("@lune/luau")
local serde = require("@lune/serde")
local process = require("@lune/process")
local files = serde.decode("json", fs.readFile(process.args[1]))
assert(type(files) == "table" and #files > 0, "empty Luau inventory")
local failures = 0
for _, path in ipairs(files) do
    local okRead, source = pcall(fs.readFile, path)
    if not okRead then
        print("FAIL: " .. path .. ": " .. tostring(source))
        failures += 1
    else
        local okCompile, err = pcall(luau.compile, source)
        if not okCompile then
            print("FAIL: " .. path .. ": " .. tostring(err))
            failures += 1
        end
    end
end
if failures > 0 then process.exit(1) end
print("compiled " .. #files .. " Luau files with no syntax errors")
"""

def inventory(root):
    files = []
    def onerror(error):
        raise error
    for group in ("src", "tests", "tools"):
        directory = root / group
        if not directory.is_dir():
            raise ValueError(f"Missing required Luau tree: {group}")
        selected = []
        for folder, dirs, names in os.walk(directory, onerror=onerror):
            for name in names:
                if name.endswith(".luau"):
                    selected.append((Path(folder) / name).relative_to(root).as_posix())
        if not selected:
            raise ValueError(f"Empty required Luau tree: {group}")
        files.extend(sorted(selected))
    return files

def compile_inventory(root, lune):
    files = inventory(root)
    with tempfile.TemporaryDirectory() as temp:
        temp = Path(temp)
        script = temp / "check_syntax.luau"
        manifest = temp / "syntax_inventory.json"
        script.write_text(CHECK, encoding="utf-8")
        manifest.write_text(json.dumps(files), encoding="utf-8")
        # Native Python launches native Lune: no MSYS argument conversion of
        # the repository root. All enumerated source paths are relative to cwd.
        result = subprocess.run([lune, "run", str(script), str(manifest)], cwd=root,
                                capture_output=True, text=True, encoding="utf-8", errors="replace")
        if result.stdout:
            print(result.stdout, end="")
        if result.stderr:
            print(result.stderr, end="")
        expected = f"compiled {len(files)} Luau files with no syntax errors"
        if result.returncode or result.stdout.strip() != expected:
            raise ValueError("Lune compile did not confirm the exact nonempty inventory")

if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--root", type=Path, default=Path.cwd())
    parser.add_argument("--lune", required=True)
    args = parser.parse_args()
    try:
        compile_inventory(args.root.resolve(), args.lune)
    except (ValueError, OSError) as error:
        parser.exit(1, f"FAIL Luau syntax: {error}\n")
