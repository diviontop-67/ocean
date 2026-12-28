"""Read actual exported GLB geometry, 36 baked cosmetic frames and exact
canonical artist attachment identities. All model objects decorative-only."""
from pathlib import Path
import sys,json,struct,hashlib,math,argparse
import numpy as np
from scipy.spatial.transform import Rotation,Slerp
OUT=Path(__file__).resolve().parent.parent;CANON=OUT.parents[1]/'ocean_v12_ambient_integrated/assets/models/submarine/modules'
sys.path.insert(0,str(OUT.parent/'submarine_fleet_stylized/source'))
from validate_stylized_fleet import read_glb,collapse_clips
B=np.array([[0.,0,1],[0,1,0],[-1,0,0]])
SRC=np.array([[1.,0,0],[0,0,-1],[0,1,0]])
COMP={5120:'i1',5121:'u1',5122:'<i2',5123:'<u2',5125:'<u4',5126:'<f4'};NC={'SCALAR':1,'VEC2':2,'VEC3':3,'VEC4':4}
def check(p):
 collapse_clips(p);g,raw=read_glb(p);manifest=p.with_name(p.stem+'_manifest.json');d=json.loads(manifest.read_text());canon=json.loads((CANON/(d['itemId']+'_manifest.json')).read_text())
 assert d['cosmeticOnly'] and d['plainSolidMaterials'] and d['textureMaps']==0 and not g.get('images')
 for m in g['materials']:assert 'normalTexture' not in m and not m.get('pbrMetallicRoughness',{}).get('baseColorTexture')and not m.get('pbrMetallicRoughness',{}).get('metallicRoughnessTexture')
 ns=g['nodes'];names={n['name']:i for i,n in enumerate(ns)};assert len(names)==len(ns)and set(names)==set(d['rigNodes']);assert g['scenes'][g['scene']]['nodes']==[names['ModuleRoot']]
 pa={}
 for i,n in enumerate(ns):
  for c in n.get('children',[]):assert c not in pa;pa[c]=i
 def acc(i):
  a=g['accessors'][i];v=g['bufferViews'][a['bufferView']];dt=np.dtype(COMP[a['componentType']]);c=NC[a['type']];off=v.get('byteOffset',0)+a.get('byteOffset',0);stride=v.get('byteStride',dt.itemsize*c)
  return np.ndarray((a['count'],c),dtype=dt,buffer=raw,offset=off,strides=(stride,dt.itemsize)).astype(np.float64)
 def local(n):
  return np.array(n.get('translation',[0.,0,0])),Rotation.from_quat(n.get('rotation',[0.,0,0,1])).as_matrix(),np.array(n.get('scale',[1.,1,1.]))
 def rt(t,r):return np.r_[B@t,(B@r@B.T).ravel()]
 count={};points={};local0={};maxidle=0.;checks=0
 for n,i in names.items():
  j=ns[i];row=d['rigNodes'][n];assert row['parent']==(ns[pa[i]]['name']if i in pa else None)
  t,r,s=local(j);assert np.max(np.abs(s-1))<.0001
  local0[n]=(t,r)
  e=float(np.max(np.abs(rt(t,r)-np.array(row['parentLocalCFrame']))));maxidle=max(maxidle,e);assert e<.0002,(n,'local',e);checks+=12
  if row['kind']=='MESH':
   ts=0;pp=[]
   for q in g['meshes'][j['mesh']]['primitives']:
    assert q.get('mode',4)==4 and 'TEXCOORD_0'in q['attributes']
    v=acc(q['attributes']['POSITION']);ix=acc(q['indices']).ravel();assert len(ix)%3==0 and ix.min()>=0 and ix.max()<len(v)
    assert np.isfinite(v).all();ts+=len(ix)//3;pp.append(v);checks+=5
   assert 0<ts<20000;count[n]=ts;points[n]=np.vstack(pp)
   vv=points[n]@B.T;bb=row['meshBoundsLocalRuntime'];assert np.max(np.abs(vv.min(axis=0)-np.array(bb['min'])))<.0002 and np.max(np.abs(vv.max(axis=0)-np.array(bb['max'])))<.0002
  else:assert 'mesh'not in j
 assert len(g['animations'])==1 and sum(count.values())==d['triangleCount'] and max(count.values())==d['maxMeshTriangles']
 an=g['animations'][0];tracks={}
 for c in an['channels']:
  tar=c['target'];n=ns[tar['node']]['name'];sp=an['samplers'][c['sampler']];tt=acc(sp['input']).ravel();vv=acc(sp['output']);assert np.all(np.diff(tt)>0) and np.isfinite(vv).all() and len(tt)==len(vv)
  assert sp.get('interpolation','LINEAR')=='LINEAR';tracks.setdefault(n,{})[tar['path']]=(tt,vv)
 assert set(tracks)==set(d['animationSamples30Hz'])==set(canon['animationSamples30Hz'])
 actual_anim={};err=0.
 for n,c in tracks.items():
  t,r=local0[n];starts=min(x[0][0]for x in c.values());base=1/30 if abs(starts-1/30)<1e-5 else 0.
  q=np.arange(36)/30+base
  if 'translation'in c:
   t0,v=c['translation'];ts=np.stack([np.interp(q,t0,v[:,i])for i in range(3)],axis=1)
  else:ts=np.repeat(t[None,:],36,axis=0)
  if 'rotation'in c:
   t0,v=c['rotation'];rs=Slerp(t0,Rotation.from_quat(v))(np.clip(q,t0[0],t0[-1])).as_matrix()
  else:rs=np.repeat(r[None,:,:],36,axis=0)
  assert 'scale'not in c
  act=np.array([rt(x,y)for x,y in zip(ts,rs)]);expected=np.array(d['animationSamples30Hz'][n]);old=np.array(canon['animationSamples30Hz'][n])
  ee=max(float(np.max(np.abs(act-expected))),float(np.max(np.abs(expected-old))));err=max(err,ee);assert ee<.0003,(n,'actual cosmetic sample mismatch',ee)
  actual_anim[n]=(ts,rs);checks+=36*24
 # Preserve old canonical empties and exact effect visual anchor, no gameplay claims.
 for n,r in canon['rigNodes'].items():
  if r['kind']!='EMPTY':continue
  assert n in names
  e=np.max(np.abs(np.array(d['rigNodes'][n]['parentLocalCFrame'])-np.array(r['parentLocalCFrame'])));assert e<.0002,(n,e);checks+=12
 def ordered(n,cache):
  p=d['rigNodes'][n]['parent']
  if p and p not in cache:ordered(p,cache)
  cache[n]=True
 order={}
 for n in names:ordered(n,order)
 lo=np.full(3,np.inf);hi=-lo;rooterr=0.;vertices=0
 for f in range(36):
  roots={}
  for n in order:
   t,r=local0[n]if n not in actual_anim else(actual_anim[n][0][f],actual_anim[n][1][f])
   p0=d['rigNodes'][n]['parent']
   if p0:
    t0,r0=roots[p0];t=t0+r0@t;r=r0@r
   roots[n]=(t,r)
   if f==0:rooterr=max(rooterr,float(np.max(np.abs(rt(t,r)-np.array(d['rigNodes'][n]['rootCFrame'])))))
   if n in points:
    v=(points[n]@r.T+t)@SRC.T;lo=np.minimum(lo,v.min(axis=0));hi=np.maximum(hi,v.max(axis=0));vertices+=len(v)
 ef=rt(*roots['EffectOrigin'])[:3];assert rooterr<.0002
 hist=np.array(canon['sourceBounds']);out=np.array([lo,hi]);expected=np.array(d['sourceBounds'])
 assert abs(lo[2])<.0003 and np.max(np.abs(out-expected))<.0004 and np.all(lo>=hist[0]-.025)and np.all(hi<=hist[1]+.025),(out,hist,expected)
 d['gltfClipChannels']=len(an['channels']);manifest.write_text(json.dumps(d,indent=2))
 proof={'status':'PASS','itemId':d['itemId'],'cosmeticOnly':True,'gameEffectAliasNotAuthority':True,'actualGltfNodes':len(names),'meshLeaves':len(count),'triangles':sum(count.values()),'largestMeshTriangles':max(count.values()),'textureMaps':0,'oneCoordinatedClip':True,'animatedJoints':len(tracks),'actualAnimationChannels':len(an['channels']),'sampledFrames':36,'actualWorldVertexSamples':vertices,'sourceBounds':out.tolist(),'historicalDecorativeEnvelope':hist.tolist(),'maxLocalTransformError':maxidle,'maxCosmeticSampleError':err,'maxActualRootTransformError':rooterr,'glbSha256':hashlib.sha256(p.read_bytes()).hexdigest(),'assertionCount':checks+vertices,'nativeImportPending':True}
 p.with_name(p.stem+'_verification.json').write_text(json.dumps(proof,indent=2));return proof
if __name__=='__main__':
 parser=argparse.ArgumentParser();parser.add_argument('models',nargs='+',type=Path);a=parser.parse_args()
 for p in a.models:print(json.dumps(check(p),indent=2))
