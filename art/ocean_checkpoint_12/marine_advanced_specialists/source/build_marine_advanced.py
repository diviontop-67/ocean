#!/usr/bin/env python3
"""Distinct original procedural marine species, artist-only. +X forward,
+Z Blender up, skinned closed weighted low-poly geometry, one original
color-only atlas. Seahorse has a genuinely curved upright skeleton."""
from pathlib import Path
import argparse, math,json,sys,hashlib
import numpy as np,bpy
from mathutils import Vector,Quaternion
sys.path.insert(0,str(Path(__file__).resolve().parent))
import build_creatures as base
P=Path(__file__).resolve().parents[1];TAU=math.tau
sha=lambda p:hashlib.sha256(p.read_bytes()).hexdigest()
assert sha(Path(base.__file__))=='761a4506797774c85fdb32f37c723e3440c33babbc574ba6b84dbf30b0e30eb2'
# Profile: normalized backward t, transverse half-width, dorsal height,
# ventral height. Deliberately different body volumes, not a recolor.
S={
'Hammerhead':dict(common='Hammerhead Shark',scientific='Sphyrna mokarran',key='Fish_HammerheadShark_A',L=9.0,period=1.38,eye=(.057,.010,.012),gill=.211,profile=[(0,.142,.018,.018),(.016,.182,.026,.027),(.040,.187,.032,.030),(.067,.178,.033,.032),(.095,.139,.034,.032),(.120,.088,.040,.038),(.170,.064,.052,.054),(.25,.068,.077,.073),(.39,.066,.075,.068),(.52,.052,.062,.056),(.65,.036,.043,.042),(.76,.022,.031,.030),(.86,.012,.016,.015)],colors=((.23,.38,.43),(.48,.64,.66),(.90,.91,.81)),fin=(.31,.48,.51),finEnd=(.19,.31,.36),iris=(.91,.63,.24),wave=(3,4,6,9,14),finamp=6,tail=[(.855,.016),(.886,.065),(.943,.171),(1,.202),(.978,.120),(.935,.005),(.974,-.076),(.987,-.115),(.950,-.100),(.888,-.047),(.855,-.014)],fins=[('Dorsal',.28,.52,[(.28,.073),(.338,.238),(.371,.226),(.404,.165),(.453,.108),(.52,.066)],1),('DorsalRear',.72,.82,[(.72,.033),(.755,.073),(.785,.058),(.82,.021)],1),('Anal',.71,.83,[(.71,-.030),(.75,-.067),(.79,-.051),(.83,-.017)],-1)],pec=(.245,.30,[(.245,.057,-.035),(.314,.133,-.061),(.445,.211,-.087),(.470,.157,-.077),(.401,.089,-.056),(.32,.052,-.03)]),pelv=(.556,.092,.112),url='https://www.floridamuseum.ufl.edu/discover-fish/species-profiles/great-hammerhead/'),
'LeopardShark':dict(common='Leopard Shark',scientific='Triakis semifasciata',key='Fish_LeopardShark_A',L=6.5,period=1.12,eye=(.122,.017,.014),gill=.214,profile=[(0,.020,.009,.014),(.03,.042,.023,.022),(.065,.058,.035,.033),(.12,.066,.043,.036),(.20,.065,.051,.045),(.32,.061,.060,.053),(.46,.052,.053,.050),(.60,.038,.044,.038),(.72,.024,.031,.026),(.80,.015,.021,.019),(.87,.011,.015,.013)],colors=((.48,.44,.36),(.75,.67,.51),(.92,.87,.68)),fin=(.50,.43,.34),finEnd=(.68,.61,.48),iris=(.89,.74,.39),wave=(2.5,4.5,7.5,11,16),finamp=7,tail=[(.87,.014),(.908,.068),(.96,.144),(1,.154),(.979,.088),(.95,.005),(.99,-.061),(.98,-.086),(.943,-.075),(.897,-.045),(.87,-.012)],fins=[('Dorsal',.36,.53,[(.36,.058),(.401,.155),(.429,.15),(.471,.107),(.53,.048)],1),('DorsalRear',.63,.77,[(.63,.042),(.668,.108),(.703,.098),(.742,.061),(.77,.028)],1),('Anal',.69,.81,[(.69,-.034),(.725,-.076),(.764,-.063),(.81,-.018)],-1)],pec=(.23,.115,[(.23,.06,-.031),(.285,.13,-.062),(.385,.177,-.082),(.41,.137,-.075),(.344,.086,-.051),(.29,.05,-.03)]),pelv=(.55,.061,.105),url='https://www.floridamuseum.ufl.edu/discover-fish/species-profiles/leopard-shark/'),
'MantaRay':dict(common='Manta Ray',scientific='Mobula birostris',key='Fish_GiantMantaRay_A',L=9.0,period=1.85,eye=(.087,.022,.012),gill=.225,profile=[(0,.043,.018,.013),(.025,.077,.028,.021),(.06,.101,.042,.034),(.13,.125,.061,.049),(.22,.147,.074,.057),(.36,.137,.065,.049),(.48,.091,.043,.034),(.56,.033,.026,.018),(.62,.012,.014,.012),(.72,.008,.009,.008),(.84,.006,.007,.006),(.96,.004,.004,.004),(1,.001,.001,.001)],colors=((.08,.15,.22),(.16,.30,.38),(.91,.92,.84)),fin=(.09,.17,.24),finEnd=(.13,.25,.32),iris=(.70,.50,.22),wave=(.8,1.2,1.8,3,6),finamp=21,tail=[],fins=[('Dorsal',.53,.64,[(.53,.027),(.565,.057),(.596,.046),(.64,.013)],1)],pec=None,pelv=(.47,.055,.115),url='https://www.fisheries.noaa.gov/species/giant-manta-ray'),
'BluefinTuna':dict(common='Bluefin Tuna',scientific='Thunnus thynnus',key='Fish_BluefinTuna_A',L=6.8,period=.80,eye=(.124,.032,.023),gill=.235,profile=[(0,.014,.011,.020),(.035,.045,.043,.043),(.085,.071,.067,.075),(.15,.091,.094,.100),(.24,.111,.132,.122),(.35,.119,.143,.143),(.46,.108,.129,.132),(.57,.079,.103,.104),(.69,.044,.066,.064),(.79,.020,.030,.030),(.88,.010,.013,.013)],colors=((.11,.28,.40),(.45,.70,.76),(.92,.93,.86)),fin=(.20,.37,.49),finEnd=(.35,.56,.60),iris=(.80,.62,.24),wave=(1.4,2.3,3.9,7,16),finamp=5,tail=[(.88,.013),(.910,.09),(.975,.195),(1,.214),(.972,.131),(.926,.013),(.973,-.130),(1,-.215),(.976,-.191),(.91,-.089),(.88,-.014)],fins=[('Dorsal',.27,.48,[(.27,.133),(.304,.237),(.337,.217),(.385,.170),(.43,.139),(.48,.118)],1),('DorsalRear',.55,.65,[(.55,.108),(.589,.168),(.617,.135),(.65,.079)],1),('Anal',.55,.66,[(.55,-.109),(.585,-.166),(.625,-.146),(.66,-.075)],-1)],pec=(.238,.13,[(.238,.095,-.047),(.286,.149,-.080),(.393,.189,-.126),(.400,.137,-.111),(.322,.109,-.069),(.275,.086,-.042)]),pelv=(.38,.035,.089),url='https://www.fisheries.noaa.gov/species/western-atlantic-bluefin-tuna'),
'Barracuda':dict(common='Barracuda',scientific='Sphyraena barracuda',key='Fish_GreatBarracuda_A',L=6.9,period=.93,eye=(.141,.028,.018),gill=.219,profile=[(0,.008,.006,.012),(.025,.019,.015,.022),(.060,.031,.028,.036),(.10,.041,.042,.044),(.17,.050,.058,.055),(.23,.052,.063,.058),(.36,.052,.064,.057),(.49,.045,.057,.051),(.62,.035,.046,.042),(.74,.022,.027,.024),(.82,.014,.018,.017),(.89,.010,.010,.010)],colors=((.27,.40,.36),(.61,.76,.68),(.91,.93,.81)),fin=(.46,.61,.53),finEnd=(.73,.81,.71),iris=(.88,.70,.28),wave=(2.4,3.7,6,10,17),finamp=6,tail=[(.89,.011),(.923,.064),(.985,.127),(1,.132),(.979,.087),(.95,.005),(.979,-.082),(1,-.131),(.979,-.13),(.919,-.062),(.89,-.01)],fins=[('Dorsal',.40,.52,[(.40,.058),(.429,.127),(.457,.110),(.493,.078),(.52,.047)],1),('DorsalRear',.68,.80,[(.68,.039),(.709,.087),(.749,.075),(.80,.021)],1),('Anal',.68,.80,[(.68,-.036),(.709,-.085),(.749,-.073),(.80,-.020)],-1)],pec=(.22,.062,[(.22,.05,-.031),(.264,.085,-.053),(.343,.103,-.067),(.35,.071,-.059),(.28,.046,-.034)]),pelv=(.41,.024,.068),url='https://www.floridamuseum.ufl.edu/discover-fish/species-profiles/great-barracuda/'),
'ReefGrouper':dict(common='Nassau Grouper',scientific='Epinephelus striatus',key='Fish_NassauGrouper_A',L=4.7,period=1.24,eye=(.135,.047,.025),gill=.225,profile=[(0,.032,.025,.027),(.035,.070,.055,.059),(.085,.096,.088,.086),(.16,.115,.123,.111),(.25,.134,.167,.144),(.36,.138,.181,.154),(.48,.127,.160,.143),(.59,.102,.122,.107),(.70,.062,.075,.064),(.79,.032,.043,.037),(.86,.018,.022,.021)],colors=((.46,.27,.24),(.80,.60,.45),(.94,.78,.62)),fin=(.59,.34,.27),finEnd=(.80,.58,.37),iris=(.95,.66,.30),wave=(1.6,2.7,4.6,8,12),finamp=11,tail=[(.86,.023),(.902,.08),(.946,.132),(.985,.123),(1,.074),(.998,0),(1,-.076),(.985,-.125),(.946,-.128),(.90,-.078),(.86,-.02)],fins=[('Dorsal',.25,.73,[(.25,.167),(.285,.248),(.306,.199),(.334,.242),(.356,.197),(.386,.227),(.414,.193),(.442,.21),(.47,.175),(.50,.195),(.54,.182),(.58,.151),(.63,.13),(.67,.10),(.73,.062)],1),('Anal',.59,.79,[(.59,-.108),(.631,-.171),(.685,-.15),(.742,-.086),(.79,-.034)],-1)],pec=(.235,.08,[(.235,.104,-.038),(.290,.154,-.062),(.379,.181,-.112),(.455,.156,-.142),(.444,.112,-.108),(.363,.087,-.074),(.29,.08,-.041)]),pelv=(.35,.039,.135),url='https://www.floridamuseum.ufl.edu/discover-fish/species-profiles/nassau-grouper/'),
'Seahorse':dict(common='Lined Seahorse',scientific='Hippocampus erectus',key='Fish_LinedSeahorse_A',L=3.0,period=1.92,eye=(.132,.019,.023),gill=.241,profile=[(0,.012,.014,.013),(.045,.019,.027,.022),(.083,.025,.029,.031),(.13,.053,.065,.06),(.18,.064,.075,.061),(.235,.054,.059,.047),(.28,.029,.029,.033),(.34,.046,.048,.056),(.39,.064,.058,.083),(.46,.070,.067,.100),(.53,.059,.056,.087),(.58,.039,.039,.058),(.64,.025,.027,.035),(.71,.018,.020,.020),(.79,.014,.015,.015),(.87,.011,.012,.011),(.95,.006,.007,.007),(1,.002,.003,.002)],colors=((.55,.27,.16),(.84,.48,.21),(.94,.69,.34)),fin=(.76,.52,.27),finEnd=(.94,.81,.49),iris=(.90,.69,.30),wave=(1.5,2,3,5,7),finamp=13,tail=[],fins=[('Dorsal',.41,.61,[(.41,.066),(.445,.105),(.49,.114),(.536,.101),(.58,.075),(.61,.035)],1),('Anal',.57,.63,[(.57,-.057),(.594,-.095),(.62,-.066),(.63,-.034)],-1)],pec=(.225,.055,[(.225,.047,-.022),(.256,.073,-.023),(.303,.087,-.050),(.312,.057,-.039),(.26,.038,-.02)]),pelv=None,url='https://www.floridamuseum.ufl.edu/discover-fish/species-profiles/lined-seahorse/')
}

