"""Fresh actual compiled GLB reimport native source route/plot/shore proof.
No Roblox native activation, no changes to world authority."""
import bpy,math,json,struct,hashlib,sys
from pathlib import Path
import numpy as np
from mathutils import Vector
from mathutils.bvhtree import BVHTree
P=Path(__file__).resolve().parent.parent
sys.path.insert(0,str(P/'source'))
from island_geometry_proof_lib import fresh,aabb_hits,tri_aabb_hit,bvh_from_tris,yhit
plan=json.loads((P/'VILLAGE_LAYOUT_SOURCE_PLAN.json').read_text())
C=0
def ck(v,msg):
 global C;C+=1
 if not v:raise AssertionError(msg)
def binary(f):
 b=f.read_bytes();magic,ver,length=struct.unpack_from('<4sII',b)
 ck(magic==b'glTF'and ver==2 and length==len(b),'GLB header')
 p=12;j=None;bin=None
 while p<len(b):
  n,t=struct.unpack_from('<II',b,p);p+=8;v=b[p:p+n];p+=n
  if t==0x4e4f534a:j=json.loads(v)
  elif t==0x004e4942:bin=v
 ck(j and bin and all('uri'not in v for v in j['buffers']),'actual embedded mesh data')
 sums=[]
 for m in j['meshes']:
  s=0
  for prim in m['primitives']:
   ck(prim.get('mode',4)==4,'triangle primitive')
   c=j['accessors'][prim['indices']]['count'] if'indices'in prim else j['accessors'][prim['attributes']['POSITION']]['count']
   ck(c%3==0,'indexed tri count');s+=c//3
  ck(s<20000,'User per individual actual mesh triangle cap');sums.append(s)
 return dict(SHA256=hashlib.sha256(b).hexdigest(),Bytes=len(b),Triangles=sum(sums),Meshes=len(sums),MaxMeshTriangles=max(sums))
def sweep(tri,names,aa,bb,width):
 a=np.array([aa[0],.15,aa[1]]);b=np.array([bb[0],.15,bb[1]])
 d=b-a;L=math.hypot(d[0],d[2]);e=np.array([1.,0.,0.])if L<1e-7 else d/L
 basis=np.stack((e,np.array([0.,1.,0.]),np.array([-e[2],0,e[0]])),axis=1)
 c=(a+b)/2;c[1]=3.25;h=np.array([L/2+width,3.1,width]);ext=np.abs(basis)@h
 lo=c-ext;hi=c+ext
 keep=np.flatnonzero(np.all(tri.max(axis=1)>=lo-1e-7,axis=1)&np.all(tri.min(axis=1)<=hi+1e-7,axis=1))
 return [(int(i),names[i])for i in keep if tri_aabb_hit((tri[i]-c)@basis,h)]
