--!nonstrict
-- Pure presentation policy. Server DTOs are immutable source snapshots;
-- clients never award specimens, currency, gear, claims or plot ownership.
-- The pure Lune loader uses the filesystem module; Roblox uses the deployed
-- AquariumShared module, for which the native require stays statically mapped.
local diskRequire=require
local Merchant=if script and script.Parent then require(game:GetService('ReplicatedStorage'):WaitForChild('AquariumShared'):WaitForChild('MerchantCatalog')) else diskRequire('../aquarium/MerchantCatalog')
local Journal=if script and script.Parent then require(script.Parent.OverhaulUIJournalRules)else require('./OverhaulUIJournalRules')
local U={};U.__index=U
U.CoinScale=Merchant.CoinsPerUnit
local function finite(v)return type(v)=="number" and v==v and math.abs(v)<=1e12 end
local function number(v,d,l,h)return if finite(v) then math.clamp(v,l,h) else d end
local function count(t)local n=0;if type(t)=="table" then for _ in pairs(t)do n+=1 end end;return n end
local function nonempty(v)return type(v)=="string" and v~="" and #v<=128 end
local function safeString(v,d,max)return if type(v)=="string" and v~="" then string.sub(v,1,max or 96) else d end
local plots=6
U.MaxPlots=plots
U.FrameOrder={"GUPPY-01","MANTA-02","TORTOISE-03","KRAKEN-04"}
U.MerchantPanels={FrameDealer='Hangar',FrameEngineer='FrameEngineer',UtilityDealer='Utility',GearDealer='Gear',AquariumContractor='Build'}
U.MerchantNames={};for _,id in ipairs(Merchant.Ids)do U.MerchantNames[id]=Merchant.Definitions[id].Name end
U.WeaponOrder={"BubbleRepeater","SonicDisruptor","TetherHarpoon","ArcLance"}
local terminal={Docked=true,Docking=true,Recall=true,Crash=true};local phases={Docked=true,Docking=true,Recall=true,Crash=true,Flight=true,Capture=true}
local activeCapture={AIM=true,DEPLOY=true,CHALLENGE=true,RETRIEVING=true,TETHER=true}
local gadgetPhases={Ready=true,Cooling=true,Charge=true,Channel=true,Overheat=true}
local frameAbilities={["GUPPY-01"]="SteadyGrip",["MANTA-02"]="FlashSnap",["TORTOISE-03"]="WideSweep",["KRAKEN-04"]="AnchorLock"}
function U.new(userId)
 return setmetatable({UserId=userId,SessionId=nil,Vehicle=nil,Capture=nil,Private=nil,PublicPlots=nil,ViewedPlot=nil,Weapon=nil,Panel=nil,Pending=nil,LastReceipt=nil,SelectedFrame="GUPPY-01",SelectedSlot=1,SelectedSpecimen=nil,Selection=nil,Context={},Research=nil,WorldEvent=nil,SelectedWeaponSlot=1},U)
end
function U:setSession(sid)
 if not nonempty(sid) then sid=nil end;if sid==self.SessionId then return false end
 self.Failure=nil;self.Goal=nil;self.SessionId=sid;self.Vehicle=nil;self.Capture=nil;self.LastRetiredChallengeId=nil;self.Private=nil;self.PublicPlots=nil;self.ViewedPlot=nil;self.Weapon=nil;self.Pending=nil;self.PendingGuide=nil;self.LastReceipt=nil;self.Panel=nil
 self.SelectedFrame="GUPPY-01";self.SelectedSlot=1;self.SelectedSpecimen=nil;self.Selection=nil;self.Context={};self.Research=nil;self.WorldEvent=nil;self.SelectedWeaponSlot=1;self.Merchant=nil;self.MerchantRevision=nil;self.MerchantClock=nil;self.PassState=nil;self.PassQuote=nil;self.MoneyChoice=nil;return true
end
function U:vehicle(s)
 if type(s)~="table" or s.OwnerUserId~=self.UserId or s.WorldSessionId~=self.SessionId or not nonempty(self.SessionId) or not finite(s.Generation) or not finite(s.Revision) or not phases[s.Phase] then return false end
 local old=self.Vehicle
 if old and (s.Generation<old.Generation or (s.Generation==old.Generation and s.Revision<old.Revision)) then return false end
 if old and (s.Generation~=old.Generation or s.VehicleId~=old.VehicleId or s.ExpeditionId~=old.ExpeditionId) then self.Capture=nil;self.LastRetiredChallengeId=nil;self.Weapon=nil;self.Selection=nil;self.Research=nil;self.SelectedWeaponSlot=1 end
 if s.Phase~='Docked' or s.DockBusy==true or old and old.Generation~=s.Generation then self.Merchant=nil end;self.Vehicle=s
 if terminal[s.Phase] then self.Capture=nil;self.Selection=nil;self.Weapon=nil;if s.Phase~='Docked'then self.Research=nil end end
 return true
end
-- Authoritative, current-attempt skill data. The client only presents
-- accepted normalized samples; no success or progress is inferred locally.
function U.challengeView(s,now)
 if type(s)~='table' or s.Phase~='CHALLENGE' or not finite(s.ServerTime) then return nil end
 local d=s.Challenge;if type(d)~='table' or not nonempty(d.Id) or type(d.Held)~='boolean' then return nil end
 for _,key in ipairs({'Target01','BandCenter01','BandWidth01','Progress01','TimeLeft01'})do local n=d[key];if not finite(n) or n<0 or n>1 then return nil end end
 if d.BandWidth01<=0 or not finite(d.StartedAt) or not finite(d.EndsAt) or not finite(d.ServerTime) or d.StartedAt>=d.EndsAt or d.ServerTime<d.StartedAt or d.ServerTime>s.ServerTime or d.EndsAt-d.StartedAt>120 then return nil end
 local at=if finite(now) then math.max(now,d.ServerTime) else d.ServerTime;local left=math.min(d.TimeLeft01,math.clamp((d.EndsAt-at)/(d.EndsAt-d.StartedAt),0,1))
 return {Id=d.Id,Target01=d.Target01,BandCenter01=d.BandCenter01,BandWidth01=d.BandWidth01,Progress01=d.Progress01,TimeLeft01=left,Held=d.Held,StartedAt=d.StartedAt,EndsAt=d.EndsAt,ServerTime=d.ServerTime,CanHold=at<d.EndsAt and left>0}
end
function U:capture(s)
 local v=self.Vehicle
 if type(s)~="table" or not nonempty(self.SessionId) or not v or terminal[v.Phase] or s.SessionId~=(if nonempty(v.ExpeditionId) then v.ExpeditionId else tostring(v.WorldSessionId)..":"..tostring(v.Generation)..":"..tostring(v.VehicleId)) or not finite(s.ServerTime) or type(s.Phase)~="string" then return false end
 if s.ExpeditionId and s.ExpeditionId~=v.ExpeditionId then return false end
 if self.Capture and (s.ServerTime<self.Capture.ServerTime or finite(s.Sequence)and finite(self.Capture.Sequence)and s.Sequence<self.Capture.Sequence)then return false end
 local oldChallenge=self.Capture and U.challengeView(self.Capture,self.Capture.ServerTime)
 if s.Phase=='CHALLENGE' then
  local view=U.challengeView(s,s.ServerTime);if not view or view.Id==self.LastRetiredChallengeId then return false end
  if oldChallenge and view.Id==oldChallenge.Id and (view.ServerTime<oldChallenge.ServerTime or view.StartedAt~=oldChallenge.StartedAt or view.EndsAt~=oldChallenge.EndsAt) then return false end
  if oldChallenge and view.Id~=oldChallenge.Id then self.LastRetiredChallengeId=oldChallenge.Id end
 elseif oldChallenge then self.LastRetiredChallengeId=oldChallenge.Id end
 self.Capture=s;self.Selection=nil;self.Weapon=if type(s.Control)=="table" then s.Control else nil
 if self.Weapon and not self:controlSlot(self.SelectedWeaponSlot) then self.SelectedWeaponSlot=if self:controlSlot(1) then 1 elseif self:controlSlot(2) then 2 else 1 end
 if type(s.SelectedTarget)=="table" and type(s.Creatures)=="table" then
  for _,t in ipairs(s.Creatures)do if t.Id==s.SelectedTarget.Id then self.Selection={Target=t,CanEnter=s.CanEnter==true and t.Claimed~=true and not (finite(t.CaptureCooldownUntil) and t.CaptureCooldownUntil>s.ServerTime),CanCatchNow=if type(t.CanCatchNow)=="boolean" then t.CanCatchNow else nil};break end end
 end
 return true
end
-- Session-only goals. Re-evaluate on accepted owner data rather than each HUD frame.
function U:updateGoal()
 local g,p=self.Goal,self.Private
 if not g then return end
 if not p or g.Owner~=p.OwnerUserId or g.World~=self.SessionId or g.Generation~=p.Generation or g.Plot~=p.PlotId then self.Goal=nil;return end
 if g.Kind=='Survey' then
  g.Done=p.Surveys and p.Surveys[g.Id]==true
  g.Action='Survey '..g.Name
 elseif g.Kind=='Record' then
  local record=p.FishIndex and p.FishIndex[g.Id]
  g.Done=record~=nil and (self.Catalog.SizeOrder[record.BestSize] or 0)>g.Baseline
  g.Action='Beat '..g.Size..' · '..g.Name
 else
  g.Done=false;g.Action='Catch '..g.Name
  for id,item in pairs(p.Specimens or {})do
   if item.SpeciesId~=g.Id then continue end
   local tank=item.TankId and p.Aquarium.Tanks[item.TankId]
   if item.Location=='Exhibited' and tank and self.Catalog.Occupancy.Contains(tank,id) then g.Done=true;break end
   if item.Location=='Stored' then g.Action='Display '..g.Name end
  end
 end
end
function U:track(kind,id)
 local p,cat=self.Private,self.Catalog
 if not p or not cat or not self.SessionId or not nonempty(id) then return false end
 local g={Kind=kind,Id=id,Owner=p.OwnerUserId,Generation=p.Generation,World=self.SessionId,Plot=p.PlotId}
 if kind=='Survey' then
  local list=Journal.surveys(self,self.Research,self.MerchantClock or 0)
  for _,row in ipairs(list and list.Rows or {})do
   if row.Id==id and not row.Completed then g.Name=row.Name end
  end
  if not g.Name then return false end
 elseif kind=='Record' or kind=='Display' then
  local record=p.FishIndex and p.FishIndex[id];local def=cat.Species[id]
  if not record or not def or not cat.SizeOrder[record.BestSize] then return false end
  g.Name=def.Name;g.Size=record.BestSize;g.Baseline=cat.SizeOrder[g.Size]
  if kind=='Record' and g.Baseline>=cat.SizeOrder.Large then return false end
 else return false end
 self.Goal=g;self:updateGoal();return true
