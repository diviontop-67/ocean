-- Pure Lune validation for TEMPEST TIDE ship maneuvering (locked P0):
-- config values, effective rudder deadzone/exponent, empirical signed u*|u|
-- rudder accel, astern reversal, zero low-speed assist, yaw hydrodynamic
-- damping (linear + quadratic + smooth soft limit), turn dragged, yaw inertia
-- and turn radius helpers, and finite/no-NaN sweeps.
-- Run: lune run tests/test_ship_maneuvering.luau

local roblox = require("@lune/roblox")
Vector3 = roblox.Vector3
game = { GetService = function(_, _name) return {} end }
script = {}

local ShipConfig = require("../src/ship/ShipConfig")
local ShipSailingController = require("../src/ship/ShipSailingController")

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

local S = ShipSailingController
local C = ShipConfig.Controls

-- 1. Locked P0 config values ----------------------------------------------------
check(C.LowSpeedYawAssist == 0.0, "LowSpeedYawAssist locked 0.0")
check(C.RudderAccel == 0.0020, "RudderAccel locked 0.0020")
check(C.RudderMaxAccel == 1.25, "RudderMaxAccel locked 1.25")
check(C.RudderResponse == 1.8, "RudderResponse locked 1.8")
check(C.RudderMaxAngleDeg == 24, "RudderMaxAngleDeg locked 24")
check(C.RudderDeadzone == 0.06, "RudderDeadzone locked 0.06")
check(C.RudderCurveExponent == 1.25, "RudderCurveExponent locked 1.25")
check(C.YawDampingLinear == 0.75, "YawDampingLinear locked 0.75")
check(C.YawDampingQuadratic == 0.12, "YawDampingQuadratic locked 0.12")
check(C.RudderDragRatio == 0.18, "RudderDragRatio locked 0.18")
check(C.MaxNormalYawRate == 0.15, "MaxNormalYawRate locked 0.15")
check(C.YawSoftLimitStart == 0.16, "YawSoftLimitStart locked 0.16")
check(C.YawSoftLimitGain == 2.5, "YawSoftLimitGain locked 2.5")
-- Preserved sail / keel / motor contract.
check(C.MaxForwardSpeed == 32 and C.MaxReverseSpeed == 8, "MaxForwardSpeed/MaxReverseSpeed unchanged 32/8")
check(C.AuxMotorEnabled == false, "AuxMotorEnabled stays false")
check(C.KeelLinearAccel == 0.9 and C.KeelQuadraticAccel == 0.16 and C.KeelMaxAccel == 7.5, "keel values unchanged")

-- 2. Effective rudder input: deadzone + exponent, symmetric ---------------------
local rudderIn = S.computeRudderInput
check(rudderIn(0, C) == 0, "effective rudder zero at zero input")
check(rudderIn(0.03, C) == 0 and rudderIn(-0.03, C) == 0, "inside deadzone -> zero")
check(rudderIn(C.RudderDeadzone, C) == 0 and rudderIn(-C.RudderDeadzone, C) == 0, "deadzone boundary -> zero")
check(rudderIn(1, C) == 1 and rudderIn(-1, C) == -1, "full deflection -> full effective input")
check(rudderIn(2, C) == 1 and rudderIn(-2, C) == -1, "over-range clamped to full")
local halfRaw = C.RudderDeadzone + (1 - C.RudderDeadzone) * 0.5
check(near(rudderIn(halfRaw, C), 0.5 ^ C.RudderCurveExponent, 1e-9), "exponent applied after deadzone renormalization")
check(rudderIn(halfRaw, C) < 0.5, "exponent > 1 reduces mid-range response")
local symOk = true
local monoOk = true
local prevEff = -1
for i = 0, 100 do
	local x = i / 100
	local p = rudderIn(x, C)
	local n = rudderIn(-x, C)
	if not near(p, -n, 1e-12) then
		symOk = false
	end
	if p < prevEff - 1e-12 then
		monoOk = false
	end
	prevEff = p
