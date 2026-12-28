"""Original low-poly aquarium decoration families for exact existing sockets.
Builds editables + true GLB near/LOD, all visuals local to floor origin.
No production registry, asset ID, economy, or native collision changes."""
import bpy,math,random,hashlib,json,sys
from mathutils import Vector
from pathlib import Path
ROOT=Path(__file__).resolve().parents[1]
TAU=2*math.pi
FAMILIES=["Decor_RiverPlant","Decor_ReefCoral","Decor_ViewingBench","Decor_GlowLamp"]
MATS={}
role_objects={}
def mat(name,c,rough=.56,metal=0.,emit=None):
 if name in MATS:return MATS[name]
 m=bpy.data.materials.new(name);m.use_nodes=True;m.diffuse_color=(*c,1);p=m.node_tree.nodes['Principled BSDF'];p.inputs['Base Color'].default_value=(*c,1);p.inputs['Roughness'].default_value=rough;p.inputs['Metallic'].default_value=metal
 if emit:p.inputs['Emission Color'].default_value=(*emit[0],1);p.inputs['Emission Strength'].default_value=emit[1]
 MATS[name]=m;return m
def mesh(name,verts,faces,m):
 me=bpy.data.meshes.new(name);me.from_pydata(verts,[],faces);me.update();o=bpy.data.objects.new(name,me);bpy.context.scene.collection.objects.link(o);o.data.materials.append(m);return o
def register(o,role):
 role_objects.setdefault(role,[]).append(o);return o
def lathe(name,profile,segments,m,role,phase=0):
 verts=[(r*math.cos(TAU*i/segments+phase),r*math.sin(TAU*i/segments+phase),z)for z,r in profile for i in range(segments)]
 f=[]
 for j in range(len(profile)-1):
  for i in range(segments):
   a=j*segments+i;b=j*segments+(i+1)%segments;f.append((a,b,b+segments,a+segments))
 f+=[tuple(range(segments-1,-1,-1)),tuple((len(profile)-1)*segments+i for i in range(segments))]
 return register(mesh(name,verts,f,m),role)
def tube(name,points,radii,seg,m,role):
 points=[Vector(p)for p in points];verts=[]
 for j,(p,r)in enumerate(zip(points,radii)):
  d=(points[min(j+1,len(points)-1)]-points[max(j-1,0)]).normalized();ref=Vector((0,0,1))
  if abs(d.dot(ref))>.9:ref=Vector((0,1,0))
  u=d.cross(ref).normalized();v=d.cross(u).normalized()
  verts.extend([p+r*(u*math.cos(TAU*k/seg)+v*math.sin(TAU*k/seg))for k in range(seg)])
 faces=[]
 for j in range(len(points)-1):
  for i in range(seg):
   a=j*seg+i;b=j*seg+(i+1)%seg;faces.append((a,b,b+seg,a+seg))
 faces.extend([tuple(range(seg-1,-1,-1)),tuple((len(points)-1)*seg+i for i in range(seg))])
 return register(mesh(name,[tuple(x)for x in verts],faces,m),role)
def box(name,loc,size,m,role,bevel=0,seg=1,rot=0):
 bpy.ops.mesh.primitive_cube_add(size=1,location=loc,rotation=(0,0,rot));o=bpy.context.object;o.name=name;o.dimensions=size;bpy.ops.object.transform_apply(location=False,rotation=False,scale=True)
 if bevel>0:
  b=o.modifiers.new('Actual soft crafted edges','BEVEL');b.width=bevel;b.segments=seg;bpy.ops.object.modifier_apply(modifier=b.name)
 o.data.materials.append(m);return register(o,role)
def ico(name,loc,scale,m,role,sub=1):
 bpy.ops.mesh.primitive_ico_sphere_add(subdivisions=sub,radius=1,location=loc);o=bpy.context.object;o.name=name;o.scale=scale;bpy.ops.object.transform_apply(location=False,rotation=False,scale=True);o.data.materials.append(m);return register(o,role)
