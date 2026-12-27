"""Fresh Blender import/actual individual model renders and binary shape QA."""
import bpy,bmesh,math,struct,json,hashlib,sys
from pathlib import Path
from mathutils import Vector
from mathutils.bvhtree import BVHTree
OUT=Path(__file__).resolve().parent.parent
M=OUT/'models';R=OUT/'reports';P=OUT/'previews'
rows=json.loads((R/'Kit_SourceVerification.json').read_text());report=[]
def raw(path):
 b=path.read_bytes();magic,ver,size=struct.unpack_from('<III',b);assert (magic,ver,size)==(0x46546c67,2,len(b));n,kind=struct.unpack_from('<II',b,12);assert kind==0x4e4f534a
 g=json.loads(b[20:20+n]);bn,bkind=struct.unpack_from('<II',b,20+n);assert bkind==0x004e4942;buf=b[28+n:28+n+bn]
 assert len(g.get('buffers',[]))==1 and 'uri' not in g['buffers'][0]
 def access(i):
  a=g['accessors'][i];v=g['bufferViews'][a['bufferView']];fmt={5126:'f',5125:'I',5123:'H',5121:'B'}[a['componentType']];k={'SCALAR':1,'VEC2':2,'VEC3':3,'VEC4':4}[a['type']]
  stride=v.get('byteStride',struct.calcsize('<'+fmt*k));off=v.get('byteOffset',0)+a.get('byteOffset',0)
  return [struct.unpack_from('<'+fmt*k,buf,off+j*stride) for j in range(a['count'])]
 triangles=0;maxMesh=0;maxPrimitive=0;uvs=0;points=[]
 for mesh in g['meshes']:
  mt=0
  for p in mesh['primitives']:
   assert p.get('mode',4)==4
   I=access(p['indices']);pos=access(p['attributes']['POSITION'])
   assert len(I)%3==0 and all(v[0]<len(pos) for v in I) and all(math.isfinite(x) for z in pos for x in z)
   ntri=len(I)//3;mt+=ntri;maxPrimitive=max(maxPrimitive,ntri);points.extend(pos)
   if 'TEXCOORD_0' in p['attributes']:
    U=access(p['attributes']['TEXCOORD_0']);assert len(U)==len(pos) and all(math.isfinite(x) for z in U for x in z);uvs+=len(U)
   assert ntri<20000
  assert mt<20000;triangles+=mt;maxMesh=max(maxMesh,mt)
 bounds=[[min(v[i] for v in points) for i in range(3)],[max(v[i] for v in points) for i in range(3)]]
 return {'Triangles':triangles,'Meshes':len(g['meshes']),'MeshNodes':sum('mesh'in x for x in g['nodes']),'MaxIndividualMeshTriangles':maxMesh,'MaxPrimitiveTriangles':maxPrimitive,'UvSamples':uvs,'LocalRobloxYUpBounds':bounds,'Sha256':hashlib.sha256(b).hexdigest(),'Materials':len(g.get('materials',[]))}
def load(path):
 bpy.ops.wm.read_factory_settings(use_empty=True);bpy.ops.import_scene.gltf(filepath=str(path))
 obs=[o for o in bpy.context.scene.objects if o.type=='MESH'];assert obs
 triangles=0;verts=[];faces=[];oPoints=[]
 for o in obs:
  o.data.calc_loop_triangles();triangles+=len(o.data.loop_triangles)
  assert len(o.data.loop_triangles)<20000
  off=len(verts);verts.extend([o.matrix_world@v.co for v in o.data.vertices]);faces.extend([tuple(off+i for i in f.vertices) for f in o.data.polygons])
  for p in o.data.polygons:assert p.area>1e-8
 lo=[min(v[i] for v in verts) for i in range(3)];hi=[max(v[i] for v in verts) for i in range(3)]
 return obs,triangles,[lo,hi],verts,faces
