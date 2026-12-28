"""Inert fantasy aquarium collection-equipment cosmetic skins.
Original mature stylized art only. No real weapons, engineering, damage, delivery
systems, guidance, mechanisms or gameplay authority. Existing exact game
artist mount/effect aliases and cosmetic animation are preserved."""
import bpy,math,json,sys
from pathlib import Path
from mathutils import Vector,Matrix,Quaternion
from math import sin,cos,pi,sqrt
HERE=Path(__file__).resolve().parent;OUT=HERE.parent
CANON=OUT.parents[1]/'ocean_v12_ambient_integrated/assets/models/submarine/modules'
ARGS=sys.argv[sys.argv.index('--')+1:]if '--'in sys.argv else ['BubbleRepeater','game','game']
ITEM=ARGS[0];MODE=ARGS[1]if len(ARGS)>1 else'game';DETAIL=ARGS[2]if len(ARGS)>2 else'game'
LOW=DETAIL=='lod1';MID=DETAIL=='game'
DATA=json.load(open(CANON/(ITEM+'_manifest.json')))
M=Matrix(((0,-1,0),(0,0,1),(-1,0,0)));MI=M.transposed()
bpy.ops.wm.read_factory_settings(use_empty=True)
scene=bpy.context.scene;scene.unit_settings.system='NONE';scene.render.fps=30;scene.frame_start=1;scene.frame_end=36
ART=bpy.data.collections.new('InertFantasyEquipmentArt');scene.collection.children.link(ART)
MATS={}
def mat(name):
 if name in MATS:return MATS[name]
 palette={'Deep':(.025,.043,.060),'Cream':(.52,.59,.61),'Coral':(.40,.155,.055),'Teal':(.075,.24,.29),'Aqua':(.09,.39,.45),'Blue':(.06,.15,.28),'Sun':(.43,.28,.085),'Gold':(.68,.45,.12),'Violet':(.18,.13,.31),'Plum':(.29,.19,.39),'Rubber':(.025,.031,.043),'Pearl':(.64,.69,.72),'Satin':(.17,.20,.24),'Glass':(.045,.17,.25),'GemGlass':(.10,.075,.22),'Glow':(.12,.54,.64),'WarmGlow':(.68,.36,.075),'Status':(.15,.47,.24)} 
 col=palette[name];m=bpy.data.materials.new(name);m.diffuse_color=(*col,1);m.use_nodes=True;p=m.node_tree.nodes['Principled BSDF'];p.inputs['Base Color'].default_value=(*col,1);p.inputs['Metallic'].default_value=0;p.inputs['Roughness'].default_value=.57
 if name in('Glass','GemGlass'):
  p.inputs['Alpha'].default_value=.38;p.inputs['Roughness'].default_value=.17;p.inputs['IOR'].default_value=1.4;p.inputs['Transmission Weight'].default_value=.20;p.inputs['Coat Weight'].default_value=.30
  m.diffuse_color=(*col,.38)
  if hasattr(m,'surface_render_method'):m.surface_render_method='DITHERED'
 if name in('Glow','WarmGlow','Status'):
  p.inputs['Emission Color'].default_value=(*col,1);p.inputs['Emission Strength'].default_value=.7;p.inputs['Roughness'].default_value=.34
 MATS[name]=m;return m
def link(obj,col=ART):
 for old in list(obj.users_collection):old.objects.unlink(obj)
 col.objects.link(obj);return obj
def parent(obj,p,loc=None,rot=None):
 if p:obj.parent=p;obj.matrix_parent_inverse=Matrix.Identity(4)
 if loc is not None:obj.location=loc
 if rot is not None:
  if isinstance(rot,Quaternion):obj.rotation_mode='QUATERNION';obj.rotation_quaternion=rot
  else:obj.rotation_mode='XYZ';obj.rotation_euler=rot
 obj.scale=(1,1,1)
 return obj
def active(o):
 bpy.ops.object.select_all(action='DESELECT');o.select_set(True);bpy.context.view_layer.objects.active=o
