-- Pure Lune validation for StormRockFormationCatalog + StormOceanServer wiring:
-- exactly one main island + 12 outcrops, unique keys, preserved coordinates /
-- radii / foam / spray metadata, valid reveal metadata, SeaStack visual keys,
-- getters, and server parity (catalog-driven builder, no hardcoded outcrop
-- table, unchanged collision proxy formulas, template fallback + QA attrs).
-- Run: lune run tests/test_rock_catalog.luau

local fs = require("@lune/fs")

local Catalog = require("../src/shared/StormRockFormationCatalog")
local AssetCatalog = require("../src/shared/EnvironmentAssetCatalog")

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

local function approx(a, b, eps, msg)
	check(type(a) == "number" and type(b) == "number" and math.abs(a - b) <= (eps or 1e-9),
		string.format("%s (got %s want %s)", msg, tostring(a), tostring(b)))
end

local function finite(n)
	return type(n) == "number" and n == n and math.abs(n) < math.huge
end

-- Existing numeric contract consumed by StormShoreVfx / StormFoamVfx / audio
-- and the former StormOceanServer ROCK_OUTCROPS table. Must not move.
local EXPECTED = {
	{ Key = "StormIslandMain", Kind = "Island", X = 30, Z = -26, Radius = 14.0, Width = 17.5, Depth = 16.0, Yaw = 0, TopY = 12.0, PeakHeight = 12.0, FoamRadius = 20.0, SprayCount = 3 },
	{ Key = "StormOutcrop_01", Kind = "Outcrop", X = -22, Z = 44, Radius = 6.4, Width = 8.0, Depth = 6.8, Yaw = 18, TopY = 7.5, PeakHeight = 7.5, FoamRadius = 9.6, SprayCount = 2 },
	{ Key = "StormOutcrop_02", Kind = "Outcrop", X = 32, Z = 32, Radius = 8.4, Width = 10.5, Depth = 9.0, Yaw = -24, TopY = 10.0, PeakHeight = 10.0, FoamRadius = 12.6, SprayCount = 2 },
	{ Key = "StormOutcrop_03", Kind = "Outcrop", X = -10, Z = 62, Radius = 5.6, Width = 7.0, Depth = 6.2, Yaw = 42, TopY = 6.5, PeakHeight = 6.5, FoamRadius = 8.4, SprayCount = 2 },
	{ Key = "StormOutcrop_04", Kind = "Outcrop", X = -62, Z = 34, Radius = 9.6, Width = 12.0, Depth = 10.0, Yaw = 11, TopY = 12.5, PeakHeight = 12.5, FoamRadius = 14.4, SprayCount = 3 },
	{ Key = "StormOutcrop_05", Kind = "Outcrop", X = 65, Z = 38, Radius = 7.2, Width = 9.0, Depth = 8.0, Yaw = -52, TopY = 8.5, PeakHeight = 8.5, FoamRadius = 10.8, SprayCount = 2 },
	{ Key = "StormOutcrop_06", Kind = "Outcrop", X = 28, Z = 106, Radius = 8.8, Width = 11.0, Depth = 9.5, Yaw = 33, TopY = 11.5, PeakHeight = 11.5, FoamRadius = 13.2, SprayCount = 3 },
	{ Key = "StormOutcrop_07", Kind = "Outcrop", X = -38, Z = 82, Radius = 6.8, Width = 8.5, Depth = 7.2, Yaw = -15, TopY = 7.0, PeakHeight = 7.0, FoamRadius = 10.2, SprayCount = 2 },
	{ Key = "StormOutcrop_08", Kind = "Outcrop", X = -82, Z = -47, Radius = 8.0, Width = 10.0, Depth = 8.5, Yaw = -38, TopY = 10.5, PeakHeight = 10.5, FoamRadius = 12.0, SprayCount = 2 },
	{ Key = "StormOutcrop_09", Kind = "Outcrop", X = -115, Z = -4, Radius = 6.0, Width = 7.5, Depth = 7.0, Yaw = 64, TopY = 6.5, PeakHeight = 6.5, FoamRadius = 9.0, SprayCount = 2 },
	{ Key = "StormOutcrop_10", Kind = "Outcrop", X = 101, Z = -27, Radius = 10.0, Width = 12.5, Depth = 10.5, Yaw = -9, TopY = 13.0, PeakHeight = 13.0, FoamRadius = 15.0, SprayCount = 3 },
	{ Key = "StormOutcrop_11", Kind = "Outcrop", X = 112, Z = -65, Radius = 7.0, Width = 8.8, Depth = 7.6, Yaw = 47, TopY = 8.0, PeakHeight = 8.0, FoamRadius = 10.5, SprayCount = 2 },
	{ Key = "StormOutcrop_12", Kind = "Outcrop", X = 75, Z = -130, Radius = 9.2, Width = 11.5, Depth = 9.8, Yaw = -63, TopY = 11.0, PeakHeight = 11.0, FoamRadius = 13.8, SprayCount = 3 },
}

