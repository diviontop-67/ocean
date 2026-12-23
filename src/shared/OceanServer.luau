--!nonstrict
-- OceanServer - server-side sea math, stylized boat with spring-damper buoyancy
-- (VectorForce + Torque from 4 hull sample points, invisible low ballast),
-- network ownership, and deterministic height verification remotes.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local sharedFolder = ReplicatedStorage:WaitForChild("OceanShared", 30)
if sharedFolder == nil then
	warn("[OceanServer] OceanShared not found")
	return
end
local OceanWaves = require(sharedFolder:WaitForChild("OceanWaves"))
local OceanConfig = require(sharedFolder:WaitForChild("OceanConfig"))

local DEFAULT_PRESET = "stormy"
local function buildWaveSet(presetName)
	local presetDef = OceanConfig.Presets[presetName] or OceanConfig.Presets.stormy
	local overrides = {}
	for k, v in pairs(presetDef.waveOverrides or {}) do
		overrides[k] = v
	end
	overrides.seed = OceanConfig.Seed
	overrides.windDirection = OceanConfig.WindDirection
	overrides.windSpeed = OceanConfig.WindSpeed
	overrides.waveCount = OceanConfig.WaveCount
	overrides.seaDepth = OceanConfig.SeaDepth
	overrides.depthFunction = OceanConfig.DepthAt
	overrides.shoalTransition = OceanConfig.ShoalTransition or 0.45
	return OceanWaves.createWaveSet(presetDef.wavePreset, overrides)
end

local currentPresetName = DEFAULT_PRESET
local waveSet = buildWaveSet(currentPresetName)

-- Remotes ---------------------------------------------------------------------
local presetEvent = ReplicatedStorage:FindFirstChild("OceanPresetChanged")
if presetEvent == nil then
	presetEvent = Instance.new("RemoteEvent")
	presetEvent.Name = "OceanPresetChanged"
	presetEvent.Parent = ReplicatedStorage
end
local verifyFunc = ReplicatedStorage:FindFirstChild("OceanVerify")
if verifyFunc == nil then
	verifyFunc = Instance.new("RemoteFunction")
	verifyFunc.Name = "OceanVerify"
	verifyFunc.Parent = ReplicatedStorage
end
local VALID_PRESETS = { calm = true, normal = true, stormy = true }
local lastPresetRequest = {}
presetEvent.OnServerEvent:Connect(function(player, presetName)
	if type(presetName) ~= "string" or not VALID_PRESETS[presetName] then
		return
	end
	local now = os.clock()
	if lastPresetRequest[player] ~= nil and now - lastPresetRequest[player] < 0.25 then
		return
	end
	lastPresetRequest[player] = now
	if presetName ~= currentPresetName then
		currentPresetName = presetName
		waveSet = buildWaveSet(presetName)
		print("[OceanServer] preset -> " .. presetName)
	end
end)
Players.PlayerRemoving:Connect(function(player)
	lastPresetRequest[player] = nil
end)

verifyFunc.OnServerInvoke = function(_player, x, z)
	if type(x) ~= "number" or type(z) ~= "number" then
		return { ok = false }
	end
	if x ~= x or z ~= z or math.abs(x) > 10000 or math.abs(z) > 10000 then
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
		preset = currentPresetName,
	}
end

-- Boat ------------------------------------------------------------------------
local function makePart(parent, name, size, cframe, color, material, shape, canCollide)
	local p = Instance.new("Part")
	p.Name = name
	p.Anchored = false
	p.Size = size
	p.CFrame = cframe
	p.Color = color
	p.Material = material or Enum.Material.SmoothPlastic
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	p.CastShadow = true
	p.CanCollide = if canCollide == nil then true else canCollide
	if shape ~= nil then
		p.Shape = shape
	end
	p.Parent = parent
	return p
end

