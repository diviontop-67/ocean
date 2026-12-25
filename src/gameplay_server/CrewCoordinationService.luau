--!strict
--[[
CrewCoordinationService - server authority for the crew operating model:
station leases, role suggestions, shared waypoints, compact crew task board,
validated contribution records and disconnect/reconnect recovery. Wraps the
pure CrewTaskBoard + StationLeaseService state and integrates with existing
CrewSignalService / ShipStationService / VoyageContextService through their
public APIs and Workspace attributes; never replaces them, never touches ship
physics or progression rewards. All payload fields are allowlisted and
session-scoped.
]]

local Players: any = nil
local Workspace: any = nil
local RunService: any = nil
pcall(function()
	Players = game:GetService("Players")
end)
pcall(function()
	Workspace = game:GetService("Workspace")
end)
pcall(function()
	RunService = game:GetService("RunService")
end)

local CrewCoordinationService = {}
CrewCoordinationService.__index = CrewCoordinationService

CrewCoordinationService.DisconnectGraceSeconds = 120
CrewCoordinationService.MaxLabelLength = 48
CrewCoordinationService.MaxStationIdLength = 48
CrewCoordinationService.RemoteActions = table.freeze({
	SetRole = true,
	ClearRole = true,
	SetWaypoint = true,
	ClearWaypoint = true,
	AcquireStation = true,
	RenewStation = true,
	ReleaseStation = true,
	RequestSnapshot = true,
})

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

local function safeRequireSibling(name: string): any
	if script == nil then
		return nil
	end
	local ok, result = pcall(function()
		local sibling = script.Parent and script.Parent:FindFirstChild(name)
		if sibling ~= nil then
			return require(sibling)
		end
		return require("./" .. name)
	end)
	if ok then
		return result
	end
	return nil
end

local function readField(obj: any, key: string): any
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

local function readPlayerAttribute(obj: any, name: string): any
	if obj == nil then
		return nil
	end
	local fn = readField(obj, "GetAttribute")
	if type(fn) == "function" then
		local ok, value = pcall(fn, obj, name)
		if ok then
			return value
		end
	end
	return readField(obj, name)
end

local function playerUserId(player: any): number?
	if type(player) == "number" then
		return if isPositiveUserId(player) then player else nil
	end
	-- Accept real Roblox Player/Instance userdata as well as table fixtures.
	local userId = tonumber(readField(player, "UserId"))
	if isPositiveUserId(userId) then
		return userId
	end
	return nil
end

local function playerDisplayName(player: any, userId: number): string
	local name = readField(player, "DisplayName")
	if type(name) == "string" and #name > 0 then
		return string.sub(name, 1, 32)
	end
	name = readField(player, "Name")
	if type(name) == "string" and #name > 0 then
		return string.sub(name, 1, 32)
	end
	return "Crew " .. tostring(userId)
end

function CrewCoordinationService.new(ctx: any?)
	local self = setmetatable({}, CrewCoordinationService)
	self.Ctx = if type(ctx) == "table" then ctx else {}
	self.SessionId = nil
	self.Started = false
	self.Accum = 0
	self.Revision = 0
	self.RemovedPlayers = {}
	self.BlockedReconnects = {}
	self.HelmTransfers = 0
	self.LastHelmEpoch = 0
	self.RequestConnection = nil
	self.HeartbeatConnection = nil
	self.AttributeConnections = {}
	self.PlayerConnections = {}
	self.RateLimits = {}

	local serviceUtil = self.Ctx.ServiceUtil
	local function shared(name: string): any
		if serviceUtil ~= nil and type(serviceUtil.requireShared) == "function" then
			local ok, result = pcall(serviceUtil.requireShared, name)
			if ok then
				return result
			end
		end
		return nil
	end

	self.Catalog = self.Ctx.CrewRoleCatalog or shared("CrewRoleCatalog")
	self.BoardModule = self.Ctx.CrewTaskBoardModule or self.Ctx.CrewTaskBoard or shared("CrewTaskBoard")
	if type(self.BoardModule) == "table" and type(self.BoardModule.new) == "function" then
		self.Board = self.BoardModule.new(nil, self.Catalog)
	else
		self.Board = self.BoardModule
	end
	if self.Board == nil then
		self.BoardModule = safeRequireSibling("CrewTaskBoard")
		if self.BoardModule ~= nil then
			self.Board = self.BoardModule.new(nil, self.Catalog)
		end
	end

	local leaseModule = self.Ctx.StationLeaseServiceModule or self.Ctx.StationLeaseModule
	if leaseModule == nil and type(self.Ctx.StationLeaseService) == "table" and type(self.Ctx.StationLeaseService.new) == "function" then
		leaseModule = self.Ctx.StationLeaseService
	end
	if leaseModule == nil then
		leaseModule = safeRequireSibling("StationLeaseService")
	end
	if type(self.Ctx.StationLease) == "table" and type(self.Ctx.StationLease.Acquire) == "function" then
		self.Leases = self.Ctx.StationLease
	elseif type(self.Ctx.StationLeaseService) == "table" and type(self.Ctx.StationLeaseService.Acquire) == "function" then
		self.Leases = self.Ctx.StationLeaseService
	elseif type(leaseModule) == "table" and type(leaseModule.new) == "function" then
		self.Leases = leaseModule.new(self.Ctx)
	elseif type(leaseModule) == "function" then
		self.Leases = leaseModule(self.Ctx)
	else
		self.Leases = nil
	end

	if self.Leases ~= nil then
		-- Instance-level hooks so an externally constructed lease service still
		-- reports changes into this coordinator's broadcast path.
		self.Leases.OnStationLeaseChanged = function(event: string, lease: any, reason: string?)
			self:_onLeaseChanged(event, lease, reason)
		end
		self.Leases.OnHelmLeaseChanged = function(event: string, holderUserId: any, generation: any, reason: any)
			self:_onHelmLeaseEvent(event, holderUserId, generation, reason)
		end
		self.Leases.OnHelmTransfer = function(previousUserId: any, newUserId: any, generation: any, sessionId: any)
			self.HelmTransfers += 1
			self.LastHelmEpoch = generation or self.Leases.HelmGeneration or 0
			local callback = self.Ctx.OnHelmTransfer
			if type(callback) == "function" then
				pcall(callback, previousUserId, newUserId, generation, sessionId)
			end
		end
	end

	self.RateLimiterNew = self.Ctx.RateLimiterNew
	if type(self.RateLimiterNew) ~= "function" then
		-- Local bounded fallback limiter when bootstrap did not inject one.
		self.RateLimiterNew = nil
	end
	return self
