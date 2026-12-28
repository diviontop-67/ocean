"""Eight original saltwater animal artworks. Distinct anatomical body/fin lofts,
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
'OCELLARIS_CLOWNFISH':spec('OcellarisClownfish','Clownfish','Amphiprion ocellaris',3.20,1.18,1.80,
[(0,.025,.023,.032),(.025,.056,.058,.066),(.075,.082,.101,.105),(.15,.101,.139,.137),(.235,.118,.174,.154),(.34,.121,.205,.181),(.46,.11,.19,.173),(.57,.084,.149,.138),(.68,.057,.095,.088),(.77,.033,.048,.046),(.82,.024,.034,.036)],.23,(.133,.047,.036),.25,(.007,.09,-.022),
((.80,.20,.024),(.99,.43,.055),(1.,.69,.21)),(.95,.34,.04),(.10,.075,.082),(.43,.25,.10),
[(.82,.034),(.87,.10),(.93,.16),(.974,.17),(1,.133),(1,.07),(1,0),(1,-.07),(.992,-.137),(.965,-.170),(.91,-.145),(.86,-.09),(.82,-.036)],
[F('Dorsal',.20,.78,[(.20,.158),(.245,.227),(.30,.276),(.36,.273),(.41,.225),(.46,.201),(.52,.234),(.60,.212),(.68,.145),(.75,.07),(.78,.046)],1),F('Anal',.43,.78,[(.43,-.169),(.50,-.242),(.58,-.250),(.67,-.165),(.74,-.086),(.78,-.046)],-1)],(.245,.073,.16,-.122),(.37,.048,.105),(4,6,9,14,22),12,
'Aquarium of the Pacific https://www.aquariumofpacific.org/onlinelearningcenter/species/clown_anemonefish ; Monterey Bay Aquarium https://www.montereybayaquarium.org/animals-the-ocean/animals-a-to-z/clownfish'),
'REGAL_BLUE_TANG':spec('RegalBlueTang','Regal Blue Tang','Paracanthurus hepatus',3.65,1.35,2.1,
[(0,.007,.013,.022),(.028,.027,.052,.055),(.08,.051,.097,.102),(.15,.072,.154,.153),(.23,.088,.203,.192),(.34,.095,.238,.225),(.45,.088,.206,.209),(.57,.070,.173,.172),(.67,.045,.112,.109),(.76,.026,.055,.052),(.83,.014,.026,.028)],.23,(.135,.064,.031),.25,(.005,.077,-.017),
((.055,.12,.57),(.10,.31,.88),(.37,.66,.94)),(.075,.205,.78),(.09,.12,.36),(.27,.40,.56),
[(.83,.028),(.866,.071),(.935,.137),(.987,.146),(1,.116),(1,.063),(.985,0),(1,-.064),(1,-.121),(.977,-.147),(.932,-.136),(.865,-.067),(.83,-.028)],
[F('Dorsal',.11,.81,[(.11,.126),(.18,.216),(.27,.277),(.39,.292),(.49,.270),(.59,.210),(.71,.137),(.785,.052),(.81,.030)],1),F('Anal',.35,.81,[(.35,-.226),(.42,-.270),(.49,-.278),(.58,-.231),(.67,-.164),(.76,-.076),(.81,-.03)],-1)],(.257,.070,.18,-.127),(.35,.031,.089),(3,5,8,13,22),8,
'Monterey Bay Aquarium https://www.montereybayaquarium.org/animals-the-ocean/animals-a-to-z/blue-tang'),
'YELLOW_TANG':spec('YellowTang','Yellow Tang','Zebrasoma flavescens',3.40,1.7,1.45,
[(0,.009,.013,.014),(.035,.025,.023,.031),(.09,.038,.043,.064),(.155,.054,.103,.118),(.215,.065,.19,.184),(.29,.077,.268,.250),(.39,.081,.285,.268),(.49,.075,.252,.244),(.60,.059,.178,.179),(.70,.040,.099,.097),(.78,.021,.039,.043),(.825,.016,.028,.029)],.23,(.174,.062,.030),.268,(.003,.055,-.011),
((.95,.60,.04),(1.,.84,.075),(1.,.97,.47)),(.98,.73,.07),(.92,.49,.03),(.64,.46,.09),
[(.825,.029),(.87,.077),(.955,.149),(1,.154),(1,.086),(1,0),(1,-.08),(1,-.155),(.943,-.143),(.865,-.074),(.825,-.029)],
[F('Dorsal',.18,.81,[(.18,.151),(.21,.285),(.265,.360),(.34,.380),(.43,.367),(.53,.305),(.64,.223),(.75,.105),(.81,.031)],1),F('Anal',.29,.81,[(.29,-.252),(.33,-.347),(.39,-.355),(.48,-.329),(.59,-.260),(.70,-.159),(.775,-.07),(.81,-.032)],-1)],(.263,.070,.16,-.144),(.37,.026,.10),(2.5,4,6,10,17),9,
'Aquarium of the Pacific https://www.aquariumofpacific.org/onlinelearningcenter/species/yellow_tang ; Georgia Aquarium https://www.georgiaaquarium.org/animal/yellow-tang/'),
'REEF_BUTTERFLYFISH':spec('ReefButterflyfish','Reef Butterflyfish','Chaetodon sedentarius',3.40,1.52,1.5,
[(0,.007,.009,.013),(.041,.022,.039,.045),(.095,.039,.090,.092),(.16,.056,.167,.157),(.22,.066,.232,.214),(.31,.070,.267,.236),(.42,.069,.260,.247),(.54,.056,.218,.225),(.64,.046,.153,.159),(.73,.029,.064,.067),(.815,.015,.025,.027)],.24,(.15,.072,.027),.26,(.004,.065,-.013),
((.61,.67,.66),(.92,.94,.86),(1.,.96,.80)),(.93,.77,.19),(.94,.52,.05),(.67,.42,.11),
[(.815,.027),(.87,.08),(.936,.135),(.977,.129),(1,.10),(1,.042),(1,-.039),(.995,-.103),(.969,-.136),(.925,-.128),(.864,-.075),(.815,-.027)],
[F('Dorsal',.16,.80,[(.16,.167),(.21,.263),(.25,.287),(.31,.323),(.40,.331),(.51,.303),(.61,.252),(.70,.179),(.76,.087),(.80,.033)],1),F('Anal',.40,.79,[(.40,-.248),(.46,-.307),(.54,-.30),(.63,-.254),(.71,-.165),(.76,-.076),(.79,-.04)],-1)],(.265,.052,.176,-.14),(.32,.029,.097),(2.6,4,7,11,17),8,
'Florida Museum of Natural History https://www.floridamuseum.ufl.edu/discover-fish/species-profiles/reef-butterflyfish/'),
'RED_LIONFISH':spec('RedLionfish','Red Lionfish','Pterois volitans',4.40,2.5,.9,
[(0,.028,.027,.035),(.028,.063,.054,.074),(.08,.115,.112,.098),(.15,.136,.158,.125),(.23,.145,.183,.144),(.34,.129,.181,.155),(.45,.108,.158,.146),(.57,.082,.117,.110),(.68,.052,.083,.074),(.77,.031,.043,.044),(.83,.018,.024,.026)],.27,(.13,.062,.033),.28,(.008,.122,-.04),
((.46,.085,.05),(.77,.285,.12),(.98,.80,.57)),(.88,.65,.40),(.59,.14,.064),(.68,.36,.12),
[(.83,.026),(.866,.085),(.938,.151),(.976,.165),(1,.136),(.998,.07),(1,0),(.999,-.077),(.984,-.146),(.943,-.153),(.87,-.082),(.83,-.025)],
[F('Dorsal',.17,.82,[(.17,.158),(.23,.214),(.31,.209),(.40,.205),(.51,.178),(.61,.159),(.70,.145),(.77,.102),(.82,.034)],1),F('Anal',.49,.81,[(.49,-.144),(.54,-.220),(.63,-.21),(.72,-.132),(.78,-.075),(.81,-.033)],-1)],(.275,.31,.34,-.15),(.30,.105,.16),(2,4,6,10,16),13,
'Florida Museum of Natural History https://www.floridamuseum.ufl.edu/discover-fish/species-profiles/red-lionfish/',lion=True),
'STOPLIGHT_PARROTFISH':spec('StoplightParrotfish','Stoplight Parrotfish','Sparisoma viride (terminal adult)',4.25,1.35,1.55,
[(0,.047,.033,.052),(.029,.081,.077,.095),(.072,.115,.112,.130),(.138,.136,.151,.159),(.22,.139,.184,.170),(.31,.140,.197,.185),(.41,.128,.189,.179),(.53,.104,.161,.150),(.65,.073,.104,.097),(.76,.041,.056,.052),(.82,.022,.032,.032)],.26,(.137,.052,.027),.262,(.004,.092,-.025),
((.035,.35,.23),(.085,.68,.46),(.59,.88,.63)),(.12,.54,.30),(.09,.26,.25),(.62,.45,.11),
[(.82,.032),(.86,.098),(.935,.205),(1,.230),(.985,.176),(.943,.108),(.913,0),(.948,-.111),(.986,-.178),(1,-.230),(.935,-.203),(.862,-.099),(.82,-.031)],
[F('Dorsal',.20,.80,[(.20,.17),(.25,.241),(.34,.263),(.44,.248),(.54,.210),(.64,.164),(.73,.11),(.80,.04)],1),F('Anal',.46,.80,[(.46,-.173),(.52,-.233),(.59,-.228),(.68,-.178),(.75,-.102),(.80,-.038)],-1)],(.265,.093,.198,-.155),(.40,.041,.112),(3,5,8,13,19),11,
'Florida Museum of Natural History https://www.floridamuseum.ufl.edu/discover-fish/species-profiles/stoplight-parrotfish/'),
'HONEYCOMB_MORAY':spec('HoneycombMoray','Honeycomb Moray','Gymnothorax favagineus',7.6,1.5,.95,
[(0,.021,.018,.028),(.020,.039,.034,.047),(.052,.054,.051,.058),(.095,.061,.069,.065),(.14,.066,.078,.071),(.20,.065,.074,.075),(.28,.060,.068,.069),(.39,.051,.059,.061),(.52,.041,.050,.053),(.64,.032,.039,.042),(.76,.024,.03,.032),(.86,.017,.023,.024),(.94,.0095,.014,.014),(.984,.0035,.005,.005)],.19,(.081,.027,.013),.185,(.004,.145,-.021),
((.55,.40,.24),(.90,.77,.52),(1.,.92,.70)),(.61,.44,.24),(.37,.26,.15),(.72,.49,.18),
[(.984,.005),(.995,.006),(1,.001),(.998,-.006),(.988,-.007),(.984,-.005)],
[F('Dorsal',.135,.983,[(.135,.077),(.18,.108),(.30,.102),(.43,.095),(.57,.083),(.69,.07),(.80,.059),(.90,.040),(.96,.022),(.983,.005)],1),F('Anal',.395,.983,[(.395,-.061),(.48,-.083),(.60,-.075),(.71,-.062),(.83,-.046),(.91,-.033),(.96,-.019),(.983,-.005)],-1)],None,None,(8,11,15,22,27),5,
'Aquarium of the Pacific https://www.aquariumofpacific.org/onlinelearningcenter/species/honeycomb_moray',eel=True),
'WARTY_FROGFISH':spec('WartyFrogfish','Warty Frogfish','Antennarius maculatus',3.60,1.75,1.05,
[(0,.074,.043,.081),(.032,.139,.09,.145),(.082,.190,.171,.211),(.15,.219,.232,.245),(.25,.233,.272,.279),(.36,.218,.274,.265),(.47,.189,.227,.220),(.58,.137,.171,.155),(.69,.073,.094,.098),(.79,.033,.046,.043),(.87,.018,.027,.026)],.28,(.117,.073,.028),.31,(.004,.115,-.04),
((.70,.27,.16),(.94,.51,.30),(1.,.83,.58)),(.80,.37,.22),(.50,.16,.15),(.75,.44,.15),
[(.87,.027),(.92,.058),(.967,.092),(.992,.093),(1,.065),(1,0),(.994,-.071),(.978,-.097),(.936,-.085),(.906,-.047),(.87,-.026)],
[F('Dorsal',.39,.85,[(.39,.26),(.44,.31),(.51,.278),(.60,.218),(.72,.133),(.80,.073),(.85,.032)],1),F('Anal',.59,.85,[(.59,-.155),(.65,-.183),(.73,-.134),(.80,-.077),(.85,-.035)],-1)],(.29,.14,.20,-.25),(.34,.10,.12),(1.5,2.5,4,7,11),14,
'Aquarium of the Pacific https://www.aquariumofpacific.org/onlinelearningcenter/species/frogfish ; taxon confirmation https://www.aquariumofpacific.org/news/story/animal_updates_fall_2023',frog=True),
}
# Original closed hull surface with a few broad frogfish warts naturally sculpted
# into the same body loft, never detached ornaments or photoreal noise.
_base_surface=Q.surface
def marine_surface(s,t,a,off=0):
 p=_base_surface(s,t,a,off)
 if s.get('frog'):
  z=math.sin(a);w=math.cos(a)
  # Avoid orbit and lip entirely; shoulder and rump silhouette irregularity.
  bump=0.
  for c,r,h,y in ((.245,.035,.018,.60),(.35,.044,.014,.18),(.455,.028,.017,.72),(.52,.038,.018,-.44),(.64,.030,.014,.34)):
   bump+=h*math.exp(-((t-c)/r)**2)*math.exp(-((z-y)/.20)**2)
  p+=Vector((0,w*bump*s['L'],z*bump*s['L']))
 return p
Q.surface=marine_surface
# All pigment original, broad anatomical markings on original UVs.
def atlas(s,sp,out,res=768):
 yy,xx=np.mgrid[0:res,0:res].astype(np.float32);U=(xx+.5)/res;V=(yy+.5)/res
 t=np.clip((U-.025)/.69,0,1);a=((V-.025)/.95)*TAU-math.pi*.5;top=np.sin(a);side=np.abs(np.cos(a))
 smooth=Q.smooth;mix=Q.mix;dorsal,flank,belly=map(np.array,s['colors'])
 rgb=mix(np.tile(belly,(res,res,1)),flank,smooth(top,-.57,-.30));rgb=mix(rgb,dorsal,smooth(top,.58,.83))
 def paint(color,mask):nonlocal rgb;rgb=mix(rgb,np.array(color),mask)
 def vbar(c,w,b=0,curve=0):return 1-smooth(abs(t-c-b*top-curve*(1-top*top)),w*.86,w*1.05)
 def blob(cx,cz,rx,rz,irreg=0):return 1-smooth(((t-cx)/rx)**2+((top-cz)/rz)**2 + irreg*np.sin(51*t+7*top),.85,1.03)
 if sp=='OCELLARIS_CLOWNFISH':
  # Middle white saddle genuinely curves toward head on lower flank.
  for c,w,slope,curve in [(.215,.040,.020,.007),(.486,.056,-.012,-.036),(.782,.035,.004,.0)]:
   paint((.075,.075,.075),vbar(c,w+.014,slope,curve));paint((.99,.97,.88),vbar(c,w,slope,curve))
 elif sp=='REGAL_BLUE_TANG':
  # Continuous palette marking with visible central royal-blue tear.
  broad=smooth(t,.15,.235)*(1-smooth(t,.78,.827))*smooth(top,-.32+.19*np.sin(t*6.8),-.19+.19*np.sin(t*6.8))
  broad=np.maximum(broad,blob(.71,-.13,.118,.44,.015)*smooth(t,.50,.60))
  paint((.045,.065,.15),broad)
  lagoon=blob(.45,.04,.225,.315,.012);paint((.12,.39,.94),lagoon*smooth(t,.22,.28))
  paint((.99,.76,.11),vbar(.813,.016))
 elif sp=='YELLOW_TANG':
  cheek=blob(.20,-.03,.15,.64,.02);paint((1.,.94,.23),cheek*.60)
  paint((.99,.96,.75),blob(.79,.01,.028,.21))
 elif sp=='REEF_BUTTERFLYFISH':
  paint((.11,.115,.12),vbar(.149,.041,.022));paint((.11,.13,.14),vbar(.686,.070,-.04,.015))
  paint((.98,.73,.09),smooth(t,.755,.81))
  paint((.99,.87,.33),smooth(top,.73,.96)*(1-smooth(t,.47,.60))*.74)
 elif sp=='RED_LIONFISH':
  stripes=np.zeros_like(t)
  for c,w,b,k in [(.083,.025,.035,0),(.185,.033,-.04,.01),(.31,.037,.055,.01),(.448,.037,.06,-.014),(.585,.039,.066,0),(.716,.034,.063,.01),(.805,.024,.04,0)]:
   stripes=np.maximum(stripes,vbar(c,w,b,k))
  paint((.95,.835,.62),stripes);paint((.50,.13,.07),smooth(top,.65,.95)*(.45-.25*stripes))
 elif sp=='STOPLIGHT_PARROTFISH':
  paint((.04,.54,.46),smooth(top,.20,.63)*.6)
  for c,w,b,k in [(.115,.025,.070,.01),(.205,.028,.085,.012)]:paint((.97,.35,.19),vbar(c,w,b,k))
  paint((.94,.91,.70),1-smooth(t,.039,.069))
  paint((.99,.79,.13),np.maximum(blob(.278,-.03,.041,.30),blob(.793,.05,.043,.31)))
  # restrained broad chest and shoulder blocks, no individual scale drawing.
  paint((.07,.42,.30),smooth(t,.34,.42)*(1-smooth(t,.69,.78))*smooth(top,.51,.84)*.7)
 elif sp=='HONEYCOMB_MORAY':
  # Staggered rounded irregular chocolate blotches; broad pattern not scales.
  rng=np.random.default_rng(274)
  dots=np.zeros_like(t)
  for j,center in enumerate(np.linspace(-math.pi*.5,math.pi*1.5,8,endpoint=False)):
   for cx in np.linspace(.045,.985,13)+(j%2)*.034:
    cc=cx+rng.uniform(-.013,.013);cy=center+rng.uniform(-.15,.15);delta=np.arctan2(np.sin(a-cy),np.cos(a-cy))
    r=((t-cc)/rng.uniform(.029,.039))**2+(delta/rng.uniform(.26,.37))**2+.26*np.sin(81*t+5*a+j)+.13*np.cos(143*t-8*a)
    dots=np.maximum(dots,1-smooth(r,.78,1.05))
  paint((.18,.105,.074),dots)
 elif sp=='WARTY_FROGFISH':
  for c,z,rx,rz,col in [(.082,.49,.06,.44,(.97,.81,.53)),(.21,.02,.11,.51,(.94,.74,.48)),(.35,.50,.11,.42,(.66,.21,.13)),(.47,-.28,.12,.47,(.77,.26,.16)),(.62,.12,.11,.58,(.98,.77,.50)),(.76,.35,.08,.5,(.62,.17,.13))]:
   paint(col,blob(c,z,rx,rz,.19))
  paint((.40,.16,.13),blob(.22,-.45,.036,.24,.05)*.85)
 fu=np.clip((U-.745)/.23,0,1);fv=np.clip((V-.025)/.48,0,1)
 fin=mix(np.tile(np.array(s['fin']),(res,res,1)),np.array(s['finEnd']),smooth(fv,.68,.92)*.85)
 if sp=='OCELLARIS_CLOWNFISH':fin=mix(fin,np.array([.065,.07,.08]),smooth(fv,.83,.95))
 elif sp=='REGAL_BLUE_TANG':fin=mix(fin,np.array([.05,.07,.19]),smooth(fv,.82,.96))
 elif sp=='REEF_BUTTERFLYFISH':fin=mix(fin,np.array([.11,.12,.13]),(1-smooth(abs(fu-.70),.10,.17))*smooth(fv,.12,.37))
 elif sp=='RED_LIONFISH':
  # Fan pigmentation follows curved membrane not floating sticks.
  spokes=1-smooth(abs(np.sin(math.pi*(fu*8.0+.24*fv))),.14,.34)
  bands=1-smooth(abs(np.sin(math.pi*(fv*3.7+.13*fu))),.30,.59)
  fin=mix(fin,np.array([.51,.15,.085]),np.maximum(spokes*.63,bands*.75))
  fin=mix(fin,np.array([.96,.83,.64]),smooth(fv,.88,.99)*.50)
 elif sp=='STOPLIGHT_PARROTFISH':fin=mix(fin,np.array([.93,.36,.18]),smooth(fv,.62,.93))
 elif sp=='HONEYCOMB_MORAY':
  dots=1-smooth(abs(np.sin(math.pi*(fu*10+.32*fv))),.35,.58)*1
  fin=mix(fin,np.array([.25,.13,.09]),dots*.92)
 elif sp=='WARTY_FROGFISH':
  fin=mix(fin,np.array([.98,.78,.51]),(1-smooth(abs(fu-.45),.18,.33))*.84)
 rgb=np.where(((U>.735)&(V<.517))[...,None],fin,rgb)
 eu=(U-.858)/.102;ev=(V-.639)/.102;er=np.sqrt(eu*eu+ev*ev);iris=np.array(s['iris'])
 eye=mix(np.tile(iris,(res,res,1)),np.array([.018,.022,.027]),1-smooth(er,.65,.74));eye=mix(eye,np.array([.05,.055,.058]),smooth(er,.91,.99));catch=np.exp(-((eu+.22)/.12)**2-((ev-.29)/.11)**2);eye=mix(eye,np.array([.96,.99,.97]),catch*.86)
 rgb=np.where(((U>.738)&(V>=.517)&(V<.752))[...,None],eye,rgb)
 tu=np.clip((U-.756)/.204,0,1);tv=np.clip((V-.762)/.12,0,1)
 tailColor=np.tile(np.array(s['fin']),(res,res,1))
 if sp=='REGAL_BLUE_TANG':
  tailColor=mix(np.tile(np.array([.99,.77,.08]),(res,res,1)),np.array([.06,.11,.19]),(1-smooth(tv,.04,.27))*.96)
 elif sp=='OCELLARIS_CLOWNFISH':
  tailColor=mix(tailColor,np.array([.09,.065,.06]),smooth(tv,.81,.94))
 elif sp=='STOPLIGHT_PARROTFISH':
  tailColor=mix(tailColor,np.array([.95,.35,.16]),smooth(tv,.37,.55));tailColor=mix(tailColor,np.array([.95,.70,.14]),smooth(tv,.88,.99))
 elif sp=='REEF_BUTTERFLYFISH':tailColor=mix(tailColor,np.array([.99,.84,.21]),smooth(tv,.10,.27))
 elif sp=='RED_LIONFISH':
  stripe=1-smooth(abs(np.sin(math.pi*(tu*4+.10*tv))),.22,.43);tailColor=mix(tailColor,np.array([.55,.13,.075]),stripe*.78)
 elif sp=='WARTY_FROGFISH':tailColor=mix(tailColor,np.array([.99,.78,.49]),smooth(tv,.38,.73))
 rgb=np.where(((U>.735)&(V>=.752)&(V<.90))[...,None],tailColor,rgb)
 for name,(u,v)in Q.SW.items():
  color={'seam':mix(flank,np.array([.05,.055,.063]),.74),'lip':mix(flank,belly,.57),'barbel':mix(belly,np.array([.82,.54,.18]),.40),'dark':np.array([.035,.03,.035])}[name]
  rgb[(abs(U-u)<.027)&(V>=.905)]=color
 out.mkdir(parents=True,exist_ok=True);path=out/(s['key']+'_BaseColor.png');Q.png(path,np.clip(rgb,0,1));img=bpy.data.images.load(str(path),check_existing=False);img.colorspace_settings.name='sRGB';img.pack()
 mat=bpy.data.materials.new(s['key']+'_OriginalSolidPigment');mat.use_nodes=True;n=mat.node_tree.nodes;l=mat.node_tree.links;pr=n.get('Principled BSDF');pr.inputs['Metallic'].default_value=0;pr.inputs['Roughness'].default_value=.49;pr.inputs['Specular IOR Level'].default_value=.28;pr.inputs['Coat Weight'].default_value=0
 tex=n.new('ShaderNodeTexImage');tex.image=img;l.new(tex.outputs['Color'],pr.inputs['Base Color'])
 return mat,path
def tail_uv(uv):return (.756+.204*(uv[0]-.745)/.23,.762+.12*(uv[1]-.025)/.48)
def pigment_tube(m,pts,radius,sides,taper=False,bone=None,base_u=.35,v0=.27,v1=.83):
 i0=len(m.v);i1=len(m.f);m.tube(pts,radius,sides,Q.finuv(base_u,v0),taper,bone)
 for idx in range(i0,len(m.v)):
  q=(idx-i0)//sides/max(1,len(pts)-1);u=((idx-i0)%sides)/max(1,sides-1)
  m.uv[idx]=Q.finuv(base_u+.11*u,v0+(v1-v0)*q)
 for i in range(i1,len(m.f)):
  m.fuv[i]=tuple(m.uv[j]for j in m.f[i])
 m.smooth_faces.update(range(i1,len(m.f)))
def geom(sp,s,lod,mat):
 rows,rad,nu,nv,eye,line=Q.LOD[lod];m=Q.ArtMesh(s,lod);m.body(rows,rad);L=s['L']
 # Far clownfish's more blunt nose has a coarse actual facet silhouette.
 # Project its mouth crease onto that real closed mesh, not analytic loft.
 clown_far=BVHTree.FromPolygons([Vector(v)for v in m.v],m.f,all_triangles=True) if sp=='OCELLARIS_CLOWNFISH' and lod==2 else None
 for name,t0,t1,shape,sign in s['fins']:
  def base(u,t0=t0,t1=t1,sign=sign):return Q.surface(s,t0+(t1-t0)*u,sign*math.pi/2,-.004)
  def outline(u,shape=shape):t,z=Q.poly(shape,u);return Q.xyz(s,t,.0014*math.sin(u*math.pi),z)
  # Long eel finfold follows actual body weighting continuously; don't rotate it about one remote bone.
  bone=None if s.get('eel') or (s.get('lion') and name=='Dorsal') else name
  m.sheet(base,outline,max(nu+8,rows) if s.get('eel')else nu+5,nv,(0,1,0),.0016,bone,'Spine_02'if name=='Dorsal'else 'Spine_03')
 st=len(m.fuv);m.caudal(nu+12,nv);m.fuv[st:]=[tuple(tail_uv(u)for u in f)for f in m.fuv[st:]]
 if s.get('lion'):
  # Distinctive real tapered dorsal ray silhouette from attached body ridge.
  for k in range(12):
   t=.165+.044*k;w,h,b=Q.interp(s['profile'],t)
   peak=h+.133+.080*math.sin((k+.45)/12*math.pi)
   p0=Q.surface(s,t,math.pi*.5,-.009)
   pts=[p0,Q.xyz(s,t+.013,0,h+.065),Q.xyz(s,t+.033,0,peak-.031),Q.xyz(s,t+.046,0,peak)]
   pigment_tube(m,pts,L*.0085,8 if lod==0 else 6 if lod==1 else 5,True,base_u=.12,v0=.18,v1=.69)
 for side in (-1,1):
  if not s.get('eel'):
   a=-.30 if side>0 else math.pi+.30;p0,ext,fnlen,depth=s['pec'];w,h,b=Q.interp(s['profile'],p0);th=.054
   pshape=[(p0,w*.78,-.025),(p0+fnlen*.36,w+ext*.70,depth*.50),(p0+fnlen*.72,w+ext,depth),(p0+fnlen,w+ext*.48,depth*.89),(p0+th,w*.81,-.036)]
   if s.get('lion'):
    # 8 visibly scalloped broad fan lobes, one web, not disconnected feathers.
    pshape=[(p0,w*.80,-.036)]
    for j in range(17):
     f=j/16;theta=1.35-2.83*f;rr=1.0 if j%2==0 else .83
     pshape.append((p0+.36*rr*math.cos(theta),w+ext*(.68+.26*math.sin(f*math.pi))*rr,-.048+.285*rr*math.sin(theta)))
    pshape+=[(p0+.05,w*.82,-.052)]
   elif s.get('frog'):
    # Thick paddle-like leg fins bent down, expanded rounded bottom lobes.
    pshape=[(p0,w*.82,-.08),(p0+.031,w+.061,-.174),(p0+.073,w+.096,-.264),(p0+.11,w+.118,-.30),(p0+.14,w+.165,-.32),(p0+.172,w+.155,-.35),(p0+.20,w+.12,-.357),(p0+.21,w+.082,-.334),(p0+.174,w+.05,-.282),(p0+.099,w+.041,-.194),(p0+.052,w*.82,-.09)]
   def pb(u):return Q.surface(s,p0+th*u,a,-.007 if s.get('frog')else -.004)
   def po(u):t,y,z=Q.poly(pshape,u);return Q.xyz(s,t,side*y,z)
   nm='Pectoral_R'if side>0 else 'Pectoral_L';m.sheet(pb,po,max(28,nu+26) if s.get('lion')else nu+3,nv,(0,0,1),.010 if s.get('frog')else .0017,nm,'Spine_01')
   pt,ext0,ln=s['pelv'];w,h,b=Q.interp(s['profile'],pt);a0=-1.07 if side>0 else math.pi+1.07;nm='Pelvic_R'if side>0 else 'Pelvic_L'
   pshape0=[(pt,w*.4,-b*.87),(pt+ln*.42,w+ext0*.5,-b-.044),(pt+ln*.86,w*.7+ext0*.4,-b-.057),(pt+.04,w*.43,-b*.83)]
   if s.get('frog'):pshape0=[(pt,w*.40,-b*.88),(pt+.06,w*.78,-b-.071),(pt+.115,w*.86,-b-.112),(pt+.16,w*.43,-b-.109),(pt+.145,w*.34,-b-.045),(pt+.04,w*.43,-b*.83)]
   def vb(u):return Q.surface(s,pt+.047*u,a0,-.005)
   def vo(u):t,y,z=Q.poly(pshape0,u);return Q.xyz(s,t,side*y,z)
   m.sheet(vb,vo,max(5,nu//2+2),max(2,nv-1),(0,0,1),.008 if s.get('frog')else .0014,nm,'Spine_02')
  # Actual mouth crease placed continuously on skull. Morph-dependent head length.
  m0,m1,zoff=s['mouth'];pts=[]
  for j in range(max(8,line)):
   q=j/(max(8,line)-1);t=m0+(m1-m0)*q;b=Q.interp(s['profile'],t)[2];arc=-math.asin(min(.82,abs(zoff)*(.52+.48*q)/max(.005,b)));q0=Q.surface(s,t,arc if side>0 else math.pi-arc,-.0003)
   if clown_far is not None:
    loc,normal,idx,dist=clown_far.find_nearest(q0);assert loc is not None and dist<L*.04
    q0=loc-normal.normalized()*(L*.00040)
   pts.append(q0)
  m.tube(pts,L*(.0020 if s.get('eel')or s.get('frog')else .00135),6 if lod==0 else 5,Q.SW['seam'])
 if s.get('frog'):
  # Genuine lure stalk starts inside skull, bent forward, seated terminal bud.
  p=Q.surface(s,.123,math.pi/2,-.022);p1=Q.xyz(s,.093,0,.284);p2=Q.xyz(s,.048,0,.337);p3=Q.xyz(s,.017,0,.316);m.bind['Lure']=(p,p2,'Head');pigment_tube(m,[p,p1,p2,p3],L*.0095,8 if lod==0 else 6,False,'Lure',base_u=.52,v0=.31,v1=.62)
  # Irregular rounded terminal lure integrated on same stalk, not floating.
  pigment_tube(m,[p3,Q.xyz(s,.014,0,.297),Q.xyz(s,.026,0,.285)],L*.020,10 if lod==0 else 7,True,'Lure',base_u=.53,v0=.20,v1=.52)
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
