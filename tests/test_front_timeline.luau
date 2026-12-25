-- Pure Lune validation for the TEMPEST TIDE weather-front prelude and rare
-- EyeRelief calm timeline: progress/smoothing/stage boundaries, late-join
-- reconstruction, interrupted/cancelled preludes, no-retrigger guard, and the
-- EyeRelief rarity/timing state machine.
-- Run: lune run tests/test_front_timeline.luau

local roblox = require("@lune/roblox")
Color3 = roblox.Color3
Vector3 = roblox.Vector3
Vector2 = roblox.Vector2
workspace = { GetServerTimeNow = function() return 1000.0 end }
game = { GetService = function(_, _name) return {} end }
script = {}

local StormPresets = require("../src/storm/StormPresets")
local Director = require("../src/storm/StormWeatherDirector")
local Front = Director.FrontTimeline
local Eye = Director.EyeReliefTimeline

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

-- 0. Shared preset data matches exported timeline constants ----------------------
check(type(Front) == "table" and type(Eye) == "table", "timelines exported")
check(type(StormPresets.Front) == "table", "StormPresets.Front exists")
check(type(StormPresets.EyeRelief) == "table", "StormPresets.EyeRelief exists")
check(near(Front.WarningEnd, StormPresets.Front.WarningEnd, 1e-9), "WarningEnd matches preset")
check(near(Front.WindShiftEnd, StormPresets.Front.WindShiftEnd, 1e-9), "WindShiftEnd matches preset")
check(near(Eye.Rarity, StormPresets.EyeRelief.Rarity, 1e-9), "EyeRelief rarity matches preset")
check(near(Eye.MinWindSeaScale, StormPresets.EyeRelief.MinWindSeaScale, 1e-9), "EyeRelief min scale matches preset")
check(Front.WarningEnd > 0 and Front.WarningEnd < Front.WindShiftEnd and Front.WindShiftEnd < 1,
	"front thresholds ordered inside 0..1")

-- 1. Progress 0 / mid / 1 + clamping + degenerate durations ---------------------
local START = 1000.0
local DUR = 20.0
check(near(Front.progress(START, DUR, START), 0), "progress(0) == 0")
check(near(Front.progress(START, DUR, START + DUR * 0.5), 0.5), "progress(mid) == 0.5")
check(near(Front.progress(START, DUR, START + DUR), 1), "progress(1) == 1")
check(near(Front.progress(START, DUR, START - 5), 0), "progress clamps before start")
check(near(Front.progress(START, DUR, START + DUR * 3), 1), "progress clamps after end")
check(near(Front.progress(START, 0, START), 1), "zero duration at start completes")
check(near(Front.progress(START, 0, START - 1), 0), "zero duration before start is 0")
check(near(Front.progress(START, DUR, START + DUR / 4), 0.25), "progress quarter == 0.25")

-- 2. Smoothing curve -------------------------------------------------------------
check(near(Front.smooth(0), 0), "smooth(0) == 0")
check(near(Front.smooth(0.5), 0.5), "smooth(0.5) == 0.5")
check(near(Front.smooth(1), 1), "smooth(1) == 1")
check(near(Front.smooth(-2), 0) and near(Front.smooth(3), 1), "smooth clamps")
local prev = -1
local monotonic = true
for i = 0, 20 do
	local v = Front.smooth(i / 20)
	if v < prev - 1e-9 then
		monotonic = false
	end
	prev = v
end
check(monotonic, "smooth is monotonic")
check(Front.smooth(0.25) < 0.25 and Front.smooth(0.75) > 0.75, "smooth eases in/out around ends")
check(near(Front.rainBlend(0), 0) and near(Front.rainBlend(0.5), 0.5) and near(Front.rainBlend(1), 1),
	"rainBlend matches smoothstep endpoints")

