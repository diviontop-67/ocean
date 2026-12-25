--!strict
--[[
OceanWaveEvents - pure event schema, energy/breaking scoring, hysteresis and
throttling shared by water VFX, audio and Lune tests. No Roblox services.

EventKinds is the whitelist of accepted water events:
  CrestBreak, WaveSlap, RockImpact, HullImpact, BowSplash, SternWake, SideWash,
  RainImpact, CharacterEntry, SwimStroke, BubblePlume, WaterfallImpact,
  DebrisSplash, SurfaceLull

API:
  EventKinds                         array whitelist with named true entries
  isValidEventKind(kind)             -> boolean
  sanitizeEvent(raw)                 -> normalized event table or nil, reason
  computeEnergy(context)             -> 0..1 impact energy score
  breakerScore(depth, wavelength, waveHeight, compression, crestSlope, opts?)
                                     -> 0..1 Miche steepness + compression + slope
  newGate(opts?) / HysteresisGate(opts?)
                                     -> hysteresis gate with rising-edge triggers
  newThrottle(opts?)                 -> per-key cooldown / per-kind rate & concurrency

sanitizeEvent normalizes exactly these fields:
  Sequence, Time, Kind, Position, Normal, Energy, Compression, Breaking,
  WaterVelocity, SourceVelocity, SourceId, Seed
Numbers are finite-checked; Energy/Compression/Breaking are clamped to 0..1;
Normal is unit length (defaults +Y); positions/velocities default to zero.
Unknown or missing Kind returns nil.

computeEnergy combines:
  impact      = |(SourceVelocity - WaterVelocity) . Normal| / impactScale
  compression = clamp(Compression, 0, 1)
  breaking    = clamp(Breaking or BreakerScore, 0, 1)
  energy      = 0.55 * impact + 0.25 * compression + 0.20 * breaking
clamped to 0..1. impactScale defaults to 20 studs/s.

breakerScore uses the deep-water Miche steepness limit 0.142 * tanh(kh):
  steepRisk = clamp((waveHeight / wavelength) / (0.142 * tanh(kh)), 0, 1)
  slopeRisk = clamp(|crestSlope| / slopeLimit, 0, 1)   (slopeLimit 0.6)
  score = 0.42 * steepRisk + 0.38 * clamp(compression, 0, 1) + 0.20 * slopeRisk
Depth <= 0 makes tanh(kh) zero, so any positive wave height is fully steep in
the shallows. Missing/non-finite depth is treated as deep water.

Hysteresis gate defaults (spec 52.4): birth 0.58, hold 0.40. Default holdTime
is 0 seconds. gate:update(value, dt) returns triggered, active and sets
gate.triggered / gate.active.

Throttle defaults: 0.08 s per-key cooldown, 8 events per kind per 1 s window,
3 active events per kind within 0.35 s, no global cap. Key is
SourceId .. "|" .. Kind unless opts.keyFunction(event) is supplied. Invalid
events are rejected before any state changes.
]]

local OceanWaveEvents = {}

local TWO_PI = 2.0 * math.pi
local EPSILON = 1.0e-9

local EventKinds = {
	"CrestBreak",
	"WaveSlap",
	"RockImpact",
	"HullImpact",
	"BowSplash",
	"SternWake",
	"SideWash",
	"RainImpact",
	"CharacterEntry",
	"SwimStroke",
	"BubblePlume",
	"WaterfallImpact",
	"DebrisSplash",
	"SurfaceLull",
}

local EVENT_KIND_SET: { [string]: boolean } = {}
for _, kind in ipairs(EventKinds) do
	EVENT_KIND_SET[kind] = true
	EventKinds[kind] = true
end

OceanWaveEvents.EventKinds = EventKinds

local BREAKER_WEIGHTS = {
	steepness = 0.42,
	compression = 0.38,
	slope = 0.20,
}

local ENERGY_WEIGHTS = {
	impact = 0.55,
	compression = 0.25,
	breaking = 0.20,
}

local MICHE_STEEPNESS = 0.142
local DEFAULT_SLOPE_LIMIT = 0.6
local DEFAULT_IMPACT_SCALE = 20.0
local DEFAULT_BIRTH_THRESHOLD = 0.58
local DEFAULT_HOLD_THRESHOLD = 0.40

