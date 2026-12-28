"""Original procedural visual-only aquarium wing architecture; Blender 4.3.
One stud/unit, Blender X,-Roblox Z,Blender Z=Roblox Y, true room origin.
No tank, price, visitor, collider, or gameplay markers are baked into these shells.
"""
import bpy, math, json, sys, hashlib
from pathlib import Path
from mathutils import Vector, Matrix
ROOT=Path(__file__).resolve().parent.parent
PLAN=ROOT.parent/'aquarium_planning'
P=json.loads((PLAN/'AQUARIUM_PALETTE.json').read_text()); CON=json.loads((PLAN/'AQUARIUM_AUTHOR_MODEL_FAMILY_CONSTRAINTS.json').read_text())
TAU=2*math.pi

def rgb(h):
 s=h.lstrip('#'); a=[int(s[i:i+2],16)/255 for i in (0,2,4)]
 return tuple(v/12.92 if v<.04045 else ((v+.055)/1.055)**2.4 for v in a)
COL={**P['Common'],'CreamWall':'#F2E7D4','StoneLight':'#F4E6CF','StoneShade':'#C8B69B','TimberGrainA':'#C18C58','TimberGrainB':'#AA7547','ReefRoofA':'#BD8651','ReefRoofB':'#CE995E','ReefRoofC':'#B57D46','BrineRoofA':'#A57248','BrineRoofB':'#B88658','BrineRoofC':'#94623D','ReefAccent':P['RoomAccent']['ReefWing'],'BrineAccent':P['RoomAccent']['BrineGallery'],'ReefAccentDark':'#477F6E','BrineAccentDark':'#305777','GlassReef':'#A6D7CD','GlassBrine':'#A2D5E8','FloorPale':'#EFE0C6','FloorBorder':'#D2B98D','DarkJoint':'#6C4A32','WarmMetal':'#9D7857','LockStone':'#D5C3A8','LockLight':'#EEE1C7','LockWood':'#B28656'}

def mat(name):
 m=bpy.data.materials.get(name)
 if m:return m
 m=bpy.data.materials.new(name);m.use_nodes=True;bs=m.node_tree.nodes.get('Principled BSDF'); c=rgb(COL[name]);alpha=.16 if name in ('GlassReef','GlassBrine') else 1.0
 m.diffuse_color=(*c,alpha);bs.inputs['Base Color'].default_value=(*c,1);bs.inputs['Alpha'].default_value=alpha
 bs.inputs['Roughness'].default_value=.18 if name in ('GlassReef','GlassBrine') else (.62 if 'Timber' in name or 'Roof' in name else .8)
 if name in ('GlassReef','GlassBrine'):
  try:m.surface_render_method='BLENDED'
  except Exception:pass
  # Separate, thin authored glazing with alpha (not a transparent enclosed room cube).
  bs.inputs['Specular IOR Level'].default_value=.36
 if name=='LightWarm':bs.inputs['Emission Color'].default_value=(*c,1);bs.inputs['Emission Strength'].default_value=.65
 return m

