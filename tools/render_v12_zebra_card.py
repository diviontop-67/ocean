#!/usr/bin/env python3
"""Render the exact approved Zebra Angelfish skin, not a new model or illustration.
Headless Blender source-only transparent cutout, no native asset publication."""
import argparse,hashlib,json,sys
from pathlib import Path
import bpy
from mathutils import Vector
ROOT=Path(__file__).resolve().parents[1]
SOURCE=ROOT/"art/ocean_checkpoint_02/creatures/Fish_ZebraAngelfish_A/Fish_ZebraAngelfish_A.glb"
def main():
    p=argparse.ArgumentParser();p.add_argument("--output",type=Path,required=True);args=p.parse_args(sys.argv[sys.argv.index("--")+1:])
    ledger=json.loads((ROOT/"art/ocean_checkpoint_02/MANIFEST.json").read_text())
    expected=next(x["sha256"] for x in ledger["files"] if x["path"]=="creatures/Fish_ZebraAngelfish_A/Fish_ZebraAngelfish_A.glb")
    assert hashlib.sha256(SOURCE.read_bytes()).hexdigest()==expected
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.ops.import_scene.gltf(filepath=str(SOURCE))
    arm=next(o for o in bpy.context.scene.objects if o.type=="ARMATURE")
    skins=[o for o in bpy.context.scene.objects if o.type=="MESH" and any(m.type=="ARMATURE" for m in o.modifiers)]
    assert len(skins)==1 and skins[0].data.uv_layers.active
    arm.animation_data.action=None
    for track in arm.animation_data.nla_tracks:track.mute=True
    for pb in arm.pose.bones:pb.matrix_basis.identity()
    for o in bpy.context.scene.objects:
        if o.type=="MESH"and o not in skins:o.hide_render=True
    scene=bpy.context.scene
    scene.render.engine="BLENDER_EEVEE_NEXT";scene.render.film_transparent=True
    scene.render.resolution_x=1024;scene.render.resolution_y=640;scene.render.resolution_percentage=100
    scene.render.image_settings.file_format="PNG";scene.render.image_settings.color_mode="RGBA"
    scene.world=bpy.data.worlds.new("Neutral aquatic studio");scene.world.use_nodes=True
    scene.world.node_tree.nodes["Background"].inputs["Color"].default_value=(.20,.25,.29,1)
    scene.world.node_tree.nodes["Background"].inputs["Strength"].default_value=.62
    scene.view_settings.view_transform="AgX"
    scene.view_settings.look="AgX - Medium High Contrast"
    scene.view_settings.exposure=.15
    def area(name,where,color,power,size):
        data=bpy.data.lights.new(name,"AREA");data.color=color;data.energy=power;data.shape="DISK";data.size=size
        obj=bpy.data.objects.new(name,data);scene.collection.objects.link(obj);obj.location=where
        obj.rotation_euler=(Vector((0,0,0))-obj.location).to_track_quat("-Z","Y").to_euler()
    area("Soft warm key",(4,-6,6),(1.0,.93,.82),620,5)
    area("Soft blue fill",(-3,-5,1),(.76,.90,1),300,5)
    area("Fin rim",(-1,4,5),(.83,.95,1),520,4)
    camdata=bpy.data.cameras.new("True model card side view");cam=bpy.data.objects.new("True model card side view",camdata);scene.collection.objects.link(cam)
    cam.location=Vector((2.6,-12,1.6));target=Vector((0,0,-.04));cam.rotation_euler=(target-cam.location).to_track_quat("-Z","Y").to_euler()
    camdata.type="ORTHO";camdata.ortho_scale=8.25;scene.camera=cam
    scene.render.filepath=str(args.output.resolve());bpy.ops.render.render(write_still=True)
if __name__=="__main__":main()
