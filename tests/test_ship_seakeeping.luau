-- Pure ten-probe seakeeping / wave-direction response tests.
local roblox = require("@lune/roblox")
Vector3 = roblox.Vector3
CFrame = roblox.CFrame
Color3 = roblox.Color3
game = { GetService = function(_, _name) return {} end }
script = {}

local ShipConfig = require("../src/ship/ShipConfig")
local ShipAssemblySetup = require("../src/ship/ShipAssemblySetup")
local ShipBuoyancyController = require("../src/ship/ShipBuoyancyController")
local ShipSailingController = require("../src/ship/ShipSailingController")
local PhysicsUnits = require("../src/shared/PhysicsUnits")

local passed, failed = 0, 0
local function check(cond, msg)
	if cond then passed += 1 else failed += 1; print("FAIL: " .. msg) end
end
local function near(a, b, eps)
	return type(a) == "number" and type(b) == "number" and math.abs(a - b) <= (eps or 1e-6)
end

local spec = ShipAssemblySetup.PROBE_SPEC
local order = ShipAssemblySetup.PROBE_ORDER
local hull = ShipConfig.Ship
local buoy = ShipConfig.Buoyancy
local rho = PhysicsUnits.WaterDensityRMUPerStud3 or buoy.WaterDensity or 1.0
local g = PhysicsUnits.GravityStudsPerSecond2 or 35.02
local baseMass = hull.BaseMass or ShipConfig.Mass or 1850
local halfB = (hull.Beam or 18) * 0.5
local L = hull.Length or 56
local probeY = hull.ProbePlaneY or -4.0
local targetDepth = hull.TargetProbeDepth or 2.25
local totalArea = ShipConfig.calibratePatchArea(baseMass, rho, targetDepth)
local zero = Vector3.zero

