--!nonstrict
--[[
	UnderwaterConfig
	Shared, pure configuration for the Tempest Tide underwater world.

	Three depth-banded habitat zones anchored to the real seabed:
	  ShallowKelp  15-30 studs   kelp edge / shallow reef
	  RockyShelf   30-60 studs   rocky reef shelf
	  DeepWreck    60-100+ studs deep wreck pocket

	Owns: zone definitions, depth classification, deterministic placement
	seeds, species/habitat tags, tier budgets (desktop/mobile), placement
	exclusion regions (tunnel / ship spawn / storm island), seabed Y resolution
	(StormOceanConfig.OceanFloorY with fallback) and logical asset-key lookup
	against assets/models/underwater/asset_manifest.json.

	No Roblox services are touched at require time so the module is safe to
	require from pure Lune tests.
]]

local UnderwaterConfig = {}

UnderwaterConfig.MeanWaterLevel = 0
UnderwaterConfig.FallbackFloorY = -150
UnderwaterConfig.AssetManifestPath = "assets/models/underwater/asset_manifest.json"
UnderwaterConfig.DefaultTier = "desktop"
UnderwaterConfig.Tiers = { "desktop", "mobile" }

-- Optional shared Lantern Reef region (GameplayShared.LanternReefConfig).
-- Falls back to identical embedded constants when unavailable (e.g. pure tests).
local function loadLanternReefConfig(): any
	local ok, result = pcall(function()
		if script ~= nil and script.Parent ~= nil and script.Parent.Parent ~= nil then
			local gp = script.Parent.Parent:FindFirstChild("GameplayShared")
			if gp ~= nil then
				local mod = gp:FindFirstChild("LanternReefConfig")
				if mod ~= nil then
					return require(mod)
				end
			end
		end
		return nil
	end)
	if ok and type(result) == "table" then
		return result
	end
	local ok2, result2 = pcall(function()
		return require("../gameplay_shared/LanternReefConfig")
	end)
	if ok2 and type(result2) == "table" then
		return result2
	end
	return nil
end
local ReefCfg = loadLanternReefConfig()

-- Logical keys must match assets/models/underwater/asset_manifest.json.
UnderwaterConfig.AssetKeys = {
	Rocks = { "ReefRock_Shelf_A", "ReefRock_Shelf_B", "ReefRock_Boulder_A", "ReefRock_Arch_A" },
	Coral = { "Coral_Branching_A", "Coral_Fan_A", "Coral_Mound_A", "Sponge_Tube_A", "Anemone_A", "Coral_ReefCluster_A" },
	Kelp = { "Kelp_Cluster_A", "Kelp_Cluster_B" },
	Wreck = { "Wreck_Timber_A", "Wreck_Crate_A", "Wreck_Rope_A" },
	Fish = {
		"Fish_Herring_A",
		"Fish_Cod_A",
		"Fish_Ling_A",
		"Fish_Mackerel_A",
		"Fish_Anglerfish_A",
		"Fish_ReefFish_A",
		"Fish_LongBass_A",
		"Fish_LargemouthBass_A",
		"Fish_Koi_A",
	},
}

-- Placement exclusions. Zones and every prop must stay outside these regions.
UnderwaterConfig.Exclusions = {
	-- Tunnel + cave + ship spawn corridor (ship spawns at -420, 0.5, 398;
	-- gate/portal at -420, 0, 270; tunnel extends along +Z toward 470).
	{ Id = "TunnelShipCorridor", Kind = "box", MinX = -490, MaxX = -350, MinZ = 200, MaxZ = 520 },
	{ Id = "ShipSpawn", Kind = "circle", X = -420, Z = 398, Radius = 48 },
	{ Id = "StormIsland", Kind = "circle", X = 30, Z = -26, Radius = 82 },
}

local function zoneBudget(desktop, mobile)
	return {
		desktop = desktop,
		mobile = mobile,
	}
end

