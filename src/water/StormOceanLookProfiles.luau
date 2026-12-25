--!strict
--[[
StormOceanLookProfiles - data-only definitions for the three Revision 4 ocean
surface looks: NorthAtlanticV6 (baseline), AbyssalGlass and WindCombedSteel.

Pure data + pure functions only. This module never creates Instances, touches
services, mutates shared tables or starts update loops.

Look profiles own the *material style* layer:
  * per-band palette multipliers + capped linear-space tint blends
  * style-reference Specular / Fresnel colours and their capped blends
  * SpecularPower / Strength / Threshold / FresnelStrength / SpecularCap
  * foam appearance scalars + client pooled-patch multipliers
  * detail UV TilePeriod / scroll multipliers / angle offset
  * template path + source material-map metadata (no guessed asset IDs)

Weather stage colours come from StormOceanVisualProfiles (Revision 3 Section
37). Compose with applyLookToStagePalette(stagePalette, lookId): the authored
weather stage remains the primary colour authority and the look only applies
its fixed multipliers / capped tints. Revision 4 Sections 50-53.
]]

export type LookId = "NorthAtlanticV6" | "AbyssalGlass" | "WindCombedSteel"

export type BandMap = {
	Band0: number,
	Band1: number,
	Band2: number,
	Band3: number,
}

export type MaterialMaps = {
	ColorMapFile: string,
	NormalMapFile: string,
	RoughnessMapFile: string,
	ColorMapAsset: string,
	NormalMapAsset: string,
	RoughnessMapAsset: string,
	MetalnessMapAsset: string,
	MetalnessMapEnabled: boolean,
}

export type LookProfile = {
	Id: LookId,
	DisplayName: string,
	Label: string,
	IsDefault: boolean,
	TemplateKey: string,
	TemplateFolder: string,
	TemplateName: string,
	BandMultipliers: BandMap,
	BandBlends: BandMap,
	BandTint: Color3,
	SpecularReference: Color3,
	FresnelReference: Color3,
	SpecularReferenceBlend: number,
	FresnelReferenceBlend: number,
	SpecularPower: number,
	SpecularStrength: number,
	SpecularThreshold: number,
	FresnelStrength: number,
	SpecularCap: number,
	FoamRimThreshold: number,
	FoamRimWidth: number,
	FoamNoiseAmount: number,
	FoamDecaySeconds: number,
	MaxFoamOpacity: number,
	FoamPatchOpacityMultiplier: number,
	FoamPatchSpawnRateMultiplier: number,
	TilePeriod: number,
	ScrollMultiplier: number,
	ScrollU: number,
	ScrollV: number,
	UVAngleOffsetDeg: number,
	UVAngleOffsetRad: number,
	Material: MaterialMaps,
}

