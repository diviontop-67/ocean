"""Original stylized eroded Sea-stack Ridge and hollow Seamount Grotto.
Actual source geometry only. Native +Y up, front -Z; Blender (X,-Z,Y).
No colliders, source gameplay, Studio or imported asset IDs.
"""
from pathlib import Path
import math,random,hashlib,json
import numpy as np
import bpy,bmesh
from mathutils import Vector
from mathutils.bvhtree import BVHTree
ROOT=Path(__file__).resolve().parents[1];OUT=ROOT/'models';REPORT=ROOT/'reports'
PAL={
 'SandTop':'#C7B69B','SandFace':'#A59F91','WarmBedding':'#A99C89','SlateFace':'#89938E','SlateShadow':'#748681','CliffLight':'#B5B8A6','DarkFracture':'#687D7A',
 'KelpOlive':'#56754C','KelpLight':'#82A16B','KelpStem':'#58734F','SpongeOchre':'#D49758',
 'DeepSlate':'#455C72','DeepBlue':'#3E536B','DeepShade':'#33465B','DeepLedge':'#60778A','DeepMineral':'#67677E','DeepViolet':'#505970','DeepBedding':'#71858C',
 'CrystalPale':'#A7DBDD','CrystalBlue':'#75A8CD','CrystalLilac':'#B8B4DD','CrystalShadow':'#627B99',
}
def rgb(h):
 raw=h.lstrip('#');s=[int(raw[i:i+2],16)/255 for i in[0,2,4]];return tuple(x/12.92 if x<=.04045 else ((x+.055)/1.055)**2.4 for x in s)
def B(v):return (v[0],-v[2],v[1])
def hashf(p):return hashlib.sha256(p.read_bytes()).hexdigest()
def reset():
 bpy.ops.object.select_all(action='SELECT');bpy.ops.object.delete(use_global=False)
 for m in list(bpy.data.meshes):
  if not m.users:bpy.data.meshes.remove(m)
 for m in list(bpy.data.materials):
  if not m.users:bpy.data.materials.remove(m)
def material(k):
 name='Geology_'+k
 if bpy.data.materials.get(name):return bpy.data.materials[name]
 m=bpy.data.materials.new(name);m.use_nodes=True;c=rgb(PAL[k]);m.diffuse_color=(*c,1)
 p=m.node_tree.nodes.get('Principled BSDF');p.inputs['Base Color'].default_value=(*c,1);p.inputs['Roughness'].default_value=.88
 if k.startswith('Crystal'):
  p.inputs['Roughness'].default_value=.40;p.inputs['Metallic'].default_value=.08
  if k in('CrystalPale','CrystalBlue','CrystalLilac'):p.inputs['Emission Color'].default_value=(*c,1);p.inputs['Emission Strength'].default_value=.16
 return m
def mesh(name,verts,faces,keys,idx,closed=True):
 me=bpy.data.meshes.new(name+'_Mesh');me.from_pydata([B(v)for v in verts],[],faces);me.update()
 for k in keys:me.materials.append(material(k))
 for i,p in enumerate(me.polygons):p.material_index=idx[i] if len(idx)>1 else idx[0];p.use_smooth=False
 if closed:
  bm=bmesh.new();bm.from_mesh(me);bmesh.ops.recalc_face_normals(bm,faces=bm.faces)
  if bm.calc_volume(signed=True)<0:bmesh.ops.reverse_faces(bm,faces=bm.faces)
  bm.to_mesh(me);bm.free()
 ob=bpy.data.objects.new(name,me);bpy.context.collection.objects.link(ob);return ob
def wave(theta,phase,t):
 return .074*math.sin(3*theta+phase)+.043*math.sin(5*theta-1.7*phase+1.4*t)+.034*math.sin(8*theta+2.1*phase-.6*t)
def adiff(a,b):return math.atan2(math.sin(a-b),math.cos(a-b))
def face_tone(level,az,seed,deep=False,band=0):
 # Sedimentary matte tones: broad coherent rock faces with a small
 # number of thinner weathered bedding layers, not equal alternating
 # stripe bands or random per-face saturation.
 u=level+.023*math.sin(az*2.1+seed)+.008*math.sin(az*5+seed)
 if deep:
  if min(abs(u-.26),abs(u-.59),abs(u-.81))<.027:return 3
  if u>.89:return 0 if math.sin(az*2+seed)<.45 else 3
  if u<.13:return 1 if math.sin(az+seed)<.65 else 2
  if math.sin(az*2+seed)>.80 and u>.45:return 5
  return 0 if u>.31 else 1
 if min(abs(u-.30),abs(u-.60),abs(u-.79))<.026:return 2 if u<.76 else 5
 if u>.88:return 0 if math.sin(az*2+seed)<.55 else 1
 if u<.17:return 4 if math.sin(az+seed)<.50 else 3
 if math.sin(az*3+seed)>.87 and .30<u<.63:return 6
 return 3 if u<.71 else 1
