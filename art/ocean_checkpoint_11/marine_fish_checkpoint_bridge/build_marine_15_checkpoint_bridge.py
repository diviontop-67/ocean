"""Detached art evidence index for checkpoint11. Read exact baseline Git blobs,
sealed owner source assets, and independent raw/current EXHIBIT proof. No source,
runtime registration, spawn, balance, placement, publication, or repo mutation."""
from pathlib import Path
import sys,json,hashlib,subprocess,re,struct,unicodedata
P=Path(__file__).resolve().parent;A=P.parent;ROOT=A.parent
REPO=Path(sys.argv[1])if len(sys.argv)>1 else ROOT/'ocean_v12_ambient_integrated'
H='37f9be0117ca8d213a755d0b623380a079793405';PREFIX='art/ocean_checkpoint_11/'
sha=lambda b:hashlib.sha256(b).hexdigest();get=lambda p:json.loads(Path(p).read_text());fs=lambda p:sha(Path(p).read_bytes())
def git(p):return subprocess.check_output(['git','-C',str(REPO),'show',H+':'+p])
def githash(p):return subprocess.check_output(['git','-C',str(REPO),'rev-parse',H+':'+p]).decode().strip()
def norm(s):return ''.join(x for x in unicodedata.normalize('NFKC',s).casefold()if x.isalnum())
checks=0
def ck(ok,msg):
 global checks;checks+=1
 assert ok,msg
def rec(p,repo):
 p=Path(p);return {'RepositoryPath':repo,'SHA256':fs(p),'Bytes':p.stat().st_size}
paths=['src/subcapture/CreatureCatalog.luau','src/aquarium/AquariumCatalog.luau','src/overhaul_world/WorldConfig.luau','src/subcapture/CreatureMotion.luau']
blob={p:git(p)for p in paths};facts=[{'Path':p,'GitBlob':githash(p),'SHA256':sha(b)}for p,b in blob.items()]
rows=[]
for line in blob[paths[0]].decode().splitlines():
 m=re.match(r'\s*([A-Z][A-Z0-9_]+)\s*=\s*\{',line)
 if m and 'Model="'in line:
  id=m.group(1);label=re.search(r'\bName="([^"]+)"',line).group(1);key=re.search(r'\bModel="([^"]+)"',line).group(1);water=re.search(r'\bWaterType="([^"]+)"',line).group(1);rows.append({'Id':id,'Name':label,'Key':key,'Water':water})
ck(len(rows)==8,'exact eight current historic source keys including Zebra/Miremaw')
# Exact existing committed prior 29 starter art families, not active catalog.
oldpaths={
'art/ocean_checkpoint_08/starter_fish_original/STARTER_FISH_ACTUAL_SEALED_MANIFEST.json':'Original11ArtistFamilies',
'art/ocean_checkpoint_08/starter_fish_helm/reports/HELM_STARTER_FISH_FINAL_DELIVERY_MANIFEST.json':'ActualFamilies',
'art/ocean_checkpoint_08/creatures_starter_specialty/STARTER_SPECIALTY_ART_MANIFEST.json':'species',
'art/ocean_checkpoint_08/freshwater_starter_specialists/STARTER_SPECIALISTS_ART_DELIVERY_MANIFEST.json':'Families'}
prior=[];pfacts=[]
for path,k in oldpaths.items():
 b=git(path);ss=json.loads(b);pfacts.append({'Path':path,'GitBlob':githash(path),'SHA256':sha(b),'Count':len(ss[k])})
 for q in ss[k]:
  key=q.get('ActualVisualAssetKey')or q.get('key')or q.get('VisualKey')or q['Variants'][0]['Key'];name=q.get('DisplayName')or q.get('label')or q.get('SimpleDisplayName');id=q.get('ProposedSpeciesId')or q.get('ProposedArtFamilyName')
  ck(bool(key and name),'prior family label/key must be present');prior.append({'Name':name,'Key':key,'SourceArtId':id})
