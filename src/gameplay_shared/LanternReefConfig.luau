--!strict
--[[
LanternReefConfig - single source of truth for the Lantern Reef habitat.

Shared by the underwater habitat/fauna systems, POI notice and the server-side
fishing probability system so the visible reef and the reef fishing bonus refer
to the same world region. Pure data + pure helpers (safe to require from Lune
tests and from both ReplicatedStorage.GameplayShared / UnderwaterShared).

Placement notes:
- Near Lantern House (-140, 190) but offset off the direct tunnel -> Broken
  Fleet sailing lane by ~15 studs edge clearance (ship half-beam ~9).
- Shallow top band (3-12 studs below mean water); decorative meshes have no
  collision so they never obstruct the helm or block navigation.
]]

local LanternReefConfig = {}

LanternReefConfig.Id = "LanternReef"
LanternReefConfig.DisplayName = "Lantern Reef"
LanternReefConfig.POIId = "LanternHouse"
LanternReefConfig.CenterX = -100
LanternReefConfig.CenterZ = 150
LanternReefConfig.Radius = 34
LanternReefConfig.DiscoveryRadius = 130
LanternReefConfig.ApproachRadius = 42
LanternReefConfig.MinDepth = 3
LanternReefConfig.MaxDepth = 12
LanternReefConfig.TargetDepth = 8
LanternReefConfig.Seed = 864213
LanternReefConfig.PlacementSeed = 97531
LanternReefConfig.MinSpacing = 4.2

-- Species used by the visible reef schools and the fishing bonus table.
LanternReefConfig.Species = {
	"ReefFish",
	"Koi",
	"LongBass",
	"LargemouthBass",
	"Herring",
	"Mackerel",
}

LanternReefConfig.FishSchoolPlan = {
	desktop = {
		{ species = "ReefFish", schools = 3 },
		{ species = "Koi", schools = 1 },
		{ species = "LongBass", schools = 1 },
		{ species = "LargemouthBass", schools = 1 },
		{ species = "Herring", schools = 1 },
		{ species = "Mackerel", schools = 1 },
	},
	mobile = {
		{ species = "ReefFish", schools = 1 },
		{ species = "Koi", schools = 1 },
		{ species = "LongBass", schools = 1 },
		{ species = "LargemouthBass", schools = 1 },
	},
}

LanternReefConfig.FishingBonus = {
	ReefFish = 1.8,
	LongBass = 1.5,
	LargemouthBass = 1.7,
	Koi = 2.4,
	Herring = 0.8,
	Mackerel = 0.8,
}

LanternReefConfig.AssetKeys = {
	Hero = "Coral_ReefCluster_A",
	Coral = {
		"Coral_ReefCluster_A",
		"Coral_Branching_A",
		"Coral_Fan_A",
		"Coral_Mound_A",
	},
	Rocks = {
		"ReefRock_Shelf_A",
		"ReefRock_Shelf_B",
		"ReefRock_Boulder_A",
	},
	Kelp = {
		"Kelp_Cluster_A",
	},
	Fish = {
		ReefFish = "Fish_ReefFish_A",
		Koi = "Fish_Koi_A",
		LongBass = "Fish_LongBass_A",
		LargemouthBass = "Fish_LargemouthBass_A",
		Herring = "Fish_Herring_A",
		Mackerel = "Fish_Mackerel_A",
	},
}

LanternReefConfig.Budgets = {
	desktop = {
		HeroFormations = 2,
		Coral = 10,
		Rock = 6,
		Kelp = 4,
		FishSchools = 8,
		Fish = 48,
	},
	mobile = {
		HeroFormations = 1,
		Coral = 4,
		Rock = 3,
		Kelp = 1,
		FishSchools = 4,
		Fish = 18,
	},
}

-- Render/cull distances (studs from camera) for hero reef formations.
LanternReefConfig.LODDistances = {
	Hero = 0,
	Near = 80,
	Far = 180,
	Silhouette = 300,
}

function LanternReefConfig.IsInReef(x: number, z: number, pad: number?): boolean
	if type(x) ~= "number" or type(z) ~= "number" or x ~= x or z ~= z then
		return false
	end
	local dx = x - LanternReefConfig.CenterX
	local dz = z - LanternReefConfig.CenterZ
	local r = LanternReefConfig.Radius + (tonumber(pad) or 0)
	return dx * dx + dz * dz <= r * r
end

function LanternReefConfig.DistanceToCenter(x: number, z: number): number
	if type(x) ~= "number" or type(z) ~= "number" or x ~= x or z ~= z then
		return math.huge
	end
	local dx = x - LanternReefConfig.CenterX
	local dz = z - LanternReefConfig.CenterZ
	return math.sqrt(dx * dx + dz * dz)
end

function LanternReefConfig.SpeciesMultiplier(speciesKey: string): number
	if type(speciesKey) ~= "string" then
		return 1
	end
	return tonumber(LanternReefConfig.FishingBonus[speciesKey]) or 1
end

function LanternReefConfig.GetBudget(tier: string?): any
	if tier == "mobile" or tier == "Mobile" then
		return LanternReefConfig.Budgets.mobile
	end
	return LanternReefConfig.Budgets.desktop
end

return LanternReefConfig
