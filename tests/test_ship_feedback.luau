-- Pure Lune validation for ship-handling presentation/input helpers:
--   * ShipInputSetup: deadzone 0.06 + exponent 1.25, config overrides, symmetry,
--     proportional centred touch steering, neutral/released zero.
--   * ShipCameraController: slight heading-follow yaw lag (0.25..0.45 s),
--     angle wrapping, config clamping, forward/yaw roundtrip.
--   * ShipWakeController: trajectory-anchored spawn, water advection, asymmetric
--     port/starboard side wash from sideslip/immersion.
--   * ShipAudioController: restrained rudder-load feedback, no yaw creak, no
--     fabricated asset IDs, existing impact/creak paths preserved.
-- Run: lune run tests/test_ship_feedback.luau

local roblox = require("@lune/roblox")
Color3 = roblox.Color3
ColorSequence = roblox.ColorSequence
NumberRange = roblox.NumberRange
Vector3 = roblox.Vector3
Vector2 = roblox.Vector2
CFrame = roblox.CFrame

local workspaceAttrs = {}
local workspaceMock = {
	GetAttribute = function(_, name)
		return workspaceAttrs[name]
	end,
	FindFirstChild = function()
		return nil
	end,
}
game = {
	GetService = function(_, serviceName)
		if serviceName == "Workspace" then
			return workspaceMock
		end
		return {}
	end,
}
script = {}

local ShipInputSetup = require("../src/ship/ShipInputSetup")
local ShipCameraController = require("../src/ship/ShipCameraController")
local ShipWakeController = require("../src/ship/ShipWakeController")
local ShipAudioController = require("../src/ship/ShipAudioController")
local ShipInputBindings = require("../src/gameplay_shared/ShipInputBindings")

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
local function finite(v)
	return type(v) == "number" and v == v and v ~= math.huge and v ~= -math.huge
end
local function finiteVec(v)
	return v ~= nil and finite(v.X) and finite(v.Y) and finite(v.Z)
end
local function wrap(a)
	local twoPi = math.pi * 2
	a = a % twoPi
	if a > math.pi then
		a -= twoPi
	end
	return a
end

-- 1. ShipInputSetup pure normalization -----------------------------------------
local I = ShipInputSetup
check(I.DefaultRudderDeadzone == 0.06, "default rudder deadzone is 0.06")
check(I.DefaultRudderCurveExponent == 1.25, "default rudder curve exponent is 1.25")

local defaultTuning = I.resolveRudderTuning(nil)
check(near(defaultTuning.Deadzone, 0.06) and near(defaultTuning.Exponent, 1.25), "nil config keeps locked defaults")

local cfgTuning = I.resolveRudderTuning({ Controls = { RudderDeadzone = 0.12, RudderCurveExponent = 1.6 } })
check(near(cfgTuning.Deadzone, 0.12) and near(cfgTuning.Exponent, 1.6), "Controls.RudderDeadzone/RudderCurveExponent override defaults")

local badTuning = I.resolveRudderTuning({ Controls = { RudderDeadzone = 0 / 0, RudderCurveExponent = math.huge } })
check(near(badTuning.Deadzone, 0.06) and near(badTuning.Exponent, 1.25), "NaN/inf config falls back to defaults")

-- Deadzone: exactly zero inside the band, full travel preserved.
check(I.normalizeRudderAxis(0) == 0, "zero stick -> zero rudder")
check(I.normalizeRudderAxis(0.06) == 0, "stick at deadzone edge -> zero")
check(I.normalizeRudderAxis(0.059) == 0, "stick inside deadzone -> zero")
check(I.normalizeRudderAxis(-0.06) == 0, "negative deadzone edge -> zero")
check(near(I.normalizeRudderAxis(1), 1), "full right stick -> 1")
check(near(I.normalizeRudderAxis(-1), -1), "full left stick -> -1")

-- Deadzone scaling then exponent.
local xIn = 0.53
local deadzoned = (xIn - 0.06) / (1 - 0.06)
local expected = deadzoned ^ 1.25
check(near(I.normalizeRudderAxis(xIn), expected, 1e-9), "deadzone then exponent 1.25 matches reference")
check(expected < deadzoned, "exponent 1.25 softens mid-stick relative to linear")

-- Symmetry and monotonicity.
for _, x in ipairs({ 0.1, 0.2, 0.35, 0.5, 0.7, 0.9, 1.0 }) do
	check(near(I.normalizeRudderAxis(-x), -I.normalizeRudderAxis(x), 1e-12), "odd symmetry at " .. tostring(x))
