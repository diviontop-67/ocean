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
	if self.DebugFolder ~= nil then
		self.DebugFolder:Destroy()
		self.DebugFolder = nil
	end
end

function OceanSwim:destroy()
	self:stop()
end

return OceanSwim
