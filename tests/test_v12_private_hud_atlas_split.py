"""Count actual default client data and round-trip an explicit, never-deployed private QA XML copy."""
import importlib.util
import json
import sys
import tempfile
import xml.etree.ElementTree as ET
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
REV = ROOT
if len(sys.argv) == 2:
    REV = Path(sys.argv[1]).resolve()
def module(path):
    sp = importlib.util.spec_from_file_location(path.stem, path)
    mod = importlib.util.module_from_spec(sp)
    sp.loader.exec_module(mod)
    return mod

helper = module(ROOT / "tools/prepare_private_hud_raster_place.py")
validate = module(ROOT / "tools/check_v12_deployment.py")
rows = json.loads((ROOT / "tools/v12_deployment_manifest.json").read_bytes())["sources"]
atlas = {r["source"].split("/")[-1][:-5]:r for r in rows if r["source"].startswith("src/overhaul_ui/HudAtlas")}
assert set(atlas) == set(helper.NAMES) | {"HudAtlasManifest"}
removed = 0
for n in helper.NAMES:
    r = atlas[n]; expected = f"game.ServerScriptService.OverhaulWorldServer.{n}"
    assert r["destination"] == expected and r["class"] == "ModuleScript"
    assert validate.expected_slots(r["source"]) == {(expected, "ModuleScript")}
    removed += (REV / r["source"]).stat().st_size
assert removed > 440_000
manifest = atlas["HudAtlasManifest"]
assert manifest["destination"] == "game.ReplicatedStorage.OverhaulUI.HudAtlasManifest"
root = ET.Element("roblox", {"version":"4"})
def node(parent, klass, name):
    o = ET.SubElement(parent, "Item", {"class":klass}); props = ET.SubElement(o, "Properties")
    ET.SubElement(props, "string", {"name":"Name"}).text = name
    return o
server = node(node(root,"ServerScriptService","ServerScriptService"),"Folder","OverhaulWorldServer")
shared = node(node(root,"ReplicatedStorage","ReplicatedStorage"),"Folder","OverhaulUI")
node(shared, "ModuleScript", "HudAtlasManifest")
for n in helper.NAMES:
    o = node(server, "ModuleScript", n)
    ET.SubElement(o.find("Properties"), "ProtectedString", {"name":"Source"}).text = (REV / atlas[n]["source"]).read_text(encoding="utf-8")
def blocked(fn):
    try: fn()
    except (ValueError, FileExistsError): return
    raise AssertionError("Unsafe private fixture path or source accepted")
with tempfile.TemporaryDirectory() as td:
    td = Path(td); orig = td/"clean.rbxlx"; dest = td/"test.private-hud-qa.rbxlx"; broken=td/"bad.rbxlx"
    raw=ET.tostring(root);orig.write_bytes(raw)
    helper.prepare(orig,dest,REV)
    reopen = ET.parse(dest).getroot()
    s = helper.unique_child(helper.service(reopen,"ReplicatedStorage"),"OverhaulUI","Folder")
    ss = helper.unique_child(helper.service(reopen,"ServerScriptService"),"OverhaulWorldServer","Folder")
    for n in helper.NAMES:
        path = "Properties/ProtectedString[@name='Source']"
        assert helper.unique_child(s,n,"ModuleScript").findtext(path)==helper.unique_child(ss,n,"ModuleScript").findtext(path)==(REV/atlas[n]["source"]).read_text(encoding="utf-8")
    assert orig.read_bytes()==raw
    blocked(lambda:helper.prepare(orig,orig,REV));blocked(lambda:helper.prepare(orig,dest,REV))
    blocked(lambda:helper.prepare(orig,td/"not-private.rbxlx",REV))
    helper.unique_child(server,helper.NAMES[-1],"ModuleScript").find("Properties/ProtectedString").text="other"
    ET.ElementTree(root).write(broken)
    new=td/"bad.private-hud-qa.rbxlx";blocked(lambda:helper.prepare(broken,new,REV));assert not new.exists()
print("PASS nine exact offline private atlas modules; bytes removed from default replicated source:", removed)
