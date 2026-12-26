--!nonstrict
local P=require('../src/aquarium/AquariumProfile')
local Store=require('../src/aquarium/ProfileStore')
local A=require('../src/aquarium/AquariumService')
local Legacy=require('../src/aquarium/LegacyMigration')
local C=require('../src/aquarium/AquariumCatalog')
local checks=0
local function check(v,msg) checks+=1;assert(v,msg or 'check '..checks) end
local function eq(a,b,msg)check(a==b,(msg or '')..' expected '..tostring(b)..' got '..tostring(a)) end
local now=1700100000;local serial=0
local backend={Data={},Writes=0,PauseReadUid=nil,FailAfter=false,FailBefore=false}
function backend:GetAsync(k)
 if k==self.PauseReadUid then self.PauseReadUid=nil;coroutine.yield('loading') end
 return P.Copy(self.Data[k])
end
function backend:UpdateAsync(k,fn)
 if self.FailBefore then self.FailBefore=false;error('before write') end
 local v=fn(P.Copy(self.Data[k]));if not v then return nil end
 self.Data[k]=P.Copy(v);self.Writes+=1
 if self.FailAfter then self.FailAfter=false;error('lost acknowledgement') end
 return P.Copy(v)
end
local function setup(cap,job)
 local s=Store.new({StoreName=Store.StoreName,Backend=backend,Clock=function()return now end,Token=function()serial+=1;return 'token-'..serial end,JobId=job,LegacyReader=function()return true,{Version=1,Status='Complete',LegacyProfileFound=false,LegacyFishingFound=false}end})
 local a=A.new({Store=s,Clock=function()return now end,Capacity=cap,AuthorizeOwner=function()return true end,IsDocked=function()return true end,CanCapture=function()return true end})
 return a,s
