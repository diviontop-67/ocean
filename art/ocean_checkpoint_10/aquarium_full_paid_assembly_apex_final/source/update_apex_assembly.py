"""Targeted actual source successor for the owner's revised Apex glass half-cylinder.
The prior complete 884-piece source master is immutable. Only 62 changed
raw GLBs are imported; 17 identical Apex meshes are kept and relabeled to
the exact current artist manifest. Verify all 805 other groups and fifteen
optional paid source groups by actual geometry+matrix fingerprint.
No player entitlement, native import, economy, or source authority change.
"""
import bpy,math,hashlib,json,sys,struct
from pathlib import Path
from mathutils import Matrix,Vector
R=Path(__file__).resolve().parents[1];A=R.parent;D=R/'reports'
def sha(p):return hashlib.sha256(Path(p).read_bytes()).hexdigest()
def load(p,h):
 assert sha(p)==h,(p,'unexpected byte hash')
 return json.loads(Path(p).read_text())
argv=sys.argv[sys.argv.index('--')+1:]if '--'in sys.argv else []
assert 'root-approved-new-apex-visual' in argv
old=A/'aquarium_full_paid_assembly'
p0=old/'reports/ACTUAL_884_INDIVIDUAL_PAID_PLACEMENT_LEDGER.json';L=load(p0,'e8b00cad9178494afb28618b088d40e3c677be4eb77f19da2055b21d1da54618')
master=old/L['ExactMasterBlendRelative'];assert sha(master)==L['ExactMasterBlendSHA256']=='f20564e133d0fe9ae60e6a7879dbbaecafa6c5441e22472035982254c7e90173'
artist=A/'aquarium_exhibits_modern/apex_semicircular_expansion'
mp=artist/'models/TankApexA/TankApexA_ARTIST_MANIFEST.json';mh='58700a13a0fbf23af66ad59635e9d1b1761fe4422e8a058e51b9a6dd5d8a2606'
M=load(mp,mh);assert M['NativeVerified']==False and M['NoLiveActivation']==True
proof=artist/'models/TankApexA/TankApexA_FRESH_REIMPORT_GEOMETRY_PROOF.json';pp=load(proof,'3f38597841b1f41f1a5e41e5602039266cbca692b4888188708112a3864a8e2c')
assert M['TankOriginPlotXYZ']==[0,.12,13] and M['TankYaw']==0
rows=L['PaidRows'];aids={k for k,v in rows.items()if v.get('TankId')=='TankApexA'}
assert len(rows)==884 and set(M['Near']['Pieces'])==aids and len(aids)==79
assert M['PriorCanonicalWetUnchanged'] and M['ExpandedMarkerSourceOnlyUnapprovedRuntime']
bpy.ops.wm.open_mainfile(filepath=str(master));sc=bpy.context.scene
paid=bpy.data.collections['Paid_884_Individual_Pieces'];groups={o['PieceId']:o for o in sc.objects if 'PieceId'in o}
assert set(groups)==set(rows) and len(groups)==884
opts={o['OptionalSocketId']:o for o in sc.objects if 'OptionalSocketId'in o};assert len(opts)==15
def mf(g):
 h=hashlib.sha256()
 h.update(g.name.encode());h.update(struct.pack('<16d',*map(float,(v for rr in g.matrix_world for v in rr))))
 for o in sorted(g.children_recursive,key=lambda x:x.name):
  h.update(o.name.encode());h.update(o.type.encode());h.update(struct.pack('<16d',*map(float,(v for rr in o.matrix_world for v in rr))))
  if o.type=='MESH':
   h.update(o.data.name.encode())
   h.update(struct.pack('<Q',len(o.data.vertices)))
   for v in o.data.vertices:h.update(struct.pack('<3f',*v.co))
   for p in o.data.polygons:h.update(struct.pack('<II',len(p.vertices),p.material_index));h.update(struct.pack('<'+'I'*len(p.vertices),*p.vertices))
   for mm in o.data.materials:h.update((mm.name if mm else '').encode())
 return h.hexdigest()