end

function CrewCoordinationService:_configOk(): boolean
	return self.Board ~= nil and self.Leases ~= nil
end

function CrewCoordinationService:_now(now: any): number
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

function CrewCoordinationService:_bumpRevision(): number
	self.Revision = ((self.Revision or 0) + 1) % 4294967296
	return self.Revision
end

function CrewCoordinationService:_playerSessionId(player: any): string?
	if player == nil then
		return nil
	end
	local serviceUtil = self.Ctx.ServiceUtil
	if serviceUtil ~= nil and type(serviceUtil.getPlayerSessionId) == "function" then
		local ok, value = pcall(serviceUtil.getPlayerSessionId, player)
		if ok and type(value) == "string" then
			return value
		end
	end
	local attr = readPlayerAttribute(player, "VoyageSessionId")
	if type(attr) == "string" and attr ~= "" then
		return attr
	end
	attr = readPlayerAttribute(player, "SessionId")
	if type(attr) == "string" and attr ~= "" then
		return attr
	end
	return nil
end

function CrewCoordinationService:_crewPlayers(): { any }
	local serviceUtil = self.Ctx.ServiceUtil
	if serviceUtil ~= nil and type(serviceUtil.getCrewPlayersInSession) == "function" and self.SessionId ~= nil then
		local ok, players = pcall(serviceUtil.getCrewPlayersInSession, self.SessionId)
		if ok and type(players) == "table" then
			return players
		end
	end
	if type(self.Ctx.GetCrewPlayers) == "function" and self.SessionId ~= nil then
		local ok, players = pcall(self.Ctx.GetCrewPlayers, self.SessionId)
		if ok and type(players) == "table" then
			return players
		end
	end
	return {}
end

function CrewCoordinationService:_findPlayerByUserId(userId: number): any?
	for _, player in ipairs(self:_crewPlayers()) do
		if playerUserId(player) == userId then
			return player
		end
	end
	if Players ~= nil then
		local ok, player = pcall(function()
			return Players:GetPlayerByUserId(userId)
		end)
		if ok then
			return player
		end
	end
	return nil
end

function CrewCoordinationService:_roleInfoFor(userId: number): (any?, any?)
	local assignment = self.Board:GetRoleAssignment(userId)
	if assignment == nil then
		return nil, nil
	end
	local catalog = self.Catalog
	if catalog == nil then
		return assignment.RoleId, nil
	end
	local role = catalog.Get(assignment.RoleId)
	return assignment.RoleId, role
end

function CrewCoordinationService:_onLeaseChanged(_event: string, _lease: any, _reason: string?): ()
	self:_broadcastState()
end

function CrewCoordinationService:_onHelmLeaseEvent(_event: string, _holderUserId: any, generation: any, _reason: any): ()
	if isPositiveUserId(generation) and generation > self.LastHelmEpoch then
		self.LastHelmEpoch = generation
	end
	local callback = self.Ctx.OnHelmLeaseChanged
	if type(callback) == "function" then
		pcall(callback, _event, _holderUserId, generation, _reason)
	end
end

function CrewCoordinationService:ResetForVoyage(sessionId: any, seed: any?): boolean
	if not self:_configOk() then
		return false
	end
	if not isNonEmptyString(sessionId, 64) then
		return false
	end
	local now = self:_now(nil)
	local previousSession = self.SessionId
	if previousSession ~= nil and previousSession ~= sessionId then
		self.Leases:ResetForVoyage(previousSession, now)
	end
	self.Leases:ResetForVoyage(nil, now)
	self.SessionId = sessionId
	self.Board:Reset(sessionId)
	self.RemovedPlayers = {}
	self.BlockedReconnects = {}
	self.HelmTransfers = 0
	self.LastHelmEpoch = 0
	-- Seed the roster from players already validated for this session.
	for _, player in ipairs(self:_crewPlayers()) do
		self:_addOrReconnectMember(player, now, true)
	end
	self:_bumpRevision()
	if self.Ctx.CleanupRegistry ~= nil and type(self.Ctx.CleanupRegistry.Register) == "function" then
		local capturedSession = sessionId
		pcall(function()
			self.Ctx.CleanupRegistry:Register(sessionId, "CrewCoordination", function()
				if self.SessionId == capturedSession then
					self:ClearSession()
				end
			end)
		end)
	end
	local callback = self.Ctx.OnCrewStateChanged
	if type(callback) == "function" then
		pcall(callback, "Reset", self:GetSnapshot(now))
	end
	self:_broadcastState(now)
	return true
end

function CrewCoordinationService:ClearSession(): ()
	local now = self:_now(nil)
	if self.Leases ~= nil then
		self.Leases:ResetForVoyage(self.SessionId, now)
		if self.Leases.ResetForVoyage ~= nil and self.SessionId == nil then
			self.Leases:ResetForVoyage(nil, now)
		end
	end
	if self.Board ~= nil then
		self.Board:Reset(nil)
	end
	self.SessionId = nil
	self.RemovedPlayers = {}
	self.BlockedReconnects = {}
	self:_bumpRevision()
	self:_broadcastState(now)
end

