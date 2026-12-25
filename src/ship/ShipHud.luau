--!nonstrict
--[[
ShipHud - wooden / brass ship instrument strip + mobile touch helm cluster.

ScreenGui "ShipHudGui" (DisplayOrder 30, ResetOnSpawn false) with a compact
parchment / dark wood / brass instrument strip anchored bottom-center so it
never covers the bow or horizon:
  * Compass dial with N/E/S/W and heading needle (+ HDG readout)
  * Speed dial: studs/s + knots label
  * Rudder indicator
  * Sail trim bar EASED -> TRIMMED
  * Wind direction arrow + wind speed
  * Heel warning (amber / red, only above the danger threshold)
  * Anchor / stop hint + state / control hints

Mobile (touch-only) collapses to compass + speed and adds a dark-wood / brass
touch helm cluster (rudder left/right, sail trim, brake, plus vertical throttle
only when Controls.AuxMotorEnabled is true).
The cluster is built as separate ScreenGui controls; isCameraTouchAllowed(pos)
reserves the bottom region and control rects so camera drags never steer.

Reduced motion: no motion effects, more opaque strip background.
All new ShipConfig fields are read with guarded defaults.

API: new(player, opts) / start() / stop() / setState(state) / update(data) /
     getTouchInput() / isCameraTouchAllowed(pos)
     data = { Speed = studs/s, Heading = deg (raw atan2(-X,-Z)), Heel = deg,
              State = string, Rudder = -1..1, SailTrim = -1..1,
              WindAngle = deg relative to bow, WindSpeed = studs/s,
              Brake = 0..1 }
]]

local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")

local ShipHud = {}
ShipHud.__index = ShipHud

local function getHudCoordinator()
	local ok, Res = pcall(function()
		local rs = game:GetService("ReplicatedStorage")
		local folder = rs:FindFirstChild("GameplayClient")
		if folder == nil then
			return nil
		end
		local mod = folder:FindFirstChild("GameplayHudCoordinator")
		if mod == nil then
			return nil
		end
		return require(mod)
	end)
	if ok and type(Res) == "table" and type(Res.shared) == "function" then
		return Res.shared()
	end
	return nil
end

local PALETTE = {
	ParchmentBase = Color3.fromRGB(0xD8, 0xC8, 0xA4),
	DarkWood = Color3.fromRGB(0x24, 0x1B, 0x18),
	WoodLight = Color3.fromRGB(0x3A, 0x2C, 0x26),
	AgedGold = Color3.fromRGB(0x9A, 0x70, 0x2F),
	BrassBright = Color3.fromRGB(0xC9, 0x9E, 0x52),
	Warn = Color3.fromRGB(0xC2, 0x5B, 0x3A),
	Amber = Color3.fromRGB(0xD9, 0x9A, 0x3B),
	Red = Color3.fromRGB(0xC8, 0x3A, 0x32),
}

local STUDS_TO_KNOTS = 0.28 * 1.944
local DEFAULT_HEEL_DANGER = 28
local DEFAULT_HEEL_RED_OFFSET = 18

local STATE_HINTS = {
	CaveIdle = "A/D rudder · Q/E sails · Space brake",
	TransitStarted = "Entering the waterfall…",
	BowEntersWaterfall = "Hold on!",
	HullInsideCurtain = "Inside the curtain…",
	SternClearsWaterfall = "Stern cleared!",
	WorldReveal = "The storm opens ahead…",
	NormalSailing = "A/D rudder · Q/E sails · Space brake · X leave helm",
}
local STATE_HINTS_MOTOR = {
	CaveIdle = "W/S throttle · A/D rudder · Q/E sails · Space brake",
	TransitStarted = "Entering the waterfall…",
	BowEntersWaterfall = "Hold on!",
	HullInsideCurtain = "Inside the curtain…",
	SternClearsWaterfall = "Stern cleared!",
	WorldReveal = "The storm opens ahead…",
	NormalSailing = "W/S throttle · A/D rudder · Q/E sails · Space brake · X leave helm",
}
local WALK_HINT_DESKTOP = "Walk the deck · press F at the wheel to take the helm"
local WALK_HINT_MOBILE = "Walk the deck · tap the wheel prompt to take the helm"
local HELM_HINT_KEYBOARD = "A/D rudder · Q/E sails · Space brake · X leave helm"
local HELM_HINT_KEYBOARD_MOTOR = "W/S throttle · A/D rudder · Q/E sails · Space brake · X leave helm"
local HELM_HINT_GAMEPAD = "D-pad steer/trim · B brake · X leave helm"
local HELM_HINT_GAMEPAD_MOTOR = "RT/LT throttle · D-pad steer/trim · B brake · X leave helm"
local HELM_HINT_TOUCH = "Use on-screen rudder, trim and brake"
local HELM_HINT_TOUCH_MOTOR = "Use on-screen throttle, rudder, trim and brake"

local function buildHintTexts(auxMotorEnabled)
	local motor = auxMotorEnabled == true
	return {
		StateHints = if motor then STATE_HINTS_MOTOR else STATE_HINTS,
		Keyboard = if motor then HELM_HINT_KEYBOARD_MOTOR else HELM_HINT_KEYBOARD,
		Gamepad = if motor then HELM_HINT_GAMEPAD_MOTOR else HELM_HINT_GAMEPAD,
		Touch = if motor then HELM_HINT_TOUCH_MOTOR else HELM_HINT_TOUCH,
	}
end

--- Pure hint copy for tests; throttle text only appears with the aux motor on.
function ShipHud.hintTexts(auxMotorEnabled)
	return buildHintTexts(auxMotorEnabled)
end

local function resolveConfig(opts)
	if opts and opts.config ~= nil then
		return opts.config
	end
	local ok, mod = pcall(function()
		return require(script.Parent:WaitForChild("ShipConfig", 5))
	end)
	if ok and type(mod) == "table" then
		return mod
	end
	return nil
