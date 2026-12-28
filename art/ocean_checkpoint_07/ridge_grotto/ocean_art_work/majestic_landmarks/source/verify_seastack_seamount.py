"""Fresh headless Blender actual raw source and cavity/bed geology checks.
No production source modifications or native activation."""
from pathlib import Path
from collections import Counter,defaultdict
import bpy,numpy as np,math,json,struct,hashlib,sys
from mathutils import Vector
from mathutils.bvhtree import BVHTree
ROOT=Path(__file__).resolve().parents[1];S=ROOT.parents[1];REP=ROOT/'reports'
exec((S/'ocean_import_readiness/verify_aquarium_art_meshes.py').read_text().split('\nargs=sys.argv')[0])
M=json.loads((REP/'SEA_STACK_SEAMOUNT_ART_MANIFEST.json').read_text());R={'SourceOnly':True,'NativeVerified':False,'ActiveCollision':False,'Checks':0,'Findings':[],'Rows':[]}
def ck(ok,key,detail=None):
 R['Checks']+=1
 if not ok:R['Findings'].append({'Id':key,'Detail':detail})
def raw(file):
 b=file.read_bytes();n,t=struct.unpack_from('<II',b,12);assert t==0x4e4f534a;return json.loads(b[20:20+n])
def tree(t):
 v=t.reshape(-1,3);return BVHTree.FromPolygons([Vector(a)for a in v],[(i,i+1,i+2)for i in range(0,len(v),3)],all_triangles=True)
def ray(b,a,d,limit=80):
 hit,normal,idx,dist=b.ray_cast(Vector(a),Vector(d),limit)
 return None if hit is None else [float(x)for x in hit]+[float(dist)]
def manifold(t):
 v=t.reshape(-1,3);q=np.round(v/1e-5).astype(np.int64);codes={};vs=[];faces=[]
 for u,p in zip(q,v):
  k=tuple(u);idx=codes.get(k)
  if idx is None:idx=len(vs);codes[k]=idx;vs.append(p)
  faces.append(idx)
 e=Counter();dirs=Counter();deg=0
 for a,b,c in np.asarray(faces).reshape(-1,3):
  if a==b or b==c or c==a:deg+=1;continue
  for x,y in [(a,b),(b,c),(c,a)]:e[tuple(sorted((x,y)))]+=1;dirs[(x,y)]+=1
 bad=sum(n!=2 for n in e.values());winding=sum(dirs[(a,b)]!=1 or dirs[(b,a)]!=1 for a,b in e if e[(a,b)]==2)
 vol=np.sum(np.einsum('ij,ij->i',t[:,0],np.cross(t[:,1],t[:,2])))/6
 return {'DegenerateWeldedTriangles':deg,'NonTwoManifoldEdges':bad,'WindingDisagreementEdges':winding,'SignedVolume':float(vol)}
