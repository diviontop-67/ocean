-- Pure Lune validation for the TEMPEST TIDE wave-physics slice:
-- PhysicsUnits, WaveMath, WaveSpectrumBuilder, WaterSurfaceSampler, WaveDebug,
-- StormWaveSet 38.11 retune and StormFoamVfx scoring.
-- Run: lune run tests/test_wave_system.luau

local roblox = require("@lune/roblox")
Color3 = roblox.Color3
Vector3 = roblox.Vector3
Vector2 = roblox.Vector2
CFrame = roblox.CFrame

local CLOCK = 1000.0
local workspaceMock = { debugMode = nil }
function workspaceMock:GetServerTimeNow()
	return CLOCK
end
function workspaceMock:GetAttribute(name)
	if name == "WaveDebugMode" then
		return self.debugMode
	end
	return nil
end
function workspaceMock:SetAttribute(name, value)
	if name == "WaveDebugMode" then
		self.debugMode = value
	end
end
workspace = workspaceMock
Workspace = workspaceMock
game = { GetService = function(_, _name) return {} end }
script = {}

local PhysicsUnits = require("../src/shared/PhysicsUnits")
local WaveMath = require("../src/shared/WaveMath")
local WaveSpectrumBuilder = require("../src/shared/WaveSpectrumBuilder")
local Profiles = require("../src/shared/SeaStateProfiles")
local Controller = require("../src/shared/SeaStateController")
local OceanWaves = require("../src/shared/OceanWaves")
local Config = require("../src/water/StormOceanConfig")

Controller.setProfiles(Profiles)
Controller.setClock(function() return CLOCK end)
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
local WaveDebug = require("../src/shared/WaveDebug")
local StormFoamVfx = require("../src/client/StormFoamVfx")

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

local function approx(a, b, tol, label)
	assert(type(a) == "number" and a == a, (label or "value") .. ": not a finite number (" .. tostring(a) .. ")")
	assert(math.abs(a - b) <= tol, string.format("%s: %.9f vs %.9f (tol %.3g)", label or "approx", a, b, tol))
end

local function isFinite(x)
	return type(x) == "number" and x == x and math.abs(x) ~= math.huge
end

-- ---------------------------------------------------------------------------
-- 1. PhysicsUnits Path A
-- ---------------------------------------------------------------------------
approx(PhysicsUnits.MetersPerStud, 0.28, 1e-12, "MetersPerStud")
approx(PhysicsUnits.StudsPerMeter, 1 / 0.28, 1e-12, "StudsPerMeter")
approx(PhysicsUnits.KilogramsPerRMU, 21.952, 1e-12, "KilogramsPerRMU")
approx(PhysicsUnits.WaterDensityRMUPerStud3, 1.0, 1e-12, "WaterDensity")
approx(PhysicsUnits.RealGravityMetersPerSecond2, 9.80665, 1e-12, "RealGravity")
assert(PhysicsUnits.UseStandardRealisticScale == true, "Path A flag")
assert(PhysicsUnits.UnitPolicy == "A-standard-realistic", "UnitPolicy")
approx(PhysicsUnits.GravityStudsPerSecond2, 35.02375, 0.01, "GravityStudsPerSecond2")
assert(math.abs(PhysicsUnits.GravityStudsPerSecond2 - 35.02) < 0.01, "gravity ~35.02")
approx(PhysicsUnits.MetersToStuds(1), 1 / 0.28, 1e-9, "MetersToStuds(1)")
approx(PhysicsUnits.StudsToMeters(1), 0.28, 1e-12, "StudsToMeters(1)")
approx(PhysicsUnits.MetersPerSecondToStudsPerSecond(1), 1 / 0.28, 1e-9, "m/s -> studs/s")
approx(PhysicsUnits.StudsToMeters(PhysicsUnits.MetersToStuds(3.7)), 3.7, 1e-9, "length roundtrip")
print("PhysicsUnits: OK (Path A, g=35.02375 studs/s^2)")

-- ---------------------------------------------------------------------------
-- 2. Dispersion: 200-stud deep-water period ~5.99 s, group speed = cp/2
-- ---------------------------------------------------------------------------
local period200 = PhysicsUnits.DeepWaterPeriod(200)
approx(period200, 5.99, 0.02, "200-stud deep-water period")
local legacyPeriod200 = PhysicsUnits.DeepWaterPeriod(200, PhysicsUnits.LegacyWaveGravityStudsPerSecond2)
approx(legacyPeriod200, 5.99, 0.02, "200-stud legacy gravity period")
approx(PhysicsUnits.WavelengthStudsFromPeriod(period200), 200, 1e-6, "wavelength from period roundtrip")
local cp = PhysicsUnits.PhaseSpeed(200)
local cg = PhysicsUnits.GroupSpeed(200)
assert(cp > cg and cg > 0, "deep water cp > cg")
approx(cg, cp * 0.5, 1e-9, "deep water cg = cp/2")
approx(WaveMath.DeepWaterOmega(200), PhysicsUnits.DeepWaterAngularFrequency(200), 1e-12, "WaveMath omega")

