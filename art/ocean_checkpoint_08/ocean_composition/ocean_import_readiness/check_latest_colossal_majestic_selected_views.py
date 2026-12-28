"""Independent selected actual view full actor physics/art sweep and camera clearance."""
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
geom=read(O/'LatestColossalMajesticActualGeometry.json');vv=read(S/'majestic_review_views_final_candidate.json');canon=read(O/'LatestColossalMajesticSelectedViewCanonical.json');assert sha(S/'majestic_review_views_final_candidate.json')=='e89e2d26d7746b41d08fb362d03e8f85126cf1a234a87711014c303433fea0a2';assert geom['ExactWholePlanSHA256']==vv['WholeArtPlacementSHA256']==canon['ExactWholePlanSHA256']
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
from build_latest_majestic_geometry import glb
out={'SourceOnly':True,'NativeVerified':False,'ExactWholePlanSHA256':geom['ExactWholePlanSHA256'],'ExactViewSHA256':sha(S/'majestic_review_views_final_candidate.json'),'ActualCanonicalViewSHA256':sha(O/'LatestColossalMajesticSelectedViewCanonical.json'),'ActualGeometrySHA256':sha(O/'LatestColossalMajesticActualGeometry.json'),'Checks':0,'Findings':[],'Views':[]}
def ck(ok,id,detail=None):
 out['Checks']+=1
 if not ok:out['Findings'].append({'Id':id,'Detail':detail})
# Ray fixture against exact raw visual triangles only if conservative bounds
# intersect. A clear camera path does not depend on art's alpha material.
source={(x['Key'],x['Tier']):x for x in geom['Sources']};cache={}
def triangle_data(q,tier):
 k=q['Template'],tier
 if k not in cache:
  item=source[k];p=ROOT/item['Path'];assert sha(p)==item['SHA256'];cache[k]=np.concatenate([t for _,_,t in glb(p)])
 return cache[k]*q['Scale'] # local, actual source scene geometry

def ray_hit(tri,a,b):
 d=b-a;v0=tri[:,0];e1=tri[:,1]-v0;e2=tri[:,2]-v0;h=np.cross(d,e2);det=np.einsum('ij,ij->i',e1,h);iv=np.abs(det)>1e-12;f=np.divide(1.,det,out=np.zeros_like(det),where=iv);s=a-v0;u=f*np.einsum('ij,ij->i',s,h);w=np.cross(s,e1);v=f*np.einsum('j,ij->i',d,w);t=f*np.einsum('ij,ij->i',e2,w);ok=iv&(u>=-1e-8)&(v>=-1e-8)&(u+v<=1+1e-8)&(t>=1e-7)&(t<=1-1e-7)
 return float(t[ok].min())if ok.any()else None

def clear_ray(a,b,exclude=None):
 a,b=np.asarray(a),np.asarray(b);res=[]
 for q in Q:
  if q['Id']==exclude:continue
  x,y=local(q,a),local(q,b)
  for vv in q['Variants']:
   ll,hh=np.asarray(vv['LocalBounds'])
   if not segbox(x,y,ll,hh):continue
   h=ray_hit(triangle_data(q,vv['Tier']),x,y)
   if h is not None:res.append([q['Id'],vv['Tier'],h])
 return res
for view,p in zip(vv['Views'],canon['Views']):
 id=view['Name'];assert id==p['View'];actor=p['Actor'];cam=p['Camera'];h=p['Half'];actorhits=all_hits(actor,actor,h);ck(p['ActorLegal']and not actorhits,id+'/ActualActorHull',actorhits)
 edges=[]
 for e in p['Edges']:
  hits=all_hits(e['From'],e['To'],h);ck(e['Stage1Legal']and not hits,id+'/ExactDeclaredApproach',hits);edges.append({'Stage1Legal':e['Stage1Legal'],'ArtHullHits':hits,'From':e['From'],'To':e['To']})
 ca=clear_ray(actor,cam);ck(p['CameraWaterSegmentLegal']and not ca,id+'/ActualActorCameraTether',ca)
 # Independent ray sample toward exact source primary object near geometry,
 # actual triangle centroids, no guessed actor or hero. This checks only the
 # current 118 new/retained authored model set; author's complete assembled
 # asset/terrain scene visibility proof remains separate (same exact view).
 proof=(view.get('ActualArtRayProof') or {}).get('Primary',{});primary=proof.get('Id',view.get('ExactOptionalIndependentSchoolView'));q=next(x for x in Q if x['Id']==primary) if any(x['Id']==primary for x in Q) else None;hit0=None;sampled=0
 if q:
  t=triangle_data(q,'Near');rng=np.random.default_rng(1909);order=rng.permutation(len(t))[:80];a=local(q,cam)
  for i in order:
   point=t[i].mean(0);world=point@q['R'].T+q['P'];sampled+=1
   # Confirm this specific triangle centroid can be seen without earlier
   # source geometry from itself or other current decorative mesh objects.
   if ray_hit(t,a,point) is not None:continue
   if not clear_ray(cam,world,exclude=primary):hit0=world.tolist();break
  ck(hit0 is not None,id+'/IndependentCurrentArtPrimaryVisible',{'Primary':primary,'Samples':sampled})
 else:
  # Exact optional pre-existing source school scene, not invented GLB from
  # latest 118 list. Separate full source school proof was already certified.
  school=next(x for x in read(O/'LatestColossalMajesticIndependentWholeSourceProof.json')['SchoolChecks'] if x['Id']=='IndependentSchool_Sunlit_LivingShelf');ck(id=='Sunlit_LivingShelf_ActualSchool' and primary=='Sunlit_LivingShelf' and school['Status']=='SourceClear_NativePending' and not school['TerrainActualHits'] and not school['ConservativeVisualHits'],id+'/ActualOptionalSchoolSourceEnvelope',school)
 out['Views'].append({'Id':id,'Actor':actor,'Frame':p['Frame'],'ActorFullHullClear':not actorhits and p['ActorLegal'],'Edges':edges,'ActorCameraActualSourceClear':p['CameraWaterSegmentLegal']and not ca,'IndependentCurrentArtPrimaryRayPoint':hit0,'IndependentCentroidSamples':sampled,'AuthorFullActualSceneVisibleSamples':proof.get('Visible'),'Primary':primary})
out['Passed']=not out['Findings'];f=O/'LatestColossalMajesticIndependentSelectedViewApproachProof.json';f.write_text(json.dumps(out,indent=2)+'\n');print('PASS'if out['Passed']else'FAIL',out['Checks'],len(out['Findings']),out['Findings'],sha(f));print([(x['Id'],x['IndependentCentroidSamples'],x['IndependentCurrentArtPrimaryRayPoint'] is not None)for x in out['Views']])
