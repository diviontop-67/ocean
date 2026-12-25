--!strict
--[[
BrokenFleetTrapRules - pure state machine for the optional Broken Fleet
environmental monster trap (master 6.5 / 6.9 / 6.10, Rev3 26 / 40.7).

Pure data + functions only (no Roblox services / Instances) so the server
services and Lune tests run the exact same rules.

State machine states:
  Unavailable -> Ready -> LureDeployed -> MonsterApproaching -> TrapWindow
  -> PortChainRaised / StarboardChainRaised -> Tensioning -> Restrained
  -> SpecimenWindow -> Resolved -> Cooldown
  Any active state can end in Escaped / Failed -> Cooldown.

Public API:
  createState(sessionId?, now?) -> TrapState
  canAction(state, action, actor, now?, context?) -> ok, reason
  applyAction(state, action, actor, now?, context?) -> ok, reason, detail
  tick(state, now, context?) -> events, reason
  resetForVoyage(state, sessionId?, now?) -> state, "ResetForVoyage"
  isTrapActive(state) -> boolean
  countOperators(state) -> number

`actor` = { UserId = number|string, IsCrew = boolean?, Authorized = boolean?,
            AtHelm = boolean?, InRange = boolean?, NearTrapMarker = boolean? }
  IsCrew == false -> "NotCrew"; IsCrew == nil is treated as already
  server-validated crew membership.
  InRange == false without AtHelm/NearTrapMarker -> "NotInRange".

`context` (tick/applyAction) = {
  VoyagePhase = "ActiveVoyage" | "MonsterEncounter" | ...,
  SessionId = string?, EncounterToken = any?, MonsterId = string?,
  ShipInRange = boolean?, InBrokenFleet = boolean?,
  Distance = number?, Radius = number?,
  EncounterActive = boolean?, ClueInProgress = boolean?,
  MonsterInTrapVolume = boolean?,
  Bait = { ItemId = string, Category = "RawFish"? }?,
  EmergencyLure = boolean?,
  Aborted = boolean?, EncounterEnded = boolean?, MonsterResolved = boolean?,
}

Reason codes: "Ok", "InvalidState", "InvalidAction", "Unauthorized", "NotCrew",
"NotInRange", "NotInVoyage", "NotNearBrokenFleet", "NoActiveEncounter",
"TrapUsedThisVoyage", "CooldownActive", "NoBait", "InvalidBait",
"StaleSession", "StaleEncounter", "AlreadyRaised", "AlreadyOperating",
"ContributorLimit", "NotOperating", "SpecimenAlreadyCollected",
"LureExpired", "ApproachTimeout", "EscapeTimerExpired", "SpecimenWindowExpired".

Tick applies automatic transitions, time-based tension gain/decay, escape
timers, lure expiry and terminal -> Cooldown -> Ready/Unavailable recovery.
Tension dt is clamped to MaxTickDeltaSeconds (5) per tick so delayed ticks
cannot jump the bar.
]]

local BrokenFleetTrapRules = {}

local States = table.freeze({
	Unavailable = "Unavailable",
	Ready = "Ready",
	LureDeployed = "LureDeployed",
	MonsterApproaching = "MonsterApproaching",
	TrapWindow = "TrapWindow",
	PortChainRaised = "PortChainRaised",
	StarboardChainRaised = "StarboardChainRaised",
	Tensioning = "Tensioning",
	Restrained = "Restrained",
	SpecimenWindow = "SpecimenWindow",
	Resolved = "Resolved",
	Escaped = "Escaped",
	Failed = "Failed",
	Cooldown = "Cooldown",
})

local Actions = table.freeze({
	DeployLure = "DeployLure",
	RaisePortChain = "RaisePortChain",
	RaiseStarboardChain = "RaiseStarboardChain",
	WinchTensionStart = "WinchTensionStart",
	WinchTensionStop = "WinchTensionStop",
	Tension = "Tension",
	CollectSpecimen = "CollectSpecimen",
	ReleaseTrap = "ReleaseTrap",
})

BrokenFleetTrapRules.States = States
BrokenFleetTrapRules.Actions = Actions

