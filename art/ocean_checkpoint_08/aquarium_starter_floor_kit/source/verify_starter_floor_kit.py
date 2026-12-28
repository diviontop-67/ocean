"""Fresh actual GLB topology, all separate placements and dry support proof.
No native collider or game-state activation; exact planned source positions only.
"""
import bpy,math,json,hashlib,struct,collections
from pathlib import Path
from mathutils import Vector
from mathutils.bvhtree import BVHTree
P=Path(__file__).resolve().parents[1];ART=P.parent
M=P/'reports/STARTER_FLOOR_ART_BINDING_CANDIDATE.json';data=json.loads(M.read_text());plan=json.loads((ART/'aquarium_unified_plan/revised/reports/Unified_Aquarium_Audited_Loop_Candidate.json').read_text())
sha=lambda p:hashlib.sha256(p.read_bytes()).hexdigest();count=0
def ck(ok,msg):
 global count;count+=1;assert ok,msg

def binary(f):
 raw=f.read_bytes();magic,version,length=struct.unpack_from('<4sII',raw);ck(magic==b'glTF'and version==2 and length==len(raw),'GLB header')
 n,kind=struct.unpack_from('<II',raw,12);ck(kind==0x4e4f534a,'JSON GLB');j=json.loads(raw[20:20+n]);ck(bool(j.get('meshes'))and all('uri'not in v for v in j['buffers']),'embedded actual mesh GLB');ck(not j.get('images'),'original solid color, no external material texture')
 sums=[]
 for m in j['meshes']:
  q=0
  for p in m['primitives']:
   ck(p.get('mode',4)==4 and 'NORMAL'in p['attributes'] and 'TEXCOORD_0'in p['attributes'],'actual triangle mesh UV normals')
   c=j['accessors'][p['indices']]['count']if 'indices'in p else j['accessors'][p['attributes']['POSITION']]['count'];ck(c%3==0,'triangle count');q+=c//3
  sums.append(q)
 ck(max(sums)<20000,'strict individual mesh tris');return sum(sums),max(sums)
def import_mesh(path):
 bpy.ops.object.select_all(action='SELECT');bpy.ops.object.delete(use_global=False);bpy.ops.import_scene.gltf(filepath=str(path));bpy.context.view_layer.update();vs=[];fs=[];materials=[]
 for o in bpy.context.scene.objects:
  if o.type!='MESH':continue
  start=len(vs);vs.extend(o.matrix_world@v.co for v in o.data.vertices);o.data.calc_loop_triangles();fs.extend(tuple(start+i for i in t.vertices)for t in o.data.loop_triangles);materials.extend(m.name for m in o.data.materials)
 ck(bool(vs)and bool(fs),'fresh actual mesh');return vs,fs,materials

def topology(vs,fs):
 edge=collections.Counter();directed=collections.Counter();volume=0;lookup={};verts=[];ids=[]
 for v in vs:
  k=tuple(round(float(x),6)for x in v)
  if k not in lookup:lookup[k]=len(verts);verts.append(v)
  ids.append(lookup[k])
 for t in fs:
  a,b,c=[vs[i]for i in t];ck((b-a).cross(c-a).length>1e-10,'nondegenerate actual triangle');volume+=a.dot(b.cross(c))/6
  t=[ids[i]for i in t];ck(len(set(t))==3,'no coincident triangle');
  for i,j in zip(t,t[1:]+t[:1]):edge[tuple(sorted((i,j)))]+=1;directed[(i,j)]+=1
 ck(all(n==2 for n in edge.values()),('manifold welded geometry',collections.Counter(edge.values())))
 ck(all(directed[(i,j)]==1 and directed[(j,i)]==1 for i,j in edge),'consistent opposite winding on actual shared edges')
 ck(volume>1e-8,('outward-facing positive volume',volume))
 return len(verts),len(edge),volume

def bounds(vs):r=[(v.x,v.z,-v.y)for v in vs];return [[min(v[i]for v in r)for i in range(3)],[max(v[i]for v in r)for i in range(3)]]
def hit(tree,x,z):
 # Exact boundary corner rays may fall outside a floating-point triangle
 # edge in Blender BVH. Permit only 0.00004-stud numerical retry (in both
 # axes); explicit ±.0005 rays on BOTH sides of each true authored seam,
 # exact bounds/closed mesh/top coverage and missing-panel negatives remain.
 for dx,dz in ((0,0),(.00004,.00004),(-.00004,-.00004),(.00004,-.00004),(-.00004,.00004)):
  p,_,_,_=tree.ray_cast(Vector((x+dx,-(z+dz),2)),Vector((0,0,-1)),5)
  if p is not None:return p.z
 return None

