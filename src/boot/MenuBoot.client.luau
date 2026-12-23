--!nonstrict
-- ReplicatedFirst boot loader for the TEMPEST TIDE loading/title experience.
-- Replaces Roblox's default loading screen with the parchment close-up, preloads
-- only essential menu artwork + menu audio, then hands off to the 3D board.

local ReplicatedFirst = game:GetService("ReplicatedFirst")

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

-- Audio streams are started by MenuAudio as soon as the loading screen appears;
-- keep the boot preload list to essential images so it cannot stall on audio.
MenuBootLoader.start({
	assets = MenuAssets.menu or {},
	imageKeys = {
		"menu_closeup_bg",
		"menu_vignette",
		"menu_logo",
		"menu_emblem",
	},
		maxWait = 25,
		preloadTimeout = 12,
		minDisplayTime = 1.0,
		overlayBranding = false,
		})
