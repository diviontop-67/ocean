--!strict
--[[
ContextualGuide - client tutorial cue panel. Shows one server-approved tip at a
time near the top of the screen with a Dismiss button; never blocks gameplay.
Dismissal sends TutorialDismiss(tipId); server persists TutorialSeen.
]]

local Players = game:GetService("Players")
local Workspace = game:GetService("Workspace")
local GuiService = game:GetService("GuiService")

local function currentTopInset(): number
	local ok, inset = pcall(function()
		return GuiService:GetGuiInset()
	end)
	if ok and inset ~= nil then
		return math.clamp((inset.Y or 0), 0, 200)
	end
	return 0
end

local function requireShared(name: string): any
	local ok, mod = pcall(function()
		if script == nil or script.Parent == nil or script.Parent.Parent == nil then
			return nil
		end
		local shared = script.Parent.Parent:FindFirstChild("GameplayShared")
		if shared == nil then
			return nil
		end
		return shared:FindFirstChild(name)
	end)
	if ok and mod ~= nil then
		local okReq, result = pcall(require, mod)
		if okReq then
			return result
		end
	end
	return nil
end

local TutorialCatalog = requireShared("TutorialCatalog")

local ContextualGuide = {}
ContextualGuide.__index = ContextualGuide

local PALETTE = {
	Parchment = Color3.fromRGB(216, 200, 164),
	Ink = Color3.fromRGB(41, 34, 27),
	Muted = Color3.fromRGB(91, 76, 56),
	DarkWood = Color3.fromRGB(36, 27, 24),
	Brass = Color3.fromRGB(201, 158, 82),
	Gold = Color3.fromRGB(214, 179, 108),
}

local function corner(parent: Instance, radius: number)
	local c = Instance.new("UICorner")
	c.CornerRadius = UDim.new(0, radius)
	c.Parent = parent
end

local function stroke(parent: Instance, color: Color3, thickness: number)
	local s = Instance.new("UIStroke")
	s.Color = color
	s.Thickness = thickness
	s.Parent = parent
end

function ContextualGuide.new(gui: Instance, remotes: any, player: Player)
	local self = setmetatable({}, ContextualGuide)
	self.gui = gui
	self.remotes = remotes
	self.player = player
	self.ActiveTipId = nil
	self.ExpiresAt = 0
	self.LastShownAt = 0
	self.CurrentHint = ""
	-- Reserve tutorial area below the toast row; top-center compact card.
	local frame = Instance.new("Frame")
	frame.Name = "TutorialCue"
	frame.AnchorPoint = Vector2.new(0.5, 0)
	frame.Position = UDim2.new(0.5, 0, 0, 112 + currentTopInset())
	frame.Size = UDim2.new(0, 380, 0, 98)
	frame.BackgroundColor3 = PALETTE.DarkWood
	frame.BackgroundTransparency = 0.08
	frame.BorderSizePixel = 0
	frame.Visible = false
	frame.Parent = gui
	corner(frame, 9)
	stroke(frame, PALETTE.Brass, 1.5)
	self.Frame = frame
	local scale = Instance.new("UIScale")
	scale.Name = "Scale"
	scale.Parent = frame
	self.Scale = scale

	local title = Instance.new("TextLabel")
	title.Name = "Title"
	title.BackgroundTransparency = 1
	title.Position = UDim2.new(0, 12, 0, 6)
	title.Size = UDim2.new(1, -80, 0, 20)
	title.Font = Enum.Font.Garamond
	title.TextSize = 15
	title.TextColor3 = PALETTE.Gold
	title.TextXAlignment = Enum.TextXAlignment.Left
	title.Text = ""
	title.Parent = frame
	self.TitleLabel = title

	local body = Instance.new("TextLabel")
	body.Name = "Body"
	body.BackgroundTransparency = 1
	body.Position = UDim2.new(0, 12, 0, 26)
	body.Size = UDim2.new(1, -24, 0, 38)
	body.Font = Enum.Font.Garamond
	body.TextSize = 13
	body.TextWrapped = true
	body.TextColor3 = PALETTE.Parchment
	body.TextXAlignment = Enum.TextXAlignment.Left
	body.TextYAlignment = Enum.TextYAlignment.Top
	body.Text = ""
	body.Parent = frame
	self.BodyLabel = body

	local hint = Instance.new("TextLabel")
	hint.Name = "Hint"
	hint.BackgroundTransparency = 1
	hint.Position = UDim2.new(0, 12, 0, 68)
	hint.Size = UDim2.new(1, -24, 0, 22)
	hint.Font = Enum.Font.Garamond
	hint.TextSize = 10
	hint.TextWrapped = true
	hint.TextColor3 = PALETTE.Brass
	hint.TextXAlignment = Enum.TextXAlignment.Left
	hint.TextYAlignment = Enum.TextYAlignment.Top
	hint.Text = ""
	hint.Parent = frame
	self.HintLabel = hint

	local dismiss = Instance.new("TextButton")
	dismiss.Name = "Dismiss"
	dismiss.Position = UDim2.new(1, -64, 0, 6)
	dismiss.Size = UDim2.new(0, 52, 0, 24)
	dismiss.BackgroundColor3 = PALETTE.Brass
	dismiss.BorderSizePixel = 0
	dismiss.AutoButtonColor = true
	dismiss.Selectable = true
	dismiss.Font = Enum.Font.Garamond
	dismiss.TextSize = 12
	dismiss.TextColor3 = PALETTE.DarkWood
	dismiss.Text = "GOT IT"
	dismiss.Parent = frame
	corner(dismiss, 6)
	dismiss.Activated:Connect(function()
		self:Dismiss()
	end)
	self.DismissButton = dismiss

	if remotes ~= nil and remotes.TutorialCue ~= nil then
		remotes.TutorialCue.OnClientEvent:Connect(function(payload)
			self:Show(payload)
		end)
	end
	return self
