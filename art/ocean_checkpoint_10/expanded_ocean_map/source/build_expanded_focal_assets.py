"""Original source-only landmark art for the existing game map.
Two distinct giant focal silhouettes: West Deep mineral escarpment and
central Rootmaze drowned elevated causeway. Actual ground-origin meshes,
near/far topology, fresh glTF verification and real Blender source renders.
No native assets, active colliders, new routes, spawns or hazards.
"""
import bpy,math,random,json,hashlib,sys,struct
from pathlib import Path
from mathutils import Vector
P=Path(__file__).resolve().parents[1];M=P/'models';R=P/'reports';I=P/'previews'
args=sys.argv[sys.argv.index('--')+1:] if '--' in sys.argv else []
keys=['Habitat_ColossalCrystalEscarpment_A','Landmark_DrownedStoneCauseway_A']
selected=[a for a in args if a in keys];keys=selected or keys
U=P.parent/'majestic_environment/source/build_majestic_environment.py'
ns={'__file__':str(U),'sys':sys};exec(U.read_text().split('\ndef crown(lod):')[0],ns)
mesh,prism,tube,mat,box=ns['mesh'],ns['prism'],ns['tube'],ns['mat'],ns['box']
def sha(p):return hashlib.sha256(p.read_bytes()).hexdigest()
def reset():bpy.ops.wm.read_factory_settings(use_empty=True);bpy.context.preferences.filepaths.save_version=0
def tri(o):o.data.calc_loop_triangles();return len(o.data.loop_triangles)
def bounds(obs):
 pts=[o.matrix_world@v.co for o in obs for v in o.data.vertices];return [min(p[i]for p in pts)for i in range(3)],[max(p[i]for p in pts)for i in range(3)],max(math.hypot(p.x,p.y)for p in pts)
