"""Actual fresh-import review of individually paid fixture assemblies.
Studio-style arrangement for legibility, not their in-game plot positioning."""
import bpy,json,math,hashlib,sys
from pathlib import Path
from mathutils import Matrix,Vector
P=Path(__file__).resolve().parents[1];F=P/'reports/UNIFIED_INTERIOR_FIXTURES_BINDING_CANDIDATE.json';d=json.loads(F.read_text());sha=lambda p:hashlib.sha256(p.read_bytes()).hexdigest()
rows={r['PieceId']:r for r in d['Pieces']}
args=sys.argv[sys.argv.index('--')+1:]if '--'in sys.argv else ['Service','Lights','Signs']
def import_piece(pid,origin):
 r=rows[pid];q=d['RawMeshes'][r['NearAssetKey']];p=P/q['RelativeFile'];assert sha(p)==r['NearSHA256']
 before=set(bpy.context.scene.objects);bpy.ops.import_scene.gltf(filepath=str(p));objs=set(bpy.context.scene.objects)-before
 for o in objs:
    if o.parent not in objs:o.matrix_world=Matrix.Translation((origin[0],-origin[2],origin[1]))@o.matrix_world
 return {'PieceId':pid,'RawSHA256':r['NearSHA256'],'ReviewPositionRobloxXYZ':origin}
def area(n,pos,tar,power,color,size):
 d=bpy.data.lights.new(n,'AREA');d.energy=power;d.color=color;d.size=size;d.shape='DISK'
 o=bpy.data.objects.new(n,d);bpy.context.scene.collection.objects.link(o);o.location=pos;o.rotation_euler=(Vector(tar)-o.location).to_track_quat('-Z','Y').to_euler()
def stage(y=0):
 bpy.ops.mesh.primitive_plane_add(size=100,location=(0,0,y));m=bpy.data.materials.new('ReviewOnlyStage');m.use_nodes=True;b=m.node_tree.nodes['Principled BSDF'];b.inputs['Base Color'].default_value=(.065,.115,.145,1);b.inputs['Roughness'].default_value=.85;bpy.context.object.data.materials.append(m)
def label(text,position):
 d=bpy.data.curves.new('ReviewOnlyLabel','FONT');d.body=text;d.align_x='CENTER';d.size=.28
 o=bpy.data.objects.new('ReviewOnlyLabel',d);bpy.context.scene.collection.objects.link(o);o.location=position;o.rotation_euler=(math.pi/2,0,0)
 m=bpy.data.materials.get('ReviewOnlyText')
 if m is None:m=bpy.data.materials.new('ReviewOnlyText');m.diffuse_color=(.75,.85,.9,1)
 d.materials.append(m)
proof={'SourceOnly':True,'NativeStudioScreenshot':False,'FixtureBindingSHA256':sha(F),'ReviewArrangementOnly':True,'NoUnlistedAssets':True,'Views':[]}
prior=P/'reports'/'UNIFIED_FIXTURE_ACTUAL_REVIEW_PROOF.json'
if prior.is_file():
 old=json.loads(prior.read_text())
 for r in old.get('Views',[]):
  if r['Kind'] in args:continue
  q=P/r['RelativeFile']
  if q.is_file() and sha(q)==r['SHA256'] and all(rows[x['PieceId']]['NearSHA256']==x['RawSHA256']for x in r['ActualSources']):proof['Views'].append(r)

for kind in args:
 bpy.ops.wm.read_factory_settings(use_empty=True);sc=bpy.context.scene;items=[]
 if kind=='Service':
    for name in ('ReceptionBase','ReceptionCounterTop','RegisterDevice','RegisterLight'):
      pid='Service:'+name;x,y,z=rows[pid]['PlacementPlotLocalXYZ'];items.append(import_piece(pid,[x-13.55,y,z+29.1]))
    for name in ('BuildCounterBase','BuildDisplay','BuildPlaque'):
      pid='Service:'+name;x,y,z=rows[pid]['PlacementPlotLocalXYZ'];items.append(import_piece(pid,[x+9.5,y,z+31.5]))
    stage(.10)
    pos=(5,-11,6.4);target=(0,0,1.1);scale=13.8
 elif kind=='Signs':
    rooms=['StarterHall','ReefWing','BrineGallery','RiverGallery','DeepDome','ApexHall']
    for i,room in enumerate(rooms):
      pid='Sign:'+room+':GalleryPlaque';items.append(import_piece(pid,[(i%3-1)*2.7,(3.72 if i<3 else 0),0]))
    pos=(0,-17.5,3.65);target=(0,0,3.5);scale=9.5
 elif kind=='Header':
    for name in ('OwnerBadgeFrame','OwnerBadgePlate'):
      pid='Service:'+name;x,y,z=rows[pid]['PlacementPlotLocalXYZ'];items.append(import_piece(pid,[x,y-9,z+33.88]))
    pos=(1.5,16,2.4);target=(0,0,0);scale=14.3
 elif kind=='Lights':
    rooms=['StarterHall','ReefWing','BrineGallery','RiverGallery','DeepDome','ApexHall']
    for i,room in enumerate(rooms):
      pid=room+':Bay:01_01:LightFixture';items.append(import_piece(pid,[(i%3-1)*3.6,0,(-2.25 if i<3 else 2.25)]))
    pos=(2.6,-10,-10);target=(0,0,-.50);scale=12.8
 else:continue
 world=bpy.data.worlds.new('ReviewBackground');sc.world=world;world.use_nodes=True;world.node_tree.nodes['Background'].inputs[0].default_value=(.085,.15,.21,1);world.node_tree.nodes['Background'].inputs[1].default_value=.70
 area('ReviewKey',(4,7 if kind=='Header' else -7,-6 if kind=='Lights' else 8),target,1000,(1,.96,.86),8)
 area('ReviewFill',(-5,8 if kind=='Header' else 4,-5 if kind=='Lights' else 6),target,850,(.78,.92,1),7)
 camdata=bpy.data.cameras.new('ActualFixtureCamera');cam=bpy.data.objects.new('ActualFixtureCamera',camdata);sc.collection.objects.link(cam);sc.camera=cam;camdata.type='ORTHO';camdata.ortho_scale=scale
 cam.location=pos;cam.rotation_euler=(Vector(target)-cam.location).to_track_quat('-Z','Y').to_euler()
 sc.render.engine='BLENDER_EEVEE_NEXT';sc.eevee.taa_render_samples=12;sc.render.threads_mode='FIXED';sc.render.threads=1
 sc.render.resolution_x=1000;sc.render.resolution_y=900 if kind=='Signs' else 750 if kind=='Lights' else 650;sc.render.resolution_percentage=100;sc.render.image_settings.file_format='PNG'
 sc.view_settings.view_transform='AgX';sc.view_settings.look='AgX - Medium High Contrast';sc.view_settings.exposure=.35
 out=P/'previews'/('FixtureReview_'+kind+'_ACTUAL.png');sc.render.filepath=str(out);bpy.ops.render.render(write_still=True)
 proof['Views'].append({'Kind':kind,'RelativeFile':str(out.relative_to(P)),'SHA256':sha(out),'ActualSources':items})
 (P/'reports'/'UNIFIED_FIXTURE_ACTUAL_REVIEW_PROOF.json').write_text(json.dumps(proof,indent=2)+'\n');print('FIXTURE REVIEW',kind,sha(out),flush=True)
