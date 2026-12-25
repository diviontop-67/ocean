-- Pure Lune validation for TEMPEST TIDE ship helm drive:
-- water-relative bidirectional speed governor, aux motor enable/throttle
-- response, low-speed yaw assist (fade/sign/astern), and helm input validation
-- (finite clamping, mode whitelist, rate limiting, authority).
-- Run: lune run tests/test_ship_drive.luau

local roblox = require("@lune/roblox")
Color3 = roblox.Color3
Vector3 = roblox.Vector3
CFrame = roblox.CFrame
game = { GetService = function(_, _name) return {} end }
script = {}

local ShipConfig = require("../src/ship/ShipConfig")
local ShipSailingController = require("../src/ship/ShipSailingController")
local ShipInputValidator = require("../src/ship/ShipInputValidator")
local ShipInputBindings = require("../src/gameplay_shared/ShipInputBindings")
local ShipInputSetup = require("../src/ship/ShipInputSetup")
local ShipHud = require("../src/ship/ShipHud")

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
local function withControls(over)
	local out = {}
	for k, v in pairs(ShipConfig.Controls) do
		out[k] = v
	end
	for k, v in pairs(over or {}) do
		out[k] = v
	end
	return out
end

-- 1. Water-relative forward speed ------------------------------------------------
local forward = Vector3.new(0, 0, -1)
local right = Vector3.new(1, 0, 0)
-- Boat moving -Z at 30 ground, current -Z at 20 -> 10 through water.
check(near(ShipSailingController.computeForwardSpeed(0, -30, 0, -20, 0, -1), 10, 1e-9), "water-relative forward speed subtracts current")
-- Same ground velocity with no current -> 30 through water.
check(near(ShipSailingController.computeForwardSpeed(0, -30, 0, 0, 0, -1), 30, 1e-9), "still water forward speed equals ground projection")
-- Crossing current has no forward component.
check(near(ShipSailingController.computeForwardSpeed(0, -12, 0, 0, 0, -1), 12, 1e-9), "forward projection only")
check(ShipSailingController.computeForwardSpeed(0 / 0, -10, 0, 0, 0, -1) == 0, "NaN velocity -> 0 forward speed")
check(ShipSailingController.computeForwardSpeed(10, -10, 0 / 0, 0, 0, -1) == 0, "NaN current -> 0 forward speed")
local nonFiniteRejected = true
for _, bad in ipairs({ 0 / 0, math.huge, -math.huge }) do
	for i = 1, 6 do
		local args = { 0, -10, 0, 0, 0, -1 }
		args[i] = bad
		local s = ShipSailingController.computeForwardSpeed(args[1], args[2], args[3], args[4], args[5], args[6])
		if not finite(s) or s ~= 0 then
			nonFiniteRejected = false
		end
	end
end
check(nonFiniteRejected, "any non-finite computeForwardSpeed component -> 0")

-- 2. Bidirectional speed governor ------------------------------------------------
local controls = withControls({
	MaxForwardSpeed = 32,
	MaxReverseSpeed = 8,
	MaxAuxMotorAccel = 2.4,
	AuxMotorEnabled = true,
	LowSpeedYawAssist = 0.0,
	ThrottleResponse = 2.2,
})
local gov = ShipSailingController.computeSpeedGovernor

check(near(gov(4, 10, controls), 4, 1e-9), "below MaxForwardSpeed positive force allowed")
check(gov(4, controls.MaxForwardSpeed, controls) == 0, "positive force blocked at MaxForwardSpeed")
check(gov(4, controls.MaxForwardSpeed + 0.01, controls) == 0, "positive force blocked above MaxForwardSpeed")
check(gov(0.001, controls.MaxForwardSpeed + 20, controls) == 0, "even tiny positive force blocked when overspeed")
check(near(gov(-4, 10, controls), -4, 1e-9), "negative force allowed while moving forward")
check(near(gov(4, -10, controls), 4, 1e-9), "positive force allowed while reversing (braking)")
check(near(gov(-4, -7.9, controls), -4, 1e-9), "negative force allowed above -MaxReverseSpeed")
check(gov(-4, -controls.MaxReverseSpeed, controls) == 0, "negative force blocked at -MaxReverseSpeed")
check(gov(-4, -controls.MaxReverseSpeed - 0.5, controls) == 0, "negative force blocked below -MaxReverseSpeed")
check(gov(0, 100, controls) == 0, "zero force stays zero")
check(gov(0 / 0, 10, controls) == 0, "NaN force -> 0")
check(finite(gov(4, 0 / 0, controls)), "NaN speed -> finite governor result")

