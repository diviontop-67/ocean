#!/usr/bin/env python3
"""Derive the source-only approved creature rest-pivot contract from exact checkpoint02 GLBs.
Never creates Roblox IDs or native verification attributes. --check is a byte-exact reproducibility gate.
"""
import argparse, hashlib, json, math, struct
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
BASE = ROOT / "art/ocean_checkpoint_02"
OUTPUT = ROOT / "src/subcapture/CreatureArtManifest.luau"

def digest(p): return hashlib.sha256(p.read_bytes()).hexdigest()

def glb_json(path):
    with path.open("rb") as f:
        magic, version, length = struct.unpack("<III", f.read(12))
        size, typ = struct.unpack("<II", f.read(8))
        assert magic == 0x46546c67 and version == 2 and length == path.stat().st_size and typ == 0x4e4f534a
        return json.loads(f.read(size))

def qrotate(q,v):
    x,y,z,w=q; a,b,c=v
    tx,ty,tz=2*(y*c-z*b),2*(z*a-x*c),2*(x*b-y*a)
    return (a+w*tx+y*tz-z*ty,b+w*ty+z*tx-x*tz,c+w*tz+x*ty-y*tx)

def qmul(a,b):
    x,y,z,w=a; X,Y,Z,W=b
    return (w*X+x*W+y*Z-z*Y,w*Y-x*Z+y*W+z*X,w*Z+x*Y-y*X+z*W,w*W-x*X-y*Y-z*Z)

def vec(a):return "V.new("+",".join(f"{float(x):.8f}" for x in a)+")"
def quoted(s):return json.dumps(s)
def build():
    ledger=json.loads((BASE/"MANIFEST.json").read_text())
    lookup={r["path"]:r for r in ledger["files"]}
    out=["--!nonstrict",
         "-- GENERATED from the exact reviewed checkpoint02 creature GLBs and Blender reimport proofs.",
         "-- Source evidence only; native import and per-template attestation are separate.",
         'local V=if script then Vector3 else require("@lune/roblox").Vector3',
         "local Rows={}"]
    paths=sorted((BASE/"creatures").glob("*/*.glb"))
    assert len(paths)==24
    for path in paths:
        key=path.stem; family=path.parent.name; row=lookup[path.relative_to(BASE).as_posix()]
        sha=digest(path); assert sha==row["sha256"]
        proof=BASE/"proof/creatures"/family/(key+"_Verification.json")
        info=json.loads(proof.read_text());assert info["sha256"]==sha and info["cleanBlenderReimport"] and not info["nativeStudioVerified"]
        d=glb_json(path);nodes=d["nodes"]; parents={idx:i for i,n in enumerate(nodes) for idx in n.get("children",[])}
        assert len(d["skins"])==1
        joints=set(d["skins"][0]["joints"])
        assert len(joints)==info["bone_count"]
        def posrot(i):
            n=nodes[i]
            assert "matrix" not in n and all(abs(x-1)<1e-6 for x in n.get("scale",[1,1,1]))
            p=n.get("translation",[0,0,0]);q=n.get("rotation",[0,0,0,1]);parent=parents.get(i)
            if parent is None:return tuple(p),tuple(q)
            pp,pq=posrot(parent); local=qrotate(pq,p)
            return tuple(a+b for a,b in zip(pp,local)),qmul(pq,q)
        dims=info["rest_dims_Blender_X_Y_Z"];mn=info["rest_min"];mx=info["rest_max"]
        # Blender +X nose/+Y port/+Z up -> glTF/Roblox +X nose/+Y up/-Z port.
        size=(dims[0],dims[2],dims[1]);center=((mn[0]+mx[0])/2,(mn[2]+mx[2])/2,-(mn[1]+mx[1])/2)
        mesh_names=sorted(n["name"] for n in nodes if "mesh" in n)
        assert len(mesh_names)==info["mesh_count"] and all(n.get("skin")==0 for n in nodes if "mesh" in n)
        assert len(mesh_names)<=2 and info["largest_mesh"]<20000
        out.append(f'Rows[{quoted(key)}]={{SHA={quoted(sha)},Family={quoted(family)},Size={vec(size)},Center={vec(center)},')
        out.append(" Meshes={"+",".join(quoted(n) for n in mesh_names)+"}, MeshBounds={")
        for node in sorted((n for n in nodes if "mesh" in n),key=lambda n:n["name"]):
            assert all(k not in node for k in ("translation","rotation","scale","matrix"))
            accessors=[d["accessors"][p["attributes"]["POSITION"]] for p in d["meshes"][node["mesh"]]["primitives"]]
            lo=[min(a["min"][i] for a in accessors) for i in range(3)]
            hi=[max(a["max"][i] for a in accessors) for i in range(3)]
            dims=[b-a for a,b in zip(lo,hi)]; midpoint=[(a+b)/2 for a,b in zip(lo,hi)]
            out.append(f'  [{quoted(node["name"])}]={{Size={vec(dims)},Center={vec(midpoint)}}},')
        out.append(" }, Joints={")
        for j in sorted(joints,key=lambda i:nodes[i]["name"]):
            name=nodes[j]["name"];parent=parents.get(j); p,_=posrot(j)
            parent_name=nodes[parent]["name"] if parent in joints else ""
            out.append(f'  [{quoted(name)}]={{Parent={quoted(parent_name)},Position={vec(p)}}},')
        out.append(" }}")
    out.append("return Rows")
    return "\n".join(out)+"\n"

def main():
    a=argparse.ArgumentParser();a.add_argument("--check",action="store_true");args=a.parse_args()
    result=build()
    if args.check:
        assert OUTPUT.read_text()==result, "stale source rig manifest"
        print("24 exact GLBs / Blender proof SHA and source rest joint manifest verified")
    else:OUTPUT.write_text(result)
if __name__=="__main__":main()
