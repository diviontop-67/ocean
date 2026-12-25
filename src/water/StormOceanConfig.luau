--!strict
--[[
StormOceanConfig - configuration for the intense stylized storm ocean.

Visual target: cold North Atlantic storm ocean — dark blue-black troughs,
desaturated slate-blue wave faces, steel-slate lit shoulders, cold silver
specular highlights, irregular breaking crests and off-white localized foam.
]]

export type LodSpec = {
	name: string,
	cells: number,
	size: number,
	recenterRadius: number,
	updateEvery: number,
	holeCells: number,
	lift: number,
	filterWavelength: number?,
	warpAlpha: number?,
}

-- Weather-stage palette authority (Revision 3 Section 37). The renderer
-- resolves live stage palettes from this shared module through the sibling
-- ReplicatedStorage.OceanShared folder; the fallback below keeps the config
-- self-contained (and Lune-loadable) without duplicating the module tables.
local VisualProfiles = nil
if script ~= nil and script.Parent ~= nil then
	local ok, mod = pcall(function()
		local child = script.Parent:FindFirstChild("StormOceanVisualProfiles")
		if child ~= nil then
			return require(child)
		end
		return nil
	end)
	if ok and type(mod) == "table" then
		VisualProfiles = mod
	end
end

-- Fallback FullStorm row (exact Rev3 Section 37 values) when the module is
-- unavailable (e.g. pure unit tests or a partial sync).
local FallbackFullStormPalette = {
	Band0Dark = Color3.fromRGB(2, 7, 13),
	Band0Light = Color3.fromRGB(5, 14, 24),
	Band1Dark = Color3.fromRGB(12, 27, 40),
	Band1Light = Color3.fromRGB(21, 44, 57),
	Band2Dark = Color3.fromRGB(33, 58, 71),
	Band2Light = Color3.fromRGB(52, 79, 91),
	Band3Dark = Color3.fromRGB(77, 103, 115),
	Band3Light = Color3.fromRGB(149, 169, 178),
	FoamShadow = Color3.fromRGB(91, 106, 115),
	FoamBody = Color3.fromRGB(164, 178, 184),
	FoamBright = Color3.fromRGB(215, 225, 228),
	Specular = Color3.fromRGB(195, 211, 219),
	Fresnel = Color3.fromRGB(82, 111, 131),
}

local BaselineProfile: any = nil
if VisualProfiles ~= nil and type(VisualProfiles.getProfile) == "function" then
	local ok, profile = pcall(VisualProfiles.getProfile, "FullStorm")
	if ok and type(profile) == "table" then
		BaselineProfile = profile
	end
end
local SourcePalette = if BaselineProfile ~= nil and type(BaselineProfile.Palette) == "table"
	then BaselineProfile.Palette
	else FallbackFullStormPalette

local Palette = {
	-- Cold North Atlantic storm palette (FullStorm baseline): near-black navy
	-- troughs, desaturated slate-blue wave faces, steel-slate lit shoulders,
	-- cold silver highlights and off-white/grey foam. No tropical turquoise.
	Band0Dark = SourcePalette.Band0Dark or FallbackFullStormPalette.Band0Dark,
	Band0Light = SourcePalette.Band0Light or FallbackFullStormPalette.Band0Light,
	Band1Dark = SourcePalette.Band1Dark or FallbackFullStormPalette.Band1Dark,
	Band1Light = SourcePalette.Band1Light or FallbackFullStormPalette.Band1Light,
	Band2Dark = SourcePalette.Band2Dark or FallbackFullStormPalette.Band2Dark,
	Band2Light = SourcePalette.Band2Light or FallbackFullStormPalette.Band2Light,
	Band3Dark = SourcePalette.Band3Dark or FallbackFullStormPalette.Band3Dark,
	Band3Light = SourcePalette.Band3Light or FallbackFullStormPalette.Band3Light,
	FoamShadow = SourcePalette.FoamShadow or FallbackFullStormPalette.FoamShadow,
	FoamBody = SourcePalette.FoamBody or FallbackFullStormPalette.FoamBody,
	FoamBright = SourcePalette.FoamBright or FallbackFullStormPalette.FoamBright,
	-- Legacy aliases used by shared utilities.
	FoamWhite = SourcePalette.FoamBright or FallbackFullStormPalette.FoamBright,
	MintPale = Color3.fromRGB(172, 188, 198),
	Specular = SourcePalette.Specular or FallbackFullStormPalette.Specular,
	Fresnel = SourcePalette.Fresnel or FallbackFullStormPalette.Fresnel,
}

