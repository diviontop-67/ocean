"""Original procedural visual-only Miremaw art derivative. No gameplay or native.
All old owner asset sources and their historical skin/bind/motion data remain immutable.
New geometry follows the same +X forward/+Y up glTF envelope, uses the exact existing skin.
Biology inspirations: NOAA shark denticles & whale shark broad head, humpback ventral pleats
and encrustation, NOAA cold-water coral. Original textures and parameterized geometry."""
from pathlib import Path
import struct,json,copy,math,hashlib,io
import numpy as np
from PIL import Image
from scipy.interpolate import PchipInterpolator
from scipy.ndimage import gaussian_filter
from scipy.spatial import cKDTree
P=Path(__file__).resolve().parent.parent;ROOT=P.parents[1]
SRC=ROOT/'art/ocean_checkpoint_02/creatures/Creature_Miremaw_A'
H=lambda p:hashlib.sha256(Path(p).read_bytes()).hexdigest()
DT={5126:'<f4',5125:'<u4',5123:'<u2',5121:'u1',5120:'i1',5122:'<i2'};DS={'SCALAR':1,'VEC2':2,'VEC3':3,'VEC4':4,'MAT4':16}
def read(p):
 b=Path(p).read_bytes();n,k=struct.unpack_from('<II',b,12);d=json.loads(b[20:20+n]);s,t=struct.unpack_from('<II',b,20+n);return d,b[28+n:28+n+s]
def arr(d,b,i):
 a=d['accessors'][i];v=d['bufferViews'][a['bufferView']];dt=np.dtype(DT[a['componentType']]);k=DS[a['type']]
 return np.ndarray((a['count'],k),dt,b,v.get('byteOffset',0)+a.get('byteOffset',0),strides=(v.get('byteStride',k*dt.itemsize),dt.itemsize)).copy()
def wr(p,d,b):
 d['buffers']=[{'byteLength':len(b)}];j=json.dumps(d,separators=(',',':')).encode();j+=b' '*((-len(j))%4);b+=b'\0'*((-len(b))%4);p.write_bytes(struct.pack('<4sII',b'glTF',2,28+len(j)+len(b))+struct.pack('<II',len(j),0x4e4f534a)+j+struct.pack('<II',len(b),0x004e4942)+b)
def unit(x):
 x=np.asarray(x,float);return x/max(np.linalg.norm(x),1e-12)
def smooth(x):x=np.clip(x,0,1);return x*x*(3-2*x)
# layout uses padded pixels. uv input maps top-left glTF v origin.
REG={'skin':(.022,.022,.704,.578),'jaw':(.022,.622,.704,.976),'fin':(.737,.025,.977,.345),
     'scute':(.737,.378,.977,.528),'stone':(.737,.560,.85,.688),'coral':(.868,.560,.978,.688),
     'eye':(.738,.719,.855,.858),'dark':(.876,.719,.978,.858),'filament':(.737,.887,.977,.978)}
def uv(region,u,v):
 a,b,c,d=REG[region];return (a+(c-a)*u,b+(d-b)*v)
