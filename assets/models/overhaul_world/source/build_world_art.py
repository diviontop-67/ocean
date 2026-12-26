"""Procedural v1.2 Stormglass Dock artwork. Blender 4.3, no external dependencies/art.
Coordinates: Blender XY ground, +Z up; local front +Y (glTF/Roblox -Z).
Run from any directory: blender -b --threads 2 --python build_world_art.py -- [asset|all|renders].
"""
import bpy, math, random, json, pathlib, sys, struct
from mathutils import Vector
from collections import defaultdict
OUT=pathlib.Path(__file__).resolve().parent.parent
PRE=OUT/'previews'; PRE.mkdir(exist_ok=True)
PAL={
 'Pearl':('#F3F8E6',.51,0), 'Cream':('#FFE9BA',.64,0), 'Sand':('#E0B876',.85,0), 'SandLight':('#F9D995',.92,0),
 'Navy':('#113B53',.63,.03), 'DeepTeal':('#07586B',.58,.05), 'Teal':('#119AA5',.45,.05), 'Aqua':('#48D5D2',.48,0),
 'Mint':('#A9EAC8',.61,0), 'Moss':('#497E5C',.78,0), 'Grass':('#82BE78',.82,0), 'GrassDark':('#599A63',.82,0),
 'Coral':('#F28158',.64,0), 'Golden':('#F9C553',.52,0), 'Violet':('#736AB3',.62,0), 'Blue':('#3978B4',.51,0),
 'Rock':('#788E82',.85,0), 'RockDark':('#4E716B',.88,0), 'Stone':('#BCD2C6',.84,0), 'Timber':('#B9885D',.75,0),
 'WarmLight':('#FFD071',.38,0), 'CyanLight':('#6CF5E1',.33,0), 'Glass':('#A1E8E6',.19,0), 'Water':('#82DDD8',.33,0),
 'PinkCoral':('#F5A1A6',.70,0), 'PurpleCoral':('#A697DE',.75,0), 'Reed':('#65984C',.85,0), 'White':('#FFFFFF',.50,0),
 'WarmOak':('#AF8970',.74,0), 'Limestone':('#E6E1CF',.78,0), 'Slate':('#526F78',.73,0), 'MarineMetal':('#295261',.46,.22), 'Bronze':('#B5A27A',.48,.31), 'WaterBackHigh':('#8BD8D7',.55,0), 'WaterBackMid':('#4EA7B5',.64,0), 'WaterBackLow':('#397485',.72,0), 'DeepBackHigh':('#567C9C',.65,0), 'DeepBackLow':('#2D4E71',.74,0), 'FXWaterDark':('#1269A4',.42,0), 'FXWaterBody':('#39B5D7',.39,0), 'FXWaterHighlight':('#DDFBFA',.28,0), 'Black':('#142D3D',.67,0), 'BrineBlue':('#5BBAE7',.48,0), 'Lilac':('#C6CDF4',.65,0)}
M={}; CHILDREN=[]; ASSETS={}; LOD_MODE=False

def color(h):
 a=[int(h[i:i+2],16)/255 for i in (1,3,5)]
 return tuple(x/12.92 if x<=.04045 else ((x+.055)/1.055)**2.4 for x in a)

def palette():
 global M
 M={}
 for k,(h,rough,metal) in PAL.items():
  m=bpy.data.materials.get('TT_'+k) or bpy.data.materials.new('TT_'+k); m.use_nodes=True
  p=m.node_tree.nodes.get('Principled BSDF'); c=color(h); p.inputs['Base Color'].default_value=(*c,1); p.inputs['Roughness'].default_value=rough; p.inputs['Metallic'].default_value=metal
  if k in ('WarmLight','CyanLight'):
   p.inputs['Emission Color'].default_value=(*c,1); p.inputs['Emission Strength'].default_value=0.55
  if k in ('Glass','Water'):
   alpha=.13 if k=='Glass' else .24; p.inputs['Alpha'].default_value=alpha; p.inputs['IOR'].default_value=1.33
   try: m.surface_render_method='DITHERED'
   except Exception: pass
  else: alpha=1
  m.diffuse_color=(*c,alpha); M[k]=m

def reset():
 bpy.ops.object.select_all(action='SELECT'); bpy.ops.object.delete(use_global=False)
 for im in list(bpy.data.images):
  if im.users==0 and im.name not in ('Render Result',): bpy.data.images.remove(im)
 palette()

def finish(obj,name,mat,bevel=0,smooth=False,group=None):
 obj.name=name; obj.data.materials.append(M[mat]); obj['TT_Group']=group or mat
 if bevel:
  b=obj.modifiers.new('Soft toy edges','BEVEL'); b.width=bevel; b.segments=1 if LOD_MODE else 2; b.limit_method='ANGLE'
  bpy.context.view_layer.objects.active=obj
  bpy.ops.object.modifier_apply(modifier=b.name)
 if smooth:
  for f in obj.data.polygons: f.use_smooth=True
  try:
   w=obj.modifiers.new('Weighted normals','WEIGHTED_NORMAL'); w.keep_sharp=True
   bpy.context.view_layer.objects.active=obj; bpy.ops.object.modifier_apply(modifier=w.name)
  except Exception: pass
 return obj

def cube(name,loc,dim,mat,bev=.08,rotation=None,group=None):
 bpy.ops.mesh.primitive_cube_add(size=1,location=loc); o=bpy.context.object; o.dimensions=dim
 bpy.ops.object.transform_apply(location=False,rotation=False,scale=True)
 if rotation is not None:o.rotation_euler=rotation
 return finish(o,name,mat,min(bev,min(dim)*.27),True,group)

def rounded_block(name,loc,dim,r,mat,corner_steps=5,group=None):
    # True large-radius horizontal corners with gently chamfered vertical lip;
    # much better silhouette than radius limited by a thin slab's height.
    w,d,h=dim;r=min(r,w*.47,d*.47);bz=min(h*.19,.18);n=(2 if LOD_MODE else corner_steps)+1
    x,y,z=loc;verts=[]
    for inset,zz in ((bz,z-h*.5),(0,z-h*.5+bz),(0,z+h*.5-bz),(bz,z+h*.5)):
        rw,rd,rr=w*.5-inset,d*.5-inset,max(.04,r-inset)
        for cx,cy,a0 in ((rw-rr,rd-rr,0),(-rw+rr,rd-rr,90),(-rw+rr,-rd+rr,180),(rw-rr,-rd+rr,270)):
            for j in range(n):
                a=math.radians(a0+90*j/(n-1));verts.append((x+cx+rr*math.cos(a),y+cy+rr*math.sin(a),zz))
    N=4*n;faces=[]
    for j in range(3):
        for k in range(N):faces.append((j*N+k,j*N+(k+1)%N,(j+1)*N+(k+1)%N,(j+1)*N+k))
    faces.append(tuple(range(N-1,-1,-1)));faces.append(tuple(range(3*N,4*N)))
    return mesh(name,verts,faces,mat,group,True)

def cyl(name,loc,r,depth,mat,vertices=16,rotation=None,bev=.08,group=None):
 bpy.ops.mesh.primitive_cylinder_add(vertices=min(vertices,8) if LOD_MODE else vertices,radius=r,depth=depth,location=loc); o=bpy.context.object
 if rotation is not None:o.rotation_euler=rotation
 return finish(o,name,mat,min(bev,r*.22,depth*.22),True,group)

def ball(name,loc,sc,mat,sub=2,smooth=False,group=None):
 bpy.ops.mesh.primitive_ico_sphere_add(subdivisions=min(sub,1) if LOD_MODE else sub,radius=1,location=loc); o=bpy.context.object; o.scale=sc
 bpy.ops.object.transform_apply(location=False,rotation=False,scale=True); return finish(o,name,mat,0,smooth,group)

def rod(name,a,b,r,mat,n=10,group=None):
 a=Vector(a); b=Vector(b); d=b-a
 if d.length<1e-4:return None
 o=cyl(name,(a+b)/2,r,d.length,mat,n,bev=r*.15,group=group);o.rotation_euler=d.to_track_quat('Z','Y').to_euler();return o

def mesh(name,vs,fs,mat,group=None,smooth=False):
 me=bpy.data.meshes.new(name+'Mesh'); me.from_pydata(vs,[],fs);me.validate(verbose=False,clean_customdata=False);me.update();o=bpy.data.objects.new(name,me);bpy.context.collection.objects.link(o)
 return finish(o,name,mat,0,smooth,group)

def text3(name,words,loc,size,mat,rot=(math.pi/2,0,math.pi),group=None,extrude=.024):
 if LOD_MODE:return None
 bpy.ops.object.text_add(location=loc,rotation=rot);o=bpy.context.object;o.data.body=words;o.data.align_x='CENTER';o.data.align_y='CENTER';o.data.size=size;o.data.extrude=extrude;o.data.bevel_depth=.012;o.data.resolution_u=4
 o.name=name;bpy.ops.object.convert(target='MESH');return finish(bpy.context.object,name,mat,0,False,group)

def marker(name,pos,attrs=None):
 o=bpy.data.objects.new(name,None);bpy.context.collection.objects.link(o);o.location=pos;o.empty_display_type='PLAIN_AXES';o.empty_display_size=.65
 if attrs:
  for k,v in attrs.items():o[k]=v
 return o

def arch_u(name,x,y,w,h,t,depth,mat,base=0):
 # Shape is a chamfered rectangular portal, open below; centerline along local X.
 left=x-w/2; right=x+w/2; lower=base; shoulder=base+h-.6
 points=[(left,y,lower),(left,y,shoulder),(left+.6,y,base+h),(right-.6,y,base+h),(right,y,shoulder),(right,y,lower)]
 for i,(a,b) in enumerate(zip(points,points[1:])): rod(name+str(i),a,b,t/2,mat,8)

def pill_sign(name,label,x,y,z,w,h,accent='Teal'):
 cube(name+'Backing',(x,y,z),(w,.32,h),'Navy',.17)
 cube(name+'Face',(x,y+.22,z),(w-.18,.11,h-.12),accent,.12)
 # Text normal +Y; preserve left-to-right from front view.
 text3(name+'Label',label,(x,y+.30,z),h*.50,'Pearl',rot=(math.pi/2,0,math.pi),extrude=.012)

def panel(name,x,y,z,w,h,accent='Teal'):
 cube(name,(x,y,z),(w,.26,h),'Pearl',.12)
 cube(name+'Cap',(x,y+.16,z+h*.38),(w-.16,.12,.32),accent,.05)

def plant(name,x,y,z,scale=1,kind='reed',group=None):
 rr=random.Random(sum(map(ord,name)))
 if kind=='coral':
  for j in range(5):
   angle=j*math.tau/5+.23; h=scale*rr.uniform(.65,1.20); dx=math.cos(angle);dy=math.sin(angle)
   a=(x,y,z);mid=(x+dx*h*.23,y+dy*h*.23,z+h*.55);tip=(x+dx*h*.55,y+dy*h*.55,z+h)
   rod(name+'BranchBase',a,mid,scale*.13,'Coral',10,group)
   rod(name+'BranchTip',mid,tip,scale*.09,'Coral',10,group)
   ball(name+'Joint',mid,(scale*.13,)*3,'Coral',2,True,group)
   ball(name+'RoundedTip',tip,(scale*.105,scale*.105,scale*.14),'PinkCoral',2,True,group)
   if j%2==0:
    a2=angle+.80;b2=(mid[0]+math.cos(a2)*h*.26,mid[1]+math.sin(a2)*h*.26,mid[2]+h*.26)
    rod(name+'ForkArm',mid,b2,scale*.065,'Coral',8,group)
    ball(name+'ForkTip',b2,(scale*.082,scale*.082,scale*.10),'PinkCoral',2,True,group)
  return
 if kind=='fan':
  # Curved scalloped fan plate with radial ribs and a visible branching silhouette.
  vs=[(x,y,z)];angles=[-1.10+j*2.20/12 for j in range(13)]
  for j,a in enumerate(angles):
   h=scale*(1.04+.095*math.sin(j*2.4));vs.append((x+math.sin(a)*h,y+.07*scale*math.sin(a*2),z+math.cos(a)*h))
  fs=[(0,i+1,i+2) for i in range(len(angles)-1)]
  mesh(name+'FanSail',vs,fs,'PurpleCoral',group)
  for j in (0,2,4,6,8,10,12):
   a=angles[j];tip=vs[j+1];mid=(x+math.sin(a)*scale*.55,y+.08*scale,z+math.cos(a)*scale*.56)
   rod(name+'FanRib',(x,y,z),mid,scale*.026,'PinkCoral',7,group);rod(name+'FanRib',mid,tip,scale*.019,'PinkCoral',7,group)
  return
 for j in range(5):
  a=j*math.tau/5 + rr.uniform(-.16,.16); h=scale*rr.uniform(.6,1.2); w=scale*rr.uniform(.11,.21)
  dx=math.cos(a);dy=math.sin(a);tx=-dy;ty=dx
  strips=[]
  for k,t in enumerate((0,.24,.51,.78,1.0)):
   center=(x+dx*h*.56*t*t,y+dy*h*.56*t*t,z+h*(t-.08*t*t));wid=w*math.sin(math.pi*t)**.72+.025*w
   strips.extend([(center[0]+tx*wid,center[1]+ty*wid,center[2]),(center[0]-tx*wid,center[1]-ty*wid,center[2]),(center[0],center[1],center[2]+wid*.28)])
  fs=[]
  for k in range(4):
   a0=k*3;a1=(k+1)*3;fs.extend([(a0,a1,a1+2,a0+2),(a0+2,a1+2,a1+1,a0+1),(a0+1,a1+1,a1,a0)])
  mesh(name+'Leaf',strips,fs,'Mint' if j%2==0 else 'Moss',group,True)

