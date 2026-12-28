#!/usr/bin/env python3
"""Original V12 fictional fish art. Derived topology/atlas/skin methods from
our own prior procedural Koi/Herring/Mackerel/Fish source, but new anatomy,
rig, maps and all LOD meshes. No source mesh/image borrowed externally.
Blender +X nose +Z up; GLB +X nose +Y up. Unit is game stud.
"""
import bpy, math, os, sys, json, hashlib, argparse, struct, zlib, time
import numpy as np
from mathutils import Vector, Quaternion
from mathutils.bvhtree import BVHTree
from pathlib import Path
TAU=math.tau; ROOT=Path(__file__).resolve().parents[1]
# Profiles: (nose->tail station, lateral half-width, dorsal height, ventral depth)
# fractions of canonical total length; distinctive head, flank and tail contours.
sys.path.insert(0,str(Path(__file__).parent))
from marine_specs import SPEC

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


 if sp=='SWORDFISH':
  stripe=np.exp(-((top-.12-.03*np.sin(9*t))/.18)**2)*smooth(t,.25,.34)*(1-smooth(t,.78,.86))
  rgb=mix(rgb,np.array([.59,.72,.77]),.64*stripe)
  bill=1-smooth(t,.22,.28);rgb=mix(rgb,np.array([.23,.30,.39]),bill*.85)
 elif sp=='MAHI_MAHI':
  line=np.exp(-((top-.20-.08*np.sin(10*t))/.24)**2)*smooth(t,.07,.20)*(1-smooth(t,.78,.86));rgb=mix(rgb,np.array([.56,.93,.26]),line*.72)
  # sparse blue-green spots, not a scale pattern
  dots=np.zeros_like(t)
  for i,(cx,cy,rx,ry) in enumerate([(.18,.10,.018,.075),(.24,-.31,.020,.080),(.29,.41,.018,.071),(.34,-.08,.020,.09),(.39,.25,.019,.064),(.44,-.28,.016,.072),(.49,.38,.018,.08),(.54,-.11,.017,.075),(.59,.15,.016,.071),(.65,-.24,.014,.065),(.72,.24,.016,.077),(.77,-.05,.010,.055)]):
   dots=np.maximum(dots,1-smooth(((t-cx)/rx)**2+((top-cy)/ry)**2,.72,1.10))
  rgb=mix(rgb,np.array([.03,.36,.55]),dots*.96*smooth(side,.33,.68))
 elif sp=='ATLANTIC_COD':
  spots=np.zeros_like(t)
  for i in range(23):
   cx=.10+.73*((i*.61803)%1);cy=-.27+.99*((i*.4387+.07)%1);rx=.014+.008*((i*.2718)%1);ry=.048+.048*((i*.337)%1)
   spots=np.maximum(spots,1-smooth(((t-cx)/rx)**2+((top-cy)/ry)**2,.62,1.15))
  rgb=mix(rgb,np.array([.23,.21,.10]),spots*.74*smooth(side,.31,.60))
  pale=np.exp(-((top-.04-.13*np.exp(-((t-.29)/.14)**2))/.035)**2)*smooth(t,.19,.24)*(1-smooth(t,.81,.86))
  rgb=mix(rgb,np.array([.88,.84,.62]),pale*.92)
 elif sp=='HALIBUT':
  # Original +Y side becomes the true upper right-eyed surface after rotation.
  eyed=smooth(np.cos(a),-.12,.16)
  tint=.5+.5*np.sin(t*47+np.sin(a*4))*np.cos(a*7+t*23)
  face=mix(np.tile(np.array([.27,.25,.14]),(res,res,1)),np.array([.58,.48,.25]),.18+.55*tint)
  rgb=mix(np.tile(np.array([.87,.85,.72]),(res,res,1)),face,eyed)
  mottles=np.zeros_like(t)
  for i in range(20):
   cx=.11+.74*((i*.619+.13)%1);cy=-.89+1.78*((i*.417+.09)%1);rx=.018+.012*((i*.273)%1);ry=.055+.080*((i*.327)%1)
   mottles=np.maximum(mottles,1-smooth(((t-cx)/rx)**2+((top-cy)/ry)**2,.65,1.14))
  rgb=mix(rgb,np.array([.68,.55,.30]),mottles*.68*eyed)
 elif sp=='MONKFISH':
  pattern=.49+.25*np.sin(t*39+a*3.2)+.16*np.cos(t*22-a*5)+.10*np.sin(t*58+a*8)
  rgb=mix(rgb,np.array([.30,.20,.12]),smooth(pattern,.4,.77)*.60*smooth(top,-.15,.30))
  rgb=mix(rgb,np.array([.65,.50,.29]),(1-smooth(pattern,.24,.53))*.48*smooth(top,-.10,.40))
 elif sp in ('PORCUPINEFISH','BOXFISH'):
  # Biological pigmented dots over full skin; irregular distribution and
  # controlled size, no raised scales. Boxfish's bold juvenile markings
  # distinguish its hard angular carapace from the tan spiny fish.
  spots=np.zeros_like(t);count=37 if sp=='BOXFISH' else 40
  for i in range(count):
   cx=.11+.62*((i*.61803+.04)%1);ang=-math.pi*.5+TAU*((i*.41421+.12)%1);da=np.arctan2(np.sin(a-ang),np.cos(a-ang));rx=(.026 if sp=='BOXFISH' else .018)*( .78+.38*((i*.2718)%1));ra=(.18 if sp=='BOXFISH' else .12)*(.78+.38*((i*.329)%1))
   spots=np.maximum(spots,1-smooth(((t-cx)/rx)**2+(da/ra)**2,.72,1.10))
  if sp=='PORCUPINEFISH':spots*=smooth(top,-.90,-.58)
  rgb=mix(rgb,np.array([.077,.067,.046])if sp=='PORCUPINEFISH'else np.array([.075,.08,.045]),spots*.98)
 elif sp=='HARLEQUIN_RASBORA':
  # True species' broad posterior axine, colored not raised.
  x0=.37+.065*(top+.07)**2;end=.822;width=.65*np.maximum(0,(end-t)/(end-.38));wedge=smooth(t,x0-.008,x0+.010)*(1-smooth(t,end-.012,end+.012))*(1-smooth(abs(top+.04),width-.05,width+.045))*smooth(side,.40,.68);rgb=mix(rgb,np.array([.045,.065,.073]),wedge*.99)
  br=smooth(t,.17,.24)*(1-smooth(t,.39,.43))*smooth(top,-.34,.2);rgb=mix(rgb,np.array([.94,.51,.28]),br*.34)
 elif sp=='CHERRY_BARB':
  stripe=(1-smooth(abs(top+.09-.035*np.sin(t*16)),.075,.155))*smooth(t,.10,.155)*(1-smooth(t,.82,.87));segment=.50+.50*np.sin(t*math.tau*8+.7)**2;rgb=mix(rgb,np.array([.29,.026,.031]),stripe*(.55+.28*segment))
  rgb=mix(rgb,np.array([.97,.18,.075]),.22*smooth(top,-.6,.2)*(1-smooth(top,.48,.64)))
 elif sp=='KUHLI_LOACH':
  band=np.zeros_like(t)
  for idx,(center,wid,bend) in enumerate([(.085,.043,.018),(.194,.043,-.012),(.313,.052,.022),(.441,.052,-.018),(.557,.051,.018),(.679,.048,-.022),(.795,.044,.015),(.883,.031,-.009)]):
   d=abs(t-(center+bend*top+.007*np.sin(a*2+idx)));mask=(1-smooth(d,wid*.82,wid))*smooth(top,-.91,-.52);band=np.maximum(band,mask)
  rgb=mix(rgb,np.array([.13,.060,.047]),band*.99)
 elif sp=='BRISTLENOSE_PLECO':
  # Authored sparse irregular small light mottles, no individual modeled scales.
  marks=np.zeros_like(t)
  for cx,cy,rx,ry in [(.18,.53,.016,.052),(.24,-.21,.015,.06),(.29,.40,.017,.06),(.35,-.12,.017,.08),(.42,.50,.018,.075),(.47,.02,.018,.065),(.54,-.33,.016,.060),(.61,.32,.015,.067),(.67,-.10,.013,.05),(.71,.48,.012,.04),(.77,-.13,.011,.04)]:
   marks=np.maximum(marks,1-smooth(((t-cx)/rx)**2+((top-cy)/ry)**2,.65,1.05))
  rgb=mix(rgb,np.array([.78,.67,.36]),marks*.82*smooth(side,.25,.65))
  mott=.5+.5*np.sin(t*39+np.sin(a*4))*np.sin(a*5+t*7);rgb=mix(rgb,np.array([.22,.25,.14]),.18*mott)
 elif sp=='GREEN_SWORDTAIL':
  stripe=(1-smooth(abs(top+.045+.016*np.sin(t*15)),.065,.12))*smooth(t,.10,.16)*(1-smooth(t,.715,.74));rgb=mix(rgb,np.array([.75,.095,.055]),stripe*.97)
  sidegold=np.exp(-((top-.145)/.13)**2)*smooth(t,.16,.23)*(1-smooth(t,.65,.72));rgb=mix(rgb,np.array([.84,.71,.25]),.46*sidegold)
 elif sp=='MARBLED_HATCHETFISH':
  marks=np.zeros_like(t)
  for c,h,bend in [(.18,-.29,.11),(.30,-.37,-.16),(.46,-.31,.12),(.59,-.24,-.10)]:
   shade=(1-smooth(abs(t-(c+bend*(top+.3))),.033,.056))*np.exp(-((top-h)/.48)**4);marks=np.maximum(marks,shade)
  lin=(1-smooth(abs(top-.06+.02*np.sin(t*17)),.036,.065))*smooth(t,.05,.13)*(1-smooth(t,.78,.85));rgb=mix(rgb,np.array([.14,.115,.10]),np.maximum(.85*marks,lin*.92)*smooth(side,.32,.60))
 elif sp=='INDIAN_GLASSFISH':
  core=np.exp(-((top-.065)/.12)**2)*smooth(t,.22,.27)*(1-smooth(t,.74,.82));rgb=mix(rgb,np.array([.67,.64,.38]),core*.68)
  bellymark=np.exp(-((t-.30)/.16)**2-((top+.45)/.28)**2);rgb=mix(rgb,np.array([.97,.88,.65]),bellymark*.56)
 elif sp=='PEBBLEFIN':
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
 if sp=='BRISTLENOSE_PLECO':
  band=(1-smooth(abs(np.sin(math.pi*(fv*3.25+.18*np.cos(fu*math.tau)))),.17,.36));fin=mix(fin,np.array([.16,.18,.085]),band*.80)
 if sp=='HARLEQUIN_RASBORA':fin=mix(fin,np.array([.36,.15,.095]),smooth(fv,.74,.99)*.68)
 if sp=='GREEN_SWORDTAIL':fin=mix(fin,np.array([.16,.26,.09]),smooth(fv,.85,1.0)*.85)
 if sp=='MARBLED_HATCHETFISH':fin=mix(fin,np.array([.34,.30,.22]),smooth(fv,.74,1.0)*.50)
 if sp=='MAHI_MAHI':fin=mix(fin,np.array([.11,.62,.48]),smooth(fv,.52,.98)*.48)
 if sp=='HALIBUT':fin=mix(fin,np.array([.16,.19,.105]),smooth(fv,.60,1.)*.45)
 if sp in ('PORCUPINEFISH','BOXFISH'):
  fin=mix(fin,np.array([.12,.14,.12]),(1-smooth(abs(np.sin(math.pi*(fu*4.6+.18*fv))),.24,.37))*smooth(fv,.26,.72)*.40)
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
 if s.get('glass'):
  alpha=np.ones_like(rough);body=(U<.735);fins=(U>.735)&(V<.517)
  flankalpha=.62+.29*smooth(top,.48,.88)+.19*smooth(-top,.38,.88)+.26*(1-smooth(t,.17,.32))
  alpha=np.where(body,np.clip(flankalpha,.58,1.),alpha);alpha=np.where(fins,.52+.30*smooth(fv,.65,.97),alpha)
  filedata['BaseColor']=np.concatenate([rgb,np.clip(alpha,0,1)[...,None]],axis=-1)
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
 if s.get('glass'):
  l.new(texc.outputs['Alpha'],p.inputs['Alpha']);m.surface_render_method='DITHERED'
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
 if s.get('pleco') and sin<0:z=-b*min(1.,abs(sin)*1.42)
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
 if s.get('box'):
  amt=smooth_num(t,.038,.115)*(1-smooth_num(t,.635,.735));exp=1-.67*amt
  c=math.copysign(abs(cos)**exp,cos);ss=math.copysign(abs(sin)**exp,sin)
  return xyz(s,t,(w+off)*c,((h if sin>=0 else b)+off)*ss)
 return xyz(s,t,(w+off)*cos,z+off*sin)
