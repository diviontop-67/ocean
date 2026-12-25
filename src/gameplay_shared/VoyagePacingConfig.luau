--!strict
--[[
VoyagePacingConfig - authored pacing windows, cooldowns, intensity budgets,
quiet periods and crew/hull adaptivity for optional voyage objectives.
Pure data and deterministic schedule helpers only; no live state and no
Services. Everything is derived from the explicit inputs and seed.
]]

local Pacing = {}

Pacing.MaxConcurrentOffers = 2
Pacing.MaxScheduleEvents = 8
Pacing.MinCrewSize = 1
Pacing.MaxCrewSize = 4
Pacing.MinWindowSeconds = 60
Pacing.MaxWindowSeconds = 360

Pacing.BaseQuietSeconds = 40
Pacing.CrewQuietReductionPerMember = 3
Pacing.MaxCrewQuietReduction = 9
Pacing.HullSafeFraction = 0.75
Pacing.HullCriticalFraction = 0.30
Pacing.DamagedHullQuietMultiplier = 1.35
Pacing.CriticalHullQuietMultiplier = 2.0

Pacing.CrewCooldownReductionPerMember = 1.5
Pacing.MaxCrewCooldownReduction = 6
Pacing.DamagedHullCooldownMultiplier = 1.2
Pacing.CriticalHullCooldownMultiplier = 1.5

Pacing.BaseIntensityBudget = 4
Pacing.CrewBudgetPerMember = 1.5
Pacing.MaxIntensityBudget = 8
Pacing.DamagedHullBudgetMultiplier = 0.75
Pacing.CriticalHullBudgetMultiplier = 0.5

Pacing.HullBands = table.freeze({
	Healthy = "Healthy",
	Damaged = "Damaged",
	Critical = "Critical",
})

Pacing.AllowedPhases = table.freeze({
	ActiveVoyage = true,
})

Pacing.PhaseOrder = table.freeze({ "ActiveVoyage" })

local ObjectivePacing = {
	InvestigateDistressSignal = {
		MinWindowSeconds = 180,
		MaxWindowSeconds = 300,
		CooldownSeconds = 120,
		Intensity = 1,
	},
	WreckEvidence = {
		MinWindowSeconds = 240,
		MaxWindowSeconds = 360,
		CooldownSeconds = 150,
		Intensity = 1.5,
	},
	ReefSurvey = {
		MinWindowSeconds = 200,
		MaxWindowSeconds = 320,
		CooldownSeconds = 140,
		Intensity = 1,
	},
	UnusualCatch = {
		MinWindowSeconds = 150,
		MaxWindowSeconds = 240,
		CooldownSeconds = 110,
		Intensity = 1,
	},
	MonsterTrail = {
		MinWindowSeconds = 120,
		MaxWindowSeconds = 200,
		CooldownSeconds = 180,
		Intensity = 2,
	},
	StormCrossing = {
		MinWindowSeconds = 90,
		MaxWindowSeconds = 180,
		CooldownSeconds = 200,
		Intensity = 2,
	},
	RecoverDriftingCargo = {
		MinWindowSeconds = 160,
		MaxWindowSeconds = 260,
		CooldownSeconds = 130,
		Intensity = 1.5,
	},
}

local ObjectiveOrder = {
	"InvestigateDistressSignal",
	"WreckEvidence",
	"ReefSurvey",
	"UnusualCatch",
	"MonsterTrail",
	"StormCrossing",
	"RecoverDriftingCargo",
}

for _, entry in pairs(ObjectivePacing) do
	table.freeze(entry)
end
Pacing.ObjectivePacing = table.freeze(ObjectivePacing)
Pacing.ObjectiveOrder = table.freeze(ObjectiveOrder)

local function isFiniteNumber(value: any): boolean
	return type(value) == "number" and value == value and value ~= math.huge and value ~= -math.huge
end

local function isFiniteInteger(value: any): boolean
	return isFiniteNumber(value) and value == math.floor(value)
end

