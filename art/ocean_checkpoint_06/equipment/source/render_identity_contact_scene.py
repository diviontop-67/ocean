"""One actual Blender orthographic showroom contact of four exported GLBs.
No generative imagery or fake geometry. Original art, no real mechanisms."""
import bpy,sys,math
from pathlib import Path
from mathutils import Vector
P=Path(__file__).resolve().parents[1];D=P/'delivery';bpy.ops.wm.read_factory_settings(use_empty=True)
sc=bpy.context.scene;sc.render.fps=30;f=Vector((1,-1.22,.72)).normalized();up0=Vector((0,0,1));right=up0.cross(f).normalized();up=f.cross(right).normalized()
for i,name in enumerate(('BubbleRepeater','SonicDisruptor','TetherHarpoon','ArcLance')):
 before=set(bpy.data.objects);bpy.ops.import_scene.gltf(filepath=str(D/name/(name+'.glb')));os=[o for o in bpy.data.objects if o not in before];root=next(o for o in os if o.parent is None);assert root.name.startswith('ModuleRoot')
 sc.frame_set(1);bpy.context.view_layer.update();vs=[o.matrix_world@Vector(v) for o in os if o.type=='MESH' for v in o.bound_box];c=Vector(tuple((min(v[k]for v in vs)+max(v[k]for v in vs))/2 for k in range(3)))
 root.location+=(right*((i%2)*3.0-1.5)+up*(1.34-(i//2)*2.68)-c)
world=bpy.data.worlds.new('SlateAmbient');world.use_nodes=True;sc.world=world;world.node_tree.nodes['Background'].inputs['Color'].default_value=(.04,.065,.09,1);world.node_tree.nodes['Background'].inputs['Strength'].default_value=.48
def light(name,pos,energy,col,size):
 d=bpy.data.lights.new(name,'AREA');d.energy=energy;d.color=col;d.shape='DISK';d.size=size;o=bpy.data.objects.new(name,d);sc.collection.objects.link(o);o.location=pos;o.rotation_euler=(-o.location).to_track_quat('-Z','Y').to_euler()
light('WideWarmKey',(4,-6,8),2100,(1,.94,.84),7);light('CoolFill',(5,7,6),1350,(.70,.88,1),7);light('BackEdge',(-6,-3,6),1800,(.58,.82,1),6)
c=bpy.data.cameras.new('ActualFourArtCamera');o=bpy.data.objects.new('ActualFourArtCamera',c);sc.collection.objects.link(o);sc.camera=o;c.type='ORTHO';c.ortho_scale=6.66;o.location=f*10;o.rotation_euler=(-o.location).to_track_quat('-Z','Y').to_euler()
sc.render.engine='CYCLES';sc.cycles.samples=10;sc.cycles.use_denoising=False;sc.cycles.use_adaptive_sampling=True;sc.cycles.adaptive_threshold=.08;sc.cycles.max_bounces=3;sc.cycles.diffuse_bounces=1
sc.render.resolution_x=1200;sc.render.resolution_y=1020;sc.render.resolution_percentage=100;sc.render.image_settings.file_format='PNG';sc.view_settings.view_transform='Standard';sc.view_settings.look='None';sc.view_settings.exposure=-.20
sc.render.filepath=str(D/'Mature_Identity_Actual_GLBS_Contact_Raw.png');bpy.ops.render.render(write_still=True)
