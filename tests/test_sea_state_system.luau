-- Pure Lune validation for the SeaState system, five-layer wave field, rare
-- escalation, localized foam/breaking and sampler parity.
-- Run: lune run tests/test_sea_state_system.luau

local roblox = require("@lune/roblox")
Color3 = roblox.Color3
Vector3 = roblox.Vector3
Vector2 = roblox.Vector2
workspace = { GetServerTimeNow = function() return 1000.0 end }
game = { GetService = function(_, _name) return {} end }
script = {}

local Profiles = require("../src/shared/SeaStateProfiles")
local Controller = require("../src/shared/SeaStateController")
local PhysicsUnits = require("../src/shared/PhysicsUnits")
Controller.setProfiles(Profiles)
local CLOCK = 1000.0
Controller.setClock(function() return CLOCK end)

local OceanWaves = require("../src/shared/OceanWaves")
local Config = require("../src/water/StormOceanConfig")
Config.SeaStateProfiles = Profiles
Config.SeaStateController = Controller
local StormWaveSet = require("../src/water/StormWaveSet")
local rendererOk, OceanRenderer = pcall(require, "../src/water/StormOceanRenderer")
assert(rendererOk, "StormOceanRenderer failed to compile: " .. tostring(OceanRenderer))

local CLASS_ORDER = { "small", "medium", "big", "huge" }
local LAYERS = { "LongSwell", "CrossSwell", "WindSea", "ShortChop", "MicroDetail" }
local LAYER_PROFILE = { LongSwell = "LongSwell", CrossSwell = "CrossSwell", WindSea = "WindSea", ShortChop = "Chop", MicroDetail = "Chop" }
local STATES = { "Small", "Moderate", "Rough", "VeryRough", "Huge", "VeryHuge", "Phenomenal" }
local GUIDE = {
	Small = { 0.5, 1.25, 0.19, 0.065, 0.10, 0.065, 0.25, 0.92, 0.35, 0.30 },
	Moderate = { 1.25, 2.5, 0.36, 0.14, 0.20, 0.11, 0.45, 0.86, 0.55, 0.42 },
	Rough = { 2.5, 4.0, 0.82, 0.36, 0.53, 0.24, 0.70, 0.80, 0.72, 0.55 },
	VeryRough = { 4.0, 6.0, 1.00, 0.48, 0.70, 0.28, 1.00, 0.74, 0.90, 0.68 },
	Huge = { 6.0, 9.0, 1.22, 0.62, 0.82, 0.32, 1.30, 0.69, 1.05, 0.78 },
	VeryHuge = { 9.0, 14.0, 1.99, 0.99, 1.30, 0.49, 1.65, 0.64, 1.18, 0.82 },
	Phenomenal = { 14.0, 18.0, 2.94, 1.46, 1.87, 0.71, 2.00, 0.60, 1.30, 0.85 },
}

local function percentile(sorted, p)
	local n = #sorted
	if n == 0 then return 0 end
	local idx = math.clamp(p / 100 * (n - 1) + 1, 1, n)
	local lo = math.floor(idx)
	local hi = math.min(lo + 1, n)
	local f = idx - lo
	return sorted[lo] * (1 - f) + sorted[hi] * f
end

local function sortCopy(t)
	local out = table.clone(t)
	table.sort(out)
	return out
end

local function disableEscalation()
	Controller.clearRareSet()
	Controller.setEscalationConfig({ Enabled = false, CooldownSeconds = 180, JitterSeconds = 45, Rarity = 0.65, AttackSeconds = 6, HoldSeconds = 8, ReleaseSeconds = 14, Boost = 0.42 })
end

local function setStateInstant(name)
	Controller.setState(name, 0, CLOCK)
	Controller.update(CLOCK)
end

local function waveSetFor(presetName)
	return StormWaveSet.create(OceanWaves, Config, presetName)
end

local function snapshotWaveGeometry(ws)
	local out = {}
	for i = 1, #ws._waves do
		local w = ws._waves[i]
		out[i] = {
			key = w.Key, phase = w.phase, wavelength = w.wavelength,
			omega = w.angularFrequency, dx = w.directionX, dz = w.directionZ,
		}
	end
	return out
end