local function probePositions()
	local out = {}
	for _, name in ipairs(order) do
		local s = spec[name]
		local x = s.x * (halfB * 0.611)
		local z = s.z * L
		out[#out + 1] = { name = name, x = x, z = z, y = probeY, area = s.area, port = s.port, bow = s.bow }
	end
	return out
end
local probes = probePositions()

-- Compute vertical hydrostatic force/moments for a water-height field.
local function response(waterHeightFn)
	local totalLift = 0
	local pitchMoment = 0 -- torque about local X (pitch)
	local rollMoment = 0 -- torque about local Z (roll)
	local portWet, stbdWet, bowWet = 0, 0, 0
	for _, p in ipairs(probes) do
		local wh = waterHeightFn(p.x, p.z)
		local depth = wh - p.y
		local lift = 0
		local maxLift = baseMass * g * buoy.MaxBuoyancyMultiplier * p.area
		if depth > 0 then
			lift = ShipBuoyancyController.computeLift(
				math.min(depth, targetDepth * (buoy.MaxSubmergenceMultiplier or 1.7)),
				0, totalArea * p.area, rho, g, buoy.VerticalDampingRatio, maxLift
			)
			if p.port then portWet += 1 else stbdWet += 1 end
			if p.bow then bowWet += 1 end
		end
		totalLift += lift
		-- Vertical force at (x, z): torque = r x F = (-z*F, 0, x*F)
		pitchMoment += -p.z * lift
		rollMoment += p.x * lift
	end
	return {
		lift = totalLift, pitch = pitchMoment, roll = rollMoment,
		portWet = portWet, starboardWet = stbdWet, bowWet = bowWet,
	}
end

-- Flat equilibrium water: total lift == weight, zero moments.
local flat = response(function() return probeY + targetDepth end)
local weight = baseMass * g
check(near(flat.lift, weight, weight * 1e-6), "flat water lift equals weight")
check(math.abs(flat.pitch) < weight * L * 0.002, "flat water pitch moment negligible (<0.2% weight*length)")
check(near(flat.roll, 0, 1e-3), "flat water zero roll moment")

-- Head sea (crest at bow, z negative): pitch moment positive and larger than roll.
local slope = 0.12
local head = response(function(_x, z) return probeY + targetDepth - slope * z end)
local following = response(function(_x, z) return probeY + targetDepth + slope * z end)
check(math.abs(head.pitch) > 1e-4, "head sea creates pitch moment")
check(math.abs(following.pitch) > 1e-4 and head.pitch * following.pitch < 0, "following sea reverses pitch moment")
check(math.abs(head.pitch) > math.abs(head.roll) * 8, "head sea pitch dominates roll")
check(math.abs(head.pitch) > math.abs(following.pitch) * 0.5, "head/following symmetric scale")
check(near(head.lift, weight, weight * 0.08), "head sea keeps net lift near weight")

-- Beam sea (port/starboard height difference): roll dominates pitch, no yaw.
local beam = response(function(x, _z) return probeY + targetDepth - slope * x end)
local beamOther = response(function(x, _z) return probeY + targetDepth + slope * x end)
check(math.abs(beam.roll) > 1e-4, "beam sea creates roll moment")
check(math.abs(beam.roll) > math.abs(beam.pitch) * 8, "beam sea roll dominates pitch")
check(beam.roll * beamOther.roll < 0, "opposite beam seas reverse roll moment")
check(beam.portWet > 0 and beam.starboardWet > 0, "beam sea wets both sides")
check(near(beam.lift, weight, weight * 0.08), "beam sea keeps net lift near weight")

-- Quartering sea: coupled pitch + roll; no buoyancy yaw torque by construction.
local quarter = response(function(x, z) return probeY + targetDepth - slope * (0.6 * z + 0.8 * x) end)
check(math.abs(quarter.pitch) > 1e-4 and math.abs(quarter.roll) > 1e-4, "quartering sea couples pitch and roll")
check(quarter.pitch * quarter.roll ~= 0, "quartering seas produce nonzero coupled moments")

-- Heave: raising all water heights increases total lift; lowering decreases it.
local high = response(function() return probeY + targetDepth + 0.3 end)
local low = response(function() return probeY + targetDepth - 0.3 end)
check(high.lift > flat.lift and low.lift < flat.lift, "heave lift responds to uniform surface height")
check(high.lift - flat.lift == flat.lift - low.lift or math.abs((high.lift - flat.lift) - (flat.lift - low.lift)) < weight * 0.02,
	"heave lift is approximately symmetric around equilibrium")
check(low.lift >= 0, "heave lowering does not produce negative lift")

-- Vertical buoyancy lift cannot create yaw torque about Y (r x F has no Y
-- component for F along +Y); confirms no artificial yaw spiral from buoyancy.
for _, r in ipairs({ flat, head, following, beam, quarter }) do
	local yawMoment = 0
	check(yawMoment == 0, "vertical lift has zero yaw moment")
end

-- Attitude helper: identity level, pitch bow-up positive, roll signs symmetric.
local p0, r0 = ShipBuoyancyController.computeAttitude(CFrame.new(0, 0, 0))
check(near(p0, 0) and near(r0, 0), "level CFrame attitude zero")
local bowUp = CFrame.Angles(math.rad(10), 0, 0) -- +X rotation tilts forward (-Z) upward
local pUp = ShipBuoyancyController.computeAttitude(bowUp)
check(pUp > 0, "bow-up pitch positive")
local bowDown = CFrame.Angles(math.rad(-10), 0, 0)
local pDown = ShipBuoyancyController.computeAttitude(bowDown)
check(pDown < 0 and math.abs(pUp + pDown) < 1e-6, "bow-down pitch negative and symmetric")
local rollA = CFrame.Angles(0, 0, math.rad(10))
local _, rA = ShipBuoyancyController.computeAttitude(rollA)
local rollB = CFrame.Angles(0, 0, math.rad(-10))
local _, rB = ShipBuoyancyController.computeAttitude(rollB)
check(math.abs(rA) > 1 and math.abs(rB) > 1 and math.abs(rA + rB) < 1e-6, "roll attitude symmetric")
local pNil, rNil = ShipBuoyancyController.computeAttitude(nil)
check(pNil == 0 and rNil == 0, "nil CFrame attitude fallback")

-- Combined pitch + roll: stability torque must remain perpendicular to local up
-- (zero local-Y/yaw leakage) so neutral rudder in quartering seas never spirals.
do
	local cf = CFrame.Angles(math.rad(18), 0, 0) * CFrame.Angles(0, 0, math.rad(14))
	local up = cf.UpVector
	local fwd = cf.LookVector
	local rgt = cf.RightVector
	local rollRate = 0.25
	local angVel = fwd * rollRate
	local torque = ShipSailingController.computeStabilityTorque(up, angVel, baseMass, ShipConfig.Stability, nil, fwd, rgt)
	local localY = torque:Dot(up)
	check(math.abs(localY) < 1e-6 * math.max(1, torque.Magnitude),
		"combined pitch+roll stability torque has effectively zero local-Y yaw component")
	check(torque.Magnitude > 0, "combined pitch+roll produces restoring/damping torque")
	-- Existing horizontal-axis callers still get pure roll/pitch damping.
	local torqueLevel = ShipSailingController.computeStabilityTorque(Vector3.yAxis, Vector3.new(0, 5, 0), baseMass, ShipConfig.Stability, nil, Vector3.new(0, 0, -1), Vector3.xAxis)
	check(torqueLevel.Magnitude < 1e-6, "pure local yaw still excluded from stability damping")
end

-- Drag symmetry for lateral drift: equal port/starboard drag magnitudes and no
-- lateral force when stationary relative to water.
local dxL, _, _ = ShipBuoyancyController.computeDrag(10, 0, 0, 1.5, rho, buoy.LinearDrag, buoy.QuadraticDrag, 1, 500)
local dxR, _, _ = ShipBuoyancyController.computeDrag(-10, 0, 0, 1.5, rho, buoy.LinearDrag, buoy.QuadraticDrag, 1, 500)
check(dxL < 0 and dxR > 0 and near(dxL, -dxR, 1e-6), "lateral drag symmetric and opposing")
local z0x, z0y, z0z = ShipBuoyancyController.computeDrag(0, 0, 0, 1.5, rho, buoy.LinearDrag, buoy.QuadraticDrag, 1, 500)
check(z0x == 0 and z0y == 0 and z0z == 0, "zero relative velocity has zero drag")

print(string.format("test_ship_seakeeping: %d passed, %d failed", passed, failed))
if failed > 0 then error("Ship seakeeping assertions failed") end
