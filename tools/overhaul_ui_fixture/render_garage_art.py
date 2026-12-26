"""Render transparent reference art from actual shipped procedural GLB files.
Run: blender --background -t 1 --python tools/overhaul_ui_fixture/render_garage_art.py
This is offline Blender evidence, not a Roblox Studio screenshot; does not
edit the game meshes, materials or templates. Actual live viewport additionally
mounts a player's physically named equipped modules through verified adapter.
"""
import bpy, math
from pathlib import Path
from mathutils import Vector
ROOT=Path(__file__).resolve().parents[2]
MODELS=ROOT/'assets/models/submarine'
OUT=ROOT/'assets/previews/overhaul_ui'
OUT.mkdir(exist_ok=True,parents=True)
for name in ('GUPPY_01','MANTA_02','TORTOISE_03','KRAKEN_04'):
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.ops.import_scene.gltf(filepath=str(MODELS/(name+'.glb')))
    scene=bpy.context.scene
    mesh=[o for o in scene.objects if o.type=='MESH' and not o.hide_render]
    coords=[o.matrix_world@Vector(corner) for o in mesh for corner in o.bound_box]
    lo=Vector(tuple(min(c[i] for c in coords) for i in range(3)))
    hi=Vector(tuple(max(c[i] for c in coords) for i in range(3)))
    center=(lo+hi)*.5
    span=max(hi-lo)
    def target(obj,pos):obj.rotation_euler=(pos-obj.location).to_track_quat('-Z','Y').to_euler()
    def lamp(name,pos,color,energy,size):
        data=bpy.data.lights.new(name,'AREA');data.energy=energy*span*span;data.color=color;data.shape='DISK';data.size=size*span
        l=bpy.data.objects.new(name,data);scene.collection.objects.link(l);l.location=center+Vector(pos)*span;target(l,center)
    lamp('Broad warm key',(1.0,-1.3,1.55),(1.0,.90,.72),44,1.3)
    lamp('Ocean-blue fill',(-1.2,-.2,.6),(.48,.83,1),30,1.1)
    lamp('Rim',(-.2,1.3,1.0),(.37,.84,1),55,.72)
    lamp('Soft frontal',(1.4,.25,.35),(1,.96,.86),18,.9)
    world=bpy.data.worlds.new('Studio ambient');world.use_nodes=True;world.node_tree.nodes.get('Background').inputs[0].default_value=(.12,.20,.28,1);world.node_tree.nodes.get('Background').inputs[1].default_value=.50;scene.world=world
    camdata=bpy.data.cameras.new('Garage camera');camdata.type='ORTHO';camdata.ortho_scale=span*1.36
    cam=bpy.data.objects.new('Garage camera',camdata);scene.collection.objects.link(cam);cam.location=center+Vector((1.46,-2.05,.98))*span;target(cam,center);scene.camera=cam
    scene.render.engine='BLENDER_EEVEE_NEXT';scene.render.film_transparent=True
    scene.render.resolution_x=900;scene.render.resolution_y=600;scene.render.resolution_percentage=100;scene.render.image_settings.file_format='PNG';scene.render.image_settings.color_mode='RGBA';scene.eevee.taa_render_samples=32
    scene.view_settings.view_transform='AgX'
    scene.render.filepath=str(OUT/(name.split('_')[0]+'_garage_isolated.png'))
    bpy.ops.render.render(write_still=True)
    print('Garage reference render:',name, 'mesh count',len(mesh),'actual extent',tuple(round(x,3) for x in hi-lo))