UnderwaterConfig.Zones = {
	{
		Id = "ShallowKelp",
		Name = "Shallow Kelp Edge",
		MinDepth = 15,
		MaxDepth = 30,
		TargetDepth = 22,
		Seed = 314159,
		PlacementSeed = 90210,
		Center = { X = 95, Z = -155 },
		Radius = 55,
		MinSpacing = 5.5,
		Species = { "Herring", "Mackerel", "Crab" },
		HabitatTags = { "Shallow", "Kelp", "Reef" },
		AssetKeys = {
			Rock = { "ReefRock_Shelf_A", "ReefRock_Shelf_B", "ReefRock_Boulder_A" },
			Coral = { "Coral_Branching_A", "Coral_Mound_A", "Anemone_A" },
			Kelp = { "Kelp_Cluster_A", "Kelp_Cluster_B" },
			Wreck = {},
		},
		Budgets = zoneBudget(
			{ Rock = 12, Coral = 8, Kelp = 16, Fish = 40 },
			{ Rock = 5, Coral = 3, Kelp = 7, Fish = 16 }
		),
	},
	{
		Id = "RockyShelf",
		Name = "Rocky Reef Shelf",
		MinDepth = 30,
		MaxDepth = 60,
		TargetDepth = 45,
		Seed = 271828,
		PlacementSeed = 481516,
		Center = { X = 235, Z = -95 },
		Radius = 70,
		MinSpacing = 6.5,
		Species = { "Cod", "Mackerel", "Lobster", "Urchin" },
		HabitatTags = { "Rocky", "Reef", "Shelf" },
		AssetKeys = {
			Rock = { "ReefRock_Shelf_A", "ReefRock_Shelf_B", "ReefRock_Boulder_A", "ReefRock_Arch_A" },
			Coral = { "Coral_Branching_A", "Coral_Fan_A", "Coral_Mound_A", "Sponge_Tube_A" },
			Kelp = { "Kelp_Cluster_A", "Kelp_Cluster_B" },
			Wreck = {},
		},
		Budgets = zoneBudget(
			{ Rock = 20, Coral = 16, Kelp = 8, Fish = 36 },
			{ Rock = 8, Coral = 6, Kelp = 3, Fish = 14 }
		),
	},
	{
		Id = "DeepWreck",
		Name = "Deep Wreck Pocket",
		MinDepth = 60,
		MaxDepth = math.huge,
		TargetDepth = 82,
		Seed = 161803,
		PlacementSeed = 112358,
		Center = { X = -140, Z = -270 },
		Radius = 65,
		MinSpacing = 7.0,
		Species = { "Ling", "Anglerfish", "Lobster" },
		HabitatTags = { "Deep", "Wreck", "Trench" },
		AssetKeys = {
			Rock = { "ReefRock_Boulder_A", "ReefRock_Shelf_A", "ReefRock_Arch_A" },
			Coral = { "Coral_Mound_A", "Sponge_Tube_A" },
			Kelp = {},
			Wreck = { "Wreck_Timber_A", "Wreck_Crate_A", "Wreck_Rope_A" },
		},
		Budgets = zoneBudget(
			{ Rock = 16, Coral = 8, Kelp = 4, Fish = 24 },
			{ Rock = 6, Coral = 3, Kelp = 2, Fish = 10 }
		),
	},
	{
		Id = (ReefCfg and ReefCfg.Id) or "LanternReef",
		Name = (ReefCfg and ReefCfg.DisplayName) or "Lantern Reef",
		MinDepth = tonumber(ReefCfg and ReefCfg.MinDepth) or 3,
		MaxDepth = tonumber(ReefCfg and ReefCfg.MaxDepth) or 12,
		TargetDepth = tonumber(ReefCfg and ReefCfg.TargetDepth) or 8,
		Seed = tonumber(ReefCfg and ReefCfg.Seed) or 864213,
		PlacementSeed = tonumber(ReefCfg and ReefCfg.PlacementSeed) or 97531,
		Center = {
			X = tonumber(ReefCfg and ReefCfg.CenterX) or -100,
			Z = tonumber(ReefCfg and ReefCfg.CenterZ) or 150,
		},
		Radius = tonumber(ReefCfg and ReefCfg.Radius) or 34,
		MinSpacing = tonumber(ReefCfg and ReefCfg.MinSpacing) or 4.2,
		Species = if ReefCfg ~= nil and type(ReefCfg.Species) == "table"
			then table.clone(ReefCfg.Species)
			else { "ReefFish", "Koi", "LongBass", "LargemouthBass", "Herring", "Mackerel" },
		HabitatTags = { "Coral", "Reef", "Shallow", "Sanctuary" },
		HeroCoralKey = (ReefCfg and ReefCfg.AssetKeys and ReefCfg.AssetKeys.Hero) or "Coral_ReefCluster_A",
		HeroCoralBudget = {
			desktop = tonumber(ReefCfg and ReefCfg.Budgets and ReefCfg.Budgets.desktop and ReefCfg.Budgets.desktop.HeroFormations) or 2,
			mobile = tonumber(ReefCfg and ReefCfg.Budgets and ReefCfg.Budgets.mobile and ReefCfg.Budgets.mobile.HeroFormations) or 1,
		},
		NoCollisionProxies = true,
		AssetKeys = {
			Rock = { "ReefRock_Shelf_A", "ReefRock_Boulder_A", "ReefRock_Shelf_B" },
			Coral = { "Coral_ReefCluster_A", "Coral_Branching_A", "Coral_Fan_A", "Coral_Mound_A" },
			Kelp = { "Kelp_Cluster_A" },
			Wreck = {},
		},
		Budgets = zoneBudget(
			{
				Rock = tonumber(ReefCfg and ReefCfg.Budgets and ReefCfg.Budgets.desktop and ReefCfg.Budgets.desktop.Rock) or 6,
				Coral = tonumber(ReefCfg and ReefCfg.Budgets and ReefCfg.Budgets.desktop and ReefCfg.Budgets.desktop.Coral) or 10,
				Kelp = tonumber(ReefCfg and ReefCfg.Budgets and ReefCfg.Budgets.desktop and ReefCfg.Budgets.desktop.Kelp) or 4,
				Fish = tonumber(ReefCfg and ReefCfg.Budgets and ReefCfg.Budgets.desktop and ReefCfg.Budgets.desktop.Fish) or 48,
			},
			{
				Rock = tonumber(ReefCfg and ReefCfg.Budgets and ReefCfg.Budgets.mobile and ReefCfg.Budgets.mobile.Rock) or 3,
				Coral = tonumber(ReefCfg and ReefCfg.Budgets and ReefCfg.Budgets.mobile and ReefCfg.Budgets.mobile.Coral) or 4,
				Kelp = tonumber(ReefCfg and ReefCfg.Budgets and ReefCfg.Budgets.mobile and ReefCfg.Budgets.mobile.Kelp) or 1,
				Fish = tonumber(ReefCfg and ReefCfg.Budgets and ReefCfg.Budgets.mobile and ReefCfg.Budgets.mobile.Fish) or 18,
			}
		),
	},
}

