"""Two original LARGE habitat families, not rescaled prior models.
Reuse our own approved ReefAtlas and procedural low-level mesh utility only.
Art-only, ground-relative origin, no new gameplay species, collider or source.
"""
from pathlib import Path
import bpy,math,random,json,hashlib,sys,os
from mathutils import Vector as V
from math import sin,cos,pi,sqrt
ROOT=Path(__file__).resolve().parent.parent
sys.path.insert(0,str(Path(__file__).resolve().parent))
from atlas_geometry import Geo,reset,TEX
TAU=2*pi

def blade(g,origin,az,L,W,rise,drop,phase,tile='kelp',ncrease=True):
 """Continuous folded ribbon, irregular scalloped edges and curled distal
 tip; broad vertical/midwater canopy, not a repeated upright grass spear."""
 o=V(origin);d=V((cos(az),sin(az),0));side=V((-sin(az),cos(az),0));up=V((0,0,1));N=7 if g.lod else 14;M=2 if g.lod else 4;vs=[];uv=[];fs=[]
 def center(t):return o+d*(L*(t-.13*t*t))+side*(.135*L*sin(pi*1.4*t+phase)*t)+up*(rise*sin(pi*.98*t)-drop*t*t+.065*L*sin(2.2*pi*t+phase)*t)
 for i in range(N+1):
  t=i/N;prof=max(.016,sin(pi*t)**.57)*(1-.12*t);cen=center(t)
  twist=.75*sin(1.35*pi*t+phase)+.32*sin(2.1*pi*t-phase);cross=side*cos(twist)+up*sin(twist);normal=cross.cross(d).normalized()
  for j in range(M+1):
   f=j/M;q=f*2-1;ruffle=(1+.105*sin(8*pi*t+q*1.45+phase)+.047*sin(13*pi*t-q*1.1))*prof
   p=cen+cross*(q*.5*W*ruffle)+normal*(.12*W*prof*(1-q*q)+.10*W*prof*abs(q)**1.7*sin(7.4*pi*t+phase+q));vs.append(tuple(p));uv.append((f,t))
 step=M+1
 for i in range(N):
  for j in range(M):a=i*step+j;fs.append((a,a+1,a+step+1,a+step))
 g.mesh(tile,vs,fs,uv,True)
 if not g.lod and ncrease:
  pts=[center(t)+up*.025 for t in (0,.18,.36,.54,.72,.90,.985)]
  g.tube('kelp',pts,[.039,.049,.052,.045,.033,.021,.006],5,wave=.035)