def expected(name,x,z):
 if name.startswith('StarterFoundation'):return .04
 if 'Entry' not in name:return .10
 gx=x+(-2.5 if 'Left'in name else 2.5);blend=max(0,min(1,5-abs(gx)));return .10-.06*max(0,min(1,1-(z+3.625)/.24))*blend
meshes={};rep={}
for key,row in data['RawMeshes'].items():
 f=P/row['Path'];ck(sha(f)==row['SHA256'],'exact raw asset source hash');tris,mx=binary(f);vs,fs,ma=import_mesh(f);ck(len(fs)==tris==row['AuthorTriangles'],'binary/reimport triangle parity');nv,ne,vol=topology(vs,fs);b=bounds(vs)
 width,depth,bottom,top=(10,14.5,-.20,.04)if key.startswith('StarterFoundation')else(5,7.25,.04,.10)
 for v,a in zip(b[0]+b[1],[-width/2,bottom,-depth/2,width/2,top,depth/2]):ck(abs(v-a)<2e-5,('actual authored exact bounds',key,b))
 tree=BVHTree.FromPolygons(vs,fs,all_triangles=True);err=0;normal_rays=0
 for i in range(21):
  for j in range(21):
   x=-width/2+width*i/20;z=-depth/2+depth*j/20;y=hit(tree,x,z)
   ck(y is not None,('actual top supported',key,x,z));target=expected(key,x,z);err=max(err,abs(y-target));ck(abs(y-target)<.005,('actual top datum',key,x,z,y,target));normal_rays+=1
 rep[key]={'ActualSHA256':sha(f),'ActualTriangles':tris,'ActualMaxMeshTriangles':mx,'WeldedVertices':nv,'ManifoldEdges':ne,'PositiveSignedVolume':vol,'ActualBoundsRobloxXYZ':b,'ActualTopSupportRays':normal_rays,'MaximumTopDatumError':err,'NoTextureFile':True,'Materials':ma};meshes[key]=vs,fs
for key in rep:
 if key.endswith('_LOD1'):
  base=key[:-5];ck(rep[key]['ActualTriangles']<=rep[base]['ActualTriangles'],'near/far triangle reduction')
  ck(all(abs(a-b)<2e-5 for v,w in zip(rep[key]['ActualBoundsRobloxXYZ'],rep[base]['ActualBoundsRobloxXYZ'])for a,b in zip(v,w)),'near/LOD exact bounds')
# Actual purchase identity/coverage; same geometry can be reused, never
# infer that buying one reusable template buys another PieceId.
placements=data['Pieces'];ids={r['PieceId']for r in placements};ck(len(placements)==len(ids)==30,'six slabs and 24 independent tile purchases')
found=[r for r in placements if r['Category']=='FoundationSlab'];tiles=[r for r in placements if r['Category']=='IndividualFloorTile'];ck(len(found)==6 and len(tiles)==24,'exact separate classes')
def overlap(a,b):return max(0,min(a[2],b[2])-max(a[0],b[0]))*max(0,min(a[3],b[3])-max(a[1],b[1]))
for pieces in (found,tiles):
 area=0
 for i,r in enumerate(pieces):
  a=r['RectXZ'];ck(-15<=a[0]<a[2]<=15 and -34<=a[1]<a[3]<=-5,'actual bay in exact Starter');area+=(a[2]-a[0])*(a[3]-a[1]);ck(all(overlap(a,s['RectXZ'])<1e-8 for s in pieces[:i]),'no adjacent top overlap')
 ck(abs(area-30*29)<1e-8,'complete separate piece coverage')
for t in tiles:
 base=t['PieceId'].rsplit(':FloorTile:',1)[0]+':Foundation';ck(t['RequiresAll']==[base]and base in ids,'exact purchased foundation prerequisite')

def assemble(rows,lod):
 vs=[];fs=[]
 for row in rows:
  key=row['LOD1AssetKey']if lod else row['NearAssetKey'];v,f=meshes[key];x,y,z=row['PlacementPlotLocalXYZ'];d=Vector((x,-z,y));start=len(vs);vs.extend(p+d for p in v);fs.extend(tuple(start+i for i in t)for t in f)
 return BVHTree.FromPolygons(vs,fs,all_triangles=True)if fs else None

def finished_height(x,z):
 return .10-.06*max(0,min(1,1-(z+34)/.24))*max(0,min(1,5-abs(x))) if abs(x)<=5 and z<=-33.76 else .10

def inside_room(x,z):return -15-1e-8<=x<=15+1e-8 and -34-1e-8<=z<=-5+1e-8

