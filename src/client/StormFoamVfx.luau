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
  hysteresis via life shortening, lifetime 1-4 s plus a ~0.9 s hold/fade tail.
- Spawn rate is token-bucket capped (sparse, never blankets the sea) and
  uses deterministic golden-angle ring scans around the camera.  Each scan
  picks up to 2 separated top candidates (deterministic score/position
  tie-break); a subset of pool slots render windrow-style patches elongated
  along the live wind heading.
- Wind heading is live: setWindDirection(vector) smoothly turns the cached
  wind basis over ~1-3 s on the update cadence without touching instances.
  Counters + headings are published to Workspace.PoolDebug.
- Weather-stage windrows: reads Workspace.StormWeatherStage / StormWindSpeed
  (throttled) and Workspace.GlobalWind heading fallback.  StormBuilding /
  FullStorm / Squall raise the windrow spawn chance; Lull / EyeRelief lower
  it.  Windrow slots keep the existing pooled subset, stay long/thin and are
  alpha-capped so they never out-shine the ship wake.
- Active patches drift with sampled surface Velocity plus a wind advection
  term WindDir * WindSpeed * stageScale * dt (windrows drift slightly faster),
  conform position and Normal to the sampled surface at 15 Hz, stretch along
  the local crest tangent (or wind axis for windrows), fade in/out and
  pool/recycle.
- Look profile style: setLookStyle(opacityMultiplier, spawnRateMultiplier)
  (or a look id / profile table) scales pooled patch alpha and the token
  bucket refill rate.  Pool caps stay 16 desktop / 10 mobile and no Instance
  is created per frame.
- Rock formation scan consumes StormRockFormationCatalog entries
  (Key, X, Z, Radius, PeakHeight, FoamRadius, SprayCount, WindwardOffset).
- Typed ocean events: submitOceanEvent(raw) / consumeOceanEvent / queueOceanEvent
  validate via OceanWaveEvents, queue into a bounded drop-oldest FIFO (<=24
  desktop, <=14 mobile via eventQueueCap) and drain <=4/frame through a
  per-kind throttle into pooled crest/rock/impact patches + ripple stamps.
- Rain-stamped ripples: a second pooled set of <=8 desktop / <=5 mobile
  SurfaceGui ripple stamps (built once in _build) driven by existing workspace
  rain attrs (StormWeatherRainIntensity / StormRainFactor) with deterministic
  jittered annulus placement and a bounded accumulator (no per-frame Instances,
  no new asset IDs; reuses the foam lace texture). Underwater clears new rain
  stamps.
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
	windSmoothTau = 0.6, -- exponential heading time constant (~2.5 s to settle)
	windrowEvery = 3, -- every Nth pool slot renders windrow-style
	windrowLengthScale = 1.35,
	windrowWidthScale = 0.72,
	windrowMinLength = 6.0,
	windrowMaxLength = 20.0,
	windrowMinWidth = 1.5,
	windrowMaxWidth = 3.2,
	windrowOpacityScale = 0.80,
	windrowMaxAlpha = 0.78, -- windrows stay behind the ship wake contrast
	windrowAdvectionScale = 1.25, -- windrows drift slightly faster with wind
	envRefreshInterval = 0.25, -- StormWeatherStage / StormWindSpeed poll period
	lookOpacityMin = 0.25,
	lookOpacityMax = 2.0,
	lookSpawnMin = 0.20,
	lookSpawnMax = 2.50,
	candidateSlots = 6, -- top-scored samples retained per scan
	maxCandidatesPerScan = 2, -- separated spawns per scan
	candidateSeparation = 14, -- studs between picked candidates in one scan
	holdTail = 0.9, -- seconds of grace after losing the crest (was 0.30)
	fadeOut = 1.1, -- seconds of fade-out tail (was 0.70)
}

local function clamp(v, lo, hi)
	if v < lo then return lo elseif v > hi then return hi end
	return v
end

local function clamp01(v)
	if v ~= v then return 0 end
	if v < 0 then return 0 elseif v > 1 then return 1 end
	return v
end

local function smooth01(v)
	v = clamp01(v)
	return v * v * (3.0 - 2.0 * v)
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

local function getPoolDebug()
	local dbg = Workspace:FindFirstChild("PoolDebug")
	if dbg == nil then
		dbg = Instance.new("Folder")
		dbg.Name = "PoolDebug"
		dbg.Parent = Workspace
	end
	return dbg
end

-- Deterministic candidate ordering: higher score first; ties broken by
-- position (x, then z) so results never depend on scan phase.
local function candidateBefore(score, x, z, oScore, oX, oZ)
	if score > oScore + 1e-6 then
		return true
	elseif score < oScore - 1e-6 then
		return false
	end
	if x ~= oX then
		return x < oX
	end
	return z < oZ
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

-- ---------------------------------------------------------------------------
-- Pure helpers (exported for Lune tests / QA)
-- ---------------------------------------------------------------------------
local DEFAULT_STAGE = "FullStorm"
local WINDROW_STAGES = {
	Lull = { WindrowChance = 0.22, AdvectionScale = 0.050, LengthScale = 0.90, WidthScale = 0.90 },
	StormBuilding = { WindrowChance = 0.62, AdvectionScale = 0.075, LengthScale = 0.96, WidthScale = 0.95 },
	FullStorm = { WindrowChance = 0.82, AdvectionScale = 0.095, LengthScale = 1.00, WidthScale = 1.00 },
	Squall = { WindrowChance = 0.95, AdvectionScale = 0.115, LengthScale = 1.05, WidthScale = 1.02 },
	EyeRelief = { WindrowChance = 0.12, AdvectionScale = 0.040, LengthScale = 0.86, WidthScale = 0.88 },
}
local STAGE_ALIASES = {
	lull = "Lull", calm = "Lull", light = "Lull",
	stormbuilding = "StormBuilding", building = "StormBuilding", buildingstorm = "StormBuilding",
	fullstorm = "FullStorm", storm = "FullStorm", overcast = "FullStorm",
	visibilitypocket = "FullStorm", pocket = "FullStorm",
	squall = "Squall", heavysquall = "Squall", heavyrain = "Squall",
	extreme = "Squall", extremeevent = "Squall",
	eyerelief = "EyeRelief", eye = "EyeRelief", calmeye = "EyeRelief",
}
local LOOK_STYLES = {
	NorthAtlanticV6 = { OpacityMultiplier = 1.00, SpawnRateMultiplier = 1.00 },
	AbyssalGlass = { OpacityMultiplier = 0.78, SpawnRateMultiplier = 0.72 },
	WindCombedSteel = { OpacityMultiplier = 1.12, SpawnRateMultiplier = 1.18 },
	Caustic = { OpacityMultiplier = 1.00, SpawnRateMultiplier = 1.00 },
}
local LOOK_ALIASES = {
	northatlanticv6 = "NorthAtlanticV6", v6 = "NorthAtlanticV6",
	abyssalglass = "AbyssalGlass", abyssal = "AbyssalGlass",
	windcombedsteel = "WindCombedSteel", steel = "WindCombedSteel",
	caustic = "Caustic",
}

local function normalizeLookId(raw)
	if type(raw) ~= "string" then
		return "NorthAtlanticV6"
	end
	if LOOK_STYLES[raw] ~= nil then
		return raw
	end
	local key = string.lower(string.gsub(raw, "[%s_%-]", ""))
	return LOOK_ALIASES[key] or "NorthAtlanticV6"
end