function CrewCoordinationService:_addOrReconnectMember(player: any, now: number, silent: boolean?): (boolean, string?, any?)
	local userId = playerUserId(player)
	if userId == nil then
		return false, "InvalidPlayer", nil
	end
	if self.BlockedReconnects[userId] == true then
		return false, "SessionExpired", nil
	end
	if self.Board:IsMember(userId) then
		return true, nil, self.Board:GetSnapshot(now)
	end
	local displayName = playerDisplayName(player, userId)
	local disconnected = self.Board:GetDisconnectedRecord(userId)
	if disconnected ~= nil then
		if now > disconnected.GraceUntil then
			self.BlockedReconnects[userId] = true
			return false, "GraceExpired", nil
		end
		local ok, reason, snapshot = self.Board:ReconnectMember(userId, displayName, now)
		if not ok then
			if reason == "GraceExpired" then
				self.BlockedReconnects[userId] = true
			end
			return false, reason or "ReconnectFailed", nil
		end
		if not silent then
			self:_bumpRevision()
			self:_broadcastState(now)
		end
		return true, nil, snapshot
	end
	local added, addReason = self.Board:AddMember(userId, displayName, now)
	if not added then
		return false, addReason or "AddFailed", nil
	end
	if not silent then
		self:_bumpRevision()
		self:_broadcastState(now)
	end
	return true, nil, self.Board:GetSnapshot(now)
end

function CrewCoordinationService:AddPlayer(player: any, opts: any?): (boolean, any)
	if not self:_configOk() then
		return false, "ConfigurationMissing"
	end
	local sessionId = self:_playerSessionId(player)
	if self.SessionId == nil then
		if sessionId == nil then
			return false, "NoSession"
		end
		self:ResetForVoyage(sessionId)
	elseif sessionId ~= nil and sessionId ~= self.SessionId then
		return false, "WrongSession"
	end
	local now = self:_now(type(opts) == "table" and opts.Now or nil)
	local ok, reason, snapshot = self:_addOrReconnectMember(player, now, false)
	if not ok then
		return false, reason
	end
	if type(opts) == "table" and opts.SendSnapshot ~= false then
		self:SendSnapshot(player)
	end
	return true, snapshot
end

function CrewCoordinationService:RemovePlayer(player: any, opts: any?): (boolean, any?)
	if not self:_configOk() then
		return false, nil
	end
	local userId = playerUserId(player)
	if userId == nil then
		return false, nil
	end
	local options = if type(opts) == "table" then opts else {}
	local now = self:_now(options.Now)
	local grace = if isFiniteNumber(options.GraceSeconds) then options.GraceSeconds else CrewCoordinationService.DisconnectGraceSeconds
	self.Leases:RemovePlayer(userId, now)
	local removed, info = self.Board:RemoveMember(userId, now, grace)
	if not removed then
		return false, nil
	end
	self.RemovedPlayers[userId] = {
		UserId = userId,
		RemovedAt = now,
		GraceUntil = if type(info) == "table" then info.GraceUntil else now + grace,
	}
	self:_bumpRevision()
	local callback = self.Ctx.OnCrewStateChanged
	if type(callback) == "function" then
		pcall(callback, "PlayerRemoved", self:GetSnapshot(now))
	end
	self:_broadcastState(now)
	return true, info
end

function CrewCoordinationService:ReconnectPlayer(player: any, opts: any?): (boolean, any)
	if not self:_configOk() then
		return false, "ConfigurationMissing"
	end
	local userId = playerUserId(player)
	if userId == nil then
		return false, "InvalidPlayer"
	end
	local now = self:_now(type(opts) == "table" and opts.Now or nil)
	local ok, reason, snapshot = self:_addOrReconnectMember(player, now, false)
	if not ok then
		return false, reason
	end
	self.RemovedPlayers[userId] = nil
	if type(opts) == "table" and opts.SendSnapshot ~= false then
		self:SendSnapshot(player)
	end
	return true, snapshot
end

function CrewCoordinationService:_requireMember(player: any): (number?, string?)
	local userId = playerUserId(player)
	if userId == nil then
		return nil, "InvalidPlayer"
	end
	local sessionId = self:_playerSessionId(player)
	if self.SessionId == nil or (sessionId ~= nil and sessionId ~= self.SessionId) then
		return nil, "WrongSession"
	end
	if not self.Board:IsMember(userId) then
		return nil, "NotCrewMember"
	end
	return userId, nil
end

function CrewCoordinationService:SetRole(player: any, roleId: any, opts: any?): (boolean, any)
	if not self:_configOk() then
		return false, "ConfigurationMissing"
	end
	local userId, reason = self:_requireMember(player)
	if userId == nil then
		return false, reason
	end
	if self.Catalog ~= nil and type(self.Catalog.NormalizeRoleId) == "function" and self.Catalog.NormalizeRoleId(roleId) == nil then
		return false, "UnknownRole"
	end
	local now = self:_now(type(opts) == "table" and opts.Now or nil)
	local ok, setReason = self.Board:SetRole(userId, roleId, now, "Player")
	if not ok then
		return false, setReason
	end
	-- Reflect role on any active lease held by that player.
	local roleId = self.Board:GetRoleAssignment(userId)
	local _, role = self:_roleInfoFor(userId)
	if self.Leases.Leases ~= nil then
		for _, lease in ipairs(self.Leases:GetLeasesForUser(userId, now)) do
			local live = self.Leases.Leases[lease.StationId]
			if live ~= nil then
				live.RoleId = if roleId ~= nil then roleId.RoleId else nil
				live.RoleShortLabel = role ~= nil and role.DisplayName or nil
				live.Revision += 1
			end
		end
	end
	self:_bumpRevision()
	local callback = self.Ctx.OnCrewStateChanged
	if type(callback) == "function" then
		pcall(callback, "RoleChanged", self:GetSnapshot(now))
	end
	self:_broadcastState(now)
	return true, self.Board:GetRoleAssignment(userId)
end

function CrewCoordinationService:ClearRole(player: any, opts: any?): (boolean, any)
	if not self:_configOk() then
		return false, "ConfigurationMissing"
	end
	local userId, reason = self:_requireMember(player)
	if userId == nil then
		return false, reason
	end
	local now = self:_now(type(opts) == "table" and opts.Now or nil)
	local ok, clearReason = self.Board:ClearRole(userId, now)
	if not ok then
		return false, clearReason
	end
	self:_bumpRevision()
	self:_broadcastState(now)
	return true, self.Board:GetRoleAssignment(userId)
