"""Native Blender fresh import of exact old/new GLBs: protected interior
triangle positions/material/UV multisets, exact exterior bounds/marker,
all NPC/player bay plus real roof coverage rays. No Studio/live claim."""
from pathlib import Path
import bpy,collections,json,hashlib,re,math
from mathutils import Vector
from mathutils.bvhtree import BVHTree
P=Path(__file__).resolve().parents[1];A=P/'assets';B=P/'baseline';R=P/'reports'
NAMES=('IslandResearchKiosk','IslandServiceKiosk')
def clear():
 bpy.ops.object.select_all(action='SELECT');bpy.ops.object.delete(use_global=False)
 for group in (bpy.data.meshes,bpy.data.materials,bpy.data.images):
  for x in list(group):
   if not x.users:group.remove(x)
def geom(path):
 clear();bpy.ops.import_scene.gltf(filepath=str(path));bpy.context.view_layer.update()
 core=collections.Counter();core_geo=collections.Counter();low=collections.Counter();allverts=[];faces=[];total=0;maximum=0;deg=0;mesh_info={}
 for o in bpy.context.scene.objects:
  if o.type!='MESH':continue
  src=o.data;verts=[o.matrix_world@v.co for v in src.vertices];n=len(allverts);allverts+=verts
  faces.extend([tuple(n+i for i in p.vertices)for p in src.polygons])
  src.calc_loop_triangles();count=len(src.loop_triangles);total+=count;maximum=max(maximum,count);assert 0<count<20000
  mesh_info[o.name]=count;uv=src.uv_layers.active
  for tri in src.loop_triangles:
   pts=[verts[i]for i in tri.vertices]
   if (pts[1]-pts[0]).cross(pts[2]-pts[0]).length<2e-9:deg+=1
   # Position-only exact geometric multiset, and position+UV+material
   # independently for original occupied central room surfaces.
   corners=tuple(sorted(tuple(round(c*10000)for c in v)for v in pts))
   if all(-6.65<=v.x<=6.65 and -4.6<=v.y<=4.52 and 0<=v.z<=5.8 for v in pts):
    core_geo[corners]+=1
    poly=src.polygons[tri.polygon_index];mat=src.materials[poly.material_index]
    name=re.sub(r'\.\d{3}$','',mat.name)
    bs=next((n for n in mat.node_tree.nodes if n.type=='BSDF_PRINCIPLED'),None)if mat.use_nodes else None
    # Actual material factor readback, original interior UV corners.
    color=tuple(round(v,6)for v in bs.inputs['Base Color'].default_value)if bs else tuple(round(v,6)for v in mat.diffuse_color)
    rough=round(bs.inputs['Roughness'].default_value,6)if bs else None
    metal=round(bs.inputs['Metallic'].default_value,6)if bs else None
    pu=[]
    for i,li in enumerate(tri.loops):
     U=uv.data[li].uv if uv else (0,0)
     pu.append((tuple(round(c*10000)for c in pts[i]),tuple(round(x*100000)for x in U)))
    core[(name,color,rough,metal,tuple(sorted(pu)))]+=1
   if all(v.z<=5.35 for v in pts):low[corners]+=1
 lo=[min(v[i]for v in allverts)for i in range(3)];hi=[max(v[i]for v in allverts)for i in range(3)]
 markers={o.name:list(o.matrix_world.translation)for o in bpy.context.scene.objects if o.type=='EMPTY'}
 return {'core':core,'coregeo':core_geo,'low':low,'bounds':[lo,hi],'Markers':markers,'TotalTriangles':total,'MaxMesh':maximum,'Degenerate':deg,'BVH':BVHTree.FromPolygons(allverts,faces,all_triangles=False),'MeshInfo':mesh_info}
def compare(a,b,label):
 missing=a-b;extra=b-a
 assert not missing and not extra,(label,'missing',sum(missing.values()),list(missing)[:1],'extra',sum(extra.values()),list(extra)[:1])