-- Canonical weather stage name from a Workspace.StormWeatherStage value.
-- Aliases follow StormOceanVisualProfiles (Extreme -> Squall, Eye -> EyeRelief);
-- nil / unknown falls back to FullStorm.
function StormFoamVfx.resolveWeatherStage(stageName)
	if type(stageName) == "table" and type(stageName.Name) == "string" then
		stageName = stageName.Name
	end
	if type(stageName) ~= "string" then
		return DEFAULT_STAGE
	end
	local key = string.lower(string.gsub(stageName, "[%s_%-]", ""))
	return STAGE_ALIASES[key] or DEFAULT_STAGE
end

-- Stage windrow gating + advection + shape scales (new table, never shared).
function StormFoamVfx.getWindrowProfile(stageName)
	local stage = StormFoamVfx.resolveWeatherStage(stageName)
	local src = WINDROW_STAGES[stage]
	return {
		Stage = stage,
		WindrowChance = src.WindrowChance,
		AdvectionScale = src.AdvectionScale,
		LengthScale = src.LengthScale,
		WidthScale = src.WidthScale,
	}
end

-- Look profile pooled-patch multipliers. Accepts a look id, a profile table
-- (FoamPatchOpacityMultiplier / FoamPatchSpawnRateMultiplier or
-- OpacityMultiplier / SpawnRateMultiplier), or nil (V6 identity).
function StormFoamVfx.resolveLookStyle(look)
	local id = "NorthAtlanticV6"
	local om, sm = nil, nil
	if type(look) == "table" then
		om = look.OpacityMultiplier
		if om == nil then om = look.FoamPatchOpacityMultiplier end
		if om == nil then om = look.opacityMultiplier end
		sm = look.SpawnRateMultiplier
		if sm == nil then sm = look.FoamPatchSpawnRateMultiplier end
		if sm == nil then sm = look.spawnRateMultiplier end
		local rawId = look.LookId or look.Id or look.lookId or look.Look or look.id
		if rawId ~= nil then
			id = normalizeLookId(rawId)
		end
	elseif type(look) == "string" then
		id = normalizeLookId(look)
	end
	local base = LOOK_STYLES[id]
	om = tonumber(om)
	sm = tonumber(sm)
	return {
		LookId = id,
		OpacityMultiplier = clamp(
			if om ~= nil and om == om then om else base.OpacityMultiplier,
			DEFAULTS.lookOpacityMin,
			DEFAULTS.lookOpacityMax
		),
		SpawnRateMultiplier = clamp(
			if sm ~= nil and sm == sm then sm else base.SpawnRateMultiplier,
			DEFAULTS.lookSpawnMin,
			DEFAULTS.lookSpawnMax
		),
	}
end

-- Pooled patch alpha after look opacity + envelope; windrows are alpha-capped
-- so the ship wake remains the dominant foam trail.
function StormFoamVfx.computePatchAlpha(opacity, lookOpacityMultiplier, fadeIn, fadeOut, breathe, isWindrow)
	local alpha = clamp01(
		(tonumber(opacity) or 0)
			* (tonumber(lookOpacityMultiplier) or 1)
			* (tonumber(fadeIn) or 1)
			* (tonumber(fadeOut) or 1)
			* (tonumber(breathe) or 1)
	)
	if isWindrow then
		alpha = math.min(alpha, DEFAULTS.windrowMaxAlpha)
	end
	return alpha
end

-- Restrained windrow length / width in studs for the active weather stage.
function StormFoamVfx.computeWindrowSize(length, width, stageName)
	local prof = StormFoamVfx.getWindrowProfile(stageName)
	local len = (tonumber(length) or 10) * DEFAULTS.windrowLengthScale * prof.LengthScale
	local wid = (tonumber(width) or 3) * DEFAULTS.windrowWidthScale * prof.WidthScale
	return clamp(len, DEFAULTS.windrowMinLength, DEFAULTS.windrowMaxLength),
		clamp(wid, DEFAULTS.windrowMinWidth, DEFAULTS.windrowMaxWidth)
end

-- Wind advection velocity (studs/s) for a patch kind in the given stage.
-- Direction is the normalized XZ wind heading; magnitude is
-- WindSpeed * stage AdvectionScale (windrows get a slightly larger factor).
function StormFoamVfx.windAdvection(windX, windZ, windSpeed, stageName, isWindrow)
	local prof = StormFoamVfx.getWindrowProfile(stageName)
	local speed = clamp(tonumber(windSpeed) or 0, 0, 160)
	local scale = prof.AdvectionScale * (if isWindrow then DEFAULTS.windrowAdvectionScale else 1.0)
	local mag = speed * scale
	local vx, vz = tonumber(windX) or 0, tonumber(windZ) or 0
	local norm = math.sqrt(vx * vx + vz * vz)
	if norm < 1e-6 or mag <= 0 then
		return ZERO
	end
	return Vector3.new((vx / norm) * mag, 0, (vz / norm) * mag)
end

-- ---------------------------------------------------------------------------
-- Typed event consumption + rain-impact helpers (pure, exported for tests)
-- ---------------------------------------------------------------------------
-- Visual response per OceanWaveEvents kind. PatchKind maps to pooled foam
-- patch families: "crest" (may become a windrow), "rock", "impact".
local EVENT_RESPONSES = {
	CrestBreak = { PatchKind = "crest", Length = 14.0, Width = 4.2, Life = 2.2, Opacity = 0.70 },
	RockImpact = { PatchKind = "rock", Length = 11.0, Width = 3.4, Life = 2.4, Opacity = 0.68 },
	WaveSlap = { PatchKind = "impact", Length = 7.0, Width = 3.0, Life = 1.3, Opacity = 0.55 },
	HullImpact = { PatchKind = "impact", Length = 8.0, Width = 3.2, Life = 1.4, Opacity = 0.55 },
	SideWash = { PatchKind = "impact", Length = 7.0, Width = 3.6, Life = 1.5, Opacity = 0.50 },
	BowSplash = { PatchKind = "impact", Length = 8.0, Width = 3.2, Life = 1.4, Opacity = 0.58 },
	CharacterEntry = { PatchKind = "impact", Length = 5.5, Width = 2.6, Life = 1.1, Opacity = 0.62, Ripple = 1.0 },
	SwimStroke = { Ripple = 0.75 },
	RainImpact = { Ripple = 0.35 },
	DebrisSplash = { PatchKind = "impact", Length = 5.0, Width = 2.2, Life = 1.2, Opacity = 0.5, Ripple = 0.6 },
	WaterfallImpact = { PatchKind = "impact", Length = 9.0, Width = 3.4, Life = 1.8, Opacity = 0.6 },
}

local VFX_THROTTLE = {
	cooldown = 0.15,
	rateWindow = 1.0,
	maxPerKind = 5,
	maxActivePerKind = 2,
	activeWindow = 0.6,
	maxPerWindowGlobal = 8,
	kinds = {
		CrestBreak = { cooldown = 0.20, maxPerWindow = 4, activeWindow = 0.8, maxActivePerKind = 2 },
		RockImpact = { cooldown = 0.20, maxPerWindow = 4, activeWindow = 0.8, maxActivePerKind = 2 },
		RainImpact = { cooldown = 0.0, maxPerWindow = 8, activeWindow = 0.2, maxActivePerKind = 2 },
		SwimStroke = { cooldown = 0.20, maxPerWindow = 3, activeWindow = 0.4, maxActivePerKind = 1 },
		CharacterEntry = { cooldown = 0.25, maxPerWindow = 3, activeWindow = 0.5, maxActivePerKind = 1 },
	},
}

local RAIN_RIPPLE_BASE_RATE = 5.5
local RAIN_RIPPLE_MAX_RATE = 14.0

local function hashUnit(n)
	local x = (n * 1103515245 + 12345) % 2147483648
	x = (x * 1103515245 + 12345) % 2147483648
	return (x % 100000) / 100000
end

