"""Original central DeepGrotto jointed-basalt terrain landmark.
Broad elongated cliff, faceted sheet layers, irregular basalt fractures and
small coldwater sponge/fan colonies. Ground origin; decorative source only.
No cave passage, collision, gameplay, native activation or source changes.
"""
import bpy,math,random,json,sys,hashlib,struct
from pathlib import Path
from mathutils import Vector
P=Path(__file__).resolve().parents[1];M=P/'models';R=P/'reports';I=P/'previews'
KEY='Terrain_JointedBasaltEscarpment_A'
U=P.parent/'majestic_environment/source/build_majestic_environment.py'
ns={'__file__':str(U),'sys':sys};exec(U.read_text().split('\ndef crown(lod):')[0],ns)
mat,mesh,tube,prism=ns['mat'],ns['mesh'],ns['tube'],ns['prism']
A=P/'source/build_expanded_focal_assets.py'
helpers={'__file__':str(A),'sys':sys};exec(A.read_text().split('\ndef crystal_escarpment(lod):')[0],helpers)
rock_column=helpers['rock_column']
def sha(p):return hashlib.sha256(p.read_bytes()).hexdigest()
def reset():bpy.ops.wm.read_factory_settings(use_empty=True);bpy.context.preferences.filepaths.save_version=0
def tri(o):o.data.calc_loop_triangles();return len(o.data.loop_triangles)
def bounds(obs):
 pts=[o.matrix_world@v.co for o in obs for v in o.data.vertices];return [[min(p[i]for p in pts)for i in range(3)],[max(p[i]for p in pts)for i in range(3)]],max(math.hypot(p.x,p.y)for p in pts)
def mesa(name,xs,front,back,base,heights,pal,seed,lod=False):
 # One closed solid rock formation with broad longitudinal ridges,
 # actual continuous stratified sides, eroded broken crown profile.
 # Unlike repeated pillars, contiguous vertex sheets give a single
 # organic escarpment silhouette and big planar canyon surfaces.
 rng=random.Random(seed);n=len(xs);v=[];ms=[];f=[]
 levels=[(0,1.0),(.09,1.0),(.26,.96),(.38,1.03),(.56,.94),(.73,.91),(.85,.78),(1,.68)] if not lod else [(0,1),(.13,1),(.38,1.03),(.59,.92),(.83,.78),(1,.68)]
 for iz,(t,w) in enumerate(levels):
  # Each front and back seam has exact matched vertices across layers.
  for side in (0,1):
   for i,x in enumerate(xs):
    middle=(front[i]+back[i])/2
    y=middle+((back[i]if side else front[i])-middle)*w
    if iz not in (0,len(levels)-1):y+=.16*math.sin(i*1.7+iz*1.4+side)
    z=base+(heights[i]-base)*t
    if iz not in (0,len(levels)-1):z=max(base+.075,z+.44*math.sin(i*1.4+iz*.8+side))
    dx=.21*math.sin(i*1.1+iz*.57+side)if iz else 0
    v.append((x+dx,y,z))
 # solid bottom and top strips and transverse end faces.
 for j in range(n-1):
  f.append((j,n+j,n+j+1,j+1));ms.append(0)
  top=(len(levels)-1)*2*n
  f.append((top+j,top+j+1,top+n+j+1,top+n+j));ms.append(3 if j%3 else 2)
 for iz in range(len(levels)-1):
  a=2*n*iz;b=a+2*n
  for side in (0,1):
   s=side*n
   for i in range(n-1):
    face=(a+s+i,a+s+i+1,b+s+i+1,b+s+i)
    f.append(tuple(reversed(face))if side else face)
    # Restrained, coherent horizontal strata, not randomized tiles.
    layer=1 if iz in (1,4) else 2 if iz%3==2 else 0
    if i%5==4 and iz%2==0:layer=2
    if iz in (2,5) and i%4==1:layer=4
    ms.append(layer)
  f.append((a,a+n,b+n,b));ms.append(2)
  f.append((a+n-1,b+n-1,b+2*n-1,a+2*n-1));ms.append(1)
 return mesh(name,v,f,pal,ms)
