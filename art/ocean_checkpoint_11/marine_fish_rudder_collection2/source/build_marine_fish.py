"""Seven additional original saltwater animal artworks. Distinct anatomical body/fin lofts,
broad hand-authored pigment, actual integrated eye topology and closed real
weighted fins. No game catalog, balance, loot, movement or authority edits."""
from pathlib import Path
import sys,math,json,argparse,hashlib
import numpy as np
import bpy
from mathutils import Vector
from mathutils.bvhtree import BVHTree
sys.path.insert(0,str(Path(__file__).resolve().parent))
import shared_authoring_primitives as Q
ROOT=Path(__file__).resolve().parents[1]
TAU=math.tau
Q.LOD={0:(36,20,15,4,12,12),1:(24,14,10,3,8,8),2:(16,10,7,2,6,6)}
def P(a):return [tuple(x) for x in a]
def F(name,t0,t1,pts,side):return (name,t0,t1,P(pts),side)
def spec(key,label,taxon,L,R,hz,profile,head,eye,gill,mouth,colors,fin,finend,iris,tail,fins,pec,pelv,wave,fa,source,**kw):
 return dict(key='Fish_'+key+'_A',label=label,taxon=taxon,L=L,R=R,period=1/hz,profile=P(profile),head=head,eye=eye,gill=gill,mouth=mouth,colors=colors,fin=fin,finEnd=finend,iris=iris,tail=P(tail),fins=fins,pec=pec,pelv=pelv,wave=wave,finamp=fa,source=source,scales=(1,1),scalePower=0.,**kw)