SUN=['SandTop','SandFace','WarmBedding','SlateFace','SlateShadow','CliffLight','DarkFracture']
DEEP=['DeepSlate','DeepBlue','DeepShade','DeepLedge','DeepMineral','DeepViolet','DeepBedding']
def loft(name,center,profiles,seg,seed,deep=False,rough=.10,notch=None):
 """Actual closed stratified natural rock, irregular ring offset/undulation."""
 rng=random.Random(seed);phase=rng.uniform(-math.pi,math.pi);pts=[]
 ymax=max(p[0]for p in profiles);ymin=min(p[0]for p in profiles)
 for k,(h,rx,rz,ox,oz)in enumerate(profiles):
  t=(h-ymin)/max(.01,ymax-ymin)
  for i in range(seg):
   th=math.tau*i/seg
   rr=1+wave(th,phase,t)*(rough/.10)
   if notch:
    a,hh,width,depth=notch
    rr-=depth*math.exp(-.5*(adiff(th,a)/.41)**2-.5*((t-hh)/width)**2)
   # Layer contour deliberately tilted, scalloped, with real high facets.
   wobble=0 if k==0 else (.18+.05*rx)*math.sin(th*2+phase+t*2)+.12*math.sin(th*5-phase)
   if k==len(profiles)-1:wobble*=.78
   if k>0:
    gap0=h-profiles[k-1][0];gap1=(profiles[k+1][0]-h)if k+1<len(profiles)else gap0;cap=.33*min(gap0,gap1);wobble=max(-cap,min(cap,wobble))
   x=center[0]+ox+rx*rr*math.cos(th);z=center[2]+oz+rz*rr*math.sin(th);y=max(center[1]+ymin,center[1]+h+wobble)
   pts.append((x,y,z))
 faces=[];mi=[]
 for k in range(len(profiles)-1):
  y=(profiles[k][0]+profiles[k+1][0])*.5;t=(y-ymin)/max(.01,ymax-ymin)
  for i in range(seg):
   a=k*seg+i;b=k*seg+(i+1)%seg;c=(k+1)*seg+(i+1)%seg;d=(k+1)*seg+i;az=math.tau*(i+.5)/seg
   if (k+i)%2:faces.extend([(a,b,d),(b,c,d)])
   else:faces.extend([(a,b,c),(a,c,d)])
   color=face_tone(t,az,phase,deep)
   mi.extend([color,color])
 # Real closed end surfaces.
 for k,end in [(0,False),(len(profiles)-1,True)]:
  q=profiles[k];pidx=len(pts);pts.append((center[0]+q[3],center[1]+q[0]+(.04 if end else 0),center[2]+q[4]))
  for i in range(seg):faces.append((pidx,k*seg+i,k*seg+(i+1)%seg));mi.append(3 if deep and end else 0 if end else 2 if deep else 4)
 return mesh(name,pts,faces,DEEP if deep else SUN,mi)
def interp(lst,t):
 a=t*(len(lst)-1);i=min(len(lst)-2,int(a));f=a-i;return (1-f)*lst[i]+f*lst[i+1]
def spire(name,x,z,h,rx,rz,leanX,leanZ,profile,seed,lod):
 ts=[0,.07,.15,.23,.28,.32,.38,.49,.57,.61,.68,.76,.81,.90,.96,1.]if not lod else[0,.15,.29,.34,.49,.59,.64,.79,.91,1.]
 p=[]
 for t in ts:
  k=interp(profile,t);dx=leanX*t+.28*math.sin(math.pi*t)*(1 if seed%2 else-1);dz=leanZ*t
  p.append((h*t,rx*k,rz*k*(1-.10*t),dx,dz))
 return loft(name,(x,.05,z),p,28 if not lod else 16,seed,False,.15,(.6+seed*.53%math.tau,.57,.18,.23))
