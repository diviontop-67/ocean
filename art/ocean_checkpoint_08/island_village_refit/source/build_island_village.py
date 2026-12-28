"""Original warm coastal village common island refinement.
Retains exact canonical source shore union and flat native ground,
private plot boundaries and all actual public anchor routes. No runtime."""
import bpy,math,json,sys,random,hashlib
from pathlib import Path
from mathutils import Vector
P=Path(__file__).resolve().parent.parent
sys.path.insert(0,str(P/'source'));import village_mesh_lib as lib
B=lib.B
PLAN=json.loads((P/'VILLAGE_LAYOUT_SOURCE_PLAN.json').read_text())
PAL={
'SandCream':'#E9D2A0','SandWarm':'#DDBD84','SandShade':'#C3AA7A','SandLight':'#F0DFC0',
'Grass':'#92B66C','GrassOlive':'#8BB066','GrassLime':'#9EBE76','GrassMeadow':'#96B970',
'GardenGrass':'#739859','CliffBase':'#586E70','CliffLight':'#82908A','CliffSand':'#AFA994',
'PaveCream':'#E8D8B5','PaveSand':'#DCC7A0','PaveLight':'#F2E4C7','PaveEdge':'#C6B28D','PaveRose':'#D9C1A0',
'TimberHoney':'#BE8952','TimberLight':'#D3A66C','TimberDark':'#825C3E','TimberShade':'#A67548',
'Terracotta':'#BA7855','OceanBlue':'#3B719B','OceanNavy':'#25485F','CreamStone':'#E4D4B6','CreamShade':'#CBB998',
'TreeBark':'#795641','TreeBarkLight':'#A27850','GreenDark':'#527A4C','Green':'#789F56','GreenLight':'#9FB965',
'RedDark':'#A95A43','Red':'#C8734B','RedLight':'#DD9157','AmberDark':'#B58B41','Amber':'#D4A954','AmberLight':'#E2C277',
'LeafDark':'#527D47','LeafGreen':'#6C9C54','LeafLight':'#99BA67','Soil':'#99734F','FlowerCoral':'#D8785C','FlowerOchre':'#E7C46C','FlowerCream':'#F2DEAC','FlowerRose':'#D39A85','FlowerStem':'#688B4C','SeaBlue':'#78C1CC','CanvasCream':'#EFE0BB','PennantTerracotta':'#C57155','PennantGold':'#D9B66C','PennantBlue':'#577E9C','RopeDark':'#75614B','LanternWarm':'#FFE1A4'}
def rgb(h):
 vals=[int(h[i:i+2],16)/255 for i in(1,3,5)]
 return tuple(v/12.92 if v<=.04045 else((v+.055)/1.055)**2.4 for v in vals)
def reset():
 bpy.ops.object.select_all(action='SELECT');bpy.ops.object.delete(use_global=False)
 for m in list(bpy.data.meshes):
  if not m.users:bpy.data.meshes.remove(m)
 for m in list(bpy.data.materials):
  if not m.users:bpy.data.materials.remove(m)
 lib.M={}
 for k,h in PAL.items():
  m=bpy.data.materials.new('Village_'+k);m.use_nodes=True;n=m.node_tree.nodes.get('Principled BSDF');n.inputs['Base Color'].default_value=(*rgb(h),1);n.inputs['Roughness'].default_value=.82;m.diffuse_color=(*rgb(h),1)
  if k=='LanternWarm':n.inputs['Emission Color'].default_value=(*rgb(h),1);n.inputs['Emission Strength'].default_value=.65
  lib.M[k]=m
def canonical_coast():
 out=[]
 for i in range(64):
  a=i*math.tau/64;sg=lambda x:math.copysign(abs(x)**.48,x)
  jitter=1+.012*math.sin(a*7)+.008*math.cos(a*11);dz=.03*math.sin(a*9);factor=.92+.07*max(0,min(1,(-3+4.5-dz)/2.9))
  # Exact source Roblox z is signed negative sin.
  out.append((136*sg(math.cos(a))*factor*jitter,-110*sg(math.sin(a))*factor*jitter))
 return out
def ray_hit(poly,a):
 u=(math.cos(a),math.sin(a));hit=[]
 for i,p in enumerate(poly):
  q=poly[(i+1)%len(poly)];d=(q[0]-p[0],q[1]-p[1]);det=u[0]*d[1]-u[1]*d[0]
  if abs(det)<1e-12:continue
  t=(p[0]*d[1]-p[1]*d[0])/det;s=(p[0]*u[1]-p[1]*u[0])/det
  if t>=0 and -.0001<=s<=1.0001:hit.append(t)
 return max(hit,default=0)
