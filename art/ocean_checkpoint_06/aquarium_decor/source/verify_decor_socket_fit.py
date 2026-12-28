"""Exact measured all-vertex radial bounds versus actual source route/solid
clearance over all prior 36 state x6 plot fixtures. All four rotations
preserved analytically (radial bound is rigid-yaw invariant)."""
from pathlib import Path
import json,math,hashlib
ROOT=Path(__file__).resolve().parents[1]
sha=lambda p:hashlib.sha256(p.read_bytes()).hexdigest()
g=json.loads((ROOT/'ACTUAL_DECOR_REIMPORT_GEOMETRY.json').read_text())
s=json.loads((ROOT/'ACTUAL_DECOR_SOCKET_SOURCE_PROOF.json').read_text())
assert len(g['Rows'])==8 and s['ActualStates']==36 and len(s['Plots'])==6
rmax=max(q['Radius']for q in g['Rows']); assert rmax<1.0
cases=[];n=0
for row in g['Rows']:
 key=row['Key'];r=row['Radius'];bounds=row['BoundsBlender']
 assert row['ZeroDegenerateTriangles'] and row['MaxLeafTriangles']<20000
 # Socket marker room Y=.12, canonical floor top actual .10.
 assert abs(bounds[0][2]+.12-.10)<.004
 for socket,route in s['DecorProposedMin'].items():
  nat=s['DecorNativeProposed'][socket]['Distance'];natold=s['DecorNativeCurrent'][socket]['Distance']
  old=s['DecorOriginalMin'][socket]['Distance'];new=route['Distance']
  # Actual source proof aggregated exact minima over all states and plots.
  # Every actual transformed vertex/triangle lies in measured radial disk,
  # which remains same for any rigid 0/90/180/270 or mirrored plot yaw.
  for rotation in [0,90,180,270]:
   for plot in sorted(s['Plots']):
    n+=1
    cases.append({'Key':key,'SocketId':socket,'PlotId':plot,'Rotation':rotation,'VertexRadius':r,'NativeSolidGap':nat-r,'CurrentNativeSolidGap':natold-r,'VisitorGapCurrent':old-r-.9,'VisitorGapProposed':new-r-.9,'CurrentSafe':natold-r>0 and old-r-.9>0,'ProposedSafe':nat-r>0 and new-r-.9>0})
assert n==4608
assert all(c['ProposedSafe']for c in cases)
bad=[c for c in cases if not c['CurrentSafe']]
assert {c['SocketId']for c in bad}=={'Decor_ReefWing_04','Decor_BrineGallery_03'}
assert len(bad)==384
pair=s['DecorMinProposedPairCenterDistance']-2*rmax
assert pair>1
summary={'Status':'Source-only geometry and actual source-native-shaped layout proof, corrected two same-ID sockets only proposed not activated. Existing 22 safe; two known source conflicts require exact same-ID relocation before visual admission. No runtime change or native verification.','SourceOnly':True,'NativeVerified':False,'ReimportProofSHA256':sha(ROOT/'ACTUAL_DECOR_REIMPORT_GEOMETRY.json'),'ActualSourceSocketProofSHA256':sha(ROOT/'ACTUAL_DECOR_SOCKET_SOURCE_PROOF.json'),'SourceChecks':s['Checks'],'SourceStates':s['ActualStates'],'ActualRoutes':s['RouteCount'],'ContinuousSourceSegments':s['SegmentCount'],'RadialYawInvariantCases':n,'CurrentSafeCases':n-len(bad),'CurrentKnownConflictCases':len(bad),'ProposedSafeCases':n,'MinNativeSolidGap':min(c['NativeSolidGap']for c in cases),'MinProposedVisitorGap':min(c['VisitorGapProposed']for c in cases),'MinPairGap':pair,'ActualRoomFloorY':.10,'ActualSocketY':.12,'Cases':cases}
(ROOT/'ACTUAL_DECOR_FULL_SOCKET_FIT.json').write_text(json.dumps(summary,indent=2)+'\n')
for k,v in summary.items():
 if k!='Cases':print(k,v)
