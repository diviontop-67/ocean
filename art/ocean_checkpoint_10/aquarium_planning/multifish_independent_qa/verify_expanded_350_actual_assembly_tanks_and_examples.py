"""Independent actual paid assembly ledger audit against all ten exact final
tank raw source manifests; also literal preview-only actual specimen AABB fit
and separate display examples. Not a native Roblox runtime test or model edit."""
from pathlib import Path
import hashlib,json,math,numpy as np,itertools
R=Path(__file__).resolve().parent;A=R.parents[1];P=A/'aquarium_exhibits_modern';ASM=A/'aquarium_full_paid_assembly_apex_final';sha=lambda p:hashlib.sha256(Path(p).read_bytes()).hexdigest()
ledgerp=ASM/'reports/ACTUAL_884_INDIVIDUAL_PAID_PLACEMENT_LEDGER.json';d=json.load(open(ledgerp));master=ASM/d['ExactMasterBlendRelative'];assert sha(master)==d['ExactMasterBlendSHA256'];assert d['SourceOnly']and not d['NativeVerified']and d['NoGameplayOrAuthorityChange']
planpath=A/'aquarium_unified_plan/revised/reports/Unified_Aquarium_Audited_Loop_Candidate.json';plan=json.load(open(planpath));assert sha(planpath)==d['ExactPlanSHA256']
kitpath=planpath.with_name('Unified_Aquarium_Granular_Purchase_Kit_Proposal.json');kit=json.load(open(kitpath));assert sha(kitpath)==d['ExactPaidCatalogueSHA256']
actual={k:r for k,r in d['PaidRows'].items()if r['SourceFamily']=='PaidClearViewTank'}
contact=P/'apex_semicircular_expansion/preview/Ten_Seamless_Aquarium_Exhibits_Expanded_Apex_Actual_Contact.json';c=json.load(open(contact));assert c['ActualAllTenPaidPieceCount']==350;assert len(actual)==350
def mat(origin,yaw):
    x,y,z=origin;a=math.radians(yaw);ca=math.cos(a);sa=math.sin(a);return np.array([[ca,-sa,0,x],[sa,ca,0,-z],[0,0,1,y],[0,0,0,1]],float)
def corners(bb):return np.array(list(itertools.product(*zip(bb[0],bb[1]))),float)
def xf(T,bb):
    q=corners(bb);v=(T[:3,:3]@q.T).T+T[:3,3];return np.stack([v.min(0),v.max(0)])
def roblox(b):
    v=corners(b);q=v[:,[0,2,1]]*np.array([1,1,-1]);return np.stack([q.min(0),q.max(0)])
def sep(a,b):
    g=np.maximum(np.maximum(np.array(a[0])-np.array(b[1]),np.array(b[0])-np.array(a[1])),0);return float(np.linalg.norm(g)),float(max(g))
def wet(m):
    if 'CertifiedWetBoxRoblox'in m:
        q=m['CertifiedWetBoxRoblox'];x,y,z=q['Center'];dx,dy,dz=q['Size'];return np.array([[x-dx*.5,-z-dz*.5,y-dy*.5],[x+dx*.5,-z+dz*.5,y+dy*.5]])
    return np.array([m.get('PhysicalExpandedWetBoundsBlenderLo',m['WetBoundsBlenderLo']),m.get('PhysicalExpandedWetBoundsBlenderHi',m['WetBoundsBlenderHi'])])
ids=set();tanks={};rows=[];tri=0;maxBoundErr=maxMatrixErr=0.;checks=0
def chk(x,msg):
    global checks
    checks+=1;assert x,msg