function Pacing.SanitizeCrewSize(crewSize: any): number
	local n = tonumber(crewSize)
	if n == nil or n ~= n then
		return Pacing.MinCrewSize
	end
	n = math.floor(n)
	return math.clamp(n, Pacing.MinCrewSize, Pacing.MaxCrewSize)
end

function Pacing.SanitizeHullFraction(hullFraction: any): number
	local n = tonumber(hullFraction)
	if n == nil or n ~= n then
		return 1
	end
	return math.clamp(n, 0, 1)
end

function Pacing.GetHullBand(hullFraction: number): string
	local fraction = Pacing.SanitizeHullFraction(hullFraction)
	if fraction <= Pacing.HullCriticalFraction then
		return Pacing.HullBands.Critical
	end
	if fraction < Pacing.HullSafeFraction then
		return Pacing.HullBands.Damaged
	end
	return Pacing.HullBands.Healthy
end

function Pacing.GetObjectivePacing(objectiveId: string)
	if type(objectiveId) ~= "string" then
		return nil
	end
	return ObjectivePacing[objectiveId]
end

function Pacing.GetIntensity(objectiveId: string): number?
	local entry = Pacing.GetObjectivePacing(objectiveId)
	return if entry ~= nil then entry.Intensity else nil
end

function Pacing.EffectiveQuietSeconds(crewSize: number, hullFraction: number): number
	local crew = Pacing.SanitizeCrewSize(crewSize)
	local band = Pacing.GetHullBand(hullFraction)
	local quiet = Pacing.BaseQuietSeconds
	quiet -= math.min(Pacing.MaxCrewQuietReduction, (crew - 1) * Pacing.CrewQuietReductionPerMember)
	if band == Pacing.HullBands.Critical then
		quiet *= Pacing.CriticalHullQuietMultiplier
	elseif band == Pacing.HullBands.Damaged then
		quiet *= Pacing.DamagedHullQuietMultiplier
	end
	return math.max(1, math.floor(quiet + 0.5))
end

function Pacing.EffectiveCooldown(baseCooldownSeconds: number, crewSize: number, hullFraction: number): number
	local base = if isFiniteNumber(baseCooldownSeconds) then math.max(1, baseCooldownSeconds) else 1
	local crew = Pacing.SanitizeCrewSize(crewSize)
	local band = Pacing.GetHullBand(hullFraction)
	local cooldown = base
	cooldown -= math.min(Pacing.MaxCrewCooldownReduction, (crew - 1) * Pacing.CrewCooldownReductionPerMember)
	if band == Pacing.HullBands.Critical then
		cooldown *= Pacing.CriticalHullCooldownMultiplier
	elseif band == Pacing.HullBands.Damaged then
		cooldown *= Pacing.DamagedHullCooldownMultiplier
	end
	return math.max(1, math.floor(cooldown + 0.5))
end

function Pacing.EffectiveCooldownFor(objectiveId: string, crewSize: number, hullFraction: number): number?
	local entry = Pacing.GetObjectivePacing(objectiveId)
	if entry == nil then
		return nil
	end
	return Pacing.EffectiveCooldown(entry.CooldownSeconds, crewSize, hullFraction)
end

function Pacing.EffectiveIntensityBudget(crewSize: number, hullFraction: number): number
	local crew = Pacing.SanitizeCrewSize(crewSize)
	local band = Pacing.GetHullBand(hullFraction)
	local budget = Pacing.BaseIntensityBudget + (crew - 1) * Pacing.CrewBudgetPerMember
	budget = math.min(budget, Pacing.MaxIntensityBudget)
	if band == Pacing.HullBands.Critical then
		budget *= Pacing.CriticalHullBudgetMultiplier
	elseif band == Pacing.HullBands.Damaged then
		budget *= Pacing.DamagedHullBudgetMultiplier
	end
	return math.max(1, math.floor(budget + 0.5))
end

function Pacing.IsAllowedPhase(phase: any): boolean
	return type(phase) == "string" and Pacing.AllowedPhases[phase] == true
