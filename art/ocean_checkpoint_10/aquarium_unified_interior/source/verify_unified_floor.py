"""Fresh actual GLB topology, all separate placements and dry support proof.
No native collider or game-state activation; exact planned source positions only.
"""
import bpy,math,json,hashlib,struct,collections
from pathlib import Path
from mathutils import Vector
from mathutils.bvhtree import BVHTree
P=Path(__file__).resolve().parents[1];ART=P.parent
M=P/'reports/UNIFIED_FLOOR_ART_BINDING_CANDIDATE.json';data=json.loads(M.read_text());plan=json.loads((ART/'aquarium_unified_plan/revised/reports/Unified_Aquarium_Audited_Loop_Candidate.json').read_text())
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
 if 'Foundation' in name:return .04
 if 'Entry' not in name:return .10
 gx=x+(-2.5 if 'Left'in name else 2.5);blend=max(0,min(1,5-abs(gx)));return .10-.06*max(0,min(1,1-(z+3.625)/.24))*blend
kit=json.loads((ART/'aquarium_unified_plan/revised/reports/Unified_Aquarium_Granular_Purchase_Kit_Proposal.json').read_text())
meshes={};rep={}
for key,row in data['RawMeshes'].items():
 f=P/row['Path'];ck(sha(f)==row['SHA256'],'exact raw asset bytes')
 tris,mx=binary(f);vs,fs,ma=import_mesh(f);ck(len(fs)==tris==row['AuthorTriangles'],'actual raw/reimport triangle parity')
 nv,ne,vol=topology(vs,fs);b=bounds(vs)
 if 'TemplateSpec' in row:
    q=row['TemplateSpec'];width,depth=q['Width'],q['Depth'];bottom,top=(-.20,.04) if q['Kind']=='Foundation' else(.04,.10)
 else:width,depth,bottom,top=(10,14.5,-.20,.04)if key.startswith('StarterFoundation')else(5,7.25,.04,.10)
 for v,a in zip(b[0]+b[1],[-width/2,bottom,-depth/2,width/2,top,depth/2]):ck(abs(v-a)<2e-5,('exact raw bounds',key,b))
 tree=BVHTree.FromPolygons(vs,fs,all_triangles=True);err=0;ray=0
 for i in range(13):
    for j in range(13):
        x=-width/2+width*i/12;z=-depth/2+depth*j/12;y=hit(tree,x,z);target=expected(key,x,z)
        ck(y is not None,('actual top supported',key,x,z));err=max(err,abs(y-target));ck(abs(y-target)<.005,('actual top datum',key,x,z,y,target));ray+=1
 rep[key]={'ActualSHA256':sha(f),'ActualTriangles':tris,'ActualMaxMeshTriangles':mx,'WeldedVertices':nv,'ManifoldEdges':ne,'PositiveSignedVolume':vol,'ActualBoundsRobloxXYZ':b,'ActualTopSupportRays':ray,'MaximumTopDatumError':err,'Materials':ma}
 meshes[key]=vs,fs
for key,r in rep.items():
 if key.endswith('_LOD1'):
    base=key[:-5];ck(r['ActualTriangles']<=rep[base]['ActualTriangles'],'near/far nonincreasing tris')
    ck(all(abs(a-b)<2e-5 for v,w in zip(r['ActualBoundsRobloxXYZ'],rep[base]['ActualBoundsRobloxXYZ'])for a,b in zip(v,w)),'exact LOD bounds')
rows=data['Pieces'];ids={r['PieceId']for r in rows};ck(len(rows)==len(ids)==160,'exact separate purchases')
ck(ids=={r['PieceId']for r in kit['PieceRows'].values() if r['Category']in('FoundationSlab','IndividualFloorTile')},'all and ONLY exact planned floor ids')
found=[r for r in rows if r['Category']=='FoundationSlab'];tiles=[r for r in rows if r['Category']=='IndividualFloorTile'];ck(len(found)==32 and len(tiles)==128,'exact floor categories')
def overlap(a,b):return max(0,min(a[2],b[2])-max(a[0],b[0]))*max(0,min(a[3],b[3])-max(a[1],b[1]))
for group in (found,tiles):
 area=0
 for i,r in enumerate(group):
    a=r['RectXZ'];ck(a==kit['PieceRows'][r['PieceId']]['PlacementPlan']['RectXZ'],'exact source rect')
    ck(-34<=a[0]<a[2]<=34 and -34<=a[1]<a[3]<=36,'inside original exact building')
    area+=(a[2]-a[0])*(a[3]-a[1]);ck(all(overlap(a,s['RectXZ'])<1e-8 for s in group[:i]),'no overlap')
 ck(abs(area-68*70)<1e-6,'every exact piece covers full union')
for r in tiles:
 parent=r['PieceId'].rsplit(':FloorTile:',1)[0]+':Foundation';ck(r['RequiresAll']==[parent]and parent in ids,'each individual tile requires paid same foundation')
def assemble(group,lod):
 vs=[];fs=[]
 for r in group:
    key=r['LOD1AssetKey']if lod else r['NearAssetKey'];v,f=meshes[key];x,y,z=r['PlacementPlotLocalXYZ'];d=Vector((x,-z,y));start=len(vs);vs.extend(p+d for p in v);fs.extend(tuple(start+i for i in t)for t in f)
 return BVHTree.FromPolygons(vs,fs,all_triangles=True) if fs else None
