"""Strict source-only transfer seal for the six separately authored fish."""
from pathlib import Path
import json,sys,hashlib,struct,math
R=Path(__file__).resolve().parents[1];sys.path.insert(0,str(Path(__file__).resolve().parent));from species import SPEC
def sha(p):return hashlib.sha256(Path(p).read_bytes()).hexdigest()
def rd(p):return json.loads(Path(p).read_text())
def record(p):p=Path(p);return {'RelativePath':str(p.relative_to(R)),'SHA256':sha(p),'Bytes':p.stat().st_size}
assert '--root-reviewed-actual-contact' in sys.argv
rawp=R/'reports/RAW_GLTF_GATE.json';raw=rd(rawp);rg={r['key']:r['tiers']for r in raw['rows']};assert set(rg)=={s['key']for s in SPEC.values()} and len(rg)==6
cp=R/'reports/ACTUAL_DEEP_WATER_SIX_CONTACT_SOURCE_PROOF.json';contact=rd(cp);gp=R/'reports/ACTUAL_DEEP_WATER_SIX_GROUPED_CONTACT_PROOF.json';group=rd(gp)
img=R/'previews/DeepWaterSix_ActualGroupedContact.png';ri=R/contact['RawContactImageRelative'];assert sha(img)==group['GroupedContactSHA256']=='d3f0895991065116a3e78744cb62540a3c7720e4de55ea8c8865a9d14d79bd97'and sha(cp)==group['ActualSourceContactProofSHA256']and sha(ri)==contact['RawContactImageSHA256']
assert [x['DisplayName']for x in contact['ActualFreshNearRawModels']]==[s['display']for s in SPEC.values()]
contactrows={x['SpeciesVisualKey']:x for x in contact['ActualFreshNearRawModels']}
pp=R/'reports/ACTUAL_PORTABLE_EDITABLE_SOURCE_PROOF.json';portable=rd(pp);pr={x['AssetKey']:x for x in portable['ActualFamilies']};assert len(pr)==6
bp=R/'reports/ACTUAL_BARRELEYE_SHIELD_SEATING.json';barrel=rd(bp);assert len(barrel['Rows'])==3 and all(x['MaximumActualSkullRimNearestGapStuds']<.025 and min(y['ActualUpwardEyeToTransparentShieldDistance']for y in x['ObservedActualTwoLensShieldDistances'])>.25 for x in barrel['Rows'])
allow=[R/'README.md',rawp,cp,gp,pp,bp,img,ri]+sorted((R/'source').glob('*.py'));families=[];totals={'glbs':0,'clips':0,'clipPoses':0,'weightedStressPoses':0,'eyeTiers':0,'maxMesh':0}
for sp,s in SPEC.items():
 key=s['key'];d=R/'models'/key;portable_row=pr[key];bl=d/(key+'.blend');assert sha(bl)==portable_row['ExactEditableBlendSHA256'] and portable_row['FreshEditableReopenVerified'];allow.append(bl)
 assert not any(x in bl.read_bytes()for x in (str(R.parents[1]).encode(),str(Path.home()).encode(),b'file:///'))
 ar=d/(key+'_manifest.json');allp=d/(key+'_AllLODs_Verified.json');am=rd(ar);ld=rd(allp);allow.extend([ar,allp])
 tex=sorted((d/'textures').glob('*.png'));assert 2<=len(tex)<=3;allow+=tex
 assert set(x['file']for x in rg[key])=={key+'.glb',key+'_LOD1.glb',key+'_LOD2.glb'}
 variants=[]
 for i,rv in enumerate(rg[key]):
  name=key+(''if i==0 else '_LOD'+str(i));p=d/(name+'.glb');st=d/(name+'_stats.json');ver=d/(name+'_Verification.json');eye=d/(name+'_EyeTopology_Verified.json');motion=d/(name+'_RuntimeMotion_Verified.json');allow.extend([p,st,ver,eye,motion])
  v=rd(ver);e=rd(eye);wm=rd(motion);stats=rd(st);h=sha(p)
  assert h==rv['sha256']==v['sha256']==e['sha256']==wm['sha256']==stats['sha256']==ld['variants'][i]['sha256']==am['variants'][i]['sha256']==portable_row['AllThreeRawGLBHashesPreserved'][p.name]
  assert rv['triangles']==v['triangles']==stats['triangles'] and v['largest_mesh']==rv['maxMesh'] and 0<v['largest_mesh']<20000
  assert len(v['animations'])==7 and all(x['max_vertex_motion_studs']>0 and x['endpoint_delta_studs']<=max(.0002,s['L']*.00015)for x in v['animations'])
  assert v['cleanBlenderReimport'] and v['degenerate_faces']==0 and v['max_influences']<=4 and v['max_weight_error']<.002 and e['sharedSkullEyePositions']>=8 and len(e['eyes'])==2 and wm['poses']==320
  assert wm['runtimeMotionSourceSha']=='c9ee877de0c80b6f7b79c56cd80028dbf223236bae05663195dbce5c373b1a7a'
  if i==0:assert contactrows[key]['ActualRawSHA256']==h
  if sp=='BARRELEYE':assert h==barrel['Rows'][i]['ExactRawSHA256']
  totals['glbs']+=1;totals['clips']+=len(v['animations']);totals['clipPoses']+=sum(x['samples']for x in v['animations']);totals['weightedStressPoses']+=wm['poses'];totals['eyeTiers']+=1;totals['maxMesh']=max(totals['maxMesh'],v['largest_mesh'])
  variants.append({'Tier':['Near','LOD1','LOD2'][i],'ActualVisualAssetKey':name,'ExactRawGLB':record(p),'ActualTriangles':v['triangles'],'ActualMaximumSingleMeshTriangles':v['largest_mesh'],'ActualRestDimensionsBlenderXYZ':v['rest_dims_Blender_X_Y_Z'],'ActualRestBoundsBlender':[v['rest_min'],v['rest_max']],'ActualRigBoneCount':v['bone_count'],'ActualVertexWeightCount':v['weights_vertices'],'ActualMaxInfluences':v['max_influences'],'ActualSkinWeightError':v['max_weight_error'],'ActualRigBones':rv['bones'],'ActualClips':v['animations'],'ActualWeightedStressPoseCount':wm['poses'],'ActualMaximumFallbackSampleRadius':wm['maxSampledRadius'],'ActualMaximumFallbackSampleVertical':wm['maxSampledVertical'],'ActualSkullEyeSharedPositions':e['sharedSkullEyePositions'],'RawStatsProof':record(st),'FreshReimportProof':record(ver),'ActualEyeProof':record(eye),'ActualWeightedStressProof':record(motion)})
 assert variants[0]['ActualTriangles']>variants[1]['ActualTriangles']>variants[2]['ActualTriangles']
 assert max(x['p95_fraction_length']for x in ld['bidirectionalRestSurfaceDeviation'])<.04
 families.append({'InternalArtistSpeciesKey':sp,'ActualVisualAssetKey':key,'DisplayName':s['display'],'ScientificName':s['scientific'],'PrimarySpeciesReference':s['source'],'SourceOnlyNoLiveSpeciesStats':True,'ExactEditableMaster':record(bl),'ActualPackedOriginalAtlasMaps':[record(p)for p in tex],'ActualThreeTiers':variants,'ActualLODComparisonProof':record(allp),'ActualIndividualArtistManifest':record(ar),'ActualGroupedRawPreviewAssociation':contactrows[key]})
