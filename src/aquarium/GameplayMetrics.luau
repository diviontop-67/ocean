--!nonstrict
-- Local-only V1.2 analytics, modeled on the existing numeric AnalyticsSchema.
-- Default is RAM only: no engine analytics lookup, HTTP, names, locations,
-- chat, device information or arbitrary client event names. Optional numeric
-- sink sees only allowlisted aggregate events. The separately constructed,
-- explicit opt-in platform onboarding adapter is not wired in production.
-- First-loop evidence is tied to real durable receipts during first admission,
-- not profile-inferred milestones or a local pretend D1/D7/D30 percentage.
local M={};M.__index=M
local definitions={
 Joined=1,FirstVisit=1,Day1Return=1,ExpeditionStarted=1,ExpeditionReturned=1,ExpeditionRecall=1,ExpeditionLeft=1,ExpeditionCrash=1,ExpeditionCaptures=50,CrashRecovered=1,CrashAbandoned=1,CrashRecoveryCoins=1000000000000,CrashCargoFish=1000,AccreditationPurchased=1,
 CaptureAttempt=1,CaptureMiss=1,SpecimenSecured=1,FishSecured=7,FirstCatchSeconds=3600,MiremawAttempt=1,MiremawMiss=1,MiremawSecured=1,MiremawReturned=1,MiremawReturnCoins=10000,
 SpecimenSold=1,SpecimenExhibited=1,SpecimenStored=1,SaleCoins=10000,VisitorCoinsCollected=1000000000000,RoomPurchased=1,TankPurchased=1,FramePurchased=1,UpgradePurchased=1,GearPurchased=1,QuestClaimed=1,DailyClaimed=1,PreferenceChanged=1,
 EventParticipated=1,EventEscaped=1,EventSurvived=1,SurveyCompleted=1,ShieldUsed=100,HullLost=100,TutorialReached=9,TutorialCompleted=1,TutorialSkipped=1,TutorialLeftAtStep=8,
 AdmissionWithAccrual=1,AdmissionAccruedCoins=1000000000000,ReturningAdmissionWithAccrual=1,
 NonemptyUnload=1,UnloadedSpecimens=1000,UnloadedFish=1000,SpeciesDiscovered=1,
 DailyQuestClaimed=1,WeeklyQuestClaimed=1,MonthlyQuestClaimed=1,AchievementQuestClaimed=1,ArchivedQuestClaimed=1,ArchivedQuestRewardsClaimed=10000,
 FirstLoopAdmitted=1,FirstLoopDeparted=1,FirstLoopSecured=1,FirstLoopBanked=1,FirstLoopCompleted=1,
 FirstLoopExhibited=1,FirstLoopSold=1,FirstLoopSonar=1,FirstLoopSeconds=86400,
 FirstSessionEnded=1,FirstSessionSeconds=86400,FirstSessionExitStep=5,
}
local function finite(n)return type(n)=='number'and n==n and math.abs(n)<=1e12 end
local function id(v)return type(v)=='string'and #v>0 and #v<=128 and string.match(v,'^[%w_%.:/%-]+$')~=nil end
local function uidValid(uid)return finite(uid)and uid>0 and uid%1==0 end
local function copy(t)local out={};for k,v in pairs(t)do out[k]=if type(v)=='table'then copy(v)else v end;return out end
local stages={
 {Metric='FirstLoopAdmitted',Name='Admitted'},
 {Metric='FirstLoopDeparted',Name='Departed'},
 {Metric='FirstLoopSecured',Name='Secured specimen'},
 {Metric='FirstLoopBanked',Name='Banked specimen'},
 {Metric='FirstLoopCompleted',Name='Exhibited or sold specimen'},
}
local MAX_FLOW_SPECIMENS=32
local MAX_LAUNCHED_GENERATIONS=16
local function whole(n,low,high)return finite(n)and n%1==0 and n>=low and n<=high end
local function expeditionGeneration(value,uid)
 if not id(value)then return nil end
 local world,owner,gen,trip=string.match(value,'^([%w_%-]+):(%d+):(%d+):trip:(%d+)$')
 if world and tonumber(owner)==uid and whole(tonumber(gen),1,1e12)and whole(tonumber(trip),1,1e12)then return tonumber(gen)end
 return nil
end
local function duration(now,started)
 return if finite(now)and finite(started)then math.clamp(now-started,0,86400)else 0