def atlas(s,key,out,res=512):
 yy,xx=np.mgrid[0:res,0:res].astype('float32');U=(xx+.5)/res;V=(yy+.5)/res;t=np.clip((U-.025)/.69,0,1);ang=(V-.025)/.95*TAU-math.pi*.5;top=np.sin(ang);side=np.cos(ang);mix=base.mix;sm=base.smooth
 rgb=mix(np.tile(s['colors'][2],(res,res,1)),np.asarray(s['colors'][1]),sm(top,-.7,-.32));rgb=mix(rgb,np.asarray(s['colors'][0]),sm(top,.38,.84))
 def ellipse(cx,cy,rx,ry,phase=0,bend=0):
  return 1-sm(((t-cx-.009*np.sin(ang*5+phase)-bend*top)/rx)**2+((top-cy-.036*np.sin(t*39+phase))/ry)**2,.65,1.04)
 for i in range(5 if key in ('Hammerhead','LeopardShark')else 1):
  gt=s['gill']+i*.013-.025+.027*np.cos((top+.13)*math.pi*.5);g=np.exp(-((t-gt)/.0026)**2)*sm(top,-.77,-.51)*(1-sm(top,.52,.76));rgb*=1-.28*g[...,None]
 if key=='LeopardShark':
  bands=np.zeros_like(t)
  for i,c in enumerate([.16,.28,.41,.54,.67,.80]):
   d=abs(t-c-.015*np.cos(ang*2+i)-.021*(1-top));bands=np.maximum(bands,(1-sm(d,.025,.041))*sm(top,-.18,.39))
  dots=np.zeros_like(t)
  for i in range(7):
   for j in range(3):
    dots=np.maximum(dots,ellipse(.14+.105*i+.023*j,.31-.345*j,.014+.003*((i+j)%2),.13-.018*j,i+j))
  rgb=mix(rgb,np.asarray([.21,.19,.17]),np.maximum(bands,dots)*.95)
 elif key=='MantaRay':
  # Two separated dorsal shoulder flashes; dark central spine retained.
  # Shape tracks leading wing root, not a central round white spot.
  shoulder=(1-sm(abs(t-(.17+.055*(1-top))),.029,.061))*sm(top,.28,.42)*(1-sm(top,.71,.87))
  rgb=mix(rgb,np.array([.81,.86,.82]),shoulder*.82)
 elif key=='BluefinTuna':
  rainbow=np.exp(-((top+.06)/.11)**2)*sm(t,.19,.25)*(1-sm(t,.69,.83));rgb=mix(rgb,np.array([.66,.84,.82]),rainbow*.53)
 elif key=='Barracuda':
  zones=np.zeros_like(t)
  for i in range(8):
   zones=np.maximum(zones,ellipse(.27+i*.071,.52-.06*(i%3),.025,.42,i,.033))
  rgb=mix(rgb,np.array([.13,.24,.25]),zones*.82)
 elif key=='ReefGrouper':
  bars=np.zeros_like(t)
  for i,c in enumerate((.22,.35,.48,.61,.74,.84)):
   bars=np.maximum(bars,(1-sm(abs(t-c-.019*top-.012*np.sin(ang*3+i)),.022,.044))*sm(top,-.68,-.45))
  rgb=mix(rgb,np.array([.23,.10,.12]),bars*.89);rgb=mix(rgb,np.array([.97,.794,.55]),ellipse(.165,.4,.044,.55,2,-.05)*.75)
 elif key=='Seahorse':
  rings=(.5+.5*np.cos(TAU*(t*29+.05*np.sin(ang*4))))**7;rgb=mix(rgb,np.array([.96,.724,.36]),rings*.80);rgb*=1-.16*(.5+.5*np.sin(t*180+ang*7))[...,None]
 fu=np.clip((U-.745)/.23,0,1);fv=np.clip((V-.025)/.48,0,1);fin=mix(np.tile(s['fin'],(res,res,1)),np.asarray(s['finEnd']),sm(fv,.10,.93)*.92)
 rays=(.5+.5*np.cos(TAU*(fu*12+.04*np.sin(fv*4))))**8;fin=mix(fin,np.asarray(s['finEnd']),rays*.20*sm(fv,.18,.8))
 if key=='LeopardShark':fin=mix(fin,np.array([.23,.19,.15]),((.5+.5*np.cos(TAU*(fv*2.5+.09*np.sin(fu*8))))**7)*.78)
 if key=='MantaRay':fin=mix(fin,np.array([.08,.15,.21]),sm(fv,.64,.96)*.86)
 if key=='ReefGrouper':fin=mix(fin,np.array([.25,.105,.12]),sm(fv,.78,.94)*.85)
 rgb=np.where(((U>.735)&(V<.517))[...,None],fin,rgb)
 eu=(U-.858)/.102;ev=(V-.639)/.102;er=np.sqrt(eu*eu+ev*ev);eye=mix(np.tile(s['iris'],(res,res,1)),np.array([.014,.022,.023]),1-sm(er,.57,.64));eye=mix(eye,np.array([.087,.088,.072]),sm(er,.91,1));shine=np.exp(-((eu+.27)/.17)**2-((ev-.30)/.14)**2);eye=mix(eye,np.array([.98,.99,1]),shine*.93);rgb=np.where(((U>.738)&(V>=.517)&(V<.752))[...,None],eye,rgb)
 rgb=np.where(((U>.735)&(V>=.752)&(V<.90))[...,None],np.asarray(s['colors'][0]),rgb)
 sw={'seam':(.16,.18,.19),'lip':s['colors'][2],'barbel':(.96,.71,.15) if key=='BluefinTuna'else s['colors'][1],'dark':(.035,.065,.08)}
 for name,(u,v) in base.SW.items():rgb[(abs(U-u)<.027)&(V>=.905)]=sw[name]
 out.mkdir(parents=True,exist_ok=True);p=out/(s['key']+'_BaseColor.png');base.png(p,rgb);return p

