--!strict
--[[
GreyboxWorld - builds runtime greybox landmarks / interaction markers for the
launch loop: Starting Tunnel refit point + return zone, Broken Fleet wreck field
with salvage nodes, Lantern House lighthouse rock, and tagged navigation/POI
markers. Gameplay code depends on stable tags/attributes, not decor meshes.
]]

local Workspace = game:GetService("Workspace")
local CollectionService = game:GetService("CollectionService")

local GreyboxWorld = {}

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
	makeVisualPart(tunnelFolder, "RefitCounter", Vector3.new(9, 3, 5), CFrame.new(refitPos - Vector3.new(0, 0.5, 0)), Color3.fromRGB(63, 44, 33), Enum.Material.WoodPlanks)
	makeVisualPart(tunnelFolder, "RefitLamp", Vector3.new(1.2, 1.2, 1.2), CFrame.new(gameConfig.Tunnel.RefitPointPosition + Vector3.new(3.5, 2.2, 0)), Color3.fromRGB(255, 188, 106), Enum.Material.Neon, Enum.PartType.Ball)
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

	-- Several half-sunk dark timber hulls and broken masts.
	local hullSpecs = {
		{ Offset = Vector3.new(0, -2, 0), Size = Vector3.new(14, 7, 34), Yaw = 18 },
		{ Offset = Vector3.new(26, -3, 10), Size = Vector3.new(11, 6, 26), Yaw = -32 },
		{ Offset = Vector3.new(-24, -2.5, -8), Size = Vector3.new(12, 6, 30), Yaw = 48 },
		{ Offset = Vector3.new(8, -3, -24), Size = Vector3.new(9, 5, 22), Yaw = -12 },
	}
	for i, spec in ipairs(hullSpecs) do
		local cf = CFrame.new(fleetPos + spec.Offset + Vector3.new(0, spec.Size.Y * 0.35, 0)) * CFrame.Angles(0, math.rad(spec.Yaw), 0)
		makeVisualPart(fleetFolder, "WreckHull" .. tostring(i), spec.Size, cf, Color3.fromRGB(42, 30, 25), Enum.Material.WoodPlanks)
		local mastPos = fleetPos + spec.Offset + Vector3.new(0, 9, spec.Size.Z * 0.12)
		makeVisualPart(fleetFolder, "WreckMast" .. tostring(i), Vector3.new(1.1, 20, 1.1), CFrame.new(mastPos), Color3.fromRGB(34, 25, 21), Enum.Material.Wood)
		makeVisualPart(fleetFolder, "WreckYard" .. tostring(i), Vector3.new(spec.Size.X * 0.9, 0.8, 0.8), CFrame.new(mastPos + Vector3.new(0, 4.5, 0)) * CFrame.Angles(0, math.rad(spec.Yaw), 0), Color3.fromRGB(48, 35, 28), Enum.Material.Wood)
	end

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

	-- Lantern House greybox rock stack + lighthouse + beam ----------------------
	local lanternFolder = Instance.new("Folder")
	lanternFolder.Name = "LanternHouse"
	lanternFolder.Parent = root
	local lanternPos = poiCatalog.Places.LanternHouse.Position
	makeVisualPart(lanternFolder, "RockBase", Vector3.new(24, 10, 22), CFrame.new(lanternPos + Vector3.new(0, -3, 0)), Color3.fromRGB(24, 31, 36), Enum.Material.Slate, Enum.PartType.Ball)
	makeVisualPart(lanternFolder, "TowerBase", Vector3.new(7, 18, 7), CFrame.new(lanternPos + Vector3.new(0, 9, 0)), Color3.fromRGB(201, 191, 170), Enum.Material.SmoothPlastic)
	makeVisualPart(lanternFolder, "TowerStripe", Vector3.new(7.2, 4, 7.2), CFrame.new(lanternPos + Vector3.new(0, 13, 0)), Color3.fromRGB(126, 47, 38), Enum.Material.SmoothPlastic)
	makeVisualPart(lanternFolder, "LanternRoom", Vector3.new(5, 4, 5), CFrame.new(lanternPos + Vector3.new(0, 18, 0)), Color3.fromRGB(255, 222, 160), Enum.Material.Neon)
	makeVisualPart(lanternFolder, "LanternRoof", Vector3.new(6.2, 2.4, 6.2), CFrame.new(lanternPos + Vector3.new(0, 21.2, 0)), Color3.fromRGB(45, 34, 29), Enum.Material.Wood, Enum.PartType.Ball)
	local beacon = Instance.new("PointLight")
	beacon.Name = "LighthouseBeacon"
	beacon.Color = Color3.fromRGB(255, 218, 152)
	beacon.Brightness = 3.0
	beacon.Range = 90
	beacon.Shadows = false
	beacon.Parent = lanternFolder:FindFirstChild("LanternRoom")

	local ambientFolder = Instance.new("Folder")
	ambientFolder.Name = "AmbientEvents"
	ambientFolder.Parent = root
	local monsterFolder = Instance.new("Folder")
	monsterFolder.Name = "MonsterEncounter"
	monsterFolder.Parent = root

	if ctx.ServiceUtil ~= nil then
		ctx.ServiceUtil.setDebugAttribute("GreyboxReady", true)
		ctx.ServiceUtil.setDebugAttribute("GreyboxPOIs", #poiCatalog.Order)
		ctx.ServiceUtil.setDebugAttribute("GreyboxSalvageNodes", #(gameConfig.SalvageNodePositions.BrokenFleet or {}))
	end
	return root
end

return GreyboxWorld
