--!nonstrict
--[[
UnderwaterFaunaDirector - client-side spawner/culler for fish schools.

- Builds deterministic school specs from server-owned zone/species seed data
  (Workspace.UnderwaterWorld attrs / UnderwaterConfig / UnderwaterHabitatBuilder).
- Spatial grid + distance culling with hysteresis (spawn inside NearRadius,
  despawn beyond FarRadius) so schools never pop in/out at the boundary.
- Tier budgets: Desktop vs Mobile cap visible schools and fish; the nearest
  schools win.
- Visuals are pooled pre-imported fish template clones (Model/MeshPart from
  ReplicatedStorage.TempestTideAssets.Underwater via UnderwaterAssetManifest,
  LOD1 preferred on Mobile) with procedural wedge fallback when a template is
  missing, driven analytically from each school's interpolated centre.
- Asset wiring QA attrs published on the world folder (client-local):
  AssetReady_<key> / AssetMissing_<key> plus FaunaTemplatesFound,
  FaunaAssetReady, FaunaAssetMissing, FaunaAssetManifest.
- QA attrs published on the world folder (client-local): FaunaReady,
  FaunaSeed, FaunaTier, FaunaSchoolTotal, FaunaVisibleSchools,
  FaunaVisibleFish, FaunaCulledSchools, FaunaSimTicks, FaunaUpdateMs,
  FaunaPoolSize, FaunaStepHz.

API:
  local director = UnderwaterFaunaDirector.new({...})
  director:start()
  director:update(dt, cameraPosition)     -- called by UnderwaterClient
  director:setDiverPosition(pos) / setTouchDive? no
  director:getState() -> table
  director:stop()
]]

local Workspace = game:GetService("Workspace")
local UserInputService = game:GetService("UserInputService")

local FishSchool = nil
pcall(function()
	FishSchool = require(script.Parent:WaitForChild("UnderwaterFishSchool", 5))
end)
if FishSchool == nil then
	-- Fallback for execution contexts where script.Parent differs.
	local ok, mod = pcall(function()
		return require(script.Parent.UnderwaterFishSchool)
	end)
	if ok then
		FishSchool = mod
	end
end

-- Runtime manifest module (UnderwaterAssetManifest); optional in pure tests.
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

local UnderwaterFaunaDirector = {}
UnderwaterFaunaDirector.__index = UnderwaterFaunaDirector

local DEFAULT_TIERS = {
	Desktop = { maxSchools = 18, maxFish = 240, stepHz = 8 },
	Mobile = { maxSchools = 9, maxFish = 100, stepHz = 8 },
}

local DEFAULT_ZONE_SPECIES = {
	ShallowKelp = { "Herring", "Mackerel" },
	RockyShelf = { "Cod", "Mackerel", "Herring" },
	DeepWreck = { "Ling", "Angler", "Cod" },
	LanternReef = { "ReefFish", "Koi", "LongBass", "LargemouthBass", "Herring", "Mackerel" },
}

local DEFAULT_ZONES = {
	{
		id = "ShallowKelp",
		name = "ShallowKelp",
		center = Vector3.new(120, 0, 140),
		radius = 70,
		depthMin = 15,
		depthMax = 30,
		surfaceY = 0,
		floorY = -150,
		species = { "Herring", "Mackerel" },
	},
	{
		id = "RockyShelf",
		name = "RockyShelf",
		center = Vector3.new(-60, 0, 170),
		radius = 85,
		depthMin = 30,
		depthMax = 60,
		surfaceY = 0,
		floorY = -150,
		species = { "Cod", "Mackerel", "Herring" },
	},
	{
		id = "DeepWreck",
		name = "DeepWreck",
		center = Vector3.new(-170, 0, 60),
		radius = 90,
		depthMin = 60,
		depthMax = 100,
		surfaceY = 0,
		floorY = -150,
		species = { "Ling", "Angler", "Cod" },
	},
	{
		id = "LanternReef",
		name = "LanternReef",
		center = Vector3.new(-100, 0, 150),
		radius = 34,
		depthMin = 3,
		depthMax = 12,
		surfaceY = 0,
		floorY = -8,
		species = { "ReefFish", "Koi", "LongBass", "LargemouthBass", "Herring", "Mackerel" },
	},
}

local GRID_CELL = 64
local CULL_INTERVAL = 0.2
local MAX_DT = 0.1

local function hashString(str)
	local h = 2166136261
	for i = 1, #str do
		h = bit32.bxor(h, string.byte(str, i))
		h = (h * 16777619) % 4294967296
	end
	return h
end

local function toVector3(v, fallback)
	if typeof(v) == "Vector3" then
		return v
	end
	if type(v) == "table" then
		return Vector3.new(tonumber(v.x or v.X) or fallback.X, tonumber(v.y or v.Y) or fallback.Y, tonumber(v.z or v.Z) or fallback.Z)
	end
	return fallback
end

local function cellKey(x, z)
	return math.floor(x / GRID_CELL) .. ":" .. math.floor(z / GRID_CELL)
end

-- Pool of reusable low-poly fish bodies --------------------------------------
local FishPool = {}
FishPool.__index = FishPool

