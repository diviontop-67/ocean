--!nonstrict
--[[
ShipWakeController - pooled client-side bow/stern wake VFX.

Pool: 10 pooled alpha-textured wake patches (SurfaceGui + FoamLaceV4
ImageLabel; no opaque plates), 2 invisible particle host attachments for
bow/stern splash bursts, and 2 hull-side splash emitters = 14 anchored,
non-collidable, non-query/non-touch parts. No instances are created per frame;
slots are recycled. Every patch samples WaterSurfaceSampler at the shared
physics timestamp (Workspace:GetServerTimeNow()), conforms to surface
height/normal, advects with sampled water velocity + decaying lateral drift,
and fades with a monotonic alpha envelope. Bounded pools, zero per-frame
Instance creation, and non-collidable/non-query/non-touch visual parts.

Optional named attachments on the ship (resolved with safe fallback):
  BowVfxAttachment, SternVfxAttachment,
  PortWaterlineAttachment, StarboardWaterlineAttachment.
Fallback order: named attachment -> ship.bowRef/ship.sternRef ->
root-relative placeholder offsets (ShipConfig.Ship Length/Beam, not final dims).

Intensity follows the ship's speed through the water (relative velocity), with
lateral drift offsetting the wake trail and crest Breaking/FoamMask plus wave
normal impact boosting foam/spray.  Side spray is asymmetric on roll and
cross-wave drift (low side / down-drift side splashes harder).  Inside the cave
(region blend < 0.2) every pooled part is hidden (pool kept, no wake).

Look styles (Revision 4 Sections 51.4 / 52.4 / 56.2): the default
NorthAtlanticV6 look keeps the exact original wake (tint 205,216,221; opacity
and shape multipliers 1.0).  AbyssalGlass renders a narrower, softer, dimmer
trail; WindCombedSteel renders a brighter, more fragmented trail.  Look
selection comes from opts.lookId / opts.lookStyle / opts.wakeTint /
opts.wakeOpacityMultiplier, from setLookStyle(styleOrLookId, foamBody?) /
setWakeTint(color, opacityMultiplier?) called by the client, or automatically
from Workspace.OceanLookActive (optional OceanLookFoamBody / FoamBody palette
attribute).  Pure helper: ShipWakeController.resolveLookStyle(look, foamBody?).

API: new(ship, opts) / start() / stop() / onImpact(strength, pos?) /
     onSternClear() / setLookStyle(styleOrLookId, foamBody?) /
     setWakeTint(color, opacityMultiplier?) / refreshLookStyle() /
     getLookStyle()
]]

local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local ShipWakeController = {}
ShipWakeController.__index = ShipWakeController

local WAKE_QUAD_COUNT = 10
local FOAM_COUNT = 2
local SIDE_COUNT = 2
local UP = Vector3.new(0, 1, 0)
local ZERO = Vector3.new(0, 0, 0)
local DEFAULT_FORWARD = Vector3.new(0, 0, -1)
local WAKE_LIFE = 2.0
local WAKE_COLOR = Color3.fromRGB(205, 216, 221)
local WAKE_TEXTURE = "rbxassetid://134499178161727" -- StormOcean_FoamLaceV4 (alpha-transparent foam lace)
local ANCHOR_REFRESH_INTERVAL = 0.5
local SIDE_EMITTER_MAX_RATE = 7
local LOOK_REFRESH_INTERVAL = 0.5
local WAKE_LOOK_BASE = {
	NorthAtlanticV6 = {
		Tint = { 205, 216, 221 },
		OpacityMultiplier = 1.00,
		WidthScale = 1.00,
		LengthScale = 1.00,
		Fragment = 1.00,
		LifeScale = 1.00,
		SpawnIntervalScale = 1.00,
	},
	AbyssalGlass = {
		-- Narrower, softer, dimmer trail for the calm glossy look.
		Tint = { 158, 175, 189 },
		OpacityMultiplier = 0.72,
		WidthScale = 0.84,
		LengthScale = 0.94,
		Fragment = 0.86,
		LifeScale = 1.08,
		SpawnIntervalScale = 1.12,
	},
	WindCombedSteel = {
		-- Brighter, more broken-up trail for the wind-combed look.
		Tint = { 228, 238, 244 },
		OpacityMultiplier = 1.12,
		WidthScale = 1.04,
		LengthScale = 1.03,
		Fragment = 1.35,
		LifeScale = 0.84,
		SpawnIntervalScale = 0.92,
	},
	Caustic = {
		-- Title-menu teal-white wake with intact V6 shape/opacity.
		Tint = { 196, 228, 234 },
		OpacityMultiplier = 1.00,
		WidthScale = 1.00,
		LengthScale = 1.00,
		Fragment = 1.00,
		LifeScale = 1.00,
		SpawnIntervalScale = 1.00,
	},
}
local WAKE_LOOK_ALIASES = {
	northatlanticv6 = "NorthAtlanticV6", v6 = "NorthAtlanticV6",
	abyssalglass = "AbyssalGlass", abyssal = "AbyssalGlass",
	windcombedsteel = "WindCombedSteel", steel = "WindCombedSteel",
	caustic = "Caustic",
}
local ATTACHMENT_NAMES = {
	bow = "BowVfxAttachment",
	stern = "SternVfxAttachment",
	port = "PortWaterlineAttachment",
	starboard = "StarboardWaterlineAttachment",
}

local function resolveConfig(opts)
	if opts and opts.config ~= nil then
		return opts.config
	end
	local ok, mod = pcall(function()
		return require(script.Parent:WaitForChild("ShipConfig", 5))
	end)
	if ok and type(mod) == "table" then
		return mod
	end
	return nil
end

local function clampNum(v, lo, hi, fallback)
	v = tonumber(v)
	if v == nil or v ~= v then
		return fallback
	end
	if v < lo then
		return lo
	elseif v > hi then
		return hi
	end
	return v
end

local function bytesColor(r, g, b)
	return Color3.fromRGB(
		math.clamp(math.floor(r + 0.5), 1, 255),
		math.clamp(math.floor(g + 0.5), 1, 255),
		math.clamp(math.floor(b + 0.5), 1, 255)
	)
end

local function scaleColor(c, mul)
	local r = math.floor(c.R * 255 * mul + 0.5)
	local g = math.floor(c.G * 255 * mul + 0.5)
	local b = math.floor(c.B * 255 * mul + 0.5)
	return bytesColor(r, g, b)
end

local function mixColor(a, b, t)
	t = math.clamp(tonumber(t) or 0, 0, 1)
	return Color3.new(
		a.R + (b.R - a.R) * t,
		a.G + (b.G - a.G) * t,
		a.B + (b.B - a.B) * t
	)
end