def grove(g):
 # Dramatically tall, deliberately multi-individual kelp-inspired ribbon
 # grove. Real exposed roots, sheltered understory, separate vertical canopy
 # strata and midwater fronds. Marine site intended; stylized freshwater
 # macroflora variant can be considered as visual-only if source approves.
 g.rock((.04,.15,-.18),(4.48,3.65,1.00),'basalt',8)
 for i,(x,y,z,a,b,h) in enumerate([(-3.3,-.5,-.12,1.75,1.46,.76),(3.15,.65,-.12,1.72,1.46,.88),(-1.4,2.45,-.10,2.09,1.51,.63),(1.75,-2.36,-.10,1.88,1.49,.63),(-.15,-.52,.48,2.30,1.40,.47)]):
  g.rock((x,y,z),(a,b,h),'riverstone'if i%2 else'basalt',7)
 # Each individual occupies a separate actual base; tallest crowns create
 # an irregular canopy instead of three scaled old SeaKelp stipes.
 specs=[(-.62,.35,14.42,.58),(-2.78,-.31,12.95,.13),(2.60,.42,13.66,3.05),(-1.44,2.31,11.20,-1.05),(1.56,-2.18,10.55,2.02),(.12,2.75,8.90,-1.50),(-.46,-2.67,8.15,1.36),(3.12,-.92,9.68,2.68)]
 for j,(x,y,H,yaw)in enumerate(specs):
  O=V((x,y,.65+.075*sin(j)));D=V((cos(yaw),sin(yaw),0));S=V((-sin(yaw),cos(yaw),0));up=V((0,0,1));r=g.rng('grove_individual',j)
  # Actual grasping holdfast roots, thick low anchorage winding along rock.
  for i in range(5 if not g.lod else 3):
   a=yaw+i*TAU/5+.23*sin(i+j*1.7);L=r.uniform(.65,1.33);d=V((cos(a),sin(a),0));s=V((-sin(a),cos(a),0));pts=[O+V((0,0,-.05)),O+d*.22+s*.14+V((0,0,-.17)),O+d*(L*.57)+s*.24+V((0,0,-.30)),O+d*L+s*.12+V((0,0,-.31))]
   g.tube('rootbark',pts,[.18,.139,.089,.029],6 if g.lod else 9,wave=.10)
   if not g.lod and i%2==0:g.tube('rootbark',[pts[2],pts[2]+s*.46-d*.02+V((0,0,-.08)),pts[2]+s*.76+d*.16+V((0,0,-.15))],[.07,.05,.018],5)
  def stem(t):return O+D*(1.10*t**1.75+.15*sin(pi*t*.70))+S*((.46+.08*sin(j))*sin(pi*1.55*t))+up*(H*t)
  N=8 if g.lod else 16;tt=[i/N for i in range(N+1)]
  g.tube('kelp',[stem(t)for t in tt],[.19*(1-.65*t)+.015*sin(t*6*pi+j)for t in tt],6 if g.lod else 10,wave=.06)
  # Distinct foliage bands from lower understory through broad midwater
  # fronds to buoyant layered crown. Every important frond retained at LOD.
  for k,t in enumerate([.22,.36,.50,.63,.75,.86,.955]):
   base=stem(t);a=yaw+(1 if (j+k)%2 else -1)*(1.0+.35*sin(k*1.8+j));f=V((cos(a),sin(a),0));bull=.15+.06*sin(k+j*.8)
   # Thick petiole and true gas float nestled at base, not fake particle.
   p1=base+f*.13;p2=base+f*.34+up*.12;p3=base+f*.50+up*.10
   g.tube('sponge_gold',[base,p1,p2,p3],[.075,bull,.91*bull,.055],6 if g.lod else 9,wave=.03)
   L=(2.00+1.10*sin((k+1)*pi/8)+.36*(j<3))*(.81+.12*sin(j+1));W=.73+.64*sin((k+1)*pi/8)+.12*(j<3)
   # Peripheral stems' blades angle inward into coherent open canopy.
   if t>.75:L*=1.13;W*=1.13
   rise=.30+.59*t+.16*sin(k+j);drop=.58+.58*t
   blade(g,p3,a,L,W,rise,drop,k*.78+j*.95,'kelp' if (k+j)%4 else'eelgrass',k%2==0)
  if H>11:
   for k in range(2):
    t=.90+.065*k;at=stem(t);az=yaw+(-.50 if k else 2.0);f=V((cos(az),sin(az),0));tip=at+f*.28
    g.tube('kelp',[at,at+f*.14,tip],[.07,.06,.036],5 if g.lod else 7)
    blade(g,tip,az,2.85+.45*sin(j+k),1.33+.22*sin(j),.78,.87,j*1.31+k*.63,'kelp',True)
 # Low sheltered understory: real varied broad leaves amid irregular stone.
 for i,(x,y,a) in enumerate([(-3.8,-1.7,1.2),(-2.9,2.0,3.0),(2.9,1.9,.45),(3.36,-1.7,-.8),(-.9,-3.2,4.7),(.65,3.04,1.5)]):
  g.rock((x,y,-.06),(.48+.15*sin(i),.42,.24),'moss',5)
  for k in range(3 if not g.lod else 2):g.paddle_leaf((x,y,.21),a+k*2.05,.38+.10*k,.78+.17*sin(i+k),.40+.10*k,'eelgrass')
 # Small pale actual sediment stones, no synthetic creature or loot item.
 for i in range(7 if not g.lod else 4):
  a=i*2.4;r=3.7+.39*sin(i);g.rock((r*cos(a),r*.78*sin(a),-.08),(.48,.38,.24),'riverstone',5)