data={};checks=0
for name in NAMES:
 for suffix in ('','_LOD1'):
  key=name+suffix
  old=geom(B/(key+'.glb'));new=geom(A/(key+'.glb'))
  compare(old['coregeo'],new['coregeo'],key+' occupied geometry')
  compare(old['core'],new['core'],key+' occupied actual material+UV')
  # All previously approved lower geometry must still exist globally.
  # User requested distinct OUTSIDE facade/bay/shutter/post details, so new
  # lower triangles are permitted ONLY in the measured outer wall/front
  # bands, demonstrably outside the unchanged central occupied volume.
  missing=old['low']-new['low'];extra=new['low']-old['low']
  assert not missing,(key,'original lower geometry missing',sum(missing.values()),list(missing)[:1])
  for tri in extra:
   assert all(abs(x)>=72800 or y>=49000 for x,y,z in tri),(key,'nonexterior new lower triangle',tri)
  diff=max(abs(a-b)for A1,B1 in zip(old['bounds'],new['bounds'])for a,b in zip(A1,B1));assert diff<1e-5
  assert old['Markers']==new['Markers'] and new['Markers']['KioskInteract']==[0.0,5.800000190734863,0.0]
  assert new['Degenerate']<=old['Degenerate'],(key,old['Degenerate'],new['Degenerate'])
  checks+=6+len(extra)
  b=new['BVH'];clear_count=roof=0
  for x in [i*.25 for i in range(-8,9)]:
   for y in [i*.25 for i in range(-7,7)]:
    hit=b.ray_cast(Vector((x,y,.19)),Vector((0,0,1)),5.35);assert hit[0] is None,(key,'NPC',x,y,hit[0]);clear_count+=1
  for x in [i*.5 for i in range(-10,11)]:
   for y in [4.75,5.0,5.25,5.5,5.75,6.0]:
    hit=b.ray_cast(Vector((x,y,.20)),Vector((0,0,1)),5.10);assert hit[0] is None,(key,'visitor',x,y,hit[0]);clear_count+=1
  # Full real main roof coverage, including true curved/hip/ridge surfaces.
  # Actual visitor-front overhang verified separately for both structures.
  for x in [i*.64 for i in range(-10,11)]:
   for y in [i*.40 for i in range(-10,11)]:
    hit=b.ray_cast(Vector((x,y,10)),Vector((0,0,-1)),4.15)
    assert hit[0] is not None and hit[0].z>=6.45,(key,'roof',x,y,hit[0]);roof+=1
  if name=='IslandServiceKiosk':
   for x in [i*.7 for i in range(-10,11)]:
    for y in (4.9,5.25,5.6,6.0,6.3):
     hit=b.ray_cast(Vector((x,y,10)),Vector((0,0,-1)),4.25)
     assert hit[0] is not None and hit[0].z>=5.9,(key,'wood canopy',x,y,hit[0]);roof+=1
  # Actual side shoulder approach comparison: no additional blocked
  # locations versus the original approved geometry (original lamps
  # may overlap a few ray endpoints). Outer trim is not an approach barrier.
  shoulder=0;formerly_clear=0
  for sign in (-1,1):
   for x in [5.25+i*.25 for i in range(6)]:
    for y in [4.75+j*.25 for j in range(6)]:
     args=(Vector((sign*x,y,.20)),Vector((0,0,1)),5.10)
     if old['BVH'].ray_cast(*args)[0] is None:
      formerly_clear+=1;assert b.ray_cast(*args)[0] is None,(key,'new shoulder obstruction',sign*x,y)
     shoulder+=1
  checks+=clear_count+roof+shoulder
  data[key]={
   'ApprovedOccupiedTriangleCount':sum(old['coregeo'].values()),
   'ExactGeometryMaterialUVMultiset':True,
   'CompleteGeometryBelow5_35TriangleCount':sum(old['low'].values()),
   'AllOriginalLowerGeometryRetained':True,'NewLowerExteriorOnlyTriangles':sum(extra.values()),'NewLowerExteriorTriangleUniqueChecks':len(extra),'AdditionalShoulderComparedRays':shoulder,'FormerlyClearShoulderRaysPreserved':formerly_clear,
   'BoundsOld':old['bounds'],'BoundsNew':new['bounds'],'MaxBoundDeviation':diff,
   'ActualMarker':new['Markers'],'ClearNPCAvatarAndVisitorRays':clear_count,
   'ActualRoofCoverRays':roof,'TotalTriangles':new['TotalTriangles'],'MaxMesh':new['MaxMesh'],
   'OldDegenerateTriangleCount':old['Degenerate'],'NewDegenerateTriangleCount':new['Degenerate'],
   'OriginalSHA':hashlib.sha256((B/(key+'.glb')).read_bytes()).hexdigest(),'NewSHA':hashlib.sha256((A/(key+'.glb')).read_bytes()).hexdigest()}
  print('REIMPORT_PASS',key,data[key],flush=True)
(R/'shop_exterior_exact_validation.json').write_text(json.dumps({'Checks':checks,'AllAssets':data,'Notes':'Actual fresh Blender reimport, exact previously approved baseline. No native collision/Studio edits.'},indent=2)+'\n')
print('PASS',checks,'actual geometry/interior/roof/clearance checks')