def rock_column(name,base,rx,ry,h,palette,seed,lod=False):
 rng=random.Random(seed);n=6 if lod else 8;phase=rng.uniform(-.3,.3);rvar=[rng.uniform(.80,1.12)for _ in range(n)];angles=[phase+i*math.tau/n for i in range(n)]
 levels=[(0,.91),(.09,1.0),(.27,.93),(.52,1.04),(.71,.86),(.9,.81),(1,.76)] if not lod else [(0,.91),(.14,1),(.57,.92),(.86,.82),(1,.76)]
 vs=[];fs=[];mi=[];bx,by,bz=base
 for j,(t,rad) in enumerate(levels):
  drift=(j/(len(levels)-1))*.50
  for k,(a,r) in enumerate(zip(angles,rvar)):
   ar=a+.035*j*math.sin(k*1.7+seed)
   z=bz+h*t+(0 if j==0 else .21*math.sin(k*2.2+j*.69))
   vs.append((bx+rx*r*rad*math.cos(ar)+drift,by+ry*r*rad*math.sin(ar)-.19*drift,z))
 fs.append(tuple(reversed(range(n))));mi.append(0)
 for j in range(len(levels)-1):
  for k in range(n):
   a=j*n+k;b=j*n+(k+1)%n;fs.append((a,b,b+n,a+n))
   mi.append((j//2+k+seed)%len(palette) if j in (1,3,5)and not lod else (k+seed)%min(3,len(palette)))
 fs.append(tuple((len(levels)-1)*n+k for k in range(n)));mi.append(min(3,len(palette)-1))
 return mesh(name,vs,fs,palette,mi)
def slab(name,outline,z0,z1,palette,seed):
 rng=random.Random(seed);n=len(outline);vs=[(x,y,z0)for x,y in outline]+[(x*.98,y*.98,z1+rng.uniform(-.14,.14))for x,y in outline];fs=[tuple(reversed(range(n))),tuple(range(n,n*2))]+[(i,(i+1)%n,(i+1)%n+n,i+n)for i in range(n)];return mesh(name,vs,fs,palette,[0,1]+[(i+seed)%len(palette)for i in range(n)])
def blade(name,base,h,r,lean,palette,seed,lod=False,aspect=(1.0,.82)):
 rng=random.Random(seed);n=6 if not lod else 5;phase=rng.random()*math.tau;angs=[phase+i*math.tau/n for i in range(n)];rv=[rng.uniform(.86,1.13)for _ in angs]
 levels=[(0,.76,0),(.10,1.0,.12),(.42,.92,.45),(.73,.91,.73),(.90,.72,.91)] if not lod else [(0,.76,0),(.12,1,.15),(.68,.92,.67),(.88,.72,.89)]
 bx,by,bz=base;vs=[];fs=[];mi=[]
 for j,(a,rp,t)in enumerate(levels):
  for k,(angle,mul)in enumerate(zip(angs,rv)):
   ar=angle+.019*j*math.sin(k*1.7+seed);vs.append((bx+r*rp*mul*math.cos(ar)*aspect[0]+lean[0]*t,by+r*rp*mul*math.sin(ar)*aspect[1]+lean[1]*t,bz+h*a+(0 if j==0 else .08*math.sin(k+j))))
 fs.append(tuple(reversed(range(n))));mi.append(0)
 for j in range(len(levels)-1):
  for k in range(n):
   k0=j*n+k;k1=j*n+(k+1)%n;fs.append((k0,k1,k1+n,k0+n))
   # broad saturated luminous facets, a restrained strong mineral seam,
   # not a flat homogeneous white luminous solid
   mi.append((k+int(j>1))%len(palette))
 center=len(vs);vs.append((bx+lean[0],by+lean[1],bz+h))
 for k in range(n):fs.append(((len(levels)-1)*n+k,(len(levels)-1)*n+(k+1)%n,center));mi.append((k+1)%len(palette))
 return mesh(name,vs,fs,palette,mi)
def crystal_escarpment(lod):
 dark=mat('Escarpment dark indigo basalt',(.067,.116,.192))
 navy=mat('Layered deep slate',(.095,.166,.254))
 bluegrey=mat('Fracture cold teal stone',(.142,.226,.305))
 ledge=mat('Worn basalt exposed mineral',(.175,.255,.330))
 black=mat('Deep fracture cleft',(.018,.038,.075))
 stone=[dark,navy,bluegrey,ledge,black]
 cb=[mat('Cobalt blue crystal deep facets',(.025,.115,.48),.29,.15),mat('Vivid electric sapphire crystal',(.035,.27,.83),.29,.36),mat('Bright cyan luminous mineral face',(.075,.57,.94),.25,1.04),mat('Sapphire darker edge',(.038,.26,.56),.31,.14)]
 cv=[mat('Indigo amethyst shadow facet',(.16,.035,.42),.31,.15),mat('Violet mineral broad face',(.40,.085,.73),.28,.40),mat('Luminescent pale amethyst facet',(.59,.24,.89),.27,.86),mat('Deep violet fracture edge',(.23,.08,.56),.30,.25)]
 ct=[mat('Deep turquoise mineral',(.018,.23,.40),.31,.16),mat('Seafoam cyan brilliant facet',(.042,.48,.74),.29,.39),mat('Aqua bright emissive mineral core',(.115,.78,.89),.26,.97),mat('Blue-green crystal edge',(.035,.41,.49),.28,.25)]
 # Irregular, massive stepped base, not a neat display plinth.
 slab('Rocks_FusedFooting',[(-9.8,-3.7),(-7.2,-6.0),(-3.0,-6.8),(2.4,-6.15),(7.6,-5.05),(10.0,-2.9),(9.7,2.1),(6.9,4.5),(.7,5.35),(-6.9,4.6),(-9.4,2.7)],-.04,.72,stone,11)
 slab('Rocks_LowerSlopingTerrace',[(-8.65,-3.55),(-6.25,-5.25),(-.6,-5.6),(5.3,-4.6),(8.9,-2.1),(8.4,1.3),(4.2,3.8),(-4.1,4.4),(-8.45,1.55)],.34,2.65,stone,12)
 # Coherent jointed rock face: broad closely interlocking columns form
 # one asymmetric cliff, horizontal strata and massive edge buttresses.
 cols=[(-7.2,.95,2.95,3.2,23.9),(-4.2,2.0,3.30,3.0,33.4),(-.4,2.25,3.28,2.85,28.7),(3.10,2.07,3.02,3.0,22.0),(6.38,1.27,2.7,2.8,14.6),(-6.65,-1.72,2.45,2.12,16.5),(-2.85,-1.54,2.65,2.55,17.4),(1.15,-1.38,2.5,2.35,14.0),(5.4,-1.2,2.35,2.1,10.0)]
 for j,(x,y,rx,ry,h) in enumerate(cols):rock_column('Rocks_BasaltJointedMass_%02d'%j,(x,y,1.1),rx,ry,h-1.1,stone,500+j,lod)
 # Massive horizontal broken shelves integrate the otherwise vertical
 # fracture forms and give a real canyon strata silhouette.
 for j,(p,z0,z1) in enumerate([
  ([(-9.0,-2.5),(-6.4,-3.9),(-1.7,-3.9),(1.2,-2.4),(-1.6,1.0),(-7.9,1.2)],7.4,9.25),
  ([(-6.5,-2.1),(-2.4,-3.0),(1.7,-2.2),(4.1,-.8),(2.3,1.2),(-5.8,1.9)],13.4,15.2),
  ([(.4,-1.0),(5.7,-2.4),(8.4,-.5),(7.0,2.5),(2.2,3.7)],8.2,10.5),
  ([(-4.4,.2),(-.8,-1.3),(2.6,-.2),(2.5,2.7),(-3.6,3.7)],21.0,23.0)
 ]):slab('Rocks_FracturedRaisedLayer_%d'%j,p,z0,z1,stone,90+j)
 # Actual giant intergrown crystals on the front mineral fracture, long
 # diagonal blade faces on the cliff rather than another radial Crown.
 majors=[
 ("DiagonalSapphire",(-2.65,-2.00,12.5),30.45,2.28,(-3.70,-2.75),cb,(1.12,.74)),
 ("DiagonalViolet",(1.15,-1.63,16.88),26.42,2.08,(3.55,-2.05),cv,(1.17,.70)),
 ("BlueCliffCrest",(-.34,.42,25.1),17.7,1.34,(.82,-1.40),cb,(.93,.78)),
 ("CyanSlopingLeft",(-5.73,-1.79,8.6),18.9,1.67,(-2.30,-1.42),ct,(1.05,.75)),
 ("VioletFractureTip",(3.82,.45,11.8),18.0,1.46,(1.60,-1.21),cv,(1.18,.71)),
 ("CyanLowFlank",(5.15,-1.91,5.6),17.2,1.65,(2.22,-2.0),ct,(1.12,.80)),
 ]
 for j,(n,b,h,r,l,pa,asp) in enumerate(majors):blade('GiantMineral_'+n,b,h,r,l,pa,900+j,lod,asp)
 # Actual visible uneven mineral matrix sockets wrap the base of the
 # two immense diagonal blades. These are grown fractured rock lobes,
 # not uniform display collars: both physically touch grown mineral and
 # underlying cliff, making rooted crystal growth visually obvious.
 rock_column('Rocks_SapphireFracturedMatrix',(-3.03,-3.02,10.84),2.04,1.43,3.22,[navy,bluegrey,ledge,black],2011,lod)
 rock_column('Rocks_VioletFracturedMatrix',(.80,-1.48,13.25),2.30,1.96,5.55,[navy,bluegrey,ledge,black],2013,lod)
 minors=[(-7.12,-3.35,2.4,7.3,.78,(-1.1,-.65),ct),(-4.85,-3.44,6.3,9.1,.85,(-1.18,-.62),cb),(-1.80,-4.1,2.28,8.6,.91,(.72,-.44),cv),(1.25,-3.28,8.88,8.47,.82,(1.2,-.72),cb),(3.72,-3.53,2.38,6.6,.71,(1.1,-.32),ct),(6.42,-2.88,3.16,8.2,.89,(1.27,-.36),cv),(-4.65,-2.65,18.0,5.4,.61,(-.85,-1.1),ct)]
 for j,(x,y,z,h,r,l,pa) in enumerate(minors):
  if lod and j in (2,4,6):continue
  blade('MinorMineral_Intergrowth_%02d'%j,(x,y,z),h,r,l,pa,1031+j,lod,(1.06,.77))
 # Sparse actual attached fractured mineral slabs at base, not floating glows.
 if not lod:
  for j,(x,y,r,h)in enumerate([(-8.45,-2.7,.78,1.8),(-6.0,-5.15,.70,2.0),(-.3,-5.20,.71,1.8),(2.8,-4.9,.80,2.5),(6.6,-3.85,.68,2.2),(8.3,-1.0,.75,1.7)]):
   prism('Rocks_FractureDebris_%d'%j,(x,y,.38),r,r*.74,h,6,stone,seed=144+j)
 return {'ActualArtFamily':'Deep colossal jointed basalt crystal escarpment','SourceCandidatePositionRoblox':[-306,-124.96,388],'SourceCandidateYawDeg':82,'ReservedHorizontalRadius':12,'ProposedHeight':44,'FrontDirection':'Blender -Y transported to Roblox +Z at yaw82 toward actual west descent; no active collision or collectible','Design':'Massive intergrown luminous cyan, sapphire, violet blades on one dark layered basalt cliff, not a radial crown.'}
def stone_block(name,c,s,ms,seed=1,angle=0):
 # Closed irregular chamfered carved masonry with actual broad planes.
 x,y,z=c;dx,dy,dz=s;ca,sa=math.cos(angle),math.sin(angle);rng=random.Random(seed);vs=[]
 shape=[(-.42,-.50),(.43,-.49),(.50,-.37),(.49,.40),(.36,.50),(-.40,.49),(-.50,.37),(-.49,-.39)];shape=[(a+rng.uniform(-.026,.026),b+rng.uniform(-.019,.019))for a,b in shape]
 for h,fac in ((-.50,.93),(-.38,1),(.38,1),(.50,.92)):
  for a,b in shape:
   u=a*dx*fac;v=b*dy*fac;vs.append((x+u*ca-v*sa,y+u*sa+v*ca,z+h*dz+(rng.uniform(-.025,.025)*dz if h==.5 else 0)))
 n=len(shape);fs=[tuple(reversed(range(n)))];mi=[0]
 for i in range(3):
  for j in range(n):fs.append((i*n+j,i*n+(j+1)%n,(i+1)*n+(j+1)%n,(i+1)*n+j));mi.append((1 if (j+seed)%5==0 else (2 if (j+seed+i)%13==0 else 0))%len(ms))
 fs.append(tuple(3*n+j for j in range(n)));mi.append(min(1,len(ms)-1));return mesh(name,vs,fs,ms,mi)
def arch_segment(name,cx,cz,rad,thick,start,end,depth,mats,seed,lod=False):
 # True voussoir ring sector extruded through y, closed organic masonry.
 # by design a broken elevated causeway, not an active passage.
 rng=random.Random(seed);n=4 if lod else 6;vs=[]
 for y in (-depth/2,depth/2):
  for rr in (rad,rad+thick):
   for j in range(n+1):
    a=start+(end-start)*j/n;vs.append((cx+rr*math.cos(a),y,cz+rr*math.sin(a)))
 k=n+1;fs=[];mi=[]
 for j in range(n):
  fs.extend([(j,j+1,k+j+1,k+j),(2*k+j,3*k+j,3*k+j+1,2*k+j+1),(j,2*k+j,2*k+j+1,j+1),(k+j,k+j+1,3*k+j+1,3*k+j)])
  mi.extend([j%len(mats),(j+1)%len(mats),0,1])
 fs.extend([(0,k,3*k,2*k),(n,2*k+n,3*k+n,k+n)]);mi.extend([2,1]);return mesh(name,vs,fs,mats,mi)
def causeway(lod):
 base=mat('Rootmaze aged earthy limestone masonry',(.253,.231,.165));sand=mat('Weathered warm sediment stone',(.34,.30,.214));stone=mat('Ancient pale chipped sandstone',(.43,.37,.265));dark=mat('Dark broken carved masonry shale',(.155,.166,.116));moss=mat('Freshwater dark olive root moss',(.085,.19,.055));green=mat('Golden green ancient algae patches',(.18,.31,.085));root=mat('Petrified dark amber freshwater root',(.17,.105,.055));rootlit=mat('Warm ochre gnarled roots',(.28,.182,.095));weather=mat('Weathered mineral moss tint stone',(.22,.251,.177));stonecols=[base,sand,stone,dark,weather]
 slab('Stone_RoughCausewayFoundation',[(-11.42,-1.88),(-8.90,-2.55),(-3.60,-2.84),(2.6,-2.55),(8.70,-2.70),(11.40,-1.92),(11.1,1.75),(8.4,2.60),(3.65,2.7),(-2.6,2.50),(-8.8,2.45),(-11.35,1.54)],-.04,.72,stonecols,44)
 # Four tall uneven pier remains, intentional stairs, carved slabs and varied
 # old masonry. Strong upper deck silhouette; no uniform simple pillars.
 piers=[(-8.95,0,15.3,3.15,3.9),(-3.05,.04,15.75,2.88,3.6),(3.24,-.1,12.9,2.65,3.7),(8.72,.05,10.9,2.66,3.5)]
 for j,(x,y,h,w,d) in enumerate(piers):
  stone_block('Stone_Pier_%d_Base'%j,(x,y,1.05),(w+1.0,d+.85,1.58),stonecols,600+j)
  stone_block('Stone_Pier_%d_Step'%j,(x,y,2.22),(w+.50,d+.36,1.0),stonecols,620+j)
  # broad irregular shaft layers, not dozens of little repetitious bricks.
  layers=4 if lod else 6
  for k in range(layers):
   bh=(h-2.90)/layers;z=2.60+bh*(k+.5);width=w*(1.0-.13*k/max(1,layers-1))*(1+.034*math.sin(k*1.8+j))
   stone_block('Stone_Pier_%d_Layer%d'%(j,k),(x+.074*math.sin(k*1.3+j),y,z),(width,d*.83,bh+.12),stonecols,641+j*13+k,angle=.029*math.sin(j+k))
  stone_block('Stone_Pier_%d_Capital'%j,(x,y,h-.42),(w+.60,d+.40,1.45),[sand,stone,base,weather],700+j)
  # actual large solid recessed-look ornamental relief slab, original
  # ancient wave-like inset geometry, not a sign or interactive object.
  if j in (0,2) or (not lod and j==1):
   stone_block('Stone_Pier_%d_FrontRelief'%j,(x,-d*.40,6.7),(w*.66,.26,3.1),[dark,sand,weather],720+j)
   stone_block('Stone_Pier_%d_ReliefCenter'%j,(x,-d*.435,6.7),(w*.31,.16,2.55),[stone,base],735+j,angle=.0)
 # One visually intact raised stone arch, neighboring broken curved remnants.
 # It is an optional art shoulder off real protected routes, never promised
 # as traversable. Full source mesh proof separate from runtime.
 for k in range(7 if not lod else 5):
  count=7 if not lod else 5;a=k*math.pi/count-.014;b=(k+1)*math.pi/count+.014
  arch_segment('Stone_FirstArch_Voussoir_%02d'%k,-6.0,12.35,2.48,.95,a,b,3.35,stonecols,780+k,lod)
 # Narrow gap, asymmetric half arch roots and missing crown.
 for k,(a,b) in enumerate([(0,.40),(.37,.80),(.77,1.13),(2.35,2.76),(2.73,math.pi)]):
  arch_segment('Stone_BrokenCentralArch_%d'%k,.10,10.52,2.42,.98,a,b,3.1,stonecols,805+k,lod)
 for k,(a,b) in enumerate([(0,.43),(.40,.78),(2.70,math.pi)]):arch_segment('Stone_EndBrokenArch_%d'%k,6.05,9.20,2.30,.90,a,b,3.0,stonecols,820+k,lod)
 # Real discontinuous broad raised walkway remnant with deeply broken edge.
 stone_block('Stone_ElevatedCausewayMainDeck',(-6.02,0,16.6),(7.95,4.17,1.31),[base,sand,stone,weather],840)
 stone_block('Stone_ElevatedCausewayLeftCap',(-8.4,0,17.31),(3.21,4.38,.40),[stone,sand,weather],841)
 stone_block('Stone_ElevatedCausewayBrokenEnd',(-2.33,0,16.2),(2.01,3.9,1.48),[base,sand,stone],842,angle=-.12)
 stone_block('Stone_RemnantDeckFragment',(3.25,0,13.22),(2.3,4.04,1.12),[base,sand,stone,weather],845,angle=.09)
 stone_block('Stone_RemnantDeckFarEnd',(8.76,.03,11.48),(2.69,3.75,1.20),[base,sand,stone],847,angle=.09)
 # Massive leaning broken parapet fragment and actual roots twisting around
 # stones; visually readable geometry distinct from prior small monolith.
 for j,(x,y,z,w,h,ang)in enumerate([(-8.6,1.83,18.05,1.95,1.2,-.06),(-5.4,1.86,17.75,1.50,1.22,.09),(-2.5,1.62,17.22,1.20,.85,.14),(3.33,1.54,14.00,1.10,.74,-.11),(9.04,1.49,12.20,1.60,.82,.08)]):
  stone_block('Stone_BrokenParapet_%d'%j,(x,y,z),(w,.52,h),[sand,stone,base,weather],880+j,angle=ang)
 # Large natural gnarled root wraps anchored on ground/stone. Actual
 # low-poly geometry, not a fake foliage texture and no tiny repeated grass.
 roots=[
 [(-10.9,-1.5,.12),(-9.85,-2.2,1.5),(-8.94,-2.0,4.4),(-9.5,-1.6,8.8),(-8.5,-1.4,12.8),(-7.6,-.8,16.8)],
 [(-3.9,2.52,.15),(-3.1,2.22,2.4),(-2.3,1.5,5.2),(-3.45,1.7,9.6),(-2.8,1.4,13.7),(-1.75,.7,16.6)],
 [(7.7,-2.40,.2),(8.9,-2.2,1.8),(9.75,-1.6,3.9),(9.5,-1.2,7.9),(8.75,-.9,11.6)],
 [(.7,-2.54,.15),(2.2,-2.15,1.6),(3.1,-1.6,4.3),(3.8,-1.1,7.8)]
 ]
 for j,ps in enumerate(roots):
  if lod and j==3:continue
  rr=[.64*(1-i/(len(ps)+.6))+.095 for i in range(len(ps))]
  tube('Roots_TwistedStoneBound_%d'%j,ps,rr,5 if lod else 7,[root,rootlit,moss],894+j)
 # Short naturally bifurcated gnarled growth on stone face.
 branches=[
 [(-9.02,-1.89,4.8),(-8.45,-2.13,6.0),(-7.68,-1.69,6.85),(-7.7,-1.05,8.1)],
 [(-3.25,1.63,8.9),(-3.82,1.94,10.15),(-3.50,1.70,11.2),(-2.83,1.21,12.1)],
 [(9.23,-1.75,3.5),(8.55,-2.03,4.95),(8.19,-1.5,6.2)]
 ]
 for j,ps in enumerate(branches):
    if lod and j==2:continue
    rr=[.33,.25,.15,.075][:len(ps)];tube('Roots_BifurcatingStoneGrowth_%d'%j,ps,rr,5 if lod else 7,[root,rootlit,moss],913+j)
 # Large irregular masonry rubble leaned against foundations, one tall
 # fallen block in front (within oriented source reserve).
 for j,(x,y,z,w,d,h,a) in enumerate([(-10.1,-1.81,1.04,1.45,1.27,1.6,-.22),(-5.0,-2.14,1.01,1.9,1.25,1.4,.30),(-.2,-1.87,1.17,2.1,1.3,1.6,-.52),(4.65,-2.0,1.1,1.72,1.35,1.40,.39),(10.5,-1.56,1.13,1.45,1.4,1.65,-.32)]):
  if lod and j==1:continue
  stone_block('Stone_CollapsedMasonry_%d'%j,(x,y,z),(w,d,h),stonecols,920+j,angle=a)
 # Restrained large algae-encrusted stone patches on lower reliefs.
 if not lod:
  for j,(x,y,h)in enumerate([(-9.3,-2.1,1),(-5.4,-2.3,.8),(-1.2,2.1,.9),(4.7,2.23,.7),(9.9,-1.6,.9)]):
   prism('LivingMoss_AnchoredCluster_%d'%j,(x,y,.43),.59,.46,h,6,[moss,green,root],seed=944+j)
 # Tighten only the transverse artist thickness by 3.5 percent to
 # stay inside the actual source-oriented 6-stud corridor pocket. Roots
 # keep the exact ground-origin by seating their lowest actual point.
 bpy.context.view_layer.update()
 for o in [o for o in bpy.context.scene.objects if o.type=='MESH']:
  for v in o.data.vertices:v.co.y *= .925
  if o.name.startswith('Roots_'):
   loz=min((o.matrix_world@v.co).z for v in o.data.vertices)
   if loz<-.04:o.location.z+=-.04-loz
  o.data.update()
 return {'ActualArtFamily':'Rootmaze drowned monumental elevated stone causeway','SourceCandidatePositionRoblox':[60,-54.96,368],'SourceCandidateYawDeg':30,'OrientedLocalHalfXZ':[11.8,3.0],'ProposedHeight':20,'Design':'Asymmetric tall broken arches and elevated causeway fragments woven with rooted freshwater masonry; actual scenic destination only, no active traversal.'}
def produce(key,lod):
 reset();meta=(crystal_escarpment(lod)if key==keys_all[0] else causeway(lod));bpy.context.view_layer.update();obs=[o for o in bpy.context.scene.objects if o.type=='MESH'];lo,hi,r=bounds(obs);total=sum(tri(o)for o in obs);degen=sum(sum(t.area<1e-9 for t in o.data.loop_triangles)for o in obs)
 assert degen==0,(key,lod,degen)
 if key==keys_all[0]:assert r<=11.96 and hi[2]<=44.0,(r,hi)
 else:assert lo[0]>=-11.8 and hi[0]<=11.8 and lo[1]>=-3 and hi[1]<=3 and hi[2]<=20,(lo,hi)
 assert max(tri(o)for o in obs)<20000
 name=key+('_LOD1'if lod else '');sc=bpy.context.scene;sc['TT_ArtOnlyNoActiveCollider']=True;sc['TT_GroundOrigin']=True;sc['TT_NoRuntimeChange']=True
 b=M/(name+'.blend');bpy.ops.wm.save_as_mainfile(filepath=str(b),compress=True)
 # Keep separate sensible original geometric leaves grouped by major
 # families, with strict per-mesh and preserved actual materials/UV.
 groups=collections_groups(obs,key)
 game=[]
 for g,olist in groups.items():
  bpy.ops.object.select_all(action='DESELECT')
  for o in olist:o.select_set(True)
  bpy.context.view_layer.objects.active=olist[0];bpy.ops.object.join();o=bpy.context.object;o.name=name+'_'+g;o.data.name=o.name+'_Mesh';assert tri(o)<20000;game.append(o)
 bpy.ops.object.select_all(action='SELECT');p=M/(name+'.glb')
 bpy.ops.export_scene.gltf(filepath=str(p),export_format='GLB',export_yup=True,export_materials='EXPORT',export_texcoords=True,export_normals=True)
 counts={o.name:tri(o)for o in game};assert sum(counts.values())==total
 raw=p.read_bytes();ln=struct.unpack_from('<I',raw,12)[0];doc=json.loads(raw[20:20+ln])
 assert len(doc['meshes'])==len(game)
 out={'Key':name,'Tier':'LOD1'if lod else 'Near','GLB':str(p.relative_to(P)),'GLBSHA256':sha(p),'GLBBytes':p.stat().st_size,'EditableBlend':str(b.relative_to(P)),'EditableBlendSHA256':sha(b),'Triangles':total,'MaxMeshTriangles':max(counts.values()),'GameMeshTriangles':counts,'EditableLeaves':len(obs),'ActualBoundsBlender':[lo,hi],'HorizontalRadius':r,'HeightAboveBed':hi[2],'MinY':lo[2],'DegenerateTriangles':degen,'SourceOnly':True,'NativeVerified':False,'ActualMaterialCount':len(doc['materials']),'ActualEmissionMaterialNames':[m.get('name')for m in doc['materials'] if 'emissiveFactor'in m], 'ActualProposedPlacementMeta':meta}
 print('ACTUAL FOCAL ART',key,lod,total,max(counts.values()),lo,hi,r,flush=True);return out
def collections_groups(obs,key):
 groups={}
 for o in obs:
  if key==keys_all[0]:
   g='Rock' if o.name.startswith('Rocks_') else 'GiantCrystals' if o.name.startswith('GiantMineral') else 'MinorCrystals'
  else:g='Masonry'if o.name.startswith('Stone_')else 'RootAndMoss'
  groups.setdefault(g,[]).append(o)
 return groups
keys_all=['Habitat_ColossalCrystalEscarpment_A','Landmark_DrownedStoneCauseway_A']
def verify(out):
 reset();p=P/out['GLB'];assert sha(p)==out['GLBSHA256'];bpy.ops.import_scene.gltf(filepath=str(p));bpy.context.view_layer.update();obs=[o for o in bpy.context.scene.objects if o.type=='MESH'];lo,hi,r=bounds(obs);counts=[tri(o)for o in obs]
 assert sum(counts)==out['Triangles'] and max(counts)==out['MaxMeshTriangles'] and all(len(o.data.uv_layers)>0 for o in obs)
 assert max(abs(a-b)for a,b in zip(lo+hi,out['ActualBoundsBlender'][0]+out['ActualBoundsBlender'][1]))<.003
 assert abs(r-out['HorizontalRadius'])<.003
 out['FreshGLTFReimportPASS']=True;out['ReimportActualBoundsError']=max(abs(a-b)for a,b in zip(lo+hi,out['ActualBoundsBlender'][0]+out['ActualBoundsBlender'][1]))
 print('FRESH GLTF',out['Key'],sum(counts),max(counts),flush=True)
def render_asset(key,detail=False):
 reset();bpy.ops.import_scene.gltf(filepath=str(M/(key+'.glb')));sc=bpy.context.scene;obs=[o for o in sc.objects if o.type=='MESH'];lo,hi,r=bounds(obs);h=hi[2];at=Vector((0,0,h*.48));pts=[o.matrix_world@v.co for o in obs for v in o.data.vertices]
 world=bpy.data.worlds.new('Preview only underwater light');world.use_nodes=True;sc.world=world;bg=world.node_tree.nodes.get('Background');bg.inputs['Color'].default_value=(.009,.025,.055,1);bg.inputs['Strength'].default_value=.38
 def lamp(name,loc,e,color,size):
  d=bpy.data.lights.new(name,'AREA');d.energy=e;d.color=color;d.shape='DISK';d.size=size;o=bpy.data.objects.new(name,d);sc.collection.objects.link(o);o.location=loc;o.rotation_euler=(at-o.location).to_track_quat('-Z','Y').to_euler()
 deep=key==keys_all[0]
 if deep:
  lamp('Cool blue actual key',(r*1.2,-r*2.0,h*.72),r*340,(.72,.88,1),r*1.55)
  lamp('Purple depth fill',(-r*1.6,-r*.4,h*.44),r*150,(.70,.56,1),r*1.4)
  lamp('Cyan depth rim',(r*1.0,r*1.5,h*.82),r*280,(.39,.85,1),r*1.25)
 else:
  lamp('Warm filtered sun',(r*1.3,-r*1.8,h*1.2),r*300,(1,.86,.63),r*1.8)
  lamp('Teal underwater fill',(-r*1.5,-r*.8,h*.60),r*210,(.62,.88,1),r*1.6)
  lamp('Cool rear silhouette',(-r*.45,r*1.6,h*.95),r*220,(.51,.87,1),r*1.4)
 fm=mat('Render only natural floor',(.045,.10,.18)if deep else (.18,.19,.12));bpy.ops.mesh.primitive_plane_add(size=500,location=(0,0,min(-.12,lo[2]-.08)));bpy.context.object.data.materials.append(fm)
 camd=bpy.data.cameras.new('Actual artist focal view');cam=bpy.data.objects.new('Actual artist focal view',camd);sc.collection.objects.link(cam);sc.camera=cam
 dr=Vector((-1.05,-1.65,.57) if deep else (.65,-1.65,.65)).normalized();cam.location=at+dr*max(h,r)*2.7;cam.rotation_euler=(at-cam.location).to_track_quat('-Z','Y').to_euler();bpy.context.view_layer.update();m=cam.matrix_world.inverted();pr=[m@v for v in pts];wx=max(v.x for v in pr)-min(v.x for v in pr);wy=max(v.y for v in pr)-min(v.y for v in pr);camd.type='ORTHO'
 x,y=(900,760)if deep else (1050,720);camd.ortho_scale=max(wx,wy*x/y)*1.17
 mx=(max(v.x for v in pr)+min(v.x for v in pr))/2;my=(max(v.y for v in pr)+min(v.y for v in pr))/2;cam.location+=cam.matrix_world.to_3x3()@Vector((mx,my,0))
 if deep:
  sc.use_nodes=True;nodes=sc.node_tree.nodes;nodes.clear();rl=nodes.new('CompositorNodeRLayers');g=nodes.new('CompositorNodeGlare');g.glare_type='FOG_GLOW';g.threshold=.85;g.quality='HIGH';out=nodes.new('CompositorNodeComposite');sc.node_tree.links.new(rl.outputs['Image'],g.inputs['Image']);sc.node_tree.links.new(g.outputs['Image'],out.inputs['Image'])
 sc.render.engine='CYCLES';sc.cycles.samples=21 if not detail else 30;sc.cycles.use_adaptive_sampling=True;sc.cycles.adaptive_threshold=.055;sc.cycles.use_denoising=False;sc.cycles.max_bounces=4;sc.render.threads_mode='FIXED';sc.render.threads=2;sc.view_settings.view_transform='AgX';sc.view_settings.look='AgX - Medium High Contrast';sc.view_settings.exposure=-.05 if deep else .25;sc.render.resolution_x=x;sc.render.resolution_y=y;sc.render.resolution_percentage=100;sc.render.image_settings.file_format='PNG';sc.render.filepath=str(I/(key+'_Actual.png'));bpy.ops.render.render(write_still=True)
 print('REAL FOCAL STANDALONE RENDER',key,sc.render.filepath,flush=True)
if '--render-only' not in args:
 data=[]
 for k in keys:
  for lod in (False,True):data.append(produce(k,lod))
 for row in data:verify(row)
 manifest=R/'EXPANDED_FOCAL_ART_ACTUAL_MANIFEST.json'
 if manifest.exists():
  old=json.loads(manifest.read_text()).get('Assets',[]);data=[x for x in old if x['Key']not in {r['Key']for r in data}]+data
 manifest.write_text(json.dumps({'SourceOnly':True,'NativeVerified':False,'NoCanonicalOrGameplayChange':True,'Assets':data},indent=2)+'\n');print('FRESH ACTUAL ALL',len(data),sha(manifest),flush=True)
else:
 for k in keys:render_asset(k)
