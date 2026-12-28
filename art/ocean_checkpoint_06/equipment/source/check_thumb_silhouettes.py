"""Actual raw GLB geometric silhouette diagnostic (no material rendering).
Compare same true mounting scale, separate no-base decorative sculpts."""
from pathlib import Path
import json,struct,itertools
from PIL import Image,ImageDraw,ImageFont
import numpy as np
from scipy.spatial.transform import Rotation
P=Path(__file__).resolve().parents[1];D=P/'delivery';old=P.parent/'submarine_equipment_mature'/'delivery'
K=('BubbleRepeater','SonicDisruptor','TetherHarpoon','ArcLance')
def mesh(path):
 data=path.read_bytes();l=struct.unpack_from('<I',data,12)[0];g=json.loads(data[20:20+l]);b=data[28+l:];ns=g['nodes'];a=[]
 def acc(i):
  q=g['accessors'][i];v=g['bufferViews'][q['bufferView']];dt=np.dtype({5121:'u1',5123:'<u2',5125:'<u4',5126:'<f4'}[q['componentType']]);w={'SCALAR':1,'VEC2':2,'VEC3':3,'VEC4':4}[q['type']]
  return np.ndarray((q['count'],w),dtype=dt,buffer=b,offset=v.get('byteOffset',0)+q.get('byteOffset',0),strides=(v.get('byteStride',dt.itemsize*w),dt.itemsize))
 def rec(index,mat):
  n=ns[index];m=np.eye(4)
  if 'matrix'in n:m=np.array(n['matrix']).reshape(4,4,order='F')
  else:m[:3,:3]=Rotation.from_quat(n.get('rotation',[0,0,0,1])).as_matrix()@np.diag(n.get('scale',[1,1,1]));m[:3,3]=n.get('translation',[0,0,0])
  m=mat@m
  if 'mesh'in n:
   for f in g['meshes'][n['mesh']]['primitives']:
    vs=acc(f['attributes']['POSITION'])@m[:3,:3].T+m[:3,3];vs=vs[:,[0,2,1]];vs[:,1]*=-1
    faces=acc(f['indices']).reshape(-1,3)
    a.append((n['name'],vs,faces))
  for q in n.get('children',[]):rec(q,m)
 for n in g['scenes'][g['scene']]['nodes']:rec(n,np.eye(4))
 return a
def projection(mesh,view,above=False):
 F=np.array(view,dtype=float);F/=np.linalg.norm(F);R=np.cross(F,[0,0,1.]);R/=np.linalg.norm(R);U=np.cross(R,F)
 im=Image.new('1',(240,190));d=ImageDraw.Draw(im)
 for name,vs,faces in mesh:
  vv=vs.copy();vv[:,2]-=.65 if above else .75
  proj=np.c_[vv@R,vv@U];proj[:,0]=120+proj[:,0]*80;proj[:,1]=95-proj[:,1]*80
  for face in faces:
   if above and vs[face,2].max()<.64:continue
   d.polygon([tuple(v)for v in proj[face]],1)
 return im
views=[(1,-1.22,.72),(0,-1,.04),(1,0,.04),(.12,-.18,1)]
W,H=1010,875;sheet=Image.new('RGB',(W,H),(17,27,39));draw=ImageDraw.Draw(sheet);font=ImageFont.truetype('/usr/share/fonts/truetype/dejavu/DejaVuSans-Bold.ttf',16);r={}
draw.text((12,13),'SAME-SCALE ACTUAL GEOMETRIC SILHOUETTES — NO MATERIAL COLORS',font=font,fill='white')
for i,key in enumerate(K):
 path=D/key/(key+'.glb')
 a=mesh(path);b=mesh(old/key/(key+'.glb'))
 for j,v in enumerate(views):
  m=projection(a,v,True);q=projection(b,v,True);ar=np.asarray(m,bool);br=np.asarray(q,bool)
  r[(key,j)]=ar
  x=18+i*247;y=63+j*190
  layer=Image.new('RGB',m.size,(206,224,232));sheet.paste(layer,(x,y),m)
  if j==0:draw.text((x,y-24),key,font=font,fill='white')
  if i==0:draw.text((6,y+153),('hero','side','front','top')[j],font=font,fill=(125,169,190))
sheet.save(D/'Actual_Geometric_Identity_Silhouettes.png')
out={}
for i,j in itertools.combinations(K,2):
 vals=[]
 for k in range(4):
  a,b=r[(i,k)],r[(j,k)];vals.append(float((a&b).sum()/(a|b).sum()))
 out[i+' / '+j]={'PerViewIoU':vals,'Mean':sum(vals)/4}
(D/'Actual_Geometric_Silhouette_Identity_Proof.json').write_text(json.dumps({'ProjectionViews':views,'SameStudScale':True,'NoBaseLowerThan_0_64Comparison':True,'ActualMeasuredMaskOverlap':out},indent=2)+'\n')
print(out)
