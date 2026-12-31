#!/usr/bin/env python3
"""Read-only combined local V1.2 VFX manifest / raw PNG / runtime key audit."""
import argparse, hashlib, importlib.util, json, re
from pathlib import Path
from PIL import Image

ROOT=Path(__file__).resolve().parents[1]
MANIFESTS=(
 "assets/models/overhaul_world/vfx_textures/vfx_manifest.json",
 "assets/models/overhaul_world/vfx_textures/submarine_motion_vfx_manifest.json",
 "assets/models/overhaul_world/creature_vfx_textures/creature_vfx_manifest.json",
)
DOMAINS=("overhaul_world","submarine","subcapture")
PATTERN=re.compile(r'"((?:FX_|WaterSurface_)[A-Za-z0-9_]+)"')
def inspect(root,require_geometry=False):
    rows={}
    checks=0
    def check(ok,message):
        nonlocal checks
        checks+=1
        if not ok:raise ValueError(message)
    for rel in MANIFESTS:
        p=root/rel
        doc=json.loads(p.read_text())
        check(isinstance(doc.get("Files"),dict)and doc["Files"],rel+" manifest file table")
        for key,row in doc["Files"].items():
            path=p.parent/row["File"]
            check(key not in rows,"duplicate logical texture "+key)
            check(path.name==row["File"] and path.suffix==".png" and path.resolve().is_relative_to(p.parent.resolve()),"unsafe texture path "+key)
            data=path.read_bytes()
            check(data.startswith(b"\x89PNG\r\n\x1a\n") and hashlib.sha256(data).hexdigest()==row["SHA256"] and len(data)==row["Bytes"],"actual raw/hash/size mismatch "+key)
            with Image.open(path) as im:
                im.load();w,h=im.size
                check(im.format=="PNG" and im.mode=="RGBA"and [w,h]==row["Size"],"actual image layout mismatch "+key)
                check(w<=1024 and h<=1024 and w>0 and h>0,"over-budget dimension "+key)
                min_alpha,max_alpha=im.getchannel("A").getextrema()
                check(min_alpha<max_alpha and max_alpha>20,"missing actual alpha contrast "+key)
            check(row["TemplatePath"]=="TempestTide.V12.Templates.VFX."+key,"wrong canonical path "+key)
            check(row["RobloxAssetId"] is None,"source manifest must not claim registration "+key)
            rows[key]={"File":path.relative_to(root).as_posix(),"Manifest":rel,
                       "SHA256":row["SHA256"],"Size":[w,h],"RawPNGBytes":len(data),
                       "DecodedRGBABytes":w*h*4,"RobloxAssetId":None,"TemplatePath":row["TemplatePath"],
                       "MinAlpha":min_alpha,"MaxAlpha":max_alpha}
            if "Grid" in row:rows[key]["Grid"]=row["Grid"]
    refs={}
    for domain in DOMAINS:
        for p in (root/"src"/domain).glob("*.luau"):
            for key in PATTERN.findall(p.read_text()):
                refs.setdefault(key,set()).add(p.relative_to(root).as_posix())
    runtime=[]
    geometry=[]
    for key,sources in sorted(refs.items()):
        if key in rows:
            runtime.append({"Key":key,"Source":sorted(sources),"TextureKeys":[key]})
        elif key+"_4x4" in rows and key+"_Static" in rows:
            runtime.append({"Key":key,"Source":sorted(sources),"TextureKeys":[key+"_4x4",key+"_Static"]})
        else:
            # Geometry templates intentionally separate from texture IDs.
            path=root/"assets/models/overhaul_world"/(key+".glb")
            # The published source-only branch retains exact verified art
            # bounds, while actual final geometry is imported separately.
            # Never mislabel a missing raw GLB as a texture or native proof.
            bounds=(root/"src/overhaul_world/WorldArtBounds.luau").read_text()
            check(bool(re.search(r"\bBounds\."+re.escape(key)+r"\s*=",bounds)),"runtime VFX key lacks declared authored geometry "+key)
            if require_geometry:check(path.is_file(),"required raw geometry missing "+key)
            geometry.append({"Key":key,"Source":sorted(sources),"File":path.relative_to(root).as_posix(),"LocalRawGLBPresent":path.is_file()})
    # Raw geometry requires the original exact six metadata rows, source
    # provenance, both LODs and actual vertex/index bounds; naming alone is
    # not proof. The other world assets remain a distinct native import gate.
    geo_root=root/"assets/models/overhaul_world"
    geometry_manifest=geo_root/"vfx_geometry_manifest.json"
    geometry_assets={}
    if geometry_manifest.is_file():
        gm=json.loads(geometry_manifest.read_text())
        expected={r["Key"]+suffix for r in geometry for suffix in ("","_LOD1")}
        check(set(gm["Assets"])==set(gm["Verification"])==expected,"exact selected existing VFX geometry rows")
        generator=geo_root/gm["OriginalGenerator"]["Path"]
        check(hashlib.sha256(generator.read_bytes()).hexdigest()==gm["OriginalGenerator"]["SHA256"],"actual original geometry author source hash")
        spec=importlib.util.spec_from_file_location("native_vfx_geometry",root/"tools/audit_v12_native_assets.py")
        native=importlib.util.module_from_spec(spec);spec.loader.exec_module(native)
        for key,row in gm["Assets"].items():
            path=geo_root/row["File"];data=path.read_bytes()
            check(row["File"]==key+".glb"and row["Template"]==key and row["RobloxAssetId"] is None,"exact unregistered geometry identity "+key)
            check(len(data)==row["Bytes"]==gm["Verification"][key]["Bytes"]and hashlib.sha256(data).hexdigest()==gm["Verification"][key]["SHA256"],"actual original GLB hash "+key)
            result=native.GLB(path).geometry()
            check(result["triangles"]==row["Triangles"]and result["meshLeaves"]==row["Meshes"],"geometry triangle/mesh metadata "+key)
            lo,hi=row["BoundsBlender"]
            expected_bounds=[[lo[0],lo[2],-hi[1]],[hi[0],hi[2],-lo[1]]]
            error=max(abs(a-b)for r,q in zip(result["worldBounds"],expected_bounds)for a,b in zip(r,q))
            check(error<=.0001,"geometry axis/bounds mismatch "+key)
            geometry_assets[key]={"File":path.relative_to(root).as_posix(),"SHA256":result["sha256"],"Triangles":result["triangles"],
                                  "Meshes":result["meshLeaves"],"BoundsGLTF":result["worldBounds"],"MaxBoundsErrorStuds":error,"RobloxAssetId":None}
        check(set(geometry_assets)==expected,"all existing water FX hero and LOD assets verified")
    elif require_geometry:raise ValueError("Missing exact VFX geometry provenance subset")
    consumed={k for ref in runtime for k in ref["TextureKeys"]}
    return {"Status":"PASS","Checks":checks,"TextureCount":len(rows),"RawPNGBytes":sum(r["RawPNGBytes"] for r in rows.values()),
            "DecodedRGBABytes":sum(r["DecodedRGBABytes"] for r in rows.values()),
            "TextureKeys":dict(sorted(rows.items())),"RuntimeTextureReferences":runtime,"ExistingGeometryReferences":geometry,"ExistingGeometryAssets":geometry_assets,
            "NotYetReferenced":sorted(set(rows)-consumed),
            "Caveat":"Local source PNG and runtime-name verification only, no Roblox upload IDs, moderation, native rendering or GPU residency claim."}

def main():
    a=argparse.ArgumentParser(description=__doc__);a.add_argument("--root",type=Path,default=ROOT);a.add_argument("--output",type=Path);a.add_argument("--require-geometry",action="store_true",help="full authorized art folder only");args=a.parse_args()
    report=inspect(args.root.resolve(),args.require_geometry)
    if args.output:args.output.write_text(json.dumps(report,indent=2)+"\n")
    print("PASS",report["TextureCount"],"actual VFX textures,",report["Checks"],"checks,",report["RawPNGBytes"],"PNG bytes,",report["DecodedRGBABytes"],"decoded RGBA bytes; unregistered, untested native")
    print("Exact runtime texture keys accounted; optional unreferenced:",report["NotYetReferenced"])
    print("Verified existing raw geometry including LOD variants:",len(report["ExistingGeometryAssets"]))
if __name__=="__main__":main()
