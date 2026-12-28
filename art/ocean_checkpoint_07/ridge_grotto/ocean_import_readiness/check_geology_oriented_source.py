"""Independent exact prospective ridge/grotto source proof.
Actual Stage1 quantized terrain vertices tested with convex-vs-OBB SAT
(broad AABB only to load candidate shapes). No new runtime or native colliders."""
from pathlib import Path
import json,hashlib,math,numpy as np
from scipy.spatial import ConvexHull
ROOT=Path(__file__).resolve().parents[1];S=ROOT/'ocean_art_work/terrain/source';O=ROOT/'ocean_import_readiness'
def read(p):return json.load(open(p))
def sha(p):return hashlib.sha256(p.read_bytes()).hexdigest()
geom=read(O/'SeaStackSeamountCandidateGeometry.json');canon=read(O/'SeaStackSeamountActualCanonicalAndConvexProbe.json');plan=read(S/'terrain_plan.json');prior=read(O/'FinalFoliageCompositionActualGeometryProbe.json');maj=read(S/'majestic_layout_proposal.json');sun=read(S/'sunlit_majestic_preview_proposal.json')
assert geom['ExactCurrentArtManifestSHA256']=='8694923f5b2728a07571c6ebb2dd1651e043cdab86d565c556a6f18a16b21cd5'
R={'SourceOnly':True,'NativeVerified':False,'ActiveCollision':False,'ExactGeometryProbeSHA256':sha(O/'SeaStackSeamountCandidateGeometry.json'),'ExactCanonicalProbeSHA256':sha(O/'SeaStackSeamountActualCanonicalAndConvexProbe.json'),'ExactPriorArtProbeSHA256':sha(O/'FinalFoliageCompositionActualGeometryProbe.json'),'CurrentOtherMajesticProposalSHA256':sha(S/'majestic_layout_proposal.json'),'LatestSunlitProposalSHA256':sha(S/'sunlit_majestic_preview_proposal.json'),'Checks':0,'Findings':[],'Candidates':[],'CurrentLiveSourceUnchanged':True}
def ck(ok,label,detail=None):
 R['Checks']+=1
 if not ok:R['Findings'].append({'Id':label,'Detail':detail})
def sat_box(points,lo,hi,pad=.012):
 # Actual convex hull faces, full set hull edge cross axes with box axes.
 points=np.array(points,float);h=ConvexHull(points)
 axes=[*np.eye(3),*h.equations[:,:3]]
 edges=set()
 for f in h.simplices:
  for a,b in zip(f,[f[1],f[2],f[0]]):edges.add(tuple(sorted([int(a),int(b)])))
 for a,b in edges:
  e=points[b]-points[a]
  for q in np.eye(3):
   ax=np.cross(e,q)
   if np.linalg.norm(ax)>1e-8:axes.append(ax)
 axes=np.asarray(axes,float);axes/=np.maximum(np.linalg.norm(axes,axis=1,keepdims=True),1e-10)
 pv=points@axes.T;mid=(lo+hi)/2;half=(hi-lo)/2+pad;center=mid@axes.T;ext=np.abs(axes)@half
 gaps=np.maximum(pv.min(0)-(center+ext),(center-ext)-pv.max(0));return float(gaps.max()),int(len(axes))
def box_vertices(a,b):return np.array([[x,y,z]for x in[a[0],b[0]]for y in[a[1],b[1]]for z in[a[2],b[2]]],float)
def segbox(a,b,lo,hi):
 t0,t1=0.,1.;d=b-a
 for i in range(len(a)):
  if abs(d[i])<1e-12:
   if a[i]<lo[i]or a[i]>hi[i]:return False
  else:
   x,y=(lo[i]-a[i])/d[i],(hi[i]-a[i])/d[i];t0=max(t0,min(x,y));t1=min(t1,max(x,y))
   if t0>t1:return False
 return True
def pdist(p,a,b):
 d=b-a;t=np.clip(np.dot(p-a,d)/max(1e-10,np.dot(d,d)),0,1);return np.linalg.norm(p-(a+t*d))
def pbox(p,lo,hi):return np.linalg.norm(p-np.clip(p,lo,hi))
def segrectdist(a,b,lo,hi):
 if segbox(a,b,lo,hi):return 0.
 corners=np.array([[lo[0],lo[1]],[lo[0],hi[1]],[hi[0],hi[1]],[hi[0],lo[1]]])
 return min(pbox(a,lo,hi),pbox(b,lo,hi),*(pdist(c,a,b)for c in corners))