function FishPool.new(root, templates)
	local self = setmetatable({}, FishPool)
	self.Root = root
	self.FreeProcedural = {}
	self.FreeMesh = {}
	self.FreeTemplate = {}
	self.Templates = templates or {}
	self.Total = 0
	self.TemplateClones = 0
	return self
end

function FishPool:_makeProcedural(color)
	local part = Instance.new("Part")
	part.Name = "PooledFish"
	part.Anchored = true
	part.CanCollide = false
	part.CanQuery = false
	part.CanTouch = false
	part.CastShadow = false
	part.Material = Enum.Material.SmoothPlastic
	part.Color = color or Color3.fromRGB(150, 175, 188)
	part.Size = Vector3.new(0.6, 0.7, 1.6)
	part.CFrame = CFrame.new(0, -5000, 0)
	local mesh = Instance.new("SpecialMesh")
	mesh.Name = "FishMesh"
	mesh.MeshType = Enum.MeshType.Wedge
	mesh.Parent = part
	self.Total += 1
	return part
end

function FishPool:_makeMesh(assetId, size, color)
	local part = Instance.new("MeshPart")
	part.Name = "PooledFish"
	part.Anchored = true
	part.CanCollide = false
	part.CanQuery = false
	part.CanTouch = false
	part.CastShadow = false
	part.Material = Enum.Material.SmoothPlastic
	part.Color = color
	part.Size = size
	part.CFrame = CFrame.new(0, -5000, 0)
	local ok = pcall(function()
		part.MeshId = assetId
	end)
	if not ok then
		part:Destroy()
		return nil
	end
	self.Total += 1
	return part
end

function FishPool:acquireProcedural(length, color)
	local list = self.FreeProcedural
	local part = table.remove(list)
	if part == nil then
		part = self:_makeProcedural(color)
	end
	part.Color = color or part.Color
	local mesh = part:FindFirstChild("FishMesh")
	if mesh ~= nil and length ~= nil then
		mesh.Scale = Vector3.new(length / 1.6, length / 1.6, length / 1.6)
	end
	part.Transparency = 0
	return part
end

function FishPool:acquireMesh(key, size, color)
	local bucket = self.FreeMesh[key]
	if bucket == nil then
		bucket = {}
		self.FreeMesh[key] = bucket
	end
	local part = table.remove(bucket)
	if part == nil then
		local assetId = string.sub(key, 6)
		if assetId == "" then
			return nil
		end
		part = self:_makeMesh(assetId, size, color)
		if part == nil then
			return nil
		end
	end
	part.Color = color or part.Color
	if size ~= nil then
		part.Size = size
	end
	part.Transparency = 0
	return part
end

function FishPool:_makeTemplate(templateKey, template, qaKey)
	local ok, clone = pcall(function()
		return template:Clone()
	end)
	if not ok or clone == nil then
		return nil
	end
	local hasPart = false
	local function decorate(inst)
		if inst:IsA("BasePart") then
			hasPart = true
			inst.Anchored = true
			inst.CanCollide = false
			inst.CanQuery = false
			inst.CanTouch = false
			inst.CastShadow = false
			inst.Massless = true
			if inst.SetAttribute ~= nil then
				pcall(function()
					inst:SetAttribute("Decorative", true)
					inst:SetAttribute("TemplateKey", templateKey)
					if qaKey ~= nil then
						inst:SetAttribute("AssetKey", qaKey)
					end
				end)
			end
		end
	end
	if clone:IsA("Model") then
		for _, desc in ipairs(clone:GetDescendants()) do
			decorate(desc)
		end
		pcall(function()
			clone:PivotTo(CFrame.new(0, -5000, 0))
		end)
	elseif clone:IsA("BasePart") then
		decorate(clone)
		clone.CFrame = CFrame.new(0, -5000, 0)
	else
		clone:Destroy()
		return nil
	end
	if not hasPart then
		clone:Destroy()
		return nil
	end
	if clone.SetAttribute ~= nil then
		pcall(function()
			clone:SetAttribute("Decorative", true)
			clone:SetAttribute("TemplateKey", templateKey)
			clone:SetAttribute("PoolBucket", templateKey)
			if qaKey ~= nil then
				clone:SetAttribute("AssetKey", qaKey)
			end
		end)
	end
	self.Total += 1
	self.TemplateClones += 1
	return clone
end

-- Acquire a pooled clone of a pre-imported fish template (Model or MeshPart).
-- No per-frame allocation: clones are created once and reused by bucket key.
function FishPool:acquireTemplate(templateKey, template, qaKey)
	if type(templateKey) ~= "string" or template == nil then
		return nil
	end
	local bucket = self.FreeTemplate[templateKey]
	if bucket == nil then
		bucket = {}
		self.FreeTemplate[templateKey] = bucket
	end
	local inst = table.remove(bucket)
	if inst == nil then
		inst = self:_makeTemplate(templateKey, template, qaKey)
		if inst == nil then
			return nil
		end
	end
	if inst:IsA("BasePart") then
		inst.Transparency = 0
	end
	return inst
end