-- Timing / tuning constants -------------------------------------------------
BrokenFleetTrapRules.Radius = 72 -- BrokenFleet ApproachRadius (60) + safe margin
BrokenFleetTrapRules.LureDurationSeconds = 40
BrokenFleetTrapRules.EmergencyLureDurationSeconds = 75
BrokenFleetTrapRules.MonsterApproachTimeoutSeconds = 30
BrokenFleetTrapRules.TrapWindowEscapeSeconds = 40
BrokenFleetTrapRules.RestrainedDisplaySeconds = 1
BrokenFleetTrapRules.SpecimenWindowSeconds = 12
BrokenFleetTrapRules.MaxTension = 100
BrokenFleetTrapRules.HoldThreshold = 80
BrokenFleetTrapRules.TensionGainPerSecond = 10
BrokenFleetTrapRules.TensionDecayPerSecond = 4
BrokenFleetTrapRules.TensionActionStep = 6
BrokenFleetTrapRules.MaxWinchContributors = 4
BrokenFleetTrapRules.SecondContributorBonus = 0.25
BrokenFleetTrapRules.MaxTickDeltaSeconds = 5
BrokenFleetTrapRules.TerminalDisplaySeconds = 1.5
BrokenFleetTrapRules.CooldownSeconds = 30
BrokenFleetTrapRules.SuccessCooldownSeconds = 60
BrokenFleetTrapRules.TrapSpecimenBonusMarks = 10

local ACTIVE_STATES: { [string]: boolean } = {
	LureDeployed = true,
	MonsterApproaching = true,
	TrapWindow = true,
	PortChainRaised = true,
	StarboardChainRaised = true,
	Tensioning = true,
	Restrained = true,
	SpecimenWindow = true,
}

local TERMINAL_STATES: { [string]: boolean } = {
	Resolved = true,
	Escaped = true,
	Failed = true,
}

local function isActiveTrapState(state: any): boolean
	return state ~= nil and ACTIVE_STATES[state.State] == true
end

local function isActivePhase(phase: any): boolean
	return phase == "ActiveVoyage" or phase == "MonsterEncounter"
end

local function countOperators(state: any): number
	local n = 0
	for _, active in pairs(state.WinchOperators or {}) do
		if active == true then
			n += 1
		end
	end
	return n
end

BrokenFleetTrapRules.countOperators = countOperators
BrokenFleetTrapRules.isTrapActive = isActiveTrapState

local function hasAvailabilityInfo(context: any): boolean
	return context.VoyagePhase ~= nil
		or context.ShipInRange ~= nil
		or context.InBrokenFleet ~= nil
		or context.EncounterActive ~= nil
		or context.ClueInProgress ~= nil
		or context.Distance ~= nil
end

local function checkEligibility(state: any, context: any): (boolean, string)
	if context.VoyagePhase ~= nil and not isActivePhase(context.VoyagePhase) then
		return false, "NotInVoyage"
	end
	if context.ShipInRange == false or context.InBrokenFleet == false then
		return false, "NotNearBrokenFleet"
	end
	local dist = tonumber(context.Distance)
	if dist ~= nil then
		local radius = tonumber(context.Radius) or BrokenFleetTrapRules.Radius
		if dist > radius then
			return false, "NotNearBrokenFleet"
		end
	end
	if context.EncounterActive ~= true and context.ClueInProgress ~= true then
		return false, "NoActiveEncounter"
	end
	if state.TrapUsedThisVoyage == true then
		return false, "TrapUsedThisVoyage"
	end
	return true, "Ok"
end

local function checkSessionToken(state: any, context: any): (boolean, string)
	local sid = context.SessionId
	if sid ~= nil and state.SessionId ~= nil and sid ~= state.SessionId then
		return false, "StaleSession"
	end
	return true, "Ok"
end

-- Delayed callbacks from an old encounter must never mutate an active trap.
-- In non-active states a new encounter token cleanly rebinds (second encounter
-- does not inherit prior trap chains/tension/monster).
local function checkEncounterToken(state: any, context: any): (boolean, string)
	if not isActiveTrapState(state) then
		return true, "Ok"
	end
	if context.EncounterToken ~= nil and state.EncounterToken ~= nil and context.EncounterToken ~= state.EncounterToken then
		return false, "StaleEncounter"
	end
	if context.MonsterId ~= nil and state.MonsterId ~= nil and context.MonsterId ~= state.MonsterId then
		return false, "StaleEncounter"
	end
	return true, "Ok"
end

local function resetEncounterFields(state: any, context: any)
	state.MonsterId = context.MonsterId
	state.PortChainReady = false
	state.StarboardChainReady = false
	state.TensionProgress = 0
	table.clear(state.WinchOperators)
	state.LureExpiresAt = 0
	state.EscapeAt = 0
	state.SpecimenExpiresAt = 0
	state.RestrainedUntil = 0
	state.ApproachStartedAt = 0
	state.LureBaitItemId = nil
	state.LureConsumed = false
	state.EmergencyLure = false
	state.SpecimenCollected = false
	state.ResolvedOutcome = nil
	state.FailureReason = nil
	state.ExpiresAt = 0
