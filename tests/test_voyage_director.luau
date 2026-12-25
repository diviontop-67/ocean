-- Pure + server-side Lune validation for VoyageObjectiveService and
-- VoyageDirector: state transitions, pacing/cooldown, reward whitelist,
-- deterministic selection and world-event hooks.
-- Run: lune run tests/test_voyage_director.luau

script = {}

local roblox = require("@lune/roblox")
Vector3 = roblox.Vector3
Vector2 = roblox.Vector2
Color3 = roblox.Color3
CFrame = roblox.CFrame

local VoyageObjectiveCatalog = require("../src/gameplay_shared/VoyageObjectiveCatalog")
local VoyagePacingConfig = require("../src/gameplay_shared/VoyagePacingConfig")
local POICatalog = require("../src/gameplay_shared/POICatalog")
local VoyageObjectiveService = require("../src/gameplay_server/VoyageObjectiveService")
local VoyageDirector = require("../src/gameplay_server/VoyageDirector")

local passed, failed = 0, 0
local function check(cond, msg)
	if cond then
		passed += 1
	else
		failed += 1
		print("FAIL: " .. msg)
	end
end

local function makeRemote(name)
	local remote = { Name = name, Calls = {} }
	function remote:FireClient(player, payload)
		table.insert(self.Calls, { Player = player, Payload = payload })
	end
	function remote:FireServer()
		-- client -> server stub; server tests do not call this.
	end
	return remote
end

local function makeCrew(count, sessionId)
	local players = {}
	for index = 1, count do
		players[index] = {
			UserId = 100 + index,
			DisplayName = "Crew " .. tostring(index),
			SessionId = sessionId or "sess-1",
		}
	end
	return players
end

local function makeWorld(opts)
	local options = opts or {}
	local sessionId = options.SessionId or "sess-1"
	local state = {
		Now = options.Now or 1000,
		HullFraction = if options.HullFraction ~= nil then options.HullFraction else 1,
		ShipPosition = options.ShipPosition or Vector3.new(0, 0, -100),
		EventPosition = Vector3.new(100, 1, 100),
		Players = if options.Players ~= nil then options.Players else makeCrew(options.CrewSize or 4, sessionId),
		Removed = {},
	}
	local ctx = {
		VoyageObjectiveCatalog = options.Catalog or VoyageObjectiveCatalog,
		VoyagePacingConfig = VoyagePacingConfig,
		POICatalog = POICatalog,
		Rank = if options.Rank ~= nil then options.Rank else 2,
		Now = function()
			return state.Now
		end,
		GetHullFraction = function()
			return state.HullFraction
		end,
		CrewSize = options.CrewSize,
		Voyage = {
			Phase = options.Phase or "ActiveVoyage",
			SessionId = sessionId,
			Seed = options.Seed or 12345,
		},
	}
	ctx.ServiceUtil = {
		getPlayerSessionId = function(player)
			if type(player) ~= "table" then
				return nil
			end
			if state.Removed[player.UserId] then
				return nil
			end
			return player.SessionId
		end,
		getCrewPlayersInSession = function(sid)
			local out = {}
			for _, player in ipairs(state.Players) do
				if player.SessionId == sid and not state.Removed[player.UserId] then
					table.insert(out, player)
				end
			end
			return out
		end,
		countCrewPlayers = function()
			local count = 0
			for _, player in ipairs(state.Players) do
				if not state.Removed[player.UserId] then
					count += 1
				end
			end
			return math.max(1, count)
		end,
		getShipRoot = function()
			return { Position = state.ShipPosition }
		end,
	}
	local events = {
		ActiveEvents = {},
		SpawnCalls = 0,
		NextEventId = 0,
		FailSpawn = false,
	}
	function events:ForceSpawn(eventType)
		self.SpawnCalls += 1
		if self.FailSpawn then
			return false, "NoPosition"
		end
		self.NextEventId += 1
		table.insert(self.ActiveEvents, {
			EventId = "Event_" .. tostring(self.NextEventId),
			EventType = eventType,
			Position = state.EventPosition,
			RecoverRadius = 32,
		})
		return true, eventType
	end
	local monsters = {
		Active = false,
		Phase = "Dormant",
		ClueSent = false,
		LastOutcome = nil,
		ForceClueCalls = 0,
	}
	function monsters:IsEncounterActive()
		return self.Active == true
	end
	function monsters:ForceClue()
		self.ForceClueCalls += 1
		self.ClueSent = true
		self.Phase = "Foreshadowing"
		return true
	end
	local crewCoord = {
		SyncCalls = {},
		ContributionCalls = {},
	}
	function crewCoord:SyncObjectiveTask(objective, syncOpts)
		table.insert(self.SyncCalls, {
			ObjectiveInstanceId = objective.ObjectiveInstanceId,
			State = objective.State,
			Revision = objective.Revision,
			Now = syncOpts and syncOpts.Now,
		})
		return true
	end
	function crewCoord:RecordContribution(actor, kind, amount, refId)
		table.insert(self.ContributionCalls, {
			Actor = actor,
			Kind = kind,
			Amount = amount,
			RefId = refId,
		})
		return true
	end
	local rewardCalls = {}
	local remotes = {
		SeaEventNotice = makeRemote("SeaEventNotice"),
		VoyageObjectiveState = makeRemote("VoyageObjectiveState"),
	}
	ctx.Events = events
	ctx.Monsters = monsters
	ctx.CrewCoord = crewCoord
	ctx.Remotes = remotes
	ctx.ObjectiveRewardRouter = function(transaction)
		table.insert(rewardCalls, transaction)
		return true
	end
	local objectiveService = VoyageObjectiveService.new(ctx)
	ctx.Objectives = objectiveService
	local director = VoyageDirector.new(ctx)
	return {
		state = state,
		ctx = ctx,
		objectiveService = objectiveService,
		director = director,
		events = events,
		monsters = monsters,
		crewCoord = crewCoord,
		remotes = remotes,
		rewardCalls = rewardCalls,
	}
end

local function activeOrOffered(snapshot, objectiveId)
	for _, objective in ipairs(snapshot.Objectives or {}) do
		if objective.ObjectiveId == objectiveId and (objective.State == "Offered" or objective.State == "Active") then
			return objective
		end
	end
	return nil
end

local function findObjective(snapshot, instanceId)
	for _, objective in ipairs(snapshot.Objectives or {}) do
		if objective.ObjectiveInstanceId == instanceId then
			return objective
		end
	end
	return nil
