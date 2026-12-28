"""Actual selected shared island GLB composition. Exact previously approved
base, compact shops, roofed AquaPort and original landscaping; new public
merchant canopies and terrain-fitted plaza inlays only. No fake native
avatars, no invented/private plot architecture, no game activation."""
import bpy,math,json,sys,hashlib
from pathlib import Path
from mathutils import Vector,Matrix
P=Path(__file__).resolve().parents[1];ART=P.parent;BASE=ART/'island_village_refit';A=sys.argv[sys.argv.index('--')+1:] if '--'in sys.argv else [];view=A[0] if A else 'overview';old=json.loads((BASE/'reports/ACTUAL_COMMON_ISLAND_ASSEMBLY_SOURCE_MANIFEST.json').read_text());plan=json.loads((P/'PUBLIC_MARKET_COMMON_PLAN.json').read_text());sha=lambda p:hashlib.sha256(Path(p).read_bytes()).hexdigest();B=lambda q:Vector((q[0],-q[2],q[1]))
scenePath=P/'models'/'ActualCommonIslandPublicMarket_Assembly.blend';assemblyManifest=P/'reports'/'ACTUAL_COMMON_PUBLIC_MARKET_ASSEMBLY_MANIFEST.json'
if scenePath.is_file() and view!='assemble':bpy.ops.wm.open_mainfile(filepath=str(scenePath));sc=bpy.context.scene
else:
 bpy.ops.wm.read_factory_settings(use_empty=True);sc=bpy.context.scene;templates={};placed=[]
 main=bpy.data.collections.new('ExactActualCommonIslandArt');sc.collection.children.link(main)
 def place(path,pos,yaw,scale,tag,expected):
  path=Path(path);assert path.is_file() and sha(path)==expected,(tag,path)
  if path not in templates:
   before=set(sc.objects);bpy.ops.import_scene.gltf(filepath=str(path));bpy.context.view_layer.update();new=[o for o in sc.objects if o not in before];templates[path]=[(o.data,o.matrix_world.copy(),o.name)for o in new if o.type=='MESH'];[bpy.data.objects.remove(o,do_unlink=True)for o in new]
  M=Matrix.Translation(B(pos))@Matrix.Rotation(math.radians(yaw),4,'Z')@Matrix.Scale(scale,4)
  for data,local,name in templates[path]:o=bpy.data.objects.new(tag+'_'+name,data);main.objects.link(o);o.matrix_world=M@local
  placed.append({'ExactRelativeGLBPath':str(path.relative_to(ART)),'SHA256':expected,'PositionNormalizedRobloxXYZ':pos,'YawDegrees':yaw,'Scale':scale,'Tag':tag})
 for r in old['ExactActualGLBPlacements']:place(ART/r['Path'],r['PositionLocalRobloxXYZ'],r['YawDegrees'],r['UniformScale'],r['Tag'],r['SHA256'])
 for row in plan['MarketCanopies']:
  name='PublicMerchantCanopy_'+row['Id'];meta=json.loads((P/'reports'/(name+'_authored.json')).read_text());place(P/'models'/(name+'.glb'),row['PlacementLocalRobloxXYZ'],row['YawDegrees'],1,name,meta['ExactGLBSHA256'])
 name='IslandPublicPathInlays';meta=json.loads((P/'reports'/(name+'_authored.json')).read_text());place(P/'models'/(name+'.glb'),[0,0,0],0,1,name,meta['ExactGLBSHA256'])
 def block(name,pos,size,c):
  bpy.ops.mesh.primitive_cube_add(size=1,location=B(pos));o=bpy.context.object;o.name=name;o.dimensions=(size[0],size[2],size[1]);bpy.ops.object.transform_apply(location=False,rotation=False,scale=True)
  m=bpy.data.materials.new(name);m.use_nodes=True;bs=m.node_tree.nodes['Principled BSDF'];deflin=lambda v:v/12.92 if v<=.04045 else((v+.055)/1.055)**2.4;col=tuple(deflin(v/255)for v in c);bs.inputs['Base Color'].default_value=(*col,1);bs.inputs['Roughness'].default_value=.78;m.diffuse_color=(*col,1);o.data.materials.append(m)
 for r in old['NativeSourcePreviewPrimitives']:block('ExactNativeSource_'+r['Name'],r['Position'],r['Size'],(188,210,198)if 'Peninsula'in r['Name']else(243,248,230))
 # Sea surface is artist preview stage only, exact canonical world waterY0
 # relative normalized island grade -3. No fake runtime simulation.
 bpy.ops.mesh.primitive_plane_add(size=2400,location=(0,0,-3.03));water=bpy.context.object;water.name='OfflineStageCanonicalWaterY0';m=bpy.data.materials.new('CalmStylizedCoastalSea');m.use_nodes=True;bs=m.node_tree.nodes['Principled BSDF'];bs.inputs['Base Color'].default_value=(.041,.23,.32,1);bs.inputs['Roughness'].default_value=.31;bs.inputs['Metallic'].default_value=.0;water.data.materials.append(m)
 # Warm day lighting; no texture replacement or altered asset mesh.
 world=bpy.data.worlds.new('ActualArtistCoastalDaylight');world.use_nodes=True;bg=world.node_tree.nodes['Background'];bg.inputs['Color'].default_value=(.46,.66,.77,1);bg.inputs['Strength'].default_value=.36;sc.world=world
 for name,loc,power,col,size in [('WarmSoftKey',(55,-85,170),145000,(1,.88,.70),120),('SeaBlueFill',(-140,110,80),55000,(.62,.80,1),100)]:
  d=bpy.data.lights.new(name,'AREA');d.energy=power;d.color=col;d.shape='DISK';d.size=size;o=bpy.data.objects.new(name,d);sc.collection.objects.link(o);o.location=Vector(loc);o.rotation_euler=(Vector((0,0,0))-o.location).to_track_quat('-Z','Y').to_euler()
 sun=bpy.data.lights.new('SoftCoastalSun','SUN');sun.energy=2.0;sun.angle=math.radians(5);sun.color=(1,.90,.76);o=bpy.data.objects.new('SoftCoastalSun',sun);sc.collection.objects.link(o);o.rotation_euler=(math.radians(27),math.radians(-33),math.radians(-26))
 bpy.context.view_layer.update();bpy.context.preferences.filepaths.save_version=0;bpy.ops.wm.save_as_mainfile(filepath=str(scenePath),compress=True)
 out={'Schema':'ActualCommonIslandPublicMarketAssemblyV1','ActualPredecessorCommonAssemblyManifestSHA256':sha(BASE/'reports/ACTUAL_COMMON_ISLAND_ASSEMBLY_SOURCE_MANIFEST.json'),'ExactCurrentPublicPlanSHA256':sha(P/'PUBLIC_MARKET_COMMON_PLAN.json'),'ActualGLBPlacements':placed,'ActualModelPlacementCount':len(placed),'NativeGroundPrimitivesSource':old['NativeSourcePreviewPrimitives'],'PrivatePlotReservesUnmodified':plan['ActualSixOriginalPlotReserves'],'UnifiedPrivateShellNotYetAuthoredInThisScene':True,'NativeStudioTested':False,'NoFabricatedNativeAvatar':True,'NativeActualAvatarFactorySource':plan['NativeAppearance'],'ArtistSceneSHA256':sha(scenePath)};assemblyManifest.write_text(json.dumps(out,indent=2)+'\n');print('ACTUAL_COMMON_MARKET_ASSEMBLY',len(placed),len(templates),sha(scenePath),flush=True)
 if view=='assemble':sys.exit(0)
