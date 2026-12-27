#!/usr/bin/env python3
"""Independent exact SAT reference for actual source convex hull vs boxes and
linear box sweeps; creates deterministic headless corpus, not native physics.
Requires SciPy/NumPy only for author-time generation. Source case JSON is tracked.
"""
import argparse,hashlib,json,math,struct
from collections import defaultdict
from pathlib import Path
import numpy as np
from scipy.spatial import ConvexHull
ROOT=Path(__file__).resolve().parents[1];ART=ROOT/'art/ocean_checkpoint';OUT=ROOT/'tests/fixtures/terrain_reference_cases.json'
P=ART/'terrain/proposed_collision/ProposedTerrainCollisionOnly.glb';raw=P.read_bytes();Digest=hashlib.sha256(raw).hexdigest();assert Digest=='2750e07790e79ef745675b16f4ddd387f19e80bbf19484d8d83438389d7021a3'
n=struct.unpack_from('<I',raw,12)[0];d=json.loads(raw[20:20+n]);bin=memoryview(raw)[20+n+8:];axes=np.eye(3);rng=np.random.default_rng(662721)

def position(i):
 a=d['accessors'][i];b=d['bufferViews'][a['bufferView']];assert a['componentType']==5126 and a['type']=='VEC3';return np.ndarray((a['count'],3),dtype='<f4',buffer=bin,offset=b.get('byteOffset',0)+a.get('byteOffset',0),strides=(b.get('byteStride',12),4)).astype(float)
def unique_axes(n):
 l=np.linalg.norm(n,axis=1);n=n[l>1e-9]/l[l>1e-9,None]
 # Sign canonicalization removes antipodal duplicates; rounded only for key,
 # actual axes for projected intervals unchanged.
 first=np.argmax(np.abs(n)>1e-8,axis=1);n=n*np.sign(n[np.arange(len(n)),first,None]);_,ids=np.unique(np.round(n,8),axis=0,return_index=True);return n[ids]
parts=[];buckets=defaultdict(list);groups=defaultdict(list)
for node in d['nodes']:
 if 'mesh' not in node:continue
 assert len(d['meshes'][node['mesh']]['primitives'])==1 and node.get('translation',[0,0,0])==[0,0,0] and 'matrix' not in node and 'rotation' not in node and 'scale' not in node
 p=np.unique(np.round(position(d['meshes'][node['mesh']]['primitives'][0]['attributes']['POSITION']),7),axis=0);h=ConvexHull(p);p2=p[h.vertices];ns=h.equations[:,:3];edgeids=np.unique(np.sort(np.concatenate([h.simplices[:,[0,1]],h.simplices[:,[1,2]],h.simplices[:,[0,2]]]),axis=1),axis=0);edges=p[edgeids[:,1]]-p[edgeids[:,0]];edges=unique_axes(edges);sta=unique_axes(np.concatenate((ns,axes,np.cross(edges[:,None,:],axes[None,:,:]).reshape(-1,3))));proj=p2@sta.T;lo,hi=p2.min(0),p2.max(0);i=len(parts);fid=node['extras']['FormationId'];groups[fid].append(i);parts.append((p2,lo,hi,sta,proj.min(0),proj.max(0),edges,fid))
 for x in range(math.floor((lo[0]-.03)/80),math.floor((hi[0]+.03)/80)+1):
  for z in range(math.floor((lo[2]-.03)/80),math.floor((hi[2]+.03)/80)+1):buckets[x,z].append(i)
assert len(parts)==1850 and len(groups)==229

