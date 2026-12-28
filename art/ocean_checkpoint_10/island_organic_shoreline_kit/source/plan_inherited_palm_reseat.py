"""Root-reviewed correction candidate for six preexisting unsupported palm
art roots. Source world/route authority stays unchanged; only future copy
of explicit decorative placement offsets, and no native activation."""
from pathlib import Path
import sys,json,hashlib,math,bpy
import numpy as np
P=Path(__file__).resolve().parents[1];ART=P.parent;B=ART/'island_village_refit';C=ART/'island_public_market_completion';sys.path.insert(0,str(B/'source'));from island_geometry_proof_lib import fresh,aabb_hits,bvh_from_tris,yhit,tri_aabb_hit
get=lambda p:json.loads(Path(p).read_text());sha=lambda p:hashlib.sha256(Path(p).read_bytes()).hexdigest();old=get(B/'VILLAGE_LAYOUT_SOURCE_PLAN.json');market=get(C/'PUBLIC_MARKET_COMMON_PLAN.json');cm=get(C/'reports/ACTUAL_COMMON_PUBLIC_MARKET_ASSEMBLY_MANIFEST.json');audit=get(P/'reports/ACTUAL_PREEXISTING_PALM_GROUND_SUPPORT_AUDIT.json');bad={tuple(x['OldExactNativeArtRoot'])for x in audit if not x['ExistingRootHasActualGroundSupport']};assert len(bad)==6
palms=[r for r in cm['ActualGLBPlacements']if r['Tag']=='NativePalm'];pl=[];floors=[];baseRaised=[]
for su in('','_LOD1'):
 f=ART/'island_shared/models'/('IslandPalm_A'+su+'.glb');t,nn,p=fresh(f);pl.append((t,p,sha(f)))
 f=B/'models'/('StormglassIslandBase'+su+'.glb');t,nn,p=fresh(f);floor=t[(t[:,:,1].min(axis=1)>=-.005)&(t[:,:,1].max(axis=1)<=.0651)];floors.append(bvh_from_tris(floor));idx=t[:,:,1].max(axis=1)>.13;baseRaised.append((t[idx],np.array(nn)[idx].tolist()))
def trans(t,p,y,s):
 t=t.copy()*s;a=math.radians(y);x=t[...,0].copy();z=t[...,2].copy();t[...,0]=math.cos(a)*x+math.sin(a)*z+p[0];t[...,2]=-math.sin(a)*x+math.cos(a)*z+p[2];t[...,1]+=p[1];return t
# Exact actual near/far raw footprint reserves and all original actual scene
# art; six original unsupported roots are excluded only because replaced.
blocks=[];cache={}
for r in cm['ActualGLBPlacements']:
 pp=r['PositionNormalizedRobloxXYZ'];tag=r['Tag']
 if tag=='OriginalHomelyIsland' or (tag=='NativePalm' and tuple(pp)in bad) or tag=='NativeHarborBuoy':continue
 f=ART/r['ExactRelativeGLBPath'];assert sha(f)==r['SHA256']
 if f not in cache:cache[f]=fresh(f)
 t,nn,p=cache[f];ti=trans(t,pp,r['YawDegrees'],r['Scale']);bb=[ti.min(axis=(0,1)),ti.max(axis=(0,1))];blocks.append((tag,ti,nn,bb))
for key in('IslandCoastalRockEdgeArt','IslandOrganicGardenAccents'):
 for su in('','_LOD1'):
  f=P/'models'/(key+su+'.glb');ti,nn,p=fresh(f);blocks.append((key+su,ti,nn,[ti.min(axis=(0,1)),ti.max(axis=(0,1))]))
rects=[q['XZ']for q in old['Plots']]+[old['ShopReservedXZ'],old['HarborReservedXZ']]
# Pre-existing source path widths (the movable roots are public coast only).
routes=market['ActualExistingProtectedRoutes']+market['AdditionalNativeStandApproachVerificationRoutes']
def pathcross(l,h,row):
 for (ax,az),(bx,bz) in zip(row['Points'],row['Points'][1:]):
  w=row['HalfWidth']+.65;x0,z0=l[0]-w,l[2]-w;x1,z1=h[0]+w,h[2]+w;dx=bx-ax;dz=bz-az;lo,hi=0.,1.
  for p,q in(( -dx,ax-x0),(dx,x1-ax),(-dz,az-z0),(dz,z1-az)):
   if abs(p)<1e-12:
    if q<0:lo,hi=1.,0.;break
   elif p<0:lo=max(lo,q/p)
   else:hi=min(hi,q/p)
   if lo>hi:break
  if lo<=hi:return True
 return False
