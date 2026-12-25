--!nonstrict
--[[
	UnderwaterHabitatBuilder
	Deterministic seeded underwater habitat placement + materialisation.

	Pure planning:
	  computeLayout(opts) -> { Seed, Tier, FloorY, MeanWaterLevel, Zones, Counts, ... }
	  Every zone places clustered props inside its radius, outside tunnel/ship/
	  island exclusions, on the seabed when it lies in the zone depth band or on
	  a ledge at the zone target depth otherwise.

	Roblox build:
	  build(workspace, opts) -> Model
	  Resolves pre-imported Model/MeshPart templates from
	  ReplicatedStorage.TempestTideAssets.Underwater by logical key (manifest
	  aliases + LOD variants per tier), cloning one template per prop and forcing
	  it decorative (Anchored, CanCollide/CanTouch/CanQuery false, no shadows,
	  Massless). Falls back to uploaded model assetIds via InsertService when a
	  manifest entry has one, then to a small set of reusable low-poly procedural
	  cluster definitions (slate rock shelves, cold-water coral, kelp blades,
	  wreck timbers) - never per-prop random Part spam.
	  All decorative parts are Anchored + CanCollide=false + CanTouch=false +
	  CanQuery=false. Only up to two simple major rock shelves per zone get an
	  invisible collision proxy.

	QA attributes on the returned model: HabitatSeed, HabitatFloorY,
	HabitatMeanWaterLevel, HabitatTier, HabitatZones, HabitatZoneCount,
	HabitatSource, HabitatManifestFound, HabitatAssetProps, HabitatFallbackProps,
	HabitatAssetReadyCount, HabitatAssetMissingCount, HabitatAssetUsedKeys,
	HabitatAssetLODVariants, AssetReady_<manifestKey>, AssetMissing_<manifestKey>,
	RockCount, CoralCount, KelpCount, WreckCount, FishCount, ClusterCount,
	PartCount, CollisionProxyCount.
]]

local UnderwaterConfig
do
	local ok, mod = pcall(function()
		if script ~= nil and script.Parent ~= nil then
			return require(script.Parent:WaitForChild("UnderwaterConfig", 2))
		end
		return require("./UnderwaterConfig")
	end)
	if ok and type(mod) == "table" then
		UnderwaterConfig = mod
	else
		UnderwaterConfig = require("./UnderwaterConfig")
	end
end

-- Runtime view of assets/models/underwater/asset_manifest.json (25 logical
-- keys / 34 GLBs) and helpers for resolving pre-imported templates under
-- ReplicatedStorage.TempestTideAssets.Underwater. Optional: the builder still
-- works with direct template names / procedural fallback if it is absent.
local UnderwaterAssetManifest = nil
do
	local ok, mod = pcall(function()
		if script ~= nil and script.Parent ~= nil then
			return require(script.Parent:WaitForChild("UnderwaterAssetManifest", 2))
		end
		return require("./UnderwaterAssetManifest")
	end)
	if ok and type(mod) == "table" then
		UnderwaterAssetManifest = mod
	else
		local ok2, mod2 = pcall(function()
			return require("./UnderwaterAssetManifest")
		end)
		if ok2 and type(mod2) == "table" then
			UnderwaterAssetManifest = mod2
		end
	end
end

local UnderwaterHabitatBuilder = {}

local TWO_PI = math.pi * 2

-- ---------------------------------------------------------------------------
-- Deterministic RNG (32-bit LCG in exact double range)
-- ---------------------------------------------------------------------------

local function newRng(seed)
	local state = math.floor(tonumber(seed) or 1) % 4294967296
	if state <= 0 then
		state = (state + 2147483647) % 4294967296
	end
	if state == 0 then
		state = 1
	end
	return function()
		state = (state * 1664525 + 1013904223) % 4294967296
		return state / 4294967296
	end
end

