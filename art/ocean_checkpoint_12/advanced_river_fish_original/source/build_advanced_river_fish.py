"""Seven original advanced freshwater fauna, not live species or gameplay data.
Independent anatomical lofts, broad pigments, actual connected eye apertures,
weighted fin and spine motion. Uses our own previously proven Blender helpers.
Blender +X nose, +Z up; GLB +X nose, +Y up. Artist-proposed studs only."""
from pathlib import Path
import sys,math,json,argparse,hashlib,inspect
import numpy as np
import bpy
from mathutils import Vector
ROOT=Path(__file__).resolve().parents[1]
sys.path.insert(0,str(ROOT.parent/'starter_fish_original/source'))
import shared_authoring_primitives as Q
from build_starter_fish import spec,F
TAU=math.tau
SPEC={
'ARAPAIMA':spec('Arapaima','Arapaima','Arapaima gigas',8.2,2.2,.79,
 [(0,.028,.023,.030),(.025,.064,.053,.060),(.075,.103,.087,.096),(.15,.119,.110,.116),(.23,.123,.136,.129),(.33,.118,.142,.141),(.44,.110,.139,.132),(.56,.088,.116,.113),(.66,.064,.093,.090),(.77,.044,.067,.065),(.86,.031,.047,.047),(.905,.024,.031,.033)],.24,(.133,.050,.021),.25,(.007,.154,-.028),
 ((.075,.185,.148),(.24,.39,.27),(.72,.72,.48)),(.50,.075,.065),(.92,.29,.105),(.61,.37,.095),
 [(.905,.033),(.935,.077),(.969,.119),(.989,.126),(1,.101),(1,.04),(1,-.045),(.997,-.105),(.976,-.127),(.949,-.111),(.925,-.059),(.905,-.032)],
 [F('Dorsal',.61,.905,[(.61,.093),(.68,.145),(.74,.176),(.81,.159),(.86,.114),(.905,.035)],1),F('Anal',.58,.905,[(.58,-.102),(.66,-.159),(.735,-.181),(.81,-.158),(.865,-.093),(.905,-.037)],-1)],(.244,.075,.185,-.115),(.49,.04,.11),(2,3,6,10,14),8,
 'Smithsonian National Zoo, Arapaima gigas, heavily built fish with broad head and long posterior dorsal and anal fins, dark olive front and red rear https://nationalzoo.si.edu/animals/arapaima',posteriorRibbon=True),
'SILVER_AROWANA':spec('SilverArowana','Arowana','Osteoglossum bicirrhosum',5.65,1.42,1.15,
 [(0,.014,.012,.021),(.026,.037,.043,.050),(.075,.055,.067,.060),(.14,.063,.094,.083),(.23,.065,.125,.101),(.34,.061,.142,.124),(.45,.052,.132,.117),(.56,.043,.108,.091),(.67,.033,.079,.065),(.77,.024,.052,.041),(.865,.014,.030,.027),(.93,.010,.020,.018)],.25,(.128,.047,.026),.258,(.003,.181,-.016),
 ((.34,.44,.51),(.77,.82,.78),(.95,.92,.78)),(.42,.56,.56),(.82,.68,.41),(.34,.45,.35),
 [(.93,.02),(.96,.047),(.99,.075),(1,.060),(1,0),(1,-.058),(.99,-.078),(.957,-.048),(.93,-.019)],
 [F('Dorsal',.49,.93,[(.49,.125),(.56,.17),(.64,.178),(.72,.164),(.80,.133),(.87,.09),(.93,.024)],1),F('Anal',.32,.93,[(.32,-.116),(.40,-.206),(.50,-.202),(.61,-.172),(.72,-.138),(.84,-.093),(.93,-.021)],-1)],(.23,.071,.225,-.140),(.30,.029,.114),(2,4,7,12,17),11,
 'Smithsonian National Zoo, Osteoglossum bicirrhosum, long laterally compressed reflective silver body, upturned mouth/barbels, long rear ribbon fins https://nationalzoo.si.edu/animals/silver-arowana',posteriorRibbon=True,arowana=True),
'ALLIGATOR_GAR':spec('AlligatorGar','Alligator Gar','Atractosteus spatula',7.65,1.67,1.0,
 [(0,.020,.012,.015),(.025,.049,.022,.027),(.075,.061,.031,.030),(.14,.065,.035,.038),(.20,.071,.043,.050),(.26,.083,.063,.065),(.33,.096,.095,.087),(.42,.092,.113,.101),(.52,.079,.105,.094),(.63,.061,.089,.081),(.74,.040,.062,.059),(.84,.023,.037,.034),(.908,.016,.025,.023)],.35,(.283,.041,.023),.36,(.005,.238,-.008),
 ((.16,.22,.10),(.43,.49,.23),(.78,.73,.47)),(.35,.32,.14),(.72,.57,.28),(.52,.40,.09),
 [(.908,.024),(.935,.075),(.973,.103),(.997,.093),(1,.052),(1,-.010),(.995,-.06),(.971,-.094),(.938,-.063),(.908,-.022)],
 [F('Dorsal',.70,.89,[(.70,.080),(.752,.144),(.80,.133),(.856,.089),(.89,.039)],1),F('Anal',.695,.88,[(.695,-.070),(.75,-.124),(.80,-.124),(.849,-.08),(.88,-.03)],-1)],(.36,.063,.138,-.076),(.59,.042,.09),(2,4,6,10,15),7,
 'Texas Parks and Wildlife Department, Atractosteus spatula, wide alligator-like snout, elongated body, rear fin placement, dark spots https://tpwd.texas.gov/huntwild/wild/species/alg/',gar=True),
'RIVER_STINGRAY':spec('FreshwaterStingray','River Stingray','Potamotrygon motoro',7.4,3.1,.96,
 [(0,.015,.014,.014),(.026,.115,.021,.015),(.07,.184,.029,.019),(.13,.246,.044,.026),(.20,.282,.064,.038),(.28,.307,.070,.041),(.36,.304,.069,.041),(.43,.280,.062,.037),(.50,.231,.049,.026),(.56,.155,.036,.019),(.603,.086,.028,.016),(.640,.026,.020,.015),(.68,.016,.015,.014),(.77,.010,.011,.009),(.88,.006,.007,.006),(.998,.0020,.0020,.0020)],.25,(.205,.063,.018),.26,(.005,.11,-.014),
 ((.31,.17,.083),(.48,.27,.12),(.86,.73,.52)),(.42,.25,.12),(.70,.52,.25),(.77,.48,.12),
 [],[],(.24,.054,.10,-.03),(.53,.02,.06),(2,4,8,13,17),20,
 'Toronto Zoo, spotted river stingray Potamotrygon motoro, disk-like fused pectoral fins, golden ocelli above and pale underside, dorsal eyes https://www.torontozoo.com/animals/Spotted%20River%20Stingray',ray=True),
'RED_BELLIED_PIRANHA':spec('RedBelliedPiranha','Piranha','Pygocentrus nattereri',3.7,1.35,1.7,
 [(0,.018,.028,.040),(.024,.045,.053,.076),(.073,.073,.103,.115),(.135,.090,.173,.155),(.225,.104,.224,.189),(.33,.111,.245,.213),(.43,.103,.225,.213),(.53,.089,.178,.183),(.64,.063,.117,.134),(.745,.034,.065,.078),(.827,.020,.036,.037)],.28,(.122,.064,.035),.27,(.002,.113,-.036),
 ((.18,.26,.28),(.52,.61,.61),(.82,.78,.69)),(.39,.30,.26),(.70,.24,.15),(.74,.33,.09),
 [(.827,.036),(.87,.084),(.941,.143),(1,.160),(.984,.105),(.942,.037),(.919,0),(.944,-.052),(.988,-.144),(.966,-.158),(.896,-.095),(.827,-.036)],
 [F('Dorsal',.30,.63,[(.30,.239),(.35,.305),(.41,.299),(.49,.235),(.57,.18),(.63,.112)],1),F('Adipose',.675,.762,[(.675,.099),(.702,.14),(.736,.12),(.762,.067)],1),F('Anal',.35,.795,[(.35,-.209),(.42,-.278),(.50,-.286),(.61,-.234),(.70,-.146),(.795,-.047)],-1)],(.257,.071,.141,-.135),(.407,.042,.108),(3,5,8,13,19),13,
 'Smithsonian National Zoo, Pygocentrus nattereri, deep compressed predator body, conspicuous red lower body and dark-edged caudal morphology https://nationalzoo.si.edu/animals/red-bellied-piranha',piranha=True),
'ELECTRIC_EEL':spec('ElectricEel','Electric Eel','Electrophorus electricus',8.0,1.30,.79,
 [(0,.022,.020,.022),(.028,.050,.036,.043),(.075,.060,.050,.046),(.14,.065,.056,.053),(.22,.068,.064,.067),(.33,.065,.060,.066),(.44,.059,.054,.061),(.56,.051,.045,.052),(.68,.041,.036,.043),(.79,.028,.025,.029),(.88,.018,.017,.021),(.95,.010,.011,.013),(.999,.0018,.0018,.0018)],.19,(.097,.027,.017),.182,(.004,.118,-.015),
 ((.16,.115,.06),(.34,.225,.095),(.82,.52,.19)),(.35,.20,.075),(.85,.49,.14),(.38,.30,.10),
 [],[F('Anal',.26,.994,[(.26,-.059),(.32,-.09),(.43,-.116),(.54,-.117),(.65,-.108),(.76,-.09),(.85,-.07),(.92,-.044),(.97,-.021),(.994,-.004)],-1)],(.183,.051,.12,-.062),(.45,0,0),(3,4,4,5,6,7,8,9,9,10),8,
 'Smithsonian National Zoo, Electrophorus electricus, elongate cylindrical form with flattened head, no dorsal/pelvic/caudal fins, elongated anal ribbon https://nationalzoo.si.edu/animals/electric-eel',eel=True,extended=True,posteriorRibbon=True),
'LAKE_STURGEON':spec('LakeSturgeon','Sturgeon','Acipenser fulvescens',7.0,1.8,.86,
 [(0,.008,.008,.012),(.025,.028,.016,.026),(.075,.041,.027,.045),(.145,.054,.043,.058),(.20,.072,.064,.083),(.26,.094,.106,.098),(.34,.107,.119,.106),(.44,.098,.116,.102),(.55,.081,.101,.087),(.66,.059,.073,.065),(.76,.038,.050,.043),(.86,.020,.029,.027),(.908,.015,.024,.020)],.295,(.208,.048,.023),.294,(.12,.195,-.065),
 ((.20,.24,.23),(.52,.54,.43),(.86,.82,.62)),(.28,.35,.29),(.61,.63,.46),(.57,.44,.14),
 [(.908,.022),(.924,.084),(.962,.155),(1,.204),(.982,.108),(.953,.043),(.94,.002),(.96,-.04),(.978,-.078),(.959,-.105),(.935,-.079),(.908,-.02)],
 [F('Dorsal',.67,.895,[(.67,.070),(.713,.161),(.76,.169),(.812,.125),(.86,.069),(.895,.03)],1),F('Anal',.73,.878,[(.73,-.053),(.766,-.112),(.804,-.099),(.847,-.056),(.878,-.027)],-1)],(.284,.117,.175,-.110),(.60,.053,.101),(3,4,7,11,16),9,
 'US Fish & Wildlife Service, Acipenser fulvescens, ventral mouth and four barbels, five scute rows, heterocercal tail https://www.fws.gov/species/lake-sturgeon-acipenser-fulvescens',sturgeon=True)
}
# Local specialized shape functions; never modify original module source.
BASE_SURFACE=Q.surface;BASE_WEIGHTS=Q.body_weights
def surface(s,t,a,off=0):
 p=BASE_SURFACE(s,t,a,off);L=s['L'];si,co=math.sin(a),math.cos(a)
 if s.get('arowana'):
  p.z+=L*.043*(1-Q.smooth_num(t,.045,.20))
  # Slight upward-directed lower jaw wedge, without external jaw plates.
  p.x+=L*.006*(1-Q.smooth_num(t,.015,.085))*max(0,-si)
 if s.get('gar') and t<.24:
  w,h,b=Q.interp(s['profile'],t);k=1-Q.smooth_num(t,.17,.28)
  p.y=p.y*(1-k)+L*(w+off)*math.copysign(abs(co)**.65,co)*k
  p.z=p.z*(1-k)+L*(h if si>0 else b)*math.copysign(abs(si)**.70,si)*k
 if s.get('piranha'):
  chin=.012*L*math.exp(-((t-.075)/.065)**2)*max(0,-si)**2
  p.x+=chin*.65;p.z-=chin*.28
 if s.get('eel') and t<.18:
  # Smooth depressed, broad head; round cross-section posterior.
  p.z-=L*.008*(1-Q.smooth_num(t,.06,.18))*max(0,si)**2
 if s.get('ray'):
  w,h,b=Q.interp(s['profile'],t);g=(1-Q.smooth_num(t,.59,.66))
  p.z=p.z*(1-g)+L*((h if si>=0 else -b)*abs(si)**2.4+off*si)*g
  # Subtle wing camber integrated in a closed disc, independently animated.
  p.z+=L*.013*math.exp(-((t-.33)/.25)**2)*abs(co)**2.5*g
 if s.get('sturgeon'):
  # Five rows of large natural bony scutes raised from continuous skin,
  # not separate rivets or photorealistic tiny scales.
  gain=Q.smooth_num(t,.235,.28)*(1-Q.smooth_num(t,.775,.84))
  bumps=0
  for center in (math.pi*.5,.23,math.pi-.23,-.78,math.pi+.78):
   delta=math.atan2(math.sin(a-center),math.cos(a-center));ang=math.exp(-(delta/.18)**2)
   phase=(t-.27)/.059;frac=phase-math.floor(phase);ridge=max(0,1-abs(frac-.42)/.42)**1.4
   bumps+=.012*L*gain*ang*ridge
  p.y+=bumps*co;p.z+=bumps*si
 return p
