#!/usr/bin/env python3
"""Single actual source contact sheet at normalized presentation scale. Fresh
import genuine skinned near GLBs; no fictitious meshes, no gameplay or Studio.
Each cell's solo rendered image may be cropped for review without alteration.
"""
import bpy,math,sys,hashlib,json
from pathlib import Path
from mathutils import Vector,Matrix
sys.path.insert(0,str(Path(__file__).resolve().parent))
from build_starter_specialists import S
P=Path(__file__).resolve().parents[1];sha=lambda p:hashlib.sha256(p.read_bytes()).hexdigest()
bpy.ops.wm.read_factory_settings(use_empty=True);scene=bpy.context.scene
scene.render.engine='CYCLES';scene.cycles.samples=24;scene.cycles.use_denoising=False;scene.cycles.max_bounces=5;scene.cycles.transparent_max_bounces=6;scene.render.resolution_x=1600;scene.render.resolution_y=1140;scene.render.resolution_percentage=100;scene.render.image_settings.file_format='PNG';scene.render.film_transparent=False;scene.world=bpy.data.worlds.new('MarineOriginStudio');scene.world.use_nodes=True;scene.world.node_tree.nodes['Background'].inputs['Color'].default_value=(.047,.11,.145,1);scene.world.node_tree.nodes['Background'].inputs['Strength'].default_value=.32;scene.view_settings.view_transform='AgX';scene.view_settings.look='AgX - Medium High Contrast';scene.view_settings.exposure=-.20
# A common camera basis and equalized artistic lengths for morphology review.
cd=bpy.data.cameras.new('ActualFishReview_Camera');cam=bpy.data.objects.new('ActualFishReview_Camera',cd);scene.collection.objects.link(cam);cam.location=(0,-23,6);cam.rotation_euler=(-cam.location).to_track_quat('-Z','Y').to_euler();cd.type='ORTHO';cd.ortho_scale=11.9;scene.camera=cam
rot=cam.rotation_euler.to_matrix();right=rot@Vector((1,0,0));up=rot@Vector((0,1,0));forward=rot@Vector((0,0,-1))
# 2 columns, 3 rows. Glass side, anchor over-shoulder, Hillstream dorsal,
# Ranchu elevated rearward 3/4, koi top 3/4, all physically actual mesh geometry.
positions=[(-3.,2.73),(3.,2.73),(-3.,-.05),(3.,-.05),(0.,-2.84)]
angles={'GlassCatfish':(.02,0.,-.12),'DwarfAnchorCatfish':(.64,.03,-.25),'HillstreamLoach':(1.18,.03,-.09),'RanchuGoldfish':(.40,.04,.22),'JuvenileKoi':(.63,.05,-.20)}
rows=[]
for (key,s),(x,y)in zip(S.items(),positions):
 d=P/'models'/s['key'];p=d/(s['key']+'.glb');assert sha(p)==json.loads((d/(s['key']+'_stats.json')).read_text())['sha256'];before=set(bpy.context.scene.objects);bpy.ops.import_scene.gltf(filepath=str(p));bpy.context.view_layer.update();imp=[o for o in bpy.context.scene.objects if o not in before];roots=[o for o in imp if o.parent not in imp];arm=next(o for o in imp if o.type=='ARMATURE');arm.animation_data.action=None
 for tr in arm.animation_data.nla_tracks:tr.mute=True
 for bone in arm.pose.bones:bone.matrix_basis.identity()
 parent=bpy.data.objects.new('ReviewOnly_'+key,None);scene.collection.objects.link(parent)
 for o in roots:
  mw=o.matrix_world.copy();o.parent=parent;o.matrix_world=mw
 at=right*x+up*y;parent.location=at;scale=4.05/s['L'];parent.scale=(scale,)*3;parent.rotation_euler=angles[key]
 rows.append({'VisualAsset':s['key'],'NearGLBSHA256':sha(p),'ScientificReference':s['scientific'],'PresentationScale':scale,'AngleXYZ_Radians':angles[key],'GridCenterXY':(x,y),'NativeStudio':False})
 def area(n,loc,target,color,power,size):
  data=bpy.data.lights.new(n,'AREA');data.energy=power;data.color=color;data.shape='DISK';data.size=size;o=bpy.data.objects.new(n,data);scene.collection.objects.link(o);o.location=loc;o.rotation_euler=(target-o.location).to_track_quat('-Z','Y').to_euler()
 # Soft independent light from camera/above, no extra visible geometry.
 area('Key_'+key,at+Vector((1.6,-3.3,4.4)),at,(1.,.92,.81),235,4.8)
 area('Fill_'+key,at+Vector((-1.3,-3.5,-1.3)),at,(.76,.90,1.),85,3.4)
 area('Rim_'+key,at+Vector((-.7,2.3,3.4)),at,(.62,.83,1.),175,3.6)
 bpy.context.view_layer.update()
# Background plane not needed; exact sky studio color. No source edits.
scene.render.filepath=str(P/'previews'/'StarterSpecialists_ActualRawContact.png');bpy.ops.render.render(write_still=True)
(P/'reports'/'STARTER_SPECIALIST_PREVIEW_ORIGINS.json').write_text(json.dumps({'Source':'Actual fresh near GLB imports; normalized art review scale, not gameplay size','NativeStudio':False,'Camera':{'RenderWidth':1600,'RenderHeight':1140,'OrthographicWidth':11.9},'Rows':rows},indent=2));print('ACTUAL STARTER SPECIALIST CONTACT',flush=True)
