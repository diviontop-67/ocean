"""Exact actual static visual batches after every individual constituent is
owned, source art optimization proof only. Original purchase raw pieces
remain independently available. No colliders, gate or runtime modifications."""
import bpy,sys,json,math,hashlib,struct,collections
from pathlib import Path
from mathutils import Vector
sys.path.insert(0,str(Path(__file__).resolve().parent))
from roof_contract import *
from plan_completed_section_batches import batch_plan,prove_entitlement
T=sys.argv[sys.argv.index('--')+1];s='_LOD1' if T=='LOD1'else '';LP=ROOT/'reports'/('UNIFIED_SHELL_'+T+'_ACTUAL_MODEL_LEDGER.json');L=json.loads(LP.read_text());assert L['RawPiecesExported']
master=ROOT/L['MasterBlend'];assert sha(master)==L['MasterBlendSHA256'];bpy.ops.wm.open_mainfile(filepath=str(master));sc=bpy.context.scene;obs={o.get('PieceId'):o for o in sc.objects if 'PieceId'in o}
groups,unbatched=batch_plan();entChecks,full=prove_entitlement(groups,unbatched);out={}
def tri_verts(o,offset=Vector((0,0,0))):
 o.data.calc_loop_triangles();v=[o.matrix_world@a.co+offset for a in o.data.vertices]
 return [(o.data.materials[q.material_index].name.split('.')[0],tuple(sorted(tuple(v[i])for i in q.vertices)))for q in o.data.loop_triangles]
# Float32 world offsets on individually reimported raw batch may differ at a
# rounding boundary; match actual every triangle/material with robust
# candidate centroid bins and strict geometric tolerance, not counts only.
def check_geometry(expected,actual):
 bins=collections.defaultdict(list)
 def key(m,t):
  c=[sum(v[k]for v in t)/3 for k in range(3)]
  return (m,*(math.floor(v*1000)for v in c))
 for m,t in expected:bins[key(m,t)].append(t)
 worst=0.
 for m,t in actual:
  _,x,y,z=key(m,t);found=None
  for dx in(-1,0,1):
   for dy in(-1,0,1):
    for dz in(-1,0,1):
     kk=(m,x+dx,y+dy,z+dz);ls=bins.get(kk,[])
     for n,e in enumerate(ls):
      # Sorted vertex order can swap when collinear near-identical X; all
      # triangles use true vertex coordinates, permit any permutation.
      delta=min(max(abs(a-b)for va,vb in zip(t,ee)for a,b in zip(va,vb))for ee in __import__('itertools').permutations(e))
      if delta<.00005:found=(kk,n,delta);break
     if found:break
    if found:break
   if found:break
  assert found,(m,t,'raw batch triangle not in actual individually paid source')
  k,n,d=found;bins[k].pop(n);worst=max(worst,d)
 assert all(not v for v in bins.values()),'raw batch missing actual source triangle'
 return worst
