--!nonstrict
--[[
	VoyageData - shared types, payload validation/sanitisation and server helpers
	for the TEMPEST TIDE voyage backend.

	Pure helpers (unit-testable with Lune):
	  normalizeCapacity, validateVisibility, validateLobbyId, validateSessionId,
	  truncateMessage, sanitizeDisplayName, sanitizeInviteCode, makeInviteCode,
	  parseTeleportData, buildTeleportData builders, sanitizePublicLobbySummary,
	  sanitizeLobbyList, buildLobbyState, isFresh, isBrowsableState,
	  defaultModeForPlace, newLobbyRecord, newSessionRecord, copyTable,
	  copyNumberList.

	Roblox server helpers (pcall-wrapped, never throw on MemoryStore/Teleport):
	  getSortedMap, getAsync, setAsync, removeAsync, updateAsync, getRangeAsync,
	  ensureRemotes, safeFire, getJoinData, generateGuid.

	Security: public lobby summaries are built from an explicit allowlist and NEVER
	contain ReservedLobbyServerId, ReservedGameServerId, InviteCode, PendingUserIds,
	MemberUserIds or any other internal field. LobbyState is built from an explicit
	allowlist and only includes InviteCode when asked to by the lobby server (sent
	to members only).
]]

export type Visibility = "Public" | "InviteOnly"
export type LobbyStateName = "Open" | "Countdown" | "Launching" | "Closed"
export type TeleportMode = "Solo" | "MultiplayerLobby" | "Multiplayer"

export type ParsedTeleportData = {
	mode: TeleportMode,
	lobbyId: string?,
	sessionId: string?,
	version: number,
}

export type LobbySummary = {
	LobbyId: string,
	HostDisplayName: string,
	MemberCount: number,
	Capacity: number,
	State: LobbyStateName,
	Visibility: "Public",
	CreatedAt: number,
}

export type LobbyMember = {
	UserId: number,
	DisplayName: string,
	IsHost: boolean,
}

export type LobbyStatePayload = {
	LobbyId: string,
	HostUserId: number,
	HostDisplayName: string,
	Capacity: number,
	MemberCount: number,
	Members: { LobbyMember },
	State: LobbyStateName,
	Visibility: Visibility,
	InviteCode: string?,
	LaunchAt: number?,
	SessionId: string?,
	Message: string?,
}

export type InviteCandidate = {
	UserId: number,
	DisplayName: string,
}

export type LobbyInvitePayload = {
	InviteId: string,
	FromUserId: number,
	FromDisplayName: string,
	LobbyId: string,
	Capacity: number,
	MemberCount: number,
	TimeoutSeconds: number,
	ExpiresAt: number,
}

export type InviteResultReason = "joined" | "declined" | "expired" | "full" | "unavailable"

export type InviteResultPayload = {
	InviteId: string,
	TargetUserId: number,
	TargetDisplayName: string,
	Accepted: boolean,
	Reason: InviteResultReason,
}

export type LobbyExitedReason = "left" | "kicked" | "closed"

export type LobbyExitedPayload = {
	Reason: LobbyExitedReason,
	Message: string,
}

export type LobbyDirectoryRecord = {
	LobbyId: string,
	HostUserId: number,
	HostDisplayName: string,
	ReservedLobbyServerId: string,
	PlaceId: number,
	Capacity: number,
	MemberCount: number,
	MemberUserIds: { number },
	PendingUserIds: { number },
	State: LobbyStateName,
	Visibility: Visibility,
	InviteCode: string,
	CreatedAt: number,
	LastHeartbeat: number,
	Expiry: number,
	LaunchAt: number?,
	SessionId: string?,
	Version: number,
}

export type VoyageSessionRecord = {
	SessionId: string,
	Mode: "Solo" | "Multiplayer",
	LobbyId: string?,
	GameServerId: string,
	PlaceId: number,
	ExpectedUserIds: { number },
	ArrivedUserIds: { number },
	HostUserId: number,
	State: "Launching" | "Active" | "Closed",
	CreatedAt: number,
	LastHeartbeat: number,
	Expiry: number,
	Version: number,
}

local VoyageData = {}
VoyageData.__index = VoyageData

local activeConfig: any = nil

