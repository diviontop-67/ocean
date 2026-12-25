--!nonstrict
--[[
StormFoleyConfig - tunables for StormFoley (positional storm foley / one-shots).

StormFoley plays ONLY positional short one-shots, never loops. Continuous beds
(wind_low, wind_high, storm_rumble, rain_far, rain_near, ocean_bed) and delayed
thunder stay in StormAudio / StormLightning*.

Semantic asset keys consumed (all optional; a missing key degrades silently):
  wave_impact_1..3  large wave / whitewater crashes at shore, rocks, player
  rock_impact_1..2  water slamming the windward face of a rock formation
  hull_creak_1..2   boat hull wood groans on slams / deep heel
  rigging_1..2      mast / rope strain on angular acceleration or gust
  wake_slosh_1..2   optional bow-wave / wake slosh while the boat moves
                    (fallback when absent: wave_impact_3, quieter + brighter)
  deck_rain_1..2    optional rain bursts on the deck near the hull
  wind_spray_1..2   optional wind-driven spray surface bursts
                    (fallback when absent: wind_gust, quieter)

Curves are {[studs] = linear gain}: linearly interpolated between keys and
clamped to the outermost key value beyond either end.
]]

local StormFoleyConfig = {
	-- Centralized trigger tick. One RenderStepped connection accumulates dt and
	-- runs the trigger logic ~9 times per second; no per-emitter loops.
	UpdateHz = 9,
	PoolSize = 16,
	Seed = 20261221,

	Attributes = {
		WindSpeed = "StormWindSpeed", -- Workspace attribute written by StormWeather
		WindDir = "StormWindDir", -- Workspace attribute written by StormWeather
		Indoor = "StormIndoorFactor", -- 0..1: LocalPlayer attr, then Workspace attr, then Workspace.Hidden
		Preset = "StormPreset", -- Workspace attr fallback (calm / overcast / storm)
		DebugFolder = "PoolDebug", -- existing folder whose attributes get Foley* QA keys
		HiddenInteriorName = "Hidden", -- optional Workspace model/folder carrying StormIndoorFactor
	},
	Remotes = {
		PresetChanged = "StormOceanPresetChanged",
		BoatSlam = "StormBoatImpact", -- (position, strength 0.4..2.2) from StormOceanServer
	},

	PresetAliases = {
		calm = "calm",
		normal = "normal",
		stormy = "stormy",
		overcast = "normal",
		storm = "stormy",
		dusk = "normal",
	},
	Presets = {
		calm = {
			waveScale = 0.30,
			gain = 0.62,
			cooldownScale = 1.8,
			chance = 0.55,
			maxConcurrent = 4,
			rain = 0.0,
			windGustScale = 0.4,
		},
		normal = {
			waveScale = 0.62,
			gain = 0.82,
			cooldownScale = 1.25,
			chance = 0.80,
			maxConcurrent = 7,
			rain = 0.55,
			windGustScale = 0.85,
		},
		stormy = {
			waveScale = 1.00,
			gain = 1.00,
			cooldownScale = 1.0,
			chance = 1.00,
			maxConcurrent = 10,
			rain = 1.0,
			windGustScale = 1.0,
		},
	},

	Curves = {
		boat = { [4] = 1, [16] = 0.82, [42] = 0.46, [85] = 0.16, [120] = 0 },
		shortMedium = { [6] = 1, [26] = 0.74, [65] = 0.40, [130] = 0.12, [185] = 0 },
		medium = { [10] = 1, [40] = 0.74, [90] = 0.42, [160] = 0.16, [230] = 0 },
		mediumLarge = { [12] = 1, [45] = 0.80, [105] = 0.46, [210] = 0.16, [330] = 0 },
		deck = { [3] = 1, [14] = 0.55, [36] = 0.16, [55] = 0 },
	},

	Categories = {
		waveImpact = {
			keys = { "wave_impact_1", "wave_impact_2", "wave_impact_3" },
			cooldown = 2.6,
			cooldownJitter = 0.9,
			concurrency = 2,
			maxDuration = 10,
			volume = 0.85,
			volumeVar = { 0.82, 1.0 },
			pitchVar = { 0.90, 1.08 },
			curve = "mediumLarge",
			duck = 0.30,
		},
		rockImpact = {
			keys = { "rock_impact_1", "rock_impact_2" },
			cooldown = 1.5,
			cooldownJitter = 0.6,
			concurrency = 2,
			maxDuration = 7,
			volume = 0.80,
			volumeVar = { 0.78, 1.0 },
			pitchVar = { 0.90, 1.08 },
			curve = "shortMedium",
			duck = 0.24,
		},
		hullCreak = {
			keys = { "hull_creak_1", "hull_creak_2" },
			cooldown = 2.2,
			cooldownJitter = 0.8,
			concurrency = 2,
			maxDuration = 9,
			volume = 0.72,
			volumeVar = { 0.80, 1.0 },
			pitchVar = { 0.86, 1.06 },
			curve = "boat",
			duck = 0.22,
		},
		rigging = {
			keys = { "rigging_1", "rigging_2" },
			cooldown = 1.7,
			cooldownJitter = 0.8,
			concurrency = 1,
			maxDuration = 6,
			volume = 0.56,
			volumeVar = { 0.80, 1.0 },
			pitchVar = { 0.90, 1.12 },
			curve = "boat",
			duck = 0.12,
		},
		wake = {
			keys = { "wake_slosh_1", "wake_slosh_2" },
			fallbackKeys = { "wave_impact_3" },
			fallbackGain = 0.42,
			fallbackVolume = 0.40,
			fallbackPitch = 1.16,
			cooldown = 1.1,
			cooldownJitter = 0.6,
			concurrency = 1,
			maxDuration = 6,
			volume = 0.55,
			volumeVar = { 0.78, 1.0 },
			pitchVar = { 0.92, 1.10 },
			curve = "boat",
			duck = 0,
		},
		deckRain = {
			keys = { "deck_rain_1", "deck_rain_2" },
			cooldown = 3.2,
			cooldownJitter = 2.2,
			concurrency = 1,
			maxDuration = 7,
			volume = 0.34,
			volumeVar = { 0.8, 1.0 },
			pitchVar = { 0.94, 1.06 },
			curve = "deck",
			duck = 0,
		},
		gustSpray = {
			keys = { "wind_spray_1", "wind_spray_2" },
			fallbackKeys = { "wind_gust" },
			fallbackGain = 0.45,
			fallbackVolume = 0.55,
			fallbackPitch = 1.04,
			cooldown = 3.0,
			cooldownJitter = 1.2,
			concurrency = 1,
			maxDuration = 7,
			volume = 0.48,
			volumeVar = { 0.80, 1.0 },
			pitchVar = { 0.92, 1.08 },
			curve = "medium",
			duck = 0.16,
		},
	},

	Boat = {
		ModelName = "StormBoat",
		HullName = "Hull",
		AudibleRange = 130, -- stop evaluating boat triggers beyond this listener distance
		DeckRange = 46,
		WakeSpeedMin = 2.5, -- studs/s horizontal before bow/wake slosh
		WakeSpeedFull = 14,
		CreakImpactThreshold = 0.34, -- normalized 0..1 impact score
		CreakHeelTilt = 0.30, -- radians from upright (~17 deg) rising edge
		CreakHeelRelease = 0.18,
		RiggingAccelThreshold = 0.38,
		RiggingGustThreshold = 0.62,
		RiggingRollSpeed = 0.35, -- rad/s
		LinearAccelScale = 55, -- studs/s^2 mapped to 0..1
		LinearAccelDeadzone = 12,
		SlamAccelScale = 55,
		SlamAccelDeadzone = 22,
		SlamRemoteDeadzone = 0.35,
		SlamRemoteScale = 1.85,
		AngularAccelScale = 2.4, -- rad/s^2 mapped to 0..1
		AngularAccelDeadzone = 0.35,
		HullOffset = Vector3.new(0, 0.4, 0),
		MastOffset = Vector3.new(-0.4, 4.8, 0),
		DeckOffset = Vector3.new(0, 1.1, 0),
		BowOffset = Vector3.new(4.6, 0.2, 0),
	},

	Wave = {
		SampleRadius = 5, -- studs for finite-difference slope estimate
		FormationRange = 150,
		ShoreRange = 170,
		WaveCrestBase = 5.0, -- crested wave breaking at a rock face (x preset.waveScale)
		WaveCrestPlayerBase = 6.0, -- crested wave passing the listener
		ShoreCrestBase = 4.0, -- crest at the island windward shore point
		RockCrestBase = 2.4, -- crest slamming a rock face
		WaveSlopeThreshold = 0.24, -- rise/run, computed over SampleRadius
		RockSlopeThreshold = 0.17,
		BreakMultiplier = 1.2, -- rock-face crest must exceed WaveCrestBase * this for waveImpact
		RockBreakSlopeMultiplier = 1.05,
		PlayerSlopeMultiplier = 1.1,
		RearmFraction = 0.55, -- crest must fall below crestMin * this before re-arming
		WindwardOffset = 0.82, -- rock face = center - windDir * Radius * this
		ShoreOffset = 0.95, -- island windward shore point = center - windDir * Radius * this
		DefaultWindDirection = Vector3.new(-0.88, 0, 0.47),
	},

	Wind = {
		-- StormPresets base speeds / gust amplitudes (used to normalize StormWindSpeed to 0..1).
		BaseSpeed = { calm = 10, normal = 20, stormy = 30 },
		GustAmplitude = { calm = 0.12, normal = 0.24, stormy = 0.36 },
		GustOn = 0.78, -- normalized gust rising edge
		GustOff = 0.60,
		SprayRangeMin = 8,
		SprayRangeMax = 18,
		ExternalHold = 1.2, -- seconds notifyGust() stays active
	},

	Indoor = {
		VolumeFactor = 0.45, -- AudioFader target at StormIndoorFactor = 1
		LowGainDb = 0,
		MidGainDb = -7,
		HighGainDb = -24,
		MidRange = NumberRange.new(450, 2600),
		FadeStep = 0.15, -- per 9 Hz tick (~0.7 s full ramp)
		ChanceCut = 0.5, -- local trigger chance multiplier at fully indoors
		-- Underwater camera one-shot shaping (existing OceanCameraUnderwater attr).
		UnderwaterVolumeFactor = 0.72, -- fader target at UnderwaterMix = 1
		UnderwaterLowGainDb = 2,
		UnderwaterMidGainDb = -4,
		UnderwaterHighGainDb = -16,
		UnderwaterFadeRate = 3.5, -- ~0.3 s smooth transition (no hard EQ switch)
	},

	Duck = {
		Hold = 1.6, -- seconds a requested duck holds before decaying
		DecayPerSecond = 0.6,
	},
}

