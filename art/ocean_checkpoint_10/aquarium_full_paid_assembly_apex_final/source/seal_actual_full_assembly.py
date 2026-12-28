"""Seal only the new root-reviewed actual 884 source assembly and its one
grouped current image. No historical predecessor or duplicated raw assets."""
import json,hashlib,sys,argparse,struct
from pathlib import Path
R=Path(__file__).resolve().parents[1];A=R.parent;D=R/'reports';P=R/'previews'
def sha(p):return hashlib.sha256(Path(p).read_bytes()).hexdigest()
ap=argparse.ArgumentParser();ap.add_argument('--root-reviewed-contact',action='store_true');ap.add_argument('--independent-master-proof',required=True);ap.add_argument('--independent-master-sha',required=True);args=ap.parse_args();assert args.root_reviewed_contact
lp=D/'ACTUAL_884_INDIVIDUAL_PAID_PLACEMENT_LEDGER.json';l=json.loads(lp.read_text());master=R/l['ExactMasterBlendRelative']
assert sha(master)==l['ExactMasterBlendSHA256']=='66c6b11ee7f2d0f5f34583c2c44988ae9a74cb402b0169bc5354fb6438333d5e'
assert sha(lp)=='1da3b5f4a76ef147f790255e08683d06e8a1079b6c44969508527bcc5d1d141c'
assert l['ActualCompleteUniquePaidRootCount']==len(l['PaidRows'])==884
assert l['ActualPaidTriangles']==218960 and l['ActualImportedPaidMeshes']==1332 and l['ActualMaximumIndividualImportedMeshTriangles']==10948
assert l['OptionalDecorExamplesSeparateCount']==15 and l['Unchanged805PaidAnd15OptionalActualFingerprintCount']==820
assert len(l['ActualChangedApexRawPieceIds'])==62 and len(l['ActualIdenticalReboundApexPieceIds'])==17
assert sum(r.get('TankId')=='TankApexA' for r in l['PaidRows'].values())==79
assert l['NoApprovedNativeWetMarkerOrRuntimeCapacityChange']
for r in list(l['PaidRows'].values())+list(l['OptionalDecorExamplesSeparateRows'].values()):assert sha(A/r['SourcePath'])==r['RawSHA256']
p=A/args.independent_master_proof;v=json.loads(p.read_text());assert sha(p)==args.independent_master_sha
assert v['ExactMasterBlendSHA256']==l['ExactMasterBlendSHA256']and v['ActualIndividuallyPaidPieceGroups']==884 and v['Checks']>=14554
m=D/'ACTUAL_CONDITIONAL_MULTIPLE_FISH_PREVIEW_PROOF.json';md=json.loads(m.read_text())
assert md['OriginalPaidMasterSHA256']==l['ExactMasterBlendSHA256']and len(md['AdditionalActualCompatibleExamples'])==12 and sum(md['CountsByTankIllustrativeNotOwnership'].values())==22
assert md['MinimumAdditionalActualWetClearance']>=.14 and md['MinimumAdditionalActualConservativeAABBSeparation']>=.15 and md['CountsByTankIllustrativeNotOwnership']['TankApexA']==1
for q in md['AdditionalActualCompatibleExamples']:assert sha(A/q['ExactApprovedRawSourcePath'])==q['ActualRawSHA256']
fp=A/'aquarium_planning/multifish_independent_qa/ACTUAL_EXPANDED_APEX_FINAL_350_PAID_BINDINGS_AND_22_PREVIEW_FIT_AUDIT.json';fv=json.loads(fp.read_text())
assert sha(fp)=='41ff489ba5634006ecb579427192534043a5e059e6114e97e275b94dae7fa1e1'and fv['ExactActualMasterSHA256']==sha(master)and fv['ExactActualMasterLedgerSHA256']==sha(lp)and fv['ExactAdditionalTransientPreviewProofSHA256']==sha(m)and fv['ActualTankPaidIDsIndependentlyChecked']==350 and fv['ActualSeparateSpecimenPreviewCount']==22 and fv['All350IndividualExactRawPathHashAndTransformMatch'] and fv['All22ActualPreviewAABBsPositivePairSeparation']
c=D/'CONDITIONAL_SPECIMEN_SCALE_LABEL_CLARIFICATION.json';cv={'ExactPaidMasterSHA256':l['ExactMasterBlendSHA256'],'ExactCurrentPlacementLedgerSHA256':sha(lp),'ExactTransientMultipleFishProofSHA256':sha(m),'ScaleClarification':'The nine immutable ordinary conditional previews and twelve transient additional illustrative fish use the canonical Fit formula on measured evaluated frame-one GLB geometry rather than exact active runtime neutral/rest CellFit. Their positive measured vertex wet clearance and conservative separation are actual. Revised Apex Miremaw uses exact neutral LOD1 rest dimensions and the expanded verified physical source wet volume; all evaluated geometry also fits the prior canonical wet volume. No proposed expanded marker, ownership, fit cap or active specimen capacity is granted. All examples are source-preview-only, no runtime/native claim.','NoRuntimeAuthorityOrOwnershipClaim':True,'SourcePreviewOnly':True};c.write_text(json.dumps(cv,indent=2)+'\n')
r=D/'ACTUAL_884_PREVIEW_Section_PROOF.json';rp=json.loads(r.read_text());assert rp['ActualMasterSourceSHA256']==l['ExactMasterBlendSHA256']and rp['ActualPaidPreviewStateCount']==884 and len(rp['ActualOptionalPaidExamplesShown'])==15 and len(rp['ActualConditionalSpecimenExamplesShown'])==22 and len(rp['ActualPaidFixturePositionPreviewIlluminationIds'])==32
rawimg=R/rp['ActualSourceRenderRelative'];assert sha(rawimg)==rp['ActualSourceRenderSHA256'];original=R/rp['ActualUnfilteredCorrectedRenderRelative'];assert sha(original)==rp['ActualUnfilteredCorrectedRenderSHA256']
g=D/'ACTUAL_FINAL_GROUPED_CONTACT_PROOF.json';gg=json.loads(g.read_text());contact=P/'UnifiedAquarium_Final_Actual_GroupedContact.png';assert sha(contact)==gg['ActualFinalContactSHA256']and gg['ExactCompletePaidAssemblyMasterSHA256']==l['ExactMasterBlendSHA256']
assert rp['NativePNGMetadataSanitation']['ActualImagePixelsUnchangedByPNGMetadataSanitation'] and rp['PreviewOnlyColorAndDenoiseCorrection']['NoSourceModelMaterialsGeometryOrFixturePositionsChanged']
def check_png_meta(path):
 b=path.read_bytes();assert b[:8]==b'\x89PNG\r\n\x1a\n';i=8;types=[]
 while i<len(b):
  n,t=struct.unpack_from('>I4s',b,i);types.append(t);i+=n+12
 assert i==len(b)and not set(types)&{b'tEXt',b'zTXt',b'iTXt',b'eXIf',b'tIME'}
 return [t.decode('ascii')for t in sorted(set(types))]
