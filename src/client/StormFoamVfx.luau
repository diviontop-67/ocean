--!nonstrict
--[[
StormFoamVfx - pooled, surface-conforming elongated crest foam patches.

- Bounded pool (<=16 desktop / <=10 mobile) built once in start(); no
  per-frame Instance creation.  No collision, touch or query on any patch.
- Scoring reads WaterSurfaceSampler.sample (FoamMask / Compression /
      Breaking) plus a wind factor:
      score = crestFoam * (0.78 + 0.22*wind) + wind*steepGate*0.16
  Wind can only modulate physically compressed/breaking crests; it can never
  spawn foam on a smooth surface.  Birth threshold 0.50, hold 0.36 with
  hysteresis via life shortening, lifetime 1-4 s.
- Spawn rate is token-bucket capped (sparse, never blankets the sea) and
  uses deterministic golden-angle ring scans around the camera.
- Active patches drift with the sampled surface Velocity, conform position
  and Normal to the sampled surface at 15 Hz, stretch along the local crest
  tangent, fade in/out and pool/recycle.
]]

local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")

local StormFoamVfx = {}
StormFoamVfx.__index = StormFoamVfx

local GOLDEN = 0.6180339887498949
local TWO_PI = math.pi * 2
local PARK = CFrame.new(0, -500, 0)
local Y_AXIS = Vector3.new(0, 1, 0)
local ZERO = Vector3.new(0, 0, 0)
local LIFT = 0.30

local DEFAULTS = {
	texture = "rbxassetid://134499178161727", -- StormOcean_FoamLaceV4
	maxPatchesDesktop = 16,
	maxPatchesMobile = 10,
	scanInterval = 0.18,
	rockScanInterval = 0.70,
	conformInterval = 1 / 15,
	spawnRateDesktop = 3.0,
	spawnRateMobile = 1.7,
	birthScore = 0.50,
	holdScore = 0.36,
	minLife = 1.0,
	maxLife = 4.0,
	windDirection = Vector3.new(0, 0, 1),
	windSpeed = 58,
}

local function clamp(v, lo, hi)
	if v < lo then return lo elseif v > hi then return hi end
	return v
end

local function clamp01(v)
	if v < 0 then return 0 elseif v > 1 then return 1 end
	return v
end

local function smooth01(v)
	v = clamp01(v)
	return v * v * (3.0 - 2.0 * v)
end

-- Pure foam score for one surface sample + wind factor (0..1).
-- Favor compression/breaking; wind only scales existing crest foam.
function StormFoamVfx.scoreSample(sample, windFactor)
	if sample == nil then
		return 0
	end
	local foam = clamp01(tonumber(sample.FoamMask) or 0)
	local compression = clamp01(tonumber(sample.Compression) or 0)
	local breaking = clamp01(tonumber(sample.Breaking or sample.BreakingPotential) or 0)
	local wind = clamp01(tonumber(windFactor) or 0)
	if foam <= 0 and breaking <= 0 and compression <= 0.10 then
		return 0
	end
	local crest = clamp01((compression - 0.10) / 0.42)
	local foamCore = foam * 0.72 + breaking * 0.28 + crest * 0.18
	local steepGate = clamp01((compression - 0.12) / 0.30)
	local score = foamCore * (0.78 + 0.22 * wind)
		+ wind * 0.16 * steepGate * clamp01(foam * 2.0 + breaking)
	return clamp01(score)
end

local function resolveSampler(options, scriptObj)
	if options ~= nil and options.waterSampler ~= nil then
		return options.waterSampler
	end
	if scriptObj ~= nil and scriptObj.Parent ~= nil then
		local ok, mod = pcall(function()
			return require(scriptObj.Parent:WaitForChild("WaterSurfaceSampler", 2))
		end)
		if ok and type(mod) == "table" then
			return mod
		end
	end
	return nil
end

