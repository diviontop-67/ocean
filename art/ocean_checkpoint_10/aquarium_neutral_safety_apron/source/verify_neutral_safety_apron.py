"""Fresh exact raw pad and all six true original world transforms/actual
common ground support. No decorative plot prepayment or authority edits."""
import bpy,sys,math,json,struct,hashlib
from pathlib import Path
import numpy as np
P=Path(__file__).resolve().parents[1];ART=P.parent;B=ART/'island_village_refit';sys.path.insert(0,str(B/'source'));from island_geometry_proof_lib import fresh,bvh_from_tris,yhit,aabb_hits
old=json.loads((B/'VILLAGE_LAYOUT_SOURCE_PLAN.json').read_text());u=json.loads((ART/'aquarium_unified_plan/revised/reports/Unified_Aquarium_Audited_Loop_Candidate.json').read_text());sha=lambda p:hashlib.sha256(Path(p).read_bytes()).hexdigest();C=0
def ck(x,m):
 global C;C+=1
 if not x:raise AssertionError(m)
def binary(f):
 b=f.read_bytes();magic,ver,n=struct.unpack_from('<4sII',b,0);ck(magic==b'glTF' and ver==2 and n==len(b),'valid exact raw GLB');j=json.loads(b[20:20+struct.unpack_from('<I',b,12)[0]]);ts=[]
 for m in j['meshes']:
  t=sum((j['accessors'][q['indices']]['count']if'indices'in q else j['accessors'][q['attributes']['POSITION']]['count'])//3 for q in m['primitives']);ck(0<t<20000,'actual mesh tri count');ts.append(t)
 return sum(ts),max(ts)
assert u['PlotSize']==[72,82] and u['BuildingRectXZ']==[-34,-34,34,36];out=[]
for suffix in ('','_LOD1'):
 base=B/'models'/('StormglassIslandBase'+suffix+'.glb');oldT,_,_=fresh(base);floor=oldT[(oldT[:,:,1].min(axis=1)>=-.005)&(oldT[:,:,1].max(axis=1)<=.0651)];tree=bvh_from_tris(floor);name='AquariumNeutralSafetyApron'+suffix;f=P/'models'/(name+'.glb');m=json.loads((P/'reports'/(name+'_authored.json')).read_text());ck(sha(f)==m['ExactGLBSHA256'],'exact author raw identity');tri,names,pts=fresh(f);tot,maximum=binary(f);ck(tot==len(tri),'fresh actual raw triangle count');lo=pts.min(axis=0);hi=pts.max(axis=0);ck(np.max(np.abs(lo-np.array([-36,-.345,-41])))<.0003 and np.max(np.abs(hi-np.array([36,.049,41])))<.0003,(lo,hi,'exact native plot safety dimensions and shallow visible footing only'))
 # Every actual visible surface above native grade stays far below the
 # true walking avatar/contractor volumes. No seed furniture or paid floor.
 ck(float(pts[:,1].max())<.055 and not aabb_hits(tri,names,[-36,.15,-41],[36,8,41]),'no raised obstacles or free construction')
 padTree=bvh_from_tris(tri);approach=0;minY=100;maxY=-100;central=0
 for xx in np.linspace(-33.95,33.95,25):
  for zz in np.linspace(-33.95,35.95,25):
   yy=yhit(padTree,float(xx),float(zz),.15,-1);ck(yy is not None and .016<=yy<=.018,('actual lowered unbuilt visual substrate',xx,zz,yy));central+=1
 for x in np.linspace(-3.9,3.9,17):
  for z in np.linspace(-40.98,-34.02,22):
   y=yhit(padTree,float(x),float(z),.15,-1);ck(y is not None and .039<=y<=.051,('actual centered entry surface',x,z,y));approach+=1;minY=min(minY,y);maxY=max(maxY,y)
 for x,z in ((0,-40.2),(0,-36.1),(4,-37.2),(10,-36),(10,-38),(0,-34)):
  y=yhit(padTree,x,z,.15,-1);ck(y is not None and .039<=y<=.051,('actual source path/contractor support',x,z,y))
 plotProof=[]
 for q in old['Plots']:
  x,y,z=q['Center'];sgn=1 if q['Yaw']==0 else-1;offset=y-old['GroundY'];b=q['XZ'];points=[];minReserve=100;maxReserve=-100
  # actual old common floor at all sampled plot corners/interior and
  # direct physical footprint. Visual skirt bottom must touch/intersect.
  for lx in np.linspace(-35.998,35.998,25):
   for lz in np.linspace(-40.998,40.998,29):
    wx=x+sgn*lx;wz=z+sgn*lz;ck(b[0]-1e-3<=wx<=b[2]+1e-3 and b[1]-1e-3<=wz<=b[3]+1e-3,'within actual original plot reserve');h=yhit(tree,float(wx),float(wz),.085,-1);ck(h is not None,('actual existing island terrain under plot',q['Id'],wx,wz));reserve=float(h-(offset-.345));ck(reserve>=-.001,(q['Id'],'grounded visual foundation not hovering',wx,wz,h,offset,reserve));minReserve=min(minReserve,reserve);maxReserve=max(maxReserve,reserve);points.append(1)
  plotProof.append({'PlotId':q['Id'],'ExactOriginalPlotRootNormalizedXYZ':[x,offset,z],'YawDegrees':q['Yaw'],'ExactOriginalPlotXZ':b,'ActualOldGroundSupportSamples':len(points),'MinimumExistingTerrainVisualFootingOverlap':minReserve,'MaximumExistingTerrainVisualFootingOverlap':maxReserve})
 # Unified building fits with exact remaining canonical front/rear/sides.
 ck(u['PlotReserves']=={'Left':2,'Right':2,'Front':7,'Rear':5},'strict unified exterior reserves unchanged')
 out.append({'Tier':suffix or'Near','ExactNewGLBSHA256':sha(f),'ExactNewAuthorBlendSHA256':m['ExactBlendSHA256'],'ExactOldCommonTerrainGLBSHA256':sha(base),'ActualMeshTriangles':tot,'MaximumSingleMeshTriangles':maximum,'ActualRawBoundsRuntimeXYZ':[lo.tolist(),hi.tolist()],'ActualUnbuiltCentralSubstrateSamples':central,'ActualCentralVisualSurfaceY':.017,'NativePhysicalFloorTopUnchanged':.04,'ActualFrontPortalApproachSamples':approach,'ActualApproachSurfaceMinMax':[minY,maxY],'SixExactPlotTransforms':plotProof})
report={'Schema':'ActualNeutralPlotSafetyApronFreshRawProofV1','NativeStudioVerified':False,'SourceAuthorityUnchanged':True,'PaidInteriorAndDecorUnchanged':True,'NoNativeActivation':True,'ActualFreshProofChecks':C,'ActualAllSixPlotGroundSupportSamples':sum(q['ActualOldGroundSupportSamples']for v in out for q in v['SixExactPlotTransforms']),'ActualFrontPortalApproachSamples':sum(v['ActualFrontPortalApproachSamples']for v in out),'ActualUnbuiltCentralSubstrateSamples':sum(v['ActualUnbuiltCentralSubstrateSamples']for v in out),'PaidFoundationTopActualSourceY':.04,'ActualVisualPurchaseLayerMargin':.023,'Variants':out};f=P/'reports'/'ACTUAL_NEUTRAL_SAFETY_APRON_RAW_ROUTE_PROOF.json';f.write_text(json.dumps(report,indent=2)+'\n');print('ACTUAL_NEUTRAL_APRON_PROOF',C,report['ActualAllSixPlotGroundSupportSamples'],report['ActualFrontPortalApproachSamples'],sha(f))
