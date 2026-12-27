--!nonstrict
--[[
	VoyageGameValidator - validates arrivals into Solo / Multiplayer reserved game
	servers (TEMPEST TIDE), including the single-place reserved-server fallback.

	Runs only in the Game runtime:
	  * dedicated Game place (VoyageConfig.GamePlaceId ~= MenuPlaceId), or
	  * a reserved server whose first arrival has TeleportData.mode "Solo" or "Multiplayer"
	    (resolved from player:GetJoinData().TeleportData).

	Solo validation:
	  * TeleportData.mode == "Solo", sessionId string, version == 1
	  * SourcePlaceId allowlist (MenuPlaceId, plus same-place fallback)
	  * isolated reserved server: only one solo voyage/session/user is accepted
	  * optional pending-solo session record check (TTL-bounded, written by menu server)

	Multiplayer validation:
	  * TeleportData.mode == "Multiplayer", lobbyId + sessionId strings, version == 1
	  * SourcePlaceId == LobbyPlaceId or MenuPlaceId (in-place invite-only lobbies launch
	    from the Menu server; same-place fallback allowed)
	  * MemoryStore voyage session record exists, not expired/closed, user in
	    ExpectedUserIds, lobby + place match; atomically mark ArrivedUserIds/Active

	On success: player attributes VoyageMode="Game", VoyageSessionId=<id>; Workspace
	attribute VoyageRuntimeMode="Game" so MenuExperience skips the title and runs the
	existing gameplay (StormOceanServer / StormLightningServer keep running normally).
	On failure: VoyageError via player attribute + VoyageError remote, then server
	TeleportAsync back to the menu place with error metadata when possible.
]]

-- Clean V1.2 branch: check the authored private target before obtaining
-- network/store/services or creating remotes; no legacy teleport fallback.
local Workspace = game:GetService("Workspace")
if Workspace:GetAttribute("TT_GameplayExperience")~="SubmarineV12"
    or game.PlaceId==98704929584390 or game.GameId==10791409101 then return end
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
	error("[VoyageGameValidator] Missing ModuleScript " .. tostring(name))
end

local VoyageConfig = loadModule("VoyageConfig")
if VoyageConfig.RoutingAllowed~=true then return end
local VoyageData = loadModule("VoyageData")
VoyageData.configure(VoyageConfig)

local Config = VoyageConfig
local Remotes = VoyageData.ensureRemotes()

-- ---------------------------------------------------------------------------
-- Runtime mode detection
-- ---------------------------------------------------------------------------

local runtimeMode: string? = VoyageData.defaultModeForPlace(game.PlaceId)
local modeLocked = runtimeMode ~= nil
if runtimeMode == "Game" then
	Workspace:SetAttribute("VoyageRuntimeMode", "Game")
end

local accepted: { [any]: { mode: string, sessionId: string, userId: number } } = {}
local soloSessionId: string? = nil
local soloUserId: number? = nil

local sessionsMap: any = nil

local function getSessionsMap(): any
	if sessionsMap ~= nil then
		return sessionsMap
	end
	local map, err = VoyageData.getSortedMap(Config.VoyageSessionsStoreName)
	if map == nil then
		warn("[VoyageGameValidator] MemoryStore sessions unavailable: " .. tostring(err))
		return nil
	end
	sessionsMap = map
	return map
end

local function setLastError(message: any): ()
	Workspace:SetAttribute("VoyageLastError", VoyageData.truncateMessage(message, Config.MaxMessageLength))
end

local returner=VoyageData.newReturnController({Scope="game",Now=function()return Workspace:GetServerTimeNow()end,Delay=task.delay,
 NewOptions=function()return Instance.new("TeleportOptions")end,Teleport=TeleportService,Remote=Remotes.ReturnState,OnError=setLastError})
TeleportService.TeleportInitFailed:Connect(function(player,_,errorMessage,placeId,options)
 if runtimeMode=="Game"then returner:Failure(player,placeId,options,tostring(errorMessage))end
end)

