--!nonstrict
-- Pure server-side aquarium and progression mutations, no Roblox transport.
local C=if script and script.Parent then require(script.Parent:WaitForChild('AquariumCatalog')) else require('./AquariumCatalog')
local P=if script and script.Parent then require(script.Parent:WaitForChild('AquariumProfile')) else require('./AquariumProfile')
local R={}
local function count(t) local n=0; for _ in pairs(t) do n+=1 end; return n end
local function addXP(p,xp) p.Aquarium.XP+=xp; p.Aquarium.Level=C.GetLevel(p.Aquarium.XP) end
local function frameXP(p,xp) local f=p.OwnedFrames[p.ActiveFrame]; f.XP+=xp; f.LifetimeXP+=xp end
local function periods(p,now)
	local day,week=P.Day(now),P.Week(now)
	if day>p.Quests.Daily.Key then p.Quests.Daily={Key=day,Counters={},Claims={}} end
	if week>p.Quests.Weekly.Key then p.Quests.Weekly={Key=week,Counters={},Claims={}} end
	if day>p.Aquarium.VisitorDay then p.Aquarium.VisitorDay=day; p.Aquarium.VisitorsToday=0 end
end
local function counter(p,key,amount,now)
	if amount<=0 then return end
	periods(p,now)
	for _,period in ipairs({'Daily','Weekly','Achievements'}) do
		local q=p.Quests[period]
		if period=='Achievements' or (period=='Daily' and q.Key==P.Day(now)) or (period=='Weekly' and q.Key==P.Week(now)) then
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
function R.Forecast(p,at)
	local a=p.Aquarium; local points,cap=0,0
	for roomId in pairs(a.Rooms) do cap+=C.Rooms[roomId].Flow end
	for id,t in pairs(a.Tanks) do
		local s=t.SpecimenId and p.Specimens[t.SpecimenId]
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
			points+=species.Attraction+C.SizeAppeal[s.SizeClass]+fit+math.min(2,theme)
			if (a.TreatUntil[s.Id] or 0)>at then points+=C.Treat.Bonus end
		end
	end
	local visitors=math.min(cap,math.floor(points/3))
	return {AttractionPoints=points,RoomFlowCap=cap,VisitorsPerMin=visitors,CoinsPerMin=visitors*3}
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
			a.LifetimeVisitors+=visits; totalVisitors+=visits; earned+=visits*3
			if a.VisitorDay==P.Day(start) then a.VisitorsToday+=visits end
			counter(p,'Visitors',visits,start)
		end
		start=finish
	end
	a.UnclaimedCoins+=earned; a.LastIncomeAt=now
	for id,expires in pairs(a.TreatUntil) do if expires<=now then a.TreatUntil[id]=nil end end
	periods(p,now)
	for _,m in ipairs(C.VisitorMilestones) do if a.LifetimeVisitors>=m[1] then once(p,if m[1]==10 then 'FirstVisitorMilestone' else 'Visitors:'..m[1],0,m[2]) end end
	return earned,totalVisitors
end
local function unlockRoom(p,id)
	local r=C.Rooms[id]; p.Aquarium.Rooms[id]=true
	for _,tankId in ipairs(r.Tanks) do p.Aquarium.Tanks[tankId]=P.Copy(C.Tanks[tankId]) end
end
local function clearTank(p,s)
	if s.TankId then p.Aquarium.Tanks[s.TankId].SpecimenId=nil end
	if p.Aquarium.FeaturedSpecimenId==s.Id then p.Aquarium.FeaturedSpecimenId=nil end
	p.Aquarium.TreatUntil[s.Id]=nil; s.TankId=nil
end
function R.SpecimenPrice(s)
	local c=C.Species[s.SpeciesId]; if c.Apex or c.Coins<=0 then return nil end
	return math.floor(c.Coins*C.SizeValue[s.SizeClass]+.5)*s.Count