-- Governor uses water-relative speed: ground 40 ahead but current 20 ahead ->
-- only 20 through water, so drive is still allowed.
local relFwd = ShipSailingController.computeForwardSpeed(0, -40, 0, -20, 0, -1)
check(near(relFwd, 20, 1e-9), "ground 40 with 20 current -> 20 water-relative")
check(near(gov(3, relFwd, controls), 3, 1e-9), "governor allows force at 20 water-relative despite 40 ground speed")
-- Ground 20 ahead against 20 current astern -> 40 through water -> blocked.
local relFwdHard = ShipSailingController.computeForwardSpeed(0, -20, 0, 20, 0, -1)
check(near(relFwdHard, 40, 1e-9), "ground 20 against 20 current -> 40 water-relative")
check(gov(3, relFwdHard, controls) == 0, "governor blocks force at 40 water-relative despite 20 ground speed")
-- Astern water-relative: ground -10 Z with current -20 Z -> +10 Z relative to
-- the water, projected on forward (0,0,-1) -> -10 astern.
local relAstern = ShipSailingController.computeForwardSpeed(0, -10, 0, -20, 0, -1)
check(near(relAstern, -10, 1e-9), "astern water-relative speed")
check(gov(-3, relAstern, controls) == 0, "reverse force blocked below -MaxReverseSpeed in water frame")
check(near(gov(3, relAstern, controls), 3, 1e-9), "forward force allowed while moving astern")
-- Guards: missing config fields fall back to defaults.
check(gov(1, 32, {}) == 0, "governor default MaxForwardSpeed 32")
check(gov(-1, -8, {}) == 0, "governor default MaxReverseSpeed 8")
check(near(gov(1, 0, {}), 1, 1e-9), "governor default allows force at rest")

-- 3. Aux motor enable and throttle response --------------------------------------
local aux = ShipSailingController.computeAuxMotorAccel
check(near(aux(1, controls), 2.4, 1e-9), "full forward throttle -> MaxAuxMotorAccel")
check(near(aux(-1, controls), -0.6, 1e-9), "full reverse throttle scaled by MaxReverseSpeed/MaxForwardSpeed")
check(near(aux(0.5, controls), 1.2, 1e-9), "half throttle -> half motor accel")
check(near(aux(5, controls), 2.4, 1e-9), "throttle clamped to 1")
check(near(aux(-5, controls), -0.6, 1e-9), "negative throttle clamped to -1")
check(aux(1, withControls({ AuxMotorEnabled = true })) > 0, "AuxMotorEnabled=true drives forward")
check(aux(-1, withControls({ AuxMotorEnabled = true })) < 0, "AuxMotorEnabled=true drives reverse")
check(aux(1, withControls({ AuxMotorEnabled = false })) == 0, "AuxMotorEnabled=false disables forward motor")
check(aux(-1, withControls({ AuxMotorEnabled = false })) == 0, "AuxMotorEnabled=false disables reverse motor")
check(near(aux(1, { MaxAuxMotorAccel = 2.4 }), 2.4, 1e-9), "nil AuxMotorEnabled defaults to enabled (guarded)")
check(aux(0, controls) == 0, "zero throttle -> zero motor")
check(aux(0 / 0, controls) == 0, "NaN throttle -> zero motor")
check(finite(aux(1, {})), "empty controls -> finite motor accel")

-- Throttle response: exponential approach, monotonic, smooth forward/reverse.
local approach = ShipInputValidator.approach
local dt = 1 / 60
local t = 0
local prev = -1
local monotonic = true
for _ = 1, 90 do
	t = approach(t, 1, controls.ThrottleResponse, dt)
	if t < prev then
		monotonic = false
	end
	prev = t
