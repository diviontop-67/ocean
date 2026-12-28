"""Extract only measured structural dependency supplement, unchanged IDs."""
from pathlib import Path
import hashlib,json
from roof_contract import *
D=ROOT/'reports'
tiers=[]
for t in ('Near','LOD1'):
 l=D/f'UNIFIED_SHELL_{t}_ACTUAL_MODEL_LEDGER.json';p=D/f'UNIFIED_SHELL_{t}_ACTUAL_GEOMETRY_PROOF.json'
 if not(l.exists() and p.exists()):continue
 a=json.loads(l.read_text());b=json.loads(p.read_text())
 if a['MasterBlendSHA256']!=b['ActualMasterBlendSHA256']:continue
 contacts={r['A']:r for r in b['ActualGeometrySupportContacts']if r['Reason']=='Measured added purchase prerequisite prevents floating canopy'}
 rows=a['ProposedMeasuredSupportDependencies'];assert set(rows)==set(contacts) and len(rows)==32
 for k,r in rows.items():assert contacts[k]['B']==r['CandidateDirectSupportHeaderOrPortal'] and contacts[k]['Contact'] and k in OWN and contacts[k]['B']in OWN and P[k]['Category']=='OverheadFrameSection'
 assert b['PrivateCoreClosureCountUnchanged']==27 and b['PublicCoreWithProposedSupportClosureCount']==74
 tiers.append({'Tier':t,'LedgerSHA256':sha(l),'ActualProofSHA256':sha(p),'ActualMasterBlendSHA256':a['MasterBlendSHA256'],'Rows':rows,'MeasuredContacts':contacts})
assert tiers
rows=tiers[0]['Rows']
for t in tiers[1:]:assert t['Rows']==rows
out={'ExistingExactKitSHA256':sha(PIECES_PATH),'ExactLayoutSHA256':sha(LAYOUT_PATH),'ExistingPieceCountUnchanged':len(P),'DependencyRowsCount':32,'SupplyOnlyAdditionalRequiresAll':{k:r['AddRequiresAll']for k,r in sorted(rows.items())},'NoNewPurchaseIdsOrAmounts':True,'ExistingPrivateCoreClosure27':True,'ExistingPublicCoreClosure74':True,'ActualVerifiedTiers':tiers,'FinalBothTiersReady':len(tiers)==2,'RuntimeAdoptionPending':True,'NativeVerified':False}
path=D/'MEASURED_ROOF_FRAME_SUPPORT_DEPENDENCY_SUPPLEMENT.json';path.write_text(json.dumps(out,indent=2)+'\n');print(path.name,sha(path),'rows',len(rows),'tiers',[x['Tier']for x in tiers])
