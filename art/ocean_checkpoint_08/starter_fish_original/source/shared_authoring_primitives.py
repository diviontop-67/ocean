#!/usr/bin/env python3
"""Original V12 fictional fish art. Derived topology/atlas/skin methods from
our own prior procedural Koi/Herring/Mackerel/Fish source, but new anatomy,
rig, maps and all LOD meshes. No source mesh/image borrowed externally.
Blender +X nose +Z up; GLB +X nose +Y up. Unit is game stud.
"""
import bpy, math, os, sys, json, hashlib, argparse, struct, zlib, time
import numpy as np
from mathutils import Vector, Quaternion
from pathlib import Path
TAU=math.tau; ROOT=Path(__file__).resolve().parents[1]
# Profiles: (nose->tail station, lateral half-width, dorsal height, ventral depth)
# fractions of canonical total length; distinctive head, flank and tail contours.
SPEC={
'PEBBLEFIN':dict(key='Fish_Pebblefin_A',L=3.1,R=.75,period=1/1.8,profile=[(0,.021,.012,.023),(.018,.047,.040,.052),(.05,.073,.073,.079),(.10,.100,.116,.105),(.17,.117,.151,.132),(.26,.132,.177,.153),(.36,.135,.182,.159),(.46,.127,.169,.149),(.57,.103,.137,.121),(.68,.069,.095,.083),(.76,.039,.054,.048),(.815,.025,.030,.030)],head=.235,eye=(.139,.050,.046),gill=.245,mouth=(.008,.092,-.025),colors=((.82,.19,.035),(.99,.40,.053),(1.00,.89,.67)),fin=(.055,.70,.68),finEnd=(.13,.48,.50),iris=(.08,.42,.46),scales=(35,24),scalePower=.27,tail=[(.819,.030),(.868,.13),(.935,.20),(.988,.220),(1,.199),(.988,.105),(.943,0),(.994,-.112),(1,-.198),(.989,-.217),(.933,-.185),(.867,-.112),(.819,-.030)],
 fins=[('Dorsal',.265,.72,[(.265,.174),(.33,.224),(.41,.232),(.49,.220),(.58,.194),(.65,.151),(.72,.088)],1),('Anal',.55,.77,[(.55,-.121),(.60,-.170),(.65,-.181),(.72,-.146),(.77,-.045)],-1)],pec=(.267,.046,.190,-.155),pelv=(.46,.051,.11),wave=(6,9,12,18,22),finamp=10,source='Midas cichlid / bluegill-like oval freshwater anatomy; original approved orange/cream/teal collection portrait.'),
'DARTFIN':dict(key='Fish_Dartfin_A',L=3.6,R=.62,period=1/3.1,profile=[(0,.004,.007,.011),(.03,.027,.024,.024),(.08,.045,.044,.045),(.15,.064,.068,.064),(.24,.075,.088,.080),(.34,.079,.099,.088),(.44,.077,.093,.081),(.56,.061,.071,.064),(.68,.041,.047,.044),(.80,.019,.023,.021),(.86,.013,.015,.015)],head=.20,eye=(.126,.027,.029),gill=.218,mouth=(.006,.08,-.016),colors=((.025,.19,.42),(.04,.42,.82),(.78,.90,.91)),fin=(.18,.63,.85),finEnd=(.93,.66,.16),iris=(.06,.34,.41),scales=(48,24),scalePower=.18,tail=[(.86,.015),(.91,.085),(.98,.160),(1,.165),(.988,.100),(.922,0),(.988,-.10),(1,-.160),(.98,-.158),(.91,-.08),(.86,-.015)],fins=[('Dorsal',.31,.59,[(.31,.087),(.36,.155),(.42,.141),(.50,.108),(.59,.063)],1),('Anal',.60,.79,[(.60,-.056),(.646,-.108),(.70,-.09),(.79,-.025)],-1)],pec=(.235,.093,.17,-.105),pelv=(.48,.050,.085),wave=(3,5,8,15,25),finamp=7,source='Mackerel/Ladyfish anatomy and old original Mackerel rig methods; approved cobalt silver stripe and swept gold-edged fins.'),
'BRISTLEBACK':dict(key='Fish_Bristleback_A',L=4.1,R=1.2,period=1/1.3,profile=[(0,.008,.014,.025),(.024,.049,.040,.054),(.065,.100,.088,.095),(.12,.139,.135,.139),(.20,.170,.181,.180),(.29,.191,.207,.213),(.39,.196,.213,.222),(.50,.184,.198,.211),(.60,.149,.159,.169),(.70,.100,.109,.114),(.79,.048,.055,.055),(.865,.030,.038,.035)],head=.241,eye=(.124,.054,.041),gill=.25,mouth=(.008,.085,-.030),colors=((.72,.08,.07),(.93,.24,.11),(.99,.81,.52)),fin=(.045,.35,.40),finEnd=(.06,.66,.63),iris=(.20,.48,.37),scales=(32,24),scalePower=.31,tail=[(.865,.038),(.902,.083),(.955,.119),(.985,.116),(.998,.082),(1,.034),(1,-.018),(.997,-.072),(.982,-.112),(.954,-.119),(.904,-.080),(.865,-.035)],fins=[('Dorsal',.20,.75,[(.20,.181),(.234,.257),(.28,.215),(.33,.284),(.365,.222),(.43,.276),(.465,.217),(.53,.267),(.57,.192),(.635,.232),(.66,.153),(.71,.169),(.75,.075)],1),('Anal',.56,.78,[(.56,-.191),(.60,-.231),(.66,-.196),(.72,-.139),(.78,-.06)],-1)],pec=(.27,.047,.134,-.20),pelv=(.50,.038,.08),wave=(3,4,7,11,12),finamp=19,spiny=True,source='Porcupinefish modified-scale defensive spine and genuine puffer-like morphology; fictional freshwater species.'),
'NEEDLEFIN':dict(key='Fish_Needlefin_A',L=4.8,R=.7,period=1/2.7,profile=[(0,.003,.005,.004),(.05,.006,.008,.007),(.14,.009,.011,.009),(.22,.015,.016,.013),(.27,.027,.030,.026),(.32,.040,.047,.036),(.40,.048,.053,.041),(.50,.047,.054,.044),(.60,.043,.047,.038),(.70,.031,.034,.028),(.80,.014,.016,.015),(.865,.011,.014,.012)],head=.36,eye=(.310,.019,.020),gill=.374,mouth=(.002,.285,-.009),colors=((.22,.078,.048),(.63,.35,.16),(.91,.84,.64)),fin=(.30,.067,.09),finEnd=(.90,.33,.12),iris=(.52,.25,.08),scales=(57,20),scalePower=.24,tail=[(.865,.014),(.904,.052),(.975,.112),(1,.144),(.982,.098),(.934,.042),(.905,0),(.935,-.04),(.981,-.098),(1,-.143),(.972,-.106),(.907,-.050),(.865,-.012)],fins=[('Dorsal',.42,.75,[(.42,.048),(.46,.093),(.51,.117),(.57,.107),(.63,.077),(.69,.054),(.75,.031)],1),('Anal',.64,.78,[(.64,-.043),(.665,-.092),(.71,-.067),(.78,-.024)],-1)],pec=(.379,.026,.13,-.050),pelv=(.56,.012,.052),wave=(4,6,9,16,21),finamp=8,source='Needlefish long paired jaws and streamlined barracuda-like body; original fictional bronzed silver and oxblood/red-crested colorway (latest user distinct palette).'),
'ANCHORJAW':dict(key='Fish_Anchorjaw_A',L=4.5,R=1.1,period=1/1.4,profile=[(0,.032,.016,.035),(.025,.109,.036,.072),(.08,.156,.078,.122),(.14,.181,.108,.149),(.21,.183,.143,.173),(.30,.171,.175,.161),(.39,.149,.167,.142),(.51,.112,.132,.111),(.62,.074,.089,.074),(.73,.043,.053,.043),(.83,.025,.031,.031)],head=.30,eye=(.143,.055,.030),gill=.29,mouth=(.004,.19,-.051),colors=((.075,.13,.075),(.24,.35,.11),(.58,.55,.31)),fin=(.12,.31,.27),finEnd=(.42,.63,.26),iris=(.06,.63,.58),scales=(38,23),scalePower=.30,tail=[(.83,.031),(.89,.107),(.98,.17),(1,.153),(.983,.09),(.935,0),(.984,-.095),(1,-.153),(.979,-.169),(.89,-.10),(.83,-.031)],fins=[('Dorsal',.28,.71,[(.28,.163),(.35,.232),(.43,.223),(.51,.177),(.60,.141),(.71,.07)],1),('Anal',.56,.78,[(.56,-.092),(.61,-.139),(.68,-.103),(.78,-.04)],-1)],pec=(.29,.046,.20,-.164),pelv=(.48,.04,.084),wave=(8,10,13,17,19),finamp=13,armor=True,barbels=2,source='Wolffish/monkfish jaw and sturgeon scute/body analogues; original armored moss-green fictional freshwater encounter.'),
'GLOWGILL':dict(key='Fish_Glowgill_A',L=3.8,R=.8,period=1/1.6,profile=[(0,.006,.009,.015),(.024,.027,.024,.030),(.075,.050,.045,.055),(.13,.072,.080,.082),(.22,.092,.109,.112),(.33,.102,.130,.129),(.44,.096,.125,.117),(.55,.078,.095,.092),(.66,.050,.064,.059),(.76,.029,.043,.039),(.82,.019,.025,.025)],head=.245,eye=(.139,.036,.035),gill=.25,mouth=(.009,.095,-.024),colors=((.21,.032,.24),(.59,.12,.40),(.83,.46,.68)),fin=(.13,.37,.31),finEnd=(.44,.88,.63),iris=(.16,.65,.45),scales=(42,24),scalePower=.19,tail=[(.82,.025),(.865,.106),(.910,.177),(.951,.209),(.978,.204),(.990,.159),(.971,.111),(.992,.063),(.983,.019),(1,-.034),(.983,-.082),(.990,-.131),(.974,-.179),(.952,-.208),(.909,-.174),(.865,-.096),(.82,-.025)],fins=[('Dorsal',.24,.79,[(.24,.110),(.30,.170),(.38,.183),(.45,.220),(.51,.225),(.58,.203),(.65,.161),(.72,.117),(.79,.045)],1),('Anal',.42,.79,[(.42,-.123),(.47,-.166),(.52,-.201),(.60,-.224),(.66,-.197),(.73,-.138),(.79,-.038)],-1)],pec=(.27,.066,.235,-.172),pelv=(.45,.04,.087),wave=(5,8,11,16,18),finamp=21,glow=True,source='Photophore-inspired localized luminous rows, precise fin sculling, original violet-magenta body and luminous mint fins (latest user distinct palette).'),
'ZEBRAANGELFISH':dict(key='Fish_ZebraAngelfish_A',L=3.4,R=2.2,period=1/1.35,profile=[(0,.009,.011,.017),(.03,.024,.036,.038),(.07,.039,.067,.080),(.13,.052,.133,.141),(.19,.065,.217,.212),(.27,.074,.280,.267),(.36,.076,.293,.281),(.46,.067,.252,.249),(.55,.053,.175,.176),(.65,.035,.095,.097),(.744,.019,.040,.044),(.810,.011,.021,.021)],head=.23,eye=(.124,.055,.028),gill=.253,mouth=(.004,.072,-.012),colors=((.48,.55,.56),(.85,.89,.86),(1.,.98,.89)),fin=(.57,.65,.64),finEnd=(.085,.12,.14),iris=(.79,.26,.13),scales=(50,32),scalePower=.14,tail=[(.81,.021),(.87,.079),(.95,.145),(1,.15),(1,.074),(1,0),(1,-.074),(1,-.149),(.95,-.145),(.87,-.078),(.81,-.021)],fins=[('Dorsal',.195,.75,[(.195,.211),(.27,.338),(.39,.477),(.50,.602),(.565,.61),(.58,.517),(.625,.37),(.682,.198),(.75,.046)],1),('Anal',.263,.744,[(.263,-.257),(.345,-.357),(.44,-.466),(.554,-.584),(.61,-.590),(.625,-.475),(.666,-.293),(.711,-.128),(.744,-.044)],-1)],pec=(.30,.037,.19,-.16),pelv=(.21,.022,.112),wave=(1.4,3,5,7,12),finamp=8,angel=True,tall=True,source='Original Pterophyllum scalare anatomy study; USFWS freshwater angelfish species summary and University of Florida IFAS angelfish facts illustration (reference only), silver/black vertical zebra bars, tall compressed diamond body, elongate dorsal/anal and actual paired trailing pelvic filaments. Visual-only candidate, no capture/loot/zone authority.'),
'MIREMAW':dict(key='Creature_Miremaw_A',L=60.,R=10.3,period=1/.65,profile=[(0,.112,.112,.094),(.08,.147,.129,.126),(.16,.165,.143,.134),(.22,.160,.126,.131),(.29,.154,.126,.119),(.37,.143,.118,.109),(.46,.121,.105,.093),(.55,.100,.089,.083),(.622,.084,.078,.065),(.66,.070,.070,.060),(.70,.060,.062,.051),(.735,.051,.056,.046),(.78,.042,.044,.036),(.81,.033,.035,.032),(.875,.019,.026,.024)],head=.32,eye=(.12,.05,.018),gill=.245,mouth=(.005,.166,-.04),colors=((.045,.039,.044),(.125,.070,.065),(.24,.107,.077)),fin=(.102,.115,.127),finEnd=(.44,.175,.08),iris=(.52,.26,.075),scales=(35,22),scalePower=0.,tail=[(.875,.026),(.902,.065),(.932,.111),(.961,.143),(.990,.153),(1,.145),(.981,.117),(.992,.089),(.963,.066),(.974,.038),(.941,.010),(.963,-.033),(.991,-.055),(.970,-.080),(1,-.115),(.987,-.145),(.959,-.139),(.924,-.095),(.875,-.024)],fins=[('Dorsal',.345,.852,[(.345,.116),(.376,.145),(.410,.158),(.430,.118),(.460,.105),(.495,.148),(.533,.161),(.548,.105),(.572,.091),(.609,.139),(.642,.151),(.655,.086),(.680,.073),(.718,.120),(.750,.127),(.765,.072),(.795,.062),(.827,.099),(.840,.081),(.852,.034)],1),('Anal',.595,.85,[(.595,-.068),(.625,-.102),(.651,-.125),(.680,-.082),(.706,-.064),(.742,-.101),(.768,-.111),(.787,-.066),(.815,-.042),(.841,-.079),(.850,-.028)],-1)],pec=(.29,.015,.20,-.108),pelv=(.46,.016,.11),wave=(10,13,16,20,27),finamp=9,armor=True,barbels=0,boss=True,angler=True,glow=True,source='Original 60-stud monstrous deep angler with enormous actual hollow mouth, bulbous skull, articulated irregular ivory/copper fangs and luminous flexible lure. Anatomy reference: our historical authored Monster_AbyssalMaw_Hero, user-supplied dark bronze/copper angler reference. No external mesh/pixel copy, no fake surface breach or gameplay changes.'),
}
LOD={0:(24,14,10,3,10,8),1:(17,10,7,2,8,6),2:(11,8,5,2,6,5)}
# One atlas. Body UV periodic around ventral seam. Fin rays, real eye patch,
# armor tissue and mouth swatches in the right quarter; no generated external art.
def bodyuv(t,f):return (.025+.69*t,.025+.95*f)
def finuv(u,v):return (.745+.23*u,.025+.48*v)
def eyeuv(u,v):return (.756+.204*u,.537+.204*v)
def plateuv(u,v):return (.804+.168*u,.762+.12*v)
def bossplateuv(u,v):return (.749+.043*u,.762+.12*v)
SW={'seam':(.774,.939),'lip':(.832,.939),'barbel':(.890,.939),'dark':(.948,.939)}
def smooth(x,a,b):
 q=np.clip((x-a)/(b-a),0,1);return q*q*(3-2*q)
