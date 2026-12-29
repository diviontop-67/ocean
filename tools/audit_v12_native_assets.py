#!/usr/bin/env python3
"""Read-only Tempest Tide V1.2 native import preflight (GLB bytes, not a Studio import).

Run against an authorized local project checkout. No networking, upload,
publication, animation ID creation, Roblox/DataStore commands or model edits.
By default known missing provisional art is reported as BLOCKED, and corrupt
present assets fail the command. --require-complete also fails missing assets.
"""
from __future__ import annotations
import argparse, bisect, collections, hashlib, json, math, re, struct, wave
from pathlib import Path

FRAMES = {"GUPPY-01": "GUPPY_01", "MANTA-02": "MANTA_02", "TORTOISE-03": "TORTOISE_03", "KRAKEN-04": "KRAKEN_04"}
MODULES = ("BubbleRepeater", "SonicDisruptor", "TetherHarpoon", "ArcLance")
CREATURES = ("Fish_Pebblefin_A", "Fish_Dartfin_A", "Fish_Bristleback_A", "Fish_Needlefin_A", "Fish_Anchorjaw_A", "Fish_Glowgill_A", "Creature_Miremaw_A")
REACH = {"GUPPY-01": 14., "MANTA-02": 12., "TORTOISE-03": 13., "KRAKEN-04": 12.}
PODS = {"GUPPY-01": 3, "MANTA-02": 2, "TORTOISE-03": 7, "KRAKEN-04": 2}
FRAME_REQUIRED_MARKERS = ("SubRoot", "CaptureMount", "CaptureContact", "Hardpoint_L", "Hardpoint_R")
MODULE_REQUIRED_MARKERS = ("ModuleRoot", "EffectOrigin", "VisualPulsePivot", "StatusLens")
COMPONENT = {5120: ("b", 1), 5121: ("B", 1), 5122: ("h", 2), 5123: ("H", 2), 5125: ("I", 4), 5126: ("f", 4)}
ELEMENTS = {"SCALAR": 1, "VEC2": 2, "VEC3": 3, "VEC4": 4, "MAT2": 4, "MAT3": 9, "MAT4": 16}
IDENTITY = [[float(i == j) for j in range(4)] for i in range(4)]
BASIS = [[0.,0.,1.,0.],[0.,1.,0.,0.],[-1.,0.,0.,0.],[0.,0.,0.,1.]]
BASIS_INV = [list(x) for x in zip(*BASIS)]

class AuditError(ValueError): pass

def need(ok, message):
    if not ok: raise AuditError(message)

def finite(a): return all(math.isfinite(x) for x in a)
def matmul(a,b): return [[sum(a[i][k]*b[k][j] for k in range(4)) for j in range(4)] for i in range(4)]
def transform(m,p): return tuple(sum(m[i][j]*p[j] for j in range(3))+m[i][3] for i in range(3))
def norm(v): return math.sqrt(sum(x*x for x in v))
def matrix_error(a,b): return max(abs(a[i][j]-b[i][j]) for i in range(4) for j in range(4))
def bounds_error(a,b): return max(abs(x-y) for r,s in zip(a,b) for x,y in zip(r,s))
def cfmat(c):
    need(len(c)==12 and finite(c),"invalid CFrame manifest")
    return [list(c[3:6])+[c[0]],list(c[6:9])+[c[1]],list(c[9:12])+[c[2]],[0.,0.,0.,1.]]
def runtime(mat): return matmul(matmul(BASIS,mat),BASIS_INV)
def position(m): return tuple(m[i][3] for i in range(3))
def trs(t,r,s):
    need(len(t)==3 and len(r)==4 and len(s)==3 and finite([*t,*r,*s]), "nonfinite TRS")
    qn=norm(r);need(qn>1e-8 and abs(qn-1)<.005,"nonunit quaternion")
    x,y,z,w=(v/qn for v in r)
    m=[[1-2*(y*y+z*z),2*(x*y-z*w),2*(x*z+y*w),t[0]],
       [2*(x*y+z*w),1-2*(x*x+z*z),2*(y*z-x*w),t[1]],
       [2*(x*z-y*w),2*(y*z+x*w),1-2*(x*x+y*y),t[2]],
       [0.,0.,0.,1.]]
    for i in range(3):
        for j in range(3): m[i][j]*=s[j]
    return m