end

-- Objective service: invalid inputs and basic state transitions ----------------
do
	local world = makeWorld()
	local service = world.objectiveService
	check(service:ResetForVoyage(nil, 1) == false, "reset rejects nil session id")
	check(service:ResetForVoyage("bad session that is much longer than sixty four characters aaaaaaaaaaaaaaaaaaaaaaaaaaaaaa", 1) == false, "reset rejects oversized session id")
	check(service:ResetForVoyage("sess-1", 777) == true, "reset accepts valid session")
	check(service:GetSessionId() == "sess-1", "session id stored")
	check(service:GetSnapshot("other-session") == nil, "snapshot with wrong session rejected")
	check(service:GetSnapshot("sess-1") ~= nil, "snapshot with matching session returned")

	local okUnknown, reasonUnknown = service:OfferObjective("NotARealObjective", { Now = 1000 })
	check(not okUnknown and reasonUnknown == "UnknownObjective", "unknown objective rejected")
	local okNil, reasonNil = service:OfferObjective(nil, { Now = 1000 })
	check(not okNil and reasonNil == "UnknownObjective", "nil objective id rejected")
	local okClosed, reasonClosed = service:OfferObjective("WreckEvidence", { Phase = "Closed", Now = 1000 })
	check(not okClosed and reasonClosed == "PhaseNotAllowed", "offer rejected outside ActiveVoyage")
	local okDebrief, reasonDebrief = service:OfferObjective("WreckEvidence", { Phase = "Debrief", Now = 1000 })
	check(not okDebrief and reasonDebrief == "PhaseNotAllowed", "offer rejected in Debrief")

	-- Rank gating (MonsterTrail MinRank = 2).
	local okRank, reasonRank = service:OfferObjective("MonsterTrail", { Phase = "ActiveVoyage", Rank = 1, Now = 1000 })
	check(not okRank and reasonRank == "RankTooLow", "rank 1 rejected for MinRank 2 objective")

	local offeredOk, offered = service:OfferObjective("WreckEvidence", {
		Phase = "ActiveVoyage",
		Rank = 2,
		Primary = true,
		Now = 1000,
		Waypoint = { POIId = "BrokenFleet", Position = { X = 168, Y = 2, Z = 96 }, Radius = 70 },
	})
	check(offeredOk and offered ~= nil, "valid objective offered")
	check(offered.State == "Offered", "new objective starts Offered")
	check(offered.SessionId == "sess-1", "objective tagged with session")
	check(offered.Progress == 0 and offered.Target == 3, "WreckEvidence target is three evidence nodes")
	check(type(offered.ObjectiveInstanceId) == "string" and #offered.ObjectiveInstanceId > 0, "objective instance id generated")
	check(offered.Revision == 1 and offered.RewardClaimed == false, "initial revision and reward flag")
	check(offered.Waypoint ~= nil and offered.Waypoint.POIId == "BrokenFleet", "waypoint bound on offer")
	check(offered.VisualCue == "WreckMarker", "catalog visual cue copied")
	check(#world.remotes.SeaEventNotice.Calls == 4, "offer notice sent to each crew member")

	local snapshot = service:GetSnapshot("sess-1")
	check(snapshot.PrimaryInstanceId == offered.ObjectiveInstanceId, "primary objective tracked")
	check(snapshot.ActiveCount == 1, "snapshot active count includes offered")
	check(findObjective(snapshot, offered.ObjectiveInstanceId) ~= nil, "offered objective visible in snapshot")

	-- Duplicate objective while active rejected.
	local dupOk, dupReason = service:OfferObjective("WreckEvidence", { Phase = "ActiveVoyage", Rank = 2, Now = 1000 })
	check(not dupOk and dupReason == "AlreadyOffered", "duplicate objective rejected while offered")

	-- Progress before active rejected.
	local playerA = world.state.Players[1]
	local playerB = world.state.Players[2]
	local earlyOk, earlyReason = service:RecordProgress("sess-1", offered.ObjectiveInstanceId, "EvidenceFound", 1, playerA)
	check(not earlyOk and earlyReason == "NotActive", "progress rejected before objective is active")

	-- Wrong session / outsider rejections.
	local wrongSessionOk, wrongSessionReason = service:RecordProgress("other-session", offered.ObjectiveInstanceId, "EvidenceFound", 1, playerA)
	check(not wrongSessionOk and wrongSessionReason == "WrongSession", "progress with wrong session rejected")
	local foreignPlayer = { UserId = 555, DisplayName = "Foreign", SessionId = "other" }
	local acceptForeignOk, acceptForeignReason = service:AcceptObjective(foreignPlayer, offered.ObjectiveInstanceId)
	check(not acceptForeignOk and acceptForeignReason == "WrongSession", "foreign player cannot accept objective")

	local acceptOk, accepted = service:AcceptObjective(playerA, offered.ObjectiveInstanceId)
	check(acceptOk and accepted.State == "Active", "crew member accepts objective")
	check(accepted.AcceptedAt == 1000, "accept time recorded")
	check(service:AcceptObjective(playerB, offered.ObjectiveInstanceId) == false, "duplicate accept rejected")

	local outsider = { UserId = 999, DisplayName = "Outsider", SessionId = "sess-1" }
	local outsiderOk, outsiderReason = service:RecordProgress("sess-1", offered.ObjectiveInstanceId, "EvidenceFound", 1, outsider)
	check(not outsiderOk and outsiderReason == "NotInCrew", "non-crew actor cannot contribute")

	-- Invalid progress payloads.
	local okKey, reasonKey = service:RecordProgress("sess-1", offered.ObjectiveInstanceId, "BogusKey", 1, playerA)
	check(not okKey and reasonKey == "InvalidProgressKey", "unknown progress key rejected")
	local okZero, reasonZero = service:RecordProgress("sess-1", offered.ObjectiveInstanceId, "EvidenceFound", 0, playerA)
	check(not okZero and reasonZero == "InvalidAmount", "zero progress rejected")
	local okBig, reasonBig = service:RecordProgress("sess-1", offered.ObjectiveInstanceId, "EvidenceFound", 99, playerA)
	check(not okBig and reasonBig == "AmountTooLarge", "client-scale progress jump rejected")
	local okFloat, reasonFloat = service:RecordProgress("sess-1", offered.ObjectiveInstanceId, "EvidenceFound", 1.5, playerA)
	check(not okFloat and reasonFloat == "InvalidAmount", "fractional progress rejected")
	local okString, reasonString = service:RecordProgress("sess-1", offered.ObjectiveInstanceId, "EvidenceFound", "1", playerA)
	check(not okString and reasonString == "InvalidAmount", "string progress rejected")

	local p1Ok, p1 = service:RecordProgress("sess-1", offered.ObjectiveInstanceId, "EvidenceFound", 1, playerA, { RefId = "node-A", Now = 1001 })
	check(p1Ok and p1.Progress == 1, "first evidence recorded")
	check(p1.Contributors[playerA.UserId] ~= nil and p1.Contributors[playerA.UserId].Total == 1, "contributor credited")
	local dupNodeOk, dupNodeReason = service:RecordProgress("sess-1", offered.ObjectiveInstanceId, "EvidenceFound", 1, playerB, { RefId = "node-A", Now = 1002 })
	check(not dupNodeOk and dupNodeReason == "DuplicateEvidence", "same evidence node counted once")
	local p2Ok, p2 = service:RecordProgress("sess-1", offered.ObjectiveInstanceId, "EvidenceFound", 1, playerB, { RefId = "node-B", Now = 1002 })
	check(p2Ok and p2.Progress == 2, "second evidence recorded by another crew member")
	local readyBefore, readyReason = service:IsReadyToComplete("sess-1", offered.ObjectiveInstanceId, 1003)
	check(not readyBefore and readyReason == "Incomplete", "incomplete objective not ready")
	local completeEarlyOk, completeEarlyReason = service:CompleteObjective("sess-1", offered.ObjectiveInstanceId, { VerifiedBy = "Test" })
	check(not completeEarlyOk and completeEarlyReason == "Incomplete", "cannot complete before all evidence")
	check(#world.rewardCalls == 0, "no reward routed before completion")

	local p3Ok, p3 = service:RecordProgress("sess-1", offered.ObjectiveInstanceId, "EvidenceFound", 1, playerA, { RefId = "node-C", Now = 1003 })
	check(p3Ok and p3.Progress == 3 and #p3.MissingKeys == 0, "third evidence completes progress")
	local p4Ok, p4Reason = service:RecordProgress("sess-1", offered.ObjectiveInstanceId, "EvidenceFound", 1, playerA, { RefId = "node-D", Now = 1003 })
	check(not p4Ok and (p4Reason == "KeyComplete" or p4Reason == "Missing"), "extra evidence after target rejected")

	local badCompleteOk, badCompleteReason = service:CompleteObjective("sess-1", offered.ObjectiveInstanceId, "bad-context")
	check(not badCompleteOk and badCompleteReason == "InvalidCompletionContext", "non-table completion context rejected")

	local completeOk, completed = service:CompleteObjective("sess-1", offered.ObjectiveInstanceId, { VerifiedBy = "Test", Now = 1004 })
	check(completeOk and completed.State == "Completed", "objective completes once ready")
	check(completed.CompletedAt == 1004 and completed.TerminalReason == "Completed", "completion timestamp/reason recorded")
	check(completed.RewardClaimed == true, "reward marked claimed")
	check(#world.rewardCalls == 1, "reward routed exactly once")
	check(world.rewardCalls[1].Rewards.Marks == 30 and world.rewardCalls[1].Rewards.CaptainXP == 30, "routed rewards match catalog")
	check(world.rewardCalls[1].Rewards.AtlasXP == nil, "unused reward keys not added")
	check(world.rewardCalls[1].SessionId == "sess-1", "reward transaction session scoped")
	check(world.rewardCalls[1].Contributors[playerA.UserId] ~= nil and world.rewardCalls[1].Contributors[playerB.UserId] ~= nil, "contributors listed once in shared transaction")
	check(#world.rewardCalls == 1, "shared result not multiplied by crew size")

	local secondOk, secondReason = service:CompleteObjective("sess-1", offered.ObjectiveInstanceId, { VerifiedBy = "Test", Now = 1005 })
	check(not secondOk and secondReason == "AlreadyTerminal", "objective cannot complete twice")
	local afterTerminalOk, afterTerminalReason = service:RecordProgress("sess-1", offered.ObjectiveInstanceId, "EvidenceFound", 1, playerA)
	check(not afterTerminalOk and afterTerminalReason == "AlreadyTerminal", "terminal objective rejects progress")
	check(#world.rewardCalls == 1, "duplicate completion cannot duplicate rewards")

	-- Fail transition.
	local off2Ok, off2 = service:OfferObjective("ReefSurvey", { Phase = "ActiveVoyage", Rank = 2, Now = 1005 })
	check(off2Ok, "second objective offered after completion")
	local failOk, failedObj = service:FailObjective("sess-1", off2.ObjectiveInstanceId, "CrewAbandoned")
	check(failOk and failedObj.State == "Failed" and failedObj.TerminalReason == "CrewAbandoned", "offered objective can fail")
	check(not service:FailObjective("sess-1", off2.ObjectiveInstanceId, "Again"), "failed objective cannot fail twice")
	check(not service:CompleteObjective("sess-1", off2.ObjectiveInstanceId, nil), "failed objective cannot complete")
	check(#world.rewardCalls == 1, "failed objective routes no reward")

	-- Expiry: active objective cannot complete after window.
	local expOk, expObj = service:OfferObjective("UnusualCatch", { Phase = "ActiveVoyage", Rank = 2, Now = 1010 })
	check(expOk and expObj.DurationSeconds >= 150 and expObj.DurationSeconds <= 240, "objective window rolled within pacing bounds")
	local expAcceptOk = service:AcceptObjective(playerA, expObj.ObjectiveInstanceId)
	check(expAcceptOk, "expiry test objective accepted")
	service:RecordProgress("sess-1", expObj.ObjectiveInstanceId, "RareCatch", 1, playerA, { RefId = "catch-1", Now = 1011 })
	world.state.Now = expObj.ExpiresAt + 1
	local expiredCompleteOk, expiredCompleteReason = service:CompleteObjective("sess-1", expObj.ObjectiveInstanceId, { VerifiedBy = "Test" })
	check(not expiredCompleteOk and expiredCompleteReason == "Expired", "expired objective cannot complete")
	local expiredSnapshot = findObjective(service:GetSnapshot("sess-1"), expObj.ObjectiveInstanceId)
	check(expiredSnapshot ~= nil and expiredSnapshot.State == "Expired", "expiry auto-transitions to Expired")
	check(#world.rewardCalls == 1, "expired objective routes no reward")

	-- Pacing: concurrency, intensity budget, cooldown, determinism.
	local pace = makeWorld({ Now = 5000 })
	local svc = pace.objectiveService
	check(svc:ResetForVoyage("sess-1", 42), "pacing world reset")
	local o1Ok, o1 = svc:OfferObjective("InvestigateDistressSignal", { Phase = "ActiveVoyage", Rank = 2, Primary = true, Now = 5000 })
	check(o1Ok and o1.Primary == true, "primary objective offered")
	local o2Ok, o2 = svc:OfferObjective("WreckEvidence", { Phase = "ActiveVoyage", Rank = 2, Now = 5000 })
	check(o2Ok and o2.Primary == false, "optional side objective offered")
	local o3Ok, o3Reason = svc:OfferObjective("ReefSurvey", { Phase = "ActiveVoyage", Rank = 2, Now = 5000 })
	check(not o3Ok and o3Reason == "ConcurrentLimit", "concurrency limit blocks third offer")
	local o4Ok, o4Reason = svc:OfferObjective("WreckEvidence", { Phase = "ActiveVoyage", Rank = 2, Primary = true, Now = 5000 })
	check(not o4Ok and (o4Reason == "AlreadyOffered" or o4Reason == "PrimaryAlreadyActive"), "duplicate primary/objective rejected")
	local o5Ok, o5Reason = svc:OfferObjective("MonsterTrail", { Phase = "ActiveVoyage", Rank = 2, Primary = true, Now = 5000 })
	check(not o5Ok, "second primary rejected while primary active")

	-- Critical hull lowers intensity budget (crew 1, critical budget = 2).
	local crit = makeWorld({ Now = 6000, CrewSize = 1, HullFraction = 0.2 })
	local critSvc = crit.objectiveService
	check(critSvc:ResetForVoyage("sess-1", 9), "critical world reset")
	local c1Ok, c1 = critSvc:OfferObjective("MonsterTrail", { Phase = "ActiveVoyage", Rank = 2, CrewSize = 1, HullFraction = 0.2, Now = 6000 })
	check(c1Ok, "first intensity-2 objective fits critical budget")
	local c2Ok, c2Reason = critSvc:OfferObjective("StormCrossing", { Phase = "ActiveVoyage", Rank = 2, CrewSize = 1, HullFraction = 0.2, Now = 6000 })
	check(not c2Ok and c2Reason == "IntensityBudget", "critical hull blocks second high-intensity objective")

	-- Cooldown: re-offering the same objective is blocked until cooldown ends.
	local cool = makeWorld({ Now = 7000, CrewSize = 4, HullFraction = 1 })
	local coolSvc = cool.objectiveService
	check(coolSvc:ResetForVoyage("sess-1", 5), "cooldown world reset")
	local coOk, co = coolSvc:OfferObjective("WreckEvidence", { Phase = "ActiveVoyage", Rank = 2, Now = 7000 })
	check(coOk, "cooldown objective offered")
	coolSvc:AcceptObjective(cool.state.Players[1], co.ObjectiveInstanceId)
	for index = 1, 3 do
		coolSvc:RecordProgress("sess-1", co.ObjectiveInstanceId, "EvidenceFound", 1, cool.state.Players[1], { RefId = "n" .. tostring(index), Now = 7001 })
	end
	local coolDone = coolSvc:CompleteObjective("sess-1", co.ObjectiveInstanceId, { VerifiedBy = "Test", Now = 7002 })
	check(coolDone, "cooldown objective completed")
	local cdBlockedOk, cdBlockedReason = coolSvc:OfferObjective("WreckEvidence", { Phase = "ActiveVoyage", Rank = 2, Now = 7010 })
	check(not cdBlockedOk and cdBlockedReason == "Cooldown", "objective on cooldown rejected")
	local cdSeconds = VoyagePacingConfig.EffectiveCooldownFor("WreckEvidence", 4, 1)
	local cdReadyOk, cdReady = coolSvc:OfferObjective("WreckEvidence", { Phase = "ActiveVoyage", Rank = 2, Now = 7002 + cdSeconds })
	check(cdReadyOk and cdReady ~= nil, "objective offerable once cooldown elapsed")

	-- Deterministic selection and variant window.
	local detA = makeWorld({ Now = 8000, Seed = 2024 })
	local detB = makeWorld({ Now = 8000, Seed = 2024 })
	check(detA.objectiveService:ResetForVoyage("sess-1", 2024), "det A reset")
	check(detB.objectiveService:ResetForVoyage("sess-1", 2024), "det B reset")
	local pickA = detA.objectiveService:ChooseObjective({ Phase = "ActiveVoyage", Rank = 2, CrewSize = 4, HullFraction = 1, Now = 8000 })
	local pickB = detB.objectiveService:ChooseObjective({ Phase = "ActiveVoyage", Rank = 2, CrewSize = 4, HullFraction = 1, Now = 8000 })
	check(pickA ~= nil and pickA == pickB, "same seed/state chooses the same objective")
	local pickRepeat = detA.objectiveService:ChooseObjective({ Phase = "ActiveVoyage", Rank = 2, CrewSize = 4, HullFraction = 1, Now = 8000 })
	check(pickRepeat == pickA, "selection is stable before state changes")
	local detAOk, detAObj = detA.objectiveService:OfferObjective(pickA, { Phase = "ActiveVoyage", Rank = 2, CrewSize = 4, HullFraction = 1, Now = 8000 })
	local detBOk, detBObj = detB.objectiveService:OfferObjective(pickB, { Phase = "ActiveVoyage", Rank = 2, CrewSize = 4, HullFraction = 1, Now = 8000 })
	check(detAOk and detBOk, "deterministic pair offers succeed")
	check(detAObj.VariantSeed == detBObj.VariantSeed, "same seed produces same variant seed")
	check(detAObj.ExpiresAt == detBObj.ExpiresAt and detAObj.DurationSeconds == detBObj.DurationSeconds, "same seed produces same objective window")
	local anyPickDiff = false
	local basePick = pickA
	for seed = 1, 25 do
		local probe = makeWorld({ Now = 8000, Seed = seed })
		probe.objectiveService:ResetForVoyage("sess-1", seed)
		local pick = probe.objectiveService:ChooseObjective({ Phase = "ActiveVoyage", Rank = 2, CrewSize = 4, HullFraction = 1, Now = 8000 })
		if pick ~= basePick then
			anyPickDiff = true
		end
	end
	check(anyPickDiff, "different seeds can select different objectives")

	-- SendSnapshot uses the dedicated remote and rejects outsiders.
	local snapSent = coolSvc:SendSnapshot(cool.state.Players[1])
	check(snapSent == true, "snapshot sent to crew member")
	check(#cool.remotes.VoyageObjectiveState.Calls >= 1, "snapshot remote fired")
	local outsiderSent = coolSvc:SendSnapshot({ UserId = 999, SessionId = "other" })
	check(outsiderSent == false, "snapshot rejected for other session")

	-- Reward whitelist: a non-allowlisted reward key must never route.
	local badCatalog = setmetatable({
		IsValidRewardKey = function()
			return false
		end,
	}, { __index = VoyageObjectiveCatalog })
	local wl = makeWorld({ Catalog = badCatalog, Now = 9000 })
	local wlSvc = wl.objectiveService
	check(wlSvc:ResetForVoyage("sess-1", 1), "whitelist world reset")
	local wlOk, wlObj = wlSvc:OfferObjective("WreckEvidence", { Phase = "ActiveVoyage", Rank = 2, Now = 9000 })
	check(wlOk, "whitelist objective offered")
	wlSvc:AcceptObjective(wl.state.Players[1], wlObj.ObjectiveInstanceId)
	for index = 1, 3 do
		wlSvc:RecordProgress("sess-1", wlObj.ObjectiveInstanceId, "EvidenceFound", 1, wl.state.Players[1], { RefId = "w" .. tostring(index), Now = 9001 })
	end
	local wlDone, wlDoneObj = wlSvc:CompleteObjective("sess-1", wlObj.ObjectiveInstanceId, { VerifiedBy = "Test", Now = 9002 })
	check(wlDone and wlDoneObj.State == "Completed", "objective still completes when reward key blocked")
	check(wlDoneObj.RewardClaimed == false, "blocked reward is not marked claimed")
	check(#wl.rewardCalls == 0, "non-allowlisted reward never routed")
end

-- VoyageDirector: deterministic pacing, quiet, safety gates, hooks -------------
do
	local world = makeWorld({ Now = 1000, Seed = 777, CrewSize = 4, HullFraction = 1 })
	local director = world.director
	local service = world.objectiveService
	check(director:ResetForVoyage("sess-1", 777, { Now = 1000 }) == true, "director reset")
	local schedule = director:GetSchedule()
	check(#schedule > 0, "director builds a deterministic schedule")
	check(schedule[1].StartAt == VoyageDirector.FirstOfferDelaySeconds, "first beat waits for orientation delay")
	check(director:ResetForVoyage("sess-1", 777, { Now = 1000 }) == true, "director reset repeat")
	local scheduleRepeat = director:GetSchedule()
	check(#schedule == #scheduleRepeat and schedule[1].ObjectiveId == scheduleRepeat[1].ObjectiveId and schedule[1].EndAt == scheduleRepeat[1].EndAt, "same seed rebuilds identical schedule")

	-- Before the first beat nothing is offered.
	director:Step(1, 1010)
	check(#service:GetSnapshot("sess-1").Objectives == 0, "no objective before first beat delay")

	-- First beat offered at delay, deterministic selection from schedule.
	director:Step(1, 1000 + schedule[1].StartAt + 1)
	local snap1 = service:GetSnapshot("sess-1")
	check(#snap1.Objectives == 1, "first beat offered at scheduled time")
	local firstObj = snap1.Objectives[1]
	check(firstObj.ObjectiveId == schedule[1].ObjectiveId, "offered objective matches seeded schedule")
	check(firstObj.State == "Offered" and firstObj.Primary == true, "first offer is primary and awaits acceptance")
	check(#world.crewCoord.SyncCalls >= 1, "crew task board synced with objective state")

	local secondWorld = makeWorld({ Now = 1000, Seed = 777, CrewSize = 4, HullFraction = 1 })
	secondWorld.director:ResetForVoyage("sess-1", 777, { Now = 1000 })
	secondWorld.director:Step(1, 1000 + schedule[1].StartAt + 1)
	local snapSecond = secondWorld.objectiveService:GetSnapshot("sess-1")
	check(#snapSecond.Objectives == 1, "second director offers one beat")
	check(snapSecond.Objectives[1].ObjectiveId == firstObj.ObjectiveId, "second director offers same objective for same seed")
	check(snapSecond.Objectives[1].VariantSeed == firstObj.VariantSeed, "second director variant seed identical")

	-- Phase gating: Debrief offers nothing and closes active objectives.
	local phaseWorld = makeWorld({ Now = 1000, Seed = 55 })
	phaseWorld.director:ResetForVoyage("sess-1", 55, { Now = 1000 })
	phaseWorld.director:Step(1, 1100)
	check(#phaseWorld.objectiveService:GetSnapshot("sess-1").Objectives >= 1, "phase world offers an objective")
	phaseWorld.ctx.Voyage.Phase = "Debrief"
	phaseWorld.director:OnPhaseChanged("Debrief", "ActiveVoyage")
	local phaseSnap = phaseWorld.objectiveService:GetSnapshot("sess-1")
	local anyOpen = false
	for _, objective in ipairs(phaseSnap.Objectives) do
		if objective.State == "Offered" or objective.State == "Active" then
			anyOpen = true
		end
	end
	check(not anyOpen, "voyage end closes all active objectives")
	phaseWorld.director:Step(1, 1200)
	check(#phaseWorld.objectiveService:GetSnapshot("sess-1").Objectives == 1, "no new objective offered during Debrief")

	-- Safe zone (starting tunnel) defers offers.
	local safeWorld = makeWorld({ Now = 1000, Seed = 55, ShipPosition = Vector3.new(-420, 4, 320) })
	safeWorld.director:ResetForVoyage("sess-1", 55, { Now = 1000, CrewSize = 4, HullFraction = 1 })
	safeWorld.director:Step(1, 1100)
	check(#safeWorld.objectiveService:GetSnapshot("sess-1").Objectives == 0, "no objective offered in tunnel safe zone")
	safeWorld.state.ShipPosition = Vector3.new(0, 0, -100)
	safeWorld.director:Step(1, 1101)
	check(#safeWorld.objectiveService:GetSnapshot("sess-1").Objectives == 1, "objective offered after leaving safe zone")

	-- Critical hull defers new offers until recovered.
	local struggleWorld = makeWorld({ Now = 1000, Seed = 55, HullFraction = 0.2 })
	struggleWorld.director:ResetForVoyage("sess-1", 55, { Now = 1000, CrewSize = 4, HullFraction = 0.2 })
	struggleWorld.director:Step(1, 1100)
	check(#struggleWorld.objectiveService:GetSnapshot("sess-1").Objectives == 0, "critical hull defers new objectives")
	check(struggleWorld.director:GetState(1100).LastBeatKind == "Struggling", "struggling safety beat recorded")
	struggleWorld.state.HullFraction = 1
	struggleWorld.director:Step(1, 1101)
	check(#struggleWorld.objectiveService:GetSnapshot("sess-1").Objectives == 0, "critical hull quiet window outlasts immediate repair")
	struggleWorld.director:Step(1, 1200)
	check(#struggleWorld.objectiveService:GetSnapshot("sess-1").Objectives == 1, "offers resume after hull recovers and quiet ends")

	-- Monster encounter sets a quiet window and blocks offers during it.
	local quietWorld = makeWorld({ Now = 2000, Seed = 88 })
	quietWorld.director:ResetForVoyage("sess-1", 88, { Now = 2000, CrewSize = 4, HullFraction = 1 })
	quietWorld.monsters.Active = true
	quietWorld.monsters.Phase = "Approaching"
	quietWorld.director:Step(1, 2040)
	check(quietWorld.director:GetState(2040).QuietUntil >= 2040, "monster encounter starts quiet period")
	local quietUntil = quietWorld.director:GetState(2040).QuietUntil
	check(quietUntil >= 2040 + VoyagePacingConfig.EffectiveQuietSeconds(4, 1) - 1, "quiet period uses pacing crew/hull adaptivity")
	quietWorld.monsters.Active = false
	quietWorld.monsters.Phase = "Dormant"
	quietWorld.monsters.LastOutcome = "DrivenOff"
	quietWorld.director:Step(1, 2041)
	check(quietWorld.director:GetState(2041).QuietUntil >= quietUntil, "monster resolution keeps/enforces quiet recovery")
	quietWorld.director:Step(1, quietUntil + 100)
	check(#quietWorld.objectiveService:GetSnapshot("sess-1").Objectives >= 1, "offers resume after quiet period and monster resolution")

	-- NotifyMajorEvent hook extends quiet.
	local notifyUntil = quietWorld.director:NotifyMajorEvent(2)
	check(notifyUntil >= quietUntil, "major event hook extends quiet window")
end

-- Director world hooks: wreck evidence, distress signal, POI surveys, fish, cargo, monster trail
do
	-- Wreck evidence spatial + distinct nodes + completion.
	local wreckWorld = makeWorld({ Now = 3000, Seed = 10 })
	local director = wreckWorld.director
	local service = wreckWorld.objectiveService
	director:ResetForVoyage("sess-1", 10, { Now = 3000, ObjectiveIds = { "WreckEvidence" }, CrewSize = 4, HullFraction = 1 })
	local player = wreckWorld.state.Players[1]
	director:Step(1, 3000 + VoyageDirector.FirstOfferDelaySeconds + 1)
	local wreckObj = activeOrOffered(service:GetSnapshot("sess-1"), "WreckEvidence")
	check(wreckObj ~= nil and wreckObj.State == "Offered", "WreckEvidence offered")
	check(service:AcceptObjective(player, wreckObj.ObjectiveInstanceId) == true, "wreck objective accepted")
	local outOfRange = director:OnSalvageNodeOpened(player, "node-far", Vector3.new(-900, 0, -600))
	check(outOfRange == false, "out-of-range salvage cannot claim wreck evidence")
	local nearPos = Vector3.new(160, 2, 100)
	check(director:OnSalvageNodeOpened(player, "node-1", nearPos) == true, "first wreck evidence accepted")
	check(director:OnSalvageNodeOpened(player, "node-1", nearPos) == false, "duplicate wreck node rejected")
	check(director:OnSalvageNodeOpened(wreckWorld.state.Players[2], "node-2", nearPos) == true, "second crew member contributes evidence")
	local midSnap = findObjective(service:GetSnapshot("sess-1"), wreckObj.ObjectiveInstanceId)
	check(midSnap.Progress == 2 and midSnap.State == "Active", "shared progress across crew before third node")
	check(director:OnSalvageNodeOpened(player, "node-3", nearPos) == true, "third distinct node completes evidence")
	local doneSnap = findObjective(service:GetSnapshot("sess-1"), wreckObj.ObjectiveInstanceId)
	check(doneSnap.State == "Completed", "director completes ready objective")
	check(#wreckWorld.rewardCalls == 1, "director completion routes reward once")
	check(doneSnap.RewardClaimed == true, "director completion marks reward claimed")
	check(#wreckWorld.crewCoord.ContributionCalls >= 2, "salvage contributions recorded for crew")
	check(director:OnSalvageNodeOpened(player, "node-4", nearPos) == false, "completed objective rejects further evidence")

	-- Distress signal: offer spawns existing DistressLight, approach + recovery completes.
	local distressWorld = makeWorld({ Now = 4000, Seed = 20 })
	local dDirector = distressWorld.director
	local dService = distressWorld.objectiveService
	dDirector:ResetForVoyage("sess-1", 20, { Now = 4000, ObjectiveIds = { "InvestigateDistressSignal" }, CrewSize = 4, HullFraction = 1 })
	dDirector:Step(1, 4031)
	local distressObj = activeOrOffered(dService:GetSnapshot("sess-1"), "InvestigateDistressSignal")
	check(distressObj ~= nil, "distress objective offered")
	check(distressWorld.events.SpawnCalls == 1 and distressWorld.events.ActiveEvents[1].EventType == "DistressLight", "distress objective delegates DistressLight to existing event director")
	check(dService:AcceptObjective(distressWorld.state.Players[1], distressObj.ObjectiveInstanceId), "distress objective accepted")
	-- Ship approaches the spawned event position.
	distressWorld.state.ShipPosition = distressWorld.state.EventPosition
	dDirector:Step(1, 4032)
	local approached = findObjective(dService:GetSnapshot("sess-1"), distressObj.ObjectiveInstanceId)
	check(approached.Progress == 1 and approached.ProgressByKey.SignalApproach == 1, "approaching distress signal records SignalApproach")
	-- Event is recovered (removed near ship) -> evidence completes objective.
	table.clear(distressWorld.events.ActiveEvents)
	dDirector:Step(1, 4033)
	local distressDone = findObjective(dService:GetSnapshot("sess-1"), distressObj.ObjectiveInstanceId)
	check(distressDone.State == "Completed" and distressDone.ProgressByKey.EvidenceRecovered == 1, "recovering distress event completes objective")
	check(#distressWorld.rewardCalls == 1, "distress completion routes one shared reward")

	-- Distress signal expiring away from ship fails objective.
	local fadeWorld = makeWorld({ Now = 5000, Seed = 21 })
	local fDirector = fadeWorld.director
	local fService = fadeWorld.objectiveService
	fDirector:ResetForVoyage("sess-1", 21, { Now = 5000, ObjectiveIds = { "InvestigateDistressSignal" }, CrewSize = 4, HullFraction = 1 })
	fDirector:Step(1, 5031)
	local fadeObj = activeOrOffered(fService:GetSnapshot("sess-1"), "InvestigateDistressSignal")
	fService:AcceptObjective(fadeWorld.state.Players[1], fadeObj.ObjectiveInstanceId)
	fDirector:Step(1, 5032) -- observes spawn
	table.clear(fadeWorld.events.ActiveEvents) -- vanishes while ship far away
	fDirector:Step(1, 5033)
	local fadeSnap = findObjective(fService:GetSnapshot("sess-1"), fadeObj.ObjectiveInstanceId)
	check(fadeSnap.State == "Failed" and fadeSnap.TerminalReason == "SignalExpired", "expired distress signal fails objective")
	check(#fadeWorld.rewardCalls == 0, "failed objective routes no reward")

	-- Floating cargo recovery completes RecoverDriftingCargo.
	local cargoWorld = makeWorld({ Now = 6000, Seed = 30 })
	local cDirector = cargoWorld.director
	local cService = cargoWorld.objectiveService
	cDirector:ResetForVoyage("sess-1", 30, { Now = 6000, ObjectiveIds = { "RecoverDriftingCargo" }, CrewSize = 4, HullFraction = 1 })
	cDirector:Step(1, 6031)
	local cargoObj = activeOrOffered(cService:GetSnapshot("sess-1"), "RecoverDriftingCargo")
	check(cargoObj ~= nil and cargoWorld.events.ActiveEvents[1].EventType == "FloatingCargo", "cargo objective delegates FloatingCargo")
	cService:AcceptObjective(cargoWorld.state.Players[1], cargoObj.ObjectiveInstanceId)
	cDirector:Step(1, 6032)
	cargoWorld.state.ShipPosition = cargoWorld.state.EventPosition
	cDirector:Step(1, 6033)
	table.clear(cargoWorld.events.ActiveEvents)
	cDirector:Step(1, 6034)
	local cargoDone = findObjective(cService:GetSnapshot("sess-1"), cargoObj.ObjectiveInstanceId)
	check(cargoDone.State == "Completed", "floating cargo recovery completes objective")

	-- Fish shoal spawn + server catch hook completes UnusualCatch.
	local fishWorld = makeWorld({ Now = 7000, Seed = 31 })
	local fishDirector = fishWorld.director
	local fishService = fishWorld.objectiveService
	fishDirector:ResetForVoyage("sess-1", 31, { Now = 7000, ObjectiveIds = { "UnusualCatch" }, CrewSize = 4, HullFraction = 1 })
	fishDirector:Step(1, 7031)
	local fishObj = activeOrOffered(fishService:GetSnapshot("sess-1"), "UnusualCatch")
	check(fishObj ~= nil and fishWorld.events.ActiveEvents[1].EventType == "FishShoal", "fish objective delegates FishShoal")
	fishService:AcceptObjective(fishWorld.state.Players[1], fishObj.ObjectiveInstanceId)
	local badCatch = fishDirector:OnFishCaught(fishWorld.state.Players[1], "not-a-table")
	check(badCatch == false, "non-table catch rejected")
	local outsiderCatch = fishDirector:OnFishCaught(9999, { SpeciesId = "Koi", Rarity = "Rare", CatchId = "c1" })
	check(outsiderCatch == false, "non-crew catch rejected")
	local goodCatch = fishDirector:OnFishCaught(fishWorld.state.Players[1], { SpeciesId = "Koi", Rarity = "Rare", CatchId = "catch-1" })
	check(goodCatch == true, "crew catch records progress")
	local fishDone = findObjective(fishService:GetSnapshot("sess-1"), fishObj.ObjectiveInstanceId)
	check(fishDone.State == "Completed", "unusual catch completes objective")
	check(#fishWorld.crewCoord.ContributionCalls >= 1, "catch contribution recorded")

	-- Reef survey: sighting then approach via ship position polling.
	local reefWorld = makeWorld({ Now = 8000, Seed = 32 })
	local rDirector = reefWorld.director
	local rService = reefWorld.objectiveService
	rDirector:ResetForVoyage("sess-1", 32, { Now = 8000, ObjectiveIds = { "ReefSurvey" }, CrewSize = 4, HullFraction = 1 })
	rDirector:Step(1, 8031)
	local reefObj = activeOrOffered(rService:GetSnapshot("sess-1"), "ReefSurvey")
	check(reefObj ~= nil, "reef survey offered")
	check(reefObj.Waypoint ~= nil and reefObj.Waypoint.POIId == "LanternReef", "reef survey bound to LanternReef waypoint")
	rService:AcceptObjective(reefWorld.state.Players[1], reefObj.ObjectiveInstanceId)
	local reefPlace = POICatalog.Get("LanternReef")
	reefWorld.state.ShipPosition = reefPlace.Position + Vector3.new(reefPlace.DiscoveryRadius - 10, 0, 0)
	rDirector:Step(1, 8032)
	local reefSnap = findObjective(rService:GetSnapshot("sess-1"), reefObj.ObjectiveInstanceId)
	check(reefSnap.ProgressByKey.ReefSighted == 1 and reefSnap.State == "Active", "reef sighting recorded without completion")
	reefWorld.state.ShipPosition = reefPlace.Position
	rDirector:Step(1, 8033)
	local reefDone = findObjective(rService:GetSnapshot("sess-1"), reefObj.ObjectiveInstanceId)
	check(reefDone.State == "Completed" and reefDone.ProgressByKey.ReefSurveyed == 1, "reef approach completes survey")

	-- Storm crossing: safe passage at NeedlePass, blocked while hull critical.
	local stormWorld = makeWorld({ Now = 9000, Seed = 33 })
	local sDirector = stormWorld.director
	local sService = stormWorld.objectiveService
	sDirector:ResetForVoyage("sess-1", 33, { Now = 9000, ObjectiveIds = { "StormCrossing" }, CrewSize = 4, HullFraction = 1 })
	sDirector:Step(1, 9031)
	local stormObj = activeOrOffered(sService:GetSnapshot("sess-1"), "StormCrossing")
	check(stormObj ~= nil, "storm crossing offered")
	sService:AcceptObjective(stormWorld.state.Players[1], stormObj.ObjectiveInstanceId)
	local needle = POICatalog.Get("NeedlePass")
	stormWorld.state.ShipPosition = needle.Position
	stormWorld.state.HullFraction = 0.2
	sDirector:Step(1, 9032)
	local stormBlocked = findObjective(sService:GetSnapshot("sess-1"), stormObj.ObjectiveInstanceId)
	check(stormBlocked.Progress == 1 and stormBlocked.State == "Active", "critical hull prevents unsafe storm completion")
	stormWorld.state.HullFraction = 1
	sDirector:Step(1, 9033)
	local stormDone = findObjective(sService:GetSnapshot("sess-1"), stormObj.ObjectiveInstanceId)
	check(stormDone.State == "Completed", "safe passage completes storm crossing")

	-- Monster trail: clue delegation + reveal progress.
	local trailWorld = makeWorld({ Now = 10000, Seed = 34 })
	local tDirector = trailWorld.director
	local tService = trailWorld.objectiveService
	tDirector:ResetForVoyage("sess-1", 34, { Now = 10000, ObjectiveIds = { "MonsterTrail" }, CrewSize = 4, HullFraction = 1 })
	tDirector:Step(1, 10031)
	local trailObj = activeOrOffered(tService:GetSnapshot("sess-1"), "MonsterTrail")
	check(trailObj ~= nil, "monster trail offered")
	check(trailWorld.monsters.ForceClueCalls == 1, "monster trail delegates clue to existing monster service")
	tService:AcceptObjective(trailWorld.state.Players[1], trailObj.ObjectiveInstanceId)
	tDirector:Step(1, 10032)
	local clueSnap = findObjective(tService:GetSnapshot("sess-1"), trailObj.ObjectiveInstanceId)
	check(clueSnap.ProgressByKey.WakeClue == 1 and clueSnap.State == "Active", "monster clue recorded")
	trailWorld.monsters.Active = true
	trailWorld.monsters.Phase = "Approaching"
	tDirector:Step(1, 10033)
	local trailDone = findObjective(tService:GetSnapshot("sess-1"), trailObj.ObjectiveInstanceId)
	check(trailDone.ProgressByKey.ShadowConfirmed == 1 and trailDone.State == "Completed", "monster reveal completes trail objective")

	-- Invalid hook inputs rejected safely.
	check(tDirector:OnSeaEvent(nil, "e", "Spawned", nil) == false, "invalid event type rejected")
	check(tDirector:OnSeaEvent("DistressLight", "", "Spawned", nil) == false, "invalid event id rejected")
	check(tDirector:OnPOIVisited("UnknownPlace", "Sighted") == false, "unknown POI rejected")
	check(tDirector:OnPOIVisited("LanternReef", "Bogus") == false, "invalid POI visit kind rejected")
	check(tDirector:OnCargoRecovered(nil) == false, "invalid cargo event id rejected")

	-- Stop fails any remaining objectives.
	local stopWorld = makeWorld({ Now = 11000, Seed = 44 })
	stopWorld.director:ResetForVoyage("sess-1", 44, { Now = 11000, CrewSize = 4, HullFraction = 1 })
	stopWorld.director:Step(1, 11031)
	local beforeStop = stopWorld.objectiveService:GetSnapshot("sess-1")
	check(#beforeStop.Objectives == 1, "objective active before stop")
	stopWorld.director:Stop()
	local afterStop = stopWorld.objectiveService:GetSnapshot("sess-1")
	check(afterStop == nil or #afterStop.Objectives == 0 or afterStop.Objectives[1].State == "Failed", "director stop closes active objectives")
end

-- POICatalog expansion and waypoint bindings ----------------------------------
do
	local okAll, errors = POICatalog.ValidateAll()
	check(okAll and #errors == 0, "POICatalog ValidateAll passes")
	check(#POICatalog.Order == 6, "six authored POIs (3 original + 3 new)")
	for _, id in ipairs({ "StartingTunnel", "BrokenFleet", "LanternHouse", "LanternReef", "DrownedAnchorage", "NeedlePass" }) do
		local place = POICatalog.Get(id)
		check(place ~= nil and place.Id == id, "POI present: " .. id)
		check(place.DiscoveryRadius > place.ApproachRadius and place.ApproachRadius > 0, "POI radii ordered: " .. id)
		check(type(place.DisplayName) == "string" and #place.DisplayName > 0, "POI display name: " .. id)
		check(place.Position ~= nil, "POI position: " .. id)
	end
	for _, objectiveId in ipairs(VoyageObjectiveCatalog.Order) do
		local waypoint = POICatalog.GetObjectiveWaypoint(objectiveId)
		check(waypoint ~= nil and POICatalog.Get(waypoint.POIId) ~= nil, "objective waypoint bound to POI: " .. objectiveId)
		check(waypoint ~= nil and waypoint.Position ~= nil and waypoint.Radius > 0, "waypoint position/radius valid: " .. objectiveId)
	end
	check(POICatalog.GetObjectiveWaypoint("Unknown") == nil, "unknown objective waypoint returns nil")
	check(POICatalog.GetNearest(Vector3.new(40, 1, 330)).Id == "LanternReef", "nearest POI lookup resolves LanternReef")
	check(POICatalog.IsWithinApproach("LanternReef", POICatalog.Get("LanternReef").Position), "approach helper true at centre")
	check(not POICatalog.IsWithinDiscovery("LanternReef", Vector3.new(0, 0, -100)), "discovery helper false far away")
	check(POICatalog.GetByType("Reef")[1] ~= nil and POICatalog.GetByType("Reef")[1].Id == "LanternReef", "POI type query")
	local frozen = pcall(function()
		POICatalog.Places.LanternReef.Position = Vector3.zero
	end)
	check(not frozen, "POI catalog entries are frozen")
end

print(string.format("test_voyage_director: %d passed, %d failed", passed, failed))
if failed > 0 then
	error(string.format("%d voyage director checks failed", failed))
end
