--!strict
--[[
WorldNetProtocol - pure, versioned protocol helpers for the canonical world
snapshot / durable-change / scheduled-event replication contract (Part XII).

No Instance access, no services, no side effects. Safe to require from both
server/client scripts and from Lune tests.
]]

local WorldNetProtocol = {}

WorldNetProtocol.Version = 1
WorldNetProtocol.UInt32 = 4294967296
WorldNetProtocol.UInt32Half = 2147483648
WorldNetProtocol.MaxSessionIdLength = 64
WorldNetProtocol.MaxEventIdLength = 64

local function finiteNumber(value: any): boolean
	return type(value) == "number"
		and value == value
		and value ~= math.huge
		and value ~= -math.huge
end

local function isVector3(value: any): boolean
	if value == nil then
		return false
	end
	local valueType = type(value)
	if valueType ~= "Vector3" then
		local hasTypeof, runtimeType = pcall(function()
			return typeof(value)
		end)
		if not hasTypeof or runtimeType ~= "Vector3" then
			return false
		end
	end
	local ok, x, y, z = pcall(function()
		return value.X, value.Y, value.Z
	end)
	return ok and finiteNumber(x) and finiteNumber(y) and finiteNumber(z)
end

function WorldNetProtocol.isFinite(value: any): boolean
	return finiteNumber(value)
end

function WorldNetProtocol.isVector3(value: any): boolean
	return isVector3(value)
end

function WorldNetProtocol.isUInt32(value: any): boolean
	return finiteNumber(value)
		and value >= 0
		and value < WorldNetProtocol.UInt32
		and value == math.floor(value)
end

--- Wrapping 32-bit sequence comparison. Returns true only when `candidate`
--- is strictly newer than `previous` and within half the counter range.
function WorldNetProtocol.isNewerSequence(candidate: any, previous: any): boolean
	if not WorldNetProtocol.isUInt32(candidate) or not WorldNetProtocol.isUInt32(previous) then
		return false
	end
	local delta = (candidate - previous) % WorldNetProtocol.UInt32
	return delta > 0 and delta < WorldNetProtocol.UInt32Half
end

function WorldNetProtocol.sanitizeSessionId(value: any): string?
	if type(value) ~= "string" then
		return nil
	end
	if #value < 1 or #value > WorldNetProtocol.MaxSessionIdLength then
		return nil
	end
	return value
end

function WorldNetProtocol.sanitizeRevision(value: any): number?
	if not WorldNetProtocol.isUInt32(value) then
		return nil
	end
	return value
end

function WorldNetProtocol.sanitizeNonce(value: any): number?
	if not finiteNumber(value) or value < 0 or value > 2147483647 or value ~= math.floor(value) then
		return nil
	end
	return value
end

function WorldNetProtocol.sanitizeEventId(value: any): string?
	if type(value) == "string" then
		if #value < 1 or #value > WorldNetProtocol.MaxEventIdLength then
			return nil
		end
		return value
	end
	if finiteNumber(value) and value == math.floor(value) then
		return tostring(value)
	end
	return nil
end

local function boundedString(value: any, maxLength: number): boolean
	return type(value) == "string" and #value >= 1 and #value <= maxLength
end

--- Validate a compact scheduled world event descriptor. Numeric EventId is
--- accepted for compatibility with existing lightning events; it is preserved.
function WorldNetProtocol.validateWorldEvent(event: any, expectedSessionId: string?): (boolean, string)
	if type(event) ~= "table" then
		return false, "InvalidEvent"
	end
	if WorldNetProtocol.sanitizeEventId(event.EventId) == nil then
		return false, "InvalidEventId"
	end
	if not boundedString(event.Type, 64) then
		return false, "InvalidEventType"
	end
	if not finiteNumber(event.Seed) then
		return false, "InvalidEventSeed"
	end
	if not finiteNumber(event.StartTime) then
		return false, "InvalidEventStartTime"
	end
	if event.SessionId ~= nil then
		local sid = WorldNetProtocol.sanitizeSessionId(event.SessionId)
		if sid == nil then
			return false, "InvalidEventSessionId"
		end
		if expectedSessionId ~= nil and sid ~= expectedSessionId then
			return false, "WrongSession"
		end
	elseif expectedSessionId ~= nil then
		-- Persistent descriptors must carry session ownership.
		return false, "MissingEventSessionId"
	end
	if event.Position ~= nil and not isVector3(event.Position) then
		return false, "InvalidEventPosition"
	end
	if event.Direction ~= nil and not isVector3(event.Direction) then
		return false, "InvalidEventDirection"
	end
	if event.Intensity ~= nil and (not finiteNumber(event.Intensity) or event.Intensity < 0 or event.Intensity > 2) then
		return false, "InvalidEventIntensity"
	end
	if event.Duration ~= nil and (not finiteNumber(event.Duration) or event.Duration < 0) then
		return false, "InvalidEventDuration"
	end
	if event.Revision ~= nil and not WorldNetProtocol.isUInt32(event.Revision) then
		return false, "InvalidEventRevision"
	end
	return true, "Ok"
