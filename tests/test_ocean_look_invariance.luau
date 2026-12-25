-- Pure Lune regression test for Revision 4 Section 59.2 (wave-sampler
-- invariance under material look selection) and Section 59.1 (look profile /
-- weather stage composition is non-cumulative and never overwrites the
-- selected look id). OceanLooksR2 finding 9.
-- Run: lune run tests/test_ocean_look_invariance.luau

local roblox = require("@lune/roblox")
Color3 = roblox.Color3
Vector3 = roblox.Vector3
Vector2 = roblox.Vector2
CFrame = roblox.CFrame

local CLOCK = 1000.0
local workspaceMock = {
	attrs = {},
	GlobalWind = Vector3.new(1, 0, 0),
}
function workspaceMock:GetServerTimeNow()
	return CLOCK
end
function workspaceMock:GetAttribute(name)
	return self.attrs[name]
end
function workspaceMock:SetAttribute(name, value)
	self.attrs[name] = value
end
function workspaceMock:FindFirstChild(_name)
	return nil
end
workspace = workspaceMock
Workspace = workspaceMock
game = {
	GetService = function(_, name)
		if name == "Workspace" then
			return workspaceMock
		end
		return {}
	end,
}
script = {}
Random = {
	new = function()
		return {
			NextNumber = function(_, a, b)
				if a ~= nil and b ~= nil then
					return (a + b) * 0.5
				end
				return 0.5
			end,
		}
	end,
}

local Profiles = require("../src/shared/SeaStateProfiles")
local Controller = require("../src/shared/SeaStateController")
Controller.setProfiles(Profiles)
Controller.setClock(function()
	return CLOCK
end)

local OceanWaves = require("../src/shared/OceanWaves")
local Config = require("../src/water/StormOceanConfig")
Config.SeaStateProfiles = Profiles
Config.SeaStateController = Controller
Controller.clearRareSet()
Controller.setEscalationConfig({
	Enabled = false,
	CooldownSeconds = 180,
	JitterSeconds = 45,
	Rarity = 0.65,
	AttackSeconds = 6,
	HoldSeconds = 8,
	ReleaseSeconds = 14,
	Boost = 0.42,
})

local StormWaveSet = require("../src/water/StormWaveSet")
local WaterSurfaceSampler = require("../src/shared/WaterSurfaceSampler")
local LookProfiles = require("../src/water/StormOceanLookProfiles")
local VisualProfiles = require("../src/water/StormOceanVisualProfiles")
local rendererOk, OceanRenderer = pcall(require, "../src/water/StormOceanRenderer")
assert(rendererOk, "StormOceanRenderer failed to compile: " .. tostring(OceanRenderer))
local foamOk, StormFoamVfx = pcall(require, "../src/client/StormFoamVfx")
assert(foamOk, "StormFoamVfx failed to compile: " .. tostring(StormFoamVfx))
local wakeOk, ShipWakeController = pcall(require, "../src/ship/ShipWakeController")
assert(wakeOk, "ShipWakeController failed to compile: " .. tostring(ShipWakeController))

-- Existing sampler/parity tolerance (test_surface_state_parity / sea-state).
local SAMPLER_TOL = 1e-9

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
	return type(a) == "number" and type(b) == "number" and math.abs(a - b) <= (eps or SAMPLER_TOL)
end
local function finite(x)
	return type(x) == "number" and x == x and x ~= math.huge and x ~= -math.huge
end

-- ---------------------------------------------------------------------------
-- Deterministic physical sea state (baseline captured before any look code)
-- ---------------------------------------------------------------------------
local function setStateInstant(name)
	Controller.setState(name, 0, CLOCK)
	Controller.update(CLOCK)
end
setStateInstant("VeryRough")
CLOCK = 1000.0
Controller.setState("VeryRough", 0, CLOCK)
Controller.update(CLOCK)

local waveSet = StormWaveSet.create(OceanWaves, Config, "stormy")
waveSet.stateSync(CLOCK, true)
waveSet._stateSyncLocked = true

WaterSurfaceSampler.reset()
WaterSurfaceSampler.configure({
	waveSet = waveSet,
	gatePosition = Vector3.new(-420, 0, 270),
	gateLook = Vector3.new(0, 0, -1),
	caveWaterY = 0,
	transitionLength = 20,
	meanWaterLevel = 0,
	currentVelocity = Vector3.zero,
})

local POINTS = {
	-- Fixed storm-field points spanning the playable open-ocean area.
	{ x = -600.0, z = -500.0 },
	{ x = -450.0, z = -400.0 },
	{ x = -300.0, z = -250.0 },
	{ x = -150.0, z = -100.0 },
	{ x = 0.0, z = 0.0 },
	{ x = 150.0, z = 50.0 },
	{ x = 300.0, z = -250.0 },
	{ x = 600.0, z = -500.0 },
	{ x = -600.0, z = 0.0 },
	{ x = -300.0, z = 50.0 },
	{ x = 0.0, z = -250.0 },
	{ x = 300.0, z = 50.0 },
	{ x = 600.0, z = 0.0 },
	{ x = 12.5, z = -40.25 },
	{ x = -130.75, z = 85.5 },
	{ x = 210.0, z = 160.0 },
	{ x = -310.5, z = -220.125 },
	{ x = -420.0, z = 240.0 },
	{ x = 64.0, z = 260.0 }, -- waterfall transition blend
	{ x = -360.0, z = 300.0 }, -- cave still pool
}
local TIME_OFFSETS = { 0.0, 5.5, 12.3, 16.045, 24.0 }

