--!nonstrict
--[[
	MenuStormVfx - storm weather VFX for the TEMPEST TIDE title screen.

	Self-contained local client controller:
	  * applies the clean plain-gradient menu sky (SkyFacesTitle base/flash are
	    the same StormGrey gradient faces - no cloud images on the skybox)
	  * a lightweight partial CloudCards deck (4-6 camera-facing SurfaceGui
	    image cards using approved V2 Tower/Canopy/Shelf/Scud/Anvil art) in
	    selected sky sectors around the title board; centre, zenith and moon
	    stay clear, cards drift slowly and brighten briefly on cloud flashes
	  * camera-following slanted rain particle rigs (near / mid / far sheet)
	  * seeded pooled branching Beam lightning in the sky around the title board
	  * brief cloud-sky / Lighting flash pulses, restored to exact menu baseline
	  * inexpensive 2D thunder pool (AudioPlayer -> AudioDeviceOutput, legacy fallback)

	Usage (MenuExperience):
		local controller = MenuStormVfx.new(Workspace.CurrentCamera, {
			skyBase = { Rt = "rbxassetid://...", ... },
			skyFlash = { Rt = "...", ... },
			thunderIds = { close = "...", mid = "...", far = "..." },
		})
		controller:start()
		...
		controller:stop()      -- before restoring gameplay Lighting/camera
		controller:destroy()

	One Heartbeat connection; no per-frame instance creation. Safe if Sky / lighting
	effects / audio objects are missing (guarded with pcall).
]]

local Lighting = game:GetService("Lighting")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local SoundService = game:GetService("SoundService")
local Workspace = game:GetService("Workspace")

-- Shared sparse CloudCards deck (src/storm/StormCloudDeck.luau mapped to
-- ReplicatedStorage.OceanShared.StormCloudDeck). Loaded lazily so the menu
-- module still loads safely if the shared folder is slow.
local StormCloudDeckModule = nil
local function getCloudDeckModule()
	if StormCloudDeckModule ~= nil then
		return StormCloudDeckModule
	end
	local ok, mod = pcall(function()
		local shared = ReplicatedStorage:WaitForChild("OceanShared", 5)
		if shared == nil then
			return nil
		end
		return require(shared:WaitForChild("StormCloudDeck", 5))
	end)
	if ok and type(mod) == "table" then
		StormCloudDeckModule = mod
		return mod
	end
	warn("[MenuStormVfx] StormCloudDeck shared module unavailable; title cloud cards skipped")
	return nil
end

local MenuStormVfx = {}
MenuStormVfx.__index = MenuStormVfx

local DEFAULT_RAIN = "rbxassetid://122506808618437"
local DEFAULT_SHEET = "rbxassetid://109422782597443"
local LIGHTNING_CORE = "rbxassetid://140500783287783"
local LIGHTNING_GLOW = "rbxassetid://110529699924620"

local DEFAULT_THUNDER = {
	close = "rbxassetid://103516960482192",
	mid = "rbxassetid://91379128775848",
	far = "rbxassetid://129822760772205",
}

local WIND_SLANT = 0.34
local FALL_DIRECTION = Vector3.new(-0.88 * WIND_SLANT, -1, 0.47 * WIND_SLANT).Unit
local BOLT_POINT_COUNT = 16
local BOLT_SEGMENTS = BOLT_POINT_COUNT - 1
local BOLT_BRANCHES = 3
local BOLT_BRANCH_POINT_COUNT = 8
local BOLT_BRANCH_SEGMENTS = BOLT_BRANCH_POINT_COUNT - 1
local BOLT_LEVEL2_POINT_COUNT = 6
local BOLT_SLOTS = 2
local THUNDER_SPEED_STUDS = 1225 -- 343 m/s at 0.28 m/stud

-- Thin, irregular, desaturated lightning: near-white core + pale blue-grey halo.
local BOLT_CORE_COLOR = Color3.fromRGB(245, 248, 255)
local BOLT_HALO_COLOR = Color3.fromRGB(170, 190, 215)
local BRANCH_CORE_COLOR = Color3.fromRGB(225, 232, 242)
local BRANCH_HALO_COLOR = Color3.fromRGB(188, 200, 218)
local BOLT_HALO_SCALE = 3.2 -- halo width = 3.2x core width
local VISIBLE_BOLT_CHANCE = 0.30 -- 30% branching bolts, 70% cloud-only flashes

-- Neutral cold white-grey flash targets (never saturated blue).
local FLASH_AMBIENT = Color3.fromRGB(170, 186, 204)
local FLASH_OUTDOOR = Color3.fromRGB(190, 208, 228)
local FLASH_SHIFT = Color3.fromRGB(228, 234, 242)
local FLASH_TINT = Color3.fromRGB(236, 240, 246)

local function smooth01(v: number): number
	local t = math.clamp(v, 0, 1)
	return t * t * (3 - 2 * t)
end

local function facePropertyNames()
	return "Rt", "Lf", "Up", "Dn", "Bk", "Ft"
end

local SKY_PROP = {
	Rt = "SkyboxRt",
	Lf = "SkyboxLf",
	Up = "SkyboxUp",
	Dn = "SkyboxDn",
	Bk = "SkyboxBk",
	Ft = "SkyboxFt",
}

local function makeHostPart(parent: Instance, name: string, size: Vector3): Part
	local part = Instance.new("Part")
	part.Name = name
	part.Anchored = true
	part.CanCollide = false
	part.CanQuery = false
	part.CanTouch = false
	part.CastShadow = false
	part.Massless = true
	part.Transparency = 1
	part.Material = Enum.Material.SmoothPlastic
	part.TopSurface = Enum.SurfaceType.Smooth
	part.BottomSurface = Enum.SurfaceType.Smooth
	part.Size = size
	part.CFrame = CFrame.new(0, -500, 0)
	part.Parent = parent
	return part
end

