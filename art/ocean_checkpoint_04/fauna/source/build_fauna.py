"""Original visual-only marine life set. Blender XY seabed, +Z up. No gameplay authority."""
import bpy,bmesh,math,random,json,hashlib,sys
from pathlib import Path
from mathutils import Vector
R=Path(__file__).resolve().parents[1];MOD=R/'models';PRE=R/'previews';M={}
PALETTE={
 'ShellOuter':'#638C87','ShellRib':'#83B4A2','ShellDark':'#3C727A','ShellCream':'#EBD8AE','ShellInner':'#BADDD3','MantleDeep':'#454271','MantleViolet':'#7E6CC1','MantleBlue':'#54B1BF','MantleEdge':'#93D6DA','Flesh':'#746BA5',
 'Rock':'#556D77','RockLight':'#879A97','SpongeAmber':'#F2AB4B','SpongeGolden':'#F6D16D','SpongeCoral':'#F58862','SpongeDeep':'#AC513E','SpongeRim':'#FFD8A1','SpongeInner':'#994C42','Sand':'#DFCBAB'
}
def rgb(h):
 s=[int(h[i:i+2],16)/255 for i in (1,3,5)]
 return (*[x/12.92 if x<=.04045 else ((x+.055)/1.055)**2.4 for x in s],1)
def reset():
 bpy.ops.object.select_all(action='SELECT');bpy.ops.object.delete(use_global=False)
 for k,v in PALETTE.items():
  m=bpy.data.materials.get('TT_Fauna_'+k) or bpy.data.materials.new('TT_Fauna_'+k);m.use_nodes=True
  bs=m.node_tree.nodes['Principled BSDF'];bs.inputs['Base Color'].default_value=rgb(v);bs.inputs['Roughness'].default_value=.79;bs.inputs['Metallic'].default_value=0
  m.diffuse_color=rgb(v);M[k]=m
def mesh(name,verts,faces,mats):
 me=bpy.data.meshes.new(name);me.from_pydata(verts,[],faces);me.update()
 o=bpy.data.objects.new(name,me);bpy.context.collection.objects.link(o)
 slots=list(dict.fromkeys(mats))
 for k in slots:me.materials.append(M[k])
 for p,k in zip(me.polygons,mats):p.material_index=slots.index(k)
 bm=bmesh.new();bm.from_mesh(me);bmesh.ops.recalc_face_normals(bm,faces=bm.faces);bm.to_mesh(me);bm.free();me.update()
 return o
def ico(name,center,size,mat,low=False):
 bpy.ops.mesh.primitive_ico_sphere_add(subdivisions=1 if low else 2,radius=1,location=center)
 o=bpy.context.object;o.name=name;o.scale=size;bpy.ops.object.transform_apply(location=False,rotation=False,scale=True);o.data.materials.append(M[mat]);return o
def rockbed(low=False):
 # Several grounded irregular faceted stone pieces, clustered sculpted footprint, not a generic disk.
 for i,(p,s) in enumerate([((-.87,.25,.31),(1.21,1.53,.39)),((.65,.53,.28),(1.25,1.42,.36)),((.08,-.80,.2),(1.34,1.08,.28)),((1.35,-.02,.14),(.63,.67,.22))]):
  o=ico('NaturalFoundationStone_%d'%i,p,s,'Rock' if i%2==0 else 'RockLight',low);o.rotation_euler[2]=i*.93
def clam_valve(name,low,upper):
 # Fluted organic bivalve shell, a fan with scalloped lip. Connected outer & pearly inner surfaces.
 rings=7 if low else 11;steps=28 if low else 48
 theta=[-1.24+2.48*i/steps for i in range(steps+1)]
 vs=[];fs=[];mat=[]
 for inside in (False,True):
  for j in range(rings+1):
   t=.045+.955*j/rings
   for a in theta:
    scallop=.075*math.cos(a*18)
    s=(1+scallop*t*t)
    x=2.53*t*math.sin(a)*s;y=3.75*t*math.cos(a)*s
    # Hinged rear, convex exterior, shallow concave inner bowl, thicker wavy lip.
    z=-.34*math.sin(math.pi*t)+.28*t*t+.09*math.cos(a*18)*t
    if inside:z+=.13+.045*t
    if upper:
     # Valves meet at a real hinge; upper convex face flips beneath the lifted inner shell.
     z=-z;ang=math.radians(62)
     yy=y*math.cos(ang)-z*math.sin(ang);zz=y*math.sin(ang)+z*math.cos(ang);y,z=yy,zz
    vs.append((x,y-1.66,z+.62))
 n=(rings+1)*(steps+1);stride=steps+1
 for side in (0,1):
  for j in range(rings):
   for i in range(steps):
    a=side*n+j*stride+i;b=a+1;c=b+stride;d=a+stride
    fs.append((a,b,c,d) if side==0 else (d,c,b,a))
    if side==0:
     mod=math.cos((theta[i]+theta[i+1])*.5*18)
     mat.append('ShellRib' if mod>.6 else 'ShellOuter' if mod>-.6 else 'ShellDark')
    else:mat.append('ShellInner' if j<rings-2 else 'ShellCream')
 for j in (0,rings):
  for i in range(steps):
   a=j*stride+i;b=a+1;fs.append((a,b,n+b,n+a));mat.append('ShellCream' if j==rings else 'ShellDark')
 for i in (0,steps):
  for j in range(rings):
   a=j*stride+i;b=a+stride;fs.append((a,b,n+b,n+a));mat.append('ShellCream')
 return mesh(name,vs,fs,mat)
