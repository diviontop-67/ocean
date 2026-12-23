-- Pure Lune validation for WaterLensDroplets exposure, ambient spawn envelope
-- and wind projection (no Roblox runtime required).
-- Run: lune run tests/test_lens_exposure.luau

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

-- Contract surface -----------------------------------------------------------
check(type(Lens.computeExposure) == "function", "computeExposure exported")
check(type(Lens.computeSpawnRate) == "function", "computeSpawnRate exported")
check(type(Lens.computeSpawnProbability) == "function", "computeSpawnProbability exported")
check(type(Lens.computeWindProjection) == "function", "computeWindProjection exported")
check(type(Lens.stepUnderwaterHysteresis) == "function", "stepUnderwaterHysteresis exported")
check(type(Lens.computeIndoorFactor) == "function", "computeIndoorFactor exported")
check(type(Lens.setEnvironment) == "function", "setEnvironment facade")
check(type(Lens.onSurfaceSplash) == "function", "onSurfaceSplash facade")
check(type(Lens.getController) == "function", "getController facade")
check(type(Lens.Controller) == "table" and type(Lens.Controller.setEnvironment) == "function", "Controller:setEnvironment")
check(type(Lens.Controller.onSurfaceSplash) == "function", "Controller:onSurfaceSplash")

local expectedScenarios = {
	"RainLight",
	"RainHeavy",
	"SplashMedium",
	"SplashStrong",
	"Sheltered",
	"DryClear",
	"UnderwaterClear",
}
local scenarioSet = {}
for _, name in ipairs(Lens.Scenarios or {}) do
	scenarioSet[name] = true
end
for _, name in ipairs(expectedScenarios) do
	check(scenarioSet[name] == true, "scenario listed: " .. name)
end

-- Exposure envelope ----------------------------------------------------------
local exp = Lens.computeExposure
check(exp(0, 1.5, 0, false) == 0, "dry (rainFactor 0) -> 0")
check(exp(1, 0, 0, false) == 0, "no rain intensity -> 0")
check(exp(1, 1.5, 0, true) == 0, "underwater -> 0")
check(exp(1, 1.5, 1, false) == 0, "full shelter -> 0")
check(exp(1, 1.5, 1.5, false) == 0, "shelter > 1 clamped -> 0")
check(exp(-1, 1.5, 0, false) == 0, "negative rainFactor clamped -> 0")
check(exp(1, -2, 0, false) == 0, "negative intensity clamped -> 0")
check(exp(1, 1, 0, false) > 0.95, "full storm in the open near 1")
check(exp(1, 1.45, 0, false) <= 1 and exp(1, 1.45, 0, false) >= 0.95, "heavy rain clamps near 1")
check(exp(0.35, 0.5, 0, false) > 0.1 and exp(0.35, 0.5, 0, false) < 0.5, "light rain is moderate")

local halfShelter = exp(1, 1, 0.5, false)
local noShelter = exp(1, 1, 0, false)
check(halfShelter > 0 and halfShelter < noShelter, "partial shelter reduces exposure")
check(near(halfShelter, noShelter * 0.5, 1e-6), "shelter scales exposure linearly")
check(exp(0.5, 1, 0, false) < exp(1, 1, 0, false), "rainFactor monotonic")
check(exp(1, 0.5, 0, false) < exp(1, 1, 0, false), "rainIntensity monotonic below 1")
check(exp(1, 1, 0.25, false) < exp(1, 1, 0.1, false), "shelter monotonic decreasing")
check(exp(0, 0, 0, false) == 0 and exp(0, 0, 1, true) == 0, "clear dry zero")

-- Sanitization: NaN / inf never poison the envelope.
local nan = 0 / 0
check(exp(nan, 1, 0, false) == 0, "NaN rainFactor sanitized")
check(exp(1, nan, 0, false) == 0, "NaN intensity sanitized")
check(exp(1, 1, nan, false) == noShelter, "NaN shelter treated as 0")
check(exp(1, math.huge, 0, false) <= 1, "inf intensity clamped")
check(exp(1, 1, -math.huge, false) <= 1, "inf shelter clamped")

