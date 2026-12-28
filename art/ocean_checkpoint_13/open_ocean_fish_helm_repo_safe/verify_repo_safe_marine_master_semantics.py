"""Actual source Blender reopen + real data/pose fingerprint comparisons.
Binary sanitizer's nonmetadata identity already forms the strict proof;
this independent Blender API pass confirms editable masters remain usable."""
from pathlib import Path
import bpy,sys,json,hashlib,math
import numpy as np
P=Path(__file__).resolve().parent;A=P.parent;sha=lambda q:hashlib.sha256(Path(q).read_bytes()).hexdigest()
mp=P/'MARINE_7_HELM_REPO_SAFE_DERIVATIVE_MAP.json';m=json.loads(mp.read_text())
H=lambda a:hashlib.sha256(json.dumps(a,sort_keys=True,separators=(',',':'),ensure_ascii=True).encode()).hexdigest()
def native(v):
 if v is None or isinstance(v,(str,bool,int,float)):return v
 try:return [native(x)for x in v]
 except Exception:return str(type(v).__name__)
def matrix(x):return [[float(q)for q in r]for r in x]
def scene_snapshot(p,key,derivative):
 bpy.ops.wm.open_mainfile(filepath=str(p),use_scripts=False)
 objects=sorted(bpy.data.objects,key=lambda o:o.name);mesh=[o for o in objects if o.type=='MESH'];arms=[o for o in objects if o.type=='ARMATURE'];assert len(mesh)==len(arms)==1;ob=mesh[0];arm=arms[0];M=ob.data;M.calc_loop_triangles()
 im=sorted([x for x in bpy.data.images if x.packed_file],key=lambda x:x.name);assert len(im)==2 and not bpy.data.libraries and not bpy.data.texts and len(bpy.data.actions)==7
 atlases=[]
 for img in im:
  assert list(img.size)==[512,512] and img.packed_file.size>0 and len(img.packed_files)==1
  atlas_sha=hashlib.sha256(bytes(img.packed_file.data)).hexdigest()
  if derivative:
   path='//textures/'+img.name
   assert img.filepath==path,(key,'image restored relative',img.name)
   assert all(x.filepath==path for x in img.packed_files)
  atlases.append({'Name':img.name,'Dimensions':list(img.size),'PackedBytes':img.packed_file.size,'PackedSHA256':atlas_sha,'ColorSpace':img.colorspace_settings.name})
 M0={'mesh':M.name,'verts':[native(v.co)for v in M.vertices],'edges':[native(v.vertices)for v in M.edges],'faces':[{'v':native(f.vertices),'smooth':f.use_smooth,'material':f.material_index}for f in M.polygons],'uv':[{'name':u.name,'uv':[native(q.uv)for q in u.data]}for u in M.uv_layers],'groups':[g.name for g in ob.vertex_groups],'weights':[[[g.group,float(g.weight)]for g in v.groups]for v in M.vertices],'triangles':len(M.loop_triangles),'materialNames':[q.name for q in M.materials]}
 B0={'name':arm.name,'objectTransform':matrix(arm.matrix_world),'bones':[{'name':b.name,'parent':b.parent.name if b.parent else None,'connected':b.use_connect,'head':native(b.head_local),'tail':native(b.tail_local),'matrix':matrix(b.matrix_local),'deform':b.use_deform}for b in arm.data.bones]}
 O0=[{'name':o.name,'type':o.type,'parent':o.parent.name if o.parent else None,'matrix':matrix(o.matrix_world),'objectBasis':matrix(o.matrix_basis),'props':[[k,native(o[k])]for k in sorted(o.keys())],'modifiers':[{'name':v.name,'type':v.type,'target':v.object.name if v.type=='ARMATURE' and v.object else None}for v in o.modifiers]}for o in objects]
 actions=sorted(bpy.data.actions,key=lambda a:a.name)
 A0=[]
 for a in actions:
  f=[]
  for fc in sorted(a.fcurves,key=lambda q:(q.data_path,q.array_index)):
   f.append({'path':fc.data_path,'index':fc.array_index,'group':fc.group.name if fc.group else None,'keys':[{'xy':native(k.co),'left':native(k.handle_left),'right':native(k.handle_right),'kind':k.interpolation,'easing':k.easing,'hl':k.handle_left_type,'hr':k.handle_right_type}for k in fc.keyframe_points]})
  A0.append({'name':a.name,'range':native(a.frame_range),'fcurves':f})
 mats=[]
 for mat in sorted(bpy.data.materials,key=lambda a:a.name):
  assert mat.use_nodes
  nodes=[]
  for n in sorted(mat.node_tree.nodes,key=lambda x:x.name):
   node={'name':n.name,'type':n.bl_idname,'inputs':[[x.identifier,native(x.default_value)]for x in n.inputs if hasattr(x,'default_value')],'outputs':[[x.identifier,native(x.default_value)]for x in n.outputs if hasattr(x,'default_value')]}
   if n.type=='TEX_IMAGE':node['image']=n.image.name;node['interp']=n.interpolation;node['projection']=n.projection;node['extension']=n.extension
   nodes.append(node)
  mats.append({'name':mat.name,'nodes':nodes,'links':sorted([[x.from_node.name,x.from_socket.identifier,x.to_node.name,x.to_socket.identifier]for x in mat.node_tree.links])})
 skin=[];scene=bpy.context.scene;arm.animation_data_create()
 for tr in arm.animation_data.nla_tracks:tr.mute=True
 for a in actions:
  arm.animation_data.action=a;x,y=map(float,a.frame_range)
  h=hashlib.sha256();total=0
  for f in np.linspace(x,y,13):
   scene.frame_set(int(math.floor(f)),subframe=f-math.floor(f));bpy.context.view_layer.update()
   eo=ob.evaluated_get(bpy.context.evaluated_depsgraph_get());em=eo.to_mesh();vals=np.array([list(eo.matrix_world@v.co)for v in em.vertices],dtype='<f8');assert np.isfinite(vals).all();total+=len(vals);h.update(vals.tobytes());eo.to_mesh_clear()
  skin.append({'clip':a.name,'samples':13,'evaluatedVertices':total,'ExactFloat64WorldEvaluatedSHA256':h.hexdigest()})
 return {'MeshPositionPolygonUVWeightMaterialBindingSHA256':H(M0),'ActualMeshVertexCount':len(M.vertices),'ActualMeshTriCount':len(M.loop_triangles),'ActualBoneRestParentMatrixSHA256':H(B0),'ActualBoneCount':len(arm.data.bones),'ObjectTransformModifierCustomDataSHA256':H(O0),'AnimationFCurveAndKeyframeSHA256':H(A0),'ActualMaterialNodeSocketLinkSHA256':H(mats),'ActualBothPackedImageExactData':atlases,'ActualSkinPoseFingerprints':skin,'ImageMetadataRelativeAndPacked':True if derivative else None}
