"""Actual fresh near-GLB contact for six original deep-water fish artworks.
Each source body is uniformly scaled for a comparable inspection panel, not
relative animal size, rarity, spawn or true in-game stats. No painted fish,
copied source images or generated pixels; camera sees actual evaluated skins.
"""
import bpy,sys,math,json,hashlib,struct
from mathutils import Matrix,Vector
from pathlib import Path
R=Path(__file__).resolve().parents[1];sys.path.insert(0,str(Path(__file__).resolve().parent))
from species import SPEC
def sha(p):return hashlib.sha256(Path(p).read_bytes()).hexdigest()
def points(obs):
 bpy.context.view_layer.update();dg=bpy.context.evaluated_depsgraph_get();out=[]
 for o in obs:
  if o.type!='MESH':continue
  e=o.evaluated_get(dg);m=e.to_mesh();out.extend(e.matrix_world@v.co for v in m.vertices);e.to_mesh_clear()
 return out
def bounds(v):return [[min(p[i]for p in v)for i in range(3)],[max(p[i]for p in v)for i in range(3)]]
def sanitize_png(p):
 b=p.read_bytes();assert b[:8]==b'\x89PNG\r\n\x1a\n';i=8;parts=[b[:8]];removed=[];idat=[]
 keep={b'IHDR',b'PLTE',b'IDAT',b'IEND',b'gAMA',b'cHRM',b'sRGB',b'iCCP',b'sBIT',b'tRNS',b'pHYs'}
 while i<len(b):
  n,t=struct.unpack_from('>I4s',b,i);e=i+n+12;assert e<=len(b)
  if t in keep:parts.append(b[i:e])
  else:assert t[0]&32;removed.append(t.decode('ascii'))
  if t==b'IDAT':idat.append(b[i+8:i+8+n])
  i=e
 p.write_bytes(b''.join(parts));return {'RemovedAncillaryChunks':removed,'ExactUnchangedIDAT_SHA256':hashlib.sha256(b''.join(idat)).hexdigest()}
bpy.ops.wm.read_factory_settings(use_empty=True);sc=bpy.context.scene
rawgate=json.loads((R/'reports/RAW_GLTF_GATE.json').read_text());raws={r['key']:r['tiers'][0]for r in rawgate['rows']}
placements=[('LANTERNFISH',(-5.05,0,2.08),-10,6),('DEEPHATCHETFISH',(0,0,2.08),12,3),('VIPERFISH',(5.05,0,2.08),-8,5),('BARRELEYE',(-5.05,0,-2.26),-15,24),('RIBBONFISH',(0,0,-2.26),9,5),('SUNFISH',(5.05,0,-2.26),-7,1)]
rows=[]
for sp,pos,yaw,roll in placements:
 s=SPEC[sp];key=s['key'];p=R/'models'/key/(key+'.glb');assert sha(p)==raws[key]['sha256']
 before=set(sc.objects);bpy.ops.import_scene.gltf(filepath=str(p));new=set(sc.objects)-before;sc.frame_set(1);bpy.context.view_layer.update();v=points(new);assert v
 m=Matrix.Rotation(math.radians(roll),4,'X')@Matrix.Rotation(math.radians(yaw),4,'Z')
 q=[m@x for x in v];lo,hi=bounds(q);center=Vector(tuple((a+b)*.5 for a,b in zip(lo,hi)));scale=min(4.34/(hi[0]-lo[0]),3.46/(hi[2]-lo[2]))
 T=Matrix.Translation(Vector(pos)-center*scale)@Matrix.Scale(scale,4)@m
 g=bpy.data.objects.new('ActualModel_'+key,None);sc.collection.objects.link(g);g.matrix_world=T
 tops=[o for o in new if o.parent not in new];world={o:o.matrix_world.copy()for o in tops}
 for o in tops:o.parent=g;o.matrix_parent_inverse=Matrix.Identity(4);o.matrix_basis=world[o]
 bpy.context.view_layer.update();worldpoints=points(new);bb=bounds(worldpoints);assert max(abs((bb[0][0]+bb[1][0])*.5-pos[0]),abs((bb[0][2]+bb[1][2])*.5-pos[2]))<.00015
 rows.append({'SpeciesVisualKey':key,'DisplayName':s['display'],'ScientificName':s['scientific'],'ActualRawRelativePath':str(p.relative_to(R)),'ActualRawSHA256':sha(p),'ActualNearTriangles':raws[key]['triangles'],'ActualEvaluatedPoseVertices':len(v),'ActualUniformInspectionScale':scale,'ActualModelTransformMatrixBlender':[float(a)for rr in g.matrix_world for a in rr],'ActualOriginalEvaluatedBounds':bounds(v),'ActualWorldInspectionBounds':bb})
 print('ACTUAL CONTACT SOURCE',key,len(v),round(scale,5),flush=True)
