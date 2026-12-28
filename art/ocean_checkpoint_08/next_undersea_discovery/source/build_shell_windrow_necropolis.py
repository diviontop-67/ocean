"""Original handcrafted procedural faceted shell windrow. Three distinct
empty, weathered shell forms; a current-aligned eroded shell reef/fossil
assemblage, not a live creature or collectible. Metric Blender studs:
world design footprint +/-10.8 X, +/-3.6 Y, top <=7.5. Roblox X,-Z,Y
source conversion. Genuine optimized near/far with solid stylized colors.
"""
import bpy,math,random,json,hashlib,sys,bmesh
from mathutils import Vector, Matrix
from pathlib import Path
P=Path(__file__).resolve().parent.parent;KEY='Habitat_ShellWindrowNecropolis_A';OUT=P/'models';IMG=P/'preview';PROOF=P/'reports';TAU=2*math.pi

def sha(p):return hashlib.sha256(p.read_bytes()).hexdigest()
PALETTE={
 'PaleShell':(.73,.60,.43), 'ShellIvory':(.88,.80,.66), 'Nacre':(.59,.72,.73), 'ShellViolet':(.46,.32,.48),
 'ShellTan':(.49,.31,.19), 'ShellOchre':(.68,.40,.17), 'ShellShade':(.27,.21,.20), 'CreamRib':(.90,.73,.49),
 'AlgaeTeal':(.055,.29,.25), 'AlgaeMoss':(.23,.39,.21), 'AlgaeCopper':(.49,.27,.11), 'CorallineRose':(.52,.15,.23),
 'Substrate':(.25,.23,.19), 'Sandstone':(.48,.42,.31), 'MauveRim':(.65,.40,.51),
}
def material(name,rgb):
 m=bpy.data.materials.new(name);m.diffuse_color=(*rgb,1);m.use_nodes=True;p=m.node_tree.nodes.get('Principled BSDF');p.inputs['Base Color'].default_value=(*rgb,1);p.inputs['Roughness'].default_value=.68 if name in ('Nacre','ShellIvory','MauveRim')else .88;p.inputs['Metallic'].default_value=.0;m['OriginalStylizedSolidMaterial']=True
 return m
def matset():return {k:material(k,v)for k,v in PALETTE.items()}
class Mesh:
 def __init__(self):self.v=[];self.f=[];self.m=[]
 def add(self,v,f,m,transform=None):
  off=len(self.v);self.v.extend([tuple(transform@Vector(p))if transform is not None else tuple(p)for p in v]);self.f.extend(tuple(off+i for i in x)for x in f);self.m.extend([m]*len(f)if isinstance(m,str)else m)
 def obj(self,name,materials):
  me=bpy.data.meshes.new(name+'_Mesh');me.from_pydata(self.v,[],self.f);me.update()
  keys=sorted(set(self.m));[me.materials.append(materials[k])for k in keys]
  for i,p in enumerate(me.polygons):p.material_index=keys.index(self.m[i]);p.use_smooth=False
  # Orient complete deliberately closed shell thickness solids and substrate.
  bm=bmesh.new();bm.from_mesh(me);bmesh.ops.recalc_face_normals(bm,faces=bm.faces);bm.to_mesh(me);bm.free();me.update()
  uv=me.uv_layers.new(name='UVMap');lo=[min(v.co[i]for v in me.vertices)for i in range(3)];hi=[max(v.co[i]for v in me.vertices)for i in range(3)]
  for poly in me.polygons:
   axis=max(range(3),key=lambda i:abs(poly.normal[i]));axes=[i for i in range(3)if i!=axis];a,b=axes
   for li in poly.loop_indices:
    v=me.vertices[me.loops[li].vertex_index].co;uv.data[li].uv=((v[a]-lo[a])/max(.001,hi[a]-lo[a]),(v[b]-lo[b])/max(.001,hi[b]-lo[b]))
  o=bpy.data.objects.new(name,me);bpy.context.scene.collection.objects.link(o);o['SourceVisualOnly']=True
  return o
