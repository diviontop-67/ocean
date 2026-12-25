-- Pure Lune validation for voyage pacing config and deterministic schedules.
-- Run: lune run tests/test_voyage_pacing.luau

local VoyagePacingConfig = require("../src/gameplay_shared/VoyagePacingConfig")
local VoyageObjectiveCatalog = require("../src/gameplay_shared/VoyageObjectiveCatalog")

local passed, failed = 0, 0
local function check(cond, msg)
	if cond then
		passed += 1
	else
		failed += 1
		print("FAIL: " .. msg)
	end
end

local Pacing = VoyagePacingConfig

-- Authored tables --------------------------------------------------------------
local pacingOk, pacingErrors = Pacing.ValidatePacingTable(VoyageObjectiveCatalog.Order)
check(pacingOk and #pacingErrors == 0, "pacing table covers every objective")
for _, objectiveId in ipairs(VoyageObjectiveCatalog.Order) do
	local entry = Pacing.GetObjectivePacing(objectiveId)
	check(entry ~= nil, "pacing entry exists for " .. objectiveId)
	if entry ~= nil then
		check(entry.MinWindowSeconds >= Pacing.MinWindowSeconds, "window min floor respected for " .. objectiveId)
		check(entry.MaxWindowSeconds <= Pacing.MaxWindowSeconds, "window max ceiling respected for " .. objectiveId)
		check(entry.MinWindowSeconds <= entry.MaxWindowSeconds, "window range ordered for " .. objectiveId)
		check(entry.CooldownSeconds >= 1, "cooldown authored for " .. objectiveId)
		check(Pacing.GetIntensity(objectiveId) == entry.Intensity, "intensity helper matches table for " .. objectiveId)
	end
end
check(Pacing.GetObjectivePacing("MissingObjective") == nil, "unknown objective pacing returns nil")
check(Pacing.GetIntensity("MissingObjective") == nil, "unknown objective intensity returns nil")
check(Pacing.RollWindowSeconds(Pacing.CreateRng(1), "MissingObjective") == nil, "unknown objective window roll returns nil")
local missingCheckOk, missingErrors = Pacing.ValidatePacingTable({ "MissingObjective" })
check(not missingCheckOk and #missingErrors == 1, "missing pacing entry reported")

-- Input sanitization -----------------------------------------------------------
check(Pacing.SanitizeCrewSize(0) == 1, "crew size clamps low")
check(Pacing.SanitizeCrewSize(99) == 4, "crew size clamps high")
check(Pacing.SanitizeCrewSize(0 / 0) == 1, "NaN crew size defaults to one")
check(Pacing.SanitizeCrewSize(nil) == 1, "nil crew size defaults to one")
check(Pacing.SanitizeHullFraction(-1) == 0, "hull fraction clamps low")
check(Pacing.SanitizeHullFraction(2) == 1, "hull fraction clamps high")
check(Pacing.SanitizeHullFraction(0 / 0) == 1, "NaN hull fraction defaults to full hull")
check(Pacing.GetHullBand(1) == "Healthy", "full hull is Healthy")
check(Pacing.GetHullBand(0.75) == "Healthy", "safe hull threshold is Healthy")
check(Pacing.GetHullBand(0.5) == "Damaged", "mid hull is Damaged")
check(Pacing.GetHullBand(0.30) == "Critical", "critical hull threshold is Critical")

-- Deterministic seeded stream --------------------------------------------------
local rngA = Pacing.CreateRng(424242)
local rngB = Pacing.CreateRng(424242)
local sameSequence = true
for _ = 1, 16 do
	local a = rngA:NextNumber()
	local b = rngB:NextNumber()
	if a ~= b or a < 0 or a >= 1 then
		sameSequence = false
	end
end
check(sameSequence, "same seed produces identical bounded number stream")
local rngC = Pacing.CreateRng(7)
local rngD = Pacing.CreateRng(8)
check(rngC:NextNumber() ~= rngD:NextNumber(), "different seeds diverge")
local rngInt = Pacing.CreateRng(99)
local intsBounded = true
for _ = 1, 50 do
	local value = rngInt:NextInteger(3, 9)
	if value < 3 or value > 9 or value ~= math.floor(value) then
		intsBounded = false
	end
end
check(intsBounded, "NextInteger stays within inclusive integer bounds")
local rollA = Pacing.RollWindowSeconds(Pacing.CreateRng(1234), "WreckEvidence")
local rollB = Pacing.RollWindowSeconds(Pacing.CreateRng(1234), "WreckEvidence")
local wreckPacing = Pacing.GetObjectivePacing("WreckEvidence")
check(rollA == rollB, "window roll deterministic for same seed")
check(
	type(rollA) == "number"
		and rollA >= wreckPacing.MinWindowSeconds
		and rollA <= wreckPacing.MaxWindowSeconds
		and rollA == math.floor(rollA),
	"window roll stays inside authored bounds"
)
local nanRng = Pacing.CreateRng(0 / 0)
check(type(nanRng:NextNumber()) == "number", "NaN seed produces a working stream")

-- Quiet, cooldown and budget adaptivity ----------------------------------------
local quietCrew1Healthy = Pacing.EffectiveQuietSeconds(1, 1)
local quietCrew4Healthy = Pacing.EffectiveQuietSeconds(4, 1)
local quietCrew4Damaged = Pacing.EffectiveQuietSeconds(4, 0.5)
local quietCrew4Critical = Pacing.EffectiveQuietSeconds(4, 0.2)
check(quietCrew4Healthy < quietCrew1Healthy, "full crew shortens quiet period")
check(quietCrew4Damaged > quietCrew4Healthy, "damaged hull lengthens quiet period")
check(quietCrew4Critical > quietCrew4Damaged, "critical hull lengthens quiet period further")

local cooldownCrew1 = Pacing.EffectiveCooldown(120, 1, 1)
local cooldownCrew4 = Pacing.EffectiveCooldown(120, 4, 1)
local cooldownCritical = Pacing.EffectiveCooldown(120, 4, 0.2)
check(cooldownCrew4 < cooldownCrew1, "full crew shortens cooldown")
check(cooldownCritical > cooldownCrew4, "critical hull lengthens cooldown")
check(Pacing.EffectiveCooldownFor("WreckEvidence", 4, 1) == Pacing.EffectiveCooldown(150, 4, 1), "per-objective cooldown helper")
check(Pacing.EffectiveCooldownFor("MissingObjective", 4, 1) == nil, "unknown objective cooldown helper returns nil")

local budgetCrew1 = Pacing.EffectiveIntensityBudget(1, 1)
local budgetCrew4 = Pacing.EffectiveIntensityBudget(4, 1)
local budgetCrew4Damaged = Pacing.EffectiveIntensityBudget(4, 0.5)
local budgetCrew4Critical = Pacing.EffectiveIntensityBudget(4, 0.2)
check(budgetCrew4 > budgetCrew1, "full crew raises intensity budget")
check(budgetCrew4Critical < budgetCrew4Damaged and budgetCrew4Damaged < budgetCrew4, "damage lowers intensity budget")
check(budgetCrew4 == Pacing.MaxIntensityBudget, "max crew reaches intensity budget ceiling")
check(Pacing.EffectiveIntensityBudget(99, 1) == budgetCrew4, "oversized crew budget uses sanitized max crew")

-- State gating -----------------------------------------------------------------
local activeOk, activeReason = Pacing.CanSpawnInPhase("ActiveVoyage")
check(activeOk and activeReason == nil, "ActiveVoyage allows objective spawns")
for _, phase in ipairs({ "AwaitingValidatedPlayers", "TunnelPreparation", "Departing", "MonsterEncounter", "ReturningToTunnel", "Debrief", "RescuedAfterShipLoss", "Aborted", "Closed", "Bogus", "" }) do
	local ok = Pacing.CanSpawnInPhase(phase)
	check(not ok, "phase rejects objective spawns: " .. phase)
end
check(not Pacing.CanSpawnInPhase(nil), "nil phase rejects objective spawns")
local offerOk, offerReason = Pacing.CanOffer({ Phase = "ActiveVoyage", ActiveCount = 0, ActiveIntensity = 0, CrewSize = 4, HullFraction = 1 })
check(offerOk and offerReason == nil, "can offer in ActiveVoyage with open capacity")
check(not Pacing.CanOffer({ Phase = "Closed", ActiveCount = 0, ActiveIntensity = 0, CrewSize = 4, HullFraction = 1 }), "cannot offer in Closed phase")
check(not Pacing.CanOffer({ Phase = "TunnelPreparation", ActiveCount = 0, ActiveIntensity = 0, CrewSize = 4, HullFraction = 1 }), "cannot offer in TunnelPreparation")
check(not Pacing.CanOffer({ Phase = "MonsterEncounter", ActiveCount = 0, ActiveIntensity = 0, CrewSize = 4, HullFraction = 1 }), "cannot offer during MonsterEncounter")
check(not Pacing.CanOffer({ Phase = "ActiveVoyage", ActiveCount = Pacing.MaxConcurrentOffers, ActiveIntensity = 0, CrewSize = 4, HullFraction = 1 }), "concurrency limit blocks offer")
check(not Pacing.CanOffer({ Phase = "ActiveVoyage", ActiveCount = 0, ActiveIntensity = 99, CrewSize = 4, HullFraction = 1 }), "exhausted budget blocks offer")
check(not Pacing.CanOffer("bad"), "non-table offer context rejected")
check(Pacing.IsQuietNow(10, 15) == true, "before quiet end is quiet")
check(Pacing.IsQuietNow(15, 15) == false, "at quiet end quiet expires")
check(Pacing.IsQuietNow(20, 15) == false, "after quiet end is not quiet")

-- Deterministic schedule -------------------------------------------------------
local function sameEvents(a, b)
	if #a ~= #b then
		return false
	end
	for index = 1, #a do
		local left, right = a[index], b[index]
		if
			left.ObjectiveId ~= right.ObjectiveId
			or left.StartAt ~= right.StartAt
			or left.EndAt ~= right.EndAt
			or left.DurationSeconds ~= right.DurationSeconds
			or left.QuietUntil ~= right.QuietUntil
			or left.Intensity ~= right.Intensity
			or left.CooldownSeconds ~= right.CooldownSeconds
		then
			return false
		end
	end
	return true
end

local healthyOptions = { Phase = "ActiveVoyage", CrewSize = 4, HullFraction = 1, MaxEvents = 4 }
local scheduleA = Pacing.BuildSchedule(2024, healthyOptions)
local scheduleB = Pacing.BuildSchedule(2024, healthyOptions)
check(#scheduleA > 0, "healthy schedule produces events")
check(sameEvents(scheduleA, scheduleB), "same seed produces identical schedule")
local anySeedDiff = false
for seed = 1, 12 do
	local firstSchedule = Pacing.BuildSchedule(seed, healthyOptions)
	local secondSchedule = Pacing.BuildSchedule(seed, healthyOptions)
	check(sameEvents(firstSchedule, secondSchedule), "deterministic schedule for seed " .. seed)
	check(Pacing.WithinBudget(firstSchedule, 4, 1), "schedule stays within intensity budget for seed " .. seed)
	if not sameEvents(firstSchedule, scheduleA) then
		anySeedDiff = true
	end
end
check(anySeedDiff, "different seeds can produce different schedules")

local scheduledQuiet = Pacing.EffectiveQuietSeconds(4, 1)
local prevEvent = nil
local spacingOk = true
local durationOk = true
local cooldownOk = true
for _, event in ipairs(scheduleA) do
	local entry = Pacing.GetObjectivePacing(event.ObjectiveId)
	if entry == nil then
		durationOk = false
	else
		if
			event.DurationSeconds ~= event.EndAt - event.StartAt
			or event.DurationSeconds < entry.MinWindowSeconds
			or event.DurationSeconds > entry.MaxWindowSeconds
		then
			durationOk = false
		end
		if event.Intensity ~= entry.Intensity then
			durationOk = false
		end
		if event.CooldownSeconds ~= Pacing.EffectiveCooldown(entry.CooldownSeconds, 4, 1) then
			cooldownOk = false
		end
	end
	if event.QuietUntil ~= event.EndAt + scheduledQuiet then
		spacingOk = false
	end
	if prevEvent ~= nil then
		if event.StartAt < prevEvent.QuietUntil then
			spacingOk = false
		end
		if event.StartAt ~= prevEvent.QuietUntil then
			spacingOk = false
		end
	end
	prevEvent = event
end
check(durationOk, "scheduled durations and intensities match authored windows")
check(cooldownOk, "scheduled cooldowns reflect crew/hull adaptivity")
check(spacingOk, "scheduled events respect quiet gaps between completions")
check(scheduleA[1].StartAt == 0, "first event starts at zero by default")
local offsetSchedule = Pacing.BuildSchedule(2024, { Phase = "ActiveVoyage", CrewSize = 4, HullFraction = 1, MaxEvents = 2, StartAt = 10 })
check(#offsetSchedule > 0 and offsetSchedule[1].StartAt == 10, "StartAt option shifts the first event")

-- Adaptive schedules: hull damage spaces events out; crew increases budget ------
local criticalOptions = { Phase = "ActiveVoyage", CrewSize = 4, HullFraction = 0.2, MaxEvents = 4 }
local criticalSchedule = Pacing.BuildSchedule(2024, criticalOptions)
check(#criticalSchedule > 0, "critical hull schedule still produces safe events")
check(
	criticalSchedule[1].QuietUntil - criticalSchedule[1].EndAt > scheduleA[1].QuietUntil - scheduleA[1].EndAt,
	"critical hull schedule uses a longer quiet gap"
)
local soloSchedule = Pacing.BuildSchedule(2024, { Phase = "ActiveVoyage", CrewSize = 1, HullFraction = 1, MaxEvents = 8 })
local fullSchedule = Pacing.BuildSchedule(2024, { Phase = "ActiveVoyage", CrewSize = 4, HullFraction = 1, MaxEvents = 8 })
check(Pacing.WithinBudget(soloSchedule, 1, 1), "solo schedule respects solo budget")
check(Pacing.WithinBudget(fullSchedule, 4, 1), "full crew schedule respects full budget")
local soloIntensity, fullIntensity = 0, 0
for _, event in ipairs(soloSchedule) do
	soloIntensity += event.Intensity
end
for _, event in ipairs(fullSchedule) do
	fullIntensity += event.Intensity
end
check(fullIntensity > soloIntensity, "full crew schedule can spend more intensity budget")
check(#fullSchedule >= #soloSchedule, "full crew schedule has at least as many events")

-- Invalid states never spawn ---------------------------------------------------
for _, phase in ipairs({ "AwaitingValidatedPlayers", "TunnelPreparation", "Departing", "MonsterEncounter", "ReturningToTunnel", "Debrief", "Closed", "Bogus" }) do
	local events = Pacing.BuildSchedule(77, { Phase = phase, CrewSize = 4, HullFraction = 1, MaxEvents = 4 })
	check(#events == 0, "no schedule in phase " .. phase)
end
check(#Pacing.BuildSchedule(77, nil) == 0, "no schedule without options")
check(#Pacing.BuildSchedule(77, { CrewSize = 4, HullFraction = 1 }) == 0, "no schedule without phase")
check(#Pacing.BuildSchedule(77, { Phase = "ActiveVoyage", CrewSize = 4, HullFraction = 1, ObjectiveIds = { "Missing" } }) == 0, "unknown objectives yield empty schedule")

local fakeEvents = {
	{ Intensity = 2 },
	{ Intensity = 2 },
	{ Intensity = 2 },
	{ Intensity = 2 },
}
check(Pacing.WithinBudget(fakeEvents, 1, 1) == false, "over-budget event list rejected")
check(Pacing.WithinBudget({ { Intensity = "bad" } }, 4, 1) == false, "non-numeric intensity rejected")
check(Pacing.WithinBudget("bad", 4, 1) == false, "non-table events rejected")

local frozePacing = pcall(function()
	Pacing.ObjectivePacing.WreckEvidence.CooldownSeconds = 1
end)
check(not frozePacing, "pacing entries are frozen")

print(string.format("test_voyage_pacing: %d passed, %d failed", passed, failed))
if failed > 0 then
	error(string.format("%d voyage pacing checks failed", failed))
end
