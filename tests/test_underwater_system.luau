-- Pure Lune validation for the underwater world core:
-- UnderwaterConfig, UnderwaterHabitatBuilder, UnderwaterVisibilityController,
-- UnderwaterAudioController and estimated assets/models/underwater/asset_manifest.json.
-- Run: lune run tests/test_underwater_system.luau

script = {}

local Config = require("../src/underwater/UnderwaterConfig")
local Builder = require("../src/underwater/UnderwaterHabitatBuilder")
local Visibility = require("../src/underwater/UnderwaterVisibilityController")
local Audio = require("../src/underwater/UnderwaterAudioController")

local passed = 0
local failed = 0
local function check(cond, msg)
	if cond then
		passed += 1
	else
		failed += 1
		print("FAIL: " .. msg)
	end
end
local function near(a, b, eps)
	return type(a) == "number" and type(b) == "number" and math.abs(a - b) <= (eps or 1e-6)
end
local function deepEqual(a, b)
	if a == b then
		return true
	end
	if type(a) ~= "table" or type(b) ~= "table" then
		return false
	end
	for k, v in pairs(a) do
		if not deepEqual(v, b[k]) then
			return false
		end
	end
	for k in pairs(b) do
		if a[k] == nil then
			return false
		end
	end
	return true
end

