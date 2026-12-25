-- Pure Lune validation for the Broken Fleet environmental trap rules.
-- Run: lune run tests/test_broken_fleet_trap.luau

local Rules = require("../src/gameplay_shared/BrokenFleetTrapRules")

local States = Rules.States
local Actions = Rules.Actions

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

local function actor(id, overrides)
	local a = { UserId = id or 101, IsCrew = true, AtHelm = true }
	for k, v in pairs(overrides or {}) do
		a[k] = v
	end
	return a
end

local function ctx(overrides)
	local c = {
		VoyagePhase = "MonsterEncounter",
		SessionId = "sess-1",
		EncounterToken = "enc-1",
		MonsterId = "Kraken",
		ShipInRange = true,
		EncounterActive = true,
		ClueInProgress = false,
		Radius = Rules.Radius,
	}
	for k, v in pairs(overrides or {}) do
		c[k] = v
	end
	return c
end

local function bait(id)
	return { ItemId = id or "fish_1_1", Category = "RawFish" }
end

local function readyState(now)
	local st = Rules.createState("sess-1", now or 0)
	Rules.tick(st, now or 0, ctx({ EncounterActive = false, ClueInProgress = true }))
	return st
end

-- Drive a fresh state to TrapWindow at t=2. Returns state and time.
local function trapWindowState()
	local st = Rules.createState("sess-1", 0)
	local c = ctx({ EncounterActive = false, ClueInProgress = true })
	Rules.tick(st, 0, c)
	local ok = Rules.applyAction(st, Actions.DeployLure, actor(), 0, ctx({ Bait = bait("fish_1_1"), EncounterActive = false, ClueInProgress = true }))
	assert(ok, "trapWindowState: DeployLure failed")
	Rules.tick(st, 1, ctx())
	Rules.tick(st, 2, ctx({ MonsterInTrapVolume = true }))
	assert(st.State == States.TrapWindow, "trapWindowState: expected TrapWindow, got " .. tostring(st.State))
	return st, 2
end

-- Drive to Tensioning with both chains raised by the given actor ids.
local function tensioningState(ids)
	local st, t = trapWindowState()
	local list = ids or { 101 }
	Rules.applyAction(st, Actions.RaisePortChain, actor(list[1]), t + 1, ctx())
	local okRaise = Rules.applyAction(st, Actions.RaiseStarboardChain, actor(list[2] or list[1]), t + 2, ctx())
	assert(okRaise, "tensioningState: raise starboard failed")
	assert(st.State == States.Tensioning, "tensioningState: expected Tensioning, got " .. tostring(st.State))
	return st, t + 2
end

-- 0. Shape sanity --------------------------------------------------------------
check(Rules.States.Unavailable == "Unavailable" and Rules.States.SpecimenWindow == "SpecimenWindow", "states exported")
check(Rules.States.Escaped == "Escaped" and Rules.States.Failed == "Failed" and Rules.States.Cooldown == "Cooldown", "terminal states exported")
check(Rules.Actions.DeployLure == "DeployLure" and Rules.Actions.WinchTensionStart == "WinchTensionStart", "actions exported")
check(Rules.MaxTension == 100 and Rules.HoldThreshold == 80 and Rules.Radius == 72, "tuning constants exported")