def aquarium_tank(name,w,d,h,habitat='fresh',showcase=False):
 # Bottom origin. All tank modules use opaque support + separate transparent front/back/sides.
 a='DeepTeal' if habitat=='fresh' else ('MarineMetal' if habitat=='salt' else 'Navy')
 base=1.2 if not showcase else 1.65; cap=.55; tank_h=h-base-cap; z=base+tank_h*.50
 rounded_block('Plinth',(0,0,base*.43),(w+.36,d+.32,base*.86),min(1.28,d*.19),'Navy')
 rounded_block('RecessedFoot',(0,0,.16),(w+.03,d+.02,.32),min(1.04,d*.19),'DeepTeal')
 rounded_block('LowerSkirt',(0,0,base*.70),(w+.52,d+.47,.28),min(1.35,d*.21),a)
 rounded_block('PearlBaseRim',(0,0,base*.86),(w+.12,d+.05,.10),min(1.18,d*.18),'Limestone')
 rounded_block('BaseBronzeInlay',(0,0,base*.92),(w+.21,d+.15,.075),min(1.18,d*.18),'Bronze')
 rounded_block('SandBed',(0,0,base+.10),(w-.65,d-.65,.20),min(1.05,d*.18),'SandLight')
 rounded_block('UpperLip',(0,0,h-cap*.45),(w+.48,d+.45,cap),min(1.35,d*.21),a)
 rounded_block('PearlLip',(0,0,h+.055),(w+.24,d+.22,.13),min(1.23,d*.18),'Limestone')
 rounded_block('CrownBronzeInlay',(0,0,h-cap*.82),(w+.36,d+.34,.065),min(1.28,d*.19),'Bronze')
 # Lower and upper visible light tubes, narrow posts provide tank boundaries.
 for yy in (-d/2,d/2):
  cube('LightStrip',(0,yy,z+tank_h*.46),(w-.45,.10,.11),'CyanLight',.035)
  for xx in (-w/2+.30,w/2-.30):
   cube('CornerColumn',(xx,yy*.965,z),(.55,.50,tank_h+.10),a,.20)
   if showcase:
    cube('CornerInnerLight',(xx,yy*.965+(.20 if yy>0 else -.20),z),(.16,.105,tank_h*.87),'CyanLight',.035)
 for side in (-1,1):
  cube('GlassSide',(side*w*.492,0,z),(.045,d-.28,tank_h-.14),'Glass',.006,group='GlassSides')
 cube('FrontGlass',(0,d*.492,z),(w-.28,.045,tank_h-.14),'Glass',.006,group='GlassFront')
 cube('BackGlass',(0,-d*.492,z),(w-.28,.045,tank_h-.14),'Glass',.006,group='GlassBack')
 cube('WaterSurface',(0,0,h-cap-.18),(w-.45,d-.45,.045),'Water',.006,group='WaterSurface')
 # A designed underwater backdrop keeps the silhouette legible, conveys a
 # clear water column rather than an empty glass box. Original broad bands
 # follow a soft asymmetric contour; no photographic texture.
 backs=('DeepBackHigh','WaterBackMid','DeepBackLow') if habitat=='deep' else ('WaterBackHigh','WaterBackMid','WaterBackLow')
 left=-w*.472;right=w*.472;yb=-d*.470;z0=base+.20;zh=h-cap-.18
 n=14
 rings=[]
 for level in (0,.30,.66,1):
  rings.append([(left+(right-left)*i/n,yb,z0+(zh-z0)*(level+(.018*math.sin(i*.72+level*3) if level not in (0,1) else 0))) for i in range(n+1)])
 for idx,material in enumerate((backs[2],backs[1],backs[0])):
  vv=rings[idx]+rings[idx+1];nn=n+1
  mesh('WaterBackdropBand',vv,[(i,i+1,nn+i+1,nn+i) for i in range(n)],material)

 # Back underwater blue panel is partial: keep view through windows, no double dense glass.
 # Small deterministic landscape: two islands + central clear swim space.
 rng=random.Random(613 if habitat=='fresh' else 618)
 for side in (-1,1):
  x=side*w*.32; yy=-d*.23;sz=min(w,d)*.11
  for k in range(4):
   ball('HabitatStone',(x+rng.uniform(-sz,sz),yy+rng.uniform(-sz*.6,sz*.7),base+.25),(sz*rng.uniform(.42,.88),sz*.58,sz*rng.uniform(.35,.8)),'Rock' if k%2 else 'Stone',1)
  plant('HabitatPlant'+str(side),x,yy,base+.2,scale=min(h,d)*.38,kind='reed' if habitat=='fresh' else 'coral')
  plant('HabitatPlantRear'+str(side),x*.68,yy-d*.14,base+.15,scale=min(h,d)*.31,kind='reed' if habitat=='fresh' else 'fan')
 # rear rock arch with root arch style; center left mostly open.
 rr=min(d*.18,w*.09);cx=-w*.16;cy=-d*.20
 rod('RockArchLeg',(cx-rr,cy,base+.17),(cx-rr,cy,base+.82),rr*.48,'Rock',7)
 rod('RockArchLeg',(cx+rr,cy,base+.17),(cx+rr,cy,base+.82),rr*.48,'Rock',7)
 rod('RockArchShoulder',(cx-rr,cy,base+.82),(cx,cy,base+1.32),rr*.43,'Stone',7)
 rod('RockArchShoulder',(cx+rr,cy,base+.82),(cx,cy,base+1.32),rr*.43,'Stone',7)
 # Front identity panel, clean not overdecorated.
 cube('NamePlaque',(0,d/2+.13,base*.53),(min(w*.53,5.8),.20,.52),'Pearl',.10)
 cyl('CapacityIndicator',(min(w*.31,2.8),d/2+.14,base*.53),.10,.09,'CyanLight',12,(math.pi/2,0,0),.02)
 # Exact marker metadata retained in asset manifest, but native runtime generates its own anchors.
 marker('TankFishBounds',(0,0,base+tank_h*.5),{'BoundsX':w-.9,'BoundsY':tank_h-.60,'BoundsZ':d-.8})
 marker('TankInteract',(0,d/2+2.0,1.0))
 if name=='Apex':
  # Signature containment exhibit: substantial rounded pressure frame, huge
  # uninterrupted main window, thicker corner supports and side midspan buttresses.
  for xx in (-w*.48,w*.48):
   for yy in (-d*.46,d*.46,0):
    cube('ApexPressureButtress',(xx,yy,z),(.75,1.20,tank_h+.18),'DeepTeal',.18)
    cube('ApexButtressLight',(xx+(-.39 if xx<0 else .39),yy,z),(.12,.36,tank_h*.72),'CyanLight',.04)
  rounded_block('ApexGoldPressureBand',(0,0,base*.87),(w+.62,d+.70,.18),1.5,'Golden')
  rounded_block('ApexCrownBand',(0,0,h-cap*.18),(w+.63,d+.65,.18),1.50,'Coral')
  cube('ApexIdentity',(0,d*.5+.23,base*.53),(min(w*.50,9.0),.25,.62),'DeepTeal',.14)
  text3('ApexIdentityText','APEX EXHIBIT',(0,d*.5+.38,base*.53),.38,'Pearl',extrude=.008)

 if showcase:
  # Layered premium crown, illuminated central insert and soft corner support.
  rounded_block('CrownInlay',(0,0,h+.10),(w*.72,d*.66,.19),1.20,'Aqua')
  rounded_block('CrownInsetTop',(0,0,h+.21),(w*.65,d*.56,.16),1.05,'Pearl')
  for xx in (-w*.36,w*.36):
   cube('BaseGleam',(xx,d*.50+.15,base*.42),(2.38,.17,.24),'Aqua',.07)
   for j in range(3):cube('VentSlot',(xx+(j-1)*.38,d*.50+.26,base*.39),(.20,.08,.13),'Navy',.035)
  for j,(x0,y0,sc) in enumerate(((-4.0,2.6,1.25),(.3,1.4,.94),(3.6,2.8,1.20),(1.5,-3.5,1.55))):
   plant('ShowcaseCoralBed'+str(j),x0,y0,base+.20,sc,'coral' if j%2 else 'fan')
   ball('RippleStone',(x0+.5,y0,base+.27),(.72,.48,.25),'Stone',2,False)
  for j in range(6):
   xx=-4.8+j*1.9;yy=2.20+.28*math.sin(j);rounded_block('SandRipple',(xx,yy,base+.215),(1.35,.17,.023),.06,'Cream',3)
  # Original illustrative miniatures, no authoritative creature template use; one object per fish pivot.
  for i,(x,yy,zz,co,sc,flip) in enumerate([(-5.6,.4,5.0,'Golden',1.05,1),(-1.9,-1.25,7.4,'Coral',.80,-1),(3.8,.1,6.5,'Aqua',.86,1),(5.6,-1.6,4.7,'Violet',.72,-1)]):
   fish_preview('AquariumFish_%02d'%(i+1),(x,yy,zz),co,sc,flip)
  for i in range(5):
   ball('AquariumBubble_%02d'%(i+1),(-w*.36+.2*(i%2),-.1,base+1.4+i*.85),(.10+.02*(i%3),)*3,'Glass',1,True,'AquariumBubble_%02d'%(i+1))
  # Golden/cyan canopy feature rather than visually dense text.
  cube('ShowcaseSign',(0,d/2+.27,h-.36),(min(w*.49,9.5),.29,.94),'DeepTeal',.19)
  text3('ShowcaseWordmark','STORMGLASS',(0,d/2+.44,h-.36),.57,'Pearl',extrude=.01)

def fish_preview(name,loc,co,scale,flip):
 # Fish mesh with chunky oval silhouette + forked triangular tail, eyes. Merge by exact named group.
 x,y,z=loc;s=scale; f=flip
 ball(name+'Body',(x,y,z),(1.07*s,.35*s,.63*s),co,2,True,name)
 vs=[(x-f*.80*s,y,z),(x-f*1.35*s,y+.04*s,z+.20*s),(x-f*1.78*s,y+.02*s,z+.61*s),(x-f*1.51*s,y,z+.06*s),(x-f*1.79*s,y+.02*s,z-.60*s),(x-f*1.35*s,y+.04*s,z-.22*s)]
 fs=[(0,1,2,3),(0,3,4,5)];mesh(name+'Tail',vs,fs,'Teal' if co!='Aqua' else 'Golden',name,True)
 dvs=[(x-.57*s,y,z+.34*s),(x-.2*s,y,z+.85*s),(x+.10*s,y,z+.91*s),(x+.42*s,y,z+.44*s)]
 mesh(name+'Dorsal',dvs,[(0,1,2,3)],'Golden' if co=='Aqua' else co,name,True)
 for side in (-1,1):
  mesh(name+'Pectoral',[(x+f*.25*s,y+side*.23*s,z-.06*s),(x-f*.25*s,y+side*.62*s,z-.24*s),(x-f*.56*s,y+side*.25*s,z-.34*s)],[(0,1,2)],'Pearl' if co=='Violet' else co,name,True)
  ball(name+'Cheek',(x+f*.43*s,y+side*.22*s,z-.10*s),(.24*s,.12*s,.25*s),'Cream' if co in ('Golden','Coral') else 'Mint',1,True,name)
 for side in (-1,1):
  ball(name+'Eye',(x+f*.52*s,y+side*.29*s,z+.13*s),(.15*s,.075*s,.16*s),'Pearl',1,True,name)
  ball(name+'Pupil',(x+f*.56*s,y+side*.348*s,z+.13*s),(.075*s,.045*s,.08*s),'Black',2,True,name)
  ball(name+'Glint',(x+f*.58*s,y+side*.384*s,z+.16*s),(.027*s,.018*s,.027*s),'White',1,True,name)