end
check(symOk, "effective rudder is odd-symmetric across full range")
check(monoOk, "effective rudder monotonic non-decreasing")
check(rudderIn(0 / 0, C) == 0, "NaN rudder -> zero effective input")
check(rudderIn(math.huge, C) == 0 and rudderIn(-math.huge, C) == 0, "infinite rudder rejected to zero effective input")
check(near(S.computeRudderCommandDeg(1, C), 24, 1e-9), "full rudder command 24 deg")
check(near(S.computeRudderCommandDeg(-1, C), -24, 1e-9), "full port rudder command -24 deg")
check(S.computeRudderCommandDeg(0, C) == 0, "neutral rudder command 0 deg")
check(finite(S.computeRudderCommandDeg(0 / 0, C)), "NaN command deg finite")

-- Rudder response: symmetry, gradual release, no snap.
local response = S.computeRudderResponse
check(response(0, 1, 1 / 60, C) > 0 and response(0, 1, 1 / 60, C) < 0.1, "rudder response gradual")
check(near(response(0, 1, 1 / 60, C), -response(0, -1, 1 / 60, C), 1e-12), "response symmetric by sign")
check(response(0.4, 0.4, 1 / 60, C) == 0.4, "zero error holds")
check(response(0.4, 0, 0, C) == 0.4, "zero dt holds")
local rel = 1
local relPrev = 1
local relMono = true
local maxStep = 0
for _ = 1, 180 do
	rel = response(rel, 0, 1 / 60, C)
	if rel > relPrev + 1e-12 or rel < 0 then
		relMono = false
	end
	maxStep = math.max(maxStep, relPrev - rel)
	relPrev = rel
end
check(relMono, "rudder release decays monotonically toward neutral without sign flip")
check(rel < 0.01 and rel > 0, "rudder release settles near neutral after 3s (gradual, not snap)")
check(maxStep < 0.05, "rudder release has no single-frame snap")

-- 3. Empirical signed u*|u| rudder accel ----------------------------------------
local rudderAccel = S.computeRudderAccel
check(rudderAccel(1, 0, C) == 0, "zero flow -> zero rudder accel")
check(rudderAccel(-1, 0, C) == 0, "zero flow negative input -> zero rudder accel")
check(rudderAccel(1, 10, C) < 0, "starboard rudder ahead pushes stern to port")
check(rudderAccel(-1, 10, C) > 0, "port rudder ahead pushes stern to starboard")
check(near(rudderAccel(-1, 10, C), -rudderAccel(1, 10, C), 1e-12), "rudder input sign symmetry ahead")
check(near(rudderAccel(1, 10, C), -C.RudderAccel * 10 * 10, 1e-12), "quadratic u*|u| at 10 studs/s")
check(near(rudderAccel(0.5, 10, C), 0.5 * rudderAccel(1, 10, C), 1e-12), "linear in effective input")
local a5 = math.abs(rudderAccel(1, 5, C))
local a10 = math.abs(rudderAccel(1, 10, C))
local a15 = math.abs(rudderAccel(1, 15, C))
check(near(a10 / a5, 4, 1e-9), "doubling flow -> 4x rudder accel below saturation")
check(near(a15 / a5, 9, 1e-9), "tripling flow -> 9x rudder accel below saturation")
for _, speed in ipairs({ 2, 5, 10, 15, 20, 24 }) do
	local expected = C.RudderAccel * speed * speed
	check(expected < C.RudderMaxAccel, "reference speed " .. speed .. " is below saturation")
	check(near(math.abs(rudderAccel(1, speed, C)), expected, 1e-12), "unsat rudder accel at " .. speed .. " studs/s")
