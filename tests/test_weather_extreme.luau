-- Pure Lune validation for the Extreme rare-set wiring, wind calibration and
-- deterministic smooth gust envelope (master addendum 4.2 / LightingWeatherR2).
-- Run: lune run tests/test_weather_extreme.luau

local roblox = require("@lune/roblox")
Color3 = roblox.Color3
Vector3 = roblox.Vector3
Vector2 = roblox.Vector2
workspace = { GetServerTimeNow = function() return 1000.0 end }
game = { GetService = function(_, _name) return {} end }
script = {}

local StormPresets = require("../src/storm/StormPresets")
local Director = require("../src/storm/StormWeatherDirector")
local Stages = Director.Stages
local Wind = Director.WindTimeline
local Rare = Director.RareSetTimeline
local Profiles = require("../src/shared/SeaStateProfiles")
local Controller = require("../src/shared/SeaStateController")
local ShipConfig = require("../src/ship/ShipConfig")
local ShipSailingController = require("../src/ship/ShipSailingController")

Controller.setProfiles(Profiles)
local CLOCK = 1000.0
Controller.setClock(function() return CLOCK end)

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
	return type(a) == "number" and type(b) == "number" and math.abs(a - b) <= (eps or 1e-6)
end

-- 1. Stage table: presets, Extreme policy/window, rare-set schedule --------
local STAGE_NAMES = { "Lull", "StormBuilding", "FullStorm", "Squall", "Extreme", "EyeRelief" }
for _, name in ipairs(STAGE_NAMES) do
	check(Stages[name] ~= nil, "stage exists: " .. name)
	check(Stages[name].Wind ~= nil and type(Stages[name].Wind.Magnitude) == "number", "stage wind vector: " .. name)
	check(type(Stages[name].SeaState) == "string", "stage sea state: " .. name)
end
check(Stages.Lull.StormPreset == "calm", "Lull maps to calm preset (calm reachable)")
check(Stages.StormBuilding.StormPreset == "overcast", "StormBuilding stays overcast")
check(Stages.FullStorm.StormPreset == "storm", "FullStorm stays storm")
check(Stages.Squall.StormPreset == "storm", "Squall stays storm")
check(Stages.Extreme.StormPreset == "storm", "Extreme stays storm")
check(Stages.EyeRelief.StormPreset == "overcast", "EyeRelief stays overcast (not clear calm)")
check(type(StormPresets.Presets.calm) == "table", "calm preset data preserved")
check(type(StormPresets.Presets.overcast) == "table", "overcast preset data preserved")
check(type(StormPresets.Presets.storm) == "table", "storm preset data preserved")
check(StormPresets.DefaultPreset == "storm", "default preset unchanged")

check(Stages.Extreme.SeaState == "VeryHuge", "Extreme sustained baseline is VeryHuge")
check(Stages.Extreme.ExtremePolicy == "VeryHugeSustained+RareSet", "Extreme policy string")
check(Stages.Extreme.RareSetTelegraphSeconds == 6, "Extreme telegraph 6 s")
check(Stages.Extreme.RareSetHoldSeconds == 8, "Extreme hold 8 s")
check(Stages.Extreme.RareSetRecoverySeconds == 14, "Extreme recovery 14 s")
check(near(Stages.Extreme.RareSetBoost or 0, 0.42), "Extreme rare-set boost 0.42")
check((Stages.Extreme.RareSetIntervalSeconds or 0) >= 20, "Extreme rare-set repeat gap leaves breathing room")

-- 2. Wind calibration targets and heading preservation ----------------------
local HEAD_X, HEAD_Z = 22, -10
local HEAD_LEN = math.sqrt(HEAD_X * HEAD_X + HEAD_Z * HEAD_Z)
local EXPECTED_MAG = {
	Lull = 20,
	StormBuilding = 41,
	FullStorm = 59,
	Squall = 80,
	Extreme = 100,
	EyeRelief = 32,
}
for name, mag in pairs(EXPECTED_MAG) do
	local w = Stages[name].Wind
	check(near(w.Magnitude, mag, 1e-4), "wind magnitude " .. name .. " == " .. mag .. " (got " .. tostring(w.Magnitude) .. ")")
	check(w.Y == 0, "wind horizontal: " .. name)
	check(near(w.X / w.Magnitude, HEAD_X / HEAD_LEN, 1e-6), "wind heading X preserved: " .. name)
	check(near(w.Z / w.Magnitude, HEAD_Z / HEAD_LEN, 1e-6), "wind heading Z preserved: " .. name)
	if name == "FullStorm" or name == "Squall" or name == "Extreme" or name == "StormBuilding" then
		check(w.Magnitude > 24.2, "storm wind raised above old 24.2 FullStorm baseline: " .. name)
	end
