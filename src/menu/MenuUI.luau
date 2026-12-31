--!nonstrict
--[[
	MenuUI - TEMPEST TIDE Stage 3 title-screen interface (runtime-built 2D layer).

	Builds `MainMenuGui` from scratch under PlayerGui (no Studio-authored GUI
	objects) using MenuTheme palette tokens and Roblox's built-in Garamond serif.

	Hierarchy:
		MainMenuGui (ScreenGui, DisplayOrder 20, ScreenInsets CoreUISafeInsets)
		├── SafeProbe                 invisible; measures the core-UI safe insets
		├── BackgroundVignette        menu_vignette (or Midnight gradient), full bleed
		├── MenuBoard                 parchment board (UIScale layout canvas)
		│   ├── BoardShadow
		│   ├── ParchmentImage        menu_parchment_base (or palette parchment)
		│   ├── CartographyOverlay    menu_cartography (optional)
		│   ├── BoardFrame             wood border + optional menu_frame_ornament
		│   ├── TitleLogoImage        menu_logo (or Garamond "TEMPEST TIDE")
		│   ├── TaglineLabel          "A Stormbound Voyage"
		│   ├── Divider                menu_button_divider or drawn rule
		│   ├── BoardHeading          "Chart your course" (desktop + portrait)
		│   ├── MenuOptions            UIListLayout, AutomaticSize Y
		│   │   ├── BeginVoyageButton
		│   │   ├── ContinueButton    hidden when there is no save
		│   │   ├── SettingsButton
		│   │   └── CreditsButton
		│   ├── VersionLabel
		│   ├── SettingsPanel          Opaque coffee-paper sheet: Music/Effects/Ambience sliders,
		│   │                          Graphics + Wave Sound cycles, Camera sensitivity,
		│   │                          Reduced motion, Subtitles, Close
		│   └── CreditsPanel           Opaque coffee-paper sheet: original project credits, Close
		└── TransitionOverlay         Midnight fade + gold RouteWipe + "Raising the sails…"

	Button visual language:
		normal    MainInk text on transparent / parchment, faint divider
		selected  LightAntiqueGold #D6B36C text on DarkWood #241B18 backing (0.06 transp),
		          SelectionMarker visible, SelectionStroke faint gold, UIScale 1.015
		pressed   UIScale 0.985 and solid dark wood backing
	All buttons use Activated + AutoButtonColor=false + Selectable=true, are
	touch-sized (>= 44 physical px), and participate in an explicit gamepad
	selection chain (Begin -> Continue -> Settings -> Credits, wrapping).

	Events (BindableEvent children of MainMenuGui, names end in "Event"):
		BeginVoyageEvent, ContinueRequestedEvent, SettingsChangedEvent,
		OptionsRevealedEvent, TransitionCompletedEvent, SettingsOpenedEvent,
		CreditsOpenedEvent, PanelsClosedEvent, MenuShownEvent
	Callbacks (options):
		onUiSound(name)   "select" | "confirm" | "toggle" | "slider"
		onBeginVoyage(controller), onContinue(controller)
		onSettingsChanged(settings, key, controller)
		onSettingsOpened(controller), onCreditsOpened(controller)
		onTransitionComplete(controller)
		onMenuShown(controller)

	Settings persistence: module-level table + Player attributes
		TT_MusicVolume, TT_SfxVolume, TT_AmbienceVolume (0..1)
		TT_Graphics ("Auto" | "High" | "Medium" | "Low")
		TT_WaveSound ("Splash A" | "Splash B" | "Splash C")
		TT_CameraSensitivity (0..1), TT_ReducedMotion (bool), TT_Subtitles (bool)

	Reduced motion: disables button scale, selection-tween scaling, stagger
	delays, compass/idle animation helper and shortens the voyage transition to
	a quick cut. Camera animations belong to the scene controller, which should
	read `controller.Settings.ReducedMotion` or `controller:isReducedMotion()`.

	No per-frame loops are created here (0 RenderStepped connections).
]]

local ContentProvider = game:GetService("ContentProvider")
local GuiService = game:GetService("GuiService")
local Players = game:GetService("Players")
local ReplicatedFirst = game:GetService("ReplicatedFirst")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TextService = game:GetService("TextService")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")

local function rosterCapacity(): number
	return if Workspace:GetAttribute("TT_GameplayExperience")=="SubmarineV12" then 6 else 4
end

local player = Players.LocalPlayer
local playerGui = player:WaitForChild("PlayerGui")

-- ---------------------------------------------------------------------------
-- Theme resolution (MenuTheme is kept next to MenuUI in the same folder)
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
		local found = ReplicatedStorage:FindFirstChild("MenuTheme", true)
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

local Theme = loadTheme()
if Theme == nil then
	error("[MenuUI] MenuTheme module not found. Keep MenuTheme next to MenuUI (or in ReplicatedStorage).")
end

-- ---------------------------------------------------------------------------
-- Settings (validated, persisted in module state + Player attributes)
-- ---------------------------------------------------------------------------

local SETTINGS_ATTRIBUTE = {
	MusicVolume = "TT_MusicVolume",
	SfxVolume = "TT_SfxVolume",
	AmbienceVolume = "TT_AmbienceVolume",
	Graphics = "TT_Graphics",
	WaveSound = "TT_WaveSound",
	CameraSensitivity = "TT_CameraSensitivity",
	ReducedMotion = "TT_ReducedMotion",
	Subtitles = "TT_Subtitles",
}

local DEFAULT_SETTINGS = {
	MusicVolume = 0.7,
	SfxVolume = 0.8,
	AmbienceVolume = 0.7,
	Graphics = "Auto",
	WaveSound = "Splash A",
	CameraSensitivity = 0.5,
	ReducedMotion = false,
	Subtitles = true,
}

local GRAPHICS_OPTIONS = { "Auto", "High", "Medium", "Low" }
local GRAPHICS_SET = { Auto = true, High = true, Medium = true, Low = true }
local WAVE_SOUND_OPTIONS = { "Splash A", "Splash B", "Splash C" }
local WAVE_SOUND_SET = { ["Splash A"] = true, ["Splash B"] = true, ["Splash C"] = true }

local persisted = table.clone(DEFAULT_SETTINGS)

local function clamp(value: number, lo: number, hi: number): number
	return math.max(lo, math.min(hi, value))
end

local function clamp01(value: any, fallback: number): number
	if type(value) ~= "number" or value ~= value then
		return fallback
	end
	return math.max(0, math.min(1, value))
end

local function sanitizeSettings(raw: any, base: any): any
	local result = table.clone(base)
	if type(raw) ~= "table" then
		return result
	end
	for _, key in ipairs({ "MusicVolume", "SfxVolume", "AmbienceVolume", "CameraSensitivity" }) do
		if raw[key] ~= nil then
			result[key] = clamp01(raw[key], result[key])
		end
	end
	if type(raw.Graphics) == "string" and GRAPHICS_SET[raw.Graphics] then
		result.Graphics = raw.Graphics
	end
	if type(raw.WaveSound) == "string" and WAVE_SOUND_SET[raw.WaveSound] then
		result.WaveSound = raw.WaveSound
	end
	if type(raw.ReducedMotion) == "boolean" then
		result.ReducedMotion = raw.ReducedMotion
	end
	if type(raw.Subtitles) == "boolean" then
		result.Subtitles = raw.Subtitles
	end
	return result
end

local function readSettingsFromAttributes(targetPlayer: Player): any
	local result = {}
	pcall(function()
		for key, attribute in pairs(SETTINGS_ATTRIBUTE) do
			local value = targetPlayer:GetAttribute(attribute)
			if value ~= nil then
				result[key] = value
			end
		end
	end)
	return result
end

local function writeSettingsToAttributes(targetPlayer: Player, settings: any)
	pcall(function()
		for key, attribute in pairs(SETTINGS_ATTRIBUTE) do
			targetPlayer:SetAttribute(attribute, settings[key])
		end
	end)
end

-- ---------------------------------------------------------------------------
-- Small helpers
-- ---------------------------------------------------------------------------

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

local function call(fn: any, ...: any)
	if type(fn) ~= "function" then
		return nil
	end
	local results = table.pack(pcall(fn, ...))
	if not results[1] then
		warn("[MenuUI] Callback error: " .. tostring(results[2]))
		return nil
	end
	return table.unpack(results, 2, results.n)
end

local function setTransparency(object: any, value: number)
	if object:IsA("ImageLabel") or object:IsA("ImageButton") then
		object.ImageTransparency = value
	else
		object.BackgroundTransparency = value
	end
end

local function tweenTransparency(object: any, value: number, info: TweenInfo): Tween
	if object:IsA("ImageLabel") or object:IsA("ImageButton") then
		return TweenService:Create(object, info, { ImageTransparency = value })
	end
	return TweenService:Create(object, info, { BackgroundTransparency = value })
end

-- ---------------------------------------------------------------------------
-- Panel row builders (Settings)
-- ---------------------------------------------------------------------------

-- Keeps the focused settings row visible inside its ScrollingFrame.
local function ensureRowVisible(scroll: ScrollingFrame?, target: GuiObject?)
	if scroll == nil or target == nil then
		return
	end
	local viewTop = scroll.AbsolutePosition.Y
	local viewHeight = scroll.AbsoluteSize.Y
	if viewHeight <= 1 then
		return
	end
	local top = target.AbsolutePosition.Y
	local bottom = top + target.AbsoluteSize.Y
	local position = scroll.CanvasPosition
	if top < viewTop + 2 then
		scroll.CanvasPosition = Vector2.new(position.X, math.max(0, position.Y + (top - viewTop) - 10))
	elseif bottom > viewTop + viewHeight - 2 then
		scroll.CanvasPosition = Vector2.new(position.X, math.max(0, position.Y + (bottom - (viewTop + viewHeight)) + 10))
	end
end

