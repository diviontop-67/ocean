--!nonstrict
--[[
WaterLensDroplets - local screen-space water droplets on the player's vision.

A convincing fake (NOT a real refraction shader): transparent ImageLabels in a
per-player ScreenGui, animated purely on the client.  Three pooled layers:
  A. Immediate impact specks       (quick fade in/out, small droplets)
  B. Larger lens beads             (edges + some centre, clear vision kept)
  C. Runoff streaks / smear        (slide down, fade; 1-2.5 s after stern clear)

Runtime spawning is waterfall-only: droplets appear from the Bow/Hull/Stern/Clear
events sent by the island tunnel waterfall crossing, and are fully cleared
within ~2.4 s after Stern.  Ambient rain/wind exposure and ocean surface splash
no longer spawn droplets (setEnvironment still publishes exposure/shelter/
underwater/wind observability and clears streaks underwater; pure compute*
helpers remain intact for audio/QA).  QA scenario names are still supported as
explicit one-shot demonstrations.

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
                                                       FireAllClients("Bow"|"Hull"|"Stern"|"Clear"|"Demo"
                                                       | "RainLight"|"RainHeavy"|"SplashMedium"|"SplashStrong"
                                                       | "Sheltered"|"DryClear"|"UnderwaterClear"))
  BindableEvent ReplicatedStorage.TunnelLensDropletsQA (client-only local QA;
                                                       Event:Fire("Demo") / scenario names above)
  Attribute    Workspace.Tunnel "QA_LensAction"        (string action or scenario name)

QA attributes (only while the client is running):
  ScreenGui Workspace.<LocalPlayer>.PlayerGui.WaterLensDropletsGui:
    ActiveDroplets, Exposure (alias exposure), SplashCount (alias splashCount),
    RainFactor, RainIntensity, Shelter, Underwater, Scenario, LastAction,
    TriggerCount, DemoRunning, ClearedAt
  Workspace.PoolDebug (mirror, safe to poll from server-side QA):
    LensExposure, LensActiveDroplets, LensSplashCount, LensScenario, LensUnderwater
  Camera immersion state (published by StormOceanClient, immediate on start):
    Workspace.OceanCameraUnderwater (boolean), Workspace.OceanCameraDepth (number),
    Workspace.OceanCameraInCave (boolean), Workspace.StormIndoorFactor (0..1)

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

-- Ambient rain tuning kept in one place so the tests and controller agree.
local AMBIENT = {
	Interval = 0.12, -- ~8.3 Hz spawn cadence (contract: 5-10 Hz)
	MaxRate = 2.5, -- drops/second at full exposure (contract: ~2-3/s)
	WindScale = 0.004, -- wind studs/s -> normalized screen-units/s
	MaxWindDrift = 0.18, -- clamp on projected normalized drift
	RunoffChance = 0.07, -- occasional runoff streak per ambient drop
}
WaterLensDroplets.Ambient = AMBIENT

local function clamp01(v)
	if v ~= v then
		return 0
	end
	if v < 0 then
		return 0
	elseif v > 1 then
		return 1
	end
	return v
end

local function finiteNumber(v, fallback)
	local n = tonumber(v)
	if n == nil or n ~= n or n == math.huge or n == -math.huge then
		return fallback
	end
	return n
end

-- Pure exposure envelope: 0 when dry, underwater or fully sheltered; ~1 at
-- full storm rain in the open. All inputs sanitized/clamped.
function WaterLensDroplets.computeExposure(rainFactor, rainIntensity, shelter, underwater)
	if underwater == true then
		return 0
	end
	local shelterK = clamp01(finiteNumber(shelter, 0))
	if shelterK >= 1 then
		return 0
	end
	local factor = clamp01(finiteNumber(rainFactor, 0))
	local intensity = math.clamp(finiteNumber(rainIntensity, 0), 0, 3)
	if factor <= 0 or intensity <= 0 then
		return 0
	end
	local base = factor * (0.35 + 0.65 * math.min(intensity, 1))
	if intensity > 1 then
		base *= 1 + math.min(intensity - 1, 1) * 0.15
	end
	return clamp01(base * (1 - shelterK))
end

-- Ambient rain spawn rating (drops/second). Full exposure = 2.5/s (within the
-- contract's 2-3/s ceiling); zero whenever computeExposure is zero.
function WaterLensDroplets.computeSpawnRate(exposure)
	return clamp01(finiteNumber(exposure, 0)) * AMBIENT.MaxRate
end

-- Probability that one cadence tick (interval seconds) spawns a drop.
function WaterLensDroplets.computeSpawnProbability(exposure, interval)
	local step = math.max(finiteNumber(interval, AMBIENT.Interval), 1e-4)
	return clamp01(WaterLensDroplets.computeSpawnRate(exposure) * step)
end

local function readVec3(v)
	if v == nil then
		return nil
	end
	local ok, x, y, z = pcall(function()
		return v.X, v.Y, v.Z
	end)
	if ok and type(x) == "number" and type(y) == "number" and type(z) == "number" then
		return x, y, z
	end
	return nil
end

local function readCameraAxes(cf)
	if cf == nil then
		return nil
	end
	local ok, rx, ry, rz, ux, uy, uz = pcall(function()
		local r = cf.RightVector
		local u = cf.UpVector
		return r.X, r.Y, r.Z, u.X, u.Y, u.Z
	end)
	if ok
		and type(rx) == "number" and type(ry) == "number" and type(rz) == "number"
		and type(ux) == "number" and type(uy) == "number" and type(uz) == "number"
	then
		return rx, ry, rz, ux, uy, uz
	end
	return nil
end

-- Project world wind onto camera screen axes (x right, y down in normalized
-- screen units/second) and clamp the drift magnitude. Pure and deterministic.
function WaterLensDroplets.computeWindProjection(wind, cameraCFrame, maxDrift)
	local wx, wy, wz = readVec3(wind)
	if wx == nil then
		return Vector2.new(0, 0)
	end
	if wx ~= wx or wy ~= wy or wz ~= wz then
		return Vector2.new(0, 0)
	end
	local rx, ry, rz, ux, uy, uz = readCameraAxes(cameraCFrame)
	if rx == nil then
		return Vector2.new(0, 0)
	end
	local sx = wx * rx + wy * ry + wz * rz
	local sy = -(wx * ux + wy * uy + wz * uz)
	local drift = Vector2.new(sx * AMBIENT.WindScale, sy * AMBIENT.WindScale)
	local limit = math.max(finiteNumber(maxDrift, AMBIENT.MaxWindDrift), 0)
	local mag = drift.Magnitude
	if mag > limit and mag > 1e-9 then
		drift *= limit / mag
	end
	return drift
end

-- Underwater camera hysteresis helper. Enter when depth > enterDepth (camera
-- below surface - 0.25), exit when depth < -exitDepth (camera above
-- surface + 0.12), each held for `hold` seconds (0.10s). Mutates `state`
-- ({underwater, pendingTarget, pendingTime, hold, enterDepth, exitDepth}) and
-- returns (underwater, depth).
function WaterLensDroplets.stepUnderwaterHysteresis(state, surfaceY, camY, dt)
	if type(state) ~= "table" then
		state = {}
	end
	local hold = math.max(finiteNumber(state.hold, 0.10), 0)
	local enterDepth = finiteNumber(state.enterDepth, 0.25)
	local exitDepth = finiteNumber(state.exitDepth, 0.12)
	local step = math.max(finiteNumber(dt, 0), 0)
	local depth = finiteNumber(surfaceY, 0) - finiteNumber(camY, 0)
	local current = state.underwater == true
	local target = current
	if current then
		if depth < -exitDepth then
			target = false
		end
	elseif depth > enterDepth then
		target = true
	end
	if target == current then
		state.underwater = current
		state.pendingTarget = nil
		state.pendingTime = 0
	else
		if state.pendingTarget ~= target then
			state.pendingTarget = target
			state.pendingTime = 0
		end
		state.pendingTime = finiteNumber(state.pendingTime, 0) + step
		if state.pendingTime >= hold then
			current = target
			state.pendingTarget = nil
			state.pendingTime = 0
		end
		state.underwater = current
	end
	return current, depth
end

local function smooth01(v)
	if v ~= v then
		return 0
	end
	if v <= 0 then
		return 0
	elseif v >= 1 then
		return 1
	end
	return v * v * (3 - 2 * v)
end

-- Cave indoor factor from Tunnel model attributes. `tunnel` =
-- {origin: Vector3, length: number, clearWidth: number, clearHeight: number,
--   axis: string?}. Returns 0..1, smooth near the portal/walls/floor.
function WaterLensDroplets.computeIndoorFactor(camPos, tunnel)
	if type(tunnel) ~= "table" then
		return 0
	end
	local cx, cy, cz = readVec3(camPos)
	if cx == nil then
		return 0
	end
	local ox, oy, oz = readVec3(tunnel.origin)
	if ox == nil then
		return 0
	end
	local length = math.max(finiteNumber(tunnel.length, 200), 1)
	local halfW = math.max(finiteNumber(tunnel.clearWidth, 34) * 0.5, 1)
	local clearH = math.max(finiteNumber(tunnel.clearHeight, 58), 1)
	local axis = tunnel.axis or "-Z"
	local dx = cx - ox
	local dz = cz - oz
	local lateralX
	local axial
	if axis == "+Z" then
		lateralX = dx
		axial = dz
	elseif axis == "-X" then
		lateralX = dz
		axial = -dx
	elseif axis == "+X" then
		lateralX = -dz
		axial = dx
	else -- "-Z" (canonical tunnel axis)
		lateralX = dx
		axial = -dz
	end
	local axialIn = smooth01((axial + 2) / 10)
	local axialRear = smooth01((length + 2 - axial) / 4)
	local lateral = 1 - smooth01((math.abs(lateralX) - (halfW - 2)) / 4)
	local relY = cy - oy
	local vertical = smooth01((relY + 3) / 3) * (1 - smooth01((relY - (clearH - 2)) / 4))
	return clamp01(axialIn * axialRear * lateral * vertical)
end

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

	-- Environment / ambient rain state (fed every ~8 Hz by StormOceanClient).
	self.RainFactor = 0
	self.RainIntensity = 0
	self.Shelter = 0
	self.Underwater = false
	self.Wind = Vector3.new(0, 0, 0)
	self.Exposure = 0
	self.AmbientAccum = 0
	self.AmbientSpawned = 0
	self.SplashCount = 0
	self.Scenario = ""
	self._poolDebug = nil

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

function Controller:_publishEnvironment()
	local gui = self.Gui
	if gui ~= nil then
		gui:SetAttribute("Exposure", self.Exposure)
		gui:SetAttribute("exposure", self.Exposure)
		gui:SetAttribute("RainFactor", self.RainFactor)
		gui:SetAttribute("RainIntensity", self.RainIntensity)
		gui:SetAttribute("Shelter", self.Shelter)
		gui:SetAttribute("Underwater", self.Underwater)
		gui:SetAttribute("SplashCount", self.SplashCount)
		gui:SetAttribute("splashCount", self.SplashCount)
		gui:SetAttribute("Scenario", self.Scenario)
		gui:SetAttribute("ActiveDroplets", self.ActiveCount)
	end
	local dbg = self._poolDebug
	if dbg == nil or dbg.Parent == nil then
		dbg = Workspace:FindFirstChild("PoolDebug")
		self._poolDebug = dbg
	end
	if dbg ~= nil then
		dbg:SetAttribute("LensExposure", self.Exposure)
		dbg:SetAttribute("LensActiveDroplets", self.ActiveCount)
		dbg:SetAttribute("LensSplashCount", self.SplashCount)
		dbg:SetAttribute("LensScenario", self.Scenario)
		dbg:SetAttribute("LensUnderwater", self.Underwater)
	end
end

function Controller:_setActiveCount(active)
	if active == self.ActiveCount then
		return
	end
	self.ActiveCount = active
	local gui = self.Gui
	if gui ~= nil then
		gui:SetAttribute("ActiveDroplets", active)
	end
	local dbg = self._poolDebug
	if dbg == nil or dbg.Parent == nil then
		dbg = Workspace:FindFirstChild("PoolDebug")
		self._poolDebug = dbg
	end
	if dbg ~= nil then
		dbg:SetAttribute("LensActiveDroplets", active)
	end
end

local SCENARIOS = {
	rainlight = { name = "RainLight", env = { rainFactor = 0.35, rainIntensity = 0.5, shelter = 0, underwater = false }, prime = 3 },
	rainheavy = { name = "RainHeavy", env = { rainFactor = 1, rainIntensity = 1.5, shelter = 0, underwater = false }, prime = 6 },
	splashmedium = { name = "SplashMedium", env = { rainFactor = 0.4, rainIntensity = 0.6, shelter = 0, underwater = false }, splash = 0.6 },
	splashstrong = { name = "SplashStrong", env = { rainFactor = 0.7, rainIntensity = 1.0, shelter = 0, underwater = false }, splash = 1.4 },
	sheltered = { name = "Sheltered", env = { rainFactor = 1, rainIntensity = 1.2, shelter = 1, underwater = false }, clear = true },
	dryclear = { name = "DryClear", env = { rainFactor = 0, rainIntensity = 0, shelter = 0, underwater = false }, clear = true },
	underwaterclear = { name = "UnderwaterClear", env = { rainFactor = 1, rainIntensity = 1.2, shelter = 0, underwater = true }, clear = true },
}
WaterLensDroplets.Scenarios = {
	"RainLight",
	"RainHeavy",
	"SplashMedium",
	"SplashStrong",
	"Sheltered",
	"DryClear",
	"UnderwaterClear",
}

-- Environment snapshot from StormOceanClient (rain, shelter, underwater, wind).
function Controller:setEnvironment(state)
	if type(state) ~= "table" then
		return self
	end
	local prevUnderwater = self.Underwater
	self.RainFactor = clamp01(finiteNumber(state.rainFactor, 0))
	self.RainIntensity = math.clamp(finiteNumber(state.rainIntensity, 0), 0, 3)
	self.Shelter = clamp01(finiteNumber(state.shelter, 0))
	local wind = state.wind
	self.Wind = if typeof(wind) == "Vector3" then wind else Vector3.new(0, 0, 0)
	self.Underwater = state.underwater == true
	self.Exposure = WaterLensDroplets.computeExposure(self.RainFactor, self.RainIntensity, self.Shelter, self.Underwater)
	if self.Exposure <= 0 or self.Shelter >= 1 then
		self.AmbientAccum = 0
	end
	if self.Underwater and not prevUnderwater and self.Ready then
		-- Surface drops are cleared while the camera is underwater.
		self:_clearSprites()
	end
	if self.Ready then
		self:_publishEnvironment()
	end
	return self
end

-- Internal pooled impact splash used by QA scenarios only.
function Controller:_spawnSplash(strength, wind)
	if not self.Ready then
		return self
	end
	if self.Underwater or self.Shelter >= 1 then
		return self
	end
	self.Reduced = isReducedMotion()
	local s = math.clamp(finiteNumber(strength, 1), 0, 2)
	if typeof(wind) == "Vector3" then
		self.Wind = wind
	end
	self.SplashCount += 1
	local vw, vh = self:_viewport()
	local scale = math.clamp(math.min(vw, vh) / 720, 0.65, 1.9)
	local reduced = self.Reduced
	local cam = Workspace.CurrentCamera
	local drift = if cam ~= nil
		then WaterLensDroplets.computeWindProjection(self.Wind, cam.CFrame, AMBIENT.MaxWindDrift)
		else Vector2.new(0, 0)
	local nSpecks = math.clamp(math.floor(2 + 4 * s + 0.5), 2, 10)
	if reduced then
		nSpecks = math.min(nSpecks, 3)
	end
	for _ = 1, nSpecks do
		self:_spawnSpeck({
			nx = 0.10 + math.random() * 0.80,
			ny = 0.10 + math.random() * 0.72,
			pxSize = (9 + math.random() * (12 + 10 * s)) * scale,
			rot = math.random() * 360,
			rotSpeed = (math.random() - 0.5) * 40,
			vnx = if reduced then 0 else drift.X * 1.4 + (math.random() - 0.5) * 0.05,
			vny = if reduced then 0 else drift.Y * 1.4 + 0.04 + math.random() * 0.06 * (0.5 + s),
			life = 0.32 + math.random() * 0.26,
			fadeIn = 0.03,
			fadeOut = 0.26,
			peak = math.clamp(0.75 + math.random() * 0.2, 0, 1),
		})
	end
	local nBeads = math.clamp(math.floor(1 + 2 * s + 0.5), 1, 4)
	if reduced then
		nBeads = 1
	end
	for _ = 1, nBeads do
		local p = self:_edgeBeadParams(vw, vh)
		p.vnx = if reduced then 0 else drift.X * 1.2 + (p.vnx or 0)
		p.vny = if reduced then 0 else drift.Y * 1.2 + (p.vny or 0)
		p.pxSize *= 0.85 + 0.20 * s
		self:_spawnBead(p)
	end
	self:_publishEnvironment()
	return self
end

-- Runtime ocean crest / boat impact splashes no longer put droplets on the
-- lens; screen droplets are waterfall-crossing only. Kept as a stable facade
-- for callers/tests (use QA scenarios to demo a splash explicitly).
function Controller:onSurfaceSplash(_strength, _wind)
	return self
end

-- QA scenarios (RemoteEvent / BindableEvent / Tunnel.QA_LensAction).
function Controller:applyScenario(name)
	if not self.Ready then
		return self
	end
	local key = string.lower(tostring(name or ""))
	local scenario = SCENARIOS[key]
	if scenario == nil then
		return self
	end
	self.Reduced = isReducedMotion()
	self.Scenario = scenario.name
	local env = scenario.env
	local wind = self.Wind
	if scenario.clear then
		self:_clearSprites()
	end
	self:setEnvironment({
		rainFactor = env.rainFactor,
		rainIntensity = env.rainIntensity,
		shelter = env.shelter,
		underwater = env.underwater,
		wind = wind,
	})
	if scenario.splash ~= nil then
		self:_spawnSplash(scenario.splash, wind)
	end
	if scenario.prime ~= nil and self.Exposure > 0 then
		for _ = 1, scenario.prime do
			self:_spawnAmbient()
		end
	end
	if self.Gui ~= nil then
		self.Gui:SetAttribute("Scenario", scenario.name)
		self.Gui:SetAttribute("LastAction", scenario.name)
	end
	self:_publishEnvironment()
	return self
end

-- Ambient rain drop: edge-biased pooled bead/speck, wind-projected drift,
-- occasional runoff streak. Never creates new sprites (pre-created pools only).
function Controller:_spawnAmbient(forceKind)
	if not self.Ready or self.Exposure <= 0 then
		return
	end
	local vw, vh = self:_viewport()
	local scale = math.clamp(math.min(vw, vh) / 720, 0.65, 1.9)
	local reduced = isReducedMotion()
	self.Reduced = reduced
	local exposure = clamp01(self.Exposure)
	local cam = Workspace.CurrentCamera
	local wind = if cam ~= nil
		then WaterLensDroplets.computeWindProjection(self.Wind, cam.CFrame, AMBIENT.MaxWindDrift)
		else Vector2.new(0, 0)
	local beadEdge = math.random() < 0.78
	local left = math.random() < 0.5
	local nx = if beadEdge
		then (if left then 0.06 + math.random() * 0.16 else 0.78 + math.random() * 0.16)
		else 0.28 + math.random() * 0.44
	local ny = 0.10 + math.random() * 0.78
	local slide = (3 + math.random() * 5) / vh
	local vnx = if reduced then 0 else wind.X + (math.random() - 0.5) * 6 / vw
	local vny = if reduced then 0 else wind.Y + slide
	local beadChance = 0.30 + exposure * 0.20
	if forceKind == "bead" or (forceKind == nil and math.random() < beadChance) then
		local size = (if beadEdge then 78 + math.random() * 50 else 54 + math.random() * 30) * scale * (0.75 + 0.25 * exposure)
		self:_spawnBead({
			nx = nx,
			ny = ny,
			pxSize = size,
			rot = (math.random() - 0.5) * (if beadEdge then 26 else 14),
			rotSpeed = 0,
			vnx = vnx,
			vny = vny,
			peak = (0.62 + math.random() * 0.24) * (0.70 + 0.30 * exposure),
			life = if reduced then 1.3 + math.random() * 0.6 else 1.8 + math.random() * 1.1,
			fadeIn = 0.10,
			fadeOut = 0.70,
		})
	else
		self:_spawnSpeck({
			nx = math.clamp(nx + (math.random() - 0.5) * 0.08, 0.03, 0.97),
			ny = ny,
			pxSize = (8 + math.random() * 12) * scale,
			rot = math.random() * 360,
			rotSpeed = (math.random() - 0.5) * 35,
			vnx = vnx * 0.8,
			vny = vny * 0.9,
			life = 0.34 + math.random() * 0.34,
			fadeIn = 0.04,
			fadeOut = 0.30,
			peak = 0.60 + math.random() * 0.26,
		})
	end
	self.AmbientSpawned += 1
	if not reduced and math.random() < AMBIENT.RunoffChance * (0.5 + exposure) then
		local bead = self:_pickActiveBead()
		local sx = if bead ~= nil then bead.nx else nx
		local sy = if bead ~= nil then bead.ny else ny
		local size = if bead ~= nil then bead.pxSize * 1.6 else (96 + math.random() * 40) * scale
		local life = 0.80 + math.random() * 0.30
		local down = 0.18 + math.random() * 0.22
		self:_spawnStreak({
			nx = sx,
			ny = sy,
			pxSize = size,
			rot = (math.random() - 0.5) * 8,
			vny = down / life + wind.Y * 0.5,
			vnx = wind.X * 0.8,
			accelY = 0.18,
			delay = 0.04,
			life = life,
			fadeIn = 0.08,
			fadeOut = 0.42,
			peak = 0.55 + 0.25 * exposure,
		})
	end
end

function Controller:_clearSprites()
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
	self.AmbientAccum = 0
	self:_setActiveCount(0)
end

function Controller:clearDrops()
	self:_clearSprites()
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
	-- Runtime ambient rain/wind spawning is disabled: screen droplets only come
	-- from the waterfall crossing events (Bow/Hull/Stern/Clear). Exposure is
	-- still published for QA/audio observability.
	self.AmbientAccum = 0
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
	self:_setActiveCount(active)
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
	elseif a == "rainlight" or a == "rainheavy" or a == "splashmedium" or a == "splashstrong" or a == "sheltered" or a == "dryclear" or a == "underwaterclear" then
		c:applyScenario(action)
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

function WaterLensDroplets.setEnvironment(state)
	if LocalController ~= nil then
		return LocalController:setEnvironment(state)
	end
	return nil
end

function WaterLensDroplets.onSurfaceSplash(strength, wind)
	if LocalController ~= nil then
		return LocalController:onSurfaceSplash(strength, wind)
	end
	return nil
end

function WaterLensDroplets.applyScenario(name)
	if LocalController ~= nil then
		return LocalController:applyScenario(name)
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