end
check(Stages.Squall.Wind.Magnitude > Stages.FullStorm.Wind.Magnitude, "Squall stronger than FullStorm")
check(Stages.Extreme.Wind.Magnitude > Stages.Squall.Wind.Magnitude, "Extreme stronger than Squall")
check(Stages.EyeRelief.Wind.Magnitude < Stages.StormBuilding.Wind.Magnitude, "EyeRelief eases below StormBuilding")

-- 3. Gust envelope: formula, bounds, determinism, smoothness, slow cadence ---
check(Wind.SlowHz == 0.075, "slow gust frequency 0.075 Hz")
check(Wind.MediumHz == 0.23, "medium gust frequency 0.23 Hz")
check(Wind.MinGain == 0.65 and Wind.MaxGain == 1.05, "gust clamp bounds 0.65..1.05")
local function expectedGain(t, phase)
	phase = phase or Wind.DefaultSeedPhase
	local slow = 0.5 + 0.5 * math.sin(t * 0.075 + phase)
	local medium = 0.5 + 0.5 * math.sin(t * 0.23 + phase * 1.7)
	return math.clamp(0.72 + 0.20 * slow + 0.10 * medium, 0.65, 1.05)
end
for _, t in ipairs({ 0, 1.25, 100, 1000.5, 4321.75, -17.3 }) do
	local g = Wind.gustFactor(t)
	check(near(g, expectedGain(t), 1e-9), "gust formula at t=" .. tostring(t))
	check(g >= Wind.MinGain - 1e-9 and g <= Wind.MaxGain + 1e-9, "gust bounded at t=" .. tostring(t))
end
check(Wind.gustFactor(123.456) == Wind.gustFactor(123.456), "gust deterministic same input")
check(Wind.gustFactor(123.456, 0.37) == Wind.gustFactor(123.456, 0.37), "gust deterministic default phase")
check(Wind.gustFactor(123.456, 0.37) ~= Wind.gustFactor(123.456, 1.91), "gust follows seed phase")
check(near(Wind.gustFactor(0 / 0), expectedGain(0), 1e-9), "NaN time sanitized")
check(near(Wind.gustFactor(math.huge), expectedGain(0), 1e-9), "inf time sanitized")
check(near(Wind.gustFactor(-math.huge), expectedGain(0), 1e-9), "negative inf time sanitized")
-- smooth: no jumps between adjacent 10 ms samples
local maxDelta, prevG = 0, Wind.gustFactor(2000)
for i = 1, 200 do
	local t = 2000 + i * 0.01
	local g = Wind.gustFactor(t)
	maxDelta = math.max(maxDelta, math.abs(g - prevG))
	prevG = g
end
check(maxDelta < 0.001, "gust changes smoothly (max 10 ms delta " .. tostring(maxDelta) .. ")")

-- long sweep: bounds, mean and stage targets
local sweepMin, sweepMax, sweepSum, sweepN = math.huge, -math.huge, 0, 0
local tSweep = 0
while tSweep < 4000 do
	local g = Wind.gustFactor(tSweep)
	sweepMin = math.min(sweepMin, g)
	sweepMax = math.max(sweepMax, g)
	sweepSum += g
	sweepN += 1
	tSweep += 0.05
end
local sweepMean = sweepSum / sweepN
check(sweepMin >= Wind.MinGain and sweepMin <= 0.75, "sweep min ~0.72 within clamp")
check(sweepMax <= Wind.MaxGain and sweepMax >= 1.00, "sweep max ~1.02 within clamp")
check(near(sweepMean, Wind.MeanGain, 0.02), "sweep mean ~0.87 (got " .. tostring(sweepMean) .. ")")