def texture_atlas(S=2048):
 rng=np.random.default_rng(2364);C=np.zeros((S,S,3),float);C[:]=(39,56,67);height=np.zeros((S,S),float);rough=np.full((S,S),.62)
 def noises(h,w):
  def n(hh,ww):
   a=rng.normal(size=(hh,ww));a=(a-a.min())/(a.max()-a.min()+1e-9);i=Image.fromarray(np.uint8(a*255));return np.asarray(i.resize((w,h),Image.Resampling.BICUBIC),float)/255
  return n(7,11),n(29,45),n(85,130),rng.random((h,w))
 def vor(h,w,nx,ny,jitter=.3):
  ys,xs=np.mgrid[0:h,0:w];p=np.column_stack((xs.ravel()/w*nx,ys.ravel()/h*ny));grid=np.array([(x+.5,y+.5)for y in range(-1,ny+1)for x in range(-1,nx+1)],float);grid+=rng.uniform(-jitter,jitter,grid.shape);dd,ii=cKDTree(grid).query(p,k=2)
  dist=(dd[:,1]-dd[:,0]).reshape(h,w);val=rng.uniform(-1,1,len(grid))[ii[:,0]].reshape(h,w);return dist,val
 for name,(aa,bb,cc,dd) in REG.items():
  X0,Y0,X1,Y1=round(aa*S),round(bb*S),round(cc*S),round(dd*S)
  w=X1-X0+1;h=Y1-Y0+1;y,x=np.mgrid[0:h,0:w];u=x/max(1,w-1);v=y/max(1,h-1);a,n,f,grain=noises(h,w)
  if name=='skin':
   # Organic countershading, broader irregular polygon fields, subtle posterior-pointing microdenticles.
   # At both UV seam edges the underside value stays coherent.
   dorsal=(.5-.5*np.cos(2*np.pi*v));belly=(1-dorsal)**2.5;head=smooth((u-.55)/.40)
   d,cl=vor(h,w,46,37,.39);small,sv=vor(h,w,155,118,.4);seam=np.exp(-(d/.09)**2);micro=np.exp(-(small/.075)**2)
   # Sparse flecked aged mineral patina concentrated on head/shoulders, not an overall grain.
   fleck=np.maximum(0,(f-.72))*smooth((dorsal-.36)/.45)*head*2.2
   tone=(a-.5)*19+(n-.5)*15+(f-.5)*8+cl*5.0-seam*4.5-micro*1.8+(grain-.5)*3
   base=np.stack((24+45*belly+tone+12*fleck,42+42*belly+tone+15*fleck,58+31*belly+tone+11*fleck),-1)
   hh=.15*gaussian_filter(1-seam,.9)+.065*(1-micro)+.1*n+.04*f+.018*grain
   rr=.61+.16*seam+.11*(n-.5)-.08*fleck
  elif name=='jaw':
   # Continuous ventral grooves along length. Color/normal follow the actual articulated jaw relief.
   wave=v*22.0 + .18*np.sin(u*4.6)+.05*np.sin(u*16+v*7);s=np.cos(wave*2*np.pi);groove=np.exp(-((s+1)/.19)**2)
   tone=(a-.5)*15+(n-.5)*11+(f-.5)*6+4*s-18*groove
   base=np.stack((98+tone,119+tone,122+tone),-1);hh=.28*(s*.5+.5)+.11*n+.025*f;rr=.67+.12*groove
  elif name=='fin':
   stripes=np.sin((v*12.0+.45*np.sin(u*4))*2*np.pi);fiber=np.sin((v*44+u*.9)*2*np.pi)
   t=(a-.5)*12+(n-.5)*9+5*stripes+2*fiber-10*u
   base=np.stack((28+t,64+t,77+t),-1);hh=.11*stripes+.035*fiber+.07*n;rr=.57+.09*n
  elif name=='scute':
   # Battered navy keratin, original ridged polygon surface texture (not random tile blocks).
   d,cl=vor(h,w,9,5,.35);seam=np.exp(-(d/.08)**2);rind=np.maximum(0,(f-.68))*50;t=(a-.5)*15+cl*9+(n-.5)*10-8*seam+rind
   base=np.stack((31+t,50+t,67+t*.87),-1);hh=.2*(1-seam)+.1*n+.04*f;rr=.68+.14*seam
  elif name=='stone':
   d,cl=vor(h,w,7,6,.4);rim=np.exp(-(d/.11)**2);t=(a-.5)*22+(n-.5)*18+cl*11+rim*9
   base=np.stack((130+t,143+t,135+t),-1);hh=.22*(1-rim)+.16*n+.04*f;rr=.81+0*n
  elif name=='coral':
   t=(a-.5)*22+(n-.5)*15+(f-.5)*10;base=np.stack((123+t,79+t*.55,62+t*.5),-1);hh=.16*n+.07*f;rr=.77+0*n
  elif name=='eye':
   xx=(u-.5)*2;yy=(v-.5)*2;rad=np.sqrt(xx**2+yy**2);ang=np.arctan2(yy,xx)
   flecks=np.sin(ang*37+rad*29)*.45+np.sin(ang*91-rad*19)*.28+(n-.5)*.65
   pupil=smooth((rad-.30)/.055);outer=smooth((.98-rad)/.15);m=pupil*outer;ring=np.exp(-((rad-.68)/.23)**2)
   base=np.stack((7+m*(160+64*ring+18*flecks),12+m*(82+77*ring+12*flecks),16+m*(12+19*ring+9*flecks)),-1);hh=.025*ring+.009*flecks;rr=.25+.17*(1-m)
  elif name=='dark':
   t=(n-.5)*9+(a-.5)*8;base=np.stack((10+t,22+t,29+t),-1);hh=.05*n;rr=.64+0*n
  else:
   t=(n-.5)*15+(a-.5)*9;base=np.stack((76+t,91+t,84+t),-1);hh=.05*n;rr=.62+0*n
  # UV gutters copied from island edge into 7px padding.
  sl=(slice(Y0,Y1+1),slice(X0,X1+1));C[sl]=np.clip(base,0,255);height[sl]=hh;rough[sl]=np.clip(rr,.24,.94)
  g=7
  for A in (C,height,rough):
   A[Y0-g:Y0,X0:X1+1]=A[Y0:Y0+1,X0:X1+1];A[Y1+1:Y1+1+g,X0:X1+1]=A[Y1:Y1+1,X0:X1+1]
   A[Y0-g:Y1+1+g,X0-g:X0]=A[Y0-g:Y1+1+g,X0:X0+1];A[Y0-g:Y1+1+g,X1+1:X1+1+g]=A[Y0-g:Y1+1+g,X1:X1+1]
 dy,dx=np.gradient(height);normal=np.stack((-dx*3.4,dy*3.4,np.ones_like(dx)),axis=-1);normal/=np.linalg.norm(normal,axis=-1,keepdims=True)
 N=(normal*.5+.5)*255;R=np.stack((np.full_like(rough,255),rough*255,np.zeros_like(rough)),axis=-1)
 imgs=[Image.fromarray(np.uint8(np.clip(C,0,255)),'RGB'),Image.fromarray(np.uint8(np.clip(N,0,255)),'RGB'),Image.fromarray(np.uint8(np.clip(R,0,255)),'RGB')]
 for im,n in zip(imgs,('Albedo','Normal_OpenGL','RoughnessMetallic')):im.save(P/'textures'/f'Miremaw_Original_{n}_2048.png',compress_level=7)
 return imgs
