"""Original clean low-poly shared island art. Blender coordinates XY ground, +Z up.
Canonical physical island core comes from WorldConfig, not from visual art.
All visual props authored on floor at local Z0, no collision/authority.
"""
import bpy, math, json, random, sys, pathlib, hashlib, struct
from mathutils import Vector
ROOT=pathlib.Path(__file__).resolve().parent.parent
MOD=ROOT/'models'; PRE=ROOT/'previews'
MAT={}
LOW_DETAIL=False
colors={
 'Grass':'#82BA63','GrassDark':'#5B964F','GrassLight':'#A4CF76','Sand':'#E3CA95','SandDark':'#BDA778',
 'Cliff':'#4C6670','CliffLight':'#708789','Stone':'#B7B5A2','Pave':'#E7DEBF','PaveAlt':'#D7CFB2',
 'Wood':'#AE7845','WoodLight':'#CEA16A','WoodDark':'#785131','Navy':'#183A58','OceanBlue':'#3673B8',
 'Cream':'#F1E8C7','PalmGreen':'#6CB04C','PalmGreen2':'#45965B','Moss':'#457E47','Flower':'#ED8A72','Flower2':'#F6C15A',
 'Light':'#FFD98D','Black':'#253640','Glass':'#F5D49C','Coconut':'#806044'
}
def rgb(h):
 return tuple(v/12.92 if v<=.04045 else ((v+.055)/1.055)**2.4 for v in [int(h[i:i+2],16)/255 for i in (1,3,5)])
def reset():
 bpy.ops.object.select_all(action='SELECT');bpy.ops.object.delete(use_global=False)
 for k,v in colors.items():
  m=bpy.data.materials.get('TT_Surface_'+k) or bpy.data.materials.new('TT_Surface_'+k);m.use_nodes=True
  n=m.node_tree.nodes['Principled BSDF'];c=(*rgb(v),1);n.inputs['Base Color'].default_value=c;n.inputs['Roughness'].default_value=.8;n.inputs['Metallic'].default_value=0;m.diffuse_color=c
  if k=='Light':n.inputs['Emission Color'].default_value=c;n.inputs['Emission Strength'].default_value=.7
  MAT[k]=m
def finish(o,name,mat,bev=0,smooth=False,group=None):
 o.name=name;o.data.materials.append(MAT[mat]);o['TT_MaterialGroup']=group or mat
 if bev and not LOW_DETAIL:
  bpy.context.view_layer.objects.active=o
  mod=o.modifiers.new('Clean chamfer','BEVEL');mod.width=bev;mod.segments=1;mod.limit_method='ANGLE'
  bpy.ops.object.modifier_apply(modifier=mod.name)
 if smooth:
  for x in o.data.polygons:x.use_smooth=True
 return o
def box(name,loc,dim,mat,bev=.02,rot=None):
 bpy.ops.mesh.primitive_cube_add(size=1,location=loc);o=bpy.context.object;o.dimensions=dim
 bpy.ops.object.transform_apply(location=False,rotation=False,scale=True)
 if rot:o.rotation_euler=rot
 return finish(o,name,mat,min(bev,min(dim)*.2))
def mesh(name,verts,faces,mat,group=None):
 m=bpy.data.meshes.new(name);m.from_pydata(verts,[],faces);m.update();o=bpy.data.objects.new(name,m);bpy.context.collection.objects.link(o)
 return finish(o,name,mat,group=group)
def cyl(name,loc,rad,dep,mat,segments=12,radius2=None):
 if radius2 is None:bpy.ops.mesh.primitive_cylinder_add(vertices=segments,radius=rad,depth=dep,location=loc)
 else:bpy.ops.mesh.primitive_cone_add(vertices=segments,radius1=rad,radius2=radius2,depth=dep,location=loc)
 return finish(bpy.context.object,name,mat)
def rod(name,a,b,r1,r2,mat,N=10):
 a,b=Vector(a),Vector(b);d=b-a;o=cyl(name,(a+b)/2,r1,d.length,mat,N,r2);o.rotation_euler=d.to_track_quat('Z','Y').to_euler();return o
def ico(name,loc,scale,mat,sub=1):
 bpy.ops.mesh.primitive_ico_sphere_add(subdivisions=sub,radius=1,location=loc);o=bpy.context.object;o.scale=scale
 bpy.ops.object.transform_apply(location=False,rotation=False,scale=True);return finish(o,name,mat)
