"""Resolve specific conservative whole-leaf OBB uncertainties using actual
connected component geometry, never fake proxy colliders or skip true hits."""
from build_latest_majestic_geometry import *
from scipy.spatial import ConvexHull
from scipy.sparse import coo_matrix
from scipy.sparse.csgraph import connected_components
from scipy.optimize import linprog
G=read(O/'LatestColossalMajesticActualGeometry.json');C=read(O/'LatestColossalMajesticActualCanonicalAndConvexProbe.json');qby={q['Id']:q for q in G['Placements']};cby={q['Id']:q for q in C['Candidates']};sources={(s['Key'],s['Tier']):s for s in G['Sources']};plan=read(S/'terrain_plan.json')
def pdist(p,a,b):
 d=b-a;t=np.clip(np.dot(p-a,d)/max(1e-10,np.dot(d,d)),0,1);return float(np.linalg.norm(p-(a+t*d)))
def cross(a,b):return float(a[0]*b[1]-a[1]*b[0])
def seg_cross(a,b,c,d):
 return cross(b-a,c-a)*cross(b-a,d-a)<=0 and cross(d-c,a-c)*cross(d-c,b-c)<=0 and np.all(np.maximum(a,b)>=np.minimum(c,d))and np.all(np.maximum(c,d)>=np.minimum(a,b))
def segpoly(a,b,p):
 if any(seg_cross(a,b,c,d)for c,d in zip(p,np.roll(p,-1,axis=0))):return 0.
 if all(cross(d-c,a-c)>=-1e-9 for c,d in zip(p,np.roll(p,-1,axis=0))):return 0.
 return min(*[pdist(c,a,b)for c in p],*[pdist(k,c,d)for k in (a,b)for c,d in zip(p,np.roll(p,-1,axis=0))])
def connected(tris):
 flat=tris.reshape(-1,3);uniq,idx,inv=np.unique(np.round(flat,5),axis=0,return_index=True,return_inverse=True);inv=inv.reshape(-1,3)
 a=inv[:,[0,1,2]].ravel();b=inv[:,[1,2,0]].ravel();n,lab=connected_components(coo_matrix((np.ones(len(a)),(a,b)),shape=(len(uniq),len(uniq))).tocsr(),directed=False)
 for i in range(n):
  ids=np.where(lab[inv[:,0]]==i)[0];v=np.unique(flat[ids[:,None]*3+np.arange(3)].reshape(-1,3),axis=0)
  yield tris[ids],v

def clip_triangle(t,planes):
 poly=list(t)
 for n,d in zip(planes[:,:3],planes[:,3]):
  if not poly:return False
  nxt=[];a=poly[-1];da=float(n@a+d)
  for b in poly:
   db=float(n@b+d);ia=da<=1e-7;ib=db<=1e-7
   if ia!=ib:nxt.append(a+(b-a)*np.clip(da/(da-db),0,1))
   if ib:nxt.append(b)
   a,da=b,db
  poly=nxt
 return bool(poly)

def overlap(a,b):return np.all(a[1]>=b[0])and np.all(b[1]>=a[0])
def proof(pid,targets):
 q=qby[pid];results=[];p=np.asarray(q['Position']);r=rot(q['YawDeg']);scale=q['Scale']
 for tier in ('Near','LOD1'):
  s=sources[q['Template'],tier];f=ROOT/s['Path'];assert sha(f)==s['SHA256'];leaves=glb(f)
  for target,pts,pad in targets:
   points=np.asarray(pts);h=ConvexHull(points);planes=h.equations.copy();planes[:,3]-=pad
   qb=np.array([points.min(0)-pad,points.max(0)+pad]);cnt=0;near=0;hulls=0;actual=[];uncertain=[];msep=None
   for name,v,t in leaves:
    t=t@r.T*scale+p
    if not overlap(np.array([t.reshape(-1,3).min(0),t.reshape(-1,3).max(0)]),qb):continue
    for k,(tc,vc)in enumerate(connected(t)):
     cnt+=1;bounds=np.array([vc.min(0),vc.max(0)]);
     if not overlap(bounds,qb):continue
     near+=1
     # Convex component SAT via exact halfspace feasibility LP. Positive
     # common normalized facet slack separates full art component hull and
     # actual Stage1 convex / protected full spawn box. No coarse hull used
     # for gameplay; only conservative source proof.
     if len(vc)>=4 and np.linalg.matrix_rank(vc-vc.mean(0))>=3:
      hc=ConvexHull(vc);allplanes=np.concatenate((planes,hc.equations));res=linprog([0,0,0,1],A_ub=np.column_stack((allplanes[:,:3],-np.ones(len(allplanes)))),b_ub=-allplanes[:,3],bounds=[(None,None)]*4,method='highs');assert res.success,res.message
      sep=float(res.fun);msep=sep if msep is None else min(msep,sep)
      if sep>1e-7:continue
      hulls+=1
     else:sep=None
     ids=np.where(np.all(tc.max(1)>=qb[0],axis=1)&np.all(tc.min(1)<=qb[1],axis=1))[0]
     ys=[int(i)for i in ids if clip_triangle(tc[i],planes)]
     if ys:actual.append({'Mesh':name,'Component':k,'TrianglesIntersecting':len(ys),'FirstHitWorld':tc[ys[0]].tolist(),'ConvexFacetSlack':sep})
     elif sep is not None and sep<=1e-7:uncertain.append({'Mesh':name,'Component':k,'ConvexFacetSlack':sep,'SolidContainmentUnresolved':True})
   results.append({'Id':pid,'Tier':tier,'Target':target,'WeldedConnectedComponents':cnt,'BroadCandidates':near,'HullPossibleOverlap':hulls,'MinimumFacetSlack':msep,'ActualTriangleIntersections':actual,'PotentialSolidContainmentOnly':uncertain,'CertifiedFullComponentsSeparated':not actual and not uncertain})
 return results
z=next(s for s in C['Spawns']if s['Id']=='ZebraRootEast01');p=np.asarray(z['Position']);rr=z['SafeRadius'];todo=proof('MajesticHero_06',[(z['Id'],corners([p-rr,p+rr]),0.)])
# Exact actual projected silhouette vs reserved whole corridor.
q=qby['MajesticHero_06'];p=np.asarray(q['Position']);r=rot(q['YawDeg']);poly=np.asarray(q['LocalHorizontalHull'])@r[np.ix_([0,2],[0,2])].T+p[[0,2]];near=min((segpoly(np.asarray(a),np.asarray(b),poly)-c['HalfWidth'],c['Name'],i+1)for c in plan['ProtectedCorridors'] for i,(a,b) in enumerate(zip(c['Points'],c['Points'][1:])))
for c in cby['MajesticHero_12']['Stage1QuantizedNearComponents']:
 todo+=proof('MajesticHero_12',[(c['Component'],c['Vertices'],.012)])
f=O/'LatestColossalMajesticSpecificActualComponentProof.json';f.write_text(json.dumps({'SourceOnly':True,'NativeVerified':False,'ExactWholePlanSHA256':G['ExactWholePlanSHA256'],'ExactRootspireCorridorGap':list(near),'Results':todo},indent=2)+'\n');print('exact raw corridor',near,'sha',sha(f));
for x in todo:print(x['Id'],x['Tier'],x['Target'],'components',x['WeldedConnectedComponents'],x['BroadCandidates'],'hull possible',x['HullPossibleOverlap'],'actual hit',len(x['ActualTriangleIntersections']),'contain uncertainty',len(x['PotentialSolidContainmentOnly']),'gap',x['MinimumFacetSlack'])
