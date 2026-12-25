--!strict
--[[
MonsterCatalog - launch roster (Kraken grappler, Abyssal Serpent pursuer) with
server-authoritative health, damage, telegraph, vulnerability and reward data.
]]

local MonsterCatalog = {
	Kraken = {
		Id = "Kraken",
		DisplayName = "The Kraken",
		Kind = "Grappler",
		AttackStyle = "Grapple",
		Objective = "Break the grapple: brace the struck side, then harpoon the weak point after the strike.",
		RetreatBehavior = "GripBroken",
		CounterplayHint = "Brace the struck rail; the weak point opens after the tentacle strikes.",
		BaseHealth = 100,
		HealthPerExtraCrew = 40,
		MaxHealth = 260,
		AttackDamage = 16,
		LeakZone = "MidPort",
		LeakZones = { Port = "MidPort", Starboard = "MidStarboard" },
		LeakSeverity = 0.55,
		TelegraphSeconds = 3.0,
		AttackSeconds = 1.2,
		VulnerableSeconds = 5.0,
		RetreatSeconds = 4.0,
		AttackInterval = 9.0,
		HarpoonDamage = 24,
		HarpoonCooldown = 1.1,
		EscapeDistance = 260,
		EscapeAfterSeconds = 120,
		Rewards = {
			Escaped = { Marks = 15, CaptainXP = 25 },
			DrivenOff = { Marks = 40, CaptainXP = 60 },
			Defeated = { Marks = 75, CaptainXP = 100 },
		},
		AudioClue = "kraken_clue",
		AudioReveal = "kraken_reveal",
		AudioAttack = "kraken_attack",
	},
	AbyssalSerpent = {
		Id = "AbyssalSerpent",
		DisplayName = "The Abyssal Serpent",
		Kind = "Pursuer",
		AttackStyle = "Pass",
		Objective = "Turn the bow into its pass, brace the struck side, then harpoon the weak point.",
		RetreatBehavior = "LostInterest",
		CounterplayHint = "Turn into the pass; harpoon the weak point while the serpent surfaces.",
		BaseHealth = 110,
		HealthPerExtraCrew = 45,
		MaxHealth = 290,
		AttackDamage = 14,
		LeakZone = "BowStarboard",
		LeakZones = { Port = "BowPort", Starboard = "BowStarboard" },
		LeakSeverity = 0.45,
		TelegraphSeconds = 2.6,
		AttackSeconds = 1.0,
		VulnerableSeconds = 4.5,
		RetreatSeconds = 4.0,
		AttackInterval = 8.0,
		HarpoonDamage = 26,
		HarpoonCooldown = 1.0,
		EscapeDistance = 280,
		EscapeAfterSeconds = 120,
		Rewards = {
			Escaped = { Marks = 15, CaptainXP = 25 },
			DrivenOff = { Marks = 45, CaptainXP = 65 },
			Defeated = { Marks = 80, CaptainXP = 110 },
		},
		AudioClue = "serpent_clue",
		AudioReveal = "serpent_reveal",
		AudioAttack = "serpent_attack",
	},
}

local Order = { "Kraken", "AbyssalSerpent" }

function MonsterCatalog.Get(id: string)
	return MonsterCatalog[id]
end

function MonsterCatalog.HealthFor(id: string, crewCount: number): number
	local spec = MonsterCatalog[id]
	if type(spec) ~= "table" then
		return 100
	end
	local extra = math.clamp(math.floor(tonumber(crewCount) or 1) - 1, 0, 3)
	return math.min(spec.MaxHealth, spec.BaseHealth + spec.HealthPerExtraCrew * extra)
end

function MonsterCatalog.Pick(seed: number, index: number?): string
	-- Deterministic server-side species roll from the voyage/encounter seed;
	-- avoids a fixed Kraken-then-Serpent alternation while remaining pure and
	-- reproducible for tests. `index` mixes in the encounter ordinal.
	local s = (math.floor(math.abs(tonumber(seed) or 1)) % 2147483646) + 1
	s = (s * 48271) % 2147483647
	s = (s * 48271) % 2147483647
	local i = math.max(1, math.floor(tonumber(index) or 1))
	s = (s + (i - 1) * 104729 + 7919) % 2147483647
	s = (s * 16807) % 2147483647
	return Order[(s % #Order) + 1]
end

return table.freeze({
	Roster = table.freeze(MonsterCatalog),
	Order = table.freeze(Order),
	Get = MonsterCatalog.Get,
	HealthFor = MonsterCatalog.HealthFor,
	Pick = MonsterCatalog.Pick,
})