-- Pure ownership policy for boat-centered foley categories.
-- While ShipAudioController is active (Workspace attr ShipAudioActive) it owns
-- hull creak, rigging, wake slosh and server-driven bow/hull wave impacts.
-- StormFoley always owns deck rain (it holds the deck_rain presets/assets) and
-- all environmental rock/shore impacts and wind spray.
function StormFoleyConfig.resolveBoatOwner(category, shipAudioActive)
	if category == "deckRain" then
		return "stormFoley"
	end
	if shipAudioActive == true then
		if category == "hullCreak" or category == "rigging" or category == "wake" or category == "playerWaveImpact" then
			return "shipAudio"
		end
	end
	return "stormFoley"
end

-- ===========================================================================
-- Event-driven ocean surface audio (typed OceanWaveEvents consumer)
-- ===========================================================================
-- StormFoley is the single one-shot consumer for typed water events produced
-- elsewhere (pure producer math in OceanWaveEvents). Event kinds map onto the
-- existing foley categories / semantic asset keys above: no new mixer, no new
-- scheduler connection and no invented asset IDs.
StormFoleyConfig.OceanEvents = {
	QueueCap = 32,
	MaxDrainPerTick = 4,
	DropOldest = true,
	-- Per-kind gating applied in addition to category cooldowns/concurrency.
	Throttle = {
		cooldown = 0.12,
		rateWindow = 1.0,
		maxPerKind = 6,
		maxActivePerKind = 2,
		activeWindow = 0.5,
		maxPerWindowGlobal = 10,
		kinds = {
			CrestBreak = { cooldown = 0.35, maxPerWindow = 5, activeWindow = 0.9, maxActivePerKind = 2 },
			WaveSlap = { cooldown = 0.25, maxPerWindow = 4, activeWindow = 0.6, maxActivePerKind = 2 },
			RockImpact = { cooldown = 0.30, maxPerWindow = 4, activeWindow = 0.7, maxActivePerKind = 2 },
			HullImpact = { cooldown = 0.30, maxPerWindow = 3, activeWindow = 0.6, maxActivePerKind = 1 },
			BowSplash = { cooldown = 0.35, maxPerWindow = 3, activeWindow = 0.6, maxActivePerKind = 1 },
			SternWake = { cooldown = 0.45, maxPerWindow = 3, activeWindow = 0.7, maxActivePerKind = 1 },
			SideWash = { cooldown = 0.35, maxPerWindow = 3, activeWindow = 0.6, maxActivePerKind = 1 },
			RainImpact = { cooldown = 0.0, maxPerWindow = 8, activeWindow = 0.25, maxActivePerKind = 1 },
			CharacterEntry = { cooldown = 0.25, maxPerWindow = 3, activeWindow = 0.4, maxActivePerKind = 1 },
			SwimStroke = { cooldown = 0.30, maxPerWindow = 3, activeWindow = 0.35, maxActivePerKind = 1 },
			WaterfallImpact = { cooldown = 0.40, maxPerWindow = 3, activeWindow = 0.7, maxActivePerKind = 1 },
			DebrisSplash = { cooldown = 0.30, maxPerWindow = 3, activeWindow = 0.5, maxActivePerKind = 1 },
		},
	},
	-- Mapping onto existing StormFoley categories only. Skip entries document
	-- kinds owned by other systems so getStats can report them as skipped.
	Mapping = {
		CrestBreak = { Category = "waveImpact", Gain = 0.95, Pitch = 1.00, EnergyGain = 0.72, BaseGain = 0.38 },
		WaveSlap = { Category = "waveImpact", Gain = 0.86, Pitch = 1.04, EnergyGain = 0.70, BaseGain = 0.34 },
		RockImpact = { Category = "rockImpact", Gain = 0.98, Pitch = 0.96, EnergyGain = 0.74, BaseGain = 0.36 },
		HullImpact = { Category = "hullCreak", Gain = 0.94, Pitch = 0.92, EnergyGain = 0.70, BaseGain = 0.38, Ownership = "hullCreak" },
		BowSplash = { Category = "wake", Gain = 0.88, Pitch = 1.02, EnergyGain = 0.68, BaseGain = 0.32, Ownership = "wake" },
		SternWake = { Category = "wake", Gain = 0.78, Pitch = 1.06, EnergyGain = 0.62, BaseGain = 0.30, Ownership = "wake" },
		SideWash = { Category = "wake", Gain = 0.82, Pitch = 1.00, EnergyGain = 0.66, BaseGain = 0.32, Ownership = "wake" },
		RainImpact = { Category = "deckRain", Gain = 0.34, Pitch = 1.08, EnergyGain = 0.22, BaseGain = 0.26, Rain = true },
		CharacterEntry = { Category = "waveImpact", Gain = 0.56, Pitch = 1.12, EnergyGain = 0.58, BaseGain = 0.22 },
		SwimStroke = { Category = "waveImpact", Gain = 0.28, Pitch = 1.22, EnergyGain = 0.40, BaseGain = 0.16 },
		BubblePlume = { Skip = true, Reason = "bubble-underwater-owner" },
		WaterfallImpact = { Category = "waveImpact", Gain = 0.52, Pitch = 1.08, EnergyGain = 0.60, BaseGain = 0.26 },
		DebrisSplash = { Category = "rockImpact", Gain = 0.46, Pitch = 1.12, EnergyGain = 0.52, BaseGain = 0.20 },
		SurfaceLull = { Skip = true, Reason = "storm-audio-bed-response" },
	},
	-- Quiet diffuse RainImpact ticks accumulated from env rain attrs (existing
	-- StormRainFactor / StormWeatherRainIntensity). Never one tick per drop.
	Rain = {
		Interval = 0.85, -- seconds of intensity=1 rain per quiet tick
		MaxAccumulated = 1.0,
		MaxPulsesPerUpdate = 1,
		MinIntensity = 0.15,
		MinGap = 0.65,
		RadiusMin = 5,
		RadiusMax = 16,
		InteriorCut = 0.8,
	},
	-- Existing environment attrs only: StormIndoorFactor (indoor),
	-- OceanCameraUnderwater (underwater), StormRainFactor /
	-- StormWeatherRainIntensity (rain) and StormWindGustFactor /
	-- StormWindSpeed / SeaState (pressure).
	Environment = {
		IndoorGain = 0.72,
		IndoorPitch = 0.92,
		UnderwaterGain = 0.55,
		UnderwaterPitch = 0.82,
		PressureGainMin = 0.88,
		PressureGainMax = 1.12,
		RainGainMin = 0.35,
		RainGainMax = 1.0,
	},
	Pressure = {
		GustWeight = 0.35,
		WindWeight = 0.35,
		SeaStateWeight = 0.30,
		WindFull = 45,
	},
}

