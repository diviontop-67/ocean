--!strict
--[[
GreyboxWorld - builds runtime greybox landmarks / interaction markers for the
launch loop: Starting Tunnel refit point + return zone, Broken Fleet wreck field
with salvage nodes, Lantern House lighthouse rock, and tagged navigation/POI
markers. Gameplay code depends on stable tags/attributes, not decor meshes.
]]

local Workspace = game:GetService("Workspace")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local CollectionService = game:GetService("CollectionService")

local GreyboxWorld = {}

local function collectBaseParts(root: Instance): { BasePart }
	local parts: { BasePart } = {}
	if root:IsA("BasePart") then
		table.insert(parts, root :: BasePart)
	end
	for _, d in ipairs(root:GetDescendants()) do
		if d:IsA("BasePart") then
			table.insert(parts, d :: BasePart)
		end
	end
	return parts
end

local function isUsableTemplate(template: Instance?, catalog: any): boolean
	if template == nil then
		return false
	end
	if catalog ~= nil and type(catalog.validateTemplate) == "function" then
		local ok, validation = pcall(catalog.validateTemplate, template)
		if ok and type(validation) == "table" then
			return validation.ok == true and (tonumber(validation.partCount) or 0) > 0
		end
	end
	return #collectBaseParts(template) > 0
end

-- Clone normalisation: every BasePart becomes a non-colliding, non-queryable
-- anchored decoration; embedded scripts are removed and duplicate lights are
-- disabled so GreyboxWorld owns the single landmark beacon.
local function sanitizeClone(clone: Instance, catalog: any): number
	local function sanitizePart(part: BasePart)
		part.Anchored = true
		part.CanCollide = false
		part.CanTouch = false
		part.CanQuery = false
		part.Massless = true
		part.CastShadow = false
	end
	if clone:IsA("BasePart") then
		sanitizePart(clone :: BasePart)
	end
	for _, d in ipairs(clone:GetDescendants()) do
		if d:IsA("BasePart") then
			sanitizePart(d :: BasePart)
		elseif d:IsA("Script") or d:IsA("LocalScript") or d:IsA("ModuleScript") then
			pcall(function()
				d:Destroy()
			end)
		elseif d:IsA("PointLight") or d:IsA("SpotLight") or d:IsA("SurfaceLight") then
			pcall(function()
				(d :: any).Enabled = false
			end)
		end
	end
	if catalog ~= nil and type(catalog.applyDecorativeFlags) == "function" then
		pcall(catalog.applyDecorativeFlags, clone)
	end
	if clone:IsA("Model") then
		local model = clone :: Model
		pcall(function()
			if model.PrimaryPart == nil then
				model.PrimaryPart = model:FindFirstChildWhichIsA("BasePart", true)
			end
		end)
	end
	return #collectBaseParts(clone)
end

local function tagBoundVisual(clone: Instance, assetKey: string, source: string, assetReady: boolean, visualSource: string)
	pcall(function()
		clone:SetAttribute("Decorative", true)
		clone:SetAttribute("AssetKey", assetKey)
		clone:SetAttribute("Source", source)
		clone:SetAttribute("AssetReady", assetReady)
		clone:SetAttribute("VisualSource", visualSource)
	end)
end

local function tagFallbackVisual(part: Instance, assetKey: string, source: string)
	pcall(function()
		part:SetAttribute("AssetKey", assetKey)
		part:SetAttribute("Source", source)
		part:SetAttribute("AssetReady", false)
		part:SetAttribute("VisualSource", "GreyboxFallback")
	end)
end

local function scaleClone(clone: Instance, scale: number): boolean
	if type(scale) ~= "number" or scale ~= scale or scale <= 0 then
		return false
	end
	if scale == 1 then
		return true
	end
	if clone:IsA("Model") then
		local ok = pcall(function()
			(clone :: any):ScaleTo(scale)
		end)
		return ok
	elseif clone:IsA("BasePart") then
		local part = clone :: BasePart
		local ok = pcall(function()
			part.Size = part.Size * scale
		end)
		return ok
	end
	return false
end

local function computeBounds(root: Instance): (CFrame?, Vector3?)
	if root:IsA("Model") then
		local ok, cf, size = pcall(function()
			return (root :: Model):GetBoundingBox()
		end)
		if ok and typeof(cf) == "CFrame" and typeof(size) == "Vector3" then
			local s = size :: Vector3
			if s.X > 0 and s.Y > 0 and s.Z > 0 then
				return cf :: CFrame, s
			end
		end
	elseif root:IsA("BasePart") then
		local part = root :: BasePart
		if part.Size.X > 0 and part.Size.Y > 0 and part.Size.Z > 0 then
			return part.CFrame, part.Size
		end
	end
	local parts = collectBaseParts(root)
	if #parts == 0 then
		return nil, nil
	end
	local lo = Vector3.new(math.huge, math.huge, math.huge)
	local hi = Vector3.new(-math.huge, -math.huge, -math.huge)
	for _, part in ipairs(parts) do
		local cf = part.CFrame
		local half = part.Size * 0.5
		for _, sx in ipairs({ -1, 1 }) do
			for _, sy in ipairs({ -1, 1 }) do
				for _, sz in ipairs({ -1, 1 }) do
					local p = cf:PointToWorldSpace(Vector3.new(half.X * sx, half.Y * sy, half.Z * sz))
					lo = Vector3.new(math.min(lo.X, p.X), math.min(lo.Y, p.Y), math.min(lo.Z, p.Z))
					hi = Vector3.new(math.max(hi.X, p.X), math.max(hi.Y, p.Y), math.max(hi.Z, p.Z))
				end
			end
		end
	end
	local size = hi - lo
	if size.X <= 0 or size.Y <= 0 or size.Z <= 0 then
		return nil, nil
	end
	return CFrame.new((lo + hi) * 0.5), size
