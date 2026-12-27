"""Fresh Blender imports, actual mesh and transformed bounds. No Studio claim."""
from pathlib import Path
import bpy,json,math
from mathutils import Vector
ROOT=Path(__file__).resolve().parents[1];M=ROOT/'models';raw=json.loads((ROOT/'architecture_binary_report.json').read_text())['Models'];out={}
for p in sorted(M.glob('*.glb')):
 bpy.ops.object.select_all(action='SELECT');bpy.ops.object.delete(use_global=False)
 bpy.ops.import_scene.gltf(filepath=str(p));obs=[o for o in bpy.context.scene.objects if o.type=='MESH'];pts=[];tris=0;maxmesh=0
 for o in obs:
  o.data.calc_loop_triangles();t=len(o.data.loop_triangles);tris+=t;maxmesh=max(maxmesh,t);assert 0<t<20000
  pts.extend(o.matrix_world@v.co for v in o.data.vertices)
 # Blender Z-up -> glTF Y-up.
 converted=[(v.x,v.z,-v.y)for v in pts];lo=[min(v[i]for v in converted)for i in range(3)];hi=[max(v[i]for v in converted)for i in range(3)];r=raw[p.stem]
 delta=max(abs(a-b)for a,b in zip(lo+hi,r['Minimum']+r['Maximum']));assert delta<.0001 and tris==r['Triangles'],(p,delta,tris,r['Triangles'])
 out[p.stem]={'Triangles':tris,'MaxMeshTriangles':maxmesh,'MeshCount':len(obs),'MaximumBoundDeviationStuds':delta,'BlenderVersion':bpy.app.version_string}
 print('REIMPORT_PASS',p.stem,tris,delta,flush=True)
assert len(out)==14
(ROOT/'architecture_reimport_report.json').write_text(json.dumps(out,indent=2)+'\n')
