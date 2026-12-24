--!strict
--[[
POIService - CollectionService registry for tagged TT_POI landmarks, periodic
discovery checks against the ship, persistent Atlas updates via ProgressionService
and short discovery notices. No contracts or objective checklists.
]]

local Players = game:GetService("Players")
local Workspace = game:GetService("Workspace")
local CollectionService = game:GetService("CollectionService")
local RunService = game:GetService("RunService")

local POIService = {}
POIService.__index = POIService

function POIService.new(ctx: any)
	local self = setmetatable({}, POIService)
	self.Ctx = ctx
	self.ById = {}
	self.Connections = {}
	self.Accum = 0
	self.Announced = {}
	self.LastCheckAt = 0
	return self
end

function POIService:RegisterInstance(instance: Instance)
	if not instance:IsDescendantOf(Workspace) then
		return
	end
	local id = instance:GetAttribute("POIId")
	local poiType = instance:GetAttribute("POIType")
	if type(id) ~= "string" or type(poiType) ~= "string" then
		warn("[POIService] TT_POI missing POIId / POIType: " .. instance:GetFullName())
		return
	end
	local catalogPlace = self.Ctx.POICatalog ~= nil and self.Ctx.POICatalog.Places[id] or nil
	local position = if instance:IsA("BasePart") then instance.Position elseif instance:IsA("Attachment") then instance.WorldPosition else Vector3.zero
	self.ById[id] = {
		Id = id,
		Type = poiType,
		DisplayName = tostring(instance:GetAttribute("DisplayName") or (catalogPlace and catalogPlace.DisplayName) or id),
		Instance = instance,
		Position = position,
		Enabled = instance:GetAttribute("Enabled") ~= false,
		DiscoveryRadius = tonumber(instance:GetAttribute("DiscoveryRadius")) or (catalogPlace and catalogPlace.DiscoveryRadius) or 180,
		ApproachRadius = tonumber(instance:GetAttribute("ApproachRadius")) or (catalogPlace and catalogPlace.ApproachRadius) or 50,
		AtlasXP = tonumber(instance:GetAttribute("AtlasXP")) or (catalogPlace and catalogPlace.AtlasXP) or 0,
	}
	if self.Ctx.ServiceUtil ~= nil then
		self.Ctx.ServiceUtil.setDebugAttribute("POIRegistryCount", #self:GetAllEnabled())
	end
end

function POIService:UnregisterInstance(instance: Instance)
	for id, record in pairs(self.ById) do
		if record.Instance == instance then
			self.ById[id] = nil
		end
	end
end

function POIService:Get(id: string)
	return self.ById[id]
end

function POIService:GetAllEnabled(): { any }
	local list = {}
	for _, record in pairs(self.ById) do
		if record.Enabled and record.Instance ~= nil and record.Instance.Parent ~= nil then
			table.insert(list, record)
		end
	end
	table.sort(list, function(a, b)
		return a.Id < b.Id
	end)
	return list
end

function POIService:_announce(player: Player, record: any, firstTime: boolean)
	if player.Parent ~= Players then
		return
	end
	local now = Workspace:GetServerTimeNow()
	local key = tostring(player.UserId) .. ":" .. record.Id
	if self.Announced[key] == true then
		return
	end
	self.Announced[key] = true
	if firstTime and self.Ctx.AudioEvent ~= nil then
		pcall(self.Ctx.AudioEvent, "POI.Discovery")
	end
	if self.Ctx.Remotes ~= nil and self.Ctx.Remotes.SeaEventNotice ~= nil then
		pcall(function()
			self.Ctx.Remotes.SeaEventNotice:FireClient(player, {
				Kind = "POI",
				POIId = record.Id,
				Title = record.DisplayName,
				Body = if firstTime then "New place discovered." else record.DisplayName .. " sighted.",
				WorldPosition = record.Position,
				ExpiresAt = now + 6,
				FirstTime = firstTime,
			})
		end)
	end
	if self.Ctx.Tutorial ~= nil and record.Id == "BrokenFleet" then
		pcall(function()
			self.Ctx.Tutorial:Show(player, "WreckAnchor")
		end)
	end
end

function POIService:CheckDiscoveries()
	local root = self.Ctx.ServiceUtil ~= nil and self.Ctx.ServiceUtil.getShipRoot() or nil
	if root == nil then
		return
	end
	local sessionId = self.Ctx.Voyage ~= nil and self.Ctx.Voyage.SessionId or nil
	local crew = self.Ctx.ServiceUtil ~= nil and self.Ctx.ServiceUtil.getCrewPlayersInSession(sessionId) or {}
	if #crew == 0 then
		return
	end
	local shipPos = root.Position
	for _, record in pairs(self.ById) do
		if record.Enabled and record.Instance ~= nil and record.Instance.Parent ~= nil then
			local dist = (Vector3.new(record.Position.X, 0, record.Position.Z) - Vector3.new(shipPos.X, 0, shipPos.Z)).Magnitude
			if dist <= record.DiscoveryRadius then
				for _, player in ipairs(crew) do
					local profile = self.Ctx.ProfileAdapter ~= nil and self.Ctx.ProfileAdapter:Get(player) or nil
					if profile ~= nil then
						local discovered = type(profile.Atlas) == "table"
							and type(profile.Atlas.DiscoveredPlaces) == "table"
							and profile.Atlas.DiscoveredPlaces[record.Id] == true
						local firstTime = false
						if not discovered and self.Ctx.Progression ~= nil then
							firstTime = self.Ctx.Progression:AwardDiscovery(player, record.Id, record.AtlasXP) == true
						end
						if discovered or firstTime then
							self:_announce(player, record, firstTime)
						end
					end
				end
			end
		end
	end
end

function POIService:Start()
	for _, inst in ipairs(CollectionService:GetTagged("TT_POI")) do
		self:RegisterInstance(inst)
	end
	table.insert(self.Connections, CollectionService:GetInstanceAddedSignal("TT_POI"):Connect(function(inst)
		self:RegisterInstance(inst)
	end))
	table.insert(self.Connections, CollectionService:GetInstanceRemovedSignal("TT_POI"):Connect(function(inst)
		self:UnregisterInstance(inst)
	end))
	table.insert(self.Connections, RunService.Heartbeat:Connect(function(dt)
		self.Accum += dt
		if self.Accum < 0.25 then
			return
		end
		self.Accum = 0
		self:CheckDiscoveries()
	end))
	-- Re-scan periodically in case runtime markers were added after bootstrap.
	self.ScanAccum = 0
	table.insert(self.Connections, RunService.Heartbeat:Connect(function(dt)
		self.ScanAccum += dt
		if self.ScanAccum < 2 then
			return
		end
		self.ScanAccum = 0
		for _, inst in ipairs(CollectionService:GetTagged("TT_POI")) do
			local id = inst:GetAttribute("POIId")
			if type(id) == "string" and (self.ById[id] == nil or self.ById[id].Instance ~= inst) then
				self:RegisterInstance(inst)
			end
		end
	end))
end

function POIService:ClearAnnouncements()
	table.clear(self.Announced)
end

function POIService:RemovePlayer(player: Player)
	for key in pairs(self.Announced) do
		if string.sub(key, 1, #tostring(player.UserId) + 1) == tostring(player.UserId) .. ":" then
			self.Announced[key] = nil
		end
	end
end

function POIService:Stop()
	for _, c in ipairs(self.Connections) do
		pcall(function()
			c:Disconnect()
		end)
	end
	table.clear(self.Connections)
	table.clear(self.ById)
	table.clear(self.Announced)
end

return POIService
