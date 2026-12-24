--!nonstrict
--[[
ShipWakeController - pooled client-side bow/stern wake VFX.

Pool: 10 pooled alpha-textured wake patches (SurfaceGui + FoamLaceV4
ImageLabel; no opaque plates), 2 invisible particle host attachments for
bow/stern splash bursts, and 2 hull-side splash emitters = 14 anchored,
non-collidable, non-query/non-touch parts. No instances are created per frame;
slots are recycled. Every patch samples WaterSurfaceSampler at the shared
physics timestamp (Workspace:GetServerTimeNow()), conforms to surface
height/normal, advects with sampled water velocity + decaying lateral drift,
and fades with a monotonic alpha envelope. Bounded pools, zero per-frame
Instance creation, and non-collidable/non-query/non-touch visual parts.

Optional named attachments on the ship (resolved with safe fallback):
  BowVfxAttachment, SternVfxAttachment,
  PortWaterlineAttachment, StarboardWaterlineAttachment.
Fallback order: named attachment -> ship.bowRef/ship.sternRef ->
root-relative placeholder offsets (ShipConfig.Ship Length/Beam, not final dims).

Intensity follows the ship's speed through the water (relative velocity), with
lateral drift offsetting the wake trail and crest Breaking/FoamMask plus wave
normal impact boosting foam/spray.  Side spray is asymmetric on roll and
cross-wave drift (low side / down-drift side splashes harder).  Inside the cave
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
local WAKE_LIFE = 2.0
local WAKE_COLOR = Color3.fromRGB(205, 216, 221)
local WAKE_TEXTURE = "rbxassetid://134499178161727" -- StormOcean_FoamLaceV4 (alpha-transparent foam lace)
local ANCHOR_REFRESH_INTERVAL = 0.5
local SIDE_EMITTER_MAX_RATE = 7
local ATTACHMENT_NAMES = {
	bow = "BowVfxAttachment",
	stern = "SternVfxAttachment",
	port = "PortWaterlineAttachment",
	starboard = "StarboardWaterlineAttachment",
}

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

local function makeWakePatch(name, parent)
	local part = makeQuadPart(name, parent)
	local gui = Instance.new("SurfaceGui")
	gui.Name = "WakeSurface"
	gui.Face = Enum.NormalId.Top
	gui.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
	gui.PixelsPerStud = 8
	gui.LightInfluence = 0
	gui.Brightness = 1
	gui.Enabled = false
	gui.Parent = part
	local image = Instance.new("ImageLabel")
	image.Name = "FoamTexture"
	image.BackgroundTransparency = 1
	image.BorderSizePixel = 0
	image.Size = UDim2.fromScale(1, 1)
	image.Position = UDim2.fromScale(0, 0)
	image.Image = WAKE_TEXTURE
	image.ImageColor3 = WAKE_COLOR
	image.ImageTransparency = 1
	image.ScaleType = Enum.ScaleType.Stretch
	image.ZIndex = 1
	image.Parent = gui
	return part, gui, image
end

local function makeSplashEmitter(parent)
	local emitter = Instance.new("ParticleEmitter")
	emitter.Name = "Splash"
	emitter.Texture = WAKE_TEXTURE
	emitter.Enabled = false
	emitter.Rate = 0
	emitter.Lifetime = NumberRange.new(0.35, 0.75)
	emitter.Speed = NumberRange.new(7, 15)
	emitter.SpreadAngle = Vector2.new(35, 35)
	emitter.Acceleration = Vector3.new(0, -14, 0)
	emitter.Drag = 1.5
	emitter.Rotation = NumberRange.new(0, 360)
	emitter.RotSpeed = NumberRange.new(-35, 35)
	emitter.Size = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 1.3),
		NumberSequenceKeypoint.new(1, 2.8),
	})
	emitter.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.25),
		NumberSequenceKeypoint.new(1, 1),
	})
	emitter.Color = ColorSequence.new(Color3.fromRGB(205, 216, 221))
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
	self.statsAccum = 0
	self.activeWakeCount = 0
	local wakeCfg = (config and config.Wake) or {}
	self.wakeSpeedMin = wakeCfg.WakeSpeedMin or 2.0
	self.wakeSpeedMax = wakeCfg.WakeSpeedMax or 28.0
	-- Placeholder fallback offsets (replaced by named attachments when present).
	local shipCfg = (config and config.Ship) or {}
	self.halfLength = (tonumber(shipCfg.Length) or 56) * 0.5
	self.halfBeam = (tonumber(shipCfg.Beam) or 18) * 0.5
	self.anchors = {}
	self._anchorRefreshAt = -10
	self._sampleScratch = {}
	self._impactCooldown = 0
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

