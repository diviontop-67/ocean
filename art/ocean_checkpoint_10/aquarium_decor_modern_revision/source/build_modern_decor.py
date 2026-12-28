"""Four original modern-maritime optional aquarium decorations.
Existing paid IDs and source socket pivot preserved. Blender +Y front,
+Z up -> Roblox -Z/+Y; base at -0.02 seats actual .12 socket on .10 floor.
No gameplay, Seat, lights, native asset IDs, price or permission changes."""
import bpy,bmesh,sys,math,json,hashlib
from pathlib import Path
from mathutils import Vector
from collections import Counter
R=Path(__file__).resolve().parents[1]
A=sys.argv[sys.argv.index('--')+1:] if '--'in sys.argv else []
T=A[0] if A else 'Near';LOW=T=='LOD1';SUF='_LOD1'if LOW else ''
keys=A[1:] or ['Decor_RiverPlant','Decor_ReefCoral','Decor_ViewingBench','Decor_GlowLamp']
def sha(p):return hashlib.sha256(Path(p).read_bytes()).hexdigest()
def srgb(a):
 a=a/255;return a/12.92 if a<=.04045 else ((a+.055)/1.055)**2.4
P={}
def mat(n,h,emit=0,rough=.55):
 rgb=tuple(srgb(int(h[i:i+2],16))for i in(0,2,4));m=bpy.data.materials.new(n);m.diffuse_color=(*rgb,1);m.use_nodes=True;p=m.node_tree.nodes.get('Principled BSDF');p.inputs['Base Color'].default_value=(*rgb,1);p.inputs['Roughness'].default_value=rough;p.inputs['Metallic'].default_value=0
 if emit:p.inputs['Emission Color'].default_value=(*rgb,1);p.inputs['Emission Strength'].default_value=emit
 P[n]=m
 return m
def palette():
 for n,h,e in [
 ('PearlStone','E9E4D4',0),('WarmSand','D3AF7C',0),('Sandstone','A78D66',0),
 ('MarineNavy','163B55',0),('OceanBlue','246687',0),('TurquoiseTrim','4CB9BD',0),
 ('SageCeramic','6F9E83',0),('JadeCeramic','367D69',0),('MossRoot','3A6B47',0),
 ('LeafForest','3D794C',0),('LeafEmerald','55A877',0),('LeafLime','B9D773',0),
 ('LeafMint','8AD6B3',0),('LeafDeep','28635C',0),('LeafVein','C2DE91',0),
 ('CoralRose','DF5270',0),('CoralMagenta','B94383',0),('CoralPeach','FF9A7E',0),
 ('CoralIvory','FFD29E',0),('CoralAmber','EAA854',0),('CoralViolet','7062A6',0),
 ('SpongesAqua','45ADAC',0),('SlateRock','4C6272',0),('WarmRock','8E7775',0),
 ('BenchIvory','E1DCC8',0),('BenchAqua','479DA4',0),('BenchNavy','25516B',0),
 ('BenchCushion','387B87',0),('BenchOchre','B99A62',0),
 ('LampNight','234763',0),('LampTeal','28899A',0),('LampPale','ADDCDC',0),
 ('LampOpal','6BE3E9',.95),('LampGlowBlue','3D9DDA',.7),('LampGold','C8A46D',0)
 ]:mat(n,h,e,.45 if 'Lamp' in n or 'Ceramic'in n else .61)
def mesh(n,v,f,m,mi=None):
 me=bpy.data.meshes.new(n+'_Geometry');me.from_pydata(v,[],f);me.validate(verbose=False);me.update();o=bpy.data.objects.new(n,me);bpy.context.scene.collection.objects.link(o)
 for k in m:me.materials.append(P[k] if isinstance(k,str)else k)
 if mi:
  assert len(mi)==len(me.polygons),(n,len(mi),len(me.polygons))
  for p,k in zip(me.polygons,mi):p.material_index=k
 bm=bmesh.new();bm.from_mesh(me);bmesh.ops.recalc_face_normals(bm,faces=list(bm.faces));bm.to_mesh(me);bm.free();me.update()
 return o
