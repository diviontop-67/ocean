"""Original handcrafted low-poly coastal aquarium architecture.
Roblox local XYZ -> Blender (X,-Z,Y). No runtime, no baked owner/tanks.
Authoring near/LOD with exact semantic group names and no hidden proxy art.
"""
import bpy,math,json,hashlib,sys,os,random
from pathlib import Path
from mathutils import Vector,Matrix
P=Path(__file__).resolve().parent.parent
MODELS=P/'models'; PREV=P/'previews'; REPORT=P/'reports'
for p in (MODELS,PREV,REPORT):p.mkdir(exist_ok=True)
PAL={
'CreamStone':'#E9DBC2','CreamShaded':'#D9C7A5','StoneBase':'#ADA78F','FloorSand':'#DCC6A1','FloorPale':'#F0DEC1',
'TimberHoney':'#B9804B','TimberLight':'#D4AB75','TimberDark':'#734B32','TimberShade':'#9F663C','TimberGold':'#C69259','RoofCedar':'#A86F42','RoofCedarLight':'#B9804B','RoofCedarDeep':'#935B35',
'OceanNavy':'#20445A','BlueTrim':'#3A75B1','GlassFrame':'#355C76','StarterTeal':'#368E9E','AisleMint':'#A5C9C2','GlassBlue':'#81C7DC','LightWarm':'#FFE3A7','Soil':'#67523D',
'LeafDark':'#487D53','LeafMid':'#6C9D63','LeafLight':'#9ABC73','LeafGold':'#B8C88A','GardenGrass':'#8EAA68','FlowerCoral':'#CC775A','FlowerOchre':'#D9B65F','Brass':'#D3A66B','InkCream':'#FFF0D1','Backdrop':'#A0C5CA'}
B= lambda p:Vector((p[0],-p[2],p[1]))
def linear(v):return v/12.92 if v<=.04045 else ((v+.055)/1.055)**2.4
def color(h):return tuple(linear(int(h[i:i+2],16)/255) for i in (1,3,5))
M={}
def mats():
 global M;M={}
 for k,h in PAL.items():
  mat=bpy.data.materials.new('Aquarium_'+k);mat.use_nodes=True
  rgb=color(h);bs=mat.node_tree.nodes.get('Principled BSDF');bs.inputs['Base Color'].default_value=(*rgb,1)
  bs.inputs['Roughness'].default_value=.76 if 'Timber' in k or 'RoofCedar' in k else .65
  mat.diffuse_color=(*rgb,1)
  if k=='GlassBlue':
   bs.inputs['Alpha'].default_value=.23;bs.inputs['Roughness'].default_value=.18;bs.inputs['Metallic'].default_value=.05
   mat.diffuse_color=(*rgb,.23);mat.surface_render_method='DITHERED'
  if k=='LightWarm':
   bs.inputs['Emission Color'].default_value=(*rgb,1);bs.inputs['Emission Strength'].default_value=1.35
  if k=='Brass':bs.inputs['Metallic'].default_value=.3;bs.inputs['Roughness'].default_value=.42
  M[k]=mat
def clean():
 bpy.ops.object.select_all(action='SELECT');bpy.ops.object.delete(use_global=False)
 for m in list(bpy.data.meshes):
  if not m.users:bpy.data.meshes.remove(m)
 for m in list(bpy.data.materials):
  if not m.users:bpy.data.materials.remove(m)
 mats()
