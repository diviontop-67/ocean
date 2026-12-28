"""Actual optimized festive toy-like decorative asset under neutral lighting."""
import bpy,sys
from pathlib import Path
from mathutils import Vector
p=Path(sys.argv[sys.argv.index('--')+1]);asset=p.with_name(p.name.split('_Actual')[0]+'.glb');bpy.ops.wm.read_factory_settings(use_empty=True);bpy.context.scene.render.fps=30;bpy.ops.import_scene.gltf(filepath=str(asset));scene=bpy.context.scene;scene.frame_set(1);bpy.context.view_layer.update();root=bpy.data.objects['ModuleRoot'];meshes=[o for o in root.children_recursive if o.type=='MESH']
pts=[o.matrix_world@Vector(q)for o in meshes for q in o.bound_box];lo=Vector(tuple(min(v[i]for v in pts)for i in range(3)));hi=Vector(tuple(max(v[i]for v in pts)for i in range(3)));center=(lo+hi)*.5
stage=bpy.data.collections.new('ActualProductPreviewOnly');scene.collection.children.link(stage)
def link(o):
 for q in list(o.users_collection):q.objects.unlink(o)
 stage.objects.link(o)
bpy.ops.mesh.primitive_plane_add(size=200,location=(0,0,-.15));floor=bpy.context.object;link(floor);m=bpy.data.materials.new('NeutralBackdrop');m.use_nodes=True;b=m.node_tree.nodes['Principled BSDF'];b.inputs['Base Color'].default_value=(.035,.065,.09,1);b.inputs['Roughness'].default_value=.79;floor.data.materials.append(m)
world=bpy.data.worlds.new('SoftAmbient');world.use_nodes=True;scene.world=world;world.node_tree.nodes['Background'].inputs['Color'].default_value=(.12,.17,.23,1);world.node_tree.nodes['Background'].inputs['Strength'].default_value=.35
def light(name,pos,energy,color,size):
 d=bpy.data.lights.new(name,'AREA');d.energy=energy;d.color=color;d.shape='DISK';d.size=size;o=bpy.data.objects.new(name,d);stage.objects.link(o);o.location=center+Vector(pos);o.rotation_euler=(center-o.location).to_track_quat('-Z','Y').to_euler()
light('WarmSoftKey',(2.6,-3.7,5.3),230,(1,.95,.86),4.5);light('CoolFill',(2.6,4.0,3.5),130,(.65,.83,1),4);light('RearSky',(-4,-1.4,3.7),190,(.50,.81,1),3)
c=bpy.data.cameras.new('ActualEquipmentCamera');cam=bpy.data.objects.new('ActualEquipmentCamera',c);stage.objects.link(cam);scene.camera=cam;c.type='ORTHO';cam.location=center+Vector((1,-1.22,.72)).normalized()*8;cam.rotation_euler=(center-cam.location).to_track_quat('-Z','Y').to_euler();bpy.context.view_layer.update();q=[cam.matrix_world.inverted()@v for v in pts];width=max(v.x for v in q)-min(v.x for v in q);height=max(v.y for v in q)-min(v.y for v in q);c.ortho_scale=max(width,height*4/3)*1.30
scene.render.engine='CYCLES';scene.cycles.samples=12;scene.cycles.use_denoising=False;scene.cycles.use_adaptive_sampling=True;scene.cycles.adaptive_threshold=.075;scene.cycles.max_bounces=4;scene.cycles.diffuse_bounces=2;scene.cycles.glossy_bounces=2;scene.cycles.transmission_bounces=3;scene.render.resolution_x=768;scene.render.resolution_y=576;scene.render.resolution_percentage=100;scene.render.threads_mode='FIXED';scene.render.threads=2;scene.render.image_settings.file_format='PNG';scene.view_settings.view_transform='Standard';scene.view_settings.look='None';scene.view_settings.exposure=-.12
scene.render.filepath=str(p);bpy.ops.render.render(write_still=True)