for row in M['Rows']:
 p=ROOT/'models'/row['File'];assert sha(p)==row['SHA256'];parts=import_actual(p,row['SHA256']);d=raw(p)
 key=row['NativeName'];isridge='Ridge'in key;verts=np.concatenate([t.reshape(-1,3)for n,t in parts]);lo=verts.min(0);hi=verts.max(0);rad=float(np.linalg.norm(verts[:,[0,2]],axis=1).max())
 rawcounts=[sum(d['accessors'][pr['indices']]['count']//3 if 'indices'in pr else d['accessors'][pr['attributes']['POSITION']]['count']//3 for pr in m['primitives'])for m in d['meshes']]
 actual=sum(len(t)for n,t in parts)
 ck(actual==sum(rawcounts)==row['Triangles'],key+'/RawAndFreshImportTriangles',[actual,sum(rawcounts),row['Triangles']]);ck(max(rawcounts)<20000,key+'/IndividualMeshBudget',max(rawcounts))
 ck(np.max(abs(lo-V(row['Bounds'][0])))<.001 and np.max(abs(hi-V(row['Bounds'][1])))<.001,key+'/ActualBoundsParity',[lo.tolist(),hi.tolist()])
 if isridge:ck(max(abs(lo[0]),abs(hi[0]))<=17.75 and max(abs(lo[2]),abs(hi[2]))<=4.8 and hi[1]<=17,key+'/ActualOrientedSlotEnvelope',[lo.tolist(),hi.tolist()])
 else:ck(rad<=21.5 and hi[1]<=34 and hi[1]>=27,key+'/ActualGrottoSlotEnvelope',[lo.tolist(),hi.tolist(),rad])
 ck(lo[1]>=-.4 and lo[1]<=.12,key+'/RealBedAnchor',float(lo[1]))
 roots=d['scenes'][d.get('scene',0)]['nodes'];ck(len(roots)==1 and d['nodes'][roots[0]]['name']==key and np.linalg.norm(V(d['nodes'][roots[0]].get('translation',[0,0,0])))<1e-7,key+'/ExactNativeLocalRoot')
 ck(not d.get('skins')and not d.get('animations')and all(not q.get('uri')for q in d.get('images',[])),key+'/RigidEmbedded')
 rec=[]
 for n,t in parts:
  deg=int(np.sum(np.linalg.norm(np.cross(t[:,1]-t[:,0],t[:,2]-t[:,0]),axis=1)<1e-9));ck(deg==0,key+'/'+n+'/NoDegenerateActualFaces',deg)
  if 'Algae'in n:rec.append({'Node':n,'VisualOnlyOpenBlade':True});continue
  m=manifold(t);ck(m['NonTwoManifoldEdges']==0 and m['WindingDisagreementEdges']==0 and m['DegenerateWeldedTriangles']==0 and m['SignedVolume']>0,key+'/'+n+'/ClosedGeologyManifold',m);rec.append({'Node':n,**m})
 support=[];cavity=None
 if isridge:
  rock=[(n,tree(t))for n,t in parts if 'Algae'not in n]
  for n,t in parts:
   if 'Algae'not in n:continue
   v=t.reshape(-1,3);floor=v[:,1].min();base=v[np.where(v[:,1]<=floor+.10)[0]].mean(0)
   hits=[ray(b,[base[0],20,base[2]],[0,-1,0],25)for k,b in rock];hits=[h for h in hits if h];top=max(h[1]for h in hits)if hits else None;delta=None if top is None else float(floor-top)
   ck(delta is not None and -.25<=delta<=.25,key+'/'+n+'/ActualFootSupport',delta);support.append({'Node':n,'BaseY':float(floor),'SupportY':top,'Residual':delta})
 else:
  n,t=next((n,t)for n,t in parts if 'ConcaveBedrock'in n);b=tree(t)
  # Rays through the actual open mouth must hit the deep inner bedrock,
  # not a flat front face or open-backed fake tunnel.
  rays=[]
  for x in(-2.0,0,2.0,4.0):
   for y in(4.8,6.7,8.3):
    hit=ray(b,[x,y,-16],[0,0,1],40);rays.append({'X':x,'Y':y,'FirstActualSurface':hit})
    ck(hit is not None and hit[2]>-4.7,key+'/ActualDeepRecessRay/'+str(x)+'/'+str(y),hit)
  rear=ray(b,[0,6.7,16],[0,0,-1],40);ck(rear is not None and rear[2]>8,key+'/ActualClosedRearRock',rear)
  opening=[]
  for x in np.linspace(-12,12,97):
   hit=ray(b,[float(x),6.6,-16],[0,0,1],40)
   if hit and hit[2]>-7:opening.append(float(x))
  span=max(opening)-min(opening)if opening else 0
  ck(span>=10,key+'/ActualOpenRecessWidthAtMidHeight',span)
  cavity={'ProbeRays':rays,'RearClosedRay':rear,'ActualRecessWidthAtY6p6':span,'MinimumCentralFirstHitZ':min(q['FirstActualSurface'][2]for q in rays if q['FirstActualSurface']),'NoTraversabilityOrNativeColliderClaim':True}
  for nn,tt in parts:
   if 'GroundedMineral'not in nn:continue
   v=tt.reshape(-1,3);floor=v[:,1].min();base=v[np.where(v[:,1]<=floor+.04)[0]].mean(0)
   hit=ray(b,[base[0],floor+.18,base[2]],[0,-1,0],2);delta=None if hit is None else float(floor-hit[1])
   ck(delta is not None and -.15<=delta<=.20,key+'/'+nn+'/ActualCavityMineralFootSupport',delta);support.append({'Node':nn,'MinY':float(floor),'ActualSupportY':None if hit is None else hit[1],'Residual':delta})
 R['Rows'].append({'NativeName':key,'SHA256':row['SHA256'],'ActualTriangles':actual,'RawMeshCount':len(rawcounts),'LargestMeshTriangles':max(rawcounts),'NativeYUpBounds':[lo.tolist(),hi.tolist()],'RadiusXZ':rad,'ClosedMeshProof':rec,'ActualSupport':support,'ActualCavity':cavity})
 print(key,actual,'radius',rad,'cavity',cavity and cavity['MinimumCentralFirstHitZ'],'errors',len(R['Findings']),flush=True)
for family in ('Habitat_SeaStackRidge_A','Habitat_SeamountGrotto_A'):
 a,b=[x for x in R['Rows']if x['NativeName'] in(family,family+'_LOD1')]
 ck(b['ActualTriangles']<a['ActualTriangles']*.70,family+'/LODReduction',[a['ActualTriangles'],b['ActualTriangles']])
 diff=np.abs(V(a['NativeYUpBounds'])-V(b['NativeYUpBounds']));ck(np.max(diff)<1.1,family+'/LODEnvelopePreserved',diff.tolist())
R['Passed']=not R['Findings'];(REP/'SEA_STACK_SEAMOUNT_REIMPORT_PROOF.json').write_text(json.dumps(R,indent=2)+'\n')
print('PASS'if R['Passed']else'FAIL',R['Checks'],len(R['Findings']),R['Findings'],flush=True)
if not R['Passed']:raise RuntimeError('Original geologic source mesh findings')