ck(len(prior)==29 and len({norm(x['Name'])for x in prior})==29,'exact prior29 unique')
allOldNames={norm(q['Name'])for q in prior+rows};allOldKeys={norm(q['Key'])for q in prior+rows};ck(len(allOldNames)==37 and len(allOldKeys)==37,'no prior/canonical label or visual key overlap')
oldIDs={norm(q['Id'])for q in rows}|{norm(q['SourceArtId'])for q in prior if q['SourceArtId']}
# Only existing marine gameplay habitat is Saltglass Reach, no new runtime
# zone or actual prepared creature site. Future art placement after approval.
wc=blob[paths[2]].decode();salt=[x for x in wc.splitlines() if '{Id="SaltglassReach",Name="Saltglass Reach",WaterType="Saltwater"'in x]
ck(len(salt)==1 and 'Species={"Needlefin","Glowgill"}'in salt[0],'current exact marine site whitelist remains unchanged')
# Independent exact whole 15 weighted-current-EXHIBIT and raw tests.
I=ROOT/'ocean_import_readiness';rawp=I/'IndependentMarineReef15ExactRawAndCurrentExhibitSourceProof.json';raw=get(rawp);ck(fs(rawp)=='ca657a657b7900739ea91c443f7224bec54971ef985841d336e8c1fecfe743a2'and raw['Families']==15 and raw['ExactRawVariants']==45,'exact independent 15 proof')
ck(raw['ActualAuthoredRawLoops']==315 and raw['ActualCurrentExhibitPoseEvaluations']==23040 and raw['ActualMaxSingleMeshTriangles']==6396,'independent proof coverage')
ck(raw['ExactCurrentSourceMotionSHA256']==facts[3]['SHA256'],'actual baseline motion proof SHA')
rawBy={q['SourceVisualKey']:q for pp in raw['Packs']for q in pp['Families']};ck(len(rawBy)==15,'unique exact independent raw species')
regp=I/'Advanced42FishIndependentRawAndNameRegistrySnapshot.json';registry=get(regp);ck(registry['PassedAtExactSnapshot'] and registry['ObservedCompleteFamilies']==42 and registry['CombinedUniqueDisplayLabelsSeen']==79,'exact independent combined planning snapshot')
reg={r['Key']:r for pp in registry['Packs']for r in pp['Families']};ck(len(reg)==42,'all candidate visual keys unique')
ck(len({norm(x['Display'])for x in reg.values()})==42 and all(norm(q['Display'])not in allOldNames for q in reg.values()),'all proposed advanced display labels distinct from old37')
# Not a new live habitat list; simple benign artistic microhabitat descriptions.
hab={
'OCELLARIS_CLOWNFISH':'Sheltered reef / anemone-adjacent coral',
'REGAL_BLUE_TANG':'Open reef flanks / coral shelter',
'YELLOW_TANG':'Shallow rocky and coral reef',
'REEF_BUTTERFLYFISH':'Coral reef perimeter',
'RED_LIONFISH':'Reef ledges and overhangs',
'STOPLIGHT_PARROTFISH':'Shallow reef rock and coral',
'HONEYCOMB_MORAY':'Reef crevice or cave margin',
'WARTY_FROGFISH':'Reef rubble / perched substrate',
'FLAME_ANGELFISH':'Coral reef crevices and rock',
'LONGNOSE_HAWKFISH':'Gorgonian-associated coral perches',
'ORANGE_SPOTTED_FILEFISH':'Coral-associated reef',
'MANDARINFISH':'Sheltered coral reef substrate',
'BLUESTRIPE_PIPEFISH':'Sheltered reef crevices',
'BANGGAI_CARDINALFISH':'Sheltered reef / seagrass margin',
'HARLEQUIN_TUSKFISH':'Reef ledges, rubble and caves',
}
mp=P/'MARINE_15_REPO_SAFE_EDITABLE_MASTER_MAP.json';m=get(mp);pr=P/'ACTUAL_15_REPO_SAFE_MASTER_REOPEN_AND_POSE_PROOF.json';prv=get(pr)
ck(fs(mp)=='516ca130e639276f63ea9d1be55fe6d2b109c6ac1e9db0282b7398e74ca52d02'and fs(pr)=='9f158ae166259ad07d5aa5226919e5bf7a022765a632b91bdc663acba4c3bacb','exact safe derivative map and clean reopen proof')
safe={x['ModelKey']:x for x in m['Rows']};safeproof={x['ModelKey']:x for x in prv['Rows']};ck(len(safe)==len(safeproof)==15 and prv['ActualIdenticalClipPosePairs']==1365,'all safe source editable masters reopened')
manpaths=[A/'marine_fish_rudder_original/MARINE_REEF_8_ART_DELIVERY_MANIFEST.json',A/'marine_fish_rudder_collection2/MARINE_REEF_7_ART_DELIVERY_MANIFEST.json']
current=[];packs=[];transfers=[];seenDest=set();seenIds=set();seenNames=set();seenKeys=set()
for man in manpaths:
 pack=man.parent.name;d=get(man);pp=PREFIX+pack+'/';cc=0;bytes0=0;overrides=0
 for x in d['ExactIntendedFiles']:
  f=man.parent/x['Path'];b=f.read_bytes();ck(sha(b)==x['SHA256']and len(b)==x['Bytes'],'original frozen artist bytes')
  dest=pp+x['Path'];ck(dest not in seenDest and not x['Path'].startswith('/')and '..'not in Path(x['Path']).parts,'unique repo-relative intended path');seenDest.add(dest)
  # Only .blend gets exact metadata-safe derivative under same destination.
  if f.suffix=='.blend':
   key=f.stem;sr=safe[key];ck(sr['FrozenOriginalSHA256']==x['SHA256'],'exact original derivative provenance')
   f=A/sr['RepoSafeDerivativeArtRootRelativePath'];b=f.read_bytes();ck(sha(b)==sr['RepoSafeDerivativeSHA256']and len(b)==x['Bytes'],'actual same-length sanitized editable master');overrides+=1
  for pattern in (rb'/(?:workspace)/scratch/',rb'/(?:home)/agent(?:/|\x00|$)',rb'\\(?:workspace)\\scratch\\'):
   ck(re.search(pattern,b)is None,'no private author-local absolute metadata in selected bytes')
  if f.suffix=='.glb':
   ck(b[:4]==b'glTF','actual raw GLB');j=json.loads(b[20:20+struct.unpack_from('<I',b,12)[0]])
   ck(all('uri'not in u for u in j.get('buffers',[]))and all('bufferView'in u and 'uri'not in u for u in j.get('images',[])),'self-contained actual GLB')
  rid={'DestinationRepositoryPath':dest,'SourceArtRootRelativePath':str(f.relative_to(A)),'SHA256':sha(b),'Bytes':len(b)}
  if f.suffix=='.blend':rid['ExactFrozenOriginalMasterSHA256']=x['SHA256']
  transfers.append(rid);cc+=1;bytes0+=len(b)
 # Preserve the two original artist manifests as immutable provenance,
 # not a misleading claim that original unsafe master hash is in repo.
 mr=rec(man,pp+man.name);transfers.append({'DestinationRepositoryPath':mr['RepositoryPath'],'SourceArtRootRelativePath':str(man.relative_to(A)),'SHA256':mr['SHA256'],'Bytes':mr['Bytes'],'FrozenArtistManifestProvenanceOnly':True})
 packs.append({'FrozenOriginalManifest':mr,'CheckpointTransferCount':cc+1,'CheckpointTransferBytes':bytes0+mr['Bytes'],'MetadataOnlyMasterOverrides':overrides,'FrozenOriginalManifestRecordsOriginalPrivateMasterSHA256':True,'CheckpointActualMasterHashResolvedByExplicitDerivativeMap':True,'ApprovedActualPreview':rec(man.parent/d['ActualGroupedNearGLBContactSheet']['Path'],pp+d['ActualGroupedNearGLBContactSheet']['Path'])})
 for a in d['Species']:
  id=a['ProposedSpeciesId'];artistName=a['Name'];key=a['ModelKey'];name=rawBy[key]['DisplayNameDraft'];u=norm(id);n=norm(name);k=norm(key)
  ck(u not in oldIDs and u not in seenIds and n not in allOldNames and n not in seenNames and k not in allOldKeys and k not in seenKeys,'distinct source-only ID, display and asset key')
  seenIds.add(u);seenNames.add(n);seenKeys.add(k);ck(id in hab and key in rawBy and key in reg and rawBy[key]['DisplayNameDraft']==name and artistName==reg[key]['Display'],'actual exact registry identity and artwork display names')
  sr=safe[key];spa=safeproof[key];ck(spa['SafeDerivativeSHA256']==sr['RepoSafeDerivativeSHA256'] and spa['AllActualSourceSemanticsAndEvaluatedPosesIdentical'],'actual source reopen evidence')
  vr=[]
  for v in a['ThreeLODs']:
   t=v['LOD'];dr=rawBy[key]['Variants'][t];ck(v['GLB']['SHA256']==dr['SHA256'] and v['Triangles']==dr['ActualTriangles'],'exact independent raw variant hash and triangles')
   vr.append({'LOD':t,'GLB':{'RepositoryPath':pp+v['GLB']['Path'],'SHA256':v['GLB']['SHA256']},'ActualRawAndWeightedClipReimportProof':{'RepositoryPath':pp+v['RawAndPoseProof']['Path'],'SHA256':v['RawAndPoseProof']['SHA256']},'ActualIntegratedEyeProofSHA256':v['IntegratedEyeProof']['SHA256'],'ActualAttachedGeometryProofSHA256':v['AttachmentWitness']['SHA256'],'ActualTriangles':v['Triangles']})
  current.append({'ProposedArtSpeciesIdNotRegistered':id,'CanonicalShortDisplayNameProposalNotLive':name,'ApprovedArtistFullDisplayName':artistName,'ScientificTaxon':a['ScientificTaxon'],'VisualAssetKey':key,'WaterTypeForFutureDesignOnly':'Saltwater','ProposedExistingHabitatForFutureValidationOnly':'SaltglassReach','IllustrativeMicrohabitatNotSpawnRule':hab[id],'NativeImportVerified':False,'GameCatalogActivated':False,'CandidateVariants':vr,'ActualCrossLODSurfaceProof':{'RepositoryPath':pp+a['CrossLODProof']['Path'],'SHA256':a['CrossLODProof']['SHA256']},'RepoSafeEditableMaster':{'RepositoryPath':pp+a['AuthorMaster']['Path'],'SHA256':sr['RepoSafeDerivativeSHA256'],'FrozenOriginalMasterSHA256':sr['FrozenOriginalSHA256'],'IdenticalSourceNonmetadataSHA256':sr['NonMetadataByteFingerprintSHA256']},'Reference':a['ResearchReference']})
