--!nonstrict
-- OceanSwim - client-side custom swimming, buoyancy and underwater look driven
-- by the shared Gerstner getHeight/getNormal functions. No Terrain water is used.

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")
local Lighting = game:GetService("Lighting")

local OceanSwim = {}
OceanSwim.__index = OceanSwim

local SWIM_SPEED = 15.0
local TARGET_DEPTH = 0.55
local ENTER_DEPTH = 1.15
local EXIT_DEPTH = 0.22
local NORMAL_WALK_SPEED = 16.0
local NORMAL_JUMP_POWER = 50.0
local NORMAL_JUMP_HEIGHT = 7.2

-- Controlled dive tuning.
local DIVE_VERTICAL_FACTOR = 0.80 -- fraction of SWIM_SPEED used for up/down
local DEEP_START = 20.0 -- studs below surface where movement starts slowing
local DEEP_FULL = 90.0 -- depth at which MIN_SPEED_SCALE applies (deep wreck)
local MIN_SPEED_SCALE = 0.62 -- still >= ~9.3 studs/s so reef is reachable
local DEEP_BUOYANCY_MAX = 2.2 -- gentle drift up while exploring deep water
local UNDERWATER_ENTER_MARGIN = 0.25 -- enter below surface - 0.25
local UNDERWATER_EXIT_MARGIN = 0.12 -- exit above surface + 0.12
local UNDERWATER_HOLD = 0.10 -- 0.10s hysteresis hold
local DEEP_DIVE_ROOT_DEPTH = 1.5 -- root-dive consistency (matches camera guard)
local ZERO = Vector3.new(0, 0, 0)
local UP = Vector3.new(0, 1, 0)

-- Pure presentation helpers for character water interaction cues (pooled
-- wake/step/entry ripple presentation only; no authority or physics changes).
local Pure = {}

-- 0..1 entry splash scale for an air -> water depth crossing.
function Pure.entrySplashScale(prevDepth, depth, verticalSpeed, horizontalSpeed)
	local pd = tonumber(prevDepth) or 0
	local d = tonumber(depth) or 0
	if pd ~= pd or d ~= d then
		return 0
	end
	if pd > 0.02 or d <= 0.02 then
		return 0
	end
	local vy = tonumber(verticalSpeed) or 0
	if vy ~= vy then vy = 0 end
	local down = math.max(-vy, 0)
	local h = tonumber(horizontalSpeed) or 0
	if h ~= h or h < 0 then h = 0 end
	local speed = math.sqrt(down * down + h * h * 0.16)
	local scale = (speed - 2) / 30
	if scale < 0.12 then return 0.12 end
	if scale > 1 then return 1 end
	return scale
end

-- 0..1 shallow-water step splash scale (zero when swimming/deep/too slow).
function Pure.stepSplashScale(speed, depth)
	local d = tonumber(depth) or 0
	if d ~= d or d <= 0.04 or d >= 1.05 then
		return 0
	end
	local s = tonumber(speed) or 0
	if s ~= s or s < 0 then s = 0 end
	local speedT = math.clamp(s / 16, 0, 1)
	if speedT <= 0.05 then
		return 0
	end
	local shallowT = math.clamp(1 - (d - 0.04) / 1.01, 0.15, 1)
	return math.clamp(speedT * (0.55 + 0.45 * shallowT), 0, 1)
end

-- Horizontal character-vs-water relative velocity -> drag magnitude + direction.
function Pure.relativeWaterDrag(characterVelocity, waterVelocity, referenceSpeed)
	local cv = if typeof(characterVelocity) == "Vector3" then characterVelocity else ZERO
	local wv = if typeof(waterVelocity) == "Vector3" then waterVelocity else ZERO
	local rel = Vector3.new(cv.X - wv.X, 0, cv.Z - wv.Z)
	local ref = tonumber(referenceSpeed) or 16
	if ref ~= ref or ref <= 0 then
		ref = 16
	end
	local speed = rel.Magnitude
	local drag = if speed == speed then math.clamp(speed / ref, 0, 1) else 0
	return { Relative = rel, Speed = speed, Drag = drag }
end

-- 0..1 surface wake ribbon scale while swimming near the surface.
function Pure.swimWakeScale(speed, depth, relativeSpeed, referenceSpeed)
	local d = tonumber(depth) or 0
	if d ~= d or d < 0.06 or d > 1.35 then
		return 0
	end
	local ref = tonumber(referenceSpeed) or 16
	if ref ~= ref or ref <= 0 then
		ref = 16
	end
	local s = tonumber(speed) or 0
	if s ~= s or s < 0 then s = 0 end
	local stroke = math.clamp(s / ref, 0, 1)
	if stroke <= 0.05 then
		return 0
	end
	local surfaceT = math.clamp(1 - math.abs(d - 0.42) / 0.95, 0, 1)
	local rel = tonumber(relativeSpeed) or 0
	if rel ~= rel or rel < 0 then rel = 0 end
	local dragT = math.clamp(rel / ref, 0, 1)
	return math.clamp(stroke * surfaceT * (0.55 + 0.45 * dragT), 0, 1)
end

OceanSwim.Pure = Pure

