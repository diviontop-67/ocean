"""Actual raw glTF plus fresh Blender reimport verification, not Studio."""
from pathlib import Path
import bpy,json,struct,hashlib,math
ROOT=Path(__file__).resolve().parent.parent;N=0

def ck(x,msg):
 global N;N+=1;assert x,msg

def verify(p):
 b=p.read_bytes();magic,ver,n=struct.unpack_from('<4sII',b,0);ck(magic==b'glTF'and ver==2 and n==len(b),p.name+' header');length,tag=struct.unpack_from('<II',b,12);ck(tag==0x4e4f534a,p.name+' JSON');d=json.loads(b[20:20+length]);offset=20+length;sz,tag=struct.unpack_from('<II',b,offset);ck(tag==0x004e4942 and offset+8+sz==len(b),p.name+' BIN');A=d['accessors'];raw=b[offset+8:];meshcounts=[];prim=[]
 for m in d['meshes']:
  count=0
  for q in m['primitives']:
   ck(q.get('mode',4)==4 and A[q['indices']]['count']%3==0,p.name+' indexed triangles');t=A[q['indices']]['count']//3;count+=t;prim.append(t);ck(0<t<20000,p.name+' primitive budget');ck(all(k in q['attributes']for k in ('POSITION','NORMAL','TEXCOORD_0')),p.name+' vertex attributes')
  meshcounts.append(count);ck(count<20000,p.name+' entire mesh budget')
 ck(not any('uri'in x for x in d['buffers'])and all('bufferView'in im for im in d.get('images',[])),p.name+' self-contained embedded actual images');ck(len(d.get('images',[]))>=3,p.name+' approved atlas map content');ck(all(m.get('doubleSided',False) for m in d['materials']),p.name+' foliage/broad surfaces double-sided')
 report=json.loads((ROOT/'reports'/(p.stem+'.json')).read_text());ck(report['SHA256']==hashlib.sha256(b).hexdigest(),p.name+' source bytes')
 bpy.ops.object.select_all(action='SELECT');bpy.ops.object.delete(use_global=False)
 for m in list(bpy.data.meshes):
  if m.users==0:bpy.data.meshes.remove(m)
 for m in list(bpy.data.materials):
  if m.users==0:bpy.data.materials.remove(m)
 bpy.ops.import_scene.gltf(filepath=str(p));bpy.context.view_layer.update();obs=[o for o in bpy.context.scene.objects if o.type=='MESH'];vs=[];counts=[];deg=0
 for o in obs:
  o.data.calc_loop_triangles();counts.append(len(o.data.loop_triangles));ck(len(o.data.loop_triangles)<20000,p.name+' actual fresh mesh cap');ck(len(o.data.uv_layers)>0,p.name+' actual imported UV');v=[o.matrix_world@x.co for x in o.data.vertices];vs+=v
  for t in o.data.loop_triangles:
   a,b0,c=[v[i]for i in t.vertices];if_area=(b0-a).cross(c-a).length*.5
   if if_area<1e-11:deg+=1
 ck(sum(meshcounts)==sum(counts)==report['Triangles'],p.name+' exact triangles');ck(deg==0,p.name+' zero actual degenerate triangles '+str(deg))
 vec=[(float(v.x),float(v.z),float(-v.y))for v in vs];lo=[min(v[i]for v in vec)for i in range(3)];hi=[max(v[i]for v in vec)for i in range(3)];rad=max(math.hypot(v[0],v[2])for v in vec);ck(max(abs(x-y)for a,c in zip([lo,hi],report['BoundsRobloxYUp'])for x,y in zip(a,c))<.0002,p.name+' measured bound');ck(rad<=report['HorizontalLimit']+.001 and hi[1]<=report['HeightLimit']+.001,p.name+' author size envelope');ck(-.24<lo[1]<0,p.name+' true ground mount');ck(len(obs)==len(meshcounts),p.name+' exact meshes')
 return {'SHA256':report['SHA256'],'Bytes':p.stat().st_size,'TriangleCount':sum(counts),'MeshCount':len(obs),'MaxMeshTriangles':max(meshcounts),'MaxPrimitiveTriangles':max(prim),'EmbeddedImages':len(d['images']),'DoubleSided':True,'ActualUV':True,'DegenerateTriangles':deg,'BoundsRobloxYUp':[lo,hi],'HorizontalRadius':rad,'MaxY':hi[1],'CommonScaleCorrection':report['CommonScaleCorrection'],'GLB_BINSHA256':hashlib.sha256(raw).hexdigest()}
rows={}
for p in sorted((ROOT/'assets').glob('*.glb')):rows[p.stem]=verify(p);print('ACTUAL_REIMPORT_PASS',p.stem,rows[p.stem]['TriangleCount'],rows[p.stem]['HorizontalRadius'],rows[p.stem]['MaxY'],flush=True)
for k in ('Habitat_GiantKelpHoldfastGrove_A','Habitat_PlateCoralShelf_A'):
 a,b=rows[k],rows[k+'_LOD1'];ck(a['CommonScaleCorrection']==b['CommonScaleCorrection'],k+' same artistic proportions');ck(b['TriangleCount']<a['TriangleCount']*.45,k+' substantial geometry reduction');delta=max(abs(x-y)for p,q in zip(a['BoundsRobloxYUp'],b['BoundsRobloxYUp'])for x,y in zip(p,q));ck(delta<.26,k+' near/LOD silhouette bounds '+str(delta));a['LODMaxBoundDeltaStuds']=delta;a['LOD1ReductionPercent']=100*(1-b['TriangleCount']/a['TriangleCount'])
D={'Status':'PASS raw GLB plus fresh Blender geometry, true author bounds and same-scale near/LOD. No Roblox Studio placement or authority claims.','Checks':N,'Assets':rows};(ROOT/'reports'/'Actual_Grove_Plate_Binary_Reimport_Proof.json').write_text(json.dumps(D,indent=2));print('ALL_CHECKS_PASS',N,flush=True)
