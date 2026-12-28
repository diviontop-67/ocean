"""Fresh headless Blender GLB import of every aquarium tank; exact actual
mesh counts/bounds and verified transparent visual materials. Not native."""
from pathlib import Path
import bpy,json,hashlib
P=Path(__file__).resolve().parents[1];D=P/'delivery';allrows={};checks=0
for file in sorted(D.glob('*/*.glb')):
 bpy.ops.wm.read_factory_settings(use_empty=True);bpy.ops.import_scene.gltf(filepath=str(file));bpy.context.view_layer.update()
 proof=json.load(open(file.with_name(file.stem+'_actual_geometry_proof.json')));assert hashlib.sha256(file.read_bytes()).hexdigest()==proof['GLBSHA256']
 meshes=[o for o in bpy.context.scene.objects if o.type=='MESH'];verts=[];counts=[];materialRows={}
 for o in meshes:
  o.data.calc_loop_triangles();count=len(o.data.loop_triangles);assert count<20000;counts.append(count);verts.extend(o.matrix_world@v.co for v in o.data.vertices)
  for m in o.data.materials:
   if m.name.startswith(('Glass','Water')):
    bs=m.node_tree.nodes.get('Principled BSDF');a=float(bs.inputs['Alpha'].default_value);assert .09<=a<=.22,(file,m.name,a);materialRows[m.name]=a
 assert sum(counts)==proof['ActualTriangleChecks']and max(counts)==proof['MaximumIndividualImportedTriangles']
 lo=[min(v[i]for v in verts)for i in range(3)];hi=[max(v[i]for v in verts)for i in range(3)];err=max(abs(a-b)for q,r in zip([lo,hi],proof['ActualBoundsBlender'])for a,b in zip(q,r));assert err<.00005
 root=[o for o in bpy.context.scene.objects if o.parent is None];assert len(root)==1 and root[0].name.startswith('AquariumTank_')and root[0].matrix_world.translation.length<.00002
 assert len(materialRows)==2 and not any(o.name in ('FishBounds','Interact','WaterTypePlaque')for o in bpy.context.scene.objects)
 row={'Status':'PASS','GLBSHA256':proof['GLBSHA256'],'ActualReimportTriangles':sum(counts),'ActualMaxIndividualTriangles':max(counts),'NativeImportNotVerified':True,'ExactBoundsMaxDelta':err,'ActualTransparentGlassWaterAlpha':materialRows,'ActualRootOrigin':list(root[0].matrix_world.translation)}
 file.with_name(file.stem+'_fresh_reimport.json').write_text(json.dumps(row,indent=2)+'\n');allrows[file.stem]=row;checks+=len(verts)+sum(counts);print('FRESH_REIMPORT_PASS',file.stem,sum(counts),err,flush=True)
assert len(allrows)==12
(D/'ALL_TANK_FRESH_REIMPORT_PROOF.json').write_text(json.dumps({'TotalActualVertexTriangleChecks':checks,'Variants':allrows,'NativeVerified':False},indent=2)+'\n')
print('ALL_TANKS_FRESH_PASS',checks,flush=True)
