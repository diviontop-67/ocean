-- Pure Lune validation for OceanWaveEvents breaker scoring and hysteresis:
--   * Miche steepness risk 0.142 * tanh(kh)
--   * compression and crest-slope risk with 0.42/0.38/0.20 weights
--   * shallow/depth behavior, option overrides, guards
--   * HysteresisGate/newGate rising-edge triggers + hold behavior
-- Run: lune run tests/test_ocean_breaker_score.luau

local roblox = require("@lune/roblox")
Vector3 = roblox.Vector3
Vector2 = roblox.Vector2
CFrame = roblox.CFrame
Color3 = roblox.Color3

local Events = require("../src/shared/OceanWaveEvents")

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
local function finite(v)
	return type(v) == "number" and v == v and v ~= math.huge and v ~= -math.huge
end
local function near(a, b, eps)
	return finite(a) and finite(b) and math.abs(a - b) <= (eps or 1e-6)
end

local score = Events.breakerScore
local TWO_PI = 2 * math.pi

-- Weight constants exposed match spec ---------------------------------------
check(Events.BREAKER_WEIGHTS.steepness == 0.42, "steepness weight 0.42")
check(Events.BREAKER_WEIGHTS.compression == 0.38, "compression weight 0.38")
check(Events.BREAKER_WEIGHTS.slope == 0.20, "slope weight 0.20")
check(Events.MICHE_STEEPNESS == 0.142, "Miche steepness 0.142")

-- Miche deep-water steepness risk --------------------------------------------
local wl = 100
local atLimit = 0.142 * wl -- H/L = 0.142 exactly
local deepScoreAtLimit = score(1000, wl, atLimit, 0, 0)
check(near(deepScoreAtLimit, 0.42, 1e-5), "at Miche limit steep risk alone = 0.42")
check(score(1000, wl, 0, 0, 0) == 0, "zero wave height, compression, slope -> 0")
check(near(score(1000, wl, atLimit * 0.5, 0, 0), 0.42 * 0.5, 1e-5), "half Miche limit -> half steep risk")
check(score(1000, wl, atLimit * 2, 0, 0) <= 0.420001, "above Miche limit clamps steep risk")
check(near(score(1000, wl, atLimit * 2, 0, 0), 0.42, 1e-5), "above Miche limit stays 0.42 steep")

-- Very deep water tanh(kh) -> 1, same as nil depth
local nilDepth = score(nil, wl, atLimit, 0, 0)
local hugeDepth = score(math.huge, wl, atLimit, 0, 0)
local nanDepth = score(0 / 0, wl, atLimit, 0, 0)
check(near(nilDepth, 0.42, 1e-5), "nil depth treated as deep water")
check(near(hugeDepth, 0.42, 1e-5), "infinite depth treated as deep water")
check(near(nanDepth, 0.42, 1e-5), "NaN depth falls back to deep water")

-- Shallow water reduces the denominator via tanh(kh), raising risk.
local shallowDepth = 5
local kh = (TWO_PI / wl) * shallowDepth
local shallowLimit = 0.142 * math.tanh(kh)
local shallowHeight = shallowLimit * wl * 0.5
local shallowScore = score(shallowDepth, wl, shallowHeight, 0, 0)
local deepHalfScore = score(1000, wl, shallowHeight, 0, 0)
check(shallowScore > deepHalfScore, "shallower water raises steepness risk for same height")
check(near(shallowScore, 0.42 * 0.5, 1e-5), "shallow risk uses tanh(kh) limit")
check(score(0, wl, 1, 0, 0) >= 0.419999, "zero depth with wave height -> full steepness risk")
check(score(0, wl, 0, 0, 0) == 0, "zero depth with zero height -> no steepness risk")
check(score(0.001, wl, 0.0001, 0, 0) > 0, "tiny shallow depth triggers finite risk")

-- Compression contribution ---------------------------------------------------
check(near(score(1000, wl, 0, 0.5, 0), 0.19, 1e-5), "compression 0.5 -> 0.19")
check(near(score(1000, wl, 0, 1, 0), 0.38, 1e-5), "compression 1 -> 0.38")
check(near(score(1000, wl, 0, 2, 0), 0.38, 1e-5), "compression clamps above 1")
check(near(score(1000, wl, 0, -1, 0), 0, 1e-6), "negative compression clamps to 0")
check(score(1000, wl, 0, 0 / 0, 0) == 0, "NaN compression -> 0")
check(score(1000, wl, 0, 0.25, 0) < score(1000, wl, 0, 0.75, 0), "compression monotonic")

