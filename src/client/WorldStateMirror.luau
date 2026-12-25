--!nonstrict
--[[
WorldStateMirror - single client-side mirror of the server-owned world snapshot.

Receives complete snapshots and monotonic durable state revisions through
WorldNetProtocol remotes. It never invents a seed, epoch, weather stage or
voyage phase: missing/mismatched server state keeps NetStateReady false and
requests a fresh snapshot with bounded backoff. Pure protocol validation lives
in WorldNetProtocol so Lune tests can cover both modules without Roblox APIs.
]]

local WorldNetProtocol = nil
do
	local ok, mod = pcall(function()
		if script ~= nil and script.Parent ~= nil then
			local shared = script.Parent
			local found = shared:FindFirstChild("WorldNetProtocol")
			if found ~= nil then
				return require(found)
			end
		end
		local rs = game:GetService("ReplicatedStorage")
		local shared = rs:FindFirstChild("OceanShared")
		return shared and require(shared:WaitForChild("WorldNetProtocol", 10))
	end)
	if ok and type(mod) == "table" then
		WorldNetProtocol = mod
	end
end
if WorldNetProtocol == nil then
	WorldNetProtocol = require("../shared/WorldNetProtocol")
end

local WorldStateMirror = {}
WorldStateMirror.__index = WorldStateMirror

WorldStateMirror.ProtocolVersion = WorldNetProtocol.Version
WorldStateMirror.DefaultRetrySeconds = 0.75
WorldStateMirror.DefaultMaxAttempts = 60
WorldStateMirror.DefaultRequestCooldown = 0.6

local function defaultNow(): number
	if game ~= nil then
		local ok, ws = pcall(function()
			return game:GetService("Workspace")
		end)
		if ok and ws ~= nil then
			local okNow, value = pcall(function()
				return ws:GetServerTimeNow()
			end)
			if okNow and type(value) == "number" then
				return value
			end
		end
	end
	return 0
end

local function defaultExpectedSessionId(): string?
	if game == nil then
		return nil
	end
	local ok, players = pcall(function()
		return game:GetService("Players")
	end)
	if not ok or players == nil then
		return nil
	end
	local player = players.LocalPlayer
	if player == nil then
		return nil
	end
	local id = player:GetAttribute("VoyageSessionId")
	if type(id) == "string" and #id >= 1 and #id <= 64 then
		return id
	end
	return nil
end

local function publishDiagnostics(self: any): ()
	if self.PublishDiagnostics == false or game == nil then
		return
	end
	local ok, ws = pcall(function()
		return game:GetService("Workspace")
	end)
	if not ok or ws == nil then
		return
	end
	pcall(function()
		ws:SetAttribute("NetStateReady", self.Ready == true)
		ws:SetAttribute("NetStateRevision", self.Revision)
		ws:SetAttribute("NetStateSessionId", self.SessionId)
		ws:SetAttribute("NetStateProtocol", WorldNetProtocol.Version)
	end)
end

--- opts:
---   snapshotRemote/changedRemote/requestRemote/eventRemote (RemoteEvent or nil)
---   getExpectedSessionId: () -> string?
---   now: () -> number (server synchronized time; tests may inject)
---   retrySeconds, maxAttempts, requestCooldown, autoRetry (bool)
---   onStateChanged: (state, mirror) -> ()
---   onScheduledEvent: (event, mirror) -> ()
---   publishDiagnostics: bool (default true when game exists)
function WorldStateMirror.new(opts: any?)
	opts = if type(opts) == "table" then opts else {}
	local self = setmetatable({}, WorldStateMirror)
	self.SnapshotRemote = opts.snapshotRemote
	self.ChangedRemote = opts.changedRemote
	self.RequestRemote = opts.requestRemote
	self.EventRemote = opts.eventRemote
	self.GetExpectedSessionId = if type(opts.getExpectedSessionId) == "function"
		then opts.getExpectedSessionId
		else defaultExpectedSessionId
	self.Now = if type(opts.now) == "function" then opts.now else defaultNow
	self.RetrySeconds = math.max(0.05, tonumber(opts.retrySeconds) or WorldStateMirror.DefaultRetrySeconds)
	self.MaxAttempts = math.max(1, math.floor(tonumber(opts.maxAttempts) or WorldStateMirror.DefaultMaxAttempts))
	self.RequestCooldown = math.max(0, tonumber(opts.requestCooldown) or WorldStateMirror.DefaultRequestCooldown)
	self.AutoRetry = opts.autoRetry ~= false
	self.OnStateChanged = if type(opts.onStateChanged) == "function" then opts.onStateChanged else nil
	self.OnScheduledEvent = if type(opts.onScheduledEvent) == "function" then opts.onScheduledEvent else nil
	self.PublishDiagnostics = opts.publishDiagnostics ~= false

	self.Ready = false
	self.SessionId = nil
	self.Revision = -1
	self.SnapshotSequence = -1
	self.ServerTime = 0
	self.State = nil
	self.Nonce = 0
	self.LastRequestAt = -math.huge
	self.Attempts = 0
	self.LastError = nil
	self.Connections = {}
	self.RequestToken = 0
	self.Destroyed = false
	self.ScheduledEvents = {}
	self._started = false
	self._pendingRetry = false
	self.Resyncing = false
	return self
