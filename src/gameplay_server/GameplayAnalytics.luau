--!strict
--[[
GameplayAnalytics - server-side wrapper for published custom/funnel events
with Studio QA counters. Studio never claims platform dashboards were updated.
Event names, counters and numeric bounds live in AnalyticsSchema; only a
finite numeric value is ever passed to AnalyticsService (no chat, text or
location payloads). Keeps the existing Log / LogFunnel API.
]]

local AnalyticsService: any = nil
local RunService: any = nil
pcall(function()
	AnalyticsService = game:GetService("AnalyticsService")
end)
pcall(function()
	RunService = game:GetService("RunService")
end)

local ServiceUtil: any = nil
pcall(function()
	if script ~= nil and script.Parent ~= nil then
		local mod = script.Parent:FindFirstChild("ServiceUtil")
		if mod ~= nil then
			ServiceUtil = require(mod)
		end
	end
end)

local AnalyticsSchema: any = nil
pcall(function()
	AnalyticsSchema = require("../gameplay_shared/AnalyticsSchema")
end)
if AnalyticsSchema == nil then
	pcall(function()
		local rs = game:GetService("ReplicatedStorage")
		local folder = rs:FindFirstChild("GameplayShared")
		local mod = folder and folder:FindFirstChild("AnalyticsSchema")
		if mod ~= nil then
			AnalyticsSchema = require(mod)
		end
	end)
end

local GameplayAnalytics = {}
GameplayAnalytics.Schema = AnalyticsSchema

local localCounters: { [string]: number } = {}
local lastFunnelAt: { [string]: number } = {}

local function isStudioLike(): boolean
	if RunService ~= nil then
		local ok, result = pcall(function()
			return RunService:IsStudio()
		end)
		if ok then
			return result == true
		end
	end
	-- Outside Roblox (pure/Lune runs) never claim a live platform write.
	return true
end

local function increment(name: string, delta: number?): ()
	local d = tonumber(delta) or 1
	if d ~= d or d == math.huge or d == -math.huge then
		d = 1
	end
	localCounters[name] = (localCounters[name] or 0) + d
	if ServiceUtil ~= nil and type(ServiceUtil.incrementCounter) == "function" then
		pcall(ServiceUtil.incrementCounter, name, d)
		return
	end
	pcall(function()
		local Workspace = game:GetService("Workspace")
		local dbg = Workspace:FindFirstChild("PoolDebug")
		if dbg == nil then
			dbg = Instance.new("Folder")
			dbg.Name = "PoolDebug"
			dbg.Parent = Workspace
		end
		dbg:SetAttribute(name, (tonumber(dbg:GetAttribute(name)) or 0) + d)
	end)
end

function GameplayAnalytics.Increment(name: string, delta: number?): boolean
	if type(name) ~= "string" or #name < 1 or #name > 64 then
		return false
	end
	increment(name, delta)
	return true
end

--- Local/QA shadow counter (always updated, including Studio and Lune runs).
function GameplayAnalytics.GetCounter(name: string): number
	return tonumber(localCounters[name]) or 0
end

function GameplayAnalytics.IsAllowedEvent(eventName: string): boolean
	return AnalyticsSchema ~= nil and AnalyticsSchema.IsAllowedEvent(eventName) == true
end

function GameplayAnalytics.Init()
	increment("QA_AnalyticsInit")
	if ServiceUtil ~= nil and type(ServiceUtil.setDebugAttribute) == "function" then
		pcall(ServiceUtil.setDebugAttribute, "GameplayAnalyticsReady", true)
	end
	return true
end

function GameplayAnalytics.Log(player: Player?, eventName: string, value: number?): boolean
	if AnalyticsSchema == nil or not AnalyticsSchema.IsAllowedEvent(eventName) then
		return false
	end
	local counter = AnalyticsSchema.CounterFor(eventName)
	if counter ~= nil then
		increment(counter)
	end
	if isStudioLike() then
		return false
	end
	if player == nil or player.Parent == nil or AnalyticsService == nil then
		return false
	end
	local safeValue = AnalyticsSchema.SanitizeValue(eventName, value)
	local ok, err = pcall(function()
		if safeValue ~= nil then
			AnalyticsService:LogCustomEvent(player, eventName, safeValue)
		else
			AnalyticsService:LogCustomEvent(player, eventName)
		end
	end)
	if not ok then
		warn("[GameplayAnalytics] " .. eventName .. " failed: " .. tostring(err))
	end
	return ok
end

function GameplayAnalytics.LogFunnel(player: Player?, stepName: string): boolean
	if AnalyticsSchema == nil then
		return false
	end
	local step = AnalyticsSchema.FunnelStep(stepName)
	if step == nil then
		return false
	end
	increment("QA_Funnel_" .. stepName)
	if isStudioLike() then
		return false
	end
	if player == nil or player.Parent == nil or AnalyticsService == nil then
		return false
	end
	local now = os.time()
	local key = tostring(player.UserId) .. ":" .. stepName
	if lastFunnelAt[key] == now then
		return false
	end
	lastFunnelAt[key] = now
	local ok, err = pcall(function()
		AnalyticsService:LogOnboardingFunnelStepEvent(player, step, stepName)
	end)
	if not ok then
		warn("[GameplayAnalytics] funnel " .. stepName .. " failed: " .. tostring(err))
	end
	return ok
end

function GameplayAnalytics.RemovePlayer(player: Player)
	if player == nil or AnalyticsSchema == nil then
		return
	end
	for _, stepName in ipairs(AnalyticsSchema.FunnelStepNames()) do
		lastFunnelAt[tostring(player.UserId) .. ":" .. stepName] = nil
	end
end

return table.freeze(GameplayAnalytics)
