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
	  * CreateLobby        -> directory record then reserved lobby server (mode="MultiplayerLobby")
	  * JoinLobby          -> atomic UpdateAsync reservation then teleport to lobby server
	  * Menu-side graceful errors for LeaveLobby / StartCountdown / CancelCountdown /
	    SetLobbyVisibility (authoritative handling happens in VoyageLobbyServer)

	No client ever supplies or receives a ReservedServerId / ReservedLobbyServerId.
	All MemoryStore and TeleportService calls are pcall-wrapped with bounded retries.
]]

local HttpService = game:GetService("HttpService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TeleportService = game:GetService("TeleportService")
local Workspace = game:GetService("Workspace")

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
local VoyageData = loadModule("VoyageData")
VoyageData.configure(VoyageConfig)

local Config = VoyageConfig
local States = Config.States
local Remotes = VoyageData.ensureRemotes()

-- ---------------------------------------------------------------------------
-- Runtime mode detection (never run menu lobby logic on reserved servers)
-- ---------------------------------------------------------------------------

local runtimeMode: string? = VoyageData.defaultModeForPlace(game.PlaceId)
local modeLocked = runtimeMode ~= nil
if runtimeMode == "Menu" then
	Workspace:SetAttribute("VoyageRuntimeMode", "Menu")
end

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
	local ok, err = VoyageData.removeAsync(map, sessionId, 2, 0.15)
	if not ok then
		warn("[VoyageMenuServer] solo session rollback failed: " .. tostring(err))
	end
end

local function rollbackLobbyCreation(lobbyId: string): ()
	local map = getDirectoryMap()
	if map == nil then
		return
	end
	local ok, err = VoyageData.removeAsync(map, lobbyId, Config.MemoryStoreMaxAttempts, Config.MemoryStoreBackoffBaseSeconds)
	if not ok then
		warn("[VoyageMenuServer] lobby creation rollback failed: " .. tostring(err))
		setLastError("Lobby rollback failed")
	end
end

local function rollbackJoinPending(lobbyId: string, userId: number): ()
	local map = getDirectoryMap()
	if map == nil then
		return
	end
	local changed = false
	local now = Workspace:GetServerTimeNow()
	local transform = function(oldValue: any, oldSortKey: any): (any, any?)
		changed = false
		if type(oldValue) ~= "table" then
			return nil
		end
		local pending = VoyageData.copyNumberList(oldValue.PendingUserIds)
		local index = table.find(pending, userId)
		if index == nil then
			return nil
		end
		table.remove(pending, index)
		changed = true
		local updated = VoyageData.copyTable(oldValue)
		updated.PendingUserIds = pending
		updated.MemberUserIds = VoyageData.copyNumberList(oldValue.MemberUserIds)
		updated.MemberCount = #updated.MemberUserIds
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
	elseif value == nil and not changed then
		-- Record already gone or the user was already removed; nothing else to do.
	end
end

local function findActiveHostedLobby(player: any, guard: PlayerGuard): (boolean, string?)
	local map = getDirectoryMap()
	if map == nil then
		return false, nil
	end
	local now = Workspace:GetServerTimeNow()

	if guard.activeLobbyId ~= nil then
		local ok, record = VoyageData.getAsync(map, guard.activeLobbyId, 1, 0)
		if ok and type(record) == "table" then
			if record.State ~= States.Closed and VoyageData.isFresh(record, now, Config.LobbyDirectoryTTLSeconds) then
				return true, guard.activeLobbyId
			end
		end
		guard.activeLobbyId = nil
	end

	local ok, items = VoyageData.getRangeAsync(map, Enum.SortDirection.Descending, Config.LobbyListMaxResults, 1, 0)
	if not ok or type(items) ~= "table" then
		return false, nil
	end
	for _, item in ipairs(items) do
		local record = if type(item) == "table" then item.value else nil
		if type(record) == "table" and record.HostUserId == player.UserId and record.LobbyId ~= nil then
			if record.State ~= States.Closed and VoyageData.isFresh(record, now, Config.LobbyDirectoryTTLSeconds) then
				guard.activeLobbyId = record.LobbyId
				return true, record.LobbyId
			end
		end
	end
	return false, nil
end

-- ---------------------------------------------------------------------------
-- TeleportInitFailed: clear guards, roll back pending records, notify player
-- ---------------------------------------------------------------------------

TeleportService.TeleportInitFailed:Connect(function(player: any, teleportResult: any, errorMessage: any, placeId: any, teleportOptions: any)
	local guard = guards[player]
	if guard == nil then
		return
	end
	local pending = guard.pendingTeleport
	if pending == nil then
		return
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

	if pending.kind == "Solo" then
		removeSoloRecord(pending.sessionId)
		guard.pendingTeleport = nil
		guard.busy = false
		sendError(player, "The tide would not carry you out — try again.")
	elseif pending.kind == "CreateLobby" then
		rollbackLobbyCreation(pending.lobbyId)
		if guard.activeLobbyId == pending.lobbyId then
			guard.activeLobbyId = nil
		end
		guard.pendingTeleport = nil
		guard.busy = false
		sendError(player, "Could not open your crew lobby — try again.")
	elseif pending.kind == "JoinLobby" then
		rollbackJoinPending(pending.lobbyId, pending.userId)
		guard.pendingTeleport = nil
		guard.busy = false
		sendError(player, "Could not join that crew — try again.")
	else
		guard.pendingTeleport = nil
		guard.busy = false
	end
end)

-- ---------------------------------------------------------------------------
-- RequestSoloVoyage
-- ---------------------------------------------------------------------------

local function handleRequestSoloVoyage(player: any): ()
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
	-- Pending-solo record is optional validation for VoyageGameValidator (TTL-bounded).
	local sessions = getSessionsMap()
	if sessions ~= nil then
		local stored, storeErr = VoyageData.setAsync(
			sessions,
			sessionId,
			record,
			Config.SoloSessionTTLSeconds,
			now,
			2,
			0.15
		)
		if not stored then
			warn("[VoyageMenuServer] solo session record write failed: " .. tostring(storeErr))
		end
	end

	guard.pendingTeleport = {
		kind = "Solo",
		sessionId = sessionId,
	}
	sendPreparing(player, "Charting a course for open water…")

	local options = Instance.new("TeleportOptions")
	options.ReservedServerId = reservedServerId
	options:SetTeleportData(VoyageData.soloTeleportData(sessionId))

	local ok, err = pcall(function()
		TeleportService:TeleportAsync(Config.GamePlaceId, { player }, options)
	end)
	if not ok then
		guard.pendingTeleport = nil
		guard.busy = false
		removeSoloRecord(sessionId)
		warn("[VoyageMenuServer] solo TeleportAsync failed: " .. tostring(err))
		setLastError("Solo teleport failed: " .. tostring(err))
		sendError(player, "The tide would not carry you out — try again.")
	end
	-- On success keep guard.busy / pendingTeleport until PlayerRemoving or TeleportInitFailed.
end

-- ---------------------------------------------------------------------------
-- RequestLobbyList (short server cache; never pretend on MemoryStore failure)
-- ---------------------------------------------------------------------------

type LobbyListCache = {
	valid: boolean,
	timestamp: number,
	summaries: { any },
}

local lobbyListCache: LobbyListCache = {
	valid = false,
	timestamp = -math.huge,
	summaries = {},
}

local function fetchLobbySummaries(): (boolean, { any }, string?)
	local map = getDirectoryMap()
	if map == nil then
		return false, {}, "directory unavailable"
	end
	local ok, items, err = VoyageData.getRangeAsync(
		map,
		Enum.SortDirection.Descending,
		Config.LobbyListMaxResults,
		Config.MemoryStoreMaxAttempts,
		Config.MemoryStoreBackoffBaseSeconds
	)
	if not ok then
		return false, {}, err or "GetRangeAsync failed"
	end
	local now = Workspace:GetServerTimeNow()
	local summaries = VoyageData.sanitizeLobbyList(items, now, Config.LobbyDirectoryTTLSeconds)
	return true, summaries, nil
end

local function handleRequestLobbyList(player: any): ()
	local guard = getGuard(player)
	if not consumeGeneralCooldown(guard) then
		sendError(player, "Please wait a moment before refreshing the harbor.")
		return
	end

	local clock = os.clock()
	if lobbyListCache.valid and (clock - lobbyListCache.timestamp) < Config.LobbyBrowserRefreshSeconds then
		VoyageData.safeFire(Remotes.LobbyList, player, lobbyListCache.summaries)
		return
	end

	local ok, summaries, err = fetchLobbySummaries()
	if ok then
		lobbyListCache = {
			valid = true,
			timestamp = os.clock(),
			summaries = summaries,
		}
		VoyageData.safeFire(Remotes.LobbyList, player, summaries)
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

local function handleCreateLobby(player: any, rawCapacity: any, rawVisibility: any): ()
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
		sendError(player, "Choose a crew size of 1 to 4.")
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
	local existing, existingId = findActiveHostedLobby(player, guard)
	if existing then
		guard.busy = false
		sendError(player, "You already have an active crew lobby.")
		if existingId ~= nil then
			guard.activeLobbyId = existingId
		end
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
	if lobbyId == nil or lobbyServerId == nil then
		guard.busy = false
		setLastError("GUID generation failed during CreateLobby")
		sendError(player, "Could not open your crew lobby — try again.")
		return
	end

	local now = Workspace:GetServerTimeNow()
	local record = VoyageData.newLobbyRecord({
		LobbyId = lobbyId,
		HostUserId = player.UserId,
		HostDisplayName = player.DisplayName,
		ReservedLobbyServerId = lobbyServerId,
		PlaceId = Config.LobbyPlaceId,
		Capacity = capacity,
		Visibility = visibility,
		CreatedAt = now,
	})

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

	guard.activeLobbyId = lobbyId
	guard.pendingTeleport = {
		kind = "CreateLobby",
		lobbyId = lobbyId,
		hostUserId = player.UserId,
	}
	sendPreparing(player, "Opening your crew lobby…")

	local options = Instance.new("TeleportOptions")
	options.ReservedServerId = lobbyServerId
	options:SetTeleportData(VoyageData.lobbyTeleportData(lobbyId))

	local ok, err = pcall(function()
		TeleportService:TeleportAsync(Config.LobbyPlaceId, { player }, options)
	end)
	if not ok then
		rollbackLobbyCreation(lobbyId)
		if guard.activeLobbyId == lobbyId then
			guard.activeLobbyId = nil
		end
		guard.pendingTeleport = nil
		guard.busy = false
		warn("[VoyageMenuServer] lobby TeleportAsync failed: " .. tostring(err))
		setLastError("Lobby teleport failed: " .. tostring(err))
		sendError(player, "Could not open your crew lobby — try again.")
	end
end

-- ---------------------------------------------------------------------------
-- JoinLobby (atomic UpdateAsync reservation; final capacity is enforced in lobby)
-- ---------------------------------------------------------------------------

local function handleJoinLobby(player: any, rawLobbyId: any): ()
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
	local map = getDirectoryMap()
	if map == nil then
		guard.busy = false
		setLastError("Directory unavailable during JoinLobby")
		sendError(player, "The harbor ledger is unavailable — try again.")
		return
	end

	local userId = player.UserId
	local now = Workspace:GetServerTimeNow()
	local rejectionReason: string? = nil

	local transform = function(oldValue: any, oldSortKey: any): (any, any?)
		rejectionReason = nil
		if type(oldValue) ~= "table" then
			rejectionReason = "That crew is no longer available."
			return nil
		end
		if oldValue.LobbyId ~= nil and oldValue.LobbyId ~= lobbyId then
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

		local memberIds = VoyageData.copyNumberList(oldValue.MemberUserIds)
		local pendingIds = VoyageData.copyNumberList(oldValue.PendingUserIds)
		if table.find(memberIds, userId) ~= nil or table.find(pendingIds, userId) ~= nil then
			rejectionReason = "You are already booked on that crew."
			return nil
		end
		local capacity = VoyageData.normalizeCapacity(oldValue.Capacity) or Config.DefaultCapacity
		if #memberIds + #pendingIds >= capacity then
			rejectionReason = "That crew is already full."
			return nil
		end
		table.insert(pendingIds, userId)

		local updated = VoyageData.copyTable(oldValue)
		updated.MemberUserIds = memberIds
		updated.PendingUserIds = pendingIds
		updated.MemberCount = #memberIds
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

	if not VoyageData.listContains(updated.PendingUserIds, userId) then
		guard.busy = false
		sendError(player, "Could not join that crew — try again.")
		return
	end

	local reservedLobbyServerId = updated.ReservedLobbyServerId
	if type(reservedLobbyServerId) ~= "string" or reservedLobbyServerId == "" then
		rollbackJoinPending(lobbyId, userId)
		guard.busy = false
		setLastError("Lobby record missing ReservedLobbyServerId")
		sendError(player, "That crew is no longer available.")
		return
	end

	guard.pendingTeleport = {
		kind = "JoinLobby",
		lobbyId = lobbyId,
		userId = userId,
	}
	sendPreparing(player, "Joining the crew…")

	local options = Instance.new("TeleportOptions")
	options.ReservedServerId = reservedLobbyServerId
	options:SetTeleportData(VoyageData.lobbyTeleportData(lobbyId))

	local teleOk, teleErr = pcall(function()
		TeleportService:TeleportAsync(Config.LobbyPlaceId, { player }, options)
	end)
	if not teleOk then
		rollbackJoinPending(lobbyId, userId)
		guard.pendingTeleport = nil
		guard.busy = false
		warn("[VoyageMenuServer] join TeleportAsync failed: " .. tostring(teleErr))
		setLastError("Join teleport failed: " .. tostring(teleErr))
		sendError(player, "Could not join that crew — try again.")
	end
end

-- ---------------------------------------------------------------------------
-- Player lifecycle & menu arrival error surfacing
-- ---------------------------------------------------------------------------

local function onPlayerAdded(player: any): ()
	local joinData = VoyageData.getJoinData(player)
	local teleportData = if joinData ~= nil then joinData.TeleportData else nil
	local parsed = VoyageData.parseTeleportData(teleportData)
	local arrivalMode: string? = nil
	if parsed ~= nil then
		if parsed.mode == "MultiplayerLobby" then
			arrivalMode = "Lobby"
		elseif parsed.mode == "Solo" or parsed.mode == "Multiplayer" then
			arrivalMode = "Game"
		end
	else
		arrivalMode = "Menu"
	end

	if not modeLocked then
		modeLocked = true
		runtimeMode = arrivalMode
	end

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
end

-- ---------------------------------------------------------------------------
-- Menu-side graceful errors for lobby-only actions
-- ---------------------------------------------------------------------------

local function guardMenuOnly(player: any): boolean
	if runtimeMode ~= "Menu" then
		return false
	end
	local guard = getGuard(player)
	if not consumeGeneralCooldown(guard) then
		sendError(player, "Please wait a moment before trying again.")
		return false
	end
	return true
end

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

-- The menu place is not a lobby; authoritative handling lives in VoyageLobbyServer.
Remotes.LeaveLobby.OnServerEvent:Connect(function(player: any)
	if not guardMenuOnly(player) then
		return
	end
	sendError(player, "You are not aboard a crew lobby.")
end)

Remotes.StartCountdown.OnServerEvent:Connect(function(player: any)
	if not guardMenuOnly(player) then
		return
	end
	sendError(player, "Join a crew lobby to begin the voyage.")
end)

Remotes.CancelCountdown.OnServerEvent:Connect(function(player: any)
	if not guardMenuOnly(player) then
		return
	end
	sendError(player, "There is no countdown to cancel here.")
end)

Remotes.SetLobbyVisibility.OnServerEvent:Connect(function(player: any, _visibility: any)
	if not guardMenuOnly(player) then
		return
	end
	sendError(player, "You are not aboard a crew lobby.")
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
