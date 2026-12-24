--!strict
--[[
ProgressionConfig - Captain Rank thresholds, XP/Marks rewards and cosmetic
unlocks. Pure data for ProgressionService and tests.
]]

local XP_THRESHOLDS = { 0, 100, 250, 450, 700, 1000, 1350, 1750, 2200, 2700 }

local Rewards = {
	VoyageReturnedXP = 50,
	VoyageLostXP = 10,
	DiscoveryBrokenFleetXP = 60,
	DiscoveryLanternHouseXP = 60,
	DiscoveryTunnelXP = 10,
	MonsterEscapedXP = 25,
	MonsterDrivenOffXP = 60,
	MonsterDefeatedXP = 100,
	MonsterEscapedMarks = 15,
	MonsterDrivenOffMarks = 40,
	MonsterDefeatedMarks = 75,
	FirstFishSpeciesXP = 10,
	FishCookedXP = 5,
	SalvageXPPer10Marks = 1,
}

local RankTitles = {
	"Deckhand",
	"Helmsman",
	"Boatswain",
	"First Mate",
	"Captain",
	"Master Mariner",
	"Storm Skipper",
	"Fleet Captain",
	"Sea Sovereign",
	"Legend of the Tempest",
}

return table.freeze({
	XPThresholds = table.freeze(XP_THRESHOLDS),
	MaxRank = #XP_THRESHOLDS,
	Rewards = table.freeze(Rewards),
	RankTitles = table.freeze(RankTitles),
	RefitLines = table.freeze({ "HullReinforcement", "SailHandling", "HarpoonWinch" }),
})
