--!nonstrict
-- Actual durable ProfileStore/AquariumService receipts plus isolated negative
-- lifecycle/adapter cases. No Roblox service/network/platform analytics calls.
local P=require('../src/aquarium/AquariumProfile')
local S=require('../src/aquarium/ProfileStore')
local A=require('../src/aquarium/AquariumService')
local M=require('../src/aquarium/GameplayMetrics')
local serde=require('@lune/serde')
local checks=0
local function check(v,msg)checks+=1;assert(v,msg or 'check '..checks)end
local function eq(a,b,msg)check(a==b,(msg or '')..' expected '..tostring(b)..' got '..tostring(a))end
local function counts(metrics,expected)
 local reached=metrics:Snapshot().FirstLoop.Reached
 for i,v in ipairs(expected)do eq(reached[i],v,'first loop stage '..i)end
end
local function count(metrics,key)local row=metrics:Snapshot().Metrics[key];return row and row.Count or 0 end
local function total(metrics,key)local row=metrics:Snapshot().Metrics[key];return row and row.Sum or 0 end
local now=1701000000;local serial=0;local db={Data={}}
function db:GetAsync(k)return P.Copy(self.Data[k])end
function db:UpdateAsync(k,fn)local v=fn(P.Copy(self.Data[k]));if v then self.Data[k]=P.Copy(v)end;return P.Copy(v)end
local function authority(job)
 local store=S.new({Backend=db,StoreName=S.StoreName,Clock=function()return now end,Token=function()serial+=1;return 'ret-token-'..serial end,
  JobId=job,LegacyReader=function()return true,{Version=1,Status='Complete',LegacyProfileFound=false,LegacyFishingFound=false,CompatibleSettings={}}end})
 local aq=A.new({Store=store,Clock=function()return now end,AuthorizeOwner=function()return true end,IsDocked=function()return true end,CanCapture=function()return true end})
 return aq,store
