-- Pure Lune validation for TEMPEST TIDE ship physics:
-- probe layout/area weights, buoyancy equilibrium + drag caps, stability torque,
-- sail polar signs, rudder/keel signs, intro drive, ownership validation flags.
-- Run: lune run tests/test_ship_physics.luau

local roblox = require("@lune/roblox")
Color3 = roblox.Color3
Vector3 = roblox.Vector3
CFrame = roblox.CFrame
game = { GetService = function(_, _name) return {} end }
script = {}

local ShipConfig = require("../src/ship/ShipConfig")
local ShipAssemblySetup = require("../src/ship/ShipAssemblySetup")
local ShipBuoyancyController = require("../src/ship/ShipBuoyancyController")
local ShipSailingController = require("../src/ship/ShipSailingController")
local ShipOwnershipController = require("../src/ship/ShipOwnershipController")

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
local function finiteVec(v)
	return v ~= nil and v.X == v.X and v.Y == v.Y and v.Z == v.Z
		and math.abs(v.X) < math.huge and math.abs(v.Y) < math.huge and math.abs(v.Z) < math.huge
end

-- 1. Probe layout / area weights -------------------------------------------------
local spec = ShipAssemblySetup.PROBE_SPEC
local order = ShipAssemblySetup.PROBE_ORDER
check(#order == 10, "10 probes in PROBE_ORDER")
local weightSum = 0
local bowCount = 0
local portCount = 0
local minDrag, maxDrag = math.huge, -math.huge
for _, name in ipairs(order) do
	local s = spec[name]
	check(s ~= nil, "probe spec exists: " .. name)
	if s ~= nil then
		weightSum += s.area
		minDrag = math.min(minDrag, s.drag)
		maxDrag = math.max(maxDrag, s.drag)
		if s.bow then bowCount += 1 end
		if s.port then portCount += 1 end
		check(s.port == (string.sub(name, -4) == "Port"), "port flag matches name: " .. name)
	end
end
check(near(weightSum, 1.0, 1e-9), "AreaWeight sum == 1.0 (got " .. tostring(weightSum) .. ")")
check(bowCount == 2, "exactly 2 bow probes")
check(portCount == 5, "5 port probes")
check(minDrag >= 1.2 and maxDrag <= 2.2, "DragArea within 1.2..2.2")

-- 1b. Waterline / probe plane independence ------------------------------------
local shipCfg = ShipConfig.Ship
local probePlaneY = shipCfg.ProbePlaneY
local targetProbeDepth = shipCfg.TargetProbeDepth
local waterlineLocalY = shipCfg.WaterlineLocalY
check(probePlaneY == -4.0, "ProbePlaneY explicit -4.0")
check(targetProbeDepth == 2.25, "TargetProbeDepth explicit 2.25")
check(waterlineLocalY == -1.75, "WaterlineLocalY explicit -1.75")
check(ShipConfig.Buoyancy.TargetProbeDepth == 2.25, "Buoyancy.TargetProbeDepth 2.25")
check(shipCfg.UseExplicitWaterlineMarker == true, "UseExplicitWaterlineMarker true")
check(shipCfg.WaterlineAttachmentName == "ShipWaterline", "WaterlineAttachmentName ShipWaterline")
check(near(probePlaneY + targetProbeDepth, -1.75, 1e-9), "nominal waterline = ProbePlaneY + TargetProbeDepth == -1.75")
check(not near(probePlaneY, -targetProbeDepth, 0.5), "probe plane is not derived from target depth")
check(near(ShipAssemblySetup.resolveProbePlaneY({ ProbePlaneY = -4.0 }, nil), -4.0, 1e-9), "probe plane from dims.ProbePlaneY")
check(near(ShipAssemblySetup.resolveProbePlaneY({ ProbePlaneY = -4.0 }, -5.25), -5.25, 1e-9), "probe plane marker overrides dims")
check(near(ShipAssemblySetup.resolveProbePlaneY({ ProbePlaneY = -4.0, TargetProbeDepth = 9 }, nil), -4.0, 1e-9), "probe plane ignores TargetProbeDepth")
check(near(ShipAssemblySetup.resolveWaterlineLocalY(-4.0, { WaterlineLocalY = -1.75 }, nil, 40), -1.75, 1e-9), "waterline from dims.WaterlineLocalY")
check(near(ShipAssemblySetup.resolveWaterlineLocalY(-5.25, {}, -1.75, 40), -1.75, 1e-9), "ShipWaterline attachment world->root local Y used")
check(near(ShipAssemblySetup.resolveWaterlineLocalY(-4.0, {}, nil, 40), -1.75, 1e-9), "measured hull waterline -1.75 at height 40")
check(near(ShipAssemblySetup.resolveTargetProbeDepth(-4.0, -1.75), 2.25, 1e-9), "target probe depth = waterlineY - probePlaneY")
local controlsCfg = ShipConfig.Controls
check(controlsCfg.AuxMotorEnabled == true, "Controls.AuxMotorEnabled true")
check(controlsCfg.MaxAuxMotorAccel == 2.4, "Controls.MaxAuxMotorAccel 2.4")
check(controlsCfg.MaxForwardSpeed == 32 and controlsCfg.MaxReverseSpeed == 8, "Controls forward/reverse speed caps 32/8")
check(controlsCfg.LowSpeedYawAssist == 0.6, "Controls.LowSpeedYawAssist 0.6")

-- 1c. Physical keel ballast (pure descriptor) --------------------------------
local ballast = ShipAssemblySetup.computeBallast({ Length = 56, Beam = 18 })
check(ballast.name == "PhysicalKeelBallast", "ballast named PhysicalKeelBallast")
check(ballast.massless == false, "physical keel ballast is massful")
check(ballast.density == 2.0, "ballast density 2.0")
check(near(ballast.size.X, 18 * 0.22, 1e-4), "ballast width ~beam*.22")
check(near(ballast.size.Y, 1.5, 1e-4), "ballast height 1.5")
check(near(ballast.size.Z, 56 * 0.48, 1e-4), "ballast length ~length*.48")
check(ballast.localPosition.Y < 0 and ballast.localPosition.Y < waterlineLocalY, "ballast below root and waterline")
check(ballast.localPosition.Y <= -4.0, "ballast near keel y~-5")
check(ballast.mass > 0 and ballast.mass < math.huge, "ballast mass finite positive")
local rootEstimateMass = 9.0 * 12.0 * 57.2 * 0.3
local ballastShare = ballast.mass / (ballast.mass + rootEstimateMass)
check(ballastShare > 0.05 and ballastShare < 0.30, "ballast is a meaningful but non-dominant mass share (got " .. tostring(ballastShare) .. ")")
check(ShipAssemblySetup.BALLAST_SPEC.Massless == false and ShipAssemblySetup.BALLAST_SPEC.Name == "PhysicalKeelBallast", "BALLAST_SPEC massful")

-- 2. Equilibrium math ------------------------------------------------------------
local rho = 1.0
local g = 35.02
local baseMass = 1850
local draft = targetProbeDepth
local totalArea = ShipConfig.calibratePatchArea(baseMass, rho, draft)
check(near(totalArea, baseMass / draft, 1e-9), "patch area = BaseMass / (rho * TargetProbeDepth)")
check(near(totalArea, 822.222222, 1e-3), "patch area for 1850 RMU @ 2.25 target probe depth")
check(near(ShipConfig.calibratePatchArea(baseMass, rho), totalArea, 1e-9), "calibratePatchArea defaults to TargetProbeDepth")
local totalLift = 0
local maxSub = ShipAssemblySetup.resolveMaxSubmergence(draft)
check(near(maxSub, draft * ShipConfig.Buoyancy.MaxSubmergenceMultiplier, 1e-9), "max submergence = TargetProbeDepth * MaxSubmergenceMultiplier")
check(maxSub > draft, "max submergence deeper than nominal target depth")
for _, name in ipairs(order) do
	local s = spec[name]
	local area = totalArea * s.area
	local probeMax = baseMass * g * ShipConfig.Buoyancy.MaxBuoyancyMultiplier * s.area
	local lift = ShipBuoyancyController.computeLift(draft, 0, area, rho, g, ShipConfig.Buoyancy.VerticalDampingRatio, probeMax)
	totalLift += lift
end
local weight = baseMass * g
check(near(totalLift, weight, weight * 1e-6), "static equilibrium: sum of probe lift at TargetProbeDepth == weight")
check(near(ShipConfig.calibratePatchArea(0, rho, draft), 0, 1e-9), "zero mass -> zero patch area")

-- 3. Buoyancy formula with mocked water ------------------------------------------
local singleArea = totalArea * 0.15
local maxLift = baseMass * g * ShipConfig.Buoyancy.MaxBuoyancyMultiplier * 0.15
-- depth == draft -> lift supports the probe's share of weight (zero velocity)
local liftRest = ShipBuoyancyController.computeLift(draft, 0, singleArea, rho, g, 0.78, maxLift)
local expectedShare = singleArea * draft * rho * g
check(near(liftRest, expectedShare, 1e-6), "probe lift at draft == rho*g*area*draft")
-- deeper than equilibrium -> more lift, clamped at per-probe max
local liftDeep = ShipBuoyancyController.computeLift(100, 0, singleArea, rho, g, 0.78, maxLift)
check(near(liftDeep, maxLift, 1e-6), "lift clamped to per-probe max")
-- above water -> no lift
check(ShipBuoyancyController.computeLift(-0.5, 0, singleArea, rho, g, 0.78, maxLift) == 0, "dry probe -> no lift")
-- downward velocity raises lift, upward velocity (rising) reduces it, never negative
local liftDown = ShipBuoyancyController.computeLift(draft, -4, singleArea, rho, g, 0.78, maxLift * 4)
local liftUp = ShipBuoyancyController.computeLift(draft, 4, singleArea, rho, g, 0.78, maxLift)
check(liftDown > liftRest, "descending probe gets extra damping lift")
check(liftUp < liftRest, "rising probe gets less lift")
check(ShipBuoyancyController.computeLift(0.01, 1000, singleArea, rho, g, 5.0, maxLift) >= 0, "lift never negative")
-- crew mass does not rescale patch area: draft rises with extra mass conceptually
local crewDraft = baseMass * 1.04 / totalArea
check(crewDraft > draft, "extra crew mass increases draft without changing area")

-- Drag: opposes velocity, magnitude capped, zero when dry/at rest
local vx, vy, vz = 20, 0, 0
local fx, fy, fz = ShipBuoyancyController.computeDrag(vx, vy, vz, 2.0, rho, 0.16, 0.010, 1.0, 1e9)
check(fx < 0 and near(fy, 0, 1e-9) and near(fz, 0, 1e-9), "drag opposes +X velocity")
local dragCap = 500
local cx, cy, cz = ShipBuoyancyController.computeDrag(500, -300, 200, 2.0, rho, 0.16, 0.010, 1.0, dragCap)
local cmag = math.sqrt(cx * cx + cy * cy + cz * cz)
check(near(cmag, dragCap, 1e-4), "drag magnitude capped at maxDrag")
check(cx < 0 and cy > 0 and cz < 0, "capped drag still opposes velocity")
local zx, zy, zz = ShipBuoyancyController.computeDrag(10, 0, 0, 2.0, rho, 0.16, 0.010, 0, dragCap)
check(zx == 0 and zy == 0 and zz == 0, "dry probe has zero drag")
local sx, sy, sz = ShipBuoyancyController.computeDrag(0, 0, 0, 2.0, rho, 0.16, 0.010, 1.0, dragCap)
check(sx == 0 and sy == 0 and sz == 0, "zero relative velocity -> zero drag")

-- Bow impact score
local bowCalm = ShipBuoyancyController.computeBowScore(0, 0, 0, 0.1)
local bowSlam = ShipBuoyancyController.computeBowScore(-8, 0.8, 0.6, 0.8)
check(bowCalm < ShipConfig.Buoyancy.BowImpactThreshold, "calm bow below impact threshold")
check(bowSlam > ShipConfig.Buoyancy.BowImpactThreshold, "bow slam triggers impact score")
check(bowSlam <= 2, "bow score clamped")
check(ShipBuoyancyController.computeBowScore(0 / 0, 0, 0, 0) == 0, "NaN bow inputs -> 0")

-- 4. Stability torque ------------------------------------------------------------
local stability = ShipConfig.Stability
local mass = baseMass
local upUpright = Vector3.new(0, 1, 0)
local torqueUpright = ShipSailingController.computeStabilityTorque(upUpright, Vector3.new(0, 0, 0), mass, stability)
check(finiteVec(torqueUpright) and torqueUpright.Magnitude < 1e-6, "upright rest -> zero torque")

local upTilted = Vector3.new(math.sin(math.rad(20)), math.cos(math.rad(20)), 0)
local torqueTilted = ShipSailingController.computeStabilityTorque(upTilted, Vector3.new(0, 0, 0), mass, stability)
check(finiteVec(torqueTilted), "tilted torque finite")
check(torqueTilted.Z > 0, "tilted to +X rights back around +Z")
local maxNonCapsize = stability.MaxTorqueAccel * mass
check(torqueTilted.Magnitude <= maxNonCapsize + 1e-6, "righting torque within MaxTorqueAccel cap")

local torqueSpinning = ShipSailingController.computeStabilityTorque(upTilted, Vector3.new(0, 50, 0), mass, stability)
check(finiteVec(torqueSpinning) and torqueSpinning.Magnitude <= maxNonCapsize + 1e-6, "angular damping torque capped")

local upCapsized = Vector3.new(0.1, -0.95, 0.1)
local torqueCapsized, capsizedFlag = ShipSailingController.computeStabilityTorque(upCapsized, Vector3.new(0, 0, 0), mass, stability)
check(capsizedFlag == true, "upside-down flagged capsized")
check(finiteVec(torqueCapsized), "capsize torque finite")
local maxCapsize = math.max(stability.MaxTorqueAccel, stability.CapsizeRecoveryAccel) * mass
check(torqueCapsized.Magnitude <= maxCapsize + 1e-6, "capsize torque capped")
local torqueInverted = ShipSailingController.computeStabilityTorque(Vector3.new(0, -1, 0), Vector3.new(0, 0, 0), mass, stability)
check(finiteVec(torqueInverted), "fully inverted torque finite")
-- 60 deg heel stays in the non-capsize torque cap
local upHeel = Vector3.new(math.sin(math.rad(60)), math.cos(math.rad(60)), 0)
local torqueHeel, heelCapsized = ShipSailingController.computeStabilityTorque(upHeel, Vector3.new(0, 0, 0), mass, stability)
check(not heelCapsized and torqueHeel.Magnitude <= maxNonCapsize + 1e-6, "60deg heel within normal cap")

-- 5. Sailing polar ---------------------------------------------------------------
local controls = ShipConfig.Controls
local forward = Vector3.new(0, 0, -1)
local right = Vector3.new(1, 0, 0)
local trimScale = controls.SailMinTrimScale + (1 - controls.SailMinTrimScale) * controls.SailDefaultTrim
check(near(trimScale, 0.22 + 0.78 * 0.35, 1e-9), "default trim scale")

local followDrive = ShipSailingController.computeSailAccel(0, 0, -22, 0, 0, 0, forward, right, trimScale, controls, 0)
local headDrive = ShipSailingController.computeSailAccel(0, 0, 22, 0, 0, 0, forward, right, trimScale, controls, 0)
local beamDrive, beamLat = ShipSailingController.computeSailAccel(-22, 0, 0, 0, 0, 0, forward, right, trimScale, controls, 0)
check(followDrive > headDrive * 3, "following wind drives much stronger than headwind")
check(headDrive > 0 and headDrive < 1, "headwind drive weak but positive")
check(followDrive > 1.5, "following wind drive meaningful (got " .. tostring(followDrive) .. ")")
check(beamDrive > 1.5 and beamDrive <= controls.SailMaxAccel, "beam reach drive tuned ~2-4 studs/s^2 (got " .. tostring(beamDrive) .. ")")
check(followDrive <= controls.SailMaxAccel, "drive capped by SailMaxAccel")
check(math.abs(beamLat) > 0.1, "beam wind produces lateral force")
check(followDrive == followDrive and beamDrive == beamDrive and beamLat == beamLat, "sail accel no NaN")

-- Speed governor
local govDrive = ShipSailingController.computeSailAccel(0, 0, -22, 0, 0, -40, forward, right, trimScale, controls, 40)
check(govDrive < followDrive, "speed governor bleeds drive above MaxForwardSpeed")
local govDriveAtMax = ShipSailingController.computeSailAccel(0, 0, -22, 0, 0, -(controls.MaxForwardSpeed + 5), forward, right, trimScale, controls, controls.MaxForwardSpeed + 5)
check(govDriveAtMax <= 0.001, "no positive drive above MaxForwardSpeed")
-- trim scaling
local lowTrim = ShipSailingController.computeSailAccel(-22, 0, 0, 0, 0, 0, forward, right, controls.SailMinTrimScale, controls, 0)
local highTrim = ShipSailingController.computeSailAccel(-22, 0, 0, 0, 0, 0, forward, right, 1.0, controls, 0)
check(highTrim > lowTrim, "fuller trim gives more drive")
-- calm wind => zero
local calmDrive, calmLat = ShipSailingController.computeSailAccel(0, 0, 0, 0, 0, 0, forward, right, trimScale, controls, 0)
check(calmDrive == 0 and calmLat == 0, "no wind -> no sail force")

-- 6. Keel / rudder signs ---------------------------------------------------------
check(ShipSailingController.computeKeelAccel(5, controls) < 0, "positive lateral speed -> port keel force")
check(ShipSailingController.computeKeelAccel(-5, controls) > 0, "negative lateral speed -> starboard keel force")
check(ShipSailingController.computeKeelAccel(0, controls) == 0, "zero lateral -> zero keel force")
check(math.abs(ShipSailingController.computeKeelAccel(500, controls)) <= controls.KeelMaxAccel + 1e-9, "keel force capped")

-- Positive rudder (+1 = starboard turn) pushes stern to port (negative along right).
check(ShipSailingController.computeRudderAccel(1, 10, controls) < 0, "starboard rudder at forward speed pushes stern to port")
check(ShipSailingController.computeRudderAccel(-1, 10, controls) > 0, "port rudder pushes stern to starboard")
check(ShipSailingController.computeRudderAccel(1, -10, controls) > 0, "rudder reverses when moving astern")
check(ShipSailingController.computeRudderAccel(1, 0, controls) == 0, "no forward speed -> no rudder force")
check(math.abs(ShipSailingController.computeRudderAccel(1, 500, controls)) <= controls.RudderMaxAccel + 1e-9, "rudder force capped")

-- 7. Intro drive -----------------------------------------------------------------
local gateLook = Vector3.new(0, 0, -1)
local introF = ShipSailingController.computeIntroForce(-420, 0, 0, 16.5, gateLook, -420, 0.55, 5.0, 2.6, 4.5, mass)
check(finiteVec(introF), "intro force finite")
check(introF.Z < 0, "intro drive pushes toward -Z gate")
check(near(introF.Y, 0, 1e-9), "intro drive never pushes vertically")
local introAccel = introF.Magnitude / mass
check(introAccel <= 4.5 + 1e-6, "intro accel capped")
local introOffCenter = ShipSailingController.computeIntroForce(-405, 0, -16.5, 16.5, gateLook, -420, 0.55, 5.0, 2.6, 4.5, mass)
check(introOffCenter.X < 0, "intro drive corrects back toward centerline X")

-- 8. Ownership validation flags --------------------------------------------------
local limits = {
	maxSpeed = controls.MaxForwardSpeed * 1.8 + 8,
	maxPosDeltaPerSec = 80,
	maxAngularSpeed = 4.0,
	teleportDelta = 26.0,
	teleportExplainMargin = 20.0,
	bounds = { minX = -3500, maxX = 3500, minZ = -3500, maxZ = 3500, minY = -80, maxY = 150 },
}
local function snap(over)
	local s = { speed = 20, posDeltaPerSec = 20, angularSpeed = 0.5, x = -420, y = 0, z = 300 }
	for k, v in pairs(over or {}) do s[k] = v end
	return s
end
check(ShipOwnershipController.evaluateFlags(snap(), limits) == nil, "normal cruise -> no flag")
check(ShipOwnershipController.evaluateFlags(snap({ speed = controls.MaxForwardSpeed, posDeltaPerSec = controls.MaxForwardSpeed }), limits) == nil, "max forward speed cruise -> no flag")
check(ShipOwnershipController.evaluateFlags(snap({ speed = 100 }), limits) == "speed", "overspeed flagged")
check(ShipOwnershipController.evaluateFlags(snap({ posDeltaPerSec = 200 }), limits) == "position", "teleport delta flagged")
check(ShipOwnershipController.evaluateFlags(snap({ speed = 0, posDeltaPerSec = 50 }), limits) == "position", "unexplained delta > 26 flagged")
check(ShipOwnershipController.evaluateFlags(snap({ angularSpeed = 5 }), limits) == "angular", "angular speed flagged")
check(ShipOwnershipController.evaluateFlags(snap({ x = 3600 }), limits) == "bounds_xz", "x bounds flagged")
check(ShipOwnershipController.evaluateFlags(snap({ z = -3600 }), limits) == "bounds_xz", "z bounds flagged")
check(ShipOwnershipController.evaluateFlags(snap({ y = -90 }), limits) == "bounds_y", "below world flagged")
check(ShipOwnershipController.evaluateFlags(snap({ y = 160 }), limits) == "bounds_y", "above sky flagged")
check(ShipOwnershipController.evaluateFlags(snap({ x = 0 / 0 }), limits) == "nonfinite", "NaN position flagged")
local compactLimits = table.clone(limits)
compactLimits.bounds = { minX = -950, maxX = 750, minZ = -650, maxZ = 950, minY = -40, maxY = 160 }
check(ShipOwnershipController.evaluateFlags(snap({ x = 760, z = 0 }), compactLimits) == "bounds_xz", "compact map east edge flagged")
check(ShipOwnershipController.evaluateFlags(snap({ x = -960, z = 0 }), compactLimits) == "bounds_xz", "compact map west edge flagged")
check(ShipOwnershipController.evaluateFlags(snap({ x = -420, z = -660 }), compactLimits) == "bounds_xz", "compact map south edge flagged")
check(ShipOwnershipController.evaluateFlags(snap({ x = -420, z = 300 }), compactLimits) == nil, "tunnel inside compact map bounds")
check(ShipOwnershipController.evaluateFlags(snap({ x = 150, z = 110 }), compactLimits) == nil, "Broken Fleet inside compact map bounds")

-- 9. Finite sanity sweep ---------------------------------------------------------
local allFinite = true
for _, d in ipairs({ -10, 0, 0.01, 3.5, 5.95, 50 }) do
	for _, vy in ipairs({ -50, 0, 50 }) do
		local l = ShipBuoyancyController.computeLift(d, vy, 80, rho, g, 0.78, maxLift)
		if l ~= l or l < 0 or l > maxLift + 1e-6 then allFinite = false end
	end
end
check(allFinite, "lift finite and clamped over sweep")

-- 10. Waterline independence / max submergence / no NaN-infinite ----------------
local altProbeY = -5.25
local altDepth = ShipAssemblySetup.resolveTargetProbeDepth(altProbeY, waterlineLocalY)
check(near(altDepth, 3.5, 1e-9), "probe plane marker shifts target depth with fixed waterline")
local altArea = ShipConfig.calibratePatchArea(baseMass, rho, altDepth)
check(altArea < totalArea, "deeper target depth needs smaller patch area")
check(near(altArea, baseMass / altDepth, 1e-9), "patch area follows target probe depth")

local maxSubLiftFinite = true
local maxSubLiftClamped = 0
for _, d in ipairs({ 0, targetProbeDepth, maxSub, maxSub * 3, 100 }) do
	for _, vy in ipairs({ -100, 0, 100 }) do
		local shareArea = totalArea * 0.15
		local shareMax = baseMass * g * ShipConfig.Buoyancy.MaxBuoyancyMultiplier * 0.15
		local lift = ShipBuoyancyController.computeLift(d, vy, shareArea, rho, g, ShipConfig.Buoyancy.VerticalDampingRatio, shareMax)
		if type(lift) ~= "number" or lift ~= lift or lift == math.huge or lift == -math.huge or lift < 0 or lift > shareMax + 1e-6 then
			maxSubLiftFinite = false
		end
	end
	local shareArea = totalArea * 0.15
	local shareMax = baseMass * g * ShipConfig.Buoyancy.MaxBuoyancyMultiplier * 0.15
	maxSubLiftClamped = ShipBuoyancyController.computeLift(maxSub, 0, shareArea, rho, g, ShipConfig.Buoyancy.VerticalDampingRatio, shareMax)
end
check(maxSubLiftFinite, "lift finite/in-range across max submergence sweep")
check(maxSubLiftClamped > 0 and maxSubLiftClamped == maxSubLiftClamped and maxSubLiftClamped < math.huge, "lift at max submergence finite positive")
check(near(ShipAssemblySetup.resolveMaxSubmergence(nil), 2.25 * ShipConfig.Buoyancy.MaxSubmergenceMultiplier, 1e-9), "max submergence default stable")
check(ShipAssemblySetup.resolveMaxSubmergence(0 / 0) == ShipConfig.Buoyancy.TargetProbeDepth * ShipConfig.Buoyancy.MaxSubmergenceMultiplier, "NaN target depth -> finite max submergence")
check(ShipAssemblySetup.resolveProbePlaneY(nil, 0 / 0) == -4.0, "NaN probe marker falls back to default -4.0")
check(near(ShipAssemblySetup.resolveTargetProbeDepth(-4.0, -1.75), targetProbeDepth, 1e-9), "target probe depth matches config")
local sanityOk = true
for _, v in ipairs({ targetProbeDepth, waterlineLocalY, probePlaneY, maxSub, ballast.mass, ballastShare, totalArea }) do
	if type(v) ~= "number" or v ~= v or math.abs(v) == math.huge then
		sanityOk = false
	end
end
check(sanityOk, "waterline constants/ballast/calibration all finite")

print(string.format("test_ship_physics: %d passed, %d failed", passed, failed))
if failed > 0 then
	error(string.format("%d ship physics checks failed", failed))
end