end
check(math.abs(rudderAccel(1, 20, C)) < C.RudderMaxAccel, "20 studs/s not saturated")
check(near(math.abs(rudderAccel(1, 25, C)), C.RudderMaxAccel, 1e-9), "saturation onset at 25 studs/s")
check(near(math.abs(rudderAccel(1, 32, C)), C.RudderMaxAccel, 1e-9), "32 studs/s saturated at RudderMaxAccel")
check(near(rudderAccel(1, 32, C), -C.RudderMaxAccel, 1e-9), "saturated sign ahead")
-- Astern reverses sign.
check(rudderAccel(1, -10, C) > 0, "positive rudder astern reverses sign")
check(near(rudderAccel(1, -10, C), -rudderAccel(1, 10, C), 1e-12), "astern mirrors forward magnitude")
check(rudderAccel(-1, -10, C) < 0, "port rudder astern mirrors")
check(near(rudderAccel(1, -32, C), C.RudderMaxAccel, 1e-9), "astern saturation capped at +RudderMaxAccel")
check(rudderAccel(0, 10, C) == 0, "neutral rudder -> zero rudder accel")
check(rudderAccel(0 / 0, 10, C) == 0, "NaN rudder -> zero rudder accel")
check(finite(rudderAccel(1, 0 / 0, C)) and rudderAccel(1, 0 / 0, C) == 0, "NaN flow -> zero rudder accel")
check(finite(rudderAccel(1, math.huge, C)), "infinite flow -> finite capped accel")
check(finite(rudderAccel(1, -math.huge, C)), "negative infinite flow -> finite capped accel")
-- Deadzone feeds the rudder force: stick inside deadzone yields zero force.
check(rudderAccel(rudderIn(0.03, C), 10, C) == 0, "deadzone input produces zero rudder accel")

-- 4. Low-speed yaw assist disabled in production --------------------------------
local yawAssist = S.computeYawAssist
local prodAssistZero = true
for _, speed in ipairs({ -30, -10, -3, -0.5, 0, 0.5, 3, 10, 30 }) do
	for _, rudder in ipairs({ -1, -0.5, 0.5, 1 }) do
		if yawAssist(rudder, speed, C) ~= 0 then
			prodAssistZero = false
		end
	end
end
check(prodAssistZero, "production yaw assist is zero at every speed and rudder")
check(yawAssist(1, 0, {}) == 0, "absent LowSpeedYawAssist defaults to disabled")
local legacy = withControls({ LowSpeedYawAssist = 0.6 })
check(yawAssist(1, 0, legacy) < 0, "compatibility helper still works when explicitly enabled")

-- 5. Yaw hydrodynamic damping accel / torque -----------------------------------
local yawAccel = S.computeYawDampingAccel
local yawTorque = S.computeYawDampingTorque
check(yawAccel(0, C) == 0, "zero yaw rate -> zero damping accel")
check(yawAccel(0.05, C) < 0, "positive yaw rate damped negatively (opposes yaw)")
check(yawAccel(-0.05, C) > 0, "negative yaw rate damped positively (opposes yaw)")
local dampSym = true
local dampOpposes = true
local dampMono = true
local prevMag = 0
for i = 1, 200 do
	local r = i * 0.005
	local pos = yawAccel(r, C)
	local neg = yawAccel(-r, C)
	if not near(pos, -neg, 1e-12) then
		dampSym = false
	end
	if not (pos < 0 and neg > 0) then
		dampOpposes = false
	end
	if math.abs(pos) < prevMag - 1e-12 then
		dampMono = false
	end
	prevMag = math.abs(pos)
end
check(dampSym, "yaw damping odd-symmetric")
check(dampOpposes, "yaw damping always opposes yaw rate")
check(dampMono, "yaw damping magnitude monotonically increasing")

-- Linear + quadratic exact below soft-limit start.
local function pureDamping(r)
	return C.YawDampingLinear * r + C.YawDampingQuadratic * r * r