function OceanSwim.new(OceanWaves, OceanConfig, options)
	options = options or {}
	local self = setmetatable({}, OceanSwim)
	self.OceanWaves = OceanWaves
	self.OceanConfig = OceanConfig
	self.WaveSet = options.waveSet
	self.DropletTexture = options.dropletTexture
	self.Player = Players.LocalPlayer
	self.Character = nil
	self.Root = nil
	self.Humanoid = nil
	self.Swimming = false
	self.Underwater = false
	self.Depth = 0
	self.SurfaceY = 0
	self.LastSpeed = 0
	self.Running = false
	self.Connections = {}
	self.UnderwaterTint = nil
	self.BubbleRig = nil
	self.BubbleEmitter = nil
	self.LightShafts = {}
	-- Dive input state.
	self.TouchDive = 0 -- API/attr driven touch dive: +1 descend, -1 ascend
	self.GamepadInput = { up = false, down = false }
	self.Diving = false
	self.Ascending = false
	self.DiveInput = 0
	self.SpeedScale = 1
	self.VerticalSpeed = 0
	self.DepthFactor = 0
	self.SurfaceCameraY = 0
	-- Underwater visibility hysteresis.
	self.UnderwaterCandidate = false
	self.UnderwaterCandidateTime = 0
	self.DeferToOceanTint = options.deferTint ~= false
	-- Saved humanoid properties (restored on exit/reset/death/stop).
	self.SavedHumanoid = nil
	self.DiedConnection = nil
	-- Character water interaction presentation (pooled cues; no physics change).
	self.WaterSampler = options.waterSampler
	self.WaterSampleScratch = if OceanWaves ~= nil and type(OceanWaves.newSampleTable) == "function"
		then OceanWaves.newSampleTable()
		else nil
	self._sampleOpts = { iterations = 2, polish = false }
	self.WakeTexture = options.wakeTexture or options.dropletTexture
	self._wakePoolMax = math.clamp(math.floor(tonumber(options.wakePoolSize) or 10), 2, 16)
	self._wakeRig = nil
	self._wakeSlots = nil
	self._prevDepth = nil
	self._stepAccum = 0
	self._strokeAccum = 0
	self._exhaleAccum = 0
	self.WaterDrag = 0
	self.WaterDragDir = Vector3.new(0, 0, 1)
	self.WaterCuesActive = 0
	return self
end

function OceanSwim:_setupCharacter(character)
	if self.DiedConnection ~= nil then
		self.DiedConnection:Disconnect()
		self.DiedConnection = nil
	end
	if self.Swimming then
		self:_exitSwim(false)
	end
	-- Restore any humanoid from the previous character before swapping.
	self:_restoreHumanoid()
	self.Character = character
	self.Root = character:WaitForChild("HumanoidRootPart", 10)
	self.Humanoid = character:FindFirstChildOfClass("Humanoid")
	self.Swimming = false
	self.UnderwaterCandidate = false
	self.UnderwaterCandidateTime = 0
	self._prevDepth = nil
	self._stepAccum = 0
	self._strokeAccum = 0
	self._exhaleAccum = 0
	self:_restoreHumanoid()
	if self.Humanoid ~= nil then
		self.DiedConnection = self.Humanoid.Died:Connect(function()
			self:_exitSwim(false)
			self:_restoreHumanoid()
			self.Swimming = false
			self.Diving = false
			self.Ascending = false
		end)
	end
end

function OceanSwim:_captureHumanoid()
	if self.Humanoid == nil or self.SavedHumanoid ~= nil then
		return
	end
	local humanoid = self.Humanoid
	local jumping, swimmingState = true, true
	pcall(function()
		jumping = humanoid:GetStateEnabled(Enum.HumanoidStateType.Jumping)
		swimmingState = humanoid:GetStateEnabled(Enum.HumanoidStateType.Swimming)
	end)
	self.SavedHumanoid = {
		WalkSpeed = humanoid.WalkSpeed,
		JumpPower = humanoid.JumpPower,
		JumpHeight = humanoid.JumpHeight,
		Jumping = jumping,
		Swimming = swimmingState,
	}
end

function OceanSwim:_enterSwim()
	if self.Swimming or self.Humanoid == nil then
		return
	end
	self:_captureHumanoid()
	self.Swimming = true
	self.Humanoid.WalkSpeed = 0
	self.Humanoid.JumpPower = 0
	self.Humanoid.JumpHeight = 0
	pcall(function()
		self.Humanoid:SetStateEnabled(Enum.HumanoidStateType.Jumping, false)
		self.Humanoid:SetStateEnabled(Enum.HumanoidStateType.Swimming, false)
	end)
end

function OceanSwim:_restoreHumanoid()
	if self.Humanoid == nil then
		self.SavedHumanoid = nil
		return
	end
	local saved = self.SavedHumanoid
	local humanoid = self.Humanoid
	humanoid.WalkSpeed = if saved ~= nil then saved.WalkSpeed else NORMAL_WALK_SPEED
	humanoid.JumpPower = if saved ~= nil then saved.JumpPower else NORMAL_JUMP_POWER
	humanoid.JumpHeight = if saved ~= nil then saved.JumpHeight else NORMAL_JUMP_HEIGHT
	local jumping = if saved ~= nil then saved.Jumping else true
	local swimmingState = if saved ~= nil then saved.Swimming else true
	pcall(function()
		humanoid:SetStateEnabled(Enum.HumanoidStateType.Jumping, jumping)
		humanoid:SetStateEnabled(Enum.HumanoidStateType.Swimming, swimmingState)
		humanoid:SetStateEnabled(Enum.HumanoidStateType.GettingUp, true)
	end)
	self.SavedHumanoid = nil
end

function OceanSwim:_exitSwim(boost)
	if not self.Swimming then
		self:_restoreHumanoid()
		return
	end
	self.Swimming = false
	self.Diving = false
	self.Ascending = false
	self.DiveInput = 0
	self.SpeedScale = 1
	self.VerticalSpeed = 0
	self:_restoreHumanoid()
	if self.Root ~= nil and boost and self.Root.Parent ~= nil then
		self.Root.AssemblyLinearVelocity = Vector3.new(
			self.Root.AssemblyLinearVelocity.X,
			14,
			self.Root.AssemblyLinearVelocity.Z
		)
	end
end

