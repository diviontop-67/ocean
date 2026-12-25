--!strict
--[[
CosmeticRules - pure profile/cosmetic progression rules shared by
CosmeticService, CosmeticController and Lune tests. Builds the unlock context
from the player profile (rank + lifetime achievements + atlas discoveries),
evaluates ShipCosmeticCatalog and ProgressionUnlockCatalog eligibility, and
resolves equip/unequip mutations. Never touches Services or live state.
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
	for _, candidate in ipairs({ "./" .. name, "./" .. name .. ".luau", "../gameplay_shared/" .. name }) do
		local ok, mod = pcall(function()
			return require(candidate)
		end)
		if ok and mod ~= nil then
			return mod
		end
	end
	return nil
end

local ShipCosmeticCatalog = requireSibling("ShipCosmeticCatalog")
local ProgressionUnlockCatalog = requireSibling("ProgressionUnlockCatalog")
local ProgressionConfig = requireSibling("ProgressionConfig")

local Rules = {}

local DEFAULT_THRESHOLDS = { 0, 100, 250, 450, 700, 1000, 1350, 1750, 2200, 2700 }

local function thresholds(): { number }
	if type(ProgressionConfig) == "table" and type(ProgressionConfig.XPThresholds) == "table" then
		return ProgressionConfig.XPThresholds
	end
	return DEFAULT_THRESHOLDS
end

local function rankForXP(xp: number): number
	local list = thresholds()
	local rank = 1
	for i, value in ipairs(list) do
		if xp >= value then
			rank = i
		else
			break
		end
	end
	return math.clamp(rank, 1, #list)
end

local function finiteInt(value: any, fallback: number): number
	local n = tonumber(value)
	if n == nil or n ~= n or n == math.huge or n == -math.huge then
		return fallback
	end
	return math.max(0, math.floor(n))
end

local function copyMap(raw: any): { [string]: any }
	local out = {}
	if type(raw) == "table" then
		for key, value in pairs(raw) do
			if type(key) == "string" then
				out[key] = value
			end
		end
	end
	return out
end

local function ensureProfileTables(profile: any)
	if type(profile.UnlockedCosmetics) ~= "table" then
		profile.UnlockedCosmetics = {}
	end
	if type(profile.EquippedCosmetics) ~= "table" then
		profile.EquippedCosmetics = {}
	end
	if type(profile.ProgressionUnlocks) ~= "table" then
		profile.ProgressionUnlocks = {}
	end
	if type(profile.Atlas) ~= "table" then
		profile.Atlas = {}
	end
	if type(profile.LifetimeStats) ~= "table" then
		profile.LifetimeStats = {}
	end
end

function Rules.AchievementCounts(profile: any): { [string]: number }
	local stats = if type(profile) == "table" and type(profile.LifetimeStats) == "table" then profile.LifetimeStats else {}
	local atlas = if type(profile) == "table" and type(profile.Atlas) == "table" then profile.Atlas else {}
	local places = if type(atlas.DiscoveredPlaces) == "table" then atlas.DiscoveredPlaces else {}
	return {
		VoyagesReturned = finiteInt(stats.VoyagesReturned, 0),
		VoyagesCompleted = finiteInt(stats.VoyagesCompleted, 0),
		FishCaught = finiteInt(stats.FishCaught, 0),
		MonstersDefeated = finiteInt(stats.MonstersDefeated, 0),
		BrokenFleetDiscovered = if places.BrokenFleet == true then 1 else 0,
		LanternHouseDiscovered = if places.LanternHouse == true then 1 else 0,
	}
end

function Rules.BuildContext(profile: any): { [string]: any }
	if type(profile) ~= "table" then
		return { Rank = 1, Achievements = Rules.AchievementCounts(nil), ProgressionUnlocks = {} }
	end
	local xp = finiteInt(profile.CaptainXP or profile.RankXP, 0)
	local storedRank = finiteInt(profile.CaptainRank, 1)
	local rank = math.max(1, math.min(math.max(storedRank, rankForXP(xp)), 10))
	local clean = if ShipCosmeticCatalog ~= nil and type(ShipCosmeticCatalog.SanitizeContext) == "function"
		then ShipCosmeticCatalog.SanitizeContext({ Rank = rank, Achievements = Rules.AchievementCounts(profile) })
		else { Rank = rank, Achievements = Rules.AchievementCounts(profile) }
	clean.ProgressionUnlocks = copyMap(profile.ProgressionUnlocks)
	return clean
end

function Rules.IsUnlockedCosmetic(profile: any, cosmeticId: any): boolean
	if type(profile) ~= "table" or type(profile.UnlockedCosmetics) ~= "table" then
		return false
	end
	return profile.UnlockedCosmetics[cosmeticId] == true
end

function Rules.MeetsCosmeticRequirement(profile: any, cosmeticId: any): boolean
	if ShipCosmeticCatalog == nil or not ShipCosmeticCatalog.IsValidId(cosmeticId) then
		return false
	end
	return ShipCosmeticCatalog.MeetsUnlockCondition(cosmeticId, Rules.BuildContext(profile)) == true
end

-- Pure evaluation: returns the ids that WOULD be granted. Nothing is written.
function Rules.EvaluateUnlocks(profile: any): any
	local order = if ShipCosmeticCatalog ~= nil then ShipCosmeticCatalog.Order else {}
	local context = Rules.BuildContext(profile)
	local unlockedCosmetics = copyMap(if type(profile) == "table" then profile.UnlockedCosmetics else nil)
	local progressionSet = copyMap(if type(profile) == "table" then profile.ProgressionUnlocks else nil)
	local newCosmetics = {}
	for _, cosmeticId in ipairs(order) do
		if unlockedCosmetics[cosmeticId] ~= true and ShipCosmeticCatalog.MeetsUnlockCondition(cosmeticId, context) then
			table.insert(newCosmetics, cosmeticId)
			unlockedCosmetics[cosmeticId] = true
		end
	end
	local newProgression = {}
	if ProgressionUnlockCatalog ~= nil then
		for _, unlockId in ipairs(ProgressionUnlockCatalog.Order) do
			if progressionSet[unlockId] ~= true then
				local ok = ProgressionUnlockCatalog.CanUnlock(unlockId, context, progressionSet)
				if ok then
					table.insert(newProgression, unlockId)
					progressionSet[unlockId] = true
				end
			end
		end
	end
	return {
		NewCosmetics = newCosmetics,
		NewProgressionUnlocks = newProgression,
		Context = context,
		UnlockedCosmetics = unlockedCosmetics,
		ProgressionUnlocks = progressionSet,
	}
end

-- Mutates the passed profile table in place. Call only inside a successful
-- ProfileAdapter:Mutate callback so profile persistence is atomic.
function Rules.ApplyUnlocks(profile: any): any
	local evaluation = Rules.EvaluateUnlocks(profile)
	ensureProfileTables(profile)
	for _, cosmeticId in ipairs(evaluation.NewCosmetics) do
		profile.UnlockedCosmetics[cosmeticId] = true
	end
	for _, unlockId in ipairs(evaluation.NewProgressionUnlocks) do
		profile.ProgressionUnlocks[unlockId] = true
	end
	return {
		NewCosmetics = evaluation.NewCosmetics,
		NewProgressionUnlocks = evaluation.NewProgressionUnlocks,
		Context = evaluation.Context,
	}
end

function Rules.IsAssetReady(cosmeticId: any, resolver: any): boolean
	if ShipCosmeticCatalog == nil or not ShipCosmeticCatalog.IsValidId(cosmeticId) then
		return false
	end
	if type(resolver) == "function" then
		local ok, result = pcall(resolver, cosmeticId)
		return ok and result == true
	end
	-- No resolver configured: assets are not known to be missing, so allow the
	-- equip record; the client presentation layer applies visuals only when a
	-- real template exists.
	return true
end

-- Checks whether the profile may equip the cosmetic. An eligible but not yet
-- recorded cosmetic is accepted (ResolveEquip records it atomically).
function Rules.CanEquip(profile: any, cosmeticId: any, opts: any?): (boolean, string?)
	if ShipCosmeticCatalog == nil then
		return false, "Cosmetic catalog unavailable."
	end
	if type(profile) ~= "table" then
		return false, "Profile unavailable."
	end
	local cosmetic = ShipCosmeticCatalog.Get(cosmeticId)
	if cosmetic == nil then
		return false, "Unknown cosmetic id: " .. tostring(cosmeticId)
	end
	if not Rules.IsUnlockedCosmetic(profile, cosmeticId) and not Rules.MeetsCosmeticRequirement(profile, cosmeticId) then
		return false, "Cosmetic is locked: " .. tostring(cosmeticId)
	end
	local resolver = if type(opts) == "table" then opts.AssetResolver else nil
	local explicitReady = if type(opts) == "table" then opts.AssetReady else nil
	local ready = if explicitReady ~= nil then explicitReady == true else Rules.IsAssetReady(cosmeticId, resolver)
	if not ready then
		return false, "Cosmetic asset is not ready: " .. tostring(cosmeticId)
	end
	return true, nil
end

function Rules.ResolveEquip(profile: any, cosmeticId: any, opts: any?): (boolean, any)
	if type(profile) ~= "table" then
		return false, "Profile unavailable."
	end
	if ShipCosmeticCatalog == nil then
		return false, "Cosmetic catalog unavailable."
	end
	local cosmetic = ShipCosmeticCatalog.Get(cosmeticId)
	if cosmetic == nil then
		return false, "Unknown cosmetic id: " .. tostring(cosmeticId)
	end
	local allowed, reason = Rules.CanEquip(profile, cosmeticId, opts)
	if not allowed then
		return false, reason
	end
	ensureProfileTables(profile)
	local newlyUnlocked = {}
	local newlyProgression = {}
	if profile.UnlockedCosmetics[cosmeticId] ~= true then
		local applied = Rules.ApplyUnlocks(profile)
		newlyUnlocked = applied.NewCosmetics
		newlyProgression = applied.NewProgressionUnlocks
		if profile.UnlockedCosmetics[cosmeticId] ~= true then
			return false, "Cosmetic is locked: " .. tostring(cosmeticId)
		end
	end
	-- Structural normalization drops corrupt/unknown/mismatched slot entries.
	local normalized = ShipCosmeticCatalog.NormalizeEquipped(profile.EquippedCosmetics)
	local previous = normalized[cosmetic.Slot]
	normalized[cosmetic.Slot] = cosmeticId
	profile.EquippedCosmetics = normalized
	return true, {
		CosmeticId = cosmeticId,
		Slot = cosmetic.Slot,
		PreviousId = previous,
		AlreadyEquipped = previous == cosmeticId,
		NewlyUnlocked = newlyUnlocked,
		NewProgressionUnlocks = newlyProgression,
		Equipped = copyMap(normalized),
	}
end

function Rules.ResolveUnequip(profile: any, slot: any): (boolean, any)
	if type(profile) ~= "table" then
		return false, "Profile unavailable."
	end
	if ShipCosmeticCatalog == nil then
		return false, "Cosmetic catalog unavailable."
	end
	if not ShipCosmeticCatalog.IsValidSlot(slot) then
		return false, "Unknown cosmetic slot: " .. tostring(slot)
	end
	ensureProfileTables(profile)
	local normalized = ShipCosmeticCatalog.NormalizeEquipped(profile.EquippedCosmetics)
	local removed = normalized[slot]
	if removed == nil then
		return false, "No cosmetic equipped in slot: " .. tostring(slot)
	end
	normalized[slot] = nil
	profile.EquippedCosmetics = normalized
	return true, {
		Slot = slot,
		RemovedId = removed,
		Equipped = copyMap(normalized),
	}
end

-- Strict allowlist for client payloads: { Action = "Equip", CosmeticId } or
-- { Action = "Unequip", Slot }. Extra/unknown fields are rejected.
function Rules.SanitizePayload(payload: any): any?
	if type(payload) ~= "table" then
		return nil
	end
	local action = payload.Action
	local allowedKeys = { Action = true, CosmeticId = true, Slot = true }
	for key in pairs(payload) do
		if not allowedKeys[key] then
			return nil
		end
	end
	if action == "Equip" then
		if payload.Slot ~= nil then
			return nil
		end
		if ShipCosmeticCatalog == nil then
			return nil
		end
		local cosmetic = ShipCosmeticCatalog.Get(payload.CosmeticId)
		if cosmetic == nil then
			return nil
		end
		return { Action = "Equip", CosmeticId = cosmetic.Id, Slot = cosmetic.Slot }
	elseif action == "Unequip" then
		if payload.CosmeticId ~= nil then
			return nil
		end
		if ShipCosmeticCatalog == nil or not ShipCosmeticCatalog.IsValidSlot(payload.Slot) then
			return nil
		end
		return { Action = "Unequip", Slot = payload.Slot }
	end
	return nil
end

function Rules.NormalizeState(profile: any): any
	ensureProfileTables(profile)
	local unlocked = {}
	if ShipCosmeticCatalog ~= nil then
		for _, cosmeticId in ipairs(ShipCosmeticCatalog.Order) do
			if profile.UnlockedCosmetics[cosmeticId] == true then
				unlocked[cosmeticId] = true
			end
		end
	end
	local equipped = if ShipCosmeticCatalog ~= nil then ShipCosmeticCatalog.NormalizeEquipped(profile.EquippedCosmetics) else {}
	local progression = {}
	if ProgressionUnlockCatalog ~= nil then
		for _, unlockId in ipairs(ProgressionUnlockCatalog.Order) do
			if profile.ProgressionUnlocks[unlockId] == true then
				progression[unlockId] = true
			end
		end
	end
	return { UnlockedCosmetics = unlocked, EquippedCosmetics = equipped, ProgressionUnlocks = progression }
end

return table.freeze(Rules)