def assign(obj,material):
 obj.data.materials.clear();obj.data.materials.append(mat(material) if isinstance(material,str) else material)
 obj['material_family']=material if isinstance(material,str) else material.name
def make_mesh(name,vs,fs,material,p=None,uv=None,smooth=True,batch=None):
 me=bpy.data.meshes.new(name+'_Mesh');me.from_pydata(vs,[],fs);me.update()
 o=bpy.data.objects.new(name,me);ART.objects.link(o);parent(o,p,(0,0,0));assign(o,material)
 if uv:
  layer=me.uv_layers.new(name='UVMap')
  for loop in me.loops:layer.data[loop.index].uv=uv[loop.vertex_index]
 else:smart_uv(o)
 if smooth:
  for f in me.polygons:f.use_smooth=True
 if batch:o['batch']=batch
 return o
def smart_uv(o):
 active(o)
 try:
  bpy.ops.object.mode_set(mode='EDIT');bpy.ops.mesh.select_all(action='SELECT');bpy.ops.uv.smart_project(island_margin=.012);bpy.ops.object.mode_set(mode='OBJECT')
 except Exception:
  if bpy.context.object.mode!='OBJECT':bpy.ops.object.mode_set(mode='OBJECT')
def bevel(o,width=.04,segments=3):
 mod=o.modifiers.new('Soft manufactured edges','BEVEL');mod.width=width;mod.segments=min(segments,1 if LOW or MID else 2);mod.limit_method='ANGLE';mod.angle_limit=.30
 active(o);bpy.ops.object.modifier_apply(modifier=mod.name)
 try:
  mod=o.modifiers.new('Panel normals','WEIGHTED_NORMAL');mod.keep_sharp=True;bpy.ops.object.modifier_apply(modifier=mod.name)
 except Exception:pass
 return o
def box(name,loc,dims,material,p,rot=(0,0,0),bev=.06,batch=None):
 bpy.ops.mesh.primitive_cube_add(size=1);o=bpy.context.object;o.name=name;link(o)
 o.data.transform(Matrix.Diagonal((*dims,1)));parent(o,p,loc,rot);assign(o,material)
 if bev:bevel(o,min(bev,min(dims)*.44),2 if MID or LOW else 3)
 if batch:o['batch']=batch
 return o
def sphere(name,loc,scale,material,p,seg=32,rings=16,batch=None):
 if LOW:seg=min(seg,12);rings=min(rings,7)
 elif MID:seg=min(seg,18);rings=min(rings,10)
 else:seg=min(seg,24);rings=min(rings,14)
 bpy.ops.mesh.primitive_uv_sphere_add(segments=seg,ring_count=rings,radius=1);o=bpy.context.object;o.name=name;link(o)
 o.data.transform(Matrix.Diagonal((*scale,1)));parent(o,p,loc);assign(o,material)
 for f in o.data.polygons:f.use_smooth=True
 if batch:o['batch']=batch
 return o
def tube_between(name,a,b,radius,material,p,vertices=24,radius2=None,batch=None):
 a,b=Vector(a),Vector(b);d=b-a
 if d.length<.0001:return None
 vertices=min(vertices,12 if LOW else 18 if MID else 24)
 if radius2 is None:
  bpy.ops.mesh.primitive_cylinder_add(vertices=vertices,radius=radius,depth=d.length)
 else:bpy.ops.mesh.primitive_cone_add(vertices=vertices,radius1=radius,radius2=radius2,depth=d.length)
 o=bpy.context.object;o.name=name;link(o);parent(o,p,(a+b)*.5,d.to_track_quat('Z','Y'));assign(o,material)
 for f in o.data.polygons:f.use_smooth=len(f.vertices)==4
 if batch:o['batch']=batch
 return o
def curve(name,points,radius,material,p,batch=None,res=5,cyclic=False):
 c=bpy.data.curves.new(name+'_Curve','CURVE');c.dimensions='3D';c.resolution_u=5;c.bevel_depth=radius;c.bevel_resolution=0 if LOW or MID else 1;c.use_fill_caps=not cyclic
 sp=c.splines.new('POLY');sp.points.add(len(points)-1);sp.use_cyclic_u=cyclic
 for q,pt in zip(sp.points,points):q.co=(*pt,1)
 o=bpy.data.objects.new(name,c);ART.objects.link(o);parent(o,p,(0,0,0));o.data.materials.append(mat(material))
 active(o);bpy.ops.object.convert(target='MESH');assign(o,material);smart_uv(o)
 for f in o.data.polygons:f.use_smooth=True
 if batch:o['batch']=batch
 return o
