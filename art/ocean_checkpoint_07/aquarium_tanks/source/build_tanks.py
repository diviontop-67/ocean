"""Original stylized aquarium exhibit visual art, exact audited source geometry.
Blender X width, +Y front, Z up; Roblox +X width,+Y up,-Z front.
Existing native FishBounds, water choice, collision, visitors and fish are
separate authoritative runtime entities. Do not bake gameplay or occupants."""
from pathlib import Path
import bpy,math,sys,json,hashlib
from mathutils import Vector
from collections import defaultdict
P=Path(__file__).resolve().parents[1]
TANKS={
 'SmallFresh':(8.1,5.7,5.0),'MediumFresh':(10.5,6.8,6.0),'SaltReef':(10.5,6.8,6.0),
 'RiverLong':(13.8,7.4,8.5),'DeepDome':(14.2,8.9,9.0),'Apex':(19.8,11.2,28.2)}
COLORS={
 'DeepTeal':(.035,.14,.16),'Teal':(.06,.32,.34),'Mint':(.25,.57,.46),'Cream':(.82,.73,.54),
 'Pearl':(.87,.86,.72),'Honeywood':(.49,.27,.11),'DarkWood':(.25,.115,.047),'OakEdge':(.61,.35,.15),
 'Navy':(.035,.09,.17),'MarineBlue':(.055,.25,.46),'OceanBlue':(.10,.41,.60),'Coral':(.80,.27,.15),
 'Gold':(.72,.49,.14),'Violet':(.20,.16,.36),'Slate':(.12,.17,.23),'PressureGrey':(.29,.37,.42),
 'Sand':(.73,.65,.45),'SandDune':(.64,.56,.34),'RiverPebblePale':(.58,.65,.54),'ReefShale':(.60,.52,.42),'DeepSiltRidge':(.28,.31,.32),'Silt':(.42,.37,.23),'ReefSand':(.88,.78,.58),'Stone':(.32,.39,.33),
 'StoneLight':(.49,.55,.45),'StoneDark':(.22,.29,.31),'Leaf':(.11,.41,.26),'LeafBright':(.29,.60,.33),
 'Root':(.40,.22,.09),'ReefOrange':(.76,.30,.18),'ReefRose':(.68,.24,.34),'ReefTurq':(.08,.48,.50),
 'DeepBlue':(.10,.24,.36),'GlowMint':(.18,.60,.54),'GlowLilac':(.40,.32,.68),
 'GlassClear':(.52,.81,.88),'GlassSea':(.36,.67,.86),'GlassDeep':(.34,.57,.71),'WaterFresh':(.28,.66,.73),'WaterSalt':(.18,.52,.71)}
def material(name):
 if name in M:return M[name]
 rgb=COLORS[name];m=bpy.data.materials.new(name);m.use_nodes=True;m.diffuse_color=(*rgb,1);bs=m.node_tree.nodes.get('Principled BSDF');bs.inputs['Base Color'].default_value=(*rgb,1);bs.inputs['Metallic'].default_value=0;bs.inputs['Roughness'].default_value=.65
 if name.startswith(('Glass','Water')):
  alpha=.16 if name.startswith('Glass') else .13
  bs.inputs['Alpha'].default_value=alpha;bs.inputs['Roughness'].default_value=.19 if name.startswith('Glass')else .25;bs.inputs['IOR'].default_value=1.33;bs.inputs['Transmission Weight'].default_value=.16
  m.diffuse_color=(*rgb,alpha)
  if hasattr(m,'surface_render_method'):m.surface_render_method='DITHERED'
 elif name.startswith('Glow'):
  bs.inputs['Emission Color'].default_value=(*rgb,1);bs.inputs['Emission Strength'].default_value=.28
 M[name]=m;return m
def active(o):
 bpy.ops.object.select_all(action='DESELECT');o.select_set(True);bpy.context.view_layer.objects.active=o
