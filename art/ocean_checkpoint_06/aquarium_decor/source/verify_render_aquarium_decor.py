"""Independent clean reimport all original decor variants; actual geometry,
GLB and material checks + genuine rendered previews, scene presentation only."""
import bpy,numpy as np, math,struct,json,hashlib,os,sys
from pathlib import Path
from mathutils import Vector
ROOT=Path(__file__).resolve().parents[1]
def sha(p):return hashlib.sha256(p.read_bytes()).hexdigest()
def import_asset(p):
 b=p.read_bytes();assert b[:4]==b'glTF'and struct.unpack_from('<I',b,8)[0]==len(b)
 n=struct.unpack_from('<I',b,12)[0];g=json.loads(b[20:20+n]);assert all('uri'not in x for x in g.get('buffers',[]))and all('uri'not in x for x in g.get('images',[]))
 glb_leaves=[]
 for node in g['nodes']:
  if 'mesh' not in node:continue
  prim=g['meshes'][node['mesh']]['primitives'];assert len(prim)==1
  count=sum(g['accessors'][x['indices']]['count']//3 for x in prim)
  assert 0<count<20000
  glb_leaves.append({'Name':node['name'],'Triangles':count})
 bpy.ops.wm.read_factory_settings(use_empty=True);bpy.ops.import_scene.gltf(filepath=str(p))
 meshes=[o for o in bpy.context.scene.objects if o.type=='MESH'];assert len(meshes)==len(glb_leaves)
 vs=[];leaves=[]
 for o in meshes:
  verts=np.array([tuple(o.matrix_world@v.co)for v in o.data.vertices],dtype=np.float64);assert np.isfinite(verts).all();vs.extend(verts)
  o.data.calc_loop_triangles();tri=len(o.data.loop_triangles);assert 0<tri<20000
  assert len(o.data.materials)==1 and o.data.materials[0]
  mat=o.data.materials[0];pbr=next((n for n in mat.node_tree.nodes if n.type=='BSDF_PRINCIPLED'),None);assert pbr
  # A flat material intentionally uses real glTF factors, no missing map.
  assert pbr.inputs['Base Color'].is_linked==False
  areas=[float((verts[t.vertices[1]]-verts[t.vertices[0]])@ (verts[t.vertices[1]]-verts[t.vertices[0]])) for t in o.data.loop_triangles]
  # Real face-area check, not merely duplicated indices.
  bad=0
  for t in o.data.loop_triangles:
   a,b,c=(verts[j]for j in t.vertices)
   if np.linalg.norm(np.cross(b-a,c-a))<1e-10:bad+=1
  assert bad==0,(p, o.name, bad)
  leaves.append({'Name':o.name,'Triangles':tri,'VertexCount':len(verts),'Material':mat.name,'ActualPBRBase':list(pbr.inputs['Base Color'].default_value),'ActualRoughness':pbr.inputs['Roughness'].default_value,'ActualEmission':list(pbr.inputs['Emission Color'].default_value),'EmissionStrength':pbr.inputs['Emission Strength'].default_value})
 v=np.array(vs,dtype=np.float64);lo=v.min(axis=0);hi=v.max(axis=0);radius=float(np.hypot(v[:,0],v[:,1]).max())
 assert radius<=1.0 and -.035<=lo[2]<=-.005 and hi[2]<2.70
 author=json.loads(p.with_name(p.stem+'_ArtistStats.json').read_text());assert author['SHA256']==sha(p)
 assert max(abs(lo-np.array(author['BoundsBlender'][0])).max(),abs(hi-np.array(author['BoundsBlender'][1])).max())<.001
 assert sum(x['Triangles']for x in leaves)==sum(x['Triangles']for x in glb_leaves)==author['TotalTriangles']
 return {'Key':p.stem,'SHA256':sha(p),'Bytes':p.stat().st_size,'BoundsBlender':[list(lo),list(hi)],'BoundsRoblox':[[lo[0],lo[2],-hi[1]],[hi[0],hi[2],-lo[1]]],'Radius':radius,'Triangles':sum(x['Triangles']for x in leaves),'MaxLeafTriangles':max(x['Triangles']for x in leaves),'MeshCount':len(meshes),'ActualBinaryLeaves':glb_leaves,'ActualReimportLeaves':leaves,'ZeroDegenerateTriangles':True,'NativeVerified':False,'SourceOnly':True},meshes
def render(key,proof,lod):
 scene=bpy.context.scene;engine=os.environ.get('DECOR_RENDER_ENGINE','BLENDER_EEVEE_NEXT');assert engine in ('BLENDER_EEVEE_NEXT','CYCLES');scene.render.engine=engine
 if engine=='CYCLES':
  scene.cycles.samples=16 if lod else 32;scene.cycles.use_denoising=False;scene.cycles.max_bounces=4;scene.cycles.diffuse_bounces=2;scene.cycles.glossy_bounces=2;scene.cycles.transmission_bounces=2;scene.cycles.adaptive_threshold=.06
 else:scene.eevee.taa_render_samples=8 if lod else 16
 scene.render.resolution_x=800 if lod else 1000;scene.render.resolution_y=640 if lod else 800;scene.render.resolution_percentage=100;scene.render.image_settings.file_format='PNG';scene.render.film_transparent=False
 scene.view_settings.view_transform='AgX';scene.view_settings.look='AgX - Medium High Contrast';scene.view_settings.exposure=.15
 scene.world=bpy.data.worlds.new('Soft Warm Aquarium Studio');scene.world.use_nodes=True;scene.world.node_tree.nodes['Background'].inputs['Color'].default_value=(.27,.37,.42,1);scene.world.node_tree.nodes['Background'].inputs['Strength'].default_value=.55
 # Only a neutral actual studio floor and lights are added FOR RENDER; these
 # objects are never exported, and not claimed to be completed aquarium room.
 m=bpy.data.materials.new('Preview_Floor');m.use_nodes=True;q=m.node_tree.nodes['Principled BSDF'];q.inputs['Base Color'].default_value=(.22,.30,.31,1);q.inputs['Roughness'].default_value=.8
 bpy.ops.mesh.primitive_plane_add(size=200,location=(0,0,-.022));floor=bpy.context.object;floor.data.materials.append(m)
 lo,hi=[Vector(x)for x in proof['BoundsBlender']];center=(lo+hi)*.5;size=hi-lo;u=max(size)
 def area(name,xyz,color,power,scale):
  d=bpy.data.lights.new(name,'AREA');d.color=color;d.energy=power;d.shape='DISK';d.size=scale
  o=bpy.data.objects.new(name,d);scene.collection.objects.link(o);o.location=Vector(xyz);o.rotation_euler=(center-o.location).to_track_quat('-Z','Y').to_euler()
 area('Golden showroom key',(3.7,4.9,5.7),(1.0,.86,.65),570,4.1)
 area('Soft cool gallery fill',(-4,3.8,2.8),(.78,.91,1),285,3.4)
 area('Back rim',(-.8,-3.6,5),(.79,.95,1),490,3.2)
 d=bpy.data.cameras.new('Real source decor view');o=bpy.data.objects.new('Real source decor view',d);scene.collection.objects.link(o)
 # Front +Y = Roblox -Z. Small diagonal angle to reveal depth and details.
 o.location=center+Vector((2.7,5.4,2.25))*u; o.rotation_euler=(center-o.location).to_track_quat('-Z','Y').to_euler();d.type='ORTHO';d.ortho_scale=max(3.05,size.z*1.65,size.x*1.65);scene.camera=o
 out=ROOT/'models'/key;path=out/(proof['Key']+'_Actual_Render.png');scene.render.filepath=str(path);bpy.ops.render.render(write_still=True)
 proof['ActualRender']={'File':path.name,'SHA256':sha(path),'Resolution':[scene.render.resolution_x,scene.render.resolution_y],'Renderer':'Blender '+bpy.app.version_string+(' Cycles' if engine=='CYCLES' else ' EEVEE Next'),'Scene':'Actual clean GLB reimport and soft studio neutral floor; not a completed room or Studio session.'}
 return path
if __name__=='__main__':
 selected=sys.argv[sys.argv.index('--')+1:] if '--' in sys.argv else None
 for folder in sorted((ROOT/'models').iterdir()):
  key=folder.name
  if selected is not None and key not in selected:continue
  for lod in (False,True):
   p=folder/(key+('_LOD1'if lod else '')+'.glb'); existing=folder/(p.stem+'_Actual_Reimport_Proof.json'); png=folder/(p.stem+'_Actual_Render.png')
   if existing.exists() and png.exists():
    old=json.loads(existing.read_text())
    if old.get('SHA256')==sha(p) and old.get('ActualRender',{}).get('SHA256')==sha(png):
     print('RETAIN VERIFIED RENDER', p.stem, flush=True);continue
   proof,models=import_asset(p);render(key,proof,lod)
   path=folder/(p.stem+'_Actual_Reimport_Proof.json');path.write_text(json.dumps(proof,indent=2)+'\n')
   print('ACTUAL REIMPORT RENDER',proof['Key'],proof['Triangles'],proof['Radius'],proof['ActualRender']['SHA256'],flush=True)
