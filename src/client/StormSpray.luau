--!nonstrict
--[[
StormSpray - subtle wind-driven storm crest spray / spindrift near the camera.

Samples a deterministic ring/arc of ocean points 35-140 studs around the camera
at ~10 Hz using OceanWaves.getHeight (cheap ranking pass) and
OceanWaves.getSurfaceInfo (Jacobian / foamSource on the top-percentile crests).
Up to 8 pooled invisible anchor Parts - each holding one wind-tilted
ParticleEmitter - are slid onto the best breaking crests. No instances are
created or destroyed during update; particle budgets are bounded (<= 90/s
desktop, <= 35/s mobile).

Usage (manual driving, recommended with StormOceanClient):
    local StormSpray = require(script.Parent.StormSpray)
    local spray = StormSpray.new({
        waveSet = waveSet,
        rigParent = workspace,
        -- optional: mistTexture = "rbxassetid://...",
        -- optional: surfaceHeightFn = function(x, z, t) ... end,
    })
    spray:start() -- enables; first external update() also detaches the optional
                  -- RenderStepped hook
    -- in RenderStepped:
    self:update(dt, waveSet, camera)
    spray:setUnderwater(underwater)
    spray:setWindDirection(Vector3.new(1, 0, 0)) -- live heading, ~2 s smooth
    -- on teardown:
    spray:destroy()

If update() is never called externally, start() (autoUpdate = true, default)
connects RenderStepped and uses options.waveSet + Workspace.CurrentCamera.
Pass autoUpdate = false to skip that hook entirely.

API:
    StormSpray.new(options) -> self
    self:start()
    self:stop()
    self:update(dt, waveSet, camera)
    self:setUnderwater(bool)
    self:setWindDirection(vector3)
    self:getWindDirection() -> Vector3
    self:submitOceanEvent(raw) -- alias consumeOceanEvent; bounded queue
    self:getEventStats()
    self:destroy()

Crest spindrift improvements:
  * Anchor emission direction combines the sampled crest normal with the live
    wind heading + tilt (computeEmitDirection).
  * Particle speed scales bounded with StormWindSpeed and local crest velocity.
  * Emitter density follows score + breaking (+ wind factor); typed events
    (CrestBreak/BowSplash/HullImpact/SideWash/RockImpact/DebrisSplash/
    CharacterEntry) queue into <=6 pending bursts applied as bounded
    ParticleEmitter:Emit packets on the nearest active pooled crest emitter.

Options (all optional):
    waveSet, rigParent, camera, oceanWaves (OceanWaves module override),
    getTime() -> server time seconds (default Workspace:GetServerTimeNow),
    surfaceHeightFn(x, z, t) -> surface Y (for underwater auto-detection),
    autoUnderwater = true, underwaterMargin = 0.08, underwater = false,
    windDirection = Vector3.new(22, 0, -10).Unit, -- horizontal, canonical storm wind heading (matches Workspace.GlobalWind / StormOceanConfig.WindDirection)
    dropletTexture = rbxassetid://84982838027897, mistTexture = nil,
    maxEmitters = 8 (desktop) / 6 (mobile), totalRate = 90 / 35 cap,
    rateScale = 1, updateInterval = 0.1, topPercentile = 0.22,
    minFoam = 0.08, minScore = 0.18, minSeparation = 14,
    followResponse = 8, spawnLift = 0.2, keepRadius = 30,
    autoUpdate = true, mobile = nil (auto from UserInputService).
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")

local StormSpray = {}
StormSpray.__index = StormSpray

StormSpray.DROPLET_TEXTURE = "rbxassetid://84982838027897"

local TWO_PI = math.pi * 2
local GOLDEN_FRACTION = 0.6180339887498949

-- Sample rings sit inside the 35-140 stud band around the camera.
local DESKTOP_RADII = { 38, 62, 90, 124 }
local MOBILE_RADII = { 40, 72, 108 }
local DESKTOP_ANGLES = 9
local MOBILE_ANGLES = 7

local PARK_CFRAME = CFrame.new(0, -500, 0)
-- Canonical storm wind heading shared with Workspace.GlobalWind (+22, 0, -10).
local DEFAULT_WIND = Vector3.new(22, 0, -10).Unit

StormSpray.DEFAULTS = {
	rigParent = nil, -- Workspace
	camera = nil, -- Workspace.CurrentCamera
	waveSet = nil,
	oceanWaves = nil, -- resolved lazily from ReplicatedStorage.OceanShared.OceanWaves
	getTime = nil, -- defaults to Workspace:GetServerTimeNow()
	surfaceHeightFn = nil,
	autoUnderwater = true,
	underwater = false,
	underwaterMargin = 0.08,
	windDirection = DEFAULT_WIND,
	emissionTilt = 0.29, -- radians above horizontal; wind + upward launch
	dropletTexture = StormSpray.DROPLET_TEXTURE,
	mistTexture = nil,
	updateInterval = 0.14, -- ~7 Hz emitter/sampling refresh
	maxEmitters = nil, -- 8 desktop, 6 mobile (clamped 4..8)
	totalRateDesktop = 120, -- particles/s across all emitters
	totalRateMobile = 45,
	rateScale = 1, -- clamped 0..1; lowers the budget
	topPercentile = 0.20, -- rank threshold as a fraction of valid samples
	minFoam = 0.10, -- foamSource >= this counts as breaking
	minScore = 0.18,
	minSeparation = 14, -- studs between chosen crest targets (XZ)
	followResponse = 8, -- exponential follow rate for anchors
	spawnLift = 0.2, -- studs above sampled surface
	keepRadius = 30, -- studs; retain a slot's target across refreshes
	autoUpdate = true, -- start() connects RenderStepped until manual update()
	mobile = nil,
}

-- ===========================================================================
-- Small helpers
-- ===========================================================================

local function normalizeAssetId(value)
	if value == nil or value == false then
		return ""
	end
	local s = tostring(value)
	if s == "" then
		return ""
	end
	if tonumber(s) ~= nil then
		return "rbxassetid://" .. s
	end
	return s
end

local function colorSeq(c0, c1, c2)
	return ColorSequence.new({
		ColorSequenceKeypoint.new(0, c0),
		ColorSequenceKeypoint.new(0.5, c1),
		ColorSequenceKeypoint.new(1, c2),
	})
end

local function numberSeq4(t0, v0, t1, v1, t2, v2, t3, v3)
	return NumberSequence.new({
		NumberSequenceKeypoint.new(t0, v0),
		NumberSequenceKeypoint.new(t1, v1),
		NumberSequenceKeypoint.new(t2, v2),
		NumberSequenceKeypoint.new(t3, v3),
	})
end

local function sortSamplesByY(a, b)
	return a.y > b.y
end

local function sortScoredByScore(a, b)
	return a.score > b.score
end

-- Shortest-arc heading blend in the XZ plane (handles 180 deg turns safely).
local function smoothHeading(cx, cz, tx, tz, alpha)
	local dot = cx * tx + cz * tz
	if dot > 0.999999 then
		return tx, tz
	end
	local cross = cx * tz - cz * tx
	local delta = math.atan2(cross, dot)
	local a = delta * alpha
	local c, s = math.cos(a), math.sin(a)
	local nx = cx * c - cz * s
	local nz = cx * s + cz * c
	local remaining = math.atan2(nx * tz - nz * tx, nx * tx + nz * tz)
	if math.abs(remaining) < 0.015 then
		return tx, tz
	end
	return nx, nz
end

local function headingDeg(x, z)
	return math.floor(math.deg(math.atan2(z, x)) * 10 + 0.5) / 10
end

local function serverNowSeconds()
	return Workspace:GetServerTimeNow()
end

local function getHeightSafe(oceanWaves, waveSet, x, z, t, opts)
	local ok, y = pcall(oceanWaves.getHeight, waveSet, x, z, t, opts)
	if ok and type(y) == "number" and y == y then
		return y
	end
	return nil
end

local function sampleSurfaceSafe(oceanWaves, waveSet, x, z, t, out)
	local ok = pcall(oceanWaves.sampleSurface, waveSet, x, z, t, out)
	return ok == true
end

local function resolveOceanWaves(self)
	local cached = self._oceanWaves
	if cached ~= nil then
		return cached
	end
	local function try(candidate)
		if candidate == nil then
			return nil
		end
		if type(candidate) == "table" then
			if type(candidate.getHeight) == "function" and type(candidate.getSurfaceInfo) == "function" then
				return candidate
			end
			return nil
		end
		local ok, mod = pcall(require, candidate)
		if ok and type(mod) == "table" and type(mod.getHeight) == "function" and type(mod.getSurfaceInfo) == "function" then
			return mod
		end
		return nil
	end

	local found = try(self._oceanWavesOption)
	if found == nil then
		local sharedFolder = ReplicatedStorage:FindFirstChild("OceanShared")
		if sharedFolder ~= nil then
			found = try(sharedFolder:FindFirstChild("OceanWaves"))
		end
	end
	if found == nil then
		found = try(ReplicatedStorage:FindFirstChild("OceanWaves"))
	end
	if found == nil then
		local parent = script.Parent
		if parent ~= nil then
			found = try(parent:FindFirstChild("OceanWaves"))
		end
	end
	if found ~= nil then
		self._oceanWaves = found
	end
	return found
end

-- ===========================================================================
-- Instance builders (called once in .new, never during update)
-- ===========================================================================

local function makeAnchorPart(name, parent)
	local part = Instance.new("Part")
	part.Name = name
	part.Anchored = true
	part.CanCollide = false
	part.CanQuery = false
	part.CanTouch = false
	part.CastShadow = false
	part.Massless = true
	part.Locked = true
	part.Transparency = 1
	-- Box-shaped emission uses the part extents: ~4 studs across wind, 8 along it.
	part.Size = Vector3.new(4, 0.25, 8)
	part.CFrame = PARK_CFRAME
	part.Parent = parent
	return part
end

local function configureEmitter(e, texture, isMist)
	e.Texture = texture
	e.Enabled = false
	e.Rate = 0
	e.Orientation = Enum.ParticleOrientation.FacingCamera
	-- Anchor CFrame LookVector = wind + upward tilt, so Front emits with wind.
	e.EmissionDirection = Enum.NormalId.Front
	e.SpreadAngle = if isMist then Vector2.new(4, 7) else Vector2.new(7, 11)
	e.Acceleration = Vector3.new(0, -10, 0)
	e.Drag = 1.2
	e.ZOffset = 0.1
	e.Shape = Enum.ParticleEmitterShape.Box
	e.ShapeStyle = Enum.ParticleEmitterShapeStyle.Volume
	e.ShapeInOut = Enum.ParticleEmitterShapeInOut.Outward
	e.ShapePartial = if isMist then 0.5 else 0.65

	-- Optional property across engine versions.
	pcall(function()
		e.WindAffectsDrag = true
	end)

	if isMist then
		-- Soft, translucent spindrift veil blown off breaking crests.
		e.Lifetime = NumberRange.new(0.65, 1.15)
		e.Speed = NumberRange.new(15, 27)
		e.Rotation = NumberRange.new(0, 0)
		e.RotSpeed = NumberRange.new(-6, 6)
		e.Size = numberSeq4(0, 0.34, 0.35, 0.52, 0.8, 0.68, 1, 0.72)
		e.Transparency = numberSeq4(0, 0.60, 0.18, 0.42, 0.7, 0.80, 1, 1)
		e.Color = colorSeq(
			Color3.fromRGB(216, 222, 228),
			Color3.fromRGB(198, 205, 213),
			Color3.fromRGB(176, 184, 194)
		)
		e.LightEmission = 0.04
		e.LightInfluence = 0.8
	else
		-- Wind-blown droplets / spindrift torn off breaking crests.
		e.Lifetime = NumberRange.new(0.45, 0.95)
		e.Speed = NumberRange.new(17, 36)
		e.Rotation = NumberRange.new(-35, 35)
		e.RotSpeed = NumberRange.new(-22, 22)
		e.Size = numberSeq4(0, 0.16, 0.3, 0.34, 0.7, 0.52, 1, 0.24)
		e.Transparency = numberSeq4(0, 0.42, 0.12, 0.20, 0.55, 0.55, 1, 1)
		e.Color = colorSeq(
			Color3.fromRGB(232, 237, 242),
			Color3.fromRGB(208, 215, 223),
			Color3.fromRGB(178, 187, 197)
		)
		e.LightEmission = 0.10
		e.LightInfluence = 0.65
	end
end

local function newSprayEmitter(parent, name, texture, isMist)
	local e = Instance.new("ParticleEmitter")
	e.Name = name
	configureEmitter(e, texture, isMist)
	e.Parent = parent
	return e
end

-- Typed crest/impact events -> bounded spray bursts (pure response table).
local EVENT_BURSTS = {
	CrestBreak = { Emission = 1.0, MaxParticles = 6, Density = 0.8 },
	BowSplash = { Emission = 0.85, MaxParticles = 5, Density = 0.65 },
	HullImpact = { Emission = 0.9, MaxParticles = 5, Density = 0.7 },
	SideWash = { Emission = 0.8, MaxParticles = 4, Density = 0.6 },
	RockImpact = { Emission = 1.0, MaxParticles = 6, Density = 0.75 },
	DebrisSplash = { Emission = 0.6, MaxParticles = 3, Density = 0.5 },
	CharacterEntry = { Emission = 0.45, MaxParticles = 3, Density = 0.4 },
}

function StormSpray.getEventBurst(kind)
	if type(kind) ~= "string" then
		return nil
	end
	local src = EVENT_BURSTS[kind]
	if src == nil then
		return nil
	end
	return { Emission = src.Emission, MaxParticles = src.MaxParticles, Density = src.Density }
end

-- Bounded particle packet count for one event burst.
function StormSpray.computeEventEmitCount(energy, breaking, response, mobile)
	if type(response) ~= "table" then
		return 0
	end
	local e = tonumber(energy) or 0
	if e ~= e or e < 0 then e = 0 elseif e > 1 then e = 1 end
	local b = tonumber(breaking) or 0
	if b ~= b or b < 0 then b = 0 elseif b > 1 then b = 1 end
	local maxP = math.floor(tonumber(response.MaxParticles) or 4)
	if maxP ~= maxP or maxP < 0 then maxP = 4 end
	if mobile then
		maxP = math.max(1, math.floor(maxP * 0.65))
	end
	local strength = 0.55 * e + 0.45 * b
	local count = math.floor(1 + (maxP - 1) * strength * (tonumber(response.Emission) or 1) + 0.5)
	if count < 1 then count = 1 elseif count > maxP then count = maxP end
	return count
end

-- Emission direction from local crest normal + wind heading (radians above
-- horizontal). Falls back to wind + tilt when the normal is invalid.
function StormSpray.computeEmitDirection(normal, windDir, tiltRad)
	local wind = windDir
	if typeof(wind) ~= "Vector3" then
		wind = DEFAULT_WIND
	end
	local wx, wz = wind.X, wind.Z
	local wmag = math.sqrt(wx * wx + wz * wz)
	if wmag < 1.0e-4 or wmag ~= wmag then
		wx, wz = 0, 1
	else
		wx, wz = wx / wmag, wz / wmag
	end
	local tilt = tonumber(tiltRad) or 0.29
	if tilt ~= tilt then
		tilt = 0.29
	end
	local flat = Vector3.new(wx * math.cos(tilt), math.sin(tilt), wz * math.cos(tilt))
	if typeof(normal) ~= "Vector3" then
		return flat.Unit
	end
	local nx, ny, nz = normal.X, normal.Y, normal.Z
	if nx ~= nx or ny ~= ny or nz ~= nz or math.abs(ny) < 1.0e-4 then
		return flat.Unit
	end
	-- Combine wind heading with the crest's upwind-facing normal component.
	local nFlat = math.sqrt(nx * nx + nz * nz)
	local dir = flat
	if nFlat > 1.0e-4 then
		local strength = math.clamp(nFlat * (0.45 + 0.55 * math.abs(ny)) * 0.55, 0, 0.55)
		dir = flat * (1 - strength) + Vector3.new(nx / nFlat, 0.35 * ny, nz / nFlat) * strength
	end
	if dir.Magnitude < 1.0e-4 then
		return flat.Unit
	end
	local unit = dir.Unit
	if unit.Y < -0.2 then
		unit = Vector3.new(unit.X, -unit.Y * 0.5, unit.Z).Unit
	end
	return unit
end

-- Spray density factor from breaker/compression score and wind factor.
function StormSpray.computeSprayDensity(score, breaking, windFactor)
	local s = tonumber(score) or 0
	if s ~= s then s = 0 elseif s < 0 then s = 0 elseif s > 1 then s = 1 end
	local b = tonumber(breaking) or 0
	if b ~= b then b = 0 elseif b < 0 then b = 0 elseif b > 1 then b = 1 end
	local w = tonumber(windFactor) or 0
	if w ~= w then w = 0 elseif w < 0 then w = 0 elseif w > 1 then w = 1 end
	return math.clamp(s * (0.72 + 0.28 * w) + b * 0.22, 0, 1)
end

local function resolveOceanEvents(options, scriptObj)
	if options ~= nil and options.oceanEvents ~= nil then
		return options.oceanEvents
	end
	if scriptObj ~= nil and scriptObj.Parent ~= nil then
		local ok, mod = pcall(function()
			local child = scriptObj.Parent:FindFirstChild("OceanWaveEvents")
			if child ~= nil then
				return require(child)
			end
			return require(scriptObj.Parent:WaitForChild("OceanWaveEvents", 1))
		end)
		if ok and type(mod) == "table" and type(mod.sanitizeEvent) == "function" then
			return mod
		end
	end
	return nil
end

-- ===========================================================================
-- Construction
-- ===========================================================================

function StormSpray.new(options)
	options = options or {}
	local defs = StormSpray.DEFAULTS
	local self = setmetatable({}, StormSpray)

	local isMobile = options.mobile
	if type(isMobile) ~= "boolean" then
		isMobile = (UserInputService.TouchEnabled and not UserInputService.KeyboardEnabled)
			or Workspace:GetAttribute("StormForceMobile") == true
	end

	self._destroyed = false
	self._started = false
	self._inAuto = false
	self._autoUpdate = options.autoUpdate ~= false
	self._autoConn = nil

	self._mobile = isMobile
	self._camera = options.camera
	self._waveSet = options.waveSet
	self._oceanWavesOption = options.oceanWaves
	self._oceanWaves = nil
	self._getTime = options.getTime
	self._surfaceHeightFn = options.surfaceHeightFn
	self._autoUnderwater = options.autoUnderwater ~= false
	self._underwater = options.underwater == true
	self._effectiveUnderwater = false
	self._underwaterMargin = tonumber(options.underwaterMargin) or defs.underwaterMargin

	local wind = DEFAULT_WIND
	if typeof(options.windDirection) == "Vector3" then
		local w = Vector3.new(options.windDirection.X, 0, options.windDirection.Z)
		if w.Magnitude > 1e-3 then
			wind = w.Unit
		end
	end
	self._windDir = wind
	self._targetWindDir = wind
	local tilt = tonumber(options.emissionTilt) or defs.emissionTilt
	self._emissionTilt = tilt
	self._emitDir = (wind * math.cos(tilt) + Vector3.new(0, math.sin(tilt), 0)).Unit
	self._windSmoothTau = 0.6 -- exponential heading time constant (~2.5 s to settle)
	self._windDebugAccum = 0.5 -- publish applied heading on first refresh

	self._updateInterval = math.clamp(tonumber(options.updateInterval) or defs.updateInterval, 0.05, 0.5)
	self._topPercentile = math.clamp(tonumber(options.topPercentile) or defs.topPercentile, 0.05, 0.5)
	self._minFoam = math.clamp(tonumber(options.minFoam) or defs.minFoam, 0, 1)
	self._minScore = tonumber(options.minScore) or defs.minScore
	self._minSeparation = math.max(tonumber(options.minSeparation) or defs.minSeparation, 1)
	self._sepSq = self._minSeparation * self._minSeparation
	self._followResponse = math.max(tonumber(options.followResponse) or defs.followResponse, 0.1)
	self._spawnLift = tonumber(options.spawnLift) or defs.spawnLift
	self._keepRadius = math.max(tonumber(options.keepRadius) or defs.keepRadius, 1)
	self._keepRadiusSq = self._keepRadius * self._keepRadius

	local radii = if isMobile then MOBILE_RADII else DESKTOP_RADII
	local angleCount = if isMobile then MOBILE_ANGLES else DESKTOP_ANGLES
	self._radii = radii
	self._angleCount = angleCount
	local sampleCount = #radii * angleCount

	local slotCount = math.clamp(math.floor(tonumber(options.maxEmitters) or (if isMobile then 6 else 8)), 4, 8)
	local budget = if isMobile then defs.totalRateMobile else defs.totalRateDesktop
	local customBudget = tonumber(options.totalRate)
	if customBudget ~= nil then
		budget = math.min(budget, math.max(4, customBudget))
	end
	local rateScale = math.clamp(tonumber(options.rateScale) or defs.rateScale, 0, 1)
	budget *= rateScale
	local baseRate = budget / slotCount

	local dropletTex = normalizeAssetId(options.dropletTexture or options.sprayTexture or defs.dropletTexture)
	if dropletTex == "" then
		dropletTex = StormSpray.DROPLET_TEXTURE
	end
	local mistTex = normalizeAssetId(options.mistTexture)
	local mistCount = 0
	if mistTex ~= "" then
		mistCount = math.clamp(math.floor(slotCount / 4), 1, 2)
	end

	local rigParent = options.rigParent or Workspace
	local folder = Instance.new("Folder")
	folder.Name = "StormSprayRig"
	folder.Parent = rigParent
	self._folder = folder

	local slots = {}
	for i = 1, slotCount do
		local isMist = i > slotCount - mistCount
		local part = makeAnchorPart("StormSprayAnchor" .. i, folder)
		local emitter = newSprayEmitter(part, "StormSprayEmitter" .. i, if isMist then mistTex else dropletTex, isMist)
		slots[i] = {
			part = part,
			emitter = emitter,
			target = nil,
			-- Mist slots are slower/softer; total sum stays under budget.
			rate = baseRate * (if isMist then 0.35 else 1),
			mist = isMist,
			active = false,
			normal = nil,
			velocity = nil,
			burst = 0,
			speedFactor = 1,
			baseSpeedMin = emitter.Speed.Min,
			baseSpeedMax = emitter.Speed.Max,
			emitDir = self._emitDir,
		}
	end
	self._slots = slots

	-- Reusable scratch buffers: zero per-refresh table allocation in steady state.
	self._scratch = {}
	self._scanOpts = { iterations = 2, polish = false }
	self._crestOpts = { iterations = 3, polish = true }

	local samples = table.create(sampleCount)
	for i = 1, sampleCount do
		samples[i] = { x = 0, z = 0, y = -1e9 }
	end
	self._samples = samples

	-- Rescore more than the picking slots: the top of the height distribution
	-- (where non-breaking wind spindrift lives) plus any breaking compression
	-- found slightly below the top percentile.
	local rescoreCap = math.min(sampleCount, if isMobile then 10 else 14)
	self._rescoreCap = rescoreCap
	local scored = table.create(rescoreCap)
	for i = 1, rescoreCap do
		scored[i] = { valid = false, x = 0, z = 0, y = 0, score = -1 }
	end
	self._scored = scored

	local chosen = table.create(slotCount)
	for i = 1, slotCount do
		chosen[i] = { x = 0, y = 0, z = 0, score = 0 }
	end
	self._chosen = chosen

	local used = table.create(slotCount, false)
	self._usedChosen = used
	local assign = table.create(slotCount)
	self._assign = assign

	self._scanIndex = 0
	self._accum = 0
	self._hasRefreshed = false

	-- Bounded typed-event queue consumed on the existing refresh cadence.
	self._oceanEvents = resolveOceanEvents(options, if script ~= nil then script else nil)
	self._eventQueueCap = math.clamp(math.floor(tonumber(options.eventQueueCap) or (if isMobile then 10 else 16)), 4, 24)
	self._eventQueue = {}
	self._eventQueueDropped = 0
	self._eventThrottle = nil
	if self._oceanEvents ~= nil and type(self._oceanEvents.newThrottle) == "function" then
		local okT, throttle = pcall(self._oceanEvents.newThrottle, {
			cooldown = 0.12,
			rateWindow = 1.0,
			maxPerKind = 5,
			maxActivePerKind = 2,
			activeWindow = 0.5,
			maxPerWindowGlobal = 8,
			kinds = {
				CrestBreak = { cooldown = 0.25, maxPerWindow = 4, activeWindow = 0.8, maxActivePerKind = 2 },
				BowSplash = { cooldown = 0.25, maxPerWindow = 3, activeWindow = 0.6, maxActivePerKind = 1 },
				HullImpact = { cooldown = 0.25, maxPerWindow = 3, activeWindow = 0.6, maxActivePerKind = 1 },
				RockImpact = { cooldown = 0.25, maxPerWindow = 3, activeWindow = 0.7, maxActivePerKind = 2 },
			},
		})
		if okT and throttle ~= nil then
			self._eventThrottle = throttle
		end
	end
	self._pendingBursts = {}
	self._maxPendingBursts = 6
	self._eventStats = { queued = 0, dropped = 0, processed = 0, throttled = 0, emitted = 0, skipped = 0 }

	return self
end

-- ===========================================================================
-- Internal state helpers
-- ===========================================================================

function StormSpray:_disconnectAuto()
	if self._autoConn ~= nil then
		self._autoConn:Disconnect()
		self._autoConn = nil
	end
end

function StormSpray:_now()
	local getTime = self._getTime
	if getTime ~= nil then
		local ok, value = pcall(getTime)
		if ok and type(value) == "number" and value == value then
			return value
		end
	end
	local ok, value = pcall(serverNowSeconds)
	if ok and type(value) == "number" and value == value then
		return value
	end
	return os.clock()
end

function StormSpray:_disableAll()
	local slots = self._slots
	if slots == nil then
		return
	end
	for i = 1, #slots do
		local slot = slots[i]
		slot.target = nil
		slot.normal = nil
		slot.velocity = nil
		slot.burst = 0
		if slot.active then
			slot.active = false
			slot.part.CFrame = PARK_CFRAME
		end
		local emitter = slot.emitter
		if emitter.Enabled then
			emitter.Enabled = false
		end
		if emitter.Rate ~= 0 then
			emitter.Rate = 0
		end
	end
	if self._pendingBursts ~= nil then
		for i = #self._pendingBursts, 1, -1 do
			self._pendingBursts[i] = nil
		end
	end
end

-- ===========================================================================
-- Typed ocean event intake (bounded queue -> pending burst packets)
-- ===========================================================================

local function rawSprayFiniteNumber(value)
	return type(value) == "number" and value == value and value ~= math.huge and value ~= -math.huge
end

local function validateRawSprayEvent(raw)
	if type(raw) ~= "table" or type(raw.Kind) ~= "string" then
		return false
	end
	for _, key in ipairs({ "Sequence", "Time", "Energy", "Compression", "Breaking", "Seed" }) do
		local value = raw[key]
		if value ~= nil and not rawSprayFiniteNumber(value) then
			return false
		end
	end
	for _, key in ipairs({ "Position", "Normal", "WaterVelocity", "SourceVelocity" }) do
		local value = raw[key]
		if value ~= nil then
			if typeof(value) == "Vector3" then
				if not (rawSprayFiniteNumber(value.X) and rawSprayFiniteNumber(value.Y) and rawSprayFiniteNumber(value.Z)) then
					return false
				end
			else
				return false
			end
		end
	end
	return true
end

function StormSpray:submitOceanEvent(rawEvent)
	if self._destroyed then
		return false
	end
	local events = self._oceanEvents
	if events == nil or type(events.sanitizeEvent) ~= "function" or self._eventQueue == nil then
		return false
	end
	if not validateRawSprayEvent(rawEvent) then
		return false
	end
	local event = events.sanitizeEvent(rawEvent)
	if event == nil or EVENT_BURSTS[event.Kind] == nil then
		return false
	end
	local queue = self._eventQueue
	if #queue >= self._eventQueueCap then
		table.remove(queue, 1)
		self._eventQueueDropped += 1
		self._eventStats.dropped += 1
	end
	queue[#queue + 1] = event
	self._eventStats.queued += 1
	return true
end

StormSpray.consumeOceanEvent = StormSpray.submitOceanEvent

function StormSpray:_drainEventsToBursts(now)
	local queue = self._eventQueue
	if queue == nil or #queue == 0 then
		return
	end
	local handled = 0
	while #queue > 0 and handled < 4 do
		local event = table.remove(queue, 1)
		handled += 1
		self._eventStats.processed += 1
		if self._eventThrottle ~= nil and not self._eventThrottle:accept(event, now) then
			self._eventStats.throttled += 1
		else
			local response = EVENT_BURSTS[event.Kind]
			if response ~= nil then
				local bursts = self._pendingBursts
				if #bursts >= (self._maxPendingBursts or 6) then
					table.remove(bursts, 1)
					self._eventStats.skipped += 1
				end
				bursts[#bursts + 1] = {
					kind = event.Kind,
					x = event.Position.X,
					y = event.Position.Y,
					z = event.Position.Z,
					energy = event.Energy,
					breaking = event.Breaking,
					response = response,
				}
			end
		end
	end
end

function StormSpray:_applyPendingBursts()
	local bursts = self._pendingBursts
	local slots = self._slots
	if bursts == nil or slots == nil or #bursts == 0 then
		return
	end
	local slotCount = #slots
	for b = 1, #bursts do
		local burst = bursts[b]
		local bestSlot, bestD = nil, 10000 -- within ~100 studs of the event
		for i = 1, slotCount do
			local slot = slots[i]
			if slot.active and slot.target ~= nil then
				local tgt = slot.target
				local dx = tgt.X - burst.x
				local dz = tgt.Z - burst.z
				local dSq = dx * dx + dz * dz
				if dSq < bestD then
					bestD = dSq
					bestSlot = slot
				end
			end
		end
		if bestSlot ~= nil then
			local count = StormSpray.computeEventEmitCount(burst.energy, burst.breaking, burst.response, self._mobile)
			if count > 0 then
				local ok = pcall(function()
					bestSlot.emitter:Emit(count)
				end)
				if ok then
					self._eventStats.emitted += count
					local energy = math.clamp(tonumber(burst.energy) or 0, 0, 1)
					local emission = tonumber(burst.response.Emission) or 0.5
					bestSlot.burst = math.clamp((bestSlot.burst or 0) + emission * (0.5 + 0.5 * energy), 0, 1)
				end
			end
		else
			self._eventStats.skipped += 1
		end
	end
	for b = #bursts, 1, -1 do
		bursts[b] = nil
	end
end

function StormSpray:getEventStats()
	local stats = self._eventStats or {}
	return {
		queued = stats.queued or 0,
		dropped = stats.dropped or 0,
		processed = stats.processed or 0,
		throttled = stats.throttled or 0,
		emitted = stats.emitted or 0,
		skipped = stats.skipped or 0,
		queueSize = if self._eventQueue ~= nil then #self._eventQueue else 0,
		capacity = self._eventQueueCap or 0,
		pendingBursts = if self._pendingBursts ~= nil then #self._pendingBursts else 0,
	}
end

function StormSpray:_isCameraUnderwater(waveSet, oceanWaves, camPos, t)
	if self._underwater then
		return true
	end
	if not self._autoUnderwater then
		return false
	end
	local surfaceY = nil
	local heightFn = self._surfaceHeightFn
	if heightFn ~= nil then
		local ok, value = pcall(heightFn, camPos.X, camPos.Z, t)
		if ok and type(value) == "number" and value == value then
			surfaceY = value
		end
	end
	if surfaceY == nil and oceanWaves ~= nil and waveSet ~= nil then
		local y = getHeightSafe(oceanWaves, waveSet, camPos.X, camPos.Z, t, self._crestOpts)
		if y ~= nil then
			surfaceY = y
		end
	end
	if surfaceY ~= nil and camPos.Y < surfaceY - self._underwaterMargin then
		return true
	end
	return false
end

-- ===========================================================================
-- Refresh (~10 Hz): sample crests, pick separated targets, steer pooled rigs
-- ===========================================================================

function StormSpray:_refresh(elapsed, camera)
	local slots = self._slots
	if slots == nil then
		return
	end
	self._windDebugAccum += math.max(elapsed, 0)
	self:_updateWind(elapsed)
	self:_publishWindDebug(false)
	if camera == nil then
		camera = self._camera or Workspace.CurrentCamera
	end
	if camera == nil then
		self:_disableAll()
		return
	end
	self._camera = camera
	local camPos = camera.CFrame.Position
	local t = self:_now()
	self:_drainEventsToBursts(t)
	local waveSet = self._waveSet
	local oceanWaves = resolveOceanWaves(self)
	if waveSet == nil or oceanWaves == nil then
		self._effectiveUnderwater = false
		self:_disableAll()
		return
	end

	if self:_isCameraUnderwater(waveSet, oceanWaves, camPos, t) then
		self._effectiveUnderwater = true
		self:_disableAll()
		return
	end
	self._effectiveUnderwater = false

	-- 1) Cheap height scan over wind-aligned rings around the camera.
	local samples = self._samples
	local radii = self._radii
	local angleCount = self._angleCount
	local step = TWO_PI / angleCount
	local windAngle = math.atan2(self._windDir.Z, self._windDir.X)
	local scanPhase = (self._scanIndex * GOLDEN_FRACTION) % 1
	self._scanIndex += 1
	local scanOpts = self._scanOpts

	local write = 0
	local validCount = 0
	local scanSample = self._scratch
	for r = 1, #radii do
		local radius = radii[r]
		local ringPhase = (r - 1) * 0.37
		for a = 0, angleCount - 1 do
			write += 1
			local angle = windAngle + (a + ringPhase + scanPhase) * step
			local x = camPos.X + math.cos(angle) * radius
			local z = camPos.Z + math.sin(angle) * radius
			local s = samples[write]
			if sampleSurfaceSafe(oceanWaves, waveSet, x, z, t, scanSample) then
				-- Keep the displaced world position (Lagrangian sample).
				s.x = scanSample.x
				s.z = scanSample.z
				s.y = scanSample.y
				validCount += 1
			else
				s.x = x
				s.z = z
				s.y = -1e9
			end
		end
	end

	if validCount < 4 then
		self:_disableAll()
		return
	end

	-- 2) Rank by height, then rescore the top percentile with Jacobian/foam.
	table.sort(samples, sortSamplesByY)
	local thresholdIndex = math.clamp(math.floor(validCount * self._topPercentile + 0.5), 1, validCount)
	local threshold = samples[thresholdIndex].y
	local maxY = samples[1].y
	local span = maxY - threshold
	if span < 1e-3 then
		span = 1e-3
	end

	local scored = self._scored
	local cap = self._rescoreCap
	for i = 1, cap do
		local entry = scored[i]
		entry.score = -1
		entry.valid = false
	end

	local foamThreshold = 0.8
	local cfg = waveSet.config
	if type(cfg) == "table" and type(cfg.foamThreshold) == "number" then
		foamThreshold = cfg.foamThreshold
	end

	local scratch = self._scratch
	local minFoam = self._minFoam
	local minScore = self._minScore
	local scoredN = 0
	local limit = math.min(cap, validCount)
	for i = 1, limit do
		local s = samples[i]
		if sampleSurfaceSafe(oceanWaves, waveSet, s.x, s.z, t, scratch) then
			local y = scratch.y
			local foam = scratch.foamSource
			local jac = scratch.jacobian
			if type(y) == "number" and y == y and type(foam) == "number" and foam == foam then
				if type(jac) ~= "number" or jac ~= jac then
					jac = 1
				end
				local isTopCrest = s.y >= threshold - 1e-6
				foam = math.clamp(foam, 0, 1)
				local breaking = foam >= minFoam or jac < foamThreshold
				-- Accept high-percentile crests OR breaking compression.
				if isTopCrest or breaking then
					local hNorm = 0.5 + 0.5 * math.clamp((y - threshold) / span, 0, 1)
					local score = 0.45 * hNorm + 0.55 * foam
					if breaking then
						score += 0.12
					end
					if score > minScore then
						scoredN += 1
						local entry = scored[scoredN]
						entry.valid = true
						entry.x = s.x
						entry.z = s.z
						entry.y = y
						entry.score = score
						entry.breaking = if breaking then math.clamp(foam + 0.25, 0, 1) else math.clamp(foam * 0.5, 0, 1)
						local n = scratch.normal
						if typeof(n) == "Vector3" and n.Magnitude > 1.0e-4 then
							local nu = n.Unit
							entry.nx, entry.ny, entry.nz = nu.X, nu.Y, nu.Z
						else
							entry.nx, entry.ny, entry.nz = 0, 1, 0
						end
						local v = scratch.velocity
						if typeof(v) == "Vector3" then
							entry.vx, entry.vy, entry.vz = v.X, v.Y, v.Z
						else
							entry.vx, entry.vy, entry.vz = 0, 0, 0
						end
					end
				end
			end
		end
	end

	if scoredN == 0 then
		self:_disableAll()
		return
	end

	-- 3) Greedy pick with minimum spacing so emitters cover distinct crests.
	table.sort(scored, sortScoredByScore)
	local chosen = self._chosen
	local chosenN = 0
	local sepSq = self._sepSq
	local slotCount = #slots
	for i = 1, cap do
		local c = scored[i]
		if not c.valid or c.score <= 0 or chosenN >= slotCount then
			break
		end
		local spaced = true
		for j = 1, chosenN do
			local o = chosen[j]
			local dx = c.x - o.x
			local dz = c.z - o.z
			if dx * dx + dz * dz < sepSq then
				spaced = false
				break
			end
		end
		if spaced then
			chosenN += 1
			local e = chosen[chosenN]
			e.x = c.x
			e.y = c.y
			e.z = c.z
			e.score = c.score
			e.breaking = c.breaking or 0
			e.nx, e.ny, e.nz = c.nx or 0, c.ny or 1, c.nz or 0
			e.vx, e.vy, e.vz = c.vx or 0, c.vy or 0, c.vz or 0
		end
	end

	if chosenN == 0 then
		self:_disableAll()
		return
	end

	-- 4) Match chosen crests to pooled slots (hysteresis keeps emitters steady).
	local used = self._usedChosen
	for i = 1, chosenN do
		used[i] = false
	end
	local assign = self._assign
	for i = 1, slotCount do
		assign[i] = nil
	end

	local keepSq = self._keepRadiusSq
	for i = 1, slotCount do
		local target = slots[i].target
		if target ~= nil then
			local bestJ = nil
			local bestD = keepSq
			for j = 1, chosenN do
				if not used[j] then
					local c = chosen[j]
					local dx = c.x - target.X
					local dz = c.z - target.Z
					local d = dx * dx + dz * dz
					if d < bestD then
						bestD = d
						bestJ = j
					end
				end
			end
			if bestJ ~= nil then
				used[bestJ] = true
				assign[i] = chosen[bestJ]
			end
		end
	end

	for j = 1, chosenN do
		if not used[j] then
			local c = chosen[j]
			local freeSlot = nil
			local freeD = math.huge
			for i = 1, slotCount do
				if assign[i] == nil then
					local ref = slots[i].target
					if ref == nil then
						ref = slots[i].part.CFrame.Position
					end
					local dx = c.x - ref.X
					local dz = c.z - ref.Z
					local d = dx * dx + dz * dz
					if d < freeD then
						freeD = d
						freeSlot = i
					end
				end
			end
			if freeSlot == nil then
				break
			end
			used[j] = true
			assign[freeSlot] = c
		end
	end

	-- 5) Slide anchors and set rates (sum stays under the particle budget).
	local alpha = 1 - math.exp(-self._followResponse * math.max(elapsed, 0.001))
	if alpha > 1 then
		alpha = 1
	end
	local spawnLift = self._spawnLift
	-- Wind speed from existing Workspace attrs (drives particle speed/density).
	local windSpeed = 24
	local wsAttr = Workspace:GetAttribute("StormWindSpeed")
	if type(wsAttr) == "number" and wsAttr == wsAttr and wsAttr >= 0 then
		windSpeed = math.clamp(wsAttr, 0, 80)
	else
		local okW, gw = pcall(function()
			return Workspace.GlobalWind
		end)
		if okW and typeof(gw) == "Vector3" then
			windSpeed = math.clamp(gw.Magnitude, 0, 80)
		end
	end
	local windFactor = math.clamp(windSpeed / 48, 0, 1)
	local burstDecay = math.exp(-math.max(elapsed, 0.001) * 2.2)

	for i = 1, slotCount do
		local slot = slots[i]
		local c = assign[i]
		if c ~= nil then
			local want = Vector3.new(c.x, c.y + spawnLift, c.z)
			local current = slot.part.CFrame.Position
			local newPos
			if slot.target == nil then
				newPos = want
			else
				local dist = (want - current).Magnitude
				if dist > 48 then
					newPos = want
				elseif dist > 0.05 then
					newPos = current:Lerp(want, alpha)
				else
					newPos = want
				end
			end
			local crestNormal = nil
			if c.nx ~= nil then
				local nvec = Vector3.new(c.nx, c.ny or 1, c.nz or 0)
				if nvec.Magnitude > 1.0e-4 then
					crestNormal = nvec.Unit
				end
			end
			local slotEmitDir = StormSpray.computeEmitDirection(crestNormal, self._windDir, self._emissionTilt)
			slot.part.CFrame = CFrame.lookAt(newPos, newPos + slotEmitDir)
			slot.target = want
			slot.active = true
			slot.normal = crestNormal
			slot.emitDir = slotEmitDir
			slot.burst = math.clamp((tonumber(slot.burst) or 0) * burstDecay, 0, 1)

			-- Speed follows wind + local crest orbital velocity; bounded scale.
			local crestSpeed = math.sqrt((c.vx or 0) ^ 2 + (c.vy or 0) ^ 2 + (c.vz or 0) ^ 2)
			local speedFactor = 0.78 + 0.34 * windFactor + 0.22 * math.clamp(crestSpeed / 12, 0, 1)
			if math.abs((slot.speedFactor or 1) - speedFactor) > 0.03 and slot.baseSpeedMin ~= nil and slot.baseSpeedMax ~= nil then
				slot.speedFactor = speedFactor
				local emitterRef = slot.emitter
				pcall(function()
					emitterRef.Speed = NumberRange.new(slot.baseSpeedMin * speedFactor, slot.baseSpeedMax * speedFactor)
				end)
			end

			local density = StormSpray.computeSprayDensity(c.score, c.breaking or 0, windFactor)
			local rate = slot.rate * math.clamp(0.45 + 0.55 * density + 0.35 * slot.burst, 0, 1)
			if rate < 0.05 then
				rate = 0
			end
			local wantEnabled = rate > 0
			local emitter = slot.emitter
			if emitter.Enabled ~= wantEnabled then
				emitter.Enabled = wantEnabled
			end
			if emitter.Rate ~= rate then
				emitter.Rate = rate
			end
		else
			slot.target = nil
			slot.normal = nil
			slot.burst = 0
			if slot.active then
				slot.active = false
				slot.part.CFrame = PARK_CFRAME
			end
			local emitter = slot.emitter
			if emitter.Enabled then
				emitter.Enabled = false
			end
			if emitter.Rate ~= 0 then
				emitter.Rate = 0
			end
		end
	end
	self:_applyPendingBursts()