def canonical_poly():
 # source WorldConfig.ShorePolygon, transformed Roblox X,Z -> Blender X,-Y
 out=[]
 for i in range(64):
  a=i*math.tau/64
  signed=lambda x:math.copysign(abs(x)**.48,x)
  jitter=1+.012*math.sin(a*7)+.008*math.cos(a*11);dz=.03*math.sin(a*9)
  factor=.92+.07*max(0,min(1,(-3+4.5-dz)/2.9))
  out.append((136*signed(math.cos(a))*factor*jitter,110*signed(math.sin(a))*factor*jitter))
 return out
def ray_hit(poly,a):
 u=(math.cos(a),math.sin(a));hits=[]
 for i,p in enumerate(poly):
  q=poly[(i+1)%len(poly)];d=(q[0]-p[0],q[1]-p[1])
  det=u[0]*d[1]-u[1]*d[0]
  if abs(det)<1e-12:continue
  t=(p[0]*d[1]-p[1]*d[0])/det;s=(p[0]*u[1]-p[1]*u[0])/det
  if t>=0 and -.0001<=s<=1.0001:hits.append(t)
 return max(hits,default=0)
def island(low=False):
 coast=canonical_poly();core=[(-125,-101),(125,-101),(125,101),(-125,101)]
 angles=sorted(set([i*math.tau/128 for i in range(128)]+[math.atan2(y,x)%math.tau for x,y in coast+core]))
 N=len(angles);outline=[]
 for a in angles:
  rad=max(ray_hit(coast,a),ray_hit(core,a))
  assert rad>0
  outline.append((rad*math.cos(a),rad*math.sin(a)))
 # A closed layered landform; visual top covers actual native core (small epsilon margin).
 vs=[]
 for scale,z in ((.935,-4.2),(.965,-2.2),(.995,-.65),(1,-.22),(1,0)):
  vs.extend([(x*scale,y*scale,z) for x,y in outline])
 fs=[];materials=[]
 for j,mat in enumerate(('Cliff','CliffLight','SandDark','Sand')):
  for i in range(N):fs.append((j*N+i,j*N+(i+1)%N,(j+1)*N+(i+1)%N,(j+1)*N+i));materials.append(mat)
 # Use connected pale beach and green plateau from the same mesh, no seam cracks.
 inner=[(x*.94,y*.94,0) for x,y in outline];vs.extend(inner);center=len(vs);vs.append((0,0,0));bottom=len(vs);vs.append((0,0,-4.2))
 for i in range(N):
  fs.append((4*N+i,4*N+(i+1)%N,5*N+(i+1)%N,5*N+i));materials.append('Sand')
  fs.append((5*N+i,5*N+(i+1)%N,center));materials.append('Grass')
  fs.append((bottom,(i+1)%N,i));materials.append('Cliff')
 o=mesh('Stormglass_Sculpted_Shore',vs,fs,'Cliff','IslandLand')
 labels=list(dict.fromkeys(materials))
 o.data.materials.clear()
 for label in labels:o.data.materials.append(MAT[label])
 for p,key in zip(o.data.polygons,materials):p.material_index=labels.index(key)
 # Wide central walk, warm pale stone, restrained ocean-blue border markers.
 box('MainPromenade',(0,0,.055),(244,26.3,.11),'Pave',.035)
 for row in (-1,1):
  box('BorderStoneRibbon',(0,row*12.45,.13),(243,1.1,.12),'Stone',.035)
  for x in (-110,-78,-39,0,39,78,110):
   box('EdgeInlay',(x,row*11.48,.128),(4,.36,.045),'OceanBlue',.012)
  for x in (-78,0,78):
   box('PlotApron',(x,row*16.1,.055),(13.4,5.6,.12),'PaveAlt',.04)
 # Large stone pavers: subtle varied shades, clean space; avoid central stripe clutter.
 for i in range(-10,11):
  x=i*11.5
  for row in (-1,1):
   box('PavingJoint',(x,row*6.3,.117),(.09,11.4,.025),'PaveAlt',.003)
 # Clear circulation: planters only in already authored inter-plot areas.
 for x in (-117,-39,39,117):
  for row in (-1,1):
   y=row*26
   box('PlanterStoneFoot',(x,y,.18),(3.1,6.5,.36),'Stone',.10)
   box('PlanterSoil',(x,y,.38),(2.85,6.25,.16),'WoodDark',.05)
   for dy in (-1.8,1.8):ico('PlanterGreenery',(x,y+dy,.72),(1.0,1.1,.70),'Moss',1 if low else 2)
 # Feature boulders near shore, not in core plot or walkway; retain safe extent.
 rng=random.Random(177)
 for i in range(16):
  a=i*math.tau/16;rad=max(ray_hit(coast,a),ray_hit(core,a));x,y=(rad-2.8)*math.cos(a),(rad-2.8)*math.sin(a)
  if abs(x)<119 and abs(y)<98:continue
  ico('CoastalRock',(x,y,.08),(rng.uniform(.8,1.65),rng.uniform(.8,1.5),rng.uniform(.35,.68)),'CliffLight',1)
 # East path visual continuation alignment, actual launch approach remains separate.
 for x in (108,114):box('HarborInlay',(x,0,.143),(2.3,1.35,.04),'OceanBlue',.02)