end

local function getGaramondFont()
	local ok, font = pcall(function()
		return Font.fromEnum(Enum.Font.Garamond)
	end)
	if ok then
		return font
	end
	return nil
end

local function styleLabel(label, font, color, textSize, text)
	label.BackgroundTransparency = 1
	label.BorderSizePixel = 0
	label.TextColor3 = color
	label.TextSize = textSize
	label.Text = text or ""
	label.TextXAlignment = Enum.TextXAlignment.Left
	label.TextYAlignment = Enum.TextYAlignment.Center
	label.RichText = false
	label.Font = Enum.Font.Garamond
	if font ~= nil then
		pcall(function()
			label.FontFace = font
		end)
	end
end

local function makeFrame(parent, name, position, size, color, transparency)
	local frame = Instance.new("Frame")
	frame.Name = name
	frame.Position = position
	frame.Size = size
	frame.BackgroundColor3 = color
	frame.BackgroundTransparency = transparency or 0
	frame.BorderSizePixel = 0
	frame.Parent = parent
	return frame
end

local function addCorner(parent, radius)
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0, radius)
	corner.Parent = parent
	return corner
end

local function addStroke(parent, color, thickness, transparency)
	local stroke = Instance.new("UIStroke")
	stroke.Color = color
	stroke.Thickness = thickness or 1
	stroke.Transparency = transparency or 0
	stroke.Parent = parent
	return stroke
end

function ShipHud.new(player, opts)
	opts = opts or {}
	local config = resolveConfig(opts)
	local self = setmetatable({}, ShipHud)
	self.player = player
	self.config = config
	self.started = false
	self.gui = nil
	self.strip = nil
	self.speedLabel = nil
	self.knotsLabel = nil
	self.headingLabel = nil
	self.heelWarn = nil
	self.stateLabel = nil
	self.hintLabel = nil
	self.stopHint = nil
	self.stopHintEnabled = false
	self.compassNeedle = nil
	self.rudderMarker = nil
	self.trimFill = nil
	self.windArrow = nil
	self.windSpeedLabel = nil
	self.compass = nil
	self.rudderBlock = nil
	self.trimBlock = nil
	self.windBlock = nil
	self.helmThrottle = nil
	self.helmRight = nil
	self.touchEntries = nil
	self.touch = nil
	self._touchOut = { Throttle = 0, Rudder = 0, SailTrim = 0, Brake = 0 }
	self.inputConns = nil
	self.state = "CaveIdle"
	self.helmActive = true

	local controlsCfg = (config and config.Controls) or {}
	self.auxMotorEnabled = controlsCfg.AuxMotorEnabled == true
	self.hintTexts = buildHintTexts(self.auxMotorEnabled)
	local stabilityCfg = (config and config.Stability) or {}
	self.heelDangerDeg = stabilityCfg.HeelDangerDeg or DEFAULT_HEEL_DANGER
	self.heelRedDeg = stabilityCfg.HeelRedDeg or (self.heelDangerDeg + DEFAULT_HEEL_RED_OFFSET)
	local hudCfg = (config and config.Hud) or {}
	local forceMobile = Workspace:GetAttribute("ShipHudForceMobile") == true
	local forceTouch = Workspace:GetAttribute("ShipHudForceTouch") == true
	self.mobile = (UserInputService.TouchEnabled and not UserInputService.KeyboardEnabled)
		or hudCfg.ForceMobileCollapse == true or forceMobile
	self.showTouchControls = self.mobile or hudCfg.TouchControlsOnHybrid == true or forceTouch
	return self
end

-- Stack the touch helm cluster above the compact strip on narrow portrait
-- viewports so the bottom-center instruments never overlap the controls.
function ShipHud:_applyTouchLayout()
	if self.helmRight == nil then
		return
	end
	local cam = Workspace.CurrentCamera
	local vp = cam and cam.ViewportSize or Vector2.new(1280, 720)
	local stack = self.mobile and vp.X < 560 and (vp.Y > vp.X * 1.05 or vp.X < 520)
	if stack then
		if self.helmThrottle ~= nil then
			self.helmThrottle.Position = UDim2.new(0, 12, 1, -72)
		end
		self.helmRight.Position = UDim2.new(1, -12, 1, -72)
	else
		if self.helmThrottle ~= nil then
			self.helmThrottle.Position = UDim2.new(0, 12, 1, -12)
		end
		self.helmRight.Position = UDim2.new(1, -12, 1, -12)
	end
end

function ShipHud:_isReducedMotion()
	local player = self.player
	if player ~= nil and player:GetAttribute("TT_ReducedMotion") == true then
		return true
	end
	if Workspace:GetAttribute("TT_ReducedMotion") == true then
		return true
	end
	return false
end

