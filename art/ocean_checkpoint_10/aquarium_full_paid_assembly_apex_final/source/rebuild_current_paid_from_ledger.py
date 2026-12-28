"""Direct clean rebuild from final exact source ledger, without historical
master, historical Apex GLBs, or previous deployment. Validates all current
individual source file bindings before any import. Reconstructed Blender
serialization can have different ordering/SHA; actual geometry and matrices
must match current source ledger. Developer inspection only, no activation.
Default validates only; --rebuild-current writes a separate editable derivative.
"""
import bpy,sys,json,math,hashlib
from pathlib import Path
from mathutils import Matrix,Vector
R=Path(__file__).resolve().parents[1];A=R.parent
def sha(p):return hashlib.sha256(Path(p).read_bytes()).hexdigest()
argv=sys.argv[sys.argv.index('--')+1:] if '--' in sys.argv else []
lp=R/'reports/ACTUAL_884_INDIVIDUAL_PAID_PLACEMENT_LEDGER.json'
assert sha(lp)=='1da3b5f4a76ef147f790255e08683d06e8a1079b6c44969508527bcc5d1d141c'
L=json.loads(lp.read_text());entries=L['PaidRows'];optional=L['OptionalDecorExamplesSeparateRows'];examples=L['ConditionalSpecimenExamplesSeparate']['ActualExamples']
assert len(entries)==884 and len(optional)==15 and len(examples)==10
for k,r in list(entries.items())+list(optional.items()):
 p=A/r['SourcePath'];assert p.is_file()and sha(p)==r['RawSHA256'],(k,p)
 assert 'Assembled_ProofOnly' not in p.name
 assert r['ActualTriangles']==r['ExpectedActualTriangles'] and r['ActualMaxSingleMeshTriangles']<20000
 for field in ('ExactWorldTransformBlenderMatrix','PlotOriginXYZ','ActualImportedPlotBoundsXYZ'):assert r[field]
for q in examples:
 p=A/q['ExactExistingCreatureRawPath'];assert sha(p)==q['ActualSourceRawSHA256']
assert sum(r['ActualTriangles']for r in entries.values())==218960
print('EXACT CURRENT DIRECT SOURCE BINDINGS VERIFIED',len(entries),len(optional),len(examples),flush=True)
if '--rebuild-current'not in argv:sys.exit(0)
bpy.ops.wm.read_factory_settings(use_empty=True);sc=bpy.context.scene
paid=bpy.data.collections.new('Paid_884_Individual_Pieces');sc.collection.children.link(paid)
opt=bpy.data.collections.new('Optional_Paid_Example_Decor_NotPermanentKit');sc.collection.children.link(opt)
cache={};ledger={};optledger={}
def coordinates(p):return [p.x,p.z,-p.y]
def placement(key,r,collection,extra=False):
 path=A/r['SourcePath'];assert sha(path)==r['RawSHA256'];origin=r['PlotOriginXYZ'];yaw=r['YawDegrees']
 T=Matrix.Translation((origin[0],-origin[2],origin[1]))@Matrix.Rotation(math.radians(yaw),4,'Z')
 tag=key.replace(':','_').replace('.','_');g=bpy.data.objects.new(('OptionalPaid_'+tag if extra else 'PaidPiece_'+tag),None);collection.objects.link(g);g.matrix_world=T
 g['PieceId' if not extra else'OptionalSocketId']=key;g['RawSHA256']=r['RawSHA256'];g['RawSourceRelativePath']=r['SourcePath'];g['ArtistSourceOnly']=True;g['PaidVisualGroup']=not extra
 if extra:g['OptionalPaidExample']=True;g['NotIncludedIn884PermanentKit']=True;g['DecorId']=r['DecorId']
 version=r['RawSHA256'];reused=version in cache
 if not reused:
  before=set(sc.objects);bpy.ops.import_scene.gltf(filepath=str(path));new=set(sc.objects)-before;assert new
  assert all(o.type in ('MESH','EMPTY','ARMATURE')for o in new),(key,[o.type for o in new])
  bpy.context.view_layer.update()
  # Capture exact raw hierarchy/world-relative local transforms before
  # adding it to the paid piece wrapper.
  def depth(o):
   n=0;p=o.parent
   while p is not None:n+=1;p=p.parent
   return n
  ordered=sorted(new,key=depth);spec=[]
  for o in ordered:
   par=o.parent if o.parent in new else None
   loc=(par.matrix_world.inverted()@o.matrix_world)if par is not None else o.matrix_world.copy()
   spec.append((o,par,loc))
  cache[version]=spec
  objs=ordered
 else:
  spec=cache[version];objs=[];mapping={}
  for original,par,loc in spec:
   q=original.copy();mapping[original]=q;collection.objects.link(q);objs.append(q)
  spec=[(mapping[o],mapping[par]if par is not None else None,loc)for o,par,loc in spec]
 for o,par,loc in spec:
  if collection not in o.users_collection:collection.objects.link(o)
  for c in list(o.users_collection):
   if c!=collection:c.objects.unlink(o)
  o.parent=par or g;o.matrix_parent_inverse=Matrix.Identity(4);o.matrix_basis=loc
  if 'PieceId' in o:del o['PieceId'] # one and only one authoritative group root
  o['ParentPaidPieceId'if not extra else'ParentOptionalSocketId']=key
  if extra:o['OptionalPaidExample']=True
 bpy.context.view_layer.update()
 meshes=[o for o in objs if o.type=='MESH'];pts=[];counts={}
 for o in meshes:
  o.data.calc_loop_triangles();counts[o.name]=len(o.data.loop_triangles);assert counts[o.name]<20000
  pts.extend(coordinates(o.matrix_world@v.co)for v in o.data.vertices)
 assert pts and sum(counts.values())==r['ExpectedActualTriangles'],(key,sum(counts.values()),r['ExpectedActualTriangles'])
 bb=[[min(v[i]for v in pts)for i in range(3)],[max(v[i]for v in pts)for i in range(3)]]
 expected=r.get('ExpectedPlotBoundsXYZ')
 if expected:assert max(abs(a-b)for x,y in zip(bb,expected)for a,b in zip(x,y))<.00007,(key,bb,expected)
 if rect:=r.get('ExpectedSourceRectXZ'):
  assert max(abs(bb[0][0]-rect[0]),abs(bb[0][2]-rect[1]),abs(bb[1][0]-rect[2]),abs(bb[1][2]-rect[3]))<.00008,(key,bb,rect)
 # Entire actual building and optional sockets inside plot, allowing exact
 # external identity plate and individual floor edge bounds.
 assert bb[0][0]>=-36.0001 and bb[1][0]<=36.0001 and bb[0][2]>=-41.0001 and bb[1][2]<=41.0001,(key,bb)
 g['ActualImportedTriangles']=sum(counts.values());g['ActualBoundsPlotXYZ']=json.dumps(bb,separators=(',',':'))
 out={**r,'ActualGroupObjectName':g.name,'ExactWorldTransformBlenderMatrix':[float(a)for row in g.matrix_world for a in row],'ActualImportedVisibleMeshLeaves':counts,'ActualImportedPlotBoundsXYZ':bb,'ActualTriangles':sum(counts.values()),'ActualMaxSingleMeshTriangles':max(counts.values()),'ReusedSameVerifiedRawMeshData':reused}
 return out