end

local function reconcileEncounter(state: any, context: any)
	local active = isActiveTrapState(state)
	local token = context.EncounterToken
	local monsterId = context.MonsterId
	if active then
		-- Active trap: only bind a missing token, never reset live progress.
		if state.EncounterToken == nil then
			if token ~= nil then
				state.EncounterToken = token
			elseif monsterId ~= nil then
				state.EncounterToken = monsterId
			end
		end
		if state.MonsterId == nil and monsterId ~= nil then
			state.MonsterId = monsterId
		end
		return
	end
	local tokenChanged = token ~= nil and state.EncounterToken ~= nil and token ~= state.EncounterToken
	local monsterChanged = monsterId ~= nil and state.MonsterId ~= nil and monsterId ~= state.MonsterId
	if tokenChanged or monsterChanged then
		if token ~= nil then
			state.EncounterToken = token
		end
		-- A successfully used trap must keep its specimen record and used
		-- reason for the rest of the voyage (second encounter cannot reuse it).
		local used = state.TrapUsedThisVoyage == true
		local specimen = state.SpecimenCollected == true
		local outcome = state.ResolvedOutcome
		local failure = state.FailureReason
		resetEncounterFields(state, context)
		if used then
			state.TrapUsedThisVoyage = true
			state.SpecimenCollected = specimen
			state.ResolvedOutcome = outcome
			state.FailureReason = failure or "TrapUsedThisVoyage"
		end
		return
	end
	if state.EncounterToken == nil then
		if token ~= nil then
			state.EncounterToken = token
		elseif monsterId ~= nil then
			state.EncounterToken = monsterId
		end
	end
	if monsterId ~= nil and state.MonsterId == nil then
		state.MonsterId = monsterId
	end
end

local function validateActor(actor: any): (boolean, string, string?)
	if type(actor) ~= "table" then
		return false, "Unauthorized", nil
	end
	local uid = actor.UserId
	if uid == nil or (type(uid) ~= "number" and type(uid) ~= "string") then
		return false, "Unauthorized", nil
	end
	if actor.IsCrew == false or actor.Crew == false then
		return false, "NotCrew", nil
	end
	if actor.Authorized == false then
		return false, "Unauthorized", nil
	end
	if actor.InRange == false and actor.AtHelm ~= true and actor.NearTrapMarker ~= true then
		return false, "NotInRange", nil
	end
	return true, "Ok", tostring(uid)
end

local function validateBait(context: any): (boolean, string, string?, boolean)
	local emergency = context.EmergencyLure == true
	local bait = context.Bait
	if bait == nil then
		if emergency then
			return true, "Ok", nil, true
		end
		return false, "NoBait", nil, false
	end
	if type(bait) ~= "table" then
		return false, "InvalidBait", nil, false
	end
	local itemId = bait.ItemId
	if type(itemId) ~= "string" or #itemId == 0 then
		return false, "InvalidBait", nil, false
	end
	if bait.Category ~= nil and bait.Category ~= "RawFish" then
		return false, "InvalidBait", nil, false
	end
	if bait.Cooked == true then
		return false, "InvalidBait", nil, false
	end
	return true, "Ok", itemId, false
end

local function getTimeoutReason(state: any, now: number): string?
	local s = state.State
	if s == "LureDeployed" or s == "MonsterApproaching" then
		if (state.LureExpiresAt or 0) > 0 and now >= state.LureExpiresAt then
			return "LureExpired"
		end
		if s == "MonsterApproaching" and (state.ApproachStartedAt or 0) > 0
			and now >= state.ApproachStartedAt + BrokenFleetTrapRules.MonsterApproachTimeoutSeconds then
			return "ApproachTimeout"
		end
	elseif s == "TrapWindow" or s == "PortChainRaised" or s == "StarboardChainRaised" or s == "Tensioning" then
		if (state.EscapeAt or 0) > 0 and now >= state.EscapeAt then
			return "EscapeTimerExpired"
		end
	elseif s == "SpecimenWindow" then
		if (state.SpecimenExpiresAt or 0) > 0 and now >= state.SpecimenExpiresAt then
			return "SpecimenWindowExpired"
		end
	end
	return nil
end

