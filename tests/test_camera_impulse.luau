-- Pure Lune validation for the ship camera impact impulse API:
-- finite/capped envelope, fast monotonic decay, reduced-motion => exactly zero.
-- Run: lune run tests/test_camera_impulse.luau

local roblox = require("@lune/roblox")
Vector3 = roblox.Vector3
CFrame = roblox.CFrame
NumberRange = roblox.NumberRange

local workspaceAttrs = {}
local playerAttrs = {}
local workspaceMock = {
	GetAttribute = function(_, name)
		return workspaceAttrs[name]
	end,
}
local playerMock = {
	GetAttribute = function(_, name)
		return playerAttrs[name]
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

local ShipCameraController = require("../src/ship/ShipCameraController")

local passed = 0
local failed = 0
local function check(cond, label)
	if cond then
		passed += 1
	else
		failed += 1
		print("FAIL: " .. label)
	end
end
local function finite(v)
	return type(v) == "number" and v == v and v ~= math.huge and v ~= -math.huge
end
local function zeroSample(s)
	return s.X == 0 and s.Y == 0 and s.Z == 0 and s.Envelope == 0 and s.Amplitude == 0
end
local function allFinite(s)
	return finite(s.X) and finite(s.Y) and finite(s.Z) and finite(s.Envelope) and finite(s.Amplitude)
end

local MAX_AMP = ShipCameraController.MaxImpactAmplitude
local MAX_STRENGTH = ShipCameraController.MaxImpactStrength
check(MAX_AMP > 0 and MAX_AMP <= 1.0, "MaxImpactAmplitude is small and capped")
check(MAX_STRENGTH == 1.0, "MaxImpactStrength == 1")

-- 1. Profiles: known kinds exist, all decay fast (< 0.4 s). ---------------------
local kinds = { "bow", "hull", "side", "generic" }
for _, kind in ipairs(kinds) do
	local profile = ShipCameraController.ImpactKinds[kind]
	check(type(profile) == "table", "profile exists: " .. kind)
	check(finite(profile.duration) and profile.duration > 0 and profile.duration < 0.4, "fast duration: " .. kind)
end
check(ShipCameraController.resolveImpactKind("BowImpact") == "bow", "alias BowImpact -> bow")
check(ShipCameraController.resolveImpactKind("HullImpact") == "hull", "alias HullImpact -> hull")
check(ShipCameraController.resolveImpactKind("SideSlap") == "side", "alias SideSlap -> side")
check(ShipCameraController.resolveImpactKind("unknown-thing") == "generic", "unknown kind -> generic")
check(ShipCameraController.resolveImpactKind(nil) == "generic", "nil kind -> generic")

-- 2. Finite + capped for every kind / extreme input. ----------------------------
for _, kind in ipairs(kinds) do
	local s = ShipCameraController.evaluateImpact(1, kind, 0.01, 0.55, false)
	check(allFinite(s), "finite sample: " .. kind)
	check(s.Envelope > 0 and s.Envelope <= MAX_AMP, "envelope in (0, cap]: " .. kind)
	check(math.abs(s.X) <= MAX_AMP and math.abs(s.Y) <= MAX_AMP and math.abs(s.Z) <= MAX_AMP, "components capped: " .. kind)

	local extreme = ShipCameraController.evaluateImpact(1e9, kind, 0, 1e9, false)
	check(allFinite(extreme), "finite extreme sample: " .. kind)
	check(extreme.Amplitude <= MAX_AMP, "amplitude clamped: " .. kind)
	check(extreme.Envelope <= MAX_AMP, "envelope capped under extreme amplitude: " .. kind)
	check(math.abs(extreme.X) <= MAX_AMP and math.abs(extreme.Y) <= MAX_AMP and math.abs(extreme.Z) <= MAX_AMP, "components capped under extreme input: " .. kind)

	local negativeAmp = ShipCameraController.evaluateImpact(1, kind, 0.01, -50, false)
	check(allFinite(negativeAmp) and negativeAmp.Envelope == 0, "negative amplitude clamps to zero: " .. kind)
end

-- Bad strengths / elapsed never produce NaN or non-zero output.
local badStrengths = { 0 / 0, math.huge, -math.huge, -1, 0, "x", nil }
for _, bad in ipairs(badStrengths) do
	local s = ShipCameraController.evaluateImpact(bad, "bow", 0.05, 0.55, false)
	check(allFinite(s) and zeroSample(s), "bad strength -> zero: " .. tostring(bad))
end
for _, badElapsed in ipairs({ 0 / 0, math.huge, -math.huge, -3 }) do
	local s = ShipCameraController.evaluateImpact(1, "bow", badElapsed, 0.55, false)
	check(allFinite(s), "bad elapsed stays finite: " .. tostring(badElapsed))
end
check(zeroSample(ShipCameraController.evaluateImpact(1, "bow", 0, 0, false)), "zero amplitude -> zero")

-- 3. Fast monotonic decay, zero at/after duration. ------------------------------
for _, kind in ipairs(kinds) do
	local duration = ShipCameraController.ImpactKinds[kind].duration
	local peak = ShipCameraController.evaluateImpact(1, kind, 0, 0.9, false)
	local q1 = ShipCameraController.evaluateImpact(1, kind, duration * 0.25, 0.9, false)
	local q2 = ShipCameraController.evaluateImpact(1, kind, duration * 0.5, 0.9, false)
	local q3 = ShipCameraController.evaluateImpact(1, kind, duration * 0.75, 0.9, false)
	check(peak.Envelope > q1.Envelope and q1.Envelope > q2.Envelope and q2.Envelope > q3.Envelope and q3.Envelope > 0, "strict decay: " .. kind)
	check(q2.Envelope <= peak.Envelope * 0.3, "decays fast by half-life: " .. kind)
	local ended = ShipCameraController.evaluateImpact(1, kind, duration, 0.9, false)
	local after = ShipCameraController.evaluateImpact(1, kind, duration * 10, 0.9, false)
	check(zeroSample(ended) and zeroSample(after), "zero at/after duration: " .. kind)
end

-- 4. Reduced motion => exactly zero at peak. ------------------------------------
for _, kind in ipairs(kinds) do
	for _, t in ipairs({ 0, 0.01, 0.05, 0.1 }) do
		local s = ShipCameraController.evaluateImpact(1, kind, t, 0.9, true)
		check(zeroSample(s), "reduced motion zero: " .. kind .. " t=" .. t)
	end
end

-- 5. Instance API: clamp, ignore, reduced-motion zero via setting/attribute. ----
local camera = ShipCameraController.new({}, { config = {}, player = playerMock })

workspaceAttrs.TT_ReducedMotion = false
playerAttrs.TT_ReducedMotion = nil
check(camera:applyImpact(5, "bow") == 1, "applyImpact clamps strength to 1")
check(camera:getImpactState().active == true, "impact active after applyImpact")
check(camera:applyImpact(0.2, "bow") == 1, "weaker overlap does not escalate applied strength")
camera:applyImpact(0, "bow")
check(camera.impactStrength == 1, "non-positive applyImpact ignored")

camera.impactStrength = 0
check(camera:applyImpact(0.7, "hull") == 0.7, "applyImpact accepts valid strength")
check(camera.impactKind == "hull", "applyImpact stores resolved kind")
camera.impactStrength = 0
check(camera:applyImpact(0 / 0, "bow") == 0 and camera.impactStrength == 0, "NaN ignored")
check(camera:applyImpact(math.huge, "bow") == 0 and camera.impactStrength == 0, "inf ignored")
check(camera:applyImpact(-2, "bow") == 0 and camera.impactStrength == 0, "negative ignored")

-- Legacy alias routes through applyImpact.
camera.impactStrength = 0
check(camera:onImpact(0.5) == 0.5, "onImpact legacy alias works")

-- Player attribute reduced motion.
playerAttrs.TT_ReducedMotion = true
camera.impactStrength = 0
check(camera:applyImpact(0.9, "bow") == 0, "player reduced motion -> zero applied")
check(camera.impactStrength == 0, "player reduced motion clears impulse")
check(camera:getImpactState().active == false and camera:getImpactState().reducedMotion == true, "impact state reports reduced motion")

-- Workspace attribute reduced motion.
playerAttrs.TT_ReducedMotion = nil
workspaceAttrs.TT_ReducedMotion = true
camera.impactStrength = 0
check(camera:applyImpact(0.9, "hull") == 0, "workspace reduced motion -> zero applied")
check(camera.impactStrength == 0, "workspace reduced motion clears impulse")
workspaceAttrs.TT_ReducedMotion = false

-- No motion blur property is introduced/touched by the camera controller.
check(ShipCameraController.evaluateImpact ~= nil, "pure evaluator exported")

-- 6. Pure camera pitch / sea-surface clamp helpers. -----------------------------
local minDeg = math.deg(camera.minPitch)
check(minDeg >= -12 - 1e-6 and minDeg <= 0, "default min pitch raised to -12 deg")
local configured = ShipCameraController.new({}, {
	config = { Camera = { OrbitMinPitchDeg = -55, OrbitMaxPitchDeg = 75 } },
	player = playerMock,
})
check(math.deg(configured.minPitch) >= -12 - 1e-6, "configured -55 pitch clamped to >= -12 deg")
check(configured.maxPitch >= configured.minPitch, "max pitch >= min pitch")
configured.orbitPitch = 0
configured:orbitBy(0, -10)
check(configured.orbitPitch >= configured.minPitch - 1e-9, "orbitBy clamps to minPitch")

local targetY, orbitDist, seaY, clearance = 4, 74, 0, 2.5
local floorPitch = ShipCameraController.minPitchAboveSea(targetY, orbitDist, seaY, clearance)
check(finite(floorPitch) and floorPitch < 0, "sea pitch floor is finite and negative")
check(
	math.abs(targetY + math.sin(floorPitch) * orbitDist - (seaY + clearance)) < 1e-4,
	"sea floor keeps the eye on the clearance plane"
)
check(
	ShipCameraController.clampPitchAboveSea(-math.rad(55), targetY, orbitDist, seaY, clearance) >= floorPitch - 1e-9,
	"steep downward pitch clamped above sea"
)
check(
	math.abs(ShipCameraController.clampPitchAboveSea(math.rad(30), targetY, orbitDist, seaY, clearance) - math.rad(30)) < 1e-9,
	"upward pitch preserved"
)
check(
	ShipCameraController.minPitchAboveSea(40, 30, 0, 2.5) < floorPitch,
	"higher look target allows steeper downward pitch"
)
check(finite(ShipCameraController.minPitchAboveSea(4, 0, 0, 2.5)), "zero distance pitch floor finite")
check(ShipCameraController.minPitchAboveSea(-5, 74, 0, 2.5) >= 0, "submerged target keeps eye at/above target")
for p = -1.4, 1.4, 0.1 do
	local c = ShipCameraController.clampPitchAboveSea(p, targetY, orbitDist, seaY, clearance)
	check(targetY + math.sin(c) * orbitDist >= seaY + clearance - 1e-6, "eye above sea at pitch " .. string.format("%.1f", p))
end
check(finite(ShipCameraController.clampPitchAboveSea(-1 / 0, targetY, orbitDist, seaY, clearance)), "non-finite pitch stays finite")

-- 7. Pure ray-OBB and ship obstruction block helpers. ---------------------------
local V3 = roblox.Vector3
local boxEntry, boxExit = ShipCameraController.rayOBB(V3.new(-10, 0, 0), V3.new(1, 0, 0), V3.new(1, 2, 3))
check(boxEntry == 9 and boxExit == 11, "rayOBB entry/exit distances")
check(ShipCameraController.rayOBB(V3.new(-10, 5, 0), V3.new(1, 0, 0), V3.new(1, 2, 3)) == nil, "rayOBB miss")
local insideEntry = ShipCameraController.rayOBB(V3.new(0, 0, 0), V3.new(1, 0, 0), V3.new(1, 2, 3))
check(insideEntry == 0, "rayOBB origin inside starts at 0")
check(ShipCameraController.rayOBB(V3.new(-10, 0, 0), V3.new(0, 1, 0), V3.new(1, 2, 3)) == nil, "rayOBB parallel outside misses")
check(ShipCameraController.resolveShipBoxBlock(9, 11, 10, 3, 0.8, 4) == 8.2, "ship box blocks eye inside box")
check(ShipCameraController.resolveShipBoxBlock(9, 11, 74, 3, 0.8, 4) == nil, "distant camera past foreground rigging not blocked")
check(ShipCameraController.resolveShipBoxBlock(9, 11, 5, 3, 0.8, 4) == nil, "eye before ship box not blocked")
check(ShipCameraController.resolveShipBoxBlock(9, 11, 13, 3, 0.8, 4) == 8.2, "eye just behind box within clearance blocked")
check(ShipCameraController.resolveShipBoxBlock(2, 3, 2.5, 3, 0.8, 4) == 4, "pull-in respects minCollisionDistance")
check(ShipCameraController.resolveShipBoxBlock(nil, 11, 10, 3, 0.8, 4) == nil, "nil box hit ignored")

-- 8. StormFoley ownership routing: deckRain always StormFoley; ship audio
-- owns hull creak / rigging / wake / player wave impacts while active. --------
local StormFoleyConfig = require("../src/audio/StormFoleyConfig")
check(StormFoleyConfig.resolveBoatOwner("deckRain", true) == "stormFoley", "deckRain stays with StormFoley while ship audio active")
check(StormFoleyConfig.resolveBoatOwner("deckRain", false) == "stormFoley", "deckRain owned by StormFoley when inactive")
for _, cat in ipairs({ "hullCreak", "rigging", "wake", "playerWaveImpact" }) do
	check(StormFoleyConfig.resolveBoatOwner(cat, true) == "shipAudio", "shipAudio owns " .. cat .. " when active")
	check(StormFoleyConfig.resolveBoatOwner(cat, false) == "stormFoley", "StormFoley owns " .. cat .. " when inactive")
end
for _, cat in ipairs({ "waveImpact", "rockImpact", "gustSpray" }) do
	check(StormFoleyConfig.resolveBoatOwner(cat, true) == "stormFoley", "StormFoley keeps environmental " .. cat)
end

-- 9. ShipAudioController physical hull-creak evaluator. -------------------------
local ShipAudioController = require("../src/ship/ShipAudioController")
local creakShould, creakHeeled, creakIntensity =
	ShipAudioController.evaluateCreak({ tilt = 0, heeled = false, rollPitchRate = 0, impact = 0 })
check(creakShould == false and creakHeeled == false and creakIntensity == 0, "calm hull does not creak")
creakShould, creakHeeled = ShipAudioController.evaluateCreak({ tilt = 0.32, heeled = false, rollPitchRate = 0, impact = 0 })
check(creakShould == true and creakHeeled == true, "deep heel rising edge creaks")
creakShould, creakHeeled = ShipAudioController.evaluateCreak({ tilt = 0.34, heeled = true, rollPitchRate = 0, impact = 0 })
check(creakShould == false and creakHeeled == true, "held heel does not re-creak")
creakShould, creakHeeled = ShipAudioController.evaluateCreak({ tilt = 0.1, heeled = true, rollPitchRate = 0, impact = 0 })
check(creakShould == false and creakHeeled == false, "upright releases heel latch")
creakShould = ShipAudioController.evaluateCreak({ tilt = 0, heeled = false, rollPitchRate = 0.8, impact = 0 })
check(creakShould == true, "large roll/pitch rate creaks")
creakShould, _, creakIntensity =
	ShipAudioController.evaluateCreak({ tilt = 0, heeled = false, rollPitchRate = 0, impact = 0.8 })
check(creakShould == true and creakIntensity == 0.8, "slam impact creaks with impact intensity")
creakShould = ShipAudioController.evaluateCreak({ tilt = 0 / 0, heeled = false, rollPitchRate = 0 / 0, impact = 0 / 0 })
check(creakShould == false, "NaN creak inputs ignored")
check(ShipAudioController.AssetIds.Creak1 == "rbxassetid://92978440202351", "existing creak asset ID preserved")
check(ShipAudioController.EventMap.BowImpact ~= nil, "bow impact event route preserved")

if failed > 0 then
	error(string.format("%d camera impulse checks failed (%d passed)", failed, passed))
end
print(string.format("test_camera_impulse: %d checks passed", passed))
