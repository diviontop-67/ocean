"""Original Tempest Tide structural landmarks. Blender 4.x, source +X right,+Y north,+Z up.
One canonical template origin at floor; Blender→world (x,z,-y).
No aquarium models, no gameplay/physics writes. Exact collision envelopes retained."""
import bpy, math, random, pathlib, json, os
from mathutils import Vector
from collections import defaultdict
from mathutils.noise import noise_vector
BASE=pathlib.Path(__file__).resolve().parents[1]
ASSETS=BASE/'assets'; PREV=BASE/'previews'; RP=BASE/'reports'
SEED=6819
M={}; ATLAS={}; LOD=0; tile_names=['Basalt','Slate','Sandstone','Silt','Fossil','Root','Moss','Navy','Steel','Copper','Orange','Pearl','Timber','Rubber','Gold','Glass']
colors={
'Basalt':(.125,.185,.20),'Slate':(.29,.36,.35),'Sandstone':(.45,.43,.30),'Silt':(.26,.30,.24),'Fossil':(.59,.53,.39),'Root':(.28,.22,.13),'Moss':(.24,.36,.19),'Navy':(.052,.095,.13),'Steel':(.28,.35,.36),'Copper':(.35,.25,.13),'Orange':(.76,.32,.095),'Pearl':(.71,.70,.58),'Timber':(.35,.26,.16),'Rubber':(.035,.057,.064),'Gold':(.66,.47,.18),'Glass':(.055,.23,.28)}
def mat(name, color, metal=0, rough=.55, glow=0):
 m=bpy.data.materials.get(name) or bpy.data.materials.new(name);m.use_nodes=True;p=m.node_tree.nodes.get('Principled BSDF')
 p.inputs['Base Color'].default_value=(*color,1);p.inputs['Metallic'].default_value=metal;p.inputs['Roughness'].default_value=rough
 if glow:p.inputs['Emission Color'].default_value=(*color,1);p.inputs['Emission Strength'].default_value=glow
 m.diffuse_color=(*color,1);return m
def atlas():
 import numpy as np
 # Original seeded multiscale texture, 16 cells, each cell has 8px gutter.
 n=1024;t=256;rng=np.random.default_rng(SEED);img=np.ones((n,n,4),dtype=np.float32);rough=np.ones_like(img);normal=np.ones_like(img)
 def smooth(k):
  a=rng.normal(0,1,(k,k)); yy=np.linspace(0,k-1,t);xx=yy; yi=yy.astype(int);xf=xx-xx.astype(int);yf=yy-yi;xi=xx.astype(int)
  a0=a[yi[:,None],xi[None,:]];a1=a[yi[:,None],np.minimum(xi+1,k-1)[None,:]];a2=a[np.minimum(yi+1,k-1)[:,None],xi[None,:]];a3=a[np.minimum(yi+1,k-1)[:,None],np.minimum(xi+1,k-1)[None,:]]
  return (a0*(1-xf)+a1*xf)*(1-yf[:,None])+(a2*(1-xf)+a3*xf)*yf[:,None]
 for i,key in enumerate(tile_names):
  row,col=divmod(i,4);co=np.array(colors[key]);a=smooth(6)*.13+smooth(20)*.085+smooth(62)*.043+rng.normal(0,.017,(t,t))
  ys,xs=np.mgrid[:t,:t]
  if key in ('Basalt','Slate','Sandstone','Fossil','Silt'):a+=.09*np.sin(ys*.18+np.sin(xs*.025)*1.3)+.024*np.sin(ys*.91+xs*.07)
  if key in ('Root','Timber'):a+=.12*np.sin(xs*.19+np.sin(ys*.02)*1.5)+.055*np.sin(xs*.62+ys*.02)
  if key in ('Steel','Gold','Copper','Navy','Orange','Pearl'):a+=.022*np.sin(ys*1.5)+.035*np.maximum(0,smooth(17)-.4)
  if key=='Rubber':a*=.50
  if key=='Glass':a*=.35
  pix=np.clip(co[None,None,:]*(1+a[:,:,None]),0,1);img[row*t:(row+1)*t,col*t:(col+1)*t,:3]=pix
  rr=.85 if key in ('Basalt','Slate','Sandstone','Silt','Root','Moss','Fossil','Timber','Rubber') else .42 if key in ('Navy','Orange','Pearl') else .29
  rough[row*t:(row+1)*t,col*t:(col+1)*t,:3]=np.clip(rr+a[:,:,None]*.16,0.08,.98)
  # Gentle height-derived tangent normal, use only small strength.
  dy,dx=np.gradient(a);nv=np.stack((-dx*.65,-dy*.65,np.ones_like(a)),axis=-1);nv/=np.linalg.norm(nv,axis=-1,keepdims=True)
  normal[row*t:(row+1)*t,col*t:(col+1)*t,:3]=nv*.5+.5
 def make_image(label,data,space):
  im=bpy.data.images.new(label,width=n,height=n,alpha=False);im.colorspace_settings.name=space;im.pixels.foreach_set(data.ravel());im.update()
  im.filepath_raw=str(ASSETS/(label+'.png'));im.file_format='PNG';im.save();im.pack();return im
 a=make_image('Landmarks_Atlas_BaseColor',img,'sRGB');rr=make_image('Landmarks_Atlas_Roughness',rough,'Non-Color');nn=make_image('Landmarks_Atlas_Normal',normal,'Non-Color')
 m=mat('Landmark_Atlas',(.5,.5,.5),0,.72);n=m.node_tree.nodes;l=m.node_tree.links;p=n.get('Principled BSDF');uv=n.new('ShaderNodeUVMap');uv.uv_map='UVMap'
 for im,role in ((a,'Base Color'),(rr,'Roughness')):
  tex=n.new('ShaderNodeTexImage');tex.image=im;tex.extension='EXTEND';l.new(uv.outputs['UV'],tex.inputs['Vector']);l.new(tex.outputs['Color'],p.inputs[role])
 tex=n.new('ShaderNodeTexImage');tex.image=nn;tex.extension='EXTEND';l.new(uv.outputs['UV'],tex.inputs['Vector']);nm=n.new('ShaderNodeNormalMap');nm.inputs['Strength'].default_value=.32;l.new(tex.outputs['Color'],nm.inputs['Color']);l.new(nm.outputs['Normal'],p.inputs['Normal'])
 M.update(Atlas=m,Glow=mat('Survey_Glow',(.04,.58,.65),.05,.25,2.3),Warm=mat('Navigation_Amber',(.87,.43,.07),.0,.3,1.7),Dark=mat('Glazing',(.018,.09,.13),.40,.18),White=mat('Lettering',(.72,.75,.65),0,.5))