def foliose(g,loc,R,span_deg,yaw,lift,tilt,topkey,underkey,phase):
 """A real thick open fan-shaped foliose scroll shelf with confluent
 folds and broad scalloped edges. Not the existing little table-disc
 coral design. Thick top/underside/rim and attachment; no alpha card."""
 o=V(loc);n=14 if g.lod else 34;nr=4 if g.lod else 7;span=math.radians(span_deg);vs=[];uv=[];fsTop=[];fsBottom=[];fsEdge=[]
 def surface(t,a,layer):
  wob=1+.10*sin(a*4+phase)+.07*cos(a*7-phase)+.032*sin(a*13+phase*.7)
  rr=R*t*wob;xx=rr*cos(a);yy=.79*rr*sin(a)
  fold=(.081+R*.041)*sin(a*7+phase+.7*t)*t**1.46+.052*sin(a*14+t*3.4-phase)*t
  lip=(.11+R*.038)*max(0,(t-.77)/.23)**1.55*(.58+.42*sin(a*3+phase))
  # Broad, predominantly horizontal overlapping laminae; irregular frilled
  # margins rather than deep flower-like cups or tall smooth mushroom caps.
  zz=lift*(.10*t+.47*t*t)+tilt*.78*xx+fold+lip+(.052+.017*t)*(1 if layer else -1)
  return tuple(o+V((xx*cos(yaw)-yy*sin(yaw),xx*sin(yaw)+yy*cos(yaw),zz)))
 for layer in (0,1):
  for i in range(nr):
   t=.060+.94*i/(nr-1)
   for j in range(n+1):
    a=-span/2+span*j/n;vs.append(surface(t,a,layer));uv.append((j/n,t))
 step=n+1;sz=nr*step
 for i in range(nr-1):
  for j in range(n):
   k=i*step+j;f=(k,k+1,k+step+1,k+step);fsBottom.append(f);fsTop.append(tuple(x+sz for x in reversed(f)))
 # Continuous full shell around curled rim, both angular ends, inner neck.
 for i in (0,nr-1):
  for j in range(n):
   a=i*step+j;f=(a,a+1,a+1+sz,a+sz);fsEdge.append(tuple(reversed(f))if i==0 else f)
 for j in (0,n):
  for i in range(nr-1):
   a=i*step+j;b=(i+1)*step+j;f=(a,b,b+sz,a+sz);fsEdge.append(tuple(reversed(f))if j==n else f)
 g.mesh(topkey,vs,fsTop,uv,False);g.mesh(underkey,vs,fsBottom,uv,False);g.mesh(topkey,vs,fsEdge,uv,False)
 # Broad actual organic radial ribs underneath: tactile sculpted foliose
 # ridges visible below without translucent fake texture or branching fans.
 if not g.lod:
  for j in range(5):
   a=-span*.40+span*.80*j/4;pts=[V(surface(t,a,0))-V((0,0,.024))for t in (.16,.39,.61,.80,.96)];g.tube(underkey,pts,[.065,.062,.055,.043,.019],5,wave=.025)