end

-- ===========================================================================
-- Public API
-- ===========================================================================

function StormSpray:start()
	if self._destroyed or self._started then
		return self
	end
	self._started = true
	self._hasRefreshed = false
	self._accum = 0
	if self._autoUpdate and self._autoConn == nil then
		self._autoConn = RunService.RenderStepped:Connect(function(dt)
			if self._destroyed or not self._started then
				return
			end
			self._inAuto = true
			self:update(dt)
			self._inAuto = false
		end)
	end
	return self
end

function StormSpray:stop()
	if self._destroyed then
		return self
	end
	self._started = false
	self:_disconnectAuto()
	self:_disableAll()
	self._hasRefreshed = false
	self._accum = 0
	self._effectiveUnderwater = false
	return self
end

-- update(dt, waveSet, camera)
--   Call every frame (or let start() drive RenderStepped when autoUpdate=true).
--   The first external call detaches the optional RenderStepped hook so manual
--   and automatic driving never double-step. Sampling/emitter updates run at
--   options.updateInterval (~10 Hz).
function StormSpray:update(dt, waveSet, camera)
	if self._destroyed or not self._started then
		return
	end
	if not self._inAuto then
		self:_disconnectAuto()
	end
	if waveSet ~= nil then
		self._waveSet = waveSet
	end
	if camera ~= nil then
		self._camera = camera
	end

	dt = tonumber(dt) or 0
	if dt < 0 then
		dt = 0
	elseif dt > 0.25 then
		dt = 0.25
	end

	local interval = self._updateInterval
	self._accum += dt
	if self._hasRefreshed and self._accum < interval then
		return
	end

	local elapsed = self._accum
	self._accum = 0
	self._hasRefreshed = true
	local cam = self._camera or Workspace.CurrentCamera
	if cam == nil then
		self:_disableAll()
		return
	end
	self:_refresh(elapsed, cam)