class Batch:
 def __init__(self,key,lod):self.key=key;self.lod=lod;self.g={};self.aux=[]
 def add(self,group,vertices,faces,material):
  g=self.g.setdefault(group,{'v':[],'f':[],'m':[]});n=len(g['v']);g['v'].extend(tuple(v) for v in vertices);g['f'].extend(tuple(n+i for i in p)for p in faces);g['m'].extend([material]*len(faces))
 def box(self,g,c,s,m):
  x,y,z=c; a,b,d=(q*.5 for q in s)
  if min(a,b,d)<=1e-6:return
  v=[(x+i*a,y+j*b,z+k*d)for k in (-1,1)for j in (-1,1)for i in (-1,1)]
  self.add(g,v,[(0,2,3,1),(4,5,7,6),(0,1,5,4),(2,6,7,3),(0,4,6,2),(1,3,7,5)],m)
 def prism(self,g,points,offset,m):
  v=[]
  for p in points:
   vv=Vector(p)
   if not v or (vv-v[-1]).length>1e-6:v.append(vv)
  if len(v)>2 and (v[0]-v[-1]).length<1e-6:v.pop()
  if len(v)<3:return
  n=len(v); vv=v+[p+Vector(offset)for p in v]
  faces=[tuple(range(n-1,-1,-1)),tuple(range(n,n*2))]+[(i,(i+1)%n,(i+1)%n+n,i+n)for i in range(n)]
  self.add(g,vv,faces,m)
 def slab(self,g,points,thick,m):self.prism(g,points,(0,0,-thick),m)
 def chamfer(self,g,c,s,m,r=.06):
  if self.lod and r<.15:return self.box(g,c,s,m)
  x,y,z=c;w,d,h=s;a=w*.5;b=d*.5;r=min(r,a*.45,b*.45)
  q=[(-a+r,-b),(a-r,-b),(a,-b+r),(a,b-r),(a-r,b),(-a+r,b),(-a,b-r),(-a,-b+r)]
  self.prism(g,[(x+i,y+j,z-h*.5)for i,j in q],(0,0,h),m)
 def beam(self,g,a,b,w,h,m,bevel=.035):
  a,b=Vector(a),Vector(b);d=b-a
  if d.length<.001:return
  v=d.normalized();ref=Vector((0,0,1)) if abs(v.z)<.88 else Vector((0,1,0));r=v.cross(ref).normalized();u=r.cross(v).normalized()
  x=w*.5;y=h*.5;k=min(bevel,x*.48,y*.48)
  pts=[(-x,-y),(x,-y),(x,y),(-x,y)]if self.lod else [(-x+k,-y),(x-k,-y),(x,-y+k),(x,y-k),(x-k,y),(-x+k,y),(-x,y-k),(-x,-y+k)]
  self.prism(g,[a+r*i+u*j for i,j in pts],d,m)
 def plane(self,g,pts,m):self.add(g,pts,[tuple(range(len(pts)))],m)
 def cylinder(self,g,c,r,h,m,n=16,axis=(0,0,1)):
  c=Vector(c);a=Vector(axis).normalized();ref=Vector((0,0,1))if abs(a.z)<.9 else Vector((0,1,0));u=a.cross(ref).normalized();v=a.cross(u).normalized()
  self.prism(g,[c-a*h*.5+r*(u*math.cos(i*TAU/n)+v*math.sin(i*TAU/n))for i in range(n)],a*h,m)
 def sign(self,text,center,width,accent):
  # Physical room identifier, not UI/price/owner or interaction marker.
  x,y,z=center; self.chamfer('FacadeDetails',(x,y-.035,z),(width,.12,.79),'OceanNavy',.045)
  self.chamfer('FacadeDetails',(x,y+.018,z),(width-.11,.055,.67),accent,.035)
  curve=bpy.data.curves.new(self.key+'_RoomName','FONT');curve.body=text;curve.align_x='CENTER';curve.align_y='CENTER';curve.size=.57;curve.extrude=0 if self.lod else .008;curve.bevel_depth=.002 if not self.lod else 0;curve.bevel_resolution=0;curve.resolution_u=2 if self.lod else 6
  ob=bpy.data.objects.new('RoomIdentifier',curve);bpy.context.collection.objects.link(ob);ob.location=(x,y+.058,z);ob.rotation_euler=Matrix(((-1,0,0),(0,0,1),(0,1,0))).to_euler();ob.data.materials.append(mat('CreamWall'));bpy.context.view_layer.update()
  if ob.dimensions.x>width-.5:ob.scale*= (width-.5)/ob.dimensions.x
  bpy.ops.object.select_all(action='DESELECT');ob.select_set(True);bpy.context.view_layer.objects.active=ob;bpy.ops.object.convert(target='MESH');ob.name='RoomIdentifier';bpy.ops.object.transform_apply(location=True,rotation=True,scale=True);self.aux.append(ob)
 def finish(self):
  import bmesh
  obs=[]
  for group,d in self.g.items():
   mesh=bpy.data.meshes.new(group+'_Geometry');mesh.from_pydata(d['v'],[],d['f']);mesh.validate(verbose=False);mesh.update();o=bpy.data.objects.new(group,mesh);bpy.context.collection.objects.link(o)
   names=list(dict.fromkeys(d['m']));indices={n:i for i,n in enumerate(names)}
   for n in names:mesh.materials.append(mat(n))
   for f,n in zip(mesh.polygons,d['m']):f.material_index=indices[n]
   if group!='Glazing':
    bm=bmesh.new();bm.from_mesh(mesh);bmesh.ops.recalc_face_normals(bm,faces=list(bm.faces));bm.to_mesh(mesh);bm.free()
   # Simple repeatable face-planar UVs retained for future texture upgrades.
   uv=mesh.uv_layers.new(name='UVMap')
   for f in mesh.polygons:
    n=f.normal;axis=max(range(3),key=lambda a:abs(n[a]));a,b=[i for i in range(3)if i!=axis]
    for i in f.loop_indices:
     q=mesh.vertices[mesh.loops[i].vertex_index].co;uv.data[i].uv=(q[a]/4,q[b]/4)
   o['TT_AssetKey']=self.key;o['TT_VisualOnly']=True;obs.append(o)
  obs+=self.aux
  for ob in obs:
   ob.data.calc_loop_triangles();assert 0<len(ob.data.loop_triangles)<20000,(ob.name,len(ob.data.loop_triangles))
  return obs

