"""Fresh actual exported GLB reimport + exact triangle/SAT route proof.
No current native/authority edits. Imported geometry is verified in Blender,
not Roblox Studio. All source visitor polylines are continuous intervals.
"""
import bpy,math,json,hashlib,struct
from pathlib import Path
from mathutils import Vector
from mathutils.bvhtree import BVHTree
import numpy as np
P=Path(__file__).resolve().parent.parent
plan=json.loads((P.parent/'aquarium_planning'/'ACTUAL_AQUARIUM_LAYOUT_SOURCE_PROOF.json').read_text())
room=plan['Rooms']['StarterHall']
C=0
def ck(v,msg):
 global C;C+=1
 if not v:raise AssertionError(msg)
def glb_info(f):
 b=f.read_bytes();magic,version,n=struct.unpack_from('<4sII',b,0);ck(magic==b'glTF' and version==2 and len(b)==n,'GLB exact header')
 p=12;data=None;binary=None
 while p<len(b):
  l,t=struct.unpack_from('<II',b,p);p+=8;v=b[p:p+l];p+=l
  if t==0x4e4f534a:data=json.loads(v)
  elif t==0x004e4942:binary=v
 ck(data is not None and binary is not None,'actual embedded data')
 ck(not any('uri'in x for x in data['buffers']),'no external buffers')
 counts=[]
 for mesh in data['meshes']:
  cnt=0
  for prim in mesh['primitives']:
   ck(prim.get('mode',4)==4,'triangle primitive')
   c=data['accessors'][prim['indices']]['count']if'indices'in prim else data['accessors'][prim['attributes']['POSITION']]['count']
   ck(c%3==0,'indexed triangles');cnt+=c//3
  counts.append(cnt);ck(cnt<20000,'user hard individual mesh cap')
 glass=[x for x in data['materials']if'GlassBlue'in x.get('name','')]
 if 'StarterHall'in f.name:
  ck(len(glass)==1 and glass[0].get('alphaMode')=='BLEND','actual exported transparent glass')
  ck(glass[0]['pbrMetallicRoughness']['baseColorFactor'][3]<=.30,'actual clear glass alpha')
 return {'Bytes':len(b),'SHA256':hashlib.sha256(b).hexdigest(),'Meshes':len(counts),'Triangles':sum(counts),'MaxIndividualMeshTriangles':max(counts),'GlassAlphaMode':glass[0].get('alphaMode')if glass else None,'GlassAlpha':glass[0]['pbrMetallicRoughness']['baseColorFactor'][3]if glass else None}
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
rows={}
for key in ['AquariumPlotPad','AquariumRoom_StarterHall']:
 for suffix in ('','_LOD1'):
  name=key+suffix;f=P/'models'/(name+'.glb');g=glb_info(f);tri,names,points=fresh(f)
  ck(g['Triangles']==len(tri),'fresh actual triangle count')
  bounds=[points.min(axis=0).tolist(),points.max(axis=0).tolist()]
  g['FreshBoundsRobloxXYZ']=bounds;g['FreshReimportTris']=len(tri)
  if key=='AquariumPlotPad':
   ck(bounds[0][0]>=-36.001 and bounds[1][0]<=36.001 and bounds[0][2]>=-41.001 and bounds[1][2]<=41.001,'exact plot footprint')
   offset=np.zeros(3);floor=.04;halfX,halfZ=36,41
  else:
   ck(bounds[0][0]>=-14.976 and bounds[1][0]<=14.976,'exact no side shared seam projection')
   ck(bounds[1][2]<=13.976 and bounds[0][2]>=-15.15,'back shared, front exposed only')
   offset=np.array(room['Center']);floor=.10;halfX,halfZ=15,14
   doorCount=0
   for side,val in room['Doors'].items():
    x,y,z=val['RoomLocalCenter'];a,b=(2.8,.65)if side in('Front','Back')else(.65,2.8)
    hits=aabb_hits(tri,names,[x-a,.15,z-b],[x+a,6.4,z+b]);ck(not hits,'genuine door clear '+side+': '+str(hits[:4]));doorCount+=1
   g['ExactDoorPrismsClear']=doorCount
   for tid,t in room['Tanks'].items():
    x,y,z=t['Position'];sx,sy,sz=t['NativeCollisionSize']
    if abs(t['Yaw'])%180==90:sx,sz=sz,sx
    lo=[x-sx/2,y,z-sz/2];hi=[x+sx/2,y+sy,z+sz/2]
    hits=aabb_hits(tri,names,lo,hi);ck(not hits,'actual native Tank cleared '+tid+': '+str(hits[:4]))
   g['ExactTankProxyVolumesClear']=len(room['Tanks'])
  pathRows=list(plan['CanonicalFullRoutes'].items())
  # Additional conservative approach reservations (not new native routes).
  # Register ends just in front of its actual native counter interaction
  # rather than requiring actor center on collider's very edge.
  pathRows += [('ContractorApproach',[plan['PlotMarkerLocal']['Entrance'],[10,.16,-38]]),
               ('RegisterApproach',[[0,.18,-27.2],[10.4,.18,-27.2]]),
               ('BuildApproach',[[0,.18,-31.2],plan['PlotMarkerLocal']['BuildTerminal']])]
  swept=0;routeProblems=[]
  for rid,path in pathRows:
   for aa,bb in zip(path,path[1:]):
    a=np.asarray(aa)-offset;b=np.asarray(bb)-offset;hits=route_hits(tri,names,a,b);swept+=1
    if hits:routeProblems.append({'Route':rid,'A':a.tolist(),'B':b.tolist(),'HitCount':len(hits),'Meshes':sorted(set(r[1]for r in hits))})
  g['PathsSwept']=len(pathRows);g['SweptSegments']=swept;g['RouteProblems']=routeProblems
  (P/'reports'/(name+'_route_interim.json')).write_text(json.dumps(g,indent=2)+'\n')
  ck(not routeProblems,'real continuous actor corridor hits '+str(routeProblems[:3]))
  tree=bvh_from_tris(tri);rays=0;roofMin=100;roofRays=0
  for _,path in pathRows:
   for a,b in zip(path,path[1:]):
    a=np.asarray(a)-offset;b=np.asarray(b)-offset;n=max(1,math.ceil(np.linalg.norm(b-a)/.8))
    for i in range(n+1):
     x,y,z=a+(b-a)*i/n
     if abs(x)>halfX-.10 or abs(z)>halfZ-.10:continue
     hit=yhit(tree,x,z,floor+.05,-1);ck(hit is not None and abs(hit-floor)<.018,'actual walk surface at '+str((x,z,hit)))
     rays+=1
  g['ActualFloorSupportRays']=rays
  if key=='AquariumRoom_StarterHall':
   for tid,t in room['Tanks'].items():
    x,y,z=t['Position'];sx,sy,sz=t['NativeCollisionSize']
    if abs(t['Yaw'])%180==90:sx,sz=sz,sx
    for xx in np.linspace(x-sx/2+.1,x+sx/2-.1,7):
     for zz in np.linspace(z-sz/2+.1,z+sz/2-.1,7):
      hit=yhit(tree,xx,zz,y+sy+.015,1)
      ck(hit is not None and hit>=7.65-.01,'actual roof underside over tank '+tid+' '+str((xx,zz,hit)))
      roofRays+=1;roofMin=min(roofMin,hit)
   # Actual roof coverage at sampled open interior, including true transparent skylight.
   for x in np.linspace(-14.5,14.5,17):
    for z in np.linspace(-13.6,13.6,15):
     h=yhit(tree,x,z,7.66,1);ck(h is not None and h<=13,'actual complete pitched roof coverage '+str((x,z,h)))
     roofRays+=1
   g['RoofClearanceRays']=roofRays;g['MinTankRoofUnderside']=roofMin
  rows[name]=g;print('PASS',name,g['Triangles'],g['MaxIndividualMeshTriangles'],swept,rays,roofRays,flush=True)
out={'Schema':'OriginalAquariumStarterPlotActualGLBProofV1','Checks':C,'ActualNativeStudioTested':False,'SourceProofSHA256':hashlib.sha256((P.parent/'aquarium_planning'/'ACTUAL_AQUARIUM_LAYOUT_SOURCE_PROOF.json').read_bytes()).hexdigest(),'Models':rows}
(P/'reports'/'ActualGLBReimportAndGeometryProof.json').write_text(json.dumps(out,indent=2)+'\n')
print('CHECKS',C,flush=True)