local function pick(rng, list)
	if #list == 0 then
		return nil
	end
	local idx = math.floor(rng() * #list) + 1
	if idx > #list then
		idx = #list
	elseif idx < 1 then
		idx = 1
	end
	return list[idx]
end

-- ---------------------------------------------------------------------------
-- Pure layout planning
-- ---------------------------------------------------------------------------

local function fallbackKeys(category)
	if category == "Wreck" then
		return UnderwaterConfig.AssetKeys.Wreck
	end
	local list = UnderwaterConfig.AssetKeys[category]
	return list or UnderwaterConfig.AssetKeys.Rocks
end

local function zoneAssetKeys(zone, category)
	local keys = zone.AssetKeys and zone.AssetKeys[category]
	if type(keys) == "table" and #keys > 0 then
		if category == "Coral" and zone.HeroCoralKey ~= nil then
			local filtered = {}
			for _, key in ipairs(keys) do
				if key ~= zone.HeroCoralKey then
					table.insert(filtered, key)
				end
			end
			if #filtered > 0 then
				return filtered
			end
		end
		return keys
	end
	return fallbackKeys(category)
end

local function buildJobs(zone, tier)
	local budget = UnderwaterConfig.getZoneBudget(zone.Id, tier) or { Rock = 0, Coral = 0, Kelp = 0, Fish = 0 }
	local jobs = {}
	local wreckBudget = 0
	local zoneWreck = zone.AssetKeys and zone.AssetKeys.Wreck
	if type(zoneWreck) == "table" and #zoneWreck > 0 then
		wreckBudget = math.min(6, math.floor(budget.Rock * 0.35 + 0.5))
	end
	for i = 1, budget.Rock do
		local kind = if i <= wreckBudget then "Wreck" else "Rock"
		table.insert(jobs, { Kind = kind, Category = kind })
	end
	for _ = 1, budget.Coral do
		table.insert(jobs, { Kind = "Coral", Category = "Coral" })
	end
	for _ = 1, budget.Kelp do
		table.insert(jobs, { Kind = "Kelp", Category = "Kelp" })
	end
	return jobs, budget
end

local function subPieceCount(kind, rng)
	if kind == "Rock" then
		return 1 + (if rng() < 0.35 then 1 else 0)
	elseif kind == "Wreck" then
		return 2 + (if rng() < 0.45 then 1 else 0)
	elseif kind == "Coral" then
		return 1 + (if rng() < 0.55 then 1 else 0)
	end
	return 2 + (if rng() < 0.45 then 1 else 0) -- Kelp
end

local function baseScale(kind, rng)
	if kind == "Rock" then
		return 1.0 + rng() * 0.9
	elseif kind == "Wreck" then
		return 0.9 + rng() * 0.5
	elseif kind == "Coral" then
		return 0.85 + rng() * 0.6
	end
	return 0.85 + rng() * 0.55
end

-- Pure deterministic layout. opts:
--   seed (number, default 20261223), tier ("desktop"|"mobile"),
--   floorY, meanWaterLevel, oceanConfig
function UnderwaterHabitatBuilder.computeLayout(opts)
	opts = opts or {}
	local baseSeed = tonumber(opts.seed) or 20261223
	local tier = opts.tier or UnderwaterConfig.DefaultTier
	if tier ~= "desktop" and tier ~= "mobile" then
		tier = UnderwaterConfig.DefaultTier
	end
	local floorY, floorSource = UnderwaterConfig.resolveSeafloorY(opts.oceanConfig, opts.floorY)
	local meanWater = tonumber(opts.meanWaterLevel) or UnderwaterConfig.MeanWaterLevel

	local layout = {
		Seed = baseSeed,
		Tier = tier,
		FloorY = floorY,
		FloorSource = floorSource,
		MeanWaterLevel = meanWater,
		Zones = {},
		Counts = { Rock = 0, Coral = 0, Kelp = 0, Wreck = 0, Fish = 0, Clusters = 0, Props = 0, CollisionProxies = 0 },
	}

	local zoneOrder = UnderwaterConfig.ZoneOrder
	for zoneIndex, zoneId in ipairs(zoneOrder) do
		local zone = UnderwaterConfig.getZone(zoneId)
		if zone ~= nil then
			local placement = UnderwaterConfig.getZonePlacementY(zone, floorY, meanWater)
			local rng = newRng((baseSeed % 1000003) + zone.PlacementSeed + zoneIndex * 7919)
			local jobs, budget = buildJobs(zone, tier)
			-- Deterministic Fisher-Yates so kinds interleave naturally.
			for i = #jobs, 2, -1 do
				local j = math.floor(rng() * i) + 1
				if j > i then
					j = i
				end
				jobs[i], jobs[j] = jobs[j], jobs[i]
			end

			local zoneLayout = {
				ZoneId = zone.Id,
				Name = zone.Name,
				MinDepth = zone.MinDepth,
				MaxDepth = zone.MaxDepth,
				Depth = placement.Depth,
				Y = placement.Y,
				OnSeabed = placement.OnSeabed,
				InBand = placement.InBand,
				CenterX = zone.Center.X,
				CenterZ = zone.Center.Z,
				Radius = zone.Radius,
				Seed = zone.PlacementSeed,
				Species = zone.Species,
				HabitatTags = zone.HabitatTags,
				Budget = budget,
				Props = {},
				Clusters = {},
				FishSpots = {},
				Counts = { Rock = 0, Coral = 0, Kelp = 0, Wreck = 0, Fish = 0, CollisionProxies = 0 },
			}

			local centers = {}
			local maxRadius = math.max(1, zone.Radius - 4)
			local minSpacing = zone.MinSpacing or 6
			local proxyBudget = if zone.NoCollisionProxies == true then 0 else 2
			local clusterId = 0

			for _, job in ipairs(jobs) do
				local cx, cz
				for _ = 1, 300 do
					local r = math.sqrt(rng()) * maxRadius
					local a = rng() * TWO_PI
					local x = zone.Center.X + math.cos(a) * r
					local z = zone.Center.Z + math.sin(a) * r
					local excluded = UnderwaterConfig.isExcluded(x, z, 4)
					if not excluded and UnderwaterConfig.isInZoneBounds(zone, x, z, 3) then
						local okSpacing = true
						local minSq = minSpacing * minSpacing
						for _, c in ipairs(centers) do
							local dx = x - c.X
							local dz = z - c.Z
							if dx * dx + dz * dz < minSq then
								okSpacing = false
								break
							end
						end
						if okSpacing then
							cx, cz = x, z
							break
						end
					end
				end
				-- Guaranteed fill fallback: deterministic golden-angle ring search so
				-- per-zone budgets are always met even in pathological layouts.
				if cx == nil then
					for attempt = 0, 127 do
						local a = attempt * 2.399963229728653
						local r = math.sqrt((attempt + 1) / 128) * maxRadius
						local x = zone.Center.X + math.cos(a) * r
						local z = zone.Center.Z + math.sin(a) * r
						if not UnderwaterConfig.isExcluded(x, z, 4) and UnderwaterConfig.isInZoneBounds(zone, x, z, 3) then
							cx, cz = x, z
							break
						end
					end
				end
				if cx == nil then
					cx = zone.Center.X + (zone.Radius * 0.5)
					cz = zone.Center.Z
				end
				clusterId += 1
				table.insert(centers, { X = cx, Z = cz })
				local keys = zoneAssetKeys(zone, job.Category)
				local assetKey = pick(rng, keys)
				local scale = baseScale(job.Kind, rng)
				local yaw = rng() * TWO_PI
				local isMajor = job.Kind == "Rock" and proxyBudget > 0 and scale >= 1.15
				local pieceCount = subPieceCount(job.Kind, rng)
				local cluster = {
					Id = clusterId,
					ZoneId = zone.Id,
					Kind = job.Kind,
					AssetKey = assetKey,
					CenterX = cx,
					CenterZ = cz,
					Yaw = yaw,
					Scale = scale,
					PieceCount = pieceCount,
					CollisionProxy = isMajor,
					ProxyWidth = if isMajor then 7.0 * scale else 0,
					ProxyHeight = if isMajor then 3.4 * scale else 0,
					ProxyDepth = if isMajor then 6.0 * scale else 0,
				}
				if isMajor then
					proxyBudget -= 1
					zoneLayout.Counts.CollisionProxies += 1
					layout.Counts.CollisionProxies += 1
				end
				table.insert(zoneLayout.Clusters, cluster)

				-- One layout prop per budget unit; procedural fallback clusters
				-- reuse the pieceCount to clone their multi-part template.
				local prop = {
					ZoneId = zone.Id,
					Kind = job.Kind,
					AssetKey = assetKey,
					Category = job.Category,
					ClusterId = clusterId,
					CenterX = cx,
					CenterZ = cz,
					X = cx,
					Y = placement.Y,
					Z = cz,
					Yaw = yaw,
					Scale = scale,
					Piece = 1,
					PieceCount = pieceCount,
					IsMajor = isMajor,
				}
				table.insert(zoneLayout.Props, prop)
				zoneLayout.Counts[job.Kind] = (zoneLayout.Counts[job.Kind] or 0) + 1
				layout.Counts[job.Kind] = (layout.Counts[job.Kind] or 0) + 1
				layout.Counts.Props += 1
				layout.Counts.Clusters += 1
			end

			-- Lantern Reef showcase formations: promote a bounded number of
			-- coral clusters (closest to reef center) to the imported hero reef
			-- model so the detailed formation count stays within quality budgets.
			if zone.HeroCoralKey ~= nil then
				local heroLimit = 0
				if type(zone.HeroCoralBudget) == "table" then
					heroLimit = tonumber(zone.HeroCoralBudget[tier]) or 0
				elseif type(zone.HeroCoralBudget) == "number" then
					heroLimit = zone.HeroCoralBudget
				end
				if heroLimit > 0 then
					local coralProps = {}
					for _, prop in ipairs(zoneLayout.Props) do
						if prop.Kind == "Coral" then
							table.insert(coralProps, prop)
						end
					end
					table.sort(coralProps, function(a, b)
						local dax = a.CenterX - zone.Center.X
						local daz = a.CenterZ - zone.Center.Z
						local dbx = b.CenterX - zone.Center.X
						local dbz = b.CenterZ - zone.Center.Z
						local da = dax * dax + daz * daz
						local db = dbx * dbx + dbz * dbz
						if math.abs(da - db) > 1e-6 then
							return da < db
						end
						return (a.ClusterId or 0) < (b.ClusterId or 0)
					end)
					local clusterById = {}
					for _, c in ipairs(zoneLayout.Clusters) do
						clusterById[c.Id] = c
					end
					local applied = 0
					for _, prop in ipairs(coralProps) do
						if applied >= heroLimit then
							break
						end
						prop.AssetKey = zone.HeroCoralKey
						prop.IsHeroReef = true
						if (tonumber(prop.Scale) or 1) < 1.0 then
							prop.Scale = 1.0
						end
						local cluster = clusterById[prop.ClusterId]
						if cluster ~= nil then
							cluster.AssetKey = zone.HeroCoralKey
							cluster.IsHeroReef = true
							if (tonumber(cluster.Scale) or 1) < 1.0 then
								cluster.Scale = 1.0
							end
						end
						applied += 1
					end
				end
			end

			-- Deterministic fish spawn spots (server-owned fauna may consume).
			local fishBudget = budget.Fish or 0
			local fishRng = newRng((baseSeed % 65521) + zone.PlacementSeed * 3 + zoneIndex * 104729)
			for i = 1, fishBudget do
				local fx, fz
				for _ = 1, 24 do
					local r = math.sqrt(fishRng()) * math.max(1, zone.Radius - 8)
					local a = fishRng() * TWO_PI
					local x = zone.Center.X + math.cos(a) * r
					local z = zone.Center.Z + math.sin(a) * r
					if not UnderwaterConfig.isExcluded(x, z, 4) then
						fx, fz = x, z
						break
					end
				end
				if fx == nil then
					fx = zone.Center.X
					fz = zone.Center.Z
				end
				local species = zone.Species[(i - 1) % #zone.Species + 1]
				local verticalSpan = math.min(18, math.max(1, (tonumber(placement.Depth) or 20) - 2))
				table.insert(zoneLayout.FishSpots, {
					ZoneId = zone.Id,
					Species = species,
					X = fx,
					Y = placement.Y + 1 + fishRng() * verticalSpan,
					Z = fz,
					Radius = 3 + fishRng() * 4,
				})
			end
			zoneLayout.Counts.Fish = #zoneLayout.FishSpots
			layout.Counts.Fish += #zoneLayout.FishSpots
			table.insert(layout.Zones, zoneLayout)
		end
	end

	return layout
end

-- ---------------------------------------------------------------------------
-- Manifest resolution (pure)
-- ---------------------------------------------------------------------------

function UnderwaterHabitatBuilder.resolveAssets(opts)
	opts = opts or {}
	local rawManifest = opts.manifest or opts.assetManifest
	local extra = opts.assets or opts.assetMap
	local map = {}
	if rawManifest ~= nil then
		local resolved = UnderwaterConfig.resolveManifestAssets(rawManifest)
		for key, entry in pairs(resolved.Assets) do
			map[key] = entry
		end
	end
	if type(extra) == "table" then
		for key, value in pairs(extra) do
			local entry = UnderwaterConfig.lookupManifestAsset({ [key] = value }, key)
			if entry ~= nil then
				map[key] = entry
			end
		end
	end
	local found = 0
	for _, entry in pairs(map) do
		if entry.AssetId ~= nil then
			found += 1
		end
	end
	return { Assets = map, Found = found, Source = if found > 0 then "manifest" else "none" }
end

-- ---------------------------------------------------------------------------
-- Pre-imported template resolution (pure helpers + runtime collection)
-- ---------------------------------------------------------------------------

local function isTemplateInstance(value)
	if typeof(value) ~= "Instance" then
		return false
	end
	local ok, valid = pcall(function()
		return value:IsA("Model") or value:IsA("MeshPart") or value:IsA("BasePart")
	end)
	return ok and valid == true
end

function UnderwaterHabitatBuilder.getTemplateCandidates(assetKey, tier)
	local preferredLod = if tier == "mobile" or tier == "Mobile" then 1 else 0
	if UnderwaterAssetManifest ~= nil and type(UnderwaterAssetManifest.getTemplateCandidates) == "function" then
		return UnderwaterAssetManifest.getTemplateCandidates(assetKey, preferredLod)
	end
	if type(assetKey) ~= "string" or assetKey == "" then
		return {}
	end
	if preferredLod == 1 then
		return { assetKey .. "_LOD1", assetKey }
	end
	return { assetKey, assetKey .. "_LOD1" }
end

-- Pick the template key for a logical asset key from an availability map.
-- Mobile prefers LOD variants; desktop prefers the base mesh. Pure + testable.
function UnderwaterHabitatBuilder.pickTemplateKey(assetKey, availableTemplates, tier)
	if type(availableTemplates) ~= "table" then
		return nil
	end
	local preferredLod = if tier == "mobile" or tier == "Mobile" then 1 else 0
	if UnderwaterAssetManifest ~= nil and type(UnderwaterAssetManifest.pickTemplateKey) == "function" then
		return UnderwaterAssetManifest.pickTemplateKey(assetKey, availableTemplates, preferredLod)
	end
	for _, candidate in ipairs(UnderwaterHabitatBuilder.getTemplateCandidates(assetKey, tier)) do
		if availableTemplates[candidate] ~= nil then
			return candidate
		end
	end
	return nil
end

-- Pure plan: map every requested logical key to the template key the builder
-- would clone (or false when no template is available -> procedural fallback).
function UnderwaterHabitatBuilder.resolveTemplatePlan(assetKeys, availableTemplates, tier)
	local plan = {}
	if type(assetKeys) ~= "table" then
		return plan
	end
	for _, key in ipairs(assetKeys) do
		local picked = UnderwaterHabitatBuilder.pickTemplateKey(key, availableTemplates, tier)
		plan[key] = picked or false
	end
	return plan
end

function UnderwaterHabitatBuilder.collectTemplates(opts)
	opts = opts or {}
	if UnderwaterAssetManifest ~= nil and type(UnderwaterAssetManifest.resolveTemplates) == "function" then
		local templates, folder = UnderwaterAssetManifest.resolveTemplates({
			assetTemplates = opts.assetTemplates or opts.templates,
			assetFolder = opts.assetFolder or opts.assetsFolder,
			autoDiscover = opts.autoDiscoverTemplates,
		})
		return templates, folder
	end
	local templates = {}
	local folder = opts.assetFolder or opts.assetsFolder
	if typeof(folder) == "Instance" then
		local ok, children = pcall(function()
			return folder:GetChildren()
		end)
		if ok and type(children) == "table" then
			for i = 1, #children do
				local child = children[i]
				if isTemplateInstance(child) then
					templates[child.Name] = child
				end
			end
		end
	end
	local explicit = opts.assetTemplates or opts.templates
	if type(explicit) == "table" then
		for key, value in pairs(explicit) do
			if type(key) == "string" and isTemplateInstance(value) then
				templates[key] = value
			end
		end
	elseif typeof(explicit) == "Instance" then
		local ok, children = pcall(function()
			return explicit:GetChildren()
		end)
		if ok and type(children) == "table" then
			for i = 1, #children do
				local child = children[i]
				if isTemplateInstance(child) then
					templates[child.Name] = child
				end
			end
		end
	end
	return templates, folder
end

local function nominalAssetKey(key)
	if UnderwaterAssetManifest ~= nil and type(UnderwaterAssetManifest.resolveKey) == "function" then
		local resolved = UnderwaterAssetManifest.resolveKey(key)
		if resolved ~= nil then
			return UnderwaterAssetManifest.resolveLogicalKey(resolved) or resolved
		end
	end
	return key
end

-- ---------------------------------------------------------------------------
-- Roblox materialisation
-- ---------------------------------------------------------------------------

local function makePart(props)
	local p = Instance.new("Part")
	p.Anchored = true
	p.CanCollide = false
	p.CanTouch = false
	p.CanQuery = false
	p.CastShadow = false
	p.Massless = true
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	p.Size = props.size
	p.Color = props.color
	p.Material = props.material
	p.Name = props.name or "Decor"
	return p
end

local function setDecorPart(part)
	part.Anchored = true
	part.CanCollide = false
	part.CanTouch = false
	part.CanQuery = false
	part.CastShadow = false
	part.Massless = true
end

-- RGB triplets (converted to Color3 lazily inside build so the module can be
-- required from pure Lune tests without Roblox globals).
local PALETTE = {
	Rock = { { 49, 59, 66 }, { 58, 68, 74 }, { 41, 50, 57 } },
	Coral = { { 126, 86, 78 }, { 150, 112, 92 }, { 98, 104, 116 } },
	Kelp = { { 48, 78, 54 }, { 62, 92, 60 }, { 40, 68, 50 } },
	Wreck = { { 58, 46, 36 }, { 72, 58, 44 }, { 44, 36, 30 } },
}

-- Reusable low-poly cluster definitions: each entry is a local part template
-- relative to the cluster origin (base at y=0).
local CLUSTER_DEFS = {
	Rock = {
		{ size = { 7.0, 3.2, 6.0 }, offset = { 0, 1.5, 0 }, tilt = { 0.06, 0, -0.05 }, colorIndex = 1 },
		{ size = { 3.2, 2.2, 2.8 }, offset = { 2.3, 0.9, 1.4 }, tilt = { -0.08, 0.4, 0.1 }, colorIndex = 2 },
	},
	Wreck = {
		{ size = { 6.4, 0.8, 0.8 }, offset = { 0, 0.55, 0 }, tilt = { 0.05, 0.2, 0.28 }, colorIndex = 1 },
		{ size = { 4.8, 0.7, 0.7 }, offset = { 0.4, 0.75, 0.6 }, tilt = { -0.06, 0.9, -0.22 }, colorIndex = 2 },
		{ size = { 1.0, 1.0, 1.0 }, offset = { -1.8, 0.5, -0.8 }, tilt = { 0.1, 0.5, 0.1 }, colorIndex = 3 },
	},
	Coral = {
		{ size = { 1.0, 2.8, 1.0 }, offset = { 0, 1.3, 0 }, tilt = { 0.05, 0, 0.08 }, colorIndex = 1 },
		{ size = { 0.8, 2.1, 0.8 }, offset = { 0.8, 1.0, 0.3 }, tilt = { -0.1, 0.6, 0.32 }, colorIndex = 2 },
		{ size = { 0.9, 1.6, 0.9 }, offset = { -0.7, 0.8, -0.2 }, tilt = { 0.12, 1.3, -0.34 }, colorIndex = 3 },
	},
	Kelp = {
		{ size = { 0.55, 7.5, 0.55 }, offset = { 0, 3.4, 0 }, tilt = { 0.04, 0, 0.07 }, colorIndex = 1 },
		{ size = { 0.5, 6.0, 0.5 }, offset = { 0.65, 2.7, 0.2 }, tilt = { -0.06, 0.8, -0.12 }, colorIndex = 2 },
		{ size = { 0.45, 5.2, 0.45 }, offset = { -0.5, 2.3, -0.3 }, tilt = { 0.08, 1.6, 0.14 }, colorIndex = 3 },
	},
}

local function makeProceduralProtos(kind)
	local defs = CLUSTER_DEFS[kind] or CLUSTER_DEFS.Rock
	local palette = PALETTE[kind] or PALETTE.Rock
	local protos = {}
	for i, def in ipairs(defs) do
		local isCoral = kind == "Coral"
		local isKelp = kind == "Kelp"
		local material = if isKelp then Enum.Material.Grass
			elseif kind == "Wreck" then Enum.Material.Wood
			elseif isCoral then Enum.Material.SmoothPlastic
			else Enum.Material.Slate
		local rgb = palette[def.colorIndex] or palette[1]
		protos[i] = makePart({
			size = Vector3.new(def.size[1], def.size[2], def.size[3]),
			color = Color3.fromRGB(rgb[1], rgb[2], rgb[3]),
			material = material,
			name = kind .. "_Part",
		})
	end
	return protos
end

-- Clone an uploaded/pre-imported template (Model or MeshPart) once and normalise
-- every BasePart to non-interactive decor (Anchored, CanCollide/CanTouch/CanQuery
-- false, CastShadow/Massless) plus Decorative attributes.
local function decorateTemplateTree(root, assetKey)
	local hasPart = false
	local function decorate(inst)
		if inst:IsA("BasePart") then
			hasPart = true
			setDecorPart(inst)
			if inst.SetAttribute ~= nil then
				pcall(function()
					inst:SetAttribute("Decorative", true)
					if assetKey ~= nil then
						inst:SetAttribute("AssetKey", assetKey)
					end
				end)
			end
		end
	end
	if root:IsA("BasePart") then
		decorate(root)
	else
		for _, desc in ipairs(root:GetDescendants()) do
			decorate(desc)
		end
	end
	if root.SetAttribute ~= nil then
		pcall(function()
			root:SetAttribute("Decorative", true)
			if assetKey ~= nil then
				root:SetAttribute("AssetKey", assetKey)
			end
		end)
	end
	return hasPart
end

local function cloneAssetTemplate(template, prop, assetKey)
	local ok, clone = pcall(function()
		return template:Clone()
	end)
	if not ok or clone == nil then
		return nil
	end
	local yaw = prop.Yaw
	local target = CFrame.new(prop.X, prop.Y, prop.Z) * CFrame.Angles(0, yaw, 0)
	if clone:IsA("Model") then
		local scale = prop.Scale
		pcall(function()
			clone:ScaleTo(scale)
		end)
		pcall(function()
			clone:PivotTo(target)
		end)
		if not decorateTemplateTree(clone, assetKey) then
			clone:Destroy()
			return nil
		end
	elseif clone:IsA("BasePart") then
		clone.Anchored = true
		clone.Size = clone.Size * prop.Scale
		clone.CFrame = target
		decorateTemplateTree(clone, assetKey)
	else
		clone:Destroy()
		return nil
	end
	return clone
end

local function countParts(root)
	local n = 0
	for _, desc in ipairs(root:GetDescendants()) do
		if desc:IsA("BasePart") then
			n += 1
		end
	end
	if root:IsA("BasePart") then
		n += 1
	end
	return n
end

function UnderwaterHabitatBuilder.build(workspace, opts)
	opts = opts or {}
	workspace = workspace or (game and game:GetService("Workspace"))
	assert(workspace ~= nil, "UnderwaterHabitatBuilder.build requires a workspace")

	local layout = UnderwaterHabitatBuilder.computeLayout(opts)
	local resolved = UnderwaterHabitatBuilder.resolveAssets(opts)

	local loadAsset = opts.loadAsset
	if loadAsset == nil and (opts.insertService ~= nil or (game ~= nil and game.GetService ~= nil)) then
		local insertService = opts.insertService
		if insertService == nil then
			local okSvc, svc = pcall(function()
				return game:GetService("InsertService")
			end)
			if okSvc then
				insertService = svc
			end
		end
		if insertService ~= nil then
			loadAsset = function(assetId)
				local ok, result = pcall(function()
					return insertService:LoadAsset(assetId)
				end)
				if ok and result ~= nil then
					local child = result:FindFirstChildWhichIsA("Model", true) or result:FindFirstChildWhichIsA("MeshPart", true)
					if child ~= nil then
						local template = child:Clone()
						child.Parent = nil
						-- Parent the container to nil so it can be collected.
						local okParent, _ = pcall(function()
							result.Parent = nil
						end)
						if okParent then
							return template
						end
					end
					pcall(function()
						result:Destroy()
					end)
				end
				return nil
			end
		end
	end

	local templates, templateFolder = UnderwaterHabitatBuilder.collectTemplates(opts)
	local templateCache = {}
	local loadedTemplates = {}
	local templateFailed = {}
	local protoCache = {}
	-- Per-key QA evidence (no per-frame work; build-time only).
	local propQaKeys = {}
	local usedAssetKeys = {}
	local usedVariantKeys = {}
	local missingAssetKeys = {}
	local function getProto(kind)
		if protoCache[kind] == nil then
			protoCache[kind] = makeProceduralProtos(kind)
		end
		return protoCache[kind]
	end

	-- Resolve a pre-imported Model/MeshPart template for a logical key:
	--   1. ReplicatedStorage.TempestTideAssets.Underwater templates (direct key,
	--      manifest alias, or LOD variant per tier).
	--   2. Uploaded model assetId via InsertService when the manifest has one
	--      (meshId is never used here; model and mesh IDs are not mixed).
	--   3. nil -> procedural fallback.
	local function getAssetTemplate(key)
		local qaKey = nominalAssetKey(key)
		propQaKeys[qaKey] = true
		local cached = templateCache[qaKey]
		if cached ~= nil then
			return cached.template, cached.key
		end
		if templateFailed[qaKey] then
			return nil, nil
		end

		local templateKey = UnderwaterHabitatBuilder.pickTemplateKey(key, templates, layout.Tier)
		if templateKey == nil and qaKey ~= key then
			templateKey = UnderwaterHabitatBuilder.pickTemplateKey(qaKey, templates, layout.Tier)
		end
		if templateKey ~= nil and isTemplateInstance(templates[templateKey]) then
			local picked = templates[templateKey]
			templateCache[qaKey] = { template = picked, key = templateKey }
			usedAssetKeys[qaKey] = templateKey
			if templateKey ~= qaKey then
				usedVariantKeys[templateKey] = true
			end
			return picked, templateKey
		end

		local entry = resolved.Assets[key]
		if entry == nil then
			entry = resolved.Assets[qaKey]
		end
		local modelAssetId = if entry ~= nil and type(entry.AssetId) == "number" then entry.AssetId else nil
		if modelAssetId == nil or type(loadAsset) ~= "function" then
			templateFailed[qaKey] = true
			missingAssetKeys[qaKey] = true
			return nil, nil
		end
		local template = nil
		local ok, result = pcall(loadAsset, modelAssetId, qaKey)
		if ok then
			template = result
		end
		if template == nil or not isTemplateInstance(template) then
			templateFailed[qaKey] = true
			missingAssetKeys[qaKey] = true
			return nil, nil
		end
		templateCache[qaKey] = { template = template, key = qaKey }
		usedAssetKeys[qaKey] = qaKey
		loadedTemplates[qaKey] = template
		return template, qaKey
	end

	local rootName = opts.name or "UnderwaterHabitats"
	if opts.replace ~= false then
		local existing = workspace:FindFirstChild(rootName)
		if existing ~= nil and existing:GetAttribute("UnderwaterHabitats") == true then
			existing:Destroy()
		end
	end
	local habitat = Instance.new("Model")
	habitat.Name = rootName

	local partCount = 0
	local assetProps = 0
	local fallbackProps = 0
	local proxyCount = 0
	local zoneNames = {}

	local function setAttrs(inst, attrs)
		if inst.SetAttribute == nil then
			return
		end
		for k, v in pairs(attrs) do
			pcall(function()
				inst:SetAttribute(k, v)
			end)
		end
	end

	for _, zoneLayout in ipairs(layout.Zones) do
		table.insert(zoneNames, zoneLayout.ZoneId)
		local zoneFolder = Instance.new("Folder")
		zoneFolder.Name = "Zone_" .. zoneLayout.ZoneId
		zoneFolder.Parent = habitat
		setAttrs(zoneFolder, {
			ZoneId = zoneLayout.ZoneId,
			MinDepth = zoneLayout.MinDepth,
			MaxDepth = if zoneLayout.MaxDepth == math.huge then 1000 else zoneLayout.MaxDepth,
			Depth = zoneLayout.Depth,
			CenterX = zoneLayout.CenterX,
			CenterY = zoneLayout.Y,
			CenterZ = zoneLayout.CenterZ,
			Radius = zoneLayout.Radius,
			Seed = zoneLayout.Seed,
			OnSeabed = zoneLayout.OnSeabed,
			InBand = zoneLayout.InBand,
			Species = table.concat(zoneLayout.Species, ","),
			HabitatTags = table.concat(zoneLayout.HabitatTags, ","),
			FishCount = zoneLayout.Counts.Fish,
			RockCount = zoneLayout.Counts.Rock,
			CoralCount = zoneLayout.Counts.Coral,
			KelpCount = zoneLayout.Counts.Kelp,
			WreckCount = zoneLayout.Counts.Wreck,
		})

		local zoneModel = Instance.new("Model")
		zoneModel.Name = "Props"
		zoneModel.Parent = zoneFolder

		local propIndex = 0
		for _, prop in ipairs(zoneLayout.Props) do
			propIndex += 1
			local template, templateKey = getAssetTemplate(prop.AssetKey)
			local clone = nil
			if template ~= nil then
				clone = cloneAssetTemplate(template, prop, prop.AssetKey)
			end
			if clone ~= nil then
				assetProps += 1
				clone.Name = prop.Kind .. "_" .. tostring(propIndex)
				if clone.SetAttribute ~= nil then
					pcall(function()
						clone:SetAttribute("ZoneId", prop.ZoneId)
						clone:SetAttribute("Kind", prop.Kind)
						clone:SetAttribute("AssetKey", prop.AssetKey)
						clone:SetAttribute("TemplateKey", templateKey)
						clone:SetAttribute("Decorative", true)
					end)
				end
				clone.Parent = zoneModel
				partCount += countParts(clone)
			else
				missingAssetKeys[nominalAssetKey(prop.AssetKey)] = true
				usedAssetKeys[nominalAssetKey(prop.AssetKey)] = nil
				fallbackProps += 1
				local protos = getProto(prop.Kind)
				local defs = CLUSTER_DEFS[prop.Kind] or CLUSTER_DEFS.Rock
				local clusterModel = Instance.new("Model")
				clusterModel.Name = prop.Kind .. "_" .. tostring(propIndex)
				setAttrs(clusterModel, {
					ZoneId = prop.ZoneId,
					Kind = prop.Kind,
					AssetKey = prop.AssetKey,
					Decorative = true,
				})
				local basePos = Vector3.new(prop.X, prop.Y, prop.Z)
				for pieceIndex, def in ipairs(defs) do
					if pieceIndex <= prop.PieceCount or prop.PieceCount == nil then
						local part = protos[pieceIndex]:Clone()
						local scale = prop.Scale
						local off = def.offset
						local tilt = def.tilt
						local localCF = CFrame.new(off[1] * scale, off[2] * scale, off[3] * scale)
							* CFrame.Angles(tilt[1], tilt[2] + pieceIndex * 0.35, tilt[3])
						part.Size = part.Size * scale
						part.CFrame = CFrame.new(basePos) * CFrame.Angles(0, prop.Yaw, 0) * localCF
						setDecorPart(part)
						part.Parent = clusterModel
						partCount += 1
					end
				end
				clusterModel.Parent = zoneModel
			end
		end

		-- Simple collision proxies for major rock shelves only.
		local proxyIndex = 0
		for _, cluster in ipairs(zoneLayout.Clusters) do
			if cluster.CollisionProxy then
				proxyIndex += 1
				local proxy = Instance.new("Part")
				proxy.Name = "CollisionProxy_" .. zoneLayout.ZoneId .. "_" .. tostring(proxyIndex)
				proxy.Anchored = true
				proxy.Transparency = 1
				proxy.CanCollide = true
				proxy.CanTouch = false
				proxy.CanQuery = true
				proxy.CastShadow = false
				proxy.Massless = true
				proxy.Size = Vector3.new(cluster.ProxyWidth, cluster.ProxyHeight, cluster.ProxyDepth)
				proxy.CFrame = CFrame.new(cluster.CenterX, zoneLayout.Y + cluster.ProxyHeight * 0.5, cluster.CenterZ)
					* CFrame.Angles(0, cluster.Yaw, 0)
				setAttrs(proxy, { CollisionProxy = true, ZoneId = zoneLayout.ZoneId })
				proxy.Parent = zoneFolder
				proxyCount += 1
			end
		end
	end

	-- Clean up unparented prototypes/templates we created.
	for _, protos in pairs(protoCache) do
		for _, proto in ipairs(protos) do
			pcall(function()
				proto:Destroy()
			end)
		end
	end
	for _, template in pairs(loadedTemplates) do
		if template ~= nil then
			pcall(function()
				template:Destroy()
			end)
		end
	end

	local source
	if assetProps == 0 then
		source = "procedural"
	elseif fallbackProps == 0 then
		source = "manifest"
	else
		source = "mixed"
	end

	-- Asset wiring QA: publish AssetReady_<key> / AssetMissing_<key> for every
	-- manifest key (25 logical + LOD variants) and any extra referenced key.
	local assetQaAttrs = {}
	local assetReadyCount = 0
	local assetMissingCount = 0
	local function manifestEntry(key)
		if UnderwaterAssetManifest ~= nil and type(UnderwaterAssetManifest.Assets) == "table" then
			return UnderwaterAssetManifest.Assets[key]
		end
		return nil
	end
	local function templateReadyFor(key)
		if isTemplateInstance(templates[key]) then
			return true
		end
		if UnderwaterAssetManifest ~= nil and type(UnderwaterAssetManifest.resolveKey) == "function" then
			local canonical = UnderwaterAssetManifest.resolveKey(key)
			if canonical ~= nil and canonical ~= key and isTemplateInstance(templates[canonical]) then
				return true
			end
		end
		if UnderwaterAssetManifest ~= nil and type(UnderwaterAssetManifest.Aliases) == "table" then
			for aliasKey, target in pairs(UnderwaterAssetManifest.Aliases) do
				if target == key and isTemplateInstance(templates[aliasKey]) then
					return true
				end
			end
		end
		local entry = manifestEntry(key)
		if entry == nil or entry.logical == true then
			local picked = UnderwaterHabitatBuilder.pickTemplateKey(key, templates, layout.Tier)
			return picked ~= nil and isTemplateInstance(templates[picked])
		end
		return false
	end
	local function markAssetQa(key)
		if type(key) ~= "string" or key == "" then
			return
		end
		local readyAttr = "AssetReady_" .. key
		if assetQaAttrs[readyAttr] ~= nil then
			return
		end
		local ready = templateReadyFor(key)
		if ready then
			assetReadyCount += 1
		else
			assetMissingCount += 1
		end
		assetQaAttrs[readyAttr] = ready
		assetQaAttrs["AssetMissing_" .. key] = not ready
	end
	if UnderwaterAssetManifest ~= nil and type(UnderwaterAssetManifest.Keys) == "table" then
		for _, key in ipairs(UnderwaterAssetManifest.Keys) do
			markAssetQa(key)
		end
	end
	for key in pairs(propQaKeys) do
		markAssetQa(key)
	end
	for key in pairs(usedAssetKeys) do
		markAssetQa(key)
	end
	for key in pairs(missingAssetKeys) do
		markAssetQa(key)
	end

	local usedAssetCount = 0
	for _ in pairs(usedAssetKeys) do
		usedAssetCount += 1
	end
	local usedVariantCount = 0
	for _ in pairs(usedVariantKeys) do
		usedVariantCount += 1
	end

	local zoneIds = table.concat(zoneNames, ",")
	local habitatAttrs = {
		UnderwaterHabitats = true,
		HabitatSeed = layout.Seed,
		HabitatFloorY = layout.FloorY,
		HabitatFloorSource = layout.FloorSource,
		HabitatMeanWaterLevel = layout.MeanWaterLevel,
		HabitatTier = layout.Tier,
		HabitatZones = zoneIds,
		HabitatZoneCount = #zoneNames,
		HabitatSource = source,
		HabitatManifestFound = resolved.Found,
		HabitatManifestLoaded = UnderwaterAssetManifest ~= nil,
		HabitatManifestKeys = if UnderwaterAssetManifest ~= nil and type(UnderwaterAssetManifest.Keys) == "table" then #UnderwaterAssetManifest.Keys else 0,
		HabitatAssetProps = assetProps,
		HabitatFallbackProps = fallbackProps,
		HabitatAssetReadyCount = assetReadyCount,
		HabitatAssetMissingCount = assetMissingCount,
		HabitatAssetUsedKeys = usedAssetCount,
		HabitatAssetLODVariants = usedVariantCount,
		HabitatTemplateFolder = if templateFolder ~= nil then templateFolder:GetFullName() else "",
		RockCount = layout.Counts.Rock,
		CoralCount = layout.Counts.Coral,
		KelpCount = layout.Counts.Kelp,
		WreckCount = layout.Counts.Wreck,
		FishCount = layout.Counts.Fish,
		ClusterCount = layout.Counts.Clusters,
		PartCount = partCount,
		CollisionProxyCount = proxyCount,
	}
	for key, value in pairs(assetQaAttrs) do
		habitatAttrs[key] = value
	end
	setAttrs(habitat, habitatAttrs)
	if opts.parent ~= nil and opts.parent ~= workspace and opts.parent.SetAttribute ~= nil then
		setAttrs(opts.parent, assetQaAttrs)
	end
	habitat.Parent = opts.parent or workspace

	if workspace.SetAttribute ~= nil then
		pcall(function()
			workspace:SetAttribute("UnderwaterHabitatsBuilt", true)
			workspace:SetAttribute("UnderwaterHabitatsSource", source)
			workspace:SetAttribute("UnderwaterHabitatsFloorY", layout.FloorY)
			workspace:SetAttribute("UnderwaterHabitatsAssetReady", assetReadyCount)
			workspace:SetAttribute("UnderwaterHabitatsAssetMissing", assetMissingCount)
			workspace:SetAttribute("UnderwaterHabitatsTemplates", usedAssetCount)
		end)
	end

	return habitat
end

return UnderwaterHabitatBuilder
