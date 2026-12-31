"""Actual Lune compiler coverage, missing/empty roots and lying subprocess checks."""
from pathlib import Path
import importlib.util
import os
import shutil
import subprocess
import tempfile
from unittest.mock import patch

ROOT=Path(__file__).resolve().parents[1]
spec=importlib.util.spec_from_file_location("syntax_inventory",ROOT/"tools/check_luau_syntax.py")
audit=importlib.util.module_from_spec(spec)
spec.loader.exec_module(audit)
lune=os.environ.get("LUNE_BIN") or shutil.which("lune")
assert lune, "Run via tools/validate.sh or set LUNE_BIN to the pinned Lune executable"
with tempfile.TemporaryDirectory(prefix="syntax with spaces ") as d:
    root=Path(d)
    def refused(label):
        try:
            audit.compile_inventory(root,lune)
        except (OSError,ValueError):
            return
        raise AssertionError(label+" was accepted")
    refused("missing trees")
    for name in ("src","tests","tools"):
        (root/name).mkdir()
    refused("empty trees")
    for name in ("src","tests","tools"):
        (root/name/"script.luau").write_text("return 1",encoding="utf-8")
    (root/"src"/"nested folder").mkdir()
    (root/"src"/"nested folder"/"fourth.luau").write_text("return 2",encoding="utf-8")
    assert audit.inventory(root)==["src/nested folder/fourth.luau","src/script.luau","tests/script.luau","tools/script.luau"]
    audit.compile_inventory(root,lune)
    with patch.object(audit.subprocess,"run",return_value=subprocess.CompletedProcess([],0,stdout="compiled 0 Luau files with no syntax errors\n",stderr="")):
        refused("lying zero-file success")
    with patch.object(audit.subprocess,"run",return_value=subprocess.CompletedProcess([],0,stdout="",stderr="")):
        refused("silent success")
    (root/"src"/"nested folder"/"fourth.luau").write_text("local broken = ",encoding="utf-8")
    refused("invalid nested file")
print("PASS actual syntax inventory, nonempty required roots, nested paths, compile failure and false-success guards")