def local_matrix(n, overrides=None):
    overrides=overrides or {}
    if "matrix" in n:
        need(not overrides and not any(k in n for k in ("translation","rotation","scale")),"matrix + TRS conflict")
        v=n["matrix"];need(len(v)==16 and finite(v),"invalid glTF matrix")
        return [[v[j*4+i] for j in range(4)] for i in range(4)]
    return trs(overrides.get("translation",n.get("translation",[0.,0.,0.])),overrides.get("rotation",n.get("rotation",[0.,0.,0.,1.])),overrides.get("scale",n.get("scale",[1.,1.,1.])))

def extent(points):
    lo=[math.inf]*3;hi=[-math.inf]*3
    for p in points:
        need(finite(p),"nonfinite vertex")
        for i in range(3): lo[i]=min(lo[i],p[i]);hi[i]=max(hi[i],p[i])
    need(finite(lo+hi),"empty geometry")
    return [lo,hi]

def merge_bounds(rows):
    return [[f(b[side][j] for b in rows) for j in range(3)] for side,f in enumerate((min,max))]

class GLB:
    def __init__(self,path):
        self.path=Path(path);raw=self.path.read_bytes()
        need(len(raw)>=20,"truncated GLB")
        need(struct.unpack_from("<III",raw)==(0x46546c67,2,len(raw)),"invalid GLB header/length")
        off=12;chunks={}
        while off<len(raw):
            need(off+8<=len(raw),"truncated GLB chunk header")
            count,kind=struct.unpack_from("<II",raw,off);off+=8
            need(count%4==0 and off+count<=len(raw) and kind not in chunks,"invalid/duplicate GLB chunk")
            chunks[kind]=raw[off:off+count];off+=count
        need(0x4e4f534a in chunks and 0x004e4942 in chunks,"GLB must have embedded JSON/BIN")
        self.g=json.loads(chunks[0x4e4f534a]);self.bin=chunks[0x004e4942]
        g=self.g
        need(g["asset"]["version"]=="2.0","not glTF2")
        need(len(g.get("buffers",[]))==1 and "uri" not in g["buffers"][0] and 0<=len(self.bin)-g["buffers"][0]["byteLength"]<=3,"unexpected/external BIN")
        for image in g.get("images",[]):
            need("uri" not in image and "bufferView" in image and image.get("mimeType") in ("image/png","image/jpeg","image/webp"),"external/unsupported embedded image")
            view=self.view(image["bufferView"]);start=view.get("byteOffset",0);end=start+view["byteLength"]
            img=self.bin[start:end];need(len(img)>8,"empty embedded image")
            mime=image["mimeType"]
            need((mime=="image/png" and img.startswith(b"\x89PNG\r\n\x1a\n")) or (mime=="image/jpeg" and img.startswith(b"\xff\xd8")) or (mime=="image/webp" and img[:4]==b"RIFF" and img[8:12]==b"WEBP"), "image MIME/header mismatch")
        self.nodes=g.get("nodes",[]);self.parents={};self.world={};self.accessor_cache={}
        for i,node in enumerate(self.nodes):
            for c in node.get("children",[]):
                need(isinstance(c,int) and 0<=c<len(self.nodes) and c!=i and c not in self.parents,"invalid/duplicate scene parent")
                self.parents[c]=i
        scene=g.get("scenes",[])[g.get("scene",0)]["nodes"];visiting=set()
        def walk(i,parent):
            need(0<=i<len(self.nodes) and i not in visiting and i not in self.world,"cyclic/duplicated scene node")
            visiting.add(i);self.world[i]=matmul(parent,local_matrix(self.nodes[i]))
            for child in self.nodes[i].get("children",[]): walk(child,self.world[i])
            visiting.remove(i)
        for i in scene:
            need(i not in self.parents,"scene root has parent");walk(i,IDENTITY)
        need(all(i in self.world for i,n in enumerate(self.nodes) if "mesh" in n),"mesh not in active scene")
        self.hash=hashlib.sha256(raw).hexdigest()

    def view(self,i):
        views=self.g.get("bufferViews",[]);need(0<=i<len(views),"missing bufferView")
        v=views[i];off=v.get("byteOffset",0);n=v["byteLength"]
        need(v.get("buffer",0)==0 and off>=0 and n>0 and off+n<=self.g["buffers"][0]["byteLength"],"bufferView outside BIN")
        return v

    def accessor(self,i):
        if i in self.accessor_cache: return self.accessor_cache[i]
        all_acc=self.g.get("accessors",[]);need(0<=i<len(all_acc),"missing accessor")
        a=all_acc[i]
        need("sparse" not in a and "bufferView" in a,"sparse or implicit accessor needs explicit preflight support")
        c,size=COMPONENT[a["componentType"]];k=ELEMENTS[a["type"]]
        need(not (a["type"].startswith("MAT") and size<4),"packed small-component matrix unsupported")
        v=self.view(a["bufferView"]);offset=a.get("byteOffset",0);stride=v.get("byteStride",size*k)
        count=a["count"]
        need(isinstance(count,int) and count>0 and offset>=0 and stride>=size*k and stride%size==0 and offset%size==0 and offset+(count-1)*stride+size*k<=v["byteLength"],"accessor out of range/stride")
        at=v.get("byteOffset",0)+offset
        rows=[struct.unpack_from("<"+c*k,self.bin,at+j*stride) for j in range(count)]
        if a["componentType"]==5126:need(all(finite(r) for r in rows),"nonfinite float accessor")
        if a.get("normalized") and a["componentType"]!=5126:
            divisor={5120:127,5121:255,5122:32767,5123:65535,5125:4294967295}[a["componentType"]]
            rows=[tuple(max(-1,x/divisor) for x in r) for r in rows]
        self.accessor_cache[i]=rows
        return rows

    def geometry(self):
        g=self.g;tri=0;leaves=0;rows=[];splits=[];largest=0;skin_audits=[]
        for i,n in enumerate(self.nodes):
            if "mesh" not in n: continue
            leaves+=1;parts=g["meshes"][n["mesh"]]["primitives"];leaf_tri=0;pts=[]
            name=n.get("name",f"Node{i}")
            if len(parts)>1: splits.append({"node":name,"primitives":len(parts)})
            for primitive in parts:
                need(primitive.get("mode",4)==4,"non-triangle primitive")
                attr=primitive["attributes"];pi=attr["POSITION"];a=g["accessors"][pi]
                need(a["componentType"]==5126 and a["type"]=="VEC3","positions must be float VEC3")
                p=self.accessor(pi)
                local=extent(p)
                if "min" in a and "max" in a:need(bounds_error(local,[a["min"],a["max"]])<2e-4,"declared POSITION bounds differ from bytes")
                if "indices" in primitive:
                    ai=g["accessors"][primitive["indices"]]
                    need(ai["type"]=="SCALAR" and ai["componentType"] in (5121,5123,5125) and not ai.get("normalized"),"invalid index accessor")
                    idx=self.accessor(primitive["indices"]);need(all(0<=x[0]<len(p) for x in idx),"index exceeds POSITION count")
                    count=len(idx)
                else:count=len(p)
                need(count%3==0 and count>0,"incomplete triangle index count")
                leaf_tri+=count//3
                if "material" in primitive:need(0<=primitive["material"]<len(g.get("materials",[])),"material missing")
                for k in ("NORMAL","TEXCOORD_0","TANGENT"):
                    if k in attr:need(len(self.accessor(attr[k]))==len(p),f"{k} count mismatch")
                if "skin" in n: skin_audits.append(self.skin(n,attr,len(p)))
                pts.extend(p)
            local=extent(pts);world=extent(transform(self.world[i],p) for p in pts)
            runtime_box=extent(transform(BASIS,p) for p in pts)
            rows.append({"index":i,"name":name,"triangles":leaf_tri,"local":local,"world":world,"runtimeLocal":runtime_box})
            tri+=leaf_tri;largest=max(largest,leaf_tri)
            need(leaf_tri<=20000,f"single mesh {name} has {leaf_tri} triangles > 20k")
        need(leaves>0,"no geometry")
        return {"triangles":tri,"meshLeaves":leaves,"maxLeafTriangles":largest,"worldBounds":merge_bounds([r["world"] for r in rows]),"rows":rows,"materialSplitRisks":splits,"skinAudits":skin_audits,"sha256":self.hash,"bytes":self.path.stat().st_size}

    def skin(self,node,attr,count):
        need("JOINTS_0" in attr and "WEIGHTS_0" in attr,"skinned mesh has no weights/joints")
        skin=self.g["skins"][node["skin"]];bones=skin["joints"]
        need(bones and len(set(bones))==len(bones) and all(j in self.world for j in bones),"invalid skin joint hierarchy")
        joints=self.accessor(attr["JOINTS_0"]);weights=self.accessor(attr["WEIGHTS_0"])
        need(len(joints)==count and len(weights)==count,"skin vertex count mismatch")
        ja=self.g["accessors"][attr["JOINTS_0"]]
        need(ja["type"]=="VEC4" and ja["componentType"] in (5121,5123) and not ja.get("normalized"),"invalid joint accessor")
        error=0.
        for j,w in zip(joints,weights):
            need(len(j)==len(w)==4 and all(0<=k<len(bones) for k in j) and all(0<=v<=1.0001 for v in w),"invalid joint index/weight")
            error=max(error,abs(sum(w)-1))
        need(error<.025,"skin weight sum not normalized")
        if "inverseBindMatrices" in skin:
            inv=self.accessor(skin["inverseBindMatrices"])
            need(len(inv)==len(bones) and all(len(m)==16 and finite(m) for m in inv),"invalid inverse bind matrices")
        names=[self.nodes[i].get("name","") for i in bones]
        move=[n for n in names if re.fullmatch(r"(spine_?[2-8]|tail_?[1-6]|pectoral_?[lr]|pelvic_?[lr]|dorsal|anal)",n.lower().replace("-","_"))]
        need(0<len(move)<=48,"no supported runtime motion bones or >48 motion budget")
        return {"joints":len(bones),"runtimeMotionBones":len(move),"jointNames":names,"maxWeightSumError":error}

    def channels(self):
        out={}
        for animation in self.g.get("animations",[]):
            for ch in animation["channels"]:
                target=ch["target"];n=target["node"];k=target["path"]
                need(0<=n<len(self.nodes) and k in ("translation","rotation","scale","weights"),"invalid animation channel")
                sa=animation["samplers"][ch["sampler"]];ti=[v[0] for v in self.accessor(sa["input"])];v=self.accessor(sa["output"])
                interpolation=sa.get("interpolation","LINEAR")
                need(interpolation in ("LINEAR","STEP"),"unsupported animation interpolation; inspect manually")
                need(len(ti)==len(v) and len(ti)>0 and all(a<b for a,b in zip(ti,ti[1:])),"invalid animation timeline")
                if k=="rotation":need(all(abs(norm(x)-1)<.005 for x in v),"invalid animated quaternion")
                if len(self.g.get("animations",[]))==1:
                    need((n,k) not in out,"duplicate channel")
                    out[n,k]=(ti,v,interpolation)
        return out