local function normalizeWakeLookId(raw)
	if type(raw) == "table" then
		raw = raw.LookId or raw.Id or raw.lookId or raw.Look or raw.id
	end
	if type(raw) ~= "string" then
		return "NorthAtlanticV6"
	end
	if WAKE_LOOK_BASE[raw] ~= nil then
		return raw
	end
	local key = string.lower(string.gsub(raw, "[%s_%-]", ""))
	return WAKE_LOOK_ALIASES[key] or "NorthAtlanticV6"
end

-- Pure look-style resolver.  `look` may be a canonical look id, a profile
-- table ({ Id = "..." }), or an override table with LookId/Tint/OpacityMultiplier/
-- WidthScale/LengthScale/Fragment/LifeScale/SpawnIntervalScale (also snake/camel
-- aliases).  `foamBody` (optional Color3, or Palette.FoamBody on the table)
-- adapts the tint to the active stage FoamBody palette.  Unknown ids fall back
-- to the exact V6 default so behaviour is unchanged without wiring.
function ShipWakeController.resolveLookStyle(look, foamBody)
	local styleTable = if type(look) == "table" then look else nil
	local id = normalizeWakeLookId(look)
	if styleTable ~= nil then
		if styleTable.Palette ~= nil and type(styleTable.Palette) == "table" and foamBody == nil then
			foamBody = styleTable.Palette.FoamBody
		end
		if foamBody == nil then
			foamBody = styleTable.FoamBody
		end
	end
	local def = WAKE_LOOK_BASE[id]
	local tint = bytesColor(def.Tint[1], def.Tint[2], def.Tint[3])
	if id ~= "NorthAtlanticV6" and typeof(foamBody) == "Color3" then
		local mixed = mixColor(tint, foamBody, 0.55)
		tint = scaleColor(mixed, if id == "AbyssalGlass" then 0.88 else 1.08)
	end
	local overrides = styleTable or {}
	local tintOverride = overrides.Tint
	if tintOverride == nil then tintOverride = overrides.wakeTint end
	if tintOverride == nil then tintOverride = overrides.tint end
	if typeof(tintOverride) == "Color3" then
		tint = bytesColor(tintOverride.R * 255, tintOverride.G * 255, tintOverride.B * 255)
	end
	local function readOpt(...)
		local args = { ... }
		for i = 1, #args do
			local v = overrides[args[i]]
			if v ~= nil then
				return v
			end
		end
		return nil
	end
	return {
		LookId = id,
		Tint = tint,
		OpacityMultiplier = clampNum(readOpt("OpacityMultiplier", "opacityMultiplier", "wakeOpacityMultiplier"),
			0.2, 2.0, def.OpacityMultiplier),
		WidthScale = clampNum(readOpt("WidthScale", "widthScale", "wakeWidthScale"), 0.5, 1.5, def.WidthScale),
		LengthScale = clampNum(readOpt("LengthScale", "lengthScale", "wakeLengthScale"), 0.5, 1.5, def.LengthScale),
		Fragment = clampNum(readOpt("Fragment", "fragment", "wakeFragment"), 0.5, 2.0, def.Fragment),
		LifeScale = clampNum(readOpt("LifeScale", "lifeScale", "wakeLifeScale"), 0.5, 1.5, def.LifeScale),
		SpawnIntervalScale = clampNum(readOpt("SpawnIntervalScale", "spawnIntervalScale", "wakeSpawnIntervalScale"),
			0.5, 1.5, def.SpawnIntervalScale),
	}
end

local function readWorkspaceLook()
	local lookId = nil
	local foamBody = nil
	pcall(function()
		if Workspace ~= nil and type(Workspace.GetAttribute) == "function" then
			lookId = Workspace:GetAttribute("OceanLookActive")
			local fb = Workspace:GetAttribute("OceanLookFoamBody")
			if typeof(fb) ~= "Color3" then
				fb = Workspace:GetAttribute("FoamBody")
			end
			if typeof(fb) == "Color3" then
				foamBody = fb
			end
		end
	end)
	if type(lookId) ~= "string" then
		lookId = "NorthAtlanticV6"
	end
	return lookId, foamBody
end

local function lookAttributeKey(lookId, foamBody)
	local key = tostring(lookId)
	if typeof(foamBody) == "Color3" then
		key ..= "|" .. tostring(math.floor(foamBody.R * 255 + 0.5))
			.. "," .. tostring(math.floor(foamBody.G * 255 + 0.5))
			.. "," .. tostring(math.floor(foamBody.B * 255 + 0.5))
	end
	return key
end

local function makeQuadPart(name, parent)
	local part = Instance.new("Part")
	part.Name = name
	part.Anchored = true
	part.CanCollide = false
	part.CanTouch = false
	part.CanQuery = false
	part.CastShadow = false
	part.Massless = true
	part.Material = Enum.Material.SmoothPlastic
	part.TopSurface = Enum.SurfaceType.Smooth
	part.BottomSurface = Enum.SurfaceType.Smooth
	part.Color = WAKE_COLOR
	part.Size = Vector3.new(6, 0.12, 9)
	part.Transparency = 1
	part.Parent = parent
	return part
end

local function makeWakePatch(name, parent)
	local part = makeQuadPart(name, parent)
	local gui = Instance.new("SurfaceGui")
	gui.Name = "WakeSurface"
	gui.Face = Enum.NormalId.Top
	gui.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
	gui.PixelsPerStud = 8
	gui.LightInfluence = 0
	gui.Brightness = 1
	gui.Enabled = false
	gui.Parent = part
	local image = Instance.new("ImageLabel")
	image.Name = "FoamTexture"
	image.BackgroundTransparency = 1
	image.BorderSizePixel = 0
	image.Size = UDim2.fromScale(1, 1)
	image.Position = UDim2.fromScale(0, 0)
	image.Image = WAKE_TEXTURE
	image.ImageColor3 = WAKE_COLOR
	image.ImageTransparency = 1
	image.ScaleType = Enum.ScaleType.Stretch
	image.ZIndex = 1
	image.Parent = gui
	return part, gui, image
end

local function makeSplashEmitter(parent)
	local emitter = Instance.new("ParticleEmitter")
	emitter.Name = "Splash"
	emitter.Texture = WAKE_TEXTURE
	emitter.Enabled = false
	emitter.Rate = 0
	emitter.Lifetime = NumberRange.new(0.35, 0.75)
	emitter.Speed = NumberRange.new(7, 15)
	emitter.SpreadAngle = Vector2.new(35, 35)
	emitter.Acceleration = Vector3.new(0, -14, 0)
	emitter.Drag = 1.5
	emitter.Rotation = NumberRange.new(0, 360)
	emitter.RotSpeed = NumberRange.new(-35, 35)
	emitter.Size = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 1.3),
		NumberSequenceKeypoint.new(1, 2.8),
	})
	emitter.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.25),
		NumberSequenceKeypoint.new(1, 1),
	})
	emitter.Color = ColorSequence.new(Color3.fromRGB(205, 216, 221))
	emitter.LightEmission = 0
	emitter.Parent = parent
	return emitter