-- Keep a genuinely occupied multiplayer destination available to missing
-- original sailors. Never resurrect an absent/closed record or extend a
-- session on behalf of a source lobby that merely claims it is alive.
local heartbeatRunning=false
local function ensureSessionHeartbeat()
 if heartbeatRunning then return end;heartbeatRunning=true
 task.spawn(function()
  while true do
   task.wait(Config.LobbyHeartbeatSeconds)
   local live={};for player,row in pairs(accepted)do if player.Parent~=nil and row.mode=="Multiplayer"then live[row.sessionId]=true end end
   if next(live)==nil then break end
   local map=getSessionsMap();if not map then continue end
   for sid in pairs(live)do
    VoyageData.updateAsync(map,sid,function(old,sortKey)
     if type(old)~="table"or old.SessionId~=sid or old.Mode~="Multiplayer"or old.State~="Active"or old.PlaceId~=Config.GamePlaceId then return nil end
     local has=false;for player,row in pairs(accepted)do if player.Parent~=nil and row.sessionId==sid and VoyageData.listContains(old.ArrivedUserIds,row.userId)then has=true;break end end
     if not has then return nil end
     local at=Workspace:GetServerTimeNow();if not VoyageData.isFresh(old,at,Config.VoyageSessionTTLSeconds)then return nil end
     local nextRecord=VoyageData.copyTable(old);nextRecord.LastHeartbeat=at;nextRecord.Expiry=at+Config.VoyageSessionTTLSeconds
     return nextRecord,sortKey or old.CreatedAt or at
    end,Config.VoyageSessionTTLSeconds,Config.MemoryStoreMaxAttempts,Config.MemoryStoreBackoffBaseSeconds)
   end
  end
  heartbeatRunning=false
 end)
end
Remotes.RetryReturn.OnServerEvent:Connect(function(player)
 if runtimeMode=="Game"then returner:Retry(player)end
end)

local function rejectArrival(player: any, message: any): ()
	local text = VoyageData.truncateMessage(message, Config.MaxMessageLength)
	if text == "" then
		text = "Your voyage could not be verified."
	end
	player:SetAttribute("VoyageMode", nil)
	player:SetAttribute("VoyageSessionId", nil)
	player:SetAttribute("VoyageError", text)
	Workspace:SetAttribute("VoyageLastError", text)
	VoyageData.safeFire(Remotes.VoyageError, player, text)

	returner:Start(player,"rejected",text,text)
end

local function acceptPlayer(player: any, mode: string, sessionId: string): ()
	if player.Parent==nil then return end
	accepted[player] = {
		mode = mode,
		sessionId = sessionId,
		userId = player.UserId,
	}
	player:SetAttribute("VoyageMode", "Game")
	player:SetAttribute("VoyageSessionId", sessionId)
	player:SetAttribute("VoyageError", nil)
	Workspace:SetAttribute("VoyageRuntimeMode", "Game")
	Workspace:SetAttribute("VoyageLastError", nil)
	if mode=="Multiplayer"then ensureSessionHeartbeat()end
end

--- SourcePlaceId allowlist with same-place reserved-server fallback.
local function isAllowedSource(joinData: any, expectedSourcePlaceId: number): boolean
	local sourcePlaceId = if type(joinData) == "table" then joinData.SourcePlaceId else nil
	if type(sourcePlaceId) ~= "number" then
		return false
	end
	if sourcePlaceId == expectedSourcePlaceId then
		return true
	end
	if expectedSourcePlaceId == game.PlaceId and sourcePlaceId == game.PlaceId then
		return true
	end
	return false
end

-- ---------------------------------------------------------------------------
-- Solo validation
-- ---------------------------------------------------------------------------

