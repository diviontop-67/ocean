--!nonstrict
--[[
	WaterClient — LocalScript (StarterPlayerScripts) for the calm pool surface.

	WHAT IT DOES
	  * Drives the four Texture layers on Workspace.WaterSystem.WaterSurface
	    (BaseTexture, ShimmerTexture, CausticsATexture, CausticsBTexture) from
	    WaterConfig: tiling, colours, transparencies, slow drift + wobble +
	    subtle pulsing. Offsets are wrapped modulo the tile so the textures
	    never read as a conveyor belt and float precision never degrades.
	  * Reads live attributes on WaterSurface every time they change
	    (WaterBaseColor, CausticBrightness, CausticTransparency,
	    ReflectionThickness, AnimationSpeed, AnimationDirectionU/V,
	    GlowIntensity). Missing or wrong-typed attributes fall back to config.
	  * Builds a SurfaceGui "RippleGui" on the top face with a pool of
	    MaxRings (8) ImageLabels (no per-ripple Instance churn). Spawns rings
	    on character water entry, periodically while swimming near the surface
	    and as gentle deterministic ambient ripples. Each ring also adds a
	    WaveField ripple event so physics/height respond.
	  * Custom swimming against WaveField.Height: enter swim when the root is
	    > EnterDepth below the surface, exit when < ExitDepth or when pressing
	    Space / jump near the surface. Humanoid WalkSpeed/JumpPower go to 0
	    while swimming and are restored on exit. Camera-relative WASD (plus
	    mobile thumbstick via Humanoid.MoveDirection), Space/Ctrl vertical,
	    buoyancy toward RestDepth.
	  * Underwater look: camera-child ColorCorrectionEffect (bright blue-teal)
	    and a camera-following anchored invisible Part with a bubble
	    ParticleEmitter (optional texture / 4x4 flipbook).
	  * Optionally starts StormWeather from ReplicatedStorage.OceanShared
	    .OceanWeather (pcall-wrapped; never breaks water if absent).
	  * Writes Workspace.PoolDebug attributes for verification.

	CONTRACT
	  Workspace.WaterSystem.WaterSurface : BasePart (axis-aligned, top face =
	  mean water level) with Texture children named BaseTexture,
	  ShimmerTexture, CausticsATexture, CausticsBTexture (Face = Top).
	  Modules WaterConfig + WaveField live in ReplicatedStorage.OceanShared
	  (or ReplicatedStorage.Water / direct ReplicatedStorage).
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")

-- ---------------------------------------------------------------------------
-- Module resolution (WaterConfig + WaveField)
-- ---------------------------------------------------------------------------

local sharedFolder = ReplicatedStorage:FindFirstChild("OceanShared")
if sharedFolder == nil and ReplicatedStorage:FindFirstChild("WaterConfig") == nil then
	local ok, child = pcall(function()
		return ReplicatedStorage:WaitForChild("OceanShared", 20)
	end)
	if ok then
		sharedFolder = child
	end
end

local function requireShared(name)
	if sharedFolder ~= nil then
		local module = sharedFolder:FindFirstChild(name)
		if module == nil then
			local ok, child = pcall(function()
				return sharedFolder:WaitForChild(name, 10)
			end)
			if ok then
				module = child
			end
		end
		if module ~= nil and module:IsA("ModuleScript") then
			return require(module)
		end
	end
	for _, folderName in ipairs({ "WaterShared", "Water" }) do
		local folder = ReplicatedStorage:FindFirstChild(folderName)
		if folder ~= nil then
			local module = folder:FindFirstChild(name)
			if module ~= nil and module:IsA("ModuleScript") then
				return require(module)
			end
		end
	end
	local direct = ReplicatedStorage:FindFirstChild(name)
	if direct ~= nil and direct:IsA("ModuleScript") then
		return require(direct)
	end
	return nil
end

local okConfig, WaterConfig = pcall(requireShared, "WaterConfig")
if not okConfig or type(WaterConfig) ~= "table" then
	warn("[WaterClient] WaterConfig module not found: " .. tostring(WaterConfig))
	return
end

local okField, WaveField = pcall(requireShared, "WaveField")
if not okField or type(WaveField) ~= "table" or type(WaveField.Height) ~= "function" then
	warn("[WaterClient] WaveField module not found: " .. tostring(WaveField))
	return
end

local names = WaterConfig.Names
local attrNames = WaterConfig.AttributeNames
local limits = WaterConfig.Limits
local tiling = WaterConfig.Tiling
local animCfg = WaterConfig.Animation
local rippleCfg = WaterConfig.Ripple
local swimCfg = WaterConfig.Swimming
local underCfg = WaterConfig.Underwater

-- ---------------------------------------------------------------------------
-- Water rig lookup
-- ---------------------------------------------------------------------------

local waterSystem = Workspace:WaitForChild(names.WaterSystem, 60)
if waterSystem == nil then
	warn("[WaterClient] Workspace." .. names.WaterSystem .. " not found")
	return
end
local surface = waterSystem:WaitForChild(names.Surface, 60)
if surface == nil then
	warn("[WaterClient] " .. names.WaterSystem .. "." .. names.Surface .. " not found")
	return
end
if not surface:IsA("BasePart") then
	warn("[WaterClient] " .. names.Surface .. " is not a BasePart")
	return
end

local function waitTexture(childName)
	local inst = surface:FindFirstChild(childName)
	if inst == nil then
		local ok, child = pcall(function()
			return surface:WaitForChild(childName, 10)
		end)
		if ok then
			inst = child
		end
	end
	if inst ~= nil and inst:IsA("Texture") then
		return inst
	end
	if inst ~= nil then
		warn("[WaterClient] " .. childName .. " exists but is not a Texture")
	end
	return nil
end

local textures = {
	Base = waitTexture(names.BaseTexture),
	Shimmer = waitTexture(names.ShimmerTexture),
	CausticsA = waitTexture(names.CausticsATexture),
	CausticsB = waitTexture(names.CausticsBTexture),
}

local layerZ = WaterConfig.Surface.ZIndex
local function configureTexture(tex, label, assetId, zIndex, initialTile)
	if tex == nil then
		warn("[WaterClient] missing texture layer: " .. label)
		return
	end
	pcall(function()
		tex.Face = WaterConfig.Surface.Face
	end)
	tex.ZIndex = zIndex
	if type(assetId) == "string" and assetId ~= "" then
		tex.Texture = assetId
	end
	local tile = math.max(tiling.MinStudsPerTile, initialTile)
	tex.StudsPerTileU = tile
	tex.StudsPerTileV = tile
	tex.OffsetStudsU = 0
	tex.OffsetStudsV = 0
end

configureTexture(textures.Base, names.BaseTexture, WaterConfig.BaseTextureId, layerZ.Base, tiling.Base)
configureTexture(textures.Shimmer, names.ShimmerTexture, WaterConfig.ShimmerTextureId, layerZ.Shimmer, tiling.Shimmer)
configureTexture(textures.CausticsA, names.CausticsATexture, WaterConfig.CausticsATextureId, layerZ.CausticsA, tiling.CausticsA)
configureTexture(textures.CausticsB, names.CausticsBTexture, WaterConfig.CausticsBTextureId, layerZ.CausticsB, tiling.CausticsB)

-- ---------------------------------------------------------------------------
-- Geometry helpers (axis-aligned surface; bounds table reused, no allocation)
-- ---------------------------------------------------------------------------

local bounds = {
	minX = 0,
	maxX = 300,
	minZ = 0,
	maxZ = 300,
	topY = 0,
	sizeX = 300,
	sizeZ = 300,
}

local function refreshBounds()
	local pos = surface.Position
	local size = surface.Size
	bounds.minX = pos.X - size.X * 0.5
	bounds.maxX = pos.X + size.X * 0.5
	bounds.minZ = pos.Z - size.Z * 0.5
	bounds.maxZ = pos.Z + size.Z * 0.5
	bounds.topY = pos.Y + size.Y * 0.5 + WaterConfig.Surface.Lift
	bounds.sizeX = size.X
	bounds.sizeZ = size.Z
end
refreshBounds()

local function worldToGuiUV(x, z)
	local u = (x - bounds.minX) / math.max(bounds.sizeX, 1e-3)
	local v = (z - bounds.minZ) / math.max(bounds.sizeZ, 1e-3)
	return math.clamp(u, 0, 1), math.clamp(v, 0, 1)
end

local function clampToSurface(x, z, marginStuds)
	local margin = math.min(marginStuds, bounds.sizeX * 0.25, bounds.sizeZ * 0.25)
	local cx = math.clamp(x, bounds.minX + margin, bounds.maxX - margin)
	local cz = math.clamp(z, bounds.minZ + margin, bounds.maxZ - margin)
	return cx, cz
end

-- ---------------------------------------------------------------------------
-- Live attributes (validated, clamped, defaults from WaterConfig)
-- ---------------------------------------------------------------------------

local live = {
	baseColor = WaterConfig.BaseColorTint,
	causticBrightness = WaterConfig.CausticBrightness,
	causticTransparency = WaterConfig.CausticTransparency,
	reflectionThickness = WaterConfig.ReflectionThickness,
	animationSpeed = WaterConfig.AnimationSpeed,
	directionOverride = nil, -- Vector2? when both AnimationDirectionU/V set
	glowIntensity = WaterConfig.GlowIntensity,
}

local connections = {}

local function clampNumber(value, minValue, maxValue)
	if type(value) ~= "number" or value ~= value then
		return nil
	end
	if value < minValue then
		return minValue
	elseif value > maxValue then
		return maxValue
	end
	return value
end

local function numberAttr(name, minValue, maxValue, default)
	return clampNumber(surface:GetAttribute(name), minValue, maxValue) or default
end

local function refreshBaseColor()
	local value = surface:GetAttribute(attrNames.WaterBaseColor)
	if typeof(value) == "Color3" then
		live.baseColor = value
	else
		live.baseColor = WaterConfig.BaseColorTint
	end
end

local function refreshDirectionOverride()
	local uVal = surface:GetAttribute(attrNames.AnimationDirectionU)
	local vVal = surface:GetAttribute(attrNames.AnimationDirectionV)
	if type(uVal) == "number" and uVal == uVal and type(vVal) == "number" and vVal == vVal then
		local mag = math.sqrt(uVal * uVal + vVal * vVal)
		if mag > 1e-4 then
			live.directionOverride = Vector2.new(uVal / mag, vVal / mag)
			return
		end
	end
	live.directionOverride = nil
end

local function refreshAttribute(name)
	if name == attrNames.WaterBaseColor then
		refreshBaseColor()
	elseif name == attrNames.CausticBrightness then
		live.causticBrightness =
			numberAttr(name, limits.CausticBrightnessMin, limits.CausticBrightnessMax, WaterConfig.CausticBrightness)
	elseif name == attrNames.CausticTransparency then
		live.causticTransparency =
			numberAttr(name, limits.CausticTransparencyMin, limits.CausticTransparencyMax, WaterConfig.CausticTransparency)
	elseif name == attrNames.ReflectionThickness then
		live.reflectionThickness =
			numberAttr(name, limits.ReflectionThicknessMin, limits.ReflectionThicknessMax, WaterConfig.ReflectionThickness)
	elseif name == attrNames.AnimationSpeed then
		live.animationSpeed =
			numberAttr(name, limits.AnimationSpeedMin, limits.AnimationSpeedMax, WaterConfig.AnimationSpeed)
	elseif name == attrNames.AnimationDirectionU or name == attrNames.AnimationDirectionV then
		refreshDirectionOverride()
	elseif name == attrNames.GlowIntensity then
		live.glowIntensity = numberAttr(name, limits.GlowIntensityMin, limits.GlowIntensityMax, WaterConfig.GlowIntensity)
	end
end

refreshBaseColor()
refreshAttribute(attrNames.CausticBrightness)
refreshAttribute(attrNames.CausticTransparency)
refreshAttribute(attrNames.ReflectionThickness)
refreshAttribute(attrNames.AnimationSpeed)
refreshDirectionOverride()
refreshAttribute(attrNames.GlowIntensity)

for _, attrName in pairs(attrNames) do
	local watchedName = attrName
	connections[#connections + 1] = surface:GetAttributeChangedSignal(watchedName):Connect(function()
		refreshAttribute(watchedName)
	end)
end

-- ---------------------------------------------------------------------------
-- Texture layer animation
-- ---------------------------------------------------------------------------

local function normalize2(v)
	local mag = math.sqrt(v.X * v.X + v.Y * v.Y)
	if mag > 1e-6 then
		return Vector2.new(v.X / mag, v.Y / mag)
	end
	return Vector2.new(0, 0)
end

local causticsADir = normalize2(animCfg.CausticsA.Direction)
local causticsBDir = normalize2(animCfg.CausticsB.Direction)
local shimmerDir = normalize2(animCfg.Shimmer.Direction)

local shimmerColor = Color3.new(
	math.clamp(WaterConfig.ShimmerColorTint.R * WaterConfig.ShimmerBrightness, 0, 1),
	math.clamp(WaterConfig.ShimmerColorTint.G * WaterConfig.ShimmerBrightness, 0, 1),
	math.clamp(WaterConfig.ShimmerColorTint.B * WaterConfig.ShimmerBrightness, 0, 1)
)
local baseBrightness = WaterConfig.BaseBrightness
local causticsAColor = WaterConfig.CausticsAColor
local causticsBColor = WaterConfig.CausticsBColor
local causticPulseCfg = animCfg.CausticPulse
local glowPulseCfg = animCfg.GlowPulse
local minTile = tiling.MinStudsPerTile

local causticOffsetU = 0
local causticOffsetV = 0

-- Drift + subtle sinusoidal wobble, wrapped modulo tile so offsets stay small
-- (seamless textures make the wrap invisible and keep float precision high).
local function computeOffset(t, layer, baseDir, tile)
	local dir = live.directionOverride or baseDir
	local speed = layer.Speed * live.animationSpeed
	local wobble = layer.Wobble
	local u = dir.X * speed * t + wobble.Amplitude * math.sin(t * wobble.SpeedU + wobble.PhaseU)
	local v = dir.Y * speed * t + wobble.Amplitude * math.cos(t * wobble.SpeedV + wobble.PhaseV)
	u = u % tile
	if u < 0 then
		u += tile
	end
	v = v % tile
	if v < 0 then
		v += tile
	end
	return u, v
end

local function updateTextures(t)
	-- Base (opaque)
	local baseTex = textures.Base
	if baseTex ~= nil then
		local tile = math.max(minTile, tiling.Base)
		local c = live.baseColor
		baseTex.StudsPerTileU = tile
		baseTex.StudsPerTileV = tile
		baseTex.OffsetStudsU = 0
		baseTex.OffsetStudsV = 0
		baseTex.Transparency = math.clamp(WaterConfig.BaseTransparency, 0, 1)
		baseTex.Color3 = Color3.new(
			math.clamp(c.R * baseBrightness, 0, 1),
			math.clamp(c.G * baseBrightness, 0, 1),
			math.clamp(c.B * baseBrightness, 0, 1)
		)
	end

	-- Shimmer (soft glow pools)
	local shimmerTex = textures.Shimmer
	if shimmerTex ~= nil then
		local tile = math.max(minTile, tiling.Shimmer)
		local u, v = computeOffset(t, animCfg.Shimmer, shimmerDir, tile)
		local glowPulse = 1 + glowPulseCfg.Amplitude * math.sin(t * glowPulseCfg.Speed + glowPulseCfg.Phase)
		local glowScale = math.clamp(live.glowIntensity * glowPulse, 0, 1)
		local opacity = (1 - WaterConfig.ShimmerTransparency) * glowScale
		shimmerTex.StudsPerTileU = tile
		shimmerTex.StudsPerTileV = tile
		shimmerTex.OffsetStudsU = u
		shimmerTex.OffsetStudsV = v
		shimmerTex.Transparency = math.clamp(1 - opacity, 0, 1)
		shimmerTex.Color3 = shimmerColor
	end

	-- Caustics share the live brightness/transparency/reflection controls.
	local reflection = live.reflectionThickness
	local tileA = math.max(minTile, tiling.CausticsA * reflection)
	local tileB = math.max(minTile, tiling.CausticsB * reflection)
	local uA, vA = computeOffset(t, animCfg.CausticsA, causticsADir, tileA)
	local uB, vB = computeOffset(t, animCfg.CausticsB, causticsBDir, tileB)
	causticOffsetU = uA
	causticOffsetV = vA

	local causticBase = live.causticBrightness * (1 - live.causticTransparency)
	local pulseA = 1 + causticPulseCfg.Amplitude * math.sin(t * causticPulseCfg.Speed + causticPulseCfg.PhaseA)
	local pulseB = 1 + causticPulseCfg.Amplitude * math.sin(t * causticPulseCfg.Speed + causticPulseCfg.PhaseB)
	local opacityA = math.clamp(
		causticBase * WaterConfig.CausticsABrightness * pulseA * (1 - WaterConfig.CausticsAExtraTransparency),
		0,
		1
	)
	local opacityB = math.clamp(
		causticBase * WaterConfig.CausticsBBrightness * pulseB * (1 - WaterConfig.CausticsBExtraTransparency),
		0,
		1
	)

	local causticsATex = textures.CausticsA
	if causticsATex ~= nil then
		causticsATex.StudsPerTileU = tileA
		causticsATex.StudsPerTileV = tileA
		causticsATex.OffsetStudsU = uA
		causticsATex.OffsetStudsV = vA
		causticsATex.Transparency = 1 - opacityA
		causticsATex.Color3 = causticsAColor
	end
	local causticsBTex = textures.CausticsB
	if causticsBTex ~= nil then
		causticsBTex.StudsPerTileU = tileB
		causticsBTex.StudsPerTileV = tileB
		causticsBTex.OffsetStudsU = uB
		causticsBTex.OffsetStudsV = vB
		causticsBTex.Transparency = 1 - opacityB
		causticsBTex.Color3 = causticsBColor
	end
end

-- ---------------------------------------------------------------------------
-- Ripple SurfaceGui + pooled ImageLabels
-- ---------------------------------------------------------------------------

local ringPool = {}
local activeRippleCount = 0

local function buildRippleGui()
	local existing = surface:FindFirstChild(names.RippleGui)
	if existing ~= nil then
		existing:Destroy()
	end
	local gui = Instance.new("SurfaceGui")
	gui.Name = names.RippleGui
	gui.Face = WaterConfig.Surface.Face
	gui.SizingMode = Enum.SurfaceGuiSizingMode.FixedSize
	gui.CanvasSize = Vector2.new(rippleCfg.CanvasSize, rippleCfg.CanvasSize)
	gui.LightInfluence = 0
	gui.Brightness = 1
	gui.ClipsDescendants = true
	gui.ZOffset = rippleCfg.ZOffset
	gui.AlwaysOnTop = false
	gui.Parent = surface

	local textureId = WaterConfig.RippleTextureId
	if type(textureId) ~= "string" or textureId == "" then
		warn("[WaterClient] RippleTextureId is empty — ripple rings will be invisible")
		textureId = ""
	end

	local maxRings = math.max(0, math.floor(rippleCfg.MaxRings))
	for i = 1, maxRings do
		local label = Instance.new("ImageLabel")
		label.Name = names.RippleLabelPrefix .. tostring(i)
		label.BackgroundTransparency = 1
		label.BorderSizePixel = 0
		label.AnchorPoint = Vector2.new(0.5, 0.5)
		label.Position = UDim2.fromScale(0.5, 0.5)
		label.Size = UDim2.fromScale(0.04, 0.04)
		label.Image = textureId
		label.ImageColor3 = rippleCfg.RingColor
		label.ImageTransparency = 1
		label.ScaleType = Enum.ScaleType.Fit
		label.Visible = false
		label.ZIndex = 2
		pcall(function()
			label.ResampleMode = Enum.ResamplerMode.Default
		end)
		label.Parent = gui
		ringPool[i] = {
			active = false,
			label = label,
			startTime = 0,
			duration = rippleCfg.RingLifetime,
			startSize = 0.02,
			endSize = 0.1,
			startTransparency = rippleCfg.RingStartTransparency,
		}
	end
	return gui
end

buildRippleGui()

local function spawnRingVisual(x, z, now, lifetime, startStuds, endStuds, startTransparency)
	if #ringPool == 0 then
		return
	end
	local ring = nil
	local oldestAge = -math.huge
	for i = 1, #ringPool do
		local candidate = ringPool[i]
		if not candidate.active then
			ring = candidate
			break
		end
		local age = now - candidate.startTime
		if age > oldestAge then
			oldestAge = age
			ring = candidate
		end
	end
	if ring == nil then
		return
	end

	local u, v = worldToGuiUV(x, z)
	local extent = math.max(math.min(bounds.sizeX, bounds.sizeZ), 1)
	local startSize = startStuds / extent
	local endSize = endStuds / extent
	ring.active = true
	ring.startTime = now
	ring.duration = math.max(lifetime, 0.05)
	ring.startSize = startSize
	ring.endSize = endSize
	ring.startTransparency = math.clamp(startTransparency, 0, 1)

	local label = ring.label
	label.Position = UDim2.fromScale(u, v)
	label.Size = UDim2.fromScale(startSize, startSize)
	label.ImageTransparency = ring.startTransparency
	label.Visible = true
end

local function updateRings(now)
	local count = 0
	for i = 1, #ringPool do
		local ring = ringPool[i]
		if ring.active then
			local p = (now - ring.startTime) / ring.duration
			if p >= 1 then
				ring.active = false
				ring.label.Visible = false
				ring.label.ImageTransparency = 1
			else
				if p < 0 then
					p = 0
				end
				count += 1
				local ease = 1 - (1 - p) * (1 - p)
				local size = ring.startSize + (ring.endSize - ring.startSize) * ease
				local fade = 1 - (1 - p) * (1 - ring.startTransparency)
				ring.label.Size = UDim2.fromScale(size, size)
				ring.label.ImageTransparency = math.clamp(fade, 0, 1)
			end
		end
	end
	activeRippleCount = count
end

-- Deterministic ambient ripple placement (same on every client for a cycle).
local function hash01(a, b)
	local v = ((a % 100003) * 73856093 + (b % 100003) * 19349663 + 83492791) % 1000003
	return v / 1000003
end

local function ambientPosition(cycle)
	local margin = math.clamp(rippleCfg.AmbientMargin, 0, 0.45)
	local span = 1 - margin * 2
	local u = margin + span * hash01(cycle, 17)
	local v = margin + span * hash01(cycle, 53)
	return bounds.minX + u * bounds.sizeX, bounds.minZ + v * bounds.sizeZ
end

local lastAmbientCycle = nil

-- ---------------------------------------------------------------------------
-- Ripple spawning (visual ring + WaveField event)
-- ---------------------------------------------------------------------------

local lastEnterRingTime = -math.huge

local function spawnWaterRipple(x, z, kind, now)
	local cx, cz = clampToSurface(x, z, 0.75)
	local amp, speed, wavelength, damping, startTransparency, sizeScale
	if kind == "enter" then
		amp = rippleCfg.EnterAmplitude
		speed = rippleCfg.EnterSpeed
		wavelength = rippleCfg.EnterWavelength
		damping = rippleCfg.EnterDamping
		startTransparency = rippleCfg.RingStartTransparency
		sizeScale = 1.0
		lastEnterRingTime = now
	elseif kind == "ambient" then
		amp = rippleCfg.AmbientAmplitude
		speed = rippleCfg.AmbientSpeed
		wavelength = rippleCfg.AmbientWavelength
		damping = rippleCfg.AmbientDamping
		startTransparency = math.clamp(rippleCfg.RingStartTransparency + rippleCfg.RingAmbientTransparencyOffset, 0, 1)
		sizeScale = 0.65
	else
		amp = rippleCfg.SwimAmplitude
		speed = rippleCfg.SwimSpeed
		wavelength = rippleCfg.SwimWavelength
		damping = rippleCfg.SwimDamping
		startTransparency = math.clamp(rippleCfg.RingStartTransparency + 0.18, 0, 1)
		sizeScale = 0.55
	end

	spawnRingVisual(
		cx,
		cz,
		now,
		rippleCfg.RingLifetime,
		rippleCfg.RingStartSizeStuds * sizeScale,
		rippleCfg.RingEndSizeStuds * sizeScale,
		startTransparency
	)
	WaveField.AddRippleEvent({
		x = cx,
		z = cz,
		t0 = now,
		amp = amp,
		speed = speed,
		wavelength = wavelength,
		damping = damping,
	}, now)
end

local function updateAmbientRipples(now)
	if not rippleCfg.AmbientEnabled or rippleCfg.AmbientInterval <= 0 then
		return
	end
	local cycle = math.floor(now / rippleCfg.AmbientInterval)
	if lastAmbientCycle == nil then
		lastAmbientCycle = cycle
		return
	end
	if cycle == lastAmbientCycle then
		return
	end
	lastAmbientCycle = cycle
	local x, z = ambientPosition(cycle)
	spawnWaterRipple(x, z, "ambient", now)
end

-- ---------------------------------------------------------------------------
-- Character state + custom swimming
-- ---------------------------------------------------------------------------

local player = Players.LocalPlayer
local character = nil
local root = nil
local humanoid = nil
local swimming = false
local savedWalkSpeed = nil
local savedJumpPower = nil
local savedJumpHeight = nil
local swimDesired = Vector3.zero
local jumpRequestUntil = -math.huge
local nextSwimRing = 0
local prevRelY = nil

local function restoreHumanoid()
	if humanoid ~= nil then
		pcall(function()
			if savedWalkSpeed ~= nil then
				humanoid.WalkSpeed = savedWalkSpeed
			end
			if savedJumpPower ~= nil then
				humanoid.JumpPower = savedJumpPower
			end
			if savedJumpHeight ~= nil then
				humanoid.JumpHeight = savedJumpHeight
			end
			humanoid:SetStateEnabled(Enum.HumanoidStateType.Jumping, true)
		end)
	end
	savedWalkSpeed, savedJumpPower, savedJumpHeight = nil, nil, nil
end

local function enterSwim()
	if swimming or humanoid == nil or root == nil then
		return
	end
	if humanoid.Health <= 0 then
		return
	end
	swimming = true
	savedWalkSpeed = humanoid.WalkSpeed
	savedJumpPower = humanoid.JumpPower
	savedJumpHeight = humanoid.JumpHeight
	humanoid.WalkSpeed = 0
	humanoid.JumpPower = 0
	humanoid.JumpHeight = 0
	pcall(function()
		humanoid:SetStateEnabled(Enum.HumanoidStateType.Jumping, false)
		humanoid:SetStateEnabled(Enum.HumanoidStateType.Swimming, false)
	end)
	local v = root.AssemblyLinearVelocity
	swimDesired = Vector3.new(
		math.clamp(v.X, -swimCfg.Speed, swimCfg.Speed),
		math.clamp(v.Y, -6.0, 4.0),
		math.clamp(v.Z, -swimCfg.Speed, swimCfg.Speed)
	)
end

local function exitSwim(impulse)
	if not swimming then
		return
	end
	swimming = false
	restoreHumanoid()
	if impulse and root ~= nil and root.Parent ~= nil then
		local v = root.AssemblyLinearVelocity
		root.AssemblyLinearVelocity =
			Vector3.new(swimDesired.X, math.max(v.Y, swimCfg.ExitImpulse), swimDesired.Z)
	end
	swimDesired = Vector3.zero
end

local function applySwimVelocity(now, dt, depth, upHeld)
	-- Camera-relative horizontal basis (flattened).
	local cam = Workspace.CurrentCamera
	local forward = Vector3.new(0, 0, -1)
	local right = Vector3.new(1, 0, 0)
	if cam ~= nil then
		local look = cam.CFrame.LookVector
		local flatX, flatZ = look.X, look.Z
		local mag = math.sqrt(flatX * flatX + flatZ * flatZ)
		if mag > 1e-4 then
			forward = Vector3.new(flatX / mag, 0, flatZ / mag)
		end
		right = Vector3.new(-forward.Z, 0, forward.X)
	end

	local moveX, moveZ = 0, 0
	if UserInputService:IsKeyDown(Enum.KeyCode.W) or UserInputService:IsKeyDown(Enum.KeyCode.Up) then
		moveZ += 1
	end
	if UserInputService:IsKeyDown(Enum.KeyCode.S) or UserInputService:IsKeyDown(Enum.KeyCode.Down) then
		moveZ -= 1
	end
	if UserInputService:IsKeyDown(Enum.KeyCode.D) or UserInputService:IsKeyDown(Enum.KeyCode.Right) then
		moveX += 1
	end
	if UserInputService:IsKeyDown(Enum.KeyCode.A) or UserInputService:IsKeyDown(Enum.KeyCode.Left) then
		moveX -= 1
	end

	local horizontalInput = right * moveX + forward * moveZ
	if horizontalInput.Magnitude <= swimCfg.MoveDeadzone then
		-- Mobile thumbstick / gamepad: Humanoid.MoveDirection is world-space
		-- and already camera-relative.
		local md = humanoid.MoveDirection
		if md.Magnitude > swimCfg.MoveDeadzone then
			horizontalInput = Vector3.new(md.X, 0, md.Z)
			if horizontalInput.Magnitude > 1 then
				horizontalInput = horizontalInput.Unit
			end
		end
	end
	if horizontalInput.Magnitude > 1 then
		horizontalInput = horizontalInput.Unit
	end
	local targetX = horizontalInput.X * swimCfg.Speed
	local targetZ = horizontalInput.Z * swimCfg.Speed

	local downHeld = UserInputService:IsKeyDown(Enum.KeyCode.LeftControl) or UserInputService:IsKeyDown(Enum.KeyCode.C)
	local targetY
	if upHeld then
		targetY = swimCfg.VerticalSpeed
	elseif downHeld then
		targetY = -swimCfg.VerticalSpeed
	else
		targetY = math.clamp(
			(depth - swimCfg.RestDepth) * swimCfg.BuoyancyStiffness,
			-swimCfg.MaxSinkSpeed,
			swimCfg.MaxRiseSpeed
		)
	end

	local alphaH = 1 - math.exp(-swimCfg.HorizontalResponse * dt)
	local alphaV = 1 - math.exp(-swimCfg.VerticalResponse * dt)
	swimDesired = Vector3.new(
		swimDesired.X + (targetX - swimDesired.X) * alphaH,
		swimDesired.Y + (targetY - swimDesired.Y) * alphaV,
		swimDesired.Z + (targetZ - swimDesired.Z) * alphaH
	)

	-- Heartbeat runs after the physics step; add back the gravity that the
	-- next step will apply so buoyancy settles at RestDepth instead of sinking.
	local gravityStep = Workspace.Gravity * dt
	root.AssemblyLinearVelocity = Vector3.new(swimDesired.X, swimDesired.Y + gravityStep, swimDesired.Z)
	root.AssemblyAngularVelocity = Vector3.new(0, root.AssemblyAngularVelocity.Y * 0.5, 0)
end

local function updateSwim(now, rawDt)
	local dt = math.clamp(rawDt, 0, swimCfg.MaxDeltaTime)
	if character == nil or character.Parent == nil then
		return
	end
	if root == nil or root.Parent == nil then
		root = character:FindFirstChild("HumanoidRootPart")
	end
	if humanoid == nil or humanoid.Parent == nil then
		humanoid = character:FindFirstChildOfClass("Humanoid")
	end
	if root == nil or humanoid == nil then
		return
	end
	if humanoid.Health <= 0 then
		if swimming then
			exitSwim(false)
		end
		return
	end

	refreshBounds()
	local pos = root.Position
	local margin = swimCfg.MaxSurfaceMargin
	local inside = pos.X >= bounds.minX - margin
		and pos.X <= bounds.maxX + margin
		and pos.Z >= bounds.minZ - margin
		and pos.Z <= bounds.maxZ + margin

	local depth = -math.huge
	local relY = nil
	if inside then
		local surfaceY = bounds.topY + WaveField.Height(pos.X, pos.Z, now)
		depth = surfaceY - pos.Y
		relY = pos.Y - surfaceY
		-- Root crossing downward through the surface -> entry ripple.
		if prevRelY ~= nil and prevRelY >= 0 and relY < 0 then
			spawnWaterRipple(pos.X, pos.Z, "enter", now)
		end
	end
	prevRelY = relY

	if not swimCfg.Enabled then
		if swimming then
			exitSwim(false)
		end
		return
	end

	if humanoid.Sit or humanoid.PlatformStand then
		if swimming then
			exitSwim(false)
		end
		return
	end

	if not swimming then
		if inside and depth > swimCfg.EnterDepth then
			enterSwim()
			if swimming then
				nextSwimRing = now + rippleCfg.SwimInterval
				if now - lastEnterRingTime > 0.35 then
					spawnWaterRipple(pos.X, pos.Z, "enter", now)
				end
			end
		end
		return
	end

	-- Currently swimming.
	if (not inside) or depth < swimCfg.ExitDepth then
		exitSwim(false)
		return
	end

	local jumpDown = UserInputService:IsKeyDown(Enum.KeyCode.Space)
	local jumpRequested = now <= jumpRequestUntil
	local upHeld = jumpDown or jumpRequested
	if upHeld and depth < swimCfg.SurfaceEscapeDepth then
		-- Pressing Space / jump this close to the surface hops out.
		exitSwim(true)
		return
	end

	applySwimVelocity(now, dt, depth, upHeld)

	if now >= nextSwimRing then
		nextSwimRing = now + rippleCfg.SwimInterval
		if depth < rippleCfg.SwimRingMaxDepth then
			spawnWaterRipple(pos.X, pos.Z, "swim", now)
		end
	end
end

local function resetCharacterState()
	if swimming then
		exitSwim(false)
	end
	root = nil
	humanoid = nil
	swimming = false
	savedWalkSpeed, savedJumpPower, savedJumpHeight = nil, nil, nil
	swimDesired = Vector3.zero
	prevRelY = nil
end

local function onCharacterAdded(char)
	resetCharacterState()
	character = char
end

if player.Character ~= nil then
	onCharacterAdded(player.Character)
end

connections[#connections + 1] = player.CharacterAdded:Connect(onCharacterAdded)
connections[#connections + 1] = player.CharacterRemoving:Connect(function(char)
	if char == character then
		resetCharacterState()
		character = nil
	end
end)
connections[#connections + 1] = UserInputService.JumpRequest:Connect(function()
	jumpRequestUntil = Workspace:GetServerTimeNow() + swimCfg.JumpRequestHoldTime
end)

-- ---------------------------------------------------------------------------
-- Underwater look: camera tint + camera-following bubble emitter
-- ---------------------------------------------------------------------------

local underwater = false
local tintEffect = nil
local bubbleRig = nil
local bubbleEmitter = nil

local function ensureTintEffect(cam)
	if cam == nil then
		return nil
	end
	local existing = cam:FindFirstChild(names.UnderwaterTint)
	if existing ~= nil and existing:IsA("ColorCorrectionEffect") then
		tintEffect = existing
		return existing
	end
	if existing ~= nil then
		existing:Destroy()
	end
	local cc = Instance.new("ColorCorrectionEffect")
	cc.Name = names.UnderwaterTint
	cc.Brightness = underCfg.Brightness
	cc.Contrast = underCfg.Contrast
	cc.Saturation = underCfg.Saturation
	cc.TintColor = underCfg.TintColor
	cc.Enabled = underwater
	cc.Parent = cam
	tintEffect = cc
	return cc
end

local function buildBubbleRig()
	local existingRig = Workspace:FindFirstChild(names.BubbleRig)
	if existingRig ~= nil then
		existingRig:Destroy()
	end
	local rig = Instance.new("Part")
	rig.Name = names.BubbleRig
	rig.Anchored = true
	rig.CanCollide = false
	rig.CanQuery = false
	rig.CanTouch = false
	rig.CastShadow = false
	rig.Massless = true
	rig.Transparency = 1
	rig.Size = underCfg.RigSize
	rig.CFrame = CFrame.new(underCfg.RigParkPosition)
	rig.Parent = Workspace

	local attachment = Instance.new("Attachment")
	attachment.Name = "BubbleAttachment"
	attachment.Parent = rig

	local emitter = Instance.new("ParticleEmitter")
	emitter.Name = "UnderwaterBubbles"
	emitter.Enabled = false
	emitter.Rate = 0
	emitter.Lifetime = NumberRange.new(underCfg.BubbleLifetimeMin, underCfg.BubbleLifetimeMax)
	emitter.Speed = NumberRange.new(underCfg.BubbleSpeedMin, underCfg.BubbleSpeedMax)
	emitter.SpreadAngle = underCfg.BubbleSpreadAngle
	emitter.Acceleration = Vector3.new(0, underCfg.BubbleRiseAcceleration, 0)
	emitter.Drag = underCfg.BubbleDrag
	emitter.Rotation = NumberRange.new(-30, 30)
	emitter.RotSpeed = NumberRange.new(underCfg.BubbleRotSpeedMin, underCfg.BubbleRotSpeedMax)

	local sizeKeypoints = {}
	for i = 1, #underCfg.BubbleSize do
		local kp = underCfg.BubbleSize[i]
		sizeKeypoints[#sizeKeypoints + 1] = NumberSequenceKeypoint.new(kp.t, kp.size)
	end
	emitter.Size = NumberSequence.new(sizeKeypoints)
	emitter.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, underCfg.BubbleTransparencyStart),
		NumberSequenceKeypoint.new(0.55, underCfg.BubbleTransparencyMid),
		NumberSequenceKeypoint.new(1, underCfg.BubbleTransparencyEnd),
	})
	emitter.Color = ColorSequence.new({
		ColorSequenceKeypoint.new(0, underCfg.BubbleColorStart),
		ColorSequenceKeypoint.new(0.5, underCfg.BubbleColorMid),
		ColorSequenceKeypoint.new(1, underCfg.BubbleColorEnd),
	})
	emitter.LightEmission = underCfg.BubbleLightEmission
	emitter.LightInfluence = 0
	emitter.Shape = Enum.ParticleEmitterShape.Box
	emitter.ShapeStyle = Enum.ParticleEmitterShapeStyle.Volume
	emitter.ShapeInOut = Enum.ParticleEmitterShapeInOut.Outward
	emitter.Orientation = Enum.ParticleOrientation.FacingCamera
	emitter.ZOffset = 0.1

	local bubbleId = WaterConfig.BubbleSpriteId
	if type(bubbleId) == "string" and bubbleId ~= "" then
		emitter.Texture = bubbleId
		if WaterConfig.BubbleSpriteGrid4x4 then
			pcall(function()
				emitter.FlipbookLayout = Enum.ParticleFlipbookLayout.Grid4x4
				emitter.FlipbookMode = Enum.ParticleFlipbookMode.Loop
				emitter.FlipbookFramerate =
					NumberRange.new(underCfg.BubbleFlipbookFramerateMin, underCfg.BubbleFlipbookFramerateMax)
				emitter.FlipbookStartRandom = true
			end)
		end
	end
	emitter.Parent = attachment

	bubbleRig = rig
	bubbleEmitter = emitter
end

buildBubbleRig()

local function updateUnderwater(now, cam)
	if cam == nil then
		return
	end
	local camPos = cam.CFrame.Position
	refreshBounds()
	local camSurfaceY = bounds.topY + WaveField.Height(camPos.X, camPos.Z, now)
	local isUnder = camPos.Y < camSurfaceY - underCfg.SurfaceOffset

	if isUnder ~= underwater then
		underwater = isUnder
		if tintEffect ~= nil and tintEffect.Parent ~= nil then
			tintEffect.Enabled = isUnder
		end
		if bubbleEmitter ~= nil then
			bubbleEmitter.Enabled = isUnder
			bubbleEmitter.Rate = if isUnder then underCfg.BubbleRate else 0
		end
	end

	if tintEffect == nil or tintEffect.Parent ~= cam then
		ensureTintEffect(cam)
		if tintEffect ~= nil then
			tintEffect.Enabled = underwater
		end
	end

	if bubbleRig ~= nil and bubbleRig.Parent ~= nil then
		if underwater then
			local look = cam.CFrame.LookVector
			bubbleRig.CFrame = CFrame.new(camPos + look * underCfg.RigForwardOffset)
			if bubbleEmitter ~= nil then
				local wobble = underCfg.BubbleWobbleAcceleration
				local speed = underCfg.BubbleWobbleSpeed
				bubbleEmitter.Acceleration = Vector3.new(
					math.sin(now * speed) * wobble,
					underCfg.BubbleRiseAcceleration,
					math.cos(now * speed * 0.73) * wobble
				)
			end
		else
			bubbleRig.CFrame = CFrame.new(underCfg.RigParkPosition)
		end
	end
end

-- ---------------------------------------------------------------------------
-- Optional StormWeather startup (pcall; missing module never breaks water)
-- ---------------------------------------------------------------------------

local _stormController = nil

local function startStormWeather()
	local stormCfg = WaterConfig.StormIntegration
	if type(stormCfg) ~= "table" or not stormCfg.Enabled then
		return
	end
	local ok, err = pcall(function()
		local folder = sharedFolder
		if folder == nil then
			folder = ReplicatedStorage:FindFirstChild(names.SharedFolder)
		end
		if folder == nil then
			local okWait, child = pcall(function()
				return ReplicatedStorage:WaitForChild(names.SharedFolder, stormCfg.WaitSeconds or 10)
			end)
			if okWait then
				folder = child
			end
		end
		if folder == nil then
			return
		end
		local module = folder:FindFirstChild(names.StormModule)
		if module == nil then
			local okWait, child = pcall(function()
				return folder:WaitForChild(names.StormModule, stormCfg.WaitSeconds or 10)
			end)
			if okWait then
				module = child
			end
		end
		if module == nil or not module:IsA("ModuleScript") then
			return
		end

		-- Do not duplicate a storm created by another starter.
		for _, child in ipairs(Workspace:GetChildren()) do
			if string.sub(child.Name, 1, 13) == "StormWeather_" then
				return
			end
		end

		local StormWeather = require(module)
		if type(StormWeather) ~= "table" or type(StormWeather.new) ~= "function" then
			return
		end
		local textures = {}
		for key, value in pairs(WaterConfig.StormTextures) do
			if type(value) == "string" and value ~= "" then
				textures[key] = value
			end
		end
		local controller = StormWeather.new(Workspace, {
			preset = stormCfg.Preset,
			seed = stormCfg.Seed,
			transitionTime = stormCfg.TransitionTime,
			autoUpdate = stormCfg.AutoUpdate,
			seaLevel = stormCfg.SeaLevel,
			quality = stormCfg.Quality,
			textures = textures,
		})
		if controller == nil then
			return
		end
		local okStart, result = pcall(function()
			return controller:start()
		end)
		if okStart and result ~= false then
			_stormController = controller
		else
			warn("[WaterClient] StormWeather start failed: " .. tostring(result))
		end
	end)
	if not ok then
		warn("[WaterClient] StormWeather skipped: " .. tostring(err))
	end
end

-- ---------------------------------------------------------------------------
-- Debug folder (Workspace.PoolDebug)
-- ---------------------------------------------------------------------------

local debugFolder = nil
local debugElapsed = 0
local frameTimeMs = 0

local function ensureDebugFolder()
	if not WaterConfig.Debug.Enabled then
		return nil
	end
	if debugFolder ~= nil and debugFolder.Parent ~= nil then
		return debugFolder
	end
	local existing = Workspace:FindFirstChild(names.DebugFolder)
	if existing ~= nil and existing:IsA("Folder") then
		debugFolder = existing
	else
		if existing ~= nil then
			existing:Destroy()
		end
		local folder = Instance.new("Folder")
		folder.Name = names.DebugFolder
		folder.Parent = Workspace
		debugFolder = folder
	end
	return debugFolder
end

local function updateDebug(now, dt, cam)
	debugElapsed += dt
	local interval = WaterConfig.Debug.UpdateInterval
	if debugElapsed < interval then
		return
	end
	debugElapsed = 0
	local folder = ensureDebugFolder()
	if folder == nil then
		return
	end
	local probeX, probeZ
	if root ~= nil and root.Parent ~= nil then
		local p = root.Position
		probeX, probeZ = p.X, p.Z
	elseif cam ~= nil then
		local p = cam.CFrame.Position
		probeX, probeZ = p.X, p.Z
	else
		probeX, probeZ = surface.Position.X, surface.Position.Z
	end
	refreshBounds()
	local surfaceHeight = bounds.topY + WaveField.Height(probeX, probeZ, now)
	folder:SetAttribute("CausticOffsetU", causticOffsetU)
	folder:SetAttribute("CausticOffsetV", causticOffsetV)
	folder:SetAttribute("FrameTime", math.floor(frameTimeMs * 100) / 100)
	folder:SetAttribute("Swimming", swimming)
	folder:SetAttribute("Underwater", underwater)
	folder:SetAttribute("SurfaceHeight", surfaceHeight)
	folder:SetAttribute("RippleCount", activeRippleCount)
end

-- ---------------------------------------------------------------------------
-- Main loops
-- ---------------------------------------------------------------------------

local epoch = Workspace:GetServerTimeNow()
local initialFolder = ensureDebugFolder()
if initialFolder ~= nil then
	initialFolder:SetAttribute("CausticOffsetU", 0)
	initialFolder:SetAttribute("CausticOffsetV", 0)
	initialFolder:SetAttribute("FrameTime", 0)
	initialFolder:SetAttribute("Swimming", false)
	initialFolder:SetAttribute("Underwater", false)
	initialFolder:SetAttribute("SurfaceHeight", bounds.topY)
	initialFolder:SetAttribute("RippleCount", 0)
end

connections[#connections + 1] = RunService.Heartbeat:Connect(function(dt)
	local now = Workspace:GetServerTimeNow()
	updateSwim(now, dt)
	if WaveField.GetRippleEventCount() > 0 then
		WaveField.PruneRippleEvents(now)
	end
end)

connections[#connections + 1] = RunService.RenderStepped:Connect(function(dt)
	local now = Workspace:GetServerTimeNow()
	local t = now - epoch
	frameTimeMs = dt * 1000

	refreshBounds()
	updateTextures(t)

	local cam = Workspace.CurrentCamera
	updateUnderwater(now, cam)
	updateAmbientRipples(now)
	updateRings(now)
	updateDebug(now, dt, cam)
end)

task.spawn(startStormWeather)

print(
	string.format(
		"[WaterClient] Calm pool ready: layers=%d/%d/%d/%d ripples=%d waveComponents=%d seed=%d",
		if textures.Base ~= nil then 1 else 0,
		if textures.Shimmer ~= nil then 1 else 0,
		if textures.CausticsA ~= nil then 1 else 0,
		if textures.CausticsB ~= nil then 1 else 0,
		#ringPool,
		WaveField.GetComponents and #WaveField.GetComponents() or 0,
		WaveField.GetSeed and WaveField.GetSeed() or 0
	)
)
