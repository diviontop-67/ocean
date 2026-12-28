"""Fast actual Blender Workbench inspection of exact GLB geometry and
imported material color factors; does not pretend to show PBR emission."""
from pathlib import Path
import sys,bpy,json,hashlib
from mathutils import Vector
P=Path(__file__).resolve().parent;sys.path.insert(0,str(P))
from verify_render_aquarium_decor import import_asset
ROOT=P.parent
selected=sys.argv[sys.argv.index('--')+1:] if '--' in sys.argv else None
for p in sorted((ROOT/'models').glob('*/*.glb')):
 if selected is not None and p.parent.name not in selected:continue
 proof,models=import_asset(p)
 scene=bpy.context.scene;scene.render.engine='BLENDER_WORKBENCH'
 scene.render.resolution_x=960;scene.render.resolution_y=800;scene.render.resolution_percentage=100;scene.render.image_settings.file_format='PNG'
 shade=scene.display.shading;shade.light='STUDIO';shade.studiolight_rotate_z=.30;shade.color_type='MATERIAL';shade.show_shadows=True;shade.show_cavity=True;shade.cavity_type='BOTH';shade.curvature_ridge_factor=1.0;shade.curvature_valley_factor=.9;shade.show_specular_highlight=True
 shade.background_type='WORLD';scene.world=bpy.data.worlds.new('Geometry Inspection World');scene.world.color=(.065,.102,.13)
 scene.display.render_aa='8'
 for model in models:
  m=model.data.materials[0];bs=next(x for x in m.node_tree.nodes if x.type=='BSDF_PRINCIPLED');m.diffuse_color=bs.inputs['Base Color'].default_value
 lo,hi=[Vector(x)for x in proof['BoundsBlender']];center=(lo+hi)*.5;size=hi-lo;u=max(size)
 d=bpy.data.cameras.new('True geometry inspection');cam=bpy.data.objects.new('True geometry inspection',d);scene.collection.objects.link(cam);cam.location=center+Vector((2.7,5.4,2.25))*u;cam.rotation_euler=(center-cam.location).to_track_quat('-Z','Y').to_euler();d.type='ORTHO';d.ortho_scale=max(2.55,size.z*1.48,size.x*1.56);scene.camera=cam
 out=p.with_name(p.stem+'_Actual_GeometryPreview.png');scene.render.filepath=str(out);bpy.ops.render.render(write_still=True)
 r={'BinarySHA256':proof['SHA256'],'PreviewSHA256':hashlib.sha256(out.read_bytes()).hexdigest(),'Renderer':'Actual Blender Workbench material-factor geometry inspection (no emission/soft-light promise)'};p.with_name(p.stem+'_Actual_GeometryPreview_Proof.json').write_text(json.dumps(r,indent=2)+'\n')
 print('GEOMETRY PREVIEW',p.stem,r['PreviewSHA256'],flush=True)