UnderwaterConfig.ZoneOrder = { "ShallowKelp", "RockyShelf", "DeepWreck", "LanternReef" }
UnderwaterConfig.LanternReefConfig = ReefCfg

local zoneById = {}
for _, zone in ipairs(UnderwaterConfig.Zones) do
	zoneById[zone.Id] = zone
end
UnderwaterConfig.ZoneById = zoneById

-- Budget semantics: each unit is one placed cluster prop (multi-part
-- procedural clusters are still one unit). In DeepWreck, up to 35% of the
-- Rock budget is spent on Wreck props (wreck keys), so per-zone
-- RockCount + WreckCount <= budget.Rock (equal unless placement is constrained),
-- CoralCount == budget.Coral, KelpCount == budget.Kelp, FishCount == budget.Fish.
-- Total budgets sum each zone's budgets for the tier.
UnderwaterConfig.Budgets = {
	desktop = { Rock = 0, Coral = 0, Kelp = 0, Fish = 0 },
	mobile = { Rock = 0, Coral = 0, Kelp = 0, Fish = 0 },
}
for _, zone in ipairs(UnderwaterConfig.Zones) do
	for _, tier in ipairs(UnderwaterConfig.Tiers) do
		local total = UnderwaterConfig.Budgets[tier]
		local zb = zone.Budgets[tier]
		for _, kind in ipairs({ "Rock", "Coral", "Kelp", "Fish" }) do
			total[kind] += zb[kind]
		end
	end
end

function UnderwaterConfig.getZone(zoneId)
	return zoneById[zoneId]
end

-- Depth (positive studs below mean water level) -> zone.
-- Bands are [MinDepth, MaxDepth); DeepWreck is unbounded above.
function UnderwaterConfig.classifyDepth(depth)
	if type(depth) ~= "number" or depth ~= depth then
		return nil
	end
	for _, zone in ipairs(UnderwaterConfig.Zones) do
		if depth >= zone.MinDepth and depth < zone.MaxDepth then
			return zone.Id
		end
	end
	return nil
end

function UnderwaterConfig.getZoneForDepth(depth)
	local id = UnderwaterConfig.classifyDepth(depth)
	return if id ~= nil then zoneById[id] else nil
end

function UnderwaterConfig.getBudget(tier)
	return UnderwaterConfig.Budgets[tier or UnderwaterConfig.DefaultTier]
end

