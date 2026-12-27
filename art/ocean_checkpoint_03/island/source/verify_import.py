import bpy,pathlib,json,math, hashlib,bmesh,struct
from mathutils import Vector
from mathutils.bvhtree import BVHTree
base=pathlib.Path(__file__).resolve().parent.parent
manifest=json.loads((base/'ISLAND_ART_MANIFEST.json').read_text())
report={}; errors=[]
for name,row in manifest['Assets'].items():
 f=base/'models'/row['File'];data=f.read_bytes()
 assert hashlib.sha256(data).hexdigest()==row['SHA256']
 magic,ver,total=struct.unpack_from('<4sII',data);assert magic==b'glTF' and ver==2 and total==len(data)
 n,kind=struct.unpack_from('<I4s',data,12);j=json.loads(data[20:20+n]);counts=[]
 for m in j['meshes']:
  counts.append(sum(j['accessors'][p.get('indices',p['attributes']['POSITION'])]['count']//3 for p in m['primitives']))
 assert sum(counts)==row['Triangles'] and max(counts)<20000 and not j.get('images')
 bpy.ops.object.select_all(action='SELECT');bpy.ops.object.delete(use_global=False)
 bpy.ops.import_scene.gltf(filepath=str(f));objects=[o for o in bpy.context.scene.objects if o.type=='MESH'];bpy.context.view_layer.update()
 allvs=[];tri=0;degenerate=0
 for o in objects:
  o.data.calc_loop_triangles();tri+=len(o.data.loop_triangles)
  allvs.extend([o.matrix_world@v.co for v in o.data.vertices])
  for t in o.data.loop_triangles:
   p,q,r=[o.matrix_world@o.data.vertices[i].co for i in t.vertices]
   if ((q-p).cross(r-p)).length<1e-8:degenerate+=1
 assert tri==row['Triangles']
 assert degenerate==0,(name,degenerate)
 actual=[[min(v[i] for v in allvs) for i in range(3)],[max(v[i] for v in allvs) for i in range(3)]]
 delta=max(abs(x-y) for xx,yy in zip(actual,row['BoundsBlender']) for x,y in zip(xx,yy));assert delta<.002
 report[name]={'sha256':row['SHA256'],'Triangles':tri,'MaxMeshTriangles':max(counts),'ImportedMeshObjects':len(objects),'BoundsBlender':actual,'MaxBoundsDelta':delta,'DegenerateTriangles':degenerate,'TextureImages':0}
 if name=='StormglassIslandBase':
  pts=[(v.x,-v.y) for v in allvs]
  (base/'source'/'land_vertex_points.json').write_text(json.dumps(pts))
  # Check actual Blender imported mesh top along all critical promenade/plot-entry corridors.
  # This is purely a geometry coverage proof; physics remains canonical server proxy.
  verts=[];polys=[]
  for o in objects:
   if 'IslandLand' not in o.name:continue
   start=len(verts);verts += [o.matrix_world@v.co for v in o.data.vertices]
   polys += [tuple(start+i for i in f.vertices) for f in o.data.polygons]
  assert verts and polys
  tree=BVHTree.FromPolygons(verts,polys,all_triangles=False)
  n=0
  for x in range(-124,125,4):
   for y in range(-100,101,4):
    hit,normal,index,dist=tree.ray_cast(Vector((x,y,5)),Vector((0,0,-1)),15)
    assert hit and abs(hit.z)<.005,(x,y,hit)
    n+=1
  report[name]['CoreTopCoverageRays']=n
 print(name,report[name],flush=True)
(base/'ISLAND_ART_REIMPORT_PROOF.json').write_text(json.dumps(report,indent=2)+'\n')
print('PASS 9 exact GLB reimports, no zero area, no image texture maps, max individual <20k')
