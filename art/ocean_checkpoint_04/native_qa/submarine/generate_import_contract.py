#!/usr/bin/env python3
"""Generate deterministic native import contracts from final verified fleet bytes.
No native asset IDs generated. Actual BIN positions/indices, rig nodes and whole
source SHA are checked against the sealed artist delivery packet.
"""
import argparse, hashlib, json, math, pathlib, struct, collections

def sha(b): return hashlib.sha256(b).hexdigest()
def maxerr(a,b): return max(abs(x-y) for x,y in zip(a,b))
def read_glb(path):
    data=path.read_bytes()
    magic,ver,n=struct.unpack_from("<4sII",data,0)
    assert magic==b"glTF" and ver==2 and n==len(data)
    chunks={};i=12
    while i<n:
        size,kind=struct.unpack_from("<II",data,i);i+=8
        assert kind not in chunks and i+size<=n
        chunks[kind]=data[i:i+size];i+=size
    assert i==n and set(chunks)=={0x4e4f534a,0x004e4942}
    return data,json.loads(chunks[0x4e4f534a]),chunks[0x004e4942]
def accessor(g,blob,index,ctype,typ,width,fmt):
    a=g["accessors"][index]
    assert a["componentType"] in ctype and a["type"]==typ and not a.get("sparse") and not a.get("normalized")
    v=g["bufferViews"][a["bufferView"]]; assert v["buffer"]==0
    aoff=a.get("byteOffset",0);stride=v.get("byteStride",width);off=v.get("byteOffset",0)+aoff
    assert stride>=width and a["count"]>0
    assert aoff+(a["count"]-1)*stride+width<=v["byteLength"] and off+(a["count"]-1)*stride+width<=len(blob)
    parser=struct.Struct(fmt);return [parser.unpack_from(blob,off+i*stride) for i in range(a["count"])]
def position_rows(g,blob,idx):return accessor(g,blob,idx,{5126},"VEC3",12,"<fff")
def lua(x):
    if x is None:return "nil"
    if isinstance(x,bool):return "true" if x else "false"
    if isinstance(x,str):return json.dumps(x,ensure_ascii=True)
    if isinstance(x,(int,float)):
        assert math.isfinite(x)
        if abs(x)<.00000005:return "0"
        return f"{x:.7f}".rstrip("0").rstrip(".") if x%1 else str(int(x))
    if isinstance(x,list):return "{"+",".join(lua(v)for v in x)+"}"
    if isinstance(x,dict):return "{"+",".join("["+lua(k)+"]="+lua(v)for k,v in sorted(x.items())if v is not None)+"}"
    raise TypeError(type(x))
def write_lua(out,name,value):
    (out/(name+".luau")).write_text("--!nonstrict\n-- GENERATED from actual verified stylized fleet GLB + rigid artist rig. No native asset IDs.\nreturn "+lua(value)+"\n")