def palm(low=False):
 # One continuous tapered leaning trunk, alternating narrow growth bands built
 # into the actual surface (not floating rings). Rounded low-poly hex/deca facets.
 N=8 if low else 12;levels=16 if low else 24
 verts=[];faces=[];mats=[]
 for k in range(levels+1):
  t=k/levels;z=8.72*t;cx=1.15*t**1.6;cy=.17*t
  r=.51-.23*t + (.025 if k%3==1 else 0)
  for i in range(N):
   a=i*math.tau/N;verts.append((cx+r*math.cos(a),cy+r*math.sin(a),z))
 for k in range(levels):
  for i in range(N):
   faces.append((k*N+i,k*N+(i+1)%N,(k+1)*N+(i+1)%N,(k+1)*N+i));mats.append('WoodLight' if k%3==1 else 'Wood')
 faces.append(tuple(range(N))[::-1]);mats.append('Wood')
 faces.append(tuple(levels*N+i for i in range(N)));mats.append('Wood')
 o=mesh('ContinuousPalmTrunk',verts,faces,'Wood');o.data.materials.append(MAT['WoodLight'])
 for f,m in zip(o.data.polygons,mats):f.material_index=int(m=='WoodLight')
 x,y,z=1.15,.17,8.72
 # Each frond has a curved crown, wide lobed leaf shape and actual ridge,
 # with sculpted downturned strips. Start away from stem to eliminate overlaps.
 for i in range(9):
  a=i*math.tau/9+.12;dx,dy=math.cos(a),math.sin(a);tx,ty=-dy,dx
  length=4.0+(i%3)*.23
  start=.27;steps=6 if low else 10
  vv=[];ff=[]
  for k in range(steps+1):
   t=k/steps;d=start+t*length
   height=z+.16*math.sin(i*1.5)+.73*math.sin(math.pi*t)-1.36*t**1.8
   width=(.07+.80*math.sin(math.pi*t)**.8)*(0.72 if k%2 and k not in(0,steps) else 1)
   if k==steps:width=.035
   mid=(x+dx*d,y+dy*d,height)
   for w,h in ((-width,-.11),(0,.13),(width,-.11)):
    vv.append((mid[0]+tx*w,mid[1]+ty*w,height+h))
  n=len(vv);vv += [(a,b,c-.075) for a,b,c in vv]
  for k in range(steps):
   for lane in (0,1):
    a=3*k+lane;b=a+1;c=a+4;d=a+3
    ff.extend([(a,b,c,d),(n+d,n+c,n+b,n+a)])
   for lane in (0,2):
    a=3*k+lane;b=a+3;ff.append((a,b,n+b,n+a))
  for k in (0,steps):
   a=3*k
   for lane in (0,1):ff.append((a+lane,a+lane+1,n+a+lane+1,n+a+lane))
  mesh('CurvedPalmFrond',vv,ff,'PalmGreen' if i%2 else 'PalmGreen2')
 # three visible coconuts under crown; structural continuity via tight clumped base.
 ico('CrownLeafBase',(x,y,z-.10),(.52,.49,.35),'Moss',1)
 for i in range(3):
  a=i*math.tau/3;ico('Coconut',(x+math.cos(a)*.44,y+math.sin(a)*.44,z-.36),(.27,.27,.34),'Coconut',1)
