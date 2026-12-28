"""Actual neutral marine art hero from independent fresh GLB imports."""
from pathlib import Path
import bpy,math,sys,json,os
from mathutils import Vector
ROOT=Path(__file__).resolve().parent.parent
args=sys.argv[sys.argv.index('--')+1:]if '--'in sys.argv else[]
def point(o,p):o.rotation_euler=(Vector(p)-o.location).to_track_quat('-Z','Y').to_euler()
def render(key):
 bpy.ops.object.select_all(action='SELECT');bpy.ops.object.delete(use_global=False)
 bpy.ops.import_scene.gltf(filepath=str(ROOT/'assets'/(key+'.glb')));d=json.loads((ROOT/'reports'/(key+'.json')).read_text());R=d['HorizontalRadius'];H=d['MaxY'];grove='Grove'in key
 s=bpy.context.scene;s.render.engine='CYCLES';s.cycles.samples=int(os.environ.get('GROVE_RENDER_SAMPLES','24'));s.cycles.use_denoising=False;s.cycles.use_adaptive_sampling=True;s.cycles.adaptive_threshold=.10;s.cycles.adaptive_min_samples=4;s.cycles.max_bounces=4;s.cycles.diffuse_bounces=1;s.cycles.glossy_bounces=1;s.cycles.transparent_max_bounces=4
 s.render.resolution_x=960 if grove else 1100;s.render.resolution_y=1100 if grove else 850;s.render.resolution_percentage=100;s.render.image_settings.file_format='PNG';s.render.film_transparent=False;s.view_settings.view_transform='AgX';s.view_settings.look='AgX - Medium High Contrast';s.view_settings.exposure=.39
 w=bpy.data.worlds.new('MarineReview');s.world=w;w.use_nodes=True;w.node_tree.nodes['Background'].inputs['Color'].default_value=(.034,.115,.17,1);w.node_tree.nodes['Background'].inputs['Strength'].default_value=.35
 bpy.ops.mesh.primitive_plane_add(size=600,location=(0,0,d['GroundMin']-.006));o=bpy.context.object;m=bpy.data.materials.new('ActualPreviewStageOnly');m.use_nodes=True;m.node_tree.nodes['Principled BSDF'].inputs['Base Color'].default_value=(.032,.071,.075,1);m.node_tree.nodes['Principled BSDF'].inputs['Roughness'].default_value=.84;o.data.materials.append(m)
 def area(name,p,power,col,size,target):
  a=bpy.data.lights.new(name,'AREA');a.energy=power;a.color=col;a.shape='DISK';a.size=size;o=bpy.data.objects.new(name,a);s.collection.objects.link(o);o.location=p;point(o,target)
 target=(0,0,H*.45)
 if grove:
  area('FilteredTopSun',(-R*1.8,-R*1.4,H*1.42),6200,(.82,.96,1),R*1.8,target);area('WarmLeafFront',(R*1.6,-R*2.0,H*.68),3600,(1,.93,.69),R*1.3,target);area('CanopyTealRim',(R*1.22,R*2.0,H*1.14),5400,(.34,.86,1),R*1.6,target);area('LowHoldfastFill',(-R*.25,-R*2.0,2.0),1400,(.76,1,.94),R*1.0,(0,0,1))
  cpos=(R*2.25,-R*3.6,H*.86);target=(0,0,H*.48);scale=H*1.30
 else:
  area('WarmReefKey',(-R*1.9,-R*1.5,H*1.8),5800,(1,.89,.72),R*1.55,target);area('ColorRichFront',(R*1.25,-R*2.5,H*.96),2500,(.72,.96,1),R*1.25,target);area('CyanRim',(R*1.75,R*1.6,H*1.45),4200,(.35,.76,1),R*1.30,target)
  cpos=(R*2.20,-R*3.6,H*1.28);target=(0,0,H*.46);scale=max(2.55*R,H*1.88)
 if '--rear'in args:cpos=(-cpos[0],-cpos[1],cpos[2])
 cd=bpy.data.cameras.new('ActualHeroCamera');o=bpy.data.objects.new('ActualHeroCamera',cd);s.collection.objects.link(o);o.location=cpos;point(o,target);cd.type='ORTHO';cd.ortho_scale=scale;cd.clip_end=1000;s.camera=o
 # Modest edge-preserving compositor only on actual rendered samples.
 s.use_nodes=True;nt=s.node_tree;nt.nodes.clear();rl=nt.nodes.new('CompositorNodeRLayers');bl=nt.nodes.new('CompositorNodeBilateralblur');bl.iterations=2;bl.sigma_color=.09;bl.sigma_space=1.3;nt.links.new(rl.outputs['Image'],bl.inputs[0]);nt.links.new(rl.outputs['Image'],bl.inputs[1]);out=nt.nodes.new('CompositorNodeComposite');nt.links.new(bl.outputs[0],out.inputs[0]);
 fp=ROOT/'previews'/(key+('_AnatomicalFinal'if '--final'in args else'')+('_Rear'if '--rear'in args else'_Hero')+'.png');s.render.filepath=str(fp);bpy.ops.render.render(write_still=True);print('ACTUAL_HABITAT_RENDER',key,fp,flush=True)
for k in ['Habitat_GiantKelpHoldfastGrove_A','Habitat_PlateCoralShelf_A']:
 if not args or k in args or ('grove'in args and 'Grove'in k)or('plate'in args and 'Plate'in k):render(k+('_LOD1'if '--lod'in args else''))