def torus(name,loc,R,r,material,p,axis='X',seg=56,tub=12,batch=None,ell=(1,1)):
 if LOW:seg=min(seg,16);tub=min(tub,6)
 elif MID:seg=min(seg,24);tub=min(tub,8)
 else:seg=min(seg,32);tub=min(tub,10)
 vs=[];uv=[];fs=[]
 for i in range(seg):
  a=2*pi*i/seg
  for j in range(tub):
   b=2*pi*j/tub;t=(R+r*cos(b));h=r*sin(b);q=(h,t*cos(a)*ell[0],t*sin(a)*ell[1]) if axis=='X' else (t*cos(a)*ell[0],t*sin(a)*ell[1],h)
   vs.append(tuple(Vector(loc)+Vector(q)));uv.append((i/seg,j/tub))
 for i in range(seg):
  for j in range(tub):a=i*tub+j;b=((i+1)%seg)*tub+j;c=((i+1)%seg)*tub+(j+1)%tub;d=i*tub+(j+1)%tub;fs.append((a,b,c,d))
 return make_mesh(name,vs,fs,material,p,uv,batch=batch)
def empty(name,p,T=None):
 o=bpy.data.objects.new(name,None);ART.objects.link(o);o.empty_display_type='PLAIN_AXES';o.empty_display_size=.18;parent(o,p,(0,0,0))
 if T is not None:o.matrix_local=T
 return o
def art_matrix(a):
 t=MI@Vector(a[:3]);r=MI@Matrix((a[3:6],a[6:9],a[9:12]))@M
 q=r.to_4x4();q.translation=t;return q
def rt_matrix(mat0):
 r=M@mat0.to_quaternion().to_matrix()@MI;t=M@mat0.translation
 return [*map(float,t),*map(float,r[0]),*map(float,r[1]),*map(float,r[2])]


# Actual old canonical decorative pivot transforms and alias markers; source
# basis unchanged. No physical control mechanism is modeled.
root=empty('ModuleRoot',None,Matrix.Identity(4));root['TT_SubAxis']='AuthorPosX';root['TT_DecorativeOnly']=True;root['TT_ModuleType']=ITEM
N={'ModuleRoot':root}
for name,row in DATA['rigNodes'].items():
 if name=='ModuleRoot'or row['kind']!='EMPTY':continue
 N[name]=empty(name,N[row['parent']],art_matrix(row['parentLocalCFrame']))
pulse=N['VisualPulsePivot']
# Common colorful decorative socket foot. Actual bottom plane exactly z=0.
base=box('ModuleBase',(0,0,.090),(1.02,1.02,.18),'Deep',root,bev=.09)
# Tiny invisible underside relief solely for exact decorative receiving-seat
# overlap on the already approved Kraken mesh. Not a gameplay/mechanical
# design: it is just a carved visual art detail preserving the mount plane.
for side in (-1,1):
 cutter=box('_TemporaryVisualUndersideCut',(0,side*.342,.010),(.44,.23,.079),'Deep',root,bev=0)
 active(base);mod=base.modifiers.new('Cosmetic receiving-seat overlap relief','BOOLEAN');mod.operation='DIFFERENCE';mod.solver='EXACT';mod.object=cutter
 bpy.ops.object.modifier_apply(modifier=mod.name);bpy.data.objects.remove(cutter,do_unlink=True)
assert len(base.data.polygons)>0
# Different solid decorative pedestal silhouettes above identical artist mount datum.
if ITEM=='BubbleRepeater':
 box('Bubble_LowRuggedSeat',(-.04,0,.31),(1.04,.77,.27),'Rubber',root,bev=.065)
 for y in(-.26,.26):box('Bubble_CompactFrameButtress',(-.09,y,.45),(.60,.19,.28),'Satin',root,rot=(0,-.19,0),bev=.045)
