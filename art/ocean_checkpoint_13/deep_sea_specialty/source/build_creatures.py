#!/usr/bin/env python3
"""Six original deep-water morphology studies, original stylized geometry and atlas.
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
from species import SPEC
from special_anatomy import raise_tubular_eyes,head_shield,viper_jaw,clavus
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
 glow=np.zeros((res,res,3),dtype=np.float32)
 if style=='lantern':
  rgb=mx(rgb,(.59,.73,.79),band(-.02,.35)*gate*.43)
  for i,c in enumerate([.23,.30,.37,.44,.51,.58,.65,.72,.79,.84]):
   for cy,rr in [(-.68,.069),(-.38 if i<6 else -.50,.052)]:
    rx=.010 if i<6 else .008;q=spot(c,cy,rx*1.8,rr*1.45);rgb=mx(rgb,(.075,.15,.19),q*.92)
    q=spot(c,cy,rx,rr);rgb=mx(rgb,(.60,.93,.94),q*.94);glow=mx(glow,(.25,.72,.70),q)
 elif style=='hatchet':
  rgb=mx(rgb,(.86,.90,.92),band(.04,.57)*gate*.57)
  rgb=mx(rgb,(.14,.17,.22),sm(-z,.63,.93)*.77)
  for i,(cx,cy) in enumerate([(.15,-.49),(.19,-.72),(.24,-.78),(.30,-.81),(.37,-.84),(.43,-.76),(.50,-.64),(.56,-.51),(.65,-.64)]):
   rgb=mx(rgb,(.11,.14,.16),spot(cx,cy,.017,.09)*.94);q=spot(cx,cy,.010,.056);rgb=mx(rgb,(.76,.93,1),q*.95);glow=mx(glow,(.44,.77,.88),q)
 elif style=='viper':
  rgb=mx(rgb,(.33,.44,.45),band(.09,.48)*gate*.48)
  for i,c in enumerate(np.linspace(.23,.86,15)):
   q=spot(c,-.64+.05*math.sin(i*1.3),.008,.074);rgb=mx(rgb,(.60,.85,.64),q*.91);glow=mx(glow,(.18,.58,.39),q)
  rgb=mx(rgb,(.051,.071,.089),band(.78,.23)*.45)
 elif style=='barreleye':
  rgb=mx(rgb,(.22,.26,.33),band(.12,.40)*gate*.42)
  rgb=mx(rgb,(.032,.071,.075),1-sm(t,.25,.40))
 elif style=='ribbon':
  rgb=mx(rgb,(.86,.89,.91),band(.05,.47)*gate*.55)
  for i,c in enumerate([.18,.25,.37,.51,.65,.76,.85]):
   rgb=mx(rgb,(.24,.29,.38),spot(c,.15*math.sin(i*1.2),.027,.20)*sm(t,.13,.2)*.77)
 elif style=='mola':
  for i,(cx,cy,rx,ry) in enumerate([(.20,.32,.068,.15),(.31,-.24,.078,.17),(.40,.62,.067,.12),(.46,.08,.091,.23),(.61,-.42,.057,.22),(.76,.29,.07,.20),(.79,-.08,.042,.14)]):
   rgb=mx(rgb,(.74,.78,.73) if i%3 else (.30,.39,.44),spot(cx,cy,rx,ry)*.35)
 # restrained crisp anatomical gill, no tiled speckle or procedural grain
 qg=np.clip((np.arcsin(np.clip(z,-1,1))+.96)/1.96,0,1)
 gt=s['gill']-.023+.051*np.maximum(0,np.sin(qg*math.pi))**1.25-.006*np.cos(qg*math.pi)
 rgb=mx(rgb,flank*.30,np.exp(-((t-gt)/.0049)**2)*sm(qg,.04,.16)*(1-sm(qg,.84,.98))*.58)
 # Membrane ray marks follow actual fin fan UV and remain stylized color, not PBR.
 fu=np.clip((U-.745)/.23,0,1);fv=np.clip((V-.025)/.48,0,1)
 f=mx(np.broadcast_to(np.array(s['fin']),(res,res,3)),s['finEnd'],sm(fv,.56,.98)*.87)
 rays=np.power(.5+.5*np.sin(math.tau*(fu*13+.027*np.sin(fv*5+fu*2))),10)
 f=mx(f,np.array(s['finEnd'])*.76,rays*.25*sm(fv,.08,.30))
 if style=='ribbon':f=mx(f,(.86,.12,.19),sm(fv,.35,.85)*.89)
 if style in ('hatchet','lantern'):f=mx(f,(.73,.86,.86),sm(fv,.7,.99)*.35)
 if style=='mola':f=mx(f,(.19,.28,.34),sm(fv,.68,.96)*.70)
 mask=(U>.735)&(V<.517);rgb=np.where(mask[...,None],f,rgb);rough=np.where(mask,.53-.14*fv,.48)
 eu=(U-.858)/.102;ev=(V-.639)/.102;er=np.hypot(eu,ev)
 eye=mx(np.broadcast_to(np.array(s['iris']),(res,res,3)),(.025,.031,.046),1-sm(er,.42 if style=='barreleye' else .59,.47 if style=='barreleye' else .65))
 eye=mx(eye,(.06,.095,.10),sm(er,.91,.995));eye=mx(eye,(.97,.98,.98),np.exp(-((eu+.24)/.13)**2-((ev-.29)/.11)**2)*.88)
 em=(U>.738)&(V>=.517)&(V<.752);rgb=np.where(em[...,None],eye,rgb);rough=np.where(em,.14,rough)
 sw={'seam':flank*.28,'lip':flank*.58+belly*.42,'barbel':np.array((.94,.91,.71) if style=='viper' else s['finEnd']),'dark':(.03,.03,.035)}
 for n,(u,v) in C.SW.items():
  m=(abs(U-u)<.027)&(V>=.905);rgb[m]=sw[n]
 folder.mkdir(parents=True,exist_ok=True);imgs={}
 maps=[('BaseColor',rgb),('ORM',np.stack([np.ones_like(rough),rough,np.zeros_like(rough)],-1))]
 if style in ('lantern','hatchet','viper'):maps.append(('Emission',glow*((U<=.735)[...,None])))
 for name,data in maps:
  p=folder/(s['key']+'_'+name+'.png');C.png(p,data);im=bpy.data.images.load(str(p),check_existing=False);im.colorspace_settings.name='sRGB' if name in ('BaseColor','Emission') else 'Non-Color';im.pack();imgs[name]=im
 return imgs
def mesh(sp,s,lod,mat):
 rows,rad,nu,nv,eyeN,lineN=[(40,26,22,5,12,9),(25,18,14,4,10,7),(16,12,9,3,8,6)][lod]
 if s['style']=='ribbon':rows,rad,nu=max(rows, [56,36,24][lod]),max(rad,12),max(nu,[44,28,19][lod])
 m=C.ArtMesh(s,lod);m.body(rows,rad); # smooth skull/flank; sculpted organic silhouette
 m.smooth_faces.update(range(len(m.f)))
 if s['style']=='barreleye':raise_tubular_eyes(m)
 L=s['L'];seen_fins=set()
 for name,a,b,shape,sign in s['fins']:
  def base(u):return C.surface(s,a+(b-a)*u,sign*math.pi/2,-.0040)
  def outer(u):
   t,z=C.poly(shape,u);return C.xyz(s,t,.0015*math.sin(math.pi*u),z)
  # An actual secondary adipose fin follows its local body skin instead
  # of the far-forward first dorsal bone; the normal first fin is animated.
  bone=None if name in seen_fins else name;seen_fins.add(name)
  m.sheet(base,outer,nu,nv,(0,1,0),.00135,bone,'Spine_02' if name=='Dorsal' else 'Spine_03')
 if s['tail'] is not None:m.caudal(nu+5,nv)
 else:clavus(m,lod)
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
  # Actual integrated mouth seam.
  p=[]
  for j in range(8 if lod==0 else 6):
   q=j/(7 if lod==0 else 5);t=s['mouth'][0]+(s['mouth'][1]-s['mouth'][0])*q;_,h,v=C.interp(s['profile'],t)
   a0=-.34-.13*q
   p.append(C.surface(s,t,a0 if side>0 else math.pi-a0,.0013))
  m.tube(p,L*.00125,5 if lod==0 else 4,C.SW['seam'])
 if s['style']=='viper':viper_jaw(m,lod)
 key=s['key']+('' if lod==0 else '_LOD'+str(lod));objs=m.create(key,mat)
 if s['style']=='barreleye':objs+=head_shield(m,lod,key)
 return objs,m
def render(s,arm,actions,path,top=False):
 scene=bpy.context.scene;L=s['L'];scene.render.engine='CYCLES';scene.cycles.samples=15;scene.cycles.use_adaptive_sampling=True;scene.cycles.adaptive_threshold=.12;scene.cycles.use_denoising=False;scene.render.resolution_x=1050;scene.render.resolution_y=800;scene.render.resolution_percentage=100;scene.render.image_settings.file_format='PNG'
 scene.world=scene.world or bpy.data.worlds.new('Deep Navy Preview');scene.world.use_nodes=True;scene.world.node_tree.nodes['Background'].inputs[0].default_value=(.025,.075,.11,1);scene.world.node_tree.nodes['Background'].inputs[1].default_value=.46;scene.view_settings.view_transform='AgX';scene.view_settings.look='AgX - Medium High Contrast'
 target=Vector((0,0,0));camD=bpy.data.cameras.new('Portrait');cam=bpy.data.objects.new('Portrait',camD);scene.collection.objects.link(cam);pos=(.63,-2.7,1.25) if s['style']=='barreleye' else (.38,-3.2,.52);cam.location=Vector(pos)*L;cam.rotation_euler=(target-cam.location).to_track_quat('-Z','Y').to_euler();camD.type='ORTHO';camD.ortho_scale=L*(2.27 if s['style']=='mola' else 1.36);scene.camera=cam
 def light(n,pos,c,e,size):
  d=bpy.data.lights.new(n,'AREA');d.color=c;d.energy=e*L*L;d.shape='DISK';d.size=size*L;o=bpy.data.objects.new(n,d);scene.collection.objects.link(o);o.location=Vector(pos)*L;o.rotation_euler=(-o.location).to_track_quat('-Z','Y').to_euler()
 light('Soft Key',(.65,-1.5,1.56),(1,.93,.82),36,1.1);light('Sea Rim',(-.45,1.25,.92),(.58,.86,1),48,.9);light('White Fill',(.72,-1.15,-.42),(1,.93,.86),18,1.4);light('Iris',(1.22,-1.1,.4),(1,1,1),12,.4)
 scene.cycles.transparent_max_bounces=12;scene.frame_set(1);scene.render.filepath=str(path);bpy.ops.render.render(write_still=True)
def main():
 ap=argparse.ArgumentParser();ap.add_argument('--species',default=','.join(SPEC));ap.add_argument('--lod',type=int,default=-1);ap.add_argument('--no-render',action='store_true');a=ap.parse_args(sys.argv[sys.argv.index('--')+1:] if '--' in sys.argv else [])
 for sp in a.species.split(','):
  s=SPEC[sp];out=ROOT/'models'/s['key'];out.mkdir(parents=True,exist_ok=True);rows=[]
  for lod in [0,1,2] if a.lod<0 else [a.lod]:
   bpy.ops.wm.read_factory_settings(use_empty=True);imgs=atlas(s,out/'textures');mat=C.mat_for(s,imgs);objs,m=mesh(sp,s,lod,mat);arm,actions=C.rig(sp,s,objs,m);stem=s['key']+(''if lod==0 else '_LOD'+str(lod));path=out/(stem+'.glb');C.select_export(objs,arm,path);stats=C.parse_glb(path);v=np.array([v.co[:] for o in objs for v in o.data.vertices]);stats.update({'variant':stem,'restBounds':{'min':v.min(0).tolist(),'max':v.max(0).tolist(),'dimensions':np.ptp(v,axis=0).tolist()},'periods':{act.name:dur/30 for act,dur in actions},'sourceMethod':s['source'],'displayName':s['display'],'integratedEyeApertures':[{'surfacePoint':p,'outwardNormal':n,'sharedBoundaryVertexCount':c}for p,n,c in m.boss_eye_markers]});(out/(stem+'_stats.json')).write_text(json.dumps(stats,indent=2));rows.append(stats);print('SPECIALTY_MODEL',sp,lod,stats['triangles'],stats['restBounds'],flush=True)
   if lod==0:
    bpy.context.preferences.filepaths.save_version=0;bpy.ops.wm.save_as_mainfile(filepath=str(out/(stem+'.blend')))
    if not a.no_render:render(s,arm,actions,out/(stem+'_Beauty.png'))
  (out/(s['key']+'_manifest.json')).write_text(json.dumps({'species':sp,'scientific':s['scientific'],'axis':'GLB +X nose +Y up','visualOnly':True,'reference':s['source'],'displayName':s['display'],'variants':rows},indent=2))
if __name__=='__main__':main()