local function eventFiniteNumber(value)
	return type(value) == "number" and value == value and value ~= math.huge and value ~= -math.huge
end

local function eventClamp01(value)
	if not eventFiniteNumber(value) then
		return 0
	end
	if value < 0 then
		return 0
	elseif value > 1 then
		return 1
	end
	return value
end

local function eventClamp(value, lo, hi)
	if not eventFiniteNumber(value) then
		return lo
	end
	if value < lo then
		return lo
	elseif value > hi then
		return hi
	end
	return value
end

local function eventFiniteVector(value)
	if typeof(value) == "Vector3" then
		return eventFiniteNumber(value.X) and eventFiniteNumber(value.Y) and eventFiniteNumber(value.Z)
	end
	if type(value) == "table" then
		local x = value.X
		if x == nil then x = value.x end
		local y = value.Y
		if y == nil then y = value.y end
		local z = value.Z
		if z == nil then z = value.z end
		return eventFiniteNumber(x) and eventFiniteNumber(y) and eventFiniteNumber(z)
	end
	return false
end

-- Strict raw-field validation before OceanWaveEvents.sanitizeEvent: rejects
-- NaN/inf numbers and malformed vectors instead of silently clamping them.
-- Returns ok, reason.
function StormFoleyConfig.validateOceanEventFields(raw)
	if type(raw) ~= "table" then
		return false, "event must be a table"
	end
	if type(raw.Kind) ~= "string" then
		return false, "invalid Kind"
	end
	for _, key in ipairs({ "Sequence", "Time", "Energy", "Compression", "Breaking", "Seed" }) do
		local value = raw[key]
		if value ~= nil and not eventFiniteNumber(value) then
			return false, key .. " must be a finite number"
		end
	end
	for _, key in ipairs({ "Position", "Normal", "WaterVelocity", "SourceVelocity" }) do
		local value = raw[key]
		if value ~= nil and not eventFiniteVector(value) then
			return false, key .. " must be a finite Vector3"
		end
	end
	local sourceId = raw.SourceId
	if sourceId ~= nil and type(sourceId) ~= "string" and not eventFiniteNumber(sourceId) then
		return false, "SourceId must be a string or number"
	end
	return true, nil