-- Automatic sibling config load when deployed as ReplicatedStorage.VoyageShared.{VoyageConfig,VoyageData}.
do
	local ok, loaded = pcall(function()
		if script == nil or script.Parent == nil then
			return nil
		end
		local sibling = script.Parent:FindFirstChild("VoyageConfig")
		if sibling ~= nil and sibling:IsA("ModuleScript") then
			return require(sibling)
		end
		return nil
	end)
	if ok and type(loaded) == "table" then
		activeConfig = loaded
	end
end

--- Explicit injection point for server scripts (and Lune tests).
function VoyageData.configure(config: any): ()
	assert(type(config) == "table", "VoyageData.configure expects VoyageConfig")
	activeConfig = config
end

local function getConfig(): any
	if activeConfig == nil then
		error("VoyageData config is not loaded; require VoyageConfig as a sibling or call VoyageData.configure(config)")
	end
	return activeConfig
end

VoyageData.getConfig = getConfig

local UUIDISH_PATTERN = "^[%w_%-]+$"
local CONTROL_CHARS_PATTERN = "[%z\1-\31\127]"

-- ---------------------------------------------------------------------------
-- Primitive validators
-- ---------------------------------------------------------------------------

function VoyageData.isFiniteNumber(value: any): boolean
	return type(value) == "number" and value == value and value ~= math.huge and value ~= -math.huge
end

--- Integer capacity within [MinCrew, MaxCrew]; returns nil for anything else.
function VoyageData.normalizeCapacity(value: any): number?
	if not VoyageData.isFiniteNumber(value) then
		return nil
	end
	local floored = math.floor(value)
	if floored ~= value then
		return nil
	end
	local c = getConfig()
	if floored < c.MinCrew or floored > c.MaxCrew then
		return nil
	end
	return floored
end

--- Explicit allowlist for lobby visibility ("Public" | "InviteOnly").
function VoyageData.validateVisibility(value: any): Visibility?
	if type(value) ~= "string" then
		return nil
	end
	local c = getConfig()
	if value == c.Visibilities.Public then
		return "Public"
	elseif value == c.Visibilities.InviteOnly then
		return "InviteOnly"
	end
	return nil
end

local function validateId(value: any, maxLength: number): string?
	if type(value) ~= "string" then
		return nil
	end
	if #value < 1 or #value > maxLength then
		return nil
	end
	if string.match(value, UUIDISH_PATTERN) == nil then
		return nil
	end
	return value
end

function VoyageData.validateLobbyId(value: any): string?
	local c = getConfig()
	return validateId(value, c.MaxLobbyIdLength)
end

function VoyageData.validateSessionId(value: any): string?
	local c = getConfig()
	return validateId(value, c.MaxSessionIdLength)
end

function VoyageData.validateInviteId(value: any): string?
	local c = getConfig()
	return validateId(value, c.MaxInviteIdLength or 64)
end

--- Positive integer Roblox UserId; returns nil for anything else (incl. non-integers).
function VoyageData.validateUserId(value: any): number?
	if not VoyageData.isFiniteNumber(value) then
		return nil
	end
	local id = math.floor(value)
	if id ~= value or id <= 0 then
		return nil
	end
	return id
end

function VoyageData.isValidState(value: any): boolean
	local c = getConfig()
	return value == c.States.Open
		or value == c.States.Countdown
		or value == c.States.Launching
		or value == c.States.Closed
end

function VoyageData.isBrowsableState(value: any): boolean
	local c = getConfig()
	return value == c.States.Open or value == c.States.Countdown
end

-- ---------------------------------------------------------------------------
-- String sanitisation
-- ---------------------------------------------------------------------------

local function stripControlChars(text: string): string
	return string.gsub(text, CONTROL_CHARS_PATTERN, "")
end

local function trim(text: string): string
	local trimmed = string.match(text, "^%s*(.-)%s*$")
	return trimmed or ""
end

local function truncateUtf8(text: string, maxChars: number): string
	if maxChars <= 0 then
		return ""
	end
	if #text <= maxChars then
		return text
	end
	local ok, result = pcall(function()
		local count = 0
		for pos in utf8.codes(text) do
			count += 1
			if count > maxChars then
				return string.sub(text, 1, pos - 1)
			end
		end
		return text
	end)
	if ok and type(result) == "string" then
		return result
	end
	return string.sub(text, 1, maxChars)
end