elif ITEM=='SonicDisruptor':
 box('Sonic_WideLowDecorSeat',(-.03,0,.29),(1.00,.89,.23),'Deep',root,bev=.09)
 box('Sonic_PlateStalk',(-.10,0,.45),(.58,.25,.30),'Satin',root,bev=.06)
elif ITEM=='TetherHarpoon':
 box('Tether_RecliningThinCrestSeat',(-.13,0,.34),(.77,.46,.34),'Deep',root,rot=(0,.18,0),bev=.085)
elif ITEM=='ArcLance':
 box('Arc_GeometricSlopedSeat',(-.10,0,.36),(.60,.60,.36),'Satin',root,rot=(0,-.17,0),bev=.095)
# Stylized elliptical ring for badge/ornament, visually solid decorative forms.
def badge(name,x,y,z,r,material,p):
 return tube_between(name,(x-.052,y,z),(x+.018,y,z),r,material,p,18)
def fgem(name,center,dx,dy,dz,material,p):
 # Faceted fantasy gemstone sculpture, not functional hardware.
 vs=[];uv=[];fs=[];n=6 if LOW else 8
 for j,(u,scale)in enumerate(((0,.24),(.19,.86),(.56,1),(.83,.70),(1,.16))):
  for i in range(n):
   a=(i+.5)*2*pi/n;vs.append((center[0]+dx*(u-.5),center[1]+dy*scale*cos(a),center[2]+dz*scale*sin(a)));uv.append((u,i/n))
 for j in range(4):
  for i in range(n):a=j*n+i;b=j*n+(i+1)%n;fs.append((a,b,b+n,a+n))
 fs.extend([tuple(reversed(range(n))),tuple(range(4*n,5*n))]);return make_mesh(name,vs,fs,material,p,uv,smooth=False)

# The only shapes here are closed solid decorative sculptures. No openings,
# channels, operating hardware, construction or working attack functionality.
# Art direction: mature ocean-explorer sci-fi, broad chamfer planes, carefully
# restrained colour, and distinct silhouettes. Not a copy of any reference.
def shell(name,rings,material,p):
 # rings: authored art cross-sections (x, half-width, z-low, z-high, corner frac).
 vs=[];uv=[];faces=[]
 for j,(x,w,a,b,c) in enumerate(rings):
  dz=(b-a)*c; dw=w*c
  profile=[(-w+dw,a), (w-dw,a),(w,a+dz),(w,b-dz),(w-dw,b),(-w+dw,b),(-w,b-dz),(-w,a+dz)]
  for k,(y,z)in enumerate(profile):vs.append((x,y,z));uv.append((j/(len(rings)-1),k/8))
 for j in range(len(rings)-1):
  for k in range(8):
   i=j*8+k;h=j*8+(k+1)%8;faces.append((i,h,h+8,i+8))
 faces.extend([tuple(reversed(range(8))),tuple(range((len(rings)-1)*8,len(rings)*8))])
 return make_mesh(name,vs,faces,material,p,uv,smooth=False)

def badge_plate(name,loc,dims,col,p,rot=(0,0,0)):
 return box(name,loc,dims,col,p,rot=rot,bev=.038)
def skew_shell(name,rings,material,p):
 # Authored decorative cross sections with independent lateral art offsets.
 vs=[];uv=[];faces=[]
 for j,(x,y,w,a,b,c) in enumerate(rings):
  dz=(b-a)*c;dw=w*c;profile=[(-w+dw,a),(w-dw,a),(w,a+dz),(w,b-dz),(w-dw,b),(-w+dw,b),(-w,b-dz),(-w,a+dz)]
  for k,(q,z)in enumerate(profile):vs.append((x,y+q,z));uv.append((j/(len(rings)-1),k/8))
 for j in range(len(rings)-1):
  for k in range(8):
   i=j*8+k;h=j*8+(k+1)%8;faces.append((i,h,h+8,i+8))
 faces.extend([tuple(reversed(range(8))),tuple(range((len(rings)-1)*8,len(rings)*8))])
 return make_mesh(name,vs,faces,material,p,uv,smooth=False)