local function validateAction(state: any, action: any, actor: any, now: number, context: any): (boolean, string, any)
	if type(action) ~= "string" or Actions[action] == nil then
		return false, "InvalidAction", nil
	end
	local okActor, actorReason, uid = validateActor(actor)
	if not okActor then
		return false, actorReason, nil
	end
	local timeoutReason = getTimeoutReason(state, now)
	if timeoutReason ~= nil then
		return false, timeoutReason, nil
	end
	if action == Actions.CollectSpecimen and state.SpecimenCollected == true and TERMINAL_STATES[state.State] == true then
		return false, "SpecimenAlreadyCollected", nil
	end
	local s = state.State
	if TERMINAL_STATES[s] then
		if now >= (state.StateEnteredAt or 0) + BrokenFleetTrapRules.TerminalDisplaySeconds then
			return false, "CooldownActive", nil
		end
		return false, "InvalidState", nil
	end
	if s == "Cooldown" then
		if now < (state.CooldownUntil or 0) then
			return false, "CooldownActive", nil
		end
		return false, "InvalidState", nil
	end

	if action == Actions.DeployLure then
		if state.TrapUsedThisVoyage == true then
			return false, "TrapUsedThisVoyage", nil
		end
		if s == "Unavailable" then
			if not hasAvailabilityInfo(context) then
				return false, "NotInVoyage", nil
			end
			local okElig, eligReason = checkEligibility(state, context)
			if not okElig then
				return false, eligReason, nil
			end
			return false, "InvalidState", nil
		end
		if s ~= "Ready" then
			return false, "InvalidState", nil
		end
		if not hasAvailabilityInfo(context) then
			return false, "NotInVoyage", nil
		end
		local okElig, eligReason = checkEligibility(state, context)
		if not okElig then
			return false, eligReason, nil
		end
		if context.EncounterActive ~= true and context.ClueInProgress ~= true then
			return false, "NoActiveEncounter", nil
		end
		local okBait, baitReason, itemId, emergency = validateBait(context)
		if not okBait then
			return false, baitReason, nil
		end
		return true, "Ok", { BaitItemId = itemId, EmergencyLure = emergency, UserId = uid }
	elseif action == Actions.RaisePortChain or action == Actions.RaiseStarboardChain then
		local isPort = action == Actions.RaisePortChain
		local side = if isPort then "Port" else "Starboard"
		local already = if isPort then state.PortChainReady == true else state.StarboardChainReady == true
		if s ~= "TrapWindow" and s ~= "PortChainRaised" and s ~= "StarboardChainRaised" then
			if already then
				return false, "AlreadyRaised", nil
			end
			return false, "InvalidState", nil
		end
		if already then
			return false, "AlreadyRaised", nil
		end
		return true, "Ok", { Side = side, UserId = uid }
	elseif action == Actions.WinchTensionStart or action == Actions.WinchTensionStop or action == Actions.Tension then
		if s ~= "Tensioning" then
			return false, "InvalidState", nil
		end
		if action == Actions.WinchTensionStart then
			if state.WinchOperators[uid] == true then
				return false, "AlreadyOperating", nil
			end
			if countOperators(state) >= BrokenFleetTrapRules.MaxWinchContributors then
				return false, "ContributorLimit", nil
			end
		elseif action == Actions.WinchTensionStop then
			if state.WinchOperators[uid] ~= true then
				return false, "NotOperating", nil
			end
		end
		return true, "Ok", { UserId = uid }
	elseif action == Actions.CollectSpecimen then
		if state.SpecimenCollected == true then
			return false, "SpecimenAlreadyCollected", nil
		end
		if s ~= "SpecimenWindow" then
			return false, "InvalidState", nil
		end
		return true, "Ok", { UserId = uid }
	elseif action == Actions.ReleaseTrap then
		if ACTIVE_STATES[s] == true then
			return true, "Ok", { UserId = uid }
		end
		return false, "InvalidState", nil
	end
	return false, "InvalidAction", nil
end

local function clearActiveFields(state: any)
	state.PortChainReady = false
	state.StarboardChainReady = false
	state.TensionProgress = 0
	table.clear(state.WinchOperators)
	state.LureExpiresAt = 0
	state.EscapeAt = 0
	state.SpecimenExpiresAt = 0
	state.RestrainedUntil = 0
	state.ApproachStartedAt = 0
end

local function enterTerminal(state: any, now: number, toState: string, reason: string?, cooldownSeconds: number)
	clearActiveFields(state)
	state.State = toState
	state.FailureReason = reason
	state.StateEnteredAt = now
	state.CooldownUntil = now + BrokenFleetTrapRules.TerminalDisplaySeconds + cooldownSeconds
	state.ExpiresAt = 0
end