def tr(x,y,z,rz=0,rx=0,ry=0,scale=1):
 return Matrix.Translation(Vector((x,y,z)))@Matrix.Rotation(math.radians(rz),4,'Z')@Matrix.Rotation(math.radians(rx),4,'X')@Matrix.Rotation(math.radians(ry),4,'Y')@Matrix.Scale(scale,4)
def grid_closed(fn,nr,na,outer,inner,rim):
 # Two differently shaped surfaces connected along every border, real shell
 # thickness and hollow concavity, no floating decorative sticks/plate.
 vs=[fn(i/nr,j/na,side)for side in (0,1)for i in range(nr+1)for j in range(na+1)];base=(nr+1)*(na+1);idx=lambda i,j:i*(na+1)+j;faces=[];m=[]
 for side in (0,1):
  off=base*side
  for i in range(nr):
   for j in range(na):
    q=tuple(off+idx(a,b)for a,b in ((i,j),(i+1,j),(i+1,j+1),(i,j+1)))
    faces.append(q if side==0 else tuple(reversed(q)));m.append((outer if side==0 else inner)(i/nr,j/na))
 for i in (0,nr):
  for j in range(na):
   a,b=idx(i,j),idx(i,j+1);faces.append((a,b,b+base,a+base));m.append(rim)
 for j in (0,na):
  for i in range(nr):
   a,b=idx(i,j),idx(i+1,j);faces.append((a,b,b+base,a+base));m.append(rim)
 return vs,faces,m
def fan_shell(width,height,depth,nr,na,variant=0):
 def shape(u,v,side):
  a=(v*2-1)*1.13
  # Real irregular scallop rim with asymmetric chipped summit/right shoulder.
  chip=(.080*math.exp(-((v-.72)/.070)**2)+.055*math.exp(-((v-.17)/.046)**2))if variant==0 else(.14*math.exp(-((v-.36)/.10)**2)+.07*math.exp(-((v-.82)/.08)**2))
  edge=1-chip+.022*math.sin(v*TAU*10+.55)+.014*math.sin(v*TAU*3+.4);t=.10+u*(edge-.10)
  ribs=(.5+.5*math.cos(v*TAU*(10 if variant==0 else 7)+.2))**2
  x=width*.5*t*math.sin(a)/math.sin(1.13)
  z=.10+height*t*(.60+.40*math.cos(a*.86))+.035*math.sin(v*TAU*8)*t
  y=depth*(.56*max(0.,math.sin(math.pi*t))**1.5-.30*(abs(a)/1.13)**2)+.15*ribs*math.sin(math.pi*.86*t)
  # The inner surface faces front -Y; outer ribs really modeled.
  if side:y-=.09+.07*t+.03*ribs
  return (x,y,z)
 def out(u,v):
  band=math.sin(u*math.pi*6.2+v*.85)
  return 'CreamRib'if ((.5+.5*math.cos(v*TAU*(10 if variant==0 else 7)))>.83 and .14<u<.82)else ('PaleShell'if band>.35 else ('ShellTan' if band<-.53 else 'ShellOchre'))
 def inn(u,v):return 'Nacre'if u<.36 else 'MauveRim'if u>.83 and math.sin(v*TAU*2.2)>.2 else 'ShellIvory'
 return grid_closed(shape,nr,na,out,inn,'ShellViolet'if variant else'CreamRib')