def small_rock(name,x,y,z,rx,rz,h,seed,lod,deep):
 return loft(name,(x,y,z),[(0,rx*.9,rz*.9,0,0),(h*.26,rx,rz,.15,0),(h*.72,rx*.67,rz*.72,.20,.1),(h,rx*.24,rz*.30,.1,.15)],12 if not lod else 8,seed,deep,.13)
def kelp_blade(name,base,height,width,az,lean,seed,lod):
 # Genuine curved tapered ribbon, broad sunlit colonial growth on ridge
 # foot. No creature identity, no hitbox, no gameplay activation.
 rng=random.Random(seed);n=7 if not lod else 4
 verts=[]
 vx,vz=math.cos(az),math.sin(az);side=(-vz,vx)
 for j in range(n+1):
  t=j/n;cx=base[0]+lean*vx*t*t+.16*math.sin(t*math.pi*2+rng.random()*.2);cz=base[2]+lean*vz*t*t;cy=base[1]+height*t
  w=width*(math.sin(math.pi*(.08+.90*t))**.62)*(1-.50*t)+.025
  for s in(-1,1):verts.append((cx+s*side[0]*w/2,cy+s*.05*math.sin(t*math.pi),cz+s*side[1]*w/2))
 faces=[];mi=[]
 for j in range(n):
  k=j*2;faces.extend([(k,k+1,k+3),(k,k+3,k+2)]);mi.extend([int(j%3==0),int(j%3==0)])
 return mesh(name,verts,faces,['KelpOlive','KelpLight'],mi,False)
def ridge(lod):
 out=[]
 out.append(loft('Ridge_ContinuousWeatheredShelf',(0,-.06,0),[(0,16.9,4.35,0,0),(.35,17.05,4.35,-.1,.0),(.95,16.55,4.12,.22,0),(1.75,15.85,3.7,.1,.10),(2.55,14.8,3.3,.04,.12)],32 if not lod else 20,192,False,.075))
 P=[
 (-13.0,-.04,8.6,3.75,3.07,-.77,.22,[1,.95,.87,.85,.72,.73,.65,.53,.43,.36,.28],210),
 (-6.9,.06,12.8,4.15,3.55,.92,-.04,[1,.93,.88,.91,.82,.84,.80,.69,.64,.60,.43],319),
 (0.0,-.10,16.76,4.10,4.05,-.90,.32,[1,.95,.90,.79,.84,.75,.70,.64,.50,.48,.33],541),
 (6.6,.20,15.25,3.70,3.36,.95,-.22,[1,.91,.80,.89,.69,.72,.59,.55,.42,.33,.14],604),
 (12.8,-.18,9.85,3.8,3.04,.46,.32,[1,.96,.88,.89,.82,.74,.68,.65,.60,.52,.39],901)]
 for i,(x,z,h,rx,rz,lx,lz,pr,seed)in enumerate(P):out.append(spire('Ridge_ErodedStack_%02d'%(i+1),x,z,h,rx,rz,lx,lz,pr,seed,lod))
 for i,(x,z,rx,rz,h)in enumerate([(-15.4,2.6,1.35,.96,1.45),(-10.3,-2.9,2.2,1.3,2.3),(-4.8,3.0,1.55,1.0,2.8),(2.7,-3.25,2.0,1.05,2.3),(8.6,3.25,1.9,.92,2.0),(15.3,-2.10,1.40,1.15,1.8)]):
  out.append(small_rock('Ridge_FallenLedge_%02d'%i,x,.20,z,rx,rz,h,2000+i,lod,False))
 # A few tightly grouped natural low blades along actual broad rocky foot.
 rock=list(out)
 for i,(x,z)in enumerate([(-12.0,3.6),(-5.0,-3.6),(6.7,3.5),(12.5,-3.5)]):
  for j in range(3 if lod else 5):
   a=math.tau*j/(3 if lod else 5)+i*.7;lean=-.55 if z>0 else .55
   xx=x+.19*math.cos(a);zz=z+.14*math.sin(a);hits=[actual_floor(o,xx,zz,20)for o in rock];hits=[v for v in hits if v is not None]
   if not hits or max(hits)>3.4:continue
   out.append(kelp_blade('Ridge_BeddedAlgae_%02d_%02d'%(i,j),(xx,max(hits)+.015,zz),1.2+.40*math.sin(j*1.9+i)**2,.32+.13*math.cos(j),a,lean,300+i*9+j,lod))
 return out
