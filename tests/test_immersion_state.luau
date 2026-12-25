-- Pure Lune validation for immersion state helpers consumed by
-- StormOceanClient: underwater hysteresis and cave indoor factor.
-- Run: lune run tests/test_immersion_state.luau

local roblox = require("@lune/roblox")
Vector3 = roblox.Vector3
Vector2 = roblox.Vector2
CFrame = roblox.CFrame
Color3 = roblox.Color3

game = {
	GetService = function(_, name)
		if name == "RunService" then
			return { IsClient = function() return false end }
		end
		return {}
	end,
}
script = {}

local Lens = require("../src/client/WaterLensDroplets")
local TunnelEnvironment = require("../src/water/TunnelEnvironment")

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

local step = Lens.stepUnderwaterHysteresis
local indoor = Lens.computeIndoorFactor

-- Contract thresholds --------------------------------------------------------
local cfg = TunnelEnvironment.Config
check(cfg.Origin.X == -420 and cfg.Origin.Z == 470, "tunnel contract origin matches live config")
check(cfg.Length >= 200, "tunnel length extended")

-- Underwater hysteresis ------------------------------------------------------
-- Enter below surface - 0.25, exit above surface + 0.12, hold 0.10 s.
local SURFACE = 10.0

-- Shallow dip (depth 0.20 < enter 0.25) never enters even after a long hold.
local s = { underwater = false }
local under, depth = step(s, SURFACE, SURFACE - 0.20, 1.0)
check(under == false and s.underwater == false, "depth 0.20 does not enter underwater")
check(near(depth, 0.20, 1e-9), "returns camera depth = surface - camY")

-- Exactly at the enter threshold is not enough (strict > 0.25).
s = { underwater = false }
for _ = 1, 20 do
	under = step(s, SURFACE, SURFACE - 0.25, 0.05)
end
check(under == false, "depth exactly 0.25 does not enter")

-- Below threshold triggers only after the 0.10 s hold.
s = { underwater = false }
under = step(s, SURFACE, SURFACE - 0.251, 0.05)
check(under == false, "enter candidate not applied before hold")
under = step(s, SURFACE, SURFACE - 0.251, 0.049)
check(under == false, "enter candidate held 0.099s stays above water")
under = step(s, SURFACE, SURFACE - 0.251, 0.001)
check(under == true and s.underwater == true, "enters after 0.10s hold below surface-0.25")

-- Transient dip shorter than hold does not enter (chatter protection).
s = { underwater = false }
for _ = 1, 5 do
	step(s, SURFACE, SURFACE - 0.40, 0.016) -- 0.08 s total
end
for _ = 1, 30 do
	step(s, SURFACE, SURFACE - 0.10, 0.016)
end
check(s.underwater == false, "short 0.08s dip does not enter underwater")

-- Once underwater, small pop-ups (< +0.12 above surface) keep underwater.
s = { underwater = false }
for _ = 1, 20 do
	step(s, SURFACE, SURFACE - 0.40, 0.02)
end
check(s.underwater == true, "setup: underwater after hold")
for _ = 1, 100 do
	step(s, SURFACE, SURFACE + 0.10, 0.016)
end
check(s.underwater == true, "surface + 0.10 does not exit underwater")
check(step(s, SURFACE, SURFACE + 0.12, 2.0) == true, "surface + 0.12 (boundary) does not exit")

-- Above surface + 0.12 must be held 0.10s to exit.
s = { underwater = false }
for _ = 1, 20 do
	step(s, SURFACE, SURFACE - 0.40, 0.02)
end
under = step(s, SURFACE, SURFACE + 0.13, 0.05)
check(under == true, "exit candidate not applied before hold")
under = step(s, SURFACE, SURFACE + 0.13, 0.04)
check(under == true, "exit candidate held 0.09s still underwater")
under = step(s, SURFACE, SURFACE + 0.13, 0.02)
check(under == false and s.underwater == false, "exits after 0.10s above surface+0.12")

-- Oscillation around the enter threshold never flips (pending resets).
s = { underwater = false }
for i = 1, 60 do
	local camY = if i % 2 == 0 then SURFACE - 0.30 else SURFACE - 0.22
	step(s, SURFACE, camY, 0.016)
end
check(s.underwater == false, "oscillating near enter threshold stays above water")

-- Oscillation around the exit threshold never flips once underwater.
s = { underwater = true }
for i = 1, 60 do
	local camY = if i % 2 == 0 then SURFACE + 0.20 else SURFACE - 0.20
	step(s, SURFACE, camY, 0.016)
end
check(s.underwater == true, "oscillating near exit threshold stays underwater")

-- Zero dt / invalid numbers are safe.
s = { underwater = false }
under = step(s, SURFACE, SURFACE - 1.0, 0)
check(under == false, "zero dt does not advance hold")
s = { underwater = false }
under = step(s, 0 / 0, 0, 1.0)
check(under == false, "NaN surface does not enter")
local _, d2 = step({ underwater = false }, SURFACE, SURFACE - 2.0, 0.016)
check(near(d2, 2.0, 1e-9), "depth reported for deeper camera")

