--!nonstrict
-- The explicit V1.2 place never starts this legacy gameplay owner.
if game:GetService("Workspace"):GetAttribute("TT_GameplayExperience") == "SubmarineV12" then return end
--[[
UnderwaterServer - server Script that builds the authoritative underwater
habitat world and publishes deterministic zone/species seeds.

What it does (server state only, no per-fish physics, no remotes):
  1. Waits (bounded) for the tunnel/ship setup to land so habitats are created
     after them, then cleans any previous Workspace.UnderwaterWorld /
     Workspace.UnderwaterHabitats.
  2. Creates Workspace.UnderwaterWorld (Folder) and builds the habitat via
     UnderwaterHabitatBuilder.build(Workspace, { parent = World,
     name = "Habitats", seed = worldSeed }). Missing modules/assets degrade to
     zone metadata only (UnderwaterBuilderOk=false).
  3. Publishes deterministic attrs:
       World: UnderwaterWorldSeed, UnderwaterZoneCount, UnderwaterZones,
              UnderwaterZoneSeed_<Id>, UnderwaterZoneSpecies_<Id>,
              UnderwaterSpeciesSeed_<Zone>_<Species>, depth/radius/center attrs,
              UnderwaterBuilderOk, UnderwaterHabitatParts, UnderwaterServerReady...
       World/Zones/Zone_<Id> folders mirror the zone data for client tools.
       World/ServerState: ambient ecology phase/clock (2s tick, no replication
       spam beyond a couple of attributes).
  4. Cleans up the ambient loop when the world is destroyed or the server
     closes.

Requires ReplicatedStorage.UnderwaterShared (UnderwaterConfig,
UnderwaterHabitatBuilder, UnderwaterAssetManifest) plus pre-imported
Model/MeshPart templates under ReplicatedStorage.TempestTideAssets.Underwater
(children named by manifest key, e.g. ReefRock_Shelf_A, ReefRock_Shelf_A_LOD1).
Missing modules/templates degrade to zone metadata + procedural clusters
(UnderwaterAssetTemplatesFound=0, AssetMissing_<key>=true). Guarded with pcall.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local WORLD_NAME = "UnderwaterWorld"
local HABITAT_NAME = "Habitats"
local SERVER_VERSION = "underwater-server-1"
local BASE_WORLD_SEED = 20261223
local WAIT_FOR_WORLD_SECONDS = 10
local AMBIENT_TICK_SECONDS = 2

local function hashString(str)
	local h = 2166136261
	for i = 1, #str do
		h = bit32.bxor(h, string.byte(str, i))
		h = (h * 16777619) % 4294967296
	end
	return h
end

local function mixSeed(a, b, c)
	local h = bit32.bxor((a or 0) % 4294967296, (b or 0) % 4294967296)
	h = (h * 2654435761 + (c or 0) * 40503 + 0x9E3779B9) % 4294967296
	h = bit32.bxor(h, bit32.rshift(h, 15))
	h = (h * 2246822519) % 4294967296
	h = bit32.bxor(h, bit32.rshift(h, 13))
	return h
end

local FALLBACK_ZONES = {
	{
		Id = "ShallowKelp",
		Name = "Shallow Kelp Edge",
		MinDepth = 15,
		MaxDepth = 30,
		TargetDepth = 22,
		Seed = 314159,
		Center = { X = 95, Z = -155 },
		Radius = 55,
		Species = { "Herring", "Mackerel", "Crab" },
		Budgets = { desktop = { Fish = 40 }, mobile = { Fish = 16 } },
	},
	{
		Id = "RockyShelf",
		Name = "Rocky Reef Shelf",
		MinDepth = 30,
		MaxDepth = 60,
		TargetDepth = 45,
		Seed = 271828,
		Center = { X = 235, Z = -95 },
		Radius = 70,
		Species = { "Cod", "Mackerel", "Lobster", "Urchin" },
		Budgets = { desktop = { Fish = 36 }, mobile = { Fish = 14 } },
	},
	{
		Id = "DeepWreck",
		Name = "Deep Wreck Pocket",
		MinDepth = 60,
		MaxDepth = math.huge,
		TargetDepth = 82,
		Seed = 161803,
		Center = { X = -140, Z = -270 },
		Radius = 65,
		Species = { "Ling", "Anglerfish", "Lobster" },
		Budgets = { desktop = { Fish = 24 }, mobile = { Fish = 10 } },
	},
	{
		Id = "LanternReef",
		Name = "Lantern Reef",
		MinDepth = 3,
		MaxDepth = 12,
		TargetDepth = 8,
		Seed = 864213,
		Center = { X = -100, Z = 150 },
		Radius = 34,
		Species = { "ReefFish", "Koi", "LongBass", "LargemouthBass", "Herring", "Mackerel" },
		Budgets = { desktop = { Fish = 48 }, mobile = { Fish = 18 } },
	},
}

-- Clean previous world / loose habitat model from earlier runs.
local function cleanupExisting()
	local oldWorld = Workspace:FindFirstChild(WORLD_NAME)
	if oldWorld ~= nil then
		oldWorld:Destroy()
	end
	local oldHabitat = Workspace:FindFirstChild("UnderwaterHabitats")
	if oldHabitat ~= nil then
		oldHabitat:Destroy()
	end
	for _, attr in ipairs({ "UnderwaterHabitatsBuilt", "UnderwaterHabitatsSource", "UnderwaterHabitatsFloorY" }) do
		pcall(function()
			Workspace:SetAttribute(attr, nil)
		end)
	end
end

-- Wait until the tunnel and ship baseline exist (bounded) so the habitat
-- builder runs after them and can read the settled seabed.
local function waitForBaseline()
	local deadline = os.clock() + WAIT_FOR_WORLD_SECONDS
	while os.clock() < deadline do
		local tunnel = Workspace:FindFirstChild("Tunnel")
		local ship = Workspace:FindFirstChild("ExistingShip")
			or Workspace:FindFirstChild("IntroSequence")
			or Workspace:FindFirstChild("StormBoat")
		if tunnel ~= nil and ship ~= nil then
			return true
		end
		task.wait(0.25)
	end
	return false
end

-- Resolve shared modules (UnderwaterShared first, then OceanShared as a
-- development fallback when modules are synced to the ocean folder).
local function requireShared(name, timeout)
	local folders = {}
	local underwater = ReplicatedStorage:FindFirstChild("UnderwaterShared")
	if underwater ~= nil then
		folders[#folders + 1] = underwater
	end
	local ocean = ReplicatedStorage:FindFirstChild("OceanShared")
	if ocean ~= nil then
		folders[#folders + 1] = ocean
	end
	for i = 1, #folders do
		local module = folders[i]:FindFirstChild(name)
		if module ~= nil then
			local ok, result = pcall(require, module)
			if ok and type(result) == "table" then
				return result
			end
			warn("[UnderwaterServer] require " .. name .. " failed: " .. tostring(result))
			return nil
		end
	end
	-- Wait briefly if UnderwaterShared is still replicating late.
	if timeout and timeout > 0 then
		local deadline = os.clock() + timeout
		while os.clock() < deadline do
			local shared = ReplicatedStorage:FindFirstChild("UnderwaterShared")
			if shared ~= nil then
				local module = shared:FindFirstChild(name)
				if module ~= nil then
					local ok, result = pcall(require, module)
					if ok and type(result) == "table" then
						return result
					end
				end
			end
			task.wait(0.25)
		end
	end
	return nil
end

local function zoneCenterXZ(zone)
	if type(zone.Center) == "table" then
		return tonumber(zone.Center.X or zone.Center.x) or 0, tonumber(zone.Center.Z or zone.Center.z) or 0
	elseif typeof(zone.Center) == "Vector3" then
		return zone.Center.X, zone.Center.Z
	end
	return tonumber(zone.CenterX) or 0, tonumber(zone.CenterZ) or 0
end

local function zoneSpeciesList(zone)
	local list = {}
	local raw = zone.Species or zone.species or {}
	for i = 1, #raw do
		local v = raw[i]
		if type(v) == "string" then
			list[#list + 1] = v
		elseif type(v) == "table" and type(v.species) == "string" then
			list[#list + 1] = v.species
		end
	end
	return list
end

local function csv(list)
	local parts = {}
	for i = 1, #list do
		parts[i] = tostring(list[i])
	end
	return table.concat(parts, ",")
end

local function publishZone(world, zonesFolder, zone, index, worldSeed, floorY, Config)
	local id = tostring(zone.Id or zone.id or ("Zone" .. index))
	local centerX, centerZ = zoneCenterXZ(zone)
	local surfaceY = tonumber(zone.SurfaceY or zone.surfaceY) or 0
	local depthMin = tonumber(zone.MinDepth or zone.depthMin) or 15
	local depthMax = tonumber(zone.MaxDepth or zone.depthMax) or (depthMin + 30)
	if depthMax ~= depthMax then
		depthMax = math.huge
	end
	local radius = tonumber(zone.Radius or zone.radius) or 60
	local baseSeed = tonumber(zone.PlacementSeed or zone.Seed or zone.seed) or hashString(id)
	local zoneSeed
	if Config ~= nil and type(Config.getZoneSeed) == "function" then
		local ok, v = pcall(Config.getZoneSeed, id, worldSeed)
		if ok and type(v) == "number" then
			zoneSeed = math.floor(v)
		end
	end
	if zoneSeed == nil then
		zoneSeed = mixSeed(worldSeed, baseSeed, hashString(id))
	end
	local species = zoneSpeciesList(zone)
	local speciesSeeds = {}
	local desktopBudget = 0
	local mobileBudget = 0
	if type(zone.Budgets) == "table" then
		desktopBudget = tonumber(zone.Budgets.desktop and zone.Budgets.desktop.Fish) or 0
		mobileBudget = tonumber(zone.Budgets.mobile and zone.Budgets.mobile.Fish) or 0
	end

	-- World-level deterministic seed attrs (read by UnderwaterFaunaDirector).
	world:SetAttribute("UnderwaterZoneSeed_" .. id, zoneSeed)
	world:SetAttribute("UnderwaterZoneSpecies_" .. id, csv(species))
	world:SetAttribute("UnderwaterZoneDepthMin_" .. id, depthMin)
	world:SetAttribute("UnderwaterZoneDepthMax_" .. id, depthMax ~= math.huge and depthMax or 1000)
	world:SetAttribute("UnderwaterZoneRadius_" .. id, radius)
	world:SetAttribute("UnderwaterZoneCenter_" .. id, Vector3.new(centerX, surfaceY, centerZ))
	for si = 1, #species do
		local sp = species[si]
		speciesSeeds[sp] = mixSeed(zoneSeed, hashString(sp), si)
		world:SetAttribute("UnderwaterSpeciesSeed_" .. id .. "_" .. sp, speciesSeeds[sp])
	end

	local zoneFolder = Instance.new("Folder")
	zoneFolder.Name = "Zone_" .. id
	zoneFolder:SetAttribute("ZoneId", id)
	zoneFolder:SetAttribute("Name", tostring(zone.Name or id))
	zoneFolder:SetAttribute("MinDepth", depthMin)
	zoneFolder:SetAttribute("MaxDepth", depthMax ~= math.huge and depthMax or 1000)
	zoneFolder:SetAttribute("DepthUnbounded", depthMax == math.huge)
	zoneFolder:SetAttribute("SurfaceY", surfaceY)
	zoneFolder:SetAttribute("FloorY", floorY)
	zoneFolder:SetAttribute("CenterX", centerX)
	zoneFolder:SetAttribute("CenterZ", centerZ)
	zoneFolder:SetAttribute("Center", Vector3.new(centerX, surfaceY, centerZ))
	zoneFolder:SetAttribute("Radius", radius)
	zoneFolder:SetAttribute("UnderwaterZoneSeed", zoneSeed)
	zoneFolder:SetAttribute("Species", csv(species))
	zoneFolder:SetAttribute("FishBudgetDesktop", desktopBudget)
	zoneFolder:SetAttribute("FishBudgetMobile", mobileBudget)

	-- Also publish the attrs the fauna director reads from world/Zones folders.
	zoneFolder:SetAttribute("DepthMin", depthMin)
	zoneFolder:SetAttribute("DepthMax", depthMax ~= math.huge and depthMax or (depthMin + 40))
	zoneFolder:SetAttribute("HalfExtents", Vector3.new(radius, math.max(4, (math.min(depthMax, depthMin + 60) - depthMin) * 0.5 + 3), radius))
	zoneFolder:SetAttribute("Seed", zoneSeed)
	if #species > 0 then
		zoneFolder:SetAttribute("Species", csv(species))
	end
	zoneFolder.Parent = zonesFolder
	return {
		id = id,
		seed = zoneSeed,
		species = species,
		speciesSeeds = speciesSeeds,
	}
end

local function buildWorld(opts)
	opts = opts or {}
	local worldSeed = opts.worldSeed or BASE_WORLD_SEED
	local t0 = os.clock()
	cleanupExisting()

	local Config = opts.Config
	local Builder = opts.Builder
	local Manifest = opts.Manifest
	local zones = if Config ~= nil and type(Config.Zones) == "table" and #Config.Zones > 0 then Config.Zones else FALLBACK_ZONES

	-- Resolve pre-imported underwater templates from
	-- ReplicatedStorage.TempestTideAssets.Underwater (Model/MeshPart) once.
	-- Manifest module (when synced) supplies aliases + LOD metadata; if it is
	-- missing we still collect templates by direct child name.
	local assetTemplates = {}
	local templateFolder = nil
	if Manifest ~= nil and type(Manifest.resolveTemplates) == "function" then
		local resolvedTemplates, folder = Manifest.resolveTemplates({})
		if type(resolvedTemplates) == "table" then
			assetTemplates = resolvedTemplates
		end
		templateFolder = folder
	end
	if templateFolder == nil then
		local okFolder, folder = pcall(function()
			local root = ReplicatedStorage:FindFirstChild("TempestTideAssets")
			if root == nil then
				return nil
			end
			return root:FindFirstChild("Underwater")
		end)
		if okFolder and typeof(folder) == "Instance" then
			templateFolder = folder
			local okChildren, children = pcall(function()
				return folder:GetChildren()
			end)
			if okChildren and type(children) == "table" then
				for i = 1, #children do
					local child = children[i]
					if child:IsA("Model") or child:IsA("MeshPart") then
						if assetTemplates[child.Name] == nil then
							assetTemplates[child.Name] = child
						end
					end
				end
			end
		end
	end
	local templateCount = 0
	for key, value in pairs(assetTemplates) do
		if type(key) == "string" and typeof(value) == "Instance" then
			templateCount += 1
		end
	end

	-- Resolve seabed Y for zone folders (matches habitat builder).
	local floorY = -150
	if Config ~= nil and type(Config.resolveSeafloorY) == "function" then
		local ok, y = pcall(Config.resolveSeafloorY, nil, nil)
		if ok and type(y) == "number" then
			floorY = y
		end
	end
	local meanWater = if Config ~= nil and type(Config.MeanWaterLevel) == "number" then Config.MeanWaterLevel else 0

	local world = Instance.new("Folder")
	world.Name = WORLD_NAME
	world:SetAttribute("UnderwaterWorld", true)
	world:SetAttribute("UnderwaterWorldSeed", worldSeed)
	world:SetAttribute("UnderwaterServerVersion", SERVER_VERSION)
	world:SetAttribute("UnderwaterServerReady", false)
	world:SetAttribute("UnderwaterServerBuildMs", 0)
	world:SetAttribute("UnderwaterBuilderOk", false)
	world:SetAttribute("UnderwaterHabitatBuilt", false)
	world:SetAttribute("UnderwaterPerFishPhysics", false)
	world:SetAttribute("UnderwaterServerRemotes", 0)
	world:SetAttribute("UnderwaterMeanWaterLevel", meanWater)
	world:SetAttribute("UnderwaterFloorY", floorY)
	world:SetAttribute("UnderwaterAssetManifestLoaded", Manifest ~= nil)
	world:SetAttribute("UnderwaterAssetManifestKeys", if Manifest ~= nil and type(Manifest.Keys) == "table" then #Manifest.Keys else 0)
	world:SetAttribute("UnderwaterAssetManifestStatus", if Manifest ~= nil and Manifest.Status ~= nil then tostring(Manifest.Status) else "missing")
	world:SetAttribute("UnderwaterAssetTemplatesFound", templateCount)
	world:SetAttribute("UnderwaterAssetTemplateFolder", if templateFolder ~= nil then templateFolder:GetFullName() else "")
	world.Parent = Workspace

	local zonesFolder = Instance.new("Folder")
	zonesFolder.Name = "Zones"
	zonesFolder.Parent = world

	local zoneIds = {}
	local published = {}
	local totalSpecies = 0
	for i = 1, #zones do
		local info = publishZone(world, zonesFolder, zones[i], i, worldSeed, floorY, Config)
		published[#published + 1] = info
		zoneIds[#zoneIds + 1] = info.id
		totalSpecies += #info.species
	end
	world:SetAttribute("UnderwaterZones", csv(zoneIds))
	world:SetAttribute("UnderwaterZoneCount", #zoneIds)
	world:SetAttribute("UnderwaterSpeciesCount", totalSpecies)
	world:SetAttribute("UnderwaterWorldName", WORLD_NAME)

	-- Build habitats via UnderwaterHabitatBuilder (guarded).
	local habitatOk = false
	local habitatError = nil
	local habitat = nil
	local partCount = 0
	world:SetAttribute("UnderwaterManifestFound", Manifest ~= nil)
	if Builder ~= nil and type(Builder.build) == "function" then
		local ok, result = pcall(Builder.build, Workspace, {
			parent = world,
			name = HABITAT_NAME,
			replace = true,
			seed = worldSeed,
			tier = opts.tier or "desktop",
			floorY = floorY,
			meanWaterLevel = meanWater,
			manifest = Manifest,
			assetTemplates = assetTemplates,
			assetFolder = templateFolder,
		})
		if ok and result ~= nil then
			habitat = result
			habitatOk = true
			partCount = tonumber(habitat:GetAttribute("PartCount")) or 0
			habitat:SetAttribute("UnderwaterWorldSeed", worldSeed)
			habitat:SetAttribute("UnderwaterHabitatOwner", "UnderwaterServer")
			world:SetAttribute("UnderwaterHabitatSource", tostring(habitat:GetAttribute("HabitatSource") or ""))
			world:SetAttribute("UnderwaterAssetReady", tonumber(habitat:GetAttribute("HabitatAssetReadyCount")) or 0)
			world:SetAttribute("UnderwaterAssetMissing", tonumber(habitat:GetAttribute("HabitatAssetMissingCount")) or 0)
			world:SetAttribute("UnderwaterAssetUsed", tonumber(habitat:GetAttribute("HabitatAssetUsedKeys")) or 0)
			world:SetAttribute("UnderwaterAssetLODVariants", tonumber(habitat:GetAttribute("HabitatAssetLODVariants")) or 0)
		else
			habitatError = tostring(result)
			warn("[UnderwaterServer] Habitat build failed: " .. habitatError)
		end
	else
		habitatError = "UnderwaterHabitatBuilder unavailable"
		warn("[UnderwaterServer] " .. habitatError)
	end

	world:SetAttribute("UnderwaterBuilderOk", habitatOk)
	world:SetAttribute("UnderwaterBuilderError", if habitatError ~= nil then tostring(habitatError) else "")
	world:SetAttribute("UnderwaterHabitatBuilt", habitatOk)
	world:SetAttribute("UnderwaterHabitatName", if habitat ~= nil then habitat.Name else "")
	world:SetAttribute("UnderwaterHabitatParts", partCount)
	world:SetAttribute("UnderwaterServerBuildMs", math.floor((os.clock() - t0) * 1000 + 0.5))
	world:SetAttribute("UnderwaterServerReady", true)
	world:SetAttribute("UnderwaterServerTime", Workspace:GetServerTimeNow())

	-- Ambient server state (single folder, tiny attributes).
	local state = Instance.new("Folder")
	state.Name = "ServerState"
	state:SetAttribute("WorldSeed", worldSeed)
	state:SetAttribute("EcologyPhase", 0)
	state:SetAttribute("EcologyClock", 0)
	state:SetAttribute("ZoneCount", #zoneIds)
	state:SetAttribute("SpeciesCount", totalSpecies)
	state:SetAttribute("FishPhysicsServer", false)
	state:SetAttribute("PlayerFishingAuthority", true)
	state.Parent = world

	return world, state, published
end

-- Boot ----------------------------------------------------------------------
task.spawn(function()
	local Config = requireShared("UnderwaterConfig", 15)
	local Builder = requireShared("UnderwaterHabitatBuilder", 5)
	local Manifest = requireShared("UnderwaterAssetManifest", 5)
	if Config == nil then
		warn("[UnderwaterServer] UnderwaterConfig missing; using fallback zone metadata")
	end

	local baselineReady = waitForBaseline()
	if not baselineReady then
		warn("[UnderwaterServer] tunnel/ship baseline not detected within timeout; building anyway")
	end

	-- Deterministic seed per place; stable across sessions/restarts.
	local placeId = tonumber(game.PlaceId) or 0
	local override = Workspace:GetAttribute("UnderwaterWorldSeedOverride")
	local worldSeed = if type(override) == "number" then math.floor(override) else bit32.bxor(BASE_WORLD_SEED, placeId % 1000003)

	local ok, world, state, published = pcall(buildWorld, {
		worldSeed = worldSeed,
		Config = Config,
		Builder = Builder,
		Manifest = Manifest,
	})
	if not ok or world == nil then
		warn("[UnderwaterServer] buildWorld failed: " .. tostring(world))
		return
	end

	-- Ambient loop: bounded 2s tick, no remotes / per-fish work.
	local running = true
	local startTime = Workspace:GetServerTimeNow()
	task.spawn(function()
		while running and world.Parent ~= nil do
			task.wait(AMBIENT_TICK_SECONDS)
			if not running or world.Parent == nil then
				break
			end
			local elapsed = Workspace:GetServerTimeNow() - startTime
			local phase = 0.5 + 0.5 * math.sin(elapsed * 0.12)
			if state ~= nil and state.Parent ~= nil then
				state:SetAttribute("EcologyPhase", phase)
				state:SetAttribute("EcologyClock", elapsed)
			end
			if world.Parent ~= nil then
				world:SetAttribute("UnderwaterServerTime", Workspace:GetServerTimeNow())
				world:SetAttribute("UnderwaterEcologyPhase", phase)
			end
		end
	end)

	local function shutdown()
		running = false
		if world ~= nil and world.Parent ~= nil then
			world:Destroy()
		end
	end
	pcall(function()
		game:BindToClose(shutdown)
	end)
	pcall(function()
		script.Destroying:Connect(shutdown)
	end)

end)
