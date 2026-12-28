"""Actual Blender reimport preview only, never includes speculative native art.
Full EEVEE lighting render and fast optional workbench geometry inspection."""
from pathlib import Path
import bpy,sys,json,hashlib,os
from mathutils import Vector
ROOT=Path(__file__).resolve().parents[1];sha=lambda p:hashlib.sha256(p.read_bytes()).hexdigest()
def show(path,workbench):
 stats=json.loads(path.with_name(path.stem+'_ArtistStats.json').read_text());assert sha(path)==stats['SHA256'];bpy.ops.wm.read_factory_settings(use_empty=True);bpy.ops.import_scene.gltf(filepath=str(path));scene=bpy.context.scene
 lod=path.stem.endswith('_LOD1');scene.render.resolution_x=900 if lod else 1200;scene.render.resolution_y=720 if lod else 960;scene.render.resolution_percentage=100;scene.render.image_settings.file_format='PNG';scene.render.film_transparent=False
 lo,hi=[Vector(x)for x in stats['BoundsBlender']];c=(lo+hi)*.5;u=max(hi-lo);scene.world=bpy.data.worlds.new('Deep gallery backdrop')
 if workbench:
  scene.render.engine='BLENDER_WORKBENCH';scene.render.resolution_x=1000;scene.render.resolution_y=800
  shade=scene.display.shading;shade.light='STUDIO';shade.color_type='MATERIAL';shade.studiolight_rotate_z=.2;shade.show_shadows=True;shade.show_cavity=True;shade.cavity_type='BOTH';shade.curvature_ridge_factor=.45;shade.curvature_valley_factor=.8;shade.show_specular_highlight=True;shade.background_type='WORLD';scene.world.color=(.065,.095,.13);scene.display.render_aa='8'
  for o in scene.objects:
   if o.type=='MESH':
    m=o.data.materials[0];p=next(x for x in m.node_tree.nodes if x.type=='BSDF_PRINCIPLED');m.diffuse_color=p.inputs['Base Color'].default_value
 else:
  scene.render.engine='BLENDER_EEVEE_NEXT';scene.eevee.taa_render_samples=8 if lod else 16;scene.view_settings.view_transform='AgX';scene.view_settings.look='AgX - Medium High Contrast';scene.view_settings.exposure=.03
  scene.world.use_nodes=True;back=scene.world.node_tree.nodes['Background'];back.inputs['Color'].default_value=(.13,.22,.30,1);back.inputs['Strength'].default_value=.42
  # This is explicitly studio lighting / display stage, not a fictional
  # ocean runtime screenshot. Dark mineral base and pale living forms
  # read against neutral submerged-teal gallery lighting.
  m=bpy.data.materials.new('PreviewSeabed');m.use_nodes=True;p=m.node_tree.nodes['Principled BSDF'];p.inputs['Base Color'].default_value=(.055,.09,.115,1);p.inputs['Roughness'].default_value=.90;bpy.ops.mesh.primitive_plane_add(size=300,location=(0,0,lo.z-.004));bpy.context.object.data.materials.append(m)
  def area(name,xyz,color,power,scale):
   d=bpy.data.lights.new(name,'AREA');d.color=color;d.energy=power;d.shape='DISK';d.size=scale;o=bpy.data.objects.new(name,d);scene.collection.objects.link(o);o.location=Vector(xyz);o.rotation_euler=(c-o.location).to_track_quat('-Z','Y').to_euler()
  area('Soft pearl key',(u*.78,u*.96,u*1.30),(1.0,.87,.75),u*u*36,u*.86)
  area('Cold aqua fill',(-u*.95,u*.53,u*.68),(.57,.87,1.0),u*u*21,u*.86)
  area('Harbor moon rim',(-u*.20,-u*.72,u*1.22),(.73,.94,1.0),u*u*32,u*.66)
 d=bpy.data.cameras.new('Actual authored model viewer');cam=bpy.data.objects.new('Actual authored model viewer',d);scene.collection.objects.link(cam);cam.location=c+Vector((.73,1.55,.57))*u*2;cam.rotation_euler=(c-cam.location).to_track_quat('-Z','Y').to_euler();d.type='ORTHO';d.ortho_scale=u*1.50;scene.camera=cam
 out=path.with_name(path.stem+('_Actual_GeometryPreview.png'if workbench else '_Actual_Render.png'));scene.render.filepath=str(out);bpy.ops.render.render(write_still=True)
 proof={'InputBinarySHA256':stats['SHA256'],'InputBytes':path.stat().st_size,'PreviewSHA256':sha(out),'Image':out.name,'Resolution':[scene.render.resolution_x,scene.render.resolution_y],'Renderer':'Actual Blender '+bpy.app.version_string+(' Workbench geometry/material factor inspection'if workbench else' EEVEE Next soft-light material render'),'NativeVerified':False,'SourceOnly':True,'VisualClaims':'Imported source geometry only; no Roblox Studio or active world placement.'}
 out.with_suffix('.json').write_text(json.dumps(proof,indent=2)+'\n');print('ACTUAL RENDER',path.stem,proof['PreviewSHA256'],flush=True)
if __name__=='__main__':
 workbench='--workbench' in sys.argv;selected=[s for s in sys.argv[sys.argv.index('--')+1:]if not s.startswith('--')]if '--'in sys.argv else []
 for p in sorted((ROOT/'models').glob('*/*.glb')):
  if selected and p.parent.name not in selected:continue
  show(p,workbench)