canonical_by={r['Id']:r for r in canon['Candidates']}
omissions={x['Id']for x in maj['ReplacedPriorOptionalArt']if x.get('Zone')!='SunlitShelf'}|{x['Id']for x in sun['ReplacedPriorOptionalArt']}
new_majestic=[p for p in maj['NewMajesticPlacements']if p['Zone']!='SunlitShelf']+sun['NewMajesticPlacements']
for q in geom['Candidates']:
 id=q['Id'];pos=np.array(q['Position']);lo,hi=np.array(q['LocalBounds']);ang=math.radians(q['YawDeg'])
 rot=np.array([[math.cos(ang),0,math.sin(ang)],[0,1,0],[-math.sin(ang),0,math.cos(ang)]])
 to_local=lambda w:(np.asarray(w,float)-pos)@rot
 L,H=lo[[0,2]],hi[[0,2]]
 local2=lambda p:to_local([p[0],pos[1],p[1]])[[0,2]]
 # Exact radial extrema of full oriented participant OBB, not 32-sample only.
 o=local2([0,0]);rmin=float(np.linalg.norm(np.clip(o,L,H)-o));rmax=max(float(np.linalg.norm(v[[0,2]]))for v in np.asarray(q['WorldOBBVertices']))
 band=(180,285)if q['Zone']=='SunlitShelf'else(405,580)
 ck(rmin>=band[0] and rmax<=band[1],id+'/ExactRadialWholeOBB',[rmin,rmax])
 ca=canonical_by[id];ck(not ca['FloorMembershipFailures']and ca['MaximumFloor']-ca['MinimumFloor']<=.25,id+'/ActualDenseFloorMembership',list(ca['FloorMembershipFailures'])[:10])
 ck(abs(pos[1]-ca['ActualFloorAtOrigin']-.04)<.002 and pos[1]+lo[1]<=ca['ActualFloorAtOrigin']+.06,id+'/TrueBedContact',[float(pos[1]+lo[1]),ca['ActualFloorAtOrigin']])
 ck(pos[1]+hi[1]<=-3.2,id+'/WholeBelowSurface',float(pos[1]+hi[1]))
 sat=[]
 for c in ca['Stage1QuantizedNearComponents']:
  gap,n=sat_box(to_local(c['Vertices']),lo,hi)
  sat.append({'Formation':c['Formation'],'Component':c['Component'],'ActualSeparatingPlaneGapStuds':gap,'AxisTests':n})
  ck(gap>1e-5,id+'/ActualStage1ConvexSAT/'+c['Component'],gap)
 # Exact continuous protected corridor separation in rotated local XZ.
 corridors=[]
 for c in plan['ProtectedCorridors']:
  for j in range(len(c['Points'])-1):
   d=segrectdist(local2(c['Points'][j]),local2(c['Points'][j+1]),L,H)-c['HalfWidth']
   corridors.append((float(d),c['Name'],j+1));ck(d>=0,id+'/ProtectedWholeCorridor/'+c['Name']+'/'+str(j+1),float(d))
 # All actual protected source points (including existing source decorations,
 # fish reserves, berths, rare event anchors, and full boss boundary).
 points=[]
 for p in plan['ProtectedPoints']:
  d=pbox(local2([p['X'],p['Z']]),L,H)-p['Radius'];points.append((float(d),p['Name']))
  ck(d>=0,id+'/ProtectedPoint/'+p['Name'],float(d))
 # Existing actual source art boxes from every near/far variant. Explicit
 # prospective removed prior plots only, never silent active mutation.
 old_hits=[];retained_count=0;prospectively_removed=set(q['ProspectiveReplacementOnly'])|omissions
 for p in prior['Placements']:
  for v in p['Variants']:
   a0,a1=np.array(v['AABB']);verts=box_vertices(a0,a1);gap,_=sat_box(to_local(verts),lo,hi,0)
   if gap<=0:old_hits.append({'Id':p['Id'],'Tier':v['Tier'],'SignedGap':gap,'ExplicitProspectiveReplacement':p['Id']in prospectively_removed})
   if p['Id']not in prospectively_removed:
    retained_count+=1;ck(gap>0,id+'/RetainedActualPriorArt/'+p['Id']+'/'+v['Tier'],gap)
 # Provisional other hero/foliage disk reserve in current source plan.
 new=[]
 for p in new_majestic:
  cp=pbox(local2([p['Position'][0],p['Position'][2]]),L,H)-p['Radius'];minY,maxY=p['Position'][1]+p.get('MinY',0),p['Position'][1]+p['Height']
  sep=max(cp,minY-(pos[1]+hi[1]),(pos[1]+lo[1])-maxY)
  new.append((float(sep),p['Id']));ck(sep>=0,id+'/OtherMajesticProposal/'+p['Id'],float(sep))
 # Actual original and optional school full envelopes. Current source
 # authoritative schools preserved; no new suppression assumed.
 sh=[]
 for s in maj['ActualProtectedSchoolEnvelopes']:
  a0=np.array([s['Home'][0]-s['Half'][0],s['MinY'],s['Home'][2]-s['Half'][2]]);a1=np.array([s['Home'][0]+s['Half'][0],s['MaxY'],s['Home'][2]+s['Half'][2]])
  gap,_=sat_box(to_local(box_vertices(a0,a1)),lo,hi,0)
  sh.append((float(gap),s['Id']));ck(gap>0,id+'/School/'+s['Id'],gap)
 # Existing exact source 96 route edges, full frame sweep with conservative
 # transformed hull extent. Triangle art inside OBB must clear if these do.
 checks=0;actual_route_hits=[]
 for p in canon['Routes']:
  m=np.abs(rot.T)@np.array(p['Half']);a,b=to_local(p['From']),to_local(p['To']);hit=segbox(a,b,lo-m,hi+m);checks+=1
  ck(not hit and (p['GeometryOnly']or p['ActualStage1Legal']),id+'/FullHullRoute/'+p['Id']+'/'+str(p['Edge']),{'PotentialVisualHit':hit,'Stage1Legal':p['ActualStage1Legal']}); 
  if hit:actual_route_hits.append(p['Id'])
 priorw=0
 for p in canon['Spawns']:
  c=to_local(p['Position']);half=np.abs(rot.T)@np.ones(3)*p['SafeRadius'];hit=np.all(c>=lo-half)and np.all(c<=hi+half)
  ck(p['ActualStage1Safe']and not hit,id+'/ExistingFullSpawnVolume/'+p['Id'],bool(hit))
  if p.get('Witness'):
   w=p['Witness'];center=to_local(w['Position']);wh=np.abs(rot.T)@w['Half'];actor=np.all(center>=lo-wh)and np.all(center<=hi+wh);ray=segbox(center,c,lo,hi);priorw+=1
   ck(not actor and not ray,id+'/ExistingExactCaptureWitness/'+p['Id'],{'ActorPotentialHit':bool(actor),'SightlineHit':bool(ray)})
 boss=canon['FullBoss'];bc=np.asarray(boss['Center']);bh=np.asarray(boss['Half']);gap,_=sat_box(to_local(box_vertices(bc-bh,bc+bh)),lo,hi,0);ck(gap>0,id+'/WholeBossArena',gap)
 row={'Id':id,'ExactPosition':q['Position'],'ExactYawDeg':q['YawDeg'],'Scale':q['Scale'],'Zone':q['Zone'],'FullActualRadialBounds':[rmin,rmax],'ActualFloorChecks':ca['GeometryFloorChecks'],'Stage1ActualConvexSeparations':sat,'MinimumWholeRouteCorridorExtra':min(corridors)[0],'ClosestProtectedRoute':min(corridors)[1:],'MinimumProtectedPointExtra':min(points)[0],'ClosestProtectedPoint':min(points)[1],'PriorActualRetainedVariantBoxesChecked':retained_count,'ExactPriorVisualOverlap':old_hits,'OtherCurrentProvisionalMajesticMinimumGap':min(new),'SchoolMinimumActualGap':min(sh),'ExactFullHullRouteEdgesChecked':checks,'CaptureWitnessesPreserved':priorw,'BossArenaGap':gap,'ExplicitProspectiveReplacementOnly':q['ProspectiveReplacementOnly']}
 R['Candidates'].append(row)
 print(id,'radial',rmin,rmax,'terrain',sat,'route',min(corridors),'points',min(points),'prior hits',old_hits,'majestic',min(new),'school',min(sh),'witness',priorw)
R['Passed']=not R['Findings'];f=O/'SeaStackSeamountIndependentOrientedSourceProof.json';f.write_text(json.dumps(R,indent=2)+'\n');print('PASS'if R['Passed']else'FAIL',R['Checks'],len(R['Findings']),R['Findings'],sha(f))