function FishPool:release(part)
	if part == nil then
		return
	end
	local bucketKey = nil
	if part.SetAttribute ~= nil then
		local ok, value = pcall(function()
			return part:GetAttribute("PoolBucket")
		end)
		if ok and type(value) == "string" then
			bucketKey = value
		end
	end
	if bucketKey ~= nil then
		if part:IsA("Model") then
			pcall(function()
				part:PivotTo(CFrame.new(0, -5000, 0))
			end)
		else
			part.CFrame = CFrame.new(0, -5000, 0)
		end
		part.Parent = self.Root
		local bucket = self.FreeTemplate[bucketKey]
		if bucket == nil then
			bucket = {}
			self.FreeTemplate[bucketKey] = bucket
		end
		bucket[#bucket + 1] = part
		return
	end
	part.CFrame = CFrame.new(0, -5000, 0)
	part.Parent = self.Root
	if part:IsA("MeshPart") then
		local key = "Mesh:" .. tostring(part.MeshId)
		local bucket = self.FreeMesh[key] or {}
		self.FreeMesh[key] = bucket
		bucket[#bucket + 1] = part
	else
		self.FreeProcedural[#self.FreeProcedural + 1] = part
	end
end

function FishPool:destroy()
	for i = 1, #self.FreeProcedural do
		self.FreeProcedural[i]:Destroy()
	end
	for _, list in pairs(self.FreeMesh) do
		for i = 1, #list do
			list[i]:Destroy()
		end
	end
	for _, list in pairs(self.FreeTemplate) do
		for i = 1, #list do
			list[i]:Destroy()
		end
	end
	self.FreeProcedural = {}
	self.FreeMesh = {}
	self.FreeTemplate = {}
	self.Total = 0
end

-- Director ------------------------------------------------------------------

local function normalizeSpeciesList(zone, config)
	local raw = zone.species or zone.Species
	local list = {}
	if type(raw) == "table" then
		if raw[1] ~= nil then
			for i = 1, #raw do
				local v = raw[i]
				if type(v) == "string" then
					list[#list + 1] = { species = v, schools = 1 }
				elseif type(v) == "table" and v.species then
					list[#list + 1] = { species = v.species, schools = v.schools or v.count or 1 }
				end
			end
		else
			for k, v in pairs(raw) do
				if type(k) == "string" then
					local schools = 1
					if type(v) == "number" then
						schools = v
					elseif type(v) == "table" then
						schools = v.schools or v.count or 1
					end
					list[#list + 1] = { species = k, schools = math.clamp(math.floor(schools), 1, 4) }
				end
			end
			table.sort(list, function(a, b)
				return a.species < b.species
			end)
		end
	end
	if #list == 0 then
		local fallback = DEFAULT_ZONE_SPECIES[zone.id or zone.name or ""] or { "Herring" }
		for i = 1, #fallback do
			list[#list + 1] = { species = fallback[i], schools = 1 }
		end
	end
	return list
end

local function resolveZones(options, config, world)
	-- 1. Explicit zones passed by caller / builder.
	if type(options.zones) == "table" and #options.zones > 0 then
		return options.zones
	end
	-- 2. Builder module getter, if present on habitat.
	local habitat = options.habitat
	if type(habitat) == "table" then
		for _, fnName in ipairs({ "getZones", "getZoneList", "getZoneData", "GetZones" }) do
			local fn = habitat[fnName]
			if type(fn) == "function" then
				local ok, result = pcall(fn, world)
				if ok and type(result) == "table" and #result > 0 then
					return result
				end
			end
		end
	end
	-- 3. Config zones (array or map).
	for _, key in ipairs({ "Zones", "zones", "ZoneDefinitions", "ZoneList" }) do
		local z = config[key]
		if type(z) == "table" and next(z) ~= nil then
			if #z > 0 then
				return z
			end
			local arr = {}
			for k, v in pairs(z) do
				if type(v) == "table" then
					v.id = v.id or k
					v.name = v.name or k
					arr[#arr + 1] = v
				end
			end
			if #arr > 0 then
				table.sort(arr, function(a, b)
					return tostring(a.id) < tostring(b.id)
				end)
				return arr
			end
		end
	end
	-- 4. Zone folders under the world folder (attributes published by server).
	if world ~= nil then
		local folder = world:FindFirstChild("Zones") or world:FindFirstChild("ZoneData")
		if folder ~= nil then
			local arr = {}
			for _, child in ipairs(folder:GetChildren()) do
				local depthMin = child:GetAttribute("DepthMin")
				if depthMin ~= nil then
					arr[#arr + 1] = {
						id = child.Name,
						name = child.Name,
						center = child:GetAttribute("Center") or child:GetAttribute("ZoneCenter") or Vector3.zero,
						radius = child:GetAttribute("Radius") or 60,
						depthMin = depthMin,
						depthMax = child:GetAttribute("DepthMax") or (depthMin + 25),
						surfaceY = child:GetAttribute("SurfaceY") or 0,
						floorY = child:GetAttribute("FloorY") or -150,
						seed = child:GetAttribute("UnderwaterZoneSeed") or child:GetAttribute("Seed"),
						species = child:GetAttribute("Species") or nil,
						halfExtents = child:GetAttribute("HalfExtents") or nil,
					}
				end
			end
			if #arr > 0 then
				table.sort(arr, function(a, b)
					return tostring(a.id) < tostring(b.id)
				end)
				return arr
			end
		end
	end
	-- 5. Deterministic fallback layout (documented; used only if builder and
	--    config are absent so the client still degrades gracefully).
	return DEFAULT_ZONES
end

local function normalizeZone(raw, index, config)
	local id = tostring(raw.Id or raw.id or raw.Name or raw.name or ("Zone" .. index))
	local center = toVector3(raw.center or raw.Center or raw.origin or raw.Origin, Vector3.zero)
	local radius = tonumber(raw.Radius or raw.radius) or 65
	local depthMin = tonumber(raw.MinDepth or raw.depthMin or raw.minDepth) or 15
	local depthMax = tonumber(raw.MaxDepth or raw.depthMax or raw.maxDepth) or (depthMin + 30)
	if depthMax ~= depthMax or depthMax >= 10000 then
		-- UnderwaterConfig uses math.huge for the unbounded deep band.
		depthMax = depthMin + 40
	end
	if depthMax < depthMin then
		depthMin, depthMax = depthMax, depthMin
	end
	local surfaceY = tonumber(raw.surfaceY or raw.SurfaceY or raw.waterY or raw.WaterY) or 0
	local floorY = tonumber(raw.floorY or raw.FloorY or raw.seabedY or raw.SeabedY) or (surfaceY - depthMax - 4)
	local half = toVector3(raw.halfExtents or raw.HalfExtents, Vector3.new(radius, math.max(4, (depthMax - depthMin) * 0.5 + 3), radius))
	local seed = tonumber(raw.seed or raw.Seed or raw.zoneSeed or raw.ZoneSeed or raw.PlacementSeed)
	local species = raw.Species or raw.species or raw.speciesList or raw.SpeciesList
	-- Config zone map override for species list when zone data is sparse.
	local configSpecies = nil
	if config ~= nil then
		local zonesCfg = config.ZoneSpecies or config.zoneSpecies
		if type(zonesCfg) == "table" then
			configSpecies = zonesCfg[id]
		end
	end
	if species == nil then
		species = configSpecies or DEFAULT_ZONE_SPECIES[id] or { "Herring" }
	end
	-- Merge center Y into surface/floor semantics: center.Y is the water line.
	return {
		id = id,
		name = raw.name or raw.Name or id,
		center = Vector3.new(center.X, surfaceY, center.Z),
		radius = radius,
		depthMin = depthMin,
		depthMax = depthMax,
		surfaceY = surfaceY,
		floorY = floorY,
		halfExtents = half,
		seed = seed,
		species = species,
		schoolSize = raw.schoolSize or raw.SchoolSize,
		stepHz = raw.stepHz or raw.StepHz,
		fleeRadius = raw.fleeRadius or raw.FleeRadius,
	}
end

local function resolveTierBudgets(config, tier)
	local budgets = DEFAULT_TIERS
	local override = nil
	if config ~= nil then
		override = config.TierBudgets or config.tierBudgets or config.Budgets or config.budgets
	end
	local base = budgets[tier] or budgets.Desktop
	if type(override) == "table" then
		local o = override[tier] or override[string.lower(tier)] or override[tier == "Mobile" and "mobile" or "desktop"]
		if type(o) == "table" then
			-- UnderwaterConfig.Budgets[tier] = {Rock,Coral,Kelp,Fish}; treat
			-- the total Fish budget as the visible-fish ceiling.
			local fishCap = tonumber(o.maxFish or o.MaxFish or o.fish or o.Fish)
			local schoolCap = tonumber(o.maxSchools or o.MaxSchools or o.schools or o.Schools)
			if fishCap ~= nil then
				fishCap = math.max(8, math.floor(fishCap))
			end
			if schoolCap ~= nil then
				schoolCap = math.max(2, math.floor(schoolCap))
			end
			return {
				maxSchools = schoolCap or base.maxSchools,
				maxFish = fishCap or base.maxFish,
				stepHz = tonumber(o.stepHz or o.StepHz) or base.stepHz,
			}
		end
	end
	return { maxSchools = base.maxSchools, maxFish = base.maxFish, stepHz = base.stepHz }
end

local function countTemplateInstances(map)
	local n = 0
	if type(map) == "table" then
		for key, value in pairs(map) do
			if type(key) == "string" and typeof(value) == "Instance" then
				n += 1
			end
		end
	end
	return n
end

function UnderwaterFaunaDirector.new(options)
	options = options or {}
	if FishSchool == nil then
		return nil
	end
	local self = setmetatable({}, UnderwaterFaunaDirector)
	self.Options = options
	self.World = options.world or Workspace:FindFirstChild("UnderwaterWorld")
	self.Config = options.config or {}
	self.Habitat = options.habitat
	self.Manifest = options.manifest or UnderwaterAssetManifest
	self.Root = options.parent
	self.Running = false
	self.Active = true
	self.Time = 0
	self.UpdateMs = 0
	self.VisibleSchools = {}
	self.Schools = {}
	self.Grid = {}
	self.DiverPosition = nil
	self.DiverProvider = options.diverProvider
	self.CullingAccumulator = 0
	self.AttrAccumulator = 0
	self.SimTicks = 0
	self.AssetQa = {}
	self.AssetReadyCount = 0
	self.AssetMissingCount = 0

	-- Resolve pre-imported fish templates (ReplicatedStorage.TempestTideAssets.
	-- Underwater) once at construction; missing templates -> procedural fallback.
	if UnderwaterAssetManifest ~= nil and type(UnderwaterAssetManifest.resolveTemplates) == "function" then
		local templates = UnderwaterAssetManifest.resolveTemplates({
			assetTemplates = options.assetTemplates or options.templates,
			assetFolder = options.assetFolder or options.assetsFolder,
		})
		self.Templates = templates
	else
		local templates = {}
		local explicit = options.assetTemplates or options.templates
		if type(explicit) == "table" then
			for key, value in pairs(explicit) do
				if type(key) == "string" and typeof(value) == "Instance" then
					templates[key] = value
				end
			end
		end
		self.Templates = templates
	end
	self.TemplateCount = countTemplateInstances(self.Templates)

	-- Tier: explicit option wins, otherwise touch-only devices are Mobile.
	local tier = options.tier
	if tier == nil then
		local mobile = UserInputService.TouchEnabled and not UserInputService.KeyboardEnabled
		tier = if mobile then "Mobile" else "Desktop"
	end
	self.Tier = if tier == "Mobile" or tier == "mobile" then "Mobile" else "Desktop"
	self.Budget = resolveTierBudgets(self.Config, self.Tier)

	local seed = options.seed
	if seed == nil and self.World ~= nil then
		seed = self.World:GetAttribute("UnderwaterWorldSeed") or self.World:GetAttribute("UnderwaterSeed")
	end
	if seed == nil then
		local cfgSeed = self.Config.WorldSeed or self.Config.Seed
		seed = if type(cfgSeed) == "number" then cfgSeed else 20261223
	end
	self.Seed = math.floor(tonumber(seed) or 20261223)

	-- Build deterministic school specs.
	local rawZones = resolveZones(options, self.Config, self.World)
	local seen = {}
	for zi = 1, #rawZones do
		local zone = normalizeZone(rawZones[zi], zi, self.Config)
		-- Prefer the server-published zone seed so every client spawns the same
		-- schools; fall back to a deterministic hash of world seed + zone id.
		if self.World ~= nil then
			local publishedSeed = self.World:GetAttribute("UnderwaterZoneSeed_" .. zone.id)
			if type(publishedSeed) == "number" and publishedSeed == publishedSeed then
				zone.seed = math.floor(publishedSeed)
			end
		end
		local zoneSeed = zone.seed or FishSchool.hashU32(self.Seed, hashString(zone.id), zi)
		zone.seed = zoneSeed
		zone.surfaceY = zone.surfaceY or 0
		zone.floorY = zone.floorY or (zone.surfaceY - zone.depthMax - 4)
		local speciesList = normalizeSpeciesList(zone, self.Config)
		for si = 1, #speciesList do
			local entry = speciesList[si]
			local resolved = FishSchool.resolveSpecies(entry.species)
			if resolved ~= nil then
				local schoolCount = math.clamp(math.floor(entry.schools or 1), 1, 3)
				for k = 1, schoolCount do
					local spec = FishSchool.makeSpec(zone, resolved, (zi * 17 + si * 5 + k), zoneSeed)
					spec.stepHz = zone.stepHz or self.Budget.stepHz
					spec.id = string.format("%s_%s_%d_%d", zone.id, resolved, si, k)
					if self.Tier == "Mobile" then
						spec.count = math.max(2, math.ceil((spec.count or 8) * 0.5))
					end
					if not seen[spec.id] then
						seen[spec.id] = true
						local school = FishSchool.new(spec)
						school.Zone = zone
						school.Distance = math.huge
						school.DistSq = math.huge
						school.Folder = nil
						school.VisualState = "None"
						self.Schools[#self.Schools + 1] = school
					end
				end
			end
		end
	end

	self.NearRadius = tonumber(options.nearRadius or options.spawnDistance) or 190
	self.FarRadius = tonumber(options.farRadius or options.despawnDistance) or 265
	if self.FarRadius < self.NearRadius + 20 then
		self.FarRadius = self.NearRadius + 20
	end

	self.State = {
		Ready = false,
		Seed = self.Seed,
		Tier = self.Tier,
		SchoolTotal = #self.Schools,
		VisibleSchools = 0,
		VisibleFish = 0,
		CulledSchools = #self.Schools,
		SimTicks = 0,
		Pooled = 0,
		TemplatesFound = self.TemplateCount,
		AssetsReady = 0,
		AssetsMissing = 0,
	}
	return self
end

function UnderwaterFaunaDirector:_ensureRoot()
	if self.Root ~= nil and self.Root.Parent ~= nil then
		return self.Root
	end
	local existing = Workspace:FindFirstChild("UnderwaterFauna")
	if existing == nil then
		existing = Instance.new("Folder")
		existing.Name = "UnderwaterFauna"
		existing.Parent = Workspace
	end
	self.Root = existing
	return existing
end

function UnderwaterFaunaDirector:_rebuildGrid()
	local grid = {}
	for i = 1, #self.Schools do
		local school = self.Schools[i]
		local c = school.Pos
		local key = cellKey(c.X, c.Z)
		local list = grid[key]
		if list == nil then
			list = {}
			grid[key] = list
		end
		list[#list + 1] = school
	end
	self.Grid = grid
end

function UnderwaterFaunaDirector:_neighborsFor(school)
	local c = school.Pos
	local cx = math.floor(c.X / GRID_CELL)
	local cz = math.floor(c.Z / GRID_CELL)
	local out = {}
	for dx = -1, 1 do
		for dz = -1, 1 do
			local list = self.Grid[(cx + dx) .. ":" .. (cz + dz)]
			if list ~= nil then
				for i = 1, #list do
					local other = list[i]
					if other ~= school then
						out[#out + 1] = other
						if #out >= 4 then
							return out
						end
					end
				end
			end
		end
	end
	return out
end

-- Asset wiring QA: AssetReady_<key> / AssetMissing_<key> on the world folder.
-- Only writes when a key's state changes (never per-frame, no allocations).
function UnderwaterFaunaDirector:_publishAssetStatus(key, ready)
	if type(key) ~= "string" or key == "" then
		return
	end
	ready = ready == true
	local previous = self.AssetQa[key]
	if previous == ready then
		return
	end
	self.AssetQa[key] = ready
	if previous == nil then
		if ready then
			self.AssetReadyCount += 1
		else
			self.AssetMissingCount += 1
		end
	elseif ready then
		self.AssetReadyCount += 1
		self.AssetMissingCount -= 1
	else
		self.AssetReadyCount -= 1
		self.AssetMissingCount += 1
	end
	self.State.AssetsReady = self.AssetReadyCount
	self.State.AssetsMissing = self.AssetMissingCount
	if self.World ~= nil and self.World.Parent ~= nil then
		self.World:SetAttribute("AssetReady_" .. key, ready)
		self.World:SetAttribute("AssetMissing_" .. key, not ready)
	end
end

function UnderwaterFaunaDirector:_flushAssetAttrs()
	if self.World == nil or self.World.Parent == nil then
		return
	end
	for key, ready in pairs(self.AssetQa) do
		self.World:SetAttribute("AssetReady_" .. key, ready)
		self.World:SetAttribute("AssetMissing_" .. key, not ready)
	end
end

-- Seed QA for every species used by the deterministic school specs so missing
-- templates are visible before a school first enters view distance.
function UnderwaterFaunaDirector:_seedAssetQa()
	if FishSchool == nil then
		return
	end
	local preferredLod = if self.Tier == "Mobile" then 1 else 0
	local seen = {}
	for i = 1, #self.Schools do
		local school = self.Schools[i]
		local sp = school.Species
		if type(sp) == "table" then
			local keys = sp.modelKeys or if sp.modelKey ~= nil then { sp.modelKey } else nil
			if type(keys) == "table" and #keys > 0 then
				local first = keys[1]
				local canonical = first
				if UnderwaterAssetManifest ~= nil and type(UnderwaterAssetManifest.resolveKey) == "function" then
					canonical = UnderwaterAssetManifest.resolveKey(first) or first
					canonical = UnderwaterAssetManifest.resolveLogicalKey(canonical) or canonical
				end
				if not seen[canonical] then
					seen[canonical] = true
					local templateKey, template = FishSchool.pickSpeciesTemplate(self.Templates, sp, preferredLod)
					local ready = templateKey ~= nil and template ~= nil
					if not ready and self.Manifest ~= nil then
						local assets = self.Manifest.Assets or self.Manifest.assets
						if type(assets) == "table" then
							local entry = assets[canonical]
							if entry == nil and #keys > 0 then
								entry = assets[keys[1]]
							end
							if entry ~= nil and FishSchool.meshIdFromEntry(entry) ~= nil then
								ready = true
							end
						end
					end
					self:_publishAssetStatus(canonical, ready)
				end
			end
		end
	end
end

function UnderwaterFaunaDirector:_showSchool(school)
	if school.VisualState == "Visible" and school.Visual ~= nil then
		return
	end
	local root = self:_ensureRoot()
	local folder = school.Folder
	if folder == nil or folder.Parent == nil then
		folder = Instance.new("Folder")
		folder.Name = "School_" .. school.Id
		folder.Parent = root
		school.Folder = folder
	end
	school.Visible = true
	school.VisualState = "Visible"
	local visual = school:buildVisual(folder, self.Manifest, self.Pool, self.Templates, {
		tier = self.Tier,
		preferLod = if self.Tier == "Mobile" then 1 else 0,
	})
	if visual ~= nil and type(visual.assetKey) == "string" then
		self:_publishAssetStatus(visual.assetKey, visual.assetReady == true)
	end
end

function UnderwaterFaunaDirector:_hideSchool(school)
	if not school.Visible and school.VisualState ~= "Visible" then
		return
	end
	local visual = school.Visual
	if visual ~= nil then
		for i = 1, #visual.parts do
			local part = visual.parts[i]
			if part ~= nil then
				if self.Pool ~= nil then
					self.Pool:release(part)
				else
					part:Destroy()
				end
			end
		end
		school.Visual = nil
	end
	if school.Folder ~= nil then
		school.Folder:Destroy()
		school.Folder = nil
	end
	school.Visible = false
	school.VisualState = "Hidden"
end

function UnderwaterFaunaDirector:_cull(cameraPos)
	local nearSq = self.NearRadius * self.NearRadius
	local farSq = self.FarRadius * self.FarRadius
	local candidates = {}
	for i = 1, #self.Schools do
		local school = self.Schools[i]
		local center = school:getCenter()
		local d = center - cameraPos
		local dsq = d.X * d.X + d.Y * d.Y + d.Z * d.Z
		school.DistSq = dsq
		-- Hysteresis: currently visible schools despawn at FarRadius, hidden
		-- schools only appear when they come within NearRadius.
		local shouldBeVisible = if school.Visible then dsq <= farSq else dsq <= nearSq
		school.WantVisible = shouldBeVisible
		if shouldBeVisible then
			candidates[#candidates + 1] = school
		end
	end
	table.sort(candidates, function(a, b)
		return a.DistSq < b.DistSq
	end)
	local maxSchools = self.Budget.maxSchools
	local maxFish = self.Budget.maxFish
	local chosen = {}
	local chosenSet = {}
	local fish = 0
	local schools = 0
	for i = 1, #candidates do
		local school = candidates[i]
		if schools >= maxSchools or fish >= maxFish then
			break
		end
		local fits = not (fish + school.Count > maxFish and schools > 0)
		if fits then
			chosen[#chosen + 1] = school
			chosenSet[school] = true
			fish += school.Count
			schools += 1
		end
	end
	-- Hide schools that fell out of the budget or range.
	for i = 1, #self.Schools do
		local school = self.Schools[i]
		if school.Visible and not chosenSet[school] then
			self:_hideSchool(school)
		end
	end
	-- Show newly chosen schools.
	for i = 1, #chosen do
		local school = chosen[i]
		school.Visible = true
		if school.VisualState ~= "Visible" then
			self:_showSchool(school)
		end
	end
	self.VisibleSchools = chosen
	self.State.VisibleSchools = schools
	self.State.VisibleFish = fish
	self.State.CulledSchools = #self.Schools - schools
	self.State.Pooled = self.Pool and self.Pool.Total or 0
end

function UnderwaterFaunaDirector:_publishAttrs(force)
	if self.World == nil or self.World.Parent == nil then
		return
	end
	local s = self.State
	self.World:SetAttribute("FaunaActive", self.Active == true)
	self.World:SetAttribute("FaunaReady", s.Ready)
	self.World:SetAttribute("FaunaSeed", self.Seed)
	self.World:SetAttribute("FaunaTier", self.Tier)
	self.World:SetAttribute("FaunaSchoolTotal", s.SchoolTotal)
	self.World:SetAttribute("FaunaVisibleSchools", s.VisibleSchools)
	self.World:SetAttribute("FaunaVisibleFish", s.VisibleFish)
	self.World:SetAttribute("FaunaCulledSchools", s.CulledSchools)
	self.World:SetAttribute("FaunaSimTicks", s.SimTicks)
	self.World:SetAttribute("FaunaUpdateMs", self.UpdateMs)
	self.World:SetAttribute("FaunaPoolSize", s.Pooled)
	self.World:SetAttribute("FaunaStepHz", self.Budget.stepHz)
	self.World:SetAttribute("FaunaNearRadius", self.NearRadius)
	self.World:SetAttribute("FaunaFarRadius", self.FarRadius)
	self.World:SetAttribute("FaunaMaxSchools", self.Budget.maxSchools)
	self.World:SetAttribute("FaunaMaxFish", self.Budget.maxFish)
	self.World:SetAttribute("FaunaTemplatesFound", self.TemplateCount)
	self.World:SetAttribute("FaunaAssetReady", self.AssetReadyCount)
	self.World:SetAttribute("FaunaAssetMissing", self.AssetMissingCount)
	self.World:SetAttribute("FaunaAssetManifest", self.Manifest ~= nil)
end

function UnderwaterFaunaDirector:setDiverPosition(pos)
	self.DiverPosition = pos
end

-- Enable/disable client visuals (menu, cave, surface). Hiding releases pooled
-- parts immediately; re-enabling culls again on the next update.
function UnderwaterFaunaDirector:setActive(active)
	active = active ~= false
	if self.Active == active then
		return
	end
	self.Active = active
	if not active then
		for i = 1, #self.Schools do
			local school = self.Schools[i]
			if school.Visible or school.Visual ~= nil then
				self:_hideSchool(school)
			end
		end
		self.VisibleSchools = {}
		self.State.VisibleSchools = 0
		self.State.VisibleFish = 0
		self.State.CulledSchools = #self.Schools
		self._publishAttrs(true)
	else
		self._forceCull = true
		local cam = Workspace.CurrentCamera
		local camPos = if cam ~= nil then cam.CFrame.Position else Vector3.zero
		if self.Pool ~= nil then
			self:_rebuildGrid()
			self:_cull(camPos)
		end
		self:_publishAttrs(true)
	end
end

function UnderwaterFaunaDirector:isActive()
	return self.Active == true
end

function UnderwaterFaunaDirector:start()
	if self.Running then
		return true
	end
	-- Verify FishSchool module made it through.
	if #self.Schools == 0 and FishSchool ~= nil then
		-- Nothing to spawn (no zones); still publish QA.
	end
	local ok, err = pcall(function()
		local root = self:_ensureRoot()
		local poolFolder = root:FindFirstChild("FishPool")
		if poolFolder == nil then
			poolFolder = Instance.new("Folder")
			poolFolder.Name = "FishPool"
			poolFolder.Parent = root
		end
		self.Pool = FishPool.new(poolFolder, self.Templates)
	end)
	if not ok then
		warn("[UnderwaterFaunaDirector] pool init failed: " .. tostring(err))
		return false
	end
	self.Running = true
	self.Active = true
	self.State.Ready = true
	self.State.Pooled = self.Pool.Total
	self:_rebuildGrid()
	self:_seedAssetQa()
	self:_flushAssetAttrs()
	local cam = Workspace.CurrentCamera
	local camPos = if cam ~= nil then cam.CFrame.Position else Vector3.zero
	self:_cull(camPos)
	self:_publishAttrs(true)
	return true
end

function UnderwaterFaunaDirector:update(dt, cameraPosition)
	if not self.Running or not self.Active then
		return
	end
	if type(dt) ~= "number" or dt ~= dt or dt <= 0 then
		return
	end
	local stepDt = math.min(dt, MAX_DT)
	local t0 = os.clock()
	self.Time += stepDt

	local camPos = cameraPosition
	if camPos == nil then
		local cam = Workspace.CurrentCamera
		camPos = if cam ~= nil then cam.CFrame.Position else Vector3.zero
	end

	local diverPos = self.DiverPosition
	if self.DiverProvider ~= nil then
		local ok, p = pcall(self.DiverProvider)
		if ok and typeof(p) == "Vector3" then
			diverPos = p
		end
	end

	-- Cull at ~5 Hz (spatial grid + hysteresis + tier budget).
	self.CullingAccumulator += stepDt
	if self.CullingAccumulator >= CULL_INTERVAL then
		self.CullingAccumulator = 0
		self:_rebuildGrid()
		self:_cull(camPos)
	end

	-- Simulate only visible schools; interpolation happens every frame.
	local visible = self.VisibleSchools
	for i = 1, #visible do
		local school = visible[i]
		local neighbors = self:_neighborsFor(school)
		local ticked = school:update(stepDt, diverPos, neighbors)
		if ticked then
			self.SimTicks += 1
		end
		school:updateVisual(self.Time)
	end

	self.UpdateMs = (os.clock() - t0) * 1000
	self.State.SimTicks = self.SimTicks
	self.AttrAccumulator += stepDt
	if self.AttrAccumulator >= 0.2 then
		self.AttrAccumulator = 0
		self:_publishAttrs(false)
	end
end

function UnderwaterFaunaDirector:setTier(tier)
	local normalized = if tier == "Mobile" or tier == "mobile" then "Mobile" else "Desktop"
	if normalized == self.Tier then
		return
	end
	self.Tier = normalized
	self.Budget = resolveTierBudgets(self.Config, self.Tier)
	for i = 1, #self.Schools do
		self.Schools[i].StepHz = self.Budget.stepHz
		self.Schools[i].StepDt = 1 / self.Budget.stepHz
	end
	-- Rebuild visible visuals so LOD preference (desktop base / mobile LOD1)
	-- matches the new tier; pooled clones are reused on the next cull.
	for i = 1, #self.Schools do
		local school = self.Schools[i]
		if school.Visible or school.Visual ~= nil then
			self:_hideSchool(school)
		end
	end
	self.VisibleSchools = {}
	self.State.VisibleSchools = 0
	self.State.VisibleFish = 0
	self.State.CulledSchools = #self.Schools
	self._forceCull = true
	self.CullingAccumulator = CULL_INTERVAL
	self.State.Tier = self.Tier
	self:_publishAttrs(true)
end

function UnderwaterFaunaDirector:getState()
	return self.State
end

function UnderwaterFaunaDirector:stop()
	if not self.Running and not self.State.Ready then
		return
	end
	self.Running = false
	for i = 1, #self.Schools do
		local school = self.Schools[i]
		if school.Visible or school.Visual ~= nil then
			self:_hideSchool(school)
		end
		if school.Folder ~= nil then
			school.Folder:Destroy()
			school.Folder = nil
		end
	end
	self.VisibleSchools = {}
	if self.Pool ~= nil then
		self.Pool:destroy()
		self.Pool = nil
	end
	local root = self.Root
	if root ~= nil and root.Parent ~= nil and root.Name == "UnderwaterFauna" then
		root:Destroy()
	end
	self.Root = nil
	self.State.Ready = false
	self.State.VisibleSchools = 0
	self.State.VisibleFish = 0
	if self.World ~= nil and self.World.Parent ~= nil then
		self.World:SetAttribute("FaunaReady", false)
		self.World:SetAttribute("FaunaVisibleSchools", 0)
		self.World:SetAttribute("FaunaVisibleFish", 0)
	end
end

function UnderwaterFaunaDirector:destroy()
	self:stop()
end

return UnderwaterFaunaDirector
