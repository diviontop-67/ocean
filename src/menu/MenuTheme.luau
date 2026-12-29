--!nonstrict
--[[
	MenuTheme - TEMPEST TIDE menu design tokens (single source of truth).

	Shared by:
	  * MenuBootLoader (ReplicatedFirst.LocalScript bootstrap)  -> Stage 1 boot screen
	  * MenuUI         (client main-menu controller)            -> Stage 3 menu GUI

	Contains ONLY data and small pure helpers; it never builds ScreenGuis.
	Keep this module dependency-free and lean because copies run in ReplicatedFirst.

	Fixed palette (do not introduce colours outside this table):
	  Midnight #071A20          Deep teal #102B31          Dark wood #241B18
	  Secondary wood #493329    Parchment shadow #8F7C5B   Parchment base #D8C8A4
	  Parchment highlight #E7D9B9  Main ink #29221B        Muted ink #5B4C38
	  Aged gold #9A702F         Light antique gold #D6B36C Warm amber #C8783E
	  Cool moon teal #668B95
]]

local ReplicatedFirst = game:GetService("ReplicatedFirst")

local MenuTheme = {}

MenuTheme.Version = "1.0.0"

-- Both title rendering and loading must agree on the exact, unique, direct
-- production hero. A similarly named legacy model is not a fallback.
function MenuTheme.resolveTitleHero(storage: Instance, name: string): (Model | BasePart)?
	if name ~= "MenuGuppyModel" and name ~= "MenuAquariumModel" then return nil end
	local function unique(parent: Instance?, childName: string): Instance?
		if parent == nil then return nil end
		local found: Instance? = nil
		for _, child in ipairs(parent:GetChildren()) do
			if child.Name == childName then
				if found ~= nil then return nil end
				found = child
			end
		end
		return found
	end
	local folder: Instance? = storage
	for _, step in ipairs({"TempestTide", "V12", "Templates"}) do
		folder = unique(folder, step)
		if not folder or not folder:IsA("Folder") then return nil end
	end
	local hero = unique(folder, name)
	return if hero and (hero:IsA("Model") or hero:IsA("BasePart")) then hero else nil
end

-- ---------------------------------------------------------------------------
-- Palette
-- ---------------------------------------------------------------------------