function OceanSwim:_buildEffects()
	-- Underwater camera color tint (camera-child post effect, local only).
	local cam = Workspace.CurrentCamera
	if cam ~= nil then
		local cc = cam:FindFirstChild("OceanUnderwaterTint")
		if cc == nil then
			cc = Instance.new("ColorCorrectionEffect")
			cc.Name = "OceanUnderwaterTint"
			cc.Brightness = -0.06
			cc.Contrast = 0.12
			cc.Saturation = 0.16
			cc.TintColor = Color3.fromRGB(12, 82, 116)
			cc.Enabled = false
			cc.Parent = cam
		end
		self.UnderwaterTint = cc
	end

	-- Bubble emitter rig that follows the camera when underwater.
	local rig = Instance.new("Part")
	rig.Name = "OceanBubbleRig"
	rig.Anchored = true
	rig.CanCollide = false
	rig.CanQuery = false
	rig.CanTouch = false
	rig.CastShadow = false
	rig.Transparency = 1
	rig.Size = Vector3.new(1, 1, 1)
	rig.CFrame = CFrame.new(0, -500, 0)
	rig.Parent = Workspace
	self.BubbleRig = rig

	local attachment = Instance.new("Attachment")
	attachment.Name = "BubbleAttachment"
	attachment.Position = Vector3.zero
	attachment.Parent = rig

	local emitter = Instance.new("ParticleEmitter")
	emitter.Name = "UnderwaterBubbles"
	emitter.Enabled = false
	emitter.Rate = 0
	emitter.Lifetime = NumberRange.new(1.8, 3.2)
	emitter.Speed = NumberRange.new(0.8, 2.4)
	emitter.SpreadAngle = Vector2.new(180, 180)
	emitter.Acceleration = Vector3.new(0, 8.0, 0)
	emitter.Drag = 0.3
	emitter.Rotation = NumberRange.new(-40, 40)
	emitter.RotSpeed = NumberRange.new(-60, 60)
	emitter.Size = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.25),
		NumberSequenceKeypoint.new(0.35, 0.65),
		NumberSequenceKeypoint.new(1, 0.3),
	})
	emitter.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.25),
		NumberSequenceKeypoint.new(0.75, 0.35),
		NumberSequenceKeypoint.new(1, 1.0),
	})
	emitter.Color = ColorSequence.new({
		ColorSequenceKeypoint.new(0, Color3.fromRGB(224, 250, 255)),
		ColorSequenceKeypoint.new(0.5, Color3.fromRGB(154, 250, 241)),
		ColorSequenceKeypoint.new(1, Color3.fromRGB(143, 211, 255)),
	})
	emitter.LightEmission = 0.45
	emitter.LightInfluence = 0.15
	emitter.Shape = Enum.ParticleEmitterShape.Box
	emitter.ShapeStyle = Enum.ParticleEmitterShapeStyle.Volume
	emitter.ShapeInOut = Enum.ParticleEmitterShapeInOut.Outward
	emitter.Orientation = Enum.ParticleOrientation.FacingCamera
	emitter.ZOffset = 0.1
	if self.DropletTexture ~= nil and self.DropletTexture ~= "" then
		emitter.Texture = self.DropletTexture
	end
	emitter.Parent = attachment
	self.BubbleEmitter = emitter

	-- Tapered additive light shafts visible only underwater.
	local shaftFolder = Instance.new("Folder")
	shaftFolder.Name = "OceanLightShafts"
	shaftFolder.Parent = rig
	self.ShaftFolder = shaftFolder
	for i = 1, 4 do
		local attach = Instance.new("Attachment")
		attach.Name = "Shaft_" .. i
		attach.Parent = rig
		local beam = Instance.new("Beam")
		beam.Name = "LightShaft_" .. i
		beam.Enabled = false
		beam.Attachment0 = attach
		beam.Attachment1 = attach
		beam.FaceCamera = true
		beam.Color = ColorSequence.new({
			ColorSequenceKeypoint.new(0, Color3.fromRGB(154, 250, 241)),
			ColorSequenceKeypoint.new(0.5, Color3.fromRGB(90, 242, 227)),
			ColorSequenceKeypoint.new(1, Color3.fromRGB(39, 178, 231)),
		})
		beam.Transparency = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 0.72),
			NumberSequenceKeypoint.new(0.35, 0.82),
			NumberSequenceKeypoint.new(1, 1.0),
		})
		beam.Width0 = 1.2
		beam.Width1 = 5.5
		beam.LightEmission = 1
		beam.LightInfluence = 0
		beam.Segments = 2
		beam.Parent = shaftFolder
		self.LightShafts[i] = { attach = attach, beam = beam, phase = i * 1.7 }
	end

	-- Pooled character wake/step/entry ripple stamps (bounded, built once).
	local wakeFolder = Instance.new("Folder")
	wakeFolder.Name = "OceanSwimWakeRig"
	wakeFolder.Parent = Workspace
	self._wakeRig = wakeFolder
	local maxSlots = self._wakePoolMax or 10
	if (UserInputService.TouchEnabled and not UserInputService.KeyboardEnabled)
		or Workspace:GetAttribute("StormForceMobile") == true
	then
		maxSlots = math.min(maxSlots, 6)
	end
	local slots = {}
	for i = 1, maxSlots do
		local part = Instance.new("Part")
		part.Name = "SwimRipple" .. tostring(i)
		part.Anchored = true
		part.CanCollide = false
		part.CanQuery = false
		part.CanTouch = false
		part.CastShadow = false
		part.Transparency = 1
		part.Size = Vector3.new(2, 0.04, 2)
		part.CFrame = CFrame.new(0, -500, 0)
		part.Material = Enum.Material.SmoothPlastic
		part.TopSurface = Enum.SurfaceType.Smooth
		part.BottomSurface = Enum.SurfaceType.Smooth
		part.Parent = wakeFolder

		local gui = Instance.new("SurfaceGui")
		gui.Name = "RippleGui"
		gui.Face = Enum.NormalId.Top
		gui.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
		gui.PixelsPerStud = 10
		gui.LightInfluence = 0
		gui.Brightness = 0.85
		gui.Enabled = false
		gui.Parent = part

		local img = Instance.new("ImageLabel")
		img.Name = "Ripple"
		img.BackgroundTransparency = 1
		img.Size = UDim2.fromScale(1, 1)
		img.Image = self.WakeTexture or ""
		img.ImageColor3 = Color3.fromRGB(214, 226, 232)
		img.ImageTransparency = 1
		img.ScaleType = Enum.ScaleType.Stretch
		img.Parent = gui

		slots[i] = {
			part = part,
			gui = gui,
			img = img,
			active = false,
			age = 0,
			life = 0.6,
			pos = ZERO,
			vel = ZERO,
			normal = UP,
			size = 2.5,
			opacity = 0.38,
			kind = "step",
			dirX = 0,
			dirZ = 1,
		}
	end
	self._wakeSlots = slots