local function validateSoloArrival(player: any, joinData: any, parsed: any): ()
	if not isAllowedSource(joinData, Config.MenuPlaceId) then
		rejectArrival(player, "This solo voyage cannot be joined from here.")
		return
	end
	-- Isolated reserved server: at most one solo voyage/user is expected.
	if soloSessionId ~= nil then
		if soloSessionId ~= parsed.sessionId then
			rejectArrival(player, "This solo voyage is already underway.")
			return
		end
		if soloUserId ~= nil and soloUserId ~= player.UserId then
			rejectArrival(player, "This solo voyage is already underway.")
			return
		end
	end

	-- Optional pending-solo record (written by VoyageMenuServer) for extra verification.
	local sessions = getSessionsMap()
	if sessions ~= nil then
		local lookupOk, lookupRecord = VoyageData.getAsync(
			sessions,
			parsed.sessionId,
			Config.MemoryStoreMaxAttempts,
			Config.MemoryStoreBackoffBaseSeconds
		)
		if lookupOk and type(lookupRecord) == "table" then
			if lookupRecord.Mode ~= nil and lookupRecord.Mode ~= "Solo" then
				rejectArrival(player, "This solo voyage is no longer available.")
				return
			end
			if lookupRecord.State == "Closed" then
				rejectArrival(player, "This solo voyage is no longer available.")
				return
			end
			if VoyageData.isFiniteNumber(lookupRecord.Expiry) and Workspace:GetServerTimeNow() > lookupRecord.Expiry then
				rejectArrival(player, "This solo voyage has expired.")
				return
			end
			local expected = VoyageData.copyNumberList(lookupRecord.ExpectedUserIds)
			if #expected > 0 and table.find(expected, player.UserId) == nil then
				rejectArrival(player, "You are not booked on this solo voyage.")
				return
			end

			local reason: string? = nil
			local now = Workspace:GetServerTimeNow()
			local transform = function(oldValue: any, oldSortKey: any): (any, any?)
				reason = nil
				if type(oldValue) ~= "table" then
					reason = "This solo voyage is no longer available."
					return nil
				end
				if oldValue.Mode ~= nil and oldValue.Mode ~= "Solo" then
					reason = "This solo voyage is no longer available."
					return nil
				end
				if oldValue.State == "Closed" then
					reason = "This solo voyage is no longer available."
					return nil
				end
				if VoyageData.isFiniteNumber(oldValue.Expiry) and now > oldValue.Expiry then
					reason = "This solo voyage has expired."
					return nil
				end
				local oldExpected = VoyageData.copyNumberList(oldValue.ExpectedUserIds)
				if #oldExpected > 0 and table.find(oldExpected, player.UserId) == nil then
					reason = "You are not booked on this solo voyage."
					return nil
				end
				local arrived = VoyageData.copyNumberList(oldValue.ArrivedUserIds)
				if table.find(arrived, player.UserId) == nil then
					table.insert(arrived, player.UserId)
				end
				local updated = VoyageData.copyTable(oldValue)
				updated.ArrivedUserIds = arrived
				updated.State = "Active"
				updated.LastHeartbeat = now
				updated.Expiry = now + Config.SoloSessionTTLSeconds
				return updated, oldSortKey or updated.CreatedAt or now
			end
			local updateOk, updated, _, updateErr = VoyageData.updateAsync(
				sessions,
				parsed.sessionId,
				transform,
				Config.SoloSessionTTLSeconds,
				Config.MemoryStoreMaxAttempts,
				Config.MemoryStoreBackoffBaseSeconds
			)
			if updateOk and updated == nil then
				rejectArrival(player, reason or "This solo voyage is no longer available.")
				return
			elseif not updateOk then
				-- The record is optional for Solo (isolated reserved server + trusted
				-- TeleportData); do not block the captain on a ledger hiccup.
				warn("[VoyageGameValidator] solo record update failed: " .. tostring(updateErr))
			end
		elseif not lookupOk then
			warn("[VoyageGameValidator] solo record lookup failed: " .. tostring(lookupRecord))
		end
	end

	soloSessionId = parsed.sessionId
	soloUserId = player.UserId
	acceptPlayer(player, "Solo", parsed.sessionId)
end

-- ---------------------------------------------------------------------------
-- Multiplayer validation
-- ---------------------------------------------------------------------------

