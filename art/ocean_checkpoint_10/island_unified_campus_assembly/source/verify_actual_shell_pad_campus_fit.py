"""Exact actual neutral pad + confirmed WIP unified purchased-shell raw
mesh exterior fit at all six current original plots. No paid floor/body
construction grant, no native avatar movement/activation claim."""
import bpy,sys,math,json,hashlib,struct,itertools
from pathlib import Path
import numpy as np
P=Path(__file__).resolve().parents[1];ART=P.parent;B=ART/'island_village_refit';sys.path.insert(0,str(B/'source'));from island_geometry_proof_lib import fresh,route_hits,bvh_from_tris,yhit
A=sys.argv[sys.argv.index('--')+1:];shell=Path(A[0]);expected=A[1];sha=lambda p:hashlib.sha256(Path(p).read_bytes()).hexdigest();ck=lambda x,m: None if x else (_ for _ in ()).throw(AssertionError(m));assert sha(shell)==expected
pad=ART/'aquarium_neutral_safety_apron/models/AquariumNeutralSafetyApron.glb';native=(ART/'aquarium_neutral_safety_apron/reports/ACTUAL_NEUTRAL_SAFETY_APRON_RAW_ROUTE_PROOF.json');padTri,padNames,padPts=fresh(pad);tri,names,pts=fresh(shell);lo=pts.min(axis=0);hi=pts.max(axis=0);assert sha(pad)==json.loads(native.read_text())['Variants'][0]['ExactNewGLBSHA256'];assert lo[0]>=-34.03 and hi[0]<=34.03 and lo[2]>=-34.03 and hi[2]<=36.03,(lo,hi);assert padPts[:,1].max()<=.055
r=shell.read_bytes();j=json.loads(r[20:20+struct.unpack_from('<I',r,12)[0]]);counts=[]
for m in j['meshes']:
 counts.append(sum((j['accessors'][q['indices']]['count']if'indices'in q else j['accessors'][q['attributes']['POSITION']]['count'])//3 for q in m['primitives']))
assert sum(counts)==len(tri)and max(counts)<20000
actual=np.concatenate((padTri,tri));allnames=padNames+names
# Whole actual front route, actual exterior contractor standing approach.
# Horizontal path through opening using conservative real 0.9-stud body
# sweep and existing source 6.2 height, not fake movement/teleport.
localPaths=[('ActualExteriorToEntry',[0,.18,-40.20],[0,.18,-34.02]),('ActualEntryThroughOpenPortal',[0,.18,-34.02],[0,.18,-31.45]),('ActualParcelApproachToContractor',[0,.18,-38.1],[4,.18,-37.2]),('ActualContractorApproach',[4,.18,-37.2],[10,.18,-38])]
for tag,a,b in localPaths:
 h=route_hits(actual,allnames,a,b);assert not h,(tag,h[:18])
# Actual measured open shell floor-to-wall seating: pad has no raised
# geometry beyond its visual ground top. Any intersections confined to
# actual shallow footing area by construction, never raised decor.
padTree=bvh_from_tris(padTri);shellTree=bvh_from_tris(tri);pairs=padTree.overlap(shellTree);assert all(float(padTri[i,:,1].max())<.055 for i,j in pairs)
old=json.loads((B/'VILLAGE_LAYOUT_SOURCE_PLAN.json').read_text());p=[];regions=[]
def transform(a,slot):
 q=a.copy();sg=1 if slot['Yaw']==0 else-1;q[...,0]=slot['Center'][0]+sg*a[...,0];q[...,2]=slot['Center'][2]+sg*a[...,2];q[...,1]=slot['Center'][1]-old['GroundY']+a[...,1];return q
for slot in old['Plots']:
 q=transform(pts,slot);sl=q.min(axis=0);sh=q.max(axis=0);b=slot['XZ'];assert sl[0]>=b[0]-1e-6 and sh[0]<=b[2]+1e-6 and sl[2]>=b[1]-1e-6 and sh[2]<=b[3]+1e-6;pp=transform(padPts,slot);assert abs(pp[:,0].min()-b[0])<.002 and abs(pp[:,0].max()-b[2])<.002 and abs(pp[:,2].min()-b[1])<.002 and abs(pp[:,2].max()-b[3])<.002
 regions.append((slot['Id'],sl,sh));wActual=transform(actual,slot);checks=0
 for tag,a,c in localPaths:
  pa,pb=transform(np.array([a,c]),slot);h=route_hits(wActual,allnames,pa,pb);assert not h,(slot['Id'],tag,h[:18]);checks+=1
 p.append({'PlotId':slot['Id'],'CanonicalOriginalPlotCenter':slot['Center'],'Yaw':slot['Yaw'],'ActualShellWorldBoundsNormalized':[sl.tolist(),sh.tolist()],'OriginalPlotReserveXZ':b,'ActualTrueLocalRoutesInWorldFrame':checks,'NativeSourcePlotStepAboveCommonGrade':slot['Center'][1]-old['GroundY']+.04})
gap=100;nearest=None
for (i,a,b),(j,c,d)in itertools.combinations(regions,2):
 dx=max(c[0]-b[0],a[0]-d[0],0);dz=max(c[2]-b[2],a[2]-d[2],0);v=math.hypot(dx,dz);assert v>0,(i,j,'shell overlap');
 if v<gap:gap=v;nearest=(i,j)
out={'Schema':'ExactSelectedUnifiedExteriorCampusFitProofV1','SourceOnlyNotNativeActivation':True,'ActualShellRawSHA256':sha(shell),'ActualNeutralPadRawSHA256':sha(pad),'ExactNeutralPadSourceProofSHA256':sha(native),'ActualShellTriangleCount':len(tri),'ActualLargestIndividualShellMeshTriangles':max(counts),'ActualShellLocalRuntimeBounds':[lo.tolist(),hi.tolist()],'ActualPadMaxVisualY':float(padPts[:,1].max()),'ExpectedPhysicalSeatingPairCountAtGroundOnly':len(pairs),'ActualLocalOpenPortalAndExteriorContractorSweeps':len(localPaths),'ActualAllSixTransformedSweeps':sum(x['ActualTrueLocalRoutesInWorldFrame']for x in p),'AllSixCanonicalPlotFits':p,'MinimumActualInterbuildingHorizontalReserve':gap,'NearestPair':nearest,'NativeStudioOrAvatarMovementVerified':False,'NoNativeOrGameplayAuthorityChange':True,'NoPaidFloorTankFixtureInvented':True};r=P/'reports'/('ACTUAL_SELECTED_SHELL_NEUTRAL_PAD_FIT_'+expected[:10]+'.json');r.write_text(json.dumps(out,indent=2)+'\n');print('ACTUAL_CURRENT_WIP_CAMPUS_FIT',len(tri),max(counts),len(pairs),len(localPaths),out['ActualAllSixTransformedSweeps'],gap,sha(r),flush=True)