# True structural floor datum; flat coherent inlays, no raised decorative lip.
def floor(b,locked=False,brine=False):
 top=.08 if locked else .10; bot=-.16 if locked else -.18
 # One closed outside plinth shell, material-colored top grid only; no
 # duplicated concealed internal box faces between adjacent stone panels.
 a,c,d,e=-8.975,8.975,-13.975,13.975
 b.add('Foundation',[(a,d,bot),(c,d,bot),(c,e,bot),(a,e,bot),(a,d,top),(c,d,top),(c,e,top),(a,e,top)],[(3,2,1,0),(0,1,5,4),(1,2,6,5),(2,3,7,6),(3,0,4,7)],'StoneShade'if locked else'CreamStone')
 xx=[-8.975,-8.45,-8.29,8.29,8.45,8.975];yy=[-13.975,-13.44,-13.28,-2.67,-2.45,2.45,2.67,13.28,13.44,13.975]
 for i,(a,c) in enumerate(zip(xx,xx[1:])):
  for j,(d,e) in enumerate(zip(yy,yy[1:])):
   m='FloorSand'
   if i in (0,4) or j in (0,8):m='StoneShade' if locked else 'FloorBorder'
   elif i in (1,3) or j in (1,7):m='BrineAccent' if brine else 'ReefAccent'
   elif j in (3,5):m='FloorBorder'
   elif j==4:m='FloorPale'
   b.plane('Foundation',[(a,d,top),(c,d,top),(c,e,top),(a,e,top)],m)

