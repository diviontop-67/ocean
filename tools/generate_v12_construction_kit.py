"""Generate server-only 884-piece canonical design/physically supported edition.
Input exact frozen design JSON and actual artist measured roof support ledger
and proof. Never reads/fetches/assigns any Roblox AssetId or activates art.
"""
import argparse,hashlib,json
from pathlib import Path
BASE='909f62b205223d3e58fff00efe606811cd6a839f8da880a0935d31d42935f604'
LAYOUT='76acccfe5f6b9dd0954e4091b9864b72554daeba46b87db50a2b1c1c24e33879'
GLASS='4b06b6cc4b76eea4447ed409279ba2cd460fe25819191b0030d8feb507ebb13e'
def sha(p):return hashlib.sha256(p.read_bytes()).hexdigest()
def canonical(v):return json.dumps(v,sort_keys=True,separators=(',',':')).encode()
def lua(v):
 if isinstance(v,str):return json.dumps(v,ensure_ascii=True)
 if isinstance(v,bool):return str(v).lower()
 if isinstance(v,(int,float)):return str(v)
 if isinstance(v,list):return '{'+','.join(lua(x)for x in v)+'}'
 if isinstance(v,dict):return '{'+','.join('['+lua(k)+']='+lua(x)for k,x in v.items()if x is not None)+'}'
 raise ValueError(type(v))
def order(prior,rows,expected):
 paid=set();out=[];remaining=list(prior);assert set(remaining)==set(expected)and len(remaining)==len(set(remaining))
 while remaining:
  ready=[k for k in remaining if set(rows[k]['RequiresAll'])<=paid and all(set(x)&paid for x in rows[k]['RequiresAnyGroups'])]
  assert ready,'No legal topological construction order'
  k=ready[0];paid.add(k);out.append(k);remaining.remove(k)
 return out
