"""Actual art geometry contact graph. Every static visible product component
must genuinely touch/overlap connected hull/another seated structure, not
merely be close or share parent. No gameplay/collision model changes."""
import bpy,sys,json,math,itertools,hashlib
from pathlib import Path
from collections import deque,Counter
from mathutils import Vector
from mathutils.bvhtree import BVHTree
P=Path(__file__).resolve().parents[1];A=sys.argv[sys.argv.index('--')+1:];B=Path(A[0])if A else P/'delivery/GUPPY_01_NEW_STYLE_BLOCKOUT.blend';bpy.ops.wm.open_mainfile(filepath=str(B));sc=bpy.context.scene;root=next(o for o in bpy.context.scene.objects if o.type=='EMPTY' and o.name.startswith('PublicMerchantCanopy_'));sc.frame_set(1);bpy.context.view_layer.update()
objects=[o for o in root.children_recursive if o.type=='MESH']
def components(o):
 o.data.calc_loop_triangles();W=o.matrix_world;unique={};v=[];idx=[]
 for q in o.data.vertices:
  p=W@q.co;k=tuple(round(float(x),6)for x in p)
  if k not in unique:unique[k]=len(v);v.append(p)
  idx.append(unique[k])
 f=[tuple(idx[j]for j in t.vertices)for t in o.data.loop_triangles];f=[z for z in f if len(set(z))==3]
 parents=list(range(len(v)))
 def find(i):
  while parents[i]!=i:parents[i]=parents[parents[i]];i=parents[i]
  return i
 def join(i,j):
  i=find(i);j=find(j)
  if i!=j:parents[j]=i
 for tri in f:join(tri[0],tri[1]);join(tri[1],tri[2])
 groups={}
 for tri in f:groups.setdefault(find(tri[0]),[]).append(tri)
 for j,F in enumerate(sorted(groups.values(),key=lambda z:-len(z))):
  keys=sorted({k for t in F for k in t});lookup={k:i for i,k in enumerate(keys)};vv=[v[k]for k in keys];ff=[tuple(lookup[k]for k in t)for t in F];a=Vector(tuple(min(p[i]for p in vv)for i in range(3)));b=Vector(tuple(max(p[i]for p in vv)for i in range(3)));edges=Counter(tuple(sorted((t[i-1],t[i])))for t in ff for i in range(3));yield o.name+'#'+str(j),{'V':vv,'F':ff,'A':a,'B':b,'Tree':BVHTree.FromPolygons(vv,ff,all_triangles=True,epsilon=.00002),'Closed':bool(edges)and all(n==2 for n in edges.values())}
G=dict(c for o in objects for c in components(o))
def aabb(a,b):
 return all(a['A'][i]<=b['B'][i]+.00005 and a['B'][i]+.00005>=b['A'][i]for i in range(3))
def inside(t,p):
 # Strict odd ray parity at several deterministic oblique directions;
 # actual mesh must be closed. Multiple directions reject edge ambiguity.
 votes=[]
 for direction in (Vector((1,.179,.257)).normalized(),Vector((.213,1,.411)).normalized(),Vector((.171,.213,1)).normalized()):
  q=p.copy();cross=0
  for i in range(64):
   h=t.ray_cast(q,direction,80)
   if h[0]is None:break
   cross+=1;q=h[0]+direction*.0001
  votes.append(cross%2==1)
 return sum(votes)>=2
def containment(a,b):
 if not b['Closed']:return False
 select=a['V'][::max(1,len(a['V'])//23)]
 for q in select:
  if all(b['A'][i]+.0001<q[i]<b['B'][i]-.0001 for i in range(3)) and inside(b['Tree'],q):return True
 return False
edges={k:set()for k in G};kind={};pairs=0
for k,l in itertools.combinations(G,2):
 a,b=G[k],G[l]
 if not aabb(a,b):continue
 pairs+=1
 if a['Tree'].overlap(b['Tree']):
  method='ActualTriangleSurfaceContact'
 elif containment(a,b)or containment(b,a):
  method='ActualClosedSolidVolumeOverlap'
 else:continue
 edges[k].add(l);edges[l].add(k);kind[(k,l)]=method
# Ground-seated actual support components (post plinths, counter and
# planters) physically intersect the common grade; all other visible
# triangle shells must contact those real ground supports.
seeds={k for k,v in G.items()if v['A'].z<=.012};assert seeds
seen=set(seeds);q=deque(seeds)
while q:
 k=q.popleft()
 for l in edges[k]-seen:seen.add(l);q.append(l)
missing=sorted(set(G)-seen)
# Actual minimum sampled nearest-surface separation for any disconnected
# leaves, to identify where a physical support must be corrected.
evidence=[]
for k in missing:
 a=G[k];minDist=1e9;nearest=None
 for l in seen:
  b=G[l]
  if any(a['A'][i]>b['B'][i]+.4 or a['B'][i]<b['A'][i]-.4 for i in range(3)):continue
  for v in a['V'][::max(1,len(a['V'])//80)]:
   res=b['Tree'].find_nearest(v)
   if res[0]is not None and res[3]<minDist:minDist=res[3];nearest=l
 evidence.append({'Mesh':k,'NearestConnectedMesh':nearest,'SampledSurfaceGap':minDist if nearest else None,'ConnectedToDisconnected':sorted(edges[k]),'ActualBounds':[list(a['A']),list(a['B'])]})
out={'File':B.name,'ExactSourceSHA256':hashlib.sha256(B.read_bytes()).hexdigest(),'VisibleStaticMeshLeaves':len(objects),'ActualWeldedTriangleComponents':len(G),'BroadphaseCandidatePairs':pairs,'ActualContactEdges':len(kind),'ConnectedFromActualGroundSeatedSupports':len(seen),'ActualGradeSupportComponents':sorted(seeds),'UnseatedMeshes':evidence,'ConnectedGraph':{k:sorted(v)for k,v in edges.items()}}
(P/'reports'/(B.stem+'_ACTUAL_CONNECTED_COMPONENTS.json')).write_text(json.dumps(out,indent=2)+'\n');print('ACTUAL_PUBLIC_FURNISHING_COMPONENT_CONNECTIVITY',len(G),len(kind),len(seen),'Unseated:',[(x['Mesh'],x['NearestConnectedMesh'],x['SampledSurfaceGap'])for x in evidence],flush=True)
