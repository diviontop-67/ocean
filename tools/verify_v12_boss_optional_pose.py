#!/usr/bin/env python3
"""Actual headless Blender clean reimport: runtime-combined authored giant body +
optional jaw/lure bone rotations, sampled from the real Luau source. No Studio
claim. This script reads only checkpoint02 binaries; output is explicit."""
import argparse, hashlib, json, math, sys
from pathlib import Path
import bpy
import numpy as np
from mathutils import Vector, Quaternion
ROOT=Path(__file__).resolve().parents[1]
SOURCE=ROOT/"src/subcapture/CreatureMotion.luau"
ASSETS=ROOT/"art/ocean_checkpoint_02/creatures/Creature_Miremaw_A"

def sha(p):return hashlib.sha256(p.read_bytes()).hexdigest()
def evaluated(meshes):
    deps=bpy.context.evaluated_depsgraph_get()
    values=[]
    for mesh in meshes:
        ev=mesh.evaluated_get(deps);data=ev.to_mesh()
        arr=np.empty(len(data.vertices)*3,np.float32);data.vertices.foreach_get("co",arr)
        mat=np.array(ev.matrix_world,dtype=np.float64)
        values.append(arr.reshape(-1,3).astype(np.float64)@mat[:3,:3].T+mat[:3,3])
        ev.to_mesh_clear()
    return np.concatenate(values)
def main():
    a=argparse.ArgumentParser();a.add_argument("--poses",type=Path,required=True);a.add_argument("--out",type=Path,required=True)
    a=a.parse_args(sys.argv[sys.argv.index("--")+1:])
    poses=json.loads(a.poses.read_text());assert len(poses)==384
    proof=[]
    for i in range(3):
        path=ASSETS/("Creature_Miremaw_A"+("" if i==0 else f"_LOD{i}")+".glb")
        bpy.ops.wm.read_factory_settings(use_empty=True);bpy.ops.import_scene.gltf(filepath=str(path))
        arm=next(o for o in bpy.context.scene.objects if o.type=="ARMATURE")
        meshes=[o for o in bpy.context.scene.objects if o.type=="MESH" and any(m.type=="ARMATURE" for m in o.modifiers)]
        assert len(meshes)==2 and all(o.data.uv_layers.active for o in meshes)
        arm.animation_data.action=None
        for track in arm.animation_data.nla_tracks:track.mute=True
        for pb in arm.pose.bones:pb.matrix_basis.identity()
        bpy.context.view_layer.update()
        rest=evaluated(meshes);scale=60/(rest[:,0].max()-rest[:,0].min())
        maxrad=maxheight=maxplate=0.;jaw_delta=lure_delta=0.;prev=None
        # Axis mapping is exactly the authored +X nose, Blender +Z up,
        # +Y jaw pitch (native local -Z), and runtime measured rest basis.
        axes={"Fin":Vector((1,0,0)),"Up":Vector((0,0,1)),"Jaw":Vector((0,1,0))}
        bound={}
        for pb in arm.pose.bones:
            if pb.name in poses[0]["Angles"]:
                bound[pb.name]=(pb,(pb.bone.matrix_local.to_3x3().inverted_safe()@axes[poses[0]["Angles"][pb.name]["Axis"]]).normalized())
        assert len(bound)==14 and "Jaw" in bound and "Lure" in bound
        for row in poses:
            for name,ang in row["Angles"].items():
                pb,axis=bound[name];pb.rotation_mode="QUATERNION";pb.rotation_quaternion=Quaternion(axis,ang["Angle"])
            bpy.context.view_layer.update();v=evaluated(meshes)*scale
            assert np.isfinite(v).all()
            r=float(np.linalg.norm(v[:,[0,1]],axis=1).max());h=float(abs(v[:,2]).max())
            maxrad=max(maxrad,r);maxheight=max(maxheight,h)
            assert r<=math.hypot(30,10.3)+.02 and h<=10.32,(path.name,row["Mode"],r,h)
            for j,(x,z)in enumerate([(11.3672727273,8.13),(-9.2509090909,5.6130629371)],1):
                actual=np.array(arm.matrix_world@arm.pose.bones[f"PlateAnchor_{j:02d}"].head)*scale
                maxplate=max(maxplate,float(np.linalg.norm(actual-np.array([x,0,z]))))
            assert maxplate<.05
        # Compare actual separate weighted deformation when each extra is
        # rotated versus neutral, with other bones held exactly fixed.
        for pb in arm.pose.bones:pb.matrix_basis.identity()
        bpy.context.view_layer.update();v0=evaluated(meshes)*scale
        for name,maximum in (("Jaw",6),("Lure",2.5)):
            pb,axis=bound[name];pb.rotation_mode="QUATERNION";pb.rotation_quaternion=Quaternion(axis,math.radians(maximum))
            bpy.context.view_layer.update();v=evaluated(meshes)*scale
            delta=float(np.linalg.norm(v-v0,axis=1).max());assert delta>.08,(path,name,"no actual weighted pose")
            if name=="Jaw":jaw_delta=delta
            else:lure_delta=delta
            pb.matrix_basis.identity()
        result={"Variant":path.name,"SHA256":sha(path),"Poses":len(poses),"MaxHorizontalRadius":maxrad,
                "MaxVerticalHalf":maxheight,"PlateError":maxplate,"JawWeightedVertexMotion":jaw_delta,"LureWeightedVertexMotion":lure_delta}
        proof.append(result);print(result,flush=True)
    a.out.write_text(json.dumps({"SourceSHA256":sha(SOURCE),"PoseInputSHA256":sha(a.poses),"NativeStudioVerified":False,
                                 "ActualBlenderGLBReimport":True,"Variants":proof},indent=2)+"\n")
    print("PASS",sum(p["Poses"] for p in proof),"actual combined boss motion poses",flush=True)
if __name__=="__main__":main()
