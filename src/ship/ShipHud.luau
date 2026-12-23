--!nonstrict
--[[
ShipHud - minimal themed bottom-center ship status strip.

ScreenGui "ShipHudGui" (DisplayOrder 30, ResetOnSpawn false) with a small
parchment / dark wood / brass strip:
  palette: ParchmentBase #D8C8A4, DarkWood #241B18, AgedGold #9A702F
  Garamond serif font (fcall Font.fromEnum(Enum.Font.Garamond), fallback .Font)
Shows speed in knots (speed * 0.28 * 1.944), heading degrees, intro/sailing
state and control hints, plus a heel warning above 28 degrees.
Unobtrusive; no motion effects when reduced motion is active.

API: new(player, opts) / start() / stop() / setState(state) / update(data)
     data = { Speed = studs/s, Heading = deg, Heel = deg, State = string }
]]

local Workspace = game:GetService("Workspace")

local ShipHud = {}
ShipHud.__index = ShipHud

local PALETTE = {
	ParchmentBase = Color3.fromRGB(0xD8, 0xC8, 0xA4),
	DarkWood = Color3.fromRGB(0x24, 0x1B, 0x18),
	AgedGold = Color3.fromRGB(0x9A, 0x70, 0x2F),
	Warn = Color3.fromRGB(0xC2, 0x5B, 0x3A),
}

local STUDS_TO_KNOTS = 0.28 * 1.944
local DEFAULT_HEEL_DANGER = 28

local STATE_HINTS = {
	CaveIdle = "W/S throttle · A/D rudder · Q/E sails · Space brake",
	TransitStarted = "Entering the waterfall…",
	BowEntersWaterfall = "Hold on!",
	HullInsideCurtain = "Inside the curtain…",
	SternClearsWaterfall = "Stern cleared!",
	WorldReveal = "The storm opens ahead…",
	NormalSailing = "W/S throttle · A/D rudder · Q/E sails · Space brake",
}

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

