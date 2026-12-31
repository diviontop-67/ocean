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
	bookingId: string?,
	attemptId: string?,
}

export type LobbySummary = {
	LobbyId: string,
	HostDisplayName: string,
	MemberCount: number,
	ReservedCount: number,
	OccupiedCount: number,
	Joinable: boolean,
	JoinReason: string?,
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
	CanInvite: boolean,
	CanRetryLaunch: boolean,
	LaunchFailed: boolean,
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
	PendingReservations: { any }?,
	MemberBookings: { any }?,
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
	local attemptId = VoyageData.validateSessionId(teleportData.attemptId)
	if teleportData.attemptId ~= nil and not attemptId then return nil end
	if mode == "Solo" then
		local sessionId = VoyageData.validateSessionId(teleportData.sessionId)
		if sessionId == nil then
			return nil
		end
		return { mode = "Solo", sessionId = sessionId, version = 1, attemptId = attemptId }
	elseif mode == "MultiplayerLobby" then
		local lobbyId = VoyageData.validateLobbyId(teleportData.lobbyId)
		if lobbyId == nil then
			return nil
		end
		local bookingId = VoyageData.validateSessionId(teleportData.bookingId)
		if teleportData.bookingId ~= nil and not bookingId then return nil end
		return { mode = "MultiplayerLobby", lobbyId = lobbyId, version = 1, bookingId = bookingId, attemptId = attemptId }
	elseif mode == "Multiplayer" then
		local lobbyId = VoyageData.validateLobbyId(teleportData.lobbyId)
		local sessionId = VoyageData.validateSessionId(teleportData.sessionId)
		if lobbyId == nil or sessionId == nil then
			return nil
		end
		return { mode = "Multiplayer", lobbyId = lobbyId, sessionId = sessionId, version = 1, attemptId = attemptId }
	end
	return nil
end

function VoyageData.soloTeleportData(sessionId: string, attemptId: string?): { [string]: any }
	return { mode = "Solo", sessionId = sessionId, version = 1, attemptId = attemptId }
end

function VoyageData.lobbyTeleportData(lobbyId: string, bookingId: string?, attemptId: string?): { [string]: any }
	return { mode = "MultiplayerLobby", lobbyId = lobbyId, version = 1, bookingId = bookingId, attemptId = attemptId }
end

function VoyageData.gameTeleportData(lobbyId: string, sessionId: string, attemptId: string?): { [string]: any }
	return { mode = "Multiplayer", lobbyId = lobbyId, sessionId = sessionId, version = 1, attemptId = attemptId }
end

--- Teleport data used when returning a rejected/leaving player to the menu place.
--- Intentionally has no `mode` so the menu server treats it as a normal menu arrival.
function VoyageData.returnTeleportData(errorMessage: any?, attemptId: string?): { [string]: any }
	local payload: { [string]: any } = { version = 1, returnAttemptId = attemptId }
	if errorMessage ~= nil then
		local message = VoyageData.truncateMessage(errorMessage)
		if message ~= "" then
			payload.error = message
		end
	end
	return payload
end

-- The engine supplies a NEW TeleportOptions object for an asynchronous
-- failure. Match its immutable outbound data, not object identity or the
-- current lobby token. Missing/malformed metadata is not authorization.
function VoyageData.failureTeleportData(options: any): any
 if options==nil then return nil end
 local ok,data=pcall(function()return options:GetTeleportData()end)
 return if ok and type(data)=="table"then data else nil
end

-- Shared bounded server return coordinator for rejected game arrivals and
-- lobby exits. A detached sailor can retry without regaining membership.
-- State lives only for that actual Player instance; the client never picks
-- the place, reason, attempt identity or retry schedule.
function VoyageData.newReturnController(deps: any): any
 local config=getConfig();local records={};local serial=0;local controller={}
 local function publish(player,row,state,message)
  row.State=state
  local text=VoyageData.truncateMessage(message or row.Message)
  player:SetAttribute("VoyageReturnReason",row.Reason);player:SetAttribute("VoyageReturnMessage",text)
  player:SetAttribute("VoyageReturnAttempt",row.Attempts);player:SetAttribute("VoyageReturnStatus",state)
  VoyageData.safeFire(deps.Remote,player,{State=state,Reason=row.Reason,Message=text,Attempt=row.Attempts})
 end
 local attempt,fail
 fail=function(player,row,id,detail)
  if records[player]~=row or row.Token~=id or row.State~="Returning"or player.Parent==nil then return end
  row.Token=nil
  if deps.OnError then deps.OnError(detail)end
  if row.Attempts<row.MaxAttempts then
   -- Token retirement precedes scheduling; duplicate/delayed failures
   -- cannot start a second retry or cancel a later attempt.
   deps.Delay(config.TeleportInitRetryDelaySeconds*2^(row.Attempts-1),function()
    if records[player]==row and row.Token==nil and row.State=="Returning"and player.Parent~=nil then attempt(player,row)end
   end)
  else
   local restored=false
   if row.OnExhausted then local ok,value=pcall(row.OnExhausted,player);restored=ok and value==true end
   if records[player]~=row then return end
   if restored then publish(player,row,"Restored","Could not return to the harbor. You are still in your crew.");records[player]=nil
   else row.NextRetryAt=deps.Now();publish(player,row,"Retry","Could not return to the harbor. Try again.")end
  end
 end
 attempt=function(player,row)
  if records[player]~=row or player.Parent==nil then return end
  serial+=1;row.Attempts+=1
  local id="return-"..deps.Scope.."-"..tostring(serial);row.Token=id
  publish(player,row,"Returning",row.Message)
  local ok,err=pcall(function()
   local options=deps.NewOptions();options.ForcePublicServer=true
   options:SetTeleportData(VoyageData.returnTeleportData(row.ReturnError,id))
   deps.Teleport:TeleportAsync(config.MenuPlaceId,{player},options)
  end)
  if not ok then fail(player,row,id,tostring(err));return end
  if records[player]~=row or row.Token~=id then return end
  deps.Delay(config.ReturnWatchdogSeconds,function()fail(player,row,id,"Return watchdog expired")end)
 end
 function controller:Start(player,reason,message,returnError,onExhausted,maxAttempts)
  if player.Parent==nil or records[player]~=nil then return false end
  local row={Reason=reason,Message=VoyageData.truncateMessage(message),ReturnError=returnError,OnExhausted=onExhausted,Attempts=0,MaxAttempts=maxAttempts or config.ReturnMaxAttempts}
  records[player]=row;attempt(player,row);return true
 end
 function controller:Failure(player,placeId,options,detail)
  local row=records[player];local data=VoyageData.failureTeleportData(options)
  if not row or not data or placeId~=config.MenuPlaceId or not row.Token or data.returnAttemptId~=row.Token then return false end
  fail(player,row,row.Token,detail);return true
 end
 function controller:Retry(player)
  local row=records[player];if not row or row.State~="Retry"or player.Parent==nil or deps.Now()<(row.NextRetryAt or 0)then return false end
  row.Attempts=0;row.MaxAttempts=config.ReturnMaxAttempts;row.OnExhausted=nil;attempt(player,row);return true
 end
 function controller:Has(player)return records[player]~=nil end
 function controller:Remove(player)records[player]=nil end
 return controller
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

-- Reservation rows are a bounded internal ledger. Old records without
-- tokens get a single grace window anchored to CreatedAt, NEVER a moving
-- LastHeartbeat; once converted, legacy PendingUserIds is only a mirror.
function VoyageData.memberIds(record: any): { number }
 local out,seen={},{}
 for _,uid in ipairs(type(record.MemberUserIds)=="table"and record.MemberUserIds or {})do
  if VoyageData.validateUserId(uid) and not seen[uid]then seen[uid]=true;out[#out+1]=uid end
 end
 return out
end
function VoyageData.memberBookingMatches(record: any,uid: number,bookingId: string?): boolean
 for _,row in ipairs(type(record.MemberBookings)=="table"and record.MemberBookings or {})do
  if type(row)=="table"and row.UserId==uid then return row.BookingId==bookingId end
 end
 -- Existing already-accepted legacy members may have no token; only the
 -- legacy nil token can match, never an unrelated new reservation.
 return bookingId==nil and table.find(VoyageData.memberIds(record),uid)~=nil
end
function VoyageData.pruneMemberBookings(record: any): ()
 local rows,seen={},{};local members=VoyageData.memberIds(record)
 for _,row in ipairs(type(record.MemberBookings)=="table"and record.MemberBookings or {})do
  if type(row)=="table"and table.find(members,row.UserId)and not seen[row.UserId]then
   seen[row.UserId]=true;rows[#rows+1]={UserId=row.UserId,BookingId=VoyageData.validateSessionId(row.BookingId)}
  end
 end
 record.MemberBookings=rows
end
-- The callers that already normalized this record share only their local
-- member snapshot; nothing is cached across requests, records or yields.
local function activeReservations(record: any,now: number,members: { number }): { any }
 local out,seen={},{};for _,uid in ipairs(members)do seen[uid]=true end
 local ttl=getConfig().LobbyReservationTTLSeconds;local capacity=VoyageData.normalizeCapacity(record.Capacity)or 0
 local function add(uid,bookingId,expiry,legacy)
  if #out+#members>=capacity or not VoyageData.validateUserId(uid)or seen[uid]or not VoyageData.isFiniteNumber(expiry)or expiry<=now or expiry>now+ttl+5 then return end
  if not (VoyageData.validateSessionId(bookingId)or (legacy==true and bookingId==nil))then return end
  seen[uid]=true;out[#out+1]={UserId=uid,BookingId=bookingId,ExpiresAt=expiry,Legacy=legacy==true}
 end
 if type(record.PendingReservations)=="table"then
  for _,row in ipairs(record.PendingReservations)do if type(row)=="table"then add(row.UserId,row.BookingId,row.ExpiresAt,row.Legacy)end end
 elseif VoyageData.isFiniteNumber(record.CreatedAt)then
  for _,uid in ipairs(type(record.PendingUserIds)=="table"and record.PendingUserIds or {})do add(uid,nil,record.CreatedAt+ttl,true)end
 end
 return out
end
function VoyageData.activeReservations(record: any,now: number): { any }
 return activeReservations(record,now,VoyageData.memberIds(record))
end
function VoyageData.pruneReservations(record: any,now: number): any
 local updated=VoyageData.copyTable(record);updated.MemberUserIds=VoyageData.memberIds(record);updated.MemberCount=#updated.MemberUserIds
 updated.PendingReservations=VoyageData.activeReservations(record,now);updated.PendingUserIds={}
 for _,row in ipairs(updated.PendingReservations)do table.insert(updated.PendingUserIds,row.UserId)end
 VoyageData.pruneMemberBookings(updated)
 return updated
end
function VoyageData.setReservations(record: any,rows: { any }): ()
 record.PendingReservations=rows;record.PendingUserIds={};for _,row in ipairs(rows)do table.insert(record.PendingUserIds,row.UserId)end
end
function VoyageData.findReservation(record: any,uid: number,now: number): any
 for _,row in ipairs(VoyageData.activeReservations(record,now))do if row.UserId==uid then return row end end
 return nil
end
function VoyageData.removeReservation(record: any,uid: number,bookingId: string?): boolean
 local rows=record.PendingReservations or {};for i,row in ipairs(rows)do
  if row.UserId==uid and row.BookingId==bookingId then table.remove(rows,i);VoyageData.setReservations(record,rows);return true end
 end
 return false
end
function VoyageData.promoteMissingHost(record: any,now: number,nameFor: any): boolean
 local members=VoyageData.memberIds(record)
 if #members==0 or table.find(members,record.HostUserId)or VoyageData.findReservation(record,record.HostUserId,now)then return false end
 record.HostUserId=members[1];record.HostDisplayName=VoyageData.sanitizeDisplayName(nameFor and nameFor(members[1])or "Sailor")
 record.HostEpoch=(if VoyageData.isFiniteNumber(record.HostEpoch)then record.HostEpoch else 0)+1
 return true
end
local function joinAvailability(record: any,now: number,members: { number },knownReservations: {any}?): (boolean,string?,number,number)
 local c=getConfig();local reserved=knownReservations or activeReservations(record,now,members);local capacity=VoyageData.normalizeCapacity(record.Capacity)
 local occupied=#members+#reserved
 if record.Visibility~=c.Visibilities.Public or not capacity then return false,"Closed",#reserved,occupied end
 if record.State~=c.States.Open then return false,if record.State==c.States.Countdown then "Countdown"else "Closed",#reserved,occupied end
 if not table.find(members,record.HostUserId)then return false,"HostPending",#reserved,occupied end
 if occupied>=capacity then return false,"Full",#reserved,occupied end
 return true,nil,#reserved,occupied
end
function VoyageData.joinAvailability(record: any,now: number): (boolean,string?,number,number)
 return joinAvailability(record,now,VoyageData.memberIds(record))
end
function VoyageData.sanitizePublicLobbySummary(record: any, now: number, ttlSeconds: number?, ownSeatExpiries: any?): LobbySummary?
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

	local members = VoyageData.memberIds(record)
	local reservations=activeReservations(record,now,members)
	local joinable,joinReason,reservedCount,occupiedCount=joinAvailability(record,now,members,reservations)
	-- Internal cache-only per-owner seat expiry, never included in the
	-- sanitized return payload. A full room can still offer its held seat
	-- to that same user without advertising capacity to anyone else.
	if type(ownSeatExpiries)=="table"and joinReason=="Full"then
		for _,row in ipairs(reservations)do
			local indexed=ownSeatExpiries[row.UserId]
			if not indexed then indexed={};ownSeatExpiries[row.UserId]=indexed end
			indexed[lobbyId]=row.ExpiresAt
		end
	end
	local memberCount = 0
	if type(record.MemberUserIds) == "table" then
		memberCount = #members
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
		ReservedCount=math.clamp(reservedCount,0,capacity),
		OccupiedCount=math.clamp(math.max(occupiedCount,memberCount),0,capacity),
		Joinable=joinable,
		JoinReason=joinReason,
		Capacity = capacity,
		State = record.State,
		Visibility = "Public",
		CreatedAt = createdAt,
	}
end

--- Filter + sanitise + sort (newest first) a GetRangeAsync result or raw record array.
function VoyageData.sanitizeLobbyList(items: any, now: number, ttlSeconds: number?, ownSeatExpiries: any?): { LobbySummary }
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
			local summary = VoyageData.sanitizePublicLobbySummary(record, now, ttlSeconds, ownSeatExpiries)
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
		CanInvite = source.CanInvite==true,
		CanRetryLaunch = source.CanRetryLaunch==true,
		LaunchFailed = source.LaunchFailed==true,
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

local INVITE_RESULT_REASONS: {[string]: InviteResultReason} = {
	joined = "joined",
	declined = "declined",
	expired = "expired",
	full = "full",
	unavailable = "unavailable",
}

--- InviteResult payload sent to the inviter when a pending invite resolves.
function VoyageData.buildInviteResult(params: any): InviteResultPayload
	local source = if type(params) == "table" then params else {}
	local reason: InviteResultReason = "unavailable"
	if type(source.Reason) == "string" then
		reason = INVITE_RESULT_REASONS[source.Reason] or "unavailable"
	end
	return {
		InviteId = VoyageData.validateInviteId(source.InviteId) or "",
		TargetUserId = VoyageData.validateUserId(source.TargetUserId) or 0,
		TargetDisplayName = VoyageData.sanitizeDisplayName(source.TargetDisplayName),
		Accepted = source.Accepted == true,
		Reason = reason,
	}
end

local LOBBY_EXITED_REASONS: {[string]: LobbyExitedReason} = {
	left = "left",
	kicked = "kicked",
	closed = "closed",
}

--- LobbyExited payload sent to a player removed from a crew.
function VoyageData.buildLobbyExited(reason: any, message: any?): LobbyExitedPayload
	local resolved: LobbyExitedReason = "left"
	if type(reason) == "string" then
		resolved = LOBBY_EXITED_REASONS[reason] or "left"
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
		HostEpoch=0,
		HostDisplayName = VoyageData.sanitizeDisplayName(params.HostDisplayName),
		ReservedLobbyServerId = params.ReservedLobbyServerId,
		PlaceId = if VoyageData.isFiniteNumber(params.PlaceId) then params.PlaceId else c.LobbyPlaceId,
		Capacity = capacity,
		MemberCount = 0,
		MemberUserIds = {},
		PendingUserIds = { math.floor(params.HostUserId) },
		PendingReservations = {{UserId=math.floor(params.HostUserId),BookingId=VoyageData.validateSessionId(params.HostBookingId),ExpiresAt=createdAt+c.LobbyReservationTTLSeconds,Legacy=params.HostBookingId==nil}},
		MemberBookings = {},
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

--- Studio's explicit QA handoff is separate. Only an actual developer-reserved
--- server has the authority to process published voyage arrivals.
function VoyageData.isReservedServer(): boolean
    return type(game.PrivateServerId)=="string" and game.PrivateServerId~="" and game.PrivateServerOwnerId==0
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

-- Ascending key+sort-key cursor preserves records tied on CreatedAt.
-- The browser's 50-row limit is display-only, never an ownership proof.
-- An incomplete / malformed / unavailable scan cannot report "no owner".
function VoyageData.findHostedLobby(map: any,userId: number,now: ()->number): (boolean?, string?)
	local c=getConfig()
	local cursor=nil
	local seen={}
	local pageSize,maxPages=100,8
	for _=1,maxPages do
		local ok,rows=pcall(map.GetRangeAsync,map,Enum.SortDirection.Ascending,pageSize,cursor)
		if not ok or type(rows)~="table" or #rows>pageSize then return nil,nil end
		for _,item in ipairs(rows)do
			if type(item)~="table" or type(item.key)~="string" or item.key=="" or seen[item.key]then return nil,nil end
			seen[item.key]=true
			local record=item.value
			if type(record)=="table" and record.HostUserId==userId and VoyageData.isFresh(record,now(),c.LobbyDirectoryTTLSeconds) then
				if not VoyageData.isValidState(record.State) then return nil,nil end
				if record.State~=c.States.Closed then
					if VoyageData.validateLobbyId(record.LobbyId)~=item.key then return nil,nil end
					return true,item.key
				end
			end
		end
		if #rows<pageSize then return false,nil end
		local last=rows[#rows]
		if last.sortKey~=nil and not VoyageData.isFiniteNumber(last.sortKey) and type(last.sortKey)~="string" then return nil,nil end
		cursor={key=last.key,sortKey=last.sortKey}
	end
	-- More than the work budget: prefer a temporary refusal to duplicate.
	return nil,nil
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