def clear():
 bpy.ops.object.select_all(action='SELECT');bpy.ops.object.delete(use_global=False)
def uv(obj,key):
 obj['TT_Surface']=key
 if key in M and key!='Atlas':obj.data.materials.append(M[key]);return
 obj.data.materials.append(M['Atlas'])
 i=tile_names.index(key);row,col=divmod(i,4)
 uv=obj.data.uv_layers.new(name='UVMap') if not obj.data.uv_layers else obj.data.uv_layers.active
 vs=[v.co.copy() for v in obj.data.vertices]
 lo=[min(v[k] for v in vs) for k in range(3)];hi=[max(v[k] for v in vs) for k in range(3)]
 for poly in obj.data.polygons:
  ax=max(range(3),key=lambda k:abs(poly.normal[k]));axes=[k for k in range(3) if k!=ax]
  for idx in poly.loop_indices:
   p=vs[obj.data.loops[idx].vertex_index];a,b=[(p[k]-lo[k])/max(hi[k]-lo[k],1e-5) for k in axes]
   uv.data[idx].uv=((col+.04+a*.92)/4,(row+.04+b*.92)/4)
def mesh(name,v,f,key):
 me=bpy.data.meshes.new(name);me.from_pydata(v,[],f);me.update();o=bpy.data.objects.new(name,me);bpy.context.collection.objects.link(o);uv(o,key);return o
def apply_bevel(o,amount,segments=2):
 if amount>0:
  bpy.context.view_layer.objects.active=o;mod=o.modifiers.new('Worn_bevel','BEVEL');mod.width=amount;mod.segments=1 if LOD else segments;mod.affect='EDGES'
  try:bpy.ops.object.modifier_apply(modifier=mod.name)
  except:pass
 return o
def box(name,pos,size,key,bev=.05,rot=(0,0,0)):
 bpy.ops.mesh.primitive_cube_add(size=1,location=pos,rotation=rot);o=bpy.context.object;o.name=name;o.dimensions=size;bpy.ops.object.transform_apply(location=False,rotation=False,scale=True)
 apply_bevel(o,bev);uv(o,key);return o
def cylinder(name,pos,rad,depth,key,n=16,rot=(0,0,0)):
 bpy.ops.mesh.primitive_cylinder_add(vertices=n,radius=rad,depth=depth,location=pos,rotation=rot);o=bpy.context.object;o.name=name;uv(o,key)
 for f in o.data.polygons:f.use_smooth=len(f.vertices)==4
 return o
def tube(name,points,radii,key,n=10,twist=0,rough=.05):
 pts=[Vector(p) for p in points];v=[];faces=[]
 for i,p in enumerate(pts):
  tangent=(pts[min(i+1,len(pts)-1)]-pts[max(0,i-1)]).normalized();ref=Vector((0,0,1)) if abs(tangent.z)<.9 else Vector((0,1,0));a=tangent.cross(ref).normalized();b=tangent.cross(a).normalized()
  for j in range(n):
   t=j*math.tau/n;rr=radii[i]*(1+rough*math.sin(j*2.17+i*.71));v.append(tuple(p+rr*(a*math.cos(t+i*twist)+b*math.sin(t+i*twist))))
 for i in range(len(pts)-1):
  for j in range(n):faces.append((i*n+j,i*n+(j+1)%n,(i+1)*n+(j+1)%n,(i+1)*n+j))
 faces.extend([tuple(range(n-1,-1,-1)),tuple((len(pts)-1)*n+j for j in range(n))])
 o=mesh(name,v,faces,key)
 for p in o.data.polygons:p.use_smooth=len(p.vertices)==4
 return o
def bar(name,a,b,r,key,n=12):
 return tube(name,[a,b],[r,r],key,n,rough=0)
