"""Original stylized low-poly giant scenic assets. Ground-origin, Blender
(X,-RobloxZ,RobloxY), exported glTF Y-up. No active collision/gameplay.
Near/LOD uses explicit topology budgets: coarser tube/ring sides, fewer
secondary leaf/rib/trim details, retains silhouette size/ground origin."""
import bpy, math, random, json, hashlib, sys
from mathutils import Vector
from pathlib import Path
P=Path(__file__).resolve().parents[1];M=P/'models';R=P/'reports';I=P/'preview';RNG=random.Random(32791)
args=sys.argv[sys.argv.index('--')+1:] if '--' in sys.argv else []; keys=['Landmark_SunkenCrownTower_A','Landmark_PetrifiedRootSpire_A','Landmark_AncientWreckBow_A','Habitat_GiantFanGrove_A']
selected=[x for x in args if x in keys]
if selected:keys=selected
render_only='--render-only' in args

def mat(name,c,rough=.8,emit=0):
 m=bpy.data.materials.new(name);m.diffuse_color=(*c,1);m.use_nodes=True;b=m.node_tree.nodes.get('Principled BSDF');b.inputs['Base Color'].default_value=(*c,1);b.inputs['Roughness'].default_value=rough
 if emit:b.inputs['Emission Color'].default_value=(*c,1);b.inputs['Emission Strength'].default_value=emit
 return m

def mesh(name,v,f,mats,ids=None):
 me=bpy.data.meshes.new(name);me.from_pydata(v,[],f);me.update();o=bpy.data.objects.new(name,me);bpy.context.collection.objects.link(o)
 for m in mats:me.materials.append(m)
 if ids:
  for p,k in zip(me.polygons,ids):p.material_index=k%len(mats)
 uv=me.uv_layers.new(name='UVMap');xyz=[Vector(q) for q in v];minx=min(q.x for q in xyz);miny=min(q.y for q in xyz);minz=min(q.z for q in xyz);dx=max(1e-5,max(q.x for q in xyz)-minx);dy=max(1e-5,max(q.y for q in xyz)-miny);dz=max(1e-5,max(q.z for q in xyz)-minz)
 for p in me.polygons:
  n=p.normal;ax=max(range(3),key=lambda i:abs(n[i]))
  for li in p.loop_indices:
   a=xyz[me.loops[li].vertex_index];q=((a.x-minx)/dx,(a.y-miny)/dy) if ax==2 else ((a.y-miny)/dy,(a.z-minz)/dz) if ax==0 else ((a.x-minx)/dx,(a.z-minz)/dz);uv.data[li].uv=q
 return o

def prism(name,center,rx,ry,h,sides,mats,twist=.13,bevel=.12,seed=1):
 # true broad angular bevels, irregular faceted materials, closed stone
 rng=random.Random(seed);v=[];f=[];ids=[];angles=[2*math.pi*j/sides for j in range(sides)];var=[rng.uniform(.89,1.1) for j in angles];cx,cy,cz=center
 levels=[(0,.91,0),(bevel,1,0),(max(bevel,h-bevel),.92,twist),(h,.8,twist)]
 for iz,(zz,q,t) in enumerate(levels):
  for a,s in zip(angles,var):v.append((cx+rx*q*s*math.cos(a+t),cy+ry*q*s*math.sin(a+t),cz+zz+(rng.uniform(-.1,.1)*h if iz==3 else 0)))
 f.append(tuple(reversed(range(sides))));ids.append(0)
 for i in range(3):
  for j in range(sides):f.append((i*sides+j,i*sides+(j+1)%sides,(i+1)*sides+(j+1)%sides,(i+1)*sides+j));ids.append((1 if i in (0,2) else 0) if len(mats)>1 else 0)
 f.append(tuple(3*sides+j for j in range(sides)));ids.append(min(len(mats)-1,2))
 return mesh(name,v,f,mats,ids)