def sample_channel(channel,t):
    times,vals,kind=channel
    if t<=times[0]+1e-6:return vals[0]
    if t>=times[-1]-1e-6:return vals[-1]
    i=bisect.bisect_right(times,t)-1
    if abs(t-times[i+1])<1e-6:return vals[i+1]
    if kind=="STEP":return vals[i]
    a,b=vals[i],vals[i+1];f=(t-times[i])/(times[i+1]-times[i])
    if len(a)==4:
        dot=sum(x*y for x,y in zip(a,b))
        if dot<0:b=tuple(-x for x in b);dot=-dot
        if dot<.9995:
            angle=math.acos(min(1,dot));den=math.sin(angle)
            return tuple((x*math.sin((1-f)*angle)+y*math.sin(f*angle))/den for x,y in zip(a,b))
    v=tuple(x*(1-f)+y*f for x,y in zip(a,b))
    if len(v)==4:v=tuple(x/norm(v) for x in v)
    return v

def rig_audit(glb,geo,data,required,is_frame):
    nodes=data["rigNodes"];actual={n.get("name",""):i for i,n in enumerate(glb.nodes)}
    need(len(actual)==len(glb.nodes) and set(actual)==set(nodes),"rig node names missing, duplicated or drifted")
    need(all(n in nodes for n in required),"missing required mount / root markers")
    entries={r["name"]:r for r in geo["rows"]}
    max_rest=0.;max_bounds=0.
    for name,row in nodes.items():
        i=actual[name];par=glb.parents.get(i);p=glb.nodes[par].get("name") if par is not None else None
        need(row.get("parent")==p,f"parent mismatch: {name}")
        pose=row["poses"]["Idle"] if is_frame else row
        max_rest=max(max_rest,matrix_error(runtime(local_matrix(glb.nodes[i])),cfmat(pose["parentLocalCFrame"])),matrix_error(runtime(glb.world[i]),cfmat(pose["rootCFrame"])))
        if row["kind"]=="MESH":
            need(name in entries,f"missing actual mesh {name}")
            b=row["meshBoundsLocalRuntime"]
            expected_box=[b["min"],b["max"]] if "min" in b and "max" in b else [[b["center"][j]-b["size"][j]/2 for j in range(3)],[b["center"][j]+b["size"][j]/2 for j in range(3)]]
            max_bounds=max(max_bounds,bounds_error(entries[name]["runtimeLocal"],expected_box))
        else:need(name not in entries,f"marker has unexpected mesh: {name}")
    need(max_rest<.003,f"raw GLB rest transforms drifted ({max_rest})")
    need(max_bounds<.003,f"actual vertex local bounds mismatch ({max_bounds})")
    ch=glb.channels();samples=data["animationSamples30Hz"]
    named_targets={glb.nodes[i]["name"] for i,k in ch}
    need(named_targets==set(samples),"animated JSON/GLB target set mismatch")
    start,end,fps=(data[k] for k in ("sampleStartFrame","sampleEndFrame","sampleFPS"))
    max_anim=0.
    for name,seq in samples.items():
        i=actual[name];need(len(seq)==end-start+1,"animation sample count mismatch")
        for offset,cf in enumerate(seq):
            t=(start+offset)/fps
            overrides={k:sample_channel(v,t) for (node,k),v in ch.items() if node==i}
            max_anim=max(max_anim,matrix_error(runtime(local_matrix(glb.nodes[i],overrides)),cfmat(cf)))
    need(max_anim<.005,f"animation bytes differ from native sampled transforms ({max_anim})")
    result={"rawRestMaxMatrixError":max_rest,"actualVertexBoundsMaxErrorStuds":max_bounds,"animationSamplesMaxMatrixError":max_anim,"animatedJoints":len(samples),"poses":data.get("stateFrames"),"markerNames":list(required)}
    if is_frame:
        fid=data["frameId"];pose=nodes["CaptureContact"]["poses"]["AimOpen"]["rootCFrame"]
        need(abs(norm(pose[:3])-REACH[fid])<.03,"author capture reach mismatch")
        need(sum(bool(re.fullmatch(r"Pod_[0-9]+_SpecimenCenter",name)) for name in nodes)>=PODS[fid],"missing ordinary specimen markers")
        if fid=="KRAKEN-04":need("BossContainmentSocket" in nodes and "TetherVisualAnchor" in nodes,"missing giant containment marker")
        result["deployedContactRuntime"]=pose[:3]
    return result