def mix(a,b,t):return np.asarray(a)+(np.asarray(b)-np.asarray(a))*np.asarray(t)[...,None]
def png(path,a):
 assert np.isfinite(a).all(),(path,'nonfinite texture values');a=np.asarray(np.clip(np.round(a*255),0,255),np.uint8);h,w=a.shape[:2];c=1 if a.ndim==2 else a.shape[2];a=a if c!=1 or a.ndim==2 else a[:,:,0]
 def ch(k,d):return struct.pack('!I',len(d))+k+d+struct.pack('!I',zlib.crc32(k+d)&0xffffffff)
 raw=b''.join(b'\x00'+np.ascontiguousarray(row).tobytes()for row in a[::-1]);path.write_bytes(b'\x89PNG\r\n\x1a\n'+ch(b'IHDR',struct.pack('!2I5B',w,h,8,{1:0,3:2,4:6}[c],0,0,0))+ch(b'IDAT',zlib.compress(raw,6))+ch(b'IEND',b''))
def maps(s,sp,out,res=1024):
 yy,xx=np.mgrid[0:res,0:res].astype(np.float32);U=(xx+.5)/res;V=(yy+.5)/res;t=np.clip((U-.025)/.69,0,1);a=((V-.025)/.95)*TAU-math.pi*.5;top=np.sin(a);side=np.abs(np.cos(a));rng=np.random.default_rng(441+len(sp)*13)
 wave=lambda f,g,p=0:np.sin(TAU*t*f+g*a+p)
 noise=(wave(4,3,.2)+.38*wave(17,11,1.1)+.15*wave(63,39,1.7))/.153e1;micro=rng.normal(0,.12,(res,res)).astype(np.float32)
 dorsal,flank,belly=[np.array(x,np.float32) for x in s['colors']]
 rgb=mix(np.tile(belly,(res,res,1)),flank,smooth(top,-.45,-.37));rgb=mix(rgb,dorsal,smooth(top,.51,.61))
 # anatomically curved opercular depression repeated symmetrically around sides.
 theta=np.arcsin(np.clip(top,-1,1));qg=np.clip((theta+.96)/1.96,0,1);gt=s['gill']-.023+.051*np.maximum(0,np.sin(qg*math.pi))**1.25-.006*np.cos(qg*math.pi)
 gill=np.exp(-((t-gt)/.0038)**2)*smooth(qg,0,.11)*(1-smooth(qg,.84,1))
 # Head has smooth fine pores, flank overlapping scales. Scale boundaries
 # curved rather than a grid or raised discrete circles.
 num,rows=s['scales'];row=np.floor(((a/TAU)%1)*rows);sv=((a/TAU)*rows)%1-.5;su=(t*num+.5*(row%2))%1-.5
 curve=.32-.86*sv*sv;edge=np.exp(-((su-curve)/.055)**2)*np.exp(-(sv/.59)**8);highlight=np.exp(-((su-(curve-.09))/.108)**2)*np.exp(-(sv/.61)**8);cent=np.exp(-((su+.15)/.38)**2-(sv/.44)**2)
 fade=smooth(t,s['head']-.012,s['head']+.06)*(1-smooth(t,s['profile'][-1][0]-.03,s['profile'][-1][0]+.015))
 cell=np.floor(t*num+.5*(row%2));vari=(np.sin(cell*17.13+row*37.17)*.5+np.sin(cell*7.23-row*14.99)*.35);rel=(.55*edge-.18*highlight+.30*cent)*fade;scale=s['scalePower']*(.27*highlight-.21*edge+.16*cent+.050*vari*cent)*fade
 rgb*=1-.09*gill[...,None]
 # Original accepted fictional palettes/markings. No body studs or external image.
 emit=np.zeros((res,res),np.float32)
 if sp=='PEBBLEFIN':
  # Deep orange shoulder and warm pale lower lip, three flush bilateral ovals.
  shoulder=np.exp(-((t-.23)/.095)**2-((top-.05)/.53)**2);rgb=mix(rgb,np.array([.98,.37,.07]),.25*shoulder);rgb=mix(rgb,np.array([.07,.37,.37]),gill*.78)
  spots=np.zeros_like(t)
  for cx,rx,cy,ry in [(.46,.041,.10,.082),(.56,.039,.075,.087),(.66,.034,.13,.077)]:
   mask=1-smooth(((t-cx)/rx)**2+((top-cy)/ry)**2,.74,1.1);spots=np.maximum(spots,mask*smooth(side,.67,.95))
  rgb=mix(rgb,np.array([1.,.89,.67]),spots*.97)
 elif sp=='ZEBRAANGELFISH':
  stripe=np.zeros_like(t)
  # Four strong natural trunk/eye vertical bands, one slender accent. Bands
  # vary subtly over dorsal/ventral curve; not a UV grid or decal.
  for c,w0,bend in [(.132,.027,.012),(.278,.044,.035),(.435,.060,-.024),(.588,.047,.019),(.778,.034,.006)]:
   q=(t-(c+bend*(top**2-.5)+.010*top)) / w0;stripe=np.maximum(stripe,1-smooth(abs(q),.72,1.13))
  rgb=mix(rgb,np.array([.034,.048,.053]),stripe*.98);rgb=mix(rgb,np.array([.93,.83,.50]),.19*np.exp(-((t-.10)/.12)**2)*smooth(top,.53,1.)*(1-stripe))
 elif sp=='DARTFIN':
  stripe=np.exp(-((top-.025-.03*wave(2,0))/.075)**2)*smooth(t,.16,.29)*(1-smooth(t,.82,.87));rgb=mix(rgb,np.array([.13,.91,.94]),stripe*.92)
 elif sp=='BRISTLEBACK':
  mark=np.zeros_like(t)
  for cx,cy in [(.28,.42),(.35,.57),(.41,.28),(.45,.77),(.53,.51),(.60,.28),(.65,.66),(.72,.39)]:mark=np.maximum(mark,1-smooth(((t-cx)/.018)**2+((top-cy)/.08)**2,.70,1.08))
  pigment=0.0
  rgb=mix(rgb,np.array([.44,.035,.025]),.26*smooth(top,.55,.70))
  for cx in [.24,.35,.46,.57,.68]:
   base=np.exp(-((t-cx)/.024)**2-((top-.91)/.18)**2);rgb=mix(rgb,np.array([1.,.57,.09]),base*.80)
  rgb=mix(rgb,np.array([1.,.79,.15]),mark*.92)
 elif sp=='NEEDLEFIN':
  tip=1-smooth(t,.035,.17);rgb=mix(rgb,np.array([.68,.13,.09]),tip*.82);stripe=np.exp(-((top+.03)/.052)**2)*smooth(t,.28,.39)*(1-smooth(t,.80,.86));rgb=mix(rgb,np.array([.98,.76,.41]),stripe*.70)
 elif sp in ['ANCHORJAW','MIREMAW']:
  moss=smooth(top,.18,.38)*(1-smooth(top,.48,.65));rgb=mix(rgb,np.array([.36,.43,.15]),moss*.40 if not s.get('boss')else 0.)
  if sp=='MIREMAW':
   line=np.exp(-((top+.38)/.065)**2)*smooth(t,.25,.32)*(1-smooth(t,.81,.88));spots=(1-smooth(abs(np.sin(t*math.pi*22)),.17,.35))*line;rgb=mix(rgb,np.array([.25,.74,.59]),spots*.74);emit=np.maximum(emit,spots*.40)
   # Irregular scar and mineral vein marks follow anatomy, not a decal grid.
   scar=np.exp(-((t-(.145+.075*(top-.30)))/.0025)**2)*smooth(top,-.17,.01)*(1-smooth(top,.51,.68));rgb=mix(rgb,np.array([.48,.29,.18]),scar*.69)
   gland=np.exp(-((t-(.105+.015*(top-.3)**2))/.075)**2-((top+.1)/.42)**2);rgb=mix(rgb,np.array([.21,.28,.17]),gland*.38)
   scaleMottle=smooth(.50+.17*vari*cent+.20*noise,.34,.77)*fade;rgb=mix(rgb,np.array([.22,.13,.09]),.11*scaleMottle)
   # Distinct broad copper serrated accent sweeps on the rear flank; no
   # copied red/black monster striping. Existing teal plate markers retained.
   bars=np.zeros_like(t)
   for ct,hh in [(.44,.30),(.53,.22),(.63,.37),(.74,.28),(.80,.22)]:
    q=(t-(ct+.054*(top-hh)))/.013;bars=np.maximum(bars,(1-smooth(abs(q),.60,1.0))*np.exp(-((top-hh)/.24)**4))
   rgb=mix(rgb,np.array([.38,.17,.085]),bars*.62*smooth(side,.43,.70))
 elif sp=='GLOWGILL':
  strip=np.exp(-((top-.06-.165*np.sin(t*TAU*1.8))/.047)**2)*smooth(t,.28,.39)*(1-smooth(t,.79,.82));dotted=(1-smooth(abs(np.sin(t*math.pi*22)),.20,.42))*np.exp(-((top+.21+.13*np.sin(t*TAU*1.8))/.085)**2)*smooth(t,.23,.32)*(1-smooth(t,.80,.83))
  gillglow=np.exp(-((t-gt-.018)/.006)**2)*smooth(qg,.04,.18)*(1-smooth(qg,.84,.97));glow=np.maximum.reduce([strip,dotted,gillglow]);rgb=mix(rgb,np.array([.20,.96,.78]),glow*.95);emit=np.maximum(emit,glow*.85)
 height=np.zeros_like(t)
 if s.get('boss'):
  # Band-limited stochastic mottles on broad head. Continuous across UV wraps,
  # subtle pores reduce the toy-plastic appearance without geometry overload.
  fbm=(.52*wave(8,7,1.23)+.24*wave(31,-18,.39)+.15*wave(89,43,2.31)+.09*wave(173,-97,.48));grain=.60*fbm+.32*micro;headmask=1-smooth(t,.18,.35);rgb*=1+(.05*grain*headmask)[...,None];height+=0
  browMark=np.exp(-((t-.12)/.052)**2-((top-.63)/.14)**2);rgb=mix(rgb,np.array([.21,.11,.07]),.30*browMark)
 rough=np.full_like(t,.60)
 # Fins: true ray topology is in mesh silhouette, striation is texture detail.
 fu=np.clip((U-.745)/.23,0,1);fv=np.clip((V-.025)/.48,0,1);rays=np.sin(TAU*(fu*(22 if sp=='MIREMAW' else 17)+.025*np.sin(fv*8+fu*5)));ray=np.power((rays+1)*.5,10);fin=mix(np.tile(np.array(s['fin']),(res,res,1)),np.array(s['finEnd']),smooth(fv,0,.94)*(.55 if sp!='NEEDLEFIN'else .65));fin=mix(fin,np.array(s['finEnd']),smooth(fv,.72,.85)*.48)
 if sp=='MIREMAW':
  # Broad warm mineral edge and subdued dark rays follow real ragged fin tips.
  fin=mix(fin,np.array([.54,.23,.10]),smooth(fv,.84,.97)*.66);rib=(.5+.5*np.sin(TAU*(fu*7+.07*np.sin(fv*7))));fin=mix(fin,np.array([.09,.13,.14]),smooth(rib,.79,1.)*.21*smooth(fv,.16,.85))
 if sp=='ZEBRAANGELFISH':
  bands=(1-smooth(abs(np.sin(math.pi*(fu*3.7+.11*fv+.09*np.sin(3*fv)))),.40,.60));fin=mix(fin,np.array([.035,.055,.062]),.88*bands*(.5+.5*fv));fin=mix(fin,np.array([.06,.09,.105]),smooth(fv,.72,1)*.44);fin+=0
 if sp=='DARTFIN':fin=mix(fin,np.array(s['finEnd']),smooth(fv,.74,1)*.88)
 if sp=='NEEDLEFIN':
  dorsal=U<.860;cool=mix(np.tile(np.array([.32,.105,.10]),(res,res,1)),np.array([.76,.56,.23]),smooth(fv,.03,.94));cool+=0;warm=mix(fin,np.array(s['finEnd']),smooth(fv,.47,1)*.93);fin=np.where(dorsal[...,None],warm,cool)
 mask=(U>.735)&(V<.517);rgb=np.where(mask[...,None],fin,rgb);height=np.where(mask,0,height);rough=np.where(mask,.46-.17*fv,rough);emit=np.where(mask,0,emit)
 if sp=='GLOWGILL':
  dots=np.exp(-((fv-.83)/.06)**2)*(1-smooth(abs(np.sin(fu*math.pi*12)),.21,.42));rgb=np.where(mask[...,None],mix(rgb,np.array([.23,.93,.79]),dots*.82),rgb);emit=np.where(mask,dots*.63,emit)
 # Eye atlas iris, tear-film dark edge and subtle true corneal material roughness.
 eu=(U-.858)/.102;ev=(V-.639)/.102;er=np.sqrt(eu*eu+ev*ev);et=np.arctan2(ev,eu);iris=np.array(s['iris']);eye=np.tile(iris,(res,res,1));eye=mix(eye,np.array([.014,.025,.029]),1-smooth(er,.77,.81));eye=mix(eye,np.array([.045,.067,.067]),smooth(er,.91,1.0));catch=np.exp(-((eu+.24)/.13)**2-((ev-.31)/.105)**2);eye=mix(eye,np.array([.92,.99,.98]),catch*.70)
 em=(U>.738)&(V>=.517)&(V<.752);rgb=np.where(em[...,None],eye,rgb);height=np.where(em,0,height);rough=np.where(em,.135,rough);emit=np.where(em,0,emit)
 # Armor tile: irregular organic mineral scute relief, teal/brown edge, no
 # uniform gray plastic. Same UV tile repeated on authored beveled plates.
 pu=(U-.748)/.224;pv=(V-.762)/.12;grain=(np.sin(pu*31+pv*12)+.47*np.sin(pu*83-pv*59)+.23*np.sin(pu*181+pv*123))/1.7;rim=smooth(pv,.05,.20)*(1-smooth(pv,.79,.99));plate=mix(np.tile(np.array([.19,.30,.24]),(res,res,1)),np.array([.65,.58,.28]),.12+.36*rim+.20*grain)
 pr=np.sqrt(((pu-.5)*2)**2+((pv-.5)*2)**2);ridge=np.exp(-((pv-.5)/.045)**2)*(1-smooth(abs(pu-.47),.32,.5));plate=mix(plate,np.array([.57,.56,.24]),.35*ridge);plate=mix(plate,np.array([.10,.29,.24]),smooth(pr,.78,1.08)*.58)
 if sp=='ANCHORJAW':plate=np.tile(np.array([.21,.34,.13]),(res,res,1))
 pm=(U>.735)&(V>=.752)&(V<.90);rgb=np.where(pm[...,None],plate,rgb);height=np.where(pm,0,height);rough=np.where(pm,.55+.08*grain,rough);emit=np.where(pm,0,emit)
 if sp=='MIREMAW':
  rgb=np.where(pm[...,None],np.tile(np.array([.20,.145,.12]),(res,res,1))*(.84+.22*grain[...,None]),rgb)
  ep=(pm)&(U>.744)&(U<.800);plateGlow=smooth(pv,.10,.37)*(1-smooth(pv,.79,.98));rgb=np.where(ep[...,None],mix(rgb,np.array([.24,.82,.63]),.15+.31*plateGlow),rgb);emit=np.where(ep,.10+.45*plateGlow,emit)
 swcolors={'seam':mix(flank,np.array([.09,.10,.10]),.66),'lip':mix(flank,belly,.52),'barbel':mix(belly,np.array([.55,.46,.24]),.40),'dark':np.array([.035,.027,.032])}
 if s.get('boss'):swcolors={'seam':np.array([.055,.036,.034]),'lip':np.array([.15,.070,.040]),'barbel':np.array([.85,.69,.42]),'dark':np.array([.015,.012,.017])}
 for name,(u,v)in SW.items():
  m=(abs(U-u)<.027)&(V>=.905);rgb[m]=swcolors[name];height[m]=0;rough[m]=.48;emit[m]=0
 if s.get('boss'):
  # Separate amber luminous lure-organ patch and deep ember gum color. The
  # two weak plates remain their own emission atlas area.
  lumen=(U>.905)&(U<.933)&(V>.963);rgb[lumen]=[1.,.65,.16];emit[lumen]=1.;rough[lumen]=.31
 # Guard atlas texel borders through padded regions; normal in tangent space.
 dy,dx=np.gradient(height);norm=np.stack([-dx*2.6,-dy*2.6,np.ones_like(height)],-1);norm/=np.maximum(1e-8,np.linalg.norm(norm,axis=-1,keepdims=True));norm=norm*.5+.5
 rgb=np.clip(rgb,0,1);rough=np.clip(rough,.13,.82);orm=np.stack([np.ones_like(rough),rough,np.zeros_like(rough)],-1)
 out.mkdir(parents=True,exist_ok=True);files={};filedata={'BaseColor':rgb,'Normal':norm,'ORM':orm,'Roughness':rough,'Metalness':np.zeros_like(rough)}
 if s.get('glow'):filedata.update({'EmissiveMask':emit,'Emission':rgb*emit[...,None]})
 for k,a0 in filedata.items():path=out/(s['key']+'_'+k+'.png');png(path,a0);files[k]=path
 imgs={}
 for k,path in files.items():
  if k in ('Roughness','Metalness','EmissiveMask','Normal'):continue
  im=bpy.data.images.load(str(path),check_existing=False);im.colorspace_settings.name='sRGB' if k in ('BaseColor','Emission')else 'Non-Color';im.pack();imgs[k]=im
 return imgs,files

