--!nonstrict
--[[
StormBoatVfx - client VFX adapter for the storm ship / legacy StormBoat.

Driven entirely by the real ship handle or Workspace.ExistingShip (legacy
Workspace.StormBoat fallback).  Optional named attachments on the ship are
resolved dynamically with safe placeholder fallbacks:

  BowVfxAttachment, SternVfxAttachment,
  PortWaterlineAttachment, StarboardWaterlineAttachment,
  DeckRainAttachment, MastRiggingAttachment

Fallback order:
  named attachment -> legacy BowRef/SternRef (bow/stern only) ->
  root-relative PLACEHOLDER offsets (derived from ShipConfig.Ship Length/Beam
  when present).  Placeholder offsets are approximations for the procedural
  placeholder hull, NOT final hull dimensions; they are replaced automatically
  as soon as the real ship model supplies the named attachments.

Deck rain and rigging accents are enabled ONLY when DeckRainAttachment /
MastRiggingAttachment exist (no deck rain is invented for the placeholder hull)
and reuse replicated Workspace storm attributes (no second rain framework).

Water queries use WaterSurfaceSampler.sample at the shared physics timestamp
(Workspace:GetServerTimeNow()) for relative velocity, normal impact, breaking
and FoamMask.  Purely cosmetic: no client-authoritative damage or gameplay state.
Bounded emitter rates; pooled burst anchors; no per-frame instance creation.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local StormBoatVfx = {}
StormBoatVfx.__index = StormBoatVfx

local DEFAULTS = {
	wakeRate = 8,
	bowRate = 6,
	sideRate = 7,
	deckRainRate = 5,
	riggingRate = 4,
	maxWake = 40,
	maxBow = 30,
	burstCount = 4,
	impactBurstCooldown = 0.35,
	anchorRefreshInterval = 0.5,
	rainRefreshInterval = 0.25,
	wakeTexture = "rbxassetid://108004950191464", -- approved neutral splash ring
	dropletTexture = "rbxassetid://84982838027897",
}

local ATTACHMENT_NAMES = {
	bow = "BowVfxAttachment",
	stern = "SternVfxAttachment",
	port = "PortWaterlineAttachment",
	starboard = "StarboardWaterlineAttachment",
	deck = "DeckRainAttachment",
	mast = "MastRiggingAttachment",
}

local UP = Vector3.new(0, 1, 0)
local ZERO = Vector3.new(0, 0, 0)
local DEFAULT_FORWARD = Vector3.new(0, 0, -1)

-- Sibling WaterSurfaceSampler (OceanShared). Guarded so the module never hard
-- errors if loaded standalone.
local WaterSurfaceSampler = nil
do
	local ok, mod = pcall(function()
		if script ~= nil and script.Parent ~= nil then
			local sibling = script.Parent:FindFirstChild("WaterSurfaceSampler")
			if sibling ~= nil then
				return require(sibling)
			end
		end
		return nil
	end)
	if ok and type(mod) == "table" then
		WaterSurfaceSampler = mod
	end
end

local function clamp01(v)
	if v ~= v or v <= 0 then
		return 0
	elseif v >= 1 then
		return 1
	end
	return v
end

local function num(v, fallback)
	local n = tonumber(v)
	if n == nil or n ~= n then
		return fallback
	end
	return n
end

local function makeAnchor(parent, name)
	local p = Instance.new("Part")
	p.Name = name
	p.Anchored = true
	p.CanCollide = false
	p.CanQuery = false
	p.CanTouch = false
	p.CastShadow = false
	p.Massless = true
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

local function tuneSprayEmitter(e, sizeA, sizeB, sizeC, lifeMin, lifeMax, speedMin, speedMax, spreadX, spreadY, accelY, drag)
	e.Size = NumberSequence.new({
		NumberSequenceKeypoint.new(0, sizeA),
		NumberSequenceKeypoint.new(0.4, sizeB),
		NumberSequenceKeypoint.new(1, sizeC),
	})
	e.Lifetime = NumberRange.new(lifeMin, lifeMax)
	e.Speed = NumberRange.new(speedMin, speedMax)
	e.SpreadAngle = Vector2.new(spreadX, spreadY)
	e.Acceleration = Vector3.new(0, accelY, 0)
	e.Drag = drag
	e.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.10),
		NumberSequenceKeypoint.new(0.65, 0.35),
		NumberSequenceKeypoint.new(1, 1.0),
	})