def grotto_core(lod):
 n=48 if not lod else 28;thetas=[math.tau*i/n for i in range(n)]
 # Broad asymmetric rock mass, high broken rim and irregular back rise.
 # Front is true -Z alcove cut into solid natural shoulder, NOT through arch.
 def outer_geom(th,rx,peak,z,seed,front=False):
  c,s=math.cos(th),math.sin(th);x=rx*math.copysign(abs(c)**.84,c)*(1+.064*math.sin(3*th+.6)+.04*math.sin(7*th+seed))
  ym=13.3;upper=peak-ym;down=ym
  y=ym+(upper*abs(s)**.77 if s>=0 else -down*abs(s)**.70)
  y+=1.35*math.sin(3*th+.6)*max(s,0)+.44*math.sin(th*8+seed)*max(s,0);y=max(.02,y)
  x+=1.05*max(s,0)+.35*math.sin(seed);z+=.59*math.sin(th*3+seed)+.29*math.sin(th*7+1.04*seed)+.23*math.sin(y*1.8+seed)
  return np.array([x,y,z],float)
 def mouth_geom(th,z,scale=1,phase=0):
  c,s=math.cos(th),math.sin(th);rx=8.65*scale;center=6.95*scale+(.6 if scale<.94 else 0)
  x=1.0+rx*math.copysign(abs(c)**.90,c)*(1+.092*math.sin(th*3+.4)+.036*math.cos(th*7+phase));y=center+(6.8*scale*abs(s)**.78 if s>=0 else -6.05*scale*abs(s)**.70)
  y+=.93*scale*math.sin(3*th+1.1)*max(0,s)+.38*math.sin(5*th+phase)*max(0,s);y=max(.72,y)
  z+=.37*math.sin(th*3+phase)+.22*math.sin(th*5+.8)
  return np.array([x,y,z],float)
 # Outer back toward face, true topology closed around recessed cavity.
 ext=[(11.0,12.9,23.7),(8.1,15.2,29.0),(4.0,16.7,32.0),(-.3,16.9,31.6),(-4.1,16.7,30.9),(-7.5,16.0,30.0),(-10.1,15.6,28.9)]
 if lod:ext=[ext[i]for i in(0,1,2,4,6)]
 rings=[];types=[]
 for j,(z,rx,H)in enumerate(ext):
  rings.append([outer_geom(th,rx,H,z,.52+j*.36,j==len(ext)-1)for th in thetas]);types.append('Outer')
 outer=np.array(rings[-1]);mouth=np.array([mouth_geom(th,-10.6,1,.2)for th in thetas])
 ts=[.15,.30,.46,.61,.76,.88,1.0]if not lod else[.28,.55,.78,1.0]
 for t in ts:
  ring=[]
  for i,th in enumerate(thetas):
   q=outer[i]*(1-t)+mouth[i]*t
   # Lengthwise scalloped erosion and natural bedding planes in actual
   # annular cliff face, not a stack of uniform prefab blocks.
   if t<1:
    q[2]+=.76*math.sin(math.pi*t)*math.sin(q[1]*1.34+.9*math.sin(th*3))+.35*math.sin(t*math.pi*4+th*3)
    q[0]+=.28*math.sin(th*5+t*4)*math.sin(math.pi*t)
    q[1]+= .33*math.cos(th*3+t*5)*math.sin(math.pi*t)
   ring.append(q)
  rings.append(ring);types.append('Front')
 for z,scale,p in ([(-7.4,.94,.42),(-3.7,.83,.84),(.2,.70,1.24),(3.65,.58,1.72),(5.0,.43,2.03)]if not lod else[(-7.4,.94,.42),(-3.7,.83,.84),(3.65,.58,1.72),(5.0,.43,2.03)]):
  rings.append([mouth_geom(th,z,scale,p)for th in thetas]);types.append('Cavity')
 verts=[tuple(v)for r in rings for v in r];faces=[];mi=[]
 for k in range(len(rings)-1):
  cave=types[k]=='Cavity'or types[k+1]=='Cavity'
  for i,th in enumerate(thetas):
   a=k*n+i;b=k*n+(i+1)%n;c=(k+1)*n+(i+1)%n;d=(k+1)*n+i
   if (k+i)%2:faces.extend([(a,b,d),(b,c,d)])
   else:faces.extend([(a,b,c),(a,c,d)])
   level=sum(verts[j][1]for j in(a,b,c,d))/(4*32)
   if cave:
    key=2 if types[k]=='Cavity'and k>len(rings)-4 else 1 if level<.26 else 0
    if min(abs(level-.12),abs(level-.30))<.018:key=3
    if math.sin(th*2+.7)>.88 and .10<level<.35:key=5
   else:key=face_tone(level,th,.73,True,1 if types[k]=='Front'and math.sin(level*35+th*2)>.72 else 0)
   mi.extend([key,key])
 # Outer back and true inner cavity terminal cap. Not a traversable tunnel.
 for k,cave in [(0,False),(len(rings)-1,True)]:
  ring=np.array(rings[k]);center=ring.mean(0);center[2]+= .45 if cave else .42;p=len(verts);verts.append(tuple(center))
  for i in range(n):faces.append((p,k*n+i,k*n+(i+1)%n));mi.append(2 if cave else 1)
 ob=mesh('Seamount_SculptedConcaveBedrock',verts,faces,DEEP,mi)
 return ob