end

function StormSpray:_updateWind(dt)
	local target = self._targetWindDir
	local cur = self._windDir
	if cur.X == target.X and cur.Z == target.Z then
		return false
	end
	local alpha = 1 - math.exp(-math.max(dt, 0) / self._windSmoothTau)
	if alpha <= 0 then
		return false
	end
	local nx, nz = smoothHeading(cur.X, cur.Z, target.X, target.Z, alpha)
	self._windDir = if nx == target.X and nz == target.Z then target else Vector3.new(nx, 0, nz)
	local tilt = self._emissionTilt
	self._emitDir = (self._windDir * math.cos(tilt) + Vector3.new(0, math.sin(tilt), 0)).Unit
	return true
end

function StormSpray:_publishWindDebug(force)
	if not force and self._windDebugAccum < 0.5 then
		return
	end
	self._windDebugAccum = 0
	local live = self._targetWindDir
	local applied = self._windDir
	pcall(function()
		local dbg = Workspace:FindFirstChild("PoolDebug")
		if dbg == nil then
			dbg = Instance.new("Folder")
			dbg.Name = "PoolDebug"
			dbg.Parent = Workspace
		end
		dbg:SetAttribute("SprayWindTargetDeg", headingDeg(live.X, live.Z))
		dbg:SetAttribute("SprayWindAppliedDeg", headingDeg(applied.X, applied.Z))
	end)
