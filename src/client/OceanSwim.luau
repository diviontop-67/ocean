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
	return self
end

function OceanSwim:_setupCharacter(character)
	self.Character = character
	self.Root = character:WaitForChild("HumanoidRootPart", 10)
	self.Humanoid = character:FindFirstChildOfClass("Humanoid")
	self.Swimming = false
	self:_restoreHumanoid()
end

function OceanSwim:_enterSwim()
	if self.Swimming or self.Humanoid == nil then
		return
	end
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
		return
	end
	self.Humanoid.WalkSpeed = NORMAL_WALK_SPEED
	self.Humanoid.JumpPower = NORMAL_JUMP_POWER
	self.Humanoid.JumpHeight = 7.2
	pcall(function()
		self.Humanoid:SetStateEnabled(Enum.HumanoidStateType.Jumping, true)
	end)
end

function OceanSwim:_exitSwim(boost)
	if not self.Swimming then
		return
	end
	self.Swimming = false
	self:_restoreHumanoid()
	if self.Root ~= nil and boost then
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

function OceanSwim:_updateUnderwaterEffects(time, camCF)
	local cam = Workspace.CurrentCamera
	if cam == nil or self.WaveSet == nil then
		return
	end
	local camPos = camCF.Position
	local camSurface = self.OceanWaves.getHeight(self.WaveSet, camPos.X, camPos.Z, time, { iterations = 2, polish = false })
	local underwater = camPos.Y < camSurface - 0.05
	if underwater ~= self.Underwater then
		self.Underwater = underwater
		if self.UnderwaterTint ~= nil then
			self.UnderwaterTint.Enabled = underwater
		end
		if self.BubbleEmitter ~= nil then
			self.BubbleEmitter.Enabled = underwater
			self.BubbleEmitter.Rate = if underwater then 20 else 0
		end
		for i = 1, #self.LightShafts do
			self.LightShafts[i].beam.Enabled = underwater
		end
	end
	if self.BubbleRig ~= nil then
		if underwater then
			self.BubbleRig.CFrame = CFrame.new(camPos + camCF.LookVector * 5)
		else
			self.BubbleRig.CFrame = CFrame.new(0, -500, 0)
		end
	end
	if underwater then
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

function OceanSwim:_updateSwim(time, dt)
	local root = self.Root
	local humanoid = self.Humanoid
	if root == nil or humanoid == nil or root.Parent == nil or humanoid.Health <= 0 then
		return
	end
	local pos = root.Position
	local surfaceY = self.OceanWaves.getHeight(self.WaveSet, pos.X, pos.Z, time)
	local depth = surfaceY - pos.Y
	self.Depth = depth
	self.SurfaceY = surfaceY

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
		if horiz.Magnitude > 1e-4 then
			horiz = horiz.Unit * SWIM_SPEED
		end

		local upInput = (UserInputService:IsKeyDown(Enum.KeyCode.Space) or UserInputService:IsKeyDown(Enum.KeyCode.E)) and 1 or 0
		local downInput = (UserInputService:IsKeyDown(Enum.KeyCode.LeftControl) or UserInputService:IsKeyDown(Enum.KeyCode.Q)) and 1 or 0

		-- Jump out when near the surface and pressing up.
		if upInput == 1 and depth < 0.95 then
			self:_exitSwim(true)
			return
		end

		local vertical
		if upInput == 1 or downInput == 1 then
			vertical = (upInput - downInput) * SWIM_SPEED * 0.80
		else
			-- natural buoyancy floats the player to a half-submerged resting depth
			vertical = math.clamp((depth - TARGET_DEPTH) * 3.2, -2.5, 7.5)
			-- small wave-following bob
			vertical += math.sin(time * 1.6) * 0.15
		end
		local targetVel = horiz + Vector3.new(0, vertical, 0)
		root.AssemblyLinearVelocity = targetVel
		root.AssemblyAngularVelocity = Vector3.new(0, root.AssemblyAngularVelocity.Y * 0.5, 0)
		self.LastSpeed = targetVel.Magnitude
	else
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
		self:_exitSwim(false)
		self.Character = nil
		self.Root = nil
		self.Humanoid = nil
	end)

	self.Connections[#self.Connections + 1] = RunService.RenderStepped:Connect(function(dt)
		if not self.Running or self.WaveSet == nil then
			return
		end
		local time = Workspace:GetServerTimeNow()
		self:_updateSwim(time, dt)
		local cam = Workspace.CurrentCamera
		if cam ~= nil then
			self:_updateUnderwaterEffects(time, cam.CFrame)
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
	self:_exitSwim(false)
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
