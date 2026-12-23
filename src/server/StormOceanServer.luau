--!nonstrict
--[[
StormOceanServer - authoritative storm-sea gameplay server.

- Shares StormWaveSet (4-band storm spectrum + rogue packet + island bathymetry)
  with client renderer/swimming/VFX and exposes StormOceanVerify for height
  parity checks.
- Builds StormIsland from anchored, rotated Slate rock blocks (chunky core
  cluster plus shore boulders) on dark slate base pillars reaching the seabed,
  plus deterministic offshore slate outcrops.  Visual rocks live under
  Workspace.WorldRevealVisuals (ExteriorIslands / ExteriorRockSilhouettes);
  invisible collision proxies stay in Workspace.StormRockProxies so collision
  is unaffected while the reveal visuals are locally hidden.
- Relays preset changes (calm / normal / stormy) to all clients and publishes
  Workspace attribute StormOceanPresetName.
- Keeps the legacy StormBoatImpact RemoteEvent for compatibility (the boat is
  owned by the ship systems: ShipAssemblySetup + Ship*Controller).
]]

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local shared = ReplicatedStorage:WaitForChild("OceanShared", 30)
if shared == nil then
	warn("[StormOceanServer] OceanShared missing")
	return
end
local OceanWaves = require(shared:WaitForChild("OceanWaves"))
local Config = require(shared:WaitForChild("StormOceanConfig"))
local StormWaveSet = require(shared:WaitForChild("StormWaveSet"))

local VALID_PRESETS = { calm = true, normal = true, stormy = true }
local currentPreset = Config.WavePreset or "stormy"
local waveSet = StormWaveSet.create(OceanWaves, Config, currentPreset)
Workspace:SetAttribute("StormOceanPresetName", currentPreset)

-- Remotes ---------------------------------------------------------------------
local function ensure(parent, className, name)
	local existing = parent:FindFirstChild(name)
	if existing ~= nil and existing.ClassName == className then
		return existing
	end
	if existing ~= nil then
		existing:Destroy()
	end
	local inst = Instance.new(className)
	inst.Name = name
	inst.Parent = parent
	return inst
end

local presetRequest = ensure(ReplicatedStorage, "RemoteEvent", "StormOceanPreset")
local presetChanged = ensure(ReplicatedStorage, "RemoteEvent", "StormOceanPresetChanged")
local verifyFunc = ensure(ReplicatedStorage, "RemoteFunction", "StormOceanVerify")
local boatImpact = ensure(ReplicatedStorage, "RemoteEvent", "StormBoatImpact") -- legacy compat, unused by the new ship systems

verifyFunc.OnServerInvoke = function(_player, x, z)
	if type(x) ~= "number" or type(z) ~= "number" then
		return { ok = false }
	end
	if x ~= x or z ~= z or math.abs(x) > 5000 or math.abs(z) > 5000 then
		return { ok = false }
	end
	local t = Workspace:GetServerTimeNow()
	local h = OceanWaves.getHeight(waveSet, x, z, t)
	local n = OceanWaves.getNormal(waveSet, x, z, t)
	return {
		ok = true,
		t = t,
		x = x,
		z = z,
		height = h,
		normal = { n.X, n.Y, n.Z },
		preset = currentPreset,
		hs = waveSet.spectrumHs or 0,
	}
end

local lastRequest = {}
presetRequest.OnServerEvent:Connect(function(player, presetName)
	if type(presetName) ~= "string" or not VALID_PRESETS[presetName] then
		return
	end
	local now = os.clock()
	if lastRequest[player] ~= nil and now - lastRequest[player] < 0.3 then
		return
	end
	lastRequest[player] = now
	if presetName == currentPreset then
		presetChanged:FireClient(player, currentPreset)
		return
	end
	currentPreset = presetName
	waveSet = StormWaveSet.create(OceanWaves, Config, presetName)
	Workspace:SetAttribute("StormOceanPresetName", presetName)
	local debugFolder = Workspace:FindFirstChild("PoolDebug")
	if debugFolder ~= nil then
		debugFolder:SetAttribute("OceanPreset", presetName)
	end
	presetChanged:FireAllClients(presetName)
	print("[StormOceanServer] preset -> " .. presetName)
end)
Players.PlayerRemoving:Connect(function(player)
	lastRequest[player] = nil
end)