local function putScalar(map, key, value)
	assert(finite(value), "non-finite snapshot value " .. key .. ": " .. tostring(value))
	map[key] = value
end
local function putVec(map, key, vec)
	putScalar(map, key .. ".X", vec.X)
	putScalar(map, key .. ".Y", vec.Y)
	putScalar(map, key .. ".Z", vec.Z)
end

local oceanScratch = OceanWaves.newSampleTable()
local samplerScratch = {}

local function captureSamplerOutputs(map)
	for pi = 1, #POINTS do
		local point = POINTS[pi]
		for ti = 1, #TIME_OFFSETS do
			local t = CLOCK + TIME_OFFSETS[ti]
			local key = string.format("p%d@t%.2f", pi, TIME_OFFSETS[ti])

			-- Raw Lagrangian OceanWaves sampleInto output.
			OceanWaves.sampleInto(oceanScratch, waveSet, point.x, point.z, t)
			local p = key .. "|ocean"
			putScalar(map, p .. ".baseX", oceanScratch.baseX)
			putScalar(map, p .. ".baseZ", oceanScratch.baseZ)
			putScalar(map, p .. ".displacementX", oceanScratch.x - point.x)
			putScalar(map, p .. ".displacementZ", oceanScratch.z - point.z)
			putScalar(map, p .. ".height", oceanScratch.y)
			putVec(map, p .. ".normal", oceanScratch.normal)
			putVec(map, p .. ".tangent", oceanScratch.tangent)
			putVec(map, p .. ".bitangent", oceanScratch.bitangent)
			putVec(map, p .. ".velocity", oceanScratch.velocity)
			putScalar(map, p .. ".jacobian", oceanScratch.jacobian)
			putScalar(map, p .. ".compression", 1.0 - oceanScratch.jacobian)
			putScalar(map, p .. ".foamSource", oceanScratch.foamSource)
			putScalar(map, p .. ".breaking", oceanScratch.breaking)
			putScalar(map, p .. ".foamMask", oceanScratch.foamMask)
			putScalar(map, p .. ".depth", oceanScratch.depth)
			putScalar(map, p .. ".residual", oceanScratch.residual)
			putScalar(map, p .. ".heightConfidence", oceanScratch.heightConfidence)

			-- Shared WaterSurfaceSampler path (Eulerian + cave/transition blend).
			local worldPos = Vector3.new(point.x, 0, point.z)
			local sample = WaterSurfaceSampler.sample(worldPos, t, samplerScratch)
			local sp = key .. "|sampler"
			putScalar(map, sp .. ".height", sample.Height)
			putVec(map, sp .. ".normal", sample.Normal)
			putVec(map, sp .. ".velocity", sample.Velocity)
			putScalar(map, sp .. ".compression", sample.Compression)
			putScalar(map, sp .. ".breaking", sample.Breaking)
			putScalar(map, sp .. ".breakingPotential", sample.BreakingPotential)
			putScalar(map, sp .. ".foamMask", sample.FoamMask)
			putScalar(map, sp .. ".valid", if sample.Valid then 1.0 else 0.0)
		end
	end
end

local SEA_STATE_KEYS = {
	"LongSwell", "CrossSwell", "WindSea", "Chop", "Foam",
	"BreakThreshold", "WindMultiplier", "SteepnessBudget",
	"MaxComponentSteepness", "RareStrength", "RareBoost", "WindSeaScale",
}

local function captureWaveAndSeaState(map)
	putScalar(map, "waveField.waveCount", waveSet.waveCount)
	putScalar(map, "waveField.spectrumHs", waveSet.spectrumHs)
	putScalar(map, "waveField.baseHs", waveSet.baseHs)
	putScalar(map, "waveField.steepnessSum", waveSet.steepnessSum)
	putScalar(map, "waveField.maxAmplitude", waveSet.maxAmplitude)
	putScalar(map, "waveField.minWavelength", waveSet.minWavelength)
	putScalar(map, "waveField.maxWavelength", waveSet.maxWavelength)
	putScalar(map, "waveField.totalAmplitude", waveSet.totalAmplitude)
	putScalar(map, "waveField.config.foamThreshold", waveSet.config.foamThreshold)
	putScalar(map, "waveField.config.foamMultiplier", waveSet.config.foamMultiplier or 1)
	putScalar(map, "waveField.config.actualSteepnessSum", waveSet.config.actualSteepnessSum)
	putScalar(map, "waveField.config.targetHs", waveSet.config.targetHs)
	for i = 1, #waveSet._waves do
		local w = waveSet._waves[i]
		local p = "wave." .. i
		putScalar(map, p .. ".amplitude", w.amplitude)
		putScalar(map, p .. ".steepness", w.steepness)
		putScalar(map, p .. ".phase", w.phase)
		putScalar(map, p .. ".wavelength", w.wavelength)
		putScalar(map, p .. ".angularFrequency", w.angularFrequency)
		putScalar(map, p .. ".wavenumber", w.wavenumber)
		putScalar(map, p .. ".directionX", w.directionX)
		putScalar(map, p .. ".directionZ", w.directionZ)
		if w.packet ~= nil then
			local pk = w.packet
			putScalar(map, p .. ".packet.s0", pk.s0)
			putScalar(map, p .. ".packet.u0", pk.u0)
			putScalar(map, p .. ".packet.sigmaAlong", pk.sigmaAlong)
			putScalar(map, p .. ".packet.sigmaCross", pk.sigmaCross)
			putScalar(map, p .. ".packet.groupSpeed", pk.groupSpeed)
			putScalar(map, p .. ".packet.wrapLength", pk.wrapLength)
		end
	end
	local state = Controller.getStateAt(CLOCK)
	for ki = 1, #SEA_STATE_KEYS do
		local key = SEA_STATE_KEYS[ki]
		local value = state[key]
		if type(value) ~= "number" then
			value = Controller.getWindSeaScale(CLOCK)
		end
		putScalar(map, "seaState." .. key, value)
	end
