--!nonstrict
--[[
StormBoatVfx - client VFX for StormBoat: continuous stern wake rings, bow spray
while moving, and impact splash bursts when the server reports a wave slam.
Bounded particle counts; pooled burst emitters; no per-frame allocations.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local StormBoatVfx = {}
StormBoatVfx.__index = StormBoatVfx

local DEFAULTS = {
	wakeRate = 8,
	bowRate = 6,
	maxWake = 40,
	maxBow = 30,
	wakeTexture = "rbxassetid://108004950191464", -- approved neutral splash ring
	dropletTexture = "rbxassetid://84982838027897",
}

local function makeAnchor(parent, name)
	local p = Instance.new("Part")
	p.Name = name
	p.Anchored = true
	p.CanCollide = false
	p.CanQuery = false
	p.CanTouch = false
	p.CastShadow = false
	p.Transparency = 1
	p.Size = Vector3.new(0.2, 0.2, 0.2)
	p.Parent = parent
	return p
end

local function newEmitter(parent, name, texture)
	local att = Instance.new("Attachment")
	att.Name = name .. "Att"
	att.Parent = parent
	local e = Instance.new("ParticleEmitter")
	e.Name = name
	e.Texture = texture
	e.Enabled = true
	e.Rate = 0
	e.Lifetime = NumberRange.new(0.8, 1.6)
	e.Speed = NumberRange.new(0.4, 1.4)
	e.SpreadAngle = Vector2.new(180, 180)
	e.Acceleration = Vector3.new(0, -1.0, 0)
	e.Drag = 1.0
	e.Rotation = NumberRange.new(-25, 25)
	e.RotSpeed = NumberRange.new(-35, 35)
	e.Orientation = Enum.ParticleOrientation.FacingCamera
	e.Size = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.55),
		NumberSequenceKeypoint.new(0.45, 1.35),
		NumberSequenceKeypoint.new(1, 2.1),
	})
	e.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.38),
		NumberSequenceKeypoint.new(0.55, 0.68),
		NumberSequenceKeypoint.new(1, 1.0),
	})
	e.Color = ColorSequence.new({
		ColorSequenceKeypoint.new(0, Color3.fromRGB(242, 247, 250)),
		ColorSequenceKeypoint.new(1, Color3.fromRGB(196, 212, 222)),
	})
	e.LightEmission = 0.35
	e.LightInfluence = 0.45
	e.Parent = att
	return e, att
end

function StormBoatVfx.new(options)
	options = options or {}
	local self = setmetatable({}, StormBoatVfx)
	self.Folder = options.folder or Workspace
	self.Running = false
	self.Connections = {}
	self.WakeRate = options.wakeRate or DEFAULTS.wakeRate
	self.BowRate = options.bowRate or DEFAULTS.bowRate
	self.LastBurst = 0

	local rig = Instance.new("Folder")
	rig.Name = "StormBoatVfx"
	rig.Parent = self.Folder
	self.Rig = rig

	self.Stern = makeAnchor(rig, "SternWake")
	self.WakeEmitter = newEmitter(self.Stern, "WakeRings", options.wakeTexture or DEFAULTS.wakeTexture)
	self.WakeEmitter.Lifetime = NumberRange.new(1.1, 1.7)

	self.Bow = makeAnchor(rig, "BowSpray")
	self.BowEmitter = newEmitter(self.Bow, "BowSpray", options.dropletTexture or DEFAULTS.dropletTexture)
	self.BowEmitter.Size = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.28),
		NumberSequenceKeypoint.new(0.4, 0.55),
		NumberSequenceKeypoint.new(1, 0.16),
	})
	self.BowEmitter.Lifetime = NumberRange.new(0.45, 0.85)
	self.BowEmitter.Speed = NumberRange.new(5.0, 11.0)
	self.BowEmitter.SpreadAngle = Vector2.new(36, 22)
	self.BowEmitter.Acceleration = Vector3.new(0, -13, 0)
	self.BowEmitter.Drag = 0.7
	self.BowEmitter.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.10),
		NumberSequenceKeypoint.new(0.65, 0.35),
		NumberSequenceKeypoint.new(1, 1.0),
	})

	-- Pooled impact splash bursts (2 anchors, reused).
	self.Bursts = {}
	for i = 1, 2 do
		local a = makeAnchor(rig, "SplashBurst" .. i)
		a.CFrame = CFrame.new(0, -500, 0)
		local e = newEmitter(a, "Splash", options.dropletTexture or DEFAULTS.dropletTexture)
		e.Lifetime = NumberRange.new(0.45, 1.0)
		e.Speed = NumberRange.new(9, 21)
		e.SpreadAngle = Vector2.new(46, 46)
		e.Acceleration = Vector3.new(0, -22, 0)
		e.Drag = 0.35
		e.Size = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 0.22),
			NumberSequenceKeypoint.new(0.35, 0.55),
			NumberSequenceKeypoint.new(1, 0.14),
		})
		self.Bursts[i] = { anchor = a, emitter = e, last = -10 }
	end
	self.BurstIndex = 0
	return self