# Wall plane, openings expressed in true wall coordinates; native width5.6,
# visual 5.88 clearance. No art in reserved 6.4-high seam prism.
def wall(b,name,axis,coord,start,end,openings,accent,brine=False,outer=False):
 # axis='Y': variable x; axis='X': variable y. All art in exact .30 wall depth.
 t=.30;zlo=.10;zhi=7.8; horiz=[start,end];vert=[zlo,1.08,1.46,6.85,zhi]
 for typ,a,c,d,e in openings:horiz.extend((a,c));vert.extend((d,e))
 horiz=sorted(set(horiz));vert=sorted(set(vert))
 def pos(u,z,off=0):return (u,coord+off,z)if axis=='Y' else (coord+off,u,z)
 def dims(w,h,th):return(w,th,h)if axis=='Y'else(th,w,h)
 outward=(1 if coord>0 else -1)
 for a,c in zip(horiz,horiz[1:]):
  for d,e in zip(vert,vert[1:]):
   mid=(a+c)*.5;z=(d+e)*.5
   if any(q[1]<mid<q[2]and q[3]<z<q[4]for q in openings):continue
   m='CreamStone' if z<1.08 else ('TimberLight' if z<1.46 else ('CreamWall' if not outer else ('TimberGrainA' if brine else 'CreamWall')))
   b.box('Walls',pos(mid,z),dims(c-a,e-d,t),m)
 # Flush lower trim not crossing doors. Outer and inner face details stay
 # within native wall inner plane (8.675/13.675) and exact plot seam.
 for a,c in zip(horiz,horiz[1:]):
  mid=(a+c)*.5
  if any(q[0]=='door' and q[1]<mid<q[2]for q in openings):continue
  if outer:
   # Genuine physically raised exterior timber bands, no coincident faces.
   for z,h,m in [(1.10,.19,'TimberHoney'),(1.46,.16,'TimberLight'),(7.61,.26,'TimberDark')]:
    b.box('TimberFrame',pos(mid,z,outward*.205),dims(c-a,h,.11),m)
 for typ,a,c,d,e in openings:
  mid=(a+c)*.5;h=e-d;w=c-a;z=(d+e)*.5
  if typ=='door':
   # Actual portal unobstructed, jamb inner edge>=2.94.
   # Framing lies IN the oversized aperture, not coplanar with solid wall.
   # Inner edge ±2.825 (canonical clear half2.8); head underside6.46.
   for u in (a+.057,c-.057):b.box('TimberFrame',pos(u,(.12+e)*.5),dims(.11,e-.12,t),'TimberHoney')
   b.box('TimberFrame',pos(mid,e-.04),dims(w-.22,.08,t),'TimberDark')
  else:
   # Nested timber trim/wall reveals, thin independent translucent panes.
   edge=.17 if not b.lod else .19
   for u in (a+edge*.5,c-edge*.5):b.box('TimberFrame',pos(u,z),dims(edge,h,t),'GlassFrame')
   for ht in (d+edge*.5,e-edge*.5):b.box('TimberFrame',pos(mid,ht),dims(w,edge,t),'GlassFrame')
   if outer:
    # Warm layered window reveals around thin dark structural sash. Real
    # wood surround external to the wall, never inside the visitor corridor.
    for u in (a-.075,c+.075):b.box('FacadeDetails',pos(u,z,outward*.225),dims(.16,h+.29,.12),'TimberHoney')
    b.box('FacadeDetails',pos(mid,d-.10,outward*.239),dims(w+.43,.19,.15),'TimberLight')
    b.box('FacadeDetails',pos(mid,e+.075,outward*.225),dims(w+.40,.16,.12),'TimberHoney')
   panes=2 if w<5 else (3 if not b.lod else 2)
   for i in range(1,panes):b.box('TimberFrame',pos(a+w*i/panes,z),dims(.10,h-.15,t),'GlassFrame')
   if brine and not b.lod:b.box('TimberFrame',pos(mid,d+h*.71),dims(w-.12,.095,t),'GlassFrame')
   # Transparent pane is single plane at center of wall, no opaque tank copy.
   pg=[pos(a+.08,d+.08),pos(c-.08,d+.08),pos(c-.08,e-.08),pos(a+.08,e-.08)];b.plane('Glazing',pg,'GlassBrine'if brine else'GlassReef')
 # Timber posts and warm articulated cladding on solid intervals, no route encroachment.
 if outer:
  for a,c in zip(horiz,horiz[1:]):
   mid=(a+c)*.5
   if any(q[1]<mid<q[2] for q in openings):continue
   ln=c-a
   if ln<.16:continue
   b.box('FacadeDetails',pos(mid,4.23,outward*.219),dims(min(ln,.43),6.50,.135),'TimberHoney' if not brine else 'TimberDark')
  # Continuous warm wood exterior wainscot beneath the true glass banks,
  # uninterrupted by nonexistent fake front doors. Real shallow panel relief.
  n=max(4,int((end-start)/(1.7 if b.lod else .92)))
  for j in range(n):
   u=start+(j+.5)*(end-start)/n;w=(end-start)/n-.029
   b.box('FacadeDetails',pos(u,.78,outward*.209),dims(w,.93,.115),'TimberGrainA'if (j%4)else'TimberGrainB')
  b.box('FacadeDetails',pos((start+end)*.5,.22,outward*.205),dims(end-start,.23,.105),'CreamStone')
 # High warm wall fixtures at solid centers, physically supported and outside route.
 if outer and not b.lod:
  for u in (start+.67,end-.67):
   if any(q[1]-.16<u<q[2]+.16 for q in openings):continue
   # actual sconce bounded inside its wall plane; warm shade shape.
   matCenter=pos(u,6.67,-outward*.105)
   b.box('FacadeDetails',matCenter,dims(.48,.61,.08),'TimberDark')
   b.box('FacadeDetails',pos(u,6.67,-outward*.12),dims(.29,.38,.05),'LightWarm')

