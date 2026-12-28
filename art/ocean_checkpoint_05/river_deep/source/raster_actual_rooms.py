"""Deterministic antialiased offline render of exact raw glTF geometry.
Actual vertex/triangle/material data, true depth and directional shadow
maps, alpha blending. Used when Blender EEVEE has EGL context error and
Cycles CPU is resource-constrained. Not Roblox Studio screenshots or
physically traced material validation. No mesh modifications."""
from pathlib import Path
import math,hashlib,json,struct,sys
import numpy as np
from PIL import Image
from scipy.spatial.transform import Rotation
ROOT=Path(__file__).resolve().parents[1];MODEL=ROOT/'models';PRE=ROOT/'previews'
def norm(x,axis=-1): return x/np.maximum(1e-10,np.linalg.norm(x,axis=axis,keepdims=True))
def digest(p):return hashlib.sha256(p.read_bytes()).hexdigest()
def read_glb(file):
 b=file.read_bytes();n,t=struct.unpack_from('<II',b,12);assert t==0x4e4f534a;d=json.loads(b[20:20+n]);pos=20+n;size,t=struct.unpack_from('<II',b,pos);assert t==0x004e4942;raw=memoryview(b)[pos+8:pos+8+size]
 dt={5121:np.dtype('u1'),5123:np.dtype('<u2'),5125:np.dtype('<u4'),5126:np.dtype('<f4')};wd={'SCALAR':1,'VEC2':2,'VEC3':3,'VEC4':4}
 def acc(i):
  a=d['accessors'][i];v=d['bufferViews'][a['bufferView']];t=dt[a['componentType']];w=wd[a['type']]
  return np.ndarray((a['count'],w),dtype=t,buffer=raw,offset=a.get('byteOffset',0)+v.get('byteOffset',0),strides=(v.get('byteStride',w*t.itemsize),t.itemsize))
 def mat(n):
  if'matrix'in n:return np.asarray(n['matrix']).reshape(4,4,order='F')
  r=np.eye(4);r[:3,:3]=Rotation.from_quat(n.get('rotation',[0,0,0,1])).as_matrix()@np.diag(n.get('scale',[1,1,1]));r[:3,3]=n.get('translation',[0,0,0]);return r
 materials=[]
 for a in d.get('materials',[]):
  p=a.get('pbrMetallicRoughness',{});col=p.get('baseColorFactor',[1,1,1,1]);alpha=col[3]if a.get('alphaMode','OPAQUE')!='OPAQUE'else 1
  materials.append((np.array(col[:3],np.float32),alpha,np.array(a.get('emissiveFactor',[0,0,0]),np.float32)))
 if not materials:materials=[(np.ones(3,np.float32)*.4,1,np.zeros(3))]
 triangles=[];normals=[];mid=[]
 def rec(i,parent):
  n=d['nodes'][i];m=parent@mat(n)
  if'mesh'in n:
   for p in d['meshes'][n['mesh']]['primitives']:
    assert p.get('mode',4)==4
    xyz=acc(p['attributes']['POSITION']).astype(float)@m[:3,:3].T+m[:3,3];idx=acc(p['indices']).reshape(-1,3)if'indices'in p else np.arange(len(xyz)).reshape(-1,3)
    loc=xyz[idx];triangles.append(loc)
    if'NORMAL'in p['attributes']:nn=norm(acc(p['attributes']['NORMAL']).astype(float)@np.linalg.inv(m[:3,:3]));normals.append(nn[idx])
    else:normals.append(np.repeat(norm(np.cross(loc[:,1]-loc[:,0],loc[:,2]-loc[:,0]))[:,None,:],3,axis=1))
    mid.extend([p.get('material',0)]*len(idx))
  for j in n.get('children',[]):rec(j,m)
 for i in d['scenes'][d.get('scene',0)]['nodes']:rec(i,np.eye(4))
 return np.concatenate(triangles),np.concatenate(normals),np.asarray(mid),materials
def basis(eye,target):
 f=norm(np.array(target,float)-eye);r=norm(np.cross(f,[0,1,0]));u=norm(np.cross(r,f));return np.stack([r,u,f],axis=1)