end

function ContextualGuide:Show(payload: any): boolean
	if type(payload) ~= "table" then
		return false
	end
	local tipId = payload.TipId
	if type(tipId) ~= "string" or #tipId < 1 or #tipId > 48 then
		return false
	end
	local now = os.clock()
	if now - self.LastShownAt < 0.5 then
		return false
	end
	self.LastShownAt = now
	self.ActiveTipId = tipId
	self.ExpiresAt = Workspace:GetServerTimeNow() + 10
	if self.TitleLabel ~= nil then
		self.TitleLabel.Text = tostring(payload.Title or tipId)
	end
	if self.BodyLabel ~= nil then
		self.BodyLabel.Text = tostring(payload.Body or "")
	end
	local hintText = payload.Hint
	if type(hintText) ~= "string" or hintText == "" then
		local tip = TutorialCatalog ~= nil and TutorialCatalog.Get(tipId) or nil
		if type(tip) == "table" and type(tip.Hint) == "string" then
			hintText = tip.Hint
		end
	end
	self.CurrentHint = if type(hintText) == "string" then hintText else ""
	if self.HintLabel ~= nil then
		self.HintLabel.Text = self.CurrentHint
	end
	self.Frame.Visible = true
	return true
end

function ContextualGuide:Dismiss(): ()
	local tipId = self.ActiveTipId
	self.ActiveTipId = nil
	self.Frame.Visible = false
	if type(tipId) == "string" and self.remotes ~= nil and self.remotes.TutorialDismiss ~= nil then
		pcall(function()
			self.remotes.TutorialDismiss:FireServer(tipId)
		end)
	end
end

function ContextualGuide:Update(): ()
	if self.ActiveTipId ~= nil and Workspace:GetServerTimeNow() >= self.ExpiresAt then
		self.ActiveTipId = nil
	end
	local cam = Workspace.CurrentCamera
	local vp = cam and cam.ViewportSize or Vector2.new(1280, 720)
	local pg = self.player and self.player:FindFirstChildOfClass("PlayerGui") or nil
	local modalOpen = pg ~= nil and pg:GetAttribute("HudOverlayMask") == true
	if modalOpen then
		-- Derive the side slot left of centered modals (chart/refit/debrief/etc.)
		-- instead of covering their text; fall back to hidden on narrow viewports.
		local sideWidth = math.clamp(math.floor(vp.X * 0.29), 220, 360)
		local fitsSide = vp.X >= 1060 and sideWidth >= 240
		if self.Frame ~= nil then
			self.Frame.Visible = self.ActiveTipId ~= nil and fitsSide
			if fitsSide then
				self.Frame.AnchorPoint = Vector2.new(0, 0)
				self.Frame.Position = UDim2.new(0, 10, 0, 54 + currentTopInset())
				self.Frame.Size = UDim2.new(0, sideWidth, 0, 98)
			end
		end
		if self.Scale ~= nil and fitsSide then
			self.Scale.Scale = 1
		end
	else
		if self.Frame ~= nil then
			self.Frame.Visible = self.ActiveTipId ~= nil
			self.Frame.AnchorPoint = Vector2.new(0.5, 0)
			self.Frame.Position = UDim2.new(0.5, 0, 0, 112 + currentTopInset())
			self.Frame.Size = UDim2.new(0, 380, 0, 98)
		end
		if self.Scale ~= nil then
			self.Scale.Scale = math.clamp((vp.X - 24) / 380, 0.72, 1)
		end
	end
end

return ContextualGuide
