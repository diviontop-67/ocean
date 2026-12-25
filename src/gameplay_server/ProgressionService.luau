--!strict
--[[
ProgressionService - server-authoritative Marks, Captain XP/Rank, Atlas,
Bestiary, tutorials and profile update notifications. All mutations go through
ProfileAdapter so settlement markers and rewards commit atomically.
]]

local Players = game:GetService("Players")

local ProgressionService = {}
ProgressionService.__index = ProgressionService

function ProgressionService.new(ctx: any)
	local self = setmetatable({}, ProgressionService)
	self.Ctx = ctx
	self.ProgressionConfig = ctx.ProgressionConfig
	self.Remotes = ctx.Remotes
	self.VoyageDiscoveries = {}
	return self
end

function ProgressionService:_rankFor(xp: number): number
	local schema = self.Ctx and self.Ctx.ProfileSchema
	if schema ~= nil and type(schema.GetRank) == "function" then
		return schema.GetRank(xp)
	end
	local thresholds = (self.ProgressionConfig and self.ProgressionConfig.XPThresholds) or { 0, 100, 250, 450, 700, 1000, 1350, 1750, 2200, 2700 }
	local rank = 1
	for i, t in ipairs(thresholds) do
		if xp >= t then
			rank = i
		else
			break
		end
	end
	return rank
end

function ProgressionService:ResetVoyageTracking(sessionId: string?)
	self.VoyageDiscoveries = {}
	if type(sessionId) == "string" and sessionId ~= "" then
		self.VoyageDiscoveries[sessionId] = { Places = {}, Fish = {}, Monsters = {} }
	end
end

function ProgressionService:_recordDiscovery(kind: string, id: string)
	local sessionId = self.Ctx.Voyage ~= nil and self.Ctx.Voyage.SessionId or nil
	if type(sessionId) ~= "string" or type(kind) ~= "string" or type(id) ~= "string" then
		return
	end
	local record = self.VoyageDiscoveries[sessionId]
	if record == nil then
		record = { Places = {}, Fish = {}, Monsters = {} }
		self.VoyageDiscoveries[sessionId] = record
	end
	local bucket = record[kind]
	if type(bucket) ~= "table" then
		bucket = {}
		record[kind] = bucket
	end
	for _, existing in ipairs(bucket) do
		if existing == id then
			return
		end
	end
	table.insert(bucket, id)
end

function ProgressionService:GetVoyageDiscoveries(sessionId: string?): any
	local sid = sessionId or (self.Ctx.Voyage ~= nil and self.Ctx.Voyage.SessionId or nil)
	local record = sid ~= nil and self.VoyageDiscoveries[sid] or nil
	if record == nil then
		return { Places = {}, Fish = {}, Monsters = {} }
	end
	return {
		Places = table.clone(record.Places or {}),
		Fish = table.clone(record.Fish or {}),
		Monsters = table.clone(record.Monsters or {}),
	}
end

function ProgressionService:_emit(player: Player, profile: any)
	if self.Ctx.ProfileAdapter ~= nil then
		self.Ctx.ProfileAdapter:_mirror(player, profile)
	end
	if self.Remotes ~= nil and self.Remotes.ProfileUpdate ~= nil and player ~= nil and player.Parent == Players then
		pcall(function()
			self.Remotes.ProfileUpdate:FireClient(player, self:PublicProfile(profile))
		end)
	end
end

