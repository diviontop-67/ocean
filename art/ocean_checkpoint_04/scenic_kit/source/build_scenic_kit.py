"""Original terrain-side low-poly ruin modules. No external art; local
ground pivot at origin, GLB native Y-up, one unit=one stud. Visual stone
assemblies and separate per-piece measured convex candidates, never active."""
import bpy,bmesh,math,random,json,sys,hashlib
from pathlib import Path
from mathutils import Vector
from mathutils.bvhtree import BVHTree
OUT=Path(__file__).resolve().parent.parent
M=OUT/'models';R=OUT/'reports';P=OUT/'previews';M.mkdir(exist_ok=True);R.mkdir(exist_ok=True);P.mkdir(exist_ok=True)
NAMES=('Terrain_Scenic_SteppedPavement_A','Terrain_Scenic_CollapsedWall_A','Terrain_Scenic_FoundationPlinths_A')
def mat(name,color):
 m=bpy.data.materials.new(name);m.diffuse_color=(*color,1);m.use_nodes=True
 n=m.node_tree.nodes.get('Principled BSDF');n.inputs['Base Color'].default_value=(*color,1);n.inputs['Roughness'].default_value=.92
 return m
def init():
 bpy.ops.object.select_all(action='SELECT');bpy.ops.object.delete(use_global=False)
 for m in list(bpy.data.materials):
  if not m.users:bpy.data.materials.remove(m)
 return [mat(n,c) for n,c in [('Old_sandstone_warm_top',(.56,.45,.30)),('Soft_weathered_limestone',(.43,.41,.32)),('Dark_eroded_bedrock',(.12,.19,.225)),('Muted_blue_stone',(.19,.27,.29)),('Warm_old_mortar',(.29,.27,.21)),('Weathered_ochre_relief',(.47,.34,.16))]]
def block(name,x,y,z,w,d,h,a=0,seed=0,theme=0,tiny=False,shape='Chipped'):
 return {'Name':name,'X':x,'Y':y,'Z':z,'W':w,'D':d,'H':h,'Angle':a,'Seed':seed,'Theme':theme,'Tiny':tiny,'Shape':shape}
def pavement():
 Q=[]
 # Intact entrance and broad stepped path, interrupted with missing corner.
 for i,(yy,zz) in enumerate(((-3.0,0),(-1.55,.38),(-.05,.76),(1.46,1.14))):
  # Hand-varied fitted spans, not rows of identical rectangular tiles.
  # One row carries a broad original carved slab, one a broken split slab,
  # and one has a missing side. The original low stairs remain legible.
  if i==0: spans=[(-3.1,1.53),(-1.35,1.7),(.64,2.10),(2.92,1.94)]
  elif i==1:spans=[(-3.05,1.65),(-.78,2.72),(1.8,1.58)]
  elif i==2:spans=[(-3.03,1.72),(-.96,2.28),(1.10,1.27),(3.0,1.85)]
  else:spans=[(-1.70,2.3),(.52,1.6),(2.72,1.89)]
  for j,(xx,w0) in enumerate(spans):
   rng=random.Random(100+i*10+j)
   Q.append(block(f'Paved_Step_{i}_{j}',xx+rng.uniform(-.07,.07),yy+rng.uniform(-.10,.10),zz,w0,1.37+rng.uniform(-.13,.15),.38+rng.uniform(-.035,.025),rng.uniform(-5,5),100+i*10+j,(i+2*j)%3,shape='Slab'))
 # Every raised stone gets its own true broad buried support course.
 # Avoid modern floating "stepping platforms"; dark connected masonry
 # underlies the ancient pavement with no air gap above the seabed.
 for j,(x,w0,a0) in enumerate(((-2.74,2.4,-7),(-.22,1.9,4),(1.78,1.59,-4))):
  Q.append(block(f'Landing_{j}',x,3.0,1.14,w0,1.42,.39,a0,250+j,j%3,shape='Slab'))
 for q in list(Q):
  if q['Z']>.05:
   Q.append(block('BuriedRiser_'+q['Name'],q['X'],q['Y'],0,q['W']*.90,q['D']*.93,q['Z']+.045,q['Angle'],q['Seed']+800,2,shape='Block'))
 # Low fallen border stones and tiny erosion fragments with deliberate gaps.
 Q.extend([block('BrokenBorderWest',-4.15,-.4,.01,.65,2.55,.58,-7,290,2),block('BorderEast',3.95,1.55,.01,.65,2.1,.55,8,291,3),
           block('FallenSlab',-3.6,3.4,.02,1.25,1.65,.30,-25,292,0)])
 for i,(x,y) in enumerate(((-4.3,2.7),(-2.3,4.0),(2.2,-3.9),(3.5,-2.7),(4.3,.2),(-3.7,-3.8))):
  Q.append(block(f'ErosionChip_{i}',x,y,.01,.35+.04*i,.35,.13,17*i,310+i,1,True))
 return Q