def png_size(p):
    raw=p.read_bytes();need(raw[:8]==b"\x89PNG\r\n\x1a\n" and raw[12:16]==b"IHDR","invalid PNG header")
    return list(struct.unpack_from(">II",raw,16)),hashlib.sha256(raw).hexdigest()

def sha(p):return hashlib.sha256(p.read_bytes()).hexdigest()
def summarize(geo):return {k:v for k,v in geo.items() if k!="rows"}

def audit(root):
    root=Path(root);model=root/"assets/models";report={"nativeStudioImportProven":False,"publicationPerformed":False,"frames":{},"decorativeModules":{},"world":{},"creatures":{},"audio":{},"vfx":{},"outfits":{},"blockers":[],"errors":[],"warnings":[]}
    def guarded(label,fn):
        try:return fn()
        except Exception as e:report["errors"].append(f"{label}: {type(e).__name__}: {e}");return None
    def registry(path, key, optional=False):
        # Missing separately supplied inputs are blockers, not a reason to
        # discard the other model/media evidence from this checkout.
        if not path.is_file():
            report["warnings" if optional else "blockers"].append(
                f"missing {'optional ' if optional else ''}source manifest {path.relative_to(root)}")
            return {}
        def parse():
            rows=json.loads(path.read_text())[key]
            need(isinstance(rows,dict) and bool(rows),f"invalid/empty {key} registry")
            return rows
        return guarded(str(path.relative_to(root)),parse) or {}
    def inspect(key,path,strict=True):
        if not path.exists():
            (report["blockers"] if strict else report["warnings"]).append(f"missing GLB {key} at expected import-source path {path.relative_to(root)}");return None,None
        g=guarded(key,lambda:GLB(path));geo=guarded(key+" geometry",g.geometry) if g else None
        return g,geo
    for fid,stem in FRAMES.items():
        d=model/"submarine";g,geo=inspect(fid,d/f"{stem}.glb")
        if geo:
            row=summarize(geo);report["frames"][fid]=row
            def check_frame():
                data=json.loads((d/f"{stem}_rig.json").read_text());meta=json.loads((d/f"{stem}_manifest.json").read_text())
                need(meta["frameId"]==fid and data["frameId"]==fid and meta["triangleCount"]==geo["triangles"] and meta["meshObjects"]==geo["meshLeaves"],"GLB counts/identity drift")
                return rig_audit(g,geo,data,FRAME_REQUIRED_MARKERS,True)
            row["rig"]=guarded(fid+" exact rig contract",check_frame)
            if row["materialSplitRisks"]:report["warnings"].append(f"{fid}: importer may split multi-material leaves; strict native exact-name check, do not merge or rename speculatively")
    for key in MODULES:
        d=model/"submarine/modules";g,geo=inspect(key,d/f"{key}.glb")
        if geo:
            row=summarize(geo);report["decorativeModules"][key]=row
            def check_module():
                data=json.loads((d/f"{key}_manifest.json").read_text())
                need(data["itemId"]==key and data["cosmeticOnly"] is True and data["triangleCount"]==geo["triangles"],"module metadata mismatch")
                return rig_audit(g,geo,data,MODULE_REQUIRED_MARKERS,False)
            row["rig"]=guarded(key+" exact cosmetic rig",check_module)
    world_src=(root/"src/overhaul_world/WorldArtBounds.luau").read_text()
    required=set(re.findall(r"b\.Required\.(\w+)\s*=\s*true",world_src))
    expected={}
    for key,amin,amax in re.findall(r"b\.Bounds\.(\w+)\s*=\s*\{Vector3\.new\(([^)]+)\),Vector3\.new\(([^)]+)\)\}",world_src):
        expected[key]=[list(map(float,amin.split(","))),list(map(float,amax.split(",")))]
    need(required<=expected.keys(),"required world model lacks authoritative bounds")
    d=model/"overhaul_world";report["world"]["requiredCount"]=len(required);report["world"]["lodCount"]=sum(k.endswith("_LOD1") for k in expected)
    report["world"]["models"]={}
    meta=registry(d/"asset_manifest.json","Assets")
    max_world_error=0.
    for key,b in expected.items():
        g,geo=inspect(key,d/f"{key}.glb",key in required or key=="MenuAquariumModel")
        if not geo:continue
        row=summarize(geo);report["world"]["models"][key]=row
        actual_error=bounds_error(b,geo["worldBounds"]);max_world_error=max(max_world_error,actual_error);row["expectedBoundsMaxErrorStuds"]=actual_error
        guarded(key+" exact world bounds",lambda:need(actual_error<.03,f"world bounds drift {actual_error:.6g} studs"))
        if key in meta:
            declared=meta[key]["Triangles"];actual=geo["triangles"]
            if meta[key]["Meshes"]==geo["meshLeaves"] and actual<=declared and declared-actual<=max(2,declared*.01) and actual!=declared:
                report["warnings"].append(f"{key}: conservative triangle metadata {declared} vs real GLB {actual}; refresh on approved art rebuild, bounds unaffected")
                row["declaredTriangleCount"]=declared
            else:guarded(key+" triangle manifest",lambda:need(declared==actual and meta[key]["Meshes"]==geo["meshLeaves"],"world metadata count drift"))
    report["world"]["maxExpectedBoundsErrorStuds"]=max_world_error
    for key,dirpath in (("MenuGuppyModel",model/"submarine"),):
        g,geo=inspect(key,dirpath/f"{key}.glb")
        if geo:report["world"]["models"][key]=summarize(geo)
    d=model/"overhaul_creatures"
    # Source fallback is deliberately narrow: only active, exact-name rows
    # with an independent hash in the generated approved-art contract.
    approved_path=root/"src/subcapture/CreatureArtManifest.luau"
    approved=dict(re.findall(r'Rows\["([^"]+)"\]=\{SHA="([0-9a-f]{64})"',approved_path.read_text())) if approved_path.is_file() else {}
    checkpoint=root/"art/ocean_checkpoint_02/creatures"
    for stem in CREATURES:
        base=d/stem;stats_path=base/f"{stem}_Stats.json";near=None
        stats=json.loads(stats_path.read_text()) if stats_path.exists() else None
        for suffix,variant in (("","Near"),("_LOD1","Mid"),("_LOD2","Far")):
            key=stem+suffix;path=base/f"{key}.glb"
            candidate=checkpoint/stem/f"{key}.glb"
            use_checkpoint=not path.exists() and candidate.is_file()
            if use_checkpoint:
                path=candidate
            g,geo=inspect(key,path)
            if not geo:continue
            if use_checkpoint and g.hash!=approved.get(key):
                report["errors"].append(f"{key}: missing or mismatched approved checkpoint source SHA")
                continue
            row=summarize(geo);row["sourcePath"]=path.relative_to(root).as_posix()
            report["creatures"][key]=row
            guarded(key+" skin",lambda:need(bool(geo["skinAudits"]),"no actual skinned mesh"))
            def check_clips():
                clips=g.g.get("animations",[])
                need(bool(clips) and all(clip.get("channels") for clip in clips),"missing authored animation channels")
                g.channels()
                return len(clips)
            row["sourceClipCount"]=guarded(key+" animation",check_clips)
            if stats and variant in stats["variants"]:guarded(key+" variant stats",lambda:need(stats["variants"][variant]["triangles"]==geo["triangles"],"creature triangle manifest drift"))
            if suffix=="":near=geo["triangles"]
            elif near is not None:guarded(key+" LOD budget",lambda:need(geo["triangles"]<=near,"farther LOD denser than near"))
    # Media registries are local authored files. IDs/permission remain unresolved;
    # this audit never plays, fetches, invents or uploads sounds/music.
    d=model/"overhaul_world";audio_path=d/"audio/audio_manifest.json"
    cues=registry(audio_path,"Cues")
    sample_rate=guarded("audio sample rate",lambda:json.loads(audio_path.read_text())["SampleRate"]) if cues else None
    for key,row in cues.items():
        p=d/"audio"/row["File"]
        def inspect_wave():
            need(p.exists() and sha(p)==row["SHA256"] and p.stat().st_size==row["Bytes"],"WAV missing/hash mismatch")
            with wave.open(str(p),"rb") as f:
                hz=f.getframerate();duration=f.getnframes()/hz
                need(hz==sample_rate and abs(duration-row["Duration"])<.02,"WAV sample rate/duration mismatch")
                need(f.getnchannels() in (1,2) and f.getsampwidth() in (1,2,3,4),"unsupported WAV channels/width")
                return {"rate":hz,"duration":duration,"channels":f.getnchannels(),"sampleWidth":f.getsampwidth(),"loop":row["Loop"],"templateName":row["TemplateName"],"hasRecordedId":bool(row.get("RobloxSoundId"))}
        report["audio"][key]=guarded(key,inspect_wave)
    # Combined registry is authoritative for all selected texture families,
    # not just the older base atlas. No remote IDs are looked up or inferred.
    vfx_path=root/"docs/overhaul/VFX_IMPORT_REGISTRY.json"
    for key,row in registry(vfx_path,"TextureKeys").items():
        def inspect_png():
            p=(root/row["File"]).resolve()
            need(p.is_relative_to(d.resolve()),"VFX source outside approved asset directory")
            size,digest=png_size(p)
            need(size==row["Size"] and digest==row["SHA256"] and p.stat().st_size==row["RawPNGBytes"],"PNG metadata mismatch")
            return {"size":size,"hasRecordedId":bool(row.get("RobloxAssetId"))}
        report["vfx"][key]=guarded(key,inspect_png)
    for key,rows in registry(d/"visitor_outfits/outfit_manifest.json","Outfits",optional=True).items():
        report["outfits"][key]={}
        for category,row in rows.items():
            if category not in ("Shirt","Pants"):continue
            def inspect_outfit():
                p=d/"visitor_outfits"/row["Path"];size,digest=png_size(p)
                need(digest==row["SHA256"] and p.stat().st_size==row["Bytes"],"clothing PNG hash mismatch")
                return {"size":size,"hasRecordedId":bool(row.get("RobloxAssetId"))}
            report["outfits"][key][category]=guarded(key+" "+category,inspect_outfit)
    report["mediaRegistrationPending"]={"audio":sum(v is not None and not v["hasRecordedId"] for v in report["audio"].values()),"vfx":sum(v is not None and not v["hasRecordedId"] for v in report["vfx"].values()),"outfitTextures":sum(x is not None and not x["hasRecordedId"] for r in report["outfits"].values() for x in r.values())}
    if any(report["mediaRegistrationPending"].values()): report["blockers"].append("Local authored media has unregistered Roblox assets; permission and actual playback/import require later native verification.")
    report["blockers"].append("Final fleet appearance not approved; native Studio import/rig/transparent materials/permission are unproven.")
    report["status"]="FAIL" if report["errors"] else "BLOCKED_NATIVE_ASSETS" if report["blockers"] else "OFFLINE_READY"
    return report

def main():
    p=argparse.ArgumentParser(description=__doc__);p.add_argument("--root",type=Path,required=True);p.add_argument("--report",type=Path);p.add_argument("--require-complete",action="store_true");a=p.parse_args()
    try:report=audit(a.root)
    except Exception as e:report={"status":"FAIL","errors":[f"{type(e).__name__}: {e}"]}
    output=json.dumps(report,indent=2,sort_keys=True)
    if a.report:a.report.write_text(output+"\n")
    print("STATUS:",report["status"])
    for e in report.get("errors",[]):print("ERROR:",e)
    for e in report.get("blockers",[]):print("BLOCKER:",e)
    if "frames" in report:
        print("Local JSON/BIN verified:",len(report["frames"]),"frames,",len(report["decorativeModules"]),"decorative modules,",len(report["world"]["models"]),"world/menu models,",len(report["creatures"]),"creature/LOD models,",len(report["audio"]),"audio cues,",len(report["vfx"]),"VFX textures,",len(report["outfits"]),"outfits")
        print("Media registration:",report["mediaRegistrationPending"])
    return int(report["status"]=="FAIL" or a.require_complete and report["status"]!="OFFLINE_READY")
if __name__=="__main__":raise SystemExit(main())