function ProgressionService:PublicProfile(profile: any)
	if type(profile) ~= "table" then
		return {}
	end
	return {
		Marks = tonumber(profile.Marks) or 0,
		CaptainXP = tonumber(profile.CaptainXP or profile.RankXP) or 0,
		CaptainRank = tonumber(profile.CaptainRank) or 1,
		Refits = table.clone(type(profile.PurchasedRefits) == "table" and profile.PurchasedRefits or {}),
		Atlas = {
			DiscoveredPlaces = table.clone(type(profile.Atlas) == "table" and type(profile.Atlas.DiscoveredPlaces) == "table" and profile.Atlas.DiscoveredPlaces or {}),
			DiscoveredFish = table.clone(type(profile.Atlas) == "table" and type(profile.Atlas.DiscoveredFish) == "table" and profile.Atlas.DiscoveredFish or {}),
			SeenMonsters = table.clone(type(profile.Atlas) == "table" and type(profile.Atlas.SeenMonsters) == "table" and profile.Atlas.SeenMonsters or {}),
		},
		Bestiary = table.clone(type(profile.Bestiary) == "table" and profile.Bestiary or {}),
		LifetimeStats = table.clone(type(profile.LifetimeStats) == "table" and profile.LifetimeStats or {}),
		SpecimensCollected = math.max(0, math.floor(tonumber(profile.SpecimensCollected) or 0)),
		TrapSpecimen = table.clone(type(profile.TrapSpecimen) == "table" and profile.TrapSpecimen or {}),
		UnlockedCosmetics = table.clone(type(profile.UnlockedCosmetics) == "table" and profile.UnlockedCosmetics or {}),
		EquippedCosmetics = table.clone(type(profile.EquippedCosmetics) == "table" and profile.EquippedCosmetics or {}),
		ProgressionUnlocks = table.clone(type(profile.ProgressionUnlocks) == "table" and profile.ProgressionUnlocks or {}),
		VoyageLogbook = table.clone(type(profile.VoyageLogbook) == "table" and profile.VoyageLogbook or {}),
	}
end

function ProgressionService:AddXP(player: Player, amount: number, reason: string?): (boolean, number)
	if player == nil or player.Parent ~= Players then
		return false, 0
	end
	local clean = math.max(0, math.floor(tonumber(amount) or 0))
	if clean <= 0 then
		return false, 0
	end
	local adapter = self.Ctx.ProfileAdapter
	if adapter == nil then
		return false, 0
	end
	local ok, result = adapter:Mutate(player, function(profile)
		local xp = math.max(0, math.floor(tonumber(profile.CaptainXP or profile.RankXP) or 0))
		local newXP = xp + clean
		profile.CaptainXP = newXP
		profile.RankXP = newXP
		local thresholds = (self.ProgressionConfig and self.ProgressionConfig.XPThresholds) or { 0, 100, 250, 450, 700, 1000, 1350, 1750, 2200, 2700 }
		local rank = 1
		for i, t in ipairs(thresholds) do
			if newXP >= t then
				rank = i
			else
				break
			end
		end
		profile.CaptainRank = rank
		return profile, { CaptainXP = newXP, CaptainRank = rank, Reason = reason }
	end)
	if ok then
		local profile = adapter:Get(player)
		if profile ~= nil then
			self:_emit(player, profile)
		end
		local resultInfo = if type(result) == "table" then result else {}
		return true, tonumber(resultInfo.CaptainRank) or 1
	end
	return false, 0
end

function ProgressionService:GrantMarks(player: Player, amount: number, reason: string?): (boolean, number)
	if player == nil or player.Parent ~= Players then
		return false, 0
	end
	local clean = math.max(0, math.floor(tonumber(amount) or 0))
	if clean <= 0 then
		return false, 0
	end
	local adapter = self.Ctx.ProfileAdapter
	if adapter == nil then
		return false, 0
	end
	local ok, result = adapter:Mutate(player, function(profile)
		profile.Marks = math.max(0, math.floor(tonumber(profile.Marks) or 0)) + clean
		return profile, { Marks = profile.Marks, Reason = reason }
	end)
	if ok then
		local profile = adapter:Get(player)
		if profile ~= nil then
			self:_emit(player, profile)
		end
		return true, if type(result) == "table" then tonumber(result.Marks) or 0 else 0
	end
	return false, 0
end

