"""Actual fresh GLB re-import preview only; no geometry or asset changes."""
import bpy, math, sys
from pathlib import Path
from mathutils import Vector
ROOT=Path(__file__).resolve().parent.parent
args=sys.argv[sys.argv.index('--')+1:]if '--'in sys.argv else[]

def clear():
 bpy.ops.object.select_all(action='SELECT');bpy.ops.object.delete(use_global=False)
 for d in list(bpy.data.materials):
  if d.users==0:bpy.data.materials.remove(d)

def camera(pos,target,ortho=None,lens=26):
 d=bpy.data.cameras.new('ActualReviewCamera');o=bpy.data.objects.new('ActualReviewCamera',d);bpy.context.collection.objects.link(o);o.location=pos;o.rotation_euler=(Vector(target)-o.location).to_track_quat('-Z','Y').to_euler();d.lens=lens;d.clip_start=.08;d.clip_end=1500
 if ortho:d.type='ORTHO';d.ortho_scale=ortho
 bpy.context.scene.camera=o
 return o

def area(name,loc,target,energy,color,size):
 d=bpy.data.lights.new(name,'AREA');d.shape='DISK';d.energy=energy;d.color=color;d.size=size;o=bpy.data.objects.new(name,d);bpy.context.collection.objects.link(o);o.location=loc;o.rotation_euler=(Vector(target)-o.location).to_track_quat('-Z','Y').to_euler();return o

def stage(interior=False):
 s=bpy.context.scene;s.render.engine='BLENDER_EEVEE_NEXT' if '--eevee'in args else 'CYCLES';s.cycles.samples=34 if '--quick'not in args else 14;s.cycles.use_adaptive_sampling=True;s.cycles.adaptive_threshold=.12 if '--quick'in args else .065;s.cycles.adaptive_min_samples=4;s.cycles.max_bounces=3;s.cycles.transparent_max_bounces=6;s.cycles.diffuse_bounces=1;s.cycles.glossy_bounces=1;s.cycles.transmission_bounces=0
 # Cloud CPU only. Denoising uses validated CPU device in this environment.
 s.cycles.use_denoising=False
 # Render-only edge-preserving low noise compositor, not image generation.
 s.use_nodes=True;nt=s.node_tree;nt.nodes.clear();rl=nt.nodes.new('CompositorNodeRLayers');bl=nt.nodes.new('CompositorNodeBilateralblur');bl.iterations=3;bl.sigma_color=.075;bl.sigma_space=1.5;nt.links.new(rl.outputs['Image'],bl.inputs['Image']);nt.links.new(rl.outputs['Image'],bl.inputs['Determinator']);co=nt.nodes.new('CompositorNodeComposite');nt.links.new(bl.outputs['Image'],co.inputs[0])
 s.render.resolution_x=960 if '--quick'in args else 1152;s.render.resolution_y=720 if '--quick'in args else 864;s.render.resolution_percentage=100
 s.view_settings.view_transform='AgX';s.view_settings.look='AgX - Medium High Contrast';s.view_settings.exposure=.45
 w=bpy.data.worlds.new('WarmCoastalReviewWorld');w.use_nodes=True;w.node_tree.nodes['Background'].inputs[0].default_value=(.15,.23,.28,1);w.node_tree.nodes['Background'].inputs[1].default_value=.50;s.world=w
 # Large radius grounded neutral stage for silhouette, no mock graphic texture.
 bpy.ops.mesh.primitive_plane_add(size=800,location=(0,0,-.21));ob=bpy.context.object;ob.name='ReviewStageOnly';m=bpy.data.materials.new('PreviewStage');m.use_nodes=True;m.node_tree.nodes['Principled BSDF'].inputs['Base Color'].default_value=(.075,.12,.14,1);m.node_tree.nodes['Principled BSDF'].inputs['Roughness'].default_value=.85;ob.data.materials.append(m)
 area('WarmMorningKey',(-27,34,38),(0,0,4),22000,(1,.90,.74),24);area('SoftCoastalRim',(24,-19,32),(0,0,5),16000,(.60,.80,1),23);area('Fill',(23,33,19),(0,0,4),9000,(.84,.94,1),28)
 if interior:
  area('InteriorDiffuseOnly',(0,0,7.5),(0,0,0),1400,(1,.89,.72),5)
  area('OutsideWindowBounce',(-14,13,7),(0,0,3),2500,(.95,.98,1),10)
 return s

def render(key,view):
 clear();bpy.ops.import_scene.gltf(filepath=str(ROOT/'assets'/(key+'.glb')));br='Brine'in key;lock='Locked'in key;sg=1 if br else -1
 s=stage(view=='Interior')
 if view=='Hero':
  if lock:camera((sg*33,42,32),(0,0,.08),39.0)
  else:camera((sg*36,54,21),(0,0,5.0),42.0)
 elif view=='Interior':
  # Real floor-level viewing camera inside the actual shared side portal,
  # facing into the open viewing hall; no fake tank furniture or door edits.
  camera((-sg*7.65,0.0,4.25),(sg*5.4,5.5,3.7),None,20)
  s.render.resolution_x=960 if '--quick'in args else 1152;s.render.resolution_y=700 if '--quick'in args else 840
 elif view=='Front':camera((sg*1,67,17),(0,0,4.6),29.4)
 elif view=='Plan':camera((0,0,70),(0,0,0),32.2)
 fp=ROOT/'previews'/(key+'_IdentityFinal_'+view+'.png');s.render.filepath=str(fp);bpy.ops.render.render(write_still=True);print('ACTUAL_REVIEW_RENDER',key,view,fp,flush=True)

keys=['AquariumRoom_ReefWing','AquariumRoom_BrineGallery','AquariumLocked_ReefWing','AquariumLocked_BrineGallery']
for key in keys:
 if ('reef'in args and 'ReefWing'not in key)or('brine'in args and 'BrineGallery'not in key):continue
 if '--rooms'in args and 'Locked'in key:continue
 if '--locked'in args and 'Room'in key:continue
 if '--hero-only'in args:views=['Hero']
 elif '--interiors'in args:views=['Interior']if'Room'in key else[]
 else:views=['Hero','Interior']if'Room'in key else['Hero']
 for v in views:render(key,v)