before={k:mf(g)for k,g in {**{k:g for k,g in groups.items()if k not in aids},**opts}.items()}
def coords(p):return [p.x,p.z,-p.y]
def depth(o):
 n=0;p=o.parent
 while p is not None:n+=1;p=p.parent
 return n
def remove_group(g):
 for o in sorted(g.children_recursive,key=depth,reverse=True):bpy.data.objects.remove(o,do_unlink=True)
 bpy.data.objects.remove(g,do_unlink=True)
def rawplacement(pid,path,r,q):
 T=Matrix.Translation((0,-13,.12));g=bpy.data.objects.new('PaidPiece_'+pid.replace(':','_'),None);paid.objects.link(g);g.matrix_world=T
 g['PieceId']=pid;g['RawSHA256']=q['SHA256'];g['RawSourceRelativePath']=r['SourcePath'];g['ArtistSourceOnly']=True;g['PaidVisualGroup']=True
 n0=set(sc.objects);bpy.ops.import_scene.gltf(filepath=str(path));new=set(sc.objects)-n0;assert new and all(o.type in ('MESH','EMPTY','ARMATURE')for o in new)
 bpy.context.view_layer.update();ordered=sorted(new,key=depth);spec=[]
 for o in ordered:
  par=o.parent if o.parent in new else None;loc=par.matrix_world.inverted()@o.matrix_world if par is not None else o.matrix_world.copy();spec.append((o,par,loc))
 for o,par,loc in spec:
  if paid not in o.users_collection:paid.objects.link(o)
  for c in list(o.users_collection):
   if c!=paid:c.objects.unlink(o)
  o.parent=par or g;o.matrix_parent_inverse=Matrix.Identity(4);o.matrix_basis=loc
  if 'PieceId'in o:del o['PieceId']
  o['ParentPaidPieceId']=pid
 bpy.context.view_layer.update()
 pts=[];counts={}
 for o in ordered:
  if o.type!='MESH':continue
  o.data.calc_loop_triangles();counts[o.name]=len(o.data.loop_triangles);assert 0<counts[o.name]<20000
  pts.extend(coords(o.matrix_world@v.co)for v in o.data.vertices)
 assert pts and sum(counts.values())==q['Triangles'],(pid,sum(counts.values()),q['Triangles'])
 bb=[[min(v[i]for v in pts)for i in range(3)],[max(v[i]for v in pts)for i in range(3)]]
 b0,b1=q['BoundsBlender'];expected=[[b0[0],b0[2]+.12,13-b1[1]],[b1[0],b1[2]+.12,13-b0[1]]]
 assert max(abs(a-b)for a0,b0 in zip(bb,expected)for a,b in zip(a0,b0))<.00009,(pid,bb,expected)
 g['ActualImportedTriangles']=sum(counts.values());g['ActualBoundsPlotXYZ']=json.dumps(bb,separators=(',',':'))
 r.update({'ActualGroupObjectName':g.name,'ExactWorldTransformBlenderMatrix':[float(a)for rr in g.matrix_world for a in rr],'ActualImportedVisibleMeshLeaves':counts,'ActualImportedPlotBoundsXYZ':bb,'ActualTriangles':sum(counts.values()),'ActualMaxSingleMeshTriangles':max(counts.values()),'ReusedSameVerifiedRawMeshData':False})
 return g
changes=[];retained=[]
for pid in sorted(aids):
 q=M['Near']['Pieces'][pid];path=artist/q['File'];assert sha(path)==q['SHA256']
 r=rows[pid];oldh=r['RawSHA256'];g=groups[pid];assert g['RawSHA256']==oldh
 assert r['PlotOriginXYZ']==M['TankOriginPlotXYZ']and r['YawDegrees']==M['TankYaw']
 r.update({'SourcePath':str(path.relative_to(A)),'RawSHA256':q['SHA256'],'ExpectedActualTriangles':q['Triangles'],'TankManifestSHA256':mh,'VisualRole':q['Role']})
 if oldh==q['SHA256']:
  assert r['ActualTriangles']==q['Triangles'];g['RawSourceRelativePath']=r['SourcePath'];retained.append(pid)
 else:
  remove_group(g);groups[pid]=rawplacement(pid,path,r,q);changes.append({'PieceId':pid,'PredecessorRawSHA256':oldh,'NewRawSHA256':q['SHA256']})