def shelf(name,outline,z0,z1,pal,seed):
 rng=random.Random(seed);v=[(x,y,z0)for x,y in outline]+[(x+.13*math.sin(i+seed),y*.985,z1+.72*math.sin(i*1.31+seed))for i,(x,y)in enumerate(outline)];n=len(outline)
 f=[tuple(reversed(range(n))),tuple(range(n,n*2))];m=[0,3]
 for i in range(n):f.append((i,(i+1)%n,(i+1)%n+n,i+n));m.append(1 if i%3 else 2)
 return mesh(name,v,f,pal,m)
def sponge(name,base,r,h,pal,seed,lod):
 rng=random.Random(seed);n=6 if lod else 9;phase=rng.random()*6.28;angs=[phase+k*6.28/n for k in range(n)];pert=[rng.uniform(.84,1.10)for _ in angs]
 # True thick open vase aperture, irregular curved sides, closed wall/bottom.
 bx,by,bz=base;levels=[(0,.34),(.23,.59),(.55,.86),(.77,1.02),(1,.91)] if not lod else [(0,.34),(.42,.76),(.80,1.02),(1,.91)]
 v=[];f=[];mi=[]
 for layer in (0,1):
  for j,(t,w)in enumerate(levels):
   for k,(a,s)in enumerate(zip(angs,pert)):
    rr=r*w*s*(.65 if layer else 1);v.append((bx+rr*math.cos(a)+.17*t,by+rr*math.sin(a),bz+h*t+(.10*math.sin(k*1.7)if j==len(levels)-1 else 0)+(.09 if layer and j==0 else 0)))
 off=len(levels)*n
 for layer in (0,1):
  for j in range(len(levels)-1):
   for k in range(n):
    a=layer*off+j*n+k;b=layer*off+j*n+(k+1)%n;face=(a,b,b+n,a+n);f.append(tuple(reversed(face))if layer else face);mi.append(2 if layer else k%2)
 for k in range(n):
  a=off-n+k;b=off-n+(k+1)%n;f.append((a,b,b+off,a+off));mi.append(1)
 f.extend([tuple(reversed(range(n))),tuple(off+k for k in range(n))]);mi.extend([0,2])
 return mesh(name,v,f,pal,mi)
def fan(name,root,h,w,pal,seed,lod):
 rng=random.Random(seed);x,y,z=root
 # Actual thick branching coldwater coral fan, roots attached to ledge.
 pts=[(x,y,z),(x+.10,y-.04,z+h*.35),(x+.19,y,z+h*.61),(x+.12,y+.10,z+h)]
 tube(name+'_Trunk',pts,[.16,.13,.085,.045],5 if lod else 6,pal,seed)
 branches=4 if lod else 6
 for i in range(branches):
  sign=(-1 if i%2==0 else 1);level=.28+.08*i;start=(x+.12,y-.02,z+h*level);end=(x+sign*w*(.72+.28*rng.random()),y-.06+.15*math.sin(i),z+h*(.69+.29*rng.random()));mid=((start[0]+end[0])*.5,y+.05,z+h*(level+.22))
  tube(name+'_Branch_%d'%i,[start,mid,end],[.092,.063,.035],5 if lod else 6,pal,seed+i+1)
  if not lod:
   fork=(mid[0]+sign*w*.18,mid[1]+.11,mid[2]+h*.21)
   tube(name+'_Fork_%d'%i,[mid,((mid[0]+fork[0])*.5,mid[1]+.08,(mid[2]+fork[2])*.5),fork],[.055,.045,.026],5,pal,seed+15+i)
