--!strict
--[[
ShipStationService - builds stable tagged station anchors welded to
ExistingShip.ShipRoot and dispatches validated RequestStationAction calls to
ship systems (sail trim, anchor, bilge pump, repair, harpoons, navigation/cargo
hints). Station identity uses StationId attributes, never decorative mesh names.
]]

local Players: any = nil
local Workspace: any = nil
local CollectionService: any = nil
local RunService: any = nil
pcall(function()
	Players = game:GetService("Players")
end)
pcall(function()
	Workspace = game:GetService("Workspace")
end)
pcall(function()
	CollectionService = game:GetService("CollectionService")
end)
pcall(function()
	RunService = game:GetService("RunService")
end)

local LayoutModule: any = nil
pcall(function()
	LayoutModule = require("../gameplay_shared/ShipLayout")
end)
if LayoutModule == nil then
	pcall(function()
		local rs = game:GetService("ReplicatedStorage")
		local folder = rs:FindFirstChild("GameplayShared")
		local mod = folder and folder:FindFirstChild("ShipLayout")
		if mod ~= nil then
			LayoutModule = require(mod)
		end
	end)
end

local ShipStationService = {}
ShipStationService.__index = ShipStationService
ShipStationService.Layout = LayoutModule

-- Broken Fleet trap actions and the physical trap markers that may authorise
-- each one for a player who is not seated at the helm. Helm panel access is
-- validated separately via IsHelmSeated (server-derived seat ownership).
ShipStationService.TrapActionMarkers = table.freeze({
	DeployLure = { "BaitSocket", "ReleaseLever", "PortWinchBase", "StarboardWinchBase" },
	RaisePortChain = { "PortGatePost", "PortChainAnchor", "PortWinchBase", "ReleaseLever" },
	RaiseStarboardChain = { "StarboardGatePost", "StarboardChainAnchor", "StarboardWinchBase", "ReleaseLever" },
	WinchTensionStart = { "PortWinchBase", "StarboardWinchBase", "ReleaseLever" },
	WinchTensionStop = { "PortWinchBase", "StarboardWinchBase", "ReleaseLever" },
	Tension = { "PortWinchBase", "StarboardWinchBase", "ReleaseLever" },
	CollectSpecimen = { "TrapCenter", "TrapWeakPointMarker", "ReleaseLever", "PortWinchBase", "StarboardWinchBase" },
	ReleaseTrap = { "ReleaseLever", "PortWinchBase", "StarboardWinchBase", "TrapCenter" },
})
ShipStationService.TrapMarkerMaxDistance = 16
ShipStationService.TrapActionCooldown = 0.15

local function resolveLayout(ctx: any): any
	if LayoutModule ~= nil and type(LayoutModule.computeLayout) == "function" then
		return LayoutModule
	end
	if ctx ~= nil then
		if type(ctx.ShipLayout) == "table" then
			return ctx.ShipLayout
		end
		if ctx.ServiceUtil ~= nil and type(ctx.ServiceUtil.requireShared) == "function" then
			local ok, res = pcall(ctx.ServiceUtil.requireShared, "ShipLayout")
			if ok and type(res) == "table" and type(res.computeLayout) == "function" then
				return res
			end
		end
	end
	return nil
end

--- Normalize a station id/alias to its canonical StationCatalog id.
function ShipStationService.resolveStationId(stationId: any): string?
	if LayoutModule ~= nil and type(LayoutModule.resolveStationId) == "function" then
		return LayoutModule.resolveStationId(stationId)
	end
	if type(stationId) == "string" then
		return stationId
	end
	return nil
end

--- Whether a station is allowlisted for server-derived helm-panel access.
function ShipStationService.isHelmPanelStation(stationId: any, weaponsReady: boolean?): boolean
	if LayoutModule ~= nil and type(LayoutModule.isHelmPanelStation) == "function" then
		return LayoutModule.isHelmPanelStation(stationId, { weaponsReady = weaponsReady == true })
	end
	return false
end

--- Pure access decision (also testable from Lune). ClientFromHelm in state is
-- intentionally ignored; SeatedAtHelm/NearStation are server-derived.
function ShipStationService.resolveStationAccess(state: any): (boolean, string?)
	if LayoutModule ~= nil and type(LayoutModule.canUseStation) == "function" then
		return LayoutModule.canUseStation(state)
	end
	return false, "Station access unavailable."
end

function ShipStationService.new(ctx: any)
	local self = setmetatable({}, ShipStationService)
	self.Ctx = ctx
	self.Catalog = ctx.StationCatalog
	self.Layout = resolveLayout(ctx)
	self.Registry = {}
	self.LastUse = {}
	self.TrapLastUse = {}
	self.TrapActionCooldown = ShipStationService.TrapActionCooldown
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