-- Build helpers -----------------------------------------------------------------
function ShipHud:_buildCompass(strip, font)
	local compass = makeFrame(strip, "Compass", UDim2.new(0, 10, 0, 6), UDim2.new(0, 58, 0, 58), PALETTE.DarkWood, 0.04)
	compass.ClipsDescendants = true
	addCorner(compass, 29)
	addStroke(compass, PALETTE.AgedGold, 1.5, 0.2)
	self.compass = compass

	local function dirLabel(name, text, anchor, position, color)
		local lbl = Instance.new("TextLabel")
		lbl.Name = name
		lbl.AnchorPoint = anchor
		lbl.Position = position
		lbl.Size = UDim2.new(0, 18, 0, 12)
		styleLabel(lbl, font, color, 9, text)
		lbl.TextXAlignment = Enum.TextXAlignment.Center
		lbl.TextYAlignment = Enum.TextYAlignment.Center
		lbl.Parent = compass
		return lbl
	end
	dirLabel("North", "N", Vector2.new(0.5, 0), UDim2.new(0.5, 0, 0, 1), PALETTE.BrassBright)
	dirLabel("East", "E", Vector2.new(1, 0.5), UDim2.new(1, -1, 0.5, 0), PALETTE.ParchmentBase)
	dirLabel("South", "S", Vector2.new(0.5, 1), UDim2.new(0.5, 0, 1, -1), PALETTE.ParchmentBase)
	dirLabel("West", "W", Vector2.new(0, 0.5), UDim2.new(0, 1, 0.5, 0), PALETTE.ParchmentBase)

	local needle = Instance.new("Frame")
	needle.Name = "HeadingNeedle"
	needle.AnchorPoint = Vector2.new(0.5, 0.5)
	needle.Position = UDim2.new(0.5, 0, 0.5, 0)
	needle.Size = UDim2.new(0, 3, 0, 22)
	needle.BackgroundColor3 = PALETTE.Warn
	needle.BorderSizePixel = 0
	needle.Parent = compass
	addCorner(needle, 1)
	self.compassNeedle = needle

	local hub = makeFrame(compass, "Hub", UDim2.new(0.5, -3, 0.5, -3), UDim2.new(0, 6, 0, 6), PALETTE.BrassBright, 0)
	addCorner(hub, 3)
end

function ShipHud:_buildSpeed(strip, font)
	local speedLabel = Instance.new("TextLabel")
	speedLabel.Name = "SpeedLabel"
	speedLabel.Position = UDim2.new(0, 78, 0, 3)
	speedLabel.Size = UDim2.new(0, 114, 0, 26)
	styleLabel(speedLabel, font, PALETTE.ParchmentBase, 18, "0.0 studs/s")
	speedLabel.Parent = strip
	self.speedLabel = speedLabel

	local knotsLabel = Instance.new("TextLabel")
	knotsLabel.Name = "KnotsLabel"
	knotsLabel.Position = UDim2.new(0, 78, 0, 28)
	knotsLabel.Size = UDim2.new(0, 110, 0, 16)
	styleLabel(knotsLabel, font, PALETTE.BrassBright, 12, "0.0 kn")
	knotsLabel.Parent = strip
	self.knotsLabel = knotsLabel

	local headingLabel = Instance.new("TextLabel")
	headingLabel.Name = "HeadingLabel"
	headingLabel.Position = UDim2.new(0, 78, 0, 43)
	headingLabel.Size = UDim2.new(0, 110, 0, 15)
	styleLabel(headingLabel, font, PALETTE.ParchmentBase, 11, "HDG 000°")
	headingLabel.TextTransparency = 0.15
	headingLabel.Parent = strip
	self.headingLabel = headingLabel
end

function ShipHud:_buildRudder(strip, font)
	local block = makeFrame(strip, "RudderBlock", UDim2.new(0, 196, 0, 7), UDim2.new(0, 92, 0, 32), PALETTE.DarkWood, 1)
	self.rudderBlock = block

	local title = Instance.new("TextLabel")
	title.Name = "RudderTitle"
	title.Position = UDim2.new(0, 0, 0, 0)
	title.Size = UDim2.new(0, 92, 0, 11)
	styleLabel(title, font, PALETTE.AgedGold, 9, "RUDDER")
	title.TextXAlignment = Enum.TextXAlignment.Center
	title.Parent = block

	local track = makeFrame(block, "RudderTrack", UDim2.new(0, 0, 0, 17), UDim2.new(0, 92, 0, 8), PALETTE.WoodLight, 0)
	addCorner(track, 3)
	addStroke(track, PALETTE.AgedGold, 1, 0.55)

	local center = makeFrame(track, "Center", UDim2.new(0.5, 0, 0, -3), UDim2.new(0, 1, 0, 14), PALETTE.AgedGold, 0.45)
	center.AnchorPoint = Vector2.new(0.5, 0)
	center.Position = UDim2.new(0.5, 0, 0, -3)

	local marker = makeFrame(track, "RudderMarker", UDim2.new(0.5, -2, 0.5, -7), UDim2.new(0, 4, 0, 14), PALETTE.BrassBright, 0)
	marker.AnchorPoint = Vector2.new(0.5, 0.5)
	addCorner(marker, 2)
	self.rudderMarker = marker
end

function ShipHud:_buildTrim(strip, font)
	local block = makeFrame(strip, "TrimBlock", UDim2.new(0, 196, 0, 42), UDim2.new(0, 92, 0, 34), PALETTE.DarkWood, 1)
	self.trimBlock = block

	local easeLabel = Instance.new("TextLabel")
	easeLabel.Name = "EasedLabel"
	easeLabel.Position = UDim2.new(0, 0, 0, 0)
	easeLabel.Size = UDim2.new(0, 44, 0, 11)
	styleLabel(easeLabel, font, PALETTE.ParchmentBase, 8, "EASED")
	easeLabel.TextTransparency = 0.2
	easeLabel.Parent = block

	local trimmedLabel = Instance.new("TextLabel")
	trimmedLabel.Name = "TrimmedLabel"
	trimmedLabel.Position = UDim2.new(0, 48, 0, 0)
	trimmedLabel.Size = UDim2.new(0, 44, 0, 11)
	styleLabel(trimmedLabel, font, PALETTE.BrassBright, 8, "TRIMMED")
	trimmedLabel.TextXAlignment = Enum.TextXAlignment.Right
	trimmedLabel.Parent = block

	local track = makeFrame(block, "TrimTrack", UDim2.new(0, 0, 0, 18), UDim2.new(0, 92, 0, 8), PALETTE.WoodLight, 0)
	addCorner(track, 3)
	addStroke(track, PALETTE.AgedGold, 1, 0.55)

	local fill = makeFrame(track, "TrimFill", UDim2.new(0, 1, 0, 1), UDim2.new(0.5, 0, 0, 6), PALETTE.AgedGold, 0.1)
	fill.AnchorPoint = Vector2.new(0, 0.5)
	fill.Position = UDim2.new(0, 1, 0.5, 0)
	addCorner(fill, 2)
	self.trimFill = fill