def finished(x,z):
 return .10-.06*max(0,min(1,1-(z+34)/.24))*max(0,min(1,5-abs(x))) if abs(x)<=5 and z<=-33.76 else .10
def inside(x,z):return -34-1e-7<=x<=34+1e-7 and -34-1e-7<=z<=36+1e-7
def route(tree,points,phase):
 n=0;err=0
 for (x0,z0),(x1,z1)in zip(points,points[1:]):
    m=max(1,math.ceil(math.hypot(x1-x0,z1-z0)/.2))
    for j in range(m+1):
      x=x0+(x1-x0)*j/m;z=z0+(z1-z0)*j/m
      for dx in(-.72,0,.72):
       for dz in(-.72,0,.72):
        u,w=x+dx,z+dz
        if not inside(u,w):continue
        y=hit(tree,u,w);ck(y is not None,('actual dry support',phase,u,w))
        if phase=='Private27':
            ck(.0399<=y<=.1001,('only actual purchased base or tile',y));err=max(err,abs(y-.10))
        else:
            ck(abs(y-finished(u,w))<.005,('complete purchased finished floor only',phase,u,w,y));err=max(err,abs(y-finished(u,w)))
        n+=1
 return n,err
phases=[]
for lod in (False,True):
 full=assemble(tiles,lod);base=assemble(found,lod);grid=0;seams=0;routes=0
 for i in range(137):
  for j in range(141):
    x=-34+i*.5;z=-34+j*.5;y=hit(full,x,z);a=hit(base,x,z)
    ck(y is not None and a is not None,('actual full coverage',x,z));ck(abs(a-.04)<2e-5,'foundation height');ck(abs(y-finished(x,z))<.005,'tile top exact');grid+=1
 # Both actual sides of every individual tile seam for each panel edge.
 for r in tiles:
    a,b,c,d=r['RectXZ']
    for xx in(a,c):
      if xx in(-34,34):continue
      for j in range(1,8):
        z=b+(d-b)*j/8;x0=hit(full,xx-.0005,z);x1=hit(full,xx+.0005,z)
        ck(x0 is not None and x1 is not None and abs(x0-x1)<.005,('flush x seam',r['PieceId'],xx,z));seams+=1
    for zz in(b,d):
      if zz in(-34,36):continue
      for j in range(1,8):
        x=a+(c-a)*j/8;z0=hit(full,x,zz-.0005);z1=hit(full,x,zz+.0005)
        ck(z0 is not None and z1 is not None and abs(z0-z1)<.005,('flush z seam',r['PieceId'],x,zz));seams+=1
 for name,points in plan['Routes'].items():
    n,_=route(full,points,name);routes+=n
 private=set(kit['StarterCoreRequired']);public=set(kit['StarterPublicCoreRequired'])
 p=assemble([r for r in rows if r['PieceId'] in private],lod);q=assemble([r for r in tiles if r['PieceId'] in public],lod)
 n1,e1=route(p,plan['Routes']['StarterA'],'Private27');n2,e2=route(q,plan['Routes']['StarterA'],'Public74')
 # Test actual register route after exact required fourth bay and registration
 # floor prerequisites, without pretending it exists in first private state.
 rece=set(kit['PieceRows']['Service:ReceptionBase']['RequiresAll'])|public;reg=assemble([r for r in tiles if r['PieceId']in rece],lod)
 n3,e3=route(reg,plan['Routes']['ReceptionWhenPurchased'],'Register')
 # Each one removed paid panel leaves the exact panel center invisible in
 # finished tile geometry (not implicit whole-room bought or shared template).
 for missing in tiles:
    others=assemble([r for r in tiles if r is not missing],lod);x,_,z=missing['PlacementPlotLocalXYZ'];ck(hit(others,x,z) is None,('unpaid tile negative',missing['PieceId']))
 phases.append({'Tier':'LOD1'if lod else'Near','ActualFullFoundationTileRays':grid,'ActualSeamPairs':seams,'ActualCompleteRouteFootRays':routes,
    'FirstPrivate27RouteFootRays':n1,'PrivateOnlyMaxStepAboveFoundation':e1,'Public74RouteFootRays':n2,'RegisterExactFourthBayFootRays':n3,'EachOf128RemovedPanelNegatives':True})
result={'Schema':'TempestTideUnifiedFloorActualProofV1','SourceOnly':True,'NativeStudioTested':False,'BindingSHA256':sha(M),'ExactPlanSHA256':data['LayoutSHA256'],'Checks':count,
    'FreshRawMeshes':rep,'Phases':phases,'NoUnpaidWholeRoomArt':'Actual distinct piece removals only; runtime gating separate.'}
(P/'reports'/'UNIFIED_FLOOR_ACTUAL_GEOMETRY_PROOF.json').write_text(json.dumps(result,indent=2)+'\n')
print('UNIFIED FLOOR ACTUAL',count,'checks',len(rep),'real raw GLBs',phases,flush=True)