--- Compute the authoritative layout for the active ship root using its attributes.
function ShipStationService:GetLayout(root: BasePart): any
	local layoutModule = self.Layout or resolveLayout(self.Ctx)
	if layoutModule == nil or type(layoutModule.computeLayout) ~= "function" then
		return nil
	end
	local dims = {
		Length = tonumber(root:GetAttribute("ShipLength")) or 56,
		Beam = tonumber(root:GetAttribute("ShipBeam")) or 18,
		Height = tonumber(root:GetAttribute("ShipHeight")) or 40,
		DeckY = tonumber(root:GetAttribute("ShipDeckY")) or 3.0,
	}
	local ok, layout = pcall(layoutModule.computeLayout, dims)
	if ok and type(layout) == "table" then
		return layout
	end
	return nil
end

--- Prefer a root Attachment Station_<Id> (placed by ShipAssemblySetup from
-- imported markers or layout), else the computed ShipLayout position, else the
-- legacy generic formula.
function ShipStationService:_resolveLocalPosition(stationId: string, spec: any, root: BasePart, layout: any): Vector3
	local attachment = root:FindFirstChild("Station_" .. stationId)
	if attachment ~= nil and attachment:IsA("Attachment") then
		return attachment.Position
	end
	if layout ~= nil then
		local entry = if layout.stations ~= nil then layout.stations[stationId] else nil
		if entry == nil and layout.byName ~= nil then
			entry = layout.byName["Station_" .. stationId]
		end
		if entry ~= nil and entry.position ~= nil then
			return entry.position
		end
	end
	local deckY = tonumber(root:GetAttribute("ShipDeckY")) or 2.5
	if deckY <= -1 then
		deckY += 1.5
	end
	return self:_computeLocalPosition(spec, root, deckY)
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
	if root:GetAttribute("TT_HatchesSecured") == nil then
		pcall(function()
			root:SetAttribute("TT_HatchesSecured", true)
		end)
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
	local layout = self:GetLayout(root)
	for _, stationId in ipairs(self.Catalog.Order) do
		local spec = self.Catalog.Stations[stationId]
		if spec ~= nil then
			local localPos = self:_resolveLocalPosition(stationId, spec, root, layout)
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

--- Current voyage phase from the gameplay context (fallback workspace attr).
function ShipStationService:GetVoyagePhase(): string
	if self.Ctx ~= nil and self.Ctx.Voyage ~= nil and type(self.Ctx.Voyage.Phase) == "string" then
		return self.Ctx.Voyage.Phase
	end
	if Workspace ~= nil then
		local attr = Workspace:GetAttribute("TT_VoyagePhase")
		if type(attr) == "string" and attr ~= "" then
			return attr
		end
	end
	return "AwaitingValidatedPlayers"
end

--- Weapon window readiness: launchers are only helm-panel accessible while
-- the monster is active and vulnerable.
function ShipStationService:GetWeaponsReady(): boolean
	local monsters = if self.Ctx ~= nil then self.Ctx.Monsters else nil
	if monsters == nil then
		return false
	end
	return monsters.Active == true and monsters.Phase == "VulnerableWindow"
end

--- Server-derived seat check: alive Humanoid seated on the HelmSeat that
-- belongs to the active ExistingShip, while the voyage allows helm control.
-- Never reads any client-supplied flag.
function ShipStationService:IsHelmSeated(player: Player): boolean
	if player == nil or player.Parent ~= Players then
		return false
	end
	local phase = self:GetVoyagePhase()
	if LayoutModule ~= nil and type(LayoutModule.isHelmVoyagePhase) == "function" then
		if not LayoutModule.isHelmVoyagePhase(phase) then
			return false
		end
	elseif phase ~= "ActiveVoyage" and phase ~= "MonsterEncounter" and phase ~= "ReturningToTunnel" then
		return false
	end
	local character = player.Character
	if character == nil then
		return false
	end
	local humanoid = character:FindFirstChildOfClass("Humanoid")
	if humanoid == nil or humanoid.Health <= 0 then
		return false
	end
	local seat = humanoid.SeatPart
	if seat == nil or not seat:IsA("Seat") or seat.Name ~= "HelmSeat" then
		return false
	end
	if Workspace == nil then
		return false
	end
	local ship = Workspace:FindFirstChild("ExistingShip")
	if ship == nil or not ship:IsA("Model") then
		return false
	end
	local root = ship:FindFirstChild("ShipRoot") or ship.PrimaryPart
	if root == nil or not root:IsA("BasePart") then
		return false
	end
	if root.Parent ~= ship or not root:IsDescendantOf(ship) then
		return false
	end
	if not seat:IsDescendantOf(ship) then
		return false
	end
	if seat.Occupant ~= nil and seat.Occupant ~= humanoid then
		return false
	end
	return true
end

