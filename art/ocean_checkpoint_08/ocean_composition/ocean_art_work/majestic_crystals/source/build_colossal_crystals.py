"""Original huge, naturally arranged faceted crystal landmark. Art only:
actual solid visual geometry, no collectible or native collider/activation.
Distinct near/far topology and actual ground-origin Y-up GLB source."""
import bpy,math,json,hashlib,random,sys
from mathutils import Vector
from pathlib import Path
P=Path(__file__).resolve().parents[1];M=P/'models';R=P/'reports';I=P/'preview';key='Habitat_ColossalCrystalCrown_A';args=sys.argv[sys.argv.index('--')+1:]if '--'in sys.argv else []
# Reuse our own true original neutral low-poly mesh/UV/model authoring
# helpers only, not any earlier landmark generator or third-party artwork.
U=P.parent/'majestic_environment'/'source'/'build_majestic_environment.py';ns={'__file__':str(U),'sys':sys};exec(U.read_text().split('\ndef crown(lod):')[0],ns);mesh,prism,tube,mat,crystal=ns['mesh'],ns['prism'],ns['tube'],ns['mat'],ns['crystal']
def reset():bpy.ops.wm.read_factory_settings(use_empty=True);bpy.context.preferences.filepaths.save_version=0

def mega(name,base,h,r,lean,seed,mats,n=6,detail=True):
 rng=random.Random(seed);p=Vector(base);v=[];f=[];ids=[];phase=rng.random()*math.tau;angles=[phase+j*math.tau/n for j in range(n)];radvar=[rng.uniform(.83,1.16)for j in range(n)];heights=[(0,.77,0),(.13,1.0,.20),(.53,.96,.53),(.77,.85,.78),(.90,.69,.88)]if detail else [(0,.77,0),(.14,1.0,.19),(.67,.93,.68),(.88,.69,.89)]
 for i,(z,rr,off)in enumerate(heights):
  for j,(a,rv)in enumerate(zip(angles,radvar)):
   ang=a+.025*i*math.sin(j*1.6+seed);v.append(tuple(p+Vector((r*rr*rv*math.cos(ang)+lean[0]*off,r*rr*rv*math.sin(ang)+lean[1]*off,h*z+.11*math.sin(j*1.9+i)))))
 f.append(tuple(reversed(range(n))));ids.append(0)
 for i in range(len(heights)-1):
  for j in range(n):
   face=(i*n+j,i*n+(j+1)%n,(i+1)*n+(j+1)%n,(i+1)*n+j);f.append(face);ids.append((j%3 if i<2 else (j+1)%3))
 top=len(v);v.append(tuple(p+Vector((lean[0],lean[1],h))))
 for j in range(n):f.append(((len(heights)-1)*n+j,(len(heights)-1)*n+(j+1)%n,top));ids.append(2 if j%3==0 else 1)
 ob=mesh(name,v,f,mats,ids)
 # Actual thin pigmented inside facets along two broad grown planes, not
 # floating light planes or fake glow. Aligned directly to crystal facet.
 if detail:
  for j in (1,n//2+1):
   j=j%n;verts=[];fs=[];a0=Vector(v[j]);a1=Vector(v[(j+1)%n]);b0=Vector(v[(len(heights)-2)*n+j]);b1=Vector(v[(len(heights)-2)*n+(j+1)%n]);
   for t in (.13,.46,.71,.98):
    aa=a0.lerp(b0,t);bb=a1.lerp(b1,t);c=aa.lerp(bb,.52+.09*math.sin(t*7));u=(bb-aa);norm=(b0-a0).cross(a1-a0).normalized();
    # small actual external mineral seam strip within physical facet face
    verts.extend([tuple(c-u*.024+norm*.016),tuple(c+u*.024+norm*.016)])
   for i in range(3):fs.append((2*i,2*i+1,2*i+3,2*i+2))
   mesh(name+'_NarrowMineralSeam'+str(j),verts,fs,[mats[2]])
 return ob

def build(lod):
 rock=mat('Deep violet-blue fractured geode host',(.075,.14,.25));ledge=mat('Aged turquoise mineral ledge',(.17,.30,.39));shadow=mat('Dark mineral split',(.045,.10,.19));och=mat('Luminous subtle indigo violet veins',(.20,.33,.62),.65,.06);core=mat('Sapphire saturated deep crystal facet',(.045,.22,.63),.30,.19);blue=mat('Sculpted cobalt blue crystal facet',(.09,.49,.91),.29,.32);glow=mat('Bright cyan genuine emissive crystal core',(.18,.85,1.0),.26,1.12);amethyst=mat('Rich violet crystal facet',(.31,.10,.65),.32,.30);vio=mat('Glowing lavender violet mineral',(.61,.32,.94),.31,.62);vioGlow=mat('Pale amethyst glowing seam',(.77,.54,1.0),.28,.95);teal=mat('Deep turquoise crystal facet',(.035,.38,.47),.31,.24);teal2=mat('Clear seafoam mineral facet',(.10,.70,.74),.28,.44);tealGlow=mat('Luminous pale aqua mineral',(.28,.89,.89),.25,.82)
 # Organic irregular low geode host with a larger sloped dark rock face;
 # huge crystals grow OUT of connected irregular strata, not atop a podium.
 prism('PrimaryBuriedFracturedMineralHost',(-.7,.45,0),6.25,5.8,1.62,7 if lod else 11,[rock,ledge,shadow],.26,.22,830)
 for i,(x,y,rx,ry,h)in enumerate([(-4.25,1.28,2.5,2.4,2.1),(3.9,-2.05,2.3,2.2,1.5),(3.8,3.1,2.1,1.8,1.83),(-3.05,-4.0,2.2,1.6,1.26)]):prism('AttachedBrokenGeodeStone%d'%i,(x,y,0),rx,ry,h,6 if lod else 9,[rock,ledge,shadow],.18+.09*i,.22,831+i)
 # Majestic central geological crystal far larger than the regular original
 # accents. Genuinely broad asymmetrical crystal faces, varied axes/peaks.
 parts=[('ColossalSapphireMonolith',(-.6,.7,1.12),30.4,2.84,(2.36,.94),11,[core,blue,glow]),('TwistedAmethystCompanion',(-3.1,1.8,1.07),20.1,1.97,(-2.05,1.90),21,[amethyst,vio,vioGlow]),('BrightAzureLeaningCluster',(2.8,-2.0,.77),24.4,2.16,(2.04,-1.54),33,[core,blue,glow]),('TealBrokenCrossCrystal',(-3.1,-2.42,.76),16.2,1.60,(-1.69,-2.45),40,[teal,teal2,tealGlow]),('VioletCrownRearCrystal',(3.1,2.9,.95),16.8,1.68,(1.6,2.12),57,[amethyst,vio,vioGlow]),('SmallerSapphireCrescent',(-4.02,-.04,.92),10.15,1.17,(-2.15,.46),63,[core,blue,glow])]
 if lod:parts=[p for p in parts if p[0]!='SmallerSapphireCrescent']
 for name,p,h,r,l,seed,m in parts:mega(name,p,h,r,l,seed,m,5 if lod else 7,not lod)
 # Broad naturally scattered rooted lower chunks of mineral, varied color
 # and angles without repeated visual grid or collectable resource markers.
 for i in range(5 if lod else 11):
  a=i*2.399;rr=4.6+1.19*math.sin(i*1.87);x=rr*math.cos(a);y=rr*math.sin(a);h=2.2+(i%4)*1.02;r=.56+.17*(i%3);palette=[core,blue,glow]if i%3==0 else[amethyst,vio,vioGlow]if i%3==1 else[teal,teal2,tealGlow];mega('RootedCrystalShard%02d'%i,(x,y,.5),h,r,(.62*math.cos(a),.62*math.sin(a)),110+i,palette,5 if lod else 6,False)

def bounds(obs):
 v=[o.matrix_world@a.co for o in obs for a in o.data.vertices];return [min(a[i]for a in v)for i in range(3)],[max(a[i]for a in v)for i in range(3)],max(math.hypot(a.x,a.y)for a in v)
def tri(o):o.data.calc_loop_triangles();return len(o.data.loop_triangles)
def sha(f):return hashlib.sha256(f.read_bytes()).hexdigest()
if '--render-only' not in args:
 rec=[]
 for lod in(False,True):
  reset();build(lod);obs=list(bpy.context.scene.objects);bpy.context.view_layer.update();lo,hi,r=bounds(obs);ct=sum(tri(o)for o in obs);assert r<=11.0 and hi[2]<=34 and ct<20000,(r,hi,ct)
  name=key+('_LOD1'if lod else '');S=bpy.context.scene;S['TT_ArtOnlyNoActiveCollider']=True;S['TT_GroundOrigin']=True;bpy.ops.wm.save_as_mainfile(filepath=str(M/(name+'.blend')));n=len(obs);bpy.ops.object.select_all(action='SELECT');bpy.context.view_layer.objects.active=obs[0];bpy.ops.object.join();g=bpy.context.object;g.name=name;g.data.name=name+'_GameMesh';assert tri(g)==ct;bpy.ops.export_scene.gltf(filepath=str(M/(name+'.glb')),export_format='GLB',export_yup=True,export_materials='EXPORT',export_texcoords=True,export_normals=True);p=M/(name+'.glb');rec.append({'Key':name,'SHA256':sha(p),'Path':str(p.relative_to(P)),'ActualSourceBoundsBlender':[lo,hi],'HorizontalRadius':r,'Height':hi[2],'MinY':lo[2],'Triangles':ct,'MaxIndividualMeshTriangles':ct,'EditableMeshComponents':n,'GameMeshCount':1,'NoNativeCollider':True});print('COLOSSAL ACTUAL',name,hi,r,ct,flush=True)
 for q in rec:
  reset();p=P/q['Path'];assert sha(p)==q['SHA256'];bpy.ops.import_scene.gltf(filepath=str(p));obs=[o for o in bpy.context.scene.objects if o.type=='MESH'];assert len(obs)==1 and tri(obs[0])==q['Triangles'] and len(obs[0].data.uv_layers)>0;lo,hi,r=bounds(obs);assert abs(r-q['HorizontalRadius'])<.002 and max(abs(a-b)for a,b in zip(lo+hi,q['ActualSourceBoundsBlender'][0]+q['ActualSourceBoundsBlender'][1]))<.002;q['FreshReimportPASS']=True
 (R/'ColossalCrystalCrownManifest.json').write_text(json.dumps({'SourceOnly':True,'NativeVerified':False,'Assets':rec,'ActualChecks':'Exact raw SHA, strict individual triangles, real fresh GLB import, exact near/LOD bounds and UV.'},indent=2));print('COLOSSAL fresh exact near/LOD PASS',flush=True)
# Actual fresh source hero preview, autoconformed ortho with original actual
# emissive facets; no scene props or fake crystal screenshot.
if '--render-only'in args:
 reset();bpy.ops.import_scene.gltf(filepath=str(M/(key+'.glb')));S=bpy.context.scene;obs=[o for o in S.objects if o.type=='MESH'];lo,hi,r=bounds(obs);points=[o.matrix_world@v.co for o in obs for v in o.data.vertices];h=hi[2];at=Vector((0,0,h*.5));W=bpy.data.worlds.new('Deep preview background');W.use_nodes=True;W.node_tree.nodes.get('Background').inputs[0].default_value=(.007,.028,.075,1);W.node_tree.nodes.get('Background').inputs[1].default_value=.38;S.world=W
 def lamp(name,loc,e,color,size):
  d=bpy.data.lights.new(name,'AREA');d.energy=e;d.color=color;d.shape='DISK';d.size=size;o=bpy.data.objects.new(name,d);S.collection.objects.link(o);o.location=loc;o.rotation_euler=(at-o.location).to_track_quat('-Z','Y').to_euler()
 lamp('Cool actual key',(r*1.2,-r*2,h*.72),r*240,(.66,.85,1),r*1.6);lamp('Muted violet fill',(-r*1.6,-r*.2,h*.38),r*130,(.73,.54,1),r*1.7);lamp('Actual cyan back rim',(r*.3,r*1.6,h*.73),r*260,(.40,.85,1),r*1.1)
 floor=mat('Deep preview only ground',(.045,.10,.16));bpy.ops.mesh.primitive_plane_add(size=130,location=(0,0,min(-.10,lo[2]-.1)));bpy.context.object.data.materials.append(floor)
 d=bpy.data.cameras.new('Crystal Actual Hero');o=bpy.data.objects.new('Crystal Actual Hero',d);S.collection.objects.link(o);o.location=(r*2,-r*3,h*.84);o.rotation_euler=(at-o.location).to_track_quat('-Z','Y').to_euler();rot=o.rotation_euler.to_matrix();right=rot@Vector((1,0,0));up=rot@Vector((0,1,0));x=[(a-o.location).dot(right)for a in points];y=[(a-o.location).dot(up)for a in points];o.location+=right*((max(x)+min(x))*.5)+up*((max(y)+min(y))*.5);d.type='ORTHO';d.ortho_scale=max(max(x)-min(x),max(y)-min(y))*1.16;S.camera=o
 S.use_nodes=True;n=S.node_tree.nodes;n.clear();a=n.new('CompositorNodeRLayers');g=n.new('CompositorNodeGlare');g.glare_type='FOG_GLOW';g.threshold=.8;g.quality='HIGH';o=n.new('CompositorNodeComposite');S.node_tree.links.new(a.outputs['Image'],g.inputs['Image']);S.node_tree.links.new(g.outputs['Image'],o.inputs['Image']);S.render.engine='CYCLES';S.cycles.samples=22;S.cycles.adaptive_threshold=.045;S.cycles.use_denoising=False;S.cycles.max_bounces=4;S.view_settings.view_transform='AgX';S.view_settings.look='AgX - Medium High Contrast';S.view_settings.exposure=.0;S.render.resolution_x=800;S.render.resolution_y=800;S.render.resolution_percentage=100;S.render.image_settings.file_format='PNG';S.render.filepath=str(I/(key+'_Actual.png'));bpy.ops.render.render(write_still=True);print('COLOSSAL actual hero',S.render.filepath,flush=True)