-- 3. Stage boundaries: warning -> wind shift -> arrival -------------------------
local wEnd = Front.WarningEnd
local sEnd = Front.WindShiftEnd
check(Front.stage(0) == "Warning", "stage(0) Warning")
check(Front.stage(wEnd - 0.001) == "Warning", "just before WarningEnd is Warning")
check(Front.stage(wEnd) == "WindShift", "at WarningEnd is WindShift")
check(Front.stage((wEnd + sEnd) * 0.5) == "WindShift", "mid wind shift is WindShift")
check(Front.stage(sEnd - 0.001) == "WindShift", "just before WindShiftEnd is WindShift")
check(Front.stage(sEnd) == "Arrival", "at WindShiftEnd is Arrival")
check(Front.stage(1) == "Arrival", "stage(1) Arrival")
check(Front.stage(-1) == "Warning" and Front.stage(2) == "Arrival", "stage clamps out-of-range")

-- 4. Wind blend / speed / direction / time-to-arrival ----------------------------
check(near(Front.windBlend(0), 0), "windBlend(0) == 0")
check(near(Front.windBlend(wEnd), 0), "windBlend still 0 at warning end")
local midWind = Front.windBlend(wEnd + (sEnd - wEnd) * 0.5)
check(midWind > 0 and midWind < 1, "windBlend mid wind shift in (0,1)")
check(near(midWind, 0.5), "windBlend midpoint == 0.5")
check(near(Front.windBlend(sEnd), 1), "windBlend(1) at arrival start")
check(near(Front.windBlend(1), 1), "windBlend stays 1 through arrival")

local baseSpeed, targetSpeed, strength = 24, 38, 0.8
check(near(Front.windSpeed(0, baseSpeed, targetSpeed, strength), baseSpeed), "windSpeed warning == base")
check(near(Front.windSpeed(sEnd, baseSpeed, targetSpeed, strength), baseSpeed + (targetSpeed - baseSpeed) * strength),
	"windSpeed arrival == base + delta * strength")
check(Front.windSpeed(0.5, baseSpeed, targetSpeed, strength) > baseSpeed, "windSpeed rises during wind shift")
check(near(Front.windSpeed(1, baseSpeed, targetSpeed, 0), baseSpeed), "zero strength preserves base wind")

local bx, bz = 22, -10
local dx, dz = 0.6, -0.8
local d0x, d0z = Front.direction(bx, bz, dx, dz, 0)
check(near(d0x, bx / math.sqrt(bx * bx + bz * bz), 1e-6) and near(d0z, bz / math.sqrt(bx * bx + bz * bz), 1e-6),
	"direction blend 0 keeps base heading")
local d1x, d1z = Front.direction(bx, bz, dx, dz, 1)
check(near(d1x, dx, 1e-6) and near(d1z, dz, 1e-6), "direction blend 1 points at front dir")
local dmx, dmz = Front.direction(bx, bz, dx, dz, 0.5)
check(near(dmx * dmx + dmz * dmz, 1, 1e-6), "direction blend is unit length")
check(near(Front.timeToArrival(START, DUR, START), DUR * sEnd, 1e-6), "timeToArrival at start")
check(near(Front.timeToArrival(START, DUR, START + DUR * sEnd), 0, 1e-6), "timeToArrival at arrival == 0")
check(near(Front.timeToArrival(START, DUR, START + DUR), 0, 1e-6), "timeToArrival after end clamps 0")
check(near(Front.timeToArrival(START, DUR, START + DUR * 0.5), DUR * (sEnd - 0.5), 1e-6),
	"timeToArrival mid progress")

-- 5. Late-join / progress reconstruction from replicated attrs -------------------
local attrsActive = {
	StormFrontActive = true,
	StormFrontRevision = 4,
	StormFrontStartTime = 1000,
	StormFrontDuration = 20,
	StormFrontDirX = 0.6,
	StormFrontDirZ = -0.8,
	StormFrontStrength = 0.9,
	-- Deliberately stale stored progress: must not be trusted for active fronts.
	StormFrontStage = "Warning",
	StormFrontProgress = 0,
}
local rStart = Front.reconstruct(attrsActive, 1000)
check(rStart.Active and not rStart.Complete, "late join at start active")
check(near(rStart.Progress, 0) and rStart.Stage == "Warning", "late join start Warning")
check(rStart.Revision == 4 and rStart.Duration == 20, "revision/duration preserved")

