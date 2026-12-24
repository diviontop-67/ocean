--!strict
--[[
HungerRules - pure hunger clamp/drain/restore math. Cooked fish restore hunger
only according to rarity: Common 20, Uncommon 35, Rare 55, Epic 75, Legendary 100.
]]

local HungerRules = {}

HungerRules.Maximum = 100
HungerRules.DrainPerMinute = 2.5
HungerRules.HungerByRarity = table.freeze({
	Common = 20,
	Uncommon = 35,
	Rare = 55,
	Epic = 75,
	Legendary = 100,
})

function HungerRules.Clamp(value: number): number
	if value ~= value or value == math.huge or value == -math.huge then
		return HungerRules.Maximum
	end
	return math.clamp(value, 0, HungerRules.Maximum)
end

function HungerRules.Drain(current: number, elapsedSeconds: number): number
	local safeDt = math.max(0, tonumber(elapsedSeconds) or 0)
	local base = if current == current and current ~= math.huge and current ~= -math.huge then current else HungerRules.Maximum
	local loss = HungerRules.DrainPerMinute * (safeDt / 60)
	return HungerRules.Clamp(base - loss)
end

function HungerRules.Restore(current: number, amount: number): number
	local base = if current == current and current ~= math.huge and current ~= -math.huge then current else 0
	return HungerRules.Clamp(base + math.max(0, tonumber(amount) or 0))
end

function HungerRules.GetRarityRestore(rarity: string): number
	return HungerRules.HungerByRarity[rarity] or 0
end

function HungerRules.RestoreForRarity(current: number, rarity: string): number
	return HungerRules.Restore(current, HungerRules.GetRarityRestore(rarity))
end

return table.freeze(HungerRules)