end
check(monotonic, "smoothed throttle increases monotonically toward target")
check(t > 0.05 and t < 1, "smoothed throttle moves gradually (not instant)")
check(t > 0.95, "smoothed throttle converges on target (~1.5s)")
local tRev = approach(0, -1, controls.ThrottleResponse, dt)
check(tRev < 0 and tRev > -1, "reverse throttle smoothed smoothly")
check(approach(0, 1, controls.ThrottleResponse, 0) == 0, "zero dt -> no throttle change")

-- 4. Low-speed yaw assist (disabled in production; compatibility helper kept) ---
local authority = ShipSailingController.computeLowSpeedAuthority
check(near(authority(0, controls), 0.82, 1e-9), "authority at rest = 1 - 0.18")
check(near(authority(3.5, controls), 0.5, 1e-9), "authority at 3.5 studs/s = 0.5")
check(near(authority(7, controls), 0, 1e-9), "authority zero at 7 studs/s")
check(authority(8, controls) == 0 and authority(40, controls) == 0, "authority stays zero above 7 studs/s")
check(near(authority(-3.5, controls), authority(3.5, controls), 1e-9), "authority uses |forwardSpeed| (astern symmetric)")
check(authority(0.5, controls) > authority(2, controls) and authority(2, controls) > authority(4, controls), "authority fades monotonically")
check(near(authority(0.1, controls), 0.82, 1e-9), "authority floor keeps max at 0.82 at very low speed")
check(authority(0 / 0, controls) == 0, "NaN speed -> zero authority")
check(finite(authority(math.huge, controls)) and authority(math.huge, controls) == 0, "infinite speed -> zero authority")

-- Locked P0: production config disables low-speed yaw assist entirely, so the
-- helper yields zero at every speed with the real ShipConfig.Controls.
check(ShipConfig.Controls.LowSpeedYawAssist == 0, "config LowSpeedYawAssist disabled (0.0)")
local yawAssist = ShipSailingController.computeYawAssist
local prodAssistZero = true
for _, speed in ipairs({ -10, -3, 0, 3, 10, 30 }) do
	if yawAssist(1, speed, ShipConfig.Controls) ~= 0 or yawAssist(-1, speed, ShipConfig.Controls) ~= 0 then
		prodAssistZero = false
	end
end
check(prodAssistZero, "production controls produce zero yaw assist at every speed and rudder")
check(yawAssist(1, 0, {}) == 0, "default LowSpeedYawAssist 0 when config field absent (assist disabled)")

-- Compatibility math still works when a legacy config explicitly enables it.
local assistControls = withControls({ LowSpeedYawAssist = 0.6 })
local yawFwdRest = yawAssist(1, 0, assistControls)
check(yawFwdRest < 0, "positive rudder at rest yaws starboard (negative world +Y)")
check(near(yawFwdRest, -0.6 * 0.82, 1e-9), "yaw assist magnitude = LowSpeedYawAssist * authority at rest")
check(yawAssist(-1, 0, assistControls) > 0, "negative rudder yaws port")
check(near(yawAssist(-1, 0, assistControls), -yawFwdRest, 1e-9), "rudder sign symmetry")
check(yawAssist(0, 0, assistControls) == 0, "zero rudder -> zero yaw assist")
check(yawAssist(1, 7, assistControls) == 0 and yawAssist(1, 12, assistControls) == 0, "no yaw assist at/above fade speed")
local yawFwd3 = yawAssist(1, 3, assistControls)
local yawFwd5 = yawAssist(1, 5, assistControls)
check(yawFwd3 < 0 and math.abs(yawFwd3) < math.abs(yawFwdRest), "yaw assist fades with forward speed")
check(math.abs(yawFwd5) < math.abs(yawFwd3) and yawFwd5 < 0, "yaw assist fades further at 5 studs/s")
check(yawAssist(-1, 3, assistControls) > 0, "negative rudder assist sign forward at speed")

-- Astern reverses appropriately (matches rudder reversal).
local yawAstern = yawAssist(1, -3, assistControls)
check(yawAstern > 0, "positive rudder astern yaws opposite sign (rudder reversal)")
check(near(yawAstern, -yawFwd3, 1e-9), "astern yaw assist mirrors forward magnitude")
check(yawAssist(-1, -3, assistControls) < 0, "port rudder astern mirrors")