end

-- Resolve the event-kind mapping (existing category + mix). Returns nil for
-- unknown kinds; skip entries are tables with Skip = true.
function StormFoleyConfig.resolveOceanEvent(kind)
	if type(kind) ~= "string" then
		return nil
	end
	local mapping = StormFoleyConfig.OceanEvents.Mapping[kind]
	if mapping == nil then
		return nil
	end
	return mapping
end

-- Pure environment gain/pitch shaping for a one-shot. env fields:
-- indoor 0..1, underwater bool|0..1, rain 0..1, pressure 0..1, rainGated bool.
function StormFoleyConfig.computeEnvironmentGain(baseGain, env)
	local gain = eventFiniteNumber(baseGain) and math.max(baseGain, 0) or 0
	local e = if type(env) == "table" then env else {}
	local cfg = StormFoleyConfig.OceanEvents.Environment
	local indoor = eventClamp01(e.indoor or e.indoorFactor or 0)
	local underInput = if e.underwater == true then 1 elseif e.underwater == false or e.underwater == nil then 0 else e.underwater
	local under = eventClamp01(underInput)
	local pressure = eventClamp01(e.pressure or 0)
	local rain = eventClamp01(if e.rain ~= nil then e.rain else (if e.rainExposure ~= nil then e.rainExposure else 1))
	gain *= 1 + (cfg.IndoorGain - 1) * indoor
	gain *= 1 + (cfg.UnderwaterGain - 1) * under
	gain *= cfg.PressureGainMin + (cfg.PressureGainMax - cfg.PressureGainMin) * pressure
	if e.rainGated == true then
		gain *= cfg.RainGainMin + (cfg.RainGainMax - cfg.RainGainMin) * rain
	end
	return eventClamp(gain, 0, 2)