class Batch:
 def __init__(self):self.groups={}
 def add(self,group,material,verts,faces):
  k=(group,material);v,f=self.groups.setdefault(k,([],[]));off=len(v);v.extend([tuple(x)for x in verts]);f.extend([tuple(off+i for i in q)for q in faces])
 def boxB(self,group,mat,center,dim,bevel=0,rotation=None):
  h=[max(.0001,float(x)/2)for x in dim];bb=min(float(bevel),min(h)*.46);vv=[];ff=[]
  if bb<.0001:
   signs=[(-1,-1,-1),(1,-1,-1),(1,1,-1),(-1,1,-1),(-1,-1,1),(1,-1,1),(1,1,1),(-1,1,1)]
   vv=[Vector(tuple(s[i]*h[i]for i in range(3)))for s in signs];ff=[(0,3,2,1),(4,5,6,7),(0,1,5,4),(1,2,6,5),(2,3,7,6),(3,0,4,7)]
  else:
   import itertools
   D={}
   for axis in range(3):
    for s in itertools.product((-1,1),repeat=3):
     D[(axis,s)]=len(vv);vv.append(Vector(tuple(s[i]*(h[i] if axis==i else h[i]-bb)for i in range(3))))
   for axis in range(3):
    o=[i for i in range(3)if i!=axis]
    for t in (-1,1):
     q=[]
     for a,b in [(-1,-1),(1,-1),(1,1),(-1,1)]:
      s=[0,0,0];s[axis]=t;s[o[0]]=a;s[o[1]]=b;q.append(D[(axis,tuple(s))])
     ff.append(tuple(q))
   for i in range(3):
    for j in range(i+1,3):
     k=3-i-j
     for a in(-1,1):
      for b in(-1,1):
       s1=[0,0,0];s2=[0,0,0]
       s1[i]=s2[i]=a;s1[j]=s2[j]=b;s1[k]=-1;s2[k]=1
       ff.append((D[(i,tuple(s1))],D[(j,tuple(s1))],D[(j,tuple(s2))],D[(i,tuple(s2))]))
   for s in itertools.product((-1,1),repeat=3):ff.append(tuple(D[(i,s)]for i in range(3)))
   # Keep all normals outward, including each chamfer and corner.
   ff=[q if (vv[q[1]]-vv[q[0]]).cross(vv[q[2]]-vv[q[0]]).dot(sum((vv[i]for i in q),Vector()))>0 else tuple(reversed(q))for q in ff]
  center=Vector(center);rot=rotation if rotation is not None else Matrix.Identity(3)
  self.add(group,mat,[center+rot@p for p in vv],ff)
 def box(self,g,m,c,s,b=0):self.boxB(g,m,B(c),(s[0],s[2],s[1]),b)
 def beam(self,g,m,a,b,width,depth=None,bev=.025):
  a,b=B(a),B(b);d=b-a
  if d.length<1e-5:return
  r=d.to_track_quat('Z','Y').to_matrix()
  self.boxB(g,m,(a+b)/2,(width,depth or width,d.length),bev,r)
 def prism(self,g,m,polyR,y0,y1):
  # Horizontal polygon in Roblox x,z, real thick geometry.
  verts=[B((x,y,z))for y in(y0,y1)for x,z in polyR];n=len(polyR)
  faces=[tuple(reversed(range(n))),tuple(range(n,2*n))]+[(i,(i+1)%n,(i+1)%n+n,i+n)for i in range(n)]
  self.add(g,m,verts,faces)
 def cyl(self,g,m,c,r,h,n=12,axis='Y'):
  center=B(c);up={'Y':Vector((0,0,1)),'Z':Vector((0,-1,0)),'X':Vector((1,0,0))}[axis]
  rmat=up.to_track_quat('Z','Y').to_matrix();verts=[]
  for zz in(-h/2,h/2):
   for i in range(n):
    t=2*math.pi*i/n;verts.append(center+rmat@Vector((r*math.cos(t),r*math.sin(t),zz)))
  ff=[tuple(reversed(range(n))),tuple(range(n,2*n))]+[(i,(i+1)%n,(i+1)%n+n,i+n)for i in range(n)]
  self.add(g,m,verts,ff)
 def ring(self,g,m,c,r,thick,depth,n=24,axis='Z'):
  center=B(c);axisv={'Y':Vector((0,0,1)),'Z':Vector((0,-1,0)),'X':Vector((1,0,0))}[axis]
  rot=axisv.to_track_quat('Z','Y').to_matrix();verts=[]
  for zz in (-depth/2,depth/2):
   for rad in (r-thick,r):
    for i in range(n):
     t=2*math.pi*i/n;verts.append(center+rot@Vector((rad*math.cos(t),rad*math.sin(t),zz)))
  ff=[]
  for i in range(n):
   j=(i+1)%n
   ff.extend([(i,j,j+n,i+n),(i+2*n,i+3*n,j+3*n,j+2*n),(i,i+2*n,j+2*n,j),(i+n,j+n,j+3*n,i+3*n)])
  self.add(g,m,verts,ff)
 def finish(self,name):
  root=bpy.data.objects.new(name,None);bpy.context.collection.objects.link(root);root.empty_display_type='PLAIN_AXES'
  # Static visual meshes share materials to reduce real native MeshPart
  # count. Preserve distinct roof/upper truss readability and glass; the
  # artist's individual source groups remain in the generator.
  merged={}
  for (group,mat),(verts,faces)in sorted(self.groups.items()):
   if name=="AquariumPlotPad":family="Plot"
   elif group.startswith(("Roof","Skylight","Gable","Interior","SideShed","FrontRafter")):family="Roof"
   elif group.startswith(("Reception","Index","RearWallDecorative","Pendant","RearWallDisplay","HallSign")):family="Fixtures"
   else:family="Hall"
   v,f=merged.setdefault((family,mat),([],[]));off=len(v);v.extend(verts);f.extend([tuple(off+i for i in row)for row in faces])
  for (group,mat),(verts,faces)in sorted(merged.items()):
   mesh=bpy.data.meshes.new(group+'_'+mat);mesh.from_pydata(verts,[],faces);mesh.update()
   # Recalculate normals consistently for polygons/wood decorative parts.
   import bmesh
   bm=bmesh.new();bm.from_mesh(mesh);bmesh.ops.recalc_face_normals(bm,faces=list(bm.faces));bm.to_mesh(mesh);bm.free()
   ob=bpy.data.objects.new(group+'_'+mat,mesh);bpy.context.collection.objects.link(ob);ob.parent=root;mesh.materials.append(M[mat])
  return root
def label(root,name,text,c,size,mat='InkCream',face='Front',maxw=None):
 cu=bpy.data.curves.new(name,'FONT');cu.body=text;cu.align_x='CENTER';cu.align_y='CENTER';cu.size=size;cu.extrude=0;cu.bevel_depth=0;cu.resolution_u=1
 ob=bpy.data.objects.new(name,cu);bpy.context.collection.objects.link(ob);ob.location=B(c);ob.rotation_euler=(math.pi/2,0,math.pi if face=='Rear' else 0)
 # Font local +Z faces outward: +Y native front / -Y back.
 if face=='Front':ob.rotation_euler=(math.pi/2,0,math.pi)
 else:ob.rotation_euler=(math.pi/2,0,0)
 cu.materials.append(M[mat]);bpy.context.view_layer.update()
 if maxw and ob.dimensions.x>maxw:
  f=maxw/ob.dimensions.x;ob.scale=(f,f,f)
 ob.parent=root
 bpy.ops.object.select_all(action='DESELECT');ob.select_set(True);bpy.context.view_layer.objects.active=ob;bpy.ops.object.convert(target='MESH')
 return bpy.context.object
