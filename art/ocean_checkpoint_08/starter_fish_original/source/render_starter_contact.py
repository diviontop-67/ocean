"""Actual near GLB source-art preview contact (not native Studio)."""
from pathlib import Path
import bpy,sys,math,json,hashlib
from mathutils import Vector,Matrix
from bpy_extras.object_utils import world_to_camera_view
ROOT=Path(__file__).resolve().parents[1]
sys.path.insert(0,str(Path(__file__).parent));from build_starter_fish import SPEC
SHA=lambda p:hashlib.sha256(p.read_bytes()).hexdigest()
args=sys.argv[sys.argv.index('--')+1:] if '--'in sys.argv else []
ids=args[0].split(',');label=args[1]
bpy.ops.wm.read_factory_settings(use_empty=True);scene=bpy.context.scene
n=len(ids);cols=4 if n>=9 else 2 if n==4 else 3;rows=(n+cols-1)//cols;spacingX=4.35;spacingZ=3.7;source=[];review_meshes=[]
for j,sp in enumerate(ids):
 s=SPEC[sp];p=ROOT/'models'/s['key']/(s['key']+'.glb');before=set(scene.objects);bpy.ops.import_scene.gltf(filepath=str(p));objs=[o for o in scene.objects if o not in before];arm=next(o for o in objs if o.type=='ARMATURE');arm.animation_data.action=None
 for track in arm.animation_data.nla_tracks:track.mute=True
 for bone in arm.pose.bones:bone.matrix_basis.identity()
 bpy.context.view_layer.update()
 mesh=[o for o in objs if o.type=='MESH'and any(m.type=='ARMATURE'for m in o.modifiers)]
 assert len(mesh)==1
 # True relative physical length preserved (same studs-to-screen ratio).
 v=[o.matrix_world@v.co for o in mesh for v in o.data.vertices];lo=Vector(tuple(min(q[i]for q in v)for i in range(3)));hi=Vector(tuple(max(q[i]for q in v)for i in range(3)));center=(lo+hi)*.5
 col=j%cols;row=j//cols;position=Vector(((col-(cols-1)*.5)*spacingX,0,((rows-1)*.5-row)*spacingZ+.18))
 for o in objs:
  if o.parent not in objs:o.matrix_world=Matrix.Translation(position-center)@o.matrix_world
 review_meshes.append(mesh);source.append({'ProposedSpeciesId':sp,'DisplayName':s['label'],'ActualGLBSHA256':SHA(p),'ArtistLengthStuds':s['L'],'MeasuredRestDimensions':list(hi-lo),'PositionBlender':list(position)})
# Common reflection-free navy studio and soft directional lighting.
scene.render.engine='BLENDER_EEVEE_NEXT';scene.eevee.taa_render_samples=12
scene.render.resolution_x=1800 if cols==4 else 1440 if cols==3 else 1150;scene.render.resolution_y=1350 if cols==4 else 680 if rows==1 else 1120;scene.render.resolution_percentage=100
scene.render.image_settings.file_format='PNG';scene.render.film_transparent=False;scene.view_settings.view_transform='AgX';scene.view_settings.look='AgX - Medium High Contrast';scene.view_settings.exposure=.30
w=bpy.data.worlds.new('ReviewOcean');scene.world=w;w.use_nodes=True;w.node_tree.nodes['Background'].inputs[0].default_value=(.018,.052,.078,1);w.node_tree.nodes['Background'].inputs[1].default_value=.52
def light(name,loc,c,power,size):
 d=bpy.data.lights.new(name,'AREA');d.energy=power;d.color=c;d.shape='DISK';d.size=size;d.use_shadow=False;o=bpy.data.objects.new(name,d);scene.collection.objects.link(o);o.location=Vector(loc);o.rotation_euler=(-o.location).to_track_quat('-Z','Y').to_euler()
light('WarmBroadFace',(1,-7,6),(1,.91,.80),2150,10)
light('CyanRim',(-2,5,4),(.61,.86,1),1600,9)
light('NeutralEye',(4,-6,-2),(.94,.98,1),1050,8)
d=bpy.data.cameras.new('ActualReview');o=bpy.data.objects.new('ActualReview',d);scene.collection.objects.link(o);o.location=(.35,-22,1.3);o.rotation_euler=(-Vector(o.location)).to_track_quat('-Z','Y').to_euler();d.type='ORTHO';d.ortho_scale=spacingX*cols+.72;scene.camera=o
bpy.context.view_layer.update()
for row,mesh in zip(source,review_meshes):
 coords=[world_to_camera_view(scene,o,m.matrix_world@v.co)for m in mesh for v in m.data.vertices];w=scene.render.resolution_x;h=scene.render.resolution_y;row['ActualProjectedBoundsPixels']=[int(min(v.x for v in coords)*w),int((1-max(v.y for v in coords))*h),int(max(v.x for v in coords)*w),int((1-min(v.y for v in coords))*h)]
path=ROOT/'preview';path.mkdir(exist_ok=True);p=path/(label+'_ACTUAL.png');scene.render.filepath=str(p);bpy.ops.render.render(write_still=True)
p.with_suffix('.json').write_text(json.dumps({'SourceOnly':True,'NativeStudioVerified':False,'ActualNearGLBReimports':source,'Resolution':[scene.render.resolution_x,scene.render.resolution_y],'SourceRenderSHA256':SHA(p),'Grid':[cols,rows],'UniformWorldUnits':True,'Stage':'Proposed new starter art, no live species activation'},indent=2)+'\n')
print('ACTUAL CONTACT',p,SHA(p),flush=True)