-- Crest slope contribution ---------------------------------------------------
check(near(score(1000, wl, 0, 0, 0.6), 0.20, 1e-5), "slope 0.6 -> full 0.20")
check(near(score(1000, wl, 0, 0, 0.3), 0.10, 1e-5), "slope 0.3 -> half slope risk")
check(near(score(1000, wl, 0, 0, -0.3), 0.10, 1e-5), "negative crest slope uses magnitude")
check(near(score(1000, wl, 0, 0, 5), 0.20, 1e-5), "large slope clamps to 0.20")
check(score(1000, wl, 0, 0, 0 / 0) == 0, "NaN slope -> 0")
check(score(1000, wl, 0, 0, 0.2) < score(1000, wl, 0, 0, 0.5), "slope monotonic")

-- Combined weights -----------------------------------------------------------
local combined = score(1000, wl, atLimit, 0.5, 0.3)
check(near(combined, 0.42 + 0.38 * 0.5 + 0.20 * 0.5, 1e-5), "weights sum linearly")
check(near(score(1000, wl, atLimit * 2, 5, 99), 1, 1e-6), "all risks max -> 1")
check(finite(score(1000, wl, atLimit, 0.5, 0.3)) and score(1000, wl, atLimit, 0.5, 0.3) <= 1, "score bounded")

-- Invalid wavelength / height guards -----------------------------------------
check(near(score(1000, 0, 5, 0.5, 0.3), 0.19 + 0.10, 1e-5), "zero wavelength skips steepness only")
check(near(score(1000, -10, 5, 0.5, 0.3), 0.19 + 0.10, 1e-5), "negative wavelength skips steepness only")
check(near(score(1000, 0 / 0, 5, 0.5, 0.3), 0.19 + 0.10, 1e-5), "NaN wavelength skips steepness only")
check(near(score(1000, wl, -5, 0, 0), 0, 1e-6), "negative wave height clamps to 0")
check(near(score(1000, wl, 0 / 0, 0, 0), 0, 1e-6), "NaN wave height -> 0")
check(finite(score(0 / 0, 0 / 0, 0 / 0, 0 / 0, 0 / 0)), "all-NaN inputs finite")
check(score(0 / 0, 0 / 0, 0 / 0, 0 / 0, 0 / 0) == 0, "all-NaN inputs -> 0")
check(finite(score(100, wl, 3, 0.4, 0.2, nil)), "nil opts finite")
check(finite(score(100, wl, 3, 0.4, 0.2, "invalid")), "non-table opts finite")

-- Options --------------------------------------------------------------------
local customDeep = score(1000, wl, 0.2 * wl, 0, 0, { deepSteepness = 0.2 })
check(near(customDeep, 0.42, 1e-5), "deepSteepness override")
check(near(score(1000, wl, 14.2, 0, 0, { micheLimit = 0.284 }), 0.21, 1e-5), "micheLimit alias")
check(near(score(1000, wl, 0, 0, 0.4, { slopeLimit = 0.4 }), 0.20, 1e-5), "slopeLimit override")
check(near(score(1000, wl, 0, 0, 0.3, { slopeThreshold = 1.2 }), 0.05, 1e-5), "slopeThreshold alias")
local onsetHigh = score(1000, wl, atLimit * 0.5, 0, 0, { onset = 0.5 })
check(onsetHigh == 0, "onset 0.5 zeroes risk at ratio 0.5")
local onsetHigh2 = score(1000, wl, atLimit * 0.75, 0, 0, { onset = 0.5 })
check(near(onsetHigh2, 0.42 * 0.5, 1e-5), "onset 0.5 maps ratio 0.75 to half risk")
check(near(score(1000, wl, atLimit * 2, 0, 0, { onset = 0.5 }), 0.42, 1e-5), "onset clamps at limit")
check(score(1000, wl, atLimit, 0, 0, { deepSteepness = 0 }) <= 0.42, "invalid deepSteepness falls back")
check(finite(score(1000, wl, atLimit, 0, 0, { slopeLimit = 0 })), "invalid slopeLimit falls back finite")

-- Monotonic sweep ------------------------------------------------------------
local previous = -1
for i = 0, 10 do
	local sweepScore = score(999, wl, atLimit * i / 10, 0, 0)
	check(sweepScore >= previous - 1e-9, "steepness sweep monotonic")
	check(sweepScore >= 0 and sweepScore <= 1, "steepness sweep bounded")
	previous = sweepScore
end
check(score(100, wl, atLimit * 0.5, 0.2, 0.1) > score(100, wl, atLimit * 0.5, 0, 0), "compression+slope raise score")
check(score(30, wl, atLimit * 0.5, 0, 0) >= score(300, wl, atLimit * 0.5, 0, 0), "shallower depth >= deeper score")

-- HysteresisGate / newGate ---------------------------------------------------
check(type(Events.newGate) == "function", "newGate exported")
check(type(Events.HysteresisGate) == "function", "HysteresisGate exported")