end

function StormFoleyConfig.computeEnvironmentPitch(basePitch, env)
	local pitch = eventFiniteNumber(basePitch) and basePitch or 1
	local e = if type(env) == "table" then env else {}
	local cfg = StormFoleyConfig.OceanEvents.Environment
	local indoor = eventClamp01(e.indoor or e.indoorFactor or 0)
	local underInput = if e.underwater == true then 1 elseif e.underwater == false or e.underwater == nil then 0 else e.underwater
	local under = eventClamp01(underInput)
	pitch *= 1 + (cfg.IndoorPitch - 1) * indoor
	pitch *= 1 + (cfg.UnderwaterPitch - 1) * under
	return eventClamp(pitch, 0.5, 2)
end

-- Gain for a typed ocean event, combining the kind mapping, event energy
-- (Energy/Breaking/Compression) and environment awareness. 0 for skip/unknown.
function StormFoleyConfig.computeEventGain(kind, event, env)
	local mapping = StormFoleyConfig.resolveOceanEvent(kind)
	if mapping == nil or mapping.Skip then
		return 0
	end
	local e = if type(event) == "table" then event else {}
	local energy = eventClamp01(e.Energy)
	local breaking = eventClamp01(e.Breaking)
	local compression = eventClamp01(e.Compression)
	local intensity = 0.60 * energy + 0.25 * breaking + 0.15 * compression
	local gain = (mapping.BaseGain or 0.3) + (mapping.EnergyGain or 0.6) * intensity
	gain *= mapping.Gain or 1
	local envCopy = {
		indoor = if type(env) == "table" then env.indoor else nil,
		underwater = if type(env) == "table" then env.underwater else nil,
		rain = if type(env) == "table" then env.rain else nil,
		pressure = if type(env) == "table" then env.pressure else nil,
		rainGated = mapping.Rain == true,
	}
	return StormFoleyConfig.computeEnvironmentGain(gain, envCopy)
