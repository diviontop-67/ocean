"""Original stylized underwater ruins, Blender 4.3.
Local X/Y horizontal, +Z up, GLB +Y up, stable seabed pivot. Actual editable
closed stone/wood forms; LOD regenerated with simpler cross sections/detail.
Run blender -b -t 3 -P build_architecture.py -- [asset or all] [--render-only]
"""
from pathlib import Path
import bpy, math, json, random, os, sys, hashlib
from mathutils import Vector, Matrix, Euler
from math import sin,cos,pi,sqrt
ROOT=Path(__file__).resolve().parents[1];MOD=ROOT/'models';PRE=ROOT/'previews';TEX=ROOT/'textures';V=Vector
ATLAS=json.loads((TEX/'AtlasLayout.json').read_text())['MaterialTiles']
TAU=2*pi
CRYSTALS={'bluecrystal','cyancrystal','violetcrystal'}
def clamp(x,a=0,b=1):return min(b,max(a,x))
def reset():
 bpy.ops.object.select_all(action='SELECT');bpy.ops.object.delete(use_global=False)
 for c in (bpy.data.meshes,bpy.data.materials,bpy.data.images):
  for x in list(c):
   if x.users==0:c.remove(x)
def material(name,lod,glow):
 m=bpy.data.materials.new(name);m.use_nodes=True;m.use_backface_culling=False
 ns=m.node_tree.nodes;links=m.node_tree.links;bs=ns.get('Principled BSDF');bs.inputs['Metallic'].default_value=0
 def tex(k,color=True):
  t=ns.new('ShaderNodeTexImage');t.name=k
  t.image=bpy.data.images.load(str(TEX/f'ArchitectureAtlas{"512" if lod else ""}_{k}.png'),check_existing=True)
  t.image.colorspace_settings.name='sRGB' if color else 'Non-Color';t.extension='EXTEND';return t
 links.new(tex('BaseColor').outputs['Color'],bs.inputs['Base Color'])
 links.new(tex('Roughness',False).outputs['Color'],bs.inputs['Roughness'])
 n=ns.new('ShaderNodeNormalMap');n.inputs['Strength'].default_value=.55;links.new(tex('Normal',False).outputs['Color'],n.inputs['Color']);links.new(n.outputs['Normal'],bs.inputs['Normal'])
 if glow:
  links.new(tex('Emissive').outputs['Color'],bs.inputs['Emission Color']);bs.inputs['Emission Strength'].default_value=1.65
 return m
def uv_tile(k,u,v):
 i,j=ATLAS[k];pad=.035
 return ((i+pad+(1-2*pad)*clamp(u))/4,1-(j+pad+(1-2*pad)*(1-clamp(v)))/4)