local StormHorizonHaze = {
	Start = 360, -- studs from camera where the sea begins blending into storm haze
	End = 980, -- outer grid boundary fully blended (grid half-size 1000)
	Strength = 0.88,
	Color = Color3.fromRGB(56, 70, 86), -- #384656 cold storm horizon haze
}

local RampThresholds = { 0.18, 0.42, 0.68 }
local RampBands = {
	{ Palette.Band0Dark, Palette.Band0Light },
	{ Palette.Band1Dark, Palette.Band1Light },
	{ Palette.Band2Dark, Palette.Band2Light },
	{ Palette.Band3Dark, Palette.Band3Light },
}

-- Single continuous 2,000-stud ocean sheet. Desktop 28 cells / mobile 24 cells
-- is the measured baseline (HANDOFF 2026-12-24: centre neighbour spacing
-- 8.70 studs desktop vs 10.21 mobile; no consistent frame-time penalty vs 24
-- cells; 32/26 untested, so do not raise without a measured A/B). warpAlpha
-- .12/.11 concentrates vertices near the camera/ship while keeping the wide
-- 2,000-stud domain.
local LODs: { LodSpec } = {
	{
		name = "OceanNear",
		cells = 28,
		size = 2000,
		recenterRadius = 30,
		updateEvery = 1,
		holeCells = 0,
		lift = 0.0,
		filterWavelength = 10,
		warpAlpha = 0.12, -- linear weight; remaining weight split 40/60 cubic/quintic
	},
}

local MobileLODs: { LodSpec } = {
	{
		name = "OceanNear",
		cells = 24,
		size = 2000,
		recenterRadius = 30,
		updateEvery = 1,
		holeCells = 0,
		lift = 0.0,
		filterWavelength = 10,
		warpAlpha = 0.11,
	},
}

-- Canonical horizontal wind heading shared with StormWeatherDirector
-- (Workspace.GlobalWind ~= Vector3.new(22, 0, -10)) and StormSkyConfig.WindHeading.
local WIND_HEADING = math.atan2(-10, 22) -- ~= -0.4266 rad (toward +X, -Z)
-- Legacy swell heading (+Z) retained for the older LongSwell/CrossSwell trains.
local SWELL_HEADING = math.pi * 0.5