Q.surface=surface
def body_weights(s,t):
 if not s.get('extended'):return BASE_WEIGHTS(s,t)
 nodes=[(.065,'Head'),(.15,'Spine_01'),(.22,'Spine_02'),(.30,'Spine_03'),(.39,'Spine_04'),(.48,'Spine_05'),(.57,'Spine_06'),(.65,'Spine_07'),(.72,'Spine_08'),(.78,'Tail_01'),(.832,'Tail_02'),(.883,'Tail_03'),(.931,'Tail_04'),(.97,'Tail_05'),(.995,'Tail_06')]
 if t<=nodes[0][0]:return {'Head':1}
 for (a,k),(b,m)in zip(nodes,nodes[1:]):
  if t<=b:
   q=Q.smooth_num(t,a,b);return {k:1-q,m:q}
 return {'Tail_06':1}
Q.body_weights=body_weights
# Exact same closed eye-rim topology, upper dorsal orbit for the flattened ray.
exec(inspect.getsource(Q.ArtMesh.ordinary_body).lstrip().replace(' def ordinary_body(', 'def ordinary_body(',1).replace('ac0=math.asin(min(.75,ez/max(.012,h)))','ac0=.97 if s.get("ray") else math.asin(min(.75,ez/max(.012,h)))'),Q.__dict__)
Q.ArtMesh.ordinary_body=Q.ordinary_body
class RiverMesh(Q.ArtMesh):
 def vtx(self,p,uv=None,weights=None):
  p=Vector(p);s=self.s;t=.5-p.x/s['L']
  if s.get('ray') and weights is None and .035<t<.635:
   w=Q.interp(s['profile'],t)[0]*s['L'];f=abs(p.y)/max(.001,w);g=(Q.smooth_num(f,.43,.95)*.91)*Q.smooth_num(t,.035,.12)*(1-Q.smooth_num(t,.54,.635))
   if g>.000001:weights=Q.blendw(Q.body_weights(s,t),'Pectoral_R'if p.y>0 else'Pectoral_L',g)
  return super().vtx(p,uv,weights)
