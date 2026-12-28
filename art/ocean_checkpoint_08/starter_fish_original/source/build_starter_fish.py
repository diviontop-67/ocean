"""Original new freshwater starter fish, isolated art candidates only.
New anatomy profiles, separate fin/tail contours and hand-designed procedural
solid-pigment atlases. Reuse our own canonical integrated-eye and rig methods
without changing the approved old species or game authority."""
from pathlib import Path
import sys,math,json,argparse,hashlib
import numpy as np
import bpy
from mathutils import Vector
sys.path.insert(0,str(Path(__file__).resolve().parent))
import shared_authoring_primitives as Q
ROOT=Path(__file__).resolve().parents[1]
TAU=math.tau
# Each station is independently authored nose->tail x, half width, upper
# and lower local body silhouette, all fractions of artist total length.
def P(a):return [tuple(x)for x in a]
def F(name,t0,t1,pts,side):return (name,t0,t1,P(pts),side)
def spec(key,label,taxon,L,R,hz,profile,head,eye,gill,mouth,colors,fin,finend,iris,tail,fins,pec,pelv,wave,fa,ref,**kw):
 return dict(key='Fish_'+key+'_A',label=label,taxon=taxon,L=L,R=R,period=1/hz,profile=P(profile),head=head,eye=eye,gill=gill,mouth=mouth,colors=colors,fin=fin,finEnd=finend,iris=iris,tail=P(tail),fins=fins,pec=pec,pelv=pelv,wave=wave,finamp=fa,source=ref,scales=(1,1),scalePower=0.0,**kw)
