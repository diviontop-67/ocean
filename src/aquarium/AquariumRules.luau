--!nonstrict
-- Pure server-side aquarium and progression mutations, no Roblox transport.
local C=if script and script.Parent then require(script.Parent:WaitForChild('AquariumCatalog')) else require('./AquariumCatalog')
local P=if script and script.Parent then require(script.Parent:WaitForChild('AquariumProfile')) else require('./AquariumProfile')
local Gear=if script and script.Parent then require(script.Parent:WaitForChild('GearCatalog')) else require('./GearCatalog')
local Growth=if script and script.Parent then require(script.Parent:WaitForChild('LateAquariumGrowth')) else require('./LateAquariumGrowth')
local R={}
local function count(t) local n=0; for _ in pairs(t) do n+=1 end; return n end
local function addXP(p,xp) p.Aquarium.XP+=xp; p.Aquarium.Level=C.GetLevel(p.Aquarium.XP) end
local function frameXP(p,xp) local f=p.OwnedFrames[p.ActiveFrame]; f.XP+=xp; f.LifetimeXP+=xp end
local recurring={'Daily','Weekly','Monthly'}
local function periodKey(kind,now)
 return if kind=='Daily'then P.Day(now)elseif kind=='Weekly'then P.Week(now)else P.Month(now)
end
local function archiveCompleted(p,kind,period)
 -- Fixed canonical buckets, not a growing per-date history. Rewards are
 -- snapshotted at rollover; completed unclaimed work never expires. Each
 -- new bucket revision is global and monotonic, even after deleting a claim.
 for _,q in ipairs(C.QuestTemplates(kind,period.Key,period.Version,period.FocusZone))do
  if not period.Claims[q.Id]and C.QuestProgress(q,period.Counters)>=q.Goal then
   local bucket=kind..':'..q.Id;local archive=p.Quests.Archived
   local row=archive[bucket]or {Count=0,Coins=0,XP=0}
   p.Quests.ArchiveSerial+=1;row.Revision=p.Quests.ArchiveSerial;row.Count+=1;row.Coins+=q.Coins or 0;row.XP+=q.XP or 0;archive[bucket]=row
  end
 end
end
local function periods(p,now)
	local day=P.Day(now)
 for _,kind in ipairs(recurring)do
  local q=p.Quests[kind];local key=periodKey(kind,now)
  if key>q.Key then archiveCompleted(p,kind,q);p.Quests[kind]=P.NewQuestPeriod(p,kind,key)end
 end
	if day>p.Aquarium.VisitorDay then p.Aquarium.VisitorDay=day; p.Aquarium.VisitorsToday=0 end
end
local function counter(p,key,amount,now)
	if amount<=0 then return end
	periods(p,now)
	for _,period in ipairs({'Daily','Weekly','Monthly','Achievements'}) do
		local q=p.Quests[period]
		if period=='Achievements' or q.Key==periodKey(period,now) then
			q.Counters[key]=math.min(1e12,(q.Counters[key] or 0)+amount)
		end
	end
end
local function once(p,key,stars,xp)
	if p.Milestones[key] then return false end
	p.Milestones[key]=true; p.ResearchStars+=stars or 0; addXP(p,xp or 0); return true
end
local function hasEvent(p) for id in pairs(C.EventIds) do if p.Milestones['Event:'..id] then return true end end; return false end
function R.PressurePrepared(p)
 for _,frame in pairs(p.OwnedFrames) do if frame.Rank>=2 and (frame.Modules.ShieldCapacitor or 0)>=1 then return true end end
 return false
end
function R.UpdateTier(p,now)
 if R.PressurePrepared(p) then once(p,'PressurePrepared',0,0) end
 local t=p.Tier
	if t==1 and p.ResearchStars>=5 and p.FishIndex.PEBBLEFIN and p.FishIndex.DARTFIN and p.FishIndex.BRISTLEBACK then p.Tier=2; counter(p,'Tier2',1,now) end
	if p.Tier==2 and p.ResearchStars>=10 and hasEvent(p) and p.Aquarium.Rooms.ReefWing then p.Tier=3 end
	if p.Tier==3 and p.ResearchStars>=16 and p.Milestones.DeepGrottoSurvey and p.Milestones.PressurePrepared then p.Tier=4 end
end
function R.Forecast(p,at,includeShares)
	local a=p.Aquarium; local points,cap=0,0;local shares=if includeShares then {}else nil
	local construction=a.Construction;local publicRooms=if construction then construction.PublicRooms else a.Rooms
	for roomId in pairs(publicRooms) do cap+=C.Rooms[roomId].Flow end
	for id,t in pairs(a.Tanks) do
		if construction and construction.PublicTanks[id]~=true then continue end
		for _,sid in ipairs(C.Occupancy.ReadIds(t)or {})do
		local s=p.Specimens[sid]
		if s then
			local species=C.Species[s.SpeciesId]; local room=C.Tanks[id].RoomId
			local theme=0
			for socket,d in pairs(a.Decorations) do if C.DecorationSockets[socket]==room then
				local tag=C.Decorations[d.DecorId].Theme; if tag==species.Water or (tag=='Deep' and species.Deep) then theme+=1 end
			end end
			local size=C.SpecimenSize(s.SpeciesId,s.SizeClass)
			local fit=if size==C.Tanks[id].MaxSize or (size and size+1==C.Tanks[id].MaxSize) then 1 else 0
			-- School token occupies one slot and has one attraction contribution;
			-- count metadata never multiplies persistent attraction indefinitely.
			local contribution=species.Attraction+C.SizeAppeal[s.SizeClass]+fit+math.min(2,theme)
			if (a.TreatUntil[s.Id] or 0)>at then contribution+=C.Treat.Bonus end
			points+=contribution
			if shares then table.insert(shares,{Id=s.Id,Points=contribution})end
		end
		end
	end
	local visitors=math.min(cap,math.floor(points/3))
	local ticket=Growth.Ticket(p);local rate=visitors*ticket;local allocations=nil
 -- A display-only allocation of the same capped base pool. Integer largest
 -- remainder, with deterministic specimen-id tie breaks; a school counts
 -- once just as it does in the existing visitor forecast. No extra wallet.
 if shares then
  allocations={};local distributed=0
  if points>0 then
   for _,row in ipairs(shares)do
    local numerator=rate*row.Points;local amount=math.floor(numerator/points)
    row.Remainder=numerator%points;allocations[row.Id]=amount;distributed+=amount
   end
   table.sort(shares,function(x,y)return if x.Remainder==y.Remainder then x.Id<y.Id else x.Remainder>y.Remainder end)
   for i=1,rate-distributed do local row=shares[i];allocations[row.Id]+=1 end
  end
 end
	return {AttractionPoints=points,RoomFlowCap=cap,VisitorsPerMin=visitors,CoinsPerMin=rate,Ticket=ticket,EstimatedCoinsPerMin=allocations}
end
function R.Accrue(p,now)
	local a=p.Aquarium; now=math.max(a.LastIncomeAt,math.floor(now)); local start=a.LastIncomeAt
	local stop=math.min(now,start+C.OfflineCapSeconds)
	local totalVisitors=0; local earned=0
	-- At most 6h, so one midnight boundary and bounded exhibit treat expiries.
	while start<stop do
		periods(p,start)
		local finish=math.min(stop,(P.Day(start)+1)*86400)
		for _,expires in pairs(a.TreatUntil) do if expires>start and expires<finish then finish=expires end end
		local rate=R.Forecast(p,start).VisitorsPerMin
		local units=a.VisitorSeconds+rate*(finish-start)
		local visits=math.floor(units/60); a.VisitorSeconds=units%60
		if visits>0 then
			a.LifetimeVisitors=math.min(1e12,a.LifetimeVisitors+visits);totalVisitors+=visits;earned+=visits*Growth.Ticket(p)
			if a.VisitorDay==P.Day(start) then a.VisitorsToday+=visits end
			counter(p,'Visitors',visits,start)
		end
		start=finish
	end
	earned=math.min(earned,math.max(0,Growth.MaxCoins-p.Coins-a.UnclaimedCoins));a.UnclaimedCoins+=earned;a.LastIncomeAt=now
	for id,expires in pairs(a.TreatUntil) do if expires<=now then a.TreatUntil[id]=nil end end
	periods(p,now)
	for _,m in ipairs(C.VisitorMilestones) do if a.LifetimeVisitors>=m[1] then once(p,if m[1]==10 then 'FirstVisitorMilestone' else 'Visitors:'..m[1],0,m[2]) end end
	return earned,totalVisitors
end
local function unlockRoom(p,id,waterChoice)
	local r=C.Rooms[id]; p.Aquarium.Rooms[id]=true
	for _,tankId in ipairs(r.Tanks)do local t=P.Copy(C.Tanks[tankId]);if t.SelectableWater and waterChoice then t.WaterType=waterChoice end;p.Aquarium.Tanks[tankId]=t end
