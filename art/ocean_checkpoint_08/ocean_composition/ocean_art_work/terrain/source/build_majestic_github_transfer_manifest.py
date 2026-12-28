"""Exact source-only GitHub transfer plan. No copying raw files, no git
writes/push or runtime/native activation. Existing git blobs reused by content."""
import json,hashlib,collections,subprocess
from pathlib import Path
P=Path(__file__).resolve().parent;OUT=P.parent;WORK=OUT.parent;ROOT=WORK.parent;REPO=ROOT/'ocean_v12_ambient_integrated';archive=OUT/'exports'/'Tempest_Tide_MajesticOcean_SourcePlacement_Manifest.json';D=json.loads(archive.read_text());M=json.loads((P/'majestic_layout_proposal.json').read_text());v=json.loads((P/'majestic_review_views_final_candidate.json').read_text());prefix='art/ocean_checkpoint_08/ocean_composition';head=subprocess.check_output(['git','-C',str(REPO),'rev-parse','HEAD'],text=True).strip();assert subprocess.check_output(['git','-C',str(REPO),'rev-parse','--show-object-format'],text=True).strip()=='sha1'
tree=collections.defaultdict(list)
for rec in subprocess.check_output(['git','-C',str(REPO),'ls-tree','-rz',head]).decode().split('\0'):
 if rec:
  info,path=rec.split('\t');_mode,kind,oid=info.split()
  if kind=='blob':tree[oid].append(path)
def sumfile(path):
 h=hashlib.sha256();oid=hashlib.sha1();size=path.stat().st_size;oid.update(f'blob {size}\0'.encode())
 with path.open('rb')as f:
  for b in iter(lambda:f.read(1048576),b''):h.update(b);oid.update(b)
 return h.hexdigest(),oid.hexdigest(),size
records={}
def add(path,role,label,expected=None):
 p=Path(path);h,oid,n=sumfile(p);assert n<100000000,(p,n)
 if expected:
  assert h==expected.get('SHA256',expected.get('Sha256')) and n==expected.get('Bytes',n),(p,h,expected)
 rel=str(p.relative_to(ROOT));aliases=records.get(h)
 if aliases:
  assert oid==aliases['GitBlobSHA1']and n==aliases['Bytes'];aliases['SourceAliases'].append({'Path':rel,'Role':role,'LogicalName':label});return
 paths=sorted(tree.get(oid,[]));# Prefer latest known checkpoint spelling; unchanged exact raw bytes only.
 records[h]={'SourcePathRelativeWorkspace':rel,'SHA256':h,'GitBlobSHA1':oid,'Bytes':n,'PrimaryRole':role,'LogicalName':label,'SourceAliases':[{'Path':rel,'Role':role,'LogicalName':label}],'GitAction':'ReuseExactExistingBlob'if paths else 'StageExactNewFile','ExactExistingRepositoryPaths':paths,'RecommendedExistingPath':paths[-1]if paths else None,'ProposedNewRepoPath':None if paths else prefix+'/'+rel,'NativeVerified':False}
def artpath(q):return WORK/(q.get('Path')or q.get('PathRelativeOceanArtWork'))
used=collections.Counter(q['LogicalKey']for q in D['WorldArtPlacements'])
for key,row in D['AssetByLogicalKey'].items():
 for lod in ('Near','LOD1'):add(artpath(row[lod]),'RawGLB',key+' '+lod,row[lod])