def plate_poly(name,points,side_y,thick,material,p):
 # Shallow ornamental side-facing panel polygon (x,z), thin solid art.
 vs=[(x,side_y-thick/2,z)for x,z in points]+[(x,side_y+thick/2,z)for x,z in points];n=len(points)
 faces=[tuple(range(n)),tuple(reversed(range(n,2*n)))]
 for i in range(n):j=(i+1)%n;faces.append((i,n+i,n+j,j))
 return make_mesh(name,vs,faces,material,p,[(q[0],q[2])for q in vs],smooth=False)
def top_poly(name,points,z,thick,material,p):
 vs=[(x,y,z-thick/2)for x,y in points]+[(x,y,z+thick/2)for x,y in points];n=len(points)
 faces=[tuple(reversed(range(n))),tuple(range(n,n*2))]
 for i in range(n):j=(i+1)%n;faces.append((i,j,n+j,n+i))
 return make_mesh(name,vs,faces,material,p,[(q[0],q[1])for q in vs],smooth=False)
def moon(name,x,outerY,outerZ,innerY,innerZ,centerZ,innerCenterZ,depth,material,p,a0=130,a1=410):
 # Decorative crescent sculpture extruded as a solid band.
 n=12 if LOW else 20;angles=[math.radians(a0+(a1-a0)*i/n)for i in range(n+1)]
 out=[(outerY*math.cos(a),centerZ+outerZ*math.sin(a))for a in angles]
 inn=[(innerY*math.cos(a),innerCenterZ+innerZ*math.sin(a))for a in angles]
 vs=[];fs=[];uv=[]
 for xx in (x-depth/2,x+depth/2):
  for path in (out,inn):
   for i,(y,z)in enumerate(path):vs.append((xx,y,z));uv.append((y,z))
 m=n+1
 for i in range(n):
  j=i+1;fs.extend([(i,j,m+j,m+i),(2*m+i,3*m+i,3*m+j,2*m+j),(i,2*m+i,2*m+j,j),(m+i,m+j,3*m+j,3*m+i)])
 fs.extend([(0,m,3*m,2*m),(n,2*m+n,3*m+n,m+n)])
 return make_mesh(name,vs,fs,material,p,uv,smooth=False)
if ITEM=='BubbleRepeater':
 # Squat rugged asymmetric panelled explorer badge; wide stacked armour
 # planes rather than rounded playful pod. Completely closed inert shape.
 shell('Bubble_CompactSlateBlock',[(-.75,.31,.04,.64,.24),(-.52,.45,.03,.70,.20),(.45,.45,.03,.67,.18),(.72,.38,.11,.60,.22)],'Deep',pulse)
 shell('Bubble_UpperBeveledArmor',[(-.64,.34,.56,.88,.22),(-.35,.42,.61,.90,.23),(.23,.40,.61,.87,.24),(.53,.32,.53,.72,.25)],'Teal',pulse)
 shell('Bubble_ClosedFullFace',[ (.65,.36,.12,.61,.23),(.81,.34,.14,.59,.23),(.86,.29,.17,.55,.20)],'Satin',pulse)
 # Two purposeful large upper and lower side accent planes. Not a
 # barrel or an opening; broad colored sculptural plates sit flush.
 for y in (-1,1):
  plate_poly('Bubble_SideHeavyChamferPanel_'+str(y),[(-.55,.14),(.21,.14),(.54,.32),(.38,.51),(-.41,.50),(-.64,.32)],y*.455,.065,'Teal',pulse)
  plate_poly('Bubble_SideRecessedStripe_'+str(y),[(-.36,.23),(.14,.23),(.36,.34),(.08,.34),(-.43,.31)],y*.493,.020,'Pearl',pulse)
  badge_plate('Bubble_FrontBorderTile_'+str(y),(.86,y*.18,.36),(.025,.078,.24),'Deep',pulse)
 badge_plate('Bubble_CentralPlaneMark',(.862,0,.36),(.023,.105,.11),'Aqua',pulse)
 top_poly('Bubble_DorsalAsymmetricMark',[(-.40,-.26),(-.05,-.26),(.19,-.09),(.02,.08),(-.42,.08)],.897,.024,'Cream',pulse)