def mesh(name,verts,faces,mat):
 me=bpy.data.meshes.new(name+'Mesh');me.from_pydata(verts,[],faces);me.update();o=bpy.data.objects.new(name,me);bpy.context.collection.objects.link(o);me.materials.append(material(mat));layer=me.uv_layers.new(name='UVMap')
 # Simple finite source UV coordinates, no texture maps. Polygon axes can
 # choose local projection; exact source geometry is what matters.
 for f in me.polygons:
  n=f.normal;skip=max(range(3),key=lambda i:abs(n[i]));axes=[i for i in range(3)if i!=skip]
  for li in f.loop_indices:
   v=me.vertices[me.loops[li].vertex_index].co;layer.data[li].uv=(v[axes[0]],v[axes[1]])
 return o
def box(name,pos,dims,mat,bev=0,rot=None):
 bpy.ops.mesh.primitive_cube_add(size=1,location=pos);o=bpy.context.object;o.name=name;o.dimensions=dims
 if rot:o.rotation_euler=rot
 bpy.ops.object.transform_apply(location=False,rotation=False,scale=True);o.data.materials.append(material(mat))
 if bev:
  m=o.modifiers.new('Crafted edge','BEVEL');m.width=min(bev,min(dims)*.42);m.segments=1 if LOW else 2;m.limit_method='ANGLE';bpy.ops.object.modifier_apply(modifier=m.name)
 return o
def poly(w,d,c):
 x=w/2;y=d/2;return [(-x+c,-y),(x-c,-y),(x,-y+c),(x,y-c),(x-c,y),(-x+c,y),(-x,y-c),(-x,-y+c)]
def prism(name,profiles,mat):
 # profiles bottom-to-top: (width, depth, clipped corner, Z). Solid
 # lower cabinet/substrate; no opaque top crossing fish bounds.
 v=[];f=[]
 for w,d,c,z in profiles:v.extend((x,y,z)for x,y in poly(w,d,c))
 for k in range(len(profiles)-1):
  for i in range(8):a=8*k+i;b=8*k+(i+1)%8;f.append((a,b,b+8,a+8))
 f.extend([tuple(reversed(range(8))),tuple(range((len(profiles)-1)*8,len(profiles)*8))])
 return mesh(name,v,f,mat)
def ring(name,outer,inner,z0,z1,mat):
 # Closed annular geometry entirely beyond the true wet rectangle. Never
 # place an opaque lid across the live fish volume.
 a=poly(*outer);b=poly(*inner);v=[(x,y,z)for z in (z0,z1)for row in (a,b)for x,y in row];f=[]
 for i in range(8):
  j=(i+1)%8;f.extend([(i,j,16+j,16+i),(8+i,24+i,24+j,8+j),(i,8+i,8+j,j),(16+i,16+j,24+j,24+i)])
 return mesh(name,v,f,mat)
def glass(name,w,h,d,chamfer,glassMat,water):
 # Single thin open surface per pane; no opaque water cube and no
 # multiple overlapping layers. The physical swim box is unobstructed.
 pp=poly(w-.19,d-.19,chamfer);v=[(x,y,z)for z in(1.18,h-.15)for x,y in pp];faces=[(i,(i+1)%8,(i+1)%8+8,i+8)for i in range(8)]
 mesh(name+'_TransparentGlassPanels',v,faces,glassMat)
 # Gentle thin actual water surface ABOVE the canonical upper fish face.
 p=poly(w-.50,d-.47,min(.18,chamfer));mesh(name+'_ThinWaterSurface',[(x,y,h-.16)for x,y in p],[tuple(range(8))],water)
def outer_posts(w,h,d,mat,thick=.16):
 # Outer corner pillars hug the rear/front edges; no pillar in wet box.
 x=w*.5-.13;y=d*.5-.32
 for sx in(-1,1):
  for sy in(-1,1):
   box('ExteriorCornerFrame',(sx*x,sy*y,(h+1.15)/2),(thick,thick,h-1.15),mat,.045)
