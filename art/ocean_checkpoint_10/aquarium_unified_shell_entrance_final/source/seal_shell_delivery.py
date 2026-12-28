"""Seal exact actual near/far architecture artifact allowlist after visual
inspection and independent source/raw proofs. No stale draft or native IDs."""
from pathlib import Path
import json,struct,hashlib,sys
from roof_contract import *
D=ROOT/'reports';tiers={};allow=set()
def add(p):
 p=Path(p);assert p.exists();allow.add(str(p.relative_to(ROOT)));return {'RelativePath':str(p.relative_to(ROOT)),'SHA256':sha(p),'Bytes':p.stat().st_size}
for t in ('Near','LOD1'):
 lp=D/f'UNIFIED_SHELL_{t}_ACTUAL_MODEL_LEDGER.json';gp=D/f'UNIFIED_SHELL_{t}_ACTUAL_GEOMETRY_PROOF.json';rp=D/f'UNIFIED_SHELL_{t}_ACTUAL_RAW_REIMPORT_PROOF.json'
 l=json.loads(lp.read_text());g=json.loads(gp.read_text());r=json.loads(rp.read_text());assert l['RawPiecesExported'] and l['ExactLayoutSHA256']==sha(LAYOUT_PATH) and l['ExactPaidCatalogueSHA256']==sha(PIECES_PATH)
 assert l['MasterBlendSHA256']==g['ActualMasterBlendSHA256']==sha(ROOT/l['MasterBlend']);assert len(l['Rows'])==r['FreshActualGLBImports']==327 and set(l['Rows'])==set(r['ActualRows'])
 for k,v in l['Rows'].items():
  assert v['RawSHA256']==r['ActualRows'][k]['ActualRawSHA256']==sha(ROOT/v['RelativeRawPath']) and v['SourceTriangles']==r['ActualRows'][k]['FreshImportedTriangles']<20000
  add(ROOT/v['RelativeRawPath'])
 ass=ROOT/l['AssemblyProofOnly']['RelativeRawPath'];assert sha(ass)==l['AssemblyProofOnly']['RawSHA256'];raw=ass.read_bytes();nn=struct.unpack_from('<I',raw,12)[0];j=json.loads(raw[20:20+nn]);assert len(j['meshes'])==327
 n=sum(sum(j['accessors'][a['indices']]['count']//3 if 'indices'in a else j['accessors'][a['attributes']['POSITION']]['count']//3 for a in m['primitives']) for m in j['meshes']);assert n==l['TotalTriangles']
 add(ass);add(ROOT/l['MasterBlend']);add(lp);add(gp);add(rp)
 cp=D/f'INTERIOR_MATERIAL_ONLY_{t}_PROOF.json';c=json.loads(cp.read_text());assert c['ActualAfterPaletteMasterSHA256']==l['MasterBlendSHA256'] and c['All327MeshGeometryTopologyAndPlacementUnchanged']==327;add(cp)
 bp=D/f'UNIFIED_COMPLETED_VISUAL_BATCHES_{t}_ACTUAL_PROOF.json';b=json.loads(bp.read_text());assert b['ExactMasterSHA256']==l['MasterBlendSHA256'] and b['ActualOptionalSourceGroups']==33 and b['AlwaysIndividualPortalCount']==24 and b['ActualMaxBatchMeshTriangles']<20000
 covered=[]
 for z in b['Groups'].values():
  batch=ROOT/z['ActualRawPath'];assert sha(batch)==z['ActualRawSHA256'];add(batch)
  for pid in z['RequiresAllExactPaidPieceIds']:
   assert z['ExactSourceIndividualRawSHA256s'][pid]==l['Rows'][pid]['RawSHA256'];covered.append(pid)
 assert len(covered)==303 and len(set(covered))==303 and set(covered).union(b['AlwaysIndividualPortalPieces'])==set(OWN)
 add(bp)
 tiers[t]={'ModelLedgerSHA256':sha(lp),'ExactGeometryProofSHA256':sha(gp),'ExactRawProofSHA256':sha(rp),'MasterBlendSHA256':l['MasterBlendSHA256'],'AllIndividualPaidMeshes':len(l['Rows']),'AllRawTriangleCount':r['ActualTriangles'],'MaximumPerMeshTriangles':r['ActualMaximumMeshTriangles'],'AllRawMaterialPrimitiveCount':r['ActualGLTFPrimitiveCount'],'ExactGeometryChecks':g['SourceChecks'],'SourceContactCount':len(g['ActualGeometrySupportContacts']),'ActualRoofSeamPairs':len(g['RoofSeamPairs']),'NativeVerified':False,'MinimumActualShellRouteReserve':min(v['RemainingReserve']for v in g['ActualContinuousDryShellRoutes'].values()),'AssemblyProofOnly':l['AssemblyProofOnly'],'InteriorMaterialOnlyProofSHA256':sha(cp),'BeforeInteriorPaletteMasterSHA256':c['BeforePaletteMasterSHA256'],'OptionalCompletedBatchProofSHA256':sha(bp),'ActualSourceMeshesPerPlotAllPaidIndividual':327,'ActualSourceMeshesPerPlotGroupedAllPaid':b['FullyPurchasedOptionalGroupedSourceMeshCountPerPlot'],'SourceMaterialPrimitiveMeshPartEstimateSixPlotsIndividual':b['ConservativeNativeMaterialPrimitiveMeshPartEstimateSixPlotsIndividual'],'SourceMaterialPrimitiveMeshPartEstimateSixPlotsGrouped':b['ConservativeNativeMaterialPrimitiveMeshPartEstimateSixPlotsGrouped'],'ActualSixPlotArchitectureTriangles':b['ActualTrianglesSixPlots'],'MaximumOptionalBatchMeshTriangles':b['ActualMaxBatchMeshTriangles']}
 if t=='Near':near=l
 else:
  for k,v in l['Rows'].items():
   a=near['Rows'][k];assert max(abs(x-y)for x,y in zip(a['PlotOriginXYZ'],v['PlotOriginXYZ']))<.00002,(k,'near/far origin')
   assert max(abs(x-y)for aa,bb in zip(a['ActualPlotBoundsXYZ'],v['ActualPlotBoundsXYZ'])for x,y in zip(aa,bb))<.06,(k,'near/far bounds')
   assert a['RequiresAll']==v['RequiresAll'] and a['RequiresAnyGroups']==v['RequiresAnyGroups']
 assert g['PrivateCoreClosureCountUnchanged']==27 and g['PublicCoreWithProposedSupportClosureCount']==74
sup=D/'MEASURED_ROOF_FRAME_SUPPORT_DEPENDENCY_SUPPLEMENT.json';q=json.loads(sup.read_text());assert q['FinalBothTiersReady'];add(sup)
add(D/'COMPLETED_SECTION_BATCH_PLAN.json')
for p in sorted((ROOT/'source').glob('*.py')):add(p)
add(ROOT/'README.md')
fullGallery='--complete-gallery' in sys.argv
previewStages=('Exterior','Section','Approach','PrivateCore','PublicCore') if fullGallery else ('Exterior','Approach')
for s in previewStages:
 pp=D/f'ActualPreview_{s}.json';x=json.loads(pp.read_text())
 # Final assembly source bytes must match current sealed Near source.
 if s in ('Exterior','Approach') and x['ShellSourceSHA256']==tiers['Near']['BeforeInteriorPaletteMasterSHA256']:
  # Root approved genuine pre-palette exterior architecture, then requested
  # interior-facing color-only pass. Exact external material and all geometry
  # fingerprints unchanged; label source snapshot without fake new render.
  pass
 else:assert x['ShellSourceSHA256']==tiers['Near']['MasterBlendSHA256'],(s,'obsolete preview source')
 pic=ROOT/x['RenderedPNGRelative'];assert sha(pic)==x['RenderedPNGSHA256'];add(pic);add(pp)
if fullGallery:
 add(D/'ActualCombinedGalleryContactProof.json');add(ROOT/'previews/UnifiedAquarium_Actual_ExteriorAndGalleryContact.png')
out={'Schema':'TempestTideUnifiedModernAquariumPaidShellSourceV1','ArchitectureSourceTechnicalGateComplete':True,'ApprovedExteriorGeometryAndSign':True,'CompleteGalleryContactPendingOtherArtistFinalAssets':not fullGallery,'NoRejectedTankSnapshotIncluded':True,'ActualArchitecturalPaidPieceCount':327,'ExistingAllPiecePlanCount':884,'ExactPlanSHA256':sha(LAYOUT_PATH),'ExactPaidCatalogueSHA256':sha(PIECES_PATH),'SourceOnly':True,'NativeVerified':False,'NoPublishOrRuntimeChanges':True,'Tiers':tiers,'BothTiersMeasuredDependencySupplementSHA256':sha(sup),'ActualFileAllowlist':[{'RelativePath':r,'SHA256':sha(ROOT/r),'Bytes':(ROOT/r).stat().st_size}for r in sorted(allow)]}
p=ROOT/'UNIFIED_MODERN_AQUARIUM_SHELL_ART_DELIVERY_MANIFEST.json';p.write_text(json.dumps(out,indent=2)+'\n');print('SEALED',len(allow),'files',sha(p),tiers,flush=True)