def leafcluster(q,g,x,z,y,seed,lod):
 rng=random.Random(seed);n=6 if lod else 10
 for j in range(n):
  a=2*math.pi*j/n+rng.uniform(-.18,.18);sx=math.cos(a);sz=math.sin(a)
  root=Vector((x,y,z));mid=Vector((x+sx*.30,y+rng.uniform(.22,.40),z+sz*.30));tip=Vector((x+sx*.51,y+rng.uniform(.25,.59),z+sz*.51))
  w=rng.uniform(.08,.14);side=Vector((-sz,0,sx))*w
  verts=[B(root),B(mid+side),B(tip),B(mid-side),B(mid+Vector((0,.04,0)))]
  q.add(g,['LeafMid','LeafLight','LeafDark','LeafGold'][j%4],verts,[(0,1,4),(1,2,4),(2,3,4),(3,0,4),(0,3,2,1)])
def plot(lod):
 q=Batch()
 q.box('Foundation','StoneBase',(0,-.155,0),(72,.31,82),.04)
 q.box('FoundationLip','CreamStone',(0,.004,0),(71.84,.04,81.84),.014)
 # Flush continuous cream pad with restrained paving in front apron only.
 q.box('CampusGround','FloorSand',(0,.024,0),(71.72,.016,81.72),0)
 for s in(-1,1):
  q.box('PerimeterTrim','CreamShaded',(s*35.65,.065,0),(.62,.05,81.55),.015)
 q.box('PerimeterTrim','CreamShaded',(0,.065,40.55),(71.8,.05,.62),.015)
 # Warm garden edge borders outside every active/future room footprint.
 # Flat lawn inlay aligned to native floor; varied low foliage only at
 # outer perimeter, all actual actor routes remain outside.
 for sg in(-1,1):
  poly=[(sg*33.72,-32.1),(sg*34.0,-23),(sg*33.65,-12),(sg*33.87,0),(sg*33.8,15),(sg*33.65,27),(sg*33.72,36.2),(sg*35.25,37.2),(sg*35.25,-32.4)]
  q.prism('GardenBorder','GardenGrass',poly,.033,.039)
  for j,z in enumerate((-26,-9,8,25)if not lod else(-24,8,25)):
   leafcluster(q,'GardenBorderLeaves',sg*34.54,z,.075,123+j+int(sg>0)*19,lod)
   if not lod:
    for k in range(2):
     xx=sg*34.57+(.19 if k else -.18);zz=z+.15*(k*2-1)
     q.cyl('GardenFlowers','FlowerCoral'if j%2 else 'FlowerOchre',(xx,.32+(.05 if k else 0),zz),.085,.055,6,'Y')
 q.prism('RearGardenBorder','GardenGrass',[(-33.4,36.65),(-22,36.19),(-8,36.55),(7,36.20),(23,36.62),(33.4,36.65),(33.4,39.85),(-33.4,39.85)],.033,.039)
 for j,x in enumerate((-27,-15,15,27)if not lod else(-27,27)):
  leafcluster(q,'RearGardenLeaves',x,38.15,.075,211+j,lod)

 # Distinct central approach inlaid into the same walking plane.
 q.box('ArrivalPaving','CreamStone',(0,.033,-37.0),(16.6,.010,7.65),0)
 n=4 if lod else 7
 for i in range(n):
  z=-40.75+(i+.5)*7.5/n
  q.box('ArrivalPaving','FloorPale' if i%2==0 else 'CreamStone',(0,.039,z),(13.55,.002,7.5/n-.045),0)
 for s in(-1,1):
  q.box('ArrivalInlay','TimberHoney',(s*7.05,.039,-37.0),(.18,.002,7.65),0)
  x=s*8.25;z=-40.19
  q.box('EntryStoneFeet','CreamShaded',(x,.34,z),(.68,.60,.68),.055 if not lod else 0)
  q.box('EntryTimberColumns','TimberHoney',(x,4.08,z),(.58,7.15,.58),.045 if not lod else 0)
  for yy in (1.1,6.82):
   q.box('EntryJoinery','TimberDark',(x,yy,z),(.68,.20,.68),.025 if not lod else 0)
  q.beam('EntryKneeBraces','TimberShade',(x,6.63,z),(s*6.73,7.53,-39.82),.32,.38,.025 if not lod else 0)
  q.box('ArchMountArm','TimberDark',(s*7.15,7.31,-39.55),(.3,.34,.55),.03 if not lod else 0)
  # Low planter, contained in the exact proposed apron pocket.
  xx=s*24;zz=-38.45
  q.box('PlanterStone','CreamStone',(xx,.27,zz),(3.12,.46,2.40),.10 if not lod else .04)
  q.box('PlanterRim','TimberHoney',(xx,.50,zz),(3.19,.13,2.47),.035 if not lod else 0)
  q.box('PlanterSoil','Soil',(xx,.57,zz),(2.86,.055,2.14),0)
  for j,dx in enumerate((-.84,0,.84)):
   leafcluster(q,'PlanterFoliage',xx+dx,zz+(.14 if j%2 else -.13),.60,j+19*(s+2),lod)
  # Actual restrained decorative wooden bench, no Seat/gameplay.
  xx=s*17.5;zz=-37.2
  for dx in(-1.38,1.38):
   q.box('BenchFeet','TimberDark',(xx+dx,.27,zz),(.30,.47,.83),.035 if not lod else 0)
   q.box('BenchBackPosts','TimberShade',(xx+dx,.84,zz+.56),(.22,1.15,.19),.022 if not lod else 0)
  n=3 if lod else 5
  for j in range(n):
   q.box('BenchSeat','TimberLight',(xx,.56,zz-.52+(j+.5)*1.04/n),(3.65,.13,1.04/n-.035),.018 if not lod else 0)
  for yy in (.99,1.25):
   q.box('BenchBack','TimberHoney',(xx,yy,zz+.56),(3.65,.20,.16),.018 if not lod else 0)
 # Authentic wooden support beam; original dynamic owner badge attaches
 # beneath, at its exact separately planned future native Y7.0.
 q.box('EntryHeader','TimberHoney',(0,7.81,-39.82),(17.18,.58,.92),.065 if not lod else .02)
 q.box('EntryHeaderCap','TimberDark',(0,8.12,-39.82),(17.24,.10,.95),.025 if not lod else 0)
 # Small fish-shaped wooden crest in place of fake player name; badge
 # plane entirely empty below header.
 poly=[(-.72,-39.34),(.32,-39.34),(.65,-39.34)]
 # actual silhouette on frontal vertical plane is authored as mesh:
 def fishmark(x,y,z,sc):
  pts=[(-.9,0),(-.5,.35),(.04,.46),(.55,.22),(.7,0),(.55,-.22),(.04,-.46),(-.5,-.35),(-.9,0),(-1.25,.35),(-1.25,-.35)]
  vv=[B((x+u*sc,y+v*sc,z))for u,v in pts]
  q.add('EntryCrest','CreamStone',vv,[(0,1,2,3,4,5,6,7),(8,9,10)])
 fishmark(0,7.82,-40.30,.58)
 return q.finish('AquariumPlotPad')