end

local function applyCloneCFrame(clone: Instance, targetCF: CFrame): boolean
	if clone:IsA("BasePart") then
		local ok = pcall(function()
			(clone :: BasePart).CFrame = targetCF
		end)
		return ok
	end
	local model: Model? = if clone:IsA("Model") then (clone :: Model) else nil
	if model ~= nil then
		local ok = pcall(function()
			model:PivotTo(targetCF)
		end)
		if ok then
			return true
		end
	end
	local parts = collectBaseParts(clone)
	if #parts == 0 then
		return false
	end
	local reference = if model ~= nil and model.PrimaryPart ~= nil then model.PrimaryPart else parts[1]
	local delta = targetCF * reference.CFrame:Inverse()
	for _, part in ipairs(parts) do
		pcall(function()
			part.CFrame = delta * part.CFrame
		end)
	end
	return true
end

-- Places the instance so its bounding-box bottom-centre sits at targetPos,
-- applying yaw around Y. Returns whether placement succeeded and the world
-- position of the bounding-box top-centre (used for the lighthouse beacon).
local function placeBottomCenter(clone: Instance, targetPos: Vector3, yawRad: number): (boolean, Vector3)
	local bcf, bsize = computeBounds(clone)
	if bcf == nil or bsize == nil then
		local ok = applyCloneCFrame(clone, CFrame.new(targetPos) * CFrame.Angles(0, yawRad, 0))
		return ok, targetPos + Vector3.new(0, 1, 0)
	end
	local cf = bcf :: CFrame
	local size = bsize :: Vector3
	local desiredBBox = CFrame.new(targetPos) * CFrame.Angles(0, yawRad, 0) * CFrame.new(0, size.Y * 0.5, 0)
	local delta = desiredBBox * cf:Inverse()
	local currentPivot = CFrame.new(cf.Position)
	if clone:IsA("Model") then
		local okPivot, pivot = pcall(function()
			return (clone :: Model):GetPivot()
		end)
		if okPivot and typeof(pivot) == "CFrame" then
			currentPivot = pivot :: CFrame
		end
	elseif clone:IsA("BasePart") then
		currentPivot = (clone :: BasePart).CFrame
	end
	local ok = applyCloneCFrame(clone, delta * currentPivot)
	return ok, Vector3.new(targetPos.X, targetPos.Y + size.Y, targetPos.Z)
end

local function resolveCatalog(ctx: any): any
	local util = ctx and ctx.ServiceUtil
	if util ~= nil and type(util.requireShared) == "function" then
		local ok, res = pcall(util.requireShared, "EnvironmentAssetCatalog")
		if ok and type(res) == "table" then
			return res
		end
	end
	local ok, res = pcall(function()
		local folder = ReplicatedStorage:FindFirstChild("GameplayShared")
		if folder == nil then
			return nil
		end
		local mod = folder:FindFirstChild("EnvironmentAssetCatalog")
		if mod == nil or not mod:IsA("ModuleScript") then
			return nil
		end
		local loader: any = require
		return loader(mod)
	end)
	if ok and type(res) == "table" then
		return res
	end
	local okOcean, resOcean = pcall(function()
		local folder = ReplicatedStorage:FindFirstChild("OceanShared")
		if folder == nil then
			return nil
		end
		local mod = folder:FindFirstChild("EnvironmentAssetCatalog")
		if mod == nil or not mod:IsA("ModuleScript") then
			return nil
		end
		local loader: any = require
		return loader(mod)
	end)
	if okOcean and type(resOcean) == "table" then
		return resOcean
	end
	return nil
end

local function setDebugAttribute(ctx: any, name: string, value: any)
	local util = ctx and ctx.ServiceUtil
	if util ~= nil and type(util.setDebugAttribute) == "function" then
		local ok = pcall(util.setDebugAttribute, name, value)
		if ok then
			return
		end
	end
	pcall(function()
		local dbgInstance = Workspace:FindFirstChild("PoolDebug")
		local dbgFolder: Folder
		if dbgInstance ~= nil and dbgInstance:IsA("Folder") then
			dbgFolder = dbgInstance
		else
			local created = Instance.new("Folder")
			created.Name = "PoolDebug"
			created.Parent = Workspace
			dbgFolder = created
		end
		dbgFolder:SetAttribute(name, value)
	end)
end