SPEC={
'FLAME_ANGELFISH':spec('FlameAngelfish','Flame Angelfish','Centropyge loriculus',3.25,1.4,1.50,
[(0,.021,.023,.028),(.024,.045,.047,.057),(.078,.068,.100,.108),(.146,.090,.153,.170),(.225,.107,.210,.219),(.33,.108,.232,.233),(.44,.095,.216,.215),(.55,.077,.166,.169),(.66,.052,.103,.110),(.748,.028,.052,.052),(.81,.018,.032,.032)],.24,(.133,.052,.035),.255,(.004,.078,-.018),
((.70,.055,.034),(.99,.275,.065),(1.,.65,.13)),(.88,.185,.06),(.44,.16,.63),(.51,.27,.12),
[(.81,.032),(.86,.091),(.92,.145),(.977,.153),(1,.105),(1,.045),(1,-.045),(1,-.107),(.972,-.153),(.92,-.146),(.856,-.090),(.81,-.032)],
[F('Dorsal',.16,.81,[(.16,.169),(.23,.254),(.31,.291),(.42,.295),(.51,.270),(.61,.277),(.70,.239),(.755,.135),(.81,.034)],1),F('Anal',.37,.81,[(.37,-.232),(.43,-.280),(.54,-.293),(.65,-.268),(.72,-.208),(.77,-.113),(.81,-.033)],-1)],(.245,.065,.155,-.126),(.31,.037,.10),(3,5,8,12,17),10,
'Australian Museum https://australian.museum/learn/animals/fishes/flame-angelfish-centropyge-loriculus/ ; USGS https://nas.er.usgs.gov/queries/FactSheet.aspx?SpeciesID=2591'),
'LONGNOSE_HAWKFISH':spec('LongnoseHawkfish','Longnose Hawkfish','Oxycirrhites typus',3.95,1.1,1.35,
[(0,.010,.009,.011),(.03,.017,.018,.020),(.072,.028,.026,.031),(.125,.040,.049,.052),(.185,.060,.079,.079),(.245,.080,.112,.104),(.32,.091,.134,.127),(.43,.086,.142,.118),(.54,.071,.115,.10),(.65,.047,.076,.076),(.75,.025,.039,.042),(.825,.017,.028,.030)],.285,(.224,.041,.032),.293,(.002,.165,-.019),
((.66,.17,.17),(.95,.87,.75),(1.,.96,.83)),(.90,.71,.63),(.77,.20,.16),(.62,.39,.18),
[(.825,.029),(.86,.072),(.927,.13),(.981,.14),(1,.117),(1,.043),(1,-.043),(1,-.112),(.982,-.141),(.925,-.13),(.86,-.07),(.825,-.030)],
[F('Dorsal',.24,.78,[(.24,.109),(.27,.191),(.302,.143),(.34,.203),(.369,.151),(.405,.21),(.441,.151),(.48,.192),(.52,.15),(.56,.179),(.61,.146),(.68,.127),(.73,.084),(.78,.036)],1),F('Anal',.56,.80,[(.56,-.099),(.63,-.162),(.70,-.137),(.77,-.081),(.80,-.032)],-1)],(.31,.12,.19,-.168),(.39,.05,.116),(3,5,8,12,18),13,
'Australian Museum https://australian.museum/learn/animals/fishes/longnose-hawkfish-oxycirrhites-typus/ ; Smithsonian Tropical Research Institute https://biogeodb.stri.si.edu/sftep/en/thefishes/species/1594',hawk=True),
'ORANGE_SPOTTED_FILEFISH':spec('OrangeSpottedFilefish','Orange-spotted Filefish','Oxymonacanthus longirostris',4.20,1.08,1.15,
[(0,.006,.007,.009),(.025,.012,.012,.016),(.064,.019,.022,.029),(.12,.030,.043,.037),(.178,.036,.070,.058),(.245,.054,.121,.084),(.32,.064,.154,.121),(.43,.064,.154,.131),(.54,.053,.128,.105),(.64,.041,.085,.069),(.75,.019,.04,.036),(.84,.011,.019,.020)],.27,(.21,.035,.024),.276,(.002,.094,-.01),
((.08,.49,.38),(.16,.78,.62),(.77,.91,.70)),(.85,.72,.20),(.51,.43,.11),(.65,.37,.14),
[(.84,.020),(.88,.064),(.944,.098),(.985,.106),(1,.076),(1,0),(.995,-.080),(.98,-.106),(.944,-.096),(.88,-.065),(.84,-.020)],
[F('Dorsal',.47,.805,[(.47,.14),(.52,.203),(.59,.203),(.66,.16),(.73,.112),(.79,.047),(.805,.025)],1),F('Anal',.47,.81,[(.47,-.124),(.52,-.187),(.59,-.178),(.66,-.135),(.73,-.096),(.79,-.048),(.81,-.025)],-1)],(.267,.046,.115,-.104),None,(2.2,3.5,5,8,13),10,
'Western Australian Museum https://museum.wa.gov.au/online-collections/names/Oxymonacanthus-longirostris/ ; Fishes of Australia https://fishesofaustralia.net.au/home/species/812',filefish=True),
'MANDARINFISH':spec('Mandarinfish','Mandarinfish','Synchiropus splendidus',3.55,1.4,1.1,
[(0,.047,.023,.039),(.035,.097,.054,.061),(.085,.141,.086,.078),(.145,.161,.117,.090),(.23,.164,.136,.102),(.33,.141,.145,.110),(.44,.112,.135,.098),(.55,.082,.092,.071),(.66,.056,.065,.047),(.74,.037,.041,.035),(.805,.021,.028,.026)],.25,(.122,.067,.039),.28,(.003,.107,-.026),
((.045,.35,.25),(.18,.60,.37),(.94,.68,.22)),(.12,.58,.49),(.89,.25,.07),(.53,.36,.11),
[(.805,.026),(.855,.08),(.925,.151),(.972,.179),(1,.151),(1,.069),(1,0),(1,-.071),(.987,-.155),(.965,-.179),(.92,-.148),(.855,-.080),(.805,-.026)],
[F('Dorsal',.22,.41,[(.22,.136),(.255,.275),(.29,.336),(.318,.249),(.35,.218),(.38,.165),(.41,.145)],1),F('SecondDorsal',.465,.79,[(.465,.124),(.51,.237),(.57,.259),(.62,.221),(.69,.17),(.75,.10),(.79,.041)],1),F('Anal',.49,.78,[(.49,-.086),(.55,-.141),(.63,-.128),(.72,-.085),(.78,-.038)],-1)],(.23,.16,.215,-.115),(.30,.11,.165),(2,3,5,9,14),15,
'Aquarium of the Pacific https://www.aquariumofpacific.org/onlinelearningcenter/species/mandarin_goby',mandarin=True),
'BLUESTRIPE_PIPEFISH':spec('BluestripePipefish','Bluestripe Pipefish','Doryrhamphus excisus',5.8,.75,1.20,
[(0,.006,.005,.007),(.048,.0065,.008,.008),(.10,.010,.013,.012),(.135,.016,.024,.021),(.18,.029,.041,.031),(.225,.031,.036,.035),(.30,.028,.029,.031),(.42,.026,.029,.028),(.54,.021,.023,.024),(.66,.016,.019,.019),(.77,.012,.014,.015),(.865,.007,.009,.010),(.91,.005,.006,.006)],.21,(.163,.018,.012),.22,(.002,.035,-.005),
((.055,.18,.59),(.84,.32,.07),(.99,.73,.26)),(.86,.55,.18),(.92,.79,.52),(.56,.33,.13),
[(.91,.006),(.935,.026),(.966,.05),(.985,.053),(1,.043),(1,0),(1,-.044),(.983,-.053),(.962,-.049),(.935,-.026),(.91,-.006)],
[F('Dorsal',.45,.67,[(.45,.027),(.49,.060),(.54,.064),(.60,.05),(.65,.024),(.67,.018)],1)],(.225,.024,.065,-.026),None,(1.8,3,6,10,16),9,
'FAO Western Indian Ocean identification guide https://www.fao.org/fishery/docs/CDrom/bobp/cd1/Bobp/Publns/MAG/021.pdf ; Fishes of Australia https://fishesofaustralia.net.au/home/species/1525',pipe=True),
'BANGGAI_CARDINALFISH':spec('BanggaiCardinalfish','Banggai Cardinalfish','Pterapogon kauderni',3.70,1.75,1.2,
[(0,.018,.018,.030),(.025,.046,.056,.061),(.08,.065,.102,.106),(.15,.082,.154,.150),(.23,.092,.196,.185),(.33,.084,.211,.205),(.43,.075,.185,.185),(.54,.058,.145,.143),(.65,.037,.085,.087),(.75,.018,.038,.035),(.79,.013,.025,.025)],.24,(.134,.054,.037),.262,(.004,.083,-.025),
((.38,.46,.48),(.75,.81,.79),(.97,.96,.87)),(.14,.18,.21),(.09,.11,.16),(.68,.65,.48),
[(.79,.025),(.82,.087),(.897,.198),(1,.245),(.978,.182),(.928,.108),(.866,.017),(.92,-.082),(.978,-.181),(1,-.245),(.895,-.199),(.82,-.088),(.79,-.025)],
[F('Dorsal',.19,.43,[(.19,.175),(.22,.30),(.245,.225),(.27,.35),(.304,.241),(.328,.37),(.357,.242),(.385,.286),(.43,.188)],1),F('SecondDorsal',.44,.77,[(.44,.184),(.48,.245),(.545,.40),(.583,.365),(.615,.245),(.68,.152),(.75,.061),(.77,.033)],1),F('Anal',.43,.77,[(.43,-.185),(.49,-.265),(.57,-.383),(.604,-.326),(.65,-.192),(.71,-.12),(.77,-.032)],-1)],(.255,.069,.16,-.132),(.275,.051,.24),(2,3,5,8,11),9,
'NOAA Fisheries https://www.fisheries.noaa.gov/species/banggai-cardinalfish ; National Aquarium https://aqua.org/explore/animals/banggai-cardinalfish ; Georgia Aquarium https://www.georgiaaquarium.org/animal/banggai-cardinalfish/',cardinal=True),
'HARLEQUIN_TUSKFISH':spec('HarlequinTuskfish','Harlequin Tuskfish','Choerodon fasciatus',4.55,1.3,1.60,
[(0,.041,.034,.053),(.032,.086,.071,.103),(.079,.115,.115,.139),(.145,.13,.148,.159),(.23,.134,.174,.166),(.34,.132,.188,.183),(.45,.119,.176,.167),(.57,.099,.146,.138),(.68,.071,.102,.095),(.77,.037,.054,.051),(.845,.021,.03,.03)],.27,(.133,.05,.031),.27,(.003,.099,-.036),
((.12,.20,.27),(.90,.90,.81),(.95,.94,.87)),(.70,.22,.06),(.14,.28,.55),(.62,.42,.15),
[(.845,.03),(.89,.085),(.941,.127),(.978,.129),(1,.105),(1,.044),(1,-.044),(.996,-.106),(.976,-.132),(.94,-.128),(.888,-.085),(.845,-.03)],
[F('Dorsal',.20,.81,[(.20,.168),(.255,.227),(.34,.238),(.44,.233),(.55,.193),(.65,.156),(.73,.104),(.81,.039)],1),F('Anal',.54,.81,[(.54,-.145),(.59,-.197),(.67,-.175),(.74,-.112),(.81,-.04)],-1)],(.26,.095,.195,-.139),(.38,.04,.103),(3.5,5.5,8,13,20),11,
'Australian Museum https://australian.museum/learn/animals/fishes/harlequin-tuskfish-choerodon-fasciatus/ ; Museums Victoria Fishes of Australia https://fishesofaustralia.net.au/home/species/1923',tusk=True),
}
# Continuous low-poly bony pipefish ridge shapes, not separate floating rings.
_base_surface=Q.surface
def marine_surface(s,t,a,off=0):
 p=_base_surface(s,t,a,off)
 if s.get('pipe') and t>.24:
  f=Q.smooth_num(t,.245,.29)*(1-Q.smooth_num(t,.88,.912));w=.0023*(.5+.5*math.cos(96*t+1.1))**3*f
  p+=Vector((0,math.cos(a)*w*s['L'],math.sin(a)*w*s['L']))
 return p