-- Finite-depth dispersion + Newton helper.
local omega120 = WaveMath.DeepWaterOmega(120)
local kDeep120 = omega120 * omega120 / PhysicsUnits.GravityStudsPerSecond2
local kFinite, iters = WaveMath.FiniteDepthWavenumber(omega120, 8.0)
assert(iters >= 1 and iters <= 8, "Newton iteration count out of range: " .. tostring(iters))
assert(kFinite > kDeep120, "finite-depth wavenumber should exceed deep-water k for same omega")
approx(WaveMath.FiniteDepthOmega(kFinite, 8.0), omega120, 1e-8, "Newton residual")
local shallowOmega = WaveMath.FiniteDepthOmega(kDeep120, 8.0)
assert(shallowOmega < omega120, "finite depth omega should be below deep omega")
local kDeepSolve, deepIters = WaveMath.FiniteDepthWavenumber(omega120, 1000.0)
approx(kDeepSolve, kDeep120, 1e-9, "deep-water Newton shortcut")
assert(deepIters == 0, "deep-water shortcut uses no iterations")
for _, depth in ipairs({ 2.0, 5.0, 15.0, 40.0 }) do
	local k, n = WaveMath.FiniteDepthWavenumber(omega120, depth)
	assert(n <= 8 and k > 0 and isFinite(k), "Newton failed at depth " .. tostring(depth))
	approx(WaveMath.FiniteDepthOmega(k, depth), omega120, 1e-7, "Newton residual depth " .. tostring(depth))
end
print(string.format("dispersion: OK (200 studs -> %.4f s, g=%.5f; Newton %d iters)", period200, PhysicsUnits.GravityStudsPerSecond2, iters))

-- ---------------------------------------------------------------------------
-- 3. Hs helpers + significant height from a time series
-- ---------------------------------------------------------------------------
approx(WaveMath.TargetVariance(18), 18 * 18 / 16, 1e-12, "TargetVariance(18)")
local amps = WaveMath.VarianceToAmplitudes({ 1.0, 4.0 })
approx(amps[1], math.sqrt(2), 1e-12, "VarianceToAmplitudes[1]")
approx(amps[2], math.sqrt(8), 1e-12, "VarianceToAmplitudes[2]")
approx(WaveMath.VarianceToAmplitudes(2.0), 2.0, 1e-12, "VarianceToAmplitudes(single)")
local series = {}
local dt = 0.02
for i = 0, 6000 do
	series[i + 1] = 2.0 * math.sin(2 * math.pi * (i * dt) / 6.0)
end
local hsSeries = WaveMath.SignificantHeightFromSeries(series, dt)
approx(hsSeries, 4.0, 0.12, "significant height of A=2 sine (Hs = 4)")
local irregular = {}
for i = 0, 9000 do
	local t = i * 0.02
	irregular[i + 1] = 2.0 * math.sin(2 * math.pi * t / 6.2 + 0.4)
		+ 1.0 * math.sin(2 * math.pi * t / 3.4 + 1.3)
		+ 0.5 * math.sin(2 * math.pi * t / 2.1 + 2.7)
end
local hsIrregular = WaveMath.SignificantHeightFromSeries(irregular, 0.02)
local expectedIrregular = 4.0 * math.sqrt((2 * 2 + 1 * 1 + 0.5 * 0.5) / 2)
assert(math.abs(hsIrregular - expectedIrregular) / expectedIrregular < 0.25,
	string.format("irregular Hs %.3f vs spectral %.3f", hsIrregular, expectedIrregular))
print(string.format("Hs stats: OK (sine %.3f, irregular %.2f vs %.2f)", hsSeries, hsIrregular, expectedIrregular))

-- ---------------------------------------------------------------------------
-- 4. WaveMath.Analyze: 38.11 per-layer target periods
-- ---------------------------------------------------------------------------
local analysis = WaveMath.Analyze(waveSet)
assert(analysis.ComponentCount == 10, "stormy must keep 10 components, got " .. tostring(analysis.ComponentCount))
approx(analysis.Hs, 18.0, 1e-6, "VeryRough Hs")
assert(analysis.Budget <= 0.68 + 1e-6, "foldover budget above 0.68: " .. tostring(analysis.Budget))
assert(analysis.DominantPeriod >= 5.5 and analysis.DominantPeriod <= 7.0,
	string.format("dominant period %.3f outside 5.5-7.0", analysis.DominantPeriod))
assert(analysis.DominantWavelength >= 190 and analysis.DominantWavelength <= 260,
	string.format("dominant wavelength %.2f outside 190-260", analysis.DominantWavelength))