def coral_shelf(g):
 # Large contiguous asymmetric sloping shelf, stacked broad foliose corals,
 # clear horizontal terraces and dramatic sculpted frilled fins, NO brain
 # coral, branching acropora or upright fan motif from earlier garden B.
 g.rock((.12,.05,-.17),(4.65,3.60,1.21),'basalt',8)
 for i,(x,y,a,b,h)in enumerate([(-3.28,.48,1.75,1.12,.78),(2.92,-.6,1.68,1.41,.91),(-1.34,-2.62,1.56,1.05,.54),(1.8,2.28,1.81,1.27,.67),(.25,.74,2.26,1.6,1.32)]):g.rock((x,y,-.12 if i<4 else .54),(a,b,h),'riverstone' if i%2 else'basalt',7)
 # Organic living central mineral columns genuinely support each plate neck.
 g.tube('coral_rose',[(-.28,.31,.66),(-.63,.37,1.70),(-.38,.45,2.80),(.14,.41,3.84),(-.12,.64,4.75),(-.34,.71,5.90)],[1.20,1.04,.86,.72,.58,.46],8 if g.lod else 13,wave=.12)
 for (x,y,z,h,r,a) in [(-2.42,-.28,.58,2.4,.72,2.5),(2.38,.08,.67,2.95,.80,.37),(-.74,-1.86,.54,2.26,.59,4.0),(1.67,1.46,.58,1.83,.56,1.2)]:
  d=V((cos(a),sin(a),0));side=V((-sin(a),cos(a),0));o=V((x,y,z));g.tube('coral_rose' if x<0 else 'coral_orange',[o,o+d*.15+side*.11+V((0,0,h*.26)),o+d*.39-side*.13+V((0,0,h*.55)),o+d*.22+side*.16+V((0,0,h*.78)),o+d*.34+V((0,0,h))],[r*1.05,r*.80,r*.69,r*.53,r*.44],7 if g.lod else 11,wave=.15)
  # Real broad fused growth along the attached stipe, no detached floating cup.
  g.rock(tuple(o+d*.11+V((0,0,h*.19))),(.55*r+.27,.47*r+.25,h*.27),'coral_rose' if x<0 else 'coral_orange',6)
 # Layered living fused crust cushions hug the thick central support.
 for i,(x,y,z,r0) in enumerate([(-.96,.22,.88,.69),(.45,.57,1.04,.65),(-.72,.62,2.45,.61),(.28,.67,3.13,.55),(-.52,.62,4.46,.48)]):
  g.rock((x,y,z),(r0,r0*.83,.60+.16*sin(i)),'coral_rose'if i%2 else'coral_orange',6)
 # Monumental broad foliose tiers are asymmetrical and open along sides.
 rows=[
  ((-.60,.37,1.78),4.20,257,2.87,.80,.10,'coral_orange','coral_violet',.77),
  ((.15,.42,3.78),3.62,278,-.24,1.04,-.07,'coral_rose','coral_orange',2.01),
  ((-.30,.71,5.86),3.19,241,1.60,1.20,.05,'coral_rose','coral_violet',.39),
  ((-2.67,-.07,2.92),2.55,216,3.70,.62,.08,'coral_rose','coral_violet',1.72),
  ((2.68,.20,3.19),2.50,217,-.50,.64,-.05,'coral_orange','coral_rose',3.14),
  ((-.91,-2.04,2.18),2.12,230,4.63,.55,.10,'plate','coral_violet',.64),
  ((1.76,1.50,2.15),1.84,211,1.03,.65,.02,'coral_orange','coral_rose',4.1),
  ((-.18,.52,4.78),1.79,168,4.24,.52,-.04,'plate','coral_violet',2.8),
 ]
 for q in rows:foliose(g,*q)
 # Low encrusting scroll growth follows actual stone edge; accent plates
 # richly scalloped rather than generic repeated scatter of garden props.
 for i,(x,y,a,R)in enumerate([(-3.35,-1.46,3.68,1.20),(3.42,-1.52,-.54,1.12),(-2.68,2.26,2.10,1.26),(2.25,2.31,.95,1.08)]):
  g.rock((x*.96,y*.96,.05),(.56,.47,.39),'basalt',5)
  foliose(g,(x*.91,y*.91,.51),R,193,a,.34,.08,'coral_rose'if i%2 else'coral_orange','coral_violet',i*1.4)
 # Subordinate actual resident sponge tubes at the lowest shelf only, no
 # old ReefGardenB composition or fake creature silhouettes.
 g.sponge((-3.75,.73,.30),.74,.22,'sponge_gold',2.0)
 g.sponge((3.10,1.46,.36),.92,.24,'sponge_gold',.4)

