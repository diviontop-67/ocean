--!strict
-- Pure schema/reconciliation. Never point this schema at either legacy store.
local C = if script and script.Parent then require(script.Parent:WaitForChild('AquariumCatalog')) else require('./AquariumCatalog')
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
local function newCounter(key: number): any return {Key=key,Counters={},Claims={}} end
function P.New(uid: number,now: number,migration: any?): any
	local tanks={}; for _,id in ipairs(C.Rooms.StarterHall.Tanks) do tanks[id]=P.Copy(C.Tanks[id]) end
	return {
		SchemaVersion=C.SchemaVersion, OwnerUserId=uid, Revision=0, NextSequence=1, NextSpecimen=1,
		Migration=migration or {Version=1,Status='Unverified'},
		Coins=C.StartCoins, ResearchStars=0,Tier=1, ActiveFrame='GUPPY-01',
		OwnedFrames={['GUPPY-01']={Rank=1,Level=1,XP=0,LifetimeXP=0,Modules={}}},
		Specimens={},FishIndex={},FirstExhibits={},Milestones={},
		Aquarium={Name='Stormglass Aquarium',XP=0,Level=1,Rooms={StarterHall=true},Tanks=tanks,Decorations={},Treats=0,TreatUntil={},
		 VisitorsToday=0,VisitorDay=P.Day(now),LifetimeVisitors=0,VisitorSeconds=0,UnclaimedCoins=0,LastIncomeAt=now},
		Quests={Daily=newCounter(P.Day(now)),Weekly=newCounter(P.Week(now)),Achievements={Counters={},Claims={},SupplyClaims=0}},
		Receipts={},ReceiptOrder={}
	}
end
local function count(t:any): number local n=0; for _ in pairs(t) do n+=1 end; return n end
function P.PodCounts(p:any): (number,number)
	local n,b=0,0; for _,s in pairs(p.Specimens) do if s.Location=='Pod' then if C.Species[s.SpeciesId].Apex then b+=1 else n+=1 end end end; return n,b
end
function P.PodCapacity(p:any): (number,number)
	local f=C.Frames[p.ActiveFrame]; local owned=p.OwnedFrames[p.ActiveFrame]; if not f or not owned then return 0,0 end
	return f.Pods+(if owned.Modules.PodRack then 1 else 0),f.LargePods