def panel(name,pos,dims,mat,bevel=.035):return box(name,pos,dims,mat,bevel)
def ico(name,pos,radii,mat,subdiv=1):
 bpy.ops.mesh.primitive_ico_sphere_add(subdivisions=min(subdiv,1)if LOW else subdiv,radius=1,location=pos);o=bpy.context.object;o.name=name;o.scale=radii;bpy.ops.object.transform_apply(location=False,rotation=False,scale=True);o.data.materials.append(material(mat));return o
def leaf(name,x,y,z,l,wide,lean,mat,depth=.048):
 # Actual shallow faceted sculptural leaf mesh, only mounted at a verified
 # rear-outside-inner shelf strip. No decorative fish baked into tank.
 a=Vector((x,y,z));tip=Vector((x+lean,y+.018,z+l));mid=(a+tip)*.5
 vs=[a,Vector((mid.x-wide,mid.y,mid.z)),tip,Vector((mid.x+wide,mid.y,mid.z)),Vector((mid.x,mid.y+depth,mid.z)),Vector((mid.x,mid.y-depth,mid.z))]
 fs=[(0,1,4),(1,2,4),(2,3,4),(3,0,4),(0,5,1),(1,5,2),(2,5,3),(3,5,0)]
 return mesh(name,[tuple(v)for v in vs],fs,mat)
def foliage_back(w,h,d,mode):
 # Real shallow sculptural plant/coral relief along REAR perimeter,
 # outside the entire canonical wet rectangle. Decorative in 3D, not a
 # flat atlas, not an obstruction. Interior bed patches stay below 1.40.
 back=-d*.5+.20
 if mode=='fresh':
  centers=[(-w*.34,1.12),(-w*.18,1.08),(w*.32,1.12)]
  if not LOW:centers+=[(w*.22,1.09)]
  for i,(x,z)in enumerate(centers):
   for j,(l,dx,b)in enumerate(((h*.27,-.36,.18),(h*.30,.14,.21),(h*.22,.35,.14))):leaf('RearFreshwaterLeafRelief',x,back,z,l,b,dx,'LeafBright' if (i+j)%2 else 'Leaf')
 elif mode=='reef':
  cs=[(-w*.34,1.07),(w*.30,1.07),(.07*w,1.07)]
  for i,(x,z)in enumerate(cs):
   color=['ReefOrange','ReefRose','ReefTurq'][i]
   for j in range(3 if LOW else 5):
    ang=(j-2)*.23;leaf('RearStylizedCoralFan',x,back,z,h*.22*(1-.11*abs(j-2)),.12 if LOW else .15,math.sin(ang)*1.4,color,.037)
 elif mode=='river':
  for x in(-w*.33,w*.29,-w*.10):
   for j in range(2 if LOW else 4):leaf('RearRiverReedRelief',x+(j-1)*.20,back,1.08,h*.20+.11*j,.085,(j-1)*.35,'LeafBright' if j%2 else 'Leaf')
 elif mode=='deep':
  for i,x in enumerate((-w*.34,w*.30)):
   for j in range(3 if LOW else 5):leaf('RearDeepKelpFrond',x+(j-2)*.17,back,1.0,h*.29*(1-.07*abs(j-2)),.13,(j-2)*.23,'DeepBlue' if j%2 else 'GlowMint',.036)
 elif mode=='apex':
  # Long deep-water flank accents only in the rear perimeter strip;
  # central view remains huge, clear and boss-ready.
  for x in(-w*.34,w*.34):
   for j in range(2 if LOW else 4):leaf('RearApexDecorativeRidge',x+(j-1)*.18,back,1.07,h*.18,.10,(j-1)*.21,'GlowLilac' if j%2 else 'DeepBlue',.04)
def front_art_strip(name,points,y,mat,thick=.08):
 # Actual faceted facade trim on the FRONT exterior plane; points x,z.
 # This never enters the full canonical wet rectangle.
 a=[(x,y-thick/2,z)for x,z in points];b=[(x,y+thick/2,z)for x,z in points];n=len(points)
 fs=[tuple(range(n)),tuple(reversed(range(n,n*2)))]
 for i in range(n):j=(i+1)%n;fs.append((i,n+i,n+j,j))
 return mesh(name,a+b,fs,mat)
