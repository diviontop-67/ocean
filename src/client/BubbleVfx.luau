--!nonstrict
-- BubbleVfx - self-contained, camera-following underwater bubble particles.
--
-- Builds one invisible anchored rig Part + Attachment + native ParticleEmitters
-- (no external modules):
--   * BubblesNear - crisp single painted bubble sprite, 0.12-0.40 studs
--   * BubblesFar  - 4x4 flipbook cluster (or the single sprite as fallback),
--                   0.25-0.50 stud cells, slow Loop animation, tiny bubbles
--   * BubblesBurst - manual :Emit() burst emitter, Rate 0
--
-- Sprite art: assets/textures/bubbles/*.png (see docs/BUBBLES.md).
-- Asset IDs are passed through `options.textures` (see BubbleVfx.DEFAULTS);
-- empty strings are allowed until the upload IDs exist.
--
-- Usage:
--   local BubbleVfx = require(script.Parent.BubbleVfx)
--   local bubbles = BubbleVfx.new({
--       rigParent = workspace,
--       textures = { bubble = "rbxassetid://0", bubbleFlipbook = "rbxassetid://0" },
--       rateScale = 1,
--   })
--   bubbles:start()               -- connects RenderStepped when autoUpdate ~= false
--   bubbles:setUnderwater(true)   -- called by the swim/water code
--   bubbles:emitBurst(nil, 8)     -- optional camera-space pop of bubbles
--   bubbles:emitBurst(worldPos, 6)
--   bubbles:destroy()

local Debris = game:GetService("Debris")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local BubbleVfx = {}
BubbleVfx.__index = BubbleVfx

-- PENDING upload IDs. Fill these two constants (or pass options.textures) once
-- the PNGs in assets/textures/bubbles/ are uploaded as Decal/Image assets.
-- Keys in _asset_ids.json: WaterSurface_BubbleSprite, WaterSurface_BubbleFlipbook.
BubbleVfx.PENDING_BUBBLE = ""
BubbleVfx.PENDING_FLIPBOOK = ""

-- Near bubbles: single sprite, crisp and readable at 0.12-0.40 studs.
local NEAR_LIFETIME = NumberRange.new(1.5, 2.1)
local FAR_LIFETIME = NumberRange.new(1.4, 2.0)

BubbleVfx.DEFAULTS = {
	textures = {
		bubble = BubbleVfx.PENDING_BUBBLE,
		bubbleFlipbook = BubbleVfx.PENDING_FLIPBOOK,
	},
	rigParent = nil, -- defaults to Workspace
	camera = nil, -- defaults to Workspace.CurrentCamera every update
	nearRate = 7, -- particles/second while underwater (down from 24)
	farRate = 3, -- particles/second while underwater (down from 10)
	rateScale = 1,
	maxLive = 18, -- governor keeps total live particles under this (down from 54)
	burstCount = 6,
	maxBurst = 12,
	spawnOffset = Vector3.new(0, 0.35, -2.2), -- camera-local spawn point
	autoUpdate = true, -- connect RenderStepped in :start()
	lightEmission = 0.35,
	lightInfluence = 0.1,
	fadeTime = 0.30, -- default smooth fade duration for setUnderwater/setFade
}

-- Accepts "rbxassetid://123", "123", 123, or any full asset URI; "" stays "".
local function normalizeAssetId(value)
	if value == nil then
		return ""
	end
	local s = tostring(value)
	if s == "" then
		return ""
	end
	if tonumber(s) ~= nil then
		return "rbxassetid://" .. s
	end
	return s
end

local function colorSeq(c0, c1, c2)
	return ColorSequence.new({
		ColorSequenceKeypoint.new(0, c0),
		ColorSequenceKeypoint.new(0.5, c1),
		ColorSequenceKeypoint.new(1, c2),
	})
end

local function heightSeq(x0, y0, x1, y1, x2, y2, x3, y3)
	return NumberSequence.new({
		NumberSequenceKeypoint.new(x0, y0),
		NumberSequenceKeypoint.new(x1, y1),
		NumberSequenceKeypoint.new(x2, y2),
		NumberSequenceKeypoint.new(x3, y3),
	})
end

local function newBubbleEmitter(name, parent, texture, lightEmission, lightInfluence)
	local e = Instance.new("ParticleEmitter")
	e.Name = name
	e.Enabled = false
	e.Rate = 0
	e.Texture = texture
	e.Orientation = Enum.ParticleOrientation.FacingCamera
	e.EmissionDirection = Enum.NormalId.Top
	e.Acceleration = Vector3.new(0, 7, 0)
	e.Drag = 0.4
	e.LightEmission = lightEmission
	e.LightInfluence = lightInfluence
	e.ZOffset = 0.1
	e.Shape = Enum.ParticleEmitterShape.Box
	e.ShapeStyle = Enum.ParticleEmitterShapeStyle.Volume
	e.ShapeInOut = Enum.ParticleEmitterShapeInOut.Outward
	e.ShapePartial = 1
	e.Parent = parent
	return e
end

local function configureNear(e)
	e.Lifetime = NEAR_LIFETIME
	e.Speed = NumberRange.new(0.5, 1.6)
	e.SpreadAngle = Vector2.new(180, 180)
	e.Rotation = NumberRange.new(-30, 30)
	e.RotSpeed = NumberRange.new(-18, 18)
	-- 0.05 -> 0.15 studs, growing slightly as they rise (smaller per feedback)
	e.Size = heightSeq(0, 0.05, 0.2, 0.08, 0.7, 0.11, 1, 0.15)
	e.Transparency = heightSeq(0, 1, 0.12, 0.18, 0.72, 0.24, 1, 1)
	e.Color = colorSeq(
		Color3.fromRGB(226, 250, 255),
		Color3.fromRGB(170, 238, 255),
		Color3.fromRGB(130, 206, 255)
	)
end

local function configureFar(e)
	e.Lifetime = FAR_LIFETIME
	e.Speed = NumberRange.new(0.6, 2.2)
	e.SpreadAngle = Vector2.new(160, 160)
	e.Rotation = NumberRange.new(-15, 15)
	e.RotSpeed = NumberRange.new(-8, 8)
	-- cell size; the flipbook clusters hold 2-3 tiny bubbles inside each cell
	e.Size = heightSeq(0, 0.10, 0.3, 0.15, 0.75, 0.19, 1, 0.24)
	e.Transparency = heightSeq(0, 1, 0.15, 0.20, 0.72, 0.30, 1, 1)
	e.Color = colorSeq(
		Color3.fromRGB(214, 244, 255),
		Color3.fromRGB(160, 232, 255),
		Color3.fromRGB(122, 198, 255)
	)
end

local function configureBurst(e)
	e.Lifetime = NEAR_LIFETIME
	e.Speed = NumberRange.new(0.8, 2.2)
	e.SpreadAngle = Vector2.new(160, 160)
	e.Rotation = NumberRange.new(-25, 25)
	e.RotSpeed = NumberRange.new(-16, 16)
	e.Size = heightSeq(0, 0.06, 0.25, 0.09, 0.75, 0.12, 1, 0.16)
	e.Transparency = heightSeq(0, 1, 0.1, 0.12, 0.72, 0.22, 1, 1)
	e.Color = colorSeq(
		Color3.fromRGB(232, 252, 255),
		Color3.fromRGB(180, 242, 255),
		Color3.fromRGB(140, 212, 255)
	)
end

local function applyFlipbook(e)
	local ok = pcall(function()
		e.FlipbookLayout = Enum.ParticleFlipbookLayout.Grid4x4
		e.FlipbookMode = Enum.ParticleFlipbookMode.Loop
		e.FlipbookFramerate = NumberRange.new(12, 18)
		e.FlipbookStartRandom = true
	end)
	return ok
end

local function getActive(emitter)
	if emitter == nil then
		return 0
	end
	local ok, n = pcall(function()
		return emitter:GetNumActive()
	end)
	if ok and type(n) == "number" then
		return n
	end
	return 0
end

local function makeInvisibleRig(name, parent)
	local rig = Instance.new("Part")
	rig.Name = name
	rig.Anchored = true
	rig.CanCollide = false
	rig.CanQuery = false
	rig.CanTouch = false
	rig.CastShadow = false
	rig.Massless = true
	rig.Locked = true
	rig.Transparency = 1
	rig.Size = Vector3.new(1, 1, 1)
	rig.CFrame = CFrame.new(0, -500, 0)
	rig.Parent = parent
	return rig
end

function BubbleVfx.new(options)
	options = options or {}
	local self = setmetatable({}, BubbleVfx)

	local defs = BubbleVfx.DEFAULTS
	local textures = options.textures or {}
	local rigParent = options.rigParent or Workspace

	self._destroyed = false
	self._started = false
	self._underwater = false
	self._autoUpdate = options.autoUpdate ~= false
	self._camera = options.camera
	self._rigParent = rigParent
	self._offset = options.spawnOffset or defs.spawnOffset
	self._rateScale = tonumber(options.rateScale) or defs.rateScale
	self._nearRate = (tonumber(options.nearRate) or defs.nearRate) * self._rateScale
	self._farRate = (tonumber(options.farRate) or defs.farRate) * self._rateScale
	self._maxLive = tonumber(options.maxLive) or defs.maxLive
	self._burstCount = tonumber(options.burstCount) or defs.burstCount
	self._maxBurst = tonumber(options.maxBurst) or defs.maxBurst
	self._throttle = 1
	self._burstActive = 0
	self._conn = nil
	-- Smooth visibility fade (0..1). _fade follows the underwater gate,
	-- _userFade is an optional extra multiplier from setFade().
	self._fade = 0
	self._fadeTarget = 0
	self._fadeDuration = math.max(tonumber(options.fadeTime) or defs.fadeTime or 0.30, 0.01)
	self._userFade = 1
	self._userFadeTarget = 1

	local bubbleTex = normalizeAssetId(textures.bubble or defs.textures.bubble)
	local flipTex = normalizeAssetId(textures.bubbleFlipbook or defs.textures.bubbleFlipbook)
	self._bubbleTexture = bubbleTex

	local lightEmission = tonumber(options.lightEmission) or defs.lightEmission
	local lightInfluence = tonumber(options.lightInfluence) or defs.lightInfluence

	local rig = makeInvisibleRig("OceanBubbleVfxRig", rigParent)
	local attachment = Instance.new("Attachment")
	attachment.Name = "BubbleAttachment"
	attachment.Position = Vector3.zero
	attachment.Parent = rig

	local near = newBubbleEmitter("BubblesNear", attachment, bubbleTex, lightEmission, lightInfluence)
	configureNear(near)

	local far = newBubbleEmitter("BubblesFar", attachment, bubbleTex, lightEmission, lightInfluence)
	if flipTex ~= "" then
		far.Texture = flipTex
		if not applyFlipbook(far) then
			-- Older engine without flipbook support: fall back to the single sprite.
			far.Texture = bubbleTex
		end
	end
	configureFar(far)

	local burst = newBubbleEmitter("BubblesBurst", attachment, bubbleTex, lightEmission, lightInfluence)
	configureBurst(burst)
	burst.Enabled = true -- Rate is 0: only emits via :Emit()
	burst.Rate = 0

	self._rig = rig
	self._attachment = attachment
	self._near = near
	self._far = far
	self._burst = burst

	return self
end

-- Helper: build a controller bound to the current camera.
function BubbleVfx.attachToCamera(options)
	local opts = table.clone(options or {})
	opts.camera = opts.camera or Workspace.CurrentCamera
	return BubbleVfx.new(opts)
end

function BubbleVfx:_placeRig()
	if self._rig == nil then
		return
	end
	local cam = self._camera or Workspace.CurrentCamera
	if cam == nil then
		return
	end
	self._camera = cam
	self._rig.CFrame = cam.CFrame * CFrame.new(self._offset)
end

function BubbleVfx:_governRates(dt)
	if self._near == nil or self._far == nil then
		return
	end
	local visible = self._fade * self._userFade
	local nearRate = 0
	local farRate = 0
	if self._underwater then
		local burstActive = getActive(self._burst)
		self._burstActive = burstActive
		local total = getActive(self._near) + getActive(self._far) + burstActive
		local target = 1
		if total >= self._maxLive or burstActive > 0 then
			target = 0.4
		elseif total >= self._maxLive - 8 then
			target = 0.72
		end
		local k = math.clamp(dt * 4, 0, 1)
		if dt <= 0 then
			k = 1
		end
		self._throttle = self._throttle + (target - self._throttle) * k
		nearRate = self._nearRate * self._throttle * visible
		farRate = self._farRate * self._throttle * visible
	end
	if self._near.Rate ~= nearRate then
		self._near.Rate = nearRate
		self._far.Rate = farRate
	end
	if not self._underwater and visible <= 0.01 then
		if self._near.Enabled then
			self._near.Enabled = false
			self._far.Enabled = false
		end
		if self._rig ~= nil then
			local pos = self._rig.Position
			if pos.X ~= 0 or pos.Y ~= -500 or pos.Z ~= 0 then
				self._rig.CFrame = CFrame.new(0, -500, 0)
			end
		end
	end
end

function BubbleVfx:update(dt)
	if self._destroyed then
		return
	end
	dt = tonumber(dt) or 0
	if dt < 0 then
		dt = 0
	end
	-- Smooth underwater gate fade + optional user fade multiplier.
	local step = if self._fadeDuration > 0 then dt / self._fadeDuration else 1
	if self._fade < self._fadeTarget then
		self._fade = math.min(self._fadeTarget, self._fade + step)
	elseif self._fade > self._fadeTarget then
		self._fade = math.max(self._fadeTarget, self._fade - step)
	end
	if self._userFade < self._userFadeTarget then
		self._userFade = math.min(self._userFadeTarget, self._userFade + step)
	elseif self._userFade > self._userFadeTarget then
		self._userFade = math.max(self._userFadeTarget, self._userFade - step)
	end
	if self._underwater or self._fade * self._userFade > 0.01 then
		self:_placeRig()
	end
	self:_governRates(dt)
end

function BubbleVfx:start()
	if self._destroyed or self._started then
		return self
	end
	self._started = true
	if self._autoUpdate then
		self._conn = RunService.RenderStepped:Connect(function(dt)
			self:update(dt)
		end)
	end
	self:update(0)
	return self
end

-- setUnderwater(underwater, fadeTime?)
--   Optional fadeTime (seconds) ramps near/far rates smoothly; 0 snaps.
--   The logical underwater flag and isUnderwater() update immediately.
function BubbleVfx:setUnderwater(underwater, fadeTime)
	if self._destroyed then
		return self
	end
	underwater = underwater == true
	if type(fadeTime) == "number" and fadeTime >= 0 then
		self._fadeDuration = math.max(fadeTime, 0.01)
	end
	local target = if underwater then 1 else 0
	if self._underwater == underwater and self._fadeTarget == target then
		return self
	end
	self._underwater = underwater
	self._fadeTarget = target
	self._throttle = 1
	if self._near ~= nil and self._far ~= nil then
		if underwater then
			if fadeTime == 0 then
				self._fade = 1
			end
			self._near.Enabled = true
			self._far.Enabled = true
			self:_placeRig()
			self:_governRates(0)
		else
			if fadeTime == 0 then
				self._fade = 0
				self._near.Enabled = false
				self._far.Enabled = false
				if self._rig ~= nil then
					self._rig.CFrame = CFrame.new(0, -500, 0)
				end
			end
			self._near.Rate = 0
			self._far.Rate = 0
		end
	end
	return self
end

-- Extra visibility multiplier (0..1) on top of the underwater gate.
function BubbleVfx:setFade(alpha, fadeTime)
	if self._destroyed then
		return self
	end
	local a = math.clamp(tonumber(alpha) or 1, 0, 1)
	if type(fadeTime) == "number" and fadeTime >= 0 then
		self._fadeDuration = math.max(fadeTime, 0.01)
	end
	self._userFadeTarget = a
	if fadeTime == 0 then
		self._userFade = a
	end
	if a > 0 and self._near ~= nil and self._far ~= nil and self._underwater then
		self._near.Enabled = true
		self._far.Enabled = true
		self:_placeRig()
	end
	return self
end

function BubbleVfx:getFade()
	return self._fade * self._userFade
end

function BubbleVfx:isUnderwater()
	return self._underwater
end

function BubbleVfx:getRig()
	return self._rig
end

local function emitFromTempRig(controller, position, count)
	local parent = controller._rigParent or Workspace
	local rig = makeInvisibleRig("OceanBubbleBurstRig", parent)
	rig.CFrame = CFrame.new(position)
	local attachment = Instance.new("Attachment")
	attachment.Name = "BurstAttachment"
	attachment.Position = Vector3.zero
	attachment.Parent = rig
	local e = newBubbleEmitter(
		"BubblesBurst",
		attachment,
		controller._bubbleTexture,
		controller._near.LightEmission,
		controller._near.LightInfluence
	)
	configureBurst(e)
	e.Enabled = true
	e.Rate = 0
	e:Emit(count)
	-- Temp rig lives only as long as the longest burst particle + fade margin.
	Debris:AddItem(rig, 3.5)
end

-- emitBurst(position?, count?)
--   position == nil: emits from the camera-following rig (leaves bubbles right
--                    in front of the viewer).
--   position ~= nil: emits a one-off burst at that world Vector3.
function BubbleVfx:emitBurst(position, count)
	if self._destroyed then
		return
	end
	local n = tonumber(count) or self._burstCount
	n = math.clamp(math.floor(n), 1, self._maxBurst)
	if position ~= nil then
		emitFromTempRig(self, position, n)
		return
	end
	if self._rig ~= nil then
		self:_placeRig()
	end
	if self._burst ~= nil then
		self._burst:Emit(n)
		if self._underwater then
			self._throttle = math.min(self._throttle, 0.5)
		end
	end
end

function BubbleVfx:destroy()
	if self._destroyed then
		return
	end
	self._destroyed = true
	self._started = false
	self._underwater = false
	if self._conn ~= nil then
		self._conn:Disconnect()
		self._conn = nil
	end
	if self._rig ~= nil then
		self._rig:Destroy()
		self._rig = nil
	end
	self._attachment = nil
	self._near = nil
	self._far = nil
	self._burst = nil
end

return BubbleVfx