def render(path,name,obs,bb):
 sc=bpy.context.scene;sc.render.engine='CYCLES';sc.cycles.samples=28;sc.cycles.use_denoising=False;sc.cycles.adaptive_threshold=.045;sc.cycles.max_bounces=4
 sc.render.resolution_x=840;sc.render.resolution_y=600;sc.render.resolution_percentage=100
 sc.view_settings.view_transform='AgX';sc.view_settings.look='AgX - Medium High Contrast';sc.view_settings.exposure=.3
 world=bpy.data.worlds.new('Quiet warm-blue backdrop');sc.world=world;world.use_nodes=True;world.node_tree.nodes['Background'].inputs['Color'].default_value=(.08,.17,.21,1);world.node_tree.nodes['Background'].inputs['Strength'].default_value=.65
 # Actual source geometry in a neutral clean art studio, no external art.
 bpy.ops.mesh.primitive_plane_add(size=200,location=(0,0,-.02));ground=bpy.context.object
 m=bpy.data.materials.new('Neutral dark-blue display ground');m.use_nodes=True;pn=m.node_tree.nodes['Principled BSDF'];pn.inputs['Base Color'].default_value=(.055,.105,.125,1);pn.inputs['Roughness'].default_value=.95;ground.data.materials.append(m)
 def area(name,loc,tgt,e,c,size):
  d=bpy.data.lights.new(name,'AREA');d.energy=e;d.color=c;d.shape='DISK';d.size=size;o=bpy.data.objects.new(name,d);sc.collection.objects.link(o);o.location=loc;o.rotation_euler=(Vector(tgt)-o.location).to_track_quat('-Z','Y').to_euler()
 ctr=Vector([(x+y)*.5 for x,y in zip(*bb)]);target=(ctr.x,ctr.y,max(.3,ctr.z*.80))
 area('Warm primary',(-5,-8,11),target,1100,(1,.91,.73),7)
 area('Cool fill',(7,-2,8),target,720,(.50,.82,1),6)
 area('Rear rim',(2,7,8),target,1300,(.6,.85,1),6)
 d=bpy.data.cameras.new('Actual imported model review');o=bpy.data.objects.new('Actual imported model review',d);sc.collection.objects.link(o);o.location=Vector(target)+Vector((13,-19,14));o.rotation_euler=(Vector(target)-o.location).to_track_quat('-Z','Y').to_euler();d.type='ORTHO';d.ortho_scale=max(bb[1][0]-bb[0][0],bb[1][1]-bb[0][1])*1.48;sc.camera=o
 sc.use_nodes=True;nt=sc.node_tree;nt.nodes.clear();a=nt.nodes.new('CompositorNodeRLayers');bl=nt.nodes.new('CompositorNodeBilateralblur');bl.iterations=2;bl.sigma_color=.08;bl.sigma_space=1.6;nt.links.new(a.outputs['Image'],bl.inputs[0]);nt.links.new(a.outputs['Image'],bl.inputs[1]);comp=nt.nodes.new('CompositorNodeComposite');nt.links.new(bl.outputs[0],comp.inputs[0])
 sc.render.filepath=str(P/(name+'_Actual.png'));bpy.ops.render.render(write_still=True)
for q in rows:
 path=M/q['Path'];binary=raw(path)
 assert binary['Triangles']==q['Triangles'] and binary['Meshes']==1 and binary['Sha256']==q['Sha256'] and binary['UvSamples']>0
 obs,n,b,verts,faces=load(path);assert n==q['Triangles'] and len(obs)==1
 delta=max(abs(x-y) for t,u in zip(b,q['BoundsBlender']) for x,y in zip(t,u));assert delta<.00012,(q['Key'],delta)
 record={**binary,'Key':q['Key'],'LOD':q['LOD'],'ActualFreshImportTriangles':n,'ActualFreshImportBoundsBlender':b,'MaxAuthorBoundsDelta':delta}
 if q['LOD']==0:
  if '--no-render' not in sys.argv:render(path,q['Key'],obs,b)
  coll=M/q['CollisionPath'];cb=raw(coll);assert cb['Triangles']==sum(v['Triangles'] for v in q['ConvexCandidates']) and cb['MeshNodes']==q['ConvexCandidateCount'] and cb['Sha256']==q['CollisionSha256']
  co,cn,cbb,cv,cf=load(coll);assert cn==cb['Triangles'] and len(co)==q['ConvexCandidateCount']
  record['CollisionBinary']=cb;record['CollisionImportMeshObjects']=len(co);record['MaxConvexSourcePlaneDelta']=max(v['MaxSourceVertexPlaneViolation'] for v in q['ConvexCandidates']);record['MaxConvexOutsideNearSample']=max(v['MaxHullSurfaceNearestNear'] for v in q['ConvexCandidates'])
 report.append(record);print('Actual binary/reimport PASS',q['Key'],q['LOD'],n,delta,flush=True)
(R/'ScenicKit_BinaryAndFreshImportVerification.json').write_text(json.dumps(report,indent=2))
