--!nonstrict
--[[
	VoyageLobbyServer - authoritative reserved-server crew lobby (TEMPEST TIDE).

	Active only when this server is a reserved MultiplayerLobby server (TeleportData
	mode == "MultiplayerLobby"), or in a dedicated Lobby place. In the single-place
	fallback the same script idles in Menu/Game reserved servers after inspecting
	each arriving player's GetJoinData().TeleportData.

	Authoritative state:
	  * Arrival validation (SourcePlaceId, TeleportData, MemoryStore directory record,
	    PendingUserIds/MemberUserIds membership, atomic pending -> active conversion)
	  * Local roster from Players actually present, host + oldest-join ordering, host
	    transfer on leave, capacity <= 4
	  * Heartbeat of the directory record every 12 s (TTL 75 s), state/member updates
	  * StartCountdown (host only, 1..4 crew, locks joins in MemoryStore, one
	    CountdownStarted per member, no per-second remote events)
	  * CancelCountdown / SetLobbyVisibility (host only, Open/Countdown rules)
	  * Launch: fresh sessionId + reserved gameServerId, session record with 180 s TTL,
	    one TeleportAsync(crew) to GamePlaceId, TeleportInitFailed handling, retry state
	    reusing the same sessionId/gameServerId (no duplicate sessions).
]]

-- Clean V1.2 branch: check the authored private target before obtaining
-- network/store/services or creating remotes; no legacy teleport fallback.
local Workspace = game:GetService("Workspace")
if Workspace:GetAttribute("TT_GameplayExperience")~="SubmarineV12"
    or game.PlaceId==98704929584390 or game.GameId==10791409101 then return end
