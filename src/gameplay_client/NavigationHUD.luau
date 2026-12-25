--!strict
--[[
NavigationHUD - optional parchment nautical chart, compass/heading readout and
local waypoint selection backed by tagged TT_NavigationMarker Parts and pure
NavigationMath. No contract/objective checklist, no server waypoint validation.
]]

local Players = game:GetService("Players")
local Workspace = game:GetService("Workspace")
local CollectionService = game:GetService("CollectionService")
local UserInputService = game:GetService("UserInputService")
local GuiService = game:GetService("GuiService")

local TOP_BAR_INSET = 0
pcall(function()
	local inset = GuiService:GetGuiInset()
	TOP_BAR_INSET = math.clamp((inset and inset.Y) or 0, 0, 200)
end)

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

local NavigationChartRules = requireShared("NavigationChartRules")

local NavigationHUD = {}
NavigationHUD.__index = NavigationHUD

local PALETTE = {
	Parchment = Color3.fromRGB(216, 200, 164),
	ParchmentDark = Color3.fromRGB(180, 160, 124),
	Ink = Color3.fromRGB(41, 34, 27),
	Muted = Color3.fromRGB(91, 76, 56),
	DarkWood = Color3.fromRGB(36, 27, 24),
	Brass = Color3.fromRGB(201, 158, 82),
	Gold = Color3.fromRGB(214, 179, 108),
	Teal = Color3.fromRGB(16, 43, 49),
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

function NavigationHUD.new(gui: Instance, player: Player, coordinator: any, shared: any, discoveryFn: ((string) -> boolean)?)
	local self = setmetatable({}, NavigationHUD)
	self.gui = gui
	self.player = player
	self.coordinator = coordinator
	self.Math = shared and shared.NavigationMath or nil
	self.Config = shared and shared.GameConfig or nil
	self.POICatalog = shared and shared.POICatalog or nil
	self.ChartRules = NavigationChartRules
	self.DiscoveryFn = discoveryFn
	self.Sighted = {}
	self._waypointSignature = ""
	self.Bounds = self.Config and self.Config.MapBounds or { MinX = -950, MaxX = 750, MinZ = -650, MaxZ = 950 }
	self.Open = false
	self.WaypointId = nil
	self.Markers = {}
	self.MarkerIcons = {}
	self.ShipPos = Vector3.zero
	self.Heading = 0
	self.UpdateAccum = 0

	local button = Instance.new("TextButton")
	button.Name = "ChartButton"
	button.AnchorPoint = Vector2.new(1, 0)
	button.Position = UDim2.new(1, -122, 0, 140 + TOP_BAR_INSET)
	button.Size = UDim2.new(0, 104, 0, 30)
	button.BackgroundColor3 = PALETTE.DarkWood
	button.BackgroundTransparency = 0.08
	button.BorderSizePixel = 0
	button.Font = Enum.Font.Garamond
	button.TextSize = 13
	button.TextColor3 = PALETTE.Gold
	button.Text = "CHART"
	button.AutoButtonColor = true
	button.Parent = gui
	corner(button, 7)
	stroke(button, PALETTE.Brass, 1.4)
	self.Button = button
	button.Activated:Connect(function()
		self:Toggle()
	end)

	local frame = Instance.new("Frame")
	frame.Name = "NauticalChart"
	frame.AnchorPoint = Vector2.new(0.5, 0.5)
	frame.Position = UDim2.new(0.5, 0, 0.5, 0)
	frame.Size = UDim2.new(0, 480, 0, 340)
	frame.BackgroundColor3 = PALETTE.DarkWood
	frame.BackgroundTransparency = 0.04
	frame.BorderSizePixel = 0
	frame.Visible = false
	frame.Parent = gui
	corner(frame, 12)
	stroke(frame, PALETTE.Brass, 2)
	self.Frame = frame
	local scale = Instance.new("UIScale")
	scale.Name = "Scale"
	scale.Parent = frame
	self.Scale = scale

	local title = Instance.new("TextLabel")
	title.Name = "Title"
	title.BackgroundTransparency = 1
	title.Position = UDim2.new(0, 16, 0, 8)
	title.Size = UDim2.new(1, -90, 0, 24)
	title.Font = Enum.Font.Garamond
	title.TextSize = 18
	title.TextColor3 = PALETTE.Gold
	title.TextXAlignment = Enum.TextXAlignment.Left
	title.Text = "NAUTICAL CHART"
	title.Parent = frame

	local headingLabel = Instance.new("TextLabel")
	headingLabel.Name = "Heading"
	headingLabel.BackgroundTransparency = 1
	headingLabel.Position = UDim2.new(0, 300, 0, 8)
	headingLabel.Size = UDim2.new(1, -344, 0, 24)
	headingLabel.Font = Enum.Font.Garamond
	headingLabel.TextSize = 14
	headingLabel.TextColor3 = PALETTE.Parchment
	headingLabel.TextXAlignment = Enum.TextXAlignment.Right
	headingLabel.Text = "HDG 000° N"
	headingLabel.Parent = frame
	self.HeadingLabel = headingLabel

	local close = Instance.new("TextButton")
	close.Name = "Close"
	close.Position = UDim2.new(1, -38, 0, 8)
	close.Size = UDim2.new(0, 26, 0, 24)
	close.BackgroundColor3 = PALETTE.Brass
	close.BorderSizePixel = 0
	close.Font = Enum.Font.Garamond
	close.TextSize = 14
	close.TextColor3 = PALETTE.DarkWood
	close.Text = "X"
	close.Parent = frame
	corner(close, 6)
	close.Activated:Connect(function()
		self:SetOpen(false)
	end)

	local plot = Instance.new("Frame")
	plot.Name = "Plot"
	plot.Position = UDim2.new(0, 16, 0, 42)
	plot.Size = UDim2.new(0, 300, 0, 236)
	plot.BackgroundColor3 = PALETTE.Parchment
	plot.BorderSizePixel = 0
	plot.Parent = frame
	corner(plot, 6)
	stroke(plot, PALETTE.Muted, 1.2)
	self.Plot = plot
	local plotScale = Instance.new("UIScale")
	plotScale.Name = "PlotScale"
	plotScale.Parent = plot
	self.PlotScale = plotScale

	local grid = Instance.new("Frame")
	grid.Name = "Grid"
	grid.Position = UDim2.new(0, 0, 0, 0)
	grid.Size = UDim2.fromScale(1, 1)
	grid.BackgroundTransparency = 1
	grid.Parent = plot
	for i = 1, 3 do
		local v = Instance.new("Frame")
		v.BackgroundColor3 = PALETTE.ParchmentDark
		v.BackgroundTransparency = 0.55
		v.BorderSizePixel = 0
		v.Position = UDim2.new(i / 4, 0, 0, 0)
		v.Size = UDim2.new(0, 1, 1, 0)
		v.Parent = grid
		local h = Instance.new("Frame")
		h.BackgroundColor3 = PALETTE.ParchmentDark
		h.BackgroundTransparency = 0.55
		h.BorderSizePixel = 0
		h.Position = UDim2.new(0, 0, i / 4, 0)
		h.Size = UDim2.new(1, 0, 0, 1)
		h.Parent = grid
	end
	local north = Instance.new("TextLabel")
	north.BackgroundTransparency = 1
	north.Position = UDim2.new(0.5, -12, 0, 2)
	north.Size = UDim2.new(0, 24, 0, 16)
	north.Font = Enum.Font.Garamond
	north.TextSize = 11
	north.TextColor3 = PALETTE.Ink
	north.Text = "N"
	north.Parent = plot

	local shipIcon = Instance.new("Frame")
	shipIcon.Name = "ShipMarker"
	shipIcon.AnchorPoint = Vector2.new(0.5, 0.5)
	shipIcon.Size = UDim2.new(0, 12, 0, 12)
	shipIcon.BackgroundColor3 = PALETTE.Teal
	shipIcon.BorderSizePixel = 0
	shipIcon.Rotation = 0
	shipIcon.Parent = plot
	corner(shipIcon, 6)
	stroke(shipIcon, PALETTE.Gold, 1.5)
	self.ShipIcon = shipIcon

	local waypointFrame = Instance.new("Frame")
	waypointFrame.Name = "Waypoints"
	waypointFrame.Position = UDim2.new(0, 328, 0, 42)
	waypointFrame.Size = UDim2.new(0, 136, 0, 236)
	waypointFrame.BackgroundColor3 = PALETTE.DarkWood
	waypointFrame.BackgroundTransparency = 0.2
	waypointFrame.BorderSizePixel = 0
	waypointFrame.Parent = frame
	corner(waypointFrame, 6)
	self.WaypointFrame = waypointFrame
	local wt = Instance.new("TextLabel")
	wt.BackgroundTransparency = 1
	wt.Position = UDim2.new(0, 6, 0, 4)
	wt.Size = UDim2.new(1, -12, 0, 18)
	wt.Font = Enum.Font.Garamond
	wt.TextSize = 12
	wt.TextColor3 = PALETTE.Gold
	wt.Text = "WAYPOINT"
	wt.Parent = waypointFrame
	self.WaypointButtons = {}
	self.WaypointList = Instance.new("Frame")
	self.WaypointList.Position = UDim2.new(0, 6, 0, 24)
	self.WaypointList.Size = UDim2.new(1, -12, 0, 88)
	self.WaypointList.BackgroundTransparency = 1
	self.WaypointList.Parent = waypointFrame

	local readout = Instance.new("TextLabel")
	readout.Name = "Readout"
	readout.BackgroundTransparency = 1
	readout.Position = UDim2.new(0, 6, 0, 114)
	readout.Size = UDim2.new(1, -12, 0, 88)
	readout.Font = Enum.Font.Garamond
	readout.TextSize = 11
	readout.TextWrapped = true
	readout.TextXAlignment = Enum.TextXAlignment.Left
	readout.TextYAlignment = Enum.TextYAlignment.Top
	readout.TextColor3 = PALETTE.Parchment
	readout.Text = "Select a landmark to set an optional waypoint."
	readout.Parent = waypointFrame
	self.Readout = readout

	local clear = Instance.new("TextButton")
	clear.Name = "ClearWaypoint"
	clear.Position = UDim2.new(0, 6, 1, -30)
	clear.Size = UDim2.new(1, -12, 0, 26)
	clear.BackgroundColor3 = PALETTE.Brass
	clear.BorderSizePixel = 0
	clear.Font = Enum.Font.Garamond
	clear.TextSize = 12
	clear.TextColor3 = PALETTE.DarkWood
	clear.Text = "CLEAR WAYPOINT"
	clear.Parent = waypointFrame
	corner(clear, 5)
	clear.Activated:Connect(function()
		self:SetWaypoint(nil)
	end)

	local note = Instance.new("TextLabel")
	note.BackgroundTransparency = 1
	note.Position = UDim2.new(0, 16, 1, -48)
	note.Size = UDim2.new(1, -32, 0, 36)
	note.Font = Enum.Font.Garamond
	note.TextSize = 12
	note.TextWrapped = true
	note.TextColor3 = PALETTE.Parchment
	note.Text = "M · toggle chart  ·  brass = landmark  ·  red ! = hazard  ·  select a landmark for course"
	note.Parent = frame
	self.Note = note

	if UserInputService.KeyboardEnabled then
		UserInputService.InputBegan:Connect(function(input, processed)
			if processed then
				return
			end
			if input.KeyCode == Enum.KeyCode.M then
				self:Toggle()
			end
		end)
	end
	self:ScanMarkers()
	return self
end

function NavigationHUD:_isDiscovered(id: string): boolean
	if type(self.DiscoveryFn) ~= "function" then
		return false
	end
	local ok, result = pcall(self.DiscoveryFn, id)
	return ok and result == true
end

function NavigationHUD:_updateSightings(shipPos: Vector3?)
	if shipPos == nil or self.Markers == nil then
		return
	end
	for id, info in pairs(self.Markers) do
		if info.Visibility == "AfterSighting" then
			local radius = tonumber(info.DiscoveryRadius) or 180
			local dx = info.Position.X - shipPos.X
			local dz = info.Position.Z - shipPos.Z
			if dx * dx + dz * dz <= radius * radius then
				self.Sighted[id] = true
			end
		end
	end
end

function NavigationHUD:_isVisible(info: any, shipPos: Vector3?): boolean
	if info == nil then
		return false
	end
	if shipPos ~= nil then
		local radius = tonumber(info.DiscoveryRadius) or 0
		if info.Visibility == "AfterSighting" and radius > 0 then
			local dx = info.Position.X - shipPos.X
			local dz = info.Position.Z - shipPos.Z
			if dx * dx + dz * dz <= radius * radius then
				self.Sighted[info.Id] = true
			end
		end
	end
	local discovered = self:_isDiscovered(info.Id)
	if self.Math ~= nil and type(self.Math.shouldShowMarker) == "function" then
		return self.Math.shouldShowMarker(info.Visibility, discovered, self.Sighted[info.Id] == true)
	end
	if info.Visibility == "Always" then
		return true
	end
	if info.Visibility == "AfterSighting" then
		return discovered or self.Sighted[info.Id] == true
	end
	return discovered
end

function NavigationHUD:ScanMarkers()
	self.Markers = {}
	local seen = {}
	for _, inst in ipairs(CollectionService:GetTagged("TT_NavigationMarker")) do
		if inst:IsA("BasePart") and inst:IsDescendantOf(Workspace) then
			local id = inst:GetAttribute("NavigationId")
			if type(id) == "string" and id ~= "" and inst:GetAttribute("Enabled") ~= false then
				seen[id] = true
				self.Markers[id] = {
					Id = id,
					PoiId = inst:GetAttribute("POIId"),
					Name = tostring(inst:GetAttribute("DisplayName") or id),
					Position = inst.Position,
					Visibility = tostring(inst:GetAttribute("MapVisibility") or "Always"),
					DiscoveryRadius = tonumber(inst:GetAttribute("DiscoveryRadius")) or 180,
					Category = inst:GetAttribute("Category"),
					Hazard = inst:GetAttribute("Hazard") == true,
					HazardLevel = inst:GetAttribute("HazardLevel"),
					Icon = self.MarkerIcons[id],
				}
			end
		end
	end
	for id, icon in pairs(self.MarkerIcons) do
		if not seen[id] then
			icon:Destroy()
			self.MarkerIcons[id] = nil
		end
	end
	for id, info in pairs(self.Markers) do
		if info.Icon == nil or info.Icon.Parent == nil then
			local isHazard = info.Hazard == true or info.HazardLevel ~= nil
			local icon = Instance.new("Frame")
			icon.Name = "Marker_" .. id
			icon.AnchorPoint = Vector2.new(0.5, 0.5)
			icon.Size = if isHazard then UDim2.new(0, 12, 0, 12) else UDim2.new(0, 10, 0, 10)
			icon.BackgroundColor3 = if isHazard then PALETTE.Red else PALETTE.Brass
			icon.BorderSizePixel = 0
			icon.Visible = false
			icon.Parent = self.Plot
			corner(icon, if isHazard then 2 else 5)
			stroke(icon, PALETTE.Ink, 1)
			if isHazard then
				local glyph = Instance.new("TextLabel")
				glyph.Name = "Glyph"
				glyph.BackgroundTransparency = 1
				glyph.Size = UDim2.fromScale(1, 1)
				glyph.Font = Enum.Font.Garamond
				glyph.TextSize = 10
				glyph.TextColor3 = PALETTE.Parchment
				glyph.Text = "!"
				glyph.Parent = icon
			end
			self.MarkerIcons[id] = icon
			self.Markers[id].Icon = icon
		end
	end
	local shipPos = nil
	if self.Math ~= nil then
		local pos = select(1, self:_shipInfo())
		shipPos = pos
		self:_updateSightings(shipPos)
	end
	-- Rebuild waypoint buttons only when the visible/known set changes.
	local visibleIds = {}
	for id, info in pairs(self.Markers) do
		if self:_isVisible(info, shipPos) then
			table.insert(visibleIds, id)
		end
	end
	table.sort(visibleIds)
	local signature = table.concat(visibleIds, "|")
	if signature ~= self._waypointSignature then
		self._waypointSignature = signature
		self:_rebuildWaypointButtons(visibleIds)
	end
	if self.WaypointId ~= nil then
		local wp = self.Markers[self.WaypointId]
		if wp == nil or not self:_isVisible(wp, shipPos) then
			self.WaypointId = nil
		end
	end
end

function NavigationHUD:_rebuildWaypointButtons(sortedIds: { string }?)
	for _, child in ipairs(self.WaypointList:GetChildren()) do
		child:Destroy()
	end
	self.WaypointButtons = {}
	local y = 0
	local ids = sortedIds
	if ids == nil then
		ids = {}
		for id, info in pairs(self.Markers) do
			if self:_isVisible(info, nil) then
				table.insert(ids, id)
			end
		end
		table.sort(ids)
	end
	for _, id in ipairs(ids) do
		local info = self.Markers[id]
		if info ~= nil then
			local rules = self.ChartRules
			local label = info.Name
			if rules ~= nil then
				label = rules.CategoryFor(info, self.POICatalog)
				if rules.HazardLevel(info) ~= nil then
					label = "! " .. info.Name .. " · " .. label
				else
					label = info.Name .. " · " .. label
				end
			end
			local btn = Instance.new("TextButton")
			btn.Name = "Wp_" .. id
			btn.Position = UDim2.new(0, 0, 0, y)
			btn.Size = UDim2.new(1, 0, 0, 28)
			btn.BackgroundColor3 = PALETTE.Parchment
			btn.BackgroundTransparency = 0.15
			btn.BorderSizePixel = 0
			btn.Font = Enum.Font.Garamond
			btn.TextSize = 11
			btn.TextColor3 = PALETTE.Ink
			btn.Text = label
			btn.TextTruncate = Enum.TextTruncate.AtEnd
			btn.Selectable = true
			btn.Parent = self.WaypointList
			corner(btn, 4)
			btn.Activated:Connect(function()
				self:SetWaypoint(id)
			end)
			self.WaypointButtons[id] = btn
			y += 30
			if y > 118 then
				break
			end
		end
	end
end

function NavigationHUD:SetWaypoint(id: string?)
	if id ~= nil then
		local info = self.Markers[id]
		if info == nil or not self:_isVisible(info, nil) then
			id = nil
		end
	end
	self.WaypointId = id
	self:UpdateReadout()
end

function NavigationHUD:SetOpen(open: boolean)
	self.Open = open == true
	self.Frame.Visible = self.Open
	if self.coordinator ~= nil then
		pcall(function()
			self.coordinator:set("Chart", self.Open)
		end)
	end
	if self.Open then
		self:ScanMarkers()
		self:Update(true)
	end
end

function NavigationHUD:Toggle()
	self:SetOpen(not self.Open)
end

function NavigationHUD:_shipInfo(): (Vector3, Vector3, number)
	local ship = Workspace:FindFirstChild("ExistingShip")
	local root = ship and ship:FindFirstChild("ShipRoot")
	if root == nil and ship ~= nil then
		root = ship.PrimaryPart
	end
	if root ~= nil and root:IsA("BasePart") then
		local fwd = root.CFrame.LookVector
		local pos = root.Position
		return pos, fwd, self.Math and self.Math.headingDegrees(fwd) or 0
	end
	local cam = Workspace.CurrentCamera
	if cam ~= nil then
		return cam.CFrame.Position, cam.CFrame.LookVector, self.Math and self.Math.headingDegrees(cam.CFrame.LookVector) or 0
	end
	return Vector3.zero, Vector3.new(0, 0, -1), 0
end

function NavigationHUD:UpdateReadout()
	if self.Math == nil then
		return
	end
	local pos, _, heading = self:_shipInfo()
	local headingText = string.format("HDG %03d° %s", math.floor(heading + 0.5) % 360, self.Math.cardinal(heading))
	self.HeadingLabel.Text = headingText
	local rules = self.ChartRules
	if rules ~= nil then
		self.Readout.Text = rules.ReadoutText(self.Markers, pos, heading, self.WaypointId, self.POICatalog)
		return
	end
	local wp = self.WaypointId ~= nil and self.Markers[self.WaypointId] or nil
	if wp == nil then
		self.Readout.Text = "Ship position and heading update live.\nSelect a landmark to view bearing and distance."
		return
	end
	local bearing = self.Math.bearingDegrees(pos, wp.Position)
	local rel = self.Math.relativeBearing(heading, bearing)
	local dist = self.Math.distanceStuds(pos, wp.Position)
	local dir = if rel >= -22.5 and rel <= 22.5 then "ahead"
		elseif rel > 22.5 and rel <= 67.5 then "front-right"
		elseif rel > 67.5 and rel <= 112.5 then "right"
		elseif rel > 112.5 and rel <= 157.5 then "rear-right"
		elseif rel < -22.5 and rel >= -67.5 then "front-left"
		elseif rel < -67.5 and rel >= -112.5 then "left"
		elseif rel < -112.5 and rel >= -157.5 then "rear-left"
		else "astern"
	self.Readout.Text = string.format("%s\nBearing %03d° %s\nRelative: %s\nDistance: %d studs", wp.Name, math.floor(bearing + 0.5) % 360, self.Math.cardinal(bearing), dir, math.floor(dist + 0.5))
end

function NavigationHUD:Update(force: boolean?)
	self.UpdateAccum += 1
	if not force and self.UpdateAccum < 4 then
		return
	end
	self.UpdateAccum = 0
	local cam = Workspace.CurrentCamera
	local vp = cam and cam.ViewportSize or Vector2.new(1280, 720)
	if self.Scale ~= nil then
		self.Scale.Scale = math.clamp(math.min((vp.X - 24) / 480, (vp.Y - 24) / 340), 0.68, 1)
	end
	if not self.Open then
		return
	end
	self:ScanMarkers()
	local pos, _, heading = self:_shipInfo()
	if self.Math ~= nil then
		local chartPos = self.Math.worldToChart(pos, self.Bounds)
		self.ShipIcon.Position = UDim2.new(chartPos.X, 0, chartPos.Y, 0)
		self.ShipIcon.Rotation = heading
		for id, info in pairs(self.Markers) do
			local visible = self:_isVisible(info, pos)
			if info.Icon ~= nil and info.Icon.Parent ~= nil then
				info.Icon.Visible = visible
				if visible then
					local p = self.Math.worldToChart(info.Position, self.Bounds)
					info.Icon.Position = UDim2.new(p.X, 0, p.Y, 0)
					local isHazard = info.Hazard == true or info.HazardLevel ~= nil
					info.Icon.BackgroundColor3 = if id == self.WaypointId then PALETTE.Teal elseif isHazard then PALETTE.Red else PALETTE.Brass
				end
			end
		end
		for id, btn in pairs(self.WaypointButtons) do
			btn.BackgroundColor3 = if id == self.WaypointId then PALETTE.Gold else PALETTE.Parchment
		end
	end
	self:UpdateReadout()
end

return NavigationHUD
