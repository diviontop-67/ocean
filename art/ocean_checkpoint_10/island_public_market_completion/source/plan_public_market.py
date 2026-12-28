"""Exact additive COMMON island public market proposal, derived from the
already verified actual native-shaped island plan and current source. No
private plot edits, no real NPC/template/auth changes, no native install."""
from pathlib import Path
import hashlib,json,math
P=Path(__file__).resolve().parents[1];ART=P.parent;current=ART.parent/'ocean_v12_ambient_integrated';prior=ART/'island_village_refit/VILLAGE_LAYOUT_SOURCE_PLAN.json';old=json.loads(prior.read_text());unified=ART/'aquarium_unified_plan/revised/reports/Unified_Aquarium_Audited_Loop_Candidate.json';U=json.loads(unified.read_text());sha=lambda p:hashlib.sha256(Path(p).read_bytes()).hexdigest()
assert sha(current/'src/overhaul_world/WorldConfig.luau')==old['SourceWorldConfigSHA256'];assert sha(current/'src/overhaul_world/WorldBuilder.luau')==old['SourceWorldBuilderSHA256'];assert len(old['Plots'])==6
roles={'FrameDealer':('Sub Sales','Gable','MarineBlue','HoneyOak','Visitor_Collector_A'),'FrameEngineer':('Frame Engineer','LeanTo','ClayRose','DarkOak','Visitor_Explorer_B'),'UtilityDealer':('Utilities','Hip','GardenGreen','HoneyOak','Visitor_Casual_A'),'GearDealer':('Explorer Gear','AsymmetricGable','DenimBlue','DarkOak','Visitor_Explorer_A')}
def hits(a,b,pad=.0):return a[0]<b[2]+pad and a[2]>b[0]-pad and a[1]<b[3]+pad and a[3]>b[1]-pad
def world_box(loc,yaw,box):
 x,z=loc;sgn=1 if yaw==0 else -1;points=[(x+sgn*a,z+sgn*b)for a in (box[0],box[2])for b in (box[1],box[3])];return [min(q[0]for q in points),min(q[1]for q in points),max(q[0]for q in points),max(q[1]for q in points)]
reserved=[(p['Id'],p['XZ'])for p in old['Plots']]+[('ApprovedResearchServices',old['ShopReservedXZ']),('ApprovedHarbor',old['HarborReservedXZ'])]
existing=[]
for p in old['DecorativeProps']:
 x,z=p['X'],p['Z'];rx,rz=p['HalfExtent'];existing.append((p['Id'],[x-rx,z-rz,x+rx,z+rz]))
for x in(-102,-64,-25,25,64,102):
 for z in(-11.8,11.8):existing.append((f'NativeLamp_{x}_{z}',[x-1,z-1.52,x+1,z+1.52]))
for z in(-8.4,8.4):existing.append((f'NativeBench_{z}',[-104-2.6,z-1.15,-104+2.6,z+1.15]))
stalls=[];extraRoutes=[];checks=0
for m in old['Merchants']:
 key=m['Id'];x,z=m['Stand'];yaw=0 if z>0 else 180;front=roles[key];roof=[-2.65,-1.75,2.65,4.75];bx=world_box((x,z),yaw,roof)
 assert -125<bx[0]<bx[2]<125 and -17<bx[1]<bx[3]<17
 for name,b in reserved+existing:
  assert not hits(bx,b,.04),(key,'planned canopy overlaps existing actual reserved object',name,bx,b);checks+=1
 row={'Id':key,'SignText':front[0],'RoofKind':front[1],'Accent':front[2],'Timber':front[3],'ExactNativeOutfitKey':front[4],'PlacementLocalRobloxXYZ':[x,0,z],'YawDegrees':yaw,'ExactNativeStandAbsoluteY':3.15,'ExactNativeInteractXZ':m['Interact'],'ActualProtectedStandRelativeXZ':[-1.85,-1.85,1.85,1.85],'LocalRoofBoxXZ':roof,'WorldConservativeRoofBoxXZ':bx,'MinimumHeadClearanceAboveGround':6.55,'NoChangedInteractionOrCollisionAuthority':True};stalls.append(row);extraRoutes.append({'Id':key+'_ActualInteractToStand','Points':[m['Interact'],m['Stand']],'HalfWidth':1.25})
inlays=[]
for q in old['Plots']:
 x,z=q['Center'][0],q['Center'][2];sgn=1 if z>0 else-1;center=[x,sgn*10.8];inlays.append({'Id':'PublicEntryPlaza_'+q['Id'],'CenterXZ':center,'Radius':2.30,'Accent':('SeaTeal','WarmGold','OceanNavy')[(int(q['Id'][-2:])-1)%3],'GroundOnly':True})
for x,c in((-52,'WarmGold'),(52,'SeaTeal')):inlays.append({'Id':'PromenadeMeetingInlay_'+str(x),'CenterXZ':[x,0],'Radius':2.72,'Accent':c,'GroundOnly':True})
# Keep every flat overlay wholly in common strip and native core; actual
# existing visual surface will be sampled from real imported terrain.
for item in inlays:
 x,z=item['CenterXZ'];r=item['Radius'];bb=[x-r,z-r,x+r,z+r];assert bb[1]>-17 and bb[3]<17
 for name,b in reserved:assert not hits(bb,b),('ground inlay reserve',item['Id'],name);checks+=1
out={'Schema':'TempestTidePublicMarketIslandVisualCandidateV1','ExactPredecessorCommonIslandPlanSHA256':sha(prior),'ExactPredecessorWorldConfigSHA256':old['SourceWorldConfigSHA256'],'ExactPredecessorWorldBuilderSHA256':old['SourceWorldBuilderSHA256'],'ExactNewPrivateUnifiedPlanSHA256':sha(unified),'NoPrivatePlotArchitectureChanged':True,'GroundNormalizedY':0,'SourceRuntimeGroundY':old['GroundY'],'ActualSixOriginalPlotReserves':old['Plots'],'ActualExistingMerchantStations':old['Merchants'],'MarketCanopies':stalls,'AdditionalNativeStandApproachVerificationRoutes':extraRoutes,'ActualExistingProtectedRoutes':old['Routes'],'FlatPublicInlays':inlays,'PlanBoxChecks':checks,'NativeAppearance':{'ActualRuntimeFactory':'VisitorAvatarFactory genuine R15 required by current source MerchantAvatarReady','FactorySourceSHA256':sha(current/'src/overhaul_world/VisitorAvatarFactory.luau'),'InteractionContextSourceSHA256':sha(current/'src/submarine/SubmarineInteractionContext.luau'),'NoFabricatedNPCVisualReadiness':True,'NoR6NativeClaim':True,'ResearchServicesPreserveExactApprovedCompactShopAssets':True},'AllExistingPublicAssetSourceBytesPreserved':True,'NativeValidated':False,'VisualOnlyNoCollisionOrAuthorityChange':True}
(P/'PUBLIC_MARKET_COMMON_PLAN.json').write_text(json.dumps(out,indent=2)+'\n');print('EXACT_COMMON_MARKET_PLAN',checks,[(q['Id'],q['WorldConservativeRoofBoxXZ'])for q in stalls],sha(P/'PUBLIC_MARKET_COMMON_PLAN.json'))