end
function P.Validate(p:any,uid:number): (boolean,string?)
	if type(p)~='table' or p.SchemaVersion~=C.SchemaVersion or p.OwnerUserId~=uid then return false,'SchemaOrOwnerMismatch' end
	if not P.Int(p.Coins,0,1e12) or not P.Int(p.ResearchStars,0,10000) or not P.Int(p.Tier,1,4) or not P.Int(p.Revision,0,1e12) or not P.Int(p.NextSequence,1,1e12) or not P.Int(p.NextSpecimen,1,1e12) then return false,'InvalidEconomy' end
	if type(p.OwnedFrames)~='table' or not p.OwnedFrames['GUPPY-01'] or not p.OwnedFrames[p.ActiveFrame] or type(p.Specimens)~='table' or type(p.FishIndex)~='table' or type(p.FirstExhibits)~='table' or type(p.Milestones)~='table' then return false,'MissingOwnedData' end
	for id,frame in pairs(p.OwnedFrames) do
		if not C.Frames[id] or C.Frames[id].Tier>p.Tier or type(frame)~='table' or not P.Int(frame.Rank,1,3) or not P.Int(frame.Level,1,5) or not P.Int(frame.XP,0,1e12) or not P.Int(frame.LifetimeXP,frame.XP,1e12) or type(frame.Modules)~='table' or count(frame.Modules)>frame.Rank+1 then return false,'InvalidFrame' end
		for m,g in pairs(frame.Modules) do if not C.Utility[m] or not P.Int(g,1,frame.Rank) or (C.Utility[m].Pressure and not C.Frames[id].Pressure) or (C.Utility[m].FrameId and C.Utility[m].FrameId~=id) then return false,'InvalidUtility' end end
	end
	local a=p.Aquarium
	if type(a)~='table' or type(a.Name)~='string' or #a.Name<1 or #a.Name>40 or not P.Int(a.XP,0,1e12) or a.Level~=C.GetLevel(a.XP) or type(a.Rooms)~='table' or a.Rooms.StarterHall~=true or type(a.Tanks)~='table' or type(a.Decorations)~='table' or type(a.TreatUntil)~='table' or not P.Int(a.Treats,0,C.Treat.MaxOwned) or not P.Int(a.VisitorsToday,0,1e9) or not P.Int(a.VisitorDay,0,1e9) or not P.Int(a.LifetimeVisitors,0,1e12) or not P.Int(a.VisitorSeconds,0,59) or not P.Int(a.UnclaimedCoins,0,1e12) or not P.Int(a.LastIncomeAt,0,1e12) then return false,'InvalidAquarium' end
	for roomId,unlocked in pairs(a.Rooms) do
		local r=C.Rooms[roomId]; if not r or unlocked~=true then return false,'InvalidRoom' end
		for _,id in ipairs(r.Tanks) do if not a.Tanks[id] then return false,'MissingRoomTank' end end
	end
	local assigned={}
	for id,t in pairs(a.Tanks) do
		local canonical=C.Tanks[id]; if not canonical or not a.Rooms[canonical.RoomId] or type(t)~='table' then return false,'InvalidTank' end
		if t.RoomId~=canonical.RoomId or t.WaterType~=canonical.WaterType or t.SizeClass~=canonical.SizeClass then return false,'ModifiedTankCatalog' end
		if t.SpecimenId~=nil then
			local s=p.Specimens[t.SpecimenId]
			if not s or assigned[t.SpecimenId] or s.Location~='Exhibited' or s.TankId~=id or not C.Compatible(s.SpeciesId,s.SizeClass,id) then return false,'InvalidAssignment' end
			assigned[t.SpecimenId]=true
		end
	end
	if count(p.Specimens)>C.SpecimenCap then return false,'TooManySpecimens' end
	for id,s in pairs(p.Specimens) do
		if not P.Id(id) or type(s)~='table' or s.Id~=id or not C.Species[s.SpeciesId] or not C.SizeOrder[s.SizeClass] or not P.Int(s.Count,1,7) or not P.Int(s.CapturedAt,0,1e12) or (s.Quality~='Secure' and s.Quality~='Perfect') then return false,'InvalidSpecimen' end
		if s.Location=='Exhibited' then if not assigned[id] then return false,'DanglingExhibit' end
		elseif s.Location=='Stored' or s.Location=='Pod' then if s.TankId~=nil or assigned[id] then return false,'DuplicateLocation' end
		else return false,'InvalidLocation' end
		if s.Count>1 and s.SpeciesId=='MIREMAW' then return false,'InvalidSchool' end
		if not p.FishIndex[s.SpeciesId] then return false,'MissingFishIndex' end
	end
	for species,id in pairs(p.FishIndex) do if not C.Species[species] or type(id)~='table' or not P.Int(id.FirstAt,0,1e12) or not C.SizeOrder[id.BestSize] or not P.Int(id.Count,1,1e12) then return false,'InvalidFishIndex' end end
	local pods,boss=P.PodCounts(p); local maxPods,maxBoss=P.PodCapacity(p); if pods>maxPods or boss>maxBoss then return false,'PodOverflow' end
	if a.FeaturedSpecimenId~=nil and not assigned[a.FeaturedSpecimenId] then return false,'InvalidFeatured' end
	for socket,d in pairs(a.Decorations) do if not C.DecorationSockets[socket] or not a.Rooms[C.DecorationSockets[socket]] or type(d)~='table' or not C.Decorations[d.DecorId] or not P.Int(d.Rotation,0,270) or d.Rotation%90~=0 then return false,'InvalidDecor' end end
	for specimen,ends in pairs(a.TreatUntil) do if not assigned[specimen] or not P.Int(ends,0,1e12) then return false,'InvalidTreat' end end
	if type(p.Quests)~='table' or type(p.Receipts)~='table' or type(p.ReceiptOrder)~='table' or #p.ReceiptOrder>P.MaxReceipts then return false,'InvalidHistory' end
	for _,k in ipairs({'Daily','Weekly','Achievements'}) do local q=p.Quests[k]; if type(q)~='table' or type(q.Counters)~='table' or type(q.Claims)~='table' then return false,'InvalidQuests' end; for _,n in pairs(q.Counters) do if not P.Int(n,0,1e12) then return false,'InvalidQuestCounter' end end end
 if not P.Int(p.Quests.Achievements.SupplyClaims or 0,0,1e12) or (p.Quests.Achievements.SupplyClaims or 0)*C.SupplyContract.Goal>(p.Quests.Achievements.Counters.Unloaded or 0) then return false,'InvalidSupplyClaims' end
	return true,nil
end
function P.Reconcile(raw:any,uid:number,now:number): (any,string?)
	if raw==nil then return P.New(uid,now),nil end
	-- Existing valid v1 accounts remain exact; unknown/newer/malformed records
	-- fail closed. Never convert old Marks or fish catches into new Coins.
	local ok,reason=P.Validate(raw,uid)
	if not ok then return nil,reason end
	return P.Copy(raw),nil
end
function P.Remember(p:any,key:string,fingerprint:string,result:any)
	if p.Receipts[key] then return end
	p.Receipts[key]={Fingerprint=fingerprint,Result=P.Copy(result),Revision=p.Revision}
	table.insert(p.ReceiptOrder,key)
	while #p.ReceiptOrder>P.MaxReceipts do local k=table.remove(p.ReceiptOrder,1); p.Receipts[k]=nil end
end
return P