end

function StormFoleyConfig.computeEventPitch(kind, event, env)
	local mapping = StormFoleyConfig.resolveOceanEvent(kind)
	if mapping == nil or mapping.Skip then
		return 1
	end
	local e = if type(event) == "table" then event else {}
	local energy = eventClamp01(e.Energy)
	local pitch = (mapping.Pitch or 1) * (1 - 0.05 * energy)
	return StormFoleyConfig.computeEnvironmentPitch(pitch, env)
end

-- Storm "pressure" (sea-state energy) factor from existing attrs only.
-- inputs: { gustFactor 0..1?, windSpeed studs/s?, seaState string|number? }
function StormFoleyConfig.computePressureFactor(inputs)
	local t = if type(inputs) == "table" then inputs else {}
	local cfg = StormFoleyConfig.OceanEvents.Pressure
	local gust = eventClamp01(if t.gustFactor ~= nil then t.gustFactor else 0.5)
	local windT = eventClamp01((eventFiniteNumber(t.windSpeed) and t.windSpeed or 0) / (cfg.WindFull or 45))
	local seaT = 0.5
	local state = t.seaState
	if type(state) == "number" then
		seaT = eventClamp01(state)
	elseif type(state) == "string" then
		local key = string.lower(state)
		if string.find(key, "calm") ~= nil or string.find(key, "lull") ~= nil then
			seaT = 0.18
		elseif string.find(key, "glass") ~= nil or string.find(key, "light") ~= nil then
			seaT = 0.30
		elseif string.find(key, "normal") ~= nil or string.find(key, "overcast") ~= nil then
			seaT = 0.50
		elseif string.find(key, "build") ~= nil or string.find(key, "squall") ~= nil then
			seaT = 0.78
		elseif string.find(key, "storm") ~= nil or string.find(key, "extreme") ~= nil then
			seaT = 1.0
		end
	end
	return eventClamp(
		(cfg.GustWeight or 0.35) * gust
			+ (cfg.WindWeight or 0.35) * windT
			+ (cfg.SeaStateWeight or 0.30) * seaT,
		0,
		1
	)