-- Small part helpers ----------------------------------------------------------
local function makeRockBlock(parent, name, size, cframe, color, castShadow)
	local p = Instance.new("Part")
	p.Name = name
	p.Size = size
	p.CFrame = cframe
	p.Color = color
	p.Material = Enum.Material.Slate
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	p.Anchored = true
	-- Visual blocks do not collide; collision lives in StormRockProxies.
	p.CanCollide = false
	p.CanTouch = false
	p.CanQuery = false
	p.CastShadow = castShadow == true
	p.Parent = parent
	return p
end

local function makeProxy(parent, name, size, cframe, key)
	local p = Instance.new("Part")
	p.Name = name
	p.Size = size
	p.CFrame = cframe
	p.Transparency = 1
	p.Anchored = true
	p.CanCollide = true
	p.CanTouch = false
	p.CanQuery = true
	p.CastShadow = false
	p.Material = Enum.Material.SmoothPlastic
	p.Color = Color3.fromRGB(255, 0, 200)
	if key ~= nil then
		p:SetAttribute("FormationKey", key)
	end
	p.Parent = parent
	return p
end

-- Dark slate rock palette: wet basalt at the waterline, dark mid-slope slate.
local ROCK_PALETTE = {
	Wet = Color3.fromRGB(32, 42, 50),
	Dark = Color3.fromRGB(44, 57, 67),
	Mid = Color3.fromRGB(62, 78, 88),
	WetMid = Color3.fromRGB(68, 86, 98),
}

-- Seabed floor Y shared with the client abyss underlay.
local FLOOR_Y = Config.OceanFloorY or -150

-- StormIsland rock specs (dx, cy, dz, sx, sy, sz, rx, ry, rz, color).
-- Chunky angular blocks only: no thin peaks or outer radial crag rings.
local ISLAND_ROCKS = {
	-- Core cluster rising from the sea.
	{ 0.0, 1.8, 0.0, 13.0, 6.0, 11.0, 0, 18, 4, ROCK_PALETTE.Dark },
	{ -1.6, 4.0, -0.5, 5.8, 6.8, 5.4, -8, 22, 12, ROCK_PALETTE.Mid },
	{ 0.9, 6.1, 0.5, 4.8, 4.0, 4.6, -14, 28, -16, ROCK_PALETTE.Mid },
	{ 2.6, 3.2, -1.4, 5.8, 5.8, 5.0, 12, -28, -10, ROCK_PALETTE.Mid },
	{ -5.2, 2.5, 2.4, 5.4, 5.0, 4.8, -10, 35, 16, ROCK_PALETTE.Dark },
	{ 0.2, 2.1, 4.2, 6.2, 4.8, 5.2, 14, -12, 6, ROCK_PALETTE.Dark },
	{ -6.2, 1.4, -3.4, 6.6, 4.2, 5.8, -12, 20, -18, ROCK_PALETTE.Dark },
	{ 6.2, 1.5, -3.6, 7.0, 4.6, 6.0, 16, -22, 12, ROCK_PALETTE.Mid },
	{ 3.4, 1.2, 5.6, 6.0, 4.0, 5.4, 18, -10, -16, ROCK_PALETTE.Dark },
	{ -3.6, 1.1, 5.8, 5.8, 3.8, 5.2, -16, 24, 14, ROCK_PALETTE.Mid },
	-- A few low shore boulders inside the ~12 stud island radius.
	{ 8.4, 1.0, 1.8, 5.4, 3.2, 4.8, -14, 40, 22, ROCK_PALETTE.WetMid },
	{ 0.6, 0.8, 8.2, 4.8, 2.8, 4.4, 10, -18, 8, ROCK_PALETTE.Wet },
	{ 1.8, 0.9, -7.6, 5.2, 3.2, 4.8, 20, 12, -10, ROCK_PALETTE.Dark },
	{ -8.4, 0.7, -0.2, 4.4, 2.6, 4.0, 6, -30, 18, ROCK_PALETTE.Wet },
}

-- Island base blocks (dx, dz, sx, sz, topY, bottomY, rx, ry, rz, color).
-- Chunky rotated pillars overlap each other from the island underside down to
-- the seabed floor at FLOOR_Y (bottoms extend 2-4 studs below the floor plane).
local ISLAND_BASE_ROCKS = {
	{ 0.0, 0.0, 15.5, 13.5, 0.8, -26.0, 4, -14, -6, ROCK_PALETTE.Dark },
	{ -0.8, 0.6, 12.5, 11.5, -17.0, FLOOR_Y - 2, 0, 24, 0, ROCK_PALETTE.Mid },
	{ 0.5, -0.5, 16.0, 14.0, -112.0, FLOOR_Y - 4, 0, -18, 0, ROCK_PALETTE.Dark },
	{ -5.4, 1.6, 8.5, 9.0, -0.5, FLOOR_Y - 2, 0, 38, 0, ROCK_PALETTE.Dark },
	{ 5.0, -2.0, 9.0, 8.0, 0.0, FLOOR_Y - 2, 0, -32, 0, ROCK_PALETTE.WetMid },
}