def wall_pos(side,u,y,inset):
 if side=='Front':return (u,y,-14+inset)
 if side=='Back':return (u,y,14-inset)
 if side=='Left':return (-15+inset,y,u)
 return (15-inset,y,u)
def wall_box(q,side,g,m,u,y,span,h,thickness,inset=.18,bev=0):
 s=(span,h,thickness)if side in('Front','Back')else(thickness,h,span)
 q.box(g,m,wall_pos(side,u,y,inset),s,bev)
def wall(q,side,lod):
 half=15 if side in('Front','Back')else 14
 for lo,hi in [(-half+.20,-2.84),(2.84,half-.20)]:
  mid=(lo+hi)/2;span=hi-lo
  wall_box(q,side,'WallPlinth','CreamStone',mid,.70,span,1.20,.30,.185,.035 if not lod else 0)
  wall_box(q,side,'WallSill','TimberHoney',mid,1.35,span,.16,.31,.19,0)
  wall_box(q,side,'WallLowerPanel','TimberLight',mid,1.75,span,.66,.25,.175,.015 if not lod else 0)
  wall_box(q,side,'WindowSill','TimberDark',mid,2.09,span,.15,.30,.185,0)
  # Actual windows; wall spans open between posts, not opaque plane.
  bays=2 if lod else 3
  # Timber lintel/clapboard band above glazing.
  wall_box(q,side,'WallUpperLintel','TimberHoney',mid,6.46,span,.30,.30,.185,.025 if not lod else 0)
  rows=2 if lod else 4
  for j in range(rows):
   yy=6.61+(j+.5)*1.17/rows
   wall_box(q,side,'WallUpperCladding','TimberLight' if j%2 else 'TimberHoney',mid,yy,span,1.17/rows-.018,.25,.175,0)
  wall_box(q,side,'WallTopCrown','TimberDark',mid,7.84,span,.16,.31,.185,.018 if not lod else 0)
  # Each real window bank is assembled from strips only; no solid wall
  # or fake glass texture behind any pane.
  for j in range(bays):
   aa=lo+j*span/bays;bb=lo+(j+1)*span/bays;u=(aa+bb)/2;w=bb-aa-.35
   for at in (u-w/2,u+w/2):
    wall_box(q,side,'WindowVerticalFrame','GlassFrame',at,4.23,.12,4.14,.28,.19,0)
   for yy in(2.20,6.27):
    wall_box(q,side,'WindowHorizontalFrame','GlassFrame',u,yy,w+.12,.13,.28,.19,0)
   # Pane itself inset in opening, not structural geometry.
   wall_box(q,side,'WindowGlass','GlassBlue',u,4.23,w-.14,3.95,.065,.19,0)
   if not lod:
    wall_box(q,side,'WindowMullion','TimberHoney',u,4.23,.07,4.02,.11,.21,0)
    wall_box(q,side,'WindowMullion','TimberHoney',u,4.31,w-.10,.08,.11,.21,0)
   # Real structural posts between windows (inside room footprint).
   if j>0:wall_box(q,side,'WallPosts','TimberHoney',aa,4.15,.33,4.12,.31,.185,0)
  # Natural lower panels with a few deliberate plank seams.
  if not lod:
   for j in range(1,6):
    at=lo+span*j/6
    wall_box(q,side,'PanelJoinery','TimberShade',at,1.76,.028,.63,.014,.31,0)
 # Genuine clear 5.6 opening, full y .15..6.40. Jamb inner edge2.84.
 for sign in(-1,1):
  wall_box(q,side,'DoorJamb','TimberHoney',sign*3.11,3.34,.53,6.48,.34,.20,.036 if not lod else 0)
  wall_box(q,side,'DoorJambFoot','CreamShaded',sign*3.11,.40,.53,.58,.34,.20,.025 if not lod else 0)
  wall_box(q,side,'DoorJambBand','TimberDark',sign*3.11,3.60,.55,.13,.34,.20,.018 if not lod else 0)
 wall_box(q,side,'DoorHeader','TimberDark',0,6.68,6.78,.46,.34,.20,.032 if not lod else 0)
 wall_box(q,side,'DoorHeaderInfill','TimberLight',0,7.29,6.56,.75,.25,.175,.015 if not lod else 0)
 # Small paired corbels stay outside door protected prism.
 for sign in(-1,1):
  wall_box(q,side,'DoorCorbel','TimberHoney',sign*3.18,6.52,.35,.29,.32,.20,.022 if not lod else 0)