def build(lod):
 dark=mat('Basalt blue slate dark',(.076,.120,.168),.85)
 deep=mat('Basalt weathered mid slate',(.15,.204,.246),.86)
 grey=mat('Basalt fractured charcoal plane',(.113,.161,.201),.85)
 sand=mat('Basalt cold sediment shelf',(.33,.36,.355),.92)
 seam=mat('Dark old basalt transverse fracture',(.038,.063,.096),.88)
 rock=[dark,deep,grey,sand,seam]
 pale=mat('Coldwater coral pale amber',(.76,.57,.30),.84)
 ochre=mat('Coldwater coral gold branch',(.47,.29,.12),.83)
 coral=mat('Coldwater rose fan',(.72,.27,.27),.79)
 rose=mat('Coldwater warm pink tips',(.91,.42,.38),.75)
 teal=mat('Deep sponge desaturated aqua',(.18,.43,.44),.82)
 mint=mat('Deep sponge soft light teal rim',(.35,.66,.59),.80)
 cavity=mat('Sponge natural dark internal cavity',(.040,.14,.16))
 ivory=mat('Coldwater sponge pale ivory',(.66,.65,.47),.82)
 ivoryrim=mat('Coldwater sponge warm cream',(.85,.81,.57),.83)
 darkmouth=mat('Ivory sponge natural mouth',(.23,.23,.145))
 # A broad fractured geological escarpment with stepped mesas,
 # uneven flat summit caps, deeply recessed weathered stone clefts
 # and interlocking strata. Not a column row or a building.
 mesa('Rock_BaseSlopingTalusApron',[-15.55,-13.3,-9.6,-6.0,-2.3,2.0,6.4,10.2,13.5,15.4],[-1.2,-3.35,-4.10,-4.38,-4.52,-4.37,-4.53,-3.94,-2.95,-.65],[1.3,3.3,4.12,4.34,4.42,4.27,4.34,3.72,2.8,.63],-.04,[2.3,4.2,4.9,4.5,5.1,4.2,4.8,3.96,3.5,1.3],rock,10,lod)
 # Outer middle bank has a wide shoulders ridge. The x-height
 # profile is chunked irregularly, not a peaked triangular silhouette.
 mesa('Rock_BroadFracturedMidEscarpment',[-14.0,-11.6,-8.9,-5.9,-3.3,-.3,3.2,6.0,8.2,10.9,13.6],[-1.45,-2.5,-3.1,-2.62,-3.57,-2.56,-3.0,-2.92,-3.34,-2.24,-.65],[1.25,2.95,3.76,4.15,4.15,3.83,3.86,3.8,3.4,2.6,1.05],.34,[7.20,14.60,17.80,18.3,16.65,17.75,16.10,14.85,15.65,12.9,6.8],rock,18,lod)
 # The upper bedrock crown recedes from the middle bank's
 # irregular front; creates a genuine stepped top without artificial
 # balcony outlines or uniform isolated spires.
 mesa('Rock_ErodedUpperBasaltCrest',[-11.1,-8.65,-6.1,-3.9,-1.25,1.45,4.7,6.6],[-1.0,-1.85,-1.66,-1.18,-1.82,-.98,-.90,.22],[1.22,3.03,3.4,3.65,3.65,3.28,2.8,1.8],11.55,[17.6,23.9,27.8,27.25,29.9,27.15,23.6,17.0],rock,34,lod)
 # Offset lateral hill drops into a natural wide lower shoulder.
 mesa('Rock_EasternSteppedLateralHill',[1.6,4.0,6.1,8.9,11.2,13.9],[-.38,-2.15,-1.92,-2.15,-1.6,.22],[2.45,3.95,4.24,3.82,3.18,1.28],6.18,[13.1,20.65,22.4,21.1,15.8,8.8],rock,47,lod)
 # Distinct large naturally tilted fractured buttresses are deep
 # in the bulk rock. Broken tops and strong shapes over broad sheets.
 for j,(x,y,rx,ry,h,z) in enumerate([(-11.4,-1.30,2.15,1.80,12.0,.68),(-8.6,-1.62,2.78,1.65,16.65,.58),(-4.95,-1.10,2.69,2.08,19.70,2.40),(-.3,-1.83,2.78,1.83,13.7,.65),(4.4,-1.28,2.67,2.00,16.4,.69),(8.5,-1.6,2.5,1.93,13.8,.72),(11.68,-.65,1.64,1.43,8.5,.72)]):
  rock_column('Rock_EmbeddedFracturedButtress_%02d'%j,(x,y,z),rx,ry,h-z,rock,80+j,lod)
 # Jagged strata ledges: outlines use many nonparallel edges, break
 # abruptly, and recede deep into the stone. The low irregular shelves
 # are substantial sloped planes and weathered bedding, not balcony
 # blocks hanging off a cliff.
 for j,(p,z0,z1) in enumerate([
  ([(-14.15,-.35),(-13.62,-2.13),(-12.76,-3.56),(-10.95,-3.9),(-9.1,-3.65),(-8.6,-2.80),(-6.8,-2.57),(-5.95,-1.22),(-7.90,1.32),(-12.8,1.5)],3.65,5.95),
  ([(-10.20,-.72),(-9.30,-2.77),(-7.9,-3.68),(-6.4,-3.33),(-5.45,-3.78),(-3.12,-3.0),(-2.55,-2.0),(-1.05,-1.2),(-2.49,1.65),(-8.40,1.50)],9.62,11.6),
  ([(-5.8,-1.08),(-4.95,-2.34),(-3.25,-2.75),(-1.16,-2.43),(.4,-1.26),(.18,.8),(-3.85,1.40)],16.40,18.2),
  ([(-.55,-.95),(.65,-2.57),(2.25,-3.24),(4.78,-3.67),(5.75,-3.35),(7.31,-3.78),(8.5,-2.85),(10.0,-2.04),(11.52,-.82),(9.3,1.78),(2.5,1.4)],4.68,7.0),
  ([(4.7,-1.25),(5.35,-2.56),(7.2,-2.94),(9.18,-2.44),(10.2,-1.38),(10.47,.8),(8.1,1.55),(5.1,1.5)],12.25,14.0)
 ]):shelf('Rock_ErodedBeddingStratum_%d'%j,p,z0,z1,rock,101+j)
 # Massive near-ground natural stepped talus, broken dark facets
 # and sediment-worn tops. Asymmetric overlap approximates fallen
 # slabs from the escarpment without fake loose floating rocks.
 for j,(x,y,r,h)in enumerate([(-13.05,-2.35,1.44,3.65),(-10.6,-3.0,1.13,2.75),(-6.1,-3.65,1.19,2.5),(-1.55,-3.4,1.18,2.6),(2.95,-3.5,1.43,3.05),(8.5,-3.32,1.29,3.2),(12.6,-1.88,1.42,3.8),(14.2,-.56,.80,1.88)]):
  if lod and j in (2,6):continue
  prism('Rock_AngularFallenTalus_%d'%j,(x,y,.11),r,r*.65,h,5 if lod else 7,rock,seed=202+j)
 # Coldwater habitat accents grow in irregular shelf's exposed
 # pockets. True attached bases intentionally sunk into actual rock
 # a few centimeters, no freestanding vertical decorative pedestal.
 for j,(x,y,z,r,h,c) in enumerate([(-12.25,-2.55,2.2,.69,2.8,0),(-11.1,-2.9,2.1,.52,1.92,1),(-8.55,-3.10,4.94,.73,2.9,1),(-7.75,-2.95,5.21,.50,1.94,1),(-5.1,-2.74,10.82,.61,2.63,0),(-4.1,-2.36,10.92,.52,1.72,0),(4.65,-3.05,6.22,.62,2.95,1),(6.5,-3.2,6.36,.76,3.02,0),(10.95,-1.85,2.2,.64,2.43,0),(12.0,-1.5,2.25,.43,1.5,1)]):
  if lod and j in (1,3,5,9):continue
  sponge('Life_ColdwaterVaseSponge_%d'%j,(x,y,z),r,h,[teal,mint,cavity]if c==0 else [ivory,ivoryrim,darkmouth],310+j,lod)
 for j,(p,h,w,c) in enumerate([((-10.65,-2.6,5.1),3.8,1.10,0),((-7.00,-2.92,10.85),4.1,1.28,1),((-3.65,-2.18,17.44),3.7,1.02,0),((3.4,-2.98,6.22),4.1,1.08,1),((7.5,-2.45,13.42),3.8,1.10,0),((10.55,-2.0,3.1),3.4,.90,1)]):
  fan('Life_ColdwaterFan_%d'%j,p,h,w,[ochre,pale]if not c else [coral,rose],370+j*31,lod)
 # Keep entire mesh inside exact oriented authoritative candidate
 # half-width4.8. Only transverse depth is conservatively tightened;
 # both tiers retain true topology and height. Ground origin unchanged.
 bpy.context.view_layer.update()
 for o in bpy.context.scene.objects:
  if o.type=='MESH':
   for v in o.data.vertices:v.co.y*=.95
   o.data.update()
 return {'SourceCandidatePositionRoblox':[10,-124.96,530],'SourceCandidateYawDeg':60,'SourceCandidateScale':1,'OrientedLocalHalfXZ':[16,4.8],'ReservedHeight':32,'NoGameplayAuthority':True,'EcologyVisualOnly':'Stylized fictional coldwater benthic colonies on basalt hard substrate','Research':['https://oceanexplorer.noaa.gov/expedition-feature/19deepsearch-background-canyons/','https://www.fisheries.noaa.gov/national/habitat-conservation/deep-sea-coral-habitat']}