end

local function sampleWater(sampler, scratch, pos, time)
	if sampler == nil or sampler.sample == nil then
		return nil
	end
	local ok, s = pcall(sampler.sample, pos, time, scratch)
	if ok and type(s) == "table" then
		return s
	end
	return nil
end

function StormBoatVfx.new(options)
	options = options or {}
	local self = setmetatable({}, StormBoatVfx)
	self.Folder = options.folder or Workspace
	self.Running = false
	self.Connections = {}
	self.WakeRate = options.wakeRate or DEFAULTS.wakeRate
	self.BowRate = options.bowRate or DEFAULTS.bowRate
	self.SideRate = options.sideRate or DEFAULTS.sideRate
	self.DeckRainRate = options.deckRainRate or DEFAULTS.deckRainRate
	self.RiggingRate = options.riggingRate or DEFAULTS.riggingRate
	self.LastBurst = 0
	self.ShipOption = options.ship
	self.Sampler = options.sampler or WaterSurfaceSampler
	self.Config = options.config
	self.Attachments = {}
	self.SampleScratch = {}
	self._anchorRefreshAt = -10
	self._crestBurstAt = -10
	self._rainAt = -10
	self._rainExposure = 0
	self._windMagnitude = 0

	-- Placeholder fallback offsets relative to the ship root (approximate,
	-- replaced automatically by the named attachments above when present).
	local shipCfg = (options.config and options.config.Ship) or {}
	local length = num(shipCfg.Length, 56)
	local beam = num(shipCfg.Beam, 18)
	local waterY = num(shipCfg.WaterlineLocalY, nil)
	if waterY == nil then
		local probeY = num(shipCfg.ProbePlaneY, -4.0)
		local targetDepth = num((options.config and options.config.Buoyancy or {}).TargetProbeDepth, 2.25)
		waterY = probeY + targetDepth
	end
	self.Placeholder = {
		bow = Vector3.new(0, waterY, -length * 0.5),
		stern = Vector3.new(0, waterY, length * 0.5),
		port = Vector3.new(-beam * 0.5, waterY, 2),
		starboard = Vector3.new(beam * 0.5, waterY, 2),
		deck = Vector3.new(0, num(shipCfg.DeckY, 3.0) + 0.5, length * 0.12),
		mast = Vector3.new(0, num(shipCfg.Height, 40) * 0.6, -length * 0.12),
	}

	local dropletTexture = options.dropletTexture or DEFAULTS.dropletTexture
	local wakeTexture = options.wakeTexture or DEFAULTS.wakeTexture

	local rig = Instance.new("Folder")
	rig.Name = "StormBoatVfx"
	rig.Parent = self.Folder
	self.Rig = rig

	-- Stern wake rings ---------------------------------------------------------
	self.Stern = makeAnchor(rig, "SternWake")
	self.WakeEmitter = newEmitter(self.Stern, "WakeRings", wakeTexture)
	self.WakeEmitter.Lifetime = NumberRange.new(1.1, 1.7)

	-- Bow crest spray ----------------------------------------------------------
	self.Bow = makeAnchor(rig, "BowSpray")
	self.BowEmitter = newEmitter(self.Bow, "BowSpray", dropletTexture)
	self.BowEmitter.EmissionDirection = Enum.NormalId.Top
	tuneSprayEmitter(self.BowEmitter, 0.28, 0.55, 0.16, 0.45, 0.85, 5.0, 11.0, 36, 22, -13, 0.7)

	-- Asymmetric port/starboard waterline splash --------------------------------
	self.Port = makeAnchor(rig, "PortSplash")
	self.Port.CFrame = CFrame.new(0, -500, 0)
	self.PortEmitter = newEmitter(self.Port, "PortSplash", dropletTexture)
	tuneSprayEmitter(self.PortEmitter, 0.20, 0.48, 0.12, 0.35, 0.75, 6.0, 14.0, 52, 30, -16, 0.6)
	self.Starboard = makeAnchor(rig, "StarboardSplash")
	self.Starboard.CFrame = CFrame.new(0, -500, 0)
	self.StarboardEmitter = newEmitter(self.Starboard, "StarboardSplash", dropletTexture)
	tuneSprayEmitter(self.StarboardEmitter, 0.20, 0.48, 0.12, 0.35, 0.75, 6.0, 14.0, 52, 30, -16, 0.6)

	-- Sparse deck rain / rigging accents (attachment-gated) ---------------------
	self.Deck = makeAnchor(rig, "DeckRain")
	self.Deck.CFrame = CFrame.new(0, -500, 0)
	self.DeckEmitter = newEmitter(self.Deck, "DeckRain", dropletTexture)
	self.DeckEmitter.EmissionDirection = Enum.NormalId.Bottom
	tuneSprayEmitter(self.DeckEmitter, 0.07, 0.13, 0.04, 0.55, 1.0, 2.0, 4.5, 8, 8, -26, 0.15)
	self.DeckEmitter.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.45),
		NumberSequenceKeypoint.new(0.55, 0.62),
		NumberSequenceKeypoint.new(1, 1.0),
	})
	self.DeckEmitter.Color = ColorSequence.new({
		ColorSequenceKeypoint.new(0, Color3.fromRGB(205, 220, 230)),
		ColorSequenceKeypoint.new(1, Color3.fromRGB(180, 200, 214)),
	})
	self.Mast = makeAnchor(rig, "MastRiggingSpray")
	self.Mast.CFrame = CFrame.new(0, -500, 0)
	self.RiggingEmitter = newEmitter(self.Mast, "RiggingSpray", dropletTexture)
	self.RiggingEmitter.EmissionDirection = Enum.NormalId.Bottom
	tuneSprayEmitter(self.RiggingEmitter, 0.14, 0.42, 0.10, 0.5, 0.95, 2.5, 6.5, 28, 20, -12, 0.8)

	-- Pooled impact / crest droplet bursts (reused, never created per frame).
	self.Bursts = {}
	for i = 1, DEFAULTS.burstCount do
		local a = makeAnchor(rig, "SplashBurst" .. i)
		a.CFrame = CFrame.new(0, -500, 0)
		local e = newEmitter(a, "Splash", dropletTexture)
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