end

function StormSpray:setWindDirection(vector)
	if self._destroyed or typeof(vector) ~= "Vector3" then
		return false
	end
	local vx, vz = vector.X, vector.Z
	local mag = math.sqrt(vx * vx + vz * vz)
	if mag < 1e-4 or mag ~= mag then
		return false
	end
	self._targetWindDir = Vector3.new(vx / mag, 0, vz / mag)
	self:_publishWindDebug(true)
	return true
end

function StormSpray:getWindDirection()
	return self._windDir
end

function StormSpray:setUnderwater(underwater)
	if self._destroyed then
		return self
	end
	underwater = underwater == true
	if self._underwater == underwater then
		return self
	end
	self._underwater = underwater
	if underwater then
		self._effectiveUnderwater = true
		self:_disableAll()
	elseif self._started then
		-- Trigger a fresh scan on the next update call.
		self._accum = math.max(self._accum, self._updateInterval)
	end
	return self
end

function StormSpray:isUnderwater()
	return self._underwater or self._effectiveUnderwater
end

function StormSpray:getRig()
	return self._folder
end

function StormSpray:destroy()
	if self._destroyed then
		return
	end
	self._destroyed = true
	self._started = false
	self:_disconnectAuto()
	local folder = self._folder
	self._folder = nil
	if folder ~= nil then
		folder:Destroy()
	end
	self._slots = nil
	self._samples = nil
	self._scored = nil
	self._chosen = nil
	self._usedChosen = nil
	self._assign = nil
	self._scratch = nil
	self._waveSet = nil
	self._camera = nil
	self._oceanWaves = nil
	self._oceanWavesOption = nil
	self._surfaceHeightFn = nil
	self._getTime = nil
	self._targetWindDir = nil
	self._emitDir = nil
	self._eventQueue = nil
	self._pendingBursts = nil
	self._oceanEvents = nil
	if self._eventThrottle ~= nil and type(self._eventThrottle.reset) == "function" then
		self._eventThrottle:reset()
	end
	self._eventThrottle = nil
end

return StormSpray