def mantle(low):
 # Continuous scalloped mantle sheet with a smoothly integrated thick outer lip.
 n=28 if low else 48;rings=6 if low else 10
 vs=[];fs=[];m=[]
 for side in (0,1):
  for j in range(rings+1):
   t=.12+.80*j/rings
   for i in range(n+1):
    a=-1.18+2.36*i/n
    w=.09*math.cos(a*16)*t*t
    x=2.32*t*math.sin(a)*(1+w);y=-1.61+3.43*t*math.cos(a)*(1+w)
    z=.67+.21*math.sin(math.pi*t)+.28*t*t+.15*math.sin(a*16)*t*t
    if side:z-=.11
    vs.append((x,y,z))
 N=(rings+1)*(n+1);stride=n+1
 for side in (0,1):
  for j in range(rings):
   for i in range(n):
    a=side*N+j*stride+i;b=a+1;c=b+stride;d=a+stride;fs.append((a,b,c,d) if side==0 else (d,c,b,a))
    f=math.cos((i+.5)*math.tau/7)
    m.append('MantleDeep' if side else ('MantleEdge' if j>=rings-1 else 'MantleBlue' if f>.36 else 'MantleViolet' if f>-.6 else 'MantleDeep'))
 for j in (0,rings):
  for i in range(n):
   a=j*stride+i;b=a+1;fs.append((a,b,N+b,N+a));m.append('MantleEdge')
 for i in (0,n):
  for j in range(rings):
   a=j*stride+i;b=a+stride;fs.append((a,b,N+b,N+a));m.append('MantleViolet')
 mesh('ContinuousScallopedMantle',vs,fs,m)
def clam(low):
 rockbed(low);clam_valve('LowerFlutedValve',low,False);clam_valve('RaisedFlutedValve',low,True)
 ico('OrganicHinge', (0,-1.54,.63),(.64,.40,.32),'ShellDark',low)
 mantle(low)
 # Siphon soft folds, integrated in mantle center.
 ico('MantleSiphon', (0,-.43,.90),(.31,.42,.14),'MantleDeep',low)
def tube(name,center,rad,height,lean,main,low,seed):
 rng=random.Random(seed);N=9 if low else 15;L=5 if low else 9
 # Thick hollow continuous tube wall and rounded lip. Irregular tapered growth.
 phase=rng.random()*math.tau;v=[];f=[];m=[]
 # Each ring from base to open lip. Inner surface slightly shallower, closed bottom.
 for surf in (0,1):
  for j in range(L+1):
   t=j/L;z=center[2]+t*height
   if surf:z+=.12*(1-t)
   cx=center[0]+lean[0]*t*t;cy=center[1]+lean[1]*t*t
   R=rad*(.72+.18*t+.14*t*t+.08*math.sin(t*math.pi))
   if surf:R*=.70
   for i in range(N):
    a=i*math.tau/N;rr=R*(1+.10*math.sin(3*a+phase)+.035*math.cos(a*5+phase))
    heightwiggle=.10*math.sin(a*3+phase)*t**4
    v.append((cx+rr*math.cos(a),cy+rr*math.sin(a),z+heightwiggle))
 n=(L+1)*N
 for surf in (0,1):
  for j in range(L):
   for i in range(N):
    a=surf*n+j*N+i;b=surf*n+j*N+(i+1)%N;c=b+N;d=a+N
    f.append((a,b,c,d) if surf==0 else (d,c,b,a))
    m.append('SpongeInner' if surf else (main if i%4 else ('SpongeGolden' if main=='SpongeAmber' else 'SpongeDeep')))
 for ring in (0,L):
  for i in range(N):
   a=ring*N+i;b=ring*N+(i+1)%N;f.append((a,b,n+b,n+a));m.append('SpongeRim' if ring==L else main)
 # Seal basal cavity floor; individual actual hollow opening remains above.
 f.append(tuple(reversed(range(n,n+N))));m.append('SpongeDeep')
 f.append(tuple(range(N)));m.append(main)
 return mesh(name,v,f,m)
def sponge(low):
 rockbed(low)
 # Distinct natural asymmetric silhouettes, no duplicated cylinder texture.
 stems=[
 ('MainAmber',(-.47,.10,.40),.64,3.15,(-.44,.02),'SpongeAmber',21),
 ('GoldenSide',(.42,.36,.40),.56,2.52,(.55,.44),'SpongeAmber',35),
 ('CoralTall',(-.05,-.67,.33),.45,2.72,(-.1,-.50),'SpongeCoral',83),
 ('OrangeFront',(.59,-.33,.33),.46,1.68,(.55,-.43),'SpongeCoral',62),
 ('SmallAmber',(-.95,.50,.4),.36,1.47,(-.28,.42),'SpongeAmber',43),
 ('ShortCoral',(.95,.48,.35),.32,1.18,(.43,.16),'SpongeCoral',97)]
 for x in stems:tube(*x[:-1],low,x[-1])
