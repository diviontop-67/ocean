--!strict
--[[
GameplayAnalytics - server-side wrapper for published custom/funnel events
with Studio QA counters. Studio never claims platform dashboards were updated.
]]

local AnalyticsService = game:GetService("AnalyticsService")
local RunService = game:GetService("RunService")

local ServiceUtil = script.Parent and require(script.Parent:WaitForChild("ServiceUtil")) or nil

local GameplayAnalytics = {}

local ALLOWED_EVENTS = {
	VoyageStarted = true,
	VoyageReturned = true,
	VoyageLost = true,
	MajorMonsterSpawned = true,
	MajorMonsterResolved = true,
	POIDiscovered = true,
	FirstFishCaught = true,
	FirstFishCooked = true,
	RefitPurchased = true,
	RefitShopOpened = true,
	ShipBoarded = true,
	FirstHelmControl = true,
}

local COUNTER_BY_EVENT = {
	VoyageStarted = "QA_VoyagesStarted",
	VoyageReturned = "QA_VoyagesReturned",
	VoyageLost = "QA_VoyagesLost",
	MajorMonsterSpawned = "QA_MonstersSpawned",
	MajorMonsterResolved = "QA_MonstersResolved",
	POIDiscovered = "QA_POIsDiscovered",
	FirstFishCaught = "QA_FishCaught",
	FirstFishCooked = "QA_FishCooked",
	RefitPurchased = "QA_RefitsPurchased",
	RefitShopOpened = "QA_RefitShopOpened",
	ShipBoarded = "QA_ShipBoarded",
	FirstHelmControl = "QA_FirstHelmControl",
}

local FUNNEL_STEPS = {
	TunnelSpawn = 1,
	BoardedShip = 2,
	ClearedTunnel = 3,
	FirstHelmControl = 4,
	FirstDiscovery = 5,
	FirstMonsterEncounter = 6,
	FirstReturn = 7,
}

local lastFunnelAt = {}

local function increment(name: string): ()
	if ServiceUtil ~= nil and type(ServiceUtil.incrementCounter) == "function" then
		ServiceUtil.incrementCounter(name, 1)
		return
	end
	local Workspace = game:GetService("Workspace")
	local dbg = Workspace:FindFirstChild("PoolDebug")
	if dbg == nil then
		dbg = Instance.new("Folder")
		dbg.Name = "PoolDebug"
		dbg.Parent = Workspace
	end
	dbg:SetAttribute(name, (tonumber(dbg:GetAttribute(name)) or 0) + 1)
end

function GameplayAnalytics.Increment(name: string, delta: number?): boolean
	if type(name) ~= "string" or #name < 1 or #name > 64 then
		return false
	end
	local d = tonumber(delta) or 1
	if d ~= d or d == math.huge or d == -math.huge then
		d = 1
	end
	if ServiceUtil ~= nil and type(ServiceUtil.incrementCounter) == "function" then
		ServiceUtil.incrementCounter(name, d)
		return true
	end
	local Workspace = game:GetService("Workspace")
	local dbg = Workspace:FindFirstChild("PoolDebug")
	if dbg == nil then
		dbg = Instance.new("Folder")
		dbg.Name = "PoolDebug"
		dbg.Parent = Workspace
	end
	dbg:SetAttribute(name, (tonumber(dbg:GetAttribute(name)) or 0) + d)
	return true
end

function GameplayAnalytics.Init()
	local dbgName = "QA_AnalyticsStudioOnly"
	increment("QA_AnalyticsInit")
	if ServiceUtil ~= nil then
		ServiceUtil.setDebugAttribute("GameplayAnalyticsReady", true)
	end
	return true
end

function GameplayAnalytics.Log(player: Player?, eventName: string, value: number?): boolean
	if not ALLOWED_EVENTS[eventName] then
		return false
	end
	local counter = COUNTER_BY_EVENT[eventName]
	if counter ~= nil then
		increment(counter)
	end
	if RunService:IsStudio() then
		return false
	end
	if player == nil or player.Parent == nil then
		return false
	end
	local safeValue = if type(value) == "number" and value == value then math.clamp(value, 0, 1000000) else nil
	local ok, err = pcall(function()
		if safeValue ~= nil then
			(AnalyticsService :: any):LogCustomEvent(player, eventName, safeValue)
		else
			(AnalyticsService :: any):LogCustomEvent(player, eventName)
		end
	end)
	if not ok then
		warn("[GameplayAnalytics] " .. eventName .. " failed: " .. tostring(err))
	end
	return ok
end

function GameplayAnalytics.LogFunnel(player: Player?, stepName: string): boolean
	local step = FUNNEL_STEPS[stepName]
	if step == nil then
		return false
	end
	increment("QA_Funnel_" .. stepName)
	if RunService:IsStudio() then
		return false
	end
	if player == nil or player.Parent == nil then
		return false
	end
	local now = os.time()
	local key = tostring(player.UserId) .. ":" .. stepName
	if lastFunnelAt[key] == now then
		return false
	end
	lastFunnelAt[key] = now
	local ok, err = pcall(function()
		(AnalyticsService :: any):LogOnboardingFunnelStepEvent(player, step, stepName)
	end)
	if not ok then
		warn("[GameplayAnalytics] funnel " .. stepName .. " failed: " .. tostring(err))
	end
	return ok
end

function GameplayAnalytics.RemovePlayer(player: Player)
	for stepName in pairs(FUNNEL_STEPS) do
		lastFunnelAt[tostring(player.UserId) .. ":" .. stepName] = nil
	end
end

return table.freeze(GameplayAnalytics)
