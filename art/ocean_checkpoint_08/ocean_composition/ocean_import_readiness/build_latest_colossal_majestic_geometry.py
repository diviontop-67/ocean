"""Read-only independent exact source GLBs for one *frozen whole layout*.
Writes only scratch evidence. Input expected is final combined plan, not a
partial camera proposal. No activation, native art or new collider.
"""
from pathlib import Path
import json,hashlib,math,sys,struct
import numpy as np
from scipy.spatial.transform import Rotation
from scipy.spatial import ConvexHull
ROOT=Path(__file__).resolve().parents[1];A=ROOT/'ocean_art_work';O=ROOT/'ocean_import_readiness';S=A/'terrain/source';R=ROOT/'ocean_v12_ambient_integrated'
def read(p):return json.loads(p.read_text())
def sha(p):return hashlib.sha256(p.read_bytes()).hexdigest()
def glb(path):
 b=path.read_bytes();assert b[:4]==b'glTF';n,typ=struct.unpack_from('<II',b,12);assert typ==0x4e4f534a
 d=json.loads(b[20:20+n]);pos=20+n;size,typ=struct.unpack_from('<II',b,pos);assert typ==0x004e4942;m=memoryview(b)[pos+8:pos+8+size]
 dt={5121:np.dtype('u1'),5123:np.dtype('<u2'),5125:np.dtype('<u4'),5126:np.dtype('<f4')};width={'SCALAR':1,'VEC3':3}
 def access(i):
  a=d['accessors'][i];v=d['bufferViews'][a['bufferView']];t=dt[a['componentType']];w=width[a['type']]
  return np.ndarray((a['count'],w),dtype=t,buffer=m,offset=v.get('byteOffset',0)+a.get('byteOffset',0),strides=(v.get('byteStride',w*t.itemsize),t.itemsize))
 def matrix(n):
  if 'matrix'in n:return np.array(n['matrix']).reshape(4,4,order='F')
  t=np.eye(4);t[:3,:3]=Rotation.from_quat(n.get('rotation',[0,0,0,1])).as_matrix()@np.diag(n.get('scale',[1,1,1]));t[:3,3]=n.get('translation',[0,0,0]);return t
 leaves=[]
 def rec(i,parent):
  n=d['nodes'][i];mat=parent@matrix(n)
  if 'mesh'in n:
   points=[];tri=[]
   for p in d['meshes'][n['mesh']]['primitives']:
    assert p.get('mode',4)==4
    v=access(p['attributes']['POSITION']).astype(float)@mat[:3,:3].T+mat[:3,3];ix=access(p['indices']).reshape(-1,3)
    assert np.isfinite(v).all() and ix.max()<len(v)
    points.append(v);tri.append(v[ix])
   leaves.append((n['name'],np.concatenate(points),np.concatenate(tri)))
  for c in n.get('children',[]):rec(c,mat)
 for i in d['scenes'][d.get('scene',0)]['nodes']:rec(i,np.eye(4))
 assert leaves
 return leaves
def bounds(p):return [p.min(0).tolist(),p.max(0).tolist()]
def rot(y):
 a=math.radians(y);c,s=math.cos(a),math.sin(a);return np.array([[c,0,s],[0,1,0],[-s,0,c]])
def corners(box):
 p,q=np.asarray(box);return np.array([[x,y,z]for x in[p[0],q[0]]for y in[p[1],q[1]]for z in[p[2],q[2]]],float)
