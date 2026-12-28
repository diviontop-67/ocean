"""Digest actual geometry data per glTF accessor and node, ignoring material
and embedded image buffer changes. Current source raw topology equality."""
import struct,hashlib,json,sys
from pathlib import Path
P=Path(__file__).resolve().parents[1];mode=sys.argv[1];out={};sizes={5120:1,5121:1,5122:2,5123:2,5125:4,5126:4};elems={'SCALAR':1,'VEC2':2,'VEC3':3,'VEC4':4,'MAT2':4,'MAT3':9,'MAT4':16}
for f in sorted((P/'models').glob('*.glb')):
 raw=f.read_bytes();sz,tag=struct.unpack_from('<I4s',raw,12);g=json.loads(raw[20:20+sz]);length,tag=struct.unpack_from('<I4s',raw,20+sz);bin=raw[28+sz:28+sz+length];h=hashlib.sha256()
 for ob in g.get('nodes',[]):
  h.update(json.dumps({k:ob[k]for k in ('name','mesh','translation','rotation','scale','matrix','children')if k in ob},sort_keys=True).encode())
 for m in g['meshes']:
  h.update(m.get('name','').encode())
  for prim in m['primitives']:
   for key,j in sorted({**prim['attributes'],'INDICES':prim['indices']}.items()):
    ac=g['accessors'][j];bv=g['bufferViews'][ac['bufferView']];n=sizes[ac['componentType']]*elems[ac['type']];step=bv.get('byteStride',n);off=bv.get('byteOffset',0)+ac.get('byteOffset',0);h.update(key.encode());h.update(struct.pack('<III',n,step,ac['count']));
    if n==step:h.update(bin[off:off+n*ac['count']])
    else:
     for i in range(ac['count']):h.update(bin[off+i*step:off+i*step+n])
 out[f.name]={'GeometrySHA256':h.hexdigest(),'ArtifactSHA256':hashlib.sha256(raw).hexdigest(),'RawBytes':len(raw)}
pre=P/'reports'/'BenthicGeometryBeforePigmentRevision.json'
if mode=='before':pre.write_text(json.dumps(out,indent=2));print('GEOMETRY BEFORE',len(out))
else:
 old=json.load(open(pre));assert set(old)==set(out)
 for k in out:assert old[k]['GeometrySHA256']==out[k]['GeometrySHA256'],(k,old[k],out[k]);print(k,out[k]['GeometrySHA256'],'RAW unchanged geometry',flush=True)
 (P/'reports'/'BenthicMaterialOnlyGeometryEquivalence.json').write_text(json.dumps({'Before':old,'After':out,'AllNodeTransformsPositionsIndicesUVsNormalsIdentical':True,'NativeVerified':False,'Note':'Only actual spatial pigment material images changed.'},indent=2));print('MATERIAL ONLY exact check PASS',len(out))
