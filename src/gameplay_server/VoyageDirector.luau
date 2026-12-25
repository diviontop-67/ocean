--!strict
--[[
VoyageDirector - canonical adapter that gives every voyage a rhythm. It reads
the current voyage phase, seed, crew size, hull condition, discoveries, active
ambient events and monster state, then asks existing services to create the
next beat:
  * VoyageObjectiveService for shared objectives (deterministic pacing from
    VoyagePacingConfig.BuildSchedule),
  * SeaEventDirector.ForceSpawn for ambient variants tied to objectives,
  * MonsterEncounterService.ForceClue for the monster trail,
  * POICatalog waypoints / POIService discovery state for survey/passage goals.
No second ambient event scheduler is created: ambient events remain owned by
SeaEventDirector; world state is observed (and can be pushed via hooks). All
decisions are deterministic from (VoyageSeed, state, elapsed).
]]

local Workspace: any = nil
pcall(function()
	Workspace = game:GetService("Workspace")
end)

local VoyageDirector = {}
VoyageDirector.__index = VoyageDirector

VoyageDirector.FirstOfferDelaySeconds = 30
VoyageDirector.StepIntervalSeconds = 1
VoyageDirector.OfferRetrySeconds = 15
VoyageDirector.MaxProcessedEvents = 64
VoyageDirector.MaxProcessedRefs = 128
VoyageDirector.MaxBeatHistory = 16
VoyageDirector.MaxTrackedEvents = 8
VoyageDirector.EventApproachPad = 15
VoyageDirector.SafeZoneRadius = 160
VoyageDirector.EvidenceRangePad = 40

local function isFiniteNumber(value: any): boolean
	return type(value) == "number" and value == value and value ~= math.huge and value ~= -math.huge
end

local function isFiniteInteger(value: any): boolean
	return isFiniteNumber(value) and value == math.floor(value)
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

local function flatDistance(a: any, b: any): number
	if a == nil or b == nil then
		return math.huge
	end
	local ax = tonumber(a.X) or tonumber(a.x) or 0
	local az = tonumber(a.Z) or tonumber(a.z) or 0
	local bx = tonumber(b.X) or tonumber(b.x) or 0
	local bz = tonumber(b.Z) or tonumber(b.z) or 0
	local dx = ax - bx
	local dz = az - bz
	return math.sqrt(dx * dx + dz * dz)
end

local function toPlainPosition(position: any): { X: number, Y: number, Z: number }?
	if position == nil then
		return nil
	end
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

function VoyageDirector.new(ctx: any?)
	local self = setmetatable({}, VoyageDirector)
	self.Ctx = if type(ctx) == "table" then ctx else {}
	self.Pacing = self.Ctx.VoyagePacingConfig or self.Ctx.VoyagePacing
	self.POICatalog = self.Ctx.POICatalog
	if self.Pacing == nil and self.Ctx.ServiceUtil ~= nil and type(self.Ctx.ServiceUtil.requireShared) == "function" then
		local ok, pacing = pcall(self.Ctx.ServiceUtil.requireShared, "VoyagePacingConfig")
		if ok then
			self.Pacing = pacing
		end
	end
	if self.POICatalog == nil and self.Ctx.ServiceUtil ~= nil and type(self.Ctx.ServiceUtil.requireShared) == "function" then
		local ok, catalog = pcall(self.Ctx.ServiceUtil.requireShared, "POICatalog")
		if ok then
			self.POICatalog = catalog
		end
	end
	self.ObjectiveService = self.Ctx.ObjectiveService or self.Ctx.Objectives or self.Ctx.VoyageObjectives
	self.Events = self.Ctx.Events
	self.Monsters = self.Ctx.Monsters
	self.CrewCoord = self.Ctx.CrewCoord or self.Ctx.CrewCoordination

	self.SessionId = nil
	self.VoyageSeed = 0
	self.StartedAt = nil
	self.Started = false
	self.Connections = {}
	self.HeartbeatConnection = nil
	self.Accum = 0
	self.LastObservedPhase = nil

	self.Schedule = {}
	self.NextIndex = 1
	self.PendingRetryAt = nil
	self.QuietUntil = 0
	self.LastMajorAt = nil
	self.LastBeatAt = nil
	self.LastBeatKind = nil
	self.BeatHistory = {}
	self.LastDelegation = nil

	self.ActiveEvents = {}
	self.ProcessedEventIds = {}
	self.ProcessedEventOrder = {}
	self.ProcessedRefs = {}
	self.ProcessedRefOrder = {}
	self.PoiState = {}
	self.SyncedObjectiveRevisions = {}
	self.MonsterWasActive = false
	self.MonsterClueDelegated = false
	self.WasCritical = false
	self.CompletedCount = 0
	self.FailedCount = 0
	return self
end

function VoyageDirector:_configOk(): boolean
	return type(self.Pacing) == "table" and self.ObjectiveService ~= nil
end

function VoyageDirector:_now(now: any): number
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

function VoyageDirector:_phase(now: any): string
	local voyage = self.Ctx.Voyage
	if type(voyage) == "table" and type(voyage.Phase) == "string" then
		return voyage.Phase
	end
	if Workspace ~= nil then
		local ok, phase = pcall(function()
			return Workspace:GetAttribute("TT_VoyagePhase")
		end)
		if ok and type(phase) == "string" then
			return phase
		end
	end
	return "AwaitingValidatedPlayers"
end

function VoyageDirector:_sessionIdFromContext(): string?
	local voyage = self.Ctx.Voyage
	if type(voyage) == "table" and type(voyage.SessionId) == "string" then
		return voyage.SessionId
	end
	if Workspace ~= nil then
		local ok, sessionId = pcall(function()
			return Workspace:GetAttribute("TT_VoyageSessionId")
		end)
		if ok and type(sessionId) == "string" then
			return sessionId
		end
	end
	return nil
end

function VoyageDirector:_seedFromContext(): number
	local voyage = self.Ctx.Voyage
	if type(voyage) == "table" and isFiniteNumber(voyage.Seed) then
		return math.floor(voyage.Seed)
	end
	if Workspace ~= nil then
		local ok, seed = pcall(function()
			return Workspace:GetAttribute("TT_VoyageSeed")
		end)
		if ok and isFiniteNumber(seed) then
			return math.floor(seed)
		end
	end
	return 0
