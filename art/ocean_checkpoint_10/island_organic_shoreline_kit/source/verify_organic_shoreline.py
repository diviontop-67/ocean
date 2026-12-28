"""Independently reimport raw authored near/LOD coastal art; exact canonical
land, original props, continuous route and private reserve rejection."""
from pathlib import Path
import json,hashlib,math,struct,sys,bpy
import numpy as np
P=Path(__file__).resolve().parents[1];ART=P.parent;B=ART/'island_village_refit';M=ART/'island_public_market_completion';sys.path.insert(0,str(B/'source'))
from island_geometry_proof_lib import fresh,aabb_hits,tri_aabb_hit,bvh_from_tris,yhit
sha=lambda p:hashlib.sha256(Path(p).read_bytes()).hexdigest();load=lambda p:json.loads(Path(p).read_text());plan=load(P/'ORGANIC_SHORELINE_EXACT_PLAN.json');old=load(B/'VILLAGE_LAYOUT_SOURCE_PLAN.json');market=load(M/'PUBLIC_MARKET_COMMON_PLAN.json');actual=load(M/'reports/ACTUAL_COMMON_PUBLIC_MARKET_ASSEMBLY_MANIFEST.json');auth=load(B/'reports/StormglassIslandBase_authored.json');out=np.array(auth['ExactCanonicalOutlineXZ']);C=0
def ck(v,msg):
 global C;C+=1
 if not bool(v):raise AssertionError(msg)
def binary(f):
 z=f.read_bytes();a,v,n=struct.unpack_from('<4sII',z);ck(a==b'glTF' and v==2 and n==len(z),'actual raw header');j=json.loads(z[20:20+struct.unpack_from('<I',z,12)[0]]);ts=[]
 for m in j['meshes']:
  n=0
  for p in m['primitives']:
   c=j['accessors'][p['indices']]['count'];ck(c%3==0 and p.get('mode',4)==4,'actual triangles');n+=c//3
  ck(0<n<20000,'strict actual native mesh tris');ts.append(n)
 return sum(ts),max(ts),len(ts)
def xr(t,p,y,s):
 t=t.copy()*s;a=math.radians(y);x=t[...,0].copy();z=t[...,2].copy();t[...,0]=cos(a)*x+sin(a)*z+p[0];t[...,2]=-sin(a)*x+cos(a)*z+p[2];t[...,1]+=p[1];return t
def sin(a):return math.sin(a)
def cos(a):return math.cos(a)
def sweep(t,nn,a,b,w):
 d=np.array((b[0]-a[0],0,b[1]-a[1]));r=np.linalg.norm(d);e=np.array([1.,0.,0.])if r<1e-8 else d/r;basis=np.stack((e,np.array([0.,1.,0.]),np.array([-e[2],0.,e[0]])),axis=1);c=np.array([(a[0]+b[0])/2,3.25,(a[1]+b[1])/2]);h=np.array([r/2+w,3.10,w]);ex=np.abs(basis)@h;lo=c-ex;hi=c+ex;idx=np.flatnonzero(np.all(t.max(axis=1)>=lo-1e-7,axis=1)&np.all(t.min(axis=1)<=hi+1e-7,axis=1));return [(i,nn[i])for i in idx if tri_aabb_hit((t[i]-c)@basis,h)]
def polygon(p):
 inside=np.zeros(len(p),dtype=bool);dd=np.full(len(p),100000.)
 for i,(a,b)in enumerate(out):
  c,d=out[(i+1)%len(out)];dx=c-a;dz=d-b
  if d!=b:inside^=((p[:,1]>b)!=(p[:,1]>d))&(p[:,0]<(c-a)*(p[:,1]-b)/(d-b)+a)
  k=np.clip(((p[:,0]-a)*dx+(p[:,1]-b)*dz)/max(1e-14,dx*dx+dz*dz),0,1);dd=np.minimum(dd,(p[:,0]-(a+k*dx))**2+(p[:,1]-(b+k*dz))**2)
 return inside,np.sqrt(dd)
