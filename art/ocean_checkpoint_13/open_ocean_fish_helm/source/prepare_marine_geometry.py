"""Isolated derivative of the already user-accepted original starter artist
pipeline. Distinct marine profiles, natural pigments and functional fin/bind
geometry only. No changes to live CreatureMotion/catalog or older art.
"""
from pathlib import Path
import hashlib
P=Path(__file__).resolve().parent
old=P.parent.parent/'starter_fish_helm/source/build_creatures.py'
s=old.read_text().replace('from starter_specs import SPEC','from marine_specs import SPEC')
s=s.replace('Original prospective starter fish; own approved procedural topology/rig method with new reference-inspired anatomy, pigments and fins; no active catalog','Original advanced marine visual candidate; real species-inspired procedural morphology and skin; no active catalog')
# New real marine coloring. Original procedural 512px atlas, flat normal,
# deliberate broad coloration, not photo or scale displacement.
c="""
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
"""
s=s.replace(" if sp=='HARLEQUIN_RASBORA':\n  # True species",c+" elif sp=='HARLEQUIN_RASBORA':\n  # True species",1)
s=s.replace(" mask=(U>.735)&(V<.517);rgb=np.where", """ if sp=='MAHI_MAHI':fin=mix(fin,np.array([.11,.62,.48]),smooth(fv,.52,.98)*.48)
 if sp=='HALIBUT':fin=mix(fin,np.array([.16,.19,.105]),smooth(fv,.60,1.)*.45)
 if sp in ('PORCUPINEFISH','BOXFISH'):
  fin=mix(fin,np.array([.12,.14,.12]),(1-smooth(abs(np.sin(math.pi*(fu*4.6+.18*fv))),.24,.37))*smooth(fv,.26,.72)*.40)
 mask=(U>.735)&(V<.517);rgb=np.where""",1)
# Distinct faceted hard carapace; no sphere-shaped boxfish.
s=s.replace(" return xyz(s,t,(w+off)*cos,z+off*sin)",""" if s.get('box'):
  amt=smooth_num(t,.038,.115)*(1-smooth_num(t,.635,.735));exp=1-.67*amt
  c=math.copysign(abs(cos)**exp,cos);ss=math.copysign(abs(sin)**exp,sin)
  return xyz(s,t,(w+off)*c,((h if sin>=0 else b)+off)*ss)
 return xyz(s,t,(w+off)*cos,z+off*sin)""",1)
# Actual eye apertures support independently positioned sites. Two right-side
# halibut eye openings occupy non-overlapping longitudinal skin patches.
s=s.replace("for side in (1,-1):\n   ac=ac0 if side==1 else math.pi-ac0;e=.0004;Lt=", """sites=[(et,ac0,er,1),(et,math.pi-ac0,er,-1)] if not s.get('eyeSites')else [(t,a,r,1)for t,a,r in s['eyeSites']]
  for et,ac,er,side in sites:
   R=er*L*.80;e=.0004;Lt=""",1)
s=s.replace("patches.append((side,ac,dt,da,i0,i1,j0,j1))","""assert not any(max(i0,x[6])<min(i1,x[7]) and max(j0,x[8])<min(j1,x[9])for x in patches),(s['key'],'eye patch overlap',self.lod)
   patches.append((side,et,ac,R,dt,da,i0,i1,j0,j1))""",1)
s=s.replace("for side,ac,dt,da,i0,i1,j0,j1 in patches","for side,et,ac,R,dt,da,i0,i1,j0,j1 in patches")
# Body rigidity, tail motion and actual skeletal origins distinct for long bill
# and solid compact carapaces. No nonexistent pelvic fins/rig on requested taxa.
s=s.replace(" if s.get('boss'):nodes=[(.085", """ if s.get('bill'):nodes=[(.315,'Head'),(.42,'Spine_01'),(.51,'Spine_02'),(.60,'Spine_03'),(.70,'Spine_04'),(.80,'Tail_01'),(.89,'Tail_02'),(.99,'Tail_03')]
 if s.get('box')or s.get('porcupine'):nodes=[(.54,'Head'),(.64,'Spine_01'),(.72,'Spine_02'),(.78,'Spine_03'),(.82,'Spine_04'),(.865,'Tail_01'),(.94,'Tail_02'),(.99,'Tail_03')]
 if s.get('boss'):nodes=[(.085""",1)
s=s.replace(" if s.get('kuhli'):rows,rad", """ if s.get('flatfish'):rows,rad,nu,nv,eyeN,lineN=[(48,24,12,3,10,8),(34,20,9,2,8,6),(26,16,6,2,6,5)][lod]
 if s.get('bill')or s.get('box')or s.get('porcupine')or s.get('monk'):rows,rad,nu,nv,eyeN,lineN=[(34,20,10,3,10,9),(24,14,8,2,8,7),(17,12,5,2,6,5)][lod]
 if s.get('box')and lod==2:rad=16
 if s.get('kuhli'):rows,rad""",1)
s=s.replace("  if s.get('hatchet'):pshape=", """  if s.get('monk'):pshape=[(p0,w*.79,-.024),(p0+.045,w+ext*.60,-.032),(p0+.09,w+ext,-.053),(p0+.14,w+ext*.96,-.083),(p0+fnlen,w+ext*.40,depth),(p0+th,w*.80,-.038)]
  if s.get('hatchet'):pshape=""",1)