def obj_transform(o,loc):
 o.location=loc
def leaf(name,start,end,wide,twist,lod,m,role):
 a,b=Vector(start),Vector(end);d=(b-a).normalized();normal=Vector((0,0,1));side=d.cross(normal)
 if side.length<.01:side=Vector((1,0,0))
 side.normalize();face=side.cross(d).normalized();n=5 if lod else 9
 # Closed wafer with a central folded ridge and softly curved blade. End
 # points actual common across LOD; wider middle, slightly tapering asymmetric.
 verts=[];faces=[]
 for i in range(n+1):
  u=i/n;center=a+(b-a)*u+face*(.15*math.sin(math.pi*u))
  w=wide*(.04+.96*math.sin(math.pi*u)**.78)
  s=side*math.cos(twist*u)+face*math.sin(twist*u)
  lift=face*(w*.23)
  t=.011 if lod else .012
  for sign in (1,-1):
   verts += [tuple(center-s*w+face*t*sign),tuple(center+lift+face*t*sign),tuple(center+s*w+face*t*sign)]
 for i in range(n):
  a0=i*6;b0=(i+1)*6
  faces += [(a0,a0+1,b0+1,b0),(a0+1,a0+2,b0+2,b0+1),(a0+3,b0+3,b0+4,a0+4),(a0+4,b0+4,b0+5,a0+5),(a0,b0,b0+3,a0+3),(a0+2,a0+5,b0+5,b0+2)]
 faces += [(0,3,4,1),(1,4,5,2),(n*6,n*6+1,n*6+4,n*6+3),(n*6+1,n*6+2,n*6+5,n*6+4)]
 return register(mesh(name,verts,faces,m),role)
def bezier(a,b,c,t):
 a,b,c=Vector(a),Vector(b),Vector(c);return tuple((1-t)**2*a+2*(1-t)*t*b+t*t*c)
def curved_path(a,b,c,n):
 return [bezier(a,b,c,i/n)for i in range(n+1)]
def branch(name,a,b,c,r,lod,m,role):
 pts=curved_path(a,b,c,4 if lod else 8);rads=[r*(1-.74*i/(len(pts)-1))for i in range(len(pts))];return tube(name,pts,rads,6 if lod else 9,m,role)
def material_palette():
 return {
  'oak':mat("Oak_Warm_OldHoney",(.29,.107,.040),.59),
  'oak2':mat("Oak_Handfinished_Amber",(.37,.156,.067),.55),
  'dark':mat("Oak_Endgrain_Deep",(.14,.054,.024),.6),
  'teal':mat("Muted_SeaTeal_Ceramic",(.062,.235,.232),.52),
  'teal2':mat("Deep_Seagreen_Patina",(.033,.128,.132),.52,.14),
  'brass':mat("Antique_Burnished_Brass",(.40,.240,.078),.44,.38),
  'ivory':mat("Warm_Porcelain_Stone",(.73,.59,.40),.65),
  'soil':mat("Riverbed_Soil",(.117,.068,.034),.88),
  'leaf1':mat("Leaf_Fern_Emerald",(.095,.34,.13),.65),
  'leaf2':mat("Leaf_Sunlit_Moss",(.25,.45,.10),.62),
  'leaf3':mat("Leaf_Deep_Jade",(.042,.238,.154),.64),
  'stem':mat("Stem_Olive",(.12,.26,.064),.70),
  'coral1':mat("Sculpture_BurntCoral",(.56,.10,.082),.56),
  'coral2':mat("Sculpture_PeachTerracotta",(.82,.29,.14),.64),
  'coral3':mat("Sculpture_PaleShell",(.85,.56,.31),.64),
  'stone':mat("Coastal_Sandstone",(.51,.425,.31),.78),
  'globe':mat("Frosted_Aqua_Light",(.22,.75,.70),.28,0,((.18,.8,.71),.58)),
  'globeEdge':mat("Pearl_SeaGlass",(.62,.91,.82),.27,0,((.38,.85,.65),.24)),
 }