end

function WorldStateMirror:_expectedSession(): string?
	local ok, value = pcall(self.GetExpectedSessionId)
	if ok and type(value) == "string" and #value >= 1 and #value <= 64 then
		return value
	end
	return nil
end

function WorldStateMirror:_fireChanged(): ()
	publishDiagnostics(self)
	if self.OnStateChanged ~= nil then
		local ok, err = pcall(self.OnStateChanged, self.State, self)
		if not ok then
			warn("[WorldStateMirror] onStateChanged failed: " .. tostring(err))
		end
	end
end

--- Accept a complete snapshot. Returns true only when it was applied.
function WorldStateMirror:acceptSnapshot(packet: any): (boolean, string)
	if self.Destroyed then
		return false, "Destroyed"
	end
	local expectedSession = self:_expectedSession()
	if expectedSession == nil then
		self.LastError = "SessionNotReady"
		return false, "SessionNotReady"
	end
	local ok, reason = WorldNetProtocol.applySnapshot(self, packet, expectedSession)
	if not ok then
		self.LastError = reason
		-- A snapshot for a new session replaces the old session; a stale
		-- duplicate/gap never rolls the current mirror backward.
		if reason == "StaleRevision" or reason == "DuplicateSnapshot" then
			return false, reason
		end
		if reason == "WrongSession" then
			-- The session attribute may not have replicated yet; keep retrying.
			return false, reason
		end
		return false, reason
	end
	self.Attempts = 0
	self._pendingRetry = false
	self.Resyncing = false
	self.LastError = nil
	self.ScheduledEvents = {}
	if type(packet.WorldEvents) == "table" then
		for _, event in pairs(packet.WorldEvents) do
			local eventId = WorldNetProtocol.sanitizeEventId(event.EventId)
			if eventId ~= nil then
				self.ScheduledEvents[eventId] = event
			end
		end
	end
	self.LastServerTimeDelta = self.Now() - (tonumber(packet.ServerTime) or 0)
	self:_fireChanged()
	return true, "Ok"
end

--- Apply one durable revision. Returns true only when applied.
function WorldStateMirror:acceptChanged(packet: any): (boolean, string)
	if self.Destroyed then
		return false, "Destroyed"
	end
	if not self.Ready or self.State == nil then
		self.LastError = "NotReady"
		if not self._pendingRetry and self:_expectedSession() ~= nil then
			self:requestSnapshot("NotReady")
		end
		return false, "NotReady"
	end
	local ok, reason = WorldNetProtocol.applyChanged(self, packet)
	if not ok then
		self.LastError = reason
		if reason == "RevisionGap" then
			self.Resyncing = true
			self._pendingRetry = false
			self.RequestToken += 1
			self:requestSnapshot("RevisionGap")
		end
		return false, reason
	end
	self.LastError = nil
	self:_fireChanged()
	return true, "Ok"
end