function StormFoamVfx.getEventResponse(kind)
	if type(kind) ~= "string" then
		return nil
	end
	local src = EVENT_RESPONSES[kind]
	if src == nil then
		return nil
	end
	local copy = {}
	for key, value in pairs(src) do
		copy[key] = value
	end
	return copy
end

function StormFoamVfx.isVisualEventKind(kind)
	return type(kind) == "string" and EVENT_RESPONSES[kind] ~= nil
end

-- Rain-impact spawn rate (impacts/second) from existing env rain attrs.
-- rainIntensity 0..3 (StormWeatherRainIntensity), rainFactor 0..1 (StormRainFactor)
function StormFoamVfx.rainRippleRate(rainIntensity, rainFactor, opts)
	local intensity = tonumber(rainIntensity) or 0
	if intensity ~= intensity or intensity < 0 then
		intensity = 0
	elseif intensity > 3 then
		intensity = 3
	end
	local factor = tonumber(rainFactor) or 0
	if factor ~= factor or factor < 0 then
		factor = 0
	elseif factor > 1 then
		factor = 1
	end
	if intensity <= 0 then
		return 0
	end
	local base = if type(opts) == "table" and tonumber(opts.baseRate) ~= nil then opts.baseRate else RAIN_RIPPLE_BASE_RATE
	local cap = if type(opts) == "table" and tonumber(opts.maxRate) ~= nil then opts.maxRate else RAIN_RIPPLE_MAX_RATE
	local rate = (intensity * 0.62 + factor * 0.38) * base
	if rate < 0 then
		rate = 0
	elseif rate > cap then
		rate = cap
	end
	return rate
end

-- Advance a rain spawn accumulator. Returns newAccumulator, spawnCount where
-- spawnCount is bounded by maxSpawns and leftover accumulation is capped at 1.
function StormFoamVfx.advanceRainAccumulator(accum, rate, dt, maxSpawns)
	local acc = tonumber(accum) or 0
	if acc ~= acc or acc < 0 then
		acc = 0
	end
	local r = tonumber(rate) or 0
	if r ~= r or r < 0 then
		r = 0
	end
	local step = tonumber(dt) or 0
	if step ~= step or step < 0 then
		step = 0
	elseif step > 0.25 then
		step = 0.25
	end
	local capSpawns = math.floor(tonumber(maxSpawns) or 0)
	if capSpawns ~= capSpawns or capSpawns < 0 then
		capSpawns = 0
	end
	acc += r * step
	local spawnCount = math.floor(acc + 1e-9)
	if spawnCount > capSpawns then
		spawnCount = capSpawns
	end
	acc -= spawnCount
	if acc > 1 then
		acc = 1
	elseif acc < 0 then
		acc = 0
	end
	return acc, spawnCount
end

-- Deterministic jittered annulus placement around the camera (XZ).
function StormFoamVfx.rainRipplePlacement(seed, camX, camZ, minRadius, maxRadius)
	local s = tonumber(seed) or 0
	if s ~= s then
		s = 0
	end
	local cx = tonumber(camX) or 0
	local cz = tonumber(camZ) or 0
	if cx ~= cx then cx = 0 end
	if cz ~= cz then cz = 0 end
	local rMin = math.max(tonumber(minRadius) or 5, 0)
	local rMax = math.max(tonumber(maxRadius) or 26, rMin + 1)
	local angle = hashUnit(math.floor(math.abs(s)) + 17) * TWO_PI
	local radial = 0.25 + 0.75 * hashUnit(math.floor(math.abs(s * 1.37)) + 101)
	local radius = rMin + (rMax - rMin) * math.sqrt(radial)
	return cx + math.cos(angle) * radius, cz + math.sin(angle) * radius
end

function StormFoamVfx.computeRippleAlpha(progress, lookOpacityMultiplier, baseOpacity)
	local t = clamp01(tonumber(progress) or 0)
	local look = tonumber(lookOpacityMultiplier) or 1
	if look ~= look then
		look = 1
	end
	local base = tonumber(baseOpacity) or 0.28
	if base ~= base then
		base = 0.28
	end
	local fadeIn = smooth01(math.min(t / 0.16, 1.0))
	local fadeOut = smooth01(math.min((1.0 - t) / 0.55, 1.0))
	return clamp01(base * look * fadeIn * fadeOut)
end

-- Cold off-white / grey-white foam tint (never pure 255 white). Windrows stay
-- slightly cooler/dimmer than crest patches so the ship wake stays dominant.
function StormFoamVfx.computeFoamTint(seedUnit, lookOpacityMultiplier, isWindrow)
	local s = tonumber(seedUnit) or 0
	if s ~= s then
		s = 0
	end
	while s < 0 do
		s += 1
	end
	s = s - math.floor(s)
	local look = tonumber(lookOpacityMultiplier) or 1
	if look ~= look then
		look = 1
	end
	local shade = 0.84 + 0.16 * s
	if isWindrow then
		shade *= 0.94
	end
	local scale = look * shade
	return Color3.fromRGB(
		clamp(math.floor(206 * scale + 0.5), 0, 255),
		clamp(math.floor(218 * scale + 0.5), 0, 255),
		clamp(math.floor(224 * scale + 0.5), 0, 255)
	)
end

local function isFiniteRawNumber(value)
	return type(value) == "number" and value == value and value ~= math.huge and value ~= -math.huge
end

local function isFiniteRawVector(value)
	if typeof(value) == "Vector3" then
		return isFiniteRawNumber(value.X) and isFiniteRawNumber(value.Y) and isFiniteRawNumber(value.Z)
	end
	if type(value) == "table" then
		local x = value.X
		if x == nil then x = value.x end
		local y = value.Y
		if y == nil then y = value.y end
		local z = value.Z
		if z == nil then z = value.z end
		return isFiniteRawNumber(x) and isFiniteRawNumber(y) and isFiniteRawNumber(z)
	end
	return false
end

-- Strict raw-field check (rejects NaN/inf/malformed vectors) before sanitize.
local function validateRawEventFields(raw)
	if type(raw) ~= "table" or type(raw.Kind) ~= "string" then
		return false
	end
	for _, key in ipairs({ "Sequence", "Time", "Energy", "Compression", "Breaking", "Seed" }) do
		local value = raw[key]
		if value ~= nil and not isFiniteRawNumber(value) then
			return false
		end
	end
	for _, key in ipairs({ "Position", "Normal", "WaterVelocity", "SourceVelocity" }) do
		local value = raw[key]
		if value ~= nil and not isFiniteRawVector(value) then
			return false
		end
	end
	local sourceId = raw.SourceId
	if sourceId ~= nil and type(sourceId) ~= "string" and not isFiniteRawNumber(sourceId) then
		return false
	end
	return true
end

local function newBoundedQueue(capacity)
	local cap = math.max(math.floor(tonumber(capacity) or 0), 0)
	local queue = {
		capacity = cap,
		count = 0,
		queued = 0,
		dropped = 0,
		invalid = 0,
		head = 1,
		buf = table.create(cap),
	}
	function queue:push(item)
		if item == nil then
			return false
		end
		if self.capacity <= 0 then
			self.dropped += 1
			return false
		end
		if self.count >= self.capacity then
			self.dropped += 1
			self.buf[self.head] = nil
			self.head = (self.head % self.capacity) + 1
			self.count -= 1
		end
		local index = ((self.head - 1 + self.count) % self.capacity) + 1
		self.buf[index] = item
		self.count += 1
		self.queued += 1
		return true
	end
	function queue:pop()
		if self.count <= 0 then
			return nil
		end
		local item = self.buf[self.head]
		self.buf[self.head] = nil
		self.head = (self.head % self.capacity) + 1
		self.count -= 1
		return item
	end
	function queue:drain(limit, callback)
		local handled = 0
		limit = math.max(math.floor(tonumber(limit) or 0), 0)
		while handled < limit and self.count > 0 do
			local item = self:pop()
			handled += 1
			if type(callback) == "function" then
				callback(item)
			end
		end
		return handled
	end
	function queue:clear()
		for i = 1, self.capacity do
			self.buf[i] = nil
		end
		self.head = 1
		self.count = 0
	end
	return queue