end

-- Water sampler read for presentation cues only (does not alter movement or
-- physics). Prefers configured WaterSurfaceSampler, falls back to the shared
-- OceanWaves Eulerian surface info (height/normal/velocity).
function OceanSwim:_sampleWaterInfo(x, z, time)
	local sampler = self.WaterSampler
	if sampler ~= nil and type(sampler.sample) == "function" then
		local ok, res = pcall(sampler.sample, Vector3.new(x, 0, z), time, self.WaterSampleScratch)
		if ok and type(res) == "table" then
			return res
		end
	end
	if self.WaveSet == nil or self.OceanWaves == nil or type(self.OceanWaves.getSurfaceInfo) ~= "function" then
		return nil
	end
	local scratch = self.WaterSampleScratch
	if scratch == nil then
		scratch = {}
		self.WaterSampleScratch = scratch
	end
	local ok, res = pcall(self.OceanWaves.getSurfaceInfo, self.WaveSet, x, z, time, self._sampleOpts, scratch)
	if ok and type(res) == "table" then
		return res
	end
	return nil
end

local function wakeBasis(normal, dx, dz)
	local n = normal
	if typeof(n) ~= "Vector3" or n.Magnitude < 1.0e-5 then
		n = UP
	else
		n = n.Unit
	end
	if n.Y < 0.15 then
		n = Vector3.new(n.X, 0.15, n.Z)
		n = if n.Magnitude < 1.0e-4 then UP else n.Unit
	end
	local tx, tz = tonumber(dx) or 0, tonumber(dz) or 0
	local mag = math.sqrt(tx * tx + tz * tz)
	if mag < 1.0e-4 then
		tx, tz = 0, 1
	else
		tx, tz = tx / mag, tz / mag
	end
	local dot = n.X * tx + n.Z * tz
	local along = Vector3.new(tx - n.X * dot, -n.Y * dot, tz - n.Z * dot)
	if along.Magnitude < 1.0e-4 then
		along = Vector3.new(0, 0, 1)
	else
		along = along.Unit
	end
	local side = n:Cross(along)
	if side.Magnitude < 1.0e-4 then
		side = Vector3.new(1, 0, 0)
	else
		side = side.Unit
	end
	return side, n, along
end

function OceanSwim:_applyWakeCue(slot)
	local progress = math.clamp(slot.age / math.max(slot.life, 0.01), 0, 1)
	local side, up, along = wakeBasis(slot.normal, slot.dirX, slot.dirZ)
	local grow = 0.45 + 0.85 * progress
	local scale = slot.size * grow
	slot.part.CFrame = CFrame.fromMatrix(slot.pos + up * 0.09, side, up, along)
	slot.part.Size = Vector3.new(scale * 0.82, 0.04, scale * (1.0 + 0.4 * progress))
	local fadeIn = math.min(progress / 0.14, 1)
	fadeIn = fadeIn * fadeIn * (3 - 2 * fadeIn)
	local fadeOut = math.min((1 - progress) / 0.55, 1)
	fadeOut = fadeOut * fadeOut * (3 - 2 * fadeOut)
	local alpha = math.clamp((slot.opacity or 0.3) * fadeIn * fadeOut, 0, 0.5)
	slot.img.ImageTransparency = 1.0 - alpha
end

function OceanSwim:_spawnWakeCue(kind, x, y, z, size, life, opacity, normal, waterVel)
	local slots = self._wakeSlots
	if slots == nil or #slots == 0 then
		return false
	end
	local best, bestFrac = nil, -1
	for i = 1, #slots do
		local s = slots[i]
		if not s.active then
			best = s
			break
		end
		local frac = s.age / math.max(s.life, 0.01)
		if frac > bestFrac then
			bestFrac = frac
			best = s
		end
	end
	if best == nil then
		return false
	end
	local n = normal
	if typeof(n) ~= "Vector3" or n.Magnitude < 1.0e-4 then
		n = UP
	else
		n = n.Unit
	end
	best.active = true
	best.age = 0
	best.life = tonumber(life) and math.clamp(life, 0.25, 1.6) or 0.6
	best.pos = Vector3.new(x, (tonumber(y) or 0) + 0.06, z)
	best.vel = if typeof(waterVel) == "Vector3" then waterVel else ZERO
	best.normal = n
	best.size = math.clamp(tonumber(size) or 2.5, 0.8, 7.0)
	best.opacity = math.clamp(tonumber(opacity) or 0.3, 0, 0.6)
	best.kind = kind or "step"
	local d = self.WaterDragDir
	best.dirX, best.dirZ = (d and d.X) or 0, (d and d.Z) or 1
	if math.abs(best.dirX) + math.abs(best.dirZ) < 1.0e-4 then
		best.dirX, best.dirZ = 0, 1
	end
	best.gui.Enabled = true
	best.img.ImageTransparency = 1
	self:_applyWakeCue(best)
	return true
