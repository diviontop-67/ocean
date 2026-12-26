--!nonstrict
-- Only server-owned vehicle/sonar/event proof reaches durable research awards.
local P=if script and script.Parent then require(game:GetService('ReplicatedStorage'):WaitForChild('AquariumShared'):WaitForChild('AquariumProfile')) else require('./AquariumProfile')
local Q=if script and script.Parent then require(game:GetService('ReplicatedStorage'):WaitForChild('AquariumShared'):WaitForChild('RetentionQuestRules')) else require('./RetentionQuestRules')
local V=Vector3 or require('@lune/roblox').Vector3
local R={};R.__index=R
local radius,dwell,scanWindow=18,3,12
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
 return setmetatable({O=o,Sites=sites,Owners={},Queues={},Live=true},R)
end
function R:_actor(uid)
 local s=self.O.Vehicle:GetState(uid);local a=self.O.Aquarium:GetAdmission(uid)
 if not s or not a or s.OwnerUserId~=uid or s.WorldSessionId~=self.O.WorldId or self.O.Vehicle:GetPlotGeneration(uid,s.Generation)~=a.Generation then return nil end
 return s,a
end
function R:_owner(uid,s,a)
 local st=self.O.Aquarium:GetOwnerState(uid);if not st or st.Generation~=a.Generation or st.ActiveFrame~=s.FrameId then return nil end
 local row=self.Owners[uid]
 if not row or row.VehicleGeneration~=s.Generation or row.PlotGeneration~=a.Generation then row={VehicleGeneration=s.Generation,PlotGeneration=a.Generation,Revision=0,ExpeditionId=s.ExpeditionId};self.Owners[uid]=row elseif row.ExpeditionId~=s.ExpeditionId then row.ExpeditionId=s.ExpeditionId;row.SonarSequence=nil;row.ScanSite=nil;row.ScanAt=nil;row.StartedAt=nil;row.LastAt=nil;row.FirstActivePosition=nil;row.Signature=nil end
 return row,st
end
function R:_siteAllowed(site,s,p)
 if p.Tier<site.Tier or (p.Surveys and p.Surveys[site.Id]) then return false end
 if site.Id=='SaltwaterSurvey' and s.FrameId~='MANTA-02' and s.FrameId~='KRAKEN-04' then return false end
 if site.Id=='DeepGrottoSurvey' and s.FrameId=='MANTA-02' then return false end
 return self.O.World.CanOccupy(s.FrameId,site.Position)==true
end
function R:_near(uid,s,p)
 if not active(s) or not self.O.Vehicle:IsActive(uid,s.Generation) or not vec(s.Position) then return nil end
 for _,site in ipairs(self.Sites)do
  if self:_siteAllowed(site,s,p) and s.WaterType==site.WaterType and self.O.World.CanOccupy(s.FrameId,s.Position)==true and (s.Position-site.Position).Magnitude<=radius then return site end
 end;return nil
end
function R:_queue(uid,key,kind,value)
 local q=self.Queues[uid];if not q then q={Items={},Keys={},Busy=false,RetryAt=0};self.Queues[uid]=q end
 if q.Keys[key] then return true end
 if #q.Items>=12 then return false end
 q.Keys[key]=true;table.insert(q.Items,{Key=key,Kind=kind,Value=value,At=self.O.Now()});self:_drain(uid);return true
end
function R:_drain(uid)
 local q=self.Queues[uid];if not q or q.Busy or #q.Items==0 or self.O.Now()<q.RetryAt then return end
 local a=self.O.Aquarium:GetAdmission(uid);if not a then return end
 q.Busy=true;local item=q.Items[1];local spawn=self.O.Spawn or task.spawn
 spawn(function()
  local called,ok,result=pcall(self.O.Aquarium.AwardMilestone,self.O.Aquarium,uid,a.Generation,item.Key,item.Kind,item.Value)
  q.Busy=false
  if called and ok then
   table.remove(q.Items,1);q.Keys[item.Key]=nil;q.RetryAt=0
   if self.O.OnChanged then pcall(self.O.OnChanged,uid,result) end
  elseif called and result~='SavePending' and result~='ProfileBusy' and result~='ProfileUnavailable' and result~='LeaseExpired' and result~='LeaseLost' and result~='StalePlot' then
   table.remove(q.Items,1);q.Keys[item.Key]=nil;q.RetryAt=self.O.Now()+1
  else q.RetryAt=self.O.Now()+2 end
 end)