local rMid = Front.reconstruct(attrsActive, 1010)
check(rMid.Active and not rMid.Complete, "late join mid active")
check(near(rMid.Progress, 0.5), "late join mid progress from server time")
check(rMid.Stage == "WindShift", "late join mid stage WindShift")
check(near(rMid.SmoothProgress, 0.5), "late join mid smooth progress")
check(near(rMid.TimeToArrival, 20 * sEnd - 10, 1e-6), "late join time to arrival")
check(near(rMid.WindBlend, Front.windBlend(0.5) * 0.9, 1e-6), "late join wind blend scaled by strength")
check(near(rMid.RainBlend, Front.rainBlend(0.5) * 0.9, 1e-6), "late join rain blend scaled by strength")
check(near(rMid.DirX, 0.6) and near(rMid.DirZ, -0.8), "late join direction preserved")

local rBefore = Front.reconstruct(attrsActive, 990)
check(near(rBefore.Progress, 0) and rBefore.Stage == "Warning", "late join before start clamps at 0")

local rLate = Front.reconstruct(attrsActive, 1030)
check(not rLate.Active and rLate.Complete, "late join after duration is complete/inactive")
check(near(rLate.Progress, 1) and rLate.Stage == "Arrival", "late join complete progress 1 Arrival")
check(near(rLate.TimeToArrival, 0), "late join complete timeToArrival 0")

local rIdle = Front.reconstruct({}, 1000)
check(not rIdle.Active and not rIdle.Complete and rIdle.Stage == "Idle", "empty attrs reconstruct Idle")
check(near(rIdle.Progress, 0) and near(rIdle.WindBlend, 0), "idle reconstruct zeroed")

-- Server completion attrs (Active false but Stage Arrival / Progress 1) keep the
-- handoff marker so a late joiner can still adopt the arrival wind.
local rHandoff = Front.reconstruct({
	StormFrontActive = false,
	StormFrontRevision = 5,
	StormFrontStartTime = 1000,
	StormFrontDuration = 20,
	StormFrontDirX = 0.6,
	StormFrontDirZ = -0.8,
	StormFrontStrength = 1,
	StormFrontStage = "Arrival",
	StormFrontProgress = 1,
}, 1025)
check(not rHandoff.Active and rHandoff.Complete, "handoff completion marker reconstructs Complete")
check(near(rHandoff.Progress, 1) and rHandoff.Stage == "Arrival", "handoff marker keeps Arrival stage")
check(rHandoff.Revision == 5, "handoff revision preserved")

-- 6. Interrupted / cancelled prelude --------------------------------------------
local rCancel = Front.reconstruct({
	StormFrontActive = false,
	StormFrontRevision = 6,
	StormFrontStartTime = 1000,
	StormFrontDuration = 20,
	StormFrontStage = "Idle",
	StormFrontProgress = 0,
}, 1005)
check(not rCancel.Active and not rCancel.Complete and rCancel.Stage == "Idle",
	"cancelled front reconstructs Idle (not Complete)")
check(near(rCancel.Progress, 0) and near(rCancel.WindBlend, 0) and near(rCancel.RainBlend, 0),
	"cancelled front clears blends")
check(rCancel.Revision == 6, "cancelled revision preserved")

-- 7. No-retrigger guard ----------------------------------------------------------
check(Front.canStart({ FrontActive = false, Transitioning = false, Stage = "FullStorm", EyeReliefActive = false }),
	"canStart true in calm FullStorm")
check(not Front.canStart({ FrontActive = true, Transitioning = false, Stage = "FullStorm" }),
	"cannot start while front active")
check(not Front.canStart({ FrontActive = false, Transitioning = true, Stage = "FullStorm" }),
	"cannot start during transition")