def body_weights(s,t):
 nodes=[(.10,'Head'),(.26,'Spine_01'),(.40,'Spine_02'),(.56,'Spine_03'),(.69,'Spine_04'),(.80,'Tail_01'),(.89,'Tail_02'),(.99,'Tail_03')]
 if s.get('bill'):nodes=[(.315,'Head'),(.42,'Spine_01'),(.51,'Spine_02'),(.60,'Spine_03'),(.70,'Spine_04'),(.80,'Tail_01'),(.89,'Tail_02'),(.99,'Tail_03')]
 if s.get('box')or s.get('porcupine'):nodes=[(.54,'Head'),(.64,'Spine_01'),(.72,'Spine_02'),(.78,'Spine_03'),(.82,'Spine_04'),(.865,'Tail_01'),(.94,'Tail_02'),(.99,'Tail_03')]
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
  sites=[(et,ac0,er,1),(et,math.pi-ac0,er,-1)] if not s.get('eyeSites')else [(t,a,r,1)for t,a,r in s['eyeSites']]
  for et,ac,er,side in sites:
   R=er*L*.80;e=.0004;Lt=(surface(s,et+e,ac)-surface(s,et-e,ac)).length/(2*e);La=(surface(s,et,ac+e)-surface(s,et,ac-e)).length/(2*e);dt=R/max(Lt,1e-5);da=R/max(La,1e-5)*(.80 if s.get('armor')else .96)
   i0=max(0,max(i for i,t in enumerate(tt)if t<=max(0.,et-dt*1.36)));i1=min(rows,min(i for i,t in enumerate(tt)if t>=min(end,et+dt*1.36)))
   j0=max(1,max(j for j,a in enumerate(aa)if a<=ac-da*1.36));j1=min(rad-1,min(j for j,a in enumerate(aa)if a>=ac+da*1.36));assert i1>i0 and j1>j0,(s['key'],self.lod,i0,i1,j0,j1)
   assert not any(max(i0,x[6])<min(i1,x[7]) and max(j0,x[8])<min(j1,x[9])for x in patches),(s['key'],'eye patch overlap',self.lod)
   patches.append((side,et,ac,R,dt,da,i0,i1,j0,j1))
  rr=[]
  for i,t in enumerate(tt):rr.append([self.vtx(surface(s,t,aa[j]),bodyuv(t,j/rad))for j in range(rad)])
  for i in range(rows):
   for j in range(rad):
    if any(i0<=i<i1 and j0<=j<j1 for side,et,ac,R,dt,da,i0,i1,j0,j1 in patches):continue
    jj=(j+1)%rad;self.face([rr[i][j],rr[i+1][j],rr[i+1][jj],rr[i][jj]],[bodyuv(tt[i],j/rad),bodyuv(tt[i+1],j/rad),bodyuv(tt[i+1],(j+1)/rad),bodyuv(tt[i],(j+1)/rad)])
  for side,et,ac,R,dt,da,i0,i1,j0,j1 in patches:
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
 if s.get('flatfish'):rows,rad,nu,nv,eyeN,lineN=[(48,24,12,3,10,8),(34,20,9,2,8,6),(26,16,6,2,6,5)][lod]
 if s.get('bill')or s.get('box')or s.get('porcupine')or s.get('monk'):rows,rad,nu,nv,eyeN,lineN=[(34,20,10,3,10,9),(24,14,8,2,8,7),(17,12,5,2,6,5)][lod]
 if s.get('box')and lod==2:rad=16
 if s.get('kuhli'):rows,rad,nu,nv,eyeN,lineN=[(38,14,9,3,10,8),(26,12,7,2,8,6),(17,10,5,2,6,5)][lod]
 if s.get('boss'):rows,rad,nu,nv,eyeN,lineN=[(58,30,18,4,16,14),(36,20,12,3,10,10),(22,14,8,2,8,6)][lod]
 m=ArtMesh(s,lod);m.body(rows,rad,.22 if s.get('angler')else 0.);split=len(m.f)if s.get('boss')else None;L=s['L'];
 skinBVH=BVHTree.FromPolygons([Vector(p)for p in m.v],m.f,all_triangles=True)
 def snap_skin(p,offset=.00013):
  p=Vector(p);q,n,idx,dist=skinBVH.find_nearest(p);assert q is not None
  exterior=Vector((0,p.y,p.z))
  if exterior.length>.0001 and n.dot(exterior)<0:n=-n
  return q+n*(offset*L)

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
   def base(u,t0=t0,t1=t1,sign=sign):return surface(s,t0+(t1-t0)*u,sign*math.pi/2,-.0100)
   def outline(u,shape=shape):t,z=poly(shape,u);return xyz(s,t,.0015*math.sin(u*math.pi),z)
   m.sheet(base,outline,nu+(12 if lod==0 else 7 if lod==1 else 6) if s.get('angler')else nu,nv,(0,1,0),.0012,name,'Spine_02'if name=='Dorsal'else 'Spine_03')
 m.caudal(nu+8+(10 if lod==0 else 7 if lod==1 else 5) if s.get('angler')else nu+8,nv)
 # The paired fins attach behind the operculum and have true separate bones.
 for side in [-1,1]:
  a=-.38 if side>0 else math.pi+.38;p0,ext,fnlen,depth=s['pec'];w,h,b=interp(s['profile'],p0);th=.080 if sp in ('PEBBLEFIN','GLOWGILL')else .050
  pshape=[(p0,w*.79,-.025),(p0+fnlen*.48,w+ext*.77,depth*.62),(p0+fnlen*.75,w+ext,depth),(p0+fnlen,w+ext*.42,depth*.93),(p0+th,w*.80,-.038)]
  if s.get('monk'):pshape=[(p0,w*.79,-.024),(p0+.045,w+ext*.60,-.032),(p0+.09,w+ext,-.053),(p0+.14,w+ext*.96,-.083),(p0+fnlen,w+ext*.40,depth),(p0+th,w*.80,-.038)]
  if s.get('hatchet'):pshape=[(p0,w*.78,-.020),(p0+.05,w+.10,.035),(p0+.11,w+ext,.105),(p0+fnlen,w+ext*.77,.12),(p0+fnlen*.90,w+ext*.46,.054),(p0+th,w*.80,-.030)]
  if s.get('pleco'):pshape=[(p0,w*.80,-.025),(p0+.056,w+ext*.86,-.040),(p0+.12,w+ext,-.065),(p0+fnlen,w+ext*.56,-.071),(p0+.12,w*.86,-.046),(p0+th,w*.80,-.032)]
  if sp=='GLOWGILL':pshape=[(p0,w*.79,-.025),(p0+.07,w+ext*.45,depth*.45),(p0+.13,w+ext*.75,depth*.73),(p0+fnlen,w+ext,depth*1.07),(p0+.18,w+ext*.35,depth*.90),(p0+th,w*.80,-.038)]
  if sp=='MIREMAW':pshape=[(p0,w*.90,-.025),(p0+.045,w+ext*.85,-.061),(p0+.12,w+ext,-.087),(p0+fnlen,w+ext*.82,depth),(p0+.12,w*.90,depth*.82),(p0+th,w*.85,-.04)]
  if sp=='ANCHORJAW':pshape=[(p0,w*.80,-.025),(p0+.075,w+ext*.82,-.067),(p0+.15,w+ext,-.125),(p0+fnlen,w+ext*.68,depth),(p0+.12,w+ext*.12,depth*.90),(p0+th,w*.80,-.042)]
  def pb(u):return surface(s,p0+th*u,a,-.010)
  def po(u):t,y,z=poly(pshape,u);return xyz(s,t,side*y,z)
  name='Pectoral_R'if side>0 else 'Pectoral_L';m.sheet(pb,po,max(7,nu-3),nv,(0,0,1),.0011,name,'Head'if s.get('box')or s.get('porcupine')else 'Spine_01')
  if s.get('noPelvic'):continue
  pt,ext0,ln=s['pelv'];w,h,b=interp(s['profile'],pt);a0=-1.07 if side>0 else math.pi+1.07
  pshape0=[(pt,w*.4,-b*.87),(pt+ln*.42,w+ext0*.5,-b-.039),(pt+ln*.86,w*.7+ext0*.4,-b-.044),(pt+.04,w*.43,-b*.83)]
  def vb(u):return surface(s,pt+.045*u,a0,-.014)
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
    q=i/(lineN-1);a=.93-q*1.88;t=s['gill']-.023+.051*math.sin(q*math.pi)**1.25-.006*math.cos(q*math.pi);pts.append(snap_skin(surface(s,t,a if side>0 else math.pi-a,.0004)))
   m.tube(pts,L*(.00067 if sp!='MIREMAW'else .0005),4,SW['seam'])
  m0,m1,zoff=s['mouth'];pts=[]
  for ii in range(max(6,lineN)):
   q=ii/(max(6,lineN)-1);t=m0+(m1-m0)*q;b=interp(s['profile'],t)[2];arc=-math.asin(min(.80,abs(zoff)*(.52+.48*q)/max(.005,b)));pts.append(snap_skin(surface(s,t,arc if side>0 else math.pi-arc,.0012)))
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
   m.tube([snap_skin(p+Vector((0,0,-.0028*L))) for p in pts[:max(4,len(pts)//2)]],L*(.007 if sp=='ANCHORJAW'else .00165 if sp=='MIREMAW'else .0010),5 if lod==0 else 4,SW['lip'])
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

 if s.get('kuhli'):
  for side in (-1,1):
   for i,t in enumerate((.016,.029,.039) if lod==0 else (.023,.039) if lod==1 else (.032,)):
    arc=-.64-.18*i;p=surface(s,t,arc if side>0 else math.pi-arc,-.0012);to=p+Vector((.006*L,side*(.021+.005*i)*L,-(.009+.005*i)*L));mid=p.lerp(to,.55)+Vector((.003*L,side*.005*L,-.002*L));m.tube([p,mid,to],L*.0020,5 if lod==0 else 4,SW['barbel'],True)
 if s.get('pleco'):
  # Ground-facing sucker oral rim physically placed on the flattened head;
  # all exterior features in one skinned mesh, not detached eyes.
  pts=[]
  for i in range(0,17 if lod==0 else 13):
   a=math.tau*i/(16 if lod==0 else 12);tt=.058+.036*math.cos(a);aa=-math.pi/2+.37*math.sin(a);pts.append(surface(s,tt,aa,.0014))
  m.tube(pts,L*.0045,6 if lod==0 else 4,SW['lip'])
  for i,(t,arc)in enumerate([(.035,.42),(.07,.77),(.102,.99),(.08,.34)] if lod==0 else [(.056,.65),(.095,.9)]):
   for side in (-1,1):
    p=surface(s,t,arc if side>0 else math.pi-arc,-.001);tip=p+Vector(((.003 if i==0 else -.013)*L,side*(.018+.005*(i%2))*L,(.028+.005*i)*L));mid=p.lerp(tip,.52)+Vector((.006*L,0,0));m.tube([p,mid,tip],L*.003,6 if lod==0 else 4,SW['barbel'],True)

 if s.get('chin'):
  p=surface(s,.065,-math.pi*.5,-.0015);pts=[p,p+Vector((-.004*L,0,-.029*L)),p+Vector((-.015*L,0,-.054*L)),p+Vector((-.026*L,0,-.074*L))]
  nm='Barbel_Chin';m.bind[nm]=(p,pts[2],'Head');m.tube(pts,L*.0042,7 if lod==0 else 5,SW['barbel'],True,nm)
 if s.get('monk'):
  # Real broad snout oral seam crossing the actual closed nose cap. One
  # short ordinary biological lure roots into the skin, nonemissive and
  # weighted to its own bone (not the giant boss mouth/teeth rig).
  w0,h0,b0=s['profile'][0][1:];pts=[]
  for i in range(13 if lod==0 else 9 if lod==1 else 7):
   q=-1+2*i/(12 if lod==0 else 8 if lod==1 else 6);pts.append(Vector((L*.5003,L*.86*w0*q,L*(-.013-.015*(1-q*q)))))
  m.tube(pts,L*.0032,6 if lod==0 else 4,SW['seam'])
  p=surface(s,.116,math.pi/2,-.0018);pts=[p,p+Vector((.025*L,0,.050*L)),p+Vector((.065*L,0,.102*L)),p+Vector((.089*L,.008*L,.093*L))]
  m.bind['Lure']=(p,pts[2],'Head');m.tube(pts,L*.0072,7 if lod==0 else 5,SW['barbel'],True,'Lure')
  tip=pts[-1];m.tube([pts[-2].lerp(tip,.88),tip+Vector((.009*L,.002*L,.005*L)),tip+Vector((.019*L,.004*L,-.005*L))],L*.013,8 if lod==0 else 5,SW['barbel'],True,'Lure')
 if s.get('porcupine'):
  # Natural short swept spines, rooted INSIDE the real rounded skin.
  # Keep dominant outlines at every LOD; progressive subset no new mass.
  sites=[]
  for i,t in enumerate((.24,.34,.44,.55,.64)):
   for j in range(8):
    a=math.tau*j/8-math.pi*.5+(.20 if i%2 else 0.)
    if math.sin(a)<-.70:continue
    sites.append((i,j,t,a))
  for i,j,t,a in sites:
   if lod==1 and (i+j)%3==0 and j not in (2,6):continue
   if lod==2 and (i+j)%2 and j not in (2,6):continue
   p=surface(s,t,a,-.010);n=Vector((-.35,math.cos(a),math.sin(a))).normalized();extent=L*(.030+.011*((i+j*3)%4)/3)
   pts=[p,p+n*extent*.48+Vector((-.008*L,0,0)),p+n*extent+Vector((-.016*L,0,0))]
   m.tube(pts,L*.0065,5 if lod==0 else 4,SW['barbel'],True)
 if s.get('flatfish'):
  # Actual X-axis orientation change of every weighted vertex, attached
  # bone origin and stitched eye witness, so both adult eyes face UP.
  def rot(v):return Vector((v[0],-v[2],v[1]))
  m.v=[tuple(rot(v))for v in m.v]
  m.bind={n:(rot(a),rot(b),parent)for n,(a,b,parent)in m.bind.items()}
  m.boss_eye_markers=[(tuple(rot(p)),tuple(rot(n)),ct)for p,n,ct in m.boss_eye_markers]
 # Creature source metadata. Engine authority remains canonical and invisible.
 if s.get('boss'):
  width=max(abs(v[1])for v in m.v);f=min(1.,10.24/max(10.24,width));m.v=[(x,y*f,z)for x,y,z in m.v];m.bind={n:(Vector((a.x,a.y*f,a.z)),Vector((b.x,b.y*f,b.z)),parent)for n,(a,b,parent)in m.bind.items()};m.boss_eye_markers=[((p[0],p[1]*f,p[2]),tuple(Vector((n[0],n[1]/f,n[2])).normalized()),count)for p,n,count in m.boss_eye_markers]
 name=s['key']+('' if lod==0 else '_LOD'+str(lod));obj=m.create(name,mat,split=split);return obj,m

def rig(sp,s,obj,m):
 L=s['L'];arm=bpy.data.armatures.new(s['key']+'_Skeleton');o=bpy.data.objects.new(s['key']+'_Rig',arm);bpy.context.collection.objects.link(o);o.show_in_front=True
 bpy.ops.object.select_all(action='DESELECT');o.select_set(True);bpy.context.view_layer.objects.active=o;bpy.ops.object.mode_set(mode='EDIT')
 nodes=[('Head',.015,.20),('Spine_01',.20,.32),('Spine_02',.32,.48),('Spine_03',.48,.62),('Spine_04',.62,.75),('Tail_01',.75,.85),('Tail_02',.85,.94),('Tail_03',.94,.995)]
 if s.get('bill'):nodes=[('Head',.015,.315),('Spine_01',.315,.42),('Spine_02',.42,.51),('Spine_03',.51,.60),('Spine_04',.60,.70),('Tail_01',.70,.83),('Tail_02',.83,.93),('Tail_03',.93,.995)]
 if s.get('box')or s.get('porcupine'):nodes=[('Head',.015,.54),('Spine_01',.54,.64),('Spine_02',.64,.72),('Spine_03',.72,.78),('Spine_04',.78,.82),('Tail_01',.82,.87),('Tail_02',.87,.94),('Tail_03',.94,.995)]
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
 for leaf in obj:leaf['AssetKey']=s['key'];leaf['AuthorAxis']='Blender +X head, +Z up; GLB +X head, +Y up; centered canonical studs';leaf['SourceProvenance']='Original advanced marine visual candidate; real species-inspired procedural morphology and skin; no active catalog'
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
 scene=bpy.context.scene;L=s['L'];scene.render.engine='CYCLES';scene.cycles.samples=20 if not s.get('boss')else 48;scene.render.threads_mode='FIXED';scene.render.threads=2;scene.cycles.use_denoising=False;scene.render.resolution_x=820;scene.render.resolution_y=560;scene.render.resolution_percentage=100;scene.render.image_settings.file_format='PNG';scene.render.film_transparent=False
 scene.world=scene.world or bpy.data.worlds.new('UnderwaterStudio');scene.world.use_nodes=True;scene.world.node_tree.nodes['Background'].inputs[0].default_value=(.028,.075,.11,1);scene.world.node_tree.nodes['Background'].inputs[1].default_value=.40;scene.view_settings.view_transform='AgX';scene.view_settings.look='AgX - Medium High Contrast';scene.view_settings.exposure=.05
 # Right-facing, slight dorsal/head perspective, real mesh and actual atlas.
 camd=bpy.data.cameras.new('BeautyCamera_'+view);cam=bpy.data.objects.new('BeautyCamera_'+view,camd);scene.collection.objects.link(cam)
 coords={'Beauty':((2.45,-2.52,.08) if s.get('boss')else (.76,-2.6,.54)),'Side':(0,-2.9,.06),'Front':(2.7,-.20,.05),'Back':(-2.7,-.30,.18),'RearQuarter':(-1.8,-2.65,.40),'EyeClose':(.54,-1.6,.14),'Top':(.14,-.75,2.9)};target=Vector((.395*L,0,.06*L)) if view=='EyeClose'else Vector((0,0,0));loc=target+Vector((.46,-1.55,2.85)if s.get('flatfish')and view=='Beauty'else (1.08,-2.1,1.58)if s.get('monk')and view=='Beauty'else (1.5,-2.35,1.12)if s.get('box')and view=='Beauty'else (.95,-2.4,.78)if s.get('porcupine')and view=='Beauty' else coords[view])*L;cam.location=loc;cam.rotation_euler=(target-loc).to_track_quat('-Z','Y').to_euler();camd.type='ORTHO';camd.ortho_scale=L*((2.10 if view in ['Beauty','Side'] else 1.82) if s.get('angel') else (1.20 if view in ['Beauty','Side','Top','RearQuarter']else .52 if s.get('boss')and view=='Front'else .37 if s.get('boss')and view=='EyeClose'else .94));scene.camera=cam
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
 a=argparse.ArgumentParser();a.add_argument('--species',default='SWORDFISH');a.add_argument('--lod',type=int,default=-1);a.add_argument('--no-render',action='store_true');a.add_argument('--views',default='Beauty');args=a.parse_args(sys.argv[sys.argv.index('--')+1:] if '--'in sys.argv else [])
 for sp in args.species.split(','):
  sp=sp.upper();s=SPEC[sp];o=ROOT/'models'/s['key'];o.mkdir(parents=True,exist_ok=True);res=[]
  for lod in ([0,1,2]if args.lod<0 else [args.lod]):
   bpy.ops.wm.read_factory_settings(use_empty=True);atlas=o/'textures';imgs,files=maps(s,sp,atlas,512 if not s.get('boss')else 1024);mat=mat_for(s,imgs);obj,m=geom(sp,s,lod,mat);arm,actions=rig(sp,s,obj,m);name=s['key']+('' if lod==0 else '_LOD'+str(lod));path=o/(name+'.glb');select_export(obj,arm,path);stats=parse_glb(path);coords=np.array([v.co[:]for leaf in obj for v in leaf.data.vertices]);stats.update({'variant':name,'restBounds':{'min':coords.min(axis=0).tolist(),'max':coords.max(axis=0).tolist(),'dimensions':(coords.max(axis=0)-coords.min(axis=0)).tolist()},'periods':{act.name:dur/30 for act,dur in actions},'sourceMethod':s['source'],'integratedEyeApertures':[{'surfacePoint':p,'outwardNormal':n,'sharedBoundaryVertexCount':count}for p,n,count in m.boss_eye_markers]});res.append(stats);(o/(name+'_stats.json')).write_text(json.dumps(stats,indent=2));print('V12_MODEL',sp,lod,stats,flush=True)
   if lod==0:
    bpy.context.preferences.filepaths.save_version=0
    # Scene is saved before any preview cameras/lights. Editable original source.
    bpy.ops.wm.save_as_mainfile(filepath=str(o/(name+'.blend')))
    if not args.no_render:
     for view in args.views.split(','):render(s,sp,o/(name+'_'+view+'.png'),arm,actions,view,1)
  (o/(s['key']+'_manifest.json')).write_text(json.dumps({'species':sp,'axis':'Blender +X nose,+Z up; GLB +X nose,+Y up','canonicalLength':s['L'],'canonicalRadius':s['R'],'ProposedVisualOnlyEnvelopeNotCatalogStats':True,'NativeGlassAlphaParityPending':bool(s.get('glass')),'originalReference':s['source'],'variants':res,'note':'Local source only; actual Blender reimport/skin/animation test and Studio validation pending.'},indent=2))
if __name__=='__main__':main()