def material(s,p):
 m=bpy.data.materials.new(s['key']+'_OriginalColor');m.use_nodes=True;n=m.node_tree.nodes.new('ShaderNodeTexImage');n.image=bpy.data.images.load(str(p));n.image.colorspace_settings.name='sRGB';n.image.pack()
 bs=m.node_tree.nodes.get('Principled BSDF');bs.inputs['Metallic'].default_value=0;bs.inputs['Roughness'].default_value=.56;bs.inputs['Specular IOR Level'].default_value=.24;m.node_tree.links.new(n.outputs['Color'],bs.inputs['Base Color']);return m

# Parametric upright seahorse centerline; normal carries body cross-section
# and all sewn eye vertices, so no detached or straight-body residual.
CURVE=[(0,.385,.345),(.075,.245,.388),(.14,.126,.455),(.20,.050,.410),(.27,-.018,.248),(.35,-.018,.126),(.45,.027,-.055),(.53,.013,-.200),(.64,-.050,-.344),(.73,.030,-.451),(.81,.175,-.414),(.885,.220,-.294),(.95,.160,-.200),(1,.065,-.218)]
def upright(s,p):
 L=s['L'];t=.5-p[0]/L;x,z=base.interp(CURVE,t)
 a,b=base.interp(CURVE,max(0,t-.0004)),base.interp(CURVE,min(1,t+.0004));dx,dz=b[0]-a[0],b[1]-a[1];h=max(1.e-8,math.hypot(dx,dz))
 return Vector((x*L+(dz/h)*p[2],p[1],z*L+(-dx/h)*p[2]))
