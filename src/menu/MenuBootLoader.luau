--!nonstrict
--[[
	MenuBootLoader - TEMPEST TIDE Stage 1 loading screen (2D parchment close-up).

	Called from a tiny ReplicatedFirst LocalScript so the custom screen replaces
	Roblox's default loading screen as early as possible:

		-- ReplicatedFirst/MenuBoot.client.lua
		local ReplicatedFirst = game:GetService("ReplicatedFirst")
		local menuFolder = ReplicatedFirst:WaitForChild("Menu") -- holds MenuTheme + MenuBootLoader
		local MenuBootLoader = require(menuFolder:WaitForChild("MenuBootLoader"))
		MenuBootLoader.start({
			assets = { menu_logo = "...", menu_closeup_bg = "...", ... }, -- semantic manifest IDs
			audio = { ... },                                            -- optional menu audio IDs/Sounds
		})

	BootScreen is built at runtime under PlayerGui (nothing is pre-authored in Studio):
		BootScreen (ScreenGui, DisplayOrder 1000)
		├── BootRoot (CanvasGroup; or Frame fallback)
		│   ├── FullScreenBackground   Midnight full-bleed
		│   ├── ParchmentCloseup       menu_closeup_bg (or parchment-colour fallback)
		│   ├── Vignette               menu_vignette (or Midnight gradient fallback)
		│   ├── BootContent            aligned to the parchment board region
		│   │   ├── SmallGameEmblem    menu_emblem (or drawn compass)
		│   │   ├── GameTitleLogo      menu_logo (or Garamond "TEMPEST TIDE")
		│   │   ├── Tagline            "A Stormbound Voyage"
		│   │   ├── RouteTrack
		│   │   │   ├── RouteLine           menu_route_line (or thin line)
		│   │   │   ├── LoadingProgress     track
		│   │   │   │   └── Fill            gold progress segment
		│   │   │   ├── CompassMarker       menu_compass_marker (or drawn bead) travels the route
		│   │   │   └── LoadingSeal         menu_loading_seal (optional)
		│   │   ├── StatusText         cycles the four boot lines, then "The harbor is ready…"
		│   │   └── PercentText        honest processed-asset percentage
		│   └── SkipButton             subtle; bypasses the optional preload wait ONLY
		└── (ReplicatedFirst.HandoffSignals: MenuSceneReady, MainMenuVisible)

	Flow (bounded, never traps the player):
	  1. Build + parent BootScreen, then call ReplicatedFirst:RemoveDefaultLoadingScreen().
	  2. Preload ONLY the essential list (boot/menu images + menu audio) one by one,
	     counting each finished item honestly. Skip or preloadTimeout bypasses the rest.
	  3. Wait for game:IsLoaded() (bounded).
	  4. Fire HandoffSignals.MenuSceneReady so the main-menu controller prepares the
	     3D scene behind this overlay.
	  5. Wait for HandoffSignals.MainMenuVisible (or maxWait, default 12 s total).
	  6. fadeOut(0.35) -> destroy(). If the menu never reports in, it still fades safely.

	Public API (module):
	  MenuBootLoader.start(options?) -> controller
	  MenuBootLoader.getBootGui() -> ScreenGui?
	  MenuBootLoader.fadeOut(duration?, destroyAfter?)  (default 0.35, true)
	  MenuBootLoader.destroy()
	  MenuBootLoader.buildPreloadList(assets, options) -> array
	Controller: getBootGui(), fadeOut(), destroy(), getStats(), getLayout(),
	            gui, _destroyed (internal flags prefixed with _)
]]

local ContentProvider = game:GetService("ContentProvider")
local Players = game:GetService("Players")
local ReplicatedFirst = game:GetService("ReplicatedFirst")
local TweenService = game:GetService("TweenService")
local Workspace = game:GetService("Workspace")

local player = Players.LocalPlayer
local playerGui = player:WaitForChild("PlayerGui")

-- ---------------------------------------------------------------------------
-- Theme resolution (MenuTheme must be co-located with this module)
-- ---------------------------------------------------------------------------

local function loadTheme(): any
	local ok, result = pcall(function()
		local parent = script.Parent
		if parent then
			local sibling = parent:FindFirstChild("MenuTheme")
			if sibling and sibling:IsA("ModuleScript") then
				return require(sibling)
			end
		end
		local rs = game:GetService("ReplicatedStorage")
		local found = rs:FindFirstChild("MenuTheme", true)
		if found and found:IsA("ModuleScript") then
			return require(found)
		end
		return nil
	end)
	if ok and type(result) == "table" then
		return result
	end
	return nil
end