function StormFoamVfx.new(OceanWaves, options)
	if OceanWaves ~= nil and options == nil and type(OceanWaves) == "table" and OceanWaves.getSurfaceInfo == nil and OceanWaves.newSampleTable == nil then
		options = OceanWaves
		OceanWaves = nil
	end
	options = options or {}
	local self = setmetatable({}, StormFoamVfx)
	self.OceanWaves = OceanWaves or options.OceanWaves
	self.WaveSet = options.waveSet
	self.Camera = options.camera
	self.Folder = options.folder or Workspace
	self.Texture = options.texture or DEFAULTS.texture
	self.Config = options.config
	self.RockFormations = if self.Config ~= nil and self.Config.RockFormations ~= nil then self.Config.RockFormations else {}
	self.WaterSampler = resolveSampler(options, if script ~= nil then script else nil)

	local windDir = options.windDirection or DEFAULTS.windDirection
	if windDir == nil and self.Config ~= nil and type(self.Config.WindDirection) == "number" then
		windDir = Vector3.new(math.cos(self.Config.WindDirection), 0, math.sin(self.Config.WindDirection))
	end
	windDir = windDir or DEFAULTS.windDirection
	local wmag = math.sqrt(windDir.X * windDir.X + windDir.Z * windDir.Z)
	if wmag > 1.0e-4 then
		self.WindX = windDir.X / wmag
		self.WindZ = windDir.Z / wmag
	else
		self.WindX, self.WindZ = 0, 1
	end
	local windSpeed = tonumber(options.windSpeed)
		or (if self.Config ~= nil then tonumber(self.Config.WindSpeed) else nil)
		or DEFAULTS.windSpeed
	self.WindSpeed = windSpeed
	self.WindFactor = clamp01(windSpeed / 80.0)

	local isMobile = options.mobile
	if type(isMobile) ~= "boolean" then
		isMobile = (UserInputService.TouchEnabled and not UserInputService.KeyboardEnabled)
			or Workspace:GetAttribute("StormForceMobile") == true
	end
	self.Mobile = isMobile
	local cap = if isMobile then DEFAULTS.maxPatchesMobile else DEFAULTS.maxPatchesDesktop
	local requested = tonumber(options.maxPatches)
	self.MaxPatches = math.clamp(if requested ~= nil then math.floor(requested) else cap, 2, cap)
	self.ScanInterval = DEFAULTS.scanInterval
	self.RockScanInterval = DEFAULTS.rockScanInterval
	self.ConformInterval = DEFAULTS.conformInterval
	self.SpawnRate = if isMobile then DEFAULTS.spawnRateMobile else DEFAULTS.spawnRateDesktop
	self.SpawnBudgetCap = 3.0
	self.SpawnBudget = 1.0
	self.BirthScore = tonumber(options.birthScore) or DEFAULTS.birthScore
	self.HoldScore = tonumber(options.holdScore) or DEFAULTS.holdScore
	self.MinLife = DEFAULTS.minLife
	self.MaxLife = DEFAULTS.maxLife

	self.Running = false
	self.Enabled = true
	self.ObstacleEnabled = true
	self.Underwater = false
	self.ScanAccum = 0
	self.RockAccum = 0
	self.ConformAccum = 0
	self.ScanIndex = 0
	self.RockIndex = 0
	self.Spawned = 0
	self.Rig = nil
	self.Slots = {}
	self.Conn = nil
	self.SampleScratch = {}
	self.OceanScratch = if self.OceanWaves ~= nil and self.OceanWaves.newSampleTable ~= nil then self.OceanWaves.newSampleTable() else nil
	self.TotalAmp = 20
	self.InvH = 1 / 11
	self.FoamMultiplier = 1.0
	self._rngState = 918273
	self:setWaveSet(options.waveSet)
	return self
end

function StormFoamVfx:setWaveSet(waveSet)
	self.WaveSet = waveSet
	if waveSet == nil then
		return
	end
	self.FoamMultiplier = tonumber(waveSet.foamMultiplier) or 1.0
	local amp = waveSet.totalAmplitude
	if type(amp) ~= "number" or amp <= 0 then
		amp = 0
		if waveSet._waves ~= nil then
			for i = 1, #waveSet._waves do
				if waveSet._waves[i].group ~= "rogue" then
					amp += waveSet._waves[i].amplitude or 0
				end
			end
		end
	end
	self.TotalAmp = math.max(amp, 1)
	self.InvH = 1 / (self.TotalAmp * 0.55)
end

function StormFoamVfx:_nextUnit()
	local nextState = (self._rngState * 1664525.0 + 1013904223.0) % 4294967296.0
	self._rngState = nextState
	return nextState / 4294967296.0
end