end

function CrewCoordinationService:RefreshRoleSuggestions(context: any?, opts: any?): (boolean, any)
	if not self:_configOk() then
		return false, "ConfigurationMissing"
	end
	local now = self:_now(type(opts) == "table" and opts.Now or nil)
	local suggestions = self.Board:ComputeRoleSuggestions(context, now)
	self:_bumpRevision()
	self:_broadcastState(now)
	return true, suggestions
end

function CrewCoordinationService:SuggestRoleForSignal(player: any, signalId: any): string?
	if self.Catalog == nil or type(self.Catalog.GetRolesForSignal) ~= "function" then
		return nil
	end
	local roles = self.Catalog.GetRolesForSignal(signalId)
	if type(roles) ~= "table" or #roles == 0 then
		return nil
	end
	local userId = playerUserId(player)
	if userId ~= nil then
		local assignment = self.Board ~= nil and self.Board:GetRoleAssignment(userId) or nil
		if assignment ~= nil then
			for _, roleId in ipairs(roles) do
				if roleId == assignment.RoleId then
					return roleId
				end
			end
		end
	end
	-- Prefer a role nobody on the crew currently holds.
	local held = {}
	if self.Board ~= nil then
		for _, assignment in pairs(self.Board.Roles or {}) do
			held[assignment.RoleId] = true
		end
	end
	for _, roleId in ipairs(roles) do
		if held[roleId] ~= true then
			return roleId
		end
	end
	return roles[1]
end

function CrewCoordinationService:SetWaypoint(player: any, input: any, opts: any?): (boolean, any)
	if not self:_configOk() then
		return false, "ConfigurationMissing"
	end
	local userId, reason = self:_requireMember(player)
	if userId == nil then
		return false, reason
	end
	if type(input) ~= "table" then
		return false, "InvalidWaypoint"
	end
	local now = self:_now(type(opts) == "table" and opts.Now or nil)
	local payload = {
		Label = input.Label,
		Position = input.Position,
		POIId = input.POIId,
		ObjectiveId = input.ObjectiveId,
		TTLSeconds = input.TTLSeconds,
	}
	local ok, waypoint, setReason = self.Board:SetWaypoint(userId, payload, now)
	if not ok then
		return false, setReason
	end
	self:_bumpRevision()
	local callback = self.Ctx.OnCrewStateChanged
	if type(callback) == "function" then
		pcall(callback, "WaypointSet", self:GetSnapshot(now))
	end
	self:_broadcastState(now)
	return true, waypoint
end

function CrewCoordinationService:ClearWaypoint(player: any, opts: any?): (boolean, string?)
	if not self:_configOk() then
		return false, "ConfigurationMissing"
	end
	local userId, reason = self:_requireMember(player)
	if userId == nil then
		return false, reason
	end
	local now = self:_now(type(opts) == "table" and opts.Now or nil)
	local cleared = self.Board:ClearWaypoint(userId)
	if not cleared then
		return false, "NoWaypoint"
	end
	self:_bumpRevision()
	self:_broadcastState(now)
	return true, nil
end

function CrewCoordinationService:GetWaypoints(now: any?): { any }
	if not self:_configOk() then
		return {}
	end
	return self.Board:GetWaypoints(self:_now(now))
end

function CrewCoordinationService:UpsertTask(taskId: any, task: any, opts: any?): (boolean, any)
	if not self:_configOk() then
		return false, "ConfigurationMissing"
	end
	local now = self:_now(type(opts) == "table" and opts.Now or nil)
	local ok, record, reason = self.Board:UpsertTask(taskId, task, now)
	if not ok then
		return false, reason
	end
	self:_bumpRevision()
	self:_broadcastState(now)
	return true, record
end

function CrewCoordinationService:RemoveTask(taskId: any, opts: any?): (boolean, string?)
	if not self:_configOk() then
		return false, "ConfigurationMissing"
	end
	local now = self:_now(type(opts) == "table" and opts.Now or nil)
	local removed = self.Board:RemoveTask(taskId)
	if not removed then
		return false, "UnknownTask"
	end
	self:_bumpRevision()
	self:_broadcastState(now)
	return true, nil
end

function CrewCoordinationService:GetTaskBoard(now: any?): { any }
	if not self:_configOk() then
		return {}
	end
	return self.Board:GetTaskBoard(self:_now(now))
end

-- Sync the compact board from an authoritative objective snapshot (Director
-- / objective service may call this on change). Does not create objectives.
function CrewCoordinationService:SyncObjectiveTask(objective: any, opts: any?): boolean
	if not self:_configOk() or type(objective) ~= "table" or type(objective.ObjectiveInstanceId) ~= "string" then
		return false
	end
	local now = self:_now(type(opts) == "table" and opts.Now or nil)
	local taskId = "Obj_" .. objective.ObjectiveInstanceId
	local terminal = objective.State == "Completed" or objective.State == "Failed" or objective.State == "Expired"
	local status = "Active"
	if objective.State == "Completed" then
		status = "Done"
	elseif terminal then
		status = "Failed"
	end
	local title = tostring(objective.DisplayName or objective.ObjectiveId or "Objective")
	local body = ""
	if objective.State == "Offered" then
		body = "Accept the objective from the chart/objective board."
	else
		body = string.format("%d / %d", tonumber(objective.Progress) or 0, tonumber(objective.Target) or 1)
	end
	local ok = self.Board:UpsertTask(taskId, {
		Kind = "Objective",
		Title = title,
		Body = body,
		Progress = tonumber(objective.Progress) or 0,
		Target = tonumber(objective.Target) or 1,
		Status = status,
		Priority = 1,
		ObjectiveInstanceId = objective.ObjectiveInstanceId,
		ExpiresAt = objective.ExpiresAt,
	}, now)
	if ok then
		self:_bumpRevision()
		self:_broadcastState(now)
	end
	return ok
