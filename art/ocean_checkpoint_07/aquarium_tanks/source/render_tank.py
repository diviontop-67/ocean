"""Actual exported tank and separate approved source fish, in offline source
presentation pose. No baked occupants, no invented gameplay, not Studio."""
from pathlib import Path
import bpy,sys,math,json,hashlib
from mathutils import Vector,Matrix
P=Path(__file__).resolve().parents[1];D=P/'delivery';fam=sys.argv[sys.argv.index('--')+1]
out=D/fam;name='AquariumTank_'+fam;data=json.load(open(D/'ACTUAL_EXHIBIT_PREVIEW_SAMPLE_POSES.json'))[fam]
bpy.ops.wm.read_factory_settings(use_empty=True);sc=bpy.context.scene
def import_art(path):
 before=set(bpy.data.objects);bpy.ops.import_scene.gltf(filepath=str(path));obs=[o for o in bpy.data.objects if o not in before];return obs
obs=import_art(out/(name+'.glb'));w,h,d=data['Tank']['Size'];center=Vector((0,0,h*.49))
def fish():
 key=data['ArtKey'];f=P.parent/'creatures/models'/key/(key+'.glb');assert f.exists(),str(f)
 assert hashlib.sha256(f.read_bytes()).hexdigest()==data['ArtSHA'],(key,'actual source fish SHA mismatch')
 objs=import_art(f);r=bpy.data.objects.new('SeparateExistingActualSourceFishPreview',None);sc.collection.objects.link(r)
 for o in objs:
  if o.parent is None:
   m=o.matrix_world.copy();o.parent=r;o.matrix_world=m
 scale=data['Fit']['Scale'];pose=data['Pose'];c=data['SourceCenter'];# GLTF (X,Y,Z) -> Blender(X,-Z,Y)
 ctr=Vector((c[0],-c[2],c[1]));yaw=math.atan2(-pose['HeadingZ'],pose['HeadingX']);rot=Matrix.Rotation(yaw,3,'Z')
 at=Vector((pose['X'],-pose['Z'],data['Tank']['Center'][1]+pose['Y']))
 r.rotation_euler[2]=yaw;r.scale=(scale,)*3;r.location=at-rot@(ctr*scale)
 bpy.context.view_layer.update()
 return r
# A real staged floor/backdrop only, not part of GLB.
bpy.ops.mesh.primitive_plane_add(size=max(200,2*d),location=(0,0,-.035));o=bpy.context.object;o.name='PreviewOnlyFloor';mat=bpy.data.materials.new('WarmNeutralStudio');mat.use_nodes=True;bs=mat.node_tree.nodes.get('Principled BSDF');bs.inputs['Base Color'].default_value=(.14,.23,.26,1);bs.inputs['Roughness'].default_value=.8;o.data.materials.append(mat)
world=bpy.data.worlds.new('OceanAmbientStudio');world.use_nodes=True;sc.world=world;bg=world.node_tree.nodes['Background'];bg.inputs[0].default_value=(.19,.28,.34,1);bg.inputs[1].default_value=.51
q=max(w/8,d/5)
def aim(o,t):o.rotation_euler=(t-o.location).to_track_quat('-Z','Y').to_euler()
def area(n,p,e,col,size):
 l=bpy.data.lights.new(n,'AREA');l.energy=e*q*q;l.color=col;l.shape='DISK';l.size=size*q;o=bpy.data.objects.new(n,l);sc.collection.objects.link(o);o.location=center+Vector(p)*q;aim(o,center)
area('WarmCabinetKey',(7,9,11),1300,(1,.89,.72),8);area('CoolWaterFill',(-8,5,8),850,(.64,.84,1),8);area('RearWaterRim',(0,-10,10),1900,(.65,.87,1),7);area('TopClearGlassSoftbox',(1,1,13),1600,(1,.94,.82),8)
c=bpy.data.cameras.new('ActualTankCamera');o=bpy.data.objects.new('ActualTankCamera',c);sc.collection.objects.link(o);sc.camera=o;c.type='ORTHO'
# Diagonal front view deliberately displays actual tank depth, window and
# cabinet; for long boss tank slightly stronger side view to see body.
direction=Vector((1.02,1.65,.47) if fam!='Apex' else (1.85,.94,.65)).normalized();o.location=center+direction*max(w,d,h)*4;aim(o,center);bpy.context.view_layer.update()
pts=[o0.matrix_world@Vector(p)for o0 in obs if o0.type=='MESH' for p in o0.bound_box];proj=[o.matrix_world.inverted()@p for p in pts];c.ortho_scale=max(max(v.x for v in proj)-min(v.x for v in proj),(max(v.y for v in proj)-min(v.y for v in proj))*4/3)*1.24
sc.render.engine='CYCLES';sc.cycles.samples=14;sc.cycles.use_denoising=False;sc.cycles.use_adaptive_sampling=True;sc.cycles.adaptive_threshold=.075;sc.cycles.max_bounces=6;sc.cycles.diffuse_bounces=2;sc.cycles.transparent_max_bounces=8
sc.render.resolution_x=900;sc.render.resolution_y=675;sc.render.resolution_percentage=100;sc.render.image_settings.file_format='PNG';sc.view_settings.view_transform='AgX';sc.view_settings.look='AgX - Medium High Contrast';sc.view_settings.exposure=.10
fish()
sc.render.filepath=str(out/(name+'_Actual_SourceFish_Raw.png'));bpy.ops.render.render(write_still=True)
