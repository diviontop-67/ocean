--!strict
--[[
StormOceanVisualProfiles - data-only weather-stage water palettes.

Exact Revision 3 Section 37 palette tables for the five weather stages:
Lull, StormBuilding, FullStorm, Squall and EyeRelief.

Each profile carries 8 band colours (Band0..Band3 Dark/Light) plus
FoamShadow / FoamBody / FoamBright / Specular / Fresnel.

Pure data + pure functions only: no Roblox services, no Instances, no loops,
no mutation of shared tables. `resolveStage` maps director aliases to the
canonical stage whose palette row should be used (Extreme -> Squall,
Calm -> Lull, Storm -> FullStorm, eye -> EyeRelief, building -> StormBuilding).
]]

export type Palette = {
	Band0Dark: Color3,
	Band0Light: Color3,
	Band1Dark: Color3,
	Band1Light: Color3,
	Band2Dark: Color3,
	Band2Light: Color3,
	Band3Dark: Color3,
	Band3Light: Color3,
	FoamShadow: Color3,
	FoamBody: Color3,
	FoamBright: Color3,
	Specular: Color3,
	Fresnel: Color3,
}

export type Profile = Palette & {
	Name: string,
	Label: string,
	Palette: Palette,
}

local DEFAULT_STAGE = "FullStorm"

local STAGE_ORDER: { string } = {
	"Lull",
	"StormBuilding",
	"FullStorm",
	"Squall",
	"EyeRelief",
}

local function rgb(r: number, g: number, b: number): Color3
	return Color3.fromRGB(r, g, b)
end

local function palette(
	band0Dark: Color3, band0Light: Color3,
	band1Dark: Color3, band1Light: Color3,
	band2Dark: Color3, band2Light: Color3,
	band3Dark: Color3, band3Light: Color3,
	foamShadow: Color3, foamBody: Color3, foamBright: Color3,
	specular: Color3, fresnel: Color3
): Palette
	return {
		Band0Dark = band0Dark,
		Band0Light = band0Light,
		Band1Dark = band1Dark,
		Band1Light = band1Light,
		Band2Dark = band2Dark,
		Band2Light = band2Light,
		Band3Dark = band3Dark,
		Band3Light = band3Light,
		FoamShadow = foamShadow,
		FoamBody = foamBody,
		FoamBright = foamBright,
		Specular = specular,
		Fresnel = fresnel,
	}
end

-- Revision 3 Section 37.2 exact authored RGB targets.
local PALETTE_KEYS: { string } = {
	"Band0Dark", "Band0Light",
	"Band1Dark", "Band1Light",
	"Band2Dark", "Band2Light",
	"Band3Dark", "Band3Light",
	"FoamShadow", "FoamBody", "FoamBright",
	"Specular", "Fresnel",
}

local PROFILES: { [string]: Profile } = {}

local function makeProfile(name: string, label: string, pal: Palette): Profile
	local profile: any = {
		Name = name,
		Label = label,
	}
	for i = 1, #PALETTE_KEYS do
		local key = PALETTE_KEYS[i]
		profile[key] = pal[key]
	end
	-- `.Palette` points at the profile itself so callers may read either
	-- `getProfile("Lull").Band0Dark` or `getProfile("Lull").Palette.Band0Dark`.
	profile.Palette = profile
	return profile
end

local function addProfile(name: string, label: string, pal: Palette)
	PROFILES[name] = makeProfile(name, label, pal)
end

addProfile("Lull", "Lull", palette(
	rgb(6, 19, 34), rgb(11, 29, 45),
	rgb(14, 38, 56), rgb(24, 56, 75),
	rgb(40, 72, 89), rgb(66, 101, 117),
	rgb(105, 135, 149), rgb(170, 190, 198),
	rgb(125, 144, 154), rgb(205, 215, 218), rgb(238, 243, 243),
	rgb(218, 231, 237), rgb(110, 139, 157)
))

addProfile("StormBuilding", "Storm Building", palette(
	rgb(4, 12, 22), rgb(7, 23, 36),
	rgb(16, 41, 58), rgb(27, 55, 70),
	rgb(42, 70, 83), rgb(62, 91, 103),
	rgb(87, 113, 124), rgb(156, 174, 181),
	rgb(104, 121, 130), rgb(181, 194, 199), rgb(222, 230, 232),
	rgb(202, 217, 224), rgb(98, 127, 145)
))

addProfile("FullStorm", "Full Storm", palette(
	rgb(2, 7, 13), rgb(5, 14, 24),
	rgb(12, 27, 40), rgb(21, 44, 57),
	rgb(33, 58, 71), rgb(52, 79, 91),
	rgb(77, 103, 115), rgb(149, 169, 178),
	rgb(91, 106, 115), rgb(164, 178, 184), rgb(215, 225, 228),
	rgb(195, 211, 219), rgb(82, 111, 131)
))

addProfile("Squall", "Heavy Squall", palette(
	rgb(1, 4, 8), rgb(3, 10, 18),
	rgb(7, 19, 28), rgb(13, 31, 40),
	rgb(23, 44, 54), rgb(36, 61, 72),
	rgb(58, 83, 94), rgb(130, 151, 161),
	rgb(72, 85, 92), rgb(143, 160, 167), rgb(200, 211, 214),
	rgb(180, 198, 207), rgb(72, 100, 119)
))

