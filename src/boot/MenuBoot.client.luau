--!nonstrict
-- ReplicatedFirst boot loader for the TEMPEST TIDE loading/title experience.
-- Replaces Roblox's default loading screen with the parchment close-up (menu
-- place) or the blue-only loading variant (reserved Lobby/Game arrival),
-- preloads all menu art + template meshes/PBR maps + Lighting/Sky content,
-- then hands off to the 3D board or the gameplay arrival gate.

local Players = game:GetService("Players")
local ReplicatedFirst = game:GetService("ReplicatedFirst")
local Workspace = game:GetService("Workspace")

local player = Players.LocalPlayer

local menuFolder = ReplicatedFirst:WaitForChild("Menu", 30)
if menuFolder == nil then
	return
end
local okAssets, MenuAssets = pcall(function()
	return require(menuFolder:WaitForChild("MenuAssets", 10))
end)
local okLoader, MenuBootLoader = pcall(function()
	return require(menuFolder:WaitForChild("MenuBootLoader", 10))
end)
if not okAssets or type(MenuAssets) ~= "table" or not okLoader or type(MenuBootLoader) ~= "table" then
	warn("[MenuBoot] menu boot modules unavailable")
	return
end

-- Early arrival detection: reserved Solo/Multiplayer Game or MultiplayerLobby
-- arrival must show the blue-only loading variant (no map/cartography art).
local function detectArrivalMode(): string?
	-- A V1.2 destination's individual admission is authoritative, not
	-- TeleportData, a shared runtime role or an early display hint.
	if Workspace:GetAttribute("TT_GameplayExperience")=="SubmarineV12"then
		if player and player:GetAttribute("VoyageError")==nil then
			local mode=player:GetAttribute("VoyageMode")
			if mode=="Game"or mode=="Lobby"then return mode end
		end
		return nil
	end
	if type(MenuBootLoader.detectArrivalMode) == "function" then
		local ok, mode = pcall(MenuBootLoader.detectArrivalMode)
		if ok and (mode == "Game" or mode == "Lobby") then
			return mode
		end
	end
	local mode: string? = nil
	pcall(function()
		if type(player.GetJoinData) == "function" then
			local joinData = player:GetJoinData()
			if type(joinData) == "table" and type(joinData.TeleportData) == "table" then
				local tdMode = joinData.TeleportData.mode
				if tdMode == "Solo" or tdMode == "Multiplayer" then
					mode = "Game"
				elseif tdMode == "MultiplayerLobby" or tdMode == "Lobby" then
					mode = "Lobby"
				end
			end
		end
	end)
	if mode ~= nil then
		return mode
	end
	pcall(function()
		local wsMode = Workspace:GetAttribute("VoyageRuntimeMode") or Workspace:GetAttribute("VoyageMode")
		local playerMode = player:GetAttribute("VoyageMode")
		if wsMode == "Game" or playerMode == "Game" then
			mode = "Game"
		elseif wsMode == "Lobby" or playerMode == "Lobby" then
			mode = "Lobby"
		end
	end)
	return mode
end

local arrivalMode = detectArrivalMode()
local skipTitlePreload=arrivalMode=="Game"and Workspace:GetAttribute("TT_GameplayExperience")=="SubmarineV12"
-- User request: every loading screen (including title placement) uses the
-- blue background-only variant with the HUD elements, never the parchment map
-- close-up artwork.
local variant = "blue"
local routeText: string? = nil
if arrivalMode == "Game" then
	routeText = "PREPARING THE VOYAGE"
elseif arrivalMode == "Lobby" then
	routeText = "ENTERING THE CREW LOBBY"
end

-- Title/lobby arrivals walk the four active title templates and Lighting
-- once; confirmed gameplay does not collect title art.
-- Audio streams are started by MenuAudio as soon as the loading screen appears;
-- keep the boot preload list to images, meshes, Sky/Lighting content.
MenuBootLoader.start({
	assets = MenuAssets.menu or {},
	-- Preserve the complete title list on title/lobby paths. For a confirmed
	-- V1.2 Game arrival only the blue overlay owns presentation; the game
	-- gate collects its actual runtime content once admitted.
	imageKeys = if skipTitlePreload then {} else nil,
	templates = not skipTitlePreload,
	lighting = not skipTitlePreload,
	variant = variant,
	arrivalMode = arrivalMode,
	routeText = routeText,
	maxWait = 150,
	preloadTimeout = 90,
	minDisplayTime = 1.0,
	overlayBranding = false,
})