-- Deterministic offshore outcrops: { key, x, z, width, depth, topY, yaw, color }.
-- Scattered across the play area (45-150 studs from origin), clear of the boat
-- spawn/heading lane and the island shoal center (30,-26).
local ROCK_OUTCROPS = {
	{ "StormOutcrop_01", -22, 44, 8.0, 6.8, 7.5, 18, ROCK_PALETTE.Dark },
	{ "StormOutcrop_02", 32, 32, 10.5, 9.0, 10.0, -24, ROCK_PALETTE.Dark },
	{ "StormOutcrop_03", -10, 62, 7.0, 6.2, 6.5, 42, ROCK_PALETTE.WetMid },
	{ "StormOutcrop_04", -62, 34, 12.0, 10.0, 12.5, 11, ROCK_PALETTE.Dark },
	{ "StormOutcrop_05", 65, 38, 9.0, 8.0, 8.5, -52, ROCK_PALETTE.WetMid },
	{ "StormOutcrop_06", 28, 106, 11.0, 9.5, 11.5, 33, ROCK_PALETTE.Dark },
	{ "StormOutcrop_07", -38, 82, 8.5, 7.2, 7.0, -15, ROCK_PALETTE.WetMid },
	{ "StormOutcrop_08", -82, -47, 10.0, 8.5, 10.5, -38, ROCK_PALETTE.Dark },
	{ "StormOutcrop_09", -115, -4, 7.5, 7.0, 6.5, 64, ROCK_PALETTE.WetMid },
	{ "StormOutcrop_10", 101, -27, 12.5, 10.5, 13.0, -9, ROCK_PALETTE.Dark },
	{ "StormOutcrop_11", 112, -65, 8.8, 7.6, 8.0, 47, ROCK_PALETTE.WetMid },
	{ "StormOutcrop_12", 75, -130, 11.5, 9.8, 11.0, -63, ROCK_PALETTE.Dark },
}

-- StormRevealLandmark: exterior rock/island assets that the lightning client
-- may subtly light during a nearby flash. Only visual exterior assets under
-- WorldRevealVisuals are tagged; cave geometry, ship parts and collision
-- proxies (Workspace.StormRockProxies) are never tagged.
local REVEAL_LANDMARK_TAG = "StormRevealLandmark"

local function tagRevealLandmark(asset: Instance, minDistance: number, maxDistance: number, priority: number, cooldown: number): boolean
	if asset == nil or not (asset:IsA("Model") or asset:IsA("BasePart")) then
		return false
	end
	asset:SetAttribute("RevealMinDistance", minDistance)
	asset:SetAttribute("RevealMaxDistance", maxDistance)
	asset:SetAttribute("RevealPriority", priority)
	asset:SetAttribute("RevealCooldown", cooldown)
	CollectionService:AddTag(asset, REVEAL_LANDMARK_TAG)
	return true
end

local function makeVerticalRock(parent, name, x, z, width, depth, topY, bottomY, rxDeg, yawDeg, rzDeg, color, castShadow)
	local height = topY - bottomY
	local cf = CFrame.new(x, (topY + bottomY) * 0.5, z)
		* CFrame.Angles(math.rad(rxDeg), math.rad(yawDeg), math.rad(rzDeg))
	return makeRockBlock(parent, name, Vector3.new(width, height, depth), cf, color, castShadow)
end

