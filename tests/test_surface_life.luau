-- Pure Lune validation for SurfaceLifeDirector scheduling and eligibility
-- (Rev2 master section 23/40.4-40.5, Rev3 section 40).
-- Run: C:/Users/divya/.rokit/tool-storage/lune-org/lune/0.11.0/lune.exe run tests/test_surface_life.luau

local Life = require("../src/client/SurfaceLifeDirector")
local Pure = Life.Pure

local passed, failed = 0, 0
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
local function finite(x)
	return type(x) == "number" and x == x and x ~= math.huge and x ~= -math.huge
end

check(type(Pure) == "table", "Pure helpers exported")
check(type(Pure.sightingSchedule) == "function", "sightingSchedule exported")
check(type(Pure.canSpawn) == "function", "canSpawn exported")
check(type(Pure.whaleStage) == "function", "whaleStage exported")
check(type(Pure.flockFormation) == "function", "flockFormation exported")

-- Deterministic seeding / random ranges
check(Pure.hashSeed("voyage-abc") == Pure.hashSeed("voyage-abc"), "hashSeed deterministic string")
check(Pure.hashSeed("voyage-abc") ~= Pure.hashSeed("voyage-abd"), "hashSeed distinguishes strings")
check(Pure.hashSeed(12345) == Pure.hashSeed(12345), "hashSeed deterministic number")
check(Pure.hashSeed("") >= 1 and Pure.hashSeed("") < 2147483647, "hashSeed bounded")
local a1, s1 = Pure.nextRandom(99, 10, 20)
local a2, s2 = Pure.nextRandom(99, 10, 20)
check(a1 == a2 and s1 == s2, "nextRandom deterministic")
check(a1 >= 10 and a1 <= 20, "nextRandom range respected")
local b1, _ = Pure.nextRandom(s1, 10, 20)
check(b1 >= 10 and b1 <= 20, "nextRandom chain bounded")
local c1, _ = Pure.nextRandom(7, 5, 5)
check(c1 == 5, "degenerate range returns bound")

-- Sighting schedule: deterministic, bounded, ordered first-cue prelude
local sch1 = Pure.sightingSchedule("session-1")
local sch2 = Pure.sightingSchedule("session-1")
check(sch1.Gull == sch2.Gull and sch1.Timber == sch2.Timber and sch1.Whale == sch2.Whale and sch1.Schooner == sch2.Schooner, "schedule deterministic")
check(sch1.Gull >= 22 and sch1.Gull <= 44, "gull first cue in 22-44s")
check(sch1.Timber >= 55 and sch1.Timber <= 95, "timber first cue in 55-95s")
check(sch1.Petrel >= 120 and sch1.Petrel <= 220, "petrel first cue in 120-220s")
check(sch1.Gannet >= 150 and sch1.Gannet <= 260, "gannet first cue in 150-260s")
check(sch1.Whale >= 300 and sch1.Whale <= 500, "whale first cue is rare/distant")
check(sch1.Schooner >= 380 and sch1.Schooner <= 740, "schooner first cue is very rare")
check(sch1.Whale > sch1.Gull and sch1.Schooner > sch1.Whale, "pacing escalates from common to rare")
check(Pure.sightingSchedule("session-2").Gull ~= sch1.Gull, "different voyage session changes schedule")

-- Spawn eligibility gate
local base = {
	Phase = "ActiveVoyage",
	CameraUnderwater = false,
	CameraInCave = false,
	MonsterActive = false,
	ActiveCount = 0,
	Cap = 1,
	Now = 100,
	NextAt = 50,
	TemplateAvailable = true,
	FallbackAllowed = false,
}
local function with(overrides)
	local t = {}
	for k, v in pairs(base) do
		t[k] = v
	end
	for k, v in pairs(overrides or {}) do
		t[k] = v
	end
	return t
end
check(Pure.canSpawn("Bird", base) == true, "eligible spawn allowed")
local cases = {
	{ { Phase = "TunnelPreparation" }, "InactivePhase", "tunnel phase blocked" },
	{ { Phase = "ReturningToTunnel" }, "InactivePhase", "return phase blocked" },
	{ { CameraUnderwater = true }, "Underwater", "underwater camera blocks life" },
	{ { CameraInCave = true }, "InCave", "cave camera blocks life" },
	{ { MonsterActive = true }, "MonsterActive", "monster reveal excludes life" },
	{ { ActiveCount = 1 }, "CapReached", "active cap enforced" },
	{ { Now = 20, NextAt = 50 }, "Cooldown", "cooldown enforced" },
	{ { TemplateAvailable = false, FallbackAllowed = false }, "TemplateMissing", "missing hero template blocked" },
}
for _, case in ipairs(cases) do
	local ok, reason = Pure.canSpawn("Test", with(case[1]))
	check(ok == false and reason == case[2], case[3])
