--!nonstrict
--[[
ShipDeckWaterVfx - client-only pooled green-water deck visuals.

Reads ShipRoot attributes published by ShipDeckWaterController and follows the
root CFrame plus the sector distribution:
  TT_DeckWaterVolume (total), TT_DeckWaterPort, TT_DeckWaterStarboard,
  TT_DeckWaterBow, TT_DeckWaterAft, TT_DeckWater_<Sector>,
  TT_DeckWaterCapacity_<Sector>, TT_DeckWaterArea_<Sector>,
  TT_DeckWaterVisibleDepthCap, TT_DeckWaterOvertopped, TT_DeckWaterMaxScore.

Sector layout mirrors the server's 4-sector share (1/4 each, or 1/5 with an
optional Center): area is derived from TT_DeckWaterArea_<Sector> or from
TT_DeckWaterCapacity_<Sector> / MaxDeckDepth, not a hardcoded 1/5 share.  The
Center sheet is only shown when the server publishes Center attributes.

Pool (bounded, created once under Workspace.ShipDeckWaterVfx or opts.folder):
  * 5 thin translucent sheet hosts (BowPort, BowStarboard, AftPort,
    AftStarboard, Center) - sized/faded by sector volume, slid toward the low
    side using the root CFrame tilt; visible sheet depth is capped at
    TT_DeckWaterVisibleDepthCap (clamped 0.12..0.20 studs).
  * 5 thin foam hosts layered just above each sheet.
  * 6 pooled splash slabs driven one-shot by the server RemoteEvent
    ShipDeckOvertopped (client-local coordinates).
No collision, no query, no touch, no physics: every part is Anchored, Massless,
CanCollide=false, CanQuery=false, CanTouch=false, CastShadow=false.  No
instances are created per frame; slots are recycled.  Cleanup on stop/destroy.

API: new(ship, opts) / start() / stop() / destroy() / getStats()
]]

local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local ShipDeckWaterVfx = {}
ShipDeckWaterVfx.__index = ShipDeckWaterVfx

local SECTOR_ORDER = { "BowPort", "BowStarboard", "AftPort", "AftStarboard" }
local HOST_ORDER = { "BowPort", "BowStarboard", "AftPort", "AftStarboard", "Center" }
local REMOTE_NAME = "ShipDeckOvertopped"
local HIDDEN_CF = CFrame.new(0, -512, 0)
local ZERO = Vector3.new(0, 0, 0)

local DEFAULTS = {
	Length = 56,
	Beam = 18,
	DeckY = 3.0,
	DeckFill = 0.72,
	MaxDeckDepth = 0.22, -- matches controller raw capacity depth (area * MaxDeckDepth)
	MaxVisibleDepth = 0.16, -- studs; sheet depth cap clamped to launch range 0.12..0.20
	SplashCount = 6,
	SheetThickness = 0.12,
	FoamThickness = 0.06,
	VolumeSmoothRate = 8.0,
	SlideTiltRef = 0.55, -- sin(tilt) that maps to full visual slide
	SlideFraction = 0.32,
	SplashLifetime = 0.42,
	SheetColor = Color3.fromRGB(44, 82, 86),
	FoamColor = Color3.fromRGB(198, 214, 216),
}
ShipDeckWaterVfx.DEFAULTS = DEFAULTS

local function clampNum(v, lo, hi)
	if v == nil or v ~= v then
		return lo
	end
	if v < lo then
		return lo
	elseif v > hi then
		return hi
	end
	return v
end

local function clamp01(v)
	if v == nil or v ~= v or v <= 0 then
		return 0
	elseif v >= 1 then
		return 1
	end
	return v
end

local function finiteNum(v, fallback)
	local n = tonumber(v)
	if n == nil or n ~= n or n == math.huge or n == -math.huge then
		return fallback
	end
	return n
end

local function getAttr(inst, name)
	if inst == nil then
		return nil
	end
	local ok, value = pcall(function()
		return inst:GetAttribute(name)
	end)
	if ok then
		return value
	end
	return nil
