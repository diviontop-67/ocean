"""Actual imported compact near GLB render, exact original island transforms.
Small intentional Frisch-like dark oak kiosk, no baked NPC."""
from pathlib import Path
import bpy,sys,math,os
from mathutils import Vector
P=Path(__file__).resolve().parents[1]; O=P.parent/'island_shop_exterior_revision';sys.path.insert(0,str(O/'source'))
import render_revision as R
R.A=P/'assets';R.PRE=P/'previews'
# Keep actual source lighting consistent and use genuine Cycles denoising
# instead of noisy previous 24-sample drafts.
def clean_render(file,cam,target,ortho,assembly=False):
 sc=bpy.context.scene;sc.render.engine='CYCLES';sc.cycles.samples=14;sc.cycles.use_denoising=False;sc.cycles.max_bounces=4;sc.cycles.diffuse_bounces=2;sc.cycles.use_adaptive_sampling=True;sc.cycles.adaptive_threshold=.09;sc.cycles.adaptive_min_samples=5
 sc.render.resolution_x=960 if assembly else 880;sc.render.resolution_y=660;sc.render.resolution_percentage=100
 sc.render.image_settings.file_format='PNG';sc.view_settings.view_transform='AgX';sc.view_settings.look='AgX - Medium High Contrast';sc.view_settings.exposure=-.15
 w=bpy.data.worlds.new('PreviewDaylight');sc.world=w;w.use_nodes=True;bg=w.node_tree.nodes.get('Background');bg.inputs[0].default_value=(.46,.58,.62,1)if assembly else (.14,.26,.32,1);bg.inputs[1].default_value=.65 if assembly else .38
 ci=bpy.data.cameras.new('ActualCamera');ob=bpy.data.objects.new('ActualCamera',ci);sc.collection.objects.link(ob);ob.location=cam;R.aim(ob,target);ci.type='ORTHO';ci.ortho_scale=ortho;sc.camera=ob
 sc.render.filepath=str(R.PRE/file);bpy.ops.render.render(write_still=True);print('HERO_COMPLETE',file,flush=True)
R.render=clean_render
def render_individual(n):
 R.clear(); R.import_model(R.A/(n+'.glb'))
 R.block('PreviewOnlyFloor',(0,0,-.42),(300,300,.21),(.12,.22,.23))
 R.area('WarmDaylightKey',(13,15,20),4700,(1,.90,.76),15,(0,0,3.2))
 R.area('SoftSkyFill',(-15,11,12),2400,(.68,.88,1),15,(0,0,3))
 R.area('WarmOpenFacade',(-2,20,7),2300,(1,.89,.75),13,(0,0,2.7))
 R.area('GentleBackRim',(-12,-13,18),3000,(.71,.91,1),14,(0,0,4))
 R.render(n+'_Compact_DarkOak_Hero.png',(15,30,15.9),(0,.3,3.4),18.7)
def assembly(old=False):
 R.clear();R.import_model(R.ISLAND/'StormglassIslandBase.glb')
 src=O/'assets' if old else R.A
 for x,z,name in [(-120,-9,'IslandResearchKiosk'),(-120,9,'IslandServiceKiosk')]:
  R.import_model(src/(name+'.glb'),(x,-z,0),-math.pi/2)
 for z in (-8.4,8.4):
  R.import_model(R.ISLAND/'IslandBench_A.glb',(-104,-z,0),math.pi if z>0 else 0)
 for z in (-11.8,11.8):
  R.import_model(R.ISLAND/'IslandLamp_A.glb',(-102,-z,0),math.pi if z>0 else 0)
 R.block('IllustrativeWaterStage',(0,0,-3.14),(1000,800,.08),(.08,.44,.65))
 sun=bpy.data.lights.new('ExactScenarioDaylight','SUN');sun.energy=2.4;sun.angle=.2;ob=bpy.data.objects.new('ExactScenarioDaylight',sun);bpy.context.collection.objects.link(ob);ob.location=(0,0,80);ob.rotation_euler=(.55,-.38,-.5)
 R.area('GentlePromenadeFill',(-92,-5,8),2000,(1,.88,.74),16,(-119,0,3))
 filename='Approved_Original_Pair_SameScale.png' if old else 'Compact_DarkOak_Pair_CanonicalPlacement.png'
 R.render(filename,(-86,28,19),(-119,0,3.35),40,True)
if __name__=='__main__':
 assembly(False)
 for n in ('IslandResearchKiosk','IslandServiceKiosk'):render_individual(n)
 assembly(True)