local function makeSliderRow(self: any, parent: Instance, key: string, labelText: string, order: number): any
	local theme = self.Theme
	local palette = theme.Palette

	local frame = create("Frame", {
		Name = "Row_" .. key,
		Size = UDim2.new(1, -8, 0, 58),
		BackgroundColor3 = palette.DarkWood,
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
		LayoutOrder = order,
		ZIndex = 32,
	}, parent)

	local label = create("TextLabel", {
		Name = "Label",
		BackgroundTransparency = 1,
		Text = labelText,
		TextColor3 = palette.DarkWood,
		TextXAlignment = Enum.TextXAlignment.Left,
		TextYAlignment = Enum.TextYAlignment.Center,
		TextTruncate = Enum.TextTruncate.AtEnd,
		ZIndex = 33,
	}, frame)
	theme.applyFont(label, 24)

	local controlArea = create("Frame", {
		Name = "ControlArea",
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
		ZIndex = 33,
	}, frame)

	local track = create("TextButton", {
		Name = "Slider_" .. key,
		AnchorPoint = Vector2.new(0, 0.5),
		Position = UDim2.new(0, 0, 0.5, 0),
		Size = UDim2.new(1, -58, 0, 44),
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
		AutoButtonColor = false,
		Selectable = true,
		Active = true,
		Text = "",
		SelectionImageObject = self._blankSelection,
		ZIndex = 34,
	}, controlArea)

	local rail = create("Frame", {
		Name = "Rail",
		AnchorPoint = Vector2.new(0, 0.5),
		Position = UDim2.new(0, 10, 0.5, 0),
		Size = UDim2.new(1, -20, 0, 6),
		BackgroundColor3 = palette.SecondaryWood,
		BackgroundTransparency = 0.12,
		BorderSizePixel = 0,
		ZIndex = 34,
	}, track)
	create("UICorner", { CornerRadius = UDim.new(1, 0) }, rail)
	-- Deep-yellow / aged-gold border around the track (non-neon, matches palette).
	local railStroke = create("UIStroke", {
		Name = "RailStroke",
		Color = palette.AgedGold,
		Thickness = 1.4,
		Transparency = 0.12,
		ApplyStrokeMode = Enum.ApplyStrokeMode.Border,
	}, rail)

	local fill = create("Frame", {
		Name = "Fill",
		AnchorPoint = Vector2.new(0, 0.5),
		Position = UDim2.new(0, 0, 0.5, 0),
		Size = UDim2.fromScale(0, 1),
		BackgroundColor3 = palette.AgedGold,
		BorderSizePixel = 0,
		ZIndex = 35,
	}, rail)
	create("UICorner", { CornerRadius = UDim.new(1, 0) }, fill)
	create("UIStroke", {
		Name = "FillStroke",
		Color = palette.LightAntiqueGold,
		Thickness = 1,
		Transparency = 0.5,
		ApplyStrokeMode = Enum.ApplyStrokeMode.Border,
	}, fill)

	-- Knob travel track: inset by the knob radius on both ends so the knob stays
	-- inside the rail and its centre maps linearly 0..1 across this frame.
	local KNOB_SIZE = 22
	local KNOB_RADIUS = KNOB_SIZE * 0.5
	local travel = create("Frame", {
		Name = "KnobTravel",
		AnchorPoint = Vector2.new(0, 0.5),
		Position = UDim2.new(0, KNOB_RADIUS, 0.5, 0),
		Size = UDim2.new(1, -(KNOB_RADIUS * 2), 1, 0),
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
		ZIndex = 36,
	}, rail)

	local knob = create("Frame", {
		Name = "Knob",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0, 0.5),
		Size = UDim2.fromOffset(KNOB_SIZE, KNOB_SIZE),
		BackgroundColor3 = palette.DarkWood,
		BorderSizePixel = 0,
		ZIndex = 36,
	}, travel)
	create("UICorner", { CornerRadius = UDim.new(1, 0) }, knob)
	-- Concentric knob: outer LightAntiqueGold ring, inner AgedGold ring, centre stud.
	local knobStroke = create("UIStroke", {
		Name = "OuterRing",
		Color = palette.LightAntiqueGold,
		Thickness = 2,
		Transparency = 0.04,
		ApplyStrokeMode = Enum.ApplyStrokeMode.Border,
	}, knob)
	local knobInner = create("Frame", {
		Name = "InnerRing",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.new(1, -8, 1, -8),
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
		ZIndex = 37,
	}, knob)
	create("UICorner", { CornerRadius = UDim.new(1, 0) }, knobInner)
	local knobInnerStroke = create("UIStroke", {
		Name = "InnerRingStroke",
		Color = palette.AgedGold,
		Thickness = 1.5,
		Transparency = 0,
		ApplyStrokeMode = Enum.ApplyStrokeMode.Border,
	}, knobInner)
	local knobCentre = create("Frame", {
		Name = "Centre",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromOffset(4, 4),
		BackgroundColor3 = palette.AgedGold,
		BackgroundTransparency = 0,
		BorderSizePixel = 0,
		ZIndex = 37,
	}, knob)
	create("UICorner", { CornerRadius = UDim.new(1, 0) }, knobCentre)

	local valueLabel = create("TextLabel", {
		Name = "Value",
		AnchorPoint = Vector2.new(1, 0.5),
		Position = UDim2.new(1, 0, 0.5, 0),
		Size = UDim2.fromOffset(52, 26),
		BackgroundTransparency = 1,
		Text = "0%",
		TextColor3 = palette.DarkWood,
		TextXAlignment = Enum.TextXAlignment.Right,
		TextYAlignment = Enum.TextYAlignment.Center,
		ZIndex = 35,
	}, controlArea)
	theme.applyFont(valueLabel, 17)

	local row: any = {
		kind = "slider",
		key = key,
		frame = frame,
		label = label,
		controlArea = controlArea,
		track = track,
		rail = rail,
		railStroke = railStroke,
		fill = fill,
		travel = travel,
		knob = knob,
		knobStroke = knobStroke,
		knobInner = knobInner,
		knobInnerStroke = knobInnerStroke,
		knobCentre = knobCentre,
		valueLabel = valueLabel,
		value = 0,
	}

	local function render(value: number)
		value = clamp01(value, 0)
		row.value = value
		fill.Size = UDim2.fromScale(value, 1)
		knob.Position = UDim2.fromScale(value, 0.5)
		valueLabel.Text = string.format("%d%%", math.floor(value * 100 + 0.5))
		local atMax = value > 0.995
		knob.BackgroundColor3 = if atMax then palette.LightAntiqueGold else palette.DarkWood
		knobInnerStroke.Color = if atMax then palette.DarkWood else palette.AgedGold
		knobCentre.BackgroundColor3 = if atMax then palette.DarkWood else palette.AgedGold
	end

	-- Exact inverse of render(): the knob centre is drawn at
	-- travel.AbsolutePosition.X + value * travel.AbsoluteSize.X, so pointer X is
	-- normalised against the knob-centre travel frame (no knob-radius / anchor /
	-- inset drift: clicking under the desired knob position sets that value).
	local function valueFromX(x: number): number
		local absPos = travel.AbsolutePosition
		local absSize = travel.AbsoluteSize
		if absSize.X <= 1 then
			return row.value
		end
		return clamp01((x - absPos.X) / absSize.X, row.value)
	end
	row.valueFromX = valueFromX
	row.render = render
	row.sync = function()
		render(self.Settings[key] or 0)
	end
	row.apply = function(value: number, fireEvent: boolean)
		render(value)
		if fireEvent then
			self:_changeSetting(key, row.value)
		end
	end

	track.InputBegan:Connect(function(input)
		if self._destroyed or self._inputLocked or self._panel ~= "settings" then
			return
		end
		if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
			if self._dragInput ~= nil then return end
			self._dragRow = row
			self._dragInput = input
			row.apply(valueFromX(input.Position.X), true)
		end
	end)
	track.InputEnded:Connect(function(input)
		if input == self._dragInput and self._dragRow == row then
			row._lastPointerUp = os.clock()
		end
	end)

	track.SelectionGained:Connect(function()
		knobStroke.Transparency = 0
		knobStroke.Thickness = 2.5
		knobInnerStroke.Thickness = 2
		railStroke.Transparency = 0
		rail.BackgroundTransparency = 0.05
		ensureRowVisible(self.elements.settings.scroll, frame)
	end)
	track.SelectionLost:Connect(function()
		knobStroke.Transparency = 0.04
		knobStroke.Thickness = 2
		knobInnerStroke.Thickness = 1.5
		railStroke.Transparency = 0.12
		rail.BackgroundTransparency = 0.12
	end)
	track.Activated:Connect(function(input)
		-- Pointer value is exclusively owned by the drag route. A second finger
		-- (or its eventual Activated after another pointer) must not nudge it.
		if input and (input.UserInputType==Enum.UserInputType.Touch or input.UserInputType==Enum.UserInputType.MouseButton1)then return end
		if self._destroyed or self._inputLocked or self._panel ~= "settings" then
			return
		end
		-- Pointer taps/drags already set the value; only gamepad A nudges it.
		if os.clock() - (row._lastPointerUp or -100) < 0.35 then
			return
		end
		-- Gamepad A / keyboard activation: nudge by 10% (wraps to 0%).
		local nextValue = row.value + 0.1
		if nextValue > 1.001 then
			nextValue = 0
		end
		self:_sound("slider")
		row.apply(nextValue, true)
	end)

	self._navControls[track] = function(direction: number)
		self:_sound("slider")
		row.apply(clamp01(row.value + direction * 0.05, 0), true)
	end
	self._rows[#self._rows + 1] = row
	return row
end

local function makeToggleRow(self: any, parent: Instance, key: string, labelText: string, order: number): any
	local theme = self.Theme
	local palette = theme.Palette

	local frame = create("Frame", {
		Name = "Row_" .. key,
		Size = UDim2.new(1, -8, 0, 58),
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
		LayoutOrder = order,
		ZIndex = 32,
	}, parent)

	local label = create("TextLabel", {
		Name = "Label",
		BackgroundTransparency = 1,
		Text = labelText,
		TextColor3 = palette.DarkWood,
		TextXAlignment = Enum.TextXAlignment.Left,
		TextYAlignment = Enum.TextYAlignment.Center,
		TextTruncate = Enum.TextTruncate.AtEnd,
		ZIndex = 33,
	}, frame)
	theme.applyFont(label, 24)

	local controlArea = create("Frame", {
		Name = "ControlArea",
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
		ZIndex = 33,
	}, frame)

	local valueLabel = create("TextLabel", {
		Name = "Value",
		AnchorPoint = Vector2.new(0, 0.5),
		Position = UDim2.new(0, 0, 0.5, 0),
		Size = UDim2.new(1, -86, 1, 0),
		BackgroundTransparency = 1,
		Text = "Off",
		TextColor3 = palette.DarkWood,
		TextXAlignment = Enum.TextXAlignment.Right,
		TextYAlignment = Enum.TextYAlignment.Center,
		ZIndex = 34,
	}, controlArea)
	theme.applyFont(valueLabel, 17)

	local button = create("TextButton", {
		Name = "Toggle_" .. key,
		AnchorPoint = Vector2.new(1, 0.5),
		Position = UDim2.new(1, 0, 0.5, 0),
		Size = UDim2.fromOffset(68, 44),
		BackgroundColor3 = palette.DarkWood,
		BackgroundTransparency = 0.12,
		BorderSizePixel = 0,
		AutoButtonColor = false,
		Selectable = true,
		Active = true,
		Text = "",
		SelectionImageObject = self._blankSelection,
		ZIndex = 35,
	}, controlArea)
	create("UICorner", { CornerRadius = UDim.new(1, 0) }, button)
	local stroke = create("UIStroke", {
		Color = palette.LightAntiqueGold,
		Thickness = 1.5,
		Transparency = 0.7,
		ApplyStrokeMode = Enum.ApplyStrokeMode.Border,
	}, button)

	local knob = create("Frame", {
		Name = "Knob",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.28, 0.5),
		Size = UDim2.fromOffset(32, 32),
		BackgroundColor3 = palette.ParchmentBase,
		BorderSizePixel = 0,
		ZIndex = 36,
	}, button)
	create("UICorner", { CornerRadius = UDim.new(1, 0) }, knob)

	local row: any = {
		kind = "toggle",
		key = key,
		frame = frame,
		label = label,
		controlArea = controlArea,
		button = button,
		stroke = stroke,
		knob = knob,
		valueLabel = valueLabel,
	}

	row.render = function()
		local on = self.Settings[key] == true
		valueLabel.Text = if on then "On" else "Off"
		button.BackgroundColor3 = if on then palette.AgedGold else palette.DarkWood
		button.BackgroundTransparency = if on then 0.04 else 0.12
		knob.BackgroundColor3 = if on then palette.ParchmentHighlight else palette.ParchmentBase
		knob.Position = UDim2.fromScale(if on then 0.72 else 0.28, 0.5)
		valueLabel.TextColor3 = palette.DarkWood
	end
	row.sync = row.render

	button.Activated:Connect(function()
		if self._destroyed or self._inputLocked or self._panel ~= "settings" then
			return
		end
		self:_sound("confirm")
		self:_changeSetting(key, not (self.Settings[key] == true))
	end)
	button.SelectionGained:Connect(function()
		stroke.Transparency = 0
		stroke.Thickness = 2.2
		ensureRowVisible(self.elements.settings.scroll, frame)
	end)
	button.SelectionLost:Connect(function()
		stroke.Transparency = 0.7
		stroke.Thickness = 1.5
	end)

	self._navControls[button] = function(direction: number)
		local target = direction > 0
		if (self.Settings[key] == true) ~= target then
			self:_sound("confirm")
			self:_changeSetting(key, target)
		end
	end
	self._rows[#self._rows + 1] = row
	return row
end

local function makeCycleRow(self: any, parent: Instance, key: string, labelText: string, optionsList: { string }, order: number): any
	local theme = self.Theme
	local palette = theme.Palette

	local frame = create("Frame", {
		Name = "Row_" .. key,
		Size = UDim2.new(1, -8, 0, 58),
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
		LayoutOrder = order,
		ZIndex = 32,
	}, parent)

	local label = create("TextLabel", {
		Name = "Label",
		BackgroundTransparency = 1,
		Text = labelText,
		TextColor3 = palette.DarkWood,
		TextXAlignment = Enum.TextXAlignment.Left,
		TextYAlignment = Enum.TextYAlignment.Center,
		TextTruncate = Enum.TextTruncate.AtEnd,
		ZIndex = 33,
	}, frame)
	theme.applyFont(label, 24)

	local controlArea = create("Frame", {
		Name = "ControlArea",
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
		ZIndex = 33,
	}, frame)

	local button = create("TextButton", {
		Name = "Cycle_" .. key,
		AnchorPoint = Vector2.new(1, 0.5),
		Position = UDim2.new(1, 0, 0.5, 0),
		Size = UDim2.fromOffset(150, 44),
		BackgroundColor3 = palette.DarkWood,
		BackgroundTransparency = 0.06,
		BorderSizePixel = 0,
		AutoButtonColor = false,
		Selectable = true,
		Active = true,
		Text = optionsList[1],
		TextColor3 = palette.LightAntiqueGold,
		TextXAlignment = Enum.TextXAlignment.Center,
		TextYAlignment = Enum.TextYAlignment.Center,
		SelectionImageObject = self._blankSelection,
		ZIndex = 35,
	}, controlArea)
	create("UICorner", { CornerRadius = UDim.new(0, 5) }, button)
	local stroke = create("UIStroke", {
		Color = palette.LightAntiqueGold,
		Thickness = 1.5,
		Transparency = 0.7,
		ApplyStrokeMode = Enum.ApplyStrokeMode.Border,
	}, button)
	local hint = create("TextLabel", {
		Name = "Hint",
		AnchorPoint = Vector2.new(0, 0.5),
		Position = UDim2.new(0, 0, 0.5, 0),
		Size = UDim2.new(1, -160, 1, 0),
		BackgroundTransparency = 1,
		Text = "◂ ▸",
		TextColor3 = palette.DarkWood,
		TextXAlignment = Enum.TextXAlignment.Left,
		TextYAlignment = Enum.TextYAlignment.Center,
		ZIndex = 34,
	}, controlArea)
	theme.applyFont(hint, 13)

	local row: any = {
		kind = "cycle",
		key = key,
		frame = frame,
		label = label,
		controlArea = controlArea,
		button = button,
		stroke = stroke,
		valueLabel = hint,
	}

	local optionSet: { [string]: boolean } = {}
	for _, option in ipairs(optionsList) do
		optionSet[option] = true
	end

	row.render = function()
		local value = self.Settings[key]
		if type(value) ~= "string" or not optionSet[value] then
			value = optionsList[1]
		end
		button.Text = value
	end
	row.sync = row.render

	local function cycle(direction: number)
		local current = self.Settings[key]
		local index = 1
		for i, option in ipairs(optionsList) do
			if option == current then
				index = i
				break
			end
		end
		local nextIndex = ((index - 1 + direction) % #optionsList) + 1
		self:_sound("confirm")
		self:_changeSetting(key, optionsList[nextIndex])
	end

	button.Activated:Connect(function()
		if self._destroyed or self._inputLocked or self._panel ~= "settings" then
			return
		end
		cycle(1)
	end)
	button.SelectionGained:Connect(function()
		stroke.Transparency = 0
		stroke.Thickness = 2.2
		ensureRowVisible(self.elements.settings.scroll, frame)
	end)
	button.SelectionLost:Connect(function()
		stroke.Transparency = 0.7
		stroke.Thickness = 1.5
	end)

	self._navControls[button] = cycle
	self._rows[#self._rows + 1] = row
	return row
end

-- ---------------------------------------------------------------------------
-- Main-menu option buttons
-- ---------------------------------------------------------------------------

local function buildOptionButton(self: any, parent: Instance, name: string, labelText: string, order: number, onActivate: () -> (), silentActivate: boolean?): any
	local theme = self.Theme
	local palette = theme.Palette
	-- Softened dark-brown ink (between MainInk and MutedInk) so the title
	-- options read lighter on the bright wide parchment map without changing
	-- the theme palette or the gold-on-wood hover/selected state.
	local softInk = palette.MainInk:Lerp(palette.MutedInk, 0.46)

	local button = create("TextButton", {
		Name = name,
		LayoutOrder = order,
		Size = UDim2.new(1, 0, 0, 52),
		BackgroundColor3 = palette.DarkWood,
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
		AutoButtonColor = false,
		Selectable = true,
		Active = true,
		Text = labelText,
		TextColor3 = softInk,
		TextTransparency = 0,
		TextXAlignment = Enum.TextXAlignment.Center,
		TextYAlignment = Enum.TextYAlignment.Center,
		TextWrapped = false,
		SelectionImageObject = self._blankSelection,
		ZIndex = 6,
	}, parent)
	theme.applyFont(button, 29)
	create("UICorner", { CornerRadius = UDim.new(0, 5) }, button)
	local stroke = create("UIStroke", {
		Name = "SelectionStroke",
		Color = palette.LightAntiqueGold,
		Thickness = 1.5,
		Transparency = 1,
		ApplyStrokeMode = Enum.ApplyStrokeMode.Border,
	}, button)

	local scale = create("UIScale", { Name = "ButtonScale", Scale = 1 }, button)

	-- SelectionMarker (underline ornament shown on hover / focus)
	local marker: Instance
	if self.assets.menu_button_selection then
		local markerImage = create("ImageLabel", {
			Name = "SelectionMarker",
			AnchorPoint = Vector2.new(0.5, 1),
			Position = UDim2.new(0.5, 0, 1, 0),
			Size = UDim2.new(0.46, 0, 0, 10),
			BackgroundTransparency = 1,
			BorderSizePixel = 0,
			ScaleType = Enum.ScaleType.Fit,
			Image = "",
			ImageTransparency = 1,
			ZIndex = 7,
		}, button)
		theme.applyImage(markerImage, self.assets.menu_button_selection)
		marker = markerImage
	else
		marker = create("Frame", {
			Name = "SelectionMarker",
			AnchorPoint = Vector2.new(0.5, 1),
			Position = UDim2.new(0.5, 0, 1, -1),
			Size = UDim2.new(0.36, 0, 0, 2),
			BackgroundColor3 = palette.LightAntiqueGold,
			BackgroundTransparency = 1,
			BorderSizePixel = 0,
			ZIndex = 7,
		}, button)
	end

	-- Faint divider under unselected rows
	local divider: Instance
	if self.assets.menu_button_divider then
		local dividerImage = create("ImageLabel", {
			Name = "ButtonDivider",
			AnchorPoint = Vector2.new(0.5, 1),
			Position = UDim2.new(0.5, 0, 1, -1),
			Size = UDim2.new(0.55, 0, 0, 8),
			BackgroundTransparency = 1,
			BorderSizePixel = 0,
			ScaleType = Enum.ScaleType.Fit,
			Image = "",
			ImageTransparency = 0.4,
			ZIndex = 4,
		}, button)
		theme.applyImage(dividerImage, self.assets.menu_button_divider)
		divider = dividerImage
	else
		divider = create("Frame", {
			Name = "ButtonDivider",
			AnchorPoint = Vector2.new(0.5, 1),
			Position = UDim2.new(0.5, 0, 1, -1),
			Size = UDim2.new(0.72, 0, 0, 1),
			BackgroundColor3 = palette.ParchmentShadow,
			BackgroundTransparency = 0.5,
			BorderSizePixel = 0,
			ZIndex = 4,
		}, button)
	end

	local state = {
		hovered = false,
		selected = false,
		pressed = false,
	}
	local tweens: { Tween } = {}
	local api: any = {
		button = button,
		marker = marker,
		divider = divider,
		stroke = stroke,
		scale = scale,
		state = state,
	}

	local function cancelTweens()
		for _, tween in ipairs(tweens) do
			pcall(function()
				tween:Cancel()
			end)
		end
		table.clear(tweens)
	end

	local normalDivider = if divider:IsA("ImageLabel") then 0.4 else 0.5

	local function refresh(instant: boolean?)
		local reduced = self.Settings.ReducedMotion == true or instant == true
		local locked = self._inputLocked or self._panel ~= nil
		local active = (state.hovered or state.selected) and not locked and button.Visible
		cancelTweens()

		local targetScale = 1
		local targetBackground = 1
		local targetText = softInk
		local targetStroke = 1
		local targetMarker = 1
		local targetDivider = normalDivider
		if active then
			targetScale = if reduced then 1 else theme.Motion.hoverScale
			targetBackground = 0.06
			targetText = palette.LightAntiqueGold
			targetStroke = 0.28
			targetMarker = 0
			targetDivider = 1
		end
		if active and state.pressed then
			targetScale = if reduced then 1 else theme.Motion.pressedScale
			targetBackground = 0
		end

		if reduced then
			scale.Scale = targetScale
			button.BackgroundTransparency = targetBackground
			button.TextColor3 = targetText
			stroke.Transparency = targetStroke
			setTransparency(marker, targetMarker)
			setTransparency(divider, targetDivider)
			return
		end

		local info = TweenInfo.new(theme.Motion.fast, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
		local function play(tween: Tween)
			tweens[#tweens + 1] = tween
			tween:Play()
		end
		play(TweenService:Create(scale, info, { Scale = targetScale }))
		play(TweenService:Create(button, info, { BackgroundTransparency = targetBackground, TextColor3 = targetText }))
		play(TweenService:Create(stroke, info, { Transparency = targetStroke }))
		play(tweenTransparency(marker, targetMarker, info))
		play(tweenTransparency(divider, targetDivider, info))
	end
	api.refresh = refresh
	api.cancelTweens = cancelTweens

	button.MouseEnter:Connect(function()
		if self._destroyed or self._inputLocked or self._panel ~= nil or not button.Visible then
			return
		end
		if GuiService.SelectedObject ~= button then
			-- Remember that selection came from hover so MouseLeave can release it
			-- (gamepad/keyboard selection is left alone when the mouse passes by).
			state.hovered = true
			GuiService.SelectedObject = button
		end
	end)
	button.MouseLeave:Connect(function()
		if self._destroyed then
			return
		end
		local release = state.hovered and GuiService.SelectedObject == button
		state.hovered = false
		if release then
			GuiService.SelectedObject = nil
		else
			refresh()
		end
	end)
	button.SelectionGained:Connect(function()
		state.selected = true
		if not self._inputLocked and self._panel == nil then
			self:_sound("select")
		end
		refresh()
	end)
	button.SelectionLost:Connect(function()
		state.selected = false
		state.hovered = false
		state.pressed = false
		refresh()
	end)
	button.InputBegan:Connect(function(input)
		if self._destroyed or self._inputLocked or self._panel ~= nil then
			return
		end
		if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
			state.pressed = true
			refresh()
		end
	end)
	button.InputEnded:Connect(function(input)
		if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
			if state.pressed then
				state.pressed = false
				refresh()
			end
		end
	end)
	button.Activated:Connect(function()
		if self._destroyed or self._inputLocked or self._panel ~= nil or not button.Visible then
			return
		end
		if silentActivate ~= true then
			self:_sound("confirm")
		end
		onActivate()
	end)

	self._optionApis[button] = api
	return api
end

-- ---------------------------------------------------------------------------
-- Ornamental sheet border for parchment panels/pages (corners + gold inlay)
-- ---------------------------------------------------------------------------

local SHEET_BORDER_ARM_RATIO = 80 / 512

local function layoutSheetBorder(record: any, aspect: number): ()
	if record == nil or record.frame == nil then
		return
	end
	local a = if type(aspect) == "number" and aspect > 0.2 then aspect else 1.27
	local cxs = record.cornerScale
	local cys = cxs * a
	local tx = cxs * SHEET_BORDER_ARM_RATIO
	local ty = cys * SHEET_BORDER_ARM_RATIO
	for _, corner in ipairs(record.corners) do
		corner.img.Size = UDim2.new(cxs, 0, cys, 0)
	end
	if record.bars.top ~= nil then
		record.bars.top.Size = UDim2.new(1 - cxs * 2, 0, ty, 0)
	end
	if record.bars.bottom ~= nil then
		record.bars.bottom.Size = UDim2.new(1 - cxs * 2, 0, ty, 0)
	end
	if record.bars.left ~= nil then
		record.bars.left.Size = UDim2.new(tx, 0, 1 - cys * 2, 0)
	end
	if record.bars.right ~= nil then
		record.bars.right.Size = UDim2.new(tx, 0, 1 - cys * 2, 0)
	end
end

local function addSheetBorder(self: any, parent: Instance, opts: any?): Frame
	local theme = self.Theme
	local assets = self.assets or {}
	local options = if type(opts) == "table" then opts else {}
	local z = options.zIndex or 32
	local cornerScale = options.cornerScale or 0.18
	local frame = create("Frame", {
		Name = "SheetOrnament",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromScale(1, 1),
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
		Active = false,
		ZIndex = z,
	}, parent)

	local record = {
		frame = frame,
		cornerScale = cornerScale,
		corners = {},
		bars = {},
	}

	local function addBar(name: string, key: string, anchor: Vector2, position: UDim2, zIndex: number): ()
		local uri = assets[key]
		if type(uri) ~= "string" or uri == "" then
			return
		end
		local bar = create("ImageLabel", {
			Name = name,
			AnchorPoint = anchor,
			Position = position,
			Size = UDim2.new(1, 0, 0.03, 0),
			BackgroundTransparency = 1,
			BorderSizePixel = 0,
			ScaleType = Enum.ScaleType.Stretch,
			Image = "",
			ImageTransparency = 0.02,
			Active = false,
			ZIndex = zIndex,
		}, frame)
		theme.applyImage(bar, uri)
		return bar
	end

	record.bars.top = addBar("TopBar", "ui_border_bar_top", Vector2.new(0.5, 0), UDim2.fromScale(0.5, 0), z + 1)
	record.bars.bottom = addBar("BottomBar", "ui_border_bar_bottom", Vector2.new(0.5, 1), UDim2.fromScale(0.5, 1), z + 1)
	record.bars.left = addBar("LeftBar", "ui_border_bar_left", Vector2.new(0, 0.5), UDim2.fromScale(0, 0.5), z + 1)
	record.bars.right = addBar("RightBar", "ui_border_bar_right", Vector2.new(1, 0.5), UDim2.fromScale(1, 0.5), z + 1)

	local cornerDefs = {
		{ key = "ui_border_corner_tl", anchor = Vector2.new(0, 0), pos = UDim2.fromScale(0, 0) },
		{ key = "ui_border_corner_tr", anchor = Vector2.new(1, 0), pos = UDim2.fromScale(1, 0) },
		{ key = "ui_border_corner_bl", anchor = Vector2.new(0, 1), pos = UDim2.fromScale(0, 1) },
		{ key = "ui_border_corner_br", anchor = Vector2.new(1, 1), pos = UDim2.fromScale(1, 1) },
	}
	for _, def in ipairs(cornerDefs) do
		local uri = assets[def.key]
		if type(uri) == "string" and uri ~= "" then
			local img = create("ImageLabel", {
				Name = def.key,
				AnchorPoint = def.anchor,
				Position = def.pos,
				Size = UDim2.new(cornerScale, 0, cornerScale, 0),
				BackgroundTransparency = 1,
				BorderSizePixel = 0,
				ScaleType = Enum.ScaleType.Stretch,
				Image = "",
				ImageTransparency = 0.02,
				Active = false,
				ZIndex = z + 2,
			}, frame)
			theme.applyImage(img, uri)
			table.insert(record.corners, { img = img })
		end
	end

	layoutSheetBorder(record, options.aspect or 1.27)
	self._sheetBorders = self._sheetBorders or {}
	table.insert(self._sheetBorders, record)
	return frame
end

local function layoutSheetBorders(self: any, aspect: number): ()
	if self._sheetBorders == nil then
		return
	end
	for _, record in ipairs(self._sheetBorders) do
		layoutSheetBorder(record, aspect)
	end
end

-- ---------------------------------------------------------------------------
-- Fully opaque parchment panel shell (Settings / Credits)
-- ---------------------------------------------------------------------------

-- Fully opaque coffee-stained paper ImageLabel clipped to rounded corners over
-- an opaque ParchmentBase backing, with a dark wood bezel, soft inner edge
-- shadow and a thin brass inlay. The board / title underneath never shows through.
local function buildPanelShell(self: any, name: string, board: Instance): (Frame, ImageLabel)
	local theme = self.Theme
	local palette = theme.Palette

	local panel = create("Frame", {
		Name = name,
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromScale(1, 1),
		BackgroundColor3 = palette.ParchmentBase,
		BackgroundTransparency = 0, -- fully opaque (no board bleed-through)
		BorderSizePixel = 0,
		ClipsDescendants = true,
		Visible = false,
		ZIndex = 30,
	}, board)
	create("UICorner", { CornerRadius = UDim.new(0, 8) }, panel)

	local paper = create("ImageLabel", {
		Name = "Paper",
		Size = UDim2.fromScale(1, 1),
		BackgroundColor3 = palette.ParchmentBase,
		BackgroundTransparency = 0,
		BorderSizePixel = 0,
		ScaleType = Enum.ScaleType.Crop,
		Image = "",
		ImageTransparency = 0,
		Active = false,
		ZIndex = 30,
	}, panel)
	local paperUri = self.assets.menu_panel_paper
	if paperUri then
		theme.applyImage(paper, paperUri)
	end

	-- Soft inner edge shadow over the paper edge (non-interactive).
	local edgeShade = create("Frame", {
		Name = "EdgeShadow",
		Size = UDim2.fromScale(1, 1),
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
		Active = false,
		ZIndex = 31,
	}, panel)
	create("UICorner", { CornerRadius = UDim.new(0, 8) }, edgeShade)
	create("UIStroke", {
		Color = palette.DarkWood,
		Thickness = 18,
		Transparency = 0.82,
		ApplyStrokeMode = Enum.ApplyStrokeMode.Border,
	}, edgeShade)

	addSheetBorder(self, panel, { zIndex = 32, cornerScale = 0.215 })

	pcall(function()
		panel.SelectionGroup = true
	end)
	return panel, paper
end

-- ---------------------------------------------------------------------------
-- Reusable 2D border ornament overlay (MainMenuGui + gameplay HUD ScreenGuis)
-- ---------------------------------------------------------------------------

local BORDER_ASSET_KEYS = {
	"ui_border_corner_tl",
	"ui_border_corner_tr",
	"ui_border_corner_bl",
	"ui_border_corner_br",
	"ui_border_bar_top",
	"ui_border_bar_bottom",
	"ui_border_bar_left",
	"ui_border_bar_right",
	"ui_border_medallion",
}

--[[
	buildUIBorderOverlay(parentGui, assets, options?) -> handle

	Safe-area-aware, non-interactive dark-wood + aged-brass frame pinned to the
	edges of `parentGui` (a ScreenGui). Because the frame fills its parent ScreenGui
	it automatically respects that ScreenGui's ScreenInsets; pass `options.zIndex`
	so it sits below gameplay HUD content and below the menu board.

	Corner art is 512 px with an 80 px arm, so cornerSize = thickness * 6.4.

	Reuse from a gameplay HUD (do not edit gameplay scripts from the menu module):
		local MenuUI = require(ReplicatedStorage.Menu.MenuUI)
		local MenuAssets = require(ReplicatedStorage.Menu.MenuAssets)
		local border = MenuUI.buildBorderOverlay(hudScreenGui, MenuAssets.menu, { zIndex = 2 })
		border.setViewport(hudScreenGui.AbsoluteSize) -- call on resize
		border.destroy()

	Returns { frame, assets, hasArt, thickness, setViewport(viewport), destroy() }.
]]
local function buildUIBorderOverlay(parentGui: Instance, assets: any, options: any?): any
	local opts = if type(options) == "table" then options else {}
	local palette = Theme.Palette
	local source = if type(assets) == "table" then assets else {}
	local uris = {}
	local hasAny = false
	for _, key in ipairs(BORDER_ASSET_KEYS) do
		uris[key] = Theme.resolveAsset(source[key])
		if uris[key] ~= nil then
			hasAny = true
		end
	end

	local frame = create("Frame", {
		Name = opts.name or "UIBorderOverlay",
		AnchorPoint = Vector2.new(0, 0),
		Position = UDim2.fromScale(0, 0),
		Size = UDim2.fromScale(1, 1),
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
		ClipsDescendants = false,
		Active = false,
		Visible = hasAny,
		ZIndex = opts.zIndex or 2,
	}, parentGui)

	local handle: any = {
		frame = frame,
		assets = uris,
		frameZIndex = frame.ZIndex,
		hasArt = hasAny,
		thickness = 0,
		destroy = function()
			if frame ~= nil and frame.Parent ~= nil then
				frame:Destroy()
			end
			frame = nil
		end,
	}
	if not hasAny then
		handle.setViewport = function() end
		return handle
	end

	local transparency = if type(opts.transparency) == "number" then opts.transparency else 0.06
	local function addImage(name: string, key: string, anchor: Vector2, position: UDim2, zBoost: number): ImageLabel?
		local uri = uris[key]
		if uri == nil then
			return nil
		end
		local image = create("ImageLabel", {
			Name = name,
			AnchorPoint = anchor,
			Position = position,
			Size = UDim2.fromOffset(64, 64),
			BackgroundTransparency = 1,
			BorderSizePixel = 0,
			ScaleType = Enum.ScaleType.Stretch,
			Image = "",
			ImageTransparency = transparency,
			Active = false,
			ZIndex = frame.ZIndex + zBoost,
		}, frame)
		pcall(function()
			image.ResampleMode = Enum.ResamplerMode.Default
		end)
		Theme.applyImage(image, uri)
		return image
	end

	local corners = {
		addImage("CornerTL", "ui_border_corner_tl", Vector2.new(0, 0), UDim2.fromScale(0, 0), 2),
		addImage("CornerTR", "ui_border_corner_tr", Vector2.new(1, 0), UDim2.fromScale(1, 0), 2),
		addImage("CornerBL", "ui_border_corner_bl", Vector2.new(0, 1), UDim2.fromScale(0, 1), 2),
		addImage("CornerBR", "ui_border_corner_br", Vector2.new(1, 1), UDim2.fromScale(1, 1), 2),
	}
	local barTop = addImage("BarTop", "ui_border_bar_top", Vector2.new(0, 0), UDim2.fromOffset(0, 0), 1)
	local barBottom = addImage("BarBottom", "ui_border_bar_bottom", Vector2.new(0, 1), UDim2.fromScale(0, 1), 1)
	local barLeft = addImage("BarLeft", "ui_border_bar_left", Vector2.new(0, 0), UDim2.fromOffset(0, 0), 1)
	local barRight = addImage("BarRight", "ui_border_bar_right", Vector2.new(1, 0), UDim2.fromScale(1, 0), 1)
	local medallion = if opts.showMedallion ~= false
		then addImage("Medallion", "ui_border_medallion", Vector2.new(0.5, 0.42), UDim2.fromScale(0.5, 0), 3)
		else nil

	-- Thin aged-gold inner hairline just inside the frame (never covers content).
	local hairline = create("Frame", {
		Name = "InnerHairline",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromScale(1, 1),
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
		Active = false,
		ZIndex = frame.ZIndex + 2,
	}, frame)
	create("UIStroke", {
		Color = palette.AgedGold,
		Thickness = 1,
		Transparency = 0.55,
		ApplyStrokeMode = Enum.ApplyStrokeMode.Border,
	}, hairline)
	hairline.Visible = opts.showHairline ~= false

	function handle.setViewport(viewport: any)
		if frame == nil then
			return
		end
		local vp = if typeof(viewport) == "Vector2" then viewport else frame.AbsoluteSize
		local shortest = math.min(math.max(vp.X, 1), math.max(vp.Y, 1))
		local thick = clamp(shortest * (tonumber(opts.scale) or 0.046), 22, 68)
		handle.thickness = thick
		local cornerSize = thick * 6.4
		for _, corner in ipairs(corners) do
			if corner ~= nil then
				corner.Size = UDim2.fromOffset(cornerSize, cornerSize)
			end
		end
		local spanInset = math.max(cornerSize - 1, 0)
		local span = -(spanInset * 2)
		if barTop ~= nil then
			barTop.Position = UDim2.fromOffset(spanInset, 0)
			barTop.Size = UDim2.new(1, span, 0, thick)
		end
		if barBottom ~= nil then
			barBottom.Position = UDim2.new(0, spanInset, 1, 0)
			barBottom.Size = UDim2.new(1, span, 0, thick)
		end
		if barLeft ~= nil then
			barLeft.Position = UDim2.fromOffset(0, spanInset)
			barLeft.Size = UDim2.new(0, thick, 1, span)
		end
		if barRight ~= nil then
			barRight.Position = UDim2.new(1, 0, 0, spanInset)
			barRight.Size = UDim2.new(0, thick, 1, span)
		end
		if medallion ~= nil then
			local msize = thick * 2.3
			medallion.Size = UDim2.fromOffset(msize, msize)
		end
		if hairline ~= nil then
			local inset = thick * 1.04
			hairline.Size = UDim2.new(1, -(inset * 2), 1, -(inset * 2))
			hairline.Visible = opts.showHairline ~= false and thick >= 26
		end
		frame.Visible = shortest >= 120
	end
	handle.setViewport(opts.viewport)
	return handle
end

-- ---------------------------------------------------------------------------
-- Voyage pages (Choose / Crew Lobbies / Create a Crew / Crew Lobby / Countdown)
-- ---------------------------------------------------------------------------

local VOYAGE_REMOTE_NAMES = {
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
	"LobbyList",
	"LobbyState",
	"CountdownStarted",
	"VoyageError",
	"VoyagePreparing",
	"InvitePlayerList",
	"LobbyInvite",
	"InviteResult",
	"LobbyExited",
}

local LOBBY_REFRESH_SECONDS = 2

-- Synchronous text measurement for the create-page arrow selectors.
local function measureTextWidth(text: string, fontSize: number): number
	local content = string.sub(tostring(text), 1, 64)
	local ok, result = pcall(function()
		return TextService:GetTextSize(
			content,
			math.max(math.floor(fontSize), 1),
			Enum.Font.Garamond,
			Vector2.new(10000, 200)
		)
	end)
	if ok and typeof(result) == "Vector2" then
		return result.X
	end
	return #content * math.max(fontSize, 1) * 0.55
end

-- Clones the title option-button visual language (MainInk text, DarkWood text
-- darkening on hover/selection, UICorner 5, UIScale hover/press) for the voyage
-- page text buttons (no divider/marker ornaments, which read as stray lines on
-- the parchment), or the panel button look (pill=true: solid DarkWood, gold text).
local function buildPageButton(self: any, parent: Instance, spec: any): any
	local theme = self.Theme
	local palette = theme.Palette
	local pill = spec.pill == true
	local isIcon = type(spec.icon) == "string" and spec.icon ~= ""
	local softInk = palette.MainInk:Lerp(palette.MutedInk, 0.40)
	local zIndex = spec.zIndex or 15
	local button = create("TextButton", {
		Name = spec.name,
		LayoutOrder = spec.layoutOrder or 0,
		Size = spec.size or UDim2.new(1, 0, 0, 48),
		Position = spec.position or UDim2.fromOffset(0, 0),
		AnchorPoint = spec.anchorPoint or Vector2.new(0, 0),
		BackgroundColor3 = palette.DarkWood,
		BackgroundTransparency = if isIcon then 1 elseif pill then 0.05 else 1,
		BorderSizePixel = 0,
		AutoButtonColor = false,
		Selectable = true,
		Active = true,
		Text = spec.text or "",
		TextColor3 = if pill then palette.LightAntiqueGold else softInk,
		TextXAlignment = Enum.TextXAlignment.Center,
		TextYAlignment = Enum.TextYAlignment.Center,
		TextWrapped = spec.wrap == true,
		SelectionImageObject = self._blankSelection,
		Visible = false,
		ZIndex = zIndex,
	}, parent)
	theme.applyFont(button, spec.fontSize or 24)
	create("UICorner", { CornerRadius = UDim.new(0, 5) }, button)
	local stroke = create("UIStroke", {
		Name = "SelectionStroke",
		Color = palette.LightAntiqueGold,
		Thickness = 1.5,
		Transparency = if isIcon then 1 elseif pill then 0.45 else 1,
		ApplyStrokeMode = Enum.ApplyStrokeMode.Border,
	}, button)
	local scale = create("UIScale", { Name = "ButtonScale", Scale = 1 }, button)

	local iconImage: ImageLabel? = nil
	if isIcon then
		local img = create("ImageLabel", {
			Name = "ThemedIcon",
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromScale(0.5, 0.5),
			Size = UDim2.fromScale(0.68, 0.68),
			BackgroundTransparency = 1,
			BorderSizePixel = 0,
			ScaleType = Enum.ScaleType.Fit,
			Image = "",
			ImageTransparency = 0,
			ImageColor3 = Color3.fromRGB(116, 88, 48),
			Active = false,
			ZIndex = zIndex + 1,
		}, button)
		theme.applyImage(img, spec.icon)
		iconImage = img
	end

	-- Voyage page text buttons intentionally omit SelectionMarker/ButtonDivider
	-- ornaments: on the parchment map they read as stray extra lines under the
	-- labels. Hover/selection stays a subtle text darkening + scale (pill
	-- buttons keep their solid dark pill and gold stroke).
	local state = { hovered = false, selected = false, pressed = false }
	local tweens: { Tween } = {}
	local baseTransparency = if isIcon then 1 elseif pill then 0.05 else 1
	local normalStroke = if isIcon then 1 elseif pill then 0.45 else 1
	local normalText = if pill then palette.LightAntiqueGold else softInk

	local function cancelTweens()
		for _, tween in ipairs(tweens) do
			pcall(function()
				tween:Cancel()
			end)
		end
		table.clear(tweens)
	end

	local function refresh(instant: boolean?)
		if self._destroyed then
			return
		end
		local reduced = self.Settings.ReducedMotion == true or instant == true
		local locked = self._inputLocked
		local active = (state.hovered or state.selected) and not locked and button.Visible
		cancelTweens()
		local targetScale = 1
		local targetBackground = baseTransparency
		local targetText = normalText
		local targetStroke = normalStroke
		if active then
			targetScale = if reduced then 1 else theme.Motion.hoverScale
			-- Non-pill buttons sit directly on the parchment map: no DarkWood
			-- backing on hover/selection, only a subtle text darkening. Pill
			-- buttons keep their solid dark pill.
			targetBackground = if isIcon then 1 elseif pill then 0 else 1
			targetText = if pill then palette.LightAntiqueGold else palette.DarkWood
			targetStroke = if isIcon then 1 elseif pill then 0.12 else 1
		end
		if active and state.pressed then
			targetScale = if reduced then 1 else theme.Motion.pressedScale
			targetBackground = if isIcon then 1 elseif pill then 0 else 1
		end
		if iconImage ~= nil then
			iconImage.ImageColor3 = if active then Color3.fromRGB(74, 56, 34) else Color3.fromRGB(116, 88, 48)
		end
		if reduced then
			scale.Scale = targetScale
			button.BackgroundTransparency = targetBackground
			button.TextColor3 = targetText
			stroke.Transparency = targetStroke
			return
		end
		local info = TweenInfo.new(theme.Motion.fast, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
		local function play(tween: Tween)
			tweens[#tweens + 1] = tween
			tween:Play()
		end
		play(TweenService:Create(scale, info, { Scale = targetScale }))
		play(TweenService:Create(button, info, { BackgroundTransparency = targetBackground, TextColor3 = targetText }))
		play(TweenService:Create(stroke, info, { Transparency = targetStroke }))
	end

	local api: any = {
		button = button,
		stroke = stroke,
		scale = scale,
		page = spec.page,
		shown = spec.visible ~= false,
		refresh = refresh,
		cancelTweens = cancelTweens,
	}

	button.MouseEnter:Connect(function()
		if self._destroyed or self._inputLocked or not button.Visible then
			return
		end
		if GuiService.SelectedObject ~= button then
			state.hovered = true
			GuiService.SelectedObject = button
		end
	end)
	button.MouseLeave:Connect(function()
		if self._destroyed then
			return
		end
		local release = state.hovered and GuiService.SelectedObject == button
		state.hovered = false
		if release then
			GuiService.SelectedObject = nil
		else
			refresh()
		end
	end)
	button.SelectionGained:Connect(function()
		state.selected = true
		if not self._inputLocked and button.Visible then
			self:_sound("select")
			-- Preserve normal gamepad navigation into scrollable voyage content.
			local parent=button.Parent
			while parent do
				if parent:IsA("ScrollingFrame")and parent.ScrollingEnabled then ensureRowVisible(parent,button);break end
				parent=parent.Parent
			end
		end
		refresh()
	end)
	button.SelectionLost:Connect(function()
		state.selected = false
		state.hovered = false
		state.pressed = false
		refresh()
	end)
	button.InputBegan:Connect(function(input)
		if self._destroyed or self._inputLocked or not button.Visible then
			return
		end
		if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
			state.pressed = true
			refresh()
		end
	end)
	button.InputEnded:Connect(function(input)
		if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
			if state.pressed then
				state.pressed = false
				refresh()
			end
		end
	end)
	button.Activated:Connect(function(input)
		if self._destroyed or self._inputLocked or not button.Visible then
			return
		end
		if spec.silent ~= true then
			self:_sound("confirm")
		end
		call(spec.onActivate,input)
	end)

	table.insert(self._controls, { obj = button, selectable = true })
	local voyage = self._voyageElements
	if voyage ~= nil then
		if spec.floating == true then
			table.insert(voyage.floatingButtons, api)
		elseif spec.dynamic == true then
			table.insert(voyage.dynamicButtons, api)
		elseif voyage.buttons[spec.page] ~= nil then
			table.insert(voyage.buttons[spec.page], api)
		end
	end
	refresh(true)
	return api
end

local function makePageHeader(self: any, page: Instance, titleText: string, subtitleText: string?, darkSubtitle: boolean?)
	local theme = self.Theme
	local palette = theme.Palette
	create("TextLabel", {
		Name = "Heading",
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.fromScale(0.5, 0.33),
		Size = UDim2.new(0.86, 0, 0, 34),
		BackgroundTransparency = 1,
		Text = titleText,
		TextColor3 = palette.MainInk,
		TextXAlignment = Enum.TextXAlignment.Center,
		TextYAlignment = Enum.TextYAlignment.Center,
		TextTruncate = Enum.TextTruncate.AtEnd,
		ZIndex = 21,
	}, page)
	local rule = create("Frame", {
		Name = "Rule",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.405),
		Size = UDim2.new(0.34, 0, 0, 1),
		BackgroundColor3 = palette.AgedGold,
		BackgroundTransparency = 0.35,
		BorderSizePixel = 0,
		ZIndex = 21,
	}, page)
	create("Frame", {
		Name = "RuleDiamond",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromOffset(7, 7),
		BackgroundColor3 = palette.AgedGold,
		BackgroundTransparency = 0.1,
		BorderSizePixel = 0,
		Rotation = 45,
		ZIndex = 22,
	}, rule)
	if subtitleText ~= nil then
		create("TextLabel", {
			Name = "Subtitle",
			AnchorPoint = Vector2.new(0.5, 0),
			Position = UDim2.fromScale(0.5, 0.43),
			Size = UDim2.new(0.8, 0, 0, 18),
			BackgroundTransparency = 1,
			Text = subtitleText,
			TextColor3 = if darkSubtitle then palette.DarkWood else palette.MutedInk,
			TextXAlignment = Enum.TextXAlignment.Center,
			TextYAlignment = Enum.TextYAlignment.Center,
			TextTruncate = Enum.TextTruncate.AtEnd,
			ZIndex = 21,
		}, page)
	end
end

local function buildVoyagePages(self: any, board: Instance, gui: Instance)
	local theme = self.Theme
	local palette = theme.Palette

	local root = create("Frame", {
		Name = "VoyagePages",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromScale(1, 1),
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
		Active = false,
		Visible = false,
		ZIndex = 20,
	}, board)

	local voyage: any = {
		root = root,
		pages = {},
		buttons = { choose = {}, lobbies = {}, create = {}, crew = {}, countdown = {} },
		dynamicButtons = {},
		floatingButtons = {},
		inviteRowApis = {},
		crewSlots = {},
		lobbyRows = {},
		inviteRows = {},
	}
	self._voyageElements = voyage
	local touchFlow=self._touch and rosterCapacity()==6
	-- On a short projected title board the content scrolls, not the touch
	-- targets. The existing title/background, page actions and routes stay put.
	local function flow(props:any,parent:Instance):any
		if not touchFlow then return create("Frame",props,parent) end
		props.AutomaticSize=nil
		props.CanvasSize=UDim2.new()
		props.AutomaticCanvasSize=Enum.AutomaticSize.Y
		props.ScrollingDirection=Enum.ScrollingDirection.Y
		props.ScrollingEnabled=true
		props.ScrollBarThickness=4
		props.ScrollBarImageColor3=palette.AgedGold
		props.ClipsDescendants=true
		return create("ScrollingFrame",props,parent)
	end

	local function newPage(name: string): Frame
		local page = create("Frame", {
			Name = "VoyagePage_" .. name,
			Size = UDim2.fromScale(1, 1),
			BackgroundTransparency = 1,
			BorderSizePixel = 0,
			Visible = false,
			Active = false,
			ZIndex = 20,
		}, root)
		pcall(function()
			page.SelectionGroup = true
		end)
		-- Voyage pages intentionally have no extra UI border frame: the map and
		-- imported ornate frame supply the visual framing (user request).
		voyage.pages[name] = page
		return page
	end

	-- 1. CHOOSE YOUR VOYAGE ----------------------------------------------------
	local choosePage = newPage("choose")
	makePageHeader(self,choosePage,"CHOOSE YOUR VOYAGE",if rosterCapacity()==6 then "Each player pilots their own submarine."else "Sail alone into the storm, or gather your crew.")
	local chooseList = flow({
		Name = "Options",
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.fromScale(0.5, 0.435),
		Size = UDim2.new(0.56, 0, 0, 0),
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
		AutomaticSize = Enum.AutomaticSize.Y,
		ZIndex = 20,
	}, choosePage)
	create("UIListLayout", {
		Name = "OptionsList",
		FillDirection = Enum.FillDirection.Vertical,
		HorizontalAlignment = Enum.HorizontalAlignment.Center,
		SortOrder = Enum.SortOrder.LayoutOrder,
		Padding = UDim.new(0, 6),
	}, chooseList)
	voyage.chooseList = chooseList
	buildPageButton(self, chooseList, {
		name = "SoloButton",
		text = "SOLO",
		page = "choose",
		layoutOrder = 1,
		size = UDim2.new(1, 0, 0, 42),
		onActivate = function()
			self:_startSoloVoyage()
		end,
	})
	buildPageButton(self, chooseList, {
		name = "MultiplayerButton",
		text = "MULTIPLAYER",
		page = "choose",
		layoutOrder = 2,
		size = UDim2.new(1, 0, 0, 42),
		onActivate = function()
			self:_showVoyagePage("lobbies")
		end,
	})
	buildPageButton(self, chooseList, {
		name = "BackButton",
		text = "BACK",
		page = "choose",
		layoutOrder = 3,
		size = UDim2.new(1, 0, 0, 42),
		onActivate = function()
			self:_showVoyagePage(nil)
		end,
		silent = true,
	})

	-- 2. CREW LOBBIES ----------------------------------------------------------
	local lobbiesPage = newPage("lobbies")
	makePageHeader(self, lobbiesPage, "CREW LOBBIES")
	local lobbiesActions = create("Frame", {
		Name = "Actions",
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.fromScale(0.5, 0.42),
		Size = UDim2.new(0.72, 0, 0, 36),
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
		ZIndex = 20,
	}, lobbiesPage)
	voyage.lobbiesActions = lobbiesActions
	buildPageButton(self, lobbiesActions, {
		name = "CreateLobbyButton",
		text = "CREATE LOBBY",
		page = "lobbies",
		anchorPoint = Vector2.new(0, 0.5),
		position = UDim2.fromScale(0, 0.5),
		size = UDim2.new(0.62, -4, 1, 0),
		onActivate = function()
			self:_showVoyagePage("create")
		end,
	})
	buildPageButton(self, lobbiesActions, {
		name = "BackButton",
		text = "BACK",
		page = "lobbies",
		anchorPoint = Vector2.new(0, 0.5),
		position = UDim2.fromScale(0.64, 0.5),
		size = UDim2.new(0.36, -4, 1, 0),
		onActivate = function()
			self:_showVoyagePage("choose")
		end,
		silent = true,
	})
	local lobbiesScroll = create("ScrollingFrame", {
		Name = "LobbyList",
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.fromScale(0.5, 0.47),
		Size = UDim2.new(0.8, 0, 0.43, 0),
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
		CanvasSize = UDim2.new(0, 0, 0, 0),
		AutomaticCanvasSize = Enum.AutomaticSize.Y,
		ScrollingDirection = Enum.ScrollingDirection.Y,
		ScrollingEnabled = true,
		ScrollBarThickness = 4,
		ScrollBarImageColor3 = palette.AgedGold,
		ScrollBarImageTransparency = 0.35,
		ClipsDescendants = true,
		ZIndex = 20,
	}, lobbiesPage)
	create("UIListLayout", {
		Name = "Rows",
		FillDirection = Enum.FillDirection.Vertical,
		HorizontalAlignment = Enum.HorizontalAlignment.Center,
		SortOrder = Enum.SortOrder.LayoutOrder,
		Padding = UDim.new(0, 4),
	}, lobbiesScroll)
	create("UIPadding", {
		Name = "Padding",
		PaddingTop = UDim.new(0, 2),
		PaddingBottom = UDim.new(0, 6),
		PaddingLeft = UDim.new(0, 2),
		PaddingRight = UDim.new(0, 6),
	}, lobbiesScroll)
	voyage.lobbiesScroll = lobbiesScroll
	voyage.lobbiesEmpty = create("TextLabel", {
		Name = "EmptyLabel",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.66),
		Size = UDim2.new(0.84, 0, 0, 30),
		BackgroundTransparency = 1,
		Text = "No public lobbies yet — create a crew!",
		TextColor3 = palette.MutedInk,
		TextXAlignment = Enum.TextXAlignment.Center,
		TextYAlignment = Enum.TextYAlignment.Center,
		TextWrapped = true,
		ZIndex = 21,
	}, lobbiesPage)
	theme.applyFont(voyage.lobbiesEmpty, 18)

	-- 3. CREATE A CREW ---------------------------------------------------------
	local createPage = newPage("create")
	makePageHeader(self, createPage, "CREATE A CREW", "Choose your crew size and who can join.", true)
	local createRows = flow({
		Name = "Rows",
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.fromScale(0.5, 0.50),
		Size = UDim2.new(0.76, 0, 0, 104),
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
		ZIndex = 20,
	}, createPage)
	voyage.createRows = createRows

	local function makeSelectorRow(name: string, labelText: string, layoutOrder: number)
		local row = create("Frame", {
			Name = name,
			LayoutOrder = layoutOrder,
			Position = UDim2.fromOffset(0, 0),
			Size = UDim2.new(1, 0, 0, 48),
			BackgroundTransparency = 1,
			BorderSizePixel = 0,
			ZIndex = 20,
		}, createRows)
		local label = create("TextLabel", {
			Name = "Label",
			AnchorPoint = Vector2.new(0, 0.5),
			Position = UDim2.new(0.08, 0, 0.5, 0),
			Size = UDim2.new(0.42, 0, 1, 0),
			BackgroundTransparency = 1,
			Text = labelText,
			TextColor3 = palette.DarkWood,
			TextXAlignment = Enum.TextXAlignment.Left,
			TextYAlignment = Enum.TextYAlignment.Center,
			TextTruncate = Enum.TextTruncate.AtEnd,
			ZIndex = 21,
		}, row)
		theme.applyFont(label, 22)
		return row, label
	end

	local capacityRow, capacityLabel = makeSelectorRow("Row_MaxCrew", "MAX CREW", 1)
	local visibilityRow, visibilityLabel = makeSelectorRow("Row_Visibility", "VISIBILITY", 2)
	voyage.createRowCapacity = capacityRow
	voyage.createRowVisibility = visibilityRow
	voyage.createCapacityLabel = capacityLabel
	voyage.createVisibilityLabel = visibilityLabel

	local ARROW_SIZE = 26
	local ARROW_GAP = 14
	local function buildArrowSelector(namePrefix: string, row: Instance, onCycle: (number) -> ()): any
		local holder = create("Frame", {
			Name = namePrefix .. "_Selector",
			AnchorPoint = Vector2.new(1, 0.5),
			Position = UDim2.new(1, 0, 0.5, 0),
			Size = UDim2.new(0.52, 0, 1, 0),
			BackgroundTransparency = 1,
			BorderSizePixel = 0,
			ZIndex = 21,
		}, row)
		local valueLabel = create("TextLabel", {
			Name = "Value",
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromScale(0.5, 0.5),
			Size = UDim2.new(0.64, 0, 1, 0),
			BackgroundTransparency = 1,
			Text = "",
			TextColor3 = palette.DarkWood,
			TextXAlignment = Enum.TextXAlignment.Center,
			TextYAlignment = Enum.TextYAlignment.Center,
			TextTruncate = Enum.TextTruncate.AtEnd,
			ZIndex = 22,
		}, holder)
		theme.applyFont(valueLabel, 24)
		local left = buildPageButton(self, holder, {
			name = namePrefix .. "_Left",
			text = if self.assets.ui_arrow_left then "" else "‹",
			icon = self.assets.ui_arrow_left,
			pill = true,
			page = "create",
			anchorPoint = Vector2.new(1, 0.5),
			position = UDim2.new(0.5, -(ARROW_GAP + ARROW_SIZE), 0.5, 0),
			size = UDim2.fromOffset(ARROW_SIZE, ARROW_SIZE),
			silent = true,
			onActivate = function()
				onCycle(-1)
			end,
		})
		local right = buildPageButton(self, holder, {
			name = namePrefix .. "_Right",
			text = if self.assets.ui_arrow_right then "" else "›",
			icon = self.assets.ui_arrow_right,
			pill = true,
			page = "create",
			anchorPoint = Vector2.new(0, 0.5),
			position = UDim2.new(0.5, ARROW_GAP + ARROW_SIZE, 0.5, 0),
			size = UDim2.fromOffset(ARROW_SIZE, ARROW_SIZE),
			silent = true,
			onActivate = function()
				onCycle(1)
			end,
		})
		self._navControls[left.button] = function(_direction: number)
			onCycle(-1)
		end
		self._navControls[right.button] = function(_direction: number)
			onCycle(1)
		end
		local selector: any = { holder = holder, valueLabel = valueLabel, left = left, right = right }
		-- Positions the arrows directly beside the measured value text so both
		-- "4" and "INVITE ONLY" keep a tight ~14 px gap on every viewport.
		function selector.layout()
			if touchFlow then
				local hit=left.button.Size.X.Offset
				valueLabel.Size=UDim2.new(1,-2*hit-8,1,0)
				left.button.Position=UDim2.new(0,hit,0.5,0)
				right.button.Position=UDim2.new(1,-hit,0.5,0)
				return
			end
			local fontSize = tonumber(valueLabel.TextSize) or 24
			local width = measureTextWidth(valueLabel.Text, fontSize)
			local halfSpan = width * 0.5 + ARROW_GAP
			valueLabel.Size = UDim2.new(0, math.max(width + 16, 36), 1, 0)
			left.button.Position = UDim2.new(0.5, -halfSpan, 0.5, 0)
			right.button.Position = UDim2.new(0.5, halfSpan, 0.5, 0)
		end
		selector.layout()
		return selector
	end

	local function refreshCreateControls()
		if voyage.createCapacitySelector ~= nil then
			voyage.createCapacitySelector.valueLabel.Text = tostring(self._createCapacity)
			voyage.createCapacitySelector.layout()
		end
		if voyage.createVisibilitySelector ~= nil then
			voyage.createVisibilitySelector.valueLabel.Text = if self._createVisibility == "InviteOnly" then "INVITE ONLY" else "PUBLIC"
			voyage.createVisibilitySelector.layout()
		end
	end
	local function cycleCapacity(direction: number)
		self._createCapacity = ((self._createCapacity - 1 + direction) % rosterCapacity()) + 1
		self:_sound("select")
		refreshCreateControls()
	end
	local function cycleVisibility(direction: number)
		self._createVisibility = if self._createVisibility == "Public" then "InviteOnly" else "Public"
		self:_sound("select")
		refreshCreateControls()
	end
	voyage.createCapacitySelector = buildArrowSelector("Cycle_MaxCrew", capacityRow, cycleCapacity)
	voyage.createVisibilitySelector = buildArrowSelector("Cycle_Visibility", visibilityRow, cycleVisibility)
	refreshCreateControls()

	local createActions = create("Frame", {
		Name = "Actions",
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.fromScale(0.5, 0.72),
		Size = UDim2.new(0.64, 0, 0, 36),
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
		ZIndex = 20,
	}, createPage)
	voyage.createActions = createActions
	buildPageButton(self, createActions, {
		name = "CreateLobbyButton",
		text = "CREATE LOBBY",
		page = "create",
		anchorPoint = Vector2.new(0, 0.5),
		position = UDim2.fromScale(0, 0.5),
		size = UDim2.new(0.62, -4, 1, 0),
		onActivate = function()
			self:_createLobbyRequest()
		end,
	})
	buildPageButton(self, createActions, {
		name = "BackButton",
		text = "BACK",
		page = "create",
		anchorPoint = Vector2.new(0, 0.5),
		position = UDim2.fromScale(0.64, 0.5),
		size = UDim2.new(0.36, -4, 1, 0),
		onActivate = function()
			self:_showVoyagePage("lobbies")
		end,
		silent = true,
	})

	-- 4. CREW LOBBY ROOM -------------------------------------------------------
	local crewPage = newPage("crew")
	makePageHeader(self, crewPage, "YOUR CREW")
	local crewFlow = flow({
		Name = "CrewFlow",
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.fromScale(0.5, 0.45),
		Size = UDim2.new(0.72, 0, 0, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
		ZIndex = 20,
	}, crewPage)
	create("UIListLayout", {
		Name = "Flow",
		FillDirection = Enum.FillDirection.Vertical,
		HorizontalAlignment = Enum.HorizontalAlignment.Center,
		SortOrder = Enum.SortOrder.LayoutOrder,
		Padding = UDim.new(0, 4),
	}, crewFlow)
	voyage.crewFlow = crewFlow

	local infoRow = create("Frame", {
		Name = "InfoRow",
		LayoutOrder = 1,
		Size = UDim2.new(1, 0, 0, 24),
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
		ZIndex = 20,
	}, crewFlow)
	voyage.crewInfoRow = infoRow
	voyage.crewCaptain = create("TextLabel", {
		Name = "Captain",
		AnchorPoint = Vector2.new(0, 0.5),
		Position = UDim2.new(0, 4, 0.5, 0),
		Size = UDim2.new(0.66, 0, 1, 0),
		BackgroundTransparency = 1,
		Text = "CAPTAIN: —",
		TextColor3 = palette.DarkWood,
		TextXAlignment = Enum.TextXAlignment.Left,
		TextYAlignment = Enum.TextYAlignment.Center,
		TextTruncate = Enum.TextTruncate.AtEnd,
		ZIndex = 21,
	}, infoRow)
	theme.applyFont(voyage.crewCaptain, 20)
	voyage.crewSize = create("TextLabel", {
		Name = "CrewSize",
		AnchorPoint = Vector2.new(1, 0.5),
		Position = UDim2.new(1, 0, 0.5, 0),
		Size = UDim2.new(0.34, 0, 1, 0),
		BackgroundTransparency = 1,
		Text = "CREW SIZE 0/" .. tostring(rosterCapacity()),
		TextColor3 = palette.DarkWood,
		TextXAlignment = Enum.TextXAlignment.Right,
		TextYAlignment = Enum.TextYAlignment.Center,
		ZIndex = 21,
	}, infoRow)
	theme.applyFont(voyage.crewSize, 18)

	-- V1.2 stays within the original title board opening, but six member
	-- rows can scroll independently rather than shrinking names/kick controls.
	local rosterParent: Instance = crewFlow
	if rosterCapacity() == 6 then
		local roster = create("ScrollingFrame", {
			Name = "SixPlayerRoster", LayoutOrder = 2,
			Size = UDim2.new(1, 0, 0, 132), BackgroundTransparency = 1,
			BorderSizePixel = 0, CanvasSize = UDim2.new(), AutomaticCanvasSize = Enum.AutomaticSize.Y,
			ScrollingDirection = Enum.ScrollingDirection.Y, ScrollBarThickness = 4,
			ScrollBarImageColor3 = palette.AgedGold, ClipsDescendants = true, ZIndex = 20,
		}, crewFlow)
		create("UIListLayout", { FillDirection = Enum.FillDirection.Vertical, HorizontalAlignment = Enum.HorizontalAlignment.Center, SortOrder = Enum.SortOrder.LayoutOrder, Padding = UDim.new(0, 4) }, roster)
		voyage.crewRoster = roster
		rosterParent = roster
	end
	for i = 1, rosterCapacity() do
		local slot = create("Frame", {
			Name = "Slot" .. tostring(i),
			LayoutOrder = 1 + i,
			Size = UDim2.new(1, 0, 0, 30),
			BackgroundColor3 = palette.DarkWood,
			BackgroundTransparency = 0.94,
			BorderSizePixel = 0,
			ZIndex = 20,
		}, rosterParent)
		create("UICorner", { CornerRadius = UDim.new(0, 4) }, slot)
		local indexLabel = create("TextLabel", {
			Name = "Index",
			AnchorPoint = Vector2.new(0, 0.5),
			Position = UDim2.new(0, 12, 0.5, 0),
			Size = UDim2.new(0, 24, 1, 0),
			BackgroundTransparency = 1,
			Text = tostring(i),
			TextColor3 = palette.MutedInk,
			TextXAlignment = Enum.TextXAlignment.Left,
			TextYAlignment = Enum.TextYAlignment.Center,
			ZIndex = 21,
		}, slot)
		local nameLabel = create("TextLabel", {
			Name = "Name",
			AnchorPoint = Vector2.new(0, 0.5),
			Position = UDim2.new(0, 40, 0.5, 0),
			Size = UDim2.new(0.62, 0, 1, 0),
			BackgroundTransparency = 1,
			Text = "Empty",
			TextColor3 = palette.MutedInk,
			TextXAlignment = Enum.TextXAlignment.Left,
			TextYAlignment = Enum.TextYAlignment.Center,
			TextTruncate = Enum.TextTruncate.AtEnd,
			ZIndex = 21,
		}, slot)
		local roleLabel = create("TextLabel", {
			Name = "Role",
			AnchorPoint = Vector2.new(1, 0.5),
			Position = UDim2.new(1, -10, 0.5, 0),
			Size = UDim2.new(0, 86, 1, 0),
			BackgroundTransparency = 1,
			Text = "",
			TextColor3 = palette.AgedGold,
			TextXAlignment = Enum.TextXAlignment.Right,
			TextYAlignment = Enum.TextYAlignment.Center,
			ZIndex = 21,
		}, slot)
		theme.applyFont(indexLabel, 14)
		theme.applyFont(nameLabel, 20)
		theme.applyFont(roleLabel, 12)
		local record: any = {frame=slot,index=indexLabel,name=nameLabel,role=roleLabel,kickUserId=nil,kick=nil,kickPointers=setmetatable({},{__mode="k"})}
		record.kick = buildPageButton(self, slot, {
			name = "KickButton",
			text = "KICK",
			page = "crew",
			dynamic = true,
			pill = true,
			visible = false,
			anchorPoint = Vector2.new(1, 0.5),
			position = UDim2.new(1, -8, 0.5, 0),
			size = UDim2.fromOffset(48, 20),
			fontSize = 11,
			silent = true,
			onActivate = function(input)
				local target=record.kickUserId
				-- Roster positions can change during a physical press. Never
				-- kick the new occupant of a slot on an old touch or mouse tap.
				if input and input.UserInputType==Enum.UserInputType.Touch then
					local original=record.kickPointers[input];record.kickPointers[input]=nil
					if not original or original~=target then return end
				elseif input and input.UserInputType==Enum.UserInputType.MouseButton1 then
					local original=record.kickMouse;record.kickMouse=nil
					if not original or original~=target then return end
				end
				if target~=nil then self:_kickPlayer(target)end
			end,
		})
		record.kick.button.InputBegan:Connect(function(input)
			if self._destroyed or self._inputLocked or not record.kick.button.Visible then return end
			if input.UserInputType==Enum.UserInputType.Touch then record.kickPointers[input]=record.kickUserId
			elseif input.UserInputType==Enum.UserInputType.MouseButton1 then record.kickMouse=record.kickUserId end
		end)
		voyage.crewSlots[i] = record
	end

	local inviteRow = create("Frame", {
		Name = "InviteRow",
		LayoutOrder = 6,
		Size = UDim2.new(1, 0, 0, 32),
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
		Visible = false,
		ZIndex = 20,
	}, crewFlow)
	voyage.inviteRow = inviteRow
	voyage.inviteButton = buildPageButton(self, inviteRow, {
		name = "InviteButton",
		text = "INVITE",
		page = "crew",
		visible = false,
		anchorPoint = Vector2.new(0.5, 0.5),
		position = UDim2.fromScale(0.5, 0.5),
		size = UDim2.new(0.46, 0, 1, 0),
		fontSize = 16,
		silent = true,
		onActivate = function()
			self:_openInvitePanel()
		end,
	})

	voyage.crewMessage = create("TextLabel", {
		Name = "Message",
		LayoutOrder = 7,
		Size = UDim2.new(1, 0, 0, 18),
		BackgroundTransparency = 1,
		Text = "",
		TextColor3 = palette.MutedInk,
		TextXAlignment = Enum.TextXAlignment.Center,
		TextYAlignment = Enum.TextYAlignment.Center,
		TextTruncate = Enum.TextTruncate.AtEnd,
		Visible = false,
		ZIndex = 21,
	}, crewFlow)
	theme.applyFont(voyage.crewMessage, 14)

	voyage.waitingLabel = create("TextLabel", {
		Name = "Waiting",
		LayoutOrder = 8,
		Size = UDim2.new(1, 0, 0, 18),
		BackgroundTransparency = 1,
		Text = "Waiting for the captain to set sail…",
		TextColor3 = palette.MutedInk,
		TextXAlignment = Enum.TextXAlignment.Center,
		TextYAlignment = Enum.TextYAlignment.Center,
		TextTruncate = Enum.TextTruncate.AtEnd,
		Visible = false,
		ZIndex = 21,
	}, crewFlow)
	theme.applyFont(voyage.waitingLabel, 15)

	local crewActions = create("Frame", {
		Name = "Actions",
		LayoutOrder = 9,
		Size = UDim2.new(1, 0, 0, 40),
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
		ZIndex = 20,
	}, if touchFlow then crewPage else crewFlow)
	if touchFlow then
		crewActions.AnchorPoint=Vector2.new(.5,0)
		-- Keep invite accessible before the independently scrollable member slots.
		voyage.inviteRow.LayoutOrder=2
		if voyage.crewRoster then
			voyage.crewRoster.LayoutOrder=3
			voyage.crewRoster.ScrollingEnabled=false
		end
	end
	voyage.crewActions = crewActions
	voyage.setSail = buildPageButton(self, crewActions, {
		name = "SetSailButton",
		text = "SET SAIL",
		page = "crew",
		visible = false,
		anchorPoint = Vector2.new(0, 0.5),
		position = UDim2.new(0, 0, 0.5, 0),
		size = UDim2.new(0.49, -2, 1, 0),
		silent = true,
		onActivate = function()
			self:_startCountdownRequest()
		end,
	})
	voyage.leaveCrew=buildPageButton(self, crewActions, {
		name = "LeaveCrewButton",
		text = "LEAVE CREW",
		page = "crew",
		anchorPoint = Vector2.new(0, 0.5),
		position = UDim2.new(0.51, 2, 0.5, 0),
		size = UDim2.new(0.49, -2, 1, 0),
		onActivate = function()
			self:_leaveLobby()
		end,
	})

	-- 5. COUNTDOWN / PREPARING -------------------------------------------------
	local countdownPage = newPage("countdown")
	makePageHeader(self, countdownPage, "VOYAGE DEPARTS IN")
	voyage.countdownNumber = create("TextLabel", {
		Name = "CountdownNumber",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.60),
		Size = UDim2.new(0.6, 0, 0, 120),
		BackgroundTransparency = 1,
		Text = "5",
		TextColor3 = palette.DarkWood,
		TextXAlignment = Enum.TextXAlignment.Center,
		TextYAlignment = Enum.TextYAlignment.Center,
		ZIndex = 22,
	}, countdownPage)
	theme.applyFont(voyage.countdownNumber, 112)
	voyage.preparingLabel = create("TextLabel", {
		Name = "PreparingLabel",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.60),
		Size = UDim2.new(0.82, 0, 0, 44),
		BackgroundTransparency = 1,
		Text = "PREPARING THE VOYAGE",
		TextColor3 = palette.DarkWood,
		TextXAlignment = Enum.TextXAlignment.Center,
		TextYAlignment = Enum.TextYAlignment.Center,
		Visible = false,
		ZIndex = 22,
	}, countdownPage)
	theme.applyFont(voyage.preparingLabel, 30)
	voyage.countdownSub = create("TextLabel", {
		Name = "CountdownSub",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.755),
		Size = UDim2.new(0.8, 0, 0, 22),
		BackgroundTransparency = 1,
		Text = "Hold fast — the storm is rising.",
		TextColor3 = palette.MutedInk,
		TextXAlignment = Enum.TextXAlignment.Center,
		TextYAlignment = Enum.TextYAlignment.Center,
		ZIndex = 21,
	}, countdownPage)
	theme.applyFont(voyage.countdownSub, 16)
	voyage.cancelCountdown = buildPageButton(self, countdownPage, {
		name = "CancelCountdownButton",
		text = "CANCEL",
		page = "countdown",
		visible = false,
		anchorPoint = Vector2.new(0.5, 0.5),
		position = UDim2.fromScale(0.5, 0.85),
		size = UDim2.new(0.3, 0, 0, 40),
		onActivate = function()
			self:_cancelCountdownRequest()
		end,
	})

	-- Shared status / error line (bottom of the parchment, above the frame trim).
	voyage.status = create("TextLabel", {
		Name = "VoyageStatus",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.94),
		Size = UDim2.new(0.86, 0, 0, 24),
		BackgroundTransparency = 1,
		Text = "",
		TextColor3 = palette.DarkWood,
		TextXAlignment = Enum.TextXAlignment.Center,
		TextYAlignment = Enum.TextYAlignment.Center,
		TextWrapped = true,
		Visible = false,
		ZIndex = 25,
	}, root)
	theme.applyFont(voyage.status, 20)

	-- 6. INVITE PANEL (host-only crew overlay) ---------------------------------
	local invitePanel = create("Frame", {
		Name = "InvitePanel",
		Size = UDim2.fromScale(1, 1),
		BackgroundColor3 = palette.Midnight,
		BackgroundTransparency = 0.45,
		BorderSizePixel = 0,
		Visible = false,
		Active = true,
		ZIndex = 35,
	}, root)
	voyage.invitePanel = invitePanel
	local inviteCard = create("Frame", {
		Name = "Card",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.52),
		Size = UDim2.new(0.60, 0, 0.66, 0),
		BackgroundColor3 = palette.ParchmentBase,
		BackgroundTransparency = 0,
		BorderSizePixel = 0,
		Active = true,
		ZIndex = 36,
	}, invitePanel)
	voyage.inviteCard = inviteCard
	create("UICorner", { CornerRadius = UDim.new(0, 8) }, inviteCard)
	create("UIStroke", {
		Name = "CardStroke",
		Color = palette.AgedGold,
		Thickness = 2.5,
		Transparency = 0.15,
		ApplyStrokeMode = Enum.ApplyStrokeMode.Border,
	}, inviteCard)
	voyage.inviteTitle = create("TextLabel", {
		Name = "Heading",
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.fromScale(0.5, 0.055),
		Size = UDim2.new(0.86, 0, 0, 30),
		BackgroundTransparency = 1,
		Text = "INVITE A SAILOR",
		TextColor3 = palette.DarkWood,
		TextXAlignment = Enum.TextXAlignment.Center,
		TextYAlignment = Enum.TextYAlignment.Center,
		ZIndex = 38,
	}, inviteCard)
	theme.applyFont(voyage.inviteTitle, 22)
	voyage.inviteHint = create("TextLabel", {
		Name = "Hint",
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.fromScale(0.5, 0.155),
		Size = UDim2.new(0.86, 0, 0, 18),
		BackgroundTransparency = 1,
		Text = "Choose a sailor on this server.",
		TextColor3 = palette.MutedInk,
		TextXAlignment = Enum.TextXAlignment.Center,
		TextYAlignment = Enum.TextYAlignment.Center,
		ZIndex = 38,
	}, inviteCard)
	theme.applyFont(voyage.inviteHint, 14)
	local inviteScroll = create("ScrollingFrame", {
		Name = "List",
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.fromScale(0.5, 0.23),
		Size = UDim2.new(0.88, 0, 0.58, 0),
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
		CanvasSize = UDim2.new(0, 0, 0, 0),
		AutomaticCanvasSize = Enum.AutomaticSize.Y,
		ScrollingDirection = Enum.ScrollingDirection.Y,
		ScrollingEnabled = true,
		ScrollBarThickness = 4,
		ScrollBarImageColor3 = palette.AgedGold,
		ScrollBarImageTransparency = 0.35,
		ClipsDescendants = true,
		ZIndex = 37,
	}, inviteCard)
	create("UIListLayout", {
		Name = "Rows",
		FillDirection = Enum.FillDirection.Vertical,
		HorizontalAlignment = Enum.HorizontalAlignment.Center,
		SortOrder = Enum.SortOrder.LayoutOrder,
		Padding = UDim.new(0, 4),
	}, inviteScroll)
	create("UIPadding", {
		Name = "Padding",
		PaddingTop = UDim.new(0, 2),
		PaddingBottom = UDim.new(0, 6),
		PaddingLeft = UDim.new(0, 2),
		PaddingRight = UDim.new(0, 6),
	}, inviteScroll)
	voyage.inviteScroll = inviteScroll
	voyage.inviteEmpty = create("TextLabel", {
		Name = "Empty",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.52),
		Size = UDim2.new(0.84, 0, 0, 40),
		BackgroundTransparency = 1,
		Text = "Looking for sailors…",
		TextColor3 = palette.MutedInk,
		TextXAlignment = Enum.TextXAlignment.Center,
		TextYAlignment = Enum.TextYAlignment.Center,
		TextWrapped = true,
		ZIndex = 38,
	}, inviteCard)
	theme.applyFont(voyage.inviteEmpty, 16)
	voyage.inviteClose = buildPageButton(self, inviteCard, {
		name = "InviteCloseButton",
		text = "CLOSE",
		page = "crew",
		dynamic = true,
		pill = true,
		anchorPoint = Vector2.new(0.5, 0.5),
		position = UDim2.fromScale(0.5, 0.90),
		size = UDim2.new(0.34, 0, 0, 32),
		fontSize = 15,
		zIndex = 38,
		silent = true,
		onActivate = function()
			self:_closeInvitePanel()
		end,
	})

	-- 7. INCOMING INVITE TOAST (screen-space so it shows over title + all pages)
	local toast = create("Frame", {
		Name = "InviteToast",
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.new(0.5, 0, 0, 24),
		Size = UDim2.new(0.44, 0, 0, 108),
		BackgroundColor3 = palette.DarkWood,
		BackgroundTransparency = 0.04,
		BorderSizePixel = 0,
		Visible = false,
		Active = true,
		ZIndex = 90,
	}, gui)
	create("UICorner", { CornerRadius = UDim.new(0, 6) }, toast)
	create("UIStroke", {
		Name = "ToastStroke",
		Color = palette.LightAntiqueGold,
		Thickness = 1.5,
		Transparency = 0.25,
		ApplyStrokeMode = Enum.ApplyStrokeMode.Border,
	}, toast)
	create("UISizeConstraint", {
		Name = "ToastSize",
		MinSize = Vector2.new(280, 96),
		MaxSize = Vector2.new(540, 130),
	}, toast)
	voyage.inviteToast = toast
	voyage.inviteToastTitle = create("TextLabel", {
		Name = "Title",
		AnchorPoint = Vector2.new(0, 0),
		Position = UDim2.new(0.04, 0, 0, 8),
		Size = UDim2.new(0.92, 0, 0, 16),
		BackgroundTransparency = 1,
		Text = "CREW INVITATION",
		TextColor3 = palette.LightAntiqueGold,
		TextXAlignment = Enum.TextXAlignment.Left,
		TextYAlignment = Enum.TextYAlignment.Center,
		ZIndex = 92,
	}, toast)
	theme.applyFont(voyage.inviteToastTitle, 13)
	voyage.inviteToastMessage = create("TextLabel", {
		Name = "Message",
		AnchorPoint = Vector2.new(0, 0),
		Position = UDim2.new(0.04, 0, 0, 26),
		Size = UDim2.new(0.92, 0, 0, 38),
		BackgroundTransparency = 1,
		Text = "",
		TextColor3 = palette.ParchmentBase,
		TextXAlignment = Enum.TextXAlignment.Left,
		TextYAlignment = Enum.TextYAlignment.Center,
		TextWrapped = true,
		ZIndex = 92,
	}, toast)
	theme.applyFont(voyage.inviteToastMessage, 17)
	voyage.inviteAccept = buildPageButton(self, toast, {
		name = "AcceptInviteButton",
		text = "ACCEPT",
		page = "toast",
		floating = true,
		pill = true,
		visible = false,
		anchorPoint = Vector2.new(0.5, 1),
		position = UDim2.new(0.32, 0, 1, -8),
		size = UDim2.new(0.34, 0, 0, 30),
		fontSize = 15,
		zIndex = 92,
		onActivate = function()
			self:_respondInvite(true)
		end,
	})
	voyage.inviteDecline = buildPageButton(self, toast, {
		name = "DeclineInviteButton",
		text = "DECLINE",
		page = "toast",
		floating = true,
		pill = true,
		visible = false,
		anchorPoint = Vector2.new(0.5, 1),
		position = UDim2.new(0.68, 0, 1, -8),
		size = UDim2.new(0.34, 0, 0, 30),
		fontSize = 15,
		zIndex = 92,
		silent = true,
		onActivate = function()
			self:_respondInvite(false)
		end,
	})

	return voyage
