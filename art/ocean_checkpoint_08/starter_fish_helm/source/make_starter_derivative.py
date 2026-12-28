"""Prepare isolated derivative of our own prior approved artist workflow.
Original source remains untouched. New species specs, anatomy, pigments,
rig clip durations only; all new meshes procedural and reference-inspired."""
from pathlib import Path
import hashlib
P=Path(__file__).resolve().parent;old=P.parent.parent/'creatures/source/build_creatures.py';s=old.read_text()
start=s.index('SPEC={');end=s.index('\nLOD=',start);s=s[:start]+'from starter_specs import SPEC\nimport sys\nsys.path.insert(0,str(Path(__file__).parent))\n'+s[end:]
# sys.path before species module when Blender --python.
s=s.replace('from starter_specs import SPEC\nimport sys\nsys.path.insert(0,str(Path(__file__).parent))','sys.path.insert(0,str(Path(__file__).parent))\nfrom starter_specs import SPEC')
code="""
 if sp=='HARLEQUIN_RASBORA':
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
"""
s=s.replace(" if sp=='PEBBLEFIN':\n  # Deep orange",code+" elif sp=='PEBBLEFIN':\n  # Deep orange",1)
# Palette distinct fins. Entire geometry is solid original low-poly with
# authoring roughness; no photo scale maps or displacement.
s=s.replace(" mask=(U>.735)&(V<.517);rgb=np.where", """ if sp=='BRISTLENOSE_PLECO':
  band=(1-smooth(abs(np.sin(math.pi*(fv*3.25+.18*np.cos(fu*math.tau)))),.17,.36));fin=mix(fin,np.array([.16,.18,.085]),band*.80)
 if sp=='HARLEQUIN_RASBORA':fin=mix(fin,np.array([.36,.15,.095]),smooth(fv,.74,.99)*.68)
 if sp=='GREEN_SWORDTAIL':fin=mix(fin,np.array([.16,.26,.09]),smooth(fv,.85,1.0)*.85)
 if sp=='MARBLED_HATCHETFISH':fin=mix(fin,np.array([.34,.30,.22]),smooth(fv,.74,1.0)*.50)
 mask=(U>.735)&(V<.517);rgb=np.where""")
s=s.replace("filedata={'BaseColor':rgb,'Normal':norm,'ORM':orm","filedata={'BaseColor':rgb,'Normal':norm,'ORM':orm")
# Explicit glassfish only: actual RGBA embedded alpha material. No bones,
# organs or photographic X-ray; eye, mouth and skin edge opaque enough.
s=s.replace("if s.get('glow'):filedata.update", """if s.get('glass'):
  alpha=np.ones_like(rough);body=(U<.735);fins=(U>.735)&(V<.517)
  flankalpha=.62+.29*smooth(top,.48,.88)+.19*smooth(-top,.38,.88)+.26*(1-smooth(t,.17,.32))
  alpha=np.where(body,np.clip(flankalpha,.58,1.),alpha);alpha=np.where(fins,.52+.30*smooth(fv,.65,.97),alpha)
  filedata['BaseColor']=np.concatenate([rgb,np.clip(alpha,0,1)[...,None]],axis=-1)
 if s.get('glow'):filedata.update""")
s=s.replace("texc=tex('BaseColor',(-650,260));l.new(texc.outputs['Color'],p.inputs['Base Color'])","texc=tex('BaseColor',(-650,260));l.new(texc.outputs['Color'],p.inputs['Base Color'])\n if s.get('glass'):\n  l.new(texc.outputs['Alpha'],p.inputs['Alpha']);m.surface_render_method='DITHERED'")
# Actual distinctive silhouette pleco body underside, no floating or
# exaggerated eyes; other profile topology unchanged.
s=s.replace("z=(h if sin>=0 else b)*sin\n if s.get('armor')","z=(h if sin>=0 else b)*sin\n if s.get('pleco') and sin<0:z=-b*min(1.,abs(sin)*1.42)\n if s.get('armor')")
s=s.replace("rows,rad,nu,nv,eyeN,lineN=LOD[lod]","rows,rad,nu,nv,eyeN,lineN=LOD[lod]\n if s.get('kuhli'):rows,rad,nu,nv,eyeN,lineN=[(38,14,9,3,10,8),(26,12,7,2,8,6),(17,10,5,2,6,5)][lod]")
s=s.replace("if sp=='GLOWGILL':pshape=","if s.get('hatchet'):pshape=[(p0,w*.78,-.020),(p0+.05,w+.10,.035),(p0+.11,w+ext,.105),(p0+fnlen,w+ext*.77,.12),(p0+fnlen*.90,w+ext*.46,.054),(p0+th,w*.80,-.030)]\n  if s.get('pleco'):pshape=[(p0,w*.80,-.025),(p0+.056,w+ext*.86,-.040),(p0+.12,w+ext,-.065),(p0+fnlen,w+ext*.56,-.071),(p0+.12,w*.86,-.046),(p0+th,w*.80,-.032)]\n  if sp=='GLOWGILL':pshape=")
# Attached real tiny snout appendages and suckermouth ring specific to
# catfish / loach. Keep within nose-to-tail canonical extents.
ins="""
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
"""
s=s.replace(" # Creature source metadata. Engine authority remains canonical and invisible.",ins+" # Creature source metadata. Engine authority remains canonical and invisible.")
# More modest source-res inspection; genuine current art render.
s=s.replace("scene.cycles.samples=32 if not s.get('boss')else 48","scene.cycles.samples=24 if not s.get('boss')else 48").replace("scene.render.resolution_x=1320;scene.render.resolution_y=900","scene.render.resolution_x=900;scene.render.resolution_y=610")
# Better dark navy studio for glass visibility and warm clean style.
s=s.replace("scene.world.node_tree.nodes['Background'].inputs[0].default_value=(.028,.075,.11,1)","scene.world.node_tree.nodes['Background'].inputs[0].default_value=(.028,.075,.11,1)")
s=s.replace("if lod==0:\n    # Scene is saved","if lod==0:\n    bpy.context.preferences.filepaths.save_version=0\n    # Scene is saved")
s=s.replace("canonicalRadius':s['R']","canonicalRadius':s['R'],'ProposedVisualOnlyEnvelopeNotCatalogStats':True,'NativeGlassAlphaParityPending':bool(s.get('glass'))")
s=s.replace("Original procedural V12 fish; own previous Blender source methods reused with new morphology/material/rig","Original prospective starter fish; own approved procedural topology/rig method with new reference-inspired anatomy, pigments and fins; no active catalog")
(P/'build_creatures.py').write_text(s)
print('Derivative source',hashlib.sha256((P/'build_creatures.py').read_bytes()).hexdigest(),'from',hashlib.sha256(old.read_bytes()).hexdigest())
# Independent validation copies retain all original assertions. Runtime source
# path updated to exact current local canonical source where fallback motion
# for new model IDs remains explicit benchmark, not new runtime profiles.
for n in ('verify_creatures.py','verify_eye_topology.py','verify_native_motion.py'):
 t=(old.parent/n).read_text()
 if n=='verify_native_motion.py':t=t.replace('ocean_v12_radial_candidate/src/subcapture/CreatureMotion.luau','ocean_v12_ambient_integrated/src/subcapture/CreatureMotion.luau')
 (P/n).write_text(t)