assert rp['ActualUnfilteredPNGMetadataSanitation']['ActualImagePixelsUnchangedByPNGMetadataSanitation']
pngmeta={rawimg.name:check_png_meta(rawimg),original.name:check_png_meta(original),contact.name:check_png_meta(contact)}
apex=next(x for x in l['ConditionalSpecimenExamplesSeparate']['ActualExamples']if x['TankId']=='TankApexA')
assert apex['MinimumActualWetClearance']>1 and apex['MinimumActualWetClearanceInPriorCanonicalVolume']>.10
allow=[master,lp,m,c,r,original,rawimg,g,contact,R/'README.md']+sorted((R/'source').glob('*.py'))
out={'Schema':'UnifiedModernAquariumCompleteActual884ExpandedApexSourceAssemblyV2','FullArtistAssemblyVisualApproved':True,'NativeVerified':False,'NativePublished':False,'NoOwnedPlayerProfileOrPriceOrSpawnChange':True,'ExactMasterBlendSHA256':l['ExactMasterBlendSHA256'],'ExactMasterBytes':master.stat().st_size,'ExactPlacementLedgerSHA256':sha(lp),'HistoricalPredecessorMasterSHA256NotTransferred':l['HistoricalPredecessorMasterSHA256'],'ActualIndividuallyPaidPieceGroups':884,'ActualImportedMeshLeaves':l['ActualImportedPaidMeshes'],'ActualPaidNearTriangles':l['ActualPaidTriangles'],'ActualMaxPaidMeshTriangles':l['ActualMaximumIndividualImportedMeshTriangles'],'ActualChangedApexPaidPieceRawCount':62,'ActualIdenticalApexPaidPieceRawCount':17,'ActualUnchangedOtherPaidAndOptionalGroupFingerprints':820,'ExpandedApexActualArtistManifestSHA256':l['ExpandedApexSourceOnlyArtistManifestSHA256'],'ExpandedApexActualWetSourceOnlyStuds':[20,11,28.8],'ExpandedApexMarkerNotNativeActivated':True,'ActualSeparateOptionalPaidDecorationExamples':15,'ActualSeparateConditionalPreviewFishMaster':10,'ActualSeparateConditionalAdditionalFishRenderOnly':12,'ActualExampleFishRenderTotal':22,'ActualGiantPreviewWetClearance':apex['MinimumActualWetClearance'],'ActualGiantPreviewPriorCanonicalWetClearance':apex['MinimumActualWetClearanceInPriorCanonicalVolume'],'NoCurrentRuntimeCapacityClaim':True,'ActualRawProofExternalReference':{'RelativePath':str(p.relative_to(A)),'SHA256':sha(p),'ActualIndependentChecks':v['Checks']},'Independent350PaidAnd22FishProofReference':{'RelativePath':str(fp.relative_to(A)),'SHA256':sha(fp),'ActualPaidTankIDs':350,'ActualConditionalPreviewFish':22},'FinalImagePNGMetadataCleanChunkTypes':pngmeta,'ActualConditionalMultipleFishProofSHA256':sha(m),'PreviewFitScaleClarificationSHA256':sha(c),'ActualOneGroupedContactSHA256':sha(contact),'ActualSanitizedOriginalCorrectedRenderSHA256':sha(original),'ActualNonGenerativeDenoisedRenderSHA256':sha(rawimg),'ActualFileAllowlist':[{'RelativePath':str(z.relative_to(R)),'SHA256':sha(z),'Bytes':z.stat().st_size}for z in sorted(set(allow))]}
q=R/'ACTUAL_FULL_AQUARIUM_884_SOURCE_ASSEMBLY_MANIFEST.json';q.write_text(json.dumps(out,indent=2)+'\n');print('SEALED COMPLETE ACTUAL EXPANDED APEX 884 SOURCE',len(allow),sha(q))
