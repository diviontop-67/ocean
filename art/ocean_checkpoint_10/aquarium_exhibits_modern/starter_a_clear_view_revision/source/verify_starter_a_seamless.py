"""Independent fresh binary reimport, exact component vs assembled union,
actual transparent enclosure/private functional subset and wet/dry fit."""
from pathlib import Path
import bpy, json, hashlib, struct, numpy as np, math
from mathutils import Vector
from mathutils.bvhtree import BVHTree
from collections import Counter
ROOT=Path(__file__).resolve().parents[1]
SHA=lambda p:hashlib.sha256(p.read_bytes()).hexdigest()
manifest=json.loads((ROOT/'STARTERA_ARTIST_MANIFEST.json').read_text())
prefix=manifest['PiecePrefix']
wetlo=np.array([-3.6,-2.1,1.45]);wethi=np.array([3.6,2.1,5.45])
TOL=1e-6

def tri_box(ts,lo,hi):
 c=(lo+hi)/2;h=(hi-lo)/2;v=ts-c
 overlap=np.all((v.max(axis=1)>=-h-1e-7)&(v.min(axis=1)<=h+1e-7),axis=1)
 e=(v[:,1]-v[:,0],v[:,2]-v[:,1],v[:,0]-v[:,2])
 axes=[np.cross(e[0],e[1])]
 for a in e:
  for ax in np.eye(3):axes.append(np.cross(a,ax))
 for a in axes:
  p=np.einsum('nki,ni->nk',v,a);r=np.sum(np.abs(a)*h,axis=1)
  overlap&=(p.max(axis=1)>=-r-1e-7)&(p.min(axis=1)<=r+1e-7)
 return int(np.sum(overlap))

def key_tri(ts):
 # Quantized mesh geometry multiset, order/material-independent world coordinates.
 out=[]
 for t in np.rint(ts*100000).astype(np.int64):
  out.append(tuple(sorted(tuple(int(v)for v in p)for p in t)))
 return Counter(out)

def raw_meta(path):
 b=path.read_bytes();assert b[:4]==b'glTF' and struct.unpack_from('<I',b,4)[0]==2 and struct.unpack_from('<I',b,8)[0]==len(b)
 n=struct.unpack_from('<I',b,12)[0];g=json.loads(b[20:20+n])
 assert not any('uri'in x for x in g.get('buffers',[])) and not any('uri'in x for x in g.get('images',[]))
 rows={}
 for node in g.get('nodes',[]):
  if 'mesh'not in node:continue
  row=node.get('extras',{});pid=row.get('TT_ConstructionPieceId');assert pid and pid not in rows
  prim=g['meshes'][node['mesh']]['primitives'];count=0;mats=[]
  for pr in prim:
   assert pr.get('mode',4)==4;count+=g['accessors'][pr['indices']]['count']//3
   m=g['materials'][pr['material']];alpha=m.get('pbrMetallicRoughness',{}).get('baseColorFactor',[1,1,1,1])[3]
   mode=m.get('alphaMode','OPAQUE');assert mode!='MASK' or (abs(alpha)<1.e-8 and m.get('alphaCutoff',.5)>0)
   mats.append([m['name'],mode,round(alpha,7)])
  assert 0<count<20000
  if pid.startswith(prefix+'Glass:'):assert len(mats)==2 and sorted((round(m[2],3),m[1])for m in mats)==[(0.0,'MASK'),(.022,'BLEND')]
  elif pid==prefix+'WaterFill':assert len(mats)==2 and sorted(round(m[2],3)for m in mats)==[.048,.112]and all(m[1]=='BLEND'for m in mats)
  else:assert all(m[1]=='OPAQUE'and abs(m[2]-1)<1e-5 for m in mats)
  rows[pid]={'Triangles':count,'Materials':sorted(mats),'Object':node['name']}
 return rows

def import_raw(path,expected):
 assert SHA(path)==expected
 raw=raw_meta(path)
 bpy.ops.wm.read_factory_settings(use_empty=True);bpy.ops.import_scene.gltf(filepath=str(path));bpy.context.view_layer.update()
 observed={}
 for o in [q for q in bpy.context.scene.objects if q.type=='MESH']:
  pid=o.get('TT_ConstructionPieceId');assert pid in raw and pid not in observed,(path,o.name,pid)
  v=np.array([tuple(o.matrix_world@p.co)for p in o.data.vertices],dtype=np.float64);o.data.calc_loop_triangles();ts=v[np.array([tuple(t.vertices)for t in o.data.loop_triangles],dtype=np.int64)]
  assert v.shape[1]==3 and np.isfinite(v).all() and len(ts)==raw[pid]['Triangles']
  area=np.linalg.norm(np.cross(ts[:,1]-ts[:,0],ts[:,2]-ts[:,0]),axis=1);assert not np.any(area<1.e-10),(pid,'degenerate')
  r=float(np.sqrt(np.sum(v[:,:2]**2,axis=1)).max());lo=v.min(axis=0);hi=v.max(axis=0);assert r<=4.60015 and lo[2]>=-.02015 and hi[2]<=5.70015,(pid,r,lo,hi)
  n=tri_box(ts,wetlo,wethi);assert n==0,(pid,'wet-space actual triangle hit',n)
  if pid.startswith(prefix+'Support:'):assert hi[2]<=1.6102 or lo[2]>=5.2698,(pid,'opaque support across central viewing face',lo,hi)
  observed[pid]={'Triangles':len(ts),'Radius':r,'BoundsBlender':[lo.tolist(),hi.tolist()],'WetInteriorTriangleHits':n,'RawMaterial':raw[pid], 'Geometry':ts,'TriangleKey':key_tri(ts)}
 assert set(observed)==set(raw)
 return observed

