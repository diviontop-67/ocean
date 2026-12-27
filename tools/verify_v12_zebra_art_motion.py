#!/usr/bin/env python3
"""Independent actual GLB reimport and source-angle geometry proof for the
optional Zebra Angelfish. No model/native changes."""
import argparse,hashlib,json,math,sys
from pathlib import Path
import bpy
import numpy as np
from mathutils import Vector,Quaternion
ROOT=Path(__file__).resolve().parents[1]
ASSETS=ROOT/"art/ocean_checkpoint_02/creatures/Fish_ZebraAngelfish_A"
def sha(p):return hashlib.sha256(p.read_bytes()).hexdigest()
def geometry(mesh):
    dg=bpy.context.evaluated_depsgraph_get();ev=mesh.evaluated_get(dg);data=ev.to_mesh()
    arr=np.empty(len(data.vertices)*3,np.float32);data.vertices.foreach_get("co",arr)
    mat=np.array(ev.matrix_world,dtype=np.float64);v=arr.reshape(-1,3).astype(np.float64)@mat[:3,:3].T+mat[:3,3];ev.to_mesh_clear();return v
def main():
    a=argparse.ArgumentParser();a.add_argument("--poses",type=Path,required=True);a.add_argument("--out",type=Path,required=True);a=a.parse_args(sys.argv[sys.argv.index("--")+1:])
    poses=json.loads(a.poses.read_text());assert len(poses)==320
    rows=[];limit=math.hypot(3.4*.5,2.2)
    for lod in range(3):
        path=ASSETS/("Fish_ZebraAngelfish_A"+("" if lod==0 else f"_LOD{lod}")+".glb")
        bpy.ops.wm.read_factory_settings(use_empty=True);bpy.ops.import_scene.gltf(filepath=str(path))
        arm=next(o for o in bpy.context.scene.objects if o.type=="ARMATURE")
        skin=[o for o in bpy.context.scene.objects if o.type=="MESH" and any(m.type=="ARMATURE" for m in o.modifiers)]
        assert len(skin)==1;mesh=skin[0];assert mesh.data.uv_layers.active
        arm.animation_data.action=None
        for track in arm.animation_data.nla_tracks:track.mute=True
        for b in arm.pose.bones:b.matrix_basis.identity()
        bpy.context.view_layer.update();rest=geometry(mesh);scale=3.4/(rest[:,0].max()-rest[:,0].min())
        bound={};axes={"Fin":Vector((1,0,0)),"Up":Vector((0,0,1))}
        for name,s in poses[0]["Angles"].items():
            pb=arm.pose.bones[name];bound[name]=(pb,(pb.bone.matrix_local.to_3x3().inverted_safe()@axes[s["Axis"]]).normalized())
        assert len(bound)==12
        rmax=zmax=deformed=0.
        for row in poses:
            for name,ang in row["Angles"].items():
                pb,axis=bound[name];pb.rotation_mode="QUATERNION";pb.rotation_quaternion=Quaternion(axis,ang["Angle"])
            bpy.context.view_layer.update();v=geometry(mesh)*scale
            assert np.isfinite(v).all()
            rmax=max(rmax,float(np.linalg.norm(v,axis=1).max()));zmax=max(zmax,float(np.abs(v[:,2]).max()))
            deformed=max(deformed,float(np.linalg.norm(v-rest*scale,axis=1).max()))
        assert rmax<limit+.01 and deformed>.08
        rows.append({"Variant":path.name,"SHA256":sha(path),"Poses":len(poses),"MaxFullSphereRadius":rmax,"LimitRadius":limit,"MaxVerticalHalf":zmax,"MaxWeightedMotion":deformed})
        print(rows[-1],flush=True)
    a.out.write_text(json.dumps({"SourceSHA256":sha(ROOT/"src/subcapture/CreatureMotion.luau"),"PoseInputSHA256":sha(a.poses),"ActualBlenderGLBReimport":True,"NativeStudioVerified":False,"Variants":rows},indent=2)+"\n")
    print("PASS",sum(r["Poses"] for r in rows),"actual source Zebra poses",flush=True)
if __name__=="__main__":main()
