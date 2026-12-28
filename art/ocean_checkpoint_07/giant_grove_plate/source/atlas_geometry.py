"""Original procedural reef and freshwater flora assets, Blender 4.3.
Blender X/Y horizontal, +Z vertical. glTF/Roblox +Y up, local ground origin.
Run blender -b -t 4 -P build_reef.py -- [asset/all] [--quick/--render-all]
"""
from pathlib import Path
import bpy, math, random, json, sys, os, hashlib
from mathutils import Vector
from math import sin,cos,pi,sqrt
ROOT=Path(__file__).resolve().parent.parent
TEX=(ROOT/'texture_dependency') if (ROOT/'texture_dependency'/'AtlasLayout.json').exists() else (ROOT.parent/'reef_and_lighting'/'textures');MOD=ROOT/'assets';PRE=ROOT/'previews'
for p in (MOD,PRE):p.mkdir(exist_ok=True)
ATLAS=json.loads((TEX/'AtlasLayout.json').read_text())['MaterialTiles']
V=Vector
def clamp(x,a,b):return min(b,max(a,x))
def reset():
 bpy.ops.object.select_all(action='SELECT');bpy.ops.object.delete(use_global=False)
 for m in list(bpy.data.meshes):
  if m.users==0:bpy.data.meshes.remove(m)
 for m in list(bpy.data.materials):
  if m.users==0:bpy.data.materials.remove(m)
def mat(name,glow=False,deep=False):
 m=bpy.data.materials.new(name);m.use_nodes=True;m.use_backface_culling=False;ns=m.node_tree.nodes;ln=m.node_tree.links
 p=ns.get('Principled BSDF');p.inputs['Metallic'].default_value=0
 p.inputs['Roughness'].default_value=.6
 def image(key,color=True):
  n=ns.new('ShaderNodeTexImage');n.name=key
  prefix='DeepAtlas' if deep and glow and key in ('BaseColor','Emissive') else 'ReefAtlas'
  n.image=bpy.data.images.load(str(TEX/f'{prefix}_{key}.png'),check_existing=True)
  n.image.colorspace_settings.name='sRGB' if color else 'Non-Color';n.interpolation='Linear';n.extension='EXTEND'
  return n
 base=image('BaseColor');nm=image('Normal',False);rm=image('Roughness',False)
 ln.new(base.outputs['Color'],p.inputs['Base Color']);ln.new(rm.outputs['Color'],p.inputs['Roughness'])
 normal=ns.new('ShaderNodeNormalMap');normal.inputs['Strength'].default_value=.55;ln.new(nm.outputs['Color'],normal.inputs['Color']);ln.new(normal.outputs['Normal'],p.inputs['Normal'])
 if glow:
  em=image('Emissive');ln.new(em.outputs['Color'],p.inputs['Emission Color']);p.inputs['Emission Strength'].default_value=(.75 if glow is True else float(glow))
 return m
def uv_tile(key,u,v):
 i,j=ATLAS[key];margin=.025
 return ((i+margin+(1-2*margin)*clamp(u,0,1))/4,1-(j+margin+(1-2*margin)*(1-clamp(v,0,1)))/4)