end

local function capturePhysicalField()
	local map = {}
	captureSamplerOutputs(map)
	captureWaveAndSeaState(map)
	return map
end

local invarianceStats = {
	comparisons = 0,
	fields = 0,
	maxDiff = 0,
	maxKey = "",
	maxLabel = "",
}

local function comparePhysicalField(baseline, current, label)
	local maxDiff, maxKey = 0, ""
	local mismatchCount = 0
	local firstMismatch = nil
	local fields = 0
	for key, baseVal in pairs(baseline) do
		local curVal = current[key]
		fields += 1
		if type(curVal) ~= "number" then
			mismatchCount += 1
			firstMismatch = firstMismatch or (key .. " missing")
		else
			local diff = math.abs(curVal - baseVal)
			if diff > maxDiff then
				maxDiff = diff
				maxKey = key
			end
			if diff > SAMPLER_TOL then
				mismatchCount += 1
				firstMismatch = firstMismatch or string.format("%s: %.12g vs %.12g (diff %.3g)", key, baseVal, curVal, diff)
			end
		end
	end
	for key in pairs(current) do
		if baseline[key] == nil then
			mismatchCount += 1
			firstMismatch = firstMismatch or ("unexpected field " .. key)
		end
	end
	check(mismatchCount == 0, string.format("%s physical field invariant (%d fields, %d mismatches, max |diff| %.3g at %s%s)",
		label, fields, mismatchCount, maxDiff, maxKey,
		if firstMismatch ~= nil then "; first: " .. firstMismatch else ""))
	invarianceStats.comparisons += 1
	invarianceStats.fields += fields
	if maxDiff > invarianceStats.maxDiff then
		invarianceStats.maxDiff = maxDiff
		invarianceStats.maxKey = maxKey
		invarianceStats.maxLabel = label
	end
	return maxDiff, firstMismatch
end

local baselineField = capturePhysicalField()

-- Baseline sanity: we captured non-trivial displaced water, velocity, foam and
-- breaking, otherwise the invariance check would be vacuous.
do
	local sawDisplacement, sawVelocity, sawCompression, sawFoam, sawBreaking = false, false, false, false, false
	for key, value in pairs(baselineField) do
		if string.find(key, ".height$") or string.find(key, "displacement") then
			if math.abs(value) > 1e-4 then
				sawDisplacement = true
			end
		end
		if string.find(key, "velocity") and math.abs(value) > 1e-4 then
			sawVelocity = true
		end
		if string.find(key, "jacobian$") and value < 0.99 then
			sawCompression = true
		end
		if string.find(key, "foamSource$") or string.find(key, "foamMask$") then
			if value > 1e-4 then
				sawFoam = true
			end
		end
		if string.find(key, "breaking$") and value > 1e-4 then
			sawBreaking = true
		end
	end
	check(sawDisplacement, "baseline sampler captured nonzero height/displacement")
	check(sawVelocity, "baseline sampler captured nonzero velocity")
	check(sawCompression, "baseline sampler captured crest compression (J < 0.99)")
	check(sawFoam, "baseline sampler captured nonzero foam source/mask")
	check(sawBreaking, "baseline sampler captured nonzero breaking field")
	check(waveSet.waveCount == 20, "baseline stormy wave set has 20 components")
end

-- ---------------------------------------------------------------------------
-- Profile / palette helpers and pure renderer look-scalar fixtures
-- ---------------------------------------------------------------------------
local PALETTE_COLOR_KEYS = {
	"Band0Dark", "Band0Light", "Band1Dark", "Band1Light",
	"Band2Dark", "Band2Light", "Band3Dark", "Band3Light",
	"FoamShadow", "FoamBody", "FoamBright", "Specular", "Fresnel",
	"FoamWhite",
}

local function colorKey(c)
	return string.format("%d,%d,%d",
		math.floor(c.R * 255 + 0.5),
		math.floor(c.G * 255 + 0.5),
		math.floor(c.B * 255 + 0.5))
