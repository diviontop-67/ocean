"""Independent GLB binary validation: true primitive indices, embedded PBR,
finite/normed attributes, positive surface area, exact measured extents.
"""
from pathlib import Path
import json,struct,hashlib,io,numpy as np
from PIL import Image
ROOT=Path(__file__).resolve().parents[1];M=ROOT/'models'
def parse(path):
 b=path.read_bytes();magic,version,total=struct.unpack_from('<4sII',b);assert magic==b'glTF' and version==2 and total==len(b)
 n,typ=struct.unpack_from('<I4s',b,12);assert typ==b'JSON';d=json.loads(b[20:20+n]);length,k=struct.unpack_from('<I4s',b,20+n);assert k==b'BIN\0';binary=b[28+n:28+n+length];assert 28+n+length==len(b)
 dt={5120:'i1',5121:'u1',5122:'<i2',5123:'<u2',5125:'<u4',5126:'<f4'}
 dims={'SCALAR':1,'VEC2':2,'VEC3':3,'VEC4':4}
 def arr(i):
  a=d['accessors'][i];v=d['bufferViews'][a['bufferView']];dtype=np.dtype(dt[a['componentType']]);count=dims[a['type']];off=v.get('byteOffset',0)+a.get('byteOffset',0)
  stride=v.get('byteStride',dtype.itemsize*count);out=np.ndarray((a['count'],count),dtype=dtype,buffer=binary,offset=off,strides=(stride,dtype.itemsize))
  assert np.isfinite(out).all();assert off+(a['count']-1)*stride+count*dtype.itemsize<=v.get('byteOffset',0)+v['byteLength'];return out
 count=0;primMax=0;meshMax=0;pos=[];meshes=[];zero=0
 for mesh in d['meshes']:
  subtotal=0
  for p in mesh['primitives']:
   assert p.get('mode',4)==4 and p.get('material') is not None
   a=p['attributes'];xyz=arr(a['POSITION']);norm=arr(a['NORMAL']);uv=arr(a['TEXCOORD_0']);ind=arr(p['indices']).reshape(-1)
   assert len(ind)%3==0 and ind.max()<len(xyz) and ind.min()>=0 and len(norm)==len(xyz)==len(uv)
   assert (np.abs(np.linalg.norm(norm,axis=1)-1)<1e-3).all();assert np.min(uv)>=-1e-6 and np.max(uv)<=1+1e-6
   tri=xyz[ind.reshape(-1,3)];areas=np.linalg.norm(np.cross(tri[:,1]-tri[:,0],tri[:,2]-tri[:,0]),axis=1)*.5
   z=int(np.sum(areas<=1e-9));zero+=z;assert z==0,(path.name,mesh['name'],z)
   t=len(ind)//3;assert 0<t<20000;primMax=max(primMax,t);subtotal+=t;pos.append(xyz)
  assert 0<subtotal<20000;meshMax=max(meshMax,subtotal);count+=subtotal;meshes.append({'Name':mesh['name'],'Triangles':subtotal})
 # Source positions/pivots exported in one common coordinate frame: GLB
 # node transforms are identity, so measured accessor extents are actual.
 for node in d['nodes']:
  if 'mesh' in node:
   assert node.get('translation',[0,0,0])==[0,0,0] and node.get('rotation',[0,0,0,1])==[0,0,0,1] and node.get('scale',[1,1,1])==[1,1,1] and 'matrix' not in node
 positions=np.concatenate(pos);lo=positions.min(0);hi=positions.max(0);radius=float(np.linalg.norm(positions[:,[0,2]],axis=1).max())
 images=[]
 for image in d.get('images',[]):
  assert 'uri' not in image and 'bufferView' in image;v=d['bufferViews'][image['bufferView']];off=v.get('byteOffset',0)
  source=binary[off:off+v['byteLength']];im=Image.open(io.BytesIO(source));im.verify();im=Image.open(io.BytesIO(source));images.append({'Name':image.get('name'),'Size':list(im.size),'Mime':image.get('mimeType'),'SHA256':hashlib.sha256(source).hexdigest()})
 assert images and all(i['Size']==([512,512]if '_LOD1' in path.name else [1024,1024])for i in images)
 for mat in d['materials']:
  assert 'baseColorTexture' in mat['pbrMetallicRoughness'] and 'normalTexture' in mat and 'metallicRoughnessTexture' in mat['pbrMetallicRoughness']
 if 'DeepGeode' in path.name:
  glow=[m for m in d['materials']if 'emissiveTexture'in m];assert len(glow)==1 and abs(glow[0]['extensions']['KHR_materials_emissive_strength']['emissiveStrength']-1.65)<.02
 else:assert all('emissiveTexture' not in m for m in d['materials'])
 source=json.loads(path.with_suffix('.json').read_text())
 assert count==source['Triangles'] and meshMax==source['MaxMeshTriangles']
 assert np.max(np.abs(lo-source['BoundsGLTF']['Min']))<2e-5 and np.max(np.abs(hi-source['BoundsGLTF']['Max']))<2e-5
 digest=hashlib.sha256(b).hexdigest();assert digest==source['SHA256']
 return {'Key':path.stem,'Triangles':count,'MeshMax':meshMax,'PrimitiveMax':primMax,'Meshes':meshes,'ImageMaps':images,'Minimum':lo.tolist(),'Maximum':hi.tolist(),'Radius':radius,'Height':float(hi[1]),'ZeroDegenerateTriangles':zero,'SHA256':digest,'Bytes':len(b),'ComponentCount':len(source['Components']),'Zone':source['Zone']}
if __name__=='__main__':
 results={p.stem:parse(p)for p in sorted(M.glob('*.glb'))};assert len(results)==14
 pairs=[]
 for key,a in results.items():
  if key.endswith('_LOD1'):continue
  b=results[key+'_LOD1'];delta=max(np.max(np.abs(np.array(a['Minimum'])-b['Minimum'])),np.max(np.abs(np.array(a['Maximum'])-b['Maximum'])))
  assert delta<.65,(key,delta)
  cut=1-b['Triangles']/a['Triangles'];assert cut>.25,(key,cut)
  pairs.append({'Key':key,'Near':a['Triangles'],'LOD1':b['Triangles'],'MaxMeshNear':a['MeshMax'],'MaxMeshLOD1':b['MeshMax'],'ReductionPct':100*cut,'MaxBoundsAxisDelta':delta})
 out={'Models':results,'LODPairs':pairs,'Validated':len(results),'NoPublishedIds':True}
 (ROOT/'architecture_binary_report.json').write_text(json.dumps(out,indent=2)+'\n')
 print('PASS',len(results),'actual GLBs, max individual mesh',max(a['MeshMax']for a in results.values()),'triangles')
 for p in pairs:print(p)