out={};outlines=[]
# Old exact selected compatible outline, extracted from inspected author
# source shape, remains the same underlying analytic physical footprint.
for suffix in ('','_LOD1'):
 name='StormglassIslandBase'+suffix;f=P/'models'/(name+'.glb')
 info=binary(f);tri,names,points=fresh(f);ck(info['Triangles']==len(tri),'fresh actual triangle count')
 info['FreshBoundsRobloxXYZ']=[points.min(axis=0).tolist(),points.max(axis=0).tolist()]
 author=json.loads((P/'reports'/(name+'_authored.json')).read_text());outline=author['ExactCanonicalOutlineXZ'];outlines.append(outline)
 for x,z in outline:
  want=np.array([x,0,z]);err=float(np.linalg.norm(points-want,axis=1).min());ck(err<.001,'actual exact canonical shoreline point '+str((x,z,err)))
 floor=tri[(np.min(tri[:,:,1],axis=1)>=-.005)&(np.max(tri[:,:,1],axis=1)<=.065)]
 tree=bvh_from_tris(floor);floorRays=0;minY=10;maxY=-10
 for x in np.linspace(-125,125,126):
  for z in np.linspace(-101,101,102):
   # Edge exact native support: cast lightly inset from precise boundary
   # to avoid numerical edge ray ambiguity.
   if abs(x)==125:x=math.copysign(124.998,x)
   if abs(z)==101:z=math.copysign(100.998,z)
   hit=yhit(tree,float(x),float(z),.085,-1)
   ck(hit is not None and -.002<=hit<=.066,'actual ground coverage '+str((x,z,hit)))
   minY=min(minY,hit);maxY=max(maxY,hit);floorRays+=1
 info['ActualNativeCoreSupportRays']=floorRays;info['FloorVisualYRange']=[minY,maxY]
 # Each non-floor visual triangle must stay out of private plot volume
 # and both existing service/launch reserves.
 reserves=[(p['Id'],p['XZ'])for p in plan['Plots']]+[('ExistingCompactShops',plan['ShopReservedXZ']),('ExistingHarbor',plan['HarborReservedXZ'])]
 conflicts=[]
 for id,b in reserves:
  h=aabb_hits(tri,names,[b[0],.13,b[1]],[b[2],15,b[3]])
  if h:conflicts.append({'Reserve':id,'Hits':len(h),'Meshes':sorted(set(x[1]for x in h))})
 info['PrivateAndHubReserveConflicts']=conflicts
 ck(not conflicts,'actual private/hub reserve conflict '+str(conflicts))
 issues=[];sweeps=0
 for r in plan['Routes']:
  for a,b in zip(r['Points'],r['Points'][1:]):
   h=sweep(tri,names,a,b,r['HalfWidth']);sweeps+=1
   if h:issues.append({'Route':r['Id'],'Hits':len(h),'Meshes':sorted(set(x[1]for x in h))})
 info['ExactContinuousRouteSweeps']=sweeps;info['RouteConflicts']=issues;ck(not issues,'real continuous route hits '+str(issues))
 for m in plan['Merchants']:
  x,z=m['Stand'];h=aabb_hits(tri,names,[x-1.85,.15,z-1.85],[x+1.85,6.55,z+1.85]);ck(not h,'actual standing merchant zone '+m['Id'])
 # Existing canonical lamps and benches, retained separate approved art.
 existing=[]
 for x in(-102,-64,-25,25,64,102):
  for z in(-11.8,11.8):existing.append((x,z,1.0,1.52,6.0))
 for z in(-8.4,8.4):existing.append((-104,z,2.60,1.15,2.0))
 for x,z,rx,rz,H in existing:
  hits=aabb_hits(tri,names,[x-rx,.13,z-rz],[x+rx,H,z+rz]);ck(not hits,'existing actual prop footprint '+str((x,z,hits[:3])))
 info['ExistingNativeLandscapeReservations']=len(existing)
 # Actual overhead decoration geometry above protected avatar envelope:
 # two strings span only source clear central route, no lower flags.
 minima=[]
 for string in plan['OverheadDecorativeStrings']:
  x=string['X'];lo=np.array([x-.40,2,-7.5]);hi=np.array([x+.40,10,7.5])
  mask=np.all(tri.max(axis=1)>=lo,axis=1)&np.all(tri.min(axis=1)<=hi,axis=1)&(tri[:,:,1].min(axis=1)>2)
  selected=tri[mask];ck(len(selected)>0,'genuine overhead geometry required')
  y=float(selected[:,:,1].min());ck(y>=6.65,'actual elevated decorative clearance '+str((string,y)));minima.append(y)
 info['ActualOverheadStringMinimumY']=minima
 # Genuine shaded pergola roof coverage, not a random empty framework.
 alltree=bvh_from_tris(tri);roofRays=0;minimum=20
 for prop in plan['DecorativeProps']:
  if prop['Kind']not in('PergolaWest','PergolaEast'):continue
  found=0;total=0
  for xx in np.linspace(prop['X']-2.3,prop['X']+2.3,7):
   for zz in np.linspace(prop['Z']-1.7,prop['Z']+1.7,7):
    h=yhit(alltree,xx,zz,6.36,1);total+=1
    if h is not None and h<=8.3:
     ck(h>=6.40,'actual shade underside clear '+str((xx,zz,h)));found+=1;minimum=min(minimum,h)
  ck(found/total>=.90,'actual substantial shaded structure '+str((prop['Id'],found,total)));roofRays+=found
 info['ActualPergolaRoofRays']=roofRays;info['MinActualPergolaUndersideY']=minimum
 out[name]=info;print('PASS',name,info['Triangles'],info['MaxMeshTriangles'],floorRays,sweeps,flush=True)
ck(outlines[0]==outlines[1],'exact near/LOD original shoreline same')
res={'Schema':'HomelyIslandActualGLBAndRouteProofV1','Checks':C,'PlanSHA256':hashlib.sha256((P/'VILLAGE_LAYOUT_SOURCE_PLAN.json').read_bytes()).hexdigest(),'NativeStudioTested':False,'Models':out}
(P/'reports'/'ISLAND_ACTUAL_FRESH_GEOMETRY_ROUTE_PROOF.json').write_text(json.dumps(res,indent=2)+'\n');print('TOTAL',C,flush=True)
