"""Raw actual GLB triangle projection silhouette audit. Not a visual render or
perceptual metric; normalized isotropic true shape comparisons support LOD
continuity and intentionally distinct anatomical compositions."""
import json,struct,itertools
from pathlib import Path
import numpy as np
from PIL import Image,ImageDraw,ImageFont
ROOT=Path(__file__).resolve().parent.parent;OLD=ROOT.parent/'reef_and_lighting'/'models'

def load(path):
 b=path.read_bytes();n=struct.unpack_from('<I',b,12)[0];j=json.loads(b[20:20+n]);raw=b[28+n:];v=[];f=[];offset=0
 for node in j['nodes']:
  # All our original GLB nodes retain true local origin and axis. Refuse a
  # silent arbitrary transform (no hidden normalized fake silhouettes).
  assert not any(x in node for x in ('matrix','rotation','scale','translation')) or ('translation' in node and all(abs(a)<1e-6 for a in node['translation'])),(path.name,node)
 def acc(i):
  a=j['accessors'][i];bv=j['bufferViews'][a['bufferView']];k={'VEC3':3,'SCALAR':1}[a['type']];dt={5126:'<f4',5125:'<u4',5123:'<u2',5121:'u1'}[a['componentType']];s=np.dtype(dt).itemsize
  return np.ndarray((a['count'],k),dtype=dt,buffer=raw,offset=bv.get('byteOffset',0)+a.get('byteOffset',0),strides=(bv.get('byteStride',k*s),s))
 for m in j['meshes']:
  for p in m['primitives']:
   q=acc(p['attributes']['POSITION']);t=acc(p['indices']).reshape(-1,3);v.append(q);f.append(t+offset);offset+=len(q)
 return np.concatenate(v),np.concatenate(f)

def masks(path,res=220):
 p,f=load(path);out=[]
 for axis in [(0,1),(2,1),(0,2)]:
  q=p[:,axis];lo=q.min(0);hi=q.max(0);sc=(res-14)/max(hi-lo);v=np.round((q-(lo+hi)*.5)*sc+res*.5).astype(int);v[:,1]=res-v[:,1];im=Image.new('1',(res,res));draw=ImageDraw.Draw(im)
  for t in f:draw.polygon([tuple(k)for k in v[t]],fill=1)
  out.append(np.asarray(im).copy())
 return out
p={};rows=[];spec=[('GiantKelp','Habitat_GiantKelpHoldfastGrove_A'),('GiantKelpLOD','Habitat_GiantKelpHoldfastGrove_A_LOD1'),('PlateShelf','Habitat_PlateCoralShelf_A'),('PlateShelfLOD','Habitat_PlateCoralShelf_A_LOD1')]
for label,k in spec:p[label]=masks(ROOT/'assets'/(k+'.glb'))
for label,k in [('PreviousCompactKelp','Habitat_SeaKelp_A'),('PreviousReefB','Habitat_ReefGarden_B')]:p[label]=masks(OLD/(k+'.glb'))
for a,b in [('GiantKelp','PreviousCompactKelp'),('PlateShelf','PreviousReefB'),('GiantKelp','PlateShelf'),('GiantKelp','GiantKelpLOD'),('PlateShelf','PlateShelfLOD')]:
 q=[float((x&y).sum()/max(1,(x|y).sum()))for x,y in zip(p[a],p[b])];rows.append({'A':a,'B':b,'FrontIoU':q[0],'SideIoU':q[1],'TopIoU':q[2],'MeanIoU':sum(q)/3})
 print(a,b,[round(i,3)for i in q])
D={'Status':'Actual raw geometry normalized triangle silhouette comparison; descriptive only. Prior art untouched.','Pairs':rows};(ROOT/'reports'/'ActualDistinctSilhouetteAudit.json').write_text(json.dumps(D,indent=2))