function StormFoamVfx:_build()
	local rig = Instance.new("Folder")
	rig.Name = "StormFoamVfx"
	rig.Parent = self.Folder
	self.Rig = rig

	for i = 1, self.MaxPatches do
		local part = Instance.new("Part")
		part.Name = "FoamPatch" .. tostring(i)
		part.Anchored = true
		part.CanCollide = false
		part.CanQuery = false
		part.CanTouch = false
		part.CastShadow = false
		part.Transparency = 1
		part.Size = Vector3.new(10, 0.06, 3)
		part.CFrame = PARK
		part.Material = Enum.Material.SmoothPlastic
		part.TopSurface = Enum.SurfaceType.Smooth
		part.BottomSurface = Enum.SurfaceType.Smooth
		part.Parent = rig

		local gui = Instance.new("SurfaceGui")
		gui.Name = "FoamGui"
		gui.Face = Enum.NormalId.Top
		gui.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
		gui.PixelsPerStud = 10
		gui.LightInfluence = 0
		gui.Brightness = 1
		gui.Enabled = false
		gui.Parent = part

		local img = Instance.new("ImageLabel")
		img.Name = "Lace"
		img.BackgroundTransparency = 1
		img.Size = UDim2.fromScale(1, 1)
		img.Image = self.Texture
		img.ImageColor3 = Color3.fromRGB(205, 216, 221)
		img.ImageTransparency = 1
		img.ScaleType = Enum.ScaleType.Stretch
		img.ResampleMode = Enum.ResamplerMode.Default
		img.Parent = gui

		self.Slots[i] = {
			part = part,
			gui = gui,
			img = img,
			active = false,
			age = 0,
			life = 1,
			pos = ZERO,
			vel = ZERO,
			normal = Y_AXIS,
			length = 10,
			width = 3,
			opacity = 0.8,
			seed = i * 1.37,
			kind = "crest",
			hold = true,
		}
	end
end

function StormFoamVfx:_park(slot)
	slot.active = false
	slot.hold = false
	slot.gui.Enabled = false
	slot.img.ImageTransparency = 1
	slot.part.CFrame = PARK
	slot.pos = ZERO
	slot.vel = ZERO
end

function StormFoamVfx:_nearActive(x, z, radius)
	local r2 = radius * radius
	for i = 1, #self.Slots do
		local s = self.Slots[i]
		if s.active then
			local dx = s.pos.X - x
			local dz = s.pos.Z - z
			if dx * dx + dz * dz < r2 then
				return true
			end
		end
	end
	return false
end

-- Sample the shared water field through WaterSurfaceSampler (region + debug
-- modes aware), falling back to OceanWaves.sampleSurface when no sampler.
function StormFoamVfx:_sample(worldPos, time, out)
	local sampler = self.WaterSampler
	if sampler ~= nil and type(sampler.sample) == "function" then
		local ok, sample = pcall(sampler.sample, worldPos, time, out)
		if ok and type(sample) == "table" then
			return sample
		end
	end
	local sc = self.OceanScratch
	if self.OceanWaves ~= nil and self.WaveSet ~= nil and sc ~= nil then
		self.OceanWaves.sampleSurface(self.WaveSet, worldPos.X, worldPos.Z, time, sc)
		local foam = clamp01(sc.foamSource or 0)
		out.Height = sc.y or 0
		out.Normal = if sc.normal ~= nil and sc.normal.Magnitude > 1.0e-5 then sc.normal else Y_AXIS
		out.Velocity = ZERO
		out.Breaking = foam
		out.BreakingPotential = foam
		out.FoamMask = clamp01((sc.foamMask or foam) * self.FoamMultiplier)
		out.Compression = clamp01(1.0 - (sc.jacobian or 1.0))
		out.Valid = true
		return out
	end
	out.Height = 0
	out.Normal = Y_AXIS
	out.Velocity = ZERO
	out.Breaking = 0
	out.BreakingPotential = 0
	out.FoamMask = 0
	out.Compression = 0
	out.Valid = false
	return out
end