end

local function finiteNum(v, fallback)
	local n = tonumber(v)
	if n == nil or n ~= n or n == math.huge or n == -math.huge then
		return fallback
	end
	return n
end

-- Pure: resolve a wake patch spawn behind the ship's actual prior trajectory.
-- prevPos/currPos are the stern position on the previous/current frame (equal
-- when stationary). When the ship moved, the patch anchors at the previous
-- stern and extends behind along the measured travel heading rather than the
-- current hull axis, so turns leave the trail in the water instead of rotating
-- it rigidly with the ship. Returns position, heading (forward), right.
function ShipWakeController.resolveTrailSpawn(prevPos, currPos, fallbackFwd, sideOffset, backOffset)
	local pPrev = prevPos or currPos or ZERO
	local pCurr = currPos or pPrev
	local dx = finiteNum(pCurr.X, 0) - finiteNum(pPrev.X, 0)
	local dz = finiteNum(pCurr.Z, 0) - finiteNum(pPrev.Z, 0)
	local mag = math.sqrt(dx * dx + dz * dz)
	local heading
	if mag > 1.0e-4 then
		heading = Vector3.new(dx / mag, 0, dz / mag)
	else
		local fx = if fallbackFwd ~= nil then finiteNum(fallbackFwd.X, 0) else DEFAULT_FORWARD.X
		local fz = if fallbackFwd ~= nil then finiteNum(fallbackFwd.Z, 0) else DEFAULT_FORWARD.Z
		local fm = math.sqrt(fx * fx + fz * fz)
		if fm < 1.0e-4 then
			heading = DEFAULT_FORWARD
		else
			heading = Vector3.new(fx / fm, 0, fz / fm)
		end
	end
	local right = heading:Cross(UP)
	if right.Magnitude < 1.0e-3 then
		right = Vector3.new(1, 0, 0)
	else
		right = right.Unit
	end
	local base = if mag > 1.0e-4 then pPrev else pCurr
	local side = finiteNum(sideOffset, 0)
	local back = math.max(0, finiteNum(backOffset, 0))
	local pos = base + right * side - heading * back
	return Vector3.new(pos.X, base.Y, pos.Z), heading, right
end

-- Pure: advect a wake patch with the sampled water surface velocity plus its
-- decaying lateral drift (dt clamped to >= 0; horizontal components only).
function ShipWakeController.advectWake(pos, waterVelocity, driftVelocity, dt)
	local p = pos or ZERO
	local w = waterVelocity or ZERO
	local d = driftVelocity or ZERO
	local step = math.max(0, finiteNum(dt, 0))
	local vx = finiteNum(w.X, 0) + finiteNum(d.X, 0)
	local vz = finiteNum(w.Z, 0) + finiteNum(d.Z, 0)
	return Vector3.new(p.X + vx * step, p.Y, p.Z + vz * step)
end

-- Pure: per-side wash/spray drive from water-relative lateral slip, hull roll,
-- local submersion/impact, crest foam, speed and wake intensity.
-- sideSign: -1 = port, +1 = starboard. lateralRel: water-relative lateral
-- velocity (+ = toward starboard). roll: rootCF.RightVector.Y (+ = port down).
function ShipWakeController.evaluateSideWash(sideSign, lateralRel, roll, hullImmersion, crest, intensity, throughSpeed)
	local sign = if finiteNum(sideSign, 1) < 0 then -1 else 1
	local lateral = math.max(0, finiteNum(lateralRel, 0) * sign)
	local rollDown = math.max(0, -finiteNum(roll, 0) * sign)
	local extra = math.clamp(finiteNum(hullImmersion, 0), 0, 1)
	local crestC = math.clamp(finiteNum(crest, 0), 0, 1)
	local inten = math.clamp(finiteNum(intensity, 0), 0, 1)
	local through = math.max(0, finiteNum(throughSpeed, 0))
	local immersion = rollDown * 1.5
		+ lateral * 0.14
		+ extra
		+ crestC * 0.30
		+ math.clamp(through / 24, 0, 1) * 0.25
	immersion = math.clamp(immersion, 0, 1)
	local drive = math.clamp(0.2 * inten + immersion * (0.35 + 0.65 * math.max(inten, crestC)), 0, 1)
	local emit = immersion > 0.22 and (through > 1.2 or crestC > 0.35)
	return {
		Immersion = immersion,
		Drive = drive,
		Visible = drive > 0.04,
		Emit = emit,
		RateScale = immersion,
	}
end

function ShipWakeController.new(ship, opts)
	opts = opts or {}
	local config = resolveConfig(opts)
	local self = setmetatable({}, ShipWakeController)
	self.ship = ship
	self.config = config
	self.sampler = opts.sampler
	self.started = false
	self.conn = nil
	self.folder = nil
	self.wake = {}
	self.foam = {}
	self.side = {}
	self.allEntries = {}
	self.spawnTimer = 0
	self.splashTimer = 0
	self.splashStrength = 0
	self.washTimer = 0
	self.rng = Random.new(20261223)
	self.statsAccum = 0
	self.activeWakeCount = 0
	self._prevSternPos = nil
	local wakeCfg = (config and config.Wake) or {}
	self.wakeSpeedMin = wakeCfg.WakeSpeedMin or 2.0
	self.wakeSpeedMax = wakeCfg.WakeSpeedMax or 28.0
	-- Placeholder fallback offsets (replaced by named attachments when present).
	local shipCfg = (config and config.Ship) or {}
	self.halfLength = (tonumber(shipCfg.Length) or 56) * 0.5
	self.halfBeam = (tonumber(shipCfg.Beam) or 18) * 0.5
	self.anchors = {}
	self._anchorRefreshAt = -10
	self._sampleScratch = {}
	self._impactCooldown = 0
	-- Look style (V6 default keeps the exact original wake).
	self.lookId = "NorthAtlanticV6"
	self.lookStyle = nil
	self.wakeTint = WAKE_COLOR
	self.wakeOpacityMultiplier = 1.0
	self.wakeWidthScale = 1.0
	self.wakeLengthScale = 1.0
	self.wakeFragment = 1.0
	self.wakeLifeScale = 1.0
	self.wakeSpawnIntervalScale = 1.0
	self._lookPinned = false
	self._lookAttrKey = nil
	self._lookAccum = 0
	local styleInput = nil
	if opts.lookStyle ~= nil then
		styleInput = opts.lookStyle
	elseif opts.lookId ~= nil then
		styleInput = opts.lookId
	elseif opts.wakeTint ~= nil or opts.wakeOpacityMultiplier ~= nil then
		styleInput = {}
	end
	if styleInput ~= nil then
		if type(styleInput) == "table" then
			styleInput = table.clone(styleInput)
		else
			styleInput = { LookId = styleInput }
		end
		if opts.lookId ~= nil and styleInput.LookId == nil and styleInput.Id == nil then
			styleInput.LookId = opts.lookId
		end
		if opts.wakeTint ~= nil then
			styleInput.Tint = opts.wakeTint
		end
		if opts.wakeOpacityMultiplier ~= nil then
			styleInput.OpacityMultiplier = opts.wakeOpacityMultiplier
		end
		if opts.wakeWidthScale ~= nil then
			styleInput.WidthScale = opts.wakeWidthScale
		end
		if opts.wakeLengthScale ~= nil then
			styleInput.LengthScale = opts.wakeLengthScale
		end
		if opts.wakeFragment ~= nil then
			styleInput.Fragment = opts.wakeFragment
		end
		local foamBody = opts.FoamBody or (if type(opts.palette) == "table" then opts.palette.FoamBody else nil)
		local style = ShipWakeController.resolveLookStyle(styleInput, foamBody)
		self:_applyLookStyle(style)
		self._lookPinned = true
	elseif opts.followWorkspaceLook == false then
		self._lookPinned = true
	end
	return self