def convert(frame,variant,row,root):
    model_file=row["nearModel" if variant=="Near" else "farModel"]
    rig_file=row["nearRig" if variant=="Near" else "farRig"]
    proof=row["modelProof" if variant=="Near" else "lodProof"]
    folder=root/frame.replace("-","_")
    b,g,bin_data=read_glb(folder/model_file);rbytes=(folder/rig_file).read_bytes();rig=json.loads(rbytes)
    asset=sha(b);rigsha=sha(rbytes)
    assert asset==row["files"][model_file]["sha256"]==proof["sha256"]
    assert sha(bin_data)==proof["binSha256"] and rigsha==row["files"][rig_file]["sha256"]
    assert rig["frameId"]==frame and rig["sourceAsset"]==model_file and rig["runtimeBasis"]=="+X starboard,+Y up,-Z forward"
    assert not g.get("skins") and not g.get("images") and not g.get("textures")
    gn={};gparent={}
    for i,n in enumerate(g["nodes"]):
        assert n["name"] not in gn;gn[n["name"]]=n
        for k in n.get("children",[]):
            assert k not in gparent;gparent[k]=n["name"]
    actual_names={n["name"] for n in g["nodes"] if "mesh"in n}
    names=rig["rigNodes"];by_glb={n["actualGltfNode"]:name for name,n in names.items()}
    assert len(by_glb)==len(names) and set(gn)==set(by_glb)
    meshes={};markers={};anim=set(rig["animatedLocalJoints"])
    for name,n in names.items():
        native=n["actualGltfNode"];assert native==name
        j=next(i for i,q in enumerate(g["nodes"])if q["name"]==native)
        assert gparent.get(j)==(names[n["parent"]]["actualGltfNode"] if n["parent"] else None)
        declaration=n["poses"]["Idle"];cf=declaration["rootCFrame"];scale=declaration["rootScale"]
        assert len(cf)==12 and len(scale)==3 and all(math.isfinite(v)for v in cf+scale) and all(v>0 for v in scale)
        if n["kind"]=="EMPTY":
            assert native not in actual_names
            markers[name]={"IdleRoot":cf,"Parent":n["parent"],"Animated":name in anim,"Role":n.get("markerRole","")}
            continue
        assert n["kind"]=="MESH" and native in actual_names
        mesh=g["meshes"][gn[native]["mesh"]];assert len(mesh["primitives"])==1
        p=mesh["primitives"][0];assert p.get("mode",4)==4
        rows=position_rows(g,bin_data,p["attributes"]["POSITION"])
        lo=[min(v[k]for v in rows)for k in range(3)];hi=[max(v[k]for v in rows)for k in range(3)]
        # glTF +X forward,+Y up,+Z starboard -> runtime +X starboard,+Y up,-Z forward.
        low=[lo[2],lo[1],-hi[0]];high=[hi[2],hi[1],-lo[0]]
        bounds=n["meshBoundsLocalRuntime"];assert maxerr(low,bounds["min"])<1e-5 and maxerr(high,bounds["max"])<1e-5,(name,low,bounds["min"])
        pos=g["accessors"][p["attributes"]["POSITION"]];assert maxerr(pos["min"],lo)<1e-6 and maxerr(pos["max"],hi)<1e-6
        ia=g["accessors"][p["indices"]];f={5121:"<B",5123:"<H",5125:"<I"}[ia["componentType"]]
        inds=accessor(g,bin_data,p["indices"],{ia["componentType"]},"SCALAR",struct.calcsize(f),f)
        assert len(inds)%3==0 and min(x[0]for x in inds)>=0 and max(x[0]for x in inds)<len(rows)
        tri=len(inds)//3;assert 0<tri<20_000
        mat=g["materials"][p["material"]]
        root_scale=scale;parent=n["parent"];moving=False;seen={name}
        while parent:
            assert parent not in seen;seen.add(parent)
            moving=moving or parent in anim;parent=names[parent]["parent"]
        moving=moving or name in anim
        color=mat["pbrMetallicRoughness"].get("baseColorFactor",[1,1,1,1])
        meshes[name]={"IdleRoot":cf,"Parent":n["parent"],"IdleScale":root_scale,"Bounds":bounds,
                      "Moving":moving,"Triangles":tri,"Vertices":len(rows),"Material":mat["name"],
                      "Color":color,"DoubleSided":mat.get("doubleSided",False),"AlphaMode":mat.get("alphaMode","OPAQUE")}
    assert set(meshes)==actual_names and len(meshes)==proof["meshLeaves"]
    assert sum(x["Triangles"]for x in meshes.values())==proof["totalTriangles"] and max(x["Triangles"]for x in meshes.values())==proof["maxLeafTriangles"]
    assert "SubRoot"in markers and not markers["SubRoot"].get("Parent")
    channels=collections.defaultdict(set)
    for a in g.get("animations",[]):
        for channel in a["channels"]:
            target=channel["target"];name=g["nodes"][target["node"]]["name"]
            assert name in anim;channels[name].add(target["path"])
    adaptive=rig.get("adaptiveNetContract")
    if adaptive:
        assert frame=="GUPPY-01" and rig.get("nativeAdapterRequired") and rig["sample60HzFPS"]==60
        assert rig["sample60HzFrameInterval"]==.5
        assert len(adaptive["ExtendedStateFrames"])==14 and len(adaptive["ScaleLeaves"])==8
        for name in adaptive["ScaleLeaves"]:
            assert name in meshes and meshes[name]["Moving"] and "scale"in channels[name]
            assert len(rig["animationScales60Hz"][name])==223
        assert "rotation"in channels["CaptureNetBayDoor_L"] and all(k in markers for k in ("CaptureClawContact","CaptureNetContact","CaptureNetStow","CaptureNetPivot_L","CaptureNetFold_L","CaptureNetLid_L","CaptureNetBayDoor_L"))
    key=frame+"_"+variant;module="ImportContract_"+frame.replace("-","_")+"_"+variant
    return {"Schema":"TempestTideSubmarineNativeImportV1","Key":key,"Module":module,"FrameId":frame,"Variant":variant,
            "ModelFilename":model_file,"RigFilename":rig_file,"AssetSHA256":asset,"RigSHA256":rigsha,
            "BinSHA256":sha(bin_data),"MeshCount":len(meshes),"MarkerCount":len(markers),
            "MovingMeshCount":sum(x["Moving"]for x in meshes.values()),"TotalTriangles":proof["totalTriangles"],
            "MaxLeafTriangles":proof["maxLeafTriangles"],"BoneCount":0,"Textures":0,
            "ActivateAdaptive":frame=="GUPPY-01" and variant=="Near","Meshes":meshes,"Markers":markers,
            "StateFrames":rig["stateFrames"],"AnimatedJoints":sorted(anim),"AnimationChannels":{k:sorted(v)for k,v in channels.items()},
            "AdaptiveContract":adaptive}
