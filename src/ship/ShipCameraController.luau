--!nonstrict
--[[
ShipCameraController - third-person ship follow camera.

Owns Workspace.CurrentCamera after start(): CameraType Scriptable, follows
behind/above the ship using a yaw-flattened ship-space offset (0, 8.5, 24) and
looks at root + (0, 4, -6) in ship space (i.e. forward of the root), smoothed.
FOV widens 68 -> 76 as the bow nears the waterfall gate (~90 studs) and returns
to 68 after the stern clears.  Small bounded shake on impact / bow crossing
decays over ~0.35 s and is scaled down when reduced motion is requested
(TT_ReducedMotion player or Workspace attribute).

API: new(ship, opts) / start() / stop() / onImpact(strength) / setState(state)
]]

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local ShipCameraController = {}
ShipCameraController.__index = ShipCameraController

local DEFAULTS = {
	BaseFOV = 68,
	WaterfallFOV = 76,
	OffsetBack = 24,
	OffsetUp = 8.5,
	LookUp = 4,
	LookForward = 6,
	PositionSharpness = 2.4,
	LookSharpness = 4.5,
	FOVSharpness = 2.2,
	ShakeAmplitude = 0.55,
	ShakeDuration = 0.35,
	ReducedMotionScale = 0.12,
	FovNearDistance = 90,
}

local GATE_FALLBACK = Vector3.new(-420, 0, 270)
local DEFAULT_FORWARD = Vector3.new(0, 0, -1)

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

local function findGatePart()
	local intro = Workspace:FindFirstChild("IntroSequence")
	local wf = intro ~= nil and intro:FindFirstChild("WaterfallSystem") or nil
	local plane = wf ~= nil and wf:FindFirstChild("WaterfallGatePlane") or nil
	if plane ~= nil and plane:IsA("BasePart") then
		return plane
	end
	return nil
end

function ShipCameraController.new(ship, opts)
	opts = opts or {}
	local config = resolveConfig(opts)
	local camCfg = (config and config.Camera) or {}
	local self = setmetatable({}, ShipCameraController)
	self.ship = ship
	self.config = config
	self.player = opts.player or Players.LocalPlayer

	self.baseFOV = camCfg.BaseFOV or DEFAULTS.BaseFOV
	self.waterfallFOV = camCfg.WaterfallFOV or DEFAULTS.WaterfallFOV
	self.offsetBack = opts.offsetBack or DEFAULTS.OffsetBack
	self.offsetUp = opts.offsetUp or DEFAULTS.OffsetUp
	self.lookUp = DEFAULTS.LookUp
	self.lookForward = DEFAULTS.LookForward
	self.positionSharpness = camCfg.PositionSharpness or DEFAULTS.PositionSharpness
	self.lookSharpness = camCfg.LookSharpness or DEFAULTS.LookSharpness
	self.fovSharpness = camCfg.FOVSharpness or DEFAULTS.FOVSharpness
	self.shakeAmplitude = camCfg.ShakeAmplitude or DEFAULTS.ShakeAmplitude
	self.shakeDuration = DEFAULTS.ShakeDuration
	self.reducedMotionScale = camCfg.ReducedMotionScale or DEFAULTS.ReducedMotionScale
	self.fovNearDistance = DEFAULTS.FovNearDistance

	self.started = false
	self.conn = nil
	self.state = "CaveIdle"
	self.afterSternClear = false
	self.gatePos = GATE_FALLBACK
	self.gatePart = nil
	self.gateCheckAt = 0

	self.initialized = false
	self.currentPos = nil
	self.currentLook = nil
	self.currentFov = self.baseFOV

	self.shakeStart = -100
	self.shakeStrength = 0
	return self
end

function ShipCameraController:_isReducedMotion()
	local player = self.player
	if player ~= nil and player:GetAttribute("TT_ReducedMotion") == true then
		return true
	end
	if Workspace:GetAttribute("TT_ReducedMotion") == true then
		return true
	end
	return false
end

function ShipCameraController:_refreshGate(now)
	if now < self.gateCheckAt then
		return
	end
	self.gateCheckAt = now + 1.0
	local part = findGatePart()
	if part ~= nil then
		self.gatePart = part
		self.gatePos = part.Position
	end
end

function ShipCameraController:_getRoot()
	local ship = self.ship
	if ship == nil then
		return nil
	end
	local root = ship.root
	if root ~= nil and root.Parent ~= nil then
		return root
	end
	local model = ship.model
	if model ~= nil then
		return model.PrimaryPart or model:FindFirstChild("ShipRoot")
	end
	return nil
end

function ShipCameraController:_getBowPos(rootPos, flatFwd)
	local bowRef = self.ship and self.ship.bowRef
	if bowRef ~= nil then
		local ok, pos = pcall(function()
			return bowRef.WorldPosition
		end)
		if ok and typeof(pos) == "Vector3" then
			return pos
		end
	end
	return rootPos + flatFwd * 28
end