for tid in sorted(kit['TankAllPlannedPieceIds']):
    if tid=='TankStarterA':
        root=P/'starter_a_clear_view_revision';mp=root/'STARTERA_ARTIST_MANIFEST.json';pf=root/'STARTERA_FRESH_REIMPORT_GEOMETRY_PROOF.json'
    else:
        root=P/('apex_semicircular_expansion' if tid=='TankApexA' else 'late_gallery_clear_view_revision'if tid in ('TankRiverA','TankDeepA')else'modular_clear_view_revision');mp=root/'models'/tid/(tid+'_ARTIST_MANIFEST.json');pf=mp.with_name(mp.name.replace('ARTIST_MANIFEST','FRESH_REIMPORT_GEOMETRY_PROOF'))
    m=json.load(open(mp));p=json.load(open(pf));proof_manifest=p.get('ManifestSHA256')or p.get('VerifiedManifestSHA256');chk(proof_manifest==sha(mp),(tid,'stale raw proof'))
    chk(set(m['Near']['Pieces'])==set(kit['TankAllPlannedPieceIds'][tid]),(tid,'paid exact source IDs'))
    T=mat(m['TankOriginPlotXYZ'],m['TankYaw']);w=wet(m);tanks[tid]=(m,T,w,xf(T,w))
    bb=[]
    for k,q in m['Near']['Pieces'].items():
        r=actual[k];f=root/q['File'];chk(r['RawSHA256']==q['SHA256']==sha(f),(tid,k,'raw SHA'));chk(r['SourcePath']==str(f.relative_to(A)),(tid,k,'file path'));chk(r['TankManifestSHA256']==sha(mp)and r['TankId']==tid,(k,'manifest mismatch'))
        chk(r['PlotOriginXYZ']==m['TankOriginPlotXYZ']and r['YawDegrees']==m['TankYaw'],(k,'wrong actor transform'))
        chk(r['ExpectedActualTriangles']==r['ActualTriangles']==q['Triangles'] and r['ActualMaxSingleMeshTriangles']<20000,(k,'triangles'))
        err=float(np.max(abs(np.array(r['ExactWorldTransformBlenderMatrix']).reshape(4,4)-T)));maxMatrixErr=max(maxMatrixErr,err);chk(err<.00002,(k,'wrong matrix',err))
        wbb=roblox(xf(T,q['BoundsBlender']));e=float(np.max(abs(wbb-np.array(r['ActualImportedPlotBoundsXYZ']))));maxBoundErr=max(maxBoundErr,e);chk(e<.0001,(k,'raw source bounds vs actual imported bounds',e))
        chk(k not in ids and r['ActualGroupObjectName'].startswith('PaidPiece_')and 'Assembled_ProofOnly'not in str(f),(k,'not individual purchase'));ids.add(k);tri+=q['Triangles'];bb.append(np.array(r['ActualImportedPlotBoundsXYZ']))
    rows.append({'TankId':tid,'ActualManifestSHA256':sha(mp),'ActualSourceGeometryProofSHA256':sha(pf),'ExactIndividualPaidCount':len(m['Near']['Pieces']),'ActualPaidNearTriangles':m['Near']['Triangles'],'ActualAllIndividualPlacementVerified':True,'ActualPlotAggregateBoundsXYZ':[np.min([x[0]for x in bb],axis=0).tolist(),np.max([x[1]for x in bb],axis=0).tolist()],'ExactWetLocalBoundsBlender':w.tolist()})