ROOMS={
  'StarterHall':(30,28,'Teal','STARTER HALL',{'front':0,'left':0,'right':0,'back':0}),
  'ReefWing':(18,28,'Mint','REEF WING',{'right':0,'back':0}),
  'BrineGallery':(18,28,'Blue','BRINE GALLERY',{'left':0,'back':0}),
  'RiverGallery':(21,40,'Moss','RIVER GALLERY',{'front':-1.5}),
  'DeepDome':(21,40,'Violet','DEEP DOME',{'front':1.5}),
  'ApexHall':(24,40,'Coral','APEX HALL',{'front':0})}

def wall(name,w,d,side,gap,accent,height=8):
 # Warm marine science architecture, actual doorway dimensions kept exact.
 along=w if side in ('front','back') else d; margin=along/2;door=5.6
 sections=[(-margin,margin)] if gap is None else [(-margin,gap-door/2),(gap+door/2,margin)]
 def pt(u,z,off=0):
  if side=='front':return (u,d/2-.17+off,z)
  if side=='back':return (u,-d/2+.17-off,z)
  if side=='left':return (-w/2+.17-off,u,z)
  return (w/2-.17+off,u,z)
 def slab(label,u,span,z,h,mat,bev=.08,thick=.25,off=0):
  dim=(span,thick,h) if side in ('front','back') else (thick,span,h)
  cube(name+label,pt(u,z,off),dim,mat,bev)
 for lo,hi in sections:
  span=hi-lo
  if span<.15:continue
  mid=(hi+lo)/2
  slab('StonePlinth',mid,span,.35,.70,'Slate',.07,.52)
  slab('StoneCap',mid,span,.78,.18,'Limestone',.06,.55)
  slab('WarmOakDado',mid,span-.12,1.28,.80,'WarmOak',.05,.34)
  slab('MetalSill',mid,span,1.77,.17,'MarineMetal',.045,.36)
  slab('ViewingGlass',mid,span-.36,3.99,4.25,'Glass',.015,.055)
  # Framed high, uninterrupted panes. Only one mullion for long segments.
  post_positions=(lo+.18,hi-.18,*([mid] if span>15 else []))
  for u in post_positions:
   slab('StructuralMullion',u,.40,4.02,4.65,'MarineMetal',.065,.48)
   slab('EdgeReveal',u,.115,4.02,4.45,'Bronze',.025,.50,.025)
  slab('WindowHead',mid,span,6.27,.20,'MarineMetal',.05,.38)
  slab('StoneFascia',mid,span,6.82,.94,'Limestone',.10,.50)
  slab('ShadowReveal',mid,span,7.29,.12,'Navy',.025,.62)
  slab('FasciaInlay',mid,span,7.12,.14,accent,.025,.60)
  if not LOD_MODE and span>6:
   # Restrained segmented ventilation slots above the glass, inspired by clean modern facades.
   for u in (mid-span*.21,mid,mid+span*.21):
    slab('VentSlot',u,min(span*.13,1.25),6.88,.125,'Slate',.028,.08,.28)
 if gap is not None:
  for u in (gap-door/2,gap+door/2):
   slab('DoorColumn',u,.64,3.1,6.2,'MarineMetal',.14,.68)
   slab('BronzeReveal',u,.19,3.1,6.02,'Bronze',.045,.74,.055)
  slab('DoorLintel',gap,door+.67,6.45,.66,'Limestone',.15,.82)
  slab('DoorShadowGap',gap,door+.45,6.12,.13,'Navy',.025,.85)
  slab('DoorInsetLight',gap,door-.38,6.08,.09,'WarmLight',.026,.89)

def entrance_portal(x,y,w,h,accent):
 # Rectangular modern portal with chamfered shoulders, two nested architectural profiles.
 # Actual gap stays >=5.6 x6.2, no collision at observer level.
 outer=[(-w*.5-.70,0),(-w*.5-.70,h-.65),(-w*.5-.10,h),(w*.5+.10,h),(w*.5+.70,h-.65),(w*.5+.70,0)]
 inner=[(-w*.5,0),(-w*.5,h-.92),(-w*.5+.46,h-.58),(w*.5-.46,h-.58),(w*.5,h-.92),(w*.5,0)]
 verts=[]
 for yy in (y-.24,y+.24):
  verts.extend([(x+xx,yy,zz) for xx,zz in outer]);verts.extend([(x+xx,yy,zz) for xx,zz in inner])
 n=len(outer);faces=[]
 for k in range(n-1):
  faces+=[(k,k+1,n+k+1,n+k),(2*n+k,3*n+k,3*n+k+1,2*n+k+1),(k,2*n+k,2*n+k+1,k+1),(n+k,n+k+1,3*n+k+1,3*n+k)]
 mesh('EntryPortalFrame',verts,faces,'Limestone',smooth=True)
 arch_u('EntryMetalInlay',x,y+.28,w+.27,h-.24,.15,.24,'MarineMetal')
 # Warm narrow cove light under header; decorative only.
 cube('PortalLight',(x,y+.27,h-.67),(w-.55,.09,.08),'WarmLight',.02)