local function buildBoat()
	local old = Workspace:FindFirstChild("OceanBoat")
	if old ~= nil then
		old:Destroy()
	end
	local palette = OceanConfig.Palette
	local model = Instance.new("Model")
	model.Name = "OceanBoat"

	local spawnX, spawnZ = 9.0, -4.0
	local spawnY = OceanWaves.getHeight(waveSet, spawnX, spawnZ, Workspace:GetServerTimeNow())
	local spawnPos = Vector3.new(spawnX, spawnY, spawnZ)
	local yaw = 0.22
	local baseCF = CFrame.new(spawnPos) * CFrame.Angles(0, yaw, 0)

	-- Root hull
	local root = makePart(model, "Hull", Vector3.new(8.4, 1.8, 3.7), baseCF, palette.DeepBlue, Enum.Material.SmoothPlastic, nil, true)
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

	-- White gunwale trim + wood deck
	welded("TrimLeft", Vector3.new(8.7, 0.34, 0.32), CFrame.new(0, 0.62, -1.72), palette.FoamWhite)
	welded("TrimRight", Vector3.new(8.7, 0.34, 0.32), CFrame.new(0, 0.62, 1.72), palette.FoamWhite)
	welded("TrimBow", Vector3.new(0.34, 0.34, 3.6), CFrame.new(4.05, 0.62, 0), palette.FoamWhite)
	welded("Deck", Vector3.new(7.7, 0.22, 3.05), CFrame.new(0, 0.98, 0), Color3.fromRGB(216, 197, 152))

	-- Stylized pointed bow (two angled panels meeting at front)
	welded("BowL", Vector3.new(2.7, 1.8, 0.34), CFrame.new(5.15, 0.0, -0.86) * CFrame.Angles(0, math.rad(-28), 0), palette.MidBlue)
	welded("BowR", Vector3.new(2.7, 1.8, 0.34), CFrame.new(5.15, 0.0, 0.86) * CFrame.Angles(0, math.rad(28), 0), palette.MidBlue)
	welded("BowDeck", Vector3.new(2.0, 0.2, 1.4), CFrame.new(4.7, 0.98, 0), Color3.fromRGB(216, 197, 152))

	-- Mast + stylized sail + lantern
	welded("Mast", Vector3.new(0.3, 6.2, 0.3), CFrame.new(-0.4, 4.0, 0), Color3.fromRGB(64, 48, 46), Enum.Material.SmoothPlastic, nil, false, 0.5)
	welded("SailMain", Vector3.new(0.16, 4.4, 2.7), CFrame.new(0.9, 4.4, 0.0) * CFrame.Angles(0, 0, math.rad(-4)), palette.FoamWhite, Enum.Material.SmoothPlastic, nil, false, 0.18)
	welded("SailBand", Vector3.new(0.20, 0.55, 2.74), CFrame.new(0.66, 3.9, 0.0) * CFrame.Angles(0, 0, math.rad(-4)), palette.SkyCyan, Enum.Material.SmoothPlastic, nil, false, 0.18)
	welded("SailJib", Vector3.new(0.14, 2.9, 1.7), CFrame.new(3.1, 2.9, 0.0) * CFrame.Angles(0, 0, math.rad(-10)), palette.LightCyan, Enum.Material.SmoothPlastic, nil, false, 0.18)
	local lantern = welded("BowLantern", Vector3.new(0.45, 0.45, 0.45), CFrame.new(4.85, 1.75, 0), palette.MintPale, Enum.Material.Neon, Enum.PartType.Ball, false, 0.2)
	local light = Instance.new("PointLight")
	light.Color = palette.MintPale
	light.Brightness = 2.0
	light.Range = 16
	light.Parent = lantern

	-- Invisible ballast part below the hull lowers the centre of mass.
	welded("Ballast", Vector3.new(5.2, 0.75, 2.1), CFrame.new(0, -1.75, 0), Color3.fromRGB(20, 30, 50), Enum.Material.SmoothPlastic, nil, false, 3.0).Transparency = 1

	-- Attachments for forces
	local forceAttachment = Instance.new("Attachment")
	forceAttachment.Name = "ForceAttachment"
	forceAttachment.Position = Vector3.zero
	forceAttachment.Parent = root

	local vectorForce = Instance.new("VectorForce")
	vectorForce.Name = "BuoyancyForce"
	vectorForce.Attachment0 = forceAttachment
	vectorForce.RelativeTo = Enum.ActuatorRelativeTo.World
	vectorForce.ApplyAtCenterOfMass = true
	vectorForce.Force = Vector3.zero
	vectorForce.Parent = root

	local torque = Instance.new("Torque")
	torque.Name = "BuoyancyTorque"
	torque.Attachment0 = forceAttachment
	torque.RelativeTo = Enum.ActuatorRelativeTo.World
	torque.Torque = Vector3.zero
	torque.Parent = root

	model.PrimaryPart = root
	model.WorldPivot = baseCF
	model.Parent = Workspace

	-- Total mass estimate for spring/damper tuning (sum of welded parts).
	local mass = 0
	for _, c in ipairs(model:GetChildren()) do
		if c:IsA("BasePart") then
			mass += c:GetMass()
		end
	end
	mass = math.max(mass, 10)

	return {
		model = model,
		root = root,
		vectorForce = vectorForce,
		torque = torque,
		mass = mass,
		baseCF = baseCF,
		restDepth = 0.95,
		samples = {
			Vector3.new(-2.9, -0.82, -1.35),
			Vector3.new(2.9, -0.82, -1.35),
			Vector3.new(-2.9, -0.82, 1.35),
			Vector3.new(2.9, -0.82, 1.35),
		},
		lastError = 0,
		lastSurface = 0,
		lastBoatY = spawnPos.Y,
	}
