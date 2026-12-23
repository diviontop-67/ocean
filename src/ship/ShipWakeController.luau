--!nonstrict
--[[
ShipWakeController - pooled client-side bow/stern wake VFX.

Pool: 10 wake quads + 2 foam mounds (with splash ParticleEmitters) + 2 hull
side-spray strips = 14 anchored, non-collidable, non-query/non-touch parts.
No instances are created per frame; slots are recycled.  All parts conform to
WaterSurfaceSampler.sample() height/normal and drift with water velocity.
Intensity comes from the ship's speed through the water.  Inside the cave
(region blend < 0.2) every pooled part is hidden (pool kept, no wake).

API: new(ship, opts) / start() / stop() / onImpact(strength, pos?) /
     onSternClear()
]]

local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local ShipWakeController = {}
ShipWakeController.__index = ShipWakeController

local WAKE_QUAD_COUNT = 10
local FOAM_COUNT = 2
local SIDE_COUNT = 2
local UP = Vector3.new(0, 1, 0)
local ZERO = Vector3.new(0, 0, 0)
local DEFAULT_FORWARD = Vector3.new(0, 0, -1)
local WAKE_LIFE = 2.2
local WAKE_COLOR = Color3.fromRGB(232, 240, 245)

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

local function makeQuadPart(name, parent)
	local part = Instance.new("Part")
	part.Name = name
	part.Anchored = true
	part.CanCollide = false
	part.CanTouch = false
	part.CanQuery = false
	part.CastShadow = false
	part.Massless = true
	part.Material = Enum.Material.SmoothPlastic
	part.TopSurface = Enum.SurfaceType.Smooth
	part.BottomSurface = Enum.SurfaceType.Smooth
	part.Color = WAKE_COLOR
	part.Size = Vector3.new(6, 0.12, 9)
	part.Transparency = 1
	part.Parent = parent
	return part
end

local function makeSplashEmitter(parent)
	local emitter = Instance.new("ParticleEmitter")
	emitter.Name = "Splash"
	emitter.Enabled = false
	emitter.Rate = 0
	emitter.Lifetime = NumberRange.new(0.35, 0.75)
	emitter.Speed = NumberRange.new(7, 15)
	emitter.SpreadAngle = Vector2.new(35, 35)
	emitter.Acceleration = Vector3.new(0, -14, 0)
	emitter.Drag = 1.5
	emitter.Rotation = NumberRange.new(0, 360)
	emitter.Size = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 1.3),
		NumberSequenceKeypoint.new(1, 2.8),
	})
	emitter.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.25),
		NumberSequenceKeypoint.new(1, 1),
	})
	emitter.Color = ColorSequence.new(Color3.fromRGB(235, 243, 248))
	emitter.LightEmission = 0
	emitter.Parent = parent
	return emitter
end

function ShipWakeController.new(ship, opts)
	opts = opts or {}
	local config = resolveConfig(opts)
	local self = setmetatable({}, ShipWakeController)
	self.ship = ship
	self.config = config
	self.sampler = opts.sampler
	self.started = false
	self.conn = nil
	self.folder = nil
	self.wake = {}
	self.foam = {}
	self.side = {}
	self.allEntries = {}
	self.spawnTimer = 0
	self.splashTimer = 0
	self.splashStrength = 0
	self.washTimer = 0
	self.rng = Random.new(20261223)
	local wakeCfg = (config and config.Wake) or {}
	self.wakeSpeedMin = wakeCfg.WakeSpeedMin or 2.0
	self.wakeSpeedMax = wakeCfg.WakeSpeedMax or 28.0
	return self
end

function ShipWakeController:_getRoot()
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

function ShipWakeController:_refPos(ref, rootCF, offset)
	if ref ~= nil then
		local ok, pos = pcall(function()
			return ref.WorldPosition
		end)
		if ok and typeof(pos) == "Vector3" then
			return pos
		end
	end
	if rootCF ~= nil then
		return (rootCF * CFrame.new(offset)).Position
	end
	return ZERO
end

function ShipWakeController:_sample(pos)
	local sampler = self.sampler
	if sampler ~= nil and sampler.sample ~= nil then
		local ok, s = pcall(sampler.sample, pos)
		if ok and type(s) == "table" then
			return s
		end
	end
	return nil
end

