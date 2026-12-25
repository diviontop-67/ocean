--!nonstrict
--[[
StormRockFormationCatalog - pure single source of truth for the storm-sea
rock formations shared by the server rock builder (StormOceanServer), visual
VFX consumers (StormShoreVfx, StormFoamVfx) and audio site placement.

Entries mirror the rocks built by StormOceanServer.buildRockWorld():
  - StormIslandMain: main island cluster at StormOceanConfig.Island
    (X=30, Z=-26), collision footprint ~25 x 22 studs, peak ~10.2 above sea.
  - StormOutcrop_01..12: deterministic offshore outcrops; collision body half
    extents = width * 0.8 by depth * 0.8.

Fields (kept explicit so every consumer reads one table):
  Key                  unique formation key (also StormRockProxies FormationKey)
  Kind                 "Island" | "Outcrop"
  X, Z                 world position of the formation centre
  Radius               collision footprint half-extent ~ max(width, depth) * 0.8
                       (legacy values rounded to 0.1; main island = 14.0)
  Width, Depth         procedural layout width/depth (studs)
  Yaw                  layout yaw (degrees)
  TopY, PeakHeight     crown top Y / peak height above sea level
  WaterlineHeight      vertical embed of the visual base below sea level
  VisualAssetKey       TempestTideAssets.Landmarks template key (SeaStack_*)
  FoamRadius           foam ring reach (Radius * 1.5; island = 20)
  SprayCount           windward spray emitter count (2 narrow, 3 broad)
  WindwardOffset       windward face = center - windDir * Radius * WindwardOffset
  RevealMinDistance    StormRevealLandmark min lightning reveal distance
  RevealMaxDistance    StormRevealLandmark max lightning reveal distance
  RevealPriority       StormRevealLandmark reveal priority
  RevealCooldown       StormRevealLandmark reveal cooldown (seconds)
  Palette              procedural greybox fallback palette key ("Dark"/"WetMid")

Pure module: no services, no side effects, no mutation.
]]

local StormRockFormationCatalog = {}

StormRockFormationCatalog.IslandKey = "StormIslandMain"
StormRockFormationCatalog.DefaultWindwardOffset = 0.82