def bvh(ts):
 vv=[tuple(v)for t in ts for v in t];ff=[(3*i,3*i+1,3*i+2)for i in range(len(ts))]
 return BVHTree.FromPolygons(vv,ff,all_triangles=True)

def ray_test(tree,from_,d,maxd):
 loc,n,idx,distance=tree.ray_cast(Vector(from_),Vector(d),maxd)
 assert loc is not None and distance>=-1e-6,(from_,d,maxd)
 return tuple(loc),distance

def min_segment_dist(p,a,b):
 A=np.array(a);B=np.array(b);P=np.array(p);D=B-A
 t=np.clip(np.dot(P-A,D)/max(1e-12,np.dot(D,D)),0,1)
 return float(np.linalg.norm(P-(A+t*D)))

path=ROOT.parents[1]/'aquarium_unified_plan'/'revised'/'reports'/'Unified_Aquarium_Audited_Loop_Candidate.json'
assert SHA(path)==manifest['ExactArchitectLayoutSHA256'];plan=json.load(path.open())
tank=plan['TankPlans']['TankStarterA'];assert tank['Center']==[-8.8,-12.8] and tank['Yaw']==-90 and tank['Diameter']==9.2
route=plan['Routes']['StarterA'];route_min=min(min_segment_dist(tank['Center'],a,b)for a,b in zip(route[:-1],route[1:]));avatar=plan['RouteClearance']['StarterA']['ConservativeAvatarRadius']
assert route_min>4.775+avatar
clearance_source=ROOT.parents[1]/'aquarium_planning'/'EXHIBIT_CURRENT_MESH_CLEARANCE.json'
clear_data=json.load(clearance_source.open());assert clear_data['ConservativeFailures'] in (0,[])
results={}

