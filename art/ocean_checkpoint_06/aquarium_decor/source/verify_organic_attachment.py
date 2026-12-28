"""Actual fresh GLB physical attachment graph for coral branches and leaves.
Triangle BVH overlap across welded geometry islands; no reliance on artist
names for internal branch attachment or just AABB coincidence."""
from pathlib import Path
from mathutils import Vector
from mathutils.bvhtree import BVHTree
import bpy,json,sys,hashlib
P=Path(__file__).resolve().parent;sys.path.insert(0,str(P))
from verify_render_aquarium_decor import import_asset
ROOT=P.parent

def decompose(mesh):
 mesh.data.calc_loop_triangles();vs=[];ids={};mp={}
 for v in mesh.data.vertices:
  pt=tuple(mesh.matrix_world@v.co);key=tuple(round(c,6) for c in pt)
  if key not in ids:ids[key]=len(vs);vs.append(pt)
  mp[v.index]=ids[key]
 tris=[tuple(mp[j]for j in t.vertices)for t in mesh.data.loop_triangles];parent=list(range(len(vs)))
 def get(i):
  while i!=parent[i]:parent[i]=parent[parent[i]];i=parent[i]
  return i
 def join(i,j):parent[get(i)]=get(j)
 for a,b,c in tris:join(a,b);join(a,c)
 groups={}
 for t in tris:groups.setdefault(get(t[0]),[]).append(t)
 out=[]
 for g in groups.values():
  keys=sorted({i for t in g for i in t});imap={k:i for i,k in enumerate(keys)};points=[Vector(vs[i])for i in keys];ts=[tuple(imap[i]for i in t)for t in g]
  bbox=[tuple(fn(v[a]for v in points)for a in range(3))for fn in (min,max)]
  out.append((mesh.name,points,ts,bbox,BVHTree.FromPolygons(points,ts,all_triangles=True,epsilon=1e-5)))
 return out
rows=[]
for key in ('Decor_ReefCoral','Decor_RiverPlant'):
 for lid in ('','_LOD1'):
  path=ROOT/'models'/key/(key+lid+'.glb');proof,meshes=import_asset(path)
  if key=='Decor_ReefCoral':allowed=lambda name:any('_'+x in name for x in ('StoneTop','coral1','coral2','coral3'));roots=lambda name:'_StoneTop'in name
  else:allowed=lambda name:any('_'+x in name for x in ('Soil','Stems','leaf1','leaf2','leaf3'));roots=lambda name:'_Soil'in name
  islands=[part for m in meshes if allowed(m.name)for part in decompose(m)];assert len(islands)>15
  edges=[];graph=[[] for _ in islands]
  for i,aa in enumerate(islands):
   for j in range(i+1,len(islands)):
    bb=islands[j];a=aa[3];b=bb[3]
    if not all(a[0][k]<=b[1][k]+1e-5 and b[0][k]<=a[1][k]+1e-5 for k in range(3)):continue
    overlap=aa[4].overlap(bb[4]);
    if overlap:edges.append([i,j,len(overlap)]);graph[i].append(j);graph[j].append(i)
  reachable={i for i,x in enumerate(islands)if roots(x[0])};assert len(reachable)==1;todo=list(reachable)
  while todo:
   for j in graph[todo.pop()]:
    if j not in reachable:reachable.add(j);todo.append(j)
  failed=[{'Index':i,'Mesh':x[0],'Bounds':x[3],'Triangles':len(x[2])}for i,x in enumerate(islands)if i not in reachable]
  row={'Key':proof['Key'],'SHA256':proof['SHA256'],'Islands':len(islands),'TriangleOverlapEdges':len(edges),'ReachableFromRealBase':len(reachable),'UnattachedIslands':failed,'GraphEdges':edges,'SourceOnly':True,'NativeVerified':False};rows.append(row);print(row['Key'],row['Islands'],row['ReachableFromRealBase'],'unattached',failed,flush=True)
  assert not failed,failed
(ROOT/'ACTUAL_DECOR_ORGANIC_ATTACHMENT_PROOF.json').write_text(json.dumps({'Rows':rows,'SourceOnly':True,'NativeVerified':False},indent=2)+'\n')
