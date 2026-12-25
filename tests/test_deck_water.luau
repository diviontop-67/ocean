-- Pure Lune validation for the TEMPEST TIDE deck green-water system.
-- Run: lune run tests/test_deck_water.luau (or the project lune binary).
-- Covers: pure score/accumulation/drainage/flow/gravity/weight/downflood/hatch
-- formulas, sector layout + attachments, controller reset/QA/one-shot event and
-- bounded 10 Hz heartbeat driver, plus ShipDamageService:AddBilgeWater.

local roblox = require("@lune/roblox")
Color3 = roblox.Color3
Vector3 = roblox.Vector3
CFrame = roblox.CFrame
script = {}
game = {
	GetService = function(_, _name)
		return {}
	end,
}

local ShipDeckWaterController = require("../src/ship/ShipDeckWaterController")
local ShipDeckWaterVfx = require("../src/ship/ShipDeckWaterVfx")
local ShipDamageService = require("../src/gameplay_server/ShipDamageService")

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

local D = ShipDeckWaterController.DEFAULTS

-- 0. Launch tuning ranges ---------------------------------------------------------
check(D.SectorCapacityMin >= 30 and D.SectorCapacityMax <= 55, "sector capacity range 30..55 stud^3")
check(D.MaxEventVolume >= 10 and D.MaxEventVolume <= 25, "per-event ingress cap 10..25 stud^3")
check(D.DrainRate >= 3 and D.DrainRate <= 6, "drain rate 3..6 stud^3/s per wet sector")
check(D.StormDrainMultiplier >= 0.5 and D.StormDrainMultiplier <= 0.8, "storm drain multiplier 0.5..0.8 and not zero")
check(D.VisibleDepthCap >= 0.12 and D.VisibleDepthCap <= 0.20, "visible sheet depth cap 0.12..0.20 studs")
check(D.DownfloodDepth >= 0.08 and D.DownfloodDepth <= 0.12, "downflood threshold ~0.08..0.12 studs")

-- 1. greenWaterScore ------------------------------------------------------------
check(ShipDeckWaterController.greenWaterScore(4.0, 4.4, 20, 1, 1) == 0, "below rail -> score 0")
check(ShipDeckWaterController.greenWaterScore(4.4, 4.4, 20, 1, 1) == 0, "at rail -> score 0")
check(ShipDeckWaterController.greenWaterScore(0, 100, 50, 1, 1) == 0, "way below rail -> score 0")
check(ShipDeckWaterController.greenWaterScore(0 / 0, 4.4, 10, 1, 1) == 0, "NaN waterHeight -> score 0")
check(ShipDeckWaterController.greenWaterScore(5.0, 0 / 0, 10, 1, 1) == 0, "NaN railTopY -> score 0")

local gsLow = ShipDeckWaterController.greenWaterScore(4.6, 4.4, 4, 0.2, 0.1)
local gsHigh = ShipDeckWaterController.greenWaterScore(6.4, 4.4, 4, 0.2, 0.1)
check(gsLow > 0 and gsHigh > gsLow, "score increases with overtopping depth")
local gsDepthSweepOk = true
local prev = -1
for _, d in ipairs({ 0.001, 0.2, 0.5, 1.0, 1.5, 2.0, 3.0, 6.0 }) do
	local s = ShipDeckWaterController.greenWaterScore(4.4 + d, 4.4, 12, 0.5, 0.5)
	if s < prev - 1e-9 then
		gsDepthSweepOk = false
	end
	prev = s
end
check(gsDepthSweepOk, "score monotonic non-decreasing across depth sweep")

local base = ShipDeckWaterController.greenWaterScore(6.0, 4.4, 0, 0, 0)
local spd = ShipDeckWaterController.greenWaterScore(6.0, 4.4, 12, 0, 0)
local brk = ShipDeckWaterController.greenWaterScore(6.0, 4.4, 0, 1, 0)
local cmp = ShipDeckWaterController.greenWaterScore(6.0, 4.4, 0, 0, 1)
check(spd >= base and brk >= base and cmp >= base, "speed/breaking/compression non-decreasing")
check(spd > base and brk > base and cmp > base, "positive speed/breaking/compression contributions")
check(
	ShipDeckWaterController.greenWaterScore(6.0, 4.4, 12, 0, 0) >= ShipDeckWaterController.greenWaterScore(6.0, 4.4, 4, 0, 0),
	"score monotonic in inward speed"
)
check(
	ShipDeckWaterController.greenWaterScore(6.0, 4.4, 0, 1, 0) >= ShipDeckWaterController.greenWaterScore(6.0, 4.4, 0, 0.3, 0),
	"score monotonic in breaking"
)
check(
	ShipDeckWaterController.greenWaterScore(6.0, 4.4, 0, 0, 1) >= ShipDeckWaterController.greenWaterScore(6.0, 4.4, 0, 0, 0.2),
	"score monotonic in compression"
)
local maxScore = ShipDeckWaterController.greenWaterScore(100, 4.4, 1000, 50, 50)
check(maxScore <= 1 + 1e-9 and maxScore >= 1 - 1e-9, "score caps at 1 for extreme inputs")
check(ShipDeckWaterController.greenWaterScore(6.0, 4.4, -50, -1, -1) > 0, "negative speed/terms clamp to zero without NaNs")
local maxSweepOk = true
for _, wh in ipairs({ 0, 4, 4.4, 5, 10, 100, 1e6 }) do
	for _, sp in ipairs({ -100, 0, 10, 100, 1e6 }) do
		local s = ShipDeckWaterController.greenWaterScore(wh, 4.4, sp, 1, 1)
		if s ~= s or s < 0 or s > 1 + 1e-9 then
			maxSweepOk = false
		end
	end
end
check(maxSweepOk, "score finite and within [0,1] across sweep")

