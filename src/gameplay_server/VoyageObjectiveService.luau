--!strict
--[[
VoyageObjectiveService - server-owned voyage objective state machine. Pure
state machine core over VoyageObjectiveCatalog + VoyagePacingConfig; Roblox
services are only lazily touched for time, crew lookup and remote fan-out.
Authority rules: clients never send objective ids, rewards, progress amounts
or completion; every transition is validated here against session membership,
state, expiry, cooldowns, intensity budget and the reward-key allowlist.

Public API (Part 24.1):
  ResetForVoyage(sessionId, voyageSeed)
  GetSnapshot(sessionId?)
  OfferObjective(objectiveId, context)
  AcceptObjective(player, objectiveInstanceId)
  RecordProgress(sessionId, objectiveInstanceId, progressKey, amount, actor, context?)
  CompleteObjective(sessionId, objectiveInstanceId, completionContext)
  FailObjective(sessionId, objectiveInstanceId, reason)
  SendSnapshot(player)
  RemovePlayer(player)
  Stop()
Plus orchestration helpers: ChooseObjective, ExpireDue, FailActiveForVoyageEnd,
SetWaypoint, GetObjectiveRules, GetRewardLedger, FlushPendingRewards.
]]

local Workspace: any = nil
pcall(function()
	Workspace = game:GetService("Workspace")
end)

local VoyageObjectiveService = {}
VoyageObjectiveService.__index = VoyageObjectiveService

VoyageObjectiveService.MaxTrackedInstances = 12
VoyageObjectiveService.MaxContributors = 8
VoyageObjectiveService.MaxTerminalReasonLength = 64
VoyageObjectiveService.MaxRefIdLength = 96
VoyageObjectiveService.MaxRoutedAwardKeys = 512

-- Per-objective progress key whitelist and completion rules. Progress only
-- moves through these keys via server world-event hooks.
local OBJECTIVE_RULES = {
	InvestigateDistressSignal = {
		CompletionRule = "ReachSignalAndRecoverEvidence",
		Keys = {
			SignalApproach = { Target = 1, MaxStep = 1 },
			EvidenceRecovered = { Target = 1, MaxStep = 1 },
		},
	},
	WreckEvidence = {
		CompletionRule = "RecoverDistinctWreckEvidence",
		Keys = {
			EvidenceFound = { Target = 3, MaxStep = 1 },
		},
	},
	ReefSurvey = {
		CompletionRule = "SurveyReefMarkers",
		Keys = {
			ReefSighted = { Target = 1, MaxStep = 1 },
			ReefSurveyed = { Target = 1, MaxStep = 1 },
		},
	},
	UnusualCatch = {
		CompletionRule = "LandUnusualCatch",
		Keys = {
			RareCatch = { Target = 1, MaxStep = 1 },
		},
	},
	MonsterTrail = {
		CompletionRule = "TrackMonsterClues",
		Keys = {
			WakeClue = { Target = 1, MaxStep = 1 },
			ShadowConfirmed = { Target = 1, MaxStep = 1 },
		},
	},
	StormCrossing = {
		CompletionRule = "ClearStormRoute",
		Keys = {
			PassageCleared = { Target = 1, MaxStep = 1 },
		},
	},
	RecoverDriftingCargo = {
		CompletionRule = "RecoverDriftingCargo",
		Keys = {
			CargoRecovered = { Target = 1, MaxStep = 1 },
		},
	},
}

for _, rule in pairs(OBJECTIVE_RULES) do
	table.freeze(rule.Keys)
	for _, keyRule in pairs(rule.Keys) do
		table.freeze(keyRule)
	end
	table.freeze(rule)
end

VoyageObjectiveService.Rules = table.freeze(OBJECTIVE_RULES)

local ACTIVE_STATES = { Offered = true, Active = true }
local TERMINAL_STATES = { Completed = true, Expired = true, Failed = true }

local function isFiniteNumber(value: any): boolean
	return type(value) == "number" and value == value and value ~= math.huge and value ~= -math.huge
end

local function isFiniteInteger(value: any): boolean
	return isFiniteNumber(value) and value == math.floor(value)
end

local function isPositiveUserId(value: any): boolean
	return isFiniteInteger(value) and value > 0
end

local function isNonEmptyString(value: any, maxLength: number?): boolean
	if type(value) ~= "string" or #value < 1 then
		return false
	end
	if maxLength ~= nil and #value > maxLength then
		return false
	end
	return true
end

local function sanitizeReason(value: any, fallback: string): string
	if type(value) ~= "string" then
		return fallback
	end
	local trimmed = string.match(value, "^%s*(.-)%s*$")
	if trimmed == nil or trimmed == "" then
		return fallback
	end
	trimmed = string.gsub(trimmed, "[%c]", " ")
	if #trimmed > VoyageObjectiveService.MaxTerminalReasonLength then
		trimmed = string.sub(trimmed, 1, VoyageObjectiveService.MaxTerminalReasonLength)
	end
	return trimmed
end

local function normalizePosition(position: any): { X: number, Y: number, Z: number }?
	if type(position) ~= "table" and typeof ~= nil and typeof(position) == "Vector3" then
		position = { X = position.X, Y = position.Y, Z = position.Z }
	end
	if type(position) ~= "table" then
		return nil
	end
	local x, y, z = tonumber(position.X), tonumber(position.Y), tonumber(position.Z)
	if not isFiniteNumber(x) or not isFiniteNumber(y) or not isFiniteNumber(z) then
		return nil
	end
	return { X = x, Y = y, Z = z }
end

local function deriveSeed(baseSeed: number, counter: number, extra: any): number
	local state = (math.floor(math.abs(tonumber(baseSeed) or 0)) % 2147483646) + 1
	local text = tostring(counter or 0) .. ":" .. tostring(extra or "")
	for index = 1, #text do
		state = (state * 48271 + string.byte(text, index)) % 2147483647
	end
	for _ = 1, 3 do
		state = (state * 48271) % 2147483647
	end
	if state <= 0 then
		state = 1
	end
	return state
end

local function serverNow(): number
	if Workspace ~= nil then
		local ok, value = pcall(function()
			return Workspace:GetServerTimeNow()
		end)
		if ok and isFiniteNumber(value) then
			return value
		end
	end
	return os.clock()
end

local function copyTable(source: any): any
	if type(source) ~= "table" then
		return source
	end
	local out = {}
	for key, value in pairs(source) do
		if type(value) == "table" then
			out[key] = copyTable(value)
		else
			out[key] = value
		end
	end
	return out
end