end

local boat = buildBoat()

-- Network ownership: let a player own the boat assembly for smooth local response.
local function assignOwnership(player)
	if boat == nil or boat.root == nil or boat.root.Parent == nil then
		return
	end
	pcall(function()
		boat.root:SetNetworkOwner(player)
	end)
end
local function onCharacter(player)
	task.wait(0.25)
	assignOwnership(player)
end
Players.PlayerAdded:Connect(function(player)
	player.CharacterAdded:Connect(function()
		onCharacter(player)
	end)
	if player.Character ~= nil then
		onCharacter(player)
	end
end)
for _, player in ipairs(Players:GetPlayers()) do
	onCharacter(player)
end

-- Buoyancy loop ---------------------------------------------------------------
local GRAVITY = Workspace.Gravity
local WATERLINE_DRAG = 1.25

local function updateBuoyancy(dt)
	if boat == nil or boat.root == nil or boat.root.Parent == nil then
		return
	end
	local root = boat.root
	local cf = root.CFrame
	local rootPos = cf.Position
	local comWorld = root.AssemblyCenterOfMass
	local linVel = root.AssemblyLinearVelocity
	local angVel = root.AssemblyAngularVelocity
	local mass = boat.mass
	local t = Workspace:GetServerTimeNow()

	local restDepth = boat.restDepth
	local k = mass * GRAVITY / (4 * restDepth)
	local c = 0.82 * math.sqrt(k * mass) -- per-point vertical damping (near critical)
	local dragPerPoint = mass * WATERLINE_DRAG * 0.25

	local netForce = Vector3.zero
	local netTorque = Vector3.zero

	local sumSurfaceY = 0
	local minX, maxX = math.huge, -math.huge
	local minZ, maxZ = math.huge, -math.huge
	local sumWeightedY = 0

	for i = 1, #boat.samples do
		local localP = boat.samples[i]
		local worldP = cf:PointToWorldSpace(localP)
		local surfaceY = OceanWaves.getHeight(waveSet, worldP.X, worldP.Z, t)
		sumSurfaceY += surfaceY
		local r = worldP - comWorld
		minX = math.min(minX, worldP.X)
		maxX = math.max(maxX, worldP.X)
		minZ = math.min(minZ, worldP.Z)
		maxZ = math.max(maxZ, worldP.Z)
		sumWeightedY += surfaceY * r.X * 0.25 + surfaceY * r.Z * 0.25

		local depth = surfaceY - worldP.Y
		if depth > -0.25 then
			local submerged = math.clamp((depth + 0.25) / 0.30, 0, 1)
			local pointVel = linVel + angVel:Cross(r)
			local spring = if depth > 0 then k * depth else 0
			local damp = -c * pointVel.Y
			local fy = (spring + damp) * submerged
			local drag = Vector3.new(-dragPerPoint * pointVel.X, 0, -dragPerPoint * pointVel.Z) * submerged
			local f = drag + Vector3.new(0, fy, 0)
			netForce += f
			netTorque += r:Cross(f)
		end
	end

	-- Surface slope normal (from the four height samples) to stabilize pitch/roll.
	local halfX = math.max(0.5, (maxX - minX) * 0.5)
	local halfZ = math.max(0.5, (maxZ - minZ) * 0.5)
	local slopeX = (OceanWaves.getHeight(waveSet, maxX, (minZ + maxZ) * 0.5, t)
		- OceanWaves.getHeight(waveSet, minX, (minZ + maxZ) * 0.5, t)) / (2 * halfX)
	local slopeZ = (OceanWaves.getHeight(waveSet, (minX + maxX) * 0.5, maxZ, t)
		- OceanWaves.getHeight(waveSet, (minX + maxX) * 0.5, minZ, t)) / (2 * halfZ)
	local surfNormal = Vector3.new(-slopeX, 1, -slopeZ).Unit
	local mg = mass * GRAVITY
	-- Engine gravity adds -mg automatically. Cap our added force so the boat
	-- never launches out of the sea (net upward accel limited to 0.35 g) while
	-- still allowing strong downward/upward water drag when it moves fast.
	local maxUp = mg * 2.2
	local maxDown = mg * 2.0
	if netForce.Y > maxUp then
		netForce = Vector3.new(netForce.X, maxUp, netForce.Z)
	elseif netForce.Y < -maxDown then
		netForce = Vector3.new(netForce.X, -maxDown, netForce.Z)
	end
	local maxHorizontal = mg * 1.2
	local horizMag = math.sqrt(netForce.X * netForce.X + netForce.Z * netForce.Z)
	if horizMag > maxHorizontal then
		local scaleH = maxHorizontal / horizMag
		netForce = Vector3.new(netForce.X * scaleH, netForce.Y, netForce.Z * scaleH)
	end

	local upAxis = cf.UpVector:Cross(surfNormal)
	netTorque += upAxis * (mass * 10.0)

	-- Angular damping
	local angDamp = mass * 10.0
	netTorque -= angVel * angDamp

	local maxTorque = mass * 32.0
	if netTorque.Magnitude > maxTorque then
		netTorque = netTorque.Unit * maxTorque
	end
	boat.vectorForce.Force = netForce
	boat.torque.Torque = netTorque

	-- Safety reset if the boat falls out of the world or becomes unstable.
	local speed = linVel.Magnitude
	if rootPos.Y < -60 or rootPos.Y > 80 or speed > 90 or speed ~= speed then
		local now = Workspace:GetServerTimeNow()
		local surf = OceanWaves.getHeight(waveSet, boat.baseCF.Position.X, boat.baseCF.Position.Z, now)
		root.CFrame = CFrame.new(boat.baseCF.Position.X, surf + 0.15, boat.baseCF.Position.Z) * boat.baseCF.Rotation
		root.AssemblyLinearVelocity = Vector3.zero
		root.AssemblyAngularVelocity = Vector3.zero
	end

	boat.lastSurface = sumSurfaceY / 4
	boat.lastBoatY = rootPos.Y
	boat.lastError = rootPos.Y - boat.lastSurface