local function validateMultiplayerArrival(player: any, joinData: any, parsed: any): ()
	-- In-place invite-only lobbies launch from the Menu server; public lobbies launch from the Lobby place.
	if not isAllowedSource(joinData, Config.LobbyPlaceId) and not isAllowedSource(joinData, Config.MenuPlaceId) then
		rejectArrival(player, "This voyage cannot be joined from here.")
		return
	end
	local sessions = getSessionsMap()
	if sessions == nil then
		setLastError("Voyage sessions store unavailable")
		rejectArrival(player, "Could not verify your voyage — returning to the harbor.")
		return
	end

	local now = Workspace:GetServerTimeNow()
	local userId = player.UserId
	local rejectionReason: string? = nil
	local transform = function(oldValue: any, oldSortKey: any): (any, any?)
		rejectionReason = nil
		if type(oldValue) ~= "table" then
			rejectionReason = "This voyage is no longer available."
			return nil
		end
		if player.Parent==nil or oldValue.SessionId~=parsed.sessionId or oldValue.Mode~="Multiplayer" then
			rejectionReason = "This voyage is no longer available."
			return nil
		end
		if oldValue.LobbyId ~= nil and oldValue.LobbyId ~= parsed.lobbyId then
			rejectionReason = "This voyage does not match your crew."
			return nil
		end
		if type(game.PrivateServerId)=="string"and game.PrivateServerId~=""and oldValue.GameServerId~=game.PrivateServerId then
			rejectionReason="This voyage does not match your destination.";return nil
		end
		if oldValue.PlaceId ~= nil and oldValue.PlaceId ~= Config.GamePlaceId then
			rejectionReason = "This voyage is no longer available."
			return nil
		end
		if oldValue.State == "Closed" then
			rejectionReason = "This voyage has already ended."
			return nil
		end
		if oldValue.State~="Launching"and oldValue.State~="Active"then
			rejectionReason="This voyage is no longer available.";return nil
		end
		if VoyageData.isFiniteNumber(oldValue.Expiry) and now > oldValue.Expiry then
			rejectionReason = "This voyage has expired."
			return nil
		end
		local expected = VoyageData.copyNumberList(oldValue.ExpectedUserIds)
		if table.find(expected, userId) == nil then
			rejectionReason = "You are not booked on this voyage."
			return nil
		end
		local arrived = VoyageData.copyNumberList(oldValue.ArrivedUserIds)
		if table.find(arrived, userId) == nil then
			table.insert(arrived, userId)
		end
		local updated = VoyageData.copyTable(oldValue)
		updated.ArrivedUserIds = arrived
		updated.State = "Active"
		updated.LastHeartbeat = now
		updated.Expiry = now + Config.VoyageSessionTTLSeconds
		return updated, oldSortKey or updated.CreatedAt or now
	end

	local ok, updated, _, err = VoyageData.updateAsync(
		sessions,
		parsed.sessionId,
		transform,
		Config.VoyageSessionTTLSeconds,
		Config.MemoryStoreMaxAttempts,
		Config.MemoryStoreBackoffBaseSeconds
	)
	if not ok then
		warn("[VoyageGameValidator] voyage session update failed: " .. tostring(err))
		setLastError("Voyage session verification failed: " .. tostring(err))
		rejectArrival(player, "Could not verify your voyage — try again.")
		return
	end
	if updated == nil then
		rejectArrival(player, rejectionReason or "This voyage is no longer available.")
		return
	end

	acceptPlayer(player, "Multiplayer", parsed.sessionId)
end

-- ---------------------------------------------------------------------------
-- Arrival validation
-- ---------------------------------------------------------------------------

local function validateArrival(player: any, joinData: any, parsed: any): ()
	if parsed == nil then
		rejectArrival(player, "Your voyage papers are missing. Returning to the harbor.")
		return
	end
	if parsed.mode == "Solo" then
		validateSoloArrival(player, joinData, parsed)
	elseif parsed.mode == "Multiplayer" then
		validateMultiplayerArrival(player, joinData, parsed)
	else
		-- MultiplayerLobby arrivals belong to VoyageLobbyServer.
		rejectArrival(player, "Your voyage papers are invalid. Returning to the harbor.")
	end
end

-- ---------------------------------------------------------------------------
-- Player lifecycle
-- ---------------------------------------------------------------------------

local function onPlayerAdded(player: any): ()
	if accepted[player]or returner:Has(player)then return end
	local joinData = VoyageData.getJoinData(player)
	local teleportData = if joinData ~= nil then joinData.TeleportData else nil
	local parsed = VoyageData.parseTeleportData(teleportData)
	local arrivalMode: string? = nil
	if parsed ~= nil then
		if parsed.mode == "Solo" or parsed.mode == "Multiplayer" then
			arrivalMode = "Game"
		elseif parsed.mode == "MultiplayerLobby" then
			arrivalMode = "Lobby"
		end
	end
	if not modeLocked then
		modeLocked = true
		runtimeMode = arrivalMode or "Menu"
	end
	if runtimeMode ~= "Game" then
		return
	end
	Workspace:SetAttribute("VoyageRuntimeMode", "Game")
	validateArrival(player, joinData, parsed)
end

local function onPlayerRemoving(player: any): ()
	accepted[player] = nil
	returner:Remove(player)
end

Players.PlayerAdded:Connect(onPlayerAdded)
Players.PlayerRemoving:Connect(onPlayerRemoving)
for _, existingPlayer in ipairs(Players:GetPlayers()) do
	task.spawn(onPlayerAdded, existingPlayer)
end

print(string.format(
	"[VoyageGameValidator] ready (placeId=%d mode=%s menuPlace=%d lobbyPlace=%d gamePlace=%d)",
	game.PlaceId,
	tostring(VoyageData.defaultModeForPlace(game.PlaceId) or "fallback"),
	Config.MenuPlaceId,
	Config.LobbyPlaceId,
	Config.GamePlaceId
))