end

function Pacing.CanSpawnInPhase(phase: any): (boolean, string?)
	if Pacing.IsAllowedPhase(phase) then
		return true, nil
	end
	return false, "Objectives cannot spawn in phase: " .. tostring(phase)
end

function Pacing.CanOffer(context: any): (boolean, string?)
	if type(context) ~= "table" then
		return false, "Offer context is required."
	end
	local phaseOk, phaseReason = Pacing.CanSpawnInPhase(context.Phase)
	if not phaseOk then
		return false, phaseReason
	end
	local activeCount = if isFiniteInteger(context.ActiveCount) then math.max(0, context.ActiveCount) else 0
	if activeCount >= Pacing.MaxConcurrentOffers then
		return false, "Concurrent objective limit reached."
	end
	local activeIntensity = if isFiniteNumber(context.ActiveIntensity) then math.max(0, context.ActiveIntensity) else 0
	local budget = Pacing.EffectiveIntensityBudget(context.CrewSize, context.HullFraction)
	if activeIntensity >= budget then
		return false, "No intensity budget remaining."
	end
	return true, nil
end

function Pacing.IsQuietNow(now: number, quietUntil: number?): boolean
	if not isFiniteNumber(now) or not isFiniteNumber(quietUntil) then
		return false
	end
	return now < quietUntil
end

function Pacing.WithinBudget(events: { any }, crewSize: number, hullFraction: number): boolean
	if type(events) ~= "table" then
		return false
	end
	local total = 0
	for _, event in ipairs(events) do
		local intensity = if type(event) == "table" then event.Intensity else nil
		if not isFiniteNumber(intensity) then
			return false
		end
		total += intensity
	end
	return total <= Pacing.EffectiveIntensityBudget(crewSize, hullFraction) + 1e-9
end

function Pacing.CreateRng(seed: number)
	local rawSeed = tonumber(seed)
	local safeSeed = if rawSeed ~= nil and rawSeed == rawSeed and rawSeed ~= math.huge and rawSeed ~= -math.huge
		then math.floor(math.abs(rawSeed))
		else 0
	local state = (safeSeed % 2147483646) + 1
	for _ = 1, 4 do
		state = (state * 48271) % 2147483647
	end
	local rng = { Seed = safeSeed }
	function rng:NextNumber(minValue: number?, maxValue: number?): number
		state = (state * 16807) % 2147483647
		local unit = (state - 1) / 2147483646
		if minValue == nil and maxValue == nil then
			return unit
		end
		local lo = minValue or 0
		local hi = maxValue or 0
		return lo + (hi - lo) * unit
	end
	function rng:NextInteger(minValue: number, maxValue: number): number
		local a = math.floor(minValue or 1)
		local b = math.floor(maxValue or a)
		if b < a then
			a, b = b, a
		end
		return a + math.floor(self:NextNumber(0, 1) * (b - a + 1.0000001))
	end
	return rng
end

function Pacing.RollWindowSeconds(rng: any, objectiveId: string): number?
	if type(rng) ~= "table" or type(rng.NextInteger) ~= "function" then
		return nil
	end
	local entry = Pacing.GetObjectivePacing(objectiveId)
	if entry == nil then
		return nil
	end
	return rng:NextInteger(entry.MinWindowSeconds, entry.MaxWindowSeconds)
end