assert len(changes)==62 and len(retained)==17
print('APEX EXACT TARGETED PAID UPDATE',len(changes),len(retained),flush=True)
# Re-seat the single existing approved Miremaw source preview. Scale is
# derived from the actual neutral LOD1 measurements and expanded proposed
# physical wet box. No live marker, ownership, capacity or fit activation.
C=L['ConditionalSpecimenExamplesSeparate'];example=next(r for r in C['ActualExamples']if r['TankId']=='TankApexA');oldexample=dict(example)
g=next(o for o in sc.objects if o.get('ConditionalSpecimenExampleId')=='TankApexA_MIREMAW')
assert g['RawSHA256']==example['ActualSourceRawSHA256']
mc=load(A/'creatures/CREATURE_ART_MANIFEST.json',C['ExactCreatureManifestSHA256'])
cr=next(x for x in mc['art']if x['species']=='MIREMAW');v=next(q for q in cr['variants']if q['assetName']==cr['key']+'_LOD1');assert sha(A/'creatures'/v['path'])==v['sha256']==g['RawSHA256']
def evaluated_points(g):
 bpy.context.view_layer.update();dg=bpy.context.evaluated_depsgraph_get();pts=[]
 for o in g.children_recursive:
  if o.type!='MESH':continue
  ev=o.evaluated_get(dg);m=ev.to_mesh();pts.extend(ev.matrix_world@vv.co for vv in m.vertices);ev.to_mesh_clear()
 return pts
def bb(points):return [[min(p[i]for p in points)for i in range(3)],[max(p[i]for p in points)for i in range(3)]]
sc.frame_set(1);oldworld=evaluated_points(g);local=[g.matrix_world.inverted()@p for p in oldworld];a,b=bb(local);center=Vector(tuple((x+y)*.5 for x,y in zip(a,b)))
lo=M['PhysicalExpandedWetBoundsBlenderLo'];hi=M['PhysicalExpandedWetBoundsBlenderHi'];tx,tz,ty=[y-x for x,y in zip(lo,hi)];Lx,Wz,Hy=v['measuredRestDimensionsBlenderXYZ']
scale=min(24/Lx,tz*.84/Lx,ty*.86/Hy,tx*.59/Wz);wc=Vector(tuple((x+y)*.5 for x,y in zip(lo,hi)));T=Matrix.Translation((0,-13,.12))
g.matrix_world=T@Matrix.Translation(wc)@Matrix.Rotation(math.radians(-90),4,'Z')@Matrix.Scale(scale,4)@Matrix.Translation(-center)
bpy.context.view_layer.update();world=evaluated_points(g);B=bb([T.inverted()@p for p in world]);reserve=min(min(B[0][i]-lo[i],hi[i]-B[1][i])for i in range(3));assert reserve>.30
oldlo,oldhi=M['WetBoundsBlenderLo'],M['WetBoundsBlenderHi'];oldreserve=min(min(B[0][i]-oldlo[i],oldhi[i]-B[1][i])for i in range(3));assert oldreserve>.10
g['ExpandedWetSourcePreviewOnly']=True;g['NoLiveWetMarkerChange']=True
example.update({'CanonicalExhibitFitScale':scale,'ScaleDefinition':'Illustrative rest-dimension fit in actual artist expanded source-only wet, not active runtime marker','ExactActualLOD1RestDimensionsBlenderXYZ':v['measuredRestDimensionsBlenderXYZ'],'ActualEvaluatedSourcePoseVertices':len(world),'ActualEvaluatedWetLocalBoundsBlender':B,'ExactWetLocalVolumeBlender':[lo,hi],'MinimumActualWetClearance':reserve,'PredecessorCanonicalWetVolumeBlender':[oldlo,oldhi],'MinimumActualWetClearanceInPriorCanonicalVolume':oldreserve,'ExpandedMarkerPlotXYZSourceOnly':M['ProposedExpandedWetMarkerPlotXYZ'],'ActualWorldBoundsBlender':bb(world),'ExactModelGroupTransform':[float(a)for rr in g.matrix_world for a in rr]})
assert len(C['ActualExamples'])==10
print('APEX EXACT RESEATED ACTUAL MIREMAW VISUAL',len(world),scale,reserve,oldreserve,flush=True)
# Re-check every non-Apex bought group + optional mesh soup/matrix. This is
# actual pre/post source fingerprint, not merely comparison of ledger rows.
after={k:mf(g)for k,g in {**{k:g for k,g in groups.items()if k not in aids},**opts}.items()}
assert before==after and len(before)==820
for i in range(10):
 a=C['ActualExamples'][i]
 for b in C['ActualExamples'][i+1:]:
  assert any(a['ActualWorldBoundsBlender'][1][k]<b['ActualWorldBoundsBlender'][0][k]or b['ActualWorldBoundsBlender'][1][k]<a['ActualWorldBoundsBlender'][0][k]for k in range(3))
