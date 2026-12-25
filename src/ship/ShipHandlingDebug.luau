--!nonstrict
--[[
ShipHandlingDebug - Studio-only QA visualizer for ship handling (spec §15.2).

Draws, in 3D above the ship:
  * forward heading axis
  * actual ground-track velocity vector
  * approximate water-relative velocity vector
  * rudder side-force vector at the rudder reference
  * keel-force vector
  * centre of mass marker and rudder reference marker
and a billboard with yaw rate, turn radius, sideslip and rudder telemetry.

Enable explicitly with Workspace attribute `EnableShipHandlingDebug == true`
(Studio QA only; production builds never create debug geometry by default).
Reads PoolDebug telemetry published by ShipSailingController/ShipBuoyancyController.
]]

local ShipHandlingDebug = {}
ShipHandlingDebug.__index = ShipHandlingDebug

local function getAttr(folder: any, name: string): any
	if folder == nil then
		return nil
	end
	local ok, value = pcall(function()
		return folder:GetAttribute(name)
	end)
	if ok then
		return value
	end
	return nil
end

local function makeShaft(parent: any, name: string, color: Color3): Part
	local part = Instance.new("Part")
	part.Name = name
	part.Anchored = true
	part.CanCollide = false
	part.CanTouch = false
	part.CanQuery = false
	part.CastShadow = false
	part.Material = Enum.Material.Neon
	part.Color = color
	part.Transparency = 0.15
	part.Size = Vector3.new(0.35, 0.35, 1)
	part.Parent = parent
	return part
end

local function makeMarker(parent: any, name: string, color: Color3, size: number): Part
	local part = Instance.new("Part")
	part.Name = name
	part.Shape = Enum.PartType.Ball
	part.Anchored = true
	part.CanCollide = false
	part.CanTouch = false
	part.CanQuery = false
	part.CastShadow = false
	part.Material = Enum.Material.Neon
	part.Color = color
	part.Size = Vector3.new(size, size, size)
	part.Parent = parent
	return part
end

local function setShaft(part: any, origin: Vector3, vector: Vector3): ()
	local length = vector.Magnitude
	if length < 0.05 then
		part.Transparency = 1
		return
	end
	part.Transparency = 0.15
	part.Size = Vector3.new(0.35, 0.35, length)
	local mid = origin + vector * 0.5
	local up = if math.abs(vector.Unit.Y) > 0.98 then Vector3.xAxis else Vector3.yAxis
	part.CFrame = CFrame.lookAt(mid, origin + vector, up)
end

function ShipHandlingDebug.new(shipModel: any, root: any, opts: any?)
	opts = if type(opts) == "table" then opts else {}
	local self = setmetatable({}, ShipHandlingDebug)
	self.ShipModel = shipModel
	self.Root = root
	self.Workspace = opts.workspace or (root and root.Parent and root.Parent.Parent) or workspace
	self.RefreshSeconds = math.max(0.05, tonumber(opts.refreshSeconds) or 0.1)
	self.Folder = nil
	self.Shafts = {}
	self.Markers = {}
	self.Board = nil
	self.BoardLabel = nil
	self.Running = false
	self.Connection = nil
	self.Accum = 0
	return self
end