def room(roid):
 w,d,a,label,doors=ROOMS[roid]
 rounded_block('Foundation',(0,0,-.28),(w,d,.56),.24,'Slate')
 cube('Floor',(0,0,.04),(w-.43,d-.43,.09),'Limestone',.012)
 # Warm circulation strip and contrasting clean stone floor borders.
 cube('CentralAisle',(0,0,.105),(7.6,d-.45,.035),'Cream',.006)
 for x in (-3.95,3.95):cube('AisleInlay',(x,0,.128),(.065,d-.57,.018),'Bronze',.003)
 for x in (-w*.5+.38,w*.5-.38):cube('FloorEdge',(x,0,.12),(.23,d-.62,.05),'MarineMetal',.02)
 for y in (-d*.5+.38,d*.5-.38):cube('FloorEdge',(0,y,.12),(w-.64,.23,.05),'MarineMetal',.02)
 if not LOD_MODE:
  for y in range(-int(d/2)+3,int(d/2)-2,5):
   for side in (-1,1):
    cx=side*(w*.25+1.95)
    cube('LargeTileJoint',(cx,y,.115),(max(w*.5-4.15,.5),.045,.015),'Stone',.005)
 for side in ('front','back','left','right'):wall(side.title(),w,d,side,doors.get(side),a)
 # Modern open skylight: perimeter fascia and slatted warm wood soffits on
 # side bays, with large unobstructed center for third-person camera.
 slab_y=d+.36;slab_x=w+.36
 for x in (-w/2+.37,w/2-.37):
  cube('RoofStoneEdge',(x,0,7.72),(1.05,slab_y,.45),'Limestone',.14)
  cube('RoofMetalShadow',(x,0,7.48),(.86,d+.34,.16),'MarineMetal',.055)
  cube('WarmSoffit',(x-math.copysign(.95,x),0,7.81),(1.75,d-.3,.21),'WarmOak',.08)
  if not LOD_MODE:
   for y in range(-int(d/2)+2,int(d/2)-1,4):
    cube('SoffitSlat',(x-math.copysign(.95,x),y,7.69),(1.81,.19,.15),'MarineMetal',.05)
 for y in (-d/2+.37,d/2-.37):
  cube('RoofStoneEdge',(0,y,7.72),(slab_x,1.05,.45),'Limestone',.14)
  cube('RoofMetalShadow',(0,y,7.48),(w+.34,.86,.16),'MarineMetal',.055)
 # Slim roof cross ribs at perimeter entrance and back, not across capture/player-view aisle.
 for side in (-1,1):
  yy=side*(d/2-.90)
  cube('RoofEntryBeam',(0,yy,7.96),(w-.65,.38,.36),'MarineMetal',.095)
  cube('RoofBeamInset',(0,yy,7.76),(w-1.0,.26,.07),'WarmOak',.028)
 for x,y in [(-w/2+.44,-d/2+.44),(w/2-.44,-d/2+.44),(-w/2+.44,d/2-.44),(w/2-.44,d/2-.44)]:
  cube('CornerPilaster',(x,y,3.9),(.71,.71,7.8),'Limestone',.18)
  cube('CornerStoneFoot',(x,y,.28),(.89,.89,.55),'Slate',.10)
  cube('CornerBronzeReveal',(x,y,7.73),(.78,.78,.16),'Bronze',.055)
 if 'front' in doors:
  entrance_portal(doors['front'],d/2+.12,5.65,7.32,a)
  # Canopy projects a little onto the exterior apron, not in walking lane.
  rounded_block('VisitorCanopy',(doors['front'],d/2+.64,7.50),(8.65,1.58,.35),.32,'Limestone')
  rounded_block('CanopyShadow',(doors['front'],d/2+.64,7.28),(8.28,1.46,.14),.23,'MarineMetal')
 else:
  rounded_block('GalleryFacadeHeader',(0,d/2+.29,7.21),(w*.75,.63,.34),.20,'Limestone')
 # Elegant, quiet blade nameplate atop original composition.
 name_w=min(w*.66,13.2)
 cube('GalleryNameplate',(0,d/2+.36,7.06),(name_w,.23,.71),'MarineMetal',.10)
 text3('GalleryName',label,(0,d/2+.50,7.06),.43,'Pearl',extrude=.009)
 # Wall lamps as small warm architectural fixtures, not huge neon bars.
 for x in (-w*.32,w*.32):
  for y in (-d/2+.43,d/2-.43):
   cube('SconceBack',(x,y,5.95),(.56,.40,.95),'MarineMetal',.12)
   cube('SconceLens',(x,y+(.18 if y>0 else -.18),6.00),(.37,.12,.69),'WarmLight',.075)
 # Structural sockets retained exactly; runtime marker data not inferred from mesh.
 for side,gap in doors.items():
  pos=(gap,d/2,0) if side=='front' else ((gap,-d/2,0) if side=='back' else ((-w/2,gap,0) if side=='left' else (w/2,gap,0)))
  marker('Door_'+side.title(),pos)
 for idx,(sx,sy) in enumerate([(-1,-1),(1,-1),(-1,1),(1,1)]):marker('Decor_'+roid+'_%02d'%(idx+1),(sx*(w*.5-1.30),sy*(d*.5-1.30),.12))
 if roid=='StarterHall':
  # Bespoke curved reception with wood-and-stone front, register and index wall.
  rounded_block('ReceptionCounter',(10.4,10.1,.74),(5.0,1.60,1.45),.56,'WarmOak')
  rounded_block('ReceptionBase',(10.4,10.1,.21),(4.96,1.54,.42),.46,'MarineMetal')
  rounded_block('ReceptionTop',(10.4,10.1,1.50),(5.25,1.82,.24),.59,'Limestone')
  cube('CounterBronzeLine',(10.4,9.29,1.22),(4.55,.11,.075),'Bronze',.024)
  cube('RegisterStem',(10.4,10.1,1.79),(.62,.45,.38),'Navy',.08)
  cube('RegisterScreen',(10.4,10.02,2.10),(1.18,.24,.83),'MarineMetal',.10,rotation=(-.32,0,0))
  cube('RegisterGlow',(10.4,10.16,2.13),(.94,.07,.59),'CyanLight',.025,rotation=(-.32,0,0))
  marker('RegisterInteract',(10.4,8.3,0))
  cube('IndexWall',(-10.0,12.35,3.16),(5.6,.31,2.82),'MarineMetal',.14)
  cube('IndexFace',(-10.0,12.14,3.16),(5.24,.12,2.46),'Limestone',.10)
  for j in range(6):
   x=-11.7+(j%3)*1.7;zz=3.68-(j//3)*1.07
   rounded_block('IndexThumbnail',(x,12.04,zz),(1.30,.09,.68),.04,'Aqua' if j<2 else 'Stone')
  marker('TankStarterA',(-8.8,-6.2,0));marker('TankStarterB',(8.8,-6.2,0));marker('FeaturedPlate',(0,13.85,5.2))
 for tk in ({'ReefWing':['TankReefA','TankReefB'],'BrineGallery':['TankBrineA','TankBrineB']}.get(roid,[])):
  zpos=-7.5 if tk.endswith('A') else 7.5;marker(tk,(0,zpos,0))
 if roid in ('RiverGallery','DeepDome','ApexHall'):
  kid={'RiverGallery':'TankRiverA','DeepDome':'TankDeepA','ApexHall':'TankApexA'}[roid];marker(kid,(0,-3.2,0))
 if roid in ('ApexHall','DeepDome'):
  scaleZ=1.55 if roid=='ApexHall' else 1.22
  from mathutils import Matrix
  for obj in list(bpy.context.scene.objects):
   if obj.type=='MESH':obj.matrix_world=Matrix.Diagonal((1.0,1.0,scaleZ,1.0)) @ obj.matrix_world.copy()
  if roid=='ApexHall':
   # Tall signature panorama elevation, restrained bronze-lined curved beams.
   for x in (-w/2+.77,w/2-.77):
    cube('ApexPilaster',(x,d/2+.11,6.3),(1.14,1.15,11.9),'MarineMetal',.23)
    cube('ApexLimestoneCrown',(x,d/2+.12,12.58),(1.66,1.58,.58),'Limestone',.20)
    cube('ApexBronzeReveal',(x,d/2+.75,6.3),(.16,.08,8.8),'Bronze',.04)
   for y in (-d/2+3.2,0,d/2-3.2):
    # side ribs support a large open panoramic chamber; central skylight remains free
    for sign in (-1,1):
     pts=[(sign*(w/2-.4),y,9.8),(sign*(w/2-1.55),y,12.4),(sign*(w/2-4.4),y,13.1)]
     for i in range(2):rod('ApexSkylightRib',pts[i],pts[i+1],.20,'MarineMetal',12)

def island_base():
 # Rounded polygon platform: single sculpted stone/sand shore band, top walkable y=0, island extends x±166, y±76.
 rng=random.Random(2458);N=64;rx=136;ry=110
 # superellipse makes a long island with softened, organic corners, safe rectangular plot corners remain inside.
 verts=[];rings=[(.92,-4.5),(.99,-1.60),(1.0,-.55),(.974,-.10),(.94,0)]
 for j,(f,z) in enumerate(rings):
  for i in range(N):
   a=i*math.tau/N;cx=math.copysign(abs(math.cos(a))**.48,math.cos(a));cy=math.copysign(abs(math.sin(a))**.48,math.sin(a));
   v=1+.012*math.sin(a*7)+.008*math.cos(a*11);verts.append((rx*cx*f*v,ry*cy*f*v,z+.03*math.sin(a*9)))
 # separate shore material rings, welded visually.
 for j,mat in enumerate(('RockDark','Sand','SandLight','Grass')):
  fs=[]
  for i in range(N):fs.append((j*N+i,j*N+(i+1)%N,(j+1)*N+(i+1)%N,(j+1)*N+i))
  mesh('Shore_'+mat,verts,fs,mat)
 top=verts[-N:]+[(0,0,0)];mesh('IslandTop',top,[(i,(i+1)%N,N) for i in range(N)],'Grass')
 # Wide cream central promenade and gentle border paths, never conflict with plot geometry.
 cube('MainPromenade',(0,0,.06),(244,26.3,.15),'Pearl',.06)
 cube('PromenadeRibbonA',(0,-13.65,.08),(244,1.10,.17),'SandLight',.07)
 cube('PromenadeRibbonB',(0,13.65,.08),(244,1.10,.17),'SandLight',.07)
 for x in range(-112,113,14):
  cube('InlaidPathStripe',(x,0,.15),(6.2,.33,.04),'Aqua',.012)
 # Entries at ten plot anchors; no duplicated whole-house geometry in island base.
 for row in (-1,1):
  for i in range(3):
   x=(i-1)*78
   cube('PlotApron',(x,row*16.1,.05),(13.4,5.6,.15),'Pearl',.07)
  # Framed edge landscaping far outside walking apron.
  for x in (-117,-39,39,117):
   yy=row*101.0
   ball('BorderStone',(x,yy,.45),(2.3,1.7,.7),'Stone',1)
   plant('IslandGrass'+str(row)+str(x),x,yy,.1,1.9,'reed')
 # Inter-plot landscape dividers & end social pockets, leave central corridor open.
 for x in (-117,-39,39,117):
  for row in (-1,1):
   y=row*26.0
   cube('PlanterBase',(x,y,.27),(3.15,7,.54),'DeepTeal',.12)
   cube('PlanterTop',(x,y,.53),(2.93,6.68,.20),'SandLight',.07)
   for dy in (-1.85,1.85):plant('PathPlant'+str(x)+str(row)+str(dy),x,y+dy,.61,1.65,'reed')
 # Shared plaza decorative end caps; seats flank path.
 for x in (-122,122):
  for y in (-7.1,7.1):
   cube('BenchSeat',(x,y,.86),(5.5,1.8,.24),'Timber',.11)
   for xx in (x-1.87,x+1.87):cube('BenchLeg',(xx,y,.40),(.67,1.29,.78),'Navy',.07)
 # Tiny grouped coastal rocks outside pad rim.
 for j in range(20):
  a=j*math.tau/20; x=134*math.cos(a); y=108*math.sin(a)
  # avoid plot corner zones; beach stones cluster at side ends.
  if abs(x)<122 and abs(y)<99:continue
  ball('ShoreBoulder',(x,y,-.25),(rng.uniform(1.2,3),rng.uniform(1.1,2.6),rng.uniform(.6,1.3)),'Rock',1)

def plot_pad():
 w=72;d=82
 cube('PlotFoundation',(0,0,-.05),(w,d,.32),'Stone',.15)
 cube('PlotPerimeter',(0,0,.13),(w-.55,d-.55,.12),'Pearl',.04)
 # Separate marker color strip at frontage and reserved but clearly labelled wings.
 cube('FrontWalk',(0,37.25,.22),(17.5,6.0,.10),'Cream',.025)
 for x in (-35.52,35.52):cube('PlotEdge',(x,0,.22),(.28,d-.34,.16),'Teal',.04)
 for y in (-40.52,40.52):cube('PlotEdge',(0,y,.22),(w-.4,.28,.16),'Teal',.04)
 # Sign holder is deliberately blank for live Owner display/generation; no baked user name.
 for x in (-7.6,7.6):
  cube('EntrancePost',(x,39.1,1.77),(.43,.52,3.2),'DeepTeal',.10)
  cube('PostCap',(x,39.1,3.42),(.74,.78,.30),'Golden',.09)
 cube('OwnerSign',(0,39.1,3.36),(14.9,.45,1.25),'Navy',.21)
 cube('OwnerSignFace',(0,39.38,3.36),(14.42,.15,.90),'Teal',.14)
 marker('OwnerPlaque',(0,39.48,3.36));marker('Entrance',(0,40.2,.2));marker('PlotSpawn',(0,36.1,.2))
 # front narrow flowerbeds to distinguish owner palette via optional parts.
 for x in (-24,24):
  cube('FeaturePlanter',(x,38.55,.40),(9.0,3.3,.58),'DeepTeal',.14)
  cube('FeaturePlanterFill',(x,38.55,.73),(8.73,3.03,.13),'SandLight',.06)
  for dx in (-2.7,0,2.7): plant('EntryPlant'+str(x)+str(dx),x+dx,38.55,.80,1.5,'reed')

def locked_pad(w,d,label,accent):
 cube('FutureFoundation',(0,0,.04),(w-.42,d-.42,.12),'Cream',.045)
 # Chevron motif and four marker corner pylons, no floor collision hazard.
 for x in (-w*.43,w*.43):
  for y in (-d*.43,d*.43):
   cube('FutureSocket',(x,y,.24),(.84,.84,.45),'Stone',.11)
   cube('FutureSocketTop',(x,y,.48),(.71,.71,.13),accent,.04)
 for x in (-w*.29,0,w*.29):cube('FloorMarker',(x,0,.115),(min(w*.22,3.15),.46,.04),'Sand',.01,rotation=(0,0,.65))
 cube('PreviewSignPost',(0,-d*.36,1.12),(.45,.45,2.2),'DeepTeal',.06)
 pill_sign('LockedSign',label,0,-d*.36+.3,2.45,min(w*.80,9.0),1.12,'Navy')

def decor_pack():
 # Individual objects can be exported separately below; native sockets static.
 plant('DecorPlant',0,0,.45,2.35,'reed');cyl('Planter',(0,0,.27),1.10,.54,'Teal',12,bev=.10);cyl('PlanterRim',(0,0,.53),1.23,.15,'Pearl',12,bev=.065)

def dock_hangar():
 # Functional small service hub, open roof atrium like aquarium. Origin floor center.
 w,d=28,25;cube('LaunchFoundation',(0,0,-.28),(w,d,.56),'Stone',.15)
 cube('LaunchDeck',(0,0,.04),(w-.5,d-.5,.10),'Pearl',.035)
 # Bright gantry portal with a shell canopy, center is clear.
 for x in (-11.7,11.7):
  for y in (-7.4,5.7):
   cube('GantryPylon',(x,y,4.2),(1.8,1.8,8.4),'DeepTeal',.24)
   cube('GantryFoot',(x,y,.48),(2.5,2.5,.90),'Navy',.18)
   cube('GantryCap',(x,y,8.45),(2.4,2.4,.54),'Aqua',.16)
 for yy in (-7.4,5.7):
  cube('GantryCrossbeam',(0,yy,8.55),(26.2,2.2,1.35),'Pearl',.24)
  cube('GantryAccent',(0,yy+1.16,8.58),(24.9,.18,.55),'Golden',.07)
 for x in (-11.5,11.5):cube('GantryRoofRails',(x,-.85,9.18),(1.35,15.6,.55),'Teal',.16)
 pill_sign('AquaForgeSign','AQUAFORGE',0,6.98,8.60,13.1,1.35,'Teal')
 for x in (-9.6,9.6):
  cube('ServiceConsole',(x,2.3,1.21),(3.35,1.83,2.37),'Teal',.23)
  cube('ConsoleTop',(x,2.3,2.48),(3.58,2.05,.32),'Pearl',.12)
  cube('ConsoleDisplay',(x,2.46,2.91),(2.28,.34,.86),'Navy',.13,rotation=(-.32,0,0))
  cube('ConsoleLight',(x,2.65,2.94),(1.94,.10,.59),'CyanLight',.04,rotation=(-.32,0,0))
 for x in (-3.8,3.8):cube('LaunchLine',(x,-2.7,.10),(.22,12.1,.04),'Golden',.01)
 for x in (-12.4,12.4):cube('PedestrianLine',(x,0,.105),(.27,23.8,.05),'Aqua',.01)
 marker('HangarInteract',(-9.6,4.5,0));marker('RepairInteract',(9.6,4.5,0));marker('LaunchApproach',(0,-11.2,0))

def gate_arch():
 # Stylized regulatory passage marker (not military hardware). Safe opening width 26, depth 4, height 18.
 for x in (-15.0,15.0):
  cube('GateBase',(x,0,.8),(5.2,5.5,1.6),'RockDark',.32)
  cube('GatePost',(x,0,8.6),(3.9,4.5,16.2),'Navy',.32)
  cube('GateTrim',(x,1.98,8.6),(2.6,.68,13.9),'Teal',.17)
  for z in (4.2,10.2,15.3):cube('GateLight',(x,2.41,z),(1.9,.16,.42),'CyanLight',.05)
 cube('GateLintel',(0,0,17.3),(33.3,5.1,2.05),'Pearl',.47)
 cube('GateCrown',(0,0,18.61),(28.3,4.1,.83),'Blue',.31)
 pill_sign('GateSign','SALTGLASS REACH',0,2.67,17.43,15.5,1.32,'DeepTeal')
 # Two arrow chevrons for certification cue; actual validation geometry authored separately.
 for side in (-1,1):
  x=side*8.4
  mesh('GateArrow',[(x-.8,2.62,17.0),(x+.4,2.62,17.0),(x+1.1,2.62,17.43),(x+.4,2.62,17.86),(x-.8,2.62,17.86),(x-.05,2.62,17.43)],[(0,1,2,3,4,5)],'Golden')
 marker('GateCenter',(0,0,8));marker('GateEntry',(0,4.5,8));marker('GateExit',(0,-4.5,8))

def rock_reef():
 rng=random.Random(4410)
 for j,(x,y,z,sc) in enumerate([(-2.6,.5,1.35,(3.0,2.0,1.6)),(1.3,1.0,1.1,(2.8,2.3,1.3)),(0,-1,1.4,(2.0,1.8,1.65))]):
  o=ball('RoundedReefRock',(x,y,z),sc,'Rock' if j%2 else 'Stone',2);o.rotation_euler[2]=rng.uniform(-.9,.9)
 for j in range(4):plant('CoralCluster'+str(j),[-3.1,1.9,-1.2,2.8][j],[-.1,1.2,1.8,-.8][j],1.5,[2.1,1.8,1.35,1.4][j],'coral' if j%2==0 else 'fan')

def fresh_root_arch():
 # Distinct root landmark, 2 bent trunk arches with clear lane, leafy side sprigs.
 for xside in (-1,1):
  pts=[(xside*7,0,.10),(xside*5,0,3.3),(xside*3.2,0,7.1),(xside*1.35,0,9.2),(0,0,9.5)]
  for j in range(len(pts)-1):rod('RootArch',pts[j],pts[j+1],1.1-j*.10,'Timber',10)
  for s in (-1,1):
   rod('RootFork',(xside*5,0,3.3),(xside*(7+s*.65),s*2.7,1.1),.48,'Timber',8)
   plant('RootLeaf'+str(xside)+str(s),xside*6.2,s*1.6,.25,2.0,'reed')
 for x in (-6,6):ball('RootRock',(x,1,.58),(1.7,1.4,.75),'Rock',1)
 marker('SwimLane',(0,0,3.2),{'ClearWidth':6,'ClearHeight':6})

def grotto_arch():
 # Large stone opening, not a sealed tunnel. Sculpted faceted monolithic blocks with glowing fungi.
 for side in (-1,1):
  for i,(z,sc) in enumerate([(1.4,(3.4,3.8,2.7)),(5.5,(2.9,3.2,3.45)),(9.8,(3.0,3.2,2.6))]):
   x=side*(8-i*.95)
   ball('GrottoStone',(x,.1,z),sc,'RockDark' if i%2 else 'Rock',2)
  for i in range(4):
   x=side*(6.8+i*.21);y=-2.6+i*1.2
   rod('GlowStem',(x,y,.4),(x,y,1.6+i*.18),.13,'Mint',8)
   ball('GlowCap',(x,y,1.58+i*.18),(.48,.46,.27),'CyanLight',1)
 ball('GrottoLintel',(0,0,12.1),(6.5,3.1,2.25),'RockDark',2)
 marker('GrottoEntrance',(0,0,5),{'ClearWidth':8,'ClearHeight':7})

def group_meshes(preserve=None):
 """Opaque static geometry batches by material. Animate menu fish individually at authored centers."""
 preserve=preserve or []
 groups=defaultdict(list)
 for o in list(bpy.context.scene.objects):
  if o.type=='MESH':groups[o.get('TT_Group','Mesh')].append(o)
 for group,objs in groups.items():
  if not objs:continue
  chunks=[];chunk=[];n=0
  for obj in objs:
   obj.data.calc_loop_triangles();k=len(obj.data.loop_triangles)
   if chunk and n+k>16500:
    chunks.append(chunk);chunk=[];n=0
   chunk.append(obj);n+=k
  if chunk:chunks.append(chunk)
  for ci,chunk in enumerate(chunks):
   bpy.ops.object.select_all(action='DESELECT')
   for o in chunk:o.select_set(True)
   bpy.context.view_layer.objects.active=chunk[0]
   if len(chunk)>1:bpy.ops.object.join()
   o=bpy.context.object;o.name=group if group.startswith('Aquarium') else ('Mesh_'+group+('_%02d'%ci if len(chunks)>1 else ''));o.data.name=o.name+'_Mesh'
   # Apply rotation after material batch join to keep true axis aligned local bounds/import scale.
   bpy.ops.object.transform_apply(location=False,rotation=True,scale=True)
   if group.startswith('Aquarium'):
    bpy.ops.object.origin_set(type='ORIGIN_GEOMETRY',center='BOUNDS')
   else:
    bpy.context.scene.cursor.location=(0,0,0);bpy.ops.object.origin_set(type='ORIGIN_CURSOR')

def bounds():
 vs=[o.matrix_world@v.co for o in bpy.context.scene.objects if o.type=='MESH' for v in o.data.vertices]
 return [[round(min(v[i] for v in vs),4) for i in range(3)],[round(max(v[i] for v in vs),4) for i in range(3)]]

def metrics():
 objs=[o for o in bpy.context.scene.objects if o.type=='MESH']; counts=[]
 for o in objs:o.data.calc_loop_triangles();counts.append({'Name':o.name,'Triangles':len(o.data.loop_triangles),'Materials':[m.name for m in o.data.materials]})
 return {'Triangles':sum(n['Triangles'] for n in counts),'Meshes':len(counts),'MeshDetails':counts,'BoundsBlender':bounds(),'Markers':{o.name:[round(x,5) for x in o.location] for o in bpy.context.scene.objects if o.type=='EMPTY'}}

def export(name,callback,desc,asset_class='model'):
 global LOD_MODE
 LOD_MODE=name.endswith('_LOD1')
 reset();callback();group_meshes();bpy.context.view_layer.update();met=metrics();met['Description']=desc;met['Class']=asset_class;met['Template']=name;met['RobloxAssetId']=None;met['File']=name+'.glb';met['Source']='source/build_world_art.py';met['LOD']=1 if name.endswith('_LOD1') else 0;met['RequiredWorldTemplate']=name!='MenuAquariumModel' and not name.endswith('_LOD1') and not name.startswith(('VisitorAccessory_','FX_')) and name!='Decor_PottedWaterPlant'
 # Explicit asset floor origin. GLB node translations are local to model origin; native template binder uses bounds metadata.
 bpy.ops.export_scene.gltf(filepath=str(OUT/(name+'.glb')),export_format='GLB',export_apply=True,export_extras=True,export_yup=True,export_materials='EXPORT',export_animations=False)
 met['Bytes']=(OUT/(name+'.glb')).stat().st_size;ASSETS[name]=met
 print('ASSET',name,met['Triangles'],met['Meshes'],met['BoundsBlender'],flush=True)

def water_crest():
    # Original broad sculpted curved wave ribbon: three coherent value bands,
    # asymmetric peak and taper. Small reusable visual-only mesh.
    N=36 if not LOD_MODE else 18
    pts=[]
    for i in range(N+1):
        t=i/N;x=(t-.5)*10.0
        shape=max(0,math.sin(math.pi*t))**1.15
        peak=(.17+1.13*shape)*(1+.19*math.sin(t*4.2))
        y=.22*math.sin(t*math.pi*2)-.62*shape
        pts.append((x,y,peak))
    for band,(mat,low,high,off) in enumerate((('FXWaterDark',.03,.80,.18),('FXWaterBody',.28,.97,.10),('FXWaterHighlight',.88,1.0,.0))):
        vv=[]
        for i,(x,y,z) in enumerate(pts):
            t=i/N;tip=max(.03,math.sin(math.pi*t))
            vv.extend([(x,y+off+tip*(1-low)*1.00,z*low),(x,y+off+tip*(1-high)*.70,z*high)])
        fs=[(2*i,2*i+1,2*i+3,2*i+2) for i in range(N)]
        mesh('Crest_'+mat,vv,fs,mat,smooth=True)
def water_swirl():
    # Wide arc swirl (not copied sprite) with curved foamy rim.
    n=64 if not LOD_MODE else 28
    for band,(mat,inner,outer,h) in enumerate((('FXWaterDark',-.40,.36,.04),('FXWaterBody',-.23,.30,.12),('FXWaterHighlight',.20,.32,.17))):
        verts=[]
        for i in range(n+1):
            t=i/n;a=t*math.pi*1.83+.32;r=2.60-1.36*t;w=max(.03,math.sin(math.pi*t)**.57)
            z=h+.31*w*math.sin(t*math.pi)
            for q in (inner,outer):
                vertices=(math.cos(a)*(r+q*w),math.sin(a)*(r+q*w),z)
                verts.append(vertices)
        mesh('Swirl_'+mat,verts,[(2*i,2*i+1,2*i+3,2*i+2) for i in range(n)],mat,smooth=True)
def water_splash():
    # Original outward spires, each tapered curved sheet. More height at one
    # side to read as a natural directional splash rather than a perfectly even crown.
    n=9 if not LOD_MODE else 5
    for j in range(n):
        a=j*math.tau/n;dx=math.cos(a);dy=math.sin(a);rx=-dy;ry=dx
        h=1.6+1.0*math.sin(j*1.77)**2;steps=10 if not LOD_MODE else 5
        for mat,lo,hi in (('FXWaterDark',0,.64),('FXWaterBody',.28,.93),('FXWaterHighlight',.82,1)):
            verts=[]
            for i in range(steps+1):
                t=i/steps;r=.42+1.42*t*t;zz=h*math.sin(t*1.39)
                width=(.35*math.sin(math.pi*t*.92)**.72+.03)*(1-.70*t)
                verts.extend([(dx*r+rx*width*lo,dy*r+ry*width*lo,zz),(dx*r-rx*width*hi,dy*r-ry*width*hi,zz+.08)])
            mesh('Splash_'+mat,verts,[(i*2,i*2+1,i*2+3,i*2+2) for i in range(steps)],mat,smooth=True)
    # Narrow expanding footprint ring as a single coherent accent.
    v=[];seg=28 if not LOD_MODE else 16
    for i in range(seg):
        a=i*math.tau/seg
        for r in (1.55,1.73):v.append((math.cos(a)*r,math.sin(a)*r,.07+.04*math.sin(a*3)))
    mesh('SplashFoamFootprint',v,[(2*i,2*i+1,2*((i+1)%seg)+1,2*((i+1)%seg)) for i in range(seg)],'FXWaterHighlight')

def floor_patch(w,d,hab):
    # Broad traversable low-poly faceted sand/grass/carpet, central floor exactly
    # datum within 0.16 studs. Edge skirt tapers to bed below inside obstacle-free margins.
    rng=random.Random(6610+len(hab));nx=18;ny=16;vs=[]
    for j in range(ny+1):
        for i in range(nx+1):
            x=-w*.5+w*i/nx;y=-d*.5+d*j/ny
            if 0<i<nx and 0<j<ny:
                x+=rng.uniform(-.21,.21)*(w/nx);y+=rng.uniform(-.21,.21)*(d/ny)
            z=.05+.095*math.sin(x*.07+y*.04)+.07*math.cos(y*.12-x*.04)
            vs.append((x,y,z))
    names={'shelf':('SandLight','Sand','Mint','GrassDark'),'root':('Sand','Stone','Moss','GrassDark'),'deep':('RockDark','Rock','Stone','Violet'),'salt':('SandLight','Sand','Stone','Aqua')}
    mats=names[hab]
    fs=defaultdict(list)
    for j in range(ny):
        for i in range(nx):
            p=j*(nx+1)+i;q=p+nx+1
            blend=math.sin(i*.53+j*.31)+.8*math.cos(i*.35-j*.65)
            col=mats[1] if blend<-.6 else (mats[2] if blend>1.35 and (i+j)%3!=0 else mats[0])
            if hab=='deep' and blend>1.50:col=mats[3]
            fs[col].extend([(p,p+1,q+1),(p,q+1,q)] if (i+j)%2==0 else [(p,p+1,q),(p+1,q+1,q)])
    for mat,faces in fs.items():mesh('FloorFacet_'+mat,vs,faces,mat)
    # Visible soft shoulder around habitat floor; tiny height difference at top,
    # lower visual skirt outside the navigable flat region.
    for side in (-1,1):
        v0=[(-w*.5,side*d*.5,.02),(w*.5,side*d*.5,.02),(w*.5+2,side*(d*.5+5),-5),(-w*.5-2,side*(d*.5+5),-5)]
        mesh('SandShoulder',v0,[(0,1,2,3)],mats[1])
        v1=[(side*w*.5,-d*.5,.02),(side*w*.5,d*.5,.02),(side*(w*.5+5),d*.5+2,-5),(side*(w*.5+5),-d*.5-2,-5)]
        mesh('SandShoulderCorner',v1,[(0,1,2,3)],mats[1])
    # Sparse broad dune marks painted as geometry, not a noisy repeated tiled texture.
    for j in range(7 if LOD_MODE else 14):
        x=rng.uniform(-w*.42,w*.42);y=rng.uniform(-d*.44,d*.44)
        rr=rng.uniform(3,9);width=rng.uniform(.28,.63)
        verts=[]
        for i in range(7):
            t=-1+i/3
            xx=x+t*rr;yy=y+1.2*t*t
            verts.extend([(xx,yy-width*.5,.24),(xx,yy+width*.5,.24)])
        mesh('DuneHighlight',verts,[(i*2,i*2+1,i*2+3,i*2+2) for i in range(6)],mats[0] if hab=='deep' else 'Cream')
def shelf_garden(variant=0):
    rng=random.Random(432+variant)
    for i in range(5):
        a=i*math.tau/5; rr=2.1+(i%2)*1.0
        x=math.cos(a)*rr;y=math.sin(a)*rr
        ball('RiverStone',(x,y,.38),(rng.uniform(.88,1.55),rng.uniform(.65,1.2),rng.uniform(.45,.84)),'Stone' if i%2 else 'Rock',2)
    for i,(x,y,sc) in enumerate(((-3.0,-1.2,2.4),(-1.6,2.2,3.1),(1.7,2.4,2.0),(3.1,-.9,2.8),(0,-2.0,1.7))):
        plant('RiverGardenReeds'+str(i),x,y,.10,sc,'reed')
    for j in range(4):
        x=-2.5+j*1.7;ball('SmoothPebble',(x,-3.1,.18),(.63,.44,.33),'Sand',1,True)
    if variant:
        rod('Driftwood',(-3.4,.7,.65),(2.8,1.5,.95),.65,'Timber',10)
        rod('DriftBranch',(-1.3,.8,.9),(-.4,-1.0,1.65),.28,'Timber',8)
        plant('DriftMoss',-1,1.1,1.25,1.24,'reed')
def root_bed():
    # Organic tangles at bottom, not collision walls; main arch assets form route gates.
    rng=random.Random(376)
    for i in range(4):
        a=i*math.tau/4+.22;dx=math.cos(a);dy=math.sin(a)
        pts=[(0,0,1.7),(dx*1.7,dy*1.7,1.13),(dx*3.4,dy*3.4,.60),(dx*4.9,dy*4.9,.17)]
        for k in range(3):rod('MossRoot',pts[k],pts[k+1],.58-.12*k,'Timber',9)
        plant('RootMoss'+str(i),dx*2.1,dy*2.1,.9,1.5,'reed')
        ball('RootPebble',(dx*3.6,dy*3.6,.33),(1.0,.88,.65),'Rock',2)
    ball('OldStump',(0,0,1.2),(1.42,1.29,1.55),'Timber',2)
    cyl('StumpRing',(0,0,2.55),.85,.16,'Sand',12,bev=.055)
    for i in range(3):plant('RootFerns'+str(i),-1.4+i*1.4,1.8,.18,2.1,'reed')
def root_overhang():
    # Two asymmetric organic limbs, one dominant arch with broad useful hiding silhouette.
    for side in (-1,1):
        pts=[(side*6,0,.25),(side*4.5,.3,2.8),(side*3.0,.1,5.9),(side*.7,.4,8.0)]
        for i in range(3):rod('LargeRoot',pts[i],pts[i+1],1.1-i*.22,'Timber',11)
        for zoff in (-1,1):
            rod('SecondaryRoot',(side*4.7,.3,2.8),(side*6.9,zoff*2.6,.4),.43,'Timber',8)
            plant('RootArchMoss'+str(side)+str(zoff),side*4.65,zoff*.9,2.8,1.5,'reed')
        ball('MossBoulder',(side*5.6,1.6,.85),(1.8,1.7,1.2),'Moss',2)
    rod('OverheadRoot',(-.8,.4,8.1),(.8,.38,8.05),.52,'Timber',9)
def grotto_garden():
    for i,(x,y,z,s) in enumerate(((-2.8,.2,1.6,(2.1,1.7,2.2)),(1.5,1.2,1.4,(1.9,1.7,1.9)),(2.6,-.8,.8,(1.6,1.6,1.2)))):
        ball('DarkCarvedStone',(x,y,z),s,'RockDark' if i%2 else 'Rock',2)
    for i in range(5):
        a=i*math.tau/5;xx=3.1*math.cos(a);yy=2.1*math.sin(a);h=1.2+(i%3)*.57
        rod('GrottoGlowStem',(xx,yy,.22),(xx,yy,.22+h),.11,'Mint',8)
        ball('SoftGlowCap',(xx,yy,.22+h),(.43,.42,.28),'CyanLight',2,True)
        ball('GlowCapBase',(xx,yy,.10+h),(.38,.38,.15),'Aqua',1)
    for i in range(3):plant('DarkFern'+str(i),-1.5+i*1.3,-1.9,.15,1.3,'reed')
def reef_garden(variant=0):
    for i,(x,y,z,sc) in enumerate(((-2.6,.55,1.2,(2.7,1.8,1.4)),(1.8,.7,.85,(2.,2.1,1.4)),(-.15,-1.5,.6,(2.5,1.8,.85)))):
        ball('RoundedReefBed',(x,y,z),sc,'Stone' if i%2 else 'Rock',2)
    for i,(x,y,sz) in enumerate(((-3.3,.6,2.5),(-1.4,1.7,2.15),(1.9,1.8,2.4),(2.9,-.1,2.1),(.4,-1.4,1.8),(-2.3,-1.9,1.55))):
        plant('LivingCoral'+str(i),x,y,1.15,sz,'fan' if (i+variant)%3==0 else 'coral')
    for k in range(5):
        a=k*math.tau/5
        ball('AnemonePad',(1.25+math.cos(a)*.46,-2.3+math.sin(a)*.46,.56),(.47,.40,.46),'PinkCoral' if variant else 'PurpleCoral',2,True)
    plant('MarineFrond',-1.5,2.65,.8,3.9,'reed')
def small_decor(kind):
    if kind=='RiverPlant':
        cyl('GlazedPlanter',(0,0,.36),.70,.72,'Teal',16,bev=.10)
        cyl('PotRim',(0,0,.73),.81,.17,'Pearl',16,bev=.06)
        cyl('PotFill',(0,0,.78),.65,.07,'Sand',16,bev=.015)
        plant('PottedWaterPlant',0,0,.82,1.7,'reed')
    elif kind=='ReefCoral':
        rounded_block('CoralDisplayBase',(0,0,.16),(1.70,1.68,.32),.32,'Navy')
        rounded_block('CoralDisplayTop',(0,0,.35),(1.51,1.49,.16),.24,'SandLight')
        plant('DisplayCoral',0,0,.43,1.22,'coral');plant('DisplayFan',-.45,-.3,.43,.78,'fan')
    elif kind=='ViewingBench':
        rounded_block('SmallSeat',(0,0,.65),(1.96,.80,.16),.20,'Timber')
        rounded_block('SmallBack',(0,-.39,.98),(1.94,.16,.6),.07,'Pearl')
        for x in (-.62,.62):cube('BenchLeg',(x,0,.30),(.24,.55,.6),'DeepTeal',.06)
    elif kind=='GlowLamp':
        cyl('LampPod',(0,0,.38),.64,.76,'Navy',16,bev=.14)
        cyl('LampPost',(0,0,.99),.23,.58,'DeepTeal',12,bev=.05)
        ball('LuminousGlobe',(0,0,1.5),(.57,.57,.54),'CyanLight',2,True)
        cyl('LampCrown',(0,0,1.98),.36,.15,'Golden',12,bev=.05)
def visitor_cap():
    # Pure cosmetic accessory attachment model, head-top local origin.
    ball('SoftCapCrown',(0,0,.12),(.67,.65,.48),'Teal',2,True)
    rounded_block('CapBand',(0,0,.01),(1.29,1.22,.16),.33,'Navy')
    rounded_block('CapBill',(0,.70,.03),(.98,.60,.12),.22,'Golden')
    cube('CapPatch',(0,.64,.25),(.33,.10,.21),'Pearl',.06)
def visitor_sunhat():
    cyl('HatBrim',(0,0,.04),.94,.12,'SandLight',18,bev=.045)
    ball('HatCrown',(0,0,.24),(.62,.62,.51),'Cream',2,True)
    cyl('HatBand',(0,0,.11),.64,.15,'Coral',16,bev=.04)
def visitor_backpack():
    rounded_block('PackBody',(0,0,.62),(1.02,.58,1.27),.25,'Blue')
    rounded_block('FrontPocket',(0,.34,.48),(.82,.27,.59),.12,'Teal')
    rounded_block('PackFlap',(0,0,1.18),(1.07,.62,.27),.22,'Pearl')
    cube('PackBuckle',(0,.51,.73),(.21,.11,.27),'Golden',.055)
    for x in (-.37,.37):cube('PackStrap',(x,-.35,.65),(.16,.15,1.1),'Navy',.04)
def visitor_camera():
    rounded_block('CameraBody',(0,0,.30),(.63,.32,.46),.11,'Navy')
    cyl('CameraLens',(0,.26,.31),.22,.25,'DeepTeal',14,(math.pi/2,0,0),.055)
    cyl('LensGlass',(0,.40,.31),.15,.07,'Aqua',14,(math.pi/2,0,0),.025)
    cube('CameraShutter',(.20,.02,.56),(.14,.13,.08),'Golden',.02)
def visitor_vest():
    # Stylized open life-vest front pads: worn on real R15 rig, never replacement body.
    for x in (-.32,.32):
        rounded_block('VestPanel',(x,.16,.52),(.57,.35,1.04),.16,'Coral')
        cube('Reflector',(x,.37,.78),(.40,.07,.14),'Pearl',.035)
    cube('VestWaist',(0,.40,.19),(1.20,.11,.15),'Navy',.03)
    cube('VestBuckle',(0,.49,.19),(.21,.08,.21),'Golden',.03)

def fresh_log():
    # Rounded fallen log with taper, stylized end growth rings, and two branching roots.
    pts=[(-6.2,0,.85),(-3.3,.15,1.0),(0,0,1.25),(3.2,.10,1.42),(6.0,.35,1.36)]
    for j in range(len(pts)-1):
        rod('FallenTrunk',pts[j],pts[j+1],1.13-.12*j,'Timber',11)
    for x,r in ((-6.26,1.04),(6.05,.74)):
        cyl('CutEnd',(x,0,1.0 if x<0 else 1.36),r,.16,'Sand',14,(0,math.pi/2,0),.035)
        cyl('OldGrowthCore',(x+(-.1 if x<0 else .1),0,1.0 if x<0 else 1.36),r*.61,.06,'Cream',12,(0,math.pi/2,0),.015)
    rod('BranchA',(-2.4,.1,1.2),(-3.4,2.8,2.5),.42,'Timber',9)
    rod('BranchB',(1.3,.1,1.4),(2.7,-2.4,1.9),.45,'Timber',9)
    for j in range(4):plant('LogSprout'+str(j),-4.1+j*2.65,-.35,1.7,1.2,'reed')
def fresh_boulder():
    rng=random.Random(552)
    for j,(x,y,z,sc) in enumerate([(-2.4,.4,1.05,(2.6,2.0,1.6)),(1.1,-.7,1.42,(2.3,2.8,1.9)),(1.5,1.1,.58,(2.1,1.8,1.1)),(-.6,2.1,.5,(1.3,1.6,.8))]):
        o=ball('RoundedStone',(x,y,z),sc,'Rock' if j%2 else 'Stone',2);o.rotation_euler[2]=rng.uniform(-.8,.8)
    plant('BoulderSprouts',1.2,1.2,1.7,1.4,'reed')
def fresh_reeds():
    for j,(x,y,sc) in enumerate(((-1.6,.8,3.2),(0,-.55,3.7),(1.4,.8,2.6),(2.1,-.3,2.25))):
        plant('FreshReed'+str(j),x,y,0,sc,'reed')
    for x,y in ((-2.4,-1.1),(.2,.9),(1.8,1.0)):
        ball('BedPebble',(x,y,.18),(.54,.47,.28),'Stone',1)
def grotto_glow():
    for i,(x,y,h) in enumerate(((-1.7,.4,2.4),(0,-.5,3.5),(1.7,.7,2.1),(.8,1.6,1.45))):
        rod('LuminousStalk',(x,y,.0),(x+.15,y,h),.15,'Mint',8)
        ball('LuminousCap',(x+.15,y,h),(.59,.58,.29),'CyanLight',2)
        ball('CapSurface',(x+.15,y,h+.16),(.42,.42,.18),'Aqua',1)
        plant('GlowSprout'+str(i),x,y,0,1.3,'reed')
def sea_arch():
    for side in (-1,1):
        for j,(x,z,sc) in enumerate(((5.5,1.4,(2.75,2.0,2.4)),(4.6,4.55,(2.5,2.0,2.6)),(3.1,7.02,(2.65,1.85,2.1)))):
            ball('RoundedReefArch',(side*x,0,z),sc,'Stone' if j==2 else 'Rock',2)
        plant('ArchCoral'+str(side),side*6.2,.3,.3,2.2,'coral')
        plant('ArchFan'+str(side),side*4.8,-1.5,1.2,1.8,'fan')
    ball('CoralArchLintel',(0,.0,8.05),(4.7,2.1,1.8),'Stone',2)
    marker('SwimLane',(0,0,3.25),{'ClearWidth':5.4,'ClearHeight':5.0})
def sea_kelp():
    for j,(x,y,h) in enumerate(((-1.8,.4,4.6),(.3,-.3,6.1),(1.6,1.0,5.0),(2.25,-.3,3.45))):
        # Kelp blade geometry grouped by material, no per-blade runtime controller.
        plant('SeaKelp'+str(j),x,y,0,h,'reed')
    for x,y in ((-2,-.7),(.8,1.7),(2.0,-.4)):
        ball('SedimentBase',(x,y,.28),(.85,.68,.48),'Rock',1)
def research_marker():
    cube('StudyBase',(0,0,.22),(3.7,3.7,.44),'Rock',.18)
    cyl('StudyPole',(0,0,2.05),.28,3.8,'Navy',12,bev=.07)
    cube('StudyMarker',(0,0,3.5),(2.45,.9,1.48),'Blue',.20)
    cube('StudyMarkerFace',(0,.5,3.5),(1.98,.12,1.03),'Pearl',.10)
    cyl('BeaconTop',(0,0,4.52),.38,.28,'CyanLight',12,bev=.08)
    for x in (-1.12,1.12):cube('StudyStripe',(x,-.5,3.45),(.20,.10,.88),'Golden',.035)
    marker('SurveyVisualAnchor',(0,.66,3.5))

def palm_tree():
    # Elegant, chunky tropical coastal foliage. Root footprint ~3 studs, top 10–13.
    pts=[(0,0,0),(.1,0,1.7),(.38,.08,3.8),(.75,.15,6.2),(1.2,.15,9.0)]
    for i in range(len(pts)-1):rod('PalmTrunk',pts[i],pts[i+1],.55-i*.055,'Timber',11)
    for i in range(1,9):
        a=i*math.tau/9
        z=9.0*i/9
        x=(z/9)**1.4*1.2
        cyl('TrunkCollar',(x,.15,z),max(.36,.6-.024*z),.15,'Sand',11,bev=.03)
    x,y,z=pts[-1]
    for i in range(8):
        a=i*math.tau/8;dx=math.cos(a);dy=math.sin(a);tx=-dy;ty=dx
        tip=(x+dx*4.6,y+dy*4.6,z-1.45);mid=(x+dx*2.55,y+dy*2.55,z+.21)
        vs=[(x,y,z), (mid[0]+tx*.86,mid[1]+ty*.86,mid[2]), tip,(mid[0]-tx*.86,mid[1]-ty*.86,mid[2]),(mid[0],mid[1],mid[2]+.33)]
        mesh('PalmFrond',vs,[(0,1,4),(1,2,4),(2,3,4),(3,0,4),(0,3,2,1)],'GrassDark' if i%2 else 'Grass')
        rod('PalmStem',(x,y,z),tip,.065,'Moss',6)
    for i in range(3):
        a=i*math.tau/3
        ball('PalmFruit',(x+math.cos(a)*.47,y+math.sin(a)*.47,z-.38),(.32,.30,.36),'Sand',1)
def coastal_shrub():
    rng=random.Random(111)
    for i in range(7):
        a=i*math.tau/7
        ball('ShrubLeaf',(math.cos(a)*.76,math.sin(a)*.76,.78+rng.uniform(0,.25)),(.95,.87,.75),'GrassDark' if i%2 else 'Grass',2)
    ball('ShrubCrown',(0,0,1.25),(1.05,.90,.74),'Mint',2)
    for i in range(4):
        a=i*math.tau/4+.5
        ball('Blossom',(math.cos(a)*1.03,math.sin(a)*1.03,1.02),(.23,.23,.18),'Coral',1)
def promenade_lamp():
    cyl('LampBase',(0,0,.26),.54,.52,'Navy',12,bev=.10)
    cyl('LampMast',(0,0,2.45),.19,4.5,'DeepTeal',12,bev=.04)
    rod('LampArm',(0,0,4.56),(0,.78,5.25),.14,'DeepTeal',10)
    cube('LampShade',(0,.78,5.31),(1.14,1.14,.38),'Pearl',.17)
    cube('LampLens',(0,.78,5.03),(.79,.79,.24),'WarmLight',.07)
def promenade_bench():
    cube('BenchSeat',(0,0,.82),(5.1,1.60,.23),'Timber',.10)
    cube('BenchBack',(0,-.72,1.57),(5.10,.23,1.1),'Pearl',.10)
    for x in (-1.70,1.70):
        cube('BenchLeg',(x,0,.41),(.61,1.23,.78),'Navy',.075)
        rod('BenchBackBrace',(x,-.53,.67),(x,-.65,2.06),.10,'Navy',8)
        rod('BenchArm',(x,0,1.36),(x,-.64,1.36),.12,'DeepTeal',8)
def kiosk(label,accent):
    w,d=16,11
    cube('KioskFloor',(0,0,-.14),(w+1.2,d+1.1,.28),'Stone',.11)
    for x in (-7.1,7.1):cube('KioskSide',(x,-.6,3.3),(.75,d-1.2,6.6),'Pearl',.14)
    cube('KioskBack',(0,-5.0,3.3),(w-.6,.64,6.6),'Pearl',.14)
    cube('KioskRoof',(0,0,6.78),(w+.75,d+.75,.95),accent,.26)
    cube('KioskCrown',(0,0,7.32),(w-.3,d-.3,.26),'Pearl',.10)
    for x in (-7.0,7.0):
        cube('KioskCorner',(x,4.7,3.35),(.65,.65,6.7),'DeepTeal',.14)
        cube('KioskGlow',(x,4.85,5.65),(.26,.28,1.25),'WarmLight',.055)
    cube('KioskCounter',(0,3.38,1.10),(13.5,1.7,2.2),accent,.21)
    cube('KioskCountertop',(0,3.38,2.27),(14.0,1.95,.26),'Pearl',.10)
    # three information windows with generic visual symbols, not overly tiny text.
    for x in (-4.5,0,4.5):
        cube('KioskPanel',(x,-4.57,3.9),(3.85,.33,3.0),'Navy',.20)
        cube('KioskPanelInset',(x,-4.35,3.9),(3.52,.09,2.62),'Aqua',.09)
        for i in range(3):cube('KioskChartMark',(x,-4.26,4.58-i*.59),(2.6-i*.4,.07,.15),'Pearl',.02)
    pill_sign('KioskSign',label,0,5.46,6.55,12.0,1.2,'DeepTeal')
    marker('KioskInteract',(0,5.8,0))
def dock_segment():
    # Reusable 12x17 walkable pontoon; dedicated native collision slab.
    cube('FloatBody',(0,0,-.40),(12,17,.8),'DeepTeal',.18)
    cube('DeckTop',(0,0,.10),(11.9,16.9,.23),'Pearl',.06)
    for y in (-7.6,-3.8,0,3.8,7.6):
        cube('GripStripe',(0,y,.25),(10.8,.14,.055),'Teal',.016)
    for x in (-5.5,5.5):
        cube('FenderRail',(x,0,-.12),(.52,16.7,.66),'Navy',.12)
        for y in (-6.8,6.8):
            cyl('MoorBollard',(x,y,.47),.25,.66,'Golden',12,bev=.06)
    marker('DockSnapFront',(0,8.5,0));marker('DockSnapBack',(0,-8.5,0))
def decorative_buoy():
    cyl('BuoyBase',(0,0,.18),.89,.48,'Coral',14,bev=.16)
    cyl('BuoyBand',(0,0,.53),.72,.24,'Pearl',14,bev=.06)
    cyl('BuoyTop',(0,0,.77),.43,.32,'Coral',12,bev=.085)
    cyl('BuoyPole',(0,0,1.19),.09,.57,'DeepTeal',8,bev=.03)
    ball('BuoyLight',(0,0,1.49),(.19,.19,.20),'Golden',1)

ASSET_LIST={
 'FX_WaterCrest_A':(water_crest,'Original sculpted three-tone stylized broad water crest, animated locally.'),
 'FX_WaterSwirl_A':(water_swirl,'Original tapering three-tone stylized whirlpool arc.'),
 'FX_WaterSplash_A':(water_splash,'Original tapering curved splash spires for accepted actual surface events.'),
 'HabitatFloor_SunlitShelf':(lambda:floor_patch(156,128,'shelf'),'Broad fresh sunlit sand/grass ground and stylized dune ribbons.'),
 'HabitatFloor_Rootmaze':(lambda:floor_patch(144,144,'root'),'Moss/teal freshwater floor with faceted path patches.'),
 'HabitatFloor_DeepGrotto':(lambda:floor_patch(138,136,'deep'),'Luminous deep bowl ground with restrained blue/green stone.'),
 'HabitatFloor_SaltglassReach':(lambda:floor_patch(206,170,'salt'),'Bright reef sand and restrained broad color patches.'),
 'Habitat_ShelfGarden_A':(lambda:shelf_garden(0),'Grouped rounded freshwater stones and broad reed bed.'),
 'Habitat_ShelfGarden_B':(lambda:shelf_garden(1),'Variation with fallen driftwood and freshwater moss.'),
 'Habitat_RootBed_A':(root_bed,'Organic lower Rootmaze roots, moss, ferns and stump.'),
 'Habitat_RootOverhang_A':(root_overhang,'Large asymmetric root opening silhouette and forest plants.'),
 'Habitat_GrottoGarden_A':(grotto_garden,'Luminous deep rock cluster and organic mushroom-like fronds.'),
 'Habitat_ReefGarden_A':(lambda:reef_garden(0),'Dense diverse reef composition, broad coral fans and marine leaves.'),
 'Habitat_ReefGarden_B':(lambda:reef_garden(1),'Alternate branching reef cluster and rounded anemone cushion.'),
 'Decor_RiverPlant':(lambda:small_decor('RiverPlant'),'Purchased fresh botanical decor, footprint fits exact 1.15-stud socket radius.'),
 'Decor_ReefCoral':(lambda:small_decor('ReefCoral'),'Purchased coral showcase, distinct reef decoration.'),
 'Decor_ViewingBench':(lambda:small_decor('ViewingBench'),'Purchased small viewing seat, nonblocking decor footprint.'),
 'Decor_GlowLamp':(lambda:small_decor('GlowLamp'),'Purchased glowing exhibit accent, subtle emissive material.'),
 'VisitorAccessory_Cap':(visitor_cap,'Optional procedural head accessory; attached to verified genuine R15 template, not a replacement avatar.'),
 'VisitorAccessory_Sunhat':(visitor_sunhat,'Optional procedural rounded sunhat for genuine R15 rig.'),
 'VisitorAccessory_Backpack':(visitor_backpack,'Optional original teal daypack for R15 torso.'),
 'VisitorAccessory_Camera':(visitor_camera,'Optional compact fictional tourist camera, photo reaction prop.'),
 'VisitorAccessory_Vest':(visitor_vest,'Optional wearable rigid safety vest panels, actual R15 body underneath.'),
 'IslandPalm_A':(palm_tree,'Reusable stylized palm foliage, single material batches.'),
 'IslandShrub_A':(coastal_shrub,'Modular flowering coastal shrubs.'),
 'IslandLamp_A':(promenade_lamp,'Promenade lamp, static emissive lens.'),
 'IslandBench_A':(promenade_bench,'Sculpted shared social bench.'),
 'IslandResearchKiosk':(lambda:kiosk('RESEARCH','Teal'),'Walk-up research and survey board kiosk.'),
 'IslandServiceKiosk':(lambda:kiosk('SERVICES','Blue'),'Walk-up upgrade/build/supply service kiosk.'),
 'LaunchDockSegment':(dock_segment,'Reusable low-poly pontoon segment.'),
 'HarborBuoy_A':(decorative_buoy,'Reusable animated cosmetic harbor buoy.'),
 'StormglassIslandBase':(island_base,'Faceted island base with central promenade, landscaping and plot entry aprons.'),
 'AquariumPlotPad':(plot_pad,'Reusable 72x82 owner-independent plot foundation and nameplate.'),
 'AquaForgeHangar':(dock_hangar,'Open service gantry and console art with unobstructed launch center.'),
 'SaltglassGateArch':(gate_arch,'Visible salinity transition marker; cosmetic, no authoritative barrier in mesh.'),
 'AquariumTank_SmallFresh':(lambda:aquarium_tank('SmallFresh',8.1,5.0,5.7,'fresh'),'Small freshwater, one living specimen.'),
 'AquariumTank_MediumFresh':(lambda:aquarium_tank('MediumFresh',10.5,6.0,6.8,'fresh'),'Wide freshwater habitat tank, one living specimen.'),
 'AquariumTank_SaltReef':(lambda:aquarium_tank('SaltReef',10.5,6.0,6.8,'salt'),'Saltwater reef display tank with coral.'),
 'AquariumTank_RiverLong':(lambda:aquarium_tank('RiverLong',13.8,8.5,7.4,'fresh'),'Long freshwater preview tank.'),
 'AquariumTank_DeepDome':(lambda:aquarium_tank('DeepDome',14.2,9.0,8.9,'deep'),'Deep panorama tank preview.'),
 'AquariumTank_Apex':(lambda:aquarium_tank('Apex',19.8,28.2,11.2,'deep'),'Compact Apex signature exhibit bay, giant specimen visual scale constrained to tank.'),
 'MenuAquariumModel':(lambda:aquarium_tank('Showcase',20.0,11.0,12.3,'salt',True),'Title showcase replacement, four separately pivoted ambient fish miniatures and bubble nodes.'),
 'Decor_PottedWaterPlant':(decor_pack,'Optional per-plot simple decorative plant.'),
 'Habitat_FreshLog_A':(fresh_log,'Rounded fallen log and stylized branching cover.'),
 'Habitat_FreshBoulder_A':(fresh_boulder,'Reusable rounded rock bed.'),
 'Habitat_FreshReeds_A':(fresh_reeds,'Freshwater reeds and broad leaves.'),
 'Habitat_GrottoGlow_A':(grotto_glow,'Subtle luminous habitat cluster, no photoreal bioluminescence.'),
 'Habitat_SeaArch_A':(sea_arch,'Chunky open saltwater rock arch.'),
 'Habitat_SeaKelp_A':(sea_kelp,'Broad stylized marine kelp.'),
 'Habitat_ResearchMarker_A':(research_marker,'Small fictional survey marker, distinct from world gameplay authority.'),
 'Habitat_ReefHead_A':(rock_reef,'Saltglass Reach modular sculpted coral reef head.'),
 'Habitat_FreshRootArch_A':(fresh_root_arch,'Rootmaze landmark with actual open central navigation lane.'),
 'Habitat_GrottoArch_A':(grotto_arch,'Deep Grotto recognisable stone opening with modest luminous plants.')}
for rid,(w,d,a,label,doors) in ROOMS.items():
 ASSET_LIST['AquariumRoom_'+rid]=(lambda rid=rid:room(rid),label.title()+' modular room, open atrium, durable entrance/expansion sockets.')
 if rid!='StarterHall':ASSET_LIST['AquariumLocked_'+rid]=(lambda w=w,d=d,a=a,label=label:locked_pad(w,d,label,a),'Locked expansion socket preview with clean foundation and sign.')


LOD_KEYS=[key for key in ASSET_LIST if key.startswith(('AquariumRoom_','AquariumLocked_','AquariumTank_','Habitat_','HabitatFloor_','FX_')) or key in ('IslandPalm_A','IslandResearchKiosk','IslandServiceKiosk','AquaForgeHangar')]
for key in LOD_KEYS:
 fn,desc=ASSET_LIST[key]
 ASSET_LIST[key+'_LOD1']=(fn,desc+' Mobile/distant low-detail geometry variant, same attachment origin.')
def import_asset(name,pos=(0,0,0),yaw=0,scale=1):
 before=set(bpy.data.objects);bpy.ops.import_scene.gltf(filepath=str(OUT/(name+'.glb')));new=[o for o in bpy.data.objects if o not in before];root=bpy.data.objects.new(name+'_PreviewRoot',None);bpy.context.collection.objects.link(root)
 for o in new:
  if o.parent is None:o.parent=root
 root.location=pos;root.rotation_euler[2]=yaw;root.scale=(scale,)*3
 return root

def setup_render(camera,target,lens=48,res=(1400,900),ortho=None):
 scene=bpy.context.scene;scene.render.engine='CYCLES';scene.cycles.samples=56;scene.cycles.use_denoising=False;scene.cycles.max_bounces=6;scene.cycles.transparent_max_bounces=10
 scene.render.resolution_x,scene.render.resolution_y=res;scene.render.resolution_percentage=100
 scene.world.use_nodes=True;scene.world.node_tree.nodes['Background'].inputs[0].default_value=(.21,.30,.38,1);scene.world.node_tree.nodes['Background'].inputs[1].default_value=.8
 scene.view_settings.view_transform='AgX';scene.view_settings.look='AgX - Medium High Contrast';scene.render.image_settings.file_format='PNG'
 bpy.ops.object.camera_add(location=camera);cam=bpy.context.object;cam.rotation_euler=(Vector(target)-cam.location).to_track_quat('-Z','Y').to_euler();cam.data.lens=lens;scene.camera=cam
 if ortho:cam.data.type='ORTHO';cam.data.ortho_scale=ortho
 bpy.ops.object.light_add(type='SUN',location=(0,0,40));sun=bpy.context.object;sun.data.energy=2.6;sun.rotation_euler=(.40,-.52,-.5);sun.data.angle=.20
 # soft fill for closeups; extent scaled to subject
 bpy.ops.object.light_add(type='AREA',location=(52,-34,70));area=bpy.context.object;area.data.energy=2300;area.data.shape='DISK';area.data.size=35;area.rotation_euler=(Vector(target)-area.location).to_track_quat('-Z','Y').to_euler()

def render(name):
 bpy.context.scene.render.filepath=str(PRE/(name+'.png'));bpy.ops.render.render(write_still=True)

ROOM_POS={'StarterHall':(0,19),'ReefWing':(-24,19),'BrineGallery':(24,19),'RiverGallery':(-22.5,-15),'DeepDome':(22.5,-15),'ApexHall':(0,-15)}

def starter_preview(full=False):
 import_asset('AquariumPlotPad')
 for room_name,(x,y) in ROOM_POS.items():
  unlocked=room_name=='StarterHall' or (full and room_name in ('BrineGallery','ReefWing','ApexHall'))
  import_asset(('AquariumRoom_' if unlocked else 'AquariumLocked_')+room_name,(x,y,.24))
 import_asset('AquariumTank_SmallFresh',(-8.8,19-6.2,.36),yaw=-math.pi/2)
 import_asset('AquariumTank_SmallFresh',(8.8,19-6.2,.36),yaw=math.pi/2)
 if full:
  for p in ((-24,19-7.5,.36),(-24,19+7.5,.36)):
   import_asset('AquariumTank_MediumFresh',p,yaw=-math.pi/2)
  for p in ((24,19-7.5,.36),(24,19+7.5,.36)):
   import_asset('AquariumTank_SaltReef',p,yaw=math.pi/2)
  import_asset('AquariumTank_Apex',(0,-15-3.2,.36))

def render_proofs():
 reset();import_asset('MenuAquariumModel');cube('StudioGround',(0,0,-.14),(80,80,.25),'Stone',.01);setup_render((25,38,22),(0,0,5.8),52,(1400,900));render('MenuAquariumModel_Beauty')
 reset();starter_preview();cube('StudioGround',(0,0,-.38),(96,96,.40),'Stone',.01);setup_render((42,64,56),(0,19,2),50,(1400,900),ortho=44);render('StarterHall_Exterior')
 reset();starter_preview();setup_render((0,32.1,6.05),(0,10.25,3.3),31,(1400,900));render('StarterHall_PlayerView')
 reset();starter_preview(True);cube('StudioGround',(0,0,-.38),(96,96,.40),'Stone',.01);setup_render((75,65,96),(0,0,1.5),49,(1400,1000),ortho=104);render('AquariumPlot_Expanded')
 reset();import_asset('StormglassIslandBase',(0,0,0));
 # Six individually positioned slots. Each source modular asset instance is kept as proof clone, not one baked island with housing.
 for row in (-1,1):
  for i in range(3):
   px=(i-1)*78;py=row*58.0; yaw=0 if row==-1 else math.pi
   root=bpy.data.objects.new('PlotPreview_%d_%d'%(row,i),None);bpy.context.collection.objects.link(root);root.location=(px,py,.1);root.rotation_euler[2]=yaw
   import_asset('AquariumPlotPad').parent=root
   for room_name,(x,y) in ROOM_POS.items():
    unlocked=room_name=='StarterHall' or (i==1 and row==-1 and room_name in ('ReefWing','BrineGallery','ApexHall'))
    rr=import_asset(('AquariumRoom_' if unlocked else 'AquariumLocked_')+room_name,(x,y,.24));rr.parent=root
   for x in (-8.8,8.8):
    tt=import_asset('AquariumTank_SmallFresh',(x,19-6.2,.36),yaw=(-math.pi/2 if x<0 else math.pi/2));tt.parent=root
 import_asset('AquaForgeHangar',(146,0,.05),yaw=math.pi/2)
 import_asset('IslandResearchKiosk',(-120,9.0,.15),yaw=-math.pi/2)
 import_asset('IslandServiceKiosk',(-120,-9.0,.15),yaw=-math.pi/2)
 for i,x in enumerate((-112,-78,-39,0,39,78,112)):
  for yy in (-102,102):
   import_asset('IslandPalm_A',(x,yy,.07),yaw=.65*i,scale=.90+(i%3)*.10)
   import_asset('IslandShrub_A',(x+3.0,yy+(-2 if yy>0 else 2),.08),scale=1.2)
 for x in (-102,-64,-25,25,64,102):
  for yy in (-11.8,11.8):
   import_asset('IslandLamp_A',(x,yy,.12),yaw=(0 if yy<0 else math.pi))
 for yy in (-8.4,8.4):
  import_asset('IslandBench_A',(-104,yy,.17),yaw=(0 if yy<0 else math.pi))
 for i in range(4):
  import_asset('LaunchDockSegment',(172+i*12,0,-.6),yaw=math.pi/2)
 for yy in (-12,12):
  for x in (182,202):import_asset('HarborBuoy_A',(x,yy,-1.2))

 cube('LaunchPeninsula',(149,0,-.23),(40,36,.65),'Stone',.20)
 cube('LaunchApproach',(132,0,.04),(26,19,.19),'Pearl',.05)
 # Water as single calm stage only. Actual gameplay uses region/depth presentation.
 cube('WaterStage',(0,0,-1.4),(480,330,.16),'Aqua',.01)
 setup_render((162,201,264),(6,0,0),45,(1700,1150),ortho=356);render('StormglassDock_SixPlotOverview')

if __name__=='__main__':
 args=sys.argv[sys.argv.index('--')+1:] if '--' in sys.argv else ['all'];mode=args[0] if args else 'all'
 if mode not in ('renders','menu_render','starter_render','apex_render','island_render'):
  old=OUT/'asset_manifest.json'
  if old.exists():ASSETS.update(json.loads(old.read_text()).get('Assets',{}))
  keys=list(ASSET_LIST) if mode in ('all','all_assets') else ([k for k in ASSET_LIST if k.endswith('_LOD1')] if mode=='lods' else args)
  for key in keys:
   fn,desc=ASSET_LIST[key];export(key,fn,desc)
  data={'Version':'1.2','Authoring':'Procedural Blender 4.3; no external imagery, no unverified upload IDs','Coordinates':'Blender +Z up, +Y front; glTF +Y up, -Z front; all model origins at local floor.','Assets':ASSETS}
  old.write_text(json.dumps(data,indent=2)+'\n')
 if mode in ('all','renders'):render_proofs()
 if mode=='starter_render':
  reset();starter_preview();cube('StudioGround',(0,0,-.38),(96,96,.40),'Stone',.01);setup_render((42,64,56),(0,19,2),50,(1400,900),ortho=44);render('StarterHall_Exterior')
  reset();starter_preview();setup_render((0,32.1,6.05),(0,10.25,3.3),31,(1400,900));render('StarterHall_PlayerView')
 if mode=='apex_render':
  reset();import_asset('AquariumRoom_ApexHall');import_asset('AquariumTank_Apex',(0,-3.2,.12));cube('StudioGround',(0,0,-.35),(80,80,.3),'Stone',.01);setup_render((28,38,28),(0,-3.2,4.5),42,(1400,950),ortho=45);render('ApexHall_Beauty')
 if mode=='menu_render':
  reset();import_asset('MenuAquariumModel');cube('StudioGround',(0,0,-.14),(80,80,.25),'Stone',.01);setup_render((25,38,22),(0,0,5.8),52,(1400,900));render('MenuAquariumModel_Beauty')
