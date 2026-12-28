"""Independent actual visible geometry acceptance: bought support contacts,
roof seam/clearance, true dry routes and open/closed portal geometry. No
native collider activation; all meshes inspected in actual Blender master."""
import bpy,sys,json,math,hashlib
from pathlib import Path
from mathutils import Vector
from mathutils.bvhtree import BVHTree
sys.path.insert(0,str(Path(__file__).resolve().parent))
from roof_contract import *
A=sys.argv[sys.argv.index('--')+1:];T=A[0];SUF='_LOD1'if T=='LOD1'else ''
BPATH=ROOT/'delivery'/('UnifiedModernAquariumShell'+SUF+'.blend');ledger=json.loads((ROOT/'reports'/('UNIFIED_SHELL_'+T+'_ACTUAL_MODEL_LEDGER.json')).read_text());assert sha(BPATH)==ledger['MasterBlendSHA256']
bpy.ops.wm.open_mainfile(filepath=str(BPATH));sc=bpy.context.scene;obs={o.get('PieceId'):o for o in sc.objects if 'PieceId'in o};assert set(obs)==set(OWN)
ROWS=ledger['Rows'];VV={};TR={};BB={};BV={};checks=0
def pdata(v):return (v.x,v.z,-v.y)
def get(o):
 o.data.calc_loop_triangles();v=[pdata(o.matrix_world@q.co)for q in o.data.vertices];f=[tuple(t.vertices)for t in o.data.loop_triangles]
 bb=[[min(p[i]for p in v)for i in range(3)],[max(p[i]for p in v)for i in range(3)]]
 return v,f,bb,BVHTree.FromPolygons([Vector(p)for p in v],f,all_triangles=True,epsilon=.00001)
for k,o in obs.items():
 VV[k],TR[k],BB[k],BV[k]=get(o);rr=ROWS[k];expected=rr.get('ActualOpenPlotBoundsXYZ',rr['ActualPlotBoundsXYZ'])
 assert max(abs(a-b)for x,y in zip(BB[k],expected)for a,b in zip(x,y))<.000025,(k,BB[k],expected)
 assert len(TR[k])==rr['SourceTriangles'] and len(TR[k])<20000
 checks+=2
def contact(a,b):
 # Real surface intersections plus zero/near distance where deliberately
 # fitted coincident roof edge faces touch rather than penetrate.
 n=len(BV[a].overlap(BV[b]))
 # Contact can also be a real contained/intersecting mesh vertex.
 d=min(min(BV[b].find_nearest(Vector(v))[3] for v in VV[a]),min(BV[a].find_nearest(Vector(v))[3] for v in VV[b]))
 return {'TriangleIntersections':n,'ActualMinVertexToOtherSurface':d,'Contact':bool(n)or d<.004}
contacts=[]
def test(a,b,role):
 global checks
 c=contact(a,b);checks+=1;assert c['Contact'],(a,b,role,c)
 contacts.append({'A':a,'B':b,'Reason':role,**c})
# Every solid frame, pane and roof cladding actually touches a previously
# bought structural piece. Floor contacts remain checked independently from
# the real floor manifest; no free decorative columns.
for s in W:
 beam=s['Id']+':HeaderBeam';pane=s['PurchaseIds'][-1]
 for post in s['PostIds']:test(beam,post,'Wall beam physically seated on paid post')
 test(pane,beam,'Paid pane seated in bought header')
 for post in s['PostIds']:test(pane,post,'Paid pane physically touches side post')
for b in J['ConstructionBays']:
 id=b['BayId'];frame=id+':RoofFrame';roofid=id+':RoofSection';req=ledger['ProposedMeasuredSupportDependencies'][frame]['CandidateDirectSupportHeaderOrPortal'];test(frame,req,'Measured added purchase prerequisite prevents floating canopy')
 test(roofid,frame,'Paid roof cladding genuinely rests on its separately bought frame')
 # actual geometry minimum, over full bay not only center.
 mn=BB[frame][0][1];assert mn>=J['Rooms'][b['Room']]['RoofUndersideMin']-.00002,(id,mn)
 # Exact midpoint height, real roof patch local not extrapolated illustration.
 x,z,X,Z=b['Rect'];mx=(x+X)/2;mz=(z+Z)/2
 assert min(abs(v[0]-mx)+abs(v[2]-mz)+abs(v[1]-roof(mx,mz))for v in VV[roofid])<.00003
 checks+=2