def stone(name,pos,size,key,seed,n=9):
 # Layered eroded solid, irregular flattened strata rather than repeated spheres.
 rng=random.Random(seed);cx,cy,cz=pos;sx,sy,sz=size;vs=[];faces=[]
 for k,(z,rr) in enumerate([(-.5,.83),(-.37,1),(-.02,.98),(.30,.89),(.5,.57)]):
  spin=rng.uniform(-.15,.15)
  for j in range(n):
   q=j*math.tau/n+spin;r=rr*rng.uniform(.84,1.04)
   vs.append((cx+sx*.5*r*math.cos(q),cy+sy*.5*r*math.sin(q),cz+sz*(z+rng.uniform(-.034,.034))))
 for k in range(4):
  for j in range(n):faces.append((k*n+j,k*n+(j+1)%n,(k+1)*n+(j+1)%n,(k+1)*n+j))
 faces.extend([tuple(range(n-1,-1,-1)),tuple(4*n+j for j in range(n))])
 return mesh(name,vs,faces,key)
def torus_ring(name,p,axis,radius,thick,key,n=28,segments=8):
 axis=Vector(axis).normalized();a=axis.cross(Vector((0,0,1)) if abs(axis.z)<.9 else Vector((0,1,0))).normalized();b=axis.cross(a)
 pts=[tuple(Vector(p)+(a*math.cos(i*math.tau/n)+b*math.sin(i*math.tau/n))*radius)for i in range(n+1)]
 return tube(name,pts,[thick]*len(pts),key,segments,rough=0)
def marker(name,p,attrs=None):
 o=bpy.data.objects.new(name,None);bpy.context.collection.objects.link(o);o.location=p;o.empty_display_size=.35
 for k,v in (attrs or {}).items():o[k]=v
 return o