OceanWaveEvents.BREAKER_WEIGHTS = BREAKER_WEIGHTS
OceanWaveEvents.ENERGY_WEIGHTS = ENERGY_WEIGHTS
OceanWaveEvents.MICHE_STEEPNESS = MICHE_STEEPNESS
OceanWaveEvents.DEFAULT_SLOPE_LIMIT = DEFAULT_SLOPE_LIMIT
OceanWaveEvents.DEFAULT_IMPACT_SCALE = DEFAULT_IMPACT_SCALE

local function isFiniteNumber(value: any): boolean
	return type(value) == "number" and value == value and value ~= math.huge and value ~= -math.huge
end

local function finiteNumber(value: any, fallback: number): number
	if isFiniteNumber(value) then
		return value
	end
	return fallback
end

local function clamp(value: number, lower: number, upper: number): number
	if value < lower then
		return lower
	elseif value > upper then
		return upper
	end
	return value
end

local function clamp01(value: number): number
	if not isFiniteNumber(value) then
		return 0.0
	end
	return clamp(value, 0.0, 1.0)
end

local function firstFinite(...: any): number?
	for index = 1, select("#", ...) do
		local value = select(index, ...)
		if isFiniteNumber(value) then
			return value
		end
	end
	return nil
end

local function isFiniteVector3(value: any): boolean
	return typeof(value) == "Vector3"
		and isFiniteNumber(value.X)
		and isFiniteNumber(value.Y)
		and isFiniteNumber(value.Z)
end

local function zeroVector(): Vector3
	return Vector3.new(0, 0, 0)
end

local function upVector(): Vector3
	return Vector3.new(0, 1, 0)
end

local function sanitizeVector(value: any, fallback: Vector3): Vector3
	if isFiniteVector3(value) then
		return value
	end
	if type(value) == "table" then
		local x = rawget(value, "X")
		if x == nil then
			x = rawget(value, "x")
		end
		local y = rawget(value, "Y")
		if y == nil then
			y = rawget(value, "y")
		end
		local z = rawget(value, "Z")
		if z == nil then
			z = rawget(value, "z")
		end
		if isFiniteNumber(x) and isFiniteNumber(y) and isFiniteNumber(z) then
			return Vector3.new(x, y, z)
		end
	end
	return fallback
end

local function sanitizeNormal(value: any): Vector3
	local vector = sanitizeVector(value, upVector())
	local magnitude = vector.Magnitude
	if not isFiniteNumber(magnitude) or magnitude <= EPSILON then
		return upVector()
	end
	local result = vector / magnitude
	if not isFiniteVector3(result) then
		return upVector()
	end
	return result
end

local function sanitizeSourceId(value: any): string
	if type(value) == "string" then
		if #value > 64 then
			return string.sub(value, 1, 64)
		end
		return value
	elseif isFiniteNumber(value) then
		return tostring(value)
	end
	return ""
end

function OceanWaveEvents.isValidEventKind(kind: any): boolean
	return type(kind) == "string" and EVENT_KIND_SET[kind] == true
end

-- Validate + normalize a raw event table. Returns nil plus a short reason when
-- the event is not a table or its Kind is not whitelisted. Never mutates raw.
function OceanWaveEvents.sanitizeEvent(raw: any): (any, string?)
	if type(raw) ~= "table" then
		return nil, "event must be a table"
	end
	local kind = raw.Kind
	if type(kind) ~= "string" or EVENT_KIND_SET[kind] ~= true then
		return nil, "invalid Kind"
	end

	local sequence = finiteNumber(raw.Sequence, 0.0)
	if sequence < 0.0 then
		sequence = 0.0
	elseif sequence > 9.0e15 then
		sequence = 9.0e15
	end
	sequence = math.floor(sequence)

	local time = finiteNumber(raw.Time, 0.0)
	if time < 0.0 then
		time = 0.0
	elseif time > 1.0e12 then
		time = 1.0e12
	end

	local seed = finiteNumber(raw.Seed, 0.0)
	if math.abs(seed) > 9.0e15 then
		seed = 0.0
	end
	seed = math.floor(seed)

	local event = {
		Sequence = sequence,
		Time = time,
		Kind = kind,
		Position = sanitizeVector(raw.Position, zeroVector()),
		Normal = sanitizeNormal(raw.Normal),
		Energy = clamp01(finiteNumber(raw.Energy, 0.0)),
		Compression = clamp01(finiteNumber(raw.Compression, 0.0)),
		Breaking = clamp01(finiteNumber(raw.Breaking, 0.0)),
		WaterVelocity = sanitizeVector(raw.WaterVelocity, zeroVector()),
		SourceVelocity = sanitizeVector(raw.SourceVelocity, zeroVector()),
		SourceId = sanitizeSourceId(raw.SourceId),
		Seed = seed,
	}
	return event, nil