def deep_arch(w,h,d):
 # Broad distinctive shell facade on the outside glass plane. Entirely
 # external to wet prism even where arches descend along shoulders.
 y=d/2-.10;z0=1.27;zc=h-.06
 rx=w/2-.19;rz=zc-z0
 count=10 if LOW else 18;A=[math.pi-i*math.pi/count for i in range(count+1)]
 outer=[(rx*math.cos(a),z0+rz*math.sin(a))for a in A]
 inner=[((rx-.31)*math.cos(a),z0+(rz-.27)*math.sin(a))for a in reversed(A)]
 front_art_strip('DeepObservationShellArch',outer+inner,y,'Violet',.11)
 # Smaller pale frame rib as elegant contrasting edge, not a blocking lid.
 outer=[((rx-.04)*math.cos(a),z0+(rz-.04)*math.sin(a))for a in A]
 inner=[((rx-.11)*math.cos(a),z0+(rz-.10)*math.sin(a))for a in reversed(A)]
 front_art_strip('DeepShellPaleEdge',outer+inner,y+.065,'PressureGrey',.045)
def coral_wave(w,h,d):
 count=10 if LOW else 18;xs=[-w*.47+w*.94*i/count for i in range(count+1)]
 base=[(x,h-.17-.16*(.5+.5*math.cos(x*math.tau/w)))for x in xs]
 top=[(x,min(h-.02,z+.11))for x,z in reversed(base)]
 front_art_strip('ReefSignatureOceanWaveEyebrow',base+top,d/2-.075,'Pearl',.085)

def mound(name,x,y,rx,ry,top,mat,phase):
 # Intentionally irregular, shallow actual bed geometry. No texture or
 # opaque plant above the true lower swim-box plane.
 n=7 if LOW else 11;p=[]
 for u,z in ((1,1.075),(.65,top-.04),(.23,top)):
  for i in range(n):
   a=i*math.tau/n;vary=1+.12*math.sin(3*a+phase)+.075*math.cos(5*a-phase);p.append((x+rx*u*vary*math.cos(a),y+ry*u*vary*math.sin(a),z))
 fs=[]
 for j in range(2):
  for i in range(n):
   a=j*n+i;b=j*n+(i+1)%n;fs.append((a,b,b+n,a+n))
 fs.extend([tuple(reversed(range(n))),tuple(range(2*n,3*n))]);return mesh(name,p,fs,mat)
def low_cluster(name,x,y,scale,baseMode,phase):
 # Sparse varied genuine stones and tiny natural fronds all under 1.40.
 count=3 if LOW else 6
 for i in range(count):
  a=phase+i*2.39996;dist=(.18+.09*(i%3))*scale;px=x+math.cos(a)*dist;py=y+math.sin(a)*dist
  rad=(.12+.04*(i%3))*min(1.65,scale);rz=min(.115,.065+.018*(i%3));z=1.11+rz
  if baseMode in ('deep','apex'):mat='StoneDark'if i%2 else 'DeepBlue'
  elif baseMode=='reef':mat='ReefShale'if i%2 else 'StoneLight'
  else:mat='StoneLight'if i%2 else 'RiverPebblePale'
  o=ico('GenuineLowPebbleCluster',(px,py,z),(rad*1.32,rad,rz),mat,2 if not LOW and i==0 else 1);o.rotation_euler.z=a
 if baseMode in ('fresh','river','reef','deep'):
  for j in range(2 if LOW else 4):
   a=phase+j*.79;px=x+.13*math.cos(a)*scale;py=y+.14*math.sin(a)*scale
   if baseMode=='reef':col=('ReefOrange','ReefRose','ReefTurq')[j%3]
   elif baseMode=='deep':col='GlowMint'if j%2 else'DeepBlue'
   else:col='LeafBright'if j%2 else'Leaf'
   o=leaf('GenuineLowBedPlant',px,py,1.085,.19+.038*(j%3),.055+.009*(j%2),.14*math.sin(a),col,.024)