results=[];checks=0
for r in palms:
 before=r['PositionNormalizedRobloxXYZ']
 if tuple(before)not in bad:continue
 x,_,z=before;sg=1 if z>0 else-1;yaw=r['YawDegrees'];s=r['Scale'];# nearest first; original angles and scale unchanged.
 candidates=[]
 for dz in np.arange(-18.,5.01,.5):
  for dx in np.arange(-40.,40.01,.5):
   xx=x+float(dx);zz=z+sg*float(dz);cost=math.hypot(dx,dz)*1.0+abs(dx)*.04
   if abs(xx)>130 or abs(zz)>106.5:continue
   candidates.append((cost,xx,zz))
 candidates.sort();found=None;relative=[(trans(t,[0,0,0],yaw,s),trans(p,[0,0,0],yaw,s),h)for t,p,h in pl];relativeLo=np.min([p.min(axis=0)for t,p,h in relative],axis=0);relativeHi=np.max([p.max(axis=0)for t,p,h in relative],axis=0)
 for _,xx,zz in candidates:
  # Raw both tiers actual entire original footprint and support points.
  delta=np.array([xx,0,zz]);lo=relativeLo+delta;hi=relativeHi+delta
  if any(lo[0]<b[2]+.12 and hi[0]>b[0]-.12 and lo[2]<b[3]+.12 and hi[2]>b[1]-.12 for b in rects):continue
  if any(pathcross(lo,hi,q)for q in routes):continue
  raw=[(t+delta,p+delta,h)for t,p,h in relative]
  # Root support is actual original raw footprint vertex/radial support,
  # not a fake new island collider or loose silhouette.
  support=[];okay=True
  for k,(tr,pp,h)in enumerate(raw):
   # True all ground-level mesh vertices plus 17 radial points on actual
   # trunk bottom envelope. Both original native proxy shapes stay untouched.
   near=pp[pp[:,1]<=pp[:,1].min()+.16];rr=max(math.hypot(q[0]-xx,q[2]-zz)for q in near);pts=[(float(q[0]),float(q[2]))for q in near]+[(xx,zz)]+[(xx+rr*math.cos(i*math.tau/16),zz+rr*math.sin(i*math.tau/16))for i in range(16)]
   vals=[yhit(floors[k],a,b,.085,-1)for a,b in pts];checks+=len(vals)
   if any(v is None for v in vals):okay=False;break
   support.append({'Tier':'Near'if k==0 else'LOD1','RawSHA256':h,'WholeBaseRadialSupportSamples':len(vals),'RootTopGroundMinMax':(min(vals),max(vals)),'ActualPalmRawFootprintXZRadius':rr,'ActualRawWorldBoundsXYZ':[pp.min(axis=0).tolist(),pp.max(axis=0).tolist()]})
  if not okay:continue
  ml=lo-.03;mh=hi+.03;ml[1]=.13
  # Keep actual tree trunk/branches clear of raised previous geometry.
  # A shrub beneath a raised separated palm canopy is visually valid; exact
  # raw triangle BVH decides, not a conservative whole vertical AABB alone.
  trees=[bvh_from_tris(tr)for tr,p,h in raw]
  for tier,(t,nn)in enumerate(baseRaised):
   h=aabb_hits(t,nn,ml,mh)
   if h and trees[tier].overlap(bvh_from_tris(t[[k for k,_ in h]])):okay=False;break
  if not okay:continue
  for tag,t,nn,(a,b) in blocks:
   if np.any(a>mh)or np.any(b<ml):continue
   h=aabb_hits(t,nn,ml,mh)
   if h and any(tree.overlap(bvh_from_tris(t[[k for k,_ in h]]))for tree in trees):okay=False;break
  if not okay:continue
  found=(xx,zz,support,raw,lo,hi);break
 assert found,(before,'No prior full raw silhouette free support location found')
 xx,zz,support,raw,lo,hi=found;entry={'ExactOriginalNativePositionNormalizedRobloxXYZ':before,'ProposedArtistOnlyPositionNormalizedRobloxXYZ':[xx,0,zz],'ExactYawDegreesUnchanged':yaw,'ExactUniformScaleUnchanged':s,'VerifiedActualBothTierSupport':support,'ExactNoPrivateReserveOrRouteOverlap':True};results.append(entry);blocks.append(('ProposedMovedPalm',raw[0][0],['palm']*len(raw[0][0]),(lo,hi)));print('TRUE_RESEAT',entry,flush=True)
d={'Schema':'TempestTideInheritedSixPalmVisualReseatCandidateV1','ExactOldCommonArtistAssemblyManifestSHA256':sha(C/'reports/ACTUAL_COMMON_PUBLIC_MARKET_ASSEMBLY_MANIFEST.json'),'ExactOrganicPlanSHA256':sha(P/'ORGANIC_SHORELINE_EXACT_PLAN.json'),'ExactPriorWorldBuilderSourceSHA256':sha(P.parents[1]/'ocean_v12_ambient_integrated/src/overhaul_world/WorldBuilder.luau'),'OriginalSupportAuditSHA256':sha(P/'reports/ACTUAL_PREEXISTING_PALM_GROUND_SUPPORT_AUDIT.json'),'SixCandidateRows':results,'ActualGroundSupportCheckCount':checks,'OriginalWorldBuilderUnchanged':True,'NoNewNativeColliderOrLandFootprint':True,'NativeActivation':False};(P/'reports'/'ACTUAL_INHERITED_SIX_PALM_RESEAT_PROPOSAL.json').write_text(json.dumps(d,indent=2)+'\n');print('FINAL_SIX_RESEAT',len(results),checks,flush=True)
