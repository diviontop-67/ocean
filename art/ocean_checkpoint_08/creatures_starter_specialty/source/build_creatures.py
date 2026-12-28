#!/usr/bin/env python3
"""Six real freshwater morphology studies, original stylized geometry and atlas.
Uses our cleared authored V12 integrated-eye surface/weighted fin and rig utility.
No linked mesh, external media, creature catalogue, gameplay/stat or spawn change.
Blender X nose/Z up. glTF +X nose/+Y up. All source-only game-stud candidates."""
import bpy, math, sys, json, argparse, hashlib
from pathlib import Path
import numpy as np
from mathutils import Vector
sys.path.insert(0,str(Path(__file__).resolve().parent))
import procedural_core as C
ROOT=Path(__file__).resolve().parents[1]
def spec(key,scientific,L,R,period,profile,eye,gill,colors,fin,finEnd,iris,tail,fins,pec,pelv,wave,finamp,source,**k):
 return dict(key='Fish_'+key+'_A',scientific=scientific,L=L,R=R,period=period,profile=profile,eye=eye,gill=gill,head=gill-.02,mouth=k.pop('mouth',(.007,.065,-.009)),colors=colors,fin=fin,finEnd=finEnd,iris=iris,tail=tail,fins=fins,pec=pec,pelv=pelv,wave=wave,finamp=finamp,source=source,**k)