def tube(name,points,radii,sides,mats,seed=3,hollow=0):
 rng=random.Random(seed);ps=[Vector(p) for p in points];v=[];f=[];ids=[];n=len(ps);phase=rng.random()*2*math.pi
 def basis(i):
  t=(ps[min(i+1,n-1)]-ps[max(0,i-1)]).normalized();q=Vector((0,0,1)) if abs(t.z)<.93 else Vector((1,0,0));u=t.cross(q).normalized();w=t.cross(u).normalized();return u,w
 var=[rng.uniform(.89,1.11) for _ in range(sides)]
 for layer in range(2 if hollow else 1):
  for i,p in enumerate(ps):
   u,w=basis(i);rr=radii[i]*(hollow if layer else 1)
   for j in range(sides):
    a=phase+j*math.tau/sides+i*.07;v.append(tuple(p+rr*var[j]*(math.cos(a)*u+math.sin(a)*w)))
 for i in range(n-1):
  for j in range(sides):
   a,b=i*sides+j,i*sides+(j+1)%sides;c,d=(i+1)*sides+(j+1)%sides,(i+1)*sides+j;f.append((a,b,c,d));ids.append((j+i//3)%max(1,len(mats)-int(bool(hollow))))
 if hollow:
  off=n*sides
  for i in range(n-1):
   for j in range(sides):a,b=off+i*sides+j,off+i*sides+(j+1)%sides;c,d=off+(i+1)*sides+(j+1)%sides,off+(i+1)*sides+j;f.append((d,c,b,a));ids.append(len(mats)-1)
  for i in (0,n-1):
   for j in range(sides):a,b=i*sides+j,i*sides+(j+1)%sides;f.append((a,b,b+off,a+off) if i==n-1 else (b,a,a+off,b+off));ids.append(min(1,len(mats)-1))
 else:f += [tuple(reversed(range(sides))),tuple((n-1)*sides+j for j in range(sides))];ids += [0,min(1,len(mats)-1)]
 return mesh(name,v,f,mats,ids)

def box(name,center,size,mats,yaw=0,tilt=0):
 sx,sy,sz=[q*.5 for q in size];ca,sa=math.cos(yaw),math.sin(yaw);ct,st=math.cos(tilt),math.sin(tilt);v=[]
 for z in (-sz,sz):
  for x,y in ((-sx,-sy),(sx,-sy),(sx,sy),(-sx,sy)):
   xx,zz=x*ct+z*st,-x*st+z*ct;v.append((center[0]+xx*ca-y*sa,center[1]+xx*sa+y*ca,center[2]+zz))
 return mesh(name,v,[(3,2,1,0),(4,5,6,7),(0,1,5,4),(1,2,6,5),(2,3,7,6),(3,0,4,7)],mats,[0, min(1,len(mats)-1),0,0,min(2,len(mats)-1),0])

def crystal(name,p,r,h,mats,sides=5,yaw=0,lean=(0,0)):
 v=[];px,py,pz=p
 for iz in (0,1):
  for j in range(sides):a=yaw+j*math.tau/sides;v.append((px+r*math.cos(a)+(lean[0]*.65 if iz else 0),py+r*math.sin(a)+(lean[1]*.65 if iz else 0),pz+(h*.65 if iz else 0)))
 v.append((px+lean[0],py+lean[1],pz+h));f=[tuple(reversed(range(sides)))];ids=[0]
 for j in range(sides):f.extend([(j,(j+1)%sides,(j+1)%sides+sides,j+sides),(j+sides,(j+1)%sides+sides,len(v)-1)]);ids.extend([j%len(mats),(j+1)%len(mats)])
 return mesh(name,v,f,mats,ids)

def leaf(name,root,curve,w,mats,n=5,fan=False):
 # Actual broad sculptural tapered blade, front/back thickness, center rib.
 root=Vector(root);pts=[root+Vector(p) for p in curve];v=[];f=[];ids=[]
 for i,p in enumerate(pts):
  t=(pts[min(i+1,len(pts)-1)]-pts[max(i-1,0)]).normalized();u=t.cross(Vector((0,0,1)))
  if u.length<.01:u=Vector((1,0,0))
  u.normalize();a=i/(len(pts)-1);ww=w*(max(.07,math.sin(math.pi*(a*.92+.08)))**.7)*(1.16 if fan else 1);th=.10+.065*(1-a)
  v.extend([tuple(p-u*ww),tuple(p+Vector((0,0,th))),tuple(p+u*ww),tuple(p-Vector((0,0,th)))])
 for i in range(len(pts)-1):
  for j in range(4):f.append((4*i+j,4*i+(j+1)%4,4*(i+1)+(j+1)%4,4*(i+1)+j));ids.append(j%len(mats))
 f += [tuple(reversed(range(4))),tuple(4*(len(pts)-1)+j for j in range(4))];ids += [0,0]
 return mesh(name,v,f,mats,ids)

def crown(lod):
 stone=mat('Ancient warm sandstone with jade patina',(.49,.57,.45));face=mat('Rounded mineral jade stone edges',(.37,.61,.55));sand=mat('Pale honey sandstone ledge',(.82,.73,.47));dark=mat('Deep eroded stone recess',(.19,.30,.28));moss=mat('Soft aquatic moss green',(.22,.69,.35));brass=mat('Tarnished turquoise inlay',(.13,.78,.80));coral=mat('Small warm freshwater fan accents',(.88,.48,.23));mats=[stone,face,sand];s=8 if lod else 10
 # Broad stepped octagonal pedestal, original broken front steps.
 prism('01_BuriedFoundation',(0,0,0),6.3,4.7,.7,s,mats,.05,.17,11)
 prism('02_CrownPlinth',(0,.1,.63),5.65,4.28,.85,s,mats,.04,.18,12)
 prism('03_CrownDais',(0,.22,1.38),4.9,3.72,.46,s,mats,.03,.1,13)
 for j in range(4):box('WideErodedStep_%d'%j,(0,-4.6+j*.57,.25+j*.24),(5.2-j*.28,1.25,.5+j*.12),[stone,sand,face])
 # Four substantial tapering stone buttresses; one broken, others taller
 # offset for asymmetry. Slim central arch truly hollow, no solid rectangle.
 pillars=[(-3.05,-.65,8.3,1.03),(3.05,-.65,8.05,1.02),(-3.25,2.05,11.9,.93),(3.30,2.25,5.1,.95)]
 for i,(x,y,h,r) in enumerate(pillars):
  prism('PillarBase%d'%i,(x,y,1.75),r*1.56,r*1.48,.55,s,mats,.0,.12,30+i)
  pts=[(x,y,2.2),(x+.18,y+.11,3.4),(x-.10,y+.12,h*.68+1.23),(x+.25,y+.16,h)]
  tube('TaperedFlutedCrownPillar%d'%i,pts,[r,r*.91,r*.80,r*.76],s,[stone,face,stone,dark],s*29+i)
  for z in (2.42,h-.44):prism('CarvedPillarCollar%d_%.1f'%(i,z),(x,y,z),r*1.20,r*1.20,.36,s,[face,sand,face],0,.08,83+i)
  # Turquoise narrow decorative inset visible front, broad geometric panels.
  if not lod:box('WeatheredInlay%d'%i,(x,y-r*.85,4.1 if h>7 else 3.5),(.29,.14,2.5 if h>7 else 1.2),[brass,brass])
 # Actual voussoir-shaped stones shaped around huge arch; front plane, thickness.
 rad=3.1;th=1.04;zc=8.0;nn=7 if lod else 11
 for j in range(nn):
  a0=j*math.pi/nn+.010;a1=(j+1)*math.pi/nn-.010;vv=[]
  for y in (-1.44,.14):
   for rr,aa in ((rad-.55,a0),(rad+.55,a0),(rad+.55,a1),(rad-.55,a1)):
    off=.06*math.sin(j*2.3) if rr>rad else 0;vv.append(((rr+off)*math.cos(aa),y+.075*math.sin(j*1.3+aa),zc+(rr+off)*math.sin(aa)))
  mesh('TrueArchVoussoir_%02d'%j,vv,[(0,1,2,3),(4,7,6,5),(0,4,5,1),(1,5,6,2),(2,6,7,3),(3,7,4,0)],mats,[0,1,2,1,0,2])
 # Rear broken crown ledge and triangular stone roof fragment, not clipping front arch.
 box('SupportedBrokenUpperLintel',(-2.72,2.10,11.86),(2.34,1.56,.68),mats,yaw=.08,tilt=.11)
 box('CollapsedUpperLintelOnBed',(2.20,2.2,2.13),(2.48,1.22,.66),mats,yaw=-.36,tilt=.13)
 box('SplitFracturedWingFragment',(-1.49,2.14,2.24),(1.54,1.35,.58),mats,yaw=.37,tilt=-.14)
 # Distinct original carved crown recess / broad triangular stone glyphs.
 for i,x in enumerate((-3.05,3.05)):
  box('CarvedPillarReliefFrame%d'%i,(x,-1.47,4.55),(.92,.17,2.45),[face,sand,stone],tilt=.028*(i*2-1))
  box('TealRecessRelief%d'%i,(x,-1.60,4.47),(.43,.15,1.68),[brass,brass],tilt=.052*(i*2-1))
  for dz in (-.62,.62):box('ReliefCrownCrossbar%d_%.2f'%(i,dz),(x,-1.69,4.47+dz),(.72,.11,.14),[sand,brass],tilt=.02)
 prism('SingularAncientCrownSpike',(-3.2,2.1,12.03),1.25,1.08,1.55,s,[face,sand,stone],.21,.12,77)
 for j in range(3 if lod else 6):
  a=1.8+j*1.04;x=4.2*math.cos(a);y=3.05*math.sin(a);prism('BrokenStoneRemnant_%d'%j,(x,y,1.75),.73,.62,.5+.42*(j%3),5,mats,.25,.09,120+j)
 # Ground rooted broad aquatic sprigs; not a collider or collectable.
 for j in range(3 if lod else 5):
  a=j*math.tau/5+.3;ux,uy=math.cos(a),math.sin(a);root=(4.7*ux,3.6*uy,.65);leaf('AgeGreenFrond_%d'%j,root,[(0,0,0),(.30*ux,.30*uy,.66),(.70*ux,.70*uy,1.36),(1.06*ux,1.06*uy,2.03)],.36,[moss,face],4)
  if not lod and j%2==0:leaf('AncientWarmFan%d'%j,root,[(0,0,0),(.18*uy,-.18*ux,.46),(.54*uy,-.54*ux,1.24),(.86*uy,-.86*ux,1.65)],.28,[coral,moss],4)

def rootspire(lod):
 wood=mat('Petrified rich brown stone heartwood',(.30,.205,.135));edge=mat('Amber exposed mineral grain',(.49,.34,.20));bark=mat('Deep aged ochre bark ridge',(.33,.22,.13));dark=mat('Dark mineral hollow and fractured root',(.12,.115,.115));moss=mat('Olive emerald aquatic growth',(.19,.48,.27));stone=mat('Rooted bluegray bedrock stone',(.29,.42,.42));light=mat('Pale sediment strata',(.49,.57,.43));mint=mat('Mineral turquoise fungus',(.13,.68,.57),.72,.08);vio=mat('Small violet sessile fan',(.43,.27,.61));cyan=mat('Pale weathered root mineral',(.3,.61,.59));s=9 if lod else 14
 # Irregular attached bedrock lobes are integrated beneath roots, not a
 # perfect circular base/podium. Generous actual ground support.
 prism('BuriedRootStoneBed',(-.4,.2,-.04),4.9,4.5,.72,9 if lod else 12,[stone,light,stone],.17,.18,7)
 for i,(x,y) in enumerate(((3.5,2.1),(-3.3,-2.5),(3.8,-3.1),(-1.8,3.8))):prism('OrganicSedimentLobe%d'%i,(x,y,-.04),1.9,1.45,.47+.22*(i%2),6 if lod else 8,[stone,light,stone],.24,.13,9+i)
 # An ACTUAL hollow thick irregular trunk with lobed growth rings and a
 # crowned, splintered ragged break, not a smooth pipe with a flat cut.
 ps=[Vector(x)for x in [(0,0,.25),(.45,-.31,2.1),(.35,-.9,4.9),(-.52,-.72,7.4),(-1.69,.10,10.1),(-2.55,1.07,13.0),(-2.55,1.64,16.0),(-1.78,2.02,18.7),(-1.60,2.14,19.55)]];rads=[3.65,3.35,3.12,2.82,2.44,2.06,1.79,1.42,1.37];v=[];f=[];ids=[];n=len(ps)
 for layer in (0,1):
  for i,(q,r) in enumerate(zip(ps,rads)):
   for j in range(s):
    a=j*math.tau/s+i*.075;rr=r*(1+.10*math.sin(j*2.24+i*.37)+.085*math.cos(j*1.67-i*.8))*(.60 if layer else 1);zz=q.z
    if i==n-1:zz+=.7*math.sin(j*2.69)+.43*math.cos(j*1.08)
    elif i>0:zz+=.10*math.sin(j*2.37+i*.5)
    v.append((q.x+rr*math.cos(a),q.y+rr*math.sin(a),zz))
 for i in range(n-1):
  for j in range(s):
   a=i*s+j;b=i*s+(j+1)%s;c=(i+1)*s+(j+1)%s;d=(i+1)*s+j;f.extend([(a,b,c,d),(d+n*s,c+n*s,b+n*s,a+n*s)]);ids.extend([0 if (j+i)%4 else 1 if j%2==0 else 2,3])
 for i in (0,n-1):
  for j in range(s):a=i*s+j;b=i*s+(j+1)%s;f.append((a,b,b+n*s,a+n*s) if i else (b,a,a+n*s,b+n*s));ids.append(1 if i else 2)
 mesh('GiantRaggedHollowAncientTrunk',v,f,[wood,edge,bark,dark],ids)
 # True deep gnarled spiraling longitudinal bark ribs. Each broad rib winds
 # into the trunk/roots with a nonrepeating silhouette, not planar stripe.
 for i in range(6 if lod else 10):
  a=i*math.tau/(6 if lod else 10)+.31;path=[];rr=[]
  for j,q in enumerate(ps[:-1]):
   ang=a+j*.12+.10*math.sin(j*.79+i);r=rads[j]*(.92+.10*math.sin(i*2.29+j*.8));path.append((q.x+r*math.cos(ang),q.y+r*math.sin(ang),q.z+.10*math.cos(i+j)));rr.append((.28+.07*math.sin(i*1.75))*(1-j*.07))
  tube('CurledMineralBarkRidge%d'%i,path,rr,5 if lod else 8,[bark,edge,wood],900+i)
 # Large root canopy arms curl outward, some rise into natural hollow arcs.
 nr=5 if lod else 7
 for i in range(nr):
  a=i*math.tau/nr+.2;l=7.55+1.05*math.sin(i*2.4);q=[(.7*math.cos(a),.7*math.sin(a),4.55),(2.4*math.cos(a+.16),2.4*math.sin(a+.16),3.65),(4.5*math.cos(a+.20),4.5*math.sin(a+.20),1.75+.7*math.sin(i)),(l*.72*math.cos(a+.10),l*.72*math.sin(a+.10),1.2+.27*math.cos(i)),(l*.87*math.cos(a-.11),l*.87*math.sin(a-.11),.62),(l*math.cos(a-.24),l*math.sin(a-.24),.29)]
  tube('MassiveTwistingAncientRoot_%02d'%i,q,[1.30,1.15,.88,.57,.34,.12],s,[wood,bark,edge],100+i)
  if not lod:
   c=a+.35;rr=[q[2],(5.4*math.cos(c),5.4*math.sin(c),1.55),(6.8*math.cos(c+.17),6.8*math.sin(c+.17),.68),(8.45*math.cos(c+.22),8.45*math.sin(c+.22),.23)];tube('SecondaryCurlingRoot_%d'%i,rr,[.59,.47,.28,.09],7,[wood,bark,edge],210+i)
 # Sweeping asymmetric thick canopy branches with fractured solid tips and
 # spiraling lower knots; no identical hollow pipe ends.
 branches=[([(-.7,-.35,8.9),(1.6,.55,11.3),(3.25,1.52,13.2),(4.40,1.18,15.1),(4.58,.1,17.2)],[1.55,1.27,.92,.58,.26]),([(-2.1,.65,11.9),(-4.1,1.22,13.6),(-5.45,2.3,15.6),(-5.96,3.3,17.2),(-5.71,4.1,18.3)],[1.40,1.04,.74,.42,.22]),([(-2.54,1.62,15.4),(-1.0,3.85,17.6),(.35,4.5,19.55),(.55,4.35,20.65)],[1.20,.78,.43,.18])]
 for i,(pp,rr) in enumerate(branches):
  tube('UnevenFracturedCrownBranch%d'%i,pp,rr,s,[wood,bark,edge],490+i)
  if not lod:
   q=pp[-1];tube('BrokenWoodSplinter%d'%i,[pp[-2],(q[0]+.24,q[1]-.19,q[2]-.12),(q[0]-.20,q[1]-.27,q[2]+.45)],[.21,.15,.025],5,[edge,wood],550+i)
 # Broad asymmetric curved attached shelf fungi and moss clumps; one
 # glowing patch near bed and several moss layers high on root face.
 for i in range(5 if lod else 9):
  a=i*2.399;z=1.1+(i%5)*1.23;rr=2.95-.09*z;x=-.13*z+rr*math.cos(a);y=.07*z+rr*math.sin(a);radius=1.0+(i%3)*.28
  prism('LayeredAttachedShelfCap%d'%i,(x,y,z),radius,.75+radius*.12,.26+.05*(i%2),7,[moss,mint,mint if i%3 else vio],.19,.1,730+i)
  if not lod and i%2==0:prism('SmallerSecondaryMineralGrowth%d'%i,(x+.55*math.cos(a),y+.55*math.sin(a),z+.25),radius*.56,.56,.14,6,[moss,cyan,mint],.11,.07,760+i)
 # Actual root crevice colored mineral accents, rooted curved broad leaves
 # and trailing fronds integrated, no floating colored bars.
 for i in range(3 if lod else 5):
  a=i*2.399+.5;u=Vector((math.cos(a),math.sin(a),0));root=tuple(u*(4.6+.4*(i%2))+Vector((0,0,.45)));curve=[tuple(u*f+Vector((0,0,z))) for f,z in[(0,0),(.25,.95),(.72,2.40),(1.30,3.75),(1.45,4.35)]];leaf('RootGroveBroadCurvingFrond%d'%i,root,curve,.43+.06*(i%2),[moss,mint,moss],len(curve))
  if i%2==0:crystal('AncientMineralKnot%d'%i,tuple(u*4.36+Vector((0,0,.6))),.36,.86+(.25*i),[cyan,mint,stone],5,a,(.13*u.x,.13*u.y))

def wreck(lod):
 wood=mat('Weathered warm shattered hull timber',(.39,.26,.145));edge=mat('Pale torn mineral wood edge',(.68,.48,.255));dark=mat('Dark barnacle-wet inner oak',(.20,.15,.10));cyan=mat('Remnants of oxidized blue green paint',(.14,.47,.46));sea=mat('Deep emerald sea algae',(.11,.54,.34));stone=mat('Sediment rubble bedrock',(.31,.45,.45));sand=mat('Pale salt sediment',(.64,.68,.48));mint=mat('Bright aqua encrusting coral',(.17,.76,.69));pink=mat('Warm pink coral tips',(.85,.36,.45));peach=mat('Sunset orange sponge',(.86,.48,.20));ng=5 if lod else 8
 # Genuine jagged raised *wreck fragment*, with most of the aft side
 # planking missing, visible huge isolated ribs and broken torn plank ends.
 stations=[(-7.5,2.73,2.65,.17),(-5.65,3.16,3.28,.21),(-3.5,3.36,3.93,.28),(-.9,3.36,4.92,.33),(1.65,2.70,5.61,.46),(4.0,1.95,6.23,.73),(6.65,.66,6.90,1.39),(7.5,.13,7.55,2.12)]
 def vertex(st,sign,t,j,i):
  x,w,top,bot=st;y=sign*w*(.13+.87*math.sin(t*math.pi*.5));z=bot+(top-bot)*(t**.86)
  return x,y,z
 for sign in (-1,1):
  for i in range(ng):
   frac=(i+.5)/ng;t0=i/ng+.010;t1=(i+1)/ng-.010
   # Upper port wall is severely ripped away; starboard retains an uneven
   # larger mid-hull fragment, but not an intact boat. Lower keel planking
   # has several open gaps and buried remnants in both walls.
   if sign<0:
    start=0 if frac<.18 else 2 if frac<.35 else 4 if frac<.60 else 5 if i%3 else 6
   else:start=0 if frac<.18 else 1 if frac<.38 else 2 if frac<.65 else 3+(i%3)
   groups=[];g=[]
   for j in range(start,len(stations)-1):
    # Real missing plank intervals, irregular broken-off strakes.
    lost=(j==2 and i%3==1 and frac>.18) or (j==3 and sign<0 and frac>.38 and i%2==0) or (j==1 and frac<.35 and i%2==1)
    if lost:
     if g:groups.append(g);g=[]
     continue
    g.append(j)
   if g:groups.append(g)
   for gi,steps in enumerate(groups):
    verts=[];faces=[];ids=[];inds=list(range(steps[0],steps[-1]+2));
    for si,j in enumerate(inds):
     st=stations[j]
     for t in (t0,t1):
      x,y,z=vertex(st,sign,t,j,i);end=si in (0,len(inds)-1)
      if end and j<len(stations)-1:
       x+=.48*math.sin(i*1.61+t*7+sign*.6+gi*1.2)+(0.13 if t==t0 else -.15)*math.sin(j*2.7)
       z+=.10*math.sin(i*2.3+j)
      verts.extend([(x,y,z),(x,y-sign*.15,z)])
    for j in range(len(inds)-1):
     a=4*j;b=4*(j+1);faces.extend([(a,b,b+2,a+2),(a+3,b+3,b+1,a+1),(a+1,b+1,b,a),(a+2,b+2,b+3,a+3)]);ids.extend([1 if frac>.78 and (i+gi)%2==0 else 0,2,3,3])
    faces.extend([(0,2,3,1),(len(verts)-4,len(verts)-3,len(verts)-1,len(verts)-2)]);ids.extend([3,3]);mesh(('Port' if sign<0 else 'Starboard')+'WreckBrokenStrake_%02d_%d'%(i,gi),verts,faces,[wood,cyan,dark,edge],ids)
    if not lod and steps[0]>0 and i%2==0:
     p0=verts[0];p1=verts[2];q=Vector(p0);w=Vector(p1);c=(q+w)*.5;tube('SplitJaggedPlankEnd_%d_%d_%d'%(i,gi,sign),[tuple(c),tuple(c+Vector((-.42,sign*.05,.07))),tuple(c+Vector((-.65,sign*.06,.12)))],[.10,.07,.015],5,[edge,wood],47+i)
 # Strong warped open keel broken at aft, truly grounded. Raised jagged
 # prow forms largest recognizable sculpture, not intact marine boat hull.
 tube('BuriedBrokenKeelSpine',[(-7.65,0,.17),(-4.7,.03,.19),(-1.5,.03,.26),(1.8,0,.38),(4.6,0,.71),(7.23,0,1.98)],[.48,.50,.52,.44,.38,.3],7 if lod else 10,[wood,dark,edge],49)
 tube('TwistedRaisedProwStem',[(7.5,0,2.0),(7.77,-.02,3.2),(8.0,.12,4.72),(8.04,.14,6.4),(7.67,.08,8.05)],[.42,.44,.47,.48,.24],7 if lod else 9,[wood,edge,cyan],70)
 tube('FracturedProwTerminal',[(8.02,.13,6.44),(7.66,.09,7.95),(7.88,.31,8.56)],[.22,.13,.017],5,[edge,wood],71)
 # Exposed ribs have uneven missing sides; broad actual openings reveal
 # skeleton through ripped hull. Remnants of aft frames stand isolated.
 rr=[stations[i] for i in (0,2,3,5,6)] if lod else stations[:-1]
 for i,(x,w,top,bot) in enumerate(rr):
  ptop=top*(.64 if i%3==0 and i<4 else .96);stop=top*(.65 if i%4==2 and i<5 else 1.03)
  path=[(x,-w*.88,ptop+.13),(x,-w*.74,ptop*.70),(x,-w*.53,max(bot+.26,top*.38)),(x,0,bot+.05),(x,w*.58,max(bot+.26,top*.37)),(x,w*.83,stop*.70),(x,w,stop+.12)]
  tube('ExposedUnevenCurvedRib%02d'%i,path,[.22,.27,.30,.33,.30,.26,.17],6 if lod else 8,[wood,edge,wood],82+i)
  if not lod and i%2==0:tube('RibSplinteredTip%d'%i,[path[1],(x-.15,path[0][1],ptop+.19),(x-.42,path[0][1]-.09,ptop+.62)],[.14,.08,.015],5,[edge,wood],88+i)
 # Sparse broken deck patches with exposed beam ends, not a new full deck.
 for i in range(3 if lod else 5):
  x=1.45+i*.62;box('ShatteredForwardDeckPatch%d'%i,(x,.12,1.02+x*.11),(1.18,2.4-i*.17,.23),[wood,edge,dark],yaw=.14*math.sin(i))
 for j in range(3):box('DetachedBuckledBeam%d'%j,(-6.7+j*1.55,-.45+j*.20,.26+j*.08),(.34,3.0-j*.18,.37),[wood,edge],yaw=.34*(j-1),tilt=.12*(j-1))
 tube('LargeBrokenLeaningMastStump',[(-1.45,.1,.83),(-1.24,.11,3.5),(-1.83,.78,6.25),(-2.65,1.25,9.37)],[.66,.54,.44,.24],8 if lod else 10,[wood,edge,dark],219)
 tube('FracturedMastShard',[(-1.83,.78,6.25),(-2.58,1.25,9.37),(-2.75,1.06,9.86)],[.24,.14,.020],5,[edge,wood],220)
 tube('CollapsedWoodenSpar',[(-5.95,-1.65,.31),(-3.35,-.92,.75),(-.60,.95,1.05)],[.25,.21,.13],6 if lod else 8,[wood,edge,wood],221)
 # Real organic encrustation rooted visibly to hull scars/rib bottoms and
 # uneven small sediment mounds, not a neat decorative podium.
 for i,(x,y,z,h) in enumerate([(-5.4,-2.4,.44,2.25),(-2.7,-2.22,.53,2.7),(1.1,-2.48,1.18,1.95),(4.55,-1.37,1.84,2.15),(-1.0,2.54,1.19,2.5)]):
  prism('AttachedSedimentLobe%d'%i,(x,y,max(0,z-.55)),.90,1.0,.45+.1*(i%2),6,[stone,sand,stone],.3,.12,200+i)
  ap=(x,y,z);a=1.2+i*2.37;u=Vector((math.cos(a),math.sin(a),0));curve=[tuple(u*k+Vector((0,0,zz)))for k,zz in[(0,0),(.24,.6),(.6,h*.65),(.92,h)]];leaf('AttachedBroadSeaGrowth%d'%i,ap,curve,.36+.05*(i%2),[sea,mint,sea],len(curve),True)
  if i%2==0 or not lod:
   # Open flared sponge colony, asymmetrical color, visibly attached.
   q=(x+.38,y-.19,z+.05);tube('AttachedColorfulCoralSponge%d'%i,[q,(q[0]-.15,q[1]-.10,q[2]+.56),(q[0]-.36,q[1]-.21,q[2]+1.06),(q[0]-.48,q[1]-.24,q[2]+1.41)],[.28,.34,.24,.39],7 if lod else 9,[peach,pink,peach,sea],240+i,.56)

def fan(lod):
 stone=mat('Freshwater irregular slate bed',(.24,.43,.42));sand=mat('Weathered sediment edges',(.55,.63,.48));stem=mat('Rich deep green stalk',(.08,.34,.19));mint=mat('Luminous jade fan blade',(.20,.75,.46),.76,.035);emerald=mat('Emerald blade side',(.10,.56,.30));teal=mat('Teal broad fan',(.10,.66,.65));purple=mat('Violet and lilac fan',(.51,.28,.63));purple2=mat('Subdued purple frond face',(.40,.22,.54));coral=mat('Warm coral-orange sponge',(.83,.40,.19),.72,.04);coral2=mat('Soft orange sponge facets',(.70,.31,.14));cyan=mat('Pale jade fan tips',(.36,.83,.68));s=6 if lod else 9
 # Irregular merged-looking small ledge/stone bank, never a perfect potted
 # circular stand. Uneven silhouettes sit on the actual ground pivot.
 prism('LowIrregularGroveBed',(-.65,.4,0),3.75,3.35,.55,8 if lod else 11,[stone,sand,stone],.18,.12,35)
 for i,(x,y,rx,ry,h) in enumerate([(2.3,1.5,1.9,1.4,.5),(-2.8,-1.7,1.65,1.42,.46),(1.1,-2.1,1.65,1.35,.32)]):prism('NaturalHoldfastStone%d'%i,(x,y,0),rx,ry,h,6 if lod else 8,[stone,sand,stone],.21,.10,36+i)
 # Tall supple visibly bent backbone stalks; distinct group has three
 # large canopy fans, shorter juveniles and broad fan-like feather lobes.
 stalks=[(-2.4,.1,7.2,12),(1.8,.35,9.35,27),(.0,-2.15,5.8,74),(1.05,1.7,8.1,32),(-1.35,2.1,6.4,78)]
 for i,(x,y,h,aa) in enumerate(stalks):
  a=math.radians(aa+i*67);u=Vector((math.cos(a),math.sin(a),0));side=Vector((-u.y,u.x,0));base=Vector((x,y,.33));pts=[base,base+u*.42+side*.1+Vector((0,0,h*.24)),base+u*1.18+side*.42+Vector((0,0,h*.55)),base+u*1.80+side*.15+Vector((0,0,h*.79)),base+u*2.06-side*.18+Vector((0,0,h*.96))];tube('OrganicGiantFanStalk%d'%i,[tuple(v) for v in pts],[.31,.24,.19,.14,.065],s,[stem,emerald,stem],85+i)
  clusters=2 if lod else 3
  for j in range(clusters):
   frac=.35+j*.245;fz=h*frac;ang=a+(j%2*2-1)*1.35;d=Vector((math.cos(ang),math.sin(ang),0));center=base+u*(.45+j*.52)+side*(.16*j)+Vector((0,0,fz));ll=(1.75+.38*j)*(1 if i%2 else .88);lobes=3 if lod else 5
   palette=([mint,emerald,mint] if i%3==0 else [teal,mint,teal] if i%3==1 else [purple,purple2,purple])
   # Organic broad multi-lobed fanning leaves with tapered tips/curved ribs.
   for k in range(lobes):
    theta=ang+(k-(lobes-1)/2)*(.47 if lod else .31);dd=Vector((math.cos(theta),math.sin(theta),0));length=ll*(1-.16*abs(k-(lobes-1)*.5));rise=(.75+.19*j)*(1+.15*math.cos(k));curve=[tuple(dd*m+Vector((0,0,zz))) for m,zz in [(0,0),(length*.22,.20),(length*.53,rise*.47),(length*.8,rise*.90),(length,rise*1.18)]];leaf('ScallopedOrganicFan%d_%d_%d'%(i,j,k),tuple(center),curve,(.29+.07*j)*(1-.08*abs(k-(lobes-1)*.5)),palette,len(curve),True)
    if not lod and k==lobes//2:tube('OrganicLeafMidrib%d_%d'%(i,j),[tuple(center+Vector(v)+Vector((0,0,.045)))for v in curve],[.045,.048,.04,.028,.011],5,[stem,emerald],425+i*11+j)
 # Attached organic open sponge funnels, distinct varying height, shape and
 # hue. Organic flared crowns, no repeated straight candy-striped columns.
 for i in range(3 if lod else 5):
  a=i*2.399;rr=2.55+(i%2)*.42;x=rr*math.cos(a);y=rr*math.sin(a);h=2.4+.65*(i%3);dx=.75*math.cos(a);dy=.75*math.sin(a);palette=[coral,coral2,coral,stem] if i%2==0 else [purple,purple2,purple,stem]
  tube('OrganicSpongeFlaredFunnel%d'%i,[(x,y,.28),(x+dx*.15,y+dy*.15,h*.32),(x+dx*.49,y+dy*.49,h*.67),(x+dx,y+dy,h*.96)],[.49,.56,.43,.71],7 if lod else 10,palette,300+i,.68)
 # Juvenile dense low rosette across visible bank, asymmetrical varied sizes.
 for i in range(4 if lod else 7):
  a=i*2.399+.36;d=Vector((math.cos(a),math.sin(a),0));L=2.65+.42*math.sin(i*1.4);curve=[tuple(d*k+Vector((0,0,z)))for k,z in[(0,0),(.65,.4),(L*.56,.77),(L*.85,1.65),(L,2.21+.27*math.cos(i))]];leaf('JuvenileLowerFan%d'%i,(.12,-.32,.24),curve,.48+.08*(i%3),[teal,mint,emerald],len(curve),True)

funcs={'Landmark_SunkenCrownTower_A':crown,'Landmark_PetrifiedRootSpire_A':rootspire,'Landmark_AncientWreckBow_A':wreck,'Habitat_GiantFanGrove_A':fan}

def reset():
 bpy.ops.wm.read_factory_settings(use_empty=True);bpy.context.preferences.filepaths.save_version=0

def bounds(obs):
 vv=[o.matrix_world@v.co for o in obs for v in o.data.vertices];lo=[min(v[i] for v in vv) for i in range(3)];hi=[max(v[i] for v in vv) for i in range(3)];r=max(math.hypot(v.x,v.y) for v in vv);return lo,hi,r

def tri(o):o.data.calc_loop_triangles();return len(o.data.loop_triangles)
def light(name,loc,power,color,size,at):
 d=bpy.data.lights.new(name,'AREA');d.energy=power;d.color=color;d.shape='DISK';d.size=size;o=bpy.data.objects.new(name,d);bpy.context.collection.objects.link(o);o.location=loc;o.rotation_euler=(Vector(at)-o.location).to_track_quat('-Z','Y').to_euler()

def hero(path,lo,hi,r):
 S=bpy.context.scene;h=hi[2];at=(0,0,(hi[2]+lo[2])*.52);modelpts=[o.matrix_world@v.co for o in bpy.context.scene.objects if o.type=='MESH' for v in o.data.vertices];wa=bpy.data.worlds.new('Preview teal world');wa.use_nodes=True;wa.node_tree.nodes.get('Background').inputs[0].default_value=(.028,.14,.20,1);wa.node_tree.nodes.get('Background').inputs[1].default_value=.7;S.world=wa
 light('Key tropical soft light',(r*1.1,-r*1.9,h*1.35+8),310*r,(1,.91,.76),r*1.8,at);light('Warm low side',(-r*1.6,-r*.65,h*.65+5),150*r,(.89,.83,.64),r*1.6,at);light('Bright cyan edge',(r*.4,r*1.9,h*.98),190*r,(.35,.88,1),r*1.25,at)
 ground=mat('Preview only neutral bed',(.12,.23,.25));bpy.ops.mesh.primitive_plane_add(size=max(120,r*13),location=(0,0,min(-.12,lo[2]-.12)));bpy.context.object.data.materials.append(ground)
 d=bpy.data.cameras.new('Hero');o=bpy.data.objects.new('Hero',d);bpy.context.collection.objects.link(o);o.location=(r*1.42,-r*2.28,h*.88+2);o.rotation_euler=(Vector(at)-o.location).to_track_quat('-Z','Y').to_euler();d.type='ORTHO';rot=o.rotation_euler.to_matrix();right=rot@Vector((1,0,0));up=rot@Vector((0,1,0));xs=[(v-o.location).dot(right)for v in modelpts];ys=[(v-o.location).dot(up)for v in modelpts];o.location+=right*((max(xs)+min(xs))*.5)+up*((max(ys)+min(ys))*.5);d.ortho_scale=max(max(xs)-min(xs),max(ys)-min(ys))*1.16;S.camera=o
 S.render.engine='CYCLES';S.cycles.samples=18;S.cycles.adaptive_threshold=.055;S.cycles.use_denoising=False;S.cycles.max_bounces=4;S.cycles.diffuse_bounces=2;S.cycles.glossy_bounces=1;S.render.resolution_x=768;S.render.resolution_y=768;S.render.resolution_percentage=100;S.render.image_settings.file_format='PNG';S.render.filepath=str(path);S.view_settings.view_transform='AgX';S.view_settings.look='AgX - Medium High Contrast';S.view_settings.exposure=.2;bpy.ops.render.render(write_still=True)

records=[]
manifest=R/'MajesticEnvironmentManifest.json'
if manifest.exists() and not render_only:records=[r for r in json.loads(manifest.read_text())['Assets'] if r['Key'].removesuffix('_LOD1') not in keys]
if render_only:
 for key in keys:
  reset();file=M/(key+'.glb');bpy.ops.import_scene.gltf(filepath=str(file));obs=[o for o in bpy.context.scene.objects if o.type=='MESH'];assert len(obs)==1;lo,hi,r=bounds(obs);hero(I/(key+'_Actual.png'),lo,hi,r);print('ACTUAL FRESH-IMPORT HERO',key,flush=True)
 sys.exit(0)
for key in keys:
 for lod in (False,True):
  reset();funcs[key](lod);obs=list(bpy.context.scene.objects);assert obs and all(o.type=='MESH' for o in obs);bpy.context.view_layer.update();lo,hi,r=bounds(obs);count=[tri(o) for o in obs];assert max(count)<20000 and lo[2] >= (-.75 if key=='Landmark_PetrifiedRootSpire_A' else -.45),(key,lo,count)
  name=key+('_LOD1' if lod else '');S=bpy.context.scene;S['TT_MajesticOceanDecorativeCandidate']=True;S['TT_ArtOnlyNoCollider']=True;S['TT_GroundOrigin']=True;S['TT_AssetKey']=name
  bpy.ops.wm.save_as_mainfile(filepath=str(M/(name+'.blend')));editable_mesh_count=len(obs);bpy.ops.object.select_all(action='SELECT');bpy.context.view_layer.objects.active=obs[0];bpy.ops.object.join();game=bpy.context.object;game.name=name;game.data.name=name+'_JoinedGameMesh';assert tri(game)==sum(count)<20000;bpy.ops.export_scene.gltf(filepath=str(M/(name+'.glb')),export_format='GLB',export_yup=True,export_materials='EXPORT',export_texcoords=True,export_normals=True)
  path=M/(name+'.glb');q={'Key':name,'BoundsBlender':[lo,hi],'HorizontalRadius':r,'Height':hi[2]-lo[2],'MaxTop':hi[2],'FacesTriangles':sum(count),'MaxMeshTriangles':sum(count),'MeshCount':1,'EditableSourceMeshCount':editable_mesh_count,'SHA256':hashlib.sha256(path.read_bytes()).hexdigest(),'Path':str(path.relative_to(P)),'Authority':'Decorative source proposal only. No native collision, spawn or interaction.'};records.append(q);print('MAJESTIC ACTUAL',name,q,flush=True);(R/'MajesticEnvironmentManifest.json').write_text(json.dumps({'Assets':records,'Note':'Actual original geometry and explicit coarse LOD. Native candidate only.'},indent=2))
print('COMPLETE',len(records),flush=True)
