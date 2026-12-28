"""Read-only actual raw GLB decoder audit of final expanded Apex; no Blender export,
no authored geometry change, no native or occupancy activation."""
from pathlib import Path
from collections import Counter
import numpy as np
import hashlib,json,math,struct
P=Path(__file__).absolute().parent; A=P.parents[1]; R=A/'aquarium_exhibits_modern'
root=R/'apex_semicircular_expansion'; base=root/'models/TankApexA'
prior=R/'late_gallery_clear_view_revision/models/TankApexA'
M=base/'TankApexA_ARTIST_MANIFEST.json'; Q=base/'TankApexA_FRESH_REIMPORT_GEOMETRY_PROOF.json'
plan=A/'aquarium_unified_plan/revised/reports/Unified_Aquarium_Audited_Loop_Candidate.json'
kit=plan.parent/'Unified_Aquarium_Granular_Purchase_Kit_Proposal.json'
sha=lambda p:hashlib.sha256(Path(p).read_bytes()).hexdigest(); checks=0
def ck(v,msg):
 global checks
 checks+=1
 if not v:raise AssertionError(msg)
# Use exact independent raw accessor/matrix reader previously certified by Rudder;
# load ONLY function definitions, not the historical ten-model main or its outputs.
src=A/'aquarium_independent_view_fit/verify_exact_clear_glazing_raw.py'
scope={'__file__':str(src)}
exec(src.read_text().split('fs=[R/')[0],scope)
parse=scope['parse']
m=json.loads(M.read_text()); q=json.loads(Q.read_text()); k=json.loads(kit.read_text())
old=json.loads((prior/'TankApexA_ARTIST_MANIFEST.json').read_text())
ck(sha(M)==q['ManifestSHA256'] and sha(Q)=='3f38597841b1f41f1a5e41e5602039266cbca692b4888188708112a3864a8e2c','exact final raw report')
ck(sha(plan)==m['ExactPlanSHA256'] and sha(kit)==m['ExactGranularKitSHA256'],'identical source plan and kit')
ck(m['IndependentPieceIds']==k['TankAllPlannedPieceIds']['TankApexA']==old['IndependentPieceIds'],'all unchanged79 ids')
ck(m['PrivateFunctionalWetRequiredPieceIds']==k['TankCommissionRequiredPieceIds']['TankApexA']==old['PrivateFunctionalWetRequiredPieceIds'],'same actual private closure43')
ck(m['TankOriginPlotXYZ']==[0,.12,13] and m['TankOriginPlotXYZ']==old['TankOriginPlotXYZ'] and m['TankYaw']==old['TankYaw']==0,'stable transform')
ck(m['ProposedExpandedWetMarkerPlotXYZ']==[0,13.17,13] and m['ProposedExpandedWetSize']==[20,11,28.8],'proposed marker explicit only')
ck(m['NoLiveActivation'] and m['ExpandedMarkerSourceOnlyUnapprovedRuntime'] and m['PriorCanonicalWetUnchanged'],'no native changes')
def sat_hits(t,lo,hi):
 lo=np.asarray(lo);hi=np.asarray(hi);half=(hi-lo)/2;v=t-(lo+hi)/2
 alive=((v.min(1)<=half+1e-7)&(v.max(1)>=-half-1e-7)).all(1)
 edges=np.roll(v,-1,axis=1)-v
 for axis in [np.cross(edges[:,0],edges[:,1])]+[np.cross(edges[:,j],axis)for j in range(3)for axis in np.eye(3)]:
  proj=np.einsum('nij,nj->ni',v,axis);reach=np.abs(axis)@half
  alive&=(proj.min(1)<=reach+1e-7)&(proj.max(1)>=-reach-1e-7)
 return int(alive.sum())
def parse_meta(path):
 b=path.read_bytes();h=json.loads(b[20:20+struct.unpack_from('<I',b,12)[0]])
 ck(not any('uri'in z for z in h.get('buffers',[])+h.get('images',[])),('no external dependency',str(path)))
 names={n['name']:n.get('extras',{}).get('TT_ConstructionPieceId') for n in h['nodes'] if 'mesh'in n}
 ck(len(names)==len(set(names.values())) and all(x in m['IndependentPieceIds'] for x in names.values()),('exact ID per mesh',str(path)))
 out={}
 for t,name,mode,alpha,cutoff,node in parse(path):
  # Native GLB +Y vertical, convert to Blender authored +Z vertical.
  t=t[:,:,[0,2,1]].copy();t[:,:,1]*=-1
  ck(np.isfinite(t).all() and np.min(np.linalg.norm(np.cross(t[:,1]-t[:,0],t[:,2]-t[:,0]),axis=1))>1e-10,('nondegenerate exact raw triangles',str(path)))
  pid=names[node];out.setdefault(pid,[]).append((t,name,mode,round(alpha,6),cutoff))
 return out
def fingerprint(rows):
 d=Counter()
 for t,n,mode,a,cutoff in rows:
  for z in np.rint(t*1e5).astype(int):d[(n,mode,a,round(cutoff,6),tuple(sorted(map(tuple,z))))]+=1
 return d
