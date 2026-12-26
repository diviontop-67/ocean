--!nonstrict
--[[
	VoyageConfig - TEMPEST TIDE multiplayer / solo voyage configuration.

	Place IDs:
	  * Legacy defaults below are the production-safe single-place fallback: Menu, Lobby and
	    Game all use the current place so reserved-server routing still works end to end
	    through unique TeleportOptions.ReservedServerId GUIDs. Replicate `VoyageMenuServer`,
	    `VoyageLobbyServer`, `VoyageGameValidator` and `ReplicatedStorage.VoyageShared` to
	    the dedicated places before switching the IDs.
	  * Explicit SubmarineV12 uses its current place for menu/lobby/game and
    its own per-place MemoryStore namespace, never the legacy IDs.
  * Legacy dedicated-place production setup: create two places in universe 10791409101
	    ("Tempest Tide - Voyage Lobby", "Tempest Tide - Voyage Game"), publish them with
	    the same server scripts + VoyageShared modules, then replace LobbyPlaceId and
	    GamePlaceId below. MenuPlaceId stays the title/menu place (98704929584390).

	Do not edit MenuUI/MenuTheme for this: the voyage UI reads remote names and
	Workspace/Player attributes defined in docs/VOYAGE_UPGRADE_CONTRACT.md.
]]

local VoyageConfig = {}

-- Authored legacy IDs remain unchanged. For explicit V1.2, the private
-- development experience is a same-place runtime; never inherit Ocean's
-- production teleport destination or legacy cross-server directory.
local LEGACY_PLACE = 98704929584390
local LEGACY_UNIVERSE = 10791409101
local function safeId(value)
	return if type(value)=="number" and value==math.floor(value) and value>=0 and value<=9007199254740991 then value else 0
end
function VoyageConfig.ResolveRouting(experience, currentPlaceId, currentUniverseId)
	local v12 = experience=="SubmarineV12"
	local place = if v12 then safeId(currentPlaceId) else LEGACY_PLACE
	local universe = if v12 then safeId(currentUniverseId) else LEGACY_UNIVERSE
	local suffix = if v12 then "_v12_"..string.format("%.0f",place) else "_v1"
	return {
		IsV12=v12, UniverseId=universe, MenuPlaceId=place, LobbyPlaceId=place, GamePlaceId=place,
		MaxCrew=if v12 then 6 else 4,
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
})

return VoyageConfig
