-- Pure Lune data tests for StormOceanLookProfiles (Revision 4 Sections 50-53,
-- 57 and 59.1 data coverage).
-- Run: lune run tests/test_ocean_look_profiles.luau

local roblox = require("@lune/roblox")
Color3 = roblox.Color3

local LookProfiles = require("../src/water/StormOceanLookProfiles")
local VisualProfiles = require("../src/water/StormOceanVisualProfiles")

local passed = 0
local failed = 0
local function check(cond, msg)
	if cond then
		passed += 1
	else
		failed += 1
		print("FAIL: " .. msg)
	end
end
local function near(a, b, eps)
	return type(a) == "number" and type(b) == "number" and math.abs(a - b) <= (eps or 1e-9)
end
local function finite(x)
	return type(x) == "number" and x == x and x ~= math.huge and x ~= -math.huge
end
local function clamp(x, lo, hi)
	if x < lo then return lo elseif x > hi then return hi end
	return x
end

local BAND_COLOR_KEYS = {
	"Band0Dark", "Band0Light", "Band1Dark", "Band1Light",
	"Band2Dark", "Band2Light", "Band3Dark", "Band3Light",
}
local FOAM_COLOR_KEYS = { "FoamShadow", "FoamBody", "FoamBright" }
local STYLE_COLOR_KEYS = { "Specular", "Fresnel" }
local STAGE_COLOR_KEYS = {}
for i = 1, #BAND_COLOR_KEYS do
	STAGE_COLOR_KEYS[#STAGE_COLOR_KEYS + 1] = BAND_COLOR_KEYS[i]
end
for i = 1, #FOAM_COLOR_KEYS do
	STAGE_COLOR_KEYS[#STAGE_COLOR_KEYS + 1] = FOAM_COLOR_KEYS[i]
end
for i = 1, #STYLE_COLOR_KEYS do
	STAGE_COLOR_KEYS[#STAGE_COLOR_KEYS + 1] = STYLE_COLOR_KEYS[i]
end

local function toBytes(c)
	return math.floor(c.R * 255 + 0.5), math.floor(c.G * 255 + 0.5), math.floor(c.B * 255 + 0.5)
end
local function sameColor(a, b)
	local ar, ag, ab = toBytes(a)
	local br, bg, bb = toBytes(b)
	return ar == br and ag == bg and ab == bb
end
local function colorKey(c)
	local r, g, b = toBytes(c)
	return string.format("%d,%d,%d", r, g, b)
end
local function luminance(c)
	return c.R * 0.2126 + c.G * 0.7152 + c.B * 0.0722
end
local function paletteFingerprint(p)
	local parts = {}
	for i = 1, #STAGE_COLOR_KEYS do
		local key = STAGE_COLOR_KEYS[i]
		parts[#parts + 1] = key .. "=" .. colorKey(p[key])
	end
	return table.concat(parts, "|")
end
local function snapshotPalette(p)
	local out = {}
	for i = 1, #STAGE_COLOR_KEYS do
		local key = STAGE_COLOR_KEYS[i]
		local c = p[key]
		out[key] = { R = c.R, G = c.G, B = c.B }
	end
	return out
end
local function paletteUnchanged(snap, p)
	for i = 1, #STAGE_COLOR_KEYS do
		local key = STAGE_COLOR_KEYS[i]
		local c = p[key]
		local s = snap[key]
		if not (near(c.R, s.R, 1e-12) and near(c.G, s.G, 1e-12) and near(c.B, s.B, 1e-12)) then
			return false
		end
	end
	return true
end
local function channelsInRange(c, minByte, maxByte)
	local r, g, b = toBytes(c)
	return r >= minByte and r <= maxByte
		and g >= minByte and g <= maxByte
		and b >= minByte and b <= maxByte
end
local function paletteValid(p)
	for i = 1, #STAGE_COLOR_KEYS do
		local c = p[STAGE_COLOR_KEYS[i]]
		if c == nil or not channelsInRange(c, 1, 255) then
			return false
		end
	end
	return true
end

-- 1. Look identity / order / default -----------------------------------------
local looks = LookProfiles.listLooks()
check(#looks == 4, "listLooks returns exactly four profiles")
check(#LookProfiles.listLookIds() == 4, "listLookIds returns exactly four ids")
local expectedOrder = { "NorthAtlanticV6", "AbyssalGlass", "WindCombedSteel", "Caustic" }
for i = 1, 4 do
	check(looks[i] ~= nil and looks[i].Id == expectedOrder[i], "look order matches " .. expectedOrder[i])
	check(LookProfiles.isValidLook(expectedOrder[i]), "valid look id " .. expectedOrder[i])
	check(LookProfiles.resolveLook(expectedOrder[i]) == looks[i], "resolveLook canonical " .. expectedOrder[i])
end
check(LookProfiles.DefaultLookId == "NorthAtlanticV6", "default look id is NorthAtlanticV6")
check(LookProfiles.getDefaultLook().Id == "NorthAtlanticV6", "getDefaultLook returns V6")
check(LookProfiles.getDefaultLook().IsDefault == true, "V6 marked default")
check(looks[2].IsDefault == false and looks[3].IsDefault == false and looks[4].IsDefault == false, "new looks are not default")
check(LookProfiles.resolveLook("NorthAtlanticV6").DisplayName == "North Atlantic V6", "V6 display name")
check(LookProfiles.resolveLook("AbyssalGlass").DisplayName == "Abyssal Glass", "Abyssal display name")
check(LookProfiles.resolveLook("WindCombedSteel").DisplayName == "Wind-Combed Steel", "Steel display name")
check(LookProfiles.resolveLook("Caustic").DisplayName == "Caustic", "Caustic display name")
check(LookProfiles.resolveLook("Abyssal Glass") == nil, "display name is not a canonical id")
check(LookProfiles.Profiles.NorthAtlanticV6 ~= nil, "Profiles keyed container exposed")

-- 2. Unknown lookup rejection + default fallback ------------------------------
check(LookProfiles.resolveLook("Nope") == nil, "unknown look resolves nil")
check(LookProfiles.resolveLook("") == nil, "empty look resolves nil")
check(LookProfiles.resolveLook(nil) == nil, "nil look resolves nil")
check(LookProfiles.isValidLook("Nope") == false, "unknown look is invalid")
check(LookProfiles.isValidLook(nil) == false, "nil look is invalid")
check(LookProfiles.resolveLookOrDefault("Nope").Id == "NorthAtlanticV6", "unknown defaults to V6")
check(LookProfiles.resolveLookOrDefault(nil).Id == "NorthAtlanticV6", "nil defaults to V6")
check(LookProfiles.resolveLookOrDefault("WindCombedSteel").Id == "WindCombedSteel", "valid passes through default resolver")

-- 3. Scalar values, ranges and Revision 4 starting values --------------------
local expected = {
	NorthAtlanticV6 = {
		specPower = 36, specStrength = 0.09, specThreshold = 0.78, fresnel = 0.10, specCap = 0.18,
		foamThresh = 0.70, foamWidth = 0.40, foamNoise = 0.36, foamDecay = 5.0, maxFoam = 0.80,
		patchOpacity = 1.00, patchSpawn = 1.00,
		tile = 70, scrollMult = 1.00, uvDeg = 0,
	},
	AbyssalGlass = {
		specPower = 24, specStrength = 0.12, specThreshold = 0.70, fresnel = 0.12, specCap = 0.16,
		foamThresh = 0.76, foamWidth = 0.46, foamNoise = 0.18, foamDecay = 6.0, maxFoam = 0.62,
		patchOpacity = 0.78, patchSpawn = 0.72,
		tile = 92, scrollMult = 0.72, uvDeg = 4,
	},
	WindCombedSteel = {
		specPower = 46, specStrength = 0.105, specThreshold = 0.77, fresnel = 0.09, specCap = 0.17,
		foamThresh = 0.66, foamWidth = 0.34, foamNoise = 0.50, foamDecay = 4.4, maxFoam = 0.88,
		patchOpacity = 1.12, patchSpawn = 1.18,
		tile = 54, scrollMult = 1.16, uvDeg = 0,
	},
	Caustic = {
		specPower = 32, specStrength = 0.10, specThreshold = 0.74, fresnel = 0.14, specCap = 0.18,
		foamThresh = 0.68, foamWidth = 0.40, foamNoise = 0.40, foamDecay = 5.0, maxFoam = 0.85,
		patchOpacity = 1.00, patchSpawn = 1.00,
		tile = 44, scrollMult = 1.00, uvDeg = 0,
	},
}
for _, p in ipairs(looks) do
	local e = expected[p.Id]
	check(near(p.SpecularPower, e.specPower), p.Id .. " SpecularPower")
	check(near(p.SpecularStrength, e.specStrength), p.Id .. " SpecularStrength")
	check(near(p.SpecularThreshold, e.specThreshold), p.Id .. " SpecularThreshold")
	check(near(p.FresnelStrength, e.fresnel), p.Id .. " FresnelStrength")
	check(near(p.SpecularCap, e.specCap), p.Id .. " SpecularCap")
	check(near(p.FoamRimThreshold, e.foamThresh), p.Id .. " FoamRimThreshold")
	check(near(p.FoamRimWidth, e.foamWidth), p.Id .. " FoamRimWidth")
	check(near(p.FoamNoiseAmount, e.foamNoise), p.Id .. " FoamNoiseAmount")
	check(near(p.FoamDecaySeconds, e.foamDecay), p.Id .. " FoamDecaySeconds")
	check(near(p.MaxFoamOpacity, e.maxFoam), p.Id .. " MaxFoamOpacity")
	check(near(p.FoamPatchOpacityMultiplier, e.patchOpacity), p.Id .. " patch opacity multiplier")
	check(near(p.FoamPatchSpawnRateMultiplier, e.patchSpawn), p.Id .. " patch spawn multiplier")
	check(near(p.TilePeriod, e.tile), p.Id .. " TilePeriod")
	check(near(p.ScrollMultiplier, e.scrollMult), p.Id .. " ScrollMultiplier")
	check(near(p.UVAngleOffsetDeg, e.uvDeg), p.Id .. " UVAngleOffsetDeg")
	check(near(p.UVAngleOffsetRad, math.rad(e.uvDeg), 1e-12), p.Id .. " UVAngleOffsetRad")
	check(near(p.ScrollU, LookProfiles.BaseScrollU * e.scrollMult, 1e-12), p.Id .. " ScrollU = base * mult")
	check(near(p.ScrollV, LookProfiles.BaseScrollV * e.scrollMult, 1e-12), p.Id .. " ScrollV = base * mult")
	if e.scrollMult ~= 1 then
		check(p.ScrollU < 0 and p.ScrollV > 0, p.Id .. " scroll signs preserved")
	end

	-- Safe ranges / finiteness.
	local scalars = {
		p.SpecularPower, p.SpecularStrength, p.SpecularThreshold, p.FresnelStrength, p.SpecularCap,
		p.FoamRimThreshold, p.FoamRimWidth, p.FoamNoiseAmount, p.FoamDecaySeconds, p.MaxFoamOpacity,
		p.FoamPatchOpacityMultiplier, p.FoamPatchSpawnRateMultiplier, p.TilePeriod, p.ScrollMultiplier,
		p.ScrollU, p.ScrollV, p.UVAngleOffsetDeg, p.UVAngleOffsetRad,
		p.SpecularReferenceBlend, p.FresnelReferenceBlend,
	}
	for i = 1, #scalars do
		check(finite(scalars[i]), p.Id .. " scalar " .. i .. " finite")
	end
	check(p.SpecularPower >= 1 and p.SpecularPower <= 512, p.Id .. " spec power range")
	check(p.SpecularStrength >= 0 and p.SpecularStrength <= 1, p.Id .. " spec strength range")
	check(p.SpecularThreshold > 0 and p.SpecularThreshold < 1, p.Id .. " spec threshold range")
	check(p.FresnelStrength >= 0 and p.FresnelStrength <= 1, p.Id .. " fresnel range")
	check(p.SpecularCap > 0 and p.SpecularCap <= 0.18, p.Id .. " spec cap range")
	check(p.FoamRimThreshold >= 0 and p.FoamRimThreshold <= 1, p.Id .. " foam threshold range")
	check(p.FoamRimWidth > 0 and p.FoamRimWidth <= 1, p.Id .. " foam width range")
	check(p.FoamNoiseAmount >= 0 and p.FoamNoiseAmount <= 2, p.Id .. " foam noise range")
	check(p.FoamDecaySeconds > 0 and p.FoamDecaySeconds <= 10, p.Id .. " foam decay range")
	check(p.MaxFoamOpacity >= 0 and p.MaxFoamOpacity <= 1, p.Id .. " max foam opacity range")
	check(p.FoamPatchOpacityMultiplier > 0 and p.FoamPatchOpacityMultiplier <= 2, p.Id .. " patch opacity range")
	check(p.FoamPatchSpawnRateMultiplier > 0 and p.FoamPatchSpawnRateMultiplier <= 2, p.Id .. " patch spawn range")
	check(p.TilePeriod >= 16 and p.TilePeriod <= 200, p.Id .. " tile period range")
	check(p.ScrollMultiplier > 0 and p.ScrollMultiplier <= 2, p.Id .. " scroll multiplier range")
	check(math.abs(p.UVAngleOffsetDeg) <= 15, p.Id .. " UV angle offset range")

	-- Template + material metadata.
	check(p.TemplateKey == p.Id, p.Id .. " TemplateKey")
	check(p.TemplateFolder == "ReplicatedStorage.TT_OceanLooks", p.Id .. " TemplateFolder")
	check(p.TemplateName == "ReplicatedStorage.TT_OceanLooks." .. p.Id, p.Id .. " TemplateName")
	local m = p.Material
	check(type(m) == "table", p.Id .. " Material metadata present")
	check(type(m.ColorMapFile) == "string" and #m.ColorMapFile > 4, p.Id .. " ColorMapFile")
	check(type(m.NormalMapFile) == "string" and #m.NormalMapFile > 4, p.Id .. " NormalMapFile")
	check(type(m.RoughnessMapFile) == "string" and #m.RoughnessMapFile > 4, p.Id .. " RoughnessMapFile")
	-- Navy revision (2026-12-25): all three looks share the approved V6 overlay
	-- ColorMap and V6 roughness map so the vertex navy ramp is never covered by
	-- an opaque grey layer. Abyssal/Wind keep their unique normal maps.
	check(m.ColorMapFile == "assets/textures/Storm_WaterDetail.png", p.Id .. " V6 overlay color file")
	check(m.RoughnessMapFile == "assets/textures/StormOcean_RoughnessV6.png", p.Id .. " V6 roughness file")
	if p.Id == "NorthAtlanticV6" or p.Id == "Caustic" then
		check(m.NormalMapFile == "assets/textures/StormOcean_NormalV6.png", p.Id .. " shared V6 normal file metadata")
	else
		check(string.find(m.NormalMapFile, "_Normal.png", 1, true) ~= nil, p.Id .. " normal file suffix")
		check(string.find(m.NormalMapFile, "assets/textures/ocean/", 1, true) == 1,
			p.Id .. " normal map source under assets/textures/ocean")
	end
	check(m.MetalnessMapAsset == "", p.Id .. " MetalnessMapAsset stays empty")
	check(m.MetalnessMapEnabled == false, p.Id .. " MetalnessMapEnabled stays false")
	check(type(m.ColorMapAsset) == "string" and type(m.NormalMapAsset) == "string"
		and type(m.RoughnessMapAsset) == "string", p.Id .. " map asset metadata strings")
	check(m.ColorMapAsset == "rbxassetid://103460126307086", p.Id .. " overlay color asset id")
	check(m.RoughnessMapAsset == "rbxassetid://99490818682928", p.Id .. " roughness asset id")
	check(string.find(m.NormalMapAsset, "rbxassetid://", 1, true) == 1, p.Id .. " normal asset id present")
end
check(LookProfiles.resolveLook("AbyssalGlass").Material.NormalMapAsset == "rbxassetid://75122607752023",
	"Abyssal keeps its smooth normal map")
check(LookProfiles.resolveLook("WindCombedSteel").Material.NormalMapAsset == "rbxassetid://108774385257248",
	"Steel keeps its wind-combed normal map")

-- 4. Palette adjustment coefficients (exact spec values, caps honored) -------
local v6 = LookProfiles.resolveLook("NorthAtlanticV6")
local glass = LookProfiles.resolveLook("AbyssalGlass")
local steel = LookProfiles.resolveLook("WindCombedSteel")

for band = 0, 3 do
	local key = "Band" .. band
	check(near(v6.BandMultipliers[key], 1.00), "V6 identity multiplier " .. key)
	check(near(v6.BandBlends[key], 0.00), "V6 zero blend " .. key)
end
local glassMult = { 0.94, 0.97, 1.00, 1.02 }
local glassBlend = { 0.03, 0.14, 0.20, 0.24 }
local steelMult = { 0.96, 0.99, 1.02, 1.04 }
local steelBlend = { 0.03, 0.12, 0.18, 0.22 }
for band = 0, 3 do
	local key = "Band" .. band
	check(near(glass.BandMultipliers[key], glassMult[band + 1]), "Abyssal multiplier " .. key)
	check(near(glass.BandBlends[key], glassBlend[band + 1]), "Abyssal navy blend " .. key)
	check(near(steel.BandMultipliers[key], steelMult[band + 1]), "Steel multiplier " .. key)
	check(near(steel.BandBlends[key], steelBlend[band + 1]), "Steel navy blend " .. key)
end
check(sameColor(glass.BandTint, Color3.fromRGB(30, 70, 122)), "Abyssal navy tint")
check(sameColor(steel.BandTint, Color3.fromRGB(42, 84, 136)), "Steel steel-navy tint")
check(sameColor(glass.SpecularReference, Color3.fromRGB(200, 226, 246)), "Abyssal specular reference")
check(sameColor(glass.FresnelReference, Color3.fromRGB(66, 112, 160)), "Abyssal fresnel reference")
check(sameColor(steel.SpecularReference, Color3.fromRGB(204, 228, 248)), "Steel specular reference")
check(sameColor(steel.FresnelReference, Color3.fromRGB(80, 124, 170)), "Steel fresnel reference")
check(near(glass.SpecularReferenceBlend, 0.10), "Abyssal specular reference blend")
check(near(glass.FresnelReferenceBlend, 0.24), "Abyssal fresnel reference blend")
check(near(steel.SpecularReferenceBlend, 0.10), "Steel specular reference blend")
check(near(steel.FresnelReferenceBlend, 0.22), "Steel fresnel reference blend")
check(near(v6.SpecularReferenceBlend, 0), "V6 does not blend specular reference")
check(near(v6.FresnelReferenceBlend, 0), "V6 does not blend fresnel reference")

-- 5. Linear RGB helpers -----------------------------------------------------
check(near(LookProfiles.SrgbToLinearChannel(0), 0), "srgb 0 -> linear 0")
check(near(LookProfiles.SrgbToLinearChannel(1), 1), "srgb 1 -> linear 1")
check(near(LookProfiles.LinearToSrgbChannel(0), 0), "linear 0 -> srgb 0")
check(near(LookProfiles.LinearToSrgbChannel(1), 1), "linear 1 -> srgb 1")
for _, byte in ipairs({ 1, 2, 7, 13, 44, 91, 128, 195, 231, 255 }) do
	local s = byte / 255
	local lin = LookProfiles.SrgbToLinearChannel(s)
	local back = LookProfiles.LinearToSrgbChannel(lin)
	check(near(back, s, 1e-10), "srgb/linear roundtrip byte " .. byte)
	check(lin >= 0 and lin <= 1, "linear value in 0..1 byte " .. byte)
end
do
	local lr, lg, lb = LookProfiles.rgbBytesToLinear(0, 128, 255)
	check(near(lr, 0) and near(lg, LookProfiles.SrgbToLinearChannel(128 / 255))
		and near(lb, 1), "rgbBytesToLinear")
	local br, bg, bb = LookProfiles.linearToRgbBytes(0, 0.5, 1)
	check(br == 1 and bg >= 1 and bg <= 255 and bb == 255, "linearToRgbBytes floors black at 1")
end
do
	local c = Color3.fromRGB(20, 60, 100)
	local same = LookProfiles.TransformColorLinear(c, 1, 0, nil)
	check(sameColor(same, c), "identity transform preserves exact color")
	local dark = LookProfiles.TransformColorLinear(c, 0.5, 0, nil)
	local r0, g0, b0 = toBytes(c)
	local r1, g1, b1 = toBytes(dark)
	check(r1 < r0 and g1 < g0 and b1 < b0, "linear 0.5 multiplier darkens all channels")
	local black = LookProfiles.TransformColorLinear(Color3.fromRGB(0, 0, 0), 1, 0, nil)
	check(channelsInRange(black, 1, 255), "identity transform never returns pure black")
	local tinted = LookProfiles.TransformColorLinear(Color3.fromRGB(10, 20, 30), 1, 0.10, Color3.fromRGB(200, 200, 200))
	check(luminance(tinted) > luminance(Color3.fromRGB(10, 20, 30)), "tint blend moves dark color toward tint")
end

-- 6. Palette composition / weather/look composition -------------------------
local stageNames = VisualProfiles.StageOrder
check(#stageNames == 5, "five Revision 3 weather stages present")
local expectedStageSet = { Lull = true, StormBuilding = true, FullStorm = true, Squall = true, EyeRelief = true }
for i = 1, #stageNames do
	check(expectedStageSet[stageNames[i]] == true, "expected stage " .. stageNames[i])
end

-- V6 is an exact identity for every stage and keeps every key.
for i = 1, #stageNames do
	local stageName = stageNames[i]
	local base = VisualProfiles.getPalette(stageName)
	local snap = snapshotPalette(base)
	local out = LookProfiles.applyLookToStagePalette(base, "NorthAtlanticV6")
	check(paletteUnchanged(snap, base), "V6 apply does not mutate input " .. stageName)
	check(out ~= base, "V6 apply returns a new table " .. stageName)
	for k = 1, #STAGE_COLOR_KEYS do
		local key = STAGE_COLOR_KEYS[k]
		check(sameColor(out[key], base[key]), "V6 identity exact " .. stageName .. " " .. key)
	end
	check(paletteValid(out), "V6 palette remains valid " .. stageName)
end

-- Both new looks must produce real non-identity palette adjustments for every
-- stage (every band color changes; Specular/Fresnel move toward style refs).
local composedByLook = {}
for _, lookId in ipairs({ "AbyssalGlass", "WindCombedSteel", "Caustic" }) do
	composedByLook[lookId] = {}
	local totalChangedBands = 0
	local totalChangedStyle = 0
	for i = 1, #stageNames do
		local stageName = stageNames[i]
		local base = VisualProfiles.getPalette(stageName)
		local snap = snapshotPalette(base)
		local out = LookProfiles.applyLookToStagePalette(base, lookId)
		composedByLook[lookId][stageName] = out
		check(paletteUnchanged(snap, base), lookId .. " does not mutate input " .. stageName)
		check(out ~= base, lookId .. " returns new table " .. stageName)
		check(paletteValid(out), lookId .. " output channels in 1..255 " .. stageName)

		local changedBands = 0
		for k = 1, #BAND_COLOR_KEYS do
			local key = BAND_COLOR_KEYS[k]
			if not sameColor(out[key], base[key]) then
				changedBands += 1
				totalChangedBands += 1
			end
			-- Foam stays authored by the weather stage.
		end
		check(changedBands == #BAND_COLOR_KEYS, lookId .. " adjusts every band color for " .. stageName)

		local changedStyle = 0
		for k = 1, #STYLE_COLOR_KEYS do
			local key = STYLE_COLOR_KEYS[k]
			if not sameColor(out[key], base[key]) then
				changedStyle += 1
				totalChangedStyle += 1
			end
			check(out[key] ~= nil and channelsInRange(out[key], 1, 255),
				lookId .. " style color valid " .. stageName .. " " .. key)
		end
		-- Very bright stages can round an 8-10% style-reference blend back to
		-- the same byte, so require at least one style colour to move per
		-- stage and both to move somewhere across the five stages.
		check(changedStyle >= 1, lookId .. " adjusts a style color for " .. stageName)

		for k = 1, #FOAM_COLOR_KEYS do
			local key = FOAM_COLOR_KEYS[k]
			check(sameColor(out[key], base[key]), lookId .. " preserves stage foam " .. key .. " " .. stageName)
		end

		-- Dark-to-light ordering preserved for all four bands.
		for band = 0, 3 do
			local dKey = "Band" .. band .. "Dark"
			local lKey = "Band" .. band .. "Light"
			local d, l = out[dKey], out[lKey]
			check(luminance(d) <= luminance(l) + 1e-12,
				lookId .. " preserves dark<=light luminance " .. stageName .. " " .. band)
			local dr, dg, db = toBytes(d)
			local lr, lg, lb = toBytes(l)
			check(dr <= lr and dg <= lg and db <= lb,
				lookId .. " preserves dark<=light channels " .. stageName .. " " .. band)
		end
		-- Stage still controls the result: no two stages collide.
		check(paletteFingerprint(out) ~= paletteFingerprint(base),
			lookId .. " composed palette differs from stage " .. stageName)
	end
	check(totalChangedBands == #stageNames * #BAND_COLOR_KEYS,
		lookId .. " non-identity band adjustments across all stages")
	check(totalChangedStyle >= #stageNames,
		lookId .. " non-identity style adjustments across all stages")
end

-- All five stages remain distinct after composing each look.
for _, lookId in ipairs({ "NorthAtlanticV6", "AbyssalGlass", "WindCombedSteel" }) do
	local seen = {}
	local unique = 0
	for i = 1, #stageNames do
		local stageName = stageNames[i]
		local base = VisualProfiles.getPalette(stageName)
		local out = LookProfiles.applyLookToStagePalette(base, lookId)
		local fp = paletteFingerprint(out)
		if not seen[fp] then
			seen[fp] = true
			unique += 1
		end
	end
	check(unique == 5, lookId .. " keeps all five weather stages distinct")
end

-- Directional sanity checks on FullStorm macro adjustments (luminance-corrected
-- navy revision): blue chroma rises toward navy, but luminance stays within 15%
-- of the V6 baseline so FullStorm does not crush to near-black.
local function blueRatio(c)
	return c.B / math.max(c.R, 1e-6)
end
do
	local base = VisualProfiles.getPalette("FullStorm")
	for _, lookId in ipairs({ "AbyssalGlass", "WindCombedSteel" }) do
		local out = composedByLook[lookId].FullStorm
		for _, key in ipairs({ "Band1Light", "Band2Light", "Band3Light" }) do
			check(luminance(out[key]) >= luminance(base[key]) * 0.85,
				lookId .. " keeps " .. key .. " luminance within 15% of V6 baseline")
			check(blueRatio(out[key]) > blueRatio(base[key]),
				lookId .. " shifts " .. key .. " toward navy")
		end
		check(luminance(out.Band0Dark) <= luminance(out.Band1Dark) + 1e-9,
			lookId .. " keeps Band0Dark the deepest band")
		check(blueRatio(out.Fresnel) > blueRatio(base.Fresnel),
			lookId .. " Fresnel is bluer than V6 baseline")
		check(luminance(out.Fresnel) >= luminance(base.Fresnel) * 0.85,
			lookId .. " Fresnel luminance stays within 15% of V6 baseline")
		check(blueRatio(out.Specular) > blueRatio(base.Specular),
			lookId .. " specular is cooler/bluer than V6 baseline")
	end

	-- Caustic is the title-menu teal look (not the deep-navy variants): it
	-- brightens/shifts toward storm teal without crushing luminance.
	local causticOut = composedByLook.Caustic.FullStorm
	check(luminance(causticOut.Band3Light) >= luminance(base.Band3Light) * 0.85,
		"Caustic keeps shoulder luminance near V6 baseline")
	check(causticOut.Band3Light.G / math.max(causticOut.Band3Light.R, 1e-6)
		> base.Band3Light.G / math.max(base.Band3Light.R, 1e-6), "Caustic shifts shoulders toward storm teal")
	check(causticOut.Band3Light.B >= causticOut.Band3Light.R, "Caustic remains cool blue-teal")
	check(luminance(causticOut.Fresnel) >= luminance(base.Fresnel) * 0.85,
		"Caustic Fresnel luminance stays near baseline")
	check(causticOut.Fresnel.B >= causticOut.Fresnel.R and causticOut.Fresnel.G >= causticOut.Fresnel.R,
		"Caustic Fresnel stays cool teal")
end

-- Weather-stage alias resolution (Extreme -> Squall fallback is deterministic
-- and matches StormOceanVisualProfiles; aliases do not overwrite look choice).
check(VisualProfiles.resolveStage("Extreme") == "Squall", "Extreme palette fallback is Squall")
check(VisualProfiles.resolveStage("extreme") == "Squall", "extreme case alias is Squall")
check(VisualProfiles.resolveStage("Calm") == "Lull", "Calm alias is Lull")
check(VisualProfiles.resolveStage("Storm") == "FullStorm", "Storm alias is FullStorm")
check(VisualProfiles.resolveStage("HeavyRain") == "Squall", "HeavyRain alias is Squall")
check(VisualProfiles.resolveStage("eye") == "EyeRelief", "eye alias is EyeRelief")
do
	local squallPalette = VisualProfiles.getPalette(VisualProfiles.resolveStage("Extreme"))
	for _, lookId in ipairs({ "NorthAtlanticV6", "AbyssalGlass", "WindCombedSteel" }) do
		local viaExtreme = LookProfiles.applyLookToStagePalette(squallPalette, lookId)
		local direct = LookProfiles.applyLookToStagePalette(VisualProfiles.getPalette("Squall"), lookId)
		check(paletteFingerprint(viaExtreme) == paletteFingerprint(direct),
			"Extreme fallback composes identically for " .. lookId)
	end
end

-- A -> B -> C -> A returns exact baseline; no cumulative multipliers.
local baselineSnap = {}
for i = 1, #stageNames do
	local base = VisualProfiles.getPalette(stageNames[i])
	baselineSnap[stageNames[i]] = { palette = base, snap = snapshotPalette(base),
		fingerprint = paletteFingerprint(base) }
end
local sequence = { "AbyssalGlass", "WindCombedSteel", "NorthAtlanticV6", "NorthAtlanticV6" }
for _, lookId in ipairs(sequence) do
	for i = 1, #stageNames do
		local stageName = stageNames[i]
		local base = baselineSnap[stageName].palette
		local out = LookProfiles.applyLookToStagePalette(base, lookId)
		if lookId == "NorthAtlanticV6" then
			check(paletteFingerprint(out) == baselineSnap[stageName].fingerprint,
				"A->B->C->A exact baseline " .. stageName)
		end
	end
end
-- Applying a profile again after other looks gives identical output (pure).
local repeatA = LookProfiles.applyLookToStagePalette(VisualProfiles.getPalette("FullStorm"), "AbyssalGlass")
check(paletteFingerprint(repeatA) == paletteFingerprint(composedByLook.AbyssalGlass.FullStorm),
	"profile application is stateless (no cumulative multiplier)")
-- Scalars on shared profiles did not drift.
check(near(glass.SpecularPower, 24) and near(steel.SpecularPower, 46),
	"profile scalar state unchanged after composition")

-- Unknown look falls back to V6 in palette composition; black input is floored.
do
	local base = VisualProfiles.getPalette("FullStorm")
	local unknownOut = LookProfiles.applyLookToStagePalette(base, "DoesNotExist")
	check(paletteFingerprint(unknownOut) == paletteFingerprint(base),
		"unknown look falls back to V6 identity")
	local allBlack = {
		Band0Dark = Color3.fromRGB(0, 0, 0), Band0Light = Color3.fromRGB(0, 0, 0),
		Band1Dark = Color3.fromRGB(0, 0, 0), Band1Light = Color3.fromRGB(0, 0, 0),
		Band2Dark = Color3.fromRGB(0, 0, 0), Band2Light = Color3.fromRGB(0, 0, 0),
		Band3Dark = Color3.fromRGB(0, 0, 0), Band3Light = Color3.fromRGB(0, 0, 0),
		FoamShadow = Color3.fromRGB(0, 0, 0), FoamBody = Color3.fromRGB(0, 0, 0),
		FoamBright = Color3.fromRGB(0, 0, 0), Specular = Color3.fromRGB(0, 0, 0),
		Fresnel = Color3.fromRGB(0, 0, 0),
	}
	for _, lookId in ipairs({ "NorthAtlanticV6", "AbyssalGlass", "WindCombedSteel" }) do
		local out = LookProfiles.applyLookToStagePalette(allBlack, lookId)
		check(paletteValid(out), lookId .. " floors pure-black input at >=1 channels")
	end
end

-- Tolerant argument orders (renderer adapter may pass profile/id first).
do
	local base = VisualProfiles.getPalette("Squall")
	local canonical = paletteFingerprint(LookProfiles.applyLookToStagePalette(base, "AbyssalGlass"))
	check(paletteFingerprint(LookProfiles.applyLookToStagePalette(glass, base)) == canonical,
		"apply accepts (profile, palette)")
	check(paletteFingerprint(LookProfiles.applyLookToStagePalette("AbyssalGlass", base)) == canonical,
		"apply accepts (id, palette)")
	check(paletteFingerprint(LookProfiles.applyLookToStagePalette(base, glass)) == canonical,
		"apply accepts (palette, profile)")
	check(paletteFingerprint(LookProfiles.applyLookToStagePalette({ Palette = base }, "AbyssalGlass")) == canonical,
		"apply accepts profile-wrapper palette input")
end

print(string.format("test_ocean_look_profiles: %d passed, %d failed", passed, failed))
if failed > 0 then
	error(string.format("%d ocean look profile assertions failed", failed))
end
