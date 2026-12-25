--!strict
--[[
MonsterEncounterRules - pure pacing, telegraph and deterministic twist helpers
for the Kraken / Abyssal Serpent encounters. No services, Instances or RNG
objects: the orchestrator (MonsterEncounterService) remains the single owner of
phase state and applies these values to its existing timeline.
]]

local MonsterEncounterRules = {}

MonsterEncounterRules.SoloTelegraphMultiplier = 1.25
MonsterEncounterRules.SoloVulnerableMultiplier = 1.25
MonsterEncounterRules.SoloDamageMultiplier = 0.8
MonsterEncounterRules.MinApproachSeconds = 2.0
MonsterEncounterRules.ApproachSeconds = 2.5
MonsterEncounterRules.ClueSeconds = 7.0
MonsterEncounterRules.MinCounterplaySeconds = 3.0
MonsterEncounterRules.SoloAttackCycles = 3
MonsterEncounterRules.MaxAttackCyclesCap = 5
MonsterEncounterRules.DefaultTelegraphSeconds = 3.0
MonsterEncounterRules.DefaultVulnerableSeconds = 4.5
MonsterEncounterRules.DefaultAttackDamage = 12
MonsterEncounterRules.DefaultAttackInterval = 8.0
MonsterEncounterRules.DefaultRetreatSeconds = 4.0

local OUTCOME_COPY = {
	Defeated = { Title = "Monster defeated!", Body = "driven beneath the waves" },
	DrivenOff = { Title = "Monster driven off!", Body = "breaks away from the ship" },
	Escaped = { Title = "You escaped the monster", Body = "falls astern as you sail clear" },
}

local OBJECTIVES = {
	Kraken = "Break the grapple: brace the struck side, then harpoon the weak point after the strike.",
	AbyssalSerpent = "Turn the bow into its pass, brace the struck side, then harpoon the weak point.",
}

local CLUE_VARIANTS = {
	Kraken = {
		{ Id = "DistantShadow", Title = "A shadow below", Body = "Something vast tracks the hull, deep and slow." },
		{ Id = "TentacleContact", Title = "Something tests the hull", Body = "A tentacle brushes the planking — the Kraken is near." },
		{ Id = "PartialReveal", Title = "The water darkens", Body = "A pale shape rises beside the hull, then sinks again." },
	},
	AbyssalSerpent = {
		{ Id = "WakeParallel", Title = "A wake beside the ship", Body = "A long wake runs parallel to the hull." },
		{ Id = "PartialReveal", Title = "Ridges in the swell", Body = "A ridged back breaks the surface, then slips under." },
		{ Id = "DamagedRigging", Title = "Rigging parts overhead", Body = "Something strikes the rigging and is gone." },
	},
}

local DEFAULT_CLUE_VARIANTS = {
	{ Id = "DistantShadow", Title = "A shadow below", Body = "Something vast tracks the hull, deep and slow." },
	{ Id = "TentacleContact", Title = "Something tests the hull", Body = "A tentacle brushes the planking." },
	{ Id = "WakeParallel", Title = "A wake beside the ship", Body = "A long wake runs parallel to the hull." },
	{ Id = "DamagedRigging", Title = "Rigging parts overhead", Body = "Something strikes the rigging and is gone." },
}

local APPROACH_VARIANTS = {
	Kraken = {
		{ Id = "DistantShadow", RevealText = "A vast shadow rises off the port bow." },
		{ Id = "TentacleContact", RevealText = "Tentacles curl over the rail — it means to grapple the ship." },
		{ Id = "UnderHullPass", RevealText = "The hull shudders as it passes beneath the keel." },
	},
	AbyssalSerpent = {
		{ Id = "WakeParallel", RevealText = "A long wake runs parallel to the ship — it is circling." },
		{ Id = "PartialReveal", RevealText = "A ridged back breaks the surface beside the hull." },
		{ Id = "UnderHullPass", RevealText = "The serpent slides beneath the hull and turns for a pass." },
	},
	Default = {
		{ Id = "DistantShadow", RevealText = "Something huge rises beside the ship." },
	},
}

local function finite(value: any, fallback: number): number
	local n = tonumber(value)
	if n == nil or n ~= n or n == math.huge or n == -math.huge then
		return fallback
	end
	return n
