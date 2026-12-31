#!/usr/bin/env python3
"""Read a saved local Roblox place and check its serialized V1.2 marker.

This is a source-file check only. It never opens Studio, runs place scripts,
changes the file, starts Play, verifies a native PlaceId or GameId, or publishes.
"""
import argparse
import hashlib
import json
from pathlib import Path
import re
import subprocess
import tempfile

MAX_FILE_BYTES = 512 * 1024 * 1024
EXPECTED_VERSION = "lune 0.11.0"

READ_MARKER = r'''
local fs = require("@lune/fs")
local rb = require("@lune/roblox")
local serde = require("@lune/serde")
local process = require("@lune/process")
local raw = fs.readFile(process.args[1])
local result = {SHA256=serde.hash("sha256",raw), Bytes=#raw,
    SerializedMarkerVerified=false, Code="InvalidSerializedPlace"}
local ok, dm = pcall(rb.deserializePlace,raw)
if ok and dm and dm.ClassName == "DataModel" then
    local matches = 0
    local workspace = nil
    for _,child in ipairs(dm:GetChildren()) do
        if child.ClassName == "Workspace" or child.Name == "Workspace" then
            matches += 1
            if child.ClassName == "Workspace" and child.Name == "Workspace" then
                workspace = child
            end
        end
    end
    if matches ~= 1 or not workspace then
        result.Code = "MissingOrAmbiguousWorkspace"
    else
        local marker = workspace:GetAttribute("TT_GameplayExperience")
        if type(marker) == "string" and marker == "SubmarineV12" then
            result.SerializedMarkerVerified = true
            result.Code = "VerifiedSerializedMarker"
        else
            result.Code = "MissingOrWrongSerializedMarker"
        end
    end
end
print(serde.encode("json",result))
'''

CODES = {
    "InvalidSerializedPlace",
    "MissingOrAmbiguousWorkspace",
    "MissingOrWrongSerializedMarker",
    "VerifiedSerializedMarker",
}


def file_identity(path):
    size = path.stat().st_size
    if not path.is_file() or not 0 < size <= MAX_FILE_BYTES:
        raise ValueError("Expected a nonempty local place file of at most 512 MiB")
    with path.open("rb") as stream:
        digest = hashlib.file_digest(stream, "sha256").hexdigest()
    return size, digest


def verify(place, lune, expected_sha256=None):
    path = Path(place).resolve(strict=True)
    if path.suffix.lower() not in {".rbxl", ".rbxlx"}:
        raise ValueError("Choose a saved local .rbxl or .rbxlx place, not a model")
    size, digest = file_identity(path)
    if expected_sha256 is not None:
        if not re.fullmatch(r"[0-9a-fA-F]{64}", expected_sha256):
            raise ValueError("Expected SHA-256 must be a 64-digit hex digest")
        if digest != expected_sha256.lower():
            raise ValueError("Saved file identity does not match the supplied SHA-256")
    version = subprocess.run([lune, "--version"], capture_output=True, text=True, timeout=15)
    if version.returncode or version.stdout.strip() != EXPECTED_VERSION:
        raise ValueError("Require the pinned Lune 0.11.0 executable")
    with tempfile.TemporaryDirectory(prefix="saved-place-marker-") as tmp:
        script = Path(tmp) / "read_marker.luau"
        script.write_text(READ_MARKER, encoding="utf-8")
        result = subprocess.run([lune, "run", str(script), str(path)],
                                cwd=tmp, capture_output=True, text=True,
                                encoding="utf-8", errors="replace", timeout=90)
        if result.returncode:
            # Do not expose arbitrary deserializer errors or place data in chat.
            raise ValueError("Unable to read serialized place marker")
        try:
            receipt = json.loads(result.stdout)
        except (ValueError, TypeError) as error:
            raise ValueError("Unrecognized serialized marker reader result") from error
    if (not isinstance(receipt,dict) or set(receipt) != {"SHA256","Bytes","SerializedMarkerVerified","Code"}
            or receipt["SHA256"] != digest or type(receipt["Bytes"]) is not int or receipt["Bytes"] != size
            or type(receipt["SerializedMarkerVerified"]) is not bool or receipt["Code"] not in CODES
            or receipt["SerializedMarkerVerified"] != (receipt["Code"] == "VerifiedSerializedMarker")
            or file_identity(path) != (size,digest)):
        raise ValueError("Saved-place readback identity or result could not be verified")
    return {**receipt, "ExpectedDigestSpecified":expected_sha256 is not None,
            "SerializedFileOnly":True, "NativeStudioVerified":False,
            "NativePlaceIdentityVerified":False, "PlaceScriptExecuted":False,
            "OriginalPlaceFileUnchanged":True}


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("place", type=Path)
    parser.add_argument("--lune", required=True, help="exact native Lune 0.11.0 path")
    parser.add_argument("--expected-sha256", help="optional independently known saved file identity")
    args = parser.parse_args()
    try:
        receipt = verify(args.place, args.lune, args.expected_sha256)
    except (ValueError,OSError,subprocess.SubprocessError) as error:
        parser.exit(1,f"Serialized marker verification failed: {error}\n")
    print(json.dumps(receipt,indent=2))
    return 0 if receipt["SerializedMarkerVerified"] else 1


if __name__=="__main__":
    raise SystemExit(main())
