--!strict
--[[
VoyageRules - pure gameplay phase transition table and major-monster plan math.
Guaranteed first monster (100%), optional second monster (15%), max two.
]]

local VoyageRules = {}

VoyageRules.SecondMonsterChance = 0.15
VoyageRules.MaxMajorMonsters = 2
VoyageRules.FirstClueMinSeconds = 180
VoyageRules.FirstClueMaxSeconds = 300
VoyageRules.FirstRevealMinSeconds = 300
VoyageRules.FirstRevealMaxSeconds = 540
VoyageRules.SecondMonsterCooldownSeconds = 120

VoyageRules.Phases = table.freeze({
	AwaitingValidatedPlayers = "AwaitingValidatedPlayers",
	TunnelPreparation = "TunnelPreparation",
	Departing = "Departing",
	ActiveVoyage = "ActiveVoyage",
	MonsterEncounter = "MonsterEncounter",
	ReturningToTunnel = "ReturningToTunnel",
	Debrief = "Debrief",
	RescuedAfterShipLoss = "RescuedAfterShipLoss",
	Aborted = "Aborted",
	Closed = "Closed",
})

VoyageRules.AllowedTransitions = table.freeze({
	AwaitingValidatedPlayers = table.freeze({ TunnelPreparation = true, Aborted = true }),
	TunnelPreparation = table.freeze({ Departing = true, Aborted = true }),
	Departing = table.freeze({ ActiveVoyage = true, Aborted = true }),
	ActiveVoyage = table.freeze({ MonsterEncounter = true, ReturningToTunnel = true, RescuedAfterShipLoss = true, Aborted = true }),
	MonsterEncounter = table.freeze({ ActiveVoyage = true, ReturningToTunnel = true, RescuedAfterShipLoss = true, Aborted = true }),
	ReturningToTunnel = table.freeze({ Debrief = true, RescuedAfterShipLoss = true, Aborted = true }),
	RescuedAfterShipLoss = table.freeze({ Debrief = true, Aborted = true }),
	Debrief = table.freeze({ Closed = true, Aborted = true }),
	Aborted = table.freeze({ Closed = true }),
	Closed = table.freeze({}),
})

function VoyageRules.CanTransition(fromPhase: string, toPhase: string): boolean
	if fromPhase == toPhase then
		return true
	end
	local allowed = VoyageRules.AllowedTransitions[fromPhase]
	return allowed ~= nil and allowed[toPhase] == true
end

function VoyageRules.IsActiveCombatPhase(phase: string): boolean
	return phase == "ActiveVoyage" or phase == "MonsterEncounter"
end

function VoyageRules.HungerDrainsInPhase(phase: string): boolean
	return phase == "ActiveVoyage" or phase == "MonsterEncounter"
end

local function makeRng(seed: number)
	local state = (math.floor(math.abs(seed)) % 2147483646) + 1
	for _ = 1, 4 do
		state = (state * 48271) % 2147483647
	end
	local rng = {}
	function rng:NextNumber(a: number?, b: number?): number
		state = (state * 16807) % 2147483647
		local unit = (state - 1) / 2147483646
		if a == nil and b == nil then
			return unit
		end
		local lo = a or 0
		local hi = b or 0
		return lo + (hi - lo) * unit
	end
	function rng:NextInteger(lo: number, hi: number): number
		local a = math.floor(lo or 1)
		local b = math.floor(hi or a)
		if b < a then
			a, b = b, a
		end
		return a + math.floor(self:NextNumber(0, 1) * (b - a + 1.0000001))
	end
	return rng
end

function VoyageRules.BuildEncounterPlan(seed: number)
	local safeSeed = math.floor(tonumber(seed) or 0)
	local rng = makeRng(safeSeed)
	local total = 1
	if rng:NextNumber() < VoyageRules.SecondMonsterChance then
		total = 2
	end
	local clueAt = rng:NextNumber(VoyageRules.FirstClueMinSeconds, VoyageRules.FirstClueMaxSeconds)
	local revealAt = rng:NextNumber(
		math.max(VoyageRules.FirstRevealMinSeconds, clueAt + 60),
		math.max(VoyageRules.FirstRevealMaxSeconds, clueAt + 90)
	)
	return {
		Seed = safeSeed,
		GuaranteedCount = 1,
		PlannedCount = math.min(total, VoyageRules.MaxMajorMonsters),
		SpawnedCount = 0,
		FirstClueAt = clueAt,
		FirstRevealAt = revealAt,
		SecondCooldown = VoyageRules.SecondMonsterCooldownSeconds,
		SecondChance = VoyageRules.SecondMonsterChance,
	}
end

return table.freeze(VoyageRules)