def open_shell(b,brine):
 floor(b,False,brine);accent='BrineAccent'if brine else'ReefAccent'
 end=8.975;span=13.675
 # Exposed front actual large windows, no invented external door.
 if brine:
  front=[('window',-7.98,-6.18,2.38,6.28),('window',-5.63,5.63,2.10,6.45),('window',6.18,7.98,2.38,6.28)]
  windows=[('window',-12.45,-2.18,2.28,6.35),('window',2.18,12.45,2.28,6.35)]
 else:
  front=[('window',-7.78,-3.18,1.95,6.72),('window',-2.73,2.73,1.95,6.72),('window',3.18,7.78,1.95,6.72)]
  windows=[('window',-12.52,-7.05,1.84,6.62),('window',-6.50,-.72,1.84,6.62),('window',.72,6.50,1.84,6.62),('window',7.05,12.52,1.84,6.62)]
 door=[('door',-2.94,2.94,.10,6.54)]
 wall(b,'Front','Y',13.825,-end,end,front,accent,brine,True)
 wall(b,'Back','Y',-13.825,-end,end,door,accent,brine,False)
 wall(b,'Left','X',-8.825,-span,span,door if brine else windows,accent,brine,not brine)
 wall(b,'Right','X',8.825,-span,span,windows if brine else door,accent,brine,brine)
 # Low stone plinth corner blocks, entirely inside native visual shell.
 for x in (-8.73,8.73):
  for y in (-13.73,13.73):
   b.chamfer('TimberFrame',(x,y,.42),(.48,.48,.64),'CreamStone',.065)
   b.chamfer('TimberFrame',(x,y,4.25),(.42,.42,7.05),'TimberDark'if brine else'TimberHoney',.045)
 # Restrained front nautical/botanical architectural fascia identifier.
 b.sign('BRINE GALLERY'if brine else'REEF WING',(0,14.10,7.21),8.35 if brine else 6.8,accent+'Dark')
 # Distinct carved facade framing, two real front upper bands.
 if brine:
  b.box('FacadeDetails',(0,14.04,6.77),(17.6,.075,.16),'BrineAccentDark')
  for x in (-8.1,8.1):
   b.box('FacadeDetails',(x,14.04,7.09),(.76,.085,.64),'TimberDark')
   b.cylinder('FacadeDetails',(x,14.105,7.09),.215,.035,'TimberLight',12 if b.lod else 20,(0,1,0))
   for j in range(4):
    a=j*TAU/4; b.beam('FacadeDetails',(x,14.12,7.09),(x+.17*math.cos(a),14.12,7.09+.17*math.sin(a)),.035,.028,'BrineAccentDark',.008)
 else:
  b.box('FacadeDetails',(0,14.04,6.99),(17.6,.075,.10),'ReefAccentDark')
  for x in (-7.85,7.85):
   # Carved expressive simple leaf relief (no interactive marker).
   for sg in (-1,1):
    pts=[(x,14.13,7.0),(x+sg*.32,14.13,7.22),(x+sg*.28,14.13,7.53),(x,14.13,7.32)];b.prism('FacadeDetails',pts,(0,-.035,0),'ReefAccent')

