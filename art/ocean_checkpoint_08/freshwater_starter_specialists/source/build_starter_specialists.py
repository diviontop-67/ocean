#!/usr/bin/env python3
"""Five original starter-freshwater visual candidates; no gameplay IDs or balance.
Artist unit studs; forward +X, Blender +Z up, GLB +Y up. Reuses original tested
continuous integrated skull-eye patch, bone/skin export, and closed membrane
primitives from this project's exact frozen build_creatures.py.
All new species profiles, pigments, anatomy and fins below are independently authored.
"""
from pathlib import Path
import math,json,sys,hashlib,argparse
import bpy,numpy as np
from mathutils import Vector
sys.path.insert(0,str(Path(__file__).resolve().parent));import build_creatures as base
P=Path(__file__).resolve().parents[1];TAU=math.tau
sha=lambda p:hashlib.sha256(p.read_bytes()).hexdigest()
assert sha(Path(base.__file__))=='761a4506797774c85fdb32f37c723e3440c33babbc574ba6b84dbf30b0e30eb2'
# These are newly proposed visual-only asset keys, *not* deployed catalog IDs.
S={
 'GlassCatfish':dict(common='Glass Catfish',scientific='Kryptopterus vitreolus',key='Fish_GlassCatfish_A',L=2.9,R=.75,period=.66,head=.225,eye=(.135,.033,.027),gill=.218,mouth=(.008,.12,-.018),profile=[(0,.008,.010,.021),(.03,.029,.032,.037),(.08,.045,.052,.056),(.14,.053,.064,.061),(.19,.051,.061,.057),(.25,.046,.044,.061),(.35,.041,.044,.065),(.47,.036,.043,.056),(.58,.030,.037,.043),(.69,.023,.025,.031),(.78,.017,.020,.023),(.86,.011,.013,.015)],colors=((.34,.61,.70),(.72,.88,.88),(.77,.89,.82)),fin=(.48,.72,.78),finEnd=(.69,.91,.93),iris=(.64,.79,.55),wave=(3,6,10,15,21),finamp=8,tail=[(.86,.015),(.91,.065),(.975,.132),(1,.133),(.985,.087),(.927,.009),(.986,-.087),(1,-.131),(.978,-.133),(.915,-.07),(.86,-.015)],fins=[('Dorsal',.22,.295,[(.22,.050),(.242,.074),(.257,.057),(.295,.042)],1),('Anal',.255,.84,[(.255,-.059),(.29,-.105),(.39,-.109),(.50,-.095),(.62,-.081),(.72,-.060),(.84,-.020)],-1)],pec=(.24,.083,.14,-.073),pelv=(.32,.025,.065),source='Ng & Kottelat 2013, original type description: transparent trunk, nuchal depression, long maxillary barbels, extremely long anal fin. Original stylized semi-transparent pigment and visible internal axial silhouette.',url='https://pubmed.ncbi.nlm.nih.gov/26131513/'),
 'DwarfAnchorCatfish':dict(common='Anchor Catfish',scientific='Hara jerdoni (Erethistes jerdoni)',key='Fish_DwarfAnchorCatfish_A',L=1.9,R=.85,period=1.16,head=.32,eye=(.157,.031,.019),gill=.272,mouth=(.006,.108,-.016),profile=[(0,.022,.015,.022),(.035,.065,.034,.045),(.08,.112,.067,.047),(.15,.141,.084,.044),(.24,.148,.090,.039),(.31,.127,.100,.039),(.39,.108,.090,.037),(.50,.078,.072,.031),(.61,.053,.048,.024),(.72,.033,.029,.019),(.80,.021,.019,.016),(.85,.015,.014,.013)],colors=((.37,.20,.10),(.61,.36,.16),(.78,.61,.33)),fin=(.54,.29,.13),finEnd=(.86,.67,.37),iris=(.86,.59,.22),wave=(2.5,4.0,7.0,10.0,13.0),finamp=6,tail=[(.85,.014),(.90,.055),(.965,.113),(1,.122),(.991,.068),(.954,.005),(.994,-.066),(.989,-.108),(.949,-.097),(.893,-.046),(.85,-.013)],fins=[('Dorsal',.28,.505,[(.28,.093),(.318,.208),(.363,.195),(.414,.149),(.462,.109),(.505,.070)],1),('Anal',.57,.78,[(.57,-.025),(.62,-.080),(.69,-.073),(.74,-.041),(.78,-.018)],-1)],pec=(.26,.210,.31,-.023),pelv=(.49,.058,.10),source='Ng & Kottelat 2007 taxonomic review: very small river catfish, conspicuously long pectoral rays/spines, mottled chestnut, pale chevron body bar. Original stylized flattened broad triangular head and fin-girdle silhouette.',url='https://beta.biodiversitylibrary.org/partpdf/80400#page=14'),
 'HillstreamLoach':dict(common='Hillstream Loach',scientific='Sewellia lineolata',key='Fish_HillstreamLoach_A',L=2.5,R=1.05,period=1.25,head=.28,eye=(.142,.044,.025),gill=.225,mouth=(.007,.105,-.012),profile=[(0,.025,.009,.018),(.035,.079,.021,.023),(.075,.123,.047,.025),(.15,.159,.071,.028),(.23,.178,.085,.029),(.32,.167,.095,.030),(.42,.138,.079,.027),(.53,.104,.059,.025),(.64,.072,.039,.023),(.75,.033,.026,.017),(.84,.016,.014,.013)],colors=((.23,.17,.095),(.60,.48,.24),(.84,.77,.53)),fin=(.34,.27,.105),finEnd=(.87,.71,.28),iris=(.79,.69,.25),wave=(1.5,2.5,4.5,7.5,11),finamp=5,tail=[(.84,.014),(.89,.060),(.965,.107),(1,.110),(.993,.06),(.977,0),(.993,-.059),(1,-.109),(.961,-.105),(.89,-.058),(.84,-.013)],fins=[('Dorsal',.32,.57,[(.32,.088),(.355,.139),(.405,.146),(.47,.112),(.57,.052)],1),('Anal',.65,.80,[(.65,-.023),(.69,-.051),(.75,-.041),(.80,-.016)],-1)],pec=(.12,.13,.35,-.028),pelv=(.43,.11,.28),source='Georgia Aquarium actual morphology and Mekong River Commission fisheries reference: dorsoventral depression, very broad rounded paired fins, dark yellow reticulation. Original adhesive-disc-like contour, not an added ray body.',url='https://www.georgiaaquarium.org/animal/reticulated-hillstream-loach/'),
 'RanchuGoldfish':dict(common='Goldfish',scientific='Carassius auratus (Ranchu-inspired juvenile)',key='Fish_RanchuGoldfish_A',L=2.6,R=1.05,period=1.21,head=.31,eye=(.155,.053,.036),gill=.285,mouth=(.006,.105,-.030),profile=[(0,.023,.028,.033),(.027,.072,.068,.072),(.065,.112,.101,.109),(.12,.155,.137,.147),(.19,.183,.188,.201),(.28,.204,.224,.235),(.38,.207,.227,.244),(.48,.192,.206,.228),(.56,.154,.164,.190),(.63,.098,.103,.121),(.69,.052,.052,.066),(.735,.035,.032,.037)],colors=((.95,.84,.69),(.99,.93,.79),(.98,.90,.74)),fin=(.94,.44,.17),finEnd=(1.,.83,.53),iris=(.82,.52,.17),wave=(1.8,2.8,4.7,7.0,10.0),finamp=13,tail=[],fins=[('Anal',.56,.70,[(.56,-.17),(.60,-.202),(.65,-.151),(.70,-.053)],-1)],pec=(.29,.076,.17,-.175),pelv=(.45,.042,.105),source='Scientific Reports 2022, chordin and distinct dorsal-finless/twin-tail goldfish phenotypes; Aquaculture and Fisheries 2022 juvenile Ranchu dorsal development. Original warm cream/vermilion juvenile, full arched body, true paired flowing tail, no dorsal fin.',url='https://pmc.ncbi.nlm.nih.gov/articles/PMC9675773/'),
 'JuvenileKoi':dict(common='Koi',scientific='Cyprinus rubrofuscus (ornamental koi)',key='Fish_JuvenileKoi_A',L=3.0,R=.92,period=.89,head=.25,eye=(.129,.044,.031),gill=.242,mouth=(.009,.12,-.028),profile=[(0,.015,.012,.024),(.03,.054,.041,.058),(.08,.084,.070,.087),(.15,.106,.103,.102),(.23,.125,.132,.110),(.34,.133,.149,.127),(.45,.125,.140,.123),(.55,.103,.113,.104),(.65,.072,.076,.073),(.75,.042,.042,.040),(.83,.021,.023,.020)],colors=((.88,.90,.84),(.99,.95,.83),(.96,.88,.72)),fin=(.91,.88,.73),finEnd=(.87,.92,.87),iris=(.69,.41,.15),wave=(4,6,9,12,17),finamp=9,tail=[(.83,.021),(.89,.078),(.956,.149),(1,.163),(.989,.098),(.945,.02),(.987,-.095),(1,-.155),(.953,-.147),(.886,-.077),(.83,-.018)],fins=[('Dorsal',.30,.72,[(.30,.143),(.343,.221),(.388,.210),(.46,.175),(.54,.138),(.63,.101),(.72,.054)],1),('Anal',.62,.79,[(.62,-.080),(.662,-.115),(.718,-.092),(.79,-.031)],-1)],pec=(.255,.073,.19,-.126),pelv=(.455,.042,.108),source='USGS Koi species profile: ornamental carp with bright gold/orange/white/black patterns, deep spindle body, paired mouth barbels and dorsal spine. Original asymmetrical red/black/cream juvenile sanke-inspired pigmentation.',url='https://nas.er.usgs.gov/Queries/FactSheet.aspx?SpeciesID=3294')}

