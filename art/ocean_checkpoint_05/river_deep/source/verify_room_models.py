"""Fresh actual glTF import + independent per-room geometry QA.
No other family manufactured or native collision claimed."""
from pathlib import Path
import sys,json,hashlib,struct,math
import numpy as np
from mathutils import Vector
ROOT=Path(__file__).resolve().parents[1];ROOTALL=ROOT.parents[1]
sys.path.insert(0,str(ROOTALL/'ocean_import_readiness'))
exec((ROOTALL/"ocean_import_readiness/verify_aquarium_art_meshes.py").read_text().split("\nargs=sys.argv")[0])
rows=json.loads((ROOT/'reports/RIVER_DEEP_ART_MANIFEST.json').read_text())['Rows'];canonical=json.loads((ROOTALL/'ocean_import_readiness/AquariumCanonicalArtScaffold.json').read_text());constraints=json.loads((ROOTALL/'ocean_art_work/aquarium_planning/AQUARIUM_AUTHOR_MODEL_FAMILY_CONSTRAINTS.json').read_text())
def gltf(p):
 b=p.read_bytes();n,typ=struct.unpack_from('<II',b,12);assert typ==0x4e4f534a;return json.loads(b[20:20+n])
def boxclip(scene,lo,hi):
 lo=V(lo);hi=V(hi);planes=[]
 for i in range(3):
  a=np.zeros(3);a[i]=1;planes.extend([(a,hi[i]),(-a,-lo[i])])
 hits=[]
 for q in scene.parts:
  ids=np.where(np.all(q['Hi']>=lo-1e-7,axis=1)&np.all(q['Lo']<=hi+1e-7,axis=1))[0]
  for i in ids:
   if clipped_triangle(q['T'][i],planes):hits.append((q['Name'],int(i)))
 return hits
def roof_hit(scene,x,z):
 best=None
 for q in scene.parts:
  lo,hi=q['Bounds']
  if not(lo[0]-1e-5<=x<=hi[0]+1e-5 and lo[2]-1e-5<=z<=hi[2]+1e-5):continue
  pos,normal,idx,dist=q['BVH'].ray_cast(Vector((x,.22,z)),Vector((0,1,0)),18)
  if pos is not None and (best is None or pos.y<best[0]):best=(float(pos.y),q['Name'])
 return best
def disk_intersect(scene,cx,cz,r,loY,hiY):
 # Exact horizontal complete clipped triangle, then Euclidean closest
 # point to circumscribed polygon of disk, 32 sides conservatively outside.
 planes=[(V([0,1,0]),hiY),(V([0,-1,0]),-loY)]
 for i in range(32):
  a=math.tau*i/32;n=V([math.cos(a),0,math.sin(a)]);planes.append((n,n@V([cx,0,cz])+r))
 lo=V([cx-r-.01,loY,cz-r-.01]);hi=V([cx+r+.01,hiY,cz+r+.01]);hits=[]
 for q in scene.parts:
  ids=np.where(np.all(q['Hi']>=lo-1e-7,axis=1)&np.all(q['Lo']<=hi+1e-7,axis=1))[0]
  for i in ids:
   if clipped_triangle(q['T'][i],planes):hits.append((q['Name'],int(i)))
 return hits
R={'SchemaVersion':1,'SourceOnly':True,'NativeVerified':False,'FullCampusAwaitingOtherFamilies':True,'Checks':0,'Errors':[],'Rows':[]}
def ck(ok,id,detail=None):
 R['Checks']+=1
 if not ok:R['Errors'].append({'Label':id,'Detail':detail})