end

-- Impact energy in 0..1 from relative normal impact speed, compression and
-- breaker score. Context may be a sanitized event or any table with
-- WaterVelocity, SourceVelocity, Normal, Compression, Breaking/BreakerScore,
-- and optional ImpactSpeedScale.
function OceanWaveEvents.computeEnergy(context: any): number
	if type(context) ~= "table" then
		return 0.0
	end

	local normal = sanitizeNormal(context.Normal)
	local waterVelocity = sanitizeVector(
		if context.WaterVelocity ~= nil then context.WaterVelocity else context.WaterVel,
		zeroVector()
	)
	local sourceVelocity = sanitizeVector(
		if context.SourceVelocity ~= nil then context.SourceVelocity else context.SourceVel,
		zeroVector()
	)
	if sourceVelocity.Magnitude <= EPSILON and isFiniteVector3(context.Velocity) then
		sourceVelocity = context.Velocity
	end
	local relativeVelocity = sourceVelocity - waterVelocity
	if isFiniteVector3(context.RelativeVelocity) then
		relativeVelocity = context.RelativeVelocity
	end

	local impactSpeed = math.abs(relativeVelocity:Dot(normal))
	local explicitImpact = firstFinite(context.ImpactSpeed)
	if explicitImpact ~= nil then
		impactSpeed = math.abs(explicitImpact)
	end
	if not isFiniteNumber(impactSpeed) then
		impactSpeed = 0.0
	end

	local impactScale = firstFinite(
		context.ImpactSpeedScale,
		context.ReferenceSpeed,
		context.ImpactReferenceSpeed,
		DEFAULT_IMPACT_SCALE
	)
	if impactScale == nil or impactScale <= EPSILON then
		impactScale = DEFAULT_IMPACT_SCALE
	end

	local compression = clamp01(finiteNumber(context.Compression, 0.0))
	local breakingValue = firstFinite(
		context.BreakerScore,
		context.Breaking,
		context.BreakScore,
		context.BreakingScore
	)
	local breaking = clamp01(if breakingValue ~= nil then breakingValue else 0.0)

	local impact = clamp01(impactSpeed / impactScale)
	local energy = impact * ENERGY_WEIGHTS.impact
		+ compression * ENERGY_WEIGHTS.compression
		+ breaking * ENERGY_WEIGHTS.breaking
	if not isFiniteNumber(energy) then
		return 0.0
	end
	return clamp01(energy)
end

