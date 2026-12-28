"""Seal only exact accepted current new source art, not historical or game
runtime assets. All receipts tied to exact three raw variants and one source
contact; no native activation. Run after human visual review."""
import json,hashlib
from pathlib import Path
R=Path(__file__).resolve().parents[1];A=R.parent;sha=lambda p:hashlib.sha256(p.read_bytes()).hexdigest()
read=lambda p:json.loads(p.read_text())
w=R/'ACTUAL_RIVER_21_CONTINUOUS_RAW_WEIGHTED_FIT_PROOF.json';W=read(w);samples=R/'ACTUAL_CURRENT_RIVER_SOURCE_ANGLE_SAMPLES.json';assert sha(samples)==W['ActualSourceSampleSHA256'] and W['ActualLODVariants']==21
raw={q['Variant']:q for q in W['Rows']};assert len(raw)==21
contact=R/'preview/AdvancedRiver7_Actual_Contact.png';meta=contact.with_suffix('.json');M=read(meta);rr=R/'preview/AdvancedRiver7_Actual_Source_Raw.png';rm=rr.with_suffix('.json');assert M['ExactContactSHA256']==sha(contact) and M['RawSourceRenderSHA256']==sha(rr) and M['ExactRawMetadataSHA256']==sha(rm)
preview={q['ProposedSpeciesId']:q for q in M['ActualSevenModelRows']};assert len(preview)==7
files=[Path(__file__).resolve(),w,samples,contact,meta,rr,rm]+[R/'source'/x for x in ('build_advanced_river_fish.py','verify_fresh_reimport.py','verify_integrated_eyes.py','sample_fallback_motion.luau','verify_raw_continuous_weighted.py','render_advanced_river_contact.py','label_advanced_river_contact.py')]
rows=[];maxtri=near=middle=far=clips=poses=0
for d in sorted((R/'models').iterdir()):
 if not d.is_dir():continue
 key=d.name;man=d/(key+'_ArtistManifest.json');m=read(man);lodproof=d/(key+'_AllLODs_Verified.json');lp=read(lodproof);assert m['SourceOnly'] and not m['NativeStudioVerified'] and m['NoLiveCatalogSpawnLootPriceOrAuthority'] and len(m['Variants'])==len(lp['variants'])==3
 tex=d/'textures'/(key+'_BaseColor.png');blend=d/(key+'.blend');assert sha(tex)==m['OriginalPigmentSHA256'] and blend.read_bytes()[:7]==b'BLENDER'
 files += [man,lodproof,tex,blend]
 details=[]
 for i,v in enumerate(m['Variants']):
  name=key+(''if i==0 else '_LOD'+str(i));p=d/(name+'.glb');stats=d/(name+'_stats.json');sv=read(stats);fp=d/(name+'_Verification.json');f=read(fp);ep=d/(name+'_EyeTopology_Verified.json');e=read(ep);r=raw[name];digest=sha(p)
  assert sv==v and sv['sha256']==f['sha256']==e['sha256']==r['RawSHA256']==digest
  assert sv['triangles']==f['triangles'] and f['largest_mesh']<20000 and f['cleanBlenderReimport'] and not f['nativeStudioVerified'] and f['degenerate_faces']==0 and len(f['animations'])==7
  assert e['sharedSkullEyePositions']>=8 and min(q['visibility']['outward']['fraction']for q in e['eyes'])>.85 and r['ActualContinuousSphereReserveAgainstCurrentGenericCellBound']>0
  assert f['max_weight_error']<.002 and f['max_influences']<=4
  if i==0:assert preview[m['ProposedSpeciesId']]['ExactActualNearGLBSHA256']==digest;near+=f['triangles']
  elif i==1:middle+=f['triangles']
  else:far+=f['triangles']
  maxtri=max(maxtri,f['largest_mesh']);clips+=len(f['animations']);poses+=sum(q['samples']for q in f['animations'])
  details.append({'ActualLOD':i,'GLBFile':str(p.relative_to(R)),'GLBSHA256':digest,'ActualTriangles':f['triangles'],'LargestSingleImportedMeshTriangles':f['largest_mesh'],'ActualSkeletonBones':f['bone_count'],'ActualRestDimensionsBlenderXYZ':f['rest_dims_Blender_X_Y_Z'],'FreshReimportProofSHA256':sha(fp),'SharedEyeTopologyProofSHA256':sha(ep),'ContinuousFallbackProofRowsVariant':name})
  files.extend((p,stats,fp,ep))
 assert details[0]['ActualTriangles']>details[1]['ActualTriangles']>details[2]['ActualTriangles']
 rows.append({'ProposedSpeciesId':m['ProposedSpeciesId'],'SourceVisualKey':key,'DisplayName':m['DisplayName'],'FreshwaterTaxon':m['ReferenceTaxon'],'PrimaryMorphologyReference':m['Reference'],'ActualEditableMasterSHA256':sha(blend),'ActualModelManifestSHA256':sha(man),'ActualLODProofSHA256':sha(lodproof),'Variants':details})
assert len(rows)==7 and clips==147 and len({x['ProposedSpeciesId']for x in rows})==7
assert W['HypotheticalRiverSingleFitCasesRequiringDifferentAdmissionOrReservedCell']==[]
deps=[A/'starter_fish_original/source/shared_authoring_primitives.py',A/'starter_fish_original/source/build_starter_fish.py',A/'aquarium_planning/multifish_independent_qa/audit_reserved_raw_weighted_exhibit.py']
summary={'SourceOnly':True,'NativeStudioVerified':False,'NativePublished':False,'NoActivationOrNewStatsOwnershipPricesSpawnOrLoot':True,'SevenOriginalAdvancedRiverFamilies':7,'ActualThreeSkinnedLODModelsEach':21,'NearTriangles':near,'LOD1Triangles':middle,'LOD2Triangles':far,'ActualMaximumImportedMeshTriangles':maxtri,'SevenActualClipLoopsEachRawVariant':clips,'ActualFreshBlenderAuthoredWeightedPoseSamples':poses,'ActualExactSourceCurrentWeightedPoseEvaluations':W['ActualExactWeightedPoseEvaluations'],'ActualExactSourceCurrentWeightedVertexEvaluations':W['ActualWeightedVertexEvaluations'],'MinimumContinuousCurrentGenericCellSphereReserve':W['MinimumContinuousGenericCellSphereReserve'],'ActualContactSHA256':sha(contact),'ContinuousRawProofSHA256':sha(w),'OriginalAlreadyAuthoredHelperDependencies':[{'RelativeOceanArtFile':str(p.relative_to(A)),'SHA256':sha(p)}for p in deps],'ActualRows':rows}
report=R/'ADVANCED_RIVER_7_EXACT_SOURCE_ART_MANIFEST.json';report.write_text(json.dumps(summary,indent=2)+'\n');files.append(report)
assert len(files)==len(set(files))
allow=R/'ADVANCED_RIVER_7_EXACT_TRANSFER_ALLOWLIST.json';receipt={'SourceOnly':True,'NoWIPOrPriorAssetChanges':True,'ExactFamilyCount':7,'ExactFreshRawGLBCount':21,'ExactFileCount':len(files),'ExactTotalBytes':sum(p.stat().st_size for p in files),'ExactAssetManifestSHA256':sha(report),'Files':[{'File':str(p.relative_to(R)),'SHA256':sha(p),'Bytes':p.stat().st_size}for p in files]}
allow.write_text(json.dumps(receipt,indent=2)+'\n');print('ADVANCED RIVER SEAL',sha(report),sha(allow),len(files),receipt['ExactTotalBytes'],near,middle,far,maxtri,clips,poses)