end

local function asSpec(spec: any): any
	if type(spec) == "table" then
		return spec
	end
	return {}
end

local function hash(seed: any, salt: any): number
	local s = (math.floor(math.abs(finite(seed, 1))) % 2147483646) + 1
	local k = math.floor(math.abs(finite(salt, 1))) % 2147483646
	s = (s + k * 7919) % 2147483647
	s = (s * 48271) % 2147483647
	s = (s * 48271) % 2147483647
	return s
end

local function pickFrom(list: { any }, seed: any, salt: any): any
	if type(list) ~= "table" or #list == 0 then
		return nil
	end
	local index = (hash(seed, salt) % #list) + 1
	return list[index]
end

function MonsterEncounterRules.TelegraphDuration(spec: any, solo: boolean?): number
	local base = math.max(0.5, finite(asSpec(spec).TelegraphSeconds, MonsterEncounterRules.DefaultTelegraphSeconds))
	local mult = if solo == true then MonsterEncounterRules.SoloTelegraphMultiplier else 1.0
	return base * mult
end

function MonsterEncounterRules.VulnerableDuration(spec: any, solo: boolean?): number
	local base = math.max(1.0, finite(asSpec(spec).VulnerableSeconds, MonsterEncounterRules.DefaultVulnerableSeconds))
	local mult = if solo == true then MonsterEncounterRules.SoloVulnerableMultiplier else 1.0
	return base * mult
end

--- Fair counterplay window: never shorter than MinCounterplaySeconds.
function MonsterEncounterRules.CounterplaySeconds(spec: any, solo: boolean?): number
	return math.max(MonsterEncounterRules.MinCounterplaySeconds, MonsterEncounterRules.VulnerableDuration(spec, solo))
end

function MonsterEncounterRules.AttackDamage(spec: any, solo: boolean?): number
	local base = math.max(0, finite(asSpec(spec).AttackDamage, MonsterEncounterRules.DefaultAttackDamage))
	local mult = if solo == true then MonsterEncounterRules.SoloDamageMultiplier else 1.0
	return base * mult
end

function MonsterEncounterRules.MaxAttackCycles(crew: number?): number
	local count = math.clamp(math.floor(finite(crew, 1)), 1, 4)
	if count <= 1 then
		return MonsterEncounterRules.SoloAttackCycles
	end
	return math.min(MonsterEncounterRules.MaxAttackCyclesCap, MonsterEncounterRules.SoloAttackCycles + (count - 1))
end

function MonsterEncounterRules.ApproachDuration(spec: any): number
	local interval = math.max(0, finite(asSpec(spec).AttackInterval, MonsterEncounterRules.DefaultAttackInterval))
	local telegraph = math.max(0, finite(asSpec(spec).TelegraphSeconds, MonsterEncounterRules.DefaultTelegraphSeconds))
	return math.max(MonsterEncounterRules.MinApproachSeconds, interval - telegraph)
end

function MonsterEncounterRules.RetreatDuration(spec: any): number
	return math.max(0, finite(asSpec(spec).RetreatSeconds, MonsterEncounterRules.DefaultRetreatSeconds))
end

--- Deterministic attack side from encounter seed + attack ordinal (no shared RNG draw).
function MonsterEncounterRules.AttackSide(encounterSeed: number?, attackIndex: number?): string
	local index = math.max(1, math.floor(finite(attackIndex, 1)))
	local roll = hash(encounterSeed, index * 31 + 17) % 2
	return if roll == 0 then "PORT" else "STARBOARD"
end

function MonsterEncounterRules.CrewBand(crew: number?): number
	return math.clamp(math.floor(finite(crew, 1)), 1, 4)
end

function MonsterEncounterRules.EncounterObjective(monsterId: string?, spec: any?): string
	if type(spec) == "table" and type(spec.Objective) == "string" and spec.Objective ~= "" then
		return spec.Objective
	end
	if monsterId ~= nil and OBJECTIVES[monsterId] ~= nil then
		return OBJECTIVES[monsterId]
	end
	local style = type(spec) == "table" and spec.AttackStyle or nil
	if style == "Pass" then
		return OBJECTIVES.AbyssalSerpent
	end
	if style == "Grapple" then
		return OBJECTIVES.Kraken
	end
	return "Brace the struck side, then harpoon the weak point when it opens."
end

function MonsterEncounterRules.ClueVariant(monsterId: string?, seed: number?, index: number?): any
	local list = monsterId ~= nil and CLUE_VARIANTS[monsterId] or DEFAULT_CLUE_VARIANTS
	local chosen = pickFrom(list, seed, (finite(index, 1) * 13) + 5)
	return chosen or DEFAULT_CLUE_VARIANTS[1]
end

function MonsterEncounterRules.ApproachVariant(monsterId: string?, seed: number?, index: number?): any
	local list = monsterId ~= nil and APPROACH_VARIANTS[monsterId] or nil
	local chosen = pickFrom(list or APPROACH_VARIANTS.Default, seed, (finite(index, 1) * 17) + 3)
	return chosen or APPROACH_VARIANTS.Default[1]
end

function MonsterEncounterRules.TelegraphWarning(monsterId: string?, spec: any?, side: string?, solo: boolean?): any
	local safeSide = if side == "PORT" or side == "STARBOARD" then side else "STARBOARD"
	local lower = string.lower(safeSide)
	local telegraphSeconds = MonsterEncounterRules.TelegraphDuration(spec, solo)
	local style = type(spec) == "table" and spec.AttackStyle or "Grapple"
	local title, body, counterplay
	if style == "Pass" then
		title = "Serpent pass — " .. safeSide
		body = string.format("It is lining up a pass on the %s bow — turn the bow into the pass and brace.", lower)
		counterplay = "Hold your heading into the pass; harpoon the weak point after impact."
	else
		title = "Tentacle grab — " .. safeSide
		body = string.format("It is reaching for the %s rail — brace the hull, then strike the exposed weak point.", lower)
		counterplay = "Brace the struck side; the weak point opens after the strike."
	end
	return {
		Side = safeSide,
		MonsterId = monsterId,
		AttackStyle = style,
		TelegraphSeconds = telegraphSeconds,
		Title = title,
		Body = body,
		Counterplay = counterplay,
		Objective = MonsterEncounterRules.EncounterObjective(monsterId, spec),
	}
end

function MonsterEncounterRules.VulnerableNotice(monsterId: string?, spec: any?, solo: boolean?): any
	local seconds = MonsterEncounterRules.CounterplaySeconds(spec, solo)
	local style = type(spec) == "table" and spec.AttackStyle or "Grapple"
	local body = if monsterId == "Kraken" and style == "Grapple"
		then "The tentacle is braced on the rail — harpoon the weak point now."
		elseif style == "Pass"
			then "The serpent surfaces — harpoon the weak point before it dives."
			else "The monster surfaces — fire the harpoons now."
	return {
		Title = "Weak point exposed!",
		Body = body,
		Seconds = seconds,
		Objective = MonsterEncounterRules.EncounterObjective(monsterId, spec),
	}
end

function MonsterEncounterRules.OutcomeCopy(monsterId: string?, spec: any?, outcome: string?): any
	local key = if outcome == "Defeated" or outcome == "DrivenOff" or outcome == "Escaped" then outcome else "DrivenOff"
	local copy = OUTCOME_COPY[key]
	local displayName = type(spec) == "table" and tostring(spec.DisplayName) or tostring(monsterId or "Monster")
	return {
		Title = copy.Title,
		Body = displayName .. " — " .. copy.Body .. ".",
		Outcome = key,
	}
end

--- Compact pacing description used by tests and QA (all durations in seconds).
function MonsterEncounterRules.Pacing(spec: any, solo: boolean?): any
	return {
		TelegraphSeconds = MonsterEncounterRules.TelegraphDuration(spec, solo),
		AttackSeconds = math.max(0, finite(asSpec(spec).AttackSeconds, 1.0)),
		CounterplaySeconds = MonsterEncounterRules.CounterplaySeconds(spec, solo),
		ApproachSeconds = MonsterEncounterRules.ApproachDuration(spec),
		RetreatSeconds = MonsterEncounterRules.RetreatDuration(spec),
		Damage = MonsterEncounterRules.AttackDamage(spec, solo),
	}
end

return table.freeze(MonsterEncounterRules)
