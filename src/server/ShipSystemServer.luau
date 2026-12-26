--!nonstrict
-- The explicit V1.2 place never starts this legacy gameplay owner.
if game:GetService("Workspace"):GetAttribute("TT_GameplayExperience") == "SubmarineV12" then return end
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

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local ServerScriptService = game:GetService("ServerScriptService")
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

local function ensureRemoteOfClass(parent, className, name)
	local existing = parent:FindFirstChild(name)
	if existing ~= nil and existing.ClassName == className then
		return existing
	end
	if existing ~= nil then
		existing:Destroy()
	end
	local remote = Instance.new(className)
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
local ShipInputLease = safeRequire(shipShared, "ShipInputLease", 20)
local ShipPhysicsCoordinator = safeRequire(shipShared, "ShipPhysicsCoordinator", 20)

if ShipConfig == nil or WaterSurfaceSampler == nil then
	warn("[ShipSystemServer] ShipConfig / WaterSurfaceSampler unavailable; ship system not started")
	return
end

-- 2. Remotes -------------------------------------------------------------------
local tempestTide = ensureFolder(ReplicatedStorage, "TempestTide")
local remotes = ensureFolder(tempestTide, "Remotes")
local helmInputStateRemote = ensureRemoteOfClass(remotes, "UnreliableRemoteEvent", "HelmInputState")
local helmInputReleaseRemote = ensureRemoteOfClass(remotes, "RemoteEvent", "HelmInputRelease")
-- Legacy reliable HelmInput is kept for old clients/debug only; the production
-- path uses HelmInputState + HelmInputRelease with epoch/sequence/lease.
local legacyHelmInputRemote = ensureRemote(remotes, "HelmInput")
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

-- One canonical server wave state: StormOceanServer and ShipSystemServer share
-- the same OceanStateProvider singleton (seed/epoch/preset revision/bank).
local oceanStateProvider = nil
do
	local okProv, providerModule = pcall(function()
		return require(ServerScriptService:WaitForChild("OceanStateProvider", 15))
	end)
	if okProv and type(providerModule) == "table" and type(providerModule.getDefault) == "function" then
		local okCreate, provider = pcall(function()
			return providerModule.getDefault({
				oceanWaves = OceanWaves,
				config = StormOceanConfig,
				stormWaveSet = StormWaveSet,
				workspace = Workspace,
				preset = Workspace:GetAttribute("StormOceanPresetName") or (StormOceanConfig and StormOceanConfig.WavePreset) or "stormy",
			})
		end)
		if okCreate and provider ~= nil then
			oceanStateProvider = provider
		else
			warn("[ShipSystemServer] OceanStateProvider init failed: " .. tostring(if okCreate then provider else providerModule))
		end
	else
		warn("[ShipSystemServer] OceanStateProvider unavailable: " .. tostring(providerModule))
	end
end

local serverWaveSet = if oceanStateProvider ~= nil then oceanStateProvider:getWaveSet() else nil
local function rebuildWaveSet()
	if OceanWaves == nil or StormOceanConfig == nil or StormWaveSet == nil then
		return
	end
	if oceanStateProvider ~= nil then
		local preset = Workspace:GetAttribute("StormOceanPresetName")
		if type(preset) == "string" and preset ~= oceanStateProvider:getPreset() then
			pcall(function()
				oceanStateProvider:setPreset(preset)
			end)
		end
		serverWaveSet = oceanStateProvider:getWaveSet()
	else
		local preset = Workspace:GetAttribute("StormOceanPresetName") or StormOceanConfig.WavePreset or "stormy"
		local ok, ws = pcall(StormWaveSet.create, OceanWaves, StormOceanConfig, preset)
		if ok and ws ~= nil then
			serverWaveSet = ws
		else
			warn("[ShipSystemServer] StormWaveSet.create failed: " .. tostring(ws))
		end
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
Workspace:GetAttributeChangedSignal("OceanPresetRevision"):Connect(function()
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
		externalStep = ShipPhysicsCoordinator ~= nil,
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
		externalStep = ShipPhysicsCoordinator ~= nil,
	})
	if ok then
		sailing = res
	else
		warn("[ShipSystemServer] ShipSailingController.new failed: " .. tostring(res))
	end
end