# Endpoints and dimensional profiles from original accepted 60-stud source envelope;
# original body is a new distinctive massive head with curved blunt rostrum, wide chest, tapered peduncle.
xp=np.array([-25.35,-24,-22,-19,-15,-10,-5,1,7,12,16,19,23,26,28.2,29.45,30.04])
W=np.array([.12,.85,1.42,2.22,3.85,5.6,6.85,7.8,8.70,9.25,9.43,9.38,8.7,7.75,5.7,3.4,.05])
T=np.array([.30,1.25,1.83,2.95,4.4,5.85,6.7,7.22,7.65,7.88,7.98,7.95,7.45,6.7,5.35,3.2,-2.11])
B=np.array([-.30,-.90,-1.3,-1.9,-2.85,-4.0,-4.95,-5.95,-6.65,-7.15,-7.58,-7.82,-7.55,-6.7,-5.7,-4.65,1.63])
SE=np.array([0,0,0,0,0,0,0,0,-1.25,-1.3,-1.36,-1.44,-1.65,-1.95,-2.30,-2.65,-2.19])
wfun,tfun,bfun,sfun=(PchipInterpolator(xp,v) for v in (W,T,B,SE))
def surf(x,t):
 x=np.clip(x,xp[0],xp[-1]);a=t%(2*np.pi);a=min(a,2*np.pi-a);s=1 if (t%(2*np.pi))<=np.pi else -1
 w=float(wfun(x));top=float(tfun(x));bottom=float(bfun(x));se=float(sfun(x));co=np.cos(a);si=np.sin(a)
 oldy=(top+bottom)/2-(top-bottom)/2*np.sign(co)*abs(co)**.89;oldz=w*abs(si)**.92
 # Broad half-elliptic head with flattened mouth basal section, changing continuously near shoulder.
 blend=float(smooth((x-10.5)/7.0))
 nh=np.interp(a,[0,np.pi/6,np.pi/3,np.pi/2,2*np.pi/3,5*np.pi/6,np.pi],[se+.035,se+.035,se+.07,se+.73,se+(top-se)*.55,se+(top-se)*.91,top])
 nz=w*np.interp(a,[0,np.pi/6,np.pi/3,np.pi/2,2*np.pi/3,5*np.pi/6,np.pi],[0,.48,.865,1,.91,.55,0])
 return np.array([x,oldy*(1-blend)+nh*blend,s*(oldz*(1-blend)+nz*blend)])
def sn(x,t):
 u=surf(x+.016,t)-surf(x-.016,t);v=surf(x,t+.003)-surf(x,t-.003);return unit(np.cross(u,v))
# Body weights smoothly follow existing Spine/Head rig, not new motion design.
chain=[(-25.5,6),(-22.5,4),(-18.3,3),(-13.7,2),(-9.5,1),(7.5,1),(15,0),(30.1,0)]
def mixw(x):
 for (a,i),(b,j)in zip(chain,chain[1:]):
  if x<=b:
   q=float(smooth((x-a)/(b-a)));return {i:1.} if i==j else {i:1-q,j:q}
 return {0:1.}
def weights(a,b,t):
 out={};a={a:1.} if isinstance(a,int)else a;b={b:1.}if isinstance(b,int)else b
 for k,v in a.items():out[k]=out.get(k,0)+(1-t)*v
 for k,v in b.items():out[k]=out.get(k,0)+t*v
 return out
class Mesh:
 def __init__(self,n):self.n=n;self.pos=[];self.uv=[];self.w=[];self.tri=[];self.parts=[]
 def add(self,verts,uvs,ws,faces,role,flat=0):
  V=np.array(verts,float);F=np.array(faces,int);assert len(V)==len(uvs)==len(ws);n=len(self.pos)
  cr=np.cross(V[F[:,1]]-V[F[:,0]],V[F[:,2]]-V[F[:,0]]);ar=np.linalg.norm(cr,axis=1);assert np.min(ar)>1e-8,(role,np.min(ar))
  volume=float(np.sum(np.einsum('ij,ij->i',V[F[:,0]],np.cross(V[F[:,1]],V[F[:,2]])))/6)
  if volume<0:F=F[:,[0,2,1]];volume=-volume
  if flat>0:
   indices=F.ravel();V=V[indices];uvs=[uvs[i]for i in indices];ws=[ws[i]for i in indices];F=np.arange(len(V)).reshape(-1,3)
  self.pos.extend(V);self.uv.extend(uvs);self.w.extend(ws);self.tri.extend(F+n);self.parts.append({'Role':role,'VertexStart':n,'VertexCount':len(V),'TriangleStart':len(self.tri)-len(F),'Triangles':len(F),'SignedVolume':volume,'FacetingBlend':flat})
 def arrays(self):
  V=np.array(self.pos,dtype='<f4');uvs=np.array(self.uv,dtype='<f4');T=np.array(self.tri,dtype='<u4');J=np.zeros((len(V),4),dtype='<u2');W=np.zeros((len(V),4),dtype='<f4')
  for i,m in enumerate(self.w):
   p=sorted(m.items(),key=lambda kv:-kv[1])[:4];z=sum(v for k,v in p)
   for n,(k,v)in enumerate(p):J[i,n]=k;W[i,n]=v/z
  # Smooth normals across explicit UV seams using coordinate weld. Independent component crests preserve real shape.
  N=np.zeros_like(V,float);p0,p1,p2=V[T[:,0]],V[T[:,1]],V[T[:,2]];cs=np.cross(p1-p0,p2-p0)
  for k in range(3):np.add.at(N,T[:,k],cs)
  FN=N.copy();FN/=np.maximum(np.linalg.norm(FN,axis=1,keepdims=True),1e-12)
  # Weld only within each independently authored closed part (not body and attached details).
  for part in self.parts:
   s=part['VertexStart'];e=s+part['VertexCount'];q=np.round(V[s:e],6);_,inv=np.unique(q,axis=0,return_inverse=True);A=np.zeros((int(inv.max())+1,3));np.add.at(A,inv,N[s:e]);a=A[inv];a/=np.maximum(np.linalg.norm(a,axis=1,keepdims=True),1e-12);blend=part['FacetingBlend'];N[s:e]=a*(1-blend)+FN[s:e]*blend
  N/=np.maximum(np.linalg.norm(N,axis=1,keepdims=True),1e-12);return V,N.astype('<f4'),uvs,J,W,T
