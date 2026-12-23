--!strict
--[[
OceanConfig - shared art direction, palette, LOD specs, presets and lighting
for the stylized Valorant-like Roblox ocean.

Palette tokens match ART_BIBLE.md section 2 (sampled from water_references).
Only documented palette tokens or lerps between adjacent tokens belong here.
]]

export type Palette = {
	LightCyan: Color3,
	SkyCyan: Color3,
	MidBlue: Color3,
	DeepBlue: Color3,
	DeepBlueShade: Color3,
	DeepestNavy: Color3,
	AbyssNavy: Color3,
	NavyOutline: Color3,
	ShallowTealLight: Color3,
	ShallowTeal: Color3,
	ShallowTealDeep: Color3,
	CausticBaseBlue: Color3,
	CausticMidTeal: Color3,
	CausticLightTeal: Color3,
	Mint: Color3,
	MintHalo: Color3,
	MintPale: Color3,
	CausticWhite: Color3,
	FoamWhite: Color3,
	FoamCore: Color3,
	GlowCyan: Color3,
	LimeLift: Color3,
	SkyCyan: Color3,
	SunsetCream: Color3,
	SunsetGold: Color3,
	SunsetPeach: Color3,
	SunsetGlow: Color3,
}

local Palette: Palette = {
	-- Deep / open-water set (sRGB).
	LightCyan = Color3.fromRGB(143, 211, 255), -- #8FD3FF
	SkyCyan = Color3.fromRGB(110, 208, 248), -- #6ED0F8
	MidBlue = Color3.fromRGB(61, 139, 255), -- #3D8BFF
	DeepBlue = Color3.fromRGB(31, 95, 208), -- #1F5FD0
	DeepBlueShade = Color3.fromRGB(43, 88, 149), -- #2B5895
	DeepestNavy = Color3.fromRGB(1, 40, 71), -- #012847
	AbyssNavy = Color3.fromRGB(1, 35, 57), -- #012339
	NavyOutline = Color3.fromRGB(11, 52, 75), -- #0B344B

	-- Turquoise shallow / caustic set.
	ShallowTealLight = Color3.fromRGB(44, 170, 150), -- #2CAA96
	ShallowTeal = Color3.fromRGB(4, 163, 145), -- #04A391
	ShallowTealDeep = Color3.fromRGB(2, 126, 128), -- #027E80
	CausticBaseBlue = Color3.fromRGB(8, 108, 153), -- #086C99
	CausticMidTeal = Color3.fromRGB(29, 142, 177), -- #1D8EB1
	CausticLightTeal = Color3.fromRGB(66, 175, 198), -- #42AFC6

	-- Linework, glow, foam and accent.
	Mint = Color3.fromRGB(20, 230, 217), -- #14E6D9
	MintHalo = Color3.fromRGB(90, 242, 227), -- #5AF2E3
	MintPale = Color3.fromRGB(154, 250, 241), -- #9AFAF1
	CausticWhite = Color3.fromRGB(224, 250, 255), -- #E0FAFF
	FoamWhite = Color3.fromRGB(242, 250, 251), -- #F2FAFB
	FoamCore = Color3.fromRGB(255, 255, 255), -- #FFFFFF
	GlowCyan = Color3.fromRGB(39, 178, 231), -- #27B2E7
	LimeLift = Color3.fromRGB(138, 248, 201), -- #8AF8C9

	-- Warm sunset modifiers (derived, see ART_BIBLE 2.3).
	SunsetCream = Color3.fromRGB(255, 241, 220),
	SunsetGold = Color3.fromRGB(255, 196, 107),
	SunsetPeach = Color3.fromRGB(255, 155, 122),
	SunsetGlow = Color3.fromRGB(255, 176, 103),
}

-- A single dominant illustrative key light, upper-left of the default showcase camera.
local KeyLightDirection = Vector3.new(-0.52, 0.80, -0.30).Unit