Q.surface=marine_surface
def atlas(s,sp,out,res=768):
 yy,xx=np.mgrid[0:res,0:res].astype(np.float32);U=(xx+.5)/res;V=(yy+.5)/res
 t=np.clip((U-.025)/.69,0,1);a=((V-.025)/.95)*TAU-math.pi*.5;top=np.sin(a);side=np.abs(np.cos(a));smooth=Q.smooth;mix=Q.mix
 dorsal,flank,belly=map(np.array,s['colors']);rgb=mix(np.tile(belly,(res,res,1)),flank,smooth(top,-.61,-.36));rgb=mix(rgb,dorsal,smooth(top,.54,.82))
 def paint(c,m):nonlocal rgb;rgb=mix(rgb,np.array(c),m)
 def bar(c,w,b=0,k=0):return 1-smooth(abs(t-c-b*top-k*(1-top**2)),w*.83,w*1.05)
 def band(c,w,k=0):return 1-smooth(abs(top-c-k),w*.83,w*1.06)
 def blob(cx,cz,rx,rz):return 1-smooth(((t-cx)/rx)**2+((top-cz)/rz)**2,.80,1.08)
 if sp=='FLAME_ANGELFISH':
  paint((.99,.48,.087),blob(.46,-.08,.31,.65)*.86)
  for c,w,b,k in [(.272,.032,-.012,.012),(.370,.017,.028,-.013),(.475,.018,-.022,.015),(.585,.016,.026,-.011),(.695,.015,.022,-.006)]:
   paint((.055,.045,.075),bar(c,w,b,k)*smooth(top,-.88,-.70))
 elif sp=='LONGNOSE_HAWKFISH':
  paint((.97,.91,.80),np.ones_like(t)*.83)
  h=np.zeros_like(t);v=np.zeros_like(t)
  for z in (-.67,-.30,.09,.47,.82):h=np.maximum(h,band(z,.045,.038*np.sin(t*TAU*1.8+z*2)))
  for c in (.15,.24,.34,.45,.55,.65,.76):v=np.maximum(v,bar(c,.019,.028,.006*np.cos(c*13)))
  paint((.79,.13,.09),np.maximum(h,v)*smooth(t,.025,.077)*(1-smooth(t,.81,.86)))
  paint((.64,.14,.11),band(.10,.057,.008*np.sin(TAU*t))* (1-smooth(t,.15,.26)))
 elif sp=='ORANGE_SPOTTED_FILEFISH':
  rng=np.random.default_rng(131);dots=np.zeros_like(t)
  for j,z in enumerate((-.57,-.18,.23,.61)):
   for x in np.linspace(.25,.785,7)+(j%2)*.034:
    dots=np.maximum(dots,blob(x+rng.uniform(-.005,.005),z+rng.uniform(-.035,.035),.022,.095))
  paint((.99,.73,.13),dots);paint((.99,.73,.13),band(.3,.046,.016*np.cos(t*24))*(1-smooth(t,.17,.26)));paint((.13,.35,.23),blob(.36,-.9,.09,.3))
 elif sp=='MANDARINFISH':
  # Bold layered organic wave pigment like reef topography: cyan edge
  # framing broad hot orange meanders, not a raster photo or scale field.
  waves=np.zeros_like(t);edges=np.zeros_like(t)
  for z,k,amp in [(-.64,.4,.20),(-.19,1.2,.23),(.26,2.2,.21),(.67,2.94,.16)]:
   center=z+amp*np.sin(t*TAU*2.45+k)+.08*np.sin(t*TAU*4.0+k*.67)
   e=1-smooth(abs(top-center),.115,.153);b=1-smooth(abs(top-center),.061,.097)
   edges=np.maximum(edges,e);waves=np.maximum(waves,b)
  paint((.035,.24,.48),edges);paint((.08,.75,.79),edges*(1-waves)*.87);paint((.97,.35,.075),waves)
  paint((1.,.76,.15),blob(.095,-.1,.048,.43)*.92)
 elif sp=='BLUESTRIPE_PIPEFISH':
  paint((.035,.15,.43),band(.29,.30,.025*np.cos(t*TAU*2)));paint((.07,.58,.90),band(.15,.10,.03*np.sin(t*TAU*2)))
  lines=1-smooth(abs(np.sin(math.pi*(t-.245)*17)),.08,.25)
  paint((.56,.24,.07),lines*smooth(t,.22,.27)*(1-smooth(t,.87,.93))*(1-smooth(top,.35,.6))*.48)
 elif sp=='BANGGAI_CARDINALFISH':
  for c,w,b,k in [(.135,.036,-.04,.0),(.36,.051,.01,.0),(.685,.045,-.02,.0)]:
   paint((.11,.14,.17),bar(c,w,b,k))
  for j,z in enumerate((-.52,-.12,.3,.65)):
   for x in (.48,.57,.75):paint((.98,.98,.92),blob(x+(j%2)*.026,z,.012,.054)*.87)
 elif sp=='HARLEQUIN_TUSKFISH':
  for i,c in enumerate((.045,.115,.185,.285,.396,.503,.624,.733)):
   w=.028 if i<3 else .034;sl=.015 if i<3 else -.008
   paint((.065,.37,.57),bar(c,w+.010,sl));paint((.95,.28,.072),bar(c,w,sl))
  paint((.12,.22,.40),smooth(t,.77,.83)*.95);paint((.12,.62,.80),blob(.019,-.4,.023,.5)*.88)
 fu=np.clip((U-.745)/.23,0,1);fv=np.clip((V-.025)/.48,0,1)
 fin=mix(np.tile(np.array(s['fin']),(res,res,1)),np.array(s['finEnd']),smooth(fv,.67,.91)*.86)
 if sp=='FLAME_ANGELFISH':
  stripe=1-smooth(abs(np.sin(math.pi*(fv*3.4+.15*fu))),.32,.57)
  zone=smooth(fu,.50,.73);fin=mix(fin,np.array([.055,.065,.13]),zone);fin=mix(fin,np.array([.26,.37,.95]),zone*stripe)
 elif sp=='LONGNOSE_HAWKFISH':
  fin=mix(fin,np.array([.79,.15,.11]),1-smooth(abs(np.sin(math.pi*(fu*6+.18*fv))),.17,.38))
 elif sp=='ORANGE_SPOTTED_FILEFISH':
  fin=mix(fin,np.array([.89,.78,.31]),.7*smooth(fv,.21,.77))
 elif sp=='MANDARINFISH':
  b=1-smooth(abs(np.sin(math.pi*(fu*4+.28*fv))),.22,.48);fin=mix(fin,np.array([.04,.30,.55]),b*.97);fin=mix(fin,np.array([.97,.39,.07]),smooth(fv,.80,.96))
 elif sp=='BANGGAI_CARDINALFISH':
  dots=np.zeros_like(fu)
  for x,y in ((.20,.30),(.48,.39),(.74,.35),(.32,.65),(.60,.7),(.83,.81)):dots=np.maximum(dots,1-smooth(((fu-x)/.037)**2+((fv-y)/.05)**2,.72,1.02))
  fin=mix(fin,np.array([.97,.95,.86]),dots)
 elif sp=='HARLEQUIN_TUSKFISH':fin=mix(fin,np.array([.14,.31,.68]),smooth(fv,.73,.95))
 rgb=np.where(((U>.735)&(V<.517))[...,None],fin,rgb)
 eu=(U-.858)/.102;ev=(V-.639)/.102;er=np.sqrt(eu*eu+ev*ev);iris=np.array(s['iris']);eye=mix(np.tile(iris,(res,res,1)),np.array([.019,.025,.031]),1-smooth(er,.65,.74));eye=mix(eye,np.array([.048,.055,.06]),smooth(er,.91,.99));catch=np.exp(-((eu+.22)/.12)**2-((ev-.29)/.11)**2);eye=mix(eye,np.array([.97,.99,.97]),catch*.84);rgb=np.where(((U>.738)&(V>=.517)&(V<.752))[...,None],eye,rgb)
 tu=np.clip((U-.756)/.204,0,1);tv=np.clip((V-.762)/.12,0,1);tail=np.tile(np.array(s['fin']),(res,res,1))
 if sp=='FLAME_ANGELFISH':tail=mix(tail,np.array([.99,.64,.22]),smooth(tv,.15,.83))
 elif sp=='LONGNOSE_HAWKFISH':tail=mix(tail,np.array([.80,.14,.10]),1-smooth(abs(np.sin(math.pi*(tu*3.4+.19*tv))),.19,.37))
 elif sp=='ORANGE_SPOTTED_FILEFISH':tail=mix(tail,np.array([.08,.17,.14]),1-smooth(((tu-.5)/.19)**2+((tv-.78)/.18)**2,.8,1.06))
 elif sp=='MANDARINFISH':tail=mix(tail,np.array([.97,.40,.07]),smooth(tv,.5,.76));tail=mix(tail,np.array([.10,.69,.77]),1-smooth(abs(np.sin(math.pi*(tu*4.0+.22*tv))),.12,.26))
 elif sp=='BLUESTRIPE_PIPEFISH':
  tail=mix(np.tile(np.array([.88,.30,.1]),(res,res,1)),np.array([.32,.09,.08]),smooth(tv,.29,.68));tail=mix(tail,np.array([.98,.94,.81]),smooth(tv,.84,.96));tail=mix(tail,np.array([.99,.65,.09]),1-smooth(((tu-.5)/.14)**2+((tv-.56)/.09)**2,.75,1.06))
 elif sp=='BANGGAI_CARDINALFISH':
  tail=mix(tail,np.array([.69,.74,.72]),1-smooth(abs(tu-.5),.25,.40));dots=np.zeros_like(tu)
  for x,y in ((.14,.34),(.26,.57),(.77,.58),(.85,.32),(.19,.81),(.82,.83)):dots=np.maximum(dots,1-smooth(((tu-x)/.045)**2+((tv-y)/.06)**2,.75,1.05))
  tail=mix(tail,np.array([.99,.97,.83]),dots)
 elif sp=='HARLEQUIN_TUSKFISH':tail=mix(tail,np.array([.11,.29,.56]),smooth(tv,.30,.7));tail=mix(tail,np.array([.92,.58,.13]),smooth(tv,.87,.97))
 rgb=np.where(((U>.735)&(V>=.752)&(V<.90))[...,None],tail,rgb)
 for name,(u,v)in Q.SW.items():
  c={'seam':mix(flank,np.array([.05,.055,.062]),.75),'lip':mix(flank,belly,.56),'barbel':np.array([.24,.45,.55]) if s.get('tusk')else mix(belly,np.array([.84,.53,.17]),.37),'dark':np.array([.04,.035,.04])}[name];rgb[(abs(U-u)<.027)&(V>=.905)]=c
 out.mkdir(parents=True,exist_ok=True);path=out/(s['key']+'_BaseColor.png');Q.png(path,np.clip(rgb,0,1));im=bpy.data.images.load(str(path),check_existing=False);im.colorspace_settings.name='sRGB';im.pack();mat=bpy.data.materials.new(s['key']+'_OriginalSolidPigment');mat.use_nodes=True;n=mat.node_tree.nodes;l=mat.node_tree.links;pr=n.get('Principled BSDF');pr.inputs['Metallic'].default_value=0;pr.inputs['Roughness'].default_value=.49;pr.inputs['Specular IOR Level'].default_value=.28;pr.inputs['Coat Weight'].default_value=0;tex=n.new('ShaderNodeTexImage');tex.image=im;l.new(tex.outputs['Color'],pr.inputs['Base Color']);return mat,path
