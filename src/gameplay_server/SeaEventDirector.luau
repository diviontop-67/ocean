--!strict
--[[
SeaEventDirector - deterministic per-voyage ambient event scheduler (2-3 events,
never during MonsterEncounter, first after ~75-115 s). Spawns Floating Cargo,
Fish Shoal and Distress Light events in open water; recovery adds
server-rolled loot to shared cargo; events expire and clean up.

Payloads fired on Remotes.SeaEventNotice:
  Kind = "EventStarted"   (Title/Body/WorldPosition/ExpiresAt + EventId, Seed,
                           SpawnTime, InitialYaw, InitialDrift, VisualKey)
  Kind = "EventRecovered" (existing salvage toast fields + Loot + event identity)
  Kind = "EventExpired"   (removal notice: expiry/reset/stop; Reason may be
                           "Expired", "CargoFull", "Reset" or "Stop")
SendActiveEventsToPlayer(player) re-sends live events as EventStarted snapshots
(Snapshot = true) for late joiners / state requests. Start() also listens to
Remotes.RequestGameplayState and calls it automatically (throttled so an
explicit call from the bootstrap handler does not duplicate the snapshot).
]]

local Workspace = game:GetService("Workspace")

local SeaEventDirector = {}
SeaEventDirector.__index = SeaEventDirector

local EVENT_TYPES = { "FloatingCargo", "FishShoal", "DistressLight" }

local DEFAULT_VISUAL_KEYS = {
	FloatingCargo = "Surface_CargoRaft_A",
	FishShoal = "FishShoal_A",
	DistressLight = "Surface_DistressLifeboat_A",
}
SeaEventDirector.DefaultVisualKeys = DEFAULT_VISUAL_KEYS

local EVENT_TITLES = {
	FloatingCargo = "Floating cargo sighted",
	FishShoal = "Unusual fish shoal",
	DistressLight = "Distress light",
}

local EVENT_BODIES = {
	FloatingCargo = "Steer close to recover drifting salvage.",
	FishShoal = "Fish are gathering near the surface.",
	DistressLight = "A flare burns in the distance.",
}

local EXPIRED_TITLES = {
	FloatingCargo = "Floating cargo lost",
	FishShoal = "Fish shoal dispersed",
	DistressLight = "Distress light faded",
}

local EXPIRED_BODIES = {
	FloatingCargo = "The drifting salvage slipped away.",
	FishShoal = "The shoal has moved on.",
	DistressLight = "The flare has burned out.",
}

local SEED_MOD = 2147483647

-- Server-only scheduled-event hook owned by WorldNetworkAuthority. Fires only
-- when the authority bindable exists; existing remotes/presentations unchanged.
local function publishScheduledEvent(descriptor: any): ()
	local okLookup, bindable = pcall(function()
		local serverStorage = game:GetService("ServerStorage")
		if serverStorage == nil then
			return nil
		end
		local found = serverStorage:FindFirstChild("WorldNetworkAuthorityPublishEvent")
		if found ~= nil and found:IsA("BindableEvent") then
			return found
		end
		return nil
	end)
	if not okLookup or bindable == nil then
		return
	end
	pcall(function()
		bindable:Fire(descriptor)
	end)
end

function SeaEventDirector.new(ctx: any)
	local self = setmetatable({}, SeaEventDirector)
	self.Ctx = ctx
	self.Rng = Random.new(1)
	self.VoyageSeed = 1
	self.SessionId = nil
	self.Active = false
	self.Elapsed = 0
	self.Spawned = 0
	self.MaxEvents = 3
	self.NextAt = 75
	self.LastType = nil
	self.ActiveEvents = {}
	self.EventCounter = 0
	self.RequestConnection = nil
	self.SnapshotSent = {}
	return self
end

function SeaEventDirector:_visualKeyFor(eventType: string): string
	local config: any = self.Ctx ~= nil and self.Ctx.GameConfig or nil
	local ambient: any = config ~= nil and config.AmbientEvents or nil
	local typeConfig: any = ambient ~= nil and ambient[eventType] or nil
	if type(typeConfig) == "table" and type(typeConfig.VisualKey) == "string" and typeConfig.VisualKey ~= "" then
		return typeConfig.VisualKey
	end
	return DEFAULT_VISUAL_KEYS[eventType] or ""