roots=[o for o in sc.objects if 'PieceId'in o];assert len(roots)==884 and {o['PieceId']for o in roots}==set(rows)
# Remove only now-unused unlinked data from the retired Apex raw assets;
# no original unchanged group or mesh may disappear.
for ds in (bpy.data.meshes,bpy.data.materials):
 for o in list(ds):
  if o.users==0:ds.remove(o)
bpy.context.preferences.filepaths.save_version=0
out=R/'delivery/UnifiedAquarium_884_IndividualPaid_ApexExpanded_SourceMaster.blend';bpy.ops.wm.save_as_mainfile(filepath=str(out),compress=True)
L.update({'HistoricalPredecessorMasterSHA256':sha(master),'HistoricalPredecessorPlacementLedgerSHA256':sha(p0),'ExactMasterBlendRelative':str(out.relative_to(R)),'ExactMasterBlendSHA256':sha(out),'ActualImportedPaidMeshes':sum(len(v['ActualImportedVisibleMeshLeaves'])for v in rows.values()),'ActualPaidTriangles':sum(v['ActualTriangles']for v in rows.values()),'ActualMaximumIndividualImportedMeshTriangles':max(v['ActualMaxSingleMeshTriangles']for v in rows.values()),'ActualDistinctRawFileHashesImported':len({r['RawSHA256']for r in list(rows.values())+list(L['OptionalDecorExamplesSeparateRows'].values())}),'ExpandedApexSourceOnlyArtistManifestSHA256':mh,'ExpandedApexActualRawGeometryProofSHA256':sha(proof),'Unchanged805PaidAnd15OptionalActualFingerprintCount':len(after),'Unchanged805PaidAnd15OptionalActualFingerprintSHA256':hashlib.sha256(json.dumps(after,sort_keys=True).encode()).hexdigest(),'ActualChangedApexRawPieceIds':changes,'ActualIdenticalReboundApexPieceIds':retained,'NoApprovedNativeWetMarkerOrRuntimeCapacityChange':True})
p=D/'ACTUAL_884_INDIVIDUAL_PAID_PLACEMENT_LEDGER.json';p.write_text(json.dumps(L,indent=2)+'\n')
print('FINAL EXPANDED APEX ACTUAL SOURCE MASTER',len(roots),L['ActualImportedPaidMeshes'],L['ActualPaidTriangles'],L['ActualMaximumIndividualImportedMeshTriangles'],out.stat().st_size,sha(out),sha(p),flush=True)