local StormOceanConfig = {
	Palette = Palette,
	VisualProfiles = VisualProfiles,
	VisualStageDefault = "FullStorm",
	StagePaletteBlendSeconds = 1.0,
	SunDirectionRefreshSeconds = 0.5,
	RampThresholds = RampThresholds,
	RampBands = RampBands,
	LODs = LODs,
	MobileLODs = MobileLODs,

	-- Shared deterministic sea parameters.
	-- All LODs share one snapped XZ origin so LOD holes align exactly (no overlap).
	OriginSnapSize = 50,
	SharedRecenterRadius = 75,
	Seed = 74021,
	HorizonHazeStart = StormHorizonHaze.Start,
	HorizonHazeEnd = StormHorizonHaze.End,
	HorizonHazeStrength = StormHorizonHaze.Strength,
	HorizonHazeColor = StormHorizonHaze.Color,
	WindDirection = WIND_HEADING, -- canonical storm wind heading toward (22, 0, -10): atan2(-10, 22) ~= -0.4266 rad; 0 = +X
	SwellDirection = SWELL_HEADING, -- legacy +Z swell heading for LongSwell/CrossSwell; 0 = +X, pi/2 = +Z
	WindSpeed = 58,
	WaveCount = 10,
	SeaDepth = 1000,
	WavePreset = "stormy",
	SteepnessBudget = 0.68,
	TimeScale = 1.0,
	-- Cave/waterfall still-pool -> ocean transition fallback constants (the
	-- live WaterfallGatePlane Part overrides GatePosition/GateLook when present).
	OceanRegion = {
		GatePosition = Vector3.new(-420, 0, 270),
		GateLook = Vector3.new(0, 0, -1),
		TransitionLength = 20,
		CaveWaterY = 0,
		-- The still-water cave region is a FINITE corridor matching the tunnel
		-- (origin x=-420, portal z=270, length 200). Outside this corridor the
		-- whole ocean is live waves, including behind/around the tunnel +Z side.
		CaveCorridorHalfWidth = 44,
		CaveCorridorOuterHalfWidth = 62,
		CaveCorridorLength = 220,
		-- Ocean triangles intersecting the live cave StillSurface local XZ
		-- rectangle expanded by this margin (studs) are excluded from the mesh.
		CavePoolMargin = 4,
	},
	-- Sea-state system defaults (SeaStateController; WeatherDirector calls it).
	SeaState = {
		DefaultState = "VeryRough",
		PresetStates = { calm = "Moderate", normal = "Rough", stormy = "VeryRough" },
	},
	-- Preset-specific component sets calibrated so the default VeryRough profile
	-- reproduces the playable Storm targetHs=18 baseline (normal 12, calm 7).
	-- SeaStateController layer multipliers (LongSwell/CrossSwell/WindSea/Chop)
	-- then scale the same components without ever resetting phase/direction.
	PresetOverrides = {
		stormy = {
			targetHs = 18,
			timeScale = 1.14,
			maxFoamOpacity = 0.86,
			SuggestedState = "VeryRough",
			ComponentKeys = { "microA", "chopA", "chopB", "windA", "windB", "crossA", "crossB", "longA", "longB", "hugeA" },
			WaveClasses = {
				small = { count = 3, weight = 0.38 },
				medium = { count = 4, weight = 0.30 },
				big = { count = 2, weight = 0.20 },
				huge = { count = 1, weight = 0.12 },
			},
		},
		normal = {
			targetHs = 12,
			timeScale = 1.06,
			maxFoamOpacity = 0.62,
			SuggestedState = "Rough",
			ComponentKeys = { "microA", "chopA", "windA", "windB", "crossA", "crossB", "longA", "longB", "hugeA" },
			WaveClasses = {
				small = { count = 2, weight = 0.42 },
				medium = { count = 4, weight = 0.32 },
				big = { count = 2, weight = 0.19 },
				huge = { count = 1, weight = 0.07 },
			},
		},
		calm = {
			targetHs = 7,
			timeScale = 1.00,
			maxFoamOpacity = 0.42,
			SuggestedState = "Moderate",
			ComponentKeys = { "microA", "chopA", "windA", "windB", "crossA", "crossB", "longA", "longB" },
			WaveClasses = {
				small = { count = 2, weight = 0.46 },
				medium = { count = 4, weight = 0.36 },
				big = { count = 2, weight = 0.18 },
				huge = { count = 0, weight = 0.0 },
			},
		},
	},
	-- Explicit five-layer wave field: 6-10 deliberate components per preset from
	-- one stable component bank (fixed wavelength/direction/phase/key; deep-water
	-- omega = sqrt(g*k) with 1 stud = 0.28 m).  Classes small/medium/big/huge are
	-- preserved as metadata; layers drive sea-state amplitude/steepness scaling.
	Spectrum = {
		TargetHs = 18,
		PeakWavelength = 250,
		SteepnessBudget = 0.68,
		ClassWeights = { small = 0.38, medium = 0.30, big = 0.20, huge = 0.12 },
		LayerProfileKeys = {
			LongSwell = "LongSwell",
			CrossSwell = "CrossSwell",
			WindSea = "WindSea",
			ShortChop = "Chop",
			MicroDetail = "Chop", -- micro detail shares the gentle chop response
		},
		LayerSteepnessShare = {
			LongSwell = 0.40,
			CrossSwell = 0.22,
			WindSea = 0.22,
			ShortChop = 0.13,
			MicroDetail = 0.03,
		},
		LayerSteepnessCap = {
			LongSwell = 0.20,
			CrossSwell = 0.16,
			WindSea = 0.16,
			ShortChop = 0.16,
			MicroDetail = 0.12,
		},
		-- Localized moving Gaussian envelope for the single rare huge long swell.
		Envelope = {
			sigmaAlong = 230,
			sigmaCross = 150,
			wrapLength = 3200,
			groupSpeedScale = 1.0, -- physical deep-water group speed (contract default)
			s0 = 0,
			u0 = 0,
		},
		-- Directions: every component angle = its layer base heading +
		-- DirectionOffsetDeg. WindSea/ShortChop/MicroDetail follow the
		-- canonical GlobalWind heading (22, 0, -10); LongSwell/CrossSwell keep
		-- the legacy +Z swell heading. Long swell stays within +5..+13 deg of
		-- the swell heading; wind sea and short chop stay within +/-14 deg;
		-- the two cross-swell components are deliberately angled -36/+32 deg
		-- with smaller effective layer energy so the sea is not a single train
		-- of parallel ridges while still propagating broadly with the swell.
		LayerBaseHeading = {
			LongSwell = SWELL_HEADING,
			CrossSwell = SWELL_HEADING,
			WindSea = WIND_HEADING,
			ShortChop = WIND_HEADING,
			MicroDetail = WIND_HEADING,
		},
		-- spreadS stays 0 because this bank is explicit (no random sampling).
		-- Stable deliberate component bank.  NominalAmplitude is the reference
		-- amplitude before the VeryRough layer multipliers; StormWaveSet rescales
		-- each preset so the calibrated VeryRough spectrum matches targetHs.
		-- 38.11 liveliness retune (g = 35.0357, T = sqrt(2*pi*lambda/g)):
		--   LongSwell  hugeA 250 (6.70 s) longB 205 (6.06 s) longA 175 (5.60 s)
		--   CrossSwell crossA 120 (4.64 s) crossB 100 (4.23 s)
		--   WindSea    windA 64 (3.39 s) windB 48 (2.93 s)
		--   ShortChop  chopA 26 (2.16 s) chopB 22 (1.99 s)
		--   MicroDetail microA 14 (1.59 s) - tiny amplitude, normal map carries detail
		-- Mid-frequency (cross + wind sea) nominal amplitudes are raised ~10-15%
		-- vs the previous bank so the same calibrated Hs feels more alive without
		-- changing the long-swell dominance or the foldover budget.
		ComponentBank = {
			{ Key = "microA", Layer = "MicroDetail", Class = "small", Wavelength = 14.0, DirectionOffsetDeg = 18, Phase = 0.7, NominalAmplitude = 1.00 },
			{ Key = "chopA", Layer = "ShortChop", Class = "small", Wavelength = 26.0, DirectionOffsetDeg = -14, Phase = 2.1, NominalAmplitude = 3.00 },
			{ Key = "chopB", Layer = "ShortChop", Class = "small", Wavelength = 22.0, DirectionOffsetDeg = 12, Phase = 4.4, NominalAmplitude = 1.90 },
			{ Key = "windA", Layer = "WindSea", Class = "medium", Wavelength = 64.0, DirectionOffsetDeg = -8, Phase = 1.3, NominalAmplitude = 2.00 },
			{ Key = "windB", Layer = "WindSea", Class = "medium", Wavelength = 48.0, DirectionOffsetDeg = 6, Phase = 3.7, NominalAmplitude = 1.45 },
			{ Key = "crossA", Layer = "CrossSwell", Class = "medium", Wavelength = 120.0, DirectionOffsetDeg = -36, Phase = 5.2, NominalAmplitude = 2.85 },
			{ Key = "crossB", Layer = "CrossSwell", Class = "medium", Wavelength = 100.0, DirectionOffsetDeg = 32, Phase = 0.4, NominalAmplitude = 2.50 },
			{ Key = "longA", Layer = "LongSwell", Class = "big", Wavelength = 175.0, DirectionOffsetDeg = 5, Phase = 2.8, NominalAmplitude = 1.75 },
			{ Key = "longB", Layer = "LongSwell", Class = "big", Wavelength = 205.0, DirectionOffsetDeg = 13, Phase = 5.6, NominalAmplitude = 1.45 },
			{ Key = "hugeA", Layer = "LongSwell", Class = "huge", Wavelength = 250.0, DirectionOffsetDeg = -7, Phase = 1.1, NominalAmplitude = 4.30, Envelope = true },
		},
	},
	-- Rocky storm island: shallow bathymetry makes waves shoal/steepen/break and
	-- drives the procedural shoreline foam ring.
	-- Island/rock contact is rendered with local foam quads + spray; the global
	-- wave field is NOT locally bent near obstacles (that created steep
	-- coarse-mesh spikes around rocks).  Rocks still stand in/through the surface.
	IslandShoalEnabled = false,
	Island = {
		Enabled = true,
		X = 30,
		Z = -26,
		Radius = 15,
		Slope = 0.85,
		ShoreDepth = 0.10,
		ShoalTransition = 0.16,
		MaxShoalGain = 1.06,
		ShoalSteepnessBoost = 0.08,
		ShoreFoamWidth = 8.5,
		ShoreFoamLift = 0.72,
	},
	-- Continuous-surface coverage safety net: the dark abyss underlay sits far
	-- below the conservative lowest trough (sum of base amplitudes + rogue amp
	-- + margin) so no flat layer/ground is ever exposed between waves.
	OceanFloorY = -150,
	CoverageSafetyMargin = 28,
	-- Rock formations (shared by server builder, renderer foam, shore spray and
	-- foam quads).  Only the original StormIsland slate-block cluster remains.
	RockFormations = {
		{ Key = "StormIslandMain", X = 30, Z = -26, Radius = 14, PeakHeight = 12, RockCount = 16, Kind = "island", FoamRadius = 20, Spray = true, SprayCount = 3, Seed = 101 },
	},
	-- Shore break / spray points around the island's windward face.
	HeroBreakers = {
		{ X = 18.4, Z = -20.0, Yaw = math.rad(62), Height = 2.4, Width = 7.5, Seed = 3, LipRate = 12 },
		{ X = 23.8, Z = -35.6, Yaw = math.rad(160), Height = 2.1, Width = 6.5, Seed = 8, LipRate = 9 },
		{ X = 38.8, Z = -17.8, Yaw = math.rad(-30), Height = 2.4, Width = 7.0, Seed = 12, LipRate = 14 },
	},
	-- Small storm curl meshes at the breaker points (lip spray + shore spray).
	HeroCurlsEnabled = false, -- curl mesh module available; disabled (flat plate look); shore break uses shoaling foam + spray
	-- Safe minimum wavelength for the sampled wave set.  Must stay at or below
	-- the shortest bank component (microA = 14 studs; next shortest chopB = 22)
	-- so the renderer fast path and OceanWaves slow path include the exact
	-- same components.
	FilterWavelength = 10,

	-- Lighting/specular styling (renderer-side, independent of Lighting service).
	KeyLightDirection = Vector3.new(-0.42, 0.50, -0.76).Unit, -- matches cloud gap (-Z) + sunbreak glow
	SpecularPower = 36,
	SpecularStrength = 0.09,
	SpecularThreshold = 0.78,
	FresnelStrength = 0.10,

	-- Foam: persistent per-vertex foam buffer from Jacobian compression + crest
	-- steepness breaking; decays over ~5 s and trails behind breaking crests.
	FoamSourceThreshold = 0.52,
	FoamSourceFalloff = 0.30,
	FoamRimThreshold = 0.70,
	FoamRimWidth = 0.40,
	FoamNoiseAmount = 0.36,
	FoamDecaySeconds = 5.0,
	MaxFoamOpacity = 0.80,

	-- PBR surface-detail stack on the dynamic Near mesh (SurfaceAppearance template):
	--   ColorMap     = StormOcean_DetailV3 (subtle low-contrast wind-ripple streaks, no foam flecks)
	--   NormalMap    = StormOcean_NormalV6 (restrained elongated ripple RNM normal)
	--   RoughnessMap = StormOcean_RoughnessV6 (mostly rough dielectric water, small wet highlights)
	-- MetalnessMap stays empty (non-metal water).
	-- UVs are world-space and scrolled slowly with elapsed animation time.
	CausticOverlay = {
		Enabled = true,
		TemplateName = "StormWaterAppearance",
		-- UVs are rotated by (aTex - WindDirection) so the detail texture streak
		-- axis maps to the live WindDirection; ScrollU/V are fixed in texture
		-- space (opposite the streak axis) and therefore advect downwind along
		-- WindDirection.
		TilePeriod = 70,
		ScrollU = -0.01663,
		ScrollV = 0.00417,
		-- Water V6 PBR maps: elongated low-strength ripple normal (offline RNM
		-- blend of long + fine ripple sources) and broad/subdued roughness.
		ColorMapAsset = "rbxassetid://103460126307086", -- StormOcean_DetailV3 (kept)
		NormalMapAsset = "rbxassetid://118584742704503", -- StormOcean_NormalV6 (uploaded V6)
		RoughnessMapAsset = "rbxassetid://99490818682928", -- StormOcean_RoughnessV6 (uploaded V6)
	},

	-- Optional defaults for the client lighting tune / debug.
	LightingHint = {
		Brightness = 1.68,
		EnvironmentSpecularScale = 0.50,
		EnvironmentDiffuseScale = 0.28,
		ColorCorrectionBrightness = 0.01,
		ColorCorrectionContrast = 0.16,
		ColorCorrectionSaturation = 0.10,
	},

	Debug = {
		Enabled = true,
		PublishInterval = 0.2,
	},
}

return StormOceanConfig