function StormFoamVfx:_spawn(x, z, height, normal, velocity, length, width, life, opacity, score, kind)
	local best, bestAge = nil, -1
	for i = 1, #self.Slots do
		local s = self.Slots[i]
		if not s.active then
			best = s
			break
		end
		local frac = s.age / math.max(s.life, 0.01)
		if frac > bestAge then
			bestAge = frac
			best = s
		end
	end
	if best == nil then
		return false
	end
	best.active = true
	best.age = 0
	best.life = clamp(life, self.MinLife, self.MaxLife)
	best.pos = Vector3.new(x, height, z)
	best.vel = velocity or ZERO
	local n = normal or Y_AXIS
	if n.Magnitude < 1.0e-5 then
		n = Y_AXIS
	else
		n = n.Unit
	end
	best.normal = n
	best.length = length
	best.width = width
	best.opacity = opacity
	best.kind = kind or "crest"
	best.hold = true
	best.seed = self:_nextUnit() * 6.283
	local shade = 0.86 + 0.14 * self:_nextUnit()
	best.img.ImageColor3 = Color3.fromRGB(
		math.floor(198 * shade),
		math.floor(209 * shade),
		math.floor(214 * shade)
	)
	pcall(function()
		best.img.Rotation = math.floor(self:_nextUnit() * 360)
	end)
	best.gui.Enabled = true
	best.img.ImageTransparency = 1
	self.Spawned += 1
	self.SpawnBudget -= 1.0
	self:_applyTransform(best)
	return true
end

function StormFoamVfx:_scanCrests(time, camPos)
	local radii = { 22, 34, 48, 66, 88 }
	local angles = 5
	self.ScanIndex += 1
	local scratch = self.SampleScratch
	local bestScore, bestX, bestZ, bestH, bestN, bestV, bestDist, bestComp = -1, 0, 0, 0, Y_AXIS, ZERO, 0, 0
	local validSeen = false
	for r = 1, #radii do
		local radius = radii[r]
		for a = 0, angles - 1 do
			local ang = (a + self.ScanIndex * GOLDEN + r * 0.37) * (TWO_PI / angles)
			local x = camPos.X + math.cos(ang) * radius
			local z = camPos.Z + math.sin(ang) * radius
			local s = self:_sample(Vector3.new(x, camPos.Y, z), time, scratch)
			if s.Valid ~= false then
				validSeen = true
				local score = StormFoamVfx.scoreSample(s, self.WindFactor)
				if score > self.HoldScore and score > bestScore then
					bestScore = score
					bestX, bestZ = x, z
					bestH = s.Height or 0
					bestN = s.Normal or Y_AXIS
					bestV = s.Velocity or ZERO
					bestDist = radius
					bestComp = s.Compression or 0
				end
			end
		end
	end
	if not validSeen or bestScore <= self.BirthScore then
		return
	end
	if self.SpawnBudget < 1.0 or #self.Slots == 0 then
		return
	end
	local length = clamp(8.0 + bestDist * 0.09, 8.0, 16.0)
	local width = clamp(length * (0.26 + 0.10 * bestComp), 2.2, 5.0)
	-- Irregular variety: elongated 55%, small scattered 25%, broad crest patch 20%.
	local shapeRoll = self:_nextUnit()
	if shapeRoll < 0.25 then
		length *= 0.55
		width *= 0.8
	elseif shapeRoll > 0.80 then
		width *= 1.55
		length *= 1.12
	end
	if self:_nearActive(bestX, bestZ, length * 0.55) then
		return
	end
	local strength = clamp01((bestScore - self.BirthScore) / (1.0 - self.BirthScore))
	local life = self.MinLife + (self.MaxLife - self.MinLife) * (0.35 + 0.65 * strength)
	local opacity = 0.58 + 0.32 * strength
	self:_spawn(bestX, bestZ, bestH, bestN, bestV, length, width, life, opacity, bestScore, "crest")
end

function StormFoamVfx:_scanRocks(time)
	if not self.ObstacleEnabled then
		return
	end
	local list = self.RockFormations
	if list == nil or #list == 0 then
		return
	end
	self.RockIndex = self.RockIndex % #list + 1
	local f = list[self.RockIndex]
	if f.Spray == false and (f.FoamRadius or 0) <= 0 then
		return
	end
	local radius = f.Radius or 8
	local reach = f.FoamRadius or radius * 1.5
	local x = f.X - self.WindX * radius * 0.78
	local z = f.Z - self.WindZ * radius * 0.78
	if self:_nearActive(x, z, math.max(6, radius * 0.55)) or self.SpawnBudget < 1.0 then
		return
	end
	local scratch = self.SampleScratch
	local s = self:_sample(Vector3.new(x, 0, z), time, scratch)
	if s.Valid == false then
		return
	end
	local score = StormFoamVfx.scoreSample(s, self.WindFactor)
	if score <= self.BirthScore then
		return
	end
	local strength = clamp01((score - self.BirthScore) / (1.0 - self.BirthScore))
	local length = clamp(reach * (0.55 + 0.25 * strength), 6.0, 16.0)
	self:_spawn(x, z, s.Height or 0, s.Normal or Y_AXIS, s.Velocity or ZERO, length, length * 0.32, 1.8 + 1.4 * strength, 0.62 + 0.28 * strength, score, "rock")