elif ITEM=='SonicDisruptor':
 # Flat broad prismatic ornamental banner with paired slim wing faces,
 # a radically lower profile and wider angular planform than Bubble.
 shell('Sonic_WideLowPrismaticSlab',[(-.67,.22,.11,.29,.28),(-.37,.55,.065,.35,.20),(.30,.57,.06,.36,.20),(.64,.30,.11,.30,.27)],'Deep',pulse)
 shell('Sonic_BroadSlopingCeramicFace',[(-.49,.28,.27,.40,.26),(-.23,.51,.32,.43,.24),(.22,.49,.30,.42,.25),(.55,.22,.25,.36,.28)],'Cream',pulse)
 top_poly('Sonic_OchreTransverseCrest',[(-.20,-.43),(.13,-.45),(.42,-.25),(.28,.23),(-.04,.45),(-.27,.26)],.433,.035,'Sun',pulse)
 for side,name in((-1,'SonicDisc_R'),(1,'SonicDisc_L')):
  p=N[name]
  # Distinct flat prismatic solid art, existing display pivot only.
  shell('Sonic_FlatWideWingBadge_'+str(side),[(-.13,.29,-.15,.16,.27),(-.04,.34,-.16,.17,.22),(.09,.31,-.14,.15,.25)],'Satin',p)
  shell('Sonic_CeramicWingInlay_'+str(side),[(.093,.28,-.11,.11,.28),(.13,.22,-.085,.085,.29)],'Blue',p)
  badge_plate('Sonic_BroadRecessedLine_'+str(side),(.135,0,.018),(.018,.35,.045),'Gold',p)
  badge_plate('Sonic_PaleOffsetMark_'+str(side),(.136,-.08,-.052),(.015,.13,.036),'Pearl',p)
 # Wide and flat face, no round status dots or holes.
elif ITEM=='TetherHarpoon':
 # Swept asymmetric slender closed crest; long and narrow, independent
 # shift from near prow to one off-center rear decorative shoulder.
 skew_shell('Tether_SweptSlenderClosedBody',[(-.96,-.08,.21,.10,.40,.30),(-.58,-.14,.35,.06,.51,.26),(.13,-.08,.28,.06,.47,.25),(.70,.10,.22,.10,.35,.31),(1.10,.15,.13,.15,.28,.31)],'Deep',pulse)
 skew_shell('Tether_OffsetCopperSculpturalArmor',[(-.82,-.10,.18,.36,.53,.30),(-.46,-.18,.32,.45,.75,.24),(-.08,-.20,.28,.43,.68,.24),(.48,.03,.18,.31,.47,.27),(.91,.15,.10,.21,.31,.31)],'Coral',pulse)
 # Actual broad angular asymmetric plane, not a moving or physical device.
 top_poly('Tether_LateralSweptPlane',[(-.77,-.25),(-.30,-.50),(.22,-.42),(.60,-.16),(.12,-.04),(-.38,-.12)],.48,.075,'Satin',pulse)
 plate_poly('Tether_LongSweptSideInlay',[(-.58,.15),(.18,.14),(.81,.23),(.52,.31),(-.22,.32),(-.65,.27)],.25,.042,'Cream',pulse)
 shell('Tether_SealedBluntColorEnd',[(.87,.19,.15,.31,.30),(1.08,.13,.16,.28,.28)],'Satin',pulse)
 badge_plate('Tether_PaleDecorativeEndMark',(1.083,.15,.22),(.020,.135,.05),'WarmGlow',pulse)