local function meanWind(name)
	return Stages[name].Wind.Magnitude * sweepMean
end
local function peakWind(name)
	return Stages[name].Wind.Magnitude * sweepMax
end
local function minWind(name)
	return Stages[name].Wind.Magnitude * sweepMin
end
check(meanWind("Lull") >= 14 and meanWind("Lull") <= 21, "Lull mean wind 14-21 (got " .. tostring(meanWind("Lull")) .. ")")
check(peakWind("Lull") <= 21, "Lull peak wind <= 21")
check(minWind("Lull") >= 14, "Lull minimum wind >= 14")
check(meanWind("StormBuilding") >= 29 and meanWind("StormBuilding") <= 43, "StormBuilding mean wind 29-43 (got " .. tostring(meanWind("StormBuilding")) .. ")")
check(peakWind("StormBuilding") <= 43, "StormBuilding peak wind <= 43")
check(minWind("StormBuilding") >= 29, "StormBuilding minimum wind >= 29")
check(meanWind("FullStorm") >= 46 and meanWind("FullStorm") <= 61, "FullStorm mean wind 46-61 (got " .. tostring(meanWind("FullStorm")) .. ")")
check(peakWind("FullStorm") <= 61, "FullStorm peak wind <= 61")
check(meanWind("Squall") >= 64 and meanWind("Squall") <= 82, "Squall sustained wind 64-82 (got " .. tostring(meanWind("Squall")) .. ")")
check(peakWind("Squall") <= 82, "Squall peak wind <= 82")
check(peakWind("Extreme") >= 86 and peakWind("Extreme") <= 107, "Extreme gust peak 86-107 (got " .. tostring(peakWind("Extreme")) .. ")")
check(minWind("Extreme") >= 70, "Extreme minimum wind stays storm-force")

-- apply preserves direction and scales uniformly
local base = Stages.Squall.Wind
for _, t in ipairs({ 0, 50.5, 1000, 2048.25 }) do
	local applied = Wind.apply(base, t)
	local g = Wind.gustFactor(t)
	check(near(applied.X, base.X * g, 1e-3) and near(applied.Z, base.Z * g, 1e-3), "Wind.apply scales X/Z at t=" .. tostring(t))
	check(applied.Y == 0, "Wind.apply keeps horizontal")
	check(near(applied.X / applied.Magnitude, base.X / base.Magnitude, 1e-5), "Wind.apply preserves direction")
	check(near(applied.Magnitude, base.Magnitude * g, 1e-3), "Wind.apply magnitude scaled")
end
check(Wind.apply(nil, 1) == nil, "Wind.apply nil safe")
check(Wind.apply(base, 0 / 0).Magnitude > 0, "Wind.apply NaN time safe")

-- 4. Rare-set timeline pure helpers -----------------------------------------
local A, H, R = 6, 8, 14
local TOTAL = A + H + R
local T0 = 1000.0
check(Rare.totalDuration(A, H, R) == TOTAL, "totalDuration 28")
check(Rare.totalDuration(nil, nil, nil) == 0, "totalDuration nil safe")
check(Rare.quantize(1000.049) == 1000.0 or near(Rare.quantize(1000.049), 1000.0, 1e-9), "quantize floors to 0.05")
check(near(Rare.quantize(1000.06), 1000.05, 1e-9), "quantize steps 0.05")
check(Rare.stageAt(T0 - 0.01, T0, A, H, R) == "Idle", "stage before start Idle")
check(Rare.stageAt(T0, T0, A, H, R) == "Telegraph", "stage at start Telegraph")
check(Rare.stageAt(T0 + 5.99, T0, A, H, R) == "Telegraph", "stage end Telegraph")
check(Rare.stageAt(T0 + 6, T0, A, H, R) == "Hold", "stage at TelegraphEnd Hold")
check(Rare.stageAt(T0 + 13.99, T0, A, H, R) == "Hold", "stage end Hold")
check(Rare.stageAt(T0 + 14, T0, A, H, R) == "Recovery", "stage at HoldEnd Recovery")
check(Rare.stageAt(T0 + 27.99, T0, A, H, R) == "Recovery", "stage end Recovery")
check(Rare.stageAt(T0 + 28, T0, A, H, R) == "Idle", "stage at ReleaseEnd Idle")
check(Rare.stageAt(T0 + 40, T0, A, H, R) == "Idle", "stage after end Idle")