def pixels(p,w,h):
 a,b,c=p[:,:2];left=max(0,int(math.floor(min(a[0],b[0],c[0]))));right=min(w-1,int(math.ceil(max(a[0],b[0],c[0]))));top=max(0,int(math.floor(min(a[1],b[1],c[1]))));bot=min(h-1,int(math.ceil(max(a[1],b[1],c[1]))))
 if right<left or bot<top:return None
 den=(b[1]-c[1])*(a[0]-c[0])+(c[0]-b[0])*(a[1]-c[1])
 if abs(den)<1e-9:return None
 y,x=np.mgrid[top:bot+1,left:right+1];x=x+.5;y=y+.5
 wa=((b[1]-c[1])*(x-c[0])+(c[0]-b[0])*(y-c[1]))/den;wb=((c[1]-a[1])*(x-c[0])+(a[0]-c[0])*(y-c[1]))/den;wc=1-wa-wb
 good=(wa>=-1e-6)&(wb>=-1e-6)&(wc>=-1e-6)
 if not good.any():return None
 oy,ox=np.where(good);return oy+top,ox+left,np.stack([wa[good],wb[good],wc[good]],axis=1)
def shadow_map(tris,ids,materials,sun,N=1024):
 center=tris.reshape(-1,3).mean(0);matrix=basis(center+sun*70,center);coords=(tris-center)@matrix
 lo=coords.reshape(-1,3).min(0);hi=coords.reshape(-1,3).max(0);pad=5;lo[:2]-=pad;hi[:2]+=pad;scale=(N-1)/(hi[:2]-lo[:2])
 out=np.full((N,N),1e7,np.float32)
 xy=(coords[:,:,:2]-lo[:2])*scale
 sc=np.concatenate((xy,coords[:,:,2:3]),axis=2)
 for i,p in enumerate(sc):
  if materials[ids[i]][1]<.98:continue
  hit=pixels(p,N,N)
  if hit is None:continue
  y,x,w=hit;z=w@p[:,2];cur=out[y,x];out[y,x]=np.minimum(cur,z)
 return (out,center,matrix,lo,scale)
def clipnear(v,n,c,zmin=.12):
 poly=[(v[i],n[i],c[i])for i in range(3)];out=[];a=poly[-1];ia=a[2][2]>=zmin
 for b in poly:
  ib=b[2][2]>=zmin
  if ia!=ib:
   t=(zmin-a[2][2])/(b[2][2]-a[2][2]);q=[x+(y-x)*t for x,y in zip(a,b)];q[2][2]=zmin;out.append(tuple(q))
  if ib:out.append(b)
  a=b;ia=ib
 return [tuple(np.stack([out[0][j],out[i][j],out[i+1][j]])for j in range(3))for i in range(1,len(out)-1)]if len(out)>=3 else[]
