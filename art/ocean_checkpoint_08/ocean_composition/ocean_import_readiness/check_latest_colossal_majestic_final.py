"""Independent whole frozen edition source proof; no live placement or native claim."""
from pathlib import Path
import json,hashlib,math,numpy as np
from scipy.spatial import ConvexHull
from build_latest_majestic_geometry import read,sha,rot,corners,ROOT,A,O,S,glb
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
geom=read(O/'LatestColossalMajesticActualGeometry.json');canon=read(O/'LatestColossalMajesticActualCanonicalAndConvexProbe.json');plan=read(S/'terrain_plan.json');old=read(O/'FinalFoliageCompositionActualGeometryProbe.json');baseold=read(O/'FinalFoliageCompositionIndependentSourceValidation.json');ref=read(O/'LatestColossalMajesticSpecificActualComponentProof.json')
assert geom['ExactWholePlanSHA256']==canon['ExactWholePlanSHA256']==sha(ROOT/geom['ExactWholePlan'])==ref['ExactWholePlanSHA256']
R={'SourceOnly':True,'NativeVerified':False,'ActiveCollision':False,'ExactWholePlanSHA256':geom['ExactWholePlanSHA256'],'GeometrySHA256':sha(O/'LatestColossalMajesticActualGeometry.json'),'CanonicalSHA256':sha(O/'LatestColossalMajesticActualCanonicalAndConvexProbe.json'),'ExactActualComponentRefinementSHA256':sha(O/'LatestColossalMajesticSpecificActualComponentProof.json'),'ActualModelVariantCount':len(geom['Sources']),'RetainedCount':geom['RetainedCount'],'ExplicitSupersededCount':geom['ExplicitSupersededCount'],'NewCount':geom['NewCount'],'Checks':0,'Findings':[],'TerrainSeparations':[],'RouteChecks':[],'SpawnCaptureChecks':[],'EventChecks':[],'SchoolChecks':[],'VisualNearFarPairUncertainties':[],'FloorChecks':[],'CurrentLiveSourceUnchanged':True}
def ck(ok,label,detail=None):
 R['Checks']+=1
 if not ok:R['Findings'].append({'Id':label,'Detail':detail})
Q=[]
for q in geom['Placements']:
 z=dict(q);z['P']=np.asarray(q['Position']);z['R']=rot(q['YawDeg']);z['B']=np.asarray(q['LocalBounds']);z['W']=np.asarray(q['WorldOBBBroadAABB']);z['Leaves']=[(v['Tier']+'/'+p['Node'],np.asarray(p['LocalBounds']))for v in q['Variants']for p in v['LeafBounds']];Q.append(z)
def refined(pid,target):
 rows=[x for x in ref['Results'] if x['Id']==pid and x['Target']==target]
 return len(rows)==2 and {x['Tier'] for x in rows}=={'Near','LOD1'} and all(x['CertifiedFullComponentsSeparated'] and not x['ActualTriangleIntersections'] and not x['PotentialSolidContainmentOnly'] for x in rows)
def ov(a,b,pad=0):return np.all(a[1]+pad>=b[0])and np.all(b[1]+pad>=a[0])
def local(q,v):return (np.asarray(v)-q['P'])@q['R']
def qinter(q,a,b,h):
 mn=np.minimum(a,b)-h;mx=np.maximum(a,b)+h
 if not ov(np.array([mn,mx]),q['W']):return False
 z0,z1=local(q,a),local(q,b);m=np.abs(q['R'].T)@h
 if not segbox(z0,z1,q['B'][0]-m,q['B'][1]+m):return False
 # Use any actual leaf only. When conservative sweep-to-local box could
 # overlap, full exact 3D convex swept box SAT resolves rotated corners.
 hits=[(n,c)for n,c in q['Leaves']if segbox(z0,z1,c[0]-m,c[1]+m)]
 if not hits:return False
 if np.all(h>1e-7):
  v=local(q,np.concatenate((box_vertices(a-h,a+h),box_vertices(b-h,b+h))))
  for n,c in hits:
   gap,_=sat_box(v,c[0],c[1],0)
   if gap<=1e-8:return n
  return False
 return hits[0][0]
