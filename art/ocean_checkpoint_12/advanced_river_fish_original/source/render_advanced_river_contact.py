"""One actual fresh-import Blender image for seven original river model
families; individually framed for shape review, no game scale/ownership claim."""
import sys,math,json,hashlib
from pathlib import Path
import bpy
from mathutils import Vector,Matrix
from bpy_extras.object_utils import world_to_camera_view
ROOT=Path(__file__).resolve().parents[1];sys.path.insert(0,str(Path(__file__).parent));from build_advanced_river_fish import SPEC
sha=lambda p:hashlib.sha256(p.read_bytes()).hexdigest()
bpy.ops.wm.read_factory_settings(use_empty=True);scene=bpy.context.scene
order=['ARAPAIMA','SILVER_AROWANA','ALLIGATOR_GAR','RIVER_STINGRAY','RED_BELLIED_PIRANHA','ELECTRIC_EEL','LAKE_STURGEON']
positions=[(-8.6,2.75),(-2.87,2.75),(2.87,2.75),(8.6,2.75),(-5.74,-2.75),(0,-2.75),(5.74,-2.75)]
rows=[];meshes_by=[]
for sp,(x,z) in zip(order,positions):
 s=SPEC[sp];p=ROOT/'models'/s['key']/(s['key']+'.glb');pre=set(scene.objects);bpy.ops.import_scene.gltf(filepath=str(p));objs=[q for q in scene.objects if q not in pre]
 arm=next(o for o in objs if o.type=='ARMATURE');arm.animation_data.action=None
 for tr in arm.animation_data.nla_tracks:tr.mute=True
 for b in arm.pose.bones:b.matrix_basis.identity()
 meshes=[q for q in objs if q.type=='MESH' and any(m.type=='ARMATURE'for m in q.modifiers)]
 assert len(meshes)==1;bpy.context.view_layer.update()
 v=[q.matrix_world@t.co for q in meshes for t in q.data.vertices];lo=Vector(tuple(min(t[i]for t in v)for i in range(3)));hi=Vector(tuple(max(t[i]for t in v)for i in range(3)));center=(lo+hi)*.5
 # The ray naturally needs an elevated dorsal view to read the disc and
 # true ocellus pattern; other silhouettes use restrained side/3-quarter.
 tilt=math.radians(70 if sp=='RIVER_STINGRAY' else 12 if sp in ('ALLIGATOR_GAR','LAKE_STURGEON','ARAPAIMA')else 5)
 yaw=math.radians(-9 if sp in ('ALLIGATOR_GAR','LAKE_STURGEON','ARAPAIMA')else -4)
 rot=Matrix.Rotation(tilt,4,'X')@Matrix.Rotation(yaw,4,'Z')
 q=[rot@(t-center)for t in v]
 vmin=Vector(tuple(min(t[i]for t in q)for i in range(3)));vmax=Vector(tuple(max(t[i]for t in q)for i in range(3)));mid=(vmin+vmax)*.5
 scale=min(4.93/(vmax.x-vmin.x),3.75/(vmax.z-vmin.z));target=Vector((x,0,z+.21));T=Matrix.Translation(target-mid*scale)@Matrix.Scale(scale,4)@rot@Matrix.Translation(-center)
 for ob in objs:
  if ob.parent not in objs:ob.matrix_world=T@ob.matrix_world
 rows.append({'ProposedSpeciesId':sp,'DisplayName':s['label'],'ExactActualNearGLBSHA256':sha(p),'ActualNeutralRestDimsBlender':list(hi-lo),'ArtistBodyLengthReference':s['L'],'DisplayOnlyFramingScale':scale,'ActualViewTiltDeg':math.degrees(tilt),'ActualViewYawDeg':math.degrees(yaw),'DisplayCenterBlender':list(target),'NoLiveStatsOrSpawn':True})
 meshes_by.append(meshes)
scene.render.engine='CYCLES';scene.cycles.device='CPU';scene.cycles.samples=20;scene.cycles.use_denoising=False;scene.render.threads_mode='FIXED';scene.render.threads=1
scene.render.resolution_x=2400;scene.render.resolution_y=1300;scene.render.resolution_percentage=100;scene.render.image_settings.file_format='PNG';scene.render.film_transparent=False
scene.view_settings.view_transform='AgX';scene.view_settings.look='AgX - Medium High Contrast';scene.view_settings.exposure=.30
world=bpy.data.worlds.new('ActualRiverStudio');scene.world=world;world.use_nodes=True;world.node_tree.nodes['Background'].inputs[0].default_value=(.018,.057,.08,1);world.node_tree.nodes['Background'].inputs[1].default_value=.65
def light(name,loc,col,energy,size):
 d=bpy.data.lights.new(name,'AREA');d.energy=energy;d.color=col;d.shape='DISK';d.size=size;o=bpy.data.objects.new(name,d);scene.collection.objects.link(o);o.location=loc;o.rotation_euler=(-o.location).to_track_quat('-Z','Y').to_euler()
light('Broad Warm Key',(1,-10,7),(1,.92,.81),4300,14)
light('Cyan Upper Back',(-4,7,5),(.65,.85,1),3500,13)
light('Neutral Eye Rim',(7,-8,-3),(.94,.98,1),2200,10)
d=bpy.data.cameras.new('ActualReview');cam=bpy.data.objects.new('ActualReview',d);scene.collection.objects.link(cam);cam.location=(0,-32,0);cam.rotation_euler=(-cam.location).to_track_quat('-Z','Y').to_euler();d.type='ORTHO';d.ortho_scale=24.3;scene.camera=cam
bpy.context.view_layer.update()
for r,meshes in zip(rows,meshes_by):
 uv=[world_to_camera_view(scene,cam,o.matrix_world@v.co)for o in meshes for v in o.data.vertices];w=scene.render.resolution_x;h=scene.render.resolution_y
 b=[int(min(v.x for v in uv)*w),int((1-max(v.y for v in uv))*h),int(max(v.x for v in uv)*w),int((1-min(v.y for v in uv))*h)]
 assert min(b)>=0 and b[2]<=w and b[3]<=h;r['ActualProjectedBoundsPixels']=b
 # no camera occlusion of adjacent actual fish
for i,a in enumerate(rows):
 for b in rows[i+1:]:
  x,y=a['ActualProjectedBoundsPixels'],b['ActualProjectedBoundsPixels'];assert x[2]+6<y[0]or y[2]+6<x[0]or x[3]+6<y[1]or y[3]+6<x[1]
out=ROOT/'preview';out.mkdir(exist_ok=True);p=out/'AdvancedRiver7_Actual_Source_Raw.png';scene.render.filepath=str(p);bpy.ops.render.render(write_still=True)
p.with_suffix('.json').write_text(json.dumps({'SourceOnly':True,'NativeStudioVerified':False,'ExactActualRenderSHA256':sha(p),'Renderer':'Blender actual seven fresh GLB imports and neutral rig poses','IndividuallyFramedNoSharedPhysicalScaleClaim':True,'ActualSevenModelRows':rows,'Resolution':[scene.render.resolution_x,scene.render.resolution_y],'NoGameplayAdmission':True},indent=2)+'\n')
print('ACTUAL_RIVER_RAW_CONTACT',sha(p),flush=True)
