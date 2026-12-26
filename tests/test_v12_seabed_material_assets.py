"""Exact material-only neutral seabed derivative proof; no Blender/Studio."""
import copy, hashlib, importlib.util, json, re, struct
from pathlib import Path
ROOT=Path(__file__).resolve().parents[1]
A=ROOT/"assets/models/overhaul_world"
registry=json.loads((A/"seabed_native_import_registry.json").read_text())
p=A/"seabed_material_refit_manifest.json"
sha=lambda b:hashlib.sha256(b).hexdigest()
assert sha(p.read_bytes())==registry["SourceProofSHA256"]
assert sha((A/"source/recolor_seabed_materials.py").read_bytes())==registry["SourceGeneratorSHA256"]
source=json.loads(p.read_text())
expected={f"HabitatFloor_{site}{suffix}" for site in ("SunlitShelf","Rootmaze","DeepGrotto","SaltglassReach") for suffix in ("","_LOD1")}
assert set(registry["Assets"])==set(source["Assets"])==expected
checks=3
def ck(ok,msg):
    global checks
    checks+=1
    assert ok,msg
def glb(path):
    data=path.read_bytes()
    magic,version,size=struct.unpack_from("<4sII",data)
    ck(magic==b"glTF" and version==2 and size==len(data),"valid GLB")
    n,t=struct.unpack_from("<I4s",data,12);ck(t==b"JSON","JSON")
    doc=json.loads(data[20:20+n]);raw=data[20+n:]
    nb,t=struct.unpack_from("<I4s",raw);ck(t==b"BIN\x00" and len(raw)==nb+8,"actual BIN")
    return data,doc,raw
def masked(doc):
    d=copy.deepcopy(doc)
    for ma in d["materials"]:ma["pbrMetallicRoughness"]["baseColorFactor"]="MASK_ONLY_BASE_COLOR_FACTOR"
    return sha(json.dumps(d,sort_keys=True,separators=(",",":")).encode())
def srgb(v):return int(round(255*(12.92*v if v<=.0031308 else 1.055*v**(1/2.4)-.055)))
spec=importlib.util.spec_from_file_location("native",ROOT/"tools/audit_v12_native_assets.py")
native=importlib.util.module_from_spec(spec);spec.loader.exec_module(native)
source_bounds=(ROOT/"src/overhaul_world/WorldArtBounds.luau").read_text()
for key,row in registry["Assets"].items():
    raw=source["Assets"][key]
    ck(row["SourceSHA256"]==raw["SourceSHA256"]and row["OutputSHA256"]==raw["OutputSHA256"]and raw["GeometryBytesPreserved"]and raw["ExactAllOtherJSONPreserved"],key+" actual before/after source proof")
    data,doc,binary=glb(ROOT/row["File"])
    ck(row["File"]=="assets/models/overhaul_world/"+key+".glb"and row["TemplatePath"]=="TempestTide.V12.Templates.World."+key and row["RobloxAssetId"] is None,key+" actual import path not uploaded")
    ck(sha(data)==row["OutputSHA256"]and len(data)==row["Bytes"],key+" exact derivative raw hash")
    ck(sha(binary)==row["IdenticalBinaryChunkSHA256"]==raw["IdenticalBinaryChunkSHA256"],key+" unchanged geometry BIN")
    ck(masked(doc)==row["NonColorGLBJSONSHA256"],key+" all non-color JSON identical to original")
    ck(set(row["Materials"])=={m["name"] for m in doc["materials"]},key+" material slots unchanged")
    for m in doc["materials"]:
        meta=row["Materials"][m["name"]];factor=m["pbrMetallicRoughness"]["baseColorFactor"]
        ck(factor==meta["AfterFactor"] and factor!=meta["BeforeFactor"],key+" exact approved changed PBR factor")
        palette="#%02X%02X%02X"%tuple(srgb(x)for x in factor[:3]);ck(palette==meta["AfterSRGB"]==raw["Materials"][m["name"]]["AfterSRGB"],key+" exact approved neutral color")
        r,g,b=(srgb(x)for x in factor[:3]);ck(max(r,g,b)-min(r,g,b)<=50 and not (g>r+18 and g>b+12),key+" not saturated green bed")
    q=native.GLB(ROOT/row["File"]).geometry();old=row["OriginalArtMetadata"]
    ck(q["triangles"]==old["Triangles"]==raw["Triangles"]and q["meshLeaves"]==old["Meshes"],key+" triangle and mesh count unchanged")
    lo,hi=old["BoundsBlender"];bounds=[[lo[0],lo[2],-hi[1]],[hi[0],hi[2],-lo[1]]]
    ck(max(abs(a-b)for r,s in zip(q["worldBounds"],bounds)for a,b in zip(r,s))<.0001,key+" bounds/axis unchanged")
    ck(bool(re.search(r"b\.Stats\."+re.escape(key)+r"=\{Triangles="+str(old["Triangles"])+r",Meshes="+str(old["Meshes"])+r",Bytes="+str(len(data))+r"\}",source_bounds)),key+" metadata exact updated raw bytes only")
print("V12 neutral seabed material-only raw asset proof:",checks,"checks across eight exact hero/LOD GLBs; native import pending")