check(not Front.canStart({ FrontActive = false, Transitioning = false, Stage = "Squall" }),
	"cannot start during Squall")
check(not Front.canStart({ FrontActive = false, Transitioning = false, Stage = "FullStorm", EyeReliefActive = true }),
	"cannot start during EyeRelief")
check(not Front.canStart({ Active = true }), "canStart accepts shorthand Active")
check(not Front.canStart({ Transition = true }), "canStart accepts shorthand Transition")
check(not Front.canStart(nil), "canStart nil is false")
check(Front.canStart({ FrontActive = false, Transitioning = false, Stage = "StormBuilding" }),
	"canStart allows non-Squall stages (director still requires FullStorm)")

-- 8. EyeRelief rarity / scheduling ----------------------------------------------
check(Eye.Rarity > 0 and Eye.Rarity < 0.5, "eye relief rarity is rare (< 50%)")
check(Eye.IntervalMin >= 120 and Eye.IntervalMax > Eye.IntervalMin, "eye relief interval is minutes-scale")
check(Eye.MinWindSeaScale > 0 and Eye.MinWindSeaScale < 0.5, "wind-sea scale fades chop but stays positive")
check(not Eye.shouldStart(100, 200, 0.0, 0.45), "not due before nextAt")
check(not Eye.shouldStart(100, 0, 0.0, 0.45), "unscheduled (nextAt 0) never starts")
check(Eye.shouldStart(200, 200, 0.0, 0.45), "due with roll 0 starts")
check(Eye.shouldStart(250, 200, 0.44, 0.45), "roll below rarity starts")
check(not Eye.shouldStart(250, 200, 0.45, 0.45), "roll equal to rarity does not start")
check(not Eye.shouldStart(250, 200, 1.0, 0.45), "high roll fails rarity check")
check(not Eye.shouldStart(250, 200, 0.1, 0), "rarity 0 never starts")
check(not Eye.shouldStart(250, 200,-0.1, 0.45), "negative roll invalid -> false")

check(near(Eye.nextInterval(0, 300, 540), 300), "nextInterval roll 0 == min")
check(near(Eye.nextInterval(1, 300, 540), 540), "nextInterval roll 1 == max")
check(near(Eye.nextInterval(0.5, 300, 540), 420), "nextInterval mid linear")
check(near(Eye.nextInterval(-5, 300, 540), 300), "nextInterval clamps low")
check(near(Eye.nextInterval(9, 300, 540), 540), "nextInterval clamps high")
check(Eye.nextInterval(0.5, 540, 300) >= 300, "nextInterval handles inverted bounds")

-- 9. EyeRelief timing state machine ---------------------------------------------
local RISE, HOLD, FALL = 5, 20, 8
local TOTAL = RISE + HOLD + FALL
check(near(Eye.totalDuration(RISE, HOLD, FALL), TOTAL), "totalDuration sums phases")
check(Eye.stage(-1, RISE, HOLD, FALL) == "Idle", "stage negative elapsed Idle")
check(Eye.stage(0, RISE, HOLD, FALL) == "Entering", "stage at 0 Entering")
check(Eye.stage(RISE - 0.01, RISE, HOLD, FALL) == "Entering", "stage end of Entering")
check(Eye.stage(RISE, RISE, HOLD, FALL) == "Holding", "stage at rise Holding")
check(Eye.stage(RISE + HOLD - 0.01, RISE, HOLD, FALL) == "Holding", "stage end of Holding")
check(Eye.stage(RISE + HOLD, RISE, HOLD, FALL) == "Returning", "stage at return start Returning")
check(Eye.stage(TOTAL - 0.01, RISE, HOLD, FALL) == "Returning", "stage end of Returning")
check(Eye.stage(TOTAL, RISE, HOLD, FALL) == "Idle", "stage at total Idle")
check(Eye.stage(TOTAL + 5, RISE, HOLD, FALL) == "Idle", "stage after total Idle")

