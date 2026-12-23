--!nonstrict
--[[
StormOceanServer - authoritative storm-sea gameplay server.

- Shares StormWaveSet (4-band storm spectrum + rogue packet + island bathymetry)
  with client renderer/swimming/VFX and exposes StormOceanVerify for height
  parity checks.
- Builds StormIsland from anchored, rotated Slate rock blocks (chunky core
  cluster plus shore boulders) on dark slate base pillars reaching the seabed,
  plus deterministic offshore slate outcrops and simple invisible collision
  proxies under StormRockProxies.
- Builds StormBoat with 8 hull sample Attachments, each with its own VectorForce
  (spring + damping at the sample point) plus a mild stability Torque, ballast,
  server ownership, safety reset, and slam events for client wake/splash VFX.
- Relays preset changes (calm / normal / stormy) to all clients.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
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
local boatImpact = ensure(ReplicatedStorage, "RemoteEvent", "StormBoatImpact")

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
	presetChanged:FireAllClients(presetName)
	print("[StormOceanServer] preset -> " .. presetName)
end)
Players.PlayerRemoving:Connect(function(player)
	lastRequest[player] = nil
end)

-- Small part helpers ----------------------------------------------------------
local function makePart(parent, name, size, cframe, color, material, shape, canCollide)
	local p = Instance.new("Part")
	p.Name = name
	p.Size = size
	p.CFrame = cframe
	p.Color = color
	p.Material = material or Enum.Material.Slate
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	p.CanCollide = if canCollide == nil then true else canCollide
	if shape ~= nil then
		p.Shape = shape
	end
	p.Parent = parent
	return p
end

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

	-- Surface collision proxies (visual blocks stay non-colliding).
	makeProxy(proxyFolder, "Proxy_" .. key .. "_Body", Vector3.new(width * 1.6, 14, depth * 1.6),
		CFrame.new(x, 1.5, z) * CFrame.Angles(0, math.rad(yaw - 12), 0), key)
	makeProxy(proxyFolder, "Proxy_" .. key .. "_Peak", Vector3.new(width * 0.86, crownH + 2.5, depth * 0.86),
		CFrame.new(x + crownOffX, crownBaseY + crownH * 0.5, z + crownOffZ) * CFrame.Angles(0, math.rad(yaw + 25), 0), key)
end

local function buildRockWorld()
	local oldIsland = Workspace:FindFirstChild("StormIsland")
	if oldIsland ~= nil then oldIsland:Destroy() end
	local oldFormations = Workspace:FindFirstChild("StormRockFormations")
	if oldFormations ~= nil then oldFormations:Destroy() end
	local oldProxies = Workspace:FindFirstChild("StormRockProxies")
	if oldProxies ~= nil then oldProxies:Destroy() end
	local island = Config.Island
	if island == nil or island.Enabled == false then
		return
	end
	local mainX = island.X
	local mainZ = island.Z

	-- Invisible simplified collision proxies live separately from the visual
	-- blocks (visual parts: CanCollide/CanTouch/CanQuery = false).
	local proxyFolder = Instance.new("Folder")
	proxyFolder.Name = "StormRockProxies"
	proxyFolder.Parent = Workspace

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

	model.Parent = Workspace

	-- Deterministic offshore rock outcrops scattered around the play area.
	local formationsFolder = Instance.new("Folder")
	formationsFolder.Name = "StormRockFormations"
	formationsFolder.Parent = Workspace
	for i, spec in ipairs(ROCK_OUTCROPS) do
		buildOutcrop(formationsFolder, proxyFolder, i, spec)
	end
end

-- Storm boat ------------------------------------------------------------------
local function stormPalette()
	return {
		Hull = Color3.fromRGB(30, 46, 56),
		HullDark = Color3.fromRGB(20, 32, 40),
		Trim = Color3.fromRGB(196, 208, 214),
		Deck = Color3.fromRGB(92, 78, 62),
		Sail = Color3.fromRGB(202, 212, 218),
		SailBand = Color3.fromRGB(96, 124, 138),
		Lantern = Color3.fromRGB(255, 205, 138),
	}
end

local function buildBoat()
	local old = Workspace:FindFirstChild("StormBoat")
	if old ~= nil then
		old:Destroy()
	end
	local pal = stormPalette()
	local model = Instance.new("Model")
	model.Name = "StormBoat"

	local spawnX, spawnZ = -17.0, 3.0
	local now = Workspace:GetServerTimeNow()
	local spawnY = OceanWaves.getHeight(waveSet, spawnX, spawnZ, now) + 0.35
	local yaw = math.rad(22)
	local baseCF = CFrame.new(spawnX, spawnY, spawnZ) * CFrame.Angles(0, yaw, 0)

	local root = makePart(model, "Hull", Vector3.new(8.4, 1.8, 3.7), baseCF, pal.Hull, Enum.Material.SmoothPlastic, nil, true)
	root.CustomPhysicalProperties = PhysicalProperties.new(0.48, 0.25, 0.35, 1, 1)

	local function welded(name, size, offsetCF, color, material, shape, canCollide, density)
		local p = makePart(model, name, size, baseCF * offsetCF, color, material, shape, canCollide)
		if density ~= nil then
			p.CustomPhysicalProperties = PhysicalProperties.new(density, 0.3, 0.4, 1, 1)
		end
		local w = Instance.new("WeldConstraint")
		w.Name = "Weld_" .. name
		w.Part0 = root
		w.Part1 = p
		w.Parent = root
		return p
	end

	welded("TrimLeft", Vector3.new(8.7, 0.34, 0.32), CFrame.new(0, 0.62, -1.72), pal.Trim)
	welded("TrimRight", Vector3.new(8.7, 0.34, 0.32), CFrame.new(0, 0.62, 1.72), pal.Trim)
	welded("TrimBow", Vector3.new(0.34, 0.34, 3.6), CFrame.new(4.05, 0.62, 0), pal.Trim)
	welded("Deck", Vector3.new(7.7, 0.22, 3.05), CFrame.new(0, 0.98, 0), pal.Deck)
	welded("BowL", Vector3.new(2.7, 1.8, 0.34), CFrame.new(5.15, 0.0, -0.86) * CFrame.Angles(0, math.rad(-28), 0), pal.HullDark)
	welded("BowR", Vector3.new(2.7, 1.8, 0.34), CFrame.new(5.15, 0.0, 0.86) * CFrame.Angles(0, math.rad(28), 0), pal.HullDark)
	welded("BowDeck", Vector3.new(2.0, 0.2, 1.4), CFrame.new(4.7, 0.98, 0), pal.Deck)
	welded("Mast", Vector3.new(0.3, 6.2, 0.3), CFrame.new(-0.4, 4.0, 0), Color3.fromRGB(58, 46, 42), Enum.Material.SmoothPlastic, nil, false, 0.5)
	welded("SailMain", Vector3.new(0.16, 4.4, 2.7), CFrame.new(0.9, 4.4, 0.0) * CFrame.Angles(0, 0, math.rad(-4)), pal.Sail, Enum.Material.SmoothPlastic, nil, false, 0.18)
	welded("SailBand", Vector3.new(0.20, 0.55, 2.74), CFrame.new(0.66, 3.9, 0.0) * CFrame.Angles(0, 0, math.rad(-4)), pal.SailBand, Enum.Material.SmoothPlastic, nil, false, 0.18)
	welded("SailJib", Vector3.new(0.14, 2.9, 1.7), CFrame.new(3.1, 2.9, 0.0) * CFrame.Angles(0, 0, math.rad(-10)), pal.Sail, Enum.Material.SmoothPlastic, nil, false, 0.18)
	local lantern = welded("BowLantern", Vector3.new(0.45, 0.45, 0.45), CFrame.new(4.85, 1.75, 0), pal.Lantern, Enum.Material.Neon, Enum.PartType.Ball, false, 0.2)
	local light = Instance.new("PointLight")
	light.Color = pal.Lantern
	light.Brightness = 1.6
	light.Range = 16
	light.Parent = lantern

	-- Invisible ballast below hull lowers center of mass.
	welded("Ballast", Vector3.new(5.2, 0.75, 2.1), CFrame.new(0, -1.75, 0), Color3.fromRGB(16, 24, 32), Enum.Material.SmoothPlastic, nil, false, 3.0).Transparency = 1

	local torqueAttachment = Instance.new("Attachment")
	torqueAttachment.Name = "TorqueAttachment"
	torqueAttachment.Position = Vector3.zero
	torqueAttachment.Parent = root

	local torque = Instance.new("Torque")
	torque.Name = "BuoyancyTorque"
	torque.Attachment0 = torqueAttachment
	torque.RelativeTo = Enum.ActuatorRelativeTo.World
	torque.Torque = Vector3.zero
	torque.Parent = root

	local heaveAttachment = Instance.new("Attachment")
	heaveAttachment.Name = "HeaveServoAttachment"
	heaveAttachment.Position = Vector3.zero
	heaveAttachment.Parent = root

	local heaveForce = Instance.new("VectorForce")
	heaveForce.Name = "HeaveServoForce"
	heaveForce.Attachment0 = heaveAttachment
	heaveForce.RelativeTo = Enum.ActuatorRelativeTo.World
	heaveForce.ApplyAtCenterOfMass = true
	heaveForce.Force = Vector3.zero
	heaveForce.Parent = root

	model.PrimaryPart = root
	model.WorldPivot = baseCF
	model.Parent = Workspace

	local mass = 0
	for _, c in ipairs(model:GetChildren()) do
		if c:IsA("BasePart") then
			mass += c:GetMass()
		end
	end
	mass = math.max(mass, 10)

	-- 8 hull sample points (4 corners, 2 midship, bow, stern).  Each gets its
	-- own Attachment + VectorForce so force is applied at the sample location.
	local samplePositions = {
		Vector3.new(-2.9, -0.82, -1.35),
		Vector3.new(2.9, -0.82, -1.35),
		Vector3.new(-2.9, -0.82, 1.35),
		Vector3.new(2.9, -0.82, 1.35),
		Vector3.new(0.0, -0.86, -1.55),
		Vector3.new(0.0, -0.86, 1.55),
		Vector3.new(-3.9, -0.74, 0.0),
		Vector3.new(3.9, -0.74, 0.0),
	}
	local samples = {}
	local sampleForces = {}
	local prevDepth = {}
	local sumSampleY = 0
	for i = 1, #samplePositions do
		local localP = samplePositions[i]
		sumSampleY += localP.Y
		prevDepth[i] = 0
		samples[i] = localP
		local att = Instance.new("Attachment")
		att.Name = "BuoySample_" .. tostring(i)
		att.Position = localP
		att.Parent = root
		local vf = Instance.new("VectorForce")
		vf.Name = "SampleBuoyForce_" .. tostring(i)
		vf.Attachment0 = att
		vf.RelativeTo = Enum.ActuatorRelativeTo.World
		vf.ApplyAtCenterOfMass = false
		vf.Force = Vector3.zero
		vf.Parent = root
		sampleForces[i] = vf
	end
	local avgSampleY = sumSampleY / #samples

	return {
		model = model,
		root = root,
		sampleForces = sampleForces,
		torque = torque,
		heaveForce = heaveForce,
		mass = mass,
		baseCF = baseCF,
		restDepth = 0.95,
		avgSampleY = avgSampleY,
		samples = samples,
		prevDepth = prevDepth,
		lastSurface = spawnY,
		lastBoatY = spawnY,
		lastError = 0,
		lastTargetOffset = 0.13,
		lastSlamAt = 0,
		lastSampleErr = 0,
	}
end

buildRockWorld()
local boat = buildBoat()

-- Server keeps authoritative simulation ownership of the buoyant boat so
-- VectorForce updates drive the same assembly for every client.
local function releaseOwnership()
	if boat ~= nil and boat.root ~= nil and boat.root.Parent ~= nil then
		pcall(function()
			boat.root:SetNetworkOwner(nil)
		end)
	end
end
releaseOwnership()

-- Buoyancy loop ---------------------------------------------------------------
local GRAVITY = Workspace.Gravity
local WATERLINE_DRAG = 1.25

local function updateBuoyancy()
	if boat == nil or boat.root == nil or boat.root.Parent == nil then return end
	local root = boat.root
	local cf = root.CFrame
	local rootPos = cf.Position
	local comWorld = root.AssemblyCenterOfMass
	local linVel = root.AssemblyLinearVelocity
	local angVel = root.AssemblyAngularVelocity
	local mass = boat.mass
	local t = Workspace:GetServerTimeNow()
	local restDepth = boat.restDepth
	local nSamples = #boat.samples
	local k = mass * GRAVITY / (nSamples * restDepth)
	local c = 0.50 * math.sqrt(k * mass) -- total heave ratio zeta ~ 0.71
	local dragPerPoint = mass * WATERLINE_DRAG / nSamples
	local mg = mass * GRAVITY
	local perPointMaxV = (mg / nSamples) * 3.2
	local perPointMaxH = (mg / nSamples) * 1.6

	local netTorque = Vector3.zero
	local sumSurfaceY = 0
	local sumSampleOffsetY = 0
	local minX, maxX = math.huge, -math.huge
	local minZ, maxZ = math.huge, -math.huge
	local maxPen = 0
	local maxSampleErr = 0

	for i = 1, nSamples do
		local localP = boat.samples[i]
		local offsetWorld = cf:VectorToWorldSpace(localP)
		local worldP = rootPos + offsetWorld
		sumSampleOffsetY += offsetWorld.Y
		local surfaceY = OceanWaves.getHeight(waveSet, worldP.X, worldP.Z, t)
		sumSurfaceY += surfaceY
		local r = worldP - comWorld
		minX = math.min(minX, worldP.X)
		maxX = math.max(maxX, worldP.X)
		minZ = math.min(minZ, worldP.Z)
		maxZ = math.max(maxZ, worldP.Z)

		local depth = surfaceY - worldP.Y
		local sampleErr = math.abs(depth - restDepth)
		if depth > -0.25 and sampleErr > maxSampleErr then
			maxSampleErr = sampleErr
		end
		local f = Vector3.zero
		if depth > -0.25 then
			local submerged = math.clamp((depth + 0.25) / 0.30, 0, 1)
			local pointVel = linVel + angVel:Cross(r)
			local spring = if depth > 0 then k * depth else 0
			local damp = -c * pointVel.Y
			local fy = math.clamp((spring + damp) * submerged, -perPointMaxV, perPointMaxV)
			local drag = Vector3.new(-dragPerPoint * pointVel.X, 0, -dragPerPoint * pointVel.Z) * submerged
			local hx = math.clamp(drag.X, -perPointMaxH, perPointMaxH)
			local hz = math.clamp(drag.Z, -perPointMaxH, perPointMaxH)
			-- Horizontal drag is applied at the hull attachment; vertical sample
			-- buoyancy is converted to torque and the heave servo owns vertical motion.
			f = Vector3.new(hx, 0, hz)
			netTorque += r:Cross(Vector3.new(0, fy, 0))
			-- Slam detection: water rising fast into hull while boat descends.
			local rise = surfaceY - (boat.lastSurface or surfaceY)
			if rise > 0.25 and pointVel.Y < -2.5 then
				maxPen = math.max(maxPen, rise * math.abs(pointVel.Y))
			end
		elseif depth > -1.2 then
			-- Soft entry lead-in just above the surface (prevents hard slaps).
			local pointVel = linVel + angVel:Cross(r)
			local kSoft = (mg / nSamples) / 1.2
			local f0 = math.clamp(-kSoft * depth - c * pointVel.Y * 0.5, 0, perPointMaxV * 0.6)
			netTorque += r:Cross(Vector3.new(0, f0, 0))
		end
		boat.sampleForces[i].Force = f
		boat.prevDepth[i] = depth
	end

	local halfX = math.max(0.5, (maxX - minX) * 0.5)
	local halfZ = math.max(0.5, (maxZ - minZ) * 0.5)
	local slopeX = (OceanWaves.getHeight(waveSet, maxX, (minZ + maxZ) * 0.5, t)
		- OceanWaves.getHeight(waveSet, minX, (minZ + maxZ) * 0.5, t)) / (2 * halfX)
	local slopeZ = (OceanWaves.getHeight(waveSet, (minX + maxX) * 0.5, maxZ, t)
		- OceanWaves.getHeight(waveSet, (minX + maxX) * 0.5, minZ, t)) / (2 * halfZ)
	local surfNormal = Vector3.new(-slopeX, 1, -slopeZ).Unit

	-- Mild righting/damping assist on top of the 8 sample torques.
	local upAxis = cf.UpVector:Cross(surfNormal)
	netTorque += upAxis * (mass * 2.2)
	netTorque -= angVel * (mass * 8.0)
	local maxTorque = mass * 42.0
	if netTorque.Magnitude > maxTorque then
		netTorque = netTorque.Unit * maxTorque
	end
	boat.torque.Torque = netTorque

	-- Exact heave target for the current hull orientation: average sample depth
	-- must equal restDepth even when the boat pitches/rolls on steep swells.
	local avgSurfaceNow = sumSurfaceY / nSamples
	local avgOffsetY = sumSampleOffsetY / nSamples
	local targetRootY = avgSurfaceNow - restDepth - avgOffsetY
	local servoW = 14.0
	local servoZeta = 1.0
	local correctionY = mass * (servoW * servoW * (targetRootY - rootPos.Y) - 2.0 * servoZeta * servoW * linVel.Y)
	local maxCorrection = mg * 2.0
	if correctionY > maxCorrection then correctionY = maxCorrection elseif correctionY < -maxCorrection then correctionY = -maxCorrection end
	local heaveTotal = math.clamp(mg + correctionY, 0, mg * 3.0)
	boat.heaveForce.Force = Vector3.new(0, heaveTotal, 0)
	boat.lastHeaveForce = heaveTotal

	local speed = linVel.Magnitude
	if rootPos.Y < -120 or rootPos.Y > 150 or speed > 130 or speed ~= speed then
		local surf = OceanWaves.getHeight(waveSet, boat.baseCF.Position.X, boat.baseCF.Position.Z, t)
		root.CFrame = CFrame.new(boat.baseCF.Position.X, surf + 0.2, boat.baseCF.Position.Z) * boat.baseCF.Rotation
		root.AssemblyLinearVelocity = Vector3.zero
		root.AssemblyAngularVelocity = Vector3.zero
		for i = 1, nSamples do boat.sampleForces[i].Force = Vector3.zero end
		boat.heaveForce.Force = Vector3.zero
	end

	local avgSurface = avgSurfaceNow
	boat.lastSurface = avgSurface
	boat.lastBoatY = rootPos.Y
	-- Mean sample submergence = restDepth at equilibrium.
	boat.lastTargetOffset = -restDepth - avgOffsetY
	boat.lastError = math.abs((avgSurface - (rootPos.Y + avgOffsetY)) - restDepth)
	boat.lastSampleErr = maxSampleErr

	if maxPen > 1.6 and t - boat.lastSlamAt > 0.35 then
		boat.lastSlamAt = t
		boatImpact:FireAllClients(rootPos, math.clamp(maxPen * 0.12, 0.4, 2.2))
	end
end

local debugFolder = Workspace:FindFirstChild("PoolDebug")
if debugFolder == nil then
	debugFolder = Instance.new("Folder")
	debugFolder.Name = "PoolDebug"
	debugFolder.Parent = Workspace
end

local dbgAccum = 0
RunService.Heartbeat:Connect(function(dt)
	updateBuoyancy()
	dbgAccum += dt
	if dbgAccum >= 0.15 and boat ~= nil then
		dbgAccum = 0
		debugFolder:SetAttribute("BoatSurfaceY", boat.lastSurface)
		debugFolder:SetAttribute("BoatRootY", boat.lastBoatY)
		debugFolder:SetAttribute("BoatOffset", boat.lastBoatY - boat.lastSurface)
		debugFolder:SetAttribute("BoatTargetOffset", boat.lastTargetOffset)
		debugFolder:SetAttribute("BoatHeightError", boat.lastError)
		debugFolder:SetAttribute("BoatSamples", #boat.samples)
		debugFolder:SetAttribute("BoatSampleErr", boat.lastSampleErr)
		debugFolder:SetAttribute("BoatHeaveForce", boat.lastHeaveForce)
		debugFolder:SetAttribute("OceanPreset", currentPreset)
	end
end)