end
-- Optional native Roblox adapter: nothing is fetched from game/services here.
-- Default construction returns nil; caller must explicitly enable and provide
-- the actual server service plus a real currently connected player resolver.
-- No receipt IDs, names, custom fields or additional identifiers are sent.
-- Creator Hub's onboarding funnel has ordinal steps and backfills skipped
-- steps, so the metric object suppresses all later adapter sends after a
-- failed step. Authoritative local counters continue regardless.
function M.PlatformOnboarding(opts)
 if type(opts)~='table' or opts.Enabled~=true or type(opts.ResolvePlayer)~='function' or opts.AnalyticsService==nil then return nil end
 return function(uid,step)
  if not uidValid(uid) or not stages[step]then return false end
  local ok,result=pcall(function()
   local player=opts.ResolvePlayer(uid)
   if not player or player.UserId~=uid or not player:IsA('Player')then return false end
   opts.AnalyticsService:LogOnboardingFunnelStepEvent(player,step,stages[step].Name)
   return true
  end)
  return ok and result==true
 end
end
function M.new(o)
 assert(o and type(o.Now)=='function','Server clock required')
 return setmetatable({Now=o.Now,Sink=o.Sink,Owners={},Seen={},SeenOrder={},SeenCursor=1,SeenCount=0,Aggregate={},TutorialReach={},TutorialExit={},FirstSessionExits={},FunnelAdapter=if type(o.FunnelAdapter)=='function'then o.FunnelAdapter else nil,Live=true},M)
end
function M:_record(name,value)
 local cap=definitions[name];if not self.Live or not cap or not finite(value)or value<0 or value>cap then return false end
 local row=self.Aggregate[name];if not row then row={Count=0,Sum=0,Max=0};self.Aggregate[name]=row end
 row.Count+=1;row.Sum+=value;row.Max=math.max(row.Max,value)
 if self.Sink then pcall(self.Sink,name,value)end
 return true
end
function M:_once(key)
 if self.Seen[key]then return false end
 -- Aggregate analytics is observational, not the durable receipt authority.
 -- Keep a fixed-size rolling window of most recent unique events. New
 -- unique observations continue after saturation; recent retries dedupe.
 local at=self.SeenCursor
 local evict=self.SeenOrder[at]
 if evict then self.Seen[evict]=nil else self.SeenCount+=1 end
 self.SeenOrder[at]=key;self.SeenCursor=if at==50000 then 1 else at+1
 self.Seen[key]=true;return true
end
-- Strict sequential evidence only. A new user's first real admission is a
-- single measurement session, regardless of reconnect, retries or frame swaps.
function M:_flowAdvance(uid,row,step)
 local flow=row.FirstFlow
 if not flow or step~=flow.Step+1 or not stages[step] then return false end
 flow.Step=step;self:_record(stages[step].Metric,1)
 if self.FunnelAdapter and not flow.AdapterFailed then
  local ok,sent=pcall(self.FunnelAdapter,uid,step)
  if not ok or sent~=true then flow.AdapterFailed=true end
 end
 if step==#stages then
  self:_record('FirstLoopSeconds',duration(self.Now(),row.JoinedAt))
  table.clear(flow.Caught);table.clear(flow.Banked);table.clear(flow.Launched)
 end
 return true
end
function M:_flowCaptured(uid,row,receipt)
 local flow=row.FirstFlow;if not flow or flow.Step<2 or flow.Step>=5 or receipt.Location~='Pod'then return end
 local gen=expeditionGeneration(receipt.ExpeditionId,uid)
 if not gen or not flow.Launched[gen] then return end
 if not flow.Caught[receipt.SpecimenId]and flow.CaughtCount<MAX_FLOW_SPECIMENS then
  flow.Caught[receipt.SpecimenId]=receipt.ExpeditionId;flow.CaughtCount+=1
  if flow.Step==2 then self:_flowAdvance(uid,row,3)end
 end
end
local function validUnload(receipt)
 if type(receipt.UnloadedIds)~='table'or not whole(receipt.Count,1,1000)or #receipt.UnloadedIds~=receipt.Count or not whole(receipt.FishCount,receipt.Count,1000)or receipt.Empty==true then return false end
 local seen={}
 for _,specimen in ipairs(receipt.UnloadedIds)do
  if not id(specimen)or seen[specimen]then return false end;seen[specimen]=true
 end
 return true