check(Rare.strengthAt(T0 - 1, T0, A, H, R) == 0, "strength before start 0")
check(Rare.strengthAt(T0, T0, A, H, R) == 0, "strength at start 0")
check(near(Rare.strengthAt(T0 + 3, T0, A, H, R), 0.5), "strength mid-Telegraph 0.5")
check(near(Rare.strengthAt(T0 + 6, T0, A, H, R), 1), "strength at TelegraphEnd 1")
check(near(Rare.strengthAt(T0 + 10, T0, A, H, R), 1), "strength mid-Hold 1")
check(near(Rare.strengthAt(T0 + 14, T0, A, H, R), 1), "strength at HoldEnd 1")
check(near(Rare.strengthAt(T0 + 21, T0, A, H, R), 0.5), "strength mid-Recovery 0.5")
check(near(Rare.strengthAt(T0 + 28, T0, A, H, R), 0), "strength at ReleaseEnd 0")
check(Rare.strengthAt(T0 + 29, T0, A, H, R) == 0, "strength after end 0")

check(near(Rare.timeToPeak(T0, T0, A), A), "timeToPeak at start")
check(near(Rare.timeToPeak(T0 + 10, T0, A), 0), "timeToPeak past peak")
check(near(Rare.timeToEnd(T0, T0, A, H, R), TOTAL), "timeToEnd at start")
check(near(Rare.timeToEnd(T0 + 20, T0, A, H, R), 8), "timeToEnd mid set")
check(near(Rare.nextStartTime(T0, A, H, R, 40), T0 + TOTAL + 40), "nextStartTime deterministic gap")
check(near(Rare.nextStartTime(T0, A, H, R, -5), T0 + TOTAL), "nextStartTime clamps negative gap")

check(Rare.shouldAutoStart(T0 + TOTAL + 40, T0 + TOTAL + 40, false, "Extreme"), "auto start due in Extreme")
check(not Rare.shouldAutoStart(T0 + TOTAL + 39, T0 + TOTAL + 40, false, "Extreme"), "auto not before due")
check(not Rare.shouldAutoStart(T0 + 100, T0 + TOTAL + 40, true, "Extreme"), "auto not while active")
check(not Rare.shouldAutoStart(T0 + 100, T0, false, "Squall"), "auto never in non-Extreme")
check(not Rare.shouldAutoStart(T0 + 100, 0, false, "Extreme"), "auto needs scheduled next time")

local snapTelegraph = Rare.windowSnapshot(T0 + 3, T0, A, H, R, { Revision = 2, Source = "stage", Boost = 0.42 })
check(snapTelegraph.Telegraph == A and snapTelegraph.Hold == H and snapTelegraph.Recovery == R, "snapshot window values")
check(near(snapTelegraph.TelegraphEnd, T0 + A) and near(snapTelegraph.HoldEnd, T0 + A + H) and near(snapTelegraph.ReleaseEnd, T0 + TOTAL), "snapshot window ends")
check(snapTelegraph.Active == true and snapTelegraph.Stage == "Telegraph", "snapshot active Telegraph")
check(near(snapTelegraph.Strength, 0.5), "snapshot strength mid-Telegraph")
check(snapTelegraph.Revision == 2 and snapTelegraph.Source == "stage" and near(snapTelegraph.Boost, 0.42), "snapshot metadata")
check(near(snapTelegraph.TimeToPeak, A - 3), "snapshot timeToPeak")
check(near(snapTelegraph.TimeToEnd, TOTAL - 3), "snapshot timeToEnd")
local snapEnd = Rare.windowSnapshot(T0 + 30, T0, A, H, R, { Revision = 2, Source = "stage", NextStartTime = T0 + 68 })
check(snapEnd.Active == false and snapEnd.Stage == "Idle" and snapEnd.Strength == 0, "snapshot after release Idle")
check(snapEnd.NextStartTime == T0 + 68, "snapshot carries next start")
local snapIdle = Rare.windowSnapshot(T0, 0, 0, 0, 0, {})
check(snapIdle.Active == false and snapIdle.Stage == "Idle" and snapIdle.StartTime == 0, "empty snapshot Idle")