-- Depth/height ramp thresholds (t in 0..1, dark trough -> lit crest).
-- Each band is a gradient between two adjacent palette tokens; jumps between
-- bands create the 4-band illustrative read.
local RampThresholds = { 0.20, 0.46, 0.72 }
local RampBandColors = {
	{ Palette.AbyssNavy, Palette.DeepBlueShade }, -- band 0: abyss -> deep shade
	{ Palette.DeepBlue, Palette.MidBlue:Lerp(Palette.SkyCyan, 0.50) }, -- band 1: royal blue -> bright royal
	{ Palette.MidBlue, Palette.SkyCyan }, -- band 2: ocean blue -> sky cyan
	{ Palette.SkyCyan, Palette.LightCyan }, -- band 3: sky cyan -> light cyan
}

export type LodSpec = {
	name: string,
	cells: number,
	size: number,
	recenterRadius: number,
	updateEvery: number,
	holeCells: number,
	lift: number,
	filterWavelength: number?,
	renderFidelity: Enum.RenderFidelity?,
}

-- The detailed playable ocean sheet is 300 x 300 studs (Near). Mid and Far are
-- cheap horizon rings that follow the camera. Concentric grids guarantee no gaps
-- with hysteresis recentering:
--   Near 300x300, 40 cells (7.5 stud cells)  = 1,681 verts, 3,200 tris
--   Mid  900x900, 24 cells (37.5 stud cells) =   625 verts, 1,144 tris (ring)
--   Far 2000x2000, 20 cells (100 stud cells) =   441 verts,   728 tris (ring)
-- Total 5,072 triangles, 2,747 vertices across 3 MeshParts.
local LODs: { LodSpec } = {
	{
		name = "OceanNear",
		cells = 34,
		size = 300,
		recenterRadius = 40,
		updateEvery = 1,
		holeCells = 0,
		lift = 0.0,
		filterWavelength = nil,
	},
	{
		name = "OceanMid",
		cells = 18,
		size = 900,
		recenterRadius = 60,
		updateEvery = 8,
		holeCells = 2, -- 100 studs square hole, safely inside the 300 stud Near sheet
		lift = -0.15,
		filterWavelength = 110,
	},
	{
		name = "OceanFar",
		cells = 14,
		size = 2000,
		recenterRadius = 60,
		updateEvery = 16,
		holeCells = 3, -- ~429 studs square hole, covered by Mid
		lift = -0.35,
		filterWavelength = 145,
	},
}

-- Mobile / low-tier LOD override: fewer triangles, coarser update cadence.
local MobileLODs: { LodSpec } = {
	{
		name = "OceanNear",
		cells = 28,
		size = 300,
		recenterRadius = 40,
		updateEvery = 1,
		holeCells = 0,
		lift = 0.0,
		filterWavelength = 45,
	},
	{
		name = "OceanMid",
		cells = 14,
		size = 900,
		recenterRadius = 60,
		updateEvery = 8,
		holeCells = 2,
		lift = -0.15,
		filterWavelength = 130,
	},
	{
		name = "OceanFar",
		cells = 10,
		size = 2000,
		recenterRadius = 60,
		updateEvery = 16,
		holeCells = 2,
		lift = -0.35,
		filterWavelength = 160,
	},
}

export type WavePresetName = "calm" | "normal" | "stormy"

export type OceanPreset = {
	name: string,
	wavePreset: WavePresetName,
	waveOverrides: { [string]: any },
	foamRimThreshold: number,
	foamRimWidth: number,
	foamNoiseAmount: number,
	foamDecaySeconds: number,
	shallowFoamBoost: number,
	sparkleRate: number,
	ambientTint: Color3,
}

