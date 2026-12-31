--!nonstrict
--[[
	VoyageGameValidator accepts players only into an actual developer-reserved
	game destination. JoinData is a routing hint, never proof. Both Solo and
	Multiplayer use the mandatory exact server-owned session ledger atomically,
	checking destination, place, session/crew, roster, state and freshness.
	Only a verified arrival can commit the runtime role and individual admission.
	An invalid first arrival is returned without choosing the server's role.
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

local accepted: { [any]: { mode: string, sessionId: string, userId: number } } = {}
local validating: { [any]: boolean } = {}
local acceptedSession: string? = nil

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
 if returner:Has(player)then returner:Failure(player,placeId,options,tostring(errorMessage))end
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
     if type(old)~="table"or old.GameServerId~=game.PrivateServerId or old.SessionId~=sid or old.Mode~="Multiplayer"or old.State~="Active"or old.PlaceId~=Config.GamePlaceId then return nil end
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
 if returner:Has(player)then returner:Retry(player)end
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
	if player.Parent==nil or not validating[player] then return end
	local current=Workspace:GetAttribute("VoyageRuntimeMode")
	if current~=nil and current~="Game"then rejectArrival(player,"This is not your voyage server.");return end
	if acceptedSession~=nil and acceptedSession~=sessionId then rejectArrival(player,"This voyage is already underway.");return end
	acceptedSession=sessionId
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

local function validateSessionArrival(player: any, joinData: any, parsed: any): ()
	local mode=parsed.mode
	local solo=mode=="Solo"
	if not VoyageData.isReservedServer()or game.PlaceId~=Config.GamePlaceId
		or (not isAllowedSource(joinData,Config.MenuPlaceId) and (solo or not isAllowedSource(joinData,Config.LobbyPlaceId))) then
		rejectArrival(player,"This voyage cannot be joined from here.")
		return
	end
	local sessions=getSessionsMap()
	if not sessions then rejectArrival(player,"Could not verify your voyage — returning to the harbor.");return end
	local userId=player.UserId
	local ttl=if solo then Config.SoloSessionTTLSeconds else Config.VoyageSessionTTLSeconds
	local failureReason=nil
	local function transform(old,sortKey)
		failureReason=nil
		local now=Workspace:GetServerTimeNow()
		local role=Workspace:GetAttribute("VoyageRuntimeMode")
		if not validating[player]or player.Parent==nil or (role~=nil and role~="Game")
			or (acceptedSession~=nil and acceptedSession~=parsed.sessionId)or type(old)~="table"or old.SessionId~=parsed.sessionId or old.Mode~=mode
			or old.GameServerId~=game.PrivateServerId or old.PlaceId~=game.PlaceId
			or (not solo and old.LobbyId~=parsed.lobbyId)
			or (old.State~="Launching" and old.State~="Active")
			or not VoyageData.isFiniteNumber(old.Expiry)or not VoyageData.isFresh(old,now,ttl) then
			failureReason="This voyage is no longer available.";return nil
		end
		local expected=VoyageData.copyNumberList(old.ExpectedUserIds)
		local arrived=VoyageData.copyNumberList(old.ArrivedUserIds)
		if not table.find(expected,userId) or (solo and (#expected~=1 or old.HostUserId~=userId or (#arrived>0 and (#arrived~=1 or arrived[1]~=userId)))) then
			failureReason="You are not booked on this voyage.";return nil
		end
		if not table.find(arrived,userId) then table.insert(arrived,userId) end
		local nextRecord=VoyageData.copyTable(old)
		nextRecord.ArrivedUserIds=arrived;nextRecord.State="Active"
		nextRecord.LastHeartbeat=now;nextRecord.Expiry=now+ttl
		return nextRecord,sortKey or old.CreatedAt or now
	end
	local ok,updated,_,err=VoyageData.updateAsync(sessions,parsed.sessionId,transform,ttl,Config.MemoryStoreMaxAttempts,Config.MemoryStoreBackoffBaseSeconds)
	if not validating[player]or player.Parent==nil then return end
	if not ok or updated==nil then
		if not ok then warn("[VoyageGameValidator] session verification failed: "..tostring(err))end
		rejectArrival(player,failureReason or "Could not verify your voyage — try again.")
		return
	end
	acceptPlayer(player,mode,parsed.sessionId)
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
		validateSessionArrival(player, joinData, parsed)
	elseif parsed.mode == "Multiplayer" then
		validateSessionArrival(player, joinData, parsed)
	else
		-- MultiplayerLobby arrivals belong to VoyageLobbyServer.
		rejectArrival(player, "Your voyage papers are invalid. Returning to the harbor.")
	end
end

-- ---------------------------------------------------------------------------
-- Player lifecycle
-- ---------------------------------------------------------------------------

local function onPlayerAdded(player: any): ()
	if not VoyageData.isReservedServer() or game.PlaceId~=Config.GamePlaceId or accepted[player] or validating[player] or returner:Has(player) then return end
	local joinData=VoyageData.getJoinData(player)
	local parsed=VoyageData.parseTeleportData(if joinData then joinData.TeleportData else nil)
	-- Lobby arrival owns its own validation. Missing/invalid arrival is
	-- rejected here; neither path may lock the server before a ledger proof.
	if parsed and parsed.mode=="MultiplayerLobby" then return end
	validating[player]=true
	validateArrival(player,joinData,parsed)
	validating[player]=nil
end

local function onPlayerRemoving(player: any): ()
	accepted[player] = nil
	validating[player]=nil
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
