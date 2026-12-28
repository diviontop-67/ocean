"""Render the actual optimized game asset opened from its saved Blender file.
No concept art, no fake native Studio claim."""
import bpy,sys,math
from pathlib import Path
from mathutils import Vector
args=sys.argv[sys.argv.index('--')+1:]
out=Path(args[0]);frame=int(args[1])if len(args)>1 else 1
side=float(args[2])if len(args)>2 else -1
label=args[3]if len(args)>3 else 'hero'
scene=bpy.context.scene;root=bpy.data.objects['SubRoot'];scene.frame_set(frame);bpy.context.view_layer.update()
meshes=[o for o in root.children_recursive if o.type=='MESH']
pts=[o.matrix_world@Vector(corner)for o in meshes for corner in o.bound_box]
lo=Vector(tuple(min(v[i]for v in pts)for i in range(3)));hi=Vector(tuple(max(v[i]for v in pts)for i in range(3)))
center=(lo+hi)*.5;size=hi-lo;q=max(1.,size.x/12)
stage=bpy.data.collections.new('ActualProductRenderOnly');scene.collection.children.link(stage)
def stageobj(o):
 for old in list(o.users_collection):old.objects.unlink(o)
 stage.objects.link(o)
bpy.ops.mesh.primitive_plane_add(size=200,location=(center.x,0,lo.z-.66*q));floor=bpy.context.object;floor.name='ProductRenderFloor';stageobj(floor)
floor_mat=bpy.data.materials.new('Slate Studio Ground');floor_mat.use_nodes=True;bs=floor_mat.node_tree.nodes['Principled BSDF'];bs.inputs['Base Color'].default_value=(.025,.048,.071,1);bs.inputs['Metallic'].default_value=.07;bs.inputs['Roughness'].default_value=.79;floor.data.materials.append(floor_mat)
world=bpy.data.worlds.new('Ocean soft ambient');world.use_nodes=True;scene.world=world;bg=world.node_tree.nodes['Background'];bg.inputs['Color'].default_value=(.05,.076,.12,1);bg.inputs['Strength'].default_value=.42
def light(name,loc,power,col,radius):
 d=bpy.data.lights.new(name,'AREA');d.energy=power*q*q;d.color=col;d.shape='DISK';d.size=radius*q
 o=bpy.data.objects.new(name,d);stage.objects.link(o);o.location=center+Vector(loc)*q;o.rotation_euler=(center-o.location).to_track_quat('-Z','Y').to_euler()
light('Broad warm key',(6,side*8,11.5),2300,(1,.94,.87),9.0)
light('Soft opposite sea blue fill',(4,-side*10,7),1400,(.59,.80,1),10)
light('Aft edge cyan',(-11,side*2.5,8),2450,(.48,.83,1),7)
light('Front underside bounce',(8,side*3.5,.75),480,(.68,.83,.95),6)
light('Overhead metallic strip',(-1.5,1,14),1300,(.92,.96,1),7)
camera=bpy.data.cameras.new('ActualSourceModelCamera');cam=bpy.data.objects.new('ActualSourceModelCamera',camera);stage.objects.link(cam);scene.camera=cam;camera.type='ORTHO'
direction=Vector((1,side*1.17,.59 if frame==1 else .48)).normalized()
if label=='port':direction=Vector((.78,side*1.38,.36)).normalized()
if label=='capture':direction=Vector((.75,side*1.35,.35)).normalized()
target=center+Vector((0,0,.10*q));cam.location=target+direction*36*q;cam.rotation_euler=(target-cam.location).to_track_quat('-Z','Y').to_euler()
bpy.context.view_layer.update();m=cam.matrix_world.inverted();pp=[m@p for p in pts]
width=max(v.x for v in pp)-min(v.x for v in pp);height=max(v.y for v in pp)-min(v.y for v in pp)
# Camera film dimensions 4:3. Preserve exact actual shape extents and space.
camera.ortho_scale=max(width,height*4/3)*1.20
scene.render.engine='CYCLES';scene.cycles.samples=10;scene.cycles.use_denoising=False;scene.cycles.use_adaptive_sampling=True;scene.cycles.adaptive_threshold=.078;scene.cycles.max_bounces=4;scene.cycles.diffuse_bounces=2;scene.cycles.glossy_bounces=2;scene.cycles.transmission_bounces=3;scene.cycles.transparent_max_bounces=6
scene.render.threads_mode='FIXED';scene.render.threads=2;scene.render.resolution_x=900;scene.render.resolution_y=675;scene.render.resolution_percentage=100;scene.render.image_settings.file_format='PNG'
scene.view_settings.view_transform='Standard';scene.view_settings.look='None';scene.view_settings.exposure=-.35
scene.render.filepath=str(out);bpy.ops.render.render(write_still=True)