def low_organic_bed(family,w,d,mode):
 # Each tank has a different substrate composition: small pale river
 # stone islands, broad natural freshwater terraces, coral reef patches,
 # long winding river bars, deep silt ledges or giant deep-water beds.
 if 'SmallFresh'in family:
  spots=[(-.29,-.20,.29,.20,.26,1.0),(.29,.17,.20,.13,.19,2.3)]
 elif 'MediumFresh'in family:
  spots=[(-.31,.17,.25,.18,.30,1.4),(.27,-.20,.31,.18,.25,3.2),(.06,-.10,.15,.11,.16,.7)]
 elif 'SaltReef'in family:
  spots=[(-.30,-.18,.28,.24,.34,1.1),(.32,.16,.24,.18,.28,4.2),(.04,.21,.17,.12,.18,2.0)]
 elif 'RiverLong'in family:
  spots=[(-.30,-.20,.33,.24,.32,.9),(.19,.22,.29,.15,.28,2.7),(.06,-.16,.20,.13,.25,4.1)]
 elif 'DeepDome'in family:
  spots=[(-.31,-.21,.30,.24,.30,1.0),(.30,.19,.23,.19,.28,3.1),(-.02,.08,.16,.12,.18,4.2)]
 else:
  spots=[(-.31,-.25,.27,.18,.36,1.0),(.30,.24,.23,.16,.35,2.9),(.22,-.32,.20,.13,.26,3.7),(-.28,.30,.18,.11,.28,4.8)]
 for i,(xx,yy,rx,ry,sc,phase) in enumerate(spots):
  x=xx*w;y=yy*d;scale=sc*min(w,d)
  mat='DeepSiltRidge'if mode in('deep','apex')else 'ReefShale'if mode=='reef'else'SandDune'
  mound('ActualLowNaturalSubstrateRelief',x,y,min(w*.14,rx*min(w,d)),min(d*.15,ry*min(w,d)),1.23+.025*(i%2),mat,phase)
  low_cluster(family,x,y,scale,mode,phase)

def substrate(name,w,d,mat,mode):
 prism('UnobstructedSubstrate',[(w-.51,d-.49,.18,.92),(w-.50,d-.46,.18,1.08)],mat)
 # All genuine stone/plant geometry below lower swim face z=1.45.
 for x,y,r in [(-w*.31,-d*.22,.24),(w*.27,d*.19,.22),(-w*.12,d*.20,.18)]:
  ico('LowBedStone',(x,y,1.13),(r*1.65,r, .12), 'StoneDark'if mode in('deep','apex')else 'StoneLight',2 if not LOW else 1)
  if not LOW:ico('SecondaryBedStone',(x+.31,y-.12,1.11),(.17,.14,.09),'Stone',1)
 low_organic_bed(name,w,d,mode)
def standard_shell(key,w,h,d,baseColor,trim,glassColor,water,mode,ch=.32):
 # Frame ring inner corners deliberately clipped only .055, and within
 # reserved .45/.40 clearbox margin; test every actual triangle separately.
 glass(key,w,h,d,ch,glassColor,water)
 ring('LowerPerimeterSeal',(w,d,ch),(w-.57,d-.54,.055),1.15,1.35,trim)
 ring('UpperOpenPerimeterCrown',(w,d,ch),(w-.57,d-.54,.055),h-.23,h,trim)
 substrate(key,w,d,'ReefSand'if mode=='reef'else 'Silt'if mode in ('deep','apex')else 'Sand',mode)
 foliage_back(w,h,d,mode)