local function enterRestrained(state: any, now: number)
	state.State = States.Restrained
	state.StateEnteredAt = now
	state.RestrainedUntil = now + BrokenFleetTrapRules.RestrainedDisplaySeconds
	state.ExpiresAt = state.RestrainedUntil
	state.EscapeAt = 0
	table.clear(state.WinchOperators)
end

local function tickStep(state: any, now: number, context: any, dt: number, events: { string }): boolean
	local s = state.State

	-- Availability / external cancellation ---------------------------------
	if s == "Ready" then
		if hasAvailabilityInfo(context) then
			local okElig, eligReason = checkEligibility(state, context)
			if not okElig then
				state.State = States.Unavailable
				state.StateEnteredAt = now
				state.ExpiresAt = 0
				if eligReason == "TrapUsedThisVoyage" then
					state.FailureReason = eligReason
				end
				table.insert(events, "Unavailable")
				return true
			end
		end
	elseif s == "Unavailable" then
		if (state.CooldownUntil or 0) <= now and hasAvailabilityInfo(context) then
			local okElig = checkEligibility(state, context)
			if okElig then
				state.State = States.Ready
				state.StateEnteredAt = now
				state.ExpiresAt = 0
				state.CooldownUntil = 0
				state.FailureReason = nil
				table.insert(events, "Ready")
				return true
			end
		end
	elseif s ~= "Cooldown" then
		if ACTIVE_STATES[s] == true then
			if context.Aborted == true then
				enterTerminal(state, now, States.Failed, "Aborted", BrokenFleetTrapRules.CooldownSeconds)
				table.insert(events, "Failed")
				return true
			end
			if context.MonsterResolved == true then
				enterTerminal(state, now, States.Failed, "MonsterResolved", BrokenFleetTrapRules.CooldownSeconds)
				table.insert(events, "Failed")
				return true
			end
			if context.EncounterEnded == true then
				enterTerminal(state, now, States.Failed, "EncounterEnded", BrokenFleetTrapRules.CooldownSeconds)
				table.insert(events, "Failed")
				return true
			end
			if context.VoyagePhase ~= nil and not isActivePhase(context.VoyagePhase) then
				enterTerminal(state, now, States.Failed, "VoyageEnded", BrokenFleetTrapRules.CooldownSeconds)
				table.insert(events, "Failed")
				return true
			end
		end
	end

	-- State timers / automatic transitions ----------------------------------
	if s == "LureDeployed" then
		if context.ShipInRange == false or context.InBrokenFleet == false then
			enterTerminal(state, now, States.Failed, "ShipLeftArea", BrokenFleetTrapRules.CooldownSeconds)
			table.insert(events, "Failed")
			return true
		end
		if (state.LureExpiresAt or 0) > 0 and now >= state.LureExpiresAt then
			enterTerminal(state, now, States.Failed, "LureExpired", BrokenFleetTrapRules.CooldownSeconds)
			table.insert(events, "Failed")
			return true
		end
		if context.EncounterActive == true then
			state.State = States.MonsterApproaching
			state.StateEnteredAt = now
			state.ApproachStartedAt = now
			if state.MonsterId == nil then
				state.MonsterId = context.MonsterId
			end
			if state.EncounterToken == nil then
				state.EncounterToken = context.EncounterToken or context.MonsterId
			end
			table.insert(events, "MonsterApproaching")
			return true
		end
	elseif s == "MonsterApproaching" then
		if context.ShipInRange == false or context.InBrokenFleet == false then
			enterTerminal(state, now, States.Failed, "ShipLeftArea", BrokenFleetTrapRules.CooldownSeconds)
			table.insert(events, "Failed")
			return true
		end
		if (state.LureExpiresAt or 0) > 0 and now >= state.LureExpiresAt then
			enterTerminal(state, now, States.Failed, "LureExpired", BrokenFleetTrapRules.CooldownSeconds)
			table.insert(events, "Failed")
			return true
		end
		if (state.ApproachStartedAt or 0) > 0
			and now >= state.ApproachStartedAt + BrokenFleetTrapRules.MonsterApproachTimeoutSeconds then
			enterTerminal(state, now, States.Failed, "ApproachTimeout", BrokenFleetTrapRules.CooldownSeconds)
			table.insert(events, "Failed")
			return true
		end
		if context.MonsterInTrapVolume == true then
			state.State = States.TrapWindow
			state.StateEnteredAt = now
			state.EscapeAt = now + BrokenFleetTrapRules.TrapWindowEscapeSeconds
			state.ExpiresAt = state.EscapeAt
			state.LureExpiresAt = 0
			state.ApproachStartedAt = 0
			table.insert(events, "TrapWindow")
			return true
		end
	elseif s == "TrapWindow" or s == "PortChainRaised" or s == "StarboardChainRaised" or s == "Tensioning" then
		if (state.EscapeAt or 0) > 0 and now >= state.EscapeAt then
			enterTerminal(state, now, States.Escaped, "EscapeTimerExpired", BrokenFleetTrapRules.CooldownSeconds)
			table.insert(events, "Escaped")
			return true
		end
		if s == "Tensioning" then
			local operators = countOperators(state)
			local prev = state.TensionProgress or 0
			local nextT = prev
			if operators > 0 then
				local active = math.min(operators, BrokenFleetTrapRules.MaxWinchContributors)
				local mult = 1 + (active - 1) * BrokenFleetTrapRules.SecondContributorBonus
				nextT = prev + BrokenFleetTrapRules.TensionGainPerSecond * mult * dt
			elseif prev > 0 then
				nextT = prev - BrokenFleetTrapRules.TensionDecayPerSecond * dt
			end
			nextT = math.clamp(nextT, 0, BrokenFleetTrapRules.MaxTension)
			local changedTension = nextT ~= prev
			if changedTension then
				state.TensionProgress = nextT
			end
			if operators == 0 and prev > 0 and nextT <= 0 then
				state.TensionProgress = 0
				enterTerminal(state, now, States.Escaped, "TensionZero", BrokenFleetTrapRules.CooldownSeconds)
				table.insert(events, "Escaped")
				return true
			end
			if state.PortChainReady == true and state.StarboardChainReady == true
				and nextT >= BrokenFleetTrapRules.HoldThreshold then
				state.TensionProgress = BrokenFleetTrapRules.HoldThreshold
				enterRestrained(state, now)
				table.insert(events, "Restrained")
				return true
			end
			if changedTension then
				return true
			end
		end
	elseif s == "Restrained" then
		if now >= (state.RestrainedUntil or 0) then
			state.State = States.SpecimenWindow
			state.StateEnteredAt = now
			state.SpecimenExpiresAt = now + BrokenFleetTrapRules.SpecimenWindowSeconds
			state.ExpiresAt = state.SpecimenExpiresAt
			table.insert(events, "SpecimenWindow")
			return true
		end
	elseif s == "SpecimenWindow" then
		if (state.SpecimenExpiresAt or 0) > 0 and now >= state.SpecimenExpiresAt then
			enterTerminal(state, now, States.Escaped, "SpecimenWindowExpired", BrokenFleetTrapRules.CooldownSeconds)
			table.insert(events, "Escaped")
			return true
		end
	elseif TERMINAL_STATES[s] then
		if now >= (state.StateEnteredAt or 0) + BrokenFleetTrapRules.TerminalDisplaySeconds then
			state.State = States.Cooldown
			state.StateEnteredAt = (state.StateEnteredAt or 0) + BrokenFleetTrapRules.TerminalDisplaySeconds
			state.ExpiresAt = state.CooldownUntil
			table.insert(events, "Cooldown")
			return true
		end
	elseif s == "Cooldown" then
		if now >= (state.CooldownUntil or 0) then
			state.CooldownUntil = 0
			state.StateEnteredAt = now
			state.ExpiresAt = 0
			if state.TrapUsedThisVoyage == true then
				state.State = States.Unavailable
				state.FailureReason = "TrapUsedThisVoyage"
				table.insert(events, "Unavailable")
				return true
			end
			local eligible = false
			if hasAvailabilityInfo(context) then
				local okElig = checkEligibility(state, context)
				eligible = okElig
			end
			if eligible then
				state.State = States.Ready
				state.FailureReason = nil
				table.insert(events, "Ready")
			else
				state.State = States.Unavailable
				table.insert(events, "Unavailable")
			end
			return true
		end
	end
	return false