function ProgressionService:AwardDiscovery(player: Player, placeId: string, xp: number?): boolean
	if player == nil or player.Parent ~= Players then
		return false
	end
	local adapter = self.Ctx.ProfileAdapter
	if adapter == nil then
		return false
	end
	local rewards = (self.ProgressionConfig and self.ProgressionConfig.Rewards) or {}
	local defaultXP = if placeId == "BrokenFleet" then (rewards.DiscoveryBrokenFleetXP or 60)
		elseif placeId == "LanternHouse" then (rewards.DiscoveryLanternHouseXP or 60)
		else (rewards.DiscoveryTunnelXP or 10)
	local rewardXP = math.max(0, math.floor(tonumber(xp) or defaultXP))
	local firstTime = false
	local ok = adapter:Mutate(player, function(profile)
		profile.Atlas = type(profile.Atlas) == "table" and profile.Atlas or {}
		profile.Atlas.DiscoveredPlaces = type(profile.Atlas.DiscoveredPlaces) == "table" and profile.Atlas.DiscoveredPlaces or {}
		if profile.Atlas.DiscoveredPlaces[placeId] ~= true then
			profile.Atlas.DiscoveredPlaces[placeId] = true
			firstTime = true
			local current = math.max(0, math.floor(tonumber(profile.CaptainXP or profile.RankXP) or 0))
			profile.CaptainXP = current + rewardXP
			profile.RankXP = profile.CaptainXP
			local thresholds = (self.ProgressionConfig and self.ProgressionConfig.XPThresholds) or { 0, 100, 250, 450, 700, 1000, 1350, 1750, 2200, 2700 }
			local rank = 1
			for i, t in ipairs(thresholds) do
				if profile.CaptainXP >= t then
					rank = i
				else
					break
				end
			end
			profile.CaptainRank = rank
		end
		return profile, { FirstTime = firstTime, PlaceId = placeId, XP = rewardXP }
	end)
	if ok and firstTime then
		local profile = adapter:Get(player)
		if profile ~= nil then
			self:_emit(player, profile)
		end
		self:_recordDiscovery("Places", placeId)
		if self.Ctx.Analytics ~= nil then
			self.Ctx.Analytics.Log(player, "POIDiscovered", 1)
			self.Ctx.Analytics.LogFunnel(player, "FirstDiscovery")
		end
	end
	return ok and firstTime
end

function ProgressionService:RecordFishDiscovery(player: Player, speciesId: string): boolean
	if player == nil or player.Parent ~= Players or type(speciesId) ~= "string" then
		return false
	end
	local adapter = self.Ctx.ProfileAdapter
	if adapter == nil then
		return false
	end
	local firstTime = false
	local firstCatchEver = false
	local rewards = (self.ProgressionConfig and self.ProgressionConfig.Rewards) or {}
	local ok = adapter:Mutate(player, function(profile)
		profile.Atlas = type(profile.Atlas) == "table" and profile.Atlas or {}
		profile.Atlas.DiscoveredFish = type(profile.Atlas.DiscoveredFish) == "table" and profile.Atlas.DiscoveredFish or {}
		profile.LifetimeStats = type(profile.LifetimeStats) == "table" and profile.LifetimeStats or {}
		firstCatchEver = (tonumber(profile.LifetimeStats.FishCaught) or 0) == 0
		local existing = profile.Atlas.DiscoveredFish[speciesId]
		if existing == nil then
			profile.Atlas.DiscoveredFish[speciesId] = true
			firstTime = true
			local current = math.max(0, math.floor(tonumber(profile.CaptainXP or profile.RankXP) or 0))
			profile.CaptainXP = current + (rewards.FirstFishSpeciesXP or 10)
			profile.RankXP = profile.CaptainXP
			profile.CaptainRank = self:_rankFor(profile.CaptainXP)
		elseif type(existing) == "table" then
			existing.Count = (tonumber(existing.Count) or 0) + 1
		end
		profile.LifetimeStats.FishCaught = math.max(0, math.floor(tonumber(profile.LifetimeStats.FishCaught) or 0)) + 1
		return profile, { FirstTime = firstTime, SpeciesId = speciesId, FirstCatch = firstCatchEver }
	end)
	if ok then
		local profile = adapter:Get(player)
		if profile ~= nil then
			self:_emit(player, profile)
		end
		if firstTime then
			self:_recordDiscovery("Fish", speciesId)
		end
		if firstCatchEver and self.Ctx.Analytics ~= nil then
			self.Ctx.Analytics.Log(player, "FirstFishCaught", 1)
		elseif self.Ctx.Analytics ~= nil and type(self.Ctx.Analytics.Increment) == "function" then
			self.Ctx.Analytics.Increment("QA_FishCaught", 1)
		end
	end
	return ok and firstTime
end