end

function ShipHud:_buildWind(strip, font)
	local block = makeFrame(strip, "WindBlock", UDim2.new(0, 296, 0, 6), UDim2.new(0, 64, 0, 58), PALETTE.DarkWood, 1)
	self.windBlock = block

	local title = Instance.new("TextLabel")
	title.Name = "WindTitle"
	title.Position = UDim2.new(0, 0, 0, 0)
	title.Size = UDim2.new(0, 64, 0, 11)
	styleLabel(title, font, PALETTE.AgedGold, 9, "WIND")
	title.TextXAlignment = Enum.TextXAlignment.Center
	title.Parent = block

	local arrow = Instance.new("TextLabel")
	arrow.Name = "WindArrow"
	arrow.AnchorPoint = Vector2.new(0.5, 0.5)
	arrow.Position = UDim2.new(0.5, 0, 0, 30)
	arrow.Size = UDim2.new(0, 26, 0, 26)
	styleLabel(arrow, font, PALETTE.ParchmentBase, 20, "▲")
	arrow.TextXAlignment = Enum.TextXAlignment.Center
	arrow.TextYAlignment = Enum.TextYAlignment.Center
	arrow.Parent = block
	self.windArrow = arrow

	local speedLabel = Instance.new("TextLabel")
	speedLabel.Name = "WindSpeedLabel"
	speedLabel.Position = UDim2.new(0, 0, 0, 43)
	speedLabel.Size = UDim2.new(0, 64, 0, 14)
	styleLabel(speedLabel, font, PALETTE.BrassBright, 10, "0.0")
	speedLabel.TextXAlignment = Enum.TextXAlignment.Center
	speedLabel.Parent = block
	self.windSpeedLabel = speedLabel
end

function ShipHud:_buildButton(parent, name, text, position, size, field, font)
	local button = Instance.new("TextButton")
	button.Name = name
	button.Position = position
	button.Size = size
	button.BackgroundColor3 = PALETTE.DarkWood
	button.BackgroundTransparency = 0.12
	button.BorderSizePixel = 0
	button.AutoButtonColor = false
	button.TextColor3 = PALETTE.ParchmentBase
	button.TextSize = 13
	button.TextWrapped = true
	button.Text = text
	button.Font = Enum.Font.Garamond
	button.ZIndex = 5
	if font ~= nil then
		pcall(function()
			button.FontFace = font
		end)
	end
	button.Parent = parent
	addCorner(button, 8)
	addStroke(button, PALETTE.AgedGold, 1.5, 0.25)
	self.touchEntries[field] = {
		field = field,
		ids = {},
		button = button,
	}
	return button
end

function ShipHud:_setTouchField(entry, id, pressed)
	if entry == nil then
		return
	end
	if pressed then
		if id ~= nil then
			entry.ids[id] = true
		end
	elseif id ~= nil then
		entry.ids[id] = nil
	end
	local any = false
	for _ in pairs(entry.ids) do
		any = true
		break
	end
	if self.touch ~= nil then
		self.touch[entry.field] = any
	end
	if any then
		entry.button.BackgroundColor3 = PALETTE.AgedGold
		entry.button.BackgroundTransparency = 0.05
		entry.button.TextColor3 = PALETTE.DarkWood
	else
		entry.button.BackgroundColor3 = PALETTE.DarkWood
		entry.button.BackgroundTransparency = 0.12
		entry.button.TextColor3 = PALETTE.ParchmentBase
	end
end

function ShipHud:_releaseAllTouch()
	if self.touchEntries == nil then
		return
	end
	for _, entry in pairs(self.touchEntries) do
		table.clear(entry.ids)
		entry.button.BackgroundColor3 = PALETTE.DarkWood
		entry.button.BackgroundTransparency = 0.12
		entry.button.TextColor3 = PALETTE.ParchmentBase
	end
	if self.touch ~= nil then
		self.touch.throttleUp = false
		self.touch.throttleDown = false
		self.touch.rudderLeft = false
		self.touch.rudderRight = false
		self.touch.trimUp = false
		self.touch.trimDown = false
		self.touch.brake = false
		self.touch.leaveHelm = false
	end
end