def sample_route(tree,points):
 n=0;err=0
 for (x0,z0),(x1,z1)in zip(points,points[1:]):
  steps=max(1,math.ceil(math.hypot(x1-x0,z1-z0)/.12))
  for j in range(steps+1):
   x=x0+(x1-x0)*j/steps;z=z0+(z1-z0)*j/steps
   for dx in(-.72,0,.72):
    for dz in(-.72,0,.72):
     u,w=x+dx,z+dz
     if not inside_room(u,w):continue   # native free exterior apron, not claimed authored support
     y=hit(tree,u,w);ck(y is not None,('actual partial owned dry foot support',u,w,points));err=max(err,abs(y-finished_height(u,w)));ck(abs(y-finished_height(u,w))<.005,('actual purchased finish datum',u,w,y));n+=1
 return n,err
# Test complete, partial and negative actual geometry per tier.
phase=[]
for lod in (False,True):
 full=assemble(tiles,lod);base=assemble(found,lod);completed=0;seams=0;max_error=0
 for i in range(121):
  for j in range(117):
   x=-15+i*.25;z=-34+j*.25;y=hit(full,x,z);a=hit(base,x,z);ck(y is not None and a is not None,'true complete support rays');ck(abs(a-.04)<2e-5,'true foundation top');err=abs(y-finished_height(x,z));max_error=max(max_error,err);ck(err<.005,'true full tile top');completed+=1
 # Both sides of every actual shared finished seam, plus central entry
 # lateral blend. Edge support stays coplanar, not invisible physics.
 for x in(-10,-5,0,5,10):
  for j in range(117):
   z=-34+j*.25;a=hit(full,x-.0005,z);b=hit(full,x+.0005,z);ck(a is not None and b is not None,'continuous X seam');ck(abs(a-b)<.005,'flush X seam');seams+=1
 for z in(-26.75,-19.5,-12.25):
  for i in range(121):
   x=-15+i*.25;a=hit(full,x,z-.0005);b=hit(full,x,z+.0005);ck(a is not None and b is not None,'continuous Z seam');ck(abs(a-b)<.005,'flush Z seam');seams+=1
 core={'01_02','02_01','02_02'};income=core|{'01_03'}
 def select(q,keys):return q['PieceId'].split(':Bay:')[1].split(':')[0]in keys
 part=assemble([r for r in tiles if select(r,core)],lod);part_income=assemble([r for r in tiles if select(r,income)],lod)
 n1,e1=sample_route(part,plan['Routes']['StarterA']);n2,e2=sample_route(part_income,plan['Routes']['ReceptionWhenPurchased'])
 for q in tiles:
  if select(q,core):continue
  x,_,z=q['PlacementPlotLocalXYZ'];ck(hit(part,x,z) is None,('unbought tile remains unbuilt',q['PieceId']))
 # An absent central required panel cannot accidentally appear because
 # another instance uses the same reusable geometry. No whole-room proxy.
 missing=next(r for r in tiles if r['PieceId']=='StarterHall:Bay:01_02:FloorTile:01');hole=assemble([r for r in tiles if r is not missing],lod);x,_,z=missing['PlacementPlotLocalXYZ'];ck(hit(hole,x,z)is None,'remove one actual purchased tile leaves its exact art absent')
 phase.append({'Tier':'LOD1'if lod else'Near','ActualCompleteFoundationAndTileSupportRays':completed,'ActualAdjacentSeamPairs':seams,'MaximumCompleteDatumError':max_error,'FirstTankAThreeBayActualDryFootSupportRays':n1,'FirstRegisterFourBayActualDryFootSupportRays':n2,'MaximumPartialDatumError':max(e1,e2),'UnbuiltPanelNegativePassed':True})
result={'Schema':'StarterFloorArtActualFreshGeometryProofV1','BindingSHA256':sha(M),'AssignedGeometrySHA256':data['ExactAssignedGeometrySHA256'],'ExactSourcePlanSHA256ForRoute':sha(ART/'aquarium_unified_plan/revised/reports/Unified_Aquarium_Audited_Loop_Candidate.json'),'Checks':count,'FreshImportedRawMeshes':rep,'Phases':phase,'UniqueTemplateFamilies':8,'ExactPurchasablePieceCount':30,'NativeStudioTested':False,'Scope':'Actual raw GLBs and source-based dry foot support at authored transformed positions. Does not certify Roblox imported collider, active purchase state, actual models of walls/tanks or visitor runtime.'}
(P/'reports'/'STARTER_FLOOR_ACTUAL_GEOMETRY_PROOF.json').write_text(json.dumps(result,indent=2)+'\n');print('ACTUAL FRESH GLB PROOF',count,'checks',len(rep),'real near/far assets',phase,flush=True)