local function buildOutcrop(parentFolder, proxyFolder, index, spec)
	local key = spec[1]
	local x = spec[2]
	local z = spec[3]
	local width = spec[4]
	local depth = spec[5]
	local topY = spec[6]
	local yaw = spec[7]
	local baseColor = spec[8]
	local side = if index % 2 == 0 then 1 else -1

	local model = Instance.new("Model")
	model.Name = key

	-- Seabed foot, main shaft from floor to just above waterline, tilted collar.
	local footTop = -88 + (index % 4) * 6
	makeVerticalRock(model, "BaseFoot", x, z, width * 1.45, depth * 1.45, footTop, FLOOR_Y - 3, 0, yaw + 21, 0, ROCK_PALETTE.Wet, false)

	local shaftTop = 2.5 + (index % 3) * 0.5
	makeVerticalRock(model, "BaseShaft", x, z, width, depth, shaftTop, FLOOR_Y - 2, 0, yaw - 12, 0, baseColor, false)

	local collarH = 36
	local collarY = shaftTop + 0.5 - collarH * 0.5
	local collarCf = CFrame.new(x, collarY, z) * CFrame.Angles(math.rad(4), math.rad(yaw + 27), math.rad(-5))
	makeRockBlock(model, "WaterlineCollar", Vector3.new(width * 1.15, collarH, depth * 1.15), collarCf, ROCK_PALETTE.Mid, true)

	-- Chunky crown blocks above the waterline (no thin spikes).
	local crownBaseY = 0.5
	local crownH = topY - crownBaseY
	local crownOffX = side * width * 0.06
	local crownOffZ = -side * depth * 0.05
	local crownCf = CFrame.new(x + crownOffX, crownBaseY + crownH * 0.5, z + crownOffZ)
		* CFrame.Angles(math.rad(side * (7 + (index % 4) * 2)), math.rad(yaw + 25), math.rad(side * (8 + (index % 3) * 2)))
	local crown = makeRockBlock(model, "Crown", Vector3.new(width * 0.86, crownH, depth * 0.86), crownCf, baseColor, true)
	model.PrimaryPart = crown

	local secondBase = -1.5
	local secondTop = math.max(3.8, topY * 0.68)
	local secondH = secondTop - secondBase
	local secondCf = CFrame.new(x - side * width * 0.38, secondBase + secondH * 0.5, z + side * depth * 0.34)
		* CFrame.Angles(math.rad(-side * (8 + (index % 3) * 2)), math.rad(yaw - 36), math.rad(side * 9))
	makeRockBlock(model, "CrownB", Vector3.new(width * 0.58, secondH, depth * 0.58), secondCf,
		if index % 2 == 0 then ROCK_PALETTE.WetMid else ROCK_PALETTE.Mid, true)

	-- Low shore boulder on the opposite side of the crown cluster.
	local shoreH = 3.6 + (index % 3) * 0.5
	local shoreTop = 2.0 + (index % 2) * 0.6
	local shoreCf = CFrame.new(x + side * width * 0.5, shoreTop - shoreH * 0.5, z - side * depth * 0.42)
		* CFrame.Angles(math.rad(side * 8), math.rad(yaw + 52), math.rad(-side * 8))
	makeRockBlock(model, "ShoreBoulder", Vector3.new(width * 0.58, shoreH, depth * 0.58), shoreCf, ROCK_PALETTE.Wet, false)

	model.Parent = parentFolder
	-- Exterior landmark reveal metadata (subtle lightning-side lighting only).
	tagRevealLandmark(model, 24, 460, 0.55 + math.clamp(topY / 20, 0, 0.5), 10 + (index % 3) * 2)

	-- Surface collision proxies (visual blocks stay non-colliding).
	makeProxy(proxyFolder, "Proxy_" .. key .. "_Body", Vector3.new(width * 1.6, 14, depth * 1.6),
		CFrame.new(x, 1.5, z) * CFrame.Angles(0, math.rad(yaw - 12), 0), key)
	makeProxy(proxyFolder, "Proxy_" .. key .. "_Peak", Vector3.new(width * 0.86, crownH + 2.5, depth * 0.86),
		CFrame.new(x + crownOffX, crownBaseY + crownH * 0.5, z + crownOffZ) * CFrame.Angles(0, math.rad(yaw + 25), 0), key)
end

local function ensureWorldRevealVisuals()
	local visuals = Workspace:FindFirstChild("WorldRevealVisuals")
	if visuals == nil then
		visuals = Instance.new("Folder")
		visuals.Name = "WorldRevealVisuals"
		visuals.Parent = Workspace
	end
	return visuals
end

