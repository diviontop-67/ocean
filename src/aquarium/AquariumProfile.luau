--!strict
-- Pure schema/reconciliation. Never point this schema at either legacy store.
local C = if script and script.Parent then require(script.Parent:WaitForChild('AquariumCatalog')) else require('./AquariumCatalog')
local Gear = if script and script.Parent then require(script.Parent:WaitForChild('GearCatalog')) else require('./GearCatalog')
local Growth=if script and script.Parent then require(script.Parent:WaitForChild('LateAquariumGrowth')) else require('./LateAquariumGrowth')
local P={}
P.StoreName='TempestTide_Aquarium_v12'
P.LegacyStores={'TempestTide_Player_v1','TempestTideFishing_v1'}
P.MaxReceipts=320
function P.Copy(value: any): any
	if type(value)~='table' then return value end
	local out={}; for k,v in pairs(value) do out[k]=P.Copy(v) end; return out
end
function P.Int(n: any, lo: number, hi: number): boolean
	return type(n)=='number' and n==n and n>=lo and n<=hi and n==math.floor(n)
end
function P.Id(s: any): boolean
	return type(s)=='string' and #s>=1 and #s<=100 and string.match(s,'^[%w_%.:/%-]+$')~=nil
end
function P.Day(now: number): number return math.floor(now/86400) end
function P.Week(now: number): number return math.floor(P.Day(now)/7) end
-- Gregorian calendar month in UTC, not a sliding 30-day window. Pure
-- integer day conversion is stable across runtimes, leap years, and DST.
function P.Month(now: number): number
 local z=P.Day(now)+719468;local era=math.floor(z/146097);local doe=z-era*146097
 local yoe=math.floor((doe-math.floor(doe/1460)+math.floor(doe/36524)-math.floor(doe/146096))/365)
 local y=yoe+era*400;local doy=doe-(365*yoe+math.floor(yoe/4)-math.floor(yoe/100));local mp=math.floor((5*doy+2)/153)
 local m=mp+(if mp<10 then 3 else -9);if m<=2 then y+=1 end;return y*12+m-1
end
function P.NewQuestPeriod(p:any,kind:string,key:number): any
 local q={Key=key,Version=C.QuestVersion,Counters={},Claims={}}
 if kind=='Daily' then (q :: any).FocusZone=C.QuestFocusZone(p,key)end
 return q
end
function P.New(uid: number,now: number,migration: any?,construction: any?): any
	local tanks={}; for _,id in ipairs(C.Rooms.StarterHall.Tanks) do tanks[id]=P.Copy(C.Tanks[id]) end
	local p:any = {
		SchemaVersion=C.SchemaVersion, OwnerUserId=uid, Revision=0, NextSequence=1, NextSpecimen=1, SpecimenHighWater=0,
		Migration=migration or {Version=1,Status='Unverified'},
		Coins=C.StartCoins, ResearchStars=0,Tier=1, ActiveFrame='GUPPY-01',
		OwnedFrames={['GUPPY-01']={Rank=1,Level=1,XP=0,LifetimeXP=0,Modules={},OwnedModules={}}},
		Specimens={},FishIndex={},FirstExhibits={},Milestones={},Trophies={},Gear=Gear.New(uid),Tutorial={Skipped=false},DailyRewards={Claims=0,LastClaimDay=-1},Preferences=C.NewPreferences(migration and migration.CompatibleSettings),ControlBindings=C.NewBindings(),Analytics={FirstPlayDay=P.Day(now),LastVisitDay=-1,Visits=0,Day1Returned=false,HistoricalUnknown=false},
		Aquarium={Name='Stormglass Aquarium',XP=0,Level=1,Accreditation=0,Rooms={StarterHall=true},Tanks=tanks,Decorations={},Treats=0,TreatUntil={},
		 VisitorsToday=0,VisitorDay=P.Day(now),LifetimeVisitors=0,VisitorSeconds=0,UnclaimedCoins=0,LastIncomeAt=now},
		Quests={Achievements={Counters={},Claims={},SupplyClaims=0},Archived={},ArchiveSerial=0},
		Receipts={},ReceiptOrder={},FinalizedExpeditions={}
	}
 p.Quests.Daily=P.NewQuestPeriod(p,'Daily',P.Day(now));p.Quests.Weekly=P.NewQuestPeriod(p,'Weekly',P.Week(now));p.Quests.Monthly=P.NewQuestPeriod(p,'Monthly',P.Month(now));if construction~=nil then return construction:InitializeFresh(p)end;return p