end

-- Resolve sibling OceanWaveEvents (shared folder in Studio) or explicit option.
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
	self.RockFormations = if options.rockFormations ~= nil then options.rockFormations
		elseif self.Config ~= nil and self.Config.RockFormations ~= nil then self.Config.RockFormations
		else {}
	self.WaterSampler = resolveSampler(options, if script ~= nil then script else nil)
	self.OceanEvents = resolveOceanEvents(options, if script ~= nil then script else nil)
	self.RainEnabled = options.rainRipples ~= false
	self.RippleTexture = options.rippleTexture or self.Texture
	self.RainIntensity = 0
	self.RainFactor = 0
	self.RainAccum = 0
	self.RainSpawned = 0
	self.EventQueueCap = math.clamp(math.floor(tonumber(options.eventQueueCap) or 24), 4, 48)
	self._eventQueue = newBoundedQueue(self.EventQueueCap)
	self.EventThrottle = nil
	if self.OceanEvents ~= nil and type(self.OceanEvents.newThrottle) == "function" then
		local okT, throttle = pcall(self.OceanEvents.newThrottle, VFX_THROTTLE)
		if okT and throttle ~= nil then
			self.EventThrottle = throttle
		end
	end
	self._eventStats = { queued = 0, dropped = 0, invalid = 0, processed = 0, spawned = 0, throttled = 0, skipped = 0 }
	self.RainSlots = nil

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
	self.WindDir = Vector3.new(self.WindX, 0, self.WindZ)
	self.TargetWindX, self.TargetWindZ = self.WindX, self.WindZ
	self.WindSmoothTau = DEFAULTS.windSmoothTau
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
	self.RainSlotMax = math.clamp(math.floor(tonumber(options.rainRippleSlots) or (if isMobile then 5 else 8)), 0, 12)
	self.ScanInterval = DEFAULTS.scanInterval
	self.RockScanInterval = DEFAULTS.rockScanInterval
	self.ConformInterval = DEFAULTS.conformInterval
	self.SpawnRate = if isMobile then DEFAULTS.spawnRateMobile else DEFAULTS.spawnRateDesktop
	self.BaseSpawnRate = self.SpawnRate
	self.LookId = "NorthAtlanticV6"
	self.LookOpacityMultiplier = 1.0
	self.LookSpawnMultiplier = 1.0
	self.SpawnBudgetCap = 3.0
	self.SpawnBudget = 1.0
	self.WeatherStage = DEFAULT_STAGE
	self.WindrowChance = WINDROW_STAGES[DEFAULT_STAGE].WindrowChance
	self.AdvectionScale = WINDROW_STAGES[DEFAULT_STAGE].AdvectionScale
	self.WindrowLengthScale = WINDROW_STAGES[DEFAULT_STAGE].LengthScale
	self.WindrowWidthScale = WINDROW_STAGES[DEFAULT_STAGE].WidthScale
	self.FollowGlobalWind = options.followGlobalWind ~= false
	self._stageOverride = if type(options.weatherStage) == "string" then options.weatherStage else nil
	self._envAccum = 0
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
	-- Scan funnel counters (published to PoolDebug as Foam* attributes).
	self.ScanCount = 0
	self.ValidSamples = 0
	self.BirthCandidates = 0
	self.ScoreRejected = 0
	self.SpacingRejected = 0
	self.BudgetRejected = 0
	self._cand = table.create(DEFAULTS.candidateSlots)
	for i = 1, DEFAULTS.candidateSlots do
		self._cand[i] = {
			score = -1,
			x = 0,
			z = 0,
			h = 0,
			normal = Y_AXIS,
			vel = ZERO,
			dist = 0,
			comp = 0,
		}
	end
	self._picked = {}
	self.Rig = nil
	self.Slots = {}
	self.Conn = nil
	self.SampleScratch = {}
	self.OceanScratch = if self.OceanWaves ~= nil and self.OceanWaves.newSampleTable ~= nil then self.OceanWaves.newSampleTable() else nil
	self.TotalAmp = 20
	self.InvH = 1 / 11
	self.FoamMultiplier = 1.0
	self._rngState = 918273
	self:_refreshEnvironment()
	local initLook = options.look
	if initLook == nil then initLook = options.lookId end
	if initLook == nil then initLook = options.lookStyle end
	if initLook ~= nil then
		self:setLookStyle(initLook)
	elseif options.lookOpacityMultiplier ~= nil or options.lookSpawnRateMultiplier ~= nil then
		self:setLookStyle(options.lookOpacityMultiplier, options.lookSpawnRateMultiplier)
	end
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
			-- Deterministic subset of slots render windrow-style patches:
			-- long axis along the wind instead of along the crest line.
			windrow = (i % DEFAULTS.windrowEvery == 0),
			isWindrow = false,
		}
	end

	-- Pooled near-camera rain ripple / impact stamps (built once; never per-frame).
	self.RainSlots = {}
	for i = 1, (self.RainSlotMax or 0) do
		local part = Instance.new("Part")
		part.Name = "RainRipple" .. tostring(i)
		part.Anchored = true
		part.CanCollide = false
		part.CanQuery = false
		part.CanTouch = false
		part.CastShadow = false
		part.Transparency = 1
		part.Size = Vector3.new(2, 0.04, 2)
		part.CFrame = PARK
		part.Material = Enum.Material.SmoothPlastic
		part.TopSurface = Enum.SurfaceType.Smooth
		part.BottomSurface = Enum.SurfaceType.Smooth
		part.Parent = rig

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
		img.Image = self.RippleTexture
		img.ImageColor3 = Color3.fromRGB(210, 222, 228)
		img.ImageTransparency = 1
		img.ScaleType = Enum.ScaleType.Stretch
		img.ResampleMode = Enum.ResamplerMode.Default
		img.Parent = gui

		self.RainSlots[i] = {
			part = part,
			gui = gui,
			img = img,
			active = false,
			age = 0,
			life = 0.5,
			pos = ZERO,
			vel = ZERO,
			normal = Y_AXIS,
			size = 2,
			opacity = 0.28,
			seed = i * 2.17,
			kind = "rain",
			stretchX = 0,
			stretchZ = 1,
		}
	end
end

function StormFoamVfx:_parkRipple(slot)
	slot.active = false
	slot.gui.Enabled = false
	slot.img.ImageTransparency = 1
	slot.part.CFrame = PARK
	slot.pos = ZERO
	slot.vel = ZERO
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

-- Open-ocean gate (sampler region blend); cave/still pool never hosts windrows.
function StormFoamVfx:_openOceanAt(x, z)
	local sampler = self.WaterSampler
	if sampler ~= nil and type(sampler.getRegionBlend) == "function" then
		local ok, alpha = pcall(sampler.getRegionBlend, Vector3.new(x, 0, z))
		if ok and type(alpha) == "number" and alpha == alpha then
			return alpha > 0.5
		end
	end
	return true
end

function StormFoamVfx:_selectSlot(eligibleMode)
	local best, bestAge = nil, -1
	for i = 1, #self.Slots do
		local s = self.Slots[i]
		if (not eligibleMode) or (s.windrow == true) or (eligibleMode == "nonwindrow" and s.windrow ~= true) then
			if not s.active then
				return s
			end
			local frac = s.age / math.max(s.life, 0.01)
			if frac > bestAge then
				bestAge = frac
				best = s
			end
		end
	end
	return best
end