def legacy_arch(w,tall,kind='root',lod=0):
 # Actual solid legs and lintel remain inside canonical proxy envelopes:
 # leg centers ±w, width≤3.2, depth≤3.7, y/z vertical 0..tall*.92.
 # Lintel width≤2w+1 and vertical center=tall, height≤2.2.
 initial=set(bpy.context.scene.objects)
 rng=random.Random(40+w*51+tall)
 layer=4 if lod else 7
 for side in [-1,1]:
  # Continuous eroded monolith beneath staggered relief layers keeps the
  # silhouette structural rather than a pile of floating beads.
  core_pts=[(side*w+.13*math.sin(j*1.3),.07*math.cos(j*.83),.12+j*(tall*.9/12))for j in range(13)]
  tube('Continuous_Weathered_Monolith',core_pts,[1.31+.12*math.sin(j*1.9)for j in range(13)],'Basalt' if kind!='root' else 'Root',10 if lod else 14,rough=.045)
  for i in range(layer):
   z=(i+.5)*tall*.92/layer;h=tall*.92/layer*1.04
   key=['Basalt','Slate','Sandstone'][i%3] if kind!='root' else ('Root' if i%2==0 else 'Slate')
   stone('Eroded_Leg_Stratum',(side*w+rng.uniform(-.14,.14),rng.uniform(-.15,.15),z),(2.85,3.34,h),key,900+i+side*22,8 if lod else 11)
   if not lod:
    # Eroded relief strips on outward/back surface, all in proxy width/depth.
    for j in range(2):
     cx=side*w+rng.uniform(-.35,.35);cy=(1 if j else -1)*1.42
     stone('Shale_Spall',(cx,cy,z+.1*h),(.93,.37,h*.48),'Slate' if i%2 else 'Silt',i*70+j+side*9,7)
  if kind=='root':
   for i in range(2 if lod else 5):
    ang=i*math.tau/(2 if lod else 5);pts=[]
    for j in range(11):
     z=.1+j*(tall*.90/10);a=ang+j*.29*side;pts.append((side*w+.95*math.cos(a),.93*math.sin(a),z))
    tube('Ancient_Wrapped_Root',pts,[.22+.05*math.sin(j*.3) for j in range(11)],'Root',6 if lod else 9,rough=.1)
  else:
   for j in range(3 if lod else 7):
    z=.65+(j%3)*.54;stone('Submerged_Mineral_Fragment',(side*(w+.35*math.sin(j*2)),.80*math.cos(j*1.7),z),(.82,.76,.66),'Fossil',j*52+side,7)
  # Old carved flutes and inset emblem on front, never intrude open route.
  if kind=='grotto':
   for j in range(1 if lod else 3):
    x=side*w+(j-1)*.48;bar('Weathered_Pilaster_Groove',(x,1.49,2),(x,1.49,tall*.79),.09,'Basalt',6)
 # Exact proxy cap on outward relief. Do not make visible rock protrude
 # where the authoritative box is air; the top structure follows after.
 for ob in [x for x in bpy.context.scene.objects if x not in initial and x.type=='MESH']:
  mw=ob.matrix_world;inv=mw.inverted()
  for v0 in ob.data.vertices:
   p=mw@v0.co;side=1 if p.x>=0 else -1;p.x=max(side*w-1.595,min(side*w+1.595,p.x));p.y=max(-1.845,min(1.845,p.y));p.z=min(tall*.92,p.z);v0.co=inv@p
  ob.data.update()
 # A continuous worn stone/wood crown supports irregular visible masonry.
 box('Continuous_Crown_Core',(0,0,tall),(2*w+.74,2.75,1.74),'Root' if kind=='root' else 'Basalt',.22)
 count=6 if lod else 12
 for i in range(count):
  x=-w-.36+(i+.5)*(2*w+.72)/count
  h=1.70+.17*math.sin(i*2.1)
  stone('Crown_Keystone' if i==count//2 else 'Weathered_Lintel',(x,.02,tall+.05),(2*(w+.36)/count*.98,3.2,h),'Sandstone' if kind=='grotto' else ('Root' if kind=='root' else 'Slate'),i+998,9)
 if kind=='root':
  for s in [-1,1]:
   pts=[(-w+j*2*w/16,.85*s+.15*math.sin(j),tall+.32+.25*math.sin(j*.61+s))for j in range(17)]
   tube('Crown_Woven_Root',pts,[.35 if lod else .4]*len(pts),'Root',7 if lod else 10,rough=.09)
 else:
  if kind=='grotto':
   # Deliberate stonework: two shallow continuous friezes, inset ancient relief.
   for sy in [-1,1]:
    for zz in [tall-.49,tall+.50]:
     box('Worn_Frieze',(0,sy*1.52,zz),(2*w-.50,.20,.17),'Sandstone',.045)
   # inset carved relic center profile, actual old broken symbol on solid lintel.
   torus_ring('Sunken_Seal',(0,1.48,tall+.1),(0,1,0),.60,.085,'Gold',18 if lod else 28,5)
   if not lod:
    for a in range(6):
     q=a*math.tau/6;bar('Seal_Ray',(math.cos(q)*.45,1.54,tall+.1+math.sin(q)*.45),(math.cos(q)*.73,1.54,tall+.1+math.sin(q)*.73),.04,'Fossil',6)
 # Existing overhang descriptor VisualHeight 8.5 source units is
 # retained exactly so ambient school avoidance is not weakened.
 if kind=='root' and tall==8:
  for ob in [x for x in bpy.context.scene.objects if x not in initial and x.type=='MESH']:
   mw=ob.matrix_world;inv=mw.inverted()
   for v0 in ob.data.vertices:
    p=mw@v0.co;p.z=min(8.50,p.z);v0.co=inv@p
   ob.data.update()
 marker('GrottoEntrance' if kind=='grotto'else 'SwimLane',(0,0,tall*.43),{'ClearWidth':2*w-3.2,'ClearHeight':tall-1.1})
def arch(w,tall,kind='root',lod=0):
 import sys
 sys.path.insert(0,str(BASE/'source'))
 import portal_refit
 portal_refit.build(w,tall,kind,lod,sys.modules[__name__])

def log(lod):
 # Bounded real canonical log proxy x±6, depth±1.15, height approx [0.05,2.15].
 pts=[(-5.75+j*11.5/12,.09*math.sin(j*.68),1.10+.08*math.cos(j*.47))for j in range(13)]
 tube('Waterlogged_Heartwood',pts,[.88+.08*math.sin(j*.6)for j in range(13)],'Root',10 if lod else 18,rough=.08)
 for k in range(4 if lod else 11):
  a=k*math.tau/(4 if lod else 11);p=[(x,.83*math.cos(a+j*.04),z+.83*math.sin(a+j*.04)) for j,(x,y,z) in enumerate(pts)]
  tube('Split_Bark_Ridge',p,[.08]*len(p),'Timber',6,rough=.1)
 for s in [-1,1]:
  for r in (.28,.53,.75):torus_ring('Growth_Ring',(s*5.79,0,1.10),(1,0,0),r,.028,'Fossil',18,5)
def research(lod):
 box('Research_Pedestal',(0,0,.23),(3.65,3.65,.46),'Basalt',.17)
 for x in [-1.17,1.17]:
  for y in [-1.17,1.17]:box('Footing',(x,y,.54),(.54,.54,.20),'Steel',.05)
 cylinder('Survey_Stand',(0,0,2.0),.31,3.45,'Navy',12);cylinder('Base_Collar',(0,0,.65),.53,.40,'Copper',12)
 box('Pressure_Case',(0,0,3.48),(2.45,1.0,1.55),'Orange',.18)
 box('Inset_Instrument',(0,.54,3.48),(2.04,.10,1.12),'Navy',.08)
 box('Survey_Indicator',(0,.61,3.63),(1.18,.10,.44),'Glow',.06)
 for x in [-.73,.73]:
  for z in [3.11,3.88]:cylinder('Retainer',(x,.62,z),.065,.11,'Steel',8,rot=(math.pi/2,0,0))
 cylinder('Status_Light',(0,0,4.43),.29,.25,'Glow',12);cylinder('Light_Top',(0,0,4.61),.33,.10,'Navy',12)
 for z in [1.28,1.63]:cylinder('High_Visibility_Band',(0,0,z),.325,.21,'Pearl',12)
 marker('SurveyVisualAnchor',(0,.66,3.50))
def gate(lod):
 # Pillars and lintel exact proxy occupied area; 26.1-stud unscaled inner width.
 for x in [-15,15]:
  box('Gate_Pillar_Core',(x,0,8.3),(3.82,4.42,16.56),'Navy',.30)
  box('Subsea_Armor_Outer',(x,0,.70),(3.86,4.50,1.4),'Steel',.23)
  for i in range(3 if lod else 6):
   z=1.96+i*(12.4/(2 if lod else 5))
   
   for face in [-1,1]:box('Gantry_Cladding',(x,face*2.18,z),(2.94,.20,1.51 if lod else 1.24),'Orange',.09)
   for side in [-1,1]:
    if not lod:
     for xx in [-.99,.99]:cylinder('Flush_Fastener',(x+xx,side*2.31,z),.095,.08,'Steel',8,rot=(math.pi/2,0,0))
   if i%2==0:
    for face in [-1,1]:box('Gate_Track_Indicator',(x,face*2.30,z),(.92,.085,.17),'Glow',.03)
  for s in [-1,1]:box('Reinforcing_Rib',(x+s*1.52,0,8.3),(.32,4.45,14.8),'Steel',.06)
 box('Gate_Lintel',(0,0,17.30),(33.3,5.08,2.00),'Steel',.32)
 for face in [-1,1]:box('Channel_Sign_Back',(0,face*2.57,17.3),(15.5,.19,1.36),'Navy',.08)
 for x in [-13.5,13.5]:
  for face in [-1,1]:
   box('Lintel_Hazard_Panel',(x,face*2.58,17.3),(4.5,.14,.74),'Orange',.07)
   for i in range(2):box('Navigation_Light',(x,face*2.68,17.1+i*.35),(2.5,.08,.13),'Glow',.02)
 # Convert text to an actual mesh, no font dependence in export.
 label('SALTGLASS  /  REACH',(0,2.69,17.26),.84,12.8,'White')
 label('STORMGLASS BASIN',(0,-2.69,17.26),.84,12.8,'White',-1)
 marker('GateCenter',(0,0,8));marker('GateEntry',(0,4.5,8));marker('GateExit',(0,-4.5,8))
def label(text,pos,size,maxw,key,face=1):
 bpy.ops.object.text_add(location=pos,rotation=(math.pi/2,0,math.pi if face>0 else 0));o=bpy.context.object;o.name='Engraved_'+text.replace(' ','_');o.data.body=text;o.data.align_x='CENTER';o.data.align_y='CENTER';o.data.size=size;o.data.extrude=.006
 bpy.context.view_layer.update()
 if o.dimensions.x>maxw:o.scale.x*=maxw/o.dimensions.x
 bpy.ops.object.convert(target='MESH');o=bpy.context.object;uv(o,key);return o
def dock(lod):
 box('Pontoon_Closed_Core',(0,0,-.40),(12,17,.8),'Navy',.17)
 box('Deck_Heavy_Rim',(0,0,.07),(11.9,16.9,.22),'Steel',.10)
 for j in range(9 if lod else 19):
  y=-8.08+(j+.5)*16.16/(9 if lod else 19)
  box('Deck_Panel',(0,y,.20),(11.1,16.16/(9 if lod else 19)-.025,.06),'Timber',.025)
 for s in [-1,1]:
  x=s*5.68
  box('Deck_Edge',(x,0,.14),(.33,16.65,.16),'Orange',.055)
  for y in [-6.80,6.80]:
   cylinder('Mooring_Stanchion',(x,y,.43),.22,.55,'Steel',12)
   cylinder('Rounded_Mooring_Cap',(x,y,.71),.32,.13,'Steel',12)
  for y in [-6.3,-2.1,2.1,6.3]:
   box('Ribbed_Fender',(x, y,-.25),(.58,2.95,.62),'Rubber',.10)
 marker('DockSnapFront',(0,8.5,0));marker('DockSnapBack',(0,-8.5,0))
def hangar(lod):
 # Exact open architectural corridor. No closure across BoardingPoint.
 box('LaunchFoundation',(0,0,-.28),(28,25,.56),'Steel',.13)
 box('LaunchDeck',(0,0,.045),(27.4,24.4,.10),'Pearl',.025)
 for x in [-11.7,11.7]:
  for y in [-7.4,5.7]:
   box('Gantry_Pylon',(x,y,4.2),(1.8,1.8,8.4),'Navy',.22)
   box('Armor_Foot',(x,y,.50),(2.50,2.50,1.0),'Steel',.14)
   box('Safety_Orange_Cladding',(x,y+(.91 if y>0 else -.91),4.0),(1.38,.12,6.5),'Orange',.075)
   for z in [2.15,5.0,7.15]:
    box('Cladding_Retainer',(x,y,z),(1.9,1.9,.19),'Steel',.08)
  box('Overhead_Longitudinal',(x,-.85,9.05),(1.58,15.5,.62),'Navy',.13)
 for y in [-7.4,5.7]:
  box('Gantry_Beam',(0,y,8.55),(26.2,2.2,1.35),'Steel',.21)
  box('Overhead_Painted_Accent',(0,y+1.0,8.57),(24.8,.22,.52),'Orange',.05)
  for x in [-9,-4.5,0,4.5,9]:
   box('Slim_Warm_Luminaire',(x,y,7.87),(3.1,.58,.12),'Warm',.06)
 for x in [-3.8,3.8]:box('LaunchLaneStripe',(x,-2.7,.11),(.22,12.1,.04),'Orange',.01)
 for x in [-12.4,12.4]:box('PedestrianStripe',(x,0,.11),(.27,23.8,.05),'Gold',.01)
 # Canopy open-center bridge; side truss and roof panels kept overhead.
 for x in [-10.3,10.3]:
  for j in range(3 if lod else 6):
   y=-6.75+(j+.5)*12.6/(3 if lod else 6)
   box('Cantilever_Canopy',(x,y,9.45),(3.3,12.6/(3 if lod else 6)-.06,.31),'Pearl',.08)
  for y in [-3,3]:
   box('Maintenance_Console',(x,y,1.18),(1.75,2.25,2.30),'Navy',.18)
   box('Console_Indicator',(x,y,2.41),(1.42,1.4,.14),'Glow',.06)
 box('Nameplate',(0,6.90,8.60),(13.6,.24,1.36),'Navy',.12);label('AQUAFORGE',(0,7.06,8.60),.98,12.4,'White')
 marker('HangarInteract',(-9.6,4.5,0));marker('RepairInteract',(9.6,4.5,0));marker('LaunchApproach',(0,-11.2,0))
def kiosk(title,lod):
 box('KioskSlab',(0,0,-.14),(17.0,12.0,.28),'Steel',.10)
 box('Backwall',(0,-5.00,3.15),(15.8,.64,6.30),'Navy',.10)
 for s in [-1,1]:
  box('Sidewall',(s*7.1,-.6,3.15),(.75,9.8,6.3),'Pearl',.10)
  box('FrontPost',(s*7.0,4.7,3.35),(.65,.65,6.7),'Navy',.08)
  box('CanopyBrace',(s*7.0,3.95,5.80),(.53,1.71,.56),'Steel',.08)
 box('Kiosk_Roof',(0,0,6.78),(16.75,11.75,.95),'Orange',.23)
 box('Kiosk_Raised_Crown',(0,0,7.31),(15.7,10.7,.22),'Pearl',.07)
 box('Service_Counter',(0,3.38,1.10),(13.5,1.7,2.2),'Steel',.18)
 box('Countertop',(0,3.38,2.27),(14.0,1.95,.26),'Pearl',.06)
 for x in [-4.5,0,4.5]:
  box('Instrument_Frame',(x,-4.57,3.9),(3.82,.33,3.0),'Steel',.15)
  box('Instrument_Matte',(x,-4.35,3.9),(3.47,.10,2.60),'Navy',.06)
  for j in range(3):box('Readout_Detail',(x,-4.26,4.58-j*.59),(2.5-j*.30,.06,.15),'Glow' if j==0 else 'Pearl',.02)
 for x in [-5.5,5.5]:box('Task_Light',(x,4.9,5.82),(1.60,.31,.27),'Warm',.07)
 box('Kiosk_Sign',(0,5.46,6.55),(12,.32,1.20),'Navy',.07);label(title,(0,5.66,6.55),.85,11.1,'White')
 marker('KioskInteract',(0,5.8,0))
def buoy(lod):
 for z,r,d,k in [(.19,.89,.45,'Orange'),(.48,.75,.15,'Pearl'),(.71,.50,.32,'Orange'),(.94,.33,.15,'Steel'),(1.19,.09,.48,'Navy'),(1.49,.19,.25,'Warm')]:cylinder('Buoy_Module',(0,0,z),r,d,k,12 if lod else 18)
def fossil(lod):
 # Optional distant silhouette, not a gameplay route or collision object.
 # Old exposed ribcage of fictional leviathan, irregular shattered ribs.
 length=54;count=7 if lod else 12
 for i in range(count):
  x=-length/2+(i+.5)*length/count;scale=1.0-.45*abs(x)/(length/2)
  for s in [-1,1]:
   if (i+s)%8==0:finish=1.54
   else:finish=2.47
   pts=[];rad=[]
   for j in range(16):
    a=j*finish/15;pts.append((x+1.9*math.sin(a),s*(1.7+8.2*scale*math.sin(a)),.55+12.0*scale*(1-math.cos(a))*.58));rad.append(.74*scale*(1-.72*j/15))
   tube('Ancient_Leviathan_Rib',pts,rad,'Fossil',7 if lod else 11,rough=.11)
 for i in range(11 if lod else 22):
  x=-length/2+(i+.5)*length/(11 if lod else 22)
  stone('Half_Buried_Vertebra',(x,0,.70),(2.10,3.4,1.40),'Fossil',i+195,9)
 for s in [-1,1]:
  stone('Broken_Spinal_Fragment',(s*28,0,.6),(3.2,3.6,1.2),'Fossil',s+62,9)
 marker('Silhouette_Anchor',(0,0,0))
def boulder(lod):
 for i,(x,y,z,sz) in enumerate([(-2.15,.3,1.05,(3.42,3.6,2.10)),(1.3,.6,1.10,(3.36,3.44,2.2)),(0,-1.4,.64,(3.12,2.25,1.26))]):
  stone('Sculpted_Shale',(x,y,z),sz,'Slate' if i%2 else 'Basalt',40+i,8 if lod else 12)
def friendly(kind,lod,title=None):
 import sys
 sys.path.insert(0,str(BASE/'source'))
 import surface_hub_refit as F
 fn=getattr(F,kind)
 return fn(sys.modules[__name__],title,lod) if title else fn(sys.modules[__name__],lod)

BUILD={
'Habitat_FreshRootArch_A':lambda l:arch(6,9,'root',l),
'Habitat_RootOverhang_A':lambda l:arch(6,8,'root',l),
'Habitat_GrottoArch_A':lambda l:arch(8,12,'grotto',l),
'Habitat_SeaArch_A':lambda l:arch(5.5,8,'sea',l),
'Habitat_FreshLog_A':log,
'Habitat_FreshBoulder_A':boulder,
'Habitat_ResearchMarker_A':research,'SaltglassGateArch':gate,'AquaForgeHangar':lambda l:friendly('hangar',l),'LaunchDockSegment':lambda l:friendly('dock',l),
'IslandResearchKiosk':lambda l:friendly('kiosk',l,'RESEARCH'),'IslandServiceKiosk':lambda l:friendly('kiosk',l,'SERVICES'),'HarborBuoy_A':lambda l:friendly('buoy',l),'Distant_Leviathan_Fossil_A':fossil}
def stat(objs):
 vv=[];tri=0
 for o in objs:
  if o.type=='MESH':
   o.data.calc_loop_triangles();tri+=len(o.data.loop_triangles);vv.extend([o.matrix_world@v.co for v in o.data.vertices])
 return {'Triangles':tri,'MeshCount':sum(o.type=='MESH' for o in objs),'BoundsMin':[min(v[k] for v in vv)for k in range(3)],'BoundsMax':[max(v[k] for v in vv)for k in range(3)]}
def join_batch():
 groups=defaultdict(list)
 for o in bpy.context.scene.objects:
  if o.type=='MESH':groups[o.data.materials[0].name].append(o)
 for key,items in groups.items():
  # Bound mobile GLB mesh leaves and material batches. Preserve markers.
  chunk=[];n=0
  for o in items:
   o.data.calc_loop_triangles();q=len(o.data.loop_triangles)
   if chunk and n+q>9500:batch(chunk,key);chunk=[];n=0
   chunk.append(o);n+=q
  if chunk:batch(chunk,key)
def batch(items,key):
 bpy.ops.object.select_all(action='DESELECT')
 for o in items:o.select_set(True)
 bpy.context.view_layer.objects.active=items[0]
 for o in items:
  # Blender joins evaluated face data; transform to absolute root-space.
  pass
 if len(items)>1:bpy.ops.object.join()
 o=bpy.context.object;o.name='Static_'+key
 bpy.ops.object.transform_apply(location=True,rotation=True,scale=True)
def root_group(name):
 objs=list(bpy.context.scene.objects);r=marker(name,(0,0,0));r.empty_display_size=1
 for o in objs:
  mw=o.matrix_world.copy();o.parent=r;o.matrix_world=mw
 return r
def export(name,lod):
 global LOD
 LOD=lod
 clear();BUILD[name](lod);bpy.context.view_layer.update();join_batch();r=root_group(name);bpy.context.view_layer.update()
 objs=list(bpy.context.scene.objects);info=stat(objs);info['Markers']=[{'name':o.name,'position':list(o.location)} for o in objs if o.type=='EMPTY' and o!=r];info['SourceBasis']='X right, Y back/north, Z up'
 file=ASSETS/(name+('_LOD1' if lod else '')+'.glb')
 bpy.ops.export_scene.gltf(filepath=str(file),export_format='GLB',use_selection=False,export_extras=True,export_animations=False)
 info['Bytes']=file.stat().st_size;info['File']=file.name
 if not lod:bpy.ops.wm.save_as_mainfile(filepath=str(ASSETS/(name+'.blend')),compress=True)
 return info
def add_light(name,loc,energy,color,size):
 d=bpy.data.lights.new(name,'AREA');d.energy=energy;d.color=color;d.shape='DISK';d.size=size;o=bpy.data.objects.new(name,d);bpy.context.collection.objects.link(o);o.location=loc;return o
def aim(o,p):o.rotation_euler=(Vector(p)-o.location).to_track_quat('-Z','Y').to_euler()
def render_sample():
 clear()
 # Actual exported template geometry, independent illustrative underwater art study.
 arch(8,12,'grotto');bpy.context.view_layer.update()
 originals=list(bpy.context.scene.objects)
 for o in originals:o.location.x-=7
 fossil(0);bpy.context.view_layer.update()
 for o in list(bpy.context.scene.objects):
  if o not in originals:o.location.x+=6;o.location.y+=24;o.scale*=.75
 # Foreground low eroded footings, a continuous ocean floor for actual render only.
 for i in range(11):
  rng=random.Random(i+424);x=rng.uniform(-20,20);y=rng.uniform(-7,17)
  if -12<x<1 and -2<y<4:continue
  stone('Context_Shale',(x,y,.60),(rng.uniform(1.2,4.0),rng.uniform(1.3,4.2),rng.uniform(.65,1.6)),'Slate' if i%2 else 'Basalt',i+1)
 box('Illustrative_Seabed',(0,15,-.25),(140,140,.5),'Silt',.0)
 world=bpy.context.scene.world or bpy.data.worlds.new('World');bpy.context.scene.world=world;world.use_nodes=True;world.node_tree.nodes.get('Background').inputs[0].default_value=(.014,.10,.14,1);world.node_tree.nodes.get('Background').inputs[1].default_value=.45
 # Local transparent ocean volume gives actual haze/rays, no baked fake image.
 bpy.ops.mesh.primitive_cube_add(size=1,location=(0,10,18));o=bpy.context.object;o.name='PreviewOnly_WaterHaze';o.dimensions=(112,112,45);bpy.ops.object.transform_apply(location=False,rotation=False,scale=True)
 vm=bpy.data.materials.new('Preview_WaterVolume');vm.use_nodes=True;nd=vm.node_tree.nodes;nd.clear();v=nd.new('ShaderNodeVolumePrincipled');v.inputs['Color'].default_value=(.085,.38,.44,1);v.inputs['Density'].default_value=.006;v.inputs['Anisotropy'].default_value=.45;out=nd.new('ShaderNodeOutputMaterial');vm.node_tree.links.new(v.outputs['Volume'],out.inputs['Volume']);o.data.materials.append(vm)
 for nm,loc,en,col,si,t in [('Sun_Caustic',(-14,-8,33),22000,(.42,.86,1),12,(-4,0,0)),('Teal_fill',(15,-9,13),4500,(.16,.64,.76),14,(0,5,5)),('Warm_relic',(-3,11,18),5200,(.56,.95,.84),11,(-7,0,6)),('Blue_depth',(0,25,21),8000,(.13,.43,.75),22,(2,24,0))]:aim(add_light(nm,loc,en,col,si),t)
 camd=bpy.data.cameras.new('ArtCamera');cam=bpy.data.objects.new('ArtCamera',camd);bpy.context.collection.objects.link(cam);cam.location=(26,-33,11.8);aim(cam,(-2,8,5.3));camd.lens=39
 sc=bpy.context.scene;sc.camera=cam;sc.render.engine='CYCLES';sc.cycles.samples=40;sc.cycles.use_denoising=False;sc.render.resolution_x=1300;sc.render.resolution_y=780;sc.render.resolution_percentage=85;sc.render.image_settings.file_format='PNG';sc.view_settings.view_transform='AgX';sc.render.filepath=str(PREV/'ruins_fossil_actual_render.png');bpy.ops.render.render(write_still=True)

def render_asset(name,suffix='_actual',front=False):
 # Render exact full exported model in a clean art-turntable context.
 bpy.ops.wm.open_mainfile(filepath=str(ASSETS/(name+'.blend')))
 objs=[o for o in bpy.context.scene.objects if o.type=='MESH'];info=stat(objs);lo=Vector(info['BoundsMin']);hi=Vector(info['BoundsMax']);mid=(lo+hi)/2;span=max(hi-lo);
 # Add only preview backdrop AFTER asset was exported/saved.
 bpy.ops.mesh.primitive_plane_add(size=max(120,span*8),location=(mid.x,mid.y,lo.z-.08));plane=bpy.context.object;plane.data.materials.append(mat('PreviewBackdrop',(.026,.068,.075),0,.88))
 world=bpy.context.scene.world or bpy.data.worlds.new('World');bpy.context.scene.world=world;world.use_nodes=True;world.node_tree.nodes.get('Background').inputs[0].default_value=(.055,.14,.18,1);world.node_tree.nodes.get('Background').inputs[1].default_value=.65
 for label0,vec,e,c in [('Key',(1,1.3,1.8),span*span*63,(.78,.93,1)),('Rim',(-1.2,-1.1,1.3),span*span*31,(.19,.68,.79)),('Fill',(1.4,1.2,.7),span*span*15,(.95,.65,.30))]:
  aim(add_light(label0,mid+Vector(vec)*span,e,c,span*.68),mid)
 if front:
  # Preview illumination only. A low large soft panel faces the actual 
  # open counter, so approved interior furnishings and timber remain readable.
  aim(add_light('FacadeSoftbox',mid+Vector((.3,1.22,.05))*span,span*span*43,(.93,.86,.72),span*.70),mid+Vector((0,0,-.14))*span)
  plane.scale*=4
 camd=bpy.data.cameras.new('Camera');cam=bpy.data.objects.new('Camera',camd);bpy.context.collection.objects.link(cam);cam.location=mid+Vector((.43,2.05,.28) if front else (1.1,1.65,.85))*span;aim(cam,mid);camd.type='ORTHO'
 # Frame ALL real art bounds, not just longest axis (small marker was clipped).
 rot=cam.rotation_euler.to_matrix().transposed();corners=[rot@(Vector((xx,yy,zz))-mid) for xx in (lo.x,hi.x) for yy in (lo.y,hi.y) for zz in (lo.z,hi.z)]
 camd.ortho_scale=1.20*max(max(v.x for v in corners)-min(v.x for v in corners),(max(v.y for v in corners)-min(v.y for v in corners))*960/680)
 sc=bpy.context.scene;sc.camera=cam;sc.render.engine='CYCLES';sc.cycles.samples=48 if front else 24;sc.cycles.use_denoising=False;sc.render.resolution_x=960;sc.render.resolution_y=680;sc.render.resolution_percentage=75;sc.render.image_settings.file_format='PNG';sc.view_settings.view_transform='AgX';sc.render.filepath=str(PREV/(name+suffix+'.png'));bpy.ops.render.render(write_still=True)

if __name__=='__main__':
 for p in (ASSETS,PREV,RP):p.mkdir(parents=True,exist_ok=True)
 atlas()
 import sys
 args=sys.argv[sys.argv.index('--')+1:] if '--' in sys.argv else []
 if '--preview-only' in args:render_sample()
 elif '--renders-only' in args:
  only=[k for k in args if k in BUILD]
  for key in (only or BUILD):render_asset(key,'_woodfacade_actual' if '--front' in args else '_woodexterior_actual' if '--woodexterior' in args else '_shopkeeper_actual' if '--shopkeeper' in args else '_roofed_actual' if '--roofed' in args else '_final_actual' if '--final' in args else '_revised_actual' if '--revised' in args else '_actual',front='--front' in args)
 else:
  only=[k for k in args if k in BUILD]
  mf=RP/'landmark_art_manifest.json'
  manifest=json.loads(mf.read_text()) if only and mf.exists() else {}
  for k in (only or BUILD):
   manifest[k]={'Full':export(k,0),'LOD1':export(k,1)}
   (RP/'landmark_art_manifest.json').write_text(json.dumps(manifest,indent=2))
  if '--no-context' not in args:render_sample()
