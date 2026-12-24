--!strict
--[[
SettlementRules - pure idempotent return / ship-loss reward settlement.
ProcessedSettlements is the durable idempotency marker and must be written in
the same profile mutation as Marks/XP.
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

local ProfileSchema = requireSibling("ProfileSchema")

local SettlementRules = {}

local function finiteInt(value: any, fallback: number): number
	local n = tonumber(value)
	if n == nil or n ~= n or n == math.huge or n == -math.huge then
		return fallback
	end
	return math.max(0, math.floor(n))
end

function SettlementRules.HasSettled(profile: { [string]: any }, settlementId: string): boolean
	if type(profile) ~= "table" or type(profile.ProcessedSettlements) ~= "table" then
		return false
	end
	return profile.ProcessedSettlements[settlementId] == true
end

function SettlementRules.Apply(
	profile: { [string]: any },
	settlementId: string,
	rewards: { [string]: number },
	outcome: string?
): (boolean, any)
	if type(profile) ~= "table" then
		return false, "Profile unavailable."
	end
	if type(settlementId) ~= "string" or #settlementId < 1 or #settlementId > 64 then
		return false, "Invalid settlement id."
	end
	if type(profile.ProcessedSettlements) ~= "table" then
		profile.ProcessedSettlements = {}
	end
	if profile.ProcessedSettlements[settlementId] == true then
		return false, "Already settled."
	end

	profile.Marks = finiteInt(profile.Marks, 0) + finiteInt(rewards and rewards.Marks, 0)
	local currentXP = math.max(finiteInt(profile.CaptainXP, 0), finiteInt(profile.RankXP, 0))
	profile.CaptainXP = currentXP + finiteInt(rewards and rewards.CaptainXP or rewards and rewards.RankXP, 0)
	profile.RankXP = profile.CaptainXP
	if type(ProfileSchema) == "table" and type(ProfileSchema.GetRank) == "function" then
		profile.CaptainRank = ProfileSchema.GetRank(profile.CaptainXP)
	else
		local thresholds = { 0, 100, 250, 450, 700, 1000, 1350, 1750, 2200, 2700 }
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

	profile.LifetimeStats = type(profile.LifetimeStats) == "table" and profile.LifetimeStats or {}
	local stats = profile.LifetimeStats
	if outcome == "Lost" or outcome == "RescuedAfterShipLoss" then
		stats.VoyagesLost = finiteInt(stats.VoyagesLost, 0) + 1
		stats.VoyagesCompleted = finiteInt(stats.VoyagesCompleted, 0) + 1
	else
		stats.VoyagesReturned = finiteInt(stats.VoyagesReturned, 0) + 1
		stats.VoyagesCompleted = finiteInt(stats.VoyagesCompleted, 0) + 1
	end
	profile.LifetimeVoyages = finiteInt(profile.LifetimeVoyages, 0) + 1

	profile.ProcessedSettlements[settlementId] = true
	if type(profile.ProcessedSettlementOrder) ~= "table" then
		profile.ProcessedSettlementOrder = {}
	end
	table.insert(profile.ProcessedSettlementOrder, settlementId)
	local maxKeep = 50
	while #profile.ProcessedSettlementOrder > maxKeep do
		local oldest = table.remove(profile.ProcessedSettlementOrder, 1)
		if type(oldest) == "string" then
			profile.ProcessedSettlements[oldest] = nil
		end
	end

	return true, {
		Marks = profile.Marks,
		CaptainXP = profile.CaptainXP,
		CaptainRank = profile.CaptainRank,
		Outcome = outcome or "Returned",
	}
end

return table.freeze(SettlementRules)