def stats():
 obs=[o for o in bpy.context.scene.objects if o.type=='MESH']
 pts=[o.matrix_world@v.co for o in obs for v in o.data.vertices];ns=[]
 for o in obs:o.data.calc_loop_triangles();ns.append(len(o.data.loop_triangles))
 return {'Triangles':sum(ns),'MaxMeshTriangles':max(ns),'Meshes':len(ns),'BoundsBlender':[[min(p[i] for p in pts) for i in range(3)],[max(p[i] for p in pts) for i in range(3)]]}
def save(key,fn,low=False):
 reset();fn(low);bpy.context.view_layer.update();s=stats();assert s['MaxMeshTriangles']<20000
 bpy.ops.wm.save_as_mainfile(filepath=str(MOD/(key+'.blend')),compress=True)
 bpy.ops.export_scene.gltf(filepath=str(MOD/(key+'.glb')),export_format='GLB',export_apply=True,export_yup=True,export_animations=False)
 data=(MOD/(key+'.glb')).read_bytes();s.update(File=key+'.glb',SHA256=hashlib.sha256(data).hexdigest(),Bytes=len(data),NativeVerified=False)
 print('MODEL',key,s,flush=True);return s
def render(key):
 reset();bpy.ops.import_scene.gltf(filepath=str(MOD/(key+'.glb')));bpy.context.view_layer.update();s=bpy.context.scene;b=stats()['BoundsBlender'];target=Vector([(a+c)/2 for a,c in zip(*b)]);d=max(c-a for a,c in zip(*b))
 bpy.ops.mesh.primitive_plane_add(size=d*6,location=(0,0,min(b[0][2]-.025,-.15)));o=bpy.context.object;o.data.materials.append(M['Sand'])
 bpy.ops.object.camera_add(location=target+Vector((1.7,2.4,1.45))*d);cam=bpy.context.object;cam.rotation_euler=(target-cam.location).to_track_quat('-Z','Y').to_euler();cam.data.type='ORTHO';cam.data.ortho_scale=d*1.70;s.camera=cam
 s.render.engine='CYCLES';s.cycles.samples=32;s.cycles.use_denoising=False
 s.render.resolution_x=1030;s.render.resolution_y=820;s.render.resolution_percentage=100
 s.world.use_nodes=True;s.world.node_tree.nodes['Background'].inputs[0].default_value=(.26,.42,.54,1);s.world.node_tree.nodes['Background'].inputs[1].default_value=.88
 bpy.ops.object.light_add(type='AREA',location=(5,6,9));l=bpy.context.object;l.data.energy=900;l.data.shape='DISK';l.data.size=6;l.rotation_euler=(target-l.location).to_track_quat('-Z','Y').to_euler()
 bpy.ops.object.light_add(type='SUN',location=(0,0,15));l=bpy.context.object;l.data.energy=2.0;l.rotation_euler=(.45,-.65,-.6);l.data.angle=.22
 s.view_settings.view_transform='AgX';s.render.image_settings.file_format='PNG';s.render.filepath=str(PRE/(key+'_Actual.png'));bpy.ops.render.render(write_still=True)
def verify(key,record):
 reset();bpy.ops.import_scene.gltf(filepath=str(MOD/(key+'.glb')));bpy.context.view_layer.update();s=stats()
 assert s['Triangles']==record['Triangles'] and s['MaxMeshTriangles']==record['MaxMeshTriangles']
 assert max(abs(x-y) for a,b in zip(s['BoundsBlender'],record['BoundsBlender']) for x,y in zip(a,b))<.0002
 deg=0
 for o in bpy.context.scene.objects:
  if o.type=='MESH':
   o.data.calc_loop_triangles()
   deg+=sum(1 for tri in o.data.loop_triangles if tri.area<1e-10)
 assert not deg,(key,deg)
 s['DegenerateTriangles']=deg;s['SHA256']=hashlib.sha256((MOD/(key+'.glb')).read_bytes()).hexdigest();assert s['SHA256']==record['SHA256'];return s
MODELS={'Habitat_GiantClam_A':clam,'Habitat_SpongeChimneys_A':sponge}
args=sys.argv[sys.argv.index('--')+1:] if '--' in sys.argv else ['build']
if args[0]=='build':
 m={}
 for k,f in MODELS.items():m[k]=save(k,f);m[k+'_LOD1']=save(k+'_LOD1',f,True)
 (R/'reports/FAUNA_ART_MANIFEST.json').write_text(json.dumps({'Scope':'Decorative noncatchable noncollidable original visual assets; awaiting certified placements/native import','Assets':m},indent=2)+'\n')
 proof={k:verify(k,row) for k,row in m.items()}
 (R/'reports/FAUNA_REIMPORT_PROOF.json').write_text(json.dumps(proof,indent=2)+'\n');print('ALL VERIFIED',flush=True)
elif args[0]=='render':
 for k in MODELS:render(k)