function StormFoamVfx:_spawn(x, z, height, normal, velocity, length, width, life, opacity, score, kind)
	local patchKind = kind or "crest"
	local wantWindrow = false
	if patchKind == "crest" then
		local chance = tonumber(self.WindrowChance) or 0
		-- Calm air cannot lift windrows even when the stage chance is high.
		local windSpeed = tonumber(self.WindSpeed) or 0
		if windSpeed < 6 then
			chance *= math.max(windSpeed, 0) / 6
		end
		if chance > 0 and self:_nextUnit() < chance and self:_openOceanAt(x, z) then
			wantWindrow = true
		end
	end
	-- Select within the preferred subset first (windrow-eligible slots for
	-- windrows, non-windrow slots for crest/rock), then fall back to any slot.
	local best = nil
	if wantWindrow then
		best = self:_selectSlot(true) or self:_selectSlot(false)
	else
		best = self:_selectSlot("nonwindrow") or self:_selectSlot(false)
	end
	if best == nil then
		return false
	end
	local isWindrow = wantWindrow and best.windrow == true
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
	best.isWindrow = isWindrow
	if isWindrow then
		-- Windrow slots render long along the wind axis (rotated in _applyTransform).
		local wl, ww = StormFoamVfx.computeWindrowSize(length, width, self.WeatherStage)
		best.length = wl
		best.width = ww
		best.opacity = clamp01(opacity * DEFAULTS.windrowOpacityScale)
	else
		best.length = length
		best.width = width
		best.opacity = opacity
	end
	best.kind = patchKind
	best.hold = true
	best.seed = self:_nextUnit() * 6.283
	best.img.ImageColor3 = StormFoamVfx.computeFoamTint(self:_nextUnit(), self.LookOpacityMultiplier, isWindrow)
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

-- ===========================================================================
-- Rain-impact ripple pool + typed ocean event consumption
-- ===========================================================================
local function rippleBasis(normal, dx, dz)
	local n = normal
	if n == nil or n.Magnitude < 1.0e-5 then
		n = Y_AXIS
	else
		n = n.Unit
	end
	if n.Y < 0.15 then
		n = Vector3.new(n.X, 0.15, n.Z)
		if n.Magnitude < 1.0e-4 then
			n = Y_AXIS
		else
			n = n.Unit
		end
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

function StormFoamVfx:_applyRippleTransform(slot)
	local progress = clamp01(slot.age / math.max(slot.life, 0.01))
	local side, up, along = rippleBasis(slot.normal, slot.stretchX, slot.stretchZ)
	local scale = slot.size * (0.55 + 0.75 * progress)
	local pos = slot.pos + up * 0.12
	slot.part.CFrame = CFrame.fromMatrix(pos, side, up, along)
	slot.part.Size = Vector3.new(scale * 0.82, 0.04, scale * (1.0 + 0.35 * progress))
	local alpha = StormFoamVfx.computeRippleAlpha(progress, self.LookOpacityMultiplier, slot.opacity)
	if alpha > 0.55 then
		alpha = 0.55
	end
	slot.img.ImageTransparency = 1.0 - alpha
end

function StormFoamVfx:_spawnRipple(x, z, time, size, life, opacity, kind, velOverride, normalOverride, heightOverride)
	local slots = self.RainSlots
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
	local sample = self:_sample(Vector3.new(x, 0, z), time, self.SampleScratch)
	local h = heightOverride or 0
	local n = normalOverride or Y_AXIS
	local vel = velOverride or ZERO
	if sample ~= nil and sample.Valid ~= false then
		h = tonumber(sample.Height) or h
		local sn = sample.Normal
		if sn ~= nil and sn.Magnitude > 1.0e-5 then
			n = sn
		end
		if velOverride == nil and sample.Velocity ~= nil then
			vel = sample.Velocity
		end
	elseif normalOverride == nil and heightOverride == nil then
		return false
	end
	if n.Magnitude < 1.0e-5 then
		n = Y_AXIS
	else
		n = n.Unit
	end
	local dirx, dirz = vel.X, vel.Z
	if dirx * dirx + dirz * dirz < 1.0e-4 then
		dirx, dirz = self.WindX or 0, self.WindZ or 1
	end
	best.active = true
	best.age = 0
	best.life = clamp(life or 0.5, 0.2, 1.4)
	best.pos = Vector3.new(x, h, z)
	best.vel = vel
	best.normal = n
	best.size = clamp(size or 2, 0.6, 6.0)
	best.opacity = clamp01(opacity or 0.28)
	best.kind = kind or "rain"
	best.seed = self:_nextUnit() * 6.283
	best.stretchX, best.stretchZ = dirx, dirz
	best.gui.Enabled = true
	best.img.ImageColor3 = StormFoamVfx.computeFoamTint(self:_nextUnit(), (self.LookOpacityMultiplier or 1) * 0.9, false)
	best.img.ImageTransparency = 1
	self:_applyRippleTransform(best)
	return true
end

function StormFoamVfx:_updateRainRipples(step, camPos, time)
	local slots = self.RainSlots
	if slots == nil or #slots == 0 then
		return
	end
	if self.Enabled and not self.Underwater and self.RainEnabled then
		local rate = StormFoamVfx.rainRippleRate(self.RainIntensity, self.RainFactor)
		if rate > 0 then
			local spawnCount
			self.RainAccum, spawnCount = StormFoamVfx.advanceRainAccumulator(self.RainAccum, rate, step, 2)
			for _ = 1, spawnCount do
				local seed = self:_nextUnit() * 100000
				local px, pz = StormFoamVfx.rainRipplePlacement(seed, camPos.X, camPos.Z, 5, 26)
				local energy = clamp01((self.RainIntensity or 0) / 2.2)
				local size = 1.0 + 1.7 * (0.45 + 0.55 * self:_nextUnit()) * (0.55 + 0.45 * energy)
				local life = 0.34 + 0.30 * self:_nextUnit()
				local opacity = 0.16 + 0.14 * energy
				if self:_spawnRipple(px, pz, time, size, life, opacity, "rain") then
					self.RainSpawned += 1
				end
			end
		end
	else
		self.RainAccum = math.min(self.RainAccum or 0, 1)
	end
	for i = 1, #slots do
		local s = slots[i]
		if s.active then
			s.age += step
			if s.age >= s.life then
				self:_parkRipple(s)
			else
				local v = s.vel
				if v ~= nil and (v.X ~= 0 or v.Z ~= 0) then
					s.pos = Vector3.new(s.pos.X + v.X * step, s.pos.Y, s.pos.Z + v.Z * step)
				end
				self:_applyRippleTransform(s)
			end
		end
	end
end

-- Bounded typed-event sink: validates via OceanWaveEvents.sanitizeEvent and
-- queues up to EventQueueCap (drop oldest). Drained in update() at <=4/frame.
function StormFoamVfx:submitOceanEvent(rawEvent)
	local events = self.OceanEvents
	if events == nil or type(events.sanitizeEvent) ~= "function" or self._eventQueue == nil then
		if self._eventStats ~= nil then
			self._eventStats.invalid += 1
		end
		return false
	end
	if not validateRawEventFields(rawEvent) then
		self._eventStats.invalid += 1
		return false
	end
	local event = events.sanitizeEvent(rawEvent)
	if event == nil or EVENT_RESPONSES[event.Kind] == nil then
		self._eventStats.invalid += 1
		return false
	end
	local droppedBefore = self._eventQueue.dropped
	local queued = self._eventQueue:push(event)
	if self._eventQueue.dropped > droppedBefore then
		self._eventStats.dropped += self._eventQueue.dropped - droppedBefore
	end
	if queued then
		self._eventStats.queued += 1
	end
	return queued
end

StormFoamVfx.consumeOceanEvent = StormFoamVfx.submitOceanEvent
StormFoamVfx.queueOceanEvent = StormFoamVfx.submitOceanEvent