-- Ambient spawn cadence & envelope ------------------------------------------
local AMB = Lens.Ambient
check(type(AMB) == "table", "Ambient constants exposed")
check(AMB.Interval >= 0.1 and AMB.Interval <= 0.2, "ambient cadence in 5-10 Hz band")
local rate0 = Lens.computeSpawnRate(0)
local rateFull = Lens.computeSpawnRate(1)
check(rate0 == 0, "spawn rate 0 at zero exposure")
check(rateFull >= 2 and rateFull <= 3, "spawn rate at full exposure in 2-3 /s")
check(Lens.computeSpawnRate(0.5) > 0 and Lens.computeSpawnRate(0.5) < rateFull, "spawn rate monotonic")
check(Lens.computeSpawnRate(-1) == 0 and Lens.computeSpawnRate(2) == rateFull, "spawn rate clamps exposure")
local pFull = Lens.computeSpawnProbability(1, AMB.Interval)
check(pFull >= 0 and pFull <= 1, "spawn probability bounded 0..1")
check(pFull > 0, "full exposure spawns")
check(near(pFull / AMB.Interval, rateFull, 1e-6), "probability/interval equals spawn rate")
check(Lens.computeSpawnProbability(0, AMB.Interval) == 0, "zero exposure never spawns")
check(Lens.computeSpawnProbability(1, 10) == 1, "long interval probability capped at 1")
-- Expected spawns per second over 5-10 Hz ticks stays within 2-3/s.
local expectedPerSecond = 0
local ticks = 64
for _ = 1, ticks do
	expectedPerSecond += Lens.computeSpawnProbability(1, AMB.Interval)
end
expectedPerSecond /= (ticks * AMB.Interval)
check(expectedPerSecond >= 2 and expectedPerSecond <= 3, "expected spawns/s within 2-3 envelope")
-- Underwater/sheltered/dry exposures produce exactly zero spawn probability.
check(Lens.computeSpawnProbability(exp(1, 1.5, 0, true), AMB.Interval) == 0, "underwater spawn probability 0")
check(Lens.computeSpawnProbability(exp(1, 1.5, 1, false), AMB.Interval) == 0, "sheltered spawn probability 0")
check(Lens.computeSpawnProbability(exp(0, 1.5, 0, false), AMB.Interval) == 0, "dry spawn probability 0")

-- Wind projection to camera screen axes -------------------------------------
local identity = CFrame.new(0, 0, 0)
local wind = Vector3.new(22, 0, 0)
local proj = Lens.computeWindProjection(wind, identity, AMB.MaxWindDrift)
check(near(proj.X, 22 * AMB.WindScale, 1e-6), "wind along camera right -> +x screen drift")
check(near(proj.Y, 0, 1e-6), "horizontal wind has no vertical screen drift at identity")

local windZ = Vector3.new(0, 0, -30)
local projZ = Lens.computeWindProjection(windZ, identity, AMB.MaxWindDrift)
check(near(projZ.X, 0, 1e-6), "wind along view axis has no lateral drift")
check(near(projZ.Y, 0, 1e-6), "wind along view axis has no vertical drift")

local windUp = Vector3.new(0, 20, 0)
local projUp = Lens.computeWindProjection(windUp, identity, AMB.MaxWindDrift)
check(projUp.Y < 0, "upward world wind drifts screen up (negative y)")

local opp = Lens.computeWindProjection(Vector3.new(-22, 0, 0), identity, AMB.MaxWindDrift)
check(opp.X < 0 and near(opp.X, -proj.X, 1e-6), "opposite wind flips sign")

-- Clamp: strong wind never exceeds maxDrift magnitude.
local gale = Lens.computeWindProjection(Vector3.new(5000, 0, -3000), identity, AMB.MaxWindDrift)
check(gale.Magnitude <= AMB.MaxWindDrift + 1e-6, "wind drift clamped to default max")
check(near(gale.Magnitude, AMB.MaxWindDrift, 1e-5), "unclamped gale reaches clamp")
local tinyMax = Lens.computeWindProjection(Vector3.new(100, 0, 0), identity, 0.05)
check(tinyMax.Magnitude <= 0.05 + 1e-6 and near(tinyMax.Magnitude, 0.05, 1e-5), "custom clamp respected")
local zeroMax = Lens.computeWindProjection(Vector3.new(100, 0, 0), identity, 0)
check(zeroMax.Magnitude == 0, "zero clamp yields zero drift")

-- Camera rotation projects onto the rotated screen axes.
local turned = CFrame.lookAt(Vector3.new(0, 0, 0), Vector3.new(1, 0, 0))
local turnedProj = Lens.computeWindProjection(Vector3.new(22, 0, 0), turned, AMB.MaxWindDrift)
check(near(turnedProj.Magnitude, 0, 1e-5), "wind along rotated view axis projects to zero")
local turnedSide = Lens.computeWindProjection(Vector3.new(0, 0, -22), turned, AMB.MaxWindDrift)
check(math.abs(turnedSide.X) > 0.01, "wind perpendicular to rotated view maps to screen x")

-- Invalid input is safe.
check(Lens.computeWindProjection(nil, identity, 0.18).Magnitude == 0, "nil wind -> zero drift")
check(Lens.computeWindProjection(wind, nil, 0.18).Magnitude == 0, "nil camera -> zero drift")
check(Lens.computeWindProjection(42, identity, 0.18).Magnitude == 0, "non-vector wind -> zero drift")

print(string.format("test_lens_exposure: %d passed, %d failed", passed, failed))
if failed > 0 then
	error(string.format("%d lens exposure checks failed", failed))
end