end

function VoyageDirector:_elapsed(now: number): number
	local voyage = self.Ctx.Voyage
	if type(voyage) == "table" and type(voyage.GetElapsed) == "function" then
		local ok, value = pcall(voyage.GetElapsed, voyage)
		if ok and isFiniteNumber(value) then
			return math.max(0, value)
		end
	end
	if self.StartedAt ~= nil then
		return math.max(0, now - self.StartedAt)
	end
	return 0
end

function VoyageDirector:_crewPlayers(): { any }
	local sessionId = self.SessionId or self:_sessionIdFromContext()
	local serviceUtil = self.Ctx.ServiceUtil
	if serviceUtil ~= nil and type(serviceUtil.getCrewPlayersInSession) == "function" and sessionId ~= nil then
		local ok, players = pcall(serviceUtil.getCrewPlayersInSession, sessionId)
		if ok and type(players) == "table" then
			return players
		end
	end
	if type(self.Ctx.GetCrewPlayers) == "function" then
		local ok, players = pcall(self.Ctx.GetCrewPlayers, sessionId)
		if ok and type(players) == "table" then
			return players
		end
	end
	return {}
end

function VoyageDirector:_crewSize(): number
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
	local crew = self:_crewPlayers()
	if #crew > 0 then
		return math.clamp(#crew, 1, 4)
	end
	local serviceUtil = self.Ctx.ServiceUtil
	if serviceUtil ~= nil and type(serviceUtil.countCrewPlayers) == "function" then
		local ok, count = pcall(serviceUtil.countCrewPlayers)
		if ok and isFiniteNumber(count) then
			return math.clamp(math.floor(count), 1, 4)
		end
	end
	return 1
end

function VoyageDirector:_hullFraction(): number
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
	local root = self:_shipRoot()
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

function VoyageDirector:_rank(): number
	if isFiniteInteger(self.Ctx.Rank) and self.Ctx.Rank >= 1 then
		return math.clamp(self.Ctx.Rank, 1, 10)
	end
	if type(self.Ctx.GetRank) == "function" then
		local ok, rank = pcall(self.Ctx.GetRank)
		if ok and isFiniteNumber(rank) then
			return math.clamp(math.floor(rank), 1, 10)
		end
	end
	return 1
end

function VoyageDirector:_shipRoot(): any?
	local serviceUtil = self.Ctx.ServiceUtil
	if serviceUtil ~= nil and type(serviceUtil.getShipRoot) == "function" then
		local ok, root = pcall(serviceUtil.getShipRoot)
		if ok then
			return root
		end
	end
	if type(self.Ctx.GetShipRoot) == "function" then
		local ok, root = pcall(self.Ctx.GetShipRoot)
		if ok then
			return root
		end
	end
	return nil
end

function VoyageDirector:_shipPosition(): any?
	local root = self:_shipRoot()
	if root ~= nil and root.Position ~= nil then
		return root.Position
	end
	if type(self.Ctx.GetShipPosition) == "function" then
		local ok, position = pcall(self.Ctx.GetShipPosition)
		if ok then
			return position
		end
	end
	return nil
end

function VoyageDirector:_monsterActive(): boolean
	local monsters = self.Monsters
	if monsters ~= nil then
		if type(monsters.IsEncounterActive) == "function" then
			local ok, active = pcall(monsters.IsEncounterActive, monsters)
			if ok then
				return active == true
			end
		end
		if monsters.Active ~= nil then
			return monsters.Active == true
		end
	end
	local root = self:_shipRoot()
	if root ~= nil and type(root.GetAttribute) == "function" then
		local ok, active = pcall(function()
			return root:GetAttribute("TT_MonsterActive")
		end)
		if ok then
			return active == true
		end
	end
	return false
end

function VoyageDirector:_monsterPhase(): string
	local monsters = self.Monsters
	if monsters ~= nil and type(monsters.Phase) == "string" then
		return monsters.Phase
	end
	local root = self:_shipRoot()
	if root ~= nil and type(root.GetAttribute) == "function" then
		local ok, phase = pcall(function()
			return root:GetAttribute("TT_MonsterPhase")
		end)
		if ok and type(phase) == "string" then
			return phase
		end
	end
	return ""
end

function VoyageDirector:_isSafeZone(): boolean
	if Workspace ~= nil then
		local okIntro, introState = pcall(function()
			return Workspace:GetAttribute("ShipIntroState")
		end)
		if okIntro and type(introState) == "string" and introState ~= "NormalSailing" then
			return true
		end
		local okSafe, safe = pcall(function()
			return Workspace:GetAttribute("TT_ShipInSafeZone")
		end)
		if okSafe and safe == true then
			return true
		end
	end
	local position = self:_shipPosition()
	if position == nil or self.POICatalog == nil then
		return false
	end
	local tunnel = self.POICatalog.Get("StartingTunnel")
	if tunnel ~= nil and flatDistance(position, tunnel.Position) <= VoyageDirector.SafeZoneRadius then
		return true
	end
	return false
end

function VoyageDirector:_ambientEvent(eventType: string): any?
	local events = self.Events
	if events == nil or type(events.ActiveEvents) ~= "table" then
		return nil
	end
	for _, entry in ipairs(events.ActiveEvents) do
		if type(entry) == "table" and entry.EventType == eventType then
			return entry
		end
	end
	return nil
end

function VoyageDirector:_remember(map: any, order: any, key: string, limit: number): boolean
	if map[key] == true then
		return false
	end
	map[key] = true
	table.insert(order, key)
	while #order > limit do
		local removed = table.remove(order, 1)
		if removed ~= nil then
			map[removed] = nil
		end
	end
	return true
end

function VoyageDirector:_recordBeat(kind: string, now: number, extra: any?)
	local entry = {
		Kind = kind,
		At = now,
		ObjectiveId = if type(extra) == "table" then extra.ObjectiveId else nil,
		ObjectiveInstanceId = if type(extra) == "table" then extra.ObjectiveInstanceId else nil,
		Reason = if type(extra) == "table" then extra.Reason else nil,
	}
	table.insert(self.BeatHistory, entry)
	while #self.BeatHistory > VoyageDirector.MaxBeatHistory do
		table.remove(self.BeatHistory, 1)
	end
	self.LastBeatKind = kind
	self.LastBeatAt = now
	local callback = self.Ctx.OnVoyageDirectorChanged or self.OnVoyageDirectorChanged
	if type(callback) == "function" then
		pcall(callback, kind, entry)
	end
end

function VoyageDirector:_notifyObjective(kind: string, instance: any): ()
	if instance == nil then
		return
	end
	if kind == "Completed" then
		self.CompletedCount += 1
	elseif kind == "Failed" then
		self.FailedCount += 1
	end
	self:_recordBeat(kind, self:_now(nil), instance)
end

function VoyageDirector:_syncTasks(now: number): ()
	local crewCoord = self.CrewCoord
	if crewCoord == nil or type(crewCoord.SyncObjectiveTask) ~= "function" then
		return
	end
	local snapshot = self.ObjectiveService:GetSnapshot(self.SessionId)
	if snapshot == nil then
		return
	end
	for _, objective in ipairs(snapshot.Objectives or {}) do
		local instanceId = objective.ObjectiveInstanceId
		if instanceId ~= nil and self.SyncedObjectiveRevisions[instanceId] ~= objective.Revision then
			self.SyncedObjectiveRevisions[instanceId] = objective.Revision
			pcall(crewCoord.SyncObjectiveTask, crewCoord, objective, { Now = now })
		end
	end
end

function VoyageDirector:GetSchedule(): { any }
	local out = {}
	for _, entry in ipairs(self.Schedule) do
		table.insert(out, table.clone(entry))
	end
	return out
end

function VoyageDirector:ResetForVoyage(sessionId: string, seed: number?, opts: any?): boolean
	if not self:_configOk() then
		return false
	end
	if not isNonEmptyString(sessionId, 64) then
		return false
	end
	local options = if type(opts) == "table" then opts else {}
	local now = self:_now(options.Now)
	self.SessionId = sessionId
	self.VoyageSeed = if isFiniteNumber(seed) then math.floor(seed) else 0
	self.StartedAt = now
	self.NextIndex = 1
	self.PendingRetryAt = nil
	self.QuietUntil = 0
	self.LastMajorAt = nil
	self.LastBeatAt = nil
	self.LastBeatKind = nil
	self.BeatHistory = {}
	self.LastDelegation = nil
	self.ActiveEvents = {}
	self.ProcessedEventIds = {}
	self.ProcessedEventOrder = {}
	self.ProcessedRefs = {}
	self.ProcessedRefOrder = {}
	self.PoiState = {}
	self.SyncedObjectiveRevisions = {}
	self.MonsterWasActive = false
	self.MonsterClueDelegated = false
	self.WasCritical = false
	self.CompletedCount = 0
	self.FailedCount = 0
	local crewSize = self.Pacing.SanitizeCrewSize(options.CrewSize or self:_crewSize())
	local hullFraction = self.Pacing.SanitizeHullFraction(options.HullFraction or self:_hullFraction())
	local startAt = if isFiniteNumber(options.FirstOfferDelaySeconds)
		then math.max(0, options.FirstOfferDelaySeconds)
		else VoyageDirector.FirstOfferDelaySeconds
	self.Schedule = self.Pacing.BuildSchedule(self.VoyageSeed, {
		Phase = "ActiveVoyage",
		CrewSize = crewSize,
		HullFraction = hullFraction,
		MaxEvents = options.MaxEvents or self.Pacing.MaxScheduleEvents,
		StartAt = startAt,
		ObjectiveIds = options.ObjectiveIds,
	})
	if self.Ctx.ResetObjectives ~= false and type(self.ObjectiveService.ResetForVoyage) == "function" then
		local okReset = self.ObjectiveService:ResetForVoyage(sessionId, self.VoyageSeed)
		if not okReset then
			return false
		end
	end
	if self.CrewCoord ~= nil and self.Ctx.DirectorResetsCrew ~= false and type(self.CrewCoord.ResetForVoyage) == "function" then
		pcall(self.CrewCoord.ResetForVoyage, self.CrewCoord, sessionId, self.VoyageSeed)
	end
	self:_recordBeat("VoyageReset", now, { Reason = "Reset" })
	return true
end

function VoyageDirector:EndVoyage(reason: string?): number
	local failed = 0
	if self.ObjectiveService ~= nil and self.SessionId ~= nil and type(self.ObjectiveService.FailActiveForVoyageEnd) == "function" then
		failed = self.ObjectiveService:FailActiveForVoyageEnd(reason or "VoyageEnded")
	end
	self.PendingRetryAt = nil
	local now = self:_now(nil)
	self:_recordBeat("VoyageEnded", now, { Reason = reason or "VoyageEnded" })
	self:_syncTasks(now)
	return failed
end

function VoyageDirector:OnPhaseChanged(nextPhase: string, previousPhase: string?, voyageCtx: any?): boolean
	if type(nextPhase) ~= "string" then
		return false
	end
	if nextPhase == "ActiveVoyage" and previousPhase ~= "MonsterEncounter" then
		local sessionId = if type(voyageCtx) == "table" and type(voyageCtx.SessionId) == "string"
			then voyageCtx.SessionId
			else self:_sessionIdFromContext()
		local seed = if type(voyageCtx) == "table" and isFiniteNumber(voyageCtx.Seed)
			then voyageCtx.Seed
			else self:_seedFromContext()
		if sessionId ~= nil then
			return self:ResetForVoyage(sessionId, seed)
		end
		return false
	end
	if nextPhase == "ReturningToTunnel" or nextPhase == "Debrief" or nextPhase == "Aborted" or nextPhase == "Closed" or nextPhase == "RescuedAfterShipLoss" then
		self:EndVoyage(nextPhase)
		return true
	end
	if nextPhase == "AwaitingValidatedPlayers" then
		if previousPhase ~= nil and previousPhase ~= "AwaitingValidatedPlayers" and previousPhase ~= "TunnelPreparation" and previousPhase ~= "Departing" then
			self:EndVoyage("SessionEnded")
			return true
		end
		return false
	end
	if nextPhase == "MonsterEncounter" then
		self:_recordBeat("EnteredMonsterPhase", self:_now(nil), { Reason = nextPhase })
	end
	return false
end

function VoyageDirector:NotifyMajorEvent(intensity: any?): number
	local now = self:_now(nil)
	local quiet = self.Pacing.EffectiveQuietSeconds(self:_crewSize(), self:_hullFraction())
	self.QuietUntil = math.max(self.QuietUntil, now + quiet)
	self.LastMajorAt = now
	self:_recordBeat("QuietPeriod", now, { Reason = "MajorEvent" })
	return self.QuietUntil
end

function VoyageDirector:_setObjectiveWaypoint(objectiveId: string, waypoint: any, now: number): ()
	local snapshot = self.ObjectiveService:GetSnapshot(self.SessionId)
	if snapshot == nil then
		return
	end
	for _, objective in ipairs(snapshot.Objectives or {}) do
		if objective.ObjectiveId == objectiveId and (objective.State == "Offered" or objective.State == "Active") then
			pcall(function()
				self.ObjectiveService:SetWaypoint(self.SessionId, objective.ObjectiveInstanceId, waypoint)
			end)
		end
	end
end

function VoyageDirector:_activeObjectiveIds(): { [string]: boolean }
	local ids = {}
	local snapshot = self.ObjectiveService:GetSnapshot(self.SessionId)
	if snapshot == nil then
		return ids
	end
	for _, objective in ipairs(snapshot.Objectives or {}) do
		if objective.State == "Active" or objective.State == "Offered" then
			ids[objective.ObjectiveId] = true
		end
	end
	return ids
end

function VoyageDirector:_progressActive(objectiveId: string, progressKey: string, amount: number, actor: any, opts: any?): boolean
	local snapshot = self.ObjectiveService:GetSnapshot(self.SessionId)
	if snapshot == nil then
		return false
	end
	local options = if type(opts) == "table" then opts else {}
	local progressed = false
	for _, objective in ipairs(snapshot.Objectives or {}) do
		if objective.ObjectiveId == objectiveId and objective.State == "Active" then
			local ok, result = self.ObjectiveService:RecordProgress(
				self.SessionId,
				objective.ObjectiveInstanceId,
				progressKey,
				amount,
				actor,
				{ RefId = options.RefId, Now = options.Now }
			)
			if ok then
				progressed = true
				self:_recordBeat("ObjectiveProgress", self:_now(options.Now), {
					ObjectiveId = objectiveId,
					ObjectiveInstanceId = objective.ObjectiveInstanceId,
					Reason = progressKey,
				})
			end
		end
	end
	if progressed then
		self:_tryCompleteReady(options.Now)
		if options.Now ~= nil then
			self:_syncTasks(options.Now)
		end
	end
	return progressed
end

function VoyageDirector:_canCompleteObjective(objective: any, now: number): boolean
	if objective == nil then
		return false
	end
	if objective.ObjectiveId == "StormCrossing" then
		local phase = self:_phase(now)
		local hull = self:_hullFraction()
		if phase ~= "ActiveVoyage" and phase ~= "MonsterEncounter" then
			return false
		end
		if hull <= self.Pacing.HullCriticalFraction then
			return false
		end
	end
	return true
end

function VoyageDirector:_tryCompleteReady(nowOverride: any?): number
	local now = self:_now(nowOverride)
	local snapshot = self.ObjectiveService:GetSnapshot(self.SessionId)
	if snapshot == nil then
		return 0
	end
	local completed = 0
	for _, objective in ipairs(snapshot.Objectives or {}) do
		if objective.State == "Active" then
			local ready, _reason = self.ObjectiveService:IsReadyToComplete(self.SessionId, objective.ObjectiveInstanceId, now)
			if ready and self:_canCompleteObjective(objective, now) then
				local ok = self.ObjectiveService:CompleteObjective(self.SessionId, objective.ObjectiveInstanceId, {
					VerifiedBy = "VoyageDirector:" .. tostring(objective.CompletionRule or objective.ObjectiveId),
					Now = now,
				})
				if ok then
					completed += 1
					self:_recordBeat("ObjectiveCompleted", now, objective)
				end
			end
		end
	end
	return completed
end

-- World event push hook. phase is "Spawned" | "Approached" | "Recovered" |
-- "Expired". Callable directly by lead wiring or driven by Step's observation
-- of SeaEventDirector.ActiveEvents.
function VoyageDirector:OnSeaEvent(eventType: any, eventId: any, phase: any, position: any, opts: any?): boolean
	if not isNonEmptyString(eventType, 32) or not isNonEmptyString(eventId, 64) then
		return false
	end
	if type(phase) ~= "string" then
		return false
	end
	local now = self:_now(type(opts) == "table" and opts.Now or nil)
	local plainPosition = toPlainPosition(position)
	local recoverRadius = if type(opts) == "table" and isFiniteNumber(opts.RecoverRadius) then opts.RecoverRadius else 30
	local refBase = tostring(eventId) .. ":" .. eventType
	if phase == "Spawned" then
		local first = self:_remember(self.ProcessedEventIds, self.ProcessedEventOrder, eventId, VoyageDirector.MaxProcessedEvents)
		self.ActiveEvents[eventId] = {
			EventId = eventId,
			EventType = eventType,
			Position = plainPosition,
			RecoverRadius = recoverRadius,
			FirstSeenAt = now,
			Approached = false,
		}
		if eventType == "DistressLight" and plainPosition ~= nil then
			self:_setObjectiveWaypoint("InvestigateDistressSignal", {
				EventId = eventId,
				Position = plainPosition,
				Radius = math.max(40, recoverRadius + 10),
			}, now)
		end
		if first then
			self:_recordBeat("WorldEventSpawned", now, { Reason = eventType .. ":" .. eventId })
		end
		return first
	elseif phase == "Approached" then
		local tracked = self.ActiveEvents[eventId]
		local already = tracked ~= nil and tracked.Approached == true
		if tracked ~= nil then
			tracked.Approached = true
		else
			self.ActiveEvents[eventId] = {
				EventId = eventId,
				EventType = eventType,
				Position = plainPosition,
				RecoverRadius = recoverRadius,
				FirstSeenAt = now,
				Approached = true,
			}
		end
		if eventType == "DistressLight" then
			return self:_progressActive("InvestigateDistressSignal", "SignalApproach", 1, nil, {
				RefId = refBase .. ":approach",
				Now = now,
			}) or already
		end
		return already
	elseif phase == "Recovered" then
		if not self:_remember(self.ProcessedRefs, self.ProcessedRefOrder, refBase .. ":resolved", VoyageDirector.MaxProcessedRefs) then
			return false
		end
		self.ActiveEvents[eventId] = nil
		if eventType == "FloatingCargo" then
			return self:_progressActive("RecoverDriftingCargo", "CargoRecovered", 1, nil, {
				RefId = refBase .. ":recovered",
				Now = now,
			})
		elseif eventType == "DistressLight" then
			local progressed = self:_progressActive("InvestigateDistressSignal", "SignalApproach", 1, nil, {
				RefId = refBase .. ":approach",
				Now = now,
			})
			local evidence = self:_progressActive("InvestigateDistressSignal", "EvidenceRecovered", 1, nil, {
				RefId = refBase .. ":evidence",
				Now = now,
			})
			return progressed or evidence
		end
		return false
	elseif phase == "Expired" then
		if not self:_remember(self.ProcessedRefs, self.ProcessedRefOrder, refBase .. ":resolved", VoyageDirector.MaxProcessedRefs) then
			return false
		end
		self.ActiveEvents[eventId] = nil
		if eventType == "DistressLight" then
			local snapshot = self.ObjectiveService:GetSnapshot(self.SessionId)
			if snapshot ~= nil then
				for _, objective in ipairs(snapshot.Objectives or {}) do
					if objective.ObjectiveId == "InvestigateDistressSignal" and (objective.State == "Active" or objective.State == "Offered") then
						self.ObjectiveService:FailObjective(self.SessionId, objective.ObjectiveInstanceId, "SignalExpired")
						self:_recordBeat("ObjectiveFailed", now, objective)
					end
				end
			end
			return true
		end
		return true
	end
	return false
end

function VoyageDirector:_observeSeaEvents(now: number): ()
	local events = self.Events
	if events == nil or type(events.ActiveEvents) ~= "table" then
		return
	end
	local shipPosition = self:_shipPosition()
	local live = {}
	for _, entry in ipairs(events.ActiveEvents) do
		if type(entry) == "table" and isNonEmptyString(entry.EventId, 64) and type(entry.EventType) == "string" then
			live[entry.EventId] = entry
			local tracked = self.ActiveEvents[entry.EventId]
			if tracked == nil then
				self:OnSeaEvent(entry.EventType, entry.EventId, "Spawned", entry.Position, {
					Now = now,
					RecoverRadius = entry.RecoverRadius,
				})
				tracked = self.ActiveEvents[entry.EventId]
			elseif tracked.Position == nil and entry.Position ~= nil then
				tracked.Position = toPlainPosition(entry.Position)
			end
			if tracked ~= nil and shipPosition ~= nil and tracked.Position ~= nil and tracked.Approached ~= true then
				local recoverRadius = tonumber(tracked.RecoverRadius) or 30
				if flatDistance(shipPosition, tracked.Position) <= recoverRadius + VoyageDirector.EventApproachPad then
					self:OnSeaEvent(entry.EventType, entry.EventId, "Approached", tracked.Position, {
						Now = now,
						RecoverRadius = recoverRadius,
					})
				end
			end
		end
	end
	-- Detect events that disappeared since the last observation.
	local trackedIds = {}
	for eventId in pairs(self.ActiveEvents) do
		table.insert(trackedIds, eventId)
	end
	table.sort(trackedIds)
	for _, eventId in ipairs(trackedIds) do
		if live[eventId] == nil then
			local tracked = self.ActiveEvents[eventId]
			if tracked ~= nil then
				local recovered = false
				if shipPosition ~= nil and tracked.Position ~= nil then
					local recoverRadius = tonumber(tracked.RecoverRadius) or 30
					recovered = flatDistance(shipPosition, tracked.Position) <= recoverRadius + 4
				end
				self:OnSeaEvent(tracked.EventType, eventId, if recovered then "Recovered" else "Expired", tracked.Position, {
					Now = now,
					RecoverRadius = tracked.RecoverRadius,
				})
			end
		end
	end
end

function VoyageDirector:_observePOIs(now: number): ()
	if self.POICatalog == nil then
		return
	end
	local shipPosition = self:_shipPosition()
	if shipPosition == nil then
		return
	end
	for _, poiId in ipairs(self.POICatalog.Order) do
		local place = self.POICatalog.Get(poiId)
		if place ~= nil then
			local state = self.PoiState[poiId]
			if state == nil then
				state = { Sighted = false, Approached = false }
				self.PoiState[poiId] = state
			end
			local distance = flatDistance(shipPosition, place.Position)
			if not state.Sighted and distance <= place.DiscoveryRadius then
				state.Sighted = true
				self:OnPOIVisited(poiId, "Sighted", now)
			end
			if not state.Approached and distance <= place.ApproachRadius then
				state.Approached = true
				self:OnPOIVisited(poiId, "Approached", now)
			end
		end
	end
end

function VoyageDirector:OnPOIVisited(poiId: any, kind: any, nowOverride: any?): boolean
	if not isNonEmptyString(poiId, 32) or (kind ~= "Sighted" and kind ~= "Approached") then
		return false
	end
	if self.POICatalog == nil or self.POICatalog.Get(poiId) == nil then
		return false
	end
	local now = self:_now(nowOverride)
	local state = self.PoiState[poiId]
	if state == nil then
		state = { Sighted = false, Approached = false }
		self.PoiState[poiId] = state
	end
	local refId = poiId .. ":" .. kind
	if not self:_remember(self.ProcessedRefs, self.ProcessedRefOrder, "poi:" .. refId, VoyageDirector.MaxProcessedRefs) then
		return false
	end
	if kind == "Sighted" then
		state.Sighted = true
		if poiId == "LanternReef" then
			self:_progressActive("ReefSurvey", "ReefSighted", 1, nil, { RefId = refId, Now = now })
		end
	else
		state.Approached = true
		if poiId == "LanternReef" then
			self:_progressActive("ReefSurvey", "ReefSurveyed", 1, nil, { RefId = refId, Now = now })
		elseif poiId == "NeedlePass" then
			self:_progressActive("StormCrossing", "PassageCleared", 1, nil, { RefId = refId, Now = now })
		end
		self:_recordContributionForCrew("POIDiscovered", 1, refId, now)
	end
	self:_recordBeat("POIVisited", now, { Reason = refId })
	return true
end

function VoyageDirector:_observeMonster(now: number): ()
	local activeNow = self:_monsterActive()
	local phase = self:_monsterPhase()
	local clueObserved = phase == "Foreshadowing"
		or (self.Monsters ~= nil and type(self.Monsters.ClueSent) == "boolean" and self.Monsters.ClueSent == true)
	if clueObserved and not activeNow then
		-- Deduplicated inside ObjectiveService by RefId, so repeated polls (or a
		-- lead push via OnMonsterClue) cannot score twice.
		self:_progressActive("MonsterTrail", "WakeClue", 1, nil, { RefId = "monster:clue", Now = now })
	end
	if activeNow and not self.MonsterWasActive then
		self.MonsterWasActive = true
		self.QuietUntil = math.max(
			self.QuietUntil,
			now + self.Pacing.EffectiveQuietSeconds(self:_crewSize(), self:_hullFraction())
		)
		self.LastMajorAt = now
		self:_progressActive("MonsterTrail", "ShadowConfirmed", 1, nil, { RefId = "monster:reveal", Now = now })
		self:_recordBeat("MajorEncounter", now, { Reason = "MonsterRevealed" })
	elseif not activeNow and self.MonsterWasActive then
		self.MonsterWasActive = false
		local quiet = self.Pacing.EffectiveQuietSeconds(self:_crewSize(), self:_hullFraction())
		self.QuietUntil = math.max(self.QuietUntil, now + quiet)
		self.LastMajorAt = now
		self:_recordBeat("RecoveryWindow", now, {
			Reason = tostring(self.Monsters ~= nil and self.Monsters.LastOutcome or "MonsterResolved"),
		})
	end
end

function VoyageDirector:OnMonsterClue(nowOverride: any?): boolean
	if not self.MonsterClueDelegated then
		self.MonsterClueDelegated = true
	end
	return self:_progressActive("MonsterTrail", "WakeClue", 1, nil, {
		RefId = "monster:clue",
		Now = self:_now(nowOverride),
	})
end

function VoyageDirector:OnMonsterReveal(nowOverride: any?): boolean
	return self:_progressActive("MonsterTrail", "ShadowConfirmed", 1, nil, {
		RefId = "monster:reveal",
		Now = self:_now(nowOverride),
	})
end

local function readObjectField(obj: any, key: string): any
	if obj == nil then
		return nil
	end
	local ok, value = pcall(function()
		return obj[key]
	end)
	if ok then
		return value
	end
	return nil
end

local function objectUserId(obj: any): number?
	local uid = tonumber(readObjectField(obj, "UserId"))
	if uid ~= nil and uid == math.floor(uid) and uid > 0 then
		return uid
	end
	return nil
end

function VoyageDirector:_resolveCrewPlayer(actor: any): any?
	if actor == nil then
		return nil
	end
	if type(actor) == "number" then
		for _, player in ipairs(self:_crewPlayers()) do
			if objectUserId(player) == actor then
				return player
			end
		end
		return nil
	end
	-- Real Roblox Player/Instance userdata or table fixture.
	if objectUserId(actor) ~= nil then
		return actor
	end
	return nil
end

function VoyageDirector:OnSalvageNodeOpened(player: any, nodeId: any, position: any, _lootTableId: any?): boolean
	if not isNonEmptyString(nodeId, 64) then
		return false
	end
	local plainPosition = toPlainPosition(position)
	if plainPosition == nil then
		return false
	end
	if self.POICatalog == nil then
		return false
	end
	-- Evidence must be at a wreck site (spatially validated server position).
	local nearWreck = false
	for _, wreckId in ipairs({ "BrokenFleet", "DrownedAnchorage" }) do
		local place = self.POICatalog.Get(wreckId)
		if place ~= nil and flatDistance(plainPosition, place.Position) <= place.DiscoveryRadius + VoyageDirector.EvidenceRangePad then
			nearWreck = true
			break
		end
	end
	if not nearWreck then
		return false
	end
	local actor = self:_resolveCrewPlayer(player)
	local now = self:_now(nil)
	local progressed = self:_progressActive("WreckEvidence", "EvidenceFound", 1, actor, {
		RefId = nodeId,
		Now = now,
	})
	if progressed and self.CrewCoord ~= nil and type(self.CrewCoord.RecordContribution) == "function" then
		pcall(self.CrewCoord.RecordContribution, self.CrewCoord, actor, "SalvageRecovered", 1, nodeId)
	end
	return progressed
end

function VoyageDirector:OnFishCaught(playerOrUserId: any, catch: any): boolean
	if type(catch) ~= "table" then
		return false
	end
	local actor = self:_resolveCrewPlayer(playerOrUserId)
	if actor == nil then
		return false
	end
	local catchId = if isNonEmptyString(catch.CatchId, 64)
		then catch.CatchId
		else tostring(catch.SpeciesId or catch.Species or catch.Key or "catch") .. ":" .. tostring(catch.WeightKg or catch.Weight or 0)
	local now = self:_now(nil)
	local progressed = self:_progressActive("UnusualCatch", "RareCatch", 1, actor, {
		RefId = tostring(catchId),
		Now = now,
	})
	if progressed and self.CrewCoord ~= nil and type(self.CrewCoord.RecordContribution) == "function" then
		pcall(self.CrewCoord.RecordContribution, self.CrewCoord, actor, "FishLanded", 1, tostring(catchId))
	end
	return progressed
end

function VoyageDirector:OnCargoRecovered(eventId: any, position: any?): boolean
	if not isNonEmptyString(eventId, 64) then
		return false
	end
	return self:_progressActive("RecoverDriftingCargo", "CargoRecovered", 1, nil, {
		RefId = tostring(eventId),
		Now = self:_now(nil),
		Position = position,
	})
end

function VoyageDirector:_recordContributionForCrew(kind: string, amount: number, refId: string, now: number): ()
	local crewCoord = self.CrewCoord
	if crewCoord == nil or type(crewCoord.RecordContribution) ~= "function" then
		return
	end
	for _, player in ipairs(self:_crewPlayers()) do
		pcall(crewCoord.RecordContribution, crewCoord, player, kind, amount, refId, { Now = now })
	end
end

function VoyageDirector:_delegateObjective(instance: any, now: number): ()
	local objectiveId = instance.ObjectiveId
	local events = self.Events
	local spawned: boolean? = nil
	local eventType: string? = nil
	local method: string? = nil
	if objectiveId == "InvestigateDistressSignal" then
		eventType = "DistressLight"
	elseif objectiveId == "RecoverDriftingCargo" then
		eventType = "FloatingCargo"
	elseif objectiveId == "UnusualCatch" then
		eventType = "FishShoal"
	end
	if eventType ~= nil and events ~= nil and type(events.ForceSpawn) == "function" then
		local existing = self:_ambientEvent(eventType)
		if existing == nil then
			local ok, result = pcall(events.ForceSpawn, events, eventType)
			spawned = ok and result == true
			method = "Events.ForceSpawn"
		else
			spawned = true
			method = "Events.Existing"
		end
		local active = self:_ambientEvent(eventType)
		if active ~= nil and active.Position ~= nil then
			local plainPosition = toPlainPosition(active.Position)
			if plainPosition ~= nil then
				pcall(function()
					self.ObjectiveService:SetWaypoint(self.SessionId, instance.ObjectiveInstanceId, {
						EventId = active.EventId,
						Position = plainPosition,
						Radius = math.max(40, (tonumber(active.RecoverRadius) or 30) + 10),
					})
				end)
			end
		end
	elseif objectiveId == "MonsterTrail" and self.Monsters ~= nil and type(self.Monsters.ForceClue) == "function" then
		local ok, result = pcall(self.Monsters.ForceClue, self.Monsters)
		spawned = ok and result ~= false
		method = "Monsters.ForceClue"
		if spawned then
			self.MonsterClueDelegated = true
		end
	end
	self.LastDelegation = {
		ObjectiveId = objectiveId,
		ObjectiveInstanceId = instance.ObjectiveInstanceId,
		EventType = eventType,
		Spawned = spawned,
		Method = method,
		At = now,
	}
end

function VoyageDirector:_offerBlockReason(now: number, elapsed: number): string?
	local phase = self:_phase(now)
	if phase ~= "ActiveVoyage" then
		return "PhaseNotAllowed"
	end
	if self:_isSafeZone() then
		return "SafeZone"
	end
	if self:_monsterActive() then
		return "MonsterEncounter"
	end
	if self:_hullFraction() <= self.Pacing.HullCriticalFraction then
		return "Struggling"
	end
	if self.Pacing.IsQuietNow(now, self.QuietUntil) then
		return "Quiet"
	end
	if elapsed < 0 then
		return "NotStarted"
	end
	return nil
end

function VoyageDirector:_offerNextBeat(now: number, elapsed: number): (any?, string?)
	if self.NextIndex > #self.Schedule then
		return nil, "ScheduleExhausted"
	end
	if elapsed < self.Schedule[self.NextIndex].StartAt then
		return nil, "Waiting"
	end
	if self.PendingRetryAt ~= nil and now < self.PendingRetryAt then
		return nil, "RetryPending"
	end
	local crewSize = self:_crewSize()
	local hullFraction = self:_hullFraction()
	local rank = self:_rank()
	local snapshot = self.ObjectiveService:GetSnapshot(self.SessionId)
	local primaryActive = snapshot ~= nil and snapshot.PrimaryInstanceId ~= nil
	local attempts = 0
	while self.NextIndex <= #self.Schedule and attempts < #self.Schedule do
		attempts += 1
		local entry = self.Schedule[self.NextIndex]
		if elapsed < entry.StartAt then
			break
		end
		local objectiveId = entry.ObjectiveId
		local waypoint = nil
		if self.POICatalog ~= nil and type(self.POICatalog.GetObjectiveWaypoint) == "function" then
			local catalogWaypoint = self.POICatalog.GetObjectiveWaypoint(objectiveId)
			if catalogWaypoint ~= nil and catalogWaypoint.Position ~= nil then
				waypoint = {
					POIId = catalogWaypoint.POIId,
					WaypointKey = catalogWaypoint.WaypointKey,
					Position = toPlainPosition(catalogWaypoint.Position),
					Radius = catalogWaypoint.Radius,
				}
			end
		end
		local wantPrimary = not primaryActive
		local ok, result = self.ObjectiveService:OfferObjective(objectiveId, {
			Phase = "ActiveVoyage",
			CrewSize = crewSize,
			HullFraction = hullFraction,
			Rank = rank,
			Primary = wantPrimary,
			Now = now,
			Waypoint = waypoint,
		})
		if ok then
			local instance = result
			self.NextIndex += 1
			self.PendingRetryAt = nil
			self.LastDelegation = nil
			local allowedDelegation = not self:_isSafeZone()
			if allowedDelegation then
				self:_delegateObjective(instance, now)
			end
			self:_recordBeat("OfferObjective", now, instance)
			self:_syncTasks(now)
			return instance, nil
		end
		local reason = tostring(result or "OfferBlocked")
		if reason == "Cooldown" or reason == "RankTooLow" or reason == "AlreadyOffered" or reason == "UnknownObjective" or reason == "NoPacing" or reason == "NoObjectiveRules" or reason == "PhaseNotAllowed" then
			-- Permanent for this scheduled entry: skip it deterministically.
			self.NextIndex += 1
		else
			self.PendingRetryAt = now + VoyageDirector.OfferRetrySeconds
			self:_recordBeat("OfferDeferred", now, { ObjectiveId = objectiveId, Reason = reason })
			return nil, reason
		end
	end
	return nil, "ScheduleExhausted"
end

function VoyageDirector:Step(dt: number?, nowOverride: any?): ()
	if not self:_configOk() or self.SessionId == nil then
		return
	end
	local now = self:_now(nowOverride)
	local elapsed = self:_elapsed(now)
	if type(self.ObjectiveService.ExpireDue) == "function" then
		self.ObjectiveService:ExpireDue(now)
	end
	-- Pressure tracking: crossing into critical hull starts a quiet window.
	local hull = self:_hullFraction()
	local critical = hull <= self.Pacing.HullCriticalFraction
	if critical and not self.WasCritical then
		self.QuietUntil = math.max(
			self.QuietUntil,
			now + self.Pacing.EffectiveQuietSeconds(self:_crewSize(), hull)
		)
		self.LastMajorAt = now
		self:_recordBeat("QuietPeriod", now, { Reason = "HullCritical" })
	end
	self.WasCritical = critical

	self:_observeMonster(now)
	self:_observeSeaEvents(now)
	self:_observePOIs(now)
	self:_tryCompleteReady(now)
	self:_syncTasks(now)

	local blockReason = self:_offerBlockReason(now, elapsed)
	if blockReason ~= nil then
		if blockReason == "Struggling" and self.LastBeatKind ~= "Struggling" then
			self:_recordBeat("Struggling", now, { Reason = "CriticalHull" })
		end
		return
	end
	self:_offerNextBeat(now, elapsed)
end

function VoyageDirector:GetState(nowOverride: any?): any
	local now = self:_now(nowOverride)
	local snapshot = nil
	if self.ObjectiveService ~= nil and self.SessionId ~= nil then
		snapshot = self.ObjectiveService:GetSnapshot(self.SessionId)
	end
	local activeIds = {}
	if snapshot ~= nil then
		for _, objective in ipairs(snapshot.Objectives or {}) do
			if objective.State == "Active" or objective.State == "Offered" then
				table.insert(activeIds, objective.ObjectiveId)
			end
		end
	end
	return {
		SessionId = self.SessionId,
		VoyageSeed = self.VoyageSeed,
		Phase = self:_phase(now),
		Elapsed = self:_elapsed(now),
		CrewSize = self:_crewSize(),
		HullFraction = self:_hullFraction(),
		NextIndex = self.NextIndex,
		ScheduleCount = #self.Schedule,
		QuietUntil = self.QuietUntil,
		LastMajorAt = self.LastMajorAt,
		LastBeatKind = self.LastBeatKind,
		LastBeatAt = self.LastBeatAt,
		ActiveObjectiveIds = activeIds,
		VisitedPOIs = copyTable(self.PoiState),
		ProcessedEventCount = #self.ProcessedEventOrder,
		LastDelegation = if self.LastDelegation ~= nil then table.clone(self.LastDelegation) else nil,
		CompletedCount = self.CompletedCount,
		FailedCount = self.FailedCount,
		MonsterWasActive = self.MonsterWasActive,
	}
end

function VoyageDirector:RemovePlayer(player: any): ()
	if self.ObjectiveService ~= nil and type(self.ObjectiveService.RemovePlayer) == "function" then
		pcall(self.ObjectiveService.RemovePlayer, player)
	end
	if self.CrewCoord ~= nil and type(self.CrewCoord.RemovePlayer) == "function" then
		pcall(self.CrewCoord.RemovePlayer, player)
	end
end

function VoyageDirector:Start(): ()
	if self.Started or not self:_configOk() then
		return
	end
	self.Started = true
	if Workspace ~= nil and self.Ctx.AutoBindVoyage ~= false then
		local ok = pcall(function()
			table.insert(self.Connections, Workspace:GetAttributeChangedSignal("TT_VoyagePhase"):Connect(function()
				local phase = Workspace:GetAttribute("TT_VoyagePhase")
				if type(phase) == "string" then
					local previous = self.LastObservedPhase
					self.LastObservedPhase = phase
					pcall(function()
						self:OnPhaseChanged(phase, previous)
					end)
				end
			end))
		end)
		if ok then
			self.LastObservedPhase = Workspace:GetAttribute("TT_VoyagePhase")
			if self.LastObservedPhase == "ActiveVoyage" and self.SessionId == nil then
				pcall(function()
					self:OnPhaseChanged("ActiveVoyage", nil)
				end)
			end
		end
	end
	if self.Ctx.AutoTick ~= false then
		local runService = self.Ctx.RunService
		if runService == nil then
			pcall(function()
				runService = game:GetService("RunService")
			end)
		end
		if runService ~= nil then
			pcall(function()
				self.HeartbeatConnection = runService.Heartbeat:Connect(function(dt)
					self.Accum += math.clamp(tonumber(dt) or 0, 0, 0.5)
					if self.Accum < VoyageDirector.StepIntervalSeconds then
						return
					end
					self.Accum = 0
					pcall(function()
						self:Step(1)
					end)
				end)
			end)
		end
	end
end

function VoyageDirector:Stop(): ()
	if self.HeartbeatConnection ~= nil then
		pcall(function()
			self.HeartbeatConnection:Disconnect()
		end)
		self.HeartbeatConnection = nil
	end
	for _, connection in ipairs(self.Connections) do
		pcall(function()
			connection:Disconnect()
		end)
	end
	table.clear(self.Connections)
	if self.SessionId ~= nil then
		self:EndVoyage("DirectorStopped")
	end
	self.Started = false
	self.SessionId = nil
	table.clear(self.Schedule)
	table.clear(self.ActiveEvents)
	self.NextIndex = 1
end

return VoyageDirector