def spiral_shell(nr,ns):
 # Empty naturally expanding logarithmic chamber. Swept thick shell walls
 # have a real open, ragged large aperture with visible interior, undercut
 # inner whorl, and finer decreasing anterior coil radius.
 vs=[];faces=[];m=[];end=2.10*TAU;rr0=.15;rr1=2.23;k=math.log(rr1/rr0)/end
 def pos(u,ang,side):
  t=end*u;R=rr0*math.exp(k*t);theta=t+math.pi*.52
  # Last mouth gently turns toward viewer, a broad visibly hollow flared horn.
  yy=-.70*max(0,(u-.83)/.17)**2
  center=Vector((R*math.cos(theta),yy,R*math.sin(theta)+2.95))
  normal=Vector((math.cos(theta)+k*math.sin(theta),0,math.sin(theta)-k*math.cos(theta))).normalized()
  wave=.039*math.sin(t*8+ang*1.4)+.020*math.cos(ang*10)
  rad=R*(.415+.035*u+wave);flare=1+.23*max(0,(u-.91)/.09)**1.8;rad*=flare
  # Organic cracked mouth outline, different colors inner nacre / aged exterior.
  lip=1+(.055*math.sin(ang*5+.5)+.035*math.sin(ang*9))*max(0,(u-.92)/.08)
  if side:rad*=.79
  return center+normal*(rad*math.cos(ang)*lip)+Vector((0,rad*math.sin(ang)*.92*lip,0))
 for side in (0,1):
  for i in range(nr+1):
   for j in range(ns):vs.append(tuple(pos(i/nr,TAU*j/ns,side)))
 b=(nr+1)*ns
 for side in (0,1):
  o=side*b
  for i in range(nr):
   u=i/nr;band=math.sin(u*end*7.8+.15)
   for j in range(ns):
    a=TAU*j/ns;f=(o+i*ns+j,o+i*ns+(j+1)%ns,o+(i+1)*ns+(j+1)%ns,o+(i+1)*ns+j);faces.append(f if side==0 else tuple(reversed(f)))
    if side:m.append('Nacre' if u>.72 else 'ShellShade')
    else:m.append('CreamRib'if band>.62 else 'ShellOchre'if band<-.63 else 'PaleShell'if math.cos(a)<.7 else 'ShellIvory')
 for i in (0,nr):
  for j in range(ns):
   a=i*ns+j;c=i*ns+(j+1)%ns;faces.append((a,c,c+b,a+b));m.append('MauveRim'if i else'ShellTan')
 return vs,faces,m
def turret_shell(nr,ns):
 vs=[];f=[];m=[];b=(nr+1)*ns
 for side in (0,1):
  for i in range(nr+1):
   t=i/nr;z=.42+1.42*(1-t);x=-2.0+4.15*t
   for j in range(ns):
    a=TAU*j/ns;ridge=.82+.19*math.cos(TAU*(5.3*t-.16*j/ns));r=max(.058,1.27*(1-t)**.88*ridge)
    if side:r*=.78
    # Flared, weathered large opening with uneven side lip; tip finite closed.
    r*=1+.10*math.cos(3*a+.4)*max(0,(.1-t)/.1)
    vs.append((x,r*math.cos(a)*.84-.18,z+r*math.sin(a)))
 for side in (0,1):
  o=side*b
  for i in range(nr):
   t=i/nr
   for j in range(ns):
    q=(o+i*ns+j,o+(i+1)*ns+j,o+(i+1)*ns+(j+1)%ns,o+i*ns+(j+1)%ns);f.append(q if side==0 else tuple(reversed(q)))
    m.append('Nacre'if side else 'ShellIvory'if math.sin(TAU*t*5.3+.6)>.6 else 'ShellOchre'if math.cos(TAU*t*5.3)<-.4 else 'PaleShell')
 for i in (0,nr):
  for j in range(ns):
   a=i*ns+j;c=i*ns+(j+1)%ns;f.append((a,c,c+b,a+b));m.append('ShellViolet'if i==0 else 'ShellTan')
 return vs,f,m
def lowrock(rng,x,y,lx,ly,h,n):
 v=[(x,y,-.04)];f=[];m=[]
 for level in (0,1):
  for j in range(n):
   a=(j+.14*math.sin(j*3.7))*TAU/n;s=(1+rng.uniform(-.17,.12))*(1 if level==0 else .52+rng.uniform(-.09,.10));v.append((x+lx*s*math.cos(a),y+ly*s*math.sin(a),-.01 if level==0 else h*(.67+rng.random()*.25)))
 v.append((x+lx*.13,y+ly*.09,h));top=len(v)-1
 for j in range(n):
  k=(j+1)%n;f.extend([(0,1+k,1+j),(1+j,1+k,1+n+k,1+n+j),(1+n+j,1+n+k,top)]);m.extend(['Substrate','Sandstone'if j%3==0 else'Substrate','Sandstone'if j%2 else'Substrate'])
 return v,f,m