end
local function paletteFingerprint(p)
	local parts = {}
	for i = 1, #PALETTE_COLOR_KEYS do
		local key = PALETTE_COLOR_KEYS[i]
		local c = p[key]
		if c ~= nil then
			parts[#parts + 1] = key .. "=" .. colorKey(c)
		end
	end
	return table.concat(parts, "|")
end
local function paletteValid(p)
	if type(p) ~= "table" then
		return false
	end
	for i = 1, #PALETTE_COLOR_KEYS do
		local c = p[PALETTE_COLOR_KEYS[i]]
		if c ~= nil then
			if not (finite(c.R) and finite(c.G) and finite(c.B)) then
				return false
			end
			if c.R < 0 or c.R > 1 or c.G < 0 or c.G > 1 or c.B < 0 or c.B > 1 then
				return false
			end
		end
	end
	-- All 13 authored stage keys must remain present.
	for i = 1, 13 do
		if p[PALETTE_COLOR_KEYS[i]] == nil then
			return false
		end
	end
	return true
end

local PROFILE_SCALAR_KEYS = {
	"SpecularPower", "SpecularStrength", "SpecularThreshold", "FresnelStrength", "SpecularCap",
	"FoamRimThreshold", "FoamRimWidth", "FoamNoiseAmount", "FoamDecaySeconds", "MaxFoamOpacity",
	"FoamPatchOpacityMultiplier", "FoamPatchSpawnRateMultiplier",
	"TilePeriod", "ScrollMultiplier", "ScrollU", "ScrollV",
	"UVAngleOffsetDeg", "UVAngleOffsetRad",
	"SpecularReferenceBlend", "FresnelReferenceBlend",
}
local PROFILE_COLOR_KEYS = { "BandTint", "SpecularReference", "FresnelReference" }

local function captureProfile(p)
	local snap = {
		Id = p.Id,
		DisplayName = p.DisplayName,
		Label = p.Label,
		IsDefault = p.IsDefault,
		TemplateKey = p.TemplateKey,
		TemplateFolder = p.TemplateFolder,
		TemplateName = p.TemplateName,
	}
	for i = 1, #PROFILE_SCALAR_KEYS do
		local key = PROFILE_SCALAR_KEYS[i]
		snap[key] = p[key]
	end
	for i = 1, #PROFILE_COLOR_KEYS do
		local key = PROFILE_COLOR_KEYS[i]
		snap[key] = colorKey(p[key])
	end
	for band = 0, 3 do
		local key = "Band" .. band
		snap["Multiplier." .. key] = p.BandMultipliers[key]
		snap["Blend." .. key] = p.BandBlends[key]
	end
	for k, v in pairs(p.Material) do
		snap["Material." .. k] = v
	end
	return snap
end

local function compareProfile(baseline, current, label)
	local mismatches = 0
	for key, baseVal in pairs(baseline) do
		local curVal = current[key]
		if type(baseVal) == "number" then
			if type(curVal) ~= "number" or math.abs(curVal - baseVal) > 1e-12 then
				mismatches += 1
				check(false, string.format("%s profile drift %s: %.12g vs %.12g", label, key, baseVal, curVal or 0 / 0))
			end
		elseif curVal ~= baseVal then
			mismatches += 1
			check(false, string.format("%s profile drift %s: %s vs %s", label, key, tostring(baseVal), tostring(curVal)))
		end
	end
	if mismatches == 0 then
		check(true, label .. " profile values exact baseline")
	end
end

local EXPECTED_RENDERER_SCALARS = {
	NorthAtlanticV6 = {
		SpecPower = 36, SpecStrength = 0.09, SpecThreshold = 0.78, FresnelStrength = 0.10,
		FoamRimThreshold = 0.70, FoamRimWidth = 0.40, FoamNoiseAmount = 0.36, FoamDecay = 5.0,
		MaxFoamOpacity = 0.80, SpecCap = 0.18, TilePeriod = 70, ScrollMult = 1.00,
		UVAngleOffsetDeg = 0, PatchOpacity = 1.00, PatchSpawn = 1.00,
		FoamOpacity = 1.00, FoamSpawn = 1.00,
	},
	AbyssalGlass = {
		SpecPower = 24, SpecStrength = 0.12, SpecThreshold = 0.70, FresnelStrength = 0.12,
		FoamRimThreshold = 0.76, FoamRimWidth = 0.46, FoamNoiseAmount = 0.18, FoamDecay = 6.0,
		MaxFoamOpacity = 0.62, SpecCap = 0.16, TilePeriod = 92, ScrollMult = 0.72,
		UVAngleOffsetDeg = 4, PatchOpacity = 0.78, PatchSpawn = 0.72,
		FoamOpacity = 0.78, FoamSpawn = 0.72,
	},
	WindCombedSteel = {
		SpecPower = 46, SpecStrength = 0.105, SpecThreshold = 0.77, FresnelStrength = 0.09,
		FoamRimThreshold = 0.66, FoamRimWidth = 0.34, FoamNoiseAmount = 0.50, FoamDecay = 4.4,
		MaxFoamOpacity = 0.88, SpecCap = 0.17, TilePeriod = 54, ScrollMult = 1.16,
		UVAngleOffsetDeg = 0, PatchOpacity = 1.12, PatchSpawn = 1.18,
		FoamOpacity = 1.12, FoamSpawn = 1.18,
	},
	Caustic = {
		SpecPower = 32, SpecStrength = 0.10, SpecThreshold = 0.74, FresnelStrength = 0.14,
		FoamRimThreshold = 0.68, FoamRimWidth = 0.40, FoamNoiseAmount = 0.40, FoamDecay = 5.0,
		MaxFoamOpacity = 0.85, SpecCap = 0.18, TilePeriod = 44, ScrollMult = 1.00,
		UVAngleOffsetDeg = 0, PatchOpacity = 1.00, PatchSpawn = 1.00,
		FoamOpacity = 1.00, FoamSpawn = 1.00,
	},
}

local EXPECTED_WAKE_SCALARS = {
	NorthAtlanticV6 = {
		OpacityMultiplier = 1.00, WidthScale = 1.00, LengthScale = 1.00,
		Fragment = 1.00, LifeScale = 1.00, SpawnIntervalScale = 1.00,
	},
	AbyssalGlass = {
		OpacityMultiplier = 0.72, WidthScale = 0.84, LengthScale = 0.94,
		Fragment = 0.86, LifeScale = 1.08, SpawnIntervalScale = 1.12,
	},
	WindCombedSteel = {
		OpacityMultiplier = 1.12, WidthScale = 1.04, LengthScale = 1.03,
		Fragment = 1.35, LifeScale = 0.84, SpawnIntervalScale = 0.92,
	},
	Caustic = {
		OpacityMultiplier = 1.00, WidthScale = 1.00, LengthScale = 1.00,
		Fragment = 1.00, LifeScale = 1.00, SpawnIntervalScale = 1.00,
	},
}

local function newMockRenderer(lookId)
	local profile = assert(LookProfiles.resolveLook(lookId), "mock renderer unknown look " .. tostring(lookId))
	local fullStorm = VisualProfiles.getPalette("FullStorm")
	local mock = {
		Config = Config,
		VisualProfiles = VisualProfiles,
		FallbackPalette = fullStorm,
		StageBlendSeconds = Config.StagePaletteBlendSeconds or 1.0,
		ActiveStageProfile = "FullStorm",
		StageTargetName = "FullStorm",
		StageFromName = "FullStorm",
		StageToName = "FullStorm",
		StageFromPalette = fullStorm,
		StageToPalette = fullStorm,
		StageBlend = 1,
		ActiveLookId = profile.Id,
		LookId = profile.Id,
		LookProfile = profile,
		LookProfiles = LookProfiles,
		RampLUT = table.create(256),
		FoamLUT = table.create(16),
		_paletteDirty = true,
	}
	setmetatable(mock, { __index = OceanRenderer })
	OceanRenderer._applyLookScalars(mock, profile)
	OceanRenderer._setStage(mock, "FullStorm", true)
	OceanRenderer._refreshPaletteLUTs(mock)
	return mock
end

local stageNames = VisualProfiles.StageOrder
local lookIds = LookProfiles.listLookIds()
check(#stageNames == 5, "five Revision 3 weather stages present")
check(#lookIds == 4, "exactly four canonical look ids")
check(lookIds[1] == "NorthAtlanticV6" and lookIds[2] == "AbyssalGlass" and lookIds[3] == "WindCombedSteel" and lookIds[4] == "Caustic",
	"look list order is NorthAtlanticV6 -> AbyssalGlass -> WindCombedSteel -> Caustic")
check(LookProfiles.DefaultLookId == "NorthAtlanticV6", "default look id remains NorthAtlanticV6")

-- Baseline snapshots of profiles, stage palettes and renderer config.
local baselinePalettes = {}
for i = 1, #stageNames do
	local stageName = stageNames[i]
	local palette = VisualProfiles.getPalette(stageName)
	baselinePalettes[stageName] = {
		palette = palette,
		fingerprint = paletteFingerprint(palette),
	}
end
local baselineProfiles = {}
for i = 1, #lookIds do
	baselineProfiles[lookIds[i]] = captureProfile(LookProfiles.resolveLook(lookIds[i]))
end
local baselineCausticScrollU = Config.CausticOverlay.ScrollU
local baselineCausticScrollV = Config.CausticOverlay.ScrollV
local baselineCausticTile = Config.CausticOverlay.TilePeriod
local baselineConfigSpecPower = Config.SpecularPower
local baselineConfigFoamThreshold = Config.FoamSourceThreshold

-- ---------------------------------------------------------------------------
-- 1. Apply every look over every stage + transitions; call pure renderer-look
--    scalar paths; resample physical field after each look selection.
-- ---------------------------------------------------------------------------
local firstComposition = {}
for i = 1, #lookIds do
	local lookId = lookIds[i]
	firstComposition[lookId] = {}
	local profile = LookProfiles.resolveLook(lookId)
	local expected = EXPECTED_RENDERER_SCALARS[lookId]

	for si = 1, #stageNames do
		local stageName = stageNames[si]
		local base = VisualProfiles.getPalette(stageName)
		local baseFp = baselinePalettes[stageName].fingerprint
		local out = LookProfiles.applyLookToStagePalette(base, lookId)
		check(paletteFingerprint(base) == baseFp, lookId .. " palette apply does not mutate stage " .. stageName)
		check(out ~= base, lookId .. " palette apply returns a new table " .. stageName)
		check(paletteValid(out), lookId .. " composed palette valid " .. stageName)
		local viaProfile = LookProfiles.applyLookToStagePalette(base, profile)
		check(paletteFingerprint(viaProfile) == paletteFingerprint(out),
			lookId .. " id/profile apply parity " .. stageName)
		firstComposition[lookId][stageName] = paletteFingerprint(out)
		if lookId == "NorthAtlanticV6" then
			check(firstComposition[lookId][stageName] == baseFp,
				"V6 identity preserves authored stage palette " .. stageName)
		else
			check(firstComposition[lookId][stageName] ~= baseFp,
				lookId .. " adjusts authored stage palette " .. stageName)
		end
	end

	-- Palette transitions between adjacent weather stages also compose cleanly.
	for si = 1, #stageNames do
		local a = VisualProfiles.getPalette(stageNames[si])
		local b = VisualProfiles.getPalette(stageNames[(si % #stageNames) + 1])
		local blendAlphas = { 0.25, 0.5, 0.75 }
		for ai = 1, #blendAlphas do
			local t = blendAlphas[ai]
			local blended = VisualProfiles.blendPalettes(a, b, t)
			local out = LookProfiles.applyLookToStagePalette(blended, lookId)
			check(paletteValid(out),
				string.format("%s valid over %s->%s blend %.2f", lookId, stageNames[si], stageNames[(si % #stageNames) + 1], t))
		end
	end

	-- Renderer look-related pure scalars (plain mock self; no renderer instance).
	local mockScalars = { Config = Config }
	OceanRenderer._applyLookScalars(mockScalars, profile)
	check(near(mockScalars.SpecPower, expected.SpecPower, 1e-12), lookId .. " renderer SpecPower")
	check(near(mockScalars.SpecStrength, expected.SpecStrength, 1e-12), lookId .. " renderer SpecStrength")
	check(near(mockScalars.SpecThreshold, expected.SpecThreshold, 1e-12), lookId .. " renderer SpecThreshold")
	check(near(mockScalars.FresnelStrength, expected.FresnelStrength, 1e-12), lookId .. " renderer FresnelStrength")
	check(near(mockScalars.FoamRimThreshold, expected.FoamRimThreshold, 1e-12), lookId .. " renderer FoamRimThreshold")
	check(near(mockScalars.FoamRimWidth, expected.FoamRimWidth, 1e-12), lookId .. " renderer FoamRimWidth")
	check(near(mockScalars.FoamNoiseAmount, expected.FoamNoiseAmount, 1e-12), lookId .. " renderer FoamNoiseAmount")
	check(near(mockScalars.FoamDecay, expected.FoamDecay, 1e-12), lookId .. " renderer FoamDecay")
	check(near(mockScalars.MaxFoamOpacity, expected.MaxFoamOpacity, 1e-12), lookId .. " renderer MaxFoamOpacity")
	check(near(mockScalars.SpecCap, expected.SpecCap, 1e-12), lookId .. " renderer SpecCap")
	check(near(mockScalars.CausticCfg.TilePeriod, expected.TilePeriod, 1e-12), lookId .. " renderer UV TilePeriod")
	check(near(mockScalars.CausticCfg.ScrollU, LookProfiles.BaseScrollU * expected.ScrollMult, 1e-12),
		lookId .. " renderer UV ScrollU")
	check(near(mockScalars.CausticCfg.ScrollV, LookProfiles.BaseScrollV * expected.ScrollMult, 1e-12),
		lookId .. " renderer UV ScrollV")
	check(near(mockScalars.UVAngleOffsetDeg, expected.UVAngleOffsetDeg, 1e-12), lookId .. " renderer UVAngleOffsetDeg")
	check(near(mockScalars.FoamPatchOpacityMultiplier, expected.PatchOpacity, 1e-12),
		lookId .. " renderer foam patch opacity multiplier")
	check(near(mockScalars.FoamPatchSpawnRateMultiplier, expected.PatchSpawn, 1e-12),
		lookId .. " renderer foam patch spawn multiplier")

	-- Pure pooled foam/wake style scalars (no Instance/constructor required).
	local foamStyle = StormFoamVfx.resolveLookStyle(profile)
	check(foamStyle.LookId == lookId, lookId .. " foam style look id")
	check(near(foamStyle.OpacityMultiplier, expected.FoamOpacity, 1e-12), lookId .. " foam style opacity")
	check(near(foamStyle.SpawnRateMultiplier, expected.FoamSpawn, 1e-12), lookId .. " foam style spawn")

	local fullStormBody = VisualProfiles.getPalette("FullStorm").FoamBody
	local wakeStyle = ShipWakeController.resolveLookStyle(profile, fullStormBody)
	local expectedWake = EXPECTED_WAKE_SCALARS[lookId]
	check(wakeStyle.LookId == lookId, lookId .. " wake style look id")
	check(near(wakeStyle.OpacityMultiplier, expectedWake.OpacityMultiplier, 1e-12), lookId .. " wake opacity")
	check(near(wakeStyle.WidthScale, expectedWake.WidthScale, 1e-12), lookId .. " wake width scale")
	check(near(wakeStyle.LengthScale, expectedWake.LengthScale, 1e-12), lookId .. " wake length scale")
	check(near(wakeStyle.Fragment, expectedWake.Fragment, 1e-12), lookId .. " wake fragment")
	check(near(wakeStyle.LifeScale, expectedWake.LifeScale, 1e-12), lookId .. " wake life scale")
	check(near(wakeStyle.SpawnIntervalScale, expectedWake.SpawnIntervalScale, 1e-12), lookId .. " wake spawn interval")
	if lookId == "NorthAtlanticV6" then
		check(colorKey(wakeStyle.Tint) == "205,216,221", "V6 wake tint exact baseline")
	else
		check(colorKey(wakeStyle.Tint) ~= "205,216,221", lookId .. " wake tint differs from V6 baseline")
	end

	-- Resample identical points/times after selecting this look.
	local afterLookField = capturePhysicalField()
	comparePhysicalField(baselineField, afterLookField, "after selecting " .. lookId)
end

-- Applying look scalars/compositions must not mutate shared config tables.
check(near(Config.CausticOverlay.ScrollU, baselineCausticScrollU, 1e-12), "Config CausticOverlay.ScrollU unchanged")
check(near(Config.CausticOverlay.ScrollV, baselineCausticScrollV, 1e-12), "Config CausticOverlay.ScrollV unchanged")
check(near(Config.CausticOverlay.TilePeriod, baselineCausticTile, 1e-12), "Config CausticOverlay.TilePeriod unchanged")
check(near(Config.SpecularPower, baselineConfigSpecPower, 1e-12), "Config.SpecularPower unchanged")
check(near(Config.FoamSourceThreshold, baselineConfigFoamThreshold, 1e-12), "Config.FoamSourceThreshold unchanged")

-- ---------------------------------------------------------------------------
-- 2. Weather-stage transitions never overwrite the selected look id.
-- ---------------------------------------------------------------------------
local stageTransitionPaths = {
	{ "Squall", "EyeRelief", "Lull", "StormBuilding", "FullStorm" },
	{ "Extreme", "Calm", "Storm", "HeavyRain", "FullStorm" }, -- director aliases
}
for li = 1, #lookIds do
	local lookId = lookIds[li]
	for pi = 1, #stageTransitionPaths do
		local path = stageTransitionPaths[pi]
		local mock = newMockRenderer(lookId)
		check(mock.LookId == lookId and mock.ActiveLookId == lookId and mock.LookProfile.Id == lookId,
			lookId .. " mock renderer initialized with look id")

		for si = 1, #path do
			local requested = path[si]
			local expectedStage = VisualProfiles.resolveStage(requested)
			local switched = OceanRenderer._setStage(mock, requested, false)
			check(switched == true or mock.StageToName == expectedStage,
				lookId .. " stage switch accepted " .. requested)
			check(mock.LookId == lookId and mock.ActiveLookId == lookId and mock.LookProfile.Id == lookId,
				lookId .. " look id preserved at start of transition " .. requested)
			check(mock.StageToName == expectedStage and mock.ActiveStageProfile == expectedStage,
				lookId .. " stage resolved to " .. expectedStage .. " for " .. requested)

			local steps = 4
			for step = 1, steps do
				OceanRenderer._advanceStageBlend(mock, mock.StageBlendSeconds / steps)
				OceanRenderer._refreshPaletteLUTs(mock)
				check(mock.LookId == lookId and mock.ActiveLookId == lookId and mock.LookProfile.Id == lookId,
					lookId .. " look id preserved during transition to " .. expectedStage .. " step " .. step)
				local expectedPalette = LookProfiles.applyLookToStagePalette(mock.StageCurrentRawPalette, lookId)
				check(paletteFingerprint(mock.ActivePalette) == paletteFingerprint(expectedPalette),
					lookId .. " active palette = look over blended weather palette " .. expectedStage .. " step " .. step)
				check(mock.ActiveStageProfile == expectedStage,
					lookId .. " active stage stays " .. expectedStage .. " step " .. step)
			end
			check(near(mock.StageBlend, 1, 1e-12),
				lookId .. " stage blend completes for " .. expectedStage)
			-- Profile scalar values still match the selected look after transitions.
			compareProfile(baselineProfiles[lookId], captureProfile(mock.LookProfile),
				lookId .. " after transition to " .. expectedStage)
		end
		-- After a full stage sweep the active palette is the authored stage + look.
		local finalPalette = LookProfiles.applyLookToStagePalette(VisualProfiles.getPalette("FullStorm"), lookId)
		check(paletteFingerprint(mock.ActivePalette) == paletteFingerprint(finalPalette),
			lookId .. " final FullStorm palette matches selected look over authored stage")
	end
end

-- Weather profiles themselves carry no look identity (weather is look-agnostic).
for si = 1, #stageNames do
	local prof = VisualProfiles.getProfile(stageNames[si])
	check(prof.LookId == nil and prof.Look == nil and prof.ActiveLookId == nil,
		"weather profile " .. stageNames[si] .. " carries no look id")
	check(prof.Name == stageNames[si], "weather profile name canonical " .. stageNames[si])
end

-- ---------------------------------------------------------------------------
-- 3. A -> B -> C -> A returns exact baseline palette/profile values; no
--    cumulative multipliers are applied.
-- ---------------------------------------------------------------------------
local switchMock = newMockRenderer("NorthAtlanticV6")
local lookSequence = { "NorthAtlanticV6", "AbyssalGlass", "WindCombedSteel", "NorthAtlanticV6" }
for i = 1, #lookSequence do
	local lookId = lookSequence[i]
	local profile = LookProfiles.resolveLook(lookId)
	switchMock.LookProfile = profile
	switchMock.LookId = lookId
	switchMock.ActiveLookId = lookId
	OceanRenderer._applyLookScalars(switchMock, profile)
	for si = 1, #stageNames do
		local stageName = stageNames[si]
		OceanRenderer._setStage(switchMock, stageName, true)
		OceanRenderer._refreshPaletteLUTs(switchMock)
		check(switchMock.LookId == lookId and switchMock.ActiveLookId == lookId and switchMock.LookProfile.Id == lookId,
			"A->B->C->A selected look id retained at " .. lookId .. "/" .. stageName)
		local expected = LookProfiles.applyLookToStagePalette(VisualProfiles.getPalette(stageName), lookId)
		check(paletteFingerprint(switchMock.ActivePalette) == paletteFingerprint(expected),
			"A->B->C->A composed palette exact " .. lookId .. " / " .. stageName)
		check(paletteFingerprint(LookProfiles.applyLookToStagePalette(VisualProfiles.getPalette(stageName), lookId))
			== firstComposition[lookId][stageName],
			"A->B->C->A stateless recomposition " .. lookId .. " / " .. stageName)
	end
end

-- Final A (NorthAtlanticV6) must equal the untouched authored baseline.
for si = 1, #stageNames do
	local stageName = stageNames[si]
	OceanRenderer._setStage(switchMock, stageName, true)
	OceanRenderer._refreshPaletteLUTs(switchMock)
	check(paletteFingerprint(switchMock.ActivePalette) == baselinePalettes[stageName].fingerprint,
		"A->B->C->A returns exact authored baseline palette " .. stageName)
	check(paletteFingerprint(switchMock.ActivePalette)
		== firstComposition.NorthAtlanticV6[stageName],
		"A->B->C->A V6 composition matches first baseline " .. stageName)
end

-- Profile tables and all scalar fields are exact baseline values.
for i = 1, #lookIds do
	local lookId = lookIds[i]
	compareProfile(baselineProfiles[lookId], captureProfile(LookProfiles.resolveLook(lookId)),
		"A->B->C->A " .. lookId)
end
check(near(switchMock.SpecPower, 36, 1e-12), "A->B->C->A V6 SpecPower exact baseline")
check(near(switchMock.CausticCfg.ScrollU, baselineCausticScrollU, 1e-12),
	"A->B->C->A V6 ScrollU not cumulatively scaled")
check(near(switchMock.CausticCfg.ScrollV, baselineCausticScrollV, 1e-12),
	"A->B->C->A V6 ScrollV not cumulatively scaled")
check(near(switchMock.CausticCfg.TilePeriod, baselineCausticTile, 1e-12),
	"A->B->C->A V6 TilePeriod exact baseline")
check(near(switchMock.FoamPatchOpacityMultiplier, 1.0, 1e-12)
	and near(switchMock.FoamPatchSpawnRateMultiplier, 1.0, 1e-12),
	"A->B->C->A V6 foam patch multipliers exact baseline")

-- Re-applying each look after the cycle reproduces first composition exactly
-- (no residue from the A->B->C->A sequence).
for i = 1, #lookIds do
	local lookId = lookIds[i]
	for si = 1, #stageNames do
		local stageName = stageNames[si]
		local out = LookProfiles.applyLookToStagePalette(VisualProfiles.getPalette(stageName), lookId)
		check(paletteFingerprint(out) == firstComposition[lookId][stageName],
			"post-cycle " .. lookId .. " / " .. stageName .. " matches first composition")
	end
end

-- ---------------------------------------------------------------------------
-- 4. Final physical-field resample after all look + stage transitions.
-- ---------------------------------------------------------------------------
local finalField = capturePhysicalField()
comparePhysicalField(baselineField, finalField, "final resample after all look/stage switches")
check(paletteFingerprint(VisualProfiles.getPalette("FullStorm"))
	== baselinePalettes.FullStorm.fingerprint,
	"final authored weather palette untouched")

print(string.format("test_ocean_look_invariance: %d passed, %d failed", passed, failed))
print(string.format(
	"  sampler invariance: %d field comparisons across %d snapshots; max |diff| = %.3g (%s; %s), tol = %.1g",
	invarianceStats.fields, invarianceStats.comparisons, invarianceStats.maxDiff,
	invarianceStats.maxLabel, invarianceStats.maxKey, SAMPLER_TOL))
if failed > 0 then
	error(string.format("%d ocean look invariance assertions failed", failed))
end