function StormFoamVfx:_handleOceanEvent(event, now)
	if not self.Enabled or self.Underwater then
		return false
	end
	local response = EVENT_RESPONSES[event.Kind]
	if response == nil then
		return false
	end
	local pos = event.Position
	local energy = clamp01(event.Energy)
	local breaking = clamp01(event.Breaking)
	local compression = clamp01(event.Compression)
	local strength = clamp01(0.60 * energy + 0.25 * breaking + 0.15 * compression)
	local waterVel = event.WaterVelocity or ZERO
	local spawned = false
	if response.PatchKind ~= nil then
		local length = response.Length * (0.72 + 0.56 * strength)
		local width = response.Width * (0.80 + 0.40 * strength)
		local life = response.Life * (0.75 + 0.50 * strength)
		local opacity = response.Opacity * (0.72 + 0.38 * strength)
		spawned = self:_spawn(
			pos.X,
			pos.Z,
			pos.Y,
			event.Normal,
			waterVel,
			length,
			width,
			life,
			opacity,
			strength,
			response.PatchKind
		) or spawned
	end
	if response.Ripple ~= nil and response.Ripple > 0 then
		local size = (1.6 + 2.6 * strength) * (0.7 + 0.5 * response.Ripple)
		local life = 0.55 + 0.35 * strength
		local opacity = 0.26 + 0.18 * strength
		local kind = if event.Kind == "RainImpact" then "rain" else "impact"
		local okRipple = self:_spawnRipple(
			pos.X,
			pos.Z,
			now,
			size,
			life,
			opacity,
			kind,
			waterVel,
			event.Normal,
			pos.Y
		)
		spawned = okRipple or spawned
	end
	return spawned
end

function StormFoamVfx:_drainOceanEvents(now)
	local queue = self._eventQueue
	if queue == nil or queue.count <= 0 then
		return 0
	end
	local stats = self._eventStats
	return queue:drain(4, function(event)
		stats.processed += 1
		if self.EventThrottle ~= nil then
			local accepted = self.EventThrottle:accept(event, now)
			if not accepted then
				stats.throttled += 1
				return
			end
		end
		if self:_handleOceanEvent(event, now) then
			stats.spawned += 1
		else
			stats.skipped += 1
		end
	end)
end

function StormFoamVfx:getEventStats()
	local stats = self._eventStats or {}
	return {
		queued = stats.queued or 0,
		dropped = stats.dropped or 0,
		invalid = stats.invalid or 0,
		processed = stats.processed or 0,
		spawned = stats.spawned or 0,
		throttled = stats.throttled or 0,
		skipped = stats.skipped or 0,
		queueSize = if self._eventQueue ~= nil then self._eventQueue.count else 0,
		queueCapacity = if self._eventQueue ~= nil then self._eventQueue.capacity else 0,
		rainIntensity = self.RainIntensity or 0,
		rainFactor = self.RainFactor or 0,
		rainSpawned = self.RainSpawned or 0,
		rippleSlots = if self.RainSlots ~= nil then #self.RainSlots else 0,
	}
end

-- Insert a birth candidate into the deterministic top-N list (reused tables).
function StormFoamVfx:_offerCandidate(candCount, score, x, z, height, normal, velocity, dist, comp)
	local cands = self._cand
	local slots = DEFAULTS.candidateSlots
	local insertAt = nil
	local limit = math.min(candCount, slots)
	for i = 1, limit do
		local c = cands[i]
		if candidateBefore(score, x, z, c.score, c.x, c.z) then
			insertAt = i
			break
		end
	end
	if insertAt == nil then
		if candCount >= slots then
			return candCount
		end
		insertAt = candCount + 1
	end
	local newCount = math.min(candCount + 1, slots)
	for i = newCount, insertAt + 1, -1 do
		local src = cands[i - 1]
		local dst = cands[i]
		dst.score = src.score
		dst.x = src.x
		dst.z = src.z
		dst.h = src.h
		dst.normal = src.normal
		dst.vel = src.vel
		dst.dist = src.dist
		dst.comp = src.comp
	end
	local dst = cands[insertAt]
	dst.score = score
	dst.x = x
	dst.z = z
	dst.h = height
	dst.normal = normal
	dst.vel = velocity
	dst.dist = dist
	dst.comp = comp
	return newCount
end

function StormFoamVfx:_scanCrests(time, camPos)
	local radii = { 22, 34, 48, 66, 88 }
	local angles = 5
	self.ScanIndex += 1
	self.ScanCount += 1
	local scratch = self.SampleScratch
	local candCount = 0
	local validSeen = 0
	local birth = self.BirthScore
	for r = 1, #radii do
		local radius = radii[r]
		for a = 0, angles - 1 do
			local ang = (a + self.ScanIndex * GOLDEN + r * 0.37) * (TWO_PI / angles)
			local x = camPos.X + math.cos(ang) * radius
			local z = camPos.Z + math.sin(ang) * radius
			local s = self:_sample(Vector3.new(x, camPos.Y, z), time, scratch)
			if s.Valid ~= false then
				validSeen += 1
				local score = StormFoamVfx.scoreSample(s, self.WindFactor)
				if score <= birth then
					self.ScoreRejected += 1
				else
					self.BirthCandidates += 1
					candCount = self:_offerCandidate(
						candCount,
						score,
						x,
						z,
						s.Height or 0,
						s.Normal or Y_AXIS,
						s.Velocity or ZERO,
						radius,
						s.Compression or 0
					)
				end
			end
		end
	end
	self.ValidSamples += validSeen
	if candCount == 0 or #self.Slots == 0 then
		return
	end

	-- Pick up to 2 separated top candidates (deterministic ordering above).
	local cands = self._cand
	local picked = self._picked
	picked[1] = nil
	picked[2] = nil
	local pickedCount = 0
	local sepSq = DEFAULTS.candidateSeparation * DEFAULTS.candidateSeparation
	local maxPerScan = DEFAULTS.maxCandidatesPerScan
	for ci = 1, candCount do
		if pickedCount >= maxPerScan then
			break
		end
		local c = cands[ci]
		local spaced = true
		for pi = 1, pickedCount do
			local p = picked[pi]
			local dx = c.x - p.x
			local dz = c.z - p.z
			if dx * dx + dz * dz < sepSq then
				spaced = false
				break
			end
		end
		if not spaced then
			self.SpacingRejected += 1
		else
			local length = clamp(8.0 + c.dist * 0.09, 8.0, 16.0)
			local width = clamp(length * (0.26 + 0.10 * c.comp), 2.2, 5.0)
			-- Irregular variety: elongated 55%, small scattered 25%, broad crest patch 20%.
			local shapeRoll = self:_nextUnit()
			if shapeRoll < 0.25 then
				length *= 0.55
				width *= 0.8
			elseif shapeRoll > 0.80 then
				width *= 1.55
				length *= 1.12
			end
			if self:_nearActive(c.x, c.z, length * 0.55) then
				self.SpacingRejected += 1
			elseif self.SpawnBudget < 1.0 then
				self.BudgetRejected += 1
			else
				local strength = clamp01((c.score - birth) / (1.0 - birth))
				local life = self.MinLife + (self.MaxLife - self.MinLife) * (0.35 + 0.65 * strength)
				local opacity = 0.58 + 0.32 * strength
				if self:_spawn(c.x, c.z, c.h, c.normal, c.vel, length, width, life, opacity, c.score, "crest") then
					pickedCount += 1
					picked[pickedCount] = c
				else
					self.BudgetRejected += 1
					break
				end
			end
		end
	end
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
	local windward = tonumber(f.WindwardOffset) or 0.78
	local x = f.X - self.WindX * radius * windward
	local z = f.Z - self.WindZ * radius * windward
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
	local isWindrow = slot.isWindrow == true
	local holdScore = if isWindrow then self.HoldScore * 0.6 else self.HoldScore
	if score < holdScore then
		-- Lost the crest: shorten remaining life to a longer hold/fade tail so
		-- the patch lingers and dissolves instead of popping out.
		slot.hold = false
		slot.life = math.min(slot.life, slot.age + DEFAULTS.holdTail)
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
	local isWindrow = slot.isWindrow == true
	if isWindrow then
		-- Windrow: long axis (X) along the downwind tangent, narrow across it.
		slot.part.CFrame = CFrame.fromMatrix(pos, back, up, -right)
	else
		slot.part.CFrame = CFrame.fromMatrix(pos, right, up, back)
	end
	local fadeIn = smooth01(math.min(slot.age / 0.30, 1.0))
	local fadeOut = smooth01(math.min((slot.life - slot.age) / DEFAULTS.fadeOut, 1.0))
	local breathe = 0.92 + 0.08 * math.sin(slot.age * 2.4 + slot.seed * 5.3)
	local alpha = StormFoamVfx.computePatchAlpha(
		slot.opacity,
		self.LookOpacityMultiplier,
		fadeIn,
		fadeOut,
		breathe,
		isWindrow
	)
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