def restore_curve(s,m):
 old=m.boss_eye_markers;m.v=[tuple(upright(s,p))for p in m.v];m.bind={k:(upright(s,a),upright(s,b),parent)for k,(a,b,parent)in m.bind.items()};m.boss_eye_markers=[]
 for p,n,k in old:
  q=upright(s,p);v=(upright(s,Vector(p)+Vector(n)*.0005)-q).normalized();m.boss_eye_markers.append((tuple(q),tuple(v),k))

def geom(s,key,lod,mat):
 rows,rad,nu,nv=[(48,22,19,5),(34,16,14,3),(24,12,10,2)][lod]
 if key=='Hammerhead':rows,rad=[(68,24),(50,18),(36,16)][lod]
 if key=='Seahorse':rows,rad=[(64,20),(46,16),(32,12)][lod]
 L=s['L'];m=base.ArtMesh(s,lod);m.body(rows,rad);X=lambda t,y,z:base.xyz(s,t,y,z);bodyfaces=len(m.f)
 for name,t0,t1,shape,side in s['fins']:
  # True fin outline and attached bone, rather than texture-only shape.
  def b(u):return base.surface(s,t0+(t1-t0)*u,side*math.pi/2,-.0035)
  def a(u):t,z=base.poly(shape,u);return X(t,0,z)
  parent='Head' if key=='Seahorse' and t0<.3 else 'Spine_02' if t0<.52 else 'Spine_03' if t0<.69 else 'Spine_04'
  m.sheet(b,a,nu+(4 if key=='ReefGrouper'and name=='Dorsal'else 0),nv,(0,1,0),.0015,name,parent)
 if s['tail']:m.caudal(nu+9,nv)
 for side in (-1,1):
  if key=='MantaRay':
   # Wide true swept diamond wings. The underside is distinctly ivory,
   # while the dorsal wing uses the dark blue-navy color atlas.
   shape=[(.095,.105,.003),(.152,.275,.009),(.245,.477,.017),(.365,.618,.006),(.405,.582,-.008),(.48,.392,-.006),(.525,.229,-.014),(.565,.071,-.013)]
   def pb(u):return base.surface(s,.10+.405*u,(-.18 if side>0 else math.pi+.18),-.003)
   def po(u):t,y,z=base.poly(shape,u);return X(t,side*y,z)
   fs=len(m.f);steps=nu+5;m.sheet(pb,po,steps,nv,(0,0,1),.0035,'Pectoral_R'if side>0 else'Pectoral_L','Spine_01')
   for fi in range(fs+steps*nv*2,fs+steps*nv*4):m.fuv[fi]=(base.SW['lip'],)*3
   # Two attached soft cephalic lobes with a cool pale front rim.
   root=base.surface(s,.036,.11 if side>0 else math.pi-.11,-.004)
   path=[root,X(.010,side*.091,.007),X(-.024,side*.078,-.007),X(-.047,side*.052,-.014),X(-.045,side*.029,-.006)]
   bone='Cephalic_R'if side>0 else 'Cephalic_L';m.bind[bone]=(root,path[2],'Head');m.tube(path,L*.016,10 if lod==0 else 8 if lod==1 else 6,base.SW['barbel'],True,bone)
  else:
   p0,span,shape=s['pec'];ang=-.32 if side>0 else math.pi+.32
   def pb(u):return base.surface(s,p0+span*u,ang,-.004)
   def po(u):t,y,z=base.poly(shape,u);return X(t,side*y,z)
   m.sheet(pb,po,max(10,nu-3),nv,(0,0,1),.0016,'Pectoral_R'if side>0 else'Pectoral_L','Head'if key=='Seahorse'else'Spine_01')
  if s['pelv']:
   pt,wExt,length=s['pelv'];w,h,b=base.interp(s['profile'],pt);ang=-.85 if side>0 else math.pi+.85
   sh=[(pt,w*.63,-b*.82),(pt+.31*length,w+wExt*.72,-b-.032),(pt+length,w*.78+wExt,-b-.051),(pt+.68*length,w*.55+wExt*.44,-b-.027),(pt+.045,w*.66,-b*.83)]
   def rb(u):return base.surface(s,pt+.060*u,ang,-.0035)
   def ro(u):t,y,z=base.poly(sh,u);return X(t,side*y,z)
   m.sheet(rb,ro,max(8,nu//2),max(2,nv-1),(0,0,1),.00140,'Pelvic_R'if side>0 else'Pelvic_L','Spine_02' if pt<.48 else 'Spine_03')
  # Seated, quiet lip contour: no exaggerated teeth or detached mouth.
  pts=[];p1=.105 if key!='Hammerhead'else .060
  for t in np.linspace(.004,p1,8 if lod==0 else 6):
   _,_,b=base.interp(s['profile'],float(t));aa=-.38-.38*float(t)/p1;p=base.surface(s,float(t),aa if side>0 else math.pi-aa,.0003);pts.append(p)
  m.tube(pts,L*.00145,5 if lod==0 else 4,base.SW['seam'])
 if key=='BluefinTuna':
  # Small independent dorsal/anal finlets along rear quarter, golden
  # surfaces from a constant original color swatch. Actual anatomy at all LODs.
  for side in (-1,1):
   for k,ct in enumerate((.667,.703,.742,.779,.818,.848)):
    ht=.034-.0028*k
    def b(u):return base.surface(s,ct+.026*u,side*math.pi*.5,-.0025)
    def a(u):t=ct+.028*u;z=side*(base.interp(s['profile'],t)[1 if side>0 else 2]+ht*math.sin(math.pi*u)**.76);return X(t,0,z)
    fs=len(m.f);m.sheet(b,a,7 if lod==0 else 5 if lod==1 else 4,2,(0,1,0),.0011)
    for fi in range(fs,len(m.f)):m.fuv[fi]=(base.SW['barbel'],)*3
 if key=='Seahorse':restore_curve(s,m)
 name=s['key']+(''if lod==0 else '_LOD'+str(lod));obj=m.create(name,mat)
 return obj,m,bodyfaces

# Exact bone hierarchies and loop clips. Extra rear dorsals and soft manta
# head lobes receive actual keyed motion; seahorse uses curved rest bones.
def rig(s,key,obj,m):
 L=s['L'];arm=bpy.data.armatures.new(s['key']+'_Skeleton');o=bpy.data.objects.new(s['key']+'_Rig',arm);bpy.context.collection.objects.link(o);o.show_in_front=True
 bpy.ops.object.select_all(action='DESELECT');o.select_set(True);bpy.context.view_layer.objects.active=o;bpy.ops.object.mode_set(mode='EDIT')
 X=lambda t: upright(s,base.xyz(s,t,0,0))if key=='Seahorse'else base.xyz(s,t,0,0)
 names=['Head']+['Spine_%02d'%i for i in range(1,5)]+['Tail_%02d'%i for i in range(1,4)]
 nodes=[.015,.20,.32,.48,.62,.75,.85,.94,.995];parent=None
 for n,a,b in zip(names,nodes,nodes[1:]):
  e=arm.edit_bones.new(n);e.head=X(a);e.tail=X(b);e.roll=0
  if parent:e.parent=parent;e.use_connect=True
  parent=e
 for n,(a,b,parent)in m.bind.items():
  e=arm.edit_bones.new(n);e.head=a;e.tail=b if (b-a).length>L*.005 else a+Vector((-L*.026,0,0));e.roll=0;e.parent=arm.edit_bones[parent or'Head']
 bpy.ops.object.mode_set(mode='OBJECT')
 for leaf in obj:leaf.parent=o;v=leaf.modifiers.new('Live weighted marine skin','ARMATURE');v.object=o;v.use_vertex_groups=True
 o.animation_data_create();scene=bpy.context.scene;scene.render.fps=30;actions=[]
 for kind,amp,hz in [('Cruise',.75,1),('Tell',.60,.60),('Active',1.15,1.15),('Escape',1.24,1.25),('Recovery',.40,.72),('Stunned',.10,.60),('Restraint',.95,.82)]:
  act=bpy.data.actions.new(s['key']+'_'+kind);act.use_fake_user=True;o.animation_data.action=act;d=max(8,round(s['period']*30/hz))
  for f in range(1,d+2):
   q=(f-1)/d*TAU
   for pb in o.pose.bones:
    n=pb.name;axis=Vector((0,0,1));ang=0
    if n.startswith('Spine_') and n!='Spine_01':
     i=int(n[-2:])-2;ang=math.radians(s['wave'][i])*math.sin(q-.7*i)*amp
    elif n.startswith('Tail_'):
     i=int(n[-2:]);ang=math.radians(s['wave'][min(4,2+i)])*math.sin(q-1.5-i*.74)*amp
     if key=='Seahorse':axis=Vector((0,1,0))
    elif n.startswith(('Pectoral_','Pelvic_','Cephalic_'))or n in ('Dorsal','DorsalRear','Anal'):
     side=-1 if n.endswith('_L')or n=='Anal'else 1;axis=Vector((1,0,0))
     if key=='MantaRay' and n.startswith('Pectoral_'):ang=side*math.radians(s['finamp'])*math.sin(q)*amp
     elif key=='Seahorse':axis=Vector((0,0,1));ang=side*math.radians(s['finamp'])*math.sin(q*3+side*.34)*amp
     else:ang=side*math.radians(s['finamp']*(.40 if n.startswith('Cephalic')else 1))*(.18+.82*math.sin(q*2+side*.34))*amp
    ax=pb.bone.matrix_local.to_3x3().inverted_safe()@axis;pb.rotation_mode='QUATERNION';pb.rotation_quaternion=Quaternion(ax.normalized(),max(-.64,min(.64,ang)));pb.keyframe_insert(data_path='rotation_quaternion',frame=f,group=n)
  for fc in act.fcurves:
   for k in fc.keyframe_points:k.interpolation='LINEAR'
  actions.append((act,d))
 o.animation_data.action=actions[0][0];scene.frame_start=1;scene.frame_end=actions[0][1]+1;scene.frame_set(1)
 for leaf in obj:leaf['SourceVisualKey']=s['key'];leaf['AuthorAxis']='Blender +X nose, +Z up; GLB +X nose, +Y up';leaf['CandidateNotRuntime']=True
 return o,actions

def main():
 ap=argparse.ArgumentParser();ap.add_argument('--species',default=','.join(S));ap.add_argument('--lod',type=int,default=-1);a=ap.parse_args(sys.argv[sys.argv.index('--')+1:] if '--'in sys.argv else [])
 for key in a.species.split(','):
  s=S[key];d=P/'models'/s['key'];d.mkdir(parents=True,exist_ok=True);res=[]
  for lod in ([0,1,2]if a.lod<0 else[a.lod]):
   bpy.ops.wm.read_factory_settings(use_empty=True);at=atlas(s,key,d);mat=material(s,at);obj,m,bodyfaces=geom(s,key,lod,mat);arm,actions=rig(s,key,obj,m)
   name=s['key']+(''if lod==0 else '_LOD'+str(lod));p=d/(name+'.glb');base.select_export(obj,arm,p);st=base.parse_glb(p);coords=np.array([v.co[:]for l in obj for v in l.data.vertices])
   st.update({'Variant':name,'RestMin':coords.min(axis=0).tolist(),'RestMax':coords.max(axis=0).tolist(),'RestDimensions':np.ptp(coords,axis=0).tolist(),'BodyFaceCount':bodyfaces,'SourceCenterlineUpright':key=='Seahorse','SourceColorSHA256':sha(at),'IntegratedEyes':[{'SurfacePoint':p,'OutwardNormal':n,'BoundarySharedVertices':k}for p,n,k in m.boss_eye_markers],'AuthoredBoneNames':sorted(b.name for b in arm.data.bones),'AuthoredClipSeconds':{act.name:dur/30 for act,dur in actions},'NativeVerified':False,'SourceOnly':True})
   assert st['triangles']<20000 and len(m.boss_eye_markers)==2
   (d/(name+'_stats.json')).write_text(json.dumps(st,indent=2));res.append(st);print('MARINE_ART',key,lod,st['triangles'],st['RestDimensions'],flush=True)
   if lod==0:bpy.ops.wm.save_as_mainfile(filepath=str(d/(name+'.blend')),compress=True)
  if len(res)==3:(d/(s['key']+'_manifest.json')).write_text(json.dumps({'AssetSourceOnly':s['key'],'CommonName':s['common'],'ScientificReference':s['scientific'],'MorphologyReferenceURL':s['url'],'OriginalProcedural':True,'NativeAssetId':None,'GameplayId':None,'ArtistLengthParameter':s['L'],'Variants':res},indent=2))
if __name__=='__main__':main()