-- Breaking risk in 0..1 from Miche deep-water steepness, compression and
-- crest slope. Options:
--   deepSteepness / micheLimit / micheSteepness  default 0.142
--   slopeLimit / slopeThreshold / maxSlope       default 0.6
--   onset / onsetFraction                        default 0 (risk starts at 0)
function OceanWaveEvents.breakerScore(
	depth: number?,
	wavelength: number?,
	waveHeight: number?,
	compression: number?,
	crestSlope: number?,
	opts: any?
): number
	if type(opts) ~= "table" then
		opts = nil
	end
	local deepSteepness = firstFinite(
		opts and opts.deepSteepness,
		opts and opts.micheLimit,
		opts and opts.micheSteepness,
		MICHE_STEEPNESS
	)
	if deepSteepness == nil or deepSteepness <= EPSILON then
		deepSteepness = MICHE_STEEPNESS
	end
	local slopeLimit = firstFinite(
		opts and opts.slopeLimit,
		opts and opts.slopeThreshold,
		opts and opts.slopeReference,
		opts and opts.maxSlope,
		DEFAULT_SLOPE_LIMIT
	)
	if slopeLimit == nil or slopeLimit <= EPSILON then
		slopeLimit = DEFAULT_SLOPE_LIMIT
	end
	local onset = firstFinite(opts and opts.onset, opts and opts.onsetFraction, 0.0)
	if onset == nil then
		onset = 0.0
	end
	onset = clamp(onset, 0.0, 0.99)

	local compressionRisk = clamp01(finiteNumber(compression, 0.0))
	local slopeRisk = clamp01(math.abs(finiteNumber(crestSlope, 0.0)) / slopeLimit)

	local steepRisk = 0.0
	local wavelengthValue = finiteNumber(wavelength, 0.0)
	local heightValue = math.max(finiteNumber(waveHeight, 0.0), 0.0)
	if wavelengthValue > 0.0 then
		local k = TWO_PI / wavelengthValue
		local limitFactor = 1.0
		if depth ~= nil then
			if isFiniteNumber(depth) then
				if depth <= 0.0 then
					limitFactor = 0.0
				else
					local kh = k * depth
					limitFactor = if kh >= 20.0 then 1.0 else math.tanh(kh)
				end
			elseif depth == math.huge then
				limitFactor = 1.0
			else
				-- NaN depth -> deep-water fallback.
				limitFactor = 1.0
			end
		end

		local limit = deepSteepness * limitFactor
		local steepness = heightValue / wavelengthValue
		if limit > EPSILON then
			local ratio = steepness / limit
			if onset > 0.0 then
				steepRisk = clamp01((ratio - onset) / (1.0 - onset))
			else
				steepRisk = clamp01(ratio)
			end
		elseif steepness > 0.0 then
			steepRisk = 1.0
		end
	end

	local score = steepRisk * BREAKER_WEIGHTS.steepness
		+ compressionRisk * BREAKER_WEIGHTS.compression
		+ slopeRisk * BREAKER_WEIGHTS.slope
	if not isFiniteNumber(score) then
		return 0.0
	end
	return clamp01(score)
end

-- Hysteresis gate with a rising-edge trigger. Defaults follow spec 52.4:
-- birth >= 0.58, hold while >= 0.40. Optional holdTime keeps the gate active
-- for a minimum duration after birth even if the input collapses.
local function newGate(opts: any?)
	local options = if type(opts) == "table" then opts else {}
	local birth = firstFinite(
		options.birthThreshold,
		options.birth,
		options.onThreshold,
		options.enterThreshold,
		options.riseThreshold,
		DEFAULT_BIRTH_THRESHOLD
	)
	if birth == nil then
		birth = DEFAULT_BIRTH_THRESHOLD
	end
	local hold = firstFinite(
		options.holdThreshold,
		options.hold,
		options.offThreshold,
		options.releaseThreshold,
		options.exitThreshold,
		DEFAULT_HOLD_THRESHOLD
	)
	if hold == nil then
		hold = DEFAULT_HOLD_THRESHOLD
	end
	if hold > birth then
		hold = birth
	end
	local holdTime = firstFinite(
		options.holdTime,
		options.minHoldTime,
		options.holdDuration,
		0.0
	)
	if holdTime == nil or holdTime < 0.0 then
		holdTime = 0.0
	end

	local gate = {
		active = false,
		triggered = false,
		lastValue = 0.0,
		holdRemaining = 0.0,
		updates = 0,
		birthThreshold = birth,
		holdThreshold = hold,
		holdTime = holdTime,
	}

	-- Returns: triggered (rising-edge boolean), active (boolean)
	function gate:update(value: number, dt: number?): (boolean, boolean)
		if not isFiniteNumber(value) then
			self.triggered = false
			return false, self.active
		end
		local step = finiteNumber(dt, 0.0)
		if step < 0.0 then
			step = 0.0
		end
		self.lastValue = value
		self.updates += 1

		if not self.active then
			if value >= self.birthThreshold then
				self.active = true
				self.triggered = true
				self.holdRemaining = self.holdTime
			else
				self.triggered = false
			end
		else
			self.triggered = false
			if self.holdRemaining > 0.0 then
				self.holdRemaining = math.max(self.holdRemaining - step, 0.0)
			end
			if value < self.holdThreshold and self.holdRemaining <= 0.0 then
				self.active = false
			end
		end
		return self.triggered, self.active
	end

	gate.step = gate.update
	gate.sample = gate.update

	function gate:reset()
		self.active = false
		self.triggered = false
		self.lastValue = 0.0
		self.holdRemaining = 0.0
	end

	function gate:isActive(): boolean
		return self.active
	end

	return gate