for row in D['CanonicalTerrainRegionFiles']:add(artpath(row),'RawGLBTerrainRegional','Actual source regional geometry '+row['FileName'],row)
for row in D['BenthicVisualFloorOnlyWorldFiles']:add(artpath(row),'RawGLBBenthicVisualOnly',row['LogicalKey'],row)
for key,row in v['AmbientModelBounds'].items():add(artpath(row),'RawGLBAmbientPreviewLOD2',key+' source school LOD2',row)
# Separate optional art-size render source, not in-world state.
q=WORK/'submarine_fleet_stylized/delivery/KRAKEN_04/KRAKEN_04.glb';add(q,'RawGLBSeparateScaleComparison','KRAKEN neutral source scale1',{'SHA256':'6983404a9d0f19e0e7cee396d4e531f260e55d0abf4ee353a44e9b4763e68aa9'})
for row in D['ProofAndReproductionSourceFiles']:add(ROOT/row['Path'],'ProofOrReproductionSource',Path(row['Path']).name,row)
add(archive,'ExactCurrentWorldPlacementManifest','Actual 217 world art rows,119 optional,294 floor patches')
for name in ('build_majestic_world_art_manifest.py','build_majestic_github_transfer_manifest.py','render_final_rich_views.py','assemble_preview.py','build_terrain.py','plan_terrain.py','style_terrain_materials.py','plan_architecture_clusters.py'):add(P/name,'ProofOrReproductionSource',name)
for name in ('LatestColossalMajesticActualCanonicalAndConvexProbe.json','LatestColossalMajesticActualGeometry.json','LatestColossalMajesticSelectedViewCanonical.json','LatestColossalMajesticSpecificActualComponentProof.json','build_latest_colossal_majestic_geometry.py','check_latest_colossal_majestic_final.py','check_latest_colossal_majestic_selected_views.py','export_latest_colossal_majestic_source.luau','export_latest_colossal_majestic_view_source.luau','refine_latest_colossal_majestic_exact_leaves.py'):
 add(ROOT/'ocean_import_readiness'/name,'IndependentExactRawSourceEvidence',name)
for n in ('KRAKEN_04_reimport.json','KRAKEN_04_rig.json','KRAKEN_04_surface_proof.json','KRAKEN_04_proof.json'):add(WORK/'submarine_fleet_stylized/delivery/KRAKEN_04'/n,'ScaleComparisonExactAuthoringEvidence',n)
for row in D['ActualCurrentWorldRenderImages']:add(artpath(row['Image']),'ActualBlenderCurrentWorldPreview',row['Name'],row['Image'])
for row in D['SeparateActualSourceScaleModelComparisonImages']:add(artpath(row['Image']),'ActualSeparateNonWorldScaleComparison',row['Name'],row['Image'])
for n in ('Habitat_ColossalCrystalCrown_A.blend','Habitat_ColossalCrystalCrown_A_LOD1.blend'):add(WORK/'majestic_crystals/models'/n,'EditableOriginalCrystalArtSource',n)
add(WORK/'majestic_crystals/preview/Habitat_ColossalCrystalCrown_A_Actual.png','ActualStandaloneCrystalModelPreview','Actual original near source model')
# Full assembled authoring scene is preserved locally, over ordinary GitHub
# per-file threshold; recipe uses raw regional and exact original models.
master=OUT/'exports/Integrated_OceanArtPreview_Rich.blend';mh,moid,mb=sumfile(master)
rows=sorted(records.values(),key=lambda r:(r['PrimaryRole'],r['SourcePathRelativeWorkspace']))
raw=[r for r in rows if any(a['Role'].startswith('RawGLB')for a in r['SourceAliases'])];fresh=[r for r in raw if r['GitAction']=='StageExactNewFile'];staged=[r for r in rows if r['GitAction']=='StageExactNewFile']
families=sorted({'Landmark_SunkenCrownTower_A','Landmark_PetrifiedRootSpire_A','Landmark_AncientWreckBow_A','Habitat_GiantFanGrove_A','Landmark_LeviathanFossilVault_A','Habitat_ThermalChimneyGarden_A','Habitat_BrineRimPool_A','Terrain_PillowBasaltDome_A','Habitat_SeaStackRidge_A','Habitat_SeamountGrotto_A','Habitat_GiantKelpHoldfastGrove_A','Habitat_PlateCoralShelf_A','Habitat_GlassSpongeBasketColony','Habitat_DeepTubewormField','Habitat_ColossalCrystalCrown_A'})
famRows=[]
for k in families:
 q=[r for r in raw if any(a['LogicalName'].startswith(k+' ')for a in r['SourceAliases'])];assert len(q)==2,(k,q);famRows.append({'OriginalDistinctFamily':k,'ActualVariantCount':len(q),'NearAndLODSHA256':[r['SHA256']for r in q],'AlreadyCheckpointedExact':all(r['GitAction']=='ReuseExactExistingBlob'for r in q),'PlacementCount':used[k]})
