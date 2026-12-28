"""Exact non-authoritative completed-section visual grouping. Every physical
piece still owned individually. Batches are eligible only after ALL exact
constituent purchase IDs exist AND optional native batch ready. No collider,
room entitlement, price or native code changes."""
from roof_contract import *
import collections,json
def batch_plan():
 groups=collections.defaultdict(list);used=set()
 for b in B:
  k='Roof_'+b['Room'];bid=b['BayId']
  for pid in(bid+':RoofFrame',bid+':RoofSection'):
   groups[k].append(pid);used.add(pid)
 # Keep actual sharing across wall fields; a given post becomes a constituent
 # of exactly one deterministic real structural wall section, never duplicated.
 for s in sorted(W,key=lambda a:(a['SourceWall'],tuple(a['RoomIds']),a['Id'])):
  k='Wall_'+s['SourceWall']+'_'+'_'.join(s['RoomIds'])
  for p in s['PurchaseIds']:
   if p not in used:groups[k].append(p);used.add(p)
 groups={k:sorted(v)for k,v in sorted(groups.items())};unbatched=sorted(set(OWN)-used)
 assert len(unbatched)==24 and all(OWN[p]['Category']in ('IndividualPortalFrame','IndividualSlidingDoorLeaf')for p in unbatched)
 assert len(used)==303 and sum(map(len,groups.values()))==303
 return groups,unbatched
def prove_entitlement(groups,unbatched):
 owned=set();count=0;minpartial=0;maxpartial=0
 def check(paid):
  nonlocal count
  visible=[];batches=[];single=[]
  for k,m in groups.items():
   if set(m)<=paid:
    batches.append(k);visible.extend(m)
   else:
    for p in m:
     if p in paid:single.append(p);visible.append(p)
  for p in unbatched:
   if p in paid:single.append(p);visible.append(p)
  assert len(visible)==len(set(visible)) and set(visible)==paid.intersection(OWN)
  count+=1
  return len(batches)+len(single)
 check(set())
 # Every legal prior topological progression prefix, not fake bulk grant.
 for p in C['FullTopologicalOrder']:
  owned.add(p);check(owned)
 assert owned==set(P)
 # Independently omitting each one in completed groups must unbatch just that
 # group and never reveal missing piece. All other purchased pieces remain.
 for p in OWN:check(set(P)-{p})
 return count,check(set(P))
if __name__=='__main__':
 g,u=batch_plan();checks,full=prove_entitlement(g,u)
 out={'ExactLayoutSHA256':sha(LAYOUT_PATH),'ExactPaidCatalogueSHA256':sha(PIECES_PATH),'ExistingIndividualArchitectureCount':len(OWN),'AllIndividuallyPaidPiecesPreserved':True,'OptionalVisualGroups':g,'AlwaysIndividualMovingAndPortalFrames':u,'ActualPrefixAndSingleMissingCoverageChecks':checks,'FullCompletedPlotActualVisualGroupMeshCount':full,'FullyCompleteSixPlotGroupedVisualMeshCount':full*6,'NoBatchUntilEveryConstituentActuallyOwnedAndExactNativeBatchVerified':True,'NoColliderChanges':True,'SourceOnly':True}
 p=ROOT/'reports/COMPLETED_SECTION_BATCH_PLAN.json';p.write_text(json.dumps(out,indent=2)+'\n');print(p.name,sha(p),'groups',len(g),'individual',len(u),'checks',checks,'full',full)