for i,a in enumerate(rows):
 for b in rows[i+1:]:
  u,v=a['ActualWorldInspectionBounds'],b['ActualWorldInspectionBounds'];assert any(u[1][k]<v[0][k]or v[1][k]<u[0][k]for k in (0,2)),(a,b,'contact overlap')
sc.render.engine='CYCLES';sc.cycles.samples=17;sc.cycles.use_adaptive_sampling=True;sc.cycles.adaptive_threshold=.10;sc.cycles.use_denoising=False;sc.cycles.transparent_max_bounces=12;sc.cycles.max_bounces=6;sc.cycles.diffuse_bounces=2;sc.cycles.glossy_bounces=2
sc.render.resolution_x=1650;sc.render.resolution_y=1020;sc.render.resolution_percentage=100;sc.render.image_settings.file_format='PNG'
sc.world=bpy.data.worlds.new('Deep Pelagic Presentation');sc.world.use_nodes=True;n=sc.world.node_tree.nodes.get('Background');n.inputs[0].default_value=(.022,.055,.086,1);n.inputs[1].default_value=.56
sc.view_settings.view_transform='AgX';sc.view_settings.look='AgX - Medium High Contrast';sc.view_settings.exposure=.08
def area(name,pos,color,energy,size,target):
 d=bpy.data.lights.new(name,'AREA');d.energy=energy;d.color=color;d.shape='DISK';d.size=size
 o=bpy.data.objects.new(name,d);sc.collection.objects.link(o);o.location=pos;o.rotation_euler=(Vector(target)-o.location).to_track_quat('-Z','Y').to_euler()
area('Broad Natural Key',(-5,-8,7),(1,.94,.81),2400,9,(0,0,0));area('Blue Water Rim',(2,5,7),(.68,.85,1),2800,8,(0,0,0));area('Soft Readable Underwater Fill',(5,-7,-3),(.86,.94,1),1550,10,(0,0,0));area('Small Eye Highlight',(0,-7,4),(1,1,1),720,5,(0,0,0))
d=bpy.data.cameras.new('Actual Six Fish Contact Camera');cam=bpy.data.objects.new('Actual Six Fish Contact Camera',d);sc.collection.objects.link(cam);sc.camera=cam;cam.location=(0,-36,-.10);cam.rotation_euler=(Vector((0,0,-.10))-cam.location).to_track_quat('-Z','Y').to_euler();d.type='ORTHO';d.ortho_scale=15.50
sc.frame_set(1);bpy.context.view_layer.update()
from bpy_extras.object_utils import world_to_camera_view
for row in rows:
 lo,hi=row['ActualWorldInspectionBounds'];q=[world_to_camera_view(sc,cam,Vector((x,y,z)))for x in (lo[0],hi[0])for y in (lo[1],hi[1])for z in (lo[2],hi[2])]
 bb=[int(min(x.x for x in q)*1650),int((1-max(x.y for x in q))*1020),int(max(x.x for x in q)*1650),int((1-min(x.y for x in q))*1020)]
 assert bb[0]>=8 and bb[1]>=8 and bb[2]<=1642 and bb[3]<=1012,(row['DisplayName'],bb);row['ActualProjectedBoundingBoxPixels']=bb
 folder=R/'previews';folder.mkdir(exist_ok=True)
out=folder/'DeepWaterSix_ActualRaw.png';sc.render.filepath=str(out);bpy.ops.render.render(write_still=True);meta=sanitize_png(out)
proof={'SourceOnly':True,'NativeStudioVerified':False,'NoCatalogStatsOrSpawnChange':True,'ActualFreshNearRawModels':rows,'InspectionScaleNotRelativeAnimalSize':True,'RawContactImageRelative':str(out.relative_to(R)),'RawContactImageSHA256':sha(out),'RawPNGMetadata':meta,'CameraActualOrthographicScale':d.ortho_scale,'ActualResolution':[1650,1020]}
(R/'reports/ACTUAL_DEEP_WATER_SIX_CONTACT_SOURCE_PROOF.json').write_text(json.dumps(proof,indent=2)+'\n')
print('ACTUAL DEEP WATER SIX SOURCE CONTACT',sha(out),flush=True)
