"""Actual Lune binary/XML serialization tests for the read-only marker check."""
import hashlib
import importlib.util
import json
import os
from pathlib import Path
import shutil
import subprocess
import sys
import tempfile

ROOT=Path(__file__).resolve().parents[1]
TOOL=ROOT/"tools/check_private_saved_experience.py"
spec=importlib.util.spec_from_file_location("saved_experience", TOOL)
d=importlib.util.module_from_spec(spec);spec.loader.exec_module(d)
lune=os.environ.get("LUNE_BIN") or shutil.which("lune")
assert lune, "Run through tools/validate.sh or set LUNE_BIN to exact Lune 0.11.0"

GEN=r'''
local fs=require("@lune/fs")
local rb=require("@lune/roblox")
local function place(name,marker,xml,variant)
    local dm=rb.Instance.new("DataModel")
    if variant~="missing" then
        local ws=rb.Instance.new("Workspace")
        ws.Name="Workspace"; ws.Parent=dm
        if marker~=nil then ws:SetAttribute("TT_GameplayExperience",marker) end
    end
    if variant=="ambiguous" then
        local folder=rb.Instance.new("Folder")
        folder.Name="Workspace"; folder.Parent=dm
    end
    -- This benign fixture contains no game code or native assets.
    fs.writeFile(name,rb.serializePlace(dm,xml))
end
place("verified.rbxlx","SubmarineV12",true)
place("verified.rbxl","SubmarineV12",false)
place("unset.rbxlx",nil,true)
place("wrong.rbxl","Legacy",false)
place("boolean.rbxlx",true,true)
place("ambiguous.rbxlx","SubmarineV12",true,"ambiguous")
place("missing.rbxlx",nil,true,"missing")
'''

with tempfile.TemporaryDirectory(prefix="private marker fixture ") as tmp:
    p=Path(tmp);g=p/"generate.luau";g.write_text(GEN,encoding="utf-8")
    subprocess.run([lune,"run",str(g)],cwd=p,check=True,capture_output=True,timeout=30)
    (p/"corrupt.rbxlx").write_bytes(b"not a Roblox file")
    (p/"wrong.rbxmx").write_bytes((p/"verified.rbxlx").read_bytes())
    snapshots={f.name:hashlib.sha256(f.read_bytes()).hexdigest() for f in p.iterdir()}
    cases={
        "verified.rbxlx":"VerifiedSerializedMarker","verified.rbxl":"VerifiedSerializedMarker",
        "unset.rbxlx":"MissingOrWrongSerializedMarker","wrong.rbxl":"MissingOrWrongSerializedMarker",
        "boolean.rbxlx":"MissingOrWrongSerializedMarker",
        "ambiguous.rbxlx":"MissingOrAmbiguousWorkspace","missing.rbxlx":"MissingOrAmbiguousWorkspace",
        "corrupt.rbxlx":"InvalidSerializedPlace",
    }
    for name,code in cases.items():
        receipt=d.verify(p/name,lune,snapshots[name])
        assert receipt["Code"]==code,(name,receipt)
        assert receipt["SerializedMarkerVerified"]==(code=="VerifiedSerializedMarker")
        assert receipt["OriginalPlaceFileUnchanged"] and receipt["ExpectedDigestSpecified"]
        assert not receipt["NativeStudioVerified"] and not receipt["NativePlaceIdentityVerified"] and not receipt["PlaceScriptExecuted"]
    for f,sha in [("verified.rbxlx","0"*64),("verified.rbxlx","invalid"),("wrong.rbxmx",None)]:
        try:
            d.verify(p/f,lune,sha)
        except ValueError:
            pass
        else:
            raise AssertionError("unverified source identity or extension accepted")
    command=[sys.executable,str(TOOL),str(p/"verified.rbxlx"),"--lune",lune]
    result=subprocess.run(command,capture_output=True,text=True,timeout=30)
    assert result.returncode==0 and json.loads(result.stdout)["SerializedMarkerVerified"],result.stderr
    command[2]=str(p/"unset.rbxlx")
    result=subprocess.run(command,capture_output=True,text=True,timeout=30)
    assert result.returncode==1 and not json.loads(result.stdout)["SerializedMarkerVerified"],result.stderr
    assert snapshots=={f.name:hashlib.sha256(f.read_bytes()).hexdigest() for f in p.iterdir()}, "fixture bytes changed"
print("PASS read-only private serialized marker: XML/binary, missing/wrong/type, ambiguous/missing Workspace, malformed and digest negatives; no file changes or native claims")
