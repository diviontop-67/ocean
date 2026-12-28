"""Preview genuine exported GLB geometry, not Studio or game runtime state."""
import bpy,math,json,hashlib
from pathlib import Path
from mathutils import Vector,Matrix
P=Path(__file__).resolve().parents[1];a=json.loads((P/'reports/STARTER_FLOOR_ART_BINDING_CANDIDATE.json').read_text());rows=a['Pieces'];files=a['RawMeshes']
sha=lambda p:hashlib.sha256(p.read_bytes()).hexdigest()

def B(p):x,y,z=p;return Vector((x,-z,y))
def clean():
 bpy.ops.object.select_all(action='SELECT');bpy.ops.object.delete(use_global=False)
 for m in list(bpy.data.meshes):
  if m.users==0:bpy.data.meshes.remove(m)

def place(rows):
 templates={}
 for row in rows:
  key=row['NearAssetKey'];f=P/files[key]['Path'];assert sha(f)==files[key]['SHA256']
  if key not in templates:
   pre=set(bpy.context.scene.objects);bpy.ops.import_scene.gltf(filepath=str(f));bpy.context.view_layer.update();new=[o for o in bpy.context.scene.objects if o not in pre];templates[key]=[(o.data,o.matrix_world.copy())for o in new if o.type=='MESH']
   for o in new:bpy.data.objects.remove(o,do_unlink=True)
  for mesh,tf in templates[key]:
   o=bpy.data.objects.new(row['PieceId'],mesh);bpy.context.collection.objects.link(o);o.matrix_world=Matrix.Translation(B(row['PlacementPlotLocalXYZ']))@tf

def sample(key,name,pos):place([{'NearAssetKey':key,'PieceId':name,'PlacementPlotLocalXYZ':pos}])
def material(n,c):
 m=bpy.data.materials.get(n)or bpy.data.materials.new(n);m.use_nodes=True;b=m.node_tree.nodes.get('Principled BSDF');b.inputs['Base Color'].default_value=(*c,1);b.inputs['Roughness'].default_value=.84;return m

def studio(size,center=(0,0,0),z=-.23):
 # Pure presentation backdrop plane, not a purchased piece or native map.
 bpy.ops.mesh.primitive_plane_add(size=size,location=B((center[0],z,center[2])));o=bpy.context.object;o.name='Neutral preview backdrop (not game art)';o.data.materials.append(material('PreviewBackdrop',(.10,.17,.21)))
 sc=bpy.context.scene;sc.render.engine='CYCLES';sc.cycles.samples=48;sc.cycles.use_denoising=False;sc.render.resolution_x=1050;sc.render.resolution_y=760;sc.render.resolution_percentage=100;sc.render.image_settings.file_format='PNG';sc.world.use_nodes=True;sc.world.node_tree.nodes.get('Background').inputs['Color'].default_value=(.53,.62,.69,1);sc.world.node_tree.nodes.get('Background').inputs['Strength'].default_value=.38
 def light(name,pos,power,size,target):
  data=bpy.data.lights.new(name,'AREA');data.energy=power;data.shape='DISK';data.size=size;o=bpy.data.objects.new(name,data);bpy.context.collection.objects.link(o);o.location=B(pos);o.rotation_euler=(B(target)-o.location).to_track_quat('-Z','Y').to_euler()
 light('Soft warm key',(-17,37,-23),1800,24,center);light('Cool daylight fill',(18,28,20),1200,19,center)

def render(name,cam,target,scale):
 sc=bpy.context.scene;cd=bpy.data.cameras.new('ActualGeometryCamera');o=bpy.data.objects.new('ActualGeometryCamera',cd);bpy.context.collection.objects.link(o);o.location=B(cam);o.rotation_euler=(B(target)-o.location).to_track_quat('-Z','Y').to_euler();cd.type='ORTHO';cd.ortho_scale=scale;sc.camera=o;sc.view_settings.view_transform='AgX';sc.render.filepath=str(P/'previews'/f'{name}.png');bpy.ops.render.render(write_still=True);print('ACTUAL SOURCE PREVIEW',name,flush=True)

# Real purchased slab and three different finished actual panels, independent
# artist product view with no aquarium or structural assumptions.
clean();sample('StarterFoundation_Slab','foundation sample',(-7,0,0));sample('StarterFloorTile_SpineLeft','ocean wayfinding panel',(2.5,0,-3.8));sample('StarterFloorTile_EntryRight','entry threshold panel',(8,0,-3.8));sample('StarterFloorTile_Cream','individual cream panel',(5.25,0,4));studio(100,(0,0,0));render('StarterFloor_Actual_SeparatePieces',(-24,24,-31),(0,0,0),30.5)
# Partial real source purchase prefix: three foundation bays, only a subset
# of individual finished panels; no speculative geometry in other bays.
clean();select={'01_02','02_01','02_02'};p=[]
for r in rows:
 bay=r['PieceId'].split(':Bay:')[1].split(':')[0]
 if bay not in select:continue
 if r['Category']=='FoundationSlab'or(bay=='01_02'and r['PieceId'].endswith((':01',':02',':03'))):p.append(r)
place(p);studio(130,(0,0,-19.5));render('StarterFloor_Actual_PartialPurchase',(-45,45,-64),(0,0,-19.5),43)
# Complete floor only, before structural shell/tank/service models. Every
# independent planned floor row is a real fresh imported near mesh.
clean();place(rows);studio(145,(0,0,-19.5));render('StarterFloor_Actual_CompleteStarter',(-48,55,-66),(0,0,-19.5),44)
# Real near eye-angle entrance seam and color pattern; empty stage truthful.
clean();place(rows);studio(130,(0,0,-19.5));render('StarterFloor_Actual_ThresholdAndSpine',(10,9,-43),(0,.10,-20),33)