-- Compact defensive fallback used only if MenuTheme is missing/misplaced, so the
-- boot screen still replaces the default loader instead of erroring.
local function createFallbackTheme(): any
	local hex = {
		Midnight = "#071A20",
		DeepTeal = "#102B31",
		DarkWood = "#241B18",
		SecondaryWood = "#493329",
		ParchmentShadow = "#8F7C5B",
		ParchmentBase = "#D8C8A4",
		ParchmentHighlight = "#E7D9B9",
		MainInk = "#29221B",
		MutedInk = "#5B4C38",
		AgedGold = "#9A702F",
		LightAntiqueGold = "#D6B36C",
		WarmAmber = "#C8783E",
		CoolMoonTeal = "#668B95",
	}
	local palette = {}
	for name, value in pairs(hex) do
		local clean = string.gsub(value, "#", "")
		palette[name] = Color3.fromRGB(
			tonumber(string.sub(clean, 1, 2), 16) or 0,
			tonumber(string.sub(clean, 3, 4), 16) or 0,
			tonumber(string.sub(clean, 5, 6), 16) or 0
		)
	end
	local fallbackFont
	pcall(function()
		fallbackFont = Enum.Font.Garamond
	end)
	if fallbackFont == nil then
		pcall(function()
			fallbackFont = Enum.Font.Bodoni
		end)
	end
	local sizes = {
		bootStatus = { desktop = 19, compact = 16, portrait = 18 },
		bootTagline = { desktop = 14, compact = 12, portrait = 13 },
		bootPercent = { desktop = 12, compact = 11, portrait = 12 },
	}
	local signalNames = { SceneReady = "MenuSceneReady", MainMenuVisible = "MainMenuVisible" }
	local folderName = "HandoffSignals"
	local imageKeys = {
		"menu_logo",
		"menu_emblem",
		"menu_parchment_base",
		"menu_cartography",
		"menu_route_line",
		"menu_compass_marker",
		"menu_loading_seal",
		"menu_button_divider",
		"menu_button_selection",
		"menu_frame_ornament",
		"menu_closeup_bg",
		"menu_vignette",
	}

	local function ensureHandoffSignals(parent: Instance?): Folder
		local host = parent or ReplicatedFirst
		local folder = host:FindFirstChild(folderName)
		if folder == nil then
			folder = Instance.new("Folder")
			folder.Name = folderName
			folder.Parent = host
		end
		for _, eventName in ipairs({ signalNames.SceneReady, signalNames.MainMenuVisible }) do
			if folder:FindFirstChild(eventName) == nil then
				local event = Instance.new("BindableEvent")
				event.Name = eventName
				event.Parent = folder
			end
		end
		return folder :: Folder
	end

	return {
		Palette = palette,
		Hex = hex,
		HandoffFolderName = folderName,
		HandoffSignals = signalNames,
		BootImageKeys = imageKeys,
		BootStatusLines = { "Charting the waters…", "Preparing the harbor…", "Raising the sails…", "Loading the voyage…" },
		BootReadyText = "The harbor is ready…",
		BootSkipText = "Skip",
		BootLogoFallback = "TEMPEST TIDE",
		BootTagline = "A Stormbound Voyage",
		applyFont = function(instance: any, textSize: number?): any
			if textSize ~= nil then
				pcall(function()
					instance.TextSize = textSize
				end)
			end
			if fallbackFont ~= nil then
				pcall(function()
					instance.Font = fallbackFont
				end)
			end
			return instance
		end,
		applyImage = function(object: any, uri: string?): boolean
			if uri == nil or uri == "" then
				return false
			end
			local ok = pcall(function()
				object.Image = uri
			end)
			return ok
		end,
		fontSize = function(token: string, mode: string?): number
			local entry = sizes[token]
			if entry == nil then
				return 14
			end
			return entry[mode or "desktop"] or entry.desktop or 14
		end,
		resolveAssets = function(overrides: any): { [string]: string? }
			local result = {}
			local tableOverrides = if type(overrides) == "table" then overrides else {}
			for _, key in ipairs(imageKeys) do
				local raw = tableOverrides[key]
				if type(raw) == "number" and raw > 0 then
					result[key] = "rbxassetid://" .. tostring(math.floor(raw))
				elseif type(raw) == "string" and raw ~= "" then
					result[key] = if string.match(raw, "^%d+$") then ("rbxassetid://" .. raw) else raw
				else
					result[key] = nil
				end
			end
			return result
		end,
		computeBoardLayout = function(viewportSize: Vector2): any
			local w = math.max(viewportSize.X, 1)
			local h = math.max(viewportSize.Y, 1)
			local portrait = h > w * 1.08 or w < 520
			local compact = (not portrait) and (w < 1000 or h < 600)
			local aspect = if portrait then 0.66 else 1.46
			local wpx
			if portrait then
				wpx = math.min(0.94 * w, 0.86 * h * aspect)
			elseif compact then
				wpx = math.min(0.72 * w, 0.86 * h * aspect)
			else
				wpx = math.max(0.56 * w, math.min(0.66 * w, 0.76 * h * aspect))
			end
			local hpx = wpx / aspect
			return {
				mode = if portrait then "portrait" elseif compact then "compact" else "desktop",
				portrait = portrait,
				widthPx = wpx,
				heightPx = hpx,
				widthScale = wpx / w,
				heightScale = hpx / h,
				aspect = aspect,
			}
		end,
		ensureHandoffSignals = ensureHandoffSignals,
		getHandoffSignal = function(name: string, createIfMissing: boolean?): BindableEvent?
			local folder = ReplicatedFirst:FindFirstChild(folderName)
			if folder == nil then
				if createIfMissing == false then
					return nil
				end
				folder = ensureHandoffSignals()
			end
			local event = folder:FindFirstChild(name)
			if event == nil then
				if createIfMissing == false then
					return nil
				end
				ensureHandoffSignals()
				event = folder:FindFirstChild(name)
			end
			return if event and event:IsA("BindableEvent") then event else nil
		end,
	}
end

local Theme = loadTheme()
local USING_FALLBACK_THEME = Theme == nil
if USING_FALLBACK_THEME then
	Theme = createFallbackTheme()
	warn("[MenuBootLoader] MenuTheme not found next to MenuBootLoader; using built-in fallback palette.")
end

-- ---------------------------------------------------------------------------
-- Module constants & state
-- ---------------------------------------------------------------------------

local MenuBootLoader = {}

MenuBootLoader.MaxWait = 12 -- absolute cap (s) before handoff fade even without MainMenuVisible
MenuBootLoader.PreloadTimeout = 6 -- cap (s) on optional essential preload
MenuBootLoader.MinDisplayTime = 0.8 -- avoid a 1-frame flash on fast joins
MenuBootLoader.FadeDuration = 0.35
MenuBootLoader.SignalNames = { SceneReady = "MenuSceneReady", MainMenuVisible = "MainMenuVisible" }

local active: any = nil

local function clamp(value: number, lo: number, hi: number): number
	return math.max(lo, math.min(hi, value))
end

local function create(className: string, props: { [string]: any }?, parent: Instance?): any
	local instance = Instance.new(className)
	if props ~= nil then
		for key, value in pairs(props) do
			instance[key] = value
		end
	end
	if parent ~= nil then
		instance.Parent = parent
	end
	return instance
end

local function getViewport(ctrl: any): Vector2
	if ctrl.gui ~= nil then
		local absSize = ctrl.gui.AbsoluteSize
		if absSize.X > 1 and absSize.Y > 1 then
			return absSize
		end
	end
	local cam = Workspace.CurrentCamera
	if cam ~= nil and cam.ViewportSize.X > 1 then
		return cam.ViewportSize
	end
	return Vector2.new(1280, 720)
end

-- ---------------------------------------------------------------------------
-- Preload list (essential assets only, deduplicated)
-- ---------------------------------------------------------------------------