def mat_for(s,imgs):
 m=bpy.data.materials.new(s['key']+'_SkinAtlas');m.use_nodes=True;n=m.node_tree.nodes;l=m.node_tree.links;p=n.get('Principled BSDF');p.inputs['Base Color'].default_value=(.5,.5,.5,1);p.inputs['Metallic'].default_value=0.;p.inputs['Roughness'].default_value=.38;p.inputs['Specular IOR Level'].default_value=.23;p.inputs['Coat Weight'].default_value=0.;p.inputs['Coat Roughness'].default_value=.45
 def tex(key,loc):a=n.new('ShaderNodeTexImage');a.image=imgs[key];a.location=loc;return a
 texc=tex('BaseColor',(-650,260));l.new(texc.outputs['Color'],p.inputs['Base Color'])
 orm=tex('ORM',(-650,-350));sep=n.new('ShaderNodeSeparateColor');l.new(orm.outputs['Color'],sep.inputs['Color']);l.new(sep.outputs['Green'],p.inputs['Roughness']);l.new(sep.outputs['Blue'],p.inputs['Metallic'])
 if 'Emission'in imgs:
  em=tex('Emission',(-650,-600));l.new(em.outputs['Color'],p.inputs['Emission Color']);p.inputs['Emission Strength'].default_value=1.9 if s.get('boss')else 1.0
 m.use_backface_culling=False;return m

def interp(points,t):
 # shape-preserving cubic Hermite (Fritsch-Carlson tangents), stable maxima
 # without angular station seams or overshoot beyond the game envelope.
 if t<=points[0][0]:return tuple(points[0][1:])
 if t>=points[-1][0]:return tuple(points[-1][1:])
 i=next(j for j in range(len(points)-1)if points[j][0]<=t<=points[j+1][0]);a,b=points[i],points[i+1];h=b[0]-a[0];f=(t-a[0])/h;f2=f*f;f3=f2*f
 def tangent(j,k):
  if j==0:return (points[1][k]-points[0][k])/(points[1][0]-points[0][0])
  if j==len(points)-1:return (points[j][k]-points[j-1][k])/(points[j][0]-points[j-1][0])
  l=(points[j][k]-points[j-1][k])/(points[j][0]-points[j-1][0]);r=(points[j+1][k]-points[j][k])/(points[j+1][0]-points[j][0]);return 0 if l*r<=0 else 2*l*r/(l+r)
 out=[]
 for k in range(1,len(a)):out.append((2*f3-3*f2+1)*a[k]+(f3-2*f2+f)*h*tangent(i,k)+(-2*f3+3*f2)*b[k]+(f3-f2)*h*tangent(i+1,k))
 return tuple(out)
def poly(points,u):
 # Smooth authored outline points with a shape-preserving arc parameter.
 # Clamp component extrema so thin dorsal/caudal tips never overshoot.
 v=max(0,min(.999999999,u))*(len(points)-1);i=min(len(points)-2,int(v));q=v-i;q2=q*q;q3=q2*q
 p0,p1,p2,p3=points[max(0,i-1)],points[i],points[i+1],points[min(len(points)-1,i+2)]
 out=[]
 for a,b,c,d in zip(p0,p1,p2,p3):
  mm=.5*(c-a);nn=.5*(d-b);val=(2*q3-3*q2+1)*b+(q3-2*q2+q)*mm+(-2*q3+3*q2)*c+(q3-q2)*nn;out.append(max(min(b,c),min(max(b,c),val)))
 return tuple(out)