end
local nilPhaseCtx = with({})
nilPhaseCtx.Phase = nil
check(Pure.canSpawn("Test", nilPhaseCtx) == false, "nil phase blocked")
check(select(2, Pure.canSpawn("Test", nilPhaseCtx)) == "InactivePhase", "nil phase reason InactivePhase")
local okFb, reasonFb = Pure.canSpawn("Bird", with({ TemplateAvailable = false, FallbackAllowed = true }))
check(okFb == false and reasonFb == "TemplateMissing", "missing cosmetic template blocked (no procedural fallback)")
local okMon, _ = Pure.canSpawn("Whale", with({ Phase = "MonsterEncounter", MonsterActive = false }))
check(okMon == true, "MonsterEncounter without active reveal permits ambient")
check(Pure.canSpawn("Whale", with({ Phase = "MonsterEncounter", MonsterActive = true })) == false, "active monster reveal blocks whale")
local okCap, _ = Pure.canSpawn("Bird", with({ ActiveCount = 1, Cap = 2 }))
check(okCap == true, "below cap allowed")

-- Bird bank and wing cycle bounded
for i = 0, 20 do
	local t = i * 0.63
	local bank = Pure.birdBank(t, i * 0.4)
	check(finite(bank) and bank >= -0.6 and bank <= 0.6, "bird bank bounded at " .. i)
	local flap = Pure.wingFlapAngle(t, i * 0.3)
	check(finite(flap) and flap >= 0 and flap <= 0.6, "wing flap angle bounded at " .. i)
end
check(near(Pure.birdBank(0 / 0, 1), Pure.birdBank(0, 1), 1e-9), "bird bank handles NaN elapsed")
check(near(Pure.wingFlapAngle(math.huge, 1), Pure.wingFlapAngle(0, 1), 1e-9), "wing flap handles infinite elapsed")

-- Whale surfacing sequence: rise -> blow -> dive -> done
local rise = Pure.whaleStage(1.0)
check(rise.Stage == "Rise" and rise.Visible == true and rise.Done == false, "whale rise stage")
check(rise.HeightOffset > -9 and rise.HeightOffset < -2, "whale rises toward surface")
local blow = Pure.whaleStage(4.8)
check(blow.Stage == "Blow" and blow.BlowActive == true and blow.Visible == true, "whale blow stage")
local dive = Pure.whaleStage(9.0)
check(dive.Stage == "Dive" and dive.HeightOffset < -2.6 and dive.BlowActive == false, "whale dive stage submerges")
local done = Pure.whaleStage(13.0)
check(done.Stage == "Done" and done.Done == true and done.Visible == false, "whale sequence ends cleanly")
check(Pure.whaleStage(0).Stage == "Rise" and Pure.whaleStage(-5).Stage == "Rise", "whale negative elapsed clamped")
check(Pure.whaleStage(9999).Done == true, "whale large elapsed clamps to Done")
check(Pure.whaleStage(0 / 0).Stage == "Rise", "whale NaN elapsed safe")

-- Flock formation deterministic, bounded, mobile count matches cap
local f6 = Pure.flockFormation(4242, 6, false)
local f6b = Pure.flockFormation(4242, 6, false)
check(#f6 == 6 and #f6b == 6, "flock formation count")
local same = true
for i = 1, #f6 do
	if not near(f6[i].Offset.X, f6b[i].Offset.X) or not near(f6[i].Offset.Z, f6b[i].Offset.Z) or not near(f6[i].Phase, f6b[i].Phase) then
		same = false
	end
	check(math.abs(f6[i].Offset.X) <= 6.2 and math.abs(f6[i].Offset.Y) <= 2.6 and math.abs(f6[i].Offset.Z) <= 5.4, "flock offset bounded " .. i)
	check(finite(f6[i].Phase), "flock phase finite " .. i)
end
check(same, "flock formation deterministic")
local f2 = Pure.flockFormation(4242, 2, true)
check(#f2 == 2 and f2[1].Scale == 0.9, "mobile formation count/scale")
local fClamped = Pure.flockFormation(4242, 99, false)
check(#fClamped == 8, "formation count clamped to 8")
check(Pure.flockFormation(1, 0, false)[1] ~= nil and #Pure.flockFormation(1, 0, false) == 1, "formation count minimum 1")

print(string.format("test_surface_life: %d passed, %d failed", passed, failed))
if failed > 0 then
	error(string.format("%d surface life checks failed", failed))
end
