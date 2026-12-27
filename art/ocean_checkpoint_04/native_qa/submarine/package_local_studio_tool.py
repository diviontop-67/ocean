#!/usr/bin/env python3
"""Package exact inert ModuleScripts into a local Roblox XML model.
This creates no Roblox asset, plugin, publish or upload; there is no Script.
"""
import pathlib, xml.etree.ElementTree as E, hashlib,json
P=pathlib.Path(__file__).resolve().parent
sources=[P/"NativeSubmarineImportVerifier.luau",P/"SubmarineImportIndex.luau",*sorted(P.glob("ImportContract_*.luau"))]
assert len(sources)==10
doc=E.Element("roblox",{"version":"4"})
def item(parent,cls,num,name):
    o=E.SubElement(parent,"Item",{"class":cls,"referent":"RBX"+str(num)})
    props=E.SubElement(o,"Properties")
    E.SubElement(props,"string",{"name":"Name"}).text=name
    return o,props
folder,_=item(doc,"Folder",1,"TempestTideSubmarineImportTool")
rows=[]
for n,path in enumerate(sources,2):
    b=path.read_bytes();s=b.decode("utf-8");assert len(b)<100000
    m,props=item(folder,"ModuleScript",n,path.stem)
    E.SubElement(props,"ProtectedString",{"name":"Source"}).text=s
    rows.append({"Name":path.stem,"SHA256":hashlib.sha256(b).hexdigest(),"Bytes":len(b)})
out=P/"TempestTide_Submarine_NativeImportTool.rbxmx"
E.ElementTree(doc).write(out,encoding="utf-8",xml_declaration=False)
# Exact readback of XML source payload before handoff.
tree=E.parse(out);body=tree.getroot().find("Item");assert body.attrib["class"]=="Folder";mods=body.findall("Item")
assert len(mods)==len(rows)
for o,row in zip(mods,rows):
    assert o.attrib["class"]=="ModuleScript"
    assert o.find("Properties/string").text==row["Name"]
    payload=o.find("Properties/ProtectedString").text.encode("utf-8")
    assert hashlib.sha256(payload).hexdigest()==row["SHA256"]
report={"File":out.name,"Bytes":out.stat().st_size,"SHA256":hashlib.sha256(out.read_bytes()).hexdigest(),"ModuleCount":len(rows),"ExecutableScripts":0,"ModuleSources":rows}
(P/"local_studio_tool_package_manifest.json").write_text(json.dumps(report,indent=2)+"\n")
print(report["File"],report["Bytes"],report["SHA256"],"exact modules",len(rows))