def main():
 ap=argparse.ArgumentParser();ap.add_argument('--kit',type=Path,required=True);ap.add_argument('--ledger',type=Path,required=True);ap.add_argument('--proof',type=Path,required=True);ap.add_argument('--out',type=Path,required=True);ap.add_argument('--support-out',type=Path,required=True);ap.add_argument('--glass-reorder',type=Path);a=ap.parse_args()
 assert sha(a.kit)==BASE;d=json.loads(a.kit.read_text());assert d['ExactLayoutSHA256']==LAYOUT and d['TotalPlannedPaidPieces']==884
 l=json.loads(a.ledger.read_text());g=json.loads(a.proof.read_text());assert l['ExactPaidCatalogueSHA256']==BASE and l['ExactLayoutSHA256']==LAYOUT and g['ExactPieceCatalogueSHA256']==BASE and g['NativeVerified']==False
 deps=l['ProposedMeasuredSupportDependencies'];assert len(deps)==32 and g['PrivateCoreClosureCountUnchanged']==27 and g['PriorPublicCoreCount']==g['PublicCoreWithProposedSupportClosureCount']==74 and not g['PublicCoreNewNeededIds']
 evidence={frozenset((k['A'],k['B'])):k for k in g['ActualGeometrySupportContacts'] if k.get('Reason')=='Measured added purchase prerequisite prevents floating canopy'}
 normalized={key:row['AddRequiresAll'] for key,row in sorted(deps.items())};assert len(evidence)==32
 for key,values in normalized.items():
  assert len(values)==1 and key in d['PieceRows'] and values[0] in d['PieceRows']
  q=d['PieceRows'][key];dep=d['PieceRows'][values[0]]
  assert q['Category']=='OverheadFrameSection'and dep['Category']in ('IndividualWallBeam','IndividualPortalFrame')
  # Legacy grandfathered owning a room also owns the required paid support;
  # never force an unrelated previously locked room into a migrated profile.
  assert set(q['RoomIds'])<=set(dep['RoomIds'])
  ev=evidence[frozenset((key,values[0]))];assert ev['Contact'] is True and (ev['TriangleIntersections']>0 or ev['ActualMinVertexToOtherSurface']<=.008)
 support_sha=hashlib.sha256(canonical(normalized)).hexdigest();edition=hashlib.sha256(canonical({'BasePaidCatalogueSHA256':BASE,'SupportDependencySHA256':support_sha,'LayoutSHA256':LAYOUT})).hexdigest()
 r={'SourceSHA256':BASE,'SupportDependencySHA256':support_sha,'EditionSHA256':edition,'ExactLayoutSHA256':LAYOUT,'Version':'Unified68x70_GranularDesignV2','Rows':{},'RoomSafe':d['RoomSafeStructurePieceIds'],'TankRequired':d['TankCommissionRequiredPieceIds'],'TankAll':d['TankAllPlannedPieceIds'],'ApexDry':d['ApexDrySafetyPieceIds']['TankApexA']['DryWalkReadyPieces'],'Portal':d['PortalPieceIds'],'Core':d['StarterCoreRequired'],'PublicCore':d['StarterPublicCoreRequired']}
 for key,v in sorted(d['PieceRows'].items()):
  assert v['PieceId']==key and v['VisiblePiece'] and v['PositivePurchaseRequiredForNewOwner'] and v['MeshBinding']['PlanKey']==key and v['PriceCoins']is None and v['CreditCost']is None
  row={'Category':v['Category'],'Rooms':v['RoomIds'],'RequiresAll':list(dict.fromkeys(v['RequiresAll']+normalized.get(key,[]))),'RequiresAnyGroups':v['RequiresAnyGroups']}
  if 'TankId'in v['PlacementPlan']:row['TankId']=v['PlacementPlan']['TankId']
  r['Rows'][key]=row
 if a.glass_reorder:
  assert sha(a.glass_reorder)==GLASS
  q=json.loads(a.glass_reorder.read_text())
  assert q['ExactOriginalKitSHA256']==BASE and q['ProposedChangedRequiresAllRows']==150 and q['OldWholeGraphReachableCount']==q['ProposedWholeGraphReachableCount']==884 and q['AllOriginalPaidIdsAndPricesUnchanged'] and q['AllExistingPrivateRequiredSetsUnchanged']
  seen=set();prior={}
  for change in q['Rows']:
   key=change['PieceId'];row=r['Rows'][key]
   assert key not in seen and key.startswith('Exhibit:') and row['RequiresAll']==change['OldRequiresAll'] and row.get('TankId')
   new=change['ProposedRequiresAll'];assert len(new)==len(set(new)) and all(x in r['Rows'] and r['Rows'][x].get('TankId')==row['TankId'] and x!=key for x in new)
   seen.add(key);prior[key]=change['OldRequiresAll'];row['RequiresAll']=new
  assert len(seen)==150
  edition=hashlib.sha256(canonical({'BasePaidCatalogueSHA256':BASE,'SupportDependencySHA256':support_sha,'LayoutSHA256':LAYOUT,'GlassSupportReorderSHA256':GLASS})).hexdigest()
  r['EditionSHA256']=edition;r['Version']='Unified68x70_GranularDesignV3';r['GlassSupportReorderSHA256']=GLASS;r['PriorGlassRequirements']=prior
 r['FullOrder']=order(d['FullTopologicalOrder'],r['Rows'],r['Rows']);r['CoreOrder']=order(d['StarterCoreOrder'],r['Rows'],r['Core']);r['PublicOrder']=order(d['StarterPublicCoreOrder'],r['Rows'],r['PublicCore'])
 lines=['--!nonstrict','-- Generated server-only exact design catalogue and measured support supplement.','-- No live asset IDs or authority. Preserve stable IDs and bit ordering.','-- Base source SHA256 '+BASE+'. Support '+support_sha+'.','return {']
 for k,v in r.items():
  if k=='Rows':
   lines.append(' Rows = {')
   for k1,x in v.items():lines.append('  ['+lua(k1)+']='+lua(x)+',')
   lines.append(' },')
  else:lines.append(' ['+lua(k)+']='+lua(v)+',')
 lines.append('}');a.out.write_text('\n'.join(lines)+'\n')
 out={'SourceOnly':True,'NativeVerified':False,'BasePaidCatalogueSHA256':BASE,'LayoutSHA256':LAYOUT,'SupportDependencySHA256':support_sha,'EditionSHA256':edition,'ActualMeasuredModelLedgerSHA256':sha(a.ledger),'ActualMeasuredGeometryProofSHA256':sha(a.proof),'ActualVerifiedContactCount':32,'ExactPrivateCore':27,'ExactPublicCore':74,'ExactPaidIds':884,'RequiresAllAdditions':normalized,'ResultGeneratedModuleSHA256':sha(a.out)}
 if a.glass_reorder:out.update(GlassSupportReorderSHA256=GLASS,GlassSupportChangedRows=150,GlassSourceProposalVerified=True,NativeVerified=False,ApexDeckFinalActualContactProofRequiredBeforeNativeAdmission=True,AllPaidIdsAndPriceGroupsUnchanged=True)
 a.support_out.write_text(json.dumps(out,indent=2,sort_keys=True)+'\n');print('edition',edition,'support',support_sha,'data',sha(a.out),'32 actual supports, unchanged core27/public74')
if __name__=='__main__':main()
