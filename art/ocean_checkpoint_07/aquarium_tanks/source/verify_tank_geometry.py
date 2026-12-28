"""Read actual GLB vertices/triangles and enforce unobstructed entire
canonical FishBounds rectangle (not just fish center or rest pose)."""
from pathlib import Path
import struct,json,sys,math,hashlib
import numpy as np
from scipy.spatial.transform import Rotation
P=Path(__file__).resolve().parents[1];D=P/'delivery'
def clip_polygon(poly,axis,bound,greater):
 out=[]
 for i,b in enumerate(poly):
  a=poly[i-1];da=(a[axis]-bound)*(1 if greater else -1);db=(b[axis]-bound)*(1 if greater else -1)
  ina=da>=0;inb=db>=0
  if ina!=inb:out.append(a+(b-a)*(da/(da-db)))
  if inb:out.append(b)
 return out
def verify(path):
 buf=path.read_bytes();m,ver,n=struct.unpack_from('<4sII',buf);assert m==b'glTF'and ver==2 and n==len(buf);l,typ=struct.unpack_from('<I4s',buf,12);assert typ==b'JSON';g=json.loads(buf[20:20+l]);b=buf[28+l:]
 info=json.load(open(path.with_name(path.stem+'_source.json')));assert hashlib.sha256(buf).hexdigest()==info['GLBSHA256']
 W,H,D=info['ActualSourceTankNominalXYZ'];wetLo=np.array([-(W-.9)/2,-(D-.8)/2,1.45]);wetHi=np.array([(W-.9)/2,(D-.8)/2,H-.25]);ns=g['nodes'];positions=[];triangles=[];kinds=[];counts={};mats=set();names=[];diagCount=0;minGap=math.inf
 assert not g.get('images')and all('uri'not in x for x in g['buffers'])
 def acc(i):
  a=g['accessors'][i];v=g['bufferViews'][a['bufferView']];dt=np.dtype({5121:'u1',5123:'<u2',5125:'<u4',5126:'<f4'}[a['componentType']]);n={'SCALAR':1,'VEC2':2,'VEC3':3,'VEC4':4}[a['type']]
  a0=np.ndarray((a['count'],n),dtype=dt,buffer=b,offset=v.get('byteOffset',0)+a.get('byteOffset',0),strides=(v.get('byteStride',dt.itemsize*n),dt.itemsize));assert np.isfinite(a0).all();return a0
 def rec(i,parent):
  n=ns[i];names.append(n['name']);mat=np.eye(4)
  if 'matrix'in n:mat=np.array(n['matrix']).reshape((4,4),order='F')
  else:mat[:3,:3]=Rotation.from_quat(n.get('rotation',[0,0,0,1])).as_matrix()@np.diag(n.get('scale',[1.,1.,1.]));mat[:3,3]=n.get('translation',[0,0,0])
  mat=parent@mat
  if 'mesh'in n:
   t=0
   for prim in g['meshes'][n['mesh']]['primitives']:
    assert prim.get('mode',4)==4 and 'TEXCOORD_0'in prim['attributes']
    q=acc(prim['attributes']['POSITION']).astype(float)@mat[:3,:3].T+mat[:3,3];q=q[:,[0,2,1]];q[:,1]*=-1;positions.append(q)
    faces=acc(prim['indices']).reshape(-1,3);assert faces.max()<len(q)
    matname=g['materials'][prim['material']]['name'];mats.add(matname);triangles.extend(q[faces]);kinds.extend([matname]*len(faces));t+=len(faces)
   counts[n['name']]=t;assert 0<t<20000
  for c in n.get('children',[]):rec(c,mat)
 for i in g['scenes'][g['scene']]['nodes']:rec(i,np.eye(4))
 assert len(names)==len(set(names))and len(g['scenes'][g['scene']]['nodes'])==1 and ns[g['scenes'][g['scene']]['nodes'][0]]['name']==info['CanonicalKey']
 assert not any(n in ('FishBounds','Interact','WaterTypePlaque','Creature')for n in names)
 assert sum(counts.values())==info['After']['Triangles']
 v=np.vstack(positions);lo=v.min(0);hi=v.max(0);assert np.max(np.abs(lo-info['After']['BoundsMin']))<1e-4 and np.max(np.abs(hi-info['After']['BoundsMax']))<1e-4
 assert np.all(lo>=np.array([-W/2-.175,-D/2-.15,-.0001])) and np.all(hi<=np.array([W/2+.175,D/2+.15,H+.0001]))
 for t,matname in zip(triangles,kinds):
  sep=np.maximum(wetLo-t.max(0),t.min(0)-wetHi);gap=float(sep.max())
  if gap>0:minGap=min(minGap,gap);continue
  diagCount+=1;poly=list(t)
  for i in range(3):
   for bound,gt in ((wetLo[i]+1e-4,True),(wetHi[i]-1e-4,False)):
    if poly:poly=clip_polygon(poly,i,bound,gt)
  assert not poly,(path.name,'Geometry penetrates canonical wet rectangle',matname,t.tolist(),[a.tolist()for a in poly])
 glass=[]
 for m in g['materials']:
  x=m.get('pbrMetallicRoughness',{}).get('baseColorFactor',[1,1,1,1]);n=m['name']
  if n.startswith(('Glass','Water')):
   assert m.get('alphaMode')=='BLEND' and x[3]<.35,(path.name,n,m)
   glass.append({'Name':n,'Alpha':x[3],'Mode':m['alphaMode']})
 assert len(glass)==2
 out={'Status':'PASS','Path':str(path.relative_to(P/'delivery')),'GLBSHA256':info['GLBSHA256'],'ActualTriangleChecks':sum(counts.values()),'ActualUniqueMeshCount':len(counts),'MaximumIndividualImportedTriangles':max(counts.values()),'ActualBoundsBlender':[lo.tolist(),hi.tolist()],'CanonicalWetBoxBlender':[wetLo.tolist(),wetHi.tolist()],'WetBoxTriangleIntrusions':0,'DiagonalClipChecks':diagCount,'MinimumAxisClearanceAmongSeparatedTriangles':minGap,'RealGlassAndSeparateWaterMaterials':glass,'NoBakedGameplayMarkers':True,'NativeImportNotYetVerified':True}
 path.with_name(path.stem+'_actual_geometry_proof.json').write_text(json.dumps(out,indent=2)+'\n')
 print('TANK_GEOMETRY_PASS',path.name,sum(counts.values()),'max',max(counts.values()),'clipped diagonal',diagCount,'separated',minGap,'glass',glass,flush=True)
if __name__=='__main__':
 for arg in sys.argv[1:]:
  for p in (sorted((D/arg).glob('*.glb'))if (D/arg).is_dir() else [Path(arg)]):verify(p)