local Presets: { [string]: OceanPreset } = {
	calm = {
		name = "calm",
		wavePreset = "calm",
		waveOverrides = { amplitudeScale = 0.58, steepness = 0.50 },
		foamRimThreshold = 0.66,
		foamRimWidth = 0.24,
		foamNoiseAmount = 0.18,
		foamDecaySeconds = 2.6,
		shallowFoamBoost = 0.85,
		sparkleRate = 0.55,
		ambientTint = Color3.fromRGB(242, 250, 255),
	},
	normal = {
		name = "normal",
		wavePreset = "normal",
		waveOverrides = { amplitudeScale = 1.38, steepness = 0.72 },
		foamRimThreshold = 0.54,
		foamRimWidth = 0.24,
		foamNoiseAmount = 0.24,
		foamDecaySeconds = 2.2,
		shallowFoamBoost = 1.0,
		sparkleRate = 1.0,
		ambientTint = Color3.fromRGB(242, 250, 255),
	},
	stormy = {
		name = "stormy",
		wavePreset = "stormy",
		waveOverrides = { amplitudeScale = 1.55, steepness = 0.86 },
		foamRimThreshold = 0.42,
		foamRimWidth = 0.30,
		foamNoiseAmount = 0.28,
		foamDecaySeconds = 1.8,
		shallowFoamBoost = 1.25,
		sparkleRate = 0.45,
		ambientTint = Color3.fromRGB(198, 220, 242),
	},
}

-- Day lighting baseline (ART_BIBLE 5.5). StormWeather overrides these on stormy.
local LightingBaseline = {
	ClockTime = 10.0,
	GeographicLatitude = 38,
	Brightness = 1.15,
	Ambient = Color3.fromRGB(36, 54, 78),
	OutdoorAmbient = Color3.fromRGB(58, 82, 112),
	EnvironmentDiffuseScale = 0.12,
	EnvironmentSpecularScale = 0.0,
	ExposureCompensation = -0.15,
	GlobalShadows = true,
	ShadowSoftness = 0.30,
	AtmosphereDensity = 0.22,
	AtmosphereOffset = 0.15,
	AtmosphereHaze = 1.1,
	AtmosphereGlare = 0.25,
	AtmosphereColor = Color3.fromRGB(150, 190, 230),
	AtmosphereDecay = Color3.fromRGB(90, 110, 135),
	BloomIntensity = 0.28,
	BloomSize = 16,
	BloomThreshold = 2.0,
	ColorCorrectionBrightness = -0.03,
	ColorCorrectionContrast = 0.14,
	ColorCorrectionSaturation = 0.06,
	ColorCorrectionTint = Color3.fromRGB(242, 250, 255),
	SunRaysIntensity = 0.08,
	SunRaysSpread = 0.9,
}

-- Shared scene depth field: stylized island with a sandy shore and rock hill.
-- Used by OceanWaves depthFunction on BOTH server and client.
local Island = {
	CenterX = -48.0,
	CenterZ = -28.0,
	ShoreRadius = 20.7,
	Slope = 0.85,
	ShallowDepthThreshold = 14.0,
}

local function DepthAt(x: number, z: number): number
	local dx = x - Island.CenterX
	local dz = z - Island.CenterZ
	local r = math.sqrt(dx * dx + dz * dz)
	if r <= Island.ShoreRadius then
		return 0.2
	end
	local t = r - Island.ShoreRadius
	if t <= 14 then
		return 0.2 + t * Island.Slope
	end
	if t >= 24 then
		return 1000
	end
	local f = (t - 14) / 10
	f = f * f * (3 - 2 * f)
	return 12.1 + (1000 - 12.1) * f
end

local OceanConfig = {
	Palette = Palette,
	KeyLightDirection = KeyLightDirection,
	RampThresholds = RampThresholds,
	RampBandColors = RampBandColors,
	LODs = LODs,
	MobileLODs = MobileLODs,
	Presets = Presets,
	LightingBaseline = LightingBaseline,

	-- Shared deterministic sea parameters.
	Seed = 74021,
	WindDirection = math.rad(27),
	WindSpeed = 34,
	WaveCount = 6,
	SeaDepth = 1000,

	-- Foam buffer defaults.
	FoamBufferSeconds = 2.2,

	-- Art-direction tuning.
	MaxFoamOpacity = 0.96,
	SuppressFoamBelowTrough = true,
	ShallowDepthThreshold = 14, -- studs; shallow set blends in below this depth
	Island = Island,
	DepthAt = DepthAt,
	ShoalTransition = 0.45, -- narrowed shoal band so only near-shore vertices take the shallow path
	SwimSurfaceTolerance = 0.2,
	UnderwaterTint = Color3.fromRGB(10, 74, 108),
}

return OceanConfig