class Geo:
 def __init__(self,lod,seed):
  self.lod=lod;self.seed=seed;self.r=random.Random(seed);self.batches={};self.count={}
 def rng(self,*args):
  return random.Random(int.from_bytes(hashlib.sha256(repr((self.seed,args)).encode()).digest()[:8],'little'))
 def batch(self,key):
  group='Crystal' if key=='crystal' else 'Luminous' if key=='glow' else 'Organics'
  if group not in self.batches:self.batches[group]=[[],[],[]]
  return self.batches[group]
 def mesh(self,key,verts,faces,uvs,smooth=True):
  batch=self.batch(key);b=len(batch[0]);batch[0].extend(verts);batch[1].extend([[i+b for i in face] for face in faces])
  batch[2].extend([([uv_tile(key,*uvs[i]) for i in face],smooth)for face in faces])
  self.count[key]=self.count.get(key,0)+sum(len(f)-2 for f in faces)
 def tube(self,key,pts,radii,sides=None,phase=None,wave=.055,caps=True):
  pts=list(map(V,pts));radii=list(radii);sides=sides or (5 if self.lod else 7)
  phase=self.rng("tube",key,tuple(pts[0]),tuple(pts[-1])).uniform(0,2*pi)if phase is None else phase
  if (key.startswith("coral_") or key=="anemone")and max(radii)>.040:
   direction=(pts[-1]-pts[-2]).normalized();tip=radii[-1]
   # Rounded true coral tips; narrow connecting filaments already intersect.
   if not self.lod and max(radii)>.095:
    pts.extend([pts[-1]+direction*tip*.48,pts[-1]+direction*tip*.85]);radii.extend([tip*.84,tip*.19])
   else:pts.append(pts[-1]+direction*tip*.70);radii.append(tip*.18)
  verts=[];uvs=[];faces=[];n=len(pts)
  for i,(pt,r) in enumerate(zip(pts,radii)):
   axis=(pts[min(i+1,n-1)]-pts[max(i-1,0)]).normalized()
   helper=V((0,0,1)) if abs(axis.z)<.92 else V((1,0,0))
   a=axis.cross(helper).normalized();b=axis.cross(a).normalized()
   for j in range(sides+1):
    t=phase+2*pi*j/sides;rr=r*(1+wave*sin(3*t+i*.47)+.025*cos(5*t-i*.6))
    verts.append(tuple(pt+(a*cos(t)+b*sin(t))*rr));uvs.append((j/sides,i/(n-1)))
  m=sides+1
  for i in range(n-1):
   for j in range(sides):k=i*m+j;faces.append((k,k+1,k+m+1,k+m))
  if caps:
   faces += [tuple(range(sides-1,-1,-1)),tuple((n-1)*m+j for j in range(sides))]
  self.mesh(key,verts,faces,uvs)
 def rock(self,loc,size,key='riverstone',layers=7,seed=None):
  r=self.rng("rock",loc,size,key) if seed is None else random.Random(seed);cx,cy,cz=loc;rx,ry,h=size
  n=10 if self.lod else 18;levels=5 if self.lod else layers
  verts=[];uvs=[];faces=[];theta=r.random()*2*pi
  rockPhase=r.uniform(0,2*pi);shiftx=r.uniform(-.20,.20);shifty=r.uniform(-.16,.16)
  for k in range(levels):
   t=k/(levels-1);prof=(.78+.30*sin(pi*t))*(1-.48*t*t)
   # distinct erosion shelves rather than primitive spheres
   prof*=1+(.08 if k%2==0 else -.02)*sin(pi*t)
   z=cz+h*t
   for j in range(n+1):
    a=theta+2*pi*j/n;i=j%n
    rr=prof*(1+.065*sin(4*a+rockPhase)+.035*sin(7*a-rockPhase))*(1+.035*sin(5*a+k*.3))
    verts.append((cx+(rx*cos(a)*rr)+shiftx*t*rx,cy+ry*sin(a)*rr+shifty*t*ry,z+(0 if k==0 else .04*h*sin(a*3+k))))
    uvs.append((j/n,t))
  m=n+1
  for k in range(levels-1):
   for j in range(n):a=k*m+j;faces.append((a,a+1,a+m+1,a+m))
  faces.append(tuple(range(n-1,-1,-1)));faces.append(tuple((levels-1)*m+j for j in range(n)))
  self.mesh(key,verts,faces,uvs,False)
 def leaf(self,origin,height,width,alpha,key='kelp',bend=.8,twist=.8):
  origin=V(origin);n=5 if self.lod else 11;across=2
  side=V((-sin(alpha),cos(alpha),0));forward=V((cos(alpha),sin(alpha),0))
  v=[];uv=[];f=[];th=.024
  # 2-sided thick tapered ribbon, bowed midrib with scalloped distal edges
  for surf in (1,):
   for i in range(n+1):
    t=i/n;prof=max(.035,sin(pi*t)**.7)*(1-.14*t)
    cx=origin+forward*(bend*t*t)+side*(.12*height*sin(t*pi*1.35))+V((0,0,height*t))
    localSide=side*cos(twist*t)+forward*sin(twist*t)
    for j in range(across+1):
     u=j/across;d=(u-.5)*2
     scallop=1+.10*sin(t*5*pi+.75*d)
     point=cx+localSide*(d*width*.5*prof*scallop)+forward*(.11*width*prof*(1-d*d)+surf*th)+V((0,0,.08*width*d*sin(t*pi)))
     v.append(tuple(point));uv.append((u,t))
  stride=across+1;surface=(n+1)*stride
  for surf in range(1):
   start=surf*surface
   for i in range(n):
    for j in range(across):
     a=start+i*stride+j;face=(a,a+1,a+stride+1,a+stride);f.append(face)
  # The continuous open leaf surface is intentionally two-sided (GLB doubleSided).
  self.mesh(key,v,f,uv)
 def paddle_leaf(self,origin,az,height,length,width,key='eelgrass'):
  # Submerged broad oval/heart-like freshwater leaf, with bent petiole
  # and rounded scallop margin. Unlike either grass or marine ribbons.
  o=V(origin);d=V((cos(az),sin(az),0));side=V((-sin(az),cos(az),0));up=V((0,0,1))
  base=o+d*.39+up*height
  self.tube(key,[o,o+d*.16+up*height*.44,base],[.045,.034,.025],5 if self.lod else 7)
  N=6 if self.lod else 12;M=3 if self.lod else 6;vs=[];uv=[];fs=[]
  for i in range(N+1):
   t=i/N
   # Round broad distal profile rather than pointed spear blades.
   prof=max(.02,sin(pi*t)**.48)*(1-.10*t)
   center=base+d*(length*t)+up*(.34*length*sin(pi*t*1.30)-.13*length*t*t)
   for j in range(M+1):
    u=j/M;q=2*u-1;ruffle=1+.045*sin(8*pi*t+q*1.4)
    p=center+side*(q*width*.5*prof*ruffle)+up*(.13*width*(1-q*q)*prof+.05*width*abs(q)*sin(t*5*pi))
    vs.append(tuple(p));uv.append((u,t))
  m=M+1
  for i in range(N):
   for j in range(M):a=i*m+j;fs.append((a,a+1,a+m+1,a+m))
  self.mesh(key,vs,fs,uv)
 def streamer(self,origin,az,length,width,rise,droop,phase,key='kelp'):
  # True broad hanging marine kelp ribbon with wave, wrinkled margin
  # and twisting midrib. Unlike the straight freshwater eelgrass.
  origin=V(origin);direct=V((cos(az),sin(az),0));side=V((-sin(az),cos(az),0));up=V((0,0,1))
  N=6 if self.lod else 14;M=2 if self.lod else 4;verts=[];uv=[];faces=[]
  for i in range(N+1):
   t=i/N;profile=max(.012,sin(pi*t)**.72)
   center=origin+direct*(length*(t-.12*t*t))+side*(.12*length*sin(t*pi*1.42+phase)*t)+up*(rise*sin(pi*t*.88)-droop*t*t)
   angle=.75*sin(t*pi*1.4+phase);cross=side*cos(angle)+up*sin(angle)
   for j in range(M+1):
    u=j/M;d=(u-.5)*2;ruffle=1+.12*sin(6*pi*t+phase+.9*d)
    p=center+cross*(d*width*.5*profile*ruffle)+up*(.12*width*profile*(1-d*d)+.08*width*abs(d)**2*sin(t*7*pi+phase))
    verts.append(tuple(p));uv.append((u,t))
  m=M+1
  for i in range(N):
   for j in range(M):
    a=i*m+j;faces.append((a,a+1,a+m+1,a+m))
  self.mesh(key,verts,faces,uv)
 def kelp(self,loc,ht=4,width=1.0,count=8,key='kelp'):
  x,y,z=loc;r=self.rng("kelp",loc,ht,width,count,key)
  for j in range(count):
   a=2*pi*j/count+r.uniform(-.35,.35);o=(x+r.uniform(-.22,.22),y+r.uniform(-.22,.22),z)
   self.leaf(o,ht*r.uniform(.54,1),width*r.uniform(.65,1.2),a,key,bend=r.uniform(.65,1.6),twist=r.uniform(-1.2,1.2))
 def reeds(self,loc,ht=3,count=9,key='eelgrass'):
  x,y,z=loc;r=self.rng("reeds",loc,ht,count,key)
  for j in range(count):
   a=r.random()*2*pi;ox=x+r.uniform(-.42,.42);oy=y+r.uniform(-.48,.48);H=ht*r.uniform(.45,1)
   self.leaf((ox,oy,z),H,r.uniform(.13,.36),a,key,bend=r.uniform(.30,.9),twist=r.uniform(-.5,.5))
 def fern(self,loc,ht=1.8,count=5,key='fern'):
  x,y,z=loc;r=self.rng("fern",loc,ht,count,key)
  for j in range(count):
   a=2*pi*j/count+r.uniform(-.2,.2);f=V((cos(a),sin(a),0));s=V((-sin(a),cos(a),0));o=V((x,y,z));pts=[o+f*(ht*.67*t)+V((0,0,ht*(t-.39*t*t)))for t in (0,.25,.5,.75,1)]
   self.tube(key,pts,[.045,.04,.03,.02,.008],5 if self.lod else 6)
   for j2 in range(2,5 if self.lod else 6):
    t=j2/7;at=o+f*(ht*.67*t)+V((0,0,ht*(t-.39*t*t)));length=ht*.31*sin(pi*t)**.8
    for sign in (-1,1):
     self.leaf(at,length,.21*ht,a+sign*1.0,key,bend=sign*.13*ht,twist=sign*.75)
 def staghorn(self,loc,H,key='coral_rose',stems=6,spread=1.0,seed=None):
  r=self.rng("staghorn",loc,H,key,stems);x,y,z=loc
  for i in range(stems):
   az=2*pi*i/stems+r.uniform(-.38,.38);off=V((cos(az),sin(az),0));tall=H*r.uniform(.67,1.0)
   root=V((x,y,z))+off*r.uniform(.03,.21)
   tangent=V((-sin(az),cos(az),0));bend=r.uniform(-.44,.44);wobble=r.uniform(.7,1.1)
   pts=[root+off*spread*(t**1.13)*wobble+tangent*(bend*sin(t*pi*1.37))+V((0,0,tall*t))for t in (0,.22,.45,.70,1)]
   base=r.uniform(.16,.24)*(H/3.3)**.5
   self.tube(key,pts,[base*(1-.63*t) * (1+.06*sin(i+t*5))for t in (0,.22,.45,.70,1)])
   if not self.lod:
    # two natural bifurcations, asymmetrical branch forks, soft blunt tips
    steps=[(1,.49),(2,.61),(3,.42)]
   else:steps=[(2,.57)]
   for k,length in steps:
    rr=self.rng("fork",loc,i,k,key);start=pts[k];daz=az+rr.uniform(-1.25,1.25);direct=V((cos(daz),sin(daz),0));perp=V((-sin(daz),cos(daz),0));len_=tall*length*rr.uniform(.77,1.06);curl=rr.uniform(-.17,.17)*len_
    p=[start,start+direct*.30*len_+perp*curl*.3+V((0,0,.18*len_)),start+direct*.62*len_+perp*curl+V((0,0,.46*len_)),start+direct*.56*len_+perp*curl*1.3+V((0,0,.76*len_))]
    self.tube(key,p,[base*.65,base*.60,base*.43,base*.27],6 if self.lod else 8)
    if not self.lod and k!=3:
     yaw=daz+rr.choice([-1,1])*rr.uniform(.45,1.05);d=V((cos(yaw),sin(yaw),0));q=p[1]
     self.tube(key,[q,q+d*.28*len_+V((0,0,.20*len_)),q+d*.39*len_+V((0,0,.48*len_))],[base*.37,base*.32,base*.19],6)
 def fan(self,loc,H,W,key='coral_violet',yaw=.2):
  origin=V(loc);r=self.rng("fan",loc,H,W,key,yaw);u=V((cos(yaw),sin(yaw),0));v=V((-sin(yaw),cos(yaw),0))
  stem=[origin,origin+V((0,0,H*.32)),origin+V((0,0,H*.66)),origin+V((0,0,H))]
  self.tube(key,stem,[.13,.11,.075,.035],6 if self.lod else 8)
  count=7 if self.lod else 13;paths=[]
  # Natural lacy lattice: branching radii plus small curving connections.
  for i in range(count):
   t=i/(count-1)*2-1;tip=origin+u*(W*.5*t)+V((0,0,H*(.91-.26*abs(t)+.045*sin(t*14))))+v*(.20*sin(t*3))
   root=stem[1]+u*(t*.11);pts=[]
   for s in (0,.28,.55,.79,1):
    p=root.lerp(tip,s)+u*(.08*W*sin(s*pi)*t)+v*(.066*W*sin(t*5+s*3));pts.append(p)
   paths.append(pts);self.tube(key,pts,[.072,.064,.049,.035,.018],5 if self.lod else 7)
   for k in (2,3) if self.lod else (1,2,3):
    q=pts[k];d=1 if i%2==0 else -1;offset=u*(d*W*.085)+V((0,0,H*.13))+v*(.08*sin(i))
    self.tube(key,[q,q+offset*.55+u*.06,q+offset],[.034,.025,.013],5 if self.lod else 6)
  for i in range(len(paths)-1):
   a,b=paths[i],paths[i+1]
   for k in ((2,) if self.lod else (1,2,3)):
    start=a[k].lerp(a[k+1],.26);finish=b[k].lerp(b[k+1],.50 if (i+k)%2 else .12)
    mid=(start+finish)*.5+V((0,0,H*.045))+v*(.04*sin(i+k))
    self.tube(key,[start,mid,finish],[.024,.020,.023],5 if self.lod else 6)
 def plate(self,loc,radius,key='plate',stack_height=.3,tilt=.0,yaw=0):
  o=V(loc);r=self.rng("plate",loc,radius,key);n=10 if self.lod else 20;rings=3 if self.lod else 4
  v=[];uv=[];f=[];phase=r.random()*2*pi
  for layer in (0,1):
   for k in range(rings):
    t=max(.01,k/(rings-1));z=stack_height*(.2*t+1.0*t*t)+(.045 if layer else -.045)
    for j in range(n+1):
     a=j/n*2*pi
     rr=radius*t*(1+.08*sin(7*a+phase)+.035*cos(11*a-phase))
     x=rr*cos(a);y=rr*.76*sin(a)
     pos=o+V((x*cos(yaw)-y*sin(yaw),x*sin(yaw)+y*cos(yaw),z+tilt*x+.06*t*t*cos(a*8)))
     v.append(tuple(pos));uv.append((j/n,k/(rings-1)))
  stride=n+1;layerSize=rings*stride
  for l in (0,1):
   for k in range(rings-1):
    for j in range(n):
     a=l*layerSize+k*stride+j;face=(a,a+1,a+stride+1,a+stride);f.append(face if l else face[::-1])
  for ring in (0,rings-1):
   for j in range(n):
    a=ring*stride+j;f.append((a,a+1,a+layerSize+1,a+layerSize))
  self.mesh(key,v,f,uv)
 def sponge(self,loc,H,R,key='sponge_gold',angle=.0):
  o=V(loc);r=self.r;n=7 if self.lod else 11;levels=4 if self.lod else 6
  verts=[];uv=[];faces=[]
  # Open flared tube with visible inner wall and mouth ring; no sealed cylinder.
  for inner in (False,True):
   for i in range(levels):
    t=i/(levels-1);z=H*(.14+.86*t)if inner else H*t
    rr=R*(.66+.46*t+.10*sin(t*4*pi));rr*=.69 if inner else 1
    center=o+V((.25*H*t*t*cos(angle),.25*H*t*t*sin(angle),z))
    for j in range(n+1):
     a=2*pi*j/n;rad=rr*(1+.07*sin(a*3+t*4)+.045*cos(a*5-t*3))
     verts.append(tuple(center+V((rad*cos(a),rad*sin(a),.065*H*t**4*sin(a*3)))));uv.append((j/n,t))
  m=n+1;N=levels*m
  for inner in (0,1):
   for k in range(levels-1):
    for j in range(n):
     a=inner*N+k*m+j;face=(a,a+1,a+m+1,a+m);faces.append(face[::-1]if inner else face)
  for j in range(n):
   a=(levels-1)*m+j;faces.append((a,a+1,N+a+1,N+a))
  faces.append(tuple(range(n-1,-1,-1)));faces.append(tuple(N+j for j in range(n)))
  self.mesh(key,verts,faces,uv)
 def sponge_colony(self,loc,H,R,key='sponge_gold',count=6):
  x,y,z=loc;r=self.rng("sponge",loc,H,R,key,count)
  for i in range(count):
   a=i*2.4;rho=r.uniform(.12,.7)*R*1.7
   self.sponge((x+rho*cos(a),y+rho*sin(a),z),H*r.uniform(.52,1),R*r.uniform(.58,1.02),key,a)
 def anemone(self,loc,R=.55,H=.70,key='anemone'):
  x,y,z=loc;r=self.rng("anemone",loc,R,H,key);self.rock((x,y,z),(R,R*.80,.22),key,5)
  n=(7 if self.lod else 14) if R>=.50 else (4 if self.lod else 8)
  for j in range(n):
   a=j*2.399;r0=R*sqrt((j+.5)/n)*.85
   ox=x+r0*cos(a);oy=y+r0*sin(a);h=H*r.uniform(.55,1)
   d=V((cos(a),sin(a),0));o=V((ox,oy,z+.16));bend=r.uniform(.08,.22)
   pts=[o,o+d*bend*.2+V((0,0,h*.28)),o+d*bend*.75+V((0,0,h*.66)),o+d*bend+V((0,0,h))]
   self.tube(key,pts,[.060,.061,.047,.030],5 if self.lod else 7)
   if (not self.lod and j%3==0)or(self.lod and R>=.5 and j%4==0):
    q=pts[-1];self.tube('glow',[q-V((0,0,.03)),q+V((0,0,.055))],[.033,.021],5)
 def brain(self,loc,R,H,key='plate',yaw=0,shape=1.0):
  # Massive colony with real meandering ridge and groove geometry, not
  # the branch/fan silhouette or a mere recolored sphere.
  o=V(loc);n=(20 if self.lod else 40) if R<.70 else (28 if self.lod else 52);levels=(8 if self.lod else 12) if R<.70 else (12 if self.lod else 18)
  vs=[];uv=[];fs=[];phase=self.rng("brain",loc,R,H,yaw).uniform(0,2*pi)
  def surface(t,a,extra=0):
   field=sin(12*a+5*sin(t*4+phase)+2*sin(a*4-t*6))+.37*sin(t*19+3*sin(a*3+phase))
   rough=.022*R*sin(field*2.6)*sin(t)**.32
   rr=(R+rough+extra)*sin(t)*(1+.046*sin(3*a+phase));zz=(H+rough+extra)*cos(t)
   return o+V((rr*cos(a),rr*shape*sin(a),zz))
  for i in range(levels+1):
   t=max(.003,i/levels)*pi*.5
   for j in range(n+1):
    a=2*pi*j/n+yaw;vs.append(tuple(surface(t,a)));uv.append((j/n,i/levels))
  stride=n+1
  for i in range(levels):
   for j in range(n):
    a=i*stride+j;fs.append((a,a+stride,a+stride+1,a+1))
  fs.append(tuple(range(n-1,-1,-1)));fs.append(tuple(levels*stride+j for j in range(n)))
  self.mesh(key,vs,fs,uv,True)
  # Real serpentine meander ridges wrapping the massive coral skeleton,
  # separated by shadowed grooves. Each ridge is a continuous sculpted
  # relief, not a texture stripe. Finer grooves deliberately omitted in LOD.
  rings=(2 if self.lod else 4) if R<.70 else (4 if self.lod else 7)
  steps=(18 if self.lod else 30) if R<.70 else (26 if self.lod else 48)
  for k in range(rings):
   lat=.19+(pi*.5-.28)*(k+.32)/rings;pts=[]
   for j in range(steps+1):
    a=2*pi*j/steps+yaw
    tt=clamp(lat+.078*sin(3*a+phase+k*.81)+.036*cos(7*a+phase*.63+k*.61),.08,1.55)
    pts.append(surface(tt,a,.022*R))
   radius=R*(.020 if self.lod else .029)
   self.tube(key,pts,[radius*(1+.10*sin(j*.77+k))for j in range(steps+1)],4 if self.lod else 6,caps=False)

 def table_coral(self,loc,radius,key='plate',yaw=0,tilt=0,height=1.1):
  x,y,z=loc
  self.tube(key,[(x,y,z-height),(x-.08,y+.06,z-height*.5),(x,y,z)],[.26,.30,.38],7 if self.lod else 10)
  self.plate((x,y,z),radius,key,.34,tilt,yaw)
  # small overlapping margin lobes, preserve broad horizontal silhouette.
  for i in range(2 if self.lod else 3):
   a=yaw+i*1.55
   self.plate((x+.44*radius*cos(a),y+.33*radius*sin(a),z+.19),radius*.45,key,.13,tilt*.45,a)
 def fungus(self,loc,ht,rad,key='coral_violet',glow='glow',phase=0):
  x,y,z=loc;o=V(loc);direction=V((cos(phase),sin(phase),0));side=V((-sin(phase),cos(phase),0))
  stem=[o,o+direction*.07+V((0,0,ht*.25)),o+direction*.13+side*(ht*.045)+V((0,0,ht*.62)),o+direction*(ht*.10)+V((0,0,ht))]
  self.tube('anemone',stem,[.12,.094,.068,.046],5 if self.lod else 8)
  # Ruffled organic cap; darker stem/support, a delicate living cyan rim.
  N=14 if self.lod else 28;R=4 if self.lod else 7;vs=[];uv=[];fs=[]
  center=stem[-1]
  def cap(t,a):
   rr=rad*t*(1+.135*sin(7*a+phase)+.045*sin(11*a-phase))
   z2=ht*.14*(1-t*t)-rad*.14*t**3+.10*rad*t*sin(5*a+phase)+.05*rad*cos(a*7+phase)*t*t
   return center+V((rr*cos(a),rr*sin(a),z2))
  for k in range(R):
   t=max(.012,k/(R-1))
   for j in range(N+1):
    a=2*pi*j/N;vs.append(tuple(cap(t,a)));uv.append((j/N,t))
  m=N+1
  for k in range(R-1):
   for j in range(N):
    a=k*m+j;fs.append((a,a+1,a+m+1,a+m))
  self.mesh(key,vs,fs,uv)
  ring=[vs[(R-1)*m+j]for j in range(N+1)]
  self.tube(glow,ring,[.018]*len(ring),4 if self.lod else 5,caps=False)
  # Real radiating underside gill ribs for upward camera views.
  for j in range(5 if self.lod else 12):
   a=2*pi*j/(5 if self.lod else 12)
   pts=[cap(t,a+.025*sin(t*3*pi))+V((0,0,-.035-.035*sin(pi*t)))for t in (.22,.47,.71,.94)]
   self.tube('anemone',pts,[.020,.024,.020,.013],4 if self.lod else 5)
 def crystal(self,loc,H,R,tilt=0,yaw=0,key='crystal'):
  o=V(loc);d=V((sin(tilt)*cos(yaw),sin(tilt)*sin(yaw),cos(tilt)));a=d.cross(V((0,1,0))).normalized();b=d.cross(a).normalized();n=5 if self.lod else 6
  verts=[];uv=[];f=[]
  for k,(t,rad) in enumerate([(0,R*.79),(.14,R),(.68,R*.93),(.93,R*.25),(1,.018)]):
   for j in range(n+1):
    ang=2*pi*j/n+yaw*.3;v=o+d*(H*t)+(a*cos(ang)+b*sin(ang))*rad
    verts.append(tuple(v));uv.append((j/n,t))
  m=n+1
  for k in range(4):
   for j in range(n):i=k*m+j;f.append((i,i+1,i+m+1,i+m))
  f.append(tuple(range(n-1,-1,-1)));f.append(tuple(4*m+j for j in range(n)))
  self.mesh(key,verts,f,uv,False)
 def crystals(self,loc,H=2,R=.50,count=7):
  x,y,z=loc;r=self.rng("crystals",loc,H,R,count)
  for i in range(count):
   a=i*2.4;p=r.uniform(.15,.85)*R*1.8
   self.crystal((x+p*cos(a),y+p*sin(a),z),H*r.uniform(.45,1),R*r.uniform(.55,1),r.uniform(.10,.48),a,'crystal' if i%3 else 'glow')
 def root(self,loc,length=3,H=1,key='rootbark',yaw=0,radius=.23):
  o=V(loc);d=V((cos(yaw),sin(yaw),0));q=V((-sin(yaw),cos(yaw),0));pts=[o+d*(length*t)+q*(.32*sin(t*pi))*length*.21+V((0,0,H*sin(t*pi*.83)))for t in (0,.20,.43,.65,.82,1)]
  self.tube(key,pts,[radius*(1-.69*t)for t in (0,.20,.43,.65,.82,1)],7 if self.lod else 10)
  for k in (2,3) if not self.lod else (2,):
   a=pts[k];p=[a,a+d*.32+q*.38+V((0,0,.2)),a+d*.68+q*.70+V((0,0,-.2))]
   self.tube(key,p,[radius*.5,radius*.39,radius*.13],6)
 def finalize(self,name,max_radius,max_height):
  deep=name.startswith('Habitat_Grotto')
  mats={'Organics':mat('ReefAtlas_Opaque'),'Luminous':mat('DeepAtlas_Luminous',1.40,True) if deep else mat('ReefAtlas_Luminous',True),'Crystal':mat('DeepAtlas_CrystalBlue',1.65,True) if deep else mat('ReefAtlas_CrystalBlue',.25)}
  allv=[v for a in self.batches.values()for v in a[0]]
  radius=max(sqrt(v[0]**2+v[1]**2)for v in allv);top=max(v[2] for v in allv);low=min(v[2]for v in allv)
  sx=min(1,max_radius/radius);sz=min(1,max_height/top)
  objects=[];tri=0;stats={}
  for group,(verts,faces,uv) in self.batches.items():
   # Keep geometry under Roblox's per-mesh triangle target: separate
   # anatomical material families rather than one whole world mesh.
   limits=15000;blocks=[];curr=[];n=0
   for i,f in enumerate(faces):
    count=len(f)-2
    if n+count>limits and curr:blocks.append(curr);curr=[];n=0
    curr.append(i);n+=count
   if curr:blocks.append(curr)
   for j,subset in enumerate(blocks):
    ids={};v2=[];f2=[];uv2=[]
    for idx in subset:
     row=[]
     for x in faces[idx]:
      if x not in ids:
       ids[x]=len(v2);a=verts[x];v2.append((a[0]*sx,a[1]*sx,a[2]*sz))
      row.append(ids[x])
     f2.append(row);uv2.append(uv[idx])
    mesh=bpy.data.meshes.new(group+'_'+str(j+1));mesh.from_pydata(v2,[],f2);mesh.update()
    obj=bpy.data.objects.new(name+'_'+group+'_'+str(j+1),mesh);bpy.context.collection.objects.link(obj);obj.data.materials.append(mats[group]);objects.append(obj)
    layer=mesh.uv_layers.new(name='AtlasUV')
    for face,(coords,smooth) in zip(mesh.polygons,uv2):
     face.use_smooth=smooth
     for li,coord in zip(face.loop_indices,coords):layer.data[li].uv=coord
    mesh.calc_loop_triangles();tt=len(mesh.loop_triangles);tri+=tt;stats[obj.name]=tt
  allv=[v.co for obj in objects for v in obj.data.vertices]
  bounds=[[round(min(v[k]for v in allv),5)for k in range(3)],[round(max(v[k]for v in allv),5)for k in range(3)]]
  return objects,{'Triangles':tri,'Meshes':len(objects),'PerMesh':stats,'BlenderBounds':bounds,'HorizontalRadius':round(max(sqrt(v.x*v.x+v.y*v.y)for v in allv),5),'MaxY':round(max(v.z for v in allv),5),'GroundMin':round(min(v.z for v in allv),5),'ScaleCorrection':[sx,sz],'ElementsTriangles':self.count}
