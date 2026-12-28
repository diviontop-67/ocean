"""Actual independently imported near GLB contact tiles. Same lighting/background,
camera framing adapted to true geometry (not same physical scale). No live Studio."""
import bpy,sys,json,hashlib,math
from pathlib import Path
from mathutils import Vector
from bpy_extras.object_utils import world_to_camera_view
ROOT=Path(__file__).resolve().parents[1];sys.path.insert(0,str(Path(__file__).parent))
from build_marine_fish import SPEC
sha=lambda p:hashlib.sha256(p.read_bytes()).hexdigest()
def render(sp,s):
 bpy.ops.wm.read_factory_settings(use_empty=True);scene=bpy.context.scene
 path=ROOT/'models'/s['key']/(s['key']+'.glb');bpy.ops.import_scene.gltf(filepath=str(path))
 arm=next(o for o in scene.objects if o.type=='ARMATURE');arm.animation_data.action=None
 for tr in arm.animation_data.nla_tracks:tr.mute=True
 for pb in arm.pose.bones:pb.matrix_basis.identity()
 previewPose='rest'
 if s.get('pipe'):
  # Show a real sampled undulating authored Cruise pose, no altered geometry.
  action=next(a for a in bpy.data.actions if 'Cruise'in a.name);arm.animation_data.action=action
  f=float(action.frame_range[0])+(.29*float(action.frame_range[1]-action.frame_range[0]));scene.frame_set(int(f),subframe=f-int(f));previewPose=action.name+' frame '+str(f)
 bpy.context.view_layer.update();mesh=[o for o in scene.objects if o.type=='MESH' and any(m.type=='ARMATURE'for m in o.modifiers)]
 assert len(mesh)==1
 verts=[]
 for m in mesh:
  e=m.evaluated_get(bpy.context.evaluated_depsgraph_get());dmesh=e.to_mesh();verts.extend([e.matrix_world@v.co for v in dmesh.vertices]);e.to_mesh_clear()
 lo=Vector(tuple(min(v[i]for v in verts)for i in range(3)));hi=Vector(tuple(max(v[i]for v in verts)for i in range(3)));target=(lo+hi)*.5;L=s['L']
 scene.render.engine='BLENDER_EEVEE_NEXT';scene.eevee.taa_render_samples=20
 scene.render.resolution_x=560;scene.render.resolution_y=400;scene.render.resolution_percentage=100
 scene.render.image_settings.file_format='PNG';scene.render.film_transparent=False
 scene.view_settings.view_transform='AgX';scene.view_settings.look='AgX - Medium High Contrast';scene.view_settings.exposure=.25
 w=bpy.data.worlds.new('MarineArtistReview');scene.world=w;w.use_nodes=True;w.node_tree.nodes['Background'].inputs[0].default_value=(.018,.052,.078,1);w.node_tree.nodes['Background'].inputs[1].default_value=.5
 def light(name,loc,c,power,size):
  d=bpy.data.lights.new(name,'AREA');d.energy=power*L*L;d.color=c;d.shape='DISK';d.size=size*L;d.use_shadow=False
  o=bpy.data.objects.new(name,d);scene.collection.objects.link(o);o.location=target+Vector(loc)*L;o.rotation_euler=(target-o.location).to_track_quat('-Z','Y').to_euler()
 light('Broad warm face',(.5,-1.7,1.3),(1,.95,.86),44,1.3)
 light('Cool rim',(-.45,1.3,.9),(.66,.85,1),32,.9)
 light('Neutral lower fill',(.8,-1.1,-.6),(.96,.99,1),15,1.2)
 d=bpy.data.cameras.new('Actual Review Camera');o=bpy.data.objects.new('Actual Review Camera',d);scene.collection.objects.link(o)
 pos=(.25,-2.8,.23)
 if s.get('lion'):pos=(.82,-2.35,.63)
 elif s.get('mandarin'):pos=(.56,-2.45,.56)
 elif s.get('hawk'):pos=(.37,-2.65,.31)
 elif s.get('pipe'):pos=(.16,-2.8,.19)
 o.location=target+Vector(pos)*L;o.rotation_euler=(target-o.location).to_track_quat('-Z','Y').to_euler();d.type='ORTHO';d.ortho_scale=L*1.30;scene.camera=o
 bpy.context.view_layer.update()
 for _ in range(2):
  coords=[world_to_camera_view(scene,o,v)for v in verts];wx=max(v.x for v in coords)-min(v.x for v in coords);wy=max(v.y for v in coords)-min(v.y for v in coords)
  d.ortho_scale*=max(wx/.86,wy/.83)
  bpy.context.view_layer.update()
 coords=[world_to_camera_view(scene,o,v)for v in verts];bounds=[min(v.x for v in coords),min(v.y for v in coords),max(v.x for v in coords),max(v.y for v in coords)];assert min(bounds[:2])>.015 and max(bounds[2:])<.985,(sp,bounds)
 out=ROOT/'previews'/(sp+'_ACTUAL_NEAR.png');scene.render.filepath=str(out);bpy.ops.render.render(write_still=True)
 row=dict(id=sp,label=s['label'],rawFile=path.name,rawSha256=sha(path),renderFile=out.name,renderSha256=sha(out),actualRestSizeBlenderXYZ=list(hi-lo),cameraOnlyNormalizedFraming=True,projectionBounds01=bounds,nativeStudioVerified=False,actualPose=previewPose)
 out.with_suffix('.json').write_text(json.dumps(row,indent=2))
 print('RENDERED',sp,row,flush=True)
if __name__=='__main__':
 args=sys.argv[sys.argv.index('--')+1:]if '--'in sys.argv else [];ids=args[0].split(',')if args else list(SPEC)
 for sp in ids:render(sp,SPEC[sp])
