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
local Lighting = game:GetService("Lighting")
local Players = game:GetService("Players")
local ReplicatedFirst = game:GetService("ReplicatedFirst")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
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

MenuBootLoader.MaxWait = 150 -- absolute emergency cap (s) for the full boot flow
MenuBootLoader.PreloadTimeout = 120 -- emergency cap (s) on the initial required preload batch
MenuBootLoader.ContentGateTimeout = 90 -- emergency cap (s) on the scene content gate preload
MenuBootLoader.GameGateTimeout = 120 -- emergency cap (s) on the gameplay arrival gate
MenuBootLoader.WorldReadyTimeout = 45 -- emergency cap (s) waiting for world roots/lighting
MenuBootLoader.TitleSceneTimeout = 20 -- emergency cap (s) waiting for the menu scene/lighting
MenuBootLoader.QueueSettleTimeout = 20 -- emergency cap (s) waiting for RequestQueueSize to settle
MenuBootLoader.PreloadChunkSize = 24 -- ContentProvider batch size
MenuBootLoader.MinDisplayTime = 0.8 -- avoid a 1-frame flash on fast joins
MenuBootLoader.FadeDuration = 0.35
MenuBootLoader.SignalNames = { SceneReady = "MenuSceneReady", MainMenuVisible = "MainMenuVisible" }
MenuBootLoader.Variants = { Menu = "menu", Blue = "blue" }
MenuBootLoader.QueueStableFrames = 6 -- consecutive frames with RequestQueueSize == 0
MenuBootLoader.LaunchSignalTimeout = 30 -- emergency cap (s) waiting for VoyageStarted in Game arrival
MenuBootLoader.GameContentTimeout = 60 -- emergency cap (s) preloading gameplay world content
MenuBootLoader.MenuVisibleTimeout = 30 -- emergency cap (s) waiting for MainMenuVisible after MenuSceneReady
MenuBootLoader.TemplateNames = {
    "MenuPierModel",
    "MenuFrameModel",
    "MenuGuppyModel",
    "MenuAquariumModel",
}

local BlueStatusLines = {
	"Loading textures and meshes…",
	"Lighting the harbor…",
	"Raising the sails…",
	"Raising the sails…",
}
local BlueReadyText = "Ready"

local active: any = nil
local blueOverlay: any = nil

local function clamp(value: number, lo: number, hi: number): number
	return math.max(lo, math.min(hi, value))
end

local function normalizeArrivalMode(mode: any): string?
	if mode == "Game" or mode == "game" or mode == "Solo" or mode == "Multiplayer" then
		return "Game"
	end
	if mode == "Lobby" or mode == "lobby" or mode == "MultiplayerLobby" then
		return "Lobby"
	end
	return nil
end

-- Detects reserved-server arrival from TeleportData or the VoyageMode /
-- VoyageRuntimeMode attributes. All optional APIs are pcall-wrapped because
-- GetJoinData may be unavailable early or in Studio.
function MenuBootLoader.detectArrivalMode(): string?
	local mode: string? = nil
	if Workspace:GetAttribute("TT_GameplayExperience")=="SubmarineV12" then
		local p=Players.LocalPlayer
		if p and p:GetAttribute("VoyageError")==nil then return normalizeArrivalMode(p:GetAttribute("VoyageMode"))end
		return nil
	end
	pcall(function()
		local localPlayer = Players.LocalPlayer
		if localPlayer ~= nil and type(localPlayer.GetJoinData) == "function" then
			local joinData = localPlayer:GetJoinData()
			if type(joinData) == "table" then
				local data = joinData.TeleportData
				if type(data) == "table" then
					local detected = normalizeArrivalMode(data.mode)
					if detected ~= nil then
						mode = detected
					end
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
		local resolved = normalizeArrivalMode(wsMode) or normalizeArrivalMode(playerMode)
		if resolved ~= nil then
			mode = resolved
		end
	end)
	return mode
end

-- Content-bearing classes collected for the strict PreloadAsync gate.
local CONTENT_CLASSES: { [string]: boolean } = {
	MeshPart = true,
	SurfaceAppearance = true,
	Decal = true,
	Texture = true,
	ImageLabel = true,
	ImageButton = true,
	Sky = true,
}