# Real sloping roof board geometry, white/cream stone shared wall standard.
def L(a,b,t):return tuple(x+(y-x)*t for x,y in zip(a,b))
def roof_patch(b,pts,materials,n,th=.20,tri=False):
 b.slab('RoofShell',pts,th,'TimberDark')
 # Width-wise distinct wood boards follow the exact plane. Each is inset
 # in tangent coordinate, genuine tiny seam to dark continuous sheathing.
 a,c,d=pts[:3];e=pts[3]if len(pts)==4 else d
 for i in range(n):
  u0=i/n+.0025;u1=(i+1)/n-.0025
  A=L(a,c,u0);B1=L(a,c,u1);C=L(e,d,u1);D=L(e,d,u0)
  row=[(p[0],p[1],p[2]+.047)for p in (A,B1,C,D)];b.slab('RoofBoards',row,.053,materials[(i*7+i//3)%len(materials)])
 # broad trim along all exposed geometry edges; shared outer edges exact.
 for i in range(len(pts)):
  p,q=pts[i],pts[(i+1)%len(pts)];b.beam('RoofFascia',p,q,.15,.19,'TimberLight',.024)

def reef_roof(b):
 x0,x1,x2=-9.83,2.25,8.89; y0,y1=-13.88,15.02
 a=(x0,y0,8.28);c=(x0,y1,8.28);d=(x1,y1,10.60);e=(x1,y0,10.60)
 roof_patch(b,[a,c,d,e],['ReefRoofA','ReefRoofB','ReefRoofC'],8 if b.lod else 19)
 roof_patch(b,[(x1,y0,9.15),(x1,y1,9.15),(x2,y1,8.25),(x2,y0,8.25)],['ReefRoofA','ReefRoofB'],8 if b.lod else 17)
 # Clear clerestory stair profile at front & rear, opening carries light.
 for y in (13.80,-13.80):
  b.prism('RoofShell',[(x0+.87,y,7.77),(x1,y,7.77),(x1,y,10.40),(x0+.87,y,8.26)],(0,-.12 if y>0 else .12,0),'TimberHoney')
  b.prism('RoofShell',[(x1,y,7.77),(x2,y,7.77),(x2,y,8.25),(x1,y,9.12)],(0,-.12 if y>0 else .12,0),'TimberHoney')
 # Continuous raised northlight (single glazed strip and structural posts).
 for z in (9.22,10.40):b.beam('RoofFascia',(x1,y0+.08,z),(x1,y1-.08,z),.22,.17,'TimberDark')
 n=4 if b.lod else 7
 for i in range(n):
  A=y0+.15+(y1-y0-.30)*i/n;B1=y0+.15+(y1-y0-.30)*(i+1)/n
  b.box('RoofFascia',(x1,A,9.83),(.19,.18,1.31),'TimberHoney')
  b.plane('Glazing',[(x1,A+.09,9.30),(x1,B1-.09,9.30),(x1,B1-.09,10.33),(x1,A+.09,10.33)],'GlassReef')
 b.box('RoofFascia',(x1,y1-.15,9.83),(.19,.18,1.31),'TimberHoney')
 # Genuine interior rafters follow roof pitch, underside clear throughout.
 for y in ([-10,0,10]if b.lod else[-11,-7,-3,1,5,9,12.8]):
  b.beam('InteriorStructure',(-8.70,y,8.22),(x1,y,10.30),.18,.20,'TimberDark')
  b.beam('InteriorStructure',(x1,y,8.89),(8.70,y,8.06),.18,.20,'TimberDark')
 for x,z in [(-8.69,8.03),(8.69,8.01)]:b.beam('InteriorStructure',(x,-13.56,z),(x,13.55,z),.23,.19,'TimberLight')

def brine_roof(b):
 x0,x1=-8.89,9.83;y0,y1=-13.88,15.02;z=8.34;r0=(.47,-6.45,10.44);r1=(.47,7.12,10.44)
 a=(x0,y0,z);c=(x1,y0,z);d=(x1,y1,z);e=(x0,y1,z)
 cols=['BrineRoofA','BrineRoofB','BrineRoofC'];n=9 if b.lod else 20
 roof_patch(b,[a,e,r1,r0],cols,n);roof_patch(b,[c,d,r1,r0],cols,n)
 roof_patch(b,[a,c,r0],cols,7 if b.lod else 13);roof_patch(b,[e,d,r1],cols,7 if b.lod else 13)
 b.beam('RoofFascia',r0,r1,.25,.23,'TimberDark')
 # Actual eaves support inset warm timber upper perimeter, no shared overhang.
 for y in (-13.7,13.7):b.box('RoofShell',(0,y,8.025),(17.5,.22,.48),'TimberHoney')
 for x in (-8.70,8.70):b.box('RoofShell',(x,0,8.025),(.22,27.4,.48),'TimberHoney')
 for y in ([-9,0,9]if b.lod else[-11,-7,-3,1,5,9,12.5]):
  # Timber ceiling ties/haunches safely ABOVE actual tanks and visitor reserve.
  ry=max(-6.45,min(7.12,y));high=10.44-abs(ry-y)*.22-.22
  b.beam('InteriorStructure',(-8.65,y,8.12),(.47,y,high),.20,.22,'TimberDark')
  b.beam('InteriorStructure',(.47,y,high),(8.65,y,8.12),.20,.22,'TimberDark')
  if not b.lod and abs(y)<10:b.beam('InteriorStructure',(-8.60,y,7.92),(8.60,y,7.92),.15,.15,'TimberHoney')
 # Distinct useful roof ventilator: restrained low louvered wooden cupola.
 b.chamfer('RoofFascia',(.47,.35,10.58),(2.5,3.5,.26),'TimberDark',.10)
 b.chamfer('RoofFascia',(.47,.35,10.88),(2.10,3.05,.46),'BrineAccentDark',.08)
 for x in (-.60,1.54):
  for z0 in (10.76,10.92,11.08):b.box('RoofFascia',(x,.35,z0),(.075,2.68,.083),'TimberLight')
 b.chamfer('RoofFascia',(.47,.35,11.18),(2.55,3.54,.19),'TimberHoney',.08)
 # modest genuine peaked vent hood, not a fake upper room.
 roof_patch(b,[(-.92,-1.58,11.30),(-.92,2.27,11.30),(.47,2.27,11.74),(.47,-1.58,11.74)],cols,4 if b.lod else 6,.15)
 roof_patch(b,[(.47,-1.58,11.74),(.47,2.27,11.74),(1.86,2.27,11.30),(1.86,-1.58,11.30)],cols,4 if b.lod else 6,.15)

def locked(b,brine):
 floor(b,True,brine);accent='BrineAccentDark'if brine else'ReefAccentDark';side=1 if brine else -1
 # Exterior-only low construction outline. Shared doors remain free;
 # native lock/price/owner interactions live elsewhere, not in this art.
 b.chamfer('FoundationTrim',(0,13.56,.275),(17.40,.54,.39),'LockStone',.09)
 b.chamfer('FoundationTrim',(side*8.58,.05,.275),(.54,26.3,.39),'LockStone',.08)
 for y in (-11.8,-5.9,0,5.9,11.8):
  if brine:
   b.chamfer('FoundationTrim',(side*8.44,y,.37),(.95,1.36,.58),'CreamStone',.10)
   b.chamfer('FoundationTrim',(side*8.44,y,.70),(.97,1.39,.14),'TimberDark',.08)
  else:
   b.chamfer('FoundationTrim',(side*8.40,y,.29),(.68,.84,.42),'TimberHoney',.065)
   b.chamfer('FoundationTrim',(side*8.40,y,.525),(.76,.92,.12),'TimberLight',.07)
 # Character hint in two real future tank footprint inlays, flush at floor
 # top; flat outline not a fake finished tank or commerce marker.
 for y in (-7.5,7.5):
  for x in (-4.92,4.92):b.box('FoundationTrim',(x,y,.08),(.13,5.6,.018),accent)
  for s in (-1,1):b.box('FoundationTrim',(0,y+s*2.78,.08),(9.84,.13,.018),accent)
  if brine:
   for sx in (-1,1):
    for sy in (-1,1):b.chamfer('FoundationTrim',(sx*4.8,y+sy*2.56,.18),(.46,.46,.20),'TimberLight',.07)
  else:
   for sx in (-1,1):b.box('FoundationTrim',(sx*4.89,y,.08),(.27,1.35,.019),'TimberLight')
 # Distinct broad warm timber front construction facade base.
 for i,x in enumerate((-7.65,-3.84,0,3.84,7.65)):
  if brine:
   b.chamfer('FoundationTrim',(x,13.42,.34),(1.02,.86,.52),'CreamStone',.13)
   b.chamfer('FoundationTrim',(x,13.42,.64),(1.04,.89,.13),'TimberDark',.09)
  else:
   b.chamfer('FoundationTrim',(x,13.43,.31),(.76,.72,.45),'TimberHoney',.08)
   b.chamfer('FoundationTrim',(x,13.43,.58),(.81,.76,.107),'ReefAccent',.06)

KEYS={'AquariumRoom_ReefWing':(False,False),'AquariumRoom_BrineGallery':(True,False),'AquariumLocked_ReefWing':(False,True),'AquariumLocked_BrineGallery':(True,True)}

def reset():
 bpy.ops.object.select_all(action='SELECT');bpy.ops.object.delete(use_global=False)
 for m in list(bpy.data.materials):
  if m.users==0:bpy.data.materials.remove(m)
 bpy.context.scene.unit_settings.system='NONE'
 bpy.context.scene.render.engine='CYCLES'

def build(key,lod):
 reset(); br,lock=KEYS[key];k=key+('_LOD1'if lod else'');b=Batch(k,lod)
 if lock:locked(b,br)
 else:
  open_shell(b,br)
  if br:brine_roof(b)
  else:reef_roof(b)
 obs=b.finish();assert obs
 # Exact named authored root and origin, no geometry marker that changes bounds.
 root=bpy.data.objects.new(k,None);bpy.context.collection.objects.link(root);root.location=(0,0,0);root.empty_display_type='PLAIN_AXES';root['TT_VisualOnly']=True
 for o in obs:o.parent=root
 bpy.context.view_layer.update()
 pts=[o.matrix_world@v.co for o in obs for v in o.data.vertices];lo=[min(q[i]for q in pts)for i in range(3)];hi=[max(q[i]for q in pts)for i in range(3)]
 tri={o.name:len(o.data.loop_triangles)for o in obs};assert max(tri.values())<20000
 bpy.ops.object.select_all(action='DESELECT');root.select_set(True)
 for o in obs:o.select_set(True)
 bpy.context.view_layer.objects.active=root
 fp=ROOT/'assets'/(k+'.glb');bpy.ops.export_scene.gltf(filepath=str(fp),export_format='GLB',use_selection=True,export_apply=True,export_normals=True,export_texcoords=True,export_materials='EXPORT',export_cameras=False,export_lights=False)
 blend=ROOT/'assets'/(k+'.blend');bpy.context.preferences.filepaths.save_version=0;bpy.ops.wm.save_as_mainfile(filepath=str(blend))
 report={'Key':k,'AuthorOriginBlender':[0,0,0],'CoordinateBasis':'Blender X,-Roblox Z,Roblox Y','BoundsBlender':[lo,hi],'BoundsRobloxYUp':[[lo[0],lo[2],-hi[1]],[hi[0],hi[2],-lo[1]]],'Triangles':sum(tri.values()),'MeshTriangles':tri,'MaxIndividualMeshTriangles':max(tri.values()),'SHA256':hashlib.sha256(fp.read_bytes()).hexdigest(),'Bytes':fp.stat().st_size,'Materials':sorted({m.name for o in obs for m in o.data.materials}),'Intent':'Visual-only true modular room shell or locked foundation; native floor/door/tank/path/owner/price authority unchanged.'}
 (ROOT/'reports'/(k+'.json')).write_text(json.dumps(report,indent=2));print('BUILT',k,report['Triangles'],report['MaxIndividualMeshTriangles'],report['BoundsRobloxYUp'],flush=True)

if __name__=='__main__':
 args=sys.argv[sys.argv.index('--')+1:]if '--'in sys.argv else[];keys=[k for k in KEYS if not args or k in args or ('reef'in args and 'ReefWing'in k) or ('brine'in args and 'BrineGallery'in k)]
 for key in keys:
  for lod in (False,True):build(key,lod)