end

function OceanSwim:_parkWakeCue(slot)
	slot.active = false
	slot.gui.Enabled = false
	slot.img.ImageTransparency = 1
	slot.part.CFrame = CFrame.new(0, -500, 0)
	slot.vel = ZERO
end

function OceanSwim:_parkAllWakeCues()
	local slots = self._wakeSlots
	if slots == nil then
		return
	end
	for i = 1, #slots do
		if slots[i].active then
			self:_parkWakeCue(slots[i])
		end
	end
	self.WaterCuesActive = 0
end

function OceanSwim:_updateWakeCues(dt)
	local slots = self._wakeSlots
	if slots == nil then
		return
	end
	local activeCount = 0
	for i = 1, #slots do
		local s = slots[i]
		if s.active then
			s.age += dt
			if s.age >= s.life then
				self:_parkWakeCue(s)
			else
				local v = s.vel
				if v ~= nil and (v.X ~= 0 or v.Z ~= 0) then
					-- Ripples drift with the sampled surface water velocity.
					s.pos = Vector3.new(s.pos.X + v.X * dt * 0.6, s.pos.Y, s.pos.Z + v.Z * dt * 0.6)
				end
				self:_applyWakeCue(s)
				activeCount += 1
			end
		end
	end
	self.WaterCuesActive = activeCount
end

-- Entry splash / shallow step splash / surface stroke wake / submerged stroke
-- bubbles / relative water drag cues. Bounded pool, presentation only.
function OceanSwim:_updateWaterCues(time, dt)
	local root = self.Root
	local humanoid = self.Humanoid
	if root == nil or humanoid == nil or root.Parent == nil or humanoid.Health <= 0 then
		self:_parkAllWakeCues()
		self._prevDepth = nil
		self.WaterDrag = 0
		return
	end
	local pos = root.Position
	local depth = self.Depth or 0
	local vel = root.AssemblyLinearVelocity
	local hSpeed = math.sqrt(vel.X * vel.X + vel.Z * vel.Z)
	local info = self:_sampleWaterInfo(pos.X, pos.Z, time)
	local waterVel = ZERO
	local normal = UP
	if info ~= nil then
		local wv = if typeof(info.Velocity) == "Vector3" then info.Velocity
			elseif typeof(info.velocity) == "Vector3" then info.velocity
			else nil
		if wv ~= nil then
			waterVel = wv
		end
		local n = if typeof(info.Normal) == "Vector3" then info.Normal
			elseif typeof(info.normal) == "Vector3" then info.normal
			else nil
		if n ~= nil and n.Magnitude > 1.0e-4 then
			normal = n.Unit
		end
	end
	local dragInfo = Pure.relativeWaterDrag(vel, waterVel, 16)
	self.WaterDrag = dragInfo.Drag
	if dragInfo.Relative.Magnitude > 1.0e-3 then
		self.WaterDragDir = dragInfo.Relative.Unit
	end
	local surfaceY = self.SurfaceY or 0

	-- Entry splash when crossing air -> water.
	local prevDepth = self._prevDepth
	if prevDepth ~= nil then
		local entryScale = Pure.entrySplashScale(prevDepth, depth, vel.Y, hSpeed)
		if entryScale > 0 then
			local normalOffset = Vector3.new(normal.X, 0, normal.Z) * (0.5 + 0.8 * entryScale)
			local size = 2.2 + 4.2 * entryScale
			self:_spawnWakeCue(
				"entry",
				pos.X + normalOffset.X,
				surfaceY,
				pos.Z + normalOffset.Z,
				size,
				0.85 + 0.35 * entryScale,
				0.32 + 0.24 * entryScale,
				normal,
				waterVel
			)
			if self.BubbleEmitter ~= nil and self._VisualUnderwater == true and entryScale > 0.55 then
				pcall(function()
					self.BubbleEmitter:Emit(3)
				end)
			end
		end
	end

	-- Shallow-water step splashes while walking.
	if not self.Swimming and depth > 0.04 and depth < 1.05 and hSpeed > 1.5 then
		self._stepAccum = (self._stepAccum or 0) + math.max(hSpeed, 1) * dt
		if self._stepAccum >= 3.4 then
			self._stepAccum = 0
			local stepScale = Pure.stepSplashScale(hSpeed, depth)
			if stepScale > 0 then
				self:_spawnWakeCue(
					"step",
					pos.X,
					surfaceY,
					pos.Z,
					1.0 + 1.7 * stepScale,
					0.42 + 0.22 * stepScale,
					0.20 + 0.19 * stepScale,
					normal,
					waterVel
				)
			end
		end
	else
		self._stepAccum = 0
	end

	-- Surface stroke wake rings + submerged stroke/exhalation bubbles.
	if self.Swimming then
		local wakeScale = Pure.swimWakeScale(hSpeed, depth, dragInfo.Speed, 15)
		local stride = math.max(0.34, 0.95 - 0.5 * wakeScale)
		self._strokeAccum = (self._strokeAccum or 0) + dt
		if self._strokeAccum >= stride then
			self._strokeAccum = 0
			if wakeScale > 0.04 then
				local dir = self.WaterDragDir
				self:_spawnWakeCue(
					"wake",
					pos.X - dir.X * 0.9,
					surfaceY,
					pos.Z - dir.Z * 0.9,
					1.6 + 2.6 * wakeScale,
					0.55 + 0.35 * wakeScale,
					0.20 + 0.21 * wakeScale,
					normal,
					waterVel
				)
			end
			if depth > 1.4 and self.BubbleEmitter ~= nil and self._VisualUnderwater == true then
				pcall(function()
					self.BubbleEmitter:Emit(2)
				end)
			end
		end
		if depth > 1.6 then
			self._exhaleAccum = (self._exhaleAccum or 0) + dt
			if self._exhaleAccum >= 3.6 then
				self._exhaleAccum = 0
				if self.BubbleEmitter ~= nil and self._VisualUnderwater == true then
					pcall(function()
						self.BubbleEmitter:Emit(2)
					end)
				end
			end
		else
			self._exhaleAccum = 0
		end
	else
		self._strokeAccum = 0
		self._exhaleAccum = 0
	end

	self._prevDepth = depth
	self:_updateWakeCues(dt)