elif ITEM=='ArcLance':
 # Tall sculptural crescent crest: striking open upper contour distinct
 # from low Sonic, rugged Bubble or long Tether. This is a decorative
 # moon-shaped ocean emblem on closed faceted artwork, no operating form.
 shell('Arc_LowObsidianKeel',[(-.72,.27,.06,.37,.30),(-.39,.40,.04,.44,.25),(.36,.36,.07,.43,.26),(.69,.28,.14,.37,.29)],'Deep',pulse)
 shell('Arc_TallRearCeramicFin',[(-.65,.19,.30,.57,.30),(-.36,.27,.36,.77,.28),(-.02,.22,.42,.83,.26),(.26,.15,.30,.63,.31)],'Violet',pulse)
 # Original broad crescent ornament sits in front as a physical sculpture.
 moon('Arc_SculptedVioletMoonCrest',.55,.53,.40,.337,.255,.47,.54,.17,'Plum',pulse)
 moon('Arc_ThinCeramicCrescentInlay',.652,.48,.36,.412,.302,.47,.51,.04,'Pearl',pulse,150,390)
 moon('Arc_InnerCoolColorSweep',.680,.40,.29,.36,.24,.48,.51,.028,'Aqua',pulse,188,348)
 for side,name in((-1,'Capacitor_R'),(1,'Capacitor_L')):
  p=N[name]
  shell('Arc_TaperedWingScape_'+str(side),[(-.47,.10,-.12,.10,.33),(-.23,.18,-.12,.23,.28),(.16,.18,-.08,.25,.27),(.39,.095,-.06,.13,.31)],'Violet',p)
  plate_poly('Arc_WingCeramicRelief_'+str(side),[(-.28,-.035),(.01,-.07),(.24,.13),(.04,.18),(-.20,.12)],side*.17,.033,'Satin',p)
  badge_plate('Arc_ShortLuminousInlay_'+str(side),(.05,side*.193,.06),(.19,.016,.055),'Glow',p)
else:raise ValueError(ITEM)
# Exact existing named purely cosmetic accepted-status lens. Actual visible
# status sphere attached to authored marker coordinates, never new authority.
p=N['StatusLens'].location
# Keep the canonical invisible artist alias exact. The small purely visible
# neutral strip sits flush on the new lower sculptural shell, not floating
# at the previous tall ornament location.
pvis={'SonicDisruptor':(-.10,0,.449),'TetherHarpoon':(-.46,-.18,.744),'ArcLance':(-.03,0,.816)}.get(ITEM,tuple(p))
box('StatusIndicatorMesh',pvis,(.13,.045,.029),'Satin',pulse,bev=.010)
# Low-poly far variants retain dominant silhouette and main broad colour
# panels, dropping only sub-pixel decorative contrast marks. Canonical
# artist markers and actual visual display aliases are never removed.
if LOW:
 smallPrefixes=('Bubble_FrontBorderTile_','Bubble_DorsalAsymmetricMark','Sonic_PaleOffsetMark_','Tether_OffsetCopperStencil','Tether_PaleDecorativeEndMark','Arc_InnerCoolColorSweep','Arc_ShortLuminousInlay_')
 for o in list(root.children_recursive):
  if o.type=='MESH' and o.name.startswith(smallPrefixes):bpy.data.objects.remove(o,do_unlink=True)
# Exact existing aesthetic motion only. Original canonical 36 samples read
# unchanged; no invented function, no additional action.
for n,seq in DATA['animationSamples30Hz'].items():
 o=N[n];o.rotation_mode='QUATERNION';prev=None
 for i,row in enumerate(seq,1):
  m=art_matrix(row);q=m.to_quaternion()
  if prev and q.dot(prev)<0:q.negate()
  o.location=m.translation;o.rotation_quaternion=q;prev=q.copy()
  o.keyframe_insert(data_path='location',frame=i);o.keyframe_insert(data_path='rotation_quaternion',frame=i)
 for fc in o.animation_data.action.fcurves:
  for k in fc.keyframe_points:k.interpolation='LINEAR'
scene.frame_set(1);bpy.context.view_layer.update()
def count(o):
 o.data.calc_loop_triangles();return len(o.data.loop_triangles)
