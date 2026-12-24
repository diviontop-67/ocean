--!strict
--[[
ItemCatalog - launch salvage / reward item definitions used by the shared
voyage cargo manifest, wreck nodes and ambient events.
]]

local Items = {
	ScrapWood = { DisplayName = "Scrap Timber", UnitWeight = 4, UnitMarks = 8, Category = "Salvage" },
	ScrapMetal = { DisplayName = "Scrap Metal", UnitWeight = 5, UnitMarks = 15, Category = "Salvage" },
	OldRope = { DisplayName = "Old Rope", UnitWeight = 2, UnitMarks = 6, Category = "Salvage" },
	RecoveredCompass = { DisplayName = "Recovered Compass", UnitWeight = 1, UnitMarks = 22, Category = "Relic" },
	SilverRelic = { DisplayName = "Silver Relic", UnitWeight = 1, UnitMarks = 40, Category = "Relic" },
	CaptainLogPage = { DisplayName = "Captain's Log Page", UnitWeight = 1, UnitMarks = 18, Category = "Discovery" },
	TradeGoods = { DisplayName = "Trade Goods", UnitWeight = 8, UnitMarks = 28, Category = "Cargo" },
	RareRelic = { DisplayName = "Rare Relic", UnitWeight = 1, UnitMarks = 40, Category = "Relic" },
	SalvageTimber = { DisplayName = "Salvaged Timber Bundle", UnitWeight = 4, UnitMarks = 8, Category = "Salvage" },
	RopeBundle = { DisplayName = "Rope Bundle", UnitWeight = 2, UnitMarks = 6, Category = "Salvage" },
	MetalFittings = { DisplayName = "Metal Fittings Crate", UnitWeight = 5, UnitMarks = 15, Category = "Salvage" },
}

local Order = {
	"ScrapWood",
	"ScrapMetal",
	"OldRope",
	"RecoveredCompass",
	"CaptainLogPage",
	"TradeGoods",
	"SilverRelic",
	"RareRelic",
}

return table.freeze({
	Items = table.freeze(Items),
	Order = table.freeze(Order),
	Get = function(key: string)
		return Items[key]
	end,
})