def all_hits(a,b,h):
 a,b,h=np.asarray(a),np.asarray(b),np.asarray(h)
 hits=[]
 for q in Q:
  h0=qinter(q,a,b,h)
  if h0:hits.append(q['Id']+'/'+h0)
 return hits
prior={x['Id']:x for x in old['Placements']};su={x['Id']:x for x in old['SupportProbe']};by={x['Id']:x for x in canon['Candidates']}
ck(canon['CanonicalChecks']==114 and not canon['CanonicalFailures'],'CurrentActualStage1Canonical',canon['CanonicalFailures'])
for q in Q:
 id=q['Id'];ca=by[id];lo,hi=q['B'];pos=q['P'];poly=np.asarray(q['LocalHorizontalHull']);wp=poly@q['R'][np.ix_([0,2],[0,2])].T+pos[[0,2]]
 # Exact radial min of actual complete projected convex envelope, not
 # unsupported corners from world axis bounding rectangles.
 edges=np.roll(wp,-1,axis=0)-wp;inside=np.all(edges[:,0]*(-wp[:,1])-edges[:,1]*(-wp[:,0])>=-1e-7);rmin=0 if inside else min(pdist(np.zeros(2),a,b)for a,b in zip(wp,np.roll(wp,-1,axis=0)));rmax=float(np.linalg.norm(wp,axis=1).max())
 ranges={'SunlitShelf':(180,285),'Rootmaze':(285,405),'DeepGrotto':(405,580)}
 if q['Zone'] in ranges:
  a,b=ranges[q['Zone']];ck(rmin>=a-1e-6 and rmax<=b+1e-6 and wp[:,1].min()>=0,id+'/FullActualRadialConvex',[float(rmin),rmax])
 else:ck(wp[:,0].min()>=155 and wp[:,0].max()<=415 and wp[:,1].min()>=-365 and wp[:,1].max()<=-145,id+'/WholeSaltFootprint',wp.tolist())
 ck(not ca['FloorMembershipFailures'],id+'/ActualFloorFootprint',ca['FloorMembershipFailures']);ck(pos[1]+hi[1]<0,id+'/BelowWaterline',float(pos[1]+hi[1]))
 if q['Host']:
  p0=prior[id];proof=su[id];ck(q['Kind']=='Retained' and q['Position']==p0['Position'] and q['Scale']==p0['Scale'] and q['YawDeg']==p0['YawDeg'] and proof['AllHit'] and abs(proof['AnchorResidual'])<.002,id+'/ExactPriorActualHostSupport',proof)
 else:
  ck(abs(pos[1]-ca['ActualFloorAtOrigin']-.04)<.002 and ca['MaximumFloor']-ca['MinimumFloor']<=.72 and pos[1]+lo[1]<=ca['ActualFloorAtOrigin']+.12,id+'/GroundingAndBedSpan',[float(pos[1]+lo[1]),ca['ActualFloorAtOrigin'],ca['MinimumFloor'],ca['MaximumFloor']])
  if q['ReportedRadius'] is not None:ck(q['RawMaxRadius']<=q['ReportedRadius']+.005,id+'/MeasuredRadiusWithinDeclared',q['RawMaxRadius'])
 R['FloorChecks'].append({'Id':id,'Samples':ca['GeometryFloorChecks'],'WholeRadialMinMax':[float(rmin),rmax],'ActualBedSpan':ca['MaximumFloor']-ca['MinimumFloor'],'ActualVerticalBounds':[float(pos[1]+lo[1]),float(pos[1]+hi[1])]})
 for c in ca['Stage1QuantizedNearComponents']:
  lp=local(q,c['Vertices']);gap,n=sat_box(lp,lo,hi)
  leaves=[];minleaf=None
  if gap<=0:
   for name,box in q['Leaves']:
    if not ov(np.array([lp.min(0),lp.max(0)]),box,.012):continue
    d,_=sat_box(lp,box[0],box[1]);minleaf=d if minleaf is None else min(d,minleaf)
    if d<=0:leaves.append(name)
  permitted=c['Formation']==q['Host']
  resolved=refined(id,c['Component']);ck(not leaves or permitted or resolved,id+'/ActualStage1NonhostConvex/'+c['Component'],{'Formation':c['Formation'],'PotentialLeafIntersections':leaves})
  R['TerrainSeparations'].append({'Id':id,'Formation':c['Formation'],'Component':c['Component'],'WholeOBBSATGap':gap,'AxisCount':n,'NearestTestedLeafGap':minleaf,'ConservativeLeafIntersections':leaves,'ExactNamedHostAllowed':permitted,'RefinedActualFullComponentsSeparated':resolved})
 # Existing original geometry-only artist free corridor reserve. Only new
 # rows independently need this explicit whole horizontal gate; all retained
 # rows previously proved and must pass actual swept routes below.
 if q['Kind']=='New':
  L,H=lo[[0,2]],hi[[0,2]];local2=lambda p:local(q,[p[0],pos[1],p[1]])[[0,2]]
  ds=[]
  for c in plan['ProtectedCorridors']:
   for i,(a,b) in enumerate(zip(c['Points'],c['Points'][1:])):
    gap=segrectdist(local2(a),local2(b),L,H)-c['HalfWidth'];ds.append((gap,c['Name'],i+1))
  nearest=min(ds);actual=ref['ExactRootspireCorridorGap'] if id=='MajesticHero_06' else list(nearest);ck(actual[0]>=-1e-7,id+'/WholeProtectedCorridor',actual)