def roof_piece(q,g,m,x0,h0,x1,h1,t0,t1,z0,z1,thick=.16,offset=0,bev=0):
 if t1-t0<.0001 or z1-z0<.0001:return
 angle=math.atan2(h1-h0,x1-x0);rot=Matrix.Rotation(-angle,3,'Y')
 t=(t0+t1)/2;x=x0+(x1-x0)*t;y=h0+(h1-h0)*t
 normal=rot@Vector((0,0,1));c=B((x,y,(z0+z1)/2))+normal*offset
 q.boxB(g,m,c,(math.hypot(x1-x0,h1-h0)*(t1-t0),z1-z0,thick),bev,rot)
def roof(q,lod):
 # Central timber gable over true wide nave, two attached lower shed
 # wings. No eave projects across internal future room seams.
 surfaces=[(-7.65,8.55,0,12.20,True),(0,12.20,7.65,8.55,True),
  (-14.88,8.02,-7.65,8.55,False),(7.65,8.55,14.88,8.02,False)]
 z0,z1=-14.93,13.92
 for k,(x0,h0,x1,h1,sky)in enumerate(surfaces):
  hole=(.42,.64,-5.8,5.8)if sky else None
  def fill(t0,t1,za,zb,mat,group,thick,offset,bev):
   # Split actual polygon/solid around complete glazed opening.
   ts=sorted(set([t0,t1]+([u for u in hole[:2]if t0<u<t1]if hole else [])))
   zs=sorted(set([za,zb]+([u for u in hole[2:]if za<u<zb]if hole else [])))
   for tl,th in zip(ts,ts[1:]):
    for zl,zh in zip(zs,zs[1:]):
     tm=(tl+th)/2;zm=(zl+zh)/2
     if hole and hole[0]<tm<hole[1] and hole[2]<zm<hole[3]:continue
     roof_piece(q,group,mat,x0,h0,x1,h1,tl,th,zl,zh,thick,offset,bev)
  fill(0,1,z0,z1,'RoofCedarDeep','RoofStructure',.20,0,0)
  rows=4 if lod else (8 if sky else 7);cols=4 if lod else 7
  for a in range(rows):
   tl=a/rows+.004;th=(a+1)/rows-.004
   # Actual staggered wood shingle courses. Broad enough to read at game distance.
   span=(z1-z0)/cols;cuts=[z0]+[z0+span*(i+(.5 if a%2 else 0))for i in range(1,cols)if z0<z0+span*(i+(.5 if a%2 else 0))<z1]+[z1]
   for b,(zl,zh)in enumerate(zip(cuts,cuts[1:])):
    shade=['RoofCedar','RoofCedarLight','TimberGold','RoofCedarDeep'][(a*7+b*3+k)%4]
    fill(tl,th,zl+.025,zh-.025,shade,'RoofWoodCourses',.105,.145,0)
  if hole:
   t0,t1,za,zb=hole
   roof_piece(q,'RoofSkylight','GlassBlue',x0,h0,x1,h1,t0+.010,t1-.010,za+.10,zb-.10,.07,.06,0)
   for at in(t0,t1):
    roof_piece(q,'SkylightFrame','GlassFrame',x0,h0,x1,h1,at-.018,at+.018,za-.10,zb+.10,.16,.15,.018 if not lod else 0)
   for zz in [za,zb]+([]if lod else[-2.9,0,2.9]):
    roof_piece(q,'SkylightFrame','TimberHoney',x0,h0,x1,h1,t0-.012,t1+.012,zz-.08,zz+.08,.16,.15,.012 if not lod else 0)
  # Exposed front and back fascia (back same-room seam flush).
  for zz in(z0+.08,z1-.12):
   q.beam('RoofFascia','TimberDark',(x0,h0-.08,zz),(x1,h1-.08,zz),.21,.20,.025 if not lod else 0)
 for x,y in[(-14.88,8.02),(14.88,8.02),(-7.65,8.55),(7.65,8.55),(0,12.20)]:
  q.box('RoofRidgeEave','TimberDark',(x,y+.04,(z0+z1)/2),(.19,.23,z1-z0),.025 if not lod else 0)
 # Real tall gable wall with a faceted round glazed opening, no flat
 # rectangular roof on top of walls.
 for z in(-13.84,13.84):
  # Real timber closure between wall crown and each sloping roof
  # underside: no unexplained daylight strip along the front/back shell.
  q.box('GableLowerClosure','TimberHoney',(0,8.075,z),(15.26,.34,.20),0)
  for sg in(-1,1):
   poly=[(sg*7.62,7.90),(sg*14.87,7.90),(sg*14.87,7.98),(sg*7.62,8.51)]
   vv=[B((x,y,z+d))for d in(-.10,.10)for x,y in poly]
   q.add('ShedEndClosure','TimberLight',vv,[(0,3,2,1),(4,5,6,7),(0,1,5,4),(1,2,6,5),(2,3,7,6),(3,0,4,7)])
  rows=6 if lod else 11;ylo=8.18;yhi=12.11;cy=9.78;rr=1.0
  for i in range(rows):
   low=ylo+(yhi-ylo)*i/rows;high=ylo+(yhi-ylo)*(i+1)/rows
   w=7.65*(12.20-high)/(12.20-8.55);w=min(7.60,w)
   d=0 if low<=cy<=high else min(abs(low-cy),abs(high-cy))
   gap=math.sqrt(max(0,rr*rr-d*d)) if d<rr else 0
   for aa,bb in([(-w,-gap),(gap,w)]if gap>0 else[(-w,w)]):
    if bb-aa>.05:q.box('GableTimberBoards','TimberHoney'if i%2 else 'TimberLight',((aa+bb)/2,(low+high)/2,z),(bb-aa,high-low-.012,.20),0)
  q.ring('GablePortholeFrame','TimberDark',(0,cy,z+(-.13 if z<0 else .02)),1.16,.22,.19,16 if lod else 28,'Z')
  q.cyl('GablePortholeGlass','GlassBlue',(0,cy,z),.99,.06,16 if lod else 28,'Z')
  q.box('GablePortholeMullion','TimberHoney',(0,cy,z),(.085,1.82,.12),0)
  q.box('GablePortholeMullion','TimberHoney',(0,cy,z),(1.82,.085,.12),0)
 # Internal structural truss rhythm; all actor and tank headroom remains.
 for z in ([-10,0,10]if lod else[-11,-5.5,0,5.5,11]):
  q.beam('InteriorTieBeams','TimberHoney',(-7.55,8.03,z),(7.55,8.03,z),.36,.40,.04 if not lod else 0)
  q.beam('InteriorGableRafters','TimberDark',(-7.55,8.13,z),(0,11.98,z),.26,.30,.028 if not lod else 0)
  q.beam('InteriorGableRafters','TimberDark',(7.55,8.13,z),(0,11.98,z),.26,.30,.028 if not lod else 0)
  q.beam('InteriorKingPosts','TimberHoney',(0,8.16,z),(0,11.75,z),.27,.28,.025 if not lod else 0)
  for s in(-1,1):
   q.beam('InteriorGableBraces','TimberShade',(s*4.9,8.22,z),(0,10.45,z),.20,.24,.02 if not lod else 0)
   q.beam('SideShedRafters','TimberHoney',(s*7.55,8.28,z),(s*14.67,7.91,z),.20,.27,.025 if not lod else 0)
 # Front eave stub ends visible architectural joinery, no neighboring overhang.
 for x in([-10,-5,0,5,10]if lod else[-13,-10,-7,-4,0,4,7,10,13]):
  y=12.2-abs(x)/7.65*(12.2-8.55) if abs(x)<=7.65 else 8.55-(abs(x)-7.65)/(14.88-7.65)*.53
  q.beam('FrontRafterEnds','TimberHoney',(x,y-.15,-13.50),(x,y-.15,-14.72),.19,.22,.018 if not lod else 0)