MenuTheme.Hex = {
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

local function hexToColor3(hex: string): Color3
	local clean = string.gsub(hex, "#", "")
	local ok, color = pcall(function()
		return Color3.fromHex("#" .. clean)
	end)
	if ok and typeof(color) == "Color3" then
		return color
	end
	local r = tonumber(string.sub(clean, 1, 2), 16) or 0
	local g = tonumber(string.sub(clean, 3, 4), 16) or 0
	local b = tonumber(string.sub(clean, 5, 6), 16) or 0
	return Color3.new(r / 255, g / 255, b / 255)
end

MenuTheme.Palette = {}
for name, hex in pairs(MenuTheme.Hex) do
	MenuTheme.Palette[name] = hexToColor3(hex)
end

-- Optional pre-mixed variants derived strictly from palette tokens.
MenuTheme.Palette.Transparent = Color3.new(0, 0, 0)

-- ---------------------------------------------------------------------------
-- Typography (built-in Roblox serif; live text is never a custom font)
-- ---------------------------------------------------------------------------

-- Primary: Font.fromEnum(Enum.Font.Garamond) via FontFace (feature-detected).
-- Fallback: legacy `.Font = Enum.Font.Garamond` (or Bodoni if Garamond is absent).
do
	local okFace, face = pcall(function()
		return Font.fromEnum(Enum.Font.Garamond)
	end)
	MenuTheme.FontFace = (okFace and face ~= nil) and face or nil

	local okGaramond, garamond = pcall(function()
		return Enum.Font.Garamond
	end)
	if okGaramond and garamond ~= nil then
		MenuTheme.FallbackFont = garamond
	else
		local okBodoni, bodoni = pcall(function()
			return Enum.Font.Bodoni
		end)
		MenuTheme.FallbackFont = (okBodoni and bodoni ~= nil) and bodoni or Enum.Font.SourceSans
	end
end

-- Applies the Roblox serif to any TextLabel / TextButton / TextBox.
function MenuTheme.applyFont(instance: Instance, textSize: number?): Instance
	if textSize ~= nil then
		pcall(function()
			(instance :: any).TextSize = textSize
		end)
	end
	if MenuTheme.FontFace ~= nil then
		local ok = pcall(function()
			(instance :: any).FontFace = MenuTheme.FontFace
		end)
		if ok then
			return instance
		end
	end
	pcall(function()
		(instance :: any).Font = MenuTheme.FallbackFont
	end)
	return instance
end

-- sizes are in logical pixels at the reference board scale (see Layout).
-- "touchFloor" is the smallest physical px size the MenuUI layout should honour
-- when UIScale < 1 (mobile readability).
MenuTheme.Typography = {
	logo = {
		kind = "image",
		assetKey = "menu_logo",
		fallbackText = "TEMPEST TIDE",
		aspectRatio = 6.78,
		fallbackSizes = { desktop = 46, compact = 32, portrait = 36 },
	},
	boardHeading = {
		token = "MutedInk",
		sizes = { desktop = 20, compact = 20, portrait = 18 },
		note = "18-22 px Garamond board heading (chart your course)",
	},
	menuOption = {
		token = "MainInk",
		selectedToken = "LightAntiqueGold",
		sizes = { desktop = 30, compact = 27, portrait = 26 },
		touchFloor = 22,
		note = "25-30 px main options; >= 21-22 px on mobile",
	},
	secondary = {
		token = "MainInk",
		sizes = { desktop = 24, compact = 21, portrait = 22 },
		touchFloor = 20,
		note = "22-26 px secondary labels / settings rows",
	},
	panelHeading = {
		token = "MainInk",
		sizes = { desktop = 32, compact = 26, portrait = 27 },
		note = "Settings / Credits page titles",
	},
	tagline = {
		token = "MutedInk",
		sizes = { desktop = 15, compact = 13, portrait = 14 },
		note = "Subtitle under the wordmark",
	},
	mapNotation = {
		token = "MutedInk",
		sizes = { desktop = 13, compact = 14, portrait = 12 },
		note = "12-15 px tiny map notation / hints / slider values",
	},
	version = {
		token = "MutedInk",
		sizes = { desktop = 12, compact = 13, portrait = 12 },
		note = "11-13 px version label",
	},
	bootStatus = {
		token = "MainInk",
		sizes = { desktop = 19, compact = 17, portrait = 18 },
	},
	bootTagline = {
		token = "MutedInk",
		sizes = { desktop = 14, compact = 13, portrait = 13 },
	},
	bootPercent = {
		token = "MutedInk",
		sizes = { desktop = 12, compact = 13, portrait = 12 },
	},
}

function MenuTheme.fontSize(token: string, mode: string?): number
	local entry = MenuTheme.Typography[token]
	if not entry or not entry.sizes then
		return 16
	end
	return entry.sizes[mode or "desktop"] or entry.sizes.desktop or 16
end

function MenuTheme.color(tokenName: string?): Color3
	if tokenName and MenuTheme.Palette[tokenName] then
		return MenuTheme.Palette[tokenName]
	end
	return MenuTheme.Palette.MainInk
end

-- ---------------------------------------------------------------------------
-- Contrast pairs (WCAG 2.x relative-luminance ratios, computed at load)
-- ---------------------------------------------------------------------------

local function channelLuminance(c: number): number
	if c <= 0.03928 then
		return c / 12.92
	end
	return ((c + 0.055) / 1.055) ^ 2.4
end

function MenuTheme.contrastRatio(hexA: string, hexB: string): number
	local function lum(hex: string): number
		local clean = string.gsub(hex, "#", "")
		local r = (tonumber(string.sub(clean, 1, 2), 16) or 0) / 255
		local g = (tonumber(string.sub(clean, 3, 4), 16) or 0) / 255
		local b = (tonumber(string.sub(clean, 5, 6), 16) or 0) / 255
		return 0.2126 * channelLuminance(r) + 0.7152 * channelLuminance(g) + 0.0722 * channelLuminance(b)
	end
	local la, lb = lum(hexA), lum(hexB)
	local hi, lo = math.max(la, lb), math.min(la, lb)
	return (hi + 0.05) / (lo + 0.05)
end

MenuTheme.ContrastPairs = {
	{
		name = "normalOption",
		fg = "MainInk",
		bg = "ParchmentBase",
		usage = "Unselected menu option on parchment board",
	},
	{
		name = "heading",
		fg = "MainInk",
		bg = "ParchmentHighlight",
		usage = "Logo fallback / bright parchment highlights",
	},
	{
		name = "mapNotation",
		fg = "MutedInk",
		bg = "ParchmentBase",
		usage = "Tagline, hints, version, tiny map notation",
	},
	{
		name = "selectedOption",
		fg = "LightAntiqueGold",
		bg = "DarkWood",
		usage = "Hover / gamepad-selected option (gold on dark wood)",
	},
	{
		name = "woodOnParchment",
		fg = "DarkWood",
		bg = "ParchmentBase",
		usage = "Strong secondary text / inline icons",
	},
	{
		name = "bootText",
		fg = "ParchmentBase",
		bg = "Midnight",
		usage = "Boot close-up contrast check",
	},
	{
		name = "bootTextTeal",
		fg = "ParchmentBase",
		bg = "DeepTeal",
		usage = "Boot close-up on teal fallback backdrop",
	},
	{
		name = "amberAccent",
		fg = "WarmAmber",
		bg = "DarkWood",
		usage = "Lantern glow accents (non-text)",
	},
	{
		name = "moonAccent",
		fg = "CoolMoonTeal",
		bg = "Midnight",
		usage = "Moon / sea accents (non-text)",
	},
	{
		name = "agedGoldOnParchment",
		fg = "AgedGold",
		bg = "ParchmentBase",
		usage = "Ornament lines ONLY - fails text contrast (never small text)",
	},
}
for _, pair in ipairs(MenuTheme.ContrastPairs) do
	pair.ratio = MenuTheme.contrastRatio(MenuTheme.Hex[pair.fg], MenuTheme.Hex[pair.bg])
end

-- ---------------------------------------------------------------------------
-- Spacing & layout
-- ---------------------------------------------------------------------------

MenuTheme.Spacing = {
	xs = 4,
	sm = 6,
	md = 10,
	lg = 16,
	xl = 24,
	xxl = 36,
	buttonGap = { desktop = 10, compact = 4, portrait = 9 },
	buttonHeight = { desktop = 52, compact = 46, portrait = 52 },
	touchMinTarget = 44,
}

MenuTheme.Breakpoints = {
	portraitAspect = 1.08, -- h > w * 1.08 -> portrait
	portraitWidth = 520,
	desktopMinWidth = 1000,
	desktopMinHeight = 600,
}

-- Design canvas per mode (logical px). MenuBoard keeps a fixed aspect per mode;
-- its inner canvas is sized boardPx / uiScale so text lands inside spec ranges.
MenuTheme.Layout = {
	designReference = {
		desktop = Vector2.new(1152, 789),
		compact = Vector2.new(560, 384),
		portrait = Vector2.new(360, 545),
	},
	boardAspect = {
		-- Matches the ornate 3D HeroBoard outer frame (19.186 x 14.0 studs = 1.37:1);
		-- the live title overlay is projected from the 3D board and inherits this aspect.
		desktop = 1.37,
		compact = 1.37,
		portrait = 0.66,
	},
	boardMaxSize = {
		desktop = Vector2.new(1320, 900),
		compact = Vector2.new(760, 520),
		portrait = Vector2.new(720, 1100),
	},
	boardMinSize = Vector2.new(300, 200),
	-- Mobile readability floors (physical px) enforced through the design canvas.
	touchMinTarget = 44,
	phoneMinTarget = 46,
	uiScaleMin = { desktop = 0.86, compact = 0.9, portrait = 0.86 },
	uiScaleMax = { desktop = 1.4, compact = 1.35, portrait = 1.4 },
}

local function clamp(value: number, lo: number, hi: number): number
	return math.max(lo, math.min(hi, value))
end

MenuTheme.clamp = clamp

--[[
	Computes the responsive board box for a viewport.

	16:9 desktop: width 56-66% / height 68-80% of the core-UI safe area
	              (about 0.59 x 0.76 of the safe area with a 58 px top bar).
	Portrait:     taller/narrower board (width <= 94%, height <= 86%).
	Compact:      short landscape windows / phones (height ~86%, width 52-72%).

	Returns:
	  mode        "desktop" | "compact" | "portrait"
	  widthPx, heightPx, widthScale, heightScale  (safe-area-relative)
	  aspect      board aspect ratio
	  uiScale     UIScale applied to the board's design canvas
	  canvasW/H   design canvas size in logical px (= boardPx / uiScale)
	  ref         designReference for the mode
]]
function MenuTheme.computeBoardLayout(viewportSize: Vector2): any
	local w = math.max(viewportSize.X, 1)
	local h = math.max(viewportSize.Y, 1)
	local bp = MenuTheme.Breakpoints
	local portrait = (h > w * bp.portraitAspect) or (w < bp.portraitWidth)

	local mode: string
	local aspect: number
	local widthFrac: number
	if portrait then
		mode = "portrait"
		aspect = MenuTheme.Layout.boardAspect.portrait
		widthFrac = math.min(0.94, 0.86 * (h / w) * aspect)
	elseif w < bp.desktopMinWidth or h < bp.desktopMinHeight then
		mode = "compact"
		aspect = MenuTheme.Layout.boardAspect.compact
		widthFrac = clamp(0.86 * aspect * h / w, 0.52, 0.72)
	else
		mode = "desktop"
		aspect = MenuTheme.Layout.boardAspect.desktop
		widthFrac = clamp(0.76 * aspect * h / w, 0.56, 0.66)
	end

	local maxSize = MenuTheme.Layout.boardMaxSize[mode]
	local minSize = MenuTheme.Layout.boardMinSize
	local widthPx = clamp(widthFrac * w, minSize.X, maxSize.X)
	local heightPx = widthPx / aspect
	if heightPx > maxSize.Y then
		heightPx = maxSize.Y
		widthPx = heightPx * aspect
	end
	if heightPx < minSize.Y then
		heightPx = minSize.Y
		widthPx = heightPx * aspect
	end

	local ref = MenuTheme.Layout.designReference[mode]
	local uiScale = clamp(widthPx / ref.X, MenuTheme.Layout.uiScaleMin[mode], MenuTheme.Layout.uiScaleMax[mode])

	return {
		mode = mode,
		portrait = portrait,
		widthPx = widthPx,
		heightPx = heightPx,
		widthScale = widthPx / w,
		heightScale = heightPx / h,
		aspect = aspect,
		uiScale = uiScale,
		canvasW = widthPx / uiScale,
		canvasH = heightPx / uiScale,
		ref = ref,
		viewport = Vector2.new(w, h),
	}
end

-- ---------------------------------------------------------------------------
-- Motion
-- ---------------------------------------------------------------------------

MenuTheme.Motion = {
	fast = 0.12,
	normal = 0.2,
	slow = 0.32,
	stagger = 0.07,
	fadeOut = 0.35,
	voyageFade = 1.0,
	hoverScale = 1.015,
	pressedScale = 0.985,
	revealStartScale = 0.98,
}

-- Returns duration 0 when reduced motion is on (callers then set final state).
function MenuTheme.duration(baseDuration: number, reducedMotion: boolean?): number
	if reducedMotion then
		return 0
	end
	return baseDuration
end

function MenuTheme.tweenInfo(baseDuration: number, reducedMotion: boolean?, style: Enum.EasingStyle?, direction: Enum.EasingDirection?): TweenInfo
	return TweenInfo.new(
		MenuTheme.duration(baseDuration, reducedMotion),
		style or Enum.EasingStyle.Quad,
		direction or Enum.EasingDirection.Out
	)
end

function MenuTheme.staggerDelay(index: number, baseStagger: number?, reducedMotion: boolean?): number
	if reducedMotion then
		return 0
	end
	return math.max(index - 1, 0) * (baseStagger or MenuTheme.Motion.stagger)
end

-- ---------------------------------------------------------------------------
-- Semantic asset keys (manifest from MenuArtAssets -> _asset_ids_menu.json)
-- ---------------------------------------------------------------------------

MenuTheme.AssetKeys = {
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
	"menu_panel_paper",
	"ui_border_corner_tl",
	"ui_border_corner_tr",
	"ui_border_corner_bl",
	"ui_border_corner_br",
	"ui_border_bar_top",
	"ui_border_bar_bottom",
	"ui_border_bar_left",
	"ui_border_bar_right",
	"ui_border_medallion",
	"ui_arrow_left",
	"ui_arrow_right",
}

-- Image keys the boot loader preloads as essential (Stage 1 close-up set).
MenuTheme.BootImageKeys = {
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

-- Defaults stay nil: the main controller / tiny ReplicatedFirst LocalScript pass
-- the manifest IDs via `assets = {...}` (numbers or "rbxassetid://..." strings).
-- Any nil key cleanly falls back to palette colours + drawn ornaments.
MenuTheme.DefaultAssets = {
	menu_logo = nil,
	menu_emblem = nil,
	menu_parchment_base = nil,
	menu_cartography = nil,
	menu_route_line = nil,
	menu_compass_marker = nil,
	menu_loading_seal = nil,
	menu_button_divider = nil,
	menu_button_selection = nil,
	menu_frame_ornament = nil,
	menu_closeup_bg = nil,
	menu_vignette = nil,
	menu_panel_paper = nil,
	ui_border_corner_tl = nil,
	ui_border_corner_tr = nil,
	ui_border_corner_bl = nil,
	ui_border_corner_br = nil,
	ui_border_bar_top = nil,
	ui_border_bar_bottom = nil,
	ui_border_bar_left = nil,
	ui_border_bar_right = nil,
	ui_border_medallion = nil,
	ui_arrow_left = nil,
	ui_arrow_right = nil,
}

MenuTheme.AssetUsage = {
	menu_logo = "Illustrated TEMPEST TIDE wordmark (transparent). Boot GameTitleLogo + menu TitleLogoImage.",
	menu_emblem = "Small storm-compass emblem. Boot SmallGameEmblem + menu corner ornament.",
	menu_parchment_base = "Aged parchment texture. MenuBoard.ParchmentImage.",
	menu_cartography = "Faint map markings overlay. MenuBoard.CartographyOverlay + boot fallback board.",
	menu_route_line = "Dashed route segment. Boot RouteLine track art.",
	menu_compass_marker = "Brass compass marker travelling the boot RouteLine.",
	menu_loading_seal = "Seal ornament near the boot progress bar (optional).",
	menu_button_divider = "Divider under unselected menu options / board divider.",
	menu_button_selection = "Marker shown under the hovered / focused option.",
	menu_frame_ornament = "Carved wood/brass frame overlay for the menu board.",
	menu_closeup_bg = "1920x1080 loading close-up backdrop. Boot ParchmentCloseup.",
	menu_vignette = "Edge vignette for boot + menu background.",
	menu_panel_paper = "Organic coffee-stained wrinkled parchment backdrop (opaque RGB). Settings/Credits panel Paper ImageLabel + any voyage panel paper.",
	ui_border_corner_tl = "Ornate dark-wood corner (top-left) with aged-brass bracket, rivets and carved wave scroll. MainMenuGui.BorderOverlay (non-interactive, behind board).",
	ui_border_corner_tr = "Ornate dark-wood corner (top-right), mirror of TL. MainMenuGui.BorderOverlay.",
	ui_border_corner_bl = "Ornate dark-wood corner (bottom-left), mirror of TL. MainMenuGui.BorderOverlay.",
	ui_border_corner_br = "Ornate dark-wood corner (bottom-right), mirror of TL. MainMenuGui.BorderOverlay.",
	ui_border_bar_top = "Carved dark-wood + aged-gold top frame bar (stretched between top corners). MainMenuGui.BorderOverlay.",
	ui_border_bar_bottom = "Carved dark-wood + aged-gold bottom frame bar. MainMenuGui.BorderOverlay.",
	ui_border_bar_left = "Carved dark-wood + aged-gold left frame bar. MainMenuGui.BorderOverlay.",
	ui_border_bar_right = "Carved dark-wood + aged-gold right frame bar. MainMenuGui.BorderOverlay.",
	ui_border_medallion = "Central compass-star medallion in aged brass on dark wood; top-centre of the screen border.",
}

function MenuTheme.resolveAsset(value: any): string?
	if value == nil then
		return nil
	end
	local kind = typeof(value)
	if kind == "number" then
		if value <= 0 then
			return nil
		end
		return "rbxassetid://" .. tostring(math.floor(value))
	end
	if kind == "string" then
		local trimmed = string.match(value, "^%s*(.-)%s*$") or ""
		if trimmed == "" then
			return nil
		end
		if string.match(trimmed, "^rbxassetid://") or string.match(trimmed, "^rbxasset://") or string.match(trimmed, "^https?://") then
			return trimmed
		end
		local digits = string.match(trimmed, "^(%d+)$")
		if digits then
			return "rbxassetid://" .. digits
		end
		return trimmed
	end
	return nil
end

-- Merges caller overrides over DefaultAssets and normalises values to URIs.
function MenuTheme.resolveAssets(overrides: any): { [string]: string? }
	local result = {}
	local overrideTable = if type(overrides) == "table" then overrides else {}
	for _, key in ipairs(MenuTheme.AssetKeys) do
		local raw = overrideTable[key]
		if raw == nil then
			raw = MenuTheme.DefaultAssets[key]
		end
		result[key] = MenuTheme.resolveAsset(raw)
	end
	return result
end

-- Non-throwing image assignment with a content-URI fallback for newer clients.
function MenuTheme.applyImage(object: any, uri: string?): boolean
	if uri == nil or uri == "" then
		return false
	end
	local ok = pcall(function()
		object.Image = uri
	end)
	if ok then
		return true
	end
	local okContent = pcall(function()
		object.ImageContent = Content.fromUri(uri)
	end)
	return okContent
end

-- ---------------------------------------------------------------------------
-- Handoff signals (ReplicatedFirst.HandoffSignals)
-- ---------------------------------------------------------------------------

MenuTheme.HandoffFolderName = "HandoffSignals"
MenuTheme.HandoffSignals = {
	SceneReady = "MenuSceneReady",
	MainMenuVisible = "MainMenuVisible",
}

-- Creates ReplicatedFirst.HandoffSignals.{MenuSceneReady,MainMenuVisible} if absent.
function MenuTheme.ensureHandoffSignals(parent: Instance?): Folder
	local host = parent or ReplicatedFirst
	local folder = host:FindFirstChild(MenuTheme.HandoffFolderName)
	if folder == nil then
		folder = Instance.new("Folder")
		folder.Name = MenuTheme.HandoffFolderName
		folder.Parent = host
	end
	for _, name in ipairs({ MenuTheme.HandoffSignals.SceneReady, MenuTheme.HandoffSignals.MainMenuVisible }) do
		if folder:FindFirstChild(name) == nil then
			local event = Instance.new("BindableEvent")
			event.Name = name
			event.Parent = folder
		end
	end
	return folder :: Folder
end

function MenuTheme.getHandoffSignal(name: string, createIfMissing: boolean?): BindableEvent?
	local folder = ReplicatedFirst:FindFirstChild(MenuTheme.HandoffFolderName)
	if folder == nil then
		if createIfMissing == false then
			return nil
		end
		folder = MenuTheme.ensureHandoffSignals()
	end
	local event = folder:FindFirstChild(name)
	if event == nil then
		if createIfMissing == false then
			return nil
		end
		MenuTheme.ensureHandoffSignals()
		event = folder:FindFirstChild(name)
	end
	return if event and event:IsA("BindableEvent") then event else nil
end

-- ---------------------------------------------------------------------------
-- Original credits copy (CreditsPanel + docs)
-- ---------------------------------------------------------------------------

MenuTheme.CreditsTitle = "TEMPEST TIDE"
MenuTheme.CreditsSubtitle = "A Stormbound Voyage"
MenuTheme.CreditsLines = {
	"An original storm-ocean voyage built for this Roblox experience.",
	"",
	"DESIGN, ENGINEERING & BUILD",
	"Original project work: storm ocean renderer, weather, lighting, harbor title set, interface and loading sequence.",
	"",
	"ART & WORDMARK",
	"Original generated artwork: illustrated wordmark, storm-compass emblem,",
	"aged parchment, cartography overlays and ornaments.",
	"Palette: Midnight, Deep Teal, Dark Wood, Parchment, Aged Gold.",
	"Type reference for static mockups: Cinzel, Cormorant Garamond and",
	"EB Garamond (SIL Open Font License 1.1). Live UI uses Roblox Garamond.",
	"",
	"AUDIO",
	"Original menu mix assembled for this project from licensed recordings.",
	"",
	"ENGINE & PLATFORM",
	"Roblox Studio and the Roblox engine (c) Roblox Corporation.",
	"",
	"No third-party franchise characters, logos, maps or emblems are used.",
	"",
	"Fair winds to every sailor who braves the Tempest Tide.",
}
MenuTheme.CreditsPlainText = table.concat(MenuTheme.CreditsLines, "\n")

-- ---------------------------------------------------------------------------
-- Boot copy
-- ---------------------------------------------------------------------------

MenuTheme.BootStatusLines = {
	"Charting the waters…",
	"Preparing the harbor…",
	"Raising the sails…",
	"Loading the voyage…",
}
MenuTheme.BootReadyText = "The harbor is ready…"
MenuTheme.BootSkipText = "Skip"
MenuTheme.BootLogoFallback = "TEMPEST TIDE"
MenuTheme.BootTagline = "A Stormbound Voyage"

return MenuTheme