rows=[]
for r in m['Rows']:
 key=r['ModelKey'];a=A/r['FrozenOriginalArtRootRelativePath'];b=A/r['RepoSafeDerivativeArtRootRelativePath'];assert sha(a)==r['FrozenOriginalSHA256'] and sha(b)==r['RepoSafeDerivativeSHA256']
 o=scene_snapshot(a,key,False);d=scene_snapshot(b,key,True)
 assert all(o[k]==d[k]for k in o if k!='ImageMetadataRelativeAndPacked'),(key,[k for k in o if k!='ImageMetadataRelativeAndPacked'and o[k]!=d[k]])
 # Frozen original remains exactly the same on disk.
 assert sha(a)==r['FrozenOriginalSHA256']and sha(b)==r['RepoSafeDerivativeSHA256']
 rows.append({'ModelKey':key,'FrozenOriginalSHA256':r['FrozenOriginalSHA256'],'SafeDerivativeSHA256':r['RepoSafeDerivativeSHA256'],'BinaryNonmetadataFingerprintSHA256':r['NonMetadataByteFingerprintSHA256'],'ActualOriginalAndDerivativeReopened':True,'AllActualSourceSemanticsAndEvaluatedPosesIdentical':True,'ActualIdenticalFingerprints':d})
 print('DERIVATIVE_ACTUAL_REOPEN_PASS',key,d['ActualMeshTriCount'],sum(x['samples']for x in d['ActualSkinPoseFingerprints']),flush=True)
out={'Schema':'ActualSevenHelmMarineRepoSafeBlenderSourceDerivativesReopenProofV1','SourceOnly':True,'NativeStudioVerified':False,'ExactSurgicalMapSHA256':sha(mp),'ActualOriginalAndDerivativeFilesReopened':14,'ActualMasterCount':len(rows),'ActualIdenticalClipPosePairs':sum(sum(x['samples']for x in r['ActualIdenticalFingerprints']['ActualSkinPoseFingerprints'])for r in rows),'ActualIdenticalEvaluatedVertexPairs':sum(sum(x['evaluatedVertices']for x in r['ActualIdenticalFingerprints']['ActualSkinPoseFingerprints'])for r in rows),'NoGeometryRigMaterialAnimationOrImageContentChange':True,'NoPrivateOriginalMetadataPathDisclosed':True,'Rows':rows}
assert len(rows)==7
f=P/'ACTUAL_7_HELM_MARINE_MASTER_REOPEN_AND_POSE_PROOF.json';f.write_text(json.dumps(out,indent=2)+'\n');print('ACTUAL_REPO_SAFE_MASTERS_PASS',len(rows),out['ActualIdenticalClipPosePairs'],out['ActualIdenticalEvaluatedVertexPairs'],sha(f),flush=True)