SPEC={
'NEON_TETRA':spec('NeonTetra','Neon Tetra','Paracheirodon innesi',2.55,.55,2.4,
 [(0,.009,.010,.014),(.025,.027,.031,.027),(.08,.045,.058,.047),(.145,.058,.081,.065),(.23,.065,.111,.086),(.34,.066,.128,.100),(.43,.059,.113,.093),(.55,.047,.084,.068),(.67,.031,.051,.045),(.76,.018,.028,.028),(.825,.012,.016,.017)],.23,(.145,.032,.032),.245,(.008,.087,-.014),
 ((.102,.21,.28),(.42,.60,.64),(.75,.83,.77)),(.45,.66,.69),(.64,.76,.62),(.10,.54,.69),
 [(.825,.017),(.865,.055),(.94,.112),(1,.143),(.988,.115),(.957,.055),(.915,0),(.96,-.055),(1,-.143),(.95,-.118),(.865,-.055),(.825,-.017)],
 [F('Dorsal',.31,.55,[(.31,.122),(.362,.198),(.405,.164),(.47,.118),(.55,.083)],1),F('Anal',.49,.77,[(.49,-.084),(.55,-.143),(.61,-.116),(.69,-.075),(.77,-.029)],-1),F('Adipose',.68,.765,[(.68,.047),(.704,.079),(.742,.065),(.765,.027)],1)],(.24,.048,.133,-.082),(.445,.026,.076),(4,7,10,16,23),8,
 'FishBase Paracheirodon innesi, exact neon stripe, red posterior lower half, narrow fork and adipose https://www.fishbase.se/summary/10691'),
'FANCY_GUPPY':spec('FancyGuppy','Guppy','Poecilia reticulata ornamental form',2.85,1.1,1.95,
 [(0,.008,.008,.014),(.025,.026,.030,.036),(.075,.043,.054,.062),(.14,.058,.072,.091),(.22,.068,.085,.113),(.32,.065,.096,.116),(.43,.055,.085,.096),(.54,.037,.053,.060),(.62,.020,.035,.035),(.68,.013,.025,.022)],.21,(.121,.030,.033),.23,(.004,.080,-.016),
 ((.17,.095,.25),(.54,.44,.62),(.88,.76,.63)),(.45,.12,.48),(1.,.64,.16),(.45,.25,.08),
 [(.68,.022),(.735,.085),(.84,.210),(.93,.300),(.973,.325),(.995,.301),(1,.225),(.999,.10),(1,0),(1,-.11),(.994,-.22),(.978,-.304),(.948,-.322),(.855,-.246),(.745,-.091),(.68,-.021)],
 [F('Dorsal',.30,.575,[(.30,.090),(.39,.17),(.47,.221),(.56,.19),(.575,.044)],1),F('Anal',.425,.62,[(.425,-.105),(.47,-.15),(.55,-.115),(.62,-.038)],-1)],(.22,.047,.115,-.075),(.365,.035,.075),(3,5,9,13,20),14,
 'FishBase Poecilia reticulata ornamental male small body with huge colored fan tail https://www.fishbase.se/Summary/Poecilia-reticulata'),
'ZEBRA_DANIO':spec('ZebraDanio','Zebra Danio','Danio rerio',3.10,.62,3.05,
 [(0,.006,.009,.012),(.025,.023,.029,.029),(.08,.038,.045,.044),(.14,.048,.062,.057),(.23,.057,.086,.077),(.34,.061,.102,.088),(.44,.058,.099,.085),(.55,.047,.081,.069),(.66,.032,.052,.047),(.76,.020,.031,.028),(.83,.012,.017,.017)],.20,(.123,.026,.029),.22,(.006,.080,-.012),
 ((.25,.20,.13),(.82,.76,.51),(.95,.90,.70)),(.60,.57,.35),(.24,.25,.28),(.43,.30,.10),
 [(.83,.017),(.88,.058),(.95,.131),(1,.15),(.974,.102),(.925,0),(.975,-.094),(1,-.145),(.95,-.125),(.88,-.055),(.83,-.017)],
 [F('Dorsal',.40,.67,[(.40,.099),(.438,.177),(.49,.174),(.56,.129),(.67,.041)],1),F('Anal',.45,.78,[(.45,-.082),(.51,-.137),(.57,-.151),(.65,-.103),(.78,-.029)],-1)],(.225,.055,.17,-.095),(.40,.026,.088),(3,5,8,14,24),7,
 'FishBase Danio rerio compressed fusiform body and five horizontal stripes https://www.fishbase.se/Summary/Danio-rerio'),
'SUNSET_PLATY':spec('SunsetPlaty','Platy','Xiphophorus maculatus ornamental form',2.95,.85,1.8,
 [(0,.010,.013,.020),(.03,.034,.042,.047),(.085,.056,.070,.076),(.15,.074,.107,.121),(.23,.093,.145,.165),(.33,.101,.163,.182),(.44,.092,.150,.166),(.55,.074,.112,.120),(.65,.048,.071,.078),(.75,.024,.040,.041),(.79,.019,.030,.033)],.24,(.145,.040,.035),.257,(.006,.09,-.022),
 ((.68,.12,.028),(.97,.42,.065),(1.,.79,.31)),(.65,.18,.035),(.22,.085,.055),(.58,.34,.12),
 [(.79,.033),(.84,.090),(.925,.158),(.973,.193),(1,.172),(1,.081),(1,0),(1,-.085),(.99,-.174),(.956,-.191),(.90,-.145),(.83,-.077),(.79,-.031)],
 [F('Dorsal',.29,.68,[(.29,.158),(.36,.243),(.43,.256),(.52,.217),(.60,.137),(.68,.056)],1),F('Anal',.50,.71,[(.50,-.144),(.56,-.203),(.64,-.163),(.71,-.052)],-1)],(.255,.046,.135,-.106),(.44,.038,.083),(3,5,8,12,18),12,
 'FishBase Xiphophorus maculatus compact deep body no sword, diverse bred colors https://www.fishbase.se/summary/Xiphophorus-maculatus'),
'SAILFIN_MOLLY':spec('SailfinMolly','Molly','Poecilia latipinna',3.45,1.35,1.6,
 [(0,.012,.021,.012),(.025,.030,.041,.029),(.08,.044,.051,.045),(.145,.058,.068,.068),(.23,.071,.087,.090),(.35,.079,.115,.103),(.46,.079,.122,.107),(.58,.065,.096,.091),(.68,.045,.066,.069),(.77,.023,.037,.042),(.82,.016,.027,.031)],.22,(.121,.031,.029),.245,(.005,.074,-.014),
 ((.08,.17,.19),(.19,.34,.33),(.67,.75,.61)),(.18,.40,.36),(.85,.68,.29),(.67,.41,.10),
 [(.82,.029),(.87,.073),(.95,.148),(.99,.171),(1,.15),(1,.052),(1,-.055),(1,-.148),(.977,-.177),(.923,-.130),(.86,-.065),(.82,-.028)],
 [F('Dorsal',.265,.745,[(.265,.091),(.30,.315),(.365,.365),(.44,.356),(.52,.347),(.60,.318),(.66,.286),(.71,.188),(.745,.044)],1),F('Anal',.51,.75,[(.51,-.10),(.56,-.15),(.63,-.142),(.71,-.08),(.75,-.043)],-1)],(.25,.057,.148,-.095),(.43,.039,.083),(3,5,8,11,16),9,
 'Florida Museum Poecilia latipinna small oblong body, massive male sail dorsal, truncate tail https://www.floridamuseum.ufl.edu/discover-fish/species-profiles/sailfin-molly/'),
'TIGER_BARB':spec('TigerBarb','Tiger Barb','Puntigrus tetrazona',3.20,.95,2.05,
 [(0,.009,.013,.015),(.024,.034,.042,.041),(.082,.056,.074,.066),(.15,.073,.120,.105),(.23,.090,.171,.142),(.32,.096,.191,.173),(.42,.089,.182,.168),(.53,.072,.142,.133),(.64,.046,.095,.083),(.73,.025,.047,.042),(.815,.015,.027,.026)],.23,(.135,.043,.032),.257,(.007,.084,-.016),
 ((.70,.40,.085),(.89,.65,.23),(.95,.86,.58)),(.78,.13,.045),(.24,.065,.035),(.57,.26,.045),
 [(.815,.026),(.866,.083),(.948,.145),(1,.176),(.986,.119),(.934,.054),(.914,0),(.946,-.068),(1,-.174),(.946,-.144),(.866,-.083),(.815,-.026)],
 [F('Dorsal',.27,.64,[(.27,.178),(.322,.275),(.373,.278),(.42,.221),(.52,.163),(.64,.088)],1),F('Anal',.54,.76,[(.54,-.131),(.59,-.204),(.65,-.169),(.72,-.091),(.76,-.041)],-1)],(.248,.065,.139,-.118),(.45,.034,.083),(5,7,10,14,19),11,
 'FishBase Puntigrus tetrazona distinctive barred tiger pattern and compressed cyprinid shape https://www.fishbase.se/summary/Puntigrus-tetrazona'),
'BRONZE_CORYDORAS':spec('BronzeCorydoras','Corydoras','Osteogaster aenea (formerly Corydoras aeneus)',3.25,.98,1.45,
 [(0,.019,.016,.036),(.028,.051,.044,.066),(.075,.095,.070,.090),(.145,.125,.108,.093),(.23,.132,.145,.098),(.33,.126,.161,.105),(.43,.117,.153,.097),(.55,.094,.120,.083),(.65,.064,.082,.059),(.75,.033,.048,.039),(.83,.020,.032,.027)],.25,(.15,.043,.031),.26,(.002,.095,-.04),
 ((.32,.28,.18),(.28,.43,.36),(.83,.69,.46)),(.70,.52,.28),(.38,.29,.20),(.44,.29,.13),
 [(.83,.03),(.88,.074),(.952,.129),(1,.145),(.978,.098),(.935,0),(.981,-.098),(1,-.14),(.951,-.121),(.88,-.065),(.83,-.027)],
 [F('Dorsal',.27,.58,[(.27,.150),(.315,.258),(.38,.305),(.43,.222),(.49,.17),(.58,.109)],1),F('Anal',.60,.78,[(.60,-.072),(.657,-.12),(.72,-.099),(.78,-.032)],-1),F('Adipose',.66,.78,[(.66,.077),(.71,.119),(.758,.093),(.78,.040)],1)],(.24,.12,.19,-.13),(.43,.071,.16),(3,5,8,12,16),9,
 'FishBase Osteogaster aenea, bronze cory rounded snout, bottom body with barbels, pale abdomen, blue-grey back https://www.fishbase.se/summary/Corydoras-aeneus',barbel=True),
'HONEY_GOURAMI':spec('HoneyGourami','Honey Gourami','Trichogaster chuna',2.90,.92,1.5,
 [(0,.009,.010,.014),(.028,.029,.035,.037),(.075,.045,.066,.077),(.145,.060,.109,.133),(.22,.072,.154,.181),(.32,.077,.178,.197),(.42,.071,.171,.179),(.54,.057,.130,.143),(.65,.038,.084,.098),(.75,.022,.044,.053),(.82,.015,.029,.029)],.22,(.136,.040,.029),.251,(.006,.078,-.021),
 ((.78,.42,.039),(.98,.64,.13),(.96,.79,.37)),(.95,.64,.085),(.98,.36,.08),(.64,.36,.10),
 [(.82,.029),(.864,.074),(.927,.136),(.978,.164),(1,.14),(1,.068),(1,-.01),(1,-.077),(.981,-.153),(.922,-.131),(.855,-.065),(.82,-.029)],
 [F('Dorsal',.22,.76,[(.22,.154),(.29,.236),(.36,.257),(.46,.241),(.56,.208),(.65,.143),(.76,.048)],1),F('Anal',.27,.78,[(.27,-.186),(.34,-.254),(.43,-.268),(.53,-.245),(.64,-.176),(.72,-.101),(.78,-.041)],-1)],(.248,.048,.145,-.104),(.225,.020,.08),(2,4,7,11,17),12,
 'FishBase Trichogaster chuna freshwater gourami, long slender pelvic ray feelers; male honey-gold body and dark throat https://www.fishbase.se/summary/11201',pelvicFilament=True),
'CROWNFAN_BETTA':spec('CrownfanBetta','Betta','Betta splendens ornamental form',3.45,1.48,1.25,
 [(0,.010,.012,.015),(.025,.030,.032,.037),(.075,.047,.057,.062),(.14,.061,.080,.088),(.23,.069,.107,.109),(.34,.068,.119,.122),(.45,.057,.102,.109),(.55,.043,.076,.079),(.62,.024,.050,.052),(.70,.017,.035,.036)],.22,(.124,.038,.030),.245,(.005,.082,-.018),
 ((.17,.063,.28),(.45,.16,.48),(.65,.33,.46)),(.55,.06,.30),(.96,.70,.83),(.49,.18,.16),
 [(.70,.036),(.745,.112),(.79,.225),(.84,.325),(.90,.364),(.929,.350),(.961,.389),(.983,.292),(1,.205),(.992,.120),(1,.030),(.996,-.072),(1,-.188),(.980,-.291),(.952,-.369),(.923,-.342),(.887,-.373),(.834,-.294),(.784,-.204),(.74,-.10),(.70,-.035)],
 [F('Dorsal',.28,.695,[(.28,.113),(.33,.235),(.39,.306),(.46,.342),(.52,.321),(.57,.294),(.63,.202),(.695,.037)],1),F('Anal',.26,.72,[(.26,-.110),(.32,-.215),(.39,-.268),(.48,-.313),(.57,-.342),(.64,-.301),(.70,-.216),(.72,-.041)],-1)],(.24,.046,.143,-.104),(.22,.019,.09),(2,4,6,10,16),17,
 'University of Michigan Museum Animal Diversity Web Betta splendens; ornamental enlarged fan dorsal caudal anal, original ruby-purple/ivory band https://animaldiversity.org/accounts/Betta_splendens/',pelvicFilament=True),
'BOESEMAN_RAINBOWFISH':spec('BoesemanRainbowfish','Rainbowfish','Melanotaenia boesemani',3.70,.95,2.25,
 [(0,.007,.012,.014),(.026,.027,.031,.034),(.08,.044,.056,.054),(.14,.060,.095,.087),(.23,.076,.145,.118),(.31,.086,.187,.150),(.42,.083,.181,.154),(.53,.072,.155,.138),(.64,.046,.102,.092),(.75,.025,.052,.052),(.83,.014,.026,.025)],.23,(.136,.039,.032),.254,(.004,.081,-.015),
 ((.19,.17,.42),(.48,.38,.59),(.77,.74,.72)),(.73,.37,.065),(.89,.67,.15),(.63,.43,.13),
 [(.83,.027),(.878,.069),(.95,.139),(1,.162),(.975,.107),(.932,0),(.976,-.107),(1,-.164),(.95,-.138),(.877,-.069),(.83,-.025)],
 [F('Dorsal',.32,.49,[(.32,.184),(.365,.248),(.416,.218),(.49,.164)],1),F('SecondDorsal',.51,.79,[(.51,.157),(.55,.220),(.60,.228),(.68,.162),(.74,.101),(.79,.036)],1),F('Anal',.45,.79,[(.45,-.149),(.50,-.206),(.56,-.227),(.65,-.177),(.73,-.103),(.79,-.036)],-1)],(.243,.055,.16,-.108),(.44,.032,.09),(4,6,9,14,21),8,
 'FishBase Melanotaenia boesemani freshwater lake rainbowfish with two dorsal fins and distinct blue-violet front/orange rear https://www.fishbase.se/physiology/Melanotaenia_boesemani'),
'RUBY_DISCUS':spec('RubyDiscus','Discus','Symphysodon aequifasciatus ornamental form',3.30,1.45,1.15,
 [(0,.009,.016,.021),(.028,.022,.049,.056),(.076,.035,.100,.112),(.14,.057,.184,.186),(.22,.076,.261,.263),(.32,.083,.323,.316),(.42,.081,.334,.329),(.52,.069,.284,.287),(.62,.050,.205,.219),(.71,.029,.113,.125),(.79,.012,.037,.046)],.23,(.129,.065,.030),.252,(.005,.075,-.011),
 ((.47,.055,.10),(.85,.14,.20),(.98,.55,.38)),(.78,.17,.20),(.23,.11,.21),(.71,.25,.12),
 [(.79,.04),(.85,.082),(.923,.126),(.975,.13),(1,.108),(1,.045),(1,-.045),(1,-.11),(.976,-.139),(.915,-.121),(.85,-.079),(.79,-.04)],
 [F('Dorsal',.17,.79,[(.17,.218),(.24,.30),(.32,.365),(.41,.378),(.50,.337),(.59,.277),(.69,.174),(.76,.085),(.79,.039)],1),F('Anal',.21,.79,[(.21,-.252),(.30,-.344),(.38,-.38),(.47,-.361),(.56,-.31),(.65,-.236),(.73,-.135),(.79,-.049)],-1)],(.27,.044,.15,-.137),(.31,.028,.085),(2,4,6,8,12),7,
 'FishBase Symphysodon aequifasciatus, highly laterally compressed round discus profile, broad close-fitting dorsal/anal, short tail https://www.fishbase.se/FieldGuide/FieldGuideSummary.php?GenusName=Symphysodon&SpeciesName=aequifasciatus')
}
# Artist-candidate radius is a conservative render/test envelope, not a live
# capture radius or species stat. Later source roster requires its own approval.

