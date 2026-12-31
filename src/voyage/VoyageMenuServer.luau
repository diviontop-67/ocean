--!nonstrict
--[[
	VoyageMenuServer - server-authoritative menu-side voyage broker (TEMPEST TIDE).

	Runs in the Menu runtime (normal player arrivals, or the dedicated Menu place).
	It detects reserved-server join TeleportData and stays completely idle when the
	server was created for a MultiplayerLobby or Solo/Multiplayer arrival.

	Responsibilities:
	  * RemoteEvent creation (ReplicatedStorage.VoyageRemotes, exact contract names)
	  * Per-player rate limits (create 3/min, join 1/sec, general cooldown) + teleport guard
	  * RequestSoloVoyage  -> reserved game server (TeleportData mode="Solo")
	  * RequestLobbyList   -> MemoryStoreSortedMap directory scan, sanitised, cached, retried
	  * CreateLobby        -> Public: directory record then reserved lobby server (mode="MultiplayerLobby");
	                          InviteOnly: in-place local crew lobby (multiple per server, no teleport)
	  * JoinLobby          -> atomic UpdateAsync reservation then teleport to lobby server
	  * RequestInviteList / InvitePlayer / RespondInvite / KickPlayer / LeaveLobby /
	    StartCountdown / CancelCountdown for in-place InviteOnly crews
	  * Menu-side graceful errors for lobby-only actions on non-member players

	No client ever supplies or receives a ReservedServerId / ReservedLobbyServerId.
	All MemoryStore and TeleportService calls are pcall-wrapped with bounded retries.
]]

-- Clean V1.2 branch: check the authored private target before obtaining
-- network/store/services or creating remotes; no legacy teleport fallback.
local Workspace = game:GetService("Workspace")
if Workspace:GetAttribute("TT_GameplayExperience")~="SubmarineV12"
    or game.PlaceId==98704929584390 or game.GameId==10791409101 then return end