def actual_floor(ob,x,z,y=4.7):
 ob.data.calc_loop_triangles();v=[v.co for v in ob.data.vertices];f=[p.vertices[:]for p in ob.data.loop_triangles]
 tree=BVHTree.FromPolygons(v,f,all_triangles=True)
 hit,normal,idx,d=tree.ray_cast(Vector(B((x,y,z))),Vector((0,0,-1)),max(y+.5,8))
 if hit is None:return None
 return float(hit.z)
def crystal(name,base,h,r,leanx,leanz,seed,lod):
 n=5 if lod else 6;phase=seed*.35;vs=[]
 for y,s in [(0,.55),(h*.25,1),(h*.76,.84)]:
  for i in range(n):
   th=math.tau*i/n+phase;vs.append((base[0]+r*s*math.cos(th)+leanx*y/h,base[1]+y,base[2]+r*s*math.sin(th)+leanz*y/h))
 top=len(vs);vs.append((base[0]+leanx,base[1]+h,base[2]+leanz))
 faces=[];mi=[]
 for k in range(2):
  for i in range(n):faces.append((k*n+i,k*n+(i+1)%n,(k+1)*n+(i+1)%n,(k+1)*n+i));mi.append((i+k)%3)
 for i in range(n):faces.append((2*n+i,2*n+(i+1)%n,top));mi.append(1 if i%2 else 0)
 faces.append(tuple(range(n-1,-1,-1)));mi.append(2)
 return mesh(name,vs,faces,['CrystalPale','CrystalBlue','CrystalLilac'],mi)
def grotto(lod):
 core=grotto_core(lod);out=[core]
 out.append(loft('Seamount_LeaningWeatheredButtress',(-11.9,.0,1.3),[(0,4.8,4.20,0,0),(3.9,4.75,4.04,-.2,.1),(8.4,4.5,3.65,-.55,.1),(13.4,3.70,3.15,-.62,.15),(18.1,3.0,2.8,-.76,.26),(22.8,1.4,1.7,-.50,.3)],22 if not lod else 14,1120,True,.15))
 out.append(loft('Seamount_FracturedSideRidge',(12.6,.0,4.4),[(0,4.6,3.8,0,0),(3.3,4.3,3.6,.3,0),(8.6,3.85,3.20,.38,.25),(13.1,3.0,2.7,.6,.5),(17.2,2.42,2.0,.42,.52),(20.0,1.3,1.1,.20,.55)],20 if not lod else 12,1437,True,.14))

 # Broad slumped natural cliff pieces, same geologic palette and actual
 # connected ground contact; leave true alcove open at center.
 for i,(x,z,rx,rz,h)in enumerate([(-14.6,-6.6,2.85,2.7,5.4),(13.8,-7.0,3.1,2.6,4.4),(-15.3,1.85,2.7,3.0,7.3),(14.1,3.3,3.2,2.65,8.0),(-9.7,9.1,3.0,2.1,3.8),(9.9,9.2,2.8,2.0,4.3)]):
  out.append(small_rock('Seamount_SlumpedTerrace_%02d'%i,x,.04,z,rx,rz,h,710+i,lod,True))
 # Subtle deep mineral colonization on actual accessible cavity substrate.
 # Each small crystal base is located by actual source-triangle floor ray.
 for group,(x,z)in enumerate([(-4.8,-6.4),(5.2,-5.4),(-3.1,-1.5)]):
  for j in range(2 if lod else 4):
   xx=x+.42*math.cos(j*math.tau/4);zz=z+.34*math.sin(j*math.tau/4)
   y=actual_floor(core,xx,zz)
   if y is None or y>3.9:continue
   out.append(crystal('Seamount_GroundedMineral_%02d_%02d'%(group,j),(xx,y+.01,zz),.84+.46*math.sin(j+group)**2,.19+.06*(j%2),.23*math.cos(j+.4),.1*math.sin(j),900+group*7+j,lod))
 return out