end
function M:_flowUnload(uid,row,receipt)
 local flow=row.FirstFlow;if not flow or flow.Step<3 or flow.Step>=5 or not expeditionGeneration(receipt.ExpeditionId,uid)then return end
 local matched=false
 for _,specimen in ipairs(receipt.UnloadedIds)do
  if flow.Caught[specimen]==receipt.ExpeditionId then flow.Banked[specimen]=true;matched=true end
 end
 if matched and flow.Step==3 then self:_flowAdvance(uid,row,4)end
end
function M:_flowChoice(uid,row,receipt,owner)
 local flow=row.FirstFlow
 if not flow or flow.Step~=4 or not id(receipt.SpecimenId)or not flow.Banked[receipt.SpecimenId] or type(owner)~='table'or owner.OwnerUserId~=uid or type(owner.Specimens)~='table'then return end
 local specimen=owner.Specimens[receipt.SpecimenId]
 local exhibited=receipt.Action=='Exhibit'and type(specimen)=='table'and specimen.Location=='Exhibited'and specimen.SpeciesId==receipt.SpeciesId
 local sold=receipt.Action=='Sell'and specimen==nil and whole(receipt.CoinsAwarded,1,1e12)and id(receipt.SpeciesId)
 if not exhibited and not sold then return end
 self:_record(if exhibited then 'FirstLoopExhibited'else 'FirstLoopSold',1)
 self:_flowAdvance(uid,row,5)
end
function M:_tutorial(row,owner)
 local t=owner and owner.Tutorial;if type(t)~='table'or not finite(t.Step)or t.Step<1 or t.Step>8 or t.Step%1~=0 then return end
 if t.Skipped and not row.Skipped then row.Skipped=true;self:_record('TutorialSkipped',1)end
 if t.Completed and not row.Completed then row.Completed=true;self:_record('TutorialCompleted',1)end
 local reached=if t.Completed then 9 else t.Step
 if not row.Skipped and reached>(row.Step or 0)then row.Step=reached;self.TutorialReach[reached]=(self.TutorialReach[reached]or 0)+1;self:_record('TutorialReached',reached)end
end
function M:Admit(uid,owner,admission)
 if not self.Live or not uidValid(uid)or type(owner)~='table'or owner.OwnerUserId~=uid or type(admission)~='table'or self.Owners[uid]then return false end
 local row={JoinedAt=self.Now(),FirstCatchPending=next(owner.FishIndex or {})==nil,Expedition=false,Captures=0};self.Owners[uid]=row
 self:_record('Joined',1)
 if admission.FirstVisit==true and self:_once('first-admission:'..uid)then
  self:_record('FirstVisit',1)
  row.FirstFlow={Step=0,Caught={},CaughtCount=0,Banked={},Launched={},LaunchCount=0};self:_flowAdvance(uid,row,1)
 end
 if admission.Day1Return==true and self:_once('day1-admission:'..uid)then self:_record('Day1Return',1)end
 -- Acquire's idempotent accrual is not a wallet collection or a newly awarded
 -- coin. Count only the reported positive, bounded durable admission amount.
 local gen=admission.Generation
 if id(admission.PlotId)and whole(gen,1,1e12)and whole(admission.OfflineEarned,1,1e12)and self:_once('accrual-admission:'..uid..':'..admission.PlotId..':'..gen)then
  self:_record('AdmissionWithAccrual',1);self:_record('AdmissionAccruedCoins',admission.OfflineEarned)
  if admission.FirstVisit~=true then self:_record('ReturningAdmissionWithAccrual',1)end
 end
 self:_tutorial(row,owner);return true
end
function M:Phase(uid,generation,phase)
 local row=self.Owners[uid];if not row or not finite(generation)then return false end
 if row.Generation~=generation then row.Generation=generation;row.Expedition=false;row.Recall=false;row.Crashed=false;row.Captures=0 end
 if phase=='Flight'or phase=='Capture'then
  local flow=row.FirstFlow
  if phase=='Flight'and flow and flow.Step<5 and whole(generation,1,1e12)then
   if not flow.Launched[generation]and flow.LaunchCount<MAX_LAUNCHED_GENERATIONS then flow.Launched[generation]=true;flow.LaunchCount+=1 end
   if flow.Step==1 then self:_flowAdvance(uid,row,2)end
  end
  if not row.Expedition then row.Expedition=true;row.Recall=false;row.Crashed=false;row.Captures=0;self:_record('ExpeditionStarted',1)end
 elseif phase=='Crash'or phase=='Sinking'then if row.Expedition then row.Crashed=true end
 elseif phase=='Recall'then if row.Expedition then row.Recall=true end
 elseif phase=='Docked'and row.Expedition then
  self:_record(if row.Crashed then 'ExpeditionCrash' elseif row.Recall then 'ExpeditionRecall'else 'ExpeditionReturned',1);self:_record('ExpeditionCaptures',math.min(50,row.Captures));row.Expedition=false;row.Captures=0
 end
 return true