local physicsCoordinator = nil
if ShipPhysicsCoordinator ~= nil and (buoyancy ~= nil or sailing ~= nil) then
	local ok, res = pcall(ShipPhysicsCoordinator.new, buoyancy, sailing)
	if ok and res ~= nil then
		physicsCoordinator = res
	else
		warn("[ShipSystemServer] ShipPhysicsCoordinator.new failed: " .. tostring(res))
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
if physicsCoordinator ~= nil then
	pcall(function()
		physicsCoordinator:start()
	end)
else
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

-- 8. Helm authority: epoch/sequence/lease + shared physics context -------------
local NEUTRAL_INPUT = if ShipInputLease ~= nil then ShipInputLease.neutral() else {
	Throttle = 0,
	Rudder = 0,
	SailTrim = 0,
	Brake = 0,
	Mode = "Assist",
}

local inputLease = nil
if ShipInputLease ~= nil then
	local inputLimit = (ShipConfig.Controls and ShipConfig.Controls.InputRateLimit) or 25
	inputLease = ShipInputLease.new({
		maxRate = math.max(inputLimit, 25),
		leaseSeconds = 0.35,
		sanitizer = if ShipInputValidator ~= nil then ShipInputValidator.sanitize else nil,
	})
end

local function neutraliseHelm()
	if sailing ~= nil then
		pcall(function()
			sailing:applyHelmInput(NEUTRAL_INPUT)
		end)
	end
end

local function issueHelmEpoch(newHelm)
	if inputLease == nil then
		return nil
	end
	local previous = inputLease:getCurrentHelm()
	if previous ~= nil and previous ~= newHelm and previous.Parent == Players then
		pcall(function()
			previous:SetAttribute("HelmInputEpoch", nil)
			previous:SetAttribute("HelmInputAck", nil)
		end)
	end
	local epoch
	if newHelm ~= nil then
		epoch = inputLease:setHelm(newHelm)
		if newHelm.Parent == Players then
			pcall(function()
				newHelm:SetAttribute("HelmInputEpoch", epoch)
				newHelm:SetAttribute("HelmInputAck", nil)
			end)
		end
	else
		epoch = inputLease:clearHelm()
	end
	-- Every helm hand-off immediately returns controls to neutral so an old
	-- operator's in-flight packet cannot keep driving the shared hull.
	neutraliseHelm()
	local dbg = getPoolDebug()
	if dbg ~= nil then
		pcall(function()
			dbg:SetAttribute("ShipHelmInputEpoch", epoch)
			dbg:SetAttribute("ShipHelmInputSeq", inputLease:getSequence())
		end)
	end
	return epoch
end

local function helmSessionContextValid(player)
	if player == nil or player.Parent ~= Players then
		return false
	end
	local actualHelm = if crew ~= nil then crew:getHelmPlayer() else nil
	if actualHelm == nil or actualHelm ~= player then
		return false
	end
	local isStudio = RunService:IsStudio() == true
	local voyageMode = player:GetAttribute("VoyageMode")
	if voyageMode ~= "Game" and not isStudio then
		return false
	end
	local canonicalSession = Workspace:GetAttribute("TT_VoyageSessionId")
	if type(canonicalSession) == "string" and canonicalSession ~= "" then
		if voyageMode == "Game" then
			return player:GetAttribute("VoyageSessionId") == canonicalSession
		end
		-- Studio direct ship playtest: allow seated helm only when no mismatched
		-- production session id is attached to the player.
		local playerSession = player:GetAttribute("VoyageSessionId")
		return isStudio and (playerSession == nil or playerSession == canonicalSession)
	end
	-- Studio boot before VoyageContextService publishes its attribute: accept
	-- only a real seated helm operator; production sessions always match above.
	return isStudio
end

-- Keep ownership + epoch authoritative on every confirmed helm-seat change.
local lastHelmPlayer = nil
if crew ~= nil then
	task.spawn(function()
		local initialHelm = crew:getHelmPlayer()
		lastHelmPlayer = initialHelm
		issueHelmEpoch(initialHelm)
		if ownership ~= nil then
			pcall(function()
				ownership:setHelmPlayer(initialHelm)
			end)
		end
		while true do
			task.wait(0.1)
			local ok, helm = pcall(function()
				return crew:getHelmPlayer()
			end)
			if ok and helm ~= lastHelmPlayer then
				lastHelmPlayer = helm
				issueHelmEpoch(helm)
				if ownership ~= nil then
					pcall(function()
						ownership:setHelmPlayer(helm)
					end)
				end
			end
		end
	end)
end