def wall():
 Q=[]
 # Curved retaining wall with genuine missing bays and uneven authored
 # surviving courses, not an evenly cut rectangle or fake passage.
 rows=[(-3.85,-.82,2,22),(-2.05,-.02,3,19),(-.15,.40,2,4),(1.85,.14,1,-16),(3.58,-.72,2,-28)]
 for j,(x,y,num,a) in enumerate(rows):
  Q.append(block(f'BuriedFoot_{j}',x,y,0,2.05,1.3,.45,a,400+j,2))
  for k in range(num):
   # real stagger and varying surviving tops, complementary hues.
   ww=1.72 if k%2==0 else 1.8
   Q.append(block(f'WallCourse_{j}_{k}',x+(.12 if k%2 else -.07),y+(.03*k),.42+.80*k,ww,1.04,.83,a+(k%2)*3,450+j*11+k,(j+k)%3,shape='Block'))
 # Broken wall cap and uneven fractured fallen blocks in front.
 Q.extend([block('SurvivingCapLeft',-2.13,-.03,2.79,1.95,1.22,.35,18,520,0,shape='Slab'),
           block('CollapsedLintel',1.9,-2.33,.01,2.3,.8,.58,-39,521,2),
           block('FallenAshlarWest',-3.14,-2.30,.04,1.18,.94,.79,-42,522,3),
           block('FallenAshlarEast',3.92,-1.93,.04,1.03,1.15,.56,26,523,1),
           block('SlumpedCap',.62,-1.75,.03,1.35,.88,.30,34,524,0,shape='Slab')])
 for i,(x,y) in enumerate(((-4.7,.2),(-4.0,-2.6),(-.6,-2.7),(2.7,-3.0),(3.4,.6),(1.03,1.8))):
  Q.append(block(f'FallenChip_{i}',x,y,.01,.36+.04*i,.37,.13,19*i,530+i,1,True))
 return Q
def foundation():
 Q=[]
 # One impressive broken pier and a pair of shorter asymmetric plinths.
 # Genuine broad octagonal stone columns with fluted faceted sides.
 for i,(x,y,a,num) in enumerate(((-2.9,.78,18,3),(2.63,1.10,-14,2),(.50,-2.72,31,1))):
  Q.extend([block(f'PlinthBase_{i}',x,y,0,2.56,2.40,.43,a,600+i,2,shape='Slab'),block(f'PlinthStep_{i}',x,y,.41,2.14,1.98,.38,a+2,610+i,1,shape='Slab')])
  for k in range(num):
   Q.append(block(f'BrokenPierSegment_{i}_{k}',x+.09*k,y-.04*k,.76+k*.91,1.65-.12*k,1.56-.08*k,.95,a+k*5,630+i*12+k,(i+k)%2,shape='Pier'))
  if i==1:
   Q.append(block('RemainingPierCap',x+.07,y,2.57,1.90,1.86,.34,a+1,668,0,shape='Slab'))
 # Fallen relief frieze on ground, distinctive shallow actual relief.
 Q.extend([block('FallenFrieze',-.52,-.38,.025,2.8,.82,.42,-24,670,3,shape='Slab'),
           block('DetachedPlinthEdge',-3.5,-1.28,.01,1.35,.65,.34,-20,671,1),
           block('CollapsedCapStone',2.94,-1.0,.04,1.7,1.40,.51,36,672,0,shape='Slab'),
           block('FoundationalRemnant',.16,2.82,.025,1.58,1.13,.50,9,673,2)])
 for i,(x,y) in enumerate(((-4.2,.2),(-3.4,-2.4),(-.6,-3.7),(2.5,-2.3),(4.0,.3),(1.6,3.0))):
  Q.append(block(f'BrokenChip_{i}',x,y,.01,.33+.05*i,.37,.13,19*i,680+i,1,True))
 return Q