# Real original compact BASE COLOR texture only. No PBR/normal/metallic maps,
# no sourced image pixels. The glass species alone has genuine alpha in the
# trunk and translucent fins; head, eyes, skin-edge accents and core stay legible.
def atlas(s,key,out,res=512):
 yy,xx=np.mgrid[0:res,0:res].astype('float32');U=(xx+.5)/res;V=(yy+.5)/res;t=np.clip((U-.025)/.69,0,1);f=np.clip((V-.025)/.95,0,1);ang=f*TAU-math.pi*.5;top=np.sin(ang);side=np.cos(ang);A=np.ones((res,res),np.float32);smooth=base.smooth;mix=base.mix
 rgb=mix(np.tile(s['colors'][2],(res,res,1)),np.asarray(s['colors'][1]),smooth(top,-.68,-.33));rgb=mix(rgb,np.asarray(s['colors'][0]),smooth(top,.55,.8));
 def ellipse(cx,cy,rx,ry,bend=0):
  q=((t-cx-.010*np.sin(ang*5+cx*19)-bend*top)/rx)**2+((top-cy-.045*np.sin(t*28+cx*6))/ry)**2;return 1-smooth(q,.82,1.09)
 # Gill line is a slender natural cheek mark, not a separate raised ring.
 qg=np.clip((np.arcsin(top)+.96)/1.96,0,1);gt=s['gill']-.023+.051*np.maximum(0,np.sin(qg*math.pi))**1.25-.006*np.cos(qg*math.pi);gill=np.exp(-((t-gt)/.0038)**2)*smooth(qg,0,.12)*(1-smooth(qg,.85,1));rgb*=1-.14*gill[...,None]
 if key=='GlassCatfish':
  # restrained silver-lilac edge, transparent muscular region, soft opaque
  # head/anterior organ core. Faint blue spine line keeps gameplay readability.
  alpha=.27+.34*smooth(np.abs(top),.60,.96);A=np.where(t<.22,1.,alpha);A=mix(A[...,None],np.ones(1),1-smooth(t,.22,.31))[...,0]
  A=np.maximum(A,.14+.54*np.exp(-((top-.77)/.14)**2));A=np.maximum(A,.18+.32*np.exp(-((top+.72)/.17)**2));
  silverline=np.exp(-((top-.09-.035*np.sin(t*17))/.09)**2);rgb=mix(rgb,np.asarray([.72,.91,.96]),silverline*.55);rgb=mix(rgb,np.asarray([.62,.60,.73]),ellipse(.175,-.39,.095,.35)*.52)
 elif key=='DwarfAnchorCatfish':
  # Chestnut irregular blotches and pale chevrons. No scaled-up Corydoras.
  q=.61*np.sin(t*78+2.3*np.sin(ang*9))+.34*np.sin(t*153+ang*11)+.15*np.sin(t*233-ang*17)
  rgb=mix(rgb,np.asarray([.23,.095,.044]),smooth(q,.12,.61)*.87*smooth(top,-.82,-.49));
  bands=np.zeros_like(t)
  for c,w,bend in ((.46,.025,.045),(.76,.042,-.022)):
   d=abs(t-c-bend*np.abs(top-.12)-.009*np.sin(ang*4));bands=np.maximum(bands,1-smooth(d,w*.75,w))
  rgb=mix(rgb,np.asarray([.87,.68,.36]),bands*.83)
 elif key=='HillstreamLoach':
  # Real reticulate yellow/black markings. Procedural curved net pigment,
  # flat at the skin surface, not geometry studs.
  a=t*TAU*7.8+.75*np.sin(ang*6)+.44*np.sin(t*TAU*5);b=ang*6.5+.9*np.sin(t*TAU*5.9);q=np.maximum(np.exp(-(np.sin(a)/.32)**2),np.exp(-(np.sin(b)/.32)**2));dark=smooth(q,.32,.73)*smooth(top,-.55,-.18);rgb=mix(rgb,np.asarray([.19,.12,.065]),dark*.93);rgb=mix(rgb,np.asarray([.95,.77,.28]),(1-dark)*smooth(top,-.05,.35)*.55)
 elif key=='RanchuGoldfish':
  # Large irregular vermilion patches on predominantly cream goldfish, not
  # Pebblefin's orange/teal. Head top cap and shoulder; asymmetric side.
  mask=np.maximum.reduce([ellipse(.12,.55,.22,.78,.022),ellipse(.42,.62,.20,.69,.018)*smooth(side,-.8,-.1),ellipse(.53,-.34,.15,.59,-.035)*smooth(-side,-.6,.4),ellipse(.69,.19,.11,.55,.025)])
  rgb=mix(rgb,np.asarray([.94,.28,.045]),mask*.99);rgb=mix(rgb,np.asarray([.99,.56,.12]),mask*(1-smooth(top,-.29,.50))*.38)
 elif key=='JuvenileKoi':
  # Distinct broad irregular dorsal red islands with a few smaller charcoal
  # saddle patches. Leave long stretches of white visible on both sides.
  red=np.maximum.reduce([ellipse(.14,.51,.115,.66,.03),ellipse(.35,.60,.115,.76,-.03)*smooth(side,-.7,-.18),ellipse(.51,.35,.145,.80,.017)*smooth(-side,-.56,-.12),ellipse(.72,.55,.09,.64,.02)])
  black=np.maximum.reduce([ellipse(.255,-.09,.055,.36,.02)*smooth(side,-.6,0),ellipse(.46,.66,.055,.42,-.022),ellipse(.62,-.15,.065,.48,-.027)*smooth(-side,-.5,.2),ellipse(.794,.48,.039,.36,.012)])
  rgb=mix(rgb,np.asarray([.94,.245,.07]),red*.99);rgb=mix(rgb,np.asarray([.065,.090,.105]),black*.99)
 # Fin atlas deliberate material/pigment rays with subtle soft boundaries.
 fu=np.clip((U-.745)/.23,0,1);fv=np.clip((V-.025)/.48,0,1);fin=mix(np.tile(s['fin'],(res,res,1)),np.asarray(s['finEnd']),smooth(fv,.08,.93)*.92);rays=(.5+.5*np.cos(TAU*(fu*13+.045*np.sin(fv*4))))**8
 fin=mix(fin,np.asarray(s['finEnd']),rays*.25*smooth(fv,.13,.7))
 if key in ('DwarfAnchorCatfish','HillstreamLoach'):
  rings=np.zeros_like(fv)
  for ct in (.35,.71,.91):rings=np.maximum(rings,1-smooth(abs(fv-ct-.024*np.sin(fu*13)),.024,.048))
  fin=mix(fin,np.asarray([.19,.10,.045]),rings*.86)
 if key=='JuvenileKoi':fin=mix(fin,np.asarray([.97,.72,.44]),smooth(fv,.18,.6)*.15);fin=mix(fin,np.asarray([.97,.95,.87]),smooth(fv,.80,.99)*.8)
 if key=='RanchuGoldfish': fin=mix(fin,np.asarray([1.,.94,.78]),smooth(fv,.42,.87)*.87)
 mask=(U>.735)&(V<.517);rgb=np.where(mask[...,None],fin,rgb);A=np.where(mask,.44+.25*rays if key=='GlassCatfish' else 1.,A)
 # Constant atlas ocular patch; pupil/specular highlights occupy the actual
 # topologically stitched dome (no disconnected eye geometry).
 eu=(U-.858)/.102;ev=(V-.639)/.102;er=np.sqrt(eu*eu+ev*ev);iris=np.asarray(s['iris']);eye=np.tile(iris,(res,res,1));eye=mix(eye,np.asarray([.014,.023,.031]),1-smooth(er,.65,.71));eye=mix(eye,np.asarray([.088,.10,.095]),smooth(er,.91,1.));shine=np.exp(-((eu+.27)/.17)**2-((ev-.30)/.14)**2);shine2=np.exp(-((eu-.22)/.07)**2-((ev+.15)/.06)**2);eye=mix(eye,np.asarray([.98,.995,1.]),np.clip(shine*.94+shine2*.58,0,1));em=(U>.738)&(V>=.517)&(V<.752);rgb=np.where(em[...,None],eye,rgb);A=np.where(em,1.,A)
 # Swatches for real attached whiskers, mouth and internal glass core.
 pm=(U>.735)&(V>=.752)&(V<.90);rgb=np.where(pm[...,None],np.asarray([.81,.86,.87] if key=='GlassCatfish' else s['colors'][0]),rgb);A=np.where(pm,1.,A)
 sw={'seam':(.20,.19,.16),'lip':s['colors'][2],'barbel':(.76,.85,.84) if key=='GlassCatfish' else s['colors'][2],'dark':(.065,.073,.080)}
 for name,(u,v) in base.SW.items():
  m=(abs(U-u)<.027)&(V>=.905);rgb[m]=sw[name];A[m]=1.
 out.mkdir(parents=True,exist_ok=True);path=out/(s['key']+'_BaseColor.png');base.png(path,np.dstack((rgb,A)) if key=='GlassCatfish' else rgb)
 return path