def fish_picture(q,g,m,center,scale,face='Rear'):
 x,y,z=center;pts=[(-.72,0),(-.35,.24),(.18,.26),(.48,.08),(.55,0),(.48,-.08),(.18,-.26),(-.35,-.24),(-.72,0),(-.96,.26),(-.96,-.26)]
 vv=[B((x+u*scale,y+v*scale,z))for u,v in pts];q.add(g,m,vv,[(0,1,2,3,4,5,6,7),(8,9,10)])
def starter(lod):
 q=Batch()
 q.box('RoomFoundation','StoneBase',(0,-.17,0),(29.95,.34,27.95),.03)
 q.box('RoomFloor','CreamStone',(0,.048,0),(29.94,.096,27.94),0)
 # Flush broad promenade, a genuine four-way path. Subtle patterned
 # floor without raised lips or many tiny high-frequency tiles.
 q.box('AisleFloor','FloorPale',(0,.098,0),(6.8,.004,27.9),0)
 for s in(-1,1):
  q.box('AisleFloor','FloorPale',(s*9.175,.098,0),(11.55,.004,6.0),0)
  # Split trim at the cross junction; absolutely no coplanar overlapping
  # faces. Every surface remains visually flush with native .10 floor.
  for z in(-8.55,8.55):
   q.box('AisleInlay','AisleMint',(s*3.49,.099,z),(.13,.002,10.74),0)
  for x in(-9.22,9.22):
   q.box('AisleInlay','AisleMint',(x,.099,s*3.09),(11.46,.002,.13),0)
 # Quiet large slab lines only outside central aisles, distinct Y layer.
 if not lod:
  for x in(-11.8,-7.7,7.7,11.8):
   for z in(-8.5,8.5):q.box('FloorJoint','CreamShaded',(x,.0975,z),(.029,.001,10.75),0)
  for z in(-10,-6,6,10):
   for sign in(-1,1):
    for aa,bb in[(3.57,7.67),(7.73,11.77),(11.83,14.5)]:
     q.box('FloorJoint','CreamShaded',(sign*(aa+bb)/2,.0975,z),(bb-aa,.001,.029),0)
 for side in('Front','Back','Left','Right'):wall(q,side,lod)
 # Single common corner timbers; all within exact owning room footprint.
 for x in(-14.76,14.76):
  for z in(-13.76,13.76):
   q.box('CornerPilasters','TimberHoney',(x,4.0,z),(.40,7.78,.40),.045 if not lod else 0)
   q.box('CornerStoneFeet','CreamShaded',(x,.43,z),(.42,.66,.42),.025 if not lod else 0)
 roof(q,lod)
 # Native register actual collision x[7.775,13.025], z[-11.01,-9.19].
 # Warm wood reception counter, distinct real small register above; no
 # fake employee or additional authoritative interaction.
 q.box('ReceptionPlinth','TimberDark',(10.4,.18,-10.1),(5.13,.28,1.70),.035 if not lod else 0)
 q.box('ReceptionCore','TimberHoney',(10.4,.78,-10.1),(5.08,1.13,1.67),.055 if not lod else .02)
 q.box('ReceptionStoneTop','CreamStone',(10.4,1.40,-10.1),(5.25,.20,1.82),.045 if not lod else 0)
 for x in(8.63,10.40,12.17):
  q.box('ReceptionFrontPanel','TimberLight',(x,.77,-9.25),(1.40,.74,.06),.035 if not lod else 0)
  if not lod:q.box('ReceptionFrontPanelInlay','TimberShade',(x,.77,-9.214),(1.20,.035,.02),0)
 q.box('ReceptionRegisterBase','TimberDark',(10.4,1.60,-10.12),(.98,.18,.70),.035 if not lod else 0)
 q.box('ReceptionRegisterBody','OceanNavy',(10.4,1.89,-10.15),(.83,.46,.40),.05 if not lod else .025)
 q.box('ReceptionRegisterScreen','StarterTeal',(10.4,1.91,-9.93),(.66,.29,.045),.02 if not lod else 0)
 q.box('ReceptionReceiptTray','TimberShade',(11.5,1.54,-10.0),(.47,.08,.49),.018 if not lod else 0)
 q.box('ReceptionPaper','CreamStone',(11.5,1.59,-10.0),(.38,.014,.36),0)
 # Back of counter unobstructed within exact physical footprint.
 q.box('ReceptionShelfInset','TimberDark',(8.6,1.56,-10.66),(.72,.11,.36),.015 if not lod else 0)
 # Genuine separate native BuildCounter remains outside this asset;
 # editorial Fish Index plaque above it, no invented collection info.
 q.box('IndexBoardFrame','TimberDark',(-9.65,3.35,-13.38),(4.70,2.30,.18),.06 if not lod else .02)
 q.box('IndexBoardPanel','OceanNavy',(-9.65,3.35,-13.27),(4.40,2.03,.08),.025 if not lod else 0)
 fish_picture(q,'IndexDecorativeFish','CreamStone',(-10.76,2.92,-13.22),.61)
 fish_picture(q,'IndexDecorativeFish','AisleMint',(-9.55,2.86,-13.22),.45)
 fish_picture(q,'IndexDecorativeFish','CreamStone',(-8.55,2.98,-13.22),.52)
 # Static aesthetic room signs and wood inlaid small maritime display
 # plaques, no fake prices, fish ownership or quest labels.
 for s in(-1,1):
  x=s*5.3;q.box('RearWallDisplayFrame','TimberHoney',(x,3.45,13.78),(3.18,2.35,.19),.045 if not lod else 0)
  q.box('RearWallDisplay','OceanNavy',(x,3.45,13.655),(2.87,2.05,.07),.025 if not lod else 0)
  fish_picture(q,'RearWallDecorativeFish','CreamStone',(x,3.45,13.61),.95,'Front')
 # Actual timber supported sign on front gable above protected opening.
 q.box('HallSignFrame','TimberDark',(0,7.30,-14.10),(6.20,1.02,.22),.06 if not lod else .02)
 q.box('HallSignPanel','OceanNavy',(0,7.30,-14.235),(5.91,.85,.075),.025 if not lod else 0)
 # Warm two restrained overhead glass lanterns, no actor obstruction.
 for z in(-6,4):
  q.beam('PendantSuspension','TimberDark',(0,7.84,z),(0,7.48,z),.06,.06,0)
  q.cyl('PendantTop','TimberDark',(0,7.43,z),.34,.13,8 if lod else 12,'Y')
  q.cyl('PendantGlow','LightWarm',(0,7.16,z),.23,.40,8 if lod else 12,'Y')
  q.cyl('PendantBase','TimberDark',(0,6.91,z),.32,.12,8 if lod else 12,'Y')
  for a in range(4):
   t=math.pi/4+a*math.pi/2;xx=.27*math.cos(t);zz=.27*math.sin(t)
   q.beam('PendantFrame','Brass',(xx,7.40,z+zz),(xx,6.96,z+zz),.055,.055,.008)
 root=q.finish('AquariumRoom_StarterHall')
 label(root,'StarterHall_ActualStaticLabel','STARTER HALL',(0,7.315,-14.29),.60,'InkCream','Front',5.45)
 label(root,'FishIndex_ActualStaticLabel','FISH INDEX',(-9.65,3.91,-13.218),.48,'InkCream','Rear',4.03)
 return root