--- Accept a scheduled event descriptor and notify listeners. One-shot events
--- whose StartTime is already far in the past are not replayed for late joins.
function WorldStateMirror:acceptScheduledEvent(event: any): (boolean, string)
	if self.Destroyed then
		return false, "Destroyed"
	end
	if not self.Ready or self.State == nil then
		return false, "NotReady"
	end
	local ok, reason = WorldNetProtocol.validateWorldEvent(event, self.SessionId)
	if not ok then
		self.LastError = reason
		return false, reason
	end
	local eventId = WorldNetProtocol.sanitizeEventId(event.EventId)
	if eventId == nil then
		return false, "InvalidEventId"
	end
	local existing = self.ScheduledEvents[eventId]
	local revision = tonumber(event.Revision) or 0
	if existing ~= nil and revision <= (tonumber(existing.Revision) or 0) then
		return false, "DuplicateEvent"
	end
	self.ScheduledEvents[eventId] = event
	-- Late-join expiry: a one-shot whose end is already clearly in the past
	-- must not replay. Ongoing events (no Duration / still holding) are passed.
	local startTime = tonumber(event.StartTime) or 0
	local duration = tonumber(event.Duration)
	local now = self.Now()
	if duration ~= nil and duration > 0 and now - startTime > duration + 1.0 then
		return true, "ExpiredSkipped"
	end
	if self.OnScheduledEvent ~= nil then
		local okCb, err = pcall(self.OnScheduledEvent, event, self)
		if not okCb then
			warn("[WorldStateMirror] onScheduledEvent failed: " .. tostring(err))
		end
	end
	return true, "Ok"
end

--- Reset local readiness/session state before starting a new voyage phase.
function WorldStateMirror:resetForSession(): ()
	self.Ready = false
	self.SessionId = nil
	self.Revision = -1
	self.SnapshotSequence = -1
	self.ServerTime = 0
	self.State = nil
	self.Attempts = 0
	self._pendingRetry = false
	self.Resyncing = false
	self.RequestToken += 1
	self.ScheduledEvents = {}
	publishDiagnostics(self)
end

function WorldStateMirror:_requestOnce(reason: string?): boolean
	if self.Destroyed or self.RequestRemote == nil then
		return false
	end
	local now = self.Now()
	if now - self.LastRequestAt < self.RequestCooldown and reason == nil then
		return false
	end
	self.Nonce = (self.Nonce + 1) % 2147483648
	self.LastRequestAt = now
	self.Attempts += 1
	local ok = pcall(function()
		self.RequestRemote:FireServer(self.Nonce)
	end)
	if not ok then
		self.LastError = "RequestFailed"
		return false
	end
	return true
end

--- Request a fresh snapshot (initial join, resync after a revision gap, or
--- session reset). Retries with bounded backoff until a snapshot is applied.
function WorldStateMirror:_snapshotSettled(): boolean
	return self.Ready == true and self.Resyncing ~= true
end

function WorldStateMirror:requestSnapshot(reason: string?): boolean
	if self.Destroyed then
		return false
	end
	if self._pendingRetry then
		-- Coalesce calls; the active retry loop already owns the handshake.
		return false
	end
	self.Attempts = 0
	local token = self.RequestToken + 1
	self.RequestToken = token
	local firstOk = self:_requestOnce(reason)
	if not self.AutoRetry or self.RetrySeconds <= 0 then
		return firstOk
	end
	self._pendingRetry = true
	local function scheduleRetry()
		if self.Destroyed or self.RequestToken ~= token or self:_snapshotSettled() then
			self._pendingRetry = false
			return
		end
		if self.Attempts >= self.MaxAttempts then
			self._pendingRetry = false
			self.Resyncing = false
			self.LastError = "SnapshotTimeout"
			publishDiagnostics(self)
			return
		end
		local retryTask = task and task.delay or function(delay, fn)
			return fn()
		end
		retryTask(self.RetrySeconds, function()
			if self.Destroyed or self.RequestToken ~= token or self:_snapshotSettled() then
				self._pendingRetry = false
				return
			end
			self.LastRequestAt = -math.huge
			self:_requestOnce("Retry")
			if not self:_snapshotSettled() then
				scheduleRetry()
			else
				self._pendingRetry = false
			end
		end)
	end
	-- Also schedule retries during a resync while Ready remains true until the
	-- replacement snapshot arrives.
	if not self:_snapshotSettled() then
		scheduleRetry()
	end
	return firstOk
end