function UnderwaterConfig.getZoneBudget(zoneId, tier)
	local zone = zoneById[zoneId]
	if zone == nil then
		return nil
	end
	return zone.Budgets[tier or UnderwaterConfig.DefaultTier]
end

function UnderwaterConfig.getZoneSeed(zoneId, extraSeed)
	local zone = zoneById[zoneId]
	local base = if zone ~= nil then zone.PlacementSeed else 0
	return (base + (tonumber(extraSeed) or 0)) % 2147483647
end

-- Resolve actual seabed Y from an ocean config table (StormOceanConfig) or
-- explicit opts.  Falls back to -150 (current OceanFloorY) when absent.
function UnderwaterConfig.resolveSeafloorY(oceanConfig, explicitFloorY)
	if type(explicitFloorY) == "number" and explicitFloorY == explicitFloorY then
		return explicitFloorY, "explicit"
	end
	if type(oceanConfig) == "table" and type(oceanConfig.OceanFloorY) == "number" then
		return oceanConfig.OceanFloorY, "OceanFloorY"
	end
	return UnderwaterConfig.FallbackFloorY, "fallback"
end

-- Where a zone's root sits vertically.  If the real seabed lies inside the
-- zone's depth band, anchor directly on it; otherwise place a ledge at the
-- zone's target depth.
-- Returns { Y, Depth, OnSeabed, InBand }.
function UnderwaterConfig.getZonePlacementY(zone, floorY, meanWaterLevel)
	local floor = tonumber(floorY) or UnderwaterConfig.FallbackFloorY
	local water = tonumber(meanWaterLevel) or UnderwaterConfig.MeanWaterLevel
	local bandTopY = water - zone.MinDepth -- shallowest eligible Y
	local bandBottomY = water - zone.MaxDepth -- deepest eligible Y (-inf for deep)

	local y, depth, onSeabed, inBand
	if floor <= bandBottomY then
		-- Seabed is deeper than the band: use a ledge inside the band.
		y = water - zone.TargetDepth
		depth = zone.TargetDepth
		onSeabed = false
		inBand = true
	elseif floor <= bandTopY then
		-- Seabed lies inside the band: sit directly on it.
		y = floor
		depth = water - floor
		onSeabed = true
		inBand = true
	else
		-- Seabed is shallower than the band (e.g. terrain shelf): still place
		-- on the real floor and report that it is outside the nominal band.
		y = floor
		depth = water - floor
		onSeabed = true
		inBand = false
	end
	return { Y = y, Depth = depth, OnSeabed = onSeabed, InBand = inBand }
end

-- Exclusion queries (pure XZ checks).
function UnderwaterConfig.isExcluded(x, z, pad)
	local extra = tonumber(pad) or 0
	for _, region in ipairs(UnderwaterConfig.Exclusions) do
		if region.Kind == "box" then
			if
				x >= region.MinX - extra
				and x <= region.MaxX + extra
				and z >= region.MinZ - extra
				and z <= region.MaxZ + extra
			then
				return true, region.Id
			end
		elseif region.Kind == "circle" then
			local dx = x - region.X
			local dz = z - region.Z
			local r = region.Radius + extra
			if dx * dx + dz * dz <= r * r then
				return true, region.Id
			end
		end
	end
	return false, nil
end

function UnderwaterConfig.isInZoneBounds(zone, x, z, pad)
	local dx = x - zone.Center.X
	local dz = z - zone.Center.Z
	local r = zone.Radius - (tonumber(pad) or 0)
	if r <= 0 then
		return false
	end
	return dx * dx + dz * dz <= r * r
end

-- ---------------------------------------------------------------------------
-- Asset manifest lookup
-- Accepts the project manifest shapes: { assets = { { key = ..., assetId = ... } } },
-- { assets = { Key = {...} } }, a bare array, or a direct key -> value map.
-- Values may be numbers, "rbxassetid://123" strings or tables.
-- ---------------------------------------------------------------------------

local function parseAssetId(value)
	if type(value) == "number" and value > 0 then
		return math.floor(value)
	end
	if type(value) == "string" then
		local digits = string.match(value, "^%s*(%d+)%s*$")
		if digits == nil then
			digits = string.match(value, "rbxassetid://(%d+)")
		end
		if digits ~= nil then
			local n = tonumber(digits)
			if n ~= nil and n > 0 then
				return math.floor(n)
			end
		end
	end
	return nil
end