end
local sink={}
local function numericSink(...) local args={...};eq(#args,2,'only counter name + number');eq(type(args[1]),'string');eq(type(args[2]),'number');sink[#sink+1]=args end
local a,store=authority('retention-test-world')
local uid=961
local admitted,ad=a:Admit(uid);check(admitted and ad.FirstVisit and not ad.Day1Return)
local metrics=M.new({Now=function()return now end,Sink=numericSink})
local function owner()return a:GetOwnerState(uid)end
check(metrics:Admit(uid,owner(),ad));check(not metrics:Admit(uid,owner(),ad));counts(metrics,{1,0,0,0,0})
eq(count(metrics,'AdmissionWithAccrual'),0)
check(metrics:Phase(uid,7,'Docked'));counts(metrics,{1,0,0,0,0})
local empty,er=a:Unload(uid,ad.Generation,'ret-empty');check(empty and er.Empty);check(metrics:Unloaded(uid,er,owner()));eq(count(metrics,'NonemptyUnload'),0)
check(metrics:Phase(uid,7,'Flight'));counts(metrics,{1,1,0,0,0})
local exp='retention-world:'..uid..':7:trip:1'
local son,sr=a:AwardMilestone(uid,ad.Generation,'ret-real-sonar','Sonar','PEBBLEFIN');check(son and sr.Kind=='Sonar')
check(metrics:Milestone(uid,sr,owner()));check(not metrics:Milestone(uid,sr,owner()));eq(count(metrics,'FirstLoopSonar'),1)
now+=30
local caught,cr=a:SecureSpecimen(uid,ad.Generation,'ret-real-capture1','PEBBLEFIN','Standard','GUPPY-01',1,'Secure',nil,exp)
check(caught and cr.ExpeditionId==exp and cr.FirstDiscovery);check(metrics:Secured(uid,cr,owner()));check(not metrics:Secured(uid,cr,owner()));counts(metrics,{1,1,1,0,0})
local caught2,cr2=a:SecureSpecimen(uid,ad.Generation,'ret-real-capture2','PEBBLEFIN','Small','GUPPY-01',1,'Secure',nil,exp)
check(caught2 and not cr2.FirstDiscovery);check(metrics:Secured(uid,cr2,owner()));eq(count(metrics,'SpeciesDiscovered'),1)
check(metrics:Phase(uid,7,'Docking'));check(metrics:Phase(uid,7,'Docked'));counts(metrics,{1,1,1,0,0})
now+=22
local bank,br=a:Unload(uid,ad.Generation,'ret-real-unload',exp);check(bank and br.Count==2 and br.FishCount==2)
check(metrics:Unloaded(uid,br,owner()));check(not metrics:Unloaded(uid,br,owner()));counts(metrics,{1,1,1,1,0})
eq(count(metrics,'NonemptyUnload'),1);eq(total(metrics,'UnloadedSpecimens'),2);eq(total(metrics,'UnloadedFish'),2);eq(count(metrics,'ExpeditionReturned'),1)
local rseq=0
local function op(action,payload)
 rseq+=1
 local p=owner();local r=a:ApplyOwner(uid,{Generation=ad.Generation,Sequence=p.NextSequence,RequestId='ret-owner-'..rseq,Action=action,Payload=payload})
 if r.Ok then check(metrics:OwnerCommitted(uid,r.Result,r.State))end
 return r
end
check(op('Store',{SpecimenId=cr.SpecimenId}).Ok);counts(metrics,{1,1,1,1,0})
now+=12
local choice=op('Exhibit',{SpecimenId=cr2.SpecimenId,TankId='TankStarterA'})
check(choice.Ok and choice.State.Specimens[cr2.SpecimenId].Location=='Exhibited')
check(not metrics:OwnerCommitted(uid,choice.Result,choice.State))
counts(metrics,{1,1,1,1,1});eq(count(metrics,'FirstLoopExhibited'),1);eq(count(metrics,'FirstLoopSold'),0);eq(total(metrics,'FirstLoopSeconds'),64)
check(op('Sell',{SpecimenId=cr.SpecimenId}).Ok);counts(metrics,{1,1,1,1,1})
eq(count(metrics,'FirstLoopCompleted'),1);eq(count(metrics,'FirstLoopSold'),0)
local blob=serde.encode('json',metrics:Snapshot())
check(not blob:find(cr.SpecimenId,1,true)and not blob:find(exp,1,true)and not blob:find('ret-real-capture',1,true),'no uid/specimen/receipt strings exported')
eq(metrics:Snapshot().Owners,nil);eq(metrics:Snapshot().Seen,nil)
now+=36;check(metrics:Remove(uid,owner()));check(not metrics:Remove(uid,owner()));eq(total(metrics,'FirstSessionSeconds'),100);eq(metrics:Snapshot().FirstLoop.ExitedAt[5],1)
check(a:Release(uid,ad.Generation))
-- Exact cap-limited durable admission accrual, not a second wallet grant.
now+=3600
local b=authority('retention-test-rejoin');local again,ad2=b:Admit(uid)
check(again and not ad2.FirstVisit and ad2.OfflineEarned>0)
check(metrics:Admit(uid,b:GetOwnerState(uid),ad2));counts(metrics,{1,1,1,1,1})
eq(count(metrics,'ReturningAdmissionWithAccrual'),1);eq(total(metrics,'AdmissionAccruedCoins'),ad2.OfflineEarned);eq(count(metrics,'VisitorCoinsCollected'),0)
check(metrics:Remove(uid,b:GetOwnerState(uid)))
-- Same exact admitted lease/plot generation replay cannot duplicate accrual.
check(metrics:Admit(uid,b:GetOwnerState(uid),ad2));eq(total(metrics,'AdmissionAccruedCoins'),ad2.OfflineEarned);check(metrics:Remove(uid,b:GetOwnerState(uid)))
check(b:Release(uid,ad2.Generation))
-- Independent negative proof chain + existing metrics unaffected.
local negative=M.new({Now=function()return now end})
local u=962;local own={OwnerUserId=u,FishIndex={},Specimens={}}
local function first()return {FirstVisit=true,Generation=1,PlotId='Plot01',OfflineEarned=0}end
check(negative:Admit(u,own,first()));counts(negative,{1,0,0,0,0})
local function receipt(rid,spec,trip,countFish)
 return {ReceiptId=rid,SpecimenId=spec,SpeciesId='PEBBLEFIN',Count=countFish or 1,Location='Pod',ExpeditionId=trip,FirstDiscovery=false}
end
local t='proof-world:'..u..':3:trip:1';local spec='Specimen_'..u..'_1'
check(negative:Phase(u,3,'Capture'));check(negative:Secured(u,receipt('before-flight',spec,t),own));counts(negative,{1,0,0,0,0})
check(negative:Phase(u,3,'Flight'))
check(negative:Secured(u,receipt('wrong-owner','OtherSpec','proof-world:963:3:trip:1'),own))
check(negative:Secured(u,receipt('wrong-generation','OtherSpec','proof-world:'..u..':9:trip:1'),own))
check(negative:Secured(u,receipt('missing-trip','OtherSpec',nil),own));counts(negative,{1,1,0,0,0})
check(negative:Secured(u,receipt('right-trip',spec,t),own));counts(negative,{1,1,1,0,0})
local function unload(rid,trip,ids,n,fish)
 return {ReceiptId=rid,ExpeditionId=trip,UnloadedIds=ids,Count=n or #ids,FishCount=fish or #ids,Empty=#ids==0}
end
check(negative:Unloaded(u,unload('wrong-id',t,{'OtherSpec'}),own))
check(negative:Unloaded(u,unload('wrong-trip','proof-world:'..u..':3:trip:2',{spec}),own))
check(negative:Unloaded(u,unload('empty',t,{}),own))
check(negative:Unloaded(u,unload('duplicate-ids',t,{spec,spec}),own));counts(negative,{1,1,1,0,0})
check(negative:Unloaded(u,unload('right-unload',t,{spec}),own));counts(negative,{1,1,1,1,0})
local function committed(sequence,action,extra)
 local r={Sequence=sequence,Action=action};for k,v in pairs(extra or {})do r[k]=v end
 return negative:OwnerCommitted(u,r,own)
end
check(committed(1,'Exhibit',{}));check(committed(2,'Sell',{SpecimenId='OtherSpec',SpeciesId='PEBBLEFIN',CoinsAwarded=10}))
check(committed(3,'Store',{SpecimenId=spec,SpeciesId='PEBBLEFIN'}))
check(committed(4,'Sell',{SpecimenId=spec,SpeciesId='PEBBLEFIN',CoinsAwarded=0}))
check(committed(5,'Exhibit',{SpecimenId=spec,SpeciesId='PEBBLEFIN'}));counts(negative,{1,1,1,1,0})
check(committed(6,'Sell',{SpecimenId=spec,SpeciesId='PEBBLEFIN',CoinsAwarded=20}));counts(negative,{1,1,1,1,1})
eq(count(negative,'FirstLoopSold'),1);eq(count(negative,'FirstLoopExhibited'),0)
check(committed(7,'ClaimQuest',{QuestId='actual-daily',QuestKind='Daily'}))
check(committed(8,'ClaimQuest',{QuestId='actual-weekly',QuestKind='Weekly'}))
check(committed(9,'ClaimQuest',{QuestId='actual-monthly',QuestKind='Monthly'}))
check(committed(10,'ClaimQuest',{QuestId='actual-achieve',QuestKind='Achievements'}))
check(committed(11,'ClaimQuest',{QuestId='archived:daily',QuestKind='Archived',ArchiveSourceKind='Daily',ClaimCount=4}))
check(committed(12,'ClaimQuest',{QuestId='unknown-kind',QuestKind='Invalid'}))
check(not committed(11,'ClaimQuest',{QuestId='archived:daily',QuestKind='Archived',ArchiveSourceKind='Daily',ClaimCount=4}))
eq(count(negative,'QuestClaimed'),6);eq(count(negative,'DailyQuestClaimed'),1);eq(count(negative,'WeeklyQuestClaimed'),1)
eq(count(negative,'MonthlyQuestClaimed'),1);eq(count(negative,'AchievementQuestClaimed'),1);eq(count(negative,'ArchivedQuestClaimed'),1);eq(total(negative,'ArchivedQuestRewardsClaimed'),4)
check(negative:Remove(u,own))
-- Replayed first admission same server cannot make a second first loop.
check(negative:Admit(u,own,first()));counts(negative,{1,1,1,1,1});check(negative:Remove(u,own))
-- Distinct plot admissions with the same slot generation count separately.
local acc=M.new({Now=function()return now end});local a1={FirstVisit=false,Generation=1,PlotId='Plot01',OfflineEarned=12}
check(acc:Admit(u,own,a1));check(acc:Remove(u,own));local a2=table.clone(a1);a2.PlotId='Plot02';a2.OfflineEarned=23
check(acc:Admit(u,own,a2));check(acc:Remove(u,own));eq(total(acc,'AdmissionAccruedCoins'),35)
-- Platform adapter is inert unless explicitly opted in; fake API records exact
-- ordinal calls, no custom fields or raw receipt identifiers. Failed stage
-- never allows later platform backfill even as local measurement completes.
local calls={};local service={}
function service:LogOnboardingFunnelStepEvent(...)local args={...};eq(#args,3);table.insert(calls,args);if args[2]==2 then error('mock delivery error')end end
local player={UserId=u,IsA=function(_,klass)return klass=='Player'end}
eq(M.PlatformOnboarding({AnalyticsService=service,ResolvePlayer=function()return player end}),nil)
local adapter=M.PlatformOnboarding({Enabled=true,AnalyticsService=service,ResolvePlayer=function()return player end});check(type(adapter)=='function')
check(not adapter(u+1,1));eq(#calls,0)
local opt=M.new({Now=function()return now end,FunnelAdapter=adapter})
check(opt:Admit(u,own,first()));check(opt:Phase(u,3,'Flight'));check(opt:Secured(u,receipt('platform-caught',spec,t),own));check(opt:Unloaded(u,unload('platform-unload',t,{spec}),own))
check(opt:OwnerCommitted(u,{Sequence=1,Action='Sell',SpecimenId=spec,SpeciesId='PEBBLEFIN',CoinsAwarded=8},own))
counts(opt,{1,1,1,1,1});eq(#calls,2);eq(calls[1][1],player);eq(calls[1][2],1);eq(calls[2][2],2);eq(calls[1][3],'Admitted')
check(opt:Remove(u,own))
-- Exit-at-stage reflects genuine observed departure, no platform rates or
-- implicit retention percentage. No post-destroy admission or adapter call.
local exit=M.new({Now=function()return now end});check(exit:Admit(u,own,first()));check(exit:Remove(u,own));counts(exit,{1,0,0,0,0})
eq(exit:Snapshot().FirstLoop.ExitedAt[1],1);eq(exit:Snapshot().Metrics.D7Retention,nil);eq(exit:Snapshot().Metrics.D30Retention,nil)
exit:Destroy();check(not exit:Admit(u,own,first()))
for _,m in ipairs({metrics,negative,acc,opt})do m:Destroy();eq(next(m.Owners),nil);eq(next(m.Seen),nil);eq(m.FunnelAdapter,nil)end
print('V12 true first-loop receipt chain, local progression metrics and opt-in adapter: '..checks..' checks passed')