function MenuBootLoader.buildPreloadList(assets: any, options: any?): { any }
	local opts = if type(options) == "table" then options else {}
	local list: { any } = {}
	local seen: { [string]: boolean } = {}

	local function add(value: any)
		if value == nil then
			return
		end
		local key: string
		local normalized = value
		if typeof(value) == "Instance" then
			key = value:GetFullName()
		elseif typeof(value) == "number" then
			if value <= 0 then
				return
			end
			normalized = "rbxassetid://" .. tostring(math.floor(value))
			key = normalized
		elseif typeof(value) == "string" then
			if value == "" then
				return
			end
			key = value
		else
			return
		end
		if seen[key] then
			return
		end
		seen[key] = true
		list[#list + 1] = normalized
	end

	-- Essential UI image keys (only those that resolved to a real ID).
	local keys = opts.imageKeys or Theme.BootImageKeys or {}
	for _, key in ipairs(keys) do
		add(assets[key])
	end

	-- Menu audio: array or semantic->id map (e.g. MenuAudio assets).
	if type(opts.audio) == "table" then
		for _, value in pairs(opts.audio) do
			add(value)
		end
	end

	-- Explicit extra preloads (strings, numbers or Instances).
	if type(opts.preloadList) == "table" then
		for _, value in ipairs(opts.preloadList) do
			add(value)
		end
	end

	return list
end

-- ---------------------------------------------------------------------------
-- BootScreen construction
-- ---------------------------------------------------------------------------

local function buildScreen(ctrl: any, theme: any, assets: any, opts: any): ScreenGui
	local palette = theme.Palette

	local gui = create("ScreenGui", {
		Name = "BootScreen",
		ResetOnSpawn = false,
		DisplayOrder = 1000,
		ZIndexBehavior = Enum.ZIndexBehavior.Sibling,
		IgnoreGuiInset = true,
		Enabled = true,
	})
	pcall(function()
		gui.ScreenInsets = Enum.ScreenInsets.None
	end)

	local root: Instance
	local okCanvas, canvas = pcall(function()
		local cg = Instance.new("CanvasGroup")
		cg.Name = "BootRoot"
		cg.BackgroundTransparency = 1
		cg.BorderSizePixel = 0
		cg.Size = UDim2.fromScale(1, 1)
		cg.GroupTransparency = 0
		return cg
	end)
	if okCanvas and canvas ~= nil then
		root = canvas
		ctrl._rootIsCanvas = true
	else
		root = create("Frame", {
			Name = "BootRoot",
			Size = UDim2.fromScale(1, 1),
			BackgroundTransparency = 1,
			BorderSizePixel = 0,
		})
		ctrl._rootIsCanvas = false
	end
	root.Parent = gui
	ctrl.root = root

	-- 1. Full-bleed midnight background -------------------------------------
	create("Frame", {
		Name = "FullScreenBackground",
		Size = UDim2.fromScale(1, 1),
		BackgroundColor3 = palette.Midnight,
		BackgroundTransparency = 0,
		BorderSizePixel = 0,
		ZIndex = 1,
	}, root)

	-- 2. Loading close-up artwork (or parchment-colour fallback) -------------
	local closeupUri = assets.menu_closeup_bg
	local closeup = create("ImageLabel", {
		Name = "ParchmentCloseup",
		Size = UDim2.fromScale(1, 1),
		BackgroundColor3 = if closeupUri then palette.DeepTeal else palette.ParchmentBase,
		BackgroundTransparency = if closeupUri then 1 else 0,
		BorderSizePixel = 0,
		ScaleType = Enum.ScaleType.Crop,
		Image = "",
		ImageTransparency = 0,
		ZIndex = 2,
	}, root)
	if closeupUri then
		theme.applyImage(closeup, closeupUri)
	else
		-- Fallback: parchment-colour field, dimmed with Midnight (palette only).
		create("Frame", {
			Name = "FallbackShade",
			Size = UDim2.fromScale(1, 1),
			BackgroundColor3 = palette.Midnight,
			BackgroundTransparency = 0.42,
			BorderSizePixel = 0,
			ZIndex = 1,
		}, closeup)
		local cartoUri = assets.menu_cartography
		if cartoUri then
			local carto = create("ImageLabel", {
				Name = "FallbackCartography",
				AnchorPoint = Vector2.new(0.5, 0.5),
				Position = UDim2.fromScale(0.5, 0.5),
				Size = UDim2.fromScale(0.86, 0.88),
				BackgroundTransparency = 1,
				ImageTransparency = 0.55,
				ScaleType = Enum.ScaleType.Fit,
				Image = "",
				ZIndex = 2,
			}, closeup)
			theme.applyImage(carto, cartoUri)
		end
	end

	-- 3. Edge vignette -------------------------------------------------------
	local vignetteUri = assets.menu_vignette
	if vignetteUri then
		local vignette = create("ImageLabel", {
			Name = "Vignette",
			Size = UDim2.fromScale(1, 1),
			BackgroundTransparency = 1,
			BorderSizePixel = 0,
			ScaleType = Enum.ScaleType.Stretch,
			Image = "",
			ImageTransparency = 0.08,
			ZIndex = 3,
		}, root)
		theme.applyImage(vignette, vignetteUri)
	else
		local vignette = create("Frame", {
			Name = "Vignette",
			Size = UDim2.fromScale(1, 1),
			BackgroundColor3 = palette.Midnight,
			BackgroundTransparency = 0,
			BorderSizePixel = 0,
			ZIndex = 3,
		}, root)
		create("UIGradient", {
			Rotation = 90,
			Transparency = NumberSequence.new({
				NumberSequenceKeypoint.new(0, 0.35),
				NumberSequenceKeypoint.new(0.35, 1),
				NumberSequenceKeypoint.new(0.65, 1),
				NumberSequenceKeypoint.new(1, 0.55),
			}),
		}, vignette)
	end

	-- 4. Centered content aligned with the parchment board region -----------
	local content = create("Frame", {
		Name = "BootContent",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromOffset(600, 420),
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
		ZIndex = 4,
	}, root)

	local elements: any = {
		content = content,
		closeup = closeup,
	}

	-- SmallGameEmblem --------------------------------------------------------
	local emblem = create("Frame", {
		Name = "SmallGameEmblem",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.125),
		Size = UDim2.fromOffset(56, 56),
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
		ZIndex = 2,
	}, content)
	if assets.menu_emblem then
		local emblemImage = create("ImageLabel", {
			Name = "EmblemImage",
			Size = UDim2.fromScale(1, 1),
			BackgroundTransparency = 1,
			ScaleType = Enum.ScaleType.Fit,
			Image = "",
			ZIndex = 2,
		}, emblem)
		theme.applyImage(emblemImage, assets.menu_emblem)
	else
		-- Drawn storm-compass fallback (palette only).
		local ring = create("Frame", {
			Name = "EmblemRing",
			Size = UDim2.fromScale(1, 1),
			BackgroundTransparency = 1,
			ZIndex = 1,
		}, emblem)
		create("UICorner", { CornerRadius = UDim.new(1, 0) }, ring)
		create("UIStroke", { Color = palette.AgedGold, Thickness = 1.5, Transparency = 0.2 }, ring)
		local needle = create("Frame", {
			Name = "EmblemNeedle",
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromScale(0.5, 0.5),
			Size = UDim2.fromScale(0.14, 0.66),
			BackgroundColor3 = palette.LightAntiqueGold,
			BorderSizePixel = 0,
			Rotation = 35,
			ZIndex = 2,
		}, emblem)
		create("UICorner", { CornerRadius = UDim.new(1, 0) }, needle)
		local dot = create("Frame", {
			Name = "EmblemDot",
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromScale(0.5, 0.5),
			Size = UDim2.fromScale(0.2, 0.2),
			BackgroundColor3 = palette.AgedGold,
			BorderSizePixel = 0,
			ZIndex = 3,
		}, emblem)
		create("UICorner", { CornerRadius = UDim.new(1, 0) }, dot)
	end

	-- GameTitleLogo ----------------------------------------------------------
	local logo = create("Frame", {
		Name = "GameTitleLogo",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.335),
		Size = UDim2.fromOffset(600, 88),
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
		ZIndex = 3,
	}, content)
	create("UIAspectRatioConstraint", {
		AspectRatio = 6.78,
		AspectType = Enum.AspectType.FitWithinMaxSize,
		DominantAxis = Enum.DominantAxis.Width,
	}, logo)
	local logoFallback = create("TextLabel", {
		Name = "LogoFallback",
		Size = UDim2.fromScale(1, 1),
		BackgroundTransparency = 1,
		Text = theme.BootLogoFallback or "TEMPEST TIDE",
		TextColor3 = palette.MainInk,
		TextTransparency = 0,
		TextScaled = false,
		TextWrapped = true,
		TextXAlignment = Enum.TextXAlignment.Center,
		TextYAlignment = Enum.TextYAlignment.Center,
		TextStrokeColor3 = palette.ParchmentHighlight,
		TextStrokeTransparency = 0.6,
		ZIndex = 2,
	}, logo)
	theme.applyFont(logoFallback, 46)
	if assets.menu_logo then
		local logoImage = create("ImageLabel", {
			Name = "LogoImage",
			Size = UDim2.fromScale(1, 1),
			BackgroundTransparency = 1,
			BorderSizePixel = 0,
			ScaleType = Enum.ScaleType.Fit,
			Image = "",
			ImageTransparency = 0,
			ZIndex = 3,
		}, logo)
		theme.applyImage(logoImage, assets.menu_logo)
		logoFallback.Visible = false
		elements.logoImage = logoImage
	end

	-- Tagline ----------------------------------------------------------------
	local tagline = create("TextLabel", {
		Name = "Tagline",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.485),
		Size = UDim2.new(0.74, 0, 0, 22),
		BackgroundTransparency = 1,
		Text = theme.BootTagline or "A Stormbound Voyage",
		TextColor3 = palette.MutedInk,
		TextXAlignment = Enum.TextXAlignment.Center,
		TextYAlignment = Enum.TextYAlignment.Center,
		ZIndex = 3,
	}, content)
	theme.applyFont(tagline, theme.fontSize("bootTagline", "desktop"))

	-- RouteTrack (RouteLine + LoadingProgress/Fill + CompassMarker + Seal) --
	local routeTrack = create("Frame", {
		Name = "RouteTrack",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.79),
		Size = UDim2.new(0.64, 0, 0, 34),
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
		ZIndex = 4,
	}, content)

	local routeLine: Instance
	if assets.menu_route_line then
		local routeImage = create("ImageLabel", {
			Name = "RouteLine",
			AnchorPoint = Vector2.new(0, 0.5),
			Position = UDim2.fromScale(0, 0.5),
			Size = UDim2.fromScale(1, 0.9),
			BackgroundTransparency = 1,
			BorderSizePixel = 0,
			ScaleType = Enum.ScaleType.Fit,
			Image = "",
			ImageTransparency = 0.2,
			ZIndex = 1,
		}, routeTrack)
		theme.applyImage(routeImage, assets.menu_route_line)
		routeLine = routeImage
	else
		routeLine = create("Frame", {
			Name = "RouteLine",
			AnchorPoint = Vector2.new(0, 0.5),
			Position = UDim2.fromScale(0, 0.5),
			Size = UDim2.new(1, 0, 0, 2),
			BackgroundColor3 = palette.ParchmentShadow,
			BackgroundTransparency = 0.45,
			BorderSizePixel = 0,
			ZIndex = 1,
		}, routeTrack)
	end

	local progressTrack = create("Frame", {
		Name = "LoadingProgress",
		AnchorPoint = Vector2.new(0, 0.5),
		Position = UDim2.fromScale(0, 0.5),
		Size = UDim2.new(1, 0, 0, 5),
		BackgroundColor3 = palette.DarkWood,
		BackgroundTransparency = 0.5,
		BorderSizePixel = 0,
		ClipsDescendants = true,
		ZIndex = 2,
	}, routeTrack)
	create("UICorner", { CornerRadius = UDim.new(1, 0) }, progressTrack)

	local fill = create("Frame", {
		Name = "Fill",
		Size = UDim2.fromScale(0, 1),
		BackgroundColor3 = palette.AgedGold,
		BorderSizePixel = 0,
		ZIndex = 2,
	}, progressTrack)
	create("UICorner", { CornerRadius = UDim.new(1, 0) }, fill)
	create("UIGradient", {
		Color = ColorSequence.new({
			ColorSequenceKeypoint.new(0, palette.AgedGold),
			ColorSequenceKeypoint.new(1, palette.LightAntiqueGold),
		}),
	}, fill)

	local marker = create("Frame", {
		Name = "CompassMarker",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0, 0.5),
		Size = UDim2.fromOffset(30, 30),
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
		ZIndex = 4,
	}, routeTrack)
	if assets.menu_compass_marker then
		local markerImage = create("ImageLabel", {
			Name = "MarkerImage",
			Size = UDim2.fromScale(1, 1),
			BackgroundTransparency = 1,
			ScaleType = Enum.ScaleType.Fit,
			Image = "",
			ZIndex = 4,
		}, marker)
		theme.applyImage(markerImage, assets.menu_compass_marker)
	else
		-- Drawn compass bead fallback: gold capsule with dark centre.
		local bead = create("Frame", {
			Name = "MarkerBead",
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromScale(0.5, 0.5),
			Size = UDim2.fromScale(0.32, 0.9),
			BackgroundColor3 = palette.LightAntiqueGold,
			BorderSizePixel = 0,
			ZIndex = 4,
		}, marker)
		create("UICorner", { CornerRadius = UDim.new(1, 0) }, bead)
		local core = create("Frame", {
			Name = "MarkerCore",
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromScale(0.5, 0.5),
			Size = UDim2.fromScale(0.46, 0.46),
			BackgroundColor3 = palette.DarkWood,
			BorderSizePixel = 0,
			ZIndex = 5,
		}, marker)
		create("UICorner", { CornerRadius = UDim.new(1, 0) }, core)
		create("UIStroke", { Color = palette.AgedGold, Thickness = 1.2 }, core)
	end

	local seal: ImageLabel? = nil
	if assets.menu_loading_seal then
		seal = create("ImageLabel", {
			Name = "LoadingSeal",
			AnchorPoint = Vector2.new(0, 0.5),
			Position = UDim2.fromScale(1.04, 0.5),
			Size = UDim2.fromOffset(26, 26),
			BackgroundTransparency = 1,
			BorderSizePixel = 0,
			ScaleType = Enum.ScaleType.Fit,
			Image = "",
			ImageTransparency = 0.1,
			ZIndex = 3,
		}, routeTrack)
		theme.applyImage(seal, assets.menu_loading_seal)
	end

	-- Status + honest percentage --------------------------------------------
	local status = create("TextLabel", {
		Name = "StatusText",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.875),
		Size = UDim2.new(0.86, 0, 0, 26),
		BackgroundTransparency = 1,
		Text = ctrl._statusLines[1],
		TextColor3 = palette.MainInk,
		TextWrapped = true,
		TextXAlignment = Enum.TextXAlignment.Center,
		TextYAlignment = Enum.TextYAlignment.Center,
		ZIndex = 5,
	}, content)
	theme.applyFont(status, theme.fontSize("bootStatus", "desktop"))

	local percent = create("TextLabel", {
		Name = "PercentText",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.925),
		Size = UDim2.new(0.5, 0, 0, 18),
		BackgroundTransparency = 1,
		Text = "0%",
		TextColor3 = palette.MutedInk,
		TextXAlignment = Enum.TextXAlignment.Center,
		TextYAlignment = Enum.TextYAlignment.Center,
		ZIndex = 5,
	}, content)
	theme.applyFont(percent, theme.fontSize("bootPercent", "desktop"))

	-- Subtle SkipButton (outside BootContent, safe bottom-right) -------------
	local skip = create("TextButton", {
		Name = "SkipButton",
		AnchorPoint = Vector2.new(1, 1),
		Position = UDim2.new(1, -18, 1, -44),
		Size = UDim2.fromOffset(96, 44),
		BackgroundColor3 = palette.DarkWood,
		BackgroundTransparency = 0.34,
		BorderSizePixel = 0,
		AutoButtonColor = false,
		Selectable = false,
		Text = theme.BootSkipText or "Skip",
		TextColor3 = palette.ParchmentBase,
		TextTransparency = 0.08,
		ZIndex = 20,
	}, root)
	theme.applyFont(skip, 17)
	create("UICorner", { CornerRadius = UDim.new(0, 6) }, skip)
	create("UIStroke", { Color = palette.AgedGold, Thickness = 1, Transparency = 0.45 }, skip)
	skip.MouseEnter:Connect(function()
		skip.TextColor3 = palette.LightAntiqueGold
		skip.BackgroundTransparency = 0.18
	end)
	skip.MouseLeave:Connect(function()
		skip.TextColor3 = palette.ParchmentBase
		skip.BackgroundTransparency = 0.34
	end)
	skip.Activated:Connect(function()
		if ctrl._destroyed or ctrl._sceneSignaled or ctrl._preloadDone then
			return
		end
		-- Bypasses the optional preload wait only; scene readiness still runs.
		ctrl._skipped = true
		ctrl._preloadAborted = true
		skip.Visible = false
		if type(opts.onSkip) == "function" then
			pcall(opts.onSkip)
		end
	end)

	elements.emblem = emblem
	elements.logo = logo
	elements.logoFallback = logoFallback
	elements.tagline = tagline
	elements.routeTrack = routeTrack
	elements.routeLine = routeLine
	elements.progressTrack = progressTrack
	elements.fill = fill
	elements.marker = marker
	elements.seal = seal
	elements.status = status
	elements.percent = percent
	elements.skip = skip
	ctrl.elements = elements
	ctrl.gui = gui

	return gui