def atlas(s,sp,out,res=512):
 yy,xx=np.mgrid[0:res,0:res].astype(np.float32);U=(xx+.5)/res;V=(yy+.5)/res
 t=np.clip((U-.025)/.69,0,1);a=((V-.025)/.95)*TAU-math.pi*.5;top=np.sin(a);side=np.abs(np.cos(a))
 smooth=Q.smooth;mix=Q.mix;dorsal,flank,belly=map(np.array,s['colors'])
 rgb=mix(np.tile(belly,(res,res,1)),flank,smooth(top,-.48,-.32));rgb=mix(rgb,dorsal,smooth(top,.50,.70))
 def mask_band(center,width,curve=0):return 1-smooth(abs(top-center-curve),width*.78,width*1.1)
 def vbar(c,w,bend=0):return 1-smooth(abs(t-c-bend*top),w*.8,w*1.1)
 # Original flat pigment design, broad biological signatures, no scale map.
 if sp=='NEON_TETRA':
  red=smooth(t,.43,.52)*(1-smooth(t,.819,.846))*smooth(top,-.73,-.56)*(1-smooth(top,-.08,.04))
  rgb=mix(rgb,np.array([.94,.068,.11]),red)
  streak=mask_band(.12,.12,.027*np.sin(TAU*t))*smooth(t,.065,.13)*(1-smooth(t,.76,.84))*smooth(side,.52,.75)
  rgb=mix(rgb,np.array([.035,.82,.94]),streak)
 elif sp=='FANCY_GUPPY':
  saddle=smooth(t,.32,.48)*(1-smooth(t,.64,.70))*smooth(top,-.41,-.15);rgb=mix(rgb,np.array([.12,.10,.25]),saddle*.91)
  front=mask_band(.05,.23)*smooth(t,.14,.27)*(1-smooth(t,.42,.53));rgb=mix(rgb,np.array([.70,.49,.87]),front*.78)
 elif sp=='ZEBRA_DANIO':
  bands=np.zeros_like(t)
  for c in (-.50,-.19,.13,.43,.69):bands=np.maximum(bands,mask_band(c,.071,.018*np.sin(t*TAU*2)))
  rgb=mix(rgb,np.array([.055,.105,.20]),bands*smooth(t,.09,.18)*(1-smooth(t,.81,.86)))
 elif sp=='SUNSET_PLATY':
  caud=smooth(t,.67,.77)*(.55+.45*smooth(top,-.55,-.15));rgb=mix(rgb,np.array([.21,.11,.12]),caud)
  cheek=np.exp(-((t-.18)/.08)**2-((top-.08)/.54)**2);rgb=mix(rgb,np.array([1.,.65,.15]),cheek*.70)
 elif sp=='SAILFIN_MOLLY':
  # Slate body and several broad ivory/gold punctuated dorsal markings;
  # decorative pigment patches, never tiny photorealistic scales.
  saddle=smooth(top,.12,.45)*(1-smooth(t,.73,.82));rgb=mix(rgb,np.array([.095,.19,.20]),saddle*.64)
  dots=np.zeros_like(t)
  for cx,cy,rx,ry in [(.28,.19,.026,.065),(.40,.21,.028,.072),(.52,.22,.027,.080),(.64,.20,.024,.071),(.75,.14,.021,.063),(.33,-.08,.022,.062),(.46,-.07,.026,.062),(.59,-.06,.026,.061),(.70,-.09,.022,.065)]:dots=np.maximum(dots,1-smooth(((t-cx)/rx)**2+((top-cy)/ry)**2,.72,1.08))
  rgb=mix(rgb,np.array([.80,.72,.33]),dots*.85)
 elif sp=='TIGER_BARB':
  bars=np.zeros_like(t)
  for c,w,b in [(.12,.037,-.026),(.30,.050,.045),(.52,.048,-.036),(.775,.035,.015)]:bars=np.maximum(bars,vbar(c,w,b))
  rgb=mix(rgb,np.array([.065,.070,.083]),bars*.99)
  front=np.exp(-((t-.052)/.037)**2-((top-.03)/.60)**2);rgb=mix(rgb,np.array([.82,.13,.048]),front*.74)
 elif sp=='BRONZE_CORYDORAS':
  lower=mask_band(-.10,.31,.09*np.sin(TAU*t))*smooth(t,.18,.28)*(1-smooth(t,.76,.83));rgb=mix(rgb,np.array([.12,.29,.24]),lower*.95)
  head=np.exp(-((t-.215)/.072)**2-((top-.68)/.29)**2);rgb=mix(rgb,np.array([.70,.45,.21]),head*.90)
 elif sp=='HONEY_GOURAMI':
  dark=(1-smooth(top,-.28,-.06))*smooth(t,.03,.12)*(1-smooth(t,.64,.76))
  throat=(1-smooth(t,.10,.27))*(1-smooth(top,.03,.40))
  rgb=mix(rgb,np.array([.09,.10,.12]),np.maximum(dark,throat))
 elif sp=='CROWNFAN_BETTA':
  panel=smooth(t,.18,.35)*mask_band(.05,.56);rgb=mix(rgb,np.array([.60,.20,.44]),panel*.47)
  snout=1-smooth(t,.04,.15);rgb=mix(rgb,np.array([.26,.075,.19]),snout*.55)
 elif sp=='BOESEMAN_RAINBOWFISH':
  gold=smooth(t,.40+.025*top,.48+.015*top);goldcolor=mix(np.tile(np.array([.97,.66,.11]),(res,res,1)),np.array([.99,.83,.38]),1-smooth(top,-.62,-.17))
  rgb=mix(rgb,goldcolor,gold)
  transition=vbar(.440,.038,.025)*smooth(side,.55,.83);rgb=mix(rgb,np.array([.45,.28,.26]),transition*.46)
 elif sp=='RUBY_DISCUS':
  bars=np.zeros_like(t)
  for c in (.16,.29,.43,.57,.70):bars=np.maximum(bars,vbar(c,.025,.016*top))
  rgb=mix(rgb,np.array([.44,.085,.14]),bars*.60)
  lines=np.zeros_like(t)
  for c in (-.41,.15,.62):lines=np.maximum(lines,mask_band(c,.026,.09*np.sin(TAU*t*2.1+c))*smooth(t,.13,.21)*(1-smooth(t,.69,.76)))
  rgb=mix(rgb,np.array([.57,.79,.69]),lines*.87)
 # Exact canonical UV atlas zones, original pigment fins and integrated iris.
 fu=np.clip((U-.745)/.23,0,1);fv=np.clip((V-.025)/.48,0,1)
 fin=mix(np.tile(np.array(s['fin']),(res,res,1)),np.array(s['finEnd']),smooth(fv,.67,.90)*.83)
 if sp=='FANCY_GUPPY':
  bands=1-smooth(abs(np.sin(math.pi*(fu*4.2+.29*fv))),.30,.49);fin=mix(fin,np.array([.22,.085,.34]),bands*smooth(fv,.13,.40)*.80)
  fin=mix(fin,np.array([.95,.69,.20]),smooth(fv,.83,.96))
 elif sp=='ZEBRA_DANIO':
  stripe=1-smooth(abs(np.sin(math.pi*(fu*4.8+.12*fv))),.23,.44);fin=mix(fin,np.array([.07,.13,.23]),stripe*.88)
 elif sp=='SAILFIN_MOLLY':
  spots=np.zeros_like(fu)
  for cx,cy in [(.15,.48),(.39,.63),(.61,.44),(.81,.69),(.26,.82),(.70,.82)]:spots=np.maximum(spots,1-smooth(((fu-cx)/.065)**2+((fv-cy)/.073)**2,.65,1.1))
  fin=mix(fin,np.array([.68,.72,.33]),spots*.9)
 elif sp=='TIGER_BARB':
  fin=mix(fin,np.array([.11,.105,.125]),smooth(fv,.82,.97)*.72)
 elif sp=='CROWNFAN_BETTA':
  fin=mix(fin,np.array([.27,.088,.43]),1-smooth(fv,.22,.48));fin=mix(fin,np.array([.93,.35,.53]),smooth(fv,.25,.60))
  fin=mix(fin,np.array([1.,.88,.83]),smooth(fv,.78,.91))
 elif sp=='RUBY_DISCUS':
  fin=mix(fin,np.array([.53,.78,.72]),1-smooth(abs(fv-.81),.046,.073))
 mask=(U>.735)&(V<.517);rgb=np.where(mask[...,None],fin,rgb)
 # Same true integrated eye topology, original modest dark iris with warm/cool ring.
 eu=(U-.858)/.102;ev=(V-.639)/.102;er=np.sqrt(eu*eu+ev*ev);iris=np.array(s['iris'])
 eye=mix(np.tile(iris,(res,res,1)),np.array([.018,.025,.034]),1-smooth(er,.65,.72))
 eye=mix(eye,np.array([.045,.06,.063]),smooth(er,.90,1.0));catch=np.exp(-((eu+.22)/.11)**2-((ev-.29)/.10)**2);eye=mix(eye,np.array([.96,.99,.97]),catch*.83)
 em=(U>.738)&(V>=.517)&(V<.752);rgb=np.where(em[...,None],eye,rgb)
 pm=(U>.735)&(V>=.752)&(V<.90);rgb=np.where(pm[...,None],np.tile(flank,(res,res,1)),rgb)
 for name,(u,v)in Q.SW.items():
  m=(abs(U-u)<.027)&(V>=.905);rgb[m]={'seam':mix(flank,np.array([.07,.08,.10]),.72),'lip':mix(flank,belly,.56),'barbel':mix(belly,np.array([.55,.46,.24]),.5),'dark':np.array([.035,.03,.035])}[name]
 out.mkdir(parents=True,exist_ok=True);path=out/(s['key']+'_BaseColor.png');Q.png(path,np.clip(rgb,0,1));img=bpy.data.images.load(str(path),check_existing=False);img.colorspace_settings.name='sRGB';img.pack()
 m=bpy.data.materials.new(s['key']+'_OriginalPigment');m.use_nodes=True;n=m.node_tree.nodes;l=m.node_tree.links;pr=n.get('Principled BSDF');pr.inputs['Metallic'].default_value=0.;pr.inputs['Roughness'].default_value=.51;pr.inputs['Specular IOR Level'].default_value=.28;pr.inputs['Coat Weight'].default_value=0.
 tex=n.new('ShaderNodeTexImage');tex.image=img;l.new(tex.outputs['Color'],pr.inputs['Base Color'])
 # No Normal/ORM/scale, no external textures. Tiny iris catchlight from atlas and true cornea.
 return m,path