-- Fade sweep: finite, capped by LowSpeedYawAssist, separate from rudder.
local capped = true
local maxAbs = 0
for _, speed in ipairs({ -10, -7, -5, -2, -0.5, 0, 0.5, 2, 5, 7, 10, 30 }) do
	local y = yawAssist(1, speed, assistControls)
	if not finite(y) or math.abs(y) > assistControls.LowSpeedYawAssist + 1e-9 then
		capped = false
	end
	maxAbs = math.max(maxAbs, math.abs(y))
end
check(capped, "yaw assist finite and capped by LowSpeedYawAssist")
check(maxAbs <= assistControls.LowSpeedYawAssist + 1e-9, "yaw assist never exceeds configured cap")

local custom = withControls({ LowSpeedYawAssist = 0.3 })
check(math.abs(yawAssist(1, 0, custom)) <= 0.3 + 1e-9, "custom LowSpeedYawAssist cap respected")
check(near(yawAssist(1, 0, custom), -0.3 * 0.82, 1e-9), "custom LowSpeedYawAssist scales assist")
check(yawAssist(0 / 0, 0, assistControls) == 0, "NaN rudder -> zero yaw assist")
check(yawAssist(math.huge, 0, assistControls) == 0, "huge rudder clamped to full, finite")

-- Separate from rudder: assist exists at zero speed where rudder force is zero,
-- and changing RudderMaxAccel does not change the assist.
check(ShipSailingController.computeRudderAccel(1, 0, assistControls) == 0, "rudder force zero at zero speed")
check(yawAssist(1, 0, assistControls) ~= 0, "legacy-enabled yaw assist active at zero speed")
local rudderCapped = withControls({ LowSpeedYawAssist = 0.6, RudderMaxAccel = 0.5 })
check(near(yawAssist(1, 0, rudderCapped), yawFwdRest, 1e-9), "yaw assist independent of RudderMaxAccel cap")

-- 5. Sail polar / existing governor behavior preserved ---------------------------
local trimScale = controls.SailMinTrimScale + (1 - controls.SailMinTrimScale) * controls.SailDefaultTrim
local followDrive = ShipSailingController.computeSailAccel(0, 0, -22, 0, 0, 0, forward, right, trimScale, controls, 0)
check(followDrive > 1.5, "sail polar following wind drive preserved")
local govDrive = ShipSailingController.computeSailAccel(0, 0, -22, 0, 0, -40, forward, right, trimScale, controls, 40)
check(govDrive < followDrive, "sail drive bleed above MaxForwardSpeed preserved")
local govDriveAtMax = ShipSailingController.computeSailAccel(0, 0, -22, 0, 0, -(controls.MaxForwardSpeed + 5), forward, right, trimScale, controls, controls.MaxForwardSpeed + 5)
check(govDriveAtMax <= 0.001, "no positive sail drive above MaxForwardSpeed preserved")
check(ShipSailingController.computeRudderAccel(1, 10, controls) < 0, "rudder sign forward preserved")
check(ShipSailingController.computeRudderAccel(1, -10, controls) > 0, "rudder reversal astern preserved")

-- 6. ShipInputValidator: payload, NaN/inf, clamping ------------------------------
local V = ShipInputValidator
check(V.sanitize(nil) == nil, "nil payload rejected")
check(V.sanitize("bad") == nil, "string payload rejected")
check(V.sanitize(42) == nil, "number payload rejected")

local empty = V.sanitize({})
check(empty ~= nil, "empty table accepted with defaults")
check(empty.Throttle == 0 and empty.Rudder == 0 and empty.SailTrim == 0 and empty.Brake == 0, "missing fields default to 0")
check(empty.Mode == "Assist", "Mode defaults to Assist")