def shrub(low=False):
 rng=random.Random(183)
 for i in range(7):
  a=i*math.tau/7;ico('BroadLeafMass',(math.cos(a)*.64,math.sin(a)*.64,.65+.10*rng.random()),(.95,.83,.68),'Grass' if i%2 else 'GrassDark',1 if low else 2)
 ico('Crown',(0,0,1.12),(1.07,.95,.8),'GrassLight',1 if low else 2)
 for i in range(5):
  a=i*math.tau/5+.2;xx,yy=math.cos(a)*1.40,math.sin(a)*1.40
  rod('FlowerStem',(xx*.72,yy*.72,.89),(xx,yy,1.24),.06,.045,'Moss',6 if low else 8)
  ico('FlowerCenter',(xx,yy,1.24),(.12,.12,.11),'Flower2',1)
  for j in range(4):
   b=j*math.pi/2;ico('Petal',(xx+.14*math.cos(b),yy+.14*math.sin(b),1.25),(.115,.115,.09),'Flower',1)
def bench(low=False):
 # Real wooden slats and sturdy timber braces; blue trim subtle.
 for y in (-.61,-.31,0,.31,.61):box('SeatPlank',(0,y,.82),(5.1,.27,.18),'WoodLight',.028)
 for z in (1.24,1.57,1.9):box('BackSlat',(0,-.72,z),(5.1,.18,.26),'WoodLight',.033)
 for x in (-1.78,1.78):
  for y in (-.53,.53):box('Leg',(x,y,.39),(.34,.36,.78),'WoodDark',.035)
  box('CrossBrace',(x,0,.35),(.27,1.30,.18),'Wood',.025)
  box('BackUpright',(x,-.65,1.39),(.31,.26,1.48),'WoodDark',.045)
  box('ArmSupport',(x,.48,1.11),(.21,.23,.50),'WoodDark',.025)
  box('ArmRest',(x,0,1.40),(.31,1.39,.15),'Wood',.028)
 for x in (-1.78,1.78):box('FootCap',(x,0,.07),(.45,1.25,.13),'Navy',.024)
def lamp(low=False):
 # Friendly seaside wooden post and lantern with real framed glowing panes.
 box('StonePlinth',(0,0,.13),(1.12,1.07,.26),'Stone',.08)
 box('WoodMast',(0,0,2.36),(.32,.32,4.45),'Wood',.05)
 box('BaseCuff',(0,0,.52),(.44,.44,.51),'WoodDark',.04)
 box('MastCap',(0,0,4.68),(.48,.48,.20),'WoodLight',.04)
 rod('CurvedSupport',(0,0,3.94),(0,.85,4.77),.12,.12,'WoodDark',8)
 box('Arm',(0,.48,4.91),(.28,1.17,.20),'Wood',.04)
 rod('LanternHook',(0,.99,4.84),(0,.99,4.71),.055,.055,'Navy',8)
 box('LanternBottom',(0,.99,3.94),(.74,.74,.13),'Navy',.035)
 for dx in (-.30,.30):
  for dy in (-.30,.30):box('LanternFrame',(dx,.99+dy,4.30),(.085,.085,.68),'WoodDark',.015)
 box('LanternGlow',(0,.99,4.30),(.54,.54,.59),'Light',.045)
 box('LanternCrown',(0,.99,4.69),(.80,.80,.14),'OceanBlue',.045)
 # low-poly pitched pyramid roof, add small cap.
 cyl('LanternPitchedRoof',(0,.99,4.92),.57,.39,'Wood',4,.09)
 box('LanternTopCap',(0,.99,5.13),(.18,.18,.16),'WoodDark',.025)
def group():
 # Preserve per-material faces; batch same material only. Geometry remains
 # immutable, no duplicate surfaces and strict Roblox mesh cap.
 groups={}
 for o in list(bpy.context.scene.objects):
  if o.type=='MESH':groups.setdefault(o.get('TT_MaterialGroup','part'),[]).append(o)
 for key,objects in groups.items():
  chunks=[];curr=[];n=0
  for o in objects:
   o.data.calc_loop_triangles();count=len(o.data.loop_triangles)
   if curr and n+count>14000:chunks.append(curr);curr=[];n=0
   curr.append(o);n+=count
  if curr:chunks.append(curr)
  for i,c in enumerate(chunks):
   bpy.ops.object.select_all(action='DESELECT')
   for o in c:o.select_set(True)
   bpy.context.view_layer.objects.active=c[0]
   if len(c)>1:bpy.ops.object.join()
   o=bpy.context.object;o.name=key+'_'+str(i);o.data.name=o.name+'_Mesh'
   bpy.ops.object.transform_apply(location=False,rotation=True,scale=True)
   bpy.context.scene.cursor.location=(0,0,0);bpy.ops.object.origin_set(type='ORIGIN_CURSOR')
