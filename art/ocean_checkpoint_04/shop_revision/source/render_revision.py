"""Actual fresh exported shop GLB renders + same original island placement.
Preview cameras/lighting only; original island assets read-only."""
from pathlib import Path
import bpy,math,sys,os
from mathutils import Vector
R=Path(__file__).resolve().parents[1];A=R/'assets';PRE=R/'previews'
ISLAND=R.parent/'island_shared'/'models'
OLD=R.parent/'landmarks_and_capture'/'assets'
def clear():
 bpy.ops.object.select_all(action='SELECT');bpy.ops.object.delete(use_global=False)
 for group in (bpy.data.meshes,bpy.data.materials,bpy.data.images):
  for o in list(group):
   if not o.users:group.remove(o)
def import_model(path,pos=(0,0,0),yaw=0,scale=1):
 before=set(bpy.data.objects);bpy.ops.import_scene.gltf(filepath=str(path))
 objs=[o for o in bpy.data.objects if o not in before];root=bpy.data.objects.new(path.stem+'_PreviewPlacement',None);bpy.context.collection.objects.link(root)
 for o in objs:
  if o.parent is None:o.parent=root
 root.location=pos;root.rotation_euler[2]=yaw;root.scale=(scale,)*3
 return root
def block(name,pos,dim,col):
 bpy.ops.mesh.primitive_cube_add(location=pos);o=bpy.context.object;o.name=name;o.dimensions=dim;bpy.ops.object.transform_apply(location=False,rotation=False,scale=True)
 m=bpy.data.materials.new(name);m.use_nodes=True;m.node_tree.nodes.get('Principled BSDF').inputs['Base Color'].default_value=(*col,1);m.node_tree.nodes.get('Principled BSDF').inputs['Roughness'].default_value=.9;o.data.materials.append(m)
def aim(o,p):o.rotation_euler=(Vector(p)-o.location).to_track_quat('-Z','Y').to_euler()
def area(name,loc,energy,col,size,target):
 light=bpy.data.lights.new(name,'AREA');light.energy=energy;light.color=col;light.shape='DISK';light.size=size;o=bpy.data.objects.new(name,light);bpy.context.collection.objects.link(o);o.location=loc;aim(o,target)
def render(file,cam,target,ortho,assembly=False):
 sc=bpy.context.scene;sc.render.engine='CYCLES';sc.cycles.samples=int(os.environ.get('SHOP_SAMPLES','48'));sc.cycles.use_denoising=False;sc.cycles.max_bounces=5;sc.cycles.diffuse_bounces=2;sc.cycles.use_adaptive_sampling=True;sc.cycles.adaptive_threshold=.052;sc.cycles.adaptive_min_samples=7
 sc.render.resolution_x=1240 if assembly else 1120;sc.render.resolution_y=830 if assembly else 840;sc.render.resolution_percentage=100
 sc.render.image_settings.file_format='PNG';sc.view_settings.view_transform='AgX';sc.view_settings.look='AgX - Medium High Contrast';sc.view_settings.exposure=.08 if assembly else .05
 w=bpy.data.worlds.new('PreviewDaylight');sc.world=w;w.use_nodes=True;bg=w.node_tree.nodes.get('Background')
 bg.inputs[0].default_value=(.46,.58,.62,1)if assembly else (.14,.26,.32,1);bg.inputs[1].default_value=.75 if assembly else .38
 ci=bpy.data.cameras.new('ActualCamera');ob=bpy.data.objects.new('ActualCamera',ci);sc.collection.objects.link(ob);ob.location=cam;aim(ob,target);ci.type='ORTHO';ci.ortho_scale=ortho;sc.camera=ob
 sc.render.filepath=str(PRE/file);bpy.ops.render.render(write_still=True);print('HERO_COMPLETE',file,flush=True)
def individual(name):
 clear();import_model(A/(name+'.glb'));block('PreviewOnlyFloor',(0,0,-.42),(300,300,.21),(.12,.22,.23))
 area('WarmDaylightKey',(13,16,25),6300,(1,.89,.72),16,(0,0,4))
 area('SoftSkyFill',(-16,14,15),2850,(.65,.86,1),17,(0,0,3))
 area('WarmOpenFacade',(-2,22,7),2450,(1,.88,.73),14,(0,0,2.7))
 area('GentleBackRim',(-12,-13,18),4100,(.71,.91,1),14,(0,0,4))
 render(name+'_IdentityExterior_Hero.png',(17.5,34,18.7),(0,0,3.65),25.5)
 # Actual front lower camera, visual showing unchanged approved displays
 # and particular roof/sign, no hidden lamps or scenery added.
 render(name+'_IdentityExterior_InteriorFront.png',(3.8,36,5.3),(0,0,3.7),22.9)
def assembly():
 clear();import_model(ISLAND/'StormglassIslandBase.glb')
 for x,z,name in [(-120,-9,'IslandResearchKiosk'),(-120,9,'IslandServiceKiosk')]:import_model(A/(name+'.glb'),(x,-z,0),-math.pi/2)
 # Same approved island layout/context as prior assembly, no relocated
 # merchants or hypothetical props added.
 for i,x in enumerate((-112,-78,-39,0,39,78,112),1):
  for z in (-102,102):
   import_model(ISLAND/'IslandPalm_A.glb',(x,-z,0),i*.65,.9+(i%3)*.1)
   import_model(ISLAND/'IslandShrub_A.glb',(x+3,-(z+(-2 if z>0 else 2)),0),0,1.2)
 for x in (-102,-64,-25,25,64,102):
  for z in (-11.8,11.8):import_model(ISLAND/'IslandLamp_A.glb',(x,-z,0),math.pi if z>0 else 0)
 for z in (-8.4,8.4):import_model(ISLAND/'IslandBench_A.glb',(-104,-z,0),math.pi if z>0 else 0)
 block('IllustrativeWaterStage',(0,0,-3.14),(1000,800,.08),(.08,.44,.65))
 sun=bpy.data.lights.new('OriginalAssemblySun','SUN');sun.energy=2.1;sun.angle=.18;ob=bpy.data.objects.new('OriginalAssemblySun',sun);bpy.context.collection.objects.link(ob);ob.location=(0,0,80);ob.rotation_euler=(.55,-.38,-.5)
 render('SharedIsland_Shops_Identity_Assembly.png',(-75,-44,35),(-115,0,3),72,True)
 # Clearer pair composition from the same promenade, exact live placements.
 render('SharedIsland_Shops_Identity_Pair.png',(-81,-31,26),(-118,0,3.8),49,True)
 render('SharedIsland_Shops_Identity_Pair_ResearchSide.png',(-81,31,26),(-118,0,3.8),49,True)
if __name__=='__main__':
 args=sys.argv[sys.argv.index('--')+1:]if '--' in sys.argv else ['all']
 if args[0]in ('all','assembly'):assembly()
 for name in ('IslandResearchKiosk','IslandServiceKiosk'):
  if args[0] in ('all',name):individual(name)