--- Strip control characters, trim, and cap length (default MaxMessageLength chars).
function VoyageData.truncateMessage(value: any, maxLength: number?): string
	if type(value) ~= "string" then
		return ""
	end
	local cap = maxLength
	if not VoyageData.isFiniteNumber(cap) or cap < 1 then
		cap = getConfig().MaxMessageLength
	end
	local cleaned = trim(stripControlChars(value))
	return truncateUtf8(cleaned, math.floor(cap))
end

function VoyageData.sanitizeDisplayName(value: any): string
	local c = getConfig()
	local maxLen = c.MaxDisplayNameLength
	local cleaned = ""
	if type(value) == "string" then
		cleaned = trim(stripControlChars(value))
	end
	cleaned = truncateUtf8(cleaned, maxLen)
	if cleaned == "" then
		return "Sailor"
	end
	return cleaned
end

function VoyageData.sanitizeInviteCode(value: any): string?
	local c = getConfig()
	if type(value) ~= "string" then
		return nil
	end
	local withoutSymbols = string.gsub(stripControlChars(value), "[^%w]", "")
	local cleaned = string.upper(withoutSymbols)
	if #cleaned == 0 then
		return nil
	end
	if #cleaned > c.InviteCodeLength then
		cleaned = string.sub(cleaned, 1, c.InviteCodeLength)
	end
	return cleaned
end