end

function OceanSwim:_computeUnderwater(time, camCF, dt)
	local camPos = camCF.Position
	local camSurface = self.OceanWaves.getHeight(self.WaveSet, camPos.X, camPos.Z, time, { iterations = 2, polish = false })
	self.SurfaceCameraY = camSurface
	local camDepth = camSurface - camPos.Y
	local rootDepth = nil
	if self.Root ~= nil and self.Root.Parent ~= nil then
		local rp = self.Root.Position
		local rootSurface = self.OceanWaves.getHeight(self.WaveSet, rp.X, rp.Z, time, { iterations = 2, polish = false })
		rootDepth = rootSurface - rp.Y
	end
	-- Camera/root consistency: the camera decides the view, but a deliberate
	-- deep dive (root well below the surface) keeps the underwater state even
	-- if a third-person camera skims just above a swell.
	local localUnder = camDepth > UNDERWATER_ENTER_MARGIN
		or (rootDepth ~= nil and rootDepth > DEEP_DIVE_ROOT_DEPTH and camDepth > -2.5)
	local localAbove = camDepth < -UNDERWATER_EXIT_MARGIN and (rootDepth == nil or rootDepth < 0.35)

	local target = self.Underwater
	if not self.Underwater then
		if localUnder then
			target = true
		end
	else
		if localAbove then
			target = false
		end
	end
	if target ~= self.Underwater then
		if self.UnderwaterCandidate ~= target then
			self.UnderwaterCandidate = target
			self.UnderwaterCandidateTime = 0
		end
		self.UnderwaterCandidateTime += dt
		if self.UnderwaterCandidateTime >= UNDERWATER_HOLD then
			self.Underwater = target
			self.UnderwaterCandidateTime = 0
		end
	else
		self.UnderwaterCandidate = self.Underwater
		self.UnderwaterCandidateTime = 0
	end
end

function OceanSwim:_updateUnderwaterEffects(time, camCF, dt)
	local cam = Workspace.CurrentCamera
	if cam == nil or self.WaveSet == nil then
		return
	end
	self:_computeUnderwater(time, camCF, dt or 0)
	local underwater = self.Underwater
	local camPos = camCF.Position
	local camSurface = self.SurfaceCameraY

	-- When OceanClient's single underwater state is active it owns tint,
	-- bubbles and light shafts (StormOceanClient + UnderwaterVisibilityController).
	-- In that mode OceanSwim only tracks depth/swim state and leaves the look
	-- to those owners, avoiding duplicate ColorCorrectionEffects / bubble rigs.
	local sharedState = Workspace:GetAttribute("OceanCameraUnderwater")
	local deferVisuals = self.DeferToOceanTint and sharedState ~= nil
	local visualUnderwater = underwater and not deferVisuals

	if visualUnderwater ~= (self._VisualUnderwater == true) or self.UnderwaterTint == nil then
		self._VisualUnderwater = visualUnderwater
		if self.UnderwaterTint ~= nil then
			self.UnderwaterTint.Enabled = visualUnderwater
		end
		if self.BubbleEmitter ~= nil then
			self.BubbleEmitter.Enabled = visualUnderwater
			self.BubbleEmitter.Rate = if visualUnderwater then 20 else 0
		end
		for i = 1, #self.LightShafts do
			self.LightShafts[i].beam.Enabled = visualUnderwater
		end
	end
	if self.BubbleRig ~= nil then
		if visualUnderwater then
			self.BubbleRig.CFrame = CFrame.new(camPos + camCF.LookVector * 5)
		else
			self.BubbleRig.CFrame = CFrame.new(0, -500, 0)
		end
	end
	if visualUnderwater then
		local camLook = camCF.LookVector
		local right = camCF.RightVector
		for i = 1, #self.LightShafts do
			local shaft = self.LightShafts[i]
			local side = (i - 2.5) * 7.0 + math.sin(time * 0.35 + shaft.phase) * 1.8
			local base = camPos + right * side + camLook * 12.0
			local topPos = Vector3.new(base.X - 3.5, camSurface + 0.4, base.Z - 1.5)
			local bottomPos = Vector3.new(base.X + 2.5 + side * 0.1, camSurface - 22.0, base.Z + 2.0)
			shaft.attach.Position = topPos - self.BubbleRig.Position
			-- Beam uses one attachment for both ends, so position via child attachments.
			-- Reuse a second attachment stored on the rig for the bottom endpoint.
			if shaft.endAttach == nil then
				local endA = Instance.new("Attachment")
				endA.Name = "ShaftEnd_" .. i
				endA.Parent = self.BubbleRig
				shaft.endAttach = endA
				shaft.beam.Attachment0 = shaft.attach
				shaft.beam.Attachment1 = endA
			end
			shaft.endAttach.Position = bottomPos - self.BubbleRig.Position
		end
	end
end

local function normalizeDiveValue(value)
	if value == true then
		return 1
	elseif value == false or value == nil then
		return 0
	elseif type(value) == "number" then
		if value ~= value then
			return 0
		end
		return math.clamp(value, -1, 1)
	end
	return 0
