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
function P.New(uid: number,now: number,migration: any?): any
	local tanks={}; for _,id in ipairs(C.Rooms.StarterHall.Tanks) do tanks[id]=P.Copy(C.Tanks[id]) end
	local p:any = {
		SchemaVersion=C.SchemaVersion, OwnerUserId=uid, Revision=0, NextSequence=1, NextSpecimen=1,
		Migration=migration or {Version=1,Status='Unverified'},
		Coins=C.StartCoins, ResearchStars=0,Tier=1, ActiveFrame='GUPPY-01',
		OwnedFrames={['GUPPY-01']={Rank=1,Level=1,XP=0,LifetimeXP=0,Modules={},OwnedModules={}}},
		Specimens={},FishIndex={},FirstExhibits={},Milestones={},Trophies={},Gear=Gear.New(uid),Tutorial={Skipped=false},DailyRewards={Claims=0,LastClaimDay=-1},Preferences=C.NewPreferences(migration and migration.CompatibleSettings),ControlBindings=C.NewBindings(),Analytics={FirstPlayDay=P.Day(now),LastVisitDay=-1,Visits=0,Day1Returned=false,HistoricalUnknown=false},
		Aquarium={Name='Stormglass Aquarium',XP=0,Level=1,Accreditation=0,Rooms={StarterHall=true},Tanks=tanks,Decorations={},Treats=0,TreatUntil={},
		 VisitorsToday=0,VisitorDay=P.Day(now),LifetimeVisitors=0,VisitorSeconds=0,UnclaimedCoins=0,LastIncomeAt=now},
		Quests={Achievements={Counters={},Claims={},SupplyClaims=0},Archived={},ArchiveSerial=0},
		Receipts={},ReceiptOrder={},FinalizedExpeditions={}
	}
 p.Quests.Daily=P.NewQuestPeriod(p,'Daily',P.Day(now));p.Quests.Weekly=P.NewQuestPeriod(p,'Weekly',P.Week(now));p.Quests.Monthly=P.NewQuestPeriod(p,'Monthly',P.Month(now));return p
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
function P.Validate(p:any,uid:number): (boolean,string?)
	if type(p)~='table' or p.SchemaVersion~=C.SchemaVersion or p.OwnerUserId~=uid then return false,'SchemaOrOwnerMismatch' end
	if not P.Int(p.Coins,0,1e12) or not P.Int(p.ResearchStars,0,10000) or not P.Int(p.Tier,1,4) or not P.Int(p.Revision,0,1e12) or not P.Int(p.NextSequence,1,1e12) or not P.Int(p.NextSpecimen,1,1e12) then return false,'InvalidEconomy' end
	if type(p.OwnedFrames)~='table' or not p.OwnedFrames['GUPPY-01'] or not p.OwnedFrames[p.ActiveFrame] or type(p.Specimens)~='table' or type(p.FishIndex)~='table' or type(p.FirstExhibits)~='table' or type(p.Milestones)~='table' then return false,'MissingOwnedData' end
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
	if type(a)~='table' or type(a.Name)~='string' or #a.Name<1 or #a.Name>40 or not P.Int(a.XP,0,1e12) or a.Level~=C.GetLevel(a.XP) or not Growth.ValidTier(a.Accreditation) or type(a.Rooms)~='table' or a.Rooms.StarterHall~=true or type(a.Tanks)~='table' or type(a.Decorations)~='table' or type(a.TreatUntil)~='table' or not P.Int(a.Treats,0,C.Treat.MaxOwned) or not P.Int(a.VisitorsToday,0,1e9) or not P.Int(a.VisitorDay,0,1e9) or not P.Int(a.LifetimeVisitors,0,1e12) or not P.Int(a.VisitorSeconds,0,59) or not P.Int(a.UnclaimedCoins,0,1e12) or not P.Int(a.LastIncomeAt,0,1e12) then return false,'InvalidAquarium' end
	for roomId,unlocked in pairs(a.Rooms) do
		local r=C.Rooms[roomId]; if not r or unlocked~=true then return false,'InvalidRoom' end
		for _,id in ipairs(r.Tanks) do if not a.Tanks[id] then return false,'MissingRoomTank' end end
	end
	local assigned={}
	for id,t in pairs(a.Tanks) do
		local canonical=C.Tanks[id]; if not canonical or not a.Rooms[canonical.RoomId] or type(t)~='table' then return false,'InvalidTank' end
		if t.RoomId~=canonical.RoomId or (if canonical.SelectableWater then t.WaterType~='Freshwater' and t.WaterType~='Saltwater' else t.WaterType~=canonical.WaterType) or t.SizeClass~=canonical.SizeClass then return false,'ModifiedTankCatalog' end
		if t.SpecimenId~=nil then
			local s=p.Specimens[t.SpecimenId]
			if not s or assigned[t.SpecimenId] or s.Location~='Exhibited' or s.TankId~=id or not C.Compatible(s.SpeciesId,C.SchoolBestSize(s.SizeClass,s.Count,s.SchoolSizes) or s.SizeClass,id,t.WaterType) then return false,'InvalidAssignment' end
			assigned[t.SpecimenId]=true
		end
	end
	if count(p.Specimens)>C.SpecimenCap then return false,'TooManySpecimens' end
	for id,s in pairs(p.Specimens) do
		if not P.Id(id) or type(s)~='table' or s.Id~=id or not C.Species[s.SpeciesId] or not C.SizeOrder[s.SizeClass] or not P.Int(s.Count,1,7) or not P.Int(s.CapturedAt,0,1e12) or (s.Quality~='Secure' and s.Quality~='Perfect') then return false,'InvalidSpecimen' end
		if s.MassGrams~=C.SpecimenMassGrams(s.SpeciesId,s.SizeClass,s.Count,s.SchoolSizes) or not P.Int(s.MassGrams,1,1000000) then return false,'InvalidSpecimenMass' end
        if s.ExpeditionId~=nil and not P.ExpeditionParts(s.ExpeditionId,uid) then return false,'InvalidExpedition' end
        if s.Location=='Exhibited' then if not assigned[id] then return false,'DanglingExhibit' end
		elseif s.Location=='Stored' or s.Location=='Pod' or s.Location=='CrashEscrow' then if s.TankId~=nil or assigned[id] then return false,'DuplicateLocation' end
		else return false,'InvalidLocation' end
		if s.Count>1 and s.SpeciesId=='MIREMAW' then return false,'InvalidSchool' end
		if not p.FishIndex[s.SpeciesId] then return false,'MissingFishIndex' end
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
	if type(p.Quests)~='table' or type(p.Receipts)~='table' or type(p.ReceiptOrder)~='table' or #p.ReceiptOrder>P.MaxReceipts then return false,'InvalidHistory' end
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
function P.Reconcile(raw:any,uid:number,now:number): (any,string?)
 if raw==nil then return P.New(uid,now),nil end
 if type(raw)~='table' or raw.OwnerUserId~=uid then return nil,'SchemaOrOwnerMismatch' end
 -- One copy, then ordered deterministic additive migration. Never rerun the
 -- starter grant on V2, nor overwrite a newer schema during rollback.
 local v=P.Copy(raw)
 if v.SchemaVersion==1 and v.Gear==nil and type(v.OwnedFrames)=='table' then
  v.SchemaVersion=C.SchemaVersion;v.Gear=Gear.New(uid)
  for frameId in pairs(v.OwnedFrames)do if frameId~='GUPPY-01'then v.Gear.Loadouts[frameId]={}end end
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
 local ok,reason=P.Validate(v,uid);if not ok then return nil,reason end
 return v,nil
end
function P.Remember(p:any,key:string,fingerprint:string,result:any)
	if p.Receipts[key] then return end
	p.Receipts[key]={Fingerprint=fingerprint,Result=P.Copy(result),Revision=p.Revision}
	table.insert(p.ReceiptOrder,key)
	while #p.ReceiptOrder>P.MaxReceipts do local k=table.remove(p.ReceiptOrder,1); p.Receipts[k]=nil end
end
return P