function ShipHud:_buildTouchHelm(gui, font)
	self.touch = {
		throttleUp = false,
		throttleDown = false,
		rudderLeft = false,
		rudderRight = false,
		trimUp = false,
		trimDown = false,
		brake = false,
		leaveHelm = false,
	}
	self.touchEntries = {}

	if self.auxMotorEnabled then
		local throttleFrame = makeFrame(gui, "HelmThrottle", UDim2.new(0, 12, 1, -12), UDim2.new(0, 72, 0, 154), PALETTE.DarkWood, 1)
		throttleFrame.AnchorPoint = Vector2.new(0, 1)
		throttleFrame.ZIndex = 4
		self.helmThrottle = throttleFrame
		self:_buildButton(throttleFrame, "ThrottleUp", "▲\nAHEAD", UDim2.new(0, 0, 0, 0), UDim2.new(0, 72, 0, 74), "throttleUp", font)
		self:_buildButton(throttleFrame, "ThrottleDown", "▼\nASTERN", UDim2.new(0, 0, 0, 80), UDim2.new(0, 72, 0, 74), "throttleDown", font)
	end

	local rightFrame = makeFrame(gui, "HelmRight", UDim2.new(1, -12, 1, -12), UDim2.new(0, 148, 0, 196), PALETTE.DarkWood, 1)
	rightFrame.AnchorPoint = Vector2.new(1, 1)
	rightFrame.ZIndex = 4
	self.helmRight = rightFrame
	self:_buildButton(rightFrame, "RudderLeft", "◀\nPORT", UDim2.new(0, 0, 0, 0), UDim2.new(0, 72, 0, 62), "rudderLeft", font)
	self:_buildButton(rightFrame, "RudderRight", "▶\nSTBD", UDim2.new(0, 76, 0, 0), UDim2.new(0, 72, 0, 62), "rudderRight", font)
	self:_buildButton(rightFrame, "TrimDown", "EASE −", UDim2.new(0, 0, 0, 66), UDim2.new(0, 72, 0, 44), "trimDown", font)
	self:_buildButton(rightFrame, "TrimUp", "TRIM +", UDim2.new(0, 76, 0, 66), UDim2.new(0, 72, 0, 44), "trimUp", font)
	self:_buildButton(rightFrame, "Brake", "BRAKE", UDim2.new(0, 0, 0, 114), UDim2.new(0, 148, 0, 40), "brake", font)
	self:_buildButton(rightFrame, "LeaveHelm", "LEAVE HELM", UDim2.new(0, 0, 0, 158), UDim2.new(0, 148, 0, 34), "leaveHelm", font)

	local conns = {}
	for field, entry in pairs(self.touchEntries) do
		local button = entry.button
		table.insert(conns, button.InputBegan:Connect(function(input)
			local t = input.UserInputType
			if t == Enum.UserInputType.MouseButton1 or t == Enum.UserInputType.Touch then
				self:_setTouchField(entry, input, true)
			end
		end))
		table.insert(conns, button.InputEnded:Connect(function(input)
			self:_setTouchField(entry, input, false)
		end))
		table.insert(conns, button.MouseLeave:Connect(function()
			-- Touch drags keep firing InputEnded on their input object; mouse leave
			-- clears hover presses only. Do not cancel an active touch here.
			local hadMouse = false
			for id in pairs(entry.ids) do
				if typeof(id) == "Instance" and id.UserInputType == Enum.UserInputType.MouseButton1 then
					entry.ids[id] = nil
					hadMouse = true
				end
			end
			if hadMouse then
				self:_setTouchField(entry, nil, false)
			end
		end))
	end
	table.insert(conns, UserInputService.InputEnded:Connect(function(input)
		if self.touchEntries == nil then
			return
		end
		for _, entry in pairs(self.touchEntries) do
			if entry.ids[input] ~= nil then
				self:_setTouchField(entry, input, false)
			end
		end
	end))
	if self.player ~= nil then
		table.insert(conns, self.player.CharacterAdded:Connect(function()
			self:_releaseAllTouch()
		end))
	end
	return conns
end