end

function BrokenFleetTrapRules.createState(sessionId: any, now: any): any
	if type(sessionId) == "table" then
		local opts = sessionId
		sessionId = opts.SessionId
		now = if now ~= nil then now else opts.Now
	end
	local t = tonumber(now) or 0
	return {
		State = States.Unavailable,
		SessionId = sessionId,
		EncounterToken = nil,
		MonsterId = nil,
		StartedAt = 0,
		ExpiresAt = 0,
		LureExpiresAt = 0,
		EscapeAt = 0,
		SpecimenExpiresAt = 0,
		RestrainedUntil = 0,
		ApproachStartedAt = 0,
		CooldownUntil = 0,
		StateEnteredAt = t,
		LastTickAt = t,
		PortChainReady = false,
		StarboardChainReady = false,
		TensionProgress = 0,
		WinchOperators = {},
		LastActionByUserId = nil,
		TrapUsedThisVoyage = false,
		FailureReason = nil,
		LureBaitItemId = nil,
		LureConsumed = false,
		SpecimenCollected = false,
		ResolvedOutcome = nil,
		EmergencyLure = false,
	}
end

function BrokenFleetTrapRules.canAction(state: any, action: any, actor: any, now: any, context: any): (boolean, string)
	if type(state) ~= "table" then
		return false, "InvalidState"
	end
	local t = tonumber(now) or 0
	local ctx = if type(context) == "table" then context else {}
	local okS, sReason = checkSessionToken(state, ctx)
	if not okS then
		return false, sReason
	end
	local okT, tReason = checkEncounterToken(state, ctx)
	if not okT then
		return false, tReason
	end
	local ok, reason = validateAction(state, action, actor, t, ctx)
	return ok, reason