end
local function count(t:any): number local n=0; for _ in pairs(t) do n+=1 end; return n end
function P.PodCounts(p:any): (number,number)
	local n,b=0,0; for _,s in pairs(p.Specimens) do if s.Location=='Pod' then if C.Species[s.SpeciesId].Apex then b+=1 else n+=1 end end end; return n,b
end
function P.PodCapacity(p:any): (number,number)
	local f=C.Frames[p.ActiveFrame]; local owned=p.OwnedFrames[p.ActiveFrame]; if not f or not owned then return 0,0 end
	return f.Pods+C.GetUtilityModifiers(p.ActiveFrame,owned).OrdinaryPodBonus,f.LargePods
end
function P.PodMassCounts(p:any): (number,number,number,number)
 local grams,large,fish,giant=0,0,0,0
 for _,s in pairs(p.Specimens)do if s.Location=='Pod'then
  local mass=C.SpecimenMassGrams(s.SpeciesId,s.SizeClass,s.Count,s.SchoolSizes)or 0
  if C.Species[s.SpeciesId].Apex then large+=mass;giant+=s.Count else grams+=mass;fish+=s.Count end
 end end;return grams,large,fish,giant
end
function P.PodMassCapacity(p:any): (number,number)
 return C.GetPodMassCapacity(p.ActiveFrame,p.OwnedFrames[p.ActiveFrame])
end
-- Exact authoritative VehicleId:trip:N, not client-generated or a receipt prefix.
function P.ExpeditionParts(id:any,uid:number)
 if not P.Id(id) then return nil end
 local world,owner,generation,trip=string.match(id,'^([%w_%-]+):(%d+):(%d+):trip:(%d+)$')
 if not world or tonumber(owner)~=uid or not P.Int(tonumber(generation),1,1e12) or not P.Int(tonumber(trip),1,1e12) then return nil end
 return world,tonumber(generation),tonumber(trip)
end
function P.IsFinalized(p:any,id:any):boolean
 local world,g,t=P.ExpeditionParts(id,p.OwnerUserId);if not world then return false end
 local row=p.FinalizedExpeditions[world];return row~=nil and (g<row.Generation or (g==row.Generation and t<=row.Trip))
end
function P.FinalizeExpedition(p:any,id:string,outcome:string,now:number):boolean
 local world,g,t=P.ExpeditionParts(id,p.OwnerUserId);if not world or P.IsFinalized(p,id)then return false end
 p.FinalizedExpeditions[world]={Generation=g,Trip=t,Outcome=outcome,At=now}
 -- Unique worlds are server GUIDs. 256 recent worlds plus the active
 -- server's monotonic generation/trip fence protect replays; older world IDs
 -- cannot be admitted by a live server's trusted expedition verifier.
 local keys={};for key,row in pairs(p.FinalizedExpeditions)do table.insert(keys,{Key=key,At=row.At})end
 table.sort(keys,function(a,b)return a.At==b.At and a.Key<b.Key or a.At<b.At end)
 while #keys>256 do local first=table.remove(keys,1);if first.Key~=world then p.FinalizedExpeditions[first.Key]=nil else local other=table.remove(keys,1);if other then p.FinalizedExpeditions[other.Key]=nil end end end
 return true