end

function ShipWakeController:_getRoot()
	local ship = self.ship
	if ship == nil then
		return nil
	end
	local root = ship.root
	if root ~= nil and root.Parent ~= nil then
		return root
	end
	local model = ship.model
	if model ~= nil then
		return model.PrimaryPart or model:FindFirstChild("ShipRoot")
	end
	return nil
end

function ShipWakeController:_refPos(ref, rootCF, offset)
	if ref ~= nil then
		local ok, pos = pcall(function()
			return ref.WorldPosition
		end)
		if ok and typeof(pos) == "Vector3" then
			return pos
		end
	end
	if rootCF ~= nil then
		return (rootCF * CFrame.new(offset)).Position
	end
	return ZERO
end

function ShipWakeController:_findNamedAttachment(model, root, name)
	local found = nil
	if root ~= nil then
		found = root:FindFirstChild(name, true)
	end
	if found == nil and model ~= nil and model ~= root then
		found = model:FindFirstChild(name, true)
	end
	if found ~= nil and not found:IsA("Attachment") then
		return nil
	end
	return found
end

function ShipWakeController:_resolveAnchors(root, model, force)
	local now = os.clock()
	if not force and now - self._anchorRefreshAt < ANCHOR_REFRESH_INTERVAL then
		return
	end
	self._anchorRefreshAt = now
	local anchors = self.anchors
	for key, name in pairs(ATTACHMENT_NAMES) do
		anchors[key] = self:_findNamedAttachment(model, root, name)
	end
	-- Safe fallback to existing ship refs (placeholder), then root offsets.
	local ship = self.ship
	if anchors.bow == nil and ship ~= nil and ship.bowRef ~= nil then
		anchors.bow = ship.bowRef
	end
	if anchors.stern == nil and ship ~= nil and ship.sternRef ~= nil then
		anchors.stern = ship.sternRef
	end
end

function ShipWakeController:_anchorPos(key, rootCF, fallbackOffset)
	local ref = self.anchors[key]
	if ref ~= nil then
		if ref.Parent == nil then
			self.anchors[key] = nil
			self._anchorRefreshAt = -10
		else
			local ok, pos = pcall(function()
				return ref.WorldPosition
			end)
			if ok and typeof(pos) == "Vector3" then
				return pos
			end
		end
	end
	return self:_refPos(nil, rootCF, fallbackOffset)
end

function ShipWakeController:_sample(pos, time)
	local sampler = self.sampler
	if sampler ~= nil and sampler.sample ~= nil then
		local ok, s = pcall(sampler.sample, pos, time, self._sampleScratch)
		if ok and type(s) == "table" then
			return s
		end
	end
	return nil
end

function ShipWakeController:_regionBlend(pos)
	local sampler = self.sampler
	if sampler ~= nil and sampler.getRegionBlend ~= nil then
		local ok, alpha = pcall(sampler.getRegionBlend, pos)
		if ok and type(alpha) == "number" then
			return alpha
		end
	end
	return 1
end

-- Apply tint / opacity / shape / fragmentation to existing pooled visuals
-- (never creates Instances; used on look switch and start()).
function ShipWakeController:_applyLookVisuals()
	local tint = self.wakeTint or WAKE_COLOR
	for _, entry in ipairs(self.wake or {}) do
		if entry.image ~= nil then
			pcall(function()
				entry.image.ImageColor3 = tint
			end)
		end
		if entry.part ~= nil then
			pcall(function()
				entry.part.Color = tint
			end)
		end
	end
	local function applyEmitterList(list)
		for _, entry in ipairs(list or {}) do
			if entry.emitter ~= nil then
				pcall(function()
					entry.emitter.Color = ColorSequence.new(tint)
				end)
			end
			if entry.part ~= nil then
				pcall(function()
					entry.part.Color = tint
				end)
			end
		end
	end
	applyEmitterList(self.foam)
	applyEmitterList(self.side)
end

function ShipWakeController:_publishLookStyle()
	pcall(function()
		if Workspace == nil or type(Workspace.FindFirstChild) ~= "function" then
			return
		end
		local dbg = Workspace:FindFirstChild("PoolDebug")
		if dbg == nil then
			return
		end
		local tint = self.wakeTint or WAKE_COLOR
		dbg:SetAttribute("ShipWakeLookId", self.lookId or "NorthAtlanticV6")
		dbg:SetAttribute("ShipWakeTintR", math.floor(tint.R * 255 + 0.5))
		dbg:SetAttribute("ShipWakeTintG", math.floor(tint.G * 255 + 0.5))
		dbg:SetAttribute("ShipWakeTintB", math.floor(tint.B * 255 + 0.5))
		dbg:SetAttribute("ShipWakeOpacityMultiplier", self.wakeOpacityMultiplier or 1.0)
		dbg:SetAttribute("ShipWakeWidthScale", self.wakeWidthScale or 1.0)
		dbg:SetAttribute("ShipWakeLengthScale", self.wakeLengthScale or 1.0)
		dbg:SetAttribute("ShipWakeFragment", self.wakeFragment or 1.0)
		dbg:SetAttribute("ShipWakeLifeScale", self.wakeLifeScale or 1.0)
		dbg:SetAttribute("ShipWakeSpawnIntervalScale", self.wakeSpawnIntervalScale or 1.0)
	end)
end

function ShipWakeController:_applyLookStyle(style)
	if style == nil then
		return
	end
	self.lookStyle = style
	self.lookId = style.LookId
	self.wakeTint = style.Tint
	self.wakeOpacityMultiplier = style.OpacityMultiplier
	self.wakeWidthScale = style.WidthScale
	self.wakeLengthScale = style.LengthScale
	self.wakeFragment = style.Fragment
	self.wakeLifeScale = style.LifeScale
	self.wakeSpawnIntervalScale = style.SpawnIntervalScale
	self:_applyLookVisuals()
	self:_publishLookStyle()