function ProgressionService:MarkFishCooked(player: Player): boolean
	if player == nil or player.Parent ~= Players then
		return false
	end
	local adapter = self.Ctx.ProfileAdapter
	if adapter == nil then
		return false
	end
	local rewards = (self.ProgressionConfig and self.ProgressionConfig.Rewards) or {}
	local firstCookEver = false
	local ok = adapter:Mutate(player, function(profile)
		local current = math.max(0, math.floor(tonumber(profile.CaptainXP or profile.RankXP) or 0))
		profile.CaptainXP = current + (rewards.FishCookedXP or 5)
		profile.RankXP = profile.CaptainXP
		profile.CaptainRank = self:_rankFor(profile.CaptainXP)
		profile.LifetimeStats = type(profile.LifetimeStats) == "table" and profile.LifetimeStats or {}
		firstCookEver = (tonumber(profile.LifetimeStats.FishCooked) or 0) == 0
		profile.LifetimeStats.FishCooked = math.max(0, math.floor(tonumber(profile.LifetimeStats.FishCooked) or 0)) + 1
		return profile, { CaptainXP = profile.CaptainXP, FirstCook = firstCookEver }
	end)
	if ok then
		local profile = adapter:Get(player)
		if profile ~= nil then
			self:_emit(player, profile)
		end
		if self.Ctx.Analytics ~= nil then
			if firstCookEver then
				self.Ctx.Analytics.Log(player, "FirstFishCooked", 1)
			elseif type(self.Ctx.Analytics.Increment) == "function" then
				self.Ctx.Analytics.Increment("QA_FishCooked", 1)
			end
		end
	end
	return ok
end

function ProgressionService:AwardMonsterOutcome(player: Player, monsterId: string, outcome: string, rewards: any?): boolean
	if player == nil or player.Parent ~= Players then
		return false
	end
	local adapter = self.Ctx.ProfileAdapter
	if adapter == nil then
		return false
	end
	local monsterCatalog = self.Ctx.MonsterCatalog
	local spec = if monsterCatalog ~= nil and monsterCatalog.Get ~= nil then monsterCatalog.Get(monsterId) else nil
	local rewardSpec = rewards or (spec and spec.Rewards and spec.Rewards[outcome]) or { Marks = 0, CaptainXP = 0 }
	local firstSeen = false
	local ok = adapter:Mutate(player, function(profile)
		profile.Bestiary = type(profile.Bestiary) == "table" and profile.Bestiary or {}
		local entry = profile.Bestiary[monsterId]
		if type(entry) ~= "table" then
			entry = { Seen = false, Encounters = 0, Wins = 0, Escaped = 0, DrivenOff = 0, Defeated = 0 }
			profile.Bestiary[monsterId] = entry
		end
		firstSeen = entry.Seen ~= true
		entry.Seen = true
		entry.Encounters = math.max(0, math.floor(tonumber(entry.Encounters) or 0)) + 1
		profile.Atlas = type(profile.Atlas) == "table" and profile.Atlas or {}
		profile.Atlas.SeenMonsters = type(profile.Atlas.SeenMonsters) == "table" and profile.Atlas.SeenMonsters or {}
		profile.Atlas.SeenMonsters[monsterId] = true
		profile.Atlas.EncounterOutcomes = type(profile.Atlas.EncounterOutcomes) == "table" and profile.Atlas.EncounterOutcomes or {}
		profile.Atlas.EncounterOutcomes[monsterId] = outcome
		if outcome == "Defeated" then
			entry.Defeated = (tonumber(entry.Defeated) or 0) + 1
			entry.Wins = (tonumber(entry.Wins) or 0) + 1
		elseif outcome == "DrivenOff" then
			entry.DrivenOff = (tonumber(entry.DrivenOff) or 0) + 1
			entry.Wins = (tonumber(entry.Wins) or 0) + 1
		else
			entry.Escaped = (tonumber(entry.Escaped) or 0) + 1
		end
		profile.Marks = math.max(0, math.floor(tonumber(profile.Marks) or 0)) + math.max(0, math.floor(tonumber(rewardSpec.Marks) or 0))
		local xp = math.max(0, math.floor(tonumber(profile.CaptainXP or profile.RankXP) or 0)) + math.max(0, math.floor(tonumber(rewardSpec.CaptainXP or rewardSpec.RankXP) or 0))
		profile.CaptainXP = xp
		profile.RankXP = xp
		profile.CaptainRank = if self.Ctx.ProfileSchema and self.Ctx.ProfileSchema.GetRank then self.Ctx.ProfileSchema.GetRank(xp) else (tonumber(profile.CaptainRank) or 1)
		profile.LifetimeStats = type(profile.LifetimeStats) == "table" and profile.LifetimeStats or {}
		local stats = profile.LifetimeStats
		if outcome == "Defeated" then
			stats.MonstersDefeated = (tonumber(stats.MonstersDefeated) or 0) + 1
		elseif outcome == "DrivenOff" then
			stats.MonstersDrivenOff = (tonumber(stats.MonstersDrivenOff) or 0) + 1
		else
			stats.MonstersEscaped = (tonumber(stats.MonstersEscaped) or 0) + 1
		end
		profile.LifetimeMonsterEncounters = math.max(0, math.floor(tonumber(profile.LifetimeMonsterEncounters) or 0)) + 1
		return profile, { MonsterId = monsterId, Outcome = outcome }
	end)
	if ok then
		local profile = adapter:Get(player)
		if profile ~= nil then
			self:_emit(player, profile)
		end
		if firstSeen then
			self:_recordDiscovery("Monsters", monsterId)
		end
	end
	return ok