BUILD=(pavement,wall,foundation)
def create_stone(row,lod,mats):
 rng=random.Random(row['Seed'])
 w,d,h=row['W'],row['D'],row['H'];a=math.radians(row['Angle'])
 pier=row['Shape']=='Pier';slab=row['Shape']=='Slab'
 if pier:
  poly=[(math.cos(math.tau*i/8),math.sin(math.tau*i/8)) for i in range(8)]
 else:
  ch=[rng.uniform(.10,.38 if slab else .30) for _ in range(8)]
  poly=[(-1+ch[0],-1),(1-ch[1],-1),(1,-1+ch[2]),(1,1-ch[3]),(1-ch[4],1),(-1+ch[5],1),(-1,1-ch[6]),(-1,-1+ch[7])]
 poly=[(x*rng.uniform(.94,1.04),y*rng.uniform(.94,1.04)) for x,y in poly]
 tops=[rng.uniform(-.065,.035)*min(h,1) for _ in poly]
 # Distinct low bevel profile on near. Far retains same primary corners,
 # ground and max bounds, merges the micro lower bevel, simplifies.
 profile=((0,.93),(.09,1),(.78,.985),(1,.88)) if not lod else ((0,.93),(.78,1),(1,.88))
 coords=[]
 for i,(z,r) in enumerate(profile):
  for j,(x0,y0) in enumerate(poly):
   x=x0*w*.5*r;y=y0*d*.5*r
   vx=row['X']+x*math.cos(a)-y*math.sin(a);vy=row['Y']+x*math.sin(a)+y*math.cos(a)
   vz=row['Z']+z*h+(tops[j] if i==len(profile)-1 else 0)
   coords.append((vx,vy,vz))
 k=len(poly);faces=[tuple(reversed(range(k)))]
 for i in range(len(profile)-1):
  for j in range(k):j2=(j+1)%k;faces.append((i*k+j,i*k+j2,(i+1)*k+j2,(i+1)*k+j))
 start=(len(profile)-1)*k;faces.append(tuple(start+i for i in range(k)))
 mesh=bpy.data.meshes.new(row['Name']+('_Far' if lod else '_Near'));mesh.from_pydata(coords,[],faces);mesh.update()
 bm=bmesh.new();bm.from_mesh(mesh);bmesh.ops.recalc_face_normals(bm,faces=list(bm.faces));bm.to_mesh(mesh);bm.free()
 ob=bpy.data.objects.new(row['Name'],mesh);bpy.context.collection.objects.link(ob)
 for m in mats:mesh.materials.append(m)
 side=(2,3,4)[row['Theme']%3]
 top=(0,1,4)[row['Theme']%3]
 for p in mesh.polygons:
  nz=p.normal.z
  p.material_index=top if nz>.75 else (4 if nz>.35 else side)
  p.use_smooth=False
 uv=mesh.uv_layers.new(name='RuinsPlanarUv')
 for poly0 in mesh.polygons:
  axis=max(range(3),key=lambda i:abs(poly0.normal[i]))
  aa,bb=[i for i in range(3) if i!=axis]
  for i in poly0.loop_indices:
   p=mesh.vertices[mesh.loops[i].vertex_index].co
   uv.data[i].uv=(p[aa]*.3,p[bb]*.3)
 return ob