for row in rows:
 key=row['NativeName'];rid='RiverGallery'if'RiverGallery'in key else'DeepDome';locked='Locked'in key;lod=row['Tier']=='LOD1';q=constraints['Rooms'][rid];cr=canonical['RoomFootprints'][rid]
 file=ROOT/'models'/row['File'];assert sha(file)==row['SHA256'];parts=import_actual(file,row['SHA256']);scene=SceneGeometry(parts)
 d=gltf(file);tris=sum(d['accessors'][p['indices']]['count']//3 if 'indices'in p else d['accessors'][p['attributes']['POSITION']]['count']//3 for m in d['meshes']for p in m['primitives'])
 per=[sum(d['accessors'][p['indices']]['count']//3 if'indices'in p else d['accessors'][p['attributes']['POSITION']]['count']//3 for p in m['primitives'])for m in d['meshes']]
 v=np.concatenate([t.reshape(-1,3)for n,t in parts]);lo=v.min(0);hi=v.max(0);actual=len(np.concatenate([t for n,t in parts]));deg=int(sum(np.sum(np.linalg.norm(np.cross(t[:,1]-t[:,0],t[:,2]-t[:,0]),axis=1)<=1e-9)for n,t in parts))
 ck(actual==tris==row['Triangles'],key+'/TriangleParity',[actual,tris,row['Triangles']]);ck(deg==0,key+'/NoDegenerateTriangles',deg);ck(max(per)<20000 and tris<=row['TargetTriangles'],key+'/Budget',[tris,max(per),row['TargetTriangles']])
 ck(np.max(abs(lo-V(row['BoundsNativeYUp'][0])))<1e-4 and np.max(abs(hi-V(row['BoundsNativeYUp'][1])))<1e-4,key+'/BoundsParity',[lo.tolist(),hi.tolist()])
 ck(not d.get('animations')and not d.get('skins')and all(not x.get('uri') for x in d.get('images',[])),key+'/RigidSelfContained')
 roots=d['scenes'][d.get('scene',0)]['nodes'];ck(len(roots)==1 and d['nodes'][roots[0]]['name']==key and np.linalg.norm(V(d['nodes'][roots[0]].get('translation',[0,0,0])))<1e-7,key+'/ExactOrigin')
 bounds_limits=[[-10.5,-10.5] if locked else ([-11.5,-10.5]if rid=='RiverGallery'else[-10.5,-20.0])][0]
 if locked:
  ck(lo[0]>=-10.5-.002 and hi[0]<=10.5+.002 and lo[2]>=-20-.002 and hi[2]<=20+.002,key+'/LockedLotBounds',[lo.tolist(),hi.tolist()])
  ck(hi[1]<=3.01,key+'/LockedLowProfile',float(hi[1]))
  # Locked foundation near seam remains low; no duplication of actual lock portal.
  hits=boxclip(scene,q['Doors']['Front']['NoArtTrianglePrism']['Min'],q['Doors']['Front']['NoArtTrianglePrism']['Max']);ck(not hits,key+'/NoFakeLockDoorObstruction',hits[:8])
  floors=[scene.floor(x,z)for x in(-8,0,8)for z in(-18,-9,0,9)]
  ck(all(f and .04<=f['Y']<=.10 for f in floors),key+'/LockedFoundationFloor',[x for x in floors if not x or not .04<=x['Y']<=.10])
 else:
  if rid=='RiverGallery':ck(lo[0]>=-11.5-.002 and hi[0]<=10.5+.002,key+'/OuterInnerSideEnvelope',[lo.tolist(),hi.tolist()])
  else:ck(lo[0]>=-10.5-.002 and hi[0]<=11.5+.002,key+'/OuterInnerSideEnvelope',[lo.tolist(),hi.tolist()])
  ck(lo[2]>=-20-.002 and hi[2]<=21.3+.002,key+'/SharedFrontAndExposedRearEnvelope',[lo.tolist(),hi.tolist()])
  door=q['Doors']['Front'];hits=boxclip(scene,door['NoArtTrianglePrism']['Min'],door['NoArtTrianglePrism']['Max']);ck(not hits,key+'/Full5p6x6p2DoorPrism',hits[:8])
  dc=door['RoomLocalCenter'][0]
  route=[V(q['Position'])for q in cr['ActualVisitorRoute']]
  for off in(-1.5,0,1.5):
   # Source room alone; exact shared seam other room is later assembly.
   a=V([dc+off,.16,-19.2]);b=route[0]
   ok,why=scene.walk_clear(a,b);ck(ok,key+f'/DoorLane/{off}',why)
  for i in range(len(route)-1):
   ok,why=scene.walk_clear(route[i],route[i+1]);ck(ok,key+f'/VisitorEdge/{i+1}',why)
  for id,marker in cr['ActualTankMarkers'].items():
   target=V(marker['InteractRoomLocal']);ok,why=scene.walk_clear(target,target);ck(ok,key+'/TankMarkerEndpoint',why)
   witness=False
   for a in sorted(route,key=lambda p:np.linalg.norm(p-target)):
    ok,why=scene.walk_clear(a,target)
    if ok:witness=True;break
   ck(witness,key+'/TankMarkerLocalApproach',why)
   tx,ty,tz=cr['TankSource'][0]['Position'];w,h,depth=marker['CollisionSize'];margin=.10
   x0,x1=tx-w/2-margin,tx+w/2+margin;z0,z1=tz-depth/2-margin,tz+depth/2+margin
   need=max(q['RoofUndersideMinimumRecommended'],ty+h+.15)
   arr=[roof_hit(scene,float(x),float(z))for x in np.linspace(x0,x1,31)for z in np.linspace(z0,z1,25)]
   low=min((a[0]for a in arr if a),default=0);ck(all(a is not None and a[0]>=need-1e-4 for a in arr),key+'/ActualRoofFullTankFootprint',{'Required':need,'Minimum':low,'Missing':sum(a is None for a in arr),'First':[a for a in arr if not a or a[0]<need][:8]})
   # Exact full tank volume below actual permitted roof: no false invisible overlap.
   overlaps=boxclip(scene,[x0,.22,z0],[x1,need-1e-4,z1]);ck(not overlaps,key+'/NoArtThroughCanonicalTankEnvelope',overlaps[:8])
  for s in cr['DecorationSockets']:
   x,y,z=s['Position'];hit=disk_intersect(scene,x,z,1.15,.15,2.62)
   ck(not hit,key+'/ReservedDecorSocket/'+s['Id'],hit[:8])
  # Real horizontal interior wall seal at previously visible small gap,
  # direct evaluated BVH rays: no accidental light slit below window band.
  seal=[]
  for side in(-1,1):
   for z in np.linspace(-17,17,35):
    for y in(3.04,3.065,3.09):
     hits=[]
     for part in scene.parts:
      pos,normal,idx,dist=part['BVH'].ray_cast(Vector((side*9.5,y,float(z))),Vector((side,0,0)),2)
      if pos is not None:hits.append(pos.x)
     seal.append(bool(hits))
  ck(all(seal),key+'/ActualSideWallSealRays',{'Count':len(seal),'Missing':seal.count(False)})
  # True full floor seam and whole footprint support. Door jambs are not structural support rays.
  foot=[scene.floor(float(x),float(z))for x in np.linspace(-9.5,9.5,15)for z in np.linspace(-19,19,33)]
  ck(all(f and .04<=f['Y']<=.13 and f['UpNormal']>=.8 for f in foot),key+'/ContinuousFloorFooting',[f for f in foot if not f or not .04<=f['Y']<=.13 or f['UpNormal']<.8][:8])
 info={'NativeName':key,'SHA256':row['SHA256'],'ActualNativeYUpBounds':[lo.tolist(),hi.tolist()],'ActualTriangleCount':actual,'MaxRawMeshTriangles':max(per),'RawMeshes':len(per),'RawPrimitives':sum(len(m['primitives'])for m in d['meshes']),'ImportedLeafMeshes':len(parts),'DegenerateTriangles':deg,'ActualRoofMinY':None if locked else low,'RaysAtTankFootprint':0 if locked else len(arr),'SceneStats':scene.stats()}
 R['Rows'].append(info);print(key,'tri=',actual,'roof=',info['ActualRoofMinY'],'errors so far=',len(R['Errors']),flush=True)
# Across LOD critical structure bounds, not merely total.
for family in sorted(set(x['Key']for x in rows)):
 a,b=[x for x in R['Rows']if x['NativeName'] in(family,family+'_LOD1')]
 ck(np.max(abs(V(a['ActualNativeYUpBounds'])-V(b['ActualNativeYUpBounds'])))<.10,family+'/LODEnvelopeParity',[a['ActualNativeYUpBounds'],b['ActualNativeYUpBounds']])
R['Passed']=not R['Errors'];(ROOT/'reports/RIVER_DEEP_REIMPORT_FIT_PROOF.json').write_text(json.dumps(R,indent=2)+'\n');print('PASS'if R['Passed']else'FAIL',R['Checks'],len(R['Errors']),R['Errors'],flush=True)
if not R['Passed']:raise RuntimeError('Geometry QA findings')