chk(ids==set(actual)==set(k for k in d['PaidRows']if k.startswith('Exhibit:')),(len(ids),'id union'))
chk(tri==c['ActualNearTotalTriangles']==sum(q['ActualPaidNearTriangles']for q in rows),(tri,'tri sum'))
# Actual separate source specimen previews, not purchased leaves or saved
# stock. Independently derive all wet margins and exact cross-box gaps.
compatpath=A/'aquarium_planning/horizontal_exhibit_audit/UNIFIED_EXHIBIT_PLAN_SOURCE_DATA.json';compat=json.load(open(compatpath));ct={r['Id']:r for r in compat['Tanks']};example=d['ConditionalSpecimenExamplesSeparate'];chk(sha(compatpath)==example['CurrentCompatibilityDataSHA256'],'compat source SHA')
creature=A/'creatures/CREATURE_ART_MANIFEST.json';cm=json.load(open(creature));arts={r['species']:r for r in cm['art']};chk(sha(creature)==example['ExactCreatureManifestSHA256'],'fish art SHA')
prior=json.load(open(A/'aquarium_planning/EXHIBIT_CURRENT_MESH_CLEARANCE.json'));supp=json.load(open(A/'aquarium_planning/EXHIBIT_SUPPLEMENT_RESULT.json'));rest={x['Key']:x for x in prior['Variants']};rest.update({x['Key']:x for x in supp['Variants']})
extraP=ASM/'reports/ACTUAL_CONDITIONAL_MULTIPLE_FISH_PREVIEW_PROOF.json';extra=json.load(open(extraP));chk(extra['PreviewOnlyNoPaidMasterOrAuthorityMutation']and extra['OriginalPaidMasterSHA256']==sha(master),'preview-only')
preview=[];minInitial=100;minAdditional=100;scaleerrs=[]
for isExtra,examples in ((False,example['ActualExamples']),(True,extra['AdditionalActualCompatibleExamples'])):
    for e in examples:
        tid=e['TankId'];sp=e['SpeciesId'];sz=e['SizeClass'];m,T,w,ww=tanks[tid]
        water=e.get('ConditionalWaterType') or next(x['ConditionalWaterType']for x in example['ActualExamples']if x['TankId']==tid)
        chk(any(x['SpeciesId']==sp and x['CaptureEnabledByCurrentDefault']and sz in x['SizeClasses']for x in ct[tid]['ActualCompatibleSpeciesByWater'][water]),(tid,sp,sz,'incompatible source'))
        raw=A/(e.get('ExactExistingCreatureRawPath')or e['ExactApprovedRawSourcePath']);rawsha=e.get('ActualSourceRawSHA256')or e['ActualRawSHA256'];chk(sha(raw)==rawsha and any(v['sha256']==rawsha for v in arts[sp]['variants']),(tid,sp,'wrong creature binary'))
        bb=np.array(e['ActualEvaluatedWetLocalBoundsBlender']);chk(np.max(abs(np.array(e['ExactWetLocalVolumeBlender'])-w))<1.e-6,(tid,'wet box mismatch'))
        reserve=float(np.min(np.concatenate([bb[0]-w[0],w[1]-bb[1]])));chk(reserve>0 and abs(reserve-(e.get('MinimumActualWetClearance')or e['ActualMinimumWetClearance']))<1.e-5,(tid,sp,'wet margin mismatch',reserve))
        wb=xf(T,bb)
        if tid=='TankApexA':
            priorbox=np.array([m['WetBoundsBlenderLo'],m['WetBoundsBlenderHi']]);oldres=float(np.min(np.concatenate([bb[0]-priorbox[0],priorbox[1]-bb[1]])))
            chk(oldres>0 and abs(oldres-e['MinimumActualWetClearanceInPriorCanonicalVolume'])<1e-5 and np.max(abs(priorbox-np.array(e['PredecessorCanonicalWetVolumeBlender'])))<1e-7,('prior canonical volume',oldres))
            chk(w.shape==(2,3) and np.max(abs(w[1]-w[0]-np.array([20,28.8,11])))<1e-7,'actual expanded true wet')
            chk(e['ExpandedMarkerPlotXYZSourceOnly']==m['ProposedExpandedWetMarkerPlotXYZ']==[0,13.17,13],'only proposed marker')
            apexreserv={'NewActualWetReserve':reserve,'PriorCanonicalActualWetReserve':oldres,'NoRuntimeMarkerChange':True}
        if not isExtra:
            chk(np.max(abs(wb-np.array(e['ActualWorldBoundsBlender'])))<.0001,(tid,'actual world bounds mismatch'))
            minInitial=min(minInitial,reserve)
        else:minAdditional=min(minAdditional,reserve)
        oldfit=e.get('CanonicalExhibitFitScale')or e['CanonicalExhibitFitSmallScale'];v=rest[raw.stem];L,H,W=v['RestSize'];X,Z,Y=w[1]-w[0];mult={'Small':.78,'Standard':1,'Large':1.18}[sz]
        exact=min(24/L,Z*.84/L,Y*.86/H,X*.59/W)if sp=='MIREMAW'else min(min(X*.44,Z*.60)*mult/L,Z*.64/L,Y*.47/H,min(X,Z)*.42/W)
        # Preview derives same formula from evaluated pose AABB, not the
        # actual neutral native mesh dimensions; explicitly note difference.
        scaleerrs.append({'TankId':tid,'SpeciesId':sp,'ExtraPreview':isExtra,'ActualEvaluatedPoseIllustrativeFitScale':oldfit,'CanonicalNeutralRestFitScale':exact,'RelativeDifference':oldfit/exact-1})
        preview.append({'TankId':tid,'SpeciesId':sp,'ExampleId':e['ConditionalSpecimenExampleId'],'ExtraPreview':isExtra,'ActualWetLocalBounds':bb.tolist(),'ActualWorldBoundsDerivedFromExactPoseAABB':wb.tolist(),'ActualMinWetClearance':reserve})