function ShipWakeController:_regionBlend(pos)
	local sampler = self.sampler
	if sampler ~= nil and sampler.getRegionBlend ~= nil then
		local ok, alpha = pcall(sampler.getRegionBlend, pos)
		if ok and type(alpha) == "number" then
			return alpha
		end
	end
	return 1
end

function ShipWakeController:_conform(pos, fwd, normal)
	local up = normal
	if up == nil or up.Magnitude < 1.0e-3 then
		up = UP
	end
	local forward = fwd
	if forward == nil or forward.Magnitude < 1.0e-3 then
		forward = DEFAULT_FORWARD
	end
	if up:Cross(forward).Magnitude < 1.0e-3 then
		up = UP
		if up:Cross(forward).Magnitude < 1.0e-3 then
			forward = DEFAULT_FORWARD
		end
	end
	return CFrame.lookAt(pos, pos + forward, up)
end

function ShipWakeController:_setHidden(entry)
	local part = entry.part
	pcall(function()
		part.Transparency = 1
	end)
	if entry.emitter ~= nil then
		pcall(function()
			entry.emitter.Enabled = false
			entry.emitter.Rate = 0
		end)
	end
end

function ShipWakeController:_hideAll()
	for _, entry in ipairs(self.allEntries) do
		if entry.kind == "wake" then
			entry.active = false
			entry.age = 0
		end
		self:_setHidden(entry)
	end
end