def geom(sp,s,lod,mat):
 rows,rad,nu,nv,eye,line=Q.LOD[lod];m=Q.ArtMesh(s,lod);m.body(rows,rad);L=s['L']
 for name,t0,t1,shape,sign in s['fins']:
  def base(u,t0=t0,t1=t1,sign=sign):return Q.surface(s,t0+(t1-t0)*u,sign*math.pi/2,-.0035)
  def outline(u,shape=shape):t,z=Q.poly(shape,u);return Q.xyz(s,t,.0014*math.sin(u*math.pi),z)
  bone=name if name in ('Dorsal','Anal') else None
  m.sheet(base,outline,nu+3 if sp in ('CROWNFAN_BETTA','SAILFIN_MOLLY','RUBY_DISCUS') else nu,nv,(0,1,0),.0012,bone,'Spine_02'if name=='Dorsal'else 'Spine_03')
 m.caudal(nu+10 if sp in ('CROWNFAN_BETTA','FANCY_GUPPY')else nu+8,nv)
 for side in (-1,1):
  a=-.38 if side>0 else math.pi+.38;p0,ext,fnlen,depth=s['pec'];w,h,b=Q.interp(s['profile'],p0);th=.051
  pshape=[(p0,w*.79,-.025),(p0+fnlen*.47,w+ext*.76,depth*.62),(p0+fnlen*.73,w+ext,depth),(p0+fnlen,w+ext*.45,depth*.94),(p0+th,w*.80,-.035)]
  if sp=='BRONZE_CORYDORAS':pshape=[(p0,w*.82,-.025),(p0+.065,w+ext*.73,-.061),(p0+.16,w+ext,depth),(p0+fnlen,w+ext*.48,-.117),(p0+th,w*.79,-.033)]
  def pb(u):return Q.surface(s,p0+th*u,a,-.0035)
  def po(u):t,y,z=Q.poly(pshape,u);return Q.xyz(s,t,side*y,z)
  name='Pectoral_R'if side>0 else 'Pectoral_L';m.sheet(pb,po,max(7,nu-3),nv,(0,0,1),.0011,name,'Spine_01')
  pt,ext0,ln=s['pelv'];w,h,b=Q.interp(s['profile'],pt);a0=-1.07 if side>0 else math.pi+1.07;nm='Pelvic_R' if side>0 else 'Pelvic_L'
  if s.get('pelvicFilament'):
   p=Q.surface(s,pt,a0,-.0010);tip=Q.xyz(s,pt+.23,side*.073,-.315 if sp=='HONEY_GOURAMI'else -.27);path=[p,p.lerp(tip,.33)+Vector((0,side*.014*L,-.01*L)),p.lerp(tip,.66)+Vector((0,side*.012*L,-.012*L)),tip];m.bind[nm]=(p,path[2],'Spine_01');m.tube(path,L*.0045,6 if lod<2 else 4,Q.finuv(.5,.6),True,nm)
  else:
   pshape0=[(pt,w*.4,-b*.87),(pt+ln*.42,w+ext0*.5,-b-.039),(pt+ln*.86,w*.7+ext0*.4,-b-.044),(pt+.04,w*.43,-b*.83)]
   def vb(u):return Q.surface(s,pt+.045*u,a0,-.002)
   def vo(u):t,y,z=Q.poly(pshape0,u);return Q.xyz(s,t,side*y,z)
   m.sheet(vb,vo,max(5,nu//2),max(2,nv-1),(0,0,1),.0010,nm,'Spine_02')
  # Fine genuine mouth crease following actual continuous skull, not pasted eye.
  m0,m1,zoff=s['mouth'];pts=[]
  for j in range(max(6,line)):
   q=j/(max(6,line)-1);t=m0+(m1-m0)*q;b=Q.interp(s['profile'],t)[2];arc=-math.asin(min(.80,abs(zoff)*(.52+.48*q)/max(.005,b)));pts.append(Q.surface(s,t,arc if side>0 else math.pi-arc,.0007))
  m.tube(pts,L*.00125,5 if lod==0 else 4,Q.SW['seam'])
  if s.get('barbel'):
   for k in range(2):
    t=.017+.024*k;arc=-.7 if side>0 else math.pi+.7;p=Q.surface(s,t,arc,.0010)
    q=[p,Q.xyz(s,.004+.013*k,side*(.035+.024*k),-.066-.010*k),Q.xyz(s,.018+.022*k,side*(.065+.016*k),-.108-.012*k),Q.xyz(s,.040+.026*k,side*(.092+.017*k),-.144-.014*k)]
    bname=f'Barbel_{"R"if side>0 else "L"}_{k+1:02}';m.bind[bname]=(p,q[2],'Head');m.tube(q,L*.0048,6 if lod==0 else 4,Q.SW['barbel'],True,bname)
 if sp=='BRONZE_CORYDORAS':
  pass # natural armored silhouette from broad loft; NO tiny scale artifacts
 name=s['key']+('' if lod==0 else '_LOD'+str(lod));return m.create(name,mat),m

def main():
 ap=argparse.ArgumentParser();ap.add_argument('--species',default='NEON_TETRA,FANCY_GUPPY,ZEBRA_DANIO');args=ap.parse_args(sys.argv[sys.argv.index('--')+1:] if '--'in sys.argv else [])
 for sp in args.species.split(','):
  s=SPEC[sp];o=ROOT/'models'/s['key'];o.mkdir(parents=True,exist_ok=True);rows=[]
  for lod in (0,1,2):
   bpy.ops.wm.read_factory_settings(use_empty=True);mat,tex=atlas(s,sp,o/'textures');obj,m=geom(sp,s,lod,mat);arm,actions=Q.rig(sp,s,obj,m);name=s['key']+('' if lod==0 else '_LOD'+str(lod));path=o/(name+'.glb');Q.select_export(obj,arm,path);stats=Q.parse_glb(path);C=np.array([v.co[:]for ob in obj for v in ob.data.vertices])
   stats.update(variant=name,restBounds={'min':C.min(axis=0).tolist(),'max':C.max(axis=0).tolist(),'dimensions':(C.max(axis=0)-C.min(axis=0)).tolist()},periods={a.name:dur/30 for a,dur in actions},integratedEyeApertures=[{'surfacePoint':p,'outwardNormal':n,'sharedBoundaryVertexCount':count}for p,n,count in m.boss_eye_markers],originalReference=s['source'],noPBRScaleTexture=True)
   assert stats['triangles']<20000 and stats['skins']>=1 and len(stats['animations'])==7 and len(stats['integratedEyeApertures'])==2
   (o/(name+'_stats.json')).write_text(json.dumps(stats,indent=2)+'\n');rows.append(stats);print('STARTER_ART',sp,lod,stats['triangles'],stats['bones'],stats['restBounds']['dimensions'],flush=True)
   if lod==0:bpy.ops.wm.save_as_mainfile(filepath=str(o/(name+'.blend')))
  (o/(s['key']+'_ArtistManifest.json')).write_text(json.dumps({'SourceOnly':True,'NativeStudioVerified':False,'ProposedSpeciesId':sp,'DisplayName':s['label'],'ReferenceTaxon':s['taxon'],'Reference':s['source'],'ArtistLengthStuds':s['L'],'CandidateRenderEnvelopeRadiusNotGameplay':s['R'],'OriginalAtlasSHA256':__import__('hashlib').sha256(tex.read_bytes()).hexdigest(),'Variants':rows,'NoLiveCatalogSpawnLootPriceOrAuthority':True},indent=2)+'\n')
if __name__=='__main__':main()