end

function SeaEventDirector:_nextEventSeed(): number
	local state = math.floor(tonumber(self.VoyageSeed) or 1) % SEED_MOD
	if state <= 0 then
		state = 1
	end
	-- Park-Miller steps; exact in double precision and independent of self.Rng
	-- so adding seeds/yaw does not shift the existing type/position sequence.
	for _ = 1, 4 + self.EventCounter do
		state = (state * 48271) % SEED_MOD
	end
	return state
end

function SeaEventDirector:ResetForVoyage(sessionId: string?, seed: number?)
	self:CleanupAll()
	self.SessionId = sessionId
	self.VoyageSeed = math.floor(tonumber(seed) or 1)
	self.Rng = Random.new(self.VoyageSeed % SEED_MOD)
	self.Active = sessionId ~= nil
	self.Elapsed = 0
	self.Spawned = 0
	local config = self.Ctx.GameConfig
	self.MaxEvents = (config and config.Timings and config.Timings.AmbientMaxPerVoyage) or 3
	local minFirst = (config and config.Timings and config.Timings.AmbientFirstMin) or 75
	local maxFirst = (config and config.Timings and config.Timings.AmbientFirstMax) or 115
	self.NextAt = self.Rng:NextNumber(minFirst, maxFirst)
	self.LastType = nil
	self.EventCounter = 0
	table.clear(self.SnapshotSent)
end