function ShipHud:start()
	if self.started then
		return
	end
	local player = self.player
	if player == nil then
		return
	end
	local playerGui = player:FindFirstChildOfClass("PlayerGui") or player:WaitForChild("PlayerGui", 10)
	if playerGui == nil then
		return
	end
	self.started = true

	local existing = playerGui:FindFirstChild("ShipHudGui")
	if existing ~= nil then
		pcall(function()
			existing:Destroy()
		end)
	end

	local font = getGaramondFont()
	local reduced = self:_isReducedMotion()
	local mobile = self.mobile == true

	local gui = Instance.new("ScreenGui")
	gui.Name = "ShipHudGui"
	gui.DisplayOrder = 30
	gui.ResetOnSpawn = false
	gui.IgnoreGuiInset = true
	gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
	gui.Parent = playerGui
	self.gui = gui

	local strip = Instance.new("Frame")
	strip.Name = "Strip"
	strip.AnchorPoint = Vector2.new(0.5, 1)
	strip.Position = UDim2.new(0.5, 0, 1, if mobile then -8 else -12)
	strip.Size = UDim2.new(0, if mobile then 196 else 556, 0, if mobile then 54 else 88)
	strip.BackgroundColor3 = PALETTE.DarkWood
	strip.BackgroundTransparency = if reduced then 0.04 else 0.12
	strip.BorderSizePixel = 0
	strip.Parent = gui
	self.strip = strip
	local stripScale = Instance.new("UIScale")
	stripScale.Name = "StripScale"
	stripScale.Scale = if mobile then 1 else 0.82
	stripScale.Parent = strip
	self.stripScale = stripScale
	self.hudCompact = false
	addCorner(strip, if mobile then 8 else 10)
	addStroke(strip, PALETTE.AgedGold, 1.5, 0.25)

	local accent = makeFrame(strip, "BrassAccent", UDim2.new(0.5, 0, 0, 0), UDim2.new(0, 64, 0, 2), PALETTE.AgedGold, 0.12)
	accent.AnchorPoint = Vector2.new(0.5, 0)
	addCorner(accent, 1)

	self:_buildCompass(strip, font)
	self:_buildSpeed(strip, font)
	self:_buildRudder(strip, font)
	self:_buildTrim(strip, font)
	self:_buildWind(strip, font)

	local heelWarn = Instance.new("TextLabel")
	heelWarn.Name = "HeelWarning"
	heelWarn.Position = UDim2.new(0, 368, 0, 6)
	heelWarn.Size = UDim2.new(0, 180, 0, 20)
	styleLabel(heelWarn, font, PALETTE.Amber, 15, "HEEL 0°")
	heelWarn.TextXAlignment = Enum.TextXAlignment.Right
	heelWarn.Visible = false
	heelWarn.Parent = strip
	self.heelWarn = heelWarn

	local stateLabel = Instance.new("TextLabel")
	stateLabel.Name = "StateLabel"
	stateLabel.Position = UDim2.new(0, 368, 0, 26)
	stateLabel.Size = UDim2.new(0, 180, 0, 18)
	styleLabel(stateLabel, font, PALETTE.AgedGold, 11, self.state)
	stateLabel.TextXAlignment = Enum.TextXAlignment.Right
	stateLabel.TextTruncate = Enum.TextTruncate.AtEnd
	stateLabel.Parent = strip
	self.stateLabel = stateLabel

	local hintLabel = Instance.new("TextLabel")
	hintLabel.Name = "HintLabel"
	hintLabel.Position = UDim2.new(0, 12, 0, 66)
	hintLabel.Size = UDim2.new(0, 330, 0, 18)
	styleLabel(hintLabel, font, PALETTE.ParchmentBase, 11, STATE_HINTS.CaveIdle)
	hintLabel.TextTransparency = 0.22
	hintLabel.TextTruncate = Enum.TextTruncate.AtEnd
	hintLabel.Parent = strip
	self.hintLabel = hintLabel

	local stopHint = Instance.new("TextLabel")
	stopHint.Name = "StopHint"
	stopHint.Position = UDim2.new(0, 360, 0, 66)
	stopHint.Size = UDim2.new(0, 186, 0, 18)
	styleLabel(stopHint, font, PALETTE.BrassBright, 11, "")
	stopHint.TextXAlignment = Enum.TextXAlignment.Right
	stopHint.Visible = false
	stopHint.Parent = strip
	self.stopHint = stopHint
	self.stopHintEnabled = not mobile

	if mobile then
		self:_applyMobileLayout()
	end

	local conns = {}
	if self.showTouchControls then
		local touchConns = self:_buildTouchHelm(gui, font)
		for _, conn in ipairs(touchConns) do
			table.insert(conns, conn)
		end
		self:_applyTouchLayout()
		local cam = Workspace.CurrentCamera
		if cam ~= nil then
			local okVp, vpConn = pcall(function()
				return cam:GetPropertyChangedSignal("ViewportSize"):Connect(function()
					self:_applyTouchLayout()
				end)
			end)
			if okVp and vpConn ~= nil then
				table.insert(conns, vpConn)
			end
		end
	end
	table.insert(conns, UserInputService.WindowFocusReleased:Connect(function()
		self:_releaseAllTouch()
	end))
	local okInputSignal, inputConn = pcall(function()
		return UserInputService.LastInputTypeChanged:Connect(function()
			self:_refreshHint()
		end)
	end)
	if okInputSignal and inputConn ~= nil then
		table.insert(conns, inputConn)
	end
	self.inputConns = conns

	-- Initial QA attributes.
	gui:SetAttribute("ShipHudMobile", mobile)
	gui:SetAttribute("ShipHudState", self.state)
	gui:SetAttribute("ShipHudSpeed", 0)
	gui:SetAttribute("ShipHudKnots", 0)
	gui:SetAttribute("ShipHudHeading", 0)
	gui:SetAttribute("ShipHudHeel", 0)
	gui:SetAttribute("ShipHudHeelWarning", "none")
	gui:SetAttribute("ShipHudRudder", 0)
	gui:SetAttribute("ShipHudSailTrim", 0)
	gui:SetAttribute("ShipHudWindSpeed", 0)
	gui:SetAttribute("ShipHudWindAngle", 0)
	gui:SetAttribute("ShipHudTouchControls", self.showTouchControls == true)
	gui:SetAttribute("ShipHudHelmActive", self.helmActive == true)

	self:setState(self.state)

	local coordinator = getHudCoordinator()
	if coordinator ~= nil then
		local ok, unsubscribe = pcall(function()
			return coordinator:subscribe(function(state)
				self:_applyCoordinatorState(state)
			end)
		end)
		if ok and type(unsubscribe) == "function" then
			self._coordinatorUnsubscribe = unsubscribe
		end
		local okState, current = pcall(function()
			return coordinator:getState()
		end)
		if okState and type(current) == "table" then
			self:_applyCoordinatorState(current)
		end
	end
	self:_applyHelmVisibility()
end

function ShipHud:_applyMobileLayout()
	local compass = self.compass
	if compass ~= nil then
		compass.Position = UDim2.new(0, 6, 0, 5)
		compass.Size = UDim2.new(0, 44, 0, 44)
		for _, child in ipairs(compass:GetChildren()) do
			if child:IsA("UICorner") then
				child.CornerRadius = UDim.new(0, 22)
			elseif child:IsA("TextLabel") then
				child.TextSize = 8
				child.Size = UDim2.new(0, 16, 0, 10)
			elseif child.Name == "HeadingNeedle" then
				child.Size = UDim2.new(0, 2, 0, 16)
			end
		end
	end
	if self.speedLabel ~= nil then
		self.speedLabel.Position = UDim2.new(0, 54, 0, 3)
		self.speedLabel.Size = UDim2.new(0, 138, 0, 24)
		self.speedLabel.TextSize = 16
	end
	if self.knotsLabel ~= nil then
		self.knotsLabel.Position = UDim2.new(0, 54, 0, 26)
		self.knotsLabel.Size = UDim2.new(0, 138, 0, 15)
		self.knotsLabel.TextSize = 11
	end
	if self.headingLabel ~= nil then
		self.headingLabel.Visible = false
	end
	if self.rudderBlock ~= nil then
		self.rudderBlock.Visible = false
	end
	if self.trimBlock ~= nil then
		self.trimBlock.Visible = false
	end
	if self.windBlock ~= nil then
		self.windBlock.Visible = false
	end
	if self.stateLabel ~= nil then
		self.stateLabel.Visible = false
	end
	if self.hintLabel ~= nil then
		self.hintLabel.Visible = false
	end
	if self.stopHint ~= nil then
		self.stopHint.Visible = false
	end
	self.stopHintEnabled = false
	if self.heelWarn ~= nil then
		self.heelWarn.AnchorPoint = Vector2.new(0.5, 1)
		self.heelWarn.Position = UDim2.new(0.5, 0, 0, -3)
		self.heelWarn.Size = UDim2.new(0, 160, 0, 18)
		self.heelWarn.TextXAlignment = Enum.TextXAlignment.Center
		self.heelWarn.TextSize = 14
	end
end