end

function CrewCoordinationService:RecordContribution(actor: any, kind: any, amount: any, refId: any?, opts: any?): (boolean, any)
	if not self:_configOk() then
		return false, "ConfigurationMissing"
	end
	local userId = playerUserId(actor)
	if userId == nil then
		return false, "InvalidActor"
	end
	local sessionId = self:_playerSessionId(actor)
	if sessionId ~= nil and sessionId ~= self.SessionId then
		return false, "WrongSession"
	end
	if self.SessionId == nil then
		return false, "NoSession"
	end
	local now = self:_now(type(opts) == "table" and opts.Now or nil)
	if not self.Board:IsMember(userId) then
		return false, "NotCrewMember"
	end
	local ok, reason, record = self.Board:RecordContribution(userId, kind, amount, refId, now)
	if not ok then
		return false, reason
	end
	self:_bumpRevision()
	local callback = self.Ctx.OnCrewStateChanged
	if type(callback) == "function" then
		pcall(callback, "Contribution", self:GetSnapshot(now))
	end
	return true, record
end

function CrewCoordinationService:GetContributions(): { any }
	if not self:_configOk() then
		return {}
	end
	return self.Board:GetContributions()
end

function CrewCoordinationService:_stationAccessError(player: any, stationId: string): string?
	local validator = self.Ctx.ValidateStationAccess
	if type(validator) == "function" then
		local ok, allowed, reason = pcall(validator, self.SessionId, stationId, player)
		if ok and allowed ~= true then
			return if type(reason) == "string" then reason else "StationAccessDenied"
		end
	end
	local stations = self.Ctx.Stations
	if stations == nil then
		return nil
	end
	if stationId == "Helm" then
		if type(stations.IsHelmSeated) == "function" then
			local ok, seated = pcall(stations.IsHelmSeated, stations, player)
			if not ok or seated ~= true then
				return "NotSeatedAtHelm"
			end
		end
		return nil
	end
	if type(stations.IsNearStationPhysical) == "function" then
		local ok, near = pcall(stations.IsNearStationPhysical, stations, player, stationId)
		if not ok or near ~= true then
			if type(stations.IsNearStation) == "function" then
				local ok2, near2 = pcall(stations.IsNearStation, stations, player, stationId)
				if not ok2 or near2 ~= true then
					return "NotNearStation"
				end
			else
				return "NotNearStation"
			end
		end
	elseif type(stations.IsNearStation) == "function" then
		local ok, near = pcall(stations.IsNearStation, stations, player, stationId)
		if not ok or near ~= true then
			return "NotNearStation"
		end
	end
	return nil
end

function CrewCoordinationService:RequestStationLease(player: any, stationId: any, opts: any?): (boolean, any)
	if not self:_configOk() then
		return false, "ConfigurationMissing"
	end
	local userId, memberReason = self:_requireMember(player)
	if userId == nil then
		return false, memberReason
	end
	if not isNonEmptyString(stationId, CrewCoordinationService.MaxStationIdLength) then
		return false, "UnknownStation"
	end
	local canonical = self.Leases:ResolveStationId(stationId)
	if canonical == nil then
		return false, "UnknownStation"
	end
	local accessReason = self:_stationAccessError(player, canonical)
	if accessReason ~= nil then
		return false, accessReason
	end
	local now = self:_now(type(opts) == "table" and opts.Now or nil)
	local roleId, role = self:_roleInfoFor(userId)
	local ok, result = self.Leases:Acquire(self.SessionId, canonical, userId, now, {
		DisplayName = playerDisplayName(player, userId),
		RoleId = roleId,
		RoleShortLabel = role ~= nil and role.DisplayName or nil,
		TTLSeconds = if type(opts) == "table" then opts.TTLSeconds else nil,
		ValidateUser = function(sessionId: string, leaseUserId: number)
			return sessionId == self.SessionId and self.Board:IsMember(leaseUserId)
		end,
	})
	if not ok then
		return false, result
	end
	self:_bumpRevision()
	self:_broadcastState(now)
	return true, result
end

function CrewCoordinationService:RenewStationLease(player: any, stationId: any, generation: any?, opts: any?): (boolean, any)
	if not self:_configOk() then
		return false, "ConfigurationMissing"
	end
	local userId, reason = self:_requireMember(player)
	if userId == nil then
		return false, reason
	end
	if not isNonEmptyString(stationId, CrewCoordinationService.MaxStationIdLength) then
		return false, "UnknownStation"
	end
	local now = self:_now(type(opts) == "table" and opts.Now or nil)
	local ok, result = self.Leases:Renew(self.SessionId, stationId, userId, now, generation, opts)
	if not ok then
		return false, result
	end
	self:_bumpRevision()
	self:_broadcastState(now)
	return true, result
end

function CrewCoordinationService:ReleaseStationLease(player: any, stationId: any?, opts: any?): (boolean, any)
	if not self:_configOk() then
		return false, "ConfigurationMissing"
	end
	local userId, memberReason = self:_requireMember(player)
	if userId == nil then
		return false, memberReason
	end
	local now = self:_now(type(opts) == "table" and opts.Now or nil)
	local released = 0
	if isNonEmptyString(stationId, CrewCoordinationService.MaxStationIdLength) then
		local ok, reason = self.Leases:Release(self.SessionId, stationId, userId, now, type(opts) == "table" and opts.Generation or nil, "Released")
		if not ok then
			return false, reason
		end
		released = 1
	else
		for _, lease in ipairs(self.Leases:GetLeasesForUser(userId, now)) do
			local ok = self.Leases:Release(self.SessionId, lease.StationId, userId, now, nil, "Released")
			if ok then
				released += 1
			end
		end
	end
	if released > 0 then
		self:_bumpRevision()
		self:_broadcastState(now)
	end
	return released > 0, released
end