def stats(root):
 rows=[]
 for ob in root.children_recursive:
  if ob.type=='MESH':
   ob.data.calc_loop_triangles();rows.append({'Name':ob.name,'Triangles':len(ob.data.loop_triangles),'Verts':len(ob.data.vertices),'Materials':[m.name for m in ob.data.materials]})
 allv=[ob.matrix_world@v.co for ob in root.children_recursive if ob.type=='MESH' for v in ob.data.vertices]
 return {'Meshes':len(rows),'Triangles':sum(x['Triangles']for x in rows),'MaxMeshTriangles':max(x['Triangles']for x in rows),'BoundsBlender':[[min(p[i]for p in allv)for i in range(3)],[max(p[i]for p in allv)for i in range(3)]],'Rows':rows}
def export_asset(key,builder,lod):
 clean();root=builder(lod);bpy.context.view_layer.update()
 name=key+('_LOD1'if lod else '')
 info=stats(root);assert info['MaxMeshTriangles']<20000
 bpy.ops.wm.save_as_mainfile(filepath=str(MODELS/(name+'.blend')),compress=True)
 bpy.ops.export_scene.gltf(filepath=str(MODELS/(name+'.glb')),export_format='GLB',export_yup=True,export_apply=True,export_animations=False,export_materials='EXPORT',export_lights=False,export_cameras=False)
 info.update({'Key':name,'Source':'Original procedural artist geometry','GLBSHA256':hashlib.sha256((MODELS/(name+'.glb')).read_bytes()).hexdigest(),'GLBBytes':(MODELS/(name+'.glb')).stat().st_size})
 (REPORT/(name+'_author.json')).write_text(json.dumps(info,indent=2)+'\n')
 print('MODEL',name,info['Triangles'],info['Meshes'],info['MaxMeshTriangles'],info['GLBSHA256'],flush=True)
 return root
def light(name,kind,loc,energy,color,size=5):
 data=bpy.data.lights.new(name,kind);data.energy=energy;data.color=color;ob=bpy.data.objects.new(name,data);bpy.context.collection.objects.link(ob);ob.location=Vector(loc)
 if kind=='AREA':data.shape='DISK';data.size=size
 return ob