function ShipWakeController:_findNamedAttachment(model, root, name)
	local found = nil
	if root ~= nil then
		found = root:FindFirstChild(name, true)
	end
	if found == nil and model ~= nil and model ~= root then
		found = model:FindFirstChild(name, true)
	end
	if found ~= nil and not found:IsA("Attachment") then
		return nil
	end
	return found
end

function ShipWakeController:_resolveAnchors(root, model, force)
	local now = os.clock()
	if not force and now - self._anchorRefreshAt < ANCHOR_REFRESH_INTERVAL then
		return
	end
	self._anchorRefreshAt = now
	local anchors = self.anchors
	for key, name in pairs(ATTACHMENT_NAMES) do
		anchors[key] = self:_findNamedAttachment(model, root, name)
	end
	-- Safe fallback to existing ship refs (placeholder), then root offsets.
	local ship = self.ship
	if anchors.bow == nil and ship ~= nil and ship.bowRef ~= nil then
		anchors.bow = ship.bowRef
	end
	if anchors.stern == nil and ship ~= nil and ship.sternRef ~= nil then
		anchors.stern = ship.sternRef
	end
end

function ShipWakeController:_anchorPos(key, rootCF, fallbackOffset)
	local ref = self.anchors[key]
	if ref ~= nil then
		if ref.Parent == nil then
			self.anchors[key] = nil
			self._anchorRefreshAt = -10
		else
			local ok, pos = pcall(function()
				return ref.WorldPosition
			end)
			if ok and typeof(pos) == "Vector3" then
				return pos
			end
		end
	end
	return self:_refPos(nil, rootCF, fallbackOffset)
end