end

OceanWaveEvents.newGate = newGate
OceanWaveEvents.HysteresisGate = newGate

-- Prune timestamps older than or equal to cutoff in-place. Window is
-- (now - window, now]; a timestamp exactly window old has expired.
local function pruneTimes(list: { number }, cutoff: number)
	local write = 1
	for read = 1, #list do
		local timestamp = list[read]
		if timestamp > cutoff then
			if write ~= read then
				list[write] = timestamp
			end
			write += 1
		end
	end
	for index = write, #list do
		list[index] = nil
	end
end

-- Stateful event throttle. Methods:
--   throttle:accept(event, now?)     -> boolean, sanitizedEvent?
--   throttle:tryAccept(event, now?)  -> accepted, sanitizedEvent?, reason?
--   throttle:allow(event, now?)      alias of accept
--   throttle:reset()                 clears all state/counters
-- Invalid events return false, nil, reason without touching cooldown/rate state.
local function newThrottle(opts: any?)
	local options = if type(opts) == "table" then opts else {}

	local defaultCooldown = firstFinite(
		if type(options.cooldown) == "number" then options.cooldown else nil,
		options.keyCooldown,
		options.cooldownSeconds,
		0.08
	)
	if defaultCooldown == nil or defaultCooldown < 0.0 then
		defaultCooldown = 0.0
	end

	local defaultRateWindow = firstFinite(options.rateWindow, options.window, options.ratePeriod, 1.0)
	if defaultRateWindow == nil or defaultRateWindow <= 0.0 then
		defaultRateWindow = 0.001
	end
	local defaultMaxPerKind = firstFinite(
		options.maxPerKind,
		options.maxPerWindow,
		options.maxPerWindowPerKind,
		options.ratePerKind,
		options.perKindRate,
		8.0
	)
	if defaultMaxPerKind == nil or defaultMaxPerKind < 0.0 then
		defaultMaxPerKind = 0.0
	end

	local defaultMaxActivePerKind = firstFinite(
		options.maxActivePerKind,
		options.maxConcurrentPerKind,
		options.maxActiveByKind,
		options.concurrencyPerKind,
		3.0
	)
	if defaultMaxActivePerKind == nil or defaultMaxActivePerKind < 0.0 then
		defaultMaxActivePerKind = 0.0
	end

	local maxActiveTotal = firstFinite(
		options.maxActive,
		options.maxConcurrent,
		options.maxConcurrentTotal
	)
	if maxActiveTotal ~= nil and maxActiveTotal < 0.0 then
		maxActiveTotal = 0.0
	end

	local defaultActiveWindow = firstFinite(
		options.activeWindow,
		options.duration,
		options.eventDuration,
		options.concurrencyWindow,
		0.35
	)
	if defaultActiveWindow == nil or defaultActiveWindow < 0.0 then
		defaultActiveWindow = 0.0
	end

	local defaultMaxPerKey = firstFinite(
		options.maxPerKey,
		options.maxPerKeyPerWindow,
		options.keyRate,
		options.maxPerSource
	)
	if defaultMaxPerKey ~= nil and defaultMaxPerKey < 0.0 then
		defaultMaxPerKey = 0.0
	end
	local defaultKeyWindow = firstFinite(options.keyWindow, options.perKeyWindow, defaultRateWindow)
	if defaultKeyWindow == nil or defaultKeyWindow <= 0.0 then
		defaultKeyWindow = defaultRateWindow
	end

	local maxPerWindowGlobal = firstFinite(
		options.maxPerWindowGlobal,
		options.maxTotalPerWindow,
		options.globalMaxPerWindow
	)
	if maxPerWindowGlobal ~= nil and maxPerWindowGlobal < 0.0 then
		maxPerWindowGlobal = 0.0
	end

	local kindLimits = options.kinds
	if type(kindLimits) ~= "table" then
		kindLimits = options.kindLimits
	end
	if type(kindLimits) ~= "table" then
		kindLimits = options.byKind
	end
	local cooldownByKind = options.cooldownByKind
	if type(cooldownByKind) ~= "table" and type(options.cooldown) == "table" then
		cooldownByKind = options.cooldown
	end
	local cooldownByKey = options.cooldownByKey
	if type(cooldownByKey) ~= "table" then
		cooldownByKey = nil
	end
	local rateByKind = options.rateByKind
	if type(rateByKind) ~= "table" then
		rateByKind = nil
	end
	local maxPerKindByKind = options.maxPerKindByKind
	if type(maxPerKindByKind) ~= "table" then
		maxPerKindByKind = nil
	end
	local maxActiveByKind = options.maxActiveByKind
	if type(maxActiveByKind) ~= "table" then
		maxActiveByKind = nil
	end
	local keyFunction = options.keyFunction
	if type(keyFunction) ~= "function" then
		keyFunction = options.keyFn
	end
	if type(keyFunction) ~= "function" then
		keyFunction = nil
	end

	local keyLast: { [any]: number } = {}
	local keyTimes: { [any]: { number } } = {}
	local kindTimes: { [string]: { number } } = {}
	local kindActive: { [string]: { number } } = {}
	local allTimes: { number } = {}
	local allActive: { number } = {}

	local throttle = {
		accepted = 0,
		rejected = 0,
		invalid = 0,
		lastReason = nil :: string?,
	}

	function throttle:tryAccept(rawEvent: any, now: number?): (boolean, any, string?)
		local event, reason = OceanWaveEvents.sanitizeEvent(rawEvent)
		if event == nil then
			self.invalid += 1
			self.rejected += 1
			self.lastReason = reason or "invalid event"
			return false, nil, self.lastReason
		end

		local timestamp = firstFinite(now, event.Time, 0.0)
		if timestamp == nil or timestamp < 0.0 then
			timestamp = 0.0
		end

		local kind = event.Kind
		local kindConfig = if type(kindLimits) == "table" and type(kindLimits[kind]) == "table"
			then kindLimits[kind]
			else nil

		local key: any
		if keyFunction ~= nil then
			local ok, result = pcall(keyFunction, event)
			if ok and (type(result) == "string" or isFiniteNumber(result)) then
				key = result
			else
				key = event.SourceId .. "|" .. kind
			end
		else
			key = event.SourceId .. "|" .. kind
		end

		local cooldown = firstFinite(
			if type(kindConfig) == "table" then kindConfig.cooldown else nil,
			if type(cooldownByKey) == "table" then cooldownByKey[key] else nil,
			if type(cooldownByKind) == "table" then cooldownByKind[kind] else nil,
			defaultCooldown
		)
		if cooldown == nil or cooldown < 0.0 then
			cooldown = 0.0
		end

		local rateWindow = firstFinite(
			if type(kindConfig) == "table" then kindConfig.rateWindow else nil,
			if type(kindConfig) == "table" then kindConfig.window else nil,
			defaultRateWindow
		)
		if rateWindow == nil or rateWindow <= 0.0 then
			rateWindow = defaultRateWindow
		end
		local maxPerKind = firstFinite(
			if type(kindConfig) == "table" then kindConfig.maxPerWindow else nil,
			if type(kindConfig) == "table" then kindConfig.maxPerKind else nil,
			if type(kindConfig) == "table" then kindConfig.rate else nil,
			if type(rateByKind) == "table" then rateByKind[kind] else nil,
			if type(maxPerKindByKind) == "table" then maxPerKindByKind[kind] else nil,
			defaultMaxPerKind
		)
		if maxPerKind == nil or maxPerKind < 0.0 then
			maxPerKind = 0.0
		end

		local activeWindow = firstFinite(
			if type(kindConfig) == "table" then kindConfig.activeWindow else nil,
			if type(kindConfig) == "table" then kindConfig.duration else nil,
			defaultActiveWindow
		)
		if activeWindow == nil or activeWindow < 0.0 then
			activeWindow = 0.0
		end
		local maxActivePerKind = firstFinite(
			if type(kindConfig) == "table" then kindConfig.maxActive else nil,
			if type(kindConfig) == "table" then kindConfig.maxActivePerKind else nil,
			if type(kindConfig) == "table" then kindConfig.maxConcurrent else nil,
			if type(maxActiveByKind) == "table" then maxActiveByKind[kind] else nil,
			defaultMaxActivePerKind
		)
		if maxActivePerKind == nil or maxActivePerKind < 0.0 then
			maxActivePerKind = 0.0
		end

		local keyRateWindow = firstFinite(
			if type(kindConfig) == "table" then kindConfig.keyWindow else nil,
			options.keyWindow,
			options.perKeyWindow,
			defaultKeyWindow
		)
		if keyRateWindow == nil or keyRateWindow <= 0.0 then
			keyRateWindow = defaultKeyWindow
		end
		local maxPerKey = firstFinite(
			if type(kindConfig) == "table" then kindConfig.maxPerKey else nil,
			defaultMaxPerKey
		)

		-- Prune expired timestamps before any cap check. The tiny tolerance makes
		-- exact boundary timestamps (e.g. 1.2 - 1.0) expire deterministically.
		local oldEnough = 1.0e-9
		local kindTimeList = kindTimes[kind]
		if kindTimeList ~= nil then
			pruneTimes(kindTimeList, timestamp - rateWindow + oldEnough)
		end
		local kindActiveList = kindActive[kind]
		if kindActiveList ~= nil then
			pruneTimes(kindActiveList, timestamp - activeWindow + oldEnough)
		end
		pruneTimes(allTimes, timestamp - rateWindow + oldEnough)
		pruneTimes(allActive, timestamp - activeWindow + oldEnough)

		local keyTimeList = if keyTimes[key] ~= nil then keyTimes[key] else nil
		if keyTimeList ~= nil then
			pruneTimes(keyTimeList, timestamp - keyRateWindow + oldEnough)
		end

		local function reject(reasonCode: string): (boolean, any, string?)
			self.rejected += 1
			self.lastReason = reasonCode
			return false, nil, reasonCode
		end

		local last = keyLast[key]
		if last ~= nil and cooldown > 0.0 and timestamp - last < cooldown - 1.0e-9 then
			return reject("key_cooldown")
		end
		if maxPerKey ~= nil and keyTimeList ~= nil and #keyTimeList >= maxPerKey then
			return reject("key_rate")
		end
		local kindTimeCount = if kindTimeList ~= nil then #kindTimeList else 0
		if kindTimeCount >= maxPerKind then
			return reject("kind_rate")
		end
		if maxPerWindowGlobal ~= nil and #allTimes >= maxPerWindowGlobal then
			return reject("global_rate")
		end
		local kindActiveCount = if kindActiveList ~= nil then #kindActiveList else 0
		if kindActiveCount >= maxActivePerKind then
			return reject("kind_concurrency")
		end
		if maxActiveTotal ~= nil and #allActive >= maxActiveTotal then
			return reject("global_concurrency")
		end

		-- Accept: record timestamps in all relevant windows.
		keyLast[key] = timestamp
		if keyTimeList == nil then
			keyTimeList = {}
			keyTimes[key] = keyTimeList
		end
		keyTimeList[#keyTimeList + 1] = timestamp

		if kindTimeList == nil then
			kindTimeList = {}
			kindTimes[kind] = kindTimeList
		end
		kindTimeList[#kindTimeList + 1] = timestamp

		if kindActiveList == nil then
			kindActiveList = {}
			kindActive[kind] = kindActiveList
		end
		kindActiveList[#kindActiveList + 1] = timestamp

		allTimes[#allTimes + 1] = timestamp
		allActive[#allActive + 1] = timestamp

		self.accepted += 1
		self.lastReason = nil
		return true, event, nil
	end

	function throttle:accept(rawEvent: any, now: number?): (boolean, any)
		local ok, event = self:tryAccept(rawEvent, now)
		return ok, event
	end

	throttle.allow = throttle.accept
	throttle.shouldAccept = throttle.accept

	function throttle:reset()
		keyLast = {}
		keyTimes = {}
		kindTimes = {}
		kindActive = {}
		allTimes = {}
		allActive = {}
		self.accepted = 0
		self.rejected = 0
		self.invalid = 0
		self.lastReason = nil
	end

	return throttle
end

OceanWaveEvents.newThrottle = newThrottle

return OceanWaveEvents