end

-- Public dive API for touch controls / external UI.
-- state: +1 (or true) descend, -1 ascend, 0 release; accepts "Down"/"Up"/"Release".
function OceanSwim:setTouchDive(state)
	if state == "Down" or state == "Dive" then
		self.TouchDive = 1
	elseif state == "Up" or state == "Ascend" then
		self.TouchDive = -1
	elseif state == "Release" or state == "None" then
		self.TouchDive = 0
	else
		self.TouchDive = normalizeDiveValue(state)
	end
end

function OceanSwim:getDiveState()
	return {
		Swimming = self.Swimming,
		Diving = self.Diving,
		Ascending = self.Ascending,
		DiveInput = self.DiveInput,
		Depth = self.Depth,
		SpeedScale = self.SpeedScale,
		TouchDive = self.TouchDive,
		Underwater = self.Underwater,
	}
end

function OceanSwim:_depthSpeedScale(depth)
	local t = math.clamp((depth - DEEP_START) / (DEEP_FULL - DEEP_START), 0, 1)
	self.DepthFactor = t
	return 1 - t * (1 - MIN_SPEED_SCALE)
end

function OceanSwim:_updateSwim(time, dt)
	local root = self.Root
	local humanoid = self.Humanoid
	if root == nil or humanoid == nil or root.Parent == nil then
		return
	end
	if humanoid.Health <= 0 then
		if self.Swimming then
			self:_exitSwim(false)
		else
			self:_restoreHumanoid()
		end
		return
	end
	local pos = root.Position
	local surfaceY = self.OceanWaves.getHeight(self.WaveSet, pos.X, pos.Z, time)
	local depth = surfaceY - pos.Y
	self.Depth = depth
	self.SurfaceY = surfaceY
	self.SpeedScale = self:_depthSpeedScale(depth)

	if not self.Swimming then
		if depth > ENTER_DEPTH then
			self:_enterSwim()
		end
	else
		if depth < EXIT_DEPTH then
			self:_exitSwim(false)
		end
	end

	if self.Swimming then
		local cam = Workspace.CurrentCamera
		if cam == nil then
			return
		end
		local look = cam.CFrame.LookVector
		local forward = Vector3.new(look.X, 0, look.Z)
		if forward.Magnitude > 1e-4 then
			forward = forward.Unit
		else
			forward = Vector3.new(0, 0, -1)
		end
		local right = Vector3.new(-forward.Z, 0, forward.X)

		local moveX, moveZ = 0, 0
		if UserInputService:IsKeyDown(Enum.KeyCode.W) then moveZ += 1 end
		if UserInputService:IsKeyDown(Enum.KeyCode.S) then moveZ -= 1 end
		if UserInputService:IsKeyDown(Enum.KeyCode.D) then moveX += 1 end
		if UserInputService:IsKeyDown(Enum.KeyCode.A) then moveX -= 1 end
		local horiz = forward * moveZ + right * moveX
		local speedScale = self.SpeedScale
		local swimSpeed = SWIM_SPEED * speedScale
		if horiz.Magnitude > 1e-4 then
			horiz = horiz.Unit * swimSpeed
		end

		-- Controlled dive/ascend:
		--   keyboard: Space/E ascend, LeftControl/RightControl/Q descend
		--   gamepad: L2 ascend, R2 descend
		--   touch: Workspace attribute "UnderwaterTouchDive" or :setTouchDive()
		local attrDive = normalizeDiveValue(Workspace:GetAttribute("UnderwaterTouchDive"))
		local touchDive = attrDive
		if touchDive == 0 then
			touchDive = normalizeDiveValue(self.TouchDive)
		end

		local upHeld = UserInputService:IsKeyDown(Enum.KeyCode.Space)
			or UserInputService:IsKeyDown(Enum.KeyCode.E)
			or self.GamepadInput.up
			or touchDive < -0.1
		local downHeld = UserInputService:IsKeyDown(Enum.KeyCode.LeftControl)
			or UserInputService:IsKeyDown(Enum.KeyCode.RightControl)
			or UserInputService:IsKeyDown(Enum.KeyCode.Q)
			or self.GamepadInput.down
			or touchDive > 0.1
		local upInput = if upHeld then 1 else 0
		local downInput = if downHeld and not upHeld then 1 else 0
		self.Diving = downInput == 1
		self.Ascending = upInput == 1
		self.DiveInput = upInput - downInput

		-- Jump out when near the surface and pressing up.
		if upInput == 1 and depth < 0.95 then
			self:_exitSwim(true)
			return
		end

		local vertical
		if upInput == 1 or downInput == 1 then
			vertical = (upInput - downInput) * SWIM_SPEED * DIVE_VERTICAL_FACTOR * speedScale
		else
			-- Natural buoyancy floats the player back toward the surface. Near
			-- the surface it settles at the half-submerged resting depth; deeper
			-- water uses a gentle drift so the reef is explorable without input.
			local maxRise = if depth > 6 then DEEP_BUOYANCY_MAX else 7.5
			vertical = math.clamp((depth - TARGET_DEPTH) * 3.2, -2.5, maxRise)
			-- small wave-following bob
			vertical += math.sin(time * 1.6) * 0.15
		end
		self.VerticalSpeed = vertical
		local targetVel = horiz + Vector3.new(0, vertical, 0)
		root.AssemblyLinearVelocity = targetVel
		root.AssemblyAngularVelocity = Vector3.new(0, root.AssemblyAngularVelocity.Y * 0.5, 0)
		self.LastSpeed = targetVel.Magnitude
	else
		self.Diving = false
		self.Ascending = false
		self.DiveInput = 0
		self.VerticalSpeed = root.AssemblyLinearVelocity.Y
		self.LastSpeed = root.AssemblyLinearVelocity.Magnitude
	end