end

-- Bounded FIFO event queue (ring buffer, fixed capacity, no allocations after
-- construction). Capacity <= 0 rejects everything. Overflow drops the oldest
-- queued event (DropOldest default true) or the newest when disabled.
function StormFoleyConfig.newOceanEventQueue(opts)
	local options = if type(opts) == "table" then opts else {}
	local capacity = math.floor(eventFiniteNumber(options.capacity) and options.capacity
		or (eventFiniteNumber(options.Capacity) and options.Capacity or 32))
	if capacity < 0 then
		capacity = 0
	end
	local dropOldest = options.dropOldest
	if dropOldest == nil then
		dropOldest = options.DropOldest
	end
	if dropOldest == nil then
		dropOldest = true
	end
	local queue = {
		capacity = capacity,
		count = 0,
		queued = 0,
		dropped = 0,
		processed = 0,
		dropOldest = dropOldest ~= false,
		buf = table.create(capacity),
		head = 1,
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
			if not self.dropOldest then
				return false
			end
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
		self.processed += 1
		return item
	end

	function queue:peek()
		if self.count <= 0 then
			return nil
		end
		return self.buf[self.head]
	end

	function queue:drain(maxCount, callback)
		local limit = math.floor(eventFiniteNumber(maxCount) and maxCount or 0)
		if limit < 0 then
			limit = 0
		end
		local handled = 0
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

	function queue:size()
		return self.count
	end

	return queue
end

-- Quiet rain accumulation: integrates rain intensity over dt and emits at most
-- MaxPulsesPerUpdate ticks per update, with leftover accumulation bounded so a
-- lag spike can never burst the audio mixer.
function StormFoleyConfig.newRainAccumulator(opts)
	local cfg = if type(opts) == "table" then opts else {}
	local interval = tonumber(cfg.interval or cfg.Interval) or 0.85
	if not eventFiniteNumber(interval) or interval <= 0 then
		interval = 0.85
	end
	local maxPulses = math.floor(tonumber(cfg.maxPulsesPerUpdate or cfg.MaxPulsesPerUpdate) or 1)
	if not eventFiniteNumber(maxPulses) or maxPulses < 0 then
		maxPulses = 1
	end
	local maxAccumulated = tonumber(cfg.maxAccumulated or cfg.MaxAccumulated) or 1.0
	if not eventFiniteNumber(maxAccumulated) or maxAccumulated < 0 then
		maxAccumulated = 1.0
	end
	local accumulator = {
		Interval = interval,
		MaxPulsesPerUpdate = maxPulses,
		MaxAccumulated = maxAccumulated,
		Accumulator = 0,
		TotalPulses = 0,
		WeightedRain = 0,
	}

	function accumulator:update(dt, intensity)
		local step = eventFiniteNumber(dt) and dt or 0
		if step < 0 then
			step = 0
		elseif step > 0.5 then
			step = 0.5
		end
		local rain = eventFiniteNumber(intensity) and intensity or 0
		if rain < 0 then
			rain = 0
		elseif rain > 3 then
			rain = 3
		end
		self.WeightedRain += rain * step
		self.Accumulator += step * rain / self.Interval
		local pulses = math.floor(self.Accumulator + 1e-9)
		if pulses > self.MaxPulsesPerUpdate then
			pulses = self.MaxPulsesPerUpdate
		end
		if pulses < 0 then
			pulses = 0
		end
		self.Accumulator -= pulses
		if self.Accumulator > self.MaxAccumulated then
			self.Accumulator = self.MaxAccumulated
		elseif self.Accumulator < 0 then
			self.Accumulator = 0
		end
		self.TotalPulses += pulses
		return pulses
	end

	function accumulator:reset()
		self.Accumulator = 0
		self.TotalPulses = 0
		self.WeightedRain = 0
	end

	return accumulator
end

return StormFoleyConfig