local function makeMarker(parent: Instance, name: string, position: Vector3, size: Vector3?, tags: { string }, attrs: { [string]: any }): Part
	local part = Instance.new("Part")
	part.Name = name
	part.Anchored = true
	part.CanCollide = false
	part.CanTouch = false
	part.CanQuery = false
	part.CastShadow = false
	part.Transparency = 1
	part.Size = size or Vector3.new(2, 2, 2)
	part.CFrame = CFrame.new(position)
	part.Parent = parent
	for _, tag in ipairs(tags or {}) do
		CollectionService:AddTag(part, tag)
	end
	for k, v in pairs(attrs or {}) do
		part:SetAttribute(k, v)
	end
	return part
end

local function makeVisualPart(parent: Instance, name: string, size: Vector3, cf: CFrame, color: Color3, material: Enum.Material, shape: Enum.PartType?): Part
	local part = Instance.new("Part")
	part.Name = name
	part.Anchored = true
	part.CanCollide = false
	part.CanTouch = false
	part.CanQuery = false
	part.CastShadow = false
	part.Size = size
	part.CFrame = cf
	part.Color = color
	part.Material = material
	if shape ~= nil then
		part.Shape = shape
	end
	part.Parent = parent
	return part
end

function GreyboxWorld.Build(ctx: any): Folder
	local existing = Workspace:FindFirstChild("TT_Greybox")
	if existing ~= nil then
		existing:Destroy()
	end
	local root = Instance.new("Folder")
	root.Name = "TT_Greybox"
	root.Parent = Workspace

	local poiCatalog = ctx.POICatalog
	local gameConfig = ctx.GameConfig
	local catalog = resolveCatalog(ctx)
	local templateCount = 0
	local fallbackCount = 0

	-- POI + navigation markers --------------------------------------------------
	local markersFolder = Instance.new("Folder")
	markersFolder.Name = "POI_Markers"
	markersFolder.Parent = root

	for _, id in ipairs(poiCatalog.Order) do
		local place = poiCatalog.Places[id]
		local marker = makeMarker(markersFolder, "POI_" .. id, place.Position, Vector3.new(6, 6, 6), { "TT_POI", "TT_NavigationMarker" }, {
			POIId = id,
			POIType = place.POIType,
			DisplayName = place.DisplayName,
			Enabled = true,
			DiscoveryRadius = place.DiscoveryRadius,
			ApproachRadius = place.ApproachRadius,
			NavigationId = id,
			MapVisibility = place.MapVisibility,
			DiscoveryKey = place.DiscoveryKey,
		})
		marker:SetAttribute("AtlasXP", place.AtlasXP or 0)
	end

	-- Starting Tunnel refit point + return zone ---------------------------------
	local tunnelFolder = Instance.new("Folder")
	tunnelFolder.Name = "StartingTunnel"
	tunnelFolder.Parent = root

	local refitPoint = makeMarker(tunnelFolder, "TunnelRefitPoint", gameConfig.Tunnel.RefitPointPosition, Vector3.new(5, 5, 5), { "TT_TunnelRefitPoint" }, {
		DisplayName = "Ship Refit Counter",
		MaxUseDistance = gameConfig.Limits.RefitPointMaxDistance,
	})
	-- Small visible counter prop at the refit point so players can find it.
	local refitPos = gameConfig.Tunnel.RefitPointPosition
	local returnPos = gameConfig.Tunnel.ReturnZonePosition
	-- Walkable timber dock from the ship mooring return zone to the refit
	-- counter so crew can disembark after settlement and buy refits.
	local dockCenterZ = (returnPos.Z + refitPos.Z) * 0.5
	local dockLength = math.max(28, math.abs(refitPos.Z - returnPos.Z) + 18)
	local dockY = 1.0
	local dock = Instance.new("Part")
	dock.Name = "TunnelDock"
	dock.Anchored = true
	dock.CanCollide = true
	dock.CanTouch = false
	dock.CanQuery = true
	dock.CastShadow = false
	dock.Size = Vector3.new(20, 1.6, dockLength)
	dock.CFrame = CFrame.new(Vector3.new(returnPos.X, dockY - 0.8, dockCenterZ))
	dock.Color = Color3.fromRGB(52, 38, 29)
	dock.Material = Enum.Material.WoodPlanks
	-- Players walk on the dock, but ship hulls and decks must pass through it
	-- freely so the dock never blocks tunnel transit or return. ShipRail is
	-- the existing player-only collision group (Crew collides, everything
	-- else ignores it).
	local PhysicsService = game:GetService("PhysicsService")
	pcall(function()
		PhysicsService:RegisterCollisionGroup("ShipRail")
	end)
	for _, otherGroup in ipairs({ "ShipCollision", "ShipDeck", "TunnelCollision", "CrewSeated", "ShipVisual", "Decorative", "WaterfallVFX", "Default" }) do
		pcall(function()
			PhysicsService:CollisionGroupSetCollidable("ShipRail", otherGroup, false)
		end)
	end
	pcall(function()
		PhysicsService:CollisionGroupSetCollidable("ShipRail", "Crew", true)
	end)
	pcall(function()
		dock.CollisionGroup = "ShipRail"
	end)
	dock.Parent = tunnelFolder
	-- No clearly suitable authored refit counter/lamp template exists in the
	-- asset registries yet, so these stay deliberate greybox fallback props.
	local refitCounter = makeVisualPart(tunnelFolder, "RefitCounter", Vector3.new(9, 3, 5), CFrame.new(refitPos - Vector3.new(0, 0.5, 0)), Color3.fromRGB(63, 44, 33), Enum.Material.WoodPlanks)
	tagFallbackVisual(refitCounter, "RefitCounter", "GreyboxFallback")
	local refitLamp = makeVisualPart(tunnelFolder, "RefitLamp", Vector3.new(1.2, 1.2, 1.2), CFrame.new(gameConfig.Tunnel.RefitPointPosition + Vector3.new(3.5, 2.2, 0)), Color3.fromRGB(255, 188, 106), Enum.Material.Neon, Enum.PartType.Ball)
	tagFallbackVisual(refitLamp, "RefitLamp", "GreyboxFallback")
	fallbackCount += 2
	local refitLight = Instance.new("PointLight")
	refitLight.Color = Color3.fromRGB(255, 188, 106)
	refitLight.Brightness = 1.4
	refitLight.Range = 18
	refitLight.Shadows = false
	refitLight.Parent = tunnelFolder:FindFirstChild("RefitLamp")

	local returnZone = makeMarker(tunnelFolder, "TunnelReturnZone", gameConfig.Tunnel.ReturnZonePosition, gameConfig.Tunnel.ReturnZoneSize, { "TT_TunnelReturnZone" }, {
		DisplayName = "Tunnel Return Zone",
		SpeedLimit = gameConfig.Limits.ReturnSpeedLimit,
	})
	returnZone:SetAttribute("ZoneId", "TunnelReturn")

	-- Broken Fleet greybox wreck field + salvage nodes --------------------------
	local fleetFolder = Instance.new("Folder")
	fleetFolder.Name = "BrokenFleet"
	fleetFolder.Parent = root
	local fleetPos = poiCatalog.Places.BrokenFleet.Position

	local function findLandmarksTemplate(names: { string }, catalogKeys: { string }?): (Instance?, string?, string?)
		local assets = ReplicatedStorage:FindFirstChild("TempestTideAssets")
		local landmarks = if assets ~= nil then assets:FindFirstChild("Landmarks") else nil
		if landmarks ~= nil then
			for _, name in ipairs(names) do
				local child = landmarks:FindFirstChild(name)
				if child ~= nil then
					return child, name, "ReplicatedStorage.TempestTideAssets.Landmarks." .. name
				end
			end
		end
		if catalog ~= nil and type(catalog.resolveTemplate) == "function" then
			for _, key in ipairs(catalogKeys or names) do
				local ok, resolved = pcall(catalog.resolveTemplate, ReplicatedStorage, key)
				if ok and resolved ~= nil then
					local path = "ReplicatedStorage.TempestTideAssets.Landmarks." .. key
					if type(catalog.get) == "function" then
						local okEntry, entry = pcall(catalog.get, key)
						if okEntry and type(entry) == "table" and type(entry.templatePath) == "string" then
							path = entry.templatePath
						end
					end
					return resolved :: Instance, key, path
				end
			end
		end
		return nil, nil, nil
	end

	-- Broken Fleet hull template (user-authored Ship_Hull_A, bottom-centre
	-- pivot, 40 x 10.7 x 14.6 studs, long axis X). Missing/unusable templates
	-- leave the original greybox boxes in place and publish readiness false.
	local hullTemplate: Instance? = nil
	local hullSource = "ReplicatedStorage.TempestTideAssets.Wrecks.Ship_Hull_A"
	local assetsFolder = ReplicatedStorage:FindFirstChild("TempestTideAssets")
	local wrecksFolder = if assetsFolder ~= nil then assetsFolder:FindFirstChild("Wrecks") else nil
	if wrecksFolder ~= nil then
		hullTemplate = wrecksFolder:FindFirstChild("Ship_Hull_A")
	end
	if hullTemplate == nil and catalog ~= nil and type(catalog.resolveTemplate) == "function" then
		local ok, resolved = pcall(catalog.resolveTemplate, ReplicatedStorage, "Ship_Hull_A")
		if ok and resolved ~= nil then
			hullTemplate = resolved :: Instance
		end
	end
	local hullUsable = isUsableTemplate(hullTemplate, catalog)
	local hullBoundCount = 0

	-- Several half-sunk dark timber hulls and broken masts.
	local hullSpecs = {
		{ Offset = Vector3.new(0, -2, 0), Size = Vector3.new(14, 7, 34), Yaw = 18 },
		{ Offset = Vector3.new(26, -3, 10), Size = Vector3.new(11, 6, 26), Yaw = -32 },
		{ Offset = Vector3.new(-24, -2.5, -8), Size = Vector3.new(12, 6, 30), Yaw = 48 },
		{ Offset = Vector3.new(8, -3, -24), Size = Vector3.new(9, 5, 22), Yaw = -12 },
	}
	for i, spec in ipairs(hullSpecs) do
		local bottomCenter = fleetPos + spec.Offset - Vector3.new(0, spec.Size.Y * 0.15, 0)
		local boundHull: Instance? = nil
		if hullUsable and hullTemplate ~= nil then
			local ok, result = pcall(function(): any
				local clone = hullTemplate:Clone()
				sanitizeClone(clone, catalog)
				-- Template long axis is X; yaw + 90 lines it up with the wreck
				-- field's Z-length specs. Uniform scale stays within 0.8-0.9.
				local scale = math.clamp(spec.Size.Z / 40, 0.8, 0.9)
				local scaled = scaleClone(clone, scale)
				local placed = placeBottomCenter(clone, bottomCenter, math.rad(spec.Yaw + 90))
				if not placed then
					return nil
				end
				clone.Name = "WreckHull" .. tostring(i)
				tagBoundVisual(clone, "Ship_Hull_A", hullSource, true, "Template")
				pcall(function()
					clone:SetAttribute("HullIndex", i)
					clone:SetAttribute("HullScale", if scaled then scale else 1)
				end)
				clone.Parent = fleetFolder
				return clone
			end)
			if ok and result ~= nil then
				boundHull = result :: Instance
				hullBoundCount += 1
				templateCount += 1
			end
		end
		if boundHull == nil then
			local cf = CFrame.new(fleetPos + spec.Offset + Vector3.new(0, spec.Size.Y * 0.35, 0)) * CFrame.Angles(0, math.rad(spec.Yaw), 0)
			local hullPart = makeVisualPart(fleetFolder, "WreckHull" .. tostring(i), spec.Size, cf, Color3.fromRGB(42, 30, 25), Enum.Material.WoodPlanks)
			tagFallbackVisual(hullPart, "Ship_Hull_A", hullSource)
			fallbackCount += 1
		end
		local mastPos = fleetPos + spec.Offset + Vector3.new(0, 9, spec.Size.Z * 0.12)
		makeVisualPart(fleetFolder, "WreckMast" .. tostring(i), Vector3.new(1.1, 20, 1.1), CFrame.new(mastPos), Color3.fromRGB(34, 25, 21), Enum.Material.Wood)
		makeVisualPart(fleetFolder, "WreckYard" .. tostring(i), Vector3.new(spec.Size.X * 0.9, 0.8, 0.8), CFrame.new(mastPos + Vector3.new(0, 4.5, 0)) * CFrame.Angles(0, math.rad(spec.Yaw), 0), Color3.fromRGB(48, 35, 28), Enum.Material.Wood)
	end
	local shipHullReady = hullUsable and hullBoundCount > 0

	local salvageNodesFolder = Instance.new("Folder")
	salvageNodesFolder.Name = "SalvageNodes"
	salvageNodesFolder.Parent = fleetFolder
	for _, nodeSpec in ipairs(gameConfig.SalvageNodePositions.BrokenFleet or {}) do
		local pos = fleetPos + nodeSpec.Offset
		local marker = makeMarker(salvageNodesFolder, nodeSpec.NodeId, pos, Vector3.new(3, 3, 3), { "TT_SalvageNode" }, {
			NodeId = nodeSpec.NodeId,
			POIId = "BrokenFleet",
			LootTableId = nodeSpec.LootTableId,
			SearchSeconds = nodeSpec.SearchSeconds,
			OneUsePerVoyage = true,
		})
		makeVisualPart(salvageNodesFolder, nodeSpec.NodeId .. "_Crate", Vector3.new(2.8, 2.2, 2.8), CFrame.new(pos) * CFrame.Angles(0, math.rad(18), 0), Color3.fromRGB(72, 54, 38), Enum.Material.WoodPlanks)
		marker:SetAttribute("VisualCrate", nodeSpec.NodeId .. "_Crate")
	end

	-- Lantern House: template lighthouse + sea-stack when authored, greybox
	-- tower/rock fallback otherwise. The POI marker and beacon stay intact.
	local lanternFolder = Instance.new("Folder")
	lanternFolder.Name = "LanternHouse"
	lanternFolder.Parent = root
	local lanternPos = poiCatalog.Places.LanternHouse.Position

	-- Lighthouse template resolution order: authored Landmarks keys first,
	-- then the verified Studio MenuLighthouseModel template.
	local menuLighthouseTemplate: Instance? = nil
	local menuLighthouseSource = "ReplicatedStorage.MenuLighthouseModel"
	if catalog ~= nil and type(catalog.resolveTemplate) == "function" then
		local ok, resolved = pcall(catalog.resolveTemplate, ReplicatedStorage, "MenuLighthouseModel")
		if ok and resolved ~= nil then
			menuLighthouseTemplate = resolved :: Instance
		end
	end
	if menuLighthouseTemplate == nil then
		menuLighthouseTemplate = ReplicatedStorage:FindFirstChild("MenuLighthouseModel")
	end
	local menuLighthouseReady = isUsableTemplate(menuLighthouseTemplate, catalog)

	local selectedLighthouseTemplate, selectedLighthouseKey, selectedLighthouseSource = findLandmarksTemplate(
		{ "LanternHouse", "lighthouse", "Lighthouse", "LanternHouse_Lighthouse", "MenuLighthouseModel" },
		{ "LanternHouse", "lighthouse", "Lighthouse" }
	)
	local lighthouseTemplate: Instance? = selectedLighthouseTemplate
	local lighthouseKey = selectedLighthouseKey
	local lighthouseSource = selectedLighthouseSource
	if not isUsableTemplate(lighthouseTemplate, catalog) then
		if menuLighthouseReady then
			lighthouseTemplate = menuLighthouseTemplate
			lighthouseKey = "MenuLighthouseModel"
			lighthouseSource = menuLighthouseSource
		else
			lighthouseTemplate = nil
		end
	end
	local lighthouseKeyFinal: string = lighthouseKey or "MenuLighthouseModel"
	local lighthouseSourceFinal: string = lighthouseSource or "GreyboxFallback"

	-- Sea-stack rock base template (optional; keeps RockBase when absent).
	local seaStackTemplate, selectedSeaStackKey, selectedSeaStackSource = findLandmarksTemplate(
		{ "LanternHouse_RockBase", "SeaStack_Arch_A", "SeaStack_Shelf_A", "SeaStack_BasaltCluster_A", "SeaStack_LowBoulder_A", "SeaStack_Fang_A" },
		{ "LanternHouse_RockBase", "SeaStack_Arch_A", "SeaStack_Shelf_A", "SeaStack_BasaltCluster_A", "SeaStack_LowBoulder_A", "SeaStack_Fang_A" }
	)
	if not isUsableTemplate(seaStackTemplate, catalog) then
		seaStackTemplate = nil
	end
	local seaStackKey: string = selectedSeaStackKey or "SeaStack_Arch_A"
	local seaStackSource: string = selectedSeaStackSource or "GreyboxFallback"

	local seaStackBound = false
	if seaStackTemplate ~= nil then
		local ok, built = pcall(function(): any
			local clone = seaStackTemplate:Clone()
			sanitizeClone(clone, catalog)
			local bcf, bsize = computeBounds(clone)
			if bcf ~= nil and bsize ~= nil then
				local size = bsize :: Vector3
				local horiz = math.max(size.X, size.Z, 0.01)
				local factor = math.min(26 / horiz, 11 / math.max(size.Y, 0.01))
				if factor > 0 and math.abs(factor - 1) > 0.01 then
					scaleClone(clone, factor)
				end
			end
			local placed = placeBottomCenter(clone, lanternPos - Vector3.new(0, 8, 0), 0)
			if not placed then
				return nil
			end
			clone.Name = "RockSeaStack"
			tagBoundVisual(clone, seaStackKey, seaStackSource, true, "Template")
			clone.Parent = lanternFolder
			return clone
		end)
		if ok and built ~= nil then
			seaStackBound = true
			templateCount += 1
		end
	end
	if not seaStackBound then
		local rock = makeVisualPart(lanternFolder, "RockBase", Vector3.new(24, 10, 22), CFrame.new(lanternPos + Vector3.new(0, -3, 0)), Color3.fromRGB(24, 31, 36), Enum.Material.Slate, Enum.PartType.Ball)
		tagFallbackVisual(rock, seaStackKey, seaStackSource)
		fallbackCount += 1
	end

	local lighthouseBound = false
	local lighthouseTopPos: Vector3? = nil
	if lighthouseTemplate ~= nil then
		local ok, built = pcall(function(): any
			local clone = lighthouseTemplate:Clone()
			sanitizeClone(clone, catalog)
			local bcf, bsize = computeBounds(clone)
			if bcf ~= nil and bsize ~= nil then
				local height = (bsize :: Vector3).Y
				-- Normalise only extreme template scales to the ~24 stud
				-- landmark target; the 26-stud MenuLighthouseModel stays 1:1.
				if height > 45 or height < 10 then
					scaleClone(clone, 24 / height)
				end
			end
			local placed, topCenter = placeBottomCenter(clone, lanternPos, 0)
			if not placed then
				return nil
			end
			clone.Name = "LighthouseModel"
			tagBoundVisual(clone, lighthouseKeyFinal, lighthouseSourceFinal, true, "Template")
			pcall(function()
				clone:SetAttribute("TemplatePath", lighthouseSourceFinal)
				clone:SetAttribute("AssetKey", lighthouseKeyFinal)
				clone:SetAttribute("BeaconHeight", topCenter.Y - lanternPos.Y)
			end)
			clone.Parent = lanternFolder
			return { Model = clone, Top = topCenter }
		end)
		if ok and built ~= nil then
			lighthouseBound = true
			lighthouseTopPos = built.Top
			templateCount += 1
		end
	end
	if not lighthouseBound then
		-- Greybox tower/room/roof fallback (only used when no template exists).
		local towerFallbackParts = {
			makeVisualPart(lanternFolder, "TowerBase", Vector3.new(7, 18, 7), CFrame.new(lanternPos + Vector3.new(0, 9, 0)), Color3.fromRGB(201, 191, 170), Enum.Material.SmoothPlastic),
			makeVisualPart(lanternFolder, "TowerStripe", Vector3.new(7.2, 4, 7.2), CFrame.new(lanternPos + Vector3.new(0, 13, 0)), Color3.fromRGB(126, 47, 38), Enum.Material.SmoothPlastic),
			makeVisualPart(lanternFolder, "LanternRoom", Vector3.new(5, 4, 5), CFrame.new(lanternPos + Vector3.new(0, 18, 0)), Color3.fromRGB(255, 222, 160), Enum.Material.Neon),
			makeVisualPart(lanternFolder, "LanternRoof", Vector3.new(6.2, 2.4, 6.2), CFrame.new(lanternPos + Vector3.new(0, 21.2, 0)), Color3.fromRGB(45, 34, 29), Enum.Material.Wood, Enum.PartType.Ball),
		}
		for _, part in ipairs(towerFallbackParts) do
			tagFallbackVisual(part, "MenuLighthouseModel", lighthouseSourceFinal)
		end
		fallbackCount += 1
	end

	-- Single beacon light: top of the bound template, else the original
	-- lantern room position (lanternPos + 18 studs).
	local beaconAnchor: Instance? = nil
	if lighthouseBound and lighthouseTopPos ~= nil then
		local top = lighthouseTopPos :: Vector3
		beaconAnchor = makeMarker(lanternFolder, "LighthouseBeaconAnchor", Vector3.new(top.X, top.Y - 1.5, top.Z), Vector3.new(1, 1, 1), {}, {
			BeaconRole = "LighthouseBeacon",
			AssetKey = lighthouseKey,
			VisualSource = "Template",
		})
	else
		local room = lanternFolder:FindFirstChild("LanternRoom")
		if room ~= nil and room:IsA("BasePart") then
			beaconAnchor = room
		end
	end
	if beaconAnchor == nil then
		beaconAnchor = makeMarker(lanternFolder, "LighthouseBeaconAnchor", lanternPos + Vector3.new(0, 18, 0), Vector3.new(1, 1, 1), {}, {
			BeaconRole = "LighthouseBeacon",
			AssetKey = lighthouseKey,
			VisualSource = "GreyboxFallback",
		})
	end
	local beacon = Instance.new("PointLight")
	beacon.Name = "LighthouseBeacon"
	beacon.Color = Color3.fromRGB(255, 218, 152)
	beacon.Brightness = 3.0
	beacon.Range = 90
	beacon.Shadows = false
	beacon.Parent = beaconAnchor

	local tripBeamFolder = fleetFolder
	-- Environmental trap markers + greybox hardware (Rev1 §6.3). All pieces
	-- are non-colliding decorations except the invisible capture query volume;
	-- existing wrecks/salvage markers remain untouched.
	local trapFolder = Instance.new("Folder")
	trapFolder.Name = "EnvironmentalTrap"
	trapFolder.Parent = fleetFolder
	local trapCenterPos = fleetPos + Vector3.new(0, 0.4, 34)
	local approachAPos = fleetPos + Vector3.new(0, 0.4, -52)
	local approachBPos = fleetPos + Vector3.new(10, 0.4, -12)
	local exitPos = fleetPos + Vector3.new(-26, 0.4, 64)
	local portWinchPos = trapCenterPos + Vector3.new(-15, 0, -5)
	local starboardWinchPos = trapCenterPos + Vector3.new(15, 0, -5)
	local portAnchorPos = trapCenterPos + Vector3.new(-25, 0.4, 0)
	local starboardAnchorPos = trapCenterPos + Vector3.new(25, 0.4, 0)
	local portGatePos = trapCenterPos + Vector3.new(-7, 3.2, 0)
	local starboardGatePos = trapCenterPos + Vector3.new(7, 3.2, 0)
	local baitPos = approachBPos + Vector3.new(0, 0, 9)
	local leverPos = trapCenterPos + Vector3.new(11, 0.6, -10)

	local function trapMarker(name: string, pos: Vector3, size: Vector3?, attrs: { [string]: any }?): Part
		local marker = makeMarker(trapFolder, name, pos, size or Vector3.new(2, 2, 2), {}, attrs or {})
		marker:SetAttribute("TT_TrapMarker", name)
		-- Capture volume stays a pure query volume (not a physical prompt).
		if name ~= "TrapCaptureVolume" then
			CollectionService:AddTag(marker, "TT_TrapMarker")
		end
		return marker
	end
	local function trapHardware(name: string, pos: Vector3, size: Vector3, color: Color3, material: Enum.Material, attrs: { [string]: any }?): Part
		local part = makeVisualPart(trapFolder, name, size, CFrame.new(pos), color, material)
		part:SetAttribute("TT_TrapHardware", name)
		part:SetAttribute("TT_TrapMarker", name)
		CollectionService:AddTag(part, "TT_TrapMarker")
		for k, v in pairs(attrs or {}) do
			part:SetAttribute(k, v)
		end
		return part
	end

	trapMarker("TrapCenter", trapCenterPos, Vector3.new(3, 3, 3), { TrapRole = "Center" })
	trapMarker("ApproachWaypointA", approachAPos, Vector3.new(3, 3, 3), { TrapRole = "ApproachA" })
	trapMarker("ApproachWaypointB", approachBPos, Vector3.new(3, 3, 3), { TrapRole = "ApproachB" })
	trapMarker("ExitWaypoint", exitPos, Vector3.new(3, 3, 3), { TrapRole = "Exit" })
	trapMarker("BaitSocket", baitPos, Vector3.new(2.5, 2.5, 2.5), { TrapRole = "Bait" })
	trapMarker("ReleaseLever", leverPos, Vector3.new(2, 2, 2), { TrapRole = "Release" })
	trapMarker("TrapWeakPointMarker", trapCenterPos + Vector3.new(0, 3, 0), Vector3.new(2, 2, 2), { TrapRole = "WeakPoint" })

	local capture = trapMarker("TrapCaptureVolume", trapCenterPos + Vector3.new(0, 4, 0), Vector3.new(44, 10, 46), {
		TrapRole = "CaptureVolume",
	})
	capture.CanQuery = true
	capture.CanCollide = false
	capture.CanTouch = false

	local portWinch = trapHardware("PortWinchBase", portWinchPos, Vector3.new(3.2, 2.6, 3.2), Color3.fromRGB(38, 29, 24), Enum.Material.WoodPlanks)
	local starWinch = trapHardware("StarboardWinchBase", starboardWinchPos, Vector3.new(3.2, 2.6, 3.2), Color3.fromRGB(38, 29, 24), Enum.Material.WoodPlanks)
	for _, winch in ipairs({ portWinch, starWinch }) do
		local drum = makeVisualPart(trapFolder, winch.Name .. "_CapstanDrum", Vector3.new(1.4, 2.0, 1.4), CFrame.new(winch.Position + Vector3.new(0, 2.0, 0)), Color3.fromRGB(28, 30, 34), Enum.Material.Metal)
		drum:SetAttribute("TT_TrapDrum", winch.Name)
	end
	trapHardware("PortChainAnchor", portAnchorPos, Vector3.new(2.2, 2.2, 2.2), Color3.fromRGB(26, 29, 33), Enum.Material.Metal)
	trapHardware("StarboardChainAnchor", starboardAnchorPos, Vector3.new(2.2, 2.2, 2.2), Color3.fromRGB(26, 29, 33), Enum.Material.Metal)
	trapHardware("PortGatePost", portGatePos, Vector3.new(1.2, 6.4, 1.2), Color3.fromRGB(42, 32, 26), Enum.Material.Wood)
	trapHardware("StarboardGatePost", starboardGatePos, Vector3.new(1.2, 6.4, 1.2), Color3.fromRGB(42, 32, 26), Enum.Material.Wood)

	local function chainVisual(name: string, anchorPos: Vector3, endLocalPos: Vector3)
		local anchorPart = makeMarker(trapFolder, name .. "_AnchorPart", anchorPos, Vector3.new(0.4, 0.4, 0.4), {}, { TrapRole = "ChainAnchorEnd" })
		local endPart = makeVisualPart(trapFolder, name .. "_EndPart", Vector3.new(0.4, 0.4, 0.4), CFrame.new(endLocalPos), Color3.fromRGB(72, 78, 86), Enum.Material.Metal)
		endPart.Transparency = 1
		local att0 = Instance.new("Attachment")
		att0.Name = "ChainA"
		att0.Parent = anchorPart
		local att1 = Instance.new("Attachment")
		att1.Name = "ChainB"
		att1.Parent = endPart
		local beam = Instance.new("Beam")
		beam.Name = name
		beam.Attachment0 = att0
		beam.Attachment1 = att1
		beam.Color = Color3.fromRGB(82, 88, 96)
		beam.Width0 = 0.24
		beam.Width1 = 0.24
		beam.LightEmission = 0.15
		beam.FaceCamera = true
		beam.Segments = 4
		beam.Visible = false
		beam.Parent = trapFolder
		return beam, anchorPart, endPart, att0, att1
	end
	chainVisual("PortChainVisual", portAnchorPos, trapCenterPos + Vector3.new(-6, 2.4, 0))
	chainVisual("StarboardChainVisual", starboardAnchorPos, trapCenterPos + Vector3.new(6, 2.4, 0))

	trapFolder:SetAttribute("TrapOrigin", fleetPos)
	trapFolder:SetAttribute("TrapCenterPosition", trapCenterPos)
	trapFolder:SetAttribute("ApproachAPosition", approachAPos)
	trapFolder:SetAttribute("ApproachBPosition", approachBPos)
	trapFolder:SetAttribute("ExitPosition", exitPos)

	local ambientFolder = Instance.new("Folder")
	ambientFolder.Name = "AmbientEvents"
	ambientFolder.Parent = root
	local monsterFolder = Instance.new("Folder")
	monsterFolder.Name = "MonsterEncounter"
	monsterFolder.Parent = root

	local landmarkVisualSource = string.format("template=%d;fallback=%d", templateCount, fallbackCount)
	local publishAttrs: { [string]: any } = {
		AssetReady_Ship_Hull_A = shipHullReady,
		AssetReady_MenuLighthouseModel = menuLighthouseReady,
		AssetReady_LanternHouse = lighthouseBound,
		LandmarkVisualSource = landmarkVisualSource,
		LandmarkTemplateCount = templateCount,
		LandmarkFallbackCount = fallbackCount,
		LandmarkLighthouseSource = if lighthouseBound then lighthouseSource else "GreyboxFallback",
		LandmarkRockSource = if seaStackBound then seaStackSource else "GreyboxFallback",
	}
	for key, value in pairs(publishAttrs) do
		pcall(function()
			root:SetAttribute(key, value)
		end)
		setDebugAttribute(ctx, key, value)
	end
	setDebugAttribute(ctx, "GreyboxReady", true)
	setDebugAttribute(ctx, "GreyboxPOIs", #poiCatalog.Order)
	setDebugAttribute(ctx, "GreyboxSalvageNodes", #(gameConfig.SalvageNodePositions.BrokenFleet or {}))
	return root
end

return GreyboxWorld