def rings(mesh,sections,N,fn,uvfn,wfn,role,flat=0):
 V=[];U=[];W=[];F=[]
 for i,q in enumerate(sections):
  for j in range(N+1):
   th=2*np.pi*j/N;V.append(fn(q,th));U.append(uvfn(q,j/N));W.append(wfn(q,th))
 for i in range(len(sections)-1):
  for j in range(N):
   a=i*(N+1)+j;b=a+1;c=a+N+1;d=c+1;F.extend(((a,c,d),(a,d,b)))
 for i in (0,len(sections)-1):
  n=len(V);pts=V[i*(N+1):i*(N+1)+N]
  V.append(np.mean(pts,axis=0));U.append(uvfn(sections[i],.5));W.append(wfn(sections[i],0))
  for j in range(N):F.append((n,i*(N+1)+j,i*(N+1)+j+1)if i==0 else(n,i*(N+1)+j+1,i*(N+1)+j))
 mesh.add(V,U,W,F,role,flat)
# mandible exact rest geometry is broad and low. Real pleats displaced along longitudinal underside.
jx=np.array([11.4,13,16,19,22,25,27.2,28.8,29.65])
jw=np.array([.65,5.8,9.08,9.24,8.90,8.05,6.85,4.8,1.25])
jb=np.array([-5.6,-6.75,-7.7,-8.0,-7.85,-7.35,-6.5,-5.2,-3.5])
jt=np.array([-5.45,-1.67,-1.46,-1.54,-1.69,-1.94,-2.16,-2.37,-2.55])
jwf,jbf,jtf=(PchipInterpolator(jx,z)for z in (jw,jb,jt))
def jaw(x,t):
 a=t%(2*np.pi);a=min(a,2*np.pi-a);side=1 if t%(2*np.pi)<=np.pi else -1
 w=float(jwf(x));b=float(jbf(x));top=float(jtf(x));f=float(smooth((x-12)/5));q=float(smooth((29.6-x)/3))
 # Bottom arc in ventral region. Keep flat upper lip contact and physically rounded side.
 y=np.interp(a,[0,np.pi/6,np.pi/3,np.pi/2,2*np.pi/3,5*np.pi/6,np.pi],[b,b+.12*(top-b),b+.40*(top-b),top-.52,top-.07,top,top])
 z=w*np.interp(a,[0,np.pi/6,np.pi/3,np.pi/2,2*np.pi/3,5*np.pi/6,np.pi],[0,.44,.82,1,.89,.51,0])
 groove=.32*(.5+.5*np.cos(a*22+np.sin(x*.23)))*f*q*(1-smooth((a-1.38)/.35))
 y-=groove*max(0,np.cos(a));z+=groove*np.sin(a)
 return np.array([x,y,side*z])
# Seated organic scute patches mapped to actual body surface; closed, buried rim, ridged dome.
def patch(mesh,x,t,ax,at,depth,seed,role='Scute',region='scute',n=7):
 rng=np.random.default_rng(seed);V=[];U=[];W=[];F=[];A=np.arange(n)*2*np.pi/n+rng.uniform(-.09,.09,n);A.sort();rr=rng.uniform(.91,1.08,n)
 # rim and ridge rings over same surface; buried underside independent from smooth outer plate.
 for ring,raise_ in ((1.,-.12),(.92,.065),(.59,depth*.70)):
  for a,r in zip(A,rr):
   xx=x+ax*ring*r*np.cos(a);tt=t+at*ring*r*np.sin(a)*(.80+.2*np.cos(a));co=surf(xx,tt)+sn(xx,tt)*raise_;V.append(co);U.append(uv(region,.5+.46*ring*np.cos(a),.5+.46*ring*np.sin(a)));W.append(mixw(xx))
 top=len(V);co=surf(x+ax*.38,t)+sn(x+ax*.38,t)*depth;V.append(co);U.append(uv(region,.58,.49));W.append(mixw(x))
 bottom=len(V);V.append(surf(x,t)-sn(x,t)*.21);U.append(uv(region,.5,.5));W.append(mixw(x))
 for j in range(n):
  k=(j+1)%n
  for i in (0,1):
   a=i*n+j;b=i*n+k;c=(i+1)*n+j;d=(i+1)*n+k;F.extend(((a,c,d),(a,d,b)))
  F+= [(2*n+j,top,2*n+k),(bottom,j,k)]
 mesh.add(V,U,W,F,role,.66)
def tube(mesh,points,radii,region,role,bone,n=9,weightfn=None):
 pts=np.asarray(points,float);V=[];U=[];W=[];F=[]
 for i,(p,r)in enumerate(zip(pts,radii)):
  d=unit(pts[min(i+1,len(pts)-1)]-pts[max(i-1,0)]);ref=np.array([0,1,0]) if abs(d[1])<.92 else np.array([0,0,1]);u=unit(np.cross(d,ref));v=unit(np.cross(d,u))
  for j in range(n):
   a=j*2*np.pi/n;V.append(p+r*(u*np.cos(a)+v*np.sin(a)));U.append(uv(region,i/(len(pts)-1),j/n));W.append(weightfn(i,p)if weightfn else {bone:1})
 for i in range(len(pts)-1):
  for j in range(n):
   a=i*n+j;b=i*n+(j+1)%n;c=(i+1)*n+j;d=(i+1)*n+(j+1)%n;F.extend(((a,c,d),(a,d,b)))
 for i in (0,len(pts)-1):
  k=len(V);V.append(pts[i]);U.append(uv(region,i/(len(pts)-1),.5));W.append(weightfn(i,pts[i])if weightfn else {bone:1})
  for j in range(n):F.append((k,i*n+j,i*n+(j+1)%n)if i==0 else (k,i*n+(j+1)%n,i*n+j))
 mesh.add(V,U,W,F,role)
