"""Separate source-scale art comparison ONLY: actual certified raw Crown at
installed scale 1.5 and actual approved KRAKEN neutral raw GLB at scale 1.
This is not an in-world placement or native gameplay view."""
import bpy,math,json,hashlib,sys
from pathlib import Path
from mathutils import Matrix,Vector
P=Path(__file__).resolve().parent;O=P.parent;A=O.parent;S=bpy.context.scene
bpy.ops.wm.read_factory_settings(use_empty=True);S=bpy.context.scene;S.render.fps=30
raws=[A/'majestic_crystals/models/Habitat_ColossalCrystalCrown_A.glb',A/'submarine_fleet_stylized/delivery/KRAKEN_04/KRAKEN_04.glb'];sha=lambda p:hashlib.sha256(p.read_bytes()).hexdigest();assert [sha(p)for p in raws]==['cdecf56083e25aabd2d4cb25fd13903d026bc23bff24a7dfa46b1563eb988c96','6983404a9d0f19e0e7cee396d4e531f260e55d0abf4ee353a44e9b4763e68aa9']
bb=[];actual=[]
for i,path in enumerate(raws):
 before=set(bpy.data.objects);bpy.ops.import_scene.gltf(filepath=str(path));objs=[o for o in bpy.data.objects if o not in before]
 S.frame_set(1);bpy.context.view_layer.update();dg=bpy.context.evaluated_depsgraph_get();scale=1.5 if i==0 else 1.;mat=Matrix.Translation(Vector((-13,0,0)if i==0 else(12,0,4.9)))@Matrix.Rotation(math.radians(-15 if i==0 else -14),4,'Z')@Matrix.Scale(scale,4)
 data=[];verts=[];c=0;largest=0
 for o in objs:
  if o.type!='MESH':continue
  e=o.evaluated_get(dg);m=bpy.data.meshes.new_from_object(e,preserve_all_data_layers=True,depsgraph=dg);m.calc_loop_triangles();n=len(m.loop_triangles);assert n<20000;c+=n;largest=max(largest,n);tr=mat@e.matrix_world;verts.extend(tr@v.co for v in m.vertices);data.append((m,tr,o.name))
 for o in objs:bpy.data.objects.remove(o,do_unlink=True)
 for m,tr,name in data:
  q=bpy.data.objects.new('ExactSourceScaleArt__'+name,m);S.collection.objects.link(q);q.matrix_world=tr
 lo=[min(v[k]for v in verts)for k in range(3)];hi=[max(v[k]for v in verts)for k in range(3)];actual.append({'RawGLBSHA256':sha(path),'Scale':scale,'RawFile':str(path),'ActualWorldBounds':[lo,hi],'ActualMeshLeaves':len(data),'Triangles':c,'MaxMeshTriangles':largest,'DisplayTransform':list(mat[0])+list(mat[1])+list(mat[2])+list(mat[3])});bb.extend(verts);print('Actual source scale model',path,lo,hi,len(data),c,flush=True)
assert 47.2<actual[0]['ActualWorldBounds'][1][2]<47.35 and actual[0]['Triangles']==1342 and actual[1]['Triangles']==23014
# Minimal ground plane has no relation to the game terrain. Clear scale reading,
# neutral backdrop and actual stylized art materials; no invented objects.
bpy.ops.mesh.primitive_plane_add(size=200,location=(0,0,-.16));ground=bpy.context.object;ma=bpy.data.materials.new('Comparison Studio Floor');ma.diffuse_color=(.024,.058,.091,1);ma.use_nodes=True;bs=ma.node_tree.nodes.get('Principled BSDF');bs.inputs['Base Color'].default_value=ma.diffuse_color;bs.inputs['Roughness'].default_value=.83;ground.data.materials.append(ma)
S.world=bpy.data.worlds.new('Source Art Comparison');S.world.use_nodes=True;bg=S.world.node_tree.nodes.get('Background');bg.inputs['Color'].default_value=(.21,.39,.57,1);bg.inputs['Strength'].default_value=.37
def light(name,loc,at,energy,color,size):
 d=bpy.data.lights.new(name,'AREA');d.energy=energy;d.color=color;d.shape='DISK';d.size=size;o=bpy.data.objects.new(name,d);S.collection.objects.link(o);o.location=loc;o.rotation_euler=(Vector(at)-o.location).to_track_quat('-Z','Y').to_euler()
light('Studio soft key',(28,-30,55),(0,0,18),42500,(.78,.89,1),32);light('Studio warm fill',(-25,-16,28),(0,0,15),18000,(1,.85,.69),24);light('Studio cyan rim',(-21,20,42),(-6,0,17),35000,(.32,.72,1),23)
d=bpy.data.cameras.new('Orthogonal true source scale');cam=bpy.data.objects.new('Orthogonal true source scale',d);S.collection.objects.link(cam);cam.location=(19,-90,34);rot=(Vector((0,0,22))-cam.location).to_track_quat('-Z','Y');cam.rotation_euler=rot.to_euler();right=rot@Vector((1,0,0));up=rot@Vector((0,1,0));xs=[(v-cam.location).dot(right)for v in bb];ys=[(v-cam.location).dot(up)for v in bb];cam.location+=right*(max(xs)+min(xs))*.5+up*(max(ys)+min(ys))*.5;d.type='ORTHO';d.ortho_scale=max(max(xs)-min(xs),(max(ys)-min(ys))*1.45)*1.14;S.camera=cam
S.use_nodes=True;n=S.node_tree.nodes;n.clear();a=n.new('CompositorNodeRLayers');g=n.new('CompositorNodeGlare');g.glare_type='FOG_GLOW';g.threshold=.8;g.quality='HIGH';o=n.new('CompositorNodeComposite');S.node_tree.links.new(a.outputs['Image'],g.inputs['Image']);S.node_tree.links.new(g.outputs['Image'],o.inputs['Image']);S.render.engine='CYCLES';S.cycles.samples=26;S.cycles.adaptive_threshold=.04;S.cycles.use_denoising=False;S.cycles.max_bounces=4;S.view_settings.view_transform='AgX';S.view_settings.look='AgX - Medium High Contrast';S.view_settings.exposure=.14;S.render.resolution_x=1152;S.render.resolution_y=800;S.render.resolution_percentage=100;S.render.image_settings.file_format='PNG';S.render.filepath=str(O/'preview'/'ColossalCrystal_Actual_Orthographic_SourceScale_Comparison.png');bpy.ops.render.render(write_still=True);p=Path(S.render.filepath);(O/'exports'/'ColossalCrystalActualSeparateScaleComparisonProof.json').write_text(json.dumps({'ActualExactModelRows':actual,'CrystalInstalledScale':1.5,'CrystalActualInstalledHeightStuds':47.28000068664551,'KRAKENScale':1.0,'KRAKENActualCanonicalRuntimeBody':[12,8,20],'ImagePath':str(p),'ImageSHA256':sha(p),'ActualOrthographicSourceModelScaleComparisonOnly':True,'NativeVerified':False,'NotWorldPlacement':True,'Dimensions':[1152,800]},indent=2));print('ACTUAL SEPARATE SCALE COMPARISON',p,sha(p),flush=True)