def tail_uv(uv):return (.756+.204*(uv[0]-.745)/.23,.762+.12*(uv[1]-.025)/.48)
def wash_faces(m,i0,i1,base=.26,v0=.18,v1=.82,sides=6):
 for idx in range(i0,len(m.v)):
  q=(idx-i0)//sides/max(1,(len(m.v)-i0)//sides-1);u=((idx-i0)%sides)/max(1,sides-1);m.uv[idx]=Q.finuv(base+.10*u,v0+(v1-v0)*q)
 for i in range(i1,len(m.f)):m.fuv[i]=tuple(m.uv[j]for j in m.f[i])
 m.smooth_faces.update(range(i1,len(m.f)))
def natural_ray(m,pts,r,n,base=.26,taper=True):
 i0=len(m.v);f0=len(m.f);m.tube(pts,r,n,Q.finuv(base,.3),taper);wash_faces(m,i0,f0,base,sides=n)
def geom(sp,s,lod,mat):
 rows,rad,nu,nv,eye,line=Q.LOD[lod];m=Q.ArtMesh(s,lod);L=s['L']
 if s.get('pipe'):rows=[64,40,28][lod];rad=[16,12,10][lod]
 m.body(rows,rad);bodyBVH=BVHTree.FromPolygons([Vector(v)for v in m.v],m.f,all_triangles=True)
 for name,t0,t1,shape,sign in s['fins']:
  def base(u,t0=t0,t1=t1,sign=sign):return Q.surface(s,t0+(t1-t0)*u,sign*math.pi/2,-.006 if not s.get('pipe')else -.003)
  def outline(u,shape=shape):t,z=Q.poly(shape,u);return Q.xyz(s,t,.0015*math.sin(u*math.pi),z)
  bone=name if name in ('Dorsal','Anal')else None
  m.sheet(base,outline,nu+7 if s.get('cardinal')or s.get('hawk')else nu+4,nv,(0,1,0),.0014,bone,'Spine_02'if name=='Dorsal'else 'Spine_03')
 st=len(m.fuv);m.caudal(nu+12,nv);m.fuv[st:]=[tuple(tail_uv(u)for u in f)for f in m.fuv[st:]]
 if s.get('filefish'):
  # Real distinctive first dorsal fin ray on closed body, broad naturally
  # pointed membrane support, not just a decorative floating spike.
  t0=.255;t1=.31
  def b0(u):return Q.surface(s,t0+(t1-t0)*u,math.pi/2,-.007)
  def o0(u):t,z=Q.poly([(.255,.128),(.27,.266),(.289,.217),(.305,.152),(.31,.151)],u);return Q.xyz(s,t,0,z)
  m.sheet(b0,o0,nu,nv,(0,1,0),.0023,None)
  # Low vestigial pelvic ridge, no invented ordinary pelvic fins.
  def b1(u):return Q.surface(s,.37+.08*u,-math.pi/2,-.006)
  def o1(u):t,z=Q.poly([(.37,-.128),(.40,-.164),(.435,-.164),(.45,-.130)],u);return Q.xyz(s,t,0,z)
  m.sheet(b1,o1,max(7,nu//2),max(2,nv-1),(0,1,0),.0019)
 if s.get('hawk'):
  # Actual short natural dorsal ray tip tufts, visible only above membrane.
  for j in range(6):
   t=.265+.036*j;h=Q.interp(s['profile'],t)[1]
   p=Q.surface(s,t,math.pi/2,-.012)
   natural_ray(m,[p,Q.xyz(s,t+.012,0,h+.067),Q.xyz(s,t+.019,0,h+.085)],L*.0038,6 if lod==0 else 5,.21)
 for side in (-1,1):
  a=-.35 if side>0 else math.pi+.35;p0,ext,ln,depth=s['pec'];w,h,b=Q.interp(s['profile'],p0);th=.055 if not s.get('pipe')else .025
  pshape=[(p0,w*.78,-.02),(p0+ln*.38,w+ext*.73,depth*.6),(p0+ln*.73,w+ext,depth),(p0+ln,w+ext*.42,depth*.92),(p0+th,w*.79,-.034)]
  if s.get('hawk'):pshape=[(p0,w*.8,-.025),(p0+.045,w+.076,-.069),(p0+.085,w+.109,-.126),(p0+.145,w+.14,-.222),(p0+.167,w+.114,-.145),(p0+.18,w+.125,-.201),(p0+.20,w+.072,-.132),(p0+th,w*.80,-.04)]
  elif s.get('mandarin'):
   pshape=[(p0,w*.8,-.027),(p0+.035,w+.13,-.03),(p0+.085,w+.17,-.068),(p0+.137,w+.19,-.128),(p0+.181,w+.164,-.185),(p0+.21,w+.105,-.192),(p0+.216,w+.065,-.152),(p0+th,w*.82,-.038)]
  def pb(u):return Q.surface(s,p0+th*u,a,-.006 if not s.get('pipe')else -.003)
  def po(u):t,y,z=Q.poly(pshape,u);return Q.xyz(s,t,side*y,z)
  nm='Pectoral_R'if side>0 else 'Pectoral_L';m.sheet(pb,po,nu+8 if s.get('hawk')or s.get('mandarin')else nu+2,nv,(0,0,1),.0028 if s.get('mandarin')or s.get('hawk')else .0013,nm,'Spine_01')
  if s['pelv']:
   pt,e0,ln0=s['pelv'];w,h,b=Q.interp(s['profile'],pt);a0=-1.07 if side>0 else math.pi+1.07;nm='Pelvic_R'if side>0 else 'Pelvic_L'
   pshape0=[(pt,w*.40,-b*.88),(pt+ln0*.42,w+e0*.5,-b-.051),(pt+ln0*.86,w*.7+e0*.4,-b-.063),(pt+.04,w*.43,-b*.83)]
   if s.get('cardinal'):pshape0=[(pt,w*.40,-b*.89),(pt+.06,w+.025,-.30),(pt+.23,w*.68,-.39),(pt+.15,w*.54,-.28),(pt+.04,w*.43,-b*.83)]
   elif s.get('mandarin'):pshape0=[(pt,w*.4,-b*.88),(pt+.04,w*.8+e0*.57,-b-.077),(pt+.112,w*.9+e0*.50,-b-.085),(pt+.15,w*.7,-b-.065),(pt+.04,w*.43,-b*.83)]
   def vb(u):return Q.surface(s,pt+.047*u,a0,-.006)
   def vo(u):t,y,z=Q.poly(pshape0,u);return Q.xyz(s,t,side*y,z)
   m.sheet(vb,vo,max(8,nu//2+4),max(2,nv-1),(0,0,1),.003 if s.get('mandarin')else .0016,nm,'Spine_02')
  # Exact actual-facet mesh projection for seated natural mouth crease.
  m0,m1,zoff=s['mouth'];pts=[]
  for j in range(max(9,line)):
   u=j/(max(9,line)-1);t=m0+(m1-m0)*u;b=Q.interp(s['profile'],t)[2];arc=-math.asin(min(.82,abs(zoff)*(.52+.48*u)/max(.005,b)));p=Q.surface(s,t,arc if side>0 else math.pi-arc);q,n,idx,dist=bodyBVH.find_nearest(p);assert q is not None and dist<L*.05;pts.append(q-n.normalized()*L*.00035)
  m.tube(pts,L*.0018,6 if lod==0 else 5,Q.SW['seam'])
  if s.get('tusk'):
   # A pair of subtle blue rounded teeth seated inside natural lip contour.
   # Real morphology, no stand-alone or exaggerated objects.
   t=.015;arc=-.48 if side>0 else math.pi+.48;p=Q.surface(s,t,arc);q,n,idx,dist=bodyBVH.find_nearest(p);n=n.normalized()
   natural_ray(m,[q-n*L*.006,q+n*L*.002+Vector((0,0,L*.003)),q+n*L*.008+Vector((.001*L,0,L*.007))],L*.0045,7 if lod==0 else 5,.74)
 name=s['key']+(''if lod==0 else '_LOD'+str(lod));return m.create(name,mat),m
def main():
 ap=argparse.ArgumentParser();ap.add_argument('--species',default=','.join(SPEC));args=ap.parse_args(sys.argv[sys.argv.index('--')+1:]if '--'in sys.argv else [])
 for sp in args.species.split(','):
  s=SPEC[sp];o=ROOT/'models'/s['key'];o.mkdir(parents=True,exist_ok=True);rows=[]
  for lod in (0,1,2):
   bpy.ops.wm.read_factory_settings(use_empty=True);mat,tex=atlas(s,sp,o/'textures');obj,m=geom(sp,s,lod,mat);arm,actions=Q.rig(sp,s,obj,m);name=s['key']+(''if lod==0 else '_LOD'+str(lod));path=o/(name+'.glb');Q.select_export(obj,arm,path);stats=Q.parse_glb(path);C=np.array([v.co[:]for ob in obj for v in ob.data.vertices]);stats.update(variant=name,restBounds={'min':C.min(axis=0).tolist(),'max':C.max(axis=0).tolist(),'dimensions':(C.max(axis=0)-C.min(axis=0)).tolist()},periods={a.name:dur/30 for a,dur in actions},integratedEyeApertures=[{'surfacePoint':p,'outwardNormal':n,'sharedBoundaryVertexCount':count}for p,n,count in m.boss_eye_markers],originalReference=s['source'],noPBRScaleTexture=True)
   assert stats['triangles']<20000 and stats['skins']>=1 and len(stats['animations'])==7 and len(stats['integratedEyeApertures'])==2
   (o/(name+'_stats.json')).write_text(json.dumps(stats,indent=2)+'\n');rows.append(stats);print('MARINE_ART',sp,lod,stats['triangles'],stats['bones'],stats['restBounds']['dimensions'],flush=True)
   if lod==0:bpy.ops.wm.save_as_mainfile(filepath=str(o/(name+'.blend')))
  (o/(s['key']+'_ArtistManifest.json')).write_text(json.dumps({'SourceOnly':True,'NativeStudioVerified':False,'ProposedSpeciesId':sp,'DisplayName':s['label'],'ReferenceTaxon':s['taxon'],'Reference':s['source'],'ArtistLengthStuds':s['L'],'CandidateRenderEnvelopeRadiusNotGameplay':s['R'],'OriginalAtlasSHA256':hashlib.sha256(tex.read_bytes()).hexdigest(),'Variants':rows,'NoLiveCatalogSpawnLootPriceOrAuthority':True},indent=2)+'\n')
if __name__=='__main__':main()
