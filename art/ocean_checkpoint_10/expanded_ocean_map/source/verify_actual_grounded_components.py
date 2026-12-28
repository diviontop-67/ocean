"""Actual editable component support graph from source vertices, real triangle
surface contacts and closed solid overlap. No live collider/authority."""
import bpy,sys,json,hashlib,itertools
from pathlib import Path
from mathutils import Vector
from mathutils.bvhtree import BVHTree
from collections import Counter,deque
P=Path(__file__).resolve().parents[1];a=sys.argv[sys.argv.index('--')+1:];key=a[0]
f=P/'models'/(key+'.blend');bpy.ops.wm.open_mainfile(filepath=str(f));bpy.context.view_layer.update();obs=[o for o in bpy.context.scene.objects if o.type=='MESH']
def actual(o):
 o.data.calc_loop_triangles();v=[o.matrix_world@q.co for q in o.data.vertices];fs=[tuple(t.vertices)for t in o.data.loop_triangles];edge=Counter(tuple(sorted((p.vertices[i-1],p.vertices[i])))for p in o.data.polygons for i in range(len(p.vertices)))
 return {'V':v,'F':fs,'Lo':Vector(tuple(min(q[i]for q in v)for i in range(3))),'Hi':Vector(tuple(max(q[i]for q in v)for i in range(3))),'B':BVHTree.FromPolygons(v,fs,all_triangles=True,epsilon=.00002),'Closed':bool(edge)and all(n==2 for n in edge.values())}
g={o.name:actual(o)for o in obs}
def broad(a,b):return all(a['Lo'][i]<=b['Hi'][i]+.00012 and b['Lo'][i]<=a['Hi'][i]+.00012 for i in range(3))
def inside(t,p):
 votes=[]
 for direction in (Vector((1,.179,.257)).normalized(),Vector((.213,1,.411)).normalized(),Vector((.171,.213,1)).normalized()):
  q=p.copy();cross=0
  for i in range(64):
   h=t.ray_cast(q,direction,150)
   if h[0]is None:break
   cross+=1;q=h[0]+direction*.0001
  votes.append(cross%2==1)
 return sum(votes)>=2
def contains(a,b):
 if not b['Closed']:return False
 for p in a['V'][::max(1,len(a['V'])//80)]:
  if all(b['Lo'][i]+.0001<p[i]<b['Hi'][i]-.0001 for i in range(3))and inside(b['B'],p):return True
 return False
edges={k:set()for k in g};contacts=[]
for k,l in itertools.combinations(g,2):
 x,y=g[k],g[l]
 if not broad(x,y):continue
 method='ActualTriangleContact'if x['B'].overlap(y['B'])else 'ActualClosedSolidOverlap'if contains(x,y)or contains(y,x)else None
 if method:edges[k].add(l);edges[l].add(k);contacts.append([k,l,method])
ground={k for k,v in g.items()if v['Lo'].z<=.055};seen=set(ground);q=deque(ground)
while q:
 for l in edges[q.popleft()]-seen:seen.add(l);q.append(l)
bad=[]
for k in set(g)-seen:
 best=1e9;n=None
 for l in seen:
  for p in g[k]['V'][::max(1,len(g[k]['V'])//80)]:
   q=g[l]['B'].find_nearest(p)
   if q[0]is not None and q[3]<best:best=q[3];n=l
 bad.append({'Name':k,'MinimumSampledSurfaceGap':best,'NearestGroundConnected':n,'ComponentBounds':[list(g[k]['Lo']),list(g[k]['Hi'])]})
out={'Key':key,'ExactSourceBlendSHA256':hashlib.sha256(f.read_bytes()).hexdigest(),'ActualComponents':len(g),'ActuallyGroundedOrGraphConnected':len(seen),'DirectGrounded':sorted(ground),'ActualSurfaceContactEdges':contacts,'Unconnected':bad,'NoLiveColliders':True}
p=P/'reports'/(key+'_ActualComponentGrounding.json');p.write_text(json.dumps(out,indent=2)+'\n');print('GROUND CONTACT',key,len(g),len(seen),'unconnected',bad,flush=True);assert not bad
