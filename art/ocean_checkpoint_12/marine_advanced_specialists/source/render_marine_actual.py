#!/usr/bin/env python3
"""One actual near-GLB source review sheet, not Studio, every specimen at
normalized editorial framing, front + X. Original color atlas and true geometry."""
import bpy,math,sys,json,hashlib
from pathlib import Path
from mathutils import Vector
sys.path.insert(0,str(Path(__file__).resolve().parent))
from build_marine_advanced import S
P=Path(__file__).resolve().parents[1];sha=lambda p:hashlib.sha256(p.read_bytes()).hexdigest()
bpy.ops.wm.read_factory_settings(use_empty=True);scene=bpy.context.scene;scene.render.engine='CYCLES';scene.cycles.samples=20;scene.cycles.use_denoising=False;scene.cycles.max_bounces=3;scene.render.resolution_x=1440;scene.render.resolution_y=1440;scene.render.resolution_percentage=100;scene.render.image_settings.file_format='PNG';scene.render.film_transparent=False
world=bpy.data.worlds.new('OceanReview');scene.world=world;world.use_nodes=True;world.node_tree.nodes['Background'].inputs['Color'].default_value=(.035,.078,.126,1);world.node_tree.nodes['Background'].inputs['Strength'].default_value=.45;scene.view_settings.view_transform='AgX';scene.view_settings.look='AgX - Medium High Contrast';scene.view_settings.exposure=.0
camdata=bpy.data.cameras.new('Camera');cam=bpy.data.objects.new('Camera',camdata);scene.collection.objects.link(cam);cam.location=(0,-28,6);cam.rotation_euler=(-cam.location).to_track_quat('-Z','Y').to_euler();camdata.type='ORTHO';camdata.ortho_scale=13;scene.camera=cam
rot=cam.rotation_euler.to_matrix();right=rot@Vector((1,0,0));up=rot@Vector((0,1,0));positions=[(-3.18,4.63),(3.18,4.63),(-3.18,1.54),(3.18,1.54),(-3.18,-1.56),(3.18,-1.56),(0,-4.5)]
angles={'Hammerhead':(.81,.10,.31),'LeopardShark':(.44,.10,-.15),'MantaRay':(1.12,.0,.23),'BluefinTuna':(.26,.04,-.15),'Barracuda':(.30,.08,.08),'ReefGrouper':(.32,-.04,-.20),'Seahorse':(.09,.05,-.11)}
rows=[]
for (k,s),(x,y)in zip(S.items(),positions):
 d=P/'models'/s['key'];p=d/(s['key']+'.glb');stats=json.loads((d/(s['key']+'_stats.json')).read_text());assert sha(p)==stats['sha256'];old=set(scene.objects);bpy.ops.import_scene.gltf(filepath=str(p));bpy.context.view_layer.update();objs=[o for o in scene.objects if o not in old];arm=next(o for o in objs if o.type=='ARMATURE');arm.animation_data.action=None
 for t in arm.animation_data.nla_tracks:t.mute=True
 for bone in arm.pose.bones:bone.matrix_basis.identity()
 bpy.context.view_layer.update();parent=bpy.data.objects.new('Review_'+k,None);scene.collection.objects.link(parent)
 for o in objs:
  if o.parent not in objs:mw=o.matrix_world.copy();o.parent=parent;o.matrix_world=mw
 scale=(2.85 if k=='MantaRay'else 2.55 if k=='Seahorse'else 4.92)/max(stats['RestDimensions']);parent.scale=(scale,)*3;parent.rotation_euler=angles[k];bpy.context.view_layer.update()
 center=(Vector(stats['RestMin'])+Vector(stats['RestMax']))*.5;at=right*x+up*y;parent.location=at-parent.rotation_euler.to_matrix()@(center*scale)
 rows.append({'SourceVisualKey':s['key'],'CommonName':s['common'],'ActualNearSHA256':sha(p),'ActualSourceRestDimensions':stats['RestDimensions'],'ScaleForReview':scale,'AngleXYZ':angles[k],'GridXY':(x,y),'SourceOnly':True})
 def area(n,loc,target,col,power,size):
  l=bpy.data.lights.new(n,'AREA');l.energy=power;l.color=col;l.shape='DISK';l.size=size;o=bpy.data.objects.new(n,l);scene.collection.objects.link(o);o.location=loc;o.rotation_euler=(target-loc).to_track_quat('-Z','Y').to_euler()
 area('Key_'+k,at+Vector((2.,-3.7,4.0)),at,(1,.93,.84),255,4.6);area('Fill_'+k,at+Vector((-1.7,-3.1,-1.9)),at,(.74,.91,1),103,3.6);area('Rim_'+k,at+Vector((-.65,2.7,3.8)),at,(.64,.84,1),182,3.4)
out=P/'previews';out.mkdir(exist_ok=True);scene.render.filepath=str(out/'MarineAdvanced_ActualRawContact.png');bpy.ops.render.render(write_still=True)
(P/'reports').mkdir(exist_ok=True);(P/'reports'/'MarineAdvanced_ActualPreviewSource.json').write_text(json.dumps({'Source':'True near GLB imports and editor-only uniform scale, not runtime size or native Studio','Rows':rows,'RenderSHA256':sha(out/'MarineAdvanced_ActualRawContact.png'),'NativeVerified':False},indent=2))