-- 5. SeaStateController: auto escalation disabled by default, manual Extreme
--    window bounded, then very huge baseline restored -------------------------
local cfgDefault = Controller.getEscalationConfig()
check(cfgDefault.Enabled == false, "SeaStateController auto escalation disabled by default")
CLOCK = 5000.0
Controller.clearRareSet()
Controller.setEscalationConfig({ Enabled = false, CooldownSeconds = 180, JitterSeconds = 45, Rarity = 0.65, AttackSeconds = 6, HoldSeconds = 8, ReleaseSeconds = 14, Boost = 0.42 })
check(Controller.getNextEscalation(100000) == nil, "no auto schedule while disabled")
check(Controller.getEscalationAt(100000).active == false, "no rare set fires at arbitrary time")
check(Controller.getEscalationAt(100000).strength == 0, "rare strength zero at arbitrary time")

Controller.setState("VeryHuge", 0, T0)
Controller.update(T0)
local base = Profiles.VeryHuge
local before = Controller.getStateAt(T0)
check(before.StateName == "VeryHuge" and before.TargetState == "VeryHuge", "VeryHuge baseline before set")
check(before.RareActive == false and before.RareStrength == 0, "no rare boost before set")
check(near(before.LongSwell, base.LongSwell) and near(before.WindSea, base.WindSea) and near(before.Chop, base.Chop), "baseline values intact")

-- Director-style trigger with Extreme window values.
Controller.triggerRareSet({ startTime = T0, attack = Stages.Extreme.RareSetTelegraphSeconds, hold = Stages.Extreme.RareSetHoldSeconds, release = Stages.Extreme.RareSetRecoverySeconds })
local e1 = Controller.getEscalationAt(T0 + 3)
check(e1.active == true and e1.source == "manual", "manual rare set active mid-Telegraph")
check(near(e1.strength, 0.5), "controller attack smoothstep 0.5")
check(near(e1.boost, 0.42), "controller boost 0.42")
local e2 = Controller.getEscalationAt(T0 + 10)
check(e2.active == true and near(e2.strength, 1), "controller hold strength 1")
local e3 = Controller.getEscalationAt(T0 + 21)
check(e3.active == true and near(e3.strength, 0.5), "controller recovery smoothstep 0.5")
local e4 = Controller.getEscalationAt(T0 + 28.1)
check(e4.active == false and e4.strength == 0, "controller set ended after recovery")
check(Controller.getEscalationAt(T0 + 10).strength == e2.strength, "controller rare set deterministic")

-- During hold the state carries RareStrength; after release it returns exactly
-- to the VeryHuge baseline values.
local during = Controller.getStateAt(T0 + 10)
check(during.RareActive == true and near(during.RareStrength, 1), "state reports RareStrength 1 during hold")
check(near(during.LongSwell, base.LongSwell), "base profile LongSwell unchanged by escalation (controller)")

local after = Controller.getStateAt(T0 + 29)
check(after.StateName == "VeryHuge" and after.TargetState == "VeryHuge", "returns to VeryHuge baseline after release")
check(after.RareActive == false and after.RareStrength == 0 and after.RareBoost == 0.42, "rare strength decays to zero after release")
check(near(after.LongSwell, base.LongSwell, 1e-6) and near(after.CrossSwell, base.CrossSwell, 1e-6), "long/cross swell back at VeryHuge baseline")
check(near(after.WindSea, base.WindSea, 1e-6) and near(after.Chop, base.Chop, 1e-6), "wind sea/chop back at VeryHuge baseline")
check(near(after.SteepnessBudget, base.SteepnessBudget, 1e-6), "steepness budget back at VeryHuge baseline")
Controller.clearRareSet()
check(Controller.getEscalationAt(T0 + 10).active == false, "clearRareSet cancels manual rare set")

-- 6. Sail caps / speed governor constants absorb the calibrated wind ----------
local controls = {}
for k, v in pairs(ShipConfig.Controls) do
	controls[k] = v