chk(len(preview)==22 and len({x['ExampleId']for x in preview})==22,'exact source preview count')
allmin=100;sameMin=100;crossMin=100;counts={}
for i,a in enumerate(preview):
    counts[a['TankId']]=counts.get(a['TankId'],0)+1
    for b in preview[i+1:]:
        dist,gap=sep(a['ActualWorldBoundsDerivedFromExactPoseAABB'],b['ActualWorldBoundsDerivedFromExactPoseAABB']);chk(dist>0,(a,b,'preview actual AABB overlap'))
        allmin=min(allmin,dist)
        if a['TankId']==b['TankId']:sameMin=min(sameMin,dist)
        else:crossMin=min(crossMin,dist)
chk(counts==extra['CountsByTankIllustrativeNotOwnership'],(counts,extra['CountsByTankIllustrativeNotOwnership']))
chk(counts['TankApexA']==1 and all(2<=n<=3 for tid,n in counts.items()if tid!='TankApexA'),'ordinary multi visual counts')
chk(abs(minAdditional-extra['MinimumAdditionalActualWetClearance'])<1.e-5,'reported min extra wet')
# Recorded conservative per-extra separation may use largest single axis
# rather than Euclidean separation; actual computed gap must be >= reported.
chk(sameMin+1.e-6>=extra['MinimumAdditionalActualConservativeAABBSeparation'],(sameMin,extra['MinimumAdditionalActualConservativeAABBSeparation']))
out=R/'ACTUAL_EXPANDED_APEX_FINAL_350_PAID_BINDINGS_AND_22_PREVIEW_FIT_AUDIT.json'
out.write_text(json.dumps({'SourceOnly':True,'NativeStudioVerified':False,'NoGameAuthorityClaim':True,'ExactActualMasterSHA256':sha(master),'ExactActualMasterLedgerSHA256':sha(ledgerp),'ExactCurrentTenModelContactMetadataSHA256':sha(contact),'ActualTankPaidIDsIndependentlyChecked':len(ids),'ActualPaidTankTrianglesVerified':tri,'All350IndividualExactRawPathHashAndTransformMatch':True,'ActualMaxImportedBoundsDifferenceStuds':maxBoundErr,'ActualMaxWorldMatrixDifference':maxMatrixErr,'ActualTankRows':rows,'ActualSeparateSpecimenPreviewCount':len(preview),'OriginalMasterConditionalSpecimenCount':len(example['ActualExamples']),'OriginalMasterPreviewMinActualWetReserve':minInitial,'ExactAdditionalTransientPreviewProofSHA256':sha(extraP),'TransientAdditionalSpecimenCount':len(extra['AdditionalActualCompatibleExamples']),'TransientAdditionalMinActualWetReserve':minAdditional,'All22ActualPreviewAABBsPositivePairSeparation':True,'MinAllPairTrueEuclideanAABBSeparation':allmin,'MinSameTankTrueEuclideanAABBSeparation':sameMin,'MinCrossTankTrueEuclideanAABBSeparation':crossMin,'CountsByTankIllustrativeNotOwnership':counts,'PreviewRows':preview,'EvaluatedPoseIllustrativeVsCanonicalNeutralFitScaleAudit':scaleerrs,'ExpandedApexVerifiedSeparateBossCurrentAndOldWet':apexreserv,'Checks':checks},indent=2)+'\n')
print('INDEPENDENT ACTUAL 350/22 ASSEMBLY',checks,len(ids),tri,'raw bounds max err',maxBoundErr,'matrix',maxMatrixErr,'actual wet margins',minInitial,minAdditional,'pair',sameMin,crossMin,'sha',sha(out))