def main():
    p=argparse.ArgumentParser();p.add_argument("--fleet",required=True,type=pathlib.Path);p.add_argument("--out",required=True,type=pathlib.Path);args=p.parse_args()
    packet=args.fleet/"stylized_fleet_integration_manifest.json";packet_data=packet.read_bytes()
    d=json.loads(packet_data);assert d["nativePublished"] is False and not d["nativeAssetIds"]
    args.out.mkdir(parents=True,exist_ok=True); index={};summaries=[]
    for frame,row in sorted(d["frames"].items()):
        for variant in ("Near","LOD1"):
            q=convert(frame,variant,row,args.fleet);write_lua(args.out,q["Module"],q)
            idx={k:v for k,v in q.items()if k not in {"Meshes","Markers","AdaptiveContract","StateFrames","AnimatedJoints","AnimationChannels"}}
            idx["MeshNames"]=sorted(q["Meshes"]);idx["MarkerNames"]=sorted(q["Markers"])
            index[q["Key"]]=idx;summaries.append(idx)
            # Intentionally unfilled IDs: user supplies independently observed
            # genuine per-leaf asset identifiers from an authorized import.
            blank={"Schema":"TempestTideNativeImportReceiptV1","FrameId":frame,"Variant":variant,
                   "AssetSHA256":q["AssetSHA256"],"RigSHA256":q["RigSHA256"],
                   "SourceFileSHA256Checked":False,"NativeAppearanceReviewed":False,
                   "SourceImportRecord":"","MeshIds":{name:None for name in sorted(q["Meshes"])}}
            (args.out/(q["Module"]+".receipt.template.json")).write_text(json.dumps(blank,indent=2)+"\n")
            print(q["Key"],q["MeshCount"],q["MarkerCount"],q["MovingMeshCount"],q["TotalTriangles"],q["MaxLeafTriangles"],q["AssetSHA256"])
    write_lua(args.out,"SubmarineImportIndex",{"Schema":"TempestTideSubmarineNativeImportIndexV1","SourcePacketSHA256":sha(packet_data),"Items":index})
    report={"Status":"Actual source GLB BIN/rig validated; no native import, no native mesh IDs or upload","SourcePacketSHA256":sha(packet_data),"Assets":summaries,"TotalAssets":len(summaries),"TotalMeshRows":sum(q["MeshCount"]for q in summaries),"MaxLeafTriangles":max(q["MaxLeafTriangles"]for q in summaries),"TotalMarkerRows":sum(q["MarkerCount"]for q in summaries)}
    (args.out/"source_verification_report.json").write_text(json.dumps(report,indent=2)+"\n")
    print("Verified actual assets",report["TotalAssets"],"mesh rows",report["TotalMeshRows"],"marker rows",report["TotalMarkerRows"])
if __name__=="__main__":main()