end

local function validateVoyage(section: any): (boolean, string)
	if type(section) ~= "table" then
		return false, "MissingVoyage"
	end
	if not boundedString(section.Phase, 64) then
		return false, "InvalidVoyagePhase"
	end
	if not WorldNetProtocol.isUInt32(section.PhaseRevision) then
		return false, "InvalidVoyagePhaseRevision"
	end
	if not finiteNumber(section.StartedAt) then
		return false, "InvalidVoyageStartedAt"
	end
	if not finiteNumber(section.Seed) then
		return false, "InvalidVoyageSeed"
	end
	return true, "Ok"
end

local function validateOcean(section: any): (boolean, string)
	if type(section) ~= "table" then
		return false, "MissingOcean"
	end
	if not finiteNumber(section.ConfigVersion) then
		return false, "InvalidOceanConfigVersion"
	end
	if not finiteNumber(section.Seed) then
		return false, "InvalidOceanSeed"
	end
	if not finiteNumber(section.Epoch) then
		return false, "InvalidOceanEpoch"
	end
	if not boundedString(section.Preset, 32) then
		return false, "InvalidOceanPreset"
	end
	if not WorldNetProtocol.isUInt32(section.PresetRevision) then
		return false, "InvalidOceanPresetRevision"
	end
	if not boundedString(section.SeaState, 32) then
		return false, "InvalidOceanSeaState"
	end
	if not WorldNetProtocol.isUInt32(section.SeaStateRevision) then
		return false, "InvalidOceanSeaStateRevision"
	end
	if not WorldNetProtocol.isUInt32(section.WindRevision) then
		return false, "InvalidOceanWindRevision"
	end
	return true, "Ok"
end

local function validateWeather(section: any): (boolean, string)
	if type(section) ~= "table" then
		return false, "MissingWeather"
	end
	if not boundedString(section.Stage, 32) then
		return false, "InvalidWeatherStage"
	end
	if not WorldNetProtocol.isUInt32(section.Revision) then
		return false, "InvalidWeatherRevision"
	end
	if not finiteNumber(section.StartTime) then
		return false, "InvalidWeatherStartTime"
	end
	if not finiteNumber(section.Duration) or section.Duration < 0 then
		return false, "InvalidWeatherDuration"
	end
	if not boundedString(section.TargetStage, 32) then
		return false, "InvalidWeatherTargetStage"
	end
	if not isVector3(section.GlobalWind) then
		return false, "InvalidWeatherWind"
	end
	if not finiteNumber(section.GustPhase) then
		return false, "InvalidWeatherGustPhase"
	end
	return true, "Ok"
end

--- Validate a complete snapshot packet. Fail-closed: every identity/revision
--- field required by the protocol must be present and finite.
function WorldNetProtocol.validateSnapshot(packet: any, expectedSessionId: string?): (boolean, string)
	if type(packet) ~= "table" then
		return false, "InvalidPacket"
	end
	if packet.Protocol ~= WorldNetProtocol.Version then
		return false, "ProtocolMismatch"
	end
	local sessionId = WorldNetProtocol.sanitizeSessionId(packet.SessionId)
	if sessionId == nil then
		return false, "InvalidSessionId"
	end
	if expectedSessionId ~= nil and sessionId ~= expectedSessionId then
		return false, "WrongSession"
	end
	if not WorldNetProtocol.isUInt32(packet.SnapshotSequence) then
		return false, "InvalidSnapshotSequence"
	end
	if not WorldNetProtocol.isUInt32(packet.StateRevision) then
		return false, "InvalidStateRevision"
	end
	if not finiteNumber(packet.ServerTime) then
		return false, "InvalidServerTime"
	end
	local okVoyage, reasonVoyage = validateVoyage(packet.Voyage)
	if not okVoyage then
		return false, reasonVoyage
	end
	local okOcean, reasonOcean = validateOcean(packet.Ocean)
	if not okOcean then
		return false, reasonOcean
	end
	local okWeather, reasonWeather = validateWeather(packet.Weather)
	if not okWeather then
		return false, reasonWeather
	end
	if type(packet.WorldEvents) ~= "table" then
		return false, "InvalidWorldEvents"
	end
	for _, event in pairs(packet.WorldEvents) do
		local okEvent, reasonEvent = WorldNetProtocol.validateWorldEvent(event, sessionId)
		if not okEvent then
			return false, reasonEvent
		end
	end
	return true, "Ok"