-- Indoor factor --------------------------------------------------------------
local tunnel = {
	origin = cfg.Origin,
	length = cfg.Length,
	clearWidth = cfg.ClearWidth,
	clearHeight = cfg.ClearHeight,
	axis = "-Z",
}
local ox, oz = cfg.Origin.X, cfg.Origin.Z
-- Deep inside the cave centreline (100 studs from rear, 3 studs above water).
local inside = indoor(Vector3.new(ox, 3, oz - cfg.Length * 0.5), tunnel)
check(near(inside, 1, 1e-6), "deep cave centre factor = 1 (got " .. tostring(inside) .. ")")

-- Outside the portal (ocean side, z < gate z = oz + PortalZ) is exterior.
local gateZ = oz + cfg.PortalZ
local outside = indoor(Vector3.new(ox, 3, gateZ - 8), tunnel)
check(outside == 0, "outside portal factor = 0")
local farOutside = indoor(Vector3.new(ox, 3, gateZ - 120), tunnel)
check(farOutside == 0, "far from cave factor = 0")

-- Portal transition is smooth (between 0 and 1 near gate plane).
local gatePlane = indoor(Vector3.new(ox, 3, gateZ), tunnel)
local justInside = indoor(Vector3.new(ox, 3, gateZ + 4), tunnel)
local justOutside = indoor(Vector3.new(ox, 3, gateZ - 4), tunnel)
check(gatePlane > 0 and gatePlane < 1, "portal plane partial factor")
check(justInside > gatePlane, "factor increases going into cave")
check(justOutside < gatePlane, "factor decreases going out to sea")
check(justOutside >= 0 and justInside <= 1, "portal transition within 0..1")

-- Lateral wall bounds (half width = ClearWidth / 2).
local wallEdge = indoor(Vector3.new(ox + cfg.ClearWidth * 0.5 + 6, 3, oz - 100), tunnel)
check(wallEdge == 0, "outside cave lateral bounds factor = 0")
local nearWall = indoor(Vector3.new(ox + cfg.ClearWidth * 0.5 - 4, 3, oz - 100), tunnel)
check(nearWall > 0 and nearWall <= 1, "near cave wall partial/inside factor")

-- Vertical bounds (floor at origin.Y, arch roof at ClearHeight).
local aboveRoof = indoor(Vector3.new(ox, cfg.ClearHeight + 20, oz - 100), tunnel)
check(aboveRoof == 0, "above cave arch factor = 0")
local belowFloor = indoor(Vector3.new(ox, cfg.Origin.Y - 20, oz - 100), tunnel)
check(belowFloor == 0, "below cave floor factor = 0")
local roofInside = indoor(Vector3.new(ox, cfg.ClearHeight - 6, oz - 100), tunnel)
check(roofInside > 0 and roofInside <= 1, "below arch roof remains indoor")

-- Rear closure bounds.
local behindRear = indoor(Vector3.new(ox, 3, oz + 12), tunnel)
check(behindRear == 0, "behind rear closure factor = 0")

-- Shelter mapping: indoor factor 1 fully suppresses lens exposure.
local exp = Lens.computeExposure(1, 1.5, inside, false)
check(exp == 0, "indoor shelter fully suppresses lens exposure")
check(Lens.computeExposure(1, 1.5, 0.5, false) > 0, "partial shelter still allows lens drops")

-- Invalid inputs are safe.
check(indoor(nil, tunnel) == 0, "nil camera position -> factor 0")
check(indoor(Vector3.new(0, 0, 0), nil) == 0, "nil tunnel -> factor 0")
check(indoor(Vector3.new(0, 0, 0), {}) == 0, "missing origin -> factor 0")

-- The real Tunnel model attribute shape computes an indoor factor.
local liveShape = {
	origin = Vector3.new(-420, 0, 470),
	length = tonumber(cfg.Length) or 200,
	clearWidth = tonumber(cfg.ClearWidth) or 34,
	clearHeight = tonumber(cfg.ClearHeight) or 58,
	axis = "-Z",
}
check(near(indoor(Vector3.new(-420, 4, 370), liveShape), 1, 1e-6), "live attribute shape inside = 1")

print(string.format("test_immersion_state: %d passed, %d failed", passed, failed))
if failed > 0 then
	error(string.format("%d immersion state checks failed", failed))
end

-- Appended: calibrated Extreme wind (with max gust) still clamps lens drift.
local Director = require("../src/storm/StormWeatherDirector")
local extremeWind = Director.Stages.Extreme.Wind * Director.WindTimeline.MaxGain
local extremeProj = Lens.computeWindProjection(extremeWind, CFrame.new(0, 0, 0), Lens.Ambient.MaxWindDrift)
check(extremeProj.Magnitude <= Lens.Ambient.MaxWindDrift + 1e-6, "extreme gust wind lens drift stays clamped")
check(Lens.computeWindProjection(Director.Stages.FullStorm.Wind, CFrame.new(0, 0, 0), Lens.Ambient.MaxWindDrift).Magnitude > 0,
	"calibrated FullStorm wind projects visible drift")
if failed > 0 then
	error(string.format("%d immersion state checks failed (append)", failed))
end
print(string.format("test_immersion_state append: OK (%d total assertions)", passed))
