"""Read exact GLB meshes and primitives, finite attribute payloads, embedded
image buffers and actual triangle limits. No Studio/Roblox claim."""
from pathlib import Path
import struct,json,hashlib,numpy as np,io
from PIL import Image
R=Path(__file__).resolve().parents[1];A=R/'assets'
def parse(p):
 b=p.read_bytes();magic,v,n=struct.unpack_from('<4sII',b);assert magic==b'glTF' and v==2 and n==len(b)
 jlen,t=struct.unpack_from('<I4s',b,12);assert t==b'JSON';d=json.loads(b[20:20+jlen]);blen,t=struct.unpack_from('<I4s',b,20+jlen);assert t==b'BIN\0';bin=b[28+jlen:];assert len(bin)==blen
 assert len(d['buffers'])==1 and 'uri' not in d['buffers'][0]
 dims={'SCALAR':1,'VEC2':2,'VEC3':3,'VEC4':4};dt={5120:'i1',5121:'u1',5122:'<i2',5123:'<u2',5125:'<u4',5126:'<f4'}
 def arr(i):
  a=d['accessors'][i];bv=d['bufferViews'][a['bufferView']];ty=np.dtype(dt[a['componentType']]);n=dims[a['type']];off=bv.get('byteOffset',0)+a.get('byteOffset',0);stride=bv.get('byteStride',ty.itemsize*n)
  x=np.ndarray((a['count'],n),dtype=ty,buffer=bin,offset=off,strides=(stride,ty.itemsize));assert np.isfinite(x).all();return x
 total=0;maxmesh=0;maxprim=0;meshes=[]
 for mesh in d['meshes']:
  count=0
  for prim in mesh['primitives']:
   assert prim.get('mode',4)==4 and 'material' in prim
   pos=arr(prim['attributes']['POSITION']);normal=arr(prim['attributes']['NORMAL']);idx=arr(prim['indices']).reshape(-1);assert len(pos)==len(normal) and len(idx)%3==0 and idx.max()<len(pos) and idx.min()>=0
   if 'TEXCOORD_0' in prim['attributes']:assert len(arr(prim['attributes']['TEXCOORD_0']))==len(pos)
   mat=d['materials'][prim['material']]
   if 'baseColorTexture'in mat.get('pbrMetallicRoughness',{}):assert 'TEXCOORD_0'in prim['attributes']
   pn=len(idx)//3;assert 0<pn<20000;maxprim=max(maxprim,pn);count+=pn
  assert 0<count<20000;total+=count;maxmesh=max(maxmesh,count);meshes.append((mesh['name'],count))
 images=[]
 for im in d.get('images',[]):
  assert 'uri' not in im and 'bufferView' in im
  bv=d['bufferViews'][im['bufferView']];off=bv.get('byteOffset',0);payload=bin[off:off+bv['byteLength']];im0=Image.open(io.BytesIO(payload));im0.verify()
  images.append({'Name':im.get('name'),'Size':list(Image.open(io.BytesIO(payload)).size),'SHA256':hashlib.sha256(payload).hexdigest()})
 proof=json.loads((R/'reports'/(p.stem+'.json')).read_text());assert total==proof['Triangles'] and maxmesh==proof['MaximumIndividualMesh']
 digest=hashlib.sha256(b).hexdigest();assert digest==proof['SHA256']
 return {'SHA256':digest,'Bytes':len(b),'ActualTriangles':total,'MaximumMeshTriangles':maxmesh,'MaximumPrimitiveTriangles':maxprim,'Meshes':meshes,'EmbeddedImages':images,'OriginalBaselineSHA':proof['ApprovedSourceGLBSHA256']}
out={p.stem:parse(p)for p in sorted(A.glob('*.glb'))};assert len(out)==4
(R/'reports/shop_binary_validation.json').write_text(json.dumps(out,indent=2)+'\n')
print('PASS',len(out),'actual GLBs; maximum mesh triangles',max(v['MaximumMeshTriangles']for v in out.values()),'and primitive',max(v['MaximumPrimitiveTriangles']for v in out.values()))
