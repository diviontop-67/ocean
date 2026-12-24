--!strict
--[[
ShipStationService - builds stable tagged station anchors welded to
ExistingShip.ShipRoot and dispatches validated RequestStationAction calls to
ship systems (sail trim, anchor, bilge pump, repair, harpoons, navigation/cargo
hints). Station identity uses StationId attributes, never decorative mesh names.
]]

local Players = game:GetService("Players")
local Workspace = game:GetService("Workspace")
local CollectionService = game:GetService("CollectionService")
local RunService = game:GetService("RunService")

local ShipStationService = {}
ShipStationService.__index = ShipStationService

function ShipStationService.new(ctx: any)
	local self = setmetatable({}, ShipStationService)
	self.Ctx = ctx
	self.Catalog = ctx.StationCatalog
	self.Registry = {}
	self.LastUse = {}
	self.RefreshAccum = 0
	self.Connection = nil
	self.MarkersFolder = nil
	return self
end

function ShipStationService:_computeLocalPosition(spec: any, root: BasePart, deckY: number): Vector3
	local length = tonumber(root:GetAttribute("ShipLength")) or 56
	local beam = tonumber(root:GetAttribute("ShipBeam")) or 18
	local xScale = math.clamp(beam / 18, 0.7, 1.4)
	local zScale = math.clamp(length / 56, 0.8, 1.4)
	local base = spec.Position
	if spec.Id == "Helm" then
		return Vector3.new(0, deckY + 3.4, (length * 0.5) * 0.75)
	end
	local x = math.clamp(base.X * xScale, -beam * 0.42, beam * 0.42)
	local z = math.clamp(base.Z * zScale, -length * 0.42, length * 0.42)
	return Vector3.new(x, deckY + 2.6 + math.max(0, base.Y - 2) * 0.5, z)
end