export type StagePalette = {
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

-- Existing V6 renderer baseline (StormOceanConfig.CausticOverlay / V6 map
-- metadata). Scroll multipliers below are applied to these authored values so
-- signs and wind-aligned rotation are preserved.
local BASE_SCROLL_U = -0.01663
local BASE_SCROLL_V = 0.00417
local BASE_TILE_PERIOD = 70

local LOOK_ORDER: { LookId } = {
	"NorthAtlanticV6",
	"AbyssalGlass",
	"WindCombedSteel",
}

local DEFAULT_LOOK_ID: LookId = "NorthAtlanticV6"

local TEMPLATE_FOLDER = "ReplicatedStorage.TT_OceanLooks"

local function rgb(r: number, g: number, b: number): Color3
	return Color3.fromRGB(r, g, b)
end

local function clamp(x: number, lo: number, hi: number): number
	if x < lo then
		return lo
	elseif x > hi then
		return hi
	end
	return x
end

-- Standard sRGB transfer functions (IEC 61966-2-1). Multiplicative palette
-- operations happen in linear light, never on gamma-encoded channels.
local function srgbToLinear(c: number): number
	if type(c) ~= "number" or c ~= c then
		return 0
	end
	c = clamp(c, 0, 1)
	if c <= 0.04045 then
		return c / 12.92
	end
	return ((c + 0.055) / 1.055) ^ 2.4
end

local function linearToSrgb(c: number): number
	if type(c) ~= "number" or c ~= c then
		return 0
	end
	if c <= 0 then
		return 0
	elseif c >= 1 then
		return 1
	elseif c <= 0.0031308 then
		return c * 12.92
	end
	return 1.055 * (c ^ (1 / 2.4)) - 0.055
end

-- Byte output contract: 0..255 clamp, never pure black (floor 1 per channel).
local function linearToByte(linear: number): number
	local srgb = linearToSrgb(clamp(linear, 0, 1))
	return clamp(math.floor(srgb * 255 + 0.5), 1, 255)
end

local function byteToLinear(byte: number): number
	return srgbToLinear(clamp(byte, 0, 255) / 255)
end

local function isFiniteNumber(v: any): boolean
	return type(v) == "number" and v == v and v ~= math.huge and v ~= -math.huge
end

local function isColor3(v: any): boolean
	-- Roblox and Lune expose Color3 as userdata with typeof == "Color3";
	-- accept plain {R,G,B} tables too so pure numeric fixtures work.
	if typeof(v) == "Color3" then
		return true
	end
	return type(v) == "table" and isFiniteNumber(v.R) and isFiniteNumber(v.G) and isFiniteNumber(v.B)
end

-- Clamp a Color3 to the 0..255 byte grid and the non-black floor without
-- changing authored byte values (Color3.fromRGB channels are exact n/255).
local function clampNonBlack(color: any): any
	if not isColor3(color) then
		return color
	end
	local r = clamp(math.floor(color.R * 255 + 0.5), 1, 255)
	local g = clamp(math.floor(color.G * 255 + 0.5), 1, 255)
	local b = clamp(math.floor(color.B * 255 + 0.5), 1, 255)
	if r == math.floor(color.R * 255 + 0.5)
		and g == math.floor(color.G * 255 + 0.5)
		and b == math.floor(color.B * 255 + 0.5)
		and r >= 1 and g >= 1 and b >= 1 then
		return color
	end
	return Color3.fromRGB(r, g, b)
end

-- Apply a linear-space channel multiplier and an optional capped linear blend
-- toward `tint`. Channels are quantized to 0..255 and floored at 1 so no water
-- band can collapse to RGB(0,0,0). Identity (mult 1, blend 0) preserves the
-- exact authored byte values.
local function transformColorLinear(color: Color3, multiplier: number, blend: number?, tint: Color3?): Color3
	if not isColor3(color) then
		return color
	end
	local m = if isFiniteNumber(multiplier) then multiplier else 1
	local t = if isFiniteNumber(blend) then clamp(blend, 0, 1) else 0
	if m == 1 and t <= 0 then
		return clampNonBlack(color)
	end
	local r = srgbToLinear(clamp(color.R, 0, 1)) * m
	local g = srgbToLinear(clamp(color.G, 0, 1)) * m
	local b = srgbToLinear(clamp(color.B, 0, 1)) * m
	if t > 0 and isColor3(tint) then
		local tr = srgbToLinear(clamp(tint.R, 0, 1))
		local tg = srgbToLinear(clamp(tint.G, 0, 1))
		local tb = srgbToLinear(clamp(tint.B, 0, 1))
		r += (tr - r) * t
		g += (tg - g) * t
		b += (tb - b) * t
	end
	return Color3.fromRGB(linearToByte(r), linearToByte(g), linearToByte(b))
end

local function bandMap(b0: number, b1: number, b2: number, b3: number): BandMap
	return { Band0 = b0, Band1 = b1, Band2 = b2, Band3 = b3 }
end

local function materialMaps(
	colorFile: string,
	normalFile: string,
	roughnessFile: string,
	colorAsset: string,
	normalAsset: string,
	roughnessAsset: string
): MaterialMaps
	return {
		ColorMapFile = colorFile,
		NormalMapFile = normalFile,
		RoughnessMapFile = roughnessFile,
		ColorMapAsset = colorAsset,
		NormalMapAsset = normalAsset,
		RoughnessMapAsset = roughnessAsset,
		-- Water is dielectric: no metalness map for any look.
		MetalnessMapAsset = "",
		MetalnessMapEnabled = false,
	}
end

local function makeProfile(id: LookId, displayName: string, label: string, fields: {
	BandMultipliers: BandMap,
	BandBlends: BandMap,
	BandTint: Color3,
	SpecularReference: Color3,
	FresnelReference: Color3,
	SpecularReferenceBlend: number,
	FresnelReferenceBlend: number,
	SpecularPower: number,
	SpecularStrength: number,
	SpecularThreshold: number,
	FresnelStrength: number,
	SpecularCap: number,
	FoamRimThreshold: number,
	FoamRimWidth: number,
	FoamNoiseAmount: number,
	FoamDecaySeconds: number,
	MaxFoamOpacity: number,
	FoamPatchOpacityMultiplier: number,
	FoamPatchSpawnRateMultiplier: number,
	TilePeriod: number,
	ScrollMultiplier: number,
	UVAngleOffsetDeg: number,
	Material: MaterialMaps,
}): LookProfile
	local scrollMult = fields.ScrollMultiplier
	return {
		Id = id,
		DisplayName = displayName,
		Label = label,
		IsDefault = id == DEFAULT_LOOK_ID,
		TemplateKey = id,
		TemplateFolder = TEMPLATE_FOLDER,
		TemplateName = TEMPLATE_FOLDER .. "." .. id,
		BandMultipliers = fields.BandMultipliers,
		BandBlends = fields.BandBlends,
		BandTint = fields.BandTint,
		SpecularReference = fields.SpecularReference,
		FresnelReference = fields.FresnelReference,
		SpecularReferenceBlend = fields.SpecularReferenceBlend,
		FresnelReferenceBlend = fields.FresnelReferenceBlend,
		SpecularPower = fields.SpecularPower,
		SpecularStrength = fields.SpecularStrength,
		SpecularThreshold = fields.SpecularThreshold,
		FresnelStrength = fields.FresnelStrength,
		SpecularCap = fields.SpecularCap,
		FoamRimThreshold = fields.FoamRimThreshold,
		FoamRimWidth = fields.FoamRimWidth,
		FoamNoiseAmount = fields.FoamNoiseAmount,
		FoamDecaySeconds = fields.FoamDecaySeconds,
		MaxFoamOpacity = fields.MaxFoamOpacity,
		FoamPatchOpacityMultiplier = fields.FoamPatchOpacityMultiplier,
		FoamPatchSpawnRateMultiplier = fields.FoamPatchSpawnRateMultiplier,
		TilePeriod = fields.TilePeriod,
		ScrollMultiplier = scrollMult,
		ScrollU = BASE_SCROLL_U * scrollMult,
		ScrollV = BASE_SCROLL_V * scrollMult,
		UVAngleOffsetDeg = fields.UVAngleOffsetDeg,
		UVAngleOffsetRad = math.rad(fields.UVAngleOffsetDeg),
		Material = fields.Material,
	}
end

local LOOKS: { [LookId]: LookProfile } = {
	NorthAtlanticV6 = makeProfile("NorthAtlanticV6", "North Atlantic V6", "North Atlantic V6", {
		-- Baseline: identity transforms preserve the Revision 3 stage palette.
		BandMultipliers = bandMap(1.00, 1.00, 1.00, 1.00),
		BandBlends = bandMap(0.00, 0.00, 0.00, 0.00),
		BandTint = rgb(112, 134, 152),
		SpecularReference = rgb(218, 231, 238),
		FresnelReference = rgb(112, 141, 160),
		SpecularReferenceBlend = 0.00,
		FresnelReferenceBlend = 0.00,
		SpecularPower = 36,
		SpecularStrength = 0.09,
		SpecularThreshold = 0.78,
		FresnelStrength = 0.10,
		SpecularCap = 0.18,
		FoamRimThreshold = 0.70,
		FoamRimWidth = 0.40,
		FoamNoiseAmount = 0.36,
		FoamDecaySeconds = 5.0,
		MaxFoamOpacity = 0.80,
		FoamPatchOpacityMultiplier = 1.00,
		FoamPatchSpawnRateMultiplier = 1.00,
		TilePeriod = BASE_TILE_PERIOD,
		ScrollMultiplier = 1.00,
		UVAngleOffsetDeg = 0,
		Material = materialMaps(
			"assets/textures/Storm_WaterDetail.png",
			"assets/textures/StormOcean_NormalV6.png",
			"assets/textures/StormOcean_RoughnessV6.png",
			"rbxassetid://103460126307086",
			"rbxassetid://118584742704503",
			"rbxassetid://99490818682928"
		),
	}),

	AbyssalGlass = makeProfile("AbyssalGlass", "Abyssal Glass", "Abyssal Glass", {
		-- Rev4 51.2: deep troughs, calm lower faces, slightly legible shoulders.
		-- Tint blend stays at/below the 0.04 cap. Band0 keeps the pure 0.92
		-- multiplier (no tint lift) so near-black troughs stay deep; Band1-3
		-- use the profile's blue-grey tint up to the 0.04 cap.
		BandMultipliers = bandMap(0.92, 0.94, 0.98, 1.04),
		BandBlends = bandMap(0.00, 0.02, 0.04, 0.04),
		BandTint = rgb(88, 106, 122),
		SpecularReference = rgb(224, 234, 240),
		FresnelReference = rgb(103, 130, 150),
		SpecularReferenceBlend = 0.08,
		FresnelReferenceBlend = 0.08,
		SpecularPower = 24,
		SpecularStrength = 0.12,
		SpecularThreshold = 0.70,
		FresnelStrength = 0.12,
		SpecularCap = 0.16,
		FoamRimThreshold = 0.76,
		FoamRimWidth = 0.46,
		FoamNoiseAmount = 0.18,
		FoamDecaySeconds = 6.0,
		MaxFoamOpacity = 0.62,
		FoamPatchOpacityMultiplier = 0.78,
		FoamPatchSpawnRateMultiplier = 0.72,
		TilePeriod = 92,
		ScrollMultiplier = 0.72,
		UVAngleOffsetDeg = 4,
		Material = materialMaps(
			"assets/textures/ocean/abyssal_glass/StormOcean_AbyssalGlass_Color.png",
			"assets/textures/ocean/abyssal_glass/StormOcean_AbyssalGlass_Normal.png",
			"assets/textures/ocean/abyssal_glass/StormOcean_AbyssalGlass_Roughness.png",
			"rbxassetid://138364821820287",
			"rbxassetid://75122607752023",
			"rbxassetid://84200227392951"
		),
	}),

	WindCombedSteel = makeProfile("WindCombedSteel", "Wind-Combed Steel", "Wind-Combed Steel", {
		-- Rev4 52.2: raise shoulder contrast, blend toward neutral steel-grey.
		BandMultipliers = bandMap(0.98, 1.00, 1.04, 1.08),
		BandBlends = bandMap(0.04, 0.07, 0.10, 0.12),
		BandTint = rgb(124, 140, 151),
		SpecularReference = rgb(209, 222, 230),
		FresnelReference = rgb(112, 130, 143),
		SpecularReferenceBlend = 0.10,
		FresnelReferenceBlend = 0.10,
		SpecularPower = 46,
		SpecularStrength = 0.105,
		SpecularThreshold = 0.77,
		FresnelStrength = 0.09,
		SpecularCap = 0.17,
		FoamRimThreshold = 0.66,
		FoamRimWidth = 0.34,
		FoamNoiseAmount = 0.50,
		FoamDecaySeconds = 4.4,
		MaxFoamOpacity = 0.88,
		FoamPatchOpacityMultiplier = 1.12,
		FoamPatchSpawnRateMultiplier = 1.18,
		TilePeriod = 54,
		ScrollMultiplier = 1.16,
		UVAngleOffsetDeg = 0,
		Material = materialMaps(
			"assets/textures/ocean/wind_combed_steel/StormOcean_WindCombedSteel_Color.png",
			"assets/textures/ocean/wind_combed_steel/StormOcean_WindCombedSteel_Normal.png",
			"assets/textures/ocean/wind_combed_steel/StormOcean_WindCombedSteel_Roughness.png",
			"rbxassetid://84414282665911",
			"rbxassetid://108774385257248",
			"rbxassetid://114759324122904"
		),
	}),
}

-- Expose the linear-RGB helpers on the module table (pure functions).
local LookProfiles = {
	DefaultLookId = DEFAULT_LOOK_ID,
	LookOrder = LOOK_ORDER,
	Profiles = LOOKS,
	BaseScrollU = BASE_SCROLL_U,
	BaseScrollV = BASE_SCROLL_V,
	BaseTilePeriod = BASE_TILE_PERIOD,
	MinChannelByte = 1,
	SrgbToLinearChannel = srgbToLinear,
	LinearToSrgbChannel = linearToSrgb,
	ClampNonBlack = clampNonBlack,
	TransformColorLinear = transformColorLinear,
}

-- True only for one of the three canonical look IDs.
function LookProfiles.isValidLook(id: any): boolean
	return type(id) == "string" and LOOKS[id :: LookId] ~= nil
end

-- Exact canonical lookup. Unknown/nil IDs return nil so callers can reject
-- unknown switches before applying anything. Accepts a profile table by Id.
function LookProfiles.resolveLook(id: any): LookProfile?
	if type(id) == "table" and type(id.Id) == "string" then
		id = id.Id
	end
	if type(id) ~= "string" then
		return nil
	end
	return LOOKS[id :: LookId]
end

-- Default-fallback lookup for initialization / saved-preference recovery:
-- always returns the NorthAtlanticV6 baseline profile when unknown or nil.
function LookProfiles.resolveLookOrDefault(id: any): LookProfile
	local resolved = LookProfiles.resolveLook(id)
	if resolved ~= nil then
		return resolved
	end
	return LOOKS[DEFAULT_LOOK_ID]
end

function LookProfiles.getDefaultLook(): LookProfile
	return LOOKS[DEFAULT_LOOK_ID]
end

-- Ordered list for selector UI: NorthAtlanticV6, AbyssalGlass, WindCombedSteel.
function LookProfiles.listLooks(): { LookProfile }
	local out: { LookProfile } = table.create(#LOOK_ORDER)
	for i = 1, #LOOK_ORDER do
		out[i] = LOOKS[LOOK_ORDER[i]]
	end
	return out
end

function LookProfiles.listLookIds(): { LookId }
	local out: { LookId } = table.create(#LOOK_ORDER)
	for i = 1, #LOOK_ORDER do
		out[i] = LOOK_ORDER[i]
	end
	return out
end

local BAND_KEYS: { { [string]: string } } = {
	{ Dark = "Band0Dark", Light = "Band0Light", Mul = "Band0", Blend = "Band0" },
	{ Dark = "Band1Dark", Light = "Band1Light", Mul = "Band1", Blend = "Band1" },
	{ Dark = "Band2Dark", Light = "Band2Light", Mul = "Band2", Blend = "Band2" },
	{ Dark = "Band3Dark", Light = "Band3Light", Mul = "Band3", Blend = "Band3" },
}

local FOAM_COLOR_KEYS: { string } = { "FoamShadow", "FoamBody", "FoamBright" }

local function normalizePaletteInput(value: any): any
	if type(value) == "table" and value.Band0Dark == nil and type(value.Palette) == "table" then
		return value.Palette
	end
	return value
end

-- Compose a weather-stage palette with a look profile.
--
--   applyLookToStagePalette(stagePalette, lookId)
--
-- `stagePalette` is the Revision 3 Section 37 flat palette (Band0Dark .. Band3
-- Light, FoamShadow/FoamBody/FoamBright, Specular, Fresnel), or a Profile
-- wrapper carrying `.Palette`. `lookId` is one of the canonical IDs (unknown
-- IDs fall back to NorthAtlanticV6 without mutation).
--
-- Returns a NEW flat palette table; input is never mutated. Band Dark/Light
-- colors receive the look's fixed linear-space multiplier and capped tint
-- blend. Specular/Fresnel blend toward the look's style reference by its fixed
-- cap. Foam colors are copied from the stage unchanged. All returned band,
-- Specular and Fresnel channels are clamped to 0..255 and never pure black.
function LookProfiles.applyLookToStagePalette(stageColors: any, lookId: any): any
	-- Tolerate reversed argument order used by some callers:
	-- (lookProfile, palette) or (lookId, palette).
	if type(stageColors) == "string" and type(lookId) == "table" then
		stageColors, lookId = lookId, stageColors
	elseif type(stageColors) == "table" and stageColors.Band0Dark == nil
		and (stageColors.Id ~= nil or stageColors.BandMultipliers ~= nil)
		and type(lookId) == "table" and lookId.Band0Dark ~= nil then
		stageColors, lookId = lookId, stageColors
	end

	local palette = normalizePaletteInput(stageColors)
	if type(lookId) == "table" and type(lookId.Id) == "string" and lookId.BandMultipliers ~= nil then
		lookId = lookId.Id
	end
	local profile = LookProfiles.resolveLookOrDefault(lookId)

	local out: { [string]: any } = {}
	if type(palette) ~= "table" then
		return out
	end
	-- Preserve every input key first (including legacy aliases), then replace
	-- only the keys this style layer owns. Foam colours are stage-owned; the
	-- non-black floor still applies so no output channel can be RGB(0,0,0).
	for key, value in pairs(palette) do
		out[key] = value
	end
	for i = 1, #FOAM_COLOR_KEYS do
		local key = FOAM_COLOR_KEYS[i]
		if isColor3(palette[key]) then
			out[key] = clampNonBlack(palette[key])
		end
	end
	if profile == nil then
		return out
	end

	local mults = profile.BandMultipliers
	local blends = profile.BandBlends
	local tint = profile.BandTint
	for i = 1, #BAND_KEYS do
		local entry = BAND_KEYS[i]
		local mult = mults[entry.Mul]
		local blend = blends[entry.Blend]
		local dark = palette[entry.Dark]
		local light = palette[entry.Light]
		if isColor3(dark) then
			out[entry.Dark] = transformColorLinear(dark, mult, blend, tint)
		end
		if isColor3(light) then
			out[entry.Light] = transformColorLinear(light, mult, blend, tint)
		end
	end

	if isColor3(palette.Specular) then
		out.Specular = transformColorLinear(
			palette.Specular,
			1,
			profile.SpecularReferenceBlend,
			profile.SpecularReference
		)
	end
	if isColor3(palette.Fresnel) then
		out.Fresnel = transformColorLinear(
			palette.Fresnel,
			1,
			profile.FresnelReferenceBlend,
			profile.FresnelReference
		)
	end
	return out
end

-- Expose byte/linear pair helpers for tests and tooling that need exact
-- channel values rather than Color3 objects.
function LookProfiles.rgbBytesToLinear(r: number, g: number, b: number): (number, number, number)
	return byteToLinear(r), byteToLinear(g), byteToLinear(b)
end

function LookProfiles.linearToRgbBytes(r: number, g: number, b: number): (number, number, number)
	return linearToByte(r), linearToByte(g), linearToByte(b)
end

return LookProfiles