scene=[];cache={}
for r in actual['ActualGLBPlacements']:
 path=ART/r['ExactRelativeGLBPath'];ck(sha(path)==r['SHA256'],'exact source scene '+r['Tag'])
 if r['Tag']=='OriginalHomelyIsland':continue
 if path not in cache:cache[path]=fresh(path)
 t,nn,p=cache[path];t=xr(t,r['PositionNormalizedRobloxXYZ'],r['YawDegrees'],r['Scale']);bounds=[t.min(axis=(0,1)),t.max(axis=(0,1))];scene.append((r['Tag'],t,nn,bounds))
issues=[];allRows=[];allXZ=[];counts=0;raisedChecks=0;nativeChecks=0;routeChecks=0;rs=[(q['Id'],q['XZ'])for q in old['Plots']]+[('ResearchServices',old['ShopReservedXZ']),('Harbor',old['HarborReservedXZ'])];routes=market['ActualExistingProtectedRoutes']+market['AdditionalNativeStandApproachVerificationRoutes']
for suffix in ('','_LOD1'):
 f=B/'models'/('StormglassIslandBase'+suffix+'.glb');base,bn,_=fresh(f);floor=base[(base[:,:,1].min(axis=1)>=-.005)&(base[:,:,1].max(axis=1)<=.0651)];tree=bvh_from_tris(floor)
 for key,kinds in [('IslandOrganicShoreSand',['SandPatch']),('IslandCoastalRockEdgeArt',['RockPocket']),('IslandOrganicGardenAccents',['CoastalGarden','PromenadeGarden'])]:
  name=key+suffix;f=P/'models'/(name+'.glb');t,nn,p=fresh(f);tot,mx,n=binary(f);ck(tot==len(t),'raw actual triangles identical count');a=load(P/'reports'/(name+'_authored.json'));ck(a['ExactGLBSHA256']==sha(f),'exact source raw identity');ck(a['TotalTriangles']==tot,'actual author triangles');rows=[r for r in plan['Rows']if r['Kind']in kinds];src={r['Id']:r for r in a['ActualRows']};cent=t.mean(axis=1);used=np.zeros(len(t),dtype=bool);facts=[];xz=np.unique(p[:,[0,2]].round(5),axis=0);ins,dd=polygon(xz);ck(ins.all() and dd.min()>=.10,(name,'actual vertex outside exact canonical polygon',dd.min()));allXZ.extend(xz.tolist())
  for r in rows:
   id=r['Id'];x,z=r['X'],r['Z'];rx,rz=r['HalfExtent'];i=(abs(cent[:,0]-x)<=rx+.003)&(abs(cent[:,2]-z)<=rz+.003);ck(i.any() and not np.any(used&i),(name,id,'actual unique triangle row coverage'));used|=i;tr=t[i];names=[nn[j]for j in np.flatnonzero(i)];lo=tr.min(axis=(0,1));hi=tr.max(axis=(0,1));ck(lo[0]>=x-rx-.003 and hi[0]<=x+rx+.003 and lo[2]>=z-rz-.003 and hi[2]<=z+rz+.003,(name,id,'actual entire triangle inside safe row'));ck(np.max(abs(np.array([lo,hi])-np.array(src[id]['ActualArtistBoundsRuntimeXYZ'])))<.001,(name,id,'actual bounds match artist'))
   c=0;gap=0
   for q in np.unique(tr.reshape(-1,3).round(5),axis=0):
    xx,yy,zz=map(float,q);h=yhit(tree,xx,zz,.085,-1);ck(h is not None,(name,id,'actual old physical land support at raw vertex',q));c+=1
    if r['Kind']=='SandPatch':g=yy-h;ck(-.001<=g<=.020,(id,'sand exactly lies directly on old grade',g));gap=max(gap,g)
   ck(lo[1]<=.017 and hi[1]<8,(id,'actual seated low or plant geometry',lo,hi));counts+=c
   for rk,rr in rs:ck(not aabb_hits(tr,names,[rr[0],-.1,rr[1]],[rr[2],10,rr[3]]),(name,id,'actual private/shop/harbor reserve intrusion',rk))
   if r['Kind']!='SandPatch':
    hi2=hi+.01;lo2=lo-.01;lo2[1]=.13
    if hi2[1]>=lo2[1]:
     h=aabb_hits(base,bn,lo2,hi2);hits=[]
     if h:
      # Broad AABB false positives are resolved by actual BVH triangle intersection.
      bt=base[[k for k,_ in h]];hits=bvh_from_tris(tr).overlap(bvh_from_tris(bt))
     if hits:issues.append({'Family':name,'Row':id,'ExactOldTerrainTrianglePairs':len(hits),'ExactOldCandidateNames':list(sorted({n for k,n in h}))})
     raisedChecks+=1
     for tag,ta,na,(blo,bhi) in scene:
      if np.any(blo>hi2)or np.any(bhi<lo2):continue
      h=aabb_hits(ta,na,lo2,hi2)
      if h:
       hits=bvh_from_tris(tr).overlap(bvh_from_tris(ta[[k for k,_ in h]]))
       if hits:issues.append({'Family':name,'Row':id,'ExactPriorPlacedModelTrianglePairs':len(hits),'Model':tag})
      nativeChecks+=1
   rc=0
   for row in routes:
    for aa,bb in zip(row['Points'],row['Points'][1:]):
     h=sweep(tr,names,aa,bb,row['HalfWidth']);ck(not h,(name,id,row['Id'],'actual continuous source route hit',h[:5]));rc+=1
   routeChecks+=rc;facts.append({'Id':id,'ActualRawBoundsXYZ':[lo.tolist(),hi.tolist()],'ActualGroundSupportVertexTests':c,'ActualContinuousRouteSweeps':rc,'ActualMaxSandGradeOffset':gap})
  ck(used.all(),'all source triangles assigned to tested row');allRows.append({'Family':key,'Tier':suffix or'Near','ActualRawSHA256':sha(f),'ActualTriangleCount':tot,'MaximumMeshTriangles':mx,'ActualMeshLeaves':n,'ActualXZVertexMinimumLandEdgeMargin':float(dd.min()),'ActualRows':facts})