end
function M:CaptureOutcome(uid,outcome)
 if not self.Owners[uid]or type(outcome)~='table'or not id(outcome.AttemptId)then return false end
 local metric=({Attempt='CaptureAttempt',Miss=if outcome.IsBoss then 'MiremawMiss'else 'CaptureMiss',MiremawAttempt='MiremawAttempt'})[outcome.Outcome]
 local key=if outcome.Outcome=='MiremawAttempt'and id(outcome.BossEncounterId)then outcome.BossEncounterId else outcome.AttemptId
 if not metric or not self:_once('attempt:'..uid..':'..key..':'..metric)then return false end
 return self:_record(metric,1)
end
function M:Secured(uid,receipt,owner)
 local row=self.Owners[uid];if not row or type(receipt)~='table'or not id(receipt.ReceiptId)or not id(receipt.SpecimenId)or not finite(receipt.Count)or receipt.Count%1~=0 or receipt.Count<1 or receipt.Count>7 then return false end
 if not self:_once('capture:'..uid..':'..receipt.ReceiptId)then return false end
 self:_record('SpecimenSecured',1);self:_record('FishSecured',receipt.Count)
 if row.Expedition then row.Captures+=receipt.Count end
 if row.FirstCatchPending then row.FirstCatchPending=false;self:_record('FirstCatchSeconds',math.clamp(self.Now()-row.JoinedAt,0,3600))end
 if receipt.SpeciesId=='MIREMAW'then self:_record('MiremawSecured',1)end
 if receipt.FirstDiscovery==true then self:_record('SpeciesDiscovered',1)end
 self:_flowCaptured(uid,row,receipt)
 self:_tutorial(row,owner);return true
end
function M:Unloaded(uid,receipt,owner)
 local row=self.Owners[uid];if not row or type(receipt)~='table'or not id(receipt.ReceiptId)or not self:_once('unload:'..uid..':'..receipt.ReceiptId)then return false end
 if receipt.BossReward==true then self:_record('MiremawReturned',1);self:_record('MiremawReturnCoins',receipt.CoinsAwarded or 0)end
 if validUnload(receipt)then self:_record('NonemptyUnload',1);self:_record('UnloadedSpecimens',receipt.Count);self:_record('UnloadedFish',receipt.FishCount);self:_flowUnload(uid,row,receipt)end
 self:_tutorial(row,owner);return true
end
local actions={Sell='SpecimenSold',Exhibit='SpecimenExhibited',Store='SpecimenStored',BuyRoom='RoomPurchased',BuyTank='TankPurchased',BuyFrame='FramePurchased',BuyModule='UpgradePurchased',LevelFrame='UpgradePurchased',PromoteFrame='UpgradePurchased',BuyWeapon='GearPurchased',UpgradeWeapon='UpgradePurchased',ClaimQuest='QuestClaimed',ClaimDailyReward='DailyClaimed',UpdatePreferences='PreferenceChanged',RemapControl='PreferenceChanged',ResetControls='PreferenceChanged',BuyAccreditation='AccreditationPurchased'}
function M:OwnerCommitted(uid,receipt,owner)
 local row=self.Owners[uid];if not row or type(receipt)~='table'or not finite(receipt.Sequence)or receipt.Sequence%1~=0 or receipt.Sequence<1 then return false end
 if not self:_once('owner:'..uid..':'..receipt.Sequence)then return false end
 local name=actions[receipt.Action]
 -- Same-tank Exhibit is an acknowledged no-op; the canonical success
 -- receipt intentionally has neither specimen nor species. It must not
 -- count as another exhibit or funnel success.
 if name and (receipt.Action~='Exhibit'or(id(receipt.SpecimenId)and id(receipt.SpeciesId)))then self:_record(name,1)end
 if receipt.Action=='ClaimQuest'and id(receipt.QuestId)then
  local metric=({Daily='DailyQuestClaimed',Weekly='WeeklyQuestClaimed',Monthly='MonthlyQuestClaimed',Achievements='AchievementQuestClaimed',Archived='ArchivedQuestClaimed'})[receipt.QuestKind]
  if metric then self:_record(metric,1)end
  if receipt.QuestKind=='Archived'and (receipt.ArchiveSourceKind=='Daily'or receipt.ArchiveSourceKind=='Weekly'or receipt.ArchiveSourceKind=='Monthly')and whole(receipt.ClaimCount,1,10000)then self:_record('ArchivedQuestRewardsClaimed',receipt.ClaimCount)end
 end
 if receipt.Action=='Sell'then self:_record('SaleCoins',receipt.CoinsAwarded or 0)elseif receipt.Action=='CollectIncome'then self:_record('VisitorCoinsCollected',receipt.CoinsAwarded or 0)elseif receipt.Action=='ResolveCrash'then
  if receipt.Choice=='Recover'then self:_record('CrashRecovered',1);self:_record('CrashRecoveryCoins',receipt.CoinsSpent or 0);if receipt.BossReward then self:_record('MiremawReturned',1);self:_record('MiremawReturnCoins',receipt.CoinsAwarded or 0)end elseif receipt.Choice=='Leave'then self:_record('CrashAbandoned',1)end;self:_record('CrashCargoFish',receipt.Count or 0)
 end
 self:_flowChoice(uid,row,receipt,owner)
 self:_tutorial(row,owner);return true