for lod in ('Near','LOD1'):
 rows=manifest[lod]['Pieces'];assert len(rows)==31
 all_individual={}
 for pid,row in rows.items():
  obj=import_raw(ROOT/row['File'],row['SHA256']);assert set(obj)=={pid};o=obj[pid]
  assert o['Triangles']==row['Triangles']
  all_individual[pid]=o
 assembled_row=manifest[lod]['AssembledProofOnly']
 assembled=import_raw(ROOT/assembled_row['File'],assembled_row['SHA256']);assert set(assembled)==set(rows)
 for pid,i in all_individual.items():
  a=assembled[pid]
  assert a['TriangleKey']==i['TriangleKey'] and a['RawMaterial']['Materials']==i['RawMaterial']['Materials'],(lod,pid,'derivative not equal to independent raw')
 # Private functional subset intentionally excludes all aesthetic finish, substrate,
 # identity plaque and lights; verify actual enclosure using ONLY 18 paid pieces.
 private=manifest['PrivateFunctionalWetRequiredPieceIds'];assert len(private)==18 and len(set(private))==18
 glass=np.concatenate([all_individual[p]['Geometry']for p in private if p.startswith(prefix+'Glass:')])
 tree=bvh(glass);directional=0;radial=0
 # Real closed continuous glass, all azimuths at 5 elevations including exact
 # shared seam angles and 4 cardinal viewpoints from usable box corners.
 radial_min=100;radial_max=0
 for y in (1.451,2.2,3.45,4.8,5.449):
  for i in range(128):
   t=2*math.pi*i/128;loc,dist=ray_test(tree,(0,0,y),(math.cos(t),math.sin(t),0),4.61)
   assert dist>=4.415 and dist<=4.55,(lod,dist)
   radial_min=min(radial_min,dist);radial_max=max(radial_max,dist);radial+=1
 physical_tree=bvh(np.concatenate([all_individual[p]['Geometry']for p in private if p!=prefix+'WaterFill']))
 water_tree=bvh(all_individual[prefix+'WaterFill']['Geometry']);private_wall_min=100.0;water_checks=0
 # The actual independent upper crown inner radius is 4.43, whose far
 # 32-segment conservative apothem is 4.43*cos(pi/32); horizontal rays
 # at y=5.449 can hit that legitimate crown before the glass. Retain the
 # stricter 4.415 threshold for the glass-only radial checks above.
 crown_apothem=4.43*math.cos(math.pi/(32 if lod=='LOD1' else 64))
 for x in (-3.599,0,3.599):
  for z in (-2.099,0,2.099):
   for y in (1.451,3.45,5.449):
    for d in ((1,0,0),(-1,0,0),(0,1,0),(0,-1,0),(0,0,1),(0,0,-1)):
     loc,dist=ray_test(water_tree if d[2]>0 else physical_tree,(x,z,y),d,12)
     water_loc,water_dist=ray_test(water_tree,(x,z,y),d,12);water_checks+=1
     if d[2]>0:assert 5.474<=water_loc[2]<=5.493
     elif d[2]<0:assert 1.150<=water_loc[2]<=1.152
     else:assert math.hypot(water_loc[0],water_loc[1])>=4.398
     if d[2]>0:assert 5.474<=loc[2]<=5.493,(lod,'water surface',loc)
     elif d[2]<0:assert 1.149<=loc[2]<=1.441,(lod,'bottom seal',loc)
     else:
      radius=math.hypot(loc[0],loc[1]);private_wall_min=min(private_wall_min,radius)
      assert radius>=crown_apothem-.002 and radius>math.hypot(3.6,2.1)+.20,(lod,'private wall',loc)
     directional+=1
 # Actual base floor contact even without decorative trim and no native collider claim.
 base=all_individual[prefix+'BasePlate'];floor=base['BoundsBlender'][0][2]+manifest['TankOriginPlotXYZ'][1]
 assert abs(floor-.10)<1e-5
 rad=max(r['Radius']for r in all_individual.values());residual=route_min-rad-avatar;assert residual>0.35
 results[lod]={'ActualIndividualGLBs':31,'AssembledGLBs':1,'ActualTriangles':sum(r['Triangles']for r in assembled.values()),
 'MaxActualLeafTriangles':max(r['Triangles']for r in assembled.values()),'WetInteriorTriangleHits':sum(r['WetInteriorTriangleHits']for r in assembled.values()),
 'PrivateOnlyComponentCount':len(private),'MinimumPrivateWallRadius':private_wall_min,'PrivateDirectionCrownApothem':crown_apothem,'ActualWaterVolumeEnclosureChecks':water_checks,'PrivateDirectionalEnclosureChecks':directional,'ActualGlassRadialChecks':radial,'GlassInnerRadiusObservedRange':[radial_min,radial_max],
 'MaxActualOuterRadius':rad,'TankPivotPlotXYZ':manifest['TankOriginPlotXYZ'],'ActualFloorContactPlotY':floor,'ActualDryRouteResidualAfterAvatarCircle':residual,
 'ActualPieceUnionMatchesAssembled':True,'EveryGlassPaneAlphaAndInvisibleCapVerified':True,'ExactNoOpaqueMiddleSupportClampBounds':True,
 'Rows':{p:{k:v for k,v in q.items() if k not in ('Geometry','TriangleKey')}for p,q in assembled.items()}}
 print('STARTERA INDEPENDENT',lod,results[lod]['ActualTriangles'],results[lod]['MaxActualLeafTriangles'],'wet',results[lod]['WetInteriorTriangleHits'],'rays',directional+radial,'route',residual,flush=True)
assert results['LOD1']['ActualTriangles']<results['Near']['ActualTriangles']
assert results['Near']['MaxActualLeafTriangles']<20000 and results['LOD1']['MaxActualLeafTriangles']<20000
proof={'SourceOnly':True,'RobloxNativeVerified':False,'VerifiedManifestSHA256':SHA(ROOT/'STARTERA_ARTIST_MANIFEST.json'),
 'ActualFreshGLBs':64,'ActualPieceIds':31,'ExactPlanSHA256':SHA(path),'ExistingWeightedFishPoseProofSHA256':SHA(clearance_source),
 'ExistingWeightedFishPoseProofScope':'Existing approved ordinary fish actual per-LOD deformation fit inside unchanged nominal wet prism; fresh tank triangles all avoid that exact certified prism.',
 'PrivateFunctionalReadinessMeaning':'Actual distinct fully enclosed translucent visual WaterFill volume clear of actual wet prism; private paid base/glass/support independently physically closed with all finish absent. No native physics asserted.',
 'Rows':results}
p=ROOT/'STARTERA_FRESH_REIMPORT_GEOMETRY_PROOF.json';p.write_text(json.dumps(proof,indent=2)+'\n')
print('FINAL VERIFIED',SHA(p),flush=True)