--- Deterministic invite code generator; pass nextInt(n) returning 1..n for tests.
function VoyageData.makeInviteCode(nextInt: ((number) -> number)?): string
	local c = getConfig()
	local alphabet = c.InviteCodeAlphabet
	local pick = nextInt
	if pick == nil then
		pick = function(n: number): number
			return math.random(1, n)
		end
	end
	local chars = {}
	for i = 1, c.InviteCodeLength do
		local raw = pick(#alphabet)
		local index = 1
		if VoyageData.isFiniteNumber(raw) then
			index = math.floor(raw)
		end
		if index < 1 then
			index = 1
		elseif index > #alphabet then
			index = #alphabet
		end
		chars[i] = string.sub(alphabet, index, index)
	end
	return table.concat(chars)
end

-- ---------------------------------------------------------------------------
-- Table helpers
-- ---------------------------------------------------------------------------

function VoyageData.copyTable(value: any): any
	if type(value) ~= "table" then
		return {}
	end
	local copy = {}
	for key, item in pairs(value) do
		copy[key] = item
	end
	return copy
end

function VoyageData.copyNumberList(value: any): { number }
	local result = {}
	if type(value) ~= "table" then
		return result
	end
	for _, item in ipairs(value) do
		if VoyageData.isFiniteNumber(item) then
			table.insert(result, math.floor(item))
		end
	end
	return result
end

function VoyageData.listContains(list: any, value: any): boolean
	if type(list) ~= "table" then
		return false
	end
	return table.find(list, value) ~= nil
end

-- ---------------------------------------------------------------------------
-- Teleport data contract ({ mode = "Solo" | "MultiplayerLobby" | "Multiplayer", ..., version = 1 })
-- ---------------------------------------------------------------------------

function VoyageData.parseTeleportData(teleportData: any): ParsedTeleportData?
	if type(teleportData) ~= "table" then
		return nil
	end
	if teleportData.version ~= 1 then
		return nil
	end
	local mode = teleportData.mode
	if mode == "Solo" then
		local sessionId = VoyageData.validateSessionId(teleportData.sessionId)
		if sessionId == nil then
			return nil
		end
		return { mode = "Solo", sessionId = sessionId, version = 1 }
	elseif mode == "MultiplayerLobby" then
		local lobbyId = VoyageData.validateLobbyId(teleportData.lobbyId)
		if lobbyId == nil then
			return nil
		end
		return { mode = "MultiplayerLobby", lobbyId = lobbyId, version = 1 }
	elseif mode == "Multiplayer" then
		local lobbyId = VoyageData.validateLobbyId(teleportData.lobbyId)
		local sessionId = VoyageData.validateSessionId(teleportData.sessionId)
		if lobbyId == nil or sessionId == nil then
			return nil
		end
		return { mode = "Multiplayer", lobbyId = lobbyId, sessionId = sessionId, version = 1 }
	end
	return nil
end

function VoyageData.soloTeleportData(sessionId: string): { [string]: any }
	return { mode = "Solo", sessionId = sessionId, version = 1 }
end

function VoyageData.lobbyTeleportData(lobbyId: string): { [string]: any }
	return { mode = "MultiplayerLobby", lobbyId = lobbyId, version = 1 }
end

function VoyageData.gameTeleportData(lobbyId: string, sessionId: string): { [string]: any }
	return { mode = "Multiplayer", lobbyId = lobbyId, sessionId = sessionId, version = 1 }
end

--- Teleport data used when returning a rejected/leaving player to the menu place.
--- Intentionally has no `mode` so the menu server treats it as a normal menu arrival.
function VoyageData.returnTeleportData(errorMessage: any?): { [string]: any }
	local payload: { [string]: any } = { version = 1 }
	if errorMessage ~= nil then
		local message = VoyageData.truncateMessage(errorMessage)
		if message ~= "" then
			payload.error = message
		end
	end
	return payload
end

-- ---------------------------------------------------------------------------
-- Directory freshness
-- ---------------------------------------------------------------------------

function VoyageData.isFresh(record: any, now: number, ttlSeconds: number?): boolean
	if type(record) ~= "table" then
		return false
	end
	if not VoyageData.isFiniteNumber(now) then
		return false
	end
	local ttl = ttlSeconds
	if not VoyageData.isFiniteNumber(ttl) or ttl <= 0 then
		ttl = getConfig().LobbyDirectoryTTLSeconds
	end
	local heartbeat = record.LastHeartbeat
	if not VoyageData.isFiniteNumber(heartbeat) then
		return false
	end
	if now - heartbeat > ttl then
		return false
	end
	if VoyageData.isFiniteNumber(record.Expiry) and now > record.Expiry then
		return false
	end
	return true
end

-- ---------------------------------------------------------------------------
-- Public lobby summaries (allowlist ONLY - never leaks reserved ids / internals)
-- ---------------------------------------------------------------------------

function VoyageData.sanitizePublicLobbySummary(record: any, now: number, ttlSeconds: number?): LobbySummary?
	if type(record) ~= "table" then
		return nil
	end
	local c = getConfig()
	local lobbyId = VoyageData.validateLobbyId(record.LobbyId)
	if lobbyId == nil then
		return nil
	end
	if record.Visibility ~= c.Visibilities.Public then
		return nil
	end
	if not VoyageData.isBrowsableState(record.State) then
		return nil
	end
	if not VoyageData.isFresh(record, now, ttlSeconds) then
		return nil
	end
	local capacity = VoyageData.normalizeCapacity(record.Capacity)
	if capacity == nil then
		return nil
	end

	local memberCount = 0
	if type(record.MemberUserIds) == "table" then
		memberCount = #VoyageData.copyNumberList(record.MemberUserIds)
	elseif VoyageData.isFiniteNumber(record.MemberCount) then
		memberCount = math.floor(record.MemberCount)
	end
	memberCount = math.clamp(memberCount, 0, capacity)

	local createdAt = now
	if VoyageData.isFiniteNumber(record.CreatedAt) then
		createdAt = record.CreatedAt
	end

	return {
		LobbyId = lobbyId,
		HostDisplayName = VoyageData.sanitizeDisplayName(record.HostDisplayName),
		MemberCount = memberCount,
		Capacity = capacity,
		State = record.State,
		Visibility = "Public",
		CreatedAt = createdAt,
	}
end

--- Filter + sanitise + sort (newest first) a GetRangeAsync result or raw record array.
function VoyageData.sanitizeLobbyList(items: any, now: number, ttlSeconds: number?): { LobbySummary }
	local summaries: { LobbySummary } = {}
	if type(items) ~= "table" then
		return summaries
	end
	for _, item in ipairs(items) do
		local record = nil
		if type(item) == "table" then
			if type(item.value) == "table" then
				record = item.value
			else
				record = item
			end
		end
		if record ~= nil then
			local summary = VoyageData.sanitizePublicLobbySummary(record, now, ttlSeconds)
			if summary ~= nil then
				table.insert(summaries, summary)
			end
		end
	end
	table.sort(summaries, function(a, b)
		if a.CreatedAt == b.CreatedAt then
			return a.LobbyId < b.LobbyId
		end
		return a.CreatedAt > b.CreatedAt
	end)
	local maxResults = getConfig().LobbyListMaxResults
	if #summaries > maxResults then
		local trimmed = {}
		for i = 1, maxResults do
			trimmed[i] = summaries[i]
		end
		return trimmed
	end
	return summaries
end

-- ---------------------------------------------------------------------------
-- LobbyState payload (explicit allowlist; InviteCode only for members)
-- ---------------------------------------------------------------------------

function VoyageData.buildLobbyState(fields: any, includeInviteCode: boolean?): LobbyStatePayload
	local c = getConfig()
	local source = if type(fields) == "table" then fields else {}

	local capacity = VoyageData.normalizeCapacity(source.Capacity) or c.DefaultCapacity
	local members: { LobbyMember } = {}
	if type(source.Members) == "table" then
		for _, entry in ipairs(source.Members) do
			if #members >= c.MaxCrew then
				break
			end
			if type(entry) == "table" and VoyageData.isFiniteNumber(entry.UserId) then
				table.insert(members, {
					UserId = math.floor(entry.UserId),
					DisplayName = VoyageData.sanitizeDisplayName(entry.DisplayName),
					IsHost = entry.IsHost == true,
				})
			end
		end
	end

	local stateName: string = c.States.Open
	if VoyageData.isValidState(source.State) then
		stateName = source.State
	end

	local visibility: Visibility = "Public"
	local validatedVisibility = VoyageData.validateVisibility(source.Visibility)
	if validatedVisibility ~= nil then
		visibility = validatedVisibility
	end

	local payload: LobbyStatePayload = {
		LobbyId = VoyageData.validateLobbyId(source.LobbyId) or "",
		HostUserId = if VoyageData.isFiniteNumber(source.HostUserId) then math.floor(source.HostUserId) else 0,
		HostDisplayName = VoyageData.sanitizeDisplayName(source.HostDisplayName),
		Capacity = capacity,
		MemberCount = #members,
		Members = members,
		State = stateName,
		Visibility = visibility,
		InviteCode = nil,
		LaunchAt = nil,
		SessionId = nil,
		Message = nil,
	}

	if includeInviteCode == true then
		payload.InviteCode = VoyageData.sanitizeInviteCode(source.InviteCode)
	end
	if VoyageData.isFiniteNumber(source.LaunchAt) then
		payload.LaunchAt = source.LaunchAt
	end
	if source.SessionId ~= nil then
		payload.SessionId = VoyageData.validateSessionId(source.SessionId)
	end
	if source.Message ~= nil then
		local message = VoyageData.truncateMessage(source.Message)
		if message ~= "" then
			payload.Message = message
		end
	end
	return payload
end

-- ---------------------------------------------------------------------------
-- Invite / kick / exit payloads (explicit allowlists, server-authoritative)
-- ---------------------------------------------------------------------------

--- LobbyInvite payload sent to an invited player. Clamps every field.
function VoyageData.buildLobbyInvite(params: any): LobbyInvitePayload
	local c = getConfig()
	local source = if type(params) == "table" then params else {}

	local timeout = c.InviteTimeoutSeconds or 6
	if VoyageData.isFiniteNumber(source.TimeoutSeconds) then
		timeout = math.clamp(math.floor(source.TimeoutSeconds), 1, 60)
	end

	local capacity = VoyageData.normalizeCapacity(source.Capacity) or c.DefaultCapacity
	local memberCount = 0
	if VoyageData.isFiniteNumber(source.MemberCount) then
		memberCount = math.floor(source.MemberCount)
	end
	memberCount = math.clamp(memberCount, 0, capacity)

	local fromUserId = VoyageData.validateUserId(source.FromUserId) or 0
	local expiresAt = if VoyageData.isFiniteNumber(source.ExpiresAt)
		then source.ExpiresAt
		else VoyageData.serverNow() + timeout

	return {
		InviteId = VoyageData.validateInviteId(source.InviteId) or "",
		FromUserId = fromUserId,
		FromDisplayName = VoyageData.sanitizeDisplayName(source.FromDisplayName),
		LobbyId = VoyageData.validateLobbyId(source.LobbyId) or "",
		Capacity = capacity,
		MemberCount = memberCount,
		TimeoutSeconds = timeout,
		ExpiresAt = expiresAt,
	}
end

local INVITE_RESULT_REASONS = {
	joined = true,
	declined = true,
	expired = true,
	full = true,
	unavailable = true,
}

--- InviteResult payload sent to the inviter when a pending invite resolves.
function VoyageData.buildInviteResult(params: any): InviteResultPayload
	local source = if type(params) == "table" then params else {}
	local reason: InviteResultReason = "unavailable"
	if type(source.Reason) == "string" and INVITE_RESULT_REASONS[source.Reason] == true then
		reason = source.Reason
	end
	return {
		InviteId = VoyageData.validateInviteId(source.InviteId) or "",
		TargetUserId = VoyageData.validateUserId(source.TargetUserId) or 0,
		TargetDisplayName = VoyageData.sanitizeDisplayName(source.TargetDisplayName),
		Accepted = source.Accepted == true,
		Reason = reason,
	}
end

local LOBBY_EXITED_REASONS = {
	left = true,
	kicked = true,
	closed = true,
}

--- LobbyExited payload sent to a player removed from a crew.
function VoyageData.buildLobbyExited(reason: any, message: any?): LobbyExitedPayload
	local resolved: LobbyExitedReason = "left"
	if type(reason) == "string" and LOBBY_EXITED_REASONS[reason] == true then
		resolved = reason
	end
	local text = VoyageData.truncateMessage(message)
	if text == "" then
		if resolved == "kicked" then
			text = "The captain removed you from the crew."
		elseif resolved == "closed" then
			text = "The crew lobby was closed."
		else
			text = "You left the crew."
		end
	end
	return {
		Reason = resolved,
		Message = text,
	}
end

--- InvitePlayerList payload: [{ UserId, DisplayName }], deduped by UserId, sorted by UserId.
function VoyageData.buildInviteCandidateList(entries: any): { InviteCandidate }
	local result: { InviteCandidate } = {}
	if type(entries) ~= "table" then
		return result
	end
	local seen: { [number]: boolean } = {}
	for _, entry in ipairs(entries) do
		if type(entry) == "table" then
			local userId = VoyageData.validateUserId(entry.UserId)
			if userId ~= nil and not seen[userId] then
				seen[userId] = true
				table.insert(result, {
					UserId = userId,
					DisplayName = VoyageData.sanitizeDisplayName(entry.DisplayName),
				})
			end
		end
	end
	table.sort(result, function(a, b)
		return a.UserId < b.UserId
	end)
	return result
end

-- ---------------------------------------------------------------------------
-- Record builders
-- ---------------------------------------------------------------------------

local function serverNow(): number
	local ok, now = pcall(function()
		return game:GetService("Workspace"):GetServerTimeNow()
	end)
	if ok and VoyageData.isFiniteNumber(now) then
		return now
	end
	return os.time()
end

VoyageData.serverNow = serverNow

function VoyageData.newLobbyRecord(params: any): LobbyDirectoryRecord
	local c = getConfig()
	local now = serverNow()
	local createdAt = if VoyageData.isFiniteNumber(params.CreatedAt) then params.CreatedAt else now
	local capacity = VoyageData.normalizeCapacity(params.Capacity) or c.DefaultCapacity
	local visibility = VoyageData.validateVisibility(params.Visibility) or c.Visibilities.Public
	return {
		LobbyId = params.LobbyId,
		HostUserId = math.floor(params.HostUserId),
		HostDisplayName = VoyageData.sanitizeDisplayName(params.HostDisplayName),
		ReservedLobbyServerId = params.ReservedLobbyServerId,
		PlaceId = if VoyageData.isFiniteNumber(params.PlaceId) then params.PlaceId else c.LobbyPlaceId,
		Capacity = capacity,
		MemberCount = 0,
		MemberUserIds = {},
		PendingUserIds = { math.floor(params.HostUserId) },
		State = c.States.Open,
		Visibility = visibility,
		InviteCode = VoyageData.sanitizeInviteCode(params.InviteCode) or VoyageData.makeInviteCode(),
		CreatedAt = createdAt,
		LastHeartbeat = createdAt,
		Expiry = createdAt + c.LobbyDirectoryTTLSeconds,
		Version = 1,
	}
end

function VoyageData.newSessionRecord(params: any): VoyageSessionRecord
	local c = getConfig()
	local now = if VoyageData.isFiniteNumber(params.CreatedAt) then params.CreatedAt else serverNow()
	local ttl = if VoyageData.isFiniteNumber(params.Expiry) and params.Expiry > now
		then params.Expiry
		else now + (params.TTLSeconds or c.VoyageSessionTTLSeconds)
	local expected = VoyageData.copyNumberList(params.ExpectedUserIds)
	return {
		SessionId = params.SessionId,
		Mode = params.Mode,
		LobbyId = params.LobbyId,
		GameServerId = params.GameServerId,
		PlaceId = if VoyageData.isFiniteNumber(params.PlaceId) then params.PlaceId else c.GamePlaceId,
		ExpectedUserIds = expected,
		ArrivedUserIds = VoyageData.copyNumberList(params.ArrivedUserIds),
		HostUserId = math.floor(params.HostUserId or (expected[1] or 0)),
		State = params.State or "Launching",
		CreatedAt = now,
		LastHeartbeat = now,
		Expiry = ttl,
		Version = 1,
	}
end

--- Runtime mode implied by place configuration alone.
--- Returns "Menu", "Lobby" or "Game" when the place serves exactly one role.
--- Returns nil when the place serves multiple roles (single-place fallback or a
--- shared dedicated place); in that case the runtime mode is resolved from the
--- first player's TeleportData.
function VoyageData.defaultModeForPlace(placeId: number?): string?
	local c = getConfig()
	local id = if placeId ~= nil then placeId else game.PlaceId
	local roles: { string } = {}
	if id == c.MenuPlaceId then
		table.insert(roles, "Menu")
	end
	if id == c.LobbyPlaceId then
		table.insert(roles, "Lobby")
	end
	if id == c.GamePlaceId then
		table.insert(roles, "Game")
	end
	if #roles == 1 then
		return roles[1]
	end
	return nil
end

-- ---------------------------------------------------------------------------
-- Remotes (server-side creation; reuse existing folder/RemoteEvents)
-- ---------------------------------------------------------------------------

local function getAllRemoteNames(): { string }
	local c = getConfig()
	local names = {}
	for _, name in ipairs(c.ClientToServerRemotes) do
		table.insert(names, name)
	end
	for _, name in ipairs(c.ServerToClientRemotes) do
		table.insert(names, name)
	end
	return names
end

--- Ensure ReplicatedStorage.VoyageRemotes exists with every contract RemoteEvent.
--- Idempotent and reuse-safe. Returns a name -> RemoteEvent table.
function VoyageData.ensureRemotes(): { [string]: RemoteEvent }
	local c = getConfig()
	local ReplicatedStorage = game:GetService("ReplicatedStorage")
	local folder = ReplicatedStorage:FindFirstChild(c.RemoteFolderName)
	if folder == nil or not folder:IsA("Folder") then
		if folder ~= nil then
			folder:Destroy()
		end
		local created = Instance.new("Folder")
		created.Name = c.RemoteFolderName
		created.Parent = ReplicatedStorage
		folder = created
	end

	local remotes: { [string]: RemoteEvent } = {}
	for _, name in ipairs(getAllRemoteNames()) do
		local existing = folder:FindFirstChild(name)
		local remote: RemoteEvent
		if existing ~= nil and existing:IsA("RemoteEvent") then
			remote = existing
		else
			if existing ~= nil then
				existing:Destroy()
			end
			local created = Instance.new("RemoteEvent")
			created.Name = name
			created.Parent = folder
			remote = created
		end
		remotes[name] = remote
	end
	return remotes
end

-- ---------------------------------------------------------------------------
-- Roblox server helpers
-- ---------------------------------------------------------------------------

function VoyageData.getSortedMap(storeName: string): (any, string?)
	local ok, result = pcall(function()
		local MemoryStoreService = game:GetService("MemoryStoreService")
		return MemoryStoreService:GetSortedMap(storeName)
	end)
	if ok and result ~= nil then
		return result, nil
	end
	return nil, tostring(result)
end

local function backoffDelay(attempt: number, baseDelay: number): number
	if baseDelay <= 0 then
		return 0
	end
	local c = getConfig()
	local delay = baseDelay * (2 ^ (attempt - 1))
	local maxDelay = c.MemoryStoreBackoffMaxSeconds or 4
	if delay > maxDelay then
		delay = maxDelay
	end
	return delay
end

local function waitForRetry(attempt: number, baseDelay: number): ()
	local delay = backoffDelay(attempt, baseDelay)
	if delay > 0 then
		task.wait(delay)
	end
end

--- pcall + bounded exponential backoff wrapper: map:GetAsync(key) -> value, sortKey.
function VoyageData.getAsync(map: any, key: string, attempts: number?, baseDelay: number?): (boolean, any, any, string?)
	local maxAttempts = math.max(1, attempts or 1)
	local base = baseDelay or 0
	local lastErr = ""
	for attempt = 1, maxAttempts do
		local results = table.pack(pcall(map.GetAsync, map, key))
		if results[1] then
			return true, results[2], results[3], nil
		end
		lastErr = tostring(results[2])
		if attempt < maxAttempts then
			waitForRetry(attempt, base)
		end
	end
	return false, nil, nil, lastErr
end

function VoyageData.setAsync(map: any, key: string, value: any, expiration: number, sortKey: any?, attempts: number?, baseDelay: number?): (boolean, any)
	local maxAttempts = math.max(1, attempts or 1)
	local base = baseDelay or 0
	local lastErr = ""
	for attempt = 1, maxAttempts do
		local results = if sortKey ~= nil
			then table.pack(pcall(map.SetAsync, map, key, value, expiration, sortKey))
			else table.pack(pcall(map.SetAsync, map, key, value, expiration))
		if results[1] then
			return true, results[2]
		end
		lastErr = tostring(results[2])
		if attempt < maxAttempts then
			waitForRetry(attempt, base)
		end
	end
	return false, lastErr
end

function VoyageData.removeAsync(map: any, key: string, attempts: number?, baseDelay: number?): (boolean, any)
	local maxAttempts = math.max(1, attempts or 1)
	local base = baseDelay or 0
	local lastErr = ""
	for attempt = 1, maxAttempts do
		local results = table.pack(pcall(map.RemoveAsync, map, key))
		if results[1] then
			return true, results[2]
		end
		lastErr = tostring(results[2])
		if attempt < maxAttempts then
			waitForRetry(attempt, base)
		end
	end
	return false, lastErr
end

--- pcall + bounded retry around map:UpdateAsync(key, transform, expiration).
--- ok=true with value=nil means the callback cancelled the update (e.g. full/closed lobby).
function VoyageData.updateAsync(map: any, key: string, transform: (any, any) -> (any, any?), expiration: number, attempts: number?, baseDelay: number?): (boolean, any, any, string?)
	local maxAttempts = math.max(1, attempts or 1)
	local base = baseDelay or 0
	local lastErr = ""
	for attempt = 1, maxAttempts do
		local results = table.pack(pcall(map.UpdateAsync, map, key, transform, expiration))
		if results[1] then
			return true, results[2], results[3], nil
		end
		lastErr = tostring(results[2])
		if attempt < maxAttempts then
			waitForRetry(attempt, base)
		end
	end
	return false, nil, nil, lastErr
end

function VoyageData.getRangeAsync(map: any, direction: any, count: number, attempts: number?, baseDelay: number?): (boolean, any, string?)
	local maxAttempts = math.max(1, attempts or 1)
	local base = baseDelay or 0
	local lastErr = ""
	for attempt = 1, maxAttempts do
		local results = table.pack(pcall(map.GetRangeAsync, map, direction, count))
		if results[1] then
			return true, results[2], nil
		end
		lastErr = tostring(results[2])
		if attempt < maxAttempts then
			waitForRetry(attempt, base)
		end
	end
	return false, nil, lastErr
end

function VoyageData.safeFire(remote: any, player: any, ...: any): boolean
	if remote == nil or player == nil then
		return false
	end
	if player.Parent == nil then
		return false
	end
	local args = table.pack(...)
	local ok = pcall(function()
		remote:FireClient(player, table.unpack(args, 1, args.n))
	end)
	return ok
end

function VoyageData.getJoinData(player: any): any
	if player == nil then
		return nil
	end
	local ok, data = pcall(function()
		return player:GetJoinData()
	end)
	if ok and type(data) == "table" then
		return data
	end
	return nil
end

function VoyageData.getTeleportData(player: any): any
	local joinData = VoyageData.getJoinData(player)
	if joinData ~= nil and type(joinData.TeleportData) == "table" then
		return joinData.TeleportData
	end
	return nil
end

function VoyageData.generateGuid(httpService: any): string?
	local ok, guid = pcall(function()
		return httpService:GenerateGUID(false)
	end)
	if ok and type(guid) == "string" and #guid > 0 then
		return guid
	end
	return nil
end

return VoyageData
