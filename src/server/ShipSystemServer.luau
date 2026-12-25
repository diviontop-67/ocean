--!nonstrict
--[[
ShipSystemServer - server bootstrap for the TEMPEST TIDE ship experience.

Responsibilities:
  * wait for OceanShared / ShipShared modules
  * ensure ReplicatedStorage.TempestTide.Remotes (preserving existing
    TunnelWaterfallTrigger / TunnelLensDroplets)
  * enforce Path-A gravity 35.02
  * wait for the waterfall gate plane (fallback -420, 0, 270), build the server
    wave set, configure WaterSurfaceSampler, rebuild on StormOceanPresetName
  * build / attach the ship (Workspace.ShipVisualModel or procedural build),
    wait for Workspace.ExistingShip, place the root at the intro spawn once
  * create + start crew, buoyancy, sailing, ownership and intro controllers
  * wire HelmInput (helm-only, rate-limited, sanitized) and ShipIntroReady
  * publish QA attributes (Workspace.PoolDebug.ShipSystem = true)

No teleporting of the ship after spawn; buoyancy stays enabled throughout.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local GRAVITY_STUDS = 35.02
local FALLBACK_GATE_POS = Vector3.new(-420, 0, 270)
local FALLBACK_GATE_LOOK = Vector3.new(0, 0, -1)
local FALLBACK_SPAWN_CF = CFrame.new(-420, 0.5, 398)

local function waitFolder(parent, name, timeout)
	return parent:WaitForChild(name, timeout or 30)
end

local function safeRequire(folder, name, timeout)
	if folder == nil then
		return nil
	end
	local mod = folder:WaitForChild(name, timeout or 20)
	if mod == nil then
		warn("[ShipSystemServer] missing module: " .. tostring(name))
		return nil
	end
	local ok, res = pcall(require, mod)
	if not ok then
		warn("[ShipSystemServer] require " .. tostring(name) .. " failed: " .. tostring(res))
		return nil
	end
	return res
end

local function ensureFolder(parent, name)
	local existing = parent:FindFirstChild(name)
	if existing ~= nil and existing:IsA("Folder") then
		return existing
	end
	if existing ~= nil then
		existing:Destroy()
	end
	local folder = Instance.new("Folder")
	folder.Name = name
	folder.Parent = parent
	return folder
end

local function ensureRemote(parent, name)
	local existing = parent:FindFirstChild(name)
	if existing ~= nil and existing:IsA("RemoteEvent") then
		return existing
	end
	if existing ~= nil then
		existing:Destroy()
	end
	local remote = Instance.new("RemoteEvent")
	remote.Name = name
	remote.Parent = parent
	return remote
end

local function getPoolDebug()
	local folder = Workspace:FindFirstChild("PoolDebug")
	if folder == nil then
		folder = Instance.new("Folder")
		folder.Name = "PoolDebug"
		folder.Parent = Workspace
	end
	return folder
end

-- 1. Modules -------------------------------------------------------------------
local oceanShared = waitFolder(ReplicatedStorage, "OceanShared", 30)
local shipShared = waitFolder(ReplicatedStorage, "ShipShared", 30)
if oceanShared == nil or shipShared == nil then
	warn("[ShipSystemServer] shared module folders missing; ship system not started")
	return
end

local OceanWaves = safeRequire(oceanShared, "OceanWaves", 20)
local StormOceanConfig = safeRequire(oceanShared, "StormOceanConfig", 20)
local StormWaveSet = safeRequire(oceanShared, "StormWaveSet", 20)
local PhysicsUnits = safeRequire(oceanShared, "PhysicsUnits", 20)
local WaterSurfaceSampler = safeRequire(oceanShared, "WaterSurfaceSampler", 20)

local ShipConfig = safeRequire(shipShared, "ShipConfig", 20)
local ShipAssemblySetup = safeRequire(shipShared, "ShipAssemblySetup", 20)
local ShipBuoyancyController = safeRequire(shipShared, "ShipBuoyancyController", 20)
local ShipSailingController = safeRequire(shipShared, "ShipSailingController", 20)
local ShipOwnershipController = safeRequire(shipShared, "ShipOwnershipController", 20)
local ShipCrewManager = safeRequire(shipShared, "ShipCrewManager", 20)
local IntroSequenceController = safeRequire(shipShared, "IntroSequenceController", 20)
local ShipInputValidator = safeRequire(shipShared, "ShipInputValidator", 20)

if ShipConfig == nil or WaterSurfaceSampler == nil then
	warn("[ShipSystemServer] ShipConfig / WaterSurfaceSampler unavailable; ship system not started")
	return
end

-- 2. Remotes -------------------------------------------------------------------
local tempestTide = ensureFolder(ReplicatedStorage, "TempestTide")
local remotes = ensureFolder(tempestTide, "Remotes")
local helmInputRemote = ensureRemote(remotes, "HelmInput")
local introStateRemote = ensureRemote(remotes, "IntroStateChanged")
local introSternRemote = ensureRemote(remotes, "IntroShipSternCleared")
local waterfallLensRemote = ensureRemote(remotes, "WaterfallLensEvent")
local introReadyRemote = ensureRemote(remotes, "ShipIntroReady")
local bowImpactRemote = ensureRemote(remotes, "ShipBowImpact")
local hullImpactRemote = ensureRemote(remotes, "ShipHullImpact")
local sternClearRemote = ensureRemote(remotes, "ShipSternClear")

-- 3. Gravity -------------------------------------------------------------------
if PhysicsUnits ~= nil then
	GRAVITY_STUDS = PhysicsUnits.GravityStudsPerSecond2 or GRAVITY_STUDS
end
if math.abs(Workspace.Gravity - GRAVITY_STUDS) > 0.001 then
	pcall(function()
		Workspace.Gravity = GRAVITY_STUDS
	end)
end

-- 4. Gate plane + wave set + sampler ------------------------------------------
local function findGatePart()
	local intro = Workspace:FindFirstChild("IntroSequence")
	local wf = intro ~= nil and intro:FindFirstChild("WaterfallSystem") or nil
	local plane = wf ~= nil and wf:FindFirstChild("WaterfallGatePlane") or nil
	if plane ~= nil and plane:IsA("BasePart") then
		return plane
	end
	return nil
end

local gatePart = nil
local waitStart = os.clock()
while os.clock() - waitStart < 12 do
	gatePart = findGatePart()
	if gatePart ~= nil then
		break
	end
	task.wait(0.25)
end

local gatePos = FALLBACK_GATE_POS
local gateLook = FALLBACK_GATE_LOOK
if gatePart ~= nil then
	gatePos = gatePart.Position
	local look = gatePart.CFrame.LookVector
	if look.Magnitude > 1.0e-3 then
		gateLook = look.Unit
	end
end

local serverWaveSet = nil
local function rebuildWaveSet()
	if OceanWaves == nil or StormOceanConfig == nil or StormWaveSet == nil then
		return
	end
	local preset = Workspace:GetAttribute("StormOceanPresetName") or StormOceanConfig.WavePreset or "stormy"
	local ok, ws = pcall(StormWaveSet.create, OceanWaves, StormOceanConfig, preset)
	if ok and ws ~= nil then
		serverWaveSet = ws
	else
		warn("[ShipSystemServer] StormWaveSet.create failed: " .. tostring(ws))
	end
	pcall(function()
		local region = StormOceanConfig.OceanRegion or {}
		WaterSurfaceSampler.configure({
			waveSet = serverWaveSet,
			gatePosition = gatePos,
			gateLook = gateLook,
			caveWaterY = 0,
			transitionLength = tonumber(region.TransitionLength) or 20,
			meanWaterLevel = 0,
			corridorHalfWidth = tonumber(region.CaveCorridorHalfWidth),
			corridorOuterHalfWidth = tonumber(region.CaveCorridorOuterHalfWidth),
			corridorLength = tonumber(region.CaveCorridorLength),
		})
	end)
end

rebuildWaveSet()
Workspace:GetAttributeChangedSignal("StormOceanPresetName"):Connect(function()
	pcall(rebuildWaveSet)
end)

-- 5. Build ship + place at intro spawn once -----------------------------------
if ShipAssemblySetup == nil then
	warn("[ShipSystemServer] ShipAssemblySetup missing; ship system not started")
	return
end

local ship = nil
local visualModel = Workspace:FindFirstChild("ShipVisualModel")
if visualModel ~= nil and visualModel:IsA("Model") then
	local ok, handle = pcall(function()
		return ShipAssemblySetup.attachVisualModel(visualModel, Workspace)
	end)
	if ok and type(handle) == "table" then
		ship = handle
	else
		warn("[ShipSystemServer] attachVisualModel failed, falling back to build: " .. tostring(handle))
	end
end
if ship == nil then
	local ok, handle = pcall(function()
		return ShipAssemblySetup.build(Workspace)
	end)
	if ok and type(handle) == "table" then
		ship = handle
	else
		warn("[ShipSystemServer] ShipAssemblySetup.build failed: " .. tostring(handle))
	end
end

local existingShip = Workspace:WaitForChild("ExistingShip", 15)
if ship == nil and existingShip ~= nil then
	ship = { model = existingShip, root = existingShip:FindFirstChild("ShipRoot") }
end
if ship == nil or ship.model == nil then
	warn("[ShipSystemServer] ship handle unavailable; ship system not started")
	return
end

local shipRoot = ship.root or ship.model.PrimaryPart or ship.model:FindFirstChild("ShipRoot")
if shipRoot ~= nil and shipRoot:IsA("BasePart") then
	ship.root = shipRoot
	local spawnCF = FALLBACK_SPAWN_CF
	local introModel = Workspace:FindFirstChild("IntroSequence")
	local spawnPart = introModel ~= nil and introModel:FindFirstChild("ShipSpawn") or nil
	if spawnPart ~= nil and spawnPart:IsA("BasePart") then
		spawnCF = spawnPart.CFrame
	end
	pcall(function()
		ship.model:PivotTo(spawnCF)
	end)
	pcall(function()
		shipRoot.CFrame = spawnCF
	end)
end

-- 6. Controllers ---------------------------------------------------------------
local crew = nil
if ShipCrewManager ~= nil then
	local ok, res = pcall(ShipCrewManager.new, ship, { config = ShipConfig })
	if ok then
		crew = res
	else
		warn("[ShipSystemServer] ShipCrewManager.new failed: " .. tostring(res))
	end
end

local lastWindTelemetryAt = -math.huge
local function getWind()
	-- Explicit test/gameplay override wins.
	local attr = Workspace:GetAttribute("ShipWindVector")
	if typeof(attr) == "Vector3" then
		return Vector3.new(attr.X, 0, attr.Z)
	end
	-- StormWeatherDirector owns Workspace.GlobalWind and smoothly changes it
	-- through every stage, squall front and eye-relief envelope. An explicitly
	-- present zero wind (true lull) must stay zero; fallback only when absent.
	local gw = Workspace.GlobalWind
	local hasGlobalWind = typeof(gw) == "Vector3"
	local wind
	if hasGlobalWind then
		wind = Vector3.new(gw.X, 0, gw.Z)
	else
		local w = (ShipConfig.Controls and ShipConfig.Controls.SailDefaultWind) or { X = 22, Y = 0, Z = -10 }
		wind = Vector3.new(w.X or 22, 0, w.Z or -10)
	end
	local now = os.clock()
	if now - lastWindTelemetryAt >= 0.25 then
		lastWindTelemetryAt = now
		local dbg = getPoolDebug()
		if dbg ~= nil then
			dbg:SetAttribute("ShipWindInputMagnitude", wind.Magnitude)
			dbg:SetAttribute("ShipWindInputDirectionDeg", math.deg(math.atan2(wind.X, -wind.Z)))
			dbg:SetAttribute("ShipWindSource", if typeof(attr) == "Vector3" then "override" elseif hasGlobalWind then "GlobalWind" else "fallback")
		end
	end
	return wind
end

local lastBowImpulseAt = -math.huge
local bowScratch = {}
local buoyancy = nil
if ShipBuoyancyController ~= nil then
	local ok, res = pcall(ShipBuoyancyController.new, ship, {
		sampler = WaterSurfaceSampler,
		units = PhysicsUnits,
		config = ShipConfig,
		onBowImpact = function(pos, strength, score)
			-- One capped physical accent at the bow impact point (never a second
			-- propulsion system). Buoyancy probes remain the primary wave response.
			local root = ship.root or (ship.model and ship.model.PrimaryPart)
			if root ~= nil and root:IsA("BasePart") and root.Parent ~= nil then
				local now = Workspace:GetServerTimeNow()
				if now - lastBowImpulseAt >= 0.55 then
					lastBowImpulseAt = now
					local worldPos = if typeof(pos) == "Vector3" then pos else root.Position
					local hullVel = root:GetVelocityAtPosition(worldPos)
					local waterVel = Vector3.zero
					if WaterSurfaceSampler ~= nil and type(WaterSurfaceSampler.sample) == "function" then
						local okS, sample = pcall(WaterSurfaceSampler.sample, worldPos, now, bowScratch)
						if okS and type(sample) == "table" and sample.Valid ~= false and typeof(sample.Velocity) == "Vector3" then
							waterVel = sample.Velocity
						end
					end
					local relative = waterVel - hullVel
					local horizontal = Vector3.new(relative.X, 0, relative.Z)
					local s = math.clamp(tonumber(strength) or 0.2, 0, 2)
					if horizontal.Magnitude > 0.1 then
						local deltaV = math.clamp(s * 0.25, 0.08, 1.4)
						local mass = root.AssemblyMass
						if mass > 0 and mass < math.huge then
							pcall(function()
								root:ApplyImpulseAtPosition(horizontal.Unit * mass * deltaV, worldPos)
							end)
						end
					end
					local dbg = getPoolDebug()
					if dbg ~= nil then
						dbg:SetAttribute("ShipBowImpulseLastDeltaV", math.clamp(s * 0.25, 0.08, 1.4))
						dbg:SetAttribute("ShipBowImpulseCount", (tonumber(dbg:GetAttribute("ShipBowImpulseCount")) or 0) + 1)
					end
				end
			end
			pcall(function()
				bowImpactRemote:FireAllClients(pos, strength, score)
			end)
		end,
	})
	if ok then
		buoyancy = res
	else
		warn("[ShipSystemServer] ShipBuoyancyController.new failed: " .. tostring(res))
	end
end

local sailing = nil
if ShipSailingController ~= nil then
	local ok, res = pcall(ShipSailingController.new, ship, {
		config = ShipConfig,
		getWind = getWind,
		sampler = WaterSurfaceSampler,
	})
	if ok then
		sailing = res
	else
		warn("[ShipSystemServer] ShipSailingController.new failed: " .. tostring(res))
	end
end

local ownership = nil
if ShipOwnershipController ~= nil then
	-- Single authoritative server simulation: helm input reaches the server via
	-- the validated HelmInput remote, so handing the assembly to a client causes
	-- ownership-switch impulses and desync. Keep server ownership throughout.
	local ok, res = pcall(ShipOwnershipController.new, ship, { config = ShipConfig, allowHelmOwnership = false })
	if ok then
		ownership = res
	else
		warn("[ShipSystemServer] ShipOwnershipController.new failed: " .. tostring(res))
	end
end

local ReplicatedFirst = game:GetService("ReplicatedFirst")
local hasMenuStack = ReplicatedFirst:FindFirstChild("Menu") ~= nil or ReplicatedFirst:FindFirstChild("MenuBoot") ~= nil
local intro = nil
if IntroSequenceController ~= nil then
	local ok, res = pcall(IntroSequenceController.new, ship, {
		config = ShipConfig,
		sailing = sailing,
		ownership = ownership,
		crew = crew,
		requireClientReady = hasMenuStack,
	})
	if ok then
		intro = res
	else
		warn("[ShipSystemServer] IntroSequenceController.new failed: " .. tostring(res))
	end
end

-- 7. Start ---------------------------------------------------------------------
if crew ~= nil then
	pcall(function()
		crew:start()
	end)
end
if buoyancy ~= nil then
	pcall(function()
		buoyancy:start()
	end)
end
if sailing ~= nil then
	pcall(function()
		sailing:start()
	end)
end
if ownership ~= nil then
	pcall(function()
		ownership:start()
	end)
end
if intro ~= nil then
	pcall(function()
		intro:start()
	end)
end

-- Keep ownership's helm authority in sync with crew seat changes.
local lastHelmPlayer = nil
if crew ~= nil and ownership ~= nil then
	task.spawn(function()
		while true do
			task.wait(1)
			local ok, helm = pcall(function()
				return crew:getHelmPlayer()
			end)
			if ok and helm ~= lastHelmPlayer then
				lastHelmPlayer = helm
				pcall(function()
					ownership:setHelmPlayer(helm)
				end)
			end
		end
	end)
end

-- 8. Remotes wiring -------------------------------------------------------------
if ShipInputValidator ~= nil and sailing ~= nil then
	local inputLimit = (ShipConfig.Controls and ShipConfig.Controls.InputRateLimit) or 15
	local limiter = ShipInputValidator.newRateLimiter(inputLimit, 1.0)
	helmInputRemote.OnServerEvent:Connect(function(player, payload)
		pcall(function()
			local helm = nil
			if crew ~= nil then
				helm = crew:getHelmPlayer()
			end
			if not ShipInputValidator.isHelmOperator(player, helm) then
				return
			end
			if not limiter:allow(player, os.clock()) then
				return
			end
			local clean = ShipInputValidator.sanitize(payload)
			if clean == nil then
				return
			end
			sailing:applyHelmInput(clean)
		end)
	end)
end

introReadyRemote.OnServerEvent:Connect(function(player)
	pcall(function()
		if intro ~= nil then
			intro:notifyClientReady(player)
		end
	end)
	pcall(function()
		if ownership ~= nil and crew ~= nil then
			ownership:setHelmPlayer(crew:getHelmPlayer())
		end
	end)
end)

-- 9. QA attributes --------------------------------------------------------------
getPoolDebug():SetAttribute("ShipSystem", true)
getPoolDebug():SetAttribute("ShipGravity", GRAVITY_STUDS)
getPoolDebug():SetAttribute("ShipGateX", gatePos.X)
getPoolDebug():SetAttribute("ShipGateY", gatePos.Y)
getPoolDebug():SetAttribute("ShipGateZ", gatePos.Z)

return nil