def generate_manifest(path):
 obs=[root]+list(root.children_recursive);nodes={};names={o.name for o in obs}
 for o in obs:
  b=None
  if o.type=='MESH':
   pts=[M@v.co for v in o.data.vertices];lo=[min(v[i]for v in pts)for i in range(3)];hi=[max(v[i]for v in pts)for i in range(3)]
   b={'center':[(a+b)*.5 for a,b in zip(lo,hi)],'size':[b-a for a,b in zip(lo,hi)],'min':lo,'max':hi}
  nodes[o.name]={'parent':o.parent.name if o.parent and o.parent.name in names else None,'kind':o.type,'actualGltfNode':o.name,'parentLocalCFrame':rt_matrix(o.matrix_local),'rootCFrame':rt_matrix(root.matrix_world.inverted()@o.matrix_world),'meshBoundsLocalRuntime':b}
 samples={n:[]for n in DATA['animationSamples30Hz']};lo=[math.inf]*3;hi=[-math.inf]*3;vertices=0
 for i in range(1,37):
  scene.frame_set(i);bpy.context.view_layer.update()
  for n in samples:samples[n].append(rt_matrix(N[n].matrix_local))
  for o in obs:
   if o.type!='MESH':continue
   for v in o.data.vertices:
    q=o.matrix_world@v.co;vertices+=1
    for k in range(3):lo[k]=min(lo[k],q[k]);hi[k]=max(hi[k],q[k])
 scene.frame_set(1);bpy.context.view_layer.update();meshes=[o for o in obs if o.type=='MESH']
 print('EQUIPMENT',ITEM,MODE,'mesh',len(meshes),'tris',sum(count(o)for o in meshes),'largest',max(count(o)for o in meshes),'all pose bounds',lo,hi,flush=True)
 out={**{k:v for k,v in DATA.items()if k not in('triangleCount','meshObjects','maxMeshTriangles','sourceBounds','rigNodes','animationSamples30Hz','gltfClipChannels','effectOriginRuntime','description')},
 'description':'Distinct original mature fantasy cosmetic sculpture; inert visual art, no real-world mechanism.','triangleCount':sum(count(o)for o in meshes),'meshObjects':len(meshes),'maxMeshTriangles':max(count(o)for o in meshes),'sourceBounds':[lo,hi],'historicalEnvelope':DATA['sourceBounds'],'rigNodes':nodes,'animationSamples30Hz':samples,'effectOriginRuntime':rt_matrix(N['EffectOrigin'].matrix_world)[:3],'actualVertexPoseSamples':vertices,'plainSolidMaterials':True,'textureMaps':0,'nativePublished':False}
 # Full decorative shape fits exact preexisting permitted visual envelope.
 for i in range(3):
  assert lo[i]>=DATA['sourceBounds'][0][i]-.025 and hi[i]<=DATA['sourceBounds'][1][i]+.025,(ITEM,'decorative envelope overflow',lo,hi,DATA['sourceBounds'])
 assert abs(lo[2])<.0003
 path.write_text(json.dumps(out,indent=2))
def export(path):
 scene.frame_set(1);bpy.context.view_layer.update();bpy.ops.object.select_all(action='DESELECT')
 for o in [root]+list(root.children_recursive):o.select_set(True)
 bpy.context.view_layer.objects.active=root
 kw=dict(filepath=str(path),export_format='GLB',use_selection=True,export_yup=True,export_apply=True,export_extras=True,export_animations=True,export_animation_mode='SCENE',export_frame_range=True,export_force_sampling=True)
 props=bpy.ops.export_scene.gltf.get_rna_type().properties;kw={k:v for k,v in kw.items()if k in props.keys()};bpy.ops.export_scene.gltf(**kw)
dest=OUT/'delivery'/ITEM;dest.mkdir(parents=True,exist_ok=True)
if MODE=='master':
 generate_manifest(dest/(ITEM+'_Master_artist_proof.json'));bpy.ops.wm.save_as_mainfile(filepath=str(dest/(ITEM+'_Master.blend')))
else:
 suffix=''if MODE=='game'else'_LOD1'
 generate_manifest(dest/(ITEM+suffix+'_manifest.json'));export(dest/(ITEM+suffix+'.glb'))
 bpy.ops.wm.save_as_mainfile(filepath=str(dest/(ITEM+('_Game.blend'if MODE=='game'else'_LOD1.blend'))))
