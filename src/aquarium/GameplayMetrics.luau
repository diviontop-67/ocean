--!nonstrict
-- Local-only V1.2 analytics, modeled on the existing numeric AnalyticsSchema.
-- No AnalyticsService/HTTP, player names, locations, chat, device identifiers,
-- arbitrary client event names, or off-machine delivery. Optional sink receives
-- allowlisted counter + bounded number only; default aggregate in RAM.
local M={};M.__index=M
local definitions={
 Joined=1,FirstVisit=1,Day1Return=1,ExpeditionStarted=1,ExpeditionReturned=1,ExpeditionRecall=1,ExpeditionLeft=1,ExpeditionCrash=1,ExpeditionCaptures=50,CrashRecovered=1,CrashAbandoned=1,CrashRecoveryCoins=1000000000000,CrashCargoFish=1000,AccreditationPurchased=1,
 CaptureAttempt=1,CaptureMiss=1,SpecimenSecured=1,FishSecured=7,FirstCatchSeconds=3600,MiremawAttempt=1,MiremawMiss=1,MiremawSecured=1,MiremawReturned=1,MiremawReturnCoins=10000,
 SpecimenSold=1,SpecimenExhibited=1,SpecimenStored=1,SaleCoins=10000,VisitorCoinsCollected=1000000000000,RoomPurchased=1,TankPurchased=1,FramePurchased=1,UpgradePurchased=1,GearPurchased=1,QuestClaimed=1,DailyClaimed=1,PreferenceChanged=1,
 EventParticipated=1,EventEscaped=1,EventSurvived=1,SurveyCompleted=1,ShieldUsed=100,HullLost=100,TutorialReached=9,TutorialCompleted=1,TutorialSkipped=1,TutorialLeftAtStep=8,
}
local function finite(n)return type(n)=='number'and n==n and math.abs(n)<=1e12 end
local function id(v)return type(v)=='string'and #v>0 and #v<=128 and string.match(v,'^[%w_%.:/%-]+$')~=nil end
local function uidValid(uid)return finite(uid)and uid>0 and uid%1==0 end
local function copy(t)local out={};for k,v in pairs(t)do out[k]=if type(v)=='table'then copy(v)else v end;return out end
function M.new(o)
 assert(o and type(o.Now)=='function','Server clock required')
 return setmetatable({Now=o.Now,Sink=o.Sink,Owners={},Seen={},SeenCount=0,Aggregate={},TutorialReach={},TutorialExit={},Live=true},M)
end
function M:_record(name,value)
 local cap=definitions[name];if not self.Live or not cap or not finite(value)or value<0 or value>cap then return false end
 local row=self.Aggregate[name];if not row then row={Count=0,Sum=0,Max=0};self.Aggregate[name]=row end
 row.Count+=1;row.Sum+=value;row.Max=math.max(row.Max,value)
 if self.Sink then pcall(self.Sink,name,value)end
 return true
end
function M:_once(key)
 if self.Seen[key]or self.SeenCount>=50000 then return false end
 self.Seen[key]=true;self.SeenCount+=1;return true
end
function M:_tutorial(row,owner)
 local t=owner and owner.Tutorial;if type(t)~='table'or not finite(t.Step)or t.Step<1 or t.Step>8 or t.Step%1~=0 then return end
 if t.Skipped and not row.Skipped then row.Skipped=true;self:_record('TutorialSkipped',1)end
 if t.Completed and not row.Completed then row.Completed=true;self:_record('TutorialCompleted',1)end
 local reached=if t.Completed then 9 else t.Step
 if not row.Skipped and reached>(row.Step or 0)then row.Step=reached;self.TutorialReach[reached]=(self.TutorialReach[reached]or 0)+1;self:_record('TutorialReached',reached)end