def lathe(n,profile,nseg,m,band=None,xy=(0,0),sx=1,sy=1,phase=0):
 v=[];f=[];mi=[]
 for r,z in profile:
  for i in range(nseg):
   a=2*math.pi*i/nseg+phase;v.append((xy[0]+sx*r*math.cos(a),xy[1]+sy*r*math.sin(a),z))
 for k in range(len(profile)-1):
  for i in range(nseg):
   j=(i+1)%nseg;f.append((k*nseg+i,k*nseg+j,(k+1)*nseg+j,(k+1)*nseg+i));mi.append(band[k]if band else 0)
 f.append(tuple(range(nseg-1,-1,-1)));mi.append(0);k=(len(profile)-1)*nseg;f.append(tuple(k+i for i in range(nseg)));mi.append(band[-1]if band else 0)
 return mesh(n,v,f,m,mi)
def ellipsoid(n,loc,scale,mat0,segs=12,rings=6):
 sx,sy,sz=scale;x,y,z=loc;v=[(x,y,z-sz)]
 for k in range(1,rings):
  a=-math.pi/2+math.pi*k/rings
  for i in range(segs):
   h=2*math.pi*i/segs;v.append((x+sx*math.cos(a)*math.cos(h),y+sy*math.cos(a)*math.sin(h),z+sz*math.sin(a)))
 top=len(v);v.append((x,y,z+sz));f=[(0,1+(i+1)%segs,1+i)for i in range(segs)]
 for k in range(rings-2):
  for i in range(segs):
   a=1+k*segs+i;b=1+k*segs+(i+1)%segs;f.append((a,b,b+segs,a+segs))
 start=1+(rings-2)*segs;f.extend((start+i,start+(i+1)%segs,top)for i in range(segs))
 return mesh(n,v,f,[mat0])