function ShipWakeController:_sample(pos, time)
	local sampler = self.sampler
	if sampler ~= nil and sampler.sample ~= nil then
		local ok, s = pcall(sampler.sample, pos, time, self._sampleScratch)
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
	if entry.gui ~= nil then
		pcall(function()
			entry.gui.Enabled = false
		end)
	end
	if entry.image ~= nil then
		pcall(function()
			entry.image.ImageTransparency = 1
		end)
	end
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
			entry.driftVel = ZERO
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
		local part, gui, image = makeWakePatch("Wake" .. i, folder)
		local entry = {
			kind = "wake",
			part = part,
			gui = gui,
			image = image,
			age = 0,
			life = WAKE_LIFE,
			active = false,
			pos = ZERO,
			vel = ZERO,
			driftVel = ZERO,
			width = 6,
			length = 9,
			opacity = 0.7,
			rotation = 0,
		}
		self.wake[#self.wake + 1] = entry
		self.allEntries[#self.allEntries + 1] = entry
	end
	for i = 1, FOAM_COUNT do
		local part = makeQuadPart(if i == 1 then "BowSpray" else "SternSpray", folder)
		part.Size = Vector3.new(4, 0.12, 5)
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
		part.Size = Vector3.new(1.5, 0.12, 8)
		local emitter = makeSplashEmitter(part)
		local entry = {
			kind = "side",
			part = part,
			emitter = emitter,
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
	self.statsAccum = 0
	pcall(function()
		Workspace:SetAttribute("ShipWakeOwner", "ShipWakeController")
	end)
	if self.conn ~= nil then
		pcall(function()
			self.conn:Disconnect()
		end)
	end
	self.conn = RunService.Heartbeat:Connect(function(dt)
		self:_update(dt)
		self:_reportStats(dt or 0)
	end)
end

function ShipWakeController:_spawnWake(sternPos, right, fwd, intensity, drift, crest, time)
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
	-- Sideways slip through the water leaves the wake behind on the opposite
	-- side of the stern; clamp so drift never swims out of the hull beam.
	local driftShift = math.clamp(-(drift or 0) * 0.22, -self.halfBeam * 0.5, self.halfBeam * 0.5)
	local back = self.rng:NextNumber() * 4.0
	local spawnPos = sternPos + right * (lateral + driftShift) - fwd * back
	local sample = self:_sample(spawnPos, time)
	local h = sample and sample.Height or 0
	local vel = (sample and sample.Velocity) or ZERO
	local pos = Vector3.new(spawnPos.X, h + 0.14, spawnPos.Z)
	local crestBoost = math.clamp(crest or 0, 0, 1)
	local width = 5.0 + 1.5 * intensity + 1.6 * crestBoost + self.rng:NextNumber() * 0.8
	local length = 8.5 + 2.5 * intensity + 2.0 * crestBoost + self.rng:NextNumber() * 1.2

	target.active = true
	target.age = 0
	target.life = WAKE_LIFE * (0.65 + 0.5 * self.rng:NextNumber())
	target.pos = pos
	target.vel = Vector3.new(vel.X, 0, vel.Z)
	-- Water-relative sideways slip leaves a small decaying lateral component so
	-- turning wakes curve/fragment instead of remaining a straight ribbon.
	local lateralDrift = math.clamp(-(drift or 0) * 0.12, -2.2, 2.2) * (0.35 + 0.65 * intensity)
		+ (self.rng:NextNumber() * 2 - 1) * 0.35
	target.driftVel = right * lateralDrift
	target.width = width
	target.length = length
	target.crest = crestBoost
	target.opacity = math.clamp(0.46 + 0.28 * intensity + 0.18 * crestBoost, 0.3, 0.86)
	target.rotation = self.rng:NextNumber(-28, 28)
	local normal = (sample and sample.Normal) or UP
	target.part.Size = Vector3.new(width, 0.08, length)
	target.part.Transparency = 1
	target.part.CFrame = self:_conform(pos, fwd, normal)
	if target.gui ~= nil then
		target.gui.Enabled = true
	end
	if target.image ~= nil then
		target.image.ImageTransparency = 1 - target.opacity * 0.4
		target.image.Rotation = target.rotation
	end
end

function ShipWakeController:_updateWake(dt, fwd, right, intensity, time)
	local driftDecay = math.exp(-0.9 * dt)
	for _, entry in ipairs(self.wake) do
		if entry.active then
			entry.age += dt
			if entry.age >= entry.life then
				entry.active = false
				self:_setHidden(entry)
			else
				local drift = entry.driftVel or ZERO
				local pos = entry.pos + (entry.vel + drift) * dt
				entry.pos = pos
				if drift.Magnitude > 0.01 then
					entry.driftVel = drift * driftDecay
				else
					entry.driftVel = ZERO
				end
				local sample = self:_sample(pos, time)
				local h = sample and sample.Height or 0
				local normal = (sample and sample.Normal) or UP
				local t = math.clamp(entry.age / math.max(0.01, entry.life), 0, 1)
				local width = entry.width * (0.78 + 0.95 * t)
				local length = entry.length * (0.82 + 0.8 * t)
				local fadeIn = math.clamp(t / 0.12, 0, 1)
				local fadeOut = 1 - math.clamp((t - 0.42) / 0.58, 0, 1)
				local alpha = fadeIn * fadeOut * (entry.opacity or 0.6)
				local part = entry.part
				if part ~= nil and part.Parent ~= nil then
					part.CFrame = self:_conform(Vector3.new(pos.X, h + 0.10, pos.Z), fwd, normal)
					part.Size = Vector3.new(width, 0.08, length)
					part.Transparency = 1
					if entry.image ~= nil then
						entry.image.ImageTransparency = 1 - alpha
						entry.image.Rotation = (entry.rotation or 0) + t * 8
					end
				end
			end
		end
	end
end

function ShipWakeController:_updateFoam(entry, pos, fwd, sizeX, sizeZ, alpha, emitterOn, rate, splashiness, time)
	local sample = self:_sample(pos, time)
	local h = sample and sample.Height or 0
	local normal = (sample and sample.Normal) or UP
	local cf = self:_conform(Vector3.new(pos.X, h + 0.28, pos.Z), fwd, normal)
	if entry.part ~= nil and entry.part.Parent ~= nil then
		-- Host part stays invisible; only the textured particle emitter renders.
		entry.part.CFrame = cf
		entry.part.Size = Vector3.new(math.max(1.5, sizeX * 0.45), 0.12, math.max(1.5, sizeZ * 0.45))
		entry.part.Transparency = 1
	end
	local emitter = entry.emitter
	if emitter ~= nil then
		if emitterOn then
			emitter.Rate = rate
			local sp = splashiness or 0.5
			emitter.Speed = NumberRange.new(7 + 8 * sp, 15 + 10 * sp)
			emitter.Enabled = true
		elseif emitter.Enabled then
			emitter.Enabled = false
			emitter.Rate = 0
		end
	end
end

function ShipWakeController:_update(dt)
	if not self.started then
		return
	end
	local root = self:_getRoot()
	if root == nil then
		self:_hideAll()
		return
	end
	if dt <= 0 then
		dt = 1 / 60
	end

	local model = self.ship and self.ship.model
	if model == nil then
		model = Workspace:FindFirstChild("ExistingShip") or Workspace:FindFirstChild("StormBoat")
	end
	self:_resolveAnchors(root, model, false)

	local rootCF = root.CFrame
	local rootPos = rootCF.Position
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

	local bowPos = self:_anchorPos("bow", rootCF, Vector3.new(0, 0, -self.halfLength))
	local sternPos = self:_anchorPos("stern", rootCF, Vector3.new(0, 0, self.halfLength))
	local portPos = self:_anchorPos("port", rootCF, Vector3.new(-self.halfBeam * 0.7, 0, -2))
	local starboardPos = self:_anchorPos("starboard", rootCF, Vector3.new(self.halfBeam * 0.7, 0, -2))

	if self:_regionBlend(bowPos) < 0.2 then
		self:_hideAll()
		return
	end

	-- Physics-timestamp water sampling (raw shared clock, same as buoyancy).
	local now = Workspace:GetServerTimeNow()
	local velocity = root.AssemblyLinearVelocity or ZERO
	local angular = (root :: any).AssemblyAngularVelocity or ZERO

	local bowSample = self:_sample(bowPos, now)
	local bowWaterVel = (bowSample and bowSample.Velocity) or ZERO
	local bowNormal = (bowSample and bowSample.Normal) or UP
	if bowNormal.Magnitude < 1.0e-3 then
		bowNormal = UP
	else
		bowNormal = bowNormal.Unit
	end
	local bowBreaking = math.clamp(tonumber(bowSample and bowSample.Breaking) or 0, 0, 1)
	local bowFoamMask = math.clamp(tonumber(bowSample and bowSample.FoamMask) or 0, 0, 1)
	local crestFactor = math.clamp(bowBreaking + bowFoamMask * 0.8, 0, 1)

	-- Speed through water = |relative velocity| (ship velocity minus water
	-- velocity), evaluated at the bow with rigid-body angular contribution.
	local bowVel = velocity + angular:Cross(bowPos - rootPos)
	local bowRel = bowVel - bowWaterVel
	local bowHoriz = Vector3.new(bowRel.X, 0, bowRel.Z)
	local throughSpeed = bowHoriz.Magnitude
	local drift = bowRel:Dot(right)
	local normalImpact = math.max(0, -bowRel:Dot(bowNormal))
	local intensity = math.clamp((throughSpeed - self.wakeSpeedMin) / math.max(0.01, self.wakeSpeedMax - self.wakeSpeedMin), 0, 1)

	if self.splashTimer > 0 then
		self.splashTimer = math.max(0, self.splashTimer - dt)
	end
	if self.washTimer > 0 then
		self.washTimer = math.max(0, self.washTimer - dt)
	end
	if self._impactCooldown > 0 then
		self._impactCooldown = math.max(0, self._impactCooldown - dt)
	end
	-- Wave-face normal impact splash trigger (cooldown-bounded).
	if normalImpact > 4.0 and throughSpeed > 1.0 and self._impactCooldown <= 0 then
		local s = math.clamp(normalImpact / 14, 0.25, 1)
		self.splashStrength = math.max(self.splashStrength, s)
		self.splashTimer = math.max(self.splashTimer, 0.35 + 0.35 * s)
		self._impactCooldown = 0.8
	end
	if self.washTimer <= 0 and self.splashTimer <= 0 then
		self.splashStrength = 0
	end
	local splash = self.splashStrength

	-- Spawn wake quads behind the stern while the ship moves through water or
	-- a breaking crest pushes foam past the stern.
	local wakeDrive = math.max(intensity, crestFactor * 0.35 * math.clamp(throughSpeed / math.max(1, self.wakeSpeedMin), 0, 1))
	if wakeDrive > 0.02 then
		self.spawnTimer += dt
		local interval = (0.36 + (0.09 - 0.36) * intensity) * (1 - 0.35 * crestFactor)
		interval = math.max(0.08, interval)
		local guard = 0
		while self.spawnTimer >= interval and guard < 3 do
			self.spawnTimer -= interval
			guard += 1
			self:_spawnWake(sternPos, right, fwd, intensity, drift, crestFactor, now)
		end
	else
		self.spawnTimer = 0
	end
	self:_updateWake(dt, fwd, right, intensity, now)

	-- Foam mound 1: bow; foam mound 2: stern / wash.
	local bowFoam = self.foam[1]
	if bowFoam ~= nil then
		local impactTerm = math.clamp(normalImpact / 12, 0, 1)
		local bowDrive = math.clamp(crestFactor * 0.8 + impactTerm * 0.9, 0, 1)
		local visible = intensity > 0.02 or self.splashTimer > 0 or (throughSpeed > 1.5 and bowDrive > 0.25)
		local scale = 0.55 + 0.6 * intensity + (if self.splashTimer > 0 then 0.35 * splash else 0) + 0.2 * crestFactor
		local alpha = if visible then math.clamp(0.62 - 0.35 * intensity - 0.2 * splash - 0.12 * crestFactor, 0.08, 1) else 1
		local emitterOn = self.splashTimer > 0 or (throughSpeed > 2.0 and bowDrive > 0.18)
		local rate = 16 + 54 * splash + 38 * bowDrive * math.clamp(throughSpeed / 6, 0.3, 1)
		self:_updateFoam(bowFoam, bowPos + fwd * 1.5, fwd, 7 * scale, 10 * scale, alpha, emitterOn, rate, math.max(splash, bowDrive * 0.85, 0.35), now)
	end
	local sternFoam = self.foam[2]
	if sternFoam ~= nil then
		local visible = intensity > 0.02 or self.washTimer > 0 or (throughSpeed > 1.0 and crestFactor > 0.35)
		local scale = 0.5 + 0.5 * intensity + (if self.washTimer > 0 then 0.4 * math.max(0.5, splash) else 0) + 0.25 * crestFactor
		local alpha = if visible then math.clamp(0.68 - 0.35 * intensity - 0.2 * splash - 0.12 * crestFactor, 0.08, 1) else 1
		local emitterOn = self.washTimer > 0 or self.splashTimer > 0 or (crestFactor > 0.3 and throughSpeed > 1.0)
		local rate = 14 + 50 * math.max(0.4, splash) + 26 * crestFactor
		self:_updateFoam(sternFoam, sternPos - fwd * 1.0, fwd, 8 * scale, 11 * scale, alpha, emitterOn, rate, math.max(0.4, splash, crestFactor * 0.7), now)
	end

	-- Hull side spray strips (port index 1, starboard index 2): asymmetric on
	-- roll (RightVector.Y) and cross-wave drift, with pooled side emitters.
	local roll = rootCF.RightVector.Y
	for i, entry in ipairs(self.side) do
		local sign = if i == 1 then -1 else 1
		local sidePos = if sign < 0 then portPos else starboardPos
		local sample = self:_sample(sidePos, now)
		local waterVel = (sample and sample.Velocity) or ZERO
		local normal = (sample and sample.Normal) or UP
		local h = (sample and sample.Height) or 0
		if normal.Magnitude < 1.0e-3 then
			normal = UP
		else
			normal = normal.Unit
		end
		local sideBreaking = math.clamp(tonumber(sample and sample.Breaking) or 0, 0, 1)
		local sideFoamMask = math.clamp(tonumber(sample and sample.FoamMask) or 0, 0, 1)
		local sideCrest = math.clamp(sideBreaking + sideFoamMask * 0.8, 0, 1)
		local sideVel = velocity + angular:Cross(sidePos - rootPos)
		local sideRel = sideVel - waterVel
		local sideThrough = math.sqrt(sideRel.X * sideRel.X + sideRel.Z * sideRel.Z)
		local sideDrift = sideRel:Dot(right)
		local sideImpact = math.max(0, -sideRel:Dot(normal))
		local immersion
		if sign < 0 then
			immersion = math.max(0, roll * 1.5) + math.max(0, -sideDrift * 0.14)
		else
			immersion = math.max(0, -roll * 1.5) + math.max(0, sideDrift * 0.14)
		end
		immersion = math.clamp(immersion + sideImpact * 0.10 + sideCrest * 0.30 + math.clamp(sideThrough / 24, 0, 1) * 0.25, 0, 1)
		local drive = math.clamp(0.2 * intensity + immersion * (0.35 + 0.65 * math.max(intensity, sideCrest)), 0, 1)
		local visible = drive > 0.04 or self.splashTimer > 0
		local alpha = if visible then math.clamp(0.9 - 0.55 * drive - 0.15 * splash, 0.18, 1) else 1
		local length = 12 + 9 * intensity + 4 * sideCrest
		local cf = self:_conform(Vector3.new(sidePos.X, h + 0.16, sidePos.Z), fwd, normal)
		local part = entry.part
		if part ~= nil and part.Parent ~= nil then
			part.CFrame = cf
			part.Size = Vector3.new(1.5, 0.12, length)
			part.Transparency = 1
		end
		local emitter = entry.emitter
		if emitter ~= nil then
			local emitOn = immersion > 0.22 and (sideThrough > 1.2 or sideCrest > 0.35 or self.splashTimer > 0)
			if emitOn then
				local rate = SIDE_EMITTER_MAX_RATE * immersion
				emitter.Rate = rate
				emitter.Speed = NumberRange.new(6 + 6 * immersion, 13 + 8 * immersion)
				emitter.Enabled = true
			elseif emitter.Enabled then
				emitter.Enabled = false
				emitter.Rate = 0
			end
		end
	end
end

function ShipWakeController:_reportStats(dt)
	self.statsAccum += dt
	if self.statsAccum < 0.2 then
		return
	end
	self.statsAccum = 0
	local active = 0
	for i = 1, #self.wake do
		if self.wake[i].active then
			active += 1
		end
	end
	if self.lastReportedActive == active then
		return
	end
	self.lastReportedActive = active
	self.activeWakeCount = active
	local dbg = Workspace:FindFirstChild("PoolDebug")
	if dbg ~= nil then
		dbg:SetAttribute("ShipWakeActivePatches", active)
		dbg:SetAttribute("ShipWakePool", #self.wake)
		dbg:SetAttribute("ShipWakeOwner", "ShipWakeController")
		dbg:SetAttribute("ShipWakeTexture", WAKE_TEXTURE)
		dbg:SetAttribute("ShipWakeSingleOwner", Workspace:FindFirstChild("StormBoatVfx") == nil)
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
	self._impactCooldown = 0
	pcall(function()
		if Workspace:GetAttribute("ShipWakeOwner") == "ShipWakeController" then
			Workspace:SetAttribute("ShipWakeOwner", nil)
		end
	end)
end

return ShipWakeController