end

function ProgressionService:AwardTrapSpecimen(player: Player, monsterId: string, bonusMarks: number?): (boolean, number)
	if player == nil or player.Parent ~= Players then
		return false, 0
	end
	if type(monsterId) ~= "string" or monsterId == "" or #monsterId > 48 then
		return false, 0
	end
	local adapter = self.Ctx.ProfileAdapter
	if adapter == nil then
		return false, 0
	end
	-- Bounded one-shot bonus: the trap rules specify 10 Marks; clamp any caller value.
	local bonus = math.clamp(math.floor(tonumber(bonusMarks) or 10), 0, 50)
	local ok = adapter:Mutate(player, function(profile)
		profile.SpecimensCollected = math.clamp(math.max(0, math.floor(tonumber(profile.SpecimensCollected) or 0)) + 1, 0, 999)
		profile.TrapSpecimen = type(profile.TrapSpecimen) == "table" and profile.TrapSpecimen or {}
		local entry = profile.TrapSpecimen[monsterId]
		if type(entry) ~= "table" then
			entry = { Count = 0, LastCollectedAt = 0 }
			profile.TrapSpecimen[monsterId] = entry
		end
		entry.Count = math.clamp(math.max(0, math.floor(tonumber(entry.Count) or 0)) + 1, 0, 999)
		entry.LastCollectedAt = os.time()
		profile.Atlas = type(profile.Atlas) == "table" and profile.Atlas or {}
		profile.Atlas.SeenMonsters = type(profile.Atlas.SeenMonsters) == "table" and profile.Atlas.SeenMonsters or {}
		profile.Atlas.SeenMonsters[monsterId] = true
		profile.LifetimeStats = type(profile.LifetimeStats) == "table" and profile.LifetimeStats or {}
		profile.LifetimeStats.TrapSpecimens = math.clamp(math.max(0, math.floor(tonumber(profile.LifetimeStats.TrapSpecimens) or 0)) + 1, 0, 999)
		profile.Marks = math.max(0, math.floor(tonumber(profile.Marks) or 0)) + bonus
		return profile, {
			MonsterId = monsterId,
			BonusMarks = bonus,
			Marks = profile.Marks,
			SpecimensCollected = profile.SpecimensCollected,
		}
	end)
	if ok then
		local profile = adapter:Get(player)
		if profile ~= nil then
			self:_emit(player, profile)
		end
		return true, bonus
	end
	return false, 0
end

function ProgressionService:GetRank(player: Player): number
	local profile = self.Ctx.ProfileAdapter ~= nil and self.Ctx.ProfileAdapter:Get(player) or nil
	if profile == nil then
		return 1
	end
	return tonumber(profile.CaptainRank) or 1
end

return ProgressionService
