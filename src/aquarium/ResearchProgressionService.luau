--!nonstrict
-- Only server-owned vehicle/sonar/event proof reaches durable research awards.
local P=if script and script.Parent then require(game:GetService('ReplicatedStorage'):WaitForChild('AquariumShared'):WaitForChild('AquariumProfile')) else require('./AquariumProfile')
local Q=if script and script.Parent then require(game:GetService('ReplicatedStorage'):WaitForChild('AquariumShared'):WaitForChild('RetentionQuestRules')) else require('./RetentionQuestRules')
local V=Vector3 or require('@lune/roblox').Vector3
local R={};R.__index=R
local radius,dwell,scanWindow=18,3,12
local MAX_ITEMS,MAX_OWNERS,MAX_LOST_WITNESSES=12,24,128
local knownEvents={Stormfront=true,Whirlpool=true,SiltBloom=true}
local function finite(n)return type(n)=='number' and n==n and math.abs(n)<1e12 end
local function vec(p) if typeof(p)=='Vector3' then return p end; if type(p)=='table' and finite(p.X) and finite(p.Y) and finite(p.Z) then return V.new(p.X,p.Y,p.Z) end;return nil end
local function active(s)return s and (s.Phase=='Flight' or s.Phase=='Capture') and s.Hull>0 end
local function session(s)return s.ExpeditionId or (tostring(s.WorldSessionId)..':'..s.Generation..':'..s.VehicleId)end
local function quest(snapshot,kind,id)
 local q=snapshot and snapshot.Quests and snapshot.Quests[kind];if not q then return nil end
 for _,row in ipairs(q)do if row.Id==id then return row end end;return nil
end
function R.new(o)
 assert(o and o.Aquarium and o.Vehicle and o.World and type(o.Now)=='function' and P.Id(o.WorldId),'Require canonical world, vehicle, aquarium and clock')
 local sites={
  {Id='SaltwaterSurvey',Name='Saltglass survey',Position=assert(vec(o.World.SaltSurveyPoint)),WaterType='Saltwater',Tier=2,Hint='Scan the saltwater research marker'},
  {Id='DeepGrottoSurvey',Name='Deep Grotto survey',Position=assert(vec(o.World.DeepSurveyPoint)),WaterType='Freshwater',Tier=3,Hint='Scan the upper grotto research marker'},
 }
 assert(o.World.CanOccupy('MANTA-02',sites[1].Position),'Salt survey unreachable')
 assert(o.World.CanOccupy('GUPPY-01',sites[2].Position),'Pre-KRAKEN survey unreachable')
 return setmetatable({O=o,Sites=sites,Owners={},Queues={},NextOrder=0,LostProgress={},ConfirmedEvents={},Live=true},R)
end
function R:_actor(uid)
 local s=self.O.Vehicle:GetState(uid);local a=self.O.Aquarium:GetAdmission(uid)
 if not s or not a or s.OwnerUserId~=uid or s.WorldSessionId~=self.O.WorldId or self.O.Vehicle:GetPlotGeneration(uid,s.Generation)~=a.Generation then return nil end
 return s,a
end
function R:_owner(uid,s,a)
 local st=if type(self.O.Aquarium.GetResearchState)=='function'then self.O.Aquarium:GetResearchState(uid)else self.O.Aquarium:GetOwnerState(uid)
 if not st or st.Generation~=a.Generation or st.ActiveFrame~=s.FrameId then return nil end
 local row=self.Owners[uid]
 if not row or row.VehicleGeneration~=s.Generation or row.PlotGeneration~=a.Generation then row={VehicleGeneration=s.Generation,PlotGeneration=a.Generation,Revision=0,ExpeditionId=s.ExpeditionId};self.Owners[uid]=row elseif row.ExpeditionId~=s.ExpeditionId then row.ExpeditionId=s.ExpeditionId;row.SonarSequence=nil;row.ScanSite=nil;row.ScanAt=nil;row.StartedAt=nil;row.LastAt=nil;row.FirstActivePosition=nil;row.Signature=nil end
 return row,st