end

function OceanSwim:start()
	if self.Running then
		return
	end
	self.Running = true
	self:_buildEffects()

	if self.Player.Character ~= nil then
		self:_setupCharacter(self.Player.Character)
	end
	self.Connections[#self.Connections + 1] = self.Player.CharacterAdded:Connect(function(character)
		self:_setupCharacter(character)
	end)
	self.Connections[#self.Connections + 1] = self.Player.CharacterRemoving:Connect(function()
		if self.DiedConnection ~= nil then
			self.DiedConnection:Disconnect()
			self.DiedConnection = nil
		end
		self:_exitSwim(false)
		self:_restoreHumanoid()
		self.Character = nil
		self.Root = nil
		self.Humanoid = nil
	end)

	self.Connections[#self.Connections + 1] = UserInputService.InputBegan:Connect(function(input, processed)
		if processed then
			return
		end
		if input.KeyCode == Enum.KeyCode.ButtonR2 or input.KeyCode == Enum.KeyCode.ButtonR3 then
			self.GamepadInput.down = true
		elseif input.KeyCode == Enum.KeyCode.ButtonL2 or input.KeyCode == Enum.KeyCode.ButtonL3 then
			self.GamepadInput.up = true
		end
	end)
	self.Connections[#self.Connections + 1] = UserInputService.InputEnded:Connect(function(input)
		if input.KeyCode == Enum.KeyCode.ButtonR2 or input.KeyCode == Enum.KeyCode.ButtonR3 then
			self.GamepadInput.down = false
		elseif input.KeyCode == Enum.KeyCode.ButtonL2 or input.KeyCode == Enum.KeyCode.ButtonL3 then
			self.GamepadInput.up = false
		end
	end)

	self.Connections[#self.Connections + 1] = RunService.RenderStepped:Connect(function(dt)
		if not self.Running or self.WaveSet == nil then
			return
		end
		local stepDt = math.clamp(if type(dt) == "number" and dt == dt then dt else 0, 0, 0.1)
		local time = Workspace:GetServerTimeNow()
		self:_updateSwim(time, stepDt)
		local cam = Workspace.CurrentCamera
		if cam ~= nil then
			self:_updateUnderwaterEffects(time, cam.CFrame, stepDt)
		end
		self:_updateWaterCues(time, stepDt)
	end)

	task.spawn(function()
		local folder = Workspace:FindFirstChild("OceanSwimDebug")
		if folder ~= nil then
			folder:Destroy()
		end
		folder = Instance.new("Folder")
		folder.Name = "OceanSwimDebug"
		folder.Parent = Workspace
		self.DebugFolder = folder
		while self.Running do
			task.wait(0.2)
			if self.DebugFolder ~= nil then
				self.DebugFolder:SetAttribute("Swimming", self.Swimming)
				self.DebugFolder:SetAttribute("Underwater", self.Underwater)
				self.DebugFolder:SetAttribute("Depth", self.Depth)
				self.DebugFolder:SetAttribute("SurfaceY", self.SurfaceY)
				self.DebugFolder:SetAttribute("RootY", if self.Root ~= nil then self.Root.Position.Y else 0)
				self.DebugFolder:SetAttribute("Speed", self.LastSpeed)
				self.DebugFolder:SetAttribute("Diving", self.Diving)
				self.DebugFolder:SetAttribute("Ascending", self.Ascending)
				self.DebugFolder:SetAttribute("DiveInput", self.DiveInput)
				self.DebugFolder:SetAttribute("SpeedScale", self.SpeedScale)
				self.DebugFolder:SetAttribute("VerticalSpeed", self.VerticalSpeed)
				self.DebugFolder:SetAttribute("TouchDive", self.TouchDive)
				self.DebugFolder:SetAttribute("DepthFactor", self.DepthFactor)
				self.DebugFolder:SetAttribute("SwimSpeed", SWIM_SPEED)
				self.DebugFolder:SetAttribute("MinSpeedScale", MIN_SPEED_SCALE)
				self.DebugFolder:SetAttribute("HumanoidSwimming", self.Swimming)
				self.DebugFolder:SetAttribute("HumanoidWalkSpeed", if self.Humanoid ~= nil then self.Humanoid.WalkSpeed else -1)
				self.DebugFolder:SetAttribute("UnderwaterSharedAttr", Workspace:GetAttribute("OceanCameraUnderwater") ~= nil)
				self.DebugFolder:SetAttribute("WaterDrag", self.WaterDrag or 0)
				self.DebugFolder:SetAttribute("WaterCuesActive", self.WaterCuesActive or 0)
			end
		end
	end)
end

function OceanSwim:stop()
	if not self.Running then
		return
	end
	self.Running = false
	for i = 1, #self.Connections do
		self.Connections[i]:Disconnect()
	end
	self.Connections = {}
	self.GamepadInput.up = false
	self.GamepadInput.down = false
	if self.DiedConnection ~= nil then
		self.DiedConnection:Disconnect()
		self.DiedConnection = nil
	end
	self:_exitSwim(false)
	self:_restoreHumanoid()
	if self.UnderwaterTint ~= nil then
		self.UnderwaterTint:Destroy()
		self.UnderwaterTint = nil
	end
	if self.BubbleRig ~= nil then
		self.BubbleRig:Destroy()
		self.BubbleRig = nil
	end
	if self._wakeRig ~= nil then
		self._wakeRig:Destroy()
		self._wakeRig = nil
	end
	self._wakeSlots = nil
	self.WaterCuesActive = 0
	if self.DebugFolder ~= nil then
		self.DebugFolder:Destroy()
		self.DebugFolder = nil
	end
end

function OceanSwim:destroy()
	self:stop()
end

return OceanSwim