def fragment(rng,x,y,z,width,H,angle,nr,na):
 q=fan_shell(width,H,.22*width,nr,na,1);T=tr(x,y,z,angle,rx=rng.uniform(-14,18),ry=rng.uniform(-30,30))
 return q,T
def cluster_growing(rng,cx,cy,cz,H,w,ns):
 # Small calcareous encrusting shapes, not repeated generic foliage. These
 # vary height/lean and attach to selected substrate clusters.
 v=[];f=[];m=[];n=ns;tilt=rng.uniform(-.25,.25)
 for i in range(3):
  t=i/2;rr=w*(.74+.26*t)
  for j in range(n):
   a=TAU*j/n;v.append((cx+rr*math.cos(a)+tilt*t,cy+rr*math.sin(a),cz+t*H+.07*math.sin(a*3)*t))
 # Top dark shallow depression with distinct rim, watertight closed volume.
 for j in range(n):
  a=TAU*j/n;v.append((cx+w*.60*math.cos(a)+tilt,cy+w*.60*math.sin(a),cz+H*.72))
 lo=len(v);v.append((cx,cy,cz));inner=len(v);v.append((cx+tilt,cy,cz+H*.64))
 for j in range(n):
  k=(j+1)%n;f.extend([(lo,k,j),(j,k,n+k,n+j),(n+j,n+k,2*n+k,2*n+j),(2*n+j,2*n+k,3*n+k,3*n+j),(3*n+j,3*n+k,inner)]);m.extend(['AlgaeTeal','CorallineRose','CorallineRose','MauveRim','ShellShade'])
 return v,f,m