end

-- Re-sample an active patch at its current XZ; conform height/normal/velocity,
-- apply hold hysteresis, and recycle if the crest has faded.
function StormFoamVfx:_conformSlot(slot, time)
	local s = self:_sample(slot.pos, time, self.SampleScratch)
	if s == nil or s.Valid == false then
		self:_park(slot)
		return false
	end
	local score = StormFoamVfx.scoreSample(s, self.WindFactor)
	if score < self.HoldScore then
		-- Lost the crest: shorten remaining life so it fades out smoothly.
		slot.hold = false
		slot.life = math.min(slot.life, slot.age + 0.30)
	end
	local n = s.Normal or Y_AXIS
	if n.Magnitude < 1.0e-5 then
		n = Y_AXIS
	else
		n = n.Unit
	end
	slot.normal = n
	slot.vel = s.Velocity or ZERO
	slot.pos = Vector3.new(slot.pos.X, s.Height or slot.pos.Y, slot.pos.Z)
	local grow = smooth01((slot.age / math.max(slot.life, 0.01)) / 0.45)
	slot.part.Size = Vector3.new(
		slot.length * (0.74 + 0.48 * grow),
		0.06,
		slot.width * (0.82 + 0.32 * grow)
	)
	return true
end

local function basisFor(normal, windX, windZ)
	local n = normal
	if n.Y < 0.15 then
		n = Vector3.new(n.X, 0.15, n.Z)
		if n.Magnitude < 1.0e-4 then
			n = Y_AXIS
		else
			n = n.Unit
		end
	end
	-- Downwind tangent projected onto the local surface plane.
	local dot = n.X * windX + n.Z * windZ
	local windTan = Vector3.new(windX - n.X * dot, -n.Y * dot, windZ - n.Z * dot)
	if windTan.Magnitude < 1.0e-4 then
		windTan = Vector3.new(1, 0, 0)
	else
		windTan = windTan.Unit
	end
	-- Elongate along the crest line (perpendicular to wind in the surface plane).
	local crest = n:Cross(windTan)
	if crest.Magnitude < 1.0e-4 then
		crest = Vector3.new(1, 0, 0)
	else
		crest = crest.Unit
	end
	local back = crest:Cross(n)
	if back.Magnitude < 1.0e-4 then
		back = Vector3.new(0, 0, 1)
	else
		back = back.Unit
	end
	return crest, n, back
end

function StormFoamVfx:_applyTransform(slot)
	local right, up, back = basisFor(slot.normal, self.WindX, self.WindZ)
	local pos = slot.pos + up * LIFT
	slot.part.CFrame = CFrame.fromMatrix(pos, right, up, back)
	local fadeIn = smooth01(math.min(slot.age / 0.30, 1.0))
	local fadeOut = smooth01(math.min((slot.life - slot.age) / 0.70, 1.0))
	local breathe = 0.92 + 0.08 * math.sin(slot.age * 2.4 + slot.seed * 5.3)
	local alpha = clamp01(slot.opacity * fadeIn * fadeOut * breathe)
	slot.img.ImageTransparency = 1.0 - alpha
end

function StormFoamVfx:getActiveCount(): number
	local count = 0
	for _, slot in ipairs(self.Slots) do
		if slot.active then
			count += 1
		end
	end
	return count
end

function StormFoamVfx:_publishStatsIfDue(dt: number)
	self._statsAccum = (self._statsAccum or 0) + (tonumber(dt) or 0)
	if self._statsAccum < 0.5 then
		return
	end
	self._statsAccum = 0
	pcall(function()
		local dbg = Workspace:FindFirstChild("PoolDebug")
		if dbg == nil then
			dbg = Instance.new("Folder")
			dbg.Name = "PoolDebug"
			dbg.Parent = Workspace
		end
		dbg:SetAttribute("FoamPatchesActive", self:getActiveCount())
		dbg:SetAttribute("FoamPatchesMax", self.MaxPatches)
		dbg:SetAttribute("FoamTotalSpawned", self.Spawned)
	end)
