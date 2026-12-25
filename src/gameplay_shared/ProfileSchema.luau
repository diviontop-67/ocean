--!strict
--[[
ProfileSchema - persistent player profile defaults, reconciliation and bounded
history helpers. Shared between PlayerDataService and pure Lune tests.
Permanent data only: Marks, Captain XP/Rank, refits, Atlas/Bestiary,
TutorialSeen, processed settlements and lifetime stats.
]]

local function requireSibling(name: string): any
	if script ~= nil and script.Parent ~= nil then
		local ok, mod = pcall(function()
			return require(script.Parent:FindFirstChild(name))
		end)
		if ok and mod ~= nil then
			return mod
		end
	end
	local ok2, mod2 = pcall(function()
		return require("./" .. name)
	end)
	if ok2 and mod2 ~= nil then
		return mod2
	end
	local ok3, mod3 = pcall(function()
		return require("./" .. name .. ".luau")
	end)
	if ok3 then
		return mod3
	end
	return nil
end

local ProgressionConfig = requireSibling("ProgressionConfig")
local ShipCosmeticCatalog = requireSibling("ShipCosmeticCatalog")
local ProgressionUnlockCatalog = requireSibling("ProgressionUnlockCatalog")
local VoyageLogbook = requireSibling("VoyageLogbook")

local Schema = {}

local SCHEMA_VERSION = 3

local DEFAULT_THRESHOLDS = { 0, 100, 250, 450, 700, 1000, 1350, 1750, 2200, 2700 }

local function thresholds(): { number }
	if type(ProgressionConfig) == "table" and type(ProgressionConfig.XPThresholds) == "table" then
		return ProgressionConfig.XPThresholds
	end
	return DEFAULT_THRESHOLDS
end