end

-- ---------------------------------------------------------------------------
-- Responsive layout
-- ---------------------------------------------------------------------------

local function applyResponsive(ctrl: any)
	if ctrl._destroyed or ctrl.elements == nil then
		return
	end
	local theme = ctrl._theme
	local elements = ctrl.elements
	local palette = theme.Palette
	local vp = getViewport(ctrl)
	local layout = theme.computeBoardLayout(vp)
	local mode = layout.mode
	local portrait = mode == "portrait"
	ctrl._layout = layout

	-- ParchmentCloseup.png (16:9) composes its board at 62.5% width x 85% height,
	-- centered at y = 0.4917. In desktop landscape we anchor BootContent to that
	-- exact box so the live progress overlay sits inside the baked parchment.
	local hasCloseup = ctrl._assets.menu_closeup_bg ~= nil
	local closeupBoard = hasCloseup and mode == "desktop"
	local wpx: number
	local hpx: number
	local emblemY: number
	local logoY: number
	local taglineY: number
	local routeY: number
	local statusY: number
	local percentY: number
	local logoFrac: number
	local routeFrac: number
	if closeupBoard then
		wpx = vp.X * 0.625
		hpx = vp.Y * 0.85
		emblemY = 0.10
		logoY = 0.215
		taglineY = 0.315
		routeY = 0.855
		statusY = 0.93
		percentY = 0.975
		logoFrac = 0.44
		routeFrac = 0.62
	else
		wpx = layout.widthPx
		hpx = layout.heightPx
		emblemY = if portrait then 0.125 elseif mode == "desktop" then 0.115 else 0.12
		logoY = if mode == "desktop" then 0.335 else 0.30
		taglineY = if mode == "desktop" then 0.44 elseif mode == "compact" then 0.45 else 0.43
		routeY = if mode == "desktop" then 0.79 elseif mode == "compact" then 0.75 else 0.76
		statusY = if mode == "desktop" then 0.875 elseif mode == "compact" then 0.875 else 0.855
		percentY = if mode == "desktop" then 0.927 elseif mode == "compact" then 0.94 else 0.91
		logoFrac = if portrait then 0.78 elseif mode == "compact" then 0.52 else 0.46
		routeFrac = if portrait then 0.74 else 0.64
	end

	local content = elements.content
	content.Position = UDim2.fromScale(0.5, if closeupBoard then 0.4917 else 0.5)
	content.Size = UDim2.fromOffset(wpx, hpx)

	-- Emblem
	local emblemSize = clamp(wpx * (portrait and 0.13 or 0.075), 34, 88)
	elements.emblem.Position = UDim2.fromScale(0.5, emblemY)
	elements.emblem.Size = UDim2.fromOffset(emblemSize, emblemSize)

	-- Logo (6.78:1 wordmark; aspect enforced by UIAspectRatioConstraint + explicit size)
	local logoW = wpx * logoFrac
	local logoH = logoW / 6.78
	elements.logo.Position = UDim2.fromScale(0.5, logoY)
	elements.logo.Size = UDim2.fromOffset(logoW, logoH)
	elements.logoFallback.TextSize = clamp(math.floor(logoW * 0.13), 20, 54)

	-- Branding policy: menu_closeup_bg already bakes logo + emblem into the
	-- 16:9 composition. To avoid a double image, overlay branding is only shown
	-- when the close-up is absent or cropped (portrait/compact), unless forced.
	local overlayBranding
	if ctrl._options.overlayBranding ~= nil then
		overlayBranding = ctrl._options.overlayBranding == true
	else
		overlayBranding = (not closeupBoard)
	end
	elements.logo.Visible = overlayBranding
	elements.emblem.Visible = overlayBranding

	-- Tagline (always live text; the close-up does not bake the subtitle)
	elements.tagline.Position = UDim2.fromScale(0.5, taglineY)
	elements.tagline.Size = UDim2.new(0.74, 0, 0, 22)
	theme.applyFont(elements.tagline, theme.fontSize("bootTagline", mode))
	elements.tagline.Visible = true

	-- Route track + marker
	elements.routeTrack.Position = UDim2.fromScale(0.5, routeY)
	elements.routeTrack.Size = UDim2.new(routeFrac, 0, 0, 34)
	local markerSize = if mode == "compact" then 26 elseif mode == "desktop" then 32 else 30
	elements.marker.Size = UDim2.fromOffset(markerSize, markerSize)
	elements.fill.Size = UDim2.fromScale(ctrl._progress, 1)
	elements.marker.Position = UDim2.fromScale(ctrl._progress, 0.5)
	elements.routeLine.BackgroundColor3 = palette.ParchmentShadow

	-- Status + percent
	elements.status.Position = UDim2.fromScale(0.5, statusY)
	elements.status.Size = UDim2.new(0.86, 0, 0, 26)
	theme.applyFont(elements.status, theme.fontSize("bootStatus", mode))

	elements.percent.Position = UDim2.fromScale(0.5, percentY)
	theme.applyFont(elements.percent, theme.fontSize("bootPercent", mode))

	-- Skip button stays a 44px+ target; sits in the dark lower-right corner.
	elements.skip.Position = UDim2.new(1, -18, 1, -44)
	elements.skip.Size = UDim2.fromOffset(96, 44)