end
function M:Milestone(uid,result,owner)
 local row=self.Owners[uid];if not row or type(result)~='table'or not id(result.ReceiptId)or not self:_once('milestone:'..uid..':'..result.ReceiptId)then return false end
 if result.Kind=='Survey'then self:_record('SurveyCompleted',1)end
 if result.Kind=='Sonar'and row.FirstFlow and not row.FirstFlow.Sonar then row.FirstFlow.Sonar=true;self:_record('FirstLoopSonar',1)end
 self:_tutorial(row,owner);return true
end
function M:EventOutcome(uid,proof)
 if not self.Owners[uid]or type(proof)~='table'or proof.OwnerUserId~=uid or not id(proof.EventId)or (proof.Kind~='Stormfront'and proof.Kind~='Whirlpool'and proof.Kind~='SiltBloom')or (proof.Result~='Escaped'and proof.Result~='Survived')then return false end
 if not self:_once('event:'..uid..':'..proof.EventId)then return false end
 self:_record('EventParticipated',1);self:_record(if proof.Result=='Escaped'then 'EventEscaped'else 'EventSurvived',1);return true
end
function M:Damage(uid,shield,hull)
 if not self.Owners[uid]or not finite(shield)or not finite(hull)or shield<0 or hull<0 or shield+hull>100 then return false end
 if shield>0 then self:_record('ShieldUsed',shield)end;if hull>0 then self:_record('HullLost',hull)end;return true
end
function M:Profile(uid,owner)local row=self.Owners[uid];if row then self:_tutorial(row,owner)end end
function M:Remove(uid,owner)
 local row=self.Owners[uid];if not row then return false end
 self:_tutorial(row,owner)
 if row.Expedition then self:_record('ExpeditionLeft',1)end
 if row.FirstFlow then
  local step=row.FirstFlow.Step;self:_record('FirstSessionEnded',1);self:_record('FirstSessionSeconds',duration(self.Now(),row.JoinedAt));self:_record('FirstSessionExitStep',step);self.FirstSessionExits[step]=(self.FirstSessionExits[step]or 0)+1
 end
 if not row.Completed and not row.Skipped and row.Step and row.Step<=8 then self.TutorialExit[row.Step]=(self.TutorialExit[row.Step]or 0)+1;self:_record('TutorialLeftAtStep',row.Step)end
 self.Owners[uid]=nil;return true
end
function M:Snapshot()
 local reached={}
 for i,stage in ipairs(stages)do local metric=self.Aggregate[stage.Metric];reached[i]=metric and metric.Count or 0 end
 return {Metrics=copy(self.Aggregate),TutorialReach=copy(self.TutorialReach),TutorialExit=copy(self.TutorialExit),
  FirstLoop={Reached=reached,ExitedAt=copy(self.FirstSessionExits)}}
end
function M:Destroy()self.Live=false;table.clear(self.Owners);table.clear(self.Seen);table.clear(self.SeenOrder);self.SeenCursor=1;self.SeenCount=0;self.FunnelAdapter=nil;self.Sink=nil end
return M