end

local function readNum(inst, name, fallback)
	local v = getAttr(inst, name)
	if v == nil then
		return fallback
	end
	local n = tonumber(v)
	if n == nil or n ~= n or n == math.huge or n == -math.huge then
		return fallback
	end
	return n
end

local function readBool(inst, name)
	local v = getAttr(inst, name)
	return v == true or v == 1 or (type(v) == "string" and (v == "true" or v == "1"))
end

local function makePart(parent, name, color, size)
	local p = Instance.new("Part")
	p.Name = name
	p.Anchored = true
	p.CanCollide = false
	p.CanQuery = false
	p.CanTouch = false
	p.CastShadow = false
	p.Massless = true
	p.Material = Enum.Material.SmoothPlastic
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	p.Color = color
	p.Transparency = 1
	p.Size = size
	p.CFrame = HIDDEN_CF
	p.Parent = parent
	return p
end

function ShipDeckWaterVfx.new(ship, opts)
	opts = opts or {}
	local self = setmetatable({}, ShipDeckWaterVfx)
	self.ship = ship
	self.opts = opts
	self.config = opts.config
	self.folder = opts.folder or Workspace
	self.remote = opts.remote
	self.remoteConn = nil
	self.conn = nil
	self.started = false
	self.destroyed = false
	self.rig = nil
	self.layout = nil
	self._layoutFromAttrs = false
	self._frameVisibleCap = DEFAULTS.MaxVisibleDepth
	self.sheets = {}
	self.foams = {}
	self.splashes = {}
	self.targetVolumes = {}
	self.displayVolumes = {}
	self._splashCursor = 0
	self._rootCheckAt = 0
	self._remoteCheckAt = 0
	self._discoveredRoot = nil
	self.splashCount = math.clamp(math.floor(finiteNum(opts.splashCount, DEFAULTS.SplashCount)), 0, 8)
	self.volumeSmoothRate = math.max(0.1, finiteNum(opts.volumeSmoothRate, DEFAULTS.VolumeSmoothRate))
	self.stats = {
		visibleSheets = 0,
		activeSplashes = 0,
		totalVolume = 0,
		overtopped = false,
		updates = 0,
	}
	return self
end

function ShipDeckWaterVfx:_getRoot()
	local ship = self.ship
	if ship ~= nil then
		local root = ship.root
		if root ~= nil and root.Parent ~= nil then
			return root
		end
		local model = ship.model
		if model ~= nil then
			local r = model.PrimaryPart
			if r == nil then
				local ok, child = pcall(function()
					return model:FindFirstChild("ShipRoot")
				end)
				if ok then
					r = child
				end
			end
			if r ~= nil then
				return r
			end
		end
	end
	if self.opts.root ~= nil and self.opts.root.Parent ~= nil then
		return self.opts.root
	end
	local now = os.clock()
	if now >= self._rootCheckAt then
		self._rootCheckAt = now + 0.5
		local ok, existing = pcall(function()
			return Workspace:FindFirstChild("ExistingShip")
		end)
		if ok and existing ~= nil then
			local r = existing.PrimaryPart
			if r == nil then
				local ok2, child = pcall(function()
					return existing:FindFirstChild("ShipRoot")
				end)
				if ok2 then
					r = child
				end
			end
			if r ~= nil then
				self._discoveredRoot = r
			end
		end
	end
	if self._discoveredRoot ~= nil and self._discoveredRoot.Parent ~= nil then
		return self._discoveredRoot
	end
	return nil
end

