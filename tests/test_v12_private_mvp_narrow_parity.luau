--!nonstrict
-- Actual canonical benign pure rule/source parity, no native runtime/play.
local C=require('../src/aquarium/AquariumCatalog')
local P=require('../src/aquarium/AquariumProfile')
local R=require('../src/aquarium/AquariumRules')
local D=require('../src/aquarium/AquariumConstructionDomain')
local S=require('../src/aquarium/ProfileStore')
local A=require('../src/aquarium/AquariumService')
local Slots=require('../src/aquarium/PlotRegistry')
local M=require('./fixtures/owner_private_mvp/OwnerMVPStarterLoopSyntheticFixture')
local N=require('./fixtures/owner_private_mvp/OwnerMVPNarrowSyntheticAuthority')
local serde=require('@lune/serde');local base={Catalog=C,Profile=P,Rules=R,ConstructionDomain=D,ProfileStore=S,Service=A,PlotRegistry=Slots,MeasureSize=function(v)return #serde.encode('json',v)end}
local narrow=table.clone(base);narrow.Service=N.ForPrivateSyntheticFixtureOnly(base)
local n=0;local function ck(v,msg)n+=1;assert(v,msg or 'check '..n)end
local function eq(a,b,msg)ck(a==b,(msg or '')..' got '..tostring(a)..' expected '..tostring(b))end
local function same(a,b)if type(a)~=type(b)then return false end;if type(a)~='table'then return a==b end;for k,v in pairs(a)do if not same(v,b[k])then return false end end;for k in pairs(b)do if a[k]==nil then return false end end;return true end
local opts={IsolatedSyntheticTestConfirmed=true,NativeActivationAllowed=false}
ck(not pcall(narrow.Service.new,{}))
local full=M.new(base,opts);local limited=M.new(narrow,opts)
local rows={};local visualAt=nil
local function paired()
 local x,y=full:Snapshot(),limited:Snapshot();ck(same(x,y),'Snapshot differs '..x.Stage)
 local a,b=full:ReadSyntheticAuditForTestOnly(),limited:ReadSyntheticAuditForTestOnly()
 ck(same(a.Profile,b.Profile),'Exact profile differs '..x.Stage);ck(same(a.ActualStoredEnvelope,b.ActualStoredEnvelope),'Exact store envelope differs '..x.Stage);eq(a.BackendWrites,b.BackendWrites);eq(a.TransformCalls,b.TransformCalls)
 eq(full:HasStarterAConditionalFinishForTestOnly(),limited:HasStarterAConditionalFinishForTestOnly())
 if limited:HasStarterAConditionalFinishForTestOnly()and not visualAt then visualAt=x.PublicCoreCount end
 return x
end
local snap=paired()
for i=1,90 do
 if snap.Stage=='AwaitIncome'then full:AdvanceSyntheticClockForTestOnly(60);limited:AdvanceSyntheticClockForTestOnly(60);snap=paired()end
 if snap.Stage=='Complete'then break end
 local request={Action=snap.AllowedActions[1],ExpectedGeneration=snap.Generation,ExpectedRevision=snap.Revision}
 local x,y=full:Apply(request),limited:Apply(request);ck(x.Success and y.Success,tostring(x.Reason)..'/'..tostring(y.Reason));ck(same(x,y),'Exact allowed response difference '..snap.Stage)
 if i==1 or i==27 or i==28 or i==29 or i==76 or i==77 then
  local r,q=full:ReplayLastCanonicalOwnerForTestOnly();local t,w=limited:ReplayLastCanonicalOwnerForTestOnly();ck(r.Ok and r.Replayed and t.Ok and t.Replayed);eq(q,0);eq(w,0);ck(same(r.Result,t.Result))
 end
 snap=paired()
 local old=full:Apply(request);local stale=limited:Apply(request);ck(not old.Success and not stale.Success);ck(same(old,stale),'Stale denial differs')
 rows[#rows+1]={Stage=snap.Stage,Revision=snap.Revision,Generation=snap.Generation,Coins=snap.Coins,PublicCore=snap.PublicCoreCount}
end
eq(#rows,79);eq(snap.Stage,'Complete');eq(snap.Coins,24);eq(snap.Generation,3);ck(visualAt~=nil and visualAt>0 and visualAt<=27)
eq(limited:Snapshot().NativeStudioVerified,false)
local report={SourceOnly=true,NativeStudioVerified=false,NativeGameplayActivated=false,NativeService='StrictPrivateSyntheticOnly',NoFullMixedServiceInNativeTest=true,BaseCommit='624a4658ffe58361b7c6818e4da894fd0df943be',ExactAssertions=n,EquivalentActionCount=#rows,IdenticalEveryProfileAndMemoryEnvelope=true,IdenticalEveryProjectedSnapshot=true,ExactCanonicalReceiptReplayParity=true,ConditionalPaidFinishFirstEligibleCoreCount=visualAt,NoRealProfileOrDataStore=true,FinalCoins=snap.Coins,FinalGeneration=snap.Generation,FinalPaidBits=snap.PublicCoreCount,FinalExhibitedFish=#snap.ExhibitedFish,Rows=rows}
print('narrow test-only facade real canonical full parity PASS '..n..' assertions / '..#rows..' actions, conditional finish at '..visualAt)