end
local function clearTank(p,s)
	if s.TankId then assert(C.Occupancy.Remove(p.Aquarium.Tanks[s.TankId],s.Id),'InvalidAssignment')end
	if p.Aquarium.FeaturedSpecimenId==s.Id then p.Aquarium.FeaturedSpecimenId=nil end
	p.Aquarium.TreatUntil[s.Id]=nil; s.TankId=nil
end
function R.SpecimenPrice(s)
	return C.SchoolSaleCoins(s.SpeciesId,s.SizeClass,s.Count,s.SchoolSizes)
end
-- Keep any capped, one-time boss award until a committed spend frees space.
local function settleMiremaw(p)
 local due=p.MiremawCoinsDue
 if not due then return end
 local balance,paid=Growth.AddCoins(p.Coins,due)
 p.Coins=balance
 p.MiremawCoinsDue=if paid<due then due-paid else nil
end
local function spend(p,cost) if p.Coins<cost then return false end; p.Coins-=cost; return true end
function R.QuestView(p)
	local out={Daily={},Weekly={},Monthly={},Achievements={},Archived={},DailyKey=p.Quests.Daily.Key,WeeklyKey=p.Quests.Weekly.Key,MonthlyKey=p.Quests.Monthly.Key}
	for _,kind in ipairs({'Daily','Weekly','Monthly','Achievements'})do
  local source=p.Quests[kind];local list=C.QuestTemplates(kind,source.Key,source.Version,source.FocusZone)
		for _,q in ipairs(list) do
			local progress=C.QuestProgress(q,source.Counters)
			table.insert(out[kind],{Id=q.Id,Name=q.Name,Goal=q.Goal,Progress=progress,Claimed=source.Claims[q.Id]==true,Coins=q.Coins or 0,XP=q.XP or 0,PeriodKey=source.Key,ZoneId=q.ZoneId,Detail=C.QuestProgressDetail(q,source.Counters),ProgressUnit=q.ProgressUnit})
		end
	end
 for bucket,row in pairs(p.Quests.Archived)do
  local kind,id=string.match(bucket,'^(%a+):([%w_]+)$');local q=C.QuestDefinition(kind,id)
  if q then table.insert(out.Archived,{Kind='Archived',Id=bucket,Name=q.Name,Goal=row.Count,Progress=row.Count,Count=row.Count,Claimed=false,Coins=row.Coins,XP=row.XP,PeriodKey=row.Revision,ArchiveSourceKind=kind,Archived=true})end
 end
 table.sort(out.Archived,function(x,y)return x.PeriodKey<y.PeriodKey end)
 local q=C.SupplyContract; local ach=p.Quests.Achievements; local claimed=ach.SupplyClaims or 0
 table.insert(out.Achievements,{Id=q.Id,Name=q.Name,Goal=q.Goal,Progress=math.min(q.Goal,math.max(0,(ach.Counters.Unloaded or 0)-claimed*q.Goal)),Claimed=false,Coins=0,XP=q.XP,PeriodKey=claimed+1,Repeatable=true})
 return out