def produce(lod):
 reset();meta=build(lod);bpy.context.view_layer.update();obs=[o for o in bpy.context.scene.objects if o.type=='MESH'];bb,r=bounds(obs);lo,hi=bb
 assert lo[0]>=-16 and hi[0]<=16 and lo[1]>=-4.8 and hi[1]<=4.8 and lo[2]>=-.041 and hi[2]<=32,(lo,hi)
 total=sum(tri(o)for o in obs);assert all(len(o.data.uv_layers)>0 for o in obs);assert all(t.area>1e-9 for o in obs for t in o.data.loop_triangles)
 name=KEY+('_LOD1'if lod else '');sc=bpy.context.scene;sc['TT_ArtOnlyNoActiveCollider']=True;sc['TT_GroundOrigin']=True;sc['TT_NoRuntimeChange']=True
 b=M/(name+'.blend');bpy.ops.wm.save_as_mainfile(filepath=str(b),compress=True)
 leaves=len(obs);groups={g:[o for o in obs if o.name.startswith(g+'_')] for g in ('Rock','Life')};game=[]
 for g,olist in groups.items():
  assert olist
  bpy.ops.object.select_all(action='DESELECT')
  for o in olist:o.select_set(True)
  bpy.context.view_layer.objects.active=olist[0];bpy.ops.object.join();o=bpy.context.object;o.name=name+'_'+g;o.data.name=o.name+'_Mesh';assert tri(o)<20000;game.append(o)
 bpy.ops.object.select_all(action='SELECT');p=M/(name+'.glb');bpy.ops.export_scene.gltf(filepath=str(p),export_format='GLB',export_yup=True,export_materials='EXPORT',export_texcoords=True,export_normals=True)
 counts={o.name:tri(o)for o in game};assert sum(counts.values())==total
 raw=p.read_bytes();ln=struct.unpack_from('<I',raw,12)[0];doc=json.loads(raw[20:20+ln]);assert len(doc['meshes'])==len(game)
 out={'Key':name,'Tier':'LOD1'if lod else 'Near','GLB':str(p.relative_to(P)),'GLBSHA256':sha(p),'GLBBytes':p.stat().st_size,'EditableBlend':str(b.relative_to(P)),'EditableBlendSHA256':sha(b),'Triangles':total,'MaxMeshTriangles':max(counts.values()),'GameMeshTriangles':counts,'EditableLeaves':leaves,'ActualBoundsBlender':bb,'HorizontalRadius':r,'HeightAboveBed':hi[2],'MinY':lo[2],'DegenerateTriangles':0,'SourceOnly':True,'NativeVerified':False,'ActualMaterialCount':len(doc['materials']),'ActualProposedPlacementMeta':meta}
 print('ACTUAL CENTRAL BASALT',name,total,counts,bb,r,flush=True)
 reset();bpy.ops.import_scene.gltf(filepath=str(p));bpy.context.view_layer.update();obs=[o for o in bpy.context.scene.objects if o.type=='MESH'];bb2,r2=bounds(obs);ct=[tri(o)for o in obs];assert sum(ct)==total and max(ct)==max(counts.values()) and all(len(o.data.uv_layers)>0 for o in obs);err=max(abs(a-b)for x,y in zip(bb,bb2)for a,b in zip(x,y));assert err<.003 and abs(r-r2)<.003
 out['FreshGLTFReimportPASS']=True;out['ActualFreshReimportBoundsError']=err;return out