end

-- ---------------------------------------------------------------------------
-- Progress + fade + destroy
-- ---------------------------------------------------------------------------

local function setProgress(ctrl: any, fraction: number, animate: boolean?)
	if ctrl._destroyed or ctrl.elements == nil then
		return
	end
	local nextProgress = clamp(fraction, 0, 1)
	if nextProgress < ctrl._progress then
		nextProgress = ctrl._progress -- monotonic; never runs backwards
	end
	ctrl._progress = nextProgress
	local elements = ctrl.elements
	local fillTarget = UDim2.fromScale(nextProgress, 1)
	local markerTarget = UDim2.fromScale(nextProgress, 0.5)

	if ctrl._reducedMotion or animate == false then
		elements.fill.Size = fillTarget
		elements.marker.Position = markerTarget
	else
		local info = TweenInfo.new(0.18, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
		TweenService:Create(elements.fill, info, { Size = fillTarget }):Play()
		TweenService:Create(elements.marker, info, { Position = markerTarget }):Play()
	end

	elements.percent.Text = string.format("%d%%", math.floor(nextProgress * 100 + 0.5))

	if not ctrl._sceneSignaled then
		local lines = ctrl._statusLines
		if nextProgress >= 1 then
			elements.status.Text = ctrl._readyText
		else
			local index = clamp(math.floor(nextProgress * #lines) + 1, 1, #lines)
			elements.status.Text = lines[index]
		end
	end
end

local function fadeOutFallback(ctrl: any, duration: number, destroyAfter: boolean)
	for _, obj in ipairs(ctrl.root:GetDescendants()) do
		local props: { [string]: any } = {}
		if obj:IsA("GuiObject") then
			props.BackgroundTransparency = 1
		end
		if obj:IsA("TextLabel") or obj:IsA("TextButton") then
			props.TextTransparency = 1
			props.TextStrokeTransparency = 1
		end
		if obj:IsA("ImageLabel") or obj:IsA("ImageButton") then
			props.ImageTransparency = 1
		end
		if next(props) ~= nil then
			pcall(function()
				local info = TweenInfo.new(duration, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
				TweenService:Create(obj, info, props):Play()
			end)
		end
	end
	if destroyAfter then
		task.delay(duration, function()
			if active == ctrl then
				MenuBootLoader.destroy()
			end
		end)
	end
end

--[[
	Fades the boot overlay out over `duration` (default 0.35 s). Non-blocking.
	destroysAfter defaults to true so the 2D paper layer is removed once invisible.
]]
function MenuBootLoader.fadeOut(duration: number?, destroyAfter: boolean?): boolean
	local ctrl = active
	if ctrl == nil or ctrl._destroyed then
		return false
	end
	if ctrl._fading then
		return false
	end
	ctrl._fading = true
	local d = tonumber(duration) or MenuBootLoader.FadeDuration
	if d < 0 then
		d = 0
	end
	local shouldDestroy = destroyAfter ~= false

	if d <= 0 then
		if ctrl._rootIsCanvas and ctrl.root ~= nil then
			pcall(function()
				ctrl.root.GroupTransparency = 1
			end)
		end
		if shouldDestroy then
			MenuBootLoader.destroy()
		end
		return true
	end

	if ctrl._rootIsCanvas and ctrl.root ~= nil then
		local info = TweenInfo.new(d, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
		local tween = TweenService:Create(ctrl.root, info, { GroupTransparency = 1 })
		if shouldDestroy then
			tween.Completed:Connect(function()
				if active == ctrl then
					MenuBootLoader.destroy()
				end
			end)
		end
		tween:Play()
	elseif ctrl.root ~= nil then
		fadeOutFallback(ctrl, d, shouldDestroy)
	elseif shouldDestroy then
		MenuBootLoader.destroy()
	end
	return true
end

function MenuBootLoader.destroy()
	local ctrl = active
	if ctrl == nil then
		return
	end
	active = nil
	ctrl._destroyed = true
	ctrl._preloadAborted = true
	for _, connection in ipairs(ctrl._connections) do
		pcall(function()
			connection:Disconnect()
		end)
	end
	table.clear(ctrl._connections)
	if ctrl.gui ~= nil then
		pcall(function()
			ctrl.gui:Destroy()
		end)
		ctrl.gui = nil
	end
	ctrl.root = nil
	ctrl.elements = nil
end

function MenuBootLoader.getBootGui(): ScreenGui?
	if active == nil or active._destroyed then
		return nil
	end
	return active.gui
end

function MenuBootLoader.isActive(): boolean
	return active ~= nil and not active._destroyed
end

-- ---------------------------------------------------------------------------
-- Flow
-- ---------------------------------------------------------------------------

local function runFlow(ctrl: any, opts: any)
	local theme = ctrl._theme
	local startedAt = os.clock()
	local maxWait = tonumber(opts.maxWait) or MenuBootLoader.MaxWait
	local preloadTimeout = tonumber(opts.preloadTimeout) or MenuBootLoader.PreloadTimeout
	local minDisplay = tonumber(opts.minDisplayTime) or MenuBootLoader.MinDisplayTime
	if maxWait < 1 then
		maxWait = 1
	end
	if preloadTimeout < 0 then
		preloadTimeout = 0
	end
	local deadline = startedAt + maxWait

	local list = ctrl._preloadList
	local total = #list
	ctrl._stats.total = total

	-- 1. Essential preload worker (honest counting of finished items) --------
	if total > 0 and preloadTimeout > 0 then
		task.spawn(function()
			local preloadDeadline = startedAt + preloadTimeout
			for _, item in ipairs(list) do
				if ctrl._destroyed or ctrl._preloadAborted or ctrl._skipped then
					break
				end
				if os.clock() >= preloadDeadline then
					ctrl._preloadTimedOut = true
					break
				end
				local ok = pcall(function()
					ContentProvider:PreloadAsync({ item })
				end)
				if ctrl._destroyed then
					break
				end
				ctrl._stats.processed += 1
				if ok then
					ctrl._stats.succeeded += 1
				else
					ctrl._stats.failed += 1
					warn("[MenuBootLoader] Essential preload failed (using fallback): " .. tostring(item))
				end
				if ctrl._preloadAborted then
					break
				end
				setProgress(ctrl, ctrl._stats.processed / math.max(total, 1), true)
			end
			ctrl._preloadDone = true
		end)
	else
		ctrl._preloadDone = true
		ctrl._preloadTimedOut = preloadTimeout <= 0 and total > 0
	end

	-- 2. Wait for preload / Skip / preloadTimeout / destroy ------------------
	local preloadEnd = startedAt + preloadTimeout
	while not ctrl._preloadDone and not ctrl._skipped and not ctrl._destroyed and os.clock() < preloadEnd do
		task.wait(0.03)
	end
	if ctrl._destroyed then
		return
	end
	if ctrl._skipped then
		ctrl._preloadAborted = true
	end
	if not ctrl._preloadDone then
		ctrl._preloadAborted = true
		if not ctrl._skipped then
			ctrl._preloadTimedOut = true
			warn("[MenuBootLoader] Essential preload timed out; continuing with available assets.")
		end
	end

	-- Finish the visual bar so nobody is parked at 97%.
	setProgress(ctrl, 1, not ctrl._reducedMotion)
	if ctrl._skipped and ctrl.elements ~= nil then
		local lines = ctrl._statusLines
		ctrl.elements.status.Text = lines[math.min(4, #lines)]
	end
	if ctrl.elements ~= nil then
		ctrl.elements.skip.Visible = false
	end

	-- 3. Minimum display time (no 1-frame flash), bounded by deadline --------
	local minUntil = math.min(startedAt + minDisplay, deadline)
	while os.clock() < minUntil and not ctrl._destroyed do
		task.wait(0.03)
	end
	if ctrl._destroyed then
		return
	end

	-- 4. Scene readiness: Skip must NOT bypass this. -------------------------
	while not game:IsLoaded() and not ctrl._destroyed and os.clock() < deadline do
		task.wait(0.05)
	end
	if ctrl._destroyed then
		return
	end

	-- 5. Signal the main-menu controller to prepare the live scene ----------
	-- Connect to MainMenuVisible BEFORE firing MenuSceneReady: a fast controller
	-- may call notifyMenuVisible() synchronously inside its handler.
	local folder = theme.ensureHandoffSignals()
	local menuSignal = folder:FindFirstChild(theme.HandoffSignals.MainMenuVisible)
	local menuVisible = folder:GetAttribute("MainMenuVisible") == true
	local menuConnection: RBXScriptConnection? = nil
	if menuSignal ~= nil and menuSignal:IsA("BindableEvent") then
		menuConnection = menuSignal.Event:Connect(function()
			menuVisible = true
		end)
	end

	ctrl._sceneSignaled = true
	if ctrl.elements ~= nil then
		ctrl.elements.status.Text = ctrl._readyText
	end
	pcall(function()
		folder:SetAttribute("MenuSceneReady", true)
	end)
	local sceneReady = folder:FindFirstChild(theme.HandoffSignals.SceneReady)
	if sceneReady ~= nil and sceneReady:IsA("BindableEvent") then
		pcall(function()
			sceneReady:Fire()
		end)
	else
		warn("[MenuBootLoader] MenuSceneReady signal unavailable.")
	end

	-- 6. Wait for MainMenuVisible (or maxWait) -------------------------------
	while not menuVisible and not ctrl._destroyed and os.clock() < deadline do
		task.wait(0.05)
	end
	if menuConnection ~= nil then
		menuConnection:Disconnect()
	end
	if ctrl._destroyed then
		return
	end
	if not menuVisible then
		warn(string.format("[MenuBootLoader] MainMenuVisible not received within %.1fs; handing off safely.", maxWait))
	end

	-- 7. Let the final state paint, then fade the 2D paper away --------------
	task.wait(0.04)
	if ctrl._destroyed then
		return
	end
	if not MenuBootLoader.fadeOut(MenuBootLoader.FadeDuration, true) then
		MenuBootLoader.destroy()
	end
end

-- ---------------------------------------------------------------------------
-- Public start
-- ---------------------------------------------------------------------------

--[[
	Builds and shows the boot screen, removes the default Roblox loading screen,
	then drives the bounded preload -> handoff -> fade flow.

	options:
	  assets = { [semanticKey] = number | "rbxassetid://..." }  (see MenuTheme.AssetKeys)
	  audio = { ids/strings/Instances }   menu audio to preload (optional)
	  preloadList = { ... }               extra essential preload items (optional)
	  imageKeys = { ... }                 override essential image keys (optional)
	  maxWait = 12                        hard cap before safe handoff (seconds)
	  preloadTimeout = 6                  cap on optional preload wait (seconds)
	  minDisplayTime = 0.8                minimum visible time (seconds)
	  reducedMotion = false
	  overlayBranding = true|false|nil    nil = auto (show only without close-up or in portrait)
	  onSkip = function() ... end         optional UI sound hook

	Returns the boot controller (also reachable through module functions).
]]
function MenuBootLoader.start(options: any?): any
	local opts = if type(options) == "table" then options else {}

	-- Idempotent: never stack two boot screens.
	if active ~= nil and not active._destroyed and active.gui ~= nil and active.gui.Parent ~= nil then
		return active
	end

	local theme = Theme
	local assets = theme.resolveAssets(opts.assets)

	local ctrl: any = {
		_theme = theme,
		_assets = assets,
		_options = opts,
		_destroyed = false,
		_fading = false,
		_skipped = false,
		_preloadDone = false,
		_preloadAborted = false,
		_preloadTimedOut = false,
		_sceneSignaled = false,
		_progress = 0,
		_connections = {},
		_stats = { total = 0, processed = 0, succeeded = 0, failed = 0 },
		_statusLines = theme.BootStatusLines or { "Loading the voyage…" },
		_readyText = theme.BootReadyText or "The harbor is ready…",
		_reducedMotion = opts.reducedMotion == true,
		_preloadList = MenuBootLoader.buildPreloadList(assets, opts),
	}
	ctrl.elements = nil
	ctrl.gui = nil
	ctrl.root = nil

	-- Methods for callers that hold the controller.
	function ctrl.getBootGui()
		if ctrl._destroyed then
			return nil
		end
		return ctrl.gui
	end
	function ctrl.fadeOut(duration, destroyAfter)
		if active == ctrl then
			return MenuBootLoader.fadeOut(duration, destroyAfter)
		end
		return false
	end
	function ctrl.destroy()
		if active == ctrl then
			MenuBootLoader.destroy()
		else
			ctrl._destroyed = true
			if ctrl.gui ~= nil then
				ctrl.gui:Destroy()
				ctrl.gui = nil
			end
		end
	end
	function ctrl.getStats()
		return {
			total = ctrl._stats.total,
			processed = ctrl._stats.processed,
			succeeded = ctrl._stats.succeeded,
			failed = ctrl._stats.failed,
			skipped = ctrl._skipped,
			timedOut = ctrl._preloadTimedOut,
		}
	end
	function ctrl.getLayout()
		return ctrl._layout
	end

	-- Build the ScreenGui before touching the default loading screen.
	local okBuild, guiOrErr = pcall(function()
		return buildScreen(ctrl, theme, assets, opts)
	end)
	if not okBuild or guiOrErr == nil then
		warn("[MenuBootLoader] Could not build BootScreen: " .. tostring(guiOrErr))
		pcall(function()
			ReplicatedFirst:RemoveDefaultLoadingScreen()
		end)
		local folder = theme.ensureHandoffSignals()
		local sceneEvent = folder:FindFirstChild(theme.HandoffSignals.SceneReady)
		if sceneEvent and sceneEvent:IsA("BindableEvent") then
			sceneEvent:Fire()
		end
		return ctrl
	end

	active = ctrl
	ctrl.gui.Parent = playerGui

	-- Custom UI is live: now remove Roblox's default loading screen.
	local okRemove, removeErr = pcall(function()
		ReplicatedFirst:RemoveDefaultLoadingScreen()
	end)
	if not okRemove then
		-- Not fatal (already removed or not permitted in this context).
		ctrl._removeDefaultError = removeErr
	end

	-- Responsive layout (coalesced to one deferred call per resize).
	local pendingResize = false
	local resizeConnection = ctrl.gui:GetPropertyChangedSignal("AbsoluteSize"):Connect(function()
		if pendingResize then
			return
		end
		pendingResize = true
		task.defer(function()
			pendingResize = false
			if not ctrl._destroyed then
				pcall(applyResponsive, ctrl)
			end
		end)
	end)
	table.insert(ctrl._connections, resizeConnection)

	pcall(applyResponsive, ctrl)
	pcall(setProgress, ctrl, 0, false)

	-- Drive the async handoff flow on its own thread.
	task.spawn(function()
		local okFlow, flowErr = pcall(runFlow, ctrl, opts)
		if not okFlow and not ctrl._destroyed then
			warn("[MenuBootLoader] Boot flow error: " .. tostring(flowErr))
			-- Never leave the player behind the overlay.
			if not MenuBootLoader.fadeOut(MenuBootLoader.FadeDuration, true) then
				MenuBootLoader.destroy()
			end
		end
	end)

	return ctrl
end

return MenuBootLoader
