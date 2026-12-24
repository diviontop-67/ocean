--!strict
--[[
RefitCatalog - the three launch ship refit lines. Prices / rank gates are
initial balance values kept in one table for playtest tuning.
]]

local Catalog = {
	HullReinforcement = {
		DisplayName = "Hull Reinforcement",
		MaxLevel = 3,
		Costs = { 100, 250, 500 },
		RankRequired = { 1, 2, 4 },
		Description = "Increases the ship's structural durability modestly.",
		ShipAttribute = "Refit_HullLevel",
	},
	SailHandling = {
		DisplayName = "Sail Handling",
		MaxLevel = 3,
		Costs = { 100, 250, 500 },
		RankRequired = { 1, 2, 4 },
		Description = "Improves sail response without removing the need to steer.",
		ShipAttribute = "Refit_SailLevel",
	},
	HarpoonWinch = {
		DisplayName = "Harpoon Winch",
		MaxLevel = 3,
		Costs = { 125, 275, 525 },
		RankRequired = { 1, 2, 4 },
		Description = "Improves cable handling and reload convenience, not a large damage multiplier.",
		ShipAttribute = "Refit_WinchLevel",
	},
}

local Order = { "HullReinforcement", "SailHandling", "HarpoonWinch" }

return table.freeze({
	Refits = table.freeze(Catalog),
	Order = table.freeze(Order),
})