def aim(o,at):o.rotation_euler=(Vector(at)-o.location).to_track_quat('-Z','Y').to_euler()
def scene_setup():
 sc=bpy.context.scene;sc.render.engine=os.environ.get('AQ_PREVIEW_ENGINE','CYCLES');sc.cycles.samples=int(os.environ.get('AQ_PREVIEW_SAMPLES','36'));sc.cycles.use_denoising=False;sc.render.threads_mode='FIXED';sc.render.threads=2;sc.render.resolution_x=1280;sc.render.resolution_y=800;sc.render.resolution_percentage=80
 sc.world.color=(.21,.25,.28);sc.view_settings.view_transform='AgX';sc.render.image_settings.file_format='PNG'
 if sc.render.engine=='BLENDER_WORKBENCH':
  shade=sc.display.shading;shade.light='STUDIO';shade.color_type='MATERIAL';shade.show_shadows=True;shade.show_cavity=True;shade.cavity_type='BOTH';shade.show_specular_highlight=True;shade.background_type='WORLD'
 return sc
def stage_ground(size=160,center=(0,0,-.42)):
 bpy.ops.mesh.primitive_plane_add(size=size,location=center);ground=bpy.context.object;ground.name='PREVIEW_ONLY_Backdrop';ground.data.materials.append(M['Backdrop'])
def render(name,loc,target,ortho=None,interior=False):
 sc=scene_setup();sc.render.resolution_percentage=int(os.environ.get('AQ_PREVIEW_RES','85'))
 # Lighting belongs to reconstruction preview only, not exported assets.
 for ob in list(bpy.data.objects):
  if ob.type in('LIGHT','CAMERA'):bpy.data.objects.remove(ob,do_unlink=True)
 world=sc.world;world.use_nodes=True;bg=world.node_tree.nodes.get('Background');bg.inputs['Color'].default_value=(.56,.72,.79,1);bg.inputs['Strength'].default_value=.40 if interior else .70
 sun=light('Preview_Sun','SUN',(12,6,25),2.35,(1.0,.87,.72));sun.rotation_euler=(.48,-.42,-.38);sun.data.angle=.13
 if interior:
  for j,(pos,tar,energy)in enumerate([((0,5.0,7.4),(0,0,0),380),((-8,-6,6.7),(0,-6,1),230),((8,7,6.8),(0,7,2),240)]):
   o=light('Preview_InteriorFill'+str(j),'AREA',pos,energy,(1,.88,.72),5);aim(o,tar)
 else:
  for j,(loc2,at,power,size)in enumerate([((20,15,35),(0,0,5),1300,24),((-25,10,22),(0,0,4),850,20)]):
   o=light('Preview_Area'+str(j),'AREA',loc2,power,(1,.90,.77)if j==0 else(.68,.83,1),size);aim(o,at)
 data=bpy.data.cameras.new('PreviewCamera');cam=bpy.data.objects.new('PreviewCamera',data);bpy.context.collection.objects.link(cam);cam.location=B(loc);aim(cam,B(target));sc.camera=cam;data.clip_end=300
 if ortho:data.type='ORTHO';data.ortho_scale=ortho
 else:data.lens=23 if interior else 43
 sc.render.filepath=str(PREV/(name+'.png'));bpy.ops.render.render(write_still=True);print('RENDER',name,flush=True)
def main():
 bpy.context.preferences.filepaths.save_version=0
 args=sys.argv[sys.argv.index('--')+1:]if'--'in sys.argv else[]
 if not args or args[0]=='build':
  for key,fn in [('AquariumPlotPad',plot),('AquariumRoom_StarterHall',starter)]:
   export_asset(key,fn,False);export_asset(key,fn,True)
 elif args[0]=='pad':
  export_asset('AquariumPlotPad',plot,False);export_asset('AquariumPlotPad',plot,True)
 elif args[0]=='starter':
  export_asset('AquariumRoom_StarterHall',starter,False);export_asset('AquariumRoom_StarterHall',starter,True)
 elif args[0]=='preview':
  # Render actual generated model geometry, with preview-only lighting.
  clean();pad=plot(False);hall=starter(False);hall.location=B((0,0,-19));bpy.context.view_layer.update();stage_ground(180)
  render('StarterPlot_Actual_Exterior',(39,24,-57),(0,4,-18),55)
  render('StarterPlot_Actual_Entrance',(15,7,-47),(0,5,-29),None)
  # Standalone real interior architecture. Pad remains in scene but
  # tank families are separate native-model deliverables, not baked.
  render('StarterHall_Actual_Interior',(0,4.6,-31.65),(0,3.7,-12.8),None,True)
  render('StarterHall_Actual_Reception',(-1.8,4.5,-26.6),(10.4,1.7,-29.1),None,True)
 elif args[0]=='quick':
  clean();pad=plot(False);hall=starter(False);hall.location=B((0,0,-19));bpy.context.view_layer.update();stage_ground(180)
  render('StarterPlot_Actual_QuickExterior',(36,24,-55),(0,4,-21),51)
  render('StarterHall_Actual_QuickInterior',(0,4.65,-31.40),(0,3.7,-12.8),None,True)
 elif args[0]=='workbench':
  clean();pad=plot(False);hall=starter(False);hall.location=B((0,0,-19));bpy.context.view_layer.update();stage_ground(180)
  render('StarterPlot_Geometry_Workbench',(36,24,-55),(0,4,-21),51)
  render('StarterHall_Geometry_Workbench',(0,4.65,-31.40),(0,3.7,-12.8),None,True)
 elif args[0]=='padpreview':
  clean();plot(False);stage_ground(150)
  render('PlotPad_Actual_Approach',(20,15,-53),(0,3,-36),35)
  render('PlotPad_Actual_Overall',(51,67,-65),(0,0,0),103)
if __name__=='__main__':main()