function ShipWakeController:start()
	if self.started then
		return
	end
	self.started = true
	local existing = Workspace:FindFirstChild("ShipWakeVfx")
	if existing ~= nil then
		pcall(function()
			existing:Destroy()
		end)
	end
	local folder = Instance.new("Folder")
	folder.Name = "ShipWakeVfx"
	folder.Parent = Workspace
	self.folder = folder

	for i = 1, WAKE_QUAD_COUNT do
		local part = makeQuadPart("Wake" .. i, folder)
		local entry = {
			kind = "wake",
			part = part,
			age = 0,
			life = WAKE_LIFE,
			active = false,
			pos = ZERO,
			vel = ZERO,
			width = 6,
			length = 9,
		}
		self.wake[#self.wake + 1] = entry
		self.allEntries[#self.allEntries + 1] = entry
	end
	for i = 1, FOAM_COUNT do
		local part = makeQuadPart(if i == 1 then "BowFoam" else "SternFoam", folder)
		part.Size = Vector3.new(8, 0.22, 10)
		local emitter = makeSplashEmitter(part)
		local entry = {
			kind = "foam",
			part = part,
			emitter = emitter,
			age = 0,
			life = 0,
			active = true,
		}
		self.foam[#self.foam + 1] = entry
		self.allEntries[#self.allEntries + 1] = entry
	end
	for i = 1, SIDE_COUNT do
		local part = makeQuadPart(if i == 1 then "SideSprayPort" else "SideSprayStarboard", folder)
		part.Size = Vector3.new(2.4, 0.12, 13)
		local entry = {
			kind = "side",
			part = part,
			age = 0,
			life = 0,
			active = true,
		}
		self.side[#self.side + 1] = entry
		self.allEntries[#self.allEntries + 1] = entry
	end

	self.spawnTimer = 0
	self.splashTimer = 0
	self.splashStrength = 0
	self.washTimer = 0
	if self.conn ~= nil then
		pcall(function()
			self.conn:Disconnect()
		end)
	end
	self.conn = RunService.Heartbeat:Connect(function(dt)
		self:_update(dt)
	end)
end

function ShipWakeController:_spawnWake(sternPos, right, fwd, intensity)
	local target = nil
	local oldest = nil
	local oldestT = -1
	for _, entry in ipairs(self.wake) do
		if not entry.active then
			target = entry
			break
		end
		local t = entry.age / math.max(0.01, entry.life)
		if t > oldestT then
			oldestT = t
			oldest = entry
		end
	end
	if target == nil then
		target = oldest
	end
	if target == nil then
		return
	end
	local lateral = (self.rng:NextNumber() * 2 - 1) * 3.0
	local back = self.rng:NextNumber() * 4.0
	local spawnPos = sternPos + right * lateral - fwd * back
	local sample = self:_sample(spawnPos)
	local h = sample and sample.Height or 0
	local vel = (sample and sample.Velocity) or ZERO
	local pos = Vector3.new(spawnPos.X, h + 0.14, spawnPos.Z)
	local width = 5.0 + 1.5 * intensity + self.rng:NextNumber() * 0.8
	local length = 8.5 + 2.5 * intensity + self.rng:NextNumber() * 1.2

	target.active = true
	target.age = 0
	target.life = WAKE_LIFE * (0.85 + 0.3 * self.rng:NextNumber())
	target.pos = pos
	target.vel = Vector3.new(vel.X, 0, vel.Z)
	target.width = width
	target.length = length
	local normal = (sample and sample.Normal) or UP
	pcall(function()
		target.part.Size = Vector3.new(width, 0.12, length)
		target.part.Transparency = 0.4
		target.part.CFrame = self:_conform(pos, fwd, normal)
	end)
end

function ShipWakeController:_updateWake(dt, fwd, right, intensity)
	for _, entry in ipairs(self.wake) do
		if entry.active then
			entry.age += dt
			if entry.age >= entry.life then
				entry.active = false
				self:_setHidden(entry)
			else
				local pos = entry.pos + entry.vel * dt
				entry.pos = pos
				local sample = self:_sample(pos)
				local h = sample and sample.Height or 0
				local normal = (sample and sample.Normal) or UP
				local t = entry.age / entry.life
				local width = entry.width * (0.75 + 0.85 * t)
				local length = entry.length * (0.8 + 0.7 * t)
				local alpha = math.clamp(0.32 + 0.66 * t, 0, 1)
				local part = entry.part
				pcall(function()
					part.CFrame = self:_conform(Vector3.new(pos.X, h + 0.14, pos.Z), fwd, normal)
					part.Size = Vector3.new(width, 0.12, length)
					part.Transparency = alpha
				end)
			end
		end
	end
end

function ShipWakeController:_updateFoam(entry, pos, fwd, sizeBase, alpha, emitterOn, rate, splashiness)
	local sample = self:_sample(pos)
	local h = sample and sample.Height or 0
	local normal = (sample and sample.Normal) or UP
	local size = Vector3.new(sizeBase[1], 0.22, sizeBase[2])
	local cf = self:_conform(Vector3.new(pos.X, h + 0.28, pos.Z), fwd, normal)
	pcall(function()
		entry.part.CFrame = cf
		entry.part.Size = size
		entry.part.Transparency = math.clamp(alpha, 0.08, 1)
	end)
	local emitter = entry.emitter
	if emitter ~= nil then
		if emitterOn then
			pcall(function()
				emitter.Rate = rate
				local sp = splashiness or 0.5
				emitter.Speed = NumberRange.new(7 + 8 * sp, 15 + 10 * sp)
				emitter.Enabled = true
			end)
		elseif emitter.Enabled then
			pcall(function()
				emitter.Enabled = false
				emitter.Rate = 0
			end)
		end
	end
end

function ShipWakeController:_update(dt)
	if not self.started then
		return
	end
	local root = self:_getRoot()
	if root == nil then
		return
	end
	if dt <= 0 then
		dt = 1 / 60
	end

	local rootCF = root.CFrame
	local rawFwd = rootCF.LookVector
	local fwd = Vector3.new(rawFwd.X, 0, rawFwd.Z)
	if fwd.Magnitude < 1.0e-3 then
		fwd = DEFAULT_FORWARD
	else
		fwd = fwd.Unit
	end
	local right = fwd:Cross(UP)
	if right.Magnitude < 1.0e-3 then
		right = Vector3.new(1, 0, 0)
	else
		right = right.Unit
	end

	local bowPos = self:_refPos(self.ship and self.ship.bowRef, rootCF, Vector3.new(0, 0, -28))
	local sternPos = self:_refPos(self.ship and self.ship.sternRef, rootCF, Vector3.new(0, 0, 28))

	if self:_regionBlend(bowPos) < 0.2 then
		self:_hideAll()
		return
	end

	local velocity = root.AssemblyLinearVelocity or ZERO
	local bowSample = self:_sample(bowPos)
	local waterVel = (bowSample and bowSample.Velocity) or ZERO
	local relSpeed = (velocity - waterVel).Magnitude
	local intensity = math.clamp((relSpeed - self.wakeSpeedMin) / math.max(0.01, self.wakeSpeedMax - self.wakeSpeedMin), 0, 1)

	if self.splashTimer > 0 then
		self.splashTimer = math.max(0, self.splashTimer - dt)
	end
	if self.washTimer > 0 then
		self.washTimer = math.max(0, self.washTimer - dt)
	end
	if self.washTimer <= 0 and self.splashTimer <= 0 then
		self.splashStrength = 0
	end
	local splashActive = self.splashTimer > 0 or self.washTimer > 0
	local splash = self.splashStrength

	-- Spawn wake quads behind the stern while the ship moves through water.
	if intensity > 0.02 then
		self.spawnTimer += dt
		local interval = 0.36 + (0.09 - 0.36) * intensity
		local guard = 0
		while self.spawnTimer >= interval and guard < 3 do
			self.spawnTimer -= interval
			guard += 1
			self:_spawnWake(sternPos, right, fwd, intensity)
		end
	else
		self.spawnTimer = 0
	end
	self:_updateWake(dt, fwd, right, intensity)

	-- Foam mound 1: bow; foam mound 2: stern / wash.
	local bowFoam = self.foam[1]
	if bowFoam ~= nil then
		local visible = intensity > 0.02 or self.splashTimer > 0
		local scale = 0.55 + 0.6 * intensity + (self.splashTimer > 0 and 0.35 * splash or 0)
		local alpha = if visible then math.clamp(0.62 - 0.35 * intensity - 0.2 * splash, 0.08, 1) else 1
		local emitterOn = self.splashTimer > 0
		local rate = 16 + 54 * splash
		self:_updateFoam(bowFoam, bowPos + fwd * 1.5, fwd, { 7 * scale, 10 * scale }, alpha, emitterOn, rate, splash)
	end
	local sternFoam = self.foam[2]
	if sternFoam ~= nil then
		local visible = intensity > 0.02 or self.washTimer > 0
		local scale = 0.5 + 0.5 * intensity + (self.washTimer > 0 and 0.4 * math.max(0.5, splash) or 0)
		local alpha = if visible then math.clamp(0.68 - 0.35 * intensity - 0.2 * splash, 0.08, 1) else 1
		local emitterOn = self.washTimer > 0 or self.splashTimer > 0
		local rate = 14 + 50 * math.max(0.4, splash)
		self:_updateFoam(sternFoam, sternPos - fwd * 1.0, fwd, { 8 * scale, 11 * scale }, alpha, emitterOn, rate, math.max(0.4, splash))
	end

	-- Hull side spray strips.
	for i, entry in ipairs(self.side) do
		local sign = if i == 1 then -1 else 1
		local sidePos = root.Position + right * (sign * 6.0) + fwd * 2.0
		local sample = self:_sample(sidePos)
		local h = sample and sample.Height or 0
		local normal = (sample and sample.Normal) or UP
		local alpha = if intensity > 0.02 then math.clamp(0.85 - 0.6 * intensity, 0.15, 1) else 1
		local length = 12 + 9 * intensity
		local cf = self:_conform(Vector3.new(sidePos.X, h + 0.16, sidePos.Z), fwd, normal)
		local part = entry.part
		pcall(function()
			part.CFrame = cf
			part.Size = Vector3.new(2.4, 0.12, length)
			part.Transparency = alpha
		end)
	end
end

function ShipWakeController:onImpact(strength, _pos)
	local s = tonumber(strength) or 0
	if s <= 0 then
		return
	end
	s = math.clamp(s, 0, 1)
	self.splashStrength = math.max(self.splashStrength, s)
	self.splashTimer = math.max(self.splashTimer, 0.8 + 0.3 * s)
end

function ShipWakeController:onSternClear()
	self.washTimer = 2.2
	self.splashTimer = math.max(self.splashTimer, 1.4)
	self.splashStrength = math.max(self.splashStrength, 0.85)
end

function ShipWakeController:stop()
	self.started = false
	if self.conn ~= nil then
		pcall(function()
			self.conn:Disconnect()
		end)
		self.conn = nil
	end
	if self.folder ~= nil then
		pcall(function()
			self.folder:Destroy()
		end)
		self.folder = nil
	end
	self.wake = {}
	self.foam = {}
	self.side = {}
	self.allEntries = {}
	self.splashTimer = 0
	self.washTimer = 0
	self.splashStrength = 0
end

return ShipWakeController