end
function R.UnlockView(p)
 local frames,rooms={},{}
 for id,c in pairs(C.Frames) do
  local missing={}; local tier=c.Tier
  if p.Tier<tier then
   if p.ResearchStars<C.TierStars[tier] then table.insert(missing,{Kind='ResearchStars',Current=p.ResearchStars,Required=C.TierStars[tier]}) end
   if tier>=2 then for _,sp in ipairs({'PEBBLEFIN','DARTFIN','BRISTLEBACK'}) do if not p.FishIndex[sp] then table.insert(missing,{Kind='Species',Id=sp}) end end end
   if tier>=3 then if not hasEvent(p) then table.insert(missing,{Kind='EventRequired'}) end; if not p.Aquarium.Rooms.ReefWing then table.insert(missing,{Kind='Room',Id='ReefWing'}) end end
   if tier>=4 then if not p.Milestones.DeepGrottoSurvey then table.insert(missing,{Kind='Survey',Id='DeepGrottoSurvey'}) end; if not R.PressurePrepared(p) then table.insert(missing,{Kind='FrameRankIIShieldCapacitor'}) end end
  end
  local owned=p.OwnedFrames[id]
  local info={Role=c.Role,RoleDescription=c.RoleDescription,Tier=tier,Price=c.Price,ResearchStarsRequired=C.TierStars[tier],Owned=owned~=nil,Unlocked=p.Tier>=tier,Missing=missing}
  local mg,lmg=C.GetPodMassCapacity(id,owned or {Modules={}});info.PodMassCapacityKg=mg/1000;info.LargePodMassCapacityKg=lmg/1000;info.PodCapacity=c.Pods+(if owned then C.GetUtilityModifiers(id,owned).OrdinaryPodBonus else 0);info.LargePodCapacity=c.LargePods
  if owned then info.Tuning=C.GetUtilityModifiers(id,owned);info.NextLevelXP=C.FrameLevelXP[owned.Level];info.NextLevelCost=C.FrameLevelCost[owned.Level];info.NextRankCost=C.RankCost[owned.Rank+1];info.UtilitySlots=owned.Rank+1 end
  frames[id]=info
 end
 for id,r in pairs(C.Rooms) do
  local missing={}; if p.Aquarium.Level<r.Level and not r.Boss then table.insert(missing,{Kind='AquariumLevel',Current=p.Aquarium.Level,Required=r.Level}) end
  if r.Requires and not p.Aquarium.Rooms[r.Requires] then table.insert(missing,{Kind='Room',Id=r.Requires}) end
  if r.Survey and not p.Milestones[r.Survey] then table.insert(missing,{Kind='Survey',Id=r.Survey}) end
  if r.Boss and not p.Milestones.Miremaw then table.insert(missing,{Kind='MiremawCapture'}) end
  rooms[id]={Cost=r.Cost,Level=r.Level,Owned=p.Aquarium.Rooms[id]==true,Preview=r.Preview==true,WaterChoice=r.WaterChoice==true,WaterTypes=if r.WaterChoice then {'Freshwater','Saltwater'}else nil,Missing=missing,CanBuy=p.Aquarium.Construction==nil and not p.Aquarium.Rooms[id] and not r.Preview and not r.Boss and #missing==0 and p.Coins>=r.Cost}
 end
 return frames,rooms
end
local function blocksOwnerDuringCrash(escrow:any,action:string):boolean return not not escrow and action~='ResolveCrash'end
function R.ApplyOwner(p,action:string,d,now,authority)
	local a=p.Aquarium
	if blocksOwnerDuringCrash(p.CrashRecovery,action) then return false,'CrashRecoveryRequired' end
	if type(d)~='table' then return false,'BadPayload' end
	if a.Construction and (action=='BuyRoom'or action=='BuyTank'or action=='RemoveTank')then return false,'GranularConstructionRequired'end
	if action=='BuyConstructionPiece'and (not a.Construction or type(authority)~='table'or authority.ConstructionPieceVerified~=true or type(authority.ConstructionDomain)~='table')then return false,'GranularConstructionUnavailable'end
	R.Accrue(p,now)
	local result={Action=action}
 -- Only this server-side argument can affect eligible payout. The public
 -- payload is never a multiplier or entitlement proof.
 local moneyStatus=if type(authority)=='table'then authority.MoneyBenefitStatus else nil
 if moneyStatus~='Owned'and moneyStatus~='NotOwned'and moneyStatus~='Disabled'and moneyStatus~='Unavailable'then moneyStatus='Disabled'end
 local moneyMultiplier=if moneyStatus=='Owned'and authority.MoneyMultiplier==2 then 2 else 1
 if moneyMultiplier==1 and moneyStatus=='Owned'then moneyStatus='Disabled'end
 local function coinAward(base)
  result.BaseCoinsAwarded=base;result.CoinsAwarded=base*moneyMultiplier
  result.MoneyMultiplier=moneyMultiplier
  result.MoneyBenefitStatus=moneyStatus
  result.BaseOnlyConfirmed=moneyStatus=='Unavailable'and authority.BaseOnlyConfirmed==true or false
 end
	if action=='BuyConstructionPiece'then
		local ok,value=authority.ConstructionDomain:Purchase(p,d.PieceId,d.WaterType);if not ok then return false,value end;result=value
	elseif action=='Exhibit' or action=='Store' or action=='Sell' or action=='Feature' or action=='FavouriteSpecimen' then
		if not P.Id(d.SpecimenId) then return false,'InvalidSpecimen' end
		local s=p.Specimens[d.SpecimenId]; if not s then return false,'UnknownSpecimen' end
		if s.Location=='Pod' then return false,'UnloadFirst' end
        if s.Location=='CrashEscrow' then return false,'CrashRecoveryRequired' end
		if action=='Exhibit' then
			local t=a.Tanks[d.TankId]; if not t then return false,'TankLocked' end
			local compatible,why=C.Compatible(s.SpeciesId,C.SchoolBestSize(s.SizeClass,s.Count,s.SchoolSizes)or s.SizeClass,d.TankId,t.WaterType); if not compatible then return false,why end
			if s.TankId==d.TankId then if not C.Occupancy.Contains(t,s.Id)then return false,'InvalidAssignment'end;return true,result end
			local fits,reason=C.Occupancy.CanAccept(d.TankId,t,p.Specimens,s,C);if not fits then return false,reason end
			local ids=assert(C.Occupancy.ReadIds(t));ids[#ids+1]=s.Id
			if s.TankId then clearTank(p,s) end
			s.Location='Exhibited';s.TankId=d.TankId;assert(C.Occupancy.WriteIds(t,ids),'InvalidAssignment')
			if not C.Species[s.SpeciesId].Apex then counter(p,'ExhibitedSpecies_'..s.SpeciesId,1,now)end
			if not p.FirstExhibits[s.SpeciesId] then p.FirstExhibits[s.SpeciesId]=true; addXP(p,50); counter(p,'NewExhibits',1,now) end
		elseif action=='Store' then clearTank(p,s); s.Location='Stored'
		elseif action=='Sell' then
			local price=R.SpecimenPrice(s); if not price then return false,'SignatureExhibitCannotSell' end
			if (C.Species[s.SpeciesId].Rarity=='Rare' or a.FeaturedSpecimenId==s.Id or s.Favourite) and d.Confirm~=true then return false,'ConfirmRareSale' end
			if p.Coins>Growth.MaxCoins-price*moneyMultiplier then return false,'WalletFull'end
   -- A pre-retention bank can be proven by its actual stored/exhibited
   -- specimen even without lifetime counters. Preserve that proof before
   -- the existing authenticated sale removes the last old row. This is
   -- not a new bank event: do not touch recurring quest progress, XP,
   -- rewards or currency, and never add a separate storage write.
   if not C.Species[s.SpeciesId].Apex and (s.Location=='Stored'or s.Location=='Exhibited')then
    local counters=p.Quests.Achievements.Counters;local key='BankedSpecies_'..s.SpeciesId
    if not P.Int(counters[key],1,1e12)then counters[key]=s.Count end
   end
            clearTank(p,s); p.Specimens[s.Id]=nil;coinAward(price);p.Coins=Growth.AddCoins(p.Coins,result.CoinsAwarded);counter(p,'FirstSale',1,now)
		elseif action=='Feature' then if s.Location~='Exhibited' then return false,'ExhibitFirst' end; a.FeaturedSpecimenId=s.Id;if C.Species[s.SpeciesId].Rarity=='Rare'or C.Species[s.SpeciesId].Apex then counter(p,'FeaturedRare',1,now)end
		else if type(d.Favourite)~='boolean' then return false,'BadFavourite' end; s.Favourite=d.Favourite end
		result.SpecimenId=s.Id;result.SpeciesId=s.SpeciesId
	elseif action=='ResolveCrash' then
        return R.ResolveCrash(p,d.EscrowId,d.Choice,now)
	elseif action=='CollectIncome' then
		if a.UnclaimedCoins<=0 then return false,'NoIncome' end
        -- Quote 2x at actual award-time, including existing offline base.
        -- Consume only the base amount whose full award fits the wallet.
        local base=math.min(a.UnclaimedCoins,math.floor((Growth.MaxCoins-p.Coins)/moneyMultiplier));if base<=0 then return false,'WalletFull'end
        coinAward(base);p.Coins=Growth.AddCoins(p.Coins,result.CoinsAwarded);a.UnclaimedCoins-=base;counter(p,'Collections',1,now)
	elseif action=='BuyAccreditation' then
        local ok,bought=Growth.Purchase(p,d.ExpectedTier);if not ok then return false,bought end;result=bought;result.Action=action;counter(p,'Upgrades',1,now)
	elseif action=='BuyRoom' then
		local room=C.Rooms[d.RoomId]; if not room then return false,'UnknownRoom' end
		if a.Rooms[d.RoomId] then return false,'RoomOwned' end
		if room.Boss then return false,'MiremawMilestoneRequired' end
		if room.Preview then return false,'PreviewOnly' end
		if a.Level<room.Level then return false,'AquariumLevelRequired' end
		if room.Requires and not a.Rooms[room.Requires] then return false,'PreviousWingRequired' end
		if room.Survey and not p.Milestones[room.Survey]then return false,'SurveyRequired' end
  if room.WaterChoice then if d.WaterType~='Freshwater'and d.WaterType~='Saltwater'then return false,'WaterChoiceRequired'end elseif d.WaterType~=nil then return false,'InvalidWaterChoice' end
		if not spend(p,room.Cost) then return false,'InsufficientCoins' end
		unlockRoom(p,d.RoomId,d.WaterType); once(p,'Room:'..d.RoomId,1,75); counter(p,'Upgrades',1,now);if d.RoomId=='ReefWing'then counter(p,'OpenReef',1,now)elseif d.RoomId=='BrineGallery'then counter(p,'OpenBrine',1,now)end
		result.RoomId=d.RoomId; result.CoinsSpent=room.Cost;result.WaterType=d.WaterType
	elseif action=='BuyTank' or action=='RemoveTank' then
  local tank=C.OptionalTanks[d.TankId]; if not tank then return false,'TankNotOptional' end
  local prior=a.Tanks[d.TankId]
  if action=='BuyTank' then
   if prior then return false,'TankOwned' end
   if not a.Rooms[tank.RoomId] then return false,'RoomLocked' end
   if a.Level<tank.Level then return false,'AquariumLevelRequired' end
   if not spend(p,tank.Cost)then return false,'InsufficientCoins' end
   a.Tanks[d.TankId]=P.Copy(C.Tanks[d.TankId]);result.CoinsSpent=tank.Cost;counter(p,'Upgrades',1,now)
  else
   if not prior then return false,'TankNotOwned' end
   if #(C.Occupancy.ReadIds(prior)or {true})>0 then return false,'StoreSpecimenFirst' end
   a.Tanks[d.TankId]=nil
  end
  result.TankId=d.TankId
 elseif action=='BuyDecoration' or action=='RotateDecoration' or action=='RemoveDecoration' then
		local room=C.DecorationSockets[d.SocketId]; if not room or not a.Rooms[room] then return false,'InvalidSocket' end
		local old=a.Decorations[d.SocketId]
		if action=='RemoveDecoration' then if not old then return false,'EmptySocket' end; a.Decorations[d.SocketId]=nil
		else
			if not P.Int(d.Rotation,0,270) or d.Rotation%90~=0 then return false,'InvalidRotation' end
			if action=='BuyDecoration' then
				local def=C.Decorations[d.DecorId]; if not def then return false,'UnknownDecor' end
				if old then return false,'SocketOccupied' end
				if not spend(p,def.Price) then return false,'InsufficientCoins' end
				a.Decorations[d.SocketId]={DecorId=d.DecorId,Rotation=d.Rotation}; result.CoinsSpent=def.Price
			else if not old then return false,'EmptySocket' end; old.Rotation=d.Rotation end
		end
		result.SocketId=d.SocketId
	elseif action=='BuyTreat' then
		if a.Treats>=C.Treat.MaxOwned then return false,'SupplyLimit' end
		if not spend(p,C.Treat.Price) then return false,'InsufficientCoins' end; a.Treats+=1; result.CoinsSpent=C.Treat.Price
	elseif action=='UseTreat' then
		local s=p.Specimens[d.SpecimenId]; if not s or s.Location~='Exhibited' then return false,'ExhibitRequired' end
		if a.Treats<=0 then return false,'NoTreat' end
		if (a.TreatUntil[s.Id] or 0)>now then return false,'TreatAlreadyActive' end
		a.Treats-=1; a.TreatUntil[s.Id]=now+C.Treat.Seconds;counter(p,'TreatsUsed',1,now)
	elseif action=='RenameAquarium' then
		-- Caller must replace d.FilteredName from server text filter, never client.
		if type(d.FilteredName)~='string' or #d.FilteredName<1 or #d.FilteredName>40 then return false,'InvalidFilteredName' end
		a.Name=d.FilteredName
	elseif action=='BuyFrame' or action=='SelectFrame' or action=='LevelFrame' or action=='PromoteFrame' or action=='BuyModule' or action=='EquipModule' or action=='RemoveModule' then
		local frameId=d.FrameId; local def=C.Frames[frameId]; if not def then return false,'UnknownFrame' end
		local owned=p.OwnedFrames[frameId]
		if action=='BuyFrame' then
			if owned then return false,'FrameOwned' end
			if p.Tier<def.Tier then return false,'ResearchTierRequired' end
			if p.Coins<def.Price then return false,'InsufficientCoins'end
			p.OwnedFrames[frameId]={Rank=1,Level=1,XP=0,LifetimeXP=0,Modules={},OwnedModules={}}
			local fitted,reason=Gear.GrantFrame(p,frameId);if not fitted then p.OwnedFrames[frameId]=nil;return false,reason end
			-- One frame purchase, two included permanent slots, no separate gear charge.
			assert(spend(p,def.Price));result.CoinsSpent=def.Price;counter(p,'Upgrades',1,now)
		elseif not owned then return false,'FrameNotOwned'
		elseif action=='SelectFrame' then
			local pods,boss=P.PodCounts(p); if pods+boss>0 then return false,'UnloadFirst' end; p.ActiveFrame=frameId
		elseif action=='LevelFrame' then
			if owned.Level>=5 then return false,'MaxRankLevel' end
			local xp,cost=C.FrameLevelXP[owned.Level],C.FrameLevelCost[owned.Level]
			if owned.XP<xp then return false,'FrameXPRequired' end; if not spend(p,cost) then return false,'InsufficientCoins' end
			owned.XP-=xp; owned.Level+=1; result.CoinsSpent=cost; counter(p,'Upgrades',1,now)
		elseif action=='PromoteFrame' then
			if owned.Rank>=3 then return false,'MaxRank' end
			if owned.Level~=5 then return false,'FrameLevelRequired' end
			if p.ResearchStars<C.TierStars[def.Tier] or p.Tier<def.Tier then return false,'ResearchTierRequired' end
			local nextRank=owned.Rank+1; local cost=C.RankCost[nextRank]; if not spend(p,cost) then return false,'InsufficientCoins' end
			owned.Rank=nextRank; owned.Level=1; once(p,'Rank:'..frameId..':'..nextRank,1,0); result.CoinsSpent=cost; counter(p,'Upgrades',1,now)
		else
			local u=C.Utility[d.ModuleId];if not u or (u.Pressure and not def.Pressure) or (u.FrameId and u.FrameId~=frameId) then return false,'IncompatibleModule' end
   local installed=owned.Modules[d.ModuleId];local prior=owned.OwnedModules[d.ModuleId] or 0
   if action=='RemoveModule' then
    if not installed then return false,'ModuleNotInstalled' end
    if frameId==p.ActiveFrame and d.ModuleId=='PodRack' then local pods=P.PodCounts(p);local grams=P.PodMassCounts(p);if pods>def.Pods or grams>def.PodMassGrams then return false,'UnloadFirst' end end
    owned.Modules[d.ModuleId]=nil
   elseif action=='EquipModule' then
    if prior<=0 then return false,'ModuleNotOwned' end
    if installed then return false,'ModuleAlreadyInstalled' end
    if count(owned.Modules)>=owned.Rank+1 then return false,'ModuleSlotsFull' end
    owned.Modules[d.ModuleId]=prior;result.Grade=prior
   else
    local grade=prior+1;if grade>owned.Rank or grade>3 then return false,'RankRequired' end
    local cost=u.GradePrices[grade];if not spend(p,cost)then return false,'InsufficientCoins' end
    owned.OwnedModules[d.ModuleId]=grade
    -- Preserve all purchased grades; install only if existing assignment or
    -- an unoccupied utility slot. Never silently evict another installed one.
    if installed or count(owned.Modules)<owned.Rank+1 then owned.Modules[d.ModuleId]=grade end
    result.CoinsSpent=cost;result.Grade=grade;counter(p,'Upgrades',1,now)
   end
   result.ModuleId=d.ModuleId;result.Installed=owned.Modules[d.ModuleId]~=nil
		end
		result.FrameId=frameId
	elseif action=='BuyWeapon' or action=='EquipWeapon' or action=='RemoveWeapon' or action=='UpgradeWeapon' then
  local ok,r=Gear.Apply(p,action,d);if not ok then return false,r end;result=r;if action=='BuyWeapon' or action=='UpgradeWeapon' then counter(p,'Upgrades',1,now)end
 elseif action=='UpdatePreferences' then
  if type(d.Key)~='string' or not C.ValidPreference(d.Key,d.Value)then return false,'InvalidPreference' end
  if p.Preferences[d.Key]==d.Value then return false,'PreferenceUnchanged' end
  p.Preferences[d.Key]=d.Value;result.Key=d.Key;result.Value=d.Value
 elseif action=='RemapControl' then
  if type(d.Action)~='string'or not C.BindingDefaults[d.Action]or type(d.Key)~='string'or not C.AllowedBindingKeys[d.Key]then return false,'InvalidBinding'end
  local old=p.ControlBindings[d.Action];if old==d.Key then return false,'BindingUnchanged'end
  for other,key in pairs(p.ControlBindings)do if other~=d.Action and key==d.Key then p.ControlBindings[other]=old;result.SwappedAction=other;result.SwappedKey=old;break end end
  p.ControlBindings[d.Action]=d.Key;result.BindingAction=d.Action;result.Key=d.Key
 elseif action=='ResetControls' then
  p.ControlBindings=C.NewBindings()
 elseif action=='SkipTutorial' then
  local tutorial=R.TutorialView(p);if p.Tutorial.Skipped then return false,'AlreadySkipped' end;if not tutorial.CanSkip then return false,'FirstActionRequired' end;p.Tutorial.Skipped=true
 elseif action=='ClaimDailyReward' then
  local day=P.Day(now);local claim=p.DailyRewards;local index=claim.Claims%#C.DailyRewards+1
  if d.DayKey~=day or d.TrackIndex~=index then return false,'DailyRewardExpired' end
  if claim.LastClaimDay>=day then return false,'DailyRewardAlreadyClaimed' end
  local amount=C.DailyRewards[index];if p.Coins>Growth.MaxCoins-amount then return false,'WalletFull'end
  claim.LastClaimDay=day;claim.Claims+=1;p.Coins=Growth.AddCoins(p.Coins,amount);result.CoinsAwarded=amount;result.TrackIndex=index;result.DayKey=day
 elseif action=='ClaimQuest' then
		if d.Kind~='Daily' and d.Kind~='Weekly' and d.Kind~='Monthly' and d.Kind~='Achievements' and d.Kind~='Archived' then return false,'UnknownQuestKind' end
  result.QuestKind=d.Kind
  if d.Kind=='Archived'then
   local row=p.Quests.Archived[d.QuestId]
   if not row or d.PeriodKey~=row.Revision then return false,'QuestPeriodExpired'end
   if p.Coins>Growth.MaxCoins-row.Coins then return false,'WalletFull'end
   if a.XP>1e12-row.XP then return false,'AquariumXPFull'end
   p.Quests.Archived[d.QuestId]=nil;p.Coins=Growth.AddCoins(p.Coins,row.Coins);addXP(p,row.XP)
   result.QuestId=d.QuestId;result.ArchiveSourceKind=string.match(d.QuestId,'^(%a+):');result.ClaimCount=row.Count;result.CoinsAwarded=row.Coins;result.XPAwarded=row.XP;R.UpdateTier(p,now);return true,result
  end
		local period=p.Quests[d.Kind]
  if d.Kind=='Achievements' and d.QuestId==C.SupplyContract.Id then
   local claimed=period.SupplyClaims or 0; local nextIndex=claimed+1
   if d.PeriodKey~=nextIndex then return false,'QuestPeriodExpired' end
   if (period.Counters.Unloaded or 0)<nextIndex*C.SupplyContract.Goal then return false,'QuestIncomplete' end
   period.SupplyClaims=nextIndex; addXP(p,C.SupplyContract.XP); result.XPAwarded=C.SupplyContract.XP; result.QuestId=C.SupplyContract.Id; R.UpdateTier(p,now);return true,result
  end
  if d.Kind~='Achievements' and d.PeriodKey~=period.Key then return false,'QuestPeriodExpired' end
		local selection=C.QuestTemplates(d.Kind,period.Key,period.Version,period.FocusZone)
		local q=nil; for _,v in ipairs(selection) do if v.Id==d.QuestId then q=v; break end end
		if not q then return false,'UnknownQuest' end
		if period.Claims[q.Id] then return false,'AlreadyClaimed' end
		if C.QuestProgress(q,period.Counters)<q.Goal then return false,'QuestIncomplete' end
		local amount=q.Coins or 0;if p.Coins>Growth.MaxCoins-amount then return false,'WalletFull'end
        if a.XP>1e12-(q.XP or 0)then return false,'AquariumXPFull'end
        period.Claims[q.Id]=true;p.Coins=Growth.AddCoins(p.Coins,amount);addXP(p,q.XP or 0);result.CoinsAwarded=amount; result.XPAwarded=q.XP or 0; result.QuestId=q.Id
	else return false,'UnknownAction' end
	settleMiremaw(p)
	R.UpdateTier(p,now)
	return true,result
end
-- Server-only commissioning, paid topology and actual native installed
-- proof checked by the service/domain. Accrue old public readiness first.
function R.CommissionConstruction(p,proof,now,domain)
 if p.CrashRecovery then return false,'CrashRecoveryRequired'end
 if not p.Aquarium.Construction or type(domain)~='table'then return false,'GranularConstructionUnavailable'end
 R.Accrue(p,now)
 local ok,result=domain:Commission(p,proof);if not ok then return false,result end
 -- Preserve the existing one-time room/tank progression semantics. No
 -- per-piece XP, stars or coins; Apex already earned its banked boss reward.
 for _,rid in ipairs(result.CompletedRooms)do
  if rid=='StarterHall'then counter(p,'Upgrades',1,now)
  elseif rid~='ApexHall'then once(p,'Room:'..rid,1,75);counter(p,'Upgrades',1,now);if rid=='ReefWing'then counter(p,'OpenReef',1,now)elseif rid=='BrineGallery'then counter(p,'OpenBrine',1,now)end end
 end
 for _,tid in ipairs(result.NewFunctionalTanks)do if tid=='TankStarterC'then counter(p,'Upgrades',1,now)end end
 R.UpdateTier(p,now);return true,result
end
function R.CanStartMiremaw(p)
 local missing={}; local discovered=0
 for _,id in ipairs(C.CoreOrdinarySpecies)do if p.FishIndex[id]then discovered+=1 end end
 if discovered<5 then table.insert(missing,{Kind='FishIndex',Current=discovered,Required=5}) end
 if p.Tier<4 then table.insert(missing,{Kind='Tier',Current=p.Tier,Required=4}) end
 local kraken=p.OwnedFrames['KRAKEN-04']
 if not kraken or p.ActiveFrame~='KRAKEN-04' then table.insert(missing,{Kind='ActiveFrame',Id='KRAKEN-04'}) end
 if not kraken or (kraken.Modules.HullReinforcement or 0)<1 then table.insert(missing,{Kind='Utility',Id='HullReinforcement'}) end
 if not kraken or (kraken.Modules.PressureSeal or 0)<1 then table.insert(missing,{Kind='Utility',Id='PressureSeal'}) end
 if not p.Milestones.DeepGrottoSurvey then table.insert(missing,{Kind='Survey',Id='DeepGrottoSurvey'}) end
 if p.Milestones.Miremaw then table.insert(missing,{Kind='MiremawAlreadyCaptured'}) end
 for _,s in pairs(p.Specimens)do if s.SpeciesId=='MIREMAW' and (s.Location=='Pod' or s.Location=='CrashEscrow')then table.insert(missing,{Kind='MiremawAwaitingReturn'});break end end
 return #missing==0,missing
end
function R.CanSecureSpecimen(p,speciesId,sizeClass,frameId,schoolCount,schoolSizes,expeditionId)
 local species,frame=C.Species[speciesId],C.Frames[frameId]
 if not species or not frame or not C.SizeOrder[sizeClass] or frameId~=p.ActiveFrame or not p.OwnedFrames[frameId] then return false,'InvalidCapture' end
 if not C.IsCaptureSpeciesEnabled(speciesId)then return false,'SpeciesNotEnabled'end
 if p.CrashRecovery then return false,'CrashRecoveryRequired' end
 if expeditionId~=nil and (not P.ExpeditionParts(expeditionId,p.OwnerUserId) or P.IsFinalized(p,expeditionId)) then return false,'ExpeditionFinalized' end
 if not frame.Waters[species.Water] then return false,'WaterCertificationRequired' end
 if not P.Int(schoolCount,1,7) or (schoolCount>1 and (not frame.School or speciesId=='ZEBRAANGELFISH')) then return false,'InvalidSchoolCount' end
 local mass=C.SpecimenMassGrams(speciesId,sizeClass,schoolCount,schoolSizes)
 if not mass then return false,'InvalidSchoolSizes' end
 if count(p.Specimens)>=C.SpecimenCap then return false,'CollectionFull' end
 local pods,boss=P.PodCounts(p);local maxPods,maxBoss=P.PodCapacity(p)
 local grams,large=P.PodMassCounts(p);local maxGrams,maxLarge=P.PodMassCapacity(p)
 if species.Apex then
  if frameId~='KRAKEN-04' or schoolCount~=1 or boss>=maxBoss then return false,'ContainmentUnavailable' end
  if p.Milestones.Miremaw then return false,'AlreadyCapturedMiremaw' end
  if not R.CanStartMiremaw(p)then return false,'MiremawRequirements' end
  if large+mass>maxLarge then return false,{Reason='CargoWeightFull',UsedKg=large/1000,CapacityKg=maxLarge/1000,AttemptKg=mass/1000}end
 else
  if pods>=maxPods then return false,'SpecimenPodsFull' end
  if grams+mass>maxGrams then return false,{Reason='CargoWeightFull',UsedKg=grams/1000,CapacityKg=maxGrams/1000,AttemptKg=mass/1000}end
 end
 return true,mass
end
function R.SecureSpecimen(p,speciesId,sizeClass,frameId,schoolCount,quality,now,schoolSizes,expeditionId)
 if quality~='Secure' and quality~='Perfect' then return false,'InvalidQuality'end
 local ok,mass=R.CanSecureSpecimen(p,speciesId,sizeClass,frameId,schoolCount,schoolSizes,expeditionId);if not ok then return false,mass end
 -- Never overwrite an occupied key or reuse a known durable historical
 -- serial, even if a malformed imported profile bypassed reconciliation.
 -- All rejection occurs before accrual, research, XP or cargo mutation.
 if not P.Int(p.NextSpecimen,1,1e12-1)then return false,'SpecimenCounterExhausted'end
 if not P.Int(p.SpecimenHighWater,0,1e12)then return false,'InvalidSpecimenHighWater'end
 local id='Specimen_'..p.OwnerUserId..'_'..p.NextSpecimen
 if p.Specimens[id]~=nil then return false,'SpecimenIdCollision'end
 if p.NextSpecimen<=P.HighestSpecimenSerial(p)then return false,'SpecimenCounterRegression'end
 local species=C.Species[speciesId];R.Accrue(p,now);p.SpecimenHighWater=p.NextSpecimen;p.NextSpecimen+=1
 local s={Id=id,SpeciesId=speciesId,SizeClass=sizeClass,Count=schoolCount,Quality=quality,Location='Pod',CapturedAt=now,MassGrams=mass,SchoolSizes=schoolSizes,ExpeditionId=expeditionId};p.Specimens[id]=s
 local old=p.FishIndex[speciesId];local first=old==nil;local best=C.SchoolBestSize(sizeClass,schoolCount,schoolSizes)
 if first then old={FirstAt=now,BestSize=best,Count=0};p.FishIndex[speciesId]=old;if not species.Apex then p.ResearchStars+=1 end end
 old.Count+=schoolCount;if C.SizeOrder[best]>C.SizeOrder[old.BestSize]then old.BestSize=best end
 counter(p,'Captures',schoolCount,now);if schoolCount>1 then counter(p,'SchoolCaptures',1,now)end
 frameXP(p,if species.Rarity=='Common'then 35 elseif species.Rarity=='Uncommon'then 50 else 75)
 -- The giant's permanent completion/title/trophy is banked only when it
 -- physically returns, or a crash escrow is explicitly recovered and paid.
 R.UpdateTier(p,now)
 return true,{SpecimenId=id,SpeciesId=speciesId,FirstDiscovery=first,Count=schoolCount,Quality=quality,Location='Pod',MassGrams=mass,MassKg=mass/1000,SchoolSizes=schoolSizes,ExpeditionId=expeditionId}
end
local function bankSpecimens(p,ids,now)
 local apex=false;local totalFish,totalGrams=0,0
 for _,id in ipairs(ids)do local s=p.Specimens[id];s.Location='Stored';totalFish+=s.Count;totalGrams+=s.MassGrams;if s.SpeciesId=='MIREMAW'then apex=true else counter(p,'BankedFish',s.Count,now);counter(p,'BankedSpecies_'..s.SpeciesId,s.Count,now)end end
 counter(p,'Unloaded',#ids,now)
 local result={UnloadedIds=ids,Count=#ids,FishCount=totalFish,MassKg=totalGrams/1000,CoinsAwarded=0,Empty=#ids==0}
 if apex then
  if once(p,'Miremaw',3,75) then if not p.Aquarium.Construction then unlockRoom(p,'ApexHall')end;counter(p,'Miremaw',1,now)end
  if once(p,'MiremawRewardBanked',0,0)then local wallet,award=Growth.AddCoins(p.Coins,C.MiremawReturnReward);p.Coins=wallet
   if award<C.MiremawReturnReward then p.MiremawCoinsDue=C.MiremawReturnReward-award end
   p.Trophies.MiremawKeeper=true;result.CoinsAwarded=award;result.TrophyId='MiremawKeeper';result.TrophyTitle=C.MiremawTrophyTitle;result.BossReward=true end
 end
 R.UpdateTier(p,now);return result
end
function R.Unload(p,now,expeditionId)
 if p.CrashRecovery then return false,'CrashRecoveryRequired' end
 if expeditionId~=nil then
  if not P.ExpeditionParts(expeditionId,p.OwnerUserId) or P.IsFinalized(p,expeditionId)then return false,'ExpeditionFinalized' end
 end
 R.Accrue(p,now);local ids={}
 -- Nil is trusted first-admission recovery of pre-existing durable pods only;
 -- actual ordinary dock calls use their exact accepted expedition ID.
 for id,s in pairs(p.Specimens)do if s.Location=='Pod' and (expeditionId==nil or s.ExpeditionId==expeditionId)then table.insert(ids,id)end end
 table.sort(ids)
 if expeditionId~=nil then P.FinalizeExpedition(p,expeditionId,'Returned',now)else
  -- Seal old-world recovery IDs too, so late receipts can't resurrect banked pods.
  for _,id in ipairs(ids)do local exp=p.Specimens[id].ExpeditionId;if exp and not P.IsFinalized(p,exp)then P.FinalizeExpedition(p,exp,'Returned',now)end end
 end
 local result=bankSpecimens(p,ids,now);result.ExpeditionId=expeditionId;return true,result
end
function R.PrepareCrashCargo(p,escrowId,expeditionId,now)
 if not P.Id(escrowId) or not P.ExpeditionParts(expeditionId,p.OwnerUserId)then return false,'InvalidCrashProof'end
 if p.CrashRecovery then return false,'CrashRecoveryRequired'end
 if P.IsFinalized(p,expeditionId)then return false,'ExpeditionFinalized'end
 R.Accrue(p,now)
 local ids={};local fish,mass=0,0
 for id,s in pairs(p.Specimens)do if s.Location=='Pod' and s.ExpeditionId==expeditionId then
  s.Location='CrashEscrow';table.insert(ids,id);fish+=s.Count;mass+=s.MassGrams
 end end
 table.sort(ids);P.FinalizeExpedition(p,expeditionId,'Crash',now)
 local cost=if fish>0 then math.max(1,math.ceil(p.Coins/10))else 0
 if fish>0 then p.CrashRecovery={EscrowId=escrowId,ExpeditionId=expeditionId,Count=fish,SpecimenCount=#ids,MassGrams=mass,Cost=cost,At=now}end
 return true,{EscrowId=escrowId,ExpeditionId=expeditionId,EscrowedIds=ids,Count=fish,SpecimenCount=#ids,MassKg=mass/1000,Cost=cost,Empty=fish==0,Resolved=fish==0,CoinsAwarded=0}
end
function R.ResolveCrash(p,escrowId,choice,now)
 local escrow=p.CrashRecovery
 if not escrow or escrow.EscrowId~=escrowId then return false,'NoCrashRecovery'end
 if choice~='Recover'and choice~='Leave'then return false,'InvalidRecoveryChoice'end
 if choice=='Recover'and p.Coins<escrow.Cost then return false,'InsufficientCoins'end
 local ids={};for id,s in pairs(p.Specimens)do if s.Location=='CrashEscrow'and s.ExpeditionId==escrow.ExpeditionId then table.insert(ids,id)end end;table.sort(ids)
 if #ids~=escrow.SpecimenCount then return false,'InvalidCrashEscrow'end
 local result={Action='ResolveCrash',EscrowId=escrowId,ExpeditionId=escrow.ExpeditionId,Choice=choice,Count=escrow.Count,SpecimenCount=escrow.SpecimenCount,MassKg=escrow.MassGrams/1000,CoinsSpent=0,CoinsAwarded=0,Resolved=true}
 if choice=='Recover'then
  p.Coins-=escrow.Cost;settleMiremaw(p);result.CoinsSpent=escrow.Cost
  local banked=bankSpecimens(p,ids,now);result.RecoveredIds=banked.UnloadedIds;result.CoinsAwarded=banked.CoinsAwarded;result.TrophyId=banked.TrophyId;result.TrophyTitle=banked.TrophyTitle;result.BossReward=banked.BossReward
 else
  for _,id in ipairs(ids)do p.Specimens[id]=nil end;result.LostIds=ids
 end
 p.CrashRecovery=nil;return true,result
end
function R.Milestone(p,kind,value,now)
	R.Accrue(p,now)
	if kind=='Sonar' then counter(p,'Sonar',1,now); if value=='PEBBLEFIN' then counter(p,'FirstContact',1,now) end
	elseif kind=='HabitatScan' then
  if type(value)~='table'or not C.ValidQuestFocusZone(value.ZoneId)or value.DayKey~=P.Day(now)then return false,'QuestPeriodExpired'end
  local daily=p.Quests.Daily;local selected=nil
  if daily.Version==C.QuestVersion and daily.Key==value.DayKey then for _,q in ipairs(C.QuestTemplates('Daily',daily.Key,daily.Version,daily.FocusZone))do if q.Id=='FieldJournal'and q.ZoneId==value.ZoneId then selected=q;break end end end
  if not selected then return false,'QuestProofUnavailable'end
  if daily.Claims[selected.Id]or C.QuestProgress(selected,daily.Counters)>=selected.Goal then return false,'QuestProofAlreadyRecorded'end
  counter(p,selected.Counter,1,now)
	elseif kind=='Event' and C.EventIds[value] then once(p,'Event:'..value,1,40); counter(p,'Events',1,now); frameXP(p,50)
	elseif kind=='Survey' and C.SurveyIds[value] then if once(p,value,2,0) then frameXP(p,80); counter(p,value,1,now) end
	elseif kind=='Boarded' and value==true then once(p,'Boarded',0,0)
 elseif kind=='Moved' and value==true then once(p,'Moved',0,0)
 elseif kind=='PressurePrepared' and value==true then if not R.PressurePrepared(p) then return false,'PreparationRequired' end; once(p,'PressurePrepared',0,0)
	else return false,'InvalidMilestone' end
	R.UpdateTier(p,now); return true,{Kind=kind,Value=value}
end
function R.TutorialView(p)
 local c=p.Quests.Achievements.Counters;local caught=(c.Captures or 0)>0;local delivered=(c.Unloaded or 0)>0;local chosen=(c.NewExhibits or 0)>0 or (c.FirstSale or 0)>0;local upgraded=(c.Upgrades or 0)>0
 local boarded=p.Milestones.Boarded or caught;local moved=p.Milestones.Moved or caught;local scanned=(c.FirstContact or 0)>0 or caught
 local steps={
  {Id='Board',Title='Board your sub',Hint='Follow the dock marker to GUPPY-01.',Target='BoardingPoint',Done=boarded},
  {Id='Move',Title='Move forward',Hint='Move forward and change depth.',Done=moved},
  {Id='Sonar',Title='Find a fish',Hint='Use Sonar to reveal a Pebblefin.',Done=scanned},
  {Id='Capture',Title='Catch a fish',Hint='Approach a Pebblefin and use capture mode.',Done=caught},
  {Id='Return',Title='Return home',Hint='Follow Home to the marked dock.',Target='Home',Done=delivered},
  {Id='Choose',Title='Exhibit or sell',Hint='Open Animals in your aquarium.',Target='OwnAquarium',Done=chosen},
  {Id='Income',Title='Collect coins',Hint='Exhibit a fish, then use your register.',Target='OwnRegister',Done=(c.Collections or 0)>0 or (c.Visitors or 0)>=10},
  {Id='Upgrade',Title='Buy an upgrade',Hint='Talk to a merchant.',Target='OwnAquariumContractor',Done=upgraded},
 }
 local nextIndex=nil;for i,row in ipairs(steps)do if not row.Done then nextIndex=i;break end end
 local row=if nextIndex then steps[nextIndex] else nil
 local construction=p.Aquarium.Construction
 if row and construction and (row.Id=='Choose'or row.Id=='Income')then
  if not p.Aquarium.Tanks.TankStarterA then row.Title='Build your tank';row.Target='OwnAquariumContractor';row.Hint='Talk to your contractor.'
  elseif row.Id=='Income'and not construction.PublicRooms.StarterHall then row.Title='Open to visitors';row.Target='OwnAquariumContractor';row.Hint='Finish your safe entry.'end
 end
 if row and row.Id=='Return' then local pods,boss=P.PodCounts(p);if pods+boss==0 and not p.CrashRecovery then row.Id='Capture';row.Title='Catch a fish';row.Target='BoardingPoint';row.Hint='Bring a fish home.'end end
 if row and row.Id=='Income'and (not construction or construction.PublicRooms.StarterHall)then
  local visible=false;local stored=false;for _,s in pairs(p.Specimens)do if s.Location=='Exhibited'then visible=true elseif s.Location=='Stored'then stored=true end end
  if not visible then if stored then row.Title='Exhibit a fish';row.Target='OwnAquarium';row.Hint='Choose a compatible empty tank.' else row.Title='Catch another fish';row.Target='BoardingPoint';row.Hint='Bring one more fish home.' end end
 elseif row and row.Id=='Upgrade' then
  -- Only route to a merchant when a genuine upgrade is currently eligible;
  -- talk to the actual contractor/utility dealer instead of opening a HUD
  -- purchase menu or buying from a physical expansion price pad.
  local minimum=math.huge;local chosen=nil
  local function offer(cost,target,title,hint,id,grade)
   if type(cost)~='number' or cost<0 or cost>=math.huge or cost~=cost then return end
   if not chosen and cost<minimum then
    minimum=cost
    row.Offer={Id=id,Grade=grade,Cost=cost,Target=target,FrameId=p.ActiveFrame}
   end
   if not chosen and p.Coins>=cost then chosen=true;row.Target=target;row.Title=title;row.Hint=hint end
  end
  local a=p.Aquarium;local reef=C.Rooms.ReefWing;local tank=C.OptionalTanks.TankStarterC
  if not a.Construction and a.Level>=reef.Level and not a.Rooms.ReefWing then offer(reef.Cost,'OwnAquariumContractor','Open Reef Wing','Talk to your contractor.','ReefWing')end
  if not a.Construction and a.Level>=tank.Level and a.Rooms[tank.RoomId]and not a.Tanks.TankStarterC then offer(tank.Cost,'OwnAquariumContractor','Buy a tank','Talk to your contractor.','TankStarterC')end
  local frame=p.OwnedFrames[p.ActiveFrame];local def=C.Frames[p.ActiveFrame]
  if frame and def then
   for _,id in ipairs({'SonarLens','DriveFin','ShieldCapacitor','PodRack','PressureSeal','HullReinforcement'})do
    local u=C.Utility[id];local grade=(frame.OwnedModules[id]or 0)+1
    if u and grade<=math.min(frame.Rank,3)and (not u.Pressure or def.Pressure)and (not u.FrameId or u.FrameId==p.ActiveFrame)then
     offer(u.GradePrices[grade],'UtilityDealer','Buy a module','Talk to utility dealer.',id,grade)
    end
   end
   if frame.Level<5 and frame.XP>=C.FrameLevelXP[frame.Level]then
    offer(C.FrameLevelCost[frame.Level],'FrameEngineer','Upgrade your sub','Talk to frame engineer.','LevelFrame',frame.Level+1)
   elseif frame.Level==5 and frame.Rank<3 and p.Tier>=def.Tier and p.ResearchStars>=C.TierStars[def.Tier]then
    offer(C.RankCost[frame.Rank+1],'FrameEngineer','Upgrade your sub','Talk to frame engineer.','PromoteFrame',frame.Rank+1)
   end
  end
  if not chosen then
   if (a.UnclaimedCoins or 0)>0 and p.Coins+(a.UnclaimedCoins or 0)>=minimum then row.Target='OwnRegister';row.Title='Collect more coins';row.Hint='Use your register.'
   else
    row.Target='BoardingPoint';row.Title='Earn more coins';row.Hint='Catch and sell fish.'
    -- Only quote the wallet gap for an eligible offer. Pending income is not spendable.
    if minimum<math.huge and minimum>p.Coins then
     row.CoinsNeeded=minimum-p.Coins
     row.Title='Earn '..tostring(row.CoinsNeeded)..(if row.CoinsNeeded==1 then ' coin' else ' coins')
    end
   end
  end
 end
 local returning=p.LegacyReturning==true or (p.Migration and (p.Migration.LegacyProfileFound==true or p.Migration.LegacyFishingFound==true))
 return {Step=nextIndex or #steps,Total=#steps,Offer=row and row.Offer,NoOffer=row~=nil and row.Id=='Upgrade' and not row.Offer,CoinsNeeded=if row then row.CoinsNeeded else nil,Id=if row then row.Id else 'Complete',Title=if row then row.Title else 'Find new fish',Hint=if row then row.Hint else 'Choose a fish, room or fleet goal.',Target=if row then row.Target else nil,CanSkip=not p.Tutorial.Skipped and nextIndex~=nil and (boarded or scanned or caught or returning)==true,Completed=nextIndex==nil,Skipped=p.Tutorial.Skipped==true}
end
function R.DailyRewardView(p,now)
 local day=P.Day(now);local q=p.DailyRewards;local index=q.Claims%#C.DailyRewards+1;local claimed=q.LastClaimDay==day;local done=q.Claims%#C.DailyRewards
 if done==0 and q.Claims>0 and claimed then done=#C.DailyRewards end
 local rows={};for i,coins in ipairs(C.DailyRewards)do table.insert(rows,{TrackIndex=i,Coins=coins,Claimed=i<=done,Current=i==index and not claimed})end
 return {DayKey=day,NextIndex=index,CanClaim=q.LastClaimDay<day,ClaimedToday=claimed,NextCoins=C.DailyRewards[index],Rows=rows}
end
-- Reusable field recipes are earned by confirmed banking, not discovery
-- or carrying a pod. Lifetime bank counters survive sale and UTC rollover.
-- A genuine older stored/exhibited specimen or first exhibit is evidence
-- from before the bank counters were introduced. Never infer from Index,
-- capture count, a sealed pod, or unresolved/declined crash cargo.
function R.BaitUnlocks(p)
 local recipes={PEBBLEFIN=true};local missing=0
 local counters=p.Quests.Achievements.Counters
 for _,id in ipairs(C.CoreOrdinarySpecies)do
  if id~='PEBBLEFIN' then
   if P.Int(counters['BankedSpecies_'..id],1,1e12)or p.FirstExhibits[id]==true then recipes[id]=true
   else missing+=1 end
  end
 end
 if missing>0 then
  for _,s in pairs(p.Specimens)do
   local def=C.Species[s.SpeciesId]
   if def and C.IsCoreOrdinarySpecies(s.SpeciesId) and not recipes[s.SpeciesId] and (s.Location=='Stored'or s.Location=='Exhibited')then
    recipes[s.SpeciesId]=true;missing-=1;if missing==0 then break end
   end
  end
 end
 return {Recipes=recipes,Revision=p.Revision}
end
-- Small read-only server DTO: capture snapshots run at 10 Hz, so never
-- clone a large stored collection, forecast income, or build quests here.
-- Shared with the full owner view to keep all mass/count and gear fields exact.
function R.CaptureView(p)
 local pods,boss=P.PodCounts(p);local podCap,bossCap=P.PodCapacity(p)
 local mass,large,fish,giant=P.PodMassCounts(p);local cap,largeCap=P.PodMassCapacity(p)
 return {OwnerUserId=p.OwnerUserId,Revision=p.Revision,ActiveFrame=p.ActiveFrame,PodCount=pods,LargePodCount=boss,PodCapacity=podCap,LargePodCapacity=bossCap,
  PodMassKg=mass/1000,LargePodMassKg=large/1000,PodMassCapacityKg=cap/1000,LargePodMassCapacityKg=largeCap/1000,
  PodMassRemainingKg=math.max(0,cap-mass)/1000,LargePodMassRemainingKg=math.max(0,largeCap-large)/1000,PodFishCount=fish,LargePodFishCount=giant,CargoOverLimit=mass>cap or large>largeCap,Gear=Gear.View(p)}
end
-- Public plot state is a bounded projection of actual exhibits. The same
-- accrual/forecast is applied to a detached small profile so time-dependent
-- visitor milestones, level and treat expiry remain identical to R.View.
-- No stored/pod/escrow inventory, private receipts or owner quests are sent.
local function boundedAccrued(p,now,evidence)
 local copy={OwnerUserId=p.OwnerUserId,SchemaVersion=p.SchemaVersion,Revision=p.Revision,Coins=p.Coins,ResearchStars=p.ResearchStars,Tier=p.Tier,ActiveFrame=p.ActiveFrame,
  Aquarium=P.Copy(p.Aquarium),Quests=P.Copy(p.Quests),Milestones=P.Copy(p.Milestones),OwnedFrames=P.Copy(p.OwnedFrames),
  Trophies=P.Copy(p.Trophies),Specimens={},Tutorial=P.Copy(p.Tutorial),CrashRecovery=P.Copy(p.CrashRecovery),
  LegacyReturning=p.Migration and (p.Migration.LegacyProfileFound==true or p.Migration.LegacyFishingFound==true)or false}
 for _,t in pairs(copy.Aquarium.Tanks)do for _,id in ipairs(C.Occupancy.ReadIds(t)or {})do copy.Specimens[id]=P.Copy(p.Specimens[id])end end
 for id,s in pairs(evidence or {})do copy.Specimens[id]=P.Copy(s)end
 R.Accrue(copy,now);return copy
end
-- Bounded display projection shared with the server construction renderer.
-- Never expose durable private specimen IDs in public tank rows.
function R.ExhibitTankView(p,id,displayNow)
 local a=p.Aquarium;local tank=a.Tanks[id];if not tank then return nil end
 local row={RoomId=tank.RoomId,WaterType=tank.WaterType,SizeClass=tank.SizeClass}
 local entries={};local plan=C.Occupancy.Plan(id,tank,p.Specimens,C)
 if not plan then return row end
 row.FishCount=plan.FishCount;row.Capacity=plan.Capacity;row.UsedUnits=plan.UsedUnits
 for _,sid in ipairs(plan.Ids)do local sp=p.Specimens[sid]
  entries[#entries+1]={SpeciesId=sp.SpeciesId,SizeClass=sp.SizeClass,Count=sp.Count,SchoolSizes=sp.SchoolSizes,Quality=sp.Quality,
   Featured=a.FeaturedSpecimenId==sid,TreatActive=(a.TreatUntil[sid]or 0)>displayNow,TreatEndsAt=a.TreatUntil[sid]}
 end
 if #entries==1 then row.Specimen=entries[1]elseif #entries>1 then row.Specimens=entries end
 return row
end
function R.PublicPlotView(p,now,displayNow)
 local copy=boundedAccrued(p,now)
 local a=copy.Aquarium;local forecast=R.Forecast(copy,now);local variety,rare={},0
 local construction=a.Construction;local publicRooms=if construction then construction.PublicRooms else a.Rooms
 local public={OwnerUserId=p.OwnerUserId,Name=a.Name,Rooms=publicRooms,Tanks={},Decorations=a.Decorations,GranularConstruction=if construction then true else nil,
  VisitorsPerMin=forecast.VisitorsPerMin,VisibleVisitorTarget=if forecast.VisitorsPerMin>0 then math.min(C.VisibleVisitorCap,math.max(1,math.ceil(forecast.VisitorsPerMin/2)))else 0,
  Revision=p.Revision,Level=a.Level,Accreditation=a.Accreditation,AccreditationName=Growth.View(copy).Name,
  TrophyTitle=if copy.Trophies.MiremawKeeper then C.MiremawTrophyTitle else nil}
 local featured=a.FeaturedSpecimenId and copy.Specimens[a.FeaturedSpecimenId]
 if featured and(not construction or construction.PublicTanks[featured.TankId]==true)then local def=C.Species[featured.SpeciesId];public.Featured={SpeciesId=featured.SpeciesId,SizeClass=featured.SizeClass,Rarity=def.Rarity,Name=def.Name}end
 for id,t in pairs(a.Tanks)do
  if construction and construction.PublicTanks[id]~=true then continue end
  local row=R.ExhibitTankView(copy,id,displayNow or now)
  for _,sid in ipairs(C.Occupancy.ReadIds(t)or {})do
   local specimen=copy.Specimens[sid];local def=C.Species[specimen.SpeciesId];variety[specimen.SpeciesId]=true;if def.Rarity=='Rare'or def.Apex then rare+=1 end
  end
  public.Tanks[id]=row
 end
 public.Prestige=count(publicRooms)*10+count(variety)*3+rare*5+count(a.Decorations)
 return public
end
-- Only actual pod rows and the existence of one stored specimen affect
-- TutorialView's Return/Income branch. Derive this once per confirmed data
-- identity; the clock-dependent read never scans the full collection again.
function R.ResearchEvidence(p)
 local evidence={};local stored=false
 for id,s in pairs(p.Specimens)do
  if s.Location=='Pod'or (s.Location=='Stored'and not stored)then evidence[id]=P.Copy(s);if s.Location=='Stored'then stored=true end end
 end
 return evidence
end
function R.ResearchView(p,now,evidence)
 local copy=boundedAccrued(p,now,evidence or R.ResearchEvidence(p))
 local tutorial=R.TutorialView(copy)
 local quests={DailyKey=copy.Quests.Daily.Key,Daily={},Achievements={}}
 for _,kind in ipairs({'Daily','Achievements'})do
  local source=copy.Quests[kind]
  for _,def in ipairs(C.QuestTemplates(kind,source.Key,source.Version,source.FocusZone))do
   if (kind=='Daily'and (def.Id=='Sonar5'or def.Id=='FieldJournal'))or (kind=='Achievements'and def.Id=='FirstContact')then
    table.insert(quests[kind],{Id=def.Id,Goal=def.Goal,Progress=C.QuestProgress(def,source.Counters),Claimed=source.Claims[def.Id]==true,ZoneId=def.ZoneId,PeriodKey=source.Key})
   end
  end
 end
 return {OwnerUserId=p.OwnerUserId,Revision=p.Revision,ActiveFrame=p.ActiveFrame,Tier=copy.Tier,
  Surveys={SaltwaterSurvey=copy.Milestones.SaltwaterSurvey==true,DeepGrottoSurvey=copy.Milestones.DeepGrottoSurvey==true},
  Tutorial={Id=tutorial.Id,Skipped=tutorial.Skipped},Quests=quests}
end
function R.View(p,now,constructionDomain)
	local copy={}; for k,v in pairs(p) do if k~='Receipts' and k~='ReceiptOrder' and k~='Migration' then copy[k]=P.Copy(v) end end; R.Accrue(copy,now); local forecast=R.Forecast(copy,now,true)
	copy.Aquarium.VisitorsPerMin=forecast.VisitorsPerMin; copy.Aquarium.CoinsPerMin=forecast.CoinsPerMin; copy.Aquarium.AttractionPoints=forecast.AttractionPoints; copy.Aquarium.RoomFlowCap=forecast.RoomFlowCap;copy.Aquarium.AccreditationView=Growth.View(copy);copy.Aquarium.Ticket=forecast.Ticket
 copy.Aquarium.VisibleVisitorTarget=if forecast.VisitorsPerMin>0 then math.min(C.VisibleVisitorCap,math.max(1,math.ceil(forecast.VisitorsPerMin/2))) else 0
 local construction=copy.Aquarium.Construction;local variety,rare={},0; for tid,t in pairs(copy.Aquarium.Tanks)do if not construction or construction.PublicTanks[tid]then for _,sid in ipairs(C.Occupancy.ReadIds(t)or {})do local s=copy.Specimens[sid];variety[s.SpeciesId]=true;if C.Species[s.SpeciesId].Rarity=='Rare'or C.Species[s.SpeciesId].Apex then rare+=1 end end end end
 copy.Aquarium.Prestige=count(if construction then construction.PublicRooms else copy.Aquarium.Rooms)*10+count(variety)*3+rare*5+count(copy.Aquarium.Decorations)
 copy.FrameRequirements,copy.RoomRequirements=R.UnlockView(copy)
 local tankReq={};for id,t in pairs(C.OptionalTanks)do local owned=copy.Aquarium.Tanks[id];tankReq[id]={TankId=id,RoomId=t.RoomId,Cost=t.Cost,Level=t.Level,Owned=owned~=nil,CanBuy=construction==nil and not owned and copy.Aquarium.Rooms[t.RoomId]==true and copy.Aquarium.Level>=t.Level and copy.Coins>=t.Cost,CanRemove=construction==nil and owned~=nil and #(C.Occupancy.ReadIds(owned)or {true})==0}end
 copy.Aquarium.TankRequirements=tankReq;copy.DailyRewards=R.DailyRewardView(copy,now);copy.LegacyReturning=p.Migration and (p.Migration.LegacyProfileFound==true or p.Migration.LegacyFishingFound==true)or false;copy.Tutorial=R.TutorialView(copy)
	copy.Quests=R.QuestView(copy);for key,value in pairs(R.CaptureView(copy))do copy[key]=value end
	for _,s in pairs(copy.Specimens) do local c=C.Species[s.SpeciesId]; s.MassKg=s.MassGrams/1000;s.SaleCoins=R.SpecimenPrice(s); s.Sellable=s.SaleCoins~=nil and s.Location~='CrashEscrow'; s.Rarity=c.Rarity; s.WaterType=c.Water; s.AttractionPoints=c.Attraction;s.EstimatedCoinsPerMin=forecast.EstimatedCoinsPerMin[s.Id]or 0 end
	copy.Surveys={SaltwaterSurvey=copy.Milestones.SaltwaterSurvey==true,DeepGrottoSurvey=copy.Milestones.DeepGrottoSurvey==true};copy.EventsCompleted={};for eventId in pairs(C.EventIds)do copy.EventsCompleted[eventId]=copy.Milestones['Event:'..eventId]==true end
 local eligible,missing=R.CanStartMiremaw(copy);copy.Miremaw={Eligible=eligible,Completed=copy.Milestones.Miremaw==true,Missing=missing,RewardBanked=copy.Milestones.MiremawRewardBanked==true,TrophyTitle=if copy.Trophies.MiremawKeeper then C.MiremawTrophyTitle else nil}
 local migration=p.Migration
 if migration and migration.Status=='Complete' then
  local legacy=migration.LegacyProfile
  copy.LegacyAccount={Found=migration.LegacyProfileFound or migration.LegacyFishingFound,Archived=true,CompatibleSettings=P.Copy(migration.CompatibleSettings),UnlockedCosmetics=if legacy then P.Copy(legacy.UnlockedCosmetics) else nil,EquippedCosmetics=if legacy then P.Copy(legacy.EquippedCosmetics) else nil}
 end
 if copy.CrashRecovery then local e=copy.CrashRecovery;e.MassKg=e.MassGrams/1000;e.CanAfford=copy.Coins>=e.Cost;e.Specimens={};for _,s in pairs(copy.Specimens)do if s.Location=='CrashEscrow'then table.insert(e.Specimens,P.Copy(s))end end;table.sort(e.Specimens,function(a,b)return a.Id<b.Id end)end
 if construction and constructionDomain then copy.Aquarium.ConstructionView=constructionDomain:OwnerView(p)end
 copy.FinalizedExpeditions=nil;copy.Receipts=nil; copy.ReceiptOrder=nil;copy.Analytics=nil; copy.Migration=nil; copy.NextSpecimen=nil;copy.SpecimenHighWater=nil; copy.Milestones=nil; copy.FirstExhibits=nil
	return copy
end
return R