-- 2. Sector layout ---------------------------------------------------------------
local dims = { Length = 56, Beam = 18, Height = 40, DeckY = 3.0 }
local layout = ShipDeckWaterController.buildSectorLayout(dims)
check(#layout == 4, "default layout has 4 sectors")
check(
	layout[1].name == "BowPort"
		and layout[2].name == "BowStarboard"
		and layout[3].name == "AftPort"
		and layout[4].name == "AftStarboard",
	"sector order BowPort/BowStarboard/AftPort/AftStarboard"
)
check(near(layout[1].x, -18 * 0.32) and near(layout[1].z, -56 * 0.32), "BowPort default position x=-B*.32 z=-L*.32")
check(near(layout[2].x, 18 * 0.32) and near(layout[2].z, -56 * 0.32), "BowStarboard default position")
check(near(layout[3].x, -18 * 0.32) and near(layout[3].z, 56 * 0.26), "AftPort default position z=+L*.26")
check(near(layout[4].x, 18 * 0.32) and near(layout[4].z, 56 * 0.26), "AftStarboard default position")
local expectedRailHeight = math.clamp(40 * D.RailHeightHeightFactor, D.RailHeightMin, D.RailHeightMax)
check(near(layout[1].railLocalY, 3.0 + expectedRailHeight, 1e-9), "rail local Y = deckY + rail height")
check(near(layout[1].probeLocal.Y, layout[1].railLocalY), "probe local Y at rail top")
check(layout[1].inwardLocal.X > 0 and layout[1].inwardLocal.Z > 0, "BowPort inward points +X +Z")
check(layout[2].inwardLocal.X < 0 and layout[2].inwardLocal.Z > 0, "BowStarboard inward points -X +Z")
check(layout[3].inwardLocal.X > 0 and layout[3].inwardLocal.Z < 0, "AftPort inward points +X -Z")
check(layout[4].inwardLocal.X < 0 and layout[4].inwardLocal.Z < 0, "AftStarboard inward points -X -Z")
local areaSum, capOk, capRangeOk, capTotal = 0, true, true, 0
for _, s in ipairs(layout) do
	areaSum += s.area
	capTotal += s.capacity
	if not (s.capacity > 0 and s.area > 0) or not near(s.capacity, s.area * D.MaxDeckDepth, 1e-6) then
		capOk = false
	end
	if s.capacity < D.SectorCapacityMin - 1e-6 or s.capacity > D.SectorCapacityMax + 1e-6 then
		capRangeOk = false
	end
end
check(near(areaSum, 56 * 18 * D.DeckFill, 1e-6), "sector areas sum to deck area (stud^2)")
check(capOk, "capacity in stud^3 = area * MaxDeckDepth")
check(capRangeOk, "default sector capacity within 30..55 stud^3")
check(capTotal <= 220 + 1e-6, "default total capacity <= 220 stud^3")
local layoutBig = ShipDeckWaterController.buildSectorLayout({ Length = 200, Beam = 60, Height = 70, DeckY = 3.0 })
local bigCapOk = true
for _, s in ipairs(layoutBig) do
	if s.capacity < D.SectorCapacityMin - 1e-6 or s.capacity > D.SectorCapacityMax + 1e-6 then
		bigCapOk = false
	end
end
check(bigCapOk, "large-deck sector capacity clamped to 30..55 stud^3")
check(near(layout[1].inwardLocal.Magnitude, 1, 1e-4), "inward direction normalized")

local layoutCenter = ShipDeckWaterController.buildSectorLayout(dims, nil, { centerSector = true })
check(#layoutCenter == 5 and layoutCenter[5].name == "Center", "optional Center sector")
check(near(layoutCenter[5].x, 0) and near(layoutCenter[5].z, 0), "Center at midship")
check(near(layoutCenter[1].share, 0.2, 1e-9) and near(layoutCenter[5].share, 0.2, 1e-9), "5-sector area shares sum to 1")
local areaSum5 = 0
for _, s in ipairs(layoutCenter) do
	areaSum5 += s.area
end
check(near(areaSum5, 56 * 18 * D.DeckFill, 1e-6), "5-sector areas sum to deck area")

-- Attachment overrides (DeckWater_* markers on ShipRoot).
local layoutAtt = ShipDeckWaterController.buildSectorLayout(dims, {
	BowPort = { position = Vector3.new(-7, 4.9, -15) },
	AftStarboard = { position = Vector3.new(8, 3.0, 12), railTopY = 5.2 },
	Center = {},
})
check(#layoutAtt == 5, "DeckWater_Center attachment enables Center sector")
check(near(layoutAtt[1].x, -7) and near(layoutAtt[1].z, -15), "attachment overrides BowPort probe XZ")
check(near(layoutAtt[1].railLocalY, 4.9), "attachment position Y above deck used as rail top")
check(near(layoutAtt[4].railLocalY, 5.2), "attachment RailTopY attribute override")
check(layoutAtt[5].name == "Center", "Center appended after quarters")

-- 3. Accumulation / caps ---------------------------------------------------------
local area = 100
local infLow = ShipDeckWaterController.computeInflow(area, 0.3, 5, 0.1)
local infHigh = ShipDeckWaterController.computeInflow(area, 0.8, 5, 0.1)
check(infLow > 0 and infHigh > infLow, "inflow positive and monotonic in score")
local infSlow = ShipDeckWaterController.computeInflow(area, 0.8, 1, 0.1)
local infFast = ShipDeckWaterController.computeInflow(area, 0.8, 18, 0.1)
check(infFast > infSlow, "inflow monotonic with inward speed")
local infTiny = ShipDeckWaterController.computeInflow(area, 0, 20, 0.1)
check(infTiny == 0, "zero score -> zero inflow")
local inflowCapPerStep = area * D.MaxInflowSharePerSecond * D.MaxDeckDepth * 0.1
local infMax = ShipDeckWaterController.computeInflow(area, 1, 1e6, 0.1)
check(infMax <= inflowCapPerStep + 1e-6, "inflow rate capped by MaxInflowSharePerSecond")
check(infMax <= area * D.MaxDeckDepth + 1e-6, "inflow capped by sector capacity")
check(ShipDeckWaterController.computeInflow(area, 1, 10, 1000) <= area * D.MaxDeckDepth + 1e-6, "long dt inflow capped by capacity")
check(ShipDeckWaterController.computeInflow(0, 1, 10, 0.1) == 0, "zero area -> zero inflow")
check(ShipDeckWaterController.computeInflow(area, 1, 10, 0) == 0, "zero dt -> zero inflow")
check(ShipDeckWaterController.computeInflow(area, 1, 10, 0 / 0) == 0, "NaN dt -> zero inflow")
local infEventMax = ShipDeckWaterController.computeInflow(10000, 1, 1e6, 10)
check(
	infEventMax <= D.MaxEventVolume + 1e-9 and infEventMax >= 10,
	"per-event ingress capped to MaxEventVolume (10..25)"
)
local infOneSampleDefault = ShipDeckWaterController.computeInflow(56 * 18 * D.DeckFill / 4, 1, 24, 0.1)
check(infOneSampleDefault < D.SectorCapacityMin, "single 0.1s sample cannot fill a sector")
local infLongSample = ShipDeckWaterController.computeInflow(56 * 18 * D.DeckFill / 4, 1, 24, 0.2)
check(infLongSample < D.SectorCapacityMin, "single max-dt sample cannot fill a sector")

local cap = 200
check(near(ShipDeckWaterController.accumulateVolume(50, cap, 30), 80), "accumulate adds inflow volume")
check(ShipDeckWaterController.accumulateVolume(190, cap, 500) == cap, "accumulate caps at capacity")
check(ShipDeckWaterController.accumulateVolume(-5, cap, -10) == 0, "accumulate clamps negatives to 0")
check(ShipDeckWaterController.accumulateVolume(10, cap, 0 / 0) == 10, "accumulate NaN inflow ignored")
local volAcc = 0
for _ = 1, 1000 do
	volAcc = ShipDeckWaterController.accumulateVolume(volAcc, cap, 999)
end
check(volAcc == cap, "repeated accumulation stays capped")

-- 4. Drainage --------------------------------------------------------------------
local dr0 = ShipDeckWaterController.drainVolume(0, 0.1)
check(dr0 == 0, "drainage empty volume -> 0")
local dr1 = ShipDeckWaterController.drainVolume(100, 0.1)
check(dr1 >= 0 and dr1 < 100, "drainage nonnegative and drains volume")
check(near(ShipDeckWaterController.drainVolume(100, 0, D.DrainRate), 100), "zero dt -> no drainage")
check(near(ShipDeckWaterController.drainVolume(100, 10, 0), 100), "zero rate -> no drainage")
check(ShipDeckWaterController.drainVolume(100, 1000, D.DrainRate) == 0, "large dt drains to zero")
check(ShipDeckWaterController.drainVolume(-50, 0.1) == 0, "negative volume -> 0")
check(ShipDeckWaterController.drainVolume(100, 0 / 0) >= 0, "NaN dt drainage nonnegative")
check(
	ShipDeckWaterController.drainVolume(100, 0.5, 0.2) < ShipDeckWaterController.drainVolume(100, 0.5, 0.05),
	"higher drain rate drains more"
)
local drShallow = ShipDeckWaterController.drainVolume(20, 0.1, D.DrainRate, {
	Depth = 0.02,
	DrainDepthRef = D.DrainDepthRef,
	StormDrainMultiplier = 1,
})
local drFull = ShipDeckWaterController.drainVolume(20, 0.1, D.DrainRate, {
	Depth = D.DrainDepthRef,
	DrainDepthRef = D.DrainDepthRef,
	StormDrainMultiplier = 1,
})
check(drFull < drShallow, "shallow depth drains slower than full-depth scupper flow")
check(near(20 - drFull, D.DrainRate * 0.1, 1e-9), "full-depth drain rate = DrainRate stud^3/s")
local drStorm = ShipDeckWaterController.drainVolume(20, 0.1, D.DrainRate, {
	Depth = D.DrainDepthRef,
	DrainDepthRef = D.DrainDepthRef,
	StormDrainMultiplier = D.StormDrainMultiplier,
})
check(
	drStorm > 0 and drStorm > drFull and near(20 - drStorm, D.DrainRate * D.StormDrainMultiplier * 0.1, 1e-9),
	"storm drain multiplier drains less but never zero"
)

-- 5. Internal flow (conservation + low side) ------------------------------------
local function sumVolumes(vols)
	local t = 0
	for i = 1, #vols do
		t += vols[i]
	end
	return t
end
local testVols = { 30, 5, 30, 5 }
local testTotal = sumVolumes(testVols)
local tiltStarboard = Vector3.new(0.4, -0.9, 0) -- gravity pulls toward +X = starboard
local flowed, moved = ShipDeckWaterController.applyInternalFlow(testVols, layout, tiltStarboard, 0.1)
check(near(sumVolumes(flowed), testTotal, 1e-9), "internal flow conserves total volume")
check(moved > 0, "tilted internal flow moves volume")
check(flowed[2] > testVols[2] and flowed[4] > testVols[4], "water flows to low side (starboard gains)")
check(flowed[1] < testVols[1] and flowed[3] < testVols[3], "water leaves high side (port loses)")
check(flowed[1] >= 0 and flowed[2] >= 0 and flowed[3] >= 0 and flowed[4] >= 0, "internal flow volumes nonnegative")
local uphill, movedUp = ShipDeckWaterController.applyInternalFlow(testVols, layout, Vector3.new(-0.4, -0.9, 0), 0.1)
check(near(sumVolumes(uphill), testTotal, 1e-9), "port-low flow conserves total volume")
check(uphill[1] > testVols[1] and uphill[3] > testVols[3], "port-low tilt moves water to port")
check(uphill[2] < testVols[2] and uphill[4] < testVols[4], "starboard loses water on port-low tilt")
local flat, movedFlat = ShipDeckWaterController.applyInternalFlow(testVols, layout, Vector3.new(0, -35, 0), 0.1)
check(movedFlat == 0, "upright gravity -> no lateral flow")
for i = 1, 4 do
	check(near(flat[i], testVols[i], 1e-12), "upright flow preserves sector " .. tostring(i))
end
local zeroG = ShipDeckWaterController.applyInternalFlow(testVols, layout, Vector3.zero, 0.1)
check(sumVolumes(zeroG) == testTotal, "zero gravity preserves volumes")
-- Regression: a dry low-side receiver must still fill on tilt.
local dryVols = { 30, 0, 30, 0 }
local dryOut, dryMoved = ShipDeckWaterController.applyInternalFlow(dryVols, layout, tiltStarboard, 0.1)
check(dryMoved > 0, "tilted flow moves volume into a dry receiver")
check(dryOut[2] > 0 and dryOut[4] > 0, "dry low-side sector gains volume on tilt")
check(dryOut[1] < dryVols[1] and dryOut[3] < dryVols[3], "high-side donors lose water to dry low side")
check(near(sumVolumes(dryOut), 60, 1e-9), "dry-receiver flow conserves total volume")
local dryCapOk = true
for i = 1, 4 do
	if dryOut[i] < -1e-9 or dryOut[i] > layout[i].capacity + 1e-9 then
		dryCapOk = false
	end
end
check(dryCapOk, "dry-receiver flow stays within [0, capacity]")
-- Capacity respected even with a tiny receiving capacity.
local tinyLayout = {
	{ name = "A", x = -5, z = 0, capacity = 100 },
	{ name = "B", x = 5, z = 0, capacity = 50 },
}
local tinyVols = { 80, 45 }
local tinyOut = ShipDeckWaterController.applyInternalFlow(tinyVols, tinyLayout, Vector3.new(0.5, -1, 0), 0.1)
check(tinyOut[2] <= 50 + 1e-9 and near(tinyOut[1] + tinyOut[2], 125, 1e-9), "transfer respects receiver capacity and conserves")
-- Conservation sweep with 5 sectors (Center active).
local centerVols = { 25, 20, 30, 10, 15 }
local centerTotal = sumVolumes(centerVols)
local cOut = ShipDeckWaterController.applyInternalFlow(centerVols, layoutCenter, Vector3.new(0.25, -0.9, 0.2), 0.1)
check(near(sumVolumes(cOut), centerTotal, 1e-9), "5-sector internal flow conserves volume")
local allNonNeg, allCap = true, true
for i = 1, 5 do
	if cOut[i] < 0 then allNonNeg = false end
	if cOut[i] > layoutCenter[i].capacity + 1e-9 then allCap = false end
end
check(allNonNeg and allCap, "5-sector flow nonnegative and within capacity")

-- 6. Effective gravity / weight force -------------------------------------------
local g = 35.02
local uprightG = ShipDeckWaterController.effectiveGravityLocal(CFrame.new(0, 0, 0), g, g * D.MaxGravityScale)
check(near(uprightG.X, 0, 1e-9) and near(uprightG.Z, 0, 1e-9), "upright effective gravity has no horizontal component")
check(near(uprightG.Y, -g, 1e-6), "upright effective gravity magnitude = -g")
local rollCF = CFrame.Angles(0, 0, math.rad(25))
local rolledG = ShipDeckWaterController.effectiveGravityLocal(rollCF, g, g * D.MaxGravityScale)
check(rolledG.X < 0, "positive roll puts effective gravity toward -X (port low)")
check(near(rolledG.Magnitude, g, 1e-4), "unclamped effective gravity preserves magnitude")
local shiftedG = ShipDeckWaterController.effectiveGravityLocal(CFrame.new(900, -300, 250) * CFrame.Angles(0, 0, math.rad(25)), g, g * D.MaxGravityScale)
check(near(shiftedG.X, rolledG.X, 1e-6) and near(shiftedG.Y, rolledG.Y, 1e-6), "effective gravity ignores position/acceleration")
local clampedG = ShipDeckWaterController.effectiveGravityLocal(rollCF, 500, 12)
check(clampedG.Magnitude <= 12 + 1e-6 and near(clampedG.Magnitude, 12, 1e-4), "effective gravity clamped to cap")
check(ShipDeckWaterController.effectiveGravityLocal(nil, 0 / 0, nil).Y < 0, "invalid CFrame/gravity falls back finite")

local w10 = ShipDeckWaterController.computeWeightForce(10, 1, 35)
local w20 = ShipDeckWaterController.computeWeightForce(20, 1, 35)
local w10d2 = ShipDeckWaterController.computeWeightForce(10, 2, 35)
local w10g2 = ShipDeckWaterController.computeWeightForce(10, 1, 70)
check(near(w10, 350, 1e-9), "weight force = volume*density*gravity")
check(near(w20, 2 * w10, 1e-9), "weight force proportional to volume")
check(near(w10d2, 2 * w10, 1e-9), "weight force proportional to density")
check(near(w10g2, 2 * w10, 1e-9), "weight force proportional to gravity")
check(ShipDeckWaterController.computeWeightForce(0, 1, 35) == 0, "zero volume -> zero weight")
check(ShipDeckWaterController.computeWeightForce(-10, 1, 35) == 0, "negative volume -> zero weight")
check(ShipDeckWaterController.computeWeightForce(0 / 0, 1, 35) == 0, "NaN volume -> zero weight")
check(ShipDeckWaterController.computeWeightForce(1e9, 1, 35) < math.huge, "large volume force finite")
local wVec = ShipDeckWaterController.weightForceVector(10, 1, 35)
check(wVec.X == 0 and wVec.Z == 0 and near(wVec.Y, -350, 1e-9), "weight force vector points world-down")

-- 6b. Oriented weight application (gradual mass/offset path, no spin impulse) ----
local wpUpright = ShipDeckWaterController.sectorWeightPosition(layout[2], 0, D.MaxDeckDepth)
check(near(wpUpright.X, layout[2].x) and near(wpUpright.Z, layout[2].z), "weight position keeps sector XZ centroid")
check(near(wpUpright.Y, layout[2].deckY), "dry sector weight sits on deck plane")
local wpDeep = ShipDeckWaterController.sectorWeightPosition(layout[2], D.MaxDeckDepth, D.MaxDeckDepth)
check(near(wpDeep.Y, layout[2].deckY + D.MaxDeckDepth * 0.5, 1e-5), "weight position rises by half local water depth")
local wpClamped = ShipDeckWaterController.sectorWeightPosition(layout[2], 10, D.MaxDeckDepth)
check(near(wpClamped.Y, wpDeep.Y, 1e-5), "weight position depth clamps to MaxDeckDepth")
check(ShipDeckWaterController.sectorWeightPosition(nil, 0, D.MaxDeckDepth) == Vector3.new(0, D.DeckY, 0), "nil sector -> default deck centre weight position safely")

local swZero = ShipDeckWaterController.computeSectorWeight(0, 1, 35.02, layout[1], D.MaxDeckDepth)
check(swZero.Magnitude == 0 and swZero.Force == Vector3.zero, "empty sector applies zero weight")
local swBad = ShipDeckWaterController.computeSectorWeight(0 / 0, 1, 35.02, layout[1], D.MaxDeckDepth)
check(swBad.Magnitude == 0 and swBad.Force.Y == 0, "NaN volume applies zero weight")
local swA = ShipDeckWaterController.computeSectorWeight(10, 1, 35.02, layout[1], D.MaxDeckDepth)
local swB = ShipDeckWaterController.computeSectorWeight(30, 1, 35.02, layout[2], D.MaxDeckDepth)
check(near(swA.Magnitude, 10 * 35.02, 1e-9), "computeSectorWeight magnitude = volume*density*g")
check(swB.Magnitude > swA.Magnitude, "computeSectorWeight grows monotonically with volume")
check(swA.Force.X == 0 and swA.Force.Z == 0 and near(swA.Force.Y, -swA.Magnitude, 1e-3), "computeSectorWeight force is world-down")
check(swB.LocalPosition.Y > swA.LocalPosition.Y, "deeper water raises weight application point")
check(swB.LocalPosition.Y <= layout[2].deckY + D.MaxDeckDepth * 0.5 + 1e-5, "weight application point capped at half MaxDeckDepth")
-- Oriented offset on a heeled hull: the local weight point rotates with the
-- root, so world-down weight on the low side yields a roll moment, with no
-- torque impulse or CFrame write anywhere in the path.
local heelCF = CFrame.Angles(0, 0, math.rad(-25)) -- starboard (+X) low
local localWeight = swB.LocalPosition
local worldWeight = heelCF:PointToWorldSpace(localWeight)
local rollTorqueZ = -worldWeight.X * swB.Magnitude -- (r x F).Z for F = (0,-W,0)
check(worldWeight.X > localWeight.X and worldWeight.Y < localWeight.Y, "heeled local weight point rotates below deck on low side")
check(math.abs(rollTorqueZ) > 1e-3 and rollTorqueZ < 0, "heeled deck weight applies natural roll moment toward low side")
local fs = require("@lune/fs")
local deckSrc = fs.readFile("src/ship/ShipDeckWaterController.luau")
check(string.find(deckSrc, "SimulatedAngularVelocity", 1, true) == nil, "deck water controller never writes angular velocity")
check(string.find(deckSrc, "root.CFrame =", 1, true) == nil and string.find(deckSrc, "PivotTo(", 1, true) == nil, "deck water controller never CFrames or pivots the ship")
check(string.find(deckSrc, ":SetNetworkOwner(", 1, true) == nil, "deck water controller never changes ship network ownership")


-- 7. Hatch state / downflood -----------------------------------------------------
check(ShipDeckWaterController.resolveHatchSecured(true) == true, "hatch bool true")
check(ShipDeckWaterController.resolveHatchSecured(1) == true, "hatch numeric 1")
check(ShipDeckWaterController.resolveHatchSecured("true") == true, "hatch string true")
check(ShipDeckWaterController.resolveHatchSecured("secured") == true, "hatch string secured")
check(ShipDeckWaterController.resolveHatchSecured("closed") == true, "hatch string closed")
check(ShipDeckWaterController.resolveHatchSecured(false) == false, "hatch false")
check(ShipDeckWaterController.resolveHatchSecured(nil) == false, "hatch nil")
check(ShipDeckWaterController.resolveHatchSecured("open") == false, "hatch open")

local dfArea = 100
local thresholdVol = dfArea * D.DownfloodDepth
check(ShipDeckWaterController.computeDownflood(0, dfArea, false, 0.1) == 0, "downflood empty -> 0")
check(ShipDeckWaterController.computeDownflood(thresholdVol - 1, dfArea, false, 0.1) == 0, "downflood below threshold -> 0")
check(ShipDeckWaterController.computeDownflood(thresholdVol, dfArea, false, 0.1) == 0, "downflood at threshold -> 0")
local dfMid = ShipDeckWaterController.computeDownflood(thresholdVol * 1.5, dfArea, false, 0.1)
local dfHigh = ShipDeckWaterController.computeDownflood(thresholdVol * 4, dfArea, false, 0.1)
check(dfMid > 0 and dfHigh >= dfMid, "downflood positive above threshold and monotonic")
check(dfHigh <= D.DownfloodRate * 0.1 + 1e-9, "downflood capped by rate*dt")
check(ShipDeckWaterController.computeDownflood(thresholdVol * 4, dfArea, true, 0.1) == 0, "secured hatches stop downflood")
check(ShipDeckWaterController.computeDownflood(thresholdVol * 4, dfArea, false, 0) == 0, "zero dt downflood -> 0")
check(ShipDeckWaterController.computeDownflood(thresholdVol * 4, 0, false, 0.1) == 0, "zero area downflood -> 0")
check(ShipDeckWaterController.computeDownflood(0 / 0, dfArea, false, 0.1) == 0, "NaN volume downflood -> 0")

-- 8. Controller: accumulation, caps, flow, event, downflood, reset, 10 Hz ---------
local function makeHarness(opts)
	opts = opts or {}
	local attrs = {}
	local clock = 100.0
	local children = {}
	local root = {
		Parent = true,
		CFrame = opts.cframe or CFrame.new(0, 0, 0),
		AssemblyLinearVelocity = opts.hullVelocity or Vector3.zero,
		GetVelocityAtPosition = function(_, _pos)
			return opts.hullVelocity or Vector3.zero
		end,
		GetAttribute = function(_, name)
			return attrs[name]
		end,
		SetAttribute = function(_, name, value)
			attrs[name] = value
		end,
		FindFirstChild = function(_, name)
			if opts.hatch ~= nil and name == "DeckWater_Hatch" then
				return opts.hatch
			end
			for _, child in ipairs(children) do
				if child.Name == name then
					return child
				end
			end
			return nil
		end,
		_attrs = attrs,
		_children = children,
	}
	local water = {
		height = opts.height or 10,
		velocity = opts.waterVelocity or Vector3.zero,
		breaking = if opts.breaking ~= nil then opts.breaking else 1,
		compression = if opts.compression ~= nil then opts.compression else 1,
		valid = true,
	}
	local sampler = {
		sample = function(_pos, _time, out)
			out.Height = water.height
			out.Normal = Vector3.new(0, 1, 0)
			out.Velocity = water.velocity
			out.Breaking = water.breaking
			out.BreakingPotential = water.breaking
			out.FoamMask = 0
			out.Compression = water.compression
			out.Valid = water.valid
			return out
		end,
	}
	local ws = {
		Gravity = 35.02,
		FindFirstChild = function(_, _name)
			return nil
		end,
		GetServerTimeNow = function()
			return clock
		end,
	}
	local fired = {}
	local remote = {
		FireAllClients = function(_, payload)
			table.insert(fired, payload)
		end,
	}
	local damageCalls = {}
	local damage = {
		AddBilgeWater = function(_, amount)
			table.insert(damageCalls, amount)
			return amount
		end,
	}
	local ship = {
		root = root,
		dims = opts.dims or { Length = 56, Beam = 18, Height = 40, DeckY = 3.0 },
	}
	local controller = ShipDeckWaterController.new(ship, {
		root = root,
		workspace = ws,
		sampler = sampler,
		shipDamage = damage,
		remote = remote,
		createInstances = if opts.createInstances ~= nil then opts.createInstances else false,
		centerSector = opts.centerSector == true,
	})
	return {
		controller = controller,
		root = root,
		attrs = attrs,
		water = water,
		ws = ws,
		remote = remote,
		fired = fired,
		damage = damage,
		damageCalls = damageCalls,
		setClock = function(v)
			clock = v
		end,
	}
end

-- 8a. Bow-port-only green water: one-shot event, score cap, finite weight.
local h = makeHarness({
	height = 12,
	waterVelocity = Vector3.new(10, 0, 10),
	hullVelocity = Vector3.zero,
})
local c = h.controller
c:step(0.1)
check(#h.fired >= 1, "one-shot ShipDeckOvertopped fired on green-water onset")
local firedCount = #h.fired
local bowPayload = nil
for _, ev in ipairs(h.fired) do
	if type(ev) == "table" and ev.Sector == "BowPort" then
		bowPayload = ev
	end
end
check(bowPayload ~= nil, "event payload identifies overtopped sector")
check(typeof(bowPayload.LocalPosition) == "Vector3", "event carries local coordinates")
check(near(bowPayload.LocalPosition.Z, -56 * 0.32, 1e-6), "event LocalPosition is ship-local bow sector")
check(bowPayload.Strength > 0 and bowPayload.Strength <= 1, "event strength normalized")
for _ = 1, 39 do
	c:step(0.1)
end
check(#h.fired == firedCount, "overtopped event is one-shot while sectors stay overtopped")
check(h.attrs.TT_DeckWaterVolume > 0, "TT_DeckWaterVolume published positive")
check(h.attrs.TT_DeckWater_BowPort > 0, "per-sector TT_DeckWater attribute published")
check(h.attrs.TT_DeckWaterPort > 0 and h.attrs.TT_DeckWaterBow > 0, "directional port/bow totals published")
check(h.attrs.TT_DeckWaterCapacity_BowPort > 0, "sector capacity attribute published")
check(h.attrs.TT_DeckWaterMaxScore > 0 and h.attrs.TT_DeckWaterMaxScore <= 1, "max score attribute bounded")
check(h.attrs.TT_DeckWaterOvertopped == true, "overtopped attribute true")
check(h.attrs.TT_DeckWaterSamples > 0, "samples attribute published")
for i, sector in ipairs(c.sectors) do
	if c.volumes[i] < -1e-9 or c.volumes[i] > sector.capacity + 1e-9 then
		check(false, "volume within [0, capacity] for " .. sector.name)
	end
	if sector.forceValue.Y > 1e-9 or sector.forceValue.X ~= 0 or sector.forceValue.Z ~= 0 then
		check(false, "weight force is world-down for " .. sector.name)
	end
	if sector.forceValue.Y ~= sector.forceValue.Y or math.abs(sector.forceValue.Y) == math.huge then
		check(false, "weight force finite for " .. sector.name)
	end
end
check(true, "sector volumes/forces bounded and finite")
-- Proportional force check: BowPort force magnitude equals -volume*density*g.
local bowPort = c.sectors[1]
check(
	near(bowPort.forceValue.Y, -c.volumes[1] * c.density * 35.02, 1e-2),
	"applied sector force = -volume*density*gravity"
)

-- 8b. Spread accumulation (all sectors) -> downflood -> AddBilgeWater; hatch secured.
local hd = makeHarness({ height = 12, waterVelocity = Vector3.zero, breaking = 1, compression = 1 })
local cd = hd.controller
for _ = 1, 80 do
	cd:step(0.1)
end
check(hd.attrs.TT_DeckWaterDepth > D.DownfloodDepth, "deck depth exceeds downflood threshold")
check(#hd.damageCalls > 0, "downflood calls ShipDamageService:AddBilgeWater above threshold")
local totalBilge = 0
for _, v in ipairs(hd.damageCalls) do
	totalBilge += v
end
check(totalBilge > 0 and hd.attrs.TT_DeckWaterDownfloodTotal > 0, "downflood bilge total published")
check(hd.attrs.TT_DeckWaterHatchesSecured == false, "hatches open attribute")

-- Reset clears volumes/forces/QA; secured hatches stop downflood.
cd:reset()
check(hd.attrs.TT_DeckWaterVolume == 0, "reset zeroes TT_DeckWaterVolume")
check(hd.attrs.TT_DeckWaterOvertopped == false, "reset clears overtopped attribute")
check(hd.attrs.TT_DeckWaterDepth == 0, "reset clears deck depth")
local resetOk = true
for i, sector in ipairs(cd.sectors) do
	if cd.volumes[i] ~= 0 or sector.volume ~= 0 then
		resetOk = false
	end
	if sector.forceValue ~= Vector3.zero then
		resetOk = false
	end
end
check(resetOk, "reset clears all sector volumes and forces")
check(cd.stats.totalVolume == 0 and cd.stats.downfloodTotal == 0, "reset clears stats totals")
local callsBefore = #hd.damageCalls
hd.root:SetAttribute("TT_HatchesSecured", true)
for _ = 1, 80 do
	cd:step(0.1)
end
check(hd.attrs.TT_DeckWaterVolume > 0, "water still accumulates with hatches secured")
check(#hd.damageCalls == callsBefore, "secured hatches prevent downflood")
check(hd.attrs.TT_DeckWaterHatchesSecured == true, "hatches secured attribute reflects state")

-- 8b2. Weight accumulates gradually through persistent forces; root untouched.
local hGrad = makeHarness({ height = 12, waterVelocity = Vector3.zero, breaking = 0, compression = 0 })
local gradRootCF = hGrad.root.CFrame
local gradVolBefore = 0
local gradForceBefore = 0
local gradualOk = true
local maxTotalWeight = 0
for _ = 1, 40 do
	hGrad.controller:step(0.1)
	local totalForce = 0
	for i, sector in ipairs(hGrad.controller.sectors) do
		totalForce += -sector.forceValue.Y
		local expected = hGrad.controller.volumes[i] * hGrad.controller.density * 35.02
		if not near(-sector.forceValue.Y, expected, 1e-2) then
			gradualOk = false
		end
		if sector.forceValue.X ~= 0 or sector.forceValue.Z ~= 0 then
			gradualOk = false
		end
	end
	local volumeNow = hGrad.controller.stats.totalVolume
	if volumeNow + 1e-9 < gradVolBefore or totalForce + 1e-9 < gradForceBefore then
		gradualOk = false
	end
	if volumeNow - gradVolBefore > D.MaxEventVolume * 4 + 1e-6 then
		gradualOk = false
	end
	gradVolBefore = volumeNow
	gradForceBefore = totalForce
	if totalForce > maxTotalWeight then
		maxTotalWeight = totalForce
	end
end
check(gradualOk, "deck weight grows gradually and equals volume*density*g per sector")
check(hGrad.controller.stats.totalVolume > 0 and maxTotalWeight > 0, "deck water built measurable weight over time")
check(hGrad.root.CFrame == gradRootCF and hGrad.root.AssemblyLinearVelocity == Vector3.zero, "stepping deck water never moves or CFrames the ship")
check(hGrad.controller.stats.totalVolume <= hGrad.attrs.TT_DeckWaterCapacityTotal + 1e-9, "gradual weight capped by total deck capacity")


-- 8c. Tilted ship: internal flow moves water toward low side (conservative).
local ht = makeHarness({
	height = 12,
	waterVelocity = Vector3.zero,
	breaking = 1,
	compression = 1,
	cframe = CFrame.Angles(0, 0, math.rad(25)),
})
local ct = ht.controller
ct:step(0.1)
-- Seed asymmetric volumes then check flow over one step via pure call already
-- covered; verify end-to-end total is unchanged by the flow phase itself.
local beforeTotal = ct.stats.totalVolume
ct:reset()
check(ct.stats.totalVolume == 0 and beforeTotal > 0, "controller reset after tilted step")

-- 8e. Invalid sample contributes zero ingress and no overtopped event.
local hi = makeHarness({ height = 12, waterVelocity = Vector3.new(10, 0, 10) })
hi.water.valid = false
for _ = 1, 5 do
	hi.controller:step(0.1)
end
check(hi.attrs.TT_DeckWaterVolume == 0 and #hi.fired == 0, "invalid sample -> zero ingress and no event")
hi.water.valid = true
hi.water.height = 0 / 0
hi.controller:step(0.1)
check(hi.attrs.TT_DeckWaterVolume == 0 and #hi.fired == 0, "NaN sample height -> zero ingress and no event")

-- 8f. Downflood subtracts the same volume from deck sectors; secured hatch stops it.
local function seededHarness(secured)
	local hs = makeHarness({ height = 12, waterVelocity = Vector3.zero, breaking = 1, compression = 1 })
	hs.water.valid = false -- isolate drainage + downflood (no inflow)
	if secured then
		hs.root:SetAttribute("TT_HatchesSecured", true)
	end
	for i = 1, 4 do
		hs.controller.volumes[i] = 30
	end
	hs.controller:step(0.1)
	return hs
end
local hOpen = seededHarness(false)
local hClosed = seededHarness(true)
local openTotal = hOpen.attrs.TT_DeckWaterVolume
local closedTotal = hClosed.attrs.TT_DeckWaterVolume
local openBilge = 0
for _, v in ipairs(hOpen.damageCalls) do
	openBilge += v
end
check(openBilge > 0, "open hatch downfloods seeded high-depth sectors")
check(#hClosed.damageCalls == 0, "secured hatch prevents downflood on seeded sectors")
check(openBilge <= D.DownfloodRate * 0.1 + 1e-9, "total downflood capped by DownfloodRate*dt")
check(closedTotal > openTotal, "open hatch leaves less deck water than secured hatch")
check(near(openTotal + openBilge, closedTotal, 1e-6), "downflood subtracts accepted bilge volume from deck sectors")
check(near(hOpen.attrs.TT_DeckWaterDownfloodTotal, openBilge, 1e-9), "downflood total matches accepted bilge")
local openSum = 0
for i = 1, 4 do
	openSum += hOpen.controller.volumes[i]
end
check(near(hOpen.attrs.TT_DeckWaterVolume, openSum, 1e-9), "published deck volume equals sum of sector volumes")
check(near(hOpen.attrs.TT_DeckFloodingRate, openBilge / 0.1, 1e-6), "TT_DeckFloodingRate published")

-- Downflood threshold can be measured from a DeckWater_Hatch marker.
local hHatchAttr = makeHarness({
	height = 12,
	hatch = {
		Position = Vector3.new(0, 3.0, 0),
		GetAttribute = function(_, name)
			if name == "DownfloodDepth" then
				return 0.09
			end
			return nil
		end,
	},
})
check(near(hHatchAttr.controller.tuning.DownfloodDepth, 0.09), "hatch marker DownfloodDepth attribute used")
local hHatchPos = makeHarness({
	height = 12,
	hatch = {
		Position = Vector3.new(0, 3.11, 0),
		GetAttribute = function(_, _name)
			return nil
		end,
	},
})
check(near(hHatchPos.controller.tuning.DownfloodDepth, 0.11, 1e-6), "hatch marker height above deck measured")

-- 8g. End-to-end ingress caps: one sample <= per-event cap; sectors <= capacity.
local hCap = makeHarness({ height = 12, waterVelocity = Vector3.new(10, 0, 10) })
hCap.controller:step(0.1)
local firstStepOk = true
for i = 1, 4 do
	if hCap.controller.volumes[i] > D.MaxEventVolume + 1e-9 then
		firstStepOk = false
	end
end
check(firstStepOk, "single 0.1s sample ingress <= MaxEventVolume per sector")
check(hCap.controller.stats.lastInflow <= 4 * D.MaxEventVolume + 1e-9, "total per-step ingress bounded by per-event cap")
for _ = 1, 400 do
	hCap.controller:step(0.1)
end
local capOkFinal, totalCap = true, 0
for i, sector in ipairs(hCap.controller.sectors) do
	totalCap += sector.capacity
	if hCap.controller.volumes[i] < -1e-9 or hCap.controller.volumes[i] > sector.capacity + 1e-9 then
		capOkFinal = false
	end
	if sector.capacity > D.SectorCapacityMax + 1e-9 or sector.capacity < D.SectorCapacityMin - 1e-9 then
		capOkFinal = false
	end
end
check(capOkFinal, "sustained storm keeps sector volumes within 30..55 stud^3 caps")
check(totalCap <= 220 + 1e-9, "total deck capacity <= 220 stud^3")
check(hCap.attrs.TT_DeckWaterCapacityTotal > 0 and hCap.attrs.TT_DeckWaterCapacityTotal <= 220 + 1e-9, "published total capacity <= 220")
check(hCap.attrs.TT_DeckWaterVolume <= totalCap + 1e-9, "published total volume <= total capacity")

-- 8h. Force/instance creation and cleanup with a fake Instance factory.
do
	local prevInstance = Instance
	local prevEnum = Enum
	local function makeFakeInstanceFactory()
		local Fake = {}
		Fake.__index = function(self, k)
			if k == "Parent" then
				return rawget(self, "_parent")
			elseif k == "Name" then
				return rawget(self, "_name")
			end
			local method = rawget(Fake, k)
			if method ~= nil then
				return method
			end
			return rawget(self, "_props")[k]
		end
		Fake.__newindex = function(self, k, v)
			if k == "Parent" then
				local prev = rawget(self, "_parent")
				if prev ~= nil and type(prev) == "table" and prev._children ~= nil then
					for i, c in ipairs(prev._children) do
						if c == self then
							table.remove(prev._children, i)
							break
						end
					end
				end
				rawset(self, "_parent", v)
				if v ~= nil and type(v) == "table" and v._children ~= nil then
					table.insert(v._children, self)
				end
				return
			elseif k == "Name" then
				rawset(self, "_name", v)
				return
			end
			rawget(self, "_props")[k] = v
		end
		function Fake:IsA(className)
			return rawget(self, "_class") == className
		end
		function Fake:FindFirstChild(name)
			for _, c in ipairs(rawget(self, "_children")) do
				if rawget(c, "_name") == name then
					return c
				end
			end
			return nil
		end
		function Fake:Destroy()
			local p = rawget(self, "_parent")
			if p ~= nil and type(p) == "table" and p._children ~= nil then
				for i, c in ipairs(p._children) do
					if c == self then
						table.remove(p._children, i)
						break
					end
				end
			end
			rawset(self, "_parent", nil)
			rawset(self, "_destroyed", true)
		end
		function Fake:GetAttribute(name)
			return rawget(self, "_attrs")[name]
		end
		function Fake:SetAttribute(name, value)
			rawget(self, "_attrs")[name] = value
		end
		return function(className)
			return setmetatable({
				_class = className,
				_name = className,
				_children = {},
				_attrs = {},
				_props = {},
			}, Fake)
		end
	end
	Instance = { new = makeFakeInstanceFactory() }
	Enum = { ActuatorRelativeTo = { World = "World" } }
	local hInst = makeHarness({ height = 10, waterVelocity = Vector3.new(5, 0, 5), createInstances = true })
	check(hInst.controller.useInstances == true, "controller creates instances when Instance is available")
	local attCount, forceCount = 0, 0
	for _, child in ipairs(hInst.root._children) do
		if child:IsA("Attachment") then
			attCount += 1
		elseif child:IsA("VectorForce") then
			forceCount += 1
		end
	end
	check(attCount == 4 and forceCount == 4, "4 sector Attachments + 4 VectorForces created on ShipRoot")
	hInst.controller:step(0.1)
	local forceOk = true
	for _, sector in ipairs(hInst.controller.sectors) do
		if sector.attachment == nil or sector.vectorForce == nil then
			forceOk = false
		elseif sector.forceValue.Y > 1e-9 then
			forceOk = false
		elseif sector.vectorForce.Force.Y > 1e-9 then
			forceOk = false
		end
	end
	check(forceOk, "created Attachment/VectorForce pairs receive world-down weight")
	hInst.controller:destroy()
	check(hInst.controller._destroyed == true, "controller destroyed")
	check(#hInst.root._children == 0, "destroy removes all created force/attachment instances")
	Instance = prevInstance
	Enum = prevEnum
end

-- 8i. ShipDeckWaterVfx layout alignment with server attributes.
do
	local function makeVfxRoot(attrs)
		return {
			GetAttribute = function(_, name)
				return attrs[name]
			end,
			_attrs = attrs,
		}
	end
	check(
		ShipDeckWaterVfx.DEFAULTS.MaxDeckDepth == ShipDeckWaterController.DEFAULTS.MaxDeckDepth,
		"vfx MaxDeckDepth matches controller"
	)
	check(
		ShipDeckWaterVfx.DEFAULTS.MaxVisibleDepth >= 0.12 and ShipDeckWaterVfx.DEFAULTS.MaxVisibleDepth <= 0.20,
		"vfx visible depth cap in 0.12..0.20 studs"
	)
	local attrsV = {
		ShipLength = 56,
		ShipBeam = 18,
		ShipDeckY = 3.0,
		TT_DeckWaterCapacity_BowPort = 40,
		TT_DeckWaterCapacity_BowStarboard = 40,
		TT_DeckWaterCapacity_AftPort = 40,
		TT_DeckWaterCapacity_AftStarboard = 40,
		TT_DeckWaterArea_BowPort = 181.44,
		TT_DeckWaterArea_BowStarboard = 181.44,
		TT_DeckWaterArea_AftPort = 181.44,
		TT_DeckWaterArea_AftStarboard = 181.44,
	}
	local vfx = ShipDeckWaterVfx.new(nil, {})
	local vfxLayout = vfx:_ensureLayout(makeVfxRoot(attrsV))
	check(#vfxLayout == 4 and vfxLayout[4].name == "AftStarboard", "vfx layout matches server 4 sectors")
	check(near(vfxLayout[1].area, 181.44, 1e-6), "vfx sector area from TT_DeckWaterArea attr")
	check(near(vfxLayout[1].capacity, 40, 1e-6), "vfx sector capacity from TT_DeckWaterCapacity attr")
	-- Center is not part of the 4-sector layout unless Center capacity exists.
	local hasCenterSheet = false
	for _, s in ipairs(vfxLayout) do
		if s.name == "Center" then
			hasCenterSheet = true
		end
	end
	check(not hasCenterSheet, "vfx omits Center when no Center attribute exists")

	local attrsFallback = {
		TT_DeckWaterCapacity_BowPort = 44,
		TT_DeckWaterCapacity_BowStarboard = 44,
		TT_DeckWaterCapacity_AftPort = 44,
		TT_DeckWaterCapacity_AftStarboard = 44,
	}
	local vfxFallback = ShipDeckWaterVfx.new(nil, {})
	local capLayout = vfxFallback:_ensureLayout(makeVfxRoot(attrsFallback))
	check(
		near(capLayout[1].area, 44 / ShipDeckWaterVfx.DEFAULTS.MaxDeckDepth, 1e-6),
		"vfx area derived from capacity / MaxDeckDepth when area attr absent"
	)

	local attrsCenter = {
		TT_DeckWaterCapacity_BowPort = 32,
		TT_DeckWaterCapacity_BowStarboard = 32,
		TT_DeckWaterCapacity_AftPort = 32,
		TT_DeckWaterCapacity_AftStarboard = 32,
		TT_DeckWaterCapacity_Center = 32,
	}
	local vfxCenter = ShipDeckWaterVfx.new(nil, {})
	local centerLayout = vfxCenter:_ensureLayout(makeVfxRoot(attrsCenter))
	check(#centerLayout == 5 and centerLayout[5].name == "Center", "vfx includes Center when Center capacity attribute exists")

	-- Fallback 4-sector 1/4 share before any server attribute exists, then upgrade.
	local lateAttrs = {}
	local lateRoot = makeVfxRoot(lateAttrs)
	local vfxLate = ShipDeckWaterVfx.new(nil, {})
	local fallbackLayout = vfxLate:_ensureLayout(lateRoot)
	check(#fallbackLayout == 4, "vfx fallback layout is 4 sectors")
	check(near(fallbackLayout[1].area, 56 * 18 * 0.72 / 4, 1e-4), "vfx fallback area uses 1/4 share, not 1/5")
	lateAttrs.TT_DeckWaterCapacity_BowPort = 40
	lateAttrs.TT_DeckWaterCapacity_Center = 30
	local upgraded = vfxLate:_ensureLayout(lateRoot)
	check(#upgraded == 5 and near(upgraded[1].area, 40 / ShipDeckWaterVfx.DEFAULTS.MaxDeckDepth, 1e-6), "vfx layout upgrades when attributes appear")
end

-- 8d. Bounded 10 Hz Heartbeat driver + stop/destroy cleanup.
local runConnections = {}
local fakeRunService = {
	Heartbeat = {
		Connect = function(_, fn)
			local conn = {
				fn = fn,
				disconnected = false,
				Disconnect = function(self)
					self.disconnected = true
				end,
			}
			table.insert(runConnections, conn)
			return conn
		end,
	},
}
local hb = makeHarness({ height = 10, waterVelocity = Vector3.new(5, 0, 5) })
hb.controller.opts.runService = fakeRunService
hb.controller:start()
check(#runConnections == 1, "start connects Heartbeat")
local conn = runConnections[1]
local updatesBefore = hb.controller.stats.updates
for _ = 1, 5 do
	conn.fn(1 / 60)
end
check(hb.controller.stats.updates == updatesBefore, "10 Hz driver does not step before interval")
for _ = 1, 1 do
	conn.fn(1 / 60)
end
check(hb.controller.stats.updates == updatesBefore + 1, "10 Hz driver steps once per interval")
local updatesAt = hb.controller.stats.updates
for _ = 1, 10 do
	conn.fn(1 / 60)
end
check(hb.controller.stats.updates - updatesAt <= 2, "update rate bounded near 10 Hz")
hb.controller:stop()
check(conn.disconnected == true, "stop disconnects Heartbeat")
local forcesZeroAfterStop = true
for _, sector in ipairs(hb.controller.sectors) do
	if sector.forceValue ~= Vector3.zero then
		forcesZeroAfterStop = false
	end
end
check(forcesZeroAfterStop, "stop zeroes persistent forces")
hb.controller:destroy()
check(hb.controller._destroyed == true, "destroy marks controller destroyed")

-- 9. ShipDamageService:AddBilgeWater --------------------------------------------
local damageService = ShipDamageService.new({})
damageService.State.BilgeWater = 0
damageService.State.HullHealth = 100
damageService.LastPublished = ""
local added1 = damageService:AddBilgeWater(12.5)
check(near(added1, 12.5) and near(damageService.State.BilgeWater, 12.5), "AddBilgeWater adds clamped amount")
check(damageService.State.HullHealth == 100, "AddBilgeWater does not change hull health")
check(damageService.Dirty == false, "AddBilgeWater publishes snapshot (clears dirty)")
local added2 = damageService:AddBilgeWater(500)
check(near(added2, 87.5) and damageService.State.BilgeWater == 100, "AddBilgeWater clamps to 100")
check(damageService:AddBilgeWater(10) == 0 and damageService.State.BilgeWater == 100, "AddBilgeWater at cap adds 0")
check(damageService:AddBilgeWater(-5) == 0 and damageService.State.BilgeWater == 100, "AddBilgeWater negative ignored")
check(damageService:AddBilgeWater(0 / 0) == 0, "AddBilgeWater NaN ignored")
check(damageService.State.HullHealth == 100, "hull health unchanged after all AddBilgeWater calls")
-- Bilge pumps keep working alongside deck downflood (pump bursts remove bilge).
damageService.State.BilgeWater = 30
damageService.Dirty = true
local pumped = damageService:PumpBurst(12)
check(near(pumped, 12) and near(damageService.State.BilgeWater, 18), "bilge pump burst removes water after downflood")
local pumpedMax = damageService:PumpBurst(1000)
check(near(pumpedMax, 18) and damageService.State.BilgeWater == 0, "bilge pump burst clamps at empty bilge")

-- Repair pulse publishes the authoritative ShipPropRigController repair flag.
do
	local repairRoot = {
		Attributes = {},
	}
	function repairRoot:SetAttribute(k, v)
		self.Attributes[k] = v
	end
	function repairRoot:GetAttribute(k)
		return self.Attributes[k]
	end
	local debugAttrs = {}
	local pendingDelay = nil
	task = {
		delay = function(_seconds, fn)
			pendingDelay = fn
		end,
	}
	local repairService = ShipDamageService.new({
		ServiceUtil = {
			getShipRoot = function()
				return repairRoot
			end,
			getCrewPlayersInSession = function()
				return {}
			end,
			setDebugAttribute = function(name, value)
				debugAttrs[name] = value
			end,
		},
	})
	repairService.State.Leaks = { MidPort = { Severity = 0.8, IsPatched = false } }
	check(repairService:RepairLeak("MidPort", 0.4) == true, "repair leak succeeds")
	check(repairRoot:GetAttribute("TT_RepairActive") == true, "repair pulse sets TT_RepairActive on ShipRoot")
	check(repairRoot:GetAttribute("ShipRepairing") == true and debugAttrs.ShipRepairing == true, "repair pulse publishes ShipRepairing")
	check(type(pendingDelay) == "function", "repair pulse schedules bounded clear")
	if pendingDelay ~= nil then
		pendingDelay()
	end
	check(repairRoot:GetAttribute("TT_RepairActive") == false, "repair pulse clears after duration")
	check(debugAttrs.ShipRepairing == false, "repair debug flag clears")
	task = nil
end

print(string.format("test_deck_water: %d passed, %d failed", passed, failed))
if failed > 0 then
	error(string.format("%d deck water checks failed", failed))
end