def xyz(s,t,y,z):return Vector(((.5-t)*s['L'],y*s['L'],z*s['L']))
def surface(s,t,a,off=0):
 w,h,b=interp(s['profile'],t);sin=math.sin(a);cos=math.cos(a)
 # Continuous smooth sculpt: cheek plateau, shallow orbit depression,
 # pronounced posterior opercular groove, not a separate spherical head.
 et,ez,er=s['eye'];head=math.exp(-((t-(et+.047))/.077)**2)*math.exp(-((sin+.23)/.50)**2);orbit=math.exp(-((t-et)/(.055 if not s.get('boss')else .035))**2)*math.exp(-((sin-.39)/.30)**2)
 w+=.0048*head-(.0034*orbit if s.get('boss')else 0.)
 aq=math.asin(max(-1,min(1,sin)));q=max(0,min(1,(aq+.96)/1.96));gt=s['gill']-.023+.051*math.sin(q*math.pi)**1.25-.006*math.cos(q*math.pi)
 groove=.0035*math.exp(-((t-gt)/.007)**2)*max(0,math.sin(q*math.pi)) if abs(cos)>.4 else 0
 w-=groove
 if s.get('angler') and t>.31:
  taper=smooth_num(t,.33,.41)*(1-smooth_num(t,.78,.87));plateGate=1-math.exp(-((t-.65418)/.060)**2)
  lobes=.0050*(.5+.5*math.cos(42*t+1.3))*taper;sideRidge=math.exp(-((sin-.43)/.19)**2)+.46*math.exp(-((sin+.26)/.15)**2);w+=lobes*sideRidge*plateGate
 z=(h if sin>=0 else b)*sin
 if s.get('armor') and not s.get('boss') and t<.24:
  lower=max(0,-sin);jaw=.012*math.exp(-((t-.095)/.085)**2)*lower**2;w+=jaw;z-=jaw*.65
  brow=.018*math.exp(-((t-.143)/.043)**2)*math.exp(-((sin-.63)/.20)**2);w+=brow;z+=.008*math.exp(-((t-.14)/.068)**2)*max(0,sin)**4
 if s.get('boss') and not s.get('angler') and t<.19:
  # A real upper jaw overhang. Lower jaw has its own closed weighted loft.
  if sin<0:
   fac=.35+.65*smooth_num(t,.085,.19);z*=fac
  z+=.006*(1-t/.19)
  # Cranial eyebrow above recessed small eyes; real contour not mounted rocks.
  brow=.014*math.exp(-((t-.118)/.038)**2)*math.exp(-((sin-.64)/.19)**2);w+=brow;z+=.006*math.exp(-((t-.10)/.074)**2)*max(0,sin)**4
 return xyz(s,t,(w+off)*cos,z+off*sin)
def body_weights(s,t):
 nodes=[(.10,'Head'),(.26,'Spine_01'),(.40,'Spine_02'),(.56,'Spine_03'),(.69,'Spine_04'),(.80,'Tail_01'),(.89,'Tail_02'),(.99,'Tail_03')]
 if s.get('boss'):nodes=[(.085,'Head'),(.66,'Spine_01'),(.74,'Spine_02'),(.805,'Spine_03'),(.86,'Spine_04'),(.905,'Tail_01'),(.955,'Tail_02'),(.99,'Tail_03')]
 if t<=nodes[0][0]:return {nodes[0][1]:1.}
 for (a,k),(b,m) in zip(nodes,nodes[1:]):
  if t<=b:q=(t-a)/(b-a);q=q*q*(3-2*q);return {k:1-q,m:q}
 return {nodes[-1][1]:1.}
def blendw(base,k,amt):
 d={j:v*(1-amt)for j,v in base.items()if v>1e-6};d[k]=d.get(k,0)+amt;return d