end

function WorldNetProtocol.validateChanged(packet: any, expectedSessionId: string?): (boolean, string)
	if type(packet) ~= "table" then
		return false, "InvalidPacket"
	end
	if packet.Protocol ~= WorldNetProtocol.Version then
		return false, "ProtocolMismatch"
	end
	local sessionId = WorldNetProtocol.sanitizeSessionId(packet.SessionId)
	if sessionId == nil then
		return false, "InvalidSessionId"
	end
	if expectedSessionId ~= nil and sessionId ~= expectedSessionId then
		return false, "WrongSession"
	end
	if not WorldNetProtocol.isUInt32(packet.StateRevision) then
		return false, "InvalidStateRevision"
	end
	if not finiteNumber(packet.ServerTime) then
		return false, "InvalidServerTime"
	end
	if not boundedString(packet.Kind, 64) then
		return false, "InvalidChangeKind"
	end
	if type(packet.Payload) ~= "table" then
		return false, "InvalidChangePayload"
	end
	return true, "Ok"
end

--- Classify an incoming durable revision relative to the current mirror:
--- "accept" (next revision), "duplicate" (same/older), "gap" (future gap).
function WorldNetProtocol.classifyRevision(incoming: any, current: any): string
	if not WorldNetProtocol.isUInt32(incoming) then
		return "reject"
	end
	if not finiteNumber(current) or current < -1 then
		current = -1
	end
	if incoming <= current then
		return "duplicate"
	end
	if incoming == current + 1 then
		return "accept"
	end
	return "gap"
end

function WorldNetProtocol.applySnapshot(mirror: any, packet: any, expectedSessionId: string?): (boolean, string)
	local ok, reason = WorldNetProtocol.validateSnapshot(packet, expectedSessionId)
	if not ok then
		return false, reason
	end
	local sessionId = packet.SessionId
	if type(mirror.State) == "table" and mirror.SessionId == sessionId and mirror.Ready == true then
		-- Reject delayed older snapshots, but accept newer revisions and
		-- higher sequence numbers for the same revision (resync).
		if packet.StateRevision < mirror.Revision then
			return false, "StaleRevision"
		end
		if packet.StateRevision == mirror.Revision
			and type(mirror.SnapshotSequence) == "number"
			and packet.SnapshotSequence <= mirror.SnapshotSequence then
			return false, "DuplicateSnapshot"
		end
	end
	mirror.Ready = true
	mirror.SessionId = sessionId
	mirror.Revision = packet.StateRevision
	mirror.SnapshotSequence = packet.SnapshotSequence
	mirror.ServerTime = packet.ServerTime
	mirror.State = packet
	return true, "Ok"
end

--- Apply a durable incremental update. Mutates mirror only when accepted.
-- Returns ok, reason where reason can be "RevisionGap" / "DuplicateRevision".
function WorldNetProtocol.applyChanged(mirror: any, packet: any): (boolean, string)
	if type(mirror) ~= "table" or mirror.Ready ~= true then
		return false, "NotReady"
	end
	local ok, reason = WorldNetProtocol.validateChanged(packet, mirror.SessionId)
	if not ok then
		return false, reason
	end
	local status = WorldNetProtocol.classifyRevision(packet.StateRevision, mirror.Revision)
	if status == "duplicate" then
		return false, "DuplicateRevision"
	elseif status == "gap" then
		return false, "RevisionGap"
	elseif status ~= "accept" then
		return false, "InvalidRevision"
	end
	mirror.Revision = packet.StateRevision
	mirror.ServerTime = packet.ServerTime
	mirror.State = mirror.State or {}
	mirror.State[packet.Kind] = packet.Payload
	mirror.State.StateRevision = packet.StateRevision
	mirror.State.ServerTime = packet.ServerTime
	mirror.State.Protocol = packet.Protocol
	mirror.State.SessionId = packet.SessionId
	return true, "Ok"
end

--- Compute the weather-stage blend alpha from authoritative server time.
function WorldNetProtocol.weatherProgress(startTime: any, duration: any, serverNow: any): number
	if not finiteNumber(startTime) or not finiteNumber(serverNow) then
		return 1
	end
	local dur = if finiteNumber(duration) then math.max(duration, 0) else 0
	if dur <= 1e-6 then
		return 1
	end
	return math.clamp((serverNow - startTime) / dur, 0, 1)
end

return WorldNetProtocol