# Actual roof panel edge vertices at all shared boundaries. Same global
# stations ensure seam coincidence for every material/LOD variant.
seams=[];bays=J['ConstructionBays']
for i,a in enumerate(bays):
 x,z,X,Z=a['Rect'];ka=a['BayId']+':RoofSection'
 for b in bays[i+1:]:
  y,w,Y,W0=b['Rect'];kb=b['BayId']+':RoofSection'
  if abs(X-y)<1e-7 or abs(Y-x)<1e-7:
   axis=0;fixed=X if abs(X-y)<1e-7 else x;lo=max(z,w);hi=min(Z,W0)
  elif abs(Z-w)<1e-7 or abs(W0-z)<1e-7:
   axis=2;fixed=Z if abs(Z-w)<1e-7 else z;lo=max(x,y);hi=min(X,Y)
  else:continue
  if hi-lo<1e-6:continue
  other=2 if axis==0 else 0
  def edge(k):
   return {(round(v[other],4),round(v[1],4))for v in VV[k] if abs(v[axis]-fixed)<.000025 and lo-.000025<=v[other]<=hi+.000025}
  aa=edge(ka);bb=edge(kb)
  assert aa and bb and len(aa)==len(bb),(ka,kb,len(aa),len(bb))
  # Blender float error may round one side by 1e-4 at a shared coordinate.
  delta=max(max(min(max(abs(p[0]-q[0]),abs(p[1]-q[1]))for q in bb)for p in aa),max(min(max(abs(p[0]-q[0]),abs(p[1]-q[1]))for q in aa)for p in bb))
  assert delta<=.00012,(ka,kb,delta)
  seams.append({'A':ka,'B':kb,'ActualBoundaryCoordinate':fixed,'Axis':axis,'SharedVertexCount':len(aa),'MaxDelta':delta});checks+=len(aa)
# Actual opening: show no shell/leaf faces in true avatar aperture beneath
# header. Full leaves can be opened by eventual real authority only.
portals=[]
for d in D:
 pid='Portal:'+d['Id'];fr=pid+':Frame';x,z=d['Center'];axis=d['Axis'];W0=d['Width'];H=d.get('Height',6.4);u=0 if axis=='h'else 2;cu=x if axis=='h'else z
 for f in TR[fr]:
  v=[VV[fr][i]for i in f]
  if min(q[1]for q in v)<H+.10-.00002:
   # A lower jamb face can only be on its true outer side.
   mn=min(q[u]for q in v);mx=max(q[u]for q in v)
   assert mx<=cu-W0/2+.00003 or mn>=cu+W0/2-.00003,(fr,v)
   checks+=1
 row={'Portal':d['Id'],'ActualClearWidth':ROWS[fr]['ActualClearWidth'],'Height':H,'OpenLeafContacts':[],'ClosedLeafContacts':[]}
 for side in ('Left','Right'):
  k=pid+':'+side+'DoorLeaf';rr=ROWS[k];a,b=BB[k]
  if rr['VisualOnlyOpenMode']=='VerticalSliding':assert a[1]>=H+.10 and b[1]<min(roof(xx,zz)-FRAME_DROP for xx in(a[0],b[0])for zz in(a[2],b[2]))
  else:assert b[u]<=cu-W0/2+.00003 or a[u]>=cu+W0/2-.00003
  c=contact(k,fr);assert c['Contact'],('open leaf visually unseated',k,c);row['OpenLeafContacts'].append(c);checks+=2
  # Check actual neutral closed geometry derived from exactly known pure
  # source transform; no interpolation or use of secret native IDs.
  de=rr['ActualOpenDeltaPlotXYZ'];orig=VV[k];oldb=BV[k];VV[k]=[tuple(q[i]-de[i]for i in range(3))for q in orig];BV[k]=BVHTree.FromPolygons([Vector(v)for v in VV[k]],TR[k],all_triangles=True,epsilon=.00001)
  c=contact(k,fr);assert c['Contact'],('closed leaf visually unseated',k,c);VV[k]=orig;BV[k]=oldb;row['ClosedLeafContacts'].append(c);checks+=1
 portals.append(row)
# Whole actual low mesh geometry bounds, exact continuous horizontal segment
# clearance for every published design route from owner apron and all tank
# inspection branches. A vertical face projected to a segment remains solid
# even if its projected triangle area is zero. Conservative overprojection
# of all triangles intersecting body-height interval ensures no missed hit.
def pd(p,a,b):
 dx=b[0]-a[0];dy=b[1]-a[1];ll=dx*dx+dy*dy;t=0 if ll<1e-15 else max(0,min(1,((p[0]-a[0])*dx+(p[1]-a[1])*dy)/ll));return math.hypot(p[0]-a[0]-t*dx,p[1]-a[1]-t*dy)