function CrewCoordinationService:ValidateStationLease(player: any, stationId: any, generation: any?, opts: any?): (boolean, string?)
	if not self:_configOk() then
		return false, "ConfigurationMissing"
	end
	local userId = playerUserId(player)
	if userId == nil then
		return false, "InvalidPlayer"
	end
	local now = self:_now(type(opts) == "table" and opts.Now or nil)
	return self.Leases:Validate(self.SessionId, stationId, userId, generation, now)
end

function CrewCoordinationService:ValidateHelmEpoch(player: any, generation: any, opts: any?): (boolean, string?)
	if not self:_configOk() then
		return false, "ConfigurationMissing"
	end
	local userId = playerUserId(player)
	if userId == nil then
		return false, "InvalidPlayer"
	end
	local now = self:_now(type(opts) == "table" and opts.Now or nil)
	return self.Leases:ValidateHelmEpoch(self.SessionId, userId, generation, now)
end

function CrewCoordinationService:GetStationOccupancy(now: any?): { any }
	if not self:_configOk() then
		return {}
	end
	return self.Leases:GetVisibleOccupancy(self.SessionId, self:_now(now))
end

function CrewCoordinationService:GetStationSummary(now: any?): { [string]: any }
	if not self:_configOk() then
		return {}
	end
	return self.Leases:GetSummary(self.SessionId, self:_now(now))
end

function CrewCoordinationService:GetHelmOccupant(now: any?): number?
	if not self:_configOk() then
		return nil
	end
	local lease = self.Leases:GetLease("Helm", self:_now(now))
	if lease == nil or lease.SessionId ~= self.SessionId then
		return nil
	end
	return lease.UserId
end

function CrewCoordinationService:GetSnapshot(now: any?): any
	local timestamp = self:_now(now)
	if not self:_configOk() then
		return {
			Type = "CrewState",
			SessionId = self.SessionId,
			Revision = self.Revision,
			ServerTime = timestamp,
			Available = false,
		}
	end
	local board = self.Board:GetSnapshot(timestamp)
	local occupancy = self.Leases:GetVisibleOccupancy(self.SessionId, timestamp)
	local stationSummary = self.Leases:GetSummary(self.SessionId, timestamp)
	return {
		Type = "CrewState",
		Available = true,
		SessionId = self.SessionId,
		Revision = self.Revision,
		ServerTime = timestamp,
		BoardRevision = self.Board:GetRevision(),
		Crew = board,
		Occupancy = occupancy,
		StationSummary = stationSummary,
		HelmGeneration = self.Leases.HelmGeneration,
	}
end

function CrewCoordinationService:_broadcastState(now: any?): ()
	local remotes = self.Ctx.Remotes
	if remotes == nil or remotes.CrewCoordinationState == nil then
		return
	end
	if self.SessionId == nil then
		return
	end
	local snapshot = self:GetSnapshot(now)
	for _, player in ipairs(self:_crewPlayers()) do
		pcall(function()
			remotes.CrewCoordinationState:FireClient(player, snapshot)
		end)
	end
end

function CrewCoordinationService:SendSnapshot(player: any): boolean
	local remotes = self.Ctx.Remotes
	if remotes == nil or remotes.CrewCoordinationState == nil or self.SessionId == nil then
		return false
	end
	local sessionId = self:_playerSessionId(player)
	if sessionId == nil or sessionId ~= self.SessionId then
		return false
	end
	local userId = playerUserId(player)
	if userId == nil or not self.Board:IsMember(userId) then
		return false
	end
	local snapshot = self:GetSnapshot()
	local sent = false
	pcall(function()
		remotes.CrewCoordinationState:FireClient(player, snapshot)
		sent = true
	end)
	return sent
end

function CrewCoordinationService:_rateAllowed(player: any, now: number): boolean
	local userId = playerUserId(player)
	if userId == nil then
		return false
	end
	if self.CoordinationRate == nil and self.RateLimiterNew ~= nil then
		local ok, limiter = pcall(self.RateLimiterNew, 10, 20)
		if ok then
			self.CoordinationRate = limiter
		end
	end
	if self.CoordinationRate ~= nil then
		local ok, allowed = pcall(function()
			return self.CoordinationRate:Allow(userId, now)
		end)
		return ok and allowed == true
	end
	-- Minimal fallback: 20 requests per 10 s window.
	local bucket = self.RateLimits[userId]
	if bucket == nil or now - bucket.Start >= 10 then
		self.RateLimits[userId] = { Start = now, Count = 1 }
		return true
	end
	if bucket.Count >= 20 then
		return false
	end
	bucket.Count += 1
	return true
end

