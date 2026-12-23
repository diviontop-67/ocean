--!nonstrict
--[[
WaterLensDroplets - local screen-space water droplets on the player's vision.

A convincing fake (NOT a real refraction shader): transparent ImageLabels in a
per-player ScreenGui, animated purely on the client.  Three pooled layers:
  A. Immediate impact specks       (quick fade in/out, small droplets)
  B. Larger lens beads             (edges + some centre, clear vision kept)
  C. Runoff streaks / smear        (slide down, fade; 1-2.5 s after stern clear)

Sprites are original transparent PNGs (assets/lens/*, uploaded; IDs recorded in
_asset_ids_tunnel_waterfall.json).  If an asset ID is unavailable a transparent
procedural rounded-bead Frame is used instead.

Public API (module-level; forwards to the local controller):
  onBowCross()
  onHullCross()
  onSternClear()
  clearDrops()
  triggerFullDemo()
  getController()

QA hooks:
  RemoteEvent  ReplicatedStorage.TunnelLensDroplets   (server -> all clients;
                                                       FireAllClients("Bow"|"Hull"|"Stern"|"Clear"|"Demo"))
  BindableEvent ReplicatedStorage.TunnelLensDropletsQA (client-only local QA;
                                                       Event:Fire("Demo"))
  Attribute    Workspace.Tunnel "QA_LensAction"        (string action, e.g. "Demo")

Require this ModuleScript from a LocalScript (or any client script) to boot it:
    local WaterLensDroplets = require(ReplicatedStorage.OceanShared.WaterLensDroplets)
    WaterLensDroplets.triggerFullDemo()
]]

local GuiService = game:GetService("GuiService")
local Lighting = game:GetService("Lighting")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local WaterLensDroplets = {}

local SPRITES = {
	Small = {
		"rbxassetid://100509942809109", -- DropletSmall_01
		"rbxassetid://112986596056602", -- DropletSmall_02
	},
	Large = {
		"rbxassetid://87677205109616", -- DropletLarge_01
		"rbxassetid://105355464371933", -- DropletLarge_02
	},
	Cluster = "rbxassetid://120317233674544", -- DropletCluster_01
	Streak = "rbxassetid://83831418952089", -- DropletStreak_01
	Smear = "rbxassetid://74465975606394", -- WaterSmear_Subtle
}
WaterLensDroplets.Sprites = SPRITES

local DEFAULTS = {
	DisplayOrder = 25,
	MaxDurationAfterStern = 2.4,
	BlurSize = 5,
	BlurDuration = 0.35,
	PoolSpecks = 12,
	PoolBeads = 10,
	PoolStreaks = 8,
	PoolSmears = 2,
}
WaterLensDroplets.Defaults = DEFAULTS

local function isReducedMotion()
	local ok, res = pcall(function()
		local settings = UserSettings()
		if settings ~= nil then
			local gs = settings:GetService("UserGameSettings")
			if gs ~= nil then
				return gs.ReducedMotionEnabled == true
			end
		end
		return false
	end)
	if ok and res == true then
		return true
	end
	local ok2, res2 = pcall(function()
		return GuiService.ReducedMotionEnabled == true
	end)
	return ok2 and res2 == true
end

local Controller = {}
Controller.__index = Controller
WaterLensDroplets.Controller = Controller

local function newSprite(gui, layer, name, imageId, aspect, zIndex)
	local label = Instance.new("ImageLabel")
	label.Name = name
	label.BackgroundTransparency = 1
	label.BorderSizePixel = 0
	label.AnchorPoint = Vector2.new(0.5, 0.5)
	label.Position = UDim2.fromScale(0.5, 0.5)
	label.Size = UDim2.fromOffset(32, 32)
	label.ImageTransparency = 1
	label.ScaleType = Enum.ScaleType.Fit
	label.Rotation = 0
	label.Visible = false
	label.ZIndex = zIndex
	label.Active = false
	label.Parent = layer

	local fallback = nil
	if type(imageId) == "string" and imageId ~= "" then
		label.Image = imageId
	else
		-- Procedural transparent fallback bead (no asset dependency).
		local bead = Instance.new("Frame")
		bead.Name = "FallbackBead"
		bead.BackgroundColor3 = Color3.fromRGB(222, 232, 238)
		bead.BackgroundTransparency = 0.8
		bead.BorderSizePixel = 0
		bead.Size = UDim2.fromScale(1, 1)
		bead.Parent = label
		local corner = Instance.new("UICorner")
		corner.CornerRadius = UDim.new(1, 0)
		corner.Parent = bead
		local stroke = Instance.new("UIStroke")
		stroke.Color = Color3.fromRGB(24, 38, 48)
		stroke.Transparency = 0.5
		stroke.Thickness = 1.5
		stroke.Parent = bead
		local hi = Instance.new("Frame")
		hi.Name = "Highlight"
		hi.BackgroundColor3 = Color3.fromRGB(250, 253, 255)
		hi.BackgroundTransparency = 0.4
		hi.BorderSizePixel = 0
		hi.AnchorPoint = Vector2.new(0.5, 0.5)
		hi.Position = UDim2.fromScale(0.36, 0.32)
		hi.Size = UDim2.fromScale(0.26, 0.18)
		hi.Parent = bead
		local corner2 = Instance.new("UICorner")
		corner2.CornerRadius = UDim.new(1, 0)
		corner2.Parent = hi
		fallback = bead
	end

	return {
		label = label,
		fallback = fallback,
		aspect = aspect,
		active = false,
		visible = false,
		t = 0,
		delay = 0,
		life = 1,
		fadeIn = 0.05,
		fadeOut = 0.4,
		peak = 1,
		nx = 0.5,
		ny = 0.5,
		vnx = 0,
		vny = 0,
		accelY = 0,
		rot = 0,
		rotSpeed = 0,
		pxSize = 40,
		layer = layer,
		imgTrans = 1,
	}
end

function Controller.new(player)
	local self = setmetatable({}, Controller)
	self.Player = player
	self.Time = 0
	self.Ready = false
	self.Reduced = false
	self.Pending = {}
	self.ClearAt = nil
	self.DemoEndAt = nil
	self.LastAction = ""
	self.BlurTimer = 0
	self.BlurSize = 0
	self.ActiveCount = 0
	self.Triggers = 0

	local playerGui = player:WaitForChild("PlayerGui", 30)
	if playerGui == nil then
		return self
	end
	local old = playerGui:FindFirstChild("WaterLensDropletsGui")
	if old ~= nil then
		old:Destroy()
	end
	local gui = Instance.new("ScreenGui")
	gui.Name = "WaterLensDropletsGui"
	gui.DisplayOrder = DEFAULTS.DisplayOrder
	gui.IgnoreGuiInset = true
	gui.ResetOnSpawn = false
	gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
	gui.Parent = playerGui
	self.Gui = gui

	local smearLayer = Instance.new("Folder")
	smearLayer.Name = "LayerC_Smear"
	smearLayer.Parent = gui
	local beadLayer = Instance.new("Folder")
	beadLayer.Name = "LayerB_Beads"
	beadLayer.Parent = gui
	local speckLayer = Instance.new("Folder")
	speckLayer.Name = "LayerA_Specks"
	speckLayer.Parent = gui
	local streakLayer = Instance.new("Folder")
	streakLayer.Name = "LayerC_Streaks"
	streakLayer.Parent = gui
	self.Specks = {}
	for i = 1, DEFAULTS.PoolSpecks do
		local id = SPRITES.Small[((i - 1) % #SPRITES.Small) + 1]
		self.Specks[i] = newSprite(gui, speckLayer, "Speck_" .. i, id, 1, 6)
	end
	self.Beads = {}
	for i = 1, DEFAULTS.PoolBeads do
		local id
		local m = i % 3
		if m == 0 then
			id = SPRITES.Cluster
		elseif m == 1 then
			id = SPRITES.Large[1]
		else
			id = SPRITES.Large[2]
		end
		self.Beads[i] = newSprite(gui, beadLayer, "Bead_" .. i, id, 1, 5)
	end
	self.Streaks = {}
	for i = 1, DEFAULTS.PoolStreaks do
		self.Streaks[i] = newSprite(gui, streakLayer, "Streak_" .. i, SPRITES.Streak, 0.5, 7)
	end
	self.Smears = {}
	for i = 1, DEFAULTS.PoolSmears do
		self.Smears[i] = newSprite(gui, smearLayer, "Smear_" .. i, SPRITES.Smear, 2.0, 4)
	end

	-- Optional very brief global blur (disabled by default, local Lighting only).
	local blur = Lighting:FindFirstChild("WaterLensBlur")
	if blur == nil then
		blur = Instance.new("BlurEffect")
		blur.Name = "WaterLensBlur"
		blur.Enabled = false
		blur.Size = 0
		blur.Parent = Lighting
	end
	self.Blur = blur

	self.Ready = true
	return self
end

function Controller:_viewport()
	local cam = Workspace.CurrentCamera
	if cam ~= nil and cam.ViewportSize.X > 0 and cam.ViewportSize.Y > 0 then
		return cam.ViewportSize.X, cam.ViewportSize.Y
	end
	if self.Gui ~= nil then
		local abs = self.Gui.AbsoluteSize
		if abs.X > 0 and abs.Y > 0 then
			return abs.X, abs.Y
		end
	end
	return 1280, 720
end

function Controller:_acquire(pool)
	for i = 1, #pool do
		local s = pool[i]
		if not s.active then
			return s
		end
	end
	-- All busy: steal the one closest to the end of its life.
	local best, bestRemain = nil, math.huge
	for i = 1, #pool do
		local s = pool[i]
		local remain = s.life - s.t
		if remain < bestRemain then
			best, bestRemain = s, remain
		end
	end
	return best
end

function Controller:_activateSprite(s, opts)
	if s == nil then
		return
	end
	s.active = true
	s.visible = true
	s.t = 0
	s.delay = opts.delay or 0
	s.life = math.max(0.08, opts.life or 1)
	s.fadeIn = opts.fadeIn or 0.05
	s.fadeOut = opts.fadeOut or 0.4
	s.peak = opts.peak or 1
	s.nx = opts.nx or 0.5
	s.ny = opts.ny or 0.5
	s.vnx = opts.vnx or 0
	s.vny = opts.vny or 0
	s.accelY = opts.accelY or 0
	s.rot = opts.rot or 0
	s.rotSpeed = opts.rotSpeed or 0
	s.pxSize = opts.pxSize or 40
	s.imgTrans = 1
	if s.label ~= nil then
		s.label.Visible = true
		s.label.ImageTransparency = 1
		s.label.Rotation = s.rot
		s.label.ZIndex = opts.zIndex or s.label.ZIndex
	end
	if s.fallback ~= nil then
		s.fallback.BackgroundTransparency = 1
		local hi = s.fallback:FindFirstChild("Highlight")
		if hi ~= nil then
			hi.BackgroundTransparency = 1
		end
		local stroke = s.fallback:FindFirstChildOfClass("UIStroke")
		if stroke ~= nil then
			stroke.Transparency = 1
		end
	end
end

function Controller:_deactivateSprite(s)
	s.active = false
	s.visible = false
	if s.label ~= nil then
		s.label.Visible = false
		s.label.ImageTransparency = 1
	end
end

function Controller:_spawnSpeck(opts)
	local s = self:_acquire(self.Specks)
	if s == nil then
		return nil
	end
	opts.life = opts.life or 0.5
	opts.fadeIn = opts.fadeIn or 0.04
	opts.fadeOut = opts.fadeOut or 0.32
	opts.pxSize = opts.pxSize or 16
	self:_activateSprite(s, opts)
	return s
end

function Controller:_spawnBead(opts)
	local s = self:_acquire(self.Beads)
	if s == nil then
		return nil
	end
	opts.life = opts.life or 2.4
	opts.fadeIn = opts.fadeIn or 0.08
	opts.fadeOut = opts.fadeOut or 0.75
	opts.pxSize = opts.pxSize or 86
	self:_activateSprite(s, opts)
	return s
end

function Controller:_spawnStreak(opts)
	local s = self:_acquire(self.Streaks)
	if s == nil then
		return nil
	end
	opts.life = opts.life or 1.0
	opts.fadeIn = opts.fadeIn or 0.06
	opts.fadeOut = opts.fadeOut or 0.35
	opts.pxSize = opts.pxSize or 150
	self:_activateSprite(s, opts)
	return s
end

function Controller:_spawnSmear(opts)
	local s = self:_acquire(self.Smears)
	if s == nil then
		return nil
	end
	opts.life = opts.life or 1.0
	opts.fadeIn = opts.fadeIn or 0.10
	opts.fadeOut = opts.fadeOut or 0.45
	opts.pxSize = opts.pxSize or 360
	self:_activateSprite(s, opts)
	return s
end

function Controller:_edgeBeadParams(vw, vh)
	local reduced = self.Reduced
	local scale = math.clamp(math.min(vw, vh) / 720, 0.65, 1.9)
	local edge = math.random() < 0.5
	local nx = if edge then (if math.random() < 0.5 then 0.10 + math.random() * 0.10 else 0.80 + math.random() * 0.10) else (0.30 + math.random() * 0.40)
	local ny = 0.14 + math.random() * 0.70
	local size = (if edge then 96 + math.random() * 54 else 66 + math.random() * 32) * scale
	if reduced then
		size *= 0.85
	end
	return {
		nx = nx,
		ny = ny,
		pxSize = size,
		rot = (math.random() - 0.5) * (if edge then 28 else 16),
		rotSpeed = 0,
		vny = if reduced then 0 else (3 + math.random() * 5) / vh,
		vnx = if reduced then 0 else (math.random() - 0.5) * 3 / vw,
		peak = 0.82 + math.random() * 0.15,
		life = if reduced then 1.6 + math.random() * 0.7 else 2.6 + math.random() * 0.9,
		fadeIn = 0.08,
		fadeOut = 0.8,
	}
end

function Controller:_pickActiveBead()
	local list = {}
	for i = 1, #self.Beads do
		local s = self.Beads[i]
		if s.active and s.t >= s.delay then
			list[#list + 1] = s
		end
	end
	if #list == 0 then
		return nil
	end
	return list[math.random(1, #list)]
end

function Controller:_noteAction(action)
	self.LastAction = action
	self.Triggers += 1
	if self.Gui ~= nil then
		self.Gui:SetAttribute("LastAction", action)
		self.Gui:SetAttribute("TriggerCount", self.Triggers)
	end
end

-- Layer A + first beads at bow contact.
function Controller:onBowCross()
	if not self.Ready then
		return self
	end
	self.Reduced = isReducedMotion()
	self.ClearAt = nil
	self.DemoEndAt = nil
	self:_noteAction("Bow")
	local vw, vh = self:_viewport()
	local scale = math.clamp(math.min(vw, vh) / 720, 0.65, 1.9)
	local reduced = self.Reduced

	-- Immediate impact specks (Layer A).
	local nSpecks = if reduced then 3 else 8
	for i = 1, nSpecks do
		self:_spawnSpeck({
			nx = 0.12 + math.random() * 0.76,
			ny = 0.10 + math.random() * 0.72,
			pxSize = (9 + math.random() * 14) * scale,
			rot = math.random() * 360,
			rotSpeed = (math.random() - 0.5) * 40,
			vnx = (math.random() - 0.5) * (if reduced then 0 else 0.05),
			vny = (if reduced then 0 else (0.02 + math.random() * 0.05)),
			life = 0.34 + math.random() * 0.30,
			fadeIn = 0.03,
			fadeOut = 0.26,
			peak = 0.82 + math.random() * 0.14,
		})
	end

	-- Larger lens beads (Layer B): mostly edges, occasional centre bead.
	local nBeads = if reduced then 1 else 3
	for i = 1, nBeads do
		local p = self:_edgeBeadParams(vw, vh)
		self:_spawnBead(p)
	end

	-- Subtle film smear at one edge (very transparent sprite).
	if not reduced then
		local left = math.random() < 0.5
		self:_spawnSmear({
			nx = if left then 0.10 else 0.90,
			ny = 0.50 + (math.random() - 0.5) * 0.2,
			pxSize = 300 * scale,
			rot = if left then -6 else 6,
			life = 0.9,
			fadeIn = 0.12,
			fadeOut = 0.50,
			peak = 0.55,
		})
	end
	return self
end

-- Hull crossing: more beads begin, some existing beads start runoff, brief blur.
function Controller:onHullCross()
	if not self.Ready then
		return self
	end
	self.Reduced = isReducedMotion()
	self:_noteAction("Hull")
	local vw, vh = self:_viewport()
	local reduced = self.Reduced

	local nBeads = if reduced then 1 else 3
	for i = 1, nBeads do
		local p = self:_edgeBeadParams(vw, vh)
		p.life = 2.2 + math.random() * 0.7
		self:_spawnBead(p)
	end

	if not reduced then
		for i = 1, 2 do
			local bead = self:_pickActiveBead()
			if bead ~= nil and bead.t < bead.life - 0.5 then
				bead.life = math.min(bead.life, bead.t + 0.85 + math.random() * 0.35)
				bead.fadeOut = 0.75
				-- Streak peels off the bead's screen position.
				local down = 0.18 + math.random() * 0.22
				self:_spawnStreak({
					nx = bead.nx + (math.random() - 0.5) * 0.02,
					ny = bead.ny,
					pxSize = bead.pxSize * (1.65 + math.random() * 0.5),
					rot = (math.random() - 0.5) * 10,
					vny = down / 0.95,
					vnx = (math.random() - 0.5) * 0.02,
					accelY = 0.22,
					delay = 0.05 + i * 0.05,
					life = 0.85 + math.random() * 0.3,
					fadeIn = 0.07,
					fadeOut = 0.40,
					peak = 0.78 + math.random() * 0.12,
				})
			end
		end

		-- Very brief, global, low-strength blur (local Lighting only).
		if self.Blur ~= nil and self.Blur.Parent ~= nil then
			self.Blur.Size = DEFAULTS.BlurSize
			self.Blur.Enabled = true
			self.BlurTimer = DEFAULTS.BlurDuration
		end
	end
	return self
end

-- Stern cleared: streaks slide/fade; everything reaches clear within ~2.4 s.
function Controller:onSternClear()
	if not self.Ready then
		return self
	end
	self.Reduced = isReducedMotion()
	self:_noteAction("Stern")
	local vw, vh = self:_viewport()
	local scale = math.clamp(math.min(vw, vh) / 720, 0.65, 1.9)
	local reduced = self.Reduced
	local clearWindow = if reduced then 1.3 else DEFAULTS.MaxDurationAfterStern - 0.15
	self.ClearAt = self.Time + clearWindow

	-- Shorten remaining beads so they are gone before the window closes.
	local beadFade = if reduced then 0.55 else 0.75
	for i = 1, #self.Beads do
		local s = self.Beads[i]
		if s.active then
			local age = math.max(0, s.t + s.delay)
			local maxEnd = math.max(age + 0.35, clearWindow - 0.25 - math.random() * 0.35)
			if s.life - s.delay > maxEnd then
				s.life = s.delay + maxEnd
			end
			s.fadeOut = math.min(s.fadeOut, beadFade)
		end
	end
	for i = 1, #self.Specks do
		local s = self.Specks[i]
		if s.active then
			s.life = math.min(s.life, s.delay + math.max(0.25, clearWindow * 0.5))
		end
	end

	if not reduced then
		local streakCount = 3
		for i = 1, streakCount do
			local bead = self:_pickActiveBead()
			local nx, ny, size
			if bead ~= nil then
				nx = bead.nx + (math.random() - 0.5) * 0.03
				ny = bead.ny
				size = bead.pxSize * (1.7 + math.random() * 0.6)
			else
				nx = 0.15 + math.random() * 0.70
				ny = 0.12 + math.random() * 0.40
				size = (100 + math.random() * 55) * scale
			end
			local down = math.min(0.46, (ny + 0.34) * (0.55 + math.random() * 0.45))
			local life = 0.85 + math.random() * 0.35
			self:_spawnStreak({
				nx = nx,
				ny = ny,
				pxSize = size,
				rot = (math.random() - 0.5) * 8,
				vny = down / life,
				vnx = (math.random() - 0.5) * 0.015,
				accelY = 0.28,
				delay = i * 0.04,
				life = life,
				fadeIn = 0.06,
				fadeOut = 0.45,
				peak = 0.80 + math.random() * 0.12,
			})
		end
		-- A couple of residual specks as the stern passes through.
		for i = 1, 2 do
			self:_spawnSpeck({
				nx = 0.2 + math.random() * 0.6,
				ny = 0.15 + math.random() * 0.6,
				pxSize = (10 + math.random() * 10) * scale,
				rot = math.random() * 360,
				life = 0.4 + math.random() * 0.2,
				fadeIn = 0.04,
				fadeOut = 0.3,
				peak = 0.7,
				delay = 0.05 + i * 0.05,
			})
		end
	end
	return self
end

function Controller:clearDrops()
	self.Pending = {}
	self.ClearAt = nil
	self.DemoEndAt = nil
	for i = 1, #self.Specks do
		self:_deactivateSprite(self.Specks[i])
	end
	for i = 1, #self.Beads do
		self:_deactivateSprite(self.Beads[i])
	end
	for i = 1, #self.Streaks do
		self:_deactivateSprite(self.Streaks[i])
	end
	for i = 1, #self.Smears do
		self:_deactivateSprite(self.Smears[i])
	end
	if self.Blur ~= nil and self.Blur.Parent ~= nil then
		self.Blur.Enabled = false
		self.Blur.Size = 0
	end
	self.BlurTimer = 0
	self.ActiveCount = 0
	self:_noteAction("Clear")
	return self
end

function Controller:triggerFullDemo()
	if not self.Ready then
		return self
	end
	self:clearDrops()
	local t0 = self.Time
	self:_noteAction("Demo")
	self.Pending = {
		{ at = t0 + 0.05, action = "bow" },
		{ at = t0 + 0.50, action = "hull" },
		{ at = t0 + 1.15, action = "stern" },
	}
	self.DemoEndAt = t0 + 1.15 + DEFAULTS.MaxDurationAfterStern + 0.2
	if self.Gui ~= nil then
		self.Gui:SetAttribute("DemoRunning", true)
		self.Gui:SetAttribute("LastAction", "Demo")
	end
	return self
end

local function updateSprite(self, s, dt, vw, vh)
	if not s.active then
		return false
	end
	if s.delay > 0 then
		-- If this call happens before the sprite's scheduled start, wait.
		s.delay -= dt
		return false
	else
		s.t += dt
	end
	local age = s.t
	local life = s.life
	local alpha
	if age >= life then
		self:_deactivateSprite(s)
		return true
	end
	if age < s.fadeIn then
		alpha = age / math.max(s.fadeIn, 1e-3)
	elseif age > life - s.fadeOut then
		alpha = (life - age) / math.max(s.fadeOut, 1e-3)
	else
		alpha = 1
	end
	alpha = math.clamp(alpha, 0, 1)
	local visibleAlpha = alpha * s.peak
	s.vny += s.accelY * dt
	s.nx += s.vnx * dt
	s.ny += s.vny * dt
	s.rot += s.rotSpeed * dt

	local sizeH = math.max(1, math.floor(s.pxSize + 0.5))
	local sizeW = math.max(1, math.floor(sizeH * s.aspect + 0.5))
	local label = s.label
	if label ~= nil then
		label.Position = UDim2.fromScale(s.nx, s.ny)
		label.Size = UDim2.fromOffset(sizeW, sizeH)
		label.Rotation = s.rot
		if s.fallback == nil then
			label.ImageTransparency = 1 - visibleAlpha
		else
			local bead = s.fallback
			bead.BackgroundTransparency = 1 - visibleAlpha * 0.72
			local hi = bead:FindFirstChild("Highlight")
			if hi ~= nil then
				hi.BackgroundTransparency = 1 - visibleAlpha * 0.6
			end
			local stroke = bead:FindFirstChildOfClass("UIStroke")
			if stroke ~= nil then
				stroke.Transparency = 1 - visibleAlpha * 0.45
			end
		end
	end
	return false
end

function Controller:update(dt)
	if not self.Ready then
		return
	end
	dt = math.clamp(dt or 0, 0, 0.1)
	self.Time += dt

	-- Pending scheduled demo actions.
	if #self.Pending > 0 then
		local remaining = {}
		for i = 1, #self.Pending do
			local p = self.Pending[i]
			if self.Time >= p.at then
				if p.action == "bow" then
					self:onBowCross()
				elseif p.action == "hull" then
					self:onHullCross()
				elseif p.action == "stern" then
					self:onSternClear()
				end
			else
				remaining[#remaining + 1] = p
			end
		end
		self.Pending = remaining
	end

	-- Hard clear deadline after stern clear (1-2.5 s total).
	if self.ClearAt ~= nil and self.Time >= self.ClearAt then
		self.ClearAt = nil
		self.DemoEndAt = nil
		for i = 1, #self.Specks do
			self:_deactivateSprite(self.Specks[i])
		end
		for i = 1, #self.Beads do
			self:_deactivateSprite(self.Beads[i])
		end
		for i = 1, #self.Streaks do
			self:_deactivateSprite(self.Streaks[i])
		end
		for i = 1, #self.Smears do
			self:_deactivateSprite(self.Smears[i])
		end
		if self.Gui ~= nil then
			self.Gui:SetAttribute("DemoRunning", false)
			self.Gui:SetAttribute("ClearedAt", self.Time)
		end
	elseif self.ClearAt == nil and self.ActiveCount == 0 and self.Time >= (self.DemoEndAt or 0) then
		-- Nothing active; make sure blur is off.
		if self.Blur ~= nil and self.Blur.Parent ~= nil and self.Blur.Enabled and self.BlurTimer <= 0 then
			self.Blur.Enabled = false
			self.Blur.Size = 0
		end
	end

	if self.BlurTimer > 0 and self.Blur ~= nil and self.Blur.Parent ~= nil then
		self.BlurTimer -= dt
		local k = math.clamp(self.BlurTimer / DEFAULTS.BlurDuration, 0, 1)
		self.Blur.Size = DEFAULTS.BlurSize * k
		if self.BlurTimer <= 0 then
			self.BlurTimer = 0
			self.Blur.Enabled = false
			self.Blur.Size = 0
		end
	end

	if not self.Gui.Parent then
		return
	end
	local vw, vh = self:_viewport()
	local active = 0
	local pools = { self.Specks, self.Beads, self.Streaks, self.Smears }
	for pi = 1, #pools do
		local pool = pools[pi]
		for i = 1, #pool do
			local s = pool[i]
			if s.active then
				local ended = updateSprite(self, s, dt, vw, vh)
				if not ended and s.active then
					active += 1
				end
			end
		end
	end
	if active ~= self.ActiveCount then
		self.ActiveCount = active
		self.Gui:SetAttribute("ActiveDroplets", active)
	end
end

-- Client bootstrap / module facade ---------------------------------------------
local LocalController = nil

local function dispatchLocal(action, ...)
	local c = LocalController
	if c == nil then
		return
	end
	if type(action) ~= "string" then
		return
	end
	local a = string.lower(action)
	if a == "bow" then
		c:onBowCross()
	elseif a == "hull" then
		c:onHullCross()
	elseif a == "stern" or a == "sternclear" or a == "clear stern" then
		c:onSternClear()
	elseif a == "clear" or a == "cleardrops" or a == "reset" then
		c:clearDrops()
	elseif a == "demo" or a == "full" or a == "triggerfulldemo" then
		c:triggerFullDemo()
	end
end

function WaterLensDroplets.getController()
	return LocalController
end

function WaterLensDroplets.onBowCross()
	if LocalController ~= nil then
		return LocalController:onBowCross()
	end
	return nil
end

function WaterLensDroplets.onHullCross()
	if LocalController ~= nil then
		return LocalController:onHullCross()
	end
	return nil
end

function WaterLensDroplets.onSternClear()
	if LocalController ~= nil then
		return LocalController:onSternClear()
	end
	return nil
end

function WaterLensDroplets.clearDrops()
	if LocalController ~= nil then
		return LocalController:clearDrops()
	end
	return nil
end

function WaterLensDroplets.triggerFullDemo()
	if LocalController ~= nil then
		return LocalController:triggerFullDemo()
	end
	return nil
end

local booted = false
local function bootClient()
	if booted or not RunService:IsClient() then
		return
	end
	booted = true

	local function start(player)
		local ctrl = Controller.new(player)
		LocalController = ctrl
		WaterLensDroplets.LocalController = ctrl

		-- Boot the client-side waterfall runtime too (idle rate modulation,
		-- distance culling, crossing burst dispatch) if the module is deployed.
		local sharedFolder = ReplicatedStorage:FindFirstChild("OceanShared")
		if sharedFolder ~= nil then
			local wfModule = sharedFolder:FindFirstChild("StormWaterfallVfx")
			if wfModule ~= nil and wfModule:IsA("ModuleScript") then
				pcall(require, wfModule)
			end
		end

		local remote = ReplicatedStorage:FindFirstChild("TunnelLensDroplets")
		if remote == nil then
			task.spawn(function()
				local r = ReplicatedStorage:WaitForChild("TunnelLensDroplets", 30)
				if r ~= nil and r:IsA("RemoteEvent") then
					r.OnClientEvent:Connect(dispatchLocal)
				end
			end)
		elseif remote:IsA("RemoteEvent") then
			remote.OnClientEvent:Connect(dispatchLocal)
		end

		-- Local QA BindableEvent (client-only).
		local qa = ReplicatedStorage:FindFirstChild("TunnelLensDropletsQA")
		if qa == nil then
			qa = Instance.new("BindableEvent")
			qa.Name = "TunnelLensDropletsQA"
			qa.Parent = ReplicatedStorage
		end
		qa.Event:Connect(dispatchLocal)

		-- Server attribute QA hook on the Tunnel model.
		task.spawn(function()
			local tunnel = Workspace:WaitForChild("Tunnel", 30)
			if tunnel == nil then
				return
			end
			tunnel:GetAttributeChangedSignal("QA_LensAction"):Connect(function()
				local act = tunnel:GetAttribute("QA_LensAction")
				if typeof(act) == "string" and act ~= "" then
					dispatchLocal(act)
				end
			end)
		end)

		RunService.RenderStepped:Connect(function(dt)
			ctrl:update(dt)
		end)
	end

	if Players.LocalPlayer ~= nil then
		start(Players.LocalPlayer)
	else
		Players:GetPropertyChangedSignal("LocalPlayer"):Once(function()
			if Players.LocalPlayer ~= nil then
				start(Players.LocalPlayer)
			end
		end)
	end
end

if RunService:IsClient() then
	bootClient()
end

return WaterLensDroplets