assert(analysis.PeakPeriod >= 5.5 and analysis.PeakPeriod <= 7.0, "peak period outside 5.5-7.0")
local LAYER_RANGES = {
	LongSwell = { 5.5, 7.0 },
	CrossSwell = { 4.0, 5.0 }, -- secondary swell target 4.0-5.5 overlapping cross-swell 3.2-5.0
	WindSea = { 2.0, 3.5 },
	ShortChop = { 1.3, 2.2 },
	MicroDetail = { 1.3, 2.2 },
}
local layerCounts = {}
local hasSecondary = false
for i = 1, #analysis.Components do
	local c = analysis.Components[i]
	assert(c.Key ~= nil and c.Layer ~= nil and c.Wavelength > 0 and c.Amplitude > 0, "component missing metadata")
	assert(isFinite(c.Omega) and isFinite(c.K) and isFinite(c.Period) and isFinite(c.Steepness), "component non-finite")
	approx(c.K, 2 * math.pi / c.Wavelength, 1e-9, "K = 2*pi/lambda for " .. tostring(c.Key))
	approx(c.Period, 2 * math.pi / c.Omega, 1e-9, "T = 2*pi/omega for " .. tostring(c.Key))
	local range = LAYER_RANGES[c.Layer]
	assert(range ~= nil, "unknown layer " .. tostring(c.Layer))
	assert(c.Period >= range[1] - 1e-6 and c.Period <= range[2] + 1e-6,
		string.format("%s %s period %.3f outside %.2f-%.2f", c.Layer, tostring(c.Key), c.Period, range[1], range[2]))
	layerCounts[c.Layer] = (layerCounts[c.Layer] or 0) + 1
	if c.Period >= 4.0 and c.Period <= 5.5 then
		hasSecondary = true
	end
end
assert(hasSecondary, "no secondary swell component in 4.0-5.5 s")
assert(layerCounts.LongSwell == 3 and layerCounts.CrossSwell == 2 and layerCounts.WindSea == 2
	and layerCounts.ShortChop == 2 and layerCounts.MicroDetail == 1, "layer counts changed")
print(string.format("Analyze: OK (dominant %.1f studs / %.2f s, peak %.2f s, Hs %.1f, budget %.2f)",
	analysis.DominantWavelength, analysis.DominantPeriod, analysis.PeakPeriod, analysis.Hs, analysis.Budget))
for i = 1, #analysis.Components do
	local c = analysis.Components[i]
	print(string.format("  %-7s %-10s lam=%5.1f A=%4.2f T=%.2f omega=%.3f Q=%.3f steep=%.3f",
		tostring(c.Key), tostring(c.Layer), c.Wavelength, c.Amplitude, c.Period, c.Omega, c.Q, c.Steepness))
end

-- Also check the calm/normal presets stay valid and calibrated.
for _, presetName in ipairs({ "calm", "normal" }) do
	local ws = StormWaveSet.create(OceanWaves, Config, presetName)
	ws.stateSync(CLOCK, true)
	local a = WaveMath.Analyze(ws)
	local expectHs = if presetName == "calm" then 7 else 12
	approx(a.Hs, expectHs, 1e-6, presetName .. " Hs")
	assert(a.ComponentCount >= 6 and a.ComponentCount <= 10, presetName .. " component count")
	assert(a.Budget <= 0.68 + 1e-6, presetName .. " budget")
end