ck(len(current)==15 and len(seenIds)==len(seenNames)==len(seenKeys)==15,'exact 15 no duplication')
ck(not seenNames&{norm(q['Display'])for k,q in reg.items()if k not in rawBy},'canonical short labels also do not collide with candidate other27 original display labels')
ck(len(transfers)==333 and sum(t['Bytes']for t in transfers)==62420111,'exact selected 331 items + 2 original artist manifest provenance files')
# Compact index contains no local absolute paths. Detailed staging allowlist
# additionally resolves source relative to art root, never user/private IDs.
Bridge={'Schema':'MarineReef15CheckpointArtIdentityBridgeV1','SourceArtOnly':True,'NativeStudioVerified':False,'NativeImportOrPublishedAssetIdsAssigned':False,'NoSourceRuntimeCatalogStatsSpawnLootEconomyGearOrAuthorityActivation':True,'ExactBaselineSourceCommit':H,'ExactCatalogAndWorldBaselineBlobFacts':facts,'ActualCanonicalSourceSpeciesCount':len(rows),'ActualPriorCommittedFreshwaterArtFamiliesCount':len(prior),'ExactPriorCommittedArtManifests':pfacts,'NormalizedNameAndModelKeyDistinctFromPrior37':True,'All15CandidateIdsNamesKeysDistinct':True,'IndependentCombinedProposedAdvanced42RegistrySHA256':fs(regp),'CombinedHistoricalAndAdvancedUniqueLabelsSeen':79,'ProposedOnlyExistingMarineSourceHabitat':'SaltglassReach','CurrentExactMarineSpawnCatalogUnchanged':['Needlefin','Glowgill'],'NoNewSpawnSitesOrZoneChanges':True,'ApprovedArtistPacks':packs,'IndependentExact15RawAndCurrentExhibitWeightProof':rec(rawp,PREFIX+'ocean_import_readiness/'+rawp.name),'IndependentExact15MeasuredExhibitPoseEvaluations':raw['ActualCurrentExhibitPoseEvaluations'],'IndependentExact15WeightedVertexEvaluations':raw['ActualWeightedVertexEvaluations'],'IndependentExact15RawVariants':raw['ExactRawVariants'],'IndependentProofLimitations':'Artist and current EXHIBIT visual fallback geometry only; no new capture eligibility, cargo slot/transfer fit, native import or gameplay. Existing native slot interior receipt and dimensional display cap remain separate future requirement. All proposed marine habitat assignment subject to actual route/site/whole-size admission.','ExactMetadataSafeDerivativeMap':rec(mp,PREFIX+'marine_fish_checkpoint_bridge/'+mp.name),'ActualSafeMasterReopenAndPoseProof':rec(pr,PREFIX+'marine_fish_checkpoint_bridge/'+pr.name),'CandidateArtModels':current,'ActualBridgeChecks':checks,'NoPrivateAbsolutePathContentsInManifest':True}
f=P/'MARINE_15_CHECKPOINT_ART_BRIDGE.json';f.write_text(json.dumps(Bridge,indent=2)+'\n')
out={'Schema':'ExactMarineReef15CheckpointSourceTransferWithSafeEditableMasterReplacementsV1','SourceArtOnly':True,'NoGameSideEffects':True,'ExactArtBridgeSHA256':fs(f),'ExactPackTransferFileCount':len(transfers),'ExactPackTransferBytes':sum(r['Bytes']for r in transfers),'OriginalFrozenMasterFilesNotSelected':15,'RepoSafeMasterDerivativeFilesSelected':15,'ExactSelectedPackFiles':transfers,'SupportingBridgeProofFiles':[rec(p,PREFIX+'marine_fish_checkpoint_bridge/'+p.name)for p in [P/'build_marine_15_checkpoint_bridge.py',P/'sanitize_exact_marine_blender_metadata.py',P/'verify_repo_safe_marine_blender_masters.py',mp,pr,f]],'IndependentSourceReefRawWeightProofSeparate':rec(rawp,PREFIX+'ocean_import_readiness/'+rawp.name),'NoRepoWritesPerformed':True}
g=P/'MARINE_15_CHECKPOINT_TRANSFER_ALLOWLIST.json';g.write_text(json.dumps(out,indent=2)+'\n');print('CHECKPOINT_ART_BRIDGE',checks,fs(f),f.stat().st_size,fs(g),g.stat().st_size,len(transfers),out['ExactPackTransferBytes'],flush=True)
