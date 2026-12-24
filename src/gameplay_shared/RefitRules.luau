--!strict
--[[
RefitRules - pure ship refit purchase rules. No Instances / services.
The caller performs this inside the serialized profile mutation so the Marks
deduction and level increase commit atomically.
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
local RefitCatalog = requireSibling("RefitCatalog")

local RefitRules = {}

local function thresholds(): { number }
	if type(ProgressionConfig) == "table" and type(ProgressionConfig.XPThresholds) == "table" then
		return ProgressionConfig.XPThresholds
	end
	return { 0, 100, 250, 450, 700, 1000, 1350, 1750, 2200, 2700 }
end

local function defaultCatalog(): { [string]: any }
	if type(RefitCatalog) == "table" and type(RefitCatalog.Refits) == "table" then
		return RefitCatalog.Refits
	end
	return {}
end

function RefitRules.GetRank(totalXP: number): number
	local xp = math.max(0, math.floor(tonumber(totalXP) or 0))
	local list = thresholds()
	local rank = 1
	for index, threshold in ipairs(list) do
		if xp >= threshold then
			rank = index
		else
			break
		end
	end
	return math.clamp(rank, 1, #list)
end

function RefitRules.CurrentLevel(profile: { [string]: any }, refitId: string): number
	if type(profile) ~= "table" then
		return 0
	end
	local key = "PurchasedRefits"
	if type(profile.PurchasedRefits) == "table" and profile.PurchasedRefits[refitId] ~= nil then
		return math.max(0, math.floor(tonumber(profile.PurchasedRefits[refitId]) or 0))
	end
	if type(profile.Refits) == "table" and profile.Refits[refitId] ~= nil then
		return math.max(0, math.floor(tonumber(profile.Refits[refitId]) or 0))
	end
	return 0
end

function RefitRules.Purchase(profile: { [string]: any }, refitId: string, catalogOverride: { [string]: any }?): (boolean, any)
	if type(profile) ~= "table" then
		return false, "Profile unavailable."
	end
	local catalog = catalogOverride or defaultCatalog()
	local item = catalog[refitId]
	if type(item) ~= "table" then
		return false, "Unknown refit."
	end
	local maxLevel = math.max(0, math.floor(tonumber(item.MaxLevel) or 0))
	local currentLevel = RefitRules.CurrentLevel(profile, refitId)
	if currentLevel >= maxLevel then
		return false, "Already at maximum level."
	end
	local nextLevel = currentLevel + 1
	local cost = math.max(0, math.floor(tonumber(item.Costs and item.Costs[nextLevel]) or 0))
	local requiredRank = math.max(1, math.floor(tonumber(item.RankRequired and item.RankRequired[nextLevel]) or 1))
	local xp = tonumber(profile.CaptainXP or profile.RankXP) or 0
	local rank = math.max(tonumber(profile.CaptainRank) or 1, RefitRules.GetRank(xp))
	local marks = math.max(0, math.floor(tonumber(profile.Marks) or 0))
	if rank < requiredRank then
		return false, "Captain Rank too low."
	end
	if marks < cost then
		return false, "Not enough Marks."
	end
	profile.Marks = marks - cost
	if type(profile.PurchasedRefits) ~= "table" then
		profile.PurchasedRefits = {}
	end
	profile.PurchasedRefits[refitId] = nextLevel
	profile.RankXP = xp
	profile.CaptainXP = xp
	profile.CaptainRank = rank
	profile.LifetimeStats = type(profile.LifetimeStats) == "table" and profile.LifetimeStats or {}
	profile.LifetimeStats.RefitsPurchased = math.max(0, math.floor(tonumber(profile.LifetimeStats.RefitsPurchased) or 0)) + 1
	return true, {
		RefitId = refitId,
		NewLevel = nextLevel,
		Marks = profile.Marks,
		ShipAttribute = item.ShipAttribute,
	}
end

return table.freeze(RefitRules)