def plant(lod,m):
 seg=12 if lod else 24
 lathe('Ceramic_Form',[(-.02,.46),(.07,.52),(.16,.55),(.28,.53),(.69,.65),(.79,.68),(.84,.65),(.84,.57),(.74,.57),(.17,.40),(.10,.40)],seg,m['teal'],'Pot')
 lathe('Foot_Ring',[(-.02,.45),(.05,.48),(.10,.48),(.11,.43)],seg,m['teal2'],'Foot')
 lathe('Rim',[ (.705,.645),(.74,.69),(.82,.69),(.855,.652),(.85,.574),(.80,.57)],seg,m['ivory'],'Rim')
 lathe('Soil',[ (.72,.50),(.77,.56),(.79,.53)],seg,m['soil'],'Soil')
 # Deliberate asymmetric actual stem fans: no repeated straight reed sticks.
 stems=[
 ((.03,.00,.77),(.18,-.08,1.52),(.31,-.09,2.36)),
 ((-.12,.08,.77),(-.19,.09,1.20),(-.53,.18,2.13)),
 ((.11,.08,.77),(.42,.15,1.20),(.71,.27,1.84)),
 ((-.05,-.13,.77),(-.16,-.38,1.36),(-.34,-.55,1.96)),
 ((.03,.0,.77),(.12,.12,1.63),(.08,.20,2.49))]
 for j,(a,b,c)in enumerate(stems):branch('Stem%02d'%j,a,b,c,.046 if j!=4 else .050,lod,m['stem'],'Stems')
 # The visible root of every blade is an exact stem position at a shared
 # quarter parameter: both near (eight intervals) and far (four) receive
 # actual coincident support. Deliberately not floating foliage.
 data=[
 (0,.50,(.70,-.21,1.88),.155,-.25,'leaf1'),(0,.75,(.62,-.42,2.19),.135,.35,'leaf2'),(0,1.,(.34,-.12,2.51),.105,-.25,'leaf1'),
 (1,.50,(-.77,.18,1.58),.158,.15,'leaf3'),(1,.75,(-.77,.39,2.04),.135,-.28,'leaf2'),(1,1.,(-.56,.18,2.35),.107,.35,'leaf1'),
 (2,.50,(.72,.42,1.68),.165,-.30,'leaf1'),(2,1.,(.74,.40,2.00),.122,.20,'leaf2'),
 (3,.50,(-.46,-.65,1.58),.145,.20,'leaf3'),(3,1.,(-.48,-.61,2.05),.124,-.4,'leaf1'),
 (4,.50,(.20,.68,1.98),.142,.26,'leaf3'),(4,.75,(-.12,.45,2.44),.121,-.22,'leaf2'),(4,1.,(.14,.22,2.60),.099,.22,'leaf1')]
 for j,(i,t,b,w,tw,key)in enumerate(data):
  a=bezier(*stems[i],t);leaf('RiverBlade%02d'%j,a,b,w,tw,lod,m[key],key)
 for i,(x,y,z)in enumerate([(-.27,-.16,.80),(.29,.16,.80),(-.08,.31,.80),(.31,-.18,.79)]):ico('Riverstone'+str(i),(x,y,z),(.10,.07,.05),m['stone'],'Stones',1)