function ShipStationService:EnsureMarkers(): boolean
	local ship = Workspace:FindFirstChild("ExistingShip")
	if ship == nil or not ship:IsA("Model") then
		return false
	end
	local root = ship:FindFirstChild("ShipRoot") or ship.PrimaryPart
	if root == nil or not root:IsA("BasePart") then
		return false
	end
	local existing = ship:FindFirstChild("TT_Stations")
	if existing ~= nil and #existing:GetChildren() >= #self.Catalog.Order then
		self.MarkersFolder = existing :: Folder
		self:_registerFromFolder(self.MarkersFolder)
		return true
	end
	if existing ~= nil then
		existing:Destroy()
	end
	local folder = Instance.new("Folder")
	folder.Name = "TT_Stations"
	folder.Parent = ship
	self.MarkersFolder = folder
	self.Registry = {}

	local rootCF = root.CFrame
	local deckY = tonumber(root:GetAttribute("ShipDeckY")) or 2.5
	-- Imported ship deck is below root origin; station markers use DeckY directly.
	if deckY <= -1 then
		deckY += 1.5
	end
	for _, stationId in ipairs(self.Catalog.Order) do
		local spec = self.Catalog.Stations[stationId]
		if spec ~= nil then
			local localPos = self:_computeLocalPosition(spec, root, deckY)
			local marker = Instance.new("Part")
			marker.Name = "Station_" .. stationId
			marker.Anchored = false
			marker.Massless = true
			marker.CanCollide = false
			marker.CanTouch = false
			marker.CanQuery = false
			marker.CastShadow = false
			marker.Transparency = 1
			marker.Size = Vector3.new(2, 2, 2)
			marker.CFrame = rootCF * CFrame.new(localPos)
			marker:SetAttribute("StationId", stationId)
			marker:SetAttribute("StationType", spec.Type)
			marker:SetAttribute("DisplayName", spec.DisplayName)
			marker:SetAttribute("MaxUseDistance", spec.MaxUseDistance)
			marker:SetAttribute("RequiresActiveVoyage", spec.RequiresActiveVoyage == true)
			marker:SetAttribute("CooldownSeconds", spec.CooldownSeconds or 0.25)
			marker.Parent = folder
			CollectionService:AddTag(marker, "TT_Station")
			local weld = Instance.new("WeldConstraint")
			weld.Part0 = root
			weld.Part1 = marker
			weld.Parent = marker
			self.Registry[stationId] = {
				Instance = marker,
				Spec = spec,
				Id = stationId,
				Type = spec.Type,
				MaxDistance = spec.MaxUseDistance or 12,
				RequiresActiveVoyage = spec.RequiresActiveVoyage == true,
				Cooldown = spec.CooldownSeconds or 0.25,
			}
		end
	end
	if self.Ctx.ServiceUtil ~= nil then
		self.Ctx.ServiceUtil.setDebugAttribute("StationCount", #self.Catalog.Order)
	end
	return true
end

function ShipStationService:_registerFromFolder(folder: Folder)
	for _, child in ipairs(folder:GetChildren()) do
		if child:IsA("BasePart") then
			local id = child:GetAttribute("StationId")
			if type(id) == "string" and self.Catalog.Stations[id] ~= nil then
				local spec = self.Catalog.Stations[id]
				self.Registry[id] = {
					Instance = child,
					Spec = spec,
					Id = id,
					Type = tostring(child:GetAttribute("StationType") or spec.Type),
					MaxDistance = tonumber(child:GetAttribute("MaxUseDistance")) or spec.MaxUseDistance or 12,
					RequiresActiveVoyage = child:GetAttribute("RequiresActiveVoyage") == true,
					Cooldown = tonumber(child:GetAttribute("CooldownSeconds")) or spec.CooldownSeconds or 0.25,
				}
				if not CollectionService:HasTag(child, "TT_Station") then
					CollectionService:AddTag(child, "TT_Station")
				end
			end
		end
	end
end

function ShipStationService:GetStationMarker(stationId: string): BasePart?
	local entry = self.Registry[stationId]
	if entry ~= nil and entry.Instance ~= nil and entry.Instance.Parent ~= nil then
		return entry.Instance
	end
	if self.MarkersFolder ~= nil then
		self:_registerFromFolder(self.MarkersFolder)
		entry = self.Registry[stationId]
		if entry ~= nil and entry.Instance ~= nil then
			return entry.Instance
		end
	end
	return nil
end

function ShipStationService:IsNearStation(player: Player, stationId: string, extraMargin: number?): boolean
	if player == nil or player.Parent ~= Players then
		return false
	end
	local entry = self.Registry[stationId]
	if entry == nil or entry.Instance == nil or entry.Instance.Parent == nil then
		self:EnsureMarkers()
		entry = self.Registry[stationId]
	end
	if entry == nil or entry.Instance == nil then
		return false
	end
	local root = self.Ctx.ServiceUtil ~= nil and self.Ctx.ServiceUtil.getCharacterRoot(player) or nil
	if root == nil then
		return false
	end
	local maxDist = (entry.MaxDistance or 12) + 2 + (extraMargin or 0)
	return (root.Position - entry.Instance.Position).Magnitude <= maxDist
end

function ShipStationService:_fireResult(player: Player, stationId: string, success: boolean, message: string?, extra: any?)
	if self.Ctx.Remotes ~= nil and self.Ctx.Remotes.StationResult ~= nil then
		local payload: any = {
			StationId = stationId,
			Success = success,
			Message = message or "",
		}
		if type(extra) == "table" then
			for k, v in pairs(extra) do
				payload[k] = v
			end
		end
		pcall(function()
			self.Ctx.Remotes.StationResult:FireClient(player, payload)
		end)
	end
	if self.Ctx.Remotes ~= nil and self.Ctx.Remotes.StationState ~= nil then
		local root = self.Ctx.ServiceUtil ~= nil and self.Ctx.ServiceUtil.getShipRoot() or nil
		local state: any = {
			StationId = stationId,
			AnchorState = self.Ctx.Anchor ~= nil and self.Ctx.Anchor:GetState() or "Raised",
			SailTrim = root ~= nil and tonumber(root:GetAttribute("StationSailTrim")) or 0,
			Cargo = self.Ctx.Cargo ~= nil and self.Ctx.Cargo:GetSummary() or nil,
		}
		pcall(function()
			self.Ctx.Remotes.StationState:FireClient(player, state)
		end)
	end
end

function ShipStationService:HandleAction(player: Player, stationId: string, action: string): boolean
	if player == nil or player.Parent ~= Players then
		return false
	end
	if type(stationId) ~= "string" or #stationId < 1 or #stationId > 48 then
		return false
	end
	if type(action) ~= "string" or #action < 1 or #action > 32 then
		return false
	end
	local entry = self.Registry[stationId]
	if entry == nil then
		self:EnsureMarkers()
		entry = self.Registry[stationId]
	end
	if entry == nil or entry.Instance == nil or entry.Instance.Parent == nil then
		return false
	end
	if self.Ctx.ServiceUtil == nil then
		return false
	end
	local sessionId = self.Ctx.ServiceUtil.getPlayerSessionId(player)
	if sessionId == nil then
		return false
	end
	local phase = self.Ctx.Voyage ~= nil and self.Ctx.Voyage.Phase or "AwaitingValidatedPlayers"
	if entry.RequiresActiveVoyage and phase ~= "ActiveVoyage" and phase ~= "MonsterEncounter" then
		self:_fireResult(player, stationId, false, "Not underway.")
		return false
	end
	if not self:IsNearStation(player, stationId) then
		self:_fireResult(player, stationId, false, "Too far from station.")
		return false
	end
	local now = os.clock()
	local perPlayer = self.LastUse[player]
	if perPlayer == nil then
		perPlayer = {}
		self.LastUse[player] = perPlayer
	end
	if now - (perPlayer[stationId] or 0) < (entry.Cooldown or 0.25) then
		return false
	end
	perPlayer[stationId] = now

	if stationId == "Helm" then
		if self.Ctx.Tutorial ~= nil then
			pcall(function()
				self.Ctx.Tutorial:Show(player, "Helm")
			end)
		end
		self:_fireResult(player, stationId, true, "Take the wheel to steer.")
		return true
	end

	if entry.Type == "SailTrim" then
		local root = self.Ctx.ServiceUtil.getShipRoot()
		if root == nil then
			return false
		end
		local current = tonumber(root:GetAttribute("StationSailTrim")) or 0
		local delta = if action == "Increase" then 0.25 elseif action == "Decrease" then -0.25 elseif action == "Set" then 0 else 0
		if delta == 0 and action ~= "Set" then
			self:_fireResult(player, stationId, false, "Unknown sail action.")
			return false
		end
		local nextTrim = math.clamp(current + delta, -1, 1)
		root:SetAttribute("StationSailTrim", nextTrim)
		if self.Ctx.AudioEvent ~= nil then
			pcall(self.Ctx.AudioEvent, "Ship.Sail.Trim")
		end
		if self.Ctx.Tutorial ~= nil then
			pcall(function()
				self.Ctx.Tutorial:Show(player, "SailTrim")
			end)
		end
		self:_fireResult(player, stationId, true, string.format("Sail trim %+d%%", math.floor(nextTrim * 100 + 0.5)))
		return true
	end

	if entry.Type == "Anchor" then
		local anchor = self.Ctx.Anchor
		if anchor == nil then
			return false
		end
		local ok, reason
		if action == "Lower" or action == "Raise" or action == "Toggle" then
			ok, reason = anchor:RequestToggle(player)
		else
			ok, reason = false, "Unknown anchor action"
		end
		self:_fireResult(player, stationId, ok == true, if ok then tostring(reason) else tostring(reason), { AnchorState = anchor:GetState() })
		return ok == true
	end

	if entry.Type == "BilgePump" then
		local damage = self.Ctx.ShipDamage
		if damage == nil then
			return false
		end
		local removed = damage:PumpBurst(7)
		self:_fireResult(player, stationId, true, string.format("Pumped bilge (%d removed).", math.floor(removed + 0.5)), { BilgeRemoved = removed })
		return true
	end

	if entry.Type == "Repair" then
		local damage = self.Ctx.ShipDamage
		if damage == nil then
			return false
		end
		local side = if stationId == "RepairPointPort" then "Port" elseif stationId == "RepairPointStarboard" then "Starboard" else nil
		local zone = if type(damage.RepairWorstLeakForSide) == "function" and side ~= nil
			then damage:RepairWorstLeakForSide(side, 0.4)
			else damage:RepairWorstLeak(0.4)
		if zone == nil then
			self:_fireResult(player, stationId, false, if side ~= nil then "No active leaks on this side." else "No active leaks.")
			return false
		end
		self:_fireResult(player, stationId, true, "Patched leak at " .. tostring(zone) .. ".", { ZoneId = zone })
		return true
	end

	if entry.Type == "Harpoon" then
		local monsters = self.Ctx.Monsters
		if monsters == nil then
			self:_fireResult(player, stationId, false, "Harpoons ready.")
			return false
		end
		local ok, message = monsters:FireHarpoon(player, stationId)
		self:_fireResult(player, stationId, ok == true, message)
		return ok == true
	end

	if entry.Type == "Cooker" then
		self:_fireResult(player, stationId, true, "Use the galley panel to cook or eat fish.")
		return true
	end
	if entry.Type == "Cargo" then
		local summary = self.Ctx.Cargo ~= nil and self.Ctx.Cargo:GetSummary() or { UsedUnits = 0, MaxUnits = 100, EstimatedMarks = 0 }
		self:_fireResult(player, stationId, true, string.format("Hold %d/%d · est. %d Marks", summary.UsedUnits, summary.MaxUnits, summary.EstimatedMarks), { Cargo = summary })
		return true
	end
	if entry.Type == "Navigation" then
		self:_fireResult(player, stationId, true, "Navigation table ready.")
		return true
	end
	if entry.Type == "Fishing" then
		self:_fireResult(player, stationId, true, "Cast from the rail with your rod.")
		return true
	end
	self:_fireResult(player, stationId, true, "Station ready.")
	return true
end

function ShipStationService:Start()
	self:EnsureMarkers()
	if self.Ctx.Remotes ~= nil and self.Ctx.Remotes.RequestStationAction ~= nil then
		self.Ctx.Remotes.RequestStationAction.OnServerEvent:Connect(function(player, stationId, action)
			if type(stationId) ~= "string" or #stationId < 1 or #stationId > 48 then
				return
			end
			if type(action) ~= "string" or #action < 1 or #action > 32 then
				return
			end
			pcall(function()
				self:HandleAction(player, stationId, action)
			end)
		end)
	end
	self.Connection = RunService.Heartbeat:Connect(function(dt)
		self.RefreshAccum += dt
		if self.RefreshAccum >= 2 then
			self.RefreshAccum = 0
			if self.MarkersFolder == nil or self.MarkersFolder.Parent == nil then
				local ship = Workspace:FindFirstChild("ExistingShip")
				if ship ~= nil then
					self:EnsureMarkers()
				end
			end
		end
	end)
end

function ShipStationService:RemovePlayer(player: Player)
	self.LastUse[player] = nil
end

function ShipStationService:Stop()
	if self.Connection ~= nil then
		pcall(function()
			self.Connection:Disconnect()
		end)
		self.Connection = nil
	end
end

return ShipStationService