assert totals=={'glbs':18,'clips':126,'clipPoses':1638,'weightedStressPoses':5760,'eyeTiers':18,'maxMesh':8280},totals
for p in (img,ri):
 b=p.read_bytes();i=8;types=[]
 while i<len(b):n,t=struct.unpack_from('>I4s',b,i);types.append(t);i+=n+12
 assert i==len(b)and not set(types)&{b'tEXt',b'zTXt',b'iTXt',b'eXIf',b'tIME'}
out={'Schema':'DeepWaterSixOriginalStylizedSourceArtV1','RootActualGroupedVisualReviewed':True,'ActualModelFamilies':6,'ActualGLBCount':totals['glbs'],'ActualAuthoredClipCount':totals['clips'],'ActualAuthoredClipPoseChecks':totals['clipPoses'],'ActualWeightedFallbackStressPoseCount':totals['weightedStressPoses'],'ActualConnectedEyeFreshImportedTiers':totals['eyeTiers'],'ActualMaxMeshTriangles':totals['maxMesh'],'ActualRawGLTFChecks':raw['checks'],'ActualPhysicalTransparentDomeProof':record(bp),'NativeStudioVerified':False,'NoNativeAssetIDsOrGameAuthorityChange':True,'NoSpawnCaptureStatsOrFishEntitlement':True,'PoseStressUsesExistingFallbackNotNewGameplay':True,'Axis':'Blender +X head, +Z up; GLB +X head +Y up','InspectionContactNotRelativeSize':True,'ActualGroupedContact':record(img),'ActualOriginalSanitizedRawContact':record(ri),'ActualFreshRawContactProof':record(cp),'ActualContactCompositionProof':record(gp),'ActualRawGLTFProof':record(rawp),'ExactPortableEditableProof':record(pp),'ActualFamilies':families,'ActualFileAllowlist':[record(p)for p in sorted(set(allow))]}
of=R/'DEEP_SEA_SIX_ACTUAL_SOURCE_DELIVERY_MANIFEST.json';of.write_text(json.dumps(out,indent=2)+'\n');print('DEEP SIX EXACT SOURCE SEALED',len(out['ActualFileAllowlist']),sum(x['Bytes']for x in out['ActualFileAllowlist']),sha(of),totals)