local raw = { Throttle = 5, Rudder = -5, SailTrim = 2, Brake = 3 }
local clamped = V.sanitize(raw)
check(clamped ~= nil, "over-range finite payload accepted")
check(clamped.Throttle == 1 and clamped.Rudder == -1 and clamped.SailTrim == 1 and clamped.Brake == 1, "fields clamped to limits")
check(clamped ~= raw and raw.Throttle == 5, "sanitize returns fresh table without mutating input")
local low = V.sanitize({ Throttle = -5, Rudder = 5, SailTrim = -5, Brake = -5 })
check(low.Throttle == -1 and low.Rudder == 1 and low.SailTrim == -1 and low.Brake == 0, "negative clamping (Brake min 0)")
local valid = V.sanitize({ Throttle = 0.25, Rudder = -0.5, SailTrim = 0.75, Brake = 0.5 })
check(near(valid.Throttle, 0.25) and near(valid.Rudder, -0.5) and near(valid.SailTrim, 0.75) and near(valid.Brake, 0.5), "in-range values preserved")

check(V.sanitize({ Throttle = 0 / 0 }) == nil, "NaN Throttle rejected")
check(V.sanitize({ Rudder = math.huge }) == nil, "inf Rudder rejected")
check(V.sanitize({ SailTrim = -math.huge }) == nil, "-inf SailTrim rejected")
check(V.sanitize({ Brake = 0 / 0 }) == nil, "NaN Brake rejected")
check(V.sanitize({ Throttle = "1" }) == nil, "string Throttle rejected")
check(V.sanitize({ Rudder = true }) == nil, "boolean Rudder rejected")
check(V.sanitize({ Throttle = 0.5, Mode = "bogus" }) == nil, "invalid mode rejects payload")
check(V.sanitize({ Throttle = 0.5, Mode = 0 / 0 }) == nil, "non-string mode rejects payload")

check(V.sanitize({ Mode = "Assist" }).Mode == "Assist", "Mode Assist accepted")
check(V.sanitize({ Mode = "SailOnly" }).Mode == "SailOnly", "Mode SailOnly accepted")
check(V.sanitize({ Mode = "assist" }) == nil, "mode whitelist is case-sensitive")
check(V.sanitize({ Mode = "Auto" }) == nil, "unknown Mode rejected")
check(V.sanitize({ Mode = 1 }) == nil, "numeric Mode rejected")
check(V.sanitize({ Mode = true }) == nil, "boolean Mode rejected")
check(V.sanitize({ Mode = {} }) == nil, "table Mode rejected")
check(V.sanitize({ Mode = false }) == nil, "false Mode rejected")
check(V.sanitizeMode(nil) == "Assist", "sanitizeMode nil -> default")
check(V.sanitizeMode("SailOnly") == "SailOnly", "sanitizeMode SailOnly")
check(V.sanitizeMode("Other") == nil, "sanitizeMode rejects unknown")
check(V.clampField("Throttle", 9) == 1, "clampField clamps Throttle")
check(V.clampField("Brake", 0 / 0) == 0, "clampField NaN -> default")

-- 7. Rate limiting + helm authority ----------------------------------------------
local limiter = V.newRateLimiter(3, 1.0)
local p1 = { Name = "Helm" }
local p2 = { Name = "Crew" }
check(limiter:allow(p1, 0.0) == true, "rate limit allows 1st message")
check(limiter:allow(p1, 0.1) == true, "rate limit allows 2nd message")
check(limiter:allow(p1, 0.2) == true, "rate limit allows 3rd message")
check(limiter:allow(p1, 0.3) == false, "rate limit blocks 4th message in window")
check(limiter:allow(p2, 0.3) == true, "rate limit buckets are per player")
check(limiter:allow(p1, 0.99) == false, "still blocked before window expires")
check(limiter:allow(p1, 1.0) == true, "window expiry frees a slot")
check(limiter:allow(p1, 1.01) == false, "then blocked again at burst cap")
limiter:clear(p1)
check(limiter:allow(p1, 1.02) == true, "clear(player) resets that player")
limiter:clear()
check(limiter:allow(p2, 1.03) == true, "clear() resets all buckets")

check(V.isHelmOperator("p1", "p1") == true, "helm operator accepted")
check(V.isHelmOperator("p2", "p1") == false, "non-helm player rejected")
check(V.isHelmOperator(nil, "p1") == false, "nil player rejected")
check(V.isHelmOperator("p1", nil) == false, "nil helm rejected (no helm seated)")