end

function BrokenFleetTrapRules.tick(state: any, now: any, context: any): ({ string }, string)
	local events: { string } = {}
	if type(state) ~= "table" then
		return events, "InvalidState"
	end
	local t = tonumber(now) or 0
	local ctx = if type(context) == "table" then context else {}
	local okS, sReason = checkSessionToken(state, ctx)
	if not okS then
		return events, sReason
	end
	if state.SessionId == nil and ctx.SessionId ~= nil then
		state.SessionId = ctx.SessionId
	end
	local okT, tReason = checkEncounterToken(state, ctx)
	if not okT then
		return events, tReason
	end
	reconcileEncounter(state, ctx)
	local last = tonumber(state.LastTickAt) or t
	local dt = math.clamp(t - last, 0, BrokenFleetTrapRules.MaxTickDeltaSeconds)
	state.LastTickAt = t
	local steps = 0
	while steps < 12 do
		steps += 1
		local changed = tickStep(state, t, ctx, dt, events)
		if not changed then
			break
		end
		dt = 0
	end
	return events, "Ok"
end

function BrokenFleetTrapRules.applyAction(state: any, action: any, actor: any, now: any, context: any): (boolean, string, any)
	if type(state) ~= "table" then
		return false, "InvalidState", nil
	end
	local t = tonumber(now) or 0
	local ctx = if type(context) == "table" then context else {}
	local okS, sReason = checkSessionToken(state, ctx)
	if not okS then
		return false, sReason, nil
	end
	local okT, tReason = checkEncounterToken(state, ctx)
	if not okT then
		return false, tReason, nil
	end
	if state.SessionId == nil and ctx.SessionId ~= nil then
		state.SessionId = ctx.SessionId
	end
	reconcileEncounter(state, ctx)
	-- Apply pending timers/transitions before validating the action so an
	-- expired lure/escape timer can never be bypassed by an action.
	BrokenFleetTrapRules.tick(state, t, ctx)
	local ok, reason, detail = validateAction(state, action, actor, t, ctx)
	if not ok then
		return false, reason, nil
	end
	local uid = detail.UserId

	if action == Actions.DeployLure then
		local emergency = detail.EmergencyLure == true
		local itemId = detail.BaitItemId
		state.State = States.LureDeployed
		state.StateEnteredAt = t
		state.StartedAt = t
		state.MonsterId = ctx.MonsterId or state.MonsterId
		state.EncounterToken = ctx.EncounterToken or state.EncounterToken or state.MonsterId
		state.LureExpiresAt = t
			+ (if emergency then BrokenFleetTrapRules.EmergencyLureDurationSeconds else BrokenFleetTrapRules.LureDurationSeconds)
		state.ExpiresAt = state.LureExpiresAt
		state.EscapeAt = 0
		state.SpecimenExpiresAt = 0
		state.RestrainedUntil = 0
		state.ApproachStartedAt = 0
		state.CooldownUntil = 0
		state.PortChainReady = false
		state.StarboardChainReady = false
		state.TensionProgress = 0
		table.clear(state.WinchOperators)
		state.LureBaitItemId = itemId
		state.LureConsumed = itemId ~= nil
		state.EmergencyLure = emergency and itemId == nil
		state.SpecimenCollected = false
		state.ResolvedOutcome = nil
		state.FailureReason = nil
		state.LastActionByUserId = uid
		state.LastTickAt = t
		return true, "Ok", {
			ConsumeBait = itemId,
			BaitItemId = itemId,
			EmergencyLure = state.EmergencyLure,
			ExpiresAt = state.LureExpiresAt,
			State = state.State,
		}
	elseif action == Actions.RaisePortChain or action == Actions.RaiseStarboardChain then
		if action == Actions.RaisePortChain then
			state.PortChainReady = true
		else
			state.StarboardChainReady = true
		end
		state.LastActionByUserId = uid
		state.StateEnteredAt = t
		if state.PortChainReady == true and state.StarboardChainReady == true then
			state.State = States.Tensioning
			table.clear(state.WinchOperators)
			state.TensionProgress = 0
		elseif state.PortChainReady == true then
			state.State = States.PortChainRaised
		else
			state.State = States.StarboardChainRaised
		end
		state.ExpiresAt = state.EscapeAt
		return true, "Ok", {
			Side = detail.Side,
			BothRaised = state.State == States.Tensioning,
			State = state.State,
			PortChainReady = state.PortChainReady,
			StarboardChainReady = state.StarboardChainReady,
		}
	elseif action == Actions.WinchTensionStart then
		state.WinchOperators[uid] = true
		state.LastActionByUserId = uid
		return true, "Ok", { Operators = countOperators(state), State = state.State }
	elseif action == Actions.WinchTensionStop then
		state.WinchOperators[uid] = nil
		state.LastActionByUserId = uid
		return true, "Ok", { Operators = countOperators(state), State = state.State }
	elseif action == Actions.Tension then
		local prev = state.TensionProgress or 0
		local nextT = math.clamp(prev + BrokenFleetTrapRules.TensionActionStep, 0, BrokenFleetTrapRules.MaxTension)
		state.LastActionByUserId = uid
		if state.PortChainReady == true and state.StarboardChainReady == true
			and nextT >= BrokenFleetTrapRules.HoldThreshold then
			nextT = BrokenFleetTrapRules.HoldThreshold
			state.TensionProgress = nextT
			enterRestrained(state, t)
			return true, "Ok", { TensionProgress = nextT, Restrained = true, State = state.State }
		end
		state.TensionProgress = nextT
		return true, "Ok", { TensionProgress = nextT, Restrained = false, State = state.State }
	elseif action == Actions.CollectSpecimen then
		state.SpecimenCollected = true
		state.TrapUsedThisVoyage = true
		state.ResolvedOutcome = "CollectSpecimen"
		state.LastActionByUserId = uid
		enterTerminal(state, t, States.Resolved, nil, BrokenFleetTrapRules.SuccessCooldownSeconds)
		state.FailureReason = nil
		return true, "Ok", {
			Outcome = "CollectSpecimen",
			AwardSpecimen = true,
			BestiaryRecord = true,
			SpecimenBonusMarks = BrokenFleetTrapRules.TrapSpecimenBonusMarks,
			BaitItemId = state.LureBaitItemId,
			State = state.State,
		}
	elseif action == Actions.ReleaseTrap then
		state.LastActionByUserId = uid
		enterTerminal(state, t, States.Escaped, "ReleasedByCrew", BrokenFleetTrapRules.CooldownSeconds)
		return true, "Ok", { Released = true, State = state.State }
	end
	return false, "InvalidAction", nil