rigsrc=inspect.getsource(Q.rig)
rigsrc=rigsrc.replace('if s.get(\'boss\'):nodes=', '''if s.get('extended'):nodes=[('Head',.015,.115),('Spine_01',.115,.185),('Spine_02',.185,.265),('Spine_03',.265,.345),('Spine_04',.345,.435),('Spine_05',.435,.525),('Spine_06',.525,.615),('Spine_07',.615,.685),('Spine_08',.685,.75),('Tail_01',.75,.807),('Tail_02',.807,.86),('Tail_03',.86,.907),('Tail_04',.907,.95),('Tail_05',.95,.982),('Tail_06',.982,.998)]
 if s.get('boss'):nodes=''')
exec(rigsrc,Q.__dict__)
def atlas(s,sp,out,res=512):
 yy,xx=np.mgrid[0:res,0:res].astype(np.float32);U=(xx+.5)/res;V=(yy+.5)/res
 t=np.clip((U-.025)/.69,0,1);a=((V-.025)/.95)*TAU-math.pi*.5;top=np.sin(a);side=np.cos(a);sm=Q.smooth;mix=Q.mix;dorsal,flank,belly=map(np.array,s['colors'])
 rgb=mix(np.tile(belly,(res,res,1)),flank,sm(top,-.52,-.29));rgb=mix(rgb,dorsal,sm(top,.38,.68))
 def patch(cx,cy,rx,ry):return 1-sm(((t-cx)/rx)**2+((top-cy)/ry)**2,.73,1.08)
 if sp=='ARAPAIMA':
  rear=sm(t,.57+.035*top,.76+.035*top)*(1-sm(top,.37,.66));red=mix(np.tile(np.array([.69,.105,.07]),(res,res,1)),np.array([.92,.36,.15]),1-sm(top,-.67,-.14));rgb=mix(rgb,red,rear*.9)
  for j,ct in enumerate((.64,.715,.79,.855)):
   for cy in (-.38,.04,.40):rgb=mix(rgb,np.array([.20,.16,.10]),patch(ct+.012*cy,cy,.020,.072)*(.47 if j<2 else .65))
 elif sp=='SILVER_AROWANA':
  band=1-sm(abs(top-.02),.22,.50);rgb=mix(rgb,np.array([.89,.92,.91]),band*.62)
  flankline=1-sm(abs(top-.23+.055*np.sin(t*TAU)),.031,.063);rgb=mix(rgb,np.array([.53,.64,.62]),flankline*.44)
 elif sp=='ALLIGATOR_GAR':
  marks=np.zeros_like(t)
  for ct,cy,sx,sy in ((.38,.46,.023,.106),(.49,.14,.027,.116),(.57,.62,.024,.095),(.66,.25,.028,.122),(.77,.48,.021,.124),(.846,.10,.025,.16),(.43,-.12,.020,.095),(.60,-.23,.021,.105),(.72,-.13,.019,.095),(.81,-.48,.017,.100),(.86,.70,.018,.125),(.23,.23,.018,.075)):
   marks=np.maximum(marks,patch(ct,cy,sx,sy))
  rgb=mix(rgb,np.array([.085,.11,.055]),marks*.95)
 elif sp=='RIVER_STINGRAY':
  # Ocelli placed in actual disc top coordinates (normalized artist lateral X/Y).
  # Disc outline varies with true radial loft; derive physical width per station.
  tt=np.array([r[0]for r in s['profile']]);ww=np.array([r[1]for r in s['profile']]);y=np.interp(t,tt,ww)*side
  upper=sm(top,.015,.16);base=mix(np.tile(np.array([.50,.29,.13]),(res,res,1)),np.array([.27,.15,.075]),sm(top,.32,.8))
  rgb=mix(rgb,base,upper)
  rings=np.zeros_like(t);spots=np.zeros_like(t)
  for cx,cy,r in ((.105,.068,.021),(.16,.155,.023),(.23,.212,.026),(.34,.24,.027),(.42,.175,.025),(.52,.094,.026),(.36,.084,.025),(.46,.040,.019),(.285,.120,.023),(.19,.025,.016),(.29,.012,.020),(.56,.037,.013)):
   for sideSign in (-1,1)if cy>.03 else(1,):
    rr=np.sqrt(((t-cx)/r)**2+((y-cy*sideSign)/(r*1.04))**2);rings=np.maximum(rings,1-sm(rr,.96,1.06));spots=np.maximum(spots,1-sm(rr,.70,.81))
  rgb=mix(rgb,np.array([.18,.090,.045]),rings*upper);rgb=mix(rgb,np.array([.98,.64,.19]),spots*upper)
 elif sp=='RED_BELLIED_PIRANHA':
  red=(1-sm(top,-.44,-.11))*sm(t,.06,.16)*(1-sm(t,.68,.83));rgb=mix(rgb,np.array([.83,.13,.075]),red*.97)
  cheek=patch(.135,-.18,.088,.34);rgb=mix(rgb,np.array([.81,.36,.20]),cheek*.52)
  for cx,cy in ((.31,.26),(.40,.08),(.50,.34),(.56,.04),(.67,.30)):rgb=mix(rgb,np.array([.25,.30,.29]),patch(cx,cy,.019,.084)*.53)
 elif sp=='ELECTRIC_EEL':
  ochre=(1-sm(top,-.42,-.10))*(1-sm(t,.82,.98));rgb=mix(rgb,np.array([.74,.39,.105]),ochre*.86)
  seam=(1-sm(abs(top+.09),.037,.069))*sm(t,.11,.25)*(1-sm(t,.78,.93));rgb=mix(rgb,np.array([.15,.11,.055]),seam*.58)
 elif sp=='LAKE_STURGEON':
  seam=np.zeros_like(t);core=np.zeros_like(t)
  for center in (math.pi*.5,.23,math.pi-.23,-.78,math.pi+.78):
   d=np.abs(np.arctan2(np.sin(a-center),np.cos(a-center)));phase=((t-.27)/.059)%1
   diamond=np.abs(phase-.42)/.43+d/.19
   seam=np.maximum(seam,(1-sm(diamond,.84,1.03)));core=np.maximum(core,(1-sm(diamond,.56,.90)))
  gain=sm(t,.235,.288)*(1-sm(t,.782,.846));rgb=mix(rgb,np.array([.28,.31,.26]),seam*gain);rgb=mix(rgb,np.array([.77,.74,.53]),core*gain)
 # Fin pigment as broad deliberate shapes, never realistic scales/normal maps.
 fu=np.clip((U-.745)/.23,0,1);fv=np.clip((V-.025)/.48,0,1)
 fin=mix(np.tile(np.array(s['fin']),(res,res,1)),np.array(s['finEnd']),sm(fv,.47,.94)*.85)
 if sp in ('ARAPAIMA','RED_BELLIED_PIRANHA'):fin=mix(fin,np.array([.16,.12,.14]),sm(fv,.88,1)*.8)
 if sp=='ALLIGATOR_GAR':
  mus=np.zeros_like(fu)
  for cx,cy in ((.22,.63),(.51,.77),(.79,.49),(.67,.28)):mus=np.maximum(mus,1-sm(((fu-cx)/.083)**2+((fv-cy)/.105)**2,.70,1.05))
  fin=mix(fin,np.array([.12,.15,.08]),mus*.85)
 if sp=='SILVER_AROWANA':fin=mix(fin,np.array([.84,.76,.52]),sm(fv,.83,.94)*.64)
 rgb=np.where(((U>.735)&(V<.517))[...,None],fin,rgb)
 eu=(U-.858)/.102;ev=(V-.639)/.102;er=np.sqrt(eu*eu+ev*ev);iris=np.array(s['iris'])
 eye=mix(np.tile(iris,(res,res,1)),np.array([.012,.017,.020]),1-sm(er,.62,.73))
 eye=mix(eye,np.array([.043,.047,.045]),sm(er,.90,1.0));catch=np.exp(-((eu+.22)/.11)**2-((ev-.29)/.1)**2);eye=mix(eye,np.array([.98,.99,.94]),catch*.85)
 rgb=np.where(((U>.738)&(V>=.517)&(V<.752))[...,None],eye,rgb)
 rgb=np.where(((U>.735)&(V>=.752)&(V<.90))[...,None],np.tile(flank,(res,res,1)),rgb)
 for n,(u,v)in Q.SW.items():
  mask=(abs(U-u)<.027)&(V>=.905);rgb[mask]={'seam':mix(flank,np.array([.065,.075,.08]),.75),'lip':mix(flank,belly,.53),'barbel':mix(belly,np.array([.59,.48,.25]),.45),'dark':np.array([.027,.023,.029])}[n]
 out.mkdir(parents=True,exist_ok=True);path=out/(s['key']+'_BaseColor.png');Q.png(path,np.clip(rgb,0,1))
 img=bpy.data.images.load(str(path),check_existing=False);img.colorspace_settings.name='sRGB';img.pack()
 m=bpy.data.materials.new(s['key']+'_OriginalPigment');m.use_nodes=True;pr=m.node_tree.nodes.get('Principled BSDF');pr.inputs['Metallic'].default_value=0;pr.inputs['Roughness'].default_value=.51;pr.inputs['Specular IOR Level'].default_value=.28;pr.inputs['Coat Weight'].default_value=0
 tex=m.node_tree.nodes.new('ShaderNodeTexImage');tex.image=img;m.node_tree.links.new(tex.outputs['Color'],pr.inputs['Base Color'])
 return m,path