local function makeRainEmitter(host: Part, name: string, textureId: string, rate: number, isSheet: boolean, intensity: number): ParticleEmitter
	local emitter = Instance.new("ParticleEmitter")
	emitter.Name = name
	emitter.Enabled = false
	emitter.Rate = 0
	emitter.Acceleration = Vector3.zero
	emitter.Drag = 0
	emitter.LockedToPart = false
	emitter.WindAffectsDrag = false
	emitter.Shape = Enum.ParticleEmitterShape.Box
	emitter.ShapeStyle = Enum.ParticleEmitterShapeStyle.Volume
	emitter.ShapeInOut = Enum.ParticleEmitterShapeInOut.Outward
	emitter.EmissionDirection = Enum.NormalId.Front
	emitter.SpreadAngle = Vector2.new(1.0, 1.0)
	emitter.LightEmission = 0.05
	emitter.LightInfluence = 0.85
	if isSheet then
		emitter.Lifetime = NumberRange.new(0.55, 0.70)
		emitter.Speed = NumberRange.new(164, 186)
		emitter.Color = ColorSequence.new(Color3.fromRGB(208, 214, 220))
		emitter.Size = NumberSequence.new(13)
		emitter.Orientation = Enum.ParticleOrientation.FacingCamera
		emitter.Squash = NumberSequence.new(0)
		emitter.Rotation = NumberRange.new(-16.5, -16.5)
		emitter.Transparency = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 1),
			NumberSequenceKeypoint.new(0.18, 0.80),
			NumberSequenceKeypoint.new(0.72, 0.84),
			NumberSequenceKeypoint.new(1, 1),
		})
	else
		emitter.Lifetime = NumberRange.new(0.34, 0.48)
		emitter.Speed = NumberRange.new(184, 216)
		emitter.Color = ColorSequence.new(Color3.fromRGB(214, 220, 226))
		emitter.Size = NumberSequence.new(0.42)
		emitter.Orientation = Enum.ParticleOrientation.VelocityParallel
		emitter.Squash = NumberSequence.new(-6.5)
		emitter.Transparency = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 1),
			NumberSequenceKeypoint.new(0.16, 0.62),
			NumberSequenceKeypoint.new(0.72, 0.68),
			NumberSequenceKeypoint.new(1, 1),
		})
	end
	if textureId ~= "" then
		emitter.Texture = textureId
	end
	emitter:SetAttribute("BaseRate", math.max(0, rate * math.clamp(intensity or 1, 0, 1.5)))
	emitter.Parent = host
	return emitter
end

local function makeWire(parent: Instance, source: Instance, target: Instance): Instance?
	local ok, wire = pcall(function()
		local w = Instance.new("Wire")
		w.Name = "Wire"
		w.SourceInstance = source
		w.TargetInstance = target
		w.Parent = parent
		return w
	end)
	if ok and wire ~= nil then
		return wire
	end
	return nil
end

function MenuStormVfx.new(camera: Camera?, options: any?)
	local opts = if type(options) == "table" then options else {}
	local self = setmetatable({}, MenuStormVfx)
	self._camera = camera or Workspace.CurrentCamera
	self._options = opts
	self._skyBase = type(opts.skyBase) == "table" and opts.skyBase or {}
	self._skyFlash = type(opts.skyFlash) == "table" and opts.skyFlash or {}
	self._rainTexture = if type(opts.rainTexture) == "string" and opts.rainTexture ~= "" then opts.rainTexture else DEFAULT_RAIN
	self._sheetTexture = if type(opts.sheetTexture) == "string" and opts.sheetTexture ~= "" then opts.sheetTexture else DEFAULT_SHEET
	local thunder = if type(opts.thunderIds) == "table" then opts.thunderIds else {}
	self._thunderIds = {
		close = if type(thunder.close) == "string" and thunder.close ~= "" then thunder.close else DEFAULT_THUNDER.close,
		mid = if type(thunder.mid) == "string" and thunder.mid ~= "" then thunder.mid else DEFAULT_THUNDER.mid,
		far = if type(thunder.far) == "string" and thunder.far ~= "" then thunder.far else DEFAULT_THUNDER.far,
	}
	self._seed = if type(opts.seed) == "number" then math.floor(opts.seed) else 20261222
	self._rng = Random.new(self._seed)
	self._intensity = if type(opts.intensity) == "number" then opts.intensity else 1
	self._reducedMotion = opts.reducedMotion == true
	self._started = false
	self._destroyed = false
	self._connection = nil
	self._folder = nil
	self._rigFolder = nil
	self._output = nil
	self._players = {}
	self._soundPool = {}
	self._thunderBusy = {}
	self._playEpoch = 0
	self._rainRigs = {}
	self._cloudDeck = nil
	self._skyRef = nil
	self._skyOwned = false
	self._skySnapshot = nil
	self._skyLit = false
	self._lightSnapshot = nil
	self._bloom = nil
	self._bloomIntensity = nil
	self._colorCorrection = nil
	self._ccSnapshot = nil
	self._flashEnv = 0
	self._flashActive = false
	self._flashPulseStart = 0
	self._flashPulses = {}
	self._boltSlots = {}
	self._activeBolt = nil
	self._nextSlot = 1
	self._nextBoltAt = 0
	self._pendingClusters = 0
	self._forceNextBolt = false
	self._lastDebugBolt = nil
	self._boltCount = 0
	self._time = 0
	self._origin = if typeof(opts.origin) == "Vector3" then opts.origin else Vector3.zero
	self:buildPool()
	return self
end

function MenuStormVfx:_debug(key: string, value: any)
	local dbg = Workspace:FindFirstChild("PoolDebug")
	if dbg ~= nil then
		dbg:SetAttribute(key, value)
	end
end