function ShipHud:setState(state)
	if type(state) ~= "string" then
		return
	end
	self.state = state
	if self.stateLabel ~= nil then
		self.stateLabel.Text = state
	end
	self:_refreshHint()
	self:_applyHelmVisibility()
	if self.gui ~= nil then
		self.gui:SetAttribute("ShipHudState", state)
	end
end

function ShipHud:_helmControlHint(): string
	local texts = self.hintTexts or buildHintTexts(self.auxMotorEnabled == true)
	local last = UserInputService:GetLastInputType()
	if last == Enum.UserInputType.Gamepad1 or last == Enum.UserInputType.Gamepad2
		or last == Enum.UserInputType.Gamepad3 or last == Enum.UserInputType.Gamepad4 then
		return texts.Gamepad
	end
	if last == Enum.UserInputType.Touch then
		return texts.Touch
	end
	return texts.Keyboard
end

function ShipHud:_refreshHint()
	local hint = self.hintLabel
	if hint == nil then
		return
	end
	if self.state == "NormalSailing" then
		if self.helmActive then
			hint.Text = self:_helmControlHint()
		else
			hint.Text = if self.mobile then WALK_HINT_MOBILE else WALK_HINT_DESKTOP
		end
	else
		local texts = self.hintTexts or buildHintTexts(self.auxMotorEnabled == true)
		hint.Text = texts.StateHints[self.state] or self.state
	end
end

-- Hides helm-only instrument bars, touch cluster and brake hint while the
-- player is walking the deck (NormalSailing with HelmActive=false); compass,
-- speed and state stay readable.
function ShipHud:_applyHelmVisibility()
	local compact = self.hudCompact == true
	local showHelm = self.helmActive ~= false or self.state ~= "NormalSailing"
	local showBars = showHelm and not self.mobile and not compact
	if self.helmThrottle ~= nil then
		self.helmThrottle.Visible = self.helmActive and not compact
	end
	if self.helmRight ~= nil then
		self.helmRight.Visible = self.helmActive and not compact
	end
	if self.rudderBlock ~= nil then
		self.rudderBlock.Visible = showBars
	end
	if self.trimBlock ~= nil then
		self.trimBlock.Visible = showBars
	end
	if self.windBlock ~= nil then
		self.windBlock.Visible = showBars
	end
	if self.stateLabel ~= nil then
		self.stateLabel.Visible = not compact and not self.mobile
	end
	if self.hintLabel ~= nil then
		self.hintLabel.Visible = not compact and not self.mobile and not (self.state == "NormalSailing" and self.helmActive)
	end
	if self.stopHint ~= nil then
		if compact or not showHelm then
			self.stopHint.Visible = false
		end
	end
	if self.strip ~= nil and not self.mobile then
		if compact then
			self.strip.Size = UDim2.new(0, 228, 0, 64)
			if self.stripScale ~= nil then
				self.stripScale.Scale = 0.78
			end
		else
			self.strip.Size = UDim2.new(0, 556, 0, 88)
			if self.stripScale ~= nil then
				self.stripScale.Scale = 0.82
			end
		end
	end
end

function ShipHud:_applyCoordinatorState(state)
	if type(state) ~= "table" then
		return
	end
	local compact = state.CompactShipHud == true or state.ModalOpen == true
	if self.hudCompact == compact then
		return
	end
	self.hudCompact = compact
	self:_applyHelmVisibility()
	if self.gui ~= nil then
		self.gui:SetAttribute("ShipHudCompact", compact)
	end
end

-- Shows / hides the helm controls with helm occupancy; while walking the
-- hidden controls never intercept touch camera drags.
function ShipHud:setHelmActive(active)
	active = active == true
	if self.gui ~= nil then
		self.gui:SetAttribute("ShipHudHelmActive", active)
	end
	if self.helmActive == active then
		return
	end
	self.helmActive = active
	if not active then
		self:_releaseAllTouch()
	end
	self:_applyHelmVisibility()
	self:_refreshHint()
end