end

-- Debug folder with replicated attributes (updated at 5 Hz to limit replication).
local debugFolder = Workspace:FindFirstChild("OceanServerDebug")
if debugFolder ~= nil then
	debugFolder:Destroy()
end
debugFolder = Instance.new("Folder")
debugFolder.Name = "OceanServerDebug"
debugFolder.Parent = Workspace
local publishAccum = 0

local function publishServerDebug()
	if boat == nil or boat.root == nil then
		return
	end
	local surfaceAtBoat = boat.lastSurface
	local err = boat.lastError
	debugFolder:SetAttribute("BoatY", boat.lastBoatY)
	debugFolder:SetAttribute("SurfaceY", surfaceAtBoat)
	debugFolder:SetAttribute("BoatHeightErr", err)
	debugFolder:SetAttribute("BoatAbsErr", math.abs(err))
	debugFolder:SetAttribute("BoatPreset", currentPresetName)
	debugFolder:SetAttribute("BoatMass", boat.mass)
	debugFolder:SetAttribute("BoatSpeed", boat.root.AssemblyLinearVelocity.Magnitude)
	debugFolder:SetAttribute("NextStrikeTime", Workspace:GetServerTimeNow()) -- diagnostic timestamp
end

RunService.Heartbeat:Connect(function(dt)
	pcall(function()
		updateBuoyancy(dt)
	end)
	publishAccum += dt
	if publishAccum >= 0.2 then
		publishAccum = 0
		publishServerDebug()
	end
end)

publishServerDebug()
print(string.format("[OceanServer] ready preset=%s boatMass=%.1f", currentPresetName, boat.mass))
