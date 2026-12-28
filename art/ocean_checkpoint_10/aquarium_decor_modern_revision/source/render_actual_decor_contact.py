"""Exact actual fresh raw GLB lineup; single render, genuine source assets.
All decorative models displayed at equal real authored stud scale."""
import bpy,sys,json,math,hashlib
from pathlib import Path
from mathutils import Vector,Matrix
R=Path(__file__).resolve().parents[1];R0=json.loads((R/'reports/MODERN_DECOR_ACTUAL_RAW_AND_SOCKET_PROOF.json').read_text())
def sha(p):return hashlib.sha256(Path(p).read_bytes()).hexdigest()
bpy.ops.wm.read_factory_settings(use_empty=True);sc=bpy.context.scene
keys=['Decor_RiverPlant','Decor_ReefCoral','Decor_ViewingBench','Decor_GlowLamp'];xs=[-4.35,-1.45,1.45,4.35];proof=[]
for i,k in enumerate(keys):
 d=R/'models'/k/(k+'.glb');a=next(z for z in R0['Rows']if z['ModelKey']==k and z['Tier']=='Near');assert sha(d)==a['ActualRawSHA256']
 before=set(sc.objects);bpy.ops.import_scene.gltf(filepath=str(d));new=set(sc.objects)-before;tops=[o for o in new if o.parent not in new]
 T=Matrix.Translation((xs[i],0,0))
 for o in tops:o.matrix_world=T@o.matrix_world
 proof.append({'ModelKey':k,'ActualRawSHA256':sha(d),'SourceStudScale':1,'PreviewPlacementX':xs[i],'NearTriangles':a['ActualImportedTriangles']})
def mat(n,c):
 m=bpy.data.materials.new(n);m.use_nodes=True;p=m.node_tree.nodes['Principled BSDF'];p.inputs['Base Color'].default_value=(*c,1);p.inputs['Roughness'].default_value=.70;return m
bpy.ops.mesh.primitive_plane_add(size=100,location=(0,0,-.022));o=bpy.context.object;o.name='PreviewGroundOnly';o.data.materials.append(mat('MuseumSourceStudioNeutralGround',(.17,.23,.24)))
sc.render.engine='CYCLES';sc.cycles.samples=22;sc.cycles.use_adaptive_sampling=True;sc.cycles.adaptive_threshold=.09;sc.cycles.use_denoising=False;sc.cycles.diffuse_bounces=3;sc.cycles.glossy_bounces=3
sc.render.resolution_x=1750;sc.render.resolution_y=690;sc.render.resolution_percentage=100;sc.render.image_settings.file_format='PNG'
sc.world=bpy.data.worlds.new('PreviewMarineStudio');sc.world.use_nodes=True;sc.world.node_tree.nodes['Background'].inputs[0].default_value=(.09,.15,.20,1);sc.world.node_tree.nodes['Background'].inputs[1].default_value=.53
sc.view_settings.view_transform='AgX';sc.view_settings.look='AgX - Medium High Contrast';sc.view_settings.exposure=.1
def area(n,loc,power,col,size):
 d=bpy.data.lights.new(n,'AREA');d.energy=power;d.color=col;d.shape='DISK';d.size=size;o=bpy.data.objects.new(n,d);sc.collection.objects.link(o);o.location=loc;o.rotation_euler=(Vector((0,0,1.1))-o.location).to_track_quat('-Z','Y').to_euler()
area('Studio warm key',(-4,6,7),2700,(1,.93,.82),7)
area('Studio marine soft rim',(5,-3,5),2200,(.66,.87,1),6)
area('Studio broad front',(.5,7,3.5),900,(.85,.96,1),8)
d=bpy.data.cameras.new('ActualDecorLineup');cam=bpy.data.objects.new('ActualDecorLineup',d);sc.collection.objects.link(cam);sc.camera=cam;cam.location=(.8,11.5,7.2);cam.rotation_euler=(Vector((0,0,1.13))-cam.location).to_track_quat('-Z','Y').to_euler();d.type='ORTHO';d.ortho_scale=12.25
sc.render.filepath=str(R/'previews/ModernAquariumDecor_ActualRawLineup.png');bpy.ops.render.render(write_still=True)
out={'ActualFreshImportedSourceModels':proof,'NoStudioScreenshot':True,'NoNewModelOrScaleModification':True,'ActualRawRenderedPNG_SHA256':sha(sc.render.filepath)}
(R/'reports/ACTUAL_RAW_DECOR_RENDER_PROOF.json').write_text(json.dumps(out,indent=2)+'\n')