function Pacing.BuildSchedule(seed: number, options: any): { any }
	local events = {}
	if type(options) ~= "table" then
		return events
	end
	local phaseOk = Pacing.CanSpawnInPhase(options.Phase)
	if not phaseOk then
		return events
	end
	local crew = Pacing.SanitizeCrewSize(options.CrewSize)
	local hull = Pacing.SanitizeHullFraction(options.HullFraction)
	local startAt = if isFiniteNumber(options.StartAt) and options.StartAt > 0 then math.floor(options.StartAt) else 0
	local maxEvents = Pacing.MaxScheduleEvents
	if isFiniteInteger(options.MaxEvents) then
		maxEvents = math.clamp(options.MaxEvents, 1, Pacing.MaxScheduleEvents)
	end

	local candidates = {}
	local seen = {}
	local requested = if type(options.ObjectiveIds) == "table" then options.ObjectiveIds else ObjectiveOrder
	for _, objectiveId in ipairs(requested) do
		if type(objectiveId) == "string" and not seen[objectiveId] and ObjectivePacing[objectiveId] ~= nil then
			seen[objectiveId] = true
			table.insert(candidates, objectiveId)
		end
	end
	if #candidates == 0 then
		return events
	end

	local rng = Pacing.CreateRng(seed)
	local quiet = Pacing.EffectiveQuietSeconds(crew, hull)
	local remainingBudget = Pacing.EffectiveIntensityBudget(crew, hull)
	local cooldowns = {}
	for _, objectiveId in ipairs(candidates) do
		cooldowns[objectiveId] = Pacing.EffectiveCooldownFor(objectiveId, crew, hull) or 1
	end

	local lastEndByObjective = {}
	local cursor = startAt

	while #events < maxEvents do
		local chosenId: string? = nil
		local chosenEntry = nil
		local offset = rng:NextInteger(0, #candidates - 1)
		for step = 0, #candidates - 1 do
			local index = ((offset + step) % #candidates) + 1
			local objectiveId = candidates[index]
			local entry = ObjectivePacing[objectiveId]
			if entry ~= nil and entry.Intensity <= remainingBudget + 1e-9 then
				local lastEnd = lastEndByObjective[objectiveId]
				local ready = lastEnd == nil or cursor >= lastEnd + cooldowns[objectiveId]
				if ready then
					chosenId = objectiveId
					chosenEntry = entry
					break
				end
			end
		end
		if chosenId == nil or chosenEntry == nil then
			break
		end

		local duration = rng:NextInteger(chosenEntry.MinWindowSeconds, chosenEntry.MaxWindowSeconds)
		local endAt = cursor + duration
		local quietUntil = endAt + quiet
		local event = {
			ObjectiveId = chosenId,
			StartAt = cursor,
			EndAt = endAt,
			DurationSeconds = duration,
			QuietUntil = quietUntil,
			Intensity = chosenEntry.Intensity,
			CooldownSeconds = cooldowns[chosenId],
		}
		table.insert(events, event)
		remainingBudget -= chosenEntry.Intensity
		lastEndByObjective[chosenId] = endAt
		cursor = quietUntil
	end

	return events
end

function Pacing.ValidatePacingTable(objectiveIds: { string }?): (boolean, { string })
	local errors = {}
	local checkList = objectiveIds
	if checkList == nil then
		checkList = ObjectiveOrder
	end
	for _, objectiveId in ipairs(checkList) do
		local entry = ObjectivePacing[objectiveId]
		if entry == nil then
			table.insert(errors, "Missing pacing entry: " .. tostring(objectiveId))
		else
			if not isFiniteInteger(entry.MinWindowSeconds) or entry.MinWindowSeconds < Pacing.MinWindowSeconds then
				table.insert(errors, "Invalid MinWindowSeconds for " .. objectiveId)
			end
			if not isFiniteInteger(entry.MaxWindowSeconds) or entry.MaxWindowSeconds > Pacing.MaxWindowSeconds then
				table.insert(errors, "Invalid MaxWindowSeconds for " .. objectiveId)
			end
			if entry.MaxWindowSeconds < entry.MinWindowSeconds then
				table.insert(errors, "Window range inverted for " .. objectiveId)
			end
			if not isFiniteInteger(entry.CooldownSeconds) or entry.CooldownSeconds < 1 then
				table.insert(errors, "Invalid CooldownSeconds for " .. objectiveId)
			end
			if not isFiniteNumber(entry.Intensity) or entry.Intensity <= 0 then
				table.insert(errors, "Invalid Intensity for " .. objectiveId)
			end
		end
	end
	return #errors == 0, errors
end

return table.freeze(Pacing)