-- 1. Unavailable outside voyage / radius; available only near Broken Fleet ------
do
	local st = Rules.createState("sess-1", 0)
	Rules.tick(st, 0, ctx({ VoyagePhase = "ReturningToTunnel" }))
	check(st.State == States.Unavailable, "trap unavailable while returning to tunnel")

	local ok, reason = Rules.applyAction(st, Actions.DeployLure, actor(), 0, ctx({ VoyagePhase = "ReturningToTunnel", Bait = bait() }))
	check(not ok and reason == "NotInVoyage", "DeployLure rejected outside voyage (NotInVoyage)")
	check(st.State == States.Unavailable and st.LureBaitItemId == nil, "rejected deploy leaves state unavailable")

	ok, reason = Rules.applyAction(st, Actions.DeployLure, actor(), 0, ctx({ VoyagePhase = "ActiveVoyage", ShipInRange = false, Bait = bait() }))
	check(not ok and reason == "NotNearBrokenFleet", "DeployLure rejected out of Broken Fleet radius")

	ok, reason = Rules.applyAction(st, Actions.DeployLure, actor(), 0, ctx({ VoyagePhase = "ActiveVoyage", Distance = 72.5, Bait = bait() }))
	check(not ok and reason == "NotNearBrokenFleet", "DeployLure rejected when Distance > Radius")

	ok, reason = Rules.applyAction(st, Actions.DeployLure, actor(), 0, ctx({ VoyagePhase = "ActiveVoyage", EncounterActive = false, ClueInProgress = false, Bait = bait() }))
	check(not ok and reason == "NoActiveEncounter", "DeployLure rejected without encounter or clue")

	local noFlags = ctx({ VoyagePhase = "ActiveVoyage", Bait = bait() })
	noFlags.EncounterActive = nil
	noFlags.ClueInProgress = nil
	ok, reason = Rules.applyAction(st, Actions.DeployLure, actor(), 0, noFlags)
	check(not ok and reason == "NoActiveEncounter", "DeployLure rejected when no encounter flag supplied")

	Rules.tick(st, 1, ctx({ VoyagePhase = "ActiveVoyage", Distance = 40 }))
	check(st.State == States.Ready, "trap becomes Ready near Broken Fleet in active voyage")

	Rules.tick(st, 2, ctx({ VoyagePhase = "ActiveVoyage", Distance = 80 }))
	check(st.State == States.Unavailable, "trap returns Unavailable when moving outside radius")

	Rules.tick(st, 3, ctx({ VoyagePhase = "ActiveVoyage", ShipInRange = false }))
	check(st.State == States.Unavailable, "trap stays Unavailable when ShipInRange false")

	local st2 = Rules.createState("sess-1", 0)
	Rules.tick(st2, 0, ctx({ VoyagePhase = "ActiveVoyage", EncounterActive = false, ClueInProgress = true }))
	check(st2.State == States.Ready, "clue-in-progress also makes trap available")
	local okClue = Rules.applyAction(st2, Actions.DeployLure, actor(), 1, ctx({ EncounterActive = false, ClueInProgress = true, Bait = bait() }))
	check(okClue and st2.State == States.LureDeployed, "lure can be deployed during clue before encounter")
	local events = Rules.tick(st2, 2, ctx({ EncounterActive = false, ClueInProgress = true }))
	check(st2.State == States.LureDeployed and #events == 0, "lure waits while only clue is active")
	events = Rules.tick(st2, 3, ctx({ EncounterActive = true, ClueInProgress = false }))
	check(st2.State == States.MonsterApproaching and events[#events] == "MonsterApproaching", "active encounter redirects monster to approach")
end

-- 2. Invalid / non-crew / remote players cannot act ----------------------------
do
	local st = readyState(0)
	local ok, reason = Rules.applyAction(st, Actions.DeployLure, { UserId = 9, IsCrew = false }, 0, ctx({ Bait = bait() }))
	check(not ok and reason == "NotCrew", "non-crew player cannot deploy lure")
	ok, reason = Rules.applyAction(st, Actions.DeployLure, { UserId = 9, Authorized = false }, 0, ctx({ Bait = bait() }))
	check(not ok and reason == "Unauthorized", "unauthorized player cannot deploy lure")
	ok, reason = Rules.applyAction(st, Actions.DeployLure, nil, 0, ctx({ Bait = bait() }))
	check(not ok and reason == "Unauthorized", "nil actor rejected")
	ok, reason = Rules.applyAction(st, Actions.DeployLure, { UserId = 9, IsCrew = true, InRange = false }, 0, ctx({ Bait = bait() }))
	check(not ok and reason == "NotInRange", "distant non-helm player cannot deploy lure")
	check(st.State == States.Ready and st.LastActionByUserId == nil, "denied actions leave trap Ready")

	ok, reason = Rules.applyAction(st, Actions.DeployLure, actor(101, { AtHelm = true, InRange = false }), 0, ctx({ Bait = bait() }))
	check(ok, "seated helm player can deploy lure from distance (AtHelm=true)")

	local st2 = readyState(0)
	ok, reason = Rules.applyAction(st2, "BogusAction", actor(), 0, ctx())
	check(not ok and reason == "InvalidAction", "unknown action rejected")
	ok, reason = Rules.canAction(st2, Actions.RaisePortChain, actor(), 0, ctx())
	check(not ok and reason == "InvalidState", "chain cannot be raised in Ready")
	ok, reason = Rules.canAction(st2, Actions.WinchTensionStart, actor(), 0, ctx())
	check(not ok and reason == "InvalidState", "winch cannot start in Ready")

	local st3, t3 = trapWindowState()
	ok, reason = Rules.applyAction(st3, Actions.RaisePortChain, { UserId = 7, IsCrew = false }, t3 + 1, ctx())
	check(not ok and reason == "NotCrew", "non-crew player cannot raise chain")
	ok, reason = Rules.applyAction(st3, Actions.RaisePortChain, { UserId = 7, InRange = false }, t3 + 1, ctx())
	check(not ok and reason == "NotInRange", "distant non-helm player cannot raise chain")
	check(st3.PortChainReady == false and st3.State == States.TrapWindow, "denied chain action does not raise chain")
end

-- 3. Lure consumes exactly one valid raw fish; retry / stale does not re-consume -
do
	local st = readyState(0)
	local ok, reason = Rules.applyAction(st, Actions.DeployLure, actor(), 0, ctx({ Bait = nil }))
	check(not ok and reason == "NoBait", "missing bait rejected")
	ok, reason = Rules.applyAction(st, Actions.DeployLure, actor(), 0, ctx({ Bait = { ItemId = "fish_x", Category = "CookedFish" } }))
	check(not ok and reason == "InvalidBait", "cooked fish is not valid bait")
	ok, reason = Rules.applyAction(st, Actions.DeployLure, actor(), 0, ctx({ Bait = { ItemId = "fish_x", Category = "RawFish", Cooked = true } }))
	check(not ok and reason == "InvalidBait", "cooked flag invalidates bait")
	ok, reason = Rules.applyAction(st, Actions.DeployLure, actor(), 0, ctx({ Bait = { ItemId = "", Category = "RawFish" } }))
	check(not ok and reason == "InvalidBait", "empty bait id rejected")
	check(st.State == States.Ready, "invalid bait attempts leave trap Ready")

	local inventory = { "fish_1_1", "fish_1_2" }
	local consumed = {}
	local okDeploy, deployReason, detail = Rules.applyAction(st, Actions.DeployLure, actor(), 0, ctx({ Bait = bait("fish_1_1") }))
	if okDeploy and detail.ConsumeBait ~= nil then
		table.insert(consumed, detail.ConsumeBait)
	end
	check(okDeploy and deployReason == "Ok", "valid raw fish deploys lure")
	check(detail.ConsumeBait == "fish_1_1" and detail.BaitItemId == "fish_1_1", "detail reports consumed bait id")
	check(st.State == States.LureDeployed and st.LureBaitItemId == "fish_1_1" and st.LureConsumed == true, "state records bait once")
	check(near(st.LureExpiresAt, Rules.LureDurationSeconds) and near(st.ExpiresAt, Rules.LureDurationSeconds), "lure expiry stamped")
	check(st.MonsterId == "Kraken" and st.EncounterToken == "enc-1", "monster + encounter token captured on deploy")

	ok, reason, detail = Rules.applyAction(st, Actions.DeployLure, actor(), 0.05, ctx({ Bait = bait("fish_1_2") }))
	check(not ok and reason == "InvalidState" and detail == nil, "retry DeployLure rejected")
	check(st.LureBaitItemId == "fish_1_1", "retry does not replace consumed bait")
	ok, reason = Rules.canAction(st, Actions.DeployLure, actor(), 0.05, ctx({ Bait = bait("fish_1_2") }))
	check(not ok, "canAction matches retry rejection")

	-- Stale session request on a fresh Ready state must not consume bait.
	local stFresh = readyState(0)
	ok, reason, detail = Rules.applyAction(stFresh, Actions.DeployLure, actor(), 0, ctx({ SessionId = "sess-old", Bait = bait("fish_1_2") }))
	check(not ok and reason == "StaleSession" and detail == nil, "stale session deploy rejected")
	check(stFresh.State == States.Ready and stFresh.LureBaitItemId == nil, "stale deploy consumes nothing")

	-- Emergency lure (no bait) is allowed only when requested and non-consuming.
	local stEm = readyState(0)
	ok, reason, detail = Rules.applyAction(stEm, Actions.DeployLure, actor(), 0, ctx({ EmergencyLure = true }))
	check(ok and detail.ConsumeBait == nil and detail.EmergencyLure == true, "emergency lure non-consuming")
	check(stEm.EmergencyLure == true and stEm.LureConsumed == false, "emergency lure flagged on state")
	check(near(stEm.LureExpiresAt, Rules.EmergencyLureDurationSeconds), "emergency lure has longer expiry")
	check(#consumed == 1, "exactly one bait consumed across retries")
	check(#inventory == 2, "inventory untouched by pure rules (server owns consumption)")
end

-- 4. Lure expiry resets trap ---------------------------------------------------
do
	local st = readyState(0)
	Rules.applyAction(st, Actions.DeployLure, actor(), 0, ctx({ Bait = bait() }))
	Rules.tick(st, 1, ctx({ EncounterActive = false, ClueInProgress = true }))
	check(st.State == States.LureDeployed, "lure stays deployed before expiry")
	local events = Rules.tick(st, Rules.LureDurationSeconds + 0.1, ctx({ EncounterActive = false, ClueInProgress = true }))
	check(st.State == States.Failed and st.FailureReason == "LureExpired", "expired lure transitions to Failed/LureExpired")
	check(st.LureExpiresAt == 0 and st.PortChainReady == false and st.StarboardChainReady == false and st.TensionProgress == 0, "lure expiry clears active fields")
	check(events[#events] == "Failed", "tick reports Failed event")

	Rules.tick(st, Rules.LureDurationSeconds + 1.6, ctx({ EncounterActive = false, ClueInProgress = true }))
	check(st.State == States.Cooldown, "failed trap enters Cooldown after display delay")
	check(near(st.CooldownUntil, Rules.LureDurationSeconds + 0.1 + Rules.TerminalDisplaySeconds + Rules.CooldownSeconds, 0.02), "cooldown window bounded")
	local ok, reason = Rules.applyAction(st, Actions.DeployLure, actor(), Rules.LureDurationSeconds + 5, ctx({ Bait = bait("fish_2") }))
	check(not ok and reason == "CooldownActive", "DeployLure blocked during cooldown")

	local readyAt = st.CooldownUntil + 0.1
	Rules.tick(st, readyAt, ctx({ EncounterActive = false, ClueInProgress = true }))
	check(st.State == States.Ready and st.FailureReason == nil, "cooldown expiry resets trap to Ready")
	local ok2, _, detail2 = Rules.applyAction(st, Actions.DeployLure, actor(), readyAt, ctx({ EncounterActive = false, ClueInProgress = true, Bait = bait("fish_2") }))
	check(ok2 and detail2.ConsumeBait == "fish_2", "trap can be redeployed after lure-expiry cooldown")

	-- MonsterApproach timeout fails cleanly.
	local stT = readyState(0)
	Rules.applyAction(stT, Actions.DeployLure, actor(), 0, ctx({ Bait = bait() }))
	Rules.tick(stT, 1, ctx())
	check(stT.State == States.MonsterApproaching, "encounter active starts approach")
	Rules.tick(stT, 1 + Rules.MonsterApproachTimeoutSeconds + 0.1, ctx({ MonsterInTrapVolume = false }))
	check(stT.State == States.Failed and stT.FailureReason == "ApproachTimeout", "unreached trap times out approach")
end

-- 5. Chains raised in either order; both required before tensioning -------------
do
	local stA, tA = trapWindowState()
	local ok, reason = Rules.applyAction(stA, Actions.RaisePortChain, actor(101), tA + 1, ctx())
	check(ok and stA.State == States.PortChainRaised and stA.PortChainReady and not stA.StarboardChainReady, "port first -> PortChainRaised")
	ok, reason = Rules.applyAction(stA, Actions.RaisePortChain, actor(102), tA + 1.5, ctx())
	check(not ok and reason == "AlreadyRaised", "port chain cannot be raised twice")
	ok, reason = Rules.applyAction(stA, Actions.CollectSpecimen, actor(101), tA + 1.6, ctx())
	check(not ok and reason == "InvalidState", "cannot collect before restraint")
	ok, reason = Rules.applyAction(stA, Actions.WinchTensionStart, actor(101), tA + 1.7, ctx())
	check(not ok and reason == "InvalidState", "cannot tension with one chain")
	ok, reason = Rules.applyAction(stA, Actions.RaiseStarboardChain, actor(101), tA + 2, ctx())
	check(ok and stA.State == States.Tensioning and stA.PortChainReady and stA.StarboardChainReady, "port then starboard -> Tensioning")
	ok, reason = Rules.applyAction(stA, Actions.RaiseStarboardChain, actor(101), tA + 2.5, ctx())
	check(not ok and reason == "AlreadyRaised", "starboard chain cannot be raised twice")

	local stB, tB = trapWindowState()
	ok, reason = Rules.applyAction(stB, Actions.RaiseStarboardChain, actor(101), tB + 1, ctx())
	check(ok and stB.State == States.StarboardChainRaised and stB.StarboardChainReady and not stB.PortChainReady, "starboard first -> StarboardChainRaised")
	ok, reason = Rules.applyAction(stB, Actions.RaisePortChain, actor(101), tB + 2, ctx())
	check(ok and stB.State == States.Tensioning and stB.PortChainReady and stB.StarboardChainReady, "starboard then port -> Tensioning")

	-- Chain actions rejected before TrapWindow.
	local stEarly = readyState(0)
	Rules.applyAction(stEarly, Actions.DeployLure, actor(), 0, ctx({ Bait = bait() }))
	local okEarly, earlyReason = Rules.applyAction(stEarly, Actions.RaisePortChain, actor(), 1, ctx())
	check(not okEarly and earlyReason == "InvalidState", "chain rejected while lure only")
	Rules.tick(stEarly, 2, ctx())
	local okApproach, approachReason = Rules.applyAction(stEarly, Actions.RaiseStarboardChain, actor(), 2, ctx())
	check(not okApproach and approachReason == "InvalidState", "chain rejected while monster approaching")
end

-- 6. Solo player can raise both chains sequentially and finish the trap ----------
do
	local st = readyState(0)
	local solo = actor(101)
	local ok, _, detail = Rules.applyAction(st, Actions.DeployLure, solo, 0, ctx({ Bait = bait("fish_solo") }))
	check(ok and detail.ConsumeBait == "fish_solo", "solo deploys lure")
	Rules.tick(st, 1, ctx())
	check(st.State == States.MonsterApproaching, "solo: approach")
	Rules.tick(st, 2, ctx({ MonsterInTrapVolume = true }))
	check(st.State == States.TrapWindow and near(st.EscapeAt, 2 + Rules.TrapWindowEscapeSeconds), "solo: trap window + escape timer")
	ok = Rules.applyAction(st, Actions.RaisePortChain, solo, 3, ctx())
	ok = ok and Rules.applyAction(st, Actions.RaiseStarboardChain, solo, 4, ctx())
	check(ok and st.State == States.Tensioning, "solo raises both chains sequentially")
	ok = Rules.applyAction(st, Actions.WinchTensionStart, solo, 4, ctx())
	check(ok, "solo starts winch")
	local t = 4
	local restrainedAt = nil
	for i = 1, 20 do
		t += 1
		Rules.tick(st, t, ctx())
		if st.State == States.Restrained then
			restrainedAt = t
			break
		end
	end
	check(restrainedAt == 12 and st.State == States.Restrained, "solo tension reaches HoldThreshold in 12s (Restrained)")
	check(st.TensionProgress >= Rules.HoldThreshold and st.TensionProgress <= Rules.MaxTension, "tension clamped between threshold and max")
	check(next(st.WinchOperators) == nil, "winch operators cleared on Restrained")
	Rules.tick(st, t + Rules.RestrainedDisplaySeconds, ctx())
	check(st.State == States.SpecimenWindow, "Restrained -> SpecimenWindow")
	ok, _, detail = Rules.applyAction(st, Actions.CollectSpecimen, solo, t + Rules.RestrainedDisplaySeconds, ctx())
	check(ok and detail.AwardSpecimen == true and detail.BestiaryRecord == true and detail.Outcome == "CollectSpecimen", "solo collects specimen")
	check(detail.SpecimenBonusMarks == Rules.TrapSpecimenBonusMarks, "bounded specimen bonus returned once")
	check(st.State == States.Resolved and st.SpecimenCollected == true and st.TrapUsedThisVoyage == true, "Resolved marks specimen + trap used")
	check(st.PortChainReady == false and st.StarboardChainReady == false and st.TensionProgress == 0, "Resolved clears chain/tension visuals state")
	check(st.LastActionByUserId == "101", "last actor recorded")

	Rules.tick(st, st.StateEnteredAt + Rules.TerminalDisplaySeconds + 0.01, ctx())
	check(st.State == States.Cooldown, "Resolved enters success cooldown")
	Rules.tick(st, st.CooldownUntil + 0.01, ctx())
	check(st.State == States.Unavailable and st.FailureReason == "TrapUsedThisVoyage", "success leaves trap Unavailable for voyage")
	local okAgain, againReason = Rules.applyAction(st, Actions.DeployLure, solo, st.CooldownUntil + 1, ctx({ Bait = bait("fish_next") }))
	check(not okAgain and againReason == "TrapUsedThisVoyage", "successfully used trap cannot redeploy this voyage")
end

-- 7. Multiplayer contribution bounds (no double-counting) ------------------------
do
	local st, t = tensioningState({ 101, 102 })
	local ok, reason = Rules.applyAction(st, Actions.WinchTensionStart, actor(101), t, ctx())
	check(ok and Rules.countOperators(st) == 1, "first operator contributes")
	ok, reason = Rules.applyAction(st, Actions.WinchTensionStart, actor(101), t, ctx())
	check(not ok and reason == "AlreadyOperating" and Rules.countOperators(st) == 1, "same user re-start does not double count")
	Rules.tick(st, t + 1, ctx())
	check(near(st.TensionProgress, Rules.TensionGainPerSecond), "one operator gain = base rate")
	local oneOperatorTension = st.TensionProgress

	ok = Rules.applyAction(st, Actions.WinchTensionStart, actor(102), t + 1, ctx())
	check(ok and Rules.countOperators(st) == 2, "second operator joins")
	Rules.tick(st, t + 2, ctx())
	check(st.TensionProgress > oneOperatorTension + Rules.TensionGainPerSecond, "second operator speeds progress")
	local twoOperatorDelta = st.TensionProgress - oneOperatorTension
	check(near(twoOperatorDelta, Rules.TensionGainPerSecond * (1 + Rules.SecondContributorBonus)), "second operator multiplier bounded")
	local twoOperatorTension = st.TensionProgress

	ok = Rules.applyAction(st, Actions.WinchTensionStart, actor(103), t + 2, ctx())
	ok = ok and Rules.applyAction(st, Actions.WinchTensionStart, actor(104), t + 2, ctx())
	check(Rules.countOperators(st) == 4, "up to MaxWinchContributors allowed")
	ok, reason = Rules.applyAction(st, Actions.WinchTensionStart, actor(105), t + 2, ctx())
	check(not ok and reason == "ContributorLimit" and Rules.countOperators(st) == Rules.MaxWinchContributors, "contributor limit enforced")
	Rules.tick(st, t + 3, ctx())
	check(st.TensionProgress <= Rules.MaxTension, "multiplayer tension stays capped")
	check(st.TensionProgress >= twoOperatorTension, "multiplayer progress monotonic while operated")

	local okStop, stopReason = Rules.applyAction(st, Actions.WinchTensionStop, actor(999), t + 3, ctx())
	check(not okStop and stopReason == "NotOperating", "non-operator cannot stop winch")
	okStop = Rules.applyAction(st, Actions.WinchTensionStop, actor(101), t + 3, ctx())
	check(okStop and Rules.countOperators(st) == 3, "operator stop removes only that contributor")
end

-- 8. Tension bounds and client cannot set progress ------------------------------
do
	local st, t = tensioningState()
	local ok, _, detail = Rules.applyAction(st, Actions.Tension, actor(101), t, ctx({ TensionProgress = 999 }))
	check(ok and st.TensionProgress == Rules.TensionActionStep and detail.TensionProgress == Rules.TensionActionStep, "client TensionProgress ignored; bounded step applied")
	for _ = 1, 40 do
		Rules.applyAction(st, Actions.Tension, actor(101), t, ctx({ TensionProgress = 999, ForceComplete = true }))
		if st.State == States.Restrained then
			break
		end
	end
	check(st.State == States.Restrained, "bounded Tension actions reach Restrained")
	check(st.TensionProgress <= Rules.MaxTension and st.TensionProgress >= Rules.HoldThreshold, "TensionProgress never exceeds MaxTension")
	check(near(st.TensionProgress, Rules.HoldThreshold, 0.001), "Tension clamps exactly at first threshold crossing")
	local okAfter, reasonAfter = Rules.applyAction(st, Actions.Tension, actor(101), t, ctx())
	check(not okAfter and reasonAfter == "InvalidState", "Tension rejected after Restrained")
	local okStop, reasonStop = Rules.applyAction(st, Actions.WinchTensionStop, actor(101), t, ctx())
	check(not okStop and reasonStop == "InvalidState", "winch actions rejected after Restrained")
end

-- 9. Monster escapes when crew stops tending winches / timer expires -------------
do
	local st, t = tensioningState()
	local okStart = Rules.applyAction(st, Actions.WinchTensionStart, actor(101), t, ctx())
	check(okStart, "winch start")
	Rules.tick(st, t + 1, ctx())
	check(near(st.TensionProgress, Rules.TensionGainPerSecond), "tension rose while tended")
	local okStop = Rules.applyAction(st, Actions.WinchTensionStop, actor(101), t + 1, ctx())
	check(okStop and Rules.countOperators(st) == 0, "operator stops tending")
	Rules.tick(st, t + 2, ctx())
	check(near(st.TensionProgress, Rules.TensionGainPerSecond - Rules.TensionDecayPerSecond), "tension decays when untended")
	Rules.tick(st, t + 3, ctx())
	check(near(st.TensionProgress, Rules.TensionGainPerSecond - Rules.TensionDecayPerSecond * 2), "tension continues decaying")
	local events = Rules.tick(st, t + 4, ctx())
	check(st.State == States.Escaped and st.FailureReason == "TensionZero", "zero tension releases trap (Escaped/TensionZero)")
	check(st.TensionProgress == 0 and st.PortChainReady == false and st.StarboardChainReady == false, "escape cleans up chains/tension")
	check(events[#events] == "Escaped", "escape event reported")

	-- Tensioning with no operators ever eventually hits the escape timer.
	local stT = readyState(0)
	Rules.applyAction(stT, Actions.DeployLure, actor(), 0, ctx({ Bait = bait() }))
	Rules.tick(stT, 1, ctx())
	Rules.tick(stT, 2, ctx({ MonsterInTrapVolume = true }))
	check(stT.State == States.TrapWindow, "second escape case enters TrapWindow")
	local okPort = Rules.applyAction(stT, Actions.RaisePortChain, actor(), 3, ctx())
	check(okPort and stT.State == States.PortChainRaised, "chain raised starts escape countdown")
	Rules.tick(stT, 2 + Rules.TrapWindowEscapeSeconds + 0.1, ctx())
	check(stT.State == States.Escaped and stT.FailureReason == "EscapeTimerExpired", "escape timer expiry releases trap")
	Rules.tick(stT, stT.CooldownUntil + 0.1, ctx())
	check(stT.State == States.Ready, "escaped trap returns Ready after cooldown")
end

-- 10. Specimen once only; specimen window expiry --------------------------------
do
	local st, t = tensioningState()
	Rules.applyAction(st, Actions.Tension, actor(), t, ctx())
	while st.State == States.Tensioning do
		Rules.applyAction(st, Actions.Tension, actor(), t, ctx())
	end
	check(st.State == States.Restrained, "reached Restrained through Tension action")
	local okEarly, reasonEarly = Rules.applyAction(st, Actions.CollectSpecimen, actor(), t, ctx())
	check(not okEarly and reasonEarly == "InvalidState", "CollectSpecimen rejected during Restrained")
	Rules.tick(st, t + Rules.RestrainedDisplaySeconds, ctx())
	check(st.State == States.SpecimenWindow, "SpecimenWindow opens after Restrained delay")
	local ok1, _, detail1 = Rules.applyAction(st, Actions.CollectSpecimen, actor(101), t + Rules.RestrainedDisplaySeconds, ctx())
	check(ok1 and detail1.AwardSpecimen == true, "first CollectSpecimen succeeds")
	local ok2, reason2, detail2 = Rules.applyAction(st, Actions.CollectSpecimen, actor(102), t + Rules.RestrainedDisplaySeconds + 0.1, ctx())
	check(not ok2 and reason2 == "SpecimenAlreadyCollected" and detail2 == nil, "second CollectSpecimen rejected (no duplicate reward)")
	check(Rules.canAction(st, Actions.CollectSpecimen, actor(102), t + Rules.RestrainedDisplaySeconds + 0.2, ctx()) == false, "canAction denies repeat specimen")

	local stExp, tExp = tensioningState()
	Rules.applyAction(stExp, Actions.Tension, actor(), tExp, ctx())
	while stExp.State == States.Tensioning do
		Rules.applyAction(stExp, Actions.Tension, actor(), tExp, ctx())
	end
	Rules.tick(stExp, tExp + Rules.RestrainedDisplaySeconds, ctx())
	check(stExp.State == States.SpecimenWindow, "second trap reaches SpecimenWindow")
	Rules.tick(stExp, tExp + Rules.RestrainedDisplaySeconds + Rules.SpecimenWindowSeconds + 0.1, ctx())
	check(stExp.State == States.Escaped and stExp.FailureReason == "SpecimenWindowExpired", "expired specimen window lets monster escape")
	check(stExp.TrapUsedThisVoyage == false and stExp.SpecimenCollected == false, "expired specimen window grants nothing")
end

-- 11. Cleanup on release / abort / departure / monster resolve -------------------
do
	local st, t = tensioningState()
	Rules.applyAction(st, Actions.WinchTensionStart, actor(), t, ctx())
	local ok, _, detail = Rules.applyAction(st, Actions.ReleaseTrap, actor(101), t + 1, ctx())
	check(ok and detail.Released == true and st.State == States.Escaped and st.FailureReason == "ReleasedByCrew", "ReleaseTrap frees monster")
	check(st.PortChainReady == false and st.StarboardChainReady == false and st.TensionProgress == 0, "ReleaseTrap clears active fields")
	check(next(st.WinchOperators) == nil and st.EscapeAt == 0 and st.LureExpiresAt == 0, "ReleaseTrap clears operators and timers")
	local okReady, _ = Rules.applyAction(st, Actions.CollectSpecimen, actor(), t + 1, ctx())
	check(not okReady, "cannot collect after release")

	local stAbort = tensioningState()
	local evAbort = Rules.tick(stAbort, t + 0.5, ctx({ Aborted = true }))
	check(stAbort.State == States.Failed and stAbort.FailureReason == "Aborted" and evAbort[#evAbort] == "Failed", "Aborted context fails and cleans up")
	check(stAbort.PortChainReady == false and stAbort.StarboardChainReady == false and stAbort.TensionProgress == 0, "abort cleans active fields")
	Rules.tick(stAbort, stAbort.CooldownUntil + 0.1, ctx())
	check(stAbort.State == States.Ready, "aborted trap recoverable after cooldown")

	local stLeave = trapWindowState()
	Rules.applyAction(stLeave, Actions.DeployLure, actor(), 0, ctx({ Bait = bait() }))
	local stShip = readyState(0)
	Rules.applyAction(stShip, Actions.DeployLure, actor(), 0, ctx({ Bait = bait() }))
	Rules.tick(stShip, 1, ctx({ ShipInRange = false, EncounterActive = false, ClueInProgress = true }))
	check(stShip.State == States.Failed and stShip.FailureReason == "ShipLeftArea", "leaving radius before trap fails trap")
	check(stLeave.ExpiresAt > 0, "trap window state valid")

	local stResolve = tensioningState()
	Rules.tick(stResolve, t + 0.5, ctx({ MonsterResolved = true }))
	check(stResolve.State == States.Failed and stResolve.FailureReason == "MonsterResolved", "normal monster resolution cleans trap")
	local stVoyage = tensioningState()
	Rules.tick(stVoyage, t + 0.5, ctx({ VoyagePhase = "ReturningToTunnel" }))
	check(stVoyage.State == States.Failed and stVoyage.FailureReason == "VoyageEnded", "voyage return cleans trap")
	local stEncEnd = tensioningState()
	Rules.tick(stEncEnd, t + 0.5, ctx({ EncounterEnded = true }))
	check(stEncEnd.State == States.Failed and stEncEnd.FailureReason == "EncounterEnded", "encounter end/timeout cleans trap")
end

-- 12. resetForVoyage clears everything + stale session guard ---------------------
do
	local st, t = tensioningState()
	Rules.applyAction(st, Actions.WinchTensionStart, actor(101), t, ctx())
	Rules.tick(st, t + 2, ctx())
	local reset, reason = Rules.resetForVoyage(st, "sess-2", 100)
	check(reset == st and reason == "ResetForVoyage", "resetForVoyage mutates and returns reason")
	check(st.State == States.Unavailable and st.SessionId == "sess-2", "reset clears state and adopts new session")
	check(st.MonsterId == nil and st.EncounterToken == nil and st.StartedAt == 0 and st.ExpiresAt == 0, "reset clears monster/timers")
	check(st.PortChainReady == false and st.StarboardChainReady == false and st.TensionProgress == 0 and next(st.WinchOperators) == nil, "reset clears chains/tension/operators")
	check(st.LastActionByUserId == nil and st.TrapUsedThisVoyage == false and st.FailureReason == nil, "reset clears actor/used/failure")
	check(st.LureBaitItemId == nil and st.LureConsumed == false and st.EmergencyLure == false, "reset clears lure")
	check(st.SpecimenCollected == false and st.ResolvedOutcome == nil, "reset clears specimen")

	local oldCtx = ctx({ SessionId = "sess-1" })
	local okOld, reasonOld = Rules.applyAction(st, Actions.DeployLure, actor(), 100.1, oldCtx)
	check(not okOld and reasonOld == "StaleSession", "old-session callback rejected after reset")
	local evOld, tickReason = Rules.tick(st, 110, oldCtx)
	check(tickReason == "StaleSession" and #evOld == 0 and st.State == States.Unavailable, "old-session tick cannot alter new voyage state")

	local newCtx = ctx({ SessionId = "sess-2", EncounterToken = "enc-2", MonsterId = "AbyssalSerpent", Bait = bait("fish_new") })
	Rules.tick(st, 101, newCtx)
	check(st.State == States.Ready, "new session becomes Ready near Broken Fleet")
	local okNew, _, detailNew = Rules.applyAction(st, Actions.DeployLure, actor(), 102, newCtx)
	check(okNew and detailNew.ConsumeBait == "fish_new" and st.MonsterId == "AbyssalSerpent", "new voyage can use trap again")

	-- reset from Resolved clears TrapUsedThisVoyage.
	local stDone = readyState(0)
	Rules.applyAction(stDone, Actions.DeployLure, actor(), 0, ctx({ Bait = bait() }))
	Rules.tick(stDone, 1, ctx())
	Rules.tick(stDone, 2, ctx({ MonsterInTrapVolume = true }))
	Rules.applyAction(stDone, Actions.RaisePortChain, actor(), 3, ctx())
	Rules.applyAction(stDone, Actions.RaiseStarboardChain, actor(), 4, ctx())
	Rules.applyAction(stDone, Actions.Tension, actor(), 4, ctx())
	while stDone.State == States.Tensioning do
		Rules.applyAction(stDone, Actions.Tension, actor(), 4, ctx())
	end
	Rules.tick(stDone, 4 + Rules.RestrainedDisplaySeconds, ctx())
	Rules.applyAction(stDone, Actions.CollectSpecimen, actor(), 4 + Rules.RestrainedDisplaySeconds, ctx())
	check(stDone.TrapUsedThisVoyage == true, "trap used flagged before final reset")
	Rules.resetForVoyage(stDone, "sess-3", 200)
	check(stDone.TrapUsedThisVoyage == false and stDone.State == States.Unavailable, "resetForVoyage clears used flag for next voyage")
	local okAgain = Rules.applyAction(stDone, Actions.DeployLure, actor(), 201, ctx({ SessionId = "sess-3", EncounterToken = "enc-3", Bait = bait("fish_3") }))
	check(okAgain, "trap usable again after voyage reset")
end

-- 13. Second encounter does not inherit prior trap state -------------------------
do
	-- Failed trap -> cooldown -> new encounter token/monster rebinds cleanly.
	local st = readyState(0)
	Rules.applyAction(st, Actions.DeployLure, actor(), 0, ctx({ Bait = bait("fish_a") }))
	Rules.tick(st, 1, ctx())
	Rules.tick(st, 2, ctx({ MonsterInTrapVolume = true }))
	Rules.applyAction(st, Actions.RaisePortChain, actor(), 3, ctx())
	Rules.applyAction(st, Actions.RaiseStarboardChain, actor(), 4, ctx())
	Rules.applyAction(st, Actions.WinchTensionStart, actor(101), 4, ctx())
	Rules.tick(st, 5, ctx())
	check(st.TensionProgress > 0 and st.PortChainReady and st.StarboardChainReady, "first encounter built tension + chains")
	Rules.applyAction(st, Actions.ReleaseTrap, actor(), 6, ctx())
	check(st.State == States.Escaped and st.MonsterId == "Kraken", "first encounter released")
	local secondCtx = ctx({ EncounterToken = "enc-2", MonsterId = "AbyssalSerpent", Bait = bait("fish_b") })
	Rules.tick(st, st.CooldownUntil + 0.1, secondCtx)
	check(st.State == States.Ready, "second encounter becomes Ready after cooldown")
	check(st.MonsterId == "AbyssalSerpent" and st.EncounterToken == "enc-2", "second encounter rebinds monster/token")
	check(st.PortChainReady == false and st.StarboardChainReady == false and st.TensionProgress == 0, "second encounter inherits no chains/tension")
	check(st.FailureReason == nil and st.SpecimenCollected == false, "second encounter inherits no failure/specimen")
	local okDeploy, _, detail = Rules.applyAction(st, Actions.DeployLure, actor(), st.CooldownUntil + 0.2, secondCtx)
	check(okDeploy and detail.ConsumeBait == "fish_b" and st.MonsterId == "AbyssalSerpent", "second encounter deploys fresh lure")

	-- Successful trap blocks the second encounter for the rest of the voyage.
	local stUsed = readyState(0)
	Rules.applyAction(stUsed, Actions.DeployLure, actor(), 0, ctx({ Bait = bait() }))
	Rules.tick(stUsed, 1, ctx())
	Rules.tick(stUsed, 2, ctx({ MonsterInTrapVolume = true }))
	Rules.applyAction(stUsed, Actions.RaisePortChain, actor(), 3, ctx())
	Rules.applyAction(stUsed, Actions.RaiseStarboardChain, actor(), 4, ctx())
	Rules.applyAction(stUsed, Actions.Tension, actor(), 4, ctx())
	while stUsed.State == States.Tensioning do
		Rules.applyAction(stUsed, Actions.Tension, actor(), 4, ctx())
	end
	Rules.tick(stUsed, 4 + Rules.RestrainedDisplaySeconds, ctx())
	Rules.applyAction(stUsed, Actions.CollectSpecimen, actor(), 4 + Rules.RestrainedDisplaySeconds, ctx())
	Rules.tick(stUsed, stUsed.CooldownUntil + 0.1, ctx())
	check(stUsed.State == States.Unavailable and stUsed.FailureReason == "TrapUsedThisVoyage", "used trap unavailable after cooldown")
	local second = ctx({ EncounterToken = "enc-2", MonsterId = "AbyssalSerpent", Bait = bait("fish_second") })
	local ev = Rules.tick(stUsed, stUsed.LastTickAt + 1, second)
	check(stUsed.State == States.Unavailable and #ev == 0, "second encounter stays unavailable after used trap")
	local okSecond, reasonSecond = Rules.applyAction(stUsed, Actions.DeployLure, actor(), stUsed.LastTickAt + 2, second)
	check(not okSecond and reasonSecond == "TrapUsedThisVoyage", "second encounter cannot reuse trap this voyage")
	check(stUsed.SpecimenCollected == true, "second encounter does not clear specimen record")
	check(stUsed.FailureReason == "TrapUsedThisVoyage", "used reason preserved for telemetry")
end

-- 14. Session / encounter token guard on active trap ------------------------------
do
	local st, t = trapWindowState()
	local originalState = st.State
	local originalEntered = st.StateEnteredAt
	local originalEscapeAt = st.EscapeAt
	local ok, reason = Rules.applyAction(st, Actions.RaisePortChain, actor(), t + 1, ctx({ SessionId = "sess-other" }))
	check(not ok and reason == "StaleSession", "stale session action rejected during active trap")
	check(st.State == originalState and st.StateEnteredAt == originalEntered and st.PortChainReady == false, "stale session action mutates nothing")
	local ev, tickReason = Rules.tick(st, t + 100, ctx({ SessionId = "sess-other" }))
	check(tickReason == "StaleSession" and #ev == 0 and st.State == originalState, "stale session tick cannot expire active trap")
	check(st.EscapeAt == originalEscapeAt and st.EscapeAt == t + Rules.TrapWindowEscapeSeconds, "stale tick leaves escape timer untouched")

	ok, reason = Rules.applyAction(st, Actions.RaisePortChain, actor(), t + 1, ctx({ EncounterToken = "enc-old" }))
	check(not ok and reason == "StaleEncounter", "stale encounter token rejected during active trap")
	ok, reason = Rules.applyAction(st, Actions.RaisePortChain, actor(), t + 1, ctx({ MonsterId = "AbyssalSerpent" }))
	check(not ok and reason == "StaleEncounter", "wrong monster id rejected during active trap")
	local ev2, tickReason2 = Rules.tick(st, t + 1, ctx({ EncounterToken = "enc-old" }))
	check(tickReason2 == "StaleEncounter" and #ev2 == 0 and st.State == originalState, "stale encounter tick rejected")
	local okGood, _, detailGood = Rules.applyAction(st, Actions.RaisePortChain, actor(), t + 1, ctx())
	check(okGood and detailGood.Side == "Port" and st.PortChainReady == true, "matching token action succeeds")
end

-- 15. Allowed actions per state + canAction purity --------------------------------
do
	local st = readyState(0)
	local validCtx = ctx({ Bait = bait() })
	local a = actor(101)
	local ok = Rules.canAction(st, Actions.DeployLure, a, 0, validCtx)
	check(ok == true, "canAction DeployLure true in Ready")
	check(st.State == States.Ready and st.LureBaitItemId == nil and st.LastActionByUserId == nil, "canAction does not mutate state")
	check(Rules.canAction(st, Actions.ReleaseTrap, a, 0, validCtx) == false, "ReleaseTrap invalid in Ready")
	check(Rules.canAction(st, Actions.RaisePortChain, a, 0, validCtx) == false, "chain invalid in Ready")
	check(Rules.canAction(st, Actions.WinchTensionStart, a, 0, validCtx) == false, "winch invalid in Ready")
	check(Rules.canAction(st, Actions.CollectSpecimen, a, 0, validCtx) == false, "specimen invalid in Ready")

	Rules.applyAction(st, Actions.DeployLure, a, 0, validCtx)
	check(Rules.canAction(st, Actions.ReleaseTrap, a, 1, ctx()) == true, "ReleaseTrap allowed while lure deployed")
	check(Rules.canAction(st, Actions.DeployLure, a, 1, validCtx) == false, "DeployLure invalid after lure deployed")
	check(Rules.canAction(st, Actions.RaisePortChain, a, 1, ctx()) == false, "chain invalid while lure deployed")

	local stW, tW = trapWindowState()
	check(Rules.canAction(stW, Actions.RaisePortChain, a, tW + 1, ctx()) == true, "RaisePortChain allowed in TrapWindow")
	check(Rules.canAction(stW, Actions.RaiseStarboardChain, a, tW + 1, ctx()) == true, "RaiseStarboardChain allowed in TrapWindow")
	check(Rules.canAction(stW, Actions.WinchTensionStart, a, tW + 1, ctx()) == false, "winch invalid in TrapWindow")
	check(Rules.canAction(stW, Actions.CollectSpecimen, a, tW + 1, ctx()) == false, "specimen invalid in TrapWindow")
	check(Rules.canAction(stW, Actions.ReleaseTrap, a, tW + 1, ctx()) == true, "ReleaseTrap allowed in TrapWindow")
	check(Rules.canAction(stW, Actions.Tension, a, tW + 100, ctx()) == false, "canAction detects expired escape timer")
	check(stW.State == States.TrapWindow, "canAction expiry check does not mutate")

	local stT, tT = tensioningState()
	check(Rules.canAction(stT, Actions.WinchTensionStart, a, tT, ctx()) == true, "winch start allowed in Tensioning")
	check(Rules.canAction(stT, Actions.WinchTensionStop, a, tT, ctx()) == false, "winch stop invalid before operating")
	check(Rules.canAction(stT, Actions.Tension, a, tT, ctx()) == true, "Tension allowed in Tensioning")
	check(Rules.canAction(stT, Actions.RaisePortChain, a, tT, ctx()) == false, "chain invalid in Tensioning")
	check(Rules.canAction(stT, Actions.CollectSpecimen, a, tT, ctx()) == false, "specimen invalid in Tensioning")
	Rules.applyAction(stT, Actions.WinchTensionStart, a, tT, ctx())
	check(Rules.canAction(stT, Actions.WinchTensionStop, a, tT, ctx()) == true, "winch stop allowed for operator")
	check(Rules.canAction(stT, Actions.WinchTensionStop, actor(202), tT, ctx()) == false, "winch stop denied for non-operator")

	local stR = tensioningState()
	Rules.applyAction(stR, Actions.Tension, a, tT, ctx())
	while stR.State == States.Tensioning do
		Rules.applyAction(stR, Actions.Tension, a, tT, ctx())
	end
	check(Rules.canAction(stR, Actions.ReleaseTrap, a, tT, ctx()) == true, "ReleaseTrap allowed in Restrained")
	check(Rules.canAction(stR, Actions.CollectSpecimen, a, tT, ctx()) == false, "specimen invalid in Restrained")
	check(Rules.canAction(stR, Actions.WinchTensionStart, a, tT, ctx()) == false, "winch invalid in Restrained")
	Rules.tick(stR, tT + Rules.RestrainedDisplaySeconds, ctx())
	check(Rules.canAction(stR, Actions.CollectSpecimen, a, tT + Rules.RestrainedDisplaySeconds, ctx()) == true, "CollectSpecimen allowed in SpecimenWindow")
	check(Rules.canAction(stR, Actions.ReleaseTrap, a, tT + Rules.RestrainedDisplaySeconds, ctx()) == true, "ReleaseTrap allowed in SpecimenWindow")
	check(Rules.canAction(stR, Actions.DeployLure, a, tT + Rules.RestrainedDisplaySeconds, validCtx) == false, "DeployLure invalid in SpecimenWindow")
	Rules.applyAction(stR, Actions.CollectSpecimen, a, tT + Rules.RestrainedDisplaySeconds, ctx())
	for _, action in ipairs({ Actions.DeployLure, Actions.RaisePortChain, Actions.RaiseStarboardChain, Actions.WinchTensionStart, Actions.WinchTensionStop, Actions.Tension, Actions.CollectSpecimen, Actions.ReleaseTrap }) do
		check(Rules.canAction(stR, action, a, stR.StateEnteredAt, ctx({ Bait = bait() })) == false, "no actions allowed in Resolved: " .. action)
	end
	Rules.tick(stR, stR.StateEnteredAt + Rules.TerminalDisplaySeconds + 0.1, ctx())
	check(stR.State == States.Cooldown, "Resolved to Cooldown for action matrix")
	for _, action in ipairs({ Actions.DeployLure, Actions.RaisePortChain, Actions.CollectSpecimen, Actions.ReleaseTrap }) do
		local okA, reasonA = Rules.canAction(stR, action, a, stR.StateEnteredAt + 1, ctx({ Bait = bait() }))
		check(okA == false and reasonA == "CooldownActive", "Cooldown blocks action: " .. action)
	end
	local stU = Rules.createState("sess-1", 0)
	local noEncCtx = ctx({ Bait = bait(), EncounterActive = false, ClueInProgress = false })
	local okU, reasonU = Rules.canAction(stU, Actions.DeployLure, a, 0, noEncCtx)
	check(okU == false and reasonU == "NoActiveEncounter", "Unavailable denies DeployLure with reason")
	local okU2 = Rules.applyAction(stU, Actions.DeployLure, a, 0, noEncCtx)
	check(okU2 == false and stU.State == States.Unavailable, "Unavailable applyAction DeployLure fails")

	-- Escaped/Failed also block all actions until cooldown.
	local stFail, _ = tensioningState()
	Rules.tick(stFail, tT + 0.2, ctx({ Aborted = true }))
	check(stFail.State == States.Failed, "failed state for matrix")
	check(Rules.canAction(stFail, Actions.ReleaseTrap, a, tT + 0.3, ctx()) == false, "Failed blocks actions")
end

-- Report -------------------------------------------------------------------------
print(string.format("test_broken_fleet_trap: %d passed, %d failed", passed, failed))
if failed > 0 then
	error(string.format("%d broken fleet trap rule checks failed", failed))
end