function VoyageObjectiveService.new(ctx: any?)
	local self = setmetatable({}, VoyageObjectiveService)
	self.Ctx = if type(ctx) == "table" then ctx else {}
	self.Catalog = self.Ctx.VoyageObjectiveCatalog
	self.Pacing = self.Ctx.VoyagePacingConfig or self.Ctx.VoyagePacing
	if self.Catalog == nil and self.Ctx.ServiceUtil ~= nil and type(self.Ctx.ServiceUtil.requireShared) == "function" then
		local ok, catalog = pcall(self.Ctx.ServiceUtil.requireShared, "VoyageObjectiveCatalog")
		if ok then
			self.Catalog = catalog
		end
	end
	if self.Pacing == nil and self.Ctx.ServiceUtil ~= nil and type(self.Ctx.ServiceUtil.requireShared) == "function" then
		local ok, pacing = pcall(self.Ctx.ServiceUtil.requireShared, "VoyagePacingConfig")
		if ok then
			self.Pacing = pacing
		end
	end
	self.SessionId = nil
	self.VoyageSeed = 0
	self.Revision = 0
	self.OfferCounter = 0
	self.NextInstanceNumber = 0
	self.Instances = {}
	self.ById = {}
	self.PrimaryInstanceId = nil
	self.LastClosedAt = {}
	self.LastOfferAt = {}
	self.RewardLedger = {}
	self.RoutedAwardKeys = {}
	self.RoutedAwardOrder = {}
	self.PendingRewards = {}
	self.RemovedPlayers = {}
	self.RequestConnection = nil
	self.Started = false
	return self
end

function VoyageObjectiveService:_configOk(): boolean
	return type(self.Catalog) == "table" and type(self.Pacing) == "table"
end

function VoyageObjectiveService:_now(now: any): number
	if isFiniteNumber(now) then
		return now
	end
	local clock = self.Ctx.Now
	if type(clock) == "function" then
		local ok, value = pcall(clock)
		if ok and isFiniteNumber(value) then
			return value
		end
	end
	return serverNow()
end

function VoyageObjectiveService:_bumpRevision(): number
	self.Revision = ((self.Revision or 0) + 1) % 4294967296
	return self.Revision
end

function VoyageObjectiveService:GetSessionId(): string?
	return self.SessionId
end

function VoyageObjectiveService:GetRules(objectiveId: any): any?
	if type(objectiveId) ~= "string" then
		return nil
	end
	return OBJECTIVE_RULES[objectiveId]
end

function VoyageObjectiveService:_targetFor(objectiveId: string): number
	local rule = OBJECTIVE_RULES[objectiveId]
	if rule == nil then
		return 1
	end
	local total = 0
	for _, keyRule in pairs(rule.Keys) do
		total += keyRule.Target
	end
	return math.max(1, total)
end