local function sanitizeRemoteWaypoint(input: any): any?
	if type(input) ~= "table" then
		return nil
	end
	local position = input.Position
	if type(position) ~= "table" then
		return nil
	end
	local x, y, z = tonumber(position.X), tonumber(position.Y), tonumber(position.Z)
	if not isFiniteNumber(x) or not isFiniteNumber(y) or not isFiniteNumber(z) then
		return nil
	end
	-- Bound replicated waypoint coordinates to the playable ocean/world volume.
	if math.abs(x) > 5000 or math.abs(z) > 5000 or math.abs(y) > 2000 then
		return nil
	end
	if input.Label ~= nil and (type(input.Label) ~= "string" or #input.Label > CrewCoordinationService.MaxLabelLength) then
		return nil
	end
	if input.POIId ~= nil and (type(input.POIId) ~= "string" or #input.POIId > 32) then
		return nil
	end
	if input.ObjectiveId ~= nil and (type(input.ObjectiveId) ~= "string" or #input.ObjectiveId > 48) then
		return nil
	end
	if input.TTLSeconds ~= nil and not isFiniteNumber(input.TTLSeconds) then
		return nil
	end
	return {
		Label = input.Label or "Crew waypoint",
		Position = { X = x, Y = y, Z = z },
		POIId = input.POIId,
		ObjectiveId = input.ObjectiveId,
		TTLSeconds = input.TTLSeconds,
	}
end

-- Remote request handler (optional CrewCoordinationRequest). Payload is a
-- small allowlisted action table; contributions/rewards are never accepted
-- from clients.
function CrewCoordinationService:HandleRequest(player: any, payload: any): (boolean, string?)
	if not self:_configOk() then
		return false, "ConfigurationMissing"
	end
	if type(payload) ~= "table" then
		return false, "InvalidPayload"
	end
	local action = payload.Action
	if type(action) ~= "string" or CrewCoordinationService.RemoteActions[action] ~= true then
		return false, "UnknownAction"
	end
	local now = self:_now(nil)
	if not self:_rateAllowed(player, now) then
		return false, "RateLimited"
	end
	if action == "SetRole" then
		if type(payload.RoleId) ~= "string" or #payload.RoleId < 1 or #payload.RoleId > 32 then
			return false, "InvalidRole"
		end
		local ok, result = self:SetRole(player, payload.RoleId, { Now = now })
		return ok, if ok then nil else tostring(result)
	elseif action == "ClearRole" then
		local ok, result = self:ClearRole(player, { Now = now })
		return ok, if ok then nil else tostring(result)
	elseif action == "SetWaypoint" then
		local waypoint = sanitizeRemoteWaypoint(payload)
		if waypoint == nil then
			return false, "InvalidWaypoint"
		end
		local ok, result = self:SetWaypoint(player, waypoint, { Now = now })
		return ok, if ok then nil else tostring(result)
	elseif action == "ClearWaypoint" then
		local ok, result = self:ClearWaypoint(player, { Now = now })
		return ok, result
	elseif action == "AcquireStation" then
		if type(payload.StationId) ~= "string" or #payload.StationId < 1 or #payload.StationId > CrewCoordinationService.MaxStationIdLength then
			return false, "InvalidStation"
		end
		local ok, result = self:RequestStationLease(player, payload.StationId, { Now = now })
		return ok, if ok then nil else tostring(result)
	elseif action == "RenewStation" then
		if type(payload.StationId) ~= "string" or #payload.StationId < 1 or #payload.StationId > CrewCoordinationService.MaxStationIdLength then
			return false, "InvalidStation"
		end
		if payload.Generation ~= nil and (not isFiniteInteger(payload.Generation) or payload.Generation < 1) then
			return false, "InvalidGeneration"
		end
		local ok, result = self:RenewStationLease(player, payload.StationId, payload.Generation, { Now = now })
		return ok, if ok then nil else tostring(result)
	elseif action == "ReleaseStation" then
		local stationId = payload.StationId
		if stationId ~= nil and (type(stationId) ~= "string" or #stationId < 1 or #stationId > CrewCoordinationService.MaxStationIdLength) then
			return false, "InvalidStation"
		end
		local ok, result = self:ReleaseStationLease(player, stationId, { Now = now })
		return ok, if ok then nil else tostring(result)
	elseif action == "RequestSnapshot" then
		local sent = self:SendSnapshot(player)
		return sent, if sent then nil else "NoStateRemote"
	end
	return false, "UnknownAction"
end

function CrewCoordinationService:_syncCrewFromVoyage(now: number): boolean
	if self.SessionId == nil or self.Ctx.AutoSyncCrew == false then
		return false
	end
	local serviceUtil = self.Ctx.ServiceUtil
	if serviceUtil == nil or type(serviceUtil.getCrewPlayersInSession) ~= "function" then
		return false
	end
	local ok, players = pcall(serviceUtil.getCrewPlayersInSession, self.SessionId)
	if not ok or type(players) ~= "table" then
		return false
	end
	local changed = false
	local present = {}
	for _, player in ipairs(players) do
		local userId = playerUserId(player)
		if userId ~= nil then
			present[userId] = true
			if self.RemovedPlayers[userId] == nil and self.BlockedReconnects[userId] ~= true then
				if not self.Board:IsMember(userId) then
					local added = self:_addOrReconnectMember(player, now, true)
					if added then
						changed = true
					end
				end
			end
		end
	end
	-- Members no longer reported by the session roster (not disconnected by
	-- PlayerRemoving yet) are treated as having left.
	local members = self.Board:GetMemberList()
	for _, member in ipairs(members) do
		if present[member.UserId] ~= true and self.Board:GetDisconnectedRecord(member.UserId) == nil then
			-- Only remove when the roster lookup is authoritative (non-empty or
			-- a real session with zero connected players).
			if next(present) == nil then
				self:_removeMemberOnly(member.UserId, now, "RosterLeft")
				changed = true
			end
		end
	end
	return changed
end

function CrewCoordinationService:_removeMemberOnly(userId: number, now: number, reason: string): ()
	self.Leases:RemovePlayer(userId, now)
	self.Board:RemoveMember(userId, now, CrewCoordinationService.DisconnectGraceSeconds)
	self.RemovedPlayers[userId] = { UserId = userId, RemovedAt = now, Reason = reason }
end

function CrewCoordinationService:_syncHelmWithStations(now: number): boolean
	local stations = self.Ctx.Stations
	if stations == nil or type(stations.IsHelmSeated) ~= "function" then
		return false
	end
	local changed = false
	local current = self.Leases:GetLease("Helm", now)
	if current ~= nil and current.SessionId == self.SessionId then
		local holder = self:_findPlayerByUserId(current.UserId)
		local seated = false
		if holder ~= nil then
			local ok, result = pcall(stations.IsHelmSeated, stations, holder)
			seated = ok and result == true
		end
		if not seated then
			local ok = self.Leases:Release(self.SessionId, "Helm", current.UserId, now, nil, "LeftHelm")
			changed = ok or changed
		end
		return changed
	end
	if current ~= nil and current.SessionId ~= self.SessionId then
		return false
	end
	if self.Ctx.AutoAcquireHelm == false then
		return false
	end
	for _, player in ipairs(self:_crewPlayers()) do
		local userId = playerUserId(player)
		if userId ~= nil and self.Board:IsMember(userId) then
			local ok, seated = pcall(stations.IsHelmSeated, stations, player)
			if ok and seated == true then
				local roleId, role = self:_roleInfoFor(userId)
				local acquired = self.Leases:Acquire(self.SessionId, "Helm", userId, now, {
					DisplayName = playerDisplayName(player, userId),
					RoleId = roleId,
					RoleShortLabel = role ~= nil and role.DisplayName or nil,
				})
				if acquired then
					changed = true
				end
				break
			end
		end
	end
	return changed
end

-- Bounded work per call; safe to call from an existing tick or from Start()'s
-- throttled heartbeat (0.5 s).
function CrewCoordinationService:Step(dt: number?, now: any?): ()
	if not self:_configOk() then
		return
	end
	local timestamp = self:_now(now)
	local changed = false
	local expired = self.Leases:Expire(timestamp)
	if #expired > 0 then
		changed = true
	end
	local tick = self.Board:Tick(timestamp)
	if tick.ExpiredWaypoints > 0 or tick.ExpiredTasks > 0 or tick.ExpiredDisconnected > 0 then
		changed = true
	end
	if self:_syncCrewFromVoyage(timestamp) then
		changed = true
	end
	if self:_syncHelmWithStations(timestamp) then
		changed = true
	end
	if changed then
		self:_bumpRevision()
		self:_broadcastState(timestamp)
	end
end

function CrewCoordinationService:_onVoyagePhaseChanged(phase: any): ()
	if type(phase) ~= "string" then
		return
	end
	local now = self:_now(nil)
	if phase == "AwaitingValidatedPlayers" then
		if self.SessionId ~= nil then
			self:ClearSession()
		end
		return
	end
	if phase == "Debrief" or phase == "Aborted" or phase == "Closed" or phase == "RescuedAfterShipLoss" then
		if self.SessionId ~= nil then
			self.Leases:ResetForVoyage(self.SessionId, now)
			self:_bumpRevision()
			self:_broadcastState(now)
		end
	elseif phase == "TunnelPreparation" or phase == "Departing" or phase == "ReturningToTunnel" then
		if self.SessionId ~= nil then
			local released = self.Leases:ResetForVoyage(self.SessionId, now)
			if released > 0 then
				self:_bumpRevision()
				self:_broadcastState(now)
			end
		end
	end
end

function CrewCoordinationService:_syncSessionAttributes(): ()
	if Workspace == nil then
		return
	end
	local sessionId = Workspace:GetAttribute("TT_VoyageSessionId")
	local phase = Workspace:GetAttribute("TT_VoyagePhase")
	if isNonEmptyString(sessionId, 64) then
		if self.SessionId == nil then
			self:ResetForVoyage(sessionId, Workspace:GetAttribute("TT_VoyageSeed"))
		elseif sessionId ~= self.SessionId and (phase == "ActiveVoyage" or phase == "Departing" or phase == "TunnelPreparation") then
			self:ResetForVoyage(sessionId, Workspace:GetAttribute("TT_VoyageSeed"))
		end
	end
	self:_onVoyagePhaseChanged(phase)
end

function CrewCoordinationService:Start(): ()
	if self.Started or not self:_configOk() then
		return
	end
	self.Started = true
	self.CoordinationRate = nil
	local remotes = self.Ctx.Remotes
	if remotes ~= nil and remotes.CrewCoordinationRequest ~= nil and self.RequestConnection == nil then
		local ok = pcall(function()
			self.RequestConnection = remotes.CrewCoordinationRequest.OnServerEvent:Connect(function(player, payload)
				if player == nil or player.Parent ~= Players then
					return
				end
				if type(payload) ~= "table" then
					return
				end
				if type(payload.Action) ~= "string" or #payload.Action < 1 or #payload.Action > 32 then
					return
				end
				pcall(function()
					self:HandleRequest(player, payload)
				end)
			end)
		end)
		if not ok then
			self.RequestConnection = nil
		end
	end
	if Players ~= nil and self.Ctx.AutoBindPlayers ~= false then
		local okRemove = pcall(function()
			table.insert(self.PlayerConnections, Players.PlayerRemoving:Connect(function(player)
				pcall(function()
					self:RemovePlayer(player)
				end)
			end))
		end)
		if not okRemove then
			-- Non-fatal: bootstrap calls RemovePlayer directly.
		end
	end
	if Workspace ~= nil and self.Ctx.AutoBindVoyage ~= false then
		for _, attribute in ipairs({ "TT_VoyageSessionId", "TT_VoyagePhase" }) do
			pcall(function()
				table.insert(self.AttributeConnections, Workspace:GetAttributeChangedSignal(attribute):Connect(function()
					self:_syncSessionAttributes()
				end))
			end)
		end
		self:_syncSessionAttributes()
	end
	if RunService ~= nil and self.Ctx.AutoTick ~= false then
		pcall(function()
			self.HeartbeatConnection = RunService.Heartbeat:Connect(function(dt)
				self.Accum += math.clamp(tonumber(dt) or 0, 0, 0.5)
				if self.Accum < 0.5 then
					return
				end
				self.Accum = 0
				pcall(function()
					self:Step(0.5)
				end)
			end)
		end)
	end
end

function CrewCoordinationService:Stop(): ()
	self.Started = false
	if self.RequestConnection ~= nil then
		pcall(function()
			self.RequestConnection:Disconnect()
		end)
		self.RequestConnection = nil
	end
	if self.HeartbeatConnection ~= nil then
		pcall(function()
			self.HeartbeatConnection:Disconnect()
		end)
		self.HeartbeatConnection = nil
	end
	for _, connection in ipairs(self.AttributeConnections) do
		pcall(function()
			connection:Disconnect()
		end)
	end
	table.clear(self.AttributeConnections)
	for _, connection in ipairs(self.PlayerConnections) do
		pcall(function()
			connection:Disconnect()
		end)
	end
	table.clear(self.PlayerConnections)
	if self.Leases ~= nil then
		self.Leases:Stop()
	end
	if self.Board ~= nil then
		self.Board:Reset(nil)
	end
	self.SessionId = nil
	table.clear(self.RemovedPlayers)
	table.clear(self.RateLimits)
end

return CrewCoordinationService