end
function U:profile(s)
 if type(s)~="table" or s.OwnerUserId~=self.UserId or not nonempty(self.SessionId) or not finite(s.Generation) or not finite(s.Revision) then return false end
 if s.SessionId~=nil and s.SessionId~=self.SessionId then return false end
 local old=self.Private
 if old and (s.Generation<old.Generation or (s.Generation==old.Generation and s.Revision<old.Revision)) then return false end
 if old and (s.Generation~=old.Generation or s.PlotId~=old.PlotId) then self.Failure=nil;self.Pending=nil;self.PendingCrashExpedition=nil;self.LastReceipt=nil;self.ViewedPlot=nil;self.Research=nil;self.Merchant=nil;self.MerchantRevision=nil;self.PassState=nil;self.PassQuote=nil;self.MoneyChoice=nil end
 -- Resolve once per accepted snapshot, never during the HUD render loop.
 self.ReviewCandidate=nil
 self.Private=s
 local goal=self:tutorial()
 if type(goal)=="table" and (goal.Id=="Upgrade" or goal.BuildFunds) and goal.Target=="BoardingPoint" and finite(goal.CoinsNeeded)
  and goal.CoinsNeeded>0 and type(s.Specimens)=="table" then
  for id,fish in pairs(s.Specimens) do
   if nonempty(id) and type(fish)=="table" and fish.Location=="Stored" and fish.Sellable==true
    and not fish.Favourite and fish.Rarity=="Common" and finite(fish.SaleCoins) and fish.SaleCoins>=goal.CoinsNeeded
    and (not self.ReviewCandidate or id<self.ReviewCandidate) then self.ReviewCandidate=id end
  end
 end
 if not old or old.Generation~=s.Generation or old.PlotId~=s.PlotId then self.ReviewedFish=nil end
 self:updateGoal();return true
end
-- Retention surfaces only consume accepted private snapshots. The client
-- cannot select reward quantities, claim currency, or determine ownership.
function U.questSummary(profile,kind)
 local q=type(profile)=='table' and profile.Quests;local rows=type(q)=='table' and q[kind];local out={Rows={},Total=0,Ready=0,Completed=0,Claimed=0}
 if type(rows)~='table' then return out end
 for _,r in ipairs(rows)do if type(r)=='table' and nonempty(r.Id) and finite(r.Goal) and r.Goal>0 and finite(r.Progress) and r.Progress>=0 then
  table.insert(out.Rows,r);out.Total+=1;local complete=r.Progress>=r.Goal
  if complete then out.Completed+=1 end;if r.Claimed==true then out.Claimed+=1 elseif complete then out.Ready+=1 end
 end end
 return out
end
function U.questReady(profile)
 local n=0;for _,k in ipairs({'Daily','Weekly','Monthly','Achievements','Archived'})do n+=U.questSummary(profile,k).Ready end;return n
end
function U:offlineReturn()
 local p=self.Private;local r=p and p.OfflineReturn
 if type(r)~='table' or r.Generation~=p.Generation or r.PlotId~=p.PlotId or not finite(r.BaseCoinsEarned) or r.BaseCoinsEarned<=0 or r.BaseCoinsEarned%1~=0 or not nonempty(p.PlotId) then return nil end
 return {BaseCoinsEarned=r.BaseCoinsEarned,Generation=p.Generation,PlotId=p.PlotId}
end
local passStatus={Disabled=true,Unverified=true,Owned=true,NotOwned=true,Unavailable=true}
local function passId(id)return type(id)=='number' and id==id and id%1==0 and id>0 and id<=9007199254740991 end
function U:_passScope(s)
 local p=self.Private;return p~=nil and type(s)=='table' and s.OwnerUserId==self.UserId and s.WorldSessionId==self.SessionId and s.PlotId==p.PlotId and s.Generation==p.Generation and nonempty(p.PlotId)
end
function U:passState(s)
 if not self:_passScope(s) or s.SchemaVersion~=1 or not finite(s.Revision) or s.Revision<0 or s.Revision%1~=0 or type(s.Offers)~='table' then return false end
 if self.PassState and s.Revision<=self.PassState.Revision then return false end
 local offer=s.Offers.DoubleMoney;local row=nil
 if type(offer)=='table' and offer.Key=='DoubleMoney' and passStatus[offer.Status] then
  row={Key='DoubleMoney',Status=offer.Status,PassId=if passId(offer.PassId) then offer.PassId else nil,Multiplier=if offer.Status=='Owned' and offer.Multiplier==2 then 2 elseif (offer.Status=='NotOwned' or offer.Status=='Disabled') and offer.Multiplier==1 then 1 else nil,Checking=offer.Checking==true,CanPrompt=offer.CanPrompt==true and offer.Status=='NotOwned',TrialActive=offer.TrialActive==true}
 end
 if self.PassQuote and (not row or self.PassQuote.PassId~=row.PassId) then self.PassQuote=nil end
 self.PassState={Revision=s.Revision,Offer=row,OwnerUserId=s.OwnerUserId,WorldSessionId=s.WorldSessionId,PlotId=s.PlotId,Generation=s.Generation};return true
end
function U:passQuote(s)
 local offer=self.PassState and self.PassState.Offer
 if not self:_passScope(s) or s.Key~='DoubleMoney' or not offer or not passId(s.PassId) or s.PassId~=offer.PassId or not finite(s.CheckedAt) then return false end
 if self.PassQuote and s.CheckedAt<self.PassQuote.CheckedAt then return false end
 if s.IsForSale==true and (not finite(s.PriceInRobux) or s.PriceInRobux<=0 or s.PriceInRobux%1~=0) then return false end
 self.PassQuote={PassId=s.PassId,CheckedAt=s.CheckedAt,IsForSale=s.IsForSale==true,PriceInRobux=if s.IsForSale==true then s.PriceInRobux else nil};return true
end
function U:passHarbor()
 local v=self.Vehicle;local m=self:mode();return self.Private~=nil and v~=nil and v.Phase=='Docked' and v.DockBusy~=true and (m=='Dock' or m=='Aquarium') and self.Context.NearHarbor==true
end
function U:passOffer()
 local s=self.PassState;local o=s and s.Offer;if not o or not o.PassId or o.Status=='Disabled' or not self:_passScope(s) then return nil end
 local q=self.PassQuote;local view=table.clone(o);view.PriceInRobux=if q and q.PassId==o.PassId and q.IsForSale then q.PriceInRobux else nil;view.QuoteReceived=q~=nil and q.PassId==o.PassId
 view.ServerCanPrompt=o.CanPrompt;view.CanPrompt=self:passHarbor() and o.CanPrompt and not o.Checking and not o.TrialActive and view.PriceInRobux~=nil;return view
end
function U:hasPasses()
 local o=self:passOffer();return self:passHarbor() and o~=nil and (o.Status=='Owned' or o.Status=='NotOwned' and o.ServerCanPrompt and (o.CanPrompt or not o.QuoteReceived))
end
function U:moneyChoiceValid()
 local c=self.MoneyChoice;local p=self.Private
 return p~=nil and type(c)=='table' and c.Generation==p.Generation and c.PlotId==p.PlotId and (c.Action=='Sell' or c.Action=='CollectIncome') and not self.Pending and self:canOwnerAction(c.Action,c.Payload)
end
function U:research(s,world,now)
 local accepted=Journal.acceptResearch(s,self,world,now,self.Research);if not accepted then return false end
 self.Research=accepted;return true
end
function U:worldEvent(s,world,now)
 local accepted=Journal.acceptEvent(s,self.SessionId,world,now,self.WorldEvent);if not accepted then return false end
 local prior=self.WorldEvent
 if accepted.EventId and s.ProgressOwner==self.UserId and self.Vehicle and s.ProgressGeneration==self.Vehicle.Generation then
  local ranks={Participating=1,Interrupted=2,Pending=3,Confirmed=4}
  local old=prior and prior.EventId==accepted.EventId and prior.ProgressGeneration==s.ProgressGeneration and prior.Progress
  accepted.ProgressGeneration=s.ProgressGeneration
  if ranks[old] and ranks[old]>(ranks[s.Progress] or 0) then accepted.Progress=old
  elseif ranks[s.Progress] then accepted.Progress=s.Progress end
 end
 self.WorldEvent=accepted;return true
end
function U:nearResearch(now)
 local r=self.Research;if not r or not r.NearSiteId or not finite(now)then return nil end
 local view=Journal.surveys(self,r,now);if not view or not view.Live then return nil end
 for _,d in ipairs(view.Rows)do if d.Id==r.NearSiteId and(d.Status=='Scan'or d.Status=='Hold')then return r.SitesById[d.Id]end end
 return nil
end
-- Public DTOs are copied/allowlisted; never retain private economy/storage on a visit.
function U.publicPlot(s)
 if type(s)~="table" or not (type(s.PlotId)=="string" or finite(s.PlotId)) then return nil end
 local row={PlotId=s.PlotId,OwnerUserId=if s.Occupied==true and finite(s.OwnerUserId) then s.OwnerUserId else nil,Generation=if finite(s.Generation) then s.Generation else nil,Revision=if finite(s.Revision) then s.Revision else nil,Prestige=if finite(s.Prestige) then s.Prestige else nil,VisibleVisitorTarget=if finite(s.VisibleVisitorTarget) then s.VisibleVisitorTarget else nil,Accreditation=if finite(s.Accreditation) then s.Accreditation else nil,AccreditationName=if type(s.AccreditationName)=="string" then safeString(s.AccreditationName,"",64) else nil,TrophyTitle=if type(s.TrophyTitle)=="string" then safeString(s.TrophyTitle,"",40) else nil,Occupied=s.Occupied==true,Loading=s.Loading==true,VisitorsPerMin=if finite(s.VisitorsPerMin) then s.VisitorsPerMin else nil,Name=safeString(s.Name or s.AquariumName,"Available plot",48),OwnerName=safeString(s.OwnerName or s.DisplayName,"Collector",32),Level=if finite(s.Level) then s.Level else nil,Position=s.Position}
 if type(s.Rooms)=="table" then row.Rooms={};for id,yes in pairs(s.Rooms)do if nonempty(id) and yes==true then row.Rooms[id]=true end end end
 if type(s.Tanks)=="table"then
  row.Tanks={}
  local function publicFish(v)return {SpeciesId=v.SpeciesId,SizeClass=v.SizeClass,Count=v.Count,SchoolSizes=v.SchoolSizes,Quality=v.Quality,Featured=v.Featured==true}end
  for id,v in pairs(s.Tanks)do if nonempty(id)and type(v)=="table"then
   local t={RoomId=v.RoomId,WaterType=v.WaterType,SizeClass=v.SizeClass,FishCount=v.FishCount,Capacity=v.Capacity,UsedUnits=v.UsedUnits}
   if type(v.Specimen)=="table"and v.Specimens==nil then t.Specimen=publicFish(v.Specimen)
   elseif v.Specimen==nil and type(v.Specimens)=="table"and #v.Specimens>=2 and #v.Specimens<=24 then
    local count=0;local ok=true;for k,x in pairs(v.Specimens)do count+=1;if type(k)~="number"or k%1~=0 or k<1 or k>#v.Specimens or type(x)~="table"then ok=false;break end end
    if ok and count==#v.Specimens then t.Specimens={};for i,x in ipairs(v.Specimens)do t.Specimens[i]=publicFish(x)end end
   end
   row.Tanks[id]=t
  end end
 end
 if type(s.Featured)=="table" then row.Featured={SpeciesId=s.Featured.SpeciesId,SizeClass=s.Featured.SizeClass,Rarity=s.Featured.Rarity,Name=s.Featured.Name} end
 return row
