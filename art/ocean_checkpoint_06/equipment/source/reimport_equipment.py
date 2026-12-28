"""Fresh actual Blender GLB reimport of decorative cosmetic rig only."""
import bpy,sys,json,math
from pathlib import Path
from mathutils import Matrix
p=Path(sys.argv[sys.argv.index('--')+1]);d=json.loads(p.with_name(p.stem+'_manifest.json').read_text());proof=json.loads(p.with_name(p.stem+'_verification.json').read_text())
bpy.ops.wm.read_factory_settings(use_empty=True);bpy.context.scene.render.fps=30;bpy.context.scene.render.fps_base=1
bpy.ops.import_scene.gltf(filepath=str(p));root=bpy.data.objects['ModuleRoot'];nodes={o.name:o for o in[root]+list(root.children_recursive)};assert set(nodes)==set(d['rigNodes'])
scene=bpy.context.scene;f0=min(fc.keyframe_points[0].co.x for a in bpy.data.actions for fc in a.fcurves if len(fc.keyframe_points))
def setframe(f):scene.frame_set(math.floor(f),subframe=f-math.floor(f));bpy.context.view_layer.update()
M=Matrix(((0,-1,0),(0,0,1),(-1,0,0)));MI=M.transposed()
def rt(m):
 r=M@m.to_quaternion().to_matrix()@MI;t=M@m.translation;return [*t,*r[0],*r[1],*r[2]]
setframe(f0);total=0;maximum=0;err=0;cnt=0
for n,o in nodes.items():
 row=d['rigNodes'][n];assert row['parent']==(o.parent.name if o.parent else None)
 if o.type=='MESH':
  o.data.calc_loop_triangles();t=len(o.data.loop_triangles);total+=t;maximum=max(maximum,t);cnt+=1;assert o.data.uv_layers.active
 e=max(abs(a-b)for a,b in zip(rt(root.matrix_world.inverted()@o.matrix_world),row['rootCFrame']));err=max(err,e);assert e<.0003
assert total==proof['triangles']and maximum==proof['largestMeshTriangles']and cnt==proof['meshLeaves']
cliperr=0
for i in range(36):
 setframe(f0+i)
 for n,rows in d['animationSamples30Hz'].items():
  e=max(abs(a-b)for a,b in zip(rt(nodes[n].matrix_local),rows[i]));cliperr=max(cliperr,e);assert e<.0003,(n,i,e)
out={'status':'PASS','actualNodes':len(nodes),'actualTriangles':total,'largestMeshTriangles':maximum,'meshLeaves':cnt,'actualFirstKeyFrame':f0,'maxIdleRootError':err,'max36FrameSampleError':cliperr,'nativeImportPending':True}
p.with_name(p.stem+'_reimport.json').write_text(json.dumps(out,indent=2));print(json.dumps(out))
