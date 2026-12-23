-- Pure Lune checks for the TEMPEST TIDE ship intro slice:
-- ShipConfig intro state names/timing and WaterfallCrossingController plane math.
-- Run: lune run tests/test_ship_intro.luau

local roblox = require("@lune/roblox")
Vector3 = roblox.Vector3
CFrame = roblox.CFrame
typeof = function(v)
	if type(v) == "table" then
		return "Vector3"
	end
	return type(v)
end
game = { GetService = function(_, _name) return {} end }
script = {}

local ShipConfig = require("../src/ship/ShipConfig")
local Crossing = require("../src/ship/WaterfallCrossingController")

local function approx(a, b, tol, label)
	if math.abs(a - b) > tol then
		error(string.format("%s: expected %.6f, got %.6f", label, b, a), 2)
	end
end

local passed = 0
local function check(cond, label)
	if not cond then
		error("FAIL: " .. label, 2)
	end
	passed += 1
end

-- 1. State names ---------------------------------------------------------------
local expectedStates = {
	"CaveIdle",
	"TransitStarted",
	"BowEntersWaterfall",
	"HullInsideCurtain",
	"SternClearsWaterfall",
	"WorldReveal",
	"NormalSailing",
}
check(type(ShipConfig.Intro.states) == "table", "Intro.states exists")
check(#ShipConfig.Intro.states == #expectedStates, "Intro.states count")
for i, name in ipairs(expectedStates) do
	check(ShipConfig.Intro.states[i] == name, "Intro.states[" .. i .. "] == " .. name)
end
check(ShipConfig.Intro.IdleDelay == 0.8, "IdleDelay 0.8")
check(ShipConfig.Intro.ReadyFallbackDelay == 8.0, "ReadyFallbackDelay 8")
check(ShipConfig.Intro.CurtainDragDuration == 0.4, "CurtainDragDuration 0.4")

-- 2. Intro timing math: spawn z 398, bow local z -28 (world 370), gate z 270.
local spawnZ = ShipConfig.Intro.Spawn.Z
local gateZ = ShipConfig.Intro.Gate.Z
local bowLocalZ = -28
local speed = ShipConfig.Intro.IntroSpeed
check(spawnZ == 398 and gateZ == 270 and speed == 16.5, "intro constants")
local distance = math.abs(spawnZ + bowLocalZ - gateZ)
check(distance == 100, "bow distance to gate == 100")
local travel = ShipConfig.expectedBowContactTime(spawnZ, bowLocalZ, gateZ, speed)
approx(travel, 100 / 16.5, 1e-9, "bow contact time")
check(travel >= 5.0 and travel <= 7.0, "bow contact time in 5..7 s")
check(math.abs(travel - 6.06) < 0.01, "bow contact ~6.06 s")
check(ShipConfig.Intro.BowContactTime == 6.0, "BowContactTime config 6.0")

-- 3. Gate plane geometry: plane (-420,0,270), outward normal (0,0,-1).
local gatePoint = Vector3.new(-420, 0, 270)
local gateNormal = Vector3.new(0, 0, -1)
local bowStart = Vector3.new(-420, 0.5, 370)
local sternStart = Vector3.new(-420, 0.5, 426)
approx(Crossing.signedDistance(bowStart, gatePoint, gateNormal), -100, 1e-9, "bow start signed distance")
approx(Crossing.signedDistance(sternStart, gatePoint, gateNormal), -156, 1e-9, "stern start signed distance")
check(Crossing.signedDistance(Vector3.new(-420, 0, 269), gatePoint, gateNormal) > 0, "outside is positive")

local crossing = Crossing.new({
	planePoint = gatePoint,
	planeNormal = gateNormal,
	sternClearMargin = ShipConfig.Waterfall.SternClearMargin,
})
check(crossing.sternClearMargin == 3, "sternClearMargin 3")

local function step(bowZ, sternZ)
	return crossing:update(Vector3.new(-420, 0.5, bowZ), Vector3.new(-420, 0.5, sternZ))
end

local r
r = step(370, 426)
check(r.bowCrossed == false and r.sternCleared == false and r.hullReported == false, "inside cave idle")
r = step(272, 328)
check(r.bowCrossed == false, "bow not yet crossed at z=272")
r = step(269, 325)
check(r.bowCrossed == true, "bow crossed at z=269")
check(r.hullReported == true, "hull entered once bow crossed")
check(r.insideHull == true, "insideHull true")
check(r.sternCleared == false, "stern not cleared yet")
r = step(260, 316)
check(r.bowCrossed == false, "bow crossing is one-shot")
check(r.hullReported == false, "hull report is one-shot")
check(r.sternCleared == false, "stern still inside (signed -46)")
-- Stern signed distance >= 3 -> z <= 267 (normal -Z).
r = step(240, 268)
check(r.sternCleared == false, "stern signed -2 not yet cleared")
r = step(239, 267)
check(r.sternCleared == true, "stern cleared at signed +3")
check(r.insideHull == false, "hull no longer inside after stern clear")
r = step(230, 258)
check(r.sternCleared == false, "stern clear is one-shot")

-- 4. Velocities / seconds math sanity: 16.5 studs/s covers 100 studs in 6.06 s.
local travelled = speed * 6.0
check(travelled == 99.0, "16.5 * 6 = 99 studs")
approx((100 - travelled) / speed, 0.060606, 1e-5, "remaining time after 6 s")

-- 5. Crew / camera / hud tuning sanity.
check(ShipConfig.Ship.MaxCrew == 4, "MaxCrew 4")
check(ShipConfig.Ship.SeatOrder[1] == "Helm", "SeatOrder starts at Helm")
check(ShipConfig.Crew.JumpHeight == 7.32, "JumpHeight 7.32")
check(ShipConfig.Camera.BaseFOV == 68 and ShipConfig.Camera.WaterfallFOV == 76, "FOV 68->76")
check(ShipConfig.Stability.HeelDangerDeg == 28, "Heel danger 28 deg")

print(string.format("Ship intro pure checks: OK (%d assertions)", passed))
print("ALL SHIP-INTRO CHECKS PASSED")