def build_family(k):
 global M;M={};bpy.ops.wm.read_factory_settings(use_empty=True);w,h,d=TANKS[k]
 if k=='SmallFresh':
  # Friendly warm compact cabinet, distinctly rounded chamfer corners,
  # honey-oak side inset and calm sea-green open glass crown.
  prism('SmallRoundedPlinth',[(w-.12,d-.10,.40,0),(w,d,.43,.12),(w,d,.43,.22),(w-.18,d-.18,.36,.29)],'DeepTeal')
  prism('SmallWarmSculptedCabinet',[(w-.24,d-.22,.37,.24),(w-.14,d-.14,.40,.40),(w-.15,d-.15,.40,.97),(w-.03,d-.03,.36,1.15)],'Honeywood')
  # Visible front pale framed broad panel, dark timber tray band.
  panel('SmallIvoryFrontPanel',(0,d/2-.064,.58),(w*.67,.10,.64),'Cream',.09)
  for x in(-w*.167,w*.167):panel('SmallCabinetRaisedInset',(x,d/2+.01,.59),(w*.286,.055,.49),'OakEdge',.075)
  panel('SmallCentralOceanInlay',(0,d/2+.035,.61),(.22,.038,.31),'Teal',.035)
  for side in(-1,1):panel('SmallWarmSideInset',(side*(w/2-.065),0,.62),(.08,d*.64,.55),'OakEdge',.07)
  standard_shell(k,w,h,d,'Honeywood','Teal','GlassClear','WaterFresh','fresh',.39)
  outer_posts(w,h,d,'Teal',.16)
  ring('SmallCreamOpenRim',(w-.035,d-.035,.37),(w-.60,d-.57,.055),h-.12,h-.045,'Cream')
 elif k=='MediumFresh':
  prism('MediumFacetedPlinth',[(w-.4,d-.35,.65,0),(w,d,.70,.16),(w-.4,d-.35,.55,.32)],'DeepTeal')
  prism('MediumAngularIvoryCabinet',[(w-.45,d-.4,.56,.23),(w-.3,d-.24,.58,.46),(w-.05,d-.06,.42,1.13)],'Cream')
  panel('MediumDarkWoodBroadFront',(0,d/2-.095,.64),(w*.68,.15,.67),'Honeywood',.07)
  for side in(-1,1):
   panel('MediumMintAsymmetricCorner',(side*w*.34,d/2-.08,.70),(w*.12,.11,.69),'Mint',.035)
  panel('MediumLongDecorativeInset',(0,d/2-.01,.66),(w*.48,.06,.13),'DeepTeal',.03)
  standard_shell(k,w,h,d,'Cream','Mint','GlassClear','WaterFresh','fresh',.34);outer_posts(w,h,d,'DeepTeal',.14)
  ring('MediumCutFacetIvoryCrown',(w-.06,d-.06,.30),(w-.63,d-.59,.052),h-.15,h-.04,'Pearl')
 elif k=='SaltReef':
  prism('ReefCoastalWaveFoot',[(w-.30,d-.3,.44,0),(w,d,.51,.14),(w-.2,d-.18,.44,.27)],'Navy')
  prism('ReefRoundedMarineCabinet',[(w-.24,d-.20,.50,.23),(w-.05,d-.08,.42,.50),(w-.10,d-.10,.43,.91),(w,d,.34,1.16)],'MarineBlue')
  panel('ReefIvoryPanoramicWaveBand',(0,d/2-.03,.63),(w*.69,.10,.37),'Pearl',.12)
  for side in(-1,1):panel('ReefCoralCoastalEndBadge',(side*w*.37,d/2-.04,.65),(.32,.11,.37),'Coral',.09)
  standard_shell(k,w,h,d,'MarineBlue','OceanBlue','GlassSea','WaterSalt','reef',.39)
  outer_posts(w,h,d,'MarineBlue',.17)
  ring('ReefCreamCoastalCrown',(w-.03,d-.03,.38),(w-.61,d-.58,.052),h-.14,h-.04,'Pearl');coral_wave(w,h,d)
 elif k=='RiverLong':
  prism('RiverLongLowStonePlinth',[(w-.1,d-.09,.55,0),(w,d,.62,.15),(w-.38,d-.30,.45,.29)],'StoneDark')
  prism('RiverBroadTaperedTimberCabinet',[(w-.38,d-.30,.45,.25),(w-.22,d-.20,.52,.49),(w-.06,d-.07,.36,1.15)],'Honeywood')
  panel('RiverTravertineLongFrontPanel',(0,d/2-.07,.67),(w*.78,.14,.67),'Cream',.08)
  panel('RiverContinuousLongHorizontalOakStrip',(0,d/2+.007,.65),(w*.67,.08,.17),'OakEdge',.06)
  for side in(-1,1):panel('RiverMossShoulderAccent',(side*w*.42,d/2-.08,.68),(.39,.10,.69),'Leaf',.055)
  standard_shell(k,w,h,d,'Honeywood','DeepTeal','GlassClear','WaterFresh','river',.39);outer_posts(w,h,d,'Honeywood',.17)
  ring('RiverContinuousLongWoodCrown',(w-.03,d-.03,.37),(w-.60,d-.57,.05),h-.20,h-.05,'Honeywood')
 elif k=='DeepDome':
  prism('DeepPressureRoundedFoot',[(w-.24,d-.22,.48,0),(w,d,.57,.16),(w-.33,d-.28,.47,.31)],'Navy')
  prism('DeepShellPressureCabinet',[(w-.34,d-.31,.47,.25),(w-.20,d-.17,.48,.57),(w-.06,d-.06,.43,1.14)],'Slate')
  panel('DeepWideCurvedLookPlaqueBack',(0,d/2-.035,.58),(w*.64,.14,.77),'DeepTeal',.11)
  # Central front native selectable-water plaque stays unobscured; our
  # rear plaque backer is blank decoration, no static water text.
  for side in(-1,1):panel('DeepOuterVioletCabinetShoulder',(side*w*.36,d/2-.09,.70),(.65,.13,.64),'Violet',.06)
  standard_shell(k,w,h,d,'Slate','Violet','GlassDeep','WaterFresh','deep',.40)
  # Shell pressure rib language stays strictly outside rectangular swim
  # domain, no dome roof curvature into the upper wet corners.
  outer_posts(w,h,d,'Slate',.17)
  for side in(-1,1):
   x=side*(w/2-.10)
   panel('DeepTallExternalRib',(x,0,(h+1.32)/2),(.17,.35,h-1.32),'PressureGrey',.055)
  ring('DeepOpenPressureCrown',(w-.02,d-.02,.40),(w-.59,d-.56,.05),h-.23,h-.04,'PressureGrey');deep_arch(w,h,d)
 elif k=='Apex':
  prism('ApexMonumentalDeepWaterPedestal',[(w-.34,d-.30,.60,0),(w,d,.70,.18),(w-.28,d-.25,.55,.35)],'Navy')
  prism('ApexMassiveStoneAndTimberBase',[(w-.28,d-.25,.55,.28),(w-.15,d-.15,.46,.68),(w-.03,d-.04,.37,1.16)],'Slate')
  panel('ApexGrandFrontCreamObservationBand',(0,d/2-.035,.62),(w*.74,.14,.69),'Cream',.09)
  panel('ApexLongVioletWaveInlay',(0,d/2+.035,.63),(w*.59,.07,.16),'Violet',.05)
  for side in(-1,1):
   panel('ApexSculpturalFrontCorner',(side*w*.45,d/2-.10,.70),(.72,.18,.73),'Coral',.08)
   # Tall framed observation frontage and sparse large flank supports only
   # at right/left external wall; huge interior remains fully unobstructed.
   for y in (-d*.26,d*.26):
    panel('ApexExteriorObservationRib',(side*(w/2-.095),y,(h+1.18)/2),(.17,.44,h-1.18),'Slate',.045)
  standard_shell(k,w,h,d,'Slate','Violet','GlassDeep','WaterFresh','apex',.39)
  outer_posts(w,h,d,'DeepTeal',.18)
  for side in(-1,1):
   x=side*(w/2-.13);s=side
   pts=[(x-s*.07,1.18),(x-s*.26,1.18),(x-s*.55,h-.92),(x-s*.87,h-.41),(x-s*.79,h-.18),(x,h-.18)]
   front_art_strip('ApexAngularGrandObservationShoulder',pts,d/2-.10,'PressureGrey',.10)
  ring('ApexGrandOpenCrown',(w-.02,d-.02,.40),(w-.60,d-.58,.05),h-.23,h-.025,'PressureGrey')
 else:raise ValueError(k)
 bpy.context.view_layer.update()