end
-- A field journal is completed by one existing accepted sonar action
-- inside the pinned accessible habitat, with at least one actual included
-- ordinary fish from that habitat. No client position or target ID is proof.
function R:_habitatScan(uid,s,p,proof)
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
 return self:_queue(uid,key,'HabitatScan',{ZoneId=zone.Id,DayKey=day})
end
function R:OnSonar(uid,proof)
 if not self.Live or type(proof)~='table' or not P.Int(proof.Sequence,1,1e12) or type(proof.HasPebblefin)~='boolean' then return false,'InvalidProof' end
 local s,a=self:_actor(uid);if not s or not active(s) or not self.O.Vehicle:IsActive(uid,s.Generation) or proof.SessionId~=session(s) then return false,'StaleSonar' end
 local row,p=self:_owner(uid,s,a);if not row then return false,'ProfileUnavailable' end
 if (row.SonarSequence or 0)>=proof.Sequence then return false,'DuplicateSonar' end
 row.SonarSequence=proof.Sequence
 local site=self:_near(uid,s,p)
 if site then row.ScanSite=site.Id;row.ScanAt=self.O.Now();row.StartedAt=nil;row.LastAt=nil end
 -- Five actual daily scans or one real first contact only; not one DataStore
 -- update per repeated sonar spam after objectives are complete.
 local daily=quest(p,'Daily','Sonar5');local first=quest(p,'Achievements','FirstContact')
 local pending=0;local q=self.Queues[uid];if q then for _,item in ipairs(q.Items)do if item.Kind=='Sonar' then pending+=1 end end end
 if (proof.HasPebblefin and first and first.Progress<first.Goal and pending==0) or (daily and daily.Progress+pending<daily.Goal) then
  local key=if s.ExpeditionId then 'rs/'..s.ExpeditionId..'/'..proof.Sequence else 'research/sonar/'..self.O.WorldId..'/'..s.Generation..'/'..proof.Sequence
  self:_queue(uid,key,'Sonar',if proof.HasPebblefin then 'PEBBLEFIN' else 'Scan')
 end
 self:_habitatScan(uid,s,p,proof)
 return true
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
 local sites={};for _,definition in ipairs(self.Sites)do table.insert(sites,{Id=definition.Id,Name=definition.Name,Position=definition.Position,WaterType=definition.WaterType,Radius=radius,Completed=p.Surveys and p.Surveys[definition.Id]==true,Available=self:_siteAllowed(definition,s,p),Hint=definition.Hint,Near=nearId==definition.Id}) end
 local q=self.Queues[uid];local pending=q and #q.Items>0 or false
 local rounded=math.floor(progress*4)/4
 local flags='';for _,v in ipairs(sites)do flags..=tostring(v.Completed)..tostring(v.Available) end
 local signature=tostring(nearId)..':'..rounded..':'..tostring(needs)..':'..tostring(pending)..':'..flags
 if row.Signature~=signature then row.Signature=signature;row.Revision+=1 end
 row.Snapshot={WorldSessionId=self.O.WorldId,OwnerUserId=uid,PlotGeneration=a.Generation,VehicleGeneration=s.Generation,Revision=row.Revision,Sites=sites,NearSiteId=nearId,ProgressSeconds=rounded,RequiredSeconds=dwell,NeedsSonar=nearId~=nil and needs,SavePending=pending}
end
function R:Step(ids)
 if not self.Live then return end
 local seen={};for _,uid in ipairs(ids or {})do seen[uid]=true;self:_drain(uid);self:_update(uid) end
 for uid in pairs(self.Owners)do if not seen[uid]then self.Owners[uid]=nil end end
 for uid,q in pairs(self.Queues)do if not seen[uid] and not q.Busy and (#q.Items==0 or self.O.Now()-q.Items[1].At>180)then self.Queues[uid]=nil end end
end
function R:Snapshot(uid)local row=self.Owners[uid];return if row and row.Snapshot then P.Copy(row.Snapshot)else nil end
function R:Remove(uid)self.Owners[uid]=nil end
function R:Destroy()self.Live=false;table.clear(self.Owners);table.clear(self.Queues)end
return R