def material(s,key,path):
 m=bpy.data.materials.new(s['key']+'_OriginalColor');m.use_nodes=True;p=m.node_tree.nodes.get('Principled BSDF');p.inputs['Roughness'].default_value=.43 if key=='GlassCatfish' else .56;p.inputs['Metallic'].default_value=0;p.inputs['Specular IOR Level'].default_value=.24;n=m.node_tree.nodes.new('ShaderNodeTexImage');n.image=bpy.data.images.load(str(path));n.image.colorspace_settings.name='sRGB';n.image.pack();m.node_tree.links.new(n.outputs['Color'],p.inputs['Base Color'])
 if key=='GlassCatfish':m.node_tree.links.new(n.outputs['Alpha'],p.inputs['Alpha']);m.surface_render_method='DITHERED'
 return m

def geom(s,key,lod,mat):
 # Near/far have same actual body/tail outline but fewer intermediate rings.
 # Use extra anterior samples for truly small embedded eyes and extremities.
 rows,rad,nu,nv= [(32,18,16,4),(23,14,11,3),(16,10,8,2)][lod];L=s['L'];m=base.ArtMesh(s,lod);m.body(rows,rad);X=lambda t,y,z:base.xyz(s,t,y,z)
 for name,t0,t1,shape,sign in s['fins']:
  def b(u,t0=t0,t1=t1,sign=sign):return base.surface(s,t0+(t1-t0)*u,sign*math.pi/2,-.0044)
  def a(u,shape=shape):t,z=base.poly(shape,u);return X(t,0,z)
  m.sheet(b,a,nu+(5 if key=='GlassCatfish'and name=='Anal'else 0),nv,(0,1,0),.0013,name,'Spine_02'if name=='Dorsal'else 'Spine_03')
 if key=='RanchuGoldfish':
  # Genuine divergent lateral paired caudal fans arise from the actual narrow
  # peduncle, with upper/lower lobes and a soft flowing center notch. Each a
  # closed weighted membrane; preserve two real lobes at every LOD.
  for side in [-1,1]:
   shape=[(.724,side*.023,.034),(.785,side*.085,.102),(.873,side*.177,.151),(.954,side*.226,.137),(.992,side*.229,.088),(.961,side*.188,.013),(.984,side*.228,-.058),(1.,side*.214,-.138),(.947,side*.173,-.159),(.840,side*.10,-.112),(.739,side*.023,-.035)]
   def rb(u,side=side):return X(.725-.010*math.sin(math.pi*u),side*.012,.030*(1-2*u))
   def ro(u,shape=shape):t,y,z=base.poly(shape,u);return X(t,y,z)
   m.sheet(rb,ro,nu+5,nv,(0,1,0),.00145)
 else:m.caudal(nu+8,nv)
 for side in [-1,1]:
  # Different profile per species, not general default fins transplanted.
  p0,ext,ln,depth=s['pec'];w,h,b=base.interp(s['profile'],p0);a0=-.32 if side>0 else math.pi+.32
  if key=='HillstreamLoach':
   a0=-.66 if side>0 else math.pi+.66
   shape=[(.097,.109,-.014),(.133,.212,-.032),(.203,.295,-.047),(.278,.325,-.052),(.365,.308,-.051),(.447,.247,-.043),(.494,.160,-.033),(.411,.104,-.022)]
   pspan=.23
  elif key=='DwarfAnchorCatfish':
   shape=[(.252,.119,-.016),(.300,.255,-.029),(.377,.367,-.030),(.491,.368,-.028),(.545,.324,-.015),(.493,.218,-.028),(.453,.139,-.030),(.328,.101,-.024)];pspan=.10
  else:
   shape=[(p0,w*.80,-.026),(p0+ln*.41,w+ext*.73,depth*.62),(p0+ln*.76,w+ext,depth),(p0+ln,w+ext*.42,depth*.94),(p0+.055,w*.80,-.039)];pspan=.055
  def pb(u):return base.surface(s,p0+pspan*u,a0,-.004)
  def po(u):t,y,z=base.poly(shape,u);return X(t,side*y,z)
  pect='Pectoral_R'if side>0 else 'Pectoral_L';m.sheet(pb,po,max(9,nu+3 if key in ('HillstreamLoach','DwarfAnchorCatfish')else nu-2),nv,(0,0,1),.00135,pect,'Spine_01')
  pt,ext0,ln=s['pelv'];w,h,b=base.interp(s['profile'],pt);a0=-1.04 if side>0 else math.pi+1.04
  if key=='HillstreamLoach':
   # Posterior overlapping wide paired fans preserve the suction-like four
   # lobe outline with spinal connection and actual distinct pelvic bones.
   shape=[(.396,.103,-.025),(.439,.221,-.043),(.505,.283,-.053),(.584,.275,-.052),(.659,.226,-.043),(.728,.126,-.029),(.746,.054,-.019),(.597,.062,-.03)];span=.22
  else:
   shape=[(pt,w*.42,-b*.86),(pt+ln*.42,w+ext0*.55,-b-.039),(pt+ln*.88,w*.68+ext0*.45,-b-.047),(pt+.042,w*.43,-b*.82)];span=.048
  def vb(u):return base.surface(s,pt+span*u,a0,-.003)
  def vo(u):t,y,z=base.poly(shape,u);return X(t,side*y,z)
  nm='Pelvic_R'if side>0 else 'Pelvic_L';m.sheet(vb,vo,max(8,nu if key=='HillstreamLoach'else nu//2),max(2,nv),(0,0,1),.0013,nm,'Spine_02')
  # Real fine paired mouth line (skin anchored, no overlaid eyebrow).
  p0,p1,zz=s['mouth'];pts=[]
  for i in range(8 if lod==0 else 6):
   q=i/(7 if lod==0 else 5);t=p0+(p1-p0)*q;bd=base.interp(s['profile'],t)[2];a=-math.asin(min(.81,abs(zz)*(.53+.47*q)/max(.005,bd)));pts.append(base.surface(s,t,a if side>0 else math.pi-a,.0007))
  m.tube(pts,L*.0017,5 if lod==0 else 4,base.SW['seam'])
  # Maxillary barbels genuinely rooted; distinct length / number per actual
  # morphological family. No modeled protruding eye caps or detached whiskers.
  count=1 if key=='GlassCatfish'else 2 if key in ('DwarfAnchorCatfish','JuvenileKoi')else 0
  for idx in range(count):
   t=.033+idx*.031;ang=-.48-.28*idx if side>0 else math.pi+.48+.28*idx;p=base.surface(s,t,ang,-.0009)
   if key=='GlassCatfish':rel=[(0,0,0),(-.040,.081,-.01),(-.175,.143,-.038),(-.330,.167,-.051),(-.487,.155,-.063)];radius=.0041
   elif key=='DwarfAnchorCatfish':
    rel=[(0,0,0),(-.012,.045,-.011),(-.062,.101,-.028),(-.124,.128,-.039),(-.178,.117,-.043)] if idx==0 else [(0,0,0),(.01,.034,-.026),(-.026,.065,-.050),(-.062,.083,-.060)];radius=.0045 if idx==0 else .0034
   else:rel=[(0,0,0),(.005,.023,-.019),(-.014,.042,-.033),(-.035,.050,-.041)]if idx==0 else[(0,0,0),(-.011,.022,-.018),(-.039,.037,-.026),(-.057,.042,-.030)];radius=.0039
   path=[p+Vector((a*L,side*b*L,c*L))for a,b,c in rel];bone=f'Barbel_{"R" if side>0 else "L"}_{idx+1:02d}';m.bind[bone]=(p,path[2],'Head');m.tube(path,L*radius,6 if lod==0 else 5 if lod==1 else 4,base.SW['barbel'],True,bone)
 # Physical visible internal axial silhouette on genuinely alpha glass trunk.
 # These are closed weighted tubes inside actual flesh, not floating objects
 # outside the silhouette or separate cosmetic MeshParts.
 if key=='GlassCatfish':
  m.tube([X(t,0,.015)for t in np.linspace(.22,.83,14 if lod==0 else 9 if lod==1 else 6)],L*.0052,6 if lod==0 else 5 if lod==1 else 4,base.plateuv(.55,.52))
  for ct in np.linspace(.285,.70,11 if lod==0 else 7 if lod==1 else 4):
   w,h,b=base.interp(s['profile'],float(ct));
   for side in (-1,1):
    path=[X(ct,0,.014),X(ct+.012,side*w*.46,-b*.16),X(ct+.025,side*w*.43,-b*.53)];m.tube(path,L*.0019,4,base.plateuv(.52,.51),True)
 if key=='DwarfAnchorCatfish':
  # Actual small raised organic flank ridge and adipose membrane, not a
  # metallic armor model or exaggerated spines.
  def ab(u):return base.surface(s,.61+.12*u,math.pi/2,-.002)
  def ao(u):t,z=base.poly([(.61,.048),(.635,.081),(.672,.067),(.73,.029)],u);return X(t,0,z)
  m.sheet(ab,ao,8 if lod==0 else 6 if lod==1 else 4,2,(0,1,0),.0012)
 name=s['key']+('' if lod==0 else '_LOD'+str(lod));obj=m.create(name,mat)
 return obj,m

def main():
 ap=argparse.ArgumentParser();ap.add_argument('--species',default=','.join(S));ap.add_argument('--lod',type=int,default=-1);args=ap.parse_args(sys.argv[sys.argv.index('--')+1:] if '--' in sys.argv else [])
 for key in args.species.split(','):
  s=S[key];d=P/'models'/s['key'];d.mkdir(parents=True,exist_ok=True);res=[]
  for lod in ([0,1,2]if args.lod<0 else [args.lod]):
   bpy.ops.wm.read_factory_settings(use_empty=True);a=atlas(s,key,d);mat=material(s,key,a);obj,m=geom(s,key,lod,mat);arm,actions=base.rig(key,s,obj,m)
   name=s['key']+(''if lod==0 else '_LOD'+str(lod));glb=d/(name+'.glb');base.select_export(obj,arm,glb);stats=base.parse_glb(glb);coords=np.array([v.co[:]for leaf in obj for v in leaf.data.vertices]);stats.update({'variant':name,'restBounds':{'min':coords.min(axis=0).tolist(),'max':coords.max(axis=0).tolist(),'dimensions':(coords.max(axis=0)-coords.min(axis=0)).tolist()},'periods':{act.name:dur/30 for act,dur in actions},'sourceMethod':s['source'],'integratedEyeApertures':[{'surfacePoint':p,'outwardNormal':n,'sharedBoundaryVertexCount':count}for p,n,count in m.boss_eye_markers],'AuthenticSourceBaseColorSHA256':sha(a),'authoritativeGameplayId':None,'NativeRobloxAssetId':None})
   assert stats['triangles']<20000
   (d/(name+'_stats.json')).write_text(json.dumps(stats,indent=2));res.append(stats);print('SPECIALIST_FISH',key,lod,stats['triangles'],stats['bones'],stats['restBounds']['dimensions'],flush=True)
   if lod==0:bpy.ops.wm.save_as_mainfile(filepath=str(d/(name+'.blend')),compress=True)
  if len(res)==3:(d/(s['key']+'_manifest.json')).write_text(json.dumps({'SourceVisualKey':s['key'],'CommonName':s['common'],'ScientificReference':s['scientific'],'SourceReferenceURL':s['url'],'Morphology':s['source'],'ReferenceUsed':'anatomy only; no borrowed image or mesh','Axis':'Blender +X nose +Z up; GLB +X nose +Y up','ProposedArtistLengthStuds':s['L'],'NoGameplaySchemaChange':True,'NoNativeAssetIds':True,'Variants':res},indent=2))
if __name__=='__main__':main()
