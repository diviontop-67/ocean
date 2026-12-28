"""Fresh exact GLB, world placement and complete source route/standing
clearance proof for the new common island only; no native activation."""
from pathlib import Path
import json,hashlib,struct,math,sys,bpy
import numpy as np
P=Path(__file__).resolve().parents[1];ART=P.parent;BASE=ART/'island_village_refit';sys.path.insert(0,str(BASE/'source'))
from island_geometry_proof_lib import fresh,aabb_hits,tri_aabb_hit,bvh_from_tris,yhit
plan=json.loads((P/'PUBLIC_MARKET_COMMON_PLAN.json').read_text());old=json.loads((BASE/'VILLAGE_LAYOUT_SOURCE_PLAN.json').read_text());assembly=json.loads((BASE/'reports/ACTUAL_COMMON_ISLAND_ASSEMBLY_SOURCE_MANIFEST.json').read_text());sha=lambda p:hashlib.sha256(Path(p).read_bytes()).hexdigest();assert plan['ExactPredecessorCommonIslandPlanSHA256']==sha(BASE/'VILLAGE_LAYOUT_SOURCE_PLAN.json');C=0
def ck(v,msg):
 global C;C+=1
 if not v:raise AssertionError(msg)
def binary(f):
 r=f.read_bytes();a,v,n=struct.unpack_from('<4sII',r,0);ck(a==b'glTF' and v==2 and n==len(r),'exact GLB header');j=json.loads(r[20:20+struct.unpack_from('<I',r,12)[0]]);ck(all('uri' not in q for q in j['buffers']),'actual embedded geometry');ts=[]
 for m in j['meshes']:
  s=0
  for p in m['primitives']:
   ck(p.get('mode',4)==4,'actual triangles');count=j['accessors'][p['indices']]['count']if'indices'in p else j['accessors'][p['attributes']['POSITION']]['count'];ck(count%3==0,'triangle count');s+=count//3
  ck(0<s<20000,'strict individual native mesh cap');ts.append(s)
 return {'ExactGLBSHA256':sha(f),'TotalTriangles':sum(ts),'MaximumMeshTriangles':max(ts),'Meshes':len(ts)}
def transform(a,pos,yaw,scale=1.):
 # Same source world-local yaw (Roblox x,z -> Blender z rotation).
 a=a.copy()*scale;t=math.radians(yaw);x=a[...,0].copy();z=a[...,2].copy();a[...,0]=math.cos(t)*x+math.sin(t)*z+pos[0];a[...,2]=-math.sin(t)*x+math.cos(t)*z+pos[2];a[...,1]+=pos[1];return a
def sweep(tri,names,aa,bb,width):
 a=np.array([aa[0],.15,aa[1]]);b=np.array([bb[0],.15,bb[1]]);d=b-a;L=math.hypot(d[0],d[2]);e=np.array([1.,0.,0.])if L<1e-7 else d/L;basis=np.stack((e,np.array([0.,1.,0.]),np.array([-e[2],0.,e[0]])),axis=1);c=(a+b)/2;c[1]=3.25;h=np.array([L/2+width,3.1,width]);ext=np.abs(basis)@h;lo=c-ext;hi=c+ext;keep=np.flatnonzero(np.all(tri.max(axis=1)>=lo-1e-7,axis=1)&np.all(tri.min(axis=1)<=hi+1e-7,axis=1));return [(int(i),names[i])for i in keep if tri_aabb_hit((tri[i]-c)@basis,h)]