BUILD={'Habitat_GiantKelpHoldfastGrove_A':(grove,6.45,15.55,4931),'Habitat_PlateCoralShelf_A':(coral_shelf,6.35,8.45,7683)}

def author(key):
 f,r,h,seed=BUILD[key]; gg=[Geo(False,seed),Geo(True,seed)]
 for g in gg:f(g)
 vs=[v for g in gg for a in g.batches.values()for v in a[0]];rad=max(math.hypot(v[0],v[1])for v in vs);top=max(v[2]for v in vs);sx=min(1,r/rad);sz=min(1,h/top)
 # One common measured normalization for BOTH variants, never fit each
 # variant by unrelated bounds. Original construction proportions retained.
 for g in gg:
  for name,a in g.batches.items():a[0]=[(v[0]*sx,v[1]*sx,v[2]*sz)for v in a[0]]
 for lod,g in zip((0,1),gg):
  reset();variant=key+('_LOD1'if lod else'');obs,stats=g.finalize(variant,r+.0001,h+.0001)
  assert max(stats['PerMesh'].values())<20000 and stats['HorizontalRadius']<=r+.002 and stats['MaxY']<=h+.002
  root=bpy.data.objects.new(variant,None);bpy.context.collection.objects.link(root);root.location=(0,0,0);root['TT_VisualOnly']=True
  for o in obs:o.parent=root;o['TT_ArtKey']=variant;o['TT_VisualOnly']=True
  bpy.ops.object.select_all(action='DESELECT');root.select_set(True)
  for o in obs:o.select_set(True)
  bpy.context.view_layer.objects.active=root;fp=ROOT/'assets'/(variant+'.glb')
  bpy.ops.export_scene.gltf(filepath=str(fp),export_format='GLB',use_selection=True,export_apply=False,export_texcoords=True,export_normals=True,export_materials='EXPORT',export_yup=True,export_extras=True)
  for im in bpy.data.images:
   if im.users>0:
    try:im.pack()
    except Exception:pass
  bpy.context.preferences.filepaths.save_version=0;bpy.ops.wm.save_as_mainfile(filepath=str(ROOT/'assets'/(variant+'.blend')))
  lo,hi=stats['BlenderBounds'];stats.update({'Key':variant,'Base':key,'LOD':lod,'File':fp.name,'SHA256':hashlib.sha256(fp.read_bytes()).hexdigest(),'Bytes':fp.stat().st_size,'CommonScaleCorrection':[sx,sz],'BoundsRobloxYUp':[[lo[0],lo[2],-hi[1]],[hi[0],hi[2],-lo[1]]],'GroundOrigin':[0,0,0],'HorizontalLimit':r,'HeightLimit':h,'SourceTextureOrigin':str(TEX.relative_to(ROOT.parent)),'AssetId':None,'Intent':'Purely visual original habitat landmark, no automatic collision, capture, sonar, loot or placement admission.'})
  (ROOT/'reports'/(variant+'.json')).write_text(json.dumps(stats,indent=2));print('ART_COMPLETE',variant,stats['Triangles'],stats['HorizontalRadius'],stats['MaxY'],stats['PerMesh'],flush=True)
if __name__=='__main__':
 args=sys.argv[sys.argv.index('--')+1:]if '--'in sys.argv else[]
 for k in BUILD:
  if not args or k in args or ('grove'in args and 'Grove'in k)or('plate'in args and 'Plate'in k):author(k)