StormRockFormationCatalog.Formations = {
	-- Main island (StormOceanConfig.Island.X/Z = 30, -26).
	{
		Key = "StormIslandMain",
		Kind = "Island",
		X = 30,
		Z = -26,
		Radius = 14.0,
		Width = 17.5,
		Depth = 16.0,
		Yaw = 0,
		TopY = 12.0,
		PeakHeight = 12.0,
		WaterlineHeight = 1.5,
		VisualAssetKey = "SeaStack_BasaltCluster_A",
		FoamRadius = 20.0,
		SprayCount = 3,
		WindwardOffset = 0.82,
		RevealMinDistance = 36,
		RevealMaxDistance = 540,
		RevealPriority = 1.0,
		RevealCooldown = 14,
		Palette = "Dark",
	},

	-- Offshore outcrops (formerly StormOceanServer ROCK_OUTCROPS).
	{
		Key = "StormOutcrop_01",
		Kind = "Outcrop",
		X = -22,
		Z = 44,
		Radius = 6.4,
		Width = 8.0,
		Depth = 6.8,
		Yaw = 18,
		TopY = 7.5,
		PeakHeight = 7.5,
		WaterlineHeight = 1.5,
		VisualAssetKey = "SeaStack_LowBoulder_A",
		FoamRadius = 9.6,
		SprayCount = 2,
		WindwardOffset = 0.82,
		RevealMinDistance = 24,
		RevealMaxDistance = 460,
		RevealPriority = 0.925,
		RevealCooldown = 12,
		Palette = "Dark",
	},
	{
		Key = "StormOutcrop_02",
		Kind = "Outcrop",
		X = 32,
		Z = 32,
		Radius = 8.4,
		Width = 10.5,
		Depth = 9.0,
		Yaw = -24,
		TopY = 10.0,
		PeakHeight = 10.0,
		WaterlineHeight = 1.75,
		VisualAssetKey = "SeaStack_BasaltCluster_A",
		FoamRadius = 12.6,
		SprayCount = 2,
		WindwardOffset = 0.82,
		RevealMinDistance = 24,
		RevealMaxDistance = 460,
		RevealPriority = 1.05,
		RevealCooldown = 14,
		Palette = "Dark",
	},
	{
		Key = "StormOutcrop_03",
		Kind = "Outcrop",
		X = -10,
		Z = 62,
		Radius = 5.6,
		Width = 7.0,
		Depth = 6.2,
		Yaw = 42,
		TopY = 6.5,
		PeakHeight = 6.5,
		WaterlineHeight = 2.0,
		VisualAssetKey = "SeaStack_LowBoulder_A",
		FoamRadius = 8.4,
		SprayCount = 2,
		WindwardOffset = 0.82,
		RevealMinDistance = 24,
		RevealMaxDistance = 460,
		RevealPriority = 0.875,
		RevealCooldown = 10,
		Palette = "WetMid",
	},
	{
		Key = "StormOutcrop_04",
		Kind = "Outcrop",
		X = -62,
		Z = 34,
		Radius = 9.6,
		Width = 12.0,
		Depth = 10.0,
		Yaw = 11,
		TopY = 12.5,
		PeakHeight = 12.5,
		WaterlineHeight = 1.5,
		VisualAssetKey = "SeaStack_Arch_A",
		FoamRadius = 14.4,
		SprayCount = 3,
		WindwardOffset = 0.82,
		RevealMinDistance = 24,
		RevealMaxDistance = 460,
		RevealPriority = 1.05,
		RevealCooldown = 12,
		Palette = "Dark",
	},
	{
		Key = "StormOutcrop_05",
		Kind = "Outcrop",
		X = 65,
		Z = 38,
		Radius = 7.2,
		Width = 9.0,
		Depth = 8.0,
		Yaw = -52,
		TopY = 8.5,
		PeakHeight = 8.5,
		WaterlineHeight = 1.75,
		VisualAssetKey = "SeaStack_BasaltCluster_A",
		FoamRadius = 10.8,
		SprayCount = 2,
		WindwardOffset = 0.82,
		RevealMinDistance = 24,
		RevealMaxDistance = 460,
		RevealPriority = 0.975,
		RevealCooldown = 14,
		Palette = "WetMid",
	},
	{
		Key = "StormOutcrop_06",
		Kind = "Outcrop",
		X = 28,
		Z = 106,
		Radius = 8.8,
		Width = 11.0,
		Depth = 9.5,
		Yaw = 33,
		TopY = 11.5,
		PeakHeight = 11.5,
		WaterlineHeight = 2.0,
		VisualAssetKey = "SeaStack_Arch_A",
		FoamRadius = 13.2,
		SprayCount = 3,
		WindwardOffset = 0.82,
		RevealMinDistance = 24,
		RevealMaxDistance = 460,
		RevealPriority = 1.05,
		RevealCooldown = 10,
		Palette = "Dark",
	},
	{
		Key = "StormOutcrop_07",
		Kind = "Outcrop",
		X = -38,
		Z = 82,
		Radius = 6.8,
		Width = 8.5,
		Depth = 7.2,
		Yaw = -15,
		TopY = 7.0,
		PeakHeight = 7.0,
		WaterlineHeight = 1.5,
		VisualAssetKey = "SeaStack_Shelf_A",
		FoamRadius = 10.2,
		SprayCount = 2,
		WindwardOffset = 0.82,
		RevealMinDistance = 24,
		RevealMaxDistance = 460,
		RevealPriority = 0.9,
		RevealCooldown = 12,
		Palette = "WetMid",
	},
	{
		Key = "StormOutcrop_08",
		Kind = "Outcrop",
		X = -82,
		Z = -47,
		Radius = 8.0,
		Width = 10.0,
		Depth = 8.5,
		Yaw = -38,
		TopY = 10.5,
		PeakHeight = 10.5,
		WaterlineHeight = 1.75,
		VisualAssetKey = "SeaStack_Fang_A",
		FoamRadius = 12.0,
		SprayCount = 2,
		WindwardOffset = 0.82,
		RevealMinDistance = 24,
		RevealMaxDistance = 460,
		RevealPriority = 1.05,
		RevealCooldown = 14,
		Palette = "Dark",
	},
	{
		Key = "StormOutcrop_09",
		Kind = "Outcrop",
		X = -115,
		Z = -4,
		Radius = 6.0,
		Width = 7.5,
		Depth = 7.0,
		Yaw = 64,
		TopY = 6.5,
		PeakHeight = 6.5,
		WaterlineHeight = 2.0,
		VisualAssetKey = "SeaStack_LowBoulder_A",
		FoamRadius = 9.0,
		SprayCount = 2,
		WindwardOffset = 0.82,
		RevealMinDistance = 24,
		RevealMaxDistance = 460,
		RevealPriority = 0.875,
		RevealCooldown = 10,
		Palette = "WetMid",
	},
	{
		Key = "StormOutcrop_10",
		Kind = "Outcrop",
		X = 101,
		Z = -27,
		Radius = 10.0,
		Width = 12.5,
		Depth = 10.5,
		Yaw = -9,
		TopY = 13.0,
		PeakHeight = 13.0,
		WaterlineHeight = 1.5,
		VisualAssetKey = "SeaStack_Fang_A",
		FoamRadius = 15.0,
		SprayCount = 3,
		WindwardOffset = 0.82,
		RevealMinDistance = 24,
		RevealMaxDistance = 460,
		RevealPriority = 1.05,
		RevealCooldown = 12,
		Palette = "Dark",
	},
	{
		Key = "StormOutcrop_11",
		Kind = "Outcrop",
		X = 112,
		Z = -65,
		Radius = 7.0,
		Width = 8.8,
		Depth = 7.6,
		Yaw = 47,
		TopY = 8.0,
		PeakHeight = 8.0,
		WaterlineHeight = 1.75,
		VisualAssetKey = "SeaStack_Shelf_A",
		FoamRadius = 10.5,
		SprayCount = 2,
		WindwardOffset = 0.82,
		RevealMinDistance = 24,
		RevealMaxDistance = 460,
		RevealPriority = 0.95,
		RevealCooldown = 14,
		Palette = "WetMid",
	},
	{
		Key = "StormOutcrop_12",
		Kind = "Outcrop",
		X = 75,
		Z = -130,
		Radius = 9.2,
		Width = 11.5,
		Depth = 9.8,
		Yaw = -63,
		TopY = 11.0,
		PeakHeight = 11.0,
		WaterlineHeight = 2.0,
		VisualAssetKey = "SeaStack_BasaltCluster_A",
		FoamRadius = 13.8,
		SprayCount = 3,
		WindwardOffset = 0.82,
		RevealMinDistance = 24,
		RevealMaxDistance = 460,
		RevealPriority = 1.05,
		RevealCooldown = 10,
		Palette = "Dark",
	},
}