# station, lateral width, dorsal height, ventral depth. Fins authored as distinct
# explicit envelopes. Unit ratios are visual art, not zoological scale or stats.
SPEC={
'PEAPUFFER':spec('PeaPuffer','Carinotetraodon travancoricus',2.45,1.06,.68,
[(0,.020,.028,.022),(.035,.098,.064,.060),(.08,.148,.105,.120),(.15,.185,.164,.182),(.23,.215,.201,.211),(.33,.222,.224,.233),(.43,.209,.214,.225),(.54,.175,.173,.192),(.64,.117,.105,.130),(.73,.050,.058,.063),(.805,.025,.038,.038)],
(.155,.064,.053),.265,((.43,.46,.10),(.75,.74,.24),(.97,.91,.60)),(.43,.52,.19),(.80,.74,.31),(.85,.53,.12),
[(.800,.034),(.855,.078),(.920,.126),(.968,.119),(.995,.066),(1,0),(.995,-.067),(.970,-.112),(.917,-.122),(.853,-.075),(.8,-.034)],
[('Dorsal',.56,.76,[(.56,.165),(.59,.216),(.645,.245),(.696,.211),(.735,.153),(.76,.057)],1),('Anal',.57,.76,[(.57,-.178),(.61,-.217),(.66,-.237),(.71,-.169),(.76,-.057)],-1)],
[(.267,.169,-.038),(.285,.282,-.096),(.335,.328,-.114),(.386,.291,-.100),(.423,.239,-.063),(.32,.178,-.030)],
None,(1.7,2.8,4.2,9,13),18,'Pea puffer (FishBase 25293; IUCN-linked freshwater dwarf puffer study PMID39344425); globular yellow-olive body, true absent pelvic fins, rear dorsal/anal and rounded caudal.',style='puffer'),
'BUTTERFLYFISH':spec('FreshwaterButterflyfish','Pantodon buchholzi',2.80,1.40,.88,
[(0,.018,.027,.014),(.025,.058,.053,.035),(.075,.101,.080,.052),(.13,.132,.102,.065),(.23,.153,.108,.083),(.34,.148,.100,.092),(.45,.121,.084,.081),(.56,.084,.057,.059),(.66,.055,.040,.040),(.76,.033,.024,.026),(.835,.019,.019,.018)],
(.115,.049,.036),.235,((.245,.232,.129),(.54,.47,.29),(.84,.79,.59)),(.37,.31,.29),(.64,.40,.43),(.66,.47,.21),
[(.832,.019),(.869,.095),(.914,.162),(.954,.163),(.981,.118),(.99,.056),(1,0),(.989,-.069),(.96,-.128),(.917,-.144),(.869,-.092),(.832,-.019)],
[('Dorsal',.62,.81,[(.62,.052),(.665,.126),(.713,.142),(.765,.120),(.81,.022)],1),('Anal',.53,.80,[(.53,-.063),(.59,-.128),(.657,-.162),(.715,-.129),(.80,-.022)],-1)],
[(.235,.13,-.016),(.253,.29,-.031),(.295,.445,-.060),(.388,.470,-.096),(.486,.423,-.103),(.56,.294,-.090),(.51,.191,-.069),(.318,.133,-.020)],
('filaments',.314,.15,.36,-.245,4),(1.5,3,5,12,16),15,'Georgia Aquarium African Butterfly, anatomy PMC3049028 and FishBase; dorsoventrally compressed surface feeder, upward-oriented mouth, enormous butterfly pectoral fins and four distinct long pelvic rays each side.',style='butterfly',mouth=(.006,.125,-.005)),
'PENCILFISH':spec('DwarfPencilfish','Nannostomus marginatus',2.82,.55,.56,
[(0,.007,.008,.011),(.035,.026,.022,.023),(.09,.041,.038,.040),(.17,.045,.052,.052),(.27,.052,.060,.065),(.39,.058,.064,.066),(.50,.055,.056,.057),(.62,.042,.041,.043),(.73,.028,.031,.031),(.84,.016,.021,.021),(.885,.013,.017,.017)],
(.122,.015,.025),.215,((.49,.38,.17),(.86,.72,.39),(.95,.88,.68)),(.69,.43,.26),(.90,.07,.11),(.70,.34,.09),
[(.883,.017),(.915,.068),(.955,.094),(.992,.078),(1,.042),(.976,0),(1,-.046),(.992,-.079),(.956,-.09),(.914,-.066),(.883,-.017)],
[('Dorsal',.40,.64,[(.40,.064),(.445,.115),(.485,.133),(.54,.110),(.64,.040)],1),('Anal',.58,.77,[(.58,-.045),(.62,-.082),(.67,-.089),(.77,-.027)],-1)],
[(.218,.041,-.022),(.26,.095,-.045),(.337,.110,-.069),(.36,.066,-.040),(.267,.042,-.021)],
('compact',.48,.040,.066,-.089,1),(3,5,7,15,22),8,'FishBase 11919 / Taiwan Fish Database / Weitzman 1966; small Nannostomus with three longitudinal dark stripes, compact dorsal, reddish fins, blunt mouth rather than a dagger beak.',style='pencil'),
'PEACOCKGUDGEON':spec('PeacockGudgeon','Tateurndina ocellicauda',2.82,.77,.72,
[(0,.022,.024,.030),(.035,.087,.044,.054),(.09,.115,.064,.075),(.17,.128,.092,.099),(.25,.120,.108,.106),(.35,.097,.107,.100),(.46,.089,.096,.095),(.60,.068,.070,.070),(.72,.044,.049,.050),(.84,.024,.025,.027),(.868,.021,.026,.026)],
(.136,.035,.035),.265,((.16,.34,.44),(.25,.68,.73),(.84,.89,.66)),(.29,.40,.50),(.96,.75,.15),(.91,.45,.12),
[(.867,.026),(.905,.071),(.935,.118),(.973,.129),(1,.095),(1,0),(1,-.089),(.971,-.128),(.933,-.119),(.905,-.073),(.867,-.026)],
[('Dorsal',.30,.48,[(.30,.100),(.328,.145),(.36,.184),(.397,.163),(.438,.133),(.48,.087)],1),('Dorsal',.535,.80,[(.535,.079),(.57,.159),(.62,.167),(.685,.136),(.745,.087),(.80,.040)],1),('Anal',.52,.80,[(.52,-.088),(.56,-.144),(.62,-.153),(.7,-.129),(.80,-.031)],-1)],
[(.272,.102,-.03),(.285,.167,-.075),(.346,.235,-.103),(.41,.196,-.10),(.45,.119,-.05),(.325,.097,-.025)],
('compact',.315,.083,.16,-.157,1),(2.6,4,7,13,17),11,'FishBase Tateurndina ocellicauda and ANGFA species history, aquarium curator color record; two visibly separated dorsals, large blunt head, red bars, tail-base ocellus, rounded yellow-edged fin.',style='gudgeon'),
'SPARKLINGGOURAMI':spec('SparklingGourami','Trichopsis pumila',2.80,.92,.83,
[(0,.009,.012,.018),(.035,.033,.036,.045),(.09,.045,.057,.068),(.16,.058,.079,.088),(.23,.071,.097,.115),(.34,.091,.124,.139),(.45,.089,.125,.141),(.56,.073,.105,.124),(.67,.049,.074,.080),(.78,.028,.039,.043),(.855,.018,.021,.021)],
(.145,.037,.034),.25,((.31,.225,.17),(.61,.43,.31),(.84,.70,.53)),(.44,.30,.36),(.79,.21,.25),(.46,.74,.77),
[(.854,.021),(.885,.077),(.93,.142),(.97,.156),(1,.105),(1,0),(1,-.113),(.969,-.157),(.929,-.137),(.885,-.076),(.854,-.021)],
[('Dorsal',.44,.82,[(.44,.119),(.475,.186),(.525,.195),(.61,.181),(.70,.135),(.78,.097),(.82,.028)],1),('Anal',.25,.82,[(.25,-.122),(.32,-.174),(.44,-.208),(.545,-.214),(.653,-.181),(.745,-.122),(.82,-.033)],-1)],
[(.26,.068,-.030),(.29,.136,-.055),(.355,.172,-.085),(.398,.119,-.088),(.32,.067,-.033)],
('filaments',.247,.083,.31,-.235,1),(1.8,3.6,6.0,11.5,16),10,'FishBase 12082; Trichopsis pumila, tiny narrow bronze labyrinth fish, iridescent irregular turquoise flecks, long anal mantle, extended pelvic sensory rays; distinct from honey gourami.',style='gourami'),
'BLACKSKIRTTETRA':spec('BlackSkirtTetra','Gymnocorymbus ternetzi',2.80,1.14,.71,
[(0,.013,.013,.027),(.028,.037,.040,.051),(.077,.050,.083,.094),(.14,.072,.130,.145),(.22,.085,.203,.212),(.32,.087,.225,.241),(.43,.080,.205,.233),(.54,.069,.167,.190),(.65,.045,.110,.127),(.76,.026,.058,.071),(.83,.016,.027,.032)],
(.142,.053,.036),.265,((.25,.31,.35),(.69,.75,.74),(.94,.93,.83)),(.13,.16,.19),(.035,.047,.062),(.70,.52,.22),
[(.828,.027),(.875,.101),(.928,.160),(.979,.174),(1,.153),(.982,.084),(.929,0),(.982,-.083),(1,-.154),(.979,-.174),(.928,-.159),(.875,-.101),(.828,-.03)],
[('Dorsal',.26,.66,[(.26,.211),(.30,.308),(.36,.365),(.41,.31),(.50,.225),(.59,.156),(.66,.106)],1),('Dorsal',.696,.79,[(.696,.085),(.721,.117),(.745,.105),(.79,.036)],1),('Anal',.33,.82,[(.33,-.235),(.39,-.332),(.46,-.350),(.54,-.338),(.62,-.282),(.72,-.184),(.79,-.090),(.82,-.033)],-1)],
[(.278,.075,-.053),(.322,.134,-.083),(.395,.171,-.143),(.446,.121,-.151),(.341,.075,-.055)],
('compact',.36,.052,.105,-.297,1),(2.7,4,6,10,18),8,'FishBase Gymnocorymbus ternetzi; primary study PMID15220394 two black post-opercular bars, deep compressed charcoal/silver flank with distinct long dark anal skirt and small adipose fin.',style='tetra')
}
def atlas(s,folder,res=512):
 # Original clean color artwork; no normal/noise texture or photoreal PBR.
 # Broad curved color bands, stylized scales only if appropriate to species.
 yy,xx=np.mgrid[0:res,0:res].astype(np.float32); U=(xx+.5)/res; V=(yy+.5)/res
 t=np.clip((U-.025)/.69,0,1); a=((V-.025)/.95)*math.tau-math.pi*.5
 z=np.sin(a);side=np.abs(np.cos(a));sm=C.smooth;mx=C.mix
 dorsal,flank,belly=map(np.array,s['colors']);rgb=mx(np.broadcast_to(belly,(res,res,3)),flank,sm(z,-.58,-.30));rgb=mx(rgb,dorsal,sm(z,.37,.83))
 def spot(cx,cy,rx,ry):return 1-sm(((t-cx)/rx)**2+((z-cy)/ry)**2,.67,1.20)
 def band(y,w):return 1-sm(abs((z-y)/w),.66,1.22)
 def bar(c,w,curve=0):return 1-sm(abs((t-c-curve*z)/w),.64,1.15)
 style=s['style'];gate=sm(t,.18,.24)*(1-sm(t,.81,.90));mark=np.zeros_like(t)
 if style=='puffer':
  for i,(cx,cy,rx,ry) in enumerate([(.19,.58,.047,.15),(.285,.38,.041,.16),(.35,.70,.050,.16),(.43,.12,.063,.19),(.47,.57,.044,.22),(.55,.34,.049,.17),(.62,.66,.043,.19),(.70,.12,.036,.16),(.67,-.12,.039,.10),(.32,-.15,.04,.15),(.235,-.24,.034,.09),(.51,-.24,.042,.11),(.36,.03,.026,.11),(.53,.84,.032,.11),(.76,.35,.02,.12)]):
   q=spot(cx,cy,rx,ry);rgb=mx(rgb,(.205,.239,.078) if i%4 else (.35,.30,.075),q*.96)
  rgb=mx(rgb,(.95,.85,.35),spot(.10,-.28,.14,.20)*.28)
 elif style=='butterfly':
  for i,c in enumerate([.22,.31,.395,.51,.61,.71,.79]):
   rgb=mx(rgb,(.215,.19,.125),bar(c,.018+.008*(i%2),-.034)*sm(z,-.40,.1)*.65)
  rgb=mx(rgb,(.65,.55,.32),band(.17,.10)*gate*.36)
 elif style=='pencil':
  for z0,w in [(-.44,.074),(-.015,.118),(.52,.070)]:rgb=mx(rgb,(.105,.085,.066),band(z0,w)*sm(t,.075,.16)*(1-sm(t,.86,.92))*.96)
  rgb=mx(rgb,(.92,.16,.16),band(.18,.050)*sm(t,.25,.32)*(1-sm(t,.78,.88))*.92)
 elif style=='gudgeon':
  # Actual ocellus is a pigment mark, not eyeball mesh.
  rgb=mx(rgb,(.63,.85,.78),band(-.13,.32)*gate*.38)
  for i,c in enumerate([.28,.365,.45,.535,.62,.70,.77]):
   q=bar(c,.013+.004*(i%2),.015*math.sin(i*2.4))*sm(z,-.80,-.50)*(1-sm(z,.63,.88))
   rgb=mx(rgb,(.78,.13,.18),q*.88)
  rgb=mx(rgb,(.95,.75,.29),spot(.815,.07,.054,.40)*.87);rgb=mx(rgb,(.035,.055,.075),spot(.816,.07,.032,.29)*.98)
 elif style=='gourami':
  for i in range(13):
   for j in range(4):
    cx=.22+i*.046+.008*math.sin(j*1.7+i*2.4);cy=-.51+j*.36+.06*math.cos(i*2.3+j)
    rgb=mx(rgb,(.20,.81,.81) if (i+j)%3 else (.61,.88,.81),spot(cx,cy,.013+.003*math.sin(i+j),.064+.014*math.cos(i*j))*gate*.95)
  rgb=mx(rgb,(.27,.20,.17),band(.035,.13)*gate*.28)
 else:
  rgb=mx(rgb,(.055,.067,.076),bar(.302,.040,-.020)*.97);rgb=mx(rgb,(.060,.078,.085),bar(.435,.051,.012)*.93);rgb=mx(rgb,(.15,.19,.24),sm(t,.46,.71)*sm(-z,-.15,.4)*.56)
 # restrained crisp anatomical gill, no tiled speckle or procedural grain
 qg=np.clip((np.arcsin(np.clip(z,-1,1))+.96)/1.96,0,1)
 gt=s['gill']-.023+.051*np.maximum(0,np.sin(qg*math.pi))**1.25-.006*np.cos(qg*math.pi)
 rgb=mx(rgb,flank*.30,np.exp(-((t-gt)/.0049)**2)*sm(qg,.04,.16)*(1-sm(qg,.84,.98))*.58)
 # Membrane ray marks follow actual fin fan UV and remain stylized color, not PBR.
 fu=np.clip((U-.745)/.23,0,1);fv=np.clip((V-.025)/.48,0,1)
 f=mx(np.broadcast_to(np.array(s['fin']),(res,res,3)),s['finEnd'],sm(fv,.56,.98)*.87)
 rays=np.power(.5+.5*np.sin(math.tau*(fu*13+.027*np.sin(fv*5+fu*2))),10)
 f=mx(f,np.array(s['finEnd'])*.76,rays*.25*sm(fv,.08,.30))
 if style=='butterfly':
  for i in range(6):
   for j in [0,1]:
    q=1-sm(((fu-(.12+i*.152+.022*j))/.037)**2+((fv-(.31+j*.35+.03*math.sin(i*2)))/.065)**2,.55,1.1);f=mx(f,(.17,.14,.12),q*.83)
  f=mx(f,(.82,.61,.49),sm(fv,.82,.94)*.58)
 if style=='pencil':f=mx(f,(.86,.10,.14),sm(fv,.48,.8)*.86)
 if style=='gudgeon':f=mx(f,(1,.82,.20),sm(fv,.77,.94)*.98);f=mx(f,(.10,.38,.45),rays*.22)
 if style=='gourami':
  for i in range(9):
   q=1-sm(((fu-(.08+i*.105))/.028)**2+((fv-.60)/.075)**2,.6,1.1);f=mx(f,(.15,.73,.78),q*.91)
  f=mx(f,(.77,.24,.28),sm(fv,.83,.97)*.84)
 mask=(U>.735)&(V<.517);rgb=np.where(mask[...,None],f,rgb);rough=np.where(mask,.53-.14*fv,.48)
 eu=(U-.858)/.102;ev=(V-.639)/.102;er=np.hypot(eu,ev)
 eye=mx(np.broadcast_to(np.array(s['iris']),(res,res,3)),(.025,.031,.046),1-sm(er,.61,.66))
 eye=mx(eye,(.06,.095,.10),sm(er,.91,.995));eye=mx(eye,(.97,.98,.98),np.exp(-((eu+.24)/.13)**2-((ev-.29)/.11)**2)*.88)
 em=(U>.738)&(V>=.517)&(V<.752);rgb=np.where(em[...,None],eye,rgb);rough=np.where(em,.14,rough)
 sw={'seam':flank*.28,'lip':flank*.58+belly*.42,'barbel':np.array(s['finEnd']),'dark':(.03,.03,.035)}
 for n,(u,v) in C.SW.items():
  m=(abs(U-u)<.027)&(V>=.905);rgb[m]=sw[n]
 folder.mkdir(parents=True,exist_ok=True);imgs={}
 for name,data in [('BaseColor',rgb),('ORM',np.stack([np.ones_like(rough),rough,np.zeros_like(rough)],-1))]:
  p=folder/(s['key']+'_'+name+'.png');C.png(p,data);im=bpy.data.images.load(str(p),check_existing=False);im.colorspace_settings.name='sRGB' if name=='BaseColor' else 'Non-Color';im.pack();imgs[name]=im
 return imgs