def normalize(objects,kind):
 # Shape authored to actual safe source candidate envelope, not native
 # old-bounds fitting. Constrain only if genuine generated geometry exceeds.
 coords=np.array([(v.co.x,v.co.z,-v.co.y)for o in objects for v in o.data.vertices])
 lo=coords.min(0);hi=coords.max(0);radius=np.linalg.norm(coords[:,[0,2]],axis=1).max()
 if kind=='Ridge':
  fx=min(1,17.72/max(abs(lo[0]),abs(hi[0])));fz=min(1,4.78/max(abs(lo[2]),abs(hi[2])));fy=min(1,16.96/hi[1])
 else:
  fx=fz=min(1,21.35/radius,17.98/max(abs(lo[0]),abs(hi[0])),11.95/max(abs(lo[2]),abs(hi[2])));fy=min(1,33.5/hi[1])
 for o in objects:
  for v in o.data.vertices:v.co.x*=fx;v.co.y*=fz;v.co.z=v.co.z*fy-(.075 if kind=='Grotto' else 0)
  o.data.update()
 return [fx,fy,fz]
def stats(obs):
 vs=[];parts=[]
 for o in obs:
  o.data.calc_loop_triangles();v=np.array([(q.co.x,q.co.z,-q.co.y)for q in o.data.vertices]);vs.append(v)
  parts.append({'Node':o.name,'Triangles':len(o.data.loop_triangles),'Bounds':[v.min(0).tolist(),v.max(0).tolist()]})
 a=np.concatenate(vs)
 return {'Bounds':[a.min(0).tolist(),a.max(0).tolist()],'RadiusXZ':float(np.linalg.norm(a[:,[0,2]],axis=1).max()),'Height':float(a[:,1].max()),'Triangles':sum(q['Triangles']for q in parts),'LargestMeshTriangles':max(q['Triangles']for q in parts),'Parts':parts}
def build(kind,lod):
 reset();family='Habitat_SeaStackRidge_A'if kind=='Ridge'else'Habitat_SeamountGrotto_A';key=family+('_LOD1'if lod else'')
 obs=ridge(lod)if kind=='Ridge'else grotto(lod);scale=normalize(obs,kind)
 root=bpy.data.objects.new(key,None);bpy.context.collection.objects.link(root)
 for o in obs:o.parent=root;o.name=key+'_'+o.name
 d=stats(obs);assert d['LargestMeshTriangles']<20000 and (d['Triangles']<=12500 if not lod else d['Triangles']<=5500)
 d.update({'Key':family,'NativeName':key,'Tier':'LOD1'if lod else'Near','Origin':[0,0,0],'CoordinateSystem':'gltf+Y_up_Roblox_local_1_stud','SourceEnvelopeFitScale':scale,'SourceOnly':True,'NativeVerified':False,'ActiveCollision':False})
 bpy.context.preferences.filepaths.save_version=0;f=OUT/(key+'.blend');bpy.ops.wm.save_as_mainfile(filepath=str(f));g=OUT/(key+'.glb')
 bpy.ops.export_scene.gltf(filepath=str(g),export_format='GLB',export_materials='EXPORT',export_normals=True,export_yup=True,export_animations=False,export_extras=False)
 d.update({'File':g.name,'SHA256':hashf(g),'Bytes':g.stat().st_size,'Blend':f.name,'BlendSHA256':hashf(f)})
 print(key,d['Triangles'],d['Bounds'],d['RadiusXZ'],scale,flush=True);return d
if __name__=='__main__':
 rows=[build(k,lod)for k in('Ridge','Grotto')for lod in(False,True)]
 (REPORT/'SEA_STACK_SEAMOUNT_ART_MANIFEST.json').write_text(json.dumps({'SchemaVersion':1,'SourceOnly':True,'NativeVerified':False,'ActiveCollision':False,'Rows':rows},indent=2)+'\n')
 print('DONE',flush=True)