end

function StormBoatVfx:_connectImpact()
	local remote = ReplicatedStorage:FindFirstChild("StormBoatImpact")
	if remote == nil or not remote:IsA("RemoteEvent") then
		return
	end
	self.Connections[#self.Connections + 1] = remote.OnClientEvent:Connect(function(position, strength)
		if typeof(position) ~= "Vector3" then
			return
		end
		local now = os.clock()
		if now - self.LastBurst < 0.18 then
			return
		end
		self.LastBurst = now
		self.BurstIndex = self.BurstIndex % #self.Bursts + 1
		local slot = self.Bursts[self.BurstIndex]
		slot.anchor.CFrame = CFrame.new(position)
		local count = math.clamp(math.floor(5 + (tonumber(strength) or 1) * 4), 5, 12)
		slot.emitter:Emit(count)
	end)
end

function StormBoatVfx:start()
	if self.Running then
		return self
	end
	self.Running = true
	self:_connectImpact()
	self.Connections[#self.Connections + 1] = RunService.RenderStepped:Connect(function()
		self:update()
	end)
	return self
end

function StormBoatVfx:update()
	if not self.Running then
		return
	end
	local model = Workspace:FindFirstChild("StormBoat")
	local root = model and model.PrimaryPart
	if root == nil then
		self.WakeEmitter.Rate = 0
		self.BowEmitter.Rate = 0
		return
	end
	local cf = root.CFrame
	local vel = root.AssemblyLinearVelocity
	local speed = math.sqrt(vel.X * vel.X + vel.Z * vel.Z)
	local sternCF = cf * CFrame.new(-4.1, 0.25, 0)
	local bowCF = cf * CFrame.new(4.6, 0.1, 0)
	self.Stern.CFrame = sternCF
	self.Bow.CFrame = bowCF

	local moving = speed > 1.2
	local wakeRate = if moving then math.clamp((speed - 1.2) * 2.4, 0, self.WakeRate) else 0
	local bowRate = if speed > 4.5 then math.clamp((speed - 4.5) * 1.6, 0, self.BowRate) else 0
	self.WakeEmitter.Rate = wakeRate
	self.BowEmitter.Rate = bowRate
	-- Bow spray emits up-forward along travel so it reads as bow wave.
	if bowRate > 0 then
		self.BowEmitter.EmissionDirection = Enum.NormalId.Top
	end
end

function StormBoatVfx:destroy()
	self.Running = false
	for i = 1, #self.Connections do
		self.Connections[i]:Disconnect()
	end
	self.Connections = {}
	if self.Rig ~= nil then
		self.Rig:Destroy()
		self.Rig = nil
	end
end

return StormBoatVfx