local gate = Events.newGate()
check(gate.active == false and gate.triggered == false, "gate starts inactive")
local trig, active = gate:update(0.3, 0.016)
check(trig == false and active == false, "below birth does not trigger")
trig, active = gate:update(0.57, 0.016)
check(trig == false and active == false, "just below birth 0.58 does not trigger")
trig, active = gate:update(0.58, 0.016)
check(trig == true and active == true, "birth threshold 0.58 triggers rising edge")
check(gate.triggered == true and gate.active == true, "gate fields mirror update result")
trig, active = gate:update(0.7, 0.016)
check(trig == false and active == true, "staying above birth does not retrigger")
trig, active = gate:update(0.5, 0.016)
check(trig == false and active == true, "hysteresis band keeps gate active")
trig, active = gate:update(0.40, 0.016)
check(trig == false and active == true, "at hold threshold 0.40 stays active")
trig, active = gate:update(0.39, 0.016)
check(trig == false and active == false, "below hold 0.40 releases")
trig, active = gate:update(0.45, 0.016)
check(trig == false and active == false, "within band after release does not re-arm")
trig, active = gate:update(0.59, 0.016)
check(trig == true and active == true, "second rising edge triggers again")
gate:reset()
check(gate.active == false and gate.triggered == false and gate.updates == 9, "reset clears active/triggered and preserves counter")

-- Hysteresis holdTime --------------------------------------------------------
local holdGate = Events.newGate({ birthThreshold = 0.6, holdThreshold = 0.3, holdTime = 1.0 })
trig, active = holdGate:update(0.8, 0.1)
check(trig == true and active == true, "hold gate births")
trig, active = holdGate:update(0.0, 0.4)
check(trig == false and active == true, "holdTime keeps active during hold")
trig, active = holdGate:update(0.0, 0.4)
check(trig == false and active == true, "holdTime accumulates dt")
trig, active = holdGate:update(0.0, 0.3)
check(trig == false and active == false, "holdTime expiry releases below hold")
trig, active = holdGate:update(0.0, 0.5)
check(trig == false and active == false, "released stays inactive below birth")

-- Hold time only starts after birth; recovering above hold before expiry keeps
-- gate active.
local recoverGate = Events.newGate({ holdThreshold = 0.4, holdTime = 2.0 })
recoverGate:update(0.8, 0.0)
recoverGate:update(0.1, 1.0)
trig, active = recoverGate:update(0.45, 1.5)
check(trig == false and active == true, "recovering into hysteresis band before expiry stays active")
trig, active = recoverGate:update(0.45, 0.6)
check(active == true, "recovered gate continues active")
trig, active = recoverGate:update(0.2, 0.1)
check(trig == false and active == false, "drops once hold expired and below threshold")

-- Custom thresholds, alias step, invalid inputs, inverted thresholds
local lowGate = Events.newGate({ birth = 0.3, hold = 0.2 })
check(lowGate:step(0.29, 0.1) == false, "custom birth not yet")
check(lowGate:step(0.3, 0.1) == true, "custom birth triggers")
check(lowGate:update(0.2, 0.1) == false and lowGate.active == true, "custom hold keeps")
check(lowGate:update(0.19, 0.01) == false and lowGate.active == false, "custom hold releases")

local inverted = Events.newGate({ birthThreshold = 0.4, holdThreshold = 0.9 })
inverted:update(0.5, 0.1)
check(inverted.active == true, "inverted thresholds birth")
check(inverted:update(0.6, 0.1) == false and inverted.active == true, "inverted hold clamps to birth")
inverted:update(0.39, 0.1)
check(inverted.active == false, "inverted threshold releases below clamped hold")

local nanGate = Events.newGate()
check(nanGate:update(0 / 0, 0.1) == false and nanGate.active == false, "NaN input does not trigger")
nanGate:update(0.8, 0.1)
check(nanGate:update(0 / 0, 0.1) == false and nanGate.active == true, "NaN input does not release active gate")
check(nanGate:update(0.8, -1) == false, "negative dt does not retrigger")
check(nanGate.sample(nanGate, 0.8, 0.1) == false, "sample alias works")
local invalidGate = Events.newGate("bad opts")
check(invalidGate:update(0.7, 0.1) == true, "invalid opts falls back to defaults")

-- Two gates are independent state.
local gateA = Events.newGate()
local gateB = Events.newGate()
gateA:update(0.9, 0.1)
check(gateA.active == true and gateB.active == false, "gates hold independent state")

print(string.format("test_ocean_breaker_score: %d passed, %d failed", passed, failed))
if failed > 0 then
	error(string.format("test_ocean_breaker_score failed: %d", failed))
end