end

function BrokenFleetTrapRules.resetForVoyage(state: any, sessionId: any, now: any): (any, string)
	local target = state
	if type(target) ~= "table" then
		target = BrokenFleetTrapRules.createState(sessionId, now)
	end
	local t = tonumber(now) or 0
	target.State = States.Unavailable
	if sessionId ~= nil then
		target.SessionId = sessionId
	end
	target.EncounterToken = nil
	target.MonsterId = nil
	target.StartedAt = 0
	target.ExpiresAt = 0
	target.LureExpiresAt = 0
	target.EscapeAt = 0
	target.SpecimenExpiresAt = 0
	target.RestrainedUntil = 0
	target.ApproachStartedAt = 0
	target.CooldownUntil = 0
	target.StateEnteredAt = t
	target.LastTickAt = t
	target.PortChainReady = false
	target.StarboardChainReady = false
	target.TensionProgress = 0
	table.clear(target.WinchOperators)
	target.LastActionByUserId = nil
	target.TrapUsedThisVoyage = false
	target.FailureReason = nil
	target.LureBaitItemId = nil
	target.LureConsumed = false
	target.SpecimenCollected = false
	target.ResolvedOutcome = nil
	target.EmergencyLure = false
	return target, "ResetForVoyage"
end

return BrokenFleetTrapRules