function StormBoatVfx:_resolveShip()
	local option = self.ShipOption
	if option ~= nil then
		if type(option) == "table" then
			local root = option.root
			local model = option.model
			if root ~= nil and root.Parent == nil then
				root = nil
			end
			if model ~= nil and model.Parent == nil then
				model = nil
			end
			if root ~= nil or model ~= nil then
				if root == nil and model ~= nil then
					root = model.PrimaryPart or model:FindFirstChild("ShipRoot") or model:FindFirstChild("ShipRoot", true)
				end
				return model, root
			end
		elseif typeof(option) == "Instance" then
			local model = option
			if model.Parent ~= nil then
				local root = model.PrimaryPart or model:FindFirstChild("ShipRoot") or model:FindFirstChild("ShipRoot", true)
				if root ~= nil then
					return model, root
				end
			end
		end
	end
	local model = Workspace:FindFirstChild("ExistingShip") or Workspace:FindFirstChild("StormBoat")
	if model == nil then
		return nil, nil
	end
	local root = model.PrimaryPart or model:FindFirstChild("ShipRoot") or model:FindFirstChild("ShipRoot", true)
	return model, root
end

function StormBoatVfx:_findNamed(model, root, name)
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

function StormBoatVfx:_resolveAnchors(model, root, force)
	local nowClock = os.clock()
	if not force and nowClock - self._anchorRefreshAt < DEFAULTS.anchorRefreshInterval then
		return
	end
	self._anchorRefreshAt = nowClock
	local att = self.Attachments
	for key, name in pairs(ATTACHMENT_NAMES) do
		att[key] = self:_findNamed(model, root, name)
	end
	-- Legacy placeholder refs, only when named attachments are absent.
	if att.bow == nil and root ~= nil then
		att.bow = root:FindFirstChild("BowRef", true)
	end
	if att.stern == nil and root ~= nil then
		att.stern = root:FindFirstChild("SternRef", true)
	end