function ShipHud.new(player, opts)
	opts = opts or {}
	local config = resolveConfig(opts)
	local self = setmetatable({}, ShipHud)
	self.player = player
	self.config = config
	self.started = false
	self.gui = nil
	self.speedLabel = nil
	self.headingLabel = nil
	self.heelWarn = nil
	self.stateLabel = nil
	self.hintLabel = nil
	self.state = "CaveIdle"
	self.heelDangerDeg = (config and config.Stability and config.Stability.HeelDangerDeg) or DEFAULT_HEEL_DANGER
	return self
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
	strip.Position = UDim2.new(0.5, 0, 1, -16)
	strip.Size = UDim2.new(0, 344, 0, 62)
	strip.BackgroundColor3 = PALETTE.DarkWood
	strip.BackgroundTransparency = if reduced then 0.05 else 0.12
	strip.BorderSizePixel = 0
	strip.Parent = gui

	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0, 8)
	corner.Parent = strip

	local stroke = Instance.new("UIStroke")
	stroke.Color = PALETTE.AgedGold
	stroke.Thickness = 1.5
	stroke.Transparency = 0.25
	stroke.Parent = strip

	local accent = Instance.new("Frame")
	accent.Name = "BrassAccent"
	accent.BackgroundColor3 = PALETTE.AgedGold
	accent.BackgroundTransparency = 0.15
	accent.BorderSizePixel = 0
	accent.AnchorPoint = Vector2.new(0.5, 0)
	accent.Position = UDim2.new(0.5, 0, 0, 0)
	accent.Size = UDim2.new(0, 60, 0, 2)
	accent.Parent = strip

	local speedLabel = Instance.new("TextLabel")
	speedLabel.Name = "SpeedLabel"
	speedLabel.Position = UDim2.new(0, 14, 0, 4)
	speedLabel.Size = UDim2.new(0, 102, 0, 30)
	styleLabel(speedLabel, font, PALETTE.ParchmentBase, 22, "0.0 kn")
	speedLabel.Parent = strip
	self.speedLabel = speedLabel

	local headingLabel = Instance.new("TextLabel")
	headingLabel.Name = "HeadingLabel"
	headingLabel.Position = UDim2.new(0, 120, 0, 4)
	headingLabel.Size = UDim2.new(0, 104, 0, 30)
	styleLabel(headingLabel, font, PALETTE.ParchmentBase, 20, "HDG 000°")
	headingLabel.Parent = strip
	self.headingLabel = headingLabel

	local heelWarn = Instance.new("TextLabel")
	heelWarn.Name = "HeelWarning"
	heelWarn.Position = UDim2.new(0, 228, 0, 4)
	heelWarn.Size = UDim2.new(0, 104, 0, 30)
	styleLabel(heelWarn, font, PALETTE.Warn, 16, "HEEL")
	heelWarn.TextXAlignment = Enum.TextXAlignment.Right
	heelWarn.Visible = false
	heelWarn.Parent = strip
	self.heelWarn = heelWarn

	local stateLabel = Instance.new("TextLabel")
	stateLabel.Name = "StateLabel"
	stateLabel.Position = UDim2.new(0, 14, 0, 34)
	stateLabel.Size = UDim2.new(0, 86, 0, 22)
	styleLabel(stateLabel, font, PALETTE.AgedGold, 13, self.state)
	stateLabel.TextTruncate = Enum.TextTruncate.AtEnd
	stateLabel.Parent = strip
	self.stateLabel = stateLabel

	local hintLabel = Instance.new("TextLabel")
	hintLabel.Name = "HintLabel"
	hintLabel.Position = UDim2.new(0, 104, 0, 34)
	hintLabel.Size = UDim2.new(0, 228, 0, 22)
	styleLabel(hintLabel, font, PALETTE.ParchmentBase, 12, STATE_HINTS.CaveIdle)
	hintLabel.TextColor3 = PALETTE.ParchmentBase
	hintLabel.TextTransparency = 0.25
	hintLabel.TextXAlignment = Enum.TextXAlignment.Right
	hintLabel.TextTruncate = Enum.TextTruncate.AtEnd
	hintLabel.Parent = strip
	self.hintLabel = hintLabel

	self:setState(self.state)
end

function ShipHud:setState(state)
	if type(state) ~= "string" then
		return
	end
	self.state = state
	if self.stateLabel ~= nil then
		self.stateLabel.Text = state
	end
	if self.hintLabel ~= nil then
		self.hintLabel.Text = STATE_HINTS[state] or state
	end
end

function ShipHud:update(data)
	if not self.started or self.gui == nil or type(data) ~= "table" then
		return
	end
	local speed = tonumber(data.Speed or data.speed) or 0
	local heading = tonumber(data.Heading or data.heading) or 0
	local heel = tonumber(data.Heel or data.heel) or 0
	local state = data.State or data.state
	if type(state) == "string" and state ~= self.state then
		self:setState(state)
	end

	local knots = speed * STUDS_TO_KNOTS
	if self.speedLabel ~= nil then
		self.speedLabel.Text = string.format("%.1f kn", knots)
	end
	if self.headingLabel ~= nil then
		local deg = math.floor(((heading % 360) + 360) % 360 + 0.5) % 360
		self.headingLabel.Text = string.format("HDG %03d°", deg)
	end
	if self.heelWarn ~= nil then
		local absHeel = math.abs(heel)
		if absHeel > self.heelDangerDeg then
			self.heelWarn.Visible = true
			self.heelWarn.Text = string.format("HEEL %d°", math.floor(absHeel + 0.5))
		elseif self.heelWarn.Visible then
			self.heelWarn.Visible = false
		end
	end
end

function ShipHud:stop()
	self.started = false
	if self.gui ~= nil then
		pcall(function()
			self.gui:Destroy()
		end)
		self.gui = nil
	end
	self.speedLabel = nil
	self.headingLabel = nil
	self.heelWarn = nil
	self.stateLabel = nil
	self.hintLabel = nil
end

return ShipHud