def reference(a,b,h):
 low=np.minimum(a,b)-h-.001;high=np.maximum(a,b)+h+.001;seen=set();sweep=b-a;static=np.linalg.norm(sweep)<1e-10
 for i in range(math.floor(low[0]/80),math.floor(high[0]/80)+1):
  for j in range(math.floor(low[2]/80),math.floor(high[2]/80)+1):
   for k in buckets.get((i,j),()):
    if k in seen:continue
    seen.add(k);p,lo,hi,sta,pl,ph,edges,_=parts[k]
    if np.any(high<lo)or np.any(low>hi):continue
    # SAT static convex hull vs world-axis box. Projection of linear box
    # sweep is exact convex zonotope (box + line segment). In addition to
    # static SAT axes, test swept shape face normals (e_i x segment) and
    # convex-edge x segment axes. All required separating axes covered.
    def overlaps(n,lo,hi):
     c1=a@n.T;c2=b@n.T;radius=h@np.abs(n).T
     return not (np.any(np.minimum(c1,c2)-radius>hi+1e-7) or np.any(np.maximum(c1,c2)+radius<lo-1e-7))
    if not overlaps(sta,pl,ph):continue
    if not static:
     delta=unique_axes(np.concatenate((np.cross(axes,sweep),np.cross(edges,sweep))))
     pp=p@delta.T
     if not overlaps(delta,pp.min(0),pp.max(0)):continue
    return True
 return False
cases=[];counts={'hit':0,'clear':0,'margin':0,'static':0,'sweep':0};bygroup=set()
def add(a,b,h):
 a,b,h=[np.round(np.array(x,float),5)for x in (a,b,h)];v=reference(a,b,h);big=reference(a,b,h+.035);assert not v or big
 r=1 if v else (2 if big else 0);cases.append([*a.tolist(),*b.tolist(),*h.tolist(),r]);counts[('clear','hit','margin')[r]]+=1;counts['static'if np.array_equal(a,b)else 'sweep']+=1
# All exact component centers and one actual hull surface sample each.
for p,lo,hi,_,__,___,____,fid in parts:
 c=p.mean(0);add(c,c,[0,0,0]);bygroup.add(fid)
 q=p[rng.integers(len(p))];s=q-c;s=s/max(np.linalg.norm(s),1e-8);a=q+s*rng.uniform(-.18,1.4);h=rng.choice([0.,.2,.6,1.2],3);add(a,a,h)
 # Deliberate broadphase corner false-wall candidate, arbitrary orientation not
 # used; actual source authority is conservative world-AABB hull extents.
 corner=np.where(rng.random(3)<.5,lo,hi);add(corner,corner,[.05,.05,.05])
# Actual local terrain point/box and sweep contacts across all 229 volumes.
for fid,indices in sorted(groups.items()):
 p,lo,hi,*_=parts[indices[0]];c=p.mean(0)
 for j in range(8):
  a=rng.uniform(lo-4,hi+4);h=rng.choice([0.,.25,1.,2.2,4.0],3);add(a,a,h)
 for j in range(4):
  v=rng.normal(size=3);v/=np.linalg.norm(v);a=c+v*(np.linalg.norm(hi-lo)*.75+3);end=c-v*(np.linalg.norm(hi-lo)*.62+2);add(a,end,rng.choice([0.,.3,1.2],3))
 for j in range(2):
  a=rng.uniform(lo-10,hi+10);end=a+rng.uniform(-12,12,3);add(a,end,rng.choice([0.,.2,1.5,3.25],3))
# Open shallow transit and full-volume boss/body samples independent of geometry.
for _ in range(1000):
 a=np.array([rng.uniform(-570,570),rng.uniform(-14,-6),rng.uniform(2,570)]);b=a+rng.uniform(-5,5,3);add(a,b,[3.25,3.,6.])
assert len(bygroup)==229
result={'SchemaVersion':1,'ProxySHA256':Digest,'Reference':'Independent convex SAT; baseline intersect required true, .035 expanded clear required false, between = numerical margin sample. Linear world-axis box sweeps use exact zonotope axes. Source only.', 'Counts':counts,'Cases':cases}
text=json.dumps(result,separators=(',',':'))+'\n';a=argparse.ArgumentParser();a.add_argument('--check',action='store_true');opt=a.parse_args()
if opt.check:assert OUT.read_text()==text
else:OUT.write_text(text)
print('Reference cases',len(cases),counts,'sha256',hashlib.sha256(text.encode()).hexdigest())