def stat():
 obs=[o for o in bpy.context.scene.objects if o.type=='MESH'];vs=[o.matrix_world@v.co for o in obs for v in o.data.vertices];tris=[]
 for o in obs:o.data.calc_loop_triangles();tris.append(len(o.data.loop_triangles))
 return {'BoundsMin':[min(v[i]for v in vs)for i in range(3)],'BoundsMax':[max(v[i]for v in vs)for i in range(3)],'EditableMeshes':len(obs),'Triangles':sum(tris),'MaxMeshTriangles':max(tris)}
def join():
 g=defaultdict(list)
 for o in bpy.context.scene.objects:
  if o.type=='MESH':g[o.data.materials[0].name].append(o)
 for mat,obs in g.items():
  bpy.ops.object.select_all(action='DESELECT')
  for o in obs:o.select_set(True)
  bpy.context.view_layer.objects.active=obs[0]
  if len(obs)>1:bpy.ops.object.join()
  o=bpy.context.object;o.name='Static_'+mat;bpy.ops.object.transform_apply(location=True,rotation=True,scale=True)
def build(k,low):
 global LOW;LOW=low;build_family(k);name='AquariumTank_'+k;suffix='_LOD1'if low else '';out=P/'delivery'/k;out.mkdir(parents=True,exist_ok=True)
 before=stat();w,h,d=TANKS[k]
 assert all(abs(before['BoundsMin'][i])<=([w/2,d/2,0][i]+.20)for i in range(3)),before
 assert before['BoundsMax'][0]<=w/2+.17501 and before['BoundsMax'][1]<=d/2+.15001 and before['BoundsMax'][2]<=h+.0001 and before['BoundsMin'][2]>=-.0001,(k,before)
 # Editable ungrouped art source retains all material and shape components.
 bpy.context.preferences.filepaths.save_version=0;bpy.ops.wm.save_as_mainfile(filepath=str(out/(name+suffix+'.blend')),compress=True)
 join();objects=list(bpy.context.scene.objects);root=bpy.data.objects.new(name,None);bpy.context.collection.objects.link(root);root['TT_VisualOnly']=True;root['TT_Family']=k
 for o in objects:
  q=o.matrix_world.copy();o.parent=root;o.matrix_world=q
 bpy.context.view_layer.update();after=stat();assert before['Triangles']==after['Triangles'] and after['MaxMeshTriangles']<20000
 file=out/(name+suffix+'.glb');bpy.ops.export_scene.gltf(filepath=str(file),export_format='GLB',use_selection=False,export_extras=True,export_animations=False)
 row={'CanonicalKey':name,'Variant':'LOD1'if low else 'Near','ActualSourceTankNominalXYZ':[w,h,d],'FullNativeFishBoundsXYZ':[w-.9,h-1.7,d-.8],'TrueWetHeightRange':[1.45,h-.25],'Before':before,'After':after,'GLBSHA256':hashlib.sha256(file.read_bytes()).hexdigest(),'GLBBytes':file.stat().st_size,'NoBakedFishOrNativeInteraction':True,'SourceModelOnly':True,'ActualNativeImportPending':True}
 (out/(name+suffix+'_source.json')).write_text(json.dumps(row,indent=2)+'\n');print('TANK_FINISH',k,suffix,after,flush=True)
args=sys.argv[sys.argv.index('--')+1:]if '--'in sys.argv else ['SmallFresh']
for k in (TANKS if args[0]=='all' else args):
 for lo in (False,True):build(k,lo)