def build(far):
 bpy.ops.wm.read_factory_settings(use_empty=True);S=bpy.context.scene;S.render.fps=30;materials=matset();rng=random.Random(17743);objects=[]
 def obj(name,parts):
  a=Mesh()
  for (vv,ff,mm),t in parts:a.add(vv,ff,mm,t)
  New=a.obj(name+('_LOD1'if far else''),materials);objects.append(New);return New
 # Three intentionally DIFFERENT shell silhouettes. Placement in one source
 # row, no repeated model variants pretending to be extra discoveries.
 obj('Ancient_Scallop_Fan_Half',[(fan_shell(6.5,6.65,2.15,7 if far else 14,17 if far else 35),tr(-6.45,.25,-.20,rz=-8,rx=-9,ry=8))])
 sp=spiral_shell(39 if far else 82,9 if far else 16);dense=spiral_shell(160,48)[0];t0=tr(.48,.15,0,rz=-11,rx=11,ry=-4);spiralGround=.035-min((t0@Vector(v)).z for v in dense);obj('Fossil_Coiled_Gastropod_OpenMouth',[(sp,tr(.48,.15,spiralGround,rz=-11,rx=11,ry=-4))])
 obj('Broken_Turret_Shell_Whorled',[(turret_shell(22 if far else 46,9 if far else 15),tr(7.18,-.65,-.04,rz=16,rx=-9,ry=-8))])
 # Deliberately asymmetric overlapping substrate humps, not a podium.
 substrate=[]
 for cx,cy,lx,ly,h in [(-8.5,.85,1.42,1.72,.42),(-6.52,-.48,2.36,1.72,.45),(-3.9,1.06,1.83,1.15,.44),(-1.24,-.54,1.72,1.30,.29),(.52,.16,2.23,1.45,.50),(1.52,1.04,1.93,1.27,.34),(3.75,-.59,1.65,1.52,.37),(6.27,.66,1.98,1.19,.39),(8.78,1.13,1.30,1.15,.34)]:
  substrate.append((lowrock(rng,cx,cy,lx,ly,h,5 if far else 8),None))
 obj('Irregular_Ancient_Shell_Derived_Bed',substrate)
 rubble=[]
 for cx,cy,w,h,rz in [(-9.5,-1.84,1.55,.76,-31),(-7.8,-2.34,1.39,.82,19),(-5.16,-2.53,1.34,.72,35),(-2.95,-1.74,2.14,1.1,-24),(-.95,1.9,1.45,.85,64),(2.7,-2.35,1.8,1.12,34),(4.65,1.9,1.66,1.17,-25),(7.3,-2.02,1.73,1.06,33),(9.2,-1.22,1.52,.68,-41)]:
  shell,t=fragment(rng,cx,cy,.04,w,h,rz,3 if far else 5,7 if far else 12);rubble.append((shell,t))
 obj('Distinct_Fractured_Shell_Shards',rubble)
 growth=[]
 for x,y,z,h,w in [(-7.9,.88,.22,.5,.25),(-4.31,1.12,.31,.48,.23),(-3.94,.88,.36,.68,.31),(-3.55,.83,.30,.36,.17),(1.69,1.68,.14,.58,.26),(1.98,1.81,.14,.32,.17),(6.07,1.03,.21,.45,.27),(6.39,1.11,.27,.67,.30),(9.05,.88,.22,.37,.21)]:
  growth.append((cluster_growing(rng,x,y,z,h,w,5 if far else 8),None))
 obj('Warm_Coralline_Encrustation',growth)
 # Actual tiny mineral chips and dark calcareous patches add depth in
 # selected irregular streaks, not tile-scatter everywhere.
 pebbles=[]
 for x,y in [(-9.7,.44),(-8.2,2.3),(-6.1,-1.8),(-4.4,-2.55),(-2.3,1.6),(.3,-1.78),(2.9,.35),(4.9,-2.38),(6.8,1.76),(9.5,1.84)]:
  q=lowrock(rng,x,y,rng.uniform(.24,.45),rng.uniform(.20,.40),rng.uniform(.12,.34),5 if far else 7);pebbles.append(((q[0],q[1],['AlgaeTeal'if i%3 else'AlgaeMoss'for i in range(len(q[1]))]),None))
 obj('Dark_Organic_Algal_Accents',pebbles)
 # Compute actual full raw geometry dimensions. Shift only common anchored
 # y-ground datum if minor negative substrate bevel; no illegal scaling.
 vv=[o.matrix_world@v.co for o in objects for v in o.data.vertices];lo=[min(v[i]for v in vv)for i in range(3)];hi=[max(v[i]for v in vv)for i in range(3)];print('ACTUAL SHELL RAW BOUNDS',far,lo,hi,flush=True)
 assert lo[0]>=-10.795 and hi[0]<=10.795 and lo[1]>=-3.595 and hi[1]<=3.595 and lo[2]>=-.28 and hi[2]<=7.495,(lo,hi)
 rows=[]
 for o in objects:
  o.data.calc_loop_triangles();bm=bmesh.new();bm.from_mesh(o.data);bad=sum(not x.is_manifold for x in bm.edges);bm.free();count=len(o.data.loop_triangles);assert 0<count<20000 and bad==0,(o.name,count,bad);rows.append({'Name':o.name,'Triangles':count,'ActualVertices':len(o.data.vertices),'NonManifoldEdges':bad})
 k=KEY+('_LOD1'if far else'');S['NoNativeAuthority']=True;S['TrueFamily']=KEY;S['GroundOriginStuds']=0.;S['SourceSiteReserve']='21.6 x 7.2 x 7.5 oriented prospective Saltglass, exact actual source proof separate'
 bpy.context.preferences.filepaths.save_version=0;bpy.ops.wm.save_as_mainfile(filepath=str(OUT/(k+'.blend')))
 bpy.ops.export_scene.gltf(filepath=str(OUT/(k+'.glb')),export_format='GLB',export_yup=True,export_texcoords=True,export_normals=True,export_materials='EXPORT',export_apply=True)
 raw=OUT/(k+'.glb');proof={'Key':k,'NearOrLOD':'LOD1'if far else'Near','ActualSourceBlenderBounds':[lo,hi],'ActualRobloxBounds':[[lo[0],lo[2],-hi[1]],[hi[0],hi[2],-lo[1]]],'ActualHorizontalVertexRadius':max(math.hypot(v.x,v.y)for v in vv),'ActualWorldLocalEnvelopeLWH':[hi[0]-lo[0],hi[1]-lo[1],hi[2]-lo[2]],'ActualSourceMeshRows':rows,'ActualTriangles':sum(q['Triangles']for q in rows),'LargestActualMeshTriangles':max(q['Triangles']for q in rows),'RawGLBPath':str(raw.relative_to(P)),'RawGLBSHA256':sha(raw),'EditableBlendPath':str((OUT/(k+'.blend')).relative_to(P)),'NoNativeAuthority':True,'NoExternalTextureMaps':True,'DistinctActualShellForms':['Ribbed eroded fan shell','Coiled gastropod hollow aperture','Broken tapered turret shell plus authentic shell shards'],'NativeVerified':False}
 (PROOF/(k+'_AuthorGeometry.json')).write_text(json.dumps(proof,indent=2));print('ACTUAL SHELL ART',k,proof['ActualTriangles'],proof['LargestActualMeshTriangles'],proof['RawGLBSHA256'],flush=True)