if issues:
 (P/'reports'/'ACTUAL_UNRESOLVED_OLD_PROP_INTERSECTIONS.json').write_text(json.dumps(issues,indent=2)+'\n');raise AssertionError(issues)
xz=np.unique(np.asarray(allXZ).round(5),axis=0);(P/'reports'/'actual_raw_land_xz_checkpoints.json').write_text(json.dumps(xz.tolist(),separators=(',',':'))+'\n')
res={'Schema':'TempestTideOrganicShorelineFreshActualGeometryProofV1','ExactOriginalNativeWorldConfigSHA256':plan['ExactCanonicalWorldConfigSHA256'],'ExactOrganicPlanSHA256':sha(P/'ORGANIC_SHORELINE_EXACT_PLAN.json'),'ExactPreviousCommonAssemblyManifestSHA256':sha(M/'reports/ACTUAL_COMMON_PUBLIC_MARKET_ASSEMBLY_MANIFEST.json'),'Checks':C,'IndependentlyReimportedNearLODEditionCounts':len(allRows),'ActualRawGroundSupportVertexTests':counts,'ActualContinuousExistingRoutesSwept':routeChecks,'ActualRaisedRowOldTerrainOcclusionChecks':raisedChecks,'ActualNearbyOriginalPlacedNativeArtChecks':nativeChecks,'ActualUniqueLandXZPoints':len(xz),'ExactCanonicalLandShapeNoExtension':True,'NoPrivatePlotOrShopHarborIntrusion':True,'NoNewNativeColliderOrRuntimeAuthority':True,'NativeActivation':False,'ActualModelVariants':allRows};(P/'reports'/'ACTUAL_ORGANIC_SHORELINE_FRESH_PROOF.json').write_text(json.dumps(res,indent=2)+'\n');print('ORGANIC_FRESH_PROOF',C,counts,routeChecks,raisedChecks,nativeChecks,len(xz),flush=True)