-- Canonical SeaStack key aliases from the legacy/original sea-stack kit names.
-- Used only to locate an authored template under
-- ReplicatedStorage.TempestTideAssets.Landmarks; never fabricates an asset.
local TEMPLATE_ALIASES = {
	SeaStack_Arch_A = { "SeaStack_Twin_A" },
	SeaStack_Fang_A = { "SeaStack_Spire_A" },
	SeaStack_Shelf_A = { "SeaStack_Broad_A" },
	SeaStack_BasaltCluster_A = { "SeaStack_Broad_A", "SeaStack_Twin_A" },
	SeaStack_LowBoulder_A = { "SeaStack_Rubble_A" },
}

StormRockFormationCatalog.ByKey = {}
StormRockFormationCatalog.Outcrops = {}
for _, formation in ipairs(StormRockFormationCatalog.Formations) do
	StormRockFormationCatalog.ByKey[formation.Key] = formation
	if formation.Kind == "Outcrop" then
		StormRockFormationCatalog.Outcrops[#StormRockFormationCatalog.Outcrops + 1] = formation
	end
end

StormRockFormationCatalog.Count = #StormRockFormationCatalog.Formations
StormRockFormationCatalog.OutcropCount = #StormRockFormationCatalog.Outcrops

function StormRockFormationCatalog.get(key: string)
	return StormRockFormationCatalog.ByKey[key]
end

function StormRockFormationCatalog.getIsland()
	return StormRockFormationCatalog.ByKey[StormRockFormationCatalog.IslandKey]
end

function StormRockFormationCatalog.getAll()
	return StormRockFormationCatalog.Formations
end

function StormRockFormationCatalog.getOutcrops()
	return StormRockFormationCatalog.Outcrops
end

function StormRockFormationCatalog.getOutcrop(index: number)
	return StormRockFormationCatalog.Outcrops[index]
end

function StormRockFormationCatalog.isKey(key: string): boolean
	return StormRockFormationCatalog.ByKey[key] ~= nil
end

-- Ordered candidate template names for a formation (or raw VisualAssetKey).
-- First entry is always the catalog VisualAssetKey.
function StormRockFormationCatalog.getTemplateCandidates(formation: any)
	local key = formation
	if type(formation) == "table" then
		key = formation.VisualAssetKey
	end
	local out = {}
	if type(key) ~= "string" or key == "" then
		return out
	end
	out[1] = key
	for _, alias in ipairs(TEMPLATE_ALIASES[key] or {}) do
		if alias ~= key then
			out[#out + 1] = alias
		end
	end
	return out
end

-- Nearest formation whose radius circle contains (x, z) expanded by margin.
function StormRockFormationCatalog.findNear(x: number, z: number, margin: number?)
	local extra = tonumber(margin) or 0
	local best, bestDist = nil, math.huge
	for _, f in ipairs(StormRockFormationCatalog.Formations) do
		local dx = x - f.X
		local dz = z - f.Z
		local d = math.sqrt(dx * dx + dz * dz)
		if d - f.Radius <= extra and d < bestDist then
			best, bestDist = f, d
		end
	end
	return best
end

return StormRockFormationCatalog