end

-- Client-callable look style setter.  Accepts a look id, a profile table or a
-- style override table (see resolveLookStyle).  Pins the look so the optional
-- Workspace.OceanLookActive poll does not override it until refreshLookStyle().
function ShipWakeController:setLookStyle(styleOrLookId, foamBody)
	local kind = type(styleOrLookId)
	if kind ~= "table" and kind ~= "string" then
		return nil
	end
	local style = ShipWakeController.resolveLookStyle(styleOrLookId, foamBody)
	self:_applyLookStyle(style)
	self._lookPinned = true
	return style
end

-- Re-read Workspace.OceanLookActive (and optional OceanLookFoamBody / FoamBody)
-- and apply the matching style.  Called automatically when unpinned.
function ShipWakeController:refreshLookStyle()
	local lookId, foamBody = readWorkspaceLook()
	local style = ShipWakeController.resolveLookStyle(lookId, foamBody)
	self:_applyLookStyle(style)
	self._lookAttrKey = lookAttributeKey(lookId, foamBody)
	return style
end

-- Convenience override for tint and optional opacity multiplier while keeping
-- the current look's shape/fragmentation scales.
function ShipWakeController:setWakeTint(color, opacityMultiplier)
	if typeof(color) ~= "Color3" then
		return false
	end
	self.wakeTint = bytesColor(color.R * 255, color.G * 255, color.B * 255)
	if type(opacityMultiplier) == "number" and opacityMultiplier == opacityMultiplier then
		self.wakeOpacityMultiplier = clampNum(opacityMultiplier, 0.2, 2.0, self.wakeOpacityMultiplier)
	end
	if self.lookStyle ~= nil then
		self.lookStyle.Tint = self.wakeTint
		self.lookStyle.OpacityMultiplier = self.wakeOpacityMultiplier
	end
	self:_applyLookVisuals()
	self:_publishLookStyle()
	self._lookPinned = true
	return true
end

function ShipWakeController:getLookStyle()
	return {
		LookId = self.lookId or "NorthAtlanticV6",
		Tint = self.wakeTint or WAKE_COLOR,
		OpacityMultiplier = self.wakeOpacityMultiplier or 1.0,
		WidthScale = self.wakeWidthScale or 1.0,
		LengthScale = self.wakeLengthScale or 1.0,
		Fragment = self.wakeFragment or 1.0,
		LifeScale = self.wakeLifeScale or 1.0,
		SpawnIntervalScale = self.wakeSpawnIntervalScale or 1.0,
		Pinned = self._lookPinned == true,
	}
end

function ShipWakeController:_refreshLookIfDue(dt)
	if self._lookPinned then
		return
	end
	self._lookAccum = (self._lookAccum or 0) + (tonumber(dt) or 0)
	if self._lookAccum < LOOK_REFRESH_INTERVAL then
		return
	end
	self._lookAccum = 0
	local lookId, foamBody = readWorkspaceLook()
	local key = lookAttributeKey(lookId, foamBody)
	if key == self._lookAttrKey then
		return
	end
	self._lookAttrKey = key
	local style = ShipWakeController.resolveLookStyle(lookId, foamBody)
	self:_applyLookStyle(style)
end

function ShipWakeController:_conform(pos, fwd, normal)
	local up = normal
	if up == nil or up.Magnitude < 1.0e-3 then
		up = UP
	end
	local forward = fwd
	if forward == nil or forward.Magnitude < 1.0e-3 then
		forward = DEFAULT_FORWARD
	end
	if up:Cross(forward).Magnitude < 1.0e-3 then
		up = UP
		if up:Cross(forward).Magnitude < 1.0e-3 then
			forward = DEFAULT_FORWARD
		end
	end
	return CFrame.lookAt(pos, pos + forward, up)
end

function ShipWakeController:_setHidden(entry)
	local part = entry.part
	pcall(function()
		part.Transparency = 1
	end)
	if entry.gui ~= nil then
		pcall(function()
			entry.gui.Enabled = false
		end)
	end
	if entry.image ~= nil then
		pcall(function()
			entry.image.ImageTransparency = 1
		end)
	end
	if entry.emitter ~= nil then
		pcall(function()
			entry.emitter.Enabled = false
			entry.emitter.Rate = 0
		end)
	end
end

function ShipWakeController:_hideAll()
	for _, entry in ipairs(self.allEntries) do
		if entry.kind == "wake" then
			entry.active = false
			entry.age = 0
			entry.driftVel = ZERO
		end
		self:_setHidden(entry)
	end
end

