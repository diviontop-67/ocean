"""Actual editable source component surface correspondence of near and LOD."""
import bpy,json,math
from pathlib import Path
from mathutils import Vector
from mathutils.bvhtree import BVHTree
OUT=Path(__file__).resolve().parent.parent;M=OUT/'models';R=OUT/'reports'
rows=json.loads((R/'Kit_SourceVerification.json').read_text());result=[]
def meshes(path):
 bpy.ops.wm.open_mainfile(filepath=str(path))
 data={}
 for o in bpy.context.scene.objects:
  if o.type!='MESH' or o.hide_render or '_Collision_' in o.name:continue
  coords=[o.matrix_world@v.co for v in o.data.vertices]
  faces=[tuple(f.vertices) for f in o.data.polygons]
  surface=BVHTree.FromPolygons(coords,faces)
  samples=list(coords)
  for f in faces:
   x=sum((coords[i] for i in f),Vector((0,0,0)))/len(f);samples.append(x)
   for a,b in zip(f,f[1:]+f[:1]):samples.append((coords[a]+coords[b])*.5)
  data[o.name]=(surface,samples)
 return data
for a,b in zip(rows[::2],rows[1::2]):
 assert a['Key']==b['Key']
 near=meshes(M/(a['Key']+'.blend'));far=meshes(M/(a['Key']+'_LOD1.blend'))
 assert set(near)-set(far)==set(b['OmittedMicroSurfacePieces']) and set(far)<set(near)
 maxD=0;dist=[]
 for k in far:
  for x,y in ((near[k],far[k]),(far[k],near[k])):
   for p in x[1]:
    hit=y[0].find_nearest(p);assert hit and hit[0] is not None
    dist.append(hit[3]);maxD=max(maxD,hit[3])
 dist.sort();p95=dist[math.ceil(len(dist)*.95)-1]
 assert maxD<.25 and p95<.12,(a['Key'],maxD,p95)
 result.append({'Key':a['Key'],'ExactCorrespondingStructuralComponents':len(far),'OmittedLowFloorMicroPieces':b['OmittedMicroSurfacePieces'],'Samples':len(dist),'MaxBidirectionalSurfaceDistanceStuds':maxD,'P95DistanceStuds':p95,'TrianglesNear':a['Triangles'],'TrianglesLOD1':b['Triangles']})
 print('Actual per-piece near/LOD sample PASS',a['Key'],len(far),len(dist),maxD,p95,flush=True)
(R/'ScenicKit_LOD_SurfaceVerification.json').write_text(json.dumps(result,indent=2))