end
function R:_siteAllowed(site,s,p)
 -- Identical previous Boolean gate, with an additive truthful presentation
 -- reason. Completed surveys cannot silently become purchasable/available.
 if p.Surveys and p.Surveys[site.Id] then return false end
 if p.Tier<site.Tier then return false,'TierRequired' end
 if site.Id=='SaltwaterSurvey' and s.FrameId~='MANTA-02' and s.FrameId~='KRAKEN-04' then return false,'SaltwaterFrameRequired' end
 if site.Id=='DeepGrottoSurvey' and s.FrameId=='MANTA-02' then return false,'FreshwaterFrameRequired' end
 if self.O.World.CanOccupy(s.FrameId,site.Position)==true then return true end
 return false,'SiteUnreachable'
end
function R:_near(uid,s,p)
 if not active(s) or not self.O.Vehicle:IsActive(uid,s.Generation) or not vec(s.Position) then return nil end
 for _,site in ipairs(self.Sites)do
  if self:_siteAllowed(site,s,p)and s.WaterType==site.WaterType and self.O.World.CanOccupy(s.FrameId,s.Position)==true and (s.Position-site.Position).Magnitude<=radius then
   local world=self.O.World
   if type(world.WaterSegment)~='function'or world.WaterSegment(s.Position,site.Position,0,0)==true then return site end
  end
 end;return nil
end
-- General repeatable queue remains bounded at twelve. Reserved typed
-- overflow lanes protect the finite one-shot/tutorial/survey/daily proofs:
-- FirstContact, FieldJournal, <=5 legacy daily scans and two surveys/steps.
-- A full generic queue therefore cannot silently swallow the actual pulse.
local function eachItem(q,fn)
 if not q then return end
 for _,item in ipairs(q.Items)do fn(item)end
 for _,item in pairs(q.Critical)do fn(item)end