end

function StormBoatVfx:_anchorPos(key, rootCF)
	local ref = self.Attachments[key]
	if ref ~= nil then
		if ref.Parent == nil then
			self.Attachments[key] = nil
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
	local offset = self.Placeholder and self.Placeholder[key]
	if rootCF ~= nil and offset ~= nil then
		return (rootCF * CFrame.new(offset)).Position
	end
	return ZERO
end

function StormBoatVfx:_hasAttachment(key)
	local ref = self.Attachments[key]
	if ref ~= nil and ref.Parent == nil then
		self.Attachments[key] = nil
		self._anchorRefreshAt = -10
		return false
	end
	return ref ~= nil
end

function StormBoatVfx:_emitBurst(position, count)
	if self.Bursts == nil or #self.Bursts == 0 then
		return
	end
	self.BurstIndex = self.BurstIndex % #self.Bursts + 1
	local slot = self.Bursts[self.BurstIndex]
	slot.anchor.CFrame = CFrame.new(position)
	slot.emitter:Emit(count)
	slot.last = os.clock()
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
		local count = math.clamp(math.floor(5 + (num(strength, 1)) * 4), 5, 12)
		self:_emitBurst(position, count)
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

function StormBoatVfx:_refreshStormExposure()
	local nowClock = os.clock()
	if nowClock - self._rainAt < DEFAULTS.rainRefreshInterval then
		return
	end
	self._rainAt = nowClock
	local rainFactor = num(Workspace:GetAttribute("StormRainFactor"), 0)
	local rainIntensity = num(Workspace:GetAttribute("StormWeatherRainIntensity"), 0)
	self._rainExposure = clamp01(math.max(rainFactor, rainIntensity))
	local windMag = 0
	local okWind, wind = pcall(function()
		return (Workspace :: any).GlobalWind
	end)
	if okWind and typeof(wind) == "Vector3" then
		windMag = math.sqrt(wind.X * wind.X + wind.Z * wind.Z)
	else
		local attrWind = Workspace:GetAttribute("GlobalWind")
		if typeof(attrWind) == "Vector3" then
			windMag = math.sqrt(attrWind.X * attrWind.X + attrWind.Z * attrWind.Z)
		end
	end
	self._windMagnitude = windMag
end

function StormBoatVfx:_updateSide(anchor, emitter, pos, sign, rootPos, velocity, angular, now, roll, right, sampler, oceanFactor)
	local scratch = self.SampleScratch
	local sample = sampleWater(sampler, scratch, pos, now)
	local waterVel = (sample and sample.Velocity) or ZERO
	local normal = (sample and sample.Normal) or UP
	local height = (sample and sample.Height) or nil
	local breaking = clamp01(num(sample and sample.Breaking, 0))
	local foam = clamp01(num(sample and sample.FoamMask, 0))
	if normal.Magnitude < 1.0e-3 then
		normal = UP
	else
		normal = normal.Unit
	end
	local sideVel = velocity + angular:Cross(pos - rootPos)
	local rel = sideVel - waterVel
	local drift = rel:Dot(right) -- + = moving toward starboard through water
	local sideImpact = math.max(0, -rel:Dot(normal))
	local sideThrough = math.sqrt(rel.X * rel.X + rel.Z * rel.Z)
	local crest = clamp01(breaking + foam * 0.8)

	-- Heel immerses the low side; cross-wave drift piles water on the side it
	-- moves toward.  Both break symmetry between port and starboard.
	local immersion
	if sign < 0 then
		immersion = math.max(0, roll * 1.5) + math.max(0, -drift * 0.14)
	else
		immersion = math.max(0, -roll * 1.5) + math.max(0, drift * 0.14)
	end
	immersion = clamp01(immersion + sideImpact * 0.10 + crest * 0.30 + clamp01(sideThrough / 24) * 0.25)

	local rate = self.SideRate * immersion * (oceanFactor or 1)
	emitter.Rate = rate
	if rate > 0.02 then
		local y = if height ~= nil then height + 0.12 else pos.Y
		anchor.CFrame = CFrame.new(pos.X, y, pos.Z)
	end
