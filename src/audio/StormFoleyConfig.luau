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

return StormFoleyConfig
