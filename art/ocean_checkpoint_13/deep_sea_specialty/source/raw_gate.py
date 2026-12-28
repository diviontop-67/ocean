#!/usr/bin/env python3
"""Independent raw GLB count, geometry, animation, weight and common bind ABI audit."""
from pathlib import Path
import json,struct,hashlib,math,argparse
import numpy as np
ROOT=Path(__file__).resolve().parents[1]
SIZES={5120:1,5121:1,5122:2,5123:2,5125:4,5126:4}
DTYPES={5120:'i1',5121:'u1',5122:'<i2',5123:'<u2',5125:'<u4',5126:'<f4'}
WIDTH={'SCALAR':1,'VEC2':2,'VEC3':3,'VEC4':4,'MAT4':16}
from species import SPEC
names=[s['key'] for s in SPEC.values()]
checks=0
def chk(v,msg):
 global checks
 assert v,msg
 checks+=1
def raw(path):
 b=path.read_bytes();magic,ver,total=struct.unpack_from('<4sII',b)
 chk(magic==b'glTF' and ver==2 and total==len(b),(path,'header'))
 n,typ=struct.unpack_from('<I4s',b,12);chk(typ==b'JSON',(path,'JSON chunk'))
 g=json.loads(b[20:20+n]);nb,bt=struct.unpack_from('<I4s',b,20+n);chk(bt==b'BIN\x00',(path,'BIN chunk'));data=b[28+n:28+n+nb]
 def access(i):
  a=g['accessors'][i];v=g['bufferViews'][a['bufferView']];d=np.dtype(DTYPES[a['componentType']]);w=WIDTH[a['type']];stride=v.get('byteStride',w*d.itemsize);start=v.get('byteOffset',0)+a.get('byteOffset',0)
  z=np.ndarray((a['count'],w),dtype=d,buffer=data,offset=start,strides=(stride,d.itemsize)).copy()
  if a.get('normalized') and np.issubdtype(d,np.integer):z=z.astype('float64')/np.iinfo(d).max
  return z
 chk(len(g['skins'])==1 and len(g['meshes'])==(2 if 'Barreleye' in path.name else 1),(path,'one skin, one mesh'))
 skin=g['skins'][0];joints=[g['nodes'][i]['name']for i in skin['joints']];ibm=access(skin['inverseBindMatrices']);required=['Head']+[f'Spine_{i:02d}'for i in range(1,5)]+[f'Tail_{i:02d}'for i in range(1,4)]+['Dorsal','Pectoral_L','Pectoral_R']+([] if 'ScallopedRibbonfish' in path.name else ['Anal']);chk(set(required)<=set(joints),(path,'missing body/paired fins'))
 if 'OceanSunfish' in path.name:chk('Pelvic_L'not in joints and 'Pelvic_R'not in joints,(path,'natural absent Mola pelvic fins'))
 else:chk({'Pelvic_L','Pelvic_R'}<=set(joints),(path,'missing pelvic bones'))
 chk(np.isfinite(ibm).all() and len(ibm)==len(joints),(path,'finite bind matrices'))
 tris=0;largest=0;vertices=0;minp=[];maxp=[]
 for m in g['meshes']:
  mt=0
  for q in m['primitives']:
   chk(q.get('mode',4)==4 and 'indices'in q,(path,'indexed triangles'))
   attrs=q['attributes'];p=access(attrs['POSITION']);u=access(attrs['TEXCOORD_0']);w=access(attrs['WEIGHTS_0']);j=access(attrs['JOINTS_0']);idx=access(q['indices']).astype('int64').reshape(-1,3)
   chk(np.isfinite(p).all() and np.isfinite(u).all() and np.isfinite(w).all(),(path,'finite vertex/uv/weights'))
   chk(idx.min()>=0 and idx.max()<len(p) and j.min()>=0 and j.max()<len(joints),(path,'index')
   )
   chk(np.max(abs(w.sum(1)-1))<.002 and (w>=0).all() and (w>1e-7).sum(1).max()<=4,(path,'weights'))
   chk(np.min(np.linalg.norm(np.cross(p[idx[:,1]]-p[idx[:,0]],p[idx[:,2]]-p[idx[:,0]]),axis=1))>1e-10,(path,'degenerate triangle'))
   chk(u.min()>=-.0001 and u.max()<=1.0001,(path,'UV'))
   mt+=len(idx);vertices+=len(p);minp.append(p.min(0));maxp.append(p.max(0))
  chk(0<mt<20000,(path,'<20000 per mesh',mt));tris+=mt;largest=max(largest,mt)
 if 'Barreleye' in path.name:
  shield=[m for m in g['materials']if m.get('name')=='Transparent_Organic_Dome'];chk(len(shield)==1 and shield[0].get('alphaMode')=='BLEND' and .10<shield[0]['pbrMetallicRoughness']['baseColorFactor'][3]<.20,(path,'actual transparent dome alpha'))
 if any(x in path.name for x in ('Lanternfish','Hatchetfish','Viperfish')):
  chk(any('emissiveTexture'in m for m in g['materials']),(path,'actual emitted photophore map'))
 clips=[]
 for a in g.get('animations',[]):
  clip=a['name'].rsplit('_',1)[1];clips.append(clip);chk(len(a['channels'])>0,(path,'empty animation',clip))
  for smp in a['samplers']:
   it=access(smp['input']).ravel();out=access(smp['output']);chk((np.diff(it)>0).all() and np.isfinite(out).all() and len(it)==len(out),(path,clip,'animation samples'))
 chk(set(clips)=={'Cruise','Tell','Active','Escape','Recovery','Stunned','Restraint'} and len(clips)==7,(path,'actual seven clips'))
 chk(len(g.get('images',[]))>=1 and all('bufferView'in im for im in g['images']),(path,'embedded own atlas'))
 return {'file':path.name,'sha256':hashlib.sha256(b).hexdigest(),'bytes':len(b),'triangles':tris,'maxMesh':largest,'vertices':vertices,'bones':joints,'animations':clips,'boundsGLB':[np.min(minp,0).tolist(),np.max(maxp,0).tolist()]},dict(zip(joints,ibm))
def main():
 ap=argparse.ArgumentParser();ap.add_argument('--only');a=ap.parse_args()
 rows=[]
 for name in (a.only.split(',')if a.only else names):
  group=[];bones=None
  for tier in ('','_LOD1','_LOD2'):
   row,b=raw(ROOT/'models'/name/(name+tier+'.glb'));group.append(row)
   if bones is None:bones=b
   else:
    chk(set(bones)==set(b),(name,'bones mismatch'))
    chk(all(np.max(abs(b[k]-bones[k]))<.0001 for k in b),(name,'inverse bind mismatch'))
  chk(group[0]['triangles']>group[1]['triangles']>group[2]['triangles'],(name,'LOD order'));rows.append({'key':name,'tiers':group})
 result={'checks':checks,'sourceOnly':True,'nativeStudioVerified':False,'rows':rows};print(json.dumps({'checks':checks,'maxMesh':max(r['maxMesh']for x in rows for r in x['tiers']),'counts':{x['key']:[r['triangles']for r in x['tiers']]for x in rows}},indent=2))
 (ROOT/'reports'/('RAW_GLTF_GATE.json'if not a.only else a.only.replace(',','_')+'_RAW_GATE.json')).write_text(json.dumps(result,indent=2))
if __name__=='__main__':main()
