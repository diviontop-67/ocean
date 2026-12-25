--!strict
--[[
CrewSignalClient - client ping button + allowlisted radial/grid callout wheel,
short-lived HUD toast and compass marker for CrewSignalBroadcast payloads.
Sends only SignalId via CrewSignalRequest; the server derives position/session.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")
local GuiService = game:GetService("GuiService")

local TOP_BAR_INSET = 0
pcall(function()
	local inset = GuiService:GetGuiInset()
	TOP_BAR_INSET = math.clamp((inset and inset.Y) or 0, 0, 200)
end)

local CrewSignalClient = {}
CrewSignalClient.__index = CrewSignalClient

local PALETTE = {
	Parchment = Color3.fromRGB(216, 200, 164),
	Ink = Color3.fromRGB(41, 34, 27),
	DarkWood = Color3.fromRGB(36, 27, 24),
	Brass = Color3.fromRGB(201, 158, 82),
	Gold = Color3.fromRGB(214, 179, 108),
	Amber = Color3.fromRGB(217, 154, 59),
	Red = Color3.fromRGB(200, 58, 50),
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

function CrewSignalClient.new(gui: Instance, remotes: any, coordinator: any, shared: any, onToast: (string, string, string?) -> ())
	local self = setmetatable({}, CrewSignalClient)
	self.gui = gui
	self.remotes = remotes
	self.coordinator = coordinator
	self.NavigationMath = shared and shared.NavigationMath or nil
	self.Catalog = shared and shared.CrewSignalCatalog or nil
	self.OnToast = onToast
	self.Open = false
	self.LastBroadcast = nil
	self.LastBroadcastExpires = 0
	self.Buttons = {}
	self.MarkerLabel = nil
	self.Cooldown = {}

	-- Small PING button below the top-right status strip.
	local pingButton = Instance.new("TextButton")
	pingButton.Name = "CrewSignalButton"
	pingButton.AnchorPoint = Vector2.new(1, 0)
	pingButton.Position = UDim2.new(1, -12, 0, 140 + TOP_BAR_INSET)
	pingButton.Size = UDim2.new(0, 104, 0, 30)
	pingButton.BackgroundColor3 = PALETTE.DarkWood
	pingButton.BackgroundTransparency = 0.08
	pingButton.BorderSizePixel = 0
	pingButton.Font = Enum.Font.Garamond
	pingButton.TextSize = 13
	pingButton.TextColor3 = PALETTE.Gold
	pingButton.Text = "CREW PING"
	pingButton.AutoButtonColor = true
	pingButton.Parent = gui
	corner(pingButton, 7)
	stroke(pingButton, PALETTE.Brass, 1.4)
	self.Button = pingButton
	pingButton.Activated:Connect(function()
		self:Toggle()
	end)

	local wheel = Instance.new("Frame")
	wheel.Name = "CrewSignalWheel"
	wheel.AnchorPoint = Vector2.new(0.5, 0.5)
	wheel.Position = UDim2.new(0.5, 0, 0.5, 0)
	wheel.Size = UDim2.new(0, 430, 0, 300)
	wheel.BackgroundColor3 = PALETTE.DarkWood
	wheel.BackgroundTransparency = 0.05
	wheel.BorderSizePixel = 0
	wheel.Visible = false
	wheel.Parent = gui
	corner(wheel, 12)
	stroke(wheel, PALETTE.Brass, 2)
	self.Wheel = wheel
	local wscale = Instance.new("UIScale")
	wscale.Name = "Scale"
	wscale.Parent = wheel
	self.WheelScale = wscale

	local title = Instance.new("TextLabel")
	title.BackgroundTransparency = 1
	title.Position = UDim2.new(0, 14, 0, 8)
	title.Size = UDim2.new(1, -80, 0, 24)
	title.Font = Enum.Font.Garamond
	title.TextSize = 18
	title.TextColor3 = PALETTE.Gold
	title.TextXAlignment = Enum.TextXAlignment.Left
	title.Text = "CREW CALLOUTS"
	title.Parent = wheel

	local close = Instance.new("TextButton")
	close.Name = "Close"
	close.Position = UDim2.new(1, -36, 0, 8)
	close.Size = UDim2.new(0, 26, 0, 24)
	close.BackgroundColor3 = PALETTE.Brass
	close.BorderSizePixel = 0
	close.Font = Enum.Font.Garamond
	close.TextSize = 14
	close.TextColor3 = PALETTE.DarkWood
	close.Text = "X"
	close.Parent = wheel
	corner(close, 6)
	close.Activated:Connect(function()
		self:SetOpen(false)
	end)

	local order = self.Catalog and self.Catalog.Order or {}
	local signals = self.Catalog and self.Catalog.Signals or {}
	local cols = 2
	local rows = 5
	for i, signalId in ipairs(order) do
		local spec = signals[signalId]
		if spec ~= nil then
			local col = (i - 1) % cols
			local row = math.floor((i - 1) / cols)
			local btn = Instance.new("TextButton")
			btn.Name = "Signal_" .. signalId
			btn.Position = UDim2.new(0, 14 + col * 201, 0, 42 + row * 48)
			btn.Size = UDim2.new(0, 195, 0, 42)
			btn.BackgroundColor3 = PALETTE.Parchment
			btn.BackgroundTransparency = 0.02
			btn.BorderSizePixel = 0
			btn.Font = Enum.Font.Garamond
			btn.TextSize = 12
			btn.TextColor3 = PALETTE.Ink
			btn.TextWrapped = true
			btn.Text = tostring(spec.Icon or "!") .. "  " .. tostring(spec.Label or signalId)
			btn.Parent = wheel
			corner(btn, 7)
			stroke(btn, PALETTE.Brass, 1.2)
			btn.Activated:Connect(function()
				self:Send(signalId)
			end)
			self.Buttons[signalId] = btn
		end
	end

	local marker = Instance.new("TextLabel")
	marker.Name = "CrewSignalMarker"
	marker.AnchorPoint = Vector2.new(0.5, 0)
	marker.Position = UDim2.new(0.5, 0, 0, 244)
	marker.Size = UDim2.new(0, 320, 0, 24)
	marker.BackgroundColor3 = PALETTE.DarkWood
	marker.BackgroundTransparency = 0.12
	marker.BorderSizePixel = 0
	marker.Font = Enum.Font.Garamond
	marker.TextSize = 13
	marker.TextColor3 = PALETTE.Gold
	marker.Text = ""
	marker.Visible = false
	marker.Parent = gui
	corner(marker, 6)
	self.MarkerLabel = marker

	if remotes ~= nil and remotes.CrewSignalBroadcast ~= nil then
		remotes.CrewSignalBroadcast.OnClientEvent:Connect(function(payload)
			self:HandleBroadcast(payload)
		end)
	end
	if UserInputService.KeyboardEnabled then
		UserInputService.InputBegan:Connect(function(input, processed)
			if processed then
				return
			end
			if input.KeyCode == Enum.KeyCode.P then
				self:Toggle()
			end
		end)
	end
	return self
end

function CrewSignalClient:SetOpen(open: boolean): ()
	self.Open = open == true
	self.Wheel.Visible = self.Open
	if self.coordinator ~= nil then
		pcall(function()
			self.coordinator:set("PingWheel", self.Open)
		end)
	end
end

function CrewSignalClient:Toggle(): ()
	self:SetOpen(not self.Open)
end

function CrewSignalClient:Send(signalId: string): ()
	if type(signalId) ~= "string" or self.Catalog == nil or self.Catalog.Signals[signalId] == nil then
		return
	end
	local now = os.clock()
	local spec = self.Catalog.Signals[signalId]
	local cd = tonumber(spec.Cooldown) or 3
	if now - (self.Cooldown[signalId] or 0) < cd then
		if self.OnToast ~= nil then
			self.OnToast("Callout cooling down", "Wait a moment before repeating that signal.", "info")
		end
		return
	end
	self.Cooldown[signalId] = now
	if self.remotes ~= nil and self.remotes.CrewSignalRequest ~= nil then
		pcall(function()
			self.remotes.CrewSignalRequest:FireServer(signalId)
		end)
	end
	self:SetOpen(false)
end

function CrewSignalClient:HandleBroadcast(payload: any): ()
	if type(payload) ~= "table" then
		return
	end
	local signalId = payload.SignalId
	if type(signalId) ~= "string" or self.Catalog == nil or self.Catalog.Signals[signalId] == nil then
		return
	end
	local spec = self.Catalog.Signals[signalId]
	local sender = tostring(payload.SenderDisplayName or "Crew")
	local worldPos = payload.WorldPosition
	local expiresAt = tonumber(payload.ExpiresAt) or (Workspace:GetServerTimeNow() + 4)
	local worldValue: Vector3? = if typeof(worldPos) == "Vector3" then worldPos else nil
	self.LastBroadcast = {
		SignalId = signalId,
		Label = tostring(spec.Label or signalId),
		Sender = sender,
		WorldPosition = worldValue,
	}
	self.LastBroadcastExpires = math.min(expiresAt, Workspace:GetServerTimeNow() + 6)
	if self.OnToast ~= nil then
		local colorKind = "info"
		if spec.Color == "Warning" then
			colorKind = "warning"
		elseif spec.Color == "Action" then
			colorKind = "action"
		end
		self.OnToast(sender .. " · " .. tostring(spec.Label or signalId), "Crew callout", colorKind)
	end
end

function CrewSignalClient:Update(): ()
	local cam = Workspace.CurrentCamera
	local vp = cam and cam.ViewportSize or Vector2.new(1280, 720)
	if self.WheelScale ~= nil then
		self.WheelScale.Scale = math.clamp(math.min((vp.X - 24) / 430, (vp.Y - 24) / 300), 0.72, 1)
	end
	local now = Workspace:GetServerTimeNow()
	if self.LastBroadcast == nil or now >= self.LastBroadcastExpires then
		if self.MarkerLabel.Visible then
			self.MarkerLabel.Visible = false
		end
		return
	end
	local info = self.LastBroadcast
	local text = "◈ " .. info.Sender .. ": " .. info.Label
	if info.WorldPosition ~= nil and cam ~= nil and self.NavigationMath ~= nil then
		local shipRoot = Workspace:FindFirstChild("ExistingShip")
		local root = shipRoot and shipRoot:FindFirstChild("ShipRoot")
		local shipPos = if root ~= nil and root:IsA("BasePart") then root.Position else cam.CFrame.Position
		local shipLook = if root ~= nil and root:IsA("BasePart") then root.CFrame.LookVector else cam.CFrame.LookVector
		local heading = self.NavigationMath.headingDegrees(shipLook)
		local bearing = self.NavigationMath.bearingDegrees(shipPos, info.WorldPosition)
		local rel = self.NavigationMath.relativeBearing(heading, bearing)
		local dir = "astern"
		if rel >= -22.5 and rel <= 22.5 then
			dir = "ahead"
		elseif rel > 22.5 and rel <= 67.5 then
			dir = "front-right"
		elseif rel > 67.5 and rel <= 112.5 then
			dir = "right"
		elseif rel > 112.5 and rel <= 157.5 then
			dir = "rear-right"
		elseif rel < -22.5 and rel >= -67.5 then
			dir = "front-left"
		elseif rel < -67.5 and rel >= -112.5 then
			dir = "left"
		elseif rel < -112.5 and rel >= -157.5 then
			dir = "rear-left"
		end
		local dist = math.floor(self.NavigationMath.distanceStuds(shipPos, info.WorldPosition) + 0.5)
		text ..= string.format("  ·  %s %d studs", dir, dist)
	end
	self.MarkerLabel.Text = text
	self.MarkerLabel.Visible = true
end

return CrewSignalClient