end
-- Race: user departs while DataStore read yields, spare slot reassigned; stale
-- completion must never activate the departed player's aquarium or ownership.
local service,store=setup(1,'A')
backend.PauseReadUid='User_301'
local pending=coroutine.create(function()return service:Admit(301)end)
local yielded,why=coroutine.resume(pending);check(yielded);eq(why,'loading');eq(service:GetAdmission(301),nil)
local cancel,cr=service:CancelAdmission(301);check(not cancel);eq(cr,'ProfileBusy')
local ready,new=service:Admit(302);check(ready);eq(new.PlotId,'Plot01');eq(service:GetPublicPlot('Plot01').OwnerUserId,302)
local resumed,success,reason=coroutine.resume(pending);check(resumed);check(not success);eq(reason,'StaleAdmission');eq(service:GetAdmission(301),nil);eq(service:GetAdmission(302).Generation,new.Generation);eq(service:GetPublicPlot('Plot01').OwnerUserId,302)
check(service:RetryRelease(301));eq(backend.Data.User_301.SessionLock,nil)
-- Public DTO copy never mutates owner, even if a visitor edits its local copy.
local view=service:GetPublicPlot('Plot01');view.Rooms.ReefWing=true;view.Tanks.TankStarterA.WaterType='Saltwater';view.Name='visitor overwrite'
local pristine=service:GetPublicPlot('Plot01');eq(pristine.Rooms.ReefWing,nil);eq(pristine.Tanks.TankStarterA.WaterType,'Freshwater');eq(pristine.Name,'Stormglass Aquarium')
check(service:Release(302,new.Generation));local ok,ad=service:Admit(301);check(ok);check(ad.Generation~=new.Generation)
-- Lost acknowledgement after actual durable capture, other owner can't take
-- target; same owner reconnect resolves prior pod exactly once.
local second,ss=setup(2,'B');local joined,v=second:Admit(401);check(joined);local uid=401;local oldGen=v.Generation
local joined2,another=second:Admit(402);check(joined2)
backend.FailAfter=true;local saved,sr=second:SecureSpecimen(uid,oldGen,'capture/world/ambiguous','DARTFIN','Standard','GUPPY-01');check(not saved);eq(sr,'SavePending')
eq(second:GetOwnerState(uid).PodCount,0);local stolen,st=second:SecureSpecimen(402,another.Generation,'capture/world/ambiguous','DARTFIN','Standard','GUPPY-01');check(not stolen);eq(st,'TargetClaimed')
check(second:Release(uid,oldGen));local again,ad2=second:Admit(uid);check(again);check(ad2.Generation~=oldGen);eq(second:GetOwnerState(uid).PodCount,1)
local receipt=second:GetCaptureReceipt(uid,'capture/world/ambiguous');check(receipt~=nil)
local dup,dr=second:SecureSpecimen(uid,ad2.Generation,'capture/world/ambiguous','DARTFIN','Standard','GUPPY-01');check(dup);eq(dr.SpecimenId,receipt.SpecimenId);eq(second:GetOwnerState(uid).FishIndex.DARTFIN.Count,1)
local old,stale=second:Unload(uid,oldGen,'unload/stale');check(not old);eq(stale,'StalePlot');check(second:Unload(uid,ad2.Generation,'unload/real'));eq(second:GetOwnerState(uid).PodCount,0)
-- Before-commit ambiguity, checkpoint decides no receipt actually exists,
-- no optimistic mutation; exact immutable authorized original remains retryable.
backend.FailBefore=true;local fail,fr=second:SecureSpecimen(uid,ad2.Generation,'capture/world/nocommit','PEBBLEFIN','Standard','GUPPY-01');check(not fail);eq(fr,'SavePending');check(second:Checkpoint(uid));eq(second:GetCaptureReceipt(uid,'capture/world/nocommit'),nil)
local retry,rr=second:SecureSpecimen(uid,ad2.Generation,'capture/world/nocommit','PEBBLEFIN','Standard','GUPPY-01');check(retry);eq(second:GetOwnerState(uid).PodCount,1);check(rr.SpecimenId~=receipt.SpecimenId)
-- Empty return must succeed and never strand DockBusy or award progress.
check(second:Unload(uid,ad2.Generation,'unload/retry-captured'))
local beforeEmpty=second:GetOwnerState(uid);local empty,emptyReceipt=second:Unload(uid,ad2.Generation,'unload/empty-dock');check(empty);eq(emptyReceipt.Count,0);eq(emptyReceipt.CoinsAwarded,0);check(emptyReceipt.Empty);eq(second:GetOwnerState(uid).Coins,beforeEmpty.Coins)
local emptyAgain,er=second:Unload(uid,ad2.Generation,'unload/empty-dock');check(emptyAgain);eq(er.Revision,emptyReceipt.Revision);eq(second:GetOwnerState(uid).Coins,beforeEmpty.Coins)
-- After-commit ambiguity can resolve by authoritative checkpoint without
-- re-executing purchase. Read-only state now reflects exactly durable purchase.
local prior=second:GetOwnerState(uid);local seq=prior.NextSequence
local command={Generation=ad2.Generation,Sequence=seq,RequestId='buy-treat',Action='BuyTreat',Payload={}}
backend.FailAfter=true;local response=second:ApplyOwner(uid,command);check(not response.Ok);eq(response.Reason,'SavePending');eq(second:GetOwnerState(uid).Coins,prior.Coins)
check(second:Checkpoint(uid));eq(second:GetOwnerState(uid).Coins,prior.Coins-C.Treat.Price);eq(second:GetOwnerState(uid).Aquarium.Treats,1)
local confirmation=second:ApplyOwner(uid,command);check(confirmation.Ok);check(confirmation.Replayed);eq(confirmation.State.Coins,prior.Coins-C.Treat.Price)
-- Exception rolls back whole clone; no debit or grant.
local before=ss:Get(uid);local x,er=ss:Transact(uid,'test-exception','exact',function(p) p.Coins=0;error('injected callback failure') end);check(not x);eq(er,'MutationFailed');eq(ss:Get(uid).Coins,before.Coins)
-- Expired lease can be acquired by another server, stale instance may not
-- write or release the new server's token/owned profile.
now+=121;local third,ts=setup(2,'C');local taken,ta=third:Admit(uid);check(taken);local newToken=backend.Data.User_401.SessionLock.Token
check(second:GetOwnerState(uid)==nil)
local staleWrite=second:ApplyOwner(uid,{Generation=ad2.Generation,Sequence=seq+1,RequestId='late',Action='CollectIncome',Payload={}});check(not staleWrite.Ok)
check(second:Release(uid,ad2.Generation));eq(backend.Data.User_401.SessionLock.Token,newToken);check(third:GetOwnerState(uid)~=nil)
-- Future/corrupt schema never replaced by fresh account.
backend.Data.User_900={Data={SchemaVersion=999,OwnerUserId=900,Coins=9000}}
local invalid,iv=third:Admit(900);check(not invalid);eq(iv,'SchemaOrOwnerMismatch');eq(backend.Data.User_900.Data.Coins,9000)
-- DataStore envelopes from legacy must not be written or treated as absence
-- when unreadable/malformed.
local oldP={GetAsync=function()return {Unexpected='not a legacy envelope'}end};local oldF={GetAsync=function()return nil end}
local read=Legacy.new(oldP,oldF,function()return now end);local migration,err=read(1);check(not migration);eq(err,'LegacyMalformedProfile')
print('Aquarium lifecycle resilience: '..checks..' assertions passed')