def coral(lod,m):
 seg=12 if lod else 24
 lathe('Octagonal_Low_Plinth',[(-.02,.58),(.08,.67),(.16,.67),(.23,.59),(.27,.58)],seg,m['dark'],'OakBase')
 lathe('Carved_Marine_Ceramic',[ (.24,.52),(.31,.58),(.42,.60),(.48,.57),(.51,.53)],seg,m['teal'],'Pedestal')
 lathe('Cream_Stone_Display',[ (.49,.51),(.54,.56),(.59,.56),(.65,.49)],seg,m['ivory'],'StoneTop')
 # True continuous parent-child graph: each branch starts inside its
 # parent's exact quarter-sampled centerline in both LODs; terminal
 # coral tips close with a tiny rounded hemisphere rather than severed rods.
 # Warm varied scarlet / terracotta / peach reads like a branching coral.
 graph=[]
 def sculpt(parent,t,a,b,c,r,k):
  if parent is not None:a=bezier(*graph[parent],t)
  g=(a,b,c);graph.append(g);pts=curved_path(*g,4 if lod else 8)
  rr=[r*(1-.69*(i/(len(pts)-1))**.85)for i in range(len(pts))]
  tube('SculpturalBranch%02d'%len(graph),pts,rr,6 if lod else 9,m[k],k)
  # Small cap overlaps actual terminal ring, producing connected silhouette.
  tip=rr[-1]*1.02;ico('RoundedLivingTip%02d'%len(graph),c,(tip,tip,tip),m[k],k,1 if lod else 2)
 sculpt(None,0,(-.13,.03,.61),(-.18,.05,1.20),(-.25,.04,2.19),.132,'coral1') #0
 sculpt(0,.25,None,(-.49,.10,1.26),(-.64,.06,1.68),.082,'coral1') #1
 sculpt(1,.50,None,(-.70,.09,1.44),(-.76,.06,1.78),.047,'coral2')
 sculpt(0,.50,None,(-.49,-.03,1.67),(-.58,-.08,2.02),.070,'coral2') #3
 sculpt(3,.50,None,(-.39,-.05,1.92),(-.41,-.03,2.23),.037,'coral3')
 sculpt(0,.50,None,(.11,.05,1.66),(.21,.05,2.02),.076,'coral1') #5
 sculpt(5,.50,None,(.39,.12,1.78),(.52,.11,2.10),.058,'coral2')
 sculpt(5,.75,None,(.12,.16,2.09),(.08,.20,2.29),.047,'coral2')
 sculpt(None,0,(.19,-.07,.61),(.39,-.13,1.12),(.56,-.19,1.92),.110,'coral2') #8
 sculpt(8,.50,None,(.63,-.11,1.39),(.73,-.07,1.67),.061,'coral2')
 sculpt(8,.75,None,(.54,-.22,1.84),(.46,-.25,2.12),.045,'coral3')
 sculpt(8,.25,None,(.05,-.37,1.13),(-.12,-.51,1.53),.076,'coral3') #11
 sculpt(11,.50,None,(-.32,-.42,1.40),(-.42,-.43,1.75),.045,'coral3')
 sculpt(None,0,(.05,.19,.61),(.03,.41,1.12),(-.04,.57,1.51),.079,'coral3') #13
 sculpt(13,.50,None,(.31,.44,1.36),(.39,.50,1.58),.043,'coral3')
 # Root relief shapes on the genuine plinth, restrained pearl and sea stone.
 for i,(p,sc)in enumerate([((-.34,-.12,.64),(.13,.09,.06)),((.35,.18,.64),(.11,.08,.06)),((-.25,.31,.63),(.09,.12,.05))]):ico('StoneCradle'+str(i),p,sc,m['stone'],'Stones',1)
