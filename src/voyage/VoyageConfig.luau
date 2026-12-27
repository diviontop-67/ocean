--!nonstrict
--[[
    Tempest Tide V1.2 private current-place routing. This branch no longer
    deploys the old sailing game. Never inherit its destination or store
    directory, even when the mode flag is missing or malformed.
]]
local VoyageConfig = {}
local PROTECTED_PLACE = 98704929584390
local PROTECTED_UNIVERSE = 10791409101
local function safeId(value)
    return if type(value)=="number" and value==math.floor(value) and value>=0 and value<=9007199254740991 then value else nil
end
function VoyageConfig.ResolveRouting(experience,currentPlaceId,currentUniverseId)
    local requested=experience=="SubmarineV12"
    local p,u=safeId(currentPlaceId),safeId(currentUniverseId)
    local allowed=requested and p~=nil and u~=nil and ((p==0 and u==0)or(p>0 and u>0))
        and p~=PROTECTED_PLACE and u~=PROTECTED_UNIVERSE
    local place=if allowed then p else 0
    local universe=if allowed then u else 0
    local suffix=if allowed then "_v12_"..string.format("%.0f",place) else "_v12_disabled"
    return {
        IsV12=requested,RoutingAllowed=allowed,UniverseId=universe,
        MenuPlaceId=place,LobbyPlaceId=place,GamePlaceId=place,MaxCrew=6,
        LobbyDirectoryStoreName="TempestTide_LobbyDirectory"..suffix,
        VoyageSessionsStoreName="TempestTide_VoyageSessions"..suffix,
    }
end
local mode, placeId, universeId
if game then
	local ok,value=pcall(function()return game:GetService("Workspace"):GetAttribute("TT_GameplayExperience")end)
	if ok then mode=value end
	local idsOk,p,u=pcall(function()return game.PlaceId,game.GameId end)
	if idsOk then placeId=p;universeId=u end
end
local routing=VoyageConfig.ResolveRouting(mode,placeId,universeId)
for key,value in pairs(routing)do VoyageConfig[key]=value end

-- Crew limits ----------------------------------------------------------------
VoyageConfig.MinCrew = 1
VoyageConfig.DefaultCapacity = VoyageConfig.MaxCrew

-- Timers ---------------------------------------------------------------------
VoyageConfig.LaunchCountdownSeconds = 5
VoyageConfig.LobbyBrowserRefreshSeconds = 2
VoyageConfig.InviteTimeoutSeconds = 6
VoyageConfig.LobbyHeartbeatSeconds = 12
VoyageConfig.LobbyDirectoryTTLSeconds = 75
-- Per-seat deadline, independent of the room's renewable heartbeat.
VoyageConfig.LobbyReservationTTLSeconds = 60
VoyageConfig.VoyageSessionTTLSeconds = 180
VoyageConfig.SoloSessionTTLSeconds = 120
VoyageConfig.CountdownAttributeIntervalSeconds = 0.5

-- Rate limits ----------------------------------------------------------------
VoyageConfig.MaxCreateRequestsPerMinute = 3
VoyageConfig.MaxJoinRequestsPerSecond = 1
VoyageConfig.CreateRateWindowSeconds = 60
VoyageConfig.GeneralRequestCooldownSeconds = 0.25

-- Behaviour ------------------------------------------------------------------
VoyageConfig.AutoStartWhenFull = false

-- States / visibility --------------------------------------------------------
VoyageConfig.States = table.freeze({
	Open = "Open",
	Countdown = "Countdown",
	Launching = "Launching",
	Closed = "Closed",
})

VoyageConfig.Visibilities = table.freeze({
	Public = "Public",
	InviteOnly = "InviteOnly",
})

-- MemoryStore ----------------------------------------------------------------
VoyageConfig.LobbyListMaxResults = 50
VoyageConfig.MemoryStoreMaxAttempts = 3
VoyageConfig.MemoryStoreBackoffBaseSeconds = 0.25
VoyageConfig.MemoryStoreBackoffMaxSeconds = 4

-- Teleports ------------------------------------------------------------------
VoyageConfig.LaunchMaxAutoRetries = 2
VoyageConfig.LaunchBackoffBaseSeconds = 1
VoyageConfig.LaunchWatchdogSeconds = 8
VoyageConfig.TeleportInitRetryDelaySeconds = 2
VoyageConfig.ReturnMaxAttempts = 3
VoyageConfig.ReturnWatchdogSeconds = 8

-- Payload validation / sanitisation -----------------------------------------
VoyageConfig.MaxLobbyIdLength = 64
VoyageConfig.MaxSessionIdLength = 64
VoyageConfig.MaxInviteIdLength = 64
VoyageConfig.MaxMessageLength = 160
VoyageConfig.MaxDisplayNameLength = 50
VoyageConfig.InviteCodeLength = 6
VoyageConfig.InviteCodeAlphabet = "ABCDEFGHJKLMNPQRSTUVWXYZ23456789"

-- Remote names (must match docs/VOYAGE_UPGRADE_CONTRACT.md) -----------------
VoyageConfig.RemoteFolderName = "VoyageRemotes"
VoyageConfig.ClientToServerRemotes = table.freeze({
	"RequestSoloVoyage",
	"RequestLobbyList",
	"CreateLobby",
	"JoinLobby",
	"LeaveLobby",
	"StartCountdown",
	"CancelCountdown",
	"SetLobbyVisibility",
	"InvitePlayer",
	"RespondInvite",
	"KickPlayer",
	"RequestInviteList",
	"RetryReturn",
})
VoyageConfig.ServerToClientRemotes = table.freeze({
	"LobbyList",
	"LobbyState",
	"CountdownStarted",
	"VoyageError",
	"VoyagePreparing",
	"InvitePlayerList",
	"LobbyInvite",
	"InviteResult",
	"LobbyExited",
	"ReturnState",
})

return VoyageConfig