def render():
 reset();bpy.ops.import_scene.gltf(filepath=str(M/(KEY+'.glb')));sc=bpy.context.scene;obs=[o for o in sc.objects if o.type=='MESH'];bb,r=bounds(obs);lo,hi=bb;h=hi[2];at=Vector((0,0,h*.48));pts=[o.matrix_world@v.co for o in obs for v in o.data.vertices]
 world=bpy.data.worlds.new('Preview only underwater slate blue');world.use_nodes=True;sc.world=world;bg=world.node_tree.nodes.get('Background');bg.inputs['Color'].default_value=(.012,.035,.071,1);bg.inputs['Strength'].default_value=.38
 def lamp(n,location,e,color,size):
  d=bpy.data.lights.new(n,'AREA');d.energy=e;d.color=color;d.shape='DISK';d.size=size;o=bpy.data.objects.new(n,d);sc.collection.objects.link(o);o.location=location;o.rotation_euler=(at-o.location).to_track_quat('-Z','Y').to_euler()
 lamp('Cool underwater overhead key',(-16,-31,43),7800,(.74,.90,1),25)
 lamp('Warm reflected side light',(24,-18,19),3800,(1,.80,.59),22)
 lamp('Blue rear depth light',(6,21,38),4700,(.38,.76,1),20)
 fm=mat('Review only natural bed color',(.072,.12,.179));bpy.ops.mesh.primitive_plane_add(size=500,location=(0,0,-.12));bpy.context.object.data.materials.append(fm)
 camd=bpy.data.cameras.new('Actual artist geology view');cam=bpy.data.objects.new('Actual artist geology view',camd);sc.collection.objects.link(cam);sc.camera=cam
 dr=Vector((-.38,-1.65,.59)).normalized();cam.location=at+dr*max(h,r)*3;cam.rotation_euler=(at-cam.location).to_track_quat('-Z','Y').to_euler();bpy.context.view_layer.update();m=cam.matrix_world.inverted();pr=[m@v for v in pts];wx=max(v.x for v in pr)-min(v.x for v in pr);wy=max(v.y for v in pr)-min(v.y for v in pr);x,y=1024,800;camd.type='ORTHO';camd.ortho_scale=max(wx,wy*x/y)*1.16;cam.location+=cam.matrix_world.to_3x3()@Vector(((max(v.x for v in pr)+min(v.x for v in pr))/2,(max(v.y for v in pr)+min(v.y for v in pr))/2,0))
 sc.render.engine='CYCLES';sc.cycles.samples=21;sc.cycles.use_adaptive_sampling=True;sc.cycles.adaptive_threshold=.055;sc.cycles.use_denoising=False;sc.cycles.max_bounces=4;sc.render.threads_mode='FIXED';sc.render.threads=1;sc.view_settings.view_transform='AgX';sc.view_settings.look='AgX - Medium High Contrast';sc.view_settings.exposure=.28;sc.render.resolution_x=x;sc.render.resolution_y=y;sc.render.resolution_percentage=100;sc.render.filepath=str(I/(KEY+'_Actual.png'));bpy.ops.render.render(write_still=True);print('ACTUAL CENTRAL BASALT PNG',sc.render.filepath,flush=True)
a=sys.argv[sys.argv.index('--')+1:]if '--'in sys.argv else []
if '--render-only'in a:render()
else:
 data=[produce(lod)for lod in(False,True)];p=R/'CENTRAL_DEEP_BASALT_ART_ACTUAL_MANIFEST.json';p.write_text(json.dumps({'SourceOnly':True,'NativeVerified':False,'NoCanonicalOrGameplayChange':True,'Assets':data},indent=2)+'\n');print('FRESH ACTUAL CENTRAL DEEP BASALT',sha(p),flush=True)