def fin(mesh,stations,region,bone,n,role):
 # Each station center plus fore-aft chord halfwidth and section thickness.
 # Closed swept lenticular hydrofoil, stretched fin rays in texture along span.
 V=[];U=[];W=[];F=[]
 centers=np.array([a[:3]for a in stations],float)
 for k,p in enumerate(centers):
  chord=stations[k][3];thick=stations[k][4];d=unit(centers[min(k+1,len(centers)-1)]-centers[max(k-1,0)]);ax=np.array([1.,0.,0.]);ny=unit(np.cross(d,ax))
  for j in range(n+1):
   a=j/n*2*np.pi;co=p+ax*chord*np.cos(a)+ny*thick*np.sin(a);V.append(co);U.append(uv(region,k/(len(centers)-1),.5+.5*np.cos(a)));W.append(weights(mixw(co[0]),bone,min(1,.52+.48*k)))
 for k in range(len(centers)-1):
  for j in range(n):
   a=k*(n+1)+j;b=a+1;c=a+n+1;d=c+1;F.extend(((a,c,d),(a,d,b)))
 for k in (0,len(centers)-1):
  m=len(V);V.append(centers[k]);U.append(uv(region,k/(len(centers)-1),.5));W.append(weights(mixw(centers[k][0]),bone,min(1,.52+.48*k)))
  for j in range(n):F.append((m,k*(n+1)+j,k*(n+1)+j+1)if k==0 else (m,k*(n+1)+j+1,k*(n+1)+j))
 mesh.add(V,U,W,F,role)
def tail(mesh,n):
 # One continuous vertical caudal fin contour, original broad forked outline.
 # Polygon with bent rear edges; concentric relief ring gives actual thickness; tail skin smoothly weighted.
 Q=np.array([[-21.8,0.0],[-22.7,2.35],[-24.0,4.65],[-26.1,7.65],[-29.75,9.05],[-30.,8.3],[-27.3,3.7],[-26.35,.6],[-26.28,-.55],[-27.65,-3.9],[-29.85,-8.65],[-30,-8.7],[-28.2,-7.2],[-25.1,-4.8],[-22.8,-2.0]])
 if n<11:Q=Q[np.array([0,1,3,4,5,7,8,10,11,13,14])]
 c=np.array([-25.0,.05]);V=[];U=[];W=[];F=[];N=len(Q)
 def wt(x):
  return weights(5,6,float(smooth((-x-22.7)/3.5))) if x>-26.2 else weights(6,7,float(smooth((-x-26.0)/3.4)))
 for radius,z in ((1,0),(.68,.32),(.68,-.32)):
  for q in Q:
   xx,yy=c+(q-c)*radius;zz=z*(1-min(.85,abs(yy)/11));V.append((xx,yy,zz));U.append(uv('fin',(-xx-21.8)/8.2,(yy+8.7)/18));W.append(wt(xx))
 for z in (.42,-.42):V.append((c[0],c[1],z));U.append(uv('fin',.42,.5));W.append(wt(c[0]))
 for j in range(N):
  k=(j+1)%N;F.extend(((j,N+j,N+k),(j,N+k,k),(j,k,2*N+k),(j,2*N+k,2*N+j),(N+j,3*N,N+k),(2*N+j,2*N+k,3*N+1)))
 mesh.add(V,U,W,F,'CaudalForkedLobe')
def eye(mesh,x,t,quality,side):
 S=surf(x,t);N=sn(x,t);A=unit(np.array([1.,0,0])-N*N[0]);B=unit(np.cross(N,A));r=1.08
 # Dark recessed orbital bed and amber corneal lens, separately closed, seated into skull.
 def lens(rx,ry,back,front,region,role,steps):
  V=[];U=[];W=[];F=[];K=3 if quality>=1 else 2;L=steps
  for k in range(K+1):
   rad=(.1 if k==0 else .22+.78*k/K);depth=front*(1-rad**2)**.65
   for j in range(L+1):
    a=j/L*2*np.pi;co=S+N*depth+A*rx*rad*np.cos(a)+B*ry*rad*np.sin(a);V.append(co);U.append(uv(region,.5+.475*rad*np.cos(a),.5+.475*rad*np.sin(a)));W.append({0:1})
  for k in range(K):
   for j in range(L):
    a=k*(L+1)+j;b=a+1;c=a+L+1;d=c+1;F.extend(((a,c,d),(a,d,b)))
  for upper,k in ((True,0),(False,K)):
   ix=len(V);V.append(S+N*(front if upper else -back));U.append(uv(region,.5,.5));W.append({0:1})
   for j in range(L):F.append((ix,k*(L+1)+j,k*(L+1)+j+1)if upper else(ix,k*(L+1)+j+1,k*(L+1)+j))
  mesh.add(V,U,W,F,role)
 lens(1.43,.85,.35,.20,'dark','OrbitalDarkSocket_'+side,18 if quality==2 else 12)
 # Lens rests over actual socket, dark outer ring remains around amber eye.
 lens(1.14,.66,.24,.44,'eye','AmberIrisCornea_'+side,24 if quality==2 else 16 if quality==1 else 12)
 # Brow is long angular shape rather than round bolt around eye.
 patch(mesh,x+.36,t+(.125 if t<np.pi else -.125),1.78,.095,.56,846 if side=='L'else 847,'AngularOrbitalBrow_'+side,n=7 if quality==2 else 6)
 patch(mesh,x+1.36,t+(.095 if t<np.pi else -.095),1.04,.10,.39,848 if side=='L'else 849,'ForwardOrbitalCrest_'+side,n=6)