def render():
 bpy.ops.wm.open_mainfile(filepath=str(OUT/(KEY+'.blend')));S=bpy.context.scene
 model=[o for o in S.objects if o.type=='MESH'];v=[o.matrix_world@x.co for o in model for x in o.data.vertices]
 bpy.ops.mesh.primitive_plane_add(size=200,location=(0,0,-.18));ground=bpy.context.object;g=material('Studio substrate',(.16,.28,.28));ground.data.materials.append(g)
 S.world=bpy.data.worlds.new('Soft underwater model studio');S.world.use_nodes=True;bg=S.world.node_tree.nodes.get('Background');bg.inputs['Color'].default_value=(.13,.29,.39,1);bg.inputs['Strength'].default_value=.42
 def light(name,a,b,e,color,sz):
  d=bpy.data.lights.new(name,'AREA');d.energy=e;d.color=color;d.shape='DISK';d.size=sz;o=bpy.data.objects.new(name,d);S.collection.objects.link(o);o.location=a;o.rotation_euler=(Vector(b)-o.location).to_track_quat('-Z','Y').to_euler()
 light('Warm pearl key',(-7,-13,18),(0,0,2),4400,(1,.87,.69),12);light('Cyan jade rim',(5,7,14),(0,0,2.5),3800,(.43,.87,1),10);light('Soft cool fill',(13,-4,9),(1,0,2),2200,(.74,.93,1),10)
 d=bpy.data.cameras.new('True model hero');cam=bpy.data.objects.new('True model hero',d);S.collection.objects.link(cam);cam.location=(12,-34,15);rot=(Vector((0,0,2.9))-cam.location).to_track_quat('-Z','Y');cam.rotation_euler=rot.to_euler();right=rot@Vector((1,0,0));up=rot@Vector((0,1,0));xs=[(p-cam.location).dot(right)for p in v];ys=[(p-cam.location).dot(up)for p in v];cam.location+=right*(min(xs)+max(xs))*.5+up*(min(ys)+max(ys))*.5;d.type='ORTHO';d.ortho_scale=max(max(xs)-min(xs),(max(ys)-min(ys))*1.48)*1.12;S.camera=cam
 S.render.engine='CYCLES';S.cycles.samples=26;S.cycles.adaptive_threshold=.045;S.cycles.use_denoising=False;S.cycles.max_bounces=4;S.view_settings.view_transform='AgX';S.view_settings.look='AgX - Medium High Contrast';S.view_settings.exposure=.15;S.render.resolution_x=1000;S.render.resolution_y=675;S.render.resolution_percentage=100;S.render.image_settings.file_format='PNG';S.render.filepath=str(IMG/(KEY+'_Actual.png'));bpy.ops.render.render(write_still=True);print('ACTUAL SHELL WINDROW HERO',S.render.filepath,sha(Path(S.render.filepath)),flush=True)
args=sys.argv[sys.argv.index('--')+1:] if '--'in sys.argv else []
if '--build' in args:build(False);build(True)
if '--render' in args:render()