end
check(controls.SailMaxWindSpeed == ShipConfig.Controls.SailMaxWindSpeed, "sail wind clamp config exists")
check(controls.SailMaxWindSpeed == ShipSailingController.SailMaxWindSpeed, "sail wind clamp constant matches config")
check(controls.SailMaxWindSpeed == 36, "apparent-wind clamp stays 36 studs/s (not raised to hide wind)")
check(controls.SailMaxAccel == 15 and controls.SailLateralMaxAccel == 6, "sail accel caps unchanged")
check(controls.MaxForwardSpeed == 32 and controls.MaxReverseSpeed == 8, "speed governor limits unchanged")

local forward = Vector3.new(0, 0, -1)
local right = Vector3.new(1, 0, 0)
local mass = controls.SailReferenceMass
local maxDrive, maxLat = -math.huge, -math.huge
local capsRespected = true
local sampleTimes = { 0, 250.5, 1000, 1750.25, 3000 }
for _, t in ipairs(sampleTimes) do
	local g = Wind.gustFactor(t)
	for _, name in ipairs({ "Lull", "StormBuilding", "FullStorm", "Squall", "Extreme" }) do
		local w = Stages[name].Wind
		local wx, wz = w.X * g, w.Z * g
		-- sweep apparent-wind headings relative to bow via rotated wind
		for i = 0, 11 do
			local ang = i * math.pi / 6
			local ca, sa = math.cos(ang), math.sin(ang)
			local rx = wx * ca - wz * sa
			local rz = wx * sa + wz * ca
			local drive, lateral = ShipSailingController.computeSailAccel(rx, 0, rz, 0, 0, 0, forward, right, 1, controls, 0, mass)
			if drive ~= drive or lateral ~= lateral then
				capsRespected = false
			end
			if drive > controls.SailMaxAccel + 1e-6 or lateral > controls.SailLateralMaxAccel + 1e-6 or lateral < -controls.SailLateralMaxAccel - 1e-6 then
				capsRespected = false
			end
			maxDrive = math.max(maxDrive, drive)
			maxLat = math.max(maxLat, math.abs(lateral))
		end
	end
end
check(capsRespected, "sail drive/lateral stay within hard caps across all calibrated wind/gust/headings")
check(maxDrive <= controls.SailMaxAccel + 1e-6, "peak sail drive never exceeds SailMaxAccel")
check(maxLat <= controls.SailLateralMaxAccel + 1e-6, "peak sail lateral never exceeds SailLateralMaxAccel")

-- Apparent-wind clamp: wind at/above SailMaxWindSpeed produces identical force.
local beamX = controls.SailMaxWindSpeed
local dClamp, lClamp = ShipSailingController.computeSailAccel(beamX, 0, 0, 0, 0, 0, forward, right, 1, controls, 0, mass)
local dExtreme, lExtreme = ShipSailingController.computeSailAccel(102, 0, 0, 0, 0, 0, forward, right, 1, controls, 0, mass)
check(near(dExtreme, dClamp, 1e-9) and near(lExtreme, lClamp, 1e-9), "wind above 36 studs/s clamps to same sail force q")
check(dExtreme > 0, "beam reach still drives the ship at Extreme wind")

-- Speed governor bleeds drive above MaxForwardSpeed.
local dRest = dClamp
local dAbove, _ = ShipSailingController.computeSailAccel(beamX, 0, 0, 0, 0, 0, forward, right, 1, controls, controls.MaxForwardSpeed + 3, mass)
local dFar, _ = ShipSailingController.computeSailAccel(beamX, 0, 0, 0, 0, 0, forward, right, 1, controls, controls.MaxForwardSpeed + 20, mass)
check(dAbove < dRest, "speed governor reduces drive above MaxForwardSpeed")
check(dFar <= 0.0001, "speed governor fully blocks drive well above MaxForwardSpeed")
local dNeg, _ = ShipSailingController.computeSailAccel(0, 0, -beamX, 0, 0, 0, forward, right, 1, controls, 0, mass)
check(dNeg > 0, "headwind beam check setup drive > 0")

if failed > 0 then
	print(string.format("\nWEATHER EXTREME / WIND CHECKS FAILED: %d failed, %d passed", failed, passed))
	error("weather extreme/wind checks failed")
end
print(string.format("Weather extreme/wind pure checks: OK (%d assertions)", passed))
print("ALL WEATHER EXTREME / WIND CHECKS PASSED")
