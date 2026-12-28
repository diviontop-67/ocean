"""Actual raw skinning under exact current fallback source motion, with
bounded continuous exhibit phase. New species art is not live-admitted."""
import os
os.environ.setdefault('OPENBLAS_NUM_THREADS','1');os.environ.setdefault('OMP_NUM_THREADS','1')
from pathlib import Path
import json,math,hashlib,struct,time,numpy as np
R=Path(__file__).resolve().parents[1];WORK=R.parents[1];sha=lambda p:hashlib.sha256(Path(p).read_bytes()).hexdigest()
source=R/'ACTUAL_CURRENT_RIVER_SOURCE_ANGLE_SAMPLES.json';data=json.loads(source.read_text());samples=data['ExactSourceAngleSamples'];other=data['ExactOtherStateSamples'];assert len(samples)==512 and len(other)==640
runtime=WORK/'ocean_v12_multifish_candidate/src/subcapture/CreatureMotion.luau';fitSource=WORK/'ocean_v12_multifish_candidate/src/overhaul_world/AquariumExhibitRules.luau'
assert sha(runtime)=='c9ee877de0c80b6f7b79c56cd80028dbf223236bae05663195dbce5c373b1a7a'
# Use independent previously checked mathematical raw GLTF weighted rest/pose
# reader and per-influence chain derivative support. Import definitions only:
# never run or modify the original 29-family audit.
old=R.parent/'aquarium_planning/multifish_independent_qa/audit_reserved_raw_weighted_exhibit.py'
s=old.read_text();defs=s[s.index("AX={'Fin'"):s.index('rows=[];total=0;start=time.time();xf=[]')]
exec(defs,globals())
rows=[];total=0;start=time.time()
for f in sorted((R/'models').glob('*/*_ArtistManifest.json')):
 family=json.loads(f.read_text());key=family['ProposedSpeciesId']
 for row in family['Variants']:
  name=row['variant'];p=f.parent/(name+'.glb');m=raw_load(p,row['sha256']);dims=m['RestDims'];ref=np.array(row['restBounds']['dimensions'])[[0,2,1]]
  assert np.max(abs(dims-ref))<.003,(p,dims,ref)
  h,v,s,n=full_pose(m,samples);ha,va,sa,na=full_pose(m,other);D=derivative_bound(m);pad=D*data['FullJointSharedPhasePeriod']/data['PhaseCount']*.5+.003
  ch,cv,cs=h+pad,v+pad,s+pad
  # New IDs use current conservative generic sphere. Explicit hypothetic
  # original River tank fit is recorded, not a new compatibility grant.
  bound=max(dims[0]*.74,float(np.linalg.norm(dims))*.60);axisMargin=bound-max(ch,cv);sphereMargin=bound-cs
  fits=data['HypotheticalExistingRiverFitUnapprovedAdmission'][key][name];assert fits['SHA']==sha(p)
  fitMargins={}
  for cls,q in fits['Fits'].items():
   mm=[q['HalfX']-q['RadiusX']-ch*q['Scale'],q['HalfY']-q['RadiusY']-cv*q['Scale'],q['HalfZ']-q['RadiusZ']-ch*q['Scale']]
   fitMargins[cls]={'ActualSourceFit':q,'ActualIndependentAllPhaseMotionMarginsXYZ':mm,'Pass':min(mm)>0}
  # Authored artist shape full weighted fallback state envelope is measured,
  # no arbitrary authoritative spawn/cargo bound asserted for new IDs.
  rec={'ProposedSpeciesId':key,'Variant':name,'RawSHA256':sha(p),'ActualRestDimensionsXYZ':dims.tolist(),'ActualMaximumRestBindMatrixError':max(q['BindVertexError']for q in m['Parts']),'ActualDistinctRawVertexCount':sum(len(q['V'])for q in m['Parts']),'ActualExactSourceExhibitPoseCount':len(samples),'ActualOtherStatePoseCount':len(other),'ActualWeightedVertexEvaluations':n+na,'SampledExhibitHoriz':h,'SampledExhibitVerticalHalf':v,'SampledExhibitSphereRadius':s,'ActualPhaseDerivativeUpperBound':D,'ExactContinuousPhasePad':pad,'CertifiedExhibitHorizontalRadius':ch,'CertifiedExhibitVerticalHalf':cv,'CertifiedExhibitSphereRadius':cs,'CurrentUnknownSpeciesCellFitSphere':bound,'ActualContinuousSphereReserveAgainstCurrentGenericCellBound':sphereMargin,'ActualOtherStateSampleMaximumRadius':sa,'ActualOtherStateSampleMaximumHorizontalRadius':ha,'ActualOtherStateSampleMaximumVerticalHalf':va,'ActualStillUnapprovedHypotheticalRiverSingleSpecimenMargins':fitMargins}
  rows.append(rec);total+=n+na;assert sphereMargin>0 and axisMargin>0,(p,sphereMargin,axisMargin)
  print('ACTUAL_ADVANCED_RAW_WEIGHTED',name,round(sphereMargin,4),'river lowest',round(min(min(x['ActualIndependentAllPhaseMotionMarginsXYZ'])for x in fitMargins.values()),4),flush=True)
assert len(rows)==21
out=R/'ACTUAL_RIVER_21_CONTINUOUS_RAW_WEIGHTED_FIT_PROOF.json';result={'SourceOnly':True,'NativeStudioVerified':False,'NoNewSpeciesCaptureSpawnOrEconomyAuthority':True,'ActualCurrentMotionSHA256':sha(runtime),'ActualCurrentFitSHA256':sha(fitSource),'ActualSourceSampleSHA256':sha(source),'IndependentExistingRawDecoderSHA256':sha(old),'ActualFamilies':7,'ActualLODVariants':21,'ActualExactWeightedPoseEvaluations':len(rows)*(len(samples)+len(other)),'ActualWeightedVertexEvaluations':total,'MinimumContinuousGenericCellSphereReserve':min(q['ActualContinuousSphereReserveAgainstCurrentGenericCellBound']for q in rows),'HypotheticalRiverSingleFitCasesRequiringDifferentAdmissionOrReservedCell':[{'Variant':q['Variant'],'SizeClass':sz}for q in rows for sz,f in q['ActualStillUnapprovedHypotheticalRiverSingleSpecimenMargins'].items() if not f['Pass']],'Rows':rows}
out.write_text(json.dumps(result,indent=2)+'\n');print('ADVANCED_RIVER_CONTINUOUS_RAW_PASS',sha(out),result['ActualExactWeightedPoseEvaluations'],total,result['MinimumContinuousGenericCellSphereReserve'],'sec',time.time()-start)