end

function StormBoatVfx:_setIdle()
	self.WakeEmitter.Rate = 0
	self.BowEmitter.Rate = 0
	self.PortEmitter.Rate = 0
	self.StarboardEmitter.Rate = 0
	self.DeckEmitter.Rate = 0
	self.RiggingEmitter.Rate = 0
end

function StormBoatVfx:update()
	if not self.Running then
		return
	end
	local model, root = self:_resolveShip()
	if root == nil then
		self:_setIdle()
		return
	end
	self:_resolveAnchors(model, root, false)

	-- One shared physics timestamp per update (matches ship buoyancy sampling).
	local now = Workspace:GetServerTimeNow()
	local sampler = self.Sampler
	local rootCF = root.CFrame
	local rootPos = rootCF.Position
	local velocity = root.AssemblyLinearVelocity or ZERO
	local angular = (root :: any).AssemblyAngularVelocity or ZERO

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
	local roll = rootCF.RightVector.Y

	local bowPos = self:_anchorPos("bow", rootCF)
	local sternPos = self:_anchorPos("stern", rootCF)
	local portPos = self:_anchorPos("port", rootCF)
	local starboardPos = self:_anchorPos("starboard", rootCF)

	-- Cave still pool keeps zero wake/spray (same 0.2 region blend rule as
	-- ShipWakeController); ocean effects fade in across the gate blend.
	local oceanBlend = 1
	if sampler ~= nil and sampler.getRegionBlend ~= nil then
		local okBlend, alpha = pcall(sampler.getRegionBlend, bowPos)
		if okBlend and type(alpha) == "number" then
			oceanBlend = alpha
		end
	end
	local oceanFactor = clamp01((oceanBlend - 0.15) / 0.75)
	local inOcean = oceanBlend >= 0.2

	-- Bow water sample: relative velocity, normal impact, breaking & FoamMask.
	local bowSample = sampleWater(sampler, self.SampleScratch, bowPos, now)
	local bowWaterVel = (bowSample and bowSample.Velocity) or ZERO
	local bowNormal = (bowSample and bowSample.Normal) or UP
	local bowHeight = (bowSample and bowSample.Height) or nil
	local bowBreaking = clamp01(num(bowSample and bowSample.Breaking, 0))
	local bowFoam = clamp01(num(bowSample and bowSample.FoamMask, 0))
	if bowNormal.Magnitude < 1.0e-3 then
		bowNormal = UP
	else
		bowNormal = bowNormal.Unit
	end
	local bowVel = velocity + angular:Cross(bowPos - rootPos)
	local bowRel = bowVel - bowWaterVel
	local bowSpeed = math.sqrt(bowRel.X * bowRel.X + bowRel.Z * bowRel.Z)
	local bowImpact = math.max(0, -bowRel:Dot(bowNormal))
	local crest = clamp01(bowBreaking + bowFoam * 0.8)

	local bowY = if bowHeight ~= nil then bowHeight + 0.14 else bowPos.Y
	local bowSurface = Vector3.new(bowPos.X, bowY, bowPos.Z)
	self.Bow.CFrame = CFrame.new(bowSurface)
	local speedTerm = clamp01((bowSpeed - 2.5) / 16)
	local impactTerm = clamp01(bowImpact / 12)
	-- Bow spray follows speed through water and is gated/boosted by crest
	-- breaking + FoamMask + wave-face normal impact.
	local bowDrive = clamp01(speedTerm * (0.38 + 0.70 * crest + 0.75 * impactTerm))
	self.BowEmitter.Rate = self.BowRate * bowDrive * oceanFactor

	-- Stern wake rings follow speed through water, crest foam, and drift.
	local sternSample = sampleWater(sampler, self.SampleScratch, sternPos, now)
	local sternWaterVel = (sternSample and sternSample.Velocity) or ZERO
	local sternHeight = (sternSample and sternSample.Height) or nil
	local sternBreaking = clamp01(num(sternSample and sternSample.Breaking, 0))
	local sternFoam = clamp01(num(sternSample and sternSample.FoamMask, 0))
	local sternVel = velocity + angular:Cross(sternPos - rootPos)
	local sternRel = sternVel - sternWaterVel
	local sternSpeed = math.sqrt(sternRel.X * sternRel.X + sternRel.Z * sternRel.Z)
	local sternCrest = clamp01(sternBreaking + sternFoam * 0.8)
	local wakeSpeed = math.max(bowSpeed, sternSpeed)
	local sternY = if sternHeight ~= nil then sternHeight + 0.14 else sternPos.Y
	self.Stern.CFrame = CFrame.new(sternPos.X, sternY, sternPos.Z)
	local wakeRate = 0
	if wakeSpeed > 1.2 then
		wakeRate = math.clamp((wakeSpeed - 1.2) * 2.4 * (0.75 + 0.35 * clamp01(sternCrest)), 0, self.WakeRate) * oceanFactor
	end
	self.WakeEmitter.Rate = wakeRate

	-- Asymmetric port / starboard waterline splashes (roll + cross-wave drift).
	self:_updateSide(self.Port, self.PortEmitter, portPos, -1, rootPos, velocity, angular, now, roll, right, sampler, oceanFactor)
	self:_updateSide(self.Starboard, self.StarboardEmitter, starboardPos, 1, rootPos, velocity, angular, now, roll, right, sampler, oceanFactor)

	-- Pooled crest-impact droplet burst (threshold + cooldown, bounded count).
	if oceanFactor > 0.5 and bowImpact > 4.5 and bowSpeed > 1.5 then
		local nowClock = os.clock()
		if nowClock - self._crestBurstAt >= DEFAULTS.impactBurstCooldown then
			self._crestBurstAt = nowClock
			local strength = clamp01(bowImpact / 16 + crest * 0.25)
			local count = math.clamp(math.floor(4 + strength * 7), 4, 12)
			self:_emitBurst(bowSurface, count)
		end
	end

	-- Sparse deck rain / rigging accents: only when the real ship attachments
	-- exist, outside the cave, driven by replicated storm attributes.
	self:_refreshStormExposure()
	local exposure = self._rainExposure
	if inOcean and exposure > 0.05 and self:_hasAttachment("deck") then
		local deckPos = self:_anchorPos("deck", rootCF)
		self.Deck.CFrame = CFrame.new(deckPos + UP * 6)
		self.DeckEmitter.Rate = self.DeckRainRate * exposure
	else
		self.DeckEmitter.Rate = 0
	end
	if inOcean and self:_hasAttachment("mast") then
		local rigDrive = clamp01(exposure * 0.7 + clamp01(self._windMagnitude / 70) * 0.6)
		local rigRate = self.RiggingRate * rigDrive
		if rigRate > 0.02 then
			self.Mast.CFrame = CFrame.new(self:_anchorPos("mast", rootCF))
		end
		self.RiggingEmitter.Rate = rigRate
	else
		self.RiggingEmitter.Rate = 0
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
	self.Attachments = {}
end

return StormBoatVfx