def outline():
 coast=canonical_coast();core=[(-125,-101),(125,-101),(125,101),(-125,101)]
 angles=sorted(set([i*math.tau/128 for i in range(128)]+[math.atan2(z,x)%math.tau for x,z in coast+core]))
 return [(max(ray_hit(coast,a),ray_hit(core,a))*math.cos(a),max(ray_hit(coast,a),ray_hit(core,a))*math.sin(a),a)for a in angles]
def land(q,low):
 out=outline();N=len(out)
 # Genuine same coastline footprint, warmer layered sandy shore. Surface
 # exactly plane Y=0 on native island base; colors define organic curving
 # grass/sand edges, no visual mountains or proxy changes under plots.
 rings=[]
 for scale,y in[(.935,-4.2),(.965,-2.2),(.985,-.70),(1,-.22),(1,0)]:
  rings.append([B((x*scale,y,z*scale))for x,z,a in out])
 inner=[]
 for x,z,a in out:
  f=.945+.012*math.sin(5*a+.45)+.009*math.sin(11*a-1.3);inner.append((x*f,z*f))
 rings.append([B((x,0,z))for x,z in inner])
 for ff in(.73,.44,.20):
  rings.append([B((x*(ff+.012*math.sin(i*.62)),0,z*(ff+.012*math.sin(i*.62))))for i,(x,z)in enumerate(inner)])
 # Adjacent triangles, no coplanar duplicate planes. True low-poly
 # patchwork of subtle greens across the actual ground.
 mats=['CliffBase','CliffLight','SandShade','SandWarm','SandCream']
 for j in range(len(rings)-1):
  for i in range(N):
   k=(i+1)%N;vs=[rings[j][i],rings[j][k],rings[j+1][k],rings[j+1][i]]
   if j<5:
    mat=mats[j]
    if j==4 and i%13 in(0,1,2):mat='SandLight'
    q.add('Terrain',mat,vs,[(0,1,2,3)])
   else:
    # Avoid broad radial zebra stripes: dominant natural lawn,
    # subtly varied small angular patches independent across rings.
    choices=['Grass','Grass','Grass','GrassMeadow','Grass','GrassOlive','Grass','GrassLime']
    rng=random.Random((i//4)*113+j*9821);mat=choices[rng.randrange(len(choices))]
    q.add('Terrain',mat,vs,[(0,1,2),(0,2,3)])
 for i in range(N):
  k=(i+1)%N;q.add('Terrain','Grass',[rings[-1][i],rings[-1][k],B((0,0,0))],[(0,1,2)])
  q.add('Terrain','CliffBase',[B((0,-4.2,0)),rings[0][k],rings[0][i]],[(0,1,2)])
 return out
def path_center(x):
 # Warm village route visually meanders but broad lane still contains
 # every accepted straight source route. Ends align to actual harbor.
 env=min(1,max(0,(125-abs(x))/20))
 return env*(1.35*math.sin(x*.042)+.48*math.sin(x*.115+.6))
def interp_path(points):
 n=len(points);out=[]
 for i,p in enumerate(points):
  prev=points[max(0,i-1)];nxt=points[min(n-1,i+1)];dx=nxt[0]-prev[0];dz=nxt[1]-prev[1];d=math.hypot(dx,dz)
  out.append((p[0],p[1],-dz/d,dx/d))
 return out
def path_ribbon(q,points,halfwidth,mat,y=.023,tiles=False,wood=False,low=False):
 frames=interp_path(points)
 def pos(row,v,yy):return B((row[0]+row[2]*v,yy,row[1]+row[3]*v))
 # Single continuous base ribbon. Distinct tiny height offsets between
 # actual tiles and underlying pad, never coplanar duplicate materials.
 for i,(a,b)in enumerate(zip(frames,frames[1:])):
  vv=[pos(a,-halfwidth,y),pos(b,-halfwidth,y),pos(b,halfwidth,y),pos(a,halfwidth,y)]
  q.add('PathBase',mat,vv,[(0,1,2,3)])
  for s in(-1,1):
   vv=[pos(a,s*halfwidth,y+.007),pos(b,s*halfwidth,y+.007),pos(b,s*(halfwidth+.14),y+.007),pos(a,s*(halfwidth+.14),y+.007)]
   q.add('PathEdge','TimberDark'if wood else'PaveEdge',vv,[(0,1,2,3)])
  if tiles or wood:
   dx=b[0]-a[0];dz=b[1]-a[1];d=math.hypot(dx,dz)
   lanes=1 if wood else(2 if low else 3)
   n=max(1,math.ceil(d/(1.15 if wood and not low else 2.1 if wood else 6.0)))
   for j in range(n):
    t0=j/n+.012/n;t1=(j+1)/n-.012/n
    def lerp(t):return tuple(a[k]+(b[k]-a[k])*t for k in range(4))
    A,Bb=lerp(t0),lerp(t1)
    for k in range(lanes):
     v0=-halfwidth+k*2*halfwidth/lanes+.027;v1=-halfwidth+(k+1)*2*halfwidth/lanes-.027
     vv=[pos(A,v0,y+.010),pos(Bb,v0,y+.010),pos(Bb,v1,y+.010),pos(A,v1,y+.010)]
     material=(['TimberHoney','TimberLight','TimberShade'][(i*3+j)%3]if wood else['PaveCream','PaveSand','PaveLight','PaveRose'][(i*5+k*2+j)%4])
     q.add('PathPavers',material,vv,[(0,1,2,3)])
def paths(q,low):
 xs=list(range(-124,91,5))+[92]
 path_ribbon(q,[(x,path_center(x))for x in xs],5.80,'PaveCream',.022,True,False,low)
 xs=[92+i*(33/14)for i in range(15)]
 path_ribbon(q,[(x,path_center(x))for x in xs],5.78,'TimberShade',.025,True,True,low)
 for p in PLAN['Plots']:
  x,z=p['Entrance'];sg=1 if z>0 else -1
  y0=path_center(x)+sg*5.45;end=sg*17.14
  points=[]
  for i in range(7):
   t=i/6;points.append((x+.44*math.sin(math.pi*t)*(1 if x>=0 else-1),y0+(end-y0)*t))
  path_ribbon(q,points,3.25,'PaveSand',.034,True,False,low)
 for m in PLAN['Merchants']:
  x,z=m['Stand'];sg=1 if z>0 else-1;start=path_center(x)+sg*4.65
  path_ribbon(q,[(x,start),(x-.26,sg*7.0),(x,z)],2.16,'PaveCream',.037,True,False,low)
  # Quiet rounded turnout under genuine NPC stand; no marker baked.
  oval(q,'MerchantTurnout','PaveLight',x,z,2.30,2.05,.052,12 if low else 20)
 for sg in(-1,1):
  path_ribbon(q,[(-104,path_center(-104)),(-110,sg*5.5),(-119,sg*9)],2.4,'PaveSand',.036,True,False,low)
  for x in(-38.7,38.7):
   pts=[(x+.14*math.sin(j*.65),sg*(17.2+(98-17.2)*j/16))for j in range(17)]
   path_ribbon(q,pts,1.20,'SandLight',.023,False,False,low)
def oval(q,g,m,x,z,rx,rz,y,n=20):
 vv=[B((x,y,z))]+[B((x+rx*math.cos(i*math.tau/n),y,z+rz*math.sin(i*math.tau/n)))for i in range(n)]
 q.add(g,m,vv,[(0,i+1,(i+1)%n+1)for i in range(n)])
def capsule(q,g,m,x,z,rx,rz,y,alongX=True,n=10):
 if alongX:
  r=rz;d=max(0,rx-r);v=[(x+d+r*math.cos(a*math.pi/n-math.pi/2),z+r*math.sin(a*math.pi/n-math.pi/2))for a in range(n+1)]+[(x-d+r*math.cos(a*math.pi/n+math.pi/2),z+r*math.sin(a*math.pi/n+math.pi/2))for a in range(n+1)]
 else:
  r=rx;d=max(0,rz-r);v=[(x+r*math.sin(a*math.pi/n-math.pi/2),z+d+r*math.cos(a*math.pi/n-math.pi/2))for a in range(n+1)]+[(x+r*math.sin(a*math.pi/n+math.pi/2),z-d+r*math.cos(a*math.pi/n+math.pi/2))for a in range(n+1)]
 q.prism(g,m,v,y-.09,y)
 return v
def ico(q,g,m,c,scale,seed,sub=False):
 rng=random.Random(seed);phi=(1+math.sqrt(5))/2
 verts=[Vector(x).normalized()for x in[(-1,phi,0),(1,phi,0),(-1,-phi,0),(1,-phi,0),(0,-1,phi),(0,1,phi),(0,-1,-phi),(0,1,-phi),(phi,0,-1),(phi,0,1),(-phi,0,-1),(-phi,0,1)]]
 faces=[(0,11,5),(0,5,1),(0,1,7),(0,7,10),(0,10,11),(1,5,9),(5,11,4),(11,10,2),(10,7,6),(7,1,8),(3,9,4),(3,4,2),(3,2,6),(3,6,8),(3,8,9),(4,9,5),(2,4,11),(6,2,10),(8,6,7),(9,8,1)]
 if sub:
  new=[];cache={}
  def mid(a,b):
   k=tuple(sorted((a,b)))
   if k not in cache:cache[k]=len(verts);verts.append((verts[a]+verts[b]).normalized())
   return cache[k]
  for a,b,c0 in faces:
   ab=mid(a,b);bc=mid(b,c0);ca=mid(c0,a);new.extend([(a,ab,ca),(b,bc,ab),(c0,ca,bc),(ab,bc,ca)])
  faces=new
 vv=[]
 for v in verts:
  f=rng.uniform(.90,1.06);vv.append(B(tuple(c[i]+v[i]*scale[i]*f for i in range(3))))
 q.add(g,m,vv,faces)
def tube(q,g,m,points,radii,n=10):
 pts=[B(p)for p in points];vv=[];ff=[]
 for i,p in enumerate(pts):
  d=pts[min(len(pts)-1,i+1)]-pts[max(0,i-1)];rot=d.to_track_quat('Z','Y').to_matrix()
  for j in range(n):
   t=j*math.tau/n;vv.append(p+rot@Vector((math.cos(t)*radii[i],math.sin(t)*radii[i],0)))
 for i in range(len(pts)-1):
  for j in range(n):ff.append((i*n+j,i*n+(j+1)%n,(i+1)*n+(j+1)%n,(i+1)*n+j))
 ff.append(tuple(range(n-1,-1,-1)));ff.append(tuple(range((len(pts)-1)*n,len(pts)*n)))
 q.add(g,m,vv,ff)
def tree(q,x,z,color,seed,low,height=8.7):
 rng=random.Random(seed);s=height/8.7
 lean=rng.uniform(-.26,.26);lean2=rng.uniform(-.23,.23);n=6 if low else 8
 tube(q,'TreeTrunk','TreeBark',[(x,0,z),(x+.12,1.55*s,z-.08),(x+lean,3.28*s,z+lean2),(x+lean*.9,4.96*s,z+lean2*.85),(x+lean*.85,6.18*s,z+lean2*.9)],[.44,.35,.27,.19,.11],n)
 # Organic branch forks and low root flares. Leaf masses have separate
 # asymmetrical facets, no generic sphere repeated as a full tree.
 for i in range(4):
  a=i*math.tau/4+rng.uniform(-.3,.3)
  dx,dz=math.cos(a),math.sin(a)
  tube(q,'TreeBranch','TreeBarkLight'if i%2 else'TreeBark',[(x+lean*.4,3.73*s,z+lean2*.5),(x+.76*dx,5.05*s,z+.76*dz),(x+1.5*dx,6.35*s,z+1.5*dz)],[.19,.135,.07],n)
  if not low:tube(q,'TreeRoot','TreeBark',[(x,0.35,z),(x+.60*dx,.17,z+.60*dz),(x+1.08*dx,.035,z+1.08*dz)],[.25,.15,.035],7)
 if color=='RedMaple':m=['RedDark','Red','RedLight']
 elif color=='AmberMaple':m=['AmberDark','Amber','AmberLight']
 else:m=['GreenDark','Green','GreenLight']
 # Distinct crown language rather than identical round balloons:
 # red maple taller and narrower, amber broad spreading, green layered.
 crown=(1.62,1.54*s,1.56)if color=='RedMaple'else((1.92,1.28*s,1.74)if color=='AmberMaple'else(1.84,1.40*s,1.88))
 ico(q,'TreeCanopy',m[1],(x+lean,7.0*s,z+lean2),crown,seed+11,not low)
 for i in range(5 if low else 7):
  a=i*math.tau/(5 if low else 7)+rng.uniform(-.28,.28)+seed%5*.11
  r=rng.uniform(.90,1.45)if color=='RedMaple'else rng.uniform(1.05,1.67)
  yy=(rng.uniform(6.12,6.77)if color=='RedMaple'else rng.uniform(5.88,6.68))*s;sc=rng.uniform(1.13,1.55)
  rx=sc*(1.05 if color=='AmberMaple'else .91 if color=='RedMaple'else 1.0)
  ico(q,'TreeCanopy',m[i%3],(x+math.cos(a)*r,yy,z+math.sin(a)*r),(rx,rng.uniform(.95,1.48)*s,sc*.91),seed+90+i,not low and i%2==0)
def bloom(q,x,z,y,mat,seed,low):
 rng=random.Random(seed);h=rng.uniform(.24,.52);r=.105 if low else .12
 # Tiny flower stems are three real bent facets, not dozens of
 # unseen tube triangles. Preserve petal silhouette at player height.
 stem=[B((x-.018,y,z)),B((x+.018,y,z)),B((x,y,z-.014)),B((x+.048,y+h,z-.03)),B((x+.072,y+h,z-.03)),B((x+.060,y+h,z-.041))]
 q.add('FlowerStem','FlowerStem',stem,[(0,1,4,3),(1,2,5,4),(2,0,3,5)])
 # Five original petals, faceted raised centre with planted leaves.
 c=(x+.06,y+h,z-.03);n=4 if low else 5
 for j in range(n):
  a=j*math.tau/n;dx,dz=math.cos(a),math.sin(a);ux,uz=-dz,dx
  v=[B(c),B((c[0]+dx*r+ux*r*.48,c[1]+.028,c[2]+dz*r+uz*r*.48)),B((c[0]+dx*r*1.69,c[1]+.045,c[2]+dz*r*1.69)),B((c[0]+dx*r-ux*r*.48,c[1]+.028,c[2]+dz*r-uz*r*.48))]
  q.add('GardenPetals',mat,v,[(0,1,2,3)])
 oval(q,'FlowerCenter','FlowerCream',c[0],c[2],.055,.055,c[1]+.05,5 if low else 6)
 for j in(-1,1)if not low else(1,):
  v=[B((x,y+.14,z)),B((x+j*.15,y+.22,z-.07)),B((x+j*.26,y+.23,z)),B((x+j*.1,y+.21,z+.10))]
  q.add('FlowerLeaves','LeafGreen'if j<0 else'LeafLight',v,[(0,1,2,3)])
def garden(q,p,seed,low):
 x,z=p['X'],p['Z'];rx,rz=p['HalfExtent'];along=rx>=rz
 capsule(q,'GardenStoneBorder','CreamShade',x,z,rx*.98,rz*.98,.15,along,5 if low else 8)
 capsule(q,'GardenBed','Soil',x,z,rx*.88,rz*.83,.178,along,5 if low else 8)
 rng=random.Random(seed);n=4 if low else 7
 for j in range(n):
  t=(j+.5)/n*2-1
  xx=x+rx*.78*t if along else x+rng.uniform(-.12,.12)*rx
  zz=z+rz*.78*t if not along else z+rng.uniform(-.12,.12)*rz
  scale=(min(.35,rx*.35),rng.uniform(.20,.32),min(.35,rz*.35))
  ico(q,'GardenFoliage',['LeafDark','LeafGreen','LeafLight'][j%3],(xx,.39,zz),scale,seed+j,False)
  bloom(q,xx,zz,.37,'FlowerCoral'if p['Color']=='Coral'else'FlowerOchre',seed+j+15,low)
  if not low and j%2==0:bloom(q,xx+(.11 if along else-.10),zz+(.09 if along else .14),.35,'FlowerRose'if p['Color']=='Coral'else'FlowerCream',seed+j+31,low)
def bench_arc(q,x,z,a0,a1,low):
 # Original gentle arc bench nestles around actual garden, not a fake seat.
 R=2.74;N=3 if low else 5
 for j in range(N):
  a=a0+(a1-a0)*(j+.5)/N;d=(a1-a0)/N;xx=x+R*math.cos(a);zz=z+R*math.sin(a)
  rot=__import__('mathutils').Matrix.Rotation(-a-math.pi/2,3,'Z')
  q.boxB('GatherSeat','TimberLight',B((xx,.59,zz)),(R*d*.96,.63,.13),.025 if not low else 0,rot)
  q.boxB('GatherBack','TimberHoney',B((x+(R+.25)*math.cos(a),1.0,z+(R+.25)*math.sin(a))),(R*d*.95,.13,.24),.025 if not low else 0,rot)
  if j in(0,N-1)or j==N//2:
   q.box('GatherLeg','TimberDark',(xx,.27,zz),(.26,.53,.26),.02 if not low else 0)
   q.beam('GatherBackPost','TimberDark',(xx,.45,zz),(x+(R+.25)*math.cos(a),1.03,z+(R+.25)*math.sin(a)),.10,.13,0)
def gather(q,p,seed,low):
 x,z=p['X'],p['Z'];sg=1 if z>=0 else -1
 oval(q,'GatheringPaving','PaveRose',x,z,3.78,3.35,.046,14 if low else 28)
 oval(q,'GatheringGardenStone','CreamShade',x,z,1.75,1.52,.09,14 if low else 24)
 oval(q,'GatheringGardenSoil','Soil',x,z,1.56,1.32,.108,14 if low else 24)
 tree(q,x,z,p['Color'],seed,low,p['HeightMax'])
 # Two separated warm timber sitting nooks, open to main promenade.
 # Original gently curved low-poly bench geometry, no Seat/authority.
 bench_arc(q,x,z,(-.45 if sg>0 else math.pi-.45),(.57 if sg>0 else math.pi+.57),low)
 bench_arc(q,x,z,(math.pi-.57 if sg>0 else -.57),(math.pi+.45 if sg>0 else .45),low)
 for j in range(6 if low else 10):
  a=j*math.tau/(6 if low else 10);xx=x+1.2*math.cos(a);zz=z+1.04*math.sin(a)
  ico(q,'GatheringFlowersFoliage','LeafGreen'if j%2 else'LeafLight',(xx,.26,zz),(.18,.18,.18),seed+j+60,False)
  bloom(q,xx,zz,.23,'FlowerCoral'if j%2 else'FlowerOchre',seed+j+130,low)
def coastal(q,p,seed,low):
 x,z=p['X'],p['Z'];oval(q,'CoastalTreeGrass','GardenGrass',x,z,2.2,2.0,.025,12 if low else 22)
 tree(q,x,z,p['Color'],seed,low,p['HeightMax'])
 rng=random.Random(seed)
 for i in range(2 if low else 4):
  a=i*math.tau/4+rng.uniform(-.25,.25);xx=x+math.cos(a)*1.7;zz=z+math.sin(a)*1.6
  ico(q,'CoastalUnderstory','GreenDark'if i%2 else'LeafGreen',(xx,.32,zz),(.47,.38,.45),seed+i+200,not low and i==0)
def wildflower(q,p,seed,low):
 x,z=p['X'],p['Z'];rx,rz=p['HalfExtent'];rng=random.Random(seed)
 # Asymmetrical broad leaf clusters, rounded edge masonry, actual flowers
 # nestle into green shapes rather than repeated identical tiny pots.
 N=10 if low else 18
 poly=[]
 for i in range(N):
  a=i*math.tau/N;r=.93+.055*math.sin(a*3+seed)+.035*math.sin(a*5)
  poly.append((x+rx*r*math.cos(a),z+rz*r*math.sin(a)))
 q.prism('WildflowerCurvedBorder','CreamStone',poly,.035,.15)
 inner=[(x+(xx-x)*.88,z+(zz-z)*.82)for xx,zz in poly]
 q.prism('WildflowerSoil','Soil',inner,.12,.18)
 count=5 if low else 8
 for j in range(count):
  t=(j+.5)/count*2-1;xx=x+rx*.72*t;zz=z+rz*.26*math.sin(j*2.3+seed)
  sc=min(.52,rx*.25,rz*.49);ht=rng.uniform(.36,.60)
  ico(q,'WildflowerBush',['LeafDark','LeafGreen','LeafLight'][j%3],(xx,.37+ht*.30,zz),(sc,ht,sc*.83),seed+j,not low and j in(2,5))
  if not low:
   ico(q,'WildflowerYoungLeaves','LeafLight',(xx+.24*math.sin(j),.39,zz+.20*math.cos(j)),(sc*.68,.31,sc*.65),seed+21+j,False)
  bloom(q,xx,zz,.55+ht*.25,'FlowerCoral'if p['Color']=='Coral'else'FlowerOchre',seed+51+j,low)
  if not low and j%2==0:bloom(q,xx+.12,zz-.13,.52,'FlowerRose'if p['Color']=='Coral'else'FlowerCream',seed+91+j,low)
def pergola(q,p,seed,low):
 x,z=p['X'],p['Z'];sg=1 if z>0 else-1;west=p['Kind']=='PergolaWest'
 # Quiet actual sheltered garden seating; never a new merchant or fake
 # building entrance. Warm cream paved footprint within safe pocket.
 oval(q,'PergolaPaving','PaveRose',x,z,3.1,2.58,.045,16 if low else 26)
 for sx in(-1,1):
  for sz in(-1,1):
   xx=x+sx*2.75;zz=z+sz*2.18
   q.box('PergolaFeet','CreamShade',(xx,.20,zz),(.52,.34,.52),.055 if not low else 0)
   h=6.48 if west else(6.48 if sz==sg else 6.96)
   q.box('PergolaPosts','TimberHoney',(xx,(h+.37)/2,zz),(.36,h-.37,.36),.045 if not low else 0)
   q.box('PergolaPostCap','TimberDark',(xx,h-.15,zz),(.45,.19,.45),.028 if not low else 0)
   # Knee braces above actor shoulder, outside actual reserved routes.
   q.beam('PergolaJoinery','TimberShade',(xx,5.85,zz),(x+sx*1.94,h-.03,zz),.21,.23,.02 if not low else 0)
 if west:
  # Small full warm pitched shingle roof, distinct from open big halls.
  for zz in(z-2.38,z+2.38):
   q.box('PergolaHeader','TimberDark',(x,6.60,zz),(5.94,.27,.31),.035 if not low else 0)
  for sx in(-1,1):
   x0=x;x1=x+sx*3.08;h0=7.56;h1=6.72;dx=x1-x0;angle=math.atan2(h1-h0,abs(dx))*(-sx)
   # Orient local x slope via endpoints, using actual Blender basis.
   slope=math.atan2(h1-h0,dx)
   if sx<0:slope=math.atan2(h0-h1,-dx)
   from mathutils import Matrix
   rot=Matrix.Rotation(-slope,3,'Y')
   for i in range(4 if low else 7):
    t=(i+.5)/(4 if low else 7);cx=x0+(x1-x0)*t;cy=h0+(h1-h0)*t
    q.boxB('PergolaRoof','TimberLight'if i%3 else'TimberHoney',B((cx,cy,z)),(math.hypot(dx,h1-h0)/(4 if low else 7)-.025,5.02,.15),0,rot)
   for zz in(z-2.52,z+2.52):q.beam('PergolaFascia','TimberDark',(x,h0,zz),(x1,h1,zz),.17,.15,.015 if not low else 0)
  q.box('PergolaRoofRidge','TimberDark',(x,7.64,z),(.28,.12,5.08),.022 if not low else 0)
 else:
  # Distinct pale canvas lean-to shade over actual timber framework.
  # Canvas panel has real sloping thickness; open sides and proper posts.
  from mathutils import Matrix
  a=math.atan2(.48,4.65)*(-sg);r=Matrix.Rotation(-a,3,'X')
  q.boxB('PergolaCanvas','CanvasCream',B((x,6.85,z)),(6.02,4.86,.12),.018 if not low else 0,r)
  for sx in(-1,1):
   q.beam('PergolaCanvasEdge','TimberDark',(x+sx*2.96,6.63,z+sg*2.42),(x+sx*2.96,7.10,z-sg*2.42),.18,.19,.02 if not low else 0)
  for i in range(4 if low else 6):
   xx=x-2.67+i*5.34/(3 if low else 5)
   q.beam('PergolaRafters','TimberHoney',(xx,6.60,z+sg*2.42),(xx,7.09,z-sg*2.42),.15,.16,.015 if not low else 0)
  for sz in(-1,1):
   q.box('PergolaHeader','TimberDark',(x,6.62 if sz==sg else 7.08,z+sz*2.28),(5.92,.25,.28),.026 if not low else 0)
 # One actual timber bench in shade, small companion table and two
 # terracotta flower planters; without Seat or Shop gameplay.
 zz=z+sg*1.53
 for sx in(-1,1):
  q.box('PergolaSeatLeg','TimberDark',(x+sx*1.58,.30,zz),(.28,.55,.62),.025 if not low else 0)
  q.box('PergolaBackSupport','TimberShade',(x+sx*1.60,.81,zz+sg*.42),(.18,1.1,.17),.018 if not low else 0)
 for j in range(3 if low else 5):
  q.box('PergolaSeatSlat','TimberLight',(x,.58,zz-.40+(j+.5)*.8/(3 if low else 5)),(3.92,.14,.8/(3 if low else 5)-.025),.022 if not low else 0)
 for h in(.92,1.19):q.box('PergolaBackSlat','TimberHoney',(x,h,zz+sg*.42),(3.92,.19,.14),.024 if not low else 0)
 for sx in(-1,1):
  xx=x+sx*2.25;zz2=z-sg*1.47
  q.cyl('PergolaPlanter','Terracotta',(xx,.30,zz2),.42,.58,8 if low else 12,'Y')
  q.cyl('PergolaPotRim','CreamStone',(xx,.58,zz2),.46,.12,8 if low else 12,'Y')
  ico(q,'PergolaPlant','LeafGreen',(xx,.82,zz2),(.37,.38,.36),seed+int(sx>0),not low)
  bloom(q,xx,zz2,.82,'FlowerCoral'if west else'FlowerOchre',seed+13,low)
 # One elegant hanging warm lantern, bottom >6.55, actual shade.
 q.cyl('PergolaLantern','LanternWarm',(x,6.80,z),.17,.28,8,'Y')
 q.cyl('PergolaLanternCap','TimberDark',(x,6.97,z),.24,.09,8,'Y')
 q.cyl('PergolaLanternCap','TimberDark',(x,6.63,z),.22,.055,8,'Y')
def string_post(q,p,seed,low):
 x,z=p['X'],p['Z']
 q.box('StringPostFoot','CreamStone',(x,.19,z),(.73,.34,.73),.06 if not low else 0)
 q.cyl('StringTimberPost','TimberHoney',(x,4.20,z),.18,7.75,8 if low else 10,'Y')
 q.cyl('StringPostBaseBand','TimberDark',(x,.52,z),.24,.19,8,'Y')
 q.cyl('StringPostBlueCap','OceanBlue',(x,8.17,z),.27,.21,8,'Y')
def elevated_strings(q,low):
 for row in PLAN['OverheadDecorativeStrings']:
  x=row['X'];z0=row['FromZ'];z1=row['ToZ'];end=row['EndpointY'];sag=end-row['MinStringY']
  def at(t):return(x,end-sag*4*t*(1-t),z0+(z1-z0)*t)
  steps=9 if low else 15
  tube(q,'OverheadRope','RopeDark',[at(i/(steps-1))for i in range(steps)],[.029]*steps,5 if low else 6)
  n=5 if low else 8
  for i in range(n):
   a=at((i+.65)/(n+1))
   if row['Kind']=='Pennant':
    px,py,pz=a;v=[B((px,py-.03,pz-.27)),B((px,py-.03,pz+.27)),B((px+.025,py-.39,pz+.025))]
    q.add('OverheadPennants',['PennantTerracotta','PennantGold','CanvasCream','PennantBlue'][i%4],v,[(0,1,2)])
   elif i%2==0:
    px,py,pz=a
    q.cyl('OverheadLantern','LanternWarm',(px,py-.25,pz),.12,.24,6 if low else 8,'Y')
    q.cyl('OverheadLanternCap','TimberDark',(px,py-.10,pz),.17,.065,8,'Y')
    q.cyl('OverheadLanternCap','TimberDark',(px,py-.40,pz),.15,.055,8,'Y')
def shore_accents(q,low):
 # Existing native core and plots remain exact. Small scenic pebbles on
 # narrow outer back shore, avoiding palm/shrub and all player paths.
 rng=random.Random(390)
 for sg in(-1,1):
  for j,x in enumerate((-94,-58,-22,22,58,94)):
   z=sg*100.18
   for k in range(1 if low else 3):
    xx=x+rng.uniform(-.52,.52);zz=z+rng.uniform(-.20,.20)
    ico(q,'ShorePebble','CliffSand'if k%2 else'CliffLight',(xx,.15,zz),(rng.uniform(.25,.55),rng.uniform(.13,.25),rng.uniform(.23,.42)),390+j*9+k+int(sg>0)*100,False)
def build(low=False):
 reset();q=lib.Batch();old=land(q,low);paths(q,low)
 for i,p in enumerate(PLAN['DecorativeProps']):
  if p['Kind']=='GatheringNook':gather(q,p,771+i*22,low)
  elif p['Kind']=='CoastalTree':coastal(q,p,771+i*22,low)
  elif p['Kind']=='WildflowerBank':wildflower(q,p,771+i*22,low)
  elif p['Kind'] in('PergolaWest','PergolaEast'):pergola(q,p,771+i*22,low)
  elif p['Kind']=='StringPost':string_post(q,p,771+i*22,low)
  else:garden(q,p,771+i*22,low)
 elevated_strings(q,low)
 shore_accents(q,low)
 root=q.finish('StormglassIslandBase');bpy.context.view_layer.update();return root,old
def export(low=False):
 root,out=build(low);name='StormglassIslandBase'+('_LOD1'if low else '')
 rows=[]
 for o in root.children_recursive:
  if o.type=='MESH':o.data.calc_loop_triangles();rows.append({'Mesh':o.name,'Triangles':len(o.data.loop_triangles)})
 if max(r['Triangles']for r in rows)>=20000:raise RuntimeError('per leaf triangle cap')
 bpy.context.preferences.filepaths.save_version=0
 bpy.ops.wm.save_as_mainfile(filepath=str(P/'models'/(name+'.blend')),compress=True)
 f=P/'models'/(name+'.glb');bpy.ops.export_scene.gltf(filepath=str(f),export_format='GLB',export_yup=True,export_animations=False,export_apply=True,export_materials='EXPORT')
 info={'Key':name,'Triangles':sum(r['Triangles']for r in rows),'Meshes':len(rows),'MaxMeshTriangles':max(r['Triangles']for r in rows),'SHA256':hashlib.sha256(f.read_bytes()).hexdigest(),'Bytes':f.stat().st_size,'ExactCanonicalOutlineXZ':[[x,z]for x,z,a in out],'SourcePlanSHA256':hashlib.sha256((P/'VILLAGE_LAYOUT_SOURCE_PLAN.json').read_bytes()).hexdigest(),'Rows':rows}
 (P/'reports'/(name+'_authored.json')).write_text(json.dumps(info,indent=2)+'\n')
 print('MODEL',name,info['Triangles'],info['Meshes'],info['MaxMeshTriangles'],info['SHA256'],flush=True)
if __name__=='__main__':
 export(False);export(True)