function ShipCameraController:_update(dt)
	if not self.started then
		return
	end
	local cam = Workspace.CurrentCamera
	if cam == nil then
		return
	end
	local root = self:_getRoot()
	if root == nil then
		return
	end
	if dt <= 0 then
		dt = 1 / 60
	end
	local now = os.clock()
	self:_refreshGate(now)

	local rootCF = root.CFrame
	local rootPos = rootCF.Position
	local rawFwd = rootCF.LookVector
	local flatFwd = Vector3.new(rawFwd.X, 0, rawFwd.Z)
	if flatFwd.Magnitude < 1.0e-3 then
		flatFwd = DEFAULT_FORWARD
	else
		flatFwd = flatFwd.Unit
	end
	local up = Vector3.new(0, 1, 0)

	local desiredPos = rootPos - flatFwd * self.offsetBack + up * self.offsetUp
	local lookTarget = rootPos + up * self.lookUp + flatFwd * self.lookForward

	if not self.initialized or self.currentPos == nil or self.currentLook == nil then
		self.currentPos = desiredPos
		self.currentLook = lookTarget
		self.initialized = true
	else
		local posAlpha = 1 - math.exp(-self.positionSharpness * dt)
		local lookAlpha = 1 - math.exp(-self.lookSharpness * dt)
		self.currentPos = self.currentPos + (desiredPos - self.currentPos) * posAlpha
		self.currentLook = self.currentLook + (lookTarget - self.currentLook) * lookAlpha
	end

	-- FOV widens as the bow nears the gate, returns to base after stern clear.
	local targetFov = self.baseFOV
	if not self.afterSternClear then
		local bowPos = self:_getBowPos(rootPos, flatFwd)
		local planarDelta = Vector3.new(bowPos.X - self.gatePos.X, 0, bowPos.Z - self.gatePos.Z)
		local dist = planarDelta.Magnitude
		local t = math.clamp(1 - dist / self.fovNearDistance, 0, 1)
		targetFov = self.baseFOV + (self.waterfallFOV - self.baseFOV) * t
	end
	local fovAlpha = 1 - math.exp(-self.fovSharpness * dt)
	self.currentFov = self.currentFov + (targetFov - self.currentFov) * fovAlpha

	-- Bounded decaying shake.
	local shakeOffset = Vector3.zero
	local elapsed = now - self.shakeStart
	if self.shakeStrength > 0 and elapsed >= 0 and elapsed < self.shakeDuration then
		local decay = 1 - (elapsed / self.shakeDuration)
		local strength = math.clamp(self.shakeStrength, 0, 1)
		local scale = if self:_isReducedMotion() then self.reducedMotionScale else 1
		local amp = math.min(self.shakeAmplitude * strength * decay * scale, 1.5)
		shakeOffset = Vector3.new(
			math.sin(now * 57.0) * amp,
			math.cos(now * 49.0) * amp * 0.75,
			math.sin(now * 63.0 + 1.3) * amp * 0.5
		)
	elseif elapsed >= self.shakeDuration then
		self.shakeStrength = 0
	end

	local eye = self.currentPos + shakeOffset
	local target = self.currentLook + shakeOffset * 0.5
	if (target - eye).Magnitude < 0.05 then
		target = eye + flatFwd
	end

	pcall(function()
		cam.CameraType = Enum.CameraType.Scriptable
		cam.CFrame = CFrame.lookAt(eye, target, up)
		cam.FieldOfView = self.currentFov
	end)
end

function ShipCameraController:start()
	if self.started then
		return
	end
	self.started = true
	self.initialized = false
	self.shakeStrength = 0
	local cam = Workspace.CurrentCamera
	if cam ~= nil then
		pcall(function()
			cam.CameraType = Enum.CameraType.Scriptable
		end)
	end
	self.conn = RunService.RenderStepped:Connect(function(dt)
		self:_update(dt)
	end)
end

function ShipCameraController:stop()
	self.started = false
	if self.conn ~= nil then
		pcall(function()
			self.conn:Disconnect()
		end)
		self.conn = nil
	end
	self.shakeStrength = 0
end

function ShipCameraController:onImpact(strength)
	local s = tonumber(strength) or 0
	if s <= 0 then
		return
	end
	s = math.clamp(s, 0, 1)
	local now = os.clock()
	local remaining = self.shakeStrength * math.max(0, 1 - (now - self.shakeStart) / self.shakeDuration)
	if s >= remaining or now - self.shakeStart >= self.shakeDuration then
		self.shakeStrength = math.min(s, 1)
		self.shakeStart = now
	end
end

function ShipCameraController:setState(state)
	if type(state) ~= "string" then
		return
	end
	local previous = self.state
	self.state = state
	if state == "BowEntersWaterfall" and previous ~= state then
		self:onImpact(0.5)
	elseif state == "SternClearsWaterfall" then
		self.afterSternClear = true
		if previous ~= state then
			self:onImpact(0.6)
		end
	elseif state == "WorldReveal" or state == "NormalSailing" then
		self.afterSternClear = true
	end
end

return ShipCameraController