end
local function spend(p,cost) if p.Coins<cost then return false end; p.Coins-=cost; return true end
local function dailyTemplates(p)
 -- Reusable daily objectives must remain achievable after the Index is full.
 -- The rotating accessible task is deterministic per day. New-species
 -- exhibit is an achievement and first-discovery XP, never a forced daily.
 local rotating={C.Daily[3],C.Daily[5]}
 return {C.Daily[1],C.Daily[2],rotating[p.Quests.Daily.Key%#rotating+1]}
end
function R.QuestView(p)
	local out={Daily={},Weekly={},Achievements={},DailyKey=p.Quests.Daily.Key,WeeklyKey=p.Quests.Weekly.Key}
	for kind,list in pairs({Daily=dailyTemplates(p),Weekly=C.Weekly,Achievements=C.Achievements}) do
		for _,q in ipairs(list) do
			local source=p.Quests[kind]; local progress=math.min(q.Goal,source.Counters[q.Counter] or 0)
			table.insert(out[kind],{Id=q.Id,Name=q.Name,Goal=q.Goal,Progress=progress,Claimed=source.Claims[q.Id]==true,Coins=q.Coins or 0,XP=q.XP or 0,PeriodKey=source.Key})
		end
	end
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
  local info={Tier=tier,Price=c.Price,ResearchStarsRequired=C.TierStars[tier],Owned=owned~=nil,Unlocked=p.Tier>=tier,Missing=missing}
  if owned then info.NextLevelXP=C.FrameLevelXP[owned.Level];info.NextLevelCost=C.FrameLevelCost[owned.Level];info.NextRankCost=C.RankCost[owned.Rank+1];info.UtilitySlots=owned.Rank+1 end
  frames[id]=info
 end
 for id,r in pairs(C.Rooms) do
  local missing={}; if p.Aquarium.Level<r.Level and not r.Boss then table.insert(missing,{Kind='AquariumLevel',Current=p.Aquarium.Level,Required=r.Level}) end
  if r.Requires and not p.Aquarium.Rooms[r.Requires] then table.insert(missing,{Kind='Room',Id=r.Requires}) end
  if r.Survey and not p.Milestones[r.Survey] then table.insert(missing,{Kind='Survey',Id=r.Survey}) end
  if r.Boss and not p.Milestones.Miremaw then table.insert(missing,{Kind='MiremawCapture'}) end
  rooms[id]={Cost=r.Cost,Level=r.Level,Owned=p.Aquarium.Rooms[id]==true,Preview=r.Preview==true,Missing=missing,CanBuy=not p.Aquarium.Rooms[id] and not r.Preview and not r.Boss and #missing==0 and p.Coins>=r.Cost}
 end
 return frames,rooms
end
function R.ApplyOwner(p,action,d,now)
	local a=p.Aquarium
	if type(d)~='table' then return false,'BadPayload' end
	R.Accrue(p,now)
	local result={Action=action}
	if action=='Exhibit' or action=='Store' or action=='Sell' or action=='Feature' or action=='FavouriteSpecimen' then
		if not P.Id(d.SpecimenId) then return false,'InvalidSpecimen' end
		local s=p.Specimens[d.SpecimenId]; if not s then return false,'UnknownSpecimen' end
		if s.Location=='Pod' then return false,'UnloadFirst' end
		if action=='Exhibit' then
			local t=a.Tanks[d.TankId]; if not t then return false,'TankLocked' end
			if t.SpecimenId and t.SpecimenId~=s.Id then return false,'TankOccupied' end
			local compatible,why=C.Compatible(s.SpeciesId,s.SizeClass,d.TankId); if not compatible then return false,why end
			if s.TankId==d.TankId then return true,result end
			if s.TankId then clearTank(p,s) end
			s.Location='Exhibited'; s.TankId=d.TankId; t.SpecimenId=s.Id
			if not p.FirstExhibits[s.SpeciesId] then p.FirstExhibits[s.SpeciesId]=true; addXP(p,50); counter(p,'NewExhibits',1,now) end
		elseif action=='Store' then clearTank(p,s); s.Location='Stored'
		elseif action=='Sell' then
			local price=R.SpecimenPrice(s); if not price then return false,'SignatureExhibitCannotSell' end
			if (C.Species[s.SpeciesId].Rarity=='Rare' or a.FeaturedSpecimenId==s.Id or s.Favourite) and d.Confirm~=true then return false,'ConfirmRareSale' end
			clearTank(p,s); p.Specimens[s.Id]=nil; p.Coins+=price; result.CoinsAwarded=price
		elseif action=='Feature' then if s.Location~='Exhibited' then return false,'ExhibitFirst' end; a.FeaturedSpecimenId=s.Id
		else if type(d.Favourite)~='boolean' then return false,'BadFavourite' end; s.Favourite=d.Favourite end
		result.SpecimenId=s.Id
	elseif action=='CollectIncome' then
		if a.UnclaimedCoins<=0 then return false,'NoIncome' end
		result.CoinsAwarded=a.UnclaimedCoins; p.Coins+=a.UnclaimedCoins; a.UnclaimedCoins=0; counter(p,'Collections',1,now)
	elseif action=='BuyRoom' then
		local room=C.Rooms[d.RoomId]; if not room then return false,'UnknownRoom' end
		if a.Rooms[d.RoomId] then return false,'RoomOwned' end
		if room.Boss then return false,'MiremawMilestoneRequired' end
		if room.Preview then return false,'PreviewOnly' end
		if a.Level<room.Level then return false,'AquariumLevelRequired' end
		if room.Requires and not a.Rooms[room.Requires] then return false,'PreviousWingRequired' end
		if room.Survey and not p.Milestones[room.Survey] then return false,'SurveyRequired' end
		if not spend(p,room.Cost) then return false,'InsufficientCoins' end
		unlockRoom(p,d.RoomId); once(p,'Room:'..d.RoomId,1,75); counter(p,'Upgrades',1,now)
		result.RoomId=d.RoomId; result.CoinsSpent=room.Cost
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
		a.Treats-=1; a.TreatUntil[s.Id]=now+C.Treat.Seconds
	elseif action=='RenameAquarium' then
		-- Caller must replace d.FilteredName from server text filter, never client.
		if type(d.FilteredName)~='string' or #d.FilteredName<1 or #d.FilteredName>40 then return false,'InvalidFilteredName' end
		a.Name=d.FilteredName
	elseif action=='BuyFrame' or action=='SelectFrame' or action=='LevelFrame' or action=='PromoteFrame' or action=='BuyModule' then
		local frameId=d.FrameId; local def=C.Frames[frameId]; if not def then return false,'UnknownFrame' end
		local owned=p.OwnedFrames[frameId]
		if action=='BuyFrame' then
			if owned then return false,'FrameOwned' end
			if p.Tier<def.Tier then return false,'ResearchTierRequired' end
			if not spend(p,def.Price) then return false,'InsufficientCoins' end
			p.OwnedFrames[frameId]={Rank=1,Level=1,XP=0,LifetimeXP=0,Modules={}}; result.CoinsSpent=def.Price; counter(p,'Upgrades',1,now)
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
			local u=C.Utility[d.ModuleId]; if not u or (u.Pressure and not def.Pressure) or (u.FrameId and u.FrameId~=frameId) then return false,'IncompatibleModule' end
			local prior=owned.Modules[d.ModuleId] or 0; local grade=prior+1
			if grade>owned.Rank or grade>3 then return false,'RankRequired' end
			if prior==0 and count(owned.Modules)>=owned.Rank+1 then return false,'ModuleSlotsFull' end
			local cost=u.GradePrices[grade]; if not spend(p,cost) then return false,'InsufficientCoins' end
			owned.Modules[d.ModuleId]=grade; result.CoinsSpent=cost; result.ModuleId=d.ModuleId; result.Grade=grade; counter(p,'Upgrades',1,now)
		end
		result.FrameId=frameId
	elseif action=='ClaimQuest' then
		if d.Kind~='Daily' and d.Kind~='Weekly' and d.Kind~='Achievements' then return false,'UnknownQuestKind' end
		local period=p.Quests[d.Kind]
  if d.Kind=='Achievements' and d.QuestId==C.SupplyContract.Id then
   local claimed=period.SupplyClaims or 0; local nextIndex=claimed+1
   if d.PeriodKey~=nextIndex then return false,'QuestPeriodExpired' end
   if (period.Counters.Unloaded or 0)<nextIndex*C.SupplyContract.Goal then return false,'QuestIncomplete' end
   period.SupplyClaims=nextIndex; addXP(p,C.SupplyContract.XP); result.XPAwarded=C.SupplyContract.XP; result.QuestId=C.SupplyContract.Id; R.UpdateTier(p,now);return true,result
  end
  if d.Kind~='Achievements' and d.PeriodKey~=period.Key then return false,'QuestPeriodExpired' end
		local selection=if d.Kind=='Daily' then dailyTemplates(p) elseif d.Kind=='Weekly' then C.Weekly else C.Achievements
		local q=nil; for _,v in ipairs(selection) do if v.Id==d.QuestId then q=v; break end end
		if not q then return false,'UnknownQuest' end
		if period.Claims[q.Id] then return false,'AlreadyClaimed' end
		if (period.Counters[q.Counter] or 0)<q.Goal then return false,'QuestIncomplete' end
		period.Claims[q.Id]=true; p.Coins+=q.Coins or 0; addXP(p,q.XP or 0); result.CoinsAwarded=q.Coins or 0; result.XPAwarded=q.XP or 0; result.QuestId=q.Id
	else return false,'UnknownAction' end
	R.UpdateTier(p,now)
	return true,result
end
function R.CanStartMiremaw(p)
 local missing={}; local discovered=0
 for id,data in pairs(p.FishIndex) do if C.Species[id] and not C.Species[id].Apex and data then discovered+=1 end end
 if discovered<5 then table.insert(missing,{Kind='FishIndex',Current=discovered,Required=5}) end
 if p.Tier<4 then table.insert(missing,{Kind='Tier',Current=p.Tier,Required=4}) end
 local kraken=p.OwnedFrames['KRAKEN-04']
 if not kraken or p.ActiveFrame~='KRAKEN-04' then table.insert(missing,{Kind='ActiveFrame',Id='KRAKEN-04'}) end
 if not kraken or (kraken.Modules.HullReinforcement or 0)<1 then table.insert(missing,{Kind='Utility',Id='HullReinforcement'}) end
 if not kraken or (kraken.Modules.PressureSeal or 0)<1 then table.insert(missing,{Kind='Utility',Id='PressureSeal'}) end
 if not p.Milestones.DeepGrottoSurvey then table.insert(missing,{Kind='Survey',Id='DeepGrottoSurvey'}) end
 if p.Milestones.Miremaw then table.insert(missing,{Kind='MiremawAlreadyCaptured'}) end
 return #missing==0,missing
end
function R.SecureSpecimen(p,speciesId,sizeClass,frameId,schoolCount,quality,now)
	local species=C.Species[speciesId]; local frame=C.Frames[frameId]
	if not species or not frame or not C.SizeOrder[sizeClass] or frameId~=p.ActiveFrame or not p.OwnedFrames[frameId] then return false,'InvalidCapture' end
	if not frame.Waters[species.Water] then return false,'WaterCertificationRequired' end
	if quality~='Secure' and quality~='Perfect' then return false,'InvalidQuality' end
	if not P.Int(schoolCount,1,7) or (schoolCount>1 and not frame.School) then return false,'InvalidSchoolCount' end
	if count(p.Specimens)>=C.SpecimenCap then return false,'CollectionFull' end
	local pods,boss=P.PodCounts(p); local maxPods,maxBoss=P.PodCapacity(p)
	if species.Apex then
		if frameId~='KRAKEN-04' or schoolCount~=1 or boss>=maxBoss then return false,'ContainmentUnavailable' end
		if p.Milestones.Miremaw then return false,'AlreadyCapturedMiremaw' end
        if not R.CanStartMiremaw(p) then return false,'MiremawRequirements' end
	elseif pods>=maxPods then return false,'SpecimenPodsFull' end
	R.Accrue(p,now)
	local id='Specimen_'..p.OwnerUserId..'_'..p.NextSpecimen; p.NextSpecimen+=1
	local s={Id=id,SpeciesId=speciesId,SizeClass=sizeClass,Count=schoolCount,Quality=quality,Location='Pod',CapturedAt=now}
	p.Specimens[id]=s
	local old=p.FishIndex[speciesId]; local first=old==nil
	if first then old={FirstAt=now,BestSize=sizeClass,Count=0}; p.FishIndex[speciesId]=old; if not species.Apex then p.ResearchStars+=1 end end
	old.Count+=schoolCount; if C.SizeOrder[sizeClass]>C.SizeOrder[old.BestSize] then old.BestSize=sizeClass end
	counter(p,'Captures',schoolCount,now); if schoolCount>1 then counter(p,'SchoolCaptures',1,now) end
	frameXP(p,if species.Rarity=='Common' then 35 elseif species.Rarity=='Uncommon' then 50 else 75)
	if species.Apex then
		once(p,'Miremaw',3,75); unlockRoom(p,'ApexHall'); counter(p,'Miremaw',1,now)
	end
	R.UpdateTier(p,now)
	return true,{SpecimenId=id,SpeciesId=speciesId,FirstDiscovery=first,Count=schoolCount,Quality=quality,Location='Pod'}
end
function R.Unload(p,now)
	R.Accrue(p,now); local ids={}
	for id,s in pairs(p.Specimens) do if s.Location=='Pod' then s.Location='Stored'; table.insert(ids,id) end end
	table.sort(ids); if #ids==0 then return false,'NoPods' end
	counter(p,'Unloaded',#ids,now); return true,{UnloadedIds=ids,Count=#ids}
end
function R.Milestone(p,kind,value,now)
	R.Accrue(p,now)
	if kind=='Sonar' then counter(p,'Sonar',1,now); if value=='PEBBLEFIN' then counter(p,'FirstContact',1,now) end
	elseif kind=='Event' and C.EventIds[value] then once(p,'Event:'..value,1,40); counter(p,'Events',1,now); frameXP(p,50)
	elseif kind=='Survey' and C.SurveyIds[value] then if once(p,value,2,0) then frameXP(p,80); counter(p,value,1,now) end
	elseif kind=='PressurePrepared' and value==true then if not R.PressurePrepared(p) then return false,'PreparationRequired' end; once(p,'PressurePrepared',0,0)
	else return false,'InvalidMilestone' end
	R.UpdateTier(p,now); return true,{Kind=kind,Value=value}
end
function R.View(p,now)
	local copy={}; for k,v in pairs(p) do if k~='Receipts' and k~='ReceiptOrder' and k~='Migration' then copy[k]=P.Copy(v) end end; R.Accrue(copy,now); local forecast=R.Forecast(copy,now)
	copy.Aquarium.VisitorsPerMin=forecast.VisitorsPerMin; copy.Aquarium.CoinsPerMin=forecast.CoinsPerMin; copy.Aquarium.AttractionPoints=forecast.AttractionPoints; copy.Aquarium.RoomFlowCap=forecast.RoomFlowCap
 copy.Aquarium.VisibleVisitorTarget=if forecast.VisitorsPerMin>0 then math.min(C.VisibleVisitorCap,math.max(1,math.ceil(forecast.VisitorsPerMin/2))) else 0
 local variety,rare={},0; for _,t in pairs(copy.Aquarium.Tanks) do if t.SpecimenId then local s=copy.Specimens[t.SpecimenId];variety[s.SpeciesId]=true;if C.Species[s.SpeciesId].Rarity=='Rare' or C.Species[s.SpeciesId].Apex then rare+=1 end end end
 copy.Aquarium.Prestige=count(copy.Aquarium.Rooms)*10+count(variety)*3+rare*5+count(copy.Aquarium.Decorations)
 copy.FrameRequirements,copy.RoomRequirements=R.UnlockView(copy)
	copy.Quests=R.QuestView(copy); copy.PodCount,copy.LargePodCount=P.PodCounts(copy); copy.PodCapacity,copy.LargePodCapacity=P.PodCapacity(copy)
	for _,s in pairs(copy.Specimens) do local c=C.Species[s.SpeciesId]; s.SaleCoins=R.SpecimenPrice(s); s.Sellable=s.SaleCoins~=nil; s.Rarity=c.Rarity; s.WaterType=c.Water; s.AttractionPoints=c.Attraction end
	copy.Surveys={SaltwaterSurvey=copy.Milestones.SaltwaterSurvey==true,DeepGrottoSurvey=copy.Milestones.DeepGrottoSurvey==true};copy.EventsCompleted={};for eventId in pairs(C.EventIds)do copy.EventsCompleted[eventId]=copy.Milestones['Event:'..eventId]==true end
 local eligible,missing=R.CanStartMiremaw(copy);copy.Miremaw={Eligible=eligible,Completed=copy.Milestones.Miremaw==true,Missing=missing}
 local migration=p.Migration
 if migration and migration.Status=='Complete' then
  local legacy=migration.LegacyProfile
  copy.LegacyAccount={Found=migration.LegacyProfileFound or migration.LegacyFishingFound,Archived=true,CompatibleSettings=P.Copy(migration.CompatibleSettings),UnlockedCosmetics=if legacy then P.Copy(legacy.UnlockedCosmetics) else nil,EquippedCosmetics=if legacy then P.Copy(legacy.EquippedCosmetics) else nil}
 end
 copy.Receipts=nil; copy.ReceiptOrder=nil; copy.Migration=nil; copy.NextSpecimen=nil; copy.Milestones=nil; copy.FirstExhibits=nil
	return copy
end
return R