local HttpService = game:GetService("HttpService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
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
	error("[VoyageLobbyServer] Missing ModuleScript " .. tostring(name))
end

local VoyageConfig = loadModule("VoyageConfig")
if VoyageConfig.RoutingAllowed~=true then return end
local VoyageData = loadModule("VoyageData")
VoyageData.configure(VoyageConfig)

local Config = VoyageConfig
local States = Config.States
local Remotes = VoyageData.ensureRemotes()

-- ---------------------------------------------------------------------------
-- Runtime mode detection
-- ---------------------------------------------------------------------------

local runtimeMode: string? = nil
local function setLastError(message: any): ()
	Workspace:SetAttribute("VoyageLastError", VoyageData.truncateMessage(message, Config.MaxMessageLength))
end

local function sendError(player: any, message: any): ()
	local text = VoyageData.truncateMessage(message, Config.MaxMessageLength)
	if text == "" then
		text = "Something went wrong on the voyage — try again."
	end
	VoyageData.safeFire(Remotes.VoyageError, player, text)
end

-- ---------------------------------------------------------------------------
-- Lobby state
-- ---------------------------------------------------------------------------

local accepted: { [any]: { userId: number, joinOrder: number } } = {}
local joinOrderCounter = 0
local departing: { [any]: boolean } = {}
local arriving: { [number]: any } = {}
local returner=VoyageData.newReturnController({Scope="lobby",Now=function()return Workspace:GetServerTimeNow()end,Delay=task.delay,
 NewOptions=function()return Instance.new("TeleportOptions")end,Teleport=TeleportService,Remote=Remotes.ReturnState,OnError=setLastError})

local ingress={}
local function allowLobbyRequest(player)
	if player.Parent~=Players then return false end
	local now=os.clock();local row=ingress[player]
	if not row then row={Tokens=8,At=now};ingress[player]=row end
	row.Tokens=math.min(8,row.Tokens+math.max(0,now-row.At)*4);row.At=now
	if row.Tokens<1 then return false end
	row.Tokens-=1;return true
end

local lobby = {
	active = false,
	closing = false,
	lobbyId = nil :: string?,
	reservedLobbyServerId = nil :: string?,
	hostUserId = nil :: number?,
	hostEpoch = 0,
	hostDisplayName = "",
	capacity = Config.DefaultCapacity,
	visibility = "Public",
	inviteCode = "",
	state = States.Closed :: string,
	launchAt = nil :: number?,
	sessionId = nil :: string?,
	gameServerId = nil :: string?,
	sessionExpectedUserIds = nil :: { number }?,
	sessionCreatedAt = nil :: number?,
	sessionHostUserId = nil :: number?,
	transferStarted = false,
	launchAttemptId = nil :: string?,
	retryBlocked = false,
	createdAt = nil :: number?,
	placeId = nil :: number?,
	message = nil :: string?,
	generation = 0,
	launchAttemptToken = 0,
	launchRetryCount = 0,
	launchFailed = false,
	heartbeatRunning = false,
	directoryTransition = nil :: string?,
	rosterDirty=false,
}

local directoryMap: any = nil
local sessionsMap: any = nil

local function getDirectoryMap(): any
	if directoryMap ~= nil then
		return directoryMap
	end
	local map, err = VoyageData.getSortedMap(Config.LobbyDirectoryStoreName)
	if map == nil then
		warn("[VoyageLobbyServer] MemoryStore directory unavailable: " .. tostring(err))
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
		warn("[VoyageLobbyServer] MemoryStore sessions unavailable: " .. tostring(err))
		return nil
	end
	sessionsMap = map
	return map
end

-- ---------------------------------------------------------------------------
-- Roster helpers
-- ---------------------------------------------------------------------------

local function getRoster(includeDeparting: boolean?): { any }
	local list = {}
	for player, info in pairs(accepted) do
		if player.Parent ~= nil and (includeDeparting or not departing[player]) then
			table.insert(list, {
				player = player,
				userId = info.userId,
				joinOrder = info.joinOrder,
			})
		end
	end
	table.sort(list, function(a, b)
		return a.joinOrder < b.joinOrder
	end)
	return list
end

local function nameFor(uid)
	for _,p in ipairs(Players:GetPlayers())do if p.UserId==uid then return p.DisplayName end end
	return "Sailor"
end

local function getAcceptedCrew(): ({ any }, { any })
	local roster = getRoster()
	local crew = {}
	for _, entry in ipairs(roster) do
		table.insert(crew, entry.player)
	end
	return crew, roster
end

local function findHostPlayer(): any?
	local roster = getRoster()
	for _, entry in ipairs(roster) do
		if entry.userId == lobby.hostUserId then
			return entry.player
		end
	end
	return nil
end

-- ---------------------------------------------------------------------------
-- LobbyState publishing + QA attributes
-- ---------------------------------------------------------------------------

local function updateDebugAttributes(): ()
	Workspace:SetAttribute("VoyageRuntimeMode", "Lobby")
	Workspace:SetAttribute("VoyageState", lobby.state)
	Workspace:SetAttribute("VoyageHostUserId", lobby.hostUserId)
	Workspace:SetAttribute("VoyageMemberCount", #getRoster())
	local remaining = 0
	if lobby.state == States.Countdown and lobby.launchAt ~= nil then
		remaining = math.max(0, lobby.launchAt - Workspace:GetServerTimeNow())
	end
	Workspace:SetAttribute("VoyageCountdownRemaining", remaining)
end

local function buildStatePayload(includeInviteCode: boolean): any
	local roster = getRoster()
	local members = {}
	local hostDisplayName = lobby.hostDisplayName
	for _, entry in ipairs(roster) do
		local displayName = VoyageData.sanitizeDisplayName(entry.player.DisplayName)
		table.insert(members, {
			UserId = entry.userId,
			DisplayName = displayName,
			IsHost = entry.userId == lobby.hostUserId,
		})
		if entry.userId == lobby.hostUserId then
			hostDisplayName = displayName
		end
	end
	return VoyageData.buildLobbyState({
		LobbyId = lobby.lobbyId,
		HostUserId = lobby.hostUserId,
		HostDisplayName = hostDisplayName,
		Capacity = lobby.capacity,
		Members = members,
		State = lobby.state,
		Visibility = lobby.visibility,
		InviteCode = lobby.inviteCode,
		LaunchAt = lobby.launchAt,
		SessionId = lobby.sessionId,
		Message = lobby.message,
		CanInvite = false,
		CanRetryLaunch = lobby.state==States.Launching and lobby.launchFailed==true and lobby.retryBlocked~=true,
		LaunchFailed=lobby.state==States.Launching and lobby.launchFailed==true,
	}, includeInviteCode)
end

local function publishLobbyState(): ()
	if not lobby.active then
		return
	end
	local payload = buildStatePayload(true)
	for player in pairs(accepted) do
		VoyageData.safeFire(Remotes.LobbyState, player, payload)
	end
	updateDebugAttributes()
end

-- ---------------------------------------------------------------------------
-- Rejecting an invalid arrival (attributes + VoyageError + return to menu)
-- ---------------------------------------------------------------------------

local function rejectArrival(player: any, message: any): ()
	local text = VoyageData.truncateMessage(message, Config.MaxMessageLength)
	if text == "" then
		text = "Your crew invite is no longer valid."
	end
	player:SetAttribute("VoyageMode", nil)
	player:SetAttribute("VoyageLobbyId", nil)
	player:SetAttribute("VoyageError", text)
	Workspace:SetAttribute("VoyageLastError", text)
	VoyageData.safeFire(Remotes.VoyageError, player, text)
	returner:Start(player,"rejected",text,text)
end

-- ---------------------------------------------------------------------------
-- Directory heartbeat / removal / close
-- ---------------------------------------------------------------------------

local function buildLocalDirectoryRecord(existing: any?, now: number): any
	-- Preserve a committed arrival whose UpdateAsync response is still
	-- yielding; otherwise a heartbeat could erase an accepted seat.
	local roster = getRoster(lobby.state==States.Open)
	local memberIds,seen,allowed = {},{},{}
	for _,entry in ipairs(roster)do allowed[entry.userId]=true end
	for _,uid in ipairs(type(existing)=="table"and VoyageData.memberIds(existing)or {})do
		if allowed[uid] or (arriving[uid]and arriving[uid].Parent~=nil)then memberIds[#memberIds+1]=uid;seen[uid]=true end
	end
	for _,entry in ipairs(roster)do if not seen[entry.userId]then memberIds[#memberIds+1]=entry.userId end end
	local base = if type(existing) == "table" then VoyageData.copyTable(existing) else {}
	base.LobbyId = lobby.lobbyId
	base.HostUserId = if type(existing)=="table"then existing.HostUserId else lobby.hostUserId or 0
	if type(existing)~="table"then base.HostEpoch=lobby.hostEpoch end
	base.HostDisplayName = VoyageData.sanitizeDisplayName(if type(existing)=="table"then existing.HostDisplayName else lobby.hostDisplayName)
	base.ReservedLobbyServerId = lobby.reservedLobbyServerId
	base.PlaceId = lobby.placeId or Config.LobbyPlaceId
	base.Capacity = lobby.capacity
	base.MemberCount = #memberIds
	base.MemberUserIds = memberIds
	base.State = lobby.state
	base.Visibility = lobby.visibility
	base.InviteCode = lobby.inviteCode
	base.CreatedAt = lobby.createdAt or now
	base.LastHeartbeat = now
	base.Expiry = now + Config.LobbyDirectoryTTLSeconds
	base.LaunchAt = lobby.launchAt
	base.SessionId = lobby.sessionId
	base.Version = 1
	base=VoyageData.pruneReservations(base,now)
	VoyageData.promoteMissingHost(base,now,nameFor)
	return base
end

local function adoptHost(record)
	if type(record)~="table"or not VoyageData.validateUserId(record.HostUserId)then return false end
	local epoch=if VoyageData.isFiniteNumber(record.HostEpoch)then record.HostEpoch else 0
	if epoch<lobby.hostEpoch then return false end
	local changed=lobby.hostUserId~=record.HostUserId
	if changed and epoch==lobby.hostEpoch and lobby.hostUserId~=nil then
		for p in pairs(accepted)do if p.Parent~=nil and p.UserId==lobby.hostUserId and not departing[p]then return false end end
	end
	lobby.hostEpoch=epoch
	lobby.hostUserId=record.HostUserId;lobby.hostDisplayName=VoyageData.sanitizeDisplayName(record.HostDisplayName)
	return changed
end

local function heartbeatOnce(): ()
	if not lobby.active or lobby.state == States.Closed or lobby.closing or lobby.directoryTransition then
		return
	end
	local lobbyId = lobby.lobbyId
	if lobbyId == nil then
		return
	end
	local map = getDirectoryMap()
	if map == nil then
		return
	end
	local fallbackNow = Workspace:GetServerTimeNow()
	local transform = function(oldValue: any, oldSortKey: any): (any, any?)
		if not lobby.active or lobby.state == States.Closed or lobby.closing or lobby.directoryTransition then
			return nil
		end
		local now = Workspace:GetServerTimeNow()
		local updated = buildLocalDirectoryRecord(oldValue, now)
		return updated, oldSortKey or updated.CreatedAt or fallbackNow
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
		warn("[VoyageLobbyServer] heartbeat failed: " .. tostring(err))
		setLastError("Heartbeat failed: " .. tostring(err))
	elseif adoptHost(updated)then publishLobbyState()end
end

local function flushRosterAfterTransition()
	if lobby.rosterDirty then
		lobby.rosterDirty=false
		task.defer(function()
			if lobby.directoryTransition then lobby.rosterDirty=true
			elseif lobby.active and not lobby.closing then heartbeatOnce()end
		end)
	end
end

local function ensureHeartbeatLoop(): ()
	if lobby.heartbeatRunning then
		return
	end
	lobby.heartbeatRunning = true
	task.spawn(function()
		while lobby.heartbeatRunning and lobby.active and lobby.state ~= States.Closed do
			task.wait(Config.LobbyHeartbeatSeconds)
			if not lobby.heartbeatRunning or not lobby.active or lobby.state == States.Closed then
				break
			end
			heartbeatOnce()
		end
		lobby.heartbeatRunning = false
	end)
end

local function removeDirectoryEntry(): ()
	local lobbyId = lobby.lobbyId
	if lobbyId == nil then
		return
	end
	local map = getDirectoryMap()
	if map == nil then
		return
	end
	local ok, err = VoyageData.removeAsync(map, lobbyId, Config.MemoryStoreMaxAttempts, Config.MemoryStoreBackoffBaseSeconds)
	if not ok then
		warn("[VoyageLobbyServer] directory removal failed: " .. tostring(err))
		setLastError("Directory removal failed: " .. tostring(err))
	end
end

local function closeLobby(message: string?): ()
	if lobby.closing then
		return
	end
	lobby.closing = true
	lobby.directoryTransition=nil
	lobby.generation += 1
	lobby.launchAttemptToken += 1
	lobby.state = States.Closed
	lobby.launchFailed = false
	lobby.launchAt = nil
	lobby.message = message
	lobby.heartbeatRunning = false
	lobby.active = false
	removeDirectoryEntry()

	if next(accepted) ~= nil then
		local remaining=accepted;accepted={}
		for player in pairs(remaining)do
			player:SetAttribute("VoyageMode",nil);player:SetAttribute("VoyageLobbyId",nil)
			returner:Start(player,"closed",message or "The crew has closed.",message)
		end
	end
	accepted = {}
	Workspace:SetAttribute("VoyageState", States.Closed)
	Workspace:SetAttribute("VoyageHostUserId", nil)
	Workspace:SetAttribute("VoyageMemberCount", 0)
	Workspace:SetAttribute("VoyageCountdownRemaining", 0)
end

-- ---------------------------------------------------------------------------
-- Countdown / launch (forward declarations)
-- ---------------------------------------------------------------------------

local lockAndStartCountdown: (any) -> ()
local spawnCountdownWorker: (number) -> ()
local beginLaunch: (number, boolean?) -> ()
local revertToOpen: (any) -> boolean
local handleLaunchFailure: (number, string?) -> ()

spawnCountdownWorker = function(generation: number): ()
	task.spawn(function()
		while true do
			if lobby.generation ~= generation or lobby.state ~= States.Countdown then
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
		if lobby.generation ~= generation or lobby.state ~= States.Countdown then
			return
		end
		Workspace:SetAttribute("VoyageCountdownRemaining", 0)
		beginLaunch(generation, false)
	end)
end

lockAndStartCountdown = function(hostPlayer: any): ()
	if not lobby.active then return end
	if lobby.directoryTransition or next(arriving)~=nil then sendError(hostPlayer,"A crew booking is being checked — try again.");return end
	if lobby.state ~= States.Open then
		if lobby.state == States.Countdown then
			sendError(hostPlayer, "The countdown is already underway.")
		else
			sendError(hostPlayer, "The voyage is already setting sail.")
		end
		return
	end
	local crew = getAcceptedCrew()
	if #crew < Config.MinCrew then
		sendError(hostPlayer, "At least one sailor is needed to set sail.")
		return
	end
	if #crew > Config.MaxCrew then
		sendError(hostPlayer, "The crew is larger than the ship allows.")
		return
	end
	local map = getDirectoryMap()
	if map == nil then
		setLastError("Directory unavailable during StartCountdown")
		sendError(hostPlayer, "The harbor ledger is unavailable — try again.")
		return
	end

	local launchAt = Workspace:GetServerTimeNow() + Config.LaunchCountdownSeconds
	local rejectionReason: string? = nil
	local transitionId=VoyageData.generateGuid(HttpService)
	if not transitionId then sendError(hostPlayer,"Could not start the voyage — try again.");return end
	lobby.directoryTransition=transitionId
	local transform = function(oldValue: any, oldSortKey: any): (any, any?)
		rejectionReason = nil
		if not lobby.active or lobby.directoryTransition~=transitionId then return nil end
		if type(oldValue) ~= "table" then
			rejectionReason = "This crew lobby has expired."
			return nil
		end
		if oldValue.State==States.Countdown and oldValue.CountdownLockId==transitionId then return oldValue,oldSortKey end
		if oldValue.State ~= States.Open then
			rejectionReason = "The voyage is already underway."
			return nil
		end
		if next(arriving)~=nil then rejectionReason="A crew booking is being checked — try again.";return nil end
		if departing[hostPlayer] or hostPlayer.UserId~=oldValue.HostUserId or accepted[hostPlayer]==nil then rejectionReason="The crew leader is no longer ready.";return nil end
		if not VoyageData.isFresh(oldValue, Workspace:GetServerTimeNow(), Config.LobbyDirectoryTTLSeconds) then
			rejectionReason = "This crew lobby has expired."
			return nil
		end
		local currentRoster = getRoster()
		if #currentRoster < Config.MinCrew then
			rejectionReason = "At least one sailor is needed to set sail."
			return nil
		end
		if #currentRoster > Config.MaxCrew then
			rejectionReason = "The crew is larger than the ship allows."
			return nil
		end
		local memberIds = {}
		for _, entry in ipairs(currentRoster) do
			table.insert(memberIds, entry.userId)
		end
		local now = Workspace:GetServerTimeNow()
		local updated = VoyageData.copyTable(oldValue)
		updated.State = States.Countdown
		updated.CountdownLockId=transitionId
		updated.LaunchAt = launchAt
		updated.MemberUserIds = memberIds
		updated.MemberCount = #memberIds
		VoyageData.setReservations(updated,{})
		VoyageData.pruneMemberBookings(updated)
		updated.SessionId = nil
		updated.LastHeartbeat = now
		updated.Expiry = now + Config.LobbyDirectoryTTLSeconds
		return updated, oldSortKey or updated.CreatedAt or launchAt
	end
	local ok, updated, _, err = VoyageData.updateAsync(
		map,
		lobby.lobbyId,
		transform,
		Config.LobbyDirectoryTTLSeconds,
		Config.MemoryStoreMaxAttempts,
		Config.MemoryStoreBackoffBaseSeconds
	)
	if lobby.directoryTransition~=transitionId then return end
	lobby.directoryTransition=nil
	flushRosterAfterTransition()
	if not lobby.active or lobby.state~=States.Open then return end
	if not ok or updated == nil then
		setLastError("StartCountdown failed: " .. tostring(err or rejectionReason or "record unavailable"))
		sendError(hostPlayer, rejectionReason or "Could not start the voyage — try again.")
		return
	end

	-- Joins are now locked in MemoryStore (State=Countdown) and locally.
	lobby.state = States.Countdown
	lobby.launchAt = launchAt
	lobby.sessionId = nil
	lobby.gameServerId = nil
	lobby.sessionExpectedUserIds = nil
	lobby.sessionCreatedAt = nil
	lobby.sessionHostUserId=nil;lobby.transferStarted=false;lobby.launchAttemptId=nil;lobby.retryBlocked=false
	lobby.launchFailed = false
	lobby.launchRetryCount = 0
	lobby.message = nil
	lobby.generation += 1
	local generation = lobby.generation

	publishLobbyState()
	for player in pairs(accepted) do
		if not departing[player] then VoyageData.safeFire(Remotes.CountdownStarted, player, launchAt)end
	end
	spawnCountdownWorker(generation)
end

revertToOpen = function(hostPlayer: any): boolean
	if not lobby.active or lobby.directoryTransition then return false end
	local previousState = lobby.state
	local previousLaunchAt = lobby.launchAt
	local previousMessage = lobby.message
	if previousState ~= States.Countdown then
		sendError(hostPlayer, "The voyage is already setting sail.")
		return false
	end
	local map = getDirectoryMap()
	if map == nil then
		setLastError("Directory unavailable during CancelCountdown")
		sendError(hostPlayer, "The harbor ledger is unavailable — try again.")
		return false
	end

	local transitionId=VoyageData.generateGuid(HttpService)
	if not transitionId then sendError(hostPlayer,"Could not cancel the countdown — try again.");return false end
	lobby.directoryTransition=transitionId
	-- Stop the countdown worker / invalidate watchdog and auto-retry closures.
	lobby.generation += 1
	lobby.launchAttemptToken += 1

	local transform = function(oldValue: any, oldSortKey: any): (any, any?)
		if not lobby.active or lobby.directoryTransition~=transitionId or type(oldValue) ~= "table" then
			return nil
		end
		local currentRoster = getRoster(true)
		local memberIds = {}
		for _, entry in ipairs(currentRoster) do
			table.insert(memberIds, entry.userId)
		end
		local now = Workspace:GetServerTimeNow()
		local updated = VoyageData.copyTable(oldValue)
		updated.State = States.Open
		updated.CountdownLockId=nil
		updated.LaunchAt = nil
		updated.SessionId = nil
		updated.MemberUserIds = memberIds
		updated.MemberCount = #memberIds
		VoyageData.setReservations(updated,{})
		VoyageData.pruneMemberBookings(updated)
		VoyageData.promoteMissingHost(updated,now,nameFor)
		updated.LastHeartbeat = now
		updated.Expiry = now + Config.LobbyDirectoryTTLSeconds
		return updated, oldSortKey or updated.CreatedAt or now
	end
	local ok, updated, _, err = VoyageData.updateAsync(
		map,
		lobby.lobbyId,
		transform,
		Config.LobbyDirectoryTTLSeconds,
		Config.MemoryStoreMaxAttempts,
		Config.MemoryStoreBackoffBaseSeconds
	)
	if lobby.directoryTransition~=transitionId then return false end
	lobby.directoryTransition=nil
	flushRosterAfterTransition()
	if not lobby.active or lobby.state~=previousState then return false end
	if not ok or updated == nil then
		warn("[VoyageLobbyServer] cancel countdown failed: " .. tostring(err or "record missing"))
		setLastError("CancelCountdown failed: " .. tostring(err or "record missing"))
		if previousState == States.Countdown and previousLaunchAt ~= nil then
			lobby.state = States.Countdown
			lobby.launchAt = previousLaunchAt
			lobby.generation += 1
			spawnCountdownWorker(lobby.generation)
		elseif previousState == States.Launching then
			lobby.state = States.Launching
			lobby.launchAt = previousLaunchAt
			lobby.launchFailed = true
			lobby.message = previousMessage or "Voyage could not begin — retry"
		end
		sendError(hostPlayer, "Could not cancel the countdown — try again.")
		return false
	end

	adoptHost(updated)
	lobby.state = States.Open
	lobby.launchAt = nil
	lobby.sessionId = nil
	lobby.gameServerId = nil
	lobby.sessionExpectedUserIds = nil
	lobby.sessionCreatedAt = nil
	lobby.launchFailed = false
	lobby.launchRetryCount = 0
	lobby.message = nil
	lobby.generation += 1
	publishLobbyState()
	return true
end

handleLaunchFailure = function(token: number, detail: string?): ()
	if not lobby.active or lobby.state ~= States.Launching then
		return
	end
	if lobby.launchAttemptToken ~= token or lobby.launchFailed then
		return
	end
	lobby.launchFailed = true
	lobby.launchAttemptId=nil
	lobby.launchAt=nil
	lobby.launchRetryCount += 1
	if detail ~= nil then
		warn("[VoyageLobbyServer] launch failure: " .. tostring(detail))
		setLastError(detail)
	end

	local crew, roster = getAcceptedCrew()
	if #crew == 0 then
		closeLobby("The crew has dispersed — the voyage was cancelled.")
		return
	end

	lobby.message = if lobby.retryBlocked then "The original voyage is unavailable. Leave the crew to start a new voyage." else "Voyage could not begin — retry the same voyage."
	publishLobbyState()
	for _, entry in ipairs(roster) do
		VoyageData.safeFire(Remotes.VoyageError, entry.player, lobby.message)
	end

	if not lobby.retryBlocked and lobby.launchRetryCount <= Config.LaunchMaxAutoRetries then
		local generation = lobby.generation
		local delay = Config.LaunchBackoffBaseSeconds * (2 ^ (lobby.launchRetryCount - 1))
		task.delay(delay, function()
			if not lobby.active or lobby.state ~= States.Launching then
				return
			end
			if lobby.generation ~= generation or lobby.launchAttemptToken ~= token then
				return
			end
			if not lobby.launchFailed then
				return
			end
			lobby.launchFailed = false
			beginLaunch(generation, true)
		end)
	end
end

beginLaunch = function(generation: number, isRetry: boolean?): ()
	if not lobby.active then
		return
	end
	if lobby.generation ~= generation then
		return
	end
	if isRetry == true then
		if lobby.state ~= States.Launching then
			return
		end
	else
		if lobby.state ~= States.Countdown then
			return
		end
	end

	local crew, roster = getAcceptedCrew()
	if #crew < Config.MinCrew then
		if #crew == 0 then
			closeLobby("The crew has dispersed — the voyage was cancelled.")
		else
			lobby.state = States.Countdown
			revertToOpen(nil)
			for _, entry in ipairs(roster) do
				VoyageData.safeFire(Remotes.VoyageError, entry.player, "Not enough crew to set sail.")
			end
		end
		return
	end
	if #crew > Config.MaxCrew then
		if not isRetry then
			lobby.state = States.Launching
		end
		lobby.launchAttemptToken += 1
		handleLaunchFailure(lobby.launchAttemptToken, "Crew larger than ship capacity")
		return
	end

	if not isRetry then
		lobby.state = States.Launching
	end
	lobby.message = nil

	-- Session identity: generated once per launch session and reused on retries.
	if lobby.sessionId == nil or lobby.gameServerId == nil then
		local sessionId = VoyageData.generateGuid(HttpService)
		local gameServerId = VoyageData.generateGuid(HttpService)
		if sessionId == nil or gameServerId == nil then
			lobby.launchAttemptToken += 1
			handleLaunchFailure(lobby.launchAttemptToken, "GUID generation failed for voyage session")
			return
		end
		lobby.sessionId = sessionId
		lobby.gameServerId = gameServerId
		lobby.sessionExpectedUserIds = {}
		for _, entry in ipairs(roster) do
			table.insert(lobby.sessionExpectedUserIds, entry.userId)
		end
		lobby.sessionCreatedAt = Workspace:GetServerTimeNow()
		lobby.sessionHostUserId=lobby.hostUserId
	end

	local sessions = getSessionsMap()
	if sessions == nil then
		lobby.launchAttemptToken += 1
		handleLaunchFailure(lobby.launchAttemptToken, "Voyage sessions store unavailable")
		return
	end

	local baseRecord = VoyageData.newSessionRecord({
		SessionId = lobby.sessionId,
		Mode = "Multiplayer",
		LobbyId = lobby.lobbyId,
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
		if not lobby.active or lobby.state~=States.Launching or lobby.generation~=generation then return nil end
		if oldValue==nil and lobby.transferStarted then rejectedOriginal=true;return nil end
		local updated = VoyageData.copyTable(baseRecord)
		if type(oldValue) == "table" then
			local expected=VoyageData.copyNumberList(oldValue.ExpectedUserIds)
			if oldValue.SessionId~=baseRecord.SessionId or oldValue.GameServerId~=baseRecord.GameServerId or oldValue.LobbyId~=lobby.lobbyId or oldValue.PlaceId~=Config.GamePlaceId or oldValue.Mode~="Multiplayer" or oldValue.HostUserId~=baseRecord.HostUserId or (oldValue.State~="Launching"and oldValue.State~="Active") or not VoyageData.isFresh(oldValue,Workspace:GetServerTimeNow(),Config.VoyageSessionTTLSeconds) or #expected~=#baseRecord.ExpectedUserIds then rejectedOriginal=true;return nil end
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
		if not lobby.active or lobby.generation~=generation or lobby.state~=States.Launching then return end
		if sessionOk and rejectedOriginal then lobby.retryBlocked=true end
		lobby.launchAttemptToken += 1
		handleLaunchFailure(lobby.launchAttemptToken, "Session record write failed: " .. tostring(sessionErr))
		return
	end
	if not lobby.active or lobby.generation~=generation or lobby.state~=States.Launching then return end
	local arrived=VoyageData.copyNumberList(savedSession.ArrivedUserIds)
	crew={};for _,entry in ipairs(getRoster())do
		if table.find(lobby.sessionExpectedUserIds,entry.userId)and not table.find(arrived,entry.userId)then crew[#crew+1]=entry.player end
	end
	if #crew==0 then lobby.retryBlocked=true;lobby.launchAttemptToken+=1;handleLaunchFailure(lobby.launchAttemptToken,"No unarrived sailors remain");return end

	-- Lock directory state to Launching (hides from browser, JoinLobby rejects).
	heartbeatOnce()
	if not lobby.active or lobby.generation~=generation or lobby.state~=States.Launching then return end
	-- Heartbeat can yield; don't launch a player who left while it was
	-- writing. The frozen roster in the session remains unchanged.
	local liveOk,liveSession=VoyageData.getAsync(sessions,lobby.sessionId,Config.MemoryStoreMaxAttempts,Config.MemoryStoreBackoffBaseSeconds)
	if not lobby.active or lobby.generation~=generation or lobby.state~=States.Launching then return end
	if not liveOk or type(liveSession)~="table"or liveSession.SessionId~=lobby.sessionId or liveSession.GameServerId~=lobby.gameServerId
		or liveSession.PlaceId~=Config.GamePlaceId or liveSession.LobbyId~=lobby.lobbyId or liveSession.Mode~="Multiplayer"or (liveSession.State~="Launching"and liveSession.State~="Active")
		or not VoyageData.isFresh(liveSession,Workspace:GetServerTimeNow(),Config.VoyageSessionTTLSeconds) then
		lobby.launchAttemptToken+=1;handleLaunchFailure(lobby.launchAttemptToken,"Could not reverify the voyage after updating the harbor.");return
	end
	arrived=VoyageData.copyNumberList(liveSession.ArrivedUserIds)
	crew={};for _,entry in ipairs(getRoster())do
		if table.find(lobby.sessionExpectedUserIds,entry.userId)and not table.find(arrived,entry.userId)then crew[#crew+1]=entry.player end
	end
	if #crew==0 then lobby.retryBlocked=true;lobby.launchAttemptToken+=1;handleLaunchFailure(lobby.launchAttemptToken,"No unarrived sailors remain");return end

	lobby.launchAttemptToken += 1
	local token = lobby.launchAttemptToken
	local attemptId=VoyageData.generateGuid(HttpService)
	if not attemptId then handleLaunchFailure(token,"Launch attempt identity unavailable");return end
	lobby.launchAttemptId=attemptId

	local options = Instance.new("TeleportOptions")
	options.ReservedServerId = lobby.gameServerId
	options:SetTeleportData(VoyageData.gameTeleportData(lobby.lobbyId, lobby.sessionId,attemptId))

	for _, player in ipairs(crew) do
		VoyageData.safeFire(Remotes.VoyagePreparing, player, "Setting sail…")
	end
	publishLobbyState()

	local ok, err = pcall(function()
		lobby.transferStarted=true
		TeleportService:TeleportAsync(Config.GamePlaceId, crew, options)
	end)
	if not ok then
		handleLaunchFailure(token, "TeleportAsync error: " .. tostring(err))
		return
	end

	-- Watchdog for a silent initiation failure (TeleportInitFailed is the primary signal).
	task.delay(Config.LaunchWatchdogSeconds, function()
		if not lobby.active or lobby.state ~= States.Launching then
			return
		end
		if lobby.launchAttemptToken ~= token or lobby.launchFailed then
			return
		end
		local remaining = getAcceptedCrew()
		if #remaining > 0 then
			handleLaunchFailure(token, "Teleport did not complete before watchdog")
		end
	end)
end

-- ---------------------------------------------------------------------------
-- Arrival validation / bootstrap
-- ---------------------------------------------------------------------------

local function bootstrapLobby(record: any): boolean
	if type(record) ~= "table" then
		return false
	end
	if record.State ~= States.Open then
		return false
	end
	local lobbyId = VoyageData.validateLobbyId(record.LobbyId)
	if lobbyId == nil then
		return false
	end
	local reservedServerId = record.ReservedLobbyServerId
	if type(reservedServerId) ~= "string" or reservedServerId == "" then
		return false
	end
	local capacity = VoyageData.normalizeCapacity(record.Capacity)
	if capacity == nil then
		return false
	end
	if not VoyageData.isFiniteNumber(record.HostUserId) then
		return false
	end

	lobby.lobbyId = lobbyId
	lobby.reservedLobbyServerId = reservedServerId
	lobby.hostUserId = math.floor(record.HostUserId)
	lobby.hostEpoch = if VoyageData.isFiniteNumber(record.HostEpoch)then record.HostEpoch else 0
	lobby.hostDisplayName = VoyageData.sanitizeDisplayName(record.HostDisplayName)
	lobby.capacity = capacity
	lobby.visibility = VoyageData.validateVisibility(record.Visibility) or "Public"
	lobby.inviteCode = VoyageData.sanitizeInviteCode(record.InviteCode) or VoyageData.makeInviteCode()
	lobby.state = States.Open
	lobby.launchAt = nil
	lobby.sessionId = nil
	lobby.gameServerId = nil
	lobby.sessionExpectedUserIds = nil
	lobby.sessionCreatedAt = nil
	lobby.sessionHostUserId=nil;lobby.transferStarted=false;lobby.launchAttemptId=nil;lobby.retryBlocked=false
	lobby.createdAt = if VoyageData.isFiniteNumber(record.CreatedAt) then record.CreatedAt else Workspace:GetServerTimeNow()
	lobby.placeId = if VoyageData.isFiniteNumber(record.PlaceId) then record.PlaceId else Config.LobbyPlaceId
	lobby.message = nil
	lobby.closing = false
	lobby.active = true
	return true
end

local function handleLobbyArrival(player: any, joinData: any, parsed: any): ()
	if not VoyageData.isReservedServer()or game.PlaceId~=Config.LobbyPlaceId or parsed == nil or parsed.mode ~= "MultiplayerLobby" then
		rejectArrival(player, "This crew lobby is no longer available.")
		return
	end
	local sourcePlaceId = if type(joinData) == "table" then joinData.SourcePlaceId else nil
	local samePlaceFallback = Config.LobbyPlaceId == Config.MenuPlaceId and sourcePlaceId == game.PlaceId
	if sourcePlaceId ~= Config.MenuPlaceId and not samePlaceFallback then
		rejectArrival(player, "This crew lobby cannot be joined from here.")
		return
	end
	local lobbyId = parsed.lobbyId
	if accepted[player] ~= nil then
		return
	end
	if lobby.closing then rejectArrival(player,"That crew is no longer available.");return end
	if lobby.active then
		if lobby.directoryTransition then rejectArrival(player,"The crew is changing its voyage.");return end
		if lobby.lobbyId ~= lobbyId then
			rejectArrival(player, "That crew lobby has already set sail.")
			return
		end
		if lobby.state == States.Launching then
			rejectArrival(player, "That crew has already set sail.")
			return
		end
		if lobby.state == States.Closed then
			rejectArrival(player, "That crew is no longer available.")
			return
		end
	end

	local map = getDirectoryMap()
	if map == nil then
		setLastError("Directory unavailable during lobby arrival")
		rejectArrival(player, "The crew lobby is temporarily unavailable — try again.")
		return
	end

	local now = Workspace:GetServerTimeNow()
	local userId = player.UserId
	if arriving[userId] then if arriving[userId]~=player then rejectArrival(player,"Your crew booking is already being checked.")end;return end
	arriving[userId]=player
	local rejectionReason: string? = nil
	local transform = function(oldValue: any, oldSortKey: any): (any, any?)
		rejectionReason = nil
		if type(oldValue) ~= "table" then
			rejectionReason = "That crew is no longer available."
			return nil
		end
		if oldValue.LobbyId ~= lobbyId then
			rejectionReason = "That crew is no longer available."
			return nil
		end
		local reservedServerId = oldValue.ReservedLobbyServerId
		if type(reservedServerId) ~= "string" or reservedServerId == "" then
			rejectionReason = "That crew is no longer available."
			return nil
		end
		if game.PrivateServerId~=reservedServerId or oldValue.PlaceId~=game.PlaceId then rejectionReason="This crew does not match your destination.";return nil end
		if player.Parent==nil or arriving[userId]~=player or lobby.closing or (Workspace:GetAttribute("VoyageRuntimeMode")~=nil and Workspace:GetAttribute("VoyageRuntimeMode")~="Lobby") then return nil end
		if not VoyageData.isFresh(oldValue, Workspace:GetServerTimeNow(), Config.LobbyDirectoryTTLSeconds) then
			rejectionReason = "That crew is no longer available."
			return nil
		end
		local capacity = VoyageData.normalizeCapacity(oldValue.Capacity)
		if capacity == nil then
			rejectionReason = "That crew is no longer available."
			return nil
		end
		local stateName = oldValue.State
		if not lobby.active and stateName ~= States.Open then
			rejectionReason = "That crew has already set sail."
			return nil
		end
		if stateName == States.Closed then
			rejectionReason = "That crew is no longer available."
			return nil
		end
		if stateName == States.Launching then
			rejectionReason = "That crew has already set sail."
			return nil
		end

		local at=Workspace:GetServerTimeNow()
		local updated=VoyageData.pruneReservations(oldValue,at)
		local memberIds=updated.MemberUserIds
		local reservation=VoyageData.findReservation(updated,userId,at)
		local isMember = table.find(memberIds, userId) ~= nil
		local exactPending=reservation~=nil and reservation.BookingId==parsed.bookingId
		if (isMember and not VoyageData.memberBookingMatches(updated,userId,parsed.bookingId))or (not isMember and not exactPending) then
			rejectionReason = "You are not on this crew's roster."
			return nil
		end
		if not isMember then
			if stateName ~= States.Open then
				rejectionReason = "That crew has already begun its countdown."
				return nil
			end
			if #memberIds >= capacity then
				rejectionReason = "That crew is already full."
				return nil
			end
			VoyageData.removeReservation(updated,userId,parsed.bookingId)
			table.insert(memberIds, userId)
			table.insert(updated.MemberBookings,{UserId=userId,BookingId=parsed.bookingId})
		end
		updated.MemberUserIds = memberIds
		updated.MemberCount = #memberIds
		VoyageData.promoteMissingHost(updated,at,nameFor)
		updated.LastHeartbeat = at
		updated.Expiry = at + Config.LobbyDirectoryTTLSeconds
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
	if arriving[userId]==player then arriving[userId]=nil end
	if player.Parent==nil then
		-- A successful write may have consumed the reservation before the
		-- disconnect arrived. Remove only that exact booking, never its replacement.
		if ok and type(updated)=="table" then
			VoyageData.updateAsync(map,lobbyId,function(old,key)
				if type(old)~="table" or old.LobbyId~=lobbyId or old.ReservedLobbyServerId~=game.PrivateServerId or arriving[userId]~=nil
					or not VoyageData.memberBookingMatches(old,userId,parsed.bookingId)then return nil end
				for p,row in pairs(accepted)do if row.userId==userId and p.Parent~=nil then return nil end end
				local now=Workspace:GetServerTimeNow();local nextRecord=VoyageData.pruneReservations(old,now)
				local ids=nextRecord.MemberUserIds;local idx=table.find(ids,userId);if not idx then return nil end
				table.remove(ids,idx);nextRecord.MemberCount=#ids;VoyageData.pruneMemberBookings(nextRecord)
				if #ids==0 and not lobby.active then nextRecord.State=States.Closed;VoyageData.setReservations(nextRecord,{})
				else VoyageData.promoteMissingHost(nextRecord,now,nameFor)end
				return nextRecord,key or old.CreatedAt or now
			end,Config.LobbyDirectoryTTLSeconds,Config.MemoryStoreMaxAttempts,Config.MemoryStoreBackoffBaseSeconds)
		end
		return
	end
	if not ok then
		warn("[VoyageLobbyServer] arrival update failed: " .. tostring(err))
		setLastError("Lobby arrival update failed: " .. tostring(err))
		rejectArrival(player, "The crew lobby is temporarily unavailable — try again.")
		return
	end
	if updated == nil then
		rejectArrival(player, rejectionReason or "That crew is no longer available.")
		return
	end
	if not VoyageData.listContains(updated.MemberUserIds, userId) then
		rejectArrival(player, "You are not on this crew's roster.")
		return
	end

	if lobby.closing or (Workspace:GetAttribute("VoyageRuntimeMode")~=nil and Workspace:GetAttribute("VoyageRuntimeMode")~="Lobby") or (lobby.active and lobby.lobbyId~=lobbyId) then rejectArrival(player,"That crew is no longer available.");return end
	if not lobby.active then
		if not bootstrapLobby(updated) then
			rejectArrival(player, "That crew is no longer available.")
			return
		end
	end
	adoptHost(updated)

	joinOrderCounter += 1
	accepted[player] = {
		userId = userId,
		joinOrder = joinOrderCounter,
	}
	if lobby.hostUserId == nil then
		lobby.hostUserId = userId
		lobby.hostDisplayName = VoyageData.sanitizeDisplayName(player.DisplayName)
	end

	runtimeMode="Lobby"
	player:SetAttribute("VoyageMode", "Lobby")
	player:SetAttribute("VoyageLobbyId", lobby.lobbyId)
	player:SetAttribute("VoyageError", nil)
	Workspace:SetAttribute("VoyageRuntimeMode", "Lobby")

	ensureHeartbeatLoop()
	publishLobbyState()

	if lobby.state == States.Countdown and lobby.launchAt ~= nil then
		VoyageData.safeFire(Remotes.CountdownStarted, player, lobby.launchAt)
	end

	if Config.AutoStartWhenFull and lobby.state == States.Open and #getRoster() >= lobby.capacity then
		local hostPlayer = findHostPlayer()
		if hostPlayer ~= nil then
			lockAndStartCountdown(hostPlayer)
		end
	end
end

-- ---------------------------------------------------------------------------
-- Player leaving: roster update, host transfer, close when empty
-- ---------------------------------------------------------------------------

--- Rewrite MemberUserIds/PendingUserIds in the directory after a roster change
--- (leave or kick). accepted[] must already reflect the remaining members.
local function syncDirectoryAfterRosterChange(_removedUserId: number?): ()
	if lobby.directoryTransition then lobby.rosterDirty=true;return end
	local lobbyId = lobby.lobbyId
	if lobbyId == nil then
		return
	end
	local map = getDirectoryMap()
	if map == nil then
		return
	end
	local transform = function(oldValue: any, oldSortKey: any): (any, any?)
		if type(oldValue) ~= "table" then
			return nil
		end
		if not lobby.active or lobby.closing or lobby.state == States.Closed or lobby.directoryTransition then
			return nil
		end
		local now = Workspace:GetServerTimeNow()
		local updated=buildLocalDirectoryRecord(oldValue,now)
		VoyageData.promoteMissingHost(updated,now,nameFor)
		updated.State = lobby.state
		updated.LaunchAt = lobby.launchAt
		updated.SessionId = lobby.sessionId
		updated.LastHeartbeat = now
		updated.Expiry = now + Config.LobbyDirectoryTTLSeconds
		return updated, oldSortKey or updated.CreatedAt or now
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
		warn("[VoyageLobbyServer] roster update failed: " .. tostring(err))
		setLastError("Roster update failed: " .. tostring(err))
	else adoptHost(updated)end
end

local function onPlayerRemoving(player: any): ()
	ingress[player]=nil
	returner:Remove(player);departing[player]=nil
	if arriving[player.UserId]==player then arriving[player.UserId]=nil end
	local info = accepted[player]
	if info == nil then
		return
	end
	accepted[player] = nil
	if not lobby.active or lobby.state == States.Closed then
		return
	end

	local roster = getRoster()
	if #getRoster(true) == 0 then
		closeLobby("The crew has dispersed — the voyage was cancelled.")
		return
	end

	-- Host transfer to the oldest remaining member (Open, Countdown, or failed launch).
	if player.UserId == lobby.hostUserId then
		local newHost = roster[1]or getRoster(true)[1]
		if newHost ~= nil then
			lobby.hostUserId = newHost.userId
			lobby.hostDisplayName = VoyageData.sanitizeDisplayName(newHost.player.DisplayName)
		end
	end

	syncDirectoryAfterRosterChange(player.UserId)
	publishLobbyState()
end

-- ---------------------------------------------------------------------------
-- TeleportInitFailed (launch failures and return-to-menu failures)
-- ---------------------------------------------------------------------------

TeleportService.TeleportInitFailed:Connect(function(player: any, teleportResult: any, errorMessage: any, placeId: any, teleportOptions: any)
	if returner:Has(player)and returner:Failure(player,placeId,teleportOptions,tostring(errorMessage))then return end
	if not lobby.active or lobby.state ~= States.Launching or lobby.launchFailed then
		return
	end
	if accepted[player] == nil or departing[player] then
		return
	end
	local data=VoyageData.failureTeleportData(teleportOptions)
	if not data or placeId~=Config.GamePlaceId or data.mode~="Multiplayer"or data.lobbyId~=lobby.lobbyId or data.sessionId~=lobby.sessionId or not lobby.launchAttemptId or data.attemptId~=lobby.launchAttemptId then return end
	local structured = string.format(
		"TeleportInitFailed player=%s result=%s place=%s message=%s",
		tostring(player.UserId),
		tostring(teleportResult),
		tostring(placeId),
		tostring(errorMessage)
	)
	handleLaunchFailure(lobby.launchAttemptToken, structured)
end)

Remotes.RetryReturn.OnServerEvent:Connect(function(player: any)
	if returner:Has(player)then returner:Retry(player)end
end)

-- ---------------------------------------------------------------------------
-- Remote handlers (authoritative only inside the lobby runtime)
-- ---------------------------------------------------------------------------

Remotes.StartCountdown.OnServerEvent:Connect(function(player: any)
	if runtimeMode ~= "Lobby" or not allowLobbyRequest(player) then
		return
	end
	if not lobby.active or accepted[player] == nil or departing[player] then
		sendError(player, "You are not aboard a crew lobby.")
		return
	end
	if player.UserId ~= lobby.hostUserId then
		sendError(player, "Only the crew leader can start the voyage.")
		return
	end
	if lobby.state == States.Open then
		lockAndStartCountdown(player)
	elseif lobby.state == States.Countdown then
		sendError(player, "The countdown is already underway.")
	elseif lobby.state == States.Launching then
		if lobby.launchFailed and not lobby.retryBlocked then
			if #getRoster() < Config.MinCrew then
				sendError(player, "At least one sailor is needed to set sail.")
				return
			end
			lobby.launchFailed = false
			lobby.launchRetryCount = 0
			lobby.message = nil
			beginLaunch(lobby.generation, true)
		else
			sendError(player, "The voyage is already setting sail.")
		end
	else
		sendError(player, "The voyage is not ready to start.")
	end
end)

Remotes.CancelCountdown.OnServerEvent:Connect(function(player: any)
	if runtimeMode ~= "Lobby" or not allowLobbyRequest(player) then
		return
	end
	if not lobby.active or accepted[player] == nil or departing[player] then
		sendError(player, "You are not aboard a crew lobby.")
		return
	end
	if player.UserId ~= lobby.hostUserId then
		sendError(player, "Only the crew leader can cancel the countdown.")
		return
	end
	if lobby.state == States.Countdown then
		revertToOpen(player)
	elseif lobby.state == States.Launching then
		sendError(player, "The voyage is already setting sail.")
	else
		sendError(player, "There is no countdown to cancel.")
	end
end)

Remotes.SetLobbyVisibility.OnServerEvent:Connect(function(player: any, rawVisibility: any)
	if runtimeMode ~= "Lobby" or not allowLobbyRequest(player) then
		return
	end
	if not lobby.active or accepted[player] == nil or departing[player] then
		sendError(player, "You are not aboard a crew lobby.")
		return
	end
	if player.UserId ~= lobby.hostUserId then
		sendError(player, "Only the crew leader can change visibility.")
		return
	end
	if lobby.state ~= States.Open or lobby.directoryTransition then
		sendError(player, "Visibility can only be changed before the countdown starts.")
		return
	end
	local visibility = VoyageData.validateVisibility(rawVisibility)
	if visibility == nil then
		sendError(player, "Choose a valid crew visibility.")
		return
	end
	if visibility == lobby.visibility then
		publishLobbyState()
		return
	end
	local map = getDirectoryMap()
	if map == nil then
		setLastError("Directory unavailable during SetLobbyVisibility")
		sendError(player, "The harbor ledger is unavailable — try again.")
		return
	end
	local transitionId=VoyageData.generateGuid(HttpService)
	if not transitionId then return end
	lobby.directoryTransition=transitionId
	local rejectionReason: string? = nil
	local transform = function(oldValue: any, oldSortKey: any): (any, any?)
		rejectionReason = nil
		if type(oldValue) ~= "table" then
			rejectionReason = "This crew lobby has expired."
			return nil
		end
		if oldValue.State ~= States.Open or lobby.directoryTransition~=transitionId or not lobby.active or lobby.closing or departing[player] or accepted[player]==nil or oldValue.HostUserId~=player.UserId then
			rejectionReason = "Visibility can only be changed before the countdown starts."
			return nil
		end
		local now = Workspace:GetServerTimeNow()
		local updated = VoyageData.pruneReservations(oldValue,now)
		updated.Visibility = visibility
		updated.LastHeartbeat = now
		updated.Expiry = now + Config.LobbyDirectoryTTLSeconds
		return updated, oldSortKey or updated.CreatedAt or now
	end
	local ok, updated, _, err = VoyageData.updateAsync(
		map,
		lobby.lobbyId,
		transform,
		Config.LobbyDirectoryTTLSeconds,
		Config.MemoryStoreMaxAttempts,
		Config.MemoryStoreBackoffBaseSeconds
	)
	if lobby.directoryTransition~=transitionId then return end
	lobby.directoryTransition=nil;flushRosterAfterTransition()
	if not lobby.active or lobby.closing then return end
	if not ok or updated == nil then
		setLastError("SetLobbyVisibility failed: " .. tostring(err or rejectionReason or "record unavailable"))
		sendError(player, rejectionReason or "Could not change visibility — try again.")
		return
	end
	lobby.visibility = visibility
	publishLobbyState()
end)

Remotes.LeaveLobby.OnServerEvent:Connect(function(player: any)
	if runtimeMode ~= "Lobby" or not allowLobbyRequest(player) then
		return
	end
	-- Legacy Leave retry is harmless for a detached return record; it
	-- cannot reacquire membership or choose a destination.
	if returner:Has(player)then returner:Retry(player);return end
	if not lobby.active or accepted[player] == nil then
		sendError(player, "You are not aboard a crew lobby.")
		return
	end
	if lobby.state == States.Launching and not lobby.launchFailed then
		sendError(player, "The voyage is already setting sail.")
		return
	end
	departing[player]=true;publishLobbyState()
	returner:Start(player,"left","Returning to the harbor…",nil,function(p)
		-- Open crew still owns the departing seat until real exit. Restore
		-- that membership on failure; never silently include a leaving
		-- player in a countdown/launch that raced the teleport.
		departing[p]=nil
		if lobby.active and lobby.state==States.Open and not lobby.directoryTransition and accepted[p] then publishLobbyState();return true end
		if accepted[p]then
			accepted[p]=nil;p:SetAttribute("VoyageMode",nil);p:SetAttribute("VoyageLobbyId",nil)
			if #getRoster(true)==0 then closeLobby("The crew has dispersed.")else syncDirectoryAfterRosterChange(p.UserId);publishLobbyState()end
		end
		return false
	end,1)
end)

Remotes.KickPlayer.OnServerEvent:Connect(function(player: any, rawTargetUserId: any)
	if runtimeMode ~= "Lobby" or not allowLobbyRequest(player) then
		return
	end
	if not lobby.active or accepted[player] == nil or departing[player] then
		sendError(player, "You are not aboard a crew lobby.")
		return
	end
	if player.UserId ~= lobby.hostUserId then
		sendError(player, "Only the crew leader can remove sailors.")
		return
	end
	local targetUserId = VoyageData.validateUserId(rawTargetUserId)
	if targetUserId == nil then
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
	local targetPlayer: any = nil
	for candidate, info in pairs(accepted) do
		if info.userId == targetUserId and not departing[candidate] then
			targetPlayer = candidate
			break
		end
	end
	if targetPlayer == nil then
		sendError(player, "That sailor is not in your crew.")
		return
	end

	accepted[targetPlayer] = nil
	targetPlayer:SetAttribute("VoyageMode", nil)
	targetPlayer:SetAttribute("VoyageLobbyId", nil)
	if #getRoster(true) == 0 then
		closeLobby("The crew has dispersed — the voyage was cancelled.")
	else
		syncDirectoryAfterRosterChange(targetUserId)
		publishLobbyState()
	end
	returner:Start(targetPlayer,"kicked","The captain removed you from the crew. Returning to the harbor…","The captain removed you from the crew.")
end)

-- Reserved lobby mode has no menu-side player pool to invite from: the invite
-- list is empty and invite actions return a clear error (kicking still works).
Remotes.RequestInviteList.OnServerEvent:Connect(function(player: any)
	if runtimeMode ~= "Lobby" or not allowLobbyRequest(player) then
		return
	end
	VoyageData.safeFire(Remotes.InvitePlayerList, player, {})
end)

Remotes.InvitePlayer.OnServerEvent:Connect(function(player: any, _targetUserId: any)
	if runtimeMode ~= "Lobby" or not allowLobbyRequest(player) then
		return
	end
	sendError(player, "Crew invites can only be sent from the harbor menu.")
end)

Remotes.RespondInvite.OnServerEvent:Connect(function(player: any, _inviteId: any, _accept: any)
	if runtimeMode ~= "Lobby" or not allowLobbyRequest(player) then
		return
	end
	sendError(player, "That crew invite is no longer available.")
end)

-- Client-side lobby-only events handled by the menu server should never arrive here;
-- CreateLobby / JoinLobby / RequestSoloVoyage / RequestLobbyList are ignored in lobby mode.

-- ---------------------------------------------------------------------------
-- Player lifecycle
-- ---------------------------------------------------------------------------

local function onPlayerAdded(player: any): ()
	if not VoyageData.isReservedServer()or game.PlaceId~=Config.LobbyPlaceId or returner:Has(player)then return end
	local joinData=VoyageData.getJoinData(player)
	local parsed=VoyageData.parseTeleportData(if joinData then joinData.TeleportData else nil)
	if parsed and parsed.mode=="MultiplayerLobby"then handleLobbyArrival(player,joinData,parsed)end
end

Players.PlayerAdded:Connect(onPlayerAdded)
Players.PlayerRemoving:Connect(onPlayerRemoving)
for _, existingPlayer in ipairs(Players:GetPlayers()) do
	task.spawn(onPlayerAdded, existingPlayer)
end

print(string.format(
	"[VoyageLobbyServer] ready (placeId=%d mode=%s lobbyPlace=%d gamePlace=%d)",
	game.PlaceId,
	tostring(VoyageData.defaultModeForPlace(game.PlaceId) or "fallback"),
	Config.LobbyPlaceId,
	Config.GamePlaceId
))