def verify_mesh(o):
 m=o.data;m.calc_loop_triangles();bm=bmesh.new();bm.from_mesh(m)
 assert all(e.is_manifold for e in bm.edges),o.name+' manifold'
 assert all(f.calc_area()>1e-8 for f in bm.faces),o.name+' positive areas'
 vol=bm.calc_volume(signed=True);assert vol>0,o.name+' outward closed volume'
 bm.free();assert len(m.loop_triangles)<20000
 return len(m.loop_triangles),vol
def convex(o,owner):
 coords=[v.co.copy() for v in o.data.vertices]
 bm=bmesh.new()
 for v in coords:bm.verts.new(v)
 bm.verts.ensure_lookup_table();ret=bmesh.ops.convex_hull(bm,input=list(bm.verts),use_existing_faces=False)
 # Remove leftover interior points only when isolated.
 for v in list(bm.verts):
  if not v.link_edges:bm.verts.remove(v)
 bmesh.ops.triangulate(bm,faces=list(bm.faces));bmesh.ops.recalc_face_normals(bm,faces=list(bm.faces));m=bpy.data.meshes.new(o.name+'_Convex');bm.to_mesh(m);bm.free();m.update()
 p=bpy.data.objects.new(owner+'__Collision_'+o.name,m);bpy.context.collection.objects.link(p);tri,vol=verify_mesh(p)
 source=BVHTree.FromPolygons([v.co for v in o.data.vertices],[list(f.vertices) for f in o.data.polygons])
 maxOutside=0
 for f in m.polygons:
  for sample in [f.center,*[(m.vertices[e[0]].co+m.vertices[e[1]].co)*.5 for e in f.edge_keys]]:
   close=source.find_nearest(sample)
   if close and close[0] is not None:maxOutside=max(maxOutside,close[3])
 # Exact convex hull support every near stone vertex; facet plane check.
 worst=max((max((v.co-m.vertices[f.vertices[0]].co).dot(f.normal) for f in m.polygons) for v in o.data.vertices),default=0)
 # 0.001 stud finite triangle/support tolerance (native float mesh), not a broad collider.
 assert worst<.001 and maxOutside<.20,(owner,o.name,worst,maxOutside)
 return p,{'Name':p.name,'NearStone':o.name,'Triangles':tri,'Volume':vol,'MaxSourceVertexPlaneViolation':max(0,worst),'MaxHullSurfaceNearestNear':maxOutside,'BoundsBlender':bounds([p])}
def bounds(obs):
 vertices=[o.matrix_world@v.co for o in obs for v in o.data.vertices]
 return [[round(min(v[i] for v in vertices),6) for i in range(3)],[round(max(v[i] for v in vertices),6) for i in range(3)]]
def export(obs,path):
 bpy.ops.object.select_all(action='DESELECT')
 for o in obs:o.hide_viewport=False;o.hide_render=False;o.select_set(True)
 bpy.context.view_layer.objects.active=obs[0]
 bpy.ops.export_scene.gltf(filepath=str(path),export_format='GLB',use_selection=True,export_texcoords=True,export_normals=True,export_materials='EXPORT',export_yup=True,export_apply=False)
 bpy.ops.object.select_all(action='DESELECT')