end
-- PlotRegistry increments Generation on release and reserve; activation
-- within the same generation may have profile Revision 0. A late empty
-- reservation or loading DTO cannot erase that already occupied slot.
local function publicAtLeast(row,prior)
 if not prior then return true end
 if finite(prior.Generation) then
  if not finite(row.Generation) or row.Generation<prior.Generation then return false end
  if row.Generation>prior.Generation then return true end
  if prior.Occupied and not row.Occupied then return false end
  if prior.OwnerUserId and (not row.OwnerUserId or row.OwnerUserId~=prior.OwnerUserId) then return false end
  if finite(prior.Revision) and (not finite(row.Revision) or row.Revision<prior.Revision) then return false end
 end
 return true
end
function U:plotList(list)
 if type(list)~="table" or not self.SessionId or (list.SessionId~=nil and list.SessionId~=self.SessionId) then return false end
 local byId,order={},{}
 for _,prior in ipairs(self.PublicPlots or {})do byId[prior.PlotId]=prior;table.insert(order,prior.PlotId)end
 local accepted=0
 for _,entry in ipairs(list)do
  local row=U.publicPlot(entry)
  if row and finite(row.Generation) and row.Generation>=0 and row.Generation%1==0 and finite(row.Revision) and row.Revision>=0 and row.Revision%1==0 and type(row.PlotId)=="string" and row.PlotId:match("^Plot0[1-6]$") then
   local prior=byId[row.PlotId]
   if publicAtLeast(row,prior) then if not prior then table.insert(order,row.PlotId)end;byId[row.PlotId]=row;accepted+=1 end
  end
 end
 if accepted==0 then return false end
 -- Canonical slot order is stable even if a partial packet arrives.
 table.sort(order);local rows={};for _,id in ipairs(order)do if #rows<plots then table.insert(rows,byId[id])end end
 self.PublicPlots=rows;return true
end
function U:viewPlot(dto)
 if dto==nil then self.ViewedPlot=nil;return true end
 local row=U.publicPlot(dto);if row==nil then return false end
 local prior=self.ViewedPlot;if prior and prior.PlotId==row.PlotId and not publicAtLeast(row,prior) then return false end
 for _,canonical in ipairs(self.PublicPlots or {})do if canonical.PlotId==row.PlotId and not publicAtLeast(row,canonical) then return false end end
 self.ViewedPlot=row;return true
end
local nextSteps={
 TooFar='Move closer and try again.',OutOfRange='Move closer and try again.',
 PodsFull='Pods full · Return home.',CargoFull='Cargo full · Return home.',
 CargoWeightFull='Weight limit reached · Return home.',ContainmentFull='No space · Return home.',
 IncompatibleWater='Choose a tank with matching water.',TankFull='Choose another tank or store a fish.',
 LargerTankRequired='Choose a bigger tank for this school.',InsufficientCoins='Collect income or review stored fish.',
 CaptureWindowExpired='Try a closer approach.',SkillFailed='Line up the next catch.',TimeExpired='Try a closer approach.',
 MerchantUnavailable='Wait for the dealer to appear.',DockBusy='Wait for unloading to finish.',
}
function U:attemptFeedback(attempt,why,now,character)
 local previous=self.Failure
 if previous and previous.Id==attempt and previous.Reason==why and previous.Actor==character and now<previous.Until then return false end
 self.Failure={Id=attempt,Reason=why,Actor=character,Until=now+4.5}
 return true,if self.Pending then 'Still saving · Retry only this request.' else nextSteps[why]
end
function U:receipt(ack)
 if type(ack)~="table" or not self.Pending or ack.RequestId~=self.Pending.RequestId or ack.Sequence~=self.Pending.Sequence then return false end
 if ack.Generation~=nil and ack.Generation~=self.Pending.Generation then return false end
 local pending=self.Pending
 local deciding=pending.Action=="ResolveCrash"
 local previous=self.PendingGuide or self:tutorial()
 if deciding and ack.Ok==true then
  local r=ack.Result;local payload=pending.Payload
  if type(r)~="table"or r.Action~="ResolveCrash"or r.Resolved~=true or r.EscrowId~=payload.EscrowId or r.Choice~=payload.Choice
   or (self.PendingCrashExpedition and r.ExpeditionId~=self.PendingCrashExpedition)then return false end
 end
 if type(ack.State)=="table" then self:profile(ack.State) end
 self.LastReceipt={Ok=ack.Ok==true,Reason=safeString(ack.Reason,if ack.Ok then "Confirmed" else "Unavailable",100),Result=ack.Result,Revision=ack.Revision,RequestId=ack.RequestId}
 local transient=({SavePending=true,ProfileBusy=true,SaveUnavailable=true,ProfileUnavailable=true,BudgetLow=true,Retry=true,RateLimited=true,LeaseLost=true,LeaseExpired=true,CrashSettlementPending=true})[ack.Reason]==true
 -- A differently delivered checkpoint may remove the offer before the exact
 -- decision reply arrives. A retry rejection is not proof the paid choice
 -- failed or succeeded. Keep the immutable original request available.
 local uncertainDecision=deciding and ack.Ok~=true and not self:crashOffer()
  and ({NoCrashRecovery=true,StaleCrashRecovery=true,StaleSequence=true,SequenceMismatch=true})[ack.Reason]==true
 if not transient and not uncertainDecision then self.Pending=nil;self.PendingCrashExpedition=nil;self.PendingGuide=nil end
 -- Replace the normal success title only for the exact accepted transition.
 local p=self.Private
 if previous and not self.Pending and ack.Ok==true and p and p.Generation==pending.Generation
  and p.Tutorial and not p.Tutorial.Skipped and type(ack.Result)=="table" and ack.Result.Action==pending.Action then
  if previous.Id=="Upgrade" and p.Tutorial.Completed then
   return true,"Your aquarium is growing!"
  end
  if pending.Action=="Exhibit" and (previous.Id=="Choose" or previous.Id=="Income" and previous.Target=="OwnAquarium") then
   local id=ack.Result.SpecimenId
   local fish=p.Specimens and p.Specimens[id]
   if fish and pending.Payload and id==pending.Payload.SpecimenId and fish.Location=="Exhibited"
    and fish.TankId==pending.Payload.TankId and fish.SpeciesId==ack.Result.SpeciesId then
    return true,"Your first fish is home!"
   end
  end
 end
 return true
end
function U:beginOwner(action,payload,requestId)
 local p=self.Private
 if not p or not nonempty(action) or not nonempty(requestId) or self.Pending or not finite(p.NextSequence) or not self:canOwnerAction(action,payload) then return nil end
 local cmd={Generation=p.Generation,Sequence=p.NextSequence,RequestId=requestId,Action=action,Payload=if type(payload)=="table" then payload else {}}
 self.PendingGuide=self:tutorial();self.Pending=cmd;self.PendingCrashExpedition=if action=="ResolveCrash"and type(p.CrashRecovery)=="table"then p.CrashRecovery.ExpeditionId else nil;return cmd
end
function U:retryOwner()return self.Pending end
function U.isCrash(v)
 return type(v)=="table" and (v.Phase=="Crash" or (v.Phase=="Recall" and v.LastRecovery=="Crash"))
end
function U:mode()
 local v=self.Vehicle;local c=self.Capture
 if U.isCrash(v) then return "Crash" end
 if v and v.Phase=="Docked" and (v.CrashRecoveryPending==true or (v.LastRecovery=="Crash" and v.DockBusy==true) or (self.Private and type(self.Private.CrashRecovery)=="table") or (self.Pending and self.Pending.Action=="ResolveCrash")) then return "Recovery" end
 if v and not terminal[v.Phase] then
  if (v.Phase=="Capture") or (c and activeCapture[c.Phase]) then return if c and c.Target and c.Target.SpeciesId=="MIREMAW" then "Boss" else "Capture" end
  local t=c and c.Target or (self.Selection and self.Selection.Target)
  if t and (t.State=="TELL" or t.State=="ACTIVE" or t.State=="RECOVERY" or t.Telegraph~=nil or (finite(t.Guard) and finite(t.GuardMax) and t.Guard<t.GuardMax)) then return "Combat" end
  return "Flight"
 end
 if self.ViewedPlot then return if self.Private and self.ViewedPlot.PlotId==self.Private.PlotId and self.ViewedPlot.Occupied==true and self.ViewedPlot.OwnerUserId==self.UserId and self.ViewedPlot.Generation==self.Private.Generation then "Aquarium" else "Visit" end
 return "Dock"
end
-- Never infer loss or price from the pre-crash HUD. The durable offer is
-- usable only when its escrow identity matches the current recovered carrier.
function U:crashOffer()
 local p,v=self.Private,self.Vehicle;local offer=p and p.CrashRecovery
 if not (v and v.Phase=="Docked" and v.CrashRecoveryPending==true and type(offer)=="table" and nonempty(offer.EscrowId) and offer.EscrowId==v.CrashRecoveryId and finite(offer.Count) and offer.Count>0 and offer.Count%1==0 and finite(offer.Cost) and offer.Cost>=0 and offer.Cost%1==0 and type(offer.CanAfford)=="boolean") then return nil end
 return offer