function ShipHandlingDebug:_ensureVisuals()
	if self.Folder ~= nil and self.Folder.Parent ~= nil then
		return
	end
	local ws = self.Workspace
	if ws == nil then
		return
	end
	local folder = Instance.new("Folder")
	folder.Name = "ShipHandlingDebug"
	folder.Parent = ws
	self.Folder = folder
	self.Shafts.Forward = makeShaft(folder, "ForwardAxis", Color3.fromRGB(80, 220, 255))
	self.Shafts.GroundTrack = makeShaft(folder, "GroundTrack", Color3.fromRGB(120, 255, 140))
	self.Shafts.WaterRelative = makeShaft(folder, "WaterRelative", Color3.fromRGB(90, 170, 255))
	self.Shafts.RudderForce = makeShaft(folder, "RudderForce", Color3.fromRGB(255, 90, 70))
	self.Shafts.KeelForce = makeShaft(folder, "KeelForce", Color3.fromRGB(255, 200, 80))
	self.Markers.COM = makeMarker(folder, "CentreOfMass", Color3.fromRGB(255, 240, 120), 1.1)
	self.Markers.RudderRef = makeMarker(folder, "RudderReference", Color3.fromRGB(255, 255, 255), 0.8)

	local anchor = Instance.new("Part")
	anchor.Name = "TelemetryAnchor"
	anchor.Anchored = true
	anchor.CanCollide = false
	anchor.CanTouch = false
	anchor.CanQuery = false
	anchor.Transparency = 1
	anchor.Size = Vector3.new(0.2, 0.2, 0.2)
	anchor.Parent = folder
	self.TelemetryAnchor = anchor
	local gui = Instance.new("BillboardGui")
	gui.Name = "Telemetry"
	gui.Size = UDim2.fromOffset(320, 72)
	gui.StudsOffset = Vector3.new(0, 14, 0)
	gui.AlwaysOnTop = true
	gui.Parent = anchor
	local label = Instance.new("TextLabel")
	label.Name = "Readout"
	label.Size = UDim2.fromScale(1, 1)
	label.BackgroundColor3 = Color3.fromRGB(18, 20, 24)
	label.BackgroundTransparency = 0.25
	label.TextColor3 = Color3.fromRGB(225, 235, 245)
	label.TextStrokeTransparency = 0.6
	label.Font = Enum.Font.Code
	label.TextSize = 12
	label.TextXAlignment = Enum.TextXAlignment.Left
	label.TextYAlignment = Enum.TextYAlignment.Top
	label.Text = ""
	label.Parent = gui
	self.Board = gui
	self.BoardLabel = label
end

function ShipHandlingDebug:_getPoolDebug(): any
	if self.Workspace == nil then
		return nil
	end
	return self.Workspace:FindFirstChild("PoolDebug")
end