def build_family(index,lod):
 bpy.ops.wm.read_factory_settings(use_empty=True);mats=init();name=NAMES[index];suffix='_LOD1' if lod else ''
 rows=BUILD[index]();stones=[];proxies=[];proxy_data=[];omitted=[]
 for row in rows:
  if lod and row['Tiny']:omitted.append(row['Name']);continue
  o=create_stone(row,lod,mats);verify_mesh(o);stones.append(o)
  if not lod and not row['Tiny']:
   p,q=convex(o,name);proxies.append(p);proxy_data.append(q)
  if row['Tiny']:assert row['Z']+row['H']+.05<=.25
 # Verify actual source mesh contact of every raised structural stone.
 # Upward overlapping stones count as support only if hit close to the
 # authored base; we never silently keep a floating pavement slab.
 byName={o.name:o for o in stones};supports={};supportMaxGap=0
 for row in rows:
  if row['Z']<=.05 or row['Name'] not in byName:continue
  pos=Vector((row['X'],row['Y'],row['Z']+.18))
  candidates=[]
  for o in stones:
   if o.name==row['Name']:continue
   coords=[v.co for v in o.data.vertices]
   if min(v.z for v in coords)>=row['Z']-.01:continue
   bvh=BVHTree.FromPolygons(coords,[tuple(f.vertices) for f in o.data.polygons])
   hit=bvh.ray_cast(pos,Vector((0,0,-1)),row['Z']+.25)
   if hit[0] is not None:candidates.append(hit[0].z)
  assert candidates,(name,row['Name'],'unsupported raised stone')
  gap=max(0,row['Z']-max(candidates));assert gap<.15,(name,row['Name'],gap)
  supports[row['Name']]=gap;supportMaxGap=max(supportMaxGap,gap)
 b=bounds(stones);r=max(math.hypot((o.matrix_world@v.co).x,(o.matrix_world@v.co).y) for o in stones for v in o.data.vertices)
 # Join actual visual components, retain separate editable source stone pieces
 # in independent saved master if user needs further art revisions.
 # Deliver one efficient visual mesh, a source .blend and separate candidate.
 path=M/(name+suffix+'.glb')
 # actual original editable multiobject master, hidden unapproved collider group.
 for o in proxies:o.hide_render=True;o.hide_viewport=True
 bpy.ops.wm.save_as_mainfile(filepath=str(M/(name+suffix+'.blend')))
 bpy.ops.object.select_all(action='DESELECT')
 for o in stones:o.select_set(True)
 bpy.context.view_layer.objects.active=stones[0];bpy.ops.object.join()
 ob=bpy.context.object;ob.name=name+suffix;ob.data.name=ob.name+'_Geometry'
 tri,volume=verify_mesh(ob);assert b[0][2]>-.05 and r<7.0
 export([ob],path)
 result={'Key':name,'LOD':1 if lod else 0,'Path':path.name,'Sha256':hashlib.sha256(path.read_bytes()).hexdigest(),'Triangles':tri,'Meshes':1,'SourceClosedStoneComponents':len(stones),'VerifiedRaisedSupportCount':len(supports),'MaxRaisedSupportGapStuds':supportMaxGap,'Volume':volume,'BoundsBlender':b,'HorizontalRadius':r,'OmittedMicroSurfacePieces':omitted,'CollisionStatus':'Proposed authoring only; not active.'}
 if proxies:
  collision=M/(name+'_ProposedCollision.glb');export(proxies,collision)
  result.update({'CollisionPath':collision.name,'CollisionSha256':hashlib.sha256(collision.read_bytes()).hexdigest(),'ConvexCandidateCount':len(proxies),'ConvexCandidates':proxy_data,'NearOnlyVisualMicroPieces':[q['Name'] for q in rows if q['Tiny']]})
 return result
args=sys.argv[sys.argv.index('--')+1:] if '--' in sys.argv else []
idx=int(args[0]) if args else None
data=[]
for i in ([idx] if idx is not None else range(len(NAMES))):
 for l in (False,True):data.append(build_family(i,l))
(R/(f'Kit_{idx}_SourceVerification.json' if idx is not None else 'Kit_SourceVerification.json')).write_text(json.dumps(data,indent=2))
for d in data:print('SCENIC MODEL',d['Key'],d['LOD'],d['Triangles'],'R',d['HorizontalRadius'],'H',d['BoundsBlender'][1][2],flush=True)
