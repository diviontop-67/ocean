--!nonstrict
-- The explicit V1.2 place never starts this legacy gameplay owner.
if game:GetService("Workspace"):GetAttribute("TT_GameplayExperience") == "SubmarineV12" then return end
--[[
WorldNetworkAuthority - server-side adapter for the canonical world snapshot,
durable state revisions and scheduled world events (Part XII).

Not a second state owner: every field is read from live Workspace attributes
published by VoyageContextService, OceanStateProvider and StormWeatherDirector,
plus persistent world events aggregated by WorldEventSnapshotProvider. Missing
or malformed identity fields (or a failing event source) fail closed and withhold
snapshots instead of inventing fallback seeds/timelines.

Remotes live in ReplicatedStorage.TempestTide.Remotes:
  WorldStateSnapshotRequest  client -> server  (nonce, 0.5s per-player limit)
  WorldStateSnapshot         server -> client  (complete snapshot)
  WorldStateChanged          server -> clients (durable Kind/Payload changes)
  WorldEventScheduled        server -> clients (validated event descriptor)

Server services publish through ServerStorage bindables:
  WorldNetworkAuthorityPublishChanged  Fire(kind, payload)
  WorldNetworkAuthorityPublishEvent    Fire(eventDescriptor)
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")
local ServerStorage = game:GetService("ServerStorage")
local Workspace = game:GetService("Workspace")

local REQUEST_INTERVAL_SECONDS = 0.5
local UINT32 = 4294967296
local MAX_NONCE = 2147483647

local function ensureFolder(parent: Instance, name: string): Folder?
	local existing = parent:FindFirstChild(name)
	if existing ~= nil then
		if existing:IsA("Folder") then
			return existing
		end
		warn(string.format("[WorldNetworkAuthority] %s exists but is not a Folder; leaving untouched", name))
		return nil
	end
	local folder = Instance.new("Folder")
	folder.Name = name
	folder.Parent = parent
	return folder
end

local function ensureRemoteEvent(parent: Instance, name: string): RemoteEvent?
	local existing = parent:FindFirstChild(name)
	if existing ~= nil then
		if existing:IsA("RemoteEvent") then
			return existing
		end
		-- Never destroy a pre-existing object with a different class.
		warn(string.format("[WorldNetworkAuthority] remote %s exists with class %s; leaving untouched", name, existing.ClassName))
		return nil
	end
	local remote = Instance.new("RemoteEvent")
	remote.Name = name
	remote.Parent = parent
	return remote
end

local function ensureBindableEvent(parent: Instance, name: string): BindableEvent?
	local existing = parent:FindFirstChild(name)
	if existing ~= nil then
		if existing:IsA("BindableEvent") then
			return existing
		end
		warn(string.format("[WorldNetworkAuthority] bindable %s exists with class %s; leaving untouched", name, existing.ClassName))
		return nil
	end
	local event = Instance.new("BindableEvent")
	event.Name = name
	event.Parent = parent
	return event
end

-- Remotes + server-only publication bindables (created idempotently first so
-- other services never race the authority on boot).
local tideFolder = ensureFolder(ReplicatedStorage, "TempestTide")
local remotesFolder = if tideFolder ~= nil then ensureFolder(tideFolder, "Remotes") else nil
local requestRemote = if remotesFolder ~= nil then ensureRemoteEvent(remotesFolder, "WorldStateSnapshotRequest") else nil
local snapshotRemote = if remotesFolder ~= nil then ensureRemoteEvent(remotesFolder, "WorldStateSnapshot") else nil
local changedRemote = if remotesFolder ~= nil then ensureRemoteEvent(remotesFolder, "WorldStateChanged") else nil
local eventRemote = if remotesFolder ~= nil then ensureRemoteEvent(remotesFolder, "WorldEventScheduled") else nil

local publishChangedEvent = ensureBindableEvent(ServerStorage, "WorldNetworkAuthorityPublishChanged")
local publishEventBindable = ensureBindableEvent(ServerStorage, "WorldNetworkAuthorityPublishEvent")

-- Shared pure protocol ---------------------------------------------------------
local WorldNetProtocol = nil
do
	local oceanShared = ReplicatedStorage:FindFirstChild("OceanShared")
	if oceanShared == nil then
		local ok, res = pcall(function()
			return ReplicatedStorage:WaitForChild("OceanShared", 15)
		end)
		if ok then
			oceanShared = res
		end
	end
	if oceanShared ~= nil then
		local protocolModule = oceanShared:FindFirstChild("WorldNetProtocol")
		if protocolModule == nil then
			local ok, res = pcall(function()
				return oceanShared:WaitForChild("WorldNetProtocol", 15)
			end)
			if ok then
				protocolModule = res
			end
		end
		if protocolModule ~= nil then
			local ok, mod = pcall(require, protocolModule)
			if ok and type(mod) == "table" then
				WorldNetProtocol = mod
			else
				warn("[WorldNetworkAuthority] require OceanShared.WorldNetProtocol failed: " .. tostring(mod))
			end
		end
	end
	if WorldNetProtocol == nil then
		warn("[WorldNetworkAuthority] WorldNetProtocol unavailable; snapshots withheld (fail closed)")
	end
end
local protocolVersion = if WorldNetProtocol ~= nil then WorldNetProtocol.Version else 1

-- World event snapshot provider (lazy + bounded retry; missing provider fails closed).
local worldEventProvider = nil
local providerNextRetryAt = 0

local function resolveWorldEventProvider(waitForIt: boolean?): any?
	if worldEventProvider ~= nil then
		return worldEventProvider
	end
	local nowClock = os.clock()
	if not waitForIt and nowClock < providerNextRetryAt then
		return nil
	end
	providerNextRetryAt = nowClock + 2
	local gameplayServer = ServerScriptService:FindFirstChild("GameplayServer")
	if gameplayServer == nil and waitForIt then
		local ok, res = pcall(function()
			return ServerScriptService:WaitForChild("GameplayServer", 10)
		end)
		if ok then
			gameplayServer = res
		end
	end
	if gameplayServer == nil then
		return nil
	end
	local providerModule = gameplayServer:FindFirstChild("WorldEventSnapshotProvider")
	if providerModule == nil and waitForIt then
		local ok, res = pcall(function()
			return gameplayServer:WaitForChild("WorldEventSnapshotProvider", 10)
		end)
		if ok then
			providerModule = res
		end
	end
	if providerModule == nil then
		return nil
	end
	local ok, mod = pcall(require, providerModule)
	if ok and type(mod) == "table" then
		worldEventProvider = mod
		return mod
	end
	warn("[WorldNetworkAuthority] require WorldEventSnapshotProvider failed: " .. tostring(mod))
	return nil
end

-- Live identity readers --------------------------------------------------------
local function serverNow(): number
	local ok, value = pcall(function()
		return Workspace:GetServerTimeNow()
	end)
	if ok and type(value) == "number" and value == value and value ~= math.huge and value ~= -math.huge then
		return value
	end
	return os.clock()
end

local function attrNumber(name: string): number?
	local value = Workspace:GetAttribute(name)
	if type(value) == "number" and value == value and value ~= math.huge and value ~= -math.huge then
		return value
	end
	return nil
end

local function attrString(name: string): string?
	local value = Workspace:GetAttribute(name)
	if type(value) == "string" and value ~= "" then
		return value
	end
	return nil
end

local function globalWind(): any
	local ok, value = pcall(function()
		return Workspace.GlobalWind
	end)
	if ok then
		return value
	end
	return nil
end

local function activeSessionId(): string?
	local id = Workspace:GetAttribute("TT_VoyageSessionId")
	if WorldNetProtocol ~= nil then
		return WorldNetProtocol.sanitizeSessionId(id)
	end
	if type(id) == "string" and #id >= 1 and #id <= 64 then
		return id
	end
	return nil
end

local function isMatchingGamePlayer(player: Player, sessionId: string): boolean
	if player == nil or player.Parent ~= Players then
		return false
	end
	if player:GetAttribute("VoyageMode") ~= "Game" then
		return false
	end
	return player:GetAttribute("VoyageSessionId") == sessionId
end

-- Revision + diagnostics state -------------------------------------------------
local stateRevision = 0
local snapshotSequence = 0

local function readSections(sessionId: string): (any?, any?, any?, string?)
	if WorldNetProtocol == nil then
		return nil, nil, nil, "ProtocolUnavailable"
	end
	local voyage = {
		Phase = attrString("TT_VoyagePhase"),
		PhaseRevision = attrNumber("TT_VoyagePhaseRevision"),
		StartedAt = attrNumber("TT_VoyageStartedAt"),
		Seed = attrNumber("TT_VoyageSeed"),
	}
	local ocean = {
		ConfigVersion = attrNumber("OceanConfigVersion"),
		Seed = attrNumber("OceanWaveSeed"),
		Epoch = attrNumber("OceanWaveEpoch"),
		Preset = attrString("StormOceanPresetName"),
		PresetRevision = attrNumber("OceanPresetRevision"),
		SeaState = attrString("StormWeatherSeaState"),
		SeaStateRevision = attrNumber("StormWeatherStateVersion"),
		WindRevision = attrNumber("StormFrontRevision"),
	}
	local weather = {
		Stage = attrString("StormWeatherStage"),
		Revision = attrNumber("StormWeatherStateVersion"),
		StartTime = attrNumber("StormWeatherStateStart"),
		Duration = attrNumber("StormWeatherStateDuration"),
		TargetStage = attrString("StormWeatherTargetStage"),
		GlobalWind = globalWind(),
		GustPhase = attrNumber("StormWindGustPhase"),
	}
	local probe = {
		Protocol = WorldNetProtocol.Version,
		SessionId = sessionId,
		SnapshotSequence = snapshotSequence,
		StateRevision = stateRevision,
		ServerTime = serverNow(),
		Voyage = voyage,
		Ocean = ocean,
		Weather = weather,
		WorldEvents = {},
	}
	local ok, reason = WorldNetProtocol.validateSnapshot(probe, sessionId)
	if not ok then
		return nil, nil, nil, reason
	end
	return voyage, ocean, weather, nil
end

local netReady = false
local lastNetError: string? = "NotReady"
local lastLoggedError: string? = nil
local snapshotsSent = 0
local changesPublished = 0
local eventsPublished = 0
local eventsRejected = 0
local lastSignatures: { [string]: string } = {}
local baselineSessionId: string? = nil
local durableQueued = false
local lastRequestAt: { [Player]: number } = {}

local function getPoolDebug(): Instance?
	local dbg = Workspace:FindFirstChild("PoolDebug")
	if dbg ~= nil then
		if dbg:IsA("Folder") then
			return dbg
		end
		return nil
	end
	local ok, folder = pcall(function()
		local f = Instance.new("Folder")
		f.Name = "PoolDebug"
		f.Parent = Workspace
		return f
	end)
	if ok then
		return folder
	end
	return nil
end

local function updateDiagnostics(): ()
	local dbg = getPoolDebug()
	local sessionId = activeSessionId()
	local values = {
		WorldNetReady = netReady == true,
		WorldNetSessionId = sessionId,
		WorldNetStateRevision = stateRevision,
		WorldNetSnapshotSequence = snapshotSequence,
		WorldNetLastError = lastNetError,
		WorldNetProtocol = protocolVersion,
		WorldNetSnapshotsSent = snapshotsSent,
		WorldNetChangesPublished = changesPublished,
		WorldNetEventsPublished = eventsPublished,
		WorldNetEventsRejected = eventsRejected,
	}
	for name, value in pairs(values) do
		if dbg ~= nil then
			pcall(function()
				dbg:SetAttribute(name, value)
			end)
		end
		pcall(function()
			Workspace:SetAttribute(name, value)
		end)
	end
end

local function recordError(reason: string?): ()
	if reason ~= nil then
		lastNetError = reason
		if reason ~= lastLoggedError then
			lastLoggedError = reason
			warn("[WorldNetworkAuthority] " .. reason)
		end
	else
		lastLoggedError = nil
		lastNetError = nil
	end
end

-- Stable signatures for durable change detection ---------------------------------
local function appendSignature(parts: { string }, value: any): ()
	local valueType = type(value)
	if valueType == "number" then
		parts[#parts + 1] = string.format("%.17g", value)
	elseif valueType == "string" then
		parts[#parts + 1] = string.format("%q", value)
	elseif valueType == "boolean" then
		parts[#parts + 1] = if value then "true" else "false"
	elseif valueType == "table" then
		local keys = {}
		for key in pairs(value) do
			keys[#keys + 1] = key
		end
		table.sort(keys, function(a, b)
			return tostring(a) < tostring(b)
		end)
		parts[#parts + 1] = "{"
		for _, key in ipairs(keys) do
			parts[#parts + 1] = tostring(key) .. "="
			appendSignature(parts, value[key])
			parts[#parts + 1] = ","
		end
		parts[#parts + 1] = "}"
	else
		local okType, runtimeType = pcall(function()
			return typeof(value)
		end)
		if okType and runtimeType == "Vector3" then
			parts[#parts + 1] = string.format("V3(%.17g,%.17g,%.17g)", value.X, value.Y, value.Z)
		else
			parts[#parts + 1] = tostring(value)
		end
	end
end

local function signatureOf(value: any): string
	local parts = {}
	appendSignature(parts, value)
	return table.concat(parts)
end

local function recordBaselines(sessionId: string, voyage: any, ocean: any, weather: any): ()
	if baselineSessionId ~= sessionId then
		lastSignatures = {}
		baselineSessionId = sessionId
	end
	local sections = { Voyage = voyage, Ocean = ocean, Weather = weather }
	for name, section in pairs(sections) do
		if lastSignatures[name] == nil then
			lastSignatures[name] = signatureOf(section)
		end
	end
end

-- Snapshot assembly (fail closed) -----------------------------------------------
local function assembleSnapshot(sessionId: string, consumeSequence: boolean, updateBaselines: boolean): (any?, string?)
	if WorldNetProtocol == nil then
		return nil, "ProtocolUnavailable"
	end
	local voyage, ocean, weather, sectionReason = readSections(sessionId)
	if voyage == nil then
		return nil, sectionReason or "MissingIdentity"
	end
	local provider = resolveWorldEventProvider(false)
	if provider == nil then
		return nil, "ProviderUnavailable"
	end
	local okCall, worldEvents, providerReason = pcall(provider.buildSnapshot, sessionId)
	if not okCall then
		return nil, "ProviderError:" .. tostring(worldEvents)
	end
	if type(worldEvents) ~= "table" then
		return nil, "ProviderFailed:" .. tostring(providerReason or "Unknown")
	end
	local candidateSequence = (snapshotSequence + 1) % UINT32
	local packet = {
		Protocol = WorldNetProtocol.Version,
		SessionId = sessionId,
		SnapshotSequence = candidateSequence,
		StateRevision = stateRevision,
		ServerTime = serverNow(),
		Voyage = voyage,
		Ocean = ocean,
		Weather = weather,
		WorldEvents = worldEvents,
	}
	local ok, reason = WorldNetProtocol.validateSnapshot(packet, sessionId)
	if not ok then
		return nil, reason
	end
	if consumeSequence then
		snapshotSequence = candidateSequence
	end
	if updateBaselines then
		recordBaselines(sessionId, voyage, ocean, weather)
	end
	return packet, nil
end

local function sendSnapshotToPlayer(player: Player): (boolean, string)
	if player == nil or player.Parent ~= Players then
		return false, "InvalidPlayer"
	end
	local sessionId = activeSessionId()
	if sessionId == nil then
		netReady = false
		recordError("NoSession")
		updateDiagnostics()
		return false, "NoSession"
	end
	if player:GetAttribute("VoyageMode") ~= "Game" then
		return false, "NotGamePlayer"
	end
	if player:GetAttribute("VoyageSessionId") ~= sessionId then
		return false, "WrongSession"
	end
	if snapshotRemote == nil then
		netReady = false
		recordError("RemoteUnavailable")
		updateDiagnostics()
		return false, "RemoteUnavailable"
	end
	local packet, reason = assembleSnapshot(sessionId, true, true)
	if packet == nil then
		netReady = false
		recordError(reason or "SnapshotUnavailable")
		updateDiagnostics()
		return false, reason or "SnapshotUnavailable"
	end
	local okFire = pcall(function()
		snapshotRemote:FireClient(player, packet)
	end)
	if not okFire then
		netReady = false
		recordError("FireFailed")
		updateDiagnostics()
		return false, "FireFailed"
	end
	snapshotsSent += 1
	netReady = true
	recordError(nil)
	updateDiagnostics()
	return true, "Ok"
end

-- Durable change publication -----------------------------------------------------
local function publishChanged(kind: any, payload: any): (boolean, string)
	if WorldNetProtocol == nil then
		return false, "ProtocolUnavailable"
	end
	local sessionId = activeSessionId()
	if sessionId == nil then
		return false, "NoSession"
	end
	if type(kind) ~= "string" or #kind < 1 or #kind > 64 then
		return false, "InvalidChangeKind"
	end
	if type(payload) ~= "table" then
		return false, "InvalidChangePayload"
	end
	local nextRevision = (stateRevision + 1) % UINT32
	local packet = {
		Protocol = WorldNetProtocol.Version,
		SessionId = sessionId,
		StateRevision = nextRevision,
		ServerTime = serverNow(),
		Kind = kind,
		Payload = payload,
	}
	local ok, reason = WorldNetProtocol.validateChanged(packet, sessionId)
	if not ok then
		recordError("Changed:" .. reason)
		updateDiagnostics()
		return false, reason
	end
	stateRevision = nextRevision
	changesPublished += 1
	if (kind == "Voyage" or kind == "Ocean" or kind == "Weather") and baselineSessionId == sessionId then
		-- Keep the attribute watcher from re-publishing an identical section
		-- when a service publishes through the bindable after writing attrs.
		lastSignatures[kind] = signatureOf(payload)
	end
	if changedRemote ~= nil then
		for _, player in ipairs(Players:GetPlayers()) do
			if isMatchingGamePlayer(player, sessionId) then
				pcall(function()
					changedRemote:FireClient(player, packet)
				end)
			end
		end
	end
	updateDiagnostics()
	return true, "Ok"
end

-- Scheduled event publication ----------------------------------------------------
local function publishWorldEvent(event: any): (boolean, string)
	if WorldNetProtocol == nil then
		eventsRejected += 1
		recordError("Event:ProtocolUnavailable")
		updateDiagnostics()
		return false, "ProtocolUnavailable"
	end
	local sessionId = activeSessionId()
	if sessionId == nil then
		eventsRejected += 1
		recordError("Event:NoSession")
		updateDiagnostics()
		return false, "NoSession"
	end
	if type(event) ~= "table" then
		eventsRejected += 1
		recordError("Event:InvalidEvent")
		updateDiagnostics()
		return false, "InvalidEvent"
	end
	local candidate = {
		EventId = event.EventId,
		SessionId = if event.SessionId ~= nil then event.SessionId else sessionId,
		Type = event.Type,
		Seed = event.Seed,
		StartTime = event.StartTime,
		Position = event.Position,
		Direction = event.Direction,
		Intensity = event.Intensity,
		Duration = event.Duration,
		Revision = event.Revision,
	}
	for key, value in pairs(candidate) do
		if value == nil then
			candidate[key] = nil
		end
	end
	local ok, reason = WorldNetProtocol.validateWorldEvent(candidate, sessionId)
	if not ok then
		eventsRejected += 1
		recordError("Event:" .. reason)
		updateDiagnostics()
		return false, reason
	end
	if eventRemote ~= nil then
		for _, player in ipairs(Players:GetPlayers()) do
			if isMatchingGamePlayer(player, sessionId) then
				pcall(function()
					eventRemote:FireClient(player, candidate)
				end)
			end
		end
	end
	eventsPublished += 1
	updateDiagnostics()
	return true, "Ok"
end

-- Durable attribute watcher ------------------------------------------------------
local lastSessionId = activeSessionId()

local function flushDurable(): ()
	durableQueued = false
	local sessionId = activeSessionId()
	if sessionId ~= lastSessionId then
		lastSessionId = sessionId
		if sessionId ~= nil then
			local payload = { SessionId = sessionId }
			if baselineSessionId == sessionId then
				-- Snapshot already represents the new session; include its voyage phase.
				local voyage = readSections(sessionId)
				if type(voyage) == "table" and voyage.Phase ~= nil then
					payload.Phase = voyage.Phase
				end
			end
			publishChanged("Session", payload)
		end
	end
	if sessionId == nil then
		netReady = false
		recordError("NoSession")
		updateDiagnostics()
		return
	end
	local voyage, ocean, weather, sectionReason = readSections(sessionId)
	if voyage ~= nil then
		if baselineSessionId ~= sessionId then
			lastSignatures = {}
			baselineSessionId = sessionId
		end
		local sections = { Voyage = voyage, Ocean = ocean, Weather = weather }
		for _, name in ipairs({ "Voyage", "Ocean", "Weather" }) do
			local section = sections[name]
			local signature = signatureOf(section)
			local previous = lastSignatures[name]
			if previous == nil then
				lastSignatures[name] = signature
			elseif previous ~= signature then
				local published = publishChanged(name, section)
				if published then
					lastSignatures[name] = signature
				end
			end
		end
	end
	-- Refresh readiness diagnostics. Dry run: does not consume a snapshot
	-- sequence or overwrite baselines, and never runs per-frame.
	local packet, readyReason = assembleSnapshot(sessionId, false, false)
	netReady = packet ~= nil
	if packet ~= nil then
		recordError(nil)
		-- Push a fresh complete snapshot to matching Game clients on durable
		-- readiness/phase changes. This makes late joins deterministic even if
		-- their initial request raced the intro/session attribute handoff.
		for _, player in ipairs(Players:GetPlayers()) do
			if isMatchingGamePlayer(player, sessionId) then
				pcall(function()
					sendSnapshotToPlayer(player)
				end)
			end
		end
	else
		recordError(readyReason or sectionReason or "NotReady")
	end
	updateDiagnostics()
end

local function queueDurableCheck(): ()
	if durableQueued then
		return
	end
	durableQueued = true
	if task ~= nil and type(task.defer) == "function" then
		task.defer(flushDurable)
	else
		flushDurable()
	end
end

local DURABLE_ATTRIBUTES = {
	"TT_VoyageSessionId",
	"TT_VoyagePhase",
	"TT_VoyagePhaseRevision",
	"TT_VoyageStartedAt",
	"TT_VoyageSeed",
	"OceanWaveSeed",
	"OceanWaveEpoch",
	"OceanConfigVersion",
	"StormOceanPresetName",
	"OceanPresetRevision",
	"StormWeatherSeaState",
	"StormWeatherStateVersion",
	"StormFrontRevision",
	"StormWeatherStage",
	"StormWeatherStateStart",
	"StormWeatherStateDuration",
	"StormWeatherTargetStage",
	"StormWindGustPhase",
}

for _, attributeName in ipairs(DURABLE_ATTRIBUTES) do
	local okSignal, signal = pcall(function()
		return Workspace:GetAttributeChangedSignal(attributeName)
	end)
	if okSignal and signal ~= nil then
		signal:Connect(queueDurableCheck)
	end
end

-- Client requests ----------------------------------------------------------------
if requestRemote ~= nil then
	requestRemote.OnServerEvent:Connect(function(player: Player, nonce: any)
		if player == nil or player.Parent ~= Players then
			return
		end
		local validNonce = false
		if WorldNetProtocol ~= nil then
			validNonce = WorldNetProtocol.sanitizeNonce(nonce) ~= nil
		else
			validNonce = type(nonce) == "number"
				and nonce == nonce
				and nonce >= 0
				and nonce <= MAX_NONCE
				and nonce == math.floor(nonce)
		end
		if not validNonce then
			return
		end
		local now = os.clock()
		local last = lastRequestAt[player]
		if last ~= nil and now - last < REQUEST_INTERVAL_SECONDS then
			return
		end
		lastRequestAt[player] = now
		sendSnapshotToPlayer(player)
	end)
end

Players.PlayerRemoving:Connect(function(player: Player)
	lastRequestAt[player] = nil
end)

-- Server-only publication bindables ---------------------------------------------
if publishChangedEvent ~= nil then
	publishChangedEvent.Event:Connect(function(kind: any, payload: any)
		publishChanged(kind, payload)
	end)
end

if publishEventBindable ~= nil then
	publishEventBindable.Event:Connect(function(event: any)
		publishWorldEvent(event)
	end)
end

-- Boot ---------------------------------------------------------------------------
updateDiagnostics()
task.spawn(function()
	resolveWorldEventProvider(true)
	queueDurableCheck()
end)