local malformedFinite = true
for _, bad in ipairs({ 0 / 0, math.huge, -math.huge }) do
	for _, key in ipairs({ "Throttle", "Rudder", "SailTrim", "Brake" }) do
		local p = { Throttle = 0, Rudder = 0, SailTrim = 0, Brake = 0 }
		p[key] = bad
		if V.sanitize(p) ~= nil then
			malformedFinite = false
		end
	end
end
check(malformedFinite, "all non-finite fields rejected across payload keys")

-- 8. Motor-disabled input bindings + HUD hints -----------------------------------
check(ShipConfig.Controls.AuxMotorEnabled == false, "config aux motor disabled")
local motorOff = ShipInputSetup.resolveActions(ShipInputBindings, false)
local motorOn = ShipInputSetup.resolveActions(ShipInputBindings, true)
local offThrottle, offRudder, offTrim, offBrake = false, false, false, false
for _, spec in ipairs(motorOff) do
	if spec.StateKey == "forward" or spec.StateKey == "reverse" or string.find(spec.Action, "Throttle", 1, true) ~= nil then
		offThrottle = true
	end
	if spec.StateKey == "rudderLeft" or spec.StateKey == "rudderRight" then offRudder = true end
	if spec.StateKey == "sailIncrease" or spec.StateKey == "sailDecrease" then offTrim = true end
	if spec.StateKey == "brake" then offBrake = true end
end
check(not offThrottle, "motor-off bindings exclude W/S/RT/LT throttle actions")
check(offRudder and offTrim and offBrake, "motor-off bindings keep rudder/sail/brake")
check(#motorOn == #ShipInputBindings.BoolActions, "motor-on bindings include all actions")
check(#motorOff == #ShipInputBindings.BoolActions - 2, "exactly two throttle actions are motor-only")
local onThrottle = 0
for _, spec in ipairs(motorOn) do
	if spec.StateKey == "forward" or spec.StateKey == "reverse" then onThrottle += 1 end
end
check(onThrottle == 2, "motor-on bindings include forward/reverse throttle")
check(ShipInputSetup.resolveActions(ShipInputBindings, nil) ~= nil and #ShipInputSetup.resolveActions(ShipInputBindings, nil) == #motorOff, "nil motor flag treated as disabled")

local function containsText(haystack, needle)
	return string.find(string.lower(tostring(haystack)), string.lower(needle), 1, true) ~= nil
end
local hudOff = ShipHud.hintTexts(false)
local hudOn = ShipHud.hintTexts(true)
for _, state in ipairs({ "CaveIdle", "NormalSailing" }) do
	check(not containsText(hudOff.StateHints[state], "throttle"), "motor-off " .. state .. " hint has no throttle")
	check(not containsText(hudOff.StateHints[state], "W/S"), "motor-off " .. state .. " hint has no W/S")
	check(containsText(hudOff.StateHints[state], "rudder") and containsText(hudOff.StateHints[state], "sails"), "motor-off " .. state .. " hint keeps rudder/sails")
	check(containsText(hudOn.StateHints[state], "throttle") and containsText(hudOn.StateHints[state], "W/S"), "motor-on " .. state .. " hint mentions throttle")
end
check(not containsText(hudOff.Keyboard, "W/S") and not containsText(hudOff.Keyboard, "throttle"), "motor-off keyboard hint has no throttle")
check(not containsText(hudOff.Gamepad, "RT/LT") and not containsText(hudOff.Gamepad, "throttle"), "motor-off gamepad hint has no throttle")
check(not containsText(hudOff.Touch, "throttle"), "motor-off touch hint has no throttle")
check(containsText(hudOff.Keyboard, "A/D") and containsText(hudOff.Keyboard, "Q/E"), "motor-off keyboard hint keeps rudder/sail keys")
check(containsText(hudOn.Keyboard, "W/S") and containsText(hudOn.Gamepad, "RT/LT") and containsText(hudOn.Touch, "throttle"), "motor-on hints mention throttle inputs")

print(string.format("test_ship_drive: %d passed, %d failed", passed, failed))
if failed > 0 then
	error(string.format("%d ship drive checks failed", failed))
end