function ShipWakeController:start()
	if self.started then
		return
	end
	self.started = true
	local existing = Workspace:FindFirstChild("ShipWakeVfx")
	if existing ~= nil then
		pcall(function()
			existing:Destroy()
		end)
	end
	local folder = Instance.new("Folder")
	folder.Name = "ShipWakeVfx"
	folder.Parent = Workspace
	self.folder = folder

	for i = 1, WAKE_QUAD_COUNT do
		local part, gui, image = makeWakePatch("Wake" .. i, folder)
		local entry = {
			kind = "wake",
			part = part,
			gui = gui,
			image = image,
			age = 0,
			life = WAKE_LIFE,
			active = false,
			pos = ZERO,
			vel = ZERO,
			driftVel = ZERO,
			width = 6,
			length = 9,
			opacity = 0.7,
			rotation = 0,
		}
		self.wake[#self.wake + 1] = entry
		self.allEntries[#self.allEntries + 1] = entry
	end
	for i = 1, FOAM_COUNT do
		local part = makeQuadPart(if i == 1 then "BowSpray" else "SternSpray", folder)
		part.Size = Vector3.new(4, 0.12, 5)
		local emitter = makeSplashEmitter(part)
		local entry = {
			kind = "foam",
			part = part,
			emitter = emitter,
			age = 0,
			life = 0,
			active = true,
		}
		self.foam[#self.foam + 1] = entry
		self.allEntries[#self.allEntries + 1] = entry
	end
	for i = 1, SIDE_COUNT do
		local part = makeQuadPart(if i == 1 then "SideSprayPort" else "SideSprayStarboard", folder)
		part.Size = Vector3.new(1.5, 0.12, 8)
		local emitter = makeSplashEmitter(part)
		local entry = {
			kind = "side",
			part = part,
			emitter = emitter,
			age = 0,
			life = 0,
			active = true,
		}
		self.side[#self.side + 1] = entry
		self.allEntries[#self.allEntries + 1] = entry
	end

	self.spawnTimer = 0
	self.splashTimer = 0
	self.splashStrength = 0
	self.washTimer = 0
	self.statsAccum = 0
	self:_applyLookVisuals()
	self:_publishLookStyle()
	pcall(function()
		Workspace:SetAttribute("ShipWakeOwner", "ShipWakeController")
	end)
	if self.conn ~= nil then
		pcall(function()
			self.conn:Disconnect()
		end)
	end
	self.conn = RunService.Heartbeat:Connect(function(dt)
		self:_update(dt)
		self:_reportStats(dt or 0)
	end)
end

function ShipWakeController:_spawnWake(prevSternPos, sternPos, right, fwd, intensity, drift, crest, time)
	local target = nil
	local oldest = nil
	local oldestT = -1
	for _, entry in ipairs(self.wake) do
		if not entry.active then
			target = entry
			break
		end
		local t = entry.age / math.max(0.01, entry.life)
		if t > oldestT then
			oldestT = t
			oldest = entry
		end
	end
	if target == nil then
		target = oldest
	end
	if target == nil then
		return
	end
	local lateral = (self.rng:NextNumber() * 2 - 1) * 3.0
	-- Sideways slip through the water leaves the wake behind on the opposite
	-- side of the stern; clamp so drift never swims out of the hull beam.
	local driftShift = math.clamp(-(drift or 0) * 0.22, -self.halfBeam * 0.5, self.halfBeam * 0.5)
	local back = 0.6 + self.rng:NextNumber() * 3.4
	-- Anchor behind the previous stern along the measured travel heading so the
	-- patch stays on the actual prior trajectory (not the current hull axis).
	local spawnPos, heading, trailRight = ShipWakeController.resolveTrailSpawn(
		prevSternPos,
		sternPos,
		fwd,
		lateral + driftShift,
		back
	)
	local sample = self:_sample(spawnPos, time)
	local h = sample and sample.Height or 0
	local vel = (sample and sample.Velocity) or ZERO
	local pos = Vector3.new(spawnPos.X, h + 0.14, spawnPos.Z)
	local crestBoost = math.clamp(crest or 0, 0, 1)
	local widthScale = self.wakeWidthScale or 1.0
	local lengthScale = self.wakeLengthScale or 1.0
	local fragment = self.wakeFragment or 1.0
	local opacityMul = self.wakeOpacityMultiplier or 1.0
	local width = (5.0 + 1.5 * intensity + 1.6 * crestBoost + self.rng:NextNumber() * 0.8) * widthScale
	local length = (8.5 + 2.5 * intensity + 2.0 * crestBoost + self.rng:NextNumber() * 1.2) * lengthScale
	local baseOpacity = math.clamp(0.46 + 0.28 * intensity + 0.18 * crestBoost, 0.3, 0.86)
	-- WindCombedSteel fragments the trail into smaller, dimmer pieces; V6 and
	-- AbyssalGlass take no extra break roll (fragment <= 1.01).
	if fragment > 1.01 and self.rng:NextNumber() < (fragment - 1.0) * 0.10 then
		width *= 0.72
		length *= 0.82
		baseOpacity *= 0.82
	end

	target.active = true
	target.age = 0
	target.life = WAKE_LIFE * (0.65 + 0.5 * self.rng:NextNumber()) * (self.wakeLifeScale or 1.0)
	target.pos = pos
	target.vel = Vector3.new(vel.X, 0, vel.Z)
	target.fwd = heading
	-- Water-relative sideways slip leaves a small decaying lateral component so
	-- turning wakes curve/fragment instead of remaining a straight ribbon.
	local lateralDrift = math.clamp(-(drift or 0) * 0.12, -2.2, 2.2) * (0.35 + 0.65 * intensity)
		+ (self.rng:NextNumber() * 2 - 1) * 0.35
	target.driftVel = trailRight * lateralDrift
	target.width = width
	target.length = length
	target.crest = crestBoost
	target.opacity = baseOpacity
	target.rotation = self.rng:NextNumber(-28 * fragment, 28 * fragment)
	local normal = (sample and sample.Normal) or UP
	target.part.Size = Vector3.new(width, 0.08, length)
	target.part.Transparency = 1
	target.part.CFrame = self:_conform(pos, heading, normal)
	if target.gui ~= nil then
		target.gui.Enabled = true
	end
	if target.image ~= nil then
		local previewAlpha = math.clamp(baseOpacity * opacityMul, 0, 1)
		target.image.ImageColor3 = self.wakeTint or WAKE_COLOR
		target.image.ImageTransparency = 1 - previewAlpha * 0.4
		target.image.Rotation = target.rotation
	end
end

function ShipWakeController:_updateWake(dt, fwd, right, intensity, time)
	local driftDecay = math.exp(-0.9 * dt)
	for _, entry in ipairs(self.wake) do
		if entry.active then
			entry.age += dt
			if entry.age >= entry.life then
				entry.active = false
				self:_setHidden(entry)
			else
				local drift = entry.driftVel or ZERO
				local pos = ShipWakeController.advectWake(entry.pos, entry.vel, drift, dt)
				entry.pos = pos
				if drift.Magnitude > 0.01 then
					entry.driftVel = drift * driftDecay
				else
					entry.driftVel = ZERO
				end
				local sample = self:_sample(pos, time)
				if sample ~= nil and sample.Velocity ~= nil then
					local wv = sample.Velocity
					entry.vel = Vector3.new(finiteNum(wv.X, 0), 0, finiteNum(wv.Z, 0))
				end
				local h = sample and sample.Height or 0
				local normal = (sample and sample.Normal) or UP
				local t = math.clamp(entry.age / math.max(0.01, entry.life), 0, 1)
				local width = entry.width * (0.78 + 0.95 * t)
				local length = entry.length * (0.82 + 0.8 * t)
				local fadeIn = math.clamp(t / 0.12, 0, 1)
				local fadeOut = 1 - math.clamp((t - 0.42) / 0.58, 0, 1)
				local alpha = fadeIn * fadeOut * (entry.opacity or 0.6) * (self.wakeOpacityMultiplier or 1.0)
				local part = entry.part
				if part ~= nil and part.Parent ~= nil then
					-- Keep each patch on its spawn-time trajectory heading so the
					-- whole trail never rotates rigidly as the ship turns.
					local trailFwd = entry.fwd or fwd
					part.CFrame = self:_conform(Vector3.new(pos.X, h + 0.10, pos.Z), trailFwd, normal)
					part.Size = Vector3.new(width, 0.08, length)
					part.Transparency = 1
					if entry.image ~= nil then
						entry.image.ImageTransparency = 1 - math.clamp(alpha, 0, 1)
						entry.image.Rotation = (entry.rotation or 0) + t * 8
					end
				end
			end
		end
	end
end

function ShipWakeController:_updateFoam(entry, pos, fwd, sizeX, sizeZ, alpha, emitterOn, rate, splashiness, time)
	local sample = self:_sample(pos, time)
	local h = sample and sample.Height or 0
	local normal = (sample and sample.Normal) or UP
	local cf = self:_conform(Vector3.new(pos.X, h + 0.28, pos.Z), fwd, normal)
	if entry.part ~= nil and entry.part.Parent ~= nil then
		-- Host part stays invisible; only the textured particle emitter renders.
		entry.part.CFrame = cf
		entry.part.Size = Vector3.new(math.max(1.5, sizeX * 0.45), 0.12, math.max(1.5, sizeZ * 0.45))
		entry.part.Transparency = 1
	end
	local emitter = entry.emitter
	if emitter ~= nil then
		if emitterOn then
			emitter.Rate = rate * clampNum(self.wakeOpacityMultiplier, 0.4, 1.5, 1.0)
			local sp = splashiness or 0.5
			emitter.Speed = NumberRange.new(7 + 8 * sp, 15 + 10 * sp)
			emitter.Enabled = true
		elseif emitter.Enabled then
			emitter.Enabled = false
			emitter.Rate = 0
		end
	end
end

function ShipWakeController:_update(dt)
	if not self.started then
		return
	end
	local root = self:_getRoot()
	if root == nil then
		self._prevSternPos = nil
		self:_hideAll()
		return
	end
	if dt <= 0 then
		dt = 1 / 60
	end
	self:_refreshLookIfDue(dt)

	local model = self.ship and self.ship.model
	if model == nil then
		model = Workspace:FindFirstChild("ExistingShip") or Workspace:FindFirstChild("StormBoat")
	end
	self:_resolveAnchors(root, model, false)

	local rootCF = root.CFrame
	local rootPos = rootCF.Position
	local rawFwd = rootCF.LookVector
	local fwd = Vector3.new(rawFwd.X, 0, rawFwd.Z)
	if fwd.Magnitude < 1.0e-3 then
		fwd = DEFAULT_FORWARD
	else
		fwd = fwd.Unit
	end
	local right = fwd:Cross(UP)
	if right.Magnitude < 1.0e-3 then
		right = Vector3.new(1, 0, 0)
	else
		right = right.Unit
	end

	local bowPos = self:_anchorPos("bow", rootCF, Vector3.new(0, 0, -self.halfLength))
	local sternPos = self:_anchorPos("stern", rootCF, Vector3.new(0, 0, self.halfLength))
	local portPos = self:_anchorPos("port", rootCF, Vector3.new(-self.halfBeam * 0.7, 0, -2))
	local starboardPos = self:_anchorPos("starboard", rootCF, Vector3.new(self.halfBeam * 0.7, 0, -2))

	if self:_regionBlend(bowPos) < 0.2 then
		self._prevSternPos = nil
		self:_hideAll()
		return
	end
	local prevSternPos = self._prevSternPos or sternPos

	-- Physics-timestamp water sampling (raw shared clock, same as buoyancy).
	local now = Workspace:GetServerTimeNow()
	local velocity = root.AssemblyLinearVelocity or ZERO
	local angular = (root :: any).AssemblyAngularVelocity or ZERO

	local bowSample = self:_sample(bowPos, now)
	local bowWaterVel = (bowSample and bowSample.Velocity) or ZERO
	local bowNormal = (bowSample and bowSample.Normal) or UP
	if bowNormal.Magnitude < 1.0e-3 then
		bowNormal = UP
	else
		bowNormal = bowNormal.Unit
	end
	local bowBreaking = math.clamp(tonumber(bowSample and bowSample.Breaking) or 0, 0, 1)
	local bowFoamMask = math.clamp(tonumber(bowSample and bowSample.FoamMask) or 0, 0, 1)
	local crestFactor = math.clamp(bowBreaking + bowFoamMask * 0.8, 0, 1)

	-- Speed through water = |relative velocity| (ship velocity minus water
	-- velocity), evaluated at the bow with rigid-body angular contribution.
	local bowVel = velocity + angular:Cross(bowPos - rootPos)
	local bowRel = bowVel - bowWaterVel
	local bowHoriz = Vector3.new(bowRel.X, 0, bowRel.Z)
	local throughSpeed = bowHoriz.Magnitude
	local drift = bowRel:Dot(right)
	local normalImpact = math.max(0, -bowRel:Dot(bowNormal))
	local intensity = math.clamp((throughSpeed - self.wakeSpeedMin) / math.max(0.01, self.wakeSpeedMax - self.wakeSpeedMin), 0, 1)

	if self.splashTimer > 0 then
		self.splashTimer = math.max(0, self.splashTimer - dt)
	end
	if self.washTimer > 0 then
		self.washTimer = math.max(0, self.washTimer - dt)
	end
	if self._impactCooldown > 0 then
		self._impactCooldown = math.max(0, self._impactCooldown - dt)
	end
	-- Wave-face normal impact splash trigger (cooldown-bounded).
	if normalImpact > 4.0 and throughSpeed > 1.0 and self._impactCooldown <= 0 then
		local s = math.clamp(normalImpact / 14, 0.25, 1)
		self.splashStrength = math.max(self.splashStrength, s)
		self.splashTimer = math.max(self.splashTimer, 0.35 + 0.35 * s)
		self._impactCooldown = 0.8
	end
	if self.washTimer <= 0 and self.splashTimer <= 0 then
		self.splashStrength = 0
	end
	local splash = self.splashStrength

	-- Spawn wake quads behind the stern while the ship moves through water or
	-- a breaking crest pushes foam past the stern.
	local wakeDrive = math.max(intensity, crestFactor * 0.35 * math.clamp(throughSpeed / math.max(1, self.wakeSpeedMin), 0, 1))
	if wakeDrive > 0.02 then
		self.spawnTimer += dt
		local interval = (0.36 + (0.09 - 0.36) * intensity) * (1 - 0.35 * crestFactor)
		interval = math.max(0.08, interval) * (self.wakeSpawnIntervalScale or 1.0)
		local guard = 0
		while self.spawnTimer >= interval and guard < 3 do
			self.spawnTimer -= interval
			guard += 1
			self:_spawnWake(prevSternPos, sternPos, right, fwd, intensity, drift, crestFactor, now)
		end
	else
		self.spawnTimer = 0
	end
	self:_updateWake(dt, fwd, right, intensity, now)

	-- Foam mound 1: bow; foam mound 2: stern / wash.
	local bowFoam = self.foam[1]
	if bowFoam ~= nil then
		local impactTerm = math.clamp(normalImpact / 12, 0, 1)
		local bowDrive = math.clamp(crestFactor * 0.8 + impactTerm * 0.9, 0, 1)
		local visible = intensity > 0.02 or self.splashTimer > 0 or (throughSpeed > 1.5 and bowDrive > 0.25)
		local scale = 0.55 + 0.6 * intensity + (if self.splashTimer > 0 then 0.35 * splash else 0) + 0.2 * crestFactor
		local alpha = if visible then math.clamp(0.62 - 0.35 * intensity - 0.2 * splash - 0.12 * crestFactor, 0.08, 1) else 1
		local emitterOn = self.splashTimer > 0 or (throughSpeed > 2.0 and bowDrive > 0.18)
		local rate = 16 + 54 * splash + 38 * bowDrive * math.clamp(throughSpeed / 6, 0.3, 1)
		self:_updateFoam(bowFoam, bowPos + fwd * 1.5, fwd, 7 * scale, 10 * scale, alpha, emitterOn, rate, math.max(splash, bowDrive * 0.85, 0.35), now)
	end
	local sternFoam = self.foam[2]
	if sternFoam ~= nil then
		local visible = intensity > 0.02 or self.washTimer > 0 or (throughSpeed > 1.0 and crestFactor > 0.35)
		local scale = 0.5 + 0.5 * intensity + (if self.washTimer > 0 then 0.4 * math.max(0.5, splash) else 0) + 0.25 * crestFactor
		local alpha = if visible then math.clamp(0.68 - 0.35 * intensity - 0.2 * splash - 0.12 * crestFactor, 0.08, 1) else 1
		local emitterOn = self.washTimer > 0 or self.splashTimer > 0 or (crestFactor > 0.3 and throughSpeed > 1.0)
		local rate = 14 + 50 * math.max(0.4, splash) + 26 * crestFactor
		self:_updateFoam(sternFoam, sternPos - fwd * 1.0, fwd, 8 * scale, 11 * scale, alpha, emitterOn, rate, math.max(0.4, splash, crestFactor * 0.7), now)
	end

	-- Hull side spray strips (port index 1, starboard index 2): asymmetric on
	-- roll (RightVector.Y) and cross-wave drift, with pooled side emitters.
	local roll = rootCF.RightVector.Y
	for i, entry in ipairs(self.side) do
		local sign = if i == 1 then -1 else 1
		local sidePos = if sign < 0 then portPos else starboardPos
		local sample = self:_sample(sidePos, now)
		local waterVel = (sample and sample.Velocity) or ZERO
		local normal = (sample and sample.Normal) or UP
		local h = (sample and sample.Height) or 0
		if normal.Magnitude < 1.0e-3 then
			normal = UP
		else
			normal = normal.Unit
		end
		local sideBreaking = math.clamp(tonumber(sample and sample.Breaking) or 0, 0, 1)
		local sideFoamMask = math.clamp(tonumber(sample and sample.FoamMask) or 0, 0, 1)
		local sideCrest = math.clamp(sideBreaking + sideFoamMask * 0.8, 0, 1)
		local sideVel = velocity + angular:Cross(sidePos - rootPos)
		local sideRel = sideVel - waterVel
		local sideThrough = math.sqrt(sideRel.X * sideRel.X + sideRel.Z * sideRel.Z)
		local sideDrift = sideRel:Dot(right)
		local sideImpact = math.max(0, -sideRel:Dot(normal))
		local wash = ShipWakeController.evaluateSideWash(
			sign,
			sideDrift,
			roll,
			sideImpact * 0.10,
			sideCrest,
			intensity,
			sideThrough
		)
		local immersion = wash.Immersion
		local drive = wash.Drive
		local visible = wash.Visible or self.splashTimer > 0
		local alpha = if visible then math.clamp(0.9 - 0.55 * drive - 0.15 * splash, 0.18, 1) else 1
		local length = 12 + 9 * intensity + 4 * sideCrest
		local cf = self:_conform(Vector3.new(sidePos.X, h + 0.16, sidePos.Z), fwd, normal)
		local part = entry.part
		if part ~= nil and part.Parent ~= nil then
			part.CFrame = cf
			part.Size = Vector3.new(1.5, 0.12, length)
			part.Transparency = 1
		end
		local emitter = entry.emitter
		if emitter ~= nil then
			local emitOn = wash.Emit or self.splashTimer > 0
			if emitOn then
				local rate = SIDE_EMITTER_MAX_RATE * wash.RateScale * clampNum(self.wakeOpacityMultiplier, 0.4, 1.5, 1.0)
				emitter.Rate = rate
				emitter.Speed = NumberRange.new(6 + 6 * immersion, 13 + 8 * immersion)
				emitter.Enabled = true
			elseif emitter.Enabled then
				emitter.Enabled = false
				emitter.Rate = 0
			end
		end
	end
	self._prevSternPos = sternPos
end

function ShipWakeController:_reportStats(dt)
	self.statsAccum += dt
	if self.statsAccum < 0.2 then
		return
	end
	self.statsAccum = 0
	local active = 0
	for i = 1, #self.wake do
		if self.wake[i].active then
			active += 1
		end
	end
	local dbg = if type(Workspace.FindFirstChild) == "function" then Workspace:FindFirstChild("PoolDebug") else nil
	if dbg ~= nil and not self._lookReported then
		self._lookReported = true
		self:_publishLookStyle()
	end
	if self.lastReportedActive == active then
		return
	end
	self.lastReportedActive = active
	self.activeWakeCount = active
	if dbg ~= nil then
		dbg:SetAttribute("ShipWakeActivePatches", active)
		dbg:SetAttribute("ShipWakePool", #self.wake)
		dbg:SetAttribute("ShipWakeOwner", "ShipWakeController")
		dbg:SetAttribute("ShipWakeTexture", WAKE_TEXTURE)
		dbg:SetAttribute("ShipWakeSingleOwner", Workspace:FindFirstChild("StormBoatVfx") == nil)
	end
end

function ShipWakeController:onImpact(strength, _pos)
	local s = tonumber(strength) or 0
	if s <= 0 then
		return
	end
	s = math.clamp(s, 0, 1)
	self.splashStrength = math.max(self.splashStrength, s)
	self.splashTimer = math.max(self.splashTimer, 0.8 + 0.3 * s)
end

function ShipWakeController:onSternClear()
	self.washTimer = 2.2
	self.splashTimer = math.max(self.splashTimer, 1.4)
	self.splashStrength = math.max(self.splashStrength, 0.85)
end

function ShipWakeController:stop()
	self.started = false
	if self.conn ~= nil then
		pcall(function()
			self.conn:Disconnect()
		end)
		self.conn = nil
	end
	if self.folder ~= nil then
		pcall(function()
			self.folder:Destroy()
		end)
		self.folder = nil
	end
	self.wake = {}
	self.foam = {}
	self.side = {}
	self.allEntries = {}
	self.splashTimer = 0
	self.washTimer = 0
	self.splashStrength = 0
	self._impactCooldown = 0
	self._prevSternPos = nil
	pcall(function()
		if Workspace:GetAttribute("ShipWakeOwner") == "ShipWakeController" then
			Workspace:SetAttribute("ShipWakeOwner", nil)
		end
	end)
end

return ShipWakeController
