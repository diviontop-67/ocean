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
check(controlsCfg.AuxMotorEnabled == false, "Controls.AuxMotorEnabled false (sailing brigantine has no hidden motor)")
check(controlsCfg.MaxAuxMotorAccel == 2.4, "Controls.MaxAuxMotorAccel 2.4")
check(controlsCfg.MaxForwardSpeed == 32 and controlsCfg.MaxReverseSpeed == 8, "Controls forward/reverse speed caps 32/8")
check(controlsCfg.LowSpeedYawAssist == 0.0, "Controls.LowSpeedYawAssist disabled (0.0)")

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

-- Imported WoodenShip_A metadata: ProbePlaneY=-8.6, Waterline=-5.4, Draft=3.2.
-- Ballast must sit on the deeper imported hull bottom, not fixed -5.0 above waterline.
local importedDims = {
	Length = 56,
	Beam = 19.615,
	Height = 37.78,
	ProbePlaneY = -8.6,
	WaterlineLocalY = -5.4,
	TargetDraft = 3.2,
	TargetProbeDepth = 3.2,
	HullBottomY = -37.78 * 0.25,
}
local importedBallast = ShipAssemblySetup.computeBallast(importedDims)
local importedBallastTop = importedBallast.localPosition.Y + importedBallast.size.Y * 0.5
check(importedBallast.localPosition.Y < importedDims.WaterlineLocalY, "imported ballast center below WoodenShip_A waterline -5.4")
check(importedBallast.localPosition.Y < -8.6, "imported ballast center below WoodenShip_A probe plane -8.6")
check(importedBallastTop < importedDims.WaterlineLocalY, "imported ballast fully below waterline -5.4")
check(near(importedBallast.localPosition.Y - importedBallast.size.Y * 0.5, importedDims.HullBottomY, 1e-4), "imported ballast sits flush with resolved hull bottom")
local importedNoBottom = ShipAssemblySetup.computeBallast({
	Length = 56, Beam = 19.615, Height = 37.78,
	ProbePlaneY = -8.6, WaterlineLocalY = -5.4, TargetDraft = 3.2,
})
check(importedNoBottom.localPosition.Y < -8.6 and near(importedNoBottom.localPosition.Y, importedBallast.localPosition.Y, 1e-6), "imported ballast derives bottom from Height when HullBottomY omitted")
local explicitBottomY = ShipAssemblySetup.resolveBallastLocalY({ HullBottomY = -10.0, ProbePlaneY = -8.6, WaterlineLocalY = -5.4 }, 1.5)
check(near(explicitBottomY, -10.0 + 0.75, 1e-9), "explicit HullBottomY drives ballast local Y")
local shallowWL = ShipAssemblySetup.resolveBallastLocalY({ HullBottomY = -4.0, ProbePlaneY = -3.0, WaterlineLocalY = -2.0 }, 1.5)
check(shallowWL + 0.75 <= -2.0, "ballast top clamped below waterline")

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
-- Yaw (angular velocity around the vessel's local up) must not be damped by the upright lock.
local torquePureYaw = ShipSailingController.computeStabilityTorque(upUpright, Vector3.new(0, 12, 0), mass, stability)
check(finiteVec(torquePureYaw) and torquePureYaw.Magnitude < 1e-6, "pure local-up yaw produces no stability damping torque")
local upHeel30 = Vector3.new(math.sin(math.rad(30)), math.cos(math.rad(30)), 0)
local torqueYawHeeled = ShipSailingController.computeStabilityTorque(upHeel30, upHeel30.Unit * 12, mass, stability)
local expectedRestoring = ShipSailingController.computeStabilityTorque(upHeel30, Vector3.zero, mass, stability)
check(near((torqueYawHeeled - expectedRestoring).Magnitude, 0, 0.05), "yaw component on heeled vessel also excluded from damping")
local torqueRollDamping = ShipSailingController.computeStabilityTorque(upUpright, Vector3.new(2, 0, 0), mass, stability)
check(finiteVec(torqueRollDamping) and torqueRollDamping.X < -1e-3, "roll angular velocity still receives damping torque")

local upCapsized = Vector3.new(0.1, -0.95, 0.1)
local torqueCapsized, capsizedFlag = ShipSailingController.computeStabilityTorque(upCapsized, Vector3.new(0, 0, 0), mass, stability)
check(capsizedFlag == true, "upside-down flagged capsized")
check(finiteVec(torqueCapsized), "capsize torque finite")
local maxCapsize = math.max(stability.MaxTorqueAccel, stability.CapsizeRecoveryAccel) * mass
check(torqueCapsized.Magnitude <= maxCapsize + 1e-6, "capsize torque capped")
local torqueInverted = ShipSailingController.computeStabilityTorque(Vector3.new(0, -1, 0), Vector3.new(0, 0, 0), mass, stability)
check(finiteVec(torqueInverted), "fully inverted torque finite")
check(torqueInverted.Magnitude > 0.2 * maxCapsize, "fully inverted torque is nonzero recovery (got " .. tostring(torqueInverted.Magnitude) .. ")")
local fwdAxis = Vector3.new(0, 0, -1)
local rightAxis = Vector3.new(1, 0, 0)
local torqueInvAxes, invAxesFlag = ShipSailingController.computeStabilityTorque(
	Vector3.new(0, -1, 0), Vector3.new(0, 0, 0), mass, stability, nil, fwdAxis, rightAxis
)
check(invAxesFlag == true and finiteVec(torqueInvAxes), "fully inverted with ship axes finite/capsized")
check(torqueInvAxes.Magnitude > 0.2 * maxCapsize, "fully inverted with ship axes has recovery magnitude")
check(torqueInvAxes:Dot(fwdAxis) > 0, "fully inverted recovery rolls about safe ship forward axis")
check(torqueCapsized:Cross(upCapsized).Y > 0, "capsized righting torque drives up toward +Y")
-- 60 deg heel stays in the non-capsize torque cap
local upHeel = Vector3.new(math.sin(math.rad(60)), math.cos(math.rad(60)), 0)
local torqueHeel, heelCapsized = ShipSailingController.computeStabilityTorque(upHeel, Vector3.new(0, 0, 0), mass, stability)
check(not heelCapsized and torqueHeel.Magnitude <= maxNonCapsize + 1e-6, "60deg heel within normal cap")

-- Optional separate roll/pitch righting + damping gains, with scalar fallback.
local axisStability = {
	RightingAccel = 6.0,
	AngularDampingAccel = 5.0,
	RollRightingAccel = 8.0,
	PitchRightingAccel = 3.0,
	RollAngularDamping = 8.0,
	PitchAngularDamping = 3.0,
	MaxTorqueAccel = 40.0,
	CapsizeThresholdDeg = 105,
	CapsizeExitDeg = 45,
	CapsizeRecoveryAccel = 50.0,
}
local sin20 = math.sin(math.rad(20))
local upRoll20 = Vector3.new(sin20, math.cos(math.rad(20)), 0)
local torqueRollGain = ShipSailingController.computeStabilityTorque(upRoll20, Vector3.zero, mass, axisStability, nil, fwdAxis, rightAxis)
check(near(torqueRollGain.Magnitude, 8.0 * mass * sin20, 1e-3), "roll righting uses RollRightingAccel")
check(torqueRollGain.Z > 0, "roll righting direction preserved")
local upPitch20 = Vector3.new(0, math.cos(math.rad(20)), sin20)
local torquePitchGain = ShipSailingController.computeStabilityTorque(upPitch20, Vector3.zero, mass, axisStability, nil, fwdAxis, rightAxis)
check(near(torquePitchGain.Magnitude, 3.0 * mass * sin20, 1e-3), "pitch righting uses PitchRightingAccel")
check(torquePitchGain.X < 0, "pitch righting direction preserved")
local torqueRollDamp = ShipSailingController.computeStabilityTorque(upUpright, Vector3.new(0, 0, 2), mass, axisStability, nil, fwdAxis, rightAxis)
check(near(torqueRollDamp.Z, -16.0 * mass, 1e-3), "roll damping uses RollAngularDamping")
local torquePitchDamp = ShipSailingController.computeStabilityTorque(upUpright, Vector3.new(2, 0, 0), mass, axisStability, nil, fwdAxis, rightAxis)
check(near(torquePitchDamp.X, -6.0 * mass, 1e-3), "pitch damping uses PitchAngularDamping")
local scalarOnlyStability = {
	RightingAccel = 6.0,
	AngularDampingAccel = 5.0,
	MaxTorqueAccel = 40.0,
	CapsizeThresholdDeg = 105,
	CapsizeExitDeg = 45,
	CapsizeRecoveryAccel = 50.0,
}
local torqueScalarFallback = ShipSailingController.computeStabilityTorque(upRoll20, Vector3.zero, mass, scalarOnlyStability, nil, fwdAxis, rightAxis)
check(near(torqueScalarFallback.Magnitude, 6.0 * mass * sin20, 1e-3), "missing per-axis gains fall back to scalar RightingAccel")
local torqueScalarDamp = ShipSailingController.computeStabilityTorque(upUpright, Vector3.new(2, 0, 0), mass, scalarOnlyStability, nil, fwdAxis, rightAxis)
check(near(torqueScalarDamp.X, -10.0 * mass, 1e-3), "missing per-axis damping falls back to scalar AngularDampingAccel")
local seakeeping = ShipConfig.SeakeepingTest
check(type(seakeeping) == "table", "ShipConfig.SeakeepingTest trial block exists")
check(seakeeping.RangeMin == 3.0 and seakeeping.RangeMax == 8.0, "SeakeepingTest range is 3..8")
for _, key in ipairs({ "RollRightingAccel", "PitchRightingAccel", "RollAngularDamping", "PitchAngularDamping" }) do
	local v = seakeeping[key]
	check(type(v) == "number" and v >= seakeeping.RangeMin and v <= seakeeping.RangeMax, "SeakeepingTest " .. key .. " within 3..8")
end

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

-- SailArea / AirDensity / hull mass are live force terms (q = 0.5*rho*V^2).
local function withControls(over)
	local out = {}
	for k, v in pairs(controls) do out[k] = v end
	for k, v in pairs(over or {}) do out[k] = v end
	return out
end
local doubleArea = withControls({ SailArea = controls.SailArea * 2 })
local halfArea = withControls({ SailArea = controls.SailArea * 0.5 })
local zeroAir = withControls({ AirDensity = 0 })
local driveDoubleArea = ShipSailingController.computeSailAccel(-22, 0, 0, 0, 0, 0, forward, right, trimScale, doubleArea, 0)
local driveHalfArea = ShipSailingController.computeSailAccel(-22, 0, 0, 0, 0, 0, forward, right, trimScale, halfArea, 0)
local driveZeroAir = ShipSailingController.computeSailAccel(-22, 0, 0, 0, 0, 0, forward, right, trimScale, zeroAir, 0)
local driveHeavy = ShipSailingController.computeSailAccel(-22, 0, 0, 0, 0, 0, forward, right, trimScale, controls, 0, controls.SailReferenceMass * 2)
check(near(driveDoubleArea, beamDrive * 2, 1e-6), "doubling SailArea doubles sail drive")
check(near(driveHalfArea, beamDrive * 0.5, 1e-6), "halving SailArea halves sail drive")
check(driveZeroAir == 0, "zero AirDensity -> zero sail drive")
check(near(driveHeavy, beamDrive * 0.5, 1e-6), "hull mass scales sail accel inversely")
local driveStorm = ShipSailingController.computeSailAccel(-200, 0, 0, 0, 0, 0, forward, right, 1.0, controls, 0)
check(driveStorm <= controls.SailMaxAccel + 1e-6, "storm wind capped at SailMaxAccel")
check(driveStorm > 0 and driveStorm == driveStorm and driveStorm ~= math.huge, "storm wind cap finite positive")

-- Furl / reef reaches exactly zero drive and lateral force.
local furledDrive, furledLat = ShipSailingController.computeSailAccel(-22, 0, 0, 0, 0, 0, forward, right, 0, controls, 0)
check(furledDrive == 0 and furledLat == 0, "furled trim scale 0 -> zero sail drive and lateral")
local reefedScale = ShipSailingController.computeSailTrimScale(0.35, 1.0, controls)
check(reefedScale == 0, "ReefLevel 1 -> zero trim scale")
local reefedDrive = ShipSailingController.computeSailAccel(-22, 0, 0, 0, 0, 0, forward, right, reefedScale, controls, 0)
check(reefedDrive == 0, "fully reefed sails -> zero drive")
local easedScale = ShipSailingController.computeSailTrimScale(0, 0, controls)
check(easedScale == 0, "fully eased trim (norm 0) -> zero drive")
local defaultScale = ShipSailingController.computeSailTrimScale(controls.SailDefaultTrim, 0, controls)
check(near(defaultScale, trimScale, 1e-9), "controller default trim scale matches config trim formula")
local halfReefScale = ShipSailingController.computeSailTrimScale(controls.SailDefaultTrim, 0.5, controls)
check(near(halfReefScale, defaultScale * 0.5, 1e-9), "half reef halves trim scale")
check(ShipConfig.sailTrimToScale(-1) == 0, "sailTrimToScale(-1) fully furled -> 0")
check(ShipConfig.sailTrimToScale(1, 1) == 0, "sailTrimToScale full reef -> 0")
check(near(ShipConfig.sailTrimToScale(1, 0), 1, 1e-9), "sailTrimToScale full trim -> 1")
check(near(ShipConfig.sailTrimToScale(1, 0.5), 0.5, 1e-9), "sailTrimToScale half reef -> 0.5")
check(ShipConfig.sailTrimToScale(-1, 0.5) == 0, "sailTrimToScale negative trim furled -> 0")

-- Heading polar: wind ahead gives little drive; beam and quartering drive well.
local quarterDrive, quarterLat = ShipSailingController.computeSailAccel(-15.5, 0, -15.5, 0, 0, 0, forward, right, trimScale, controls, 0)
check(headDrive > 0 and headDrive < 0.25 * beamDrive, "headwind drive small vs beam")
check(headDrive < 0.35, "headwind drive under 0.35 studs/s^2 at 22 wind")
check(beamDrive > headDrive * 3, "beam reach drives much stronger than headwind")
check(quarterDrive > 1.5, "quartering wind drives meaningfully (got " .. tostring(quarterDrive) .. ")")
check(quarterDrive > headDrive * 3, "quartering wind drives much stronger than headwind")
check(quarterDrive <= controls.SailMaxAccel and quarterLat == quarterLat and quarterLat ~= math.huge, "quartering drive capped and lateral finite")
check(followDrive > 1.5 and followDrive > headDrive * 3, "following wind still strong")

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

-- Ownership controller reads ShipConfig.Ownership (no hard-coded drift).
local ownershipController = ShipOwnershipController.new({ root = nil }, { config = ShipConfig })
check(ownershipController.limits.maxAngularSpeed == ShipConfig.Ownership.MaxAngularSpeed, "ownership maxAngularSpeed uses ShipConfig.Ownership")
check(ShipConfig.Ownership.MaxAngularSpeed == 3.4, "Ownership.MaxAngularSpeed tuned 3.4")
check(ownershipController.limits.flagsBeforeRecovery == ShipConfig.Ownership.FlagsBeforeRecovery, "ownership flagsBeforeRecovery uses ShipConfig.Ownership")
check(ShipConfig.Ownership.FlagsBeforeRecovery == 4, "Ownership.FlagsBeforeRecovery tuned 4")

-- Zero wind is preserved; SailDefaultWind only applies when no source exists.
local windHelper = setmetatable({ controls = controls }, ShipSailingController)
local zeroGlobalWind = windHelper:_resolveWind({ GlobalWind = Vector3.zero, GetAttribute = function() return nil end })
check(zeroGlobalWind.Magnitude == 0, "existing zero Workspace.GlobalWind is preserved (not replaced by default)")
local absentWind = windHelper:_resolveWind({ GetAttribute = function() return nil end })
check(near(absentWind.X, 22, 1e-9) and near(absentWind.Z, -10, 1e-9), "absent GlobalWind falls back to SailDefaultWind")
local zeroAttrWind = windHelper:_resolveWind({ GetAttribute = function(_, k) if k == "GlobalWind" then return Vector3.zero end return nil end })
check(zeroAttrWind.Magnitude == 0, "zero GlobalWind attribute is preserved")
local getWindZero = setmetatable({ getWind = function() return Vector3.zero end, controls = controls }, ShipSailingController)
check(getWindZero:_resolveWind({ GlobalWind = Vector3.new(20, 0, 0), GetAttribute = function() return nil end }).Magnitude == 0, "getWind returning zero is preserved")
local getWindCalled = 0
local getWindLive = setmetatable({
	getWind = function()
		getWindCalled += 1
		return Vector3.new(5, 0, -5)
	end,
	controls = controls,
}, ShipSailingController)
local liveWind = getWindLive:_resolveWind({ GlobalWind = Vector3.zero, GetAttribute = function() return nil end })
check(getWindCalled == 1 and near(liveWind.X, 5, 1e-9) and near(liveWind.Z, -5, 1e-9), "getWind vector takes precedence")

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
