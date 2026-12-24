--!strict
--[[
SalvageLootTables - weighted loot tables for Broken Fleet search nodes and
ambient salvage events. Each table is an ordered array so seeded rolls are
reproducible.
]]

local Tables = {
	WreckCommon = {
		{ ItemId = "ScrapWood", Weight = 45, Min = 2, Max = 5 },
		{ ItemId = "ScrapMetal", Weight = 30, Min = 1, Max = 3 },
		{ ItemId = "OldRope", Weight = 20, Min = 1, Max = 2 },
		{ ItemId = "RecoveredCompass", Weight = 5, Min = 1, Max = 1 },
	},
	WreckRare = {
		{ ItemId = "ScrapMetal", Weight = 35, Min = 2, Max = 4 },
		{ ItemId = "OldRope", Weight = 30, Min = 2, Max = 3 },
		{ ItemId = "SilverRelic", Weight = 25, Min = 1, Max = 1 },
		{ ItemId = "CaptainLogPage", Weight = 10, Min = 1, Max = 1 },
	},
	AmbientCargo = {
		{ ItemId = "TradeGoods", Weight = 35, Min = 1, Max = 1 },
		{ ItemId = "ScrapWood", Weight = 25, Min = 1, Max = 3 },
		{ ItemId = "OldRope", Weight = 25, Min = 1, Max = 2 },
		{ ItemId = "ScrapMetal", Weight = 15, Min = 1, Max = 2 },
	},
	DistressCache = {
		{ ItemId = "ScrapMetal", Weight = 30, Min = 1, Max = 3 },
		{ ItemId = "OldRope", Weight = 25, Min = 1, Max = 2 },
		{ ItemId = "RecoveredCompass", Weight = 20, Min = 1, Max = 1 },
		{ ItemId = "CaptainLogPage", Weight = 15, Min = 1, Max = 1 },
		{ ItemId = "RareRelic", Weight = 10, Min = 1, Max = 1 },
	},
}

local SalvageLootTables = {}

function SalvageLootTables.Get(tableId: string): { any }?
	return Tables[tableId]
end

function SalvageLootTables.Roll(tableId: string, rng: any, itemCatalog: { [string]: any }?): { [string]: number }
	local entries = Tables[tableId]
	if type(entries) ~= "table" then
		return {}
	end
	local total = 0
	for _, entry in ipairs(entries) do
		total += math.max(0, tonumber(entry.Weight) or 0)
	end
	if total <= 0 then
		return {}
	end
	local roll = rng:NextNumber(0, total)
	local cursor = 0
	local chosen = entries[#entries]
	for _, entry in ipairs(entries) do
		cursor += math.max(0, tonumber(entry.Weight) or 0)
		if roll <= cursor then
			chosen = entry
			break
		end
	end
	if chosen == nil then
		return {}
	end
	if itemCatalog ~= nil and itemCatalog[chosen.ItemId] == nil then
		return {}
	end
	local minimum = math.max(1, math.floor(tonumber(chosen.Min) or 1))
	local maximum = math.max(minimum, math.floor(tonumber(chosen.Max) or minimum))
	return { [chosen.ItemId] = rng:NextInteger(minimum, maximum) }
end

function SalvageLootTables.ValidItemIds(): { [string]: boolean }
	local out: { [string]: boolean } = {}
	for _, entries in pairs(Tables) do
		for _, entry in ipairs(entries) do
			out[entry.ItemId] = true
		end
	end
	return out
end

return table.freeze({
	Tables = table.freeze(Tables),
	Get = SalvageLootTables.Get,
	Roll = SalvageLootTables.Roll,
	ValidItemIds = SalvageLootTables.ValidItemIds,
})