-- Counts / structural invariants ----------------------------------------------
local formations = Catalog.getAll()
check(#formations == 13, "catalog has exactly 13 formations")
check(Catalog.Count == 13, "Catalog.Count == 13")
check(Catalog.OutcropCount == 12, "Catalog.OutcropCount == 12")
local outcrops = Catalog.getOutcrops()
check(#outcrops == 12, "getOutcrops() returns 12 entries")
check(#Catalog.Outcrops == 12, "Catalog.Outcrops has 12 entries")

local island = Catalog.getIsland()
check(island ~= nil, "getIsland() returns an entry")
check(island.Key == "StormIslandMain", "island key is StormIslandMain")
check(Catalog.IslandKey == "StormIslandMain", "IslandKey == StormIslandMain")
check(island.Kind == "Island", "island Kind == Island")
check(Catalog.get("StormIslandMain") == island, "get(IslandKey) returns the island entry")
check(Catalog.isKey("StormIslandMain") == true, "isKey(island) true")
check(Catalog.isKey("StormOutcrop_12") == true, "isKey(StormOutcrop_12) true")
check(Catalog.isKey("StormOutcrop_13") == false, "isKey(StormOutcrop_13) false")
check(Catalog.get("StormOutcrop_13") == nil, "get(unknown) is nil")

local islandCount = 0
local seenKeys = {}
for i, expected in ipairs(EXPECTED) do
	local entry = formations[i]
	check(entry ~= nil, "formation " .. i .. " exists")
	if entry ~= nil then
		check(type(entry.Key) == "string" and entry.Key ~= "", "formation " .. i .. " has key")
		check(seenKeys[entry.Key] == nil, "unique key: " .. tostring(entry.Key))
		seenKeys[entry.Key] = true
		check(Catalog.get(entry.Key) == entry, "get()/ByKey resolves " .. entry.Key)
		check(entry.Key == expected.Key, string.format("formation %d key order %s want %s", i, tostring(entry.Key), expected.Key))
		check(entry.Kind == expected.Kind, entry.Key .. " Kind")
		if entry.Kind == "Island" then
			islandCount += 1
		end
		for _, field in ipairs({ "X", "Z", "Radius", "Width", "Depth", "Yaw", "TopY", "PeakHeight", "WaterlineHeight", "FoamRadius", "SprayCount", "WindwardOffset", "RevealMinDistance", "RevealMaxDistance", "RevealPriority", "RevealCooldown" }) do
			check(finite(entry[field]), string.format("%s.%s finite (got %s)", entry.Key, field, tostring(entry[field])))
		end
		approx(entry.X, expected.X, 1e-9, entry.Key .. " X preserved")
		approx(entry.Z, expected.Z, 1e-9, entry.Key .. " Z preserved")
		approx(entry.Radius, expected.Radius, 1e-9, entry.Key .. " Radius preserved")
		approx(entry.Width, expected.Width, 1e-9, entry.Key .. " Width preserved")
		approx(entry.Depth, expected.Depth, 1e-9, entry.Key .. " Depth preserved")
		approx(entry.Yaw, expected.Yaw, 1e-9, entry.Key .. " Yaw preserved")
		approx(entry.TopY, expected.TopY, 1e-9, entry.Key .. " TopY preserved")
		approx(entry.PeakHeight, expected.PeakHeight, 1e-9, entry.Key .. " PeakHeight preserved")
		approx(entry.TopY, entry.PeakHeight, 1e-9, entry.Key .. " TopY == PeakHeight")
		approx(entry.FoamRadius, expected.FoamRadius, 1e-9, entry.Key .. " FoamRadius preserved")
		check(entry.SprayCount == expected.SprayCount, entry.Key .. " SprayCount preserved")
		check(entry.Width > 0 and entry.Depth > 0 and entry.Radius > 0, entry.Key .. " positive dimensions")
		check(entry.PeakHeight > 0, entry.Key .. " positive PeakHeight")
		check(entry.WaterlineHeight > 0 and entry.WaterlineHeight < entry.PeakHeight, entry.Key .. " sane WaterlineHeight")
		check(entry.SprayCount == 2 or entry.SprayCount == 3, entry.Key .. " SprayCount is 2 or 3")
		approx(entry.WindwardOffset, 0.82, 1e-9, entry.Key .. " WindwardOffset == 0.82")
		check(math.abs(entry.X) <= 500 and math.abs(entry.Z) <= 500, entry.Key .. " inside world bounds")
		check(entry.RevealMinDistance > 0 and entry.RevealMaxDistance > entry.RevealMinDistance, entry.Key .. " reveal distance range")
		check(entry.RevealPriority > 0 and entry.RevealPriority <= 1.1, entry.Key .. " reveal priority range")
		check(entry.RevealCooldown > 0, entry.Key .. " reveal cooldown positive")

		-- Visual asset key must be a registered SeaStack template key.
		check(type(entry.VisualAssetKey) == "string" and string.sub(entry.VisualAssetKey, 1, 9) == "SeaStack_",
			entry.Key .. " VisualAssetKey is SeaStack_*")
		local assetEntry = AssetCatalog.get(entry.VisualAssetKey)
		check(assetEntry ~= nil and assetEntry.category == "SeaStacks",
			entry.Key .. " VisualAssetKey registered under SeaStacks: " .. tostring(entry.VisualAssetKey))
		local candidates = Catalog.getTemplateCandidates(entry)
		check(type(candidates) == "table" and candidates[1] == entry.VisualAssetKey, entry.Key .. " template candidates start with VisualAssetKey")
		check(#Catalog.getTemplateCandidates(entry.VisualAssetKey) == #candidates, "getTemplateCandidates accepts raw key string")

		local dxI = entry.X - island.X
		local dzI = entry.Z - island.Z
		local distOrigin = math.sqrt(entry.X * entry.X + entry.Z * entry.Z)
		if entry.Kind == "Outcrop" then
			-- Outcrop collision footprint half-extent = max(width, depth) * 0.8
			-- (catalog radii rounded to 0.1: StormOutcrop_11 = 7.0 vs 7.04).
			approx(entry.Radius, math.max(entry.Width, entry.Depth) * 0.8, 0.05, entry.Key .. " Radius ~= max(W,D)*0.8")
			approx(entry.FoamRadius, entry.Radius * 1.5, 1e-9, entry.Key .. " FoamRadius == Radius*1.5")
			check(distOrigin >= 40 and distOrigin <= 160, entry.Key .. " play-area distance 40..160")
			check(math.sqrt(dxI * dxI + dzI * dzI) >= island.Radius + entry.Radius, entry.Key .. " clear of island footprint")
			local index = i - 1
			approx(entry.RevealPriority, 0.55 + math.clamp(entry.PeakHeight / 20, 0, 0.5), 1e-9, entry.Key .. " reveal priority formula preserved")
			check(entry.RevealCooldown == 10 + (index % 3) * 2, entry.Key .. " reveal cooldown formula preserved")
			check(entry.RevealMinDistance == 24 and entry.RevealMaxDistance == 460, entry.Key .. " reveal distance preserved")
		else
			check(entry.FoamRadius >= entry.Radius, entry.Key .. " island FoamRadius covers Radius")
		end
	end
end
check(islandCount == 1, "exactly one main island entry")
check(#formations - islandCount == 12, "exactly 12 outcrop entries")

-- Island reveal metadata + config parity preserved.
if island ~= nil then
	approx(island.RevealMinDistance, 36, 1e-9, "island RevealMinDistance preserved")
	approx(island.RevealMaxDistance, 540, 1e-9, "island RevealMaxDistance preserved")
	approx(island.RevealPriority, 1.0, 1e-9, "island RevealPriority preserved")
	approx(island.RevealCooldown, 14, 1e-9, "island RevealCooldown preserved")
	approx(island.Radius, 14.0, 1e-9, "island Radius preserved")
	approx(island.FoamRadius, 20.0, 1e-9, "island FoamRadius preserved")
	check(island.SprayCount == 3, "island SprayCount preserved")
	check(island.X == 30 and island.Z == -26, "island X/Z matches StormOceanConfig.Island")
end

-- Getters ---------------------------------------------------------------------
for i = 1, 12 do
	check(Catalog.getOutcrop(i) == outcrops[i], "getOutcrop(" .. i .. ") matches Outcrops[" .. i .. "]")
end
check(Catalog.getOutcrop(0) == nil, "getOutcrop(0) nil")
check(Catalog.getOutcrop(13) == nil, "getOutcrop(13) nil")

-- findNear (used by VFX/audio consumers).
local nearIsland = Catalog.findNear(30, -26)
check(nearIsland ~= nil and nearIsland.Key == "StormIslandMain", "findNear island center -> island")
local near1 = Catalog.findNear(-22, 44)
check(near1 ~= nil and near1.Key == "StormOutcrop_01", "findNear outcrop 01 center -> StormOutcrop_01")
check(Catalog.findNear(0, 0) == nil, "findNear origin (open water) -> nil")

-- Template candidates include kit alias names so authored templates under
-- either canonical or original kit names are found.
local seenVisualKeys = {}
for _, entry in ipairs(formations) do
	seenVisualKeys[entry.VisualAssetKey] = true
end
check(seenVisualKeys["SeaStack_Arch_A"] == true, "catalog uses SeaStack_Arch_A")
check(seenVisualKeys["SeaStack_Fang_A"] == true, "catalog uses SeaStack_Fang_A")
check(seenVisualKeys["SeaStack_Shelf_A"] == true, "catalog uses SeaStack_Shelf_A")
check(seenVisualKeys["SeaStack_BasaltCluster_A"] == true, "catalog uses SeaStack_BasaltCluster_A")
check(seenVisualKeys["SeaStack_LowBoulder_A"] == true, "catalog uses SeaStack_LowBoulder_A")
local archCandidates = Catalog.getTemplateCandidates("SeaStack_Arch_A")
check(archCandidates[1] == "SeaStack_Arch_A" and #archCandidates >= 2, "SeaStack_Arch_A has kit alias candidate")
check(#Catalog.getTemplateCandidates("NoSuchKey") == 1, "unknown raw key returns itself only")
check(#Catalog.getTemplateCandidates("") == 0, "empty key returns no candidates")

-- Server parity: StormOceanServer must be catalog-driven, keep the greybox
-- fallback + collision proxies, sanitize templates and publish honest QA attrs.
local serverSrc = fs.readFile("src/server/StormOceanServer.luau")
check(type(serverSrc) == "string" and #serverSrc > 0, "read StormOceanServer.luau")
check(string.find(serverSrc, 'require(shared:WaitForChild("StormRockFormationCatalog"))', 1, true) ~= nil,
	"server requires shared StormRockFormationCatalog")
check(string.find(serverSrc, "StormRockFormationCatalog.getIsland()", 1, true) ~= nil,
	"server reads island entry from catalog")
check(string.find(serverSrc, "StormRockFormationCatalog.getOutcrops()", 1, true) ~= nil,
	"server reads outcrops from catalog")
check(string.find(serverSrc, "StormRockFormationCatalog.getTemplateCandidates(", 1, true) ~= nil,
	"server resolves template names via catalog candidates")
check(string.find(serverSrc, "ROCK_OUTCROPS", 1, true) == nil,
	"server has no hardcoded ROCK_OUTCROPS table")
check(string.find(serverSrc, "StormOutcrop_", 1, true) == nil,
	"server has no hardcoded StormOutcrop_* keys")
check(string.find(serverSrc, "ISLAND_ROCKS", 1, true) == nil,
	"server has no hardcoded ISLAND_ROCKS table")
check(string.find(serverSrc, "ISLAND_FALLBACK_BLOCKS", 1, true) ~= nil,
	"server keeps greybox slate block fallback for island")
check(string.find(serverSrc, "ISLAND_FALLBACK_BASE_ROCKS", 1, true) ~= nil,
	"server keeps greybox base pillar fallback")
check(string.find(serverSrc, "local island = Config.Island", 1, true) ~= nil,
	"server still honours Config.Island gate")

-- Positions/radii/proxies/reveal metadata come from catalog entries.
for _, field in ipairs({ "formation.X", "formation.Z", "formation.Width", "formation.Depth", "formation.Yaw", "formation.TopY" }) do
	check(string.find(serverSrc, field, 1, true) ~= nil, "server reads " .. field)
end
check(string.find(serverSrc, "formation.PeakHeight", 1, true) ~= nil, "server reads formation.PeakHeight")
check(string.find(serverSrc, "formation.VisualAssetKey", 1, true) ~= nil, "server reads formation.VisualAssetKey")
check(string.find(serverSrc, "islandEntry.X", 1, true) ~= nil and string.find(serverSrc, "islandEntry.Z", 1, true) ~= nil,
	"server uses catalog island X/Z")
check(string.find(serverSrc, "formation.RevealMinDistance", 1, true) ~= nil
	and string.find(serverSrc, "formation.RevealMaxDistance", 1, true) ~= nil
	and string.find(serverSrc, "formation.RevealPriority", 1, true) ~= nil
	and string.find(serverSrc, "formation.RevealCooldown", 1, true) ~= nil,
	"server uses catalog reveal metadata for outcrops")
check(string.find(serverSrc, "islandEntry.RevealMinDistance", 1, true) ~= nil
	and string.find(serverSrc, "islandEntry.RevealCooldown", 1, true) ~= nil,
	"server uses catalog reveal metadata for island")
check(string.find(serverSrc, 'local REVEAL_LANDMARK_TAG = "StormRevealLandmark"', 1, true) ~= nil,
	"server preserves StormRevealLandmark tag")
check(string.find(serverSrc, "CollectionService:AddTag(asset, REVEAL_LANDMARK_TAG)", 1, true) ~= nil,
	"server tags visual root via CollectionService")
check(string.find(serverSrc, 'asset:SetAttribute("RevealMinDistance", minDistance)', 1, true) ~= nil
	and string.find(serverSrc, 'asset:SetAttribute("RevealMaxDistance", maxDistance)', 1, true) ~= nil
	and string.find(serverSrc, 'asset:SetAttribute("RevealPriority", priority)', 1, true) ~= nil
	and string.find(serverSrc, 'asset:SetAttribute("RevealCooldown", cooldown)', 1, true) ~= nil,
	"server writes reveal attributes on visual model root")

-- Collision proxy count/formulas unchanged (3 island proxies + 2 per outcrop).
check(string.find(serverSrc, "local proxyCount = 3 + #outcrops * 2", 1, true) ~= nil,
	"server proxy count remains 3 + 12*2")
check(string.find(serverSrc, '"RevealLandmarkCount", 1 + #outcrops', 1, true) ~= nil,
	"server RevealLandmarkCount remains 1 + 12")
check(string.find(serverSrc, 'makeProxy(proxyFolder, "Proxy_StormIslandMain_Base", Vector3.new(22, 8, 20)', 1, true) ~= nil
	and string.find(serverSrc, 'makeProxy(proxyFolder, "Proxy_StormIslandMain_Peak", Vector3.new(7, 7, 6)', 1, true) ~= nil
	and string.find(serverSrc, 'makeProxy(proxyFolder, "Proxy_StormIslandMain_Shoulder", Vector3.new(10, 4, 10)', 1, true) ~= nil,
	"server retains the 3 StormIsland proxy extents")
check(string.find(serverSrc, '"Proxy_" .. key .. "_Body", Vector3.new(width * 1.6, 14, depth * 1.6)', 1, true) ~= nil,
	"server retains outcrop Body proxy extents")
check(string.find(serverSrc, '"Proxy_" .. key .. "_Peak", Vector3.new(width * 0.86, crownH + 2.5, depth * 0.86)', 1, true) ~= nil,
	"server retains outcrop Peak proxy extents")

-- Authored template handoff + sanitize + honest readiness publication.
check(string.find(serverSrc, '"TempestTideAssets"', 1, true) ~= nil
	and string.find(serverSrc, '"Landmarks"', 1, true) ~= nil,
	"server resolves ReplicatedStorage.TempestTideAssets.Landmarks")
check(string.find(serverSrc, "part.Anchored = true", 1, true) ~= nil
	and string.find(serverSrc, "part.CanCollide = false", 1, true) ~= nil
	and string.find(serverSrc, "part.CanTouch = false", 1, true) ~= nil
	and string.find(serverSrc, "part.CanQuery = false", 1, true) ~= nil
	and string.find(serverSrc, "part.Massless = true", 1, true) ~= nil,
	"server sanitizes cloned template parts (anchored, no collide/touch/query, massless)")
check(string.find(serverSrc, '"AssetReady_" .. key, ready', 1, true) ~= nil,
	"server publishes per-formation AssetReady_* honestly")
check(string.find(serverSrc, '"RockVisualTemplateCount", templateCount', 1, true) ~= nil
	and string.find(serverSrc, '"RockVisualProceduralCount", proceduralCount', 1, true) ~= nil
	and string.find(serverSrc, '"RockVisualCount", templateCount + proceduralCount', 1, true) ~= nil,
	"server publishes honest template/procedural visual counts")

print(string.format("Rock catalog checks: %d passed, %d failed", passed, failed))
if failed > 0 then
	error(string.format("%d rock catalog check(s) failed", failed))
end
print("\nALL ROCK CATALOG CHECKS PASSED")