function MenuStormVfx:buildPool()
	if self._boltSlots ~= nil and #self._boltSlots > 0 then
		return
	end
	-- Rain/lightning parts live under a temporary local folder.
	local folder = Instance.new("Folder")
	folder.Name = "MenuStormVfx"
	folder.Parent = Workspace
	self._folder = folder

	-- Rain rigs ---------------------------------------------------------------
	local defs = {
		{
			name = "MenuRainNear",
			size = Vector3.new(110, 78, 14),
			forward = 28,
			yOffset = 18,
			rate = 150,
			sheet = false,
		},
		{
			name = "MenuRainMid",
			size = Vector3.new(190, 110, 26),
			forward = 46,
			yOffset = 22,
			rate = 180,
			sheet = false,
		},
		{
			name = "MenuRainSheet",
			size = Vector3.new(250, 130, 34),
			forward = 68,
			yOffset = 24,
			rate = 90,
			sheet = true,
		},
	}
	for _, def in ipairs(defs) do
		local part = makeHostPart(folder, def.name, def.size)
		local emitter = makeRainEmitter(
			part,
			def.name .. "Emitter",
			if def.sheet then self._sheetTexture else self._rainTexture,
			def.rate,
			def.sheet,
			self._intensity
		)
		table.insert(self._rainRigs, {
			part = part,
			emitter = emitter,
			forward = def.forward,
			yOffset = def.yOffset,
			isSheet = def.sheet,
		})
	end

	-- Lightning beam pool -----------------------------------------------------
	local boltFolder = Instance.new("Folder")
	boltFolder.Name = "LightningVfx"
	boltFolder.Parent = folder
	for s = 1, BOLT_SLOTS do
		local anchor = makeHostPart(boltFolder, "BoltSlot" .. tostring(s), Vector3.new(1, 1, 1))
		anchor.CFrame = CFrame.new(self._origin)
		local function buildChannel(prefix: string, pointCount: number, coreColor: Color3, haloColor: Color3)
			local attachments = {}
			for i = 1, pointCount do
				local att = Instance.new("Attachment")
				att.Name = prefix .. "P" .. tostring(i)
				att.Position = Vector3.zero
				att.Parent = anchor
				attachments[i] = att
			end
			local segments = {}
			for i = 1, pointCount - 1 do
				local function beam(layer: string, color: Color3, width: number, transparency: number, texture: string, lightEmission: number): Beam
					local b = Instance.new("Beam")
					b.Name = prefix .. layer .. tostring(i)
					b.Enabled = false
					b.Attachment0 = attachments[i]
					b.Attachment1 = attachments[i + 1]
					b.Color = ColorSequence.new(color)
					b.Width0 = width
					b.Width1 = width
					b.Transparency = NumberSequence.new(transparency)
					b.Segments = 1
					b.FaceCamera = true
					b.LightEmission = lightEmission
					b.LightInfluence = 0
					b.Texture = texture
					b.TextureLength = 1
					b.TextureSpeed = 0
					b.ZOffset = 0
					b.Parent = anchor
					return b
				end
				-- At most two visible layers per segment: near-white core + pale halo.
				segments[i] = {
					core = beam("Core", coreColor, 1.2, 0.0, LIGHTNING_CORE, 1),
					halo = beam("Halo", haloColor, 1.2 * BOLT_HALO_SCALE, 0.90, LIGHTNING_GLOW, 0.9),
				}
			end
			return { attachments = attachments, segments = segments }
		end
		local main = buildChannel("M", BOLT_POINT_COUNT, BOLT_CORE_COLOR, BOLT_HALO_COLOR)
		local branches = {}
		local allSegments = {}
		for i, seg in ipairs(main.segments) do
			allSegments[#allSegments + 1] = seg
		end
		for b = 1, BOLT_BRANCHES do
			local branch = buildChannel("B" .. tostring(b) .. "_", BOLT_BRANCH_POINT_COUNT, BRANCH_CORE_COLOR, BRANCH_HALO_COLOR)
			branches[b] = branch
			for _, seg in ipairs(branch.segments) do
				allSegments[#allSegments + 1] = seg
			end
		end
		local level2 = buildChannel("L2_", BOLT_LEVEL2_POINT_COUNT, BRANCH_CORE_COLOR, BRANCH_HALO_COLOR)
		for _, seg in ipairs(level2.segments) do
			allSegments[#allSegments + 1] = seg
		end
		self._boltSlots[s] = {
			anchor = anchor,
			attachments = main.attachments,
			segments = main.segments,
			branches = branches,
			level2 = level2,
			allSegments = allSegments,
			appliedEnv = -1,
			active = false,
		}
	end

	-- Audio rig (2D direct output; no listener dependency) ---------------------
	local okAudio, err = pcall(function()
		local rig = Instance.new("Folder")
		rig.Name = "MenuStormVfxRig"
		rig.Parent = SoundService
		self._rigFolder = rig
		local output = Instance.new("AudioDeviceOutput")
		output.Name = "MenuStormOutput"
		output.Parent = rig
		self._output = output
		for i = 1, 3 do
			local player = Instance.new("AudioPlayer")
			player.Name = "MenuThunder_" .. tostring(i)
			player.Looping = false
			player.Volume = 0
			player.Parent = rig
			if makeWire(rig, player, output) ~= nil then
				table.insert(self._players, player)
			else
				player:Destroy()
			end
		end
		if #self._players == 0 then
			error("AudioPlayer wiring unavailable")
		end
	end)
	if not okAudio or #self._players == 0 then
		-- Legacy fallback: pooled Sound objects played locally.
		self._output = nil
		pcall(function()
			local rig = Instance.new("Folder")
			rig.Name = "MenuStormVfxRig"
			rig.Parent = SoundService
			self._rigFolder = rig
			for i = 1, 3 do
				local sound = Instance.new("Sound")
				sound.Name = "MenuThunder_" .. tostring(i)
				sound.Volume = 0
				sound.Parent = rig
				table.insert(self._soundPool, sound)
			end
		end)
	end
end

function MenuStormVfx:_applySkyFaces(lit: boolean)
	local sky = self._skyRef
	if sky == nil or sky.Parent == nil then
		return
	end
	local faces = if lit then self._skyFlash else self._skyBase
	if type(faces) ~= "table" then
		return
	end
	local any = false
	for _, key in ipairs({ facePropertyNames() }) do
		local id = faces[key]
		if type(id) == "string" and id ~= "" then
			any = true
			pcall(function()
				if (sky :: any)[SKY_PROP[key]]~=id then (sky :: any)[SKY_PROP[key]]=id end
			end)
		end
	end
	if any then
		self._skyLit = lit
	end
end

function MenuStormVfx:_ensureSky()
	local sky = Lighting:FindFirstChildOfClass("Sky")
	if sky == nil then
		local newSky = Instance.new("Sky")
		newSky.Name = "MenuStormSky"
		newSky.Parent = Lighting
		self._skyOwned = true
		sky = newSky
	else
		self._skyOwned = false
	end
	self._skyRef = sky
	local snap = {}
	local anyBase = false
	for _, key in ipairs({ facePropertyNames() }) do
		local prop = SKY_PROP[key]
		snap[prop] = (sky :: any)[prop]
		if type(self._skyBase[key]) == "string" and self._skyBase[key] ~= "" then
			anyBase = true
		end
	end
	self._skySnapshot = snap
	if anyBase then
		self._skyLit = false
		self:_applySkyFaces(false)
	end
end

-- ---------------------------------------------------------------------------
-- Partial title CloudCards deck (shared StormCloudDeck module: same 6
-- camera-facing soft V2 cards as gameplay; no 3D meshes, no skybox clouds)
-- ---------------------------------------------------------------------------

function MenuStormVfx:_buildCloudCards(epoch: number)
	if self._cloudDeck ~= nil then
		return
	end
	local deckMod = getCloudDeckModule()
	if deckMod == nil or self._destroyed or not self._started or self._playEpoch~=epoch then
		return
	end
	local parent = self._folder
	if parent == nil then
		parent = Workspace
	end
	local ok, deck = pcall(function()
		local options: any = { visible = true }
		if type((deckMod :: any).TitleDefinitions) == "table" then
			options.definitions = (deckMod :: any).TitleDefinitions
		end
		return deckMod.new(parent, options)
	end)
	if ok and deck ~= nil then
		if self._destroyed or not self._started or self._playEpoch~=epoch then
			pcall(function()deck:destroy()end);return
		end
		self._cloudDeck = deck
		deck:update(0, self._camera or Workspace.CurrentCamera)
	else
		warn("[MenuStormVfx] failed to build title CloudCards deck")
	end
end

function MenuStormVfx:_destroyCloudCards()
	local deck = self._cloudDeck
	if deck ~= nil then
		pcall(function()
			deck:destroy()
		end)
		self._cloudDeck = nil
	end
end

function MenuStormVfx:_updateCloudCards(dt: number, cam: Camera?)
	local deck = self._cloudDeck
	if deck ~= nil then
		deck:update(dt, cam)
	end
end

function MenuStormVfx:_applyCloudFlash(env: number)
	local deck = self._cloudDeck
	if deck ~= nil then
		deck:setFlash(env)
	end
end

function MenuStormVfx:_snapshotLighting()
	local snap = {}
	if self._lightSnapshot ~= nil then
		return
	end
	pcall(function()
		snap.brightness = Lighting.Brightness
		snap.ambient = Lighting.Ambient
		snap.outdoorAmbient = Lighting.OutdoorAmbient
		snap.colorShiftTop = Lighting.ColorShift_Top
		snap.exposureCompensation = Lighting.ExposureCompensation
	end)
	local bloom = Lighting:FindFirstChildOfClass("BloomEffect")
	if bloom ~= nil then
		self._bloom = bloom
		self._bloomIntensity = (bloom :: any).Intensity
	end
	local cc = Lighting:FindFirstChildOfClass("ColorCorrectionEffect")
	if cc ~= nil then
		self._colorCorrection = cc
		self._ccSnapshot = {
			brightness = (cc :: any).Brightness,
			contrast = (cc :: any).Contrast,
			saturation = (cc :: any).Saturation,
			tintColor = (cc :: any).TintColor,
		}
	end
	self._lightSnapshot = snap
end

-- Restore every flash-driven property to the exact baseline snapshot (no drift).
function MenuStormVfx:_restoreLighting()
	local snap = self._lightSnapshot
	if snap ~= nil then
		pcall(function()
			if snap.brightness ~= nil then
				Lighting.Brightness = snap.brightness
			end
			if snap.ambient ~= nil then
				Lighting.Ambient = snap.ambient
			end
			if snap.outdoorAmbient ~= nil then
				Lighting.OutdoorAmbient = snap.outdoorAmbient
			end
			if snap.colorShiftTop ~= nil then
				Lighting.ColorShift_Top = snap.colorShiftTop
			end
			if snap.exposureCompensation ~= nil then
				Lighting.ExposureCompensation = snap.exposureCompensation
			end
		end)
	end
	local bloom = self._bloom
	if bloom ~= nil and bloom.Parent ~= nil and self._bloomIntensity ~= nil then
		pcall(function()
			(bloom :: any).Intensity = self._bloomIntensity
		end)
	end
	local cc = self._colorCorrection
	local ccSnap = self._ccSnapshot
	if cc ~= nil and cc.Parent ~= nil and ccSnap ~= nil then
		pcall(function()
			(cc :: any).Brightness = ccSnap.brightness;
			(cc :: any).Contrast = ccSnap.contrast;
			(cc :: any).Saturation = ccSnap.saturation;
			(cc :: any).TintColor = ccSnap.tintColor
		end)
	end
end

function MenuStormVfx:_applyFlash(env: number)
	local snap = self._lightSnapshot
	if snap == nil then
		return
	end
	local a = math.clamp(env, 0, 1)
	if a > 0.02 then
		pcall(function()
			Lighting.Brightness = (snap.brightness or 1.6) + a * 2.15
			Lighting.Ambient = (snap.ambient or Color3.fromRGB(30, 50, 65)):Lerp(FLASH_AMBIENT, math.clamp(a * 0.72, 0, 0.82))
			Lighting.OutdoorAmbient = (snap.outdoorAmbient or Color3.fromRGB(20, 38, 50)):Lerp(FLASH_OUTDOOR, math.clamp(a * 0.82, 0, 0.88))
			Lighting.ColorShift_Top = (snap.colorShiftTop or Color3.fromRGB(90, 130, 155)):Lerp(FLASH_SHIFT, math.clamp(a * 0.65, 0, 0.78))
			if snap.exposureCompensation ~= nil then
				Lighting.ExposureCompensation = snap.exposureCompensation + a * 0.45
			end
		end)
		local bloom = self._bloom
		if bloom ~= nil and bloom.Parent ~= nil and self._bloomIntensity ~= nil then
			pcall(function()
				(bloom :: any).Intensity = self._bloomIntensity + a * 1.25
			end)
		end
		local cc = self._colorCorrection
		local ccSnap = self._ccSnapshot
		if cc ~= nil and cc.Parent ~= nil and ccSnap ~= nil then
			pcall(function()
				(cc :: any).Brightness = ccSnap.brightness + a * 0.10;
				(cc :: any).Contrast = ccSnap.contrast + a * 0.06;
				(cc :: any).Saturation = ccSnap.saturation * (1 - 0.22 * a);
				(cc :: any).TintColor = ccSnap.tintColor:Lerp(FLASH_TINT, a * 0.35)
			end)
		end
		if not self._skyLit then
			self:_applySkyFaces(true)
		end
		self:_applyCloudFlash(a)
		self._flashActive = true
	elseif self._flashActive then
		self._flashActive = false
		self:_applySkyFaces(false)
		self:_restoreLighting()
		self:_applyCloudFlash(0)
	end
end

function MenuStormVfx:_playThunder(position: Vector3, intensity: number)
	local cam = self._camera or Workspace.CurrentCamera
	if cam == nil then
		return
	end
	local dist = (position - cam.CFrame.Position).Magnitude
	local category = if dist < 230 then "close" elseif dist < 390 then "mid" else "far"
	local assetId = self._thunderIds[category]
	if type(assetId) ~= "string" or assetId == "" then
		return
	end
	local epoch=self._playEpoch
	local delay = math.clamp(dist / THUNDER_SPEED_STUDS, 0.05, 1.35)
	local volume = (if category == "close" then 0.72 elseif category == "mid" then 0.56 else 0.42) * math.clamp(intensity or 1, 0.6, 1.3)
	local speed = if category == "close" then 1.0 elseif category == "mid" then 0.96 else 0.9

	if #self._players > 0 then
		local slotIndex = 1
		local oldest = math.huge
		for i = 1, #self._players do
			local busy = self._thunderBusy[i] or -math.huge
			if busy < oldest then
				oldest = busy
				slotIndex = i
			end
		end
		self._thunderBusy[slotIndex] = os.clock() + delay + 6.0
		local player = self._players[slotIndex]
		local function fire()
			if self._destroyed or not self._started or self._playEpoch~=epoch then
				return
			end
			pcall(function()
				player.Asset = assetId
				player.Volume = volume
				player.PlaybackSpeed = speed
				player:Stop()
				player.TimePosition = 0
				player:Play()
			end)
		end
		if delay > 0.03 then
			task.delay(delay, fire)
		else
			fire()
		end
		return
	end
	if #self._soundPool > 0 then
		local sound = self._soundPool[(math.floor(os.clock() * 10) % #self._soundPool) + 1]
		local function fire()
			if self._destroyed or not self._started or self._playEpoch~=epoch or sound == nil then
				return
			end
			pcall(function()
				sound.SoundId = assetId
				sound.Volume = volume
				sound.PlaybackSpeed = speed
				SoundService:PlayLocalSound(sound)
			end)
		end
		if delay > 0.03 then
			task.delay(delay, fire)
		else
			fire()
		end
	end
end

local function clampStep(prev: Vector3, cand: Vector3, maxStep: number): Vector3
	local delta = cand - prev
	local d = delta.Magnitude
	if d > maxStep and d > 1e-3 then
		return prev + delta * (maxStep / d)
	end
	return cand
end

local function setSegmentEnabled(seg: any, enabled: boolean): ()
	seg.core.Enabled = enabled
	seg.halo.Enabled = enabled
end

local function makeWidthProfile(
	count: number,
	baseWidth: number,
	rng: Random,
	endScale: number,
	minNode: number,
	maxNode: number,
	endMin: number,
	endMax: number,
	knotMin: number,
	knotMax: number
): { number }
	local widths = table.create(count)
	for i = 1, count do
		local f = (i - 1) / math.max(count - 1, 1)
		local taper = 1 - (1 - endScale) * f
		-- Occasional width bursts along the channel: an ionised core is thicker
		-- where the current peaks and pinches thin between kinks.
		local knot = if rng:NextNumber() < 0.30 then rng:NextNumber(math.min(1.22, knotMax * 0.78), knotMax) else rng:NextNumber(knotMin, math.min(1.12, knotMax))
		widths[i] = math.clamp(baseWidth * taper * knot, minNode, maxNode)
	end
	widths[1] = math.clamp(baseWidth * rng:NextNumber(0.95, 1.15), minNode, maxNode)
	widths[count] = math.clamp(baseWidth * endScale * rng:NextNumber(0.55, 0.85), endMin, endMax)
	return widths
end

local function applyChannelGeometry(
	channel: any,
	points: { Vector3 },
	widths: { number },
	origin: Vector3,
	enable: boolean
): ()
	for i = 1, #channel.attachments do
		local p = points[i]
		if p ~= nil then
			channel.attachments[i].Position = p - origin
		end
	end
	for i, seg in ipairs(channel.segments) do
		local w0 = widths[i] or widths[#widths]
		local w1 = widths[i + 1] or widths[#widths]
		seg.core.Width0 = w0
		seg.core.Width1 = w1
		seg.halo.Width0 = w0 * BOLT_HALO_SCALE
		seg.halo.Width1 = w1 * BOLT_HALO_SCALE
		setSegmentEnabled(seg, enable)
	end
end

local function buildBranchPoints(
	parentPos: Vector3,
	parentDir: Vector3,
	perp: Vector3,
	sideSign: number,
	spread: number,
	downBias: number,
	branchLen: number,
	pointCount: number,
	rng: Random,
	minY: number,
	amp: number
): { Vector3 }
	local bDir = (parentDir + perp * sideSign * spread + Vector3.new(0, -downBias, 0)).Unit
	local bEnd = parentPos + bDir * branchLen
	bEnd = Vector3.new(bEnd.X, math.max(bEnd.Y, minY), bEnd.Z)
	local bPerp = bDir:Cross(Vector3.new(0, 1, 0))
	if bPerp.Magnitude < 0.05 then
		bPerp = perp
	else
		bPerp = bPerp.Unit
	end
	local pts = table.create(pointCount)
	local segLen = branchLen / math.max(pointCount - 1, 1)
	local maxStep = segLen * 2.2 + amp * 0.45
	local drift = rng:NextNumber(-1, 1) * amp
	pts[1] = parentPos
	for i = 2, pointCount - 1 do
		local f = (i - 1) / (pointCount - 1)
		local base = parentPos:Lerp(bEnd, f)
		if rng:NextNumber() < 0.5 then
			drift = rng:NextNumber(-1, 1) * amp * rng:NextNumber(0.6, 1.2)
		end
		local taper = (1 - f) ^ 0.5 + 0.25
		local lateral = math.clamp((drift * 0.55 + rng:NextNumber(-1, 1) * amp) * taper, -amp * 2.0, amp * 2.0)
		local cand = base + bPerp * lateral + Vector3.new(0, rng:NextNumber(-amp * 0.5, amp * 0.5) * taper, 0)
		pts[i] = clampStep(pts[i - 1], cand, maxStep)
	end
	pts[pointCount] = bEnd
	return pts
end

function MenuStormVfx:_hideSlot(slot: any)
	if slot == nil then
		return
	end
	for _, seg in ipairs(slot.allSegments or {}) do
		setSegmentEnabled(seg, false)
	end
	slot.active = false
end

-- Drive per-segment transparencies from the pulse envelope: main halo peaks at
-- 0.90 (fades to 1.0), branch halo peaks at 0.95, cores stay near-white.
function MenuStormVfx:_applyBoltEnv(slot: any, env: number)
	if slot == nil then
		return
	end
	local a = math.clamp(env, 0, 1)
	local q = math.floor(a * 24 + 0.5)
	if slot.appliedEnv == q then
		return
	end
	slot.appliedEnv = q
	local mainCoreT = NumberSequence.new(1 - a * 0.96)
	local mainHaloT = NumberSequence.new(1 - a * 0.10)
	for _, seg in ipairs(slot.segments) do
		seg.core.Transparency = mainCoreT
		seg.halo.Transparency = mainHaloT
	end
	local branchCoreT = NumberSequence.new(1 - a * 0.93)
	local branchHaloT = NumberSequence.new(1 - a * 0.05)
	for _, channel in ipairs(slot.branches) do
		for _, seg in ipairs(channel.segments) do
			seg.core.Transparency = branchCoreT
			seg.halo.Transparency = branchHaloT
		end
	end
	if slot.level2 ~= nil then
		for _, seg in ipairs(slot.level2.segments) do
			seg.core.Transparency = branchCoreT
			seg.halo.Transparency = branchHaloT
		end
	end
end

function MenuStormVfx:_buildBoltGeometry(slot: any, camPos: Vector3, startPos: Vector3, endPos: Vector3, dir: Vector3, rng: Random)
	local perp = Vector3.new(-dir.Z, 0, dir.X)
	local along = dir
	local amp = rng:NextNumber(8, 15)
	local segLen = (endPos - startPos).Magnitude / (BOLT_POINT_COUNT - 1)
	local maxStep = segLen * 2.1 + amp * 0.5
	local points = table.create(BOLT_POINT_COUNT)
	local drift = rng:NextNumber(-1, 1) * amp * 0.4
	points[1] = startPos
	for i = 2, BOLT_POINT_COUNT - 1 do
		local f = (i - 1) / (BOLT_POINT_COUNT - 1)
		local base = startPos:Lerp(endPos, f)
		-- Irregular random-walk trunk with kink reversals, clamped max step.
		if rng:NextNumber() < 0.5 then
			drift = rng:NextNumber(-1, 1) * amp * rng:NextNumber(0.5, 1.2)
		end
		local taper = (1 - f) ^ 0.35 + 0.25
		local lateral = math.clamp((drift * 0.55 + rng:NextNumber(-1, 1) * amp * 0.75) * taper, -amp * 2.4, amp * 2.4)
		local alongOff = math.clamp(rng:NextNumber(-12, 12) * taper, -14, 14)
		local vertical = math.clamp(rng:NextNumber(-7, 7) * taper, -8, 8)
		local cand = base + perp * lateral + along * alongOff + Vector3.new(0, vertical, 0)
		points[i] = clampStep(points[i - 1], cand, maxStep)
	end
	points[BOLT_POINT_COUNT] = endPos

	-- Main core: ~0.9-1.8 studs (knots 0.45-1.7), tapering to ~0.25 at the bottom.
	local mainWidths = makeWidthProfile(
		BOLT_POINT_COUNT,
		rng:NextNumber(1.15, 1.55),
		rng,
		0.28,
		0.45,
		1.8,
		0.20,
		0.32,
		0.45,
		1.7
	)
	local origin = self._origin
	slot.anchor.CFrame = CFrame.new(origin)
	applyChannelGeometry(slot, points, mainWidths, origin, true)
	local activeSegments = {}
	for _, seg in ipairs(slot.segments) do
		activeSegments[#activeSegments + 1] = seg
	end

	-- 3 level-1 forks at irregular, asymmetric trunk nodes.
	local fracs = { 0.18, 0.44, 0.68 }
	local used: { [number]: boolean } = {}
	local branchInfo: { any } = {}
	for b = 1, BOLT_BRANCHES do
		local channel = slot.branches[b]
		if channel ~= nil then
			local frac = fracs[b] + rng:NextNumber(-0.06, 0.06)
			local startIdx = math.floor(BOLT_POINT_COUNT * frac) + rng:NextInteger(-1, 1)
			startIdx = math.clamp(startIdx, 2, BOLT_POINT_COUNT - 4)
			if used[startIdx] then
				startIdx = math.clamp(startIdx + rng:NextInteger(2, 3), 2, BOLT_POINT_COUNT - 4)
			end
			used[startIdx] = true
			local parentPos = points[startIdx]
			local parentDir = points[startIdx + 1] - parentPos
			if parentDir.Magnitude > 0.1 then
				parentDir = parentDir.Unit
			else
				parentDir = Vector3.new(0, -1, 0)
			end
			local sideSign = if rng:NextNumber() < 0.5 then -1 else 1
			local spread = rng:NextNumber(0.7, 1.45)
			local downBias = rng:NextNumber(0.10, 0.42)
			local branchLen = rng:NextNumber(55, 125) * (1 - 0.10 * (b - 1))
			local bPoints = buildBranchPoints(
				parentPos,
				parentDir,
				perp,
				sideSign,
				spread,
				downBias,
				branchLen,
				BOLT_BRANCH_POINT_COUNT,
				rng,
				camPos.Y + rng:NextNumber(6, 18),
				6.5
			)
			local baseW = math.clamp((mainWidths[startIdx] or 1.2) * rng:NextNumber(0.36, 0.56), 0.35, 0.8)
			local bWidths = makeWidthProfile(BOLT_BRANCH_POINT_COUNT, baseW, rng, 0.14, 0.08, 0.8, 0.08, 0.10, 0.55, 1.05)
			applyChannelGeometry(channel, bPoints, bWidths, origin, true)
			for _, seg in ipairs(channel.segments) do
				activeSegments[#activeSegments + 1] = seg
			end
			branchInfo[b] = { points = bPoints, widths = bWidths, length = branchLen }
		end
	end

	-- ONE optional short level-2 terminal fork off a node on branch 1.
	local l2Channel = slot.level2
	if l2Channel ~= nil then
		local parent = branchInfo[1]
		if parent ~= nil and rng:NextNumber() < 0.70 then
			local forkIdx = rng:NextInteger(3, BOLT_BRANCH_POINT_COUNT - 2)
			local pPos = parent.points[forkIdx]
			local pDir = parent.points[forkIdx + 1] - pPos
			if pDir.Magnitude > 0.05 then
				pDir = pDir.Unit
			else
				pDir = Vector3.new(0, -1, 0)
			end
			local sideSign = if rng:NextNumber() < 0.5 then -1 else 1
			local l2Len = parent.length * rng:NextNumber(0.25, 0.45)
			local l2Points = buildBranchPoints(
				pPos,
				pDir,
				perp,
				sideSign,
				rng:NextNumber(0.8, 1.5),
				rng:NextNumber(0.15, 0.5),
				l2Len,
				BOLT_LEVEL2_POINT_COUNT,
				rng,
				camPos.Y + rng:NextNumber(6, 16),
				3.5
			)
			local baseW = math.clamp((parent.widths[forkIdx] or 0.4) * rng:NextNumber(0.42, 0.58), 0.16, 0.42)
			local l2Widths = makeWidthProfile(BOLT_LEVEL2_POINT_COUNT, baseW, rng, 0.14, 0.08, 0.42, 0.05, 0.08, 0.55, 1.05)
			applyChannelGeometry(l2Channel, l2Points, l2Widths, origin, true)
			for _, seg in ipairs(l2Channel.segments) do
				activeSegments[#activeSegments + 1] = seg
			end
		else
			for _, seg in ipairs(l2Channel.segments) do
				setSegmentEnabled(seg, false)
			end
		end
	end
	slot.allSegments = activeSegments
end

-- Shared pulse/flash/audio logic. When visible == false this is a cloud-only
-- flash: the sky/Lighting envelope runs but no Beam slot is shown.
function MenuStormVfx:_beginEvent(visible: boolean)
	local cam = self._camera or Workspace.CurrentCamera
	if cam == nil then
		return
	end
	local camCF = cam.CFrame
	local camPos = camCF.Position
	local look = camCF.LookVector
	local flatFwd = Vector3.new(look.X, 0, look.Z)
	if flatFwd.Magnitude < 0.05 then
		flatFwd = Vector3.new(0, 0, 1)
	else
		flatFwd = flatFwd.Unit
	end
	local rng = self._rng
	local side = if rng:NextNumber() < 0.5 then -1 else 1
	local yaw = side * rng:NextNumber(0.18, 0.38)
	local dir = CFrame.Angles(0, yaw, 0):VectorToWorldSpace(flatFwd)
	local distStart = rng:NextNumber(230, 340)
	local distEnd = distStart - rng:NextNumber(12, 45)
	local startPos = camPos + dir * distStart + Vector3.new(0, rng:NextNumber(36, 72), 0)
	local endPos = camPos + dir * distEnd + Vector3.new(0, rng:NextNumber(3, 20), 0)
	local midPoint = startPos:Lerp(endPos, 0.55)

	local slot = nil
	if visible then
		local slotIndex = self._nextSlot
		self._nextSlot = (self._nextSlot % BOLT_SLOTS) + 1
		slot = self._boltSlots[slotIndex]
		if slot == nil then
			return
		end
		if self._activeBolt ~= nil and self._activeBolt.slot ~= nil then
			self:_hideSlot(self._activeBolt.slot)
		end
		self:_buildBoltGeometry(slot, camPos, startPos, endPos, dir, rng)
		slot.active = true
	end

	-- Short pulse train: primary 0.05-0.08 s, second 0.03-0.05 s, third
	-- 0.025-0.04 s (rare); gaps 0.04-0.10 s; total <= 0.40 s.
	local pulseCount = if self._reducedMotion then 1 elseif rng:NextNumber() < 0.68 then 2 else 3
	local pulses = {}
	local cursor = 0
	for i = 1, pulseCount do
		local energy = if i == 1 then 1.0 elseif i == 2 then 0.76 else 0.52
		local len
		if i == 1 then
			len = rng:NextNumber(0.05, 0.08)
		elseif i == 2 then
			len = rng:NextNumber(0.03, 0.05)
		else
			len = rng:NextNumber(0.025, 0.04)
		end
		table.insert(pulses, { start = cursor, len = len, energy = energy })
		cursor += len
		if i < pulseCount then
			cursor += rng:NextNumber(0.04, 0.10)
		end
	end
	local totalDuration = math.min(cursor + 0.015, 0.40)
	self._activeBolt = {
		slot = slot,
		visible = visible,
		start = self._time,
		pulses = pulses,
		total = totalDuration,
		intensity = if visible then rng:NextNumber(0.88, 1.0) else rng:NextNumber(0.72, 0.92),
	}
	self._boltCount += 1
	self:_debug("MenuStormBoltCount", self._boltCount)
	self._pendingClusters = if (not self._reducedMotion) and rng:NextNumber() < 0.42 then 1 else 0

	self:_playThunder(midPoint, self._activeBolt.intensity)
end

function MenuStormVfx:_fireBolt()
	self:_beginEvent(true)
end

function MenuStormVfx:_fireCloudFlash()
	self:_beginEvent(false)
end

function MenuStormVfx:_updateBolt(dt: number)
	local bolt = self._activeBolt
	if bolt == nil then
		self:_applyFlash(0)
		return
	end
	local rel = self._time - bolt.start
	if Workspace:GetAttribute("MenuStormDebugHold") == true then
		local slot = bolt.slot
		if slot ~= nil then
			for _, seg in ipairs(slot.allSegments or {}) do
				setSegmentEnabled(seg, true)
			end
			self:_applyBoltEnv(slot, 1)
		end
		self:_applyFlash(math.clamp(bolt.intensity, 0, 1))
		return
	end
	if rel >= bolt.total then
		self:_hideSlot(bolt.slot)
		self._activeBolt = nil
		self:_applyFlash(0)
		return
	end
	local env = 0
	for i, pulse in ipairs(bolt.pulses) do
		if rel >= pulse.start and rel <= pulse.start + pulse.len then
			local k = (rel - pulse.start) / pulse.len
			local decay = math.pow(1 - k, 0.6)
			local flicker = 0.76 + 0.24 * math.abs(math.sin(rel * 59 + i * 1.7))
			env = math.clamp(pulse.energy * decay * flicker * bolt.intensity, 0, 1)
			break
		end
	end
	local slot = bolt.slot
	if slot ~= nil then
		if env > 0.01 then
			for _, seg in ipairs(slot.allSegments or {}) do
				setSegmentEnabled(seg, true)
			end
			self:_applyBoltEnv(slot, env)
		else
			self:_hideSlot(slot)
		end
	end
	self:_applyFlash(env)
end

function MenuStormVfx:_updateRain(dt: number, cam: Camera)
	local camCF = cam.CFrame
	local forward = camCF.LookVector
	local flat = Vector3.new(forward.X, 0, forward.Z)
	if flat.Magnitude < 0.05 then
		flat = Vector3.new(0, 0, 1)
	else
		flat = flat.Unit
	end
	local camPos = camCF.Position
	for _, rig in ipairs(self._rainRigs) do
		local center = camPos + flat * rig.forward + Vector3.new(0, rig.yOffset - 8, 0)
		rig.part.CFrame = CFrame.lookAt(center, center + FALL_DIRECTION)
	end
end

function MenuStormVfx:_step(dt: number)
	if self._destroyed or not self._started then
		return
	end
	local step = math.clamp(dt, 0, 0.1)
	self._time += step
	local cam = self._camera
	if cam == nil or cam.Parent == nil then
		cam = Workspace.CurrentCamera
		self._camera = cam
	end
	if cam == nil then
		return
	end
	self:_updateRain(step, cam)
	self:_updateCloudCards(step, cam)
	self:_updateBolt(step)
	local debugBolt = Workspace:GetAttribute("MenuStormDebugBolt")
	if debugBolt ~= nil and debugBolt ~= self._lastDebugBolt then
		self._lastDebugBolt = debugBolt
		self._forceNextBolt = true
		if self._activeBolt == nil then
			self._nextBoltAt = self._time
		end
	end
	if self._activeBolt == nil and Workspace:GetAttribute("MenuStormDebugHold") == true then
		self._forceNextBolt = true
	end
	if self._activeBolt == nil and self._time >= self._nextBoltAt then
		local visible = self._forceNextBolt or self._rng:NextNumber() < VISIBLE_BOLT_CHANCE
		if visible then
			self._forceNextBolt = false
			self:_fireBolt()
		else
			self:_fireCloudFlash()
		end
		local baseGap = if self._reducedMotion then self._rng:NextNumber(7.0, 11.0) else self._rng:NextNumber(3.0, 7.2)
		self._nextBoltAt = self._time + baseGap
		if self._pendingClusters > 0 then
			self._pendingClusters -= 1
			self._nextBoltAt = self._time + self._rng:NextNumber(0.8, 1.9)
		end
	end
end

function MenuStormVfx:start()
	if self._destroyed or self._started then
		return self
	end
	self._started = true
	self._time = 0
	self._nextBoltAt = self._rng:NextNumber(1.2, 2.8)
	self:_snapshotLighting()
	self:_ensureSky()
	local epoch=self._playEpoch
	task.spawn(function()self:_buildCloudCards(epoch)end)
	if self._flashActive then
		self._flashActive = false
		self:_applySkyFaces(false)
	end
	local factor = math.clamp(self._intensity, 0.3, 1.5) * (if self._reducedMotion then 0.55 else 1.0)
	for _, rig in ipairs(self._rainRigs) do
		local baseRate = tonumber(rig.emitter:GetAttribute("BaseRate")) or 100
		rig.emitter.Rate = baseRate * factor
		rig.emitter.Enabled = true
	end
	if self._connection == nil then
		self._connection = RunService.Heartbeat:Connect(function(dt)
			self:_step(dt)
		end)
	end
	self:_debug("MenuStormVfx", true)
	self:_debug("MenuStormVfxMode", if #self._players > 0 then "modern" else "legacy")
	return self
end

function MenuStormVfx:stop()
	if not self._started then
		return self
	end
	self._started = false
	self._playEpoch+=1
	self._pendingClusters=0
	table.clear(self._thunderBusy)
	if self._connection ~= nil then
		self._connection:Disconnect()
		self._connection = nil
	end
	if self._activeBolt ~= nil then
		self:_hideSlot(self._activeBolt.slot)
		self._activeBolt = nil
	end
	for _, rig in ipairs(self._rainRigs) do
		rig.emitter.Enabled = false
		rig.emitter:Clear()
	end
	for _, player in ipairs(self._players) do
		pcall(function()
			player:Stop()
		end)
	end
	for _, sound in ipairs(self._soundPool) do
		pcall(function()
			sound:Stop()
		end)
	end
	self:_destroyCloudCards()
	-- Restore sky + Lighting to the exact menu baseline snapshot.
	if self._skyRef ~= nil then
		if self._skyOwned then
			pcall(function()
				self._skyRef:Destroy()
			end)
		elseif self._skySnapshot ~= nil then
			for prop, value in pairs(self._skySnapshot) do
				pcall(function()
					(self._skyRef :: any)[prop] = value
				end)
			end
		end
	end
	self._skyRef = nil
	self._skyOwned = false
	self._skySnapshot = nil
	self._skyLit = false
	self._flashActive = false
	if self._lightSnapshot ~= nil then
		self:_restoreLighting()
		self._lightSnapshot = nil
		self._bloom = nil
		self._bloomIntensity = nil
		self._colorCorrection = nil
		self._ccSnapshot = nil
	end
	self._forceNextBolt = false
	self:_debug("MenuStormVfx", false)
	return self
end

function MenuStormVfx:setReducedMotion(reduced: boolean)
	self._reducedMotion = reduced == true
	if not self._started then
		return self
	end
	local factor = math.clamp(self._intensity, 0.3, 1.5) * (if self._reducedMotion then 0.55 else 1.0)
	for _, rig in ipairs(self._rainRigs) do
		local baseRate = tonumber(rig.emitter:GetAttribute("BaseRate")) or 100
		rig.emitter.Rate = baseRate * factor
	end
	return self
end

function MenuStormVfx:setIntensity(intensity: number)
	self._intensity = math.clamp(intensity or 1, 0.2, 1.5)
	return self:setReducedMotion(self._reducedMotion)
end

function MenuStormVfx:destroy()
	if self._destroyed then
		return
	end
	self:stop()
	self._destroyed = true
	if self._folder ~= nil then
		pcall(function()
			self._folder:Destroy()
		end)
		self._folder = nil
	end
	if self._rigFolder ~= nil then
		pcall(function()
			self._rigFolder:Destroy()
		end)
		self._rigFolder = nil
	end
	table.clear(self._boltSlots)
	table.clear(self._rainRigs)
	self._cloudDeck = nil
	table.clear(self._players)
	table.clear(self._soundPool)
end

return MenuStormVfx