end
-- A receipt is durable idempotency evidence. Fail closed on corrupt saved
-- shapes instead of dropping them and allowing an old command to pay twice.
local specimenIdArrays={'UnloadedIds','EscrowedIds','RecoveredIds','LostIds'}
local function serialForPrefix(id:any,prefix:string):number
 if type(id)~='string' or string.sub(id,1,#prefix)~=prefix then return 0 end
 local suffix=string.sub(id,#prefix+1)
 if not string.match(suffix,'^%d+$')then return 0 end
 local value=tonumber(suffix)
 return if P.Int(value,1,1e12)then value :: number else 0
end
local function safeReceiptValue(value:any,depth:number,budget:any,verifiedArrays:{[string]:number}?):boolean
 budget.Left-=1;if budget.Left<0 or depth>12 then return false end
 local kind=type(value)
 if kind=='string'then return #value<=2048 and utf8.len(value)~=nil end
 if kind=='boolean'then return true end
 if kind=='number'then return value==value and math.abs(value)<math.huge end
 if kind~='table'then return false end
 for key,v in pairs(value)do
  if not ((type(key)=='string'and #key<=128 and utf8.len(key)~=nil)or P.Int(key,1,4096))then return false end
  local verified=if depth==0 and verifiedArrays and type(key)=='string'then verifiedArrays[key]else nil
  if verified~=nil then
   -- Every ID was already checked against the stricter ID format and
   -- explicit UTF-8 validity; every index against a dense array whose cap is <=4096. Charge the
   -- identical table and element nodes against the original 4096 budget.
   -- The exception applies only to these exact top-level receipt fields.
   budget.Left-=1+verified;if budget.Left<0 then return false end
  elseif not safeReceiptValue(v,depth+1,budget,nil)then return false end
 end
 return true
end
local function validateReceipt(row:any,maxRevision:number,prefix:string?):(boolean,number)
 if type(row)~='table'or type(row.Fingerprint)~='string'or #row.Fingerprint<1 or #row.Fingerprint>1200
  or utf8.len(row.Fingerprint)==nil or not P.Int(row.Revision,0,maxRevision)or type(row.Result)~='table'then return false,0 end
 local result=row.Result
 -- Older compatible receipts did not include this redundant result field.
 -- Where it exists, it must agree with the durable outer revision.
 if result.Revision~=nil and result.Revision~=row.Revision then return false,0 end
 if result.Sequence~=nil and not P.Int(result.Sequence,1,1e12)then return false,0 end
 for _,field in ipairs({'SpecimenId','ReceiptId','RequestId'})do if result[field]~=nil and not P.Id(result[field])then return false,0 end end
 local maximum=if prefix then serialForPrefix(result.SpecimenId,prefix)else 0
 local verified:{[string]:number}?=nil
 for _,field in ipairs(specimenIdArrays)do
  local ids=result[field]
  if ids~=nil then
   if type(ids)~='table'or #ids>C.SpecimenCap or #ids>4096 then return false,0 end
   local length=#ids;local seen={};local count=0
   for i,id in pairs(ids)do
    if not P.Int(i,1,length)or not P.Id(id)or utf8.len(id)==nil or seen[id]then return false,0 end
    seen[id]=true;count+=1
    if prefix then maximum=math.max(maximum,serialForPrefix(id,prefix))end
   end
   if count~=length then return false,0 end
   local checked:{[string]:number}=verified or {}
   checked[field]=count;verified=checked
  end
 end
 if not safeReceiptValue(result,0,{Left=4096},verified)then return false,0 end
 return true,maximum
end
function P.ValidReceipt(row:any,maxRevision:number):boolean
 local valid=validateReceipt(row,maxRevision,nil)
 return valid
end
local function validateHistory(p:any,prefix:string?):(boolean,number)
 if type(p.Receipts)~='table'or type(p.ReceiptOrder)~='table'or #p.ReceiptOrder>P.MaxReceipts then return false,0 end
 local order=p.ReceiptOrder;local seen={};local count=0;local previous=-1;local maximum=0
 -- pairs catches sparse and non-array keys that ipairs/# alone can miss.
 for i in pairs(order)do if not P.Int(i,1,#order)then return false,0 end;count+=1 end
 if count~=#order then return false,0 end
 for _,key in ipairs(order)do
  if not P.Id(key)or seen[key]then return false,0 end
  local receipt=p.Receipts[key]
  local valid,serial=validateReceipt(receipt,p.Revision,prefix)
  if not valid or receipt.Revision<previous then return false,0 end
  maximum=math.max(maximum,serial)
  local ownerSeq=string.match(key,'^owner:(%d+)$');local result=receipt.Result
  -- Key/result identity, when present in the newer receipt format, must
  -- agree. Legacy rows may lack redundant result fields and remain valid.
  if ownerSeq then
   if result.Sequence~=nil and result.Sequence~=tonumber(ownerSeq)then return false,0 end
   if result.RequestId~=nil then local requestPrefix=result.RequestId..'|';if string.sub(receipt.Fingerprint,1,#requestPrefix)~=requestPrefix then return false,0 end end
  end
  local serverId=string.match(key,'^server:(.+)$')
  if serverId and result.ReceiptId~=nil and result.ReceiptId~=serverId then return false,0 end
  seen[key]=true;previous=receipt.Revision
 end
 local rows=0;for key in pairs(p.Receipts)do if not seen[key]then return false,0 end;rows+=1 end
 return rows==#order,maximum
end
function P.ValidateHistory(p:any):boolean
 local valid=validateHistory(p,nil)
 return valid
end
-- Current live IDs plus the retained explicit capture/sale/unload/escrow
-- receipts establish the highest *known* generated serial. Never fill a
-- hole or rewind after a sale whose historical receipt is still present.
function P.HighestKnownSpecimenSerial(p:any):number
 local maximum=0;local prefix='Specimen_'..tostring(p.OwnerUserId)..'_'
 for id in pairs(p.Specimens)do maximum=math.max(maximum,serialForPrefix(id,prefix))end
 for _,row in pairs(p.Receipts)do
  if type(row)=='table'and type(row.Result)=='table'then
   local result=row.Result;maximum=math.max(maximum,serialForPrefix(result.SpecimenId,prefix))
   for _,field in ipairs(specimenIdArrays)do local ids=result[field];if type(ids)=='table'then for _,id in ipairs(ids)do maximum=math.max(maximum,serialForPrefix(id,prefix))end end end
  end
 end
 return maximum
end
function P.HighestSpecimenSerial(p:any):number
 local known=P.HighestKnownSpecimenSerial(p)
 return math.max(known,if P.Int(p.SpecimenHighWater,0,1e12)then p.SpecimenHighWater else 0)
end
function P.Validate(p:any,uid:number,construction:any?): (boolean,string?)
	if type(p)~='table' or p.OwnerUserId~=uid then return false,'SchemaOrOwnerMismatch' end
	local granular=p.SchemaVersion==C.ConstructionSchemaVersion
	if granular then if type(p.Aquarium)~='table'or type(p.Aquarium.Construction)~='table'then return false,'SchemaOrOwnerMismatch'end;if type(construction)~='table'or type(construction.ValidateAquarium)~='function'then return false,'ConstructionModeUnavailable'end
	elseif p.SchemaVersion~=C.SchemaVersion then return false,'SchemaOrOwnerMismatch'end
	if not P.Int(p.Coins,0,1e12) or not P.Int(p.ResearchStars,0,10000) or not P.Int(p.Tier,1,4) or not P.Int(p.Revision,0,1e12) or not P.Int(p.NextSequence,1,1e12) or not P.Int(p.NextSpecimen,1,1e12) then return false,'InvalidEconomy' end
	if not P.Int(p.SpecimenHighWater,0,1e12)then return false,'InvalidSpecimenHighWater'end
	if type(p.OwnedFrames)~='table' or not p.OwnedFrames['GUPPY-01'] or not p.OwnedFrames[p.ActiveFrame] or type(p.Specimens)~='table' or type(p.FishIndex)~='table' or type(p.FirstExhibits)~='table' or type(p.Milestones)~='table' then return false,'MissingOwnedData' end
 if p.MiremawCoinsDue~=nil and (not P.Int(p.MiremawCoinsDue,1,C.MiremawReturnReward) or p.Milestones.MiremawRewardBanked~=true) then return false,'InvalidMiremawCredit' end
	for id,frame in pairs(p.OwnedFrames) do
		if not C.Frames[id] or C.Frames[id].Tier>p.Tier or type(frame)~='table' or not P.Int(frame.Rank,1,3) or not P.Int(frame.Level,1,5) or not P.Int(frame.XP,0,1e12) or not P.Int(frame.LifetimeXP,frame.XP,1e12) or type(frame.Modules)~='table' or type(frame.OwnedModules)~='table' or count(frame.Modules)>frame.Rank+1 then return false,'InvalidFrame' end
		for m,g in pairs(frame.OwnedModules)do if not C.Utility[m] or not P.Int(g,1,frame.Rank) or (C.Utility[m].Pressure and not C.Frames[id].Pressure) or (C.Utility[m].FrameId and C.Utility[m].FrameId~=id)then return false,'InvalidUtility' end end
  for m,g in pairs(frame.Modules)do if frame.OwnedModules[m]~=g then return false,'UnownedInstalledUtility' end end
	end
 if type(p.Trophies)~='table'then return false,'InvalidTrophies'end;for id,valid in pairs(p.Trophies)do if id~='MiremawKeeper' or valid~=true or p.Milestones.Miremaw~=true or p.Milestones.MiremawRewardBanked~=true then return false,'InvalidTrophies'end end
 local gearOk,gearReason=Gear.Validate(p,uid);if not gearOk then return false,gearReason end
 if type(p.Tutorial)~='table' or type(p.Tutorial.Skipped)~='boolean' or type(p.DailyRewards)~='table' or not P.Int(p.DailyRewards.Claims,0,1e9) or not P.Int(p.DailyRewards.LastClaimDay,-1,1e9)then return false,'InvalidTutorialOrDailyRewards' end
 if type(p.Preferences)~='table'then return false,'InvalidPreferences'end;for key in pairs(C.PreferenceSpec)do if not C.ValidPreference(key,p.Preferences[key])then return false,'InvalidPreferences'end end;for key in pairs(p.Preferences)do if not C.PreferenceSpec[key]then return false,'InvalidPreferences'end end
 if not C.ValidBindings(p.ControlBindings)then return false,'InvalidControlBindings'end
 local m=p.Analytics;if type(m)~='table'or not P.Int(m.FirstPlayDay,0,1e9)or not P.Int(m.LastVisitDay,-1,1e9)or not P.Int(m.Visits,0,1e9)or type(m.Day1Returned)~='boolean'or type(m.HistoricalUnknown)~='boolean'then return false,'InvalidVisitMetrics'end
	local a=p.Aquarium
	if type(a)~='table' or type(a.Name)~='string' or #a.Name<1 or #a.Name>40 or not P.Int(a.XP,0,1e12) or a.Level~=C.GetLevel(a.XP) or not Growth.ValidTier(a.Accreditation) or type(a.Rooms)~='table' or (not granular and a.Rooms.StarterHall~=true) or type(a.Tanks)~='table' or type(a.Decorations)~='table' or type(a.TreatUntil)~='table' or not P.Int(a.Treats,0,C.Treat.MaxOwned) or not P.Int(a.VisitorsToday,0,1e9) or not P.Int(a.VisitorDay,0,1e9) or not P.Int(a.LifetimeVisitors,0,1e12) or not P.Int(a.VisitorSeconds,0,59) or not P.Int(a.UnclaimedCoins,0,1e12) or not P.Int(a.LastIncomeAt,0,1e12) then return false,'InvalidAquarium' end
	if granular then if construction==nil then return false,'ConstructionModeUnavailable'end;local ok,why=construction:ValidateAquarium(p);if not ok then return false,why end elseif a.Construction~=nil then return false,'UnexpectedOldConstructionState'end
	for roomId,unlocked in pairs(a.Rooms) do
		local r=C.Rooms[roomId]; if not r or unlocked~=true then return false,'InvalidRoom' end
		for _,id in ipairs(r.Tanks) do if not a.Tanks[id] then return false,'MissingRoomTank' end end
	end
	local assigned={}
	for id,t in pairs(a.Tanks) do
		local canonical=C.Tanks[id]; if not canonical or (not granular and not a.Rooms[canonical.RoomId]) or type(t)~='table' then return false,'InvalidTank' end
		if t.RoomId~=canonical.RoomId or (if canonical.SelectableWater then t.WaterType~='Freshwater' and t.WaterType~='Saltwater' else t.WaterType~=canonical.WaterType) or t.SizeClass~=canonical.SizeClass then return false,'ModifiedTankCatalog' end
		local plan=C.Occupancy.Plan(id,t,p.Specimens,C)
		if not plan then return false,'InvalidAssignment'end
		for _,sid in ipairs(plan.Ids)do
			local s=p.Specimens[sid]
			if not s or assigned[sid]or s.Location~='Exhibited'or s.TankId~=id then return false,'InvalidAssignment'end
			assigned[sid]=true
		end
	end
	if count(p.Specimens)>C.SpecimenCap then return false,'TooManySpecimens' end
 local prefix='Specimen_'..tostring(uid)..'_';local liveHighWater=0
	for id,s in pairs(p.Specimens) do
		if not P.Id(id) or type(s)~='table' or s.Id~=id or not C.Species[s.SpeciesId] or not C.SizeOrder[s.SizeClass] or not P.Int(s.Count,1,7) or not P.Int(s.CapturedAt,0,1e12) or (s.Quality~='Secure' and s.Quality~='Perfect') then return false,'InvalidSpecimen' end
		if s.MassGrams~=C.SpecimenMassGrams(s.SpeciesId,s.SizeClass,s.Count,s.SchoolSizes) or not P.Int(s.MassGrams,1,1000000) then return false,'InvalidSpecimenMass' end
        if s.ExpeditionId~=nil and not P.ExpeditionParts(s.ExpeditionId,uid) then return false,'InvalidExpedition' end
        if s.Location=='Exhibited' then if not assigned[id] then return false,'DanglingExhibit' end
		elseif s.Location=='Stored' or s.Location=='Pod' or s.Location=='CrashEscrow' then if s.TankId~=nil or assigned[id] then return false,'DuplicateLocation' end
		else return false,'InvalidLocation' end
		if s.Count>1 and (s.SpeciesId=='MIREMAW' or s.SpeciesId=='ZEBRAANGELFISH') then return false,'InvalidSchool' end
		if not p.FishIndex[s.SpeciesId] then return false,'MissingFishIndex' end
  liveHighWater=math.max(liveHighWater,serialForPrefix(id,prefix))
	end
	for species,id in pairs(p.FishIndex) do if not C.Species[species] or type(id)~='table' or not P.Int(id.FirstAt,0,1e12) or not C.SizeOrder[id.BestSize] or not P.Int(id.Count,1,1e12) then return false,'InvalidFishIndex' end end
	local pods,boss=P.PodCounts(p); local maxPods,maxBoss=P.PodCapacity(p); if pods>maxPods or boss>maxBoss then return false,'PodOverflow' end
 if type(p.FinalizedExpeditions)~='table' or count(p.FinalizedExpeditions)>256 then return false,'InvalidExpeditionLedger' end
 for world,row in pairs(p.FinalizedExpeditions)do if type(world)~='string' or #world>70 or not string.match(world,'^[%w_%-]+$') or type(row)~='table' or not P.Int(row.Generation,1,1e12) or not P.Int(row.Trip,1,1e12) or not P.Int(row.At,0,1e12) or (row.Outcome~='Returned' and row.Outcome~='Crash')then return false,'InvalidExpeditionLedger'end end
 local escrow=p.CrashRecovery;local escrowCount,escrowMass,escrowRows=0,0,0
 for _,s in pairs(p.Specimens)do
  if s.Location=='Pod' and s.ExpeditionId and P.IsFinalized(p,s.ExpeditionId) then return false,'FinalizedPod' end
  if s.Location=='CrashEscrow' then
   if type(escrow)~='table' or s.ExpeditionId~=escrow.ExpeditionId then return false,'OrphanEscrow' end
   escrowCount+=s.Count;escrowMass+=s.MassGrams;escrowRows+=1
  end
 end
 if escrow~=nil then
  if type(escrow)~='table' or not P.Id(escrow.EscrowId) or not P.ExpeditionParts(escrow.ExpeditionId,uid) or not P.IsFinalized(p,escrow.ExpeditionId) or not P.Int(escrow.Cost,1,1e12) or not P.Int(escrow.At,0,1e12) or not P.Int(escrow.Count,1,1000) or escrow.Count~=escrowCount or escrow.MassGrams~=escrowMass or escrow.SpecimenCount~=escrowRows then return false,'InvalidCrashEscrow'end
 end

	if a.FeaturedSpecimenId~=nil and not assigned[a.FeaturedSpecimenId] then return false,'InvalidFeatured' end
	for socket,d in pairs(a.Decorations) do if not C.DecorationSockets[socket] or not a.Rooms[C.DecorationSockets[socket]] or type(d)~='table' or not C.Decorations[d.DecorId] or not P.Int(d.Rotation,0,270) or d.Rotation%90~=0 then return false,'InvalidDecor' end end
	for specimen,ends in pairs(a.TreatUntil) do if not assigned[specimen] or not P.Int(ends,0,1e12) then return false,'InvalidTreat' end end
	if type(p.Quests)~='table' then return false,'InvalidHistory' end
 local historyValid,historyHighWater=validateHistory(p,prefix)
 if not historyValid then return false,'InvalidHistory'end
	if p.SpecimenHighWater<math.max(liveHighWater,historyHighWater)then return false,'SpecimenHighWaterRegression'end
	if p.NextSpecimen<=p.SpecimenHighWater then return false,'SpecimenCounterRegression'end
	for _,k in ipairs({'Daily','Weekly','Monthly','Achievements'}) do
  local q=p.Quests[k];if type(q)~='table' or type(q.Counters)~='table' or type(q.Claims)~='table' then return false,'InvalidQuests'end
  if k~='Achievements' then
   if not P.Int(q.Key,0,1e9)or (q.Version~=1 and q.Version~=C.QuestVersion)or (k=='Monthly'and q.Version~=C.QuestVersion)then return false,'InvalidQuestPeriod'end
   if k=='Daily'and q.Version==C.QuestVersion then if not C.ValidQuestFocusZone(q.FocusZone)then return false,'InvalidQuestFocus'end
   elseif q.FocusZone~=nil then return false,'InvalidQuestFocus'end
   local valid={};for _,def in ipairs(C.QuestTemplates(k,q.Key,q.Version,q.FocusZone))do valid[def.Id]=true end
   for id,claimed in pairs(q.Claims)do if (not valid[id]and not(q.Version==1 and C.QuestDefinition(k,id)))or claimed~=true then return false,'InvalidQuestClaim'end end
  end
  for key,n in pairs(q.Counters)do if not P.Id(key)or not P.Int(n,0,1e12)then return false,'InvalidQuestCounter'end end
 end
 local archive=p.Quests.Archived;local serial=p.Quests.ArchiveSerial
 if type(archive)~='table'or not P.Int(serial,0,1e12)or count(archive)>64 then return false,'InvalidQuestArchive'end
 local revisions={}
 for bucket,row in pairs(archive)do
  if type(bucket)~='string'or type(row)~='table' then return false,'InvalidQuestArchive'end
  local kind,id=string.match(bucket,'^(%a+):([%w_]+)$');local def=kind and C.QuestDefinition(kind,id)
  if (kind~='Daily'and kind~='Weekly'and kind~='Monthly')or not def or not P.Int(row.Count,1,1e9)or not P.Int(row.Revision,1,serial)or revisions[row.Revision]or not P.Int(row.Coins,0,1e12)or not P.Int(row.XP,0,1e12)or row.Coins~=row.Count*(def.Coins or 0)or row.XP~=row.Count*(def.XP or 0) then return false,'InvalidQuestArchive'end
  revisions[row.Revision]=true
 end
 if not P.Int(p.Quests.Achievements.SupplyClaims or 0,0,1e12) or (p.Quests.Achievements.SupplyClaims or 0)*C.SupplyContract.Goal>(p.Quests.Achievements.Counters.Unloaded or 0) then return false,'InvalidSupplyClaims' end
	return true,nil
end
function P.Reconcile(raw:any,uid:number,now:number,construction:any?): (any,string?)
 if raw==nil then return P.New(uid,now,nil,construction),nil end
 if type(raw)~='table' or raw.OwnerUserId~=uid then return nil,'SchemaOrOwnerMismatch' end
 -- Existing V4 is never projected into old free-room schema or repaired with
 -- fictitious owned parts. A disabled server refuses that profile safely.
 if raw.SchemaVersion==C.ConstructionSchemaVersion then
  local v=raw
  if construction and type(raw.Aquarium)=='table'and type(raw.Aquarium.Construction)=='table'and raw.Aquarium.Construction.CatalogVersion==construction.PriorCatalogVersion then
   v=P.Copy(raw);local called,ok,why=pcall(construction.UpgradePriorEdition,construction,v);if not called then return nil,'InvalidPriorConstructionEdition'end;if not ok then return nil,why end
  end
  local ok,why=P.Validate(v,uid,construction);if not ok then return nil,why end;return P.Copy(v),nil
 end
 if type(raw.Aquarium)=='table'and raw.Aquarium.Construction~=nil then return nil,'UnexpectedOldConstructionState'end
 -- One copy, then ordered deterministic additive migration. Never rerun the
 -- starter grant on V2, nor overwrite a newer schema during rollback.
 local v=P.Copy(raw)
 if v.SchemaVersion==1 and v.Gear==nil and type(v.OwnedFrames)=='table' then
  v.SchemaVersion=2;v.Gear=Gear.NewLegacy(uid)
  for frameId in pairs(v.OwnedFrames)do if frameId~='GUPPY-01'then v.Gear.Loadouts[frameId]={}end end
 end
 -- V2 -> V3 fixed frame-included gear. Strict legacy validation first;
 -- preserve every old item/level/proficiency, coins, receipts and serials.
 -- A V3 mismatch is corruption, not an occasion to auto-reassign gear.
 if v.SchemaVersion==2 then
  local ok,why=Gear.MigrateLegacy(v,uid);if not ok then return nil,why end
  v.SchemaVersion=C.SchemaVersion
 end
 if v.SchemaVersion==C.SchemaVersion then
  if type(v.Aquarium)=='table' and v.Aquarium.Accreditation==nil then v.Aquarium.Accreditation=0 end
  if v.FinalizedExpeditions==nil then v.FinalizedExpeditions={}end
  if type(v.Specimens)=='table'then for _,specimen in pairs(v.Specimens)do if type(specimen)=='table'and specimen.MassGrams==nil then specimen.MassGrams=C.SpecimenMassGrams(specimen.SpeciesId,specimen.SizeClass,specimen.Count,specimen.SchoolSizes)end end end
  if v.Trophies==nil then v.Trophies={}end
  if v.Tutorial==nil then v.Tutorial={Skipped=false}end
  if v.DailyRewards==nil then v.DailyRewards={Claims=0,LastClaimDay=-1}end
  -- Existing period keys/progress/claims remain untouched; only the next
  -- rollover starts the new template version. No fabricated prior monthly
  -- progress, and no destructive migration of completed legacy rewards.
  if type(v.Quests)=='table'then
   for _,kind in ipairs({'Daily','Weekly'})do local q=v.Quests[kind];if type(q)=='table'and q.Version==nil then q.Version=1 end end
   if v.Quests.Monthly==nil then v.Quests.Monthly=P.NewQuestPeriod(v,'Monthly',P.Month(now))end
   if v.Quests.Archived==nil then v.Quests.Archived={}end
   if v.Quests.ArchiveSerial==nil then v.Quests.ArchiveSerial=0 end
  end
  if v.Preferences==nil then v.Preferences=C.NewPreferences(v.Migration and v.Migration.CompatibleSettings)elseif type(v.Preferences)=='table' and v.Preferences.GamepadPreset==nil then v.Preferences.GamepadPreset='Standard' end
  -- Reconcile only an absent, exact legacy 14-action or exact current
  -- 15-action control map. Reject corrupt controls instead of silently
  -- discarding remaps; all economy data, receipts and other fields survive.
  local bindings,bindingReason=C.ReconcileBindings(v.ControlBindings)
  if not bindings then return nil,bindingReason end
  v.ControlBindings=bindings
  if v.Analytics==nil then v.Analytics={FirstPlayDay=P.Day(now),LastVisitDay=-1,Visits=0,Day1Returned=false,HistoricalUnknown=true}end
  if type(v.OwnedFrames)=='table'then for _,f in pairs(v.OwnedFrames)do if type(f)=='table' and f.OwnedModules==nil and type(f.Modules)=='table'then f.OwnedModules=P.Copy(f.Modules)end end end
 end
 -- Durable independent high-water evidence survives sales and receipt
 -- eviction. Add it to compatible older profiles using every surviving
 -- proof and the current valid counter; never lower an already saved high
 -- or a valid NextSpecimen. An erased pre-migration history cannot prove
 -- forgotten IDs, so only known evidence is used, never guessed records.
 local validated=false
 if v.SchemaVersion==C.SchemaVersion and P.Int(v.NextSpecimen,1,1e12)
  and type(v.Specimens)=='table'and type(v.Receipts)=='table'
  and (v.SpecimenHighWater==nil or P.Int(v.SpecimenHighWater,0,1e12))then
  -- A current, already aligned counter that passes full validation has
  -- proved all surviving ID evidence <= high-water. The previous repair
  -- would be the identity operation. Any invalid/legacy candidate takes
  -- the original repair path, preserving exhaustion and failure reasons.
  if v.SpecimenHighWater==v.NextSpecimen-1 and type(v.ReceiptOrder)=='table' and #v.ReceiptOrder>=32 then
   local called,ok=pcall(function():boolean local valid=P.Validate(v,uid);return valid end);validated=called and ok==true
  end
  if not validated then
   local maximum=math.max(v.SpecimenHighWater or 0,v.NextSpecimen-1,P.HighestKnownSpecimenSerial(v))
   if maximum>=1e12 then return nil,'SpecimenCounterExhausted'end
   v.SpecimenHighWater=maximum;v.NextSpecimen=math.max(v.NextSpecimen,maximum+1)
  end
 end
 local ok:boolean=true;local reason:string?=nil
 if not validated then ok,reason=P.Validate(v,uid);if not ok then return nil,reason end end
 if construction~=nil then
  local migrated,why=construction:MigrateLegacy(v);if not migrated then return nil,why end
  ok,reason=P.Validate(migrated,uid,construction);if not ok then return nil,reason end;return migrated,nil
 end
 return v,nil
end
function P.Remember(p:any,key:string,fingerprint:string,result:any)
	if p.Receipts[key] then return end
	p.Receipts[key]={Fingerprint=fingerprint,Result=P.Copy(result),Revision=p.Revision}
	table.insert(p.ReceiptOrder,key)
	while #p.ReceiptOrder>P.MaxReceipts do local k=table.remove(p.ReceiptOrder,1); p.Receipts[k]=nil end
end
return P