if helmInputStateRemote ~= nil and sailing ~= nil then
	helmInputStateRemote.OnServerEvent:Connect(function(player, payload)
		if inputLease == nil then
			return
		end
		local now = os.clock()
		local ok, reason, clean = inputLease:accept(player, payload, helmSessionContextValid(player), now)
		if not ok or clean == nil then
			return
		end
		sailing:applyHelmInput(clean)
		if player.Parent == Players then
			pcall(function()
				player:SetAttribute("HelmInputAck", payload.Sequence)
			end)
		end
		local dbg = getPoolDebug()
		if dbg ~= nil then
			pcall(function()
				dbg:SetAttribute("ShipHelmInputSeq", payload.Sequence)
				dbg:SetAttribute("ShipHelmInputAccepted", inputLease.Stats and inputLease.Stats.Accepted or 0)
			end)
		end
	end)
end

if helmInputReleaseRemote ~= nil and sailing ~= nil then
	helmInputReleaseRemote.OnServerEvent:Connect(function(player, epoch)
		if inputLease == nil then
			return
		end
		local ok, _reason, nextEpoch = inputLease:release(player, epoch)
		if not ok then
			return
		end
		neutraliseHelm()
		if player.Parent == Players then
			pcall(function()
				player:SetAttribute("HelmInputEpoch", nextEpoch)
				player:SetAttribute("HelmInputAck", nil)
			end)
		end
		local dbg = getPoolDebug()
		if dbg ~= nil then
			pcall(function()
				dbg:SetAttribute("ShipHelmInputEpoch", nextEpoch)
				dbg:SetAttribute("ShipHelmInputSeq", nil)
				dbg:SetAttribute("ShipHelmInputReleases", inputLease.Stats and inputLease.Stats.Releases or 0)
			end)
		end
	end)
end

-- Dead-man lease watchdog: silence beyond 0.35s neutralises controls and bumps
-- the epoch so late unreliable packets cannot resurrect old throttle/rudder.
RunService.Heartbeat:Connect(function()
	if inputLease == nil then
		return
	end
	local expired, expiredPlayer, newEpoch = inputLease:tick(os.clock())
	if not expired then
		return
	end
	neutraliseHelm()
	if expiredPlayer ~= nil and expiredPlayer.Parent == Players then
		pcall(function()
			expiredPlayer:SetAttribute("HelmInputEpoch", newEpoch)
			expiredPlayer:SetAttribute("HelmInputAck", nil)
		end)
	end
	local dbg = getPoolDebug()
	if dbg ~= nil then
		pcall(function()
			dbg:SetAttribute("ShipHelmInputEpoch", newEpoch)
			dbg:SetAttribute("ShipHelmInputSeq", nil)
			dbg:SetAttribute("ShipHelmInputLeaseExpiries", inputLease.Stats and inputLease.Stats.LeaseExpiries or 0)
		end)
	end
end)

Players.PlayerRemoving:Connect(function(player)
	if inputLease ~= nil and inputLease:removePlayer(player) then
		neutraliseHelm()
	end
end)

local introReadyAt = setmetatable({}, { __mode = "k" })
introReadyRemote.OnServerEvent:Connect(function(player)
	if player == nil or player.Parent ~= Players then
		return
	end
	local nowClock = os.clock()
	if introReadyAt[player] ~= nil and nowClock - introReadyAt[player] < 1.0 then
		return
	end
	introReadyAt[player] = nowClock
	-- Only a validated seated/roster crew member of the active voyage may signal
	-- client readiness; random/observer players cannot bypass the intro gate.
	local isCrewMember = crew ~= nil and crew.crew ~= nil and crew.crew[player] == true
	if not isCrewMember then
		return
	end
	local canonical = Workspace:GetAttribute("TT_VoyageSessionId")
	if type(canonical) == "string" and canonical ~= "" and player:GetAttribute("VoyageSessionId") ~= canonical then
		return
	end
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
Players.PlayerRemoving:Connect(function(player)
	if intro ~= nil and intro.readyPlayers ~= nil then
		intro.readyPlayers[player] = nil
	end
end)

-- 9. QA attributes --------------------------------------------------------------
getPoolDebug():SetAttribute("ShipSystem", true)
getPoolDebug():SetAttribute("ShipGravity", GRAVITY_STUDS)
getPoolDebug():SetAttribute("ShipGateX", gatePos.X)
getPoolDebug():SetAttribute("ShipGateY", gatePos.Y)
getPoolDebug():SetAttribute("ShipGateZ", gatePos.Z)

return nil