s=s.replace("name,'Spine_01')\n  pt,ext0,ln", "name,'Head'if s.get('box')or s.get('porcupine')else 'Spine_01')\n  if s.get('noPelvic'):continue\n  pt,ext0,ln",1)
insert="""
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
   p=surface(s,t,a,-.0035);n=Vector((-.35,math.cos(a),math.sin(a))).normalized();extent=L*(.030+.011*((i+j*3)%4)/3)
   pts=[p,p+n*extent*.48+Vector((-.008*L,0,0)),p+n*extent+Vector((-.016*L,0,0))]
   m.tube(pts,L*.0065,5 if lod==0 else 4,SW['barbel'],True)
 if s.get('flatfish'):
  # Actual X-axis orientation change of every weighted vertex, attached
  # bone origin and stitched eye witness, so both adult eyes face UP.
  def rot(v):return Vector((v[0],-v[2],v[1]))
  m.v=[tuple(rot(v))for v in m.v]
  m.bind={n:(rot(a),rot(b),parent)for n,(a,b,parent)in m.bind.items()}
  m.boss_eye_markers=[(tuple(rot(p)),tuple(rot(n)),ct)for p,n,ct in m.boss_eye_markers]
"""
s=s.replace(" # Creature source metadata. Engine authority remains canonical and invisible.",insert+" # Creature source metadata. Engine authority remains canonical and invisible.",1)
s=s.replace(" if s.get('boss'):nodes=[('Head',.015,.18)", """ if s.get('bill'):nodes=[('Head',.015,.315),('Spine_01',.315,.42),('Spine_02',.42,.51),('Spine_03',.51,.60),('Spine_04',.60,.70),('Tail_01',.70,.83),('Tail_02',.83,.93),('Tail_03',.93,.995)]
 if s.get('box')or s.get('porcupine'):nodes=[('Head',.015,.54),('Spine_01',.54,.64),('Spine_02',.64,.72),('Spine_03',.72,.78),('Spine_04',.78,.82),('Tail_01',.82,.87),('Tail_02',.87,.94),('Tail_03',.94,.995)]
 if s.get('boss'):nodes=[('Head',.015,.18)""",1)
# Camera is appropriate for true horizontal flatfish and low broad monkfish.
s=s.replace("scene.cycles.samples=24 if not s.get('boss')else 48","scene.cycles.samples=20 if not s.get('boss')else 48;scene.render.threads_mode='FIXED';scene.render.threads=2")
s=s.replace("scene.render.resolution_x=900;scene.render.resolution_y=610","scene.render.resolution_x=820;scene.render.resolution_y=560")
s=s.replace("target=Vector((.395*L,0,.06*L)) if view=='EyeClose'", """target=Vector((.395*L,0,.06*L)) if view=='EyeClose'""")
s=s.replace("loc=target+Vector(coords[view])*L;", """loc=target+Vector((.46,-1.55,2.85)if s.get('flatfish')and view=='Beauty'else (1.08,-2.1,1.58)if s.get('monk')and view=='Beauty'else (1.5,-2.35,1.12)if s.get('box')and view=='Beauty'else (.95,-2.4,.78)if s.get('porcupine')and view=='Beauty' else coords[view])*L;""",1)
# Physically seat new fine gill/lip overlays against the ACTUAL coarse
# polygon surface (analytic loft can differ from a decimated skin chord).
s=s.replace('from mathutils import Vector, Quaternion','from mathutils import Vector, Quaternion\nfrom mathutils.bvhtree import BVHTree',1)
s=s.replace("split=len(m.f)if s.get('boss')else None;L=s['L'];", '''split=len(m.f)if s.get('boss')else None;L=s['L'];
 skinBVH=BVHTree.FromPolygons([Vector(p)for p in m.v],m.f,all_triangles=True)
 def snap_skin(p,offset=.00013):
  p=Vector(p);q,n,idx,dist=skinBVH.find_nearest(p);assert q is not None
  exterior=Vector((0,p.y,p.z))
  if exterior.length>.0001 and n.dot(exterior)<0:n=-n
  return q+n*(offset*L)
''',1)
s=s.replace('pts.append(surface(s,t,a if side>0 else math.pi-a,.0004))','pts.append(snap_skin(surface(s,t,a if side>0 else math.pi-a,.0004)))',1)
s=s.replace('pts.append(surface(s,t,arc if side>0 else math.pi-arc,.0012))','pts.append(snap_skin(surface(s,t,arc if side>0 else math.pi-arc,.0012)))',1)
s=s.replace('m.tube([p+Vector((0,0,-.0028*L)) for p in pts[:max(4,len(pts)//2)]],','m.tube([snap_skin(p+Vector((0,0,-.0028*L))) for p in pts[:max(4,len(pts)//2)]],',1)
s=s.replace('sign*math.pi/2,-.0044)','sign*math.pi/2,-.0100)').replace('p0+th*u,a,-.004)','p0+th*u,a,-.010)').replace('pt+.045*u,a0,-.002)','pt+.045*u,a0,-.014)')
s=s.replace('p=surface(s,t,a,-.0035);n=Vector((-.35','p=surface(s,t,a,-.010);n=Vector((-.35')

# Raw descriptive metadata records only artist shape candidate, not authority.
s=s.replace("a.add_argument('--species',default='PEBBLEFIN')","a.add_argument('--species',default='SWORDFISH')")
out=P/'build_creatures.py';out.write_text(s);compile(s,str(out),'exec')
print('Marine derivative',hashlib.sha256(out.read_bytes()).hexdigest(),'from exact accepted starter artist',hashlib.sha256(old.read_bytes()).hexdigest())