--- Whether `player` may use `stationId` from the helm panel. When stationId is
-- given, the station must be allowlisted (launchers only when weapons ready).
function ShipStationService:isPlayerSeatedAtHelm(player: Player, stationId: string?): boolean
	if player == nil or player.Parent ~= Players then
		return false
	end
	if stationId ~= nil then
		if not ShipStationService.isHelmPanelStation(stationId, self:GetWeaponsReady()) then
			return false
		end
	end
	return self:IsHelmSeated(player)
end

--- Purely physical proximity check against the station marker (no helm-panel
-- allowance).
function ShipStationService:IsNearStationPhysical(player: Player, stationId: string, extraMargin: number?): boolean
	if player == nil or player.Parent ~= Players then
		return false
	end
	local canonicalId = ShipStationService.resolveStationId(stationId)
	if canonicalId ~= nil then
		stationId = canonicalId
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

--- Physical proximity OR server-derived helm-panel access. Used by sibling
-- services (anchor, cooker, harpoons) alongside their own phase validation.
function ShipStationService:IsNearStation(player: Player, stationId: string, extraMargin: number?): boolean
	if self:IsNearStationPhysical(player, stationId, extraMargin) then
		return true
	end
	local canonicalId = ShipStationService.resolveStationId(stationId) or stationId
	return self:isPlayerSeatedAtHelm(player, canonicalId)
end

--- Broken Fleet trap marker folder (owned by GreyboxWorld).
function ShipStationService:GetTrapFolder(): Instance?
	if Workspace == nil then
		return nil
	end
	local greybox = Workspace:FindFirstChild("TT_Greybox")
	if greybox == nil then
		return nil
	end
	local fleet = greybox:FindFirstChild("BrokenFleet")
	if fleet == nil then
		return nil
	end
	return fleet:FindFirstChild("EnvironmentalTrap")
end

--- Purely physical proximity check against one or more Broken Fleet trap
-- markers. Requires an alive character; no helm-panel allowance.
function ShipStationService:IsNearTrapMarker(player: Player, markers: any?, extraMargin: number?): boolean
	if player == nil or player.Parent ~= Players then
		return false
	end
	local character = player.Character
	if character == nil then
		return false
	end
	local humanoid = character:FindFirstChildOfClass("Humanoid")
	if humanoid == nil or humanoid.Health <= 0 then
		return false
	end
	local folder = self:GetTrapFolder()
	if folder == nil then
		return false
	end
	local root = self.Ctx.ServiceUtil ~= nil and self.Ctx.ServiceUtil.getCharacterRoot(player) or nil
	if root == nil then
		return false
	end
	local names: { string }
	if type(markers) == "string" then
		names = { markers }
	elseif type(markers) == "table" then
		names = markers
	else
		names = { "TrapCenter", "BaitSocket", "ReleaseLever", "PortWinchBase", "StarboardWinchBase", "PortGatePost", "StarboardGatePost" }
	end
	local maxDist = (ShipStationService.TrapMarkerMaxDistance or 16) + (extraMargin or 0)
	for _, markerName in ipairs(names) do
		if type(markerName) == "string" then
			local marker = folder:FindFirstChild(markerName)
			if marker ~= nil and marker:IsA("BasePart") then
				if (root.Position - marker.Position).Magnitude <= maxDist then
					return true
				end
			end
		end
	end
	return false
end

--- Server-derived trap action access: alive crew member in an active voyage
-- phase, either seated at the helm (solo helm-panel access) or physically near
-- the relevant trap marker, with a per-player action cooldown.
function ShipStationService:CanUseTrapAction(player: Player, action: any, opts: any?): (boolean, string, any?)
	if player == nil or player.Parent ~= Players then
		return false, "Unauthorized", nil
	end
	if type(action) ~= "string" or ShipStationService.TrapActionMarkers[action] == nil then
		return false, "InvalidAction", nil
	end
	local character = player.Character
	local humanoid = character ~= nil and character:FindFirstChildOfClass("Humanoid") or nil
	if humanoid == nil or humanoid.Health <= 0 then
		return false, "Unauthorized", nil
	end
	local sessionId = self.Ctx.ServiceUtil ~= nil and self.Ctx.ServiceUtil.getPlayerSessionId(player) or nil
	if sessionId == nil then
		return false, "NotCrew", nil
	end
	local phase = self:GetVoyagePhase()
	if phase ~= "ActiveVoyage" and phase ~= "MonsterEncounter" then
		return false, "NotInVoyage", nil
	end
	local atHelm = self:IsHelmSeated(player)
	local nearMarker = self:IsNearTrapMarker(player, ShipStationService.TrapActionMarkers[action])
	if not atHelm and not nearMarker then
		return false, "NotInRange", { AtHelm = false, NearTrapMarker = false }
	end
	local options = if type(opts) == "table" then opts else {}
	local now = os.clock()
	local cooldown = tonumber(options.Cooldown) or self.TrapActionCooldown or ShipStationService.TrapActionCooldown
	local last = self.TrapLastUse[player]
	if options.CheckOnly ~= true then
		if last ~= nil and now - last < cooldown then
			return false, "RateLimited", { AtHelm = atHelm, NearTrapMarker = nearMarker }
		end
		self.TrapLastUse[player] = now
	end
	return true, "Ok", { AtHelm = atHelm, NearTrapMarker = nearMarker }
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
		if root ~= nil then
			local hatchesSecured = root:GetAttribute("TT_HatchesSecured")
			if hatchesSecured ~= nil then
				state.HatchesSecured = hatchesSecured == true
			end
		end
		pcall(function()
			self.Ctx.Remotes.StationState:FireClient(player, state)
		end)
	end