def mesh(sp,s,lod,mat):
 rows,rad,nu,nv,eyeN,lineN=[(28,18,15,4,10,8),(18,12,10,3,8,6),(12,8,7,2,6,5)][lod]
 m=C.ArtMesh(s,lod);m.body(rows,rad); # smooth skull/flank; sculpted organic silhouette
 m.smooth_faces.update(range(len(m.f)))
 L=s['L']
 for name,a,b,shape,sign in s['fins']:
  def base(u):return C.surface(s,a+(b-a)*u,sign*math.pi/2,-.0040)
  def outer(u):
   t,z=C.poly(shape,u);return C.xyz(s,t,.0015*math.sin(math.pi*u),z)
  m.sheet(base,outer,nu,nv,(0,1,0),.00135,name,'Spine_02' if name=='Dorsal' else 'Spine_03')
 m.caudal(nu+5,nv)
 for side in (-1,1):
  shp=s['pec'];p0=shp[0][0];p1=shp[-1][0];angle=-.30 if side>0 else math.pi+.30
  def b(u):return C.surface(s,p0+(p1-p0)*u,angle,-.0035)
  def f(u):
   t,y,z=C.poly(shp,u);return C.xyz(s,t,side*y,z)
  nm='Pectoral_R' if side>0 else 'Pectoral_L';m.sheet(b,f,nu,nv,(0,0,1),.0015,nm,'Spine_01')
  if s['pelv'] is not None:
   typ,pt,ext,ln,dz,n=s['pelv'];nm='Pelvic_R' if side>0 else 'Pelvic_L';ang=-1.1 if side>0 else math.pi+1.1
   if typ=='filaments':
    for j in range(n):
     root=C.surface(s,pt+.014*j,ang,-.003);tip=C.xyz(s,pt+ln*(1-.105*j),side*(ext+.022*j),dz*(1-.10*j));pts=[root,root.lerp(tip,.25)+Vector((.005*L,side*.008*L,-.008*L)),root.lerp(tip,.55)+Vector((-.010*L,side*.016*L,-.011*L)),root.lerp(tip,.80)+Vector((-.008*L,side*.007*L,-.004*L)),tip]
     if nm not in m.bind:m.bind[nm]=(root,pts[2],'Spine_01')
     m.tube(pts,L*(.0048 if n==1 else .0035),6 if lod<2 else 4,C.finuv(.48,.82),True,nm)
   else:
    def b(u):return C.surface(s,pt+.045*u,ang,-.003)
    _,_,vent=C.interp(s['profile'],pt);sh=[(pt,ext*.45,-vent*.86),(pt+ln*.43,ext,dz),(pt+ln*.91,ext*.80,dz*.94),(pt+.045,ext*.40,-vent*.82)]
    def f(u):
     t,y,z=C.poly(sh,u);return C.xyz(s,t,side*y,z)
    m.sheet(b,f,max(5,nu//2),max(2,nv-1),(0,0,1),.0011,nm,'Spine_02')
  # Actual fine curved mouth seam, surface-upturned butterfly jaw.
  p=[]
  for j in range(8 if lod==0 else 6):
   q=j/(7 if lod==0 else 5);t=s['mouth'][0]+(s['mouth'][1]-s['mouth'][0])*q;_,h,v=C.interp(s['profile'],t)
   a0=(.52+.18*q) if s['style']=='butterfly' else -.34-.13*q
   p.append(C.surface(s,t,a0 if side>0 else math.pi-a0,.0013))
  m.tube(p,L*.00125,5 if lod==0 else 4,C.SW['seam'])
 key=s['key']+('' if lod==0 else '_LOD'+str(lod));return m.create(key,mat),m
def render(s,arm,actions,path,top=False):
 scene=bpy.context.scene;L=s['L'];scene.render.engine='CYCLES';scene.cycles.samples=17;scene.cycles.use_adaptive_sampling=True;scene.cycles.adaptive_threshold=.12;scene.cycles.use_denoising=False;scene.render.resolution_x=1120;scene.render.resolution_y=800;scene.render.resolution_percentage=100;scene.render.image_settings.file_format='PNG'
 scene.world=scene.world or bpy.data.worlds.new('Deep Navy Preview');scene.world.use_nodes=True;scene.world.node_tree.nodes['Background'].inputs[0].default_value=(.025,.075,.11,1);scene.world.node_tree.nodes['Background'].inputs[1].default_value=.46;scene.view_settings.view_transform='AgX';scene.view_settings.look='AgX - Medium High Contrast'
 target=Vector((0,0,0));camD=bpy.data.cameras.new('Portrait');cam=bpy.data.objects.new('Portrait',camD);scene.collection.objects.link(cam);pos=(.64,-1.76,2.50) if s['style']=='butterfly' else (.57,-2.9,.40);cam.location=Vector(pos)*L;cam.rotation_euler=(target-cam.location).to_track_quat('-Z','Y').to_euler();camD.type='ORTHO';camD.ortho_scale=L*(1.46 if s['style']=='butterfly' else 1.30);scene.camera=cam
 def light(n,pos,c,e,size):
  d=bpy.data.lights.new(n,'AREA');d.color=c;d.energy=e*L*L;d.shape='DISK';d.size=size*L;o=bpy.data.objects.new(n,d);scene.collection.objects.link(o);o.location=Vector(pos)*L;o.rotation_euler=(-o.location).to_track_quat('-Z','Y').to_euler()
 light('Soft Key',(.65,-1.5,1.56),(1,.93,.82),36,1.1);light('Sea Rim',(-.45,1.25,.92),(.58,.86,1),48,.9);light('White Fill',(.72,-1.15,-.42),(1,.93,.86),18,1.4);light('Iris',(1.22,-1.1,.4),(1,1,1),12,.4)
 scene.frame_set(1);scene.render.filepath=str(path);bpy.ops.render.render(write_still=True)
def main():
 ap=argparse.ArgumentParser();ap.add_argument('--species',default=','.join(SPEC));ap.add_argument('--lod',type=int,default=-1);ap.add_argument('--no-render',action='store_true');a=ap.parse_args(sys.argv[sys.argv.index('--')+1:] if '--' in sys.argv else [])
 for sp in a.species.split(','):
  s=SPEC[sp];out=ROOT/'models'/s['key'];out.mkdir(parents=True,exist_ok=True);rows=[]
  for lod in [0,1,2] if a.lod<0 else [a.lod]:
   bpy.ops.wm.read_factory_settings(use_empty=True);imgs=atlas(s,out/'textures');mat=C.mat_for(s,imgs);objs,m=mesh(sp,s,lod,mat);arm,actions=C.rig(sp,s,objs,m);stem=s['key']+(''if lod==0 else '_LOD'+str(lod));path=out/(stem+'.glb');C.select_export(objs,arm,path);stats=C.parse_glb(path);v=np.array([v.co[:] for o in objs for v in o.data.vertices]);stats.update({'variant':stem,'restBounds':{'min':v.min(0).tolist(),'max':v.max(0).tolist(),'dimensions':np.ptp(v,axis=0).tolist()},'periods':{act.name:dur/30 for act,dur in actions},'sourceMethod':s['source'],'integratedEyeApertures':[{'surfacePoint':p,'outwardNormal':n,'sharedBoundaryVertexCount':c}for p,n,c in m.boss_eye_markers]});(out/(stem+'_stats.json')).write_text(json.dumps(stats,indent=2));rows.append(stats);print('SPECIALTY_MODEL',sp,lod,stats['triangles'],stats['restBounds'],flush=True)
   if lod==0:
    bpy.context.preferences.filepaths.save_version=0;bpy.ops.wm.save_as_mainfile(filepath=str(out/(stem+'.blend')))
    if not a.no_render:render(s,arm,actions,out/(stem+'_Beauty.png'))
  (out/(s['key']+'_manifest.json')).write_text(json.dumps({'species':sp,'scientific':s['scientific'],'axis':'GLB +X nose +Y up','visualOnly':True,'reference':s['source'],'variants':rows},indent=2))
if __name__=='__main__':main()