def bench(lod,m):
 s=1 if lod else 2
 # Front +Y Blender (-Z Roblox); genuine narrow socket seat, not a Seat
 # instance or new interaction. 1.80 x .77 max physical art.
 width=1.78
 for i,y in enumerate((-.25,-.095,.060,.215)):
  box('SeatSlat%02d'%i,(0,y,.62),(width,.144,.105),m['oak']if i%2==0 else m['oak2'],'OakWarm'if i%2==0 else 'OakAmber',.018,s)
 for j,z in enumerate((.85,1.025,1.197)):
  box('BackSlat%02d'%j,(0,-.315,z),(1.74,.106,.152),m['oak2']if j%2==0 else m['oak'],'OakAmber'if j%2==0 else 'OakWarm',.025,s)
 for sign in (-1,1):
  x=sign*.72
  tube('SculptedSideLeg'+str(sign),[(x,.235,-.005),(x,.205,.13),(x,.14,.39),(x,.13,.565),(x,-.11,.565),(x,-.28,.40),(x,-.28,.14),(x,-.26,-.005)],[.060,.05,.048,.051,.051,.048,.05,.061],6 if lod else 9,m['teal2'],'Frame')
  tube('BackSupport'+str(sign),[(x,-.25,.44),(x,-.32,.72),(x,-.35,1.0),(x,-.35,1.28)],[.045,.047,.046,.037],6 if lod else 9,m['teal2'],'Frame')
  # Round arm rail. Small sculptural furniture detail, within radial cap.
  tube('ArmRest'+str(sign),[(x,.255,.61),(x,.255,.82),(x,.20,.88),(x,-.08,.88),(x,-.28,.89)],[.036,.040,.047,.045,.037],6 if lod else 9,m['teal2'],'Frame')
  box('FootPad_A'+str(sign),(x,.235,.025),(.20,.18,.09),m['dark'],'Pads',.025,s)
  box('FootPad_B'+str(sign),(x,-.26,.025),(.20,.18,.09),m['dark'],'Pads',.025,s)
  for j,z in enumerate((.85,1.026,1.197)):ico('BrassPin_'+str(sign)+'_'+str(j),(x,-.251,z),(.029,.021,.029),m['brass'],'BrassPins',1)
 # Under-seat single stretcher makes furniture read as real rather than
 # floating boards; no fictitious collision or seating behavior.
 box('Lower_Stretcher',(0,-.12,.36),(1.42,.07,.10),m['teal2'],'Frame',.015,s)
def lamp(lod,m):
 seg=12 if lod else 24
 lathe('Oak_Pedestal',[(-.02,.52),(.07,.60),(.16,.60),(.23,.52),(.27,.44),(.36,.43)],seg,m['dark'],'Base')
 lathe('Handturned_Oak',[ (.33,.43),(.45,.36),(.68,.31),(.83,.35),(.92,.45)],seg,m['oak2'],'OakStem')
 lathe('Antique_Brass_Bands',[ (.80,.36),(.85,.40),(.91,.42),(.95,.43),(.99,.39)],seg,m['brass'],'Brass')
 lathe('Patina_Lantern_Bowl',[ (.91,.40),(1.0,.47),(1.08,.52),(1.18,.52),(1.22,.49)],seg,m['teal2'],'Frame')
 # Actual opaque frosted luminous shape avoids transparent cube issue.
 lathe('Frosted_Ocean_Globe',[(1.14,.35),(1.25,.46),(1.43,.51),(1.67,.47),(1.90,.33),(2.0,.20)],seg,m['globe'],'FrostedGlobe')
 lathe('Pearl_Diffuser_Collar',[(1.14,.38),(1.18,.49),(1.24,.49),(1.27,.45)],seg,m['globeEdge'],'Diffuser')
 # Four curved ribs frame real globe without hiding the center.
 for i in range(4):
  a=TAU*i/4+math.pi/4
  pts=[(r*math.cos(a),r*math.sin(a),z)for r,z in [(.48,1.13),(.55,1.28),(.57,1.53),(.48,1.80),(.26,1.99)]]
  tube('SeaBronzeRib'+str(i),pts,[.036,.037,.036,.034,.033],6 if lod else 9,m['brass'],'Brass')
 lathe('Sculpted_Crown',[(1.92,.30),(1.96,.35),(2.01,.32),(2.08,.19),(2.12,.14)],seg,m['teal2'],'Frame')
 ico('Polished_Cap',(0,0,2.155),(.115,.115,.12),m['brass'],'Brass',1 if lod else 2)