def tube(n,points,radii,materials,sides=None,band=None,flat=1.0):
 p=list(map(Vector,points));assert len(p)==len(radii);S=sides or(7 if LOW else 10);v=[];f=[];mi=[]
 prev=None
 for k,q in enumerate(p):
  t=(p[min(k+1,len(p)-1)]-p[max(0,k-1)]).normalized()
  e=Vector((0,0,1))
  if abs(t.dot(e))>.87:e=Vector((1,0,0))
  u=t.cross(e).normalized()
  if prev is not None and u.dot(prev)<0:u=-u
  w=t.cross(u).normalized();prev=u
  for i in range(S):
   a=2*math.pi*i/S;v.append(tuple(q+u*(math.cos(a)*radii[k])+w*(math.sin(a)*radii[k]*flat)))
 for k in range(len(p)-1):
  for i in range(S):
   j=(i+1)%S;f.append((k*S+i,k*S+j,(k+1)*S+j,(k+1)*S+i));mi.append(band[k]if band else min(len(materials)-1,k*len(materials)//max(1,len(p)-1)))
 f.append(tuple(range(S-1,-1,-1)));mi.append(0);off=(len(p)-1)*S;f.append(tuple(off+i for i in range(S)));mi.append(len(materials)-1)
 return mesh(n,v,f,materials,mi)
def leaf(n,start,direction,length,width,rise,dip,col,twist=.12):
 # Actual closed organic blade, tapered to stem/root and tip, with integral
 # slight central ridge and color leaf vein. No separate floating leaves.
 q=Vector(start);a=Vector((math.cos(direction),math.sin(direction),0));b=Vector((-a.y,a.x,0));N=5 if LOW else 9;v=[];f=[];mi=[]
 for side in(-1,1):
  for k in range(N):
   t=k/(N-1);w=max(.012,width*(math.sin(math.pi*t)**.78));center=q+a*(length*t)+Vector((0,0,rise*t+dip*math.sin(math.pi*t)))
   bb=b*math.cos(t*twist)+Vector((0,0,math.sin(t*twist)))
   for j in(-1,0,1):
    ridge=(1-abs(j))*.030*math.sin(math.pi*t)
    v.append(tuple(center+bb*(w*j)+Vector((0,0,ridge+side*.010))))
 layer=N*3
 for s in(0,1):
  off=s*layer
  for k in range(N-1):
   for j in range(2):
    f.append((off+k*3+j,off+(k+1)*3+j,off+(k+1)*3+j+1,off+k*3+j+1));mi.append(0 if s==0 else (2 if k==N-2 else 1))
 for k in range(N-1):
  for j in(0,2):
   a0=k*3+j;b0=(k+1)*3+j;f.append((a0,b0,b0+layer,a0+layer));mi.append(0)
 for k in(0,N-1):
  for j in(0,1):
   a0=k*3+j;f.append((a0,a0+1,a0+1+layer,a0+layer));mi.append(0)
 return mesh(n,v,f,[col[0],col[1],col[2]],mi)
def prism(n,poly,center,thickness,axis,materials,facecol=0,edgecol=1):
 # Poly 2D coordinates in the remaining axes, closed solid, exact real
 # physical support (not a hanging decorative approximation).
 other=[i for i in range(3)if i!=axis];v=[]
 for side in(-1,1):
  for a,b in poly:
   q=[0,0,0];q[axis]=center+side*thickness/2;q[other[0]]=a;q[other[1]]=b;v.append(tuple(q))
 N=len(poly);f=[tuple(range(N-1,-1,-1)),tuple(range(N,2*N))]+[(i,(i+1)%N,(i+1)%N+N,i+N)for i in range(N)]
 return mesh(n,v,f,materials,[facecol,facecol]+[edgecol]*N)
def riverplant():
 # A broad asymmetric lush botanical arrangement, not the old sparse
 # upright stems or repeated round decorative plinth.
 lathe('RiverSculptedSagePlanter',[(.36,-.02),(.43,-.02),(.51,.045),(.54,.10),(.60,.35),(.58,.43),(.51,.43),(.49,.37),(.43,.12)],16 if LOW else 28,['SageCeramic','JadeCeramic','PearlStone','OceanBlue'],[1,1,3,0,0,2,2,0],sx=1.02,sy=.88,phase=.12)
 lathe('RiverWarmSandRootBed',[(.485,.355),(.500,.375),(.49,.40)],16 if LOW else 26,['WarmSand','Sandstone'],[1,0],sx=1.02,sy=.88)
 # Dense broad, naturally arched foliage, organic real roots and base.
 # stems authored by paired radial angle and distinct local height/rise.
 specs=[(-.35,1.96,.57),(.62,2.34,.37),(1.52,1.78,.54),(2.48,2.18,.43),(3.38,1.61,.57),(4.22,2.06,.49),(5.10,1.49,.58),(5.88,1.92,.43)]
 for i,(angle,H,reach)in enumerate(specs):
  e=(math.cos(angle),math.sin(angle));root=.09+.022*(i%3);mid=.18+.032*(i%4)
  path=[(e[0]*root,e[1]*root,.34),(e[0]*(root+.06),e[1]*(root+.06),.64),(e[0]*mid,e[1]*mid,H*.60),(e[0]*reach*.78,e[1]*reach*.78,H*.88),(e[0]*reach,e[1]*reach,H)]
  tube('RiverLivingStem_%02d'%i,path,[.042,.037,.030,.024,.010],['MossRoot','LeafForest','LeafEmerald'],6 if LOW else 9,[0,0,1,2])
  # Two broad true attached leaves from real parent path stations.
  start=path[2];outangle=angle+(.30 if i%2 else -.42);L=.38 if i%3 else .45
  leaf('RiverBroadLivingLeaf_%02d'%i,start,outangle,L,.12+.025*(i%3),.10,.09,('LeafDeep','LeafEmerald','LeafMint'),.3*(-1 if i%2 else 1))
  start=path[3];L=.20 if H>2.1 else .30
  leaf('RiverCrownLeaf_%02d'%i,start,angle+(.23 if i%2 else -.25),L,.075+.019*(i%3),.10,.10,('LeafForest','LeafLime'if i%3 else'LeafEmerald','LeafMint'),.20)
 # A small secondary leaf cluster near the base, bold color variety.
 for i,angle in enumerate((.5,2.9,4.5)):
  start=(.12*math.cos(angle),.12*math.sin(angle),.40)
  leaf('RiverLowFreshLeaf_%d'%i,start,angle,.63,.13,.27,.10,('LeafDeep','LeafMint','LeafLime'),-.24)
 for i,(x,y)in enumerate(((.26,.12),(-.25,.10),(.08,-.26))):
  ellipsoid('RiverRootBedPebble%d'%i,(x,y,.403),(.11,.08,.05),'PearlStone' if i!=1 else'Sandstone',10 if LOW else 14,4 if LOW else 6)
def coral_sculpture():
 # Asymmetric low faceted stone pedestal, distinct from planter/lamp bases.
 lathe('ReefSculpturalLayeredStoneBase',[(.48,-.02),(.59,-.02),(.70,.03),(.73,.11),(.68,.18),(.60,.235)],12 if LOW else 22,['MarineNavy','SlateRock','WarmRock','PearlStone'],[0,0,1,1,2],sx=1.02,sy=.88,phase=.19)
 # Large pink/red organic branches, parent-centerline connections exact.
 mains=[
  ((-.30,.04,.18),(-.27,.05,.63),(-.36,.09,1.13),(-.45,.09,1.55),(-.51,.13,1.84)),
  ((.17,.01,.17),(.25,.02,.53),(.33,.10,.96),(.40,.13,1.40),(.43,.19,1.70)),
  ((-.02,-.24,.18),(.00,-.27,.55),(.03,-.34,.99),(.13,-.39,1.37),(.22,-.36,1.62))]
 for i,p in enumerate(mains):
  rr=[.124,.107,.079,.053,.018] if i==0 else [.105,.090,.064,.047,.016]
  col=['CoralMagenta','CoralRose','CoralPeach'] if i!=2 else['CoralViolet','CoralMagenta','CoralPeach']
  tube('ReefMainLivingSculptureBranch_%d'%i,p,rr,col,6 if LOW else 10,[0,1,1,2])
  for j,station in enumerate((1,2,3)):
   a=Vector(p[station]);angle=(i*2.3+j*2.1+.7);direction=Vector((math.cos(angle),math.sin(angle),0))
   d=.24 if j<2 else .16;mid=a+direction*(d*.58)+Vector((0,0,.14));end=a+direction*d+Vector((0,0,.35 if j<2 else .24))
   # Explicitly clamp radial size while preserving organic curves;
   # every child starts at true parent centerline.
   for u in(mid,end):
    r=math.hypot(u.x,u.y)
    if r>.83:u.x*=.83/r;u.y*=.83/r
   tube('ReefSeatedChildBranch_%d_%d'%(i,j),[tuple(a),tuple(mid),tuple(end)],[rr[station]*.68,rr[station]*.43,.015],col,6 if LOW else 8,[1,2])
   if not LOW and j==1:
    u=mid+direction*.09+Vector((0,0,.15))
    r=math.hypot(u.x,u.y)
    if r>.83:u.x*=.83/r;u.y*=.83/r
    tube('ReefNearNaturalBud_%d_%d'%(i,j),[tuple(mid),tuple(u)],[.030,.012],col,7,[2])
 # Distinct layered open organic orange plate coral with a living
 # stalk grounded in the rock, radial scallops/soft fluted bowl.
 for i,(x,y,h,r,col)in enumerate(((.31,-.14,.46,.30,'CoralAmber'),(.17,-.04,.78,.28,'CoralPeach'),(-.05,.18,.67,.31,'CoralAmber'))):
  tube('ReefPlateStalk_%d'%i,[(x,y,.18),(x*.94,y*.96,h-.15),(x,y,h)],[.078,.065,.075],['CoralRose','CoralAmber'],6 if LOW else 9,[0,1])
  N=12 if LOW else 20;v=[];f=[];mi=[]
  for z0,r0 in ((h-.06,.04),(h-.045,r*.46),(h-.04,r),(h+.025,r),(h+.055,r*.48),(h+.03,.04)):
   for j in range(N):
    a=j*2*math.pi/N;wave=(1+.11*math.cos(5*a+i*.65))
    rr=r0*wave;zz=z0+(.055*math.cos(3*a+i)if r0>r*.8 else 0)
    v.append((x+rr*math.cos(a),y+rr*math.sin(a),zz))
  for l in range(5):
   for j in range(N):
    k=(j+1)%N;f.append((l*N+j,l*N+k,(l+1)*N+k,(l+1)*N+j));mi.append(1 if l in(2,3)else 0)
  f+=[tuple(range(N-1,-1,-1)),tuple(5*N+j for j in range(N))];mi+=[0,1]
  mesh('ReefDistinctPlateCoral_%d'%i,v,f,[col,'CoralIvory'],mi)
 # Low marine sponge hollows, vivid aqua/amber accent seated on stone.
 for i,(x,y,h)in enumerate(((-.39,-.30,.52),(-.53,-.10,.40),(.49,.27,.43))):
  lathe('ReefSmallSpongeTube_%d'%i,[(.055,.16),(.078,.23),(.089,h-.03),(.074,h),(.045,h),(.041,h-.10),(.035,.26)],8 if LOW else 12,['SpongesAqua','CoralIvory'],[0,0,0,1,1,0],(x,y))
def bench():
 # A continuous sculpted ergonomic modern wave seat, NOT a Roblox Seat
 # instance or park bench with repeated wooden strips.
 xs=[-.86,-.76,-.46,0,.46,.76,.86]if not LOW else[-.86,-.70,0,.70,.86]
 section=[(.33,.61),(.24,.66),(.03,.64),(-.16,.665),(-.27,.79),(-.32,1.01),(-.30,1.16)]
 if LOW:section.pop(1) # tiny front-seat bevel simplified, same outer envelope
 v=[];f=[];mi=[];N=len(section);M=len(xs)
 for k,x in enumerate(xs):
  adj=.045*(abs(x)/.86)**2
  for side in(-1,1):
   for j,(y,z)in enumerate(section):
    zz=z+adj*(.4 if j<4 else 1)
    v.append((x,y-(.04 if side<0 and j>3 else 0),zz+side*.039 if j<4 else zz+side*.017))
 # closed one-piece continuous seat/back including actual sculpted side rim
 for k in range(M-1):
  for s in(0,1):
   a=k*2*N+s*N;b=(k+1)*2*N+s*N
   for j in range(N-1):
    f.append((a+j,b+j,b+j+1,a+j+1));mi.append(0 if s==0 else (1 if j in(1,2,3,4)else 2))
  a=k*2*N;b=(k+1)*2*N
  for j in(0,N-1):f.append((a+j,b+j,b+N+j,a+N+j));mi.append(2)
 for k in(0,M-1):
  a=k*2*N
  for j in range(N-1):
   f.append((a+j,a+j+1,a+N+j+1,a+N+j));mi.append(0)
 mesh('BenchContinuousWaveShell',v,f,['BenchIvory','BenchCushion','BenchAqua'],mi)
 # Two genuine shaped marine support brackets physically seated beneath shell.
 for i,x in enumerate((-.54,.54)):
  profile=[(-.25,-.02),(.25,-.02),(.29,.055),(.18,.22),(.145,.49),(.27,.58),(.21,.635),(-.17,.619),(-.25,.49),(-.17,.26),(-.28,.06)]
  prism('BenchMarineCantileverFoot_%d'%i,profile,x,.16,0,['BenchNavy','BenchAqua'])
 # Single connected functional-looking brace physically touches both supports.
 v=[(x,y,z)for z in(.40,.49)for x,y in((-.62,-.10),(.62,-.10),(.62,.04),(-.62,.04))]
 mesh('BenchIntegratedSeatedCrossBrace',v,[(3,2,1,0),(4,5,6,7),(0,1,5,4),(1,2,6,5),(2,3,7,6),(3,0,4,7)],['BenchNavy'])
def glow_lamp():
 # Floor-lantern inspired by marine nautilus + luminous pearl, distinct
 # from the old brass oil lantern and new paid ceiling fixtures.
 lathe('GlowLampFacetedMarinePlinth',[(.36,-.02),(.46,-.02),(.52,.04),(.48,.125),(.38,.20),(.32,.25)],12 if LOW else 20,['LampNight','LampTeal','PearlStone'],[0,0,1,2,0],sx=1.0,sy=.89,phase=.12)
 lathe('GlowLampShellStemAndSeatedCup',[(.30,.21),(.23,.34),(.17,.48),(.18,.65),(.27,.86),(.30,.94),(.24,1.03),(.11,1.03),(.09,.94)],12 if LOW else 20,['LampNight','LampTeal','LampGold'],[0,0,1,1,0,2,1,0],sx=.95,sy=.95)
 ellipsoid('GlowLampActualEmissiveOpal',(0,0,1.33),(.335,.335,.40),'LampOpal',12 if LOW else 20,8 if LOW else 12)
 # Three curved physically seated petals form an original open sculptural
 # caged pearlescent shell. Each petal springs from the real cup rim and
 # traverses beautiful open silhouette, not a floating ring.
 for i in range(3):
  a=.42+i*2*math.pi/3
  ex=Vector((math.cos(a),math.sin(a),0));ey=Vector((-math.sin(a),math.cos(a),0))
  prof=[(.17,.60,.06),(.31,.80,.105),(.44,1.02,.15),(.48,1.31,.17),(.41,1.57,.145),(.26,1.77,.085),(.12,1.91,.03)]
  if LOW:prof=[prof[k]for k in(0,1,3,5,6)]
  v=[];f=[];mi=[]
  for s in(-1,1):
   for r,z,w in prof:
    for q in(-1,1):v.append(tuple(ex*(r+s*.025)+ey*(w*q)+Vector((0,0,z))))
  N=len(prof);off=N*2
  for l in range(N-1):
   f.append((l*2,(l+1)*2,(l+1)*2+1,l*2+1));mi.append(1)
   f.append((off+l*2,off+(l+1)*2,off+(l+1)*2+1,off+l*2+1));mi.append(0 if l<N-2 else 2)
   for j in(0,1):a0=l*2+j;b0=(l+1)*2+j;f.append((a0,b0,b0+off,a0+off));mi.append(1)
  f+=[(0,1,1+off,off),((N-1)*2,(N-1)*2+1,(N-1)*2+1+off,(N-1)*2+off)];mi+=[0,2]
  mesh('GlowLampPearlescentPetal_%d'%i,v,f,['LampNight','LampTeal','LampGold'],mi)
def finish(key):
 sc=bpy.context.scene
 for o in sc.objects:
  if o.type=='MESH':o.data.calc_loop_triangles()
 ms=[o for o in sc.objects if o.type=='MESH'];pts=[o.matrix_world@v.co for o in ms for v in o.data.vertices]
 lo=[min(v[i]for v in pts)for i in range(3)];hi=[max(v[i]for v in pts)for i in range(3)];rad=max(math.hypot(v.x,v.y)for v in pts)
 assert abs(lo[2]+.02)<1e-5 and rad<=1.00,(key,lo,hi,rad)
 cap={'Decor_RiverPlant':2.66,'Decor_ReefCoral':2.04,'Decor_ViewingBench':1.28,'Decor_GlowLamp':2.055}[key];assert hi[2]<=cap+.00002,(key,hi)
 counts={o.name:len(o.data.loop_triangles)for o in ms};assert all(v<20000 for v in counts.values())
 D=R/'models'/key;D.mkdir(exist_ok=True,parents=True);bpy.context.preferences.filepaths.save_version=0;B=D/(key+SUF+'.blend');bpy.ops.wm.save_as_mainfile(filepath=str(B))
 path=D/(key+SUF+'.glb');bpy.ops.object.select_all(action='SELECT');kwargs=dict(filepath=str(path),export_format='GLB',use_selection=True,export_yup=True,export_animations=False,export_extras=True,export_apply=True);props=bpy.ops.export_scene.gltf.get_rna_type().properties;bpy.ops.export_scene.gltf(**{k:v for k,v in kwargs.items()if k in props.keys()})
 row={'ModelKey':key,'Tier':T,'RawGLB':str(path.relative_to(R)),'RawSHA256':sha(path),'Blend':str(B.relative_to(R)),'BlendSHA256':sha(B),'SourceTriangles':sum(counts.values()),'MaximumMeshTriangles':max(counts.values()),'ActualMeshLeaves':counts,'ArtistBoundsXYZ':[lo,hi],'ActualHorizontalRadius':rad,'RobloxSourceBoundsXYZ':[[lo[0],lo[2],-hi[1]],[hi[0],hi[2],-lo[1]]],'ArtistFloorSocketBaseY':-.02,'OptionalPaidVisualOnly':True,'NativeVerified':False,'NativeAssetId':None,'NoRuntimeOrPriceChange':True}
 (D/(key+SUF+'_ArtistProof.json')).write_text(json.dumps(row,indent=2)+'\n');print('ACTUAL MODERN AQUARIUM DECOR',key,T,row['SourceTriangles'],row['MaximumMeshTriangles'],rad,hi[2],flush=True)
for key in keys:
 bpy.ops.wm.read_factory_settings(use_empty=True);P.clear();palette()
 {'Decor_RiverPlant':riverplant,'Decor_ReefCoral':coral_sculpture,'Decor_ViewingBench':bench,'Decor_GlowLamp':glow_lamp}[key]();bpy.context.view_layer.update();finish(key)