--- Connect snapshot/changed/event receivers and session watches, then request
--- the first authoritative snapshot. Safe to call once.
function WorldStateMirror:start(): boolean
	if self._started or self.Destroyed then
		return self._started
	end
	self._started = true
	if self.SnapshotRemote ~= nil then
		table.insert(self.Connections, self.SnapshotRemote.OnClientEvent:Connect(function(packet)
			self:acceptSnapshot(packet)
		end))
	end
	if self.ChangedRemote ~= nil then
		table.insert(self.Connections, self.ChangedRemote.OnClientEvent:Connect(function(packet)
			self:acceptChanged(packet)
		end))
	end
	if self.EventRemote ~= nil then
		table.insert(self.Connections, self.EventRemote.OnClientEvent:Connect(function(event)
			self:acceptScheduledEvent(event)
		end))
	end
	if game ~= nil then
		local ok, players = pcall(function()
			return game:GetService("Players")
		end)
		local player = if ok and players ~= nil then players.LocalPlayer else nil
		if player ~= nil then
			local function onSessionAttr()
				local expected = self:_expectedSession()
				if expected == nil then
					return
				end
				if self.SessionId ~= nil and self.SessionId ~= expected then
					self:resetForSession()
				end
				if self.State == nil or self.SessionId ~= expected or not self.Ready then
					self:requestSnapshot("SessionChanged")
				end
			end
			for _, attrName in ipairs({ "VoyageSessionId", "VoyageMode" }) do
				local okSig, sig = pcall(function()
					return player:GetAttributeChangedSignal(attrName)
				end)
				if okSig and sig ~= nil then
					table.insert(self.Connections, sig:Connect(onSessionAttr))
				end
			end
			-- Durable replicated attributes also wake a pending snapshot request
			-- (e.g. voyage transitions during the tunnel intro), so a late-starting
			-- client does not exhaust its retry budget before the session is ready.
			local okWs, ws = pcall(function()
				return game:GetService("Workspace")
			end)
			if okWs and ws ~= nil then
				for _, attrName in ipairs({ "TT_VoyagePhase", "TT_VoyageSessionId", "TT_VoyageStartedAt", "OceanWaveSeed", "StormWeatherStateVersion" }) do
					local okSig, sig = pcall(function()
						return ws:GetAttributeChangedSignal(attrName)
					end)
					if okSig and sig ~= nil then
						table.insert(self.Connections, sig:Connect(function()
							if not self.Ready then
								self.Attempts = 0
								self._pendingRetry = false
								self.RequestToken += 1
								self:requestSnapshot("AttributeChanged")
							end
						end))
					end
				end
			end
			if player:GetAttribute("VoyageMode") == "Game" then
				onSessionAttr()
			else
				-- Retry until VoyageMode/SessionId replicate; acceptSnapshot fails
				-- closed with SessionNotReady until the attribute arrives.
				self:requestSnapshot("Boot")
			end
		else
			self:requestSnapshot("Start")
		end
	else
		self:requestSnapshot("Start")
	end
	publishDiagnostics(self)
	return true
end

function WorldStateMirror:isReady(): boolean
	return self.Ready == true and self.State ~= nil
end

function WorldStateMirror:getState(): any
	return self.State
end

function WorldStateMirror:getSection(name: string): any
	if self.State == nil then
		return nil
	end
	return self.State[name]
end

function WorldStateMirror:getRevision(): number
	return self.Revision
end

function WorldStateMirror:getSessionId(): string?
	return self.SessionId
end

function WorldStateMirror:getOceanIdentity(): any?
	local ocean = self:getSection("Ocean")
	if type(ocean) ~= "table" then
		return nil
	end
	return {
		Seed = ocean.Seed,
		Epoch = ocean.Epoch,
		Preset = ocean.Preset,
		PresetRevision = ocean.PresetRevision,
		ConfigVersion = ocean.ConfigVersion,
		SeaState = ocean.SeaState,
		SeaStateRevision = ocean.SeaStateRevision,
		WindRevision = ocean.WindRevision,
	}
end

function WorldStateMirror:getWeather(): any?
	return self:getSection("Weather")
end

--- Current weather stage progress computed from authoritative server time.
function WorldStateMirror:getWeatherProgress(): number
	local weather = self:getWeather()
	if type(weather) ~= "table" then
		return 1
	end
	return WorldNetProtocol.weatherProgress(weather.StartTime, weather.Duration, self.Now())
end

function WorldStateMirror:getScheduledEvents(): any
	return self.ScheduledEvents
end

function WorldStateMirror:destroy(): ()
	if self.Destroyed then
		return
	end
	self.Destroyed = true
	self._pendingRetry = false
	self.Resyncing = false
	self.RequestToken += 1
	for _, connection in ipairs(self.Connections) do
		pcall(function()
			connection:Disconnect()
		end)
	end
	table.clear(self.Connections)
	self.Ready = false
	self.State = nil
	publishDiagnostics(self)
end

return WorldStateMirror