end
local aquariumActions={Exhibit=true,Store=true,Sell=true,CollectIncome=true,Feature=true,BuyTreat=true,UseTreat=true,RenameAquarium=true,FavouriteSpecimen=true}
function U:merchantForAction(action)return Merchant.RequiredMerchant(action)end
function U:setMerchantClock(now)if finite(now) then self.MerchantClock=now end end
function U:nearMerchant(id)
 local v=self.Vehicle;local near=self.Context.NearMerchantId;return Merchant.IsMerchant(id) and U.MerchantPanels[id]~=nil and near==id and self.Context.NearMerchantUnavailableId~=id and self.Private~=nil and v~=nil and v.Phase=='Docked' and v.DockBusy~=true and self:mode()~='Visit' and (not Merchant.RequiresOwnPlot(id) or self:mode()=='Aquarium' and self.Context.OwnPlot==true)
end
function U:merchantState(s,now)
 self:setMerchantClock(now);local p=self.Private
 if not p or type(s)~='table' or s.WorldSessionId~=self.SessionId or s.OwnerUserId~=self.UserId or s.Generation~=p.Generation or not nonempty(p.PlotId) or s.PlotId~=p.PlotId or not finite(s.Revision) or s.Revision%1~=0 or s.Revision<0 then return false end
 local id=s.ActiveMerchantId;if id~=nil and (not U.MerchantPanels[id] or s.NearMerchantId~=id or not finite(s.MerchantExpiresAt)) then return false end
 if self.MerchantRevision~=nil and s.Revision<=self.MerchantRevision then
  local old=self.Merchant;if s.Revision~=self.MerchantRevision or not old or old.ActiveMerchantId~=id or old.NearMerchantId~=s.NearMerchantId or old.MerchantExpiresAt~=s.MerchantExpiresAt then return false end;if s.Accepted==true and old.Accepted==nil then self.Merchant=s;return true end;return old.Accepted==s.Accepted
 end
 self.MerchantRevision=s.Revision;self.Merchant=s;return true
end
function U:merchantValid(id)
 local m=self.Merchant;local p=self.Private;return self:nearMerchant(id) and m~=nil and p~=nil and m.Generation==p.Generation and m.PlotId==p.PlotId and m.WorldSessionId==self.SessionId and m.ActiveMerchantId==id and m.NearMerchantId==id and finite(m.MerchantExpiresAt) and finite(self.MerchantClock) and self.MerchantClock<m.MerchantExpiresAt
end
function U:merchantPanel(panel)
 for id,k in pairs(U.MerchantPanels)do if panel==k then return id end end
 if panel=='Expansion' then return 'AquariumContractor'end
 if panel=='Purchase' then local d=self.Merchant;return if d and (d.ActiveMerchantId=='FrameDealer' or d.ActiveMerchantId=='AquariumContractor') then d.ActiveMerchantId else false end
 return nil
end
function U:merchantPanelValid(panel)local id=self:merchantPanel(panel);return id==nil or id~=false and self:merchantValid(id)end
function U:canOwnerAction(action,payload)
 if self.Private==nil or self.Private.OwnerUserId~=self.UserId or self.SessionId==nil then return false end
 local mode=self:mode()
 if action=="ResolveCrash" then
  local offer=self:crashOffer();if mode~="Recovery" or not offer or type(payload)~="table" or payload.EscrowId~=offer.EscrowId then return false end
  return payload.Choice=="Leave" or (payload.Choice=="Recover" and offer.CanAfford==true and finite(self.Private.Coins) and self.Private.Coins>=offer.Cost)
 end
 if mode=="Crash" or mode=="Recovery" then return false end
 -- Fixed equipment is never bought, swapped or removed through a fresh
 -- owner action. Existing immutable retryOwner receipts are not affected.
 if action=='BuyWeapon'or action=='EquipWeapon'or action=='RemoveWeapon'then return false end
 local aqu=self.Private.Aquarium;local granular=aqu and aqu.Construction~=nil
 if granular and (action=='BuyRoom'or action=='BuyTank'or action=='RemoveTank')then return false end
 if action=='BuyConstructionPiece'then
  local view=granular and aqu.ConstructionView
  if type(payload)~='table'or type(payload.PieceId)~='string'or #payload.PieceId>100 or type(view)~='table'or view.NativeReady~=true or type(view.Next)~='table'or not self:merchantValid('AquariumContractor')then return false end
  for k in pairs(payload)do if k~='PieceId'and k~='WaterType'then return false end end
  for _,row in ipairs(view.Next)do if type(row)=='table'and row.PieceId==payload.PieceId then
   if not finite(row.Cost)or row.Cost<=0 then return false end
   if row.Currency=='Coins'and(not finite(self.Private.Coins)or self.Private.Coins<row.Cost)then return false end
   if row.Currency~='Coins'and row.Currency~='ApexConstructionCredit'then return false end
   if row.WaterChoiceRequired==true then return payload.WaterType=='Freshwater'or payload.WaterType=='Saltwater'end
   return row.CanBuy==true and payload.WaterType==nil
  end end;return false
 end
 if action=='UpgradeWeapon'then
  local g=self.Private.Gear;local item=type(payload)=='table'and type(g)=='table'and g.FixedLoadout==true and type(g.Inventory)=='table'and g.Inventory[payload.ItemId]
  if type(item)~='table'or item.ItemId~=payload.ItemId or item.Assigned~=true or item.Archived==true or item.Upgradeable~=true then return false end
  local frame,slot=item.EquippedFrameId,item.EquippedSlot
  if type(frame)~='string'or(slot~=1 and slot~=2)or type(g.Loadouts)~='table'or type(g.FixedLoadouts)~='table'then return false end
  local load,fixed=g.Loadouts[frame],g.FixedLoadouts[frame];local key='Slot'..slot
  if type(load)~='table'or type(fixed)~='table'or load[key]~=item.ItemId or fixed[key]~=item.WeaponId or load.Slot1==load.Slot2 then return false end
  return self:merchantValid('GearDealer')
 end
 local merchant=Merchant.RequiredMerchant(action);if merchant then return self:merchantValid(merchant)end
 if aquariumActions[action] then
  if mode~="Aquarium" or self.Context.OwnPlot~=true then return false end
  if action=="CollectIncome" then return self.Context.NearRegister==true or (granular and self:merchantValid("AquariumContractor")) end
  if action=="Exhibit" then return type(payload)=="table" and self.Context.NearTankId~=nil and payload.TankId==self.Context.NearTankId end
  if action=="Store" or action=="Feature" or action=="UseTreat" then local specimen=type(payload)=="table" and self.Private.Specimens and self.Private.Specimens[payload.SpecimenId];return specimen~=nil and self.Context.NearTankId~=nil and specimen.TankId==self.Context.NearTankId end
  return true
 end
 if action=="ClaimQuest" or action=="ClaimDailyReward" or action=="SkipTutorial" or action=="UpdatePreferences" or action=="RemapControl" or action=="ResetControls" then return true end
 return false