function StormFoamVfx:_publishWindDebug()
	pcall(function()
		local dbg = getPoolDebug()
		dbg:SetAttribute("FoamWindTargetDeg", headingDeg(self.TargetWindX, self.TargetWindZ))
		dbg:SetAttribute("FoamWindAppliedDeg", headingDeg(self.WindX, self.WindZ))
	end)
end

function StormFoamVfx:setWindDirection(vector)
	if typeof(vector) ~= "Vector3" then
		return false
	end
	local vx, vz = vector.X, vector.Z
	local mag = math.sqrt(vx * vx + vz * vz)
	if mag < 1e-4 or mag ~= mag then
		return false
	end
	self.TargetWindX, self.TargetWindZ = vx / mag, vz / mag
	self:_publishWindDebug()
	return true
end

function StormFoamVfx:getWindDirection()
	return Vector3.new(self.WindX, 0, self.WindZ)
end

-- Smooth applied heading toward target; returns true when it moved.
function StormFoamVfx:_updateWind(dt)
	local tx, tz = self.TargetWindX, self.TargetWindZ
	if self.WindX == tx and self.WindZ == tz then
		return false
	end
	local alpha = 1 - math.exp(-math.max(dt, 0) / self.WindSmoothTau)
	if alpha <= 0 then
		return false
	end
	local nx, nz = smoothHeading(self.WindX, self.WindZ, tx, tz, alpha)
	self.WindX, self.WindZ = nx, nz
	self.WindDir = Vector3.new(nx, 0, nz)
	return true
end

-- Read live weather stage / wind speed / GlobalWind heading. Throttled from
-- update() (~4 Hz) and called once from new().  Never creates Instances.
function StormFoamVfx:_refreshEnvironment()
	local stageRaw = self._stageOverride
	local speedAttr = nil
	local gw = nil
	local rainIntensityAttr = nil
	local rainFactorAttr = nil
	pcall(function()
		if Workspace ~= nil and type(Workspace.GetAttribute) == "function" then
			if stageRaw == nil then
				stageRaw = Workspace:GetAttribute("StormWeatherStage")
			end
			speedAttr = Workspace:GetAttribute("StormWindSpeed")
			rainIntensityAttr = Workspace:GetAttribute("StormWeatherRainIntensity")
			if rainIntensityAttr == nil then
				rainIntensityAttr = Workspace:GetAttribute("StormRainIntensity")
			end
			rainFactorAttr = Workspace:GetAttribute("StormRainFactor")
			if rainFactorAttr == nil then
				rainFactorAttr = Workspace:GetAttribute("StormRainCycleFactor")
			end
		end
	end)
	if type(rainIntensityAttr) == "number" and rainIntensityAttr == rainIntensityAttr then
		self.RainIntensity = clamp(rainIntensityAttr, 0, 3)
	else
		self.RainIntensity = 0
	end
	if type(rainFactorAttr) == "number" and rainFactorAttr == rainFactorAttr then
		self.RainFactor = clamp01(rainFactorAttr)
	else
		self.RainFactor = clamp01(self.RainIntensity / 1.7)
	end
	pcall(function()
		local g = Workspace.GlobalWind
		if typeof(g) == "Vector3" then
			gw = g
		end
	end)
	local prof = StormFoamVfx.getWindrowProfile(stageRaw)
	self.WeatherStage = prof.Stage
	self.WindrowChance = prof.WindrowChance
	self.AdvectionScale = prof.AdvectionScale
	self.WindrowLengthScale = prof.LengthScale
	self.WindrowWidthScale = prof.WidthScale
	if type(speedAttr) == "number" and speedAttr == speedAttr and speedAttr > 0 then
		self.WindSpeed = clamp(speedAttr, 0, 160)
	elseif gw ~= nil and gw.Magnitude > 0.01 then
		self.WindSpeed = clamp(gw.Magnitude, 0, 160)
	end
	if gw ~= nil and self.FollowGlobalWind ~= false then
		local gx, gz = gw.X, gw.Z
		local mag = math.sqrt(gx * gx + gz * gz)
		if mag > 1e-3 and mag == mag then
			self.TargetWindX, self.TargetWindZ = gx / mag, gz / mag
		end
	end
end

-- Look profile pooled-foam style. Accepts:
--   setLookStyle(opacityMultiplier, spawnRateMultiplier)  numeric
--   setLookStyle("AbyssalGlass" | "WindCombedSteel" | "NorthAtlanticV6")
--   setLookStyle(profileTable)  -- StormOceanLookProfiles profile / custom table
-- Opacity scales pooled patch alpha; spawn rate scales the token-bucket refill.
-- Pool caps and pre-built Instances are untouched.
function StormFoamVfx:setLookStyle(opacityMultiplier, spawnRateMultiplier)
	local style
	if type(opacityMultiplier) == "string" or type(opacityMultiplier) == "table" then
		style = StormFoamVfx.resolveLookStyle(opacityMultiplier)
	else
		local om = tonumber(opacityMultiplier)
		local sm = tonumber(spawnRateMultiplier)
		if om == nil and sm == nil then
			return false
		end
		style = {
			LookId = self.LookId or "NorthAtlanticV6",
			OpacityMultiplier = if om ~= nil then om else (tonumber(self.LookOpacityMultiplier) or 1.0),
			SpawnRateMultiplier = if sm ~= nil then sm else (tonumber(self.LookSpawnMultiplier) or 1.0),
		}
	end
	if style.LookId ~= nil then
		self.LookId = style.LookId
	end
	self.LookOpacityMultiplier = clamp(style.OpacityMultiplier, DEFAULTS.lookOpacityMin, DEFAULTS.lookOpacityMax)
	self.LookSpawnMultiplier = clamp(style.SpawnRateMultiplier, DEFAULTS.lookSpawnMin, DEFAULTS.lookSpawnMax)
	local base = tonumber(self.BaseSpawnRate) or tonumber(self.SpawnRate)
	if base == nil then
		base = if self.Mobile then DEFAULTS.spawnRateMobile else DEFAULTS.spawnRateDesktop
	end
	self.BaseSpawnRate = base
	self.SpawnRate = base * self.LookSpawnMultiplier
	pcall(function()
		local dbg = getPoolDebug()
		dbg:SetAttribute("FoamLookId", self.LookId or "NorthAtlanticV6")
		dbg:SetAttribute("FoamLookOpacityMultiplier", self.LookOpacityMultiplier)
		dbg:SetAttribute("FoamLookSpawnRateMultiplier", self.LookSpawnMultiplier)
	end)
	return true