function VoyageObjectiveService:_crewSize(): number
	local explicit = self.Ctx.CrewSize
	if isFiniteNumber(explicit) then
		return math.clamp(math.floor(explicit), 1, 4)
	end
	if type(self.Ctx.GetCrewSize) == "function" then
		local ok, value = pcall(self.Ctx.GetCrewSize)
		if ok and isFiniteNumber(value) then
			return math.clamp(math.floor(value), 1, 4)
		end
	end
	local serviceUtil = self.Ctx.ServiceUtil
	if serviceUtil ~= nil then
		local crew = {}
		if type(serviceUtil.getCrewPlayersInSession) == "function" and self.SessionId ~= nil then
			local ok, players = pcall(serviceUtil.getCrewPlayersInSession, self.SessionId)
			if ok and type(players) == "table" then
				crew = players
			end
		elseif type(serviceUtil.countCrewPlayers) == "function" then
			local ok, count = pcall(serviceUtil.countCrewPlayers)
			if ok and isFiniteNumber(count) then
				return math.clamp(math.floor(count), 1, 4)
			end
		end
		if #crew > 0 then
			return math.clamp(#crew, 1, 4)
		end
	end
	return 1
end

function VoyageObjectiveService:_hullFraction(): number
	if isFiniteNumber(self.Ctx.HullFraction) then
		return math.clamp(self.Ctx.HullFraction, 0, 1)
	end
	if type(self.Ctx.GetHullFraction) == "function" then
		local ok, value = pcall(self.Ctx.GetHullFraction)
		if ok and isFiniteNumber(value) then
			return math.clamp(value, 0, 1)
		end
	end
	local damage = self.Ctx.ShipDamage
	if damage ~= nil then
		if type(damage.GetHullFraction) == "function" then
			local ok, value = pcall(damage.GetHullFraction, damage)
			if ok and isFiniteNumber(value) then
				return math.clamp(value, 0, 1)
			end
		end
		local state = damage.State
		if type(state) == "table" and isFiniteNumber(state.HullHealth) then
			return math.clamp(state.HullHealth / 100, 0, 1)
		end
	end
	local root = self.Ctx.ServiceUtil ~= nil and type(self.Ctx.ServiceUtil.getShipRoot) == "function"
		and self.Ctx.ServiceUtil.getShipRoot()
		or nil
	if root ~= nil and type(root.GetAttribute) == "function" then
		local ok, hull = pcall(function()
			return root:GetAttribute("ShipHullHealth")
		end)
		if ok and isFiniteNumber(hull) then
			return math.clamp(hull / 100, 0, 1)
		end
	end
	return 1
end

local function readActorField(actor: any, key: string): any
	if actor == nil then
		return nil
	end
	local ok, value = pcall(function()
		return actor[key]
	end)
	if ok then
		return value
	end
	return nil
end

local function readActorAttribute(actor: any, name: string): any
	if actor == nil then
		return nil
	end
	local fn = readActorField(actor, "GetAttribute")
	if type(fn) == "function" then
		local ok, value = pcall(fn, actor, name)
		if ok then
			return value
		end
	end
	return readActorField(actor, name)
end

function VoyageObjectiveService:_resolveActor(actor: any): (any?, string?)
	if actor == nil then
		return { System = true }, nil
	end
	if type(actor) == "table" and actor.System == true then
		return { System = true }, nil
	end
	-- Accept real Roblox Player/Instance userdata (Player.UserId/DisplayName) as
	-- well as plain table fixtures from Lune tests.
	local userId = tonumber(readActorField(actor, "UserId"))
	if not isPositiveUserId(userId) then
		return nil, "InvalidActor"
	end
	local serviceUtil = self.Ctx.ServiceUtil
	local sessionId: string? = nil
	if serviceUtil ~= nil and type(serviceUtil.getPlayerSessionId) == "function" then
		local ok, value = pcall(serviceUtil.getPlayerSessionId, actor)
		if ok and type(value) == "string" then
			sessionId = value
		end
	end
	if sessionId == nil then
		local attr = readActorAttribute(actor, "VoyageSessionId")
		if type(attr) == "string" and attr ~= "" then
			sessionId = attr
		end
	end
	if sessionId == nil and type(actor) == "table" and type(actor.SessionId) == "string" then
		sessionId = actor.SessionId
	end
	if sessionId == nil or sessionId ~= self.SessionId then
		return nil, "WrongSession"
	end
	if serviceUtil ~= nil and type(serviceUtil.getCrewPlayersInSession) == "function" and self.SessionId ~= nil then
		local ok, crew = pcall(serviceUtil.getCrewPlayersInSession, self.SessionId)
		if ok and type(crew) == "table" then
			local found = false
			for _, member in ipairs(crew) do
				local memberId = tonumber(readActorField(member, "UserId"))
				if member == actor or (memberId ~= nil and memberId == userId) then
					found = true
					break
				end
			end
			if not found then
				return nil, "NotInCrew"
			end
		end
	end
	local displayName = readActorField(actor, "DisplayName")
	if type(displayName) ~= "string" or #displayName == 0 then
		displayName = readActorField(actor, "Name")
	end
	displayName = if type(displayName) == "string" and #displayName > 0
		then string.sub(displayName, 1, 32)
		else "Crew " .. tostring(userId)
	return { UserId = userId, DisplayName = displayName, SessionId = sessionId }, nil
end

function VoyageObjectiveService:_activeSummary()
	local count = 0
	local intensity = 0
	local duplicate = {}
	for _, instance in ipairs(self.Instances) do
		if ACTIVE_STATES[instance.State] == true then
			count += 1
			duplicate[instance.ObjectiveId] = true
			intensity += tonumber(instance.Intensity) or 0
		end
	end
	return count, intensity, duplicate
end

function VoyageObjectiveService:_checkOffer(objectiveId: any, context: any, now: number): (boolean, string?, any)
	if not self:_configOk() then
		return false, "ConfigurationMissing", nil
	end
	if not self.Catalog.IsValidObjectiveId(objectiveId) then
		return false, "UnknownObjective", nil
	end
	local definition = self.Catalog.Get(objectiveId)
	if definition == nil then
		return false, "UnknownObjective", nil
	end
	local phase = context.Phase or "ActiveVoyage"
	if self.Pacing.CanSpawnInPhase(phase) ~= true then
		return false, "PhaseNotAllowed", nil
	end
	local rank = if isFiniteInteger(context.Rank) and context.Rank >= 1 then context.Rank else 1
	local minRank = tonumber(definition.MinRank) or 1
	if rank < minRank then
		return false, "RankTooLow", nil
	end
	local pacingEntry = self.Pacing.GetObjectivePacing(objectiveId)
	if pacingEntry == nil then
		return false, "NoPacing", nil
	end
	local activeCount, activeIntensity, duplicate = self:_activeSummary()
	if duplicate[objectiveId] == true then
		return false, "AlreadyOffered", nil
	end
	if context.Primary == true then
		local primary = self.PrimaryInstanceId ~= nil and self.ById[self.PrimaryInstanceId] or nil
		if primary ~= nil and ACTIVE_STATES[primary.State] == true then
			return false, "PrimaryAlreadyActive", nil
		end
	end
	local crewSize = self.Pacing.SanitizeCrewSize(context.CrewSize or self:_crewSize())
	local hullFraction = self.Pacing.SanitizeHullFraction(context.HullFraction or self:_hullFraction())
	local offerOk, _offerReason = self.Pacing.CanOffer({
		Phase = phase,
		ActiveCount = activeCount,
		ActiveIntensity = activeIntensity,
		CrewSize = crewSize,
		HullFraction = hullFraction,
	})
	if not offerOk then
		if activeCount >= self.Pacing.MaxConcurrentOffers then
			return false, "ConcurrentLimit", nil
		end
		if phase ~= "ActiveVoyage" then
			return false, "PhaseNotAllowed", nil
		end
		return false, "IntensityBudget", nil
	end
	local budget = self.Pacing.EffectiveIntensityBudget(crewSize, hullFraction)
	if activeIntensity + (tonumber(pacingEntry.Intensity) or 0) > budget + 1e-9 then
		return false, "IntensityBudget", nil
	end
	local lastClosedAt = self.LastClosedAt[objectiveId]
	if lastClosedAt ~= nil then
		local cooldown = self.Pacing.EffectiveCooldownFor(objectiveId, crewSize, hullFraction)
			or pacingEntry.CooldownSeconds
			or 1
		if now < lastClosedAt + cooldown then
			return false, "Cooldown", nil
		end
	end
	return true, nil, {
		Definition = definition,
		Pacing = pacingEntry,
		CrewSize = crewSize,
		HullFraction = hullFraction,
	}
end

-- Deterministic selection from VoyagePacingConfig. Same voyage seed + same
-- state + same beat index always picks the same eligible objective.
function VoyageObjectiveService:ChooseObjective(context: any): (string?, string?)
	if not self:_configOk() then
		return nil, "ConfigurationMissing"
	end
	if self.SessionId == nil then
		return nil, "NoSession"
	end
	local options = if type(context) == "table" then context else {}
	local now = self:_now(options.Now)
	local requested = if type(options.ObjectiveIds) == "table" then options.ObjectiveIds else self.Catalog.Order
	local candidates = {}
	local seen = {}
	for _, objectiveId in ipairs(requested) do
		if type(objectiveId) == "string" and not seen[objectiveId] then
			seen[objectiveId] = true
			if self.Catalog.IsValidObjectiveId(objectiveId) and self.Pacing.GetObjectivePacing(objectiveId) ~= nil then
				table.insert(candidates, objectiveId)
			end
		end
	end
	if #candidates == 0 then
		return nil, "NoCandidates"
	end
	local beatIndex = if isFiniteInteger(options.BeatIndex) then options.BeatIndex else self.OfferCounter
	local rng = self.Pacing.CreateRng(deriveSeed(self.VoyageSeed, self.OfferCounter, beatIndex))
	local offset = rng:NextInteger(0, #candidates - 1)
	for step = 0, #candidates - 1 do
		local index = ((offset + step) % #candidates) + 1
		local objectiveId = candidates[index]
		local ok = self:_checkOffer(objectiveId, options, now)
		if ok then
			return objectiveId, nil
		end
	end
	return nil, "NoEligibleObjective"
end

function VoyageObjectiveService:_sanitizeWaypoint(waypoint: any): any?
	if waypoint == nil then
		return nil
	end
	if type(waypoint) ~= "table" then
		return nil
	end
	local position = normalizePosition(waypoint.Position)
	if position == nil then
		return nil
	end
	local radius = tonumber(waypoint.Radius)
	if not isFiniteNumber(radius) or radius <= 0 or radius > 2000 then
		radius = 60
	end
	return {
		POIId = if type(waypoint.POIId) == "string" and #waypoint.POIId <= 32 then waypoint.POIId else nil,
		WaypointKey = if type(waypoint.WaypointKey) == "string" and #waypoint.WaypointKey <= 48
			then waypoint.WaypointKey
			else nil,
		EventId = if type(waypoint.EventId) == "string" and #waypoint.EventId <= 64 then waypoint.EventId else nil,
		Position = position,
		Radius = radius,
	}
end

function VoyageObjectiveService:_cloneInstance(instance: any, includeInternal: boolean?): any
	local progressByKey = {}
	for key, value in pairs(instance.ProgressByKey) do
		progressByKey[key] = value
	end
	local progressKeys = {}
	for key, rule in pairs(instance.ProgressKeys) do
		progressKeys[key] = { Target = rule.Target, MaxStep = rule.MaxStep }
	end
	local contributors = {}
	for userId, entry in pairs(instance.Contributors) do
		local totals = {}
		for key, value in pairs(entry.Contributions) do
			totals[key] = value
		end
		contributors[userId] = {
			UserId = entry.UserId,
			DisplayName = entry.DisplayName,
			Total = entry.Total,
			LastAt = entry.LastAt,
			Contributions = totals,
		}
	end
	local missingKeys = {}
	for key, rule in pairs(instance.ProgressKeys) do
		local current = instance.ProgressByKey[key] or 0
		if current < rule.Target then
			table.insert(missingKeys, key)
		end
	end
	table.sort(missingKeys)
	local out = {
		ObjectiveInstanceId = instance.ObjectiveInstanceId,
		ObjectiveId = instance.ObjectiveId,
		SessionId = instance.SessionId,
		VariantSeed = instance.VariantSeed,
		State = instance.State,
		Category = instance.Category,
		DisplayName = instance.DisplayName,
		Description = instance.Description,
		VisualCue = instance.VisualCue,
		CompletionRule = instance.CompletionRule,
		Primary = instance.Primary == true,
		StartedAt = instance.StartedAt,
		ExpiresAt = instance.ExpiresAt,
		AcceptedAt = instance.AcceptedAt,
		CompletedAt = instance.CompletedAt,
		ClosedAt = instance.ClosedAt,
		DurationSeconds = instance.DurationSeconds,
		Intensity = instance.Intensity,
		Revision = instance.Revision,
		Progress = instance.Progress,
		Target = instance.Target,
		ProgressByKey = progressByKey,
		ProgressKeys = progressKeys,
		MissingKeys = missingKeys,
		Contributors = contributors,
		RewardClaimed = instance.RewardClaimed == true,
		TerminalReason = instance.TerminalReason,
		Waypoint = if instance.Waypoint ~= nil then copyTable(instance.Waypoint) else nil,
	}
	if includeInternal == true then
		out.SeenRefs = copyTable(instance.SeenRefs)
	end
	return out
end

function VoyageObjectiveService:_sortedInstances(): { any }
	local out = {}
	for _, instance in ipairs(self.Instances) do
		table.insert(out, instance)
	end
	table.sort(out, function(a, b)
		if a.StartedAt ~= b.StartedAt then
			return a.StartedAt < b.StartedAt
		end
		return a.ObjectiveInstanceId < b.ObjectiveInstanceId
	end)
	return out
end

function VoyageObjectiveService:GetSnapshot(sessionId: string?): any?
	if sessionId ~= nil then
		if type(sessionId) ~= "string" or sessionId ~= self.SessionId then
			return nil
		end
	end
	local objectives = {}
	for _, instance in ipairs(self:_sortedInstances()) do
		table.insert(objectives, self:_cloneInstance(instance, false))
	end
	local activeCount, activeIntensity = self:_activeSummary()
	local maxOffers = if self:_configOk() then self.Pacing.MaxConcurrentOffers else 0
	return {
		SessionId = self.SessionId,
		Revision = self.Revision,
		PrimaryInstanceId = self.PrimaryInstanceId,
		ActiveCount = activeCount,
		ActiveIntensity = activeIntensity,
		MaxConcurrentOffers = maxOffers,
		Objectives = objectives,
	}
end

function VoyageObjectiveService:GetObjective(instanceId: any): any?
	if type(instanceId) ~= "string" then
		return nil
	end
	local instance = self.ById[instanceId]
	if instance == nil then
		return nil
	end
	return self:_cloneInstance(instance, false)
end

function VoyageObjectiveService:_crewPlayers(): { any }
	local serviceUtil = self.Ctx.ServiceUtil
	if serviceUtil ~= nil and type(serviceUtil.getCrewPlayersInSession) == "function" and self.SessionId ~= nil then
		local ok, players = pcall(serviceUtil.getCrewPlayersInSession, self.SessionId)
		if ok and type(players) == "table" then
			return players
		end
	end
	if type(self.Ctx.GetCrewPlayers) == "function" then
		local ok, players = pcall(self.Ctx.GetCrewPlayers, self.SessionId)
		if ok and type(players) == "table" then
			return players
		end
	end
	return {}
end

function VoyageObjectiveService:_notifyListeners(event: string, instance: any, extra: any?): ()
	local callback = self.Ctx.OnObjectiveChanged or self.OnObjectiveChanged
	if type(callback) == "function" then
		pcall(callback, event, if instance ~= nil then self:_cloneInstance(instance, false) else nil, extra)
	end
end

function VoyageObjectiveService:_notice(kind: string, instance: any, title: string?, body: string?, extra: any?): ()
	local remotes = self.Ctx.Remotes
	if remotes == nil or remotes.SeaEventNotice == nil then
		return
	end
	local payload: any = {
		Kind = kind,
		Title = title or instance.DisplayName,
		Body = body or instance.Description,
		ObjectiveId = instance.ObjectiveId,
		ObjectiveInstanceId = instance.ObjectiveInstanceId,
		SessionId = instance.SessionId,
		State = instance.State,
		Progress = instance.Progress,
		Target = instance.Target,
		ExpiresAt = instance.ExpiresAt,
		VisualCue = instance.VisualCue,
	}
	if type(extra) == "table" then
		for key, value in pairs(extra) do
			if payload[key] == nil then
				payload[key] = value
			end
		end
	end
	for _, player in ipairs(self:_crewPlayers()) do
		pcall(function()
			remotes.SeaEventNotice:FireClient(player, payload)
		end)
	end
end

function VoyageObjectiveService:_broadcastState(): ()
	local remotes = self.Ctx.Remotes
	if remotes == nil or remotes.VoyageObjectiveState == nil then
		return
	end
	local snapshot = self:GetSnapshot()
	if snapshot == nil then
		return
	end
	for _, player in ipairs(self:_crewPlayers()) do
		pcall(function()
			remotes.VoyageObjectiveState:FireClient(player, snapshot)
		end)
	end
end

function VoyageObjectiveService:_pruneInstances(): ()
	if #self.Instances <= VoyageObjectiveService.MaxTrackedInstances then
		return
	end
	local kept = {}
	local excess = #self.Instances - VoyageObjectiveService.MaxTrackedInstances
	for _, instance in ipairs(self:_sortedInstances()) do
		if excess > 0 and TERMINAL_STATES[instance.State] == true then
			self.ById[instance.ObjectiveInstanceId] = nil
			excess -= 1
		else
			table.insert(kept, instance)
		end
	end
	self.Instances = kept
end

function VoyageObjectiveService:ResetForVoyage(sessionId: string, voyageSeed: number?): boolean
	if not self:_configOk() then
		return false
	end
	if type(sessionId) ~= "string" or #sessionId < 1 or #sessionId > 64 then
		return false
	end
	table.clear(self.Instances)
	table.clear(self.ById)
	table.clear(self.LastClosedAt)
	table.clear(self.LastOfferAt)
	table.clear(self.RewardLedger)
	table.clear(self.PendingRewards)
	table.clear(self.RemovedPlayers)
	self.SessionId = sessionId
	self.VoyageSeed = if isFiniteNumber(voyageSeed) then math.floor(voyageSeed) else 0
	self.Revision = 0
	self.OfferCounter = 0
	self.NextInstanceNumber = 0
	self.PrimaryInstanceId = nil
	self:_bumpRevision()
	if self.Ctx.CleanupRegistry ~= nil and type(self.Ctx.CleanupRegistry.Register) == "function" then
		local capturedSession = sessionId
		pcall(function()
			self.Ctx.CleanupRegistry:Register(sessionId, "Objectives", function()
				if self.SessionId == capturedSession then
					self:FailActiveForVoyageEnd("SessionEnded")
					self:ClearSession()
				end
			end)
		end)
	end
	self:_notifyListeners("Reset", nil, { SessionId = sessionId, VoyageSeed = self.VoyageSeed })
	self:_broadcastState()
	return true
end

function VoyageObjectiveService:ClearSession(): ()
	table.clear(self.Instances)
	table.clear(self.ById)
	table.clear(self.PendingRewards)
	self.SessionId = nil
	self.PrimaryInstanceId = nil
	self:_bumpRevision()
	self:_notifyListeners("Cleared", nil, nil)
	self:_broadcastState()
end

function VoyageObjectiveService:_deriveVariantSeed(objectiveId: string): number
	return deriveSeed(self.VoyageSeed, self.OfferCounter, objectiveId)
end

function VoyageObjectiveService:OfferObjective(objectiveId: string, context: any): (boolean, any)
	if self.SessionId == nil then
		return false, "NoSession"
	end
	local options = if type(context) == "table" then context else {}
	local now = self:_now(options.Now)
	local ok, reason, meta = self:_checkOffer(objectiveId, options, now)
	if not ok then
		return false, reason or "OfferBlocked"
	end
	local definition = meta.Definition
	local pacingEntry = meta.Pacing
	local rule = OBJECTIVE_RULES[objectiveId]
	if rule == nil then
		return false, "NoObjectiveRules"
	end
	self.OfferCounter += 1
	self.NextInstanceNumber += 1
	self.LastOfferAt[objectiveId] = now
	local variantSeed = self:_deriveVariantSeed(objectiveId)
	local rng = self.Pacing.CreateRng(variantSeed)
	local duration = self.Pacing.RollWindowSeconds(rng, objectiveId)
	if not isFiniteInteger(duration) or duration < 1 then
		duration = math.floor(pacingEntry.MinWindowSeconds or 60)
	end
	local target = self:_targetFor(objectiveId)
	local progressKeys = {}
	for key, keyRule in pairs(rule.Keys) do
		progressKeys[key] = { Target = keyRule.Target, MaxStep = keyRule.MaxStep }
	end
	local instanceId = string.format("OBJ-%d-%d", self.NextInstanceNumber, variantSeed)
	local autoAccept = self.Ctx.AutoAcceptObjectives == true
	local instance = {
		ObjectiveInstanceId = instanceId,
		ObjectiveId = objectiveId,
		SessionId = self.SessionId,
		VariantSeed = variantSeed,
		State = if autoAccept then "Active" else "Offered",
		Category = definition.Category,
		DisplayName = definition.DisplayName,
		Description = definition.Description,
		VisualCue = definition.VisualCue,
		CompletionRule = rule.CompletionRule,
		Primary = options.Primary == true,
		StartedAt = now,
		ExpiresAt = now + duration,
		AcceptedAt = if autoAccept then now else nil,
		CompletedAt = nil,
		ClosedAt = nil,
		DurationSeconds = duration,
		Intensity = tonumber(pacingEntry.Intensity) or 0,
		Revision = 1,
		Progress = 0,
		Target = target,
		ProgressByKey = {},
		ProgressKeys = progressKeys,
		SeenRefs = {},
		Contributors = {},
		RewardClaimed = false,
		TerminalReason = nil,
		Waypoint = self:_sanitizeWaypoint(options.Waypoint),
	}
	table.insert(self.Instances, instance)
	self.ById[instanceId] = instance
	if instance.Primary then
		self.PrimaryInstanceId = instanceId
	end
	self:_pruneInstances()
	self:_bumpRevision()
	self:_notifyListeners("Offered", instance, nil)
	self:_notice("ObjectiveOffered", instance, definition.DisplayName, definition.Description)
	self:_broadcastState()
	return true, self:_cloneInstance(instance, false)
end

function VoyageObjectiveService:SetWaypoint(sessionId: string, objectiveInstanceId: string, waypoint: any): (boolean, any)
	if sessionId ~= self.SessionId or self.SessionId == nil then
		return false, "WrongSession"
	end
	local instance = if type(objectiveInstanceId) == "string" then self.ById[objectiveInstanceId] else nil
	if instance == nil then
		return false, "UnknownObjectiveInstance"
	end
	if TERMINAL_STATES[instance.State] == true then
		return false, "AlreadyTerminal"
	end
	local sanitized = self:_sanitizeWaypoint(waypoint)
	if sanitized == nil then
		return false, "InvalidWaypoint"
	end
	instance.Waypoint = sanitized
	instance.Revision += 1
	self:_bumpRevision()
	self:_notifyListeners("WaypointUpdated", instance, nil)
	self:_broadcastState()
	return true, self:_cloneInstance(instance, false)
end

function VoyageObjectiveService:AcceptObjective(player: any, objectiveInstanceId: any): (boolean, any)
	if self.SessionId == nil then
		return false, "NoSession"
	end
	if not isNonEmptyString(objectiveInstanceId, 64) then
		return false, "UnknownObjectiveInstance"
	end
	local instance = self.ById[objectiveInstanceId]
	if instance == nil or instance.SessionId ~= self.SessionId then
		return false, "UnknownObjectiveInstance"
	end
	local actor, actorReason = self:_resolveActor(player)
	if actor == nil then
		return false, actorReason or "NotInCrew"
	end
	if actor.System == true then
		return false, "PlayerRequired"
	end
	if instance.State == "Active" then
		return false, "AlreadyActive"
	end
	if instance.State ~= "Offered" then
		return false, "NotOffered"
	end
	local now = self:_now(nil)
	if now >= instance.ExpiresAt then
		self:_expireInstance(instance, now)
		self:_broadcastState()
		return false, "Expired"
	end
	if not self.Catalog.CanTransition(instance.State, "Active") then
		return false, "InvalidTransition"
	end
	instance.State = "Active"
	instance.AcceptedAt = now
	instance.Revision += 1
	self:_bumpRevision()
	self:_notifyListeners("Accepted", instance, { Actor = actor.UserId })
	self:_notice("ObjectiveAccepted", instance, instance.DisplayName, "Objective accepted by the crew.")
	self:_broadcastState()
	return true, self:_cloneInstance(instance, false)
end

function VoyageObjectiveService:_addContributor(instance: any, actor: any, progressKey: string, amount: number, now: number): ()
	if actor == nil or actor.System == true or actor.UserId == nil then
		return
	end
	local userId = actor.UserId
	local contributor = instance.Contributors[userId]
	if contributor == nil then
		local count = 0
		for _ in pairs(instance.Contributors) do
			count += 1
		end
		if count >= VoyageObjectiveService.MaxContributors then
			return
		end
		contributor = {
			UserId = userId,
			DisplayName = actor.DisplayName or ("Crew " .. tostring(userId)),
			Contributions = {},
			Total = 0,
			LastAt = now,
		}
		instance.Contributors[userId] = contributor
	end
	contributor.Contributions[progressKey] = (contributor.Contributions[progressKey] or 0) + amount
	contributor.Total += amount
	contributor.LastAt = now
end

function VoyageObjectiveService:RecordProgress(sessionId: string, objectiveInstanceId: string, progressKey: any, amount: any, actor: any, context: any): (boolean, any)
	if sessionId ~= self.SessionId or self.SessionId == nil then
		return false, "WrongSession"
	end
	if not isNonEmptyString(objectiveInstanceId, 64) then
		return false, "UnknownObjectiveInstance"
	end
	local instance = self.ById[objectiveInstanceId]
	if instance == nil or instance.SessionId ~= self.SessionId then
		return false, "UnknownObjectiveInstance"
	end
	if instance.State ~= "Active" then
		return false, if TERMINAL_STATES[instance.State] == true then "AlreadyTerminal" else "NotActive"
	end
	local options = if type(context) == "table" then context else {}
	local now = self:_now(options.Now)
	if now >= instance.ExpiresAt then
		self:_expireInstance(instance, now)
		self:_broadcastState()
		return false, "Expired"
	end
	local actorInfo, actorReason = self:_resolveActor(actor)
	if actorInfo == nil then
		return false, actorReason or "NotInCrew"
	end
	if type(progressKey) ~= "string" or instance.ProgressKeys[progressKey] == nil then
		return false, "InvalidProgressKey"
	end
	local keyRule = instance.ProgressKeys[progressKey]
	local increment = amount
	if increment == nil then
		increment = 1
	end
	if not isFiniteInteger(increment) or increment < 1 then
		return false, "InvalidAmount"
	end
	local maxStep = tonumber(keyRule.MaxStep) or 1
	if increment > maxStep then
		return false, "AmountTooLarge"
	end
	local refId = options.RefId
	if refId ~= nil then
		if type(refId) ~= "string" or #refId < 1 or #refId > VoyageObjectiveService.MaxRefIdLength then
			return false, "InvalidRefId"
		end
		instance.SeenRefs[progressKey] = instance.SeenRefs[progressKey] or {}
		if instance.SeenRefs[progressKey][refId] == true then
			return false, "DuplicateEvidence"
		end
	end
	local current = instance.ProgressByKey[progressKey] or 0
	local nextValue = math.min(keyRule.Target, current + increment)
	local applied = nextValue - current
	if applied <= 0 then
		return false, "KeyComplete"
	end
	if refId ~= nil and instance.SeenRefs[progressKey] ~= nil then
		instance.SeenRefs[progressKey][refId] = true
	end
	-- Recompute total from keys so the target is always the sum of authored
	-- key targets and never client-supplied.
	instance.ProgressByKey[progressKey] = nextValue
	local total = 0
	for key, rule in pairs(instance.ProgressKeys) do
		local value = instance.ProgressByKey[key] or 0
		total += math.min(value, rule.Target)
	end
	instance.Progress = math.min(instance.Target, total)
	instance.Revision += 1
	self:_addContributor(instance, actorInfo, progressKey, applied, now)
	self:_bumpRevision()
	self:_notifyListeners("Progress", instance, {
		ProgressKey = progressKey,
		Amount = applied,
		ActorUserId = actorInfo.UserId,
	})
	self:_broadcastState()
	return true, self:_cloneInstance(instance, false)
end

function VoyageObjectiveService:IsReadyToComplete(sessionId: string, objectiveInstanceId: string, now: number?): (boolean, string?)
	if sessionId ~= self.SessionId or self.SessionId == nil then
		return false, "WrongSession"
	end
	local instance = if type(objectiveInstanceId) == "string" then self.ById[objectiveInstanceId] else nil
	if instance == nil then
		return false, "UnknownObjectiveInstance"
	end
	if instance.State ~= "Active" then
		return false, if TERMINAL_STATES[instance.State] == true then "AlreadyTerminal" else "NotActive"
	end
	local timestamp = self:_now(now)
	if timestamp >= instance.ExpiresAt then
		return false, "Expired"
	end
	if instance.Progress < instance.Target then
		return false, "Incomplete"
	end
	return true, nil
end

function VoyageObjectiveService:_rewardSink(): (any?, string?)
	local ctx = self.Ctx
	if type(ctx.ObjectiveRewardRouter) == "function" then
		return ctx.ObjectiveRewardRouter, "Function"
	end
	if type(ctx.RewardRouter) == "function" then
		return ctx.RewardRouter, "Function"
	end
	if type(ctx.OnObjectiveReward) == "function" then
		return ctx.OnObjectiveReward, "Function"
	end
	local progression = ctx.Progression
	if progression ~= nil then
		for _, methodName in ipairs({ "AwardObjectiveRewards", "RouteObjectiveRewards" }) do
			if type(progression[methodName]) == "function" then
				return progression, methodName .. "Method"
			end
		end
	end
	return nil, "None"
end

function VoyageObjectiveService:_validateRewardDefinition(instance: any): (boolean, any?)
	local definition = self.Catalog.Get(instance.ObjectiveId)
	if definition == nil then
		return false, "UnknownObjective"
	end
	local ok, reason = self.Catalog.ValidateRewards(definition.Rewards)
	if not ok then
		return false, reason or "InvalidRewards"
	end
	local sanitized = {}
	for key, amount in pairs(definition.Rewards) do
		if self.Catalog.IsValidRewardKey(key) ~= true then
			return false, "RewardKeyNotAllowlisted"
		end
		if not isFiniteInteger(amount) or amount <= 0 or amount > self.Catalog.MaxRewardAmount then
			return false, "RewardAmountInvalid"
		end
		sanitized[key] = amount
	end
	local count = 0
	for _ in pairs(sanitized) do
		count += 1
	end
	if count == 0 then
		return false, "EmptyRewards"
	end
	return true, sanitized
end

function VoyageObjectiveService:_routeRewards(instance: any, now: number, completionContext: any): (boolean, string?)
	if instance.RewardClaimed == true then
		return false, "AlreadyClaimed"
	end
	local awardKey = tostring(instance.SessionId) .. ":" .. tostring(instance.ObjectiveInstanceId)
	if self.RoutedAwardKeys[awardKey] == true then
		return false, "AlreadyRouted"
	end
	local ok, rewardsOrReason = self:_validateRewardDefinition(instance)
	if not ok then
		return false, rewardsOrReason
	end
	local contributors = {}
	for userId, contributor in pairs(instance.Contributors) do
		local totals = {}
		for key, value in pairs(contributor.Contributions) do
			totals[key] = value
		end
		contributors[userId] = {
			UserId = contributor.UserId,
			DisplayName = contributor.DisplayName,
			Total = contributor.Total,
			Contributions = totals,
		}
	end
	local hasContributor = false
	for _ in pairs(contributors) do
		hasContributor = true
		break
	end
	if not hasContributor then
		-- System-progress objectives (storm crossing, reef survey, monster trail,
		-- cargo recovery, distress signal) have no individual action contributor;
		-- credit the current voyage crew so rewards actually route.
		local serviceUtil = self.Ctx.ServiceUtil
		if serviceUtil ~= nil and type(serviceUtil.getCrewPlayersInSession) == "function" and self.SessionId ~= nil then
			local okCrew, crew = pcall(serviceUtil.getCrewPlayersInSession, self.SessionId)
			if okCrew and type(crew) == "table" then
				for _, member in ipairs(crew) do
					local uid = tonumber(readActorField(member, "UserId"))
					if isPositiveUserId(uid) and contributors[uid] == nil then
						local dname = readActorField(member, "DisplayName")
						if type(dname) ~= "string" or #dname == 0 then
							dname = readActorField(member, "Name")
						end
						contributors[uid] = {
							UserId = uid,
							DisplayName = if type(dname) == "string" and #dname > 0 then string.sub(dname, 1, 32) else ("Crew " .. tostring(uid)),
							Total = 1,
							Contributions = {},
						}
					end
				end
			end
		end
	end
	local transaction = {
		SessionId = instance.SessionId,
		ObjectiveInstanceId = instance.ObjectiveInstanceId,
		ObjectiveId = instance.ObjectiveId,
		Rewards = rewardsOrReason,
		Contributors = contributors,
		CompletedAt = now,
		CompletionRule = instance.CompletionRule,
		VerifiedBy = if type(completionContext) == "table" and type(completionContext.VerifiedBy) == "string"
			then string.sub(completionContext.VerifiedBy, 1, 48)
			else "ServerRule",
	}
	local sink, sinkKind = self:_rewardSink()
	if sink == nil then
		self.PendingRewards[instance.ObjectiveInstanceId] = transaction
		return false, "NoRewardSink"
	end
	local callOk, callResult = pcall(function()
		if sinkKind == "Function" then
			return sink(transaction)
		end
		return sink[sinkKind == "AwardObjectiveRewardsMethod" and "AwardObjectiveRewards" or "RouteObjectiveRewards"](sink, transaction)
	end)
	if not callOk then
		self.PendingRewards[instance.ObjectiveInstanceId] = transaction
		return false, "RewardRoutingError"
	end
	if callResult == false then
		self.PendingRewards[instance.ObjectiveInstanceId] = transaction
		return false, "RewardRoutingRejected"
	end
	self.PendingRewards[instance.ObjectiveInstanceId] = nil
	self.RewardLedger[instance.ObjectiveInstanceId] = transaction
	self.RoutedAwardKeys[awardKey] = true
	table.insert(self.RoutedAwardOrder, awardKey)
	while #self.RoutedAwardOrder > VoyageObjectiveService.MaxRoutedAwardKeys do
		local removedKey = table.remove(self.RoutedAwardOrder, 1)
		if removedKey ~= nil then
			self.RoutedAwardKeys[removedKey] = nil
		end
	end
	instance.RewardClaimed = true
	instance.Revision += 1
	return true, nil
end

function VoyageObjectiveService:CompleteObjective(sessionId: string, objectiveInstanceId: string, completionContext: any): (boolean, any)
	if sessionId ~= self.SessionId or self.SessionId == nil then
		return false, "WrongSession"
	end
	if not isNonEmptyString(objectiveInstanceId, 64) then
		return false, "UnknownObjectiveInstance"
	end
	local instance = self.ById[objectiveInstanceId]
	if instance == nil or instance.SessionId ~= self.SessionId then
		return false, "UnknownObjectiveInstance"
	end
	if TERMINAL_STATES[instance.State] == true then
		return false, "AlreadyTerminal"
	end
	if instance.State ~= "Active" then
		return false, "NotActive"
	end
	if completionContext ~= nil and type(completionContext) ~= "table" then
		return false, "InvalidCompletionContext"
	end
	local now = self:_now(type(completionContext) == "table" and completionContext.Now or nil)
	if now >= instance.ExpiresAt then
		self:_expireInstance(instance, now)
		self:_broadcastState()
		return false, "Expired"
	end
	if instance.Progress < instance.Target then
		return false, "Incomplete"
	end
	if not self.Catalog.CanTransition(instance.State, "Completed") then
		return false, "InvalidTransition"
	end
	instance.State = "Completed"
	instance.CompletedAt = now
	instance.ClosedAt = now
	instance.TerminalReason = "Completed"
	instance.Revision += 1
	self.LastClosedAt[instance.ObjectiveId] = now
	if self.PrimaryInstanceId == instance.ObjectiveInstanceId then
		self.PrimaryInstanceId = nil
	end
	local rewardOk, rewardReason = self:_routeRewards(instance, now, completionContext)
	self:_bumpRevision()
	self:_notifyListeners("Completed", instance, {
		RewardClaimed = instance.RewardClaimed == true,
		RewardPending = rewardReason == "NoRewardSink" or rewardReason == "RewardRoutingError" or rewardReason == "RewardRoutingRejected",
		RewardReason = rewardReason,
	})
	self:_notice("ObjectiveCompleted", instance, "Objective complete", tostring(instance.DisplayName) .. " completed.", {
		RewardClaimed = instance.RewardClaimed == true,
	})
	self:_broadcastState()
	if not rewardOk then
		-- Completion is monotonic and must not be re-applied; the reward
		-- transaction stays pending for server retry when a sink is available.
		return true, self:_cloneInstance(instance, false)
	end
	return true, self:_cloneInstance(instance, false)
end

function VoyageObjectiveService:_expireInstance(instance: any, now: number): boolean
	if not ACTIVE_STATES[instance.State] then
		return false
	end
	if not self.Catalog.CanTransition(instance.State, "Expired") then
		return false
	end
	instance.State = "Expired"
	instance.ClosedAt = now
	instance.TerminalReason = "Expired"
	instance.Revision += 1
	self.LastClosedAt[instance.ObjectiveId] = now
	if self.PrimaryInstanceId == instance.ObjectiveInstanceId then
		self.PrimaryInstanceId = nil
	end
	self:_bumpRevision()
	self:_notifyListeners("Expired", instance, nil)
	self:_notice("ObjectiveExpired", instance, "Objective expired", tostring(instance.DisplayName) .. " expired.")
	return true
end

function VoyageObjectiveService:FailObjective(sessionId: string, objectiveInstanceId: string, reason: string?): (boolean, any)
	if sessionId ~= self.SessionId or self.SessionId == nil then
		return false, "WrongSession"
	end
	if not isNonEmptyString(objectiveInstanceId, 64) then
		return false, "UnknownObjectiveInstance"
	end
	local instance = self.ById[objectiveInstanceId]
	if instance == nil or instance.SessionId ~= self.SessionId then
		return false, "UnknownObjectiveInstance"
	end
	if TERMINAL_STATES[instance.State] == true then
		return false, "AlreadyTerminal"
	end
	if not ACTIVE_STATES[instance.State] then
		return false, "InvalidState"
	end
	if not self.Catalog.CanTransition(instance.State, "Failed") then
		return false, "InvalidTransition"
	end
	local now = self:_now(nil)
	local terminalReason = sanitizeReason(reason, "Failed")
	instance.State = "Failed"
	instance.ClosedAt = now
	instance.TerminalReason = terminalReason
	instance.Revision += 1
	self.LastClosedAt[instance.ObjectiveId] = now
	if self.PrimaryInstanceId == instance.ObjectiveInstanceId then
		self.PrimaryInstanceId = nil
	end
	self:_bumpRevision()
	self:_notifyListeners("Failed", instance, { Reason = terminalReason })
	self:_notice("ObjectiveFailed", instance, "Objective failed", tostring(instance.DisplayName) .. ": " .. terminalReason)
	self:_broadcastState()
	return true, self:_cloneInstance(instance, false)
end

function VoyageObjectiveService:ExpireDue(now: number?): number
	if self.SessionId == nil then
		return 0
	end
	local timestamp = self:_now(now)
	local expired = 0
	for _, instance in ipairs(self:_sortedInstances()) do
		if ACTIVE_STATES[instance.State] == true and timestamp >= instance.ExpiresAt then
			if self:_expireInstance(instance, timestamp) then
				expired += 1
			end
		end
	end
	if expired > 0 then
		self:_broadcastState()
	end
	return expired
end

function VoyageObjectiveService:FailActiveForVoyageEnd(reason: string?): number
	if self.SessionId == nil then
		return 0
	end
	local terminalReason = sanitizeReason(reason, "VoyageEnded")
	local failed = 0
	local lastFailed = nil
	local now = self:_now(nil)
	for _, instance in ipairs(self:_sortedInstances()) do
		if ACTIVE_STATES[instance.State] == true then
			if self.Catalog.CanTransition(instance.State, "Failed") then
				instance.State = "Failed"
				instance.ClosedAt = now
				instance.TerminalReason = terminalReason
				instance.Revision += 1
				self.LastClosedAt[instance.ObjectiveId] = now
				if self.PrimaryInstanceId == instance.ObjectiveInstanceId then
					self.PrimaryInstanceId = nil
				end
				self:_notifyListeners("Failed", instance, { Reason = terminalReason })
				lastFailed = instance
				failed += 1
			end
		end
	end
	if failed > 0 and lastFailed ~= nil then
		self:_bumpRevision()
		self:_notice("ObjectiveFailed", lastFailed, "Voyage ended", "Active objectives were closed with the voyage.")
		self:_broadcastState()
	end
	return failed
end

function VoyageObjectiveService:GetRewardLedger(sessionId: string?): { [string]: any }
	if sessionId ~= nil and sessionId ~= self.SessionId then
		return {}
	end
	local out = {}
	for instanceId, transaction in pairs(self.RewardLedger) do
		out[instanceId] = copyTable(transaction)
	end
	return out
end

function VoyageObjectiveService:GetPendingRewards(sessionId: string?): { [string]: any }
	if sessionId ~= nil and sessionId ~= self.SessionId then
		return {}
	end
	local out = {}
	for instanceId, transaction in pairs(self.PendingRewards) do
		out[instanceId] = copyTable(transaction)
	end
	return out
end

function VoyageObjectiveService:FlushPendingRewards(): number
	local sink, sinkKind = self:_rewardSink()
	if sink == nil then
		return 0
	end
	local routed = 0
	local pendingCopy = {}
	for instanceId, transaction in pairs(self.PendingRewards) do
		pendingCopy[instanceId] = transaction
	end
	for instanceId, transaction in pairs(pendingCopy) do
		local instance = self.ById[instanceId]
		if instance == nil then
			self.PendingRewards[instanceId] = nil
		elseif instance.RewardClaimed ~= true then
			local callOk, callResult = pcall(function()
				if sinkKind == "Function" then
					return sink(transaction)
				end
				return sink[sinkKind == "AwardObjectiveRewardsMethod" and "AwardObjectiveRewards" or "RouteObjectiveRewards"](sink, transaction)
			end)
			if callOk and callResult ~= false then
				self.PendingRewards[instanceId] = nil
				self.RewardLedger[instanceId] = transaction
				instance.RewardClaimed = true
				instance.Revision += 1
				local awardKey = tostring(transaction.SessionId) .. ":" .. tostring(instanceId)
				self.RoutedAwardKeys[awardKey] = true
				table.insert(self.RoutedAwardOrder, awardKey)
				routed += 1
			end
		else
			self.PendingRewards[instanceId] = nil
		end
	end
	if routed > 0 then
		self:_bumpRevision()
		self:_broadcastState()
	end
	return routed
end

function VoyageObjectiveService:SendSnapshot(player: any): boolean
	if player == nil then
		return false
	end
	local remotes = self.Ctx.Remotes
	if remotes == nil or remotes.VoyageObjectiveState == nil then
		return false
	end
	if self.SessionId == nil then
		return false
	end
	local serviceUtil = self.Ctx.ServiceUtil
	if serviceUtil ~= nil and type(serviceUtil.getPlayerSessionId) == "function" then
		local ok, sessionId = pcall(serviceUtil.getPlayerSessionId, player)
		if not ok or sessionId ~= self.SessionId then
			return false
		end
	end
	local snapshot = self:GetSnapshot()
	if snapshot == nil then
		return false
	end
	local sent = false
	pcall(function()
		remotes.VoyageObjectiveState:FireClient(player, snapshot)
		sent = true
	end)
	return sent
end

function VoyageObjectiveService:RemovePlayer(player: any): ()
	if player == nil then
		return
	end
	local key = readActorField(player, "UserId")
	if key == nil then
		key = player
	end
	if key ~= nil then
		self.RemovedPlayers[key] = nil
	end
end

function VoyageObjectiveService:Start(): ()
	if self.Started then
		return
	end
	self.Started = true
	local remotes = self.Ctx.Remotes
	if remotes ~= nil and remotes.RequestGameplayState ~= nil and self.RequestConnection == nil then
		local lastRequestAt = setmetatable({}, { __mode = "k" })
		local ok = pcall(function()
			self.RequestConnection = remotes.RequestGameplayState.OnServerEvent:Connect(function(player)
				local nowClock = os.clock()
				local lastAt = lastRequestAt[player]
				if lastAt ~= nil and nowClock - lastAt < 0.5 then
					return
				end
				lastRequestAt[player] = nowClock
				pcall(function()
					self:SendSnapshot(player)
				end)
			end)
		end)
		if not ok then
			self.RequestConnection = nil
		end
	end
end

function VoyageObjectiveService:Stop(): ()
	self.Started = false
	if self.RequestConnection ~= nil then
		pcall(function()
			self.RequestConnection:Disconnect()
		end)
		self.RequestConnection = nil
	end
	self:FailActiveForVoyageEnd("ServiceStopped")
	table.clear(self.Instances)
	table.clear(self.ById)
	table.clear(self.LastClosedAt)
	table.clear(self.LastOfferAt)
	table.clear(self.RewardLedger)
	table.clear(self.PendingRewards)
	table.clear(self.RemovedPlayers)
	self.SessionId = nil
	self.PrimaryInstanceId = nil
end

return VoyageObjectiveService
