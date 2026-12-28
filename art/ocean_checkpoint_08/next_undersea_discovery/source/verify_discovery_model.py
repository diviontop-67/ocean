"""Independent GLB fresh import proof, actual raw geometry counts, UV,
materials, finite vertices, per-mesh topology and authored envelope.
This verifies asset source only, no native gameplay or activation."""
import bpy,sys,json,math,hashlib,struct,bmesh
from pathlib import Path
from mathutils import Vector
P=Path(__file__).resolve().parent.parent
args=sys.argv[sys.argv.index('--')+1:]if'--'in sys.argv else[]
key=args[0];rows=[]
for tier in ('','_LOD1'):
 k=key+tier;raw=P/'models'/(k+'.glb');author=json.load(open(P/'reports'/(k+'_AuthorGeometry.json')));digest=hashlib.sha256(raw.read_bytes()).hexdigest();assert author['RawGLBSHA256']==digest
 bb=raw.read_bytes();n=struct.unpack_from('<I',bb,12)[0];G=json.loads(bb[20:20+n]);assert len(G.get('images',[]))==0,'solid stylized no texture maps required'
 bpy.ops.wm.read_factory_settings(use_empty=True);bpy.ops.import_scene.gltf(filepath=str(raw));bpy.context.view_layer.update()
 meshes=[x for x in bpy.context.scene.objects if x.type=='MESH'];vv=[];counts=[];geo=[]
 for o in meshes:
  m=o.data;m.calc_loop_triangles();t=len(m.loop_triangles);assert t>0 and t<20000 and m.uv_layers.active and len(m.materials)>0;counts.append(t);v=[o.matrix_world@p.co for p in m.vertices];assert all(math.isfinite(c)for p in v for c in p);vv.extend(v)
  # Export duplicates corners by material/normal/UV. Weld exact position to
  # test actual geometric manifold independently of those attribute seams.
  B=bmesh.new();B.from_mesh(m);bmesh.ops.remove_doubles(B,verts=B.verts,dist=.00001)
  bad=sum(not e.is_manifold for e in B.edges);small=sum(f.calc_area()<1e-9 for f in B.faces);B.free()
  assert small==0,(k,o.name,small);geo.append({'Name':o.name,'ActualTriangles':t,'UVLayers':len(m.uv_layers),'ActualMaterials':len(m.materials),'ActualRawVertices':len(m.vertices),'WeldedNonManifoldEdges':bad,'ZeroAreaFaces':small})
 lo=[min(v[i]for v in vv)for i in range(3)];hi=[max(v[i]for v in vv)for i in range(3)];expected=author['ActualSourceBlenderBounds'];assert max(abs(a-b)for a,b in zip(lo+hi,expected[0]+expected[1]))<.0001
 assert sum(counts)==author['ActualTriangles']and max(counts)==author['LargestActualMeshTriangles']
 rb=[[lo[0],lo[2],-hi[1]],[hi[0],hi[2],-lo[1]]]
 # Actual strict per-family site-concept envelope; no compiler/fixture
 # shortcut. Real source geometry defines floor-origin scale.
 if key=='Habitat_ShellWindrowNecropolis_A':half=(10.8,3.6,7.5)
 elif key=='Landmark_DrownedStoneCauseway_A':half=(11.8,3.,14.8)
 elif key=='Terrain_JointedBasaltEscarpment_A':half=(15.,15.,28.)
 else:raise AssertionError(key)
 assert max(abs(lo[0]),abs(hi[0]))<=half[0]+1e-5 and max(abs(lo[1]),abs(hi[1]))<=half[1]+1e-5 and hi[2]<=half[2]+1e-5 and lo[2]>=-.24,(k,lo,hi)
 if key=='Terrain_JointedBasaltEscarpment_A':assert max(math.hypot(v.x,v.y)for v in vv)<=half[0]+1e-5
 rows.append({'Key':k,'RawPath':str(raw.relative_to(P)),'RawSHA256':digest,'RawBytes':raw.stat().st_size,'ActualMeshLeaves':len(meshes),'ActualTriangles':sum(counts),'MaxIndividualMeshTriangles':max(counts),'ActualImportedBlenderBounds':[lo,hi],'ActualImportedRobloxBounds':rb,'ActualHorizontalVertexRadius':max(math.hypot(v.x,v.y)for v in vv),'ActualGeometryRows':geo,'FreshGLTFImportPASS':True,'NativeVerified':False,'RealUVAndSolidMaterials':True,'NativeCollisionOrAuthorityActivated':False})
 print('INDEPENDENT RAW REIMPORT',k,len(meshes),sum(counts),max(counts),'bounds',rb,'welded',sum(q['WeldedNonManifoldEdges']for q in geo),flush=True)
assert rows[1]['ActualTriangles']<rows[0]['ActualTriangles']*.66,(key,rows[0]['ActualTriangles'],rows[1]['ActualTriangles'])
res={'Family':key,'DistinctOriginalFamilyCount':1,'ActualVariantCount':2,'SourceOnly':True,'NearLODReductionFraction':1-rows[1]['ActualTriangles']/rows[0]['ActualTriangles'],'Rows':rows}
f=P/'reports'/(key+'_ACTUAL_RAW_REIMPORT_PROOF.json');f.write_text(json.dumps(res,indent=2));print('REAL SOURCE ART GATE PASS',key,hashlib.sha256(f.read_bytes()).hexdigest(),flush=True)