function Schema.GetRank(totalXP: number): number
	local xp = math.max(0, math.floor(tonumber(totalXP) or 0))
	local list = thresholds()
	local rank = 1
	for i, t in ipairs(list) do
		if xp >= t then
			rank = i
		else
			break
		end
	end
	return math.clamp(rank, 1, #list)
end

function Schema.Default(): { [string]: any }
	return {
		SchemaVersion = SCHEMA_VERSION,
		Marks = 0,
		CaptainXP = 0,
		RankXP = 0,
		CaptainRank = 1,
		Refits = {
			HullReinforcement = 0,
			SailHandling = 0,
			HarpoonWinch = 0,
		},
		PurchasedRefits = {
			HullReinforcement = 0,
			SailHandling = 0,
			HarpoonWinch = 0,
		},
		UnlockedCosmetics = {},
		EquippedCosmetics = {},
		ProgressionUnlocks = {},
		VoyageLogbook = {},
		Atlas = {
			DiscoveredPlaces = { StartingTunnel = true, BrokenFleet = false, LanternHouse = false },
			DiscoveredFish = {},
			SeenMonsters = {},
			EncounterOutcomes = {},
			SurveyCompletions = {},
		},
		Bestiary = {
			Kraken = { Seen = false, Encounters = 0, Wins = 0, Escaped = 0, DrivenOff = 0, Defeated = 0 },
			AbyssalSerpent = { Seen = false, Encounters = 0, Wins = 0, Escaped = 0, DrivenOff = 0, Defeated = 0 },
		},
		TutorialSeen = {},
		ProcessedSettlements = {},
		ProcessedSettlementOrder = {},
		-- Broken Fleet trap specimen collection (bounded lifetime count + per-monster record).
		SpecimensCollected = 0,
		TrapSpecimen = {},
		LifetimeStats = {
			VoyagesCompleted = 0,
			VoyagesReturned = 0,
			VoyagesLost = 0,
			MonstersEscaped = 0,
			MonstersDrivenOff = 0,
			MonstersDefeated = 0,
			FishCaught = 0,
			FishCooked = 0,
			RefitsPurchased = 0,
			TrapSpecimens = 0,
			SurveysCompleted = 0,
		},
		LifetimeVoyages = 0,
		LifetimeMonsterEncounters = 0,
	}
end

local function finiteInt(value: any, fallback: number, minValue: number?): number
	local n = tonumber(value)
	if n == nil or n ~= n or n == math.huge or n == -math.huge then
		return fallback
	end
	n = math.floor(n)
	if minValue ~= nil and n < minValue then
		return minValue
	end
	return n
end

local function copyTable(src: any): { [any]: any }
	local out = {}
	if type(src) == "table" then
		for k, v in pairs(src) do
			if type(v) == "table" then
				out[k] = copyTable(v)
			elseif type(v) == "number" or type(v) == "string" or type(v) == "boolean" then
				out[k] = v
			end
		end
	end
	return out
end

local function normalizeIdSet(raw: any, catalog: any): { [string]: boolean }
	local out = {}
	if type(raw) ~= "table" then
		return out
	end
	local function valid(id: any): boolean
		if type(id) ~= "string" or #id == 0 or #id > 48 then
			return false
		end
		if catalog ~= nil and type(catalog.IsValidId) == "function" then
			return catalog.IsValidId(id) == true
		end
		return true
	end
	for key, value in pairs(raw) do
		-- Legacy list form: { "CosmeticId", ... } -> set form.
		if type(key) == "number" and valid(value) then
			out[value] = true
		elseif type(key) == "string" and valid(key) then
			if value == true or (type(value) == "number" and value > 0) then
				out[key] = true
			end
		end
	end
	return out
end

local function normalizeEquippedCosmetics(raw: any): { [string]: string }
	if type(raw) ~= "table" then
		return {}
	end
	if ShipCosmeticCatalog ~= nil and type(ShipCosmeticCatalog.NormalizeEquipped) == "function" then
		return ShipCosmeticCatalog.NormalizeEquipped(raw)
	end
	local out = {}
	for slot, cosmeticId in pairs(raw) do
		if type(slot) == "string" and type(cosmeticId) == "string" and #cosmeticId > 0 and #cosmeticId <= 48 then
			out[slot] = cosmeticId
		end
	end
	return out
end

local function normalizeSurveyCompletions(raw: any): { [string]: number }
	local out = {}
	if type(raw) ~= "table" then
		return out
	end
	local keys = {}
	for zoneId, count in pairs(raw) do
		if type(zoneId) == "string" and #zoneId > 0 and #zoneId <= 48 then
			local n = if count == true then 1 else tonumber(count)
			if n ~= nil and n == n and n ~= math.huge and n ~= -math.huge then
				table.insert(keys, zoneId)
			end
		end
	end
	table.sort(keys)
	for i = 1, math.min(#keys, 32) do
		local zoneId = keys[i]
		local count = raw[zoneId]
		local n = if count == true then 1 else tonumber(count)
		out[zoneId] = math.clamp(math.floor(n or 0), 0, 999)
	end
	return out
end

function Schema.Reconcile(data: any): { [string]: any }
	local defaults = Schema.Default()
	if type(data) ~= "table" then
		return defaults
	end
	local out = copyTable(data)
	for key, value in pairs(defaults) do
		if out[key] == nil then
			out[key] = copyTable(value)
		end
	end
	if type(out.Refits) ~= "table" then
		out.Refits = copyTable(defaults.Refits)
	end
	for id, level in pairs(defaults.Refits) do
		out.Refits[id] = math.clamp(finiteInt(out.Refits[id], level, 0), 0, 3)
	end
	if type(out.PurchasedRefits) ~= "table" then
		out.PurchasedRefits = {}
	end
	for id, level in pairs(defaults.PurchasedRefits) do
		local current = math.max(
			finiteInt(out.PurchasedRefits[id], level, 0),
			finiteInt(out.Refits[id], level, 0)
		)
		out.PurchasedRefits[id] = math.clamp(current, 0, 3)
		out.Refits[id] = out.PurchasedRefits[id]
	end
	out.Marks = finiteInt(out.Marks, 0, 0)
	local xp = math.max(finiteInt(out.CaptainXP, 0, 0), finiteInt(out.RankXP, 0, 0))
	out.CaptainXP = xp
	out.RankXP = xp
	out.CaptainRank = Schema.GetRank(xp)
	out.SchemaVersion = SCHEMA_VERSION

	if type(out.Atlas) ~= "table" then
		out.Atlas = copyTable(defaults.Atlas)
	end
	if type(out.Atlas.DiscoveredPlaces) ~= "table" then
		out.Atlas.DiscoveredPlaces = {}
	end
	for _, placeId in ipairs({ "StartingTunnel", "BrokenFleet", "LanternHouse" }) do
		if out.Atlas.DiscoveredPlaces[placeId] == nil then
			out.Atlas.DiscoveredPlaces[placeId] = (placeId == "StartingTunnel")
		else
			out.Atlas.DiscoveredPlaces[placeId] = out.Atlas.DiscoveredPlaces[placeId] == true
		end
	end
	for _, key in ipairs({ "DiscoveredFish", "SeenMonsters", "EncounterOutcomes" }) do
		if type(out.Atlas[key]) ~= "table" then
			out.Atlas[key] = {}
		end
	end
	out.Atlas.SurveyCompletions = normalizeSurveyCompletions(out.Atlas.SurveyCompletions)

	if type(out.Bestiary) ~= "table" then
		out.Bestiary = copyTable(defaults.Bestiary)
	end
	for _, monsterId in ipairs({ "Kraken", "AbyssalSerpent" }) do
		local entry = out.Bestiary[monsterId]
		if type(entry) ~= "table" then
			entry = copyTable(defaults.Bestiary[monsterId])
			out.Bestiary[monsterId] = entry
		end
		entry.Seen = entry.Seen == true
		for _, field in ipairs({ "Encounters", "Wins", "Escaped", "DrivenOff", "Defeated" }) do
			entry[field] = finiteInt(entry[field], 0, 0)
		end
	end

	if type(out.TutorialSeen) ~= "table" then
		out.TutorialSeen = {}
	end
	for key, value in pairs(out.TutorialSeen) do
		out.TutorialSeen[key] = value == true
	end

	if type(out.ProcessedSettlements) ~= "table" then
		out.ProcessedSettlements = {}
	end
	if type(out.ProcessedSettlementOrder) ~= "table" then
		out.ProcessedSettlementOrder = {}
	end
	local maxSettlements = 50
	local order = {}
	local seen = {}
	for _, id in ipairs(out.ProcessedSettlementOrder) do
		if type(id) == "string" and id ~= "" and out.ProcessedSettlements[id] == true and not seen[id] then
			table.insert(order, id)
			seen[id] = true
		end
	end
	for id, value in pairs(out.ProcessedSettlements) do
		if type(id) == "string" and value == true and not seen[id] then
			table.insert(order, id)
			seen[id] = true
		end
	end
	local kept = {}
	if #order > maxSettlements then
		for i = #order - maxSettlements + 1, #order do
			table.insert(kept, order[i])
		end
	else
		kept = order
	end
	local processed = {}
	for _, id in ipairs(kept) do
		processed[id] = true
	end
	out.ProcessedSettlements = processed
	out.ProcessedSettlementOrder = kept

	if type(out.LifetimeStats) ~= "table" then
		out.LifetimeStats = copyTable(defaults.LifetimeStats)
	end
	for key, value in pairs(defaults.LifetimeStats) do
		out.LifetimeStats[key] = finiteInt(out.LifetimeStats[key], value, 0)
	end
	out.LifetimeVoyages = finiteInt(out.LifetimeVoyages, out.LifetimeStats.VoyagesCompleted, 0)
	out.LifetimeMonsterEncounters = finiteInt(out.LifetimeMonsterEncounters, out.LifetimeStats.MonstersEscaped + out.LifetimeStats.MonstersDrivenOff + out.LifetimeStats.MonstersDefeated, 0)
	out.SpecimensCollected = math.clamp(finiteInt(out.SpecimensCollected, 0, 0), 0, 999)
	if type(out.TrapSpecimen) ~= "table" then
		out.TrapSpecimen = {}
	end
	for monsterId, entry in pairs(out.TrapSpecimen) do
		if type(monsterId) ~= "string" or type(entry) ~= "table" then
			out.TrapSpecimen[monsterId] = nil
		else
			entry.Count = math.clamp(finiteInt(entry.Count, 0, 0), 0, 999)
			entry.LastCollectedAt = finiteInt(entry.LastCollectedAt, 0, 0)
		end
	end
	out.UnlockedCosmetics = normalizeIdSet(out.UnlockedCosmetics, ShipCosmeticCatalog)
	out.EquippedCosmetics = normalizeEquippedCosmetics(out.EquippedCosmetics)
	out.ProgressionUnlocks = normalizeIdSet(out.ProgressionUnlocks, ProgressionUnlockCatalog)
	if VoyageLogbook ~= nil and type(VoyageLogbook.Reconcile) == "function" then
		out.VoyageLogbook = VoyageLogbook.Reconcile(out.VoyageLogbook)
	else
		out.VoyageLogbook = if type(out.VoyageLogbook) == "table" then out.VoyageLogbook else {}
	end
	return out
end

return table.freeze(Schema)