check(near(Eye.envelope(-1, RISE, HOLD, FALL), 0), "envelope negative 0")
check(near(Eye.envelope(0, RISE, HOLD, FALL), 0), "envelope at start 0")
local envMidRise = Eye.envelope(RISE * 0.5, RISE, HOLD, FALL)
check(envMidRise > 0 and envMidRise < 1, "envelope mid-rise in (0,1)")
check(near(envMidRise, 0.5), "envelope mid-rise == 0.5 (smoothstep)")
check(near(Eye.envelope(RISE, RISE, HOLD, FALL), 1), "envelope at rise == 1")
check(near(Eye.envelope(RISE + HOLD * 0.5, RISE, HOLD, FALL), 1), "envelope holds at 1")
check(near(Eye.envelope(RISE + HOLD, RISE, HOLD, FALL), 1), "envelope at return start 1")
local envMidFall = Eye.envelope(RISE + HOLD + FALL * 0.5, RISE, HOLD, FALL)
check(envMidFall > 0 and envMidFall < 1, "envelope mid-fall in (0,1)")
check(near(envMidFall, 0.5), "envelope mid-fall == 0.5")
check(near(Eye.envelope(TOTAL, RISE, HOLD, FALL), 0), "envelope at total 0")
check(near(Eye.envelope(TOTAL + 10, RISE, HOLD, FALL), 0), "envelope after total 0")
check(Eye.envelope(RISE + 1, RISE, HOLD, FALL) >= envMidRise, "envelope rises into hold")

check(near(Eye.windSeaScale(0, 0.12), 1), "windSeaScale env 0 == 1")
check(near(Eye.windSeaScale(1, 0.12), 0.12), "windSeaScale env 1 == min scale")
check(near(Eye.windSeaScale(0.5, 0.12), 0.56), "windSeaScale env 0.5 linear")
check(Eye.windSeaScale(0.5, 0.12) < 1 and Eye.windSeaScale(0.5, 0.12) > 0.12, "windSeaScale inside bounds")
check(Eye.windSeaScale(2, 0.12) > 0, "windSeaScale positive (long swell preserved, never 0)")
check(near(Eye.windSeaScale(-1, 0.12), 1), "windSeaScale clamps negative envelope to 1")

-- Full deterministic timeline sweep: Entering -> Holding -> Returning -> Idle
-- with a single bounded wind-sea scale curve (rise, plateau, fall).
local seenStages = {}
local maxEnv = 0
local scaleBounded = true
local prevEnv = 0
local riseMonotonic = true
local fallMonotonic = true
local holdFlat = true
for step = 0, TOTAL * 2 do
	local elapsed = step * 0.5
	local st = Eye.stage(elapsed, RISE, HOLD, FALL)
	local env = Eye.envelope(elapsed, RISE, HOLD, FALL)
	seenStages[st] = true
	if st == "Entering" and env < prevEnv - 1e-9 then
		riseMonotonic = false
	elseif st == "Returning" and env > prevEnv + 1e-9 then
		fallMonotonic = false
	elseif st == "Holding" and math.abs(env - 1) > 1e-9 then
		holdFlat = false
	end
	prevEnv = env
	maxEnv = math.max(maxEnv, env)
	local scale = Eye.windSeaScale(env, Eye.MinWindSeaScale)
	if scale < Eye.MinWindSeaScale - 1e-9 or scale > 1 + 1e-9 then
		scaleBounded = false
	end
end
check(seenStages.Entering == true, "sweep visits Entering")
check(seenStages.Holding == true, "sweep visits Holding")
check(seenStages.Returning == true, "sweep visits Returning")
check(seenStages.Idle == true, "sweep visits Idle")
check(near(maxEnv, 1), "sweep reaches full envelope 1")
check(riseMonotonic, "envelope rises monotonically during Entering")
check(holdFlat, "envelope flat at 1 during Holding")
check(fallMonotonic, "envelope falls monotonically during Returning")
check(scaleBounded, "wind-sea scale stays within [min, 1] across sweep")