local function assertGeometryEqual(a, b, label)
	assert(#a == #b, label .. ": wave count changed")
	for i = 1, #a do
		assert(a[i].key == b[i].key, label .. ": key order changed")
		assert(math.abs(a[i].phase - b[i].phase) < 1e-12, label .. ": phase reset")
		assert(math.abs(a[i].wavelength - b[i].wavelength) < 1e-12, label .. ": wavelength changed")
		assert(math.abs(a[i].omega - b[i].omega) < 1e-12, label .. ": omega changed")
		assert(math.abs(a[i].dx - b[i].dx) < 1e-12 and math.abs(a[i].dz - b[i].dz) < 1e-12, label .. ": direction changed")
	end
end

local function findWave(ws, key)
	for i = 1, #ws._waves do
		if ws._waves[i].Key == key then return ws._waves[i] end
	end
	return nil
end

-- ---------------------------------------------------------------------------
-- 1. Profiles match the guide table
-- ---------------------------------------------------------------------------
for _, name in ipairs(STATES) do
	local p = Profiles[name]
	local g = GUIDE[name]
	assert(p ~= nil, "missing profile " .. name)
	assert(p.HsMinMeters == g[1] and p.HsMaxMeters == g[2], name .. " Hs band mismatch")
	assert(p.LongSwell == g[3] and p.CrossSwell == g[4] and p.WindSea == g[5] and p.Chop == g[6], name .. " layer multipliers mismatch")
	assert(p.Foam == g[7] and p.BreakThreshold == g[8] and p.WindMultiplier == g[9], name .. " foam/break/wind mismatch")
	assert(p.SteepnessBudget == g[10], name .. " steepness budget mismatch")
	assert(p.SteepnessBudget <= 0.85, name .. " foldover budget above 0.85")
	assert(p.MaxComponentSteepness >= p.SteepnessBudget * 0.5 and p.MaxComponentSteepness <= 0.85, name .. " component cap invalid")
end
print("profiles: OK (7 tuned Douglas-band profiles, foldover budgets .30-.85)")

-- ---------------------------------------------------------------------------
-- 2. Transitions: smoothstep, cancel/retarget, phase continuity
-- ---------------------------------------------------------------------------
disableEscalation()
CLOCK = 1000.0
Controller.setProfiles(Profiles)
Controller.setState("Small", 0, 1000)
assert(Controller.getStateName() == "Small")
assert(Controller.setState("Moderate", 20, 1000) == true)
assert(Controller.setState("Moderate", 20, 1000) == false, "same-state setState should no-op")
local a0 = Controller.getStateAt(1000)
local aMid = Controller.getStateAt(1010)
local aEnd = Controller.getStateAt(1020)
local smallLong = Profiles.Small.LongSwell
local moderateLong = Profiles.Moderate.LongSwell
local hugeLong = Profiles.Huge.LongSwell
assert(math.abs(a0.LongSwell - smallLong) < 1e-9, "start should be Small LongSwell")
assert(math.abs(aMid.LongSwell - (smallLong + (moderateLong - smallLong) * 0.5)) < 1e-9, "midpoint smoothstep should be 0.5")
assert(math.abs(aEnd.LongSwell - moderateLong) < 1e-9, "end should be Moderate LongSwell")
-- cancel/retarget mid-transition must start from current interpolated values
Controller.setState("Huge", 10, 1010)
local retargetStart = Controller.getStateAt(1010)
assert(math.abs(retargetStart.LongSwell - aMid.LongSwell) < 1e-9, "retarget snapped instead of starting from current")
local retargetMid = Controller.getStateAt(1015)
assert(math.abs(retargetMid.LongSwell - (aMid.LongSwell + (hugeLong - aMid.LongSwell) * 0.5)) < 1e-9, "retarget midpoint wrong")
assert(Controller.getStateName() == "Moderate", "current name during retargeted transition")
assert(Controller.getTargetStateName() == "Huge")
-- default durations per guide
assert(Controller.defaultDuration("Small", "Moderate") == 20)
assert(Controller.defaultDuration("Moderate", "Rough") == 24)
assert(Controller.defaultDuration("Rough", "VeryRough") == 28)
assert(Controller.defaultDuration("VeryRough", "Huge") == 30)
assert(Controller.defaultDuration("Huge", "VeryHuge") == 38)
assert(Controller.defaultDuration("VeryHuge", "Phenomenal") == 44)
assert(Controller.defaultDuration("Small", "VeryHuge") <= 12 and Controller.defaultDuration("Small", "VeryHuge") >= 6, "squall duration out of 6-12s")
print("transitions: OK (smoothstep, retarget continuity, guide durations)")

-- ---------------------------------------------------------------------------
-- 3. Wave field: layers, component diversity, baseline calibration, foldover
-- ---------------------------------------------------------------------------
local function checkPreset(presetName)
	local ws = waveSetFor(presetName)
	local expectHs = ({ calm = 7, normal = 12, stormy = 18 })[presetName]
	setStateInstant("VeryRough")
	ws.stateSync(CLOCK, true)
	assert(math.abs(ws.spectrumHs - expectHs) < 1e-6,
		string.format("%s VeryRough Hs %.4f != target %.2f", presetName, ws.spectrumHs, expectHs))
	local layerCounts, classCounts = {}, {}
	local dirs, phases, omegas = {}, {}, {}
	local longKeys = {}
	for i = 1, #ws._waves do
		local w = ws._waves[i]
		layerCounts[w.Layer] = (layerCounts[w.Layer] or 0) + 1
		classCounts[w.Class] = (classCounts[w.Class] or 0) + 1
		dirs[#dirs + 1] = w.directionAngle
		phases[#phases + 1] = w.phase
		omegas[#omegas + 1] = w.angularFrequency
		local k = 2 * math.pi / w.wavelength
		assert(math.abs(w.angularFrequency - math.sqrt(35.0357 * k)) < 1e-9,
			presetName .. " omega is not deep-water sqrt(g*k)")
		assert(w.Key ~= nil and w.Layer ~= nil and w.Class ~= nil, "missing component metadata")
		assert(w.baseAmplitude ~= nil and w.baseAmplitude > 0, "missing baseAmplitude")
		if w.Layer == "LongSwell" then longKeys[#longKeys + 1] = w.Key end
	end
	assert(ws.waveCount >= 16 and ws.waveCount <= 20, presetName .. " component count outside 16-20")
	for li = 1, #LAYERS do
		assert((layerCounts[LAYERS[li]] or 0) >= 1, presetName .. " missing layer " .. LAYERS[li])
	end
	-- distinct directions, phases, speeds
	for i = 1, #ws._waves do
		for j = i + 1, #ws._waves do
			assert(math.abs(dirs[i] - dirs[j]) > 1e-3, presetName .. " duplicate direction")
			assert(math.abs(omegas[i] - omegas[j]) > 1e-3, presetName .. " duplicate angular frequency")
			assert(math.abs(math.sin((phases[i] - phases[j]) * 0.5)) > 1e-3, presetName .. " duplicate phase")
			local ratio = ws._waves[i].wavelength / ws._waves[j].wavelength
			local nearest = math.floor(ratio + 0.5)
			assert(nearest < 2 or math.abs(ratio - nearest) > 0.02,
				string.format("%s near integer wavelength multiple %.2f", presetName, ratio))
		end
	end
	-- class amplitude ordering + counts metadata
	local classMin, classMax = {}, {}
	for i = 1, #ws._waves do
		local w = ws._waves[i]
		classMin[w.Class] = math.min(classMin[w.Class] or math.huge, w.amplitude)
		classMax[w.Class] = math.max(classMax[w.Class] or 0, w.amplitude)
	end
	local prevMax = 0
	for ci = 1, #CLASS_ORDER do
		local cls = CLASS_ORDER[ci]
		if (classCounts[cls] or 0) > 0 then
			assert(classMin[cls] > prevMax,
				string.format("%s class ordering broken at %s: %.3f <= %.3f", presetName, cls, classMin[cls], prevMax))
			prevMax = classMax[cls]
		end
		local expectedCount = (Config.PresetOverrides[presetName].WaveClasses[cls] or {}).count or 0
		assert((classCounts[cls] or 0) == expectedCount,
			string.format("%s class %s count %d != config %d", presetName, cls, classCounts[cls] or 0, expectedCount))
	end
	-- layer RMS hierarchy at VeryRough: long > cross > wind > chop
	local function layerRms(layer)
		local sum, n = 0, 0
		for i = 1, #ws._waves do
			if ws._waves[i].Layer == layer then
				sum += ws._waves[i].amplitude ^ 2
				n += 1
			end
		end
		return n > 0 and math.sqrt(sum / n) or 0
	end
	local rLong, rCross, rWind, rChop, rMicro = layerRms("LongSwell"), layerRms("CrossSwell"), layerRms("WindSea"), layerRms("ShortChop"), layerRms("MicroDetail")
	assert(rLong > rCross and rCross > rWind and rWind > rChop and rChop > rMicro,
		string.format("%s layer hierarchy broken: long=%.2f cross=%.2f wind=%.2f chop=%.2f micro=%.2f",
			presetName, rLong, rCross, rWind, rChop, rMicro))
	assert(#longKeys >= 2, presetName .. " needs 2-3 long-swell components for escalation")
	print(string.format("  %-6s waves=%d classes=%d/%d/%d/%d layers=%d/%d/%d/%d/%d rms long=%.2f cross=%.2f wind=%.2f chop=%.2f micro=%.2f Hs=%.1f",
		presetName, ws.waveCount,
		classCounts.small or 0, classCounts.medium or 0, classCounts.big or 0, classCounts.huge or 0,
		layerCounts.LongSwell or 0, layerCounts.CrossSwell or 0, layerCounts.WindSea or 0, layerCounts.ShortChop or 0, layerCounts.MicroDetail or 0,
		rLong, rCross, rWind, rChop, rMicro, ws.spectrumHs))
	return ws
end

print("wave field:")
local presets = {}
for _, name in ipairs({ "calm", "normal", "stormy" }) do
	presets[name] = checkPreset(name)
end

-- ---------------------------------------------------------------------------
-- 4. Layer multipliers across every sea state (same wave set, phase-preserving)
-- ---------------------------------------------------------------------------
local stormyWs = presets.stormy
setStateInstant("VeryRough")
stormyWs.stateSync(CLOCK, true)
local baselineGeometry = snapshotWaveGeometry(stormyWs)
local baselineAmp = {}
for i = 1, #stormyWs._waves do baselineAmp[i] = stormyWs._waves[i].amplitude end

local stateHs = {}
local stateSteep = {}
for _, stateName in ipairs(STATES) do
	setStateInstant(stateName)
	local ver = stormyWs.stateSync(CLOCK + (#stateName * 0.01), true)
	assert(ver ~= nil)
	local profile = Profiles[stateName]
	local maxSteep, steepSum = 0, 0
	for i = 1, #stormyWs._waves do
		local w = stormyWs._waves[i]
		local mult = profile[LAYER_PROFILE[w.Layer]]
		assert(math.abs(w.amplitude - w.baseAmplitude * mult) < 1e-6,
			string.format("%s %s amplitude multiplier wrong", stateName, w.Key))
		assert(math.abs(w.Q * w.wavenumber * w.amplitude - w.steepness) < 1e-9, "Q/k/A invariant")
		assert(w.steepness <= profile.MaxComponentSteepness + 1e-9, stateName .. " per-component cap exceeded")
		maxSteep = math.max(maxSteep, w.steepness)
		steepSum += w.steepness
	end
	assert(math.abs(steepSum - profile.SteepnessBudget) < 1e-6,
		string.format("%s steepness sum %.4f != budget %.4f", stateName, steepSum, profile.SteepnessBudget))
	assert(steepSum <= 0.85 + 1e-9, stateName .. " foldover budget > 0.85")
	assert(steepSum <= profile.MaxComponentSteepness + 1e-9)
	stateHs[stateName] = stormyWs.spectrumHs
	stateSteep[stateName] = steepSum
	-- geometry (phases/wavelengths/directions/omega) must be untouched
	assertGeometryEqual(baselineGeometry, snapshotWaveGeometry(stormyWs), stateName)
end
for i = 2, #STATES do
	assert(stateHs[STATES[i]] > stateHs[STATES[i - 1]],
		string.format("Hs did not grow %s -> %s", STATES[i - 1], STATES[i]))
	assert(stateSteep[STATES[i]] > stateSteep[STATES[i - 1]], "steepness budget did not grow")
end
-- Small chop must not be blown up to create huge seas: chop amplitude growth < long growth.
setStateInstant("Small")
stormyWs.stateSync(CLOCK, true)
local longSmall = findWave(stormyWs, "longA").amplitude
local chopSmall = findWave(stormyWs, "chopA").amplitude
setStateInstant("Phenomenal")
stormyWs.stateSync(CLOCK, true)
local longPhen = findWave(stormyWs, "longA").amplitude
local chopPhen = findWave(stormyWs, "chopA").amplitude
assert(longPhen / longSmall > chopPhen / chopSmall * 1.2, "chop grew too much relative to long swell")
assert(chopPhen < longPhen * 0.5, "small chop dominates huge sea")
print(string.format("state scaling: Hs Small=%.1f Moderate=%.1f Rough=%.1f VeryRough=%.1f Huge=%.1f VeryHuge=%.1f Phenomenal=%.1f",
	stateHs.Small, stateHs.Moderate, stateHs.Rough, stateHs.VeryRough, stateHs.Huge, stateHs.VeryHuge, stateHs.Phenomenal))
print(string.format("foldover sum QkA: Small=%.2f Moderate=%.2f Rough=%.2f VeryRough=%.2f Huge=%.2f VeryHuge=%.2f Phenomenal=%.2f (cap 0.85)",
	stateSteep.Small, stateSteep.Moderate, stateSteep.Rough, stateSteep.VeryRough, stateSteep.Huge, stateSteep.VeryHuge, stateSteep.Phenomenal))
print(string.format("growth Small->Phenomenal: longA x%.2f chopA x%.2f", longPhen / longSmall, chopPhen / chopSmall))

-- ---------------------------------------------------------------------------
-- 4b. Persistent background Hs bands (StormWaveSet.baseHs, non-packet)
-- ---------------------------------------------------------------------------
-- Documented estimator: StormWaveSet.baseHs = 4*sqrt(0.5*sum(A^2)) over all
-- non-packet components, in studs.  Convert to metres with PhysicsUnits.
-- The stormy preset is calibrated to 18 studs spectrum Hs at VeryRough, which
-- includes the localized hugeA packet; its persistent non-packet baseHs is
-- smaller.  Anchor the calibrated VeryRough baseline to the midpoint of the
-- declared VeryRough Douglas band (5 m) before checking the seven declared
-- metadata bands, allowing a small 0.05 m discretization tolerance.
local function nonPacketHsMeters(ws)
	local sum = 0.0
	for i = 1, #ws._waves do
		local w = ws._waves[i]
		if w.packet == nil and w.group ~= "rogue" then
			sum += w.amplitude * w.amplitude
		end
	end
	return PhysicsUnits.StudsToMeters(4.0 * math.sqrt(0.5 * sum))
end

local packetWave = findWave(stormyWs, "hugeA")
assert(packetWave ~= nil and packetWave.packet ~= nil and packetWave.group == "rogue",
	"rare localized huge packet component missing")
setStateInstant("VeryRough")
stormyWs.stateSync(CLOCK, true)
local liveVeryRoughHs = nonPacketHsMeters(stormyWs)
assert(math.abs(liveVeryRoughHs - PhysicsUnits.StudsToMeters(stormyWs.baseHs)) < 1e-6,
	"baseHs estimator disagrees with StormWaveSet.baseHs")
assert(stormyWs.spectrumHs > stormyWs.baseHs + 1e-6,
	"rare localized packet must be excluded from baseHs estimator")
local veryRoughProfile = Profiles.VeryRough
local hsAnchorMeters = (veryRoughProfile.HsMinMeters + veryRoughProfile.HsMaxMeters) * 0.5
local hsAnchorScale = hsAnchorMeters / liveVeryRoughHs
local HS_TOLERANCE_M = 0.05
local stateBackgroundHs = {}
for _, stateName in ipairs(STATES) do
	setStateInstant(stateName)
	stormyWs.stateSync(CLOCK, true)
	local liveMeters = nonPacketHsMeters(stormyWs)
	assert(math.abs(liveMeters - PhysicsUnits.StudsToMeters(stormyWs.baseHs)) < 1e-6,
		stateName .. " baseHs estimator mismatch")
	local estimatedMeters = liveMeters * hsAnchorScale
	local profile = Profiles[stateName]
	assert(estimatedMeters >= profile.HsMinMeters - HS_TOLERANCE_M
		and estimatedMeters <= profile.HsMaxMeters + HS_TOLERANCE_M,
		string.format("%s background Hs %.3f m outside declared [%.2f, %.2f] m",
			stateName, estimatedMeters, profile.HsMinMeters, profile.HsMaxMeters))
	stateBackgroundHs[stateName] = estimatedMeters
end
for i = 2, #STATES do
	local prev = Profiles[STATES[i - 1]]
	local cur = Profiles[STATES[i]]
	assert(prev.HsMaxMeters <= cur.HsMinMeters + 1e-9, "declared Douglas Hs bands not contiguous")
	assert(stateBackgroundHs[STATES[i]] > stateBackgroundHs[STATES[i - 1]],
		"background Hs did not grow with state")
end
print(string.format("background Hs bands (anchored VeryRough %.2f m): Small=%.2f Moderate=%.2f Rough=%.2f VeryRough=%.2f Huge=%.2f VeryHuge=%.2f Phenomenal=%.2f m",
	hsAnchorMeters, stateBackgroundHs.Small, stateBackgroundHs.Moderate, stateBackgroundHs.Rough,
	stateBackgroundHs.VeryRough, stateBackgroundHs.Huge, stateBackgroundHs.VeryHuge, stateBackgroundHs.Phenomenal))

-- ---------------------------------------------------------------------------
-- 4c. Transient windSeaScale: smooth, clamped 0..1.5, only WindSea+Chop
-- ---------------------------------------------------------------------------
Controller.clearWindSeaScale(0)
setStateInstant("VeryRough")
stormyWs.stateSync(CLOCK, true)
local windBaseGeom = snapshotWaveGeometry(stormyWs)
local windBaseAmps = {}
for i = 1, #stormyWs._waves do windBaseAmps[i] = stormyWs._waves[i].amplitude end
local scaleStart = CLOCK
Controller.setWindSeaScale(0.25)
assert(math.abs(Controller.getWindSeaScaleTarget() - 0.25) < 1e-9, "wind sea scale target wrong")
local immediate = Controller.getStateAt(scaleStart)
assert(math.abs(immediate.WindSea - veryRoughProfile.WindSea) < 1e-9, "wind sea scale snapped at start")
assert(math.abs(immediate.Chop - veryRoughProfile.Chop) < 1e-9, "chop scale snapped at start")
local midT = scaleStart + 2.0 -- default 4 s smoothstep: alpha = 0.5
local midState = Controller.getStateAt(midT)
local midScale = 0.625 -- 1.0 + (0.25 - 1.0) * smoothstep(0.5)
assert(math.abs(Controller.getWindSeaScale(midT) - midScale) < 0.02, "wind sea scale not smooth at midpoint")
assert(math.abs(midState.WindSea - veryRoughProfile.WindSea * midScale) < 0.02, "WindSea did not compose smoothly")
assert(math.abs(midState.Chop - veryRoughProfile.Chop * midScale) < 0.02, "Chop did not compose smoothly")
assert(math.abs(midState.LongSwell - veryRoughProfile.LongSwell) < 1e-9, "LongSwell changed during wind sea scale")
assert(math.abs(midState.CrossSwell - veryRoughProfile.CrossSwell) < 1e-9, "CrossSwell changed during wind sea scale")
local fullT = scaleStart + 4.0
assert(math.abs(Controller.getWindSeaScale(fullT) - 0.25) < 1e-9, "wind sea scale did not reach target")
stormyWs.stateSync(fullT, true)
local windCount, chopCount, swellCount = 0, 0, 0
for i = 1, #stormyWs._waves do
	local w = stormyWs._waves[i]
	local profileKey = LAYER_PROFILE[w.Layer]
	local expected = w.baseAmplitude * veryRoughProfile[profileKey]
	if profileKey == "WindSea" or profileKey == "Chop" then
		expected *= 0.25
	end
	if w.Layer == "WindSea" then
		windCount += 1
	elseif w.Layer == "ShortChop" or w.Layer == "MicroDetail" then
		chopCount += 1
	else
		swellCount += 1
	end
	assert(math.abs(w.amplitude - expected) < 1e-6,
		string.format("windSeaScale amplitude wrong for %s (%s)", w.Key, w.Layer))
end
assert(windCount > 0 and chopCount > 0 and swellCount > 0, "wind sea scale layer coverage missing")
assertGeometryEqual(windBaseGeom, snapshotWaveGeometry(stormyWs), "windSeaScale")
assert(math.abs(stormyWs.steepnessSum - veryRoughProfile.SteepnessBudget) < 1e-6,
	"windSeaScale broke foldover budget")
-- clamp 0..1.5
Controller.setWindSeaScale(5, 0)
assert(Controller.getWindSeaScale(fullT) == 1.5, "windSeaScale upper clamp failed")
Controller.setWindSeaScale(-2, 0)
assert(Controller.getWindSeaScale(fullT) == 0.0, "windSeaScale lower clamp failed")
local zeroState = Controller.getStateAt(fullT)
assert(math.abs(zeroState.WindSea) < 1e-9, "zero wind sea scale must zero WindSea")
assert(math.abs(zeroState.LongSwell - veryRoughProfile.LongSwell) < 1e-9, "zero wind sea scale touched LongSwell")
Controller.clearWindSeaScale(0)
assert(math.abs(Controller.getWindSeaScale(fullT) - 1.0) < 1e-9, "clearWindSeaScale did not restore 1.0")
stormyWs.stateSync(fullT, true)
for i = 1, #stormyWs._waves do
	assert(math.abs(stormyWs._waves[i].amplitude - windBaseAmps[i]) < 1e-6,
		"clearWindSeaScale did not restore amplitudes")
end
print("windSeaScale: OK (smooth 4s, clamped 0..1.5, only WindSea+Chop, phase/foldover preserved)")

-- ---------------------------------------------------------------------------
-- 5. Rare wave-set escalation: deterministic, smooth, phase-continuous, 2-3 long swells
-- ---------------------------------------------------------------------------
setStateInstant("VeryRough")
stormyWs.stateSync(CLOCK, true)
local baseGeomEsc = snapshotWaveGeometry(stormyWs)
local baseAmpsEsc = {}
for i = 1, #stormyWs._waves do baseAmpsEsc[i] = stormyWs._waves[i].amplitude end
local ESC_PERIOD = 60
Controller.setEscalationConfig({ Enabled = true, CooldownSeconds = ESC_PERIOD, JitterSeconds = 0, Rarity = 1, AttackSeconds = 2, HoldSeconds = 2, ReleaseSeconds = 4, Boost = 0.42 })
Controller.clearRareSet()
local cycle = math.floor(CLOCK / ESC_PERIOD)
local escStart = cycle * ESC_PERIOD
local eBefore = Controller.getEscalationAt(escStart - 0.1)
assert(eBefore.strength == 0, "escalation should be 0 before start")
local eAttack = Controller.getEscalationAt(escStart + 1)
assert(math.abs(eAttack.strength - 0.5) < 1e-9, "escalation attack should be smoothstep 0.5")
local eHold = Controller.getEscalationAt(escStart + 3)
assert(math.abs(eHold.strength - 1.0) < 1e-9, "escalation hold should be 1")
local eRelease = Controller.getEscalationAt(escStart + 6)
assert(math.abs(eRelease.strength - 0.5) < 1e-9, "escalation release should be smoothstep 0.5")
local eAfter = Controller.getEscalationAt(escStart + 8.5)
assert(eAfter.strength == 0, "escalation should decay to 0")
-- deterministic same query
assert(Controller.getEscalationAt(escStart + 3).strength == eHold.strength, "escalation not deterministic")
local nextStart = Controller.getNextEscalation(escStart + 8.5)
assert(nextStart ~= nil and nextStart > escStart + 8.5, "next escalation not scheduled")

CLOCK = escStart + 3
stormyWs.stateSync(CLOCK, true)
assertGeometryEqual(baseGeomEsc, snapshotWaveGeometry(stormyWs), "escalation")
local boostedKeys, unchangedKeys = 0, 0
for i = 1, #stormyWs._waves do
	local w = stormyWs._waves[i]
	local ratio = w.amplitude / baseAmpsEsc[i]
	-- geometry/steepness sum stays within profile budget
	if w.Layer == "LongSwell" then
		local weight = w.escalationWeight or 0
		local expected = 1.0 + eHold.strength * 0.42 * weight
		assert(math.abs(ratio - expected) < 1e-6,
			string.format("escalation boost wrong for %s: %.4f vs %.4f", w.Key, ratio, expected))
		if weight > 0 then
			boostedKeys += 1
		else
			unchangedKeys += 1
		end
	else
		assert(math.abs(ratio - 1.0) < 1e-6, "non long-swell wave changed during escalation")
		unchangedKeys += 1
	end
end
assert(boostedKeys >= 2 and boostedKeys <= 3, "escalation must boost 2-3 long-swell components")
assert(unchangedKeys > 0)
assert(math.abs(stormyWs.steepnessSum - Profiles.VeryRough.SteepnessBudget) < 1e-6, "escalation broke foldover budget")
-- decay returns to baseline
CLOCK = escStart + 9
stormyWs.stateSync(CLOCK, true)
for i = 1, #stormyWs._waves do
	assert(math.abs(stormyWs._waves[i].amplitude - baseAmpsEsc[i]) < 1e-6, "escalation did not decay")
end
-- manual trigger API
Controller.setEscalationConfig({ Enabled = false })
Controller.triggerRareSet({ startTime = 5000, attack = 1, hold = 2, release = 2 })
assert(Controller.getEscalationAt(5001.5).active == true, "manual rare set not active")
assert(Controller.getEscalationAt(5006).active == false, "manual rare set did not end")
Controller.clearRareSet()
disableEscalation()
print("rare escalation: OK (deterministic schedule, smooth 6s envelope, 3 long swells boosted, phase-continuous, decays)")

-- ---------------------------------------------------------------------------
-- 6. Foam/breaking localization + state thresholds
-- ---------------------------------------------------------------------------
local function foamStats(ws)
	local scratch = OceanWaves.newSampleTable()
	local n, samples, foamCount, breakingSum, maskSum, maxMask = 31, 0, 0, 0, 0, 0
	for iz = 0, n - 1 do
		local z = -450 + iz * (900 / (n - 1))
		for ix = 0, n - 1 do
			local x = -450 + ix * (900 / (n - 1))
			OceanWaves.sampleInto(scratch, ws, x, z, CLOCK + 12.3)
			samples += 1
			breakingSum += scratch.breaking
			maskSum += scratch.foamMask
			maxMask = math.max(maxMask, scratch.foamMask)
			if scratch.foamSource > 0 then foamCount += 1 end
			assert(scratch.breaking >= 0 and scratch.breaking <= 1, "breaking out of range")
			assert(scratch.foamMask >= 0 and scratch.foamMask <= 1, "foamMask out of range")
			assert(math.abs(scratch.breaking - scratch.foamSource) < 1e-9, "breaking != foamSource")
			if scratch.foamSource > 0 then
				assert(scratch.jacobian < ws.config.foamThreshold, "foamSource without compression")
			end
		end
	end
	return { foamFrac = foamCount / samples, breaking = breakingSum / samples, mask = maskSum / samples, maxMask = maxMask }
end
local foamByState = {}
for _, stateName in ipairs({ "Small", "Moderate", "VeryRough", "Huge", "Phenomenal" }) do
	setStateInstant(stateName)
	stormyWs.stateSync(CLOCK, true)
	local fs = foamStats(stormyWs)
	foamByState[stateName] = fs
	local thresholdBase = Config.Spectrum.FoamThresholdBase or 0.74
	local thresholdSlope = Config.Spectrum.FoamThresholdBreakSlope or 0.50
	local thresholdExpected = math.clamp(thresholdBase - (Profiles[stateName].BreakThreshold - 0.74) * thresholdSlope, 0.50, 0.85)
	assert(math.abs(stormyWs.config.foamThreshold - thresholdExpected) < 1e-9, stateName .. " foam threshold mismatch")
	assert(math.abs(stormyWs.config.foamMultiplier - Profiles[stateName].Foam) < 1e-9, stateName .. " foam multiplier mismatch")
end
assert(foamByState.Small.foamFrac < foamByState.Moderate.foamFrac + 1e-9, "foam not sparser in Small")
assert(foamByState.Moderate.foamFrac < foamByState.VeryRough.foamFrac, "foam did not grow Moderate->VeryRough")
assert(foamByState.VeryRough.foamFrac < foamByState.Huge.foamFrac, "foam did not grow VeryRough->Huge")
assert(foamByState.Phenomenal.foamFrac < 0.25, "Phenomenal foam became a white carpet")
assert(foamByState.Small.foamFrac < 0.03, "Small foam not sparse")
assert(foamByState.Small.mask < foamByState.VeryRough.mask and foamByState.VeryRough.mask < foamByState.Phenomenal.mask, "foamMask not state scaled")
print(string.format("foam/breaking: Small=%.2f%% VeryRough=%.2f%% Huge=%.2f%% Phenomenal=%.2f%% (max mask %.2f)",
	100 * foamByState.Small.foamFrac, 100 * foamByState.VeryRough.foamFrac, 100 * foamByState.Huge.foamFrac,
	100 * foamByState.Phenomenal.foamFrac, foamByState.Phenomenal.maxMask))

-- ---------------------------------------------------------------------------
-- 7. Crest distribution / class rarity at the playable base states
-- ---------------------------------------------------------------------------
local function evaluateClassContributions(ws, baseX, baseZ, t)
	local cfg = ws.config
	local ts = t * cfg.timeScale
	local contrib = { small = 0, medium = 0, big = 0, huge = 0 }
	for i = 1, #ws._waves do
		local w = ws._waves[i]
		local theta = w.wavenumber * (w.directionX * baseX + w.directionZ * baseZ)
			- w.angularFrequency * ts + w.phase
		local env = 1
		if w.packet ~= nil then
			local pk = w.packet
			local s = w.directionX * baseX + w.directionZ * baseZ
			local u = -w.directionZ * baseX + w.directionX * baseZ
			local wrapLen = math.max(pk.wrapLength, 1)
			local rel = (s - pk.s0 - pk.groupSpeed * (ts - (pk.referenceTime or 0) * cfg.timeScale)) / wrapLen
			rel -= math.floor(rel)
			local sRel = (rel - 0.5) * wrapLen
			local a = sRel / math.max(pk.sigmaAlong, 1)
			local b = (u - pk.u0) / math.max(pk.sigmaCross, 1)
			env = math.exp(-(a * a + b * b))
			local md, mr, mp = pk.modDepth or 0, pk.modRate or 0, pk.modPhase or 0
			if md ~= 0 and mr ~= 0 then
				env *= 1.0 + md * math.sin(mr * sRel + mp)
			end
		end
		local cls = w.Class or "medium"
		contrib[cls] = (contrib[cls] or 0) + w.amplitude * env * math.sin(theta)
	end
	return contrib
end

local function crestStats(ws)
	local scratch = OceanWaves.newSampleTable()
	local n = 29
	local grid = {}
	for ti = 0, 7 do
		local t = CLOCK + ti * 6.7 + 1.3
		for iz = 0, n - 1 do
			local z = -480 + iz * (960 / (n - 1))
			for ix = 0, n - 1 do
				local x = -480 + ix * (960 / (n - 1))
				OceanWaves.sampleInto(scratch, ws, x, z, t)
				grid[#grid + 1] = scratch.y
			end
		end
	end
	local sorted = sortCopy(grid)
	local spatial = {
		p50 = percentile(sorted, 50), p90 = percentile(sorted, 90),
		p95 = percentile(sorted, 95), p99 = percentile(sorted, 99), max = sorted[#sorted],
	}
	local peaks = {}
	local dom = { small = 0, medium = 0, big = 0, huge = 0 }
	local info = OceanWaves.newSampleTable()
	local pts = { { 0, 0 }, { 130, -80 }, { -150, 140 }, { 55, 105 } }
	for pi = 1, #pts do
		local px0, pz0 = pts[pi][1], pts[pi][2]
		local ys, bases = {}, {}
		for si = 0, 3000 do
			local t = CLOCK + 80 + si * 0.1
			OceanWaves.getSurfaceInfo(ws, px0, pz0, t, nil, info)
			ys[si + 1] = info.y
			bases[si + 1] = { info.baseX, info.baseZ }
		end
		for si = 2, 3000 do
			local y0, y1, y2 = ys[si - 1], ys[si], ys[si + 1]
			if y1 > y0 and y1 >= y2 then
				peaks[#peaks + 1] = y1
				local c = evaluateClassContributions(ws, bases[si][1], bases[si][2], CLOCK + 80 + (si - 1) * 0.1)
				local best, bestV = "small", -math.huge
				for _, cls in ipairs(CLASS_ORDER) do
					if c[cls] > bestV then best, bestV = cls, c[cls] end
				end
				dom[best] = dom[best] + 1
			end
		end
	end
	table.sort(peaks)
	return {
		spatial = spatial,
		peakCount = #peaks,
		peaks = {
			p50 = percentile(peaks, 50), p90 = percentile(peaks, 90),
			p95 = percentile(peaks, 95), p99 = percentile(peaks, 99), max = peaks[#peaks] or 0,
		},
		dom = dom,
	}
end

local crestByPreset = {}
for _, presetName in ipairs({ "calm", "normal", "stormy" }) do
	local ws = waveSetFor(presetName)
	setStateInstant("VeryRough")
	ws.stateSync(CLOCK, true)
	local stats = crestStats(ws)
	crestByPreset[presetName] = stats
	local d = stats.dom
	local total = stats.peakCount > 0 and stats.peakCount or 1
	local hugeFrac = (d.huge or 0) / total
	local bigFrac = (d.big or 0) / total
	local smFrac = ((d.small or 0) + (d.medium or 0)) / total
	local classCounts = ws.classCounts
	print(string.format("  %-6s spatial p90/p95/p99/max=%.2f/%.2f/%.2f/%.2f peaks p90/p95/p99/max=%.2f/%.2f/%.2f/%.2f dom small=%.1f%% med=%.1f%% big=%.1f%% huge=%.1f%%",
		presetName, stats.spatial.p90, stats.spatial.p95, stats.spatial.p99, stats.spatial.max,
		stats.peaks.p90, stats.peaks.p95, stats.peaks.p99, stats.peaks.max,
		100 * (d.small or 0) / total, 100 * (d.medium or 0) / total, 100 * (d.big or 0) / total, 100 * hugeFrac))
	if presetName == "calm" then
		assert((classCounts.huge or 0) == 0 and (d.huge or 0) == 0, "calm should have no huge waves")
	else
		assert((classCounts.huge or 0) == 1, presetName .. " should have one huge packet")
		assert(d.huge > 0, presetName .. " never produced a huge-dominant crest")
		assert(hugeFrac < 0.10, string.format("%s huge peak fraction %.3f too high", presetName, hugeFrac))
		assert(hugeFrac < bigFrac * 0.6, string.format("%s huge peaks not rarer than big (%.3f vs %.3f)", presetName, hugeFrac, bigFrac))
		assert(bigFrac < smFrac, string.format("%s big peaks not rarer than small/medium (%.3f vs %.3f)", presetName, bigFrac, smFrac))
		assert(smFrac > 0.60, string.format("%s small/medium peak share %.3f too low", presetName, smFrac))
	end
end
assert(crestByPreset.calm.peaks.max < crestByPreset.normal.peaks.max and crestByPreset.normal.peaks.max < crestByPreset.stormy.peaks.max,
	"preset crest maxima not ascending")

-- ---------------------------------------------------------------------------
-- 8. Fast-path vs shared reference sampler at multiple sea states
-- ---------------------------------------------------------------------------
local function fastVsReference(ws, time, samples)
	local cfg = ws.config
	local list = OceanWaves.listWaves(ws)
	local timeScale = cfg.timeScale
	local waveFilter = cfg.FilterWavelength or 0
	local kdx, kdz, amp, hdx, hdz, omegaScaled, phase = {}, {}, {}, {}, {}, {}, {}
	local count = 0
	local pk = { count = 0, dx = {}, dz = {}, amp = {}, hdx = {}, hdz = {}, kdx = {}, kdz = {}, omegaScaled = {}, phase = {}, s0 = {}, u0 = {}, cg = {}, invSA = {}, invSC = {}, wrap = {}, tRefScaled = {}, md = {}, mr = {}, mp = {} }
	for i = 1, #list do
		local w = list[i]
		local use = w.amplitude > 1e-6 and w.steepness > 0
		if waveFilter > 0 then use = use and w.wavelength >= waveFilter end
		if use then
			local k = w.wavenumber
			local horiz = w.steepness / k
			if w.packet ~= nil then
				local n = pk.count + 1
				local p = w.packet
				pk.count = n
				pk.dx[n], pk.dz[n] = w.directionX, w.directionZ
				pk.amp[n] = w.amplitude
				pk.hdx[n], pk.hdz[n] = horiz * w.directionX, horiz * w.directionZ
				pk.kdx[n], pk.kdz[n] = k * w.directionX, k * w.directionZ
				pk.omegaScaled[n] = w.angularFrequency * timeScale
				pk.phase[n] = w.phase
				pk.s0[n], pk.u0[n] = p.s0, p.u0
				pk.cg[n] = p.groupSpeed
				pk.invSA[n] = 1 / math.max(p.sigmaAlong, 1)
				pk.invSC[n] = 1 / math.max(p.sigmaCross, 1)
				pk.wrap[n] = math.max(p.wrapLength, 1)
				pk.tRefScaled[n] = (p.referenceTime or 0) * timeScale
				pk.md[n], pk.mr[n], pk.mp[n] = p.modDepth or 0, p.modRate or 0, p.modPhase or 0
			else
				count += 1
				kdx[count] = k * w.directionX
				kdz[count] = k * w.directionZ
				amp[count] = w.amplitude
				hdx[count] = horiz * w.directionX
				hdz[count] = horiz * w.directionZ
				omegaScaled[count] = w.angularFrequency * timeScale
				phase[count] = w.phase
			end
		end
	end
	assert(count + pk.count == ws.waveCount, "fast path count mismatch")
	local originPhase = {}
	for i = 1, count do originPhase[i] = phase[i] - omegaScaled[i] * time end
	local tScaled = time * timeScale
	local pkConstS, pkConstU = {}, {}
	for i = 1, pk.count do
		pkConstS[i] = -pk.s0[i] - pk.cg[i] * (tScaled - pk.tRefScaled[i])
		pkConstU[i] = -pk.u0[i]
	end
	local scratch = OceanWaves.newSampleTable()
	local maxPosErr = 0
	local rng = 1234567
	for _ = 1, samples do
		rng = (rng * 1664525 + 1013904223) % 4294967296
		local lx = ((rng / 4294967296) * 2 - 1) * 550
		rng = (rng * 1664525 + 1013904223) % 4294967296
		local lz = ((rng / 4294967296) * 2 - 1) * 550
		OceanWaves.sampleInto(scratch, ws, lx, lz, time)
		local refX, refY, refZ = scratch.x, scratch.y, scratch.z
		local dispX, dispZ, y = 0, 0, 0
		for i = 1, count do
			local th = kdx[i] * lx + kdz[i] * lz + originPhase[i]
			dispX += hdx[i] * math.cos(th)
			dispZ += hdz[i] * math.cos(th)
			y += amp[i] * math.sin(th)
		end
		for i = 1, pk.count do
			local dirX, dirZ = pk.dx[i], pk.dz[i]
			local s = dirX * lx + dirZ * lz + pkConstS[i]
			local u = -dirZ * lx + dirX * lz + pkConstU[i]
			local rel = s / pk.wrap[i]
			rel -= math.floor(rel)
			local sRel = (rel - 0.5) * pk.wrap[i]
			local a = sRel * pk.invSA[i]
			local b = u * pk.invSC[i]
			local e = math.exp(-(a * a + b * b))
			local md, mr, mp = pk.md[i], pk.mr[i], pk.mp[i]
			if md ~= 0 and mr ~= 0 then
				e *= 1.0 + md * math.sin(mr * sRel + mp)
			end
			local th = pk.kdx[i] * lx + pk.kdz[i] * lz + (pk.phase[i] - pk.omegaScaled[i] * time)
			dispX += pk.hdx[i] * e * math.cos(th)
			dispZ += pk.hdz[i] * e * math.cos(th)
			y += pk.amp[i] * e * math.sin(th)
		end
		local pe = math.sqrt((lx + dispX - refX) ^ 2 + (y - refY) ^ 2 + (lz + dispZ - refZ) ^ 2)
		maxPosErr = math.max(maxPosErr, pe)
	end
	return maxPosErr, count, pk.count
end

for _, stateName in ipairs({ "Small", "VeryRough", "Huge", "Phenomenal" }) do
	setStateInstant(stateName)
	local t = CLOCK + 44.25
	stormyWs.stateSync(t, true)
	stormyWs._stateSyncLocked = true
	local err, count, pkCount = fastVsReference(stormyWs, t, 192)
	assert(err < 1e-4, string.format("%s fast/reference MaxPosErr %.3e >= 1e-4", stateName, err))
	print(string.format("  fast/reference %-10s waves=%d+%d MaxPosErr=%.2e", stateName, count, pkCount, err))
	stormyWs._stateSyncLocked = false
end

-- Legacy shared sampler API self-test must still pass.
local st = OceanWaves.selfTest()
assert(st.ok, "OceanWaves.selfTest() failed")
print(string.format("OceanWaves.selfTest ok=%s maxH=%.2e maxN=%.2e minJ=%.3f",
	tostring(st.ok), st.maxHeightError, st.maxNormalError, st.minJacobian))

print("\nALL SEA-STATE / WAVE-FIELD CHECKS PASSED")