end

function StormFoamVfx:update(dt, waveSet, camera)
	if not self.Running then
		return
	end
	self:_publishStatsIfDue(dt)
	if waveSet ~= nil and waveSet ~= self.WaveSet then
		self:setWaveSet(waveSet)
	end
	if not self.Enabled or self.Underwater then
		if not self.Underwater then
			for i = 1, #self.Slots do
				if self.Slots[i].active then
					self:_park(self.Slots[i])
				end
			end
		end
		return
	end
	local hasSampler = self.WaterSampler ~= nil
	local hasFallback = self.OceanWaves ~= nil and self.WaveSet ~= nil
	if not hasSampler and not hasFallback then
		return
	end
	local cam = camera or self.Camera or Workspace.CurrentCamera
	if cam == nil then
		return
	end
	local camPos = cam.CFrame.Position
	local step = clamp(if type(dt) == "number" then dt else 0, 0, 0.1)
	local time = Workspace:GetServerTimeNow()
	self.SpawnBudget = math.min(self.SpawnBudget + step * self.SpawnRate, self.SpawnBudgetCap)

	self.ScanAccum += step
	if self.ScanAccum >= self.ScanInterval then
		self.ScanAccum = 0
		self:_scanCrests(time, camPos)
	end
	self.RockAccum += step
	if self.RockAccum >= self.RockScanInterval then
		self.RockAccum = 0
		self:_scanRocks(time)
	end

	self.ConformAccum += step
	local conformNow = self.ConformAccum >= self.ConformInterval
	if conformNow then
		self.ConformAccum = 0
	end
	for i = 1, #self.Slots do
		local slot = self.Slots[i]
		if slot.active then
			slot.age += step
			if slot.age >= slot.life then
				self:_park(slot)
			else
				-- Drift with the sampled surface kinematic velocity every frame.
				slot.pos += slot.vel * step
				if conformNow then
					if not self:_conformSlot(slot, time) then
						continue
					end
				end
				self:_applyTransform(slot)
			end
		end
	end
end

function StormFoamVfx:getStats()
	local active = 0
	for i = 1, #self.Slots do
		if self.Slots[i].active then
			active += 1
		end
	end
	return {
		Active = active,
		ActivePatches = active,
		MaxPatches = self.MaxPatches,
		PoolSize = #self.Slots,
		Spawned = self.Spawned,
		SpawnRate = self.SpawnRate,
		BirthScore = self.BirthScore,
		HoldScore = self.HoldScore,
		Enabled = self.Enabled,
		Underwater = self.Underwater,
	}
end

function StormFoamVfx:setUnderwater(isUnder)
	self.Underwater = isUnder == true
	if self.Underwater then
		for i = 1, #self.Slots do
			if self.Slots[i].active then
				self:_park(self.Slots[i])
			end
		end
	end
end

function StormFoamVfx:setEnabled(enabled)
	self.Enabled = enabled == true
	if not self.Enabled then
		for i = 1, #self.Slots do
			if self.Slots[i].active then
				self:_park(self.Slots[i])
			end
		end
	end
end

function StormFoamVfx:setObstacleEnabled(enabled)
	self.ObstacleEnabled = enabled == true
	if not self.ObstacleEnabled then
		for i = 1, #self.Slots do
			local s = self.Slots[i]
			if s.active and s.kind == "rock" then
				self:_park(s)
			end
		end
	end
end

function StormFoamVfx:start()
	if self.Running then
		return self
	end
	self.Running = true
	if self.Rig == nil then
		self:_build()
	end
	if self._auto then
		self.Conn = RunService.RenderStepped:Connect(function(dt)
			self:update(dt)
		end)
	end
	return self
end

function StormFoamVfx:destroy()
	self.Running = false
	if self.Conn ~= nil then
		self.Conn:Disconnect()
		self.Conn = nil
	end
	if self.Rig ~= nil then
		self.Rig:Destroy()
		self.Rig = nil
	end
	self.Slots = {}
end

return StormFoamVfx