local function buildRockWorld()
	local visuals = ensureWorldRevealVisuals()
	local oldIslands = visuals:FindFirstChild("ExteriorIslands")
	if oldIslands ~= nil then oldIslands:Destroy() end
	local oldSilhouettes = visuals:FindFirstChild("ExteriorRockSilhouettes")
	if oldSilhouettes ~= nil then oldSilhouettes:Destroy() end
	-- Legacy top-level containers from older builds.
	local oldIsland = Workspace:FindFirstChild("StormIsland")
	if oldIsland ~= nil then oldIsland:Destroy() end
	local oldFormations = Workspace:FindFirstChild("StormRockFormations")
	if oldFormations ~= nil then oldFormations:Destroy() end
	local oldProxies = Workspace:FindFirstChild("StormRockProxies")
	if oldProxies ~= nil then oldProxies:Destroy() end

	-- Invisible simplified collision proxies live separately from the visual
	-- blocks (visual parts: CanCollide/CanTouch/CanQuery = false).
	local proxyFolder = Instance.new("Folder")
	proxyFolder.Name = "StormRockProxies"
	proxyFolder.Parent = Workspace

	-- Visual rocks live under WorldRevealVisuals so the client can hide them
	-- during the cave intro without touching collision.
	local islandsFolder = Instance.new("Folder")
	islandsFolder.Name = "ExteriorIslands"
	islandsFolder.Parent = visuals
	local silhouettesFolder = Instance.new("Folder")
	silhouettesFolder.Name = "ExteriorRockSilhouettes"
	silhouettesFolder.Parent = visuals

	local island = Config.Island
	if island == nil or island.Enabled == false then
		proxyFolder:SetAttribute("RockProxyCount", 0)
		return 0
	end
	local mainX = island.X
	local mainZ = island.Z

	-- Restored StormIsland cluster: 14 anchored, rotated Slate blocks at their
	-- configured offsets (chunky faceted core + low shore boulders).
	local model = Instance.new("Model")
	model.Name = "StormIsland"
	for i, spec in ipairs(ISLAND_ROCKS) do
		local cf = CFrame.new(mainX + spec[1], spec[2], mainZ + spec[3])
			* CFrame.Angles(math.rad(spec[7]), math.rad(spec[8]), math.rad(spec[9]))
		local size = Vector3.new(spec[4], spec[5], spec[6])
		local part = makeRockBlock(model, "Rock_" .. tostring(i), size, cf, spec[10], spec[5] > 4.5)
		if i == 1 then
			model.PrimaryPart = part
		end
	end

	-- Dark slate base pillars connecting the island underside to the seabed.
	for i, spec in ipairs(ISLAND_BASE_ROCKS) do
		makeVerticalRock(model, "Base_" .. tostring(i), mainX + spec[1], mainZ + spec[2],
			spec[3], spec[4], spec[5], spec[6], spec[7], spec[8], spec[9], spec[10], false)
	end

	-- Simple convex collision proxies approximating the original cluster:
	-- footprint ~25 x 22 studs, rotated peak top ~10.2 studs above sea level.
	makeProxy(proxyFolder, "Proxy_StormIslandMain_Base", Vector3.new(22, 8, 20), CFrame.new(mainX, 1, mainZ), "StormIslandMain")
	makeProxy(proxyFolder, "Proxy_StormIslandMain_Peak", Vector3.new(7, 7, 6), CFrame.new(mainX - 2.4, 6.5, mainZ + 0.1), "StormIslandMain")
	makeProxy(proxyFolder, "Proxy_StormIslandMain_Shoulder", Vector3.new(10, 4, 10), CFrame.new(mainX + 6.5, 2, mainZ - 2), "StormIslandMain")

	model.Parent = islandsFolder
	tagRevealLandmark(model, 36, 540, 1.0, 14)

	-- Deterministic offshore rock outcrops scattered around the play area.
	for i, spec in ipairs(ROCK_OUTCROPS) do
		buildOutcrop(silhouettesFolder, proxyFolder, i, spec)
	end

	local proxyCount = 3 + #ROCK_OUTCROPS * 2
	proxyFolder:SetAttribute("RockProxyCount", proxyCount)
	visuals:SetAttribute("RevealLandmarkCount", 1 + #ROCK_OUTCROPS)
	return proxyCount
end

-- Boot ------------------------------------------------------------------------
local proxyCount = buildRockWorld() or 0

local debugFolder = Workspace:FindFirstChild("PoolDebug")
if debugFolder == nil then
	debugFolder = Instance.new("Folder")
	debugFolder.Name = "PoolDebug"
	debugFolder.Parent = Workspace
end
debugFolder:SetAttribute("OceanPreset", currentPreset)
debugFolder:SetAttribute("RockProxies", proxyCount)
debugFolder:SetAttribute("RockProxyCount", proxyCount)
print(string.format("[StormOceanServer] rock world built: %d collision proxies, preset=%s", proxyCount, currentPreset))