def render(file,output,eye,target,lens=46,mode='Exterior',size=(1100,760),ss=2):
 tris,ns,ids,materials=read_glb(file);count=len(tris);sun=norm(np.array([-.45,.80,-.47])if eye[0]<0 else np.array([.45,.80,-.47]))
 sm,sc,sbasis,slo,ssk=shadow_map(tris,ids,materials,sun)
 if mode=='Exterior':
  # A real render-only neutral ground for cast shadows, not model geometry.
  g=np.array([[[-160,-.251,-160],[160,-.251,160],[160,-.251,-160]],[[-160,-.251,-160],[-160,-.251,160],[160,-.251,160]]],float)
  tris=np.concatenate((tris,g));ns=np.concatenate((ns,np.repeat(np.array([[[0.,1.,0.]]]),6,axis=0).reshape(2,3,3)));ids=np.concatenate((ids,[len(materials)]*2));materials.append((np.array([.55,.61,.58]),1,np.zeros(3)))
 eye=np.asarray(eye,dtype=float);m=basis(eye,target);c=(tris-eye)@m
 W,H=size[0]*ss,size[1]*ss;f=W/(2*math.tan(math.radians(lens)/2))
 bg=np.array([.34,.49,.53],np.float32);rgb=np.broadcast_to(bg,(H,W,3)).copy();zbuf=np.full((H,W),np.inf,np.float32)
 order=list(np.where(np.asarray([materials[ix][1]>=.98 for ix in ids]))[0]);trans=list(np.where(np.asarray([materials[ix][1]<.98 for ix in ids]))[0]);trans.sort(key=lambda i:float(c[i,:,2].mean()),reverse=True)
 # Front-to-back opaque reduces overdraw but fully correct z buffer.
 order.sort(key=lambda i:float(c[i,:,2].mean()))
 def one(v,n,ca,mat,opaque):
  if np.all(ca[:,2]<.12):return
  if not np.all(ca[:,2]>=.12):
   for item in clipnear(v,n,ca):one(*item,mat,opaque)
   return
  pr=np.column_stack((W*.5+f*ca[:,0]/ca[:,2],H*.5-f*ca[:,1]/ca[:,2],ca[:,2]))
  hit=pixels(pr,W,H)
  if hit is None:return
  y,x,w=hit;inv=w/ca[:,2];depth=1/inv.sum(1);clear=depth<zbuf[y,x]-.00001
  if not clear.any():return
  y,x,depth,inv=y[clear],x[clear],depth[clear],inv[clear];weights=inv*depth[:,None]
  wp=weights@v;nn=norm(weights@n);dot=np.maximum(0,nn@sun)
  # Exact directional depth shadow using rendered original mesh only.
  shc=(wp-sc)@sbasis;sxy=(shc[:,:2]-slo[:2])*ssk
  vi=np.rint(sxy).astype(int);valid=(vi[:,0]>=1)&(vi[:,0]<sm.shape[1]-1)&(vi[:,1]>=1)&(vi[:,1]<sm.shape[0]-1)
  shadow=np.ones(len(wp),np.float32)
  if valid.any():
   ax=vi[valid,0];ay=vi[valid,1];zz=shc[valid,2];lit=np.zeros(len(zz),np.float32)
   for dx,dy in[(0,0),(-1,0),(1,0),(0,-1),(0,1),(1,1),(-1,-1)]:
    lit+=(zz<=sm[ay+dy,ax+dx]+.095)
   shadow[valid]=lit/7
  # Warm direct, blue hemisphere and soft fill; no invented textures.
  fill=norm(np.array([.41,.60,.69]));fd=np.maximum(nn@fill,0)
  if mode=='Interior':
   # Room-only studio preview illumination; emphasize true visible form
   # and warm wall lanterns, not claim actual native light behavior.
   light=(.56+.13*np.maximum(nn[:,1],0)+.15*fd+.18*dot*shadow)[:,None]*np.array([1,.96,.89])
  else:
   light=(.42+.12*np.maximum(nn[:,1],0)+.15*fd)[:,None]*np.array([.90,.97,1.05])+(dot*shadow*.58)[:,None]*np.array([1.10,.95,.80])
  color,alpha,em=mat;col=np.clip(color[None,:]*light+em[None,:]*.5,0,1)
  if opaque:rgb[y,x]=col;zbuf[y,x]=depth
  else:rgb[y,x]=rgb[y,x]*(1-alpha)+col*alpha
 for i in order:one(tris[i],ns[i],c[i],materials[ids[i]],True)
 for i in trans:one(tris[i],ns[i],c[i],materials[ids[i]],False)
 # Exact linear to sRGB display, downsample true supersampled raster.
 rgb=np.where(rgb<=.0031308,rgb*12.92,1.055*np.power(np.clip(rgb,0,1),1/2.4)-.055)
 im=Image.fromarray(np.uint8(np.clip(rgb,0,1)*255+.5));im=im.resize(size,Image.Resampling.LANCZOS);im.save(output)
 return {'SourceGLB':file.name,'SHA256':digest(file),'ActualSourceTriangles':count,'Rendering':'Offline exact glTF software raster with shadow/depth/alpha; Blender native import separately tested; no Studio/native claims','Mode':mode,'Image':output.name,'PNGHash':digest(output),'Resolution':size,'Samples':ss*ss}
if __name__=='__main__':
 rows=[]
 for key in ('AquariumRoom_RiverGallery','AquariumRoom_DeepDome','AquariumLocked_RiverGallery','AquariumLocked_DeepDome'):
  side=-1 if'River'in key else 1
  # Actual large architecture silhouette at real source scale.
  eye=(side*28,22,-35)if'Room'in key else(side*24,25,-34)
  tar=(0,4.5,1)if'Room'in key else(0,0,2)
  out=PRE/(key+'_Exterior_Actual.png')
  r=render(MODEL/(key+'.glb'),out,eye,tar,48,'Exterior');rows.append(r);print('ACTUAL',r,flush=True)
  if'Room'in key:
   out=PRE/(key+'_Interior_Actual.png');r=render(MODEL/(key+'.glb'),out,(side*-3.8,3.35,-17.4),(0,4.0,5.4),75,'Interior');rows.append(r);print('ACTUAL',r,flush=True)
 (ROOT/'reports/RIVER_DEEP_ACTUAL_RENDER_MANIFEST.json').write_text(json.dumps({'NativeVerified':False,'SourceOnly':True,'Rows':rows},indent=2)+'\n')