for group,ids in groups.items():
 vs=[];fs=[];mi=[];mats=[];mab={};expected=[]
 for pid in ids:
  o=obs[pid];o.data.calc_loop_triangles();start=len(vs);vs.extend(o.matrix_world@v.co for v in o.data.vertices);expected.extend(tri_verts(o))
  for q in o.data.loop_triangles:
   material=o.data.materials[q.material_index]
   if material.name not in mab:mab[material.name]=len(mats);mats.append(material)
   fs.append(tuple(start+i for i in q.vertices));mi.append(mab[material.name])
 lo=[min(v[i]for v in vs)for i in range(3)];hi=[max(v[i]for v in vs)for i in range(3)];origin=Vector(((lo[0]+hi[0])/2,(lo[1]+hi[1])/2,lo[2]))
 assert len(fs)==sum(L['Rows'][k]['SourceTriangles']for k in ids)<20000,(group,len(fs))
 name='AQ_CompletedVisual_'+group+s;mesh=bpy.data.meshes.new(name+'_Geometry');mesh.from_pydata([v-origin for v in vs],[],fs);mesh.update()
 for material in mats:mesh.materials.append(material)
 for q,i in zip(mesh.polygons,mi):q.material_index=i
 o=bpy.data.objects.new(name,mesh);sc.collection.objects.link(o);o['VisualProofOnly']=True;o['RequiresAllExactPaidIds']=json.dumps(ids,separators=(',',':'));o['NoColliderAuthority']=True
 path=ROOT/'delivery'/'optional_completed_visual_batches'/T/(name+'.glb');path.parent.mkdir(parents=True,exist_ok=True);bpy.ops.object.select_all(action='DESELECT');o.select_set(True);bpy.context.view_layer.objects.active=o
 kwargs=dict(filepath=str(path),export_format='GLB',use_selection=True,export_yup=True,export_animations=False,export_extras=True,export_apply=True);props=bpy.ops.export_scene.gltf.get_rna_type().properties;bpy.ops.export_scene.gltf(**{k:v for k,v in kwargs.items()if k in props.keys()})
 raw=path.read_bytes();n=struct.unpack_from('<I',raw,12)[0];doc=json.loads(raw[20:20+n]);assert len(doc['meshes'])==1
 prs=doc['meshes'][0]['primitives'];tri=sum(doc['accessors'][a['indices']]['count']//3 for a in prs);assert tri==len(expected)
 before=set(sc.objects);bpy.ops.import_scene.gltf(filepath=str(path));new=set(sc.objects)-before;mm=[k for k in new if k.type=='MESH'];assert len(mm)==1;got=tri_verts(mm[0],origin);assert len(got)==len(expected);err=check_geometry(expected,got)
 out[group]={'OptionalVisualBatchKey':name,'RequiresAllExactPaidPieceIds':ids,'ExactSourceIndividualRawSHA256s':{k:L['Rows'][k]['RawSHA256']for k in ids},'ActualRawPath':str(path.relative_to(ROOT)),'ActualRawSHA256':sha(path),'ActualRawBytes':path.stat().st_size,'ActualReimportMatchedEveryTriangleAndMaterial':len(got),'ActualMaximumWorldCoordinateDelta':err,'ActualGLTFMaterialPrimitives':len(prs),'PlotOriginXYZ':[origin.x,origin.z,-origin.y],'ActualTriangleCount':tri,'NativeAssetId':None}
 for z in new|{o}:bpy.data.objects.remove(z,do_unlink=True)
 print('Completed visual batch',T,group,len(ids),tri,err,flush=True)
# Native mesh primitive estimate deliberately conservative only. Actual
# imported native MeshParts remain pending verified Studio measurement.
rawp=json.loads((ROOT/'reports'/f'UNIFIED_SHELL_{T}_ACTUAL_RAW_REIMPORT_PROOF.json').read_text())
indprim=rawp['ActualGLTFPrimitiveCount'];otherprim=sum(rawp['ActualRows'][k]['ActualGLTFPrimitives']for k in unbatched)
batchprim=sum(r['ActualGLTFMaterialPrimitives']for r in out.values())+otherprim
assert sum(r['ActualTriangleCount']for r in out.values())+sum(L['Rows'][k]['SourceTriangles']for k in unbatched)==L['TotalTriangles']
data={'Tier':T,'ExactMasterSHA256':sha(master),'ExactPlanSHA256':sha(LAYOUT_PATH),'ExactCatalogueSHA256':sha(PIECES_PATH),'ActualAllPaidArchitecturalPieces':327,'ActualOptionalSourceGroups':len(out),'AlwaysIndividualPortalCount':len(unbatched),'ActualAllOwnedAndMissingPieceCoverageChecks':entChecks,'AllPaidGeometryExactlyPreserved':True,'RawSourceMeshCountPerPlotIndividual':327,'FullyPurchasedOptionalGroupedSourceMeshCountPerPlot':full,'FullyPurchasedOptionalGroupedSourceMeshCountSixPlots':6*full,'ConservativeNativeMaterialPrimitiveMeshPartEstimatePerPlotIndividual':indprim,'ConservativeNativeMaterialPrimitiveMeshPartEstimatePerPlotGrouped':batchprim,'ConservativeNativeMaterialPrimitiveMeshPartEstimateSixPlotsIndividual':6*indprim,'ConservativeNativeMaterialPrimitiveMeshPartEstimateSixPlotsGrouped':6*batchprim,'ActualTrianglesPerPlot':L['TotalTriangles'],'ActualTrianglesSixPlots':6*L['TotalTriangles'],'ActualMaxBatchMeshTriangles':max(v['ActualTriangleCount']for v in out.values()),'PreserveIndividualPartialAssetsAndCollisionAuthority':True,'BatchOnlyWhenAllExactConstituentsOwnedAndNativeVerifiedReady':True,'NoNativeVerifiedOrPublished':True,'Groups':out,'AlwaysIndividualPortalPieces':unbatched}
path=ROOT/'reports'/('UNIFIED_COMPLETED_VISUAL_BATCHES_'+T+'_ACTUAL_PROOF.json');path.write_text(json.dumps(data,indent=2)+'\n');print('EXACT OPTIONAL SOURCE BATCHES',T,len(out),full,batchprim,indprim,data['ActualTrianglesPerPlot'],sha(path),flush=True)
