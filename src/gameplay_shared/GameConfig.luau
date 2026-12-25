--!strict
--[[
GameConfig - shared launch-scope constants for the Tempest Tide pre-model
gameplay systems. Pure data (no services / Instances) so both Roblox server /
client modules and Lune tests can require it.
]]

local GameConfig = {}

GameConfig.Version = 2
GameConfig.MapBounds = {
	MinX = -950,
	MaxX = 750,
	MinZ = -650,
	MaxZ = 950,
}

GameConfig.Tunnel = {
	Origin = Vector3.new(-420, 4, 420),
	PortalCenter = Vector3.new(-420, 0, 270),
	Spawn = Vector3.new(-420, 0.5, 398),
	RefitPointPosition = Vector3.new(-420, 2, 372),
	ReturnZonePosition = Vector3.new(-420, 6, 322),
	ReturnZoneSize = Vector3.new(120, 56, 130),
	SafeZoneMinZ = 285,
}

GameConfig.Map = {
	StartingTunnel = {
		Id = "StartingTunnel",
		DisplayName = "The Starting Tunnel",
		Position = Vector3.new(-420, 4, 320),
		DiscoveryRadius = 220,
	},
	BrokenFleet = {
		Id = "BrokenFleet",
		DisplayName = "The Broken Fleet",
		Position = Vector3.new(150, 2, 110),
		DiscoveryRadius = 190,
		ApproachRadius = 60,
	},
	LanternHouse = {
		Id = "LanternHouse",
		DisplayName = "The Lantern House",
		Position = Vector3.new(-140, 3, 190),
		DiscoveryRadius = 180,
		ApproachRadius = 55,
	},
}

GameConfig.Limits = {
	CargoMaxUnits = 100,
	HungerMaximum = 100,
	HungerDrainPerMinute = 2.5,
	CookSeconds = 30, -- authoritative value mirrors CookingRules.CookSeconds (30s single-slot cooker)
	MaxCrew = 4,
	RefitPointMaxDistance = 16,
	SalvageNodeMaxDistance = 12,
	SalvageNodeMaxDistanceTolerance = 1,
	ShipInteractionMaxDistance = 16,
	CrewPingMaxPer10Seconds = 5,
	CrewPingToastSeconds = 4,
	TutorialCueSeconds = 10,
	TutorialCooldownSeconds = 7,
	ReturnSpeedLimit = 14,
	SettlementRetryLimit = 3,
	AutosaveSeconds = 90,
	ProfileSaveRetries = 3,
	ProfileSaveBackoff = 1.5,
	ProfileLeaseSeconds = 120,
	MaxProcessedSettlements = 50,
}

GameConfig.Timings = {
	AmbientFirstMin = 75,
	AmbientFirstMax = 115,
	AmbientNextMin = 80,
	AmbientNextMax = 140,
	AmbientMaxPerVoyage = 3,
	MonsterSecondChance = 0.15,
	MonsterMaxPerVoyage = 2,
	MonsterFirstClueMin = 180,
	MonsterFirstClueMax = 300,
	MonsterFirstRevealMin = 300,
	MonsterFirstRevealMax = 540,
	MonsterSecondCooldown = 120,
}

GameConfig.SalvageNodePositions = {
	BrokenFleet = {
		{ NodeId = "BrokenFleet_Crate_01", Offset = Vector3.new(-16, 5, 4), LootTableId = "WreckCommon", SearchSeconds = 3 },
		{ NodeId = "BrokenFleet_Crate_02", Offset = Vector3.new(14, 6, -8), LootTableId = "WreckCommon", SearchSeconds = 3 },
		{ NodeId = "BrokenFleet_Crate_03", Offset = Vector3.new(2, 8, 15), LootTableId = "WreckCommon", SearchSeconds = 4 },
		{ NodeId = "BrokenFleet_CaptainsLocker", Offset = Vector3.new(-4, 4, -18), LootTableId = "WreckRare", SearchSeconds = 5 },
		{ NodeId = "BrokenFleet_Hold_01", Offset = Vector3.new(20, 2, 17), LootTableId = "WreckCommon", SearchSeconds = 3 },
	},
}

GameConfig.AmbientEvents = {
	FloatingCargo = { DisplayName = "Floating cargo", LifetimeSeconds = 150, RewardLootTable = "AmbientCargo" },
	FishShoal = { DisplayName = "Unusual fish shoal", LifetimeSeconds = 120 },
	DistressLight = { DisplayName = "Distress light", LifetimeSeconds = 150, RewardLootTable = "DistressCache" },
}

GameConfig.StationIds = {
	Helm = "Helm",
	ForeSailTrim = "ForeSailTrim",
	MainSailTrim = "MainSailTrim",
	AnchorWindlass = "AnchorWindlass",
	BilgePump = "BilgePump",
	RepairPointPort = "RepairPointPort",
	RepairPointStarboard = "RepairPointStarboard",
	HarpoonPort = "HarpoonPort",
	HarpoonStarboard = "HarpoonStarboard",
	FishingRail = "FishingRail",
	GalleyCooker = "GalleyCooker",
	NavigationTable = "NavigationTable",
	CargoHatch = "CargoHatch",
}

return GameConfig