function ShipDeckWaterVfx:_ensureLayout(root)
	if self.layout ~= nil then
		if self._layoutFromAttrs then
			return self.layout
		end
		-- Rebuild once server attributes appear so the fallback 4-sector layout
		-- upgrades to the published capacity/area (and optional Center sheet).
		if
			readNum(root, "TT_DeckWaterCapacity_BowPort", nil) == nil
			and readNum(root, "TT_DeckWaterArea_BowPort", nil) == nil
		then
			return self.layout
		end
	end
	local cfg = if self.config ~= nil and self.config.Ship ~= nil then self.config.Ship else {}
	local length = math.max(4, readNum(root, "ShipLength", finiteNum(cfg.Length, DEFAULTS.Length)))
	local beam = math.max(2, readNum(root, "ShipBeam", finiteNum(cfg.Beam, DEFAULTS.Beam)))
	local deckY = readNum(root, "ShipDeckY", finiteNum(cfg.DeckY, DEFAULTS.DeckY))
	local deckArea = length * beam * DEFAULTS.DeckFill
	local centerCap = readNum(root, "TT_DeckWaterCapacity_Center", nil)
	local hasCenter = centerCap ~= nil and centerCap > 0
	local names = {}
	for _, name in ipairs(SECTOR_ORDER) do
		names[#names + 1] = name
	end
	if hasCenter then
		names[#names + 1] = "Center"
	end
	local share = 1 / #names
	local sectorArea = deckArea * share
	local portX = -math.min(beam * 0.32, beam * 0.5 * 0.9)
	local starboardX = math.min(beam * 0.32, beam * 0.5 * 0.9)
	local bowZ = -math.min(length * 0.32, length * 0.5 * 0.9)
	local aftZ = math.min(length * 0.26, length * 0.5 * 0.9)
	local specs = {
		BowPort = { x = portX, z = bowZ, w = beam * 0.30, d = length * 0.30 },
		BowStarboard = { x = starboardX, z = bowZ, w = beam * 0.30, d = length * 0.30 },
		AftPort = { x = portX, z = aftZ, w = beam * 0.30, d = length * 0.30 },
		AftStarboard = { x = starboardX, z = aftZ, w = beam * 0.30, d = length * 0.30 },
		Center = { x = 0, z = 0, w = beam * 0.30, d = length * 0.26 },
	}
	local layout = {}
	local fromAttrs = false
	for i, name in ipairs(names) do
		local s = specs[name]
		local capAttr = readNum(root, "TT_DeckWaterCapacity_" .. name, nil)
		local areaAttr = readNum(root, "TT_DeckWaterArea_" .. name, nil)
		local area = sectorArea
		if areaAttr ~= nil and areaAttr > 0 then
			area = areaAttr
			fromAttrs = true
		elseif capAttr ~= nil and capAttr > 0 then
			area = capAttr / DEFAULTS.MaxDeckDepth
			fromAttrs = true
		end
		local capacity = if capAttr ~= nil and capAttr > 0 then capAttr else area * DEFAULTS.MaxDeckDepth
		layout[i] = {
			name = name,
			x = s.x,
			z = s.z,
			baseW = s.w,
			baseD = s.d,
			deckY = deckY,
			area = area,
			capacity = capacity,
		}
	end
	self.layout = layout
	self._layoutFromAttrs = fromAttrs
	return layout
end

function ShipDeckWaterVfx:_ensureRig()
	if self.rig ~= nil and self.rig.Parent ~= nil then
		return self.rig
	end
	local rig = Instance.new("Folder")
	rig.Name = "ShipDeckWaterVfx"
	rig.Parent = self.folder
	self.rig = rig
	self.sheets = {}
	self.foams = {}
	for i, name in ipairs(HOST_ORDER) do
		local sheet = makePart(rig, "DeckWaterSheet_" .. name, DEFAULTS.SheetColor, Vector3.new(6, DEFAULTS.SheetThickness, 8))
		local foam = makePart(rig, "DeckWaterFoam_" .. name, DEFAULTS.FoamColor, Vector3.new(6, DEFAULTS.FoamThickness, 8))
		self.sheets[i] = sheet
		self.foams[i] = foam
	end
	self.splashes = {}
	for i = 1, self.splashCount do
		local part = makePart(rig, "DeckWaterSplash_" .. tostring(i), DEFAULTS.FoamColor, Vector3.new(3, 0.2, 0.12))
		self.splashes[i] = {
			part = part,
			active = false,
			life = 0,
			duration = DEFAULTS.SplashLifetime,
			localPos = ZERO,
			strength = 0.5,
			yaw = (i % 2 == 0) and (math.pi * 0.5) or 0,
		}
	end
	return rig
end

function ShipDeckWaterVfx:_ensureRemote()
	if self.remoteConn ~= nil then
		return
	end
	local remote = self.remote
	if remote == nil then
		local now = os.clock()
		if now < self._remoteCheckAt then
			return
		end
		self._remoteCheckAt = now + 1.0
		pcall(function()
			local tide = ReplicatedStorage:FindFirstChild("TempestTide")
			local remotes = tide ~= nil and tide:FindFirstChild("Remotes") or nil
			remote = remotes ~= nil and remotes:FindFirstChild(REMOTE_NAME) or nil
		end)
	end
	if remote ~= nil and remote.OnClientEvent ~= nil then
		self.remote = remote
		local ok, conn = pcall(function()
			return remote.OnClientEvent:Connect(function(a, b, c)
				self:_onOvertopped(a, b, c)
			end)
		end)
		if ok then
			self.remoteConn = conn
		end
	end
end

function ShipDeckWaterVfx:_onOvertopped(a, b, c)
	local localPos = nil
	local strength = 0.6
	if type(a) == "table" then
		if typeof(a.LocalPosition) == "Vector3" then
			localPos = a.LocalPosition
		elseif typeof(a.LocalPos) == "Vector3" then
			localPos = a.LocalPos
		end
		strength = tonumber(a.Strength) or tonumber(a.Score) or strength
	elseif typeof(a) == "Vector3" then
		localPos = a
		strength = tonumber(b) or strength
	else
		if typeof(b) == "Vector3" then
			localPos = b
		end
		strength = tonumber(c) or tonumber(b) or strength
	end
	if localPos == nil or localPos == ZERO then
		return
	end
	if #self.splashes == 0 then
		return
	end
	strength = clamp01(strength)
	self._splashCursor = (self._splashCursor % #self.splashes) + 1
	local slot = self.splashes[self._splashCursor]
	slot.active = true
	slot.life = 0
	slot.strength = strength
	slot.localPos = localPos
	slot.duration = DEFAULTS.SplashLifetime + 0.26 * strength
	slot.yaw = (self._splashCursor % 2 == 0) and 0 or (math.pi * 0.5)
end

function ShipDeckWaterVfx:_targetVolume(root, sector, total, port, star, bow, aft)
	local v = getAttr(root, "TT_DeckWater_" .. sector.name)
	if v ~= nil then
		return math.max(0, finiteNum(v, 0))
	end
	if total <= 0 then
		return 0
	end
	local sideShare = if port + star > 1e-5 then port / (port + star) else 0.5
	local endShare = if bow + aft > 1e-5 then bow / (bow + aft) else 0.5
	if sector.name == "BowPort" then
		return total * endShare * sideShare
	elseif sector.name == "BowStarboard" then
		return total * endShare * (1 - sideShare)
	elseif sector.name == "AftPort" then
		return total * (1 - endShare) * sideShare
	elseif sector.name == "AftStarboard" then
		return total * (1 - endShare) * (1 - sideShare)
	end
	-- Center is only shown when the controller reports Center capacity/volume
	-- (the per-sector attribute path above handles active Center sectors).
	return 0
end

function ShipDeckWaterVfx:_hideAll()
	for i = 1, #self.sheets do
		local sheet = self.sheets[i]
		if sheet ~= nil then
			sheet.Transparency = 1
			sheet.CFrame = HIDDEN_CF
		end
		local foam = self.foams[i]
		if foam ~= nil then
			foam.Transparency = 1
			foam.CFrame = HIDDEN_CF
		end
	end
	for _, slot in ipairs(self.splashes) do
		slot.active = false
		slot.part.Transparency = 1
		slot.part.CFrame = HIDDEN_CF
	end
	self.stats.visibleSheets = 0
	self.stats.activeSplashes = 0
end

function ShipDeckWaterVfx:_updateSector(index, sector, volume, rootCF, slideX, slideZ, overtopped, maxScore)
	local sheet = self.sheets[index]
	local foam = self.foams[index]
	if sheet == nil or foam == nil then
		return
	end
	local capAttr = readNum(self._root, "TT_DeckWaterCapacity_" .. sector.name, nil)
	local capacity = if capAttr ~= nil and capAttr > 0 then capAttr else sector.capacity
	local f = clamp01(volume / math.max(capacity, 1e-3))
	if f <= 0.004 then
		sheet.Transparency = 1
		sheet.CFrame = HIDDEN_CF
		foam.Transparency = 1
		foam.CFrame = HIDDEN_CF
		return
	end
	local visibleCap = clampNum(self._frameVisibleCap or DEFAULTS.MaxVisibleDepth, 0.12, 0.20)
	local depth = math.min(visibleCap, volume / math.max(sector.area, 1e-3))
	local sx = sector.x + slideX * sector.baseW * 0.55
	local sz = sector.z + slideZ * sector.baseD * 0.55
	local y = sector.deckY + depth * 0.55 + 0.09
	local scale = 0.58 + 0.42 * math.sqrt(f)
	local worldCF = rootCF * CFrame.new(sx, y, sz)
	sheet.CFrame = worldCF
	sheet.Size = Vector3.new(sector.baseW * scale, DEFAULTS.SheetThickness, sector.baseD * scale)
	local alpha = clamp01(f / 0.10)
	sheet.Transparency = clampNum(1 - alpha * (0.40 + 0.22 * f), 0.25, 1)

	local foamAlpha = clamp01((f - 0.05) / 0.22)
	if overtopped then
		foamAlpha = math.min(1, foamAlpha * 0.85 + 0.25 * clamp01(maxScore * 1.5))
	end
	if foamAlpha <= 0.004 then
		foam.Transparency = 1
		foam.CFrame = HIDDEN_CF
	else
		foam.CFrame = rootCF * CFrame.new(sx, y + 0.11, sz)
		foam.Size = Vector3.new(sector.baseW * scale * 1.05, DEFAULTS.FoamThickness, sector.baseD * scale * 1.06)
		foam.Transparency = clampNum(1 - foamAlpha * (0.32 + 0.20 * f), 0.25, 1)
	end
	self.stats.visibleSheets += 1
end

function ShipDeckWaterVfx:_updateSplashes(dt, rootCF)
	local active = 0
	for _, slot in ipairs(self.splashes) do
		if slot.active then
			slot.life += dt
			local t = slot.life / math.max(slot.duration, 0.05)
			if t >= 1 then
				slot.active = false
				slot.part.Transparency = 1
				slot.part.CFrame = HIDDEN_CF
			else
				active += 1
				local p = slot.localPos
				local width = (2.0 + 1.6 * slot.strength) * (0.6 + 0.5 * t)
				local height = 0.15 + (1.1 + slot.strength * 1.9) * math.sin(math.min(1, t) * math.pi * 0.5)
				slot.part.CFrame = rootCF * CFrame.new(p.X, p.Y + 0.25 + t * 0.7, p.Z) * CFrame.Angles(0, slot.yaw, 0)
				slot.part.Size = Vector3.new(width, height, 0.12)
				slot.part.Transparency = clampNum(0.22 + 0.72 * t, 0.2, 1)
			end
		end
	end
	self.stats.activeSplashes = active
end

function ShipDeckWaterVfx:_update(dt)
	if self.destroyed then
		return
	end
	local root = self:_getRoot()
	if root == nil then
		if self.rig ~= nil then
			self:_hideAll()
		end
		return
	end
	self._root = root
	local cf = root.CFrame
	if cf == nil then
		self:_hideAll()
		return
	end
	self:_ensureRig()
	self:_ensureRemote()
	local layout = self:_ensureLayout(root)
	local dtSafe = clampNum(finiteNum(dt, 0), 0, 0.1)
	-- Low side in ship-local XZ from the root CFrame (no physics query).
	local gravLocal = cf:VectorToObjectSpace(Vector3.new(0, -1, 0))
	local slideX = clampNum(gravLocal.X / DEFAULTS.SlideTiltRef, -1, 1) * DEFAULTS.SlideFraction
	local slideZ = clampNum(gravLocal.Z / DEFAULTS.SlideTiltRef, -1, 1) * DEFAULTS.SlideFraction

	local total = math.max(0, readNum(root, "TT_DeckWaterVolume", 0))
	local port = math.max(0, readNum(root, "TT_DeckWaterPort", 0))
	local star = math.max(0, readNum(root, "TT_DeckWaterStarboard", 0))
	local bow = math.max(0, readNum(root, "TT_DeckWaterBow", 0))
	local aft = math.max(0, readNum(root, "TT_DeckWaterAft", 0))
	local overtopped = readBool(root, "TT_DeckWaterOvertopped")
	local maxScore = math.max(0, readNum(root, "TT_DeckWaterMaxScore", 0))
	self.stats.totalVolume = total
	self.stats.overtopped = overtopped
	self.stats.visibleSheets = 0

	local smooth = 1 - math.exp(-self.volumeSmoothRate * dtSafe)
	self._frameVisibleCap = clampNum(
		readNum(root, "TT_DeckWaterVisibleDepthCap", DEFAULTS.MaxVisibleDepth),
		0.12,
		0.20
	)
	local centerCap = readNum(root, "TT_DeckWaterCapacity_Center", nil)
	local centerActive = centerCap ~= nil and centerCap > 0
	for i, sector in ipairs(layout) do
		local target = self:_targetVolume(root, sector, total, port, star, bow, aft)
		local current = self.displayVolumes[i] or 0
		self.targetVolumes[i] = target
		current += (target - current) * smooth
		if math.abs(target - current) < 1e-3 then
			current = target
		end
		self.displayVolumes[i] = current
		if sector.name == "Center" and not centerActive then
			local sheet = self.sheets[i]
			local foam = self.foams[i]
			if sheet ~= nil then
				sheet.Transparency = 1
				sheet.CFrame = HIDDEN_CF
			end
			if foam ~= nil then
				foam.Transparency = 1
				foam.CFrame = HIDDEN_CF
			end
		else
			self:_updateSector(i, sector, current, cf, slideX, slideZ, overtopped, maxScore)
		end
	end
	self:_updateSplashes(dtSafe, cf)
	self.stats.updates += 1
end

function ShipDeckWaterVfx:start()
	if self.destroyed or self.started then
		return
	end
	self.started = true
	if self.remote == nil then
		self:_ensureRemote()
	end
	local connection = nil
	if RunService.RenderStepped ~= nil then
		connection = RunService.RenderStepped:Connect(function(dt)
			self:_update(dt)
		end)
	elseif RunService.Heartbeat ~= nil then
		connection = RunService.Heartbeat:Connect(function(dt)
			self:_update(dt)
		end)
	end
	self.conn = connection
end

function ShipDeckWaterVfx:stop()
	self.started = false
	if self.conn ~= nil then
		pcall(function()
			self.conn:Disconnect()
		end)
		self.conn = nil
	end
	if self.rig ~= nil then
		self:_hideAll()
	end
end

function ShipDeckWaterVfx:destroy()
	if self.destroyed then
		return
	end
	self:stop()
	self.destroyed = true
	if self.remoteConn ~= nil then
		pcall(function()
			self.remoteConn:Disconnect()
		end)
		self.remoteConn = nil
	end
	if self.rig ~= nil then
		pcall(function()
			self.rig:Destroy()
		end)
		self.rig = nil
	end
	self.sheets = {}
	self.foams = {}
	self.splashes = {}
	self.displayVolumes = {}
	self.targetVolumes = {}
end

function ShipDeckWaterVfx:getStats()
	return self.stats
end

return ShipDeckWaterVfx