def barnacle(mesh,x,t,r,h,seed,q):
 rng=np.random.default_rng(seed);s=surf(x,t);N=sn(x,t);A=unit(np.array([1.,0,0])-N*N[0]);B=unit(np.cross(N,A));n=8 if q==2 else 6;V=[];U=[];W=[];F=[]
 A0=rng.uniform(0,np.pi);rr=rng.uniform(.83,1.15,n)
 # actual annular hollow depression with polygon wall and bottom cap, independent closed solid.
 for rad,hei in ((1,-.13),(1.06,h*.35),(.66,h),(.36,h*.89),(.28,h*.28)):
  for j in range(n):
   a=A0+2*np.pi*j/n;pos=s+N*hei+r*rr[j]*rad*(A*np.cos(a)+B*np.sin(a));V.append(pos);U.append(uv('stone',.5+.43*rad*np.cos(a),.5+.43*rad*np.sin(a)));W.append(mixw(x))
 for k in range(4):
  for j in range(n):
   l=(j+1)%n;a=k*n+j;b=k*n+l;c=(k+1)*n+j;d=(k+1)*n+l;F.extend(((a,c,d),(a,d,b)))
 for k,hh in ((0,-.17),(4,h*.22)):
  m=len(V);V.append(s+N*hh);U.append(uv('stone',.5,.5));W.append(mixw(x))
  for j in range(n):F.append((m,k*n+j,k*n+(j+1)%n)if k==0 else(m,k*n+(j+1)%n,k*n+j))
 mesh.add(V,U,W,F,'SeatedBarnacleCorallite')
def generate(q):
 b=Mesh('Body');d=Mesh('Details');nx=[25,41,66][q];nr=[16,24,36][q];xx=np.unique(np.r_[np.linspace(xp[0],xp[-1],nx),[11.,13.,16.,19.,23.,26.,28.2,29.45]])
 # Tiny x endpoint ring at nose retains rounded flat terminal snout, exact canonical max.
 rings(b,xx,nr,surf,lambda x,v:uv('skin',(x-xp[0])/(xp[-1]-xp[0]),v),lambda x,t:mixw(x),'MainParametricBody')
 jn=[17,28,41][q];jr=[20,30,44][q];xj=np.linspace(jx[0],jx[-1],jn)
 rings(d,xj,jr,jaw,lambda x,v:uv('jaw',(x-jx[0])/(jx[-1]-jx[0]),v),lambda x,t:weights(mixw(x),16,float(smooth((x-12)/5))),'PleatedMandible')
 # correct jaw joint index in exact old order = 16; Lure is17.
 for s in (1,-1):
  bone=12 if s>0 else 13
  # fin leading shoulder rooted deeply into side, long swept back, pronounced marine profile.
  fin(d,[(11.6,-2.6,s*8.10,3.4,.54),(8.5,-3.4,s*9.26,3.5,.39),(4.1,-5.15,s*9.94,2.7,.26),(-.3,-7.15,s*10.00,1.44,.13),(-3.0,-8.15,s*9.65,.16,.04)],'fin',bone,[8,10,14][q],f'PectoralHydrofoil_{s}')
  pb=10 if s>0 else 11
  fin(d,[(1.45,-4.72,s*3.36,2.5,.35),(-1.0,-5.9,s*5.67,2.05,.22),(-4.2,-7.35,s*7.15,1.15,.13),(-6.15,-8.20,s*7.25,.11,.038)],'fin',pb,[8,10,12][q],f'PelvicHydrofoil_{s}')
 fin(d,[(-1.15,6.76,0,5.7,.48),(-4,8.0,0,4.4,.35),(-8.9,9.0,0,2.6,.20),(-13.15,9.55,0,.2,.04)],'fin',9,[8,10,12][q],'DorsalSweptBlade')
 fin(d,[(-10.6,-3.1,0,3.9,.38),(-13.1,-4.7,0,3.2,.25),(-16.9,-6.3,0,1.4,.14),(-19.1,-7.3,0,.12,.04)],'fin',8,[8,10,12][q],'AnalSweptBlade')
 tail(d,[9,12,16][q])
 # Controlled organic armor bands: long longitudinal dorsal sweep and small asymmetric cheek plates.
 rng=np.random.default_rng(924)
 for row,(ct,tf,spacing,ax,at,deep) in enumerate([(np.pi,0,3.75,2.12,.19,.50),(2.68,0,3.35,1.94,.17,.36),(3.60,0,3.35,1.94,.17,.36),(2.24,0,3.35,1.86,.16,.25),(4.04,0,3.35,1.86,.16,.25),(1.82,0,3.65,2.06,.14,.22),(4.46,0,3.65,2.06,.14,.22)]):
  if q==0 and row not in(0,1,2):continue
  if q==1 and row in(5,6):continue
  stride=spacing*(1.55 if q==0 else 1.15 if q==1 else 1)
  for k,x in enumerate(np.arange(-17+row*.45,20.1,stride)):
   # Blend downstream scale sizes; head brow/scutes get shorter.
   z=x+rng.uniform(-.19,.19);a=ct+rng.uniform(-.027,.027);s=float(np.clip((z+23)/16,.42,1));patch(d,z,a,ax*s,at*(.8+.2*s),deep*s,3100+row*100+k,n=6 if q==0 else 7)
 # Strong unique crown plates near forehead and rear cheeks, not overlapping eye aperture.
 for row,(x,t,a,bv,h)in enumerate([(19,2.78,1.75,.16,.48),(22.4,2.85,1.66,.14,.40),(25.1,2.95,1.36,.12,.31),(19,3.50,1.75,.16,.48),(22.4,3.43,1.66,.14,.40),(25.1,3.33,1.36,.12,.31),(17.4,1.93,1.54,.10,.26),(17.4,4.35,1.54,.10,.26)]):
  if q<1 and row not in(1,4):continue
  patch(d,x,t,a,bv,h,713+row,'CrownKeratinShield',n=7)
 for s,t in [('L',1.985),('R',2*np.pi-1.985)]:eye(d,23.45,t,q,s)
 # Encrustation: a few asymmetric coherent barnacle colonies on living head rather than noisy sprinkles.
 clusters=[(19.8,2.9),(13.5,2.99),(22.7,3.49),(9.3,3.31)]
 for k,(x,t)in enumerate(clusters):
  if q==0 and k not in(0,2):continue
  for i in range([2,4,8][q]):
   a=2*np.pi*i/8+k*.37;rad=.18+.7*np.sqrt((i+.2)/8)
   xx=x+rad*np.cos(a);tt=t+.10*rad*np.sin(a);r=float(rng.uniform(.19,.36));hh=float(rng.uniform(.19,.40));barnacle(d,xx,tt,r,hh,912+k*100+i,q)
 # Sparse branching deep-water coral over encrusted shoulder/high brow, actual attached organic tubes.
 if q>=1:
  for i,(x,t)in enumerate(((12.7,2.83),(20.5,3.12),(8.2,3.49))):
   s=surf(x,t);N=sn(x,t);base=s-N*.10;tip=s+N*1.13+np.array([-.30,0,.08])
   maxh=9.68;tip[1]=min(maxh,tip[1])
   pts=[base,s+N*.46,tip];tube(d,pts,[.18,.135,.065],'coral','AttachedCoralGrowth',0 if x>15 else 1,n=7)
   for side in (-1,1):
    a=pts[1];e=tip+np.array([-.16,.12,side*.35]);e[1]=min(e[1],9.71);tube(d,[a,a+(e-a)*.53,e],[.11,.08,.043],'coral','AttachedBranch',0 if x>15 else 1,n=6)
 # Curved lower ventral mouth barbels, sculpted from root to thin end and swept back in stream.
 for s in (1,-1):
  for i in range([1,2,3][q]):
   x=25.7-i*1.97;a=1.12+i*.10 if s>0 else 2*np.pi-(1.12+i*.10);root=jaw(x,a);root[2]+=s*.08
   end=root+np.array([-4.1-i*.35,-.75-i*.09,s*(.31+.05*i)]);end[1]=max(end[1],-8.55);end[2]=np.clip(end[2],-10.1,10.1)
   mid=root+np.array([-1.35,-.65,s*.42]);mid[2]=np.clip(mid[2],-10.1,10.1)
   tube(d,[root,root+(.45*(mid-root)),mid,mid*.48+end*.52,end],[.19,.16,.10,.055,.024],'filament','TrailingVentralSensoryFilament',16,n=7 if q==2 else 6)
 return b,d