class ArtMesh:
 def __init__(self,s,lod):self.s=s;self.lod=lod;self.v=[];self.uv=[];self.w=[];self.f=[];self.fuv=[];self.bind={};self.smooth_faces=set();self.boss_eye_markers=[]
 def vtx(self,p,uv=None,weights=None):
  p=Vector(p);self.v.append(tuple(p));self.uv.append(uv or SW['lip']);self.w.append(weights or body_weights(self.s,.5-p.x/self.s['L']));return len(self.v)-1
 def face(self,indices,uv=None):
  idx=list(indices)
  # Triangulate now, reject collapsed/near-zero areas before export.
  if len(idx)>3:
   for i in range(1,len(idx)-1):self.face([idx[0],idx[i],idx[i+1]],[uv[0],uv[i],uv[i+1]]if uv else None)
   return
  if len(set(idx))<3:return
  a,b,c=[Vector(self.v[i])for i in idx]
  if (b-a).cross(c-a).length<1e-10:return
  self.f.append(tuple(idx));self.fuv.append(tuple(uv) if uv else tuple(self.uv[i]for i in idx))
 def ordinary_body(self,rows,rad,start=0.):
  s=self.s;L=s['L'];end=s['profile'][-1][0];tt=[start+(end-start)*i/rows for i in range(rows+1)];aa=[TAU*j/rad-math.pi*.5 for j in range(rad+1)];et,ez,er=s['eye'];h=interp(s['profile'],et)[1];ac0=math.asin(min(.75,ez/max(.012,h)));R=er*L*.80
  def normal(t,a):
   e=.0004;u=surface(s,t+e,a)-surface(s,t-e,a);v=surface(s,t,a+e)-surface(s,t,a-e);n=u.cross(v).normalized();out=Vector((0,math.cos(a),math.sin(a)))
   if n.dot(out)<0:n=-n
   return n
  def uv(t,a):return bodyuv(t,(a+math.pi*.5)/TAU)
  def point(t,a,offset=0.):return surface(s,t,a)+normal(t,a)*offset
  # Previous actual eyeball radius and eye position preserved. Parameter
  # radii use true local shell derivatives, not a misplaced sphere.
  patches=[]
  for side in (1,-1):
   ac=ac0 if side==1 else math.pi-ac0;e=.0004;Lt=(surface(s,et+e,ac)-surface(s,et-e,ac)).length/(2*e);La=(surface(s,et,ac+e)-surface(s,et,ac-e)).length/(2*e);dt=R/max(Lt,1e-5);da=R/max(La,1e-5)*(.80 if s.get('armor')else .96)
   i0=max(0,max(i for i,t in enumerate(tt)if t<=max(0.,et-dt*1.36)));i1=min(rows,min(i for i,t in enumerate(tt)if t>=min(end,et+dt*1.36)))
   j0=max(1,max(j for j,a in enumerate(aa)if a<=ac-da*1.36));j1=min(rad-1,min(j for j,a in enumerate(aa)if a>=ac+da*1.36));assert i1>i0 and j1>j0,(s['key'],self.lod,i0,i1,j0,j1)
   patches.append((side,ac,dt,da,i0,i1,j0,j1))
  rr=[]
  for i,t in enumerate(tt):rr.append([self.vtx(surface(s,t,aa[j]),bodyuv(t,j/rad))for j in range(rad)])
  for i in range(rows):
   for j in range(rad):
    if any(i0<=i<i1 and j0<=j<j1 for side,ac,dt,da,i0,i1,j0,j1 in patches):continue
    jj=(j+1)%rad;self.face([rr[i][j],rr[i+1][j],rr[i+1][jj],rr[i][jj]],[bodyuv(tt[i],j/rad),bodyuv(tt[i+1],j/rad),bodyuv(tt[i+1],(j+1)/rad),bodyuv(tt[i],(j+1)/rad)])
  for side,ac,dt,da,i0,i1,j0,j1 in patches:
   # Actual shared local head-cell perimeter. All exterior faces touch
   # original body IDs; no disconnected eye, eyebrow or socket mockup.
   path=[(i,j0)for i in range(i0,i1)]+[(i1,j)for j in range(j0,j1)]+[(i,j1)for i in range(i1,i0,-1)]+[(i0,j)for j in range(j1,j0,-1)];N=len(path);assert N>=4
   a0=[];border=[]
   for i,j in path:a0.append(math.atan2((aa[j]-ac)/da,(tt[i]-et)/dt));border.append(rr[i][j])
   theta=[]
   for j,q in enumerate(a0):
    v=a0[(j+1)%N];diff=math.atan2(math.sin(v-q),math.cos(v-q));theta.extend([q,q+diff*.5])
   N2=len(theta);ring=[];fs0=len(self.f)
   for q in theta:
    t=et+dt*1.18*math.cos(q);a=ac+da*1.18*math.sin(q);ring.append(self.vtx(point(t,a,R*.045),uv(t,a)))
   for j in range(N):
    k=(j+1)%N;i=2*j;l=(2*j+1)%N2;u=(2*j+2)%N2;self.face([border[j],border[k],ring[u]]);self.face([border[j],ring[u],ring[l]]);self.face([border[j],ring[l],ring[i]])
   prev=ring
   # Natural narrow stitched orbital transition, using the same earlier
   # species-specific lip-pale color. No extra cosmetic eyebrow shape.
   for r,offset in [(1.025,R*.075),(.96,R*.028)]:
    ring=[]
    for q in theta:
     t=et+dt*r*math.cos(q);a=ac+da*r*math.sin(q);col=uv(t,a)if r>1.0 else SW['lip'];ring.append(self.vtx(point(t,a,offset),col))
    for j in range(N2):k=(j+1)%N2;self.face([prev[j],prev[k],ring[k],ring[j]])
    prev=ring
   self.smooth_faces.update(range(fs0,len(self.f)))
   # Polished prior iris appearance, real corneal geometry connected to
   # skin rim. Removed underlying body cells prevent eye clipping.
   fs0=len(self.f)
   for r in (.69,.39,.18):
    ring=[]
    for q in theta:
     t=et+dt*r*math.cos(q);a=ac+da*r*math.sin(q);ring.append(self.vtx(point(t,a,R*(.028+.29*(1-(r/.96)**2))),eyeuv(.5+.49*r/.96*math.cos(q),.5+.49*r/.96*math.sin(q))))
    pr=.96 if r==.69 else .69 if r==.39 else .39
    for j in range(N2):
     k=(j+1)%N2;u0=eyeuv(.5+.49*pr/.96*math.cos(theta[j]),.5+.49*pr/.96*math.sin(theta[j]));u1=eyeuv(.5+.49*pr/.96*math.cos(theta[k]),.5+.49*pr/.96*math.sin(theta[k]));self.face([prev[j],prev[k],ring[k],ring[j]],[u0,u1,self.uv[ring[k]],self.uv[ring[j]]])
    prev=ring
   pp=point(et,ac,R*.318);n=normal(et,ac);center=self.vtx(pp,eyeuv(.5,.5))
   for j in range(N2):self.face([prev[j],prev[(j+1)%N2],center],[self.uv[prev[j]],self.uv[prev[(j+1)%N2]],eyeuv(.5,.5)])
   self.smooth_faces.update(range(fs0,len(self.f)));self.boss_eye_markers.append((tuple(pp),tuple(n),N2))
  for k in [0,rows]:
   t=tt[k];center=self.vtx(xyz(s,t,0,0),bodyuv(t,.5));r=rr[k]
   for j in range(rad):self.face([center,r[(j+1)%rad],r[j]]if k==0 else [center,r[j],r[(j+1)%rad]])
 def body(self,rows,rad,start=0.):
  if not self.s.get('boss'):return self.ordinary_body(rows,rad,start)
  end=self.s['profile'][-1][0];rr=[]
  for i in range(rows+1):
   t=start+(end-start)*i/rows;rr.append([self.vtx(surface(self.s,t,TAU*j/rad-math.pi*.5),bodyuv(t,j/rad))for j in range(rad)])
  for i in range(rows):
   for j in range(rad):
    jj=(j+1)%rad;t0=start+(end-start)*i/rows;t1=start+(end-start)*(i+1)/rows
    self.face([rr[i][j],rr[i+1][j],rr[i+1][jj],rr[i][jj]],[bodyuv(t0,j/rad),bodyuv(t1,j/rad),bodyuv(t1,(j+1)/rad),bodyuv(t0,(j+1)/rad)])
  for k in [0,rows]:
   t=start+(end-start)*k/rows;center=self.vtx(xyz(self.s,t,0,0),SW['dark'] if self.s.get('angler')and k==0 else bodyuv(t,.5));r=rr[k]
   for j in range(rad):self.face([center,r[(j+1)%rad],r[j]]if k==0 else [center,r[j],r[(j+1)%rad]],[SW['dark']]*3 if self.s.get('angler')and k==0 else None)
 def sheet(self,base,outline,nu,nv,normal,thick=.0013,finbone=None,parentbone=None):
  s=self.s;rr=[];normal=Vector(normal).normalized()
  if finbone and finbone not in self.bind:
   bp=base(.34);op=outline(.48);self.bind[finbone]=(bp,op,parentbone)
  for sign in [1,-1]:
   layer=[]
   for i in range(nu+1):
    u=i/nu;r=[];p0,p1=base(u),outline(u)
    for j in range(nv+1):
     v=j/nv;p=p0.lerp(p1,v)+normal*(math.sin(math.pi*v)*(.0018+.002*math.sin(math.pi*u))*s['L']+sign*s['L']*thick*(.28+.52*math.sin(math.pi*v)))
     wt=body_weights(s,.5-p.x/s['L']);wt=blendw(wt,finbone,smooth_num(v,.0,.85)*.96)if finbone else wt
     r.append(self.vtx(p,finuv((.47*u if finbone=='Dorsal' else .53+.47*u) if s['key']=='Fish_Needlefin_A' else u,v),wt))
    layer.append(r)
   for i in range(nu):
    for j in range(nv):
     f=[layer[i][j],layer[i+1][j],layer[i+1][j+1],layer[i][j+1]];self.face(f if sign>0 else f[::-1])
   rr.append(layer)
  a,b=rr
  for j in (0,nv):
   for i in range(nu):self.face([a[i][j],a[i+1][j],b[i+1][j],b[i][j]])
  for i in (0,nu):
   for j in range(nv):self.face([a[i][j],a[i][j+1],b[i][j+1],b[i][j]])
 def caudal(self,nu,nv):
  s=self.s;end=s['profile'][-1][0];root=xyz(s,end-.011,0,0);rr=[];nu=max(nu,10)
  for sign in [1,-1]:
   c=self.vtx(root+Vector((0,sign*s['L']*.0006,0)),finuv(.765 if s['key']=='Fish_Needlefin_A'else .5,0));rows=[]
   for j in range(1,nv+1):
    v=j/nv;ring=[]
    for i in range(nu+1):
     u=i/nu;t,z=poly(s['tail'],u);target=xyz(s,t,0,z);p=root.lerp(target,v);p.y+=s['L']*(.0021*math.sin(math.pi*v)*math.sin(math.pi*u)+sign*.0015*(.30+.6*math.sin(math.pi*v)))
     ring.append(self.vtx(p,finuv((.53+.47*u) if s['key']=='Fish_Needlefin_A'else u,v)))
    rows.append(ring)
   for i in range(nu):self.face([c,rows[0][i],rows[0][i+1]]if sign>0 else [c,rows[0][i+1],rows[0][i]])
   for j in range(nv-1):
    for i in range(nu):
     f=[rows[j][i],rows[j+1][i],rows[j+1][i+1],rows[j][i+1]];self.face(f if sign>0 else f[::-1])
   rr.append((c,rows))
  (ca,a),(cb,b)=rr
  for i in range(nu):self.face([a[-1][i],a[-1][i+1],b[-1][i+1],b[-1][i]])
  for i in (0,nu):
   self.face([ca,a[0][i],b[0][i],cb]);
   for j in range(nv-1):self.face([a[j][i],a[j+1][i],b[j+1][i],b[j][i]])
 def tube(self,pts,radius,sides,uv,taper=False,bone=None):
  pts=list(map(Vector,pts));rr=[]
  for i,p in enumerate(pts):
   t=(pts[min(len(pts)-1,i+1)]-pts[max(0,i-1)]).normalized();a=t.cross(Vector((0,0,1)))
   if a.length<.001:a=t.cross(Vector((1,0,0)))
   a.normalize();d=t.cross(a).normalized();r0=radius*(.2+.8*(1-i/max(1,len(pts)-1))if taper else 1)
   rr.append([self.vtx(p+r0*(a*math.cos(TAU*j/sides)+d*math.sin(TAU*j/sides)),uv,{bone:1.}if bone else None)for j in range(sides)])
  for i in range(len(rr)-1):
   for j in range(sides):self.face([rr[i][j],rr[i+1][j],rr[i+1][(j+1)%sides],rr[i][(j+1)%sides]])
  self.face(rr[0][::-1]);self.face(rr[-1])
 def eye(self,t,a,r,n):
  first=len(self.f);s=self.s;p=surface(s,t,a,-.003);side=1 if math.cos(a)>=0 else -1;R=r*s['L']*(.80 if not s.get('boss')else 1.0);rings=[];nr=max(3,n//2)
  # Elliptical corneal cap embedded in the sculpted orbit, not a globe.
  normal=Vector((.08,side,.14)).normalized();ex=Vector((1,0,0));ex=(ex-normal*ex.dot(normal)).normalized();ez=normal.cross(ex).normalized()
  ellipse=.65 if s.get('boss')else .80 if s.get('armor')else .96;center=self.vtx(p+normal*R*(.24 if s.get('boss')else .42),eyeuv(.5,.5))
  for i in range(1,nr+1):
   ar=(math.pi*.53)*i/nr;rad=math.sin(ar);dep=math.cos(ar)*(.31 if s.get('boss')else .45)*R
   ring=[]
   for j in range(n):
    th=TAU*j/n;pos=p+normal*dep+R*rad*(ex*math.cos(th)+ez*ellipse*math.sin(th));ring.append(self.vtx(pos,eyeuv(.5+.493*rad*math.cos(th),.5+.493*rad*math.sin(th))))
   rings.append(ring)
  for j in range(n):self.face([center,rings[0][j],rings[0][(j+1)%n]])
  for i in range(len(rings)-1):
   for j in range(n):self.face([rings[i][j],rings[i+1][j],rings[i+1][(j+1)%n],rings[i][(j+1)%n]])
  self.face(rings[-1][::-1])
  if self.lod<2:
   # Small real fleshy orbital transition: two smoothly rounded annular
   # rows root into the cheek rather than a protruding cartoon glass globe.
   outer=[]
   for ratio,depth in [(1.00,.065),(1.095,.12),(1.18,-.25)]:
    ring=[]
    for j in range(n):
     th=TAU*j/n;vec=ex*math.cos(th)+ez*ellipse*math.sin(th);pos=p+normal*(R*depth)+vec*(R*ratio);uv=(SW['lip'] if ratio<1.11 else bodyuv(t,(a+math.pi*.5)%TAU/TAU));ring.append(self.vtx(pos,uv))
    outer.append(ring)
   for i in range(2):
    for j in range(n):self.face([outer[i][j],outer[i+1][j],outer[i+1][(j+1)%n],outer[i][(j+1)%n]])
  self.smooth_faces.update(range(first,len(self.f)))
 def plate(self,ct,ca,rt,ra,height,n=12,rings=3,glow=False,marker=None):
  s=self.s;rr=[];centerpos=surface(s,ct,ca,height);uvmap=bossplateuv if glow else plateuv;wt={marker:1.}if marker else None;center=self.vtx(centerpos,uvmap(.50,.5),wt);seed=math.sin(ct*120+ca*18)*.11
  if marker:self.bind[marker]=(centerpos,centerpos+Vector((0,0,.55)),'Spine_01')
  for i in range(1,rings+1):
   r=i/rings;ring=[]
   for k in range(n):
    ang=TAU*k/n;irreg=1+.08*math.sin(3*ang+seed)+.045*math.cos(5*ang);u=r*math.cos(ang)*irreg;v=r*math.sin(ang)*irreg;t=ct+rt*u;a=ca+ra*v;offset=height*(1-r**3)+.0007;pos=surface(s,t,a,offset)
    uv=uvmap(.5+.46*u,.5+.46*v);ring.append(self.vtx(pos,uv,wt))
   rr.append(ring)
  for k in range(n):self.face([center,rr[0][k],rr[0][(k+1)%n]])
  for i in range(rings-1):
   for k in range(n):self.face([rr[i][k],rr[i+1][k],rr[i+1][(k+1)%n],rr[i][(k+1)%n]])
  # Close under surface; no dangling ridge or floating stud.
  self.face(rr[-1][::-1])
 def scute(self,ct,ca,rt,ra,height,n=12,rings=3,glow=False,marker=None):
  s=self.s;uvmap=bossplateuv if glow else plateuv;wt={marker:1.}if marker else None;height=height if s.get('boss')else height*.32;centerpos=surface(s,ct,ca,height);center=self.vtx(centerpos,uvmap(.5,.5),wt);rr=[]
  if marker:self.bind[marker]=(centerpos,centerpos+Vector((0,0,.55)),'Spine_01')
  for i in range(1,rings+1):
   r=i/rings;ring=[]
   for k in range(n):
    ang=TAU*k/n;u=math.cos(ang)*r;v=math.sin(ang)*r;d=.96 if u<0 else .96+.22*u;u*=d if s.get('boss')else 1;v*=1-(.43 if s.get('boss')else .19)*max(0,u);t=ct+rt*u;a=ca+ra*v
    # Thin root edge, swept pointed trailing ridge and bevel along flank.
    offset=.00045+height*(1-r**1.35)+max(0,u)**3*(.0026 if s.get('boss')else .0006)*(1-abs(v));pos=surface(s,t,a,offset)
    uv=uvmap(max(.015,min(.985,.5+.43*u)),.5+.46*v);ring.append(self.vtx(pos,uv,wt))
   rr.append(ring)
  for k in range(n):self.face([center,rr[0][k],rr[0][(k+1)%n]])
  for i in range(rings-1):
   for k in range(n):self.face([rr[i][k],rr[i+1][k],rr[i+1][(k+1)%n],rr[i][(k+1)%n]])
  self.face(rr[-1][::-1])
 def boss_jaw(self,rad,rows):
  s=self.s;L=s['L'];rr=[];shape=[(.006,.040,.010,.013,-.030),(.035,.075,.017,.021,-.040),(.085,.110,.024,.027,-.053),(.125,.101,.030,.029,-.060),(.164,.061,.017,.016,-.051),(.195,.024,.012,.012,-.030)]
  def jawpoint(t,a):
   w,h,b,z=interp(shape,t);si=math.sin(a);return xyz(s,t,w*math.cos(a),z+(h if si>=0 else b)*si)
  J='Jaw';self.bind[J]=(xyz(s,.164,0,-.045),xyz(s,.025,0,-.034),'Head')
  for i in range(rows+1):
   t=.006+(.195-.006)*i/rows;ring=[]
   for j in range(rad):
    a=TAU*j/rad;uv=SW['dark']if math.sin(a)>.62 and t<.15 else bodyuv(t,(a+math.pi*.5)%TAU/TAU);ring.append(self.vtx(jawpoint(t,a),uv,{J:1.}))
   rr.append(ring)
  for i in range(rows):
   for j in range(rad):self.face([rr[i][j],rr[i+1][j],rr[i+1][(j+1)%rad],rr[i][(j+1)%rad]])
  for k in [0,rows]:self.face(rr[k][::-1]if k==0 else rr[k])
  # Small rounded ivory intraoral points hint at a predatory animal, no
  # gory geometry or functional in-game weapon. Each attaches to its jaw.
  for side in [-1,1]:
   for k in range(6 if self.lod==0 else 4):
    t=.025+k*.018;w,h,b,z=interp(shape,t);y=side*w*.76;p=xyz(s,t,y,z+h*.75);pts=[p,p+Vector((-.12*L*.05,0,.006*L)),p+Vector((-.005*L,0,.018*L))];self.tube(pts,L*.0034,5 if self.lod==0 else 4,SW['barbel'],True,J)
    p2=surface(s,t,-.65 if side>0 else math.pi+.65,-.0005);self.tube([p2,p2+Vector((-.001*L,0,-.006*L)),p2+Vector((-.004*L,0,-.015*L))],L*.0028,5 if self.lod==0 else 4,SW['barbel'],True,'Head')
 def angler_head(self,segments,rows):
  s=self.s;L=s['L'];rearT=.22;rw,rh,rb=interp(s['profile'],rearT);rimW=.142*L;rimH=.100*L;center=-.011*L;J='Jaw';head='Head';self.bind[J]=(xyz(s,.218,0,-.012),xyz(s,.035,0,-.096),'Head')
  # Explicit giant circular gaping oral rim. Actual upper/lower surfaces are
  # broad rounded shells and a complete dark interior with thickness, not a
  # painted black hole, voxel mouth or floating teeth.
  def rim(a):
   sn=math.sin(a);co=math.cos(a);return Vector((25.1+4.3*abs(sn)**.70+.12*math.sin(a*3),rimW*co*(1.+.018*math.sin(a*2)),center+rimH*sn*(1.+.026*math.sin(a*3))))
  orbitU=.415;orbitA=.70;orbitDU=.112;orbitDA=.145
  def shell(a,u):
   f=rim(a);sn=math.sin(a);co=math.cos(a);back=xyz(s,rearT,rw*co,(rh if sn>=0 else rb)*sn);p=f.lerp(back,u);bulge=math.sin(u*math.pi);p.y+=co*bulge*1.30;p.z+=sn*bulge*(1.00 if sn>=0 else .90);p.x+=.40*bulge*abs(sn);return p
  def shellnormal(a,u):
   e=.001;du=shell(a,u+e)-shell(a,u-e);da=shell(a+e,u)-shell(a-e,u);n=du.cross(da).normalized();out=Vector((.08,math.cos(a),math.sin(a)))
   if n.dot(out)<0:n=-n
   return n
  def outer(a,u):
   p=shell(a,u)
   if 0<a<math.pi:
    for side in (1,-1):
     ac=orbitA if side==1 else math.pi-orbitA;U=(u-orbitU)/orbitDU;A=side*(a-ac)/orbitDA
     # Natural brow crest is actual smooth head tissue, sculpted across
     # orbital roof. A mild angled ridge slopes over the front of the eye.
     brow=.47*math.exp(-((A-(.94+.15*U))/.48)**2-((U+.08)/1.37)**2)
     cheek=.13*math.exp(-((A+.93)/.55)**2-(U/1.18)**2)
     pocket=-.15*math.exp(-(U/.78)**2-(A/.78)**2);p+=shellnormal(a,u)*(brow+cheek+pocket)
   return p
  def skinuv(a,u):
   p=outer(a,u);return bodyuv(max(0.,min(.25,.5-p.x/L)),((a+math.pi*.5)%TAU)/TAU)
  def eyehole(aa,us,outside):
   for side in (1,-1):
    ac=orbitA if side==1 else math.pi-orbitA;u0=us.index(orbitU-orbitDU);u1=us.index(orbitU+orbitDU);a0=aa.index(ac-orbitDA);a1=aa.index(ac+orbitDA)
    # Ordered actual shared shell boundary, not a separate eye object.
    path=[(i,a0)for i in range(u0,u1)]+[(u1,j)for j in range(a0,a1)]+[(i,a1)for i in range(u1,u0,-1)]+[(u0,j)for j in range(a1,a0,-1)];n=len(path);assert n>=12
    theta=[];border=[]
    for i,j in path:
     U=(us[i]-orbitU)/orbitDU;A=(aa[j]-ac)/orbitDA;k=math.atan2(A,U);theta.append(k);border.append(outside[i][j])
    # Stitched skin transition around organic eye aperture.
    prev=border;fs0=len(self.f)
    for r in (.89,.73):
     ring=[]
     for t in theta:
      u=orbitU+orbitDU*r*math.cos(t);a=ac+orbitDA*r*math.sin(t);q=outer(a,u)+shellnormal(a,u)*(.07 if r==.89 else .045);ring.append(self.vtx(q,skinuv(a,u),{'Head':1.}))
     for j in range(n):self.face([prev[j],prev[(j+1)%n],ring[(j+1)%n],ring[j]])
     prev=ring
    self.smooth_faces.update(range(fs0,len(self.f)))
    # Eyes visible from actual front-side shell normal. Hole is physically
    # open and cap shares rim vertices, so no head surface can clip the dome.
    fs0=len(self.f)
    for r in (.50,.27):
     ring=[]
     for t in theta:
      u=orbitU+orbitDU*r*math.cos(t);a=ac+orbitDA*r*math.sin(t);q=outer(a,u)+shellnormal(a,u)*(.07+.32*(1-r*r));ring.append(self.vtx(q,eyeuv(.5+.49*r/.73*math.cos(t),.5+.49*r/.73*math.sin(t)),{'Head':1.}))
     for j in range(n):
      k=(j+1)%n;pr=.73 if r==.5 else .5;uv0=eyeuv(.5+.49*pr/.73*math.cos(theta[j]),.5+.49*pr/.73*math.sin(theta[j]));uv1=eyeuv(.5+.49*pr/.73*math.cos(theta[k]),.5+.49*pr/.73*math.sin(theta[k]));uv2=self.uv[ring[k]];uv3=self.uv[ring[j]];self.face([prev[j],prev[k],ring[k],ring[j]],[uv0,uv1,uv2,uv3])
     prev=ring
    p=outer(ac,orbitU)+shellnormal(ac,orbitU)*.40;center=self.vtx(p,eyeuv(.5,.5),{'Head':1.})
    for j in range(n):self.face([prev[j],prev[(j+1)%n],center],[self.uv[prev[j]],self.uv[prev[(j+1)%n]],eyeuv(.5,.5)])
    self.smooth_faces.update(range(fs0,len(self.f)))
    self.boss_eye_markers.append((tuple(p),tuple(shellnormal(ac,orbitU)),n))
  for lower in (False,True):
   amin=math.pi if lower else 0.;bone=J if lower else head;wt={bone:1.};outside=[];inside=[]
   us=[i/rows for i in range(rows+1)];aa=[amin+math.pi*j/segments for j in range(segments+1)]
   if not lower:
    us=sorted(set(us+[orbitU+orbitDU*k for k in (-1,-.5,0,.5,1)]))
    for ac in (orbitA,math.pi-orbitA):aa.extend(ac+orbitDA*k for k in (-1,-.5,0,.5,1))
    aa=sorted(set(aa))
   Rn=len(us)-1;Sn=len(aa)-1
   for i,u in enumerate(us):
    out=[];inn=[]
    for j,a in enumerate(aa):
     pos=outer(a,u);actualt=.5-pos.x/L;uv=bodyuv(max(0.,min(.25,actualt)),((a+math.pi*.5)%TAU)/TAU);out.append(self.vtx(pos,uv,wt))
     # Taper the internal cavity toward rear hinge and dark cap; leave true
     # unobstructed space for fangs and native jaw movement.
     q=pos.copy();q.x-=.42;q.y*=.91;q.z=center+(q.z-center)*.86;inn.append(self.vtx(q,SW['dark'],wt))
    outside.append(out);inside.append(inn)
   for ring,rev in [(outside,False),(inside,True)]:
    fs0=len(self.f)
    for i in range(Rn):
     for j in range(Sn):
      uc=(us[i]+us[i+1])*.5;ac=(aa[j]+aa[j+1])*.5
      if not lower and not rev and abs(uc-orbitU)<orbitDU and min(abs(ac-orbitA),abs(ac-(math.pi-orbitA)))<orbitDA:continue
      f=[ring[i][j],ring[i+1][j],ring[i+1][j+1],ring[i][j+1]];self.face(f[::-1]if rev else f)
    if not rev:self.smooth_faces.update(range(fs0,len(self.f)))
   if not lower:eyehole(aa,us,outside)
   for k in [0,Rn]:
    for j in range(Sn):self.face([outside[k][j],outside[k][j+1],inside[k][j+1],inside[k][j]],[SW['lip']if k==0 else SW['dark']]*4)
   for k in [0,Sn]:
    for i in range(Rn):self.face([outside[i][k],outside[i+1][k],inside[i+1][k],inside[i][k]],[SW['dark']]*4)
   # One coherently rounded leathery gum ridge, independent Jaw animation.
   lip=[rim(amin+math.pi*j/(segments*2)) for j in range(segments*2+1)];self.tube(lip,.44 if not lower else .52,8 if self.lod==0 else 6,SW['lip'],False,bone)
   # Triangular inward-curving, irregular tapered teeth. Actual natural
   # monster anatomy rather than a real-world weapon. Lower/upper jaw bone.
   def fang(base,axis,length,rad0):
    axis=Vector(axis).normalized();q=axis.cross(Vector((1,0,0)))
    if q.length<.001:q=axis.cross(Vector((0,1,0)))
    q.normalize();o=axis.cross(q).normalized();n=6 if self.lod==0 else 5 if self.lod==1 else 4;rs=[]
    for frac,scale in [(0.,1.),(.40,.76),(.79,.32)]:
     bp=base+axis*(length*frac)+Vector((-.24*frac*frac,0,0));rs.append([self.vtx(bp+rad0*scale*(q*math.cos(TAU*j/n)+o*math.sin(TAU*j/n)),SW['barbel'],wt)for j in range(n)])
    tip=self.vtx(base+axis*length+Vector((-.52,0,0)),SW['barbel'],wt);self.face(rs[0][::-1]);
    for k in range(len(rs)-1):
     for j in range(n):self.face([rs[k][j],rs[k+1][j],rs[k+1][(j+1)%n],rs[k][(j+1)%n]])
    for j in range(n):self.face([rs[-1][j],tip,rs[-1][(j+1)%n]])
   n=19 if self.lod==0 else 15 if self.lod==1 else 12
   for j in range(n):
    a=amin+.13+(math.pi-.26)*(j+.5+.18*math.sin(j*4.3))/n;pos=rim(a);inward=Vector((-.07,-math.cos(a)*.33,1. if lower else -1.));pos+=Vector((-.18,-math.cos(a)*.33,-math.sin(a)*.29));factor=.52+.48*(.5+.5*math.sin(j*2.17+(1.2 if lower else 0.)));ln=(3.75 if lower else 4.40)*factor*(.65+.35*abs(math.sin(a)));fang(pos,inward,ln,.23+.10*math.sin(j*2.3)**2)
   if self.lod<2:
    for j in range(10 if self.lod==0 else 7):
     a=amin+.12+(math.pi-.24)*(j+.5)/(10 if self.lod==0 else 7);pos=rim(a);v=Vector((-.09,-math.cos(a)*.30,1. if lower else -1.));pos+=Vector((-.62,-math.cos(a)*.58,-math.sin(a)*.42));pos.x-=.75;fang(pos,v,1.70+.71*math.sin(j*3.2)**2,.15)
  for side in (1,-1):
   a=0. if side==1 else math.pi;strip=[];fs0=len(self.f)
   for i in range(rows+1):
    u=i/rows;p=outer(a,u);rr=[]
    for j in range(5):
     v=j/4;zoff=(.60+.28*math.sin(math.pi*u))*(1.-2*v);q=p+Vector((-.05,side*(.12+.10*math.sin(math.pi*v)),zoff));t=.5-q.x/L;uv=bodyuv(max(0.,min(.24,t)),((a+math.pi*.5)%TAU)/TAU);rr.append(self.vtx(q,uv,{'Head':1-v,'Jaw':v}))
    strip.append(rr)
   for i in range(rows):
    for j in range(4):self.face([strip[i][j],strip[i+1][j],strip[i+1][j+1],strip[i][j+1]])
   self.smooth_faces.update(range(fs0,len(self.f)))
  # Integrated eye openings above are the actual skull surface.
  # Distinct real flexible angler lure arm and almond-shaped luminous organ.
  # All authored points stay below 10.3 studs above root; no fake native cue.
  lurebase=outer(math.pi/2,.30);control=[tuple(lurebase),tuple(lurebase+Vector((-1.3,0,1.30))),(24.1,0,9.42),(25.1,0,9.67),(27.1,0,9.43),(28.5,0,8.62),(28.80,0,7.86)];path=[Vector(poly(control,j/(16 if self.lod==0 else 10)))for j in range((16 if self.lod==0 else 10)+1)];self.bind['Lure']=(path[0],path[5],'Head');self.tube(path,.27,8 if self.lod==0 else 6,SW['seam'],True,'Lure');c=path[-1]+Vector((.08,0,-.32));rr=[];n=12 if self.lod==0 else 8 if self.lod==1 else 6
  for i in range(1,6):
   a=math.pi*i/6;rr.append([self.vtx(c+Vector((.78*math.sin(a)*math.cos(TAU*j/n),.71*math.sin(a)*math.sin(TAU*j/n),1.02*math.cos(a))),(.918,.979),{'Lure':1.})for j in range(n)])
  top=self.vtx(c+Vector((0,0,1.02)),(.918,.979),{'Lure':1.});bottom=self.vtx(c-Vector((0,0,1.02)),(.918,.979),{'Lure':1.})
  for j in range(n):self.face([top,rr[0][j],rr[0][(j+1)%n]]);self.face([bottom,rr[-1][(j+1)%n],rr[-1][j]])
  for i in range(len(rr)-1):
   for j in range(n):self.face([rr[i][j],rr[i+1][j],rr[i+1][(j+1)%n],rr[i][(j+1)%n]])
 def create(self,name,mat,split=None):
  # Reindex only vertices actually used in each skin leaf; UV/weights and
  # proof remain exact after leaf split. Both leaves share original atlas.
  parts=[(name+'_Body',0,len(self.f))]if split is None else [(name+'_Body',0,split),(name+'_Details',split,len(self.f))];out=[]
  for pname,start,end in parts:
   faces=self.f[start:end];fuv=self.fuv[start:end];ids=sorted(set(v for f in faces for v in f));remap={v:i for i,v in enumerate(ids)};verts=[self.v[v]for v in ids];weights=[self.w[v]for v in ids];localfaces=[tuple(remap[v]for v in f)for f in faces]
   mesh=bpy.data.meshes.new(pname+'_Geometry');mesh.from_pydata(verts,[],localfaces);mesh.update();mesh.validate(verbose=False);assert len(mesh.polygons)==len(faces),(len(mesh.polygons),len(faces));obj=bpy.data.objects.new(pname,mesh);bpy.context.collection.objects.link(obj);obj.data.materials.append(mat)
   layer=mesh.uv_layers.new(name='UV0')
   for i,p in enumerate(mesh.polygons):
    p.use_smooth=(start+i in self.smooth_faces)
    for j,li in enumerate(p.loop_indices):layer.data[li].uv=fuv[i][j]
   bpy.ops.object.select_all(action='DESELECT');bpy.context.view_layer.objects.active=obj;obj.select_set(True);bpy.ops.object.mode_set(mode='EDIT');bpy.ops.mesh.select_all(action='SELECT');bpy.ops.mesh.normals_make_consistent(inside=False);bpy.ops.object.mode_set(mode='OBJECT')
   names=sorted({n for wt in weights for n in wt})
   for n in names:
    vg=obj.vertex_groups.new(name=n)
    for i,wt in enumerate(weights):
     total=sum(v for v in wt.values()if v>1e-6);x=wt.get(n,0)/max(total,1e-8)
     if x>1e-6:vg.add([i],x,'REPLACE')
   mesh.calc_loop_triangles();out.append(obj)
  return out

def smooth_num(v,a,b):
 x=max(0,min(1,(v-a)/(b-a)));return x*x*(3-2*x)
def geom(sp,s,lod,mat):
 rows,rad,nu,nv,eyeN,lineN=LOD[lod]
 if s.get('boss'):rows,rad,nu,nv,eyeN,lineN=[(58,30,18,4,16,14),(36,20,12,3,10,10),(22,14,8,2,8,6)][lod]
 m=ArtMesh(s,lod);m.body(rows,rad,.22 if s.get('angler')else 0.);split=len(m.f)if s.get('boss')else None;L=s['L'];
 if s.get('angler'):m.angler_head(26 if lod==0 else 20 if lod==1 else 14,9 if lod==0 else 6 if lod==1 else 4)
 elif s.get('boss'):m.boss_jaw(max(12,rad//2),max(8,rows//5))
 for name,t0,t1,shape,sign in s['fins']:
  if s.get('spiny') and name=='Dorsal':
   for ct,height,span in [(.215,.275,.120),(.315,.295,.140),(.423,.290,.132),(.532,.262,.117),(.627,.222,.103)]:
    root=interp(s['profile'],ct)[1];tip=ct+span*.81;profile=[(ct-.019,root-.006),(ct+.025,root+.037),(tip-.024,height-.013),(tip,height),(tip+.018,height-.018),(ct+span+.022,interp(s['profile'],min(.80,ct+span+.022))[1]-.006)]
    def base(u,ct=ct,span=span):return surface(s,ct-.019+(span+.041)*u,math.pi/2,-.0048)
    def outline(u,profile=profile):t,z=poly(profile,u);return xyz(s,t,.0014*math.sin(u*math.pi),z)
    m.sheet(base,outline,max(10,nu//2+3),max(2,nv-1),(0,1,0),.00125,'Dorsal','Spine_02')
  else:
   def base(u,t0=t0,t1=t1,sign=sign):return surface(s,t0+(t1-t0)*u,sign*math.pi/2,-.0044)
   def outline(u,shape=shape):t,z=poly(shape,u);return xyz(s,t,.0015*math.sin(u*math.pi),z)
   m.sheet(base,outline,nu+(12 if lod==0 else 7 if lod==1 else 6) if s.get('angler')else nu,nv,(0,1,0),.0012,name,'Spine_02'if name=='Dorsal'else 'Spine_03')
 m.caudal(nu+8+(10 if lod==0 else 7 if lod==1 else 5) if s.get('angler')else nu+8,nv)
 # The paired fins attach behind the operculum and have true separate bones.
 for side in [-1,1]:
  a=-.38 if side>0 else math.pi+.38;p0,ext,fnlen,depth=s['pec'];w,h,b=interp(s['profile'],p0);th=.080 if sp in ('PEBBLEFIN','GLOWGILL')else .050
  pshape=[(p0,w*.79,-.025),(p0+fnlen*.48,w+ext*.77,depth*.62),(p0+fnlen*.75,w+ext,depth),(p0+fnlen,w+ext*.42,depth*.93),(p0+th,w*.80,-.038)]
  if sp=='GLOWGILL':pshape=[(p0,w*.79,-.025),(p0+.07,w+ext*.45,depth*.45),(p0+.13,w+ext*.75,depth*.73),(p0+fnlen,w+ext,depth*1.07),(p0+.18,w+ext*.35,depth*.90),(p0+th,w*.80,-.038)]
  if sp=='MIREMAW':pshape=[(p0,w*.90,-.025),(p0+.045,w+ext*.85,-.061),(p0+.12,w+ext,-.087),(p0+fnlen,w+ext*.82,depth),(p0+.12,w*.90,depth*.82),(p0+th,w*.85,-.04)]
  if sp=='ANCHORJAW':pshape=[(p0,w*.80,-.025),(p0+.075,w+ext*.82,-.067),(p0+.15,w+ext,-.125),(p0+fnlen,w+ext*.68,depth),(p0+.12,w+ext*.12,depth*.90),(p0+th,w*.80,-.042)]
  def pb(u):return surface(s,p0+th*u,a,-.004)
  def po(u):t,y,z=poly(pshape,u);return xyz(s,t,side*y,z)
  name='Pectoral_R'if side>0 else 'Pectoral_L';m.sheet(pb,po,max(7,nu-3),nv,(0,0,1),.0011,name,'Spine_01')
  pt,ext0,ln=s['pelv'];w,h,b=interp(s['profile'],pt);a0=-1.07 if side>0 else math.pi+1.07
  pshape0=[(pt,w*.4,-b*.87),(pt+ln*.42,w+ext0*.5,-b-.039),(pt+ln*.86,w*.7+ext0*.4,-b-.044),(pt+.04,w*.43,-b*.83)]
  def vb(u):return surface(s,pt+.045*u,a0,-.002)
  def vo(u):t,y,z=poly(pshape0,u);return xyz(s,t,side*y,z)
  nm='Pelvic_R'if side>0 else 'Pelvic_L'
  if s.get('angel'):
   a0=-1.05 if side>0 else math.pi+1.05;p=surface(s,.205,a0,-.001);tip=xyz(s,.468,side*.062,-.645);path=[p,p.lerp(tip,.24)+Vector((.008*L,side*.010*L,-.005*L)),p.lerp(tip,.53)+Vector((.006*L,side*.017*L,-.013*L)),p.lerp(tip,.78)+Vector((-.010*L,side*.005*L,-.012*L)),tip];m.bind[nm]=(p,path[2],'Spine_01');m.tube(path,L*.006,6 if lod<2 else 4,finuv(.48,.71),True,nm)
  else:m.sheet(vb,vo,max(5,nu//2),max(2,nv-1),(0,0,1),.0010,nm,'Spine_02')
 # True gill groove in body loft and atlas; fine lip crease on each side.
 et,ez,er=s['eye']
 for side in ([] if s.get('angler')else [-1,1]):
  # Ordinary eye is already stitched directly into body aperture above; no separate geometry/brow.
  if lod<2 and sp!='PEBBLEFIN':
   pts=[]
   for i in range(lineN):
    q=i/(lineN-1);a=.93-q*1.88;t=s['gill']-.023+.051*math.sin(q*math.pi)**1.25-.006*math.cos(q*math.pi);pts.append(surface(s,t,a if side>0 else math.pi-a,.0004))
   m.tube(pts,L*(.00067 if sp!='MIREMAW'else .0005),4,SW['seam'])
  m0,m1,zoff=s['mouth'];pts=[]
  for ii in range(max(6,lineN)):
   q=ii/(max(6,lineN)-1);t=m0+(m1-m0)*q;b=interp(s['profile'],t)[2];arc=-math.asin(min(.80,abs(zoff)*(.52+.48*q)/max(.005,b)));pts.append(surface(s,t,arc if side>0 else math.pi-arc,.0012))
  if sp=='ANCHORJAW':
   # Real curved opening wraps onto underside near the corner, tapered from
   # robust center to fine cheek. Rounded tissue below follows body.
   lips=[]
   for ii in range(max(8,lineN)):
    q=ii/(max(8,lineN)-1);tt=.008+.177*q;ww,hh,bb=interp(s['profile'],tt);arc=-.32-.36*math.sin(math.pi*q*.92);pos=surface(s,tt,arc if side>0 else math.pi-arc,.0013);lips.append(pos)
   m.tube(lips,L*.0027,7 if lod==0 else 5,SW['seam'],True)
   if lod<2:m.tube([p+Vector((0,0,-.0065*L))for p in lips],L*.0056,8 if lod==0 else 5,SW['lip'],True)
  else:m.tube(pts,L*(.0019 if sp=='MIREMAW'else .00125),5 if lod==0 else 4,SW['seam'])
  if lod<2 and sp!='ANCHORJAW':
   m.tube([p+Vector((0,0,-.0028*L)) for p in pts[:max(4,len(pts)//2)]],L*(.007 if sp=='ANCHORJAW'else .00165 if sp=='MIREMAW'else .0010),5 if lod==0 else 4,SW['lip'])
 # Organic scutes are layered around the head and spine, weight-mapped to
 # actual underlying surface; low LOD preserves silhouettes with fewer rings.
 if s.get('armor'):
  npl=12 if lod==0 else 9 if lod==1 else 7;rpl=3 if lod==0 else 2
  if s.get('boss'):
   # Brief natural serrated armor ridge; not copied from previous red/black
   # reference. Exact two bright weak-plate centers are authoritative existing.
   for t in [.25,.388,.478,.56,.73,.805]:m.scute(t,math.pi/2,.035,.42,.007,npl,rpl)
   for index,(x,z)in enumerate([(11.3672727273,8.13),(-9.2509090909,5.6130629371)],1):
    t=.5-x/L;height=z/L-interp(s['profile'],t)[1];m.scute(t,math.pi/2,.038 if index==1 else .041,.46,height,npl,rpl,True,'PlateAnchor_%02d'%index)
   for side in [-1,1]:
    for idx,(t,a,rt) in enumerate([(.365,.55,.034),(.447,.53,.038),(.526,.51,.038),(.592,.48,.035),(.716,.55,.028),(.79,.54,.024)]):
     aa=a if side>0 else math.pi-a;m.scute(t,aa,rt,.32,.0068 if idx<3 else .0052,npl,rpl)
     p=surface(s,t,aa,.0018);ext=(1.10 if idx<3 else .82);pts=[p,p+Vector((-.48,side*ext*.55,.46)),p+Vector((-1.52,side*ext,.73))];m.tube(pts,.36 if idx<3 else .27,6 if lod<2 else 4,plateuv(.33,.54),True)
   for i,t in enumerate([.355,.43,.51,.59,.72,.79]):
    p=surface(s,t,math.pi/2,.001);h=min(1.55+(.33*math.sin(i*2.2)),9.92-p.z);points=[p,p+Vector((-.51,0,h*.58)),p+Vector((-1.72,0,h))];m.tube(points,.42 if i<3 else .28,7 if lod==0 else 5,plateuv(.34,.57),True)
  else:
   for i,t in enumerate([.17,.25,.34,.43,.52,.62]):m.scute(t,math.pi/2,.058,.48,.011 if i<3 else .008,npl,rpl)
   for side in [-1,1]:
    for i,(t,a)in enumerate([(.21,.72),(.29,.67),(.36,.61),(.45,.62),(.54,.59),(.24,-.19),(.34,-.14),(.45,-.14)]):m.scute(t,a if side>0 else math.pi-a,.048,.36,.0058 if i<4 else .004,npl,rpl)
  for side in [-1,1]:
   for i in range(0 if s.get('angler')else 2 if s.get('boss')else 1):
    t=.025+i*.052;pa=-.63 if side>0 else math.pi+.63;p=surface(s,t,pa,.001);ext=.08 if s.get('boss')else .078;length=.155 if s.get('boss')else .09;pts=[p,p+xyz(s,.5+length*.16,side*ext*.36,-.014),p+xyz(s,.5+length*.52,side*ext*.64,-.040),p+xyz(s,.5+length*.80,side*ext*.72,-.057),p+xyz(s,.5+length*.90,side*ext*.61,-.063)]
    if not s.get('boss'):
     pts=[p,p+xyz(s,.495,side*.040,-.035),p+xyz(s,.509,side*.059,-.075),p+xyz(s,.542,side*.063,-.119),p+xyz(s,.569,side*.055,-.142)]
    nm=f'Barbel_{"R" if side>0 else "L"}_{i+1:02d}';m.bind[nm]=(p,pts[2],'Head');m.tube(pts,L*(.0042 if s.get('boss')else .0085),6 if lod==0 else 4,SW['barbel'],True,nm)
 if s.get('spiny'):
  # Distinct small swept body spines anchored in realistic scale bases.
  for side in [-1,1]:
   for t,a,ext in [(.30,.35,.026),(.40,.17,.041),(.53,.29,.037),(.63,.42,.024)]:
    aa=a if side>0 else math.pi-a;p=surface(s,t,aa,.0008);pts=[p,p+Vector((-.014*L,side*ext*.50*L,.014*L)),p+Vector((-.041*L,side*ext*L,.025*L))];m.tube(pts,L*.009,6 if lod==0 else 4,plateuv(.5,.5),True)
 # Creature source metadata. Engine authority remains canonical and invisible.
 if s.get('boss'):
  width=max(abs(v[1])for v in m.v);f=min(1.,10.24/max(10.24,width));m.v=[(x,y*f,z)for x,y,z in m.v];m.bind={n:(Vector((a.x,a.y*f,a.z)),Vector((b.x,b.y*f,b.z)),parent)for n,(a,b,parent)in m.bind.items()};m.boss_eye_markers=[((p[0],p[1]*f,p[2]),tuple(Vector((n[0],n[1]/f,n[2])).normalized()),count)for p,n,count in m.boss_eye_markers]
 name=s['key']+('' if lod==0 else '_LOD'+str(lod));obj=m.create(name,mat,split=split);return obj,m

def rig(sp,s,obj,m):
 L=s['L'];arm=bpy.data.armatures.new(s['key']+'_Skeleton');o=bpy.data.objects.new(s['key']+'_Rig',arm);bpy.context.collection.objects.link(o);o.show_in_front=True
 bpy.ops.object.select_all(action='DESELECT');o.select_set(True);bpy.context.view_layer.objects.active=o;bpy.ops.object.mode_set(mode='EDIT')
 nodes=[('Head',.015,.20),('Spine_01',.20,.32),('Spine_02',.32,.48),('Spine_03',.48,.62),('Spine_04',.62,.75),('Tail_01',.75,.85),('Tail_02',.85,.94),('Tail_03',.94,.995)]
 if s.get('boss'):nodes=[('Head',.015,.18),('Spine_01',.18,.66),('Spine_02',.66,.735),('Spine_03',.735,.805),('Spine_04',.805,.865),('Tail_01',.865,.925),('Tail_02',.925,.970),('Tail_03',.970,.997)]
 parent=None
 for n,a,b in nodes:
  eb=arm.edit_bones.new(n);eb.head=xyz(s,a,0,0);eb.tail=xyz(s,b,0,0);eb.roll=0
  if parent:eb.parent=parent;eb.use_connect=True
  parent=eb
 for n,(a,b,parent)in m.bind.items():
  eb=arm.edit_bones.new(n);eb.head=a;eb.tail=b if (b-a).length>L*.008 else a+Vector((-L*.026,0,0));eb.roll=0;eb.parent=arm.edit_bones[parent or'Head']
 bpy.ops.object.mode_set(mode='OBJECT');
 for leaf in obj:leaf.parent=o;modifier=leaf.modifiers.new('Live weighted fish skin','ARMATURE');modifier.object=o;modifier.use_vertex_groups=True
 o.animation_data_create();actions=[];scene=bpy.context.scene;scene.render.fps=30
 def animate(kind,ampmult,hzmult,static=False):
  act=bpy.data.actions.new(s['key']+'_'+kind);o.animation_data.action=act;dur=max(8,round(s['period']/hzmult*30));frames=sorted(set(list(range(1,dur+2,1 if dur<20 else 2))+[1,dur+1]));act.use_fake_user=True
  for fr in frames:
   phase=(fr-1)/dur*TAU
   for pb in o.pose.bones:
    n=pb.name;axis=Vector((0,0,1));ang=0
    if n.startswith('Spine_')and n!='Spine_01':
     ix=int(n.split('_')[-1])-2;ang=math.radians(s['wave'][min(ix,len(s['wave'])-1)])*math.sin(phase-.7*ix)*ampmult
    elif n.startswith('Tail_'):
     ix=int(n.split('_')[-1]);ang=math.radians(s['wave'][min(2+ix,len(s['wave'])-1)])*math.sin(phase-1.5-ix*.74)*ampmult
    elif n.startswith(('Pectoral_','Pelvic_'))or n in ('Dorsal','Anal'):
     side=-1 if n.endswith('_L')or n=='Anal'else 1;axis=Vector((1,0,0));ang=side*math.radians(s['finamp'])*(.18+.82*math.sin(phase*1.5+side*.34))*ampmult
     # integer frequency for exact loop endpoints; no membrane pop.
     ang=side*math.radians(s['finamp'])*(.18+.82*math.sin(phase*2+side*.34))*ampmult
    elif n=='Jaw':
     axis=Vector((0,1,0));ang=math.radians((1.8 if kind=='Cruise'else 6.0 if kind in ('Tell','Active','Restraint')else 1.0)*(0.35+0.65*(.5+.5*math.sin(phase))))
    elif n=='Lure':
     axis=Vector((0,0,1));ang=math.radians(2.5)*math.sin(phase+.4)*ampmult
    elif n.startswith('Barbel_'):
     axis=Vector((0,1,0));ang=math.radians(5)*math.sin(phase+len(n))*.6*ampmult
    if kind=='Tell'and sp=='BRISTLEBACK'and n=='Dorsal':ang+=math.radians(12)
    if kind=='Tell'and sp=='DARTFIN'and n.startswith('Tail_'):ang+=math.radians(8)
    ax=pb.bone.matrix_local.to_3x3().inverted_safe()@axis;pb.rotation_mode='QUATERNION';pb.rotation_quaternion=Quaternion(ax.normalized(),max(-.65,min(.65,ang)));pb.keyframe_insert(data_path='rotation_quaternion',frame=fr,group=n)
  # glTF exporter accepts linearly sampled actions. No runtime uploaded animation IDs.
  for fc in act.fcurves:
   for kp in fc.keyframe_points:kp.interpolation='LINEAR'
  actions.append((act,dur));return act,dur
 for kind,a,hz in [('Cruise',.75,1.),('Tell',.60,.60),('Active',1.15,1.15),('Escape',1.24,1.25),('Recovery',.40,.72),('Stunned',.10,.60),('Restraint',.95,.82)]:animate(kind,a,hz)
 o.animation_data.action=actions[0][0];scene.frame_start=1;scene.frame_end=actions[0][1]+1;scene.frame_set(1)
 for leaf in obj:leaf['AssetKey']=s['key'];leaf['AuthorAxis']='Blender +X head, +Z up; GLB +X head, +Y up; centered canonical studs';leaf['SourceProvenance']='Original procedural V12 fish; own previous Blender source methods reused with new morphology/material/rig'
 o['LogicalAnimations']='Cruise,Tell,Active,Escape,Recovery,Stunned,Restraint (procedural runtime consumes measured Bone names/rest axes)'
 return o,actions

def select_export(obj,arm,path):
 bpy.ops.object.select_all(action='DESELECT');
 for leaf in obj:leaf.select_set(True)
 arm.select_set(True);bpy.context.view_layer.objects.active=arm
 # ACTIONS mode exports all compatible authored actions. Keep rest geometry.
 bpy.ops.export_scene.gltf(filepath=str(path),export_format='GLB',use_selection=True,export_animations=True,export_animation_mode='ACTIONS',export_skins=True,export_yup=True,export_apply=False,export_frame_range=False,export_force_sampling=True,export_image_format='AUTO')
def parse_glb(path):
 b=path.read_bytes();g=json.loads(b[20:20+struct.unpack_from('<I',b,12)[0]]);acc=g['accessors'];p=[p for m in g['meshes']for p in m['primitives']];tri=sum(acc[x['indices']]['count']//3 if 'indices'in x else acc[x['attributes']['POSITION']]['count']//3 for x in p);return {'triangles':tri,'meshPrimitives':len(p),'meshes':len(g['meshes']),'skins':len(g.get('skins',[])),'bones':len(g['skins'][0]['joints']),'images':len(g.get('images',[])),'animations':[a.get('name','')for a in g.get('animations',[])],'bytes':len(b),'sha256':hashlib.sha256(b).hexdigest()}
def render(s,sp,out,arm,actions,view='Beauty',frame=1):
 scene=bpy.context.scene;L=s['L'];scene.render.engine='CYCLES';scene.cycles.samples=32 if not s.get('boss')else 48;scene.cycles.use_denoising=False;scene.render.resolution_x=1320;scene.render.resolution_y=900;scene.render.resolution_percentage=100;scene.render.image_settings.file_format='PNG';scene.render.film_transparent=False
 scene.world=scene.world or bpy.data.worlds.new('UnderwaterStudio');scene.world.use_nodes=True;scene.world.node_tree.nodes['Background'].inputs[0].default_value=(.028,.075,.11,1);scene.world.node_tree.nodes['Background'].inputs[1].default_value=.40;scene.view_settings.view_transform='AgX';scene.view_settings.look='AgX - Medium High Contrast';scene.view_settings.exposure=.05
 # Right-facing, slight dorsal/head perspective, real mesh and actual atlas.
 camd=bpy.data.cameras.new('BeautyCamera_'+view);cam=bpy.data.objects.new('BeautyCamera_'+view,camd);scene.collection.objects.link(cam)
 coords={'Beauty':((2.45,-2.52,.08) if s.get('boss')else (.76,-2.6,.54)),'Side':(0,-2.9,.06),'Front':(2.7,-.20,.05),'Back':(-2.7,-.30,.18),'RearQuarter':(-1.8,-2.65,.40),'EyeClose':(.54,-1.6,.14),'Top':(.14,-.75,2.9)};target=Vector((.395*L,0,.06*L)) if view=='EyeClose'else Vector((0,0,0));loc=target+Vector(coords[view])*L;cam.location=loc;cam.rotation_euler=(target-loc).to_track_quat('-Z','Y').to_euler();camd.type='ORTHO';camd.ortho_scale=L*((2.10 if view in ['Beauty','Side'] else 1.82) if s.get('angel') else (1.20 if view in ['Beauty','Side','Top','RearQuarter']else .52 if s.get('boss')and view=='Front'else .37 if s.get('boss')and view=='EyeClose'else .94));scene.camera=cam
 lights=[]
 def light(name,loc,clr,power,sz):
  data=bpy.data.lights.new(name+view,'AREA');data.color=clr;data.energy=power*L*L;data.shape='DISK';data.size=sz*L;o=bpy.data.objects.new(name+view,data);scene.collection.objects.link(o);p=Vector(loc)*L;o.location=p;o.rotation_euler=(-p).to_track_quat('-Z','Y').to_euler();lights.append(o)
 light('Key',(0.65,-1.55,1.48),(1.,.90,.74),42 if s.get('boss')else 34,.95);light('CoolRim',(-.45,1.15,.95),(.54,.88,1.),55,.72);light('WarmFill',(.9,-1.15,-.42),(1.,.84,.67),11,1.2);light('EyeGloss',(1.35,-1.1,.34),(.99,.99,1.),13,.32)
 if s.get('boss'):
  light('WarmLurePreview',(0.53,-.10,.16),(1.,.52,.10),3.5,.12)
  if view=='RearQuarter':light('PosteriorKey',(-1.0,-1.12,.98),(.72,.90,1.),32,.78)
 if s.get('boss')and view=='Front':arm.animation_data.action=next(a for a,_ in actions if 'Active'in a.name);frame=round(arm.animation_data.action.frame_range[1]*.25)
 scene.frame_set(frame);scene.render.filepath=str(out);bpy.ops.render.render(write_still=True)
 # Lights/cameras are preview-only; do not export or multiply in model.
 for o in [cam]+lights:bpy.data.objects.remove(o,do_unlink=True)

def main():
 a=argparse.ArgumentParser();a.add_argument('--species',default='PEBBLEFIN');a.add_argument('--lod',type=int,default=-1);a.add_argument('--no-render',action='store_true');a.add_argument('--views',default='Beauty');args=a.parse_args(sys.argv[sys.argv.index('--')+1:] if '--'in sys.argv else [])
 for sp in args.species.split(','):
  sp=sp.upper();s=SPEC[sp];o=ROOT/'models'/s['key'];o.mkdir(parents=True,exist_ok=True);res=[]
  for lod in ([0,1,2]if args.lod<0 else [args.lod]):
   bpy.ops.wm.read_factory_settings(use_empty=True);atlas=o/'textures';imgs,files=maps(s,sp,atlas,512 if not s.get('boss')else 1024);mat=mat_for(s,imgs);obj,m=geom(sp,s,lod,mat);arm,actions=rig(sp,s,obj,m);name=s['key']+('' if lod==0 else '_LOD'+str(lod));path=o/(name+'.glb');select_export(obj,arm,path);stats=parse_glb(path);coords=np.array([v.co[:]for leaf in obj for v in leaf.data.vertices]);stats.update({'variant':name,'restBounds':{'min':coords.min(axis=0).tolist(),'max':coords.max(axis=0).tolist(),'dimensions':(coords.max(axis=0)-coords.min(axis=0)).tolist()},'periods':{act.name:dur/30 for act,dur in actions},'sourceMethod':s['source'],'integratedEyeApertures':[{'surfacePoint':p,'outwardNormal':n,'sharedBoundaryVertexCount':count}for p,n,count in m.boss_eye_markers]});res.append(stats);(o/(name+'_stats.json')).write_text(json.dumps(stats,indent=2));print('V12_MODEL',sp,lod,stats,flush=True)
   if lod==0:
    # Scene is saved before any preview cameras/lights. Editable original source.
    bpy.ops.wm.save_as_mainfile(filepath=str(o/(name+'.blend')))
    if not args.no_render:
     for view in args.views.split(','):render(s,sp,o/(name+'_'+view+'.png'),arm,actions,view,1)
  (o/(s['key']+'_manifest.json')).write_text(json.dumps({'species':sp,'axis':'Blender +X nose,+Z up; GLB +X nose,+Y up','canonicalLength':s['L'],'canonicalRadius':s['R'],'originalReference':s['source'],'variants':res,'note':'Local source only; actual Blender reimport/skin/animation test and Studio validation pending.'},indent=2))
if __name__=='__main__':main()