-- 1. Zones, depth bands and classification ----------------------------------
check(#Config.Zones == 4, "four underwater zones configured (got " .. tostring(#Config.Zones) .. ")")
check(Config.ZoneOrder[1] == "ShallowKelp", "zone order 1 = ShallowKelp")
check(Config.ZoneOrder[2] == "RockyShelf", "zone order 2 = RockyShelf")
check(Config.ZoneOrder[3] == "DeepWreck", "zone order 3 = DeepWreck")
check(Config.ZoneOrder[4] == "LanternReef", "zone order 4 = LanternReef")

local shallow = Config.getZone("ShallowKelp")
local rocky = Config.getZone("RockyShelf")
local deep = Config.getZone("DeepWreck")
local reef = Config.getZone("LanternReef")
check(shallow ~= nil and shallow.MinDepth == 15 and shallow.MaxDepth == 30, "ShallowKelp band 15-30")
check(rocky ~= nil and rocky.MinDepth == 30 and rocky.MaxDepth == 60, "RockyShelf band 30-60")
check(deep ~= nil and deep.MinDepth == 60 and deep.MaxDepth >= 100, "DeepWreck band 60-100+")
check(deep.MaxDepth == math.huge, "DeepWreck band is unbounded above 60")
check(reef ~= nil and reef.MinDepth == 3 and reef.MaxDepth == 12 and reef.TargetDepth == 8, "LanternReef shallow 3-12 band target 8")
check(reef ~= nil and reef.HeroCoralKey == "Coral_ReefCluster_A", "LanternReef uses imported coral cluster key")
check(reef ~= nil and reef.NoCollisionProxies == true, "LanternReef decorative without collision proxies")
check(reef ~= nil and reef.HeroCoralBudget.desktop == 2 and reef.HeroCoralBudget.mobile == 1, "LanternReef hero formation quality caps")
check(reef ~= nil and table.find(reef.Species, "ReefFish") ~= nil and table.find(reef.Species, "Koi") ~= nil, "LanternReef includes reef fish species")
check(reef ~= nil and not Config.isExcluded(reef.Center.X, reef.Center.Z, 0), "LanternReef center outside exclusions")

check(Config.classifyDepth(14.99) == nil, "depth 14.99 above shallow band -> nil")
check(Config.classifyDepth(15) == "ShallowKelp", "depth 15 -> ShallowKelp")
check(Config.classifyDepth(29.99) == "ShallowKelp", "depth 29.99 -> ShallowKelp")
check(Config.classifyDepth(30) == "RockyShelf", "depth 30 -> RockyShelf")
check(Config.classifyDepth(59.99) == "RockyShelf", "depth 59.99 -> RockyShelf")
check(Config.classifyDepth(60) == "DeepWreck", "depth 60 -> DeepWreck")
check(Config.classifyDepth(100) == "DeepWreck", "depth 100 -> DeepWreck")
check(Config.classifyDepth(250) == "DeepWreck", "depth 250 -> DeepWreck")
check(Config.classifyDepth(nil) == nil, "nil depth -> nil")
check(Config.classifyDepth(0 / 0) == nil, "NaN depth -> nil")
check(Config.getZoneForDepth(45) == rocky, "getZoneForDepth(45) returns RockyShelf zone")

-- 2. Zone metadata: seeds, species/tags, asset keys, budgets ----------------
local seedsSeen = {}
for _, zone in ipairs(Config.Zones) do
	check(type(zone.PlacementSeed) == "number" and zone.PlacementSeed > 0, zone.Id .. " has placement seed")
	check(type(zone.Seed) == "number" and zone.Seed > 0, zone.Id .. " has generation seed")
	check(not seedsSeen[zone.PlacementSeed], zone.Id .. " placement seed unique")
	seedsSeen[zone.PlacementSeed] = true
	check(#zone.Species > 0, zone.Id .. " has species list")
	check(#zone.HabitatTags > 0, zone.Id .. " has habitat tags")
	for _, tag in ipairs(zone.HabitatTags) do
		check(type(tag) == "string" and #tag > 0, zone.Id .. " habitat tag non-empty")
	end
	for _, species in ipairs(zone.Species) do
		check(type(species) == "string" and #species > 0, zone.Id .. " species non-empty")
	end
	check(zone.Radius > 30, zone.Id .. " has a usable placement radius")
	check(zone.MinSpacing >= 4, zone.Id .. " has placement min spacing")
	for _, tier in ipairs({ "desktop", "mobile" }) do
		local b = zone.Budgets[tier]
		check(b ~= nil, zone.Id .. " has " .. tier .. " budget")
		if b ~= nil then
			for _, kind in ipairs({ "Rock", "Coral", "Kelp", "Fish" }) do
				check(type(b[kind]) == "number" and b[kind] > 0, zone.Id .. " " .. tier .. " budget." .. kind)
				check(b[kind] <= Config.Budgets[tier][kind], zone.Id .. " " .. tier .. " " .. kind .. " <= tier total")
			end
		end
	end
	-- Desktop budgets must be >= mobile budgets.
	for _, kind in ipairs({ "Rock", "Coral", "Kelp", "Fish" }) do
		check(zone.Budgets.desktop[kind] >= zone.Budgets.mobile[kind], zone.Id .. " desktop budget >= mobile for " .. kind)
	end
	-- Asset keys (including zone-specific) are all registered logical keys.
	for _, group in pairs(zone.AssetKeys) do
		for _, key in ipairs(group) do
			check(type(key) == "string" and #key > 0, zone.Id .. " asset key non-empty")
		end
	end
end
for tier, total in pairs(Config.Budgets) do
	check(total.Rock > 0 and total.Coral > 0 and total.Kelp > 0 and total.Fish > 0, tier .. " totals populated")
end
check(Config.Budgets.desktop.Rock >= Config.Budgets.mobile.Rock, "desktop total Rock >= mobile")
check(Config.Budgets.desktop.Fish > Config.Budgets.mobile.Fish, "desktop total Fish > mobile")

local allKeys = {}
for _, key in ipairs(Config.allAssetKeys()) do
	allKeys[key] = true
end
check(allKeys.ReefRock_Shelf_A and allKeys.ReefRock_Shelf_B and allKeys.ReefRock_Boulder_A and allKeys.ReefRock_Arch_A, "reef rock logical keys present")
check(allKeys.Coral_Branching_A and allKeys.Coral_Fan_A and allKeys.Coral_Mound_A, "coral logical keys present")
check(allKeys.Kelp_Cluster_A and allKeys.Kelp_Cluster_B, "kelp logical keys present")
check(allKeys.Wreck_Timber_A and allKeys.Wreck_Crate_A and allKeys.Wreck_Rope_A, "wreck logical keys present")
check(allKeys.Fish_Herring_A and allKeys.Fish_Cod_A and allKeys.Fish_Ling_A and allKeys.Fish_Mackerel_A and allKeys.Fish_Anglerfish_A, "fish logical keys present")
check(allKeys.Coral_ReefCluster_A and allKeys.Fish_ReefFish_A and allKeys.Fish_LongBass_A and allKeys.Fish_LargemouthBass_A and allKeys.Fish_Koi_A, "imported reef/fish logical keys present")

-- Zone centers themselves must avoid tunnel/ship spawn/island.
for _, zone in ipairs(Config.Zones) do
	local excluded, region = Config.isExcluded(zone.Center.X, zone.Center.Z, 0)
	check(not excluded, zone.Id .. " center outside exclusion " .. tostring(region))
	check(not Config.isInZoneBounds(zone, zone.Center.X + zone.Radius + 5, zone.Center.Z, 0), zone.Id .. " bounds reject outside point")
end
check(Config.isExcluded(-420, 398, 0), "ship spawn is excluded")
check(Config.isExcluded(-420, 300, 0), "tunnel corridor is excluded")
check(Config.isExcluded(30, -26, 0), "storm island is excluded")

-- 3. Seafloor resolution + zone placement Y ---------------------------------
local y1, src1 = Config.resolveSeafloorY(nil, nil)
check(y1 == Config.FallbackFloorY and y1 == -150, "seafloor fallback is -150")
check(src1 == "fallback", "seafloor fallback source = fallback")
local y2, src2 = Config.resolveSeafloorY({ OceanFloorY = -80 }, nil)
check(y2 == -80 and src2 == "OceanFloorY", "seafloor uses StormOceanConfig.OceanFloorY")
local y3, src3 = Config.resolveSeafloorY({ OceanFloorY = -80 }, -60)
check(y3 == -60 and src3 == "explicit", "explicit floorY wins over ocean config")

local shallowPlace = Config.getZonePlacementY(shallow, -150, 0)
check(near(shallowPlace.Y, -22) and shallowPlace.InBand and not shallowPlace.OnSeabed, "shallow zone sits on ledge at -22 over deep seabed")
check(shallowPlace.Depth >= 15 and shallowPlace.Depth < 30, "shallow placement depth inside 15-30")
local rockyPlace = Config.getZonePlacementY(rocky, -150, 0)
check(near(rockyPlace.Y, -45) and not rockyPlace.OnSeabed and rockyPlace.InBand, "rocky zone sits on ledge at -45")
check(rockyPlace.Depth >= 30 and rockyPlace.Depth < 60, "rocky placement depth inside 30-60")
local deepPlace = Config.getZonePlacementY(deep, -150, 0)
check(near(deepPlace.Y, -150) and deepPlace.OnSeabed and deepPlace.InBand, "deep wreck zone anchors on actual seabed")
check(deepPlace.Depth >= 60, "deep wreck placement depth >= 60")
local shelfPlace = Config.getZonePlacementY(shallow, -24, 0)
check(near(shelfPlace.Y, -24) and shelfPlace.OnSeabed and shelfPlace.InBand and near(shelfPlace.Depth, 24), "seabed inside shallow band anchors directly")
local shallowShelf = Config.getZonePlacementY(rocky, -40, 0)
check(near(shallowShelf.Y, -40) and shallowShelf.OnSeabed and near(shallowShelf.Depth, 40), "seabed inside rocky band anchors directly")

-- 4. Asset manifest lookup and fallback -------------------------------------
local arrayManifest = {
	assets = {
		{ key = "ReefRock_Shelf_A", assetId = "rbxassetid://123456" },
		{ key = "Coral_Branching_A", file = "coral_branching_a.glb" },
		{ Key = "Kelp_Cluster_A", Id = 777 },
	},
}
local rockEntry = Config.lookupManifestAsset(arrayManifest, "ReefRock_Shelf_A")
check(rockEntry ~= nil and rockEntry.AssetId == 123456, "array manifest resolves numeric asset id")
check(rockEntry.AssetIdString == "rbxassetid://123456", "array manifest resolves asset id string")
local coralEntry = Config.lookupManifestAsset(arrayManifest, "Coral_Branching_A")
check(coralEntry ~= nil and coralEntry.AssetId == nil and coralEntry.File == "coral_branching_a.glb", "file-only manifest entry preserves path without bogus id")
local kelpEntry = Config.lookupManifestAsset(arrayManifest, "Kelp_Cluster_A")
check(kelpEntry ~= nil and kelpEntry.AssetId == 777, "manifest resolves Id field")
local ciRock = Config.lookupManifestAsset(arrayManifest, "reefrock_shelf_a")
check(ciRock ~= nil and ciRock.AssetId == 123456 and ciRock.Key == "ReefRock_Shelf_A", "manifest lookup is case-insensitive fallback")
check(Config.lookupManifestAsset(arrayManifest, "Missing_Key") == nil, "missing manifest key returns nil (graceful fallback)")

local mapManifest = {
	assets = {
		ReefRock_Shelf_B = 222,
		Coral_Fan_A = "333",
		Kelp_Cluster_B = "assets/models/underwater/kelp_v2.glb",
	},
}
local mapRock = Config.lookupManifestAsset(mapManifest, "ReefRock_Shelf_B")
check(mapRock ~= nil and mapRock.AssetId == 222, "map manifest numeric value")
local mapCoral = Config.lookupManifestAsset(mapManifest, "Coral_Fan_A")
check(mapCoral ~= nil and mapCoral.AssetId == 333, "map manifest numeric string value")
local mapKelp = Config.lookupManifestAsset(mapManifest, "Kelp_Cluster_B")
check(mapKelp ~= nil and mapKelp.AssetId == nil and mapKelp.File == "assets/models/underwater/kelp_v2.glb", "path with digits not mistaken for asset id")

local resolvedArray = Config.resolveManifestAssets(arrayManifest)
check(resolvedArray.Source == "manifest", "resolveManifestAssets Source = manifest")
check(resolvedArray.Found == 2, "resolveManifestAssets counts numeric ids only (got " .. tostring(resolvedArray.Found) .. ")")
check(resolvedArray.Assets.ReefRock_Shelf_A ~= nil, "resolved assets keyed by logical key")
check(resolvedArray.Assets.__normalized == nil, "normalized sentinel not leaked into resolved assets")
local resolvedFiles = Config.resolveManifestAssets({ assets = { { key = "Wreck_Timber_A", file = "wreck.glb" } } })
check(resolvedFiles.Source == "manifest_files_only" and resolvedFiles.Found == 0, "file-only manifest reports files_only with Found 0")
local resolvedNone = Config.resolveManifestAssets(nil)
check(resolvedNone.Source == "none" and resolvedNone.Found == 0 and next(resolvedNone.Assets) == nil, "nil manifest -> none")

local builderResolved = Builder.resolveAssets({ manifest = arrayManifest })
check(builderResolved.Source == "manifest" and builderResolved.Found == 2, "builder resolveAssets from manifest")
local builderExtra = Builder.resolveAssets({ assets = { Kelp_Cluster_A = 999 } })
check(builderExtra.Assets.Kelp_Cluster_A ~= nil and builderExtra.Assets.Kelp_Cluster_A.AssetId == 999, "builder resolveAssets accepts direct assets map")
local builderEmpty = Builder.resolveAssets({})
check(builderEmpty.Source == "none" and builderEmpty.Found == 0, "builder resolveAssets empty -> none (procedural fallback)")

-- 5. Deterministic placement invariants -------------------------------------
local layoutA = Builder.computeLayout({ seed = 424242, tier = "desktop" })
local layoutB = Builder.computeLayout({ seed = 424242, tier = "desktop" })
local layoutC = Builder.computeLayout({ seed = 987654, tier = "desktop" })
check(deepEqual(layoutA, layoutB), "same seed produces identical layout")
check(layoutA.Seed == 424242 and layoutA.Tier == "desktop", "layout echoes seed/tier")
check(near(layoutA.FloorY, -150) and layoutA.FloorSource == "fallback", "layout default floorY = -150 fallback")
check(not deepEqual(layoutA, layoutC), "different seed produces different layout")
check(#layoutA.Zones == 4, "layout contains all four zones")

local function findFirstPropDiff(a, b)
	for zi = 1, #a.Zones do
		local pa = a.Zones[zi].Props
		local pb = b.Zones[zi].Props
		if #pa ~= #pb then
			return true
		end
		for i = 1, #pa do
			if not near(pa[i].X, pb[i].X, 1e-9) or not near(pa[i].Z, pb[i].Z, 1e-9) or pa[i].AssetKey ~= pb[i].AssetKey then
				return true
			end
		end
	end
	return false
end
check(findFirstPropDiff(layoutA, layoutC), "different seed changes prop coordinates/keys")

local function validateLayout(layout, tier, label)
	local expectedBudget = Config.Budgets[tier]
	local totalRock, totalCoral, totalKelp, totalWreck, totalFish = 0, 0, 0, 0, 0
	local totalClusters = 0
	for _, zl in ipairs(layout.Zones) do
		local zone = Config.getZone(zl.ZoneId)
		check(zone ~= nil, label .. " zone exists: " .. tostring(zl.ZoneId))
		local budget = Config.getZoneBudget(zl.ZoneId, tier)
		local counts = { Rock = 0, Coral = 0, Kelp = 0, Wreck = 0 }
		for _, prop in ipairs(zl.Props) do
			counts[prop.Kind] = (counts[prop.Kind] or 0) + 1
			check(prop.Kind == "Rock" or prop.Kind == "Wreck" or prop.Kind == "Coral" or prop.Kind == "Kelp", label .. " prop kind valid")
			check(type(prop.AssetKey) == "string" and #prop.AssetKey > 0, label .. " prop has logical asset key")
			check(allKeys[prop.AssetKey] == true, label .. " prop asset key is registered logical key (" .. tostring(prop.AssetKey) .. ")")
			-- Bounds inside zone radius.
			local dx = prop.X - zone.Center.X
			local dz = prop.Z - zone.Center.Z
			check(dx * dx + dz * dz <= zone.Radius * zone.Radius, label .. " prop within zone radius")
			-- Away from tunnel/ship spawn/island.
			local excluded, region = Config.isExcluded(prop.X, prop.Z, 0)
			check(not excluded, label .. " prop outside exclusion " .. tostring(region))
			-- Depth band.
			local depth = layout.MeanWaterLevel - prop.Y
			check(depth >= zone.MinDepth, label .. " prop depth >= zone MinDepth")
			if zone.MaxDepth ~= math.huge then
				check(depth < zone.MaxDepth + 1e-6, label .. " prop depth < zone MaxDepth")
			end
			check(prop.Y == zl.Y, label .. " prop Y matches zone placement")
		end
		check(counts.Rock + counts.Wreck == budget.Rock, label .. " " .. zl.ZoneId .. " rock+wreck count matches budget (" .. tostring(counts.Rock + counts.Wreck) .. "/" .. tostring(budget.Rock) .. ")")
		check(counts.Coral == budget.Coral, label .. " " .. zl.ZoneId .. " coral count matches budget")
		check(counts.Kelp == budget.Kelp, label .. " " .. zl.ZoneId .. " kelp count matches budget")
		check(zl.Counts.Rock == counts.Rock and zl.Counts.Coral == counts.Coral and zl.Counts.Kelp == counts.Kelp and zl.Counts.Wreck == counts.Wreck, label .. " " .. zl.ZoneId .. " counts consistent")
		check(#zl.FishSpots == budget.Fish, label .. " " .. zl.ZoneId .. " fish spots match budget (" .. tostring(#zl.FishSpots) .. "/" .. tostring(budget.Fish) .. ")")
		check(zl.Counts.Fish == budget.Fish, label .. " " .. zl.ZoneId .. " fish count attr matches")

		-- Fish spots bounds + exclusions + species.
		for _, spot in ipairs(zl.FishSpots) do
			check(not Config.isExcluded(spot.X, spot.Z, 0), label .. " fish spot outside exclusions")
			local dx = spot.X - zone.Center.X
			local dz = spot.Z - zone.Center.Z
			check(dx * dx + dz * dz <= zone.Radius * zone.Radius, label .. " fish spot within zone radius")
			check(spot.Y > zl.Y, label .. " fish spot above zone floor")
			check(table.find(zone.Species, spot.Species) ~= nil, label .. " fish spot species in zone species")
		end

		-- Min spacing between cluster centers.
		for i = 1, #zl.Clusters do
			local ci = zl.Clusters[i]
			for j = i + 1, #zl.Clusters do
				local cj = zl.Clusters[j]
				local dx = ci.CenterX - cj.CenterX
				local dz = ci.CenterZ - cj.CenterZ
				local dist = math.sqrt(dx * dx + dz * dz)
				check(dist >= zone.MinSpacing - 1e-6, label .. " " .. zl.ZoneId .. " cluster min spacing (" .. string.format("%.2f", dist) .. " < " .. tostring(zone.MinSpacing) .. ")")
			end
			check(not Config.isExcluded(ci.CenterX, ci.CenterZ, 0), label .. " cluster center outside exclusions")
		end
		check(#zl.Clusters <= budget.Rock + budget.Coral + budget.Kelp, label .. " " .. zl.ZoneId .. " cluster count within budget")
		check(zl.Counts.CollisionProxies <= 2, label .. " " .. zl.ZoneId .. " at most 2 collision proxies")
		local proxies = 0
		for _, c in ipairs(zl.Clusters) do
			if c.CollisionProxy then
				proxies += 1
				check(c.Kind == "Rock", label .. " collision proxy only on rock shelf clusters")
				check(c.ProxyWidth > 0 and c.ProxyHeight > 0 and c.ProxyDepth > 0, label .. " proxy dimensions positive")
			end
		end
		check(proxies == zl.Counts.CollisionProxies, label .. " proxy count consistent")

		totalRock += counts.Rock + counts.Wreck
		totalCoral += counts.Coral
		totalKelp += counts.Kelp
		totalWreck += counts.Wreck
		totalFish += #zl.FishSpots
		totalClusters += #zl.Clusters
	end
	check(totalRock == expectedBudget.Rock, label .. " total rock budget " .. tostring(totalRock) .. "/" .. tostring(expectedBudget.Rock))
	check(totalCoral == expectedBudget.Coral, label .. " total coral budget")
	check(totalKelp == expectedBudget.Kelp, label .. " total kelp budget")
	check(totalFish == expectedBudget.Fish, label .. " total fish budget")
	check(totalClusters == layout.Counts.Clusters, label .. " total cluster count")
	check(layout.Counts.Props == totalRock + totalCoral + totalKelp, label .. " total props count")
	check(layout.Counts.CollisionProxies <= 6, label .. " total collision proxies bounded")
	check(layout.Counts.Wreck == totalWreck, label .. " wreck count consistent")
end

validateLayout(layoutA, "desktop", "desktop")

local layoutMobile = Builder.computeLayout({ seed = 424242, tier = "mobile" })
validateLayout(layoutMobile, "mobile", "mobile")
local mobileClusters = 0
for _, zl in ipairs(layoutMobile.Zones) do
	mobileClusters += #zl.Clusters
end
check(mobileClusters < layoutA.Counts.Clusters, "mobile layout has fewer clusters than desktop")
check(layoutMobile.Counts.Fish < layoutA.Counts.Fish, "mobile layout has fewer fish spots")

-- Layout with explicit terrain floor inside shallow band anchors shallow zone on seabed.
local terrainLayout = Builder.computeLayout({ seed = 7, tier = "mobile", oceanConfig = { OceanFloorY = -24 } })
local terrainShallow = terrainLayout.Zones[1]
check(terrainShallow.ZoneId == "ShallowKelp" and near(terrainShallow.Y, -24) and terrainShallow.OnSeabed == true, "layout anchors shallow zone on terrain inside band")
check(terrainLayout.FloorY == -24 and terrainLayout.FloorSource == "OceanFloorY", "layout reads oceanConfig floor")

-- Deep wreck zone should be on the seabed with default -150 and use wreck keys.
local deepLayout = layoutA.Zones[3]
check(deepLayout.ZoneId == "DeepWreck" and deepLayout.OnSeabed == true, "deep wreck layout on seabed")
local wreckKeyFound = false
for _, prop in ipairs(deepLayout.Props) do
	if prop.Kind == "Wreck" then
		wreckKeyFound = true
		check(string.sub(prop.AssetKey, 1, 6) == "Wreck_", "wreck props use Wreck_ logical keys")
	end
end
check(wreckKeyFound, "deep wreck zone uses manifest wreck asset keys")

-- 6. Visibility depth factor + depth state ----------------------------------
local v0 = Visibility.computeDepthVisibility(0)
local v15 = Visibility.computeDepthVisibility(15)
local v30 = Visibility.computeDepthVisibility(30)
local v60 = Visibility.computeDepthVisibility(60)
local v90 = Visibility.computeDepthVisibility(90)
local v200 = Visibility.computeDepthVisibility(200)
local vHuge = Visibility.computeDepthVisibility(100000)
check(near(v0, 1), "visibility factor at surface = 1")
check(v15 < v0 and v30 < v15 and v60 < v30 and v90 < v60 and v200 < v90, "visibility factor decreases monotonically with depth")
check(vHuge >= 0.18 - 1e-6 and vHuge <= 0.1801, "visibility factor approaches minFactor floor (got " .. tostring(vHuge) .. ")")
check(Visibility.computeDepthVisibility(-5) == 0, "above waterline visibility factor = 0")
check(Visibility.computeDepthVisibility(0 / 0) == 0 and Visibility.computeDepthVisibility(nil) == 0, "invalid depth -> 0")
check(v30 >= 0 and v30 <= 1, "visibility factor bounded 0..1")

local uw, depth1 = Visibility.resolveDepthState(true, 42, nil, 0)
check(uw == true and near(depth1, 42), "resolveDepthState uses OceanCameraDepth attr")
local uw2, depth2 = Visibility.resolveDepthState(nil, nil, -18, 0)
check(uw2 == true and near(depth2, 18), "resolveDepthState camera fallback below surface")
local uw3, depth3 = Visibility.resolveDepthState(false, 42, -18, 0)
check(uw3 == false and depth3 == 0, "explicit not-underwater attr zeroes depth")
local uw4, depth4 = Visibility.resolveDepthState(nil, nil, 12, 0)
check(uw4 == false and depth4 == 0, "camera above surface is not underwater")

-- Controller is constructible without Roblox instances and cleans up gracefully.
local vis = Visibility.new({ enabled = true, quality = "mobile", reducedMotion = true, maxParticles = 40 })
check(vis ~= nil and vis:getState().Quality == "mobile" and vis:getState().ReducedMotion == true, "visibility controller constructs with pure opts")
vis:setEnabled(false)
check(vis:getState().Enabled == false, "visibility setEnabled(false)")
vis:setEnabled(true)
vis:setReducedMotion(false)
check(vis:getState().ReducedMotion == false, "visibility setReducedMotion(false)")
vis:update(1 / 30)
vis:destroy()
vis:destroy() -- idempotent
check(vis.destroyed == true and vis:getState().DepthFactor == 0, "visibility destroy idempotent and clears state")

-- 7. Audio mix + guarded environment forwarding ------------------------------
local surfaceMix = Audio.computeMix({ underwater = false, depth = 0, indoorFactor = 0, intensity = 1 })
check(surfaceMix.underwater == false and surfaceMix.indoorFactor == 0 and near(surfaceMix.rainExposure, 1) and near(surfaceMix.intensity, 1), "surface audio mix unchanged")
local shallowMix = Audio.computeMix({ underwater = true, depth = 8 })
local deepMix = Audio.computeMix({ underwater = true, depth = 80 })
check(shallowMix.underwater and shallowMix.rainExposure == 0, "underwater mix suppresses rain exposure")
check(shallowMix.indoorFactor >= 0.45, "underwater mix increases indoor/muffle factor")
check(deepMix.indoorFactor > shallowMix.indoorFactor, "deeper underwater mix has stronger muffle")
check(deepMix.intensity < shallowMix.intensity and shallowMix.intensity <= 1, "deeper underwater mix lowers intensity")
check(deepMix.rainExposure == 0, "deep underwater rain exposure zero")
local caveMix = Audio.computeMix({ underwater = false, indoorFactor = 0.8, intensity = 1 })
check(near(caveMix.rainExposure, 0.2, 1e-6) and near(caveMix.indoorFactor, 0.8), "cave mix reduces rain exposure")
check(caveMix.intensity < 1, "cave mix lowers intensity")
check(Audio.applyToStormAudio(nil, surfaceMix) == false, "guarded apply handles missing StormAudio")
check(Audio.applyToStormAudio({}, surfaceMix) == false, "guarded apply handles missing setEnvironment")

local envCalls = {}
local mockStormAudio = {
	setEnvironment = function(_, env)
		table.insert(envCalls, env)
	end,
}
check(Audio.applyToStormAudio(mockStormAudio, { underwater = true, indoorFactor = 0.5, rainExposure = 0, intensity = 0.8 }) == true, "guarded apply forwards to StormAudio:setEnvironment")
envCalls = {}

local audio = Audio.new({ stormAudio = mockStormAudio })
audio:setUnderwater(true, 45)
audio:update(1 / 30)
check(#envCalls == 1, "audio controller calls setEnvironment once on state change")
check(envCalls[1].underwater == true and envCalls[1].rainExposure == 0, "audio controller forwards underwater env")
check(envCalls[1].indoorFactor > 0.45, "audio controller forwards depth muffle")
audio:update(1 / 30)
check(#envCalls == 1, "audio controller does not spam setEnvironment on unchanged state")
audio:setUnderwater(true, 90)
audio:update(1 / 30)
check(#envCalls == 2 and envCalls[2].indoorFactor > envCalls[1].indoorFactor, "audio controller updates env when depth changes")
audio:setEnabled(false)
check(#envCalls == 3 and envCalls[3].underwater == false and near(envCalls[3].indoorFactor, 0), "audio controller restores surface env when disabled")
audio:setEnabled(true)
audio:setUnderwater(nil, nil)
audio:update(1 / 30)
audio:destroy()
audio:update(1 / 30)
check(audio:getState().Updates >= 2, "audio controller updates and destroys safely")

print(string.format("Underwater system checks: %d passed, %d failed", passed, failed))
if failed > 0 then
	error(string.format("%d underwater system check(s) failed", failed))
end
print("\nALL UNDERWATER SYSTEM CHECKS PASSED")