function SeaEventDirector:_chooseType(): string
	local choices = {}
	for _, eventType in ipairs(EVENT_TYPES) do
		if eventType ~= self.LastType then
			table.insert(choices, eventType)
		end
	end
	if #choices == 0 then
		return EVENT_TYPES[1]
	end
	return choices[self.Rng:NextInteger(1, #choices)]
end

function SeaEventDirector:_notice(player: Player?, payload: any)
	if self.Ctx.Remotes == nil or self.Ctx.Remotes.SeaEventNotice == nil then
		return
	end
	if player ~= nil then
		pcall(function()
			self.Ctx.Remotes.SeaEventNotice:FireClient(player, payload)
		end)
		return
	end
	local sessionId = self.SessionId
	local crew = self.Ctx.ServiceUtil ~= nil and self.Ctx.ServiceUtil.getCrewPlayersInSession(sessionId) or {}
	for _, p in ipairs(crew) do
		pcall(function()
			self.Ctx.Remotes.SeaEventNotice:FireClient(p, payload)
		end)
	end
end

function SeaEventDirector:_addEventIdentity(payload: any, entry: any): any
	payload.EventId = entry.EventId
	payload.EventType = entry.EventType
	payload.WorldPosition = entry.Position
	payload.Seed = entry.Seed
	payload.SpawnTime = entry.SpawnTime
	payload.InitialYaw = entry.InitialYaw
	payload.InitialDrift = entry.InitialDrift
	payload.VisualKey = entry.VisualKey
	return payload
end

function SeaEventDirector:_startedPayload(entry: any, snapshot: boolean?): any
	local payload: any = self:_addEventIdentity({
		Kind = "EventStarted",
		Title = EVENT_TITLES[entry.EventType] or "Sea event",
		Body = EVENT_BODIES[entry.EventType] or "",
		ExpiresAt = entry.ExpiresAt,
	}, entry)
	if snapshot == true then
		payload.Snapshot = true
	end
	return payload
end

function SeaEventDirector:_expiredPayload(entry: any, now: number, reason: string?): any
	return self:_addEventIdentity({
		Kind = "EventExpired",
		Title = EXPIRED_TITLES[entry.EventType] or "Event ended",
		Body = EXPIRED_BODIES[entry.EventType] or "The opportunity has passed.",
		ExpiresAt = now,
		Reason = reason or "Expired",
	}, entry)
end

function SeaEventDirector:_spawnPosition(): Vector3?
	local root = self.Ctx.ServiceUtil ~= nil and self.Ctx.ServiceUtil.getShipRoot() or nil
	if root == nil then
		return nil
	end
	local bounds = (self.Ctx.GameConfig and self.Ctx.GameConfig.MapBounds) or { MinX = -950, MaxX = 750, MinZ = -650, MaxZ = 950 }
	local tunnel = (self.Ctx.GameConfig and self.Ctx.GameConfig.Tunnel) or { PortalCenter = Vector3.new(-420, 0, 270) }
	local portal = tunnel.PortalCenter or Vector3.new(-420, 0, 270)
	for attempt = 1, 8 do
		local angle = self.Rng:NextNumber(0, math.pi * 2)
		local radius = self.Rng:NextNumber(110, 175)
		local pos = root.Position + Vector3.new(math.cos(angle) * radius, 0, math.sin(angle) * radius)
		local valid = pos.X > bounds.MinX + 60 and pos.X < bounds.MaxX - 60 and pos.Z > bounds.MinZ + 60 and pos.Z < bounds.MaxZ - 60
		-- Reject only the finite tunnel/cave corridor and its waterfall mouth;
		-- the open ocean all around it (including the +Z side) is valid water.
		local dx = pos.X - portal.X
		local dz = pos.Z - portal.Z
		if math.abs(dx) < 78 and dz > -35 and dz < 230 then
			valid = false
		end
		if math.sqrt(dx * dx + dz * dz) < 70 then
			valid = false
		end
		if valid and self.Ctx.POICatalog ~= nil then
			for _, place in pairs(self.Ctx.POICatalog.Places) do
				local d = Vector3.new(pos.X - place.Position.X, 0, pos.Z - place.Position.Z).Magnitude
				if d < 90 then
					valid = false
					break
				end
			end
		end
		if valid then
			return Vector3.new(pos.X, 1.0, pos.Z)
		end
	end
	return nil
end

function SeaEventDirector:_eventFolder(): Folder
	local greybox = Workspace:FindFirstChild("TT_Greybox")
	local parent = greybox
	if parent == nil then
		parent = Workspace
	end
	local existing = parent:FindFirstChild("AmbientEvents")
	if existing ~= nil and existing:IsA("Folder") then
		return existing
	end
	local folder = Instance.new("Folder")
	folder.Name = "AmbientEvents"
	folder.Parent = parent
	return folder
end

function SeaEventDirector:_part(parent: Instance, name: string, size: Vector3, position: Vector3, color: Color3, material: Enum.Material, shape: Enum.PartType?): Part
	local part = Instance.new("Part")
	part.Name = name
	part.Anchored = true
	part.CanCollide = false
	part.CanTouch = false
	part.CanQuery = false
	part.CastShadow = false
	part.Size = size
	part.CFrame = CFrame.new(position)
	part.Color = color
	part.Material = material
	if shape ~= nil then
		part.Shape = shape
	end
	part.Parent = parent
	return part
end

function SeaEventDirector:_spawnEvent(eventType: string, rng: Random): boolean
	local pos = self:_spawnPosition()
	if pos == nil then
		return false
	end
	local now = Workspace:GetServerTimeNow()
	self.EventCounter += 1
	local eventId = "Event_" .. tostring(self.EventCounter)
	local stateSeed = self:_nextEventSeed()
	local eventRng = Random.new(stateSeed)
	local initialYaw = eventRng:NextNumber(0, math.pi * 2)
	local driftAngle = eventRng:NextNumber(0, math.pi * 2)
	local driftSpeed = eventRng:NextNumber(0.04, 0.14)
	local initialDrift = Vector3.new(math.cos(driftAngle) * driftSpeed, 0, math.sin(driftAngle) * driftSpeed)
	local visualKey = self:_visualKeyFor(eventType)
	local lifetime = if eventType == "FishShoal" then 120 else 150
	local folder = self:_eventFolder()
	local entry = {
		EventId = eventId,
		EventType = eventType,
		Position = pos,
		Parts = {},
		ExpiresAt = now + lifetime,
		SpawnTime = now,
		Seed = stateSeed,
		InitialYaw = initialYaw,
		InitialDrift = initialDrift,
		VisualKey = visualKey,
		RecoverRadius = 30,
		Recovered = false,
		LootTable = nil,
	}
	if eventType == "FloatingCargo" then
		local crate = self:_part(folder, eventId .. "_Crate", Vector3.new(3, 2.2, 3), pos, Color3.fromRGB(92, 68, 45), Enum.Material.WoodPlanks)
		local crate2 = self:_part(folder, eventId .. "_Crate2", Vector3.new(2.2, 1.8, 2.2), pos + Vector3.new(4, -0.2, 2), Color3.fromRGB(76, 55, 38), Enum.Material.WoodPlanks)
		table.insert(entry.Parts, crate)
		table.insert(entry.Parts, crate2)
		entry.LootTable = "AmbientCargo"
		entry.RecoverRadius = 32
	elseif eventType == "FishShoal" then
		for i = 1, 8 do
			local offset = Vector3.new(math.cos(i * 0.9) * (8 + i * 1.6), -0.2, math.sin(i * 0.9) * (8 + i * 1.6))
			local fish = self:_part(folder, eventId .. "_Fish" .. tostring(i), Vector3.new(1.1, 0.35, 2.2), pos + offset, Color3.fromRGB(150, 172, 186), Enum.Material.SmoothPlastic)
			table.insert(entry.Parts, fish)
		end
		pcall(function()
			Workspace:SetAttribute("TT_FishShoalActive", true)
			Workspace:SetAttribute("TT_FishShoalPosition", pos)
		end)
	elseif eventType == "DistressLight" then
		local flare = self:_part(folder, eventId .. "_Flare", Vector3.new(1.4, 1.4, 1.4), pos + Vector3.new(0, 4, 0), Color3.fromRGB(255, 186, 120), Enum.Material.Neon, Enum.PartType.Ball)
		local light = Instance.new("PointLight")
		light.Color = Color3.fromRGB(255, 170, 90)
		light.Brightness = 2.4
		light.Range = 55
		light.Shadows = false
		light.Parent = flare
		local cache = self:_part(folder, eventId .. "_Cache", Vector3.new(2.6, 2, 2.6), pos, Color3.fromRGB(68, 52, 38), Enum.Material.WoodPlanks)
		table.insert(entry.Parts, flare)
		table.insert(entry.Parts, cache)
		entry.LootTable = "DistressCache"
		entry.RecoverRadius = 35
	else
		return false
	end
	table.insert(self.ActiveEvents, entry)
	self:_notice(nil, self:_startedPayload(entry))
	self:_publishScheduledEvent(entry)
	if self.Ctx.ServiceUtil ~= nil then
		self.Ctx.ServiceUtil.incrementCounter("QA_AmbientEventsSpawned", 1)
		self.Ctx.ServiceUtil.setDebugAttribute("ActiveAmbientEvents", #self.ActiveEvents)
	end
	return true
end

function SeaEventDirector:_publishScheduledEvent(entry: any, durationOverride: number?)
	if type(entry) ~= "table" then
		return
	end
	local sessionId = self.SessionId
	if type(sessionId) ~= "string" or #sessionId < 1 or #sessionId > 64 then
		local ok, ws = pcall(function()
			return Workspace:GetAttribute("TT_VoyageSessionId")
		end)
		if ok and type(ws) == "string" and #ws >= 1 and #ws <= 64 then
			sessionId = ws
		end
	end
	if type(sessionId) ~= "string" or sessionId == "" then
		return
	end
	local spawnTime = tonumber(entry.SpawnTime) or 0
	local duration = durationOverride
	if duration == nil then
		duration = math.max(0, (tonumber(entry.ExpiresAt) or spawnTime) - spawnTime)
	end
	publishScheduledEvent({
		EventId = entry.EventId,
		SessionId = sessionId,
		Type = "SeaEvent:" .. tostring(entry.EventType),
		Seed = tonumber(entry.Seed) or 1,
		StartTime = spawnTime,
		Position = entry.Position,
		Duration = math.max(0, duration),
	})
end

function SeaEventDirector:_removeEvent(index: number, entry: any, reason: string?, now: number?)
	for _, part in ipairs(entry.Parts or {}) do
		pcall(function()
			part:Destroy()
		end)
	end
	table.remove(self.ActiveEvents, index)
	if entry.EventType == "FishShoal" then
		local stillActive = false
		for _, other in ipairs(self.ActiveEvents) do
			if other.EventType == "FishShoal" then
				stillActive = true
				break
			end
		end
		if not stillActive then
			pcall(function()
				Workspace:SetAttribute("TT_FishShoalActive", false)
			end)
		end
	end
	if reason == "Expired" or reason == "Reset" or reason == "Stop" then
		self:_notice(nil, self:_expiredPayload(entry, now or Workspace:GetServerTimeNow(), reason))
	end
	do
		local removedAt = now or Workspace:GetServerTimeNow()
		local elapsed = math.max(0, removedAt - (tonumber(entry.SpawnTime) or removedAt))
		self:_publishScheduledEvent(entry, elapsed)
	end
	if self.Ctx.ServiceUtil ~= nil then
		self.Ctx.ServiceUtil.setDebugAttribute("ActiveAmbientEvents", #self.ActiveEvents)
	end
end

function SeaEventDirector:_updateActiveEvents(now: number)
	local root = self.Ctx.ServiceUtil ~= nil and self.Ctx.ServiceUtil.getShipRoot() or nil
	for i = #self.ActiveEvents, 1, -1 do
		local entry = self.ActiveEvents[i]
		local expired = now >= entry.ExpiresAt
		local recovered = false
		if not expired and entry.LootTable ~= nil and root ~= nil then
			local d = Vector3.new(root.Position.X - entry.Position.X, 0, root.Position.Z - entry.Position.Z).Magnitude
			if d <= entry.RecoverRadius then
				recovered = true
			end
		end
		if recovered then
			local loot = self.Ctx.SalvageLootTables ~= nil and self.Ctx.SalvageLootTables.Roll(entry.LootTable, self.Rng, self.Ctx.ItemCatalog.Items) or {}
			local ok, message = false, "Cargo full."
			if self.Ctx.Cargo ~= nil and self.SessionId ~= nil then
				ok, message = self.Ctx.Cargo:AddItemsToVoyage(self.SessionId, loot, nil)
			end
			if ok then
				local recoveredPayload: any = {
					Kind = "EventRecovered",
					Title = "Salvage recovered",
					Body = tostring(message or "Added to ship cargo."),
					Loot = loot,
					ExpiresAt = now + 4,
				}
				self:_notice(nil, self:_addEventIdentity(recoveredPayload, entry))
			else
				local resolvedPayload: any = {
					Kind = "EventExpired",
					Reason = "CargoFull",
					Title = "No room for salvage",
					Body = tostring(message or "The hold is full."),
					ExpiresAt = now + 4,
				}
				self:_notice(nil, self:_addEventIdentity(resolvedPayload, entry))
			end
			self:_removeEvent(i, entry, "Recovered", now)
		elseif expired then
			self:_removeEvent(i, entry, "Expired", now)
		end
	end
end

function SeaEventDirector:Step(dt: number)
	local now = Workspace:GetServerTimeNow()
	self:_updateActiveEvents(now)
	if not self.Active then
		return
	end
	local phase = self.Ctx.Voyage ~= nil and self.Ctx.Voyage.Phase or "AwaitingValidatedPlayers"
	if phase ~= "ActiveVoyage" then
		return
	end
	if self.Ctx.Monsters ~= nil and type(self.Ctx.Monsters.IsEncounterActive) == "function" and self.Ctx.Monsters:IsEncounterActive() then
		return
	end
	self.Elapsed += math.clamp(tonumber(dt) or 0, 0, 1)
	if self.Spawned >= self.MaxEvents or self.Elapsed < self.NextAt then
		return
	end
	local eventType = self:_chooseType()
	local success = self:_spawnEvent(eventType, self.Rng)
	if success then
		self.Spawned += 1
		self.LastType = eventType
		local config = self.Ctx.GameConfig
		local minNext = (config and config.Timings and config.Timings.AmbientNextMin) or 80
		local maxNext = (config and config.Timings and config.Timings.AmbientNextMax) or 140
		self.NextAt = self.Elapsed + self.Rng:NextNumber(minNext, maxNext)
	else
		self.NextAt = self.Elapsed + 15
	end
end

function SeaEventDirector:ForceSpawn(eventType: string?): (boolean, string?)
	if self.SessionId == nil then
		return false, "NoSession"
	end
	local chosen = eventType or self:_chooseType()
	if not table.find(EVENT_TYPES, chosen) then
		return false, "InvalidEventType"
	end
	local ok = self:_spawnEvent(chosen, self.Rng)
	if ok then
		self.Spawned += 1
		self.LastType = chosen
	end
	return ok, chosen
end

-- Re-sends every live event to one player as EventStarted (Snapshot = true).
-- Call from RequestGameplayState / late-join state delivery.
function SeaEventDirector:SendActiveEventsToPlayer(player: Player?): number
	if player == nil or self.Ctx.Remotes == nil or self.Ctx.Remotes.SeaEventNotice == nil then
		return 0
	end
	local now = Workspace:GetServerTimeNow()
	local live = {}
	local signatureParts = {}
	for _, entry in ipairs(self.ActiveEvents) do
		if not entry.Recovered and entry.ExpiresAt > now then
			table.insert(live, entry)
			table.insert(signatureParts, tostring(entry.EventId) .. ":" .. tostring(entry.ExpiresAt))
		end
	end
	local key = tostring(player.UserId or player)
	local signature = table.concat(signatureParts, "|")
	local previous: any = self.SnapshotSent[key]
	if previous ~= nil and previous.Signature == signature and now - previous.Time < 2 then
		return 0
	end
	if #live == 0 then
		self.SnapshotSent[key] = nil
		return 0
	end
	self.SnapshotSent[key] = { Signature = signature, Time = now }
	for _, entry in ipairs(live) do
		self:_notice(player, self:_startedPayload(entry, true))
	end
	return #live
end

function SeaEventDirector:CleanupAll(reason: string?)
	local now = Workspace:GetServerTimeNow()
	local removalReason = reason or "Reset"
	for i = #self.ActiveEvents, 1, -1 do
		local entry = self.ActiveEvents[i]
		self:_removeEvent(i, entry, removalReason, now)
	end
	table.clear(self.ActiveEvents)
	pcall(function()
		Workspace:SetAttribute("TT_FishShoalActive", false)
	end)
	if self.Ctx.ServiceUtil ~= nil then
		self.Ctx.ServiceUtil.setDebugAttribute("ActiveAmbientEvents", #self.ActiveEvents)
	end
end

function SeaEventDirector:Start()
	if self.Connection ~= nil then
		return
	end
	local RunService = game:GetService("RunService")
	self.Connection = RunService.Heartbeat:Connect(function(dt)
		pcall(function()
			self:Step(dt)
		end)
	end)
	local remotes = self.Ctx ~= nil and self.Ctx.Remotes or nil
	local stateRemote = remotes ~= nil and remotes.RequestGameplayState or nil
	if stateRemote ~= nil and stateRemote:IsA("RemoteEvent") and self.RequestConnection == nil then
		local lastRequestAt = setmetatable({}, { __mode = "k" })
		self.RequestConnection = stateRemote.OnServerEvent:Connect(function(player)
			local nowClock = os.clock()
			local lastAt = lastRequestAt[player]
			if lastAt ~= nil and nowClock - lastAt < 0.5 then
				return
			end
			lastRequestAt[player] = nowClock
			pcall(function()
				self:SendActiveEventsToPlayer(player)
			end)
		end)
	end
end

function SeaEventDirector:Stop()
	self.Active = false
	if self.RequestConnection ~= nil then
		pcall(function()
			self.RequestConnection:Disconnect()
		end)
		self.RequestConnection = nil
	end
	if self.Connection ~= nil then
		pcall(function()
			self.Connection:Disconnect()
		end)
		self.Connection = nil
	end
	self:CleanupAll("Stop")
end

return SeaEventDirector