if __name__=='__main__':
 assert len(sys.argv)==3,'Exact final whole layout path and SHA required'
 f=Path(sys.argv[1]).resolve();assert sha(f)==sys.argv[2];m=read(f);n=read(S/'natural_clusters_final.json');s=read(S/'scenic_composition_final.json')
 assert m['PriorNaturalSHA256']==sha(S/'natural_clusters_final.json') and m['PriorScenicSHA256']==sha(S/'scenic_composition_final.json')
 groups={p['Id']:g for g in n['Groups']for p in g['Parts']};old={p['Id']:p for p in s['Placements']+n['Placements']};assert len(old)==97
 assert len(m['RetainedPriorOptionalArtIds'])==len(set(m['RetainedPriorOptionalArtIds']));ret=set(m['RetainedPriorOptionalArtIds']);rem={p['Id']for p in m['ReplacedPriorOptionalArt']};assert ret|rem==set(old) and not ret&rem
 new=m['NewMajesticPlacements']+m.get('NewOrientedPlacements',[])+m.get('NewBenthicPlacements',[])
 # Explicitly count all selected, even low flat benthic background art.
 assert all(p['Id'] not in old for p in new) and len({p['Id']for p in new})==len(new)
 meta=n['AssetMetadata']|s['AssetMetadata']|m['Assets'];rows=[];cache={};sources={}
 for p in [old[id] for id in sorted(ret)]+new:
  id=p['Id'];key=p['Template'];a=meta[key];pos=np.asarray(p['Position']);r=rot(p['YawDeg']);scale=p['Scale'];group=groups.get(id)
  assert np.isfinite(pos).all() and 0<scale<20 and math.isfinite(p['YawDeg']);variants=[];alllocal=[]
  for tier,suf,hfield,ffield in [('Near','','SHA256','Path'),('LOD1','_LOD1','LOD1SHA256','LOD1Path')]:
   path=A/a['Path'];path=A/a[ffield] if ffield in a else path.with_name(path.stem+suf+'.glb');expected=a[hfield]
   assert path.is_file() and sha(path)==expected,(key,tier,path,expected)
   if (key,tier) not in cache:cache[key,tier]=glb(path);sources[key,tier]={'Key':key,'Tier':tier,'Path':str(path.relative_to(ROOT)),'SHA256':expected}
   leaves=cache[key,tier];local=[];le=[]
   for name,points,tri in leaves:
    q=points*scale;local.append(q);world=q@r.T+pos
    le.append({'Node':name,'LocalBounds':bounds(q),'WorldBounds':bounds(world),'Triangles':len(tri)})
   loc=np.concatenate(local);alllocal.append(loc);world=loc@r.T+pos
   variants.append({'Tier':tier,'LocalBounds':bounds(loc),'WorldBounds':bounds(world),'WorldOBBBroadAABB':bounds(corners(bounds(loc))@r.T+pos),'LeafBounds':le,'ActualVertices':len(loc),'ActualTriangles':sum(x['Triangles']for x in le)})
  loc=np.concatenate(alllocal);box=bounds(loc);horizontal=loc[:,[0,2]];hull=horizontal[ConvexHull(horizontal).vertices];zone=p.get('Zone',group['Zone']if group else None);assert zone
  rows.append({'Id':id,'Template':key,'Zone':zone,'Kind':'Retained'if id in ret else 'New','Position':p['Position'],'YawDeg':p['YawDeg'],'Scale':scale,'Host':p.get('SupportFormation'),'SupportHeightSpan':p.get('ActualSupportHeightSpanStuds'),'Role':p.get('Role',group['Kind']if group else ''),'NewIntent':p.get('AuthorIntent'),'ReportedRadius':p.get('Radius',p.get('ModelRadius')),'ReportedHeight':p.get('Height',p.get('HeightAboveBed')),'RawMaxRadius':float(np.linalg.norm(loc[:,[0,2]],axis=1).max()),'LocalBounds':box,'LocalHorizontalHull':hull.tolist(),'WorldOBBBroadAABB':bounds(corners(box)@r.T+pos),'Variants':variants})
 out={'SourceOnly':True,'NativeVerified':False,'ActiveCollision':False,'ExactWholePlan':str(f.relative_to(ROOT)),'ExactWholePlanSHA256':sha(f),'PriorNaturalSHA256':m['PriorNaturalSHA256'],'PriorScenicSHA256':m['PriorScenicSHA256'],'RetainedCount':len(ret),'ExplicitSupersededCount':len(rem),'ExplicitSupersededIds':sorted(rem),'NewCount':len(new),'Sources':list(sources.values()),'Schools':m['ActualProtectedSchoolEnvelopes'],'Placements':rows}
 path=O/'LatestColossalMajesticActualGeometry.json';path.write_text(json.dumps(out,separators=(',',':'))+'\n');print('ACTUAL source',len(rows),'placements',len(new),'new',len(ret),'retained',len(rem),'explicit removed',len(sources),'unique raw checked',sha(path))