# Source-preserving glTF construction. Only new geometry and material, exactly same nodes and bind hierarchy.
def export(q,imgs):
 tier=['LOD2','LOD1','Near'][q];original=SRC/('Creature_Miremaw_A.glb'if q==2 else f'Creature_Miremaw_A_{tier}.glb');old,raw=read(original);nodes=copy.deepcopy(old['nodes']);skin=copy.deepcopy(old['skins']);anim=copy.deepcopy(old.get('animations',[]))
 origj=[old['nodes'][n]['name']for n in old['skins'][0]['joints']]
 assert origj==['Head','Spine_01','Spine_02','Spine_03','Spine_04','Tail_01','Tail_02','Tail_03','Anal','Dorsal','Pelvic_L','Pelvic_R','Pectoral_L','Pectoral_R','PlateAnchor_01','PlateAnchor_02','Jaw','Lure']
 new={'asset':{'version':'2.0','generator':'Original parametric marine art / source-only'},'scene':old['scene'],'scenes':copy.deepcopy(old['scenes']),'nodes':nodes,'skins':skin,'animations':anim,'meshes':[],'bufferViews':[],'accessors':[],'materials':[],'images':[],'textures':[],'samplers':[{'magFilter':9729,'minFilter':9987,'wrapS':33071,'wrapT':33071}]};bin=bytearray()
 def view(data,target=None):
  bin.extend(b'\0'*((-len(bin))%4));i=len(new['bufferViews']);v={'buffer':0,'byteOffset':len(bin),'byteLength':len(data)}
  if target:v['target']=target
  new['bufferViews'].append(v);bin.extend(data);return i
 def access(A,typ,component,target=None,mm=False):
  A=np.ascontiguousarray(A);i=len(new['accessors']);v={'bufferView':view(A.tobytes(),target),'componentType':component,'count':len(A),'type':typ}
  if mm:v.update(min=np.atleast_1d(A.min(axis=0)).tolist(),max=np.atleast_1d(A.max(axis=0)).tolist())
  new['accessors'].append(v);return i
 mapping={}
 def copyaccess(i):
  if i in mapping:return mapping[i]
  src=old['accessors'][i];A=arr(old,raw,i);ni=access(A,src['type'],src['componentType'])
  for k in ('min','max','normalized','name'):
   if k in src:new['accessors'][ni][k]=copy.deepcopy(src[k])
  mapping[i]=ni;return ni
 skin[0]['inverseBindMatrices']=copyaccess(skin[0]['inverseBindMatrices'])
 for an in anim:
  for sp in an['samplers']:
   sp['input']=copyaccess(sp['input']);sp['output']=copyaccess(sp['output'])
 ms=generate(q);triangle=0;manifest=[]
 for mesh in ms:
  V,N,U,J,W,F=mesh.arrays();assert np.isfinite(V).all() and np.isfinite(N).all();assert np.min(W)>=0 and np.max(abs(W.sum(1)-1))<1e-6
  at={name:access(a,typ,cp,34962,mm)for name,a,typ,cp,mm in [('POSITION',V,'VEC3',5126,True),('NORMAL',N,'VEC3',5126,False),('TEXCOORD_0',U,'VEC2',5126,False),('JOINTS_0',J,'VEC4',5123,False),('WEIGHTS_0',W,'VEC4',5126,False)]}
  idx=access(F.ravel().astype('<u4'),'SCALAR',5125,34963,True);new['meshes'].append({'name':'Miremaw_Original_'+mesh.n,'primitives':[{'attributes':at,'indices':idx,'material':0,'mode':4}]});triangle+=len(F);assert len(F)<20000
  manifest.append({'Name':mesh.n,'Triangles':len(F),'Vertices':len(V),'Bounds':[V.min(0).tolist(),V.max(0).tolist()],'Components':mesh.parts})
 S=[512,1024,2048][q]
 for i,im in enumerate(imgs):
  if im.size!=(S,S):im=im.resize((S,S),Image.Resampling.LANCZOS)
  # OpenGL normal direction is renormalized at mip authoring.
  if i==1 and S<2048:
   a=np.asarray(im,float)/255*2-1;a/=np.maximum(np.linalg.norm(a,axis=-1,keepdims=True),1e-8);im=Image.fromarray(np.uint8(np.clip((a*.5+.5)*255,0,255)),'RGB')
  z=io.BytesIO();im.save(z,format='PNG',compress_level=7)
  new['images'].append({'bufferView':view(z.getvalue()),'mimeType':'image/png','name':['OriginalNavyAlbedo','OriginalReliefNormal','OriginalRoughnessMetallic'][i]});new['textures'].append({'sampler':0,'source':i})
 new['materials']=[{'name':'Miremaw_Original_LivingNavySkin_Atlas','doubleSided':False,'pbrMetallicRoughness':{'baseColorTexture':{'index':0},'baseColorFactor':[1,1,1,1],'metallicFactor':0.,'roughnessFactor':1.,'metallicRoughnessTexture':{'index':2}},'normalTexture':{'index':1,'scale':.76}}]
 output=P/'raw'/f'Miremaw_OriginalVisual_{tier}.glb';wr(output,new,bytes(bin))
 chk,b=read(output);assert chk['nodes']==old['nodes'];assert np.array_equal(arr(chk,b,skin[0]['inverseBindMatrices']),arr(old,raw,old['skins'][0]['inverseBindMatrices']))
 for oldan,newan in zip(old.get('animations',[]),chk['animations']):
  assert oldan['channels']==newan['channels'] and oldan.get('name')==newan.get('name')
  for a,c in zip(oldan['samplers'],newan['samplers']):
   assert all(np.array_equal(arr(old,raw,a[key]),arr(chk,b,c[key]))for key in ('input','output'))
 # Overall visual bounding box.
 mn=np.min([i['Bounds'][0]for i in manifest],axis=0);mx=np.max([i['Bounds'][1]for i in manifest],axis=0)
 row={'Tier':tier,'OriginalSourceSHA256':H(original),'RawPath':str(output.relative_to(P)),'RawSHA256':H(output),'Bytes':output.stat().st_size,'SourceSkinBindMatricesByteExact':True,'SourceNodeHierarchyExactlyUnchanged':True,'HistoricalMotionRecordsAndSamplesUnchanged':True,'TextureSize':S,'TotalTriangles':triangle,'Bounds':[mn.tolist(),mx.tolist()],'Components':manifest}
 print(tier,triangle,mn,mx,row['RawSHA256'],flush=True);return row
