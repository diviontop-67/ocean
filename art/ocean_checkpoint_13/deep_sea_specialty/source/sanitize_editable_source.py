"""Make editable source masters self-contained and portable; actual meshes,
weights/UVs, rig bones, actions and packed image data are verified before and
after the metadata path normalization. Exports remain byte-identical."""
import bpy,sys,hashlib,json,struct
from pathlib import Path
R=Path(__file__).resolve().parents[1];sys.path.insert(0,str(Path(__file__).resolve().parent))
from species import SPEC
def sha(p):return hashlib.sha256(p.read_bytes()).hexdigest()
def fact():
 h=hashlib.sha256()
 def put(x):h.update(json.dumps(x,sort_keys=True,separators=(',',':')).encode());h.update(b'\0')
 for o in sorted(bpy.context.scene.objects,key=lambda o:o.name):
  put((o.name,o.type,o.parent.name if o.parent else None,tuple(a for r in o.matrix_local for a in r)))
  if o.type=='MESH':
   put([tuple(v.co)for v in o.data.vertices]);put([tuple(p.vertices)for p in o.data.polygons]);put([(p.material_index,p.use_smooth)for p in o.data.polygons]);put([g.name for g in o.vertex_groups]);put([[(x.group,x.weight)for x in v.groups]for v in o.data.vertices])
   put([tuple(uv.uv)for uv in o.data.uv_layers.active.data]);put([m.name if m else None for m in o.data.materials])
  if o.type=='ARMATURE':put([(b.name,b.parent.name if b.parent else None,tuple(x for r in b.matrix_local for x in r))for b in o.data.bones])
 for a in sorted(bpy.data.actions,key=lambda q:q.name):put((a.name,[(f.data_path,f.array_index,[(tuple(k.co),k.interpolation)for k in f.keyframe_points])for f in a.fcurves]))
 for im in sorted(bpy.data.images,key=lambda q:q.name):
  if im.packed_file:put((im.name,hashlib.sha256(bytes(im.packed_file.data)).hexdigest(),tuple(im.size)))
 return h.hexdigest()
rows=[]
for s in SPEC.values():
 k=s['key'];p=R/'models'/k/(k+'.blend');raw={q.name:sha(q)for q in p.parent.glob('*.glb')};before_sha=sha(p)
 bpy.ops.wm.open_mainfile(filepath=str(p));before=fact();imrows=[]
 for im in bpy.data.images:
  if im.packed_file:
   name=Path(im.filepath).name
   assert (p.parent/'textures'/name).is_file(),(k,name)
   im.filepath_raw='//textures/'+name
   imrows.append({'Image':im.name,'RelativePath':im.filepath,'PackedBytesSHA256':hashlib.sha256(bytes(im.packed_file.data)).hexdigest()})
 for screen in bpy.data.screens:
  for area in screen.areas:
   for s0 in area.spaces:
    if s0.type=='FILE_BROWSER' and s0.params:s0.params.directory=b'//'
 bpy.context.scene.render.filepath='//preview.png';bpy.context.preferences.filepaths.save_version=0
 bpy.ops.wm.save_as_mainfile(filepath=str(p),compress=False)
 # Blender paths not used by artwork (e.g. file selector default state)
 # are ordinary NUL-terminated metadata, not geometry. Reject any remaining
 # computer path rather than silently ship it.
 b=p.read_bytes();private_prefixes=(str(R.parents[1]).encode(),str(Path.home()).encode(),b'file:///');bad=[t for t in private_prefixes if t in b]
 if bad:
  # Inspect only exact private filesystem path records, then normalize
  # NUL-delimited strings in-place to bounded project-relative marker.
  for prefix in bad:
   while (i:=b.find(prefix))>=0:
    end=b.find(b'\0',i)
    assert end>=i+len(prefix) and end-i<1024,(k,'unexpected binary path metadata')
    v=b[i:end];assert all(32<=x<127 for x in v),(k,'not plain path metadata')
    b=b[:i]+b'//'+b'\0'*(len(v)-2)+b[end:]
  p.write_bytes(b)
 bpy.ops.wm.open_mainfile(filepath=str(p));after=fact();assert before==after,(k,'actual source content changed',before,after)
 assert raw=={q.name:sha(q)for q in p.parent.glob('*.glb')}
 assert all(im.filepath.startswith('//textures/')for im in bpy.data.images if im.packed_file)
 assert not any(t in p.read_bytes()for t in private_prefixes)
 # Keep exact freshly reopened verified and metadata-clean source bytes;
 # no further serialization may restore computer-local paths.
 row={'AssetKey':k,'ExactEditableBlendSHA256':sha(p),'ExactEditableBlendBytes':p.stat().st_size,'PreMetadataEditableSHA256':before_sha,'PreservedActualGeometryRigActionAndPackedImageFingerprint':before,'AllThreeRawGLBHashesPreserved':raw,'PackedImagesPortable':imrows,'FreshEditableReopenVerified':True,'NativeVerified':False}
 rows.append(row);print('SOURCE PORTABLE EDITABLE',k,p.stat().st_size,sha(p),flush=True)
(R/'reports/ACTUAL_PORTABLE_EDITABLE_SOURCE_PROOF.json').write_text(json.dumps({'ActualFamilies':rows,'NativeStudioVerified':False},indent=2)+'\n')