end

function ShipStationService:HandleAction(player: Player, stationId: string, action: string, clientFromHelm: boolean?): boolean
	if player == nil or player.Parent ~= Players then
		return false
	end
	if type(stationId) ~= "string" or #stationId < 1 or #stationId > 48 then
		return false
	end
	if type(action) ~= "string" or #action < 1 or #action > 32 then
		return false
	end
	-- Accept panel aliases (e.g. "Anchor" / "RepairPort") as canonical IDs.
	local canonicalId = ShipStationService.resolveStationId(stationId)
	if canonicalId ~= nil then
		stationId = canonicalId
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
	-- Server-derived access: helm-panel access requires the alive Humanoid to
	-- actually occupy HelmSeat on the active ExistingShip, a helm-allowed voyage
	-- phase, and an allowlisted station (launchers only when weapons are ready).
	-- The client's fromHelm boolean is deliberately ignored.
	local seatedAtHelm = self:IsHelmSeated(player)
	local nearStation = self:IsNearStationPhysical(player, stationId)
	local allowed, reason = ShipStationService.resolveStationAccess({
		StationId = stationId,
		Action = action,
		Phase = self:GetVoyagePhase(),
		RequiresActiveVoyage = entry.RequiresActiveVoyage == true,
		SeatedAtHelm = seatedAtHelm,
		NearStation = nearStation,
		WeaponsReady = self:GetWeaponsReady(),
		ClientFromHelm = clientFromHelm,
	})
	if not allowed then
		self:_fireResult(player, stationId, false, reason or "Too far from station.")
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
		local root = self.Ctx.ServiceUtil.getShipRoot()
		if root ~= nil and root:GetAttribute("TT_HatchesSecured") == nil then
			-- New voyages start secured; first toggle opens the hatch.
			pcall(function()
				root:SetAttribute("TT_HatchesSecured", true)
			end)
		end
		local currentSecured = root ~= nil and root:GetAttribute("TT_HatchesSecured") == true
		if action == "SecureHatch" or action == "OpenHatch" or action == "Toggle" then
			if root == nil then
				self:_fireResult(player, stationId, false, "Hatch unavailable.", { Cargo = summary })
				return false
			end
			local nextSecured = if action == "SecureHatch" then true
				elseif action == "OpenHatch" then false
				else (not currentSecured)
			root:SetAttribute("TT_HatchesSecured", nextSecured)
			if self.Ctx.AudioEvent ~= nil then
				pcall(self.Ctx.AudioEvent, if nextSecured then "Ship.Hatch.Secure" else "Ship.Hatch.Open")
			end
			self:_fireResult(
				player,
				stationId,
				true,
				if nextSecured then "Cargo hatch secured." else "Cargo hatch opened.",
				{ Cargo = summary, HatchesSecured = nextSecured }
			)
			return true
		end
		if action == "Check" or action == "Menu" then
			self:_fireResult(
				player,
				stationId,
				true,
				if currentSecured then "Cargo hatch secured." else "Cargo hatch open.",
				{ Cargo = summary, HatchesSecured = currentSecured }
			)
			return true
		end
		self:_fireResult(player, stationId, true, string.format("Hold %d/%d · est. %d Marks", summary.UsedUnits, summary.MaxUnits, summary.EstimatedMarks), { Cargo = summary, HatchesSecured = currentSecured })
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
		self.Ctx.Remotes.RequestStationAction.OnServerEvent:Connect(function(player, stationId, action, fromHelm)
			if type(stationId) ~= "string" or #stationId < 1 or #stationId > 48 then
				return
			end
			if type(action) ~= "string" or #action < 1 or #action > 32 then
				return
			end
			-- Validate the optional client hint's type, then ignore its value:
			-- HandleAction derives seat access from server state.
			if fromHelm ~= nil and type(fromHelm) ~= "boolean" then
				return
			end
			pcall(function()
				self:HandleAction(player, stationId, action, fromHelm)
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
	self.TrapLastUse[player] = nil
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