-- ---------------------------------------------------------------------------
-- 5. WaveSpectrumBuilder: deterministic JONSWAP normalized to Hs
-- ---------------------------------------------------------------------------
local built = WaveSpectrumBuilder.BuildJONSWAP({
	GravityStuds = PhysicsUnits.GravityStudsPerSecond2,
	PeakPeriodSeconds = 6.7,
	HsStuds = 18.0,
	ComponentCount = 10,
	Gamma = 3.3,
	DirectionSpreadDegrees = 22,
	Direction = Vector2.new(1, 0),
	Seed = 1701,
	Choppiness = 0.55,
})
assert(#built == 10, "JONSWAP component count")
local variance, steepSum = 0, 0
for i = 1, #built do
	local c = built[i]
	variance += 0.5 * c.Amplitude * c.Amplitude
	steepSum += c.Q * c.K * c.Amplitude
	approx(c.K, c.Omega * c.Omega / PhysicsUnits.GravityStudsPerSecond2, 1e-6, "JONSWAP deep dispersion")
	approx(c.Wavelength, 2 * math.pi / c.K, 1e-9, "JONSWAP wavelength")
	approx(c.DirectionX * c.DirectionX + c.DirectionZ * c.DirectionZ, 1.0, 1e-9, "JONSWAP unit direction")
end
approx(variance, WaveMath.TargetVariance(18.0), 1e-9, "JONSWAP target variance")
assert(steepSum <= 0.80 + 1e-9, "JONSWAP choppiness above 0.80")
local builtAgain = WaveSpectrumBuilder.BuildJONSWAP({
	GravityStuds = PhysicsUnits.GravityStudsPerSecond2,
	PeakPeriodSeconds = 6.7,
	HsStuds = 18.0,
	ComponentCount = 10,
	Gamma = 3.3,
	DirectionSpreadDegrees = 22,
	Direction = Vector2.new(1, 0),
	Seed = 1701,
	Choppiness = 0.55,
})
for i = 1, #built do
	approx(built[i].Phase, builtAgain[i].Phase, 1e-12, "JONSWAP deterministic phase")
	approx(built[i].Amplitude, builtAgain[i].Amplitude, 1e-12, "JONSWAP deterministic amplitude")
end
print(string.format("WaveSpectrumBuilder: OK (10 comps, m0=%.3f, steep=%.3f)", variance, steepSum))

-- ---------------------------------------------------------------------------
-- 6. WaterSurfaceSampler: still cave / blend / full ocean / current / parity
-- ---------------------------------------------------------------------------
WaterSurfaceSampler.reset()
local cfg = WaterSurfaceSampler.getConfig()
approx(cfg.gatePosition.X, -420, 1e-9, "default gate X")
approx(cfg.gatePosition.Y, 0, 1e-9, "default gate Y")
approx(cfg.gatePosition.Z, 270, 1e-9, "default gate Z")
approx(WaterSurfaceSampler.getRegionBlend(Vector3.new(-420, 0, 260)), 0.5, 1e-9, "default gate blend at 10 studs")
-- Unconfigured waveSet: ocean-only sample invalid, region sample falls back to valid still water.
local noWaveOcean = WaterSurfaceSampler.sampleOcean(Vector3.new(-420, 0, 240), 0.0)
assert(noWaveOcean.Valid == false, "sampleOcean without waveSet should be Valid=false")
local noWaveRegion = WaterSurfaceSampler.sample(Vector3.new(-420, 0, 240), 0.0)
assert(noWaveRegion.Valid == true, "sample without waveSet should fall back to Valid still water")
approx(noWaveRegion.Height, 0, 1e-12, "no-wave region sample still Height")

WaterSurfaceSampler.configure({
	waveSet = waveSet,
	gatePosition = Vector3.new(-420, 0, 270),
	gateLook = Vector3.new(0, 0, -1),
	caveWaterY = 0,
	transitionLength = 20,
	meanWaterLevel = 0,
	currentVelocity = Vector3.zero,
})
approx(WaterSurfaceSampler.getMeanWaterLevel(), 0, 1e-12, "mean water level")
approx(WaterSurfaceSampler.signedDistance(Vector3.new(-420, 0, 270)), 0, 1e-9, "signed distance at gate")
approx(WaterSurfaceSampler.signedDistance(Vector3.new(-420, 0, 300)), -30, 1e-9, "signed distance inside cave")
approx(WaterSurfaceSampler.signedDistance(Vector3.new(-420, 0, 240)), 30, 1e-9, "signed distance outside")
approx(WaterSurfaceSampler.getRegionBlend(Vector3.new(-420, 0, 300)), 0, 1e-12, "blend inside cave")
approx(WaterSurfaceSampler.getRegionBlend(Vector3.new(-420, 0, 270)), 0, 1e-12, "blend at gate")
approx(WaterSurfaceSampler.getRegionBlend(Vector3.new(-420, 0, 260)), 0.5, 1e-9, "blend 10 studs outside")
approx(WaterSurfaceSampler.getRegionBlend(Vector3.new(-420, 0, 250)), 1, 1e-12, "blend 20 studs outside")
approx(WaterSurfaceSampler.getRegionBlend(Vector3.new(-420, 0, 245)), 1, 1e-12, "blend 25 studs outside")
assert(WaterSurfaceSampler.isCaveRegion(Vector3.new(-420, 0, 300)) == true, "isCaveRegion inside")
assert(WaterSurfaceSampler.isCaveRegion(Vector3.new(-420, 0, 260)) == false, "isCaveRegion outside")

local t0 = CLOCK + 12.345
local insidePos = Vector3.new(-420, 5, 300)
local inside = WaterSurfaceSampler.sample(insidePos, t0)
approx(inside.Height, 0, 1e-12, "cave still Height")
approx(inside.Normal.X, 0, 1e-12, "cave still N.x")
approx(inside.Normal.Y, 1, 1e-12, "cave still N.y")
approx(inside.Normal.Z, 0, 1e-12, "cave still N.z")
approx(inside.Velocity.Magnitude, 0, 1e-12, "cave still Velocity")
approx(inside.Breaking, 0, 1e-12, "cave still Breaking")
approx(inside.BreakingPotential, 0, 1e-12, "cave still BreakingPotential")
approx(inside.FoamMask, 0, 1e-12, "cave still FoamMask")
approx(inside.Compression, 0, 1e-12, "cave still Compression")
assert(inside.Valid == true, "cave still Valid")

-- Full ocean sample matches OceanWaves exactly and timeScale is applied once.
local outsidePos10 = Vector3.new(-420, 0, 260)
local outsidePos25 = Vector3.new(-420, 0, 245)
local funcCheckPos = Vector3.new(-380.5, 0, 120.25)
local info = OceanWaves.getSurfaceInfo(waveSet, funcCheckPos.X, funcCheckPos.Z, t0)
local flow = OceanWaves.getFlow(waveSet, funcCheckPos.X, funcCheckPos.Z, t0)
local ocean = WaterSurfaceSampler.sampleOcean(funcCheckPos, t0)
approx(ocean.Height, info.y, 1e-9, "sampleOcean Height parity")
approx(ocean.Normal:Dot(info.normal), 1, 1e-6, "sampleOcean Normal parity")
approx((ocean.Velocity - flow).Magnitude, 0, 1e-9, "sampleOcean Velocity parity")
approx(ocean.Breaking, info.breaking, 1e-9, "sampleOcean Breaking parity")
approx(ocean.BreakingPotential, info.breaking, 1e-9, "sampleOcean BreakingPotential")
approx(ocean.FoamMask, info.foamMask, 1e-9, "sampleOcean FoamMask")
approx(ocean.Compression, math.clamp(1 - info.jacobian, 0, 1), 1e-9, "sampleOcean Compression")
assert(ocean.Valid == true, "sampleOcean Valid")
approx(WaterSurfaceSampler.getWavePhase(t0), t0 * waveSet.config.timeScale, 1e-9, "getWavePhase applies timeScale once")
-- Explicitly confirm we did NOT pass a pre-scaled time (double scaling would differ).
local pH = OceanWaves.getHeight(waveSet, funcCheckPos.X, funcCheckPos.Z, t0 * waveSet.config.timeScale)
assert(math.abs(ocean.Height - pH) > 1e-3, "time scale appears applied twice")

-- Current velocity addition.
local current = Vector3.new(2.0, 0.0, -1.0)
WaterSurfaceSampler.setCurrentVelocity(current)
approx((WaterSurfaceSampler.getCurrentVelocity() - current).Magnitude, 0, 1e-12, "getCurrentVelocity")
local oceanCurrent = WaterSurfaceSampler.sampleOcean(funcCheckPos, t0)
approx((oceanCurrent.Velocity - (flow + current)).Magnitude, 0, 1e-9, "currentVelocity added")
local stillWithCurrent = WaterSurfaceSampler.sample(insidePos, t0)
approx(stillWithCurrent.Velocity.Magnitude, 0, 1e-12, "cave still ignores current")
WaterSurfaceSampler.setCurrentVelocity(Vector3.zero)

-- 10 studs outside: smooth partial blend.
local alpha10 = WaterSurfaceSampler.getRegionBlend(outsidePos10)
approx(alpha10, 0.5, 1e-6, "alpha at 10 studs")
local oceanAt10 = WaterSurfaceSampler.sampleOcean(outsidePos10, t0)
local blend10 = WaterSurfaceSampler.sample(outsidePos10, t0)
approx(blend10.Height, oceanAt10.Height * alpha10, 1e-9, "blend Height")
approx((blend10.Velocity - oceanAt10.Velocity * alpha10).Magnitude, 0, 1e-9, "blend Velocity")
approx(blend10.Breaking, oceanAt10.Breaking * alpha10, 1e-9, "blend Breaking")
approx(blend10.FoamMask, oceanAt10.FoamMask * alpha10, 1e-9, "blend FoamMask")
approx(blend10.Compression, oceanAt10.Compression * alpha10, 1e-9, "blend Compression")
approx(blend10.Normal.Magnitude, 1, 1e-9, "blend Normal unit")
assert(blend10.Normal.Y > 0.8, "blend Normal upward")
assert(blend10.Valid == true, "blend Valid")
local expectedNormal = Vector3.new(0, 1, 0):Lerp(oceanAt10.Normal, alpha10).Unit
approx(blend10.Normal:Dot(expectedNormal), 1, 1e-6, "blend Normal lerp")

-- 25 studs outside: full ocean parity.
local ocean25 = WaterSurfaceSampler.sampleOcean(outsidePos25, t0)
local sample25 = WaterSurfaceSampler.sample(outsidePos25, t0)
approx(sample25.Height, ocean25.Height, 1e-12, "25 studs outside Height")
approx((sample25.Velocity - ocean25.Velocity).Magnitude, 0, 1e-12, "25 studs outside Velocity")
approx(sample25.Breaking, ocean25.Breaking, 1e-12, "25 studs outside Breaking")
assert(sample25.Valid == true, "25 studs outside Valid")

-- Parity across several >25-stud-outside points.
local parityPoints = {
	{ -420, 0, 240 }, { -500.5, 0, 200.25 }, { -300.25, 0, 100.5 },
	{ -100.0, 0, -150.0 }, { 50.5, 0, 20.75 },
}
for i = 1, #parityPoints do
	local p = parityPoints[i]
	local pos = Vector3.new(p[1], p[2], p[3])
	local s = WaterSurfaceSampler.sample(pos, t0 + i * 1.7)
	local oi = OceanWaves.getSurfaceInfo(waveSet, pos.X, pos.Z, t0 + i * 1.7)
	local of = OceanWaves.getFlow(waveSet, pos.X, pos.Z, t0 + i * 1.7)
	assert(WaterSurfaceSampler.getRegionBlend(pos) == 1, "parity point should be full ocean")
	approx(s.Height, oi.y, 1e-9, "parity Height " .. tostring(i))
	assert(math.abs(s.Normal:Dot(oi.normal) - 1) < 1e-6, "parity Normal " .. tostring(i))
	approx((s.Velocity - of).Magnitude, 0, 1e-9, "parity Velocity " .. tostring(i))
	approx(s.Breaking, oi.breaking, 1e-9, "parity Breaking " .. tostring(i))
	approx(s.FoamMask, oi.foamMask, 1e-9, "parity FoamMask " .. tostring(i))
	approx(s.Compression, math.clamp(1 - oi.jacobian, 0, 1), 1e-9, "parity Compression " .. tostring(i))
end

-- Continuity through the transition band: no jumps, no NaN.
local maxJump = 0
local prevH = nil
for step = -40, 60 do
	local d = step * 0.5 -- signed distance along -Z outward
	local pos = Vector3.new(-420, 0, 270 - d)
	local s = WaterSurfaceSampler.sample(pos, t0)
	assert(isFinite(s.Height), "non-finite blend height at d=" .. tostring(d))
	assert(isFinite(s.Normal.X) and isFinite(s.Normal.Y) and isFinite(s.Normal.Z), "non-finite normal")
	assert(isFinite(s.Velocity.X) and isFinite(s.Velocity.Y) and isFinite(s.Velocity.Z), "non-finite velocity")
	assert(s.Valid == true, "blend Valid false")
	if prevH ~= nil then
		local jump = math.abs(s.Height - prevH)
		if jump > maxJump then
			maxJump = jump
		end
	end
	prevH = s.Height
end
assert(maxJump < 1.5, string.format("height jump %.3f too large across gate", maxJump))
local stillAtGate = WaterSurfaceSampler.sample(Vector3.new(-420, 0, 270), t0)
approx(stillAtGate.Height, 0, 1e-12, "gate plane is still")
print(string.format("WaterSurfaceSampler: OK (blend/parity/current; max continuity step %.3f studs)", maxJump))

-- Renderer region blend uses the same shared pure function.
local rendererOk, OceanRenderer = pcall(require, "../src/water/StormOceanRenderer")
assert(rendererOk, "StormOceanRenderer failed to load: " .. tostring(OceanRenderer))
local fakeRenderer = setmetatable({
	Region = {
		Position = Vector3.new(-420, 0, 270),
		Look = Vector3.new(0, 0, -1),
		Transition = 20,
	},
	WaterSurfaceSampler = WaterSurfaceSampler,
}, { __index = OceanRenderer })
approx(OceanRenderer._regionBlendAt(fakeRenderer, -420, 300), 0, 1e-12, "renderer blend inside cave")
approx(OceanRenderer._regionBlendAt(fakeRenderer, -420, 260), 0.5, 1e-9, "renderer blend 10 studs outside")
approx(OceanRenderer._regionBlendAt(fakeRenderer, -420, 245), 1, 1e-12, "renderer blend 25 studs outside")
local fakeLod = {
	vertCount = 3,
	originX = 0,
	originZ = 0,
	half = 1000,
	baseX = { -420, -420, -420 },
	baseZ = { 300, 260, 245 },
	regionBlend = { 1, 1, 1 },
	regionAffected = false,
}
OceanRenderer._refreshRegionBlend(fakeRenderer, fakeLod)
approx(fakeLod.regionBlend[1], 0, 1e-12, "renderer cached alpha inside cave")
approx(fakeLod.regionBlend[2], 0.5, 1e-9, "renderer cached alpha 10 studs outside")
approx(fakeLod.regionBlend[3], 1, 1e-12, "renderer cached alpha 25 studs outside")
assert(fakeLod.regionAffected == true, "renderer regionAffected flag")
print("Renderer region blend: OK (cave 0 / 10 studs 0.5 / 20+ studs 1, shared formula)")

-- ---------------------------------------------------------------------------
-- 7. Foam mask monotonicity + OceanWaves consistency
-- ---------------------------------------------------------------------------
local prevFoam = -1
for c = 0, 10 do
	local compression = c * 0.1
	local foam = WaveMath.FoamFromCompression(compression, 0.64, 0.28)
	assert(foam >= prevFoam - 1e-12, "FoamFromCompression not monotonic at c=" .. tostring(compression))
	assert(foam >= 0 and foam <= 1, "FoamFromCompression out of range")
	if compression <= 0.36 then
		approx(foam, 0, 1e-12, "foam zero below threshold")
	end
	prevFoam = foam
end
assert(WaveMath.FoamFromCompression(0.95, 0.64, 0.28) > 0.95, "foam saturates near 1 at high compression")

local scratch = OceanWaves.newSampleTable()
local maxMask, maxMaskComp = 0, 0
local checkedFoam = 0
for iz = 0, 24 do
	for ix = 0, 24 do
		local x = -600 + ix * 50
		local z = -500 + iz * 50
		if z < 245 then -- outside the transition band
			OceanWaves.sampleInto(scratch, waveSet, x, z, t0 + 3.7)
			local compression = math.clamp(1 - scratch.jacobian, 0, 1)
			local expectedMask = WaveMath.FoamFromCompression(compression, waveSet.config.foamThreshold, waveSet.config.foamFalloff)
				* math.clamp(waveSet.config.foamMultiplier or 1, 0, 1)
			approx(scratch.foamMask, math.clamp(expectedMask, 0, 1), 1e-9, "foamMask helper parity")
			checkedFoam += 1
			if scratch.foamMask > maxMask then
				maxMask = scratch.foamMask
				maxMaskComp = compression
			end
		end
	end
end
assert(checkedFoam > 50 and maxMask > 0.05, "no foam seen in outside grid")
local minFoamCompression = (1 - waveSet.config.foamThreshold) + 0.05 * waveSet.config.foamFalloff
assert(maxMaskComp >= minFoamCompression, "foam appeared below its compression threshold")
-- Sampler Blend scales FoamMask by alpha monotonically (same ocean sample).
local still = {
	Height = 0, Normal = Vector3.new(0, 1, 0), Velocity = Vector3.zero,
	Breaking = 0, BreakingPotential = 0, FoamMask = 0, Compression = 0, Valid = true,
}
local foamOcean = { Height = 2, Normal = Vector3.new(0.1, 0.99, 0), Velocity = Vector3.new(1, 0, 0),
	Breaking = 0.8, BreakingPotential = 0.8, FoamMask = 0.7, Compression = 0.5, Valid = true }
local lastBlendFoam = -1
for a = 0, 10 do
	local alpha = a * 0.1
	local b = WaterSurfaceSampler.Blend(still, foamOcean, alpha)
	assert(b.FoamMask >= lastBlendFoam - 1e-12, "blend FoamMask not monotonic")
	assert(b.FoamMask <= 0.7 + 1e-12, "blend FoamMask exceeds ocean")
	lastBlendFoam = b.FoamMask
end
print(string.format("foam mask: OK (monotonic, helper parity on %d samples, max %.2f at compression %.2f)", checkedFoam, maxMask, maxMaskComp))

-- ---------------------------------------------------------------------------
-- 8. StormFoamVfx scoring thresholds / sparsity
-- ---------------------------------------------------------------------------
local flatSample = { Height = 0, Normal = Vector3.new(0, 1, 0), Velocity = Vector3.zero,
	Breaking = 0, BreakingPotential = 0, FoamMask = 0, Compression = 0, Valid = true }
local flatScore = StormFoamVfx.scoreSample(flatSample, 0.72)
assert(flatScore == 0, "flat water must score 0")
local windOnly = { FoamMask = 0, Breaking = 0, Compression = 0.05 }
assert(StormFoamVfx.scoreSample(windOnly, 1.0) == 0, "wind alone must not spawn foam")
local weakCrest = { FoamMask = 0.25, Breaking = 0.25, Compression = 0.40 }
assert(StormFoamVfx.scoreSample(weakCrest, 0.72) < 0.58, "weak crest should stay below birth threshold")
local strongCrest = { FoamMask = 0.90, Breaking = 0.85, Compression = 0.72 }
local strongScore = StormFoamVfx.scoreSample(strongCrest, 0.72)
assert(strongScore > 0.58, "strong breaking crest must exceed birth threshold, got " .. tostring(strongScore))
local midCrest = { FoamMask = 0.55, Breaking = 0.5, Compression = 0.55 }
local midScore = StormFoamVfx.scoreSample(midCrest, 0.72)
assert(midScore > StormFoamVfx.scoreSample(weakCrest, 0.72) and strongScore >= midScore, "score not monotonic in crest strength")
print(string.format("StormFoamVfx score: OK (flat=0, weak=%.2f, mid=%.2f, strong=%.2f)", StormFoamVfx.scoreSample(weakCrest, 0.72), midScore, strongScore))

-- ---------------------------------------------------------------------------
-- 9. WaveDebug modes + sampler integration
-- ---------------------------------------------------------------------------
local debugPos = Vector3.new(-103.7, 0, 44.2)
local debugTime = CLOCK + 2.3
local normalModes = WaveDebug.listModes()
assert(#normalModes == 8, "expected 8 WaveDebug modes")
local flatMode = WaveDebug.sample(debugPos, debugTime, waveSet, "Flat")
approx(flatMode.Height, 0, 1e-12, "WaveDebug Flat Height")
approx(flatMode.Normal.Y, 1, 1e-12, "WaveDebug Flat Normal")
approx(flatMode.Velocity.Magnitude, 0, 1e-12, "WaveDebug Flat Velocity")
assert(flatMode.Valid == true, "WaveDebug Flat Valid")

local modeSamples = {}
for _, mode in ipairs(normalModes) do
	local s = WaveDebug.sample(debugPos, debugTime, waveSet, mode)
	modeSamples[mode] = s
	assert(isFinite(s.Height), mode .. " non-finite height")
	assert(isFinite(s.Normal.X) and isFinite(s.Normal.Y) and isFinite(s.Normal.Z), mode .. " non-finite normal")
	assert(isFinite(s.Velocity.X) and isFinite(s.Velocity.Y) and isFinite(s.Velocity.Z), mode .. " non-finite velocity")
	approx(s.Normal.Magnitude, 1, 1e-4, mode .. " normal unit")
	assert(s.Normal.Y > 0, mode .. " normal should face up")
	assert(s.Breaking >= 0 and s.Breaking <= 1, mode .. " Breaking range")
	assert(s.BreakingPotential >= 0 and s.BreakingPotential <= 1, mode .. " BreakingPotential range")
	assert(s.FoamMask >= 0 and s.FoamMask <= 1, mode .. " FoamMask range")
	assert(s.Compression >= 0 and s.Compression <= 1, mode .. " Compression range")
	assert(s.Valid == true, mode .. " Valid")
	print(string.format("  %-18s H=%7.3f Ny=%.3f |V|=%6.2f comp=%.3f foam=%.3f",
		mode, s.Height, s.Normal.Y, s.Velocity.Magnitude, s.Compression, s.FoamMask))
end
assert(math.abs(modeSamples.SingleSine.Height) > 0.05, "SingleSine should not be flat at test point")
assert(math.abs(modeSamples.SingleGerstner.Height - modeSamples.SingleSine.Height) > 1e-4,
	"SingleGerstner Q should shift Eulerian height vs SingleSine")
assert(math.abs(modeSamples.CrossingTwoWaves.Height - modeSamples.SingleSine.Height) > 1e-3,
	"CrossingTwoWaves should differ from SingleSine")
assert(math.abs(modeSamples.LargeSwell.Height) > 0.1 and math.abs(modeSamples.RoughWindSea.Height) > 0.05,
	"LargeSwell/RoughWindSea non-flat")
assert(math.abs(modeSamples.ShallowZone.Height) > 0.05, "ShallowZone non-flat")
assert(math.abs(modeSamples.IrregularSpectrum.Height) > 0.01, "IrregularSpectrum non-flat")

-- RoughWindSea has faster vertical motion than LargeSwell.
local function verticalEnergy(mode)
	local sumSq, prev, count = 0, nil, 0
	for i = 0, 120 do
		local s = WaveDebug.sample(debugPos, CLOCK + i * 0.04, waveSet, mode)
		if prev ~= nil then
			local d = s.Height - prev
			sumSq += d * d
			count += 1
		end
		prev = s.Height
	end
	return math.sqrt(sumSq / math.max(count, 1))
end
local roughEnergy = verticalEnergy("RoughWindSea")
local swellEnergy = verticalEnergy("LargeSwell")
assert(roughEnergy > swellEnergy, "RoughWindSea should change height faster than LargeSwell")

-- Sampler delegates to WaveDebug when WaveDebugMode attribute is active.
workspaceMock:SetAttribute("WaveDebugMode", "Flat")
assert(WaveDebug.isActive() == true, "WaveDebug should be active")
local flatViaSampler = WaterSurfaceSampler.sampleOcean(outsidePos25, t0)
approx(flatViaSampler.Height, 0, 1e-12, "Flat debug via sampler")
approx(flatViaSampler.Normal.Y, 1, 1e-12, "Flat debug normal via sampler")
approx(flatViaSampler.Velocity.Magnitude, 0, 1e-12, "Flat debug velocity via sampler")
workspaceMock:SetAttribute("WaveDebugMode", "SingleGerstner")
local gerstnerViaSampler = WaterSurfaceSampler.sampleOcean(outsidePos25, t0)
assert(math.abs(gerstnerViaSampler.Height - flatViaSampler.Height) > 1e-3, "debug mode should change sampler result")
workspaceMock:SetAttribute("WaveDebugMode", "Off")
assert(WaveDebug.isActive() == false, "WaveDebug should be inactive when Off")
local backToOcean = WaterSurfaceSampler.sampleOcean(funcCheckPos, t0)
approx(backToOcean.Height, ocean.Height, 1e-9, "sampler returns to OceanWaves after debug Off")
-- Mode override arg works while attribute is Off.
local overrideSample = WaveDebug.sample(debugPos, debugTime, waveSet, "SingleSine")
approx(overrideSample.Height, modeSamples.SingleSine.Height, 1e-12, "WaveDebug override arg")
assert(WaveDebug.resolveMode("bogus") == "Off", "unknown debug mode -> Off")
print(string.format("WaveDebug: OK (8 modes; rough vertical step %.3f > swell %.3f)", roughEnergy, swellEnergy))

print("\nALL WAVE-SYSTEM CHECKS PASSED")
