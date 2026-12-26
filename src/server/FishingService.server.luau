--!nonstrict
-- The explicit V1.2 place never starts this legacy gameplay owner.
if game:GetService("Workspace"):GetAttribute("TT_GameplayExperience") == "SubmarineV12" then return end
--[[
FishingService - server-authoritative TEMPEST TIDE fishing system.

  * ensures ReplicatedStorage.TempestTide.Remotes fishing remotes (without
    touching existing children)
  * one session per player: Idle -> Casting -> Waiting -> BiteWindow -> Fighting
    -> Caught | Escaped | LineSnapped -> Idle
  * server timestamps via Workspace:GetServerTimeNow(); species, weight, fight
    progress and rewards are chosen/computed only here
  * cast validation: equipment, alive character, rod origin near player,
    cast range, water/cave, zone from bobber, ship speed through water,
    cooldown, rate limit, server-owned bait consumption
  * 10 Hz central Heartbeat fight loop using FishingMath.step
  * DataStore TempestTideFishing_v1 (UpdateAsync + pcall + retry/backoff)
]]

local DataStoreService = game:GetService("DataStoreService")
local HttpService = game:GetService("HttpService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local function emitGameplayAudio(eventName)
	pcall(function()
		local tide = ReplicatedStorage:FindFirstChild("TempestTide")
		local events = tide and tide:FindFirstChild("GameplayEvents")
		local request = events and events:FindFirstChild("GameplayAudioRequest")
		if request ~= nil and request:IsA("BindableEvent") then
			request:Fire(eventName)
		end
	end)
end

-- ---------------------------------------------------------------------------
-- Shared modules (guarded; service stays dormant if core is unavailable)
-- ---------------------------------------------------------------------------
local function waitShared(timeout)
	local folder = ReplicatedStorage:WaitForChild("FishingShared", timeout or 30)
	return folder
end

local function safeRequire(folder, name, timeout)
	if folder == nil then
		return nil
	end
	local mod = folder:WaitForChild(name, timeout or 20)
	if mod == nil then
		warn("[FishingService] missing module: " .. tostring(name))
		return nil
	end
	local ok, res = pcall(require, mod)
	if not ok then
		warn("[FishingService] require " .. tostring(name) .. " failed: " .. tostring(res))
		return nil
	end
	return res
end

local fishingShared = waitShared(30)
local FishingConfig = safeRequire(fishingShared, "FishingConfig", 20)
local FishCatalog = safeRequire(fishingShared, "FishCatalog", 20)
local FishingMath = safeRequire(fishingShared, "FishingMath", 20)
local FishingInventory = safeRequire(fishingShared, "FishingInventory", 20)

-- Shared Lantern Reef region (optional; used to bias shallow reef catches).
local LanternReefConfig = nil
local gameplayShared = ReplicatedStorage:FindFirstChild("GameplayShared")
if gameplayShared ~= nil then
	LanternReefConfig = safeRequire(gameplayShared, "LanternReefConfig", 5)
end

if FishingConfig == nil or FishCatalog == nil or FishingMath == nil or FishingInventory == nil then
	warn("[FishingService] FishingShared modules unavailable; fishing service not started")
	return nil
end

local Limits = FishingConfig.Limits or {}
local States = FishingConfig.States or {}
local FightCfg = FishingConfig.Fight or {}
local REMOTES = FishingConfig.Remotes or {}

local MAX_INVENTORY = Limits.MaxInventoryItems or 60
local MAX_CAST_DISTANCE = Limits.MaxCastDistance or 95
local MAX_ORIGIN_DISTANCE = Limits.MaxCastOriginDistance or 14
local MAX_SHIP_FISH_SPEED = Limits.BasicCastMaxShipSpeed or 8
local CAST_COOLDOWN = Limits.CastCooldown or 2.5
local HOOK_WINDOW = Limits.HookWindow or 0.85
local HOOK_GRACE = Limits.HookGrace or 0.15
local FIGHT_DT = 1 / (Limits.FightTickRate or 10)
local MAX_ACTION_RPS = Limits.MaxActionRequestsPerSecond or 12
local MAX_CAST_RPS = Limits.MaxCastRequestsPerSecond or 2
local MAX_HOOK_RPS = Limits.MaxHookRequestsPerSecond or 4
local MAX_STEER = 1
local DATASTORE_NAME = FishingConfig.DataStoreName or "TempestTideFishing_v1"
local SAVE_RETRIES = math.max(1, Limits.SaveRetries or 3)
local SAVE_BACKOFF = Limits.SaveRetryBackoff or 1.5
local PERFECT_HOOK_GRACE = 0.15
local PERFECT_HOOK_PROGRESS_BONUS = 0.1
local CAST_DURATION = 0.3
local CANCEL_RPS = 5

-- OceanShared sampler (optional; used for water height / cave check / current)
local oceanShared = ReplicatedStorage:WaitForChild("OceanShared", 10)
local WaterSurfaceSampler = nil
if oceanShared ~= nil then
	WaterSurfaceSampler = safeRequire(oceanShared, "WaterSurfaceSampler", 5)
end

local function nowSeconds()
	local ok, value = pcall(function()
		return Workspace:GetServerTimeNow()
	end)
	if ok and type(value) == "number" then
		return value
	end
	return os.clock()
end

local function isFiniteNumber(v)
	return type(v) == "number" and v == v and v ~= math.huge and v ~= -math.huge
end

local function isFiniteVector3(v)
	return typeof(v) == "Vector3" and isFiniteNumber(v.X) and isFiniteNumber(v.Y) and isFiniteNumber(v.Z)
end

local function clamp(v, lo, hi)
	if v < lo then
		return lo
	elseif v > hi then
		return hi
	end
	return v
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

-- ---------------------------------------------------------------------------
-- Remotes (idempotent, preserve existing children)
-- ---------------------------------------------------------------------------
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

local tempestTide = ensureFolder(ReplicatedStorage, "TempestTide")
local remotes = ensureFolder(tempestTide, "Remotes")

local castRemote = ensureRemote(remotes, REMOTES.CastRequest or "FishingCastRequest")
local hookRemote = ensureRemote(remotes, REMOTES.HookRequest or "FishingHookRequest")
local actionRemote = ensureRemote(remotes, REMOTES.Action or "FishingAction")
-- Client -> server cancel is a distinct event from the server -> client cancel
-- broadcast so the two directions never share a name.
local cancelRequestRemote = ensureRemote(remotes, "FishingCancelRequest")
local stateRemote = ensureRemote(remotes, REMOTES.State or "FishingState")
local fightUpdateRemote = ensureRemote(remotes, REMOTES.FightUpdate or "FishingFightUpdate")
local catchResultRemote = ensureRemote(remotes, REMOTES.CatchResult or "FishingCatchResult")
local cancelRemote = ensureRemote(remotes, REMOTES.Cancel or "FishingCancel")

-- ---------------------------------------------------------------------------
-- DataStore + per-player inventory
-- ---------------------------------------------------------------------------
local dataStore = nil
do
	local ok, store = pcall(function()
		return DataStoreService:GetDataStore(DATASTORE_NAME)
	end)
	if ok then
		dataStore = store
	else
		warn("[FishingService] DataStore unavailable: " .. tostring(store))
	end
end

local profiles = {} -- [player] = { inv = table, loaded = boolean, saving = boolean, pendingSave = boolean, saveQueued = false }
local sessions = {} -- [player] = session (active/terminal only while alive)
local lastEndAt = {} -- [player] = server time of last session end (cooldown 2.5s)
local rateState = {} -- [player] = { bucketName = { windowStart, count } }

local function profileKey(player)
	return "Player_" .. tostring(player.UserId)
end

-- Forward declarations (functions assigned below are called from earlier closures).
local makeIdlePayload
local updateQa
local emitFightUpdate
local failSession

local function makeProfile(inv, loaded)
	return {
		inv = inv,
		loaded = loaded == true,
		saving = false,
		pendingSave = false,
	}
end

local function loadInventorySync(player)
	if dataStore == nil then
		return FishingInventory.createDefault(), true
	end
	for attempt = 1, SAVE_RETRIES do
		local ok, raw = pcall(function()
			return dataStore:GetAsync(profileKey(player))
		end)
		if ok then
			if raw == nil then
				return FishingInventory.createDefault(), true
			end
			local okParse, inv = pcall(function()
				return FishingInventory.deserialize(raw)
			end)
			if okParse and inv ~= nil then
				return FishingInventory.sanitize(inv), true
			end
			return FishingInventory.createDefault(), true
		end
		if attempt < SAVE_RETRIES then
			task.wait(SAVE_BACKOFF * attempt)
		end
	end
	warn("[FishingService] load failed for " .. player.Name .. "; using in-memory profile (will not overwrite)")
	return FishingInventory.createDefault(), false
end

local function startLoad(player)
	if profiles[player] ~= nil then
		return
	end
	local placeholder = makeProfile(FishingInventory.createDefault(), false)
	placeholder.loading = true
	profiles[player] = placeholder
	task.spawn(function()
		local inv, loaded = loadInventorySync(player)
		local profile = profiles[player]
		if profile == nil then
			return
		end
		profile.inv = inv
		profile.loaded = loaded
		profile.loading = false
		-- Re-send state once the profile arrives.
		local session = sessions[player]
		if session == nil then
			stateRemote:FireClient(player, makeIdlePayload(player))
		end
	end)
end

local function sanitizeInv(inv)
	local ok, clean = pcall(function()
		return FishingInventory.sanitize(inv)
	end)
	if ok and clean ~= nil then
		return clean
	end
	return FishingInventory.createDefault()
end

local function saveInventoryNow(userId, playerName, inv)
	if dataStore == nil then
		return false
	end
	local clean = sanitizeInv(inv)
	local key = "Player_" .. tostring(userId)
	for attempt = 1, SAVE_RETRIES do
		local ok, err = pcall(function()
			dataStore:UpdateAsync(key, function(_old)
				return clean
			end)
		end)
		if ok then
			return true
		end
		if attempt < SAVE_RETRIES then
			task.wait(SAVE_BACKOFF * attempt)
		end
		if attempt == SAVE_RETRIES then
			warn("[FishingService] save failed for " .. tostring(playerName) .. ": " .. tostring(err))
		end
	end
	return false
end

-- Coalesced async save: never more than one in-flight save per player.
local function requestSave(player)
	local profile = profiles[player]
	if profile == nil then
		return
	end
	if not profile.loaded then
		-- Never overwrite unknown DataStore contents after a failed load.
		return
	end
	profile.pendingSave = true
	if profile.saving or profile.saveQueued then
		return
	end
	profile.saveQueued = true
	task.spawn(function()
		local p = profiles[player]
		if p == nil then
			return
		end
		p.saving = true
		while p.pendingSave do
			p.pendingSave = false
			local snapshot = p.inv
			saveInventoryNow(player.UserId, player.Name, snapshot)
		end
		p.saving = false
		p.saveQueued = false
	end)
end

local function getInventory(player)
	local profile = profiles[player]
	if profile == nil then
		startLoad(player)
		profile = profiles[player]
	end
	return profile and profile.inv or nil
end

-- ---------------------------------------------------------------------------
-- Rate limiting (simple 1-second windows)
-- ---------------------------------------------------------------------------
local function allowRate(player, bucket, maxPerSecond, now)
	local perPlayer = rateState[player]
	if perPlayer == nil then
		perPlayer = {}
		rateState[player] = perPlayer
	end
	local entry = perPlayer[bucket]
	if entry == nil or now - entry.windowStart >= 1.0 then
		perPlayer[bucket] = { windowStart = now, count = 1 }
		return true
	end
	entry.count += 1
	return entry.count <= maxPerSecond
end

-- ---------------------------------------------------------------------------
-- Session helpers
-- ---------------------------------------------------------------------------
local nextToken = 0
local totalCatches = 0
local function newToken()
	nextToken += 1
	return nextToken
end

local function activeSession(player)
	local s = sessions[player]
	if s ~= nil and s.state ~= "Idle" then
		return s
	end
	return nil
end

local function emitState(player, session, stateName, extra)
	local payload = {
		SessionId = session and session.sessionId or nil,
		State = stateName,
		ServerTime = nowSeconds(),
	}
	if session ~= nil then
		payload.RodKey = session.rodKey
		payload.BaitKey = session.baitKey
		payload.RodOrigin = session.rodOrigin
		payload.Target = session.target
		payload.Zone = session.zone
		payload.Depth = session.depth
	end
	if extra ~= nil then
		for k, v in pairs(extra) do
			payload[k] = v
		end
	end
	stateRemote:FireClient(player, payload)
end

local function inventorySummary(player)
	local inv = getInventory(player)
	if inv == nil then
		return nil
	end
	return {
		EquippedRod = inv.EquippedRod,
		EquippedBait = inv.EquippedBait,
		Baits = inv.Baits,
		RodsOwned = inv.RodsOwned,
		Catches = FishingInventory.listCatches(inv),
		Best = inv.Best,
		Stats = inv.Stats,
	}
end

makeIdlePayload = function(player)
	local now = nowSeconds()
	return {
		State = States.Idle or "Idle",
		ServerTime = now,
		Inventory = inventorySummary(player),
	}
end

-- The ship's tackle box tops the equipped starter bait up to its configured
-- starter stack once per voyage session when the player runs dry. Without this
-- a crew that exhausts its five starter worms could never fish again.
local function ensureVoyageStarterBait(player, profile)
	if profile == nil or type(profile.inv) ~= "table" then
		return false
	end
	local sessionId = if Workspace ~= nil then tostring(Workspace:GetAttribute("TT_VoyageSessionId") or "menu") else "menu"
	if profile.restockedSession == sessionId then
		return false
	end
	profile.restockedSession = sessionId
	local baitKey = profile.inv.EquippedBait or "Worm"
	local starter = math.floor(tonumber(FishingConfig.StarterBaits and FishingConfig.StarterBaits[baitKey]) or 0)
	if starter <= 0 then
		return false
	end
	local have = 0
	if type(FishingInventory.getBaitCount) == "function" then
		have = tonumber(FishingInventory.getBaitCount(profile.inv, baitKey)) or 0
	elseif type(profile.inv.Baits) == "table" then
		have = tonumber(profile.inv.Baits[baitKey]) or 0
	end
	if have >= starter then
		return false
	end
	local newInv, ok = FishingInventory.addBait(profile.inv, baitKey, starter - have)
	if ok and newInv ~= nil then
		profile.inv = newInv
		requestSave(player)
		return true
	end
	return false
end

local function sendIdle(player, reason)
	local session = sessions[player]
	if session ~= nil then
		session.state = "Idle"
		session.token = newToken()
		session.speciesKey = nil
		session.spec = nil
		session.fight = nil
		sessions[player] = nil
	end
	lastEndAt[player] = nowSeconds()
	stateRemote:FireClient(player, {
		State = States.Idle or "Idle",
		ServerTime = nowSeconds(),
		Reason = reason,
		Inventory = inventorySummary(player),
	})
	updateQa()
end

updateQa = function()
	local debugFolder = getPoolDebug()
	local active = 0
	for _, s in pairs(sessions) do
		if s ~= nil and s.state ~= "Idle" then
			active += 1
		end
	end
	debugFolder:SetAttribute("FishingActiveSessions", active)
	debugFolder:SetAttribute("FishingTotalCatches", totalCatches)
end

local function rejectCast(player, reason)
	stateRemote:FireClient(player, {
		State = States.Idle or "Idle",
		ServerTime = nowSeconds(),
		Reason = reason,
		Rejected = true,
		Inventory = inventorySummary(player),
	})
end

-- ---------------------------------------------------------------------------
-- Environment / cast validation
-- ---------------------------------------------------------------------------
local function getShipRoot()
	local ship = Workspace:FindFirstChild("ExistingShip")
	if ship == nil then
		return nil
	end
	return ship:FindFirstChild("ShipRoot") or ship:FindFirstChild("ShipRootPart")
end

local function getWaterSpeed(shipRoot)
	if shipRoot == nil or not shipRoot:IsA("BasePart") then
		return 0
	end
	local v = shipRoot.AssemblyLinearVelocity
	local current = Vector3.zero
	if WaterSurfaceSampler ~= nil and type(WaterSurfaceSampler.getCurrentVelocity) == "function" then
		local ok, cv = pcall(function()
			return WaterSurfaceSampler.getCurrentVelocity()
		end)
		if ok and typeof(cv) == "Vector3" then
			current = cv
		end
	end
	local rel = Vector3.new(v.X - current.X, 0, v.Z - current.Z)
	return rel.Magnitude
end

local function sampleWater(pos, now)
	if WaterSurfaceSampler == nil then
		return nil, false
	end
	local ok, sample = pcall(function()
		return WaterSurfaceSampler.sample(pos, now)
	end)
	if not ok or type(sample) ~= "table" then
		return nil, false
	end
	local isCave = false
	if type(WaterSurfaceSampler.isCaveRegion) == "function" then
		local okCave, cave = pcall(function()
			return WaterSurfaceSampler.isCaveRegion(pos)
		end)
		isCave = okCave and cave == true
	end
	return sample, isCave
end

local function computeSeabedDepth(pos, surfaceY, player)
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	local exclude = {}
	local char = player.Character
	if char ~= nil then
		table.insert(exclude, char)
	end
	local ship = Workspace:FindFirstChild("ExistingShip")
	if ship ~= nil then
		table.insert(exclude, ship)
	end
	params.FilterDescendantsInstances = exclude
	params.IgnoreWater = true
	local origin = Vector3.new(pos.X, surfaceY + 1, pos.Z)
	local result = Workspace:Raycast(origin, Vector3.new(0, -(surfaceY + 220), 0), params)
	if result ~= nil then
		local floorY = result.Position.Y
		return clamp(surfaceY - floorY, 1, 140)
	end
	-- Fallback: use seabed config if exposed by OceanShared, else a safe shallow depth.
	local depth = 12
	local oceanCfg = oceanShared and oceanShared:FindFirstChild("StormOceanConfig")
	if oceanCfg ~= nil then
		local ok, floorY = pcall(function()
			return oceanCfg:GetAttribute("OceanFloorY")
		end)
		if ok and isFiniteNumber(floorY) then
			depth = clamp(surfaceY - floorY, 1, 140)
		end
	end
	return depth
end

local function isCharacterAlive(player)
	local char = player.Character
	if char == nil then
		return false, nil
	end
	local humanoid = char:FindFirstChildOfClass("Humanoid")
	local root = char:FindFirstChild("HumanoidRootPart") or char.PrimaryPart
	if humanoid == nil or root == nil then
		return false, root
	end
	if humanoid.Health <= 0 then
		return false, root
	end
	return true, root
end

local function getWeatherOpts(player)
	local weather = "Storm"
	local timeOfDay = "Night"
	local okW, rain = pcall(function()
		return Workspace:GetAttribute("StormWeatherRainIntensity")
	end)
	if okW and isFiniteNumber(rain) then
		if rain <= 0.15 then
			weather = "Clear"
		elseif rain <= 0.6 then
			weather = "Rain"
		else
			weather = "Storm"
		end
	end
	local fishShoal = false
	if Workspace:GetAttribute("TT_FishShoalActive") == true and player ~= nil then
		local shoalPos = Workspace:GetAttribute("TT_FishShoalPosition")
		local _, root = isCharacterAlive(player)
		if typeof(shoalPos) == "Vector3" and root ~= nil then
			local dx = root.Position.X - shoalPos.X
			local dz = root.Position.Z - shoalPos.Z
			if dx * dx + dz * dz <= 140 * 140 then
				fishShoal = true
			end
		end
	end
	return { Weather = weather, TimeOfDay = timeOfDay, FishShoal = fishShoal }
end

-- ---------------------------------------------------------------------------
-- Cast handling
-- ---------------------------------------------------------------------------
local function handleCast(player, payload)
	if type(payload) ~= "table" then
		rejectCast(player, "Invalid cast request")
		return
	end
	local now = nowSeconds()
	if not allowRate(player, "cast", MAX_CAST_RPS, now) then
		rejectCast(player, "Too many casts, slow down")
		return
	end
	if activeSession(player) ~= nil then
		rejectCast(player, "Already fishing")
		return
	end
	local profile = profiles[player]
	if profile == nil or profile.loading then
		rejectCast(player, "Loading your tackle...")
		return
	end
	local inv = profile.inv
	if inv == nil then
		rejectCast(player, "Inventory unavailable")
		return
	end

	local alive, root = isCharacterAlive(player)
	if not alive or root == nil then
		rejectCast(player, "You cannot fish right now")
		return
	end

	-- Equipment is server-owned; never read rod/bait/species from the client.
	local rodKey = inv.EquippedRod or "Basic"
	local rodDef = FishingConfig.Rods[rodKey]
	if rodDef == nil then
		rodKey = "Basic"
		rodDef = FishingConfig.Rods.Basic
	end
	if type(FishingInventory.ownsRod) == "function" then
		local owns = FishingInventory.ownsRod(inv, rodKey)
		if not owns then
			rodKey = "Basic"
			rodDef = FishingConfig.Rods.Basic
		end
	end
	local baitKey = inv.EquippedBait or "Worm"
	if not FishingConfig.isValidBait(baitKey) then
		baitKey = "Worm"
	end
	local baitCount = 0
	if type(FishingInventory.getBaitCount) == "function" then
		baitCount = FishingInventory.getBaitCount(inv, baitKey) or 0
	elseif type(inv.Baits) == "table" then
		baitCount = inv.Baits[baitKey] or 0
	end
	if baitCount <= 0 and ensureVoyageStarterBait(player, profile) then
		inv = profile.inv
		if type(FishingInventory.getBaitCount) == "function" then
			baitCount = FishingInventory.getBaitCount(inv, baitKey) or 0
		elseif type(inv.Baits) == "table" then
			baitCount = inv.Baits[baitKey] or 0
		end
	end
	if baitCount <= 0 then
		rejectCast(player, "Out of " .. ((FishingConfig.Baits[baitKey] and FishingConfig.Baits[baitKey].DisplayName) or baitKey))
		return
	end

	local rodOrigin = payload.RodOrigin
	local target = payload.Target
	if not isFiniteVector3(rodOrigin) or not isFiniteVector3(target) then
		rejectCast(player, "Invalid cast position")
		return
	end

	-- Rod origin must be near the player's character (anti-teleport cast).
	local distOrigin = (rodOrigin - root.Position).Magnitude
	if distOrigin > MAX_ORIGIN_DISTANCE then
		rejectCast(player, "Rod too far from character")
		return
	end

	-- Range validation: rod max clamped to global 95 stud limit.
	local maxRange = math.min(tonumber(rodDef.MaxCast) or MAX_CAST_DISTANCE, MAX_CAST_DISTANCE)
	local distance = (target - rodOrigin).Magnitude
	if distance > maxRange then
		rejectCast(player, "Cast is out of range")
		return
	end
	if distance < 2 then
		rejectCast(player, "Cast is too short")
		return
	end

	-- Ship speed through water (only when casting from/near the ship).
	local shipRoot = getShipRoot()
	if shipRoot ~= nil and shipRoot:IsA("BasePart") then
		local nearShip = (Vector3.new(root.Position.X - shipRoot.Position.X, 0, root.Position.Z - shipRoot.Position.Z)).Magnitude <= 90
		if nearShip then
			local speed = getWaterSpeed(shipRoot)
			if speed > MAX_SHIP_FISH_SPEED then
				rejectCast(player, "Slow the ship below 8 studs/s to fish")
				return
			end
		end
	end

	-- Cooldown since last session ended.
	local endedAt = lastEndAt[player]
	if endedAt ~= nil and now - endedAt < CAST_COOLDOWN then
		rejectCast(player, "Rod is still recovering")
		return
	end

	-- Water / cave validation.
	local sample, isCave = sampleWater(target, now)
	if sample == nil then
		rejectCast(player, "Water surface unavailable")
		return
	end
	if isCave and FishingConfig.CaveFishingAllowed ~= true then
		rejectCast(player, "No fishing in the cave")
		return
	end
	local surfaceY = tonumber(sample.Height) or target.Y
	if target.Y < surfaceY - 10 or target.Y > surfaceY + 14 then
		rejectCast(player, "Cast must land on the water")
		return
	end

	-- Server-computed zone/depth from the bobber location.
	local depth = computeSeabedDepth(target, surfaceY, player)
	local zone = nil
	if type(FishCatalog.zoneForDepth) == "function" then
		zone = FishCatalog.zoneForDepth(depth)
	end
	if zone == nil or not FishingConfig.isValidZone(zone) then
		zone = "ShallowKelp"
		local zdef = FishingConfig.Zones[zone]
		if zdef ~= nil then
			depth = clamp(depth, zdef.MinDepth, zdef.MaxDepth)
		end
	end
	-- Lantern Reef is a shallow sheltered sanctuary: casts landing inside the
	-- reef region fish the reef's shallow band regardless of open-ocean floor.
	local reefCast = false
	if LanternReefConfig ~= nil and type(LanternReefConfig.IsInReef) == "function" then
		local okReef, inReef = pcall(function()
			return LanternReefConfig.IsInReef(target.X, target.Z, 2)
		end)
		if okReef and inReef == true then
			reefCast = true
			zone = "ShallowKelp"
			local zdef = FishingConfig.Zones[zone]
			depth = clamp(tonumber(LanternReefConfig.TargetDepth) or 6, if zdef ~= nil then zdef.MinDepth else 1, if zdef ~= nil then zdef.MaxDepth else 30)
		end
	end

	-- Consume bait only after every validation passed.
	local newInv, consumed, consumeReason = nil, false, "consume_failed"
	if type(FishingInventory.consumeBait) == "function" then
		newInv, consumed, consumeReason = FishingInventory.consumeBait(inv, baitKey, 1)
	else
		newInv, consumed, consumeReason = inv, false, "consume_unavailable"
	end
	if not consumed or newInv == nil then
		rejectCast(player, "Out of bait")
		return
	end
	profile.inv = sanitizeInv(newInv)
	requestSave(player)

	local sessionId = HttpService:GenerateGUID(false)
	local bobberPos = Vector3.new(target.X, surfaceY, target.Z)
	local session = {
		player = player,
		sessionId = sessionId,
		token = newToken(),
		state = States.Casting or "Casting",
		rodKey = rodKey,
		baitKey = baitKey,
		rodOrigin = Vector3.new(rodOrigin.X, rodOrigin.Y, rodOrigin.Z),
		target = bobberPos,
		targetXZ = Vector3.new(target.X, 0, target.Z),
		zone = zone,
		depth = depth,
		reefCast = reefCast,
		castAt = now,
		action = "Idle",
		steer = 0,
		lastActionAt = 0,
		hookAt = nil,
		perfectHook = false,
		speciesKey = nil,
		speciesRecord = nil,
		speciesWeight = nil,
		spec = nil,
		fight = nil,
		biteAt = nil,
		fightLastTick = nil,
	}
	sessions[player] = session
	updateQa()
	emitState(player, session, States.Casting or "Casting", {
		CastAt = now,
		Inventory = inventorySummary(player),
	})

	task.delay(CAST_DURATION, function()
		local s = sessions[player]
		if s ~= session or session.token ~= s.token then
			return
		end
		if s.state ~= (States.Casting or "Casting") then
			return
		end
		local t = nowSeconds()
		if not isCharacterAlive(player) then
			sendIdle(player, "You cannot fish right now")
			return
		end
		local rng = Random.new()
		local opts = getWeatherOpts(player)
		if s.reefCast == true and LanternReefConfig ~= nil then
			opts.LanternReef = true
			opts.ReefSpeciesBonus = LanternReefConfig.FishingBonus
			local dbg = getPoolDebug()
			dbg:SetAttribute("QA_LanternReefCasts", (tonumber(dbg:GetAttribute("QA_LanternReefCasts")) or 0) + 1)
		end
		if opts.FishShoal == true then
			local dbg = getPoolDebug()
			dbg:SetAttribute("FishingShoalBonus", true)
			dbg:SetAttribute("QA_FishShoalCasts", (tonumber(dbg:GetAttribute("QA_FishShoalCasts")) or 0) + 1)
		end
		local species, totalWeight = FishCatalog.selectEligibleSpecies(s.zone, s.depth, s.baitKey, rng, opts)
		if species == nil then
			sendIdle(player, "Nothing is biting here")
			return
		end
		if s.reefCast == true then
			local dbg = getPoolDebug()
			dbg:SetAttribute("QA_LanternReefLastSpecies", tostring(species.Key))
		end
		local weight = 0
		if type(FishCatalog.rollWeight) == "function" then
			weight = FishCatalog.rollWeight(species, rng)
		else
			local okR, r = pcall(function()
				return rng:NextNumber()
			end)
			if not okR or type(r) ~= "number" then
				r = 0.5
			end
			weight = species.WeightMin + (species.WeightMax - species.WeightMin) * r
		end
		local biteDelay = 3.0
		if type(FishCatalog.rollBiteDelay) == "function" then
			biteDelay = FishCatalog.rollBiteDelay(species, rng)
		elseif isFiniteNumber(species.BiteMin) and isFiniteNumber(species.BiteMax) then
			local okR, r = pcall(function()
				return rng:NextNumber()
			end)
			if not okR or type(r) ~= "number" then
				r = 0.5
			end
			biteDelay = species.BiteMin + (species.BiteMax - species.BiteMin) * r
		end
		biteDelay = clamp(tonumber(biteDelay) or 3.0, 0.8, 9.0)
		s.speciesRecord = species
		s.speciesKey = species.Key
		s.speciesWeight = clamp(tonumber(weight) or species.WeightMin, species.WeightMin, species.WeightMax)
		s.biteAt = t + biteDelay
		s.speciesOpts = opts
		s.state = States.Waiting or "Waiting"
		emitState(player, s, States.Waiting or "Waiting", {
			WaitingSince = t,
		})
		task.delay(biteDelay, function()
			local s2 = sessions[player]
			if s2 ~= s or s.token ~= s2.token or s.state ~= (States.Waiting or "Waiting") then
				return
			end
			local bt = s2.biteAt or nowSeconds()
			s2.state = States.BiteWindow or "BiteWindow"
			emitState(player, s2, States.BiteWindow or "BiteWindow", {
				BiteAt = bt,
				WindowEnd = bt + HOOK_WINDOW,
				Window = HOOK_WINDOW,
			})
			emitGameplayAudio("Fishing.Bite")
			-- Late-hook expiry (window + grace + small scheduling margin).
			task.delay(HOOK_WINDOW + HOOK_GRACE + 0.05, function()
				local s3 = sessions[player]
				if s3 ~= s or s.token ~= s3.token or s3.state ~= (States.BiteWindow or "BiteWindow") then
					return
				end
				failSession(player, s3, "Escaped", "The fish slipped away - missed the bite")
			end)
		end)
	end)
end

-- ---------------------------------------------------------------------------
-- Fight lifecycle
-- ---------------------------------------------------------------------------
local function failureResult(player, session, outcome, reason)
	local payload = {
		SessionId = session and session.sessionId or nil,
		Outcome = outcome,
		Success = false,
		Reason = reason,
		ServerTime = nowSeconds(),
	}
	catchResultRemote:FireClient(player, payload)
end

failSession = function(player, session, outcome, reason)
	if session == nil or sessions[player] ~= session then
		return
	end
	local t = nowSeconds()
	lastEndAt[player] = t
	session.state = outcome
	session.token = newToken()
	session.spec = nil
	session.fight = nil
	session.speciesKey = nil
	failureResult(player, session, outcome, reason)
	sendIdle(player, reason)
end

local function startFight(player, session, now)
	local species = session.speciesRecord
	if species == nil then
		failSession(player, session, "Escaped", "The fish got away")
		return
	end
	local rng = Random.new()
	local opts = session.speciesOpts or getWeatherOpts()
	local spec = FishingMath.buildFishSpec(session.speciesKey, session.speciesWeight, session.rodKey, rng, opts)
	if spec == nil then
		failSession(player, session, "Escaped", "The fish got away")
		return
	end
	local hookOffset = now - (session.biteAt or now)
	local perfect = hookOffset >= 0 and hookOffset <= PERFECT_HOOK_GRACE
	local state = FishingMath.newFightState(spec, now)
	-- Server-calculated perfect-hook initial advantage (short window only).
	if perfect and type(state) == "table" then
		state.Progress = clamp((state.Progress or 0) + PERFECT_HOOK_PROGRESS_BONUS, 0, 1)
		local maxT = tonumber(state.MaxTension) or tonumber(spec.MaxTension) or 100
		state.Tension = math.max(state.Tension or 0, maxT * 0.25)
	end
	session.spec = spec
	session.fight = state
	session.perfectHook = perfect
	session.hookAt = now
	session.action = "Idle"
	session.steer = 0
	session.fightLastTick = now
	session.state = States.Fighting or "Fighting"
	session.token = newToken()
	emitState(player, session, States.Fighting or "Fighting", {
		PerfectHook = perfect,
		Fight = {
			Progress = state.Progress,
			Tension = state.Tension,
			MaxTension = state.MaxTension or spec.MaxTension,
			Stamina = state.Stamina,
			MaxStamina = state.MaxStamina,
			TimeLeft = state.TimeLeft,
			SurgeLeft = state.SurgeLeft or 0,
			Exhausted = state.Exhausted == true,
		},
		SafeBandMin = FightCfg.SafeBandMin or 0.25,
		SafeBandMax = FightCfg.SafeBandMax or 0.78,
	})
	emitFightUpdate(player, session, state)
end

local function computeQuality(species, weight)
	if species == nil or not isFiniteNumber(weight) then
		return "Common"
	end
	local span = (species.WeightMax or weight) - (species.WeightMin or 0)
	local ratio = 0
	if span > 0 then
		ratio = clamp((weight - species.WeightMin) / span, 0, 1)
	end
	if ratio >= 0.85 then
		return "Trophy"
	elseif ratio >= 0.55 then
		return "Fine"
	end
	return "Common"
end

local function finishCatch(player, session, now)
	local species = session.speciesRecord or FishCatalog.Get(session.speciesKey)
	local spec = session.spec
	if species == nil or spec == nil then
		failSession(player, session, "Escaped", "The fish got away")
		return
	end
	local profile = profiles[player]
	local inv = profile and profile.inv
	if inv == nil then
		failSession(player, session, "Escaped", "Inventory unavailable")
		return
	end
	local weight = clamp(tonumber(spec.Weight) or tonumber(session.speciesWeight) or species.WeightMin, species.WeightMin, species.WeightMax)
	local rng = Random.new()
	local catchId = nil
	if type(FishingInventory.generateCatchId) == "function" then
		catchId = FishingInventory.generateCatchId(rng, now)
	end
	if type(catchId) ~= "string" then
		catchId = "catch_" .. tostring(session.sessionId):sub(1, 18) .. "_" .. tostring(math.floor(now * 1000) % 100000000)
	end
	local catch = {
		CatchId = catchId,
		Species = species.Key,
		DisplayName = species.DisplayName,
		Rarity = species.Rarity,
		Weight = weight,
		Quality = computeQuality(species, weight),
		Rod = session.rodKey,
		Bait = session.baitKey,
		CaughtAt = now,
	}
	local newInv, ok, reason = nil, false, "grant_failed"
	if type(FishingInventory.addCatch) == "function" then
		newInv, ok, reason = FishingInventory.addCatch(inv, catch)
	elseif type(FishingInventory.grantCatch) == "function" then
		newInv, ok, reason = FishingInventory.grantCatch(inv, catch)
	end
	if not ok or newInv == nil then
		failSession(player, session, "LineSnapped", "Creel is full - the fish broke free")
		return
	end
	profile.inv = sanitizeInv(newInv)
	requestSave(player)
	totalCatches += 1
	-- Gameplay addon hook: session raw-fish inventory / Atlas discovery / tutorial.
	pcall(function()
		local tide = ReplicatedStorage:FindFirstChild("TempestTide")
		local events = tide and tide:FindFirstChild("GameplayEvents")
		local caught = events and events:FindFirstChild("FishingCaught")
		if caught ~= nil and caught:IsA("BindableEvent") then
			caught:Fire(player.UserId, catch)
		end
	end)
	emitGameplayAudio("Fishing.Catch")

	local summary = inventorySummary(player)
	lastEndAt[player] = now
	session.state = States.Caught or "Caught"
	session.token = newToken()
	local payload = {
		SessionId = session.sessionId,
		Outcome = "Caught",
		Success = true,
		ServerTime = now,
		Catch = catch,
		Inventory = summary,
		PerfectHook = session.perfectHook == true,
	}
	emitState(player, session, States.Caught or "Caught", {
		Catches = summary and summary.Catches or nil,
	})
	catchResultRemote:FireClient(player, payload)
	session.speciesKey = nil
	session.speciesRecord = nil
	session.spec = nil
	session.fight = nil
	sessions[player] = nil
	stateRemote:FireClient(player, {
		State = States.Idle or "Idle",
		ServerTime = nowSeconds(),
		Inventory = summary,
	})
	updateQa()
end

emitFightUpdate = function(player, session, state)
	if session == nil or state == nil then
		return
	end
	local maxTension = tonumber(state.MaxTension) or 0
	fightUpdateRemote:FireClient(player, {
		SessionId = session.sessionId,
		ServerTime = nowSeconds(),
		Progress = state.Progress,
		Tension = state.Tension,
		MaxTension = maxTension,
		Stamina = state.Stamina,
		MaxStamina = state.MaxStamina,
		TimeLeft = state.TimeLeft,
		Elapsed = state.Elapsed,
		FishDirection = state.FishDirection,
		Surge = (state.SurgeLeft or 0) > 0,
		Exhausted = state.Exhausted == true,
		SafeBandMin = FightCfg.SafeBandMin or 0.25,
		SafeBandMax = FightCfg.SafeBandMax or 0.78,
	})
end

local function tickFight(player, session, now)
	local dt = now - (session.fightLastTick or now)
	session.fightLastTick = now
	if dt <= 0 then
		return
	end
	if dt > 0.5 then
		dt = 0.5
	end
	-- Life/range validation runs in the central heartbeat before this tick.
	local input = { Action = session.action, Steer = session.steer }
	local newState = FishingMath.step(session.fight, input, session.spec, dt)
	if type(newState) ~= "table" then
		failSession(player, session, "Escaped", "The fish got away")
		return
	end
	session.fight = newState
	if newState.Snapped == true or newState.Status == "LineSnapped" then
		lastEndAt[player] = now
		session.state = "LineSnapped"
		session.token = newToken()
		session.spec = nil
		session.fight = nil
		session.speciesKey = nil
		failureResult(player, session, "LineSnapped", "The line snapped - ease off the tension")
		sendIdle(player, "The line snapped")
		return
	elseif newState.Caught == true or newState.Status == "Caught" then
		finishCatch(player, session, now)
		return
	elseif newState.Escaped == true or newState.Status == "Escaped" then
		failSession(player, session, "Escaped", "The fish escaped - keep reeling before the timer runs out")
		return
	end
	emitFightUpdate(player, session, newState)
end

-- ---------------------------------------------------------------------------
-- Hook / action / cancel handlers
-- ---------------------------------------------------------------------------
local function handleHook(player, payload)
	local now = nowSeconds()
	if not allowRate(player, "hook", MAX_HOOK_RPS, now) then
		return
	end
	local sessionId = nil
	if type(payload) == "table" then
		sessionId = payload.SessionId
	end
	local session = activeSession(player)
	if session == nil then
		stateRemote:FireClient(player, { State = States.Idle or "Idle", ServerTime = now, Reason = "No active cast" })
		return
	end
	if sessionId ~= session.sessionId then
		return
	end
	if session.state == (States.Waiting or "Waiting") then
		stateRemote:FireClient(player, {
			SessionId = session.sessionId,
			State = States.Waiting or "Waiting",
			ServerTime = now,
			Reason = "Too soon",
		})
		return
	end
	if session.state ~= (States.BiteWindow or "BiteWindow") then
		return
	end
	if not isCharacterAlive(player) then
		failSession(player, session, "Escaped", "You cannot fish right now")
		return
	end
	local ok, reason = FishingMath.validateHookTiming(now, session.biteAt, HOOK_WINDOW, HOOK_GRACE)
	if not ok then
		if reason == "early" then
			stateRemote:FireClient(player, {
				SessionId = session.sessionId,
				State = States.BiteWindow or "BiteWindow",
				ServerTime = now,
				Reason = "Too soon",
			})
			return
		end
		-- late (or invalid): fish escapes without reward.
		failSession(player, session, "Escaped", "Too late - the fish spat the hook")
		return
	end
	startFight(player, session, now)
end

local function handleAction(player, payload)
	local now = nowSeconds()
	if not allowRate(player, "action", MAX_ACTION_RPS, now) then
		return
	end
	local session = activeSession(player)
	if session == nil or session.state ~= (States.Fighting or "Fighting") then
		return
	end
	local ok, clean = FishingMath.validateActionPayload(payload, session.sessionId)
	if not ok then
		-- Invalid payloads never mutate the fight state.
		return
	end
	session.action = clean.Action
	session.steer = clean.Steer
	session.lastActionAt = now
end

local function handleCancel(player, payload)
	local now = nowSeconds()
	if not allowRate(player, "cancel", CANCEL_RPS, now) then
		return
	end
	local sessionId = type(payload) == "table" and payload.SessionId or nil
	local session = activeSession(player)
	if session == nil then
		return
	end
	if sessionId ~= nil and sessionId ~= session.sessionId then
		return
	end
	lastEndAt[player] = now
	session.state = "Idle"
	session.token = newToken()
	session.speciesKey = nil
	session.spec = nil
	session.fight = nil
	sessions[player] = nil
	cancelRemote:FireClient(player, {
		SessionId = session.sessionId,
		Reason = "Cancelled",
		ServerTime = now,
	})
	stateRemote:FireClient(player, {
		State = States.Idle or "Idle",
		ServerTime = now,
		Reason = "Cancelled",
		Inventory = inventorySummary(player),
	})
	updateQa()
end

-- ---------------------------------------------------------------------------
-- Player lifecycle
-- ---------------------------------------------------------------------------
local function setupPlayer(player)
	rateState[player] = {}
	startLoad(player)
end

local function teardownPlayer(player)
	-- Cancel active session without awarding anything.
	local session = sessions[player]
	if session ~= nil then
		session.state = "Idle"
		session.token = newToken()
		session.speciesKey = nil
		session.spec = nil
		session.fight = nil
		cancelRemote:FireClient(player, {
			SessionId = session.sessionId,
			Reason = "Disconnected",
			ServerTime = nowSeconds(),
		})
	end
	sessions[player] = nil
	lastEndAt[player] = nil
	rateState[player] = nil
	local profile = profiles[player]
	profiles[player] = nil
	if profile ~= nil and profile.inv ~= nil and profile.loaded then
		saveInventoryNow(player.UserId, player.Name, profile.inv)
	end
	updateQa()
end

Players.PlayerAdded:Connect(function(player)
	pcall(function()
		setupPlayer(player)
	end)
end)
for _, player in ipairs(Players:GetPlayers()) do
	pcall(function()
		setupPlayer(player)
	end)
end

Players.PlayerRemoving:Connect(function(player)
	pcall(function()
		teardownPlayer(player)
	end)
end)

-- ---------------------------------------------------------------------------
-- Remote wiring
-- ---------------------------------------------------------------------------
castRemote.OnServerEvent:Connect(function(player, payload)
	pcall(handleCast, player, payload)
end)
hookRemote.OnServerEvent:Connect(function(player, payload)
	pcall(handleHook, player, payload)
end)
actionRemote.OnServerEvent:Connect(function(player, payload)
	pcall(handleAction, player, payload)
end)
cancelRequestRemote.OnServerEvent:Connect(function(player, payload)
	pcall(handleCancel, player, payload)
end)

-- ---------------------------------------------------------------------------
-- Central Heartbeat (10 Hz fight tick, bounded by active sessions)
-- ---------------------------------------------------------------------------
local accumulator = 0
local lastHeartbeat = os.clock()
local heartbeat = RunService.Heartbeat:Connect(function()
	local clockNow = os.clock()
	local elapsed = clockNow - lastHeartbeat
	lastHeartbeat = clockNow
	if elapsed < 0 or elapsed > 1 then
		elapsed = 0
	end
	accumulator += elapsed
	if accumulator < FIGHT_DT then
		return
	end
	-- Consume whole ticks but never spiral more than 2 ticks behind.
	local steps = math.floor(accumulator / FIGHT_DT)
	accumulator -= steps * FIGHT_DT
	if steps > 2 then
		steps = 2
		accumulator = 0
	end
	for _ = 1, steps do
		if next(sessions) == nil then
			break
		end
		local serverNow = nowSeconds()
		for player, session in pairs(sessions) do
			if session ~= nil then
				local alive, root = isCharacterAlive(player)
				if not alive or root == nil then
					pcall(failSession, player, session, "Escaped", "You cannot fish right now")
				elseif (root.Position - session.rodOrigin).Magnitude > MAX_ORIGIN_DISTANCE + 16 then
					pcall(failSession, player, session, "LineSnapped", "You moved too far from the rod")
				elseif session.state == (States.Fighting or "Fighting") then
					pcall(tickFight, player, session, serverNow)
				end
			end
		end
	end
end)

-- ---------------------------------------------------------------------------
-- Shutdown + QA
-- ---------------------------------------------------------------------------
game:BindToClose(function()
	for player, profile in pairs(profiles) do
		if profile ~= nil and profile.inv ~= nil and profile.loaded then
			saveInventoryNow(player.UserId, player.Name, profile.inv)
		end
	end
end)

getPoolDebug():SetAttribute("FishingService", true)
getPoolDebug():SetAttribute("FishingDataStore", DATASTORE_NAME)
updateQa()

return nil