function ShipHud:update(data)
	if not self.started or self.gui == nil or type(data) ~= "table" then
		return
	end
	local speed = tonumber(data.Speed or data.speed) or 0
	local heading = tonumber(data.Heading or data.heading) or 0
	local heel = tonumber(data.Heel or data.heel) or 0
	local rudder = math.clamp(tonumber(data.Rudder or data.rudder) or 0, -1, 1)
	local trim = math.clamp(tonumber(data.SailTrim or data.sailTrim) or 0, -1, 1)
	local windAngle = tonumber(data.WindAngle or data.windAngle) or 0
	local windSpeed = tonumber(data.WindSpeed or data.windSpeed) or 0
	local brake = math.clamp(tonumber(data.Brake or data.brake) or 0, 0, 1)
	local state = data.State or data.state
	if type(state) == "string" and state ~= self.state then
		self:setState(state)
	end
	if type(data.HelmActive) == "boolean" then
		self:setHelmActive(data.HelmActive)
	end

	-- Navigational heading: 0 = North (-Z), 90 = East (+X).
	local navHeading = ((-heading) % 360 + 360) % 360
	local knots = speed * STUDS_TO_KNOTS

	if self.speedLabel ~= nil then
		self.speedLabel.Text = string.format("%.1f studs/s", speed)
	end
	if self.knotsLabel ~= nil then
		self.knotsLabel.Text = string.format("%.1f kn", knots)
	end
	if self.headingLabel ~= nil then
		local deg = math.floor(navHeading + 0.5) % 360
		self.headingLabel.Text = string.format("HDG %03d°", deg)
	end
	if self.compassNeedle ~= nil then
		self.compassNeedle.Rotation = navHeading
	end
	if self.rudderMarker ~= nil then
		self.rudderMarker.Position = UDim2.new(0.5 + rudder * 0.46, 0, 0.5, 0)
	end
	if self.trimFill ~= nil then
		local frac = math.clamp((trim + 1) * 0.5, 0.05, 1)
		self.trimFill.Size = UDim2.new(frac, 0, 0, 6)
	end
	if self.windArrow ~= nil then
		self.windArrow.Rotation = windAngle % 360
	end
	if self.windSpeedLabel ~= nil then
		self.windSpeedLabel.Text = string.format("%.1f", windSpeed)
	end

	local heelState = "none"
	if self.heelWarn ~= nil then
		local absHeel = math.abs(heel)
		if absHeel > self.heelDangerDeg then
			local isRed = absHeel >= self.heelRedDeg
			heelState = if isRed then "red" else "amber"
			self.heelWarn.Visible = true
			self.heelWarn.TextColor3 = if isRed then PALETTE.Red else PALETTE.Amber
			self.heelWarn.Text = string.format("HEEL %d°", math.floor(absHeel + 0.5))
		elseif self.heelWarn.Visible then
			self.heelWarn.Visible = false
		end
	end

	if self.stopHint ~= nil and self.stopHintEnabled then
		if not self.helmActive and self.state == "NormalSailing" then
			self.stopHint.Text = ""
			self.stopHint.Visible = false
		else
			local stopText = ""
			if brake > 0.5 then
				stopText = "BRAKE HELD"
			elseif speed < 0.35 then
				stopText = "ANCHOR HOLD"
			end
			self.stopHint.Text = stopText
			self.stopHint.Visible = stopText ~= ""
		end
	end

	local gui = self.gui
	gui:SetAttribute("ShipHudSpeed", speed)
	gui:SetAttribute("ShipHudKnots", knots)
	gui:SetAttribute("ShipHudHeading", navHeading)
	gui:SetAttribute("ShipHudHeel", heel)
	gui:SetAttribute("ShipHudHeelWarning", heelState)
	gui:SetAttribute("ShipHudRudder", rudder)
	gui:SetAttribute("ShipHudSailTrim", trim)
	gui:SetAttribute("ShipHudWindSpeed", windSpeed)
	gui:SetAttribute("ShipHudWindAngle", windAngle)
	gui:SetAttribute("ShipHudBrake", brake)
end

function ShipHud:clearTouchInput()
	self:_releaseAllTouch()
end

function ShipHud:getTouchInput()
	local out = self._touchOut
	local t = self.touch
	if t == nil or not self.started then
		out.Throttle = 0
		out.Rudder = 0
		out.SailTrim = 0
		out.Brake = 0
		out.LeaveHelm = false
		return out
	end
	out.Throttle = if self.auxMotorEnabled then (if t.throttleUp then 1 else 0) - (if t.throttleDown then 1 else 0) else 0
	out.Rudder = (if t.rudderRight then 1 else 0) - (if t.rudderLeft then 1 else 0)
	out.SailTrim = (if t.trimUp then 1 else 0) - (if t.trimDown then 1 else 0)
	out.Brake = if t.brake then 1 else 0
	out.LeaveHelm = t.leaveHelm == true
	return out
end

function ShipHud:_insideRect(inst, pos, margin)
	if inst == nil or pos == nil or inst.Visible == false then
		return false
	end
	local absPos = inst.AbsolutePosition
	local absSize = inst.AbsoluteSize
	margin = margin or 0
	return pos.X >= absPos.X - margin
		and pos.X <= absPos.X + absSize.X + margin
		and pos.Y >= absPos.Y - margin
		and pos.Y <= absPos.Y + absSize.Y + margin
end

-- Designated camera drag region: everything except the instrument strip, the
-- helm cluster rects and (on mobile) the reserved bottom control band.
function ShipHud:isCameraTouchAllowed(pos)
	if not self.started or self.gui == nil or pos == nil then
		return false
	end
	if self:_insideRect(self.strip, pos, 8) then
		return false
	end
	if self:_insideRect(self.helmThrottle, pos, 8) then
		return false
	end
	if self:_insideRect(self.helmRight, pos, 8) then
		return false
	end
	local screenSize = nil
	local cam = Workspace.CurrentCamera
	if cam ~= nil then
		screenSize = cam.ViewportSize
	end
	if (screenSize == nil or screenSize.Y <= 0) and self.gui ~= nil then
		screenSize = self.gui.AbsoluteSize
	end
	if screenSize ~= nil and screenSize.Y > 0 then
		local baseReserved = if self.mobile then 70 else 112
		local helmReserved = if self.mobile then 216 else 210
		local reserved = if self.helmActive and self.showTouchControls then helmReserved else baseReserved
		if pos.Y >= screenSize.Y - reserved then
			return false
		end
	end
	return true
end

function ShipHud:stop()
	self.started = false
	self:_releaseAllTouch()
	if type(self._coordinatorUnsubscribe) == "function" then
		pcall(self._coordinatorUnsubscribe)
		self._coordinatorUnsubscribe = nil
	end
	local conns = self.inputConns
	self.inputConns = nil
	if conns ~= nil then
		for _, conn in ipairs(conns) do
			pcall(function()
				conn:Disconnect()
			end)
		end
	end
	if self.gui ~= nil then
		pcall(function()
			self.gui:Destroy()
		end)
		self.gui = nil
	end
	self.strip = nil
	self.speedLabel = nil
	self.knotsLabel = nil
	self.headingLabel = nil
	self.heelWarn = nil
	self.stateLabel = nil
	self.hintLabel = nil
	self.stopHint = nil
	self.stopHintEnabled = false
	self.compassNeedle = nil
	self.rudderMarker = nil
	self.trimFill = nil
	self.windArrow = nil
	self.windSpeedLabel = nil
	self.compass = nil
	self.rudderBlock = nil
	self.trimBlock = nil
	self.windBlock = nil
	self.helmThrottle = nil
	self.helmRight = nil
	self.touchEntries = nil
	self.touch = nil
end

return ShipHud