-- Recursively collects content-bearing instances under `root` (deduplicated).
function MenuBootLoader.collectContent(root: Instance?, list: { any }?, seen: { [any]: boolean }?): { any }
	local out = if type(list) == "table" then list else {}
	local seenMap = if type(seen) == "table" then seen else {}
	if type(seen) ~= "table" then
		for _, value in ipairs(out) do
			if typeof(value) == "Instance" then seenMap[value] = true end
		end
	end
	local function visit(instance: Instance?)
		if instance == nil then
			return
		end
		local okClass, className = pcall(function()
			return instance.ClassName
		end)
		if okClass and type(className) == "string" and CONTENT_CLASSES[className] then
			-- Equal paths do not imply equal Instances: duplicate-name siblings
			-- may reference distinct mesh or texture content. A URI string and
			-- an Instance are also different preload inputs.
			if not seenMap[instance] then
				seenMap[instance] = true
				out[#out + 1] = instance
			end
		end
		local okChildren, children = pcall(function()
			return instance:GetChildren()
		end)
		if okChildren and type(children) == "table" then
			for _, child in ipairs(children) do
				visit(child)
			end
		end
	end
	visit(root)
	return out
end

local function appendTemplateContent(out: { any }, seenMap: { [any]: boolean })
    local names=table.clone(MenuBootLoader.TemplateNames)
    if Workspace~=nil and Workspace:GetAttribute("TT_GameplayExperience")~="SubmarineV12"then
        table.insert(names,"MenuShipModel");table.insert(names,"MenuHutModel")
    end
    for _, templateName in ipairs(names) do
        local template
        if templateName == "MenuGuppyModel" or templateName == "MenuAquariumModel" then
            if Theme.resolveTitleHero then template = Theme.resolveTitleHero(ReplicatedStorage, templateName) end
        else
            template = ReplicatedStorage:FindFirstChild(templateName)
        end
        if template ~= nil then
            MenuBootLoader.collectContent(template, out, seenMap)
        end
    end
end

-- Collects MeshParts + SurfaceAppearance maps from the four active V1.2 title templates.
function MenuBootLoader.collectTemplateContent(list: { any }?): { any }
	local out = if type(list) == "table" then list else {}
	local seenMap: { [any]: boolean } = {}
	for _, value in ipairs(out) do
		if typeof(value) == "Instance" then seenMap[value] = true end
	end
	appendTemplateContent(out, seenMap)
	return out
end

-- Collects Lighting/Sky content (sky faces, lighting GUI, etc.).
function MenuBootLoader.collectLightingContent(list: { any }?): { any }
	local out = if type(list) == "table" then list else {}
	MenuBootLoader.collectContent(Lighting, out)
	return out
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

-- ---------------------------------------------------------------------------
-- QA telemetry (Workspace.PoolDebug + PlayerGui attributes)
-- ---------------------------------------------------------------------------

local function getTelemetryFolder(): Instance
	local folder = Workspace:FindFirstChild("PoolDebug")
	if folder == nil then
		folder = Instance.new("Folder")
		folder.Name = "PoolDebug"
		folder.Parent = Workspace
	end
	return folder
end

local function setTelemetry(ctrl: any, key: string, value: any)
	local folder = if ctrl ~= nil and ctrl._telemetryFolder ~= nil then ctrl._telemetryFolder else getTelemetryFolder()
	if ctrl ~= nil then
		ctrl._telemetryFolder = folder
	end
	pcall(function()
		folder:SetAttribute(key, value)
	end)
	pcall(function()
		playerGui:SetAttribute(key, value)
	end)
end

local function recordFinishedTelemetry(ctrl: any, reason: string?)
	if ctrl == nil or ctrl._telemetryFinished then
		return
	end
	ctrl._telemetryFinished = true
	local finalReason = if type(reason) == "string" and reason ~= "" then reason else "destroyed"
	setTelemetry(ctrl, "LoadingFinishedReason", finalReason)
	setTelemetry(ctrl, "LoadingFinishedAt", os.time())
	setTelemetry(ctrl, "LoadingPhase", "finished")
end

local function normalizeVariant(variant: any): string
	return if variant == "blue" then "blue" else "menu"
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
	local seen: { [any]: boolean } = {}

	local function add(value: any)
		if value == nil then
			return
		end
		local key: any
		local normalized = value
		if typeof(value) == "Instance" then
			key = value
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
	-- Without an explicit imageKeys list, preload every entry in `assets` so
	-- callers that pass the full MenuAssets.menu table get complete coverage.
	if type(opts.imageKeys) == "table" then
		for _, key in ipairs(opts.imageKeys) do
			if type(assets) == "table" then
				add(assets[key])
			end
		end
	else
		if type(assets) == "table" then
			local keys: { string } = {}
			for key in pairs(assets) do
				if type(key) == "string" then
					keys[#keys + 1] = key
				end
			end
			table.sort(keys)
			for _, key in ipairs(keys) do
				add(assets[key])
			end
		else
			for _, key in ipairs(Theme.BootImageKeys or {}) do
				add(assets[key])
			end
		end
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

	-- Template models (MeshParts + SurfaceAppearance maps) in ReplicatedStorage.
	if opts.templates == true or opts.templateModels == true then
		appendTemplateContent(list, seen)
	end

	-- Lighting / Sky content.
	if opts.lighting == true then
		MenuBootLoader.collectContent(Lighting, list, seen)
	end

	-- Arbitrary content roots (menu scene folder, gameplay roots, etc.).
	if type(opts.contentRoots) == "table" then
		for _, root in ipairs(opts.contentRoots) do
			if typeof(root) == "Instance" then
				MenuBootLoader.collectContent(root, list, seen)
			end
		end
	end

	return list
end

-- ---------------------------------------------------------------------------
-- BootScreen construction
-- ---------------------------------------------------------------------------

local function buildScreen(ctrl: any, theme: any, assets: any, opts: any): ScreenGui
	local palette = theme.Palette
	local variant = ctrl._variant or normalizeVariant(opts.variant)
	local isBlue = variant == "blue"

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

	-- 2. Loading close-up artwork (or parchment-colour fallback).
	-- In the "blue" variant this layer is hidden so no map/cartography artwork
	-- is ever shown while teleporting into a reserved Lobby/Game server.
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
		Visible = not isBlue,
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

	-- 2b. Blue-only backdrop (variant "blue"): Midnight -> DeepTeal gradient
	-- with a soft CoolMoonTeal glow. No map artwork is used.
	local blueBackdrop = create("Frame", {
		Name = "BlueBackdrop",
		Size = UDim2.fromScale(1, 1),
		BackgroundColor3 = palette.DeepTeal,
		BackgroundTransparency = 0,
		BorderSizePixel = 0,
		ZIndex = 2,
		Visible = isBlue,
	}, root)
	create("UIGradient", {
		Rotation = 118,
		Color = ColorSequence.new({
			ColorSequenceKeypoint.new(0, palette.Midnight),
			ColorSequenceKeypoint.new(0.44, palette.DeepTeal),
			ColorSequenceKeypoint.new(0.62, palette.DeepTeal:Lerp(palette.CoolMoonTeal, 0.28)),
			ColorSequenceKeypoint.new(1, palette.Midnight),
		}),
	}, blueBackdrop)
	local blueGlow = create("Frame", {
		Name = "BlueGlow",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.42),
		Size = UDim2.fromScale(0.9, 0.7),
		BackgroundColor3 = palette.CoolMoonTeal,
		BackgroundTransparency = 0.88,
		BorderSizePixel = 0,
		ZIndex = 1,
	}, blueBackdrop)
	local glowGradient = create("UIGradient", {
		Rotation = 90,
		Transparency = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 1),
			NumberSequenceKeypoint.new(0.5, 0),
			NumberSequenceKeypoint.new(1, 1),
		}),
	}, blueGlow)
	glowGradient.Enabled = true

	-- 3. Edge vignette: menu variant uses menu_vignette artwork; blue variant
	-- uses a palette-only Midnight gradient so no map/cartography art shows.
	local vignetteUri = assets.menu_vignette
	local vignetteImage: ImageLabel? = nil
	if vignetteUri ~= nil then
		local vignette = create("ImageLabel", {
			Name = "VignetteImage",
			Size = UDim2.fromScale(1, 1),
			BackgroundTransparency = 1,
			BorderSizePixel = 0,
			ScaleType = Enum.ScaleType.Stretch,
			Image = "",
			ImageTransparency = 0.08,
			Visible = not isBlue,
			ZIndex = 3,
		}, root)
		theme.applyImage(vignette, vignetteUri)
		vignetteImage = vignette
	end
	local vignetteGradient = create("Frame", {
		Name = "VignetteGradient",
		Size = UDim2.fromScale(1, 1),
		BackgroundColor3 = palette.Midnight,
		BackgroundTransparency = 0,
		BorderSizePixel = 0,
		Visible = isBlue or vignetteImage == nil,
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
	}, vignetteGradient)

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
		blueBackdrop = blueBackdrop,
		vignetteImage = vignetteImage,
		vignetteGradient = vignetteGradient,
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

	-- Optional route caption (used by the blue teleport/Game variant) ---------
	local routeText = create("TextLabel", {
		Name = "RouteText",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.72),
		Size = UDim2.new(0.74, 0, 0, 20),
		BackgroundTransparency = 1,
		Text = if type(ctrl._routeText) == "string" then ctrl._routeText else "",
		TextColor3 = palette.LightAntiqueGold,
		TextXAlignment = Enum.TextXAlignment.Center,
		TextYAlignment = Enum.TextYAlignment.Center,
		Visible = type(ctrl._routeText) == "string" and ctrl._routeText ~= "",
		ZIndex = 4,
	}, content)
	theme.applyFont(routeText, 15)

	-- Status + honest percentage --------------------------------------------
	local status = create("TextLabel", {
		Name = "StatusText",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.875),
		Size = UDim2.new(0.86, 0, 0, 26),
		BackgroundTransparency = 1,
		Text = if type(ctrl._statusText) == "string" then ctrl._statusText else ctrl._statusLines[1],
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
		Visible = ctrl._showPercent ~= false,
		TextColor3 = palette.MutedInk,
		TextXAlignment = Enum.TextXAlignment.Center,
		TextYAlignment = Enum.TextYAlignment.Center,
		ZIndex = 5,
	}, content)
	theme.applyFont(percent, theme.fontSize("bootPercent", "desktop"))

	-- Skip is removed from the required-content gate: it is only shown when a
	-- caller explicitly opts out of strict preloading.
	local canSkip = opts.showSkip == true and opts.strictPreload == false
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
		Visible = canSkip,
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
		if not canSkip then
			return
		end
		if ctrl._destroyed or ctrl._sceneSignaled or ctrl._preloadDone then
			return
		end
		-- Only available when strict preloading was explicitly disabled.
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
	elements.routeText = routeText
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
	local isBlue = (ctrl._variant or "menu") == "blue"

	-- Variant visibility: "blue" hides the map close-up and shows only the
	-- Midnight/DeepTeal backdrop; "menu" keeps the parchment close-up.
	elements.closeup.Visible = not isBlue
	if elements.blueBackdrop ~= nil then
		elements.blueBackdrop.Visible = isBlue
	end
	if elements.vignetteImage ~= nil then
		elements.vignetteImage.Visible = not isBlue
	end
	if elements.vignetteGradient ~= nil then
		elements.vignetteGradient.Visible = isBlue or elements.vignetteImage == nil
	end

	-- ParchmentCloseup.png (16:9) composes its board at 62.5% width x 85% height,
	-- centered at y = 0.4917. In desktop landscape we anchor BootContent to that
	-- exact box so the live progress overlay sits inside the baked parchment.
	local hasCloseup = ctrl._assets.menu_closeup_bg ~= nil and not isBlue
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
	if isBlue then
		overlayBranding = true
	elseif ctrl._options.overlayBranding ~= nil then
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
	elements.routeLine.BackgroundColor3 = if isBlue then palette.CoolMoonTeal else palette.ParchmentShadow

	-- Optional route caption just above the route track.
	if elements.routeText ~= nil then
		local captionY = routeY - (if closeupBoard then 0.075 else 0.085)
		elements.routeText.Position = UDim2.fromScale(0.5, captionY)
		elements.routeText.Size = UDim2.new(0.78, 0, 0, 20)
		theme.applyFont(elements.routeText, if mode == "compact" then 13 else 15)
		elements.routeText.Visible = type(elements.routeText.Text) == "string" and elements.routeText.Text ~= ""
	end

	-- Readable palette per variant (blue variant is dark, menu is parchment).
	local mainText = if isBlue then palette.ParchmentHighlight else palette.MainInk
	local mutedText = if isBlue then palette.CoolMoonTeal else palette.MutedInk
	local accentText = if isBlue then palette.LightAntiqueGold else palette.MutedInk
	elements.logoFallback.TextColor3 = mainText
	elements.logoFallback.TextStrokeColor3 = if isBlue then palette.Midnight else palette.ParchmentHighlight
	elements.logoFallback.TextStrokeTransparency = if isBlue then 0.25 else 0.6
	elements.tagline.TextColor3 = mutedText
	elements.routeText.TextColor3 = if isBlue then palette.LightAntiqueGold else palette.AgedGold
	elements.progressTrack.BackgroundColor3 = if isBlue then palette.Midnight else palette.DarkWood
	elements.progressTrack.BackgroundTransparency = if isBlue then 0.2 else 0.5

	-- Status + percent
	elements.status.Position = UDim2.fromScale(0.5, statusY)
	elements.status.Size = UDim2.new(0.86, 0, 0, 26)
	elements.status.TextColor3 = mainText
	theme.applyFont(elements.status, theme.fontSize("bootStatus", mode))

	elements.percent.Position = UDim2.fromScale(0.5, percentY)
	elements.percent.TextColor3 = accentText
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
	-- 100% is reserved for the completed gate (allowComplete); while work is
	-- still pending the bar caps at 99% so it never lies about being finished.
	if not ctrl._allowComplete and nextProgress > 0.99 then
		nextProgress = 0.99
	end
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

	if not ctrl._sceneSignaled and not ctrl._statusLocked then
		local lines = ctrl._statusLines
		if nextProgress >= 1 and ctrl._allowComplete then
			elements.status.Text = ctrl._readyText
		else
			local index = clamp(math.floor(nextProgress * #lines) + 1, 1, #lines)
			elements.status.Text = lines[index]
		end
	end
end

local function setStatus(ctrl: any, text: string?, lock: boolean?)
	if ctrl == nil or ctrl._destroyed then
		return
	end
	if type(text) ~= "string" or text == "" then
		return
	end
	ctrl._statusLocked = lock ~= false
	ctrl._statusText = text
	if ctrl.elements ~= nil and ctrl.elements.status ~= nil then
		ctrl.elements.status.Text = text
	end
	setTelemetry(ctrl, "LoadingStatusText", text)
end

local function setRouteText(ctrl: any, text: string?)
	if ctrl == nil or ctrl._destroyed then
		return
	end
	local value = if type(text) == "string" and text ~= "" then text else nil
	ctrl._routeText = value
	if ctrl.elements ~= nil and ctrl.elements.routeText ~= nil then
		local label = ctrl.elements.routeText
		label.Text = value or ""
		label.Visible = value ~= nil
	end
end

local function setPhase(ctrl: any, phase: string, gateReason: string?)
	if ctrl == nil or ctrl._destroyed then
		return
	end
	ctrl._phase = phase
	setTelemetry(ctrl, "LoadingPhase", phase)
	if type(gateReason) == "string" and gateReason ~= "" then
		ctrl._gateReason = gateReason
		setTelemetry(ctrl, "LoadingGateReason", gateReason)
	end
end

local function applyVariant(ctrl: any, variant: any): string
	local nextVariant = normalizeVariant(variant)
	if ctrl._variant == nextVariant then
		return nextVariant
	end
	ctrl._variant = nextVariant
	ctrl._variantIsBlue = nextVariant == "blue"
	if ctrl._overlayOnly or ctrl._arrivalMode ~= nil then
		ctrl._statusLines = BlueStatusLines
		ctrl._readyText = BlueReadyText
	else
		ctrl._statusLines = if nextVariant == "blue" then BlueStatusLines else (ctrl._theme.BootStatusLines or { "Loading the voyage…" })
		ctrl._readyText = if nextVariant == "blue" then BlueReadyText else (ctrl._theme.BootReadyText or "The harbor is ready…")
	end
	setTelemetry(ctrl, "LoadingVariant", nextVariant)
	if not ctrl._destroyed and ctrl.elements ~= nil then
		pcall(applyResponsive, ctrl)
	end
	return nextVariant
end

local function enterArrivalMode(ctrl: any, mode: any): boolean
	local resolved = normalizeArrivalMode(mode)
	if ctrl == nil or ctrl._destroyed or resolved == nil then
		return false
	end
	ctrl._arrivalMode = resolved
	applyVariant(ctrl, "blue")

	-- Cancel an in-flight fade / finished state so the blue overlay stays up
	-- when attributes arrive late in a title boot.
	if ctrl._fadeTween ~= nil then
		pcall(function()
			ctrl._fadeTween:Cancel()
		end)
		ctrl._fadeTween = nil
	end
	ctrl._fading = false
	if ctrl.gui ~= nil then
		ctrl.gui.Enabled = true
	end
	if ctrl._rootIsCanvas and ctrl.root ~= nil then
		pcall(function()
			ctrl.root.GroupTransparency = 0
		end)
	end
	if ctrl._telemetryFinished then
		ctrl._telemetryFinished = false
		setTelemetry(ctrl, "LoadingFinishedReason", "")
		setTelemetry(ctrl, "LoadingFinishedAt", 0)
	end
	setTelemetry(ctrl, "LoadingGateTimedOut", false)

	if resolved == "Game" then
		setRouteText(ctrl, "PREPARING THE VOYAGE")
		setStatus(ctrl, "Sailing to your server…", true)
		setPhase(ctrl, "game-arrival", "waiting-voyage-started")
	else
		setRouteText(ctrl, "ENTERING THE CREW LOBBY")
		setStatus(ctrl, "Sailing to your crew…", true)
		setPhase(ctrl, "lobby-arrival", "waiting-crew-lobby")
	end
	return true
end

local function titlePreloadCancelled(ctrl: any, titleOnly: boolean?): boolean
	if not titleOnly then return false end
	if ctrl._arrivalMode~="Game" and MenuBootLoader.detectArrivalMode()=="Game"then enterArrivalMode(ctrl,"Game")end
	if ctrl._arrivalMode=="Game"then ctrl._abandonedTitlePreload=true;return true end
	return false
end

local function waitQueueSettle(ctrl: any, timeout: number, titleOnly: boolean?): boolean
	local limit = tonumber(timeout) or MenuBootLoader.QueueSettleTimeout
	local deadline = os.clock() + math.max(limit, 0)
	local stable = 0
	local framesNeeded = math.max(1, math.floor(MenuBootLoader.QueueStableFrames or 1))
	while not ctrl._destroyed and os.clock() < deadline do
		if titlePreloadCancelled(ctrl,titleOnly) then return false end
		local ok, size = pcall(function()return ContentProvider.RequestQueueSize end)
		if ok and type(size) == "number" and size <= 0 then
			stable += 1
			if stable >= framesNeeded then return true end
		else stable=0 end
		task.wait()
	end
	return false
end

-- Preload bounded chunks. A provider request may be uncancellable, but its
-- late completion is ignored after the title/game gate switches.
local function preloadBatch(ctrl: any, items: {any}, timeout: number, label: string?): (boolean, boolean)
	local count=if type(items)=="table"then #items else 0
	if count<=0 then return true,false end
	local titleOnly=label=="essential" or label=="scene-content"
	if titlePreloadCancelled(ctrl,titleOnly)then return false,false end
	ctrl._stats.total+=count
	setTelemetry(ctrl,"LoadingPreloadTotal",ctrl._stats.total)
	local deadline=os.clock()+math.max(tonumber(timeout)or 0,0)
	local cancelled=false;local finished=false
	local chunkSize=math.max(1,math.floor(MenuBootLoader.PreloadChunkSize or 24))
	task.spawn(function()
		for first=1,count,chunkSize do
			if cancelled or ctrl._destroyed or ctrl._skipped or os.clock()>=deadline or titlePreloadCancelled(ctrl,titleOnly)then break end
			local chunk={}
			for i=first,math.min(first+chunkSize-1,count)do table.insert(chunk,items[i])end
			local outcomes={}
			local ok=pcall(function()
				ContentProvider:PreloadAsync(chunk,function(_,status)outcomes[#outcomes+1]=status==Enum.AssetFetchStatus.Success end)
			end)
			if cancelled or ctrl._destroyed or os.clock()>=deadline or titlePreloadCancelled(ctrl,titleOnly)then break end
			-- A content-bearing instance can resolve multiple references. Avoid
			-- inflating successes: an unsuccessful callback marks its batch failed.
			local success=ok
			for _,v in ipairs(outcomes)do if not v then success=false;break end end
			ctrl._stats.processed+=#chunk
			if success then ctrl._stats.succeeded+=#chunk else ctrl._stats.failed+=#chunk end
			setTelemetry(ctrl,"LoadingPreloadDone",ctrl._stats.processed)
			setProgress(ctrl,ctrl._stats.processed/math.max(ctrl._stats.total,1),true)
		end
		finished=true
	end)
	while not finished and not ctrl._destroyed and not ctrl._skipped and os.clock()<deadline and not titlePreloadCancelled(ctrl,titleOnly)do task.wait(.03)end
	cancelled=true
	if titlePreloadCancelled(ctrl,titleOnly)or ctrl._skipped or ctrl._destroyed then return false,false end
	local timedOut=not finished or os.clock()>=deadline
	return not timedOut,timedOut
end

local function fadeOutFallback(ctrl: any, duration: number, onDone: (() -> ())?)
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
	if onDone ~= nil then
		task.delay(duration, onDone)
	end
end

local function destroyController(ctrl: any)
	if ctrl == nil or ctrl._destroyed then
		return
	end
	ctrl._destroyed = true
	ctrl._preloadAborted = true
	if ctrl._fadeTween ~= nil then
		pcall(function()
			ctrl._fadeTween:Cancel()
		end)
		ctrl._fadeTween = nil
	end
	recordFinishedTelemetry(ctrl, ctrl._finishReason or "destroyed")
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
	if active == ctrl then
		active = nil
	end
	if blueOverlay == ctrl then
		blueOverlay = nil
	end
end

local function fadeController(ctrl: any, duration: number?, destroyAfter: boolean?): boolean
	if ctrl == nil or ctrl._destroyed then
		return false
	end
	if ctrl._fading then
		return false
	end
	ctrl._fading = true
	recordFinishedTelemetry(ctrl, ctrl._finishReason or "fade-out")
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
			destroyController(ctrl)
		end
		return true
	end

	if ctrl._rootIsCanvas and ctrl.root ~= nil then
		local info = TweenInfo.new(d, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
		local tween = TweenService:Create(ctrl.root, info, { GroupTransparency = 1 })
		ctrl._fadeTween = tween
		tween.Completed:Connect(function()
			if ctrl._fadeTween == tween then
				ctrl._fadeTween = nil
			end
			if shouldDestroy then
				destroyController(ctrl)
			end
		end)
		tween:Play()
	elseif ctrl.root ~= nil then
		fadeOutFallback(ctrl, d, if shouldDestroy then function() destroyController(ctrl) end else nil)
	elseif shouldDestroy then
		destroyController(ctrl)
	end
	return true
end

--[[
	Fades the boot overlay out over `duration` (default 0.35 s). Non-blocking.
	destroysAfter defaults to true so the 2D paper layer is removed once invisible.
]]
function MenuBootLoader.fadeOut(duration: number?, destroyAfter: boolean?): boolean
	return fadeController(active, duration, destroyAfter)
end

function MenuBootLoader.destroy()
	destroyController(active)
	destroyController(blueOverlay)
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

-- True when no boot gate is pending (no active boot screen, or its content
-- gate has completed). Used by MenuExperience's safety fallback so it never
-- reveals ahead of the loader gate.
function MenuBootLoader.isGateReady(): boolean
	if active == nil or active._destroyed then
		return true
	end
	return active._contentGateReady == true
end


-- ---------------------------------------------------------------------------
-- Flow helpers
-- ---------------------------------------------------------------------------

local function waitForVoyageStarted(ctrl: any, timeout: number): boolean
	local deadline = os.clock() + math.max(timeout, 0)
	while not ctrl._destroyed and os.clock() < deadline do
		local handoff = ReplicatedFirst:FindFirstChild("HandoffSignals")
		if handoff ~= nil and handoff:GetAttribute("VoyageStarted") == true then
			return true
		end
		if Workspace:GetAttribute("StormMenuActive") == false then
			return true
		end
		task.wait(0.05)
	end
	return false
end

local function checkWorldRoots(): (boolean, boolean, boolean, boolean)
	local shipReady = false
	local ship = Workspace:FindFirstChild("ExistingShip")
	if ship ~= nil then
		shipReady = ship:FindFirstChild("ShipRoot") ~= nil or ship:FindFirstChild("ShipRoot", true) ~= nil
	end
	local tunnelReady = Workspace:FindFirstChild("Tunnel") ~= nil
	local skyReady, atmosphereReady = false, false
	pcall(function()
		skyReady = Lighting:FindFirstChildOfClass("Sky") ~= nil
		atmosphereReady = Lighting:FindFirstChildOfClass("Atmosphere") ~= nil
			or Lighting:FindFirstChildWhichIsA("Atmosphere", true) ~= nil
	end)
	return shipReady, tunnelReady, skyReady, atmosphereReady
end

local function checkGameplayTelemetry(): (boolean, boolean, boolean, boolean)
	local dbg = Workspace:FindFirstChild("PoolDebug")
	local gameplay = false
	local weather = false
	local ocean = false
	if dbg ~= nil then
		gameplay = dbg:GetAttribute("GameplayActive") == true
		weather = dbg:GetAttribute("WeatherDirector") == true or dbg:GetAttribute("WeatherDirectorRole") ~= nil
		ocean = dbg:GetAttribute("OceanPreset") ~= nil
	end
	local menuInactive = Workspace:GetAttribute("StormMenuActive") == false
	return gameplay, weather, ocean, menuInactive
end

local function v12ArrivalMessage(runtimeError: any, admissionError: any, clientError: any): string
	if runtimeError~=nil then return "Required submarine assets are unavailable. Try again after the game is updated." end
	if admissionError=="IslandFull" then return "All six aquarium plots are occupied. Wait for a free plot or rejoin another server." end
	if admissionError=="CrashSettlementPending" then return "Recovering your expedition safely. Please wait." end
	if admissionError=="ProfileUnavailable" or admissionError=="LeaseExpired" or admissionError=="LeaseLost" then
		return "Your aquarium save is still connecting. Please wait."
	end
	if clientError=="ClientAssetsPending" then return "Waiting for your submarine and creature assets to finish loading." end
	if clientError=="ClientInitializationFailed" then return "The submarine client could not start. Rejoin to try again." end
	if clientError=="ClientReplicaPending" then return "Waiting for your game data to finish loading." end
	return "Your aquarium is still connecting. Waiting for a safe admission…"
end

local function v12ArrivalReady(): boolean
	local p = Players.LocalPlayer
	local pg = p and p:FindFirstChildOfClass("PlayerGui")
	return Workspace:GetAttribute("TT_SubmarineRuntimeReady") == true
		and Workspace:GetAttribute("TT_SubmarineRuntimeError") == nil
		and Workspace:FindFirstChild("TempestTideV12World") ~= nil
		and p ~= nil and p:GetAttribute("VoyageMode")=="Game" and p:GetAttribute("VoyageError")==nil and type(p:GetAttribute("TT_SubmarinePhase")) == "string"
		and pg ~= nil and pg:GetAttribute("TT_SubmarineClientReady") == true
		and Workspace:GetAttribute("StormMenuActive") ~= true
end

local function completeGateAndFade(ctrl: any, gateReason: string?, timedOut: boolean?)
	if ctrl == nil or ctrl._destroyed then
		return
	end
	local reason = if type(gateReason) == "string" and gateReason ~= "" then gateReason else "unknown"
	local didTimeout = timedOut == true
	ctrl._gateTimedOut = didTimeout
	ctrl._gateReason = if didTimeout then ("timeout:" .. reason) else ("ok:" .. reason)
	if didTimeout then
		ctrl._finishReason = "gate-timeout:" .. reason
	elseif reason == "skipped-by-caller" then
		ctrl._finishReason = "skipped"
	else
		ctrl._finishReason = "completed"
	end
	-- An explicit V1.2 runtime error or uncompleted profile admission must
	-- not look like the old generic timeout -> Ready fade. Leave an honest
	-- error and recover naturally if a slow lease/assets later become ready.
	local v12Game = ctrl._arrivalMode == "Game" and Workspace:GetAttribute("TT_GameplayExperience") == "SubmarineV12"
	if v12Game then
		-- Content preload, queue settling and the last presentation frame can
		-- all yield after admission was observed. Check again immediately
		-- before exposing gameplay on normal completion as well as timeout.
		task.wait(0.04)
		if ctrl._destroyed then return end
		if not v12ArrivalReady() then
			if not didTimeout then
				ctrl._gateReason = "blocked:submarine-admission-changed"
				ctrl._finishReason = "admission-pending"
			end
			ctrl._allowComplete=false;ctrl._contentGateReady=false;ctrl._statusLocked=false
			setTelemetry(ctrl,"LoadingGateTimedOut",didTimeout);setTelemetry(ctrl,"LoadingGateReason",ctrl._gateReason)
			setPhase(ctrl,"error","submarine-runtime-unavailable")
			local function message(): string
				local localPlayer=Players.LocalPlayer
				local pg=localPlayer and localPlayer:FindFirstChildOfClass("PlayerGui")
				return v12ArrivalMessage(Workspace:GetAttribute("TT_SubmarineRuntimeError"),localPlayer and localPlayer:GetAttribute("TT_V12AdmissionError"),pg and pg:GetAttribute("TT_SubmarineClientError"))
			end
			local lastMessage=message()
			setStatus(ctrl,lastMessage,true)
			if ctrl.elements then ctrl.elements.skip.Visible=false end
			if not ctrl._v12RecoveryPending then
				ctrl._v12RecoveryPending=true
				task.spawn(function()
					local recoveryDeadline=math.max(os.clock(),ctrl._deadline or os.clock())+30
					while not ctrl._destroyed and not v12ArrivalReady()and os.clock()<recoveryDeadline do
						local nextMessage=message()
						if nextMessage~=lastMessage then lastMessage=nextMessage;setStatus(ctrl,lastMessage,true)end
						task.wait(.5)
					end
					ctrl._v12RecoveryPending=false
					if not ctrl._destroyed then
						if v12ArrivalReady()then completeGateAndFade(ctrl,"submarine-ready-late",false)
						else setStatus(ctrl,message().." Loading has stopped. Open the Roblox menu to leave and rejoin.",true)end
					end
				end)
			end
			return
		end
	end
	ctrl._allowComplete = true
	ctrl._contentGateReady = true
	ctrl._statusLocked = true
	setTelemetry(ctrl, "LoadingGateTimedOut", didTimeout)
	setTelemetry(ctrl, "LoadingGateReason", ctrl._gateReason)
	if didTimeout then
		warn("[MenuBootLoader] Loading gate timed out at '" .. reason .. "'; fading with timeout telemetry.")
	end
	if ctrl.elements ~= nil then
		ctrl.elements.skip.Visible = false
		ctrl.elements.status.Text = ctrl._readyText or "Ready"
	end
	setTelemetry(ctrl, "LoadingStatusText", ctrl._readyText or "Ready")
	setProgress(ctrl, 1, not ctrl._reducedMotion)
	setPhase(ctrl, "ready")
	setTelemetry(ctrl, "LoadingGateReason", ctrl._gateReason)
	if ctrl._destroyed then
		return
	end
	if not v12Game then task.wait(0.04) end
	if ctrl._destroyed then
		return
	end
	if not fadeController(ctrl, MenuBootLoader.FadeDuration, true) then
		destroyController(ctrl)
	end
end

-- Game / reserved-server arrival gate: blue overlay stays up through
-- VoyageStarted, world-root loading, ocean/weather telemetry, Sky/Atmosphere
-- presence and queue settling, then fades.
local function runGameArrivalGate(ctrl: any, deadline: number): (string, boolean)
	local timedOutStage: string? = nil
	local function noteTimeout(stage: string)
		if timedOutStage == nil then
			timedOutStage = stage
		end
		ctrl._gateTimedOut = true
	end
	local function remaining(): number
		return math.max(deadline - os.clock(), 0)
	end

	enterArrivalMode(ctrl, "Game")
	setPhase(ctrl, "game-arrival", "waiting-voyage-started")
	setStatus(ctrl, "Sailing to your server…", true)

	local launchOk = waitForVoyageStarted(ctrl, math.min(MenuBootLoader.LaunchSignalTimeout, remaining()))
	if ctrl._destroyed then
		return "destroyed", true
	end
	if not launchOk then
		noteTimeout("voyage-signal")
	end

	-- V1.2 keeps this title/loading owner but does not wait for the old
	-- ship, tunnel, intro or storm renderer. Actual admitted runtime and
	-- the client HUD must exist; no silent timeout labelled as success.
	if Workspace:GetAttribute("TT_GameplayExperience")=="SubmarineV12" then
		setPhase(ctrl,"world-ready","waiting-submarine-world")
		setStatus(ctrl,"Preparing your aquarium and submarine…",true)
		local world: Instance?=nil
		while not ctrl._destroyed and remaining()>0 do
			if v12ArrivalReady() then
				world = Workspace:FindFirstChild("TempestTideV12World")
				break
			end
			if Workspace:GetAttribute("TT_SubmarineRuntimeError")~=nil then return "submarine-runtime-unavailable",true end
			local p=Players.LocalPlayer
			local pg=p and p:FindFirstChildOfClass("PlayerGui")
			if (p and (p:GetAttribute("VoyageError")~=nil or p:GetAttribute("TT_V12AdmissionError")=="LeaseLost"))or (pg and pg:GetAttribute("TT_SubmarineClientError")=="ClientInitializationFailed")then return "submarine-admission-unavailable",true end
			task.wait(.1)
		end
		if ctrl._destroyed then return "destroyed",true end
		if remaining()<=0 then return "submarine-admission-timeout",true end
		local v12Items: {any}={};local v12Seen: {[any]: boolean}={}
		if world then MenuBootLoader.collectContent(world,v12Items,v12Seen)end
		local fleet=Workspace:FindFirstChild("V12Submarines")
		if fleet then MenuBootLoader.collectContent(fleet,v12Items,v12Seen)end
		if #v12Items>0 then
			setPhase(ctrl,"game-content","preloading-submarine-content")
			setStatus(ctrl,"Loading aquarium textures and models…",true)
			local _,timedOut=preloadBatch(ctrl,v12Items,math.min(MenuBootLoader.GameContentTimeout,remaining()),"game-content")
			if timedOut then noteTimeout("submarine-content")end
		end
		if not ctrl._abandonedTitlePreload and not waitQueueSettle(ctrl,math.min(MenuBootLoader.QueueSettleTimeout,remaining()))then noteTimeout("queue-settle")end
		if ctrl._destroyed then return "destroyed",true end
		return timedOutStage or "submarine-ready",timedOutStage~=nil
	end

	-- World roots + Sky/Atmosphere presence.
	setPhase(ctrl, "world-ready", "waiting-world-roots")
	setStatus(ctrl, "Lighting the harbor…", true)
	local worldDeadline = math.min(deadline, os.clock() + MenuBootLoader.WorldReadyTimeout)
	local shipReady, tunnelReady, skyReady, atmosphereReady = false, false, false, false
	while not ctrl._destroyed and os.clock() < worldDeadline do
		shipReady, tunnelReady, skyReady, atmosphereReady = checkWorldRoots()
		if shipReady and tunnelReady and skyReady and atmosphereReady then
			break
		end
		task.wait(0.1)
	end
	if ctrl._destroyed then
		return "destroyed", true
	end
	if not (shipReady and tunnelReady and skyReady and atmosphereReady) then
		if not shipReady then
			noteTimeout("world-existing-ship")
		elseif not tunnelReady then
			noteTimeout("world-tunnel")
		elseif not skyReady then
			noteTimeout("lighting-sky")
		else
			noteTimeout("lighting-atmosphere")
		end
	end

	-- Preload gameplay world content (ship, tunnel, lighting/sky/gui).
	local gameItems: { any } = {}
	local seen: { [any]: boolean } = {}
	local ship = Workspace:FindFirstChild("ExistingShip")
	if ship ~= nil then
		MenuBootLoader.collectContent(ship, gameItems, seen)
	end
	local tunnel = Workspace:FindFirstChild("Tunnel")
	if tunnel ~= nil then
		MenuBootLoader.collectContent(tunnel, gameItems, seen)
	end
	MenuBootLoader.collectContent(Lighting, gameItems, seen)
	appendTemplateContent(gameItems, seen)
	if #gameItems > 0 then
		setPhase(ctrl, "game-content", "preloading-game-content")
		setStatus(ctrl, "Loading textures and meshes…", true)
		local _, contentTimedOut = preloadBatch(
			ctrl,
			gameItems,
			math.min(MenuBootLoader.GameContentTimeout, remaining()),
			"game-content"
		)
		if contentTimedOut then
			noteTimeout("game-content")
		end
	end
	if ctrl._destroyed then
		return "destroyed", true
	end

	-- Ocean renderer / weather startup telemetry.
	setPhase(ctrl, "game-telemetry", "waiting-gameplay-telemetry")
	setStatus(ctrl, "Raising the sails…", true)
	local telemetryDeadline = math.min(deadline, os.clock() + MenuBootLoader.WorldReadyTimeout)
	local gameplay, weather, ocean, menuInactive = false, false, false, false
	while not ctrl._destroyed and os.clock() < telemetryDeadline do
		gameplay, weather, ocean, menuInactive = checkGameplayTelemetry()
		if gameplay and weather and ocean and menuInactive then
			break
		end
		task.wait(0.1)
	end
	if ctrl._destroyed then
		return "destroyed", true
	end
	if not (gameplay and weather and ocean and menuInactive) then
		if not menuInactive then
			noteTimeout("storm-menu-active")
		elseif not gameplay then
			noteTimeout("gameplay-active")
		elseif not weather then
			noteTimeout("weather-director")
		else
			noteTimeout("ocean-preset")
		end
	end

	-- Bounded queue settle before fade.
	setPhase(ctrl, "queue", "waiting-queue")
	setStatus(ctrl, "Lighting the harbor…", true)
	local queueOk = waitQueueSettle(ctrl, math.min(MenuBootLoader.QueueSettleTimeout, remaining()))
	if not queueOk then
		noteTimeout("queue-settle")
	end
	if ctrl._destroyed then
		return "destroyed", true
	end
	if timedOutStage ~= nil then
		return timedOutStage, true
	end
	return "game-ready", false
end

-- Title / lobby gate: wait for the y~3000 menu scene, preload its + Lighting
-- content, settle the content queue, then signal MenuSceneReady and wait for
-- MainMenuVisible before the caller fades.
local function runTitleGate(ctrl: any, deadline: number): (string, boolean)
	local timedOutStage: string? = nil
	local function noteTimeout(stage: string)
		if timedOutStage == nil then
			timedOutStage = stage
		end
		ctrl._gateTimedOut = true
	end
	local function remaining(): number
		return math.max(deadline - os.clock(), 0)
	end

	setPhase(ctrl, "title-scene", "waiting-title-scene")
	setStatus(ctrl, "Lighting the harbor…", true)

	local scene = Workspace:FindFirstChild("MenuScene")
	local sceneDeadline = math.min(deadline, os.clock() + MenuBootLoader.TitleSceneTimeout)
	while scene == nil and not ctrl._destroyed and os.clock() < sceneDeadline do
		if ctrl._arrivalMode == "Game" then
			return "switched-game", false
		end
		task.wait(0.1)
		scene = Workspace:FindFirstChild("MenuScene")
	end
	if ctrl._destroyed then
		return "destroyed", true
	end
	if ctrl._arrivalMode == "Game" then
		return "switched-game", false
	end
	if scene == nil then
		noteTimeout("title-scene")
	end

	-- Collect + preload the menu scene (Workspace.MenuScene at y~3000) and
	-- Lighting/Sky/SurfaceGui content.
	local gateItems: { any } = {}
	local seen: { [any]: boolean } = {}
	if scene ~= nil then
		MenuBootLoader.collectContent(scene, gateItems, seen)
	end
	MenuBootLoader.collectContent(Lighting, gateItems, seen)
	appendTemplateContent(gateItems, seen)
	if #gateItems > 0 then
		setPhase(ctrl, "scene-content", "preloading-scene-content")
		setStatus(ctrl, "Loading textures and meshes…", true)
		local _, contentTimedOut = preloadBatch(
			ctrl,
			gateItems,
			math.min(MenuBootLoader.ContentGateTimeout, remaining()),
			"scene-content"
		)
		if contentTimedOut then
			noteTimeout("scene-content")
		end
	end
	if ctrl._destroyed then
		return "destroyed", true
	end
	if ctrl._arrivalMode == "Game" then
		return "switched-game", false
	end

	setPhase(ctrl, "scene-queue", "waiting-queue")
	setStatus(ctrl, "Lighting the harbor…", true)
	local sceneQueueOk = waitQueueSettle(ctrl, math.min(MenuBootLoader.QueueSettleTimeout, remaining()),true)
	if not sceneQueueOk then
		noteTimeout("scene-queue")
	end
	if ctrl._destroyed then
		return "destroyed", true
	end
	if ctrl._arrivalMode == "Game" then
		return "switched-game", false
	end

	-- Connect to MainMenuVisible BEFORE firing MenuSceneReady.
	local theme = ctrl._theme
	local folder = theme.ensureHandoffSignals()
	local menuSignal = folder:FindFirstChild(theme.HandoffSignals.MainMenuVisible)
	local menuVisible = folder:GetAttribute("MainMenuVisible") == true
	local menuConnection: RBXScriptConnection? = nil
	if menuSignal ~= nil and menuSignal:IsA("BindableEvent") then
		menuConnection = menuSignal.Event:Connect(function()
			menuVisible = true
		end)
	end

	setPhase(ctrl, "handoff", "menu-scene-ready")
	setStatus(ctrl, "Lighting the harbor…", true)
	ctrl._sceneSignaled = true
	ctrl._contentGateReady = true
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

	local visibleDeadline = math.min(deadline, os.clock() + MenuBootLoader.MenuVisibleTimeout)
	while not menuVisible and not ctrl._destroyed and os.clock() < visibleDeadline do
		if ctrl._arrivalMode == "Game" then
			break
		end
		task.wait(0.05)
	end
	if menuConnection ~= nil then
		menuConnection:Disconnect()
	end
	if ctrl._destroyed then
		return "destroyed", true
	end
	if ctrl._arrivalMode == "Game" then
		return "switched-game", false
	end
	if not menuVisible then
		noteTimeout("main-menu-visible")
	end

	setPhase(ctrl, "queue", "waiting-queue")
	setStatus(ctrl, "Lighting the harbor…", true)
	local queueOk = waitQueueSettle(ctrl, math.min(MenuBootLoader.QueueSettleTimeout, remaining()),true)
	if not queueOk then
		noteTimeout("queue-settle")
	end
	if ctrl._destroyed then
		return "destroyed", true
	end
	if ctrl._arrivalMode == "Game" then
		return "switched-game", false
	end
	if timedOutStage ~= nil then
		return timedOutStage, true
	end
	return "title-ready", false
end

local function runFlow(ctrl: any, opts: any)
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
	ctrl._deadline = deadline

	local timedOutStage: string? = nil
	local function noteTimeout(stage: string)
		if timedOutStage == nil then
			timedOutStage = stage
		end
		ctrl._gateTimedOut = true
	end

	local list = ctrl._preloadList
	-- preloadBatch adds its item count to stats.total; reset before the first batch.
	ctrl._stats.total = 0
	ctrl._stats.processed = 0
	setTelemetry(ctrl, "LoadingPreloadTotal", #list)
	setTelemetry(ctrl, "LoadingPreloadDone", 0)

	-- 1. Essential preload (all MenuAssets.menu + templates + Lighting) ------
	setPhase(ctrl, "preload", "preloading-assets")
	if ctrl._variantIsBlue then
		setStatus(ctrl, "Loading textures and meshes…", true)
	end
	if ctrl._arrivalMode~="Game" and #list > 0 and preloadTimeout > 0 then
		local _, batchTimedOut = preloadBatch(
			ctrl,
			list,
			math.min(preloadTimeout, math.max(deadline - os.clock(), 0)),
			"essential"
		)
		if batchTimedOut then
			ctrl._preloadTimedOut = true
			noteTimeout("preload")
			warn("[MenuBootLoader] Essential preload timed out; continuing with content gate.")
		end
	elseif ctrl._arrivalMode~="Game" and #list > 0 then
		ctrl._preloadTimedOut = true
	end
	ctrl._preloadDone = true
	if ctrl._destroyed then
		return
	end
	if ctrl._skipped then
		ctrl._preloadAborted = true
	end
	if ctrl.elements ~= nil then
		ctrl.elements.skip.Visible = false
	end

	-- 2. Minimum display time (no 1-frame flash), bounded by deadline --------
	local minUntil = math.min(startedAt + minDisplay, deadline)
	while os.clock() < minUntil and not ctrl._destroyed and not titlePreloadCancelled(ctrl,true) do
		task.wait(0.03)
	end
	if ctrl._destroyed then
		return
	end

	-- 3. Wait for game:IsLoaded() (bounded). Skip only when explicitly
	-- non-strict (strictPreload == false + showSkip), never the default.
	if not ctrl._skipped and ctrl._arrivalMode~="Game" then
		setPhase(ctrl, "game-load", "waiting-game-loaded")
		if ctrl._arrivalMode == "Game" then
			setStatus(ctrl, "Sailing to your server…", true)
		end
		local loaded = game:IsLoaded()
		while not loaded and not ctrl._destroyed and os.clock() < deadline and not titlePreloadCancelled(ctrl,true) do
			if ctrl._arrivalMode == nil then
				local lateMode = MenuBootLoader.detectArrivalMode()
				if lateMode ~= nil then
					enterArrivalMode(ctrl, lateMode)
				end
			end
			task.wait(0.05)
			loaded = game:IsLoaded()
		end
		if ctrl._destroyed then
			return
		end
		if not loaded and ctrl._arrivalMode~="Game" then
			noteTimeout("game-loaded")
		end
	end

	if ctrl._skipped then
		completeGateAndFade(ctrl, "skipped-by-caller", false)
		return
	end

	-- 4. Late-arriving VoyageMode/VoyageRuntimeMode attributes switch an
	-- existing boot overlay to the blue arrival gate.
	if ctrl._arrivalMode == nil then
		local lateMode = MenuBootLoader.detectArrivalMode()
		if lateMode ~= nil then
			enterArrivalMode(ctrl, lateMode)
		end
	end

	if ctrl._arrivalMode == "Game" then
		local reason, timedOut = runGameArrivalGate(ctrl, deadline)
		if ctrl._destroyed then
			return
		end
		if timedOutStage ~= nil and not timedOut then
			completeGateAndFade(ctrl, timedOutStage, true)
			return
		end
		completeGateAndFade(ctrl, reason, timedOut)
		return
	end

	local reason, timedOut = runTitleGate(ctrl, deadline)
	if ctrl._destroyed then
		return
	end
	if reason == "switched-game" then
		local gameReason, gameTimedOut = runGameArrivalGate(ctrl, deadline)
		if ctrl._destroyed then
			return
		end
		completeGateAndFade(ctrl, gameReason, gameTimedOut)
		return
	end
	if timedOutStage ~= nil and not timedOut then
		completeGateAndFade(ctrl, timedOutStage, true)
		return
	end
	completeGateAndFade(ctrl, reason, timedOut)
end

-- ---------------------------------------------------------------------------
-- Controller factory + blue overlay API
-- ---------------------------------------------------------------------------

local function createController(opts: any, overlayOnly: boolean): any
	local theme = Theme
	local assets = theme.resolveAssets(opts.assets)
	local arrivalMode = normalizeArrivalMode(opts.arrivalMode)
	if arrivalMode == nil and not overlayOnly then
		arrivalMode = MenuBootLoader.detectArrivalMode()
	end
	local variant: string
	if overlayOnly or arrivalMode ~= nil then
		variant = "blue"
	elseif opts.variant ~= nil then
		variant = normalizeVariant(opts.variant)
	else
		variant = "menu"
	end
	local isBlue = variant == "blue" or arrivalMode ~= nil
	local statusLines = if isBlue then BlueStatusLines else (theme.BootStatusLines or { "Loading the voyage…" })
	local readyText = if isBlue then BlueReadyText else (theme.BootReadyText or "The harbor is ready…")
	local defaultRouteText: string? = nil
	if type(opts.routeText) == "string" and opts.routeText ~= "" then
		defaultRouteText = opts.routeText
	elseif arrivalMode == "Game" then
		defaultRouteText = "PREPARING THE VOYAGE"
	elseif arrivalMode == "Lobby" then
		defaultRouteText = "ENTERING THE CREW LOBBY"
	end
	local defaultStatus: string
	if type(opts.message) == "string" and opts.message ~= "" then
		defaultStatus = opts.message
	elseif arrivalMode == "Game" then
		defaultStatus = "Sailing to your server…"
	elseif arrivalMode == "Lobby" then
		defaultStatus = "Sailing to your crew…"
	else
		defaultStatus = statusLines[1]
	end

	local ctrl: any = {
		_theme = theme,
		_assets = assets,
		_options = opts,
		_overlayOnly = overlayOnly,
		_variant = variant,
		_variantIsBlue = variant == "blue",
		_arrivalMode = arrivalMode,
		_destroyed = false,
		_fading = false,
		_skipped = false,
		_preloadDone = false,
		_preloadAborted = false,
		_preloadTimedOut = false,
		_sceneSignaled = false,
		_progress = 0,
		_allowComplete = false,
		_statusLocked = overlayOnly or arrivalMode ~= nil,
		_contentGateReady = overlayOnly and opts.gateGameplay ~= true,
		_gateTimedOut = false,
		_gateReason = "pending",
		_phase = "init",
		_telemetryFinished = false,
		_finishReason = nil,
		_flowDone = false,
		_gateRestarted = false,
		_connections = {},
		_stats = { total = 0, processed = 0, succeeded = 0, failed = 0 },
		_statusLines = statusLines,
		_readyText = readyText,
		_statusText = defaultStatus,
		_routeText = defaultRouteText,
		_showPercent = if opts.showPercent ~= nil then opts.showPercent == true else not overlayOnly,
		_reducedMotion = opts.reducedMotion == true,
		_preloadList = if overlayOnly or (arrivalMode=="Game"and Workspace:GetAttribute("TT_GameplayExperience")=="SubmarineV12") then {} else MenuBootLoader.buildPreloadList(assets, opts),
	}
	ctrl.elements = nil
	ctrl.gui = nil
	ctrl.root = nil

	function ctrl.getBootGui()
		if ctrl._destroyed then
			return nil
		end
		return ctrl.gui
	end
	function ctrl.fadeOut(duration, destroyAfter)
		return fadeController(ctrl, duration, destroyAfter)
	end
	function ctrl.destroy()
		destroyController(ctrl)
	end
	function ctrl.getStats()
		return {
			total = ctrl._stats.total,
			processed = ctrl._stats.processed,
			succeeded = ctrl._stats.succeeded,
			failed = ctrl._stats.failed,
			skipped = ctrl._skipped,
			timedOut = ctrl._preloadTimedOut or ctrl._gateTimedOut,
			gateTimedOut = ctrl._gateTimedOut,
			variant = ctrl._variant,
			phase = ctrl._phase,
			gateReason = ctrl._gateReason,
		}
	end
	function ctrl.getLayout()
		return ctrl._layout
	end
	function ctrl.setVariant(nextVariant)
		return applyVariant(ctrl, nextVariant)
	end
	function ctrl.setStatus(text, lock)
		setStatus(ctrl, text, lock)
	end
	function ctrl.setRouteText(text)
		setRouteText(ctrl, text)
	end
	function ctrl.setProgress(fraction)
		setProgress(ctrl, fraction, true)
	end
	function ctrl.enterArrivalMode(mode)
		return enterArrivalMode(ctrl, mode)
	end
	function ctrl.showBlueOverlay(options)
		local overlayOpts = if type(options) == "table" then options else {}
		if ctrl._variant ~= "blue" then
			ctrl._preBlueVariant = ctrl._variant
		end
		applyVariant(ctrl, "blue")
		if ctrl._overlayOnly == true then
			if type(overlayOpts.message) == "string" and overlayOpts.message ~= "" then
				setStatus(ctrl, overlayOpts.message, true)
			end
			if type(overlayOpts.routeText) == "string" and overlayOpts.routeText ~= "" then
				setRouteText(ctrl, overlayOpts.routeText)
			end
			return ctrl
		end
		if ctrl._fadeTween ~= nil then
			pcall(function()
				ctrl._fadeTween:Cancel()
			end)
			ctrl._fadeTween = nil
		end
		ctrl._fading = false
		if ctrl.gui ~= nil then
			ctrl.gui.Enabled = true
		end
		if ctrl._rootIsCanvas and ctrl.root ~= nil then
			pcall(function()
				ctrl.root.GroupTransparency = 0
			end)
		end
		if ctrl._telemetryFinished then
			ctrl._telemetryFinished = false
			setTelemetry(ctrl, "LoadingFinishedReason", "")
			setTelemetry(ctrl, "LoadingFinishedAt", 0)
		end
		setRouteText(ctrl, if type(overlayOpts.routeText) == "string" then overlayOpts.routeText else "PREPARING THE VOYAGE")
		setStatus(ctrl, if type(overlayOpts.message) == "string" then overlayOpts.message else "Sailing to your server…", true)
		return ctrl
	end
	function ctrl.hideBlueOverlay(force)
		if ctrl._overlayOnly == true then
			if ctrl._gateStarted == true and force ~= true then
				return false
			end
			destroyController(ctrl)
			return true
		end
		applyVariant(ctrl, ctrl._preBlueVariant or "menu")
		setRouteText(ctrl, nil)
		return true
	end
	function ctrl.isActive()
		return not ctrl._destroyed
	end
	function ctrl.isGateReady()
		return ctrl._contentGateReady == true
	end
	return ctrl
end

-- Shows the blue-only loading overlay (same BootScreen component, no map art)
-- above the menu while a manual teleport is in flight. Returns the overlay
-- controller. opts may be a message string or:
--   { message, routeText, assets, gateGameplay = boolean, gateReason, maxWait }
function MenuBootLoader.showBlueOverlay(options: any?): any
	local opts: any
	if type(options) == "string" then
		opts = { message = options }
	elseif type(options) == "table" then
		opts = table.clone(options)
	else
		opts = {}
	end
	opts.variant = "blue"
	opts.overlayOnly = true

	local function startGate(ctrl: any)
		if opts.gateGameplay ~= true or ctrl._gateStarted == true then
			return
		end
		ctrl._gateStarted = true
		ctrl._arrivalMode = "Game"
		ctrl._contentGateReady = false
		setPhase(ctrl, "game-arrival", if type(opts.gateReason) == "string" then opts.gateReason else "waiting-voyage-started")
		task.spawn(function()
			local deadline = os.clock() + (tonumber(opts.maxWait) or MenuBootLoader.MaxWait)
			local ok, reason, timedOut = pcall(runGameArrivalGate, ctrl, deadline)
			if not ok then
				warn("[MenuBootLoader] Blue overlay gate error: " .. tostring(reason))
				completeGateAndFade(ctrl, "error", true)
			else
				completeGateAndFade(ctrl, reason, timedOut)
			end
		end)
	end

	if blueOverlay ~= nil and not blueOverlay._destroyed then
		if type(opts.message) == "string" and opts.message ~= "" then
			setStatus(blueOverlay, opts.message, true)
		end
		if type(opts.routeText) == "string" and opts.routeText ~= "" then
			setRouteText(blueOverlay, opts.routeText)
		end
		startGate(blueOverlay)
		return blueOverlay
	end

	local ctrl = createController(opts, true)
	local okBuild, guiOrErr = pcall(function()
		return buildScreen(ctrl, ctrl._theme, ctrl._assets, opts)
	end)
	if not okBuild or guiOrErr == nil then
		warn("[MenuBootLoader] Could not build blue overlay: " .. tostring(guiOrErr))
		return nil
	end
	ctrl.gui = guiOrErr
	ctrl.gui.Name = "BlueLoadingOverlay"
	ctrl.gui.DisplayOrder = 1100
	ctrl.gui.Parent = playerGui
	blueOverlay = ctrl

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
	setRouteText(ctrl, ctrl._routeText or "PREPARING THE VOYAGE")
	setStatus(ctrl, ctrl._statusText or "Sailing to your server…", true)
	setTelemetry(ctrl, "LoadingVariant", "blue")
	setTelemetry(ctrl, "LoadingPreloadTotal", 0)
	setTelemetry(ctrl, "LoadingPreloadDone", 0)
	setTelemetry(ctrl, "LoadingGateTimedOut", false)
	setTelemetry(ctrl, "LoadingFinishedReason", "")
	setTelemetry(ctrl, "LoadingFinishedAt", 0)
	if opts.gateGameplay == true then
		setPhase(ctrl, "game-arrival", if type(opts.gateReason) == "string" then opts.gateReason else "waiting-voyage-started")
		setRouteText(ctrl, if type(opts.routeText) == "string" then opts.routeText else "PREPARING THE VOYAGE")
		setStatus(ctrl, if type(opts.message) == "string" then opts.message else "Sailing to your server…", true)
		startGate(ctrl)
	else
		setPhase(ctrl, "teleport", if type(opts.gateReason) == "string" then opts.gateReason else "manual-teleport")
	end
	return ctrl
end

-- Hides/destroys the standalone blue teleport overlay (no-op when absent).
-- An overlay that was promoted to the gameplay arrival gate keeps running and
-- fades itself once gameplay is ready unless `force == true`.
function MenuBootLoader.hideBlueOverlay(force: any?): boolean
	if blueOverlay == nil or blueOverlay._destroyed then
		blueOverlay = nil
		return false
	end
	if blueOverlay._gateStarted == true and force ~= true then
		return false
	end
	local ctrl = blueOverlay
	blueOverlay = nil
	pcall(function()
		recordFinishedTelemetry(ctrl, ctrl._finishReason or "overlay-hidden")
	end)
	destroyController(ctrl)
	return true
end

MenuBootLoader.clearBlueOverlay = MenuBootLoader.hideBlueOverlay

function MenuBootLoader.setVariant(variant: any): string
	local ctrl = active
	if ctrl == nil or ctrl._destroyed then
		local overlayCtrl = blueOverlay
		if overlayCtrl ~= nil and not overlayCtrl._destroyed then
			return applyVariant(overlayCtrl, variant)
		end
		return normalizeVariant(variant)
	end
	return applyVariant(ctrl, variant)
end

function MenuBootLoader.enterArrivalMode(mode: any): boolean
	local resolved = normalizeArrivalMode(mode)
	if resolved == nil then
		return false
	end
	if active ~= nil and not active._destroyed then
		return enterArrivalMode(active, resolved)
	end
	if blueOverlay ~= nil and not blueOverlay._destroyed then
		return enterArrivalMode(blueOverlay, resolved)
	end
	return false
end

-- Ensures the game-arrival gate is running for the active boot controller (or
-- the blue overlay) even when Game mode arrives late — e.g. during the final
-- fade or after the title flow already finished. Safe to call repeatedly.
function MenuBootLoader.ensureGameArrivalGate(options: any?): boolean
	local gateOpts: any = {
		message = "Sailing to your server…",
		routeText = "PREPARING THE VOYAGE",
		gateGameplay = true,
		gateReason = "gameplay-arrival",
	}
	if type(options) == "table" then
		for key, value in pairs(options) do
			gateOpts[key] = value
		end
	end
	local ctrl = active
	if ctrl ~= nil and not ctrl._destroyed then
		if ctrl._arrivalMode ~= "Game" then
			return false
		end
		if ctrl._flowDone == true and ctrl._gateRestarted ~= true then
			ctrl._gateRestarted = true
			task.spawn(function()
				local deadline = os.clock() + (tonumber(ctrl._options.maxWait) or MenuBootLoader.MaxWait)
				local ok, reason, timedOut = pcall(runGameArrivalGate, ctrl, deadline)
				if not ok then
					warn("[MenuBootLoader] Late game gate error: " .. tostring(reason))
					completeGateAndFade(ctrl, "error", true)
				else
					completeGateAndFade(ctrl, reason, timedOut)
				end
			end)
			return true
		end
		return ctrl._flowDone ~= true
	end
	if blueOverlay ~= nil and not blueOverlay._destroyed then
		if blueOverlay._gateStarted == true then
			return true
		end
		return MenuBootLoader.showBlueOverlay(gateOpts) ~= nil
	end
	return MenuBootLoader.showBlueOverlay(gateOpts) ~= nil
end



--[[
	Builds and shows the boot screen, removes the default Roblox loading screen,
	then drives the bounded preload -> handoff -> fade flow.

	options:
	  assets = { [semanticKey] = number | "rbxassetid://..." }  (see MenuTheme.AssetKeys)
	  audio = { ids/strings/Instances }   menu audio to preload (optional)
	  preloadList = { ... }               extra essential preload items (optional)
	  imageKeys = { ... }                 override essential image keys (optional; default = all assets)
	  templates = true                    collect the 5 menu template MeshPart/SurfaceAppearance content
	  lighting = true                     collect Lighting/Sky content
	  contentRoots = { Instance }         extra content trees to preload
	  variant = "menu" | "blue"           blue = midnight/deep-teal backdrop only
	  arrivalMode = "Game" | "Lobby"      reserved-server arrival (forces blue + arrival gate)
	  routeText = "..."                   optional caption above the route track
	  maxWait = 150                       hard emergency cap before safe handoff (seconds)
	  preloadTimeout = 120                cap on the essential preload batch (seconds)
	  minDisplayTime = 0.8                minimum visible time (seconds)
	  reducedMotion = false
	  overlayBranding = true|false|nil    nil = auto (show only without close-up or in portrait)
	  onSkip = function() ... end         optional UI sound hook (only when showSkip + strictPreload=false)

	Returns the boot controller (also reachable through module functions).
]]
function MenuBootLoader.start(options: any?): any
	local opts = if type(options) == "table" then options else {}

	-- Idempotent: never stack two boot screens.
	if active ~= nil and not active._destroyed and active.gui ~= nil and active.gui.Parent ~= nil then
		return active
	end

	local ctrl = createController(opts, false)
	local theme = ctrl._theme

	-- Telemetry is published from the first frame so QA can poll it.
	setTelemetry(ctrl, "LoadingVariant", ctrl._variant)
	setTelemetry(ctrl, "LoadingPreloadTotal", #ctrl._preloadList)
	setTelemetry(ctrl, "LoadingPreloadDone", 0)
	setTelemetry(ctrl, "LoadingPhase", "init")
	setTelemetry(ctrl, "LoadingGateReason", "pending")
	setTelemetry(ctrl, "LoadingGateTimedOut", false)
	setTelemetry(ctrl, "LoadingFinishedReason", "")
	setTelemetry(ctrl, "LoadingFinishedAt", 0)
	setTelemetry(ctrl, "LoadingStatusText", ctrl._statusText)

	-- Build the ScreenGui before touching the default loading screen.
	local okBuild, guiOrErr = pcall(function()
		return buildScreen(ctrl, theme, ctrl._assets, opts)
	end)
	if not okBuild or guiOrErr == nil then
		warn("[MenuBootLoader] Could not build BootScreen: " .. tostring(guiOrErr))
		ctrl._contentGateReady = true
		pcall(function()
			ReplicatedFirst:RemoveDefaultLoadingScreen()
		end)
		local folder = theme.ensureHandoffSignals()
		pcall(function()
			folder:SetAttribute("MenuSceneReady", true)
		end)
		local sceneEvent = folder:FindFirstChild(theme.HandoffSignals.SceneReady)
		if sceneEvent and sceneEvent:IsA("BindableEvent") then
			pcall(function()
				sceneEvent:Fire()
			end)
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

	-- Drive the async gate + handoff flow on its own thread.
	task.spawn(function()
		local okFlow, flowErr = pcall(runFlow, ctrl, opts)
		ctrl._flowDone = true
		if not okFlow and not ctrl._destroyed then
			warn("[MenuBootLoader] Boot flow error: " .. tostring(flowErr))
			ctrl._finishReason = "flow-error"
			completeGateAndFade(ctrl, "flow-error", true)
		end
	end)

	return ctrl
end

return MenuBootLoader