end
check(near(yawAccel(0.05, C), -pureDamping(0.05), 1e-12), "linear+quadratic yaw damping at 0.05 rad/s")
check(near(yawAccel(0.15, C), -pureDamping(0.15), 1e-12), "linear+quadratic yaw damping at 0.15 rad/s")
check(near(yawAccel(C.YawSoftLimitStart, C), -pureDamping(C.YawSoftLimitStart), 1e-12), "soft limiter inactive at start threshold")
local a01 = math.abs(yawAccel(0.1, C))
local a02 = math.abs(yawAccel(0.2, C))
check(a02 > 2 * a01, "quadratic term makes damping super-linear")

-- Soft limiter only above start, smooth onset.
local eps = 1e-4
local belowStart = math.abs(yawAccel(C.YawSoftLimitStart - eps, C))
local atStart = math.abs(yawAccel(C.YawSoftLimitStart, C))
local aboveStart = math.abs(yawAccel(C.YawSoftLimitStart + eps, C))
check(near(belowStart, pureDamping(C.YawSoftLimitStart - eps), 1e-12), "no soft term below threshold")
check(math.abs(aboveStart - atStart - (atStart - belowStart)) < 1e-6, "soft limiter continuous and C1-smooth at threshold")
local justAbove = math.abs(yawAccel(C.YawSoftLimitStart + 0.001, C))
check(justAbove > pureDamping(C.YawSoftLimitStart + 0.001), "soft limiter engages just above threshold")
check(justAbove - pureDamping(C.YawSoftLimitStart + 0.001) < 1e-4, "soft limiter onset is gradual near threshold")
local highRate = 1.0
local highPure = pureDamping(highRate)
local highActual = math.abs(yawAccel(highRate, C))
check(highActual > highPure + 1.0, "soft limiter materially bounds high yaw rate")
check(highActual < C.YawDampingLinear * highRate + C.YawDampingQuadratic * highRate * highRate + C.YawSoftLimitGain, "soft limiter bounded by gain")

-- Torque = I_y * accel about world +Y, zero at zero yaw / invalid inertia.
local Iy = S.computeYawInertia(2200, 18, 56)
local tqPos = yawTorque(0.05, Iy, C)
check(finiteVec(tqPos) and tqPos.X == 0 and tqPos.Z == 0, "yaw damping torque purely about world +Y")
check(math.abs(tqPos.Y / (yawAccel(0.05, C) * Iy) - 1) < 1e-5, "yaw damping torque = I_y * accel")
check(tqPos.Y < 0, "positive yaw rate -> negative world +Y torque")
check(yawTorque(-0.05, Iy, C).Y > 0, "negative yaw rate -> positive world +Y torque")
check(yawTorque(0, Iy, C).Magnitude == 0, "zero yaw rate -> zero torque")
check(yawTorque(0.05, 0, C).Magnitude == 0, "zero inertia -> zero torque")
check(finiteVec(yawTorque(0 / 0, Iy, C)) and yawTorque(0 / 0, Iy, C).Magnitude == 0, "NaN yaw rate -> zero torque")
check(finiteVec(yawTorque(math.huge, Iy, C)), "infinite yaw rate -> finite torque")
check(finiteVec(yawTorque(0.05, 0 / 0, C)) and yawTorque(0.05, 0 / 0, C).Magnitude == 0, "NaN inertia -> zero torque")