end
local prev = -1
for i = 0, 100 do
	local x = -1 + i * 0.02
	local v = I.normalizeRudderAxis(x)
	check(v >= prev - 1e-12, "monotonic at " .. tostring(x))
	check(finite(v) and v >= -1 and v <= 1, "finite bounded at " .. tostring(x))
	prev = v
end
check(near(I.normalizeRudderAxis(5), 1) and near(I.normalizeRudderAxis(-5), -1), "out-of-range stick clamped")
check(I.normalizeRudderAxis(0 / 0) == 0 and I.normalizeRudderAxis(math.huge) == 0, "NaN/inf stick -> 0")

-- Config override changes response.
local overridden = I.normalizeRudderAxis(0.5, { Controls = { RudderDeadzone = 0.2, RudderCurveExponent = 2.0 } })
check(near(overridden, ((0.5 - 0.2) / 0.8) ^ 2.0, 1e-9), "explicit Controls override applied")
check(near(I.normalizeRudderAxis(0.5, 0.2, 2.0), overridden, 1e-9), "numeric deadzone + exponent override matches")

-- Proportional centred touch steering.
check(I.normalizeTouchAxis(0) == 0, "centred touch -> zero")
check(I.normalizeTouchAxis(0.06) == 0, "touch deadzone edge -> zero")
local touchExpected = (0.5 - 0.06) / (1 - 0.06)
check(near(I.normalizeTouchAxis(0.5), touchExpected, 1e-9), "touch steering is proportional (linear) after deadzone")
check(near(I.normalizeTouchAxis(-0.5), -touchExpected, 1e-9), "touch steering symmetric")
check(I.normalizeTouchPosition(0.5) == 0, "centred 0..1 touch position -> zero")
check(near(I.normalizeTouchPosition(0.75), touchExpected, 1e-9), "0.75 touch position maps to +0.5 signed")
check(near(I.normalizeTouchPosition(0.25), -touchExpected, 1e-9), "0.25 touch position maps to -0.5 signed")
check(I.resolveTouchSteer(nil) == 0, "nil touch payload -> zero")
check(near(I.resolveTouchSteer(0.5), touchExpected, 1e-9), "numeric touch payload")
check(near(I.resolveTouchSteer(Vector2.new(0.5, 0)), touchExpected, 1e-9), "Vector2 touch payload uses X")
check(near(I.resolveTouchSteer({ Position = 0.75 }), touchExpected, 1e-9), "Position 0..1 touch payload")
check(near(I.resolveTouchSteer({ Rudder = -0.5 }), -touchExpected, 1e-9), "HUD getTouchInput Rudder payload")
check(near(I.resolveTouchSteer({ Steer = 0.5 }), touchExpected, 1e-9), "Steer table payload")
check(I.resolveTouchSteer(0 / 0) == 0, "NaN touch payload -> zero")
-- Raw wire touch axis (server applies deadzone/exponent once; no double shaping).
check(near(I.resolveRawTouchSteer(0.5), 0.5, 1e-9), "raw touch number passes through unshaped")
check(near(I.resolveRawTouchSteer({ Position = 0.75 }), 0.5, 1e-9), "raw centred touch position maps to +0.5")
check(near(I.resolveRawTouchSteer({ Rudder = -0.4 }), -0.4, 1e-9), "raw touch Rudder passes through")
check(I.resolveRawTouchSteer(2) == 1 and I.resolveRawTouchSteer(-2) == -1, "raw touch axis clamped")
check(I.resolveRawTouchSteer(0 / 0) == 0 and I.resolveRawTouchSteer(nil) == 0, "raw touch NaN/nil -> 0")
check(near(I.readTouchSteer(function()
	return Vector2.new(-0.5, 0)
end), -touchExpected, 1e-9), "touch API function provider read")
local hudMock = {
	getTouchSteer = function(_self)
		return 0.5
	end,
}
check(near(I.readTouchSteer(hudMock), touchExpected, 1e-9), "touch API HUD method read")
check(I.readTouchSteer(nil) == 0, "absent touch API returns zero")

-- Combine / released neutrality.
check(I.combineRudder() == 0, "no rudder sources -> zero")
check(I.combineRudder(0, -0, 0) == 0, "released inputs -> exact zero")
check(near(I.combineRudder(0.6, 0.7), 1), "rudder sources summed and clamped")
check(near(I.combineRudder(-0.4, 0.1), -0.3, 1e-12), "opposed rudder sources combine")