proofs=[r for r in rows if r not in raw];newFamily=[r for r in famRows if not r['AlreadyCheckpointedExact']];assert len(famRows)==15 and len(newFamily)==1, (head,newFamily)
crs=[p for p in M['NewMajesticPlacements'] if p['Id']in ('MajesticNature_24','MajesticNature_27','MajesticCrystal_Crown')];assert len(crs)==3
r={'SchemaVersion':1,'Description':'Actual source-art transfer manifest; each source file read and byte-verified; existing repository blob content reused by SHA1, independent SHA256 for audit. Nothing copied or pushed. No active gameplay, native mapping or collider authority changes. Final scene authoring stays local. Proposed new repository prefix may be adjusted by root before copy.','ExactInspectedLocalRepositoryTreeCommit':head,'ProposedNewRepositoryPrefix':prefix,'WholeArtPlacementSHA256':D['WholeArtPlacementSHA256'],'ExactCanonicalSourceCommit':M['CanonicalSourceCommit'],'NativeVerified':False,'SourceAuthorityPolicy':{'WorldLayout':'Original canonical terrain/gates/physics unchanged. All proposed additional solids require native/source parity before activation.','Decorative':'No authority, interactions, resource extraction, creature registry, reward or collision activation.','Benthic':'Visual floor patches only, raw exact canonical .0775–.09725 clearance.','ActualRenders':'Real Blender source previews only; separate scale comparison is not world placement. Optional flight-scale search was stopped with no successful output or claim.'},'Counts':{'DistinctNewLargerEnvironmentArtFamiliesThisComposition':len(famRows),'AlreadyCheckpointedDistinctFamiliesAtInspectedCommit':len(famRows)-len(newFamily),'NotPreviouslyCheckpointedDistinctFamiliesAtInspectedCommit':len(newFamily),'BenthicVisualSystemCountNotModelFamilies':1,'BenthicRegionalNearAndLOD1Files':8,'ActualCurrentOptionalPlacements':119,'ActualAllWorldArtRows':217,'RetainedPriorOptional':87,'ExplicitOldOptionalSuperseded':10,'NewOptionalPlacements':32,'BenthicPatches':294,'GiantCurrentCrystalPlacementRows':3,'RawUniqueGLBFiles':len(raw),'RawUniqueGLBFilesAlreadyExactInTree':len(raw)-len(fresh),'RawUniqueGLBFilesNew':len(fresh),'RawTotalSourceBytesDeduplicated':sum(x['Bytes']for x in raw),'RawNewTransferBytesOnly':sum(x['Bytes']for x in fresh),'TotalFileRowsDeduplicated':len(rows),'AllNewTransferFileRows':len(staged),'AllNewTransferBytesOnly':sum(x['Bytes']for x in staged),'LargestSingleNewTransferFileBytes':max(x['Bytes']for x in staged)},'DistinctNewEnvironmentFamilies':famRows,'GiantCrystalChangedSourcePlacementRows':crs,'LocalOnlyLargeMasterNotForGitHub':{'PathRelativeWorkspace':str(master.relative_to(ROOT)),'SHA256':mh,'ActualBytes':mb,'Reason':'Original actual rich editable Blender scene >100MB; preserved locally, not duplicated/transferred. Raw exact source assets + source plan/reproduction recipes transferred separately.'},'Files':rows}
out=OUT/'exports'/'MAJESTIC_OCEAN_GITHUB_TRANSFER_MANIFEST.json';out.write_text(json.dumps(r,indent=2));print(out,hashlib.sha256(out.read_bytes()).hexdigest(),json.dumps(r['Counts']),flush=True)