-- 6. Turn-induced drag ---------------------------------------------------------
local turnDrag = S.computeTurnDragAccel
check(turnDrag(0, 0, -10, C).Magnitude == 0, "neutral rudder -> zero turn drag")
check(turnDrag(-0.2, 0, 0, C).Magnitude == 0, "zero velocity -> zero turn drag")
local d1 = turnDrag(-0.2, 0, -10, C)
check(finiteVec(d1), "turn drag finite")
check(near(d1.X, 0, 1e-12) and d1.Y == 0, "turn drag has no lateral/Y component for pure forward motion")
check(d1.Z > 0, "turn drag opposes water-relative velocity")
check(near(d1.Magnitude, 0.2 * C.RudderDragRatio, 1e-6), "turn drag magnitude = |side accel| * RudderDragRatio")
local d2 = turnDrag(-0.4, 0, -10, C)
check(near(d2.Magnitude, 2 * d1.Magnitude, 1e-6), "turn drag linear in |rudder side accel|")
local dDiag = turnDrag(-0.2, 6, 8, C)
check(near(dDiag.Magnitude, 0.2 * C.RudderDragRatio, 1e-6), "turn drag magnitude speed-independent")
check(near(dDiag.X, -0.6 * dDiag.Magnitude, 1e-6) and near(dDiag.Z, -0.8 * dDiag.Magnitude, 1e-6), "turn drag direction opposite velocity vector")
local dBound = turnDrag(1e9, 0, -10, C)
check(dBound.Magnitude <= C.RudderMaxAccel * C.RudderDragRatio + 1e-5, "turn drag bounded by RudderMaxAccel*RudderDragRatio")
check(near(dBound.Magnitude, C.RudderMaxAccel * C.RudderDragRatio, 1e-5), "huge side accel clamps to bound")
check(turnDrag(0 / 0, 0, -10, C).Magnitude == 0, "NaN side accel -> zero turn drag")
check(turnDrag(-0.2, 0 / 0, 0, C).Magnitude == 0, "NaN velocity -> zero turn drag")
check(finiteVec(turnDrag(-0.2, math.huge, 0, C)), "infinite velocity -> finite turn drag")
-- Released helm produces no turn drag.
check(turnDrag(rudderAccel(rudderIn(0, C), 10, C), 0, -10, C).Magnitude == 0, "released rudder -> zero turn drag")

-- 7. Yaw inertia + turn radius helpers -----------------------------------------
local inertia = S.computeYawInertia
local mass, sx, sz = 2200, 18, 56
local expectedI = mass * (sx * sx + sz * sz) / 12
check(near(inertia(mass, sx, sz), expectedI, 1e-6), "yaw inertia matches box estimate")
check(near(inertia(mass * 2, sx, sz), expectedI * 2, 1e-6), "yaw inertia scales with mass")
check(near(inertia(mass, sx * 2, sz), mass * (4 * sx * sx + sz * sz) / 12, 1e-6), "yaw inertia uses sizeX squared")
check(inertia(mass, 0, sz) == mass, "zero dimension falls back to scalar mass")
check(inertia(mass, 0 / 0, sz) == mass, "NaN dimension falls back to scalar mass")
check(inertia(0, sx, sz) == 0 and inertia(-5, sx, sz) == 0, "invalid mass -> zero inertia")
check(finite(inertia(0 / 0, sx, sz)) and inertia(0 / 0, sx, sz) == 0, "NaN mass -> zero inertia")
check(finite(inertia(math.huge, sx, sz)), "infinite mass -> finite inertia")

local turnRadius = S.computeTurnRadius
check(near(turnRadius(20, 0.1), 200, 1e-9), "turn radius R = |V|/|r|")
check(near(turnRadius(20, -0.1), 200, 1e-9), "turn radius sign-independent")
check(near(turnRadius(-20, 0.1), 200, 1e-9), "turn radius speed magnitude")
check(near(turnRadius(10, 0.2), 50, 1e-9), "turn radius doubles when yaw halves at same speed")
check(turnRadius(20, 0) == S.TurnRadiusSentinel, "zero yaw rate -> safe sentinel")
check(turnRadius(20, 1e-6) == S.TurnRadiusSentinel, "near-zero yaw rate -> safe sentinel")
check(turnRadius(0, 0.1) == 0, "zero speed with yaw -> zero radius")
check(turnRadius(1e9, 0.001) == S.TurnRadiusSentinel, "huge radius clamped to safe sentinel")
check(turnRadius(math.huge, 0.1) == S.TurnRadiusSentinel, "infinite speed -> sentinel")
check(turnRadius(20, 0 / 0) == S.TurnRadiusSentinel, "NaN yaw -> sentinel")
check(turnRadius(0 / 0, 0.1) == S.TurnRadiusSentinel, "NaN speed -> sentinel")
check(finite(turnRadius(20, 0.1)) and finite(turnRadius(20, 0)), "turn radius finite")