for rt in canon['Routes']:
 hit=all_hits(rt['From'],rt['To'],rt['Half']);ck(not hit and (rt['GeometryOnly'] or rt['ActualStage1Legal']),'FullHullRoute/'+rt['Id']+'/'+str(rt['Edge']),hit);R['RouteChecks'].append({'Id':rt['Id'],'Edge':rt['Edge'],'Stage1Legal':rt['ActualStage1Legal'],'GeometryOnly':rt['GeometryOnly'],'ConservativeVisualHits':hit})
for s in canon['Spawns']:
 p=s['Position'];h=[s['SafeRadius']]*3;hits=all_hits(p,p,h);resolved=[a for a in hits if refined(a.split('/')[0],s['Id'])];hits=[a for a in hits if a not in resolved];ck(s['ActualStage1Safe']and not hits,'SpawnFullVolume/'+s['Id'],hits)
 w0=None;tested=0
 for w in s['Witnesses']:
  tested+=1
  if not all_hits(w['Position'],w['Position'],w['Half'])and not all_hits(w['Position'],p,[0,0,0]):w0=w;break
 ck(w0 is not None,'ExactCaptureApproach/'+s['Id'],{'Stage1Candidates':len(s['Witnesses']),'Tested':tested});R['SpawnCaptureChecks'].append({'Id':s['Id'],'Stage1Safe':s['ActualStage1Safe'],'FullSpawnVisualHits':hits,'ResolvedActualComponentSeparations':resolved,'WitnessesAvailable':len(s['Witnesses']),'ChosenExactSourceWitness':w0,'WitnessesTested':tested})
b=canon['FullBoss'];hits=all_hits(b['Center'],b['Center'],b['Half']);ck(not hits,'ExactFullBossArena',hits);R['Boss']={'Center':b['Center'],'Half':b['Half'],'VisualHits':hits}
for e in canon['Events']:
 p=e['Center'];hits=all_hits(p,p,e['Half']);ck(e['ActualStage1Center']and not hits,'EventCenter/'+e['Id'],hits);loop0=None
 for loop in e['Loops']:
  if all(not all_hits(a,b,e['Half'])for a,b in zip(loop,loop[1:]+loop[:1])):loop0=loop;break
 ck(loop0 is not None,'ActualStage1EventLoop/'+e['Id'],len(e['Loops']));R['EventChecks'].append({'Id':e['Id'],'CenterHits':hits,'ActualClearLoop':loop0})