for i,(k,v)in enumerate(sorted(entries.items())):
 actual=placement(k,v,paid);assert actual['ActualTriangles']==v['ActualTriangles']
 assert max(abs(a-b)for x,y in zip(actual['ActualImportedPlotBoundsXYZ'],v['ActualImportedPlotBoundsXYZ'])for a,b in zip(x,y))<.00009
 assert max(abs(a-b)for a,b in zip(actual['ExactWorldTransformBlenderMatrix'],v['ExactWorldTransformBlenderMatrix']))<.0001
 ledger[k]=actual
 if (i+1)%100==0:print('Direct actual individually paid source rebuild',i+1,flush=True)
for k,v in sorted(optional.items()):
 actual=placement(k,v,opt,True);assert actual['ActualTriangles']==v['ActualTriangles']
 assert max(abs(a-b)for x,y in zip(actual['ActualImportedPlotBoundsXYZ'],v['ActualImportedPlotBoundsXYZ'])for a,b in zip(x,y))<.00009
 optledger[k]=actual
# Rebuild only current approved actual conditional fish source views and
# exact measured placement matrices, entirely separate from paid groups.
col=bpy.data.collections.new('Conditional_Actual_Compatible_Specimen_Examples_NotOwned');sc.collection.children.link(col)
for q in examples:
 path=A/q['ExactExistingCreatureRawPath'];before=set(sc.objects);sc.frame_set(1);bpy.ops.import_scene.gltf(filepath=str(path));new=set(sc.objects)-before;sc.frame_set(1);bpy.context.view_layer.update()
 mid=q['ExactModelGroupTransform'];M=Matrix([mid[i:i+4]for i in range(0,16,4)])
 g=bpy.data.objects.new(q['ActualGroupName'],None);col.objects.link(g);g.matrix_world=M;g['ConditionalSpecimenExampleId']=q['ConditionalSpecimenExampleId'];g['PreviewOnlyNeverOwnedSpawnOrPaidGeometry']=True;g['SpeciesId']=q['SpeciesId'];g['TankId']=q['TankId'];g['SizeClass']=q['SizeClass'];g['RawSHA256']=q['ActualSourceRawSHA256'];g['ConditionalWaterType']=q['ConditionalWaterType']
 tops=[o for o in new if o.parent not in new];worlds={o:o.matrix_world.copy()for o in tops}
 for o in new:
  if col not in o.users_collection:col.objects.link(o)
  for c in list(o.users_collection):
   if c!=col:c.objects.unlink(o)
  o['ParentConditionalSpecimenId']=g['ConditionalSpecimenExampleId']
  if 'PieceId'in o:del o['PieceId']
 for o in tops:o.parent=g;o.matrix_parent_inverse=Matrix.Identity(4);o.matrix_basis=worlds[o]
 sc.frame_set(1);bpy.context.view_layer.update();dg=bpy.context.evaluated_depsgraph_get();pts=[]
 for o in new:
  if o.type=='MESH':
   e=o.evaluated_get(dg);m=e.to_mesh();pts.extend(e.matrix_world@v.co for v in m.vertices);e.to_mesh_clear()
 bb=[[min(v[i]for v in pts)for i in range(3)],[max(v[i]for v in pts)for i in range(3)]]
 assert len(pts)==q['ActualEvaluatedSourcePoseVertices'] and max(abs(a-b)for p,b0 in zip(bb,q['ActualWorldBoundsBlender'])for a,b in zip(p,b0))<.001,(q['TankId'],bb,q['ActualWorldBoundsBlender'])
assert len([o for o in sc.objects if 'PieceId'in o])==884
assert len([o for o in sc.objects if 'OptionalSocketId'in o])==15
assert len([o for o in sc.objects if 'ConditionalSpecimenExampleId'in o])==10
bpy.context.preferences.filepaths.save_version=0
out=R/'delivery/DirectRebuilt_CurrentSource_InspectionOnly.blend';assert not out.exists()
bpy.ops.wm.save_as_mainfile(filepath=str(out),compress=True)
print('DIRECT CURRENT SOURCE DERIVATIVE',out.name,sha(out),flush=True)