end
function M:Admit(uid,owner,admission)
 if not uidValid(uid)or type(owner)~='table'or owner.OwnerUserId~=uid or type(admission)~='table'or self.Owners[uid]then return false end
 local row={JoinedAt=self.Now(),FirstCatchPending=next(owner.FishIndex or {})==nil,Expedition=false,Captures=0};self.Owners[uid]=row
 self:_record('Joined',1);if admission.FirstVisit==true then self:_record('FirstVisit',1)end;if admission.Day1Return==true then self:_record('Day1Return',1)end;self:_tutorial(row,owner);return true
end
function M:Phase(uid,generation,phase)
 local row=self.Owners[uid];if not row or not finite(generation)then return false end
 if row.Generation~=generation then row.Generation=generation;row.Expedition=false;row.Recall=false;row.Crashed=false;row.Captures=0 end
 if phase=='Flight'or phase=='Capture'then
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
 self:_tutorial(row,owner);return true
end
function M:Unloaded(uid,receipt,owner)
 local row=self.Owners[uid];if not row or type(receipt)~='table'or not id(receipt.ReceiptId)or not self:_once('unload:'..uid..':'..receipt.ReceiptId)then return false end
 if receipt.BossReward==true then self:_record('MiremawReturned',1);self:_record('MiremawReturnCoins',receipt.CoinsAwarded or 0)end
 self:_tutorial(row,owner);return true
end
local actions={Sell='SpecimenSold',Exhibit='SpecimenExhibited',Store='SpecimenStored',BuyRoom='RoomPurchased',BuyTank='TankPurchased',BuyFrame='FramePurchased',BuyModule='UpgradePurchased',LevelFrame='UpgradePurchased',PromoteFrame='UpgradePurchased',BuyWeapon='GearPurchased',UpgradeWeapon='UpgradePurchased',ClaimQuest='QuestClaimed',ClaimDailyReward='DailyClaimed',UpdatePreferences='PreferenceChanged',RemapControl='PreferenceChanged',ResetControls='PreferenceChanged',BuyAccreditation='AccreditationPurchased'}
function M:OwnerCommitted(uid,receipt,owner)
 local row=self.Owners[uid];if not row or type(receipt)~='table'or not finite(receipt.Sequence)or receipt.Sequence%1~=0 or receipt.Sequence<1 then return false end
 if not self:_once('owner:'..uid..':'..receipt.Sequence)then return false end
 local name=actions[receipt.Action];if name then self:_record(name,1)end
 if receipt.Action=='Sell'then self:_record('SaleCoins',receipt.CoinsAwarded or 0)elseif receipt.Action=='CollectIncome'then self:_record('VisitorCoinsCollected',receipt.CoinsAwarded or 0)elseif receipt.Action=='ResolveCrash'then
  if receipt.Choice=='Recover'then self:_record('CrashRecovered',1);self:_record('CrashRecoveryCoins',receipt.CoinsSpent or 0);if receipt.BossReward then self:_record('MiremawReturned',1);self:_record('MiremawReturnCoins',receipt.CoinsAwarded or 0)end elseif receipt.Choice=='Leave'then self:_record('CrashAbandoned',1)end;self:_record('CrashCargoFish',receipt.Count or 0)
 end
 self:_tutorial(row,owner);return true
end
function M:Milestone(uid,result,owner)
 local row=self.Owners[uid];if not row or type(result)~='table'or not id(result.ReceiptId)or not self:_once('milestone:'..uid..':'..result.ReceiptId)then return false end
 if result.Kind=='Survey'then self:_record('SurveyCompleted',1)end;self:_tutorial(row,owner);return true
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
 if not row.Completed and not row.Skipped and row.Step and row.Step<=8 then self.TutorialExit[row.Step]=(self.TutorialExit[row.Step]or 0)+1;self:_record('TutorialLeftAtStep',row.Step)end
 self.Owners[uid]=nil;return true
end
function M:Snapshot()return {Metrics=copy(self.Aggregate),TutorialReach=copy(self.TutorialReach),TutorialExit=copy(self.TutorialExit)}end
function M:Destroy()self.Live=false;table.clear(self.Owners);table.clear(self.Seen)end
return M
