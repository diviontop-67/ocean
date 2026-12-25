--!strict
--[[
MonsterEncounterService - guaranteed first major monster + 15% optional second
(max two, one active at a time), with proxy Kraken (grappler) and Abyssal
Serpent (pursuer) rigs. Server owns schedule, health, attacks, Leaks, harpoon
damage, outcomes and rewards. Client visuals/audio are notices only.
]]

local Workspace: any = nil
local Players: any = nil
local RunService: any = nil
local InstanceClass: any = nil
local RandomClass: any = nil
local TaskClass: any = nil
pcall(function()
	Workspace = game:GetService("Workspace")
end)
pcall(function()
	Players = game:GetService("Players")
end)
pcall(function()
	RunService = game:GetService("RunService")
end)
pcall(function()
	InstanceClass = Instance
end)
pcall(function()
	RandomClass = Random
end)
pcall(function()
	TaskClass = task
end)

local MonsterEncounterService = {}
MonsterEncounterService.__index = MonsterEncounterService

-- Harpoon projectile defaults (server authoritative; tests may override on instance).
MonsterEncounterService.DefaultHarpoonRange = 110
MonsterEncounterService.DefaultHarpoonMaxAngle = math.rad(35)
MonsterEncounterService.HarpoonStations = table.freeze({
	HarpoonPort = true,
	HarpoonStarboard = true,
	Helm = true,
})

local STATION_OFFSETS = {
	HarpoonPort = Vector3.new(-11, 6, -4),
	HarpoonStarboard = Vector3.new(11, 6, -4),
	Helm = Vector3.new(0, 6.5, 16),
}

local function sharedNow(): number
	if Workspace ~= nil then
		local ok, value = pcall(function()
			return Workspace:GetServerTimeNow()
		end)
		if ok and type(value) == "number" then
			return value
		end
	end
	return os.clock()
end

local function schedule(delaySeconds: number, fn: () -> ())
	if TaskClass ~= nil and type(TaskClass.delay) == "function" then
		pcall(function()
			TaskClass.delay(delaySeconds, fn)
		end)
	end
end

local function newRng(seed: number)
	local safeSeed = math.floor(tonumber(seed) or 1)
	if RandomClass ~= nil and type(RandomClass.new) == "function" then
		local ok, rng = pcall(RandomClass.new, safeSeed)
		if ok and rng ~= nil then
			return rng
		end
	end
	-- Pure deterministic fallback (Lune tests where Roblox `Random` is absent).
	local state = (math.floor(math.abs(safeSeed)) % 2147483646) + 1
	for _ = 1, 4 do
		state = (state * 48271) % 2147483647
	end
	local rng = {}
	function rng:NextNumber(a: number?, b: number?): number
		state = (state * 16807) % 2147483647
		local unit = (state - 1) / 2147483646
		if a == nil and b == nil then
			return unit
		end
		local lo = a or 0
		local hi = b or 0
		return lo + (hi - lo) * unit
	end
	function rng:NextInteger(lo: number, hi: number): number
		local a = math.floor(lo or 1)
		local b = math.floor(hi or a)
		if b < a then
			a, b = b, a
		end
		return a + math.floor(self:NextNumber(0, 1) * (b - a + 1.0000001))
	end
	return rng
end

local function isFiniteNumber(value: any): boolean
	return type(value) == "number" and value == value and value ~= math.huge and value ~= -math.huge
end

local MonsterEncounterRules: any = nil
pcall(function()
	MonsterEncounterRules = require("../gameplay_shared/MonsterEncounterRules")
end)
if MonsterEncounterRules == nil then
	pcall(function()
		local rs = game:GetService("ReplicatedStorage")
		local folder = rs:FindFirstChild("GameplayShared")
		local mod = folder and folder:FindFirstChild("MonsterEncounterRules")
		if mod ~= nil then
			MonsterEncounterRules = require(mod)
		end
	end)
end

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

MonsterEncounterService.Rules = MonsterEncounterRules
MonsterEncounterService.AnalyticsSchema = AnalyticsSchema

-- Phases that clients may schedule presentation around (monster reveal,
-- attack telegraph, vulnerable window, retreat/outcome). Foreshadowing is a
-- clue notice and Dormant/Cooldown carry no timed presentation.
local MAJOR_SCHEDULED_PHASES = {
	Approaching = true,
	Attacking = true,
	VulnerableWindow = true,
	Resolved = true,
}

-- Server-only scheduled-event hook owned by WorldNetworkAuthority. Safe when
-- the authority bindable is absent (Lune tests, isolated boot).
local function publishScheduledEvent(descriptor: any): ()
	local okLookup, bindable = pcall(function()
		local serverStorage = game:GetService("ServerStorage")
		if serverStorage == nil then
			return nil
		end
		local found = serverStorage:FindFirstChild("WorldNetworkAuthorityPublishEvent")
		if found ~= nil and found:IsA("BindableEvent") then
			return found
		end
		return nil
	end)
	if not okLookup or bindable == nil then
		return
	end
	pcall(function()
		bindable:Fire(descriptor)
	end)
end

function MonsterEncounterService.new(ctx: any)
	local self = setmetatable({}, MonsterEncounterService)
	self.Ctx = ctx
	self.Catalog = ctx.MonsterCatalog
	self.VoyageRules = ctx.VoyageRules
	self.Phase = "Dormant"
	self.Active = false
	self.SessionId = nil
	self.Plan = nil
	self.MonsterId = nil
	self.Spec = nil
	self.Health = 0
	self.MaxHealth = 0
	self.SpawnedCount = 0
	self.ClueSent = false
	self.ClueAnalyticsLogged = false
	self.SecondReadyAt = nil
	self.PhaseEndsAt = 0
	self.PhaseStartedAt = 0
	self.PhaseDuration = 0
	self.NextAttackAt = 0
	self.VulnerableUntil = 0
	self.AttackCount = 0
	self.AttackIndex = 0
	self.MaxAttackCycles = 3
	self.EncounterStartedAt = 0
	self.EncounterOrigin = Vector3.zero
	self.EncounterId = nil
	self.Seed = 1
	self.EncounterSeed = 1
	self.LastOutcome = nil
	self.ProxyModel = nil
	self.ProxyParts = {}
	self.ProxyKind = nil
	self.LastHarpoonAt = {}
	self.Rng = newRng(1)
	self.Connection = nil
	self.LastNoticeKey = ""
	self.PendingSide = nil
	self.SoloEncounter = false
	self.Now = nil
	self.DebugHitboxes = nil
	self.HarpoonMaxRange = MonsterEncounterService.DefaultHarpoonRange
	self.HarpoonMaxAngle = MonsterEncounterService.DefaultHarpoonMaxAngle
	self.BodyDamageScale = 0
	self.Telemetry = {
		Shots = 0,
		Hits = 0,
		Misses = 0,
		Invalid = 0,
		Glances = 0,
		TrapHits = 0,
		HitDistanceTotal = 0,
		LastHitRange = 0,
		LastShotAt = 0,
		LastInvalidReason = nil,
	}
	self.RewardedEncounters = {}
	self.Tethers = {}
	self.BeamCounter = 0
	-- Broken Fleet environmental trap (optional; absent-safe when rules/ctx missing).
	self.TrapRules = ctx.BrokenFleetTrapRules
	self.TrapState = nil
	if self.TrapRules ~= nil and type(self.TrapRules.createState) == "function" then
		local ok, state = pcall(self.TrapRules.createState, nil, 0)
		if ok and type(state) == "table" then
			self.TrapState = state
		end
	end
	self.TrapRoute = nil
	self.TrapRouteStartedAt = nil
	self.TrapHoldStartedAt = nil
	self.TrapPartBlend = nil
	self.TrapWasHolding = false
	self.TrapMonsterResolved = false
	self.TrapLastFailure = nil
	self.TrapLastPublishedSig = nil
	self.TrapRewarded = {}
	self.TrapLastActionAt = {}
	self.TrapActionCooldown = 0.15
	self.TrapRateLimiter = nil
	if type(ctx.RateLimiterNew) == "function" then
		local okLim, limiter = pcall(ctx.RateLimiterNew, 1, 10)
		if okLim and limiter ~= nil then
			self.TrapRateLimiter = limiter
		end
	end
	self.TrapRequestConnection = nil
	self.TrapVisualCache = nil
	self.TrapLurePart = nil
	self.TrapLureLight = nil
	self.TrapWinchSpin = 0
	self.TrapLastVisualAt = nil
	self.TrapApproachSeconds = 5.0
	return self
end

local function firstCrewPlayer(ctx: any, sessionId: string?): Player?
	local crew = sessionId ~= nil and ctx.ServiceUtil ~= nil and ctx.ServiceUtil.getCrewPlayersInSession(sessionId) or nil
	if type(crew) == "table" and crew[1] ~= nil then
		return crew[1]
	end
	return nil
end

local function crewCount(ctx: any): number
	if ctx.ServiceUtil ~= nil and type(ctx.ServiceUtil.countCrewPlayers) == "function" then
		return ctx.ServiceUtil.countCrewPlayers()
	end
	return 1
end

local function shipRoot(ctx: any): BasePart?
	return ctx.ServiceUtil ~= nil and ctx.ServiceUtil.getShipRoot() or nil
end

local function sessionCrew(ctx: any, sessionId: string?): { Player }
	if ctx.ServiceUtil ~= nil then
		return ctx.ServiceUtil.getCrewPlayersInSession(sessionId)
	end
	return {}
end

function MonsterEncounterService:_now(): number
	if self.Now ~= nil then
		local ok, value = pcall(self.Now)
		if ok and type(value) == "number" then
			return value
		end
	end
	return sharedNow()
end

function MonsterEncounterService:_isPlayerValid(player: any): boolean
	if type(self.Ctx.IsValidPlayer) == "function" then
		local ok, valid = pcall(self.Ctx.IsValidPlayer, player)
		return ok and valid == true
	end
	return player ~= nil and (Players == nil or player.Parent == Players)
end

function MonsterEncounterService:_setAttr(name: string, value: any)
	local root = shipRoot(self.Ctx)
	if root ~= nil then
		pcall(function()
			root:SetAttribute(name, value)
		end)
	end
	if self.ProxyModel ~= nil then
		pcall(function()
			self.ProxyModel:SetAttribute(name, value)
		end)
	end
	if self.Ctx.ServiceUtil ~= nil and type(self.Ctx.ServiceUtil.setDebugAttribute) == "function" then
		pcall(function()
			self.Ctx.ServiceUtil.setDebugAttribute(name, value)
		end)
	end
end

function MonsterEncounterService:_statePayload(): any
	local payload: any = {
		EncounterId = self.EncounterId,
		MonsterId = self.MonsterId,
		Phase = self.Phase,
		StartTime = self.PhaseStartedAt,
		EncounterStartTime = self.EncounterStartedAt,
		PhaseDuration = self.PhaseDuration,
		Origin = self.EncounterOrigin,
		Seed = self.EncounterSeed,
		AttackSide = self.PendingSide,
		AttackIndex = self.AttackIndex,
		Health = self.Health,
		MaxHealth = self.MaxHealth,
		Vulnerable = self.Phase == "VulnerableWindow",
		Active = self.Active,
	}
	if MonsterEncounterRules ~= nil and self.MonsterId ~= nil and self.Spec ~= nil then
		payload.Objective = MonsterEncounterRules.EncounterObjective(self.MonsterId, self.Spec)
		payload.CounterplayHint = self.Spec.CounterplayHint
		payload.RetreatBehavior = self.Spec.RetreatBehavior
		payload.CounterplaySeconds = MonsterEncounterRules.CounterplaySeconds(self.Spec, self.SoloEncounter)
		if self.Phase == "Attacking" then
			payload.WindupSeconds = math.max(0, self.PhaseDuration)
			payload.WindupRemaining = math.max(0, self.PhaseEndsAt - self:_now())
		end
	end
	if type(self._trapSummary) == "function" then
		local ok, summary = pcall(self._trapSummary, self)
		if ok and summary ~= nil then
			payload.Trap = summary
		end
	end
	return payload
end

function MonsterEncounterService:_augmentNotice(payload: any): any
	local state = self:_statePayload()
	for key, value in pairs(state) do
		if payload[key] == nil then
			payload[key] = value
		end
	end
	return payload
end

function MonsterEncounterService:_publishState(fireRemote: boolean?)
	local payload = self:_statePayload()
	self:_setAttr("TT_MonsterActive", payload.Active)
	self:_setAttr("TT_MonsterId", payload.MonsterId)
	self:_setAttr("TT_MonsterPhase", payload.Phase)
	self:_setAttr("TT_MonsterEncounterId", payload.EncounterId)
	self:_setAttr("TT_MonsterStartTime", payload.StartTime)
	self:_setAttr("TT_MonsterEncounterStartTime", payload.EncounterStartTime)
	self:_setAttr("TT_MonsterPhaseDuration", payload.PhaseDuration)
	self:_setAttr("TT_MonsterOrigin", payload.Origin)
	self:_setAttr("TT_MonsterSeed", payload.Seed)
	self:_setAttr("TT_MonsterAttackSide", payload.AttackSide)
	self:_setAttr("TT_MonsterAttackIndex", payload.AttackIndex)
	self:_setAttr("TT_MonsterHealth", payload.Health)
	self:_setAttr("TT_MonsterMaxHealth", payload.MaxHealth)
	self:_setAttr("TT_MonsterVulnerable", payload.Vulnerable)
	if fireRemote then
		local notice: any = { Kind = "State" }
		for key, value in pairs(payload) do
			notice[key] = value
		end
		self:_notice(notice)
	end
end