end
local function queued(q)
 return q~=nil and (#q.Items>0 or next(q.Critical)~=nil or q.Busy==true)
end
local function laneFor(kind,value)
 if kind=='Boarded'or kind=='Moved'then return kind end
 if kind=='Survey'and (value=='SaltwaterSurvey'or value=='DeepGrottoSurvey')then return 'Survey/'..value end
 return nil
end
local function validLane(lane)
 return lane=='FirstContact'or lane=='FieldJournal'or lane=='Boarded'or lane=='Moved'or lane=='Survey/SaltwaterSurvey'or lane=='Survey/DeepGrottoSurvey'or type(lane)=='string'and lane:match('^DailySonar/[1-5]$')~=nil
end
local function sameValue(a,b)
 if type(a)~='table' then return a==b end
 if type(b)~='table'or a.ZoneId~=b.ZoneId or a.DayKey~=b.DayKey then return false end
 for k in pairs(b)do if k~='ZoneId'and k~='DayKey'then return false end end
 return true
end
-- A verified generation replacement cannot authorize replay of the old
-- proof with new ownership. Preserve bounded diagnostic witnesses instead
-- of pinning the new admission, including a possibly ambiguous old head.
function R:_rememberRejected(uid,item,reason)
 table.insert(self.LostProgress,{Owner=uid,Generation=item.Generation,Key=item.Key,Kind=item.Kind,Value=P.Copy(item.Value),At=self.O.Now(),Reason=reason})
 while #self.LostProgress>MAX_LOST_WITNESSES do table.remove(self.LostProgress,1)end
end
function R:_retireStale(uid,a)
 local q=self.Queues[uid]
 if not q or not a or q.Generation==a.Generation then return q end
 eachItem(q,function(item)self:_rememberRejected(uid,item,'StalePlot')end)
 self.Queues[uid]=nil
 return nil
end
local terminalProofRejection={
 InvalidMilestone=true,InvalidReceipt=true,InvalidTransaction=true,TransactionConflict=true,
}
function R:_enqueueMany(uid,intents)
 if not self.Live then return false,'ResearchStopped'end
 if #intents==0 then return true end
 local a=self.O.Aquarium:GetAdmission(uid);if not a then return false,'ProfileUnavailable' end
 local q=self:_retireStale(uid,a)
 if not q then
  local owners=0;for _ in pairs(self.Queues)do owners+=1 end
  if owners>=MAX_OWNERS then return false,'ResearchQueueBusy' end
  q={Items={},Critical={},Keys={},Generation=a.Generation,Busy=false,RetryAt=0}
 end
 -- Plan every needed proof first. Nothing is partially retained (or sequence
 -- consumed) when another required proof cannot fit its exact typed lane.
 local general=#q.Items;local lanes={};local planned={};local newKeys={}
 for lane in pairs(q.Critical)do lanes[lane]=true end
 for _,entry in ipairs(intents)do
  -- The durable server transaction accepts these exact bounded receipt IDs;
  -- refuse an impossible internal proof before acknowledging it in memory.
  if not P.Id(entry.Key)or #entry.Key>88 then return false,'InvalidResearchReceipt' end
  local existing=q.Keys[entry.Key]or newKeys[entry.Key]
  if existing and (existing.Kind~=entry.Kind or not sameValue(existing.Value,entry.Value))then return false,'ResearchProofConflict' end
  if not existing then
   local lane=nil
   if general<MAX_ITEMS then general+=1
   elseif validLane(entry.Lane)and not lanes[entry.Lane]then lane=entry.Lane;lanes[lane]=true
   else return false,'ResearchQueueBusy' end
   newKeys[entry.Key]=entry;table.insert(planned,{Entry=entry,Lane=lane})
  end
 end
 self.Queues[uid]=q
 for _,plan in ipairs(planned)do
  local entry=plan.Entry;self.NextOrder+=1
  local item={Key=entry.Key,Kind=entry.Kind,Value=P.Copy(entry.Value),At=self.O.Now(),Order=self.NextOrder,Lane=plan.Lane,Generation=a.Generation}
  q.Keys[item.Key]=item
  if plan.Lane then q.Critical[plan.Lane]=item else table.insert(q.Items,item)end
 end
 return true
end
function R:_queue(uid,key,kind,value)
 local ok,why=self:_enqueueMany(uid,{{Key=key,Kind=kind,Value=value,Lane=laneFor(kind,value)}})
 if ok then self:_drain(uid)end
 return ok,why
end
local function nextItem(q)
 if q.Current then return q.Current end
 local item=q.Items[1]
 for _,critical in pairs(q.Critical)do if not item or critical.Order<item.Order then item=critical end end
 return item
end
function R:VerifyAwardMilestone(uid,generation,receiptId,kind,value)
 local q=self.Queues[uid];local a=self.O.Aquarium:GetAdmission(uid);local item=q and q.Current
 return a~=nil and a.Generation==generation and q~=nil and q.Generation==generation and q.Busy==true and item~=nil and item.Generation==generation and item.Key==receiptId and item.Kind==kind and sameValue(item.Value,value)
end
function R:_finishItem(uid,q,item)
 if item.Lane then if q.Critical[item.Lane]==item then q.Critical[item.Lane]=nil end
 else local ix=table.find(q.Items,item);if ix then table.remove(q.Items,ix)end end
 q.Keys[item.Key]=nil;q.Current=nil
 if not queued(q)and self.Queues[uid]==q then self.Queues[uid]=nil end
end
function R:_drain(uid)
 local a=self.O.Aquarium:GetAdmission(uid);local q=self:_retireStale(uid,a)
 if not q or q.Busy or not queued(q) or self.O.Now()<q.RetryAt or not a then return end
 local item=nextItem(q);if not item then return end
 q.Current=item;q.Busy=true;local spawn=self.O.Spawn or task.spawn
 spawn(function()
  -- Spawn can be deferred until after a new admission has replaced the
  -- old generation. Do not even invoke the obsolete pending transaction.
  if self.Queues[uid]~=q or self:_retireStale(uid,self.O.Aquarium:GetAdmission(uid))~=q then q.Busy=false;return end
  local called,ok,result=pcall(self.O.Aquarium.AwardMilestone,self.O.Aquarium,uid,item.Generation,item.Key,item.Kind,P.Copy(item.Value))
  q.Busy=false
  -- A delayed old ACK must never clear, report or retry the new queue.
  if self.Queues[uid]~=q or self:_retireStale(uid,self.O.Aquarium:GetAdmission(uid))~=q then return end
  if called and ok then
   -- A durable event receipt belongs to the admitted owner, not the
   -- transient vehicle/survey row (which can be replaced while saving).
   local admission=self.O.Aquarium:GetAdmission(uid)
   if self.Live and item.Kind=='Event' and admission and admission.Generation==item.Generation and self.Queues[uid]==q then
    self.ConfirmedEvents[uid]={Key=item.Key,Generation=item.Generation}
   end
   q.RetryAt=0;self:_finishItem(uid,q,item)
   if self.Live and self.O.OnChanged then pcall(self.O.OnChanged,uid,result) end
  elseif called and terminalProofRejection[result]then
   -- These are explicit deterministic proof denials, not ambiguous saves
   -- or unavailable leases. Retire the exact head without retrying it
   -- against a replacement admission; preserve a diagnostic witness.
   self:_rememberRejected(uid,item,result)
   q.RetryAt=self.O.Now()+1;self:_finishItem(uid,q,item)
  elseif called and item.Kind=='HabitatScan'and(result=='QuestPeriodExpired'or result=='QuestProofUnavailable'or result=='QuestProofAlreadyRecorded')then
   -- The transaction itself proves that this exact prior UTC quest is no
   -- longer eligible. Never fabricate the next day's reward from old proof.
   q.RetryAt=self.O.Now()+1;self:_finishItem(uid,q,item)
  else
   -- Exact original receipt and leased generation remain retained until
   -- confirmed; even an unexpected server error is not silent deletion.
   q.RetryAt=self.O.Now()+2
  end
 end)
end
function R:HasPending(uid)return queued(self:_retireStale(uid,self.O.Aquarium:GetAdmission(uid))) end
function R:FlushPending(uid)
 local q=self:_retireStale(uid,self.O.Aquarium:GetAdmission(uid));if not queued(q)then return true end
 if not q.FlushRequested then q.FlushRequested=true;q.RetryAt=math.min(q.RetryAt,self.O.Now())end
 self:_drain(uid);return not self:HasPending(uid)
end
function R:DetachPending(uid,generation)
 -- Trusted terminal-token-loss path only, after the central store proves
 -- the old token no longer owns the profile. Never replay these witnesses
 -- against a replacement token/lease.
 local q=self.Queues[uid];if not q then return true end
 if q.Generation~=generation or q.Busy then return false end
 eachItem(q,function(item)self:_rememberRejected(uid,item,'LeaseLost')end)
 self.Queues[uid]=nil;return true
end
-- A field journal is completed by one existing accepted sonar action
-- inside the pinned accessible habitat, with at least one actual included
-- ordinary fish from that habitat. No client position or target ID is proof.
function R:_habitatIntent(uid,s,p,proof)
 local daily=quest(p,'Daily','FieldJournal')
 if not daily or daily.Claimed==true or not P.Int(daily.Goal,1,100) or not P.Int(daily.Progress,0,daily.Goal) or daily.Progress>=daily.Goal or not Q.ValidFocusZone(daily.ZoneId)then return false end
 local day=P.Day(self.O.Now())
 if daily.PeriodKey~=day or not P.Int(proof.Count,1,16)or type(proof.ObservedZones)~='table' then return false end
 local zones=0
 for id,seen in pairs(proof.ObservedZones)do
  zones+=1;if zones>4 or seen~=true or not Q.ValidFocusZone(id)then return false end
 end
 local position=vec(s.Position)
 local world=self.O.World
 if not position or type(world.ZoneAt)~='function'or world.CanOccupy(s.FrameId,position)~=true then return false end
 local zone=world.ZoneAt(position)
 if not zone or zone.Id~=daily.ZoneId or zone.WaterType~=s.WaterType or proof.ObservedZones[zone.Id]~=true then return false end
 -- One immutable server receipt per owner UTC day / pinned habitat. A same-
 -- day reconnect or another scan cannot advance it or bill twice. The rules
 -- revalidate the day/quest when the transactional milestone commits.
 local key='rf/'..day..'/'..zone.Id
 return {Key=key,Kind='HabitatScan',Value={ZoneId=zone.Id,DayKey=day},Lane='FieldJournal'}
end
function R:OnSonar(uid,proof)
 if not self.Live or type(proof)~='table' or not P.Int(proof.Sequence,1,1e12) or type(proof.HasPebblefin)~='boolean' then return false,'InvalidProof' end
 local s,a=self:_actor(uid);if not s or not active(s) or not self.O.Vehicle:IsActive(uid,s.Generation) or proof.SessionId~=session(s) then return false,'StaleSonar' end
 local row,p=self:_owner(uid,s,a);if not row then return false,'ProfileUnavailable' end
 if (row.SonarSequence or 0)>=proof.Sequence then return false,'DuplicateSonar' end
 -- A pending ordinary daily scan is not evidence of First Contact.
 -- Count all retained lanes (including the in-flight head) but separately
 -- remember whether an actual Pebblefin proof is already retained.
 local daily=quest(p,'Daily','Sonar5');local first=quest(p,'Achievements','FirstContact')
 local pending=0;local pendingPebblefin=false;local q=self:_retireStale(uid,a)
 eachItem(q,function(item)if item.Kind=='Sonar'then pending+=1;if item.Value=='PEBBLEFIN'then pendingPebblefin=true end end end)
 local needFirst=proof.HasPebblefin and first and first.Progress<first.Goal and not pendingPebblefin
 local needDaily=daily and daily.Progress+pending<daily.Goal
 local intents={}
 if needFirst or needDaily then
  local key=if s.ExpeditionId then 'rs/'..s.ExpeditionId..'/'..proof.Sequence else 'research/sonar/'..self.O.WorldId..'/'..s.Generation..'/'..proof.Sequence
  table.insert(intents,{Key=key,Kind='Sonar',Value=if needFirst then 'PEBBLEFIN'else 'Scan',Lane=if needFirst then 'FirstContact'else 'DailySonar/'..math.clamp(pending+1,1,5)})
 end
 local habitat=self:_habitatIntent(uid,s,p,proof);if habitat then table.insert(intents,habitat)end
 local retained,why=self:_enqueueMany(uid,intents)
 if not retained then return false,why end
 -- Only now is the accepted proof deduplicated and the physical survey
 -- scan allowed to start. Capture can refuse an unretained pulse honestly.
 row.SonarSequence=proof.Sequence
 local site=self:_near(uid,s,p)
 if site then row.ScanSite=site.Id;row.ScanAt=self.O.Now();row.StartedAt=nil;row.LastAt=nil end
 self:_drain(uid)
 return true
end
function R:recordedEvent(uid,id)
 local receipt=self.ConfirmedEvents[uid]
 local admission=self.O.Aquarium:GetAdmission(uid)
 return receipt~=nil and admission~=nil and receipt.Generation==admission.Generation
  and receipt.Key=='research/event/'..self.O.WorldId..'/'..id
end
function R:OnEventCompleted(uid,proof)
 if not self.Live or type(proof)~='table' or proof.OwnerUserId~=uid or proof.WorldSessionId~=self.O.WorldId or not knownEvents[proof.Kind] or not P.Id(proof.EventId) or not finite(proof.ParticipatedSeconds) or proof.ParticipatedSeconds<15 or not finite(proof.CompletedAt) or proof.CompletedAt>self.O.Now()+1 then return false,'InvalidEventProof' end
 if type(self.O.VerifyEventProof)~='function' or self.O.VerifyEventProof(uid,proof)~=true then return false,'UnverifiedEventProof' end
 local s=self:_actor(uid);if not s or proof.VehicleGeneration~=s.Generation then return false,'StaleEventProof' end
 local key='research/event/'..self.O.WorldId..'/'..proof.EventId
 return self:_queue(uid,key,'Event',proof.Kind)
end
function R:_update(uid)
 local s,a=self:_actor(uid);if not s then self.Owners[uid]=nil;return end
 local row,p=self:_owner(uid,s,a);if not row then return end
 local site=self:_near(uid,s,p);local now=self.O.Now();local progress=0;local needs=true
 if active(s) and self.O.Vehicle:IsActive(uid,s.Generation) then
  if p.Tutorial and not p.Tutorial.Skipped and p.Tutorial.Id=='Board' then self:_queue(uid,'research/board/'..self.O.WorldId,'Boarded',true)end
  local pos=vec(s.Position);if pos then row.FirstActivePosition=row.FirstActivePosition or pos;if p.Tutorial and not p.Tutorial.Skipped and p.Tutorial.Id=='Move' and (pos-row.FirstActivePosition).Magnitude>=12 then self:_queue(uid,'research/move/'..self.O.WorldId,'Moved',true)end end
 end
 local nearId=site and site.Id or nil
 if not site or row.ScanSite~=nearId or not row.ScanAt or now-row.ScanAt>scanWindow then row.StartedAt=nil;row.LastAt=nil;row.ScanSite=nil;row.ScanAt=nil
 else
  needs=false
  local speed=vec(s.Velocity);if speed and speed.Magnitude<=8 then
   if not row.StartedAt or not row.LastAt or now-row.LastAt>1.1 then row.StartedAt=now end
   row.LastAt=now;progress=math.min(dwell,math.max(0,now-row.StartedAt))
   if progress>=dwell then local key='research/survey/'..self.O.WorldId..'/'..site.Id; self:_queue(uid,key,'Survey',site.Id) end
  else row.StartedAt=nil;row.LastAt=nil end
 end
 local sites={};for _,definition in ipairs(self.Sites)do
  local allowed,why=self:_siteAllowed(definition,s,p)
  table.insert(sites,{Id=definition.Id,Name=definition.Name,Position=definition.Position,WaterType=definition.WaterType,Radius=radius,
   Completed=p.Surveys~=nil and p.Surveys[definition.Id]==true,Available=allowed,Hint=definition.Hint,Near=nearId==definition.Id,RequiredTier=definition.Tier,UnavailableReason=why})
 end
 local pending=self:HasPending(uid)
 -- Generic SavePending remains the exact existing departure barrier.
 -- A retained Boarded/FirstContact/FieldJournal/event proof is NOT a
 -- pending survey, so the UI receives only the exact active survey keys.
 local pendingSurveys={}
 eachItem(self.Queues[uid],function(item)if item.Kind=='Survey'and (item.Value=='SaltwaterSurvey'or item.Value=='DeepGrottoSurvey')then pendingSurveys[item.Value]=true end end)
 local mode=if active(s)and self.O.Vehicle:IsActive(uid,s.Generation)then 'Active'elseif s.Phase=='Docked'then 'Docked'else 'Unavailable'
 local rounded=math.floor(progress*4)/4
 local flags='';for _,v in ipairs(sites)do flags..=':'..v.Id..':'..tostring(v.Completed)..':'..tostring(v.Available)..':'..tostring(v.RequiredTier)..':'..tostring(v.UnavailableReason)..':'..tostring(pendingSurveys[v.Id]==true) end
 local signature=mode..':'..tostring(s.VehicleId)..':'..tostring(a.PlotId)..':'..tostring(s.ExpeditionId)..':'..tostring(nearId)..':'..rounded..':'..tostring(needs)..':'..tostring(pending)..':'..flags
 if row.Signature~=signature then row.Signature=signature;row.Revision+=1 end
 row.Snapshot={WorldSessionId=self.O.WorldId,OwnerUserId=uid,PlotId=a.PlotId,PlotGeneration=a.Generation,VehicleId=s.VehicleId,VehicleGeneration=s.Generation,ExpeditionId=s.ExpeditionId,Mode=mode,ServerTime=now,
  Revision=row.Revision,Sites=sites,NearSiteId=nearId,ProgressSeconds=rounded,RequiredSeconds=dwell,NeedsSonar=nearId~=nil and needs,SavePending=pending,PendingSurveys=pendingSurveys}
end
function R:Step(ids)
 if not self.Live then return end
 local seen={};for _,uid in ipairs(ids or {})do seen[uid]=true;self:_drain(uid);self:_update(uid) end
 for uid in pairs(self.Owners)do if not seen[uid]then self.Owners[uid]=nil end end
 for uid,receipt in pairs(self.ConfirmedEvents)do
  local admission=self.O.Aquarium:GetAdmission(uid)
  if not admission or admission.Generation~=receipt.Generation then self.ConfirmedEvents[uid]=nil end
 end
 -- A normal disconnected player may still own the exact retained admission
 -- under the departure barrier. Drain accepted proof even without a vehicle;
 -- no arbitrary 180-second loss timer. Global/per-owner queues stay bounded.
 for uid,q in pairs(self.Queues)do if not seen[uid]then if queued(q)then self:_drain(uid)else self.Queues[uid]=nil end end end
end
function R:Snapshot(uid)local row=self.Owners[uid];return if row and row.Snapshot then P.Copy(row.Snapshot)else nil end
function R:Remove(uid)self.Owners[uid]=nil end
function R:Destroy()
 -- Shutdown stops new observations, not accepted durable obligations.
 -- Existing explicit departure flushes remain possible; HasPending must
 -- continue blocking release until the transaction settles or is retired.
 self.Live=false;table.clear(self.Owners);table.clear(self.ConfirmedEvents)
end
return R