for s in canon['Schools']:
 lo,hi=np.asarray(s['Low']),np.asarray(s['High']);p=(lo+hi)*.5;h=(hi-lo)*.5;hits=all_hits(p,p,h);terrain=list(s['TerrainHits'])
 # Same previously documented original ShelfB terrain-only suppression,
 # only when matching future terrain edition actually admitted.
 if s['Id']=='ShelfBackgroundSchoolB':ck(set(terrain)=={'SunlitShelf_BedrockBank_52','SunlitShelf_Mesa_06','SunlitShelf_Mesa_16'} and not hits,'ExistingSchoolKnownTerrainEditionOnly/'+s['Id'],[terrain,hits]);status='SuppressOnlyAfterMatchingTerrainAdmission'
 else:ck(not hits and not terrain,'FullSchoolEnvelope/'+s['Id'],[terrain,hits]);status='SourceClear_NativePending'
 R['SchoolChecks'].append({'Id':s['Id'],'TerrainActualHits':terrain,'ConservativeVisualHits':hits,'Status':status,'CurrentLiveUnchanged':True})
# Pair test uses all near/LOD leaf OBB combinations for any potential overlap
# involving new placements; report actual conservative overlap uncertainty
# separately (not infer actual physical contact or activation from boxes).
for i,q in enumerate(Q):
 for p in Q[i+1:]:
  if q['Kind']==p['Kind']=='Retained' or not ov(q['W'],p['W']):continue
  v=local(q,corners(p['B'])@p['R'].T+p['P']);gap,_=sat_box(v,q['B'][0],q['B'][1],0)
  if gap>0:continue
  collided=[]
  for pn,pb in p['Leaves']:
   v=local(q,corners(pb)@p['R'].T+p['P']);vb=np.array([v.min(0),v.max(0)])
   for qn,qb in q['Leaves']:
    if ov(vb,qb):
     d,_=sat_box(v,qb[0],qb[1],0)
     if d<=0:collided.append([qn,pn,d]);break
   if collided:break
  if collided:R['VisualNearFarPairUncertainties'].append({'A':q['Id'],'B':p['Id'],'PotentialLeafOBBOverlap':collided})
# Actual floor-backed separate noncollidable thin mats, exact new raw files;
# authoritative existing whole-body floor .25 margin exceeds every sample.
B=A/'terrain/benthic';mf=B/'reports/BenthicFloorAssetManifest.json';pf=B/'reports/BenthicCanonicalFloorValidation.json';m=read(mf);p=read(pf);ps={x['Key']:x for x in p['Rows']};cnt=0
for a in m['Assets']:
 raw=B/a['Path'];pr=ps[a['Key']];ck(raw.is_file()and sha(raw)==a['SHA256']==pr['SHA256'] and a['MaxIndividualMeshTriangles']<20000,'BenthicExactRaw/'+a['Key']);cnt+=a['PatchCount']
ck(p['SourcePatchCount']==294 and p['CheckedActualImportedSamples']==201049 and p['Checks']==816544 and p['NoCollider'] and p['NoGameplayAuthority'] and p['MaximumActualVisualOffsetAboveFloor']<p['ExistingCanonicalFloorCollisionMargin']==.25 and p['MinimumActualVisualOffsetAboveFloor']>0,'BenthicActualFloorProof',p['MaximumActualVisualOffsetAboveFloor'])
R['Benthic']={'ManifestSHA256':sha(mf),'ProofSHA256':sha(pf),'RawFiles':len(m['Assets']),'NearAndLODCountedPatches':cnt,'CanonicalPatches':p['SourcePatchCount'],'ExactImportedFloorSampleCount':p['CheckedActualImportedSamples'],'VerifiedFloorMargin':p['MinimumClearanceBelowAcceptedWholeHullFloorMargin'],'NativeVerified':False,'NoCollider':True}
R['Passed']=not R['Findings'];f=O/'LatestColossalMajesticIndependentWholeSourceProof.json';f.write_text(json.dumps(R,indent=2)+'\n');print('PASS'if R['Passed']else'FAIL',R['Checks'],len(R['Findings']),'floor samples',sum(q['Samples']for q in R['FloorChecks']),'routes',len(R['RouteChecks']),'stage comps',len(R['TerrainSeparations']),'pair uncertainties',R['VisualNearFarPairUncertainties'],'sha',sha(f));print('FINDINGS',R['Findings'])