function MonsterEncounterService:_publishScheduledPhase(phase: string, startTime: number, duration: number)
	if not MAJOR_SCHEDULED_PHASES[phase] then
		return
	end
	if self.EncounterId == nil or self.SessionId == nil then
		return
	end
	local start = tonumber(startTime) or 0
	local base = tostring(self.EncounterId)
	local suffix = string.format(
		":%s:%d:%d",
		phase,
		math.floor(tonumber(self.AttackIndex) or 0),
		math.floor(start * 1000)
	)
	if #suffix >= 64 then
		-- Extreme fallback; still a bounded valid EventId.
		suffix = string.sub(suffix, 1, 64)
		base = ""
	end
	if #base + #suffix > 64 then
		base = string.sub(base, 1, math.max(0, 64 - #suffix))
	end
	local eventId = base .. suffix
	if eventId == "" then
		return
	end
	publishScheduledEvent({
		EventId = eventId,
		SessionId = self.SessionId,
		Type = "MonsterEncounter:" .. phase,
		Seed = tonumber(self.EncounterSeed) or tonumber(self.Seed) or 1,
		StartTime = start,
		Position = self.EncounterOrigin,
		Duration = math.max(0, tonumber(duration) or 0),
	})
end

function MonsterEncounterService:_enterPhase(phase: string, startTime: number, duration: number, fireRemote: boolean?)
	self.Phase = phase
	self.PhaseStartedAt = startTime
	self.PhaseDuration = math.max(0, duration)
	self.PhaseEndsAt = startTime + self.PhaseDuration
	self:_publishState(fireRemote == true)
	self:_publishScheduledPhase(phase, startTime, duration)
end

function MonsterEncounterService:_recordTelemetry(kind: string, player: any, range: number?, reason: string?)
	local tel = self.Telemetry
	if type(tel) ~= "table" then
		return
	end
	local svc = self.Ctx.ServiceUtil
	if kind == "shot" then
		tel.Shots += 1
		tel.LastShotAt = self:_now()
		if svc ~= nil and type(svc.incrementCounter) == "function" then
			pcall(function()
				svc.incrementCounter("QA_HarpoonShots", 1)
			end)
			pcall(function()
				svc.setDebugAttribute("HarpoonLastShotTime", tel.LastShotAt)
			end)
			if range ~= nil then
				pcall(function()
					svc.setDebugAttribute("HarpoonLastShotRange", range)
				end)
			end
		end
	elseif kind == "hit" then
		tel.Hits += 1
		local hitRange = tonumber(range) or 0
		tel.LastHitRange = hitRange
		tel.HitDistanceTotal += hitRange
		if svc ~= nil and type(svc.incrementCounter) == "function" then
			pcall(function()
				svc.incrementCounter("QA_HarpoonHits", 1)
			end)
			pcall(function()
				svc.setDebugAttribute("HarpoonLastHitRange", hitRange)
				svc.setDebugAttribute("HarpoonLastShotTime", self:_now())
			end)
		end
	elseif kind == "miss" then
		tel.Misses += 1
		if svc ~= nil and type(svc.incrementCounter) == "function" then
			pcall(function()
				svc.incrementCounter("QA_HarpoonMisses", 1)
			end)
		end
	elseif kind == "glance" then
		tel.Glances += 1
		if svc ~= nil and type(svc.incrementCounter) == "function" then
			pcall(function()
				svc.incrementCounter("QA_HarpoonGlances", 1)
			end)
		end
	elseif kind == "invalid" then
		tel.Invalid += 1
		tel.LastInvalidReason = reason
		if svc ~= nil and type(svc.incrementCounter) == "function" then
			pcall(function()
				svc.incrementCounter("QA_HarpoonInvalid", 1)
			end)
			pcall(function()
				svc.setDebugAttribute("HarpoonLastInvalidReason", reason or "invalid")
			end)
		end
	elseif kind == "trap" then
		tel.TrapHits += 1
		if svc ~= nil and type(svc.incrementCounter) == "function" then
			pcall(function()
				svc.incrementCounter("QA_HarpoonTrapHits", 1)
			end)
		end
	end
end

function MonsterEncounterService:GetTelemetry(): any
	local tel = self.Telemetry
	local out = {}
	for key, value in pairs(tel) do
		out[key] = value
	end
	return out
end

function MonsterEncounterService:_notice(payload: any, player: Player?)
	if self.Ctx.Remotes == nil or self.Ctx.Remotes.MonsterNotice == nil then
		return
	end
	if player ~= nil then
		pcall(function()
			self.Ctx.Remotes.MonsterNotice:FireClient(player, payload)
		end)
		return
	end
	for _, p in ipairs(sessionCrew(self.Ctx, self.SessionId)) do
		pcall(function()
			self.Ctx.Remotes.MonsterNotice:FireClient(p, payload)
		end)
	end
end

function MonsterEncounterService:_audio(eventName: string)
	if self.Ctx.AudioEvent ~= nil then
		pcall(self.Ctx.AudioEvent, eventName)
	end
end

function MonsterEncounterService:IsEncounterActive(): boolean
	return self.Active == true
end

function MonsterEncounterService:GetLastOutcome(): string?
	return self.LastOutcome
end

function MonsterEncounterService:_cleanupTethers()
	for _, tether in ipairs(self.Tethers or {}) do
		if tether ~= nil then
			for _, part in ipairs(tether.Parts or {}) do
				pcall(function()
					part:Destroy()
				end)
			end
		end
	end
	table.clear(self.Tethers)
end

function MonsterEncounterService:_spawnHarpoonTether(origin: Vector3, hitPoint: Vector3, hitKind: string, shotId: string, now: number, duration: number?)
	if InstanceClass == nil or Workspace == nil then
		return
	end
	local parent = self.Ctx.MonsterProxyFolder
	if parent == nil then
		parent = Workspace:FindFirstChild("MonsterEncounter") or Workspace
	end
	local lifetime = math.max(0.08, tonumber(duration) or 0.28)
	local ok = pcall(function()
		local partA = InstanceClass.new("Part")
		partA.Name = "TT_HarpoonTetherFrom"
		partA.Anchored = true
		partA.CanCollide = false
		partA.CanQuery = false
		partA.CanTouch = false
		partA.CastShadow = false
		partA.Transparency = 1
		partA.Size = Vector3.new(0.2, 0.2, 0.2)
		partA.CFrame = CFrame.new(origin)
		partA.Parent = parent
		local partB = InstanceClass.new("Part")
		partB.Name = "TT_HarpoonTetherTo"
		partB.Anchored = true
		partB.CanCollide = false
		partB.CanQuery = false
		partB.CanTouch = false
		partB.CastShadow = false
		partB.Transparency = 1
		partB.Size = Vector3.new(0.2, 0.2, 0.2)
		partB.CFrame = CFrame.new(hitPoint)
		partB.Parent = parent
		local attA = InstanceClass.new("Attachment")
		attA.Parent = partA
		local attB = InstanceClass.new("Attachment")
		attB.Parent = partB
		local beam = InstanceClass.new("Beam")
		beam.Name = "TT_HarpoonTetherBeam"
		beam.Attachment0 = attA
		beam.Attachment1 = attB
		beam.Color = Color3.fromRGB(238, 208, 142)
		beam.Width0 = 0.24
		beam.Width1 = 0.16
		beam.LightEmission = 0.8
		beam.FaceCamera = true
		beam.Segments = 2
		beam.Parent = partA
		-- Short-lived replicated shot state readable by clients/visual controller.
		partA:SetAttribute("TT_HarpoonShotId", shotId)
		partA:SetAttribute("TT_HarpoonFrom", origin)
		partA:SetAttribute("TT_HarpoonTo", hitPoint)
		partA:SetAttribute("TT_HarpoonKind", hitKind)
		partA:SetAttribute("TT_HarpoonUntil", now + lifetime)
		table.insert(self.Tethers, { Parts = { partA, partB }, ShotId = shotId, Until = now + lifetime })
		schedule(lifetime, function()
			pcall(function()
				partA:Destroy()
			end)
			pcall(function()
				partB:Destroy()
			end)
		end)
	end)
	if not ok then
		return
	end
	-- Prune finished tether records.
	local kept = {}
	for _, tether in ipairs(self.Tethers) do
		if tether.Until ~= nil and tether.Until >= now then
			table.insert(kept, tether)
		end
	end
	self.Tethers = kept
end

function MonsterEncounterService:_cleanupProxy()
	if self.ProxyModel ~= nil then
		pcall(function()
			self.ProxyModel:Destroy()
		end)
	end
	if self.Ctx.MonsterProxyFolder ~= nil then
		for _, child in ipairs(self.Ctx.MonsterProxyFolder:GetChildren()) do
			pcall(function()
				child:Destroy()
			end)
		end
	end
	self:_cleanupTethers()
	self.ProxyModel = nil
	self.ProxyParts = {}
	self.ProxyKind = nil
end

function MonsterEncounterService:_addProxyPart(parent: Instance, name: string, size: Vector3, color: Color3, material: Enum.Material, shape: Enum.PartType?): Part
	local part = Instance.new("Part")
	part.Name = name
	part.Anchored = true
	part.CanCollide = false
	part.CanTouch = false
	part.CanQuery = false
	part.CastShadow = false
	part.Size = size
	part.Color = color
	part.Material = material
	if shape ~= nil then
		part.Shape = shape
	end
	part.Parent = parent
	return part
end

function MonsterEncounterService:_buildProxy(monsterId: string)
	self:_cleanupProxy()
	local root = shipRoot(self.Ctx)
	local parent = self.Ctx.MonsterProxyFolder
	if parent == nil then
		parent = Workspace:FindFirstChild("MonsterEncounter") or Workspace
	end
	local model = Instance.new("Model")
	model.Name = "TT_MonsterProxy"
	model.Parent = parent
	self.ProxyModel = model
	local origin = if root ~= nil then root.Position else Vector3.zero
	self.EncounterOrigin = origin
	if monsterId == "Kraken" then
		self.ProxyKind = "Kraken"
		local body = self:_addProxyPart(model, "KrakenBody", Vector3.new(14, 10, 16), Color3.fromRGB(37, 54, 58), Enum.Material.Slate, Enum.PartType.Ball)
		body.CFrame = CFrame.new(origin + Vector3.new(32, -1, 18))
		table.insert(self.ProxyParts, { Part = body, Kind = "body", Index = 0 })
		for i = 1, 6 do
			local angle = (i / 6) * math.pi * 2
			local offset = Vector3.new(math.cos(angle) * 28, -2, math.sin(angle) * 28)
			local tentacle = self:_addProxyPart(model, "KrakenTentacle" .. tostring(i), Vector3.new(2.4, 17, 2.4), Color3.fromRGB(47, 73, 72), Enum.Material.Slate)
			tentacle.CFrame = CFrame.new(origin + offset + Vector3.new(0, 5, 0))
			table.insert(self.ProxyParts, { Part = tentacle, Kind = "tentacle", Index = i, Angle = angle })
		end
	else
		self.ProxyKind = "Serpent"
		for i = 1, 9 do
			local segment = self:_addProxyPart(model, "SerpentSegment" .. tostring(i), Vector3.new(5.5 - i * 0.22, 4.2, 5.5 - i * 0.22), Color3.fromRGB(32, 58, 64), Enum.Material.Slate, Enum.PartType.Ball)
			table.insert(self.ProxyParts, { Part = segment, Kind = "segment", Index = i })
		end
		local head = self:_addProxyPart(model, "SerpentHead", Vector3.new(7, 4.8, 8.5), Color3.fromRGB(42, 74, 78), Enum.Material.Slate, Enum.PartType.Ball)
		table.insert(self.ProxyParts, { Part = head, Kind = "head", Index = 0 })
	end
end

function MonsterEncounterService:_updateProxyVisual(now: number)
	local root = shipRoot(self.Ctx)
	if root == nil or #self.ProxyParts == 0 then
		return
	end
	local shipPos = root.Position
	local t = now - self.EncounterStartedAt
	local holding = self:_isTrapHolding()
	if holding then
		local route = self:_getTrapRoute()
		if route ~= nil then
			self:_updateProxyTrapVisual(now, t, route)
			self.TrapWasHolding = true
			self.TrapPartBlend = nil
			return
		end
	end
	-- When the trap releases/fails while the encounter continues, ease the
	-- proxy from its trapped pose back into normal ship-relative motion.
	if self.TrapWasHolding and not holding then
		local from: any = {}
		for _, item in ipairs(self.ProxyParts) do
			if item.Part ~= nil and item.Part.Parent ~= nil then
				from[item.Part] = item.Part.CFrame.Position
			end
		end
		self.TrapPartBlend = { From = from, Start = now, Duration = 1.1 }
	end
	self.TrapWasHolding = false
	local blend = self.TrapPartBlend
	local blendAlpha: number? = nil
	if blend ~= nil then
		local a = math.clamp((now - (tonumber(blend.Start) or now)) / math.max(0.1, tonumber(blend.Duration) or 1.1), 0, 1)
		if a >= 1 then
			self.TrapPartBlend = nil
			blend = nil
		else
			blendAlpha = MonsterEncounterService.EaseSmooth(a)
		end
	end
	local function apply(part: any, cf: CFrame)
		if blend ~= nil and blendAlpha ~= nil and blend.From ~= nil then
			local fromPos = blend.From[part]
			if typeof(fromPos) == "Vector3" then
				local targetPos = cf.Position
				local rot = cf - targetPos
				part.CFrame = CFrame.new(fromPos:Lerp(targetPos, blendAlpha)) * rot
				return
			end
		end
		part.CFrame = cf
	end
	if self.ProxyKind == "Kraken" then
		for _, item in ipairs(self.ProxyParts) do
			local part = item.Part
			if part ~= nil and part.Parent ~= nil then
				if item.Kind == "body" then
					apply(part, CFrame.new(shipPos + Vector3.new(32 + math.sin(t * 0.4) * 3, -2 + math.sin(t * 0.8) * 1.4, 18 + math.cos(t * 0.35) * 3)))
				else
					local angle = item.Angle + math.sin(t * 0.25 + item.Index) * 0.35
					local radius = 26 + math.sin(t * 0.7 + item.Index) * 2.5
					local height = 7 + math.abs(math.sin(t * 0.9 + item.Index * 1.3)) * (if self.Phase == "Attacking" then 11 else 6)
					local pos = shipPos + Vector3.new(math.cos(angle) * radius, -2 + height * 0.5, math.sin(angle) * radius)
					apply(part, CFrame.lookAt(pos, pos + Vector3.new(-math.sin(angle), 0.6, math.cos(angle))))
				end
			end
		end
	else
		for _, item in ipairs(self.ProxyParts) do
			local part = item.Part
			if part ~= nil and part.Parent ~= nil then
				local idx = item.Index
				if item.Kind == "head" then
					local angle = t * 0.55
					local radius = 30 + math.sin(t * 0.8) * 5
					local pos = shipPos + Vector3.new(math.cos(angle) * radius, 1.2 + math.sin(t * 1.2) * 0.8, math.sin(angle) * radius)
					apply(part, CFrame.new(pos))
				else
					local angle = t * 0.55 - idx * 0.17
					local radius = 32 + math.sin(t * 0.6 - idx * 0.4) * 4
					local y = -3 + math.sin(t * 1.1 - idx * 0.45) * 2.2 + (if idx <= 3 then 2.6 else 0)
					apply(part, CFrame.new(shipPos + Vector3.new(math.cos(angle) * radius, y, math.sin(angle) * radius)))
				end
			end
		end
	end
end

-- Pure analytic segment/sphere intersection (used by server hit validation and tests).
-- Returns the nearest non-negative distance along the normalized ray within maxDistance,
-- or nil when the segment misses the sphere.
function MonsterEncounterService.SegmentSphere(origin: Vector3, direction: Vector3, maxDistance: number, center: Vector3, radius: number, minDistance: number?): number?
	if not isFiniteNumber(maxDistance) or maxDistance <= 0 or not isFiniteNumber(radius) or radius <= 0 then
		return nil
	end
	local mag = direction.Magnitude
	if mag <= 1e-6 or mag ~= mag then
		return nil
	end
	local dir = direction / mag
	local m = origin - center
	local c = m:Dot(m) - radius * radius
	local minDist = tonumber(minDistance) or 0
	if c <= 0 then
		-- Origin already inside the sphere.
		if minDist <= 0 then
			return 0
		end
		local b0 = m:Dot(dir)
		local disc0 = b0 * b0 - c
		local tExit = -b0 + math.sqrt(math.max(0, disc0))
		if tExit >= minDist and tExit <= maxDistance then
			return tExit
		end
		return nil
	end
	local b = m:Dot(dir)
	if b >= 0 then
		-- Sphere is behind the ray origin.
		return nil
	end
	local disc = b * b - c
	if disc < 0 then
		return nil
	end
	local sq = math.sqrt(disc)
	local t = -b - sq
	if t < 0 then
		t = -b + sq
	end
	if t < minDist or t > maxDistance then
		return nil
	end
	return t
end

-- Accepts only a bounded direction payload (Vector3 or {X,Y,Z} numbers).
-- Any extra keys (e.g. client-claimed Hit/Damage/Health) are ignored, never trusted.
function MonsterEncounterService.ExtractAimDirection(aim: any): Vector3?
	if aim == nil then
		return nil
	end
	local x: any, y: any, z: any
	if typeof(aim) == "Vector3" then
		x, y, z = aim.X, aim.Y, aim.Z
	elseif type(aim) == "table" then
		x, y, z = aim.X, aim.Y, aim.Z
	else
		return nil
	end
	if not isFiniteNumber(x) or not isFiniteNumber(y) or not isFiniteNumber(z) then
		return nil
	end
	if math.abs(x) > 1e4 or math.abs(y) > 1e4 or math.abs(z) > 1e4 then
		return nil
	end
	local v = Vector3.new(x, y, z)
	local mag = v.Magnitude
	if mag < 1e-4 then
		return nil
	end
	return v / mag
end

-- Pure Broken Fleet trap route helpers ---------------------------------------
-- Progress is 0..1: 0 at ApproachWaypointA, 0.5 at ApproachWaypointB,
-- 1 at TrapCenter. Smoothstep easing per segment avoids teleporting.
MonsterEncounterService.TrapApproachSeconds = 5.0

function MonsterEncounterService.EaseSmooth(t: number): number
	local x = math.clamp(tonumber(t) or 0, 0, 1)
	return x * x * (3 - 2 * x)
end

function MonsterEncounterService.EvaluateTrapRoute(route: any, progress: any): Vector3?
	if type(route) ~= "table" then
		return nil
	end
	local A, B, C = route.A, route.B, route.Center
	if typeof(A) ~= "Vector3" or typeof(B) ~= "Vector3" or typeof(C) ~= "Vector3" then
		return nil
	end
	local p = math.clamp(tonumber(progress) or 0, 0, 1)
	if p <= 0.5 then
		local k = MonsterEncounterService.EaseSmooth(p / 0.5)
		return A:Lerp(B, k)
	end
	local k = MonsterEncounterService.EaseSmooth((p - 0.5) / 0.5)
	return B:Lerp(C, k)
end

local function mergeBodyHitboxes(list: { any }, body: any)
	-- Keep weak points first; bodies after, so weak-point resolution always wins.
	for _, existing in ipairs(list) do
		if existing.Kind == "body" and (existing.Center - body.Center).Magnitude < 0.5 then
			return
		end
	end
	table.insert(list, body)
end

-- Deterministic analytic proxy hitboxes matching _updateProxyVisual motion. Used when
-- proxy parts are absent (tests) and mirrored by MonsterVisualController for display.
function MonsterEncounterService.AnalyticHitboxes(monsterId: string?, shipPos: Vector3, elapsed: number, side: string?, vulnerable: boolean, attackIndex: number?): { any }
	local list = {}
	local t = tonumber(elapsed) or 0
	if monsterId == "Kraken" then
		local bodyCenter = shipPos + Vector3.new(32 + math.sin(t * 0.4) * 3, -2 + math.sin(t * 0.8) * 1.4, 18 + math.cos(t * 0.35) * 3)
		mergeBodyHitboxes(list, { Center = bodyCenter, Radius = 8, Kind = "body", Weight = 0.25 })
		if vulnerable then
			local sideAngle = if side == "PORT" then (4 * math.pi) / 3 else math.pi / 3
			local radius = 26 + math.sin(t * 0.7 + (if side == "PORT" then 4 else 1)) * 2.5
			local weakCenter = shipPos + Vector3.new(
				math.cos(sideAngle) * radius + math.sin(t * 0.9 + (attackIndex or 0)) * 1.2,
				6.5 + math.abs(math.sin(t * 1.3)) * 1.4,
				math.sin(sideAngle) * radius + math.cos(t * 0.6) * 1.5
			)
			table.insert(list, 1, { Center = weakCenter, Radius = 6.0, Kind = "weakpoint", Weight = 1 })
		end
	else
		local angle = t * 0.55
		local radius = 30 + math.sin(t * 0.8) * 5
		local headCenter = shipPos + Vector3.new(math.cos(angle) * radius, 1.2 + math.sin(t * 1.2) * 0.8, math.sin(angle) * radius)
		mergeBodyHitboxes(list, { Center = headCenter, Radius = 4.4, Kind = "body", Weight = 0.25 })
		local segAngle = angle - 0.34
		local segRadius = 32 + math.sin(t * 0.6 - 0.4) * 4
		local segCenter = shipPos + Vector3.new(math.cos(segAngle) * segRadius, -3 + math.sin(t * 1.1 - 0.45) * 2.2 + 2.6, math.sin(segAngle) * segRadius)
		mergeBodyHitboxes(list, { Center = segCenter, Radius = 4.6, Kind = "body", Weight = 0.2 })
		if vulnerable then
			table.insert(list, 1, { Center = headCenter + Vector3.new(0, 0.8, 0), Radius = 5.4, Kind = "weakpoint", Weight = 1 })
		end
	end
	return list
end

function MonsterEncounterService:GetHitboxes(now: number?): { any }
	if self.DebugHitboxes ~= nil then
		return self.DebugHitboxes
	end
	local stamp = tonumber(now) or self:_now()
	local root = shipRoot(self.Ctx)
	local shipPos = if root ~= nil then root.Position else self.EncounterOrigin
	local elapsed = stamp - self.EncounterStartedAt
	if #self.ProxyParts > 0 then
		local list = {}
		local weakAdded = false
		for _, item in ipairs(self.ProxyParts) do
			local part = item.Part
			if part ~= nil then
				local pos = if part.CFrame ~= nil then part.CFrame.Position else part.Position
				local size = part.Size or Vector3.new(4, 4, 4)
				local isWeak = false
				if self.Phase == "VulnerableWindow" then
					if self.ProxyKind == "Kraken" and item.Kind == "tentacle" then
						local wantLeft = self.PendingSide == "PORT"
						local wantIndex = if wantLeft then 4 else 1
						if item.Index == wantIndex then
							isWeak = true
						end
					elseif self.ProxyKind == "Serpent" and item.Kind == "head" then
						isWeak = true
					end
				end
				if isWeak then
					weakAdded = true
					table.insert(list, 1, {
						Center = pos,
						Radius = if self.ProxyKind == "Serpent" then math.max(4.6, math.max(size.X, size.Z) * 0.55) else math.max(4.0, size.Y * 0.28),
						Kind = "weakpoint",
						Weight = 1,
						Part = part,
					})
				else
					table.insert(list, {
						Center = pos,
						Radius = math.max(1.5, math.max(size.X, size.Y, size.Z) * 0.5),
						Kind = "body",
						Weight = 0.25,
						Part = part,
					})
				end
			end
		end
		if #list > 0 then
			if self.Phase == "VulnerableWindow" and not weakAdded then
				local analytic = MonsterEncounterService.AnalyticHitboxes(self.MonsterId, shipPos, elapsed, self.PendingSide, true, self.AttackIndex)
				if analytic[1] ~= nil and analytic[1].Kind == "weakpoint" then
					table.insert(list, 1, analytic[1])
				end
			end
			return list
		end
	end
	return MonsterEncounterService.AnalyticHitboxes(self.MonsterId, shipPos, elapsed, self.PendingSide, self.Phase == "VulnerableWindow", self.AttackIndex)
end

-- Broken Fleet environmental trap -------------------------------------------
local TRAP_HOLD_STATES: { [string]: boolean } = {
	MonsterApproaching = true,
	TrapWindow = true,
	PortChainRaised = true,
	StarboardChainRaised = true,
	Tensioning = true,
	Restrained = true,
	SpecimenWindow = true,
}

local TRAP_ACTIVE_STATES: { [string]: boolean } = {
	LureDeployed = true,
	MonsterApproaching = true,
	TrapWindow = true,
	PortChainRaised = true,
	StarboardChainRaised = true,
	Tensioning = true,
	Restrained = true,
	SpecimenWindow = true,
}

local TRAP_REASON_MESSAGES: { [string]: string } = {
	Ok = "Trap action accepted.",
	InvalidState = "The trap is not ready for that.",
	InvalidAction = "Unknown trap action.",
	Unauthorized = "You cannot use the trap right now.",
	NotCrew = "You are not crew on this voyage.",
	NotInRange = "Move to the helm or a trap marker.",
	NotInVoyage = "The trap only works during a voyage.",
	NotNearBrokenFleet = "The ship is not near the Broken Fleet.",
	NoActiveEncounter = "There is nothing to lure yet.",
	TrapUsedThisVoyage = "The trap was already used this voyage.",
	CooldownActive = "The trap is resetting.",
	NoBait = "No raw fish available for bait.",
	InvalidBait = "That item cannot be used as bait.",
	StaleSession = "This voyage session is no longer active.",
	StaleEncounter = "That encounter is no longer active.",
	AlreadyRaised = "That chain is already raised.",
	AlreadyOperating = "You are already on the winch.",
	ContributorLimit = "The winch is fully crewed.",
	NotOperating = "You are not operating the winch.",
	SpecimenAlreadyCollected = "The specimen was already collected.",
	LureExpired = "The lure expired.",
	ApproachTimeout = "The monster did not take the lure.",
	EscapeTimerExpired = "The monster broke free.",
	SpecimenWindowExpired = "The specimen window closed.",
	RateLimited = "Slow down.",
}

local function trapMessage(reason: string?): string
	if reason == nil then
		return "Trap action failed."
	end
	return TRAP_REASON_MESSAGES[reason] or tostring(reason)
end

function MonsterEncounterService:_isTrapHolding(): boolean
	local st = self.TrapState
	if st == nil then
		return false
	end
	return TRAP_HOLD_STATES[st.State] == true
end

function MonsterEncounterService:_trapFolder(): Instance?
	if Workspace == nil then
		return nil
	end
	local ok, folder = pcall(function()
		local greybox = Workspace:FindFirstChild("TT_Greybox")
		if greybox == nil then
			return nil
		end
		local fleet = greybox:FindFirstChild("BrokenFleet")
		if fleet == nil then
			return nil
		end
		return fleet:FindFirstChild("EnvironmentalTrap")
	end)
	if ok then
		return folder
	end
	return nil
end

function MonsterEncounterService:_poiBrokenFleetPosition(): Vector3?
	local poi = self.Ctx.POICatalog
	local places = poi ~= nil and poi.Places or nil
	local entry = if type(places) == "table" then places.BrokenFleet else nil
	if type(entry) == "table" and typeof(entry.Position) == "Vector3" then
		return entry.Position
	end
	local gc = self.Ctx.GameConfig
	local map = gc ~= nil and gc.Map or nil
	local fleet = if type(map) == "table" then map.BrokenFleet else nil
	if type(fleet) == "table" and typeof(fleet.Position) == "Vector3" then
		return fleet.Position
	end
	return nil
end

--- Resolve world-space trap waypoints/markers once (GreyboxWorld attributes and
-- parts first, POICatalog/GameConfig BrokenFleet origin + greybox offsets next).
function MonsterEncounterService:_getTrapRoute(): any
	if self.TrapRoute ~= nil then
		return self.TrapRoute
	end
	local folder = self:_trapFolder()
	local center: Vector3? = nil
	local aPos: Vector3? = nil
	local bPos: Vector3? = nil
	local exitPos: Vector3? = nil
	local bait: Vector3? = nil
	local portAnchor: Vector3? = nil
	local starAnchor: Vector3? = nil
	local weakPoint: Vector3? = nil
	local releaseLever: Vector3? = nil
	local portWinch: Vector3? = nil
	local starWinch: Vector3? = nil
	if folder ~= nil then
		local function attrVec(name: string): Vector3?
			local ok, value = pcall(function()
				return folder:GetAttribute(name)
			end)
			if ok and typeof(value) == "Vector3" then
				return value
			end
			return nil
		end
		local function childPos(name: string): Vector3?
			local part = folder:FindFirstChild(name)
			if part ~= nil and part:IsA("BasePart") then
				return part.Position
			end
			return nil
		end
		center = attrVec("TrapCenterPosition") or childPos("TrapCenter")
		aPos = attrVec("ApproachAPosition") or childPos("ApproachWaypointA")
		bPos = attrVec("ApproachBPosition") or childPos("ApproachWaypointB")
		exitPos = attrVec("ExitPosition") or childPos("ExitWaypoint")
		bait = childPos("BaitSocket")
		portAnchor = childPos("PortChainAnchor")
		starAnchor = childPos("StarboardChainAnchor")
		weakPoint = childPos("TrapWeakPointMarker")
		releaseLever = childPos("ReleaseLever")
		portWinch = childPos("PortWinchBase")
		starWinch = childPos("StarboardWinchBase")
	end
	local origin = self:_poiBrokenFleetPosition()
	if origin ~= nil then
		center = center or (origin + Vector3.new(0, 0.4, 34))
		aPos = aPos or (origin + Vector3.new(0, 0.4, -52))
		bPos = bPos or (origin + Vector3.new(10, 0.4, -12))
		exitPos = exitPos or (origin + Vector3.new(-26, 0.4, 64))
		bait = bait or (bPos + Vector3.new(0, 0, 9))
		portAnchor = portAnchor or (center + Vector3.new(-25, 0.4, 0))
		starAnchor = starAnchor or (center + Vector3.new(25, 0.4, 0))
		weakPoint = weakPoint or (center + Vector3.new(0, 3.4, 0))
		releaseLever = releaseLever or (center + Vector3.new(11, 0.6, -10))
		portWinch = portWinch or (center + Vector3.new(-15, 0, -5))
		starWinch = starWinch or (center + Vector3.new(15, 0, -5))
	end
	if center == nil or aPos == nil or bPos == nil then
		return nil
	end
	local route = {
		A = aPos,
		B = bPos,
		Center = center,
		Exit = exitPos or (center + Vector3.new(-26, 0, 30)),
		Bait = bait or (bPos + Vector3.new(0, 0, 9)),
		PortAnchor = portAnchor or (center + Vector3.new(-25, 0.4, 0)),
		StarboardAnchor = starAnchor or (center + Vector3.new(25, 0.4, 0)),
		WeakPoint = weakPoint or (center + Vector3.new(0, 3.4, 0)),
		ReleaseLever = releaseLever,
		PortWinch = portWinch,
		StarboardWinch = starWinch,
	}
	self.TrapRoute = route
	return route
end

--- Deterministic 0..1 approach progress (A -> B -> Center) for the active trap.
function MonsterEncounterService:_trapRouteProgress(now: number): number
	local st = self.TrapState
	if st == nil then
		return 0
	end
	local s = st.State
	if s == "MonsterApproaching" then
		local start = self.TrapRouteStartedAt
		if start == nil then
			start = tonumber(st.StateEnteredAt) or 0
			if start <= 0 then
				start = now
			end
			self.TrapRouteStartedAt = start
		end
		local rules = self.TrapRules
		local duration = math.max(1, tonumber(self.TrapApproachSeconds) or MonsterEncounterService.TrapApproachSeconds)
		if rules ~= nil and tonumber(rules.MonsterApproachTimeoutSeconds) ~= nil then
			duration = math.min(duration, math.max(1, tonumber(rules.MonsterApproachTimeoutSeconds) or 30))
		end
		return math.clamp((now - start) / duration, 0, 1)
	end
	if TRAP_HOLD_STATES[s] == true then
		return 1
	end
	return 0
end

function MonsterEncounterService:_monsterInTrapVolume(now: number): boolean
	local st = self.TrapState
	if st == nil then
		return false
	end
	local s = st.State
	if s == "TrapWindow" or s == "PortChainRaised" or s == "StarboardChainRaised" or s == "Tensioning" or s == "Restrained" or s == "SpecimenWindow" then
		return true
	end
	if s == "MonsterApproaching" then
		return self:_trapRouteProgress(now) >= 0.999
	end
	return false
end

function MonsterEncounterService:_trapHoldRemaining(st: any, now: number): number
	if st == nil then
		return 0
	end
	local rules = self.TrapRules
	local function rem(value: any): number
		local v = (tonumber(value) or 0) - now
		if v > 0 then
			return v
		end
		return 0
	end
	local s = st.State
	if s == "LureDeployed" then
		return rem(st.LureExpiresAt)
	elseif s == "MonsterApproaching" then
		local lure = rem(st.LureExpiresAt)
		local timeoutSeconds = if rules ~= nil and tonumber(rules.MonsterApproachTimeoutSeconds) ~= nil then tonumber(rules.MonsterApproachTimeoutSeconds) or 30 else 30
		local approach = rem((tonumber(st.ApproachStartedAt) or 0) + timeoutSeconds)
		if lure > 0 and approach > 0 then
			return math.min(lure, approach)
		end
		return math.max(lure, approach)
	elseif s == "TrapWindow" or s == "PortChainRaised" or s == "StarboardChainRaised" or s == "Tensioning" then
		return rem(st.EscapeAt)
	elseif s == "Restrained" then
		return rem(st.RestrainedUntil)
	elseif s == "SpecimenWindow" then
		return rem(st.SpecimenExpiresAt)
	elseif s == "Resolved" or s == "Escaped" or s == "Failed" then
		local display = if rules ~= nil and tonumber(rules.TerminalDisplaySeconds) ~= nil then tonumber(rules.TerminalDisplaySeconds) or 1.5 else 1.5
		return rem((tonumber(st.StateEnteredAt) or 0) + display)
	elseif s == "Cooldown" then
		return rem(st.CooldownUntil)
	end
	return 0
end

--- Lightweight trap summary embedded in MonsterNotice State/Reveal payloads.
function MonsterEncounterService:_trapSummary(): any
	local st = self.TrapState
	if st == nil then
		return nil
	end
	local now = self:_now()
	local holding = self:_isTrapHolding()
	local route = self:_getTrapRoute()
	local monsterPos: Vector3? = nil
	if holding and route ~= nil then
		monsterPos = MonsterEncounterService.EvaluateTrapRoute(route, self:_trapRouteProgress(now))
	end
	local weakPos: Vector3? = nil
	if (st.State == "Restrained" or st.State == "SpecimenWindow") and route ~= nil then
		weakPos = route.WeakPoint or (route.Center + Vector3.new(0, 3.2, 0))
	end
	local operators = 0
	if self.TrapRules ~= nil and type(self.TrapRules.countOperators) == "function" then
		local ok, count = pcall(self.TrapRules.countOperators, st)
		if ok and type(count) == "number" then
			operators = count
		end
	end
	return {
		State = st.State,
		MonsterId = st.MonsterId or self.MonsterId,
		MonsterKind = self.ProxyKind or self.MonsterId,
		EncounterToken = st.EncounterToken,
		PortChainReady = st.PortChainReady == true,
		StarboardChainReady = st.StarboardChainReady == true,
		TensionProgress = tonumber(st.TensionProgress) or 0,
		HoldRemaining = self:_trapHoldRemaining(st, now),
		LureExpiresAt = tonumber(st.LureExpiresAt) or 0,
		EscapeAt = tonumber(st.EscapeAt) or 0,
		SpecimenExpiresAt = tonumber(st.SpecimenExpiresAt) or 0,
		SpecimenCollected = st.SpecimenCollected == true,
		TrapUsedThisVoyage = st.TrapUsedThisVoyage == true,
		FailureReason = st.FailureReason or self.TrapLastFailure,
		EmergencyLure = st.EmergencyLure == true,
		RouteActive = holding,
		MonsterPosition = monsterPos,
		WeakPointPosition = weakPos,
		Operators = operators,
		UpdatedAt = now,
	}
end

--- Server-side trap rule context derived from authoritative state only.
function MonsterEncounterService:_buildTrapContext(now: number, overrides: any?): any
	local route = self:_getTrapRoute()
	local root = shipRoot(self.Ctx)
	local phaseVoyage = if self.Ctx.Voyage ~= nil and type(self.Ctx.Voyage.Phase) == "string" then self.Ctx.Voyage.Phase else "AwaitingValidatedPlayers"
	local sessionId = self.SessionId
	if sessionId == nil and self.Ctx.Voyage ~= nil then
		sessionId = self.Ctx.Voyage.SessionId
	end
	local radius = if self.TrapRules ~= nil and tonumber(self.TrapRules.Radius) ~= nil then tonumber(self.TrapRules.Radius) or 72 else 72
	local center = if route ~= nil then route.Center else self:_poiBrokenFleetPosition()
	local distance: number? = nil
	if root ~= nil and center ~= nil then
		local dx = root.Position.X - center.X
		local dz = root.Position.Z - center.Z
		distance = math.sqrt(dx * dx + dz * dz)
	end
	local inRange = distance ~= nil and distance <= radius
	local aborted = phaseVoyage == "Aborted" or phaseVoyage == "Closed" or phaseVoyage == "Debrief" or phaseVoyage == "RescuedAfterShipLoss"
	local clueInProgress = self.Phase == "Foreshadowing" and self.SpawnedCount == 0
	local ctx: any = {
		VoyagePhase = phaseVoyage,
		SessionId = sessionId,
		EncounterToken = self.EncounterId,
		MonsterId = self.MonsterId,
		Distance = distance,
		Radius = radius,
		ShipInRange = inRange,
		InBrokenFleet = inRange,
		EncounterActive = self.Active == true,
		ClueInProgress = clueInProgress,
		MonsterInTrapVolume = self:_monsterInTrapVolume(now),
		Aborted = aborted,
		EncounterEnded = false,
		MonsterResolved = self.TrapMonsterResolved == true,
	}
	if type(overrides) == "table" then
		for key, value in pairs(overrides) do
			ctx[key] = value
		end
	end
	return ctx
end

function MonsterEncounterService:_trapStatePayload(now: number): any
	local st = self.TrapState
	local route = self:_getTrapRoute()
	local root = shipRoot(self.Ctx)
	local rules = self.TrapRules
	local payload: any = {
		State = if st ~= nil then st.State else "Unavailable",
		SessionId = if st ~= nil then st.SessionId else nil,
		EncounterToken = if st ~= nil then st.EncounterToken else nil,
		MonsterId = if st ~= nil then (st.MonsterId or self.MonsterId) else self.MonsterId,
		MonsterKind = self.ProxyKind or self.MonsterId,
		PortChainReady = st ~= nil and st.PortChainReady == true,
		StarboardChainReady = st ~= nil and st.StarboardChainReady == true,
		TensionProgress = if st ~= nil then tonumber(st.TensionProgress) or 0 else 0,
		MaxTension = if rules ~= nil then tonumber(rules.MaxTension) or 100 else 100,
		HoldThreshold = if rules ~= nil then tonumber(rules.HoldThreshold) or 80 else 80,
		HoldRemaining = 0,
		LureExpiresAt = if st ~= nil then tonumber(st.LureExpiresAt) or 0 else 0,
		EscapeAt = if st ~= nil then tonumber(st.EscapeAt) or 0 else 0,
		SpecimenExpiresAt = if st ~= nil then tonumber(st.SpecimenExpiresAt) or 0 else 0,
		CooldownUntil = if st ~= nil then tonumber(st.CooldownUntil) or 0 else 0,
		PortChainExpiresAt = nil,
		SpecimenCollected = st ~= nil and st.SpecimenCollected == true,
		TrapUsedThisVoyage = st ~= nil and st.TrapUsedThisVoyage == true,
		EmergencyLure = st ~= nil and st.EmergencyLure == true,
		FailureReason = if st ~= nil then (st.FailureReason or self.TrapLastFailure) else self.TrapLastFailure,
		Operators = 0,
		OperatorIds = {},
		WinchOperators = {},
		RouteActive = self:_isTrapHolding(),
		MonsterPosition = nil,
		WeakPointPosition = nil,
		Radius = if rules ~= nil and tonumber(rules.Radius) ~= nil then tonumber(rules.Radius) or 72 else 72,
		Distance = nil,
		ShipInRange = false,
		InBrokenFleet = false,
		EncounterActive = self.Active == true,
		LureActive = st ~= nil and (st.State == "LureDeployed" or st.State == "MonsterApproaching"),
		BaitPosition = if route ~= nil then route.Bait else nil,
		TrapCenter = if route ~= nil then route.Center else nil,
		Route = if route ~= nil then {
			A = route.A,
			B = route.B,
			Center = route.Center,
			Exit = route.Exit,
			Bait = route.Bait,
			PortAnchor = route.PortAnchor,
			StarboardAnchor = route.StarboardAnchor,
			WeakPoint = route.WeakPoint,
		} else nil,
		UpdatedAt = now,
	}
	if st ~= nil then
		payload.HoldRemaining = self:_trapHoldRemaining(st, now)
		if rules ~= nil and type(rules.countOperators) == "function" then
			local ok, count = pcall(rules.countOperators, st)
			if ok and type(count) == "number" then
				payload.Operators = count
			end
		end
		if type(st.WinchOperators) == "table" then
			local ids: { any } = {}
			for uid, active in pairs(st.WinchOperators) do
				if active == true then
					table.insert(ids, tonumber(uid) or uid)
				end
			end
			payload.OperatorIds = ids
			payload.WinchOperators = ids
		end
	end
	local center = if route ~= nil then route.Center else self:_poiBrokenFleetPosition()
	if root ~= nil and center ~= nil then
		local dx = root.Position.X - center.X
		local dz = root.Position.Z - center.Z
		local distance = math.sqrt(dx * dx + dz * dz)
		payload.Distance = distance
		payload.ShipInRange = distance <= payload.Radius
		payload.InBrokenFleet = payload.ShipInRange
	end
	if payload.RouteActive and route ~= nil then
		payload.MonsterPosition = MonsterEncounterService.EvaluateTrapRoute(route, self:_trapRouteProgress(now))
	end
	if (payload.State == "Restrained" or payload.State == "SpecimenWindow") and route ~= nil then
		payload.WeakPointPosition = route.WeakPoint or (route.Center + Vector3.new(0, 3.2, 0))
	end
	return payload
end

function MonsterEncounterService:_trapSignature(payload: any): string
	local tension = math.floor((tonumber(payload.TensionProgress) or 0) + 0.5)
	local hold = math.ceil(tonumber(payload.HoldRemaining) or 0)
	return table.concat({
		tostring(payload.State),
		tostring(payload.PortChainReady),
		tostring(payload.StarboardChainReady),
		tostring(tension),
		tostring(hold),
		tostring(payload.SpecimenCollected),
		tostring(payload.TrapUsedThisVoyage),
		tostring(payload.EmergencyLure),
		tostring(payload.FailureReason or ""),
		tostring(payload.LureExpiresAt or 0),
		tostring(payload.EscapeAt or 0),
		tostring(payload.SpecimenExpiresAt or 0),
		tostring(payload.CooldownUntil or 0),
		tostring(payload.Operators or 0),
		tostring(payload.ShipInRange),
		tostring(payload.EncounterActive),
		tostring(payload.MonsterId or ""),
	}, "|")
end

function MonsterEncounterService:_trapCounter(name: string, amount: number?)
	local svc = self.Ctx.ServiceUtil
	if svc ~= nil and type(svc.incrementCounter) == "function" then
		pcall(function()
			svc.incrementCounter(name, amount or 1)
		end)
	end
end

function MonsterEncounterService:_fireTrapStateToCrew(payload: any)
	local remotes = self.Ctx.Remotes
	if remotes == nil or remotes.BrokenFleetTrapState == nil then
		return
	end
	local crew = sessionCrew(self.Ctx, self.SessionId)
	if #crew == 0 and type(self.Ctx.IsValidPlayer) == "function" then
		crew = {}
	end
	for _, player in ipairs(crew) do
		pcall(function()
			remotes.BrokenFleetTrapState:FireClient(player, payload)
		end)
	end
end

function MonsterEncounterService:_fireTrapResult(player: any, payload: any)
	local remotes = self.Ctx.Remotes
	if player == nil or remotes == nil or remotes.BrokenFleetTrapResult == nil then
		return
	end
	pcall(function()
		remotes.BrokenFleetTrapResult:FireClient(player, payload)
	end)
end

--- Publish trap attributes (ship root + proxy + debug) and optionally notify
-- the crew. Also publishes TrapRouteActive/TrapMonsterPosition/TrapWeakPoint
-- Position/TrapMonsterKind for the visual controller and UI.
function MonsterEncounterService:_publishTrapState(fireRemote: boolean?, force: boolean?)
	local st = self.TrapState
	if st == nil then
		return
	end
	local now = self:_now()
	local payload = self:_trapStatePayload(now)
	local sig = self:_trapSignature(payload)
	local changed = force == true or sig ~= self.TrapLastPublishedSig
	-- Route/position attributes always track the current tick so the client
	-- visual can follow the proxy along the approach waypoints.
	self:_setAttr("TrapRouteActive", payload.RouteActive == true)
	if payload.RouteActive and typeof(payload.MonsterPosition) == "Vector3" then
		self:_setAttr("TrapMonsterPosition", payload.MonsterPosition)
	else
		self:_setAttr("TrapMonsterPosition", nil)
	end
	if typeof(payload.WeakPointPosition) == "Vector3" then
		self:_setAttr("TrapWeakPointPosition", payload.WeakPointPosition)
	else
		self:_setAttr("TrapWeakPointPosition", nil)
	end
	self:_setAttr("TrapMonsterKind", payload.MonsterKind)
	if changed then
		self.TrapLastPublishedSig = sig
		self:_setAttr("TrapState", payload.State)
		self:_setAttr("TrapLureExpiresAt", payload.LureExpiresAt)
		self:_setAttr("TrapMonsterId", payload.MonsterId)
		self:_setAttr("TrapPortChainReady", payload.PortChainReady)
		self:_setAttr("TrapStarboardChainReady", payload.StarboardChainReady)
		self:_setAttr("TrapTensionProgress", payload.TensionProgress)
		self:_setAttr("TrapHoldRemaining", payload.HoldRemaining)
		self:_setAttr("TrapLastFailure", payload.FailureReason or "")
		self:_setAttr("TrapEncounterToken", payload.EncounterToken)
		self:_setAttr("TrapUsedThisVoyage", payload.TrapUsedThisVoyage)
		self:_setAttr("TrapSpecimenCollected", payload.SpecimenCollected)
		self:_setAttr("TrapShipInRange", payload.ShipInRange)
		self:_setAttr("TrapOperators", payload.Operators)
	end
	if fireRemote == true or changed then
		self:_fireTrapStateToCrew(payload)
	end
end

--- Current proxy/route world position while the trap holds the monster.
function MonsterEncounterService:_trapCurrentPosition(now: number): Vector3?
	local route = self:_getTrapRoute()
	if route == nil or not self:_isTrapHolding() then
		return nil
	end
	return MonsterEncounterService.EvaluateTrapRoute(route, self:_trapRouteProgress(now))
end

function MonsterEncounterService:_onTrapEvent(event: string, now: number)
	local st = self.TrapState
	if st == nil then
		return
	end
	if event == "MonsterApproaching" then
		self.TrapRouteStartedAt = now
		self.TrapHoldStartedAt = nil
		self.TrapPartBlend = nil
		self:_audio("Monster.Trap.Approaching")
	elseif event == "TrapWindow" then
		self:_audio("Monster.Trap.Window")
	elseif event == "Restrained" then
		self:_audio("Monster.Trap.Restrained")
	elseif event == "SpecimenWindow" then
		self:_audio("Monster.Trap.SpecimenOpen")
	elseif event == "Escaped" then
		self.TrapLastFailure = st.FailureReason or "Escaped"
		self:_trapCounter("QA_TrapFailures", 1)
		self:_audio("Monster.Trap.Escaped")
		self:_clearTrapVisuals()
	elseif event == "Failed" then
		self.TrapLastFailure = st.FailureReason or "Failed"
		self:_trapCounter("QA_TrapFailures", 1)
		self:_audio("Monster.Trap.Failed")
		self:_clearTrapVisuals()
	elseif event == "Cooldown" then
		self:_clearTrapVisuals()
	elseif event == "Unavailable" then
		self:_clearTrapVisuals()
	elseif event == "Ready" then
		self.TrapLastFailure = nil
	end
end

function MonsterEncounterService:_trapStateIsTerminal(s: string): boolean
	return s == "Resolved" or s == "Escaped" or s == "Failed"
end

--- Run one authoritative trap rules tick (idempotent at ~10 Hz), then sync
-- visuals/attributes. Safe to call with trap rules absent.
function MonsterEncounterService:_stepTrap(now: number, overrides: any?)
	local rules = self.TrapRules
	if rules == nil or type(rules.tick) ~= "function" then
		return
	end
	if self.TrapState == nil then
		if type(rules.createState) ~= "function" then
			return
		end
		local okCreate, created = pcall(rules.createState, self.SessionId, now)
		if not okCreate or type(created) ~= "table" then
			return
		end
		self.TrapState = created
	end
	local st = self.TrapState
	local prevState = st.State
	local ctx = self:_buildTrapContext(now, overrides)
	local ok, events = pcall(rules.tick, st, now, ctx)
	if not ok then
		return
	end
	if type(events) ~= "table" then
		events = {}
	end
	for _, event in ipairs(events) do
		if type(event) == "string" then
			self:_onTrapEvent(event, now)
		end
	end
	-- Any state completion without an explicit event (e.g. timeout during an
	-- action's pre-tick) still records failure/cleanup once.
	if prevState ~= st.State and (st.State == "Escaped" or st.State == "Failed") and #events == 0 then
		self:_onTrapEvent(st.State, now)
	end
	-- Ship leaving the Broken Fleet radius ends any post-approach hold too.
	if type(rules.isTrapActive) == "function" then
		local okActive, active = pcall(rules.isTrapActive, st)
		if okActive and active == true and ctx.ShipInRange == false and (ctx.Aborted ~= true) then
			if st.State == "TrapWindow" or st.State == "PortChainRaised" or st.State == "StarboardChainRaised" or st.State == "Tensioning" or st.State == "Restrained" or st.State == "SpecimenWindow" then
				local okRel, released = pcall(rules.applyAction, st, rules.Actions.ReleaseTrap, { UserId = "server", IsCrew = true, AtHelm = true }, now, ctx)
				if okRel and released == true then
					st.FailureReason = "ShipLeftArea"
					self:_onTrapEvent("Escaped", now)
				end
			end
		end
	end
	pcall(function()
		self:_syncTrapVisuals(now)
	end)
	local changed = prevState ~= st.State or #events > 0
	self:_publishTrapState(changed, changed)
end

-- Trap visual sync: chain beams/end points, lure orb, capstan drums, weak point.
function MonsterEncounterService:_ensureChainVisual(side: string): any
	if self.TrapVisualCache == nil then
		self.TrapVisualCache = {}
	end
	local entry = self.TrapVisualCache[side]
	if entry ~= nil and entry.Beam ~= nil and entry.Beam.Parent ~= nil then
		return entry
	end
	local folder = self:_trapFolder()
	if folder == nil then
		return nil
	end
	local beam = folder:FindFirstChild(side .. "ChainVisual")
	local endPart = folder:FindFirstChild(side .. "ChainVisual_EndPart")
	local anchorPart = folder:FindFirstChild(side .. "ChainVisual_AnchorPart")
	if beam == nil or not beam:IsA("Beam") then
		return nil
	end
	entry = {
		Beam = beam,
		EndPart = if endPart ~= nil and endPart:IsA("BasePart") then endPart else nil,
		AnchorPart = if anchorPart ~= nil and anchorPart:IsA("BasePart") then anchorPart else nil,
	}
	self.TrapVisualCache[side] = entry
	return entry
end

function MonsterEncounterService:_updateChainVisual(side: string, route: any, visible: boolean, st: any, now: number)
	local entry = self:_ensureChainVisual(side)
	if entry == nil then
		return
	end
	local ok = pcall(function()
		local beam = entry.Beam
		if beam == nil or beam.Parent == nil then
			return
		end
		beam.Visible = visible == true
		if not visible then
			return
		end
		local rules = self.TrapRules
		local maxT = if rules ~= nil and tonumber(rules.MaxTension) ~= nil then tonumber(rules.MaxTension) or 100 else 100
		local tension = math.clamp((tonumber(st.TensionProgress) or 0) / math.max(1, maxT), 0, 1)
		local restrained = st.State == "Restrained" or st.State == "SpecimenWindow"
		local sideSign = if side == "Port" then -1 else 1
		local wobble = if restrained then 0.15 else 0.35
		local endPos = route.Center + Vector3.new(
			sideSign * 6.0 + math.sin(now * 1.7 + sideSign) * wobble,
			2.3 + math.sin(now * 2.1 + sideSign) * 0.2,
			math.cos(now * 1.3 + sideSign) * wobble
		)
		if entry.EndPart ~= nil and entry.EndPart.Parent ~= nil then
			entry.EndPart.CFrame = CFrame.new(endPos)
		end
		local slack = if restrained then 0.06 else (0.42 * (1 - tension) + 0.08)
		beam.CurveSize0 = slack
		beam.CurveSize1 = -slack * 0.85
		beam.Width0 = 0.22 + tension * 0.1
		beam.Width1 = 0.18 + tension * 0.1
		beam.LightEmission = 0.15 + tension * 0.35
		beam.Visible = true
	end)
	if not ok then
		return
	end
end

function MonsterEncounterService:_ensureLureVisual(route: any): any
	if self.TrapLurePart ~= nil and self.TrapLurePart.Parent ~= nil then
		return self.TrapLurePart
	end
	if InstanceClass == nil or route == nil or route.Bait == nil then
		return nil
	end
	local folder = self:_trapFolder()
	if folder == nil then
		folder = self.Ctx.MonsterProxyFolder
	end
	if folder == nil and Workspace ~= nil then
		folder = Workspace:FindFirstChild("MonsterEncounter")
	end
	if folder == nil then
		return nil
	end
	local ok = pcall(function()
		local part = InstanceClass.new("Part")
		part.Name = "TT_TrapLureBait"
		part.Anchored = true
		part.CanCollide = false
		part.CanQuery = false
		part.CanTouch = false
		part.CastShadow = false
		part.Size = Vector3.new(0.9, 0.9, 0.9)
		part.Shape = Enum.PartType.Ball
		part.Material = Enum.Material.Neon
		part.Color = Color3.fromRGB(255, 176, 84)
		part.Transparency = 1
		part.CFrame = CFrame.new(route.Bait + Vector3.new(0, 1.6, 0))
		local light = InstanceClass.new("PointLight")
		light.Name = "TrapLureLight"
		light.Color = Color3.fromRGB(255, 170, 80)
		light.Brightness = 2.2
		light.Range = 18
		light.Shadows = false
		light.Enabled = false
		light.Parent = part
		part.Parent = folder
		self.TrapLurePart = part
		self.TrapLureLight = light
	end)
	if not ok then
		return nil
	end
	return self.TrapLurePart
end

function MonsterEncounterService:_updateLureVisual(route: any, show: boolean, now: number)
	if show then
		local part = self:_ensureLureVisual(route)
		if part ~= nil and part.Parent ~= nil then
			pcall(function()
				part.Transparency = 0.15
				part.CFrame = CFrame.new(route.Bait + Vector3.new(0, 1.6 + math.sin(now * 2.2) * 0.15, 0)) * CFrame.Angles(0, now * 1.5, 0)
			end)
		end
		if self.TrapLureLight ~= nil and self.TrapLureLight.Parent ~= nil then
			pcall(function()
				self.TrapLureLight.Enabled = true
			end)
		end
	else
		if self.TrapLurePart ~= nil and self.TrapLurePart.Parent ~= nil then
			pcall(function()
				self.TrapLurePart.Transparency = 1
			end)
		end
		if self.TrapLureLight ~= nil and self.TrapLureLight.Parent ~= nil then
			pcall(function()
				self.TrapLureLight.Enabled = false
			end)
		end
	end
end

function MonsterEncounterService:_syncTrapVisuals(now: number)
	local st = self.TrapState
	local route = self:_getTrapRoute()
	if route == nil or st == nil then
		return
	end
	local state = st.State
	local active = TRAP_ACTIVE_STATES[state] == true
	local showLure = active and (state == "LureDeployed" or state == "MonsterApproaching")
	self:_updateLureVisual(route, showLure, now)
	local portVisible = active and st.PortChainReady == true
	local starVisible = active and st.StarboardChainReady == true
	self:_updateChainVisual("Port", route, portVisible, st, now)
	self:_updateChainVisual("Starboard", route, starVisible, st, now)
	-- Weak point marker flag for the held window.
	local folder = self:_trapFolder()
	if folder ~= nil then
		local weak = folder:FindFirstChild("TrapWeakPointMarker")
		if weak ~= nil then
			pcall(function()
				weak:SetAttribute("TrapWeakPointActive", state == "Restrained" or state == "SpecimenWindow")
			end)
		end
		-- Capstan drum spin attrs/rotation while winches are crewed.
		local prev = self.TrapLastVisualAt or now
		local dt = math.clamp(now - prev, 0, 0.5)
		self.TrapLastVisualAt = now
		local operators = 0
		if self.TrapRules ~= nil and type(self.TrapRules.countOperators) == "function" then
			local ok, count = pcall(self.TrapRules.countOperators, st)
			if ok and type(count) == "number" then
				operators = count
			end
		end
		if state == "Tensioning" and operators > 0 then
			self.TrapWinchSpin = (self.TrapWinchSpin or 0) + dt * 5.5
		end
		for _, side in ipairs({ "Port", "Starboard" }) do
			local base = folder:FindFirstChild(side .. "WinchBase")
			local drumName = side .. "WinchBase_CapstanDrum"
			if base ~= nil then
				pcall(function()
					base:SetAttribute("TrapWinchOperatorCount", operators)
					base:SetAttribute("TrapChainRaised", (if side == "Port" then st.PortChainReady else st.StarboardChainReady) == true)
				end)
			end
			local drum = folder:FindFirstChild(drumName)
			if drum ~= nil and drum:IsA("BasePart") and (self.TrapWinchSpin or 0) ~= 0 then
				pcall(function()
					drum.CFrame = CFrame.new(drum.Position) * CFrame.Angles(0, self.TrapWinchSpin or 0, 0)
					drum:SetAttribute("TrapWinchSpin", self.TrapWinchSpin or 0)
				end)
			end
		end
	end
end

function MonsterEncounterService:_clearTrapVisuals()
	local cache = self.TrapVisualCache
	if type(cache) == "table" then
		for _, entry in pairs(cache) do
			if type(entry) == "table" and entry.Beam ~= nil then
				pcall(function()
					if entry.Beam.Parent ~= nil then
						entry.Beam.Visible = false
					end
				end)
			end
		end
	end
	if self.TrapLurePart ~= nil then
		pcall(function()
			if self.TrapLurePart.Parent ~= nil then
				self.TrapLurePart.Transparency = 1
			end
		end)
	end
	if self.TrapLureLight ~= nil then
		pcall(function()
			if self.TrapLureLight.Parent ~= nil then
				self.TrapLureLight.Enabled = false
			end
		end)
	end
	local folder = self:_trapFolder()
	if folder ~= nil then
		local weak = folder:FindFirstChild("TrapWeakPointMarker")
		if weak ~= nil then
			pcall(function()
				weak:SetAttribute("TrapWeakPointActive", false)
			end)
		end
	end
end

--- Reset/cleanup trap bookkeeping when a new encounter reveals. Preserves a
-- lure deployed during the clue phase (it binds to this encounter on next tick).
function MonsterEncounterService:_prepareTrapForReveal(monsterId: string?)
	local st = self.TrapState
	self.TrapMonsterResolved = false
	self.TrapHoldStartedAt = nil
	self.TrapRouteStartedAt = nil
	self.TrapPartBlend = nil
	self.TrapWasHolding = false
	local rules = self.TrapRules
	if st == nil or rules == nil then
		return
	end
	local active = TRAP_ACTIVE_STATES[st.State] == true
	if not active then
		return
	end
	local keepLure = st.State == "LureDeployed" and st.EncounterToken == nil and st.MonsterId == nil
	if keepLure then
		if monsterId ~= nil then
			st.MonsterId = nil
		end
		return
	end
	local used = st.TrapUsedThisVoyage == true
	local specimen = st.SpecimenCollected == true
	local outcome = st.ResolvedOutcome
	local failure = st.FailureReason or "EncounterReset"
	local fresh: any = nil
	if type(rules.createState) == "function" then
		local ok, created = pcall(rules.createState, self.SessionId, self:_now())
		if ok and type(created) == "table" then
			fresh = created
		end
	end
	if fresh ~= nil then
		fresh.State = if rules.States ~= nil and rules.States.Unavailable ~= nil then rules.States.Unavailable else "Unavailable"
		if used then
			fresh.TrapUsedThisVoyage = true
			fresh.SpecimenCollected = specimen
			fresh.ResolvedOutcome = outcome
			fresh.FailureReason = failure
		end
		self.TrapState = fresh
	end
	self:_clearTrapVisuals()
end

--- Visual pose while the trap holds the monster: Kraken body at TrapCenter with
-- selected tentacles reaching port/starboard anchors; Serpent head at center
-- with segments trailing through the corridor. Restrained/SpecimenWindow
-- movement is constrained to a small radius.
function MonsterEncounterService:_updateProxyTrapVisual(now: number, t: number, route: any)
	local st = self.TrapState
	local state = if st ~= nil then st.State else ""
	local progress = self:_trapRouteProgress(now)
	local pos = MonsterEncounterService.EvaluateTrapRoute(route, progress)
	if pos == nil then
		return
	end
	local center = route.Center
	local restrained = state == "Restrained" or state == "SpecimenWindow"
	local held = state == "TrapWindow" or state == "PortChainRaised" or state == "StarboardChainRaised" or state == "Tensioning" or restrained
	local portReady = st ~= nil and st.PortChainReady == true
	local starReady = st ~= nil and st.StarboardChainReady == true
	if self.ProxyKind == "Kraken" then
		local bodyBase = pos + Vector3.new(0, 1.6, 0)
		local bodyAmp = if restrained then 0.35 else 0.9
		local bodyPos = bodyBase + Vector3.new(
			math.sin(t * 0.9) * bodyAmp,
			math.sin(t * 1.5 + 0.4) * bodyAmp * 0.6,
			math.cos(t * 0.75) * bodyAmp
		)
		if held then
			local settle = math.clamp((pos - center).Magnitude, 0, 1) * 0.9 + 0.1
			bodyPos = bodyPos:Lerp(center + Vector3.new(0, 1.6, 0), 1 - settle)
		end
		for _, item in ipairs(self.ProxyParts) do
			local part = item.Part
			if part ~= nil and part.Parent ~= nil then
				if item.Kind == "body" then
					part.CFrame = CFrame.new(bodyPos)
				else
					local idx = item.Index
					local angle = (idx / 6) * math.pi * 2
					local ringRadius = 24 - 11 * progress
					if held then
						ringRadius = if restrained then 8.5 else 11
					end
					local height = if restrained then 3.0 else 4.5
					local ringPos = pos + Vector3.new(
						math.cos(angle) * ringRadius,
						-1 + height * 0.5 + math.sin(t * 1.1 + idx) * (if restrained then 0.3 else 0.7),
						math.sin(angle) * ringRadius
					)
					local reachSide = ""
					if idx == 4 or idx == 2 then
						reachSide = "Port"
					elseif idx == 1 or idx == 5 then
						reachSide = "Starboard"
					end
					local finalPos = ringPos
					local lookTarget = ringPos + Vector3.new(-math.sin(angle), 0.6, math.cos(angle))
					if reachSide ~= "" then
						local anchor = if reachSide == "Port" then route.PortAnchor else route.StarboardAnchor
						local raised = if reachSide == "Port" then portReady else starReady
						local reach = 0
						if progress >= 0.8 then
							if raised or restrained then
								reach = 1
							elseif held then
								reach = 0.45 + 0.1 * math.sin(t * 1.4 + idx)
							else
								reach = 0.2
							end
						end
						if reach > 0 and anchor ~= nil then
							local offset = anchor - pos
							local flat = Vector3.new(offset.X, 0, offset.Z)
							local mag = flat.Magnitude
							local dir = if mag > 1e-3 then flat / mag else Vector3.new(0, 0, 1)
							local target = pos + dir * math.min(mag * 0.9, 23) + Vector3.new(
								math.sin(t * 2.0 + idx) * (if restrained then 0.25 else 0.5),
								1.4 + math.sin(t * 2.4 + idx) * 0.4,
								math.cos(t * 1.9 + idx) * (if restrained then 0.25 else 0.5)
							)
							finalPos = ringPos:Lerp(target, reach)
							lookTarget = finalPos + dir + Vector3.new(0, 0.35, 0)
						end
					end
					if restrained then
						-- Keep the whole rig inside a small radius around TrapCenter.
						local off = finalPos - center
						local flat2 = Vector3.new(off.X, 0, off.Z)
						if flat2.Magnitude > 15 then
							finalPos = center + Vector3.new(flat2.X, 0, flat2.Z).Unit * 15 + Vector3.new(0, off.Y, 0)
						end
					end
					part.CFrame = CFrame.lookAt(finalPos, lookTarget)
				end
			end
		end
	else
		-- Serpent: head at route position/center, body trailing along the corridor.
		local backVec = route.B - center
		local backFlat = Vector3.new(backVec.X, 0, backVec.Z)
		local backDir = if backFlat.Magnitude > 1e-3 then backFlat.Unit else Vector3.new(0, 0, 1)
		local perp = Vector3.new(-backDir.Z, 0, backDir.X)
		local sway = if restrained then 0.55 else 1.5
		for _, item in ipairs(self.ProxyParts) do
			local part = item.Part
			if part ~= nil and part.Parent ~= nil then
				if item.Kind == "head" then
					local headPos = pos + Vector3.new(
						perp.X * math.sin(t * 0.95) * sway,
						1.9 + math.sin(t * 1.5) * (if restrained then 0.18 else 0.45),
						perp.Z * math.sin(t * 0.95) * sway
					)
					if held then
						headPos = headPos:Lerp(center + Vector3.new(0, 1.9, 0), 0.55)
					end
					part.CFrame = CFrame.new(headPos)
				else
					local idx = item.Index
					local basePos = pos
					if progress < 0.999 then
						local sp = math.max(0, progress - idx * 0.05)
						basePos = MonsterEncounterService.EvaluateTrapRoute(route, sp) or pos
					end
					local tail = idx * 3.0 * (0.35 + 0.65 * progress)
					local amp = if restrained then 1.1 else 2.6
					local segPos = basePos + backDir * tail + perp * math.sin(idx * 0.8 + t * 1.0) * amp + Vector3.new(
						0,
						0.7 + math.sin(idx * 0.6 + t * 1.35) * (if restrained then 0.35 else 0.9),
						0
					)
					if restrained then
						local off = segPos - center
						local flat2 = Vector3.new(off.X, 0, off.Z)
						if flat2.Magnitude > 32 then
							segPos = center + flat2.Unit * 32 + Vector3.new(0, off.Y, 0)
						end
					end
					part.CFrame = CFrame.new(segPos)
				end
			end
		end
	end
end

--- Reject a trap request: counters, failure attribute, result payload.
function MonsterEncounterService:_rejectTrap(player: any, action: string, reason: string, now: number, extra: any?): (boolean, string)
	self.TrapLastFailure = reason
	self:_trapCounter("QA_TrapFailures", 1)
	self:_publishTrapState(true, true)
	local payload = self:_trapStatePayload(now)
	payload.Action = action
	payload.Success = false
	payload.Reason = reason
	payload.Message = trapMessage(reason)
	if type(extra) == "table" then
		for key, value in pairs(extra) do
			payload[key] = value
		end
	end
	self:_fireTrapResult(player, payload)
	return false, reason
end

--- Public server-authoritative trap action entry point.
-- Validates crew/session, alive character, helm seat or physical trap marker
-- (via ShipStationService:CanUseTrapAction), per-player cooldown + rate limit,
-- bait reservation/rollback, then applies the pure trap rule state machine.
-- `opts` is server-internal: { BaitItemId = string? }. Client progress/hit/
-- completion fields are never read.
function MonsterEncounterService:TrapAction(player: any, action: any, opts: any?): (boolean, string)
	local rules = self.TrapRules
	if rules == nil or self.TrapState == nil or type(rules.applyAction) ~= "function" then
		return false, "Unavailable"
	end
	if player == nil or not self:_isPlayerValid(player) then
		return false, "Unauthorized"
	end
	if type(action) ~= "string" or #action < 1 or #action > 32 then
		return false, "InvalidAction"
	end
	if rules.Actions == nil or rules.Actions[action] == nil then
		return false, "InvalidAction"
	end
	if self.Ctx.ServiceUtil == nil then
		return false, "Unavailable"
	end
	local now = self:_now()
	local sessionId = self.Ctx.ServiceUtil.getPlayerSessionId(player)
	if sessionId == nil or sessionId ~= self.SessionId then
		self:_trapCounter("QA_TrapAttempts", 1)
		return self:_rejectTrap(player, action, "NotCrew", now)
	end
	local character = player.Character
	local humanoid = character ~= nil and character:FindFirstChildOfClass("Humanoid") or nil
	if humanoid == nil or humanoid.Health <= 0 then
		self:_trapCounter("QA_TrapAttempts", 1)
		return self:_rejectTrap(player, action, "Unauthorized", now)
	end
	self:_trapCounter("QA_TrapAttempts", 1)
	-- Per-player cooldown + token-window rate limit (server clock only).
	local lastActionAt = self.TrapLastActionAt[player.UserId]
	if lastActionAt ~= nil and now - lastActionAt < (self.TrapActionCooldown or 0.15) then
		return self:_rejectTrap(player, action, "RateLimited", now)
	end
	if self.TrapRateLimiter ~= nil then
		local okLimit = self.TrapRateLimiter:Allow(player.UserId, now)
		if not okLimit then
			return self:_rejectTrap(player, action, "RateLimited", now)
		end
	end
	if lastActionAt ~= nil and now < lastActionAt then
		-- Clock reset guard: treat as fresh.
		self.TrapLastActionAt[player.UserId] = nil
	end
	-- Access: helm seat OR physical trap marker, plus per-player cooldown in
	-- ShipStationService. Never reads any client-supplied flag.
	local atHelm = false
	local nearMarker = false
	local Stations = self.Ctx.Stations
	if Stations ~= nil and type(Stations.CanUseTrapAction) == "function" then
		local okCall, canUse, accessReason, info = pcall(Stations.CanUseTrapAction, Stations, player, action)
		if not okCall then
			return self:_rejectTrap(player, action, "Unauthorized", now)
		end
		if canUse ~= true then
			local reason = if type(accessReason) == "string" and accessReason ~= "" then accessReason else "NotInRange"
			if reason == "Unauthorized" and player.Parent ~= nil then
				-- keep reason as-is
			end
			return self:_rejectTrap(player, action, reason, now)
		end
		if type(info) == "table" then
			atHelm = info.AtHelm == true
			nearMarker = info.NearTrapMarker == true
		end
	else
		-- No station service (pure tests): honour server-internal opts only.
		atHelm = type(opts) == "table" and opts.AtHelm == true
		nearMarker = type(opts) == "table" and opts.NearTrapMarker == true
		if not atHelm and not nearMarker then
			return self:_rejectTrap(player, action, "NotInRange", now)
		end
	end
	self.TrapLastActionAt[player.UserId] = now

	local state = self.TrapState
	local ctx = self:_buildTrapContext(now)
	local reservedBait: any = nil
	local emergency = false
	-- Bait flow (DeployLure only): reserve one raw fish server-side; roll back
	-- if the rule rejects; emergency lure only when no raw fish exists.
	if action == rules.Actions.DeployLure then
		local Inventory = self.Ctx.Inventory
		local requestedId = if type(opts) == "table" and type(opts.BaitItemId) == "string" and #opts.BaitItemId > 0 and #opts.BaitItemId <= 64 then opts.BaitItemId else nil
		local hasRaw = false
		if Inventory ~= nil and type(Inventory.GetRawFish) == "function" then
			local okRaw, rawList = pcall(Inventory.GetRawFish, Inventory, player)
			hasRaw = okRaw and type(rawList) == "table" and #rawList > 0
		end
		if Inventory ~= nil and type(Inventory.ReserveRawFish) == "function" and hasRaw then
			local chosenId: string? = nil
			if requestedId ~= nil then
				if type(Inventory.FindRawFish) == "function" then
					local okFind, entry = pcall(Inventory.FindRawFish, Inventory, player, requestedId)
					if okFind and entry ~= nil then
						chosenId = requestedId
					end
				end
			else
				local okRaw, rawList = pcall(Inventory.GetRawFish, Inventory, player)
				if okRaw and type(rawList) == "table" and rawList[1] ~= nil and type(rawList[1].ItemId) == "string" then
					chosenId = rawList[1].ItemId
				end
			end
			if chosenId ~= nil then
				local okRes, reserved = pcall(Inventory.ReserveRawFish, Inventory, player, chosenId)
				if okRes and type(reserved) == "table" then
					reservedBait = reserved
				end
			end
		end
		if reservedBait ~= nil then
			ctx.Bait = { ItemId = reservedBait.ItemId, Category = "RawFish" }
			ctx.EmergencyLure = false
		elseif not hasRaw then
			emergency = true
			ctx.Bait = nil
			ctx.EmergencyLure = true
		else
			-- Has raw fish but the requested bait id is invalid/missing: reject.
			ctx.Bait = nil
			ctx.EmergencyLure = false
		end
	end

	local actor = {
		UserId = player.UserId,
		IsCrew = true,
		Authorized = true,
		AtHelm = atHelm,
		NearTrapMarker = nearMarker,
	}
	local prevState = state.State
	local ok, reason, detail = rules.applyAction(state, action, actor, now, ctx)
	if not ok then
		if reservedBait ~= nil and self.Ctx.Inventory ~= nil and type(self.Ctx.Inventory.ReturnRawFish) == "function" then
			pcall(self.Ctx.Inventory.ReturnRawFish, self.Ctx.Inventory, player, reservedBait)
		end
		if prevState ~= state.State and (state.State == "Escaped" or state.State == "Failed") then
			self:_onTrapEvent(state.State, now)
		end
		return self:_rejectTrap(player, action, if type(reason) == "string" then reason else "InvalidState", now)
	end
	state.LastActionByUserId = player.UserId
	self:_trapCounter("QA_TrapSuccesses", 1)
	self.TrapLastActionAt[player.UserId] = now
	local detailInfo = if type(detail) == "table" then detail else {}
	local extra: any = {
		BaitItemId = detailInfo.BaitItemId,
		EmergencyLure = detailInfo.EmergencyLure == true,
		BothRaised = detailInfo.BothRaised == true,
		Side = detailInfo.Side,
		Restrained = detailInfo.Restrained == true,
		Released = detailInfo.Released == true,
		Operators = detailInfo.Operators,
		AwardedSpecimen = false,
		AwardedBonus = 0,
	}

	-- Action-specific side effects ------------------------------------------
	if action == rules.Actions.DeployLure then
		self.TrapRouteStartedAt = nil
		self:_audio("Monster.Trap.Lure")
		self:_publishTrapState(true, true)
	elseif action == rules.Actions.RaisePortChain or action == rules.Actions.RaiseStarboardChain then
		local side = if action == rules.Actions.RaisePortChain then "Port" else "Starboard"
		self:_audio("Monster.Trap.Chain")
		self.TrapWinchSpin = (self.TrapWinchSpin or 0) + 1.2
		if detailInfo.BothRaised == true then
			self:_audio("Monster.Trap.ChainsReady")
		end
		extra.Side = side
		self:_publishTrapState(true, true)
	elseif action == rules.Actions.WinchTensionStart then
		self:_audio("Monster.Trap.WinchStart")
		self:_publishTrapState(true, true)
	elseif action == rules.Actions.WinchTensionStop then
		self:_audio("Monster.Trap.WinchStop")
		self:_publishTrapState(true, true)
	elseif action == rules.Actions.Tension then
		self:_audio("Monster.Trap.Tension")
		if detailInfo.Restrained == true then
			self:_onTrapEvent("Restrained", now)
		end
		self:_publishTrapState(true, true)
	elseif action == rules.Actions.CollectSpecimen then
		-- One bounded specimen record/bonus per encounter, then resolve DrivenOff.
		local rewardKey = self.EncounterId or ("trap-" .. tostring(self.SpawnedCount))
		local awarded = false
		local awardBonus = 0
		if self.TrapRewarded[rewardKey] ~= true then
			self.TrapRewarded[rewardKey] = true
			local bonus = tonumber(detailInfo.SpecimenBonusMarks) or (if rules.TrapSpecimenBonusMarks ~= nil then tonumber(rules.TrapSpecimenBonusMarks) or 10 else 10)
			if self.Ctx.Progression ~= nil and type(self.Ctx.Progression.AwardTrapSpecimen) == "function" and type(self.MonsterId) == "string" then
				local crew = sessionCrew(self.Ctx, self.SessionId)
				if #crew == 0 then
					crew = { player }
				end
				for _, crewPlayer in ipairs(crew) do
					local okAw, given = pcall(self.Ctx.Progression.AwardTrapSpecimen, self.Ctx.Progression, crewPlayer, self.MonsterId, bonus)
					if okAw and type(given) == "number" then
						awarded = true
						awardBonus = math.max(awardBonus, given)
					end
				end
			end
		end
		extra.AwardedSpecimen = awarded
		extra.AwardedBonus = awardBonus
		self.TrapLastFailure = nil
		self:_audio("Monster.Trap.Specimen")
		self:_clearTrapVisuals()
		-- Resolve through the existing supported outcome; keeps rewards/schedule.
		self:_resolve("DrivenOff")
		self:_publishTrapState(true, true)
	elseif action == rules.Actions.ReleaseTrap then
		self.TrapLastFailure = "ReleasedByCrew"
		self:_audio("Monster.Trap.Release")
		self:_clearTrapVisuals()
		self.TrapHoldStartedAt = nil
		self:_publishTrapState(true, true)
	end

	-- Result payload to the acting player (flattened state snapshot).
	local payload = self:_trapStatePayload(now)
	payload.Action = action
	payload.Success = true
	payload.Reason = "Ok"
	payload.Message = trapMessage("Ok")
	for key, value in pairs(extra) do
		payload[key] = value
	end
	self:_fireTrapResult(player, payload)
	return true, "Ok"
end

function MonsterEncounterService:ResetForVoyage(sessionId: string?, seed: number?)
	self:_cleanupProxy()
	self.Active = false
	self.Phase = "Dormant"
	self.SessionId = sessionId
	self.MonsterId = nil
	self.Spec = nil
	self.Health = 0
	self.MaxHealth = 0
	self.SpawnedCount = 0
	self.ClueSent = false
	self.ClueAnalyticsLogged = false
	self.SecondReadyAt = nil
	self.LastOutcome = nil
	self.AttackCount = 0
	self.AttackIndex = 0
	self.PendingSide = nil
	self.PhaseEndsAt = 0
	self.PhaseStartedAt = 0
	self.PhaseDuration = 0
	self.NextAttackAt = 0
	self.VulnerableUntil = 0
	self.EncounterId = nil
	self.EncounterStartedAt = 0
	self.EncounterOrigin = Vector3.zero
	self.EncounterSeed = 1
	table.clear(self.LastHarpoonAt)
	table.clear(self.RewardedEncounters)
	self.TrapMonsterResolved = false
	self.TrapRouteStartedAt = nil
	self.TrapHoldStartedAt = nil
	self.TrapPartBlend = nil
	self.TrapWasHolding = false
	self.TrapLastFailure = nil
	self.TrapLastPublishedSig = nil
	self.TrapWinchSpin = 0
	self.TrapLastVisualAt = nil
	if type(self.TrapRewarded) == "table" then
		table.clear(self.TrapRewarded)
	end
	table.clear(self.TrapLastActionAt)
	if self.TrapRateLimiter ~= nil and type(self.TrapRateLimiter.Clear) == "function" then
		pcall(function()
			self.TrapRateLimiter:Clear()
		end)
	end
	if self.TrapRules ~= nil and type(self.TrapRules.resetForVoyage) == "function" then
		local now = self:_now()
		if self.TrapState == nil and type(self.TrapRules.createState) == "function" then
			local okCreate, created = pcall(self.TrapRules.createState, sessionId, now)
			if okCreate and type(created) == "table" then
				self.TrapState = created
			end
		end
		if self.TrapState ~= nil then
			local okReset, resetState = pcall(self.TrapRules.resetForVoyage, self.TrapState, sessionId, now)
			if okReset and type(resetState) == "table" then
				self.TrapState = resetState
			end
			-- Cleanup callbacks may pass nil; clear stale session bindings.
			self.TrapState.SessionId = sessionId
		end
	end
	pcall(function()
		self:_clearTrapVisuals()
	end)
	if type(self.Telemetry) == "table" then
		table.clear(self.Telemetry)
		self.Telemetry.Shots = 0
		self.Telemetry.Hits = 0
		self.Telemetry.Misses = 0
		self.Telemetry.Invalid = 0
		self.Telemetry.Glances = 0
		self.Telemetry.TrapHits = 0
		self.Telemetry.HitDistanceTotal = 0
		self.Telemetry.LastHitRange = 0
		self.Telemetry.LastShotAt = 0
		self.Telemetry.LastInvalidReason = nil
	end
	local safeSeed = math.floor(tonumber(seed) or 1)
	self.Seed = safeSeed
	self.EncounterSeed = safeSeed
	self.Rng = newRng(safeSeed)
	if self.VoyageRules ~= nil and type(self.VoyageRules.BuildEncounterPlan) == "function" then
		self.Plan = self.VoyageRules.BuildEncounterPlan(safeSeed)
	else
		self.Plan = { GuaranteedCount = 1, PlannedCount = 1, SpawnedCount = 0, FirstClueAt = 180, FirstRevealAt = 300, SecondCooldown = 120 }
	end
	self:_setAttr("TT_MonsterId", nil)
	self:_setAttr("TT_MonsterObjective", nil)
	self:_publishState(false)
	if self.TrapState ~= nil then
		pcall(function()
			self:_publishTrapState(false, true)
		end)
	end
end

function MonsterEncounterService:_sendClue()
	if self.ClueSent then
		return
	end
	self.ClueSent = true
	local now = self:_now()
	self:_enterPhase("Foreshadowing", now, 7, false)
	local root = shipRoot(self.Ctx)
	local pos = if root ~= nil then root.Position else Vector3.zero
	local variant = if MonsterEncounterRules ~= nil
		then MonsterEncounterRules.ClueVariant(nil, self.Seed, self.SpawnedCount + 1)
		else nil
	local title = if type(variant) == "table" and type(variant.Title) == "string" then variant.Title else "Something stirs beneath the waves"
	local body = if type(variant) == "table" and type(variant.Body) == "string" then variant.Body else "The water darkens near the hull."
	self:_notice(self:_augmentNotice({
		Kind = "Clue",
		Title = title,
		Body = body,
		Variant = type(variant) == "table" and variant.Id or nil,
		WorldPosition = pos,
		ExpiresAt = now + 7,
	}))
	self:_audio("Monster.Clue")
	if self.Ctx.ServiceUtil ~= nil and type(self.Ctx.ServiceUtil.incrementCounter) == "function" then
		self.Ctx.ServiceUtil.incrementCounter("QA_MonsterClues", 1)
	end
	if self.Ctx.Analytics ~= nil and type(self.Ctx.Analytics.Log) == "function" and not self.ClueAnalyticsLogged then
		self.ClueAnalyticsLogged = true
		self.Ctx.Analytics.Log(firstCrewPlayer(self.Ctx, self.SessionId), "FirstMonsterClue", self.SpawnedCount + 1)
	end
	self:_publishState(true)
end

function MonsterEncounterService:_reveal(monsterIdOverride: string?)
	local crew = crewCount(self.Ctx)
	local spec = self.Catalog
	local id = monsterIdOverride
	if id == nil then
		local index = self.SpawnedCount + 1
		if self.Catalog ~= nil and self.Catalog.Pick ~= nil then
			id = self.Catalog.Pick(self.Rng:NextInteger(1, 100000), index)
		elseif index % 2 == 1 then
			id = "Kraken"
		else
			id = "AbyssalSerpent"
		end
	end
	local monsterSpec = self.Catalog ~= nil and self.Catalog.Get(id) or nil
	if monsterSpec == nil then
		return false
	end
	self.MonsterId = id
	self.Spec = monsterSpec
	self.MaxHealth = self.Catalog.HealthFor(id, crew)
	self.Health = self.MaxHealth
	self.Active = true
	self.AttackCount = 0
	self.AttackIndex = 0
	self.SoloEncounter = crew <= 1
	local maxCycles = if MonsterEncounterRules ~= nil
		then MonsterEncounterRules.MaxAttackCycles(crew)
		else (if crew <= 1 then 3 else math.min(5, 3 + (crew - 1)))
	self.MaxAttackCycles = maxCycles
	self.PendingSide = nil
	local now = self:_now()
	self.NextAttackAt = 0
	self.VulnerableUntil = 0
	local nextIndex = self.SpawnedCount + 1
	self.EncounterSeed = (math.floor(math.abs(tonumber(self.Seed) or 1)) + nextIndex * 7919) % 2147483647
	self.EncounterId = string.format("%s-M%d", tostring(self.SessionId or "solo"), nextIndex)
	self.EncounterStartedAt = now
	self.SpawnedCount += 1
	if self.Plan ~= nil then
		self.Plan.SpawnedCount = self.SpawnedCount
	end
	self:_prepareTrapForReveal(id)
	self:_buildProxy(id)
	local root = shipRoot(self.Ctx)
	if root ~= nil then
		self.EncounterOrigin = root.Position
	end
	if self.Ctx.Voyage ~= nil then
		self.Ctx.Voyage:BeginMonsterEncounter()
	end
	local approachSeconds = if MonsterEncounterRules ~= nil then MonsterEncounterRules.ApproachSeconds else 2.5
	self:_enterPhase("Approaching", now, approachSeconds, false)
	self:_setAttr("TT_MonsterId", id)
	self:_setAttr("TT_MonsterLastOutcome", nil)
	local variant = if MonsterEncounterRules ~= nil then MonsterEncounterRules.ApproachVariant(id, self.EncounterSeed, nextIndex) else nil
	local objective = if MonsterEncounterRules ~= nil then MonsterEncounterRules.EncounterObjective(id, monsterSpec) else nil
	local baseBody = if id == "Kraken" then "It is trying to grapple the ship. Man the harpoons!" else "It circles beneath the hull. Turn the ship and ready the harpoons!"
	local revealBody = baseBody
	if type(variant) == "table" and type(variant.RevealText) == "string" then
		revealBody = variant.RevealText
		if type(objective) == "string" and objective ~= "" then
			revealBody ..= " " .. objective
		end
	end
	if type(objective) == "string" and objective ~= "" then
		self:_setAttr("TT_MonsterObjective", objective)
	end
	self:_notice(self:_augmentNotice({
		Kind = "Reveal",
		MonsterId = id,
		DisplayName = monsterSpec.DisplayName,
		KindText = monsterSpec.Kind,
		Title = monsterSpec.DisplayName .. " rises!",
		Body = revealBody,
		Objective = objective,
		Variant = type(variant) == "table" and variant.Id or nil,
		RetreatBehavior = monsterSpec.RetreatBehavior,
		Health = self.Health,
		MaxHealth = self.MaxHealth,
		ExpiresAt = now + 8,
	}))
	self:_audio(monsterSpec.AudioReveal)
	if self.Ctx.Analytics ~= nil then
		local primary = firstCrewPlayer(self.Ctx, self.SessionId)
		if type(self.Ctx.Analytics.Log) == "function" then
			self.Ctx.Analytics.Log(primary, "MajorMonsterSpawned", self.SpawnedCount)
			self.Ctx.Analytics.Log(primary, "MajorEncounterStarted", if MonsterEncounterRules ~= nil then MonsterEncounterRules.CrewBand(crew) else math.clamp(crew, 1, 4))
		end
		if self.SpawnedCount == 1 and type(self.Ctx.Analytics.LogFunnel) == "function" then
			for _, p in ipairs(sessionCrew(self.Ctx, self.SessionId)) do
				self.Ctx.Analytics.LogFunnel(p, "FirstMonsterEncounter")
			end
		end
	end
	if self.Ctx.Tutorial ~= nil then
		for _, player in ipairs(sessionCrew(self.Ctx, self.SessionId)) do
			pcall(function()
				self.Ctx.Tutorial:Show(player, "Monster")
			end)
		end
	end
	if self.Ctx.ServiceUtil ~= nil and type(self.Ctx.ServiceUtil.incrementCounter) == "function" then
		self.Ctx.ServiceUtil.incrementCounter("QA_MonstersSpawned", 1)
	end
	self:_publishState(true)
	return true
end

function MonsterEncounterService:_startAttackTelegraph(now: number)
	if self.Spec == nil then
		return
	end
	local nextAttackIndex = self.AttackCount + 1
	local telegraphSeconds = if MonsterEncounterRules ~= nil
		then MonsterEncounterRules.TelegraphDuration(self.Spec, self.SoloEncounter)
		else (tonumber(self.Spec.TelegraphSeconds) or 3.0) * (if self.SoloEncounter then 1.25 else 1.0)
	local side = if MonsterEncounterRules ~= nil
		then MonsterEncounterRules.AttackSide(self.EncounterSeed, nextAttackIndex)
		else (if self.Rng:NextNumber() < 0.5 then "PORT" else "STARBOARD")
	self.PendingSide = side
	self.AttackIndex = nextAttackIndex
	self:_enterPhase("Attacking", now, telegraphSeconds, false)
	local warning = if MonsterEncounterRules ~= nil
		then MonsterEncounterRules.TelegraphWarning(self.MonsterId, self.Spec, side, self.SoloEncounter)
		else nil
	local style = tostring(self.Spec.AttackStyle or "Grapple")
	local title = if type(warning) == "table" and type(warning.Title) == "string" then warning.Title else nil
	local body = if type(warning) == "table" and type(warning.Body) == "string" then warning.Body else nil
	if title == nil or body == nil then
		if style == "Pass" then
			title = "Serpent pass — " .. side
			body = "Turn the bow into the pass and brace for impact."
		else
			title = "Tentacle grab — " .. side
			body = "It is reaching for the " .. string.lower(side) .. " rail. Brace the hull."
		end
	end
	self:_notice(self:_augmentNotice({
		Kind = "AttackWarning",
		MonsterId = self.MonsterId,
		Side = side,
		AttackIndex = nextAttackIndex,
		AttackStyle = style,
		Title = title,
		Body = body,
		TelegraphSeconds = telegraphSeconds,
		Counterplay = type(warning) == "table" and warning.Counterplay or nil,
		Objective = type(warning) == "table" and warning.Objective or nil,
		ExpiresAt = now + telegraphSeconds,
	}))
	self:_audio(self.Spec.AudioAttack or "Monster.Attack")
	self:_publishState(true)
end

function MonsterEncounterService:_applyAttack(now: number)
	if self.Spec == nil then
		return
	end
	self.AttackCount += 1
	self.AttackIndex = self.AttackCount
	local damage = self.Ctx.ShipDamage
	local sideKey = if self.PendingSide == "STARBOARD" then "Starboard" else "Port"
	local leakZones = self.Spec.LeakZones
	local zoneId = (type(leakZones) == "table" and leakZones[sideKey]) or self.Spec.LeakZone
	if damage ~= nil then
		local dmg = if MonsterEncounterRules ~= nil
			then MonsterEncounterRules.AttackDamage(self.Spec, self.SoloEncounter)
			else (tonumber(self.Spec.AttackDamage) or 12) * (if self.SoloEncounter then 0.8 else 1.0)
		damage:TakeDamage(dmg, zoneId, self.Spec.LeakSeverity or 0.4)
	end
	local root = shipRoot(self.Ctx)
	if root ~= nil and self.Ctx.Remotes ~= nil then
		local impact = self.Ctx.Remotes.ShipHullImpact
		if impact ~= nil then
			pcall(function()
				impact:FireAllClients(root.Position, 0.7, 1.0)
			end)
		end
	end
	local vulnerableSeconds = if MonsterEncounterRules ~= nil
		then MonsterEncounterRules.CounterplaySeconds(self.Spec, self.SoloEncounter)
		else (tonumber(self.Spec.VulnerableSeconds) or 4.5) * (if self.SoloEncounter then 1.25 else 1.0)
	self:_enterPhase("VulnerableWindow", now, vulnerableSeconds, false)
	self.VulnerableUntil = self.PhaseEndsAt
	local vulnNotice = if MonsterEncounterRules ~= nil then MonsterEncounterRules.VulnerableNotice(self.MonsterId, self.Spec, self.SoloEncounter) else nil
	self:_notice(self:_augmentNotice({
		Kind = "Vulnerable",
		MonsterId = self.MonsterId,
		Title = if type(vulnNotice) == "table" and type(vulnNotice.Title) == "string" then vulnNotice.Title else "Weak point exposed!",
		Body = if type(vulnNotice) == "table" and type(vulnNotice.Body) == "string" then vulnNotice.Body
			elseif self.MonsterId == "Kraken" and (self.Spec.AttackStyle or "Grapple") == "Grapple"
				then "The tentacle is braced on the rail — harpoon it now."
				else "The serpent surfaces — fire the harpoons now.",
		Objective = type(vulnNotice) == "table" and vulnNotice.Objective or nil,
		CounterplaySeconds = vulnerableSeconds,
		Health = self.Health,
		MaxHealth = self.MaxHealth,
		ExpiresAt = now + vulnerableSeconds,
	}))
	self:_publishState(true)
end

function MonsterEncounterService:_stationOrigin(stationId: string): Vector3?
	local Stations = self.Ctx.Stations
	if Stations ~= nil and type(Stations.GetStationMarker) == "function" then
		local ok, marker = pcall(Stations.GetStationMarker, Stations, stationId)
		if ok and marker ~= nil and marker.Position ~= nil then
			return marker.Position
		end
	end
	local markers = self.Ctx.StationMarkers
	if type(markers) == "table" and markers[stationId] ~= nil then
		local entry = markers[stationId]
		if typeof(entry) == "Vector3" then
			return entry
		end
		if type(entry) == "table" and typeof(entry.Position) == "Vector3" then
			return entry.Position
		end
	end
	local root = shipRoot(self.Ctx)
	if root == nil then
		return nil
	end
	local offset = STATION_OFFSETS[stationId] or Vector3.new(0, 5, 0)
	if root.CFrame ~= nil then
		local ok, worldPos = pcall(function()
			return root.CFrame:PointToWorldSpace(offset)
		end)
		if ok and typeof(worldPos) == "Vector3" then
			return worldPos
		end
	end
	return root.Position + offset
end

function MonsterEncounterService:_isLineBlocked(origin: Vector3, target: Vector3, distance: number): boolean
	local hook = self.Ctx.IsLineBlocked
	if type(hook) == "function" then
		local ok, blocked = pcall(hook, origin, target, distance)
		return ok and blocked == true
	end
	if Workspace == nil then
		return false
	end
	local ok, blocked = pcall(function()
		local params = RaycastParams.new()
		params.FilterType = Enum.RaycastFilterType.Exclude
		local ignore = {}
		local ship = Workspace:FindFirstChild("ExistingShip")
		if ship ~= nil then
			table.insert(ignore, ship)
		end
		local monsterFolder = Workspace:FindFirstChild("MonsterEncounter")
		if monsterFolder ~= nil then
			table.insert(ignore, monsterFolder)
		end
		local visualFolder = Workspace:FindFirstChild("TT_MonsterVisual")
		if visualFolder ~= nil then
			table.insert(ignore, visualFolder)
		end
		local greybox = Workspace:FindFirstChild("TT_Greybox")
		if greybox ~= nil then
			table.insert(ignore, greybox)
		end
		params.FilterDescendantsInstances = ignore
		local dir = target - origin
		local length = dir.Magnitude
		if length < 1e-3 then
			return false
		end
		local hit = Workspace:Raycast(origin, dir, params)
		return hit ~= nil and hit.Distance < length - 0.5
	end)
	return ok and blocked == true
end

function MonsterEncounterService:_resolveTrapShot(player: any, origin: Vector3, aimDir: Vector3, maxRange: number, now: number): any
	local rules = self.Ctx.BrokenFleetTrapRules
	if rules ~= nil and type(rules.ResolveShot) == "function" then
		local ok, result = pcall(rules.ResolveShot, rules, {
			Origin = origin,
			Direction = aimDir,
			MaxRange = maxRange,
			Now = now,
			Player = player,
			MonsterId = self.MonsterId,
			Phase = self.Phase,
		})
		if ok and type(result) == "table" and result.Hit == true then
			local pos = result.Position
			if typeof(pos) ~= "Vector3" then
				pos = result.Point
			end
			local dist = tonumber(result.Distance)
			if typeof(pos) ~= "Vector3" then
				pos = origin + aimDir * math.min(maxRange, dist or 20)
			end
			if dist == nil then
				dist = (pos - origin).Magnitude
			end
			return {
				TrapId = tostring(result.TrapId or "Trap"),
				Position = pos,
				Distance = dist,
				Damage = tonumber(result.Damage) or 0,
				Message = result.Message,
				Rules = rules,
			}
		end
		if ok and result ~= nil then
			return nil
		end
	end
	local targets = {}
	if type(self.Ctx.TrapTargets) == "table" then
		for _, t in ipairs(self.Ctx.TrapTargets) do
			table.insert(targets, t)
		end
	end
	if type(self.Ctx.GetTrapTargets) == "function" then
		local ok, list = pcall(self.Ctx.GetTrapTargets, self.Ctx)
		if ok and type(list) == "table" then
			for _, t in ipairs(list) do
				table.insert(targets, t)
			end
		end
	end
	if #targets == 0 and Workspace ~= nil then
		local folder = Workspace:FindFirstChild("BrokenFleetTraps")
		if folder ~= nil then
			for _, child in ipairs(folder:GetDescendants()) do
				if child:IsA("BasePart") and child:GetAttribute("TrapId") ~= nil and child:GetAttribute("TrapArmed") ~= false then
					table.insert(targets, {
						Position = child.Position,
						Radius = tonumber(child:GetAttribute("TrapRadius")) or 5,
						Damage = tonumber(child:GetAttribute("TrapDamage")) or 0,
						TrapId = tostring(child:GetAttribute("TrapId")),
						Part = child,
					})
				end
			end
		end
	end
	local cosMax = math.cos(tonumber(self.HarpoonMaxAngle) or MonsterEncounterService.DefaultHarpoonMaxAngle)
	local best, bestT = nil, math.huge
	for _, t in ipairs(targets) do
		if type(t) == "table" and t.Armed ~= false then
			local pos = t.Position
			if typeof(pos) ~= "Vector3" and t.Part ~= nil then
				pos = t.Part.Position
			end
			if typeof(pos) == "Vector3" then
				local toTrap = pos - origin
				local dist = toTrap.Magnitude
				if dist > 1e-4 and dist <= maxRange then
					local cosAngle = (toTrap / dist):Dot(aimDir)
					if cosAngle >= cosMax then
						local hitT = MonsterEncounterService.SegmentSphere(origin, aimDir, maxRange, pos, tonumber(t.Radius) or 5)
						if hitT ~= nil and hitT < bestT then
							bestT = hitT
							best = t
						end
					end
				end
			end
		end
	end
	if best ~= nil then
		return {
			TrapId = tostring(best.TrapId or "Trap"),
			Position = origin + aimDir * bestT,
			Distance = bestT,
			Damage = tonumber(best.Damage) or 0,
			Message = best.Message,
			Target = best,
			Rules = nil,
		}
	end
	return nil
end

function MonsterEncounterService:_applyMonsterDamage(baseDamage: number, applyWinch: boolean?): number
	local damage = math.max(0, tonumber(baseDamage) or 0)
	if applyWinch then
		local root = shipRoot(self.Ctx)
		if root ~= nil then
			local winchLevel = math.clamp(math.floor(tonumber(root:GetAttribute("Refit_WinchLevel")) or 0), 0, 3)
			damage *= 1 + winchLevel * 0.1
		end
	end
	if damage > 0 then
		self.Health = math.max(0, self.Health - damage)
	end
	self:_setAttr("TT_MonsterHealth", self.Health)
	return damage
end

function MonsterEncounterService:_fireResult(player: any, payload: any)
	if player ~= nil and self.Ctx.Remotes ~= nil and self.Ctx.Remotes.HarpoonResult ~= nil then
		pcall(function()
			self.Ctx.Remotes.HarpoonResult:FireClient(player, payload)
		end)
	end
end

function MonsterEncounterService:_broadcastResult(payload: any)
	for _, p in ipairs(sessionCrew(self.Ctx, self.SessionId)) do
		self:_fireResult(p, payload)
	end
end

function MonsterEncounterService:_rejectHarpoon(player: any, message: string, kind: string?, reason: string?): (boolean, string)
	if kind ~= nil then
		self:_recordTelemetry(kind, player, nil, reason or message)
	end
	self:_fireResult(player, {
		Success = false,
		Event = if kind == "glance" then "Deflect" else "Miss",
		Message = message,
		MonsterId = self.MonsterId,
		EncounterId = self.EncounterId,
	})
	return false, message
end

function MonsterEncounterService:_triggerTrap(player: any, trap: any, origin: Vector3, aimDir: Vector3, stationId: string, now: number): (boolean, string)
	local damage = math.max(0, tonumber(trap.Damage) or 0)
	local rules = trap.Rules
	if rules ~= nil then
		if damage <= 0 then
			damage = math.max(0, tonumber(rules.Damage) or 0)
		end
		if type(rules.OnTrigger) == "function" then
			local ok, override = pcall(rules.OnTrigger, rules, {
				Player = player,
				TrapId = trap.TrapId,
				Origin = origin,
				Position = trap.Position,
				Damage = damage,
				MonsterId = self.MonsterId,
				Now = now,
			})
			if ok and type(override) == "number" then
				damage = math.max(0, override)
			end
		end
	end
	local target = trap.Target
	if target ~= nil then
		if type(target.OnTrigger) == "function" then
			pcall(target.OnTrigger, target, player, damage)
		end
		target.Armed = false
		if target.Part ~= nil then
			pcall(function()
				target.Part:SetAttribute("TrapArmed", false)
			end)
		end
	end
	self.LastHarpoonAt[player.UserId] = now
	local hitPoint = trap.Position or (origin + aimDir * (tonumber(trap.Distance) or 10))
	local shotId = string.format("%s-T%d", tostring(self.EncounterId or "enc"), math.floor(now * 1000))
	self:_recordTelemetry("shot", player, trap.Distance)
	self:_recordTelemetry("trap", player, trap.Distance)
	local applied = 0
	if damage > 0 then
		applied = self:_applyMonsterDamage(damage, false)
		self:_recordTelemetry("hit", player, trap.Distance)
	end
	self:_spawnHarpoonTether(origin, hitPoint, "Trap", shotId, now, 0.24)
	local message = trap.Message or ("Environmental trap triggered (" .. tostring(trap.TrapId) .. ").")
	self:_broadcastResult({
		Success = true,
		Event = "TrapHit",
		HitKind = "Trap",
		TrapId = trap.TrapId,
		Damage = applied,
		Health = self.Health,
		MaxHealth = self.MaxHealth,
		MonsterId = self.MonsterId,
		EncounterId = self.EncounterId,
		Range = trap.Distance,
		HitPosition = hitPoint,
		From = origin,
		Recoil = { StationId = stationId, ShotId = shotId, Strength = 0.6, Direction = aimDir, At = now },
		Tether = { From = origin, To = hitPoint, Until = now + 0.24, ShotId = shotId, Kind = "Trap" },
		Message = message,
	})
	if applied > 0 and self.Health <= 0 then
		self:_resolve("Defeated")
	end
	return true, message
end

function MonsterEncounterService:_resolve(outcome: string)
	if not self.Active then
		return
	end
	local now = self:_now()
	local monsterId = self.MonsterId
	local encounterId = self.EncounterId
	self.Active = false
	self.LastOutcome = outcome
	self.VulnerableUntil = 0
	self.TrapMonsterResolved = true
	self.TrapHoldStartedAt = nil
	if self.TrapState ~= nil and self.TrapRules ~= nil and type(self.TrapRules.tick) == "function" then
		pcall(function()
			self:_stepTrap(now, { MonsterResolved = true, EncounterEnded = false })
		end)
	end
	pcall(function()
		self:_clearTrapVisuals()
	end)
	local retreatSeconds = if MonsterEncounterRules ~= nil
		then MonsterEncounterRules.RetreatDuration(self.Spec)
		else ((self.Spec ~= nil and tonumber(self.Spec.RetreatSeconds)) or 4.0)
	self:_enterPhase("Resolved", now, retreatSeconds, false)
	self:_setAttr("TT_MonsterLastOutcome", outcome)
	self:_setAttr("TT_MonsterHealth", math.max(0, self.Health))
	if self.Ctx.Voyage ~= nil then
		self.Ctx.Voyage:ResolveMonsterEncounter()
	end
	local spec = self.Spec
	local rewardKey = encounterId or ("encounter-" .. tostring(self.SpawnedCount))
	if self.RewardedEncounters[rewardKey] ~= true then
		self.RewardedEncounters[rewardKey] = true
		local crew = sessionCrew(self.Ctx, self.SessionId)
		for _, player in ipairs(crew) do
			if self.Ctx.Progression ~= nil and monsterId ~= nil then
				pcall(function()
					self.Ctx.Progression:AwardMonsterOutcome(player, monsterId, outcome, spec and spec.Rewards and spec.Rewards[outcome])
				end)
			end
		end
	end
	local outcomeCopy = if MonsterEncounterRules ~= nil then MonsterEncounterRules.OutcomeCopy(monsterId, spec, outcome) else nil
	local resolvedNotice = self:_augmentNotice({
		Kind = "Resolved",
		MonsterId = monsterId,
		Outcome = outcome,
		Title = if type(outcomeCopy) == "table" and type(outcomeCopy.Title) == "string" then outcomeCopy.Title
			elseif outcome == "Defeated" then "Monster defeated!"
			elseif outcome == "DrivenOff" then "Monster driven off!"
			else "You escaped the monster",
		Body = if type(outcomeCopy) == "table" and type(outcomeCopy.Body) == "string" then outcomeCopy.Body
			elseif spec ~= nil then spec.DisplayName .. " — " .. outcome
			else tostring(outcome),
		Objective = if MonsterEncounterRules ~= nil then MonsterEncounterRules.EncounterObjective(monsterId, spec) else nil,
		ExpiresAt = now + 8,
	})
	for _, player in ipairs(sessionCrew(self.Ctx, self.SessionId)) do
		if self:_isPlayerValid(player) and self.Ctx.Remotes ~= nil and self.Ctx.Remotes.MonsterNotice ~= nil then
			pcall(function()
				self.Ctx.Remotes.MonsterNotice:FireClient(player, resolvedNotice)
			end)
		end
	end
	if self.Ctx.Analytics ~= nil and type(self.Ctx.Analytics.Log) == "function" then
		local primary = firstCrewPlayer(self.Ctx, self.SessionId)
		self.Ctx.Analytics.Log(primary, "MajorMonsterResolved", 1)
		local code = if AnalyticsSchema ~= nil and type(AnalyticsSchema.OutcomeCode) == "function"
			then AnalyticsSchema.OutcomeCode(outcome)
			else (if outcome == "Defeated" then 1 elseif outcome == "DrivenOff" then 2 else 3)
		self.Ctx.Analytics.Log(primary, "MajorEncounterOutcome", code)
	end
	if self.Ctx.ServiceUtil ~= nil then
		if type(self.Ctx.ServiceUtil.incrementCounter) == "function" then
			self.Ctx.ServiceUtil.incrementCounter("QA_MonstersResolved", 1)
		end
		if type(self.Ctx.ServiceUtil.setDebugAttribute) == "function" then
			self.Ctx.ServiceUtil.setDebugAttribute("MonsterLastOutcome", outcome)
		end
	end
	if self.Spec ~= nil then
		self:_audio("Monster.Retreat")
	end
	schedule(2.0, function()
		if not self.Active and self.EncounterId == encounterId then
			self:_cleanupProxy()
			if self.Phase == "Resolved" then
				self:_enterPhase("Cooldown", self:_now(), 0, false)
			end
		end
	end)
	local plan = self.Plan
	if plan ~= nil and self.SpawnedCount < (plan.PlannedCount or 1) then
		local elapsed = if self.Ctx.Voyage ~= nil and type(self.Ctx.Voyage.GetElapsed) == "function" then self.Ctx.Voyage:GetElapsed() else 0
		self.SecondReadyAt = elapsed + (tonumber(plan.SecondCooldown) or 120)
	end
	self:_publishState(true)
end

function MonsterEncounterService:FireHarpoon(player: Player, stationId: string, aim: any?): (boolean, string)
	if player == nil or not self:_isPlayerValid(player) or self.Ctx.ServiceUtil == nil then
		return false, "Unavailable."
	end
	local sessionId = self.Ctx.ServiceUtil.getPlayerSessionId(player)
	if sessionId == nil or sessionId ~= self.SessionId then
		return false, "Not in this voyage."
	end
	if type(stationId) ~= "string" or MonsterEncounterService.HarpoonStations[stationId] ~= true then
		return false, "Use a harpoon launcher or the helm."
	end
	if self.Ctx.Stations ~= nil and type(self.Ctx.Stations.IsNearStation) == "function" then
		local ok, near = pcall(self.Ctx.Stations.IsNearStation, self.Ctx.Stations, player, stationId)
		if not ok or near ~= true then
			return false, if stationId == "Helm" then "Too far from the helm." else "Too far from the harpoon launcher."
		end
	end
	local char = player.Character
	local humanoid = char and char:FindFirstChildOfClass("Humanoid")
	if humanoid == nil or humanoid.Health <= 0 then
		return false, "You cannot fire the harpoon right now."
	end
	if not self.Active or self.Spec == nil then
		return self:_rejectHarpoon(player, "No weak point exposed.", "invalid", "inactive")
	end
	local now = self:_now()
	local cooldown = tonumber(self.Spec.HarpoonCooldown) or 1.0
	if now - (self.LastHarpoonAt[player.UserId] or -math.huge) < cooldown then
		return self:_rejectHarpoon(player, "Harpoon reloading.", "invalid", "cooldown")
	end
	local origin = self:_stationOrigin(stationId)
	if origin == nil then
		return self:_rejectHarpoon(player, "Launcher unavailable.", "invalid", "origin")
	end
	local maxRange = tonumber(self.HarpoonMaxRange) or MonsterEncounterService.DefaultHarpoonRange
	local maxAngle = tonumber(self.HarpoonMaxAngle) or MonsterEncounterService.DefaultHarpoonMaxAngle
	local explicitAim: Vector3? = nil
	if aim ~= nil then
		explicitAim = MonsterEncounterService.ExtractAimDirection(aim)
		if explicitAim == nil then
			return self:_rejectHarpoon(player, "Invalid aim.", "invalid", "aim")
		end
	end
	-- Optional environmental trap route (absent-safe; only when hooks/markers exist).
	if explicitAim ~= nil then
		local trap = self:_resolveTrapShot(player, origin, explicitAim, maxRange, now)
		if trap ~= nil then
			return self:_triggerTrap(player, trap, origin, explicitAim, stationId, now)
		end
	end
	local hitboxes = self:GetHitboxes(now)
	if #hitboxes == 0 then
		return self:_rejectHarpoon(player, "No target.", "invalid", "target")
	end
	local weakpoint = nil
	for _, box in ipairs(hitboxes) do
		if box.Kind == "weakpoint" then
			weakpoint = box
			break
		end
	end
	local reference = weakpoint or hitboxes[1]
	local toRef = reference.Center - origin
	local refDist = toRef.Magnitude
	local refUnit = if refDist > 1e-4 then toRef / refDist else Vector3.new(0, 0, -1)
	if refDist - (tonumber(reference.Radius) or 0) > maxRange then
		return self:_rejectHarpoon(player, "Out of range.", "invalid", "range")
	end
	local aimDir: Vector3
	if explicitAim ~= nil then
		aimDir = explicitAim
		local aimAngle = math.acos(math.clamp(refUnit:Dot(aimDir), -1, 1))
		if aimAngle > maxAngle then
			return self:_rejectHarpoon(player, "Not aimed at the weak point.", "invalid", "angle")
		end
	else
		aimDir = refUnit
	end
	-- Shot is launched: cooldown starts now, server side.
	self.LastHarpoonAt[player.UserId] = now
	self:_recordTelemetry("shot", player, refDist)
	local shotId = string.format("%s-%d", tostring(self.EncounterId or "enc"), math.floor(now * 1000))
	local weakHit, weakT = nil, nil
	for _, box in ipairs(hitboxes) do
		if box.Kind == "weakpoint" then
			local t = MonsterEncounterService.SegmentSphere(origin, aimDir, maxRange, box.Center, tonumber(box.Radius) or 1)
			if t ~= nil and (weakT == nil or t < weakT) then
				weakHit = box
				weakT = t
			end
		end
	end
	local bodyHit, bodyT = nil, nil
	for _, box in ipairs(hitboxes) do
		if box.Kind ~= "weakpoint" then
			local t = MonsterEncounterService.SegmentSphere(origin, aimDir, maxRange, box.Center, tonumber(box.Radius) or 1)
			if t ~= nil and (bodyT == nil or t < bodyT) then
				bodyHit = box
				bodyT = t
			end
		end
	end
	local hitKind, hitDist = nil, nil
	if weakHit ~= nil and (bodyT == nil or weakT <= bodyT + 0.5) then
		hitKind, hitDist = "WeakPoint", weakT
	elseif bodyHit ~= nil then
		hitKind, hitDist = "Body", bodyT
	end
	if hitKind == nil or hitDist == nil then
		self:_recordTelemetry("miss", player, refDist)
		self:_fireResult(player, {
			Success = false,
			Event = "Miss",
			Message = "Harpoon missed.",
			MonsterId = self.MonsterId,
			EncounterId = self.EncounterId,
			Range = refDist,
		})
		return false, "Harpoon missed."
	end
	local hitPoint = origin + aimDir * hitDist
	if self:_isLineBlocked(origin, hitPoint, hitDist) then
		self:_recordTelemetry("miss", player, hitDist)
		self:_fireResult(player, {
			Success = false,
			Event = "Blocked",
			Message = "Line of sight blocked.",
			MonsterId = self.MonsterId,
			EncounterId = self.EncounterId,
			Range = hitDist,
		})
		return false, "Line of sight blocked."
	end
	local vulnerable = self.Phase == "VulnerableWindow"
	if not vulnerable or hitKind ~= "WeakPoint" then
		-- Outside the vulnerable window, or body-only: glance/deflect with no damage.
		self:_recordTelemetry("glance", player, hitDist)
		local message = if not vulnerable
			then "The hide deflects the harpoon — wait for the weak point."
			else "The harpoon glances off the armored hide."
		self:_spawnHarpoonTether(origin, hitPoint, "Deflect", shotId, now, 0.16)
		self:_fireResult(player, {
			Success = false,
			Event = "Deflect",
			Glance = true,
			HitKind = hitKind,
			Damage = 0,
			Health = self.Health,
			MaxHealth = self.MaxHealth,
			MonsterId = self.MonsterId,
			EncounterId = self.EncounterId,
			Range = hitDist,
			HitPosition = hitPoint,
			Message = message,
		})
		return false, message
	end
	-- Vulnerable weak-point hit: damage is derived and applied only on the server.
	local baseDamage = tonumber(self.Spec.HarpoonDamage) or 24
	local damage = self:_applyMonsterDamage(baseDamage, true)
	self:_recordTelemetry("hit", player, hitDist)
	self:_spawnHarpoonTether(origin, hitPoint, "WeakPoint", shotId, now, 0.28)
	local payload = {
		Success = true,
		Event = "HarpoonHit",
		HitKind = "WeakPoint",
		Damage = damage,
		Health = self.Health,
		MaxHealth = self.MaxHealth,
		MonsterId = self.MonsterId,
		EncounterId = self.EncounterId,
		Range = hitDist,
		HitPosition = hitPoint,
		From = origin,
		Recoil = {
			StationId = stationId,
			ShotId = shotId,
			Strength = 1.0,
			Direction = aimDir,
			At = now,
		},
		Tether = {
			From = origin,
			To = hitPoint,
			Until = now + 0.28,
			ShotId = shotId,
			Kind = "WeakPoint",
		},
		Message = string.format("Harpoon hit! %d/%d", math.floor(self.Health + 0.5), math.floor(self.MaxHealth + 0.5)),
	}
	self:_broadcastResult(payload)
	if self.Health <= 0 then
		self:_resolve("Defeated")
	else
		-- Brief vulnerability extension reward so a crew can chain hits.
		self.VulnerableUntil = math.max(self.VulnerableUntil, self:_now() + 0.35)
		self.PhaseEndsAt = self.VulnerableUntil
		self.PhaseDuration = math.max(self.PhaseDuration, self.VulnerableUntil - self.PhaseStartedAt)
		self:_publishState(false)
	end
	return true, string.format("Harpoon hit (%d damage).", math.floor(damage + 0.5))
end

function MonsterEncounterService:_stepEncounter(now: number)
	local root = shipRoot(self.Ctx)
	local phaseVoyage = self.Ctx.Voyage ~= nil and self.Ctx.Voyage.Phase or "AwaitingValidatedPlayers"
	if not self.Active then
		-- Schedule clue / first reveal / second reveal.
		local plan = self.Plan
		if plan == nil or self.SessionId == nil then
			return
		end
		local elapsed = if self.Ctx.Voyage ~= nil then self.Ctx.Voyage:GetElapsed() else 0
		local inOpenVoyage = phaseVoyage == "ActiveVoyage"
		if inOpenVoyage and not self.ClueSent and self.SpawnedCount == 0 and elapsed >= (tonumber(plan.FirstClueAt) or 180) then
			self:_sendClue()
		end
		local canSpawnFirst = self.SpawnedCount == 0 and (elapsed >= (tonumber(plan.FirstRevealAt) or 300) or phaseVoyage == "ReturningToTunnel")
		local canSpawnSecond = self.SpawnedCount > 0
			and self.SpawnedCount < (tonumber(plan.PlannedCount) or 1)
			and self.SpawnedCount < 2
			and self.SecondReadyAt ~= nil
			and elapsed >= self.SecondReadyAt
		if (canSpawnFirst or canSpawnSecond) and (phaseVoyage == "ActiveVoyage" or phaseVoyage == "ReturningToTunnel") then
			self:_reveal()
		end
		return
	end

	local phase = self.Phase
	local spec = self.Spec
	if spec == nil then
		return
	end
	-- While the Broken Fleet trap holds the monster, freeze the normal attack
	-- cycle/damage and shift phase timers forward by the held duration on exit.
	local trapHolding = self:_isTrapHolding()
	if trapHolding then
		if self.TrapHoldStartedAt == nil then
			self.TrapHoldStartedAt = now
		end
	elseif self.TrapHoldStartedAt ~= nil then
		local heldDelta = math.max(0, now - self.TrapHoldStartedAt)
		if (self.PhaseEndsAt or 0) > 0 then
			self.PhaseEndsAt += heldDelta
		end
		if (self.PhaseStartedAt or 0) > 0 then
			self.PhaseStartedAt += heldDelta
		end
		if (self.VulnerableUntil or 0) > 0 then
			self.VulnerableUntil += heldDelta
		end
		self.TrapHoldStartedAt = nil
	end
	if not trapHolding then
		if phase == "Approaching" then
			if now >= self.PhaseEndsAt then
				self:_startAttackTelegraph(now)
			end
		elseif phase == "Attacking" then
			if now >= self.PhaseEndsAt then
				self:_applyAttack(now)
			end
		elseif phase == "VulnerableWindow" then
			if now >= self.PhaseEndsAt then
				self:_enterPhase("Attacking", now, 0, false)
				if self.AttackCount >= self.MaxAttackCycles then
					self:_resolve("DrivenOff")
					return
				end
				local approachSeconds = if MonsterEncounterRules ~= nil
					then MonsterEncounterRules.ApproachDuration(spec)
					else math.max(2.0, (tonumber(spec.AttackInterval) or 8.0) - (tonumber(spec.TelegraphSeconds) or 3.0))
				self:_enterPhase("Approaching", now, approachSeconds, true)
			end
		end
	end

	-- Escape checks: ship sailed far away or encounter timed out without resolution.
	if root ~= nil then
		local distance = Vector3.new(root.Position.X - self.EncounterOrigin.X, 0, root.Position.Z - self.EncounterOrigin.Z).Magnitude
		if distance >= (tonumber(spec.EscapeDistance) or 260) then
			self:_resolve("Escaped")
			return
		end
		if now - self.EncounterStartedAt >= (tonumber(spec.EscapeAfterSeconds) or 120) and self.Health > 0 then
			self:_resolve("Escaped")
			return
		end
	end

	-- Keep the encounter in the MonsterEncounter phase.
	if self.Ctx.Voyage ~= nil and self.Ctx.Voyage.Phase == "ActiveVoyage" then
		self.Ctx.Voyage:BeginMonsterEncounter()
	end
end

function MonsterEncounterService:Step(dt: number)
	local now = self:_now()
	local phaseVoyage = self.Ctx.Voyage ~= nil and self.Ctx.Voyage.Phase or "AwaitingValidatedPlayers"
	-- Trap state ticks every 0.1 s regardless of encounter state so lure
	-- expiry, cooldown/availability and aborted cleanups always run.
	pcall(function()
		self:_stepTrap(now)
	end)
	local terminalPhase = phaseVoyage == "Aborted" or phaseVoyage == "Closed" or phaseVoyage == "Debrief" or phaseVoyage == "RescuedAfterShipLoss"
	if terminalPhase then
		if self.Active then
			self:_cleanupProxy()
			self.Active = false
			self.VulnerableUntil = 0
			self:_enterPhase("Dormant", now, 0, false)
		end
		if self.TrapState ~= nil and self.TrapRules ~= nil and type(self.TrapRules.tick) == "function" and self:_isTrapHolding() then
			pcall(function()
				self:_stepTrap(now, { Aborted = true })
			end)
		end
		pcall(function()
			self:_clearTrapVisuals()
		end)
		return
	end
	pcall(function()
		self:_stepEncounter(now)
	end)
	if #self.ProxyParts > 0 and (self.Active or self:_isTrapHolding()) then
		pcall(function()
			self:_updateProxyVisual(now)
		end)
	end
end

function MonsterEncounterService:ForceClue(): boolean
	self:_sendClue()
	return true
end

function MonsterEncounterService:ForceRevealNow(monsterIdOverride: string?): boolean
	if self.Active then
		return false
	end
	if self.Plan == nil then
		self:ResetForVoyage(self.Ctx.Voyage and self.Ctx.Voyage.SessionId or "qa", math.floor(os.clock() * 1000))
	end
	if self.Plan ~= nil and self.SpawnedCount == 0 then
		self.Plan.PlannedCount = math.max(1, tonumber(self.Plan.PlannedCount) or 1)
		self.Plan.FirstRevealAt = 0
	end
	return self:_reveal(monsterIdOverride)
end

function MonsterEncounterService:HasPendingGuaranteedAppearance(): boolean
	if self.Active then
		return false
	end
	if self.Plan == nil or self.SessionId == nil then
		return false
	end
	return self.SpawnedCount == 0 and (tonumber(self.Plan.GuaranteedCount) or 1) >= 1
end

function MonsterEncounterService:ForceGuaranteedAppearance(): boolean
	if not self:HasPendingGuaranteedAppearance() then
		return false
	end
	return self:_reveal()
end

function MonsterEncounterService:ForceResolve(outcome: string?): boolean
	local chosen = outcome or "DrivenOff"
	if chosen ~= "Defeated" and chosen ~= "DrivenOff" and chosen ~= "Escaped" then
		chosen = "DrivenOff"
	end
	if not self.Active then
		return false
	end
	self:_resolve(chosen)
	return true
end

function MonsterEncounterService:Start()
	if self.Connection ~= nil then
		return
	end
	local accum = 0
	self.Connection = RunService.Heartbeat:Connect(function(dt)
		accum += math.clamp(dt, 0, 0.5)
		if accum < 0.1 then
			return
		end
		local step = accum
		accum = 0
		self:Step(step)
	end)
	if self.Ctx.Remotes ~= nil and self.Ctx.Remotes.HarpoonRequest ~= nil then
		local harpoonRate = setmetatable({}, { __mode = "k" })
		self.Ctx.Remotes.HarpoonRequest.OnServerEvent:Connect(function(player, stationId, aim)
			-- Receiver-side sanity rate limit before any station/aim/encounter work,
			-- including rejected shots while no weak point is exposed.
			local nowClock = os.clock()
			local lastAt = harpoonRate[player]
			if lastAt ~= nil and nowClock - lastAt < 0.08 then
				return
			end
			harpoonRate[player] = nowClock
			if type(stationId) ~= "string" or #stationId < 1 or #stationId > 48 then
				return
			end
			if MonsterEncounterService.HarpoonStations[stationId] ~= true then
				return
			end
			-- Runtime-validate the optional aim argument before any use; only a
			-- bounded direction Vector3 or {X,Y,Z} table is accepted, and every
			-- other field (Hit/Damage/etc.) is discarded server-side.
			if aim ~= nil then
				local aimType = typeof(aim)
				if aimType == "Vector3" then
					if not isFiniteNumber(aim.X) or not isFiniteNumber(aim.Y) or not isFiniteNumber(aim.Z) then
						return
					end
					if aim.Magnitude > 1e4 then
						return
					end
				elseif aimType == "table" then
					if type(aim.X) ~= "number" or type(aim.Y) ~= "number" or type(aim.Z) ~= "number" then
						return
					end
					if not isFiniteNumber(aim.X) or not isFiniteNumber(aim.Y) or not isFiniteNumber(aim.Z) then
						return
					end
					if math.sqrt(aim.X * aim.X + aim.Y * aim.Y + aim.Z * aim.Z) > 1e4 then
						return
					end
				else
					return
				end
			end
			pcall(function()
				self:FireHarpoon(player, stationId, aim)
			end)
		end)
	end
	if self.Ctx.Remotes ~= nil and self.Ctx.Remotes.BrokenFleetTrapRequest ~= nil then
		self.TrapRequestConnection = self.Ctx.Remotes.BrokenFleetTrapRequest.OnServerEvent:Connect(function(player, action, payload)
			if type(action) ~= "string" or #action < 1 or #action > 32 then
				return
			end
			-- Validate the optional payload envelope; only a bounded BaitItemId
			-- string is read. Client progress/hit/completion fields are ignored.
			local opts: any = nil
			if payload ~= nil then
				if type(payload) ~= "table" then
					return
				end
				local baitId = payload.BaitItemId
				if baitId ~= nil then
					if type(baitId) ~= "string" or #baitId < 1 or #baitId > 64 then
						return
					end
					opts = { BaitItemId = baitId }
				end
			end
			pcall(function()
				self:TrapAction(player, action, opts)
			end)
		end)
	end
end

function MonsterEncounterService:RemovePlayer(player: Player)
	self.LastHarpoonAt[player.UserId] = nil
	if self.TrapLastActionAt ~= nil then
		self.TrapLastActionAt[player.UserId] = nil
	end
	if self.TrapRateLimiter ~= nil and type(self.TrapRateLimiter.Remove) == "function" then
		pcall(function()
			self.TrapRateLimiter:Remove(player.UserId)
		end)
	end
	local st = self.TrapState
	if st ~= nil and type(st.WinchOperators) == "table" then
		local key = tostring(player.UserId)
		local removed = false
		if st.WinchOperators[key] ~= nil then
			st.WinchOperators[key] = nil
			removed = true
		end
		if st.WinchOperators[player.UserId] ~= nil then
			st.WinchOperators[player.UserId] = nil
			removed = true
		end
		if removed then
			self:_trapCounter("QA_TrapDisconnectCleanup", 1)
			self:_setAttr("TrapDisconnectCleanup", true)
			pcall(function()
				self:_publishTrapState(true, true)
			end)
		end
	end
end

function MonsterEncounterService:Stop()
	self:_cleanupProxy()
	self.Active = false
	if self.TrapRequestConnection ~= nil then
		pcall(function()
			self.TrapRequestConnection:Disconnect()
		end)
		self.TrapRequestConnection = nil
	end
	pcall(function()
		self:_clearTrapVisuals()
	end)
	if self.TrapLurePart ~= nil then
		pcall(function()
			self.TrapLurePart:Destroy()
		end)
		self.TrapLurePart = nil
		self.TrapLureLight = nil
	end
	if self.TrapState ~= nil and self.TrapRules ~= nil and type(self.TrapRules.resetForVoyage) == "function" then
		local okReset, resetState = pcall(self.TrapRules.resetForVoyage, self.TrapState, nil, self:_now())
		if okReset and type(resetState) == "table" then
			self.TrapState = resetState
		end
		self.TrapState.SessionId = nil
	end
	if self.Connection ~= nil then
		pcall(function()
			self.Connection:Disconnect()
		end)
		self.Connection = nil
	end
end

return MonsterEncounterService
