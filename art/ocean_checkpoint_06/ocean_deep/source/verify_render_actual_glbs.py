import bpy,math,json,hashlib,sys,os
from pathlib import Path
ROOT=Path(__file__).resolve().parent.parent;sys.path.insert(0,str(ROOT/'source'))
from build_majestic_landmarks import clean,render
rows=[]
for glb in sorted((ROOT/'models').glob('*.glb')):
 if os.environ.get('MODEL_FILTER') and os.environ['MODEL_FILTER'] not in glb.name:continue
 clean();bpy.ops.import_scene.gltf(filepath=str(glb))
 leaves=[o for o in bpy.context.scene.objects if o.type=='MESH'];verts=[o.matrix_world@v.co for o in leaves for v in o.data.vertices]
 bounds=[[min(v[i] for v in verts),max(v[i] for v in verts)] for i in range(3)]
 by=[]
 for ob in leaves:
  ob.data.calc_loop_triangles();count=len(ob.data.loop_triangles);assert count<20000
  by.append(dict(mesh=ob.name,triangles=count))
 old=json.loads((ROOT/'reports'/(glb.stem+'.json')).read_bytes());assert all(abs(bounds[i][j]-old['BoundsBlender'][i][j])<.0002 for i in range(3) for j in range(2))
 assert sum(x['triangles'] for x in by)==old['TotalTriangles']
 radius=max(math.hypot(v.x,v.y) for v in verts)
 limit=18 if glb.name.startswith('Landmark_') else 8.2 if glb.name.startswith('Habitat_Brine') else 12 if glb.name.startswith('Terrain_Pillow') else 14.5
 assert radius<limit,(glb.name,radius,limit)
 assert abs(bounds[2][0])<.001
 rows.append(dict(file=glb.name,sha256=hashlib.sha256(glb.read_bytes()).hexdigest(),bytes=glb.stat().st_size,actualBoundsBlender=bounds,actualRobloxBounds=[bounds[0],bounds[2],[-bounds[1][1],-bounds[1][0]]],actualHorizontalVertexRadius=radius,importedMeshCount=len(leaves),maxTriangles=max(x['triangles'] for x in by),totalTriangles=sum(x['triangles'] for x in by),meshTriangles=by,NativeVerified=False))
 if not glb.stem.endswith('_LOD1') and os.environ.get('RENDER_LANDMARKS','1')!='0':render(glb.stem,bounds)
(ROOT/'reports'/('FRESH_GLTF_IMPORT_PROOF_'+os.environ.get('MODEL_FILTER','All')+'.json')).write_text(json.dumps(dict(scope='Actual fresh Blender GLB reimport; no Roblox native test, no collision authority',models=rows),indent=2)+'\n')
print('PASS exact bounds, triangle count, radius, origin:',len(rows))