addProfile("EyeRelief", "Eye Relief", palette(
	rgb(7, 21, 34), rgb(12, 31, 46),
	rgb(20, 46, 62), rgb(34, 65, 80),
	rgb(50, 82, 97), rgb(77, 111, 124),
	rgb(126, 153, 163), rgb(202, 215, 219),
	rgb(120, 136, 143), rgb(204, 214, 217), rgb(237, 242, 242),
	rgb(224, 234, 237), rgb(126, 153, 168)
))

-- Director / QA aliases. Keys are lowercased with spaces, "_" and "-" removed
-- before lookup so "storm-building", "Storm Building" and "StormBuilding" all
-- resolve identically.
local STAGE_ALIASES: { [string]: string } = {
	lull = "Lull",
	calm = "Lull",
	light = "Lull",
	stormbuilding = "StormBuilding",
	building = "StormBuilding",
	buildingstorm = "StormBuilding",
	fullstorm = "FullStorm",
	storm = "FullStorm",
	overcast = "FullStorm",
	visibilitypocket = "FullStorm",
	pocket = "FullStorm",
	squall = "Squall",
	heavysquall = "Squall",
	heavyrain = "Squall",
	extreme = "Squall",
	extremeevent = "Squall",
	eyerelief = "EyeRelief",
	eye = "EyeRelief",
	calmeye = "EyeRelief",
}

local StormOceanVisualProfiles = {
	DefaultStage = DEFAULT_STAGE,
	StageOrder = STAGE_ORDER,
	Profiles = PROFILES,
	Aliases = STAGE_ALIASES,
}

local function normalizeStageKey(name: any): string?
	if type(name) == "table" and type(name.Name) == "string" then
		name = name.Name
	end
	if type(name) ~= "string" then
		return nil
	end
	local key = string.lower(name)
	key = string.gsub(key, "[%s_%-]", "")
	if key == "" then
		return nil
	end
	return key
end

-- Resolve a weather stage / alias to the canonical palette stage.
-- Unknown or nil names fall back to FullStorm (the established baseline).
function StormOceanVisualProfiles.resolveStage(name: any): string
	local key = normalizeStageKey(name)
	if key ~= nil then
		local mapped = STAGE_ALIASES[key]
		if mapped ~= nil then
			return mapped
		end
	end
	return DEFAULT_STAGE
end

-- Return the profile table for a stage/alias. Always returns a Profile;
-- unknown names fall back to FullStorm.
function StormOceanVisualProfiles.getProfile(name: any): Profile
	local resolved = StormOceanVisualProfiles.resolveStage(name)
	return PROFILES[resolved]
end

-- Return the raw Palette for a stage/alias.
function StormOceanVisualProfiles.getPalette(name: any): Palette
	return StormOceanVisualProfiles.getProfile(name).Palette
end

local function extractPalette(value: any): Palette
	if type(value) == "table" then
		if value.Band0Dark ~= nil then
			return value
		end
		if value.Palette ~= nil then
			return value.Palette
		end
	end
	return PROFILES[DEFAULT_STAGE]
end

local function clamp01(x: any): number
	if type(x) ~= "number" or x ~= x then
		return 0
	end
	if x < 0 then
		return 0
	elseif x > 1 then
		return 1
	end
	return x
end

-- Blend two stage profiles/palettes in display RGB. Returns a new Profile
-- table (never mutates `a` or `b`). `t = 0` is `a`, `t = 1` is `b`.
function StormOceanVisualProfiles.blendProfiles(a: any, b: any, t: any): Profile
	local pa = extractPalette(a)
	local pb = extractPalette(b)
	local f = clamp01(t)
	local nameA = if type(a) == "table" and type(a.Name) == "string" then a.Name else DEFAULT_STAGE
	local nameB = if type(b) == "table" and type(b.Name) == "string" then b.Name else DEFAULT_STAGE
	local name = if f <= 0 then nameA elseif f >= 1 then nameB else (nameA .. "->" .. nameB)
	local label = if f <= 0 then nameA elseif f >= 1 then nameB else "Transition"
	local outPalette: Palette = {
		Band0Dark = pa.Band0Dark:Lerp(pb.Band0Dark, f),
		Band0Light = pa.Band0Light:Lerp(pb.Band0Light, f),
		Band1Dark = pa.Band1Dark:Lerp(pb.Band1Dark, f),
		Band1Light = pa.Band1Light:Lerp(pb.Band1Light, f),
		Band2Dark = pa.Band2Dark:Lerp(pb.Band2Dark, f),
		Band2Light = pa.Band2Light:Lerp(pb.Band2Light, f),
		Band3Dark = pa.Band3Dark:Lerp(pb.Band3Dark, f),
		Band3Light = pa.Band3Light:Lerp(pb.Band3Light, f),
		FoamShadow = pa.FoamShadow:Lerp(pb.FoamShadow, f),
		FoamBody = pa.FoamBody:Lerp(pb.FoamBody, f),
		FoamBright = pa.FoamBright:Lerp(pb.FoamBright, f),
		Specular = pa.Specular:Lerp(pb.Specular, f),
		Fresnel = pa.Fresnel:Lerp(pb.Fresnel, f),
	}
	return makeProfile(name, label, outPalette)
end

-- Convenience: blended Palette only. Accepts profiles or palettes.
function StormOceanVisualProfiles.blendPalettes(a: any, b: any, t: any): Palette
	return StormOceanVisualProfiles.blendProfiles(a, b, t).Palette
end

return StormOceanVisualProfiles