end

function StormFoamVfx:getLookStyle()
	return {
		LookId = self.LookId or "NorthAtlanticV6",
		OpacityMultiplier = self.LookOpacityMultiplier or 1.0,
		SpawnRateMultiplier = self.LookSpawnMultiplier or 1.0,
		SpawnRate = self.SpawnRate,
		BaseSpawnRate = self.BaseSpawnRate or self.SpawnRate,
	}
end

function StormFoamVfx:setWindSpeed(speed)
	local s = tonumber(speed)
	if s == nil or s ~= s or s < 0 then
		return false
	end
	self.WindSpeed = clamp(s, 0, 160)
	return true
end

function StormFoamVfx:setWeatherStage(stage)
	if stage == nil then
		self._stageOverride = nil
		self:_refreshEnvironment()
		return true
	end
	local prof = StormFoamVfx.getWindrowProfile(stage)
	self._stageOverride = prof.Stage
	self.WeatherStage = prof.Stage
	self.WindrowChance = prof.WindrowChance
	self.AdvectionScale = prof.AdvectionScale
	self.WindrowLengthScale = prof.LengthScale
	self.WindrowWidthScale = prof.WidthScale
	return true
end

function StormFoamVfx:_publishStatsIfDue(dt: number)
	self._statsAccum = (self._statsAccum or 0) + (tonumber(dt) or 0)
	if self._statsAccum < 0.5 then
		return
	end
	self._statsAccum = 0
	pcall(function()
		local dbg = getPoolDebug()
		local active = self:getActiveCount()
		dbg:SetAttribute("FoamPatchesActive", active)
		dbg:SetAttribute("FoamPatchesMax", self.MaxPatches)
		dbg:SetAttribute("FoamTotalSpawned", self.Spawned)
		dbg:SetAttribute("FoamScanCount", self.ScanCount)
		dbg:SetAttribute("FoamValidSamples", self.ValidSamples)
		dbg:SetAttribute("FoamBirthCandidates", self.BirthCandidates)
		dbg:SetAttribute("FoamScoreRejected", self.ScoreRejected)
		dbg:SetAttribute("FoamSpacingRejected", self.SpacingRejected)
		dbg:SetAttribute("FoamBudgetRejected", self.BudgetRejected)
		dbg:SetAttribute("FoamActive", active)
		dbg:SetAttribute("FoamSpawnedTotal", self.Spawned)
		dbg:SetAttribute("FoamWindTargetDeg", headingDeg(self.TargetWindX, self.TargetWindZ))
		dbg:SetAttribute("FoamWindAppliedDeg", headingDeg(self.WindX, self.WindZ))
		dbg:SetAttribute("FoamWeatherStage", self.WeatherStage or DEFAULT_STAGE)
		dbg:SetAttribute("FoamWindSpeed", self.WindSpeed or 0)
		dbg:SetAttribute("FoamWindrowChance", self.WindrowChance or 0)
		dbg:SetAttribute("FoamAdvectionScale", self.AdvectionScale or 0)
		dbg:SetAttribute("FoamLookId", self.LookId or "NorthAtlanticV6")
		dbg:SetAttribute("FoamLookOpacityMultiplier", self.LookOpacityMultiplier or 1.0)
		dbg:SetAttribute("FoamLookSpawnRateMultiplier", self.LookSpawnMultiplier or 1.0)
	end)
end

function StormFoamVfx:update(dt, waveSet, camera)
	if not self.Running then
		return
	end
	self:_publishStatsIfDue(dt)
	local step = clamp(if type(dt) == "number" then dt else 0, 0, 0.1)
	self._envAccum = (self._envAccum or 0) + step
	if self._envAccum >= DEFAULTS.envRefreshInterval then
		self._envAccum = 0
		self:_refreshEnvironment()
	end
	self:_updateWind(step)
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
		if self.RainSlots ~= nil then
			for i = 1, #self.RainSlots do
				if self.RainSlots[i].active then
					self:_parkRipple(self.RainSlots[i])
				end
			end
		end
		if self._eventQueue ~= nil and self._eventQueue.count > 0 then
			self._eventQueue:clear()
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
	local time = Workspace:GetServerTimeNow()
	self.SpawnBudget = math.min(self.SpawnBudget + step * self.SpawnRate, self.SpawnBudgetCap)
	self:_drainOceanEvents(time)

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
	-- Wind advection: WindDir * WindSpeed * stageScale (studs/s), added to
	-- sampled surface velocity.  Windrows drift slightly faster than crests.
	local windSpeed = clamp(tonumber(self.WindSpeed) or 0, 0, 160)
	local stageAdvection = clamp(tonumber(self.AdvectionScale) or 0, 0, 0.5)
	local advCrest = windSpeed * stageAdvection
	local advWindrow = advCrest * DEFAULTS.windrowAdvectionScale
	local windX, windZ = self.WindX, self.WindZ
	for i = 1, #self.Slots do
		local slot = self.Slots[i]
		if slot.active then
			slot.age += step
			if slot.age >= slot.life then
				self:_park(slot)
			else
				-- Drift with sampled surface kinematic velocity + wind advection.
				local advSpeed = if slot.isWindrow == true then advWindrow else advCrest
				local advectX = windX * advSpeed
				local advectZ = windZ * advSpeed
				local p = slot.pos
				local v = slot.vel
				slot.pos = Vector3.new(
					p.X + (v.X + advectX) * step,
					p.Y + v.Y * step,
					p.Z + (v.Z + advectZ) * step
				)
				if conformNow then
					if not self:_conformSlot(slot, time) then
						continue
					end
				end
				self:_applyTransform(slot)
			end
		end
	end
	self:_updateRainRipples(step, camPos, time)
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
		FoamScanCount = self.ScanCount,
		FoamValidSamples = self.ValidSamples,
		FoamBirthCandidates = self.BirthCandidates,
		FoamScoreRejected = self.ScoreRejected,
		FoamSpacingRejected = self.SpacingRejected,
		FoamBudgetRejected = self.BudgetRejected,
		FoamActive = active,
		FoamSpawnedTotal = self.Spawned,
		ScanCount = self.ScanCount,
		ValidSamples = self.ValidSamples,
		BirthCandidates = self.BirthCandidates,
		ScoreRejected = self.ScoreRejected,
		SpacingRejected = self.SpacingRejected,
		BudgetRejected = self.BudgetRejected,
		WindDirection = Vector3.new(self.WindX, 0, self.WindZ),
		TargetWindDeg = headingDeg(self.TargetWindX, self.TargetWindZ),
		WindDeg = headingDeg(self.WindX, self.WindZ),
		WeatherStage = self.WeatherStage or DEFAULT_STAGE,
		WindSpeed = self.WindSpeed or 0,
		WindrowChance = self.WindrowChance or 0,
		AdvectionScale = self.AdvectionScale or 0,
		LookId = self.LookId or "NorthAtlanticV6",
		LookOpacityMultiplier = self.LookOpacityMultiplier or 1.0,
		LookSpawnRateMultiplier = self.LookSpawnMultiplier or 1.0,
		Enabled = self.Enabled,
		Underwater = self.Underwater,
		EventQueue = if self._eventQueue ~= nil then self._eventQueue.count else 0,
		EventsQueued = self._eventStats.queued,
		EventsDropped = self._eventStats.dropped,
		EventsSpawned = self._eventStats.spawned,
		EventsThrottled = self._eventStats.throttled,
		RainIntensity = self.RainIntensity or 0,
		RainRipplesSpawned = self.RainSpawned or 0,
		RainRippleSlots = if self.RainSlots ~= nil then #self.RainSlots else 0,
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
	self.RainSlots = nil
	self._cand = {}
	self._picked = {}
end

return StormFoamVfx