-- 10. Director exports -----------------------------------------------------------
check(type(Director.new) == "function", "Director.new preserved")
check(type(Director.FrontTimeline) == "table", "Director.FrontTimeline exported")
check(type(Director.EyeReliefTimeline) == "table", "Director.EyeReliefTimeline exported")
check(type(Director.Stages) == "table" and Director.Stages.EyeRelief ~= nil, "Director.Stages preserved")
check(type(Director.Stages) == "table" and Director.Stages.Squall ~= nil, "Squall stage preserved")

if failed > 0 then
	print(string.format("\nWEATHER-FRONT / EYE-RELIEF CHECKS FAILED: %d failed, %d passed", failed, passed))
	error("weather-front timeline checks failed")
end
print(string.format("Weather front/eye-relief pure checks: OK (%d assertions)", passed))
print("ALL WEATHER-FRONT / EYE-RELIEF CHECKS PASSED")

-- 11. Extreme rare-set policy, calibrated wind and deterministic gust envelope --
local Stages = Director.Stages
local Wind = Director.WindTimeline
local Rare = Director.RareSetTimeline
check(Stages.Lull.StormPreset == "calm", "Lull maps to calm preset")
check(Stages.EyeRelief.StormPreset == "overcast", "EyeRelief stays overcast")
check(Stages.Extreme.SeaState == "VeryHuge", "Extreme baseline VeryHuge")
check(Stages.Extreme.RareSetTelegraphSeconds == 6 and Stages.Extreme.RareSetHoldSeconds == 8
	and Stages.Extreme.RareSetRecoverySeconds == 14, "Extreme rare-set window 6/8/14 s")
check(near(Wind.SlowHz, 0.075) and near(Wind.MediumHz, 0.23), "gust slow/medium frequencies")
check(Wind.gustFactor(100) == Wind.gustFactor(100), "gust deterministic")
local gMin, gMax = math.huge, -math.huge
local ts = 0
while ts < 2000 do
	local g = Wind.gustFactor(ts)
	gMin = math.min(gMin, g)
	gMax = math.max(gMax, g)
	ts += 0.25
end
check(gMin >= Wind.MinGain and gMax <= Wind.MaxGain, "gust bounded")
check(Stages.Lull.Wind.Magnitude * Wind.MeanGain >= 14 and Stages.Lull.Wind.Magnitude * Wind.MeanGain <= 21,
	"Lull mean wind target")
check(Stages.Squall.Wind.Magnitude * Wind.MeanGain >= 64 and Stages.Squall.Wind.Magnitude * Wind.MeanGain <= 82,
	"Squall sustained wind target")
check(Stages.Extreme.Wind.Magnitude * gMax >= 86 and Stages.Extreme.Wind.Magnitude * gMax <= 107,
	"Extreme gust peak target")
check(near(Wind.apply(Stages.FullStorm.Wind, 42).Magnitude, Stages.FullStorm.Wind.Magnitude * Wind.gustFactor(42), 1e-3),
	"gust envelope scales wind magnitude")
check(Rare.stageAt(1000, 1000, 6, 8, 14) == "Telegraph", "rare set starts Telegraph")
check(Rare.stageAt(1006, 1000, 6, 8, 14) == "Hold", "rare set Hold boundary")
check(Rare.stageAt(1014, 1000, 6, 8, 14) == "Recovery", "rare set Recovery boundary")
check(Rare.stageAt(1028, 1000, 6, 8, 14) == "Idle", "rare set Idle after release")
check(near(Rare.strengthAt(1003, 1000, 6, 8, 14), 0.5), "rare set smoothstep attack")
check(Rare.windowSnapshot(1003, 1000, 6, 8, 14, { Revision = 1 }).Active == true, "rare window active snapshot")
check(Rare.shouldAutoStart(1068, 1068, false, "Extreme") == true, "rare set deterministic repeat")
if failed > 0 then
	error("weather extreme append checks failed")
end
print(string.format("Extreme/wind append checks: OK (%d total assertions)", passed))