function ShipHandlingDebug:_refresh()
	local root = self.Root
	if root == nil or root.Parent == nil then
		return
	end
	self:_ensureVisuals()
	local dbg = self:_getPoolDebug()
	local pos = root.Position
	local look = root.CFrame.LookVector
	local right = root.CFrame.RightVector
	local vel = root.AssemblyLinearVelocity
	local vh = Vector3.new(vel.X, 0, vel.Z)
	setShaft(self.Shafts.Forward, pos, look * 26)

	-- Ground track (actual velocity) and approximate water-relative velocity
	-- (telemetry forward/lateral are along the ship basis).
	local groundVec = if vh.Magnitude > 0.1 then vh * 2.4 else Vector3.zero
	setShaft(self.Shafts.GroundTrack, pos, groundVec)
	local forwardSpeed = tonumber(getAttr(dbg, "ShipWaterForwardSpeed")) or 0
	local lateralSpeed = tonumber(getAttr(dbg, "ShipWaterLateralSpeed")) or math.clamp(vh:Dot(right), -50, 50)
	local flatLook = Vector3.new(look.X, 0, look.Z)
	if flatLook.Magnitude > 1e-3 then
		flatLook = flatLook.Unit
	else
		flatLook = Vector3.new(0, 0, -1)
	end
	local flatRight = Vector3.new(right.X, 0, right.Z)
	if flatRight.Magnitude > 1e-3 then
		flatRight = flatRight.Unit
	else
		flatRight = Vector3.new(1, 0, 0)
	end
	local waterRel = flatLook * forwardSpeed + flatRight * lateralSpeed
	if waterRel.Magnitude > 0.1 then
		setShaft(self.Shafts.WaterRelative, pos + Vector3.new(0, 1.2, 0), waterRel * 2.4)
	else
		setShaft(self.Shafts.WaterRelative, pos, Vector3.zero)
	end

	local rudderRef = root:FindFirstChild("RudderForceReference")
	local rudderRefPos = if rudderRef ~= nil and rudderRef:IsA("Attachment") then rudderRef.WorldPosition else pos - flatLook * 24
	local rudderSide = tonumber(getAttr(dbg, "ShipRudderSideAccel")) or 0
	local rudderVec = flatRight * math.clamp(rudderSide * 8, -12, 12)
	setShaft(self.Shafts.RudderForce, rudderRefPos, rudderVec)
	local keelSide = tonumber(getAttr(dbg, "ShipWaterLateralSpeed")) or lateralSpeed
	setShaft(self.Shafts.KeelForce, pos, -flatRight * math.clamp(keelSide * 0.8, -12, 12))

	local com = pos
	if root:IsA("BasePart") then
		local okCom, value = pcall(function()
			return root.AssemblyCenterOfMass
		end)
		if okCom and typeof(value) == "Vector3" then
			com = value
		end
	end
	self.Markers.COM.CFrame = CFrame.new(com)
	self.Markers.RudderRef.CFrame = CFrame.new(rudderRefPos)
	if self.TelemetryAnchor ~= nil then
		self.TelemetryAnchor.CFrame = CFrame.new(pos + Vector3.new(0, 8, 0))
	end
	if self.BoardLabel ~= nil then
		local yawRad = tonumber(getAttr(dbg, "ShipYawRateRad")) or 0
		local yawDeg = math.deg(yawRad)
		local radius = getAttr(dbg, "ShipTurnRadiusEstimate")
		local radiusText = if type(radius) == "number" and radius == radius and math.abs(radius) < 1e7 then string.format("%.1f st", radius) else "inf"
		local sideslip = tonumber(getAttr(dbg, "ShipSideslipDeg")) or 0
		local rudderCmd = tonumber(getAttr(dbg, "ShipRudderCommandDeg")) or 0
		local dampAccel = tonumber(getAttr(dbg, "ShipYawDampingAccel")) or 0
		local turnDrag = tonumber(getAttr(dbg, "ShipTurnDragAccel")) or 0
		self.BoardLabel.Text = string.format(
			"yaw %.2f deg/s  R %s  sideslip %.1f deg\nrudder %.1f deg  sideAccel %.2f  damp %.2f\nwater fwd %.1f  lat %.1f  turnDrag %.2f",
			yawDeg, radiusText, sideslip, rudderCmd, rudderSide, dampAccel, forwardSpeed, lateralSpeed, turnDrag
		)
	end
end

function ShipHandlingDebug:start(): boolean
	if self.Running then
		return true
	end
	if self.Workspace == nil or self.Workspace:GetAttribute("EnableShipHandlingDebug") ~= true then
		return false
	end
	self.Running = true
	local RunService = game:GetService("RunService")
	self.Connection = RunService.RenderStepped:Connect(function(dt)
		if not self.Running then
			return
		end
		if self.Workspace:GetAttribute("EnableShipHandlingDebug") ~= true then
			self:setVisible(false)
			return
		end
		self:setVisible(true)
		self.Accum += math.clamp(tonumber(dt) or 0, 0, 0.25)
		if self.Accum < self.RefreshSeconds then
			return
		end
		self.Accum %= self.RefreshSeconds
		self:_refresh()
	end)
	return true
end

function ShipHandlingDebug:setVisible(visible: boolean): ()
	if self.Folder ~= nil then
		self.Folder.Parent = if visible then self.Workspace else nil
	end
end

function ShipHandlingDebug:stop(): ()
	self.Running = false
	if self.Connection ~= nil then
		pcall(function()
			self.Connection:Disconnect()
		end)
		self.Connection = nil
	end
	if self.Folder ~= nil then
		pcall(function()
			self.Folder:Destroy()
		end)
		self.Folder = nil
	end
end

function ShipHandlingDebug:destroy(): ()
	self:stop()
	self.Root = nil
	self.ShipModel = nil
end

return ShipHandlingDebug
