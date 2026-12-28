"""Independent actual imported triangle component connectivity (without falsely
declaring disconnected UV-split vertices detached). Intersection or true inside
occupancy of each closed fin/crease/stalk at rest and representative skin poses."""
from pathlib import Path
import bpy,sys,json,hashlib,math
from mathutils import Vector
from mathutils.bvhtree import BVHTree
import numpy as np
ROOT=Path(__file__).resolve().parents[1];sys.path.insert(0,str(Path(__file__).parent))
from build_marine_fish import SPEC
sha=lambda p:hashlib.sha256(p.read_bytes()).hexdigest()
def topology(mesh):
 vs=[tuple(v.co)for v in mesh.vertices];parent=list(range(len(vs)))
 def find(i):
  while parent[i]!=i:parent[i]=parent[parent[i]];i=parent[i]
  return i
 def union(a,b):
  a,b=find(a),find(b)
  if a!=b:parent[b]=a
 ids={}
 for i,p in enumerate(vs):
  q=tuple(round(k,5)for k in p)
  if q in ids:union(i,ids[q])
  else:ids[q]=i
 mesh.calc_loop_triangles();faces=[tuple(f.vertices)for f in mesh.loop_triangles]
 for f in faces:union(f[0],f[1]);union(f[1],f[2])
 groups={}
 for f in faces:groups.setdefault(find(f[0]),[]).append(f)
 # Largest closed sculpt is skull/body; other closed sheet/tube islands must
 # physically intersect or be contained by another component, not hover.
 return sorted(groups.values(),key=len,reverse=True)
def check_graph(v,groups):
 trees=[BVHTree.FromPolygons(v,fs,all_triangles=True,epsilon=0)for fs in groups];bounds=[]
 for fs in groups:
  ids=sorted({i for f in fs for i in f});arr=np.array([v[i][:]for i in ids]);bounds.append((arr.min(0),arr.max(0),ids))
 adj=[set()for _ in groups];links=[]
 for i in range(len(groups)):
  lo,hi,ii=bounds[i]
  for j in range(i):
   lj,hj,jj=bounds[j]
   if (np.maximum(lo,lj)>np.minimum(hi,hj)+1e-7).any():continue
   overlaps=trees[i].overlap(trees[j]);connected=bool(overlaps)
   if connected:
    adj[i].add(j);adj[j].add(i);links.append((i,j,len(overlaps)))
 reached={0};todo=[0]
 while todo:
  a=todo.pop()
  for b in adj[a]-reached:reached.add(b);todo.append(b)
 # Actual hull intersections require contact; tiny embedded colored features
 # with no intersected triangles can lie completely inside another surface.
 # Explicit closed-volume parity test on one real triangle centroid, not AABB.
 def contained(q,bv):
  d=Vector((.813,.513,.276)).normalized();r=q.copy();hits=0
  for _ in range(100):
   loc,normal,idx,dist=bv.ray_cast(r,d,1000)
   if loc is None:break
   hits+=1;r=loc+d*.00002
  return hits%2==1
 for i in list(set(range(len(groups)))-reached):
  q=sum((v[k]for k in groups[i][0]),Vector())/3
  if any(contained(q,trees[j])for j in reached):
   reached.add(i);links.append((i,-1,0))
 return sorted(set(range(len(groups)))-reached),links
def verify(p):
 bpy.ops.wm.read_factory_settings(use_empty=True);bpy.ops.import_scene.gltf(filepath=str(p))
 scene=bpy.context.scene;arm=next(o for o in scene.objects if o.type=='ARMATURE');mesh=next(o for o in scene.objects if o.type=='MESH'and any(m.type=='ARMATURE'for m in o.modifiers))
 arm.animation_data.action=None
 for tr in arm.animation_data.nla_tracks:tr.mute=True
 for pb in arm.pose.bones:pb.matrix_basis.identity()
 bpy.context.view_layer.update();groups=topology(mesh.data)
 def ev():
  bpy.context.view_layer.update();e=mesh.evaluated_get(bpy.context.evaluated_depsgraph_get());m=e.to_mesh();v=[e.matrix_world@q.co for q in m.vertices];e.to_mesh_clear();return v
 def check(label):
  v=ev();missing,links=check_graph(v,groups)
  b=[]
  for i in missing:
   ids=sorted({k for f in groups[i]for k in f});ar=np.array([v[k][:]for k in ids]);b.append({'component':i,'triangles':len(groups[i]),'min':ar.min(0).tolist(),'max':ar.max(0).tolist()})
  return {'case':label,'unconnected':b,'links':links}
 results=[check('rest')]
 for a in list(bpy.data.actions):
  if any(x in a.name for x in ('Cruise','Active','Escape')):
   arm.animation_data.action=a;s,e=map(float,a.frame_range)
   for f in np.linspace(s,e,9):
    scene.frame_set(int(f),subframe=f-int(f));results.append(check(a.name+':'+str(f)))
 fails=[r for r in results if r['unconnected']]
 out={'rawSha256':sha(p),'file':p.name,'trueTriangleIslandsAfterPositionWeld':len(groups),'islandTriangleCounts':[len(x)for x in groups],'sampledCases':len(results),'unconnectedCases':fails,'nativeStudioVerified':False}
 (p.parent/(p.stem+'_AttachmentWitness.json')).write_text(json.dumps(out,indent=2))
 print('ATTACH',p.name,'components',len(groups),'fails',len(fails),'first',fails[:1],flush=True)
 return out
if __name__=='__main__':
 ids=sys.argv[sys.argv.index('--')+1].split(',')if '--'in sys.argv else list(SPEC)
 for sp in ids:
  s=SPEC[sp]
  for i in [0,1,2]:
   p=ROOT/'models'/s['key']/(s['key']+(''if not i else '_LOD'+str(i))+'.glb');verify(p)