local HttpService = game:GetService("HttpService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TeleportService = game:GetService("TeleportService")

local function loadModule(name: string): any
	local parent = script.Parent
	if parent ~= nil then
		local sibling = parent:FindFirstChild(name)
		if sibling ~= nil and sibling:IsA("ModuleScript") then
			return require(sibling)
		end
	end
	for _, folderName in ipairs({ "VoyageShared", "Voyage" }) do
		local folder = ReplicatedStorage:FindFirstChild(folderName)
		if folder ~= nil then
			local found = folder:FindFirstChild(name)
			if found ~= nil and found:IsA("ModuleScript") then
				return require(found)
			end
		end
	end
	error("[VoyageMenuServer] Missing ModuleScript " .. tostring(name))
end

local VoyageConfig = loadModule("VoyageConfig")
if VoyageConfig.RoutingAllowed~=true then return end
local VoyageData = loadModule("VoyageData")
VoyageData.configure(VoyageConfig)

local Config = VoyageConfig
local States = Config.States
local Remotes = VoyageData.ensureRemotes()

-- ---------------------------------------------------------------------------
-- Runtime mode detection (never run menu lobby logic on reserved servers)
-- ---------------------------------------------------------------------------

-- Public and VIP servers are harbor brokers, independently of untrusted arrival data.
local runtimeMode: string? = if VoyageData.isReservedServer() then nil else "Menu"
if runtimeMode=="Menu"then Workspace:SetAttribute("VoyageRuntimeMode","Menu")end

local function setLastError(message: any): ()
	local text = VoyageData.truncateMessage(message, Config.MaxMessageLength)
	Workspace:SetAttribute("VoyageLastError", text)
end

local function sendError(player: any, message: any): ()
	local text = VoyageData.truncateMessage(message, Config.MaxMessageLength)
	if text == "" then
		text = "Something went wrong on the voyage — try again."
	end
	VoyageData.safeFire(Remotes.VoyageError, player, text)
end

local function sendPreparing(player: any, message: any): ()
	local text = VoyageData.truncateMessage(message, Config.MaxMessageLength)
	if text == "" then
		return
	end
	VoyageData.safeFire(Remotes.VoyagePreparing, player, text)
end

-- ---------------------------------------------------------------------------
-- Per-player rate limits and in-flight teleport guard
-- ---------------------------------------------------------------------------

type PlayerGuard = {
	busy: boolean,
	pendingTeleport: any?,
	pendingRollback: any?,
	activeLobbyId: string?,
	createTimes: { number },
	lastJoinClock: number,
	lastActionClock: number,
}

local guards: { [any]: PlayerGuard } = {}

local function getGuard(player: any): PlayerGuard
	local guard = guards[player]
	if guard == nil then
		guard = {
			busy = false,
			pendingTeleport = nil,
			activeLobbyId = nil,
			createTimes = {},
			lastJoinClock = -math.huge,
			lastActionClock = -math.huge,
		}
		guards[player] = guard
	end
	return guard
end

local function consumeGeneralCooldown(guard: PlayerGuard): boolean
	local now = os.clock()
	if now - guard.lastActionClock < Config.GeneralRequestCooldownSeconds then
		return false
	end
	guard.lastActionClock = now
	return true
end

local function consumeCreateQuota(guard: PlayerGuard): boolean
	local now = os.clock()
	local windowStart = now - Config.CreateRateWindowSeconds
	local kept = {}
	for _, stamp in ipairs(guard.createTimes) do
		if stamp > windowStart then
			table.insert(kept, stamp)
		end
	end
	guard.createTimes = kept
	if #guard.createTimes >= Config.MaxCreateRequestsPerMinute then
		return false
	end
	table.insert(guard.createTimes, now)
	return true
end

local function consumeJoinQuota(guard: PlayerGuard): boolean
	local now = os.clock()
	local minInterval = 1 / math.max(1, Config.MaxJoinRequestsPerSecond)
	if now - guard.lastJoinClock < minInterval then
		return false
	end
	guard.lastJoinClock = now
	return true
end

-- ---------------------------------------------------------------------------
-- MemoryStore maps / helpers
-- ---------------------------------------------------------------------------

local directoryMap: any = nil
local sessionsMap: any = nil

local function getDirectoryMap(): any
	if directoryMap ~= nil then
		return directoryMap
	end
	local map, err = VoyageData.getSortedMap(Config.LobbyDirectoryStoreName)
	if map == nil then
		warn("[VoyageMenuServer] MemoryStore directory unavailable: " .. tostring(err))
		return nil
	end
	directoryMap = map
	return map
end

local function getSessionsMap(): any
	if sessionsMap ~= nil then
		return sessionsMap
	end
	local map, err = VoyageData.getSortedMap(Config.VoyageSessionsStoreName)
	if map == nil then
		warn("[VoyageMenuServer] MemoryStore sessions unavailable: " .. tostring(err))
		return nil
	end
	sessionsMap = map
	return map
end

local function removeSoloRecord(sessionId: string): ()
	local map = getSessionsMap()
	if map == nil then
		return
	end
	local ok, _, _, err = VoyageData.updateAsync(map,sessionId,function(old,sortKey)
		if type(old)~="table"or old.SessionId~=sessionId or old.Mode~="Solo"or old.State~="Launching"or #VoyageData.copyNumberList(old.ArrivedUserIds)>0 then return nil end
		local updated=VoyageData.copyTable(old);updated.State="Closed"
		return updated,sortKey
	end,Config.SoloSessionTTLSeconds,2,0.15)
	if not ok then
		warn("[VoyageMenuServer] solo session rollback failed: " .. tostring(err))
	end
end

local function rollbackJoinPending(lobbyId: string, userId: number, bookingId: string, created: boolean?): boolean
	local pendingGuard=nil
	for player,guard in pairs(guards)do if player.UserId==userId then pendingGuard=guard;break end end
	local function remember()
		if pendingGuard then pendingGuard.pendingRollback={LobbyId=lobbyId,BookingId=bookingId,Created=created,At=os.clock()}end
		return false
	end
	local map = getDirectoryMap()
	if map == nil then return remember()end
	local changed = false
	local now = Workspace:GetServerTimeNow()
	local transform = function(oldValue: any, oldSortKey: any): (any, any?)
		changed = false
		if type(oldValue) ~= "table" then
			return nil
		end
		local updated = VoyageData.pruneReservations(oldValue,Workspace:GetServerTimeNow())
		if not VoyageData.removeReservation(updated,userId,bookingId) then return nil end
		changed = true
		-- A delayed creator failure may have an already accepted sailor.
		-- Never delete that live crew; expire only this exact booking.
		if created==true and #updated.MemberUserIds==0 then updated.State=States.Closed end
		updated.LastHeartbeat = oldValue.LastHeartbeat
		updated.Expiry = oldValue.Expiry
		return updated, oldSortKey or oldValue.CreatedAt or now
	end
	local ok, value, _, err = VoyageData.updateAsync(
		map,
		lobbyId,
		transform,
		Config.LobbyDirectoryTTLSeconds,
		Config.MemoryStoreMaxAttempts,
		Config.MemoryStoreBackoffBaseSeconds
	)
	if not ok then
		warn("[VoyageMenuServer] join rollback failed: " .. tostring(err))
		setLastError("Join rollback failed")
		return remember()
	elseif value == nil and not changed then
		-- Record already gone or the user was already removed; nothing else to do.
	end
	if pendingGuard and pendingGuard.pendingRollback and pendingGuard.pendingRollback.BookingId==bookingId then pendingGuard.pendingRollback=nil end
	return true
end

local function findActiveHostedLobby(player: any, guard: PlayerGuard): (boolean?, string?)
	local map = getDirectoryMap()
	if map == nil then
		return nil, nil
	end

	if guard.activeLobbyId ~= nil then
		local ok, record = VoyageData.getAsync(map, guard.activeLobbyId, 1, 0)
		if not ok then return nil,nil end
		if type(record) == "table" then
			if record.HostUserId==player.UserId and record.State ~= States.Closed and VoyageData.isFresh(record, Workspace:GetServerTimeNow(), Config.LobbyDirectoryTTLSeconds) then
				return true, guard.activeLobbyId
			end
		end
		guard.activeLobbyId = nil
	end

	local existing,lobbyId=VoyageData.findHostedLobby(map,player.UserId,function()return Workspace:GetServerTimeNow()end)
	if existing then guard.activeLobbyId=lobbyId end
	return existing,lobbyId
end

-- Short-lived server-side *creation* fence, not a permanent ownership
-- registry. It does not modify existing lobby records and is separate
-- from the public browser map. All current-version public creators for
-- one host serialize while checking the complete bounded directory.
local CREATE_FENCE_TTL=180
local function acquireCreateFence(player)
	local map=VoyageData.getSortedMap(Config.LobbyDirectoryStoreName.."_create_fence_v1")
	local token=VoyageData.generateGuid(HttpService)
	if not map or not token then return nil end
	local key=string.format("%.0f",player.UserId)
	-- A recently confirmed creation carries its exact directory pointer.
	-- Check it by key, not only via a listing which might be changing.
	local readable,prior=VoyageData.getAsync(map,key,1,0)
	if not readable then return nil end
	local retiredToken=nil
	if type(prior)=="table" and prior.State=="Published" and VoyageData.isFiniteNumber(prior.ExpiresAt) and prior.ExpiresAt>Workspace:GetServerTimeNow()then
		if not VoyageData.validateLobbyId(prior.LobbyId)then return nil end
		local directory=getDirectoryMap();if not directory then return nil end
		local readOk,record=VoyageData.getAsync(directory,prior.LobbyId,1,0)
		if not readOk then return nil end
		if type(record)=="table" and record.HostUserId==player.UserId and record.State~=States.Closed and VoyageData.isFresh(record,Workspace:GetServerTimeNow(),Config.LobbyDirectoryTTLSeconds)then return nil end
		-- A known newly published row which is absent may still be
		-- settling. Keep its short confirmation window conservative.
		if record==nil and (not VoyageData.isFiniteNumber(prior.PublishedAt)or Workspace:GetServerTimeNow()-prior.PublishedAt<5)then return nil end
		retiredToken=prior.Token
	end
	local ok,record=VoyageData.updateAsync(map,key,function(old)
		local now=Workspace:GetServerTimeNow()
		if player.Parent~=Players then return nil end
		if old~=nil then
			if type(old)~="table" or old.Version~=1 or not VoyageData.isFiniteNumber(old.ExpiresAt)then return nil end
			if old.State=="Held" and old.Token==token and now<old.ExpiresAt then return old end
			if now<old.ExpiresAt then
				if old.State=="Held" then return nil end
				if old.State=="Published" and (retiredToken==nil or old.Token~=retiredToken)then return nil end
			end
			if old.State~="Held" and old.State~="Released"and old.State~="Published"then return nil end
		end
		return {Version=1,State="Held",Token=token,ExpiresAt=now+CREATE_FENCE_TTL}
	end,CREATE_FENCE_TTL,Config.MemoryStoreMaxAttempts,Config.MemoryStoreBackoffBaseSeconds)
	if not ok or type(record)~="table" or record.State~="Held" or record.Token~=token then return nil end
	return {Map=map,Key=key,Token=token,ExpiresAt=record.ExpiresAt}
end
local function settleCreateFence(fence)
	-- Unknown write outcome: never release before the old record's
	-- logical expiry. A tardy directory write is then stale by design.
	if fence.UnknownWrite and not fence.ConfirmedLobbyId then return end
	VoyageData.updateAsync(fence.Map,fence.Key,function(old)
		if type(old)~="table"or old.State~="Held"or old.Token~=fence.Token then return nil end
		if fence.ConfirmedLobbyId then
			return {Version=1,State="Published",Token=fence.Token,LobbyId=fence.ConfirmedLobbyId,PublishedAt=Workspace:GetServerTimeNow(),ExpiresAt=fence.ExpiresAt}
		end
		return {Version=1,State="Released",Token=fence.Token,ExpiresAt=Workspace:GetServerTimeNow()}
	end,CREATE_FENCE_TTL,2,.15)
end

-- ---------------------------------------------------------------------------
-- In-place invite-only lobby (local to this Menu server; never listed/reserved)
-- ---------------------------------------------------------------------------

local localLobbies = {} :: { [string]: any }
local playerLobby = {} :: { [number]: string }
local pendingInvites = {} :: { [number]: { lobbyId: string, inviteId: string } }
local lastActiveLobbyId: string? = nil

local beginLocalLaunch: (any, number, boolean?) -> ()
local handleLocalLaunchFailure: (any, number, string?) -> ()
local cancelLocalCountdown: (any, string?) -> boolean
local deleteLocalLobby: (any, any?, boolean?) -> ()
local scheduleInviteExpiry: (any, any) -> ()

local function findPlayerByUserId(userId: number): any?
	for _, candidate in ipairs(Players:GetPlayers()) do
		if candidate.UserId == userId then
			return candidate
		end
	end
	return nil
end

local function getPlayerLocalLobby(player: any): any?
	if player == nil then
		return nil
	end
	local lobbyId = playerLobby[player.UserId]
	if lobbyId == nil then
		return nil
	end
	return localLobbies[lobbyId]
end

local function isLocalLobbyMember(player: any): boolean
	return getPlayerLocalLobby(player) ~= nil
end

local function getLocalHostDisplayName(lobby: any): string
	if lobby == nil or lobby.hostUserId == nil then
		return "Sailor"
	end
	local member = lobby.members[lobby.hostUserId]
	if member ~= nil then
		return member.displayName
	end
	return "Sailor"
end

local function updateLocalLobbyAttributes(): ()
	local lobby = nil
	if lastActiveLobbyId ~= nil then
		lobby = localLobbies[lastActiveLobbyId]
	end
	if lobby == nil then
		for _, candidate in pairs(localLobbies) do
			lobby = candidate
			break
		end
	end
	if lobby == nil then
		Workspace:SetAttribute("VoyageState", States.Closed)
		Workspace:SetAttribute("VoyageHostUserId", nil)
		Workspace:SetAttribute("VoyageMemberCount", 0)
		Workspace:SetAttribute("VoyageCountdownRemaining", 0)
		return
	end
	Workspace:SetAttribute("VoyageState", lobby.state)
	Workspace:SetAttribute("VoyageHostUserId", lobby.hostUserId)
	Workspace:SetAttribute("VoyageMemberCount", #lobby.memberOrder)
	local remaining = 0
	if lobby.state == States.Countdown and lobby.launchAt ~= nil then
		remaining = math.max(0, lobby.launchAt - Workspace:GetServerTimeNow())
	end
	Workspace:SetAttribute("VoyageCountdownRemaining", remaining)
end

local function buildLocalLobbyState(lobby: any): any
	local members = {}
	for _, userId in ipairs(lobby.memberOrder) do
		local member = lobby.members[userId]
		if member ~= nil then
			table.insert(members, {
				UserId = userId,
				DisplayName = member.displayName,
				IsHost = userId == lobby.hostUserId,
			})
		end
	end
	return VoyageData.buildLobbyState({
		LobbyId = lobby.lobbyId,
		HostUserId = lobby.hostUserId,
		HostDisplayName = getLocalHostDisplayName(lobby),
		Capacity = lobby.capacity,
		Members = members,
		State = lobby.state,
		Visibility = lobby.visibility,
		InviteCode = lobby.inviteCode,
		LaunchAt = lobby.launchAt,
		SessionId = lobby.sessionId,
		Message = lobby.message,
		CanInvite = lobby.state==States.Open and #lobby.memberOrder<lobby.capacity,
		CanRetryLaunch = lobby.state==States.Launching and lobby.launchFailed==true and lobby.retryBlocked~=true,
		LaunchFailed=lobby.state==States.Launching and lobby.launchFailed==true,
	}, true)
end

local function publishLocalLobbyState(lobby: any): ()
	if lobby == nil or localLobbies[lobby.lobbyId] ~= lobby then
		return
	end
	lastActiveLobbyId = lobby.lobbyId
	local payload = buildLocalLobbyState(lobby)
	for _, userId in ipairs(lobby.memberOrder) do
		local memberPlayer = findPlayerByUserId(userId)
		if memberPlayer ~= nil then
			VoyageData.safeFire(Remotes.LobbyState, memberPlayer, payload)
		end
	end
	updateLocalLobbyAttributes()
end

-- Pending invites ------------------------------------------------------------

local function clearLocalInviteRecord(lobby: any, record: any): ()
	if type(lobby) ~= "table" or type(record) ~= "table" then
		return
	end
	local inviteId = record.inviteId
	if inviteId ~= nil and lobby.invites[inviteId] == record then
		lobby.invites[inviteId] = nil
	end
	local pending = pendingInvites[record.targetUserId]
	if pending ~= nil and pending.lobbyId == lobby.lobbyId and pending.inviteId == inviteId then
		pendingInvites[record.targetUserId] = nil
	end
end

local function clearLobbyInvites(lobby: any): ()
	if type(lobby) ~= "table" or lobby.invites == nil then
		return
	end
	for _, record in pairs(lobby.invites) do
		local pending = pendingInvites[record.targetUserId]
		if pending ~= nil and pending.lobbyId == lobby.lobbyId and pending.inviteId == record.inviteId then
			pendingInvites[record.targetUserId] = nil
		end
	end
	lobby.invites = {}
end

local function cancelPendingInviteForUser(userId: number): ()
	local pending = pendingInvites[userId]
	if pending == nil then
		return
	end
	local lobby = localLobbies[pending.lobbyId]
	if lobby ~= nil then
		local record = lobby.invites[pending.inviteId]
		if record ~= nil then
			clearLocalInviteRecord(lobby, record)
			return
		end
	end
	pendingInvites[userId] = nil
end

local function sendInviteResult(record: any, accepted: boolean, reason: string): ()
	if type(record) ~= "table" then
		return
	end
	local inviter = findPlayerByUserId(record.fromUserId)
	if inviter == nil then
		return
	end
	VoyageData.safeFire(Remotes.InviteResult, inviter, VoyageData.buildInviteResult({
		InviteId = record.inviteId,
		TargetUserId = record.targetUserId,
		TargetDisplayName = record.targetDisplayName,
		Accepted = accepted,
		Reason = reason,
	}))
end

local function expireLocalInvite(lobby: any, record: any): ()
	if localLobbies[lobby.lobbyId] ~= lobby or lobby.invites[record.inviteId] ~= record then
		return
	end
	clearLocalInviteRecord(lobby, record)
	sendInviteResult(record, false, "expired")
end

scheduleInviteExpiry = function(lobby: any, record: any): ()
	task.spawn(function()
		while localLobbies[lobby.lobbyId] == lobby and lobby.invites[record.inviteId] == record do
			local remaining = record.expiresAt - Workspace:GetServerTimeNow()
			if remaining <= 0 then
				break
			end
			task.wait(remaining)
		end
		expireLocalInvite(lobby, record)
	end)
end

-- Members --------------------------------------------------------------------

local addLocalMember: (any, any) -> boolean

local function createLocalLobby(player: any, capacity: number): any?
	local lobbyId = VoyageData.generateGuid(HttpService)
	if lobbyId == nil then
		return nil
	end
	local lobby = {
		lobbyId = lobbyId,
		inviteCode = VoyageData.makeInviteCode(),
		hostUserId = nil :: number?,
		capacity = capacity,
		visibility = "InviteOnly",
		state = States.Open,
		launchAt = nil :: number?,
		sessionId = nil :: string?,
		gameServerId = nil :: string?,
		sessionExpectedUserIds = nil :: { number }?,
		sessionCreatedAt = nil :: number?,
		sessionHostUserId = nil :: number?,
		transferStarted = false,
		launchAttemptId = nil :: string?,
		retryBlocked = false,
		message = nil :: string?,
		generation = 0,
		launchToken = 0,
		launchFailed = false,
		joinCounter = 0,
		memberOrder = {} :: { number },
		members = {} :: { [number]: any },
		invites = {} :: { [string]: any },
	}
	localLobbies[lobbyId] = lobby
	addLocalMember(lobby, player)
	return lobby
end

addLocalMember = function(lobby: any, player: any): boolean
	local userId = player.UserId
	if lobby.members[userId] ~= nil or playerLobby[userId] ~= nil then
		return false
	end
	if #lobby.memberOrder >= lobby.capacity then
		return false
	end
	if lobby.hostUserId == nil then
		lobby.hostUserId = userId
	end
	lobby.joinCounter += 1
	lobby.members[userId] = {
		userId = userId,
		displayName = VoyageData.sanitizeDisplayName(player.DisplayName),
		joinOrder = lobby.joinCounter,
	}
	table.insert(lobby.memberOrder, userId)
	playerLobby[userId] = lobby.lobbyId
	player:SetAttribute("VoyageLobbyId", lobby.lobbyId)
	return true
end

local function removeLocalMember(lobby: any, userId: number): boolean
	if lobby.members[userId] == nil then
		return false
	end
	lobby.members[userId] = nil
	local index = table.find(lobby.memberOrder, userId)
	if index ~= nil then
		table.remove(lobby.memberOrder, index)
	end
	if playerLobby[userId] == lobby.lobbyId then
		playerLobby[userId] = nil
	end
	local pending = pendingInvites[userId]
	if pending ~= nil and pending.lobbyId == lobby.lobbyId then
		local record = lobby.invites[pending.inviteId]
		if record ~= nil then
			clearLocalInviteRecord(lobby, record)
		else
			pendingInvites[userId] = nil
		end
	end
	local memberPlayer = findPlayerByUserId(userId)
	if memberPlayer ~= nil then
		memberPlayer:SetAttribute("VoyageLobbyId", nil)
	end
	return true
end

deleteLocalLobby = function(lobby: any, message: any?, notifyMembers: boolean?): ()
	if type(lobby) ~= "table" then
		return
	end
	local remaining = {}
	if notifyMembers ~= false then
		for _, userId in ipairs(lobby.memberOrder) do
			local memberPlayer = findPlayerByUserId(userId)
			if memberPlayer ~= nil then
				table.insert(remaining, memberPlayer)
			end
		end
	end
	local exited = VoyageData.buildLobbyExited("closed", message)
	localLobbies[lobby.lobbyId] = nil
	lobby.generation += 1
	lobby.launchToken += 1
	for _, userId in ipairs(lobby.memberOrder) do
		if playerLobby[userId] == lobby.lobbyId then
			playerLobby[userId] = nil
		end
	end
	clearLobbyInvites(lobby)
	lobby.memberOrder = {}
	lobby.members = {}
	lobby.state = States.Closed
	if lastActiveLobbyId == lobby.lobbyId then
		lastActiveLobbyId = nil
	end
	updateLocalLobbyAttributes()
	for _, memberPlayer in ipairs(remaining) do
		memberPlayer:SetAttribute("VoyageLobbyId", nil)
		VoyageData.safeFire(Remotes.LobbyExited, memberPlayer, exited)
	end
end

-- Countdown / launch ---------------------------------------------------------

cancelLocalCountdown = function(lobby: any, message: string?): boolean
	if localLobbies[lobby.lobbyId] ~= lobby or lobby.state ~= States.Countdown then
		return false
	end
	lobby.generation += 1
	lobby.launchToken += 1
	lobby.state = States.Open
	lobby.launchAt = nil
	lobby.sessionId = nil
	lobby.gameServerId = nil
	lobby.sessionExpectedUserIds = nil
	lobby.sessionCreatedAt = nil
	lobby.sessionHostUserId = nil
	lobby.transferStarted = false
	lobby.launchAttemptId = nil
	lobby.retryBlocked = false
	lobby.message = nil
	lobby.launchFailed = false
	publishLocalLobbyState(lobby)
	if message ~= nil then
		for _, userId in ipairs(lobby.memberOrder) do
			local memberPlayer = findPlayerByUserId(userId)
			if memberPlayer ~= nil then
				VoyageData.safeFire(Remotes.VoyageError, memberPlayer, message)
			end
		end
	end
	return true
end

handleLocalLaunchFailure = function(lobby: any, token: number, detail: string?): ()
	if localLobbies[lobby.lobbyId] ~= lobby or lobby.state ~= States.Launching then
		return
	end
	if lobby.launchToken ~= token then
		return
	end
	if detail ~= nil then
		warn("[VoyageMenuServer] local launch failure: " .. tostring(detail))
		setLastError(detail)
	end
	lobby.launchToken += 1
	lobby.generation += 1
	-- Freeze the original roster and destination once a transfer can have
	-- begun. Retry missing sailors into that same live session, not a new
	-- countdown/server. Explicit leaving is still available on failure.
	lobby.state = States.Launching
	lobby.launchAt = nil
	lobby.launchAttemptId=nil
	lobby.launchFailed = true
	lobby.message = if lobby.retryBlocked then "The original voyage is unavailable. Leave the crew to start a new voyage." else "The voyage could not begin — retry the same voyage."
	publishLocalLobbyState(lobby)
	for _, userId in ipairs(lobby.memberOrder) do
		local memberPlayer = findPlayerByUserId(userId)
		if memberPlayer ~= nil then
			VoyageData.safeFire(Remotes.VoyageError, memberPlayer, lobby.message)
		end
	end
end

local spawnLocalCountdownWorker: (any, number) -> ()

beginLocalLaunch = function(lobby: any, generation: number, isRetry: boolean?): ()
	if localLobbies[lobby.lobbyId] ~= lobby or lobby.generation ~= generation or (isRetry==true and lobby.state~=States.Launching or isRetry~=true and lobby.state~=States.Countdown) then
		return
	end
	local lobbyId = lobby.lobbyId
	if lobbyId == nil then
		return
	end

	local crew = {}
	local roster = {}
	for _, userId in ipairs(lobby.memberOrder) do
		local memberPlayer = findPlayerByUserId(userId)
		if memberPlayer ~= nil then
			table.insert(crew, memberPlayer)
			table.insert(roster, userId)
		end
	end
	if #crew == 0 then
		deleteLocalLobby(lobby, "The crew has dispersed — the voyage was cancelled.", false)
		return
	end
	if #crew < Config.MinCrew then
		cancelLocalCountdown(lobby, "Not enough crew to set sail.")
		return
	end
	if #crew > Config.MaxCrew then
		cancelLocalCountdown(lobby, "The crew is larger than the ship allows.")
		return
	end

	lobby.generation += 1
	lobby.state = States.Launching
	lobby.message = nil
	lobby.launchFailed = false
	lobby.launchToken += 1
	local token = lobby.launchToken

	if lobby.sessionId == nil or lobby.gameServerId == nil then
		local sessionId = VoyageData.generateGuid(HttpService)
		local gameServerId = VoyageData.generateGuid(HttpService)
		if sessionId == nil or gameServerId == nil then
			handleLocalLaunchFailure(lobby, token, "GUID generation failed for voyage session")
			return
		end
		lobby.sessionId = sessionId
		lobby.gameServerId = gameServerId
		lobby.sessionExpectedUserIds = roster
		lobby.sessionCreatedAt = Workspace:GetServerTimeNow()
		lobby.sessionHostUserId=lobby.hostUserId
	end

	local sessions = getSessionsMap()
	if sessions == nil then
		handleLocalLaunchFailure(lobby, token, "Voyage sessions store unavailable")
		return
	end

	local baseRecord = VoyageData.newSessionRecord({
		SessionId = lobby.sessionId,
		Mode = "Multiplayer",
		LobbyId = lobbyId,
		GameServerId = lobby.gameServerId,
		PlaceId = Config.GamePlaceId,
		ExpectedUserIds = lobby.sessionExpectedUserIds,
		HostUserId = lobby.sessionHostUserId,
		State = "Launching",
		CreatedAt = lobby.sessionCreatedAt,
		TTLSeconds = Config.VoyageSessionTTLSeconds,
	})
	local rejectedOriginal=false
	local sessionTransform = function(oldValue: any, oldSortKey: any): (any, any?)
		rejectedOriginal=false
		if localLobbies[lobbyId]~=lobby or lobby.launchToken~=token then return nil end
		if oldValue==nil and lobby.transferStarted then rejectedOriginal=true;return nil end
		local updated = VoyageData.copyTable(baseRecord)
		if type(oldValue) == "table" then
			local expected=VoyageData.copyNumberList(oldValue.ExpectedUserIds)
			if oldValue.SessionId~=baseRecord.SessionId or oldValue.GameServerId~=baseRecord.GameServerId or oldValue.LobbyId~=lobbyId or oldValue.PlaceId~=Config.GamePlaceId or oldValue.Mode~="Multiplayer" or oldValue.HostUserId~=baseRecord.HostUserId or (oldValue.State~="Launching"and oldValue.State~="Active") or not VoyageData.isFresh(oldValue,Workspace:GetServerTimeNow(),Config.VoyageSessionTTLSeconds) or #expected~=#baseRecord.ExpectedUserIds then rejectedOriginal=true;return nil end
			for i,uid in ipairs(expected)do if uid~=baseRecord.ExpectedUserIds[i]then rejectedOriginal=true;return nil end end
			updated=VoyageData.copyTable(oldValue)
		elseif oldValue~=nil then rejectedOriginal=true;return nil
		end
		local now = Workspace:GetServerTimeNow()
		updated.LastHeartbeat = now
		updated.Expiry = now + Config.VoyageSessionTTLSeconds
		return updated, oldSortKey or updated.CreatedAt or now
	end
	local sessionOk, savedSession, _, sessionErr = VoyageData.updateAsync(
		sessions,
		lobby.sessionId,
		sessionTransform,
		Config.VoyageSessionTTLSeconds,
		Config.MemoryStoreMaxAttempts,
		Config.MemoryStoreBackoffBaseSeconds
	)
	if not sessionOk or type(savedSession)~="table" then
		if localLobbies[lobbyId]~=lobby or lobby.launchToken~=token then return end
		if sessionOk and rejectedOriginal then lobby.retryBlocked=true end
		handleLocalLaunchFailure(lobby, token, "Session record write failed: " .. tostring(sessionErr))
		return
	end
	if localLobbies[lobbyId]~=lobby or lobby.launchToken~=token then return end
	-- Only still-present original sailors without a confirmed arrival are
	-- eligible on retry, including host-first or guest-first displacement.
	crew={};local arrived=VoyageData.copyNumberList(savedSession.ArrivedUserIds)
	for _,uid in ipairs(lobby.sessionExpectedUserIds)do
		local memberPlayer=findPlayerByUserId(uid)
		if lobby.members[uid] and memberPlayer and not table.find(arrived,uid)then table.insert(crew,memberPlayer)end
	end
	if #crew==0 then lobby.retryBlocked=true;handleLocalLaunchFailure(lobby,token,"No unarrived sailors remain");return end
	local attemptId=VoyageData.generateGuid(HttpService)
	if not attemptId then handleLocalLaunchFailure(lobby,token,"Launch attempt identity unavailable");return end
	lobby.launchAttemptId=attemptId

	local options = Instance.new("TeleportOptions")
	options.ReservedServerId = lobby.gameServerId
	options:SetTeleportData(VoyageData.gameTeleportData(lobbyId, lobby.sessionId,attemptId))

	for _, memberPlayer in ipairs(crew) do
		VoyageData.safeFire(Remotes.VoyagePreparing, memberPlayer, "Setting sail…")
	end
	publishLocalLobbyState(lobby)

	local ok, err = pcall(function()
		lobby.transferStarted=true
		TeleportService:TeleportAsync(Config.GamePlaceId, crew, options)
	end)
	if not ok then
		handleLocalLaunchFailure(lobby, token, "TeleportAsync error: " .. tostring(err))
		return
	end

	task.delay(Config.LaunchWatchdogSeconds, function()
		if localLobbies[lobby.lobbyId] ~= lobby or lobby.state ~= States.Launching then
			return
		end
		if lobby.launchToken ~= token then
			return
		end
		if #lobby.memberOrder > 0 then
			handleLocalLaunchFailure(lobby, token, "Teleport did not complete before watchdog")
		end
	end)
end

spawnLocalCountdownWorker = function(lobby: any, generation: number): ()
	task.spawn(function()
		while true do
			if localLobbies[lobby.lobbyId] ~= lobby or lobby.generation ~= generation or lobby.state ~= States.Countdown then
				return
			end
			local launchAt = lobby.launchAt
			if launchAt == nil then
				return
			end
			local remaining = launchAt - Workspace:GetServerTimeNow()
			if remaining <= 0 then
				break
			end
			Workspace:SetAttribute("VoyageCountdownRemaining", remaining)
			task.wait(math.min(Config.CountdownAttributeIntervalSeconds, remaining))
		end
		if localLobbies[lobby.lobbyId] ~= lobby or lobby.generation ~= generation or lobby.state ~= States.Countdown then
			return
		end
		Workspace:SetAttribute("VoyageCountdownRemaining", 0)
		beginLocalLaunch(lobby, generation)
	end)
end

-- Remote handlers (Menu runtime) --------------------------------------------

local function handleRequestInviteList(player: any): ()
	local candidates = {}
	local lobby = getPlayerLocalLobby(player)
	if lobby ~= nil and lobby.hostUserId == player.UserId and lobby.state==States.Open and #lobby.memberOrder<lobby.capacity then
		for _, candidate in ipairs(Players:GetPlayers()) do
			local userId = candidate.UserId
			if userId ~= player.UserId
				and playerLobby[userId] == nil
				and pendingInvites[userId] == nil
			then
				local candidateGuard = guards[candidate]
				local occupied = candidateGuard ~= nil and (candidateGuard.busy or candidateGuard.pendingTeleport ~= nil)
				if not occupied then
					table.insert(candidates, {
						UserId = userId,
						DisplayName = candidate.DisplayName,
					})
				end
			end
		end
	end
	VoyageData.safeFire(Remotes.InvitePlayerList, player, VoyageData.buildInviteCandidateList(candidates))
end

local function handleInvitePlayer(player: any, rawTargetUserId: any): ()
	local targetUserId = VoyageData.validateUserId(rawTargetUserId)
	if targetUserId == nil then
		return
	end
	local lobby = getPlayerLocalLobby(player)
	if lobby == nil then
		sendError(player, "Open an invite-only crew before inviting sailors.")
		return
	end
	if lobby.hostUserId ~= player.UserId then
		sendError(player, "Only the crew leader can invite sailors.")
		return
	end
	if lobby.state ~= States.Open then
		sendError(player, "Invites can only be sent before the countdown starts.")
		return
	end
	if targetUserId == player.UserId then
		sendError(player, "You cannot invite yourself.")
		return
	end
	if #lobby.memberOrder >= lobby.capacity then
		sendError(player, "Your crew is already full.")
		return
	end
	local targetPlayer = findPlayerByUserId(targetUserId)
	if targetPlayer == nil then
		sendError(player, "That sailor is no longer in the harbor.")
		return
	end
	if playerLobby[targetUserId] ~= nil then
		sendError(player, "That sailor is already in a crew.")
		return
	end
	if pendingInvites[targetUserId] ~= nil then
		sendError(player, "That sailor already has a pending invite.")
		return
	end
	local targetGuard = guards[targetPlayer]
	if targetGuard ~= nil and (targetGuard.busy or targetGuard.pendingTeleport ~= nil) then
		sendError(player, "That sailor is already booked on a voyage.")
		return
	end
	local inviteId = VoyageData.generateGuid(HttpService)
	if inviteId == nil then
		sendError(player, "Could not send the invite — try again.")
		return
	end
	local timeout = Config.InviteTimeoutSeconds
	local now = Workspace:GetServerTimeNow()
	local record = {
		inviteId = inviteId,
		lobbyId = lobby.lobbyId,
		fromUserId = player.UserId,
		targetUserId = targetUserId,
		targetDisplayName = VoyageData.sanitizeDisplayName(targetPlayer.DisplayName),
		expiresAt = now + timeout,
	}
	lobby.invites[inviteId] = record
	pendingInvites[targetUserId] = {
		lobbyId = lobby.lobbyId,
		inviteId = inviteId,
	}

	VoyageData.safeFire(Remotes.LobbyInvite, targetPlayer, VoyageData.buildLobbyInvite({
		InviteId = inviteId,
		FromUserId = player.UserId,
		FromDisplayName = getLocalHostDisplayName(lobby),
		LobbyId = lobby.lobbyId,
		Capacity = lobby.capacity,
		MemberCount = #lobby.memberOrder,
		TimeoutSeconds = timeout,
		ExpiresAt = record.expiresAt,
	}))
	scheduleInviteExpiry(lobby, record)
end

local function handleRespondInvite(player: any, rawInviteId: any, rawAccept: any): ()
	if type(rawAccept) ~= "boolean" then
		return
	end
	local inviteId = VoyageData.validateInviteId(rawInviteId)
	if inviteId == nil then
		sendError(player, "That crew invite is no longer available.")
		return
	end
	local pending = pendingInvites[player.UserId]
	if pending == nil or pending.inviteId ~= inviteId then
		sendError(player, "That crew invite is no longer available.")
		return
	end
	local lobby = localLobbies[pending.lobbyId]
	local record = if lobby ~= nil then lobby.invites[inviteId] else nil
	if type(record) ~= "table" then
		if lobby ~= nil then
			local stillPending = pendingInvites[player.UserId]
			if stillPending ~= nil and stillPending.inviteId == inviteId then
				pendingInvites[player.UserId] = nil
			end
		else
			pendingInvites[player.UserId] = nil
		end
		sendError(player, "That crew invite is no longer available.")
		return
	end
	if Workspace:GetServerTimeNow() > record.expiresAt then
		clearLocalInviteRecord(lobby, record)
		sendInviteResult(record, false, "expired")
		sendError(player, "That crew invite has expired.")
		return
	end
	if not rawAccept then
		clearLocalInviteRecord(lobby, record)
		sendInviteResult(record, false, "declined")
		return
	end
	if lobby.state ~= States.Open then
		clearLocalInviteRecord(lobby, record)
		sendInviteResult(record, false, "unavailable")
		sendError(player, "That crew is no longer available.")
		return
	end
	if playerLobby[player.UserId] ~= nil then
		clearLocalInviteRecord(lobby, record)
		sendInviteResult(record, false, "unavailable")
		sendError(player, "You are already in a crew.")
		return
	end
	if #lobby.memberOrder >= lobby.capacity then
		clearLocalInviteRecord(lobby, record)
		sendInviteResult(record, false, "full")
		sendError(player, "That crew is already full.")
		return
	end
	local guard = getGuard(player)
	if guard.busy or guard.pendingTeleport ~= nil then
		clearLocalInviteRecord(lobby, record)
		sendInviteResult(record, false, "unavailable")
		sendError(player, "A voyage request is already in progress.")
		return
	end
	clearLocalInviteRecord(lobby, record)
	if not addLocalMember(lobby, player) then
		sendInviteResult(record, false, "full")
		sendError(player, "That crew is already full.")
		return
	end
	publishLocalLobbyState(lobby)
	sendInviteResult(record, true, "joined")
end

local function handleLocalHostLeft(lobby: any): ()
	-- Invites belong to the departing host; cancel them so nobody joins on a stale invite.
	clearLobbyInvites(lobby)
	if #lobby.memberOrder == 0 then
		deleteLocalLobby(lobby, "The captain closed the crew.", false)
		return
	end
	local newHostId = lobby.memberOrder[1]
	lobby.hostUserId = newHostId
	if lobby.state == States.Countdown and #lobby.memberOrder < Config.MinCrew then
		cancelLocalCountdown(lobby, "Not enough crew to set sail.")
		return
	end
	publishLocalLobbyState(lobby)
end

local function handleKickLocalPlayer(player: any, rawTargetUserId: any): ()
	local targetUserId = VoyageData.validateUserId(rawTargetUserId)
	if targetUserId == nil then
		return
	end
	local lobby = getPlayerLocalLobby(player)
	if lobby == nil then
		sendError(player, "You are not aboard a crew lobby.")
		return
	end
	if lobby.hostUserId ~= player.UserId then
		sendError(player, "Only the crew leader can remove sailors.")
		return
	end
	if targetUserId == player.UserId then
		sendError(player, "You cannot remove yourself from the crew.")
		return
	end
	if lobby.state == States.Launching then
		sendError(player, "The voyage is already setting sail.")
		return
	end
	if lobby.members[targetUserId] == nil then
		sendError(player, "That sailor is not in your crew.")
		return
	end
	local wasCountdown = lobby.state == States.Countdown
	removeLocalMember(lobby, targetUserId)
	local targetPlayer = findPlayerByUserId(targetUserId)
	if targetPlayer ~= nil then
		VoyageData.safeFire(Remotes.LobbyExited, targetPlayer, VoyageData.buildLobbyExited("kicked", "The captain removed you from the crew."))
	end
	if #lobby.memberOrder == 0 then
		deleteLocalLobby(lobby, "The captain closed the crew.", false)
		return
	end
	if wasCountdown and #lobby.memberOrder < Config.MinCrew then
		cancelLocalCountdown(lobby, "Not enough crew to set sail.")
		return
	end
	publishLocalLobbyState(lobby)
end

local function handleLeaveLocalLobby(player: any): ()
	local lobby = getPlayerLocalLobby(player)
	if lobby == nil then
		sendError(player, "You are not aboard a crew lobby.")
		return
	end
	if lobby.state == States.Launching and not lobby.launchFailed then
		sendError(player, "The voyage is already setting sail.")
		return
	end
	local wasHost = lobby.hostUserId == player.UserId
	local wasCountdown = lobby.state == States.Countdown
	removeLocalMember(lobby, player.UserId)
	VoyageData.safeFire(Remotes.LobbyExited, player, VoyageData.buildLobbyExited("left", "You left the crew."))
	if wasHost then
		handleLocalHostLeft(lobby)
		return
	end
	if #lobby.memberOrder == 0 then
		deleteLocalLobby(lobby, nil, false)
		return
	end
	if wasCountdown and #lobby.memberOrder < Config.MinCrew then
		cancelLocalCountdown(lobby, "Not enough crew to set sail.")
		return
	end
	publishLocalLobbyState(lobby)
end

local function handleStartLocalCountdown(lobby: any, player: any): ()
	if lobby == nil or localLobbies[lobby.lobbyId] ~= lobby or lobby.members[player.UserId] == nil then
		sendError(player, "You are not aboard a crew lobby.")
		return
	end
	if player.UserId ~= lobby.hostUserId then
		sendError(player, "Only the crew leader can start the voyage.")
		return
	end
	if lobby.state == States.Countdown then
		sendError(player, "The countdown is already underway.")
		return
	elseif lobby.state == States.Launching then
		if lobby.launchFailed and not lobby.retryBlocked then lobby.launchFailed=false;beginLocalLaunch(lobby,lobby.generation,true);return end
		sendError(player, "The voyage is already setting sail.")
		return
	elseif lobby.state ~= States.Open then
		sendError(player, "The voyage is not ready to start.")
		return
	end
	local count = #lobby.memberOrder
	if count < Config.MinCrew then
		sendError(player, "At least one sailor is needed to set sail.")
		return
	end
	if count > Config.MaxCrew then
		sendError(player, "The crew is larger than the ship allows.")
		return
	end
	local launchAt = Workspace:GetServerTimeNow() + Config.LaunchCountdownSeconds
	lobby.state = States.Countdown
	lobby.launchAt = launchAt
	lobby.sessionId = nil
	lobby.gameServerId = nil
	lobby.sessionExpectedUserIds = nil
	lobby.sessionCreatedAt = nil
	lobby.sessionHostUserId=nil;lobby.transferStarted=false;lobby.launchAttemptId=nil;lobby.retryBlocked=false
	lobby.message = nil
	lobby.launchFailed = false
	lobby.launchToken += 1
	lobby.generation += 1
	local generation = lobby.generation
	publishLocalLobbyState(lobby)
	for _, userId in ipairs(lobby.memberOrder) do
		local memberPlayer = findPlayerByUserId(userId)
		if memberPlayer ~= nil then
			VoyageData.safeFire(Remotes.CountdownStarted, memberPlayer, launchAt)
		end
	end
	spawnLocalCountdownWorker(lobby, generation)
end

local function handleCancelLocalCountdown(lobby: any, player: any): ()
	if lobby == nil or localLobbies[lobby.lobbyId] ~= lobby or lobby.members[player.UserId] == nil then
		sendError(player, "You are not aboard a crew lobby.")
		return
	end
	if player.UserId ~= lobby.hostUserId then
		sendError(player, "Only the crew leader can cancel the countdown.")
		return
	end
	if lobby.state == States.Launching then
		sendError(player, "The voyage is already setting sail.")
		return
	end
	if lobby.state ~= States.Countdown or not cancelLocalCountdown(lobby, nil) then
		sendError(player, "There is no countdown to cancel.")
	end
end

local function handleLocalPlayerRemoving(player: any): ()
	local userId = player.UserId
	local lobby = getPlayerLocalLobby(player)
	if lobby == nil then
		cancelPendingInviteForUser(userId)
		return
	end
	local wasHost = lobby.hostUserId == userId
	local wasCountdown = lobby.state == States.Countdown
	local wasLaunching = lobby.state == States.Launching
	removeLocalMember(lobby, userId)
	if #lobby.memberOrder == 0 then
		deleteLocalLobby(lobby, "The crew has dispersed — the voyage was cancelled.", false)
		return
	end
	if wasHost then
		handleLocalHostLeft(lobby)
		return
	end
	if wasLaunching then
		return
	end
	if wasCountdown and #lobby.memberOrder < Config.MinCrew then
		cancelLocalCountdown(lobby, "Not enough crew to set sail.")
		return
	end
	publishLocalLobbyState(lobby)
end

-- ---------------------------------------------------------------------------
-- TeleportInitFailed: clear guards, roll back pending records, notify player
-- ---------------------------------------------------------------------------

TeleportService.TeleportInitFailed:Connect(function(player: any, teleportResult: any, errorMessage: any, placeId: any, teleportOptions: any)
	local data=VoyageData.failureTeleportData(teleportOptions)
	local guard = guards[player]
	local pending = if guard ~= nil then guard.pendingTeleport else nil
	if pending == nil then
		local lobby = getPlayerLocalLobby(player)
		if lobby ~= nil and lobby.state == States.Launching and data and placeId==Config.GamePlaceId
			and data.mode=="Multiplayer"and data.lobbyId==lobby.lobbyId and data.sessionId==lobby.sessionId
			and lobby.launchAttemptId~=nil and data.attemptId==lobby.launchAttemptId then
			local structured = string.format(
				"LocalLaunch TeleportInitFailed player=%s result=%s place=%s message=%s",
				tostring(player.UserId),
				tostring(teleportResult),
				tostring(placeId),
				tostring(errorMessage)
			)
			handleLocalLaunchFailure(lobby, lobby.launchToken, structured)
		end
		return
	end
	if not data or data.attemptId~=pending.attemptId then return end
	if pending.kind=="Solo"then
		if placeId~=Config.GamePlaceId or data.mode~="Solo"or data.sessionId~=pending.sessionId then return end
	else
		if placeId~=Config.LobbyPlaceId or data.mode~="MultiplayerLobby"or data.lobbyId~=pending.lobbyId or data.bookingId~=pending.bookingId then return end
	end
	local structured = string.format(
		"TeleportInitFailed player=%s result=%s place=%s message=%s",
		tostring(player.UserId),
		tostring(teleportResult),
		tostring(placeId),
		tostring(errorMessage)
	)
	warn("[VoyageMenuServer] " .. structured)
	setLastError(structured)

	-- Retire the exact operation before a yielding MemoryStore rollback.
	-- Keep the busy guard until rollback completes; duplicate callbacks and
	-- watchdogs cannot clear or report against a newer operation.
	guard.pendingTeleport=nil
	local message
	if pending.kind=="Solo" then
		removeSoloRecord(pending.sessionId);message="The tide would not carry you out — try again."
	elseif pending.kind=="CreateLobby" then
		rollbackJoinPending(pending.lobbyId,pending.hostUserId,pending.bookingId,true)
		if guard.activeLobbyId==pending.lobbyId then guard.activeLobbyId=nil end
		message="Could not open your crew lobby — try again."
	elseif pending.kind=="JoinLobby" then
		rollbackJoinPending(pending.lobbyId,pending.userId,pending.bookingId)
		message="Could not join that crew — try again."
	end
	if guards[player]~=guard then return end
	guard.busy=false
	if message then sendError(player,message)end
end)

-- Silent failure cannot leave a source player busy forever. Only the
-- exact still-pending operation may clear its own guard/reservation.
local function watchPending(player,guard,pending)
	task.delay(Config.LaunchWatchdogSeconds,function()
		if player.Parent==nil or guards[player]~=guard or guard.pendingTeleport~=pending then return end
		guard.pendingTeleport=nil
		if pending.kind=="Solo"then removeSoloRecord(pending.sessionId)
		else rollbackJoinPending(pending.lobbyId,pending.userId or pending.hostUserId,pending.bookingId,pending.kind=="CreateLobby")
			if guard.activeLobbyId==pending.lobbyId then guard.activeLobbyId=nil end
		end
		if guards[player]~=guard then return end
		guard.busy=false
		sendError(player,"The voyage transfer did not finish — try again.")
	end)
end

-- ---------------------------------------------------------------------------
-- RequestSoloVoyage
-- ---------------------------------------------------------------------------

local function handleRequestSoloVoyage(player: any): ()
	if isLocalLobbyMember(player) then
		sendError(player, "Leave your crew before setting a new course.")
		return
	end
	local guard = getGuard(player)
	if not consumeGeneralCooldown(guard) then
		sendError(player, "Please wait a moment before setting a new course.")
		return
	end
	if guard.busy then
		sendError(player, "A voyage request is already in progress.")
		return
	end
	guard.busy = true

	local sessionId = VoyageData.generateGuid(HttpService)
	local reservedServerId = VoyageData.generateGuid(HttpService)
	if sessionId == nil or reservedServerId == nil then
		guard.busy = false
		setLastError("GUID generation failed")
		sendError(player, "Could not chart a solo voyage — try again.")
		return
	end

	-- Explicit offline QA uses an isolated in-place handoff and never needs
	-- to read/write a published experience's MemoryStore for a Solo test.
	if Config.IsV12 and RunService:IsStudio() and game.PlaceId==0 and game.GameId==0 and Workspace:GetAttribute("TT_SubmarineQA")==true then
		guard.pendingTeleport=nil
		guard.busy=false
		sendPreparing(player,"Preparing your aquarium…")
		player:SetAttribute("VoyageSessionId",sessionId)
		Workspace:SetAttribute("VoyageRuntimeMode","Game")
		player:SetAttribute("VoyageMode","Game")
		return
	end

	local now = Workspace:GetServerTimeNow()
	local record = VoyageData.newSessionRecord({
		SessionId = sessionId,
		Mode = "Solo",
		LobbyId = nil,
		GameServerId = reservedServerId,
		PlaceId = Config.GamePlaceId,
		ExpectedUserIds = { player.UserId },
		HostUserId = player.UserId,
		State = "Launching",
		CreatedAt = now,
		TTLSeconds = Config.SoloSessionTTLSeconds,
	})
	-- The destination never admits from TeleportData alone.
	local sessions=getSessionsMap()
	local stored=false
	if sessions then
		stored=VoyageData.setAsync(sessions,sessionId,record,Config.SoloSessionTTLSeconds,now,2,.15)
	end
	if player.Parent==nil or guards[player]~=guard then
		if stored then removeSoloRecord(sessionId)end
		return
	end
	if not stored then
		guard.busy=false
		sendError(player,"Could not book your voyage — try again.")
		return
	end
	guard.pendingTeleport = {
		kind = "Solo",
		sessionId = sessionId,
		attemptId = sessionId,
	}
	local pending=guard.pendingTeleport
	sendPreparing(player, "Charting a course for open water…")


	local options = Instance.new("TeleportOptions")
	options.ReservedServerId = reservedServerId
	options:SetTeleportData(VoyageData.soloTeleportData(sessionId,pending.attemptId))

	local ok, err = pcall(function()
		TeleportService:TeleportAsync(Config.GamePlaceId, { player }, options)
	end)
	if not ok then
		if guard.pendingTeleport~=pending then return end
		guard.pendingTeleport = nil
		removeSoloRecord(sessionId)
		if guards[player]~=guard then return end
		guard.busy = false
		warn("[VoyageMenuServer] solo TeleportAsync failed: " .. tostring(err))
		setLastError("Solo teleport failed: " .. tostring(err))
		sendError(player, "The tide would not carry you out — try again.")
	elseif guard.pendingTeleport==pending then watchPending(player,guard,pending)end
	-- On success keep guard.busy / pendingTeleport until PlayerRemoving or TeleportInitFailed.
end

-- ---------------------------------------------------------------------------
-- RequestLobbyList (short server cache; never pretend on MemoryStore failure)
-- ---------------------------------------------------------------------------

type LobbyListCache = {
	valid: boolean,
	timestamp: number,
	summaries: { any },
	ownSeatExpiries: any,
}

local lobbyListCache: LobbyListCache = {
	valid = false,
	timestamp = -math.huge,
	summaries = {},
	ownSeatExpiries={},
}

-- The paired destination validator already requires this exact identity.
-- Do not advertise, reserve or teleport a row that it cannot accept.
-- All supported legacy booking rows use the same original lobby identity.
local function hasExactLobbyDestination(record,lobbyId)
	return type(lobbyId)=="string" and VoyageData.validateLobbyId(lobbyId)==lobbyId
		and type(record)=="table" and record.LobbyId==lobbyId and record.PlaceId==Config.LobbyPlaceId
		and type(record.ReservedLobbyServerId)=="string" and record.ReservedLobbyServerId~=""
end

local function fetchLobbySummaries(): (boolean, { any }, string?, any?)
	local map = getDirectoryMap()
	if map == nil then
		return false, {}, "directory unavailable",nil
	end
	local ok, items, err = VoyageData.getRangeAsync(
		map,
		Enum.SortDirection.Descending,
		Config.LobbyListMaxResults,
		Config.MemoryStoreMaxAttempts,
		Config.MemoryStoreBackoffBaseSeconds
	)
	if not ok or type(items)~="table"then
		return false, {}, err or "GetRangeAsync failed",nil
	end
	local now = Workspace:GetServerTimeNow()
	local ownSeatExpiries={}
	local verified={}
	for _,item in ipairs(items)do
		if type(item)=="table" and hasExactLobbyDestination(item.value,item.key)then verified[#verified+1]=item end
	end
	local summaries = VoyageData.sanitizeLobbyList(verified, now, Config.LobbyDirectoryTTLSeconds,ownSeatExpiries)
	return true, summaries, nil,ownSeatExpiries
end

-- Return the original public allowlist. Only the requesting player's
-- own still-held seat may be offered when a cached public row is full.
local function summariesFor(player,cache)
	local own=cache.ownSeatExpiries[player.UserId]
	if not own then return cache.summaries end
	local now=Workspace:GetServerTimeNow()
	local copy=nil
	for i,row in ipairs(cache.summaries)do
		local expiry=own[row.LobbyId]
		if row.JoinReason=="Full"and VoyageData.isFiniteNumber(expiry)and expiry>now then
			if not copy then copy=table.clone(cache.summaries)end
			local personalized=VoyageData.copyTable(row)
			personalized.Joinable=true;personalized.JoinReason=nil
			copy[i]=personalized
		end
	end
	return copy or cache.summaries
end

local function handleRequestLobbyList(player: any): ()
	local guard = getGuard(player)
	if not consumeGeneralCooldown(guard) then
		sendError(player, "Please wait a moment before refreshing the harbor.")
		return
	end

	local clock = os.clock()
	if lobbyListCache.valid and (clock - lobbyListCache.timestamp) < Config.LobbyBrowserRefreshSeconds then
		VoyageData.safeFire(Remotes.LobbyList, player, summariesFor(player,lobbyListCache))
		return
	end

	local ok, summaries, err,ownSeatExpiries = fetchLobbySummaries()
	if ok then
		lobbyListCache = {
			valid = true,
			timestamp = os.clock(),
			summaries = summaries,
			ownSeatExpiries=ownSeatExpiries or {},
		}
		VoyageData.safeFire(Remotes.LobbyList, player, summariesFor(player,lobbyListCache))
		return
	end

	warn("[VoyageMenuServer] lobby list fetch failed: " .. tostring(err))
	setLastError("Lobby list unavailable: " .. tostring(err))
	local fallback = if lobbyListCache.valid then lobbyListCache.summaries else {}
	VoyageData.safeFire(Remotes.LobbyList, player, fallback)
	if lobbyListCache.valid then
		sendError(player, "The harbor ledger is unavailable — showing the last known crews.")
	else
		sendError(player, "The lobby list is temporarily unavailable. Please try again.")
	end
end

-- ---------------------------------------------------------------------------
-- CreateLobby
-- ---------------------------------------------------------------------------

local function createLobbyWhileChecked(player,guard,capacity,visibility,fence)
	local existing, existingId = findActiveHostedLobby(player, guard)
	if player.Parent~=Players or guards[player]~=guard then return end
	if existing==nil then guard.busy=false;sendError(player,"The harbor ledger is unavailable — try again.");return end
	if existing then
		guard.busy = false
		sendError(player, "You already have an active crew lobby.")
		if existingId ~= nil then
			guard.activeLobbyId = existingId
		end
		return
	end

	-- Invite-only crews stay in this Menu server: no directory entry, no
	-- reserved server, no teleport. Reply immediately with LobbyState.
	-- Multiple crews may coexist; a player can only be in one at a time.
	if visibility == "InviteOnly" then
		local lobby = createLocalLobby(player, capacity)
		if lobby == nil then
			guard.busy = false
			setLastError("GUID generation failed during CreateLobby")
			sendError(player, "Could not open your crew lobby — try again.")
			return
		end
		guard.busy = false
		guard.pendingTeleport = nil
		publishLocalLobbyState(lobby)
		return
	end

	local map = getDirectoryMap()
	if map == nil then
		guard.busy = false
		setLastError("Directory unavailable during CreateLobby")
		sendError(player, "The harbor ledger is unavailable — try again.")
		return
	end

	local lobbyId = VoyageData.generateGuid(HttpService)
	local lobbyServerId = VoyageData.generateGuid(HttpService)
	local bookingId=VoyageData.generateGuid(HttpService)
	if lobbyId == nil or lobbyServerId == nil or bookingId==nil then
		guard.busy = false
		setLastError("GUID generation failed during CreateLobby")
		sendError(player, "Could not open your crew lobby — try again.")
		return
	end

	local now = Workspace:GetServerTimeNow()
	if not fence or now+Config.LobbyDirectoryTTLSeconds>=fence.ExpiresAt or player.Parent~=Players or guards[player]~=guard then
		guard.busy=false
		sendError(player,"Crew booking check expired — try again.")
		return
	end
	local record = VoyageData.newLobbyRecord({
		LobbyId = lobbyId,
		HostUserId = player.UserId,
		HostDisplayName = player.DisplayName,
		ReservedLobbyServerId = lobbyServerId,
		PlaceId = Config.LobbyPlaceId,
		Capacity = capacity,
		Visibility = visibility,
		CreatedAt = now,
		HostBookingId=bookingId,
	})

	fence.UnknownWrite=true
	local stored, storeErr = VoyageData.setAsync(
		map,
		lobbyId,
		record,
		Config.LobbyDirectoryTTLSeconds,
		now,
		Config.MemoryStoreMaxAttempts,
		Config.MemoryStoreBackoffBaseSeconds
	)
	if not stored then
		guard.busy = false
		warn("[VoyageMenuServer] directory write failed: " .. tostring(storeErr))
		setLastError("Directory write failed: " .. tostring(storeErr))
		sendError(player, "The harbor ledger is unavailable — try again.")
		return
	end

	fence.ConfirmedLobbyId=lobbyId
	if player.Parent==nil or guards[player]~=guard then rollbackJoinPending(lobbyId,player.UserId,bookingId,true);return end
	if Workspace:GetServerTimeNow()>=record.Expiry then
		rollbackJoinPending(lobbyId,player.UserId,bookingId,true);guard.busy=false
		sendError(player,"Crew booking expired while connecting — try again.");return
	end
	guard.activeLobbyId = lobbyId
	guard.pendingTeleport = {
		kind = "CreateLobby",
		lobbyId = lobbyId,
		hostUserId = player.UserId,
		bookingId=bookingId,
		attemptId=bookingId,
	}
	local pending=guard.pendingTeleport
	sendPreparing(player, "Opening your crew lobby…")

	local options = Instance.new("TeleportOptions")
	options.ReservedServerId = lobbyServerId
	options:SetTeleportData(VoyageData.lobbyTeleportData(lobbyId,bookingId,bookingId))

	local ok, err = pcall(function()
		TeleportService:TeleportAsync(Config.LobbyPlaceId, { player }, options)
	end)
	if not ok then
		if guard.pendingTeleport~=pending then return end
		guard.pendingTeleport=nil
		rollbackJoinPending(lobbyId,player.UserId,bookingId,true)
		if guards[player]~=guard then return end
		if guard.activeLobbyId == lobbyId then
			guard.activeLobbyId = nil
		end
		guard.pendingTeleport = nil
		guard.busy = false
		warn("[VoyageMenuServer] lobby TeleportAsync failed: " .. tostring(err))
		setLastError("Lobby teleport failed: " .. tostring(err))
		sendError(player, "Could not open your crew lobby — try again.")
	elseif guard.pendingTeleport==pending then watchPending(player,guard,pending)end
end

local function handleCreateLobby(player: any, rawCapacity: any, rawVisibility: any): ()
	if isLocalLobbyMember(player) then
		sendError(player, "You already have an active crew lobby.")
		return
	end
	local guard = getGuard(player)
	if not consumeGeneralCooldown(guard) then
		sendError(player, "Please wait a moment before opening another crew lobby.")
		return
	end
	if guard.busy then
		sendError(player, "A voyage request is already in progress.")
		return
	end

	local capacity = VoyageData.normalizeCapacity(rawCapacity)
	if capacity == nil then
		sendError(player, "Choose a crew size of 1 to " .. tostring(Config.MaxCrew) .. ".")
		return
	end
	local visibility = VoyageData.validateVisibility(rawVisibility)
	if visibility == nil then
		sendError(player, "Choose a valid crew visibility.")
		return
	end

	if not consumeCreateQuota(guard) then
		sendError(player, "You're opening crews too quickly — wait a moment and try again.")
		return
	end

	guard.busy = true
	local oldRollback=guard.pendingRollback
	if oldRollback then
		if os.clock()-oldRollback.At>=Config.LobbyReservationTTLSeconds then guard.pendingRollback=nil
		elseif not rollbackJoinPending(oldRollback.LobbyId,player.UserId,oldRollback.BookingId,oldRollback.Created)then
			guard.busy=false;sendError(player,"Previous crew booking still retiring — try again.");return
		end
		if player.Parent==nil or guards[player]~=guard then return end
	end
	local fence=nil
	if visibility==Config.Visibilities.Public then
		fence=acquireCreateFence(player)
		if not fence then guard.busy=false;sendError(player,"A crew creation is already being checked — try again.");return end
	end
	local ok,err=pcall(createLobbyWhileChecked,player,guard,capacity,visibility,fence)
	if fence then settleCreateFence(fence)end
	if not ok then
		warn("[VoyageMenuServer] crew creation failed: "..tostring(err))
		if player.Parent==Players and guards[player]==guard and not guard.pendingTeleport then guard.busy=false;sendError(player,"Could not open your crew lobby — try again.")end
	end
end

-- ---------------------------------------------------------------------------
-- JoinLobby (atomic UpdateAsync reservation; final capacity is enforced in lobby)
-- ---------------------------------------------------------------------------

local function handleJoinLobby(player: any, rawLobbyId: any): ()
	if isLocalLobbyMember(player) then
		sendError(player, "Leave your crew before joining another crew.")
		return
	end
	local guard = getGuard(player)
	if not consumeGeneralCooldown(guard) then
		sendError(player, "Please wait a moment before joining a crew.")
		return
	end
	local lobbyId = VoyageData.validateLobbyId(rawLobbyId)
	if lobbyId == nil then
		sendError(player, "That crew is no longer available.")
		return
	end
	if guard.busy then
		sendError(player, "A voyage request is already in progress.")
		return
	end
	if not consumeJoinQuota(guard) then
		sendError(player, "You're joining too quickly — wait a moment and try again.")
		return
	end

	guard.busy = true
	local oldRollback=guard.pendingRollback
	if oldRollback then
		if os.clock()-oldRollback.At>=Config.LobbyReservationTTLSeconds then guard.pendingRollback=nil
		elseif not rollbackJoinPending(oldRollback.LobbyId,player.UserId,oldRollback.BookingId,oldRollback.Created)then
			guard.busy=false;sendError(player,"Previous crew booking still retiring — try again.");return
		end
		if player.Parent==nil or guards[player]~=guard then return end
	end
	local map = getDirectoryMap()
	if map == nil then
		guard.busy = false
		setLastError("Directory unavailable during JoinLobby")
		sendError(player, "The harbor ledger is unavailable — try again.")
		return
	end

	local userId = player.UserId
	local now = Workspace:GetServerTimeNow()
	local bookingId=VoyageData.generateGuid(HttpService)
	if not bookingId then guard.busy=false;sendError(player,"Could not reserve a seat — try again.");return end
	local bookingExpiry=now+Config.LobbyReservationTTLSeconds
	local rejectionReason: string? = nil

	local transform = function(oldValue: any, oldSortKey: any): (any, any?)
        local now=Workspace:GetServerTimeNow()
		rejectionReason = nil
		if player.Parent~=Players or guards[player]~=guard then return nil end
		if type(oldValue) ~= "table" then
			rejectionReason = "That crew is no longer available."
			return nil
		end
		if not hasExactLobbyDestination(oldValue,lobbyId)then
			rejectionReason = "That crew is no longer available."
			return nil
		end
		if oldValue.State ~= States.Open then
			if oldValue.State == States.Countdown then
				rejectionReason = "That crew has already begun its countdown."
			elseif oldValue.State == States.Launching then
				rejectionReason = "That crew has already set sail."
			else
				rejectionReason = "That crew is no longer available."
			end
			return nil
		end
		if not VoyageData.isFresh(oldValue, now, Config.LobbyDirectoryTTLSeconds) then
			rejectionReason = "That crew is no longer available."
			return nil
		end

		local at=Workspace:GetServerTimeNow()
		local updated=VoyageData.pruneReservations(oldValue,at)
		local memberIds=updated.MemberUserIds
		local existing=VoyageData.findReservation(updated,userId,at)
		if existing and existing.BookingId==bookingId then return updated,oldSortKey or updated.CreatedAt or now end
		if table.find(memberIds, userId) ~= nil then
			rejectionReason = "You are already aboard that crew."
			return nil
		end
		-- A previous source connection may have disappeared before its
		-- failed teleport rollback returned. Atomically replace only this
		-- authenticated user's own unconsumed row, with a new exact token
		-- but no extra time or seat. Old arrivals/rollbacks then fail the
		-- exact booking match; a committed member is never displaced.
		local expiry=bookingExpiry
		if existing then
			expiry=math.min(expiry,existing.ExpiresAt)
			if not VoyageData.removeReservation(updated,userId,existing.BookingId)then return nil end
		end
		local joinable,reason=VoyageData.joinAvailability(updated,at)
		if not joinable or at>=expiry then
			rejectionReason = if reason=="Full"then "That crew is already full."elseif reason=="HostPending"then "The captain has not reached the crew yet."else "That crew is no longer available."
			return nil
		end
		table.insert(updated.PendingReservations,{UserId=userId,BookingId=bookingId,ExpiresAt=expiry})
		VoyageData.setReservations(updated,updated.PendingReservations)
		updated.LastHeartbeat = oldValue.LastHeartbeat
		updated.Expiry = oldValue.Expiry
		return updated, oldSortKey or oldValue.CreatedAt or now
	end

	local ok, updated, _, err = VoyageData.updateAsync(
		map,
		lobbyId,
		transform,
		Config.LobbyDirectoryTTLSeconds,
		Config.MemoryStoreMaxAttempts,
		Config.MemoryStoreBackoffBaseSeconds
	)
	if not ok then
		guard.busy = false
		warn("[VoyageMenuServer] join UpdateAsync failed: " .. tostring(err))
		setLastError("JoinLobby update failed: " .. tostring(err))
		sendError(player, "Could not join that crew — try again.")
		return
	end
	if updated == nil then
		guard.busy = false
		sendError(player, rejectionReason or "That crew is no longer available.")
		return
	end

	local booked=VoyageData.findReservation(updated,userId,Workspace:GetServerTimeNow())
	if not booked or booked.BookingId~=bookingId then
		guard.busy = false
		sendError(player, "Could not join that crew — try again.")
		return
	end

	local reservedLobbyServerId = updated.ReservedLobbyServerId
	if not hasExactLobbyDestination(updated,lobbyId)then
		rollbackJoinPending(lobbyId, userId,bookingId)
		guard.busy = false
		setLastError("Lobby record destination identity invalid")
		sendError(player, "That crew is no longer available.")
		return
	end

	if player.Parent==nil or guards[player]~=guard then rollbackJoinPending(lobbyId,userId,bookingId);return end
	guard.pendingTeleport = {
		kind = "JoinLobby",
		lobbyId = lobbyId,
		userId = userId,
		bookingId=bookingId,
		attemptId=bookingId,
	}
	local pending=guard.pendingTeleport
	sendPreparing(player, "Joining the crew…")

	local options = Instance.new("TeleportOptions")
	options.ReservedServerId = reservedLobbyServerId
	options:SetTeleportData(VoyageData.lobbyTeleportData(lobbyId,bookingId,bookingId))

	local teleOk, teleErr = pcall(function()
		TeleportService:TeleportAsync(Config.LobbyPlaceId, { player }, options)
	end)
	if not teleOk then
		if guard.pendingTeleport~=pending then return end
		guard.pendingTeleport=nil
		rollbackJoinPending(lobbyId, userId,bookingId)
		if guards[player]~=guard then return end
		guard.pendingTeleport = nil
		guard.busy = false
		warn("[VoyageMenuServer] join TeleportAsync failed: " .. tostring(teleErr))
		setLastError("Join teleport failed: " .. tostring(teleErr))
		sendError(player, "Could not join that crew — try again.")
	elseif guard.pendingTeleport==pending then watchPending(player,guard,pending)end
end

-- ---------------------------------------------------------------------------
-- Player lifecycle & menu arrival error surfacing
-- ---------------------------------------------------------------------------

local function onPlayerAdded(player: any): ()
	local joinData=VoyageData.getJoinData(player)
	local teleportData=if joinData then joinData.TeleportData else nil
	if runtimeMode ~= "Menu" then
		-- Reserved server (lobby/game): menu broker stays idle.
		return
	end

	if Workspace:GetAttribute("VoyageRuntimeMode") ~= "Menu" then
		Workspace:SetAttribute("VoyageRuntimeMode", "Menu")
	end

	-- Surface errors carried by a rejected player returning from Lobby/Game.
	if type(teleportData) == "table" and type(teleportData.error) == "string" then
		local message = VoyageData.truncateMessage(teleportData.error, Config.MaxMessageLength)
		if message ~= "" then
			player:SetAttribute("VoyageError", message)
			task.delay(0.75, function()
				if player.Parent == Players then
					sendError(player, message)
				end
			end)
		end
	end
end

local function onPlayerRemoving(player: any): ()
	guards[player] = nil
	handleLocalPlayerRemoving(player)
end

-- ---------------------------------------------------------------------------
-- Menu-side graceful errors for lobby-only actions
-- ---------------------------------------------------------------------------

Remotes.RequestSoloVoyage.OnServerEvent:Connect(function(player: any)
	if runtimeMode ~= "Menu" then
		return
	end
	handleRequestSoloVoyage(player)
end)

Remotes.RequestLobbyList.OnServerEvent:Connect(function(player: any)
	if runtimeMode ~= "Menu" then
		return
	end
	handleRequestLobbyList(player)
end)

Remotes.CreateLobby.OnServerEvent:Connect(function(player: any, capacity: any, visibility: any)
	if runtimeMode ~= "Menu" then
		return
	end
	handleCreateLobby(player, capacity, visibility)
end)

Remotes.JoinLobby.OnServerEvent:Connect(function(player: any, lobbyId: any)
	if runtimeMode ~= "Menu" then
		return
	end
	handleJoinLobby(player, lobbyId)
end)

Remotes.LeaveLobby.OnServerEvent:Connect(function(player: any)
	if runtimeMode ~= "Menu" or player.Parent~=Players or not consumeGeneralCooldown(getGuard(player)) then return end
	if isLocalLobbyMember(player) then
		handleLeaveLocalLobby(player)
		return
	end
	sendError(player, "You are not aboard a crew lobby.")
end)

Remotes.StartCountdown.OnServerEvent:Connect(function(player: any)
	if runtimeMode ~= "Menu" or player.Parent~=Players or not consumeGeneralCooldown(getGuard(player)) then return end
	if isLocalLobbyMember(player) then
		handleStartLocalCountdown(getPlayerLocalLobby(player), player)
		return
	end
	sendError(player, "Join a crew lobby to begin the voyage.")
end)

Remotes.CancelCountdown.OnServerEvent:Connect(function(player: any)
	if runtimeMode ~= "Menu" or player.Parent~=Players or not consumeGeneralCooldown(getGuard(player)) then return end
	if isLocalLobbyMember(player) then
		handleCancelLocalCountdown(getPlayerLocalLobby(player), player)
		return
	end
	sendError(player, "There is no countdown to cancel here.")
end)

Remotes.SetLobbyVisibility.OnServerEvent:Connect(function(player: any, _visibility: any)
	if runtimeMode ~= "Menu" or player.Parent~=Players or not consumeGeneralCooldown(getGuard(player)) then return end
	if isLocalLobbyMember(player) then
		sendError(player, "Invite-only crews cannot be listed publicly.")
		return
	end
	sendError(player, "You are not aboard a crew lobby.")
end)

Remotes.RequestInviteList.OnServerEvent:Connect(function(player: any)
	if runtimeMode ~= "Menu" or player.Parent~=Players or not consumeGeneralCooldown(getGuard(player)) then return end
	handleRequestInviteList(player)
end)

Remotes.InvitePlayer.OnServerEvent:Connect(function(player: any, targetUserId: any)
	if runtimeMode ~= "Menu" or player.Parent~=Players or not consumeGeneralCooldown(getGuard(player)) then return end
	handleInvitePlayer(player, targetUserId)
end)

Remotes.RespondInvite.OnServerEvent:Connect(function(player: any, inviteId: any, accept: any)
	if runtimeMode ~= "Menu" or player.Parent~=Players or not consumeGeneralCooldown(getGuard(player)) then return end
	handleRespondInvite(player, inviteId, accept)
end)

Remotes.KickPlayer.OnServerEvent:Connect(function(player: any, targetUserId: any)
	if runtimeMode ~= "Menu" or player.Parent~=Players or not consumeGeneralCooldown(getGuard(player)) then return end
	handleKickLocalPlayer(player, targetUserId)
end)

-- ---------------------------------------------------------------------------
-- Wire player lifecycle (include players who joined before this script ran)
-- ---------------------------------------------------------------------------

Players.PlayerAdded:Connect(onPlayerAdded)
Players.PlayerRemoving:Connect(onPlayerRemoving)
for _, existingPlayer in ipairs(Players:GetPlayers()) do
	task.spawn(onPlayerAdded, existingPlayer)
end

print(string.format(
	"[VoyageMenuServer] ready (placeId=%d mode=%s lobbyPlace=%d gamePlace=%d)",
	game.PlaceId,
	tostring(VoyageData.defaultModeForPlace(game.PlaceId) or "fallback"),
	Config.LobbyPlaceId,
	Config.GamePlaceId
))