# Genuine old base and source landscape props reimport. Exclude only the
# exact noncollision floor surface ≤.065 from overlap checks. No guessed
# collision proxy or arbitrary renderer object.
reserved=[(p['Id'],p['XZ'])for p in old['Plots']]+[('ApprovedCompactShops',old['ShopReservedXZ']),('ApprovedHarbor',old['HarborReservedXZ'])]
rows=[];baseChecks=[]
for suffix in ('','_LOD1'):
 B=BASE/'models'/('StormglassIslandBase'+suffix+'.glb');baseTri,baseNames,_=fresh(B);floor=baseTri[(baseTri[:,:,1].min(axis=1)>=-.005)&(baseTri[:,:,1].max(axis=1)<=.0651)];floorTree=bvh_from_tris(floor);ck(len(floor)>100,'actual prior floor')
 # Read exact old authored GLBs at current canonical positions, retaining
 # every original native landscape family. Only nearby AABB candidates
 # considered for actual overlap; no unverified fixed box substitutes.
 scene=[];cache={}
 for r in assembly['ExactActualGLBPlacements']:
  if r['Tag']=='OriginalHomelyIsland':continue
  f=ART/r['Path'];ck(sha(f)==r['SHA256'],'exact old scene art identity '+r['Tag']);pos=r['PositionLocalRobloxXYZ'];yaw=r['YawDegrees'];scale=r['UniformScale']
  # Source old baseline far proxies are not substituted with guessed art;
  # use exact original published near art for conservative clearance.
  if f not in cache:ta,na,pt=fresh(f);cache[f]=(ta,na,pt)
  ta,na,pt=cache[f];p=transform(pt,pos,yaw,scale);lo=p.min(axis=0);hi=p.max(axis=0)
  scene.append((r['Tag'],lo,hi,ta,na,pos,yaw,scale))
 for stall in plan['MarketCanopies']:
  key='PublicMerchantCanopy_'+stall['Id']+suffix;f=P/'models'/(key+'.glb');info=binary(f);tri,names,pts=fresh(f);ck(len(tri)==info['TotalTriangles'],'fresh exact count');a=json.loads((P/'reports'/(key+'_authored.json')).read_text());ck(a['ExactGLBSHA256']==sha(f),'authored raw exact');pos=stall['PlacementLocalRobloxXYZ'];yaw=stall['YawDegrees'];wtri=transform(tri,pos,yaw);p=transform(pts,pos,yaw);lo=p.min(axis=0);hi=p.max(axis=0);bx=stall['WorldConservativeRoofBoxXZ'];ck(lo[0]>bx[0]-.035 and hi[0]<bx[2]+.035 and lo[2]>bx[1]-.035 and hi[2]<bx[3]+.035,(key,'actual bounds beyond planned roof',lo,hi,bx))
  for name,b in reserved:ck(not aabb_hits(wtri,names,[b[0],.13,b[1]],[b[2],16,b[3]]),(key,'private or service reserve',name))
  # Exact actual old base geometry in booth area, and actual old native
  # landscape mesh triangles. Floor support ≤.065 intentionally retained.
  oldhits=aabb_hits(baseTri,baseNames,[lo[0]-.02,.13,lo[2]-.02],[hi[0]+.02,hi[1]+.02,hi[2]+.02]);ck(not oldhits,(key,'actual old base obstructions',oldhits[:12]));nativeProps=0
  for name,blo,bhi,ta,na,pp,yy,ss in scene:
   if np.any(bhi<lo-.02)or np.any(blo>hi+.02):continue
   nativeProps+=1;tw=transform(ta,pp,yy,ss);h=aabb_hits(tw,na,[lo[0]-.02,.13,lo[2]-.02],[hi[0]+.02,hi[1]+.02,hi[2]+.02]);ck(not h,(key,'old actual native art intersection',name,h[:8]))
  pathChecks=0
  for r in plan['ActualExistingProtectedRoutes']+plan['AdditionalNativeStandApproachVerificationRoutes']:
   for x,z in zip(r['Points'],r['Points'][1:]):
    hh=sweep(wtri,names,x,z,r['HalfWidth']);ck(not hh,(key,'actual continuous source path',r['Id'],hh[:10]));pathChecks+=1
  st=aabb_hits(tri,names,[-1.85,.15,-1.85],[1.85,6.55,1.85]);ck(not st,(key,'actual current merchant standing column',st[:12]));# prove actual open front from exact stand to actual approach
  tree=bvh_from_tris(tri);roof=0;minimum=100
  for x in np.linspace(-1.65,1.65,9):
   for z in np.linspace(-1.45,1.6,9):
    hit=yhit(tree,x,z,6.55,1);ck(hit is not None and hit>=6.55 and hit<8.5,(key,'actual overhead cover',x,z,hit));roof+=1;minimum=min(minimum,hit)
  # Footer local grade. Native floor itself unchanged; new artist feet
  # intersect the previous actual terrain, not a floating canopy.
  for x in(-2.28,2.28):
   for z in(-1.08,3.97):
    hit=yhit(tree,x,z,-.08,1);ck(hit is not None and -.045<=hit<.12,(key,'seated actual post foot',x,z,hit))
  rows.append({'Id':stall['Id'],'Tier':suffix or'Near','ActualWorldBounds':[lo.tolist(),hi.tolist()],'ActualContinuousRouteSweeps':pathChecks,'ActualStandColumnClear':True,'ActualPriorNativeArtCandidatesChecked':nativeProps,'ActualRoofCoverRays':roof,'MinimumActualRoofOverStand':minimum,**info})
 # Exact world-ground-only overlays; every actual vertex measures actual
 # previously verified terrain support, even in far edition.
 name='IslandPublicPathInlays'+suffix;f=P/'models'/(name+'.glb');info=binary(f);tri,nn,pts=fresh(f);ck(len(tri)==info['TotalTriangles'],'fresh inlay actual topology');ck(pts[:,1].max()<.13,'all inlays below avatar sweep, no raised barrier')
 # Conservative entire route sweep y≥.15, so independent actual geometry
 # proves no raised route obstruction in every source path and stand.
 samples=0;minGap=100;maxGap=0
 for x,y,z in pts:
  h=yhit(floorTree,float(x),float(z),.085,-1);ck(h is not None,'previous actual floor ray under visual inlay');dy=float(y-h);ck(-.001<=dy<=.024,(name,'surface inlay must conform to actual prior ground',x,y,z,h));minGap=min(minGap,dy);maxGap=max(maxGap,dy);samples+=1
 for name0,b in reserved:ck(not aabb_hits(tri,nn,[b[0],-.02,b[1]],[b[2],.13,b[3]]),(name,'ground overlay intrudes on original reserve',name0))
 baseChecks.append({'Id':'IslandPublicPathInlays','Tier':suffix or'Near','ActualConformingSupportSamples':samples,'MinMaxActualOverlayGap':[minGap,maxGap],**info})
out={'Schema':'TempestTideActualPublicMarketFreshGLBProofV1','ExactSourcePlanSHA256':sha(P/'PUBLIC_MARKET_COMMON_PLAN.json'),'ExactPreviousIslandGeometryProofSHA256':sha(BASE/'reports/ISLAND_ACTUAL_FRESH_GEOMETRY_ROUTE_PROOF.json'),'ActualNewMerchantCanopies':rows,'ActualPublicPathInlays':baseChecks,'Checks':C,'ActualExtendedMerchantRoutesVerified':True,'NativeAvatarReadinessUnchanged':True,'NativeNotTested':True,'NoGameplayAuthorityAlteration':True,'NoPrivatePlotIntrusion':True};(P/'reports'/'ACTUAL_PUBLIC_MARKET_FRESH_GLTF_ROUTE_PROOF.json').write_text(json.dumps(out,indent=2)+'\n');print('ACTUAL_MARKET_FRESH_PROOF',C,len(rows),sum(q['ActualContinuousRouteSweeps']for q in rows),sum(q['ActualRoofCoverRays']for q in rows),sum(q['ActualConformingSupportSamples']for q in baseChecks),flush=True)
