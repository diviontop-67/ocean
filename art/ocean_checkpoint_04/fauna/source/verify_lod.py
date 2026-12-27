import bpy,json,hashlib,statistics
from mathutils.bvhtree import BVHTree
from pathlib import Path
R=Path(__file__).resolve().parents[1]
def load(k):
 bpy.ops.object.select_all(action='SELECT');bpy.ops.object.delete(use_global=False)
 bpy.ops.import_scene.gltf(filepath=str(R/'models'/(k+'.glb')));bpy.context.view_layer.update()
 verts=[];tris=[]
 for o in bpy.context.scene.objects:
  if o.type!='MESH':continue
  o.data.calc_loop_triangles()
  n=len(verts);verts += [o.matrix_world@v.co for v in o.data.vertices]
  tris += [tuple(n+i for i in p.vertices) for p in o.data.loop_triangles]
 return verts,tris
def dist(a,b):
 verts,tris=a;other=BVHTree.FromPolygons(*b,all_triangles=True)
 samples=verts+[(verts[t[0]]+verts[t[1]]+verts[t[2]])/3 for t in tris]
 ds=sorted(other.find_nearest(x)[3] for x in samples)
 return {'Samples':len(ds),'Median':statistics.median(ds),'P95':ds[int(.95*(len(ds)-1))],'Maximum':max(ds)}
proof={}
for k in ('Habitat_GiantClam_A','Habitat_SpongeChimneys_A'):
 n,f=load(k),load(k+'_LOD1')
 proof[k]={'NearToLOD':dist(n,f),'LODToNear':dist(f,n)}
 print(k,proof[k],flush=True)
 assert max(proof[k]['NearToLOD']['P95'],proof[k]['LODToNear']['P95'])<.14,k
 assert max(proof[k]['NearToLOD']['Maximum'],proof[k]['LODToNear']['Maximum'])<.38,k
(R/'reports/FAUNA_LOD_SURFACE_PROOF.json').write_text(json.dumps(proof,indent=2)+'\n')
print('PASS actual near/LOD bidirectional visual surface sampling')
