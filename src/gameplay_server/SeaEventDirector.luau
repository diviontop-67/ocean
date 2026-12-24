--!strict
--[[
SeaEventDirector - deterministic per-voyage ambient event scheduler (2-3 events,
never during MonsterEncounter, first after ~75-115 s). Spawns Floating Cargo,
Fish Shoal and Distress Light greybox events in open water; recovery adds
server-rolled loot to shared cargo; events expire and clean up.
]]

local Workspace = game:GetService("Workspace")
local Players = game:GetService("Players")

local SeaEventDirector = {}
SeaEventDirector.__index = SeaEventDirector

local EVENT_TYPES = { "FloatingCargo", "FishShoal", "DistressLight" }

function SeaEventDirector.new(ctx: any)
	local self = setmetatable({}, SeaEventDirector)
	self.Ctx = ctx
	self.Rng = Random.new(1)
	self.SessionId = nil
	self.Active = false
	self.Elapsed = 0
	self.Spawned = 0
	self.MaxEvents = 3
	self.NextAt = 75
	self.LastType = nil
	self.ActiveEvents = {}
	self.EventCounter = 0
	return self
end

function SeaEventDirector:ResetForVoyage(sessionId: string?, seed: number?)
	self:CleanupAll()
	self.SessionId = sessionId
	self.Rng = Random.new(math.floor(tonumber(seed) or 1) % 2147483647)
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

function SeaEventDirector:_spawnPosition(): Vector3?
	local root = self.Ctx.ServiceUtil ~= nil and self.Ctx.ServiceUtil.getShipRoot() or nil
	if root == nil then
		return nil
	end
	local bounds = (self.Ctx.GameConfig and self.Ctx.GameConfig.MapBounds) or { MinX = -950, MaxX = 750, MinZ = -650, MaxZ = 950 }
	local tunnel = (self.Ctx.GameConfig and self.Ctx.GameConfig.Tunnel) or { SafeZoneMinZ = 285 }
	for attempt = 1, 8 do
		local angle = self.Rng:NextNumber(0, math.pi * 2)
		local radius = self.Rng:NextNumber(110, 175)
		local pos = root.Position + Vector3.new(math.cos(angle) * radius, 0, math.sin(angle) * radius)
		local valid = pos.X > bounds.MinX + 60 and pos.X < bounds.MaxX - 60 and pos.Z > bounds.MinZ + 60 and pos.Z < bounds.MaxZ - 60
		if pos.Z >= tunnel.SafeZoneMinZ - 40 then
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
	self.EventCounter += 1
	local eventId = "Event_" .. tostring(self.EventCounter)
	local folder = self:_eventFolder()
	local entry = {
		EventId = eventId,
		EventType = eventType,
		Position = pos,
		Parts = {},
		ExpiresAt = Workspace:GetServerTimeNow() + 150,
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
		self:_notice(nil, {
			Kind = "Event",
			EventType = eventType,
			Title = "Floating cargo sighted",
			Body = "Steer close to recover drifting salvage.",
			WorldPosition = pos,
			ExpiresAt = entry.ExpiresAt,
		})
	elseif eventType == "FishShoal" then
		for i = 1, 8 do
			local offset = Vector3.new(math.cos(i * 0.9) * (8 + i * 1.6), -0.2, math.sin(i * 0.9) * (8 + i * 1.6))
			local fish = self:_part(folder, eventId .. "_Fish" .. tostring(i), Vector3.new(1.1, 0.35, 2.2), pos + offset, Color3.fromRGB(150, 172, 186), Enum.Material.SmoothPlastic)
			table.insert(entry.Parts, fish)
		end
		entry.ExpiresAt = Workspace:GetServerTimeNow() + 120
		pcall(function()
			Workspace:SetAttribute("TT_FishShoalActive", true)
			Workspace:SetAttribute("TT_FishShoalPosition", pos)
		end)
		self:_notice(nil, {
			Kind = "Event",
			EventType = eventType,
			Title = "Unusual fish shoal",
			Body = "Fish are gathering near the surface.",
			WorldPosition = pos,
			ExpiresAt = entry.ExpiresAt,
		})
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
		self:_notice(nil, {
			Kind = "Event",
			EventType = eventType,
			Title = "Distress light",
			Body = "A flare burns in the distance.",
			WorldPosition = pos,
			ExpiresAt = entry.ExpiresAt,
		})
	else
		return false
	end
	table.insert(self.ActiveEvents, entry)
	if self.Ctx.ServiceUtil ~= nil then
		self.Ctx.ServiceUtil.incrementCounter("QA_AmbientEventsSpawned", 1)
		self.Ctx.ServiceUtil.setDebugAttribute("ActiveAmbientEvents", #self.ActiveEvents)
	end
	return true
end

function SeaEventDirector:_removeEvent(index: number, entry: any)
	for _, part in ipairs(entry.Parts) do
		pcall(function()
			part:Destroy()
		end)
	end
	if entry.EventType == "FishShoal" then
		pcall(function()
			Workspace:SetAttribute("TT_FishShoalActive", false)
		end)
	end
	table.remove(self.ActiveEvents, index)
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
				self:_notice(nil, {
					Kind = "EventRecovered",
					EventType = entry.EventType,
					Title = "Salvage recovered",
					Body = tostring(message or "Added to ship cargo."),
					WorldPosition = entry.Position,
					Loot = loot,
					ExpiresAt = now + 4,
				})
			else
				self:_notice(nil, {
					Kind = "Event",
					EventType = entry.EventType,
					Title = "No room for salvage",
					Body = tostring(message or "The hold is full."),
					WorldPosition = entry.Position,
					ExpiresAt = now + 4,
				})
			end
			self:_removeEvent(i, entry)
		elseif expired then
			self:_removeEvent(i, entry)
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

function SeaEventDirector:CleanupAll()
	for i = #self.ActiveEvents, 1, -1 do
		self:_removeEvent(i, self.ActiveEvents[i])
	end
	table.clear(self.ActiveEvents)
	pcall(function()
		Workspace:SetAttribute("TT_FishShoalActive", false)
	end)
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
end

function SeaEventDirector:Stop()
	self.Active = false
	if self.Connection ~= nil then
		pcall(function()
			self.Connection:Disconnect()
		end)
		self.Connection = nil
	end
	self:CleanupAll()
end

return SeaEventDirector