builders={"Decor_RiverPlant":plant,"Decor_ReefCoral":coral,"Decor_ViewingBench":bench,"Decor_GlowLamp":lamp}
def join_roles(key):
 result=[]
 for role,objs in role_objects.items():
  bpy.ops.object.select_all(action='DESELECT')
  for o in objs:o.select_set(True)
  bpy.context.view_layer.objects.active=objs[0]
  if len(objs)>1:bpy.ops.object.join()
  o=bpy.context.object;o.name=key+'_'+role;o.data.name=o.name+'_Mesh'
  bpy.context.scene.cursor.location=(0,0,0);bpy.ops.object.origin_set(type='ORIGIN_CURSOR');bpy.ops.object.transform_apply(location=False,rotation=True,scale=True)
  # One actual exported material per leaf. Rebuild any degenerate normals.
  unique={x.name for x in o.data.materials if x};assert len(unique)==1,(key,role,unique)
  # Join can retain repeated identical slots: collapse to a single primitive.
  mat0=o.data.materials[0];o.data.materials.clear();o.data.materials.append(mat0)
  for f in o.data.polygons:f.material_index=0
  o.data.validate(verbose=False);o.data.update();result.append(o)
 return result
def stats(objects):
 pts=[];leaves=[]
 for o in objects:
  o.data.calc_loop_triangles();v=[tuple(o.matrix_world@p.co)for p in o.data.vertices];pts.extend(v);tri=len(o.data.loop_triangles)
  assert 0<tri<20000
  leaves.append({'Name':o.name,'Triangles':tri,'VertexCount':len(v),'Material':o.data.materials[0].name})
 lo=[min(p[i]for p in pts)for i in range(3)];hi=[max(p[i]for p in pts)for i in range(3)];rad=max(math.hypot(p[0],p[1])for p in pts)
 assert rad<=1.0,(rad,lo,hi)
 assert abs(lo[2]+.02)<.018 and hi[2]<2.70,(lo,hi)
 return {'BoundsBlender':[lo,hi],'BoundsRoblox':[[lo[0],lo[2],-hi[1]],[hi[0],hi[2],-lo[1]]],'HorizontalVertexRadius':rad,'TotalTriangles':sum(x['Triangles']for x in leaves),'LargestLeafTriangles':max(x['Triangles']for x in leaves),'Leaves':leaves}
def build(key,lod):
 global MATS,role_objects
 bpy.ops.wm.read_factory_settings(use_empty=True);MATS={};role_objects={}
 full=key+('_LOD1'if lod else '')
 builders[key](lod,material_palette());objects=join_roles(full);data=stats(objects)
 out=ROOT/'models'/key;out.mkdir(parents=True,exist_ok=True)
 if not lod:bpy.ops.wm.save_as_mainfile(filepath=str(out/(key+'.blend')))
 bpy.ops.object.select_all(action='DESELECT')
 for o in objects:o.select_set(True)
 bpy.ops.export_scene.gltf(filepath=str(out/(full+'.glb')),export_format='GLB',use_selection=True,export_yup=True,export_apply=True,export_materials='EXPORT',export_animations=False)
 path=out/(full+'.glb');data.update({'Key':full,'SourceOnly':True,'NativeVerified':False,'SHA256':hashlib.sha256(path.read_bytes()).hexdigest(),'Bytes':path.stat().st_size,'SourceSocketFloorContactY':-.02,'CanonicalModelKey':key,'BlenderVersion':bpy.app.version_string});(out/(full+'_ArtistStats.json')).write_text(json.dumps(data,indent=2)+'\n')
 print('BUILT',full,data['TotalTriangles'],'max leaf',data['LargestLeafTriangles'],'radius',data['HorizontalVertexRadius'],flush=True)
if __name__=='__main__':
 requested=sys.argv[sys.argv.index('--')+1:] if '--' in sys.argv else FAMILIES
 assert all(k in FAMILIES for k in requested)
 for key in requested:
  build(key,False);build(key,True)