def geom(sp,s,lod,mat):
 rows,rad,nu,nv,eye,line=Q.LOD[lod];L=s['L']
 if s.get('ray'):rows,rad=((46,36),(32,28),(23,20))[lod]
 elif s.get('eel'):rows,rad=((56,18),(40,14),(27,10))[lod]
 elif s.get('sturgeon'):rows,rad=((58,24),(38,18),(26,12))[lod]
 elif s.get('gar') or s.get('arowana') or sp=='ARAPAIMA':rows,rad=((35,16),(25,12),(17,10))[lod]
 m=RiverMesh(s,lod);m.body(rows,rad)
 if s.get('ray'):
  # Disk is a true closed, fused biological body/pectoral geometry.
  for side in (-1,1):
   n='Pectoral_R'if side>0 else'Pectoral_L';m.bind[n]=(Q.xyz(s,.27,side*.068,0),Q.xyz(s,.33,side*.26,0),'Spine_01')
  # Concealed ventral mouth/branchial lines only; no stinger or external eyes.
  for side in (-1,1):
   for j in range(4):
    t=.165+j*.025
    p=[Q.surface(s,t,(-.87 if side>0 else math.pi+.87)-(.235 if side>0 else -.235)*q,.0009)for q in (0,.25,.5,.75,1)]
    m.tube(p,L*.0009,4,Q.SW['seam'])
 else:
  for name,t0,t1,shape,sign in s['fins']:
   def low(u,t0=t0,t1=t1,sign=sign):return Q.surface(s,t0+(t1-t0)*u,sign*math.pi/2,-.002)
   def high(u,shape=shape):t,z=Q.poly(shape,u);return Q.xyz(s,t,.0013*math.sin(math.pi*u),z)
   bone=name if name in ('Dorsal','Anal')and not s.get('posteriorRibbon')else None
   n=nu+(18 if s.get('eel')else 9 if s.get('posteriorRibbon')else 3)
   m.sheet(low,high,n,nv,(0,1,0),.0009,bone,'Spine_02'if sign>0 else'Spine_03')
  if s['tail']:m.caudal(nu+12,nv)
  for side in (-1,1):
   a=-.38 if side>0 else math.pi+.38;p0,ext,fnlen,depth=s['pec'];w,h,b=Q.interp(s['profile'],p0);th=.043
   shape=[(p0,w*.82,-.022),(p0+fnlen*.42,w+ext*.74,depth*.56),(p0+fnlen*.80,w+ext,depth),(p0+fnlen,w+ext*.45,depth*.89),(p0+th,w*.80,-.037)]
   def low(u,p0=p0,a=a):return Q.surface(s,p0+th*u,a,-.0023)
   def high(u,shape=shape,side=side):t,y,z=Q.poly(shape,u);return Q.xyz(s,t,side*y,z)
   m.sheet(low,high,max(8,nu+2),nv,(0,0,1),.0010,'Pectoral_R'if side>0 else'Pectoral_L','Spine_01')
   if not s.get('eel'):
    pt,ex,ln=s['pelv'];w,h,b=Q.interp(s['profile'],pt);a=-1.1 if side>0 else math.pi+1.1
    sh=[(pt,w*.4,-b*.88),(pt+ln*.45,w+ex*.47,-b-.027),(pt+ln*.87,w*.70+ex*.43,-b-.030),(pt+.035,w*.48,-b*.81)]
    def low(u,pt=pt,a=a):return Q.surface(s,pt+.036*u,a,-.002)
    def high(u,sh=sh,side=side):t,y,z=Q.poly(sh,u);return Q.xyz(s,t,side*y,z)
    m.sheet(low,high,max(6,nu//2),max(2,nv-1),(0,0,1),.00085,'Pelvic_R'if side>0 else'Pelvic_L','Spine_02')
   m0,m1,zoff=s['mouth'];pp=[];nn=max(8,line*2)
   for j in range(nn):
    q=j/(nn-1);t=m0+(m1-m0)*q;bp=Q.interp(s['profile'],t)[2];arc=-math.asin(min(.79,abs(zoff)*(.50+.50*q)/max(.005,bp)))
    if s.get('arowana'):arc=-.13-.68*q
    if s.get('gar'):arc=-.20-.15*q
    if s.get('sturgeon'):arc=-1.10
    pp.append(Q.surface(s,t,arc if side>0 else math.pi-arc,.0007))
   m.tube(pp,L*(.00125 if not s.get('eel')else .00105),5 if lod==0 else 4,Q.SW['seam'])
   if s.get('arowana'):
    # Paired upward sensory chin barbels, small and seated to real jaw tip.
    p=Q.surface(s,.018,-.50 if side>0 else math.pi+.50,.0002);tip=p+Vector((L*.047,side*L*.013,L*.023));v=[p,p.lerp(tip,.48)+Vector((0,0,-.008*L)),tip];n=f'Barbel_{"R"if side>0 else"L"}_01';m.bind[n]=(p,tip,'Head');m.tube(v,L*.003,6 if lod==0 else 4,Q.SW['barbel'],True,n)
   if s.get('sturgeon'):
    # Four sensory barbels between ventral snout and underside mouth.
    for j in range(2):
     t=.104+.026*j;a=-.90-.28*j if side>0 else math.pi+.90+.28*j;p=Q.surface(s,t,a,.0002);tip=p+Vector((-L*.026,side*L*(.004+.006*j),-L*(.045+.009*j)));v=[p,p.lerp(tip,.45)+Vector((L*.004,0,0)),tip];n=f'Barbel_{"R"if side>0 else"L"}_{j+1:02}';m.bind[n]=(p,tip,'Head');m.tube(v,L*.003,6 if lod==0 else 4,Q.SW['barbel'],True,n)
  if s.get('sturgeon'):
   # Broad individually sculpted bony ridge anchors seat into the continuous
   # shell at the five rows; low-profile, natural asymmetry, never hardware.
   for ca in (math.pi*.5,.23,math.pi-.23,-.78,math.pi+.78):
    for j in range(8 if lod==0 else 7 if lod==1 else 5):
     t=.31+j*(.455/(7 if lod==0 else 6 if lod==1 else 4))
     m.scute(t,ca,.021,.125,.034,7 if lod==0 else 6 if lod==1 else 5,2 if lod==0 else 1)
 name=s['key']+(''if lod==0 else'_LOD'+str(lod));return m.create(name,mat),m
def main():
 ap=argparse.ArgumentParser();ap.add_argument('--species',default=','.join(SPEC));args=ap.parse_args(sys.argv[sys.argv.index('--')+1:] if '--'in sys.argv else[])
 for sp in args.species.split(','):
  s=SPEC[sp];o=ROOT/'models'/s['key'];o.mkdir(parents=True,exist_ok=True);rows=[]
  for lod in (0,1,2):
   bpy.ops.wm.read_factory_settings(use_empty=True);mat,tex=atlas(s,sp,o/'textures');obj,m=geom(sp,s,lod,mat);arm,actions=Q.rig(sp,s,obj,m)
   name=s['key']+(''if lod==0 else'_LOD'+str(lod));path=o/(name+'.glb');Q.select_export(obj,arm,path);stats=Q.parse_glb(path);C=np.array([v.co[:]for ob in obj for v in ob.data.vertices])
   stats.update(variant=name,restBounds={'min':C.min(axis=0).tolist(),'max':C.max(axis=0).tolist(),'dimensions':(C.max(axis=0)-C.min(axis=0)).tolist()},periods={a.name:dur/30 for a,dur in actions},integratedEyeApertures=[{'surfacePoint':p,'outwardNormal':n,'sharedBoundaryVertexCount':count}for p,n,count in m.boss_eye_markers],originalReference=s['source'],noPBRScaleTexture=True)
   assert stats['triangles']<20000 and stats['skins']==1 and len(stats['animations'])==7 and len(stats['integratedEyeApertures'])==2
   (o/(name+'_stats.json')).write_text(json.dumps(stats,indent=2)+'\n');rows.append(stats);print('ADVANCED_RIVER_ART',sp,lod,stats['triangles'],stats['bones'],stats['restBounds']['dimensions'],flush=True)
   if lod==0:bpy.ops.wm.save_as_mainfile(filepath=str(o/(name+'.blend')))
  (o/(s['key']+'_ArtistManifest.json')).write_text(json.dumps({'SourceOnly':True,'NativeStudioVerified':False,'ProposedSpeciesId':sp,'DisplayName':s['label'],'ReferenceTaxon':s['taxon'],'Reference':s['source'],'ArtistLengthStuds':s['L'],'CandidateEnvelopeRadiusNotGameplay':s['R'],'OriginalPigmentSHA256':hashlib.sha256(tex.read_bytes()).hexdigest(),'Variants':rows,'NoLiveCatalogSpawnLootPriceOrAuthority':True},indent=2)+'\n')
if __name__=='__main__':main()