def shape_stats():
 objects=[o for o in bpy.context.scene.objects if o.type=='MESH'];allvs=[o.matrix_world@v.co for o in objects for v in o.data.vertices];counts=[]
 for o in objects:o.data.calc_loop_triangles();counts.append(len(o.data.loop_triangles))
 assert counts and max(counts)<20000
 return {'Meshes':len(objects),'Triangles':sum(counts),'MaxIndividualMeshTriangles':max(counts),'BoundsBlender':[[min(v[i] for v in allvs) for i in range(3)],[max(v[i] for v in allvs) for i in range(3)]]}
def export(name,fn,low=False):
 global LOW_DETAIL
 LOW_DETAIL=low
 reset();fn(low);group();bpy.context.view_layer.update();stats=shape_stats()
 bpy.ops.wm.save_as_mainfile(filepath=str(MOD/(name+'.blend')),compress=True)
 bpy.ops.export_scene.gltf(filepath=str(MOD/(name+'.glb')),export_format='GLB',export_apply=True,export_extras=True,export_yup=True,export_materials='EXPORT',export_animations=False)
 data=(MOD/(name+'.glb')).read_bytes();stats.update(File=name+'.glb',SHA256=hashlib.sha256(data).hexdigest(),Bytes=len(data),NativeVerified=False)
 print('MODEL',name,stats,flush=True);return stats
def render(name):
 reset()
 bpy.ops.import_scene.gltf(filepath=str(MOD/(name+'.glb')))
 stats=shape_stats(); s=bpy.context.scene
 if name=='StormglassIslandBase':
  target=Vector((0,0,0));scale=355;camera=(205,-260,225)
  box('STAGE_WATER',(0,0,-3.3),(440,380,.1),'OceanBlue',0)
  res=(1160,870)
 else:
  bb=stats['BoundsBlender'];target=Vector(tuple((x+y)/2 for x,y in zip(*bb)))
  d=max(b-a for a,b in zip(*bb));scale=d*1.58;camera=target+Vector((1.5,2.1 if name=='IslandBench_A' else -2.1,1.15))*d
  box('STAGE',(0,0,-.15),(d*5,d*5,.20),'Pave',.02)
  res=(900,740)
 bpy.ops.object.camera_add(location=camera);cam=bpy.context.object;cam.rotation_euler=(target-cam.location).to_track_quat('-Z','Y').to_euler();cam.data.type='ORTHO';cam.data.ortho_scale=scale;s.camera=cam
 s.render.engine='CYCLES';s.cycles.samples=40;s.cycles.use_denoising=False;s.cycles.max_bounces=4
 s.render.resolution_x,s.render.resolution_y=res;s.render.resolution_percentage=100;s.world.use_nodes=True;s.world.node_tree.nodes['Background'].inputs[0].default_value=(.35,.46,.56,1);s.world.node_tree.nodes['Background'].inputs[1].default_value=.7
 bpy.ops.object.light_add(type='SUN',location=(0,0,20));o=bpy.context.object;o.data.energy=2;o.rotation_euler=(.45,-.45,-.6);o.data.angle=.15
 s.view_settings.view_transform='AgX';s.render.image_settings.file_format='PNG';s.render.filepath=str(PRE/(name+'_Actual.png'))
 bpy.ops.render.render(write_still=True)
MODELS={'StormglassIslandBase':island,'IslandPalm_A':palm,'IslandShrub_A':shrub,'IslandBench_A':bench,'IslandLamp_A':lamp}
args=sys.argv[sys.argv.index('--')+1:] if '--' in sys.argv else ['models']
if args[0]=='models':
 manifest={}
 for name,fn in MODELS.items():
  manifest[name]=export(name,fn)
  if name!='StormglassIslandBase':manifest[name+'_LOD1']=export(name+'_LOD1',fn,True)
 (ROOT/'ISLAND_ART_MANIFEST.json').write_text(json.dumps({'CanonicalCommit':'0caf7b5','Scope':'Shared island common infrastructure only, no aquarium plot art; native import pending','Assets':manifest},indent=2)+'\n')
elif args[0]=='revise':
 manifest=json.loads((ROOT/'ISLAND_ART_MANIFEST.json').read_text())
 for name in args[1:]:
  manifest['Assets'][name]=export(name,MODELS[name])
  if name!='StormglassIslandBase':manifest['Assets'][name+'_LOD1']=export(name+'_LOD1',MODELS[name],True)
 (ROOT/'ISLAND_ART_MANIFEST.json').write_text(json.dumps(manifest,indent=2)+'\n')
elif args[0]=='render':
 for name in (args[1:] or list(MODELS)):render(name)
