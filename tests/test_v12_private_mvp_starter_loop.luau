--!nonstrict
-- Actual source regression against the exact verified feature checkout. All persistent
-- state is a new isolated dictionary bound to the synthetic fixture UID only.
local C=require('../src/aquarium/AquariumCatalog')
local P=require('../src/aquarium/AquariumProfile')
local R=require('../src/aquarium/AquariumRules')
local D=require('../src/aquarium/AquariumConstructionDomain')
local S=require('../src/aquarium/ProfileStore')
local A=require('../src/aquarium/AquariumService')
local serde=require('@lune/serde')
local M=require('./fixtures/owner_private_mvp/OwnerMVPStarterLoopSyntheticFixture')
local deps={Catalog=C,Profile=P,Rules=R,ConstructionDomain=D,ProfileStore=S,Service=A,MeasureSize=function(v)return #serde.encode('json',v) end}
local domain=D.new({PricingApprovalSHA256=D.SourceSHA256})
local n=0;local function ck(v,msg)n+=1;assert(v,msg or 'check '..n)end
local function eq(x,y,msg)ck(x==y,(msg or '')..' got '..tostring(x)..' expected '..tostring(y))end
local function count(t)local k=0;for _ in pairs(t)do k+=1 end;return k end
local function same(a,b)if type(a)~=type(b)then return false end;if type(a)~='table'then return a==b end;for k,v in pairs(a)do if not same(v,b[k])then return false end end;for k in pairs(b)do if a[k]==nil then return false end end;return true end
ck(not pcall(M.new,deps,{}));ck(not pcall(M.new,deps,{IsolatedSyntheticTestConfirmed=true,NativeActivationAllowed=true}));ck(not pcall(M.new,deps,{IsolatedSyntheticTestConfirmed=false,NativeActivationAllowed=false}))
local f=M.new(deps,{IsolatedSyntheticTestConfirmed=true,NativeActivationAllowed=false})
local snap=f:Snapshot();local start=f:ReadSyntheticAuditForTestOnly()
eq(start.ActualMissingReadinessAdmissionRefusal,'ConstructionWorldUnavailable');eq(start.ActualPlot01Occupied,false);ck(start.SyntheticFixtureOnly and not start.NativeGameplayActivated)
local user=start.Profile.OwnerUserId;eq(user,902001);ck(P.Validate(start.Profile,user,domain));eq(count(domain:Decode(start.Profile.Aquarium.Construction.PurchasedBits)),0)
eq(snap.PlotId,'Plot02');eq(snap.Generation,1);eq(snap.Revision,0);eq(snap.Coins,150);eq(#snap.StoredFish,2);eq(#snap.ExhibitedFish,0);eq(snap.VisibleVisitorTarget,0);eq(snap.VisitorsPerMin,0)
for _,row in ipairs(snap.StoredFish)do eq(row.SpeciesId,'PEBBLEFIN');eq(row.MassGrams,C.SpecimenMassGrams('PEBBLEFIN','Small',1,nil));eq(row.SaleCoins,48)end
local function deny(rq,reason)
 local prior=f:ReadSyntheticAuditForTestOnly();local result=f:Apply(rq);eq(result.Success,false);eq(result.Reason,reason)
 local after=f:ReadSyntheticAuditForTestOnly();eq(after.BackendWrites,prior.BackendWrites);ck(same(after.Profile,prior.Profile));ck(same(after.ActualStoredEnvelope,prior.ActualStoredEnvelope));ck(same(result.Snapshot,f:Snapshot()))
end
local function req(action) return {Action=action,ExpectedGeneration=snap.Generation,ExpectedRevision=snap.Revision}end
deny({},'BadRequest');deny({Action='UnknownAction',ExpectedGeneration=1,ExpectedRevision=0},'BadRequest')
local bad=req('BuyNextPiece');bad.Coins=0;deny(bad,'BadRequest')
bad=req('BuyNextPiece');bad.OwnerUserId=902002;deny(bad,'BadRequest')
bad=req('BuyNextPiece');bad.PieceId='TankStarterA:BasePlate';deny(bad,'BadRequest')
bad=req('BuyNextPiece');bad.ExpectedGeneration+=1;deny(bad,'StaleGeneration')
bad=req('BuyNextPiece');bad.ExpectedRevision+=1;deny(bad,'StaleRevision')
bad=req('BuyNextPiece');bad.ExpectedRevision=0/0;deny(bad,'BadRequest')
deny(req('ExhibitStarter'),'InteractionNotAuthorizedInThisFixtureStage');deny(req('CollectIncome'),'InteractionNotAuthorizedInThisFixtureStage');deny(req('SaveTest'),'InteractionNotAuthorizedInThisFixtureStage')
local changes={};local privateBudget=0;local publicBudget=0
local function apply(action)
 local before=snap;local r=f:Apply(req(action));ck(r.Success,tostring(r.Reason));snap=r.Snapshot;eq(snap.TestOnly,true);eq(snap.SyntheticProfile,true);eq(snap.NativeStudioVerified,false);eq(snap.PlotId,'Plot02');ck(snap.Revision>before.Revision)
 local a=f:ReadSyntheticAuditForTestOnly();ck(P.Validate(a.Profile,user,domain));ck(not a.NativeGameplayActivated);eq(a.ActualPlot01Occupied,false);eq(a.Profile.Coins,snap.Coins)
 return a
end
local function replay()
 local before=f:ReadSyntheticAuditForTestOnly();local r,w=f:ReplayLastCanonicalOwnerForTestOnly();ck(r.Ok and r.Replayed,tostring(r.Reason));eq(w,0);local after=f:ReadSyntheticAuditForTestOnly()
 ck(same(after.Profile,before.Profile));ck(same(after.ActualStoredEnvelope,before.ActualStoredEnvelope))
end
local function buy(order,isPrivate)
 local firstIndex=1
 for i=firstIndex,#order do
  local key=order[i];eq(snap.NextPiece.PieceId,key);eq(snap.NextPiece.Coins,domain.Prices[key].Coins)
  local before=snap;local oldRequest=req('BuyNextPiece');local a=apply('BuyNextPiece');eq(snap.Coins,before.Coins-domain.Prices[key].Coins);eq(snap.PublicCoreCount,before.PublicCoreCount+1)
  local bits=assert(domain:Decode(a.Profile.Aquarium.Construction.PurchasedBits));eq(count(bits),snap.PublicCoreCount);ck(bits[key]);if isPrivate then privateBudget+=domain.Prices[key].Coins else publicBudget+=domain.Prices[key].Coins end
  for _,id in ipairs(domain.Keys)do if bits[id]then ck(domain.Index[id]~=nil);ck(domain.Rows[id]~=nil)end end
  changes[#changes+1]={PieceId=key,Spent=domain.Prices[key].Coins};eq(#snap.ExhibitedFish,if isPrivate then 0 else 1)
  if i<#order or isPrivate then eq(snap.VisibleVisitorTarget,0);eq(snap.VisitorsPerMin,0)end
  deny(oldRequest,'StaleRevision')
  if i==firstIndex or i==#order then replay()end
 end
end
buy(domain.CoreOrder,true);eq(privateBudget,90);eq(snap.Coins,60);eq(snap.PrivateCoreCount,27);eq(snap.PublicCoreCount,27);ck(snap.PrivateStarterReady and not snap.PublicStarterReady);eq(snap.Stage,'ExhibitStarter')
local a=f:ReadSyntheticAuditForTestOnly();eq(count(a.Profile.Aquarium.Tanks),1);ck(a.Profile.Aquarium.Tanks.TankStarterA);ck(a.ActualPrivateCommissionFixture and not a.ActualPublicCommissionFixture);eq(count(a.Profile.Aquarium.Construction.PublicRooms),0)
local first,second=snap.StoredFish[1].SpecimenId,snap.StoredFish[2].SpecimenId
a=apply('ExhibitStarter');eq(snap.Stage,'SellSample');eq(#snap.ExhibitedFish,1);eq(snap.ExhibitedFish[1].SpecimenId,first);eq(#snap.StoredFish,1);eq(snap.StoredFish[1].SpecimenId,second);eq(snap.VisibleVisitorTarget,0);eq(snap.VisitorsPerMin,0);replay()
a=apply('SellSample');eq(snap.Coins,108);eq(#snap.StoredFish,0);eq(count(a.Profile.Specimens),1);ck(a.Profile.Specimens[first]and not a.Profile.Specimens[second]);eq(snap.Stage,'BuildPublic');replay()
-- Public order is an approved ordered superset, not blindly assume prefix.
local publicRest={};local priv={};for _,id in ipairs(domain.CoreOrder)do priv[id]=true end;for _,id in ipairs(domain.PublicOrder)do if not priv[id]then publicRest[#publicRest+1]=id end end
eq(#publicRest,47);buy(publicRest,false)
eq(publicBudget,90);eq(snap.Coins,18);eq(snap.PrivateCoreCount,27);eq(snap.PublicCoreCount,74);eq(snap.Stage,'AwaitIncome');eq(snap.UnclaimedCoins,0);ck(snap.PrivateStarterReady and snap.PublicStarterReady);ck(snap.VisitorsPerMin>0 and snap.VisibleVisitorTarget>0 and snap.VisibleVisitorTarget<=8)
a=f:ReadSyntheticAuditForTestOnly();ck(a.ActualPublicCommissionFixture);eq(count(a.Profile.Aquarium.Tanks),1);eq(count(a.Profile.Aquarium.Construction.PublicRooms),1);ck(a.Profile.Aquarium.Construction.PublicRooms.StarterHall)
for _,k in ipairs(domain.PublicOrder)do ck(domain:Decode(a.Profile.Aquarium.Construction.PurchasedBits)[k])end
deny(req('CollectIncome'),'InteractionNotAuthorizedInThisFixtureStage')
local beforeClock=a;local oldGeneration=snap.Generation
ck(not pcall(f.AdvanceSyntheticClockForTestOnly,f,91));ck(not pcall(f.AdvanceSyntheticClockForTestOnly,f,-1))
snap=f:AdvanceSyntheticClockForTestOnly(60);eq(snap.Stage,'CollectIncome');eq(snap.UnclaimedCoins,6);eq(snap.Coins,18);eq(f:ReadSyntheticAuditForTestOnly().BackendWrites,beforeClock.BackendWrites)
a=apply('CollectIncome');eq(snap.Coins,24);eq(snap.UnclaimedCoins,0);eq(snap.Stage,'SaveTest');replay()
local beforeSave=a;eq(snap.SaveStatus,'NotSaved')
a=apply('SaveTest');eq(snap.Stage,'ReloadTest');eq(snap.SaveStatus,'SavedInTestMemory');ck(same(a.Profile.Specimens,beforeSave.Profile.Specimens));ck(same(a.Profile.Aquarium.Construction,beforeSave.Profile.Aquarium.Construction));ck(same(a.Profile.Receipts,beforeSave.Profile.Receipts));ck(same(a.ActualStoredEnvelope.Data,a.Profile))
local saved=a;local oldRequest=req('ReloadTest')
a=apply('ReloadTest');eq(snap.Stage,'Complete');eq(snap.SaveStatus,'ReloadedFromTestMemory');ck(snap.Generation>oldGeneration);eq(#snap.AllowedActions,0);eq(snap.Coins,24);eq(#snap.ExhibitedFish,1);eq(snap.ExhibitedFish[1].SpecimenId,first);ck(same(a.Profile.Specimens,saved.Profile.Specimens));ck(same(a.Profile.Aquarium.Construction,saved.Profile.Aquarium.Construction));ck(same(a.Profile.Receipts,saved.Profile.Receipts));ck(same(a.ActualStoredEnvelope.Data,a.Profile));deny(oldRequest,'StaleGeneration');deny(req('BuyNextPiece'),'InteractionNotAuthorizedInThisFixtureStage');deny(req('CollectIncome'),'InteractionNotAuthorizedInThisFixtureStage')
eq(a.TransformCalls,a.BackendWrites*2);eq(count(domain:Decode(a.Profile.Aquarium.Construction.PurchasedBits)),74);eq(count(a.Profile.Aquarium.Tanks),1);eq(count(a.Profile.Specimens),1)
-- Fault-injected actual service seam: uncertain callback must not retain the
-- synthetic station permission, produce a second purchase, or permit a retry.
local actualService
local faultService={new=function(options)
 actualService=A.new(options)
 actualService.ApplyOwner=function() error('offline injected owner callback failure') end
 return actualService
end}
local faultDeps=table.clone(deps);faultDeps.Service=faultService
local failing=M.new(faultDeps,{IsolatedSyntheticTestConfirmed=true,NativeActivationAllowed=false})
local faultStart=failing:Snapshot();local faultBefore=failing:ReadSyntheticAuditForTestOnly()
local faultResult=failing:Apply({Action='BuyNextPiece',ExpectedGeneration=faultStart.Generation,ExpectedRevision=faultStart.Revision})
eq(faultResult.Success,false);eq(faultResult.Reason,'FixtureAuthorityUncertain');eq(faultResult.Snapshot,nil)
eq(actualService.AuthorizeOwner(user,'BuyConstructionPiece',{PieceId=faultStart.NextPiece.PieceId},{PlotId='Plot02'}),false)
eq(actualService.IsDocked(user,faultStart.Generation),false)
ck(not pcall(failing.Snapshot,failing))
eq(failing:Apply({Action='BuyNextPiece',ExpectedGeneration=faultStart.Generation,ExpectedRevision=faultStart.Revision}).Reason,'SyntheticFixtureRetired')
local faultAfter=failing:ReadSyntheticAuditForTestOnly();eq(faultAfter.BackendWrites,faultBefore.BackendWrites);ck(same(faultAfter.Profile,faultBefore.Profile))
-- Missing synthetic commissioning acknowledgement is likewise nonretryable, never a grant.
local faultyCommissionService
faultDeps.Service={new=function(options)
 faultyCommissionService=A.new(options)
 faultyCommissionService.CommissionConstruction=function() error('offline injected commission callback failure') end
 return faultyCommissionService
end}
local cf=M.new(faultDeps,{IsolatedSyntheticTestConfirmed=true,NativeActivationAllowed=false})
local cs=cf:Snapshot()
for i=1,26 do local r=cf:Apply({Action='BuyNextPiece',ExpectedGeneration=cs.Generation,ExpectedRevision=cs.Revision});ck(r.Success);cs=r.Snapshot end
local cr=cf:Apply({Action='BuyNextPiece',ExpectedGeneration=cs.Generation,ExpectedRevision=cs.Revision});eq(cr.Success,false);eq(cr.Reason,'FixtureCommissionUncertain');eq(cr.Snapshot,nil);ck(not pcall(cf.Snapshot,cf))
local ca=cf:ReadSyntheticAuditForTestOnly();eq(count(domain:Decode(ca.Profile.Aquarium.Construction.PurchasedBits)),27);eq(ca.Profile.Coins,60);eq(count(ca.Profile.Aquarium.Tanks),0);ck(not ca.ActualPrivateCommissionFixture and not ca.ActualPublicCommissionFixture);eq(cf:Apply({Action='ExhibitStarter',ExpectedGeneration=cs.Generation,ExpectedRevision=cs.Revision}).Reason,'SyntheticFixtureRetired')
local report={SourceOnly=true,SyntheticFixtureOnly=true,NativeStudioVerified=false,NativeGameplayActivated=false,RealDataStoreAccessed=false,Assertions=n,BaseCommit='624a4658ffe58361b7c6818e4da894fd0df943be',CatalogEditionSHA256=D.SourceSHA256,ActualMissingReadinessDenial=start.ActualMissingReadinessAdmissionRefusal,InitialPlot='Plot02',PrivatePieces=27,PublicAdditionalPieces=47,TotalPaidBits=74,AllOriginalDomainKeys=884,PrivatePaid=privateBudget,PublicAdditionalPaid=publicBudget,SeedSamples=2,FinalStoredFish=0,FinalExhibitedFish=1,SampleSpecies='PEBBLEFIN',MassGrams=1500,ActualSaleCoins=48,CollectedAfter60SyntheticSeconds=6,InitialCoins=150,FinalCoins=snap.Coins,FinalVisitorsPerMin=snap.VisitorsPerMin,FinalVisibleVisitorTarget=snap.VisibleVisitorTarget,InitialGeneration=1,RejoinGeneration=snap.Generation,ActualMemoryBackendWrites=a.BackendWrites,ReplayedTransforms=a.TransformCalls,ExactPaidOrder=changes,ActualCanonicalReceiptsPreservedAcrossReload=true,OldOtherRightsOrEconomyChanged=false,ActualPhysicalPublicCommissionRequired=true}
print('MVP actual isolated aquarium authority test PASS: '..n..' assertions; '..a.BackendWrites..' memory-only writes; '..snap.Coins..' coins after true rejoin; native false')