-- 8. No NaN / inf sweep across all maneuvering helpers --------------------------
local badValues = { 0 / 0, math.huge, -math.huge }
local allFinite = true
for _, bad in ipairs(badValues) do
	if not finite(S.computeRudderInput(bad, C)) then allFinite = false end
	if not finite(S.computeRudderCommandDeg(bad, C)) then allFinite = false end
	if not finite(S.computeRudderResponse(bad, 1, 1 / 60, C)) then allFinite = false end
	if not finite(S.computeRudderAccel(bad, 10, C)) then allFinite = false end
	if not finite(S.computeRudderAccel(1, bad, C)) then allFinite = false end
	if not finite(S.computeYawAssist(bad, 0, legacy)) then allFinite = false end
	if not finite(S.computeYawDampingAccel(bad, C)) then allFinite = false end
	if not finiteVec(S.computeYawDampingTorque(bad, Iy, C)) then allFinite = false end
	if not finiteVec(S.computeTurnDragAccel(bad, 0, -10, C)) then allFinite = false end
	if not finiteVec(S.computeTurnDragAccel(-0.2, bad, -10, C)) then allFinite = false end
	if not finiteVec(S.computeTurnDragAccel(-0.2, 0, bad, C)) then allFinite = false end
	if not finite(S.computeYawInertia(bad, sx, sz)) then allFinite = false end
	if not finite(S.computeYawInertia(mass, bad, sz)) then allFinite = false end
	if not finite(S.computeTurnRadius(bad, 0.1)) then allFinite = false end
	if not finite(S.computeTurnRadius(20, bad)) then allFinite = false end
end
check(allFinite, "all maneuvering helpers return finite values for NaN/inf inputs")

local sweepFinite = true
for _, r in ipairs({ -3, -1, -0.5, -0.16, 0, 0.16, 0.5, 1, 3 }) do
	for _, u in ipairs({ -40, -8, 0, 5, 10, 20, 32, 40 }) do
		for _, helm in ipairs({ -1, -0.06, 0, 0.06, 0.5, 1 }) do
			local eff = S.computeRudderInput(helm, C)
			local ra = S.computeRudderAccel(eff, u, C)
			local da = S.computeYawDampingAccel(r, C)
			local dtq = S.computeYawDampingTorque(r, Iy, C)
			local td = S.computeTurnDragAccel(ra, 0, -u, C)
			local tr = S.computeTurnRadius(math.abs(u), r)
			if not (finite(eff) and finite(ra) and finite(da) and finiteVec(dtq) and finiteVec(td) and finite(tr)) then
				sweepFinite = false
			end
			if math.abs(ra) > C.RudderMaxAccel + 1e-9 then
				sweepFinite = false
			end
			if td.Magnitude > C.RudderMaxAccel * C.RudderDragRatio + 1e-9 then
				sweepFinite = false
			end
		end
	end
end
check(sweepFinite, "maneuvering sweep finite, rudder/drag bounded")

-- 9. Public coordinator step surface --------------------------------------------
check(type(S.step) == "function", "controller exposes public step(dt, context)")
check(type(S.computeRudderInput) == "function" and type(S.computeYawDampingAccel) == "function", "new pure helpers exported")

print(string.format("test_ship_maneuvering: %d passed, %d failed", passed, failed))
if failed > 0 then
	error(string.format("%d ship maneuvering checks failed", failed))
end