def distances(t,origin,d):
 o,d=np.array(origin,float),np.array(d,float);e1=t[:,1]-t[:,0];e2=t[:,2]-t[:,0]
 p=np.cross(d,e2);det=np.einsum('ij,ij->i',e1,p);valid=np.abs(det)>1e-12;inv=np.divide(1,det,out=np.zeros_like(det),where=valid)
 v=o-t[:,0];u=np.einsum('ij,ij->i',v,p)*inv;qq=np.cross(v,e1);w=qq@d*inv;r=np.einsum('ij,ij->i',e2,qq)*inv
 return r[valid&(u>=-1e-8)&(w>=-1e-8)&(u+w<=1+1e-8)&(r>1e-6)]
def inside(t,p):
 # Independent oblique crossing parity, de-duplicate exact shared edges.
 d=np.array([.712313,.38771,.58411]); v=np.sort(distances(t,p,d))
 return (len(v)>0) and (1+int((np.diff(v)>1e-5).sum()))%2==1
def opaque(mode,a):return mode=='OPAQUE' or (mode=='MASK' and a>=.49) or (mode=='BLEND' and a>=.7)
oldwet=(m['WetBoundsBlenderLo'],m['WetBoundsBlenderHi']);newwet=(m['PhysicalExpandedWetBoundsBlenderLo'],m['PhysicalExpandedWetBoundsBlenderHi'])
boxes={'OldWet':oldwet,'NewUpperWet':newwet,'NegativeSideWet':([-9.45,-13.7,1.6],[-5.45,13.7,18.55]),'PositiveSideWet':([5.45,-13.7,1.6],[9.45,13.7,18.55]),'OriginalDryPortal':([-2.8,-16.0001,.010],[2.8,16.0001,6.4]),'ExpandedDryLane':([-4.4,-16.0001,.04],[4.4,16.0001,4.0]),'ExistingDryVisitorSweeps':([-2.4,-18.9,.039],[2.4,19.9,3.74])}
rows=[]
for tier in ('Near','LOD1'):
 ind=m[tier]['Pieces'];a=m[tier]['AssembledProofOnly'];ap=root/a['File']
 ck(set(ind)==set(m['IndependentPieceIds'])and len(ind)==79,('all79',tier))
 ck(sha(ap)==a['SHA256'] and ap.stat().st_size==a['Bytes'],('actual assembled proof bytes',tier))
 assembled=parse_meta(ap);ck(set(assembled)==set(ind),('same79 in actual assembly',tier));total=0
 for pid,r in ind.items():
  f=root/r['File'];ck(sha(f)==r['SHA256'] and f.stat().st_size==r['Bytes'],('exact individual raw bytes',tier,pid));p=parse_meta(f);ck(set(p)=={pid},('individual only contains purchased piece',tier,pid));p=p[pid]
  ck(fingerprint(p)==fingerprint(assembled[pid]),('exact assembly raw triangle/material union',tier,pid))
  tri=np.concatenate([i[0]for i in p]);n=len(tri);total+=n;ck(n==r['Triangles'] and 0<n<20000,('actual bound under20k',tier,pid));sf=pid.split(':',2)[2]
  mats=sorted((mode,alpha)for _,_,mode,alpha,_ in p)
  if sf.startswith(('LowerReservoirGlass:','UpperReservoirGlass:','DryArchGlass:')):ck(mats==[('BLEND',.022),('MASK',0)],('same glass alpha no opaque primitive',tier,pid))
  elif sf=='ElevatedClearWetDeck':ck(mats==[('BLEND',.025),('MASK',0)],('transparent perimeter deck',tier))
  elif sf=='WaterFill':ck(mats==[('BLEND',.048),('BLEND',.112)],('actual water body and top',tier))
  else:ck(all(opaque(mode,alpha)for mode,alpha in mats),('actual intended opaque structure',tier,pid))
  for tag,(lo,hi) in boxes.items():ck(sat_hits(tri,lo,hi)==0,('physical actual triangle/box clearance',tier,pid,tag))
 water=np.concatenate([i[0]for i in assembled['Exhibit:TankApexA:WaterFill']])
 # Exact raw geometry point-in-water independently from Blender: grid points
 # span original/expanded connected upper and both side reservoirs.
 wetpoints=0
 for lo,hi in (newwet,boxes['NegativeSideWet'],boxes['PositiveSideWet']):
  for x in np.linspace(lo[0]+.015,hi[0]-.015,6):
   for y in np.linspace(lo[1]+.015,hi[1]-.015,7):
    for z in np.linspace(lo[2]+.015,hi[2]-.015,5):
     ck(inside(water,(x,y,z)),('water contains point',tier,x,y,z));wetpoints+=1
 drypoints=0
 for x in np.linspace(-4.38,4.38,11):
  for y in np.linspace(-15.97,15.97,9):
   for z in (.085,.83,2.13,3.97):
    ck(not inside(water,(x,y,z)),('actual dry visitor',tier,x,y,z));drypoints+=1
 glass=np.concatenate([t for pid,p in assembled.items()if ':DryArchGlass:' in pid for t,_,md,a,_ in p if md=='BLEND'])
 danger=np.concatenate([t for p in assembled.values()for t,_,md,a,_ in p if opaque(md,a)])
 minroof=math.inf;minwide=math.inf;viewcount=0;endframes=Counter()
 for y in np.linspace(-15.91,15.91,11):
  for x in np.linspace(-2.8,2.8,9):
   z=min(distances(glass,(x,y,6.4),(0,0,1)));minroof=min(minroof,float(z));ck(z>.015,('actual original dry roof reserve',tier,x,y,z))
  for x in np.linspace(-4.4,4.4,13):
   z=min(distances(glass,(x,y,4),(0,0,1)));minwide=min(minwide,float(z));ck(z>.4,('actual wider dry reserve',tier,x,y,z))
  for x in np.linspace(-4.25,4.25,11):
   o=(x,y,3.67);g=distances(glass,o,(0,0,1));v=distances(danger,o,(0,0,1))
   bad=[pid for pid,parts in assembled.items() for t,_,md,a,_ in parts if opaque(md,a) and (distances(t,o,(0,0,1))<13.1-o[2]).any()]
   if bad:endframes.update(bad)
   ck(len(g)>0 and g.min()<13.1-o[2],('real glass view',tier,x,y))
   ck(not bad or (abs(y)>15.5 and set(bad)=={'Exhibit:TankApexA:ArchFrame:'+('01' if y<0 else '05')}),('opaque structural middle obstruction',tier,x,y,bad));viewcount+=int(not bad)
 shell=A/'aquarium_unified_shell_entrance_final/reports'/f'UNIFIED_SHELL_{tier}_ACTUAL_MODEL_LEDGER.json'
 fixture=A/'aquarium_unified_interior/reports/UNIFIED_INTERIOR_FIXTURES_BINDING_CANDIDATE.json'
 sh=json.loads(shell.read_text());fi=json.loads(fixture.read_text())
 ck(sha(shell)==q['Rows'][tier]['ExactActualShellModelLedgerSHA256'] and sha(fixture)==q['Rows'][tier]['ExactActualFixtureBindingSHA256'],'exact independent roof/fixture source')
 overhead=[r['ActualPlotBoundsXYZ'][0][1]for r in sh['Rows'].values() if 'ApexHall'in r['RoomIds'] and r['Category']in ('RoofCladdingSection','OverheadFrameSection')]
 lights=[]
 for r in fi['Pieces']:
  if r.get('RoomId')=='ApexHall' and r['Category']=='IndividualCeilingLight':
   key=r['NearAssetKey'if tier=='Near'else'LOD1AssetKey'];b=fi['RawMeshes'][key]
   ck(sha(fixture.parents[1]/b['RelativeFile'])==b['SHA256'],'actual six roof fixture raw bytes')
   lights.append(r['PlacementPlotLocalXYZ'][1]+b['BoundsRobloxXYZ'][0][1]*r['Scale'])
 tanktop=max(t[:,:,2].max()for p in assembled.values() for t,_,_,_,_ in p)+m['TankOriginPlotXYZ'][1]
 ck(len(overhead)==12 and len(lights)==6 and min(overhead)-tanktop>.95 and min(lights)-tanktop>1.5,'actual upper room independent clearance')
 ck(viewcount==99 and sum(endframes.values())==22,'all middle unobstructed, only end perimeter')
 rows.append({'Tier':tier,'ActualTankPlotTop':float(tanktop),'ActualRoomRoofReserve':float(min(overhead)-tanktop),'ActualFixtureReserve':float(min(lights)-tanktop),'ActualOpaqueEndPerimeterRayCounts':dict(endframes),'ActualPaidModels':len(ind),'ActualTriangles':total,'MinimumOriginalDryRoofReserve':minroof,'MinimumExpanded4HighDryRoofReserve':minwide,'ExactOpaqueFreeDryToWetViewRays':viewcount,'ActualInsideWetWitnesses':wetpoints,'ActualOutsideDryWitnesses':drypoints,'ExactSATClearanceBoxes':list(boxes)})
print(rows)
out={'ManifestSHA256':sha(M),'GeometryProofSHA256':sha(Q),'ContinuousWeightedMiremawFitSHA256':sha(P/'APEX_FINAL_OLD_AND_EXPANDED_MIREMAW_CONTINUOUS_FIT.json'),'IndependentRawAccessorSourceSHA256':sha(src),'ActualIndependentAssertions':checks+scope['counts'],'Rows':rows,'SourceOnly':True,'NativeStudioVerified':False,'NoLiveStateChange':True}
(P/'APEX_FINAL_RAW_79_IDS_WATER_ARCH_VIEW_AUDIT.json').write_text(json.dumps(out,indent=2)+'\n')
print('PASS',out['ActualIndependentAssertions'])