-- Action resolution still excludes motor-only actions when aux motor is off.
local motorOff = I.resolveActions(ShipInputBindings, false)
local motorOn = I.resolveActions(ShipInputBindings, true)
check(#motorOff == #ShipInputBindings.BoolActions - 2, "motor-off excludes exactly two throttle actions")
check(#motorOn == #ShipInputBindings.BoolActions, "motor-on binds all actions")
local keySet = {}
for _, spec in ipairs(ShipInputBindings.BoolActions) do
	keySet[spec.Keyboard] = true
end
check(keySet.A == true and keySet.D == true, "keyboard A/D rudder preserved")
check(keySet.Q == true and keySet.E == true, "keyboard Q/E trim preserved")
check(keySet.Space == true, "keyboard Space brake preserved")

-- 2. Camera heading-follow yaw lag ---------------------------------------------
local C = ShipCameraController
check(C.yawFromForward(Vector3.new(0, 0, -1)) == 0, "default forward is yaw 0")
check(near(C.yawFromForward(Vector3.new(-1, 0, 0)), math.pi / 2, 1e-9), "port beam yaw +pi/2")
check(near(C.yawFromForward(Vector3.new(1, 0, 0)), -math.pi / 2, 1e-9), "starboard beam yaw -pi/2")
for _, yaw in ipairs({ -math.pi + 0.01, -2.0, -0.5, 0, 0.4, 1.7, math.pi - 0.01 }) do
	local fwd = C.forwardFromYaw(yaw)
	check(near(fwd.Y, 0, 1e-12), "forward flattened at yaw " .. tostring(yaw))
	check(near(fwd.Magnitude, 1, 1e-6), "forward unit length at yaw " .. tostring(yaw))
	check(near(C.yawFromForward(fwd), yaw, 1e-5), "forward/yaw roundtrip at " .. tostring(yaw))
end
check(C.forwardFromYaw(0 / 0) ~= nil and finiteVec(C.forwardFromYaw(0 / 0)), "NaN yaw forward finite")
check(finite(C.yawFromForward(Vector3.new(0, 0, 0))), "zero look vector yaw finite")

-- Effective response: exponential lag tau => 63.2 % after tau seconds.
local lag = 0.34
local afterTau = C.stepFollowYaw(0, math.pi / 2, lag, lag)
check(near(afterTau, (math.pi / 2) * (1 - math.exp(-1)), 1e-9), "lag response reaches 1-1/e at tau")
local after025 = C.stepFollowYaw(0, math.pi / 2, 0.25, 0.34)
local after045 = C.stepFollowYaw(0, math.pi / 2, 0.45, 0.34)
check(after025 > 0.05 and after025 < math.pi / 2, "yaw follow is not instant at 0.25 s")
check(after045 > after025 and after045 < math.pi / 2, "yaw follow progresses by 0.45 s without overshoot")
local frac025 = after025 / (math.pi / 2)
local frac045 = after045 / (math.pi / 2)
check(frac025 >= 0.4 and frac025 <= 0.75, "effective response ~0.34 s: partly caught up at 0.25 s")
check(frac045 >= 0.65 and frac045 <= 0.85, "effective response ~0.34 s: mostly caught up at 0.45 s")
check(C.stepFollowYaw(0, 1, 0, 0.34) == 0, "zero dt leaves yaw unchanged")
check(C.stepFollowYaw(0.5, 0.5, 0.1, 0.34) == 0.5, "matching yaw unchanged")
check(finite(C.stepFollowYaw(0.2, 0 / 0, 0.1, 0.34)), "NaN target stays finite")
check(near(C.stepFollowYaw(0.2, 1, 0 / 0, 0.34), 0.2), "NaN dt no-op")

-- Monotonic multi-step convergence without overshoot.
local yaw = 0
for _ = 1, 400 do
	local nextYaw = C.stepFollowYaw(yaw, 1.2, 1 / 60, lag)
	check(nextYaw >= yaw - 1e-12 and nextYaw <= 1.2 + 1e-12, "multi-step follow monotonic, no overshoot")
	yaw = nextYaw
end
check(near(yaw, 1.2, 1e-3), "multi-step follow converges to target")

-- Wrap across the +/- pi seam takes the short way around.
local wrappedStep = C.stepFollowYaw(3.0, -3.0, 0.34, 0.34)
check(wrappedStep >= -math.pi and wrappedStep <= math.pi, "wrapped follow yaw stays in range")
local errStart = math.abs(wrap(-3.0 - 3.0))
local errAfter = math.abs(wrap(-3.0 - wrappedStep))
check(errAfter < errStart, "wrap seam follow takes short path")

-- Config-clamped lag band.
check(near(C.clampFollowYawLag(0.1), 0.25), "follow lag clamped to 0.25 s")
check(near(C.clampFollowYawLag(1.0), 0.45), "follow lag clamped to 0.45 s")
check(near(C.clampFollowYawLag(nil), 0.34), "follow lag default 0.34 s")
check(near(C.clampFollowYawLag(0 / 0), 0.34), "NaN follow lag falls back to default")
local camDefault = C.new({}, { config = {}, player = { GetAttribute = function() return nil end } })
check(near(camDefault.yawFollowLag, 0.34), "camera default follow lag 0.34 s")
local camConfigured = C.new({}, { config = { Camera = { FollowYawLag = 0.30 } }, player = { GetAttribute = function() return nil end } })
check(near(camConfigured.yawFollowLag, 0.30), "camera accepts ShipConfig.Camera.FollowYawLag override")
local camClamped = C.new({}, { config = { Camera = { FollowYawLag = 2.0 } }, player = { GetAttribute = function() return nil end } })
check(near(camClamped.yawFollowLag, 0.45), "camera clamps lag into 0.25..0.45 s")
local camState = camConfigured:getOrbitState()
check(camState.yawFollowLag ~= nil and near(camState.yawFollowLag, 0.30), "orbit state reports follow lag")

-- 3. Wake trajectory + side wash -------------------------------------------------
local W = ShipWakeController
check(W.resolveTrailSpawn ~= nil and W.advectWake ~= nil and W.evaluateSideWash ~= nil, "wake pure helpers exported")

-- Ship trailing -Z: patch anchors at previous stern, extends behind along -Z.
local spawnPos, heading, right = W.resolveTrailSpawn(Vector3.new(0, 0, 0), Vector3.new(0, 0, -10), Vector3.new(0, 0, -1), 1, 2)
check(finiteVec(spawnPos) and finiteVec(heading) and finiteVec(right), "trail spawn finite")
check(near(heading.X, 0, 1e-9) and near(heading.Z, -1, 1e-9), "trail heading follows actual motion")
check(near(right.X, 1, 1e-9) and near(right.Z, 0, 1e-9), "trail right points starboard")
check(near(spawnPos.X, 1, 1e-9) and near(spawnPos.Z, 2, 1e-9), "trail spawn behind previous stern along trajectory")
check(spawnPos.Z > -10, "spawn stays behind current stern")

-- Turning: ship actually moved +X while its fallback hull forward still -Z.
local turnPos, turnHeading = W.resolveTrailSpawn(Vector3.new(0, 0, 0), Vector3.new(12, 0, 4), Vector3.new(0, 0, -1), 0, 3)
check(turnPos.X < 0 and turnPos.Z < 0, "turn spawn extends backward along actual diagonal path")
local travel = Vector3.new(12, 0, 4).Unit
check(near(turnHeading.X, travel.X, 1e-6) and near(turnHeading.Z, travel.Z, 1e-6), "turn heading uses actual trajectory not old forward")

-- Stationary: falls back to hull forward behind current stern.
local stillPos, stillHeading = W.resolveTrailSpawn(Vector3.new(5, 1, 5), Vector3.new(5, 1, 5), Vector3.new(0, 0, -1), 0, 2)
check(near(stillPos.X, 5, 1e-9) and near(stillPos.Z, 7, 1e-9), "stationary spawn behind stern along fallback forward")
check(near(stillHeading.Z, -1, 1e-9), "stationary heading uses fallback forward")
local zeroPos, zeroHeading = W.resolveTrailSpawn(nil, nil, Vector3.new(0, 0, 0), 0, 1)
check(finiteVec(zeroPos) and finiteVec(zeroHeading), "degenerate trail inputs stay finite")

-- Water-relative advection.
local adv = W.advectWake(Vector3.new(0, 0.1, 0), Vector3.new(2, 5, -1), Vector3.new(0.5, 0, 0), 2)
check(near(adv.X, 5, 1e-9) and near(adv.Z, -2, 1e-9), "advection uses horizontal water + drift velocity")
check(near(adv.Y, 0.1, 1e-6), "advection preserves height")
check(W.advectWake(Vector3.new(1, 0, 1), Vector3.new(9, 0, 9), Vector3.new(9, 0, 9), 0).X == 1, "zero dt no advection")
local nanAdv = W.advectWake(Vector3.new(0, 0, 0), Vector3.new(0 / 0, 0, 0), Vector3.new(math.huge, 0, 0), 1)
check(finiteVec(nanAdv), "NaN/inf advection stays finite")

-- Asymmetric side wash: starboard slip loads starboard, port slip loads port.
local starboardSlip = W.evaluateSideWash(1, 6, 0, 0, 0, 0.4, 10)
local portSlipSame = W.evaluateSideWash(-1, 6, 0, 0, 0, 0.4, 10)
check(starboardSlip.Immersion > portSlipSame.Immersion, "starboard slip loads starboard side more")
check(starboardSlip.Drive > portSlipSame.Drive, "starboard slip drives starboard spray more")
local portSlip = W.evaluateSideWash(-1, -6, 0, 0, 0, 0.4, 10)
local starboardSlipSame = W.evaluateSideWash(1, -6, 0, 0, 0, 0.4, 10)
check(portSlip.Immersion > starboardSlipSame.Immersion, "port slip loads port side more")
-- Roll asymmetry: positive right-vector-Y means port side down.
local portDown = W.evaluateSideWash(-1, 0, 0.3, 0, 0, 0.3, 8)
local starboardUp = W.evaluateSideWash(1, 0, 0.3, 0, 0, 0.3, 8)
check(portDown.Immersion > starboardUp.Immersion, "roll down side takes more wash")
-- Immersion/crest/speed increase immersion; calm still water emits nothing.
local calm = W.evaluateSideWash(-1, 0, 0, 0, 0, 0, 0)
check(calm.Immersion == 0 and calm.Drive == 0 and calm.Visible == false and calm.Emit == false, "calm still water no side wash")
local loaded = W.evaluateSideWash(1, 0, 0, 0.4, 0.2, 0.5, 12)
check(loaded.Immersion > 0.4 and loaded.Visible == true, "immersion/crest/speed raise side wash")
local extreme = W.evaluateSideWash(1, 1e9, 1e9, 1e9, 1e9, 1e9, 1e9)
check(finite(extreme.Immersion) and extreme.Immersion >= 0 and extreme.Immersion <= 1, "side wash immersion clamped")
check(finite(extreme.Drive) and extreme.Drive >= 0 and extreme.Drive <= 1, "side wash drive clamped")
local nanWash = W.evaluateSideWash(1, 0 / 0, 0 / 0, 0 / 0, 0 / 0, 0 / 0, 0 / 0)
check(finite(nanWash.Immersion) and finite(nanWash.Drive) and nanWash.Emit == false, "NaN side wash finite and neutral")
-- Single wake owner contract preserved.
check(W.resolveLookStyle ~= nil and W.resolveLookStyle("NorthAtlanticV6").LookId == "NorthAtlanticV6", "wake look resolver preserved")

-- 4. Audio rudder-load feedback ------------------------------------------------
local A = ShipAudioController
local calmFb = A.evaluateRudderFeedback({ rudder = 0, yawRate = 0, speed = 20, dt = 0.1, load = 0, cooldown = 0 })
check(calmFb.Load == 0 and calmFb.LoopBoost == 0 and calmFb.ShouldWash == false, "neutral rudder -> no turn feedback")
check(calmFb.Creak == false, "neutral rudder never creaks")

local slowFb = A.evaluateRudderFeedback({ rudder = 1, yawRate = 0.1, speed = 1.5, dt = 0.2, load = 0, cooldown = 0 })
check(slowFb.RawLoad == 0 and slowFb.Load == 0, "slow ship below threshold has no rudder load")
check(slowFb.ShouldWash == false, "slow ship never triggers turn wash")

-- High sustained starboard rudder at speed builds load and triggers one wash.
local starFb = { Load = 0 }
for _ = 1, 40 do
	starFb = A.evaluateRudderFeedback({ rudder = 0.8, yawRate = -0.08, speed = 20, dt = 0.1, load = starFb.Load, cooldown = 0 })
end
check(starFb.Load > 0.42, "sustained hard rudder at speed builds load")
check(starFb.Side == 1, "positive rudder loads starboard side")
check(starFb.ShouldWash == true, "loaded turn triggers turn wash when off cooldown")
check(starFb.WashVolume >= 0.12 and starFb.WashVolume <= 0.40, "turn wash volume is restrained")
check(starFb.LoopBoost > 0 and starFb.LoopBoost <= 1, "loop boost bounded")
check(starFb.Creak == false, "yaw/rudder load alone never triggers creak")

local portFb = { Load = 0 }
for _ = 1, 40 do
	portFb = A.evaluateRudderFeedback({ rudder = -0.8, yawRate = 0.08, speed = 20, dt = 0.1, load = portFb.Load, cooldown = 0 })
end
check(portFb.Side == -1, "negative rudder loads port side")
check(near(portFb.Load, starFb.Load, 1e-6), "port/starboard rudder load symmetric")
check(near(portFb.WashVolume, starFb.WashVolume, 1e-9), "wash volume symmetric")
local onCooldown = A.evaluateRudderFeedback({ rudder = 0.8, yawRate = -0.08, speed = 20, dt = 0.1, load = starFb.Load, cooldown = 1.5 })
check(onCooldown.ShouldWash == false, "turn wash suppressed while on cooldown")

-- Partial rudder stays below wash threshold.
local gentle = { Load = 0 }
for _ = 1, 40 do
	gentle = A.evaluateRudderFeedback({ rudder = 0.2, yawRate = 0.01, speed = 12, dt = 0.1, load = gentle.Load, cooldown = 0 })
end
check(gentle.Load > 0 and gentle.Load < 0.42, "gentle helm stays below wash threshold")
check(gentle.ShouldWash == false, "gentle helm does not trigger wash one-shot")

-- Yaw-only load (rudder centred) still maps side opposite bow yaw.
local yawOnly = { Load = 0 }
for _ = 1, 40 do
	yawOnly = A.evaluateRudderFeedback({ rudder = 0, yawRate = 0.15, speed = 20, dt = 0.1, load = yawOnly.Load, cooldown = 0 })
end
check(yawOnly.Load > 0 and yawOnly.Side == -1, "positive bow yaw loads starboard wash side")

-- Finite/NaN safety.
local nanFb = A.evaluateRudderFeedback({ rudder = 0 / 0, yawRate = math.huge, speed = 0 / 0, dt = 0 / 0, load = 0 / 0, cooldown = 0 / 0 })
check(finite(nanFb.Load) and finite(nanFb.LoopBoost) and nanFb.ShouldWash == false and nanFb.Creak == false, "NaN feedback inputs safe")
local clampedFb = A.evaluateRudderFeedback({ rudder = 9, yawRate = 0, speed = 1e9, dt = 1e9, load = 5, cooldown = 0 })
check(finite(clampedFb.Load) and clampedFb.Load >= 0 and clampedFb.Load <= 1, "feedback inputs clamped")

-- Existing physical creak + impact routing preserved; no new assets/sounds.
check(A.evaluateCreak({ tilt = 0, heeled = false, rollPitchRate = 0, impact = 0 }) == false, "calm hull still does not creak")
local creak, _, creakInt = A.evaluateCreak({ tilt = 0, heeled = false, rollPitchRate = 0, impact = 0.8 })
check(creak == true and creakInt == 0.8, "physical impact creak preserved")
check(A.EventMap.BowImpact ~= nil and A.EventMap.HullImpact ~= nil and A.EventMap.WaveImpact ~= nil, "existing impact event routes preserved")
local existingNames = {
	Crossing = true,
	BowSplash = true,
	PortWake = true,
	StarboardWake = true,
	HullWash = true,
	BowWake1 = true,
	BowWake2 = true,
	SternWake = true,
	Creak1 = true,
	Creak2 = true,
	WaveImpact1 = true,
	WaveImpact2 = true,
	WaveImpact3 = true,
	Rigging = true,
	Rigging2 = true,
}
for _, name in ipairs(A.OneShotNames) do
	check(existingNames[name] == true, "one-shot uses only existing ship sound: " .. tostring(name))
end
for key, id in pairs(A.AssetIds) do
	check(type(id) == "string" and id:match("^rbxassetid://%d+$") ~= nil, "asset id well-formed: " .. tostring(key))
end
check(A.AssetIds.PortWake == nil, "turn wash introduces no new PortWake asset id (reuses WakeSlosh)")
check(A.SoundDefs.PortWake.asset == "WakeSlosh1" and A.SoundDefs.StarboardWake.asset == "WakeSlosh2", "turn wash reuses existing wake slosh assets")
check(A.SoundDefs.WaveImpact1 ~= nil and A.SoundDefs.Creak1 ~= nil, "existing creak/impact sound defs untouched")

if failed > 0 then
	error(string.format("%d ship feedback checks failed (%d passed)", failed, passed))
end
print(string.format("test_ship_feedback: %d checks passed", passed))