local function normalizeEntry(key, raw)
	local entry = {
		Key = key,
		AssetId = nil,
		AssetIdString = nil,
		File = nil,
		Raw = raw,
	}
	if type(raw) == "number" or type(raw) == "string" then
		local id = parseAssetId(raw)
		entry.AssetId = id
		if id ~= nil then
			entry.AssetIdString = "rbxassetid://" .. tostring(id)
		end
		if type(raw) == "string" and parseAssetId(raw) == nil then
			entry.File = raw
		end
		return entry
	end
	if type(raw) == "table" then
		local id = parseAssetId(raw.AssetId or raw.assetId or raw.AssetID or raw.Id or raw.id or raw.Asset or raw.asset)
		entry.AssetId = id
		if id ~= nil then
			entry.AssetIdString = "rbxassetid://" .. tostring(id)
		elseif type(raw.AssetId or raw.assetId) == "string" then
			entry.AssetIdString = raw.AssetId or raw.assetId
		end
		entry.File = raw.File or raw.file or raw.Path or raw.path or raw.LocalFile or raw.modelFile
		if type(entry.File) ~= "string" then
			entry.File = nil
		end
		if raw.LogicalKey ~= nil then
			entry.Key = raw.LogicalKey
		end
		return entry
	end
	return nil
end

function UnderwaterConfig.normalizeManifest(raw)
	local map = { __normalized = true }
	if type(raw) ~= "table" then
		return map
	end
	local container = raw.assets or raw.Assets or raw.manifest or raw.Manifest or raw.items or raw.Models or raw
	if type(container) ~= "table" then
		return map
	end
	-- Array form: { { key=..., assetId=... }, ... }
	if #container > 0 or (next(container) ~= nil and container[1] ~= nil) then
		for _, item in ipairs(container) do
			if type(item) == "table" then
				local key = item.Key or item.key or item.LogicalKey or item.logicalKey or item.Name or item.name or item.Id
				if type(key) == "string" then
					local entry = normalizeEntry(key, item)
					if entry ~= nil then
						map[entry.Key] = entry
					end
				end
			end
		end
		return map
	end
	-- Map form.
	for key, value in pairs(container) do
		if type(key) == "string" and key ~= "__normalized" then
			local entry = normalizeEntry(key, value)
			if entry ~= nil then
				map[entry.Key] = entry
			end
		end
	end
	return map
end

-- Manifest lookup with graceful fallback: exact key, then case-insensitive.
function UnderwaterConfig.lookupManifestAsset(manifest, key)
	if type(key) ~= "string" then
		return nil
	end
	local map = if manifest ~= nil and manifest.__normalized == true then manifest else UnderwaterConfig.normalizeManifest(manifest)
	if map[key] ~= nil then
		return map[key]
	end
	local lower = string.lower(key)
	for candidateKey, entry in pairs(map) do
		if type(candidateKey) == "string" and string.sub(candidateKey, 1, 2) ~= "__" and string.lower(candidateKey) == lower then
			return entry
		end
	end
	return nil
end

-- Resolve logical keys -> required numeric asset IDs (only entries that have
-- uploaded IDs are usable for InsertService / MeshParts).
function UnderwaterConfig.resolveManifestAssets(raw, keys)
	local map = UnderwaterConfig.normalizeManifest(raw)
	local resolved = {}
	local found = 0
	local wanted = keys or nil
	if wanted ~= nil then
		for _, key in ipairs(wanted) do
			local entry = map[key]
			if entry == nil then
				entry = UnderwaterConfig.lookupManifestAsset(map, key)
			end
			if entry ~= nil then
				resolved[key] = entry
				if entry.AssetId ~= nil then
					found += 1
				end
			end
		end
	else
		for key, entry in pairs(map) do
			if type(key) == "string" and string.sub(key, 1, 2) ~= "__" then
				resolved[key] = entry
				if entry.AssetId ~= nil then
					found += 1
				end
			end
		end
	end
	local source = if found > 0 then "manifest" elseif next(resolved) ~= nil then "manifest_files_only" else "none"
	return { Assets = resolved, Found = found, Source = source }
end

function UnderwaterConfig.allAssetKeys()
	local keys = {}
	local seen = {}
	for _, group in pairs(UnderwaterConfig.AssetKeys) do
		for _, key in ipairs(group) do
			if not seen[key] then
				seen[key] = true
				table.insert(keys, key)
			end
		end
	end
	for _, zone in ipairs(UnderwaterConfig.Zones) do
		for _, group in pairs(zone.AssetKeys) do
			for _, key in ipairs(group) do
				if not seen[key] then
					seen[key] = true
					table.insert(keys, key)
				end
			end
		end
	end
	return keys
end

return UnderwaterConfig