if __name__=='__main__':
 for folder in ('raw','textures','reports'): (P/folder).mkdir(exist_ok=True)
 imgs=texture_atlas();rows=[export(q,imgs)for q in (2,1,0)]
 proof={'SourceOnly':True,'GameplayActivated':False,'NativeStudioVerified':False,'NoOriginalSourceEdits':True,'VisualOnlyAsset':True,'ReferenceBiology':['https://www.fisheries.noaa.gov/feature-story/whale-story-necropsy-reveals-health-species-and-ocean','https://www.fisheries.noaa.gov/feature-story/12-shark-facts-may-surprise-you','https://cd2-www.fisheries.noaa.gov/new-england-mid-atlantic/atlantic-highly-migratory-species/shark-identification-cooperative-shark-0','https://oceanexplorer.noaa.gov/ocean-fact/coral-water/'],'SkillsApplied':{'FieldkitArt':'Stud axes, exact skin/pivot, actual mesh budget, UV gutters and OpenGL normal, fresh import and camera review','ConceptArtProvided':'Bold coherent silhouette; limited navy/amber art palette; meaningful geometric facets. User texture/detail requirement supersedes flat-only concept guidance.','BlenderReferenceMatch':'Inspect biological source and owner reference, compare actual head/side/three-quarter staged silhouette and iterate','BlenderProcedural':'Editable analytic PCHIP profile surfaces, controlled surface-seated organic scutes, real hydrofoil sections and articulated ventral pleats; authored atlas maps.'},'Rows':rows}
 (P/'reports/MIREMAW_ACTUAL_SOURCE_GENERATION.json').write_text(json.dumps(proof,indent=2)+'\n')