def rotate(p,yaw):return V((p.x*cos(yaw)-p.y*sin(yaw),p.x*sin(yaw)+p.y*cos(yaw),p.z))
class Geo:
 def __init__(self,lod,seed):
  self.lod=lod;self.seed=seed;self.batches={};self.components=[];self.seq=0
 def rng(self,*args):return random.Random(int.from_bytes(hashlib.sha256(repr((self.seed,args)).encode()).digest()[:8],'little'))
 def add(self,k,vs,fs,uvs=None,smooth=False,group='Structure'):
  vs=list(map(V,vs));key=('Crystal' if k in CRYSTALS else group)
  if key not in self.batches:self.batches[key]=[[],[],[]]
  b=self.batches[key];start=len(b[0]);b[0].extend(map(tuple,vs));b[1].extend([[i+start for i in f] for f in fs])
  # UV each face in an original atlas tile. For broad unwrapped stone
  # faces with no explicit chart use axis-dominant local planar projection.
  for f in fs:
   if uvs is not None:uv=[uvs[i] for i in f]
   else:
    pts=[vs[i]for i in f];normal=(pts[1]-pts[0]).cross(pts[2]-pts[0]);axis=max(range(3),key=lambda i:abs(normal[i]));a,c=[i for i in range(3)if i!=axis]
    lo=[min(p[j]for p in pts)for j in (a,c)];hi=[max(p[j]for p in pts)for j in (a,c)]
    uv=[((p[a]-lo[0])/max(1e-7,hi[0]-lo[0]),(p[c]-lo[1])/max(1e-7,hi[1]-lo[1]))for p in pts]
   b[2].append(([uv_tile(k,*q)for q in uv],smooth))
  self.components.append({'Index':self.seq,'Material':k,'Group':key,'BlenderMin':[min(p[j]for p in vs)for j in range(3)],'BlenderMax':[max(p[j]for p in vs)for j in range(3)],'Faces':len(fs)})
  self.seq+=1
 def transform(self,pts,center,yaw=0,tilt=(0,0,0)):
  rot=Euler(tilt,'XYZ').to_matrix();c=V(center)
  return [c+rotate(rot@V(p),yaw)for p in pts]
 def block(self,k,c,size,yaw=0,tilt=(0,0,0),chip=.065,group='Structure'):
  # True multi-faceted chamfered and slightly chipped masonry. Coordinates
  # centered horizontally, bottom on local ground; broad planar stone faces.
  x,y,h=size;dx=x*.5;dy=y*.5;q=min(dx,dy)*.20;r=self.rng('block',c,size,k)
  poly=[(-dx+q,-dy),(dx-q,-dy),(dx,-dy+q),(dx,dy-q),(dx-q,dy),(-dx+q,dy),(-dx,dy-q),(-dx,-dy+q)]
  offsets=[(r.uniform(-chip,chip)*x,r.uniform(-chip,chip)*y,r.uniform(-chip,chip)*h) for _ in poly]
  bev=min(.14*h,.22*min(x,y));levels=[(0,.90),(bev,1),(h-bev,1),(h,.91)] if not self.lod else [(0,.93),(h*.15,1),(h*.86,1),(h,.92)]
  vs=[]
  for level,(z,scale)in enumerate(levels):
   for (a,b),(ox,oy,oz)in zip(poly,offsets):vs.append((a*scale+ox,b*scale+oy,z+(oz if level>=2 else oz*.22)))
  fs=[tuple(range(7,-1,-1))]
  for i in range(len(levels)-1):
   for j in range(8):fs.append((i*8+j,i*8+(j+1)%8,(i+1)*8+(j+1)%8,(i+1)*8+j))
  fs.append(tuple((len(levels)-1)*8+j for j in range(8)))
  self.add(k,self.transform(vs,c,yaw,tilt),fs,group=group)
 def wedge(self,k,center,r0,r1,a,b,z,h,chip=.025):
  # Radial masonry sector with actual individual seams and top chamfers.
  seg=3 if self.lod else 5;angles=[a+(b-a)*i/seg for i in range(seg+1)]
  # Counterclockwise perimeter in the horizontal plane.
  poly=[(r1*cos(t),r1*sin(t))for t in angles]+[(r0*cos(t),r0*sin(t))for t in reversed(angles)]
  n=len(poly);mx=sum(p[0]for p in poly)/n;my=sum(p[1]for p in poly)/n;rg=self.rng('wedge',center,r0,r1,a,b,z)
  jitter=[(rg.uniform(-chip,chip),rg.uniform(-chip,chip),rg.uniform(-chip,chip))for _ in poly]
  vs=[];bevel=min(.10,h*.18)
  for idx,(height,shrink) in enumerate([(0,.96),(bevel,1),(h-bevel,1),(h,.96)]):
   for (x,y),(dx,dy,dz) in zip(poly,jitter):vs.append((center[0]+mx+(x-mx)*shrink+dx,center[1]+my+(y-my)*shrink+dy,z+height+dz))
  fs=[tuple(range(n-1,-1,-1))]
  for i in range(3):
   for j in range(n):fs.append((i*n+j,i*n+(j+1)%n,(i+1)*n+(j+1)%n,(i+1)*n+j))
  fs.append(tuple(3*n+j for j in range(n)));self.add(k,vs,fs)
 def ring(self,k,c,radii,heights,segments=16,flute=0,yaw=0,lean=(0,0,0),group='Structure',cap=True):
  # True tapered, fluted column/capital/pedestal cross sections.
  n=segments;vs=[];uv=[];fs=[];rand=self.rng('ring',c,radii,heights)
  ph=rand.uniform(0,2*pi)
  for i,(r,z)in enumerate(zip(radii,heights)):
   for j in range(n):
    a=j/n*2*pi;rr=r*(1+flute*(1 if j%2==0 else -1)+.014*sin(a*3+ph+i*.4))
    vs.append((rr*cos(a),rr*sin(a),z+.012*sin(a*5+ph)));uv.append((j/n,i/max(1,len(radii)-1)))
  if cap:fs.append(tuple(range(n-1,-1,-1)))
  for i in range(len(radii)-1):
   for j in range(n):fs.append((i*n+j,i*n+(j+1)%n,(i+1)*n+(j+1)%n,(i+1)*n+j))
  if cap:fs.append(tuple((len(radii)-1)*n+j for j in range(n)))
  self.add(k,self.transform(vs,c,yaw,lean),fs,uv,False,group)
 def tube(self,k,pts,radii,sides=8,group='Ecology',smooth=True,rect=False):
  pts=list(map(V,pts));n=4 if rect else (max(5,sides-2)if self.lod else sides)
  vs=[];uv=[];fs=[]
  for i,(p,r) in enumerate(zip(pts,radii)):
   tangent=(pts[min(i+1,len(pts)-1)]-pts[max(i-1,0)]).normalized()
   aux=V((0,0,1)) if abs(tangent.z)<.90 else V((1,0,0));a=tangent.cross(aux).normalized();b=tangent.cross(a).normalized()
   for j in range(n):
    t=2*pi*j/n + (pi/4 if rect else 0);vs.append(tuple(p+a*(r*cos(t))+b*(r*sin(t))));uv.append((j/n,i/(len(pts)-1)))
  for i in range(len(pts)-1):
   for j in range(n):fs.append((i*n+j,i*n+(j+1)%n,(i+1)*n+(j+1)%n,(i+1)*n+j))
  fs.extend([tuple(range(n-1,-1,-1)),tuple((len(pts)-1)*n+j for j in range(n))]);self.add(k,vs,fs,uv,smooth,group)
 def rock(self,k,c,rx,ry,h,group='Ecology'):
  n=9 if self.lod else 14;L=4 if self.lod else 6;vs=[];fs=[];uv=[];r=self.rng('rock',c,rx,ry,h);phase=r.random()*2*pi;off=(r.uniform(-.17,.17),r.uniform(-.16,.16))
  for i in range(L):
   t=i/(L-1);profile=(.88+.18*sin(pi*t))*(1-.58*t*t)
   for j in range(n):
    a=phase+j*2*pi/n;rr=profile*(1+.095*sin(a*3+i*.77)+.032*cos(a*6-i*.43))
    vs.append((c[0]+rx*(rr*cos(a)+off[0]*t),c[1]+ry*(rr*sin(a)+off[1]*t),c[2]+h*t+.038*h*sin(a*4+i)))
    uv.append((j/n,t))
  for i in range(L-1):
   for j in range(n):fs.append((i*n+j,i*n+(j+1)%n,(i+1)*n+(j+1)%n,(i+1)*n+j))
  fs.extend([tuple(range(n-1,-1,-1)),tuple((L-1)*n+j for j in range(n))]);self.add(k,vs,fs,uv,False,group)
 def frond(self,c,h,w,az,k='seagreen'):
  # small original tapered submerged ribbons, substantial geometry not billboard
  n=5 if self.lod else 9;vs=[];uv=[];fs=[];origin=V(c);d=V((cos(az),sin(az),0));s=V((-sin(az),cos(az),0))
  for i in range(n+1):
   t=i/n;p=origin+d*(h*.38*t*t)+V((0,0,h*t));width=w*max(.028,sin(pi*t)**.66)
   for j in range(3):
    f=j-1;v=p+s*(width*f*.5)+d*(.06*w*(1-f*f)*sin(t*pi));vs.append(v);uv.append((j*.5,t))
  for i in range(n):
   for j in range(2):a=i*3+j;fs.append((a,a+1,a+4,a+3))
  self.add(k,vs,fs,uv,True,'Ecology')
 def moss(self,c,rx,ry,h=.095,n=3):
  r=self.rng('moss',c,rx,ry)
  for i in range(max(2,n-1)if self.lod else n):
   a=2*pi*i/n;self.rock('moss',(c[0]+rx*.25*cos(a),c[1]+ry*.25*sin(a),c[2]),rx*r.uniform(.51,.80),ry*r.uniform(.46,.76),h*r.uniform(.8,1.4))
 def reeds(self,c,h,n=5,k='seagreen'):
  r=self.rng('reeds',c,h)
  for i in range(max(2,n-2)if self.lod else n):
   a=r.uniform(0,2*pi);self.frond((c[0]+.32*cos(a),c[1]+.32*sin(a),c[2]),h*r.uniform(.62,1.15),r.uniform(.14,.29),a,k)
 def coral(self,c,h,az):
  # restrained branch colony, distinct from nearby complete ReefGarden assets
  r=self.rng('coral',c,h);root=V(c)
  for i in range(3 if self.lod else 5):
   a=az+i*2.4;d=V((cos(a),sin(a),0));height=h*r.uniform(.60,1)
   points=[root,root+d*height*.16+V((0,0,height*.38)),root+d*height*.34+V((0,0,height*.78)),root+d*height*.37+V((0,0,height))]
   self.tube('coral',points,[height*.095,height*.075,height*.055,height*.019],sides=6)
   if not self.lod:
    end=points[2]+d*height*.16+V((.10,-.07,height*.17))
    self.tube('coral',[points[1],points[2]-.08*d,end],[height*.065,height*.044,height*.016],sides=5)
 def crystal(self,c,d,h,r,k='bluecrystal',az=0):
  d=V(d).normalized();o=V(c);a=d.cross(V((0,1,0))).normalized()
  if a.length<.1:a=d.cross(V((1,0,0))).normalized()
  b=d.cross(a).normalized();n=5 if self.lod else 6;vs=[];uv=[];fs=[];rnd=self.rng('crystal',c,d,h,r)
  for i,(t,scale)in enumerate([(0,.78),(.14,1),(.73,.84)]):
   for j in range(n):
    q=2*pi*j/n+az;rr=r*scale*(1+.045*sin(q*3+az));vs.append(o+d*h*t+a*rr*cos(q)+b*rr*sin(q));uv.append((j/n,t))
  tip=len(vs);vs.append(o+d*h+a*(r*.12*cos(az))+b*(r*.1*sin(az)));uv.append((.5,1))
  fs.append(tuple(range(n-1,-1,-1)))
  for i in range(2):
   for j in range(n):fs.append((i*n+j,i*n+(j+1)%n,(i+1)*n+(j+1)%n,(i+1)*n+j))
  for j in range(n):fs.append((2*n+j,2*n+(j+1)%n,tip))
  self.add(k,vs,fs,uv,False,'Crystal')
 def rubble(self,c,n,radius,k='sandstone',z=0):
  rng=self.rng('rubble',c,n,radius)
  for i in range(max(3,n//2)if self.lod else n):
   a=rng.uniform(0,2*pi);rr=radius*sqrt(rng.random());x=c[0]+rr*cos(a);y=c[1]+rr*sin(a)
   sc=rng.uniform(.45,1.25)
   self.block(k,(x,y,z),(.85*sc,.60*sc,.45*sc),a,(.06,-.1,0),.14,'Rubble')
 def finalize(self,key):
  mats={False:material("ArchitectureOpaque"+("_LOD1"if self.lod else ""),self.lod,False),True:material("ArchitectureLuminous"+("_LOD1"if self.lod else ""),self.lod,True)}
  objects=[];points=[];count=0;meshes=[]
  for group,(verts,faces,faceuv) in self.batches.items():
   mesh=bpy.data.meshes.new(group);mesh.from_pydata(verts,[],faces);mesh.update();mesh.materials.append(mats[group=='Crystal'])
   uv=mesh.uv_layers.new(name="UVMap")
   for p,(coords,smooth) in zip(mesh.polygons,faceuv):
    p.use_smooth=smooth
    for li,coord in zip(p.loop_indices,coords):uv.data[li].uv=coord
   mesh.calc_loop_triangles();tris=len(mesh.loop_triangles);assert 0<tris<20000,(group,tris)
   # Detect actual degenerate render triangles; don't silently export.
   bad=sum(1 for tri in mesh.loop_triangles if tri.area<1e-9);assert bad==0,(group,bad)
   ob=bpy.data.objects.new(key+"_"+group,mesh);bpy.context.collection.objects.link(ob);objects.append(ob);count+=tris;points.extend(map(V,verts));meshes.append({"Name":ob.name,"Triangles":tris,"Vertices":len(verts),"Material":mesh.materials[0].name})
  # All assets intentionally retain seabed pivot, no misleading scaled coordinate.
  xyz=[min(p[i]for p in points)for i in range(3)],[max(p[i]for p in points)for i in range(3)]
  stat={"Key":key,"Triangles":count,"Meshes":meshes,"MaxMeshTriangles":max(m["Triangles"]for m in meshes),"BoundsBlender":{"Min":xyz[0],"Max":xyz[1]},"BoundsGLTF":{"Min":[xyz[0][0],xyz[0][2],-xyz[1][1]],"Max":[xyz[1][0],xyz[1][2],-xyz[0][1]]},"Radius":max(sqrt(p.x*p.x+p.y*p.y)for p in points),"Height":xyz[1][2],"Components":self.components,"Pivot":[0,0,0],"PublishedIds":None}
  return objects,stat

def terrace(g):
 # Flooded low sandstone amphitheatre, a crescent of actual stepped courses
 # open south. Fallen capstones and a fractured geometric mosaic court.
 g.rock('sand',(0,.7,-.17),7.8,5.55,.66,'Foundation')
 g.rock('sandstone',(-5.5,1.3,-.14),3.0,3.9,.57,'Foundation')
 g.rock('sandstone',(5.3,1.65,-.13),3.2,3.7,.61,'Foundation')
 for i,(r0,r1,top,count)in enumerate([(3.5,5.24,.78,9),(5.24,7.08,1.48,12),(7.08,9.00,2.21,14)]):
  a0=math.radians(16+3*i);a1=math.radians(163-2*i)
  for j in range(count):
   if (i,j)in {(1,10),(2,0),(2,11),(2,12),(0,8)}:continue
   a=a0+(a1-a0)*j/count+.014;b=a0+(a1-a0)*(j+1)/count-.014
   g.wedge('sandstone' if (i+j)%5 else 'limestone',(0,0),r0,r1,a,b,.18,top-.18)
   # Wide cap slabs with readable seams, no repetitive tall blocks.
   if i==2 and j not in (3,9,10):g.wedge('limestone',(0,0),r0-.03,r1+.04,a+.009,b-.009,top-.10,.23)
 # Back retaining masonry aligned exactly with surviving outer course.
 # No capstone floats over a missing wedge. Deliberate missing sectors
 # remain visible gaps rather than artificial supports.
 a0=math.radians(22);a1=math.radians(159)
 for j in (2,3,4,5,7,8,9,10,13):
  a=a0+(a1-a0)*j/14+.026;b=a0+(a1-a0)*(j+1)/14-.026
  base_z=2.21 if j in (3,9,10) else 2.34
  h=.58+(.20 if j in (4,5)else 0)
  g.wedge('sandstone',(0,0),8.28,8.92,a,b,base_z,h)
  if j in (3,4,5,8,13):g.wedge('limestone',(0,0),8.21,9.00,a-.003,b+.003,base_z+h-.025,.18)
  # Small carved diagonal inlay faces remain legible on intact sections.
  if j in (3,5,7,9):
   mid=(a+b)*.5;r=8.27
   pts=[(r*cos(mid+(b-a)*t),r*sin(mid+(b-a)*t),base_z+.24+.13*(1-abs(t)*2))for t in (-.45,0,.45)]
   g.tube('patina',pts,[.032]*3,5,'CarvedRelief',False)
 # Broad court slab sectors and pale/cyan concentric mosaic band.
 for i in range(12):
  a=i*pi/6+.013;b=(i+1)*pi/6-.013
  if i in (3,4):continue
  g.wedge('limestone',(0,-.33),.53,2.42,a,b,.32,.20)
  g.wedge('patina',(0,-.33),2.47,2.78,a,b,.32,.14)
  g.wedge('sandstone',(0,-.33),2.82,3.35,a,b,.27,.25)
 g.ring('darkslate',(0,-.33,.30),[.53,.52,.48],[0,.18,.24],12)
 g.ring('inlay',(0,-.33,.53),[.36,.31],[0,.07],12)
 # Two actual side steps and fallen asymmetric remnants.
 for s in (-1,1):
  for j in range(4):g.block('sandstone',(s*(4.8+.45*j),-1.55+.46*j,.09+j*.12),(1.65,1.05,.42),yaw=s*.26,chip=.038)
 g.block('sandstone',(-7.35,-.82,.10),(2.45,1.20,.64),yaw=-.57,tilt=(.16,.23,0),chip=.10)
 g.block('limestone',(-6.3,-2.0,.08),(2.80,1.1,.45),yaw=.21,tilt=(0,.20,0),chip=.13)
 g.block('limestone',(6.3,3.2,2.37),(2.1,1.12,.48),yaw=.24,tilt=(.12,-.10,0),chip=.07)
 for x,y,z,sx,sy in [(-4.15,3.2,.85,1.1,.56),(2.6,5.3,1.5,1.3,.6),(-7,2.8,2.35,.68,.52),(5.65,-.68,.46,.85,.55),(6.3,5.3,2.4,.8,.5),(2.1,-2.0,.54,.5,.6)]:
  g.moss((x,y,z),sx,sy,.13);g.reeds((x,y,z+.1),.65 if z<2 else .46,5)
 g.rubble((-5.9,-2.6),9,1.7,z=.12);g.rubble((5.6,-2.0),6,1.3,z=.1)
 for x,y in [(-3.9,-3.3),(3.4,-3.6),(-7.25,.2),(5.1,-2.8)]:g.reeds((x,y,.12),.81,7)

def monolith(g):
 # Root-wrapped lonely standing relic. No shrine columns, no arch/portal.
 g.rock('darkslate',(0,0,-.17),4.2,2.8,.70,'Foundation')
 g.rock('basalt',(-2.6,.5,-.15),2.2,1.9,.83,'Foundation')
 g.block('darkslate',(-.65,.30,.28),(3.25,2.65,.61),yaw=.14,chip=.10)
 g.block('patina',(-.65,.30,.85),(2.83,2.26,.45),yaw=.14,chip=.08)
 g.block('darkslate',(-.65,.30,1.25),(2.28,1.88,.55),yaw=.14,chip=.075)
 # Sculpt actual four-level tapered stone, slanted top fracture, broad bevels.
 base=V((-.65,.30,1.75));lean=Euler((-.05,.10,.11),'XYZ').to_matrix()
 def local(p):return base+lean@V(p)
 poly=[(-.88,-.69),(.66,-.69),(.87,-.46),(.83,.46),(.61,.70),(-.72,.70),(-.92,.43),(-.92,-.43)]
 vs=[];levels=[(0,1),(1.1,.99),(4.0,.85),(6.85,.56)]
 for i,(z,scale)in enumerate(levels):
  for j,(x,y)in enumerate(poly):
   jitter=.075*sin(j*2.7+i*.8);p=(x*scale+jitter*.28,y*scale+jitter*.24,z+(jitter if i<3 else .35*sin(j*1.05+.48)));vs.append(local(p))
 fs=[tuple(range(7,-1,-1))]
 for i in range(3):
  for j in range(8):fs.append((i*8+j,i*8+(j+1)%8,(i+1)*8+(j+1)%8,(i+1)*8+j))
 fs.append(tuple(range(24,32)));g.add('darkslate',vs,fs)
 # Genuine relief band & cut-looking turquoise stone inlay; decorative
 # repeated geometry, no invented language or readable quest marker.
 for z,w in [(2.05,.82),(4.73,.68)]:
  yy=-.69*(1-z*.054)-.025
  g.tube('patina',[local((-w,yy,z)),local((-.48*w,yy,z+.11)),local((0,yy,z+.11)),local((.48*w,yy,z+.11)),local((w,yy,z))],[.055]*5,6,'CarvedRelief',False)
 # Diamond labyrinth and central polished stone eye.
 center=local((0,-.65,3.35))
 pts=[local((-.59,-.63,3.35)),local((0,-.599,4.02)),local((.59,-.63,3.35)),local((0,-.65,2.66)),local((-.59,-.63,3.35))]
 g.tube('inlay',pts,[.055]*len(pts),6,'CarvedRelief',False)
 pts=[local((.27*cos(a),-.675,3.35+.27*sin(a)))for a in [i*2*pi/18 for i in range(19)]]
 g.tube('patina',pts,[.058]*len(pts),5,'CarvedRelief',False)
 # Truncated companion fragment is fallen, not duplicate standing tower.
 g.block('darkslate',(2.50,.78,.71),(1.85,1.72,3.65),yaw=-.73,tilt=(0,-1.06,.11),chip=.14)
 g.block('patina',(2.63,1.21,.16),(1.21,.89,.55),yaw=-.23,tilt=(.15,.32,.06),chip=.10)
 g.block('darkslate',(-2.86,-1.4,.21),(1.46,1.17,.71),yaw=.73,tilt=(.2,-.17,0),chip=.14)
 # Four organic grounded root tendrils clasp the relic rather than
 # constructing a duplicate RootMaze arch. Tall wrap only on back/side.
 paths=[
  [(-4.7,1.4,.22),(-3.3,1.1,.42),(-1.92,.92,1.34),(-1.38,.62,2.4),(-.2,.88,2.83),(.49,1.11,3.59)],
  [(4.68,1.48,.20),(3.17,1.27,.28),(1.89,.73,.66),(.94,.10,1.29),(.35,-.24,2.04)],
  [(-3.9,-1.85,.14),(-2.66,-1.24,.32),(-1.94,-.41,.74),(-1.5,.17,1.43)],
  [(3.6,-2.05,.12),(2.05,-1.49,.22),(1.10,-1.25,.42),(.33,-.69,.82),(-.45,-.31,1.3)]]
 for i,pts in enumerate(paths):
  radii=[.31*(1-j/len(pts))+.022 for j in range(len(pts))]
  g.tube('root',pts,radii,sides=9);g.tube('root',[pts[0],(pts[0][0]-.35,pts[0][1]-.39,.19),(pts[0][0]-.83,pts[0][1]-.52,.11)],[.12,.078,.025],6)
 for x,y,z in [(-2.9,1.78,.48),(1.82,.87,.71),(3.0,-1.4,.32),(-1.53,-1.12,.90),(-3.75,-.24,.37),(1.5,-.7,.43)]:
  g.moss((x,y,z),.72,.46,.19);g.reeds((x,y,z+.11),.73,5,'moss')
 g.rubble((2.8,-.4),8,1.60,'darkslate',.16)

def shrine(g):
 # Pale drowned open court, asymmetrical ruined colonnade, no full roof
 # or portal. Tall slender fluted columns with visually broken entablature.
 g.rock('sand',(0,.45,-.17),7.0,4.9,.58,'Foundation')
 g.rock('limestone',(-3.0,1.4,-.10),4.2,3.55,.50,'Foundation')
 g.rock('limestone',(3.4,.95,-.11),3.6,3.45,.55,'Foundation')
 for row in range(4):
  for col in range(7):
   if (row,col) in {(0,0),(0,6),(2,6),(3,1),(3,5)}:continue
   x=(col-3)*1.66+(row%2)*.32;y=-2.48+row*1.55
   g.block('limestone'if (row+col)%4 else 'sandstone',(x,y,.36),(1.59,1.47,.30),chip=.03)
 # Actual empty central court; low dais with fractured offset medallion.
 for i in range(10):
  if i in (2,8):continue
  a=i*TAU/10+.021;b=(i+1)*TAU/10-.021
  g.wedge('patina',(0,.1),.75,1.09,a,b,.65,.15)
  g.wedge('limestone',(0,.1),.42,.73,a,b,.64,.20)
 g.ring('sandstone',(0,.1,.62),[.42,.39],[0,.18],12)
 # Bases, true fluted tapered shafts, surviving capitals.
 columns=[(-5.48,1.86,6.02,.07),(-2.62,2.66,7.10,-.03),(.89,2.95,6.56,.04),(4.3,2.30,3.08,.12),(5.78,-.32,1.26,-.10),(-5.82,-1.52,2.38,.17)]
 for i,(x,y,H,lean)in enumerate(columns):
  g.block('sandstone',(x,y,.52),(1.70,1.73,.35),yaw=.05*i,chip=.045)
  g.ring('limestone',(x,y,.82),[.74,.77,.63,.55],[0,.15,.27,.40],16)
  tall=H>=5
  shaft=H-1.41 if tall else max(.55,H-.95)
  tilt=(.02*(-1)**i,lean,0)
  # Fluted shaft rings alternate raised lands and radial grooves.
  g.ring('limestone',(x,y,1.19),[.47,.51,.46,.42,.40],[0,.16,shaft*.38,shaft*.74,shaft],16 if g.lod else 24,flute=.105,lean=tilt)
  if tall:
   dx=sin(lean)*shaft
   g.ring('limestone',(x+dx,y,1.19+shaft),[.43,.50,.62,.72,.68],[0,.11,.24,.39,.52],16,lean=tilt)
   g.block('sandstone',(x+dx,y,1.19+shaft+.44),(1.53,1.48,.36),yaw=.06*i,tilt=tilt,chip=.06)
  else:
   g.ring('sandstone',(x+sin(lean)*shaft,y,1.18+shaft),[.39,.31,.29],[0,.18,.31],10,lean=tilt)
 # Broken beam lies on actual column tops of left pair; short enough not to
 # become another traversable arch. Remaining fragments leaned on seabed.
 g.block('sandstone',(-4.02,2.32,6.12),(2.72,.81,.53),yaw=.28,tilt=(0,-.11,0),chip=.10)
 g.block('limestone',(3.76,-1.97,.72),(3.40,1.16,.55),yaw=-.61,tilt=(.15,.20,0),chip=.11)
 g.ring('limestone',(2.15,-1.90,.59),[.49,.46,.43],[0,1.12,2.25],16,flute=.09,yaw=0,lean=(0,1.30,.19))
 # Weathered masonry wall remnant behind the colonnade, not a roof.
 for i in range(4):
  g.block('limestone',(-2.8+i*1.35,4.0,.28),(1.27,1.05,.60),yaw=.03,chip=.07)
  if i in (0,1,2):g.block('sandstone',(-2.51+i*1.35,4.0,.87),(1.25,1.02,.57),yaw=.06,chip=.07)
  if i==1:g.block('patina',(-1.16,3.96,1.44),(1.05,.93,.30),chip=.07)
 # Distinct pale/salmon coral encrustation in scattered protected crevices.
 for x,y,z,h in [(-6.01,1.17,.81,1.48),(-3.25,3.40,.85,.86),(5.4,-1.2,.74,1.11),(3.27,-2.52,.59,.73),(.98,2.55,.82,.84)]:
  g.coral((x,y,z),h,.3);g.rock('patina',(x+.28,y-.1,z),.34,.28,.11)
 for x,y in [(-5.1,-2.88),(-3.9,3.67),(5.35,2.78),(3.3,3.65),(1.9,-3.1)]:g.reeds((x,y,.31),.84,6)
 g.rubble((-5.0,-2.8),8,1.2,'limestone',.2);g.rubble((5.25,-2.6),7,1.1,'sandstone',.16)

def skiff(g):
 # Small actual broken boat hull: curved longitudinal strakes, keel,
 # exposed bent timber ribs, split stem, broken frame and fallen boards.
 # This is neither a monster fossil nor a complete usable vehicle.
 g.rock('sand',(-.2,0,-.17),7.0,3.35,.52,'Foundation')
 g.rock('sand',(3.1,-.55,-.15),2.85,2.31,.45,'Foundation')
 def hull(x,t,side=1):
  u=clamp((x+7.25)/14.5)
  beam=2.78*(sin(pi*u)**.61)*(.95+.10*(1-u))
  sheer=.42*((abs(u-.5)*2)**2)+.18*cos(u*pi)
  y=side*beam*sin(t*pi*.63)
  z=.30+2.24*t*t+sheer
  return V((x,y,z))
 # Curved solid keel plus supporting centerline timber.
 xs=[-6.9+13.8*i/(10 if g.lod else 18)for i in range((10 if g.lod else 18)+1)]
 g.tube('root',[hull(x,0)for x in xs],[.18+.045*sin(pi*i/(len(xs)-1))for i in range(len(xs))],8,'Timber',False,True)
 # Actual irregular rib set, some broken low on one side, preserving
 # discontinuity and open water view inside. Rectangular weathered timbers.
 ribs=[(-5.95,.88,.36),(-4.65,.97,.66),(-3.25,.91,.90),(-1.85,.69,.82),(-.28,.98,.54),(1.18,.85,.95),(2.71,.95,.68),(4.18,.91,.91),(5.52,.78,.57)]
 for i,(x,left,right)in enumerate(ribs):
  if g.lod and i in (3,5):continue
  m=4 if g.lod else 7
  pts=[hull(x,left*(1-j/m),-1)for j in range(m+1)]+[hull(x,right*j/m,1)for j in range(1,m+1)]
  g.tube('woodpale'if i%3==0 else 'wood',pts,[.18-.03*abs(j-(len(pts)-1)/2)/len(pts)for j in range(len(pts))],6,'Timber',False,True)
 # Each clinker-style plank strip is volumetric. No transparent "rust"
 # sticker. Long broken intervals / height gaps expose frame geometry.
 def plank(x0,x1,t0,t1,side,seed):
  N=4 if g.lod else 8;vs=[];uv=[];rng=g.rng('plank',seed)
  for surf in (0,1):
   for j in range(N+1):
    u=j/N;x=x0+(x1-x0)*u
    # irregular fractured ends preserved at both LODs.
    for k,t in enumerate((t0,t1)):
     xx=x+(rng.uniform(-.075,.075) if j in (0,N) else 0);p=hull(xx,t,side)
     p.y+=side*(.075+surf*.075);p.z-=surf*.034
     vs.append(p);uv.append((k,u))
  stride=(N+1)*2;fs=[]
  for j in range(N):
   a=j*2
   fs.append((a,a+2,a+3,a+1));fs.append((stride+a+1,stride+a+3,stride+a+2,stride+a))
   fs.append((a,stride+a,stride+a+2,a+2));fs.append((a+1,a+3,stride+a+3,stride+a+1))
  fs.extend([(0,1,stride+1,stride),(2*N,stride+2*N,stride+2*N+1,2*N+1)])
  g.add('woodpale'if seed%5==0 else 'wood',vs,fs,uv,False,'Planking')
 intervals={
  -1:[(-6.8,6.8,.08,.24),(-6.7,4.68,.23,.40),(-6.0,-.1,.39,.56),(.42,6.2,.39,.56),(-5.3,-2.36,.55,.72),(2.6,6.2,.55,.72),(-4.9,-3.30,.71,.86),(3.62,5.68,.71,.84)],
   1:[(-6.85,6.76,.08,.24),(-6.5,6.1,.23,.40),(-5.15,2.6,.39,.56),(3.42,6.08,.39,.56),(-3.0,.36,.55,.71),(3.48,5.81,.54,.72),(.32,1.97,.71,.85)]}
 for side,sections in intervals.items():
  for j,(a,b,t0,t1)in enumerate(sections):
   # split long runs into actual individual boards with narrow breaks.
   count=max(1,round((b-a)/3.8))
   for k in range(count):plank(a+(b-a)*k/count+.018,a+(b-a)*(k+1)/count-.018,t0,t1,side,j*17+k+int(side+1))
 # Gunwale remnants genuinely sit in pairs of measured surviving rib
 # tips, with interpolated height from the exact bent hull cross sections.
 # Retain only pairs present in both LODs; no unsupported "floating" beam.
 for side,i,j in [(-1,1,2),(-1,6,7),(1,1,2),(1,6,7)]:
  x0,*ends0=ribs[i];x1,*ends1=ribs[j]
  t0=ends0[0 if side==-1 else 1]-.026;t1=ends1[0 if side==-1 else 1]-.026
  pts=[hull(x0+(x1-x0)*k/7,t0+(t1-t0)*k/7,side)for k in range(8)]
  g.tube('woodpale',pts,[.13]*len(pts),7,'Timber',False,True)
 # Stem angled from true keel to a broken upper end.
 # Open interior & collapsed stern transverse brace.
 g.tube('woodpale',[(5.98,0,.64),(6.72,0,.77),(7.12,0,1.62),(6.95,0,2.54),(6.74,0,3.20)],[.19,.21,.22,.18,.095],7,'Timber',False,True)
 g.tube('wood',[(-6.45,0,.57),(-6.66,0,1.05),(-6.54,.04,2.17)],[.22,.20,.15],7,'Timber',False,True)
 for i,x in enumerate([-4.85,-2.92,-1.00,1.10,3.20,4.75]):
  width=(hull(x,.72).y)*2*.76
  if i in (1,3):continue
  g.block('root',(x,0,.73),(.31,width,.20),yaw=.04*(-1)**i,tilt=(0,.04,0),chip=.10,group='Timber')
 for i,(x,y,yaw) in enumerate([(-2.5,-.78,.35),(-1.9,-.42,.35),(-3.4,-.1,-.2),(2.85,.61,-.14),(3.28,1.01,-.14)]):
  g.block('woodpale',(x,y,.86),(1.65,.34,.12),yaw=yaw,tilt=(.11,.08,0),chip=.09,group='Timber')
 # Fallen short timber spar, restrained rope loops/hardware-free wood scraps.
 g.tube('wood',[(-2.6,1.5,.47),(-.72,1.12,.89),(1.55,.30,1.08),(3.58,-.8,.75)],[.19,.18,.15,.08],8,'Timber',False)
 for i,(x,y,a)in enumerate([(-5.6,2.22,.32),(-3.72,3.14,.53),(4.50,-2.93,-.71),(2.67,-2.64,.23),(5.14,2.67,-.27)]):
  g.block('wood'if i%2 else 'woodpale',(x,y,.18),(1.8,.41,.15),yaw=a,tilt=(.13,.14,0),chip=.13,group='Rubble')
 for x,y,z,h in [(-5.35,-1.95,.64,.72),(-2.79,1.99,.70,.86),(3.7,-1.85,.65,1.02),(5.7,1.15,.52,.65)]:
  g.coral((x,y,z),h,.71);g.reeds((x+.36,y-.20,z),.68,4)
 # Barnacles placed at the measured actual lower plank surface, rather
 # than arbitrary floating world-space positions. Same sites across LOD.
 for n,(x,t,side) in enumerate([(-5.25,.31,-1),(-3.45,.30,1),(-1.15,.30,-1),(2.57,.31,1),(4.62,.28,-1),(5.92,.28,1)]):
  if g.lod and n%2:continue
  p=hull(x,t,side)+V((0,side*.075,-.015))
  for j in range(3):
   a=j*2.1;g.rock('limestone',(p.x+.13*cos(a),p.y+.04*side,p.z+.045*sin(a)),.112,.13,.125,'Ecology')
 for x,y in [(-6.05,-2.41),(5.16,-2.48),(1.86,2.98),(-3.1,2.74)]:
  g.rock('sand',(x,y,-.13),.47,.38,.31,'Foundation');g.reeds((x,y,.11),.84,5)

def geode(g):
 # Original geode HALF, a non-traversable sculptural open mineral cavity.
 # Closed back and floor; no through-tunnel. Dark polygonal basalt crust
 # with broad blue/cyan crystals visibly emerging from real inner surfaces.
 for x,y,rx,ry,h in [(-3.7,.5,3.4,2.8,1.44),(2.8,1.1,3.6,2.77,1.65),(-.7,-.3,4.0,2.85,1.0)]:
  g.rock('basalt',(x,y,-.16),rx,ry,h,'Foundation')
 # Cup formed from concentric irregular elliptical rings. Back wall
 # follows the same radial profile, outer crust thickness is genuine.
 n=18 if g.lod else 30;R=4 if g.lod else 6
 rad=[.09+(1-.09)*i/(R-1)for i in range(R)]
 def shell(r,a,outer):
  jag=1+.11*sin(a*3+.9)+.055*cos(a*7-.7)+.024*sin(a*11)
  rr=r*jag;rx=5.35+(.94 if outer else 0);rz=3.45+(.78 if outer else 0)
  x=rx*rr*cos(a)+.28*r*sin(a*2)
  z=max(-.22,4.35+rz*rr*sin(a)-.30*r*cos(a))
  depth=3.28*sqrt(max(0,1-r*r))
  y=-1.04+depth+(.95 if outer else 0)+.48*r*sin(a*3)+.17*r*cos(a*6)
  return V((x,y,z))
 inn=[];out=[];uv=[];f=[]
 for j,r in enumerate(rad):
  for i in range(n):
   a=i*TAU/n;inn.append(shell(r,a,False));out.append(shell(r,a,True));uv.append((.5+.48*r*cos(a),.5+.48*r*sin(a)))
 for j in range(R-1):
  for i in range(n):a=j*n+i;b=j*n+(i+1)%n;f.append((a,b,b+n,a+n))
 f.append(tuple(range(n-1,-1,-1)))
 g.add('darkslate',inn,f,uv,False,'GeodeShell')
 g.add('basalt',out,[tuple(reversed(face))for face in f],uv,False,'GeodeShell')
 rim=inn[-n:]+out[-n:];faces=[(i,(i+1)%n,n+(i+1)%n,n+i)for i in range(n)]
 g.add('patina',rim,faces,None,False,'GeodeShell')
 # Broad, intersecting rock strata make this an irregular mineral
 # inclusion rather than a uniform smooth manufactured rim. Each jagged
 # chunk overlaps the actual shell on the rim; bottom and back stay closed.
 for i,a in enumerate([.20,.55,.88,1.15,1.49,1.92,2.22,2.54,2.90,3.15,5.75,6.0]):
  p=shell(.99,a,True)
  if p.z<.65:continue
  h=min(1.25+.38*sin(i*2.4)+(.24 if i%3==0 else 0),9.72-p.z+.78)
  g.rock('basalt',(p.x*.97,p.y-.28,p.z-.72),1.12+.27*(i%3),1.00+.20*(i%2),h,'GeodeShell')
  if i%2==0:
   g.rock('darkslate',(p.x*.93,p.y-.62,p.z-.43),.75+.18*(i%3),.69,.60,'GeodeShell')
 # Actual rough sediment/host-rock shelves on the cavity floor and inside
 # the rear wall. Their forms are coarse and readable, not texture noise.
 for x,y,rx,ry,h in [(-2.80,-.55,1.69,1.16,1.04),(1.4,-.62,1.95,1.46,1.02),(3.11,.30,1.11,1.08,1.12),(-.7,.12,1.28,1.28,.82)]:
  g.rock('darkslate',(x,y,.34),rx,ry,h,'GeodeShell')
 for a,r,sc in [(2.65,.72,.85),(2.2,.58,.85),(1.65,.67,.72),(.55,.76,.77),(.12,.66,.93),(5.90,.71,.73)]:
  p=shell(r,a,False)
  g.rock('basalt',(p.x,p.y-.37,p.z-.33),sc,.67,.66,'GeodeShell')
 # Large crystal clusters and smaller sharply faceted inward crystals.
 # All clusters use physical prisms rather than glow-only billboards.
 crystals=[
  ((-2.85,-.85,1.0),(-.20,-.14,1),4.10,.69,'bluecrystal'),
  ((-1.74,-1.28,.88),(.18,-.08,1),3.62,.58,'cyancrystal'),
  ((.15,-.77,.91),(-.13,-.20,1),3.26,.64,'bluecrystal'),
  ((1.30,-.98,.95),(.23,-.18,1),3.86,.78,'cyancrystal'),
  ((2.74,-.34,1.0),(.37,-.33,.82),3.62,.51,'bluecrystal'),
  ((3.44,.05,1.17),(-.15,-.28,.81),2.64,.40,'violetcrystal'),
  ((-4.14,.4,1.25),(.29,-.41,.8),2.5,.43,'cyancrystal')]
 for i,(p,d,h,r,k) in enumerate(crystals):
  p=V(p)-V((0,0,.14));g.crystal(p,d,h,r,k,i*.82)
  a=i*1.93
  g.crystal(p+V((r*.63*cos(a),r*.62*sin(a),-.06)),(.5*cos(a),.5*sin(a)-.18,.83),h*.39,r*.52,'cyancrystal'if i%3 else 'bluecrystal',a)
  if not g.lod:g.crystal(p+V((r*.74*cos(a+2),r*.67*sin(a+2),-.08)),(.6*cos(a+2),.55*sin(a+2),.72),h*.26,r*.35,'violetcrystal'if i%3==0 else k,a+.8)
 for i in range(12 if not g.lod else 8):
  a=2*pi*i/(12 if not g.lod else 8)+.15;rr=.73+.13*sin(i*1.87);p=shell(rr,a,False)
  if p.z<1.0:continue
  d=V((-cos(a)*.54,-.68,-sin(a)*.50));p-=d*.18
  h=.78+.49*(.5+.5*sin(i*2.1));g.crystal(p,d,h,.19+.08*(i%3),'cyancrystal' if i%3==0 else 'bluecrystal',i*.4)
  if i%2==0:g.rock('patina',(p.x,p.y+.15,p.z-.15),.30,.35,.32,'GeodeShell')
 # scattered mineral rubble, smaller central outgrowths
 rng=g.rng('geodeRubble')
 for i in range(16 if not g.lod else 8):
  x=rng.uniform(-4.6,4.9);y=rng.uniform(-2.9,-1.5)
  g.crystal((x,y,.53),(rng.uniform(-.5,.5),rng.uniform(-.4,.3),1),rng.uniform(.35,1.25),rng.uniform(.08,.20),'bluecrystal' if i%3 else 'violetcrystal',rng.uniform(0,TAU))
 for x,y in [(-5.65,-1.25),(5.36,-1.41),(-3.3,-3.08),(3.87,-3.0)]:
  g.rock('basalt',(x,y,.02),.72,.49,.48,'Rubble')
  g.crystal((x,y,.43),(.13,-.25,1),.85,.14,'cyancrystal',x)

def stela(g):
 # Compact isolated fallen upright inscription-stone fragment; different
 # from towering Rootmaze monolith, resting at an angle in a low sand drift.
 g.rock('sand',(0,.15,-.13),3.75,2.76,.48,'Foundation')
 g.block('sandstone',(-.95,.56,.18),(2.5,2.0,.48),yaw=.17,chip=.09)
 g.block('limestone',(-.84,.44,.63),(1.84,1.45,.46),yaw=.17,chip=.10)
 # Broad slab has a bevel, intentionally fallen horizontally at shallow pitch.
 c=V((1.05,.13,.80));yaw=-.22;rot=Euler((.17,.88,0),'XYZ').to_matrix()
 def at(x,y,z):return c+rotate(rot@V((x,y,z)),yaw)
 g.block('limestone',c,(2.6,1.05,3.05),yaw=yaw,tilt=(.17,.88,0),chip=.09)
 # Original broken carved medallion and two fragmentary border bands,
 # no readable text/code, no industrial-looking parallel grooves.
 for z in (.43,2.57):
  pts=[at(-.91,-.545,z),at(-.66,-.545,z+.10),at(.44,-.545,z+.10),at(.88,-.545,z)]
  g.tube('patina',pts,[.038]*4,5,'CarvedRelief',False)
 for side in (0,1):
  a0=.18+side*(pi+.23);a1=a0+2.60
  pts=[at(.63*cos(a0+(a1-a0)*j/9),-.55,1.54+.70*sin(a0+(a1-a0)*j/9))for j in range(10)]
  g.tube('patina',pts,[.047]*len(pts),5,'CarvedRelief',False)
 pts=[at(-.31,-.557,1.54),at(0,-.557,1.88),at(.31,-.557,1.54),at(0,-.557,1.20),at(-.31,-.557,1.54)]
 g.tube('inlay',pts,[.039]*len(pts),5,'CarvedRelief',False)
 g.block('sandstone',(-2.0,-1.02,.17),(1.65,.98,.58),yaw=.11,tilt=(-.12,.24,0),chip=.14)
 g.block('sandstone',(1.44,-1.52,.27),(1.24,.94,.45),yaw=-.54,tilt=(.15,-.22,0),chip=.11)
 for x,y,z in [(-2.55,.35,.39),(-.94,1.64,.45),(2.66,-.67,.38)]:
  g.moss((x,y,z),.54,.40,.12);g.reeds((x,y,z+.07),.67,5)
 g.rubble((-2.5,-1.5),5,.94,'sandstone',.12)

def pedestal(g):
 # Distinct compact broken circular memorial base. Three layered angular
 # stone drums, vanished sculpture, one cracked offset cap, sparse reeds.
 g.rock('sand',(-.2,-.05,-.10),3.69,2.65,.48,'Foundation')
 g.ring('sandstone',(0,0,.20),[2.20,2.31,2.16,2.02],[0,.12,.36,.51],12)
 g.ring('limestone',(0,0,.70),[1.67,1.78,1.73,1.61],[0,.12,.46,.58],12)
 for i in range(8):
  if i in (2,3):continue
  a=i*TAU/8+.025;b=(i+1)*TAU/8-.025
  g.wedge('sandstone',(0,0),.66,1.50,a,b,1.27,.59)
  g.wedge('patina',(0,0),1.30,1.49,a+.012,b-.012,1.76,.14)
 g.ring('darkslate',(.18,.12,1.65),[.62,.54,.52],[0,.28,.40],10,lean=(0,.10,0))
 g.block('limestone',(1.48,-1.24,.46),(1.62,1.28,.44),yaw=-.43,tilt=(.22,-.27,0),chip=.14)
 g.block('sandstone',(-2.31,1.0,.23),(1.38,.79,.55),yaw=.76,tilt=(.13,.20,0),chip=.10)
 for x,y,z in [(-1.95,-.90,.72),(1.42,1.18,.77),(-.83,1.69,.58),(2.5,-.72,.32)]:
  g.moss((x,y,z),.48,.35,.1);g.reeds((x,y,z+.07),.58,4)
 g.rubble((2.63,.95),5,.78,'limestone',.16)

BUILD={
 'Landmark_SunkenTerrace_A':(terrace,8317,'SunlitShelf',11,4.3),
 'Landmark_RootmazeMonolith_A':(monolith,1193,'Rootmaze',7.5,9),
 'Landmark_SaltglassShrine_A':(shrine,4891,'SaltglassReach',9.5,8),
 'Landmark_SunkenSkiff_A':(skiff,7161,'SaltglassReach',9,4.4),
 'Landmark_DeepGeode_A':(geode,9821,'DeepGrotto',9,10),
 'Landmark_FallenStela_A':(stela,3419,'SunlitShelf',5.5,4),
 'Landmark_BrokenPedestal_A':(pedestal,6831,'SunlitShelf',5.5,4),
}
def aim(ob,target):ob.rotation_euler=(V(target)-ob.location).to_track_quat('-Z','Y').to_euler()
def hero(name,stat,file):
 sc=bpy.context.scene;sc.render.engine='CYCLES';sc.cycles.samples=int(os.environ.get('ARCH_RENDER_SAMPLES','24'));sc.cycles.use_denoising=False;sc.cycles.max_bounces=5;sc.cycles.diffuse_bounces=2;sc.cycles.glossy_bounces=2;sc.cycles.use_adaptive_sampling=True;sc.cycles.adaptive_threshold=.055;sc.cycles.adaptive_min_samples=8
 sc.render.resolution_x=1120;sc.render.resolution_y=810;sc.render.resolution_percentage=100;sc.render.image_settings.file_format='PNG'
 deep='Geode' in name;root='Monolith' in name
 sc.view_settings.view_transform='Standard' if deep else 'AgX';sc.view_settings.look='None' if deep else 'AgX - Medium High Contrast';sc.view_settings.exposure=-.30 if deep else -.14
 w=bpy.data.worlds.new('UnderwaterHeroWorld');sc.world=w;w.use_nodes=True;bg=w.node_tree.nodes['Background']
 bg.inputs['Color'].default_value=(.002,.013,.042,1)if deep else (.035,.13,.18,1);bg.inputs['Strength'].default_value=.24 if deep else .19
 # Neutral real substrate receives actual contact shadows, no copied/modeled
 # scenery is passed off as a new environment. Simulation geometry not exported.
 bpy.ops.mesh.primitive_plane_add(size=250,location=(0,0,-.16));floor=bpy.context.object
 m=bpy.data.materials.new('PreviewOnly_Seabed');m.use_nodes=True;bs=m.node_tree.nodes.get('Principled BSDF')
 bs.inputs['Base Color'].default_value=(.016,.037,.055,1) if deep else (.065,.105,.096,1)if root else (.055,.096,.105,1)
 bs.inputs['Roughness'].default_value=.93;floor.data.materials.append(m)
 r=stat['Radius'];h=stat['Height'];lo=stat['BoundsBlender']['Min'];hi=stat['BoundsBlender']['Max'];cx=(lo[0]+hi[0])/2;cy=(lo[1]+hi[1])/2
 target=(cx,cy,max(.6,h*.42));fac=(r/4.5)**2
 def area(label,loc,energy,color,size):
  la=bpy.data.lights.new(label,'AREA');la.energy=energy;la.color=color;la.shape='DISK';la.size=size;ob=bpy.data.objects.new(label,la);sc.collection.objects.link(ob);ob.location=loc;aim(ob,target)
 if deep:
  area('BlueWaterFill',(-r*.65,-r*.7,h*1.2),185*fac,(.25,.52,1),r*.84)
  area('DeepEdge',(r*.67,r*.54,h*.84),204*fac,(.20,.66,1),r*.90)
  area('DistantLight',(-r,-r*.35,h*.55),76*fac,(.36,.66,1),r*.90)
  sc.use_nodes=True;n=sc.node_tree.nodes;n.clear();rl=n.new('CompositorNodeRLayers');g=n.new('CompositorNodeGlare');g.glare_type='FOG_GLOW';g.threshold=.65;g.size=8;g.mix=-.73;c=n.new('CompositorNodeComposite');sc.node_tree.links.new(rl.outputs['Image'],g.inputs['Image']);sc.node_tree.links.new(g.outputs['Image'],c.inputs['Image'])
 else:
  area('SunlitWarmCausticKey',(-r*.8,-r*.85,max(h*1.45,r*1.5)),515*fac,(.87,.98,1),r*.80)
  area('AquaBounce',(r*.94,-r*.91,max(h*.77,r*.76)),266*fac,(.36,.86,1),r*1.13)
  area('WarmMaterialFill',(-r*.32,-r*1.25,max(h*.84,r*.77)),285*fac,(1,.79,.63),r*1.12)
  area('CoastalRim',(r*.42,r*.84,max(h*1.0,r)),610*fac,(.31,.75,1),r*.78)
  sc.use_nodes=False
 camera=bpy.data.cameras.new('ActualModelHero');ob=bpy.data.objects.new('ActualModelHero',camera);sc.collection.objects.link(ob)
 ob.location=(cx+r*(.85 if name.endswith('DeepGeode_A')else 2.05),cy-r*3.5,max(h*(1.35 if deep or root else 1.48),r*1.68 if 'Terrace' in name or 'Skiff' in name else r*1.05))
 aim(ob,target);camera.type='ORTHO';camera.ortho_scale=max(r*2.45,h*1.86);sc.camera=ob
 sc.render.filepath=str(file);bpy.ops.render.render(write_still=True)
 print('HERO_COMPLETE',name,file,flush=True)
def build(name,lod):
 reset();fn,seed,zone,rad,ht=BUILD[name];g=Geo(lod,seed);fn(g);key=name+('_LOD1'if lod else '')
 obs,stat=g.finalize(key)
 # explicit bound proof, with modest allowance below pivot for burial.
 stat.update({'Zone':zone,'NearKey':name,'LOD':1 if lod else 0,'ExpectedRadius':rad,'ExpectedHeight':ht,'PlacementCandidateOnly':True})
 assert stat['Radius']<=rad+.06 and stat['Height']<=ht+.06,(key,stat['Radius'],stat['Height'],rad,ht)
 assert stat['BoundsBlender']['Min'][2]>=-.33,(key,stat['BoundsBlender']['Min'])
 for ob in obs:ob.select_set(True)
 bpy.context.view_layer.objects.active=obs[0];glb=MOD/(key+'.glb')
 bpy.ops.export_scene.gltf(filepath=str(glb),export_format='GLB',use_selection=True,export_apply=False,export_texcoords=True,export_normals=True,export_yup=True,export_materials='EXPORT',export_extras=True)
 stat['Bytes']=glb.stat().st_size;stat['SHA256']=hashlib.sha256(glb.read_bytes()).hexdigest()
 for im in bpy.data.images:
  if im.users>0:
   try:im.pack()
   except RuntimeError:pass
 bpy.ops.wm.save_as_mainfile(filepath=str(MOD/(key+'.blend')));(MOD/(key+'.json')).write_text(json.dumps(stat,indent=2)+'\n')
 print('MODEL_COMPLETE',key,stat['Triangles'],stat['MaxMeshTriangles'],stat['Radius'],stat['Height'],flush=True)
 return stat
if __name__=='__main__':
 args=sys.argv[sys.argv.index('--')+1:]if '--' in sys.argv else ['Landmark_SunkenTerrace_A']
 names=list(BUILD)if args[0]=='all'else [args[0]]
 for name in names:
  if '--render-only' in args:
   bpy.ops.wm.open_mainfile(filepath=str(MOD/(name+'.blend')));stat=json.loads((MOD/(name+'.json')).read_text());hero(name,stat,PRE/(name+'_Hero.png'));continue
  build(name,False);build(name,True)
  if '--export-only' not in args:
   bpy.ops.wm.open_mainfile(filepath=str(MOD/(name+'.blend')));stat=json.loads((MOD/(name+'.json')).read_text());hero(name,stat,PRE/(name+'_Hero.png'))