# Same immutable geometry, improved sunny artist preview illumination;
# never alter actual asset materials, native settings, paths or physics.
bg=sc.world.node_tree.nodes['Background'];bg.inputs['Color'].default_value=(.31,.57,.91,1);bg.inputs['Strength'].default_value=.76
if bpy.data.lights.get('SoftCoastalSun'):
 bpy.data.lights['SoftCoastalSun'].energy=2.45;bpy.data.lights['SoftCoastalSun'].color=(1,.92,.77)
# Camera in source-normalized coordinate space, clearly artist preview.
if view=='overview':location=(293,-260,242);target=(36,0,0);mode='ORTHO';scale=360;size=(1500,1000)
elif view=='promenade':location=(-88,1.5,5.8);target=(32,0,2.75);mode='PERSP';scale=26;size=(1400,900)
elif view=='market':location=(-21.0,2.6,6.35);target=(-29,-10.2,3.8);mode='PERSP';scale=29;size=(1400,900)
elif view=='sales':location=(-93,-3.0,6.25);target=(-88,10.1,3.8);mode='PERSP';scale=29;size=(1400,900)
elif view=='shops':location=(-98,0,6.6);target=(-119,0,3.5);mode='PERSP';scale=27;size=(1400,900)
elif view=='port':location=(104,6.8,7.6);target=(153,0,3.1);mode='PERSP';scale=29;size=(1400,900)
else:raise RuntimeError(view)
d=bpy.data.cameras.new('ActualArtistCamera_'+view);cam=bpy.data.objects.new('ActualArtistCamera_'+view,d);sc.collection.objects.link(cam);sc.camera=cam;cam.location=location;cam.rotation_euler=(Vector(target)-cam.location).to_track_quat('-Z','Y').to_euler();d.type=mode
if mode=='ORTHO':d.ortho_scale=scale
else:d.lens=scale
sc.render.engine='CYCLES';sc.cycles.samples=20;sc.cycles.use_denoising=False;sc.cycles.use_adaptive_sampling=True;sc.cycles.adaptive_threshold=.055;sc.cycles.max_bounces=4;sc.cycles.diffuse_bounces=2;sc.cycles.glossy_bounces=2;sc.render.threads_mode='FIXED';sc.render.threads=3;sc.render.resolution_x,sc.render.resolution_y=size;sc.render.resolution_percentage=100;sc.render.image_settings.file_format='PNG';sc.view_settings.view_transform='Standard';sc.view_settings.look='None';sc.view_settings.exposure=-.18;sc.render.filepath=str(P/'previews'/('ActualCommonIsland_'+view+'_SUNNY_RAW.png'));bpy.ops.render.render(write_still=True)
