import bpy, math
import numpy as np
from mathutils import Vector
from mathutils.bvhtree import BVHTree
def fresh(f):
 bpy.ops.object.select_all(action='SELECT');bpy.ops.object.delete(use_global=False);bpy.ops.import_scene.gltf(filepath=str(f));bpy.context.view_layer.update()
 tris=[];names=[];pts=[]
 for o in bpy.context.scene.objects:
  if o.type!='MESH':continue
  o.data.calc_loop_triangles()
  a=np.array([tuple(o.matrix_world@v.co)for v in o.data.vertices],dtype=float)
  p=a[:,[0,2,1]].copy();p[:,2]*=-1
  pts.append(p)
  for t in o.data.loop_triangles:
   tris.append(p[list(t.vertices)]);names.append(o.name)
 arr=np.array(tris);allpts=np.vstack(pts);return arr,names,allpts
def tri_aabb_hit(v,h):
 if np.any(v.min(axis=0)>h+1e-7)or np.any(v.max(axis=0)<-h-1e-7):return False
 edges=(v[1]-v[0],v[2]-v[1],v[0]-v[2]);normal=np.cross(edges[0],edges[1])
 axes=[normal]
 for e in edges:
  axes.extend((np.cross(e,(1.,0.,0.)),np.cross(e,(0.,1.,0.)),np.cross(e,(0.,0.,1.))))
 for a in axes:
  if np.dot(a,a)<1e-16:continue
  p=v@a;r=np.dot(np.abs(a),h)
  if p.min()>r+1e-7 or p.max()<-r-1e-7:return False
 return True
def aabb_hits(tris,names,lo,hi):
 lo=np.asarray(lo);hi=np.asarray(hi);c=(lo+hi)/2;h=(hi-lo)/2
 good=np.flatnonzero(np.all(tris.max(axis=1)>=lo-1e-7,axis=1)&np.all(tris.min(axis=1)<=hi+1e-7,axis=1))
 return [(int(i),names[i])for i in good if tri_aabb_hit(tris[i]-c,h)]
def route_hits(tris,names,a,b):
 a=np.asarray(a);b=np.asarray(b);d=b-a;horizontal=math.hypot(d[0],d[2])
 if horizontal<1e-6:e=np.array([1.,0.,0.])
 else:e=np.array([d[0]/horizontal,0,d[2]/horizontal])
 cross=np.array([-e[2],0,e[0]]);basis=np.stack((e,np.array([0.,1.,0.]),cross),axis=1)
 lo=min(a[1],b[1]);hi=max(a[1],b[1])+6.2
 center=np.array([(a[0]+b[0])/2,(lo+hi)/2,(a[2]+b[2])/2]);half=np.array([horizontal/2+.9,(hi-lo)/2,.9])
 # Broad phase in world coordinates, then exact SAT on conservative
 # aligned prism covering the entire radius-.9 segment swept volume.
 ext=np.abs(basis)@half;mn=center-ext;mx=center+ext
 good=np.flatnonzero(np.all(tris.max(axis=1)>=mn-1e-7,axis=1)&np.all(tris.min(axis=1)<=mx+1e-7,axis=1))
 return [(int(i),names[i])for i in good if tri_aabb_hit((tris[i]-center)@basis,half)]
def bvh_from_tris(tris):
 # Actual triangle vertices in Blender coordinates, no duplicate
 # topological assumptions.
 v=tris.reshape(-1,3).copy();v=v[:,[0,2,1]];v[:,1]*=-1
 return BVHTree.FromPolygons([Vector(x)for x in v],[(i,i+1,i+2)for i in range(0,len(v),3)],all_triangles=True)
def yhit(tree,x,z,y,direction):
 pos,_,_,_=tree.ray_cast(Vector((x,-z,y)),Vector((0,0,direction)),40)
 return None if pos is None else pos.z