end

-- ---------------------------------------------------------------------------
-- Interface construction
-- ---------------------------------------------------------------------------

local function buildInterface(self: any)
	local theme = self.Theme
	local palette = theme.Palette
	local assets = self.assets

	local gui = create("ScreenGui", {
		Name = "MainMenuGui",
		ResetOnSpawn = false,
		DisplayOrder = 20,
		ZIndexBehavior = Enum.ZIndexBehavior.Sibling,
		IgnoreGuiInset = false,
		Enabled = false,
	})
	pcall(function()
		gui.ScreenInsets = Enum.ScreenInsets.CoreUISafeInsets
	end)
	self.gui = gui

	-- Shared invisible selection image so default gamepad boxes never draw.
	local blankSelection = create("Frame", {
		Name = "BlankSelectionImage",
		Size = UDim2.fromOffset(1, 1),
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
	})
	self._blankSelection = blankSelection

	-- Invisible probe measuring the core-UI safe area relative to the viewport.
	local probe = create("Frame", {
		Name = "SafeProbe",
		AnchorPoint = Vector2.new(0, 0),
		Position = UDim2.fromScale(0, 0),
		Size = UDim2.fromScale(1, 1),
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
		Active = false,
		ZIndex = -10,
	}, gui)

	-- BackgroundVignette (full bleed, non-interactive) ------------------------
	local vignetteUri = assets.menu_vignette
	local background = create("ImageLabel", {
		Name = "BackgroundVignette",
		AnchorPoint = Vector2.new(0, 0),
		Position = UDim2.fromOffset(0, 0),
		Size = UDim2.fromScale(1, 1),
		BackgroundColor3 = palette.Midnight,
		BackgroundTransparency = if vignetteUri then 1 else 0,
		BorderSizePixel = 0,
		ScaleType = Enum.ScaleType.Crop,
		Image = "",
		ImageTransparency = 0.1,
		Active = false,
		ZIndex = 1,
	}, gui)
	if vignetteUri then
		theme.applyImage(background, vignetteUri)
	else
		create("UIGradient", {
			Rotation = 90,
			Transparency = NumberSequence.new({
				NumberSequenceKeypoint.new(0, 0.5),
				NumberSequenceKeypoint.new(0.4, 1),
				NumberSequenceKeypoint.new(0.6, 1),
				NumberSequenceKeypoint.new(1, 0.55),
			}),
		}, background)
	end

	-- TransitionOverlay (full bleed; on top of the board) ---------------------
	local overlay = create("Frame", {
		Name = "TransitionOverlay",
		AnchorPoint = Vector2.new(0, 0),
		Position = UDim2.fromOffset(0, 0),
		Size = UDim2.fromScale(1, 1),
		BackgroundColor3 = palette.Midnight,
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
		Active = false,
		ZIndex = 100,
	}, gui)
	local routeWipe = create("Frame", {
		Name = "RouteWipe",
		AnchorPoint = Vector2.new(0, 0.5),
		Position = UDim2.fromScale(0, 0.5),
		Size = UDim2.new(0, 0, 0, 3),
		BackgroundColor3 = palette.LightAntiqueGold,
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
		ZIndex = 101,
	}, overlay)
	local voyageLabel = create("TextLabel", {
		Name = "VoyageLabel",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.new(0.5, 0, 0.5, -36),
		Size = UDim2.new(0.7, 0, 0, 40),
		BackgroundTransparency = 1,
		Text = "Raising the sails…",
		TextColor3 = palette.ParchmentBase,
		TextTransparency = 1,
		TextXAlignment = Enum.TextXAlignment.Center,
		TextYAlignment = Enum.TextYAlignment.Center,
		ZIndex = 102,
	}, overlay)
	theme.applyFont(voyageLabel, 26)

	-- MenuBoard ---------------------------------------------------------------
	local board = create("Frame", {
		Name = "MenuBoard",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromOffset(1152, 789),
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
		ClipsDescendants = false,
		ZIndex = 3,
	}, gui)
	local boardAspect = create("UIAspectRatioConstraint", {
		Name = "BoardAspect",
		AspectRatio = 1.46,
		AspectType = Enum.AspectType.FitWithinMaxSize,
		DominantAxis = Enum.DominantAxis.Width,
	}, board)
	create("UISizeConstraint", {
		Name = "BoardSizeConstraint",
		MinSize = Vector2.new(300, 200),
		MaxSize = Vector2.new(1400, 1000),
	}, board)
	local boardScale = create("UIScale", {
		Name = "LayoutScale",
		Scale = 1,
	}, board)

	-- BoardShadow
	local shadow = create("Frame", {
		Name = "BoardShadow",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.new(0.5, 0, 0.5, 12),
		Size = UDim2.fromScale(0.985, 0.985),
		BackgroundColor3 = palette.Midnight,
		BackgroundTransparency = 0.5,
		BorderSizePixel = 0,
		ZIndex = 0,
	}, board)
	create("UICorner", { CornerRadius = UDim.new(0, 16) }, shadow)

	-- ParchmentImage
	local parchmentUri = assets.menu_parchment_base
	local parchment = create("ImageLabel", {
		Name = "ParchmentImage",
		Size = UDim2.fromScale(1, 1),
		BackgroundColor3 = palette.ParchmentBase,
		BackgroundTransparency = if parchmentUri then 1 else 0,
		BorderSizePixel = 0,
		ScaleType = Enum.ScaleType.Crop,
		Image = "",
		ImageTransparency = 0,
		ZIndex = 1,
	}, board)
	if parchmentUri then
		theme.applyImage(parchment, parchmentUri)
	else
		-- Fallback gradient: ParchmentHighlight centre -> ParchmentBase -> shadow.
		create("UICorner", { CornerRadius = UDim.new(0, 8) }, parchment)
		create("UIGradient", {
			Rotation = 90,
			Color = ColorSequence.new({
				ColorSequenceKeypoint.new(0, palette.ParchmentHighlight),
				ColorSequenceKeypoint.new(0.45, palette.ParchmentBase),
				ColorSequenceKeypoint.new(1, palette.ParchmentShadow),
			}),
		}, parchment)
	end

	-- CartographyOverlay
	local cartographyUri = assets.menu_cartography
	local cartography = create("ImageLabel", {
		Name = "CartographyOverlay",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromScale(0.97, 0.96),
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
		ScaleType = Enum.ScaleType.Crop,
		Image = "",
		ImageTransparency = 0.12,
		Visible = cartographyUri ~= nil,
		ZIndex = 2,
	}, board)
	if cartographyUri then
		theme.applyImage(cartography, cartographyUri)
	end

	-- BoardFrame (wood border + inner trim + optional ornament)
	local boardFrame = create("Frame", {
		Name = "BoardFrame",
		Size = UDim2.fromScale(1, 1),
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
		ZIndex = 8,
	}, board)
	create("UICorner", { CornerRadius = UDim.new(0, 9) }, boardFrame)
	create("UIStroke", { Color = palette.DarkWood, Thickness = 9, Transparency = 0.02 }, boardFrame)
	local innerTrim = create("Frame", {
		Name = "InnerTrim",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.new(1, -16, 1, -16),
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
		ZIndex = 8,
	}, board)
	create("UICorner", { CornerRadius = UDim.new(0, 5) }, innerTrim)
	create("UIStroke", { Color = palette.SecondaryWood, Thickness = 2.5, Transparency = 0.15 }, innerTrim)
	create("UIStroke", { Color = palette.AgedGold, Thickness = 1, Transparency = 0.55 }, innerTrim)
	local ornamentUri = assets.menu_frame_ornament
	if ornamentUri then
		local ornament = create("ImageLabel", {
			Name = "FrameOrnament",
			Size = UDim2.fromScale(1, 1),
			BackgroundTransparency = 1,
			BorderSizePixel = 0,
			ScaleType = Enum.ScaleType.Stretch,
			Image = "",
			ImageTransparency = 0.05,
			ZIndex = 9,
		}, board)
		theme.applyImage(ornament, ornamentUri)
	end

	-- TitleLogoImage ----------------------------------------------------------
	local titleLogo = create("Frame", {
		Name = "TitleLogoImage",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.155),
		Size = UDim2.fromScale(0.54, 0.116),
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
		ZIndex = 4,
	}, board)
	create("UIAspectRatioConstraint", {
		Name = "LogoAspect",
		AspectRatio = 6.78,
		AspectType = Enum.AspectType.FitWithinMaxSize,
		DominantAxis = Enum.DominantAxis.Width,
	}, titleLogo)
	create("UISizeConstraint", {
		Name = "LogoSizeConstraint",
		MinSize = Vector2.new(150, 22),
		MaxSize = Vector2.new(820, 122),
	}, titleLogo)
	local logoImage: ImageLabel? = nil
	if assets.menu_logo then
		logoImage = create("ImageLabel", {
			Name = "LogoImage",
			Size = UDim2.fromScale(1, 1),
			BackgroundTransparency = 1,
			BorderSizePixel = 0,
			ScaleType = Enum.ScaleType.Fit,
			Image = "",
			ImageTransparency = 0,
			ZIndex = 5,
		}, titleLogo)
		theme.applyImage(logoImage, assets.menu_logo)
	end
	local logoFallback = create("TextLabel", {
		Name = "LogoFallback",
		Size = UDim2.fromScale(1, 1),
		BackgroundTransparency = 1,
		Text = "TEMPEST TIDE",
		TextColor3 = palette.MainInk,
		TextTransparency = if logoImage then 1 else 0,
		Visible = logoImage == nil,
		TextScaled = false,
		TextWrapped = true,
		TextXAlignment = Enum.TextXAlignment.Center,
		TextYAlignment = Enum.TextYAlignment.Center,
		TextStrokeColor3 = palette.ParchmentHighlight,
		TextStrokeTransparency = 0.6,
		ZIndex = 5,
	}, titleLogo)
	theme.applyFont(logoFallback, 44)

	-- Tagline
	local tagline = create("TextLabel", {
		Name = "TaglineLabel",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.245),
		Size = UDim2.new(0.6, 0, 0, 22),
		BackgroundTransparency = 1,
		Text = "A Stormbound Voyage",
		TextColor3 = palette.MutedInk,
		TextXAlignment = Enum.TextXAlignment.Center,
		TextYAlignment = Enum.TextYAlignment.Center,
		ZIndex = 4,
	}, board)
	theme.applyFont(tagline, 15)

	-- Divider
	local divider = create("Frame", {
		Name = "Divider",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.29),
		Size = UDim2.new(0.30, 0, 0, 14),
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
		ZIndex = 4,
	}, board)
	local dividerUri = assets.menu_button_divider
	if dividerUri then
		local dividerImage = create("ImageLabel", {
			Name = "DividerOrnament",
			Size = UDim2.fromScale(1, 1),
			BackgroundTransparency = 1,
			BorderSizePixel = 0,
			ScaleType = Enum.ScaleType.Fit,
			Image = "",
			ImageTransparency = 0.05,
			ZIndex = 4,
		}, divider)
		theme.applyImage(dividerImage, dividerUri)
	else
		create("Frame", {
			Name = "DividerLine",
			AnchorPoint = Vector2.new(0, 0.5),
			Position = UDim2.new(0, 0, 0.5, 0),
			Size = UDim2.new(1, 0, 0, 1),
			BackgroundColor3 = palette.AgedGold,
			BackgroundTransparency = 0.35,
			BorderSizePixel = 0,
			ZIndex = 4,
		}, divider)
		create("Frame", {
			Name = "DividerDiamond",
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromScale(0.5, 0.5),
			Size = UDim2.fromOffset(7, 7),
			BackgroundColor3 = palette.AgedGold,
			BorderSizePixel = 0,
			Rotation = 45,
			ZIndex = 5,
		}, divider)
	end

	-- BoardHeading
	local heading = create("TextLabel", {
		Name = "BoardHeading",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.345),
		Size = UDim2.new(0.6, 0, 0, 26),
		BackgroundTransparency = 1,
		Text = "Chart your course",
		TextColor3 = palette.MutedInk,
		TextXAlignment = Enum.TextXAlignment.Center,
		TextYAlignment = Enum.TextYAlignment.Center,
		ZIndex = 4,
	}, board)
	theme.applyFont(heading, 20)

	-- MenuOptions -------------------------------------------------------------
	local options = create("Frame", {
		Name = "MenuOptions",
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.fromScale(0.5, 0.40),
		Size = UDim2.new(0.50, 0, 0, 0),
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
		AutomaticSize = Enum.AutomaticSize.Y,
		ZIndex = 5,
	}, board)
	local optionsList = create("UIListLayout", {
		Name = "OptionsList",
		FillDirection = Enum.FillDirection.Vertical,
		HorizontalAlignment = Enum.HorizontalAlignment.Center,
		SortOrder = Enum.SortOrder.LayoutOrder,
		Padding = UDim.new(0, 10),
	}, options)
	pcall(function()
		options.SelectionGroup = true
	end)

	-- VersionLabel
	local version = create("TextLabel", {
		Name = "VersionLabel",
		AnchorPoint = Vector2.new(0, 1),
		Position = UDim2.fromScale(0.06, 0.955),
		Size = UDim2.new(0.5, 0, 0, 18),
		BackgroundTransparency = 1,
		Text = "Tempest Tide  ·  v" .. tostring(theme.Version),
		TextColor3 = palette.MutedInk,
		TextXAlignment = Enum.TextXAlignment.Left,
		TextYAlignment = Enum.TextYAlignment.Center,
		ZIndex = 4,
	}, board)
	theme.applyFont(version, 12)

	-- Option buttons ----------------------------------------------------------
	local beginApi = buildOptionButton(self, options, "BeginVoyageButton", "BEGIN VOYAGE", 1, function()
		self.BeginVoyage:Fire()
		call(self.options.onBeginVoyage, self)
	end)
	local continueApi = buildOptionButton(self, options, "ContinueButton", "CONTINUE", 2, function()
		self.ContinueRequested:Fire()
		call(self.options.onContinue, self)
	end)
	local settingsApi = buildOptionButton(self, options, "SettingsButton", "SETTINGS", 3, function()
		self:_openPanel("settings")
	end, true)
	local creditsApi = buildOptionButton(self, options, "CreditsButton", "CREDITS", 4, function()
		self:_openPanel("credits")
	end, true)
	self._orderedApis = { beginApi, continueApi, settingsApi, creditsApi }

	-- SettingsPanel -----------------------------------------------------------
	local settingsPanel, settingsPaper = buildPanelShell(self, "SettingsPanel", board)

	local settingsTitle = create("TextLabel", {
		Name = "Title",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.075),
		Size = UDim2.new(0.5, 0, 0, 40),
		BackgroundTransparency = 1,
		Text = "Settings",
		TextColor3 = palette.DarkWood,
		TextXAlignment = Enum.TextXAlignment.Center,
		TextYAlignment = Enum.TextYAlignment.Center,
		ZIndex = 33,
	}, settingsPanel)
	theme.applyFont(settingsTitle, 32)

	local settingsDivider = create("Frame", {
		Name = "Divider",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.145),
		Size = UDim2.new(0.42, 0, 0, 1),
		BackgroundColor3 = palette.AgedGold,
		BackgroundTransparency = 0.4,
		BorderSizePixel = 0,
		ZIndex = 33,
	}, settingsPanel)

	local settingsClose = create("TextButton", {
		Name = "CloseButton",
		AnchorPoint = Vector2.new(1, 0.5),
		Position = UDim2.fromScale(0.955, 0.09),
		Size = UDim2.fromOffset(116, 44),
		BackgroundColor3 = palette.DarkWood,
		BackgroundTransparency = 0.05,
		BorderSizePixel = 0,
		AutoButtonColor = false,
		Selectable = true,
		Active = true,
		Text = "Close",
		TextColor3 = palette.LightAntiqueGold,
		SelectionImageObject = self._blankSelection,
		ZIndex = 34,
	}, settingsPanel)
	theme.applyFont(settingsClose, 22)
	create("UICorner", { CornerRadius = UDim.new(0, 5) }, settingsClose)
	local settingsCloseStroke = create("UIStroke", {
		Color = palette.LightAntiqueGold,
		Thickness = 1,
		Transparency = 0.35,
		ApplyStrokeMode = Enum.ApplyStrokeMode.Border,
	}, settingsClose)
	table.insert(self._controls, { obj = settingsClose, selectable = true })

	local settingsScroll = create("ScrollingFrame", {
		Name = "SettingsScroll",
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.fromScale(0.5, 0.175),
		Size = UDim2.new(0.86, 0, 0.76, 0),
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
		CanvasSize = UDim2.new(0, 0, 0, 0),
		AutomaticCanvasSize = Enum.AutomaticSize.Y,
		ScrollingDirection = Enum.ScrollingDirection.Y,
		ScrollingEnabled = true,
		ScrollBarThickness = 4,
		ScrollBarImageColor3 = palette.AgedGold,
		ScrollBarImageTransparency = 0.35,
		ClipsDescendants = true,
		ZIndex = 31,
	}, settingsPanel)
	create("UIListLayout", {
		Name = "Rows",
		FillDirection = Enum.FillDirection.Vertical,
		HorizontalAlignment = Enum.HorizontalAlignment.Center,
		SortOrder = Enum.SortOrder.LayoutOrder,
		Padding = UDim.new(0, 6),
	}, settingsScroll)
	create("UIPadding", {
		Name = "Padding",
		PaddingTop = UDim.new(0, 4),
		PaddingBottom = UDim.new(0, 8),
		PaddingLeft = UDim.new(0, 4),
		PaddingRight = UDim.new(0, 4),
	}, settingsScroll)

	-- Rows (built before the panels' layout metrics are applied).
	self._rows = {}
	makeSliderRow(self, settingsScroll, "MusicVolume", "Music", 1)
	makeSliderRow(self, settingsScroll, "SfxVolume", "Effects", 2)
	makeSliderRow(self, settingsScroll, "AmbienceVolume", "Ambience", 3)
	-- Platform graphics quality is controlled by Roblox; no unsupported title row.
	makeCycleRow(self,settingsScroll,"WaveSound",if rosterCapacity()==6 then "Title waves"else "Wave Sound",WAVE_SOUND_OPTIONS,5)
	-- Camera sensitivity has a real saved control in V1.2 gameplay Settings.
	makeToggleRow(self, settingsScroll, "ReducedMotion", "Reduced Motion", 7)
	makeToggleRow(self, settingsScroll, "Subtitles", "Subtitles", 8)

	for _, row in ipairs(self._rows) do
		table.insert(self._controls, { obj = row.track or row.button, selectable = true })
	end

	local function bindClose(button: any, stroke: any, panelKind: string)
		button.MouseEnter:Connect(function()
			if self._destroyed or self._inputLocked or self._panel ~= panelKind then
				return
			end
			if GuiService.SelectedObject ~= button then
				GuiService.SelectedObject = button
			end
		end)
		button.SelectionGained:Connect(function()
			stroke.Transparency = 0
			stroke.Thickness = 2.2
		end)
		button.SelectionLost:Connect(function()
			stroke.Transparency = 0.4
			stroke.Thickness = 1.5
		end)
		button.Activated:Connect(function()
			if self._destroyed or self._inputLocked then
				return
			end
			self:_sound("panel_close")
			self:_closePanel(false)
		end)
	end
	bindClose(settingsClose, settingsCloseStroke, "settings")

	-- CreditsPanel ------------------------------------------------------------
	local creditsPanel, creditsPaper = buildPanelShell(self, "CreditsPanel", board)

	local creditsTitle = create("TextLabel", {
		Name = "Title",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.075),
		Size = UDim2.new(0.5, 0, 0, 40),
		BackgroundTransparency = 1,
		Text = "Credits",
		TextColor3 = palette.DarkWood,
		TextXAlignment = Enum.TextXAlignment.Center,
		TextYAlignment = Enum.TextYAlignment.Center,
		ZIndex = 33,
	}, creditsPanel)
	theme.applyFont(creditsTitle, 32)

	local creditsSubtitle = create("TextLabel", {
		Name = "Subtitle",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.128),
		Size = UDim2.new(0.7, 0, 0, 20),
		BackgroundTransparency = 1,
		Text = "TEMPEST TIDE  ·  A Stormbound Voyage",
		TextColor3 = palette.DarkWood,
		TextXAlignment = Enum.TextXAlignment.Center,
		TextYAlignment = Enum.TextYAlignment.Center,
		ZIndex = 33,
	}, creditsPanel)
	theme.applyFont(creditsSubtitle, 15)

	local creditsDivider = create("Frame", {
		Name = "Divider",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.162),
		Size = UDim2.new(0.42, 0, 0, 1),
		BackgroundColor3 = palette.AgedGold,
		BackgroundTransparency = 0.4,
		BorderSizePixel = 0,
		ZIndex = 33,
	}, creditsPanel)

	local creditsClose = create("TextButton", {
		Name = "CloseButton",
		AnchorPoint = Vector2.new(1, 0.5),
		Position = UDim2.fromScale(0.955, 0.09),
		Size = UDim2.fromOffset(116, 44),
		BackgroundColor3 = palette.DarkWood,
		BackgroundTransparency = 0.05,
		BorderSizePixel = 0,
		AutoButtonColor = false,
		Selectable = true,
		Active = true,
		Text = "Close",
		TextColor3 = palette.LightAntiqueGold,
		SelectionImageObject = self._blankSelection,
		ZIndex = 34,
	}, creditsPanel)
	theme.applyFont(creditsClose, 22)
	create("UICorner", { CornerRadius = UDim.new(0, 5) }, creditsClose)
	local creditsCloseStroke = create("UIStroke", {
		Color = palette.LightAntiqueGold,
		Thickness = 1,
		Transparency = 0.35,
		ApplyStrokeMode = Enum.ApplyStrokeMode.Border,
	}, creditsClose)
	table.insert(self._controls, { obj = creditsClose, selectable = true })
	bindClose(creditsClose, creditsCloseStroke, "credits")

	local creditsScroll = create("ScrollingFrame", {
		Name = "CreditsScroll",
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.fromScale(0.5, 0.185),
		Size = UDim2.new(0.84, 0, 0.745, 0),
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
		CanvasSize = UDim2.new(0, 0, 0, 0),
		AutomaticCanvasSize = Enum.AutomaticSize.Y,
		ScrollingDirection = Enum.ScrollingDirection.Y,
		ScrollingEnabled = true,
		ScrollBarThickness = 4,
		ScrollBarImageColor3 = palette.AgedGold,
		ScrollBarImageTransparency = 0.35,
		ClipsDescendants = true,
		ZIndex = 31,
	}, creditsPanel)
	create("UIPadding", {
		Name = "Padding",
		PaddingTop = UDim.new(0, 4),
		PaddingBottom = UDim.new(0, 12),
		PaddingLeft = UDim.new(0, 6),
		PaddingRight = UDim.new(0, 8),
	}, creditsScroll)
	local creditsBody = create("TextLabel", {
		Name = "CreditsText",
		Position = UDim2.fromOffset(0, 0),
		Size = UDim2.new(1, 0, 0, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		BackgroundTransparency = 1,
		Text = theme.CreditsPlainText or "",
		TextColor3 = palette.DarkWood,
		TextWrapped = true,
		TextXAlignment = Enum.TextXAlignment.Left,
		TextYAlignment = Enum.TextYAlignment.Top,
		LineHeight = 1.12,
		ZIndex = 32,
	}, creditsScroll)
	theme.applyFont(creditsBody, 16)

	-- Voyage pages (Choose / Crew Lobbies / Create a Crew / Crew Lobby / Countdown)
	buildVoyagePages(self, board, gui)

	self.elements = {
		gui = gui,
		probe = probe,
		background = background,
		board = board,
		boardAspect = boardAspect,
		boardScale = boardScale,
		shadow = shadow,
		parchment = parchment,
		cartography = cartography,
		boardFrame = boardFrame,
		titleLogo = titleLogo,
		logoImage = logoImage,
		logoFallback = logoFallback,
		tagline = tagline,
		divider = divider,
		heading = heading,
		options = options,
		optionsList = optionsList,
		version = version,
		buttons = {
			BeginVoyage = beginApi.button,
			Continue = continueApi.button,
			Settings = settingsApi.button,
			Credits = creditsApi.button,
		},
		settingsPanel = settingsPanel,
		settings = {
			title = settingsTitle,
			divider = settingsDivider,
			scroll = settingsScroll,
			close = settingsClose,
			closeStroke = settingsCloseStroke,
			paper = settingsPaper,
		},
		creditsPanel = creditsPanel,
		credits = {
			title = creditsTitle,
			subtitle = creditsSubtitle,
			divider = creditsDivider,
			scroll = creditsScroll,
			body = creditsBody,
			close = creditsClose,
			closeStroke = creditsCloseStroke,
			paper = creditsPaper,
		},
		transitionOverlay = overlay,
		routeWipe = routeWipe,
		voyageLabel = voyageLabel,
		voyage = self._voyageElements,
	}
end

-- ---------------------------------------------------------------------------
-- Responsive layout
-- ---------------------------------------------------------------------------

local function updateFullBleed(self: any)
	local elements = self.elements
	if elements == nil or self.gui == nil then
		return
	end
	local probe = elements.probe
	local camera = Workspace.CurrentCamera
	local viewport = if camera ~= nil then camera.ViewportSize else self.gui.AbsoluteSize
	if viewport.X <= 1 or viewport.Y <= 1 then
		return
	end
	local position = probe.AbsolutePosition
	local size = probe.AbsoluteSize
	if size.X <= 1 or size.Y <= 1 then
		return
	end
	local left = math.floor(math.max(position.X, 0) + 0.5)
	local top = math.floor(math.max(position.Y, 0) + 0.5)
	local right = math.floor(math.max(viewport.X - (position.X + size.X), 0) + 0.5)
	local bottom = math.floor(math.max(viewport.Y - (position.Y + size.Y), 0) + 0.5)
	self._insets = { left = left, top = top, right = right, bottom = bottom }
	local insetPosition = UDim2.fromOffset(-left, -top)
	local insetSize = UDim2.new(1, left + right, 1, top + bottom)
	elements.background.Position = insetPosition
	elements.background.Size = insetSize
	elements.transitionOverlay.Position = insetPosition
	elements.transitionOverlay.Size = insetSize
end

local function applyVoyageResponsive(self: any, layout: any, mode: string)
	local voyage = self._voyageElements
	if voyage == nil then
		return
	end
	local theme = self.Theme
	local compact = mode == "compact"
	local portrait = mode == "portrait"
	local canvasH = math.max(layout.canvasH or 400, 180)
	-- When the 2D board overlays the ornate 3D frame, confine all voyage page
	-- content to the parchment opening (board y 0.181..0.862) so buttons such as
	-- BACK always stay inside the frame.
	local hasFrame = self._boardPlacement ~= nil
	local openingTop = if hasFrame then 0.181 else 0.02
	local openingBottom = if hasFrame then 0.860 else 0.97
	local openTopPx = math.floor(canvasH * openingTop)
	local openBottomPx = math.floor(canvasH * openingBottom)
	local touchFlow=self._touch and rosterCapacity()==6
	local uiScale=math.max(.1,layout.uiScale or 1)
	local hit=if touchFlow then math.ceil(theme.Layout.touchMinTarget/uiScale)else 0
	local statusH=if touchFlow then math.ceil(15/uiScale)else 0
	local statusBottom=openBottomPx
	if touchFlow then openBottomPx-=statusH+3 end
	local openH = math.max(openBottomPx - openTopPx, 80)
	local headingFont = if compact then 19 elseif portrait then 21 else 23
	local headingH = math.ceil(headingFont * 1.24)
	local subtitleFont = if compact then 11 elseif portrait then 12 else 13
	local optionFont = if compact then 20 elseif portrait then 22 else 24
	local optionH = 42
	local optionGap = 6
	local pillFont = if compact then 14 elseif portrait then 16 else 18
	if touchFlow then pillFont=math.max(pillFont,math.ceil(13/uiScale))end
	local actionH = if touchFlow then hit elseif compact then 32 elseif portrait then 34 else 36
	local infoFont = if compact then 14 elseif portrait then 15 else 16
	local sizeFont = if compact then 12 elseif portrait then 13 else 14
	local slotFont = if compact then 14 elseif portrait then 15 else 16
	local slotH = if compact then 24 elseif portrait then 26 else 28
	local gap = 3
	local topPx = openTopPx + math.max(2, math.floor(openH * 0.012))
	local placementCompact = hasFrame -- tighter header when inside the ornate opening
	local createSubtitleFont = if compact then 14 elseif portrait then 16 else 17
	local createSubtitleH = math.ceil(createSubtitleFont * 1.25)
	local arrowSize = if touchFlow then hit elseif compact then 22 elseif portrait then 24 else 26

	for _, page in pairs(voyage.pages) do
		local heading = page:FindFirstChild("Heading")
		local rule = page:FindFirstChild("Rule")
		local subtitle = page:FindFirstChild("Subtitle")
		local isChoose = page == voyage.pages.choose
		local isCreate = page == voyage.pages.create
		local isCrew = page == voyage.pages.crew
		local isCountdown = page == voyage.pages.countdown
		local useSubtitle = not touchFlow and not ((isCrew or isCountdown) and placementCompact)
		local pageHeadingFont = if isChoose then headingFont + (if compact then 1 else 2) else headingFont
		local pageHeadingH = math.ceil(pageHeadingFont * 1.24)
		local pageSubtitleFont = if isChoose
			then subtitleFont + (if compact then 1 else 2)
			elseif isCreate then createSubtitleFont
			else subtitleFont
		local pageSubtitleH = math.ceil(pageSubtitleFont * 1.25)
		if heading ~= nil and heading:IsA("TextLabel") then
			heading.Position = UDim2.new(0.5, 0, 0, topPx)
			heading.Size = UDim2.new(0.88, 0, 0, pageHeadingH)
			theme.applyFont(heading, pageHeadingFont)
		end
		local ruleY = topPx + pageHeadingH + 2
		if rule ~= nil and rule:IsA("Frame") then
			rule.Position = UDim2.new(0.5, 0, 0, ruleY)
			rule.Size = UDim2.new(0.34, 0, 0, 1)
		end
		if subtitle ~= nil and subtitle:IsA("TextLabel") then
			subtitle.Visible = useSubtitle
			subtitle.Position = UDim2.new(0.5, 0, 0, ruleY + 4)
			subtitle.Size = UDim2.new(0.86, 0, 0, pageSubtitleH)
			theme.applyFont(subtitle, pageSubtitleFont)
		end
	end

	local headerEnd = topPx + headingH + 6
	local contentNoSub = headerEnd + 4
	local chooseHeaderH = math.ceil((headingFont + (if compact then 1 else 2)) * 1.24)
	local chooseSubtitleH = math.ceil((subtitleFont + (if compact then 1 else 2)) * 1.25)
	local chooseContentWithSub = topPx + chooseHeaderH + 6 + chooseSubtitleH + 4
	local createContentWithSub = topPx + headingH + 6 + createSubtitleH + 4

	-- Choose page
	if voyage.pages.choose ~= nil then
		local listTop = if touchFlow then topPx+chooseHeaderH+7 else chooseContentWithSub+5
		local available = math.max((openBottomPx - 4) - listTop, if touchFlow then 1 else 90)
		local btnH = if touchFlow then hit else math.clamp(math.floor((available-optionGap*2)/3),26,optionH)
		voyage.chooseList.Position = UDim2.new(0.5, 0, 0, listTop)
		voyage.chooseList.Size = UDim2.new(if touchFlow then .88 elseif compact then 0.70 else 0.56, 0, 0, if touchFlow then available else 0)
		local listLayout = voyage.chooseList:FindFirstChildOfClass("UIListLayout")
		if listLayout ~= nil then
			listLayout.Padding = UDim.new(0, optionGap)
		end
		for _, api in ipairs(voyage.buttons.choose or {}) do
			api.button.Size = UDim2.new(1, 0, 0, btnH)
			theme.applyFont(api.button, if btnH < 34 then math.min(optionFont, 21) else optionFont)
		end
	end

	-- Crew Lobbies page
	if voyage.pages.lobbies ~= nil then
		voyage.lobbiesActions.Position = UDim2.new(0.5, 0, 0, headerEnd)
		voyage.lobbiesActions.Size = UDim2.new(if touchFlow then .92 elseif compact then 0.84 else 0.72, 0, 0, actionH)
		for _, api in ipairs(voyage.buttons.lobbies or {}) do
			if api.button.Parent == voyage.lobbiesActions then
				theme.applyFont(api.button, pillFont)
			end
		end
		local scrollTop = headerEnd + actionH + 5
		local scrollBottom = openBottomPx - 4
		voyage.lobbiesScroll.Position = UDim2.new(0.5, 0, 0, scrollTop)
		voyage.lobbiesScroll.Size = UDim2.new(if touchFlow then .94 elseif compact then 0.88 else 0.80, 0, 0, math.max(scrollBottom-scrollTop,if touchFlow then 1 else 40))
		voyage.lobbiesEmpty.Position = UDim2.new(0.5, 0, 0, math.floor((scrollTop + scrollBottom) * 0.5))
		theme.applyFont(voyage.lobbiesEmpty, if compact then 15 else 18)
		local rowH = if touchFlow then hit+8 elseif compact then 30 elseif portrait then 36 else 40
		local lobbyFont = if compact then 15 elseif portrait then 17 else 19
		local smallFont = if compact then 13 elseif portrait then 14 else 16
		if touchFlow then lobbyFont=math.max(lobbyFont,math.ceil(13/uiScale));smallFont=math.max(smallFont,math.ceil(11/uiScale))end
		self._voyageLobbyRowHeight = rowH
		self._voyageLobbyFont = lobbyFont
		self._voyageLobbySmallFont = smallFont
		local metricKey = string.format("%d|%d|%d", rowH, lobbyFont, smallFont)
		if metricKey ~= self._voyageLobbyMetricKey then
			self._voyageLobbyMetricKey = metricKey
			if type(self._voyageLobbies) == "table" then
				self:_renderLobbyList(self._voyageLobbies)
			end
		end
	end

	-- Create a Crew page
	if voyage.pages.create ~= nil then
		local rowsTop = if touchFlow then contentNoSub else createContentWithSub+2
		local createActionH = if touchFlow then hit else math.clamp(actionH,28,38)
		local avail = math.max((openBottomPx-4)-rowsTop-createActionH-6,if touchFlow then 1 else 80)
		local rowH = if touchFlow then hit else math.clamp(math.floor((avail-4)/2),26,44)
		voyage.createRows.Position=UDim2.new(.5,0,0,rowsTop)
		voyage.createRows.Size=UDim2.new(if touchFlow then .94 elseif compact then .84 else .74,0,0,if touchFlow then avail else rowH*2+4)
		if touchFlow then
			voyage.createRows.AutomaticCanvasSize=Enum.AutomaticSize.None
			voyage.createRows.CanvasSize=UDim2.fromOffset(0,rowH*2+6)
			for _,label in ipairs({voyage.createCapacityLabel,voyage.createVisibilityLabel}) do label.Position=UDim2.new(.02,0,.5,0);label.Size=UDim2.new(.30,0,1,0) end
			for _,selector in ipairs({voyage.createCapacitySelector,voyage.createVisibilitySelector}) do selector.holder.Size=UDim2.new(.68,-4,1,0) end
		end
		voyage.createRowCapacity.Position = UDim2.fromOffset(0, 0)
		voyage.createRowCapacity.Size = UDim2.new(1, 0, 0, rowH)
		voyage.createRowVisibility.Position = UDim2.fromOffset(0, rowH + 4)
		voyage.createRowVisibility.Size = UDim2.new(1, 0, 0, rowH)
		theme.applyFont(voyage.createCapacityLabel, if compact then 15 else 18)
		theme.applyFont(voyage.createVisibilityLabel, if compact then 15 else 18)
		if voyage.createCapacitySelector ~= nil then
			theme.applyFont(voyage.createCapacitySelector.valueLabel, pillFont + 3)
			voyage.createCapacitySelector.left.button.Size = UDim2.fromOffset(arrowSize, arrowSize)
			voyage.createCapacitySelector.right.button.Size = UDim2.fromOffset(arrowSize, arrowSize)
			voyage.createCapacitySelector.layout()
		end
		if voyage.createVisibilitySelector ~= nil then
			theme.applyFont(voyage.createVisibilitySelector.valueLabel, pillFont)
			voyage.createVisibilitySelector.left.button.Size = UDim2.fromOffset(arrowSize, arrowSize)
			voyage.createVisibilitySelector.right.button.Size = UDim2.fromOffset(arrowSize, arrowSize)
			voyage.createVisibilitySelector.layout()
		end
		voyage.createActions.Position=UDim2.new(.5,0,0,if touchFlow then openBottomPx-createActionH-4 else rowsTop+rowH*2+10)
		voyage.createActions.Size=UDim2.new(if touchFlow then .92 elseif compact then .84 else .64,0,0,createActionH)
		for _, api in ipairs(voyage.buttons.create or {}) do
			if api.button.Parent == voyage.createActions then
				theme.applyFont(api.button, pillFont)
			end
		end
	end

	-- Crew Lobby room
	if voyage.pages.crew ~= nil then
		local flowTop = contentNoSub
		voyage.crewFlow.Position = UDim2.new(0.5, 0, 0, flowTop)
		-- Inset from the parchment/wood board edges so CAPTAIN, slot labels and
		-- invite controls never touch the frame trim.
		voyage.crewFlow.Size=UDim2.new(if touchFlow then .94 elseif compact then .72 else .62,0,0,if touchFlow then math.max(1,openBottomPx-hit-10-flowTop)else 0)
		local flowLayout = voyage.crewFlow:FindFirstChildOfClass("UIListLayout")
		if flowLayout ~= nil then
			flowLayout.Padding = UDim.new(0, gap)
		end
		local crewActionH = if touchFlow then hit else math.clamp(actionH,28,34)
		local inviteH = if touchFlow then hit elseif compact then 24 else 28
		local msgH = if compact then 14 else 16
		local waitH = if compact then 14 else 16
		-- Fit info + invite + message + waiting + actions + 4 slots inside the opening.
		local avail = math.max((openBottomPx - 4) - flowTop, 110)
		local fixedH = 18 + inviteH + msgH + waitH + crewActionH
		local computedSlotH = math.clamp(math.floor((avail - fixedH - gap * 8) / 4), 15, slotH)
		if voyage.crewRoster ~= nil then
			-- Leave readable member rows and a separately scrollable viewport.
			computedSlotH=if touchFlow then hit+6 else math.max(34,computedSlotH)
			local rosterH=if touchFlow then rosterCapacity()*computedSlotH+(rosterCapacity()-1)*gap else math.max(44,math.min(4*computedSlotH+3*gap,avail-fixedH-5*gap))
			voyage.crewRoster.Size=UDim2.new(1,0,0,rosterH)
			local rosterLayout=voyage.crewRoster:FindFirstChildOfClass("UIListLayout")
			if rosterLayout then rosterLayout.Padding=UDim.new(0,gap) end
		end
		voyage.crewInfoRow.Size = UDim2.new(1, 0, 0, 18)
		theme.applyFont(voyage.crewCaptain, infoFont)
		theme.applyFont(voyage.crewSize, sizeFont)
		local kickW=if touchFlow then math.max(hit,52) elseif compact then 40 else 48
		local kickH=math.max(computedSlotH-6,14)
		for i = 1, rosterCapacity() do
			local slot = voyage.crewSlots[i]
			slot.frame.Size = UDim2.new(1, 0, 0, computedSlotH)
			theme.applyFont(slot.index, math.max(slotFont - 5, 9))
			theme.applyFont(slot.name, math.clamp(computedSlotH - 2, 11, slotFont))
			theme.applyFont(slot.role, if compact then 9 else 10)
			if touchFlow then
				slot.index.Position=UDim2.new(0,4,.5,0);slot.index.Size=UDim2.new(0,20,1,0)
				slot.name.Position=UDim2.new(0,26,.5,0);slot.name.Size=UDim2.new(1,-(kickW+38),1,0)
				slot.role.Size=UDim2.new(0,kickW+4,1,0)
			end
			if slot.kick ~= nil then
				slot.kick.button.Size = UDim2.fromOffset(kickW, kickH)
				slot.kick.button.Position = UDim2.new(1, -8, 0.5, 0)
				theme.applyFont(slot.kick.button,if touchFlow then math.ceil(12/uiScale)elseif compact then 9 else 11)
			end
		end
		voyage.inviteRow.Size = UDim2.new(1, 0, 0, inviteH)
		theme.applyFont(voyage.inviteButton.button, math.max(pillFont - 2, 12))
		theme.applyFont(voyage.waitingLabel, if compact then 12 else 14)
		theme.applyFont(voyage.crewMessage, if compact then 11 else 13)
		voyage.waitingLabel.Size = UDim2.new(1, 0, 0, waitH)
		voyage.crewMessage.Size = UDim2.new(1, 0, 0, msgH)
		if touchFlow then
			voyage.crewActions.Position=UDim2.new(.5,0,0,openBottomPx-crewActionH-4)
			voyage.crewActions.Size=UDim2.new(.92,0,0,crewActionH)
		else voyage.crewActions.Size=UDim2.new(1,0,0,crewActionH) end
		for _, api in ipairs(voyage.buttons.crew or {}) do
			theme.applyFont(api.button, pillFont)
		end
	end

	-- Invite panel (host-only crew overlay)
	if voyage.invitePanel ~= nil then
		voyage.inviteCard.Position = UDim2.fromScale(0.5, 0.52)
		voyage.inviteCard.Size = UDim2.new(if compact then 0.80 elseif portrait then 0.74 else 0.62, 0, 0.68, 0)
		local inviteTitleFont = if compact then 18 elseif portrait then 20 else 22
		theme.applyFont(voyage.inviteTitle, inviteTitleFont)
		voyage.inviteTitle.Position = UDim2.fromScale(0.5, 0.05)
		voyage.inviteTitle.Size = UDim2.new(0.86, 0, 0, math.ceil(inviteTitleFont * 1.25))
		theme.applyFont(voyage.inviteHint, if compact then 12 else 14)
		voyage.inviteHint.Position = UDim2.fromScale(0.5, 0.15)
		voyage.inviteHint.Size = UDim2.new(0.86, 0, 0, 18)
		voyage.inviteScroll.Position = UDim2.fromScale(0.5, 0.22)
		voyage.inviteScroll.Size = UDim2.new(0.88, 0, 0.60, 0)
		theme.applyFont(voyage.inviteEmpty, if compact then 14 else 16)
		voyage.inviteEmpty.Position = UDim2.fromScale(0.5, 0.52)
		voyage.inviteEmpty.Size = UDim2.new(0.84, 0, 0, 40)
		voyage.inviteClose.button.Position = UDim2.fromScale(0.5, 0.91)
		voyage.inviteClose.button.Size = UDim2.new(0.34, 0, 0, math.clamp(actionH, 26, 32))
		theme.applyFont(voyage.inviteClose.button, if compact then 12 else 15)
		if touchFlow then
			local cardH=math.max(1,statusBottom-openTopPx-4)
			voyage.inviteCard.Position=UDim2.new(.5,0,0,math.floor(openTopPx+cardH*.5))
			voyage.inviteCard.Size=UDim2.new(.94,0,0,cardH)
			local titleH=math.ceil(inviteTitleFont*1.25)
			voyage.inviteTitle.Position=UDim2.new(.5,0,0,4)
			voyage.inviteHint.Visible=false
			local listTop=titleH+8
			local listH=math.max(1,cardH-listTop-hit-10)
			voyage.inviteScroll.Position=UDim2.new(.5,0,0,listTop);voyage.inviteScroll.Size=UDim2.new(.94,0,0,listH)
			voyage.inviteEmpty.Position=UDim2.new(.5,0,0,math.floor(listTop+listH*.5))
			voyage.inviteClose.button.Position=UDim2.new(.5,0,0,math.floor(cardH-hit*.5-4))
			voyage.inviteClose.button.Size=UDim2.new(.44,0,0,hit)
		end
		local inviteRowH=if touchFlow then hit+8 elseif compact then 28 elseif portrait then 32 else 36
		local inviteFont = if compact then 14 elseif portrait then 16 else 18
		local inviteBtnFont = if compact then 12 elseif portrait then 13 else 14
		if touchFlow then inviteFont=math.max(inviteFont,math.ceil(13/uiScale));inviteBtnFont=math.max(inviteBtnFont,math.ceil(12/uiScale))end
		self._inviteRowHeight = inviteRowH
		self._inviteRowFont = inviteFont
		self._inviteRowSmallFont = inviteBtnFont
		local inviteMetricKey = string.format("%d|%d|%d", inviteRowH, inviteFont, inviteBtnFont)
		if inviteMetricKey ~= self._inviteRowMetricKey then
			self._inviteRowMetricKey = inviteMetricKey
			if self._invitePanelOpen == true and type(self._inviteList) == "table" then
				self:_renderInviteList(self._inviteList)
			end
		end
	end

	-- Incoming invite toast (screen-space, top centre)
	if voyage.inviteToast ~= nil then
		voyage.inviteToast.Position = UDim2.new(0.5, 0, 0, if compact then 10 else 22)
		voyage.inviteToast.Size=UDim2.new(if touchFlow then .9 elseif compact then .72 elseif portrait then .66 else .44,0,0,if touchFlow then 130 elseif compact then 98 else 108)
		theme.applyFont(voyage.inviteToastTitle, if compact then 11 else 13)
		voyage.inviteToastTitle.Position = UDim2.new(0.04, 0, 0, if compact then 6 else 8)
		voyage.inviteToastTitle.Size = UDim2.new(0.92, 0, 0, 16)
		theme.applyFont(voyage.inviteToastMessage, if compact then 14 else 17)
		voyage.inviteToastMessage.Position = UDim2.new(0.04, 0, 0, if compact then 24 else 28)
		voyage.inviteToastMessage.Size = UDim2.new(0.92, 0, 0, if compact then 34 else 38)
		local toastBtnH=if touchFlow then theme.Layout.touchMinTarget elseif compact then 26 else 30
		voyage.inviteAccept.button.Size = UDim2.new(0.34, 0, 0, toastBtnH)
		voyage.inviteAccept.button.Position = UDim2.new(0.32, 0, 1, if compact then -6 else -8)
		voyage.inviteDecline.button.Size = UDim2.new(0.34, 0, 0, toastBtnH)
		voyage.inviteDecline.button.Position = UDim2.new(0.68, 0, 1, if compact then -6 else -8)
		theme.applyFont(voyage.inviteAccept.button, if compact then 12 else 15)
		theme.applyFont(voyage.inviteDecline.button, if compact then 12 else 15)
	end

	-- Countdown / Preparing page
	if voyage.pages.countdown ~= nil then
		local bigFont = if compact then 54 elseif portrait then 76 else 92
		local cancelH=if touchFlow then hit else math.clamp(actionH,28,38)
		local cancelY=math.floor(openBottomPx-(if touchFlow then cancelH*.5 else cancelH)-2)
		if touchFlow then bigFont=math.min(bigFont,math.max(20,math.floor((openH-headingH-cancelH-20)/1.2))) end
		theme.applyFont(voyage.countdownNumber, bigFont)
		voyage.countdownNumber.Position = UDim2.new(0.5, 0, 0, math.floor(openTopPx + openH * 0.44))
		voyage.countdownNumber.Size = UDim2.new(0.7, 0, 0, math.ceil(bigFont * 1.2))
		theme.applyFont(voyage.preparingLabel, if compact then 20 elseif portrait then 22 else 26)
		voyage.preparingLabel.Position = UDim2.new(0.5, 0, 0, math.floor(openTopPx + openH * 0.44))
		voyage.preparingLabel.Size = UDim2.new(0.86, 0, 0, 40)
		theme.applyFont(voyage.countdownSub, subtitleFont + 2)
		voyage.countdownSub.Position=UDim2.new(.5,0,0,if touchFlow then math.floor(cancelY-cancelH*.5-14)else cancelY-30)
		voyage.countdownSub.Size = UDim2.new(0.86, 0, 0, 22)
		voyage.cancelCountdown.button.Position = UDim2.new(0.5, 0, 0, cancelY)
		voyage.cancelCountdown.button.Size=UDim2.new(if touchFlow then .46 elseif compact then .38 else .28,0,0,cancelH)
		theme.applyFont(voyage.cancelCountdown.button, pillFont)
	end

	-- Shared status / error line
	theme.applyFont(voyage.status,if touchFlow then math.max(13,math.ceil(11/uiScale))elseif compact then 13 else 15)
	voyage.status.Position=UDim2.new(.5,0,0,if touchFlow then math.floor(statusBottom-statusH*.5)else openBottomPx-16)
	voyage.status.Size=UDim2.new(.88,0,0,if touchFlow then statusH else 18)
end

local function applyResponsive(self: any)
	if self._destroyed or self.elements == nil or self.gui == nil then
		return
	end
	local theme = self.Theme
	local elements = self.elements
	local palette = theme.Palette
	local viewport = self.elements.probe.AbsoluteSize
	if viewport.X <= 1 or viewport.Y <= 1 then
		viewport = self.gui.AbsoluteSize
	end
	if viewport.X <= 1 or viewport.Y <= 1 then
		local camera = Workspace.CurrentCamera
		if camera == nil or camera.ViewportSize.X <= 1 then
			return
		end
		viewport = camera.ViewportSize
	end
	local layout = theme.computeBoardLayout(viewport)

	-- Optional manual placement (controller:setBoardPlacement) to align the 2D
	-- board with the 3D HeroBoard framing at the reveal camera. All inner
	-- elements are scale-based, so any aspect box stays usable.
	local placement = self._boardPlacement
	if placement ~= nil then
		local pw = clamp((placement.widthScale or layout.widthScale) * viewport.X, 300, 1700)
		local ph = clamp((placement.heightScale or ((pw / layout.aspect) / viewport.Y)) * viewport.Y, 220, 1300)
		local aspect = pw / ph
		local scale = clamp(math.min(pw / layout.ref.X, ph / layout.ref.Y), 0.72, 1.5)
		layout = table.clone(layout)
		layout.widthPx = pw
		layout.heightPx = ph
		layout.widthScale = pw / viewport.X
		layout.heightScale = ph / viewport.Y
		layout.aspect = aspect
		layout.uiScale = scale
		layout.canvasW = pw / scale
		layout.canvasH = ph / scale
		layout.center = placement.center
	end

	local mode = layout.mode
	local portrait = mode == "portrait"
	local uiScale = layout.uiScale
	local touch = self._touch
	self._layout = layout

	local function targetPx(base: number): number
		if touch then
			return math.ceil(math.max(base,theme.Layout.touchMinTarget/uiScale))
		end
		return base
	end

	local function fontPx(token: string, floorPx: number?): number
		local size = theme.fontSize(token, mode)
		if touch and floorPx ~= nil then
			size = math.max(size, floorPx / uiScale)
		end
		return math.floor(size + 0.5)
	end

	-- Title option metrics (divider + options below). In 3D-board overlay mode
	-- (manual board placement) the fit guard keeps the full option stack inside
	-- the parchment above the map edge / frame trim, lifting rows + divider
	-- slightly on very short canvases (small landscape phones).
	local optionGap = theme.Spacing.buttonGap[mode] or 10
	local buttonHeight = math.floor(targetPx(theme.Spacing.buttonHeight[mode] or 52) + 0.5)
	local optionFont = fontPx("menuOption", 21)
	local optionsTop = if portrait then 0.33 elseif mode == "compact" then 0.292 else 0.335
	local dividerY = if portrait then 0.225 elseif mode == "compact" then 0.250 else 0.258
	if self._boardPlacement ~= nil then
		-- 3D HeroBoard overlay (its 2D logo/tagline/heading are hidden): the ornate
		-- frame opening spans board y 0.181..0.865 and the 3D wordmark's bottom sits
		-- at board y ≈0.366 in every mode. Rows start at board y 0.40, just below the
		-- wordmark/divider; the fit guard keeps the stack inside the parchment with
		-- margin above the bottom frame lip (opening bottom 0.865).
		optionsTop = 0.40
		dividerY = 0.383 -- midway between wordmark bottom (0.366) and first row (0.40)
		if layout.canvasH > 1 then
			local visibleCount = 0
			for _, api in ipairs(self._orderedApis or {}) do
				if api.button.Visible ~= false then
					visibleCount += 1
				end
			end
			if visibleCount < 1 then
				visibleCount = 3
			end
			local stackFrac = (visibleCount * buttonHeight + (visibleCount - 1) * optionGap) / layout.canvasH
			local maxBottom = 0.84
			if optionsTop + stackFrac > maxBottom then
				optionsTop = math.max(0.10, maxBottom - stackFrac)
				dividerY = math.max(0.09, math.min(0.383, optionsTop - 0.024))
			end
		end
	end

	-- Board: design canvas in logical px; UIScale renders it at the responsive
	-- board size (56-66% width / 68-80% height on 16:9, capped on large screens).
	local board = elements.board
	local boardCenter = layout.center or Vector2.new(0.5, 0.5)
	board.Size = UDim2.fromOffset(layout.canvasW, layout.canvasH)
	board.Position = UDim2.fromScale(boardCenter.X, boardCenter.Y)
	elements.boardAspect.AspectRatio = layout.aspect
	elements.boardScale.Scale = uiScale

	-- TitleLogoImage
	local logoFrac = if portrait then 0.80 elseif mode == "compact" then 0.56 else 0.54
	local logoY = if portrait then 0.10 elseif mode == "compact" then 0.105 else 0.150
	elements.titleLogo.Position = UDim2.fromScale(0.5, logoY)
	elements.titleLogo.Size = UDim2.fromScale(logoFrac, logoFrac * layout.aspect / 6.78)
	elements.logoFallback.TextSize = math.floor(math.max(22, math.min(56, layout.canvasW * logoFrac * 0.13)) + 0.5)

	-- Tagline
	elements.tagline.Position = UDim2.fromScale(0.5, if portrait then 0.178 elseif mode == "compact" then 0.203 else 0.228)
	elements.tagline.Size = UDim2.new(0.7, 0, 0, 22)
	theme.applyFont(elements.tagline, fontPx("tagline"))

	-- Divider (sits between the wordmark and the option rows)
	local dividerFrac = if portrait then 0.46 elseif mode == "compact" then 0.42 else 0.30
	elements.divider.Position = UDim2.fromScale(0.5, dividerY)
	elements.divider.Size = UDim2.new(dividerFrac, 0, 0, if mode == "compact" then 12 else 14)
	local dividerDiamond = elements.divider:FindFirstChild("DividerDiamond")
	if dividerDiamond ~= nil and dividerDiamond:IsA("Frame") then
		local diamondSize = if mode == "compact" then 6 else 7
		dividerDiamond.Size = UDim2.fromOffset(diamondSize, diamondSize)
	end

	-- BoardHeading (kept off compact short-landscape canvases to protect buttons,
	-- and hidden while a voyage page owns the board)
	elements.heading.Visible = not (mode == "compact") and self._voyagePage == nil
	elements.heading.Position = UDim2.fromScale(0.5, if portrait then 0.284 else 0.292)
	elements.heading.Size = UDim2.new(0.66, 0, 0, 26)
	theme.applyFont(elements.heading, fontPx("boardHeading"))

	-- MenuOptions (top ≈0.29-0.34 of the board: sits right under the wordmark,
	-- with the compass/route map art left clear below)
	local optionsWidth = if portrait then 0.80 elseif mode == "compact" then 0.66 else 0.50
	elements.options.Position = UDim2.fromScale(0.5, optionsTop)
	elements.options.Size = UDim2.new(optionsWidth, 0, 0, 0)
	elements.optionsList.Padding = UDim.new(0, optionGap)

	for _, api in ipairs(self._orderedApis) do
		api.button.Size = UDim2.new(1, 0, 0, buttonHeight)
		theme.applyFont(api.button, optionFont)
	end

	-- VersionLabel
	if mode == "desktop" then
		elements.version.AnchorPoint = Vector2.new(0, 1)
		elements.version.Position = UDim2.fromScale(0.06, 0.955)
		elements.version.Size = UDim2.new(0.5, 0, 0, 18)
		elements.version.TextXAlignment = Enum.TextXAlignment.Left
	elseif mode == "compact" then
		elements.version.AnchorPoint = Vector2.new(0, 0)
		elements.version.Position = UDim2.fromScale(0.035, 0.05)
		elements.version.Size = UDim2.new(0.5, 0, 0, 16)
		elements.version.TextXAlignment = Enum.TextXAlignment.Left
	else
		elements.version.AnchorPoint = Vector2.new(0.5, 1)
		elements.version.Position = UDim2.fromScale(0.5, 0.955)
		elements.version.Size = UDim2.new(0.8, 0, 0, 18)
		elements.version.TextXAlignment = Enum.TextXAlignment.Center
	end
	theme.applyFont(elements.version, fontPx("version"))
	elements.version.Text = if mode == "compact" then ("v" .. tostring(theme.Version)) else ("Tempest Tide  ·  v" .. tostring(theme.Version))

	-- Panels ---------------------------------------------------------------
	local titleFont = fontPx("panelHeading")
	local closeHeight=targetPx(if mode=="compact"then 30 else 32)
	local closeWidth=targetPx(if mode=="compact"then 64 elseif mode=="portrait"then 68 else 72)
	local closeFont=math.max(14,fontPx("secondary")-6,if touch then math.ceil(12/uiScale)else 0)
	local panelMetrics = {
		{ panel = elements.settings, dividerY = 0.145, scrollY = 0.170, scrollH = 0.768 },
		{ panel = elements.credits, dividerY = 0.162, scrollY = 0.180, scrollH = 0.758 },
	}
	for _, metrics in ipairs(panelMetrics) do
		local panel = metrics.panel
		theme.applyFont(panel.title, titleFont)
		panel.title.Position = UDim2.fromScale(0.5, 0.075)
		panel.title.Size = UDim2.new(0.5, 0, 0, math.ceil(titleFont * 1.35))
		panel.divider.Position = UDim2.fromScale(0.5, metrics.dividerY)
		panel.scroll.Position = UDim2.fromScale(0.5, metrics.scrollY)
		panel.scroll.Size = UDim2.new(0.86, 0, metrics.scrollH, 0)
		panel.close.Size = UDim2.fromOffset(closeWidth, closeHeight)
		theme.applyFont(panel.close, closeFont)
		panel.close.Position=if touch then UDim2.new(.96,0,0,math.ceil(math.max(closeHeight*.5+3,layout.canvasH*.08)))else UDim2.fromScale(.945,.082)
		if touch then
			-- A 44px close target needs its own header band on short boards.
			-- The scroll cannot sit underneath and intercept the same pointer.
			local centerY=panel.close.Position.Y.Offset
			local titleH=panel.title.Size.Y.Offset
			panel.title.Position=UDim2.new(.38,0,0,centerY)
			panel.title.Size=UDim2.new(.64,-8,0,titleH)
			local headerBottom=math.ceil(centerY+math.max(closeHeight,titleH)*.5)
			if panel==elements.credits then headerBottom+=20 end
			local scrollTop=math.ceil(math.max(metrics.scrollY*layout.canvasH,headerBottom+6))
			local scrollBottom=math.floor((metrics.scrollY+metrics.scrollH)*layout.canvasH)
			panel.divider.Position=UDim2.new(.5,0,0,scrollTop-3)
			panel.scroll.Position=UDim2.new(.5,0,0,scrollTop)
			panel.scroll.Size=UDim2.new(.86,0,0,math.max(1,scrollBottom-scrollTop))
		end
	end
	theme.applyFont(elements.credits.subtitle, fontPx("tagline"))
	elements.credits.subtitle.Position=if touch then UDim2.new(.5,0,0,elements.credits.scroll.Position.Y.Offset-15)else UDim2.fromScale(.5,.128)
	elements.credits.subtitle.Size = UDim2.new(0.7, 0, 0, 20)
	local creditsFont = if mode == "compact" then 14 elseif portrait then 16 else 17
	theme.applyFont(elements.credits.body, creditsFont)

	-- Settings rows
	local portraitRows = portrait
	local baseRowH = if mode == "compact" then 50 elseif portraitRows then 72 else 58
	local rowH=math.floor(targetPx(baseRowH)+.5)
	if touch and portraitRows then rowH=math.max(rowH,math.ceil(targetPx(38)/.52)) end
	local labelFont = if mode == "compact" then fontPx("secondary", 17) else fontPx("secondary")
	local valueFont = if mode == "compact" then 16 else 17
	local controlH = math.floor(targetPx(38) + 0.5)
	for _, row in ipairs(self._rows) do
		row.frame.Size = UDim2.new(1, -8, 0, rowH)
		theme.applyFont(row.label, labelFont)
		if portraitRows then
			row.label.AnchorPoint = Vector2.new(0, 0)
			row.label.Position = UDim2.new(0.02, 0, 0.05, 0)
			row.label.Size = UDim2.new(0.92, 0, 0.36, 0)
			row.label.TextXAlignment = Enum.TextXAlignment.Left
			row.controlArea.AnchorPoint = Vector2.new(0, 0)
			row.controlArea.Position = UDim2.new(0.02, 0, 0.43, 0)
			row.controlArea.Size = UDim2.new(0.94, 0, 0.52, 0)
		else
			row.label.AnchorPoint = Vector2.new(0, 0.5)
			row.label.Position = UDim2.new(0.02, 0, 0.5, 0)
			row.label.Size = UDim2.new(0.40, 0, 1, 0)
			row.label.TextXAlignment = Enum.TextXAlignment.Left
			row.controlArea.AnchorPoint = Vector2.new(0, 0.5)
			row.controlArea.Position = UDim2.new(0.44, 0, 0.5, 0)
			row.controlArea.Size = UDim2.new(0.54, 0, 1, 0)
		end
		if row.kind == "slider" then
			row.track.Size = UDim2.new(1, -58, 0, controlH)
			theme.applyFont(row.valueLabel, valueFont)
			row.valueLabel.Size = UDim2.fromOffset(52, math.min(controlH, 28))
			row.valueLabel.TextColor3 = palette.DarkWood
			row.knob.Size = UDim2.fromOffset(22, 22)
		elseif row.kind == "toggle" then
			local toggleW = math.floor(targetPx(64) + 0.5)
			row.button.Size = UDim2.fromOffset(toggleW, controlH)
			row.knob.Size = UDim2.fromOffset(math.floor(controlH - 10 + 0.5), math.floor(controlH - 10 + 0.5))
			row.valueLabel.Size = UDim2.new(1, -(toggleW + 12), 1, 0)
			theme.applyFont(row.valueLabel, valueFont)
			row.valueLabel.TextColor3 = palette.DarkWood
		elseif row.kind == "cycle" then
			local cycleW = math.floor(math.min(174, targetPx(150)) + 0.5)
			row.button.Size = UDim2.fromOffset(cycleW, controlH)
			row.valueLabel.Size = UDim2.new(1, -(cycleW + 10), 1, 0)
			theme.applyFont(row.button, if mode == "compact" then 20 else 22)
			theme.applyFont(row.valueLabel, 14)
			row.button.TextColor3 = palette.LightAntiqueGold
		end
	end

	-- Match the projected 3D board tilt on the title buttons and voyage pages.
	local tiltDeg = if self._boardPlacement ~= nil and type(self._boardPlacement.rotation) == "number"
		then self._boardPlacement.rotation
		else 0
	if layout.canvasW ~= nil and layout.canvasH ~= nil and layout.canvasH > 0 then
		layoutSheetBorders(self, layout.canvasW / layout.canvasH)
	end
	elements.divider.Rotation = tiltDeg
	elements.options.Rotation = tiltDeg
	if self._voyageElements ~= nil and self._voyageElements.root ~= nil then
		self._voyageElements.root.Rotation = tiltDeg
	end

	-- Transition overlay copy
	theme.applyFont(elements.voyageLabel, math.floor(theme.fontSize("secondary", mode) * 1.12 + 0.5))
	elements.voyageLabel.Size = UDim2.new(0.72, 0, 0, 40)
	elements.voyageLabel.Position = UDim2.new(0.5, 0, 0.5, if mode == "compact" then -24 else -36)
	elements.routeWipe.BackgroundColor3 = palette.LightAntiqueGold
	applyVoyageResponsive(self, layout, mode)
	updateFullBleed(self)
end

-- ---------------------------------------------------------------------------
-- Controller methods
-- ---------------------------------------------------------------------------

local MenuUI

local Controller = {}
Controller.__index = Controller

function Controller:_sound(name: string)
	call(self.options.onUiSound, name)
end

function Controller:_isOwnedSelection(object: any): boolean
	if object == nil or self.gui == nil then
		return false
	end
	return object == self.gui or object:IsDescendantOf(self.gui)
end

function Controller:_setSelectionGroup(name: string, root: Instance?, enable: boolean)
	if enable and root ~= nil then
		pcall(function()
			GuiService:RemoveSelectionGroup(name)
		end)
		pcall(function()
			GuiService:AddSelectionParent(name, root)
		end)
		local found = false
		for _, existing in ipairs(self._selectionGroups) do
			if existing == name then
				found = true
				break
			end
		end
		if not found then
			self._selectionGroups[#self._selectionGroups + 1] = name
		end
	else
		pcall(function()
			GuiService:RemoveSelectionGroup(name)
		end)
		for index, existing in ipairs(self._selectionGroups) do
			if existing == name then
				table.remove(self._selectionGroups, index)
				break
			end
		end
	end
end

function Controller:_firstVisibleOption(): GuiButton?
	if self.elements == nil or self.elements.options.Visible == false then
		return nil
	end
	for _, api in ipairs(self._orderedApis) do
		if api.button.Visible then
			return api.button
		end
	end
	return nil
end

function Controller:_refreshSelectionChain()
	local visible: { GuiButton } = {}
	for _, api in ipairs(self._orderedApis) do
		if api.button.Visible then
			visible[#visible + 1] = api.button
			api.button.LayoutOrder = #visible
		end
	end
	for index, button in ipairs(visible) do
		button.NextSelectionUp = visible[((index - 2) % #visible) + 1]
		button.NextSelectionDown = visible[(index % #visible) + 1]
		button.NextSelectionLeft = button
		button.NextSelectionRight = button
	end
end

function Controller:_applyControlLock()
	local locked = self._inputLocked
	-- Drop entries whose instances were destroyed (e.g. rebuilt lobby rows).
	for index = #self._controls, 1, -1 do
		local entry = self._controls[index]
		if entry.obj == nil or entry.obj.Parent == nil then
			table.remove(self._controls, index)
		end
	end
	for _, entry in ipairs(self._controls) do
		local object = entry.obj
		if object ~= nil and object.Parent ~= nil then
			local selectable = (not locked) and entry.selectable ~= false and object.Visible
			object.Selectable = selectable
			object.Active = not locked
		end
	end
	local optionsShown = self.elements ~= nil and self.elements.options.Visible == true
	for _, api in ipairs(self._orderedApis) do
		local visible = api.button.Visible and optionsShown
		api.button.Selectable = (not locked) and visible
		api.button.Active = (not locked) and visible
		api.refresh(true)
	end
	local voyage = self._voyageElements
	if voyage ~= nil then
		for _, apis in pairs(voyage.buttons) do
			for _, api in ipairs(apis) do
				if api.button.Parent ~= nil then
					api.button.Selectable = (not locked) and api.button.Visible
					api.button.Active = not locked and api.button.Visible
					api.refresh(true)
				end
			end
		end
		for _, api in ipairs(voyage.dynamicButtons) do
			if api.button.Parent ~= nil then
				api.button.Selectable = (not locked) and api.button.Visible
				api.button.Active = not locked and api.button.Visible
				api.refresh(true)
			end
		end
		for _, api in ipairs(voyage.floatingButtons or {}) do
			if api.button.Parent ~= nil then
				api.button.Selectable = (not locked) and api.button.Visible
				api.button.Active = not locked and api.button.Visible
				api.refresh(true)
			end
		end
	end
end

function Controller:_syncRows()
	for _, row in ipairs(self._rows) do
		row.sync()
	end
end

function Controller:_changeSetting(key: string, value: any)
	local candidate = table.clone(self.Settings)
	candidate[key] = value
	local nextSettings = sanitizeSettings(candidate, self.Settings)
	if nextSettings[key] == self.Settings[key] then
		self:_syncRows()
		return
	end
	self.Settings = nextSettings
	for k, v in pairs(nextSettings) do
		persisted[k] = v
	end
	writeSettingsToAttributes(self.player, nextSettings)
	self:_syncRows()
	self.SettingsChanged:Fire(table.clone(nextSettings), key)
	call(self.options.onSettingsChanged, table.clone(nextSettings), key, self)
end

function Controller:_syncControlsFromSettings()
	self:_syncRows()
end

-- Public: settings ------------------------------------------------------------

function Controller:getSettings(): any
	return table.clone(self.Settings)
end

function Controller:isReducedMotion(): boolean
	return self.Settings.ReducedMotion == true
end

function Controller:applySettings(newSettings: any, fireEvent: boolean?)
	local nextSettings = sanitizeSettings(newSettings, self.Settings)
	self.Settings = nextSettings
	for key, value in pairs(nextSettings) do
		persisted[key] = value
	end
	if self.player ~= nil then
		writeSettingsToAttributes(self.player, nextSettings)
	end
	self:_syncControlsFromSettings()
	if fireEvent ~= false then
		self.SettingsChanged:Fire(table.clone(nextSettings), "all")
		call(self.options.onSettingsChanged, table.clone(nextSettings), "all", self)
	end
end

-- Public: menu visibility + reveal --------------------------------------------

function Controller:showMenu(options: any?): ()
	if self._destroyed or self.elements == nil then
		return
	end
	local opts = if type(options) == "table" then options else {}
	self.gui.Enabled = true
	self:_closePanel(true)
	if self._voyagePage ~= nil then
		self:_showVoyagePage(nil)
	end
	self:_resetTransition()
	self._inputLocked = false
	self:_applyControlLock()
	updateFullBleed(self)
	applyResponsive(self)

	local revealOptions = opts.revealOptions
	if revealOptions == nil then
		revealOptions = true
	end
	if revealOptions == false then
		self.elements.options.Visible = false
		self._optionsRevealed = false
	else
		self.elements.options.Visible = true
		for _, api in ipairs(self._orderedApis) do
			api.button.TextTransparency = 0
		end
		self._optionsRevealed = true
		self:_refreshSelectionChain()
		if not self:_isOwnedSelection(GuiService.SelectedObject) then
			GuiService.SelectedObject = self:_firstVisibleOption()
		end
	end
	self.MenuShown:Fire()
	call(self.options.onMenuShown, self)
end

function Controller:_cancelRevealTweens()
	for _, tween in ipairs(self._revealTweens) do
		pcall(function()
			tween:Cancel()
		end)
	end
	table.clear(self._revealTweens)
end

--[[
	Staggered fade-in of the menu options. Yields until the reveal completes
	(returns total duration in seconds). Reduced motion (or input lock) shows
	the options instantly and returns 0. Prefers the first visible option.
]]
function Controller:revealMenuOptions(stagger: number?, reducedMotion: boolean?): number
	if self._destroyed or self.elements == nil then
		return 0
	end
	local reduced = reducedMotion
	if reduced == nil then
		reduced = self.Settings.ReducedMotion == true
	end
	local theme = self.Theme
	local options = self.elements.options
	local buttons: { TextButton } = {}
	for _, api in ipairs(self._orderedApis) do
		if api.button.Visible then
			buttons[#buttons + 1] = api.button
		end
	end

	self._optionsRevealed = true
	options.Visible = true
	self:_refreshSelectionChain()
	self:_cancelRevealTweens()

	if reduced or self._inputLocked or #buttons == 0 then
		for _, button in ipairs(buttons) do
			button.TextTransparency = 0
		end
		if #buttons > 0 and not self._inputLocked and self._panel == nil then
			GuiService.SelectedObject = buttons[1]
		end
		self.OptionsRevealed:Fire()
		return 0
	end

	local baseStagger = tonumber(stagger) or theme.Motion.stagger
	if baseStagger < 0 then
		baseStagger = 0
	end
	local duration = 0.28
	local longest = 0
	for index, button in ipairs(buttons) do
		button.TextTransparency = 1
		local delay = (index - 1) * baseStagger
		longest = math.max(longest, delay + duration)
	end
	if #buttons > 0 and not self._inputLocked and self._panel == nil then
		GuiService.SelectedObject = buttons[1]
	end
	for index, button in ipairs(buttons) do
		local delay = (index - 1) * baseStagger
		local tween = TweenService:Create(
			button,
			TweenInfo.new(duration, Enum.EasingStyle.Quad, Enum.EasingDirection.Out, 0, false, delay),
			{ TextTransparency = 0 }
		)
		self._revealTweens[#self._revealTweens + 1] = tween
		tween:Play()
	end
	if longest > 0 then
		task.wait(longest + 0.02)
	end
	table.clear(self._revealTweens)
	if self._destroyed then
		return longest
	end
	self.OptionsRevealed:Fire()
	return longest
end

function Controller:setInputLocked(locked: boolean): ()
	locked = locked == true
	if self._destroyed then
		return
	end
	if self._inputLocked == locked then
		return
	end
	self._inputLocked = locked
	if locked and self._dragInput ~= nil then
		if self._dragRow then self._dragRow._lastPointerUp=os.clock() end
		self._dragRow=nil;self._dragInput=nil
	end
	if self.elements ~= nil then
		self:_applyControlLock()
	end
	if locked then
		if self:_isOwnedSelection(GuiService.SelectedObject) then
			GuiService.SelectedObject = nil
		end
	elseif self._panel == nil and self.elements ~= nil then
		if self._voyagePage ~= nil then
			if self:_isOwnedSelection(GuiService.SelectedObject) then
				GuiService.SelectedObject = nil
			end
			local first = self:_firstPageButton(self._voyagePage)
			if first ~= nil then
				GuiService.SelectedObject = first
			end
		elseif self._optionsRevealed then
			if not self:_isOwnedSelection(GuiService.SelectedObject) then
				GuiService.SelectedObject = self:_firstVisibleOption()
			end
		end
	end
end

function Controller:setContinueAvailable(available: boolean): ()
	if self._destroyed or self.elements == nil then
		return
	end
	local button = self.elements.buttons.Continue
	local visible = available == true
	if button.Visible == visible then
		return
	end
	if not visible and GuiService.SelectedObject == button then
		GuiService.SelectedObject = nil
	end
	button.Visible = visible
	self:_refreshSelectionChain()
	self:_applyControlLock()
	if visible and not self._inputLocked and self._panel == nil and self._optionsRevealed then
		GuiService.SelectedObject = button
	end
end

function Controller:isContinueAvailable(): boolean
	return self.elements ~= nil and self.elements.buttons.Continue.Visible == true
end

-- Public: panels ---------------------------------------------------------------

function Controller:_openPanel(kind: string)
	if self._destroyed or self._inputLocked or self.elements == nil or self._panel ~= nil then
		return
	end
	local elements = self.elements
	local panel = if kind == "settings" then elements.settingsPanel else elements.creditsPanel
	self:_sound("panel_open")
	self._panel = kind
	panel.Visible = true
	self._panelReturn = if kind == "settings" then elements.buttons.Settings else elements.buttons.Credits
	self:_setSelectionGroup("TempestTide_MenuOptions", nil, false)
	self:_setSelectionGroup("TempestTide_" .. kind .. "Panel", panel, true)
	for _, api in ipairs(self._orderedApis) do
		api.refresh(true)
	end
	local initial: GuiObject? = nil
	if kind == "settings" and #self._rows > 0 then
		local firstRow = self._rows[1]
		initial = firstRow.track or firstRow.button
	else
		initial = if kind == "settings" then elements.settings.close else elements.credits.close
	end
	GuiService.SelectedObject = initial
	if kind == "settings" then
		self.SettingsOpened:Fire()
		call(self.options.onSettingsOpened, self)
	else
		self.CreditsOpened:Fire()
		call(self.options.onCreditsOpened, self)
	end
end

function Controller:_closePanel(silent: boolean?)
	if self._panel == nil or self.elements == nil then
		return
	end
	local kind = self._panel
	if self._dragRow then self._dragRow._lastPointerUp=os.clock() end
	self._dragRow=nil;self._dragInput=nil
	self._panel = nil
	self.elements.settingsPanel.Visible = false
	self.elements.creditsPanel.Visible = false
	self:_setSelectionGroup("TempestTide_" .. kind .. "Panel", nil, false)
	if self:_isOwnedSelection(GuiService.SelectedObject) then
		GuiService.SelectedObject = nil
	end
	for _, api in ipairs(self._orderedApis) do
		api.refresh(true)
	end
	self:_setSelectionGroup("TempestTide_MenuOptions", self.elements.options, true)
	if not silent then
		if not self._inputLocked and self._optionsRevealed then
			local target = self._panelReturn
			if target ~= nil and target.Visible then
				GuiService.SelectedObject = target
			else
				GuiService.SelectedObject = self:_firstVisibleOption()
			end
		end
		self.PanelsClosed:Fire(kind)
	end
end

function Controller:openSettings(): ()
	self:_openPanel("settings")
end

function Controller:openCredits(): ()
	self:_openPanel("credits")
end

function Controller:closePanel(): ()
	self:_closePanel(false)
end

function Controller:getOpenPanel(): string?
	return self._panel
end

-- Public: voyage pages --------------------------------------------------------

function Controller:_firstPageButton(pageId: string?): GuiButton?
	local elements = self._voyageElements
	if elements == nil or pageId == nil then
		return nil
	end
	local apis = elements.buttons[pageId]
	if apis == nil then
		return nil
	end
	for _, api in ipairs(apis) do
		local button = api.button
		if button.Visible and button.Parent ~= nil then
			return button
		end
	end
	return nil
end

function Controller:_refreshVoyageVisibility()
	local elements = self._voyageElements
	if elements == nil then
		return
	end
	local current = self._voyagePage
	elements.root.Visible = current ~= nil
	-- Hide the title wordmark/tagline/divider/heading while a voyage page owns
	-- the board (they otherwise peek out as stray lines/diamonds), restoring
	-- whatever was visible before the page opened.
	local main = self.elements
	if main ~= nil then
		local chrome = { main.titleLogo, main.tagline, main.divider, main.heading }
		if current ~= nil then
			if self._titleChromeHidden ~= true then
				self._titleChromeHidden = true
				local saved = {}
				for _, object in ipairs(chrome) do
					if object ~= nil then
						saved[object] = object.Visible
					end
				end
				self._titleChromeVisibility = saved
			end
			for _, object in ipairs(chrome) do
				if object ~= nil then
					object.Visible = false
				end
			end
		elseif self._titleChromeHidden == true then
			self._titleChromeHidden = false
			local saved = self._titleChromeVisibility or {}
			for _, object in ipairs(chrome) do
				if object ~= nil then
					object.Visible = saved[object] == true
				end
			end
			self._titleChromeVisibility = nil
			if main.heading ~= nil and self._layout ~= nil and self._layout.mode == "compact" then
				main.heading.Visible = false
			end
		end
	end
	for pageId, page in pairs(elements.pages) do
		page.Visible = (current == pageId)
	end
	for pageId, apis in pairs(elements.buttons) do
		local pageShown = (current == pageId)
		for _, api in ipairs(apis) do
			if api.button.Parent ~= nil then
				api.button.Visible = pageShown and api.shown ~= false
			end
		end
	end
	for index = #elements.dynamicButtons, 1, -1 do
		local api = elements.dynamicButtons[index]
		if api.button.Parent == nil then
			table.remove(elements.dynamicButtons, index)
		else
			api.button.Visible = (current == api.page) and api.shown ~= false
		end
	end
	local inviteShown = current == "crew" and self._invitePanelOpen == true and elements.invitePanel ~= nil
	if elements.invitePanel ~= nil then
		elements.invitePanel.Visible = inviteShown
	end
	if elements.inviteClose ~= nil and elements.inviteClose.button ~= nil then
		elements.inviteClose.button.Visible = inviteShown and elements.inviteClose.shown ~= false
	end
	for _, api in ipairs(elements.inviteRowApis or {}) do
		if api.button.Parent ~= nil then
			api.button.Visible = inviteShown and api.shown ~= false
		end
	end
end

function Controller:_setVoyageStatus(text: string?)
	local elements = self._voyageElements
	if elements == nil or elements.status == nil then
		return
	end
	if type(text) == "string" and text ~= "" then
		elements.status.Text = text
		elements.status.Visible = true
	else
		elements.status.Text = ""
		elements.status.Visible = false
	end
end

function Controller:_setVoyageBusy(message: string)
	self._voyageBusy = message or true
	self:_setVoyageStatus(message)
	self:setInputLocked(true)
	self:_refreshVoyageVisibility()
	self:_applyControlLock()
	local token=(self._voyageRequestToken or 0)+1
	self._voyageRequestToken=token
	task.delay(20,function()
		if self._destroyed or self._voyageRequestToken~=token or self._voyageBusy~=message then return end
		local mode=self.player:GetAttribute("VoyageMode")
		local returning=self.player:GetAttribute("VoyageReturnStatus")
		if mode=="Game" or returning=="Returning" or returning=="Retry" then return end
		local state=self._voyageLobbyState
		if state and state.State=="Launching"and state.LaunchFailed~=true then
			-- Authoritative launch is still pending; don't invent an exit or resend.
			self:_setVoyageStatus("Launch not yet confirmed. You can leave using the Roblox menu.")
			return
		end
		self:_showVoyageError("Voyage response not confirmed. Check your crew or try again.")
	end)
end

function Controller:_clearVoyageBusy(keepStatus: boolean?)
	if not keepStatus then
		self:_setVoyageStatus(nil)
	end
	if self._voyageBusy == nil then
		self:_refreshVoyageVisibility()
		self:_applyControlLock()
		return
	end
	self._voyageRequestToken=(self._voyageRequestToken or 0)+1
	self._voyageBusy = nil
	self:setInputLocked(false)
	self:_refreshVoyageVisibility()
	self:_applyControlLock()
end

function Controller:_showVoyageError(message: string?)
	self:_hideTeleportOverlay()
	local text = if type(message) == "string" and message ~= "" then message else "Voyage service unavailable"
	self._voyageRequestToken=(self._voyageRequestToken or 0)+1
	self._voyageBusy = nil
	self:setInputLocked(false)
	self:_setVoyageStatus(text)
	self:_refreshVoyageVisibility()
	self:_applyControlLock()
end

-- Only the visible browser owns a recurring refresh. A closed/replaced
-- page invalidates the one pending callback rather than waking the title
-- controller for its entire lifetime.
function Controller:_startLobbyPageRefresh()
	local epoch=(self._lobbyPageEpoch or 0)+1
	self._lobbyPageEpoch=epoch
	local function tick()
		if self._destroyed or self._voyagePage~="lobbies"or self._lobbyPageEpoch~=epoch then return end
		if self._voyageBusy==nil and os.clock()-(self._lobbyRefreshAt or 0)>=LOBBY_REFRESH_SECONDS then
			self:_requestLobbyList(false)
		end
		task.delay(LOBBY_REFRESH_SECONDS,tick)
	end
	task.delay(LOBBY_REFRESH_SECONDS,tick)
end

function Controller:_showVoyagePage(pageId: string?): ()
	if self._destroyed or self._voyageElements == nil or self.elements == nil then
		return
	end
	local elements = self._voyageElements
	if pageId ~= nil and elements.pages[pageId] == nil then
		pageId = nil
	end
	if pageId ~= self._voyagePage then
		self._lobbyPageEpoch=(self._lobbyPageEpoch or 0)+1
		self:_setVoyageStatus(nil)
	end
	self._voyagePage = pageId
	if pageId ~= "crew" then
		self._invitePanelOpen = false
	end
	self:_stopCountdownLoop()
	if type(self.options.onVoyagePage) == "function" then
		pcall(call, self.options.onVoyagePage, pageId, self)
	end

	if pageId == nil then
		-- Back to the title options on the same parchment board.
		self:_stopCountdownState()
		self._voyageRequestToken=(self._voyageRequestToken or 0)+1
		self._voyageBusy = nil
		self._inputLocked = false
		self:_refreshVoyageVisibility()
		self.elements.options.Visible = self._optionsRevealed
		self:_setSelectionGroup("TempestTide_VoyagePage", nil, false)
		self:_refreshSelectionChain()
		self:_setSelectionGroup("TempestTide_MenuOptions", self.elements.options, true)
		self:_applyControlLock()
		if self._optionsRevealed and not self:_isOwnedSelection(GuiService.SelectedObject) then
			GuiService.SelectedObject = self:_firstVisibleOption()
		end
		return
	end

	self.elements.options.Visible = false
	self:_refreshVoyageVisibility()
	self:_setSelectionGroup("TempestTide_MenuOptions", nil, false)
	self:_setSelectionGroup("TempestTide_VoyagePage", elements.pages[pageId], true)
	self:_applyControlLock()
	if pageId == "countdown" then
		self:_startCountdownLoop()
	end
	if self:_isOwnedSelection(GuiService.SelectedObject) then
		GuiService.SelectedObject = nil
	end
	if not self._inputLocked then
		local first = self:_firstPageButton(pageId)
		if first ~= nil then
			GuiService.SelectedObject = first
		end
	end
	if pageId == "lobbies" then
		self._lobbyRefreshAt = os.clock()
		self:_requestLobbyList(false)
		self:_startLobbyPageRefresh()
	end
end

function Controller:openVoyageChoose(): ()
	if self._destroyed or self._voyageElements == nil then
		return
	end
	self._voyageRequestToken=(self._voyageRequestToken or 0)+1
	self._voyageBusy = nil
	self._inputLocked = false
	self:_setVoyageStatus(nil)
	self:_showVoyagePage("choose")
end

function Controller:openVoyagePage(pageId: string?): ()
	if self._destroyed or self._voyageElements == nil then
		return
	end
	if pageId == nil then
		self:closeVoyagePages()
		return
	end
	if pageId == "choose" or pageId == "lobbies" or pageId == "create" then
		self._voyageRequestToken=(self._voyageRequestToken or 0)+1
		self._voyageBusy = nil
		self._inputLocked = false
		self:_setVoyageStatus(nil)
	end
	self:_showVoyagePage(pageId)
end

function Controller:openVoyageCrewRoom(): ()
	if self._destroyed or self._voyageElements == nil then
		return
	end
	self._voyageRequestToken=(self._voyageRequestToken or 0)+1
	self._voyageBusy = nil
	self._inputLocked = false
	self:_setVoyageStatus(nil)
	self:_showVoyagePage("crew")
end

function Controller:closeVoyagePages(): ()
	self:_showVoyagePage(nil)
end

function Controller:getVoyagePage(): string?
	return self._voyagePage
end

-- Public: voyage remote actions ----------------------------------------------

function Controller:_ensureVoyageRemotes(waitSeconds: number?): any
	if self._voyageRemotes ~= nil then
		return self._voyageRemotes
	end
	local folder = ReplicatedStorage:FindFirstChild("VoyageRemotes")
	if (folder == nil or not folder:IsA("Folder")) and (tonumber(waitSeconds) or 0) > 0 then
		folder = ReplicatedStorage:WaitForChild("VoyageRemotes", waitSeconds)
	end
	if folder == nil or not folder:IsA("Folder") then
		return nil
	end
	local remotes: any = {}
	for _, name in ipairs(VOYAGE_REMOTE_NAMES) do
		local event = folder:FindFirstChild(name)
		if event == nil or not event:IsA("RemoteEvent") then
			return nil
		end
		remotes[name] = event
	end
	self._voyageRemotes = remotes
	self:_bindVoyageRemotes(remotes)
	return remotes
end

function Controller:_stopVoyageDiscovery()
	if self._voyageRootDiscovery then self._voyageRootDiscovery:Disconnect();self._voyageRootDiscovery=nil end
	if self._voyageFolderDiscovery then self._voyageFolderDiscovery:Disconnect();self._voyageFolderDiscovery=nil end
end
function Controller:_observeVoyageRemotes()
	if self._destroyed or self._voyageBound then return end
	local function observeFolder(folder)
		if self._destroyed or self._voyageBound then return end
		if self._voyageFolderDiscovery then self._voyageFolderDiscovery:Disconnect();self._voyageFolderDiscovery=nil end
		if folder and folder:IsA("Folder")and folder.Name=="VoyageRemotes"then
			-- Subscribe before inspecting children; some remotes may replicate
			-- after the folder itself. No idle polling and no unbounded waits.
			self._voyageFolderDiscovery=folder.ChildAdded:Connect(function()
				if not self._destroyed then self:_ensureVoyageRemotes(0)end
			end)
		end
		self:_ensureVoyageRemotes(0)
	end
	self:_stopVoyageDiscovery()
	self._voyageRootDiscovery=ReplicatedStorage.ChildAdded:Connect(function(child)
		if child.Name=="VoyageRemotes"then observeFolder(child)end
	end)
	observeFolder(ReplicatedStorage:FindFirstChild("VoyageRemotes"))
end

function Controller:_bindVoyageRemotes(remotes: any): ()
	if self._voyageBound == true or remotes == nil or self._destroyed then
		return
	end
	self._voyageBound = true
	self:_stopVoyageDiscovery()
	local function connect(event: any, handler: (...any) -> ())
		table.insert(self._connections, event.OnClientEvent:Connect(function(...)
			if self._destroyed then
				return
			end
			handler(...)
		end))
	end
	connect(remotes.LobbyList, function(list: any)
		self:_handleLobbyList(list)
	end)
	connect(remotes.LobbyState, function(state: any)
		self:_handleLobbyState(state)
	end)
	connect(remotes.CountdownStarted, function(launchAt: any)
		self:_handleCountdownStarted(launchAt)
	end)
	connect(remotes.VoyageError, function(message: any)
		self:_handleVoyageError(message)
	end)
	connect(remotes.VoyagePreparing, function(message: any)
		self:_handleVoyagePreparing(message)
	end)
	connect(remotes.InvitePlayerList, function(list: any)
		self:_handleInvitePlayerList(list)
	end)
	connect(remotes.LobbyInvite, function(payload: any)
		self:_handleLobbyInvite(payload)
	end)
	connect(remotes.InviteResult, function(payload: any)
		self:_handleInviteResult(payload)
	end)
	connect(remotes.LobbyExited, function(payload: any)
		self:_handleLobbyExited(payload)
	end)
	if self._voyagePage == "lobbies" then
		self._lobbyRefreshAt = 0
	end


end

-- ---------------------------------------------------------------------------
-- Manual teleport blue overlay (same blue-only BootScreen variant, above menu)
-- ---------------------------------------------------------------------------

local function getMenuBootLoader(): any
	local ok, mod = pcall(function()
		local folder = ReplicatedFirst:FindFirstChild("Menu")
		if folder == nil then
			return nil
		end
		local loader = folder:FindFirstChild("MenuBootLoader")
		if loader == nil or not loader:IsA("ModuleScript") then
			return nil
		end
		return require(loader)
	end)
	if ok and type(mod) == "table" then
		return mod
	end
	return nil
end

local function createTeleportFallbackGui(theme: any, message: string, routeText: string): ScreenGui
	local palette = theme.Palette
	local gui = create("ScreenGui", {
		Name = "BlueTeleportOverlay",
		ResetOnSpawn = false,
		DisplayOrder = 1100,
		ZIndexBehavior = Enum.ZIndexBehavior.Sibling,
		IgnoreGuiInset = true,
		Enabled = true,
	})
	pcall(function()
		gui.ScreenInsets = Enum.ScreenInsets.None
	end)
	local backdrop = create("Frame", {
		Name = "Backdrop",
		Size = UDim2.fromScale(1, 1),
		BackgroundColor3 = palette.DeepTeal,
		BorderSizePixel = 0,
	}, gui)
	create("UIGradient", {
		Rotation = 118,
		Color = ColorSequence.new({
			ColorSequenceKeypoint.new(0, palette.Midnight),
			ColorSequenceKeypoint.new(0.5, palette.DeepTeal),
			ColorSequenceKeypoint.new(1, palette.Midnight),
		}),
	}, backdrop)
	local route = create("TextLabel", {
		Name = "RouteText",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.46),
		Size = UDim2.new(0.8, 0, 0, 26),
		BackgroundTransparency = 1,
		Text = routeText,
		TextColor3 = palette.LightAntiqueGold,
		TextXAlignment = Enum.TextXAlignment.Center,
		TextYAlignment = Enum.TextYAlignment.Center,
		ZIndex = 2,
	}, gui)
	theme.applyFont(route, 18)
	local status = create("TextLabel", {
		Name = "StatusText",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.54),
		Size = UDim2.new(0.8, 0, 0, 28),
		BackgroundTransparency = 1,
		Text = message,
		TextColor3 = palette.ParchmentHighlight,
		TextXAlignment = Enum.TextXAlignment.Center,
		TextYAlignment = Enum.TextYAlignment.Center,
		ZIndex = 2,
	}, gui)
	theme.applyFont(status, 22)
	gui.Parent = playerGui
	return gui
end

function Controller:_showTeleportOverlay(message: string?, routeText: string?): ()
	if self._destroyed then
		return
	end
	local msg = if type(message) == "string" and message ~= "" then message else "Sailing to your server…"
	local route = if type(routeText) == "string" and routeText ~= "" then routeText else "PREPARING THE VOYAGE"
	self._teleportOverlayActive = true
	self._teleportOverlayMessage = msg
	self._teleportOverlayRouteText = route
	local bl = getMenuBootLoader()
	if bl ~= nil and type(bl.showBlueOverlay) == "function" then
		local ok, overlay = pcall(bl.showBlueOverlay, {
			message = msg,
			routeText = route,
			assets = self.assets,
		})
		if ok and overlay ~= nil then
			self._teleportOverlayOwned = false
			if self._teleportFallbackGui ~= nil then
				pcall(function()
					self._teleportFallbackGui:Destroy()
				end)
				self._teleportFallbackGui = nil
			end
			return
		end
	end
	-- Fallback when MenuBootLoader is unavailable: palette-only blue backdrop.
	self._teleportOverlayOwned = true
	if self._teleportFallbackGui ~= nil then
		pcall(function()
			self._teleportFallbackGui:Destroy()
		end)
		self._teleportFallbackGui = nil
	end
	local okGui, gui = pcall(function()
		return createTeleportFallbackGui(self.Theme, msg, route)
	end)
	if okGui and gui ~= nil then
		self._teleportFallbackGui = gui
	else
		self._teleportOverlayActive = false
	end
end

function Controller:_hideTeleportOverlay(): ()
	if self._teleportOverlayActive ~= true then
		return
	end
	self._teleportOverlayActive = false
	self._teleportOverlayMessage = nil
	self._teleportOverlayRouteText = nil
	if self._teleportFallbackGui ~= nil then
		pcall(function()
			self._teleportFallbackGui:Destroy()
		end)
		self._teleportFallbackGui = nil
	end
	local owned = self._teleportOverlayOwned
	self._teleportOverlayOwned = nil
	if owned == false then
		local bl = getMenuBootLoader()
		if bl ~= nil and type(bl.hideBlueOverlay) == "function" then
			pcall(bl.hideBlueOverlay)
		end
	end
end

function Controller:_requestLobbyList(fromUser: boolean?): ()
	local remotes = self:_ensureVoyageRemotes(if fromUser == true then 0.3 else 0)
	if remotes == nil then
		if fromUser == true then
			self:_showVoyageError("Voyage service unavailable")
		end
		return
	end
	self._lobbyRefreshAt = os.clock()
	pcall(function()
		remotes.RequestLobbyList:FireServer()
	end)
end

function Controller:_startSoloVoyage(): ()
	if self._voyageBusy ~= nil then
		return
	end
	local remotes = self:_ensureVoyageRemotes(0.4)
	if remotes == nil then
		self:_showVoyageError("Voyage service unavailable")
		return
	end
	self:_setVoyageBusy("PREPARING THE VOYAGE")
	self:_showTeleportOverlay("Sailing to your server…", "PREPARING THE VOYAGE")
	local ok = pcall(function()
		remotes.RequestSoloVoyage:FireServer()
	end)
	if not ok then
		self:_showVoyageError("Voyage service unavailable")
	end
end

function Controller:_createLobbyRequest(): ()
	if self._voyageBusy ~= nil then
		return
	end
	local remotes = self:_ensureVoyageRemotes(0.4)
	if remotes == nil then
		self:_showVoyageError("Voyage service unavailable")
		return
	end
	local capacity = clamp(math.floor(tonumber(self._createCapacity) or rosterCapacity()), 1, rosterCapacity())
	local visibility = if self._createVisibility == "InviteOnly" then "InviteOnly" else "Public"
	self:_setVoyageBusy("CREATING CREW…")
	self:_showTeleportOverlay("Sailing to your crew…", "OPENING YOUR CREW LOBBY")
	local ok = pcall(function()
		remotes.CreateLobby:FireServer(capacity, visibility)
	end)
	if not ok then
		self:_showVoyageError("Voyage service unavailable")
	end
end

function Controller:_joinLobby(lobbyId: any): ()
	if self._voyageBusy ~= nil or type(lobbyId) ~= "string" or lobbyId == "" then
		return
	end
	local joinable=false
	for _,entry in ipairs(self._voyageLobbies or {})do
		if type(entry)=="table"and entry.LobbyId==lobbyId and entry.Joinable==true then joinable=true;break end
	end
	if not joinable then return end
	local remotes = self:_ensureVoyageRemotes(0.4)
	if remotes == nil then
		self:_showVoyageError("Voyage service unavailable")
		return
	end
	self:_setVoyageBusy("JOINING CREW…")
	self:_showTeleportOverlay("Sailing to your crew…", "JOINING CREW…")
	local ok = pcall(function()
		remotes.JoinLobby:FireServer(lobbyId)
	end)
	if not ok then
		self:_showVoyageError("Voyage service unavailable")
	end
end

function Controller:_leaveLobby(): ()
	local state=self._voyageLobbyState
	if self._voyageBusy ~= nil or state and state.State=="Launching"and state.LaunchFailed~=true then
		return
	end
	local remotes = self:_ensureVoyageRemotes(0.4)
	if remotes == nil then
		self:_showVoyageError("Voyage service unavailable")
		return
	end
	self:_setVoyageBusy("LEAVING CREW…")
	local ok = pcall(function()
		remotes.LeaveLobby:FireServer()
	end)
	if not ok then
		self:_showVoyageError("Voyage service unavailable")
		return
	end
	-- The actual accepted LobbyExited or server return state owns exit.
	-- A timeout never discards current membership or opens the browser.
	local leaveToken=self._voyageRequestToken
	task.delay(8, function()
		if self._destroyed or self._voyageRequestToken~=leaveToken or self._voyageBusy~="LEAVING CREW…" then return end
		local status=self.player:GetAttribute("VoyageReturnStatus")
		if status=="Returning"or status=="Retry"then return end
		self:_clearVoyageBusy()
		self:_setVoyageStatus("Leave not confirmed. Try again.")
	end)
end

function Controller:_startCountdownRequest(): ()
	local state=self._voyageLobbyState
	if self._voyageIsHost ~= true or self._voyageBusy ~= nil or not state
		or not(state.State=="Open"or state.State=="Launching"and state.LaunchFailed==true and state.CanRetryLaunch==true)then
		return
	end
	local remotes = self:_ensureVoyageRemotes(0.4)
	if remotes == nil then
		self:_showVoyageError("Voyage service unavailable")
		return
	end
	local retry=state.State=="Launching"
	self:_setVoyageBusy(if retry then "RETRYING VOYAGE…"else "PREPARING VOYAGE…")
	self:_showTeleportOverlay("Sailing to your server…", if retry then "RETRYING THE VOYAGE"else "PREPARING THE VOYAGE")
	local ok = pcall(function()
		remotes.StartCountdown:FireServer()
	end)
	if not ok then
		self:_showVoyageError("Voyage service unavailable")
	end
end

function Controller:_cancelCountdownRequest(): ()
	if self._voyageIsHost ~= true or self._voyagePreparing==true or type(self._voyageLaunchAt)~="number"
		or (self._voyageLobbyState and self._voyageLobbyState.State=="Launching")then
		return
	end
	local remotes = self:_ensureVoyageRemotes(0.4)
	if remotes == nil then
		self:_showVoyageError("Voyage service unavailable")
		return
	end
	local ok = pcall(function()
		remotes.CancelCountdown:FireServer()
	end)
	if ok then
		self:_hideTeleportOverlay()
	else
		self:_showVoyageError("Voyage service unavailable")
	end
end

function Controller:_openInvitePanel(): ()
	if self._voyageIsHost ~= true or not self._voyageLobbyState or self._voyageLobbyState.CanInvite~=true then
		return
	end
	local elements = self._voyageElements
	if elements == nil or elements.invitePanel == nil then
		return
	end
	self._invitePanelOpen = true
	self._inviteList = nil
	self:_renderInviteList(nil)
	local remotes = self:_ensureVoyageRemotes(0.4)
	if remotes == nil then
		self._inviteList = {}
		self:_renderInviteList({}, "Voyage service unavailable.")
		self:_refreshVoyageVisibility()
		self:_applyControlLock()
		return
	end
	local ok = pcall(function()
		remotes.RequestInviteList:FireServer()
	end)
	if not ok then
		self._inviteList = {}
		self:_renderInviteList({}, "Voyage service unavailable.")
	end
	self:_refreshVoyageVisibility()
	self:_applyControlLock()
	if not self._inputLocked and self:_isOwnedSelection(GuiService.SelectedObject) then
		GuiService.SelectedObject = nil
	end
end

function Controller:_closeInvitePanel(silent: boolean?): ()
	if self._invitePanelOpen ~= true then
		return
	end
	self._invitePanelOpen = false
	self:_refreshVoyageVisibility()
	self:_applyControlLock()
	if self:_isOwnedSelection(GuiService.SelectedObject) then
		GuiService.SelectedObject = nil
	end
	if silent ~= true then
		self:_sound("select")
	end
end

function Controller:_renderInviteList(list: any, emptyText: string?): ()
	local elements=self._voyageElements
	if elements==nil or elements.inviteScroll==nil then return end
	local theme=self.Theme
	local palette=theme.Palette
	local scroll=elements.inviteScroll
	local rowH=self._inviteRowHeight or 34
	local nameFont=self._inviteRowFont or 18
	local buttonFont=self._inviteRowSmallFont or 14
	local previous=elements.inviteByUser or {}
	local nextRows={}
	local selected=GuiService.SelectedObject
	local lostSelection=false
	table.clear(elements.inviteRows)
	table.clear(elements.inviteRowApis)
	local valid={}
	local seen={}
	if type(list)=="table" then
		for _,entry in ipairs(list) do
			if #valid>=24 then break end
			if type(entry)=="table" then
				local userId=tonumber(entry.UserId)
				if type(userId)=="number" and userId>0 and userId<math.huge and userId==math.floor(userId) and userId~=self.player.UserId and not seen[userId] then
					seen[userId]=true
					local name=if type(entry.DisplayName)=="string"and entry.DisplayName~=""then entry.DisplayName:sub(1,50)else "Sailor"
					table.insert(valid,{UserId=userId,DisplayName=name})
				end
			end
		end
	end
	elements.inviteEmpty.Text=if list==nil then "Looking for sailors…" elseif type(emptyText)=="string"and emptyText~=""then emptyText else "No sailors available to invite right now."
	elements.inviteEmpty.Visible=#valid==0
	local touchFlow=self._touch and rosterCapacity()==6
	local buttonWidth=math.max(math.floor(rowH*(if touchFlow then 1.55 else 1.9)),56)
	for index,entry in ipairs(valid) do
		local uid=entry.UserId
		local record=previous[uid]
		if record==nil or record.Row.Parent~=scroll then
			local row=create("Frame",{Name="InviteRow_"..tostring(uid),BackgroundColor3=palette.DarkWood,BackgroundTransparency=.94,BorderSizePixel=0,ZIndex=37},scroll)
			create("UICorner",{CornerRadius=UDim.new(0,4)},row)
			local label=create("TextLabel",{Name="Name",AnchorPoint=Vector2.new(0,.5),Position=UDim2.new(0,10,.5,0),BackgroundTransparency=1,TextColor3=palette.DarkWood,TextXAlignment=Enum.TextXAlignment.Left,TextYAlignment=Enum.TextYAlignment.Center,TextTruncate=Enum.TextTruncate.AtEnd,ZIndex=38},row)
			local added:any={Row=row,Label=label,Name=entry.DisplayName}
			added.Api=buildPageButton(self,row,{name="InvitePlayerButton",text="INVITE",page="crew",dynamic=true,pill=true,anchorPoint=Vector2.new(1,.5),position=UDim2.new(1,-6,.5,0),fontSize=buttonFont,zIndex=38,silent=true,onActivate=function()
				if elements.inviteByUser and elements.inviteByUser[uid]==added and row.Parent==scroll and self._voyagePage=="crew" and self._invitePanelOpen==true then self:_invitePlayer(uid,added.Name)end
			end})
			record=added
		end
		record.Name=entry.DisplayName
		record.Row.LayoutOrder=index
		record.Row.Size=UDim2.new(1,0,0,rowH)
		record.Label.Text=record.Name
		record.Label.Size=UDim2.new(1,-(buttonWidth+20),1,0)
		theme.applyFont(record.Label,nameFont)
		record.Api.button.Size=UDim2.fromOffset(buttonWidth,math.max(rowH-8,18))
		theme.applyFont(record.Api.button,buttonFont)
		record.Api.button.Visible=self._voyagePage=="crew" and self._invitePanelOpen==true
		nextRows[uid]=record
		table.insert(elements.inviteRows,record.Row)
		table.insert(elements.inviteRowApis,record.Api)
	end
	for uid,old in pairs(previous)do
		if nextRows[uid]~=old then
			if selected==old.Api.button then lostSelection=true end
			old.Row:Destroy()
		end
	end
	elements.inviteByUser=nextRows
	for index=#elements.dynamicButtons,1,-1 do
		if elements.dynamicButtons[index].button.Parent==nil then table.remove(elements.dynamicButtons,index)end
	end
	self:_refreshVoyageVisibility()
	self:_applyControlLock()
	if lostSelection and self._invitePanelOpen and self._voyagePage=="crew" and not self._inputLocked and (GuiService.SelectedObject==nil or GuiService.SelectedObject==selected)then
		local first=elements.inviteRowApis[1]
		GuiService.SelectedObject=if first then first.button else elements.inviteClose.button
	end
end

function Controller:_invitePlayer(targetUserId: any, displayName: any): ()
	if self._voyageIsHost ~= true or not self._voyageLobbyState or self._voyageLobbyState.CanInvite~=true then
		return
	end
	local userId = tonumber(targetUserId)
	if type(userId) ~= "number" or userId ~= userId or userId <= 0 or math.floor(userId) == self.player.UserId then
		return
	end
	local remotes = self:_ensureVoyageRemotes(0.4)
	if remotes == nil then
		self:_closeInvitePanel(true)
		self:_showVoyageError("Voyage service unavailable")
		return
	end
	local ok = pcall(function()
		remotes.InvitePlayer:FireServer(math.floor(userId))
	end)
	self:_closeInvitePanel(true)
	if ok then
		local name = if type(displayName) == "string" and displayName ~= "" then displayName else "Sailor"
		self:_setVoyageStatus("Invite sent to " .. name)
		self:_refreshVoyageVisibility()
	else
		self:_showVoyageError("Voyage service unavailable")
	end
end

function Controller:_kickPlayer(targetUserId: any): ()
	if self._voyageIsHost ~= true or (self._voyageLobbyState and self._voyageLobbyState.State=="Launching") then
		return
	end
	local userId = tonumber(targetUserId)
	if type(userId) ~= "number" or userId ~= userId or userId <= 0 or math.floor(userId) == self.player.UserId then
		return
	end
	local remotes = self:_ensureVoyageRemotes(0.4)
	if remotes == nil then
		self:_showVoyageError("Voyage service unavailable")
		return
	end
	local ok = pcall(function()
		remotes.KickPlayer:FireServer(math.floor(userId))
	end)
	if not ok then
		self:_showVoyageError("Voyage service unavailable")
	end
end

function Controller:_showInviteToast(payload: any): ()
	if type(payload) ~= "table" then
		return
	end
	local elements = self._voyageElements
	if elements == nil or elements.inviteToast == nil then
		return
	end
	local inviteId = if type(payload.InviteId) == "string" then payload.InviteId else ""
	if inviteId == "" then
		return
	end
	local timeout = tonumber(payload.TimeoutSeconds) or 6
	if timeout ~= timeout then
		timeout = 6
	end
	timeout = clamp(timeout, 1, 30)
	local capacity = clamp(math.floor(tonumber(payload.Capacity) or rosterCapacity()), 1, rosterCapacity())
	local memberCount = clamp(math.floor(tonumber(payload.MemberCount) or 0), 0, capacity)
	local fromUserId = tonumber(payload.FromUserId)
	if type(fromUserId) ~= "number" or fromUserId ~= fromUserId then
		fromUserId = 0
	end
	local fromName = if type(payload.FromDisplayName) == "string" and payload.FromDisplayName ~= ""
		then string.sub(payload.FromDisplayName, 1, 50)
		else "A sailor"
	local expiresAt = tonumber(payload.ExpiresAt)
	if type(expiresAt) ~= "number" or expiresAt ~= expiresAt then
		expiresAt = nil
	end
	self._inviteToastToken = (self._inviteToastToken or 0) + 1
	local token = self._inviteToastToken
	self._incomingInvite = {
		InviteId = inviteId,
		FromUserId = math.floor(fromUserId),
		FromDisplayName = fromName,
		LobbyId = if type(payload.LobbyId) == "string" then payload.LobbyId else "",
		Capacity = capacity,
		MemberCount = memberCount,
		TimeoutSeconds = timeout,
		ExpiresAt = expiresAt,
		Token = token,
	}
	elements.inviteToastMessage.Text = string.format(
		"%s invites you to join their crew (%d/%d).",
		fromName,
		memberCount,
		capacity
	)
	elements.inviteToast.Visible = true
	elements.inviteAccept.button.Visible = true
	elements.inviteDecline.button.Visible = true
	self:_applyControlLock()
	task.delay(timeout, function()
		if self._destroyed then
			return
		end
		if self._inviteToastToken == token
			and type(self._incomingInvite) == "table"
			and self._incomingInvite.InviteId == inviteId
		then
			self:_hideInviteToast()
		end
	end)
end

function Controller:_hideInviteToast(): ()
	local elements = self._voyageElements
	self._inviteToastToken = (self._inviteToastToken or 0) + 1
	self._incomingInvite = nil
	if elements ~= nil then
		if elements.inviteToast ~= nil then
			elements.inviteToast.Visible = false
		end
		if elements.inviteAccept ~= nil and elements.inviteAccept.button ~= nil then
			elements.inviteAccept.button.Visible = false
		end
		if elements.inviteDecline ~= nil and elements.inviteDecline.button ~= nil then
			elements.inviteDecline.button.Visible = false
		end
	end
	self:_applyControlLock()
end

function Controller:_respondInvite(accept: boolean): ()
	local invite = self._incomingInvite
	if type(invite) ~= "table" then
		self:_hideInviteToast()
		return
	end
	local inviteId = invite.InviteId
	local expiresAt = invite.ExpiresAt
	if type(expiresAt) == "number" and Workspace:GetServerTimeNow() > expiresAt then
		self:_hideInviteToast()
		return
	end
	self:_hideInviteToast()
	local remotes = self:_ensureVoyageRemotes(0.4)
	if remotes == nil then
		self:_showVoyageError("Voyage service unavailable")
		return
	end
	local ok = pcall(function()
		remotes.RespondInvite:FireServer(inviteId, accept == true)
	end)
	if not ok then
		self:_showVoyageError("Voyage service unavailable")
	end
end

-- Voyage remote handlers ------------------------------------------------------

function Controller:_handleInvitePlayerList(list: any)
	if not self._voyageLobbyState or self._voyageLobbyState.CanInvite~=true or self._voyageIsHost~=true then return end
	if type(list) ~= "table" then
		self._inviteList = {}
	else
		local valid = {}
		for _, entry in ipairs(list) do
			if #valid >= 24 then
				break
			end
			if type(entry) == "table" then
				local userId = tonumber(entry.UserId)
				if type(userId) == "number" and userId == userId and userId > 0 and math.floor(userId) ~= self.player.UserId then
					local displayName = if type(entry.DisplayName) == "string" and entry.DisplayName ~= ""
						then string.sub(entry.DisplayName, 1, 50)
						else "Sailor"
					valid[#valid + 1] = { UserId = math.floor(userId), DisplayName = displayName }
				end
			end
		end
		self._inviteList = valid
	end
	if self._invitePanelOpen == true then
		self:_renderInviteList(self._inviteList)
	end
end

function Controller:_handleLobbyInvite(payload: any)
	if type(payload) ~= "table" then
		return
	end
	self:_showInviteToast(payload)
end

function Controller:_handleInviteResult(payload: any)
	if type(payload) ~= "table" then
		return
	end
	local name = if type(payload.TargetDisplayName) == "string" and payload.TargetDisplayName ~= ""
		then string.sub(payload.TargetDisplayName, 1, 50)
		else "The sailor"
	local text: string
	if payload.Accepted == true then
		text = name .. " joined the crew."
	else
		local reason = payload.Reason
		if reason == "full" then
			text = name .. " couldn't join — crew is full."
		elseif reason == "unavailable" then
			text = name .. " couldn't join — unavailable."
		else
			text = name .. " didn't join."
		end
	end
	self:_setVoyageStatus(text)
	self:_refreshVoyageVisibility()
	self:_applyControlLock()
end

function Controller:_syncReturnStatus()
	local status=self.player:GetAttribute("VoyageReturnStatus")
	if status=="Returning"or status=="Retry"then
		self._returnLocked=true
		self._invitePanelOpen=false
		self._voyageBusy=if status=="Returning"then "RETURNING…" else "RETURN NEEDS RETRY"
		self:setInputLocked(true)
		self:_refreshVoyageVisibility()
		return true
	elseif self._returnLocked then
		self._returnLocked=false
		self._voyageBusy=nil
		self:setInputLocked(false)
		if status=="Restored"then
			local message=self.player:GetAttribute("VoyageReturnMessage")
			self:_setVoyageStatus(if type(message)=="string"and message~=""then message:sub(1,160)else "Return unsuccessful. You are still in your crew.")
		end
	end
	return false
end

function Controller:_handleLobbyExited(payload: any)
	if self:_syncReturnStatus()then return end
	self:_hideTeleportOverlay()
	local data = if type(payload) == "table" then payload else {}
	local reason = if type(data.Reason) == "string" then data.Reason else "left"
	local defaultMessage = if reason == "kicked"
		then "The captain removed you from the crew."
		elseif reason == "closed" then "The crew was closed."
		else "You left the crew."
	local message = if type(data.Message) == "string" and data.Message ~= ""
		then string.sub(data.Message, 1, 160)
		else defaultMessage
	self:_stopCountdownState()
	self._voyageLobbyState = nil
	self._voyageIsHost = false
	self._voyageRequestToken=(self._voyageRequestToken or 0)+1
	self._voyageBusy = nil
	self._invitePanelOpen = false
	self:_hideInviteToast()
	self:setInputLocked(false)
	local page = self._voyagePage
	if page ~= "lobbies" then
		self:_showVoyagePage("lobbies")
	else
		self:_refreshVoyageVisibility()
		self:_applyControlLock()
	end
	self:_setVoyageStatus(message)
	self:_refreshVoyageVisibility()
end

function Controller:_handleLobbyList(list: any)
	if type(list) ~= "table" then
		return
	end
	self._voyageLobbies = list
	self:_renderLobbyList(list)
end

function Controller:_renderLobbyList(list: any)
	local elements=self._voyageElements
	if elements==nil or elements.lobbiesScroll==nil then return end
	local theme=self.Theme
	local palette=theme.Palette
	local scroll=elements.lobbiesScroll
	local rowH=self._voyageLobbyRowHeight or 42
	local lobbyFont=self._voyageLobbyFont or 19
	local smallFont=self._voyageLobbySmallFont or 16
	local touchFlow=self._touch and rosterCapacity()==6
	local previous=elements.lobbyById or {}
	local nextRows={}
	local selected=GuiService.SelectedObject
	local lostSelection=false
	table.clear(elements.lobbyRows)
	local valid={}
	local seen={}
	if type(list)=="table" then
		for _,entry in ipairs(list)do
			if type(entry)=="table" and type(entry.LobbyId)=="string"and entry.LobbyId~=""and not seen[entry.LobbyId]then
				seen[entry.LobbyId]=true
				table.insert(valid,entry)
				if #valid>=24 then break end
			end
		end
	end
	elements.lobbiesEmpty.Visible=#valid==0
	local joinWidth=math.floor(rowH*(if touchFlow then 1.46 else 2.1))
	for index,entry in ipairs(valid)do
		local lobbyId=entry.LobbyId
		local record=previous[lobbyId]
		if record==nil or record.Row.Parent~=scroll then
			local row=create("Frame",{Name="Lobby_"..lobbyId,BackgroundColor3=palette.DarkWood,BackgroundTransparency=.94,BorderSizePixel=0,ZIndex=20},scroll)
			create("UICorner",{CornerRadius=UDim.new(0,4)},row)
			local host=create("TextLabel",{Name="Host",AnchorPoint=Vector2.new(0,.5),BackgroundTransparency=1,TextColor3=palette.DarkWood,TextXAlignment=Enum.TextXAlignment.Left,TextYAlignment=Enum.TextYAlignment.Center,TextTruncate=Enum.TextTruncate.AtEnd,ZIndex=21},row)
			local info=create("TextLabel",{Name="Info",AnchorPoint=Vector2.new(0,.5),BackgroundTransparency=1,TextColor3=palette.MutedInk,TextXAlignment=Enum.TextXAlignment.Left,TextYAlignment=Enum.TextYAlignment.Center,TextTruncate=Enum.TextTruncate.AtEnd,ZIndex=21},row)
			record={Row=row,Host=host,Info=info}
		end
		local row=record.Row
		row.LayoutOrder=index;row.Size=UDim2.new(1,0,0,rowH)
		local capacity=clamp(math.floor(tonumber(entry.Capacity)or rosterCapacity()),1,rosterCapacity())
		local memberCount=clamp(math.floor(tonumber(entry.MemberCount)or 0),0,capacity)
		local reserved=clamp(math.floor(tonumber(entry.ReservedCount)or 0),0,capacity-memberCount)
		local occupied=clamp(math.floor(tonumber(entry.OccupiedCount)or memberCount+reserved),memberCount,capacity)
		local joinable=entry.Joinable==true
		local stateText=if reserved>0 then tostring(reserved).." held" elseif joinable then "Open" else ({Full="Full",Countdown="Countdown",Launching="Launching",HostPending="Host pending",Closed="Closed"})[entry.JoinReason]or "Closed"
		record.Host.Text=tostring(entry.HostDisplayName or "Captain"):sub(1,50)
		record.Info.Text=string.format("%d/%d  ·  %s",occupied,capacity,stateText)
		if touchFlow then
			record.Host.Position=UDim2.new(0,8,0.27,0);record.Host.Size=UDim2.new(1,-joinWidth-20,.48,0)
			record.Info.Position=UDim2.new(0,8,.73,0);record.Info.Size=UDim2.new(1,-joinWidth-20,.4,0)
		else
			record.Host.Position=UDim2.new(0,10,.5,0);record.Host.Size=UDim2.new(.40,0,1,0)
			record.Info.Position=UDim2.new(.41,0,.5,0);record.Info.Size=UDim2.new(.33,0,1,0)
		end
		theme.applyFont(record.Host,lobbyFont);theme.applyFont(record.Info,smallFont)
		if joinable then
			if record.Unavailable then record.Unavailable:Destroy();record.Unavailable=nil end
			if record.Api==nil then
				local current=record
				local token={}
				current.ActionToken=token
				record.Api=buildPageButton(self,row,{name="JoinButton",text="JOIN",page="lobbies",dynamic=true,anchorPoint=Vector2.new(1,.5),position=UDim2.new(1,-6,.5,0),silent=true,onActivate=function()
					if elements.lobbyById and elements.lobbyById[lobbyId]==current and current.ActionToken==token and row.Parent==scroll then self:_joinLobby(lobbyId)end
				end})
			end
			record.Api.button.Size=UDim2.fromOffset(joinWidth,math.max(rowH-8,18))
			record.Api.button.Visible=self._voyagePage=="lobbies"
			if touchFlow then theme.applyFont(record.Api.button,math.max(lobbyFont,16))end
		else
			if record.Api then
				if selected==record.Api.button then lostSelection=true end
				record.Api.button:Destroy();record.Api=nil;record.ActionToken=nil
			end
			if record.Unavailable==nil then record.Unavailable=create("TextLabel",{Name="JoinUnavailable",AnchorPoint=Vector2.new(1,.5),Position=UDim2.new(1,-6,.5,0),BackgroundTransparency=1,TextColor3=palette.MutedInk,ZIndex=21},row)end
			record.Unavailable.Size=UDim2.fromOffset(joinWidth,math.max(rowH-8,18))
			record.Unavailable.Text=if entry.JoinReason=="Full"then "FULL"elseif entry.JoinReason=="Countdown"or entry.JoinReason=="Launching"then "STARTING"else "CLOSED"
			theme.applyFont(record.Unavailable,smallFont)
		end
		nextRows[lobbyId]=record;table.insert(elements.lobbyRows,row)
	end
	for id,old in pairs(previous)do
		if nextRows[id]~=old then
			if old.Api and selected==old.Api.button then lostSelection=true end
			old.Row:Destroy()
		end
	end
	elements.lobbyById=nextRows
	for index=#elements.dynamicButtons,1,-1 do
		if elements.dynamicButtons[index].button.Parent==nil then table.remove(elements.dynamicButtons,index)end
	end
	self:_applyControlLock()
	if lostSelection and self._voyagePage=="lobbies" and not self._inputLocked and (GuiService.SelectedObject==nil or GuiService.SelectedObject==selected)then
		local replacement=nil
		for _,entry in ipairs(valid)do local record=nextRows[entry.LobbyId];if record and record.Api then replacement=record.Api.button;break end end
		GuiService.SelectedObject=replacement or self:_firstPageButton("lobbies")
	end
end

function Controller:_renderLobbyState(state: any)
	local elements = self._voyageElements
	if elements == nil then
		return
	end
	local palette = self.Theme.Palette
	local capacity = clamp(math.floor(tonumber(state.Capacity) or rosterCapacity()), 1, rosterCapacity())
	local members = if type(state.Members) == "table" then state.Members else {}
	local memberCount = clamp(math.floor(tonumber(state.MemberCount) or #members), 0, capacity)
	local hostUserId = tonumber(state.HostUserId)
	local hostName = tostring(state.HostDisplayName or "—")
	local isHost = (hostUserId ~= nil and hostUserId == self.player.UserId) or state.IsHost == true
	self._voyageIsHost = isHost
	local preparing = self._voyagePreparing == true
	local frozen=state.State=="Launching"
	local retry=frozen and state.LaunchFailed==true and state.CanRetryLaunch==true
	elements.crewCaptain.Text = "CAPTAIN: " .. string.upper(hostName)
	elements.crewSize.Text = string.format("CREW SIZE %d/%d", memberCount, capacity)
	local ordered = {}
	local hostEntry = nil
	for _, member in ipairs(members) do
		if type(member) == "table" then
			local memberIsHost = member.IsHost == true or (hostUserId ~= nil and tonumber(member.UserId) == hostUserId)
			if memberIsHost and hostEntry == nil then
				hostEntry = { member = member, isHost = true }
			else
				ordered[#ordered + 1] = { member = member, isHost = false }
			end
		end
	end
	if hostEntry ~= nil then
		table.insert(ordered, 1, hostEntry)
	end
	for i = 1, rosterCapacity() do
		local slot = elements.crewSlots[i]
		if slot ~= nil then
			local entry = if i <= capacity then ordered[i] else nil
			slot.index.Text = tostring(i)
			slot.kickUserId = nil
			local canKick = false
			if i <= capacity and entry ~= nil then
				slot.name.Text = tostring(entry.member.DisplayName or "Sailor")
				slot.name.TextColor3 = palette.DarkWood
				slot.role.Text = if entry.isHost then "CAPTAIN" else ""
				if not entry.isHost and isHost and not preparing and not frozen then
					local targetId = tonumber(entry.member.UserId)
					if type(targetId) == "number" and targetId == targetId and targetId > 0 and math.floor(targetId) ~= self.player.UserId then
						slot.kickUserId = math.floor(targetId)
						canKick = true
					end
				end
			elseif i <= capacity then
				slot.name.Text = "Empty"
				slot.name.TextColor3 = palette.MutedInk
				slot.role.Text = ""
			else
				slot.name.Text = "—"
				slot.name.TextColor3 = palette.MutedInk
				slot.role.Text = ""
			end
			if slot.kick ~= nil then
				slot.kick.shown = canKick
			end
		end
	end
	local showInvite = isHost and not preparing and not frozen and state.CanInvite==true
	elements.inviteRow.Visible = showInvite
	elements.inviteButton.shown = showInvite
	if not showInvite and self._invitePanelOpen == true then
		self._invitePanelOpen = false
	end
	elements.setSail.shown = isHost and not preparing and (not frozen or retry)
	elements.setSail.button.Text=if retry then "RETRY VOYAGE"else "SET SAIL"
	elements.cancelCountdown.shown = isHost and not preparing and not frozen
	if elements.leaveCrew then elements.leaveCrew.shown=not frozen or state.LaunchFailed==true end
	elements.waitingLabel.Visible = (not isHost) and not preparing
	elements.waitingLabel.Text=if frozen then "Waiting for voyage recovery…"else "Waiting for the captain to set sail…"
	local message = state.Message
	if type(message) == "string" and message ~= "" then
		elements.crewMessage.Text = message
		elements.crewMessage.Visible = true
	else
		elements.crewMessage.Text = ""
		elements.crewMessage.Visible = false
	end
	self:_refreshVoyageVisibility()
	self:_applyControlLock()
end

function Controller:_handleLobbyState(state: any)
	if type(state) ~= "table" then
		return
	end
	self._voyageLobbyState=state
	-- Failed frozen launch and an in-flight retry may share a nil LaunchAt.
	-- Only the exact authoritative LaunchFailed permits returning to crew controls.
	if state.State=="Launching"and state.LaunchFailed~=true then
		self._voyagePreparing=true
		self._voyageBusy="PREPARING VOYAGE…"
		self:_renderLobbyState(state)
		if self._voyagePage~="countdown"then self:_showVoyagePage("countdown")end
		self:_handleVoyagePreparing(state.Message)
		self:setInputLocked(true)
		self:_syncReturnStatus()
		return
	end
	if state.State=="Open"or state.State=="Closed"or state.State=="Launching"and state.LaunchFailed==true then
		self:_hideTeleportOverlay()
	end
	self._voyagePreparing=false
	self._voyageRequestToken=(self._voyageRequestToken or 0)+1
	self._voyageBusy = nil
	self:setInputLocked(false)
	if type(state.LaunchAt)~="number" then self:_stopCountdownState()end
	self:_renderLobbyState(state)
	if type(state.LaunchAt) == "number" then
		self._voyageLaunchAt = state.LaunchAt
		self._voyagePreparing = false
		if self._voyagePage ~= "countdown" then
			self:_showVoyagePage("countdown")
		end
		self:_updateCountdownLabels()
	else
		if self._voyagePage ~= "crew" then
			self:_showVoyagePage("crew")
		else
			self:_refreshVoyageVisibility()
			self:_applyControlLock()
		end
	end
	self:_syncReturnStatus()
end

function Controller:_updateCountdownLabels()
	local elements = self._voyageElements
	if elements == nil then
		return
	end
	local launchAt = self._voyageLaunchAt
	if type(launchAt) == "number" then
		local remaining = math.max(0, math.ceil(launchAt - Workspace:GetServerTimeNow()))
		self._voyageLastRemaining = remaining
		elements.countdownNumber.Text = tostring(remaining)
	end
	if self._voyagePreparing == true then
		elements.countdownNumber.Visible = false
		elements.preparingLabel.Visible = true
		elements.countdownSub.Visible = false
	else
		elements.countdownNumber.Visible = true
		elements.preparingLabel.Visible = false
		elements.countdownSub.Visible = true
	end
end

function Controller:_startCountdownLoop(): ()
	if self._destroyed or self._countdownConnection ~= nil then
		return
	end
	self._countdownConnection = RunService.RenderStepped:Connect(function()
		if self._destroyed or self._voyagePage ~= "countdown" then
			return
		end
		local launchAt = self._voyageLaunchAt
		if self._voyagePreparing == true or type(launchAt) ~= "number" then
			return
		end
		local remaining = math.max(0, math.ceil(launchAt - Workspace:GetServerTimeNow()))
		if remaining ~= self._voyageLastRemaining then
			self._voyageLastRemaining = remaining
			local elements = self._voyageElements
			if elements ~= nil and elements.countdownNumber ~= nil then
				elements.countdownNumber.Text = tostring(remaining)
			end
		end
	end)
end

function Controller:_stopCountdownLoop(): ()
	if self._countdownConnection ~= nil then
		pcall(function()
			self._countdownConnection:Disconnect()
		end)
		self._countdownConnection = nil
	end
end

function Controller:_stopCountdownState(): ()
	self._voyageLaunchAt = nil
	self._voyagePreparing = false
	self._voyageLastRemaining = nil
	local elements = self._voyageElements
	if elements ~= nil then
		elements.countdownNumber.Visible = true
		elements.preparingLabel.Visible = false
		elements.countdownSub.Visible = true
		local state=self._voyageLobbyState
		local frozen=state and state.State=="Launching"
		local retry=frozen and state.LaunchFailed==true and state.CanRetryLaunch==true
		elements.setSail.shown = self._voyageIsHost == true and (not frozen or retry)
		elements.setSail.button.Text=if retry then "RETRY VOYAGE"else "SET SAIL"
		elements.cancelCountdown.shown = self._voyageIsHost == true and not frozen
		if elements.leaveCrew then elements.leaveCrew.shown=not frozen or state.LaunchFailed==true end
		elements.waitingLabel.Visible = self._voyageIsHost ~= true
	end
end

function Controller:_handleCountdownStarted(launchAt: any)
	if self:_syncReturnStatus()or (self._voyageLobbyState and self._voyageLobbyState.State=="Launching")or type(launchAt) ~= "number" then
		return
	end
	self._voyageLaunchAt = launchAt
	self._voyagePreparing = false
	self._voyageLastRemaining = nil
	self._voyageRequestToken=(self._voyageRequestToken or 0)+1
	self._voyageBusy = nil
	self:setInputLocked(false)
	self:_setVoyageStatus(nil)
	local elements = self._voyageElements
	if elements ~= nil then
		elements.setSail.shown = false
		elements.cancelCountdown.shown = self._voyageIsHost == true
		elements.waitingLabel.Visible = false
	end
	self:_showVoyagePage("countdown")
	self:_updateCountdownLabels()
	self:_refreshVoyageVisibility()
	self:_applyControlLock()
end

function Controller:_handleVoyagePreparing(message: any)
	local text = if type(message) == "string" and message ~= "" then message else "PREPARING THE VOYAGE"
	self._voyagePreparing = true
	self:_showTeleportOverlay("Sailing to your server…", "PREPARING THE VOYAGE")
	local elements = self._voyageElements
	if elements ~= nil then
		elements.setSail.shown = false
		elements.cancelCountdown.shown = false
		elements.waitingLabel.Visible = false
		elements.preparingLabel.Text = text
		if elements.inviteRow ~= nil then
			elements.inviteRow.Visible = false
		end
		if elements.inviteButton ~= nil then
			elements.inviteButton.shown = false
		end
		for i = 1, rosterCapacity() do
			local slot = elements.crewSlots[i]
			if slot ~= nil and slot.kick ~= nil then
				slot.kick.shown = false
			end
		end
		self._invitePanelOpen = false
	end
	if self._voyagePage == "countdown" then
		self:_updateCountdownLabels()
		self:_refreshVoyageVisibility()
		self:_applyControlLock()
	else
		self:_setVoyageStatus(text)
	end
end

function Controller:_handleVoyageError(message: any)
	if self:_syncReturnStatus()or (self._voyageLobbyState and self._voyageLobbyState.State=="Launching"and self._voyageLobbyState.LaunchFailed~=true)then return end
	self:_hideTeleportOverlay()
	local text = if type(message) == "string" and message ~= "" then message else "Voyage service unavailable"
	local page = self._voyagePage
	self._voyageRequestToken=(self._voyageRequestToken or 0)+1
	self._voyageBusy = nil
	self:setInputLocked(false)
	if page == nil then
		-- No voyage page open (title screen): nothing to surface.
		self:_refreshVoyageVisibility()
		self:_applyControlLock()
		return
	end
	if page == "countdown" then
		self:_stopCountdownState()
		if self._voyageLobbyState ~= nil then
			self:_showVoyagePage("crew")
		else
			self:_showVoyagePage("choose")
		end
	end
	self:_setVoyageStatus(text)
	self:_refreshVoyageVisibility()
	self:_applyControlLock()
end

-- Public: voyage transition ----------------------------------------------------

function Controller:_resetTransition()
	if self.elements == nil then
		return
	end
	local elements = self.elements
	local overlay = elements.transitionOverlay
	overlay.BackgroundTransparency = 1
	overlay.Active = false
	elements.routeWipe.BackgroundTransparency = 1
	elements.routeWipe.Size = UDim2.new(0, 0, 0, 3)
	elements.voyageLabel.TextTransparency = 1
	self._transitioning = false
	self._transitionTween = nil
end

--[[
	Plays the Begin Voyage fade + gold route wipe. Non-blocking: returns the
	overlay Tween (or nil when not started). Fires TransitionCompletedEvent and
	invokes onComplete when the fade finishes. Hides MainMenuGui afterwards
	unless options.hideAfterVoyage == false (call showMenu() to bring it back).
]]
function Controller:fadeOutForVoyage(duration: number?, reducedMotion: boolean?, onComplete: any?): Tween?
	if self._destroyed or self.elements == nil then
		return nil
	end
	if self._transitioning then
		return self._transitionTween
	end
	local reduced = reducedMotion
	if reduced == nil then
		reduced = self.Settings.ReducedMotion == true
	end
	local d = duration
	if type(d) ~= "number" or d ~= d then
		d = self.Theme.Motion.voyageFade
	end
	if reduced then
		d = math.min(d, 0.12)
	end
	d = math.max(d, 0)
	self._transitioning = true
	self:setInputLocked(true)
	self:_closePanel(true)

	local elements = self.elements
	local overlay = elements.transitionOverlay
	local wipe = elements.routeWipe
	local label = elements.voyageLabel
	overlay.Visible = true
	overlay.Active = true
	overlay.BackgroundTransparency = 1
	wipe.BackgroundTransparency = 1
	label.TextTransparency = 1

	if reduced then
		wipe.Size = UDim2.new(1, 0, 0, 3)
		wipe.Position = UDim2.fromScale(0.5, 0.5)
		if d > 0 then
			TweenService:Create(label, TweenInfo.new(d * 0.6, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), { TextTransparency = 0.1 }):Play()
		else
			label.TextTransparency = 0.1
		end
	else
		wipe.AnchorPoint = Vector2.new(0, 0.5)
		wipe.Position = UDim2.fromScale(0, 0.5)
		wipe.Size = UDim2.new(0, 0, 0, 3)
		wipe.BackgroundTransparency = 0
		local wipeTween = TweenService:Create(
			wipe,
			TweenInfo.new(math.max(d * 0.8, 0.05), Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
			{ Size = UDim2.new(1, 0, 0, 3) }
		)
		wipeTween:Play()
		self._wipeTween = wipeTween
		TweenService:Create(label, TweenInfo.new(math.max(d * 0.6, 0.05), Enum.EasingStyle.Quad, Enum.EasingDirection.Out), { TextTransparency = 0.05 }):Play()
	end

	local fadeTween = TweenService:Create(
		overlay,
		TweenInfo.new(d, Enum.EasingStyle.Quad, Enum.EasingDirection.InOut),
		{ BackgroundTransparency = 0 }
	)
	self._transitionTween = fadeTween
	fadeTween.Completed:Connect(function()
		if self._destroyed or self.elements == nil then
			return
		end
		self._transitioning = false
		self._wipeTween = nil
		local els = self.elements
		local cleanupInfo = TweenInfo.new(0.25, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
		pcall(function()
			TweenService:Create(els.routeWipe, cleanupInfo, { BackgroundTransparency = 1 }):Play()
			TweenService:Create(els.voyageLabel, cleanupInfo, { TextTransparency = 1 }):Play()
		end)
		if self._hideAfterVoyage then
			if self:_isOwnedSelection(GuiService.SelectedObject) then
				GuiService.SelectedObject = nil
			end
			if self.gui ~= nil then
				self.gui.Enabled = false
			end
		else
			self:setInputLocked(false)
		end
		self.TransitionCompleted:Fire()
		call(onComplete)
		call(self.options.onTransitionComplete, self)
	end)
	fadeTween:Play()
	return fadeTween
end

function Controller:isTransitioning(): boolean
	return self._transitioning == true
end

-- Public: handoff helpers ------------------------------------------------------

-- Tells MenuBootLoader the live 3D board + menu are visible so it can fade out.
function Controller:notifyMenuVisible(): ()
	local folder = Theme.ensureHandoffSignals()
	pcall(function()
		folder:SetAttribute("MainMenuVisible", true)
	end)
	local signal = folder:FindFirstChild(Theme.HandoffSignals.MainMenuVisible)
	if signal ~= nil and signal:IsA("BindableEvent") then
		pcall(function()
			signal:Fire()
		end)
	end
end

--[[
	Runs `callback` when MenuSceneReady fires (fired by MenuBootLoader once the
	game is loaded and essential assets are done). If the boot loader already
	fired (attribute MenuSceneReady == true), the callback runs immediately on a
	new thread. Returns the RBXScriptConnection when connected, or nil when the
	callback already ran / no signal is available.
]]
function Controller:bindSceneReady(callback: any): RBXScriptConnection?
	if type(callback) ~= "function" then
		return nil
	end
	local folder = Theme.ensureHandoffSignals()
	local signal = folder:FindFirstChild(Theme.HandoffSignals.SceneReady)
	if signal == nil or not signal:IsA("BindableEvent") then
		return nil
	end
	if folder:GetAttribute("MenuSceneReady") == true then
		task.spawn(callback)
		return nil
	end
	return signal.Event:Connect(callback)
end

-- Public: manual board placement (align 2D board with the 3D HeroBoard) --------

--[[
	Overrides the responsive board box. Fractions are relative to the core-UI
	safe area; center defaults to (0.5, 0.5):
		controller:setBoardPlacement({ center = Vector2.new(0.455, 0.37),
			widthScale = 0.45, heightScale = 0.54 })
	Call with nil to restore the automatic responsive box.
]]
function Controller:setBoardPlacement(placement: any?): ()
	if self._destroyed then
		return
	end
	if type(placement) == "table" then
		local center = placement.center
		if typeof(center) ~= "Vector2" then
			center = nil
		else
			center = Vector2.new(clamp01(center.X, 0.5), clamp01(center.Y, 0.5))
		end
		self._boardPlacement = {
			center = center,
			widthScale = if type(placement.widthScale) == "number" then clamp01(placement.widthScale, 0.1) else nil,
			heightScale = if type(placement.heightScale) == "number" then clamp01(placement.heightScale, 0.1) else nil,
			rotation = if type(placement.rotation) == "number" then math.clamp(placement.rotation, -12, 12) else 0,
		}
	else
		self._boardPlacement = nil
	end
	if self.elements ~= nil then
		applyResponsive(self)
	end
end

function Controller:getLayout(): any
	local layout = self._layout
	if layout == nil then
		return nil
	end
	return table.clone(layout)
end

function Controller:destroy(): ()
	if self._destroyed then
		return
	end
	self._destroyed = true
	self._lobbyPageEpoch=(self._lobbyPageEpoch or 0)+1
	self:_stopVoyageDiscovery()
	self:_hideTeleportOverlay()
	self:_cancelRevealTweens()
	self:_stopCountdownLoop()
	self:_stopCountdownState()
	self._dragRow = nil
	self._dragInput = nil
	for _, connection in ipairs(self._connections) do
		pcall(function()
			connection:Disconnect()
		end)
	end
	table.clear(self._connections)
	for _, name in ipairs(self._selectionGroups) do
		pcall(function()
			GuiService:RemoveSelectionGroup(name)
		end)
	end
	table.clear(self._selectionGroups)
	if self:_isOwnedSelection(GuiService.SelectedObject) then
		GuiService.SelectedObject = nil
	end
	for _, api in ipairs(self._orderedApis or {}) do
		api.cancelTweens()
	end
	if self._voyageElements ~= nil then
		for _, apis in pairs(self._voyageElements.buttons or {}) do
			for _, api in ipairs(apis) do
				api.cancelTweens()
			end
		end
		for _, api in ipairs(self._voyageElements.dynamicButtons or {}) do
			api.cancelTweens()
		end
		for _, api in ipairs(self._voyageElements.floatingButtons or {}) do
			api.cancelTweens()
		end
	end
	if self._borderOverlay ~= nil then
		pcall(function()
			self._borderOverlay.destroy()
		end)
		self._borderOverlay = nil
	end
	if self.gui ~= nil then
		pcall(function()
			self.gui:Destroy()
		end)
		self.gui = nil
	end
	self.elements = nil
	if MenuUI._active == self then
		MenuUI._active = nil
	end
end

-- ---------------------------------------------------------------------------
-- Input connections (drag sliders, gamepad/keyboard left-right adjustments)
-- ---------------------------------------------------------------------------

local function connectInput(self: any)
	table.insert(self._connections, UserInputService.InputChanged:Connect(function(input)
		local pointer=self._dragInput
		if self._destroyed or self._inputLocked or self._panel~="settings" or self._dragRow==nil or pointer==nil then return end
		local matchingTouch=pointer.UserInputType==Enum.UserInputType.Touch and input==pointer
		local matchingMouse=pointer.UserInputType==Enum.UserInputType.MouseButton1 and input.UserInputType==Enum.UserInputType.MouseMovement
		if matchingTouch or matchingMouse then
			local row=self._dragRow
			if type(row.valueFromX)=="function" then row.apply(row.valueFromX(input.Position.X),true) end
		end
	end))

	table.insert(self._connections, UserInputService.InputEnded:Connect(function(input)
		local pointer=self._dragInput
		if self._destroyed or pointer==nil or self._dragRow==nil then return end
		if input==pointer or (pointer.UserInputType==Enum.UserInputType.MouseButton1 and input.UserInputType==Enum.UserInputType.MouseButton1) then
			self._dragRow._lastPointerUp=os.clock()
			self._dragRow=nil;self._dragInput=nil
			self:_sound("slider")
		end
	end))

	table.insert(self._connections,UserInputService.WindowFocusReleased:Connect(function()
		if self._dragRow then self._dragRow._lastPointerUp=os.clock()end
		self._dragRow=nil;self._dragInput=nil
	end))
	table.insert(self._connections, UserInputService.InputBegan:Connect(function(input, processed)
		if processed or self._destroyed or self._inputLocked then
			return
		end
		if self._panel ~= "settings" and self._voyagePage == nil then
			return
		end
		local selected = GuiService.SelectedObject
		if selected == nil then
			return
		end
		local handler = self._navControls[selected]
		if handler == nil then
			return
		end
		local key = input.KeyCode
		if key == Enum.KeyCode.Left or key == Enum.KeyCode.DPadLeft then
			handler(-1)
		elseif key == Enum.KeyCode.Right or key == Enum.KeyCode.DPadRight then
			handler(1)
		end
	end))
end

-- ---------------------------------------------------------------------------
-- Constructor
-- ---------------------------------------------------------------------------

MenuUI = {}
MenuUI.__index = Controller
MenuUI.Controller = Controller
MenuUI.Theme = Theme
-- Reusable dark-wood / aged-brass screen-edge border for gameplay HUD ScreenGuis:
--   local border = MenuUI.buildBorderOverlay(hudScreenGui, MenuAssets.menu, { zIndex = 2 })
--   border.setViewport(hudScreenGui.AbsoluteSize); border.destroy()
MenuUI.buildBorderOverlay = buildUIBorderOverlay
MenuUI.DefaultSettings = table.clone(DEFAULT_SETTINGS)
MenuUI.GraphicsOptions = table.clone(GRAPHICS_OPTIONS)
MenuUI.WaveSoundOptions = table.clone(WAVE_SOUND_OPTIONS)
MenuUI.SETTINGS_ATTRIBUTE = table.clone(SETTINGS_ATTRIBUTE)
MenuUI._active = nil

function MenuUI.getActive(): any
	return MenuUI._active
end

function MenuUI.getPersistedSettings(): any
	return table.clone(persisted)
end

function MenuUI.setPersistedSettings(settings: any): any
	persisted = sanitizeSettings(settings, persisted)
	return table.clone(persisted)
end

--[[
	MenuUI.new(options?) -> controller

	options:
	  assets = { [semanticKey] = number | "rbxassetid://..." }   MenuTheme.AssetKeys
	  settings = { ... }         initial overrides (module persisted + Player attributes)
	  hasSave = boolean | function(): boolean     ContinueButton visibility
	  continueVisible = boolean  explicit ContinueButton visibility override
	  onUiSound(name)            "select" | "confirm" | "toggle" | "slider"
	  onBeginVoyage(controller), onContinue(controller)
	  onSettingsChanged(settings, key, controller)
	  onSettingsOpened(controller), onCreditsOpened(controller)
	  onTransitionComplete(controller), onMenuShown(controller)
	  hideAfterVoyage = boolean  default true; hides the GUI after the voyage fade
]]
function MenuUI.new(options: any?): any
	local opts = if type(options) == "table" then options else {}

	-- Single active instance per client (destroys a previous controller).
	local previous = MenuUI._active
	if previous ~= nil then
		pcall(function()
			previous:destroy()
		end)
		MenuUI._active = nil
	end

	local self = setmetatable({}, Controller)
	self.options = opts
	self.Theme = Theme
	self.assets = Theme.resolveAssets(opts.assets)
	self.player = player
	self._destroyed = false
	self._connections = {}
	self._controls = {}
	self._navControls = {}
	self._rows = {}
	self._selectionGroups = {}
	self._revealTweens = {}
	self._optionApis = {}
	self._orderedApis = {}
	self._panel = nil
	self._panelReturn = nil
	self._optionsRevealed = false
	self._inputLocked = false
	self._transitioning = false
	self._transitionTween = nil
	self._touch = UserInputService.TouchEnabled == true
	self._hideAfterVoyage = opts.hideAfterVoyage ~= false
	-- Voyage pages / remotes / lobby state
	self._voyageElements = nil
	self._voyagePage = nil
	self._voyageRemotes = nil
	self._voyageBound = false
	self._voyageRequestToken=(self._voyageRequestToken or 0)+1
	self._voyageBusy = nil
	self._voyageLobbyState = nil
	self._voyageLobbies = nil
	self._voyageIsHost = false
	self._voyageLaunchAt = nil
	self._voyagePreparing = false
	self._voyageLastRemaining = nil
	self._countdownConnection = nil
	self._lobbyRefreshAt = 0
	self._voyageLobbyRowHeight = 40
	self._voyageLobbyFont = 19
	self._voyageLobbySmallFont = 16
	self._voyageLobbyMetricKey = nil
	self._createCapacity = rosterCapacity()
	self._createVisibility = "Public"
	self._invitePanelOpen = false
	self._inviteList = nil
	self._incomingInvite = nil
	self._inviteToastToken = 0
	self._inviteRowMetricKey = nil
	self._inviteRowHeight = 34
	self._inviteRowFont = 18
	self._inviteRowSmallFont = 14
	self._titleChromeHidden = false
	self._titleChromeVisibility = nil
	self._borderOverlay = nil
	if type(opts.boardPlacement) == "table" then
		self:setBoardPlacement(opts.boardPlacement)
	end

	-- Settings: module persisted -> Player attributes -> explicit overrides.
	local base = table.clone(persisted)
	base = sanitizeSettings(readSettingsFromAttributes(player), base)
	base = sanitizeSettings(opts.settings, base)
	self.Settings = base
	persisted = table.clone(base)
	writeSettingsToAttributes(player, base)

	-- BindableEvents exposed on the GUI (and on the controller).
	local function makeEvent(name: string): BindableEvent
		local event = create("BindableEvent", { Name = name .. "Event" })
		event.Parent = self.gui
		return event
	end

	buildInterface(self)
	-- Warm the coffee-paper panel art so Settings/Credits open with texture ready.
	task.spawn(function()
		local papers = {}
		local settingsPanel = self.elements and self.elements.settings
		local creditsPanel = self.elements and self.elements.credits
		local settingsPaper = settingsPanel and settingsPanel.paper
		local creditsPaper = creditsPanel and creditsPanel.paper
		if settingsPaper ~= nil then
			table.insert(papers, settingsPaper)
		end
		if creditsPaper ~= nil and creditsPaper ~= settingsPaper then
			table.insert(papers, creditsPaper)
		end
		if #papers > 0 then
			pcall(function()
				ContentProvider:PreloadAsync(papers)
			end)
		end
	end)
	local gui = self.gui
	self.BeginVoyage = makeEvent("BeginVoyage")
	self.ContinueRequested = makeEvent("ContinueRequested")
	self.SettingsChanged = makeEvent("SettingsChanged")
	self.OptionsRevealed = makeEvent("OptionsRevealed")
	self.TransitionCompleted = makeEvent("TransitionCompleted")
	self.SettingsOpened = makeEvent("SettingsOpened")
	self.CreditsOpened = makeEvent("CreditsOpened")
	self.PanelsClosed = makeEvent("PanelsClosed")
	self.MenuShown = makeEvent("MenuShown")

	-- Continue visibility (no save -> hidden).
	local hasSave = false
	if type(opts.hasSave) == "function" then
		hasSave = call(opts.hasSave) == true
	elseif opts.hasSave == true then
		hasSave = true
	end
	if opts.continueVisible ~= nil then
		hasSave = opts.continueVisible == true
	end
	if not hasSave then
		self.elements.buttons.Continue.Visible = false
	end

	-- Parent to PlayerGui, then wire layout + selection.
	gui.Parent = playerGui
	self:_refreshSelectionChain()
	self:_setSelectionGroup("TempestTide_MenuOptions", self.elements.options, true)
	self:_syncControlsFromSettings()
	self:_applyControlLock()

	-- Responsive + full-bleed updates (coalesced, one deferred work item).
	local updateScheduled = false
	local function scheduleUpdate()
		if updateScheduled or self._destroyed then
			return
		end
		updateScheduled = true
		task.defer(function()
			updateScheduled = false
			if self._destroyed or self.elements == nil then
				return
			end
			updateFullBleed(self)
			applyResponsive(self)
		end)
	end

	local probe = self.elements.probe
	table.insert(self._connections, probe:GetPropertyChangedSignal("AbsolutePosition"):Connect(scheduleUpdate))
	table.insert(self._connections, probe:GetPropertyChangedSignal("AbsoluteSize"):Connect(scheduleUpdate))
	table.insert(self._connections, gui:GetPropertyChangedSignal("AbsoluteSize"):Connect(scheduleUpdate))
	pcall(function()
		table.insert(self._connections, GuiService:GetPropertyChangedSignal("TopbarInset"):Connect(scheduleUpdate))
	end)

	connectInput(self)
	pcall(function()
		table.insert(self._connections, player:GetAttributeChangedSignal("VoyageMode"):Connect(function()
			if self._destroyed then
				return
			end
			if player:GetAttribute("VoyageMode") == "Lobby" and self._voyagePage == nil then
				self:openVoyageCrewRoom()
			end
		end))
	end)

	table.insert(self._connections,self.player:GetAttributeChangedSignal("VoyageReturnStatus"):Connect(function()
		if not self._destroyed then self:_syncReturnStatus()end
	end))
	self:_syncReturnStatus()
	-- Event-driven discovery also catches a folder which replicates before
	-- its full remote schema. The exact remote allowlist remains unchanged.
	self:_observeVoyageRemotes()

	-- Initial pass (also re-run once deferred so the probe has real insets).
	updateFullBleed(self)
	applyResponsive(self)
	scheduleUpdate()

	MenuUI._active = self
	return self
end

return MenuUI
