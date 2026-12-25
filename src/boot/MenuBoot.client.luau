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

-- Collect the user-supplied Tripo title pier/hut/ship/lighthouse/frame meshes
-- + their optimized PBR maps (and Lighting/Sky content) so the title never
-- flashes untextured MeshParts after the boot overlay fades. buildPreloadList
-- deduplicates these against templates=true / lighting=true.
local bootPreloadList: { any } = {}
if type(MenuBootLoader.collectTemplateContent) == "function" then
	pcall(function()
		MenuBootLoader.collectTemplateContent(bootPreloadList)
	end)
end
if type(MenuBootLoader.collectLightingContent) == "function" then
	pcall(function()
		MenuBootLoader.collectLightingContent(bootPreloadList)
	end)
end

-- Audio streams are started by MenuAudio as soon as the loading screen appears;
-- keep the boot preload list to images, meshes, Sky/Lighting content.
MenuBootLoader.start({
	assets = MenuAssets.menu or {},
	-- All MenuAssets.menu images are preloaded (no narrow imageKeys subset).
	templates = true,
	lighting = true,
	preloadList = bootPreloadList,
	variant = variant,
	arrivalMode = arrivalMode,
	routeText = routeText,
	maxWait = 150,
	preloadTimeout = 90,
	minDisplayTime = 1.0,
	overlayBranding = false,
})