def orient(a,b,c):return (b[0]-a[0])*(c[1]-a[1])-(b[1]-a[1])*(c[0]-a[0])
def sd(a,b,c,d):
 if max(min(a[0],b[0]),min(c[0],d[0]))<=min(max(a[0],b[0]),max(c[0],d[0]))+1e-10 and max(min(a[1],b[1]),min(c[1],d[1]))<=min(max(a[1],b[1]),max(c[1],d[1]))+1e-10 and orient(a,b,c)*orient(a,b,d)<=1e-12 and orient(c,d,a)*orient(c,d,b)<=1e-12:return 0
 return min(pd(a,c,d),pd(b,c,d),pd(c,a,b),pd(d,a,b))
def tri_dist(a,b,t):
 area=orient(t[0],t[1],t[2])
 if abs(area)>1e-10:
  for p in(a,b):
   v=[orient(t[i],t[(i+1)%3],p)for i in range(3)]
   if min(v)>=-1e-9 or max(v)<=1e-9:return 0
 return min(sd(a,b,t[i],t[(i+1)%3])for i in range(3))
tri=[]
for k,v in VV.items():
 if BB[k][0][1]>3.8:continue
 for f in TR[k]:
  a=[v[i]for i in f]
  if min(q[1]for q in a)>3.8 or max(q[1]for q in a)<.10:continue
  u=[(q[0],q[2])for q in a];bb=(min(p[0]for p in u),min(p[1]for p in u),max(p[0]for p in u),max(p[1]for p in u));tri.append((k,u,bb))
R=math.sqrt(2)*.9;routes={};triChecks=0
for name,rr in J['Routes'].items():
 worst=10.;limit=None
 for i,(a,b)in enumerate(zip(rr,rr[1:])):
  # Bounding conservative prune; still exact within all 10 stud candidates.
  for k,t,box in tri:
   if min(a[0],b[0])-worst>box[2] or max(a[0],b[0])+worst<box[0] or min(a[1],b[1])-worst>box[3] or max(a[1],b[1])+worst<box[1]:continue
   d=tri_dist(a,b,t);triChecks+=1
   if d<worst:worst=d;limit=(k,i)
 assert worst>R+.04,(name,worst,limit)
 routes[name]={'ActualShellClearance':worst,'BodyRadius':R,'RemainingReserve':worst-R,'ActualLimitingPieceAndSegment':limit}
# Exact DAG supplement closure. Roof is never free or available while its
# actual support parent has not been purchased. Keep existing paid IDs.
def reqall(k):return list(P[k]['RequiresAll'])+ledger['ProposedMeasuredSupportDependencies'].get(k,{}).get('AddRequiresAll',[])
def closure(seed):
 p=set(seed);queue=list(p)
 while queue:
  k=queue.pop();deps=reqall(k)
  for g in P[k]['RequiresAnyGroups']:
   if not p.intersection(g):deps.append(g[0])
  for d in deps:
   if d not in p:p.add(d);queue.append(d)
 return p
private=closure(C['StarterCoreRequired']);public=closure(C['StarterPublicCoreRequired'])
assert private==set(C['StarterCoreRequired']) and len(private)==27
out={'Tier':T,'ActualMasterBlendSHA256':sha(BPATH),'ExactPieceCatalogueSHA256':sha(PIECES_PATH),'ActualSourceMeshes':len(obs),'ActualSourceTriangles':sum(len(a)for a in TR.values()),'ActualMaximumMeshTriangles':max(len(v)for v in TR.values()),'SourceChecks':checks+triChecks,'ActualGeometrySupportContacts':contacts,'RoofSeamPairs':seams,'ActualDoorProof':portals,'ActualContinuousDryShellRoutes':routes,'ActualLowTriangleChecks':triChecks,'PrivateCoreClosureCountUnchanged':len(private),'PriorPublicCoreCount':len(C['StarterPublicCoreRequired']),'PublicCoreWithProposedSupportClosureCount':len(public),'PublicCoreNewNeededIds':sorted(public-set(C['StarterPublicCoreRequired'])),'PublicCoreActualClosure':sorted(public),'NoNewAuthorityOrPrice':True,'NativeVerified':False}
(ROOT/'reports'/('UNIFIED_SHELL_'+T+'_ACTUAL_GEOMETRY_PROOF.json')).write_text(json.dumps(out,indent=2)+'\n')
print('AQUARIUM ACTUAL SHELL PROOF',T,'checks',checks+triChecks,'supports',len(contacts),'seams',len(seams),'routes',len(routes),'min reserve',min(v['RemainingReserve']for v in routes.values()),'private',len(private),'public',len(public),flush=True)