end
-- Only the current accepted expedition's reusable, earned ordinary recipes
-- can populate a bait selector. No client inference from fish identity,
-- inventory, payment, luck, or a hidden target is permitted.
U.LureSpeciesOrder={'PEBBLEFIN','DARTFIN','BRISTLEBACK','NEEDLEFIN','ANCHORJAW','GLOWGILL'}
function U:lureState(now)
 local v,c=self.Vehicle,self.Capture
 if not v or not c or v.Phase~='Flight' or c.Phase~='IDLE' or c.Saving==true or type(c.Hold)=='table' or not nonempty(v.ExpeditionId) or c.SessionId~=v.ExpeditionId or c.ExpeditionId~=v.ExpeditionId or type(c.LureRecipes)~='table' or not finite(c.LureReadyAt) or c.LureReadyAt<0 or not finite(c.ServerTime) then return nil end
 local recipes={};local unlocked={};for _,id in ipairs(U.LureSpeciesOrder)do if c.LureRecipes[id]==true then unlocked[id]=true;table.insert(recipes,id)end end
 if #recipes==0 then return nil end
 local at=if finite(now) then math.max(now,c.ServerTime) else c.ServerTime;local active=nil;local d=c.Lure
 if d~=nil then
  if type(d)~='table' or not nonempty(d.Id) or not unlocked[d.SpeciesId] or d.OwnerUserId~=self.UserId or d.WorldSessionId~=self.SessionId or d.Generation~=v.Generation or d.VehicleId~=v.VehicleId or d.ExpeditionId~=v.ExpeditionId or typeof(d.Position)~='Vector3' or not finite(d.Position.X) or not finite(d.Position.Y) or not finite(d.Position.Z) or not finite(d.StartedAt) or not finite(d.EndsAt) or d.StartedAt>c.ServerTime or d.EndsAt<=d.StartedAt or d.EndsAt-d.StartedAt>120 or c.LureReadyAt<d.EndsAt then return nil end
  if d.EndsAt>at then active={Id=d.Id,SpeciesId=d.SpeciesId,StartedAt=d.StartedAt,EndsAt=d.EndsAt,Remaining=math.max(0,d.EndsAt-at)}end
 end
 return {Recipes=recipes,Unlocked=unlocked,Total=#U.LureSpeciesOrder,ReadyAt=c.LureReadyAt,Remaining=math.max(0,c.LureReadyAt-at),Active=active,LastLureId=if d then d.Id else nil,CanDeploy=active==nil and at>=c.LureReadyAt,SessionId=v.ExpeditionId,Generation=v.Generation,VehicleId=v.VehicleId}
end
function U:lureWaterMatches(id)local def=self.Catalog and self.Catalog.Species and self.Catalog.Species[id];local water=def and def.Water;local v=self.Vehicle;return not water or v and v.WaterType==water end
function U:canDeployLure(id,now)local state=self:lureState(now);return state~=nil and state.Unlocked[id]==true and state.CanDeploy==true and self:lureWaterMatches(id)==true end
function U:mapAvailable()
 local v=self.Vehicle;local c=self.Capture
 return v~=nil and (v.Phase=='Docked' or v.Phase=='Flight' or v.Phase=='Capture') and self:mode()~='Recovery'
  and not (c and (c.Phase=='TETHER' or c.Phase=='CHALLENGE' or c.Phase=='AIM' and c.WindowActive==true or c.Phase=='DEPLOY' or c.Phase=='RETRIEVING' or type(c.Hold)=='table'))
end
function U:open(panel)
 if panel==nil then self.Panel=nil;return true end
 local modes=self:mode();if modes=="Crash" or modes=="Recovery" then return false end;if (panel=="Quests"or panel=="Research"or panel=="Events"or panel=="DailyRewards")and not Journal.canOpen(self)then return false end;local allow={Map=true,Index=true,Quests=true,Events=true,Rewards=true,Settings=true,Plots=true,Status=true,Passes=true,MoneyChoice=true,Bait=true,Research=true,DailyRewards=true,Inventory=true,Hangar=true,FrameEngineer=true,Utility=true,Gear=true,Merchants=true,Expansion=true,Purchase=true,Build=true,Animals=true,Supplies=true,Manage=true}
 if not allow[panel] or panel=="Map" and not self:mapAvailable() or panel=="Passes" and not self:hasPasses() or panel=="MoneyChoice" and not self:moneyChoiceValid() or panel=="Bait" and not self:lureState() then return false end
 if not self:merchantPanelValid(panel) then return false end
 if (panel=="Expansion" or panel=="Build" or panel=="Animals" or panel=="Supplies" or panel=="Manage") and modes~="Aquarium" then return false end
 self.Panel=panel;return true
end
function U:cycleFrame(delta)
 local index=table.find(U.FrameOrder,self.SelectedFrame) or 1
 self.SelectedFrame=U.FrameOrder[((index-1+(if delta<0 then -1 else 1))%#U.FrameOrder)+1];self.SelectedSlot=1;return self.SelectedFrame
end
function U:controlSlot(slot)
 if slot~=1 and slot~=2 then return nil end
 local w=self.Weapon;if not w or type(w.Slots)~="table"then return nil end
 for _,entry in pairs(w.Slots)do if type(entry)=="table"and entry.Slot==slot and nonempty(entry.ItemId)and table.find(U.WeaponOrder,entry.WeaponId)then return entry end end
 return nil
end
-- The capture adapter stamps this read-only projection only from an exact
-- same-expedition accepted snapshot and the actual local carrier. A raw old
-- composite or stale/mismatched scope cannot advertise any available tool.
function U:actionScope(now)
 local v,c=self.Vehicle,self.Capture;local scope=c and c.ActionScope
 if self.Panel or not v or not c or type(scope)~="table"or not finite(now)or not finite(c.ServerTime)or now-c.ServerTime>.75 or now-c.ServerTime<-.20
  or not (v.Phase=="Flight"or v.Phase=="Capture")or v.CrashRecoveryPending==true or c.Saving==true
  or not finite(v.Hull)or v.Hull<=0 or not nonempty(v.ExpeditionId)or not nonempty(v.VehicleId)
  or v.OwnerUserId~=self.UserId or scope.OwnerUserId~=self.UserId or scope.WorldSessionId~=self.SessionId or v.WorldSessionId~=self.SessionId
  or scope.VehicleId~=v.VehicleId or scope.Generation~=v.Generation or scope.ExpeditionId~=v.ExpeditionId or scope.FrameId~=v.FrameId
  or not finite(v.Generation)or v.Generation<1 or v.Generation%1~=0 or c.SessionId~=v.ExpeditionId or c.ExpeditionId~=v.ExpeditionId then return nil end
 return c,v
end
local function exactManualTarget(self,c)
 local selection=self.Selection;local target=if c.Phase=="AIM"then c.Target else selection and selection.Target
 if c.ManualTargetVisible~=true or type(target)~="table"or not nonempty(target.Id)or target.Claimed==true
  or not selection or not selection.Target or selection.Target.Id~=target.Id then return nil end
 return target
end
-- Independent large Attack control, not a second targeting or action owner.
-- An installed real slot may be presented disabled with its exact reason;
-- absent/unknown gear never creates a fake weapon/fuel/cooldown. Arc uses
-- the same existing controller-owned hold/release lease as keyboard/gamepad.
function U:attackPresentation(now,requestedSlot)
 local c,v=self:actionScope(now)
 if not c or type(c.Hold)=="table"or not(c.Phase=="IDLE"and v.Phase=="Flight"or c.Phase=="AIM"and v.Phase=="Capture")then return nil end
 -- A deliberate left/right physical activation names exactly one slot.
 -- Only the general Attack control may fall back to the equipped slot;
 -- an empty or invalid explicit slot never fires the other gadget.
 local slot
 if requestedSlot~=nil then slot=self:controlSlot(requestedSlot)
 else slot=self:controlSlot(self.SelectedWeaponSlot)or self:controlSlot(1)or self:controlSlot(2)end
 if not slot then return nil end
 local target=exactManualTarget(self,c)
 local arc=slot.WeaponId=="ArcLance";local intent=if arc then "Hold"else "Tap"
 local phase=if gadgetPhases[slot.Phase]then slot.Phase else nil
 local readyAt=if finite(slot.ReadyAt)and slot.ReadyAt>=0 then slot.ReadyAt else nil
 local remaining=readyAt and math.max(0,readyAt-now)or nil
 local ready=phase=="Ready"and readyAt~=nil and now>=readyAt
 local channel=arc and phase=="Channel"and target~=nil and slot.TargetId==target.Id
 local expires=c.Phase=="AIM"and finite(c.CaptureDeadline)and now>=c.CaptureDeadline
 local actualIntent=slot.Intent==intent
 local enabled=target~=nil and slot.CanUseSelected==true and actualIntent and not expires and(ready or channel)
 local reason=if expires then "CaptureWindowExpired"elseif not target then "SelectTargetFirst"elseif slot.CanUseSelected~=true then slot.ContextReason or "TargetNotVisible"elseif not actualIntent or not phase or not readyAt then "GearUnavailable"elseif not(ready or channel)then slot.Reason or "Cooling"else "Control gear ready"
 local heat=if finite(slot.Heat)and slot.Heat>=0 and slot.Heat<=1 then slot.Heat else nil
 local burst=if slot.WeaponId=="BubbleRepeater"and finite(slot.BurstRemaining)and slot.BurstRemaining%1==0 and slot.BurstRemaining>=0 and slot.BurstRemaining<=3 then slot.BurstRemaining else nil
 return {Label=if arc then "HOLD ARC"else "ATTACK",Action="Capture:Control",TargetId=target and target.Id,Slot=slot.Slot,WeaponId=slot.WeaponId,
  Enabled=enabled==true,Reason=reason,Intent=intent,Phase=phase,ReadyAt=readyAt,Remaining=remaining,Heat=heat,BurstRemaining=burst}
end
function U:controlAction(target,now)
 if not target or not nonempty(target.Id)then return nil end
 local attack=self:attackPresentation(now)
 if attack and attack.TargetId==target.Id then return attack end
 return nil
end
local function validVolume(volume)
 local function vec(v)return typeof(v)=="Vector3"and finite(v.X)and finite(v.Y)and finite(v.Z)end
 return type(volume)=="table"and volume.Kind=="Ellipsoid"and typeof(volume.Pose)=="CFrame"and vec(volume.Pose.Position)and vec(volume.Center)and vec(volume.Radius)
  and volume.Radius.X>0 and volume.Radius.Y>0 and volume.Radius.Z>0 and finite(volume.Reach)and volume.Reach>0
end
-- The independent Capture action is contextual: an actual manual visible
-- target, exact local reach/one-specimen capacity precheck and accepted
-- guard/recovery eligibility to enter; actual AIM state and server-approved
-- volume/window to attempt close. Server still decides true closure + skill.
function U:capturePresentation(now)
 local c,v=self:actionScope(now)
 if not c or type(c.Hold)=="table"then return nil end
 local target=exactManualTarget(self,c)
 if not target or target.CaptureCooldownUntil and finite(target.CaptureCooldownUntil)and target.CaptureCooldownUntil>now then return nil end
 if target.SpeciesId=="GLOWGILL"and v.SearchLightBright==true then return nil end
 if c.Phase=="IDLE"and v.Phase=="Flight"then
  if not self.Selection.CanEnter or self.Selection.CanCatchNow~=true then return nil end
  return {Label="CAPTURE",Action="Capture:Enter",Enabled=true,TargetId=target.Id,Reason="Line up capture tool"}
 elseif c.Phase=="AIM"and v.Phase=="Capture"and c.CaptureEnabled==true and validVolume(c.Volume)then
  if target.SpeciesId=="MIREMAW"then
   if v.FrameId~="KRAKEN-04"or(c.BossMode~="Tether"and c.BossMode~="Containment")then return nil end
  elseif c.WindowActive~=true or not finite(c.CaptureDeadline)or now>=c.CaptureDeadline then return nil end
  return {Label=if c.BossMode=="Containment"then "CONTAIN"elseif c.BossMode=="Tether"then "TETHER"elseif v.FrameId=="TORTOISE-03"then "NET"else "GRAB",
   Action="Capture:Grab",Enabled=true,TargetId=target.Id,Reason=c.Reason}
 end
 return nil
end
function U:sonarPresentation(now)
 local c,v=self:actionScope(now)
 if not c or c.Phase~="IDLE"or v.Phase~="Flight"or type(c.Hold)=="table"or c.SensorAvailable~=true
  or typeof(v.Position)~="Vector3"or not finite(v.Position.Y)or v.Position.Y>=0 or(v.WaterType~="Freshwater"and v.WaterType~="Saltwater")
  or not finite(c.SonarReadyAt)or c.SonarReadyAt<0 then return nil end
 local remaining=math.max(0,c.SonarReadyAt-now)
 return {Label="SCAN",Action="Capture:Sonar",Enabled=remaining<=0,ReadyAt=c.SonarReadyAt,Remaining=remaining,Reason=if remaining>0 then "SonarCooling"else "Scan nearby signals"}
end
function U:abilityPresentation(now)
 local c,v=self:actionScope(now)
 if not c or c.Phase=="CHALLENGE"or c.Phase=="DEPLOY"or c.Phase=="RETRIEVING"or c.Phase=="MISSED"
  or not frameAbilities[v.FrameId]or frameAbilities[v.FrameId]~=v.Ability or (v.FrameId~="KRAKEN-04"and v.Phase~="Capture")
  or not finite(v.AbilityReadyAt)or v.AbilityReadyAt<0 or not finite(v.AbilityEndsAt)or v.AbilityEndsAt<0 or type(v.AbilityReady)~="boolean"then return nil end
 local active=if v.ActiveAbility==v.Ability and now<v.AbilityEndsAt then v.Ability else nil
 return {Label=v.Ability,Action="UseAbility",Ability=v.Ability,ActiveAbility=active,ReadyAt=v.AbilityReadyAt,EndsAt=v.AbilityEndsAt,
  Remaining=math.max(0,v.AbilityReadyAt-now),ActiveRemaining=if active then math.max(0,v.AbilityEndsAt-now)else 0,
  Enabled=v.AbilityReady==true and now>=v.AbilityReadyAt and active==nil}
end
function U.compactCoinGoal(t)
 local gap=t.CoinsNeeded
 if finite(gap) and gap>=1 and gap<=9999 and gap%1==0 then return U.coins(gap).." TO GO" end
 return "EARN COINS"
end
function U.contractorObjective(t)
 return t~=nil and (t.Id=="Choose" or t.Id=="Income") and t.Target=="OwnAquariumContractor"
end
-- Project only confirmed owner quotes. Never mutate the replicated tutorial.
local function buildGap(p)
 local plan=p.Aquarium and p.Aquarium.ConstructionView
 if not plan or not plan.PrivateStarter or plan.PublicStarter or not finite(p.Coins) then return nil end
 local least=nil
 for _,piece in ipairs(plan.Next or {})do
  if piece.CanBuy then return nil end
  if piece.Currency=='Coins' and finite(piece.Cost) then least=math.min(least or piece.Cost,piece.Cost) end
 end
 return if least and least>p.Coins then least-p.Coins else nil
end
function U:earningChoice(t)
 local p=self.Private
 if not p or not t or (t.Id~='Income' and t.Id~='Upgrade') then return t end
 if t.Id=='Income' and U.contractorObjective(t) then
  local gap=buildGap(p)
  if gap then
   local choice=table.clone(t)
   choice.Title=if (p.PodCount or 0)>0 then 'Return home' else 'Catch another fish'
   choice.Target='BoardingPoint';choice.CoinsNeeded=gap;choice.BuildFunds=true
   return choice
  end
 end
 if t.NoOffer then
  local choice=table.clone(t);choice.Explore=true;choice.Title='Explore';return choice
 end
 local income=t.Id=='Income' and t.Target=='OwnRegister'
 local gap=t.CoinsNeeded
 if t.Offer and finite(t.Offer.Cost) and finite(p.Coins) then gap=t.Offer.Cost-p.Coins end
 if not income and not (t.Id=='Upgrade' and finite(gap) and gap>0) then return t end
 local a=p.Aquarium or {}
 local quote=a.CollectPreviewCoins
 if not finite(quote) then quote=if p.MoneyBenefit then 0 else a.UnclaimedCoins end
 if p.MoneyBenefit and (p.MoneyBenefit.Checking or not p.MoneyBenefit.Multiplier) then quote=0 end
 if (a.UnclaimedCoins or 0)<=0 then quote=0 end
 local out=table.clone(t)
 local v=self.Vehicle
 if (p.PodCount or 0)>0 or (self.Capture and (self.Capture.PodCount or 0)>0) then
  out.Target='BoardingPoint';out.Title=if v and v.Phase=='Docked' then 'Unload pods' else 'Return home'
 elseif finite(quote) and quote>0 and (income or quote>=gap) then
  out.Target='OwnRegister';out.Title='Collect coins'
 elseif income then
  out.Explore=true;out.Title='Explore while you earn'
 else
  out.Target='BoardingPoint';out.CoinsNeeded=gap
  out.Title=U.exactCoins(gap)..' coins'..' to go'
 end
 return out
end
function U:tutorial()
 local p=self.Private;local t=p and p.Tutorial
 return if type(t)=="table" and t.Completed~=true and t.Skipped~=true and nonempty(t.Id) then self:earningChoice(t) else nil
end
-- Objective intent is separate from the nearest physical interaction.
-- A docked reconnect temporarily changes the route, never the saved step.
function U:dockObjective()
 local t,v=self:tutorial(),self.Vehicle
 if not t or not v or v.Phase~="Docked" then return nil end
 local mode=self:mode()
 local available=not self.Panel and mode~="Visit" and mode~="Crash" and mode~="Recovery"
  and not v.DockBusy and not self.Context.ActorUnavailable
 if U.contractorObjective(t) then
  local id="AquariumContractor"
  return {Action=if self:nearMerchant(id) then "Merchant:Open" else "Guide:Merchant",
   TargetId=id,Label=string.upper(t.Title or "Build your tank"),Compact="BUILD",
   Enabled=available and self.Context.NearMerchantUnavailableId~=id and not self.Context.ContractorMissing}
 end
 if t.Id=="Board" or t.Id=="Move" or t.Id=="Sonar" or t.Id=="Capture" then
  local reason=v.BoardReason
  return {Action=if v.CanBoard then "Board" else "Guide:Board",TargetId="BoardingPoint",
   Label="BOARD YOUR SUB",Compact="BOARD SUB",Enabled=available and (v.CanBoard==true or
    (reason~="EquippedVisualUnavailable" and reason~="SubmarineUnavailable" and reason~="FrameUnavailable"
     and reason~="AdmissionUnavailable" and reason~="DockBusy"))}
 end
 return nil
end
function U:firstCompatibleTank(catalog)
 local p=self.Private;local a=p and p.Aquarium
 if not a or not catalog or type(catalog.Compatible)~="function" then return nil end
 local ids={};for id in pairs(a.Tanks or {})do table.insert(ids,id)end;table.sort(ids)
 local specimens=U.specimens(p)
 for _,id in ipairs(ids)do local tank=a.Tanks[id]
  for _,item in ipairs(specimens)do
   local original=p.Specimens[item.Id]
   if item.Location=="Stored"and original and catalog.Occupancy and catalog.Occupancy.CanAccept(id,tank,p.Specimens,original,catalog)then return id,item.Id end
  end
 end
 return nil
end
local function uiGuide(widget,text)return {Kind="UI",Widget=widget,Text=text}end
local function worldGuide(target,text,id,position)return {Kind="World",Target=target,Text=text,TargetId=id,Position=position}end
-- Exactly one FTUE cue, selected exclusively from authoritative profile and
-- vehicle/capture/physical context. A guide never selects/captures or awards.
function U:guidance(input,now,catalog,touchSteer)
 local t=self:tutorial();local v=self.Vehicle;local p=self.Private;local c=self.Capture;local mode=self:mode();local ctx=self.Context
 if not t or not v or self.Panel or mode=="Visit" or mode=="Crash" or mode=="Recovery" or v.Phase=="Recall" or v.Phase=="Docking" then return nil end
 local step=t.Id;local earnAgain=(step=="Income" or step=="Upgrade") and t.Target=="BoardingPoint";local exhibitAgain=step=="Income" and t.Target=="OwnAquarium";if c and type(c.Hold)=="table" then return nil end;local a=self:primary(now);local key=if input=="Touch" then "TAP" elseif input=="Gamepad" then "PRESS A" else "CLICK";local bindings=p and p.ControlBindings or {};local function press(action,fallback)return "PRESS "..string.upper(bindings[action] or fallback)end;local southpaw=p and p.Preferences and p.Preferences.GamepadPreset=="Southpaw"
  local function directGadget(a)
  local slot=a.Slot
  if slot~=1 and slot~=2 then return nil end
  local widget=if slot==1 then "Weapon1"else "Weapon2"
  if input=="Touch"then return uiGuide(widget,if a.Intent=="Hold"then "HOLD"else "TAP")end
  local action=if slot==1 then "GadgetLeft"else "GadgetRight";local fallback=if slot==1 then "J"else "K"
  return uiGuide(widget,(if a.Intent=="Hold"then "HOLD "else "PRESS ")..string.upper(bindings[action] or fallback))
 end
 if (step=="Upgrade" or t.BuildFunds) and earnAgain and mode=="Aquarium" and ctx.OwnPlot and v.Phase=="Docked"
  and not v.DockBusy and not self.Pending and (p.PodCount or 0)==0 and self.ReviewCandidate and self.ReviewCandidate~=self.ReviewedFish then
  local cue=uiGuide("Objective","REVIEW FISH")
  cue.ReviewId=self.ReviewCandidate
  return cue
 end
 if t.Explore then return if v.Phase=="Docked" then uiGuide("Objective","EXPLORE") else nil end
 local goal=self:dockObjective()
 if goal then
  if not goal.Enabled then return nil end
  if goal.Action=="Guide:Merchant" then return worldGuide("Merchant","TALK TO CONTRACTOR",goal.TargetId) end
  if goal.Action=="Guide:Board" then return worldGuide("Board","WALK TO YOUR SUB") end
  if a.Action~=goal.Action then return uiGuide("Objective",key) end
  return uiGuide("Primary",if input=="Keyboard" then press("Ability","F") else key)
 elseif earnAgain and v.Phase=="Docked" then
  if v.CanBoard then return uiGuide("Primary",if input=="Keyboard" then press("Ability","F") else key) end
  if v.BoardReason=="EquippedVisualUnavailable"then return nil end
  if v.BoardReason=="SubmarineUnavailable"or v.BoardReason=="FrameUnavailable"or v.BoardReason=="AdmissionUnavailable"or v.BoardReason=="DockBusy"then return nil end
  return worldGuide("Board","WALK TO YOUR SUB")
 elseif step=="Move" and v.Phase=="Flight" then
  if input=="Touch" then return uiGuide("LeftStick","MOVE") end
  return worldGuide("Move",if input=="Gamepad" then (if southpaw then "RIGHT STICK" else "LEFT STICK") else press("Forward","W"))
 elseif step=="Sonar" and v.Phase=="Flight" then
  local sonar=self:sonarPresentation(now);if sonar and sonar.Enabled then return uiGuide(if a.Action=="Capture:Sonar" and input~="Touch"then "Primary"else "Sonar",if input=="Keyboard"then press("Sonar","R")elseif input=="Gamepad"then "D-PAD UP"else "TAP SCAN")end
 elseif (step=="Capture" or earnAgain) and (v.Phase=="Flight" or v.Phase=="Capture") and c then
  if earnAgain and v.Phase=="Flight" and ((c.PodCount or 0)>0 or (p.PodCount or 0)>0) then if v.CanDock then return uiGuide("Primary",if input=="Keyboard" then press("Ability","F") else key)end;return worldGuide("Home","RETURN HOME")end
  if c.Phase=='CHALLENGE' then
   local d=U.challengeView(c,now);if d and d.CanHold then return uiGuide('Primary',if input=='Gamepad' then 'HOLD R2' elseif input=='Keyboard' then 'HOLD LMB' else 'HOLD')end;return nil
  end
  if c.Phase=="AIM" then
   -- Tutorial only: demonstrate the actual tool controls when lining up,
   -- without exposing the fish identity, rarity or capture deadline.
   if c.Reason=="WindowClosing" or (finite(c.CaptureDeadline) and now>=c.CaptureDeadline) then return nil end
   if a.Enabled then
    if (input=="Keyboard"or input=="Touch")and a.Action=="Capture:Control"then return directGadget(a)end
    return uiGuide(if input=="Touch"and a.Action=="Capture:Grab"then "Capture"else "Primary",if a.Action=="Capture:Control"then "USE CONTROL"elseif input=="Keyboard"then (if a.Action=="Capture:Grab"then press("CaptureToggle","Q")elseif a.Action=="SearchLight"then press("SearchLight","L")else "CLICK")elseif input=="Gamepad"then "PRESS A"else "TAP")
   end
   local target=c.Target
   if a.Action=="Capture:Grab"and self:actionScope(now)and c.ManualTargetVisible==true and type(target)=="table"and nonempty(target.Id)and target.Claimed~=true and c.Reason~="CargoWeightFull"and c.Reason~="CargoFull"and c.Reason~="PodsFull"and c.Reason~="ContainmentFull"then
    if input=="Touch" then return uiGuide(if touchSteer then "AimToggle" else "RightStick",if touchSteer then "SWITCH TO AIM" else "LINE UP NET")end
    return worldGuide("Creature","LINE UP NET",target.Id)
   end
   return nil
  end
  if c.Phase~="IDLE" then return nil end
  local selected=self.Selection
  local cap=self:capturePresentation(now);local attack=self:attackPresentation(now)
  if cap and cap.Enabled then return uiGuide(if input=="Touch"then "Capture"else "Primary",if input=="Keyboard"then press("CaptureToggle","Q")elseif input=="Gamepad"then "PRESS Y"else "TAP")end
  if attack and attack.Enabled then if input=="Keyboard"or input=="Touch"then return directGadget(attack)end;return uiGuide("Primary","USE CONTROL")end
  if selected and selected.Target and c.ManualTargetVisible==true and self:actionScope(now)and nonempty(selected.Target.Id)then
   return worldGuide("Creature","SWIM CLOSER",selected.Target.Id)
  end
  local scan=self:sonarPresentation(now)
  if scan and scan.Enabled then return uiGuide(if input=="Touch"then "Sonar"else "Primary",if input=="Keyboard"then press("Sonar","R")elseif input=="Gamepad"then "D-PAD UP"else "TAP SCAN")end
  -- Unselected/occluded registry entries are NOT world targets. General
  -- sailing/look-around guidance only, without an exact fish coordinate.
  return if input=="Touch"then uiGuide("RightStick","LOOK FOR FISH")else worldGuide("Move","LOOK FOR FISH")
 elseif step=="Return" and v.Phase=="Flight" then
  if v.CanDock then return uiGuide("Primary",if input=="Keyboard" then press("Ability","F") else key)end
  return worldGuide("Home","RETURN HOME")
 elseif (step=="Choose" or exhibitAgain) and v.Phase=="Docked" then
  if mode~="Aquarium" then return worldGuide("OwnAquarium","YOUR AQUARIUM")end
  local tankId=self:firstCompatibleTank(catalog)
  if tankId and ctx.NearTankId==tankId then return uiGuide("Primary",if input=="Keyboard" then press("Ability","F") else key)end
  if tankId then return worldGuide("Tank","PUT FISH IN TANK",tankId)end
  return uiGuide("Animals","OPEN ANIMALS")
 elseif (step=="Income" or step=="Upgrade" and t.Target=="OwnRegister") and v.Phase=="Docked" then
  local waiting=p and p.Aquarium and p.Aquarium.UnclaimedCoins
  if finite(waiting) and waiting>0 then if mode=="Aquarium" and ctx.NearRegister then return uiGuide("Primary",if input=="Keyboard" then press("Ability","F") else key)end;return worldGuide("Register","COLLECT COINS")end
 elseif step=="Upgrade" and v.Phase=="Docked" and p then
  local merchant=if t.Target=='OwnAquariumContractor' or t.Target=='OwnBuildTerminal' then 'AquariumContractor' elseif t.Target=='UtilityDealer' or t.Target=='GarageButton' or t.Target=='ServicesPoint' then 'UtilityDealer' elseif t.Target=='FrameEngineer' then 'FrameEngineer' else nil
  if merchant then if self:nearMerchant(merchant) then return uiGuide('Primary',if input=='Keyboard' then press('Ability','F') else key)end;return worldGuide('Merchant',if merchant=='AquariumContractor' then 'FIND CONTRACTOR' elseif merchant=='FrameEngineer' then 'FIND ENGINEER' else 'FIND MODULE DEALER',merchant)end

 end
 return nil
end
function U:primary(now)
 local mode=self:mode();local v=self.Vehicle;local c=self.Capture;local p=self.Private;local tutorial=self:tutorial();local step=tutorial and tutorial.Id;local targetHint=tutorial and tutorial.Target;local earnAgain=(step=="Income" or step=="Upgrade") and targetHint=="BoardingPoint";local exhibitAgain=step=="Income" and targetHint=="OwnAquarium"
 if self.Panel or mode=="Crash" or mode=="Recovery" then return {Label="",Enabled=false} end
 if mode=="Visit" then return {Label="MY AQUARIUM",Action="VisitHome",Enabled=p~=nil} end
 local ctx=self.Context;local near=ctx.NearMerchantId
 local upgradeMerchant=if targetHint=='OwnAquariumContractor' or targetHint=='OwnBuildTerminal' then 'AquariumContractor' elseif targetHint=='UtilityDealer' or targetHint=='GarageButton' or targetHint=='ServicesPoint' then 'UtilityDealer' elseif targetHint=='FrameEngineer' then 'FrameEngineer' else nil
 local unavailable=ctx.NearMerchantUnavailableId;local focusTutorial=not upgradeMerchant and (((step=='Board' or step=='Move' or step=='Sonar' or step=='Capture' or earnAgain) and v and v.CanBoard==true) or ((step=='Choose' or exhibitAgain) and ctx.NearTankId~=nil) or ((step=='Income' or step=='Upgrade' and targetHint=='OwnRegister') and ctx.NearRegister==true))
 if near and self:nearMerchant(near) and not focusTutorial then return {Label='TALK · '..string.upper(U.MerchantNames[near]),Action='Merchant:Open',MerchantId=near,Enabled=true}end
 if unavailable and U.MerchantPanels[unavailable] and v and v.Phase=='Docked' and not focusTutorial then return {Label='MERCHANT LOADING',Enabled=false,Reason='MerchantUnavailable'}end
 if (step=='Upgrade' or step=='Choose' or step=='Income') and upgradeMerchant and v and v.Phase=='Docked' then return {Label=if upgradeMerchant=='AquariumContractor' then 'FIND CONTRACTOR' elseif upgradeMerchant=='FrameEngineer' then 'FIND ENGINEER' else 'FIND MODULE DEALER',Action='Guide:Merchant',TargetId=upgradeMerchant,Enabled=true}end
 if mode=="Aquarium" then
  local aquarium=p and p.Aquarium or nil;local coins=aquarium and aquarium.UnclaimedCoins
  local function collect()
   local quote=aquarium and aquarium.CollectPreviewCoins;local benefit=p and p.MoneyBenefit
   local known=not benefit or benefit.Status=="Owned" or benefit.Status=="NotOwned" or benefit.Status=="Disabled"
   local displayed=if finite(quote) then quote elseif not benefit then coins else nil
   return {Label=if not finite(coins) or coins<=0 then "NO INCOME YET" elseif finite(displayed) and displayed>0 then "COLLECT "..U.coins(displayed) elseif known and displayed==0 then "WALLET FULL" else "COLLECT INCOME",Action="Owner:CollectIncome",Enabled=finite(coins) and coins>0 and self.Pending==nil and not (known and displayed==0)}
  end
  if earnAgain then return {Label="FIND DOCK",Action="Guide:Board",Enabled=true}end
  if step=="Choose" or exhibitAgain then
   local tankId=self:firstCompatibleTank(self.Catalog)
   if ctx.NearTankId and (not tankId or ctx.NearTankId==tankId) then return {Label="MANAGE TANK",Action="Panel:Animals",Enabled=p~=nil}end
   if tankId then return {Label="FIND A TANK",Action="Guide:Tank",TargetId=tankId,Enabled=true}end
   return {Label="OPEN ANIMALS",Action="Panel:Animals",Enabled=p~=nil}
  end
  if (step=="Income" or step=="Upgrade") and targetHint=="OwnRegister" then if ctx.NearRegister then return collect()end;return {Label="FIND REGISTER",Action="Guide:Register",Enabled=true}end
  if type(ctx.NearExpansionTankId)=="string" and p and p.Aquarium and p.Aquarium.TankRequirements then local tank=p.Aquarium.TankRequirements[ctx.NearExpansionTankId];if tank and not tank.Owned then return {Label="FIND BUILDER",Sub="Tank · "..U.coins(tank.Cost),Action="Guide:Merchant",TargetId="AquariumContractor",Enabled=true}end end
  if type(ctx.NearExpansionRoomId)=="string" and p and p.RoomRequirements then local room=p.RoomRequirements[ctx.NearExpansionRoomId];if room and not room.Owned then return {Label="FIND BUILDER",Sub="Room · "..U.coins(room.Cost),Action="Guide:Merchant",TargetId="AquariumContractor",Enabled=true}end end
  if ctx.NearRegister and finite(coins) and coins>0 then return collect()end
  if ctx.NearTankId~=nil then return {Label="MANAGE TANK",Action="Panel:Animals",Enabled=p~=nil}end
  if ctx.NearRegister then return collect()end
  return {Label="MY AQUARIUM",Action="Panel:Manage",Enabled=p~=nil}
 end
 if mode=="Dock" and v and v.Phase=="Recall" then return {Label="EMERGENCY RETURN…",Enabled=false,Reason="Vehicle recall in progress"}end
 if mode=="Dock" and v and v.Phase=="Docking" then return {Label="DOCKING…",Enabled=false,Reason="Docking in progress"}end
 if mode=="Dock" and step=="Upgrade" and targetHint=="OwnRegister" then return {Label="FIND REGISTER",Action="Guide:Register",Enabled=true}end
 if mode=="Dock" and (step=="Choose" or (step=="Income" and not earnAgain)) then return {Label="FIND AQUARIUM",Action="VisitHome",Enabled=p~=nil}end
 if mode=="Dock" and v and v.Phase=="Docked" and v.CanBoard~=true then
  if v.BoardReason=="EquippedVisualUnavailable"then return {Label="EQUIPMENT LOADING",Enabled=false,Reason="EquippedVisualUnavailable"}end
  if v.BoardReason=="SubmarineUnavailable"or v.BoardReason=="FrameUnavailable"or v.BoardReason=="AdmissionUnavailable"or v.BoardReason=="DockBusy"then return {Label="SUBMARINE LOADING",Enabled=false,Reason=v.BoardReason}end
 end
 if mode=="Dock" and (step=="Board" or earnAgain) and v and v.Phase=="Docked" and v.CanBoard~=true then return {Label="FIND DOCK",Action="Guide:Board",Enabled=true}end
 if mode=="Dock" then return {Label="BOARD "..(v and tostring(v.FrameId):gsub("%-%d+$","") or "SUBMARINE"),Action="Board",Enabled=v~=nil and v.CanBoard==true and v.Phase=="Docked" and v.DockBusy~=true,Sub=if v then "Launch from the dock" else "Connecting to your submarine…"} end
 if not v then return {Label="CONNECTING…",Enabled=false} end
 if c and c.Phase=='CHALLENGE' then local d=U.challengeView(c,now);return {Label='HOLD',Action='Capture:ChallengeHold',Enabled=d~=nil and d.CanHold==true}end
 if c and (c.Phase=="DEPLOY" or c.Phase=="RETRIEVING") then return {Label=if c.Phase=="DEPLOY" then "DEPLOYING…" else "SECURING…",Enabled=false} end
 if c and c.Saving then return {Label="SECURING POD…",Enabled=false} end
 if c and c.Phase=="MISSED" then return {Label=if c.Reason=="CaptureWindowExpired" then "GOT AWAY" else "TRY AGAIN…",Enabled=false,Reason=c.Reason}end
 if c and c.Phase=="TETHER" and type(c.Tether)=="table" then return {Label="HOLD PULL",Action="Capture:Reel",Enabled=true}end
 if c and c.Phase=="AIM" then
  if self:actionScope(now)and c.ManualTargetVisible==true and c.Target and c.Target.SpeciesId=="GLOWGILL"and v.SearchLightBright==true then return {Label="DIM LIGHT",Action="SearchLight",Value=false,Enabled=true}end
  local cap=self:capturePresentation(now);if cap then return cap end
  local attack=self:attackPresentation(now);if attack and attack.Enabled then return attack end
  return {Label="GRAB",Action="Capture:Grab",Enabled=false,Reason=c.Reason or "TargetNotVisible",TargetId=c.Target and c.Target.Id}
 end
 local pods=if c and finite(c.PodCount) then c.PodCount elseif p and finite(p.PodCount) then p.PodCount else nil
 local capacity=if c and finite(c.PodCapacity) then c.PodCapacity elseif p and finite(p.PodCapacity) then p.PodCapacity else nil
 if (step=="Return" or earnAgain) and pods and pods>0 then return {Label=if v.CanDock then "DOCK" else "RETURN HOME",Action=if v.CanDock then "Dock" else "PlotHome",Enabled=true,Reason="First specimen secured · Return to your dock"}end
 local mass=c and c.PodMassKg or p and p.PodMassKg;local maxMass=c and c.PodMassCapacityKg or p and p.PodMassCapacityKg
 if (c and (c.CargoOverLimit==true or c.Reason=="CargoWeightFull")) or (p and p.CargoOverLimit==true) or (finite(mass) and finite(maxMass) and maxMass>0 and mass>=maxMass) then return {Label=if v.CanDock then "DOCK" else "RETURN HOME",Action=if v.CanDock then "Dock" else "PlotHome",Enabled=true,Reason="Cargo weight full"}end
 if pods and capacity and capacity>0 and pods>=capacity then return {Label=if v.CanDock==true then "DOCK" else "RETURN HOME",Action=if v.CanDock==true then "Dock" else "PlotHome",Enabled=true,Reason="Specimen pods full · Return to dock"} end
 if v.CanDock==true or self.Context.CanDock==true then return {Label="DOCK",Action="Dock",Enabled=true} end
 local selected=self.Selection
 local t=c and c.Target or (selected and selected.Target)
 if self:actionScope(now)and c.ManualTargetVisible==true and t and t.SpeciesId=="GLOWGILL"and v.SearchLightBright==true then return {Label="DIM LIGHT",Action="SearchLight",Value=false,Enabled=true,Reason="Dim the light and slow down"}end
 local captureAction=self:capturePresentation(now);if captureAction then return captureAction end
 local attack=self:attackPresentation(now)
 if attack and attack.TargetId and(attack.Enabled or mode=="Combat")then return attack end
 local sonar=self:sonarPresentation(now);local site=self:nearResearch(now)
 if sonar then if site and self.Research.NeedsSonar then sonar.Label="SURVEY SCAN"end;return sonar end
 return {Label="SCAN",Action="Capture:Sonar",Enabled=false,Reason="SonarUnavailable"}
end
function U.energy(capacity,slots,selectedSlot,proposedCost)
 if not finite(capacity) or capacity<0 or type(slots)~="table" or (proposedCost~=nil and (not finite(proposedCost) or proposedCost<0 or proposedCost>100 or (selectedSlot~=1 and selectedSlot~=2))) then return {Ready=false,Label="Energy unavailable",Enabled=false} end
 local sum=0;local current=0
 for i=1,2 do local s=slots[i];local cost=if type(s)=="table" then s.EnergyCost else 0;if not finite(cost) or cost<0 then return {Ready=false,Label="Energy unavailable",Enabled=false} end
  current+=cost;sum+=if i==selectedSlot and proposedCost~=nil then number(proposedCost,0,0,100) else cost
 end
 local valid=sum<=capacity
 return {Ready=true,Used=sum,Current=current,Capacity=capacity,Valid=valid,Enabled=valid,Ratio=if capacity>0 then math.clamp(sum/capacity,0,1) else 0,Label=string.format("%s%d / %d",if valid then "ENERGY " else "OVER CAPACITY: ",sum,capacity)}
end
function U.captureTimer(s,now)
 if type(s)~="table" or s.WindowActive~=true or (s.Phase~="AIM" and s.Phase~="DEPLOY") or not finite(s.CaptureDeadline) or not finite(s.WindowDuration) or s.WindowDuration<=0 or not finite(now) then return nil end
 local remaining=math.clamp(s.CaptureDeadline-now,0,s.WindowDuration)
 return {Remaining=remaining,Duration=s.WindowDuration,Ratio=remaining/s.WindowDuration,Label=if remaining<3 then string.format('%.1fs',remaining) else tostring(math.ceil(remaining))..'s'}
end
local function compact(v)
 if v>=1e12 then return string.format("%.1fT",v/1e12) elseif v>=1e9 then return string.format("%.1fB",v/1e9) elseif v>=1e6 then return string.format("%.1fM",v/1e6) elseif v>=10000 then return string.format("%.1fK",v/1000) end
 return tostring(v)
end
function U.coins(v)
 if not finite(v) then return "—" end
 return compact(math.max(0,math.floor(v+.5))*U.CoinScale)
end
function U.walletRate(perMinute)
 if not finite(perMinute) or perMinute<=0 then return '' end
 local coins=perMinute*U.CoinScale
 if coins%60~=0 then return '+'..U.coins(perMinute)..'/min' end
 return '+'..compact(coins/60)..'/s'
end
local function grouped(v,scale)
 if not finite(v) then return "—" end
 local digits=string.format("%.0f",math.max(0,math.floor(v+.5))*scale);local out=digits:reverse():gsub("(%d%d%d)","%1,"):reverse():gsub("^,","");return out
end
function U.exactCoins(v)return grouped(v,U.CoinScale)end
function U.exactNumber(v)return grouped(v,1)end
function U.target(s,now,selected)
 local t=if type(s)=="table" then s.Target or selected else nil;if type(t)~="table" or not nonempty(t.Id) then return nil end
 local max=number(t.GuardMax,0,0,1e6);local guard=number(t.Guard,0,0,max);local threshold=number(t.StaggerThreshold,0,0,1e6);local stagger=number(t.Stagger,0,0,threshold)
 local stun=if finite(t.StunnedUntil) and finite(now) then math.max(0,t.StunnedUntil-now) else 0
 return {Id=t.Id,SpeciesId=t.SpeciesId,CaptureCooldownUntil=t.CaptureCooldownUntil,CanCatchNow=t.CanCatchNow,Guard=guard,GuardMax=max,GuardRatio=if max>0 then guard/max else 0,StaggerThreshold=threshold,StaggerRatio=if threshold>0 then stagger/threshold else 0,Exposed=stun>0,StunSeconds=stun,State=safeString(t.State,"In view",24),Telegraph=t.Telegraph,Reason=s.Reason}
end
function U.specimens(profile)
 local out={};if type(profile)~="table" or type(profile.Specimens)~="table" then return out end
 for id,e in pairs(profile.Specimens)do if nonempty(id) and type(e)=="table" then table.insert(out,{Id=id,Name=safeString(e.DisplayName or e.SpeciesId,"Specimen",40),SpeciesId=e.SpeciesId,SizeClass=safeString(e.SizeClass,"Unknown",18),Rarity=safeString(e.Rarity,"Unknown",18),WaterType=safeString(e.WaterType,"Unknown",20),Location=e.Location,TankId=e.TankId,SaleCoins=e.SaleCoins,Quality=e.Quality,SchoolSizes=e.SchoolSizes,Count=e.Count or 1,MassKg=if finite(e.MassKg) then e.MassKg else nil,UnitMassKg=if finite(e.UnitMassKg) then e.UnitMassKg else nil,Favourite=e.Favourite==true,AttractionPoints=e.AttractionPoints}) end end
 table.sort(out,function(a,b)if a.Location~=b.Location then return tostring(a.Location)<tostring(b.Location) end;if a.Name~=b.Name then return a.Name<b.Name end;return a.Id<b.Id end);return out
end
-- Keep at most twelve actual model previews alive in collection UI.
-- This only pages a read-only owner DTO; every stored/exhibited item stays
-- accessible and the real selected specimen's stable ID determines its page.
U.AnimalPageSize=12
function U.animalPage(profile,filter,page,selected)
 local rows={};for _,e in ipairs(U.specimens(profile))do if filter=="All" or filter==nil or filter==e.Location then table.insert(rows,e)end end
 local pages=math.max(1,math.ceil(#rows/U.AnimalPageSize));page=if finite(page) then math.clamp(math.floor(page),1,pages)else 1
 local found=false;if selected then for i,e in ipairs(rows)do if e.Id==selected then page=math.floor((i-1)/U.AnimalPageSize)+1;found=true;break end end end
 local items={};for i=(page-1)*U.AnimalPageSize+1,math.min(page*U.AnimalPageSize,#rows)do table.insert(items,rows[i])end
 return {Items=items,Page=page,Pages=pages,Total=#rows,Selected=if found then selected else nil}
end
function U.indexCount(profile)return if profile and type(profile.FishIndex)=="table" then count(profile.FishIndex) else nil end
function U:setContext(context)self.Context=if type(context)=="table" then context else {};return true end
function U.safeNumber(v,def,lo,hi)return number(v,def,lo,hi) end
return U
