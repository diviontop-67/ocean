--!nonstrict
--[[
StormOceanClient - runtime for the intense stylized storm ocean.

- Dynamic 3-band EditableMesh ocean (StormOceanRenderer) using the filtered
  stormy Gerstner wave set for BOTH visuals and swimming.
- StormWeather (grey realistic storm sky, rain, lightning, tuned lighting).
- Custom swimming relative to the analytic wave height, bright blue-teal
  underwater tint, camera-following point light + small detailed bubbles.
- PoolDebug attributes for QA (SurfaceHeight, Swimming, Underwater, Fps,
  UpdateMs, Vertices, Triangles, SamplerOk).
]]

local Players = game:GetService("Players")
local CollectionService = game:GetService("CollectionService")
local ReplicatedFirst = game:GetService("ReplicatedFirst")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")

local player = Players.LocalPlayer

local sharedFolder = ReplicatedStorage:WaitForChild("OceanShared", 15)
assert(sharedFolder ~= nil, "OceanShared folder missing in ReplicatedStorage")
local OceanWaves = require(sharedFolder:WaitForChild("OceanWaves"))
local StormOceanConfig = require(sharedFolder:WaitForChild("StormOceanConfig"))
local StormWaveSet = require(sharedFolder:WaitForChild("StormWaveSet"))
local WaterSurfaceSampler = require(sharedFolder:WaitForChild("WaterSurfaceSampler"))
local WaveMath = require(sharedFolder:WaitForChild("WaveMath"))
local StormOceanRenderer = require(sharedFolder:WaitForChild("StormOceanRenderer"))
local BubbleVfx = require(sharedFolder:WaitForChild("BubbleVfx"))
local StormWeather = require(sharedFolder:WaitForChild("StormWeather"))

local isMobile = UserInputService.TouchEnabled and not UserInputService.KeyboardEnabled
local function resolveQualityTier(): string
	local override = Workspace:GetAttribute("StormQualityTier")
	if override == "low" or override == "medium" or override == "high" then
		return override
	end
	return if isMobile then "medium" else "high"
end
local quality = resolveQualityTier()

local V4_ASSETS = {
	detail = "rbxassetid://103460126307086",
	normal = "rbxassetid://118584742704503",
	roughness = "rbxassetid://99490818682928",
	foamLace = "rbxassetid://134499178161727",
}

-- Storm asset IDs (uploaded generated textures).
local STORM_TEXTURES = {
	rain = "rbxassetid://122506808618437",
	rainFar = "rbxassetid://109422782597443",
	splash = "rbxassetid://108004950191464",
	rainCurtain = "rbxassetid://112563208831085",
	rainCurtainWide = "rbxassetid://109414703704387", -- RainCurtain (far rain + wall rain sources)
	-- V2 dark storm skybox (opaque, seamless; readable dark blue-grey, no bright gaps).
	-- (StormWeather uses StormSkyConfig.SkyFaces for the six skybox faces.)
	skySide = "rbxassetid://120849034874469", -- horizon-darkened V2 side face
	skyUp = "rbxassetid://127344491363175",
	skyDown = "rbxassetid://119101972174739",
	lightningCore = "rbxassetid://140500783287783",
	lightningGlow = "rbxassetid://110529699924620",
}

-- Dark abyss underlay: masks LOD-boundary hairlines and hides the old bright
-- pool seabed so storm water stays dark at depth and between LOD rings.
local oceanUnderlay = nil
do
	local oldUnderlay = Workspace:FindFirstChild("OceanUnderlay")
	if oldUnderlay ~= nil then
		oldUnderlay:Destroy()
	end
	local floorY = StormOceanConfig.OceanFloorY or -150
	local underlay = Instance.new("Part")
	underlay.Name = "OceanUnderlay"
	underlay.Anchored = true
	underlay.CanCollide = false
	underlay.CanQuery = false
	underlay.CanTouch = false
	underlay.CastShadow = false
	underlay.Size = Vector3.new(20000, 2, 20000)
	underlay.CFrame = CFrame.new(0, floorY, 0)
	underlay.Material = Enum.Material.SmoothPlastic
	underlay.Color = Color3.fromRGB(4, 12, 20)
	underlay.TopSurface = Enum.SurfaceType.Smooth
	underlay.BottomSurface = Enum.SurfaceType.Smooth
	underlay.Parent = Workspace
	oceanUnderlay = underlay
	local floorSet = Workspace:FindFirstChild("OceanFloorSet")
	if floorSet ~= nil then
		for _, d in ipairs(floorSet:GetDescendants()) do
			if d:IsA("BasePart") then
				d.Transparency = 1
			end
		end
	end
end

local poolDebug = Workspace:FindFirstChild("PoolDebug")
if poolDebug == nil then
	poolDebug = Instance.new("Folder")
	poolDebug.Name = "PoolDebug"
	poolDebug.Parent = Workspace
end

-- ===========================================================================
-- Renderer
-- ===========================================================================
local overlayTemplate = ReplicatedStorage:FindFirstChild(StormOceanConfig.CausticOverlay.TemplateName)

local renderer = StormOceanRenderer.new(OceanWaves, StormOceanConfig, {
	mobile = isMobile,
	overlayAppearanceTemplate = overlayTemplate,
	foamBoost = 1.0,
	stormWaveSet = StormWaveSet,
})
renderer:start()

local waveSet = renderer:getWaveSet()
assert(waveSet ~= nil, "StormOceanClient: renderer wave set unavailable")

-- Ocean renderer folder + abyss underlay live under
-- Workspace.WorldRevealVisuals.ExteriorOceanVisual so WorldRevealClient can
-- hide the exterior ocean before the waterfall reveal.
local exteriorOceanFolder = renderer:getVisualFolder()
if oceanUnderlay ~= nil and exteriorOceanFolder ~= nil then
	oceanUnderlay.Parent = exteriorOceanFolder
end

-- ===========================================================================
-- Client WaterSurfaceSampler (cave still pool <-> storm ocean transition)
-- ===========================================================================
local GATE_FALLBACK_REGION = StormOceanConfig.OceanRegion or {}
local GATE_FALLBACK_POSITION = GATE_FALLBACK_REGION.GatePosition or Vector3.new(-420, 0, 270)
local GATE_FALLBACK_LOOK = GATE_FALLBACK_REGION.GateLook or Vector3.new(0, 0, -1)
local GATE_TRANSITION_LENGTH = GATE_FALLBACK_REGION.TransitionLength or 20
local GATE_CAVE_WATER_Y = GATE_FALLBACK_REGION.CaveWaterY or 0
local samplerGateFromPart = false

local function findGatePart()
	local ok, part = pcall(function()
		local intro = Workspace:FindFirstChild("IntroSequence")
		if intro == nil then return nil end
		local wf = intro:FindFirstChild("WaterfallSystem")
		if wf == nil then return nil end
		return wf:FindFirstChild("WaterfallGatePlane")
	end)
	if ok and part ~= nil and part:IsA("BasePart") then
		return part
	end
	return nil
end

local function configureWaterSampler()
	local ws = renderer:getWaveSet() or waveSet
	if ws == nil then
		return false
	end
	local gatePart = findGatePart()
	local options = {
		waveSet = ws,
		caveWaterY = GATE_CAVE_WATER_Y,
		transitionLength = GATE_TRANSITION_LENGTH,
		meanWaterLevel = 0,
		currentVelocity = WaterSurfaceSampler.getCurrentVelocity(),
	}
	if gatePart ~= nil then
		options.gateCFrame = gatePart.CFrame
		samplerGateFromPart = true
	else
		options.gatePosition = GATE_FALLBACK_POSITION
		options.gateLook = GATE_FALLBACK_LOOK
		samplerGateFromPart = false
	end
	WaterSurfaceSampler.configure(options)
	return true
end

configureWaterSampler()

-- Poll for the WaterfallGatePlane part (streamed in after the renderer starts)
-- and re-configure with its exact CFrame; fall back to contract constants.
task.spawn(function()
	local deadline = os.clock() + 30
	while os.clock() < deadline do
		local gatePart = findGatePart()
		if gatePart ~= nil then
			if not samplerGateFromPart then
				configureWaterSampler()
			end
			break
		end
		task.wait(0.25)
	end
end)

-- When the TEMPEST TIDE loading/title experience is installed (ReplicatedFirst
-- "Menu" folder + Boot script), gameplay rendering, weather and audio wait for
-- the HandoffSignals.VoyageStarted signal.  The ocean mesh is built but paused
-- so its textures can warm up while the menu owns the camera/lighting.
local menuGate = ReplicatedFirst:FindFirstChild("Menu") ~= nil or ReplicatedFirst:FindFirstChild("MenuBoot") ~= nil
local gameplayActive = not menuGate
if menuGate then
	renderer.Paused = true
	Workspace:SetAttribute("StormMenuActive", true)
end

-- ===========================================================================
-- Storm weather + lighting tune (started on voyage when menu is present)
-- ===========================================================================
local WEATHER_FOR_PRESET = { calm = "calm", normal = "overcast", stormy = "storm" }
local storm = nil
local function startStormWeather()
	if storm ~= nil then
		return
	end
	local stormOk, stormErr = pcall(function()
		storm = StormWeather.new(Workspace, {
			preset = WEATHER_FOR_PRESET[renderer:getPreset()] or "storm",
			seed = 314159,
			transitionTime = 2.6,
			autoUpdate = true,
			seaLevel = 0,
			quality = resolveQualityTier(),
			cloudsEnabled = false, -- skybox-only clouds: no painted cloud card deck
			textures = STORM_TEXTURES,
			onOceanHint = function(hint)
				if renderer ~= nil and hint ~= nil then
					local fb = tonumber(hint.foamBoost)
					if fb ~= nil then
						renderer.FoamBoost = math.clamp(fb, 0.45, 1.2)
					end
				end
			end,
		})
		storm:start()
	end)
	if not stormOk then
		warn("[StormOceanClient] StormWeather failed: " .. tostring(stormErr))
		storm = nil
	end
end
if gameplayActive then
	startStormWeather()
end

-- Forward-declared client scene handles shared by the preset relay and render loop.
local heroVfx = nil
local foamVfx = nil
local stormFoley = nil
local shoreVfx = nil
local underwater = false

-- ===========================================================================
-- Weather director (single source of truth for Atmosphere fog, native Clouds,
-- GlobalWind, stage/sea-state handoff, visibility profile). Client role applies
-- the replicated state locally; falls back to a local deterministic state
-- machine when no server director is running. Only starts once gameplay owns
-- the camera/lighting (preserves the title menu's SkyFacesTitle sky gate).
-- ===========================================================================
local weatherDirector = nil
local PRESET_TO_STAGE = { calm = "Lull", normal = "StormBuilding", stormy = "FullStorm" }
local function startWeatherDirector()
	if weatherDirector ~= nil then
		return
	end
	local okMod, DirectorMod = pcall(function()
		return require(sharedFolder:WaitForChild("StormWeatherDirector", 10))
	end)
	if not okMod or type(DirectorMod) ~= "table" or type(DirectorMod.new) ~= "function" then
		warn("[StormOceanClient] StormWeatherDirector unavailable: " .. tostring(DirectorMod))
		return
	end
	local okNew, director = pcall(function()
		return DirectorMod.new(Workspace, {
			role = "client",
			stormWeather = storm,
			startStage = "FullStorm",
			autoEvents = true,
			menuGate = true,
			seed = 20261222,
		})
	end)
	if not okNew or director == nil then
		warn("[StormOceanClient] StormWeatherDirector.new failed: " .. tostring(director))
		return
	end
	local okStart, started = pcall(function()
		return director:start()
	end)
	if okStart and started ~= false then
		weatherDirector = director
		if poolDebug ~= nil then
			poolDebug:SetAttribute("WeatherDirector", true)
			poolDebug:SetAttribute("WeatherDirectorRole", director.Role or "client")
		end
	else
		warn("[StormOceanClient] StormWeatherDirector start failed: " .. tostring(started))
	end
end

-- ===========================================================================
-- Visibility optimization (client-local): optional decorative VFX distance
-- culling with hysteresis (500/620 studs, 0.25 s interval) + SLIM LOD on
-- distant static decorative rock formation Models (collision proxies live in
-- StormRockProxies and are never touched). StreamingEnabled is left as-is.
-- ===========================================================================
local vfxCuller = nil
local tagDecorativeEmitters = nil
local function applySlimRockFormations()
	-- SLIM LOD on distant static decorative rock formation Models only. The
	-- collisions/gameplay queries live in separate StormRockProxies parts.
	local formations = Workspace:FindFirstChild("StormRockFormations")
	if formations == nil then
		local revealRoot = Workspace:FindFirstChild("WorldRevealVisuals")
		formations = revealRoot and revealRoot:FindFirstChild("ExteriorRockSilhouettes", true)
	end
	if formations == nil then
		formations = Workspace:FindFirstChild("StormRockFormations", true)
	end
	if formations == nil then
		return false
	end
	for _, child in ipairs(formations:GetChildren()) do
		if child:IsA("Model") then
			pcall(function()
				child.LevelOfDetail = Enum.ModelLevelOfDetail.SLIM
			end)
		end
	end
	return true
end
local function startVisibilityOptimizations()
	if vfxCuller ~= nil then
		return
	end
	local okCuller, CullerMod = pcall(function()
		return require(sharedFolder:WaitForChild("DecorativeVfxCuller", 5))
	end)
	if okCuller and type(CullerMod) == "table" and type(CullerMod.new) == "function" then
		local okNew, culler = pcall(function()
			return CullerMod.new({ enableDistance = 500, disableDistance = 620, updateInterval = 0.25 })
		end)
		if okNew and culler ~= nil then
			local tagName = CullerMod.Tag or "DistanceCullDecorativeVFX"
			-- Tag optional far decorative emitters where safe: shore-breaker spray
			-- emitters are purely cosmetic (Rate is owned by StormShoreVfx; Enabled
			-- is not rewritten by it, so culling Enabled is conflict-free). The
			-- StormShoreBreakers folder is built after this function runs, so retry
			-- briefly until it exists (or give up silently).
			tagDecorativeEmitters = function()
				local shore = Workspace:FindFirstChild("StormShoreBreakers")
				if shore == nil then
					return false
				end
				for _, desc in ipairs(shore:GetDescendants()) do
					if desc:IsA("ParticleEmitter") and desc.Name == "ShoreSpray" then
						pcall(function()
							CollectionService:AddTag(desc, tagName)
						end)
					end
				end
				return true
			end
			-- Also tag the optional far mist emitter created by StormWeather? It is
			-- camera-following (distance ~0) so culling it would be a no-op; leave it
			-- out of the tag list intentionally.
			culler:start()
			vfxCuller = culler
			if not tagDecorativeEmitters() then
				task.spawn(function()
					for _ = 1, 40 do
						if tagDecorativeEmitters() then
							break
						end
						task.wait(0.5)
					end
				end)
			end
		end
	end
	if not applySlimRockFormations() then
		task.spawn(function()
			for _ = 1, 40 do
				if applySlimRockFormations() then
					break
				end
				task.wait(0.5)
			end
		end)
	end
	if poolDebug ~= nil then
		poolDebug:SetAttribute("DecorativeVfxCuller", vfxCuller ~= nil)
		poolDebug:SetAttribute("StreamingEnabled", Workspace.StreamingEnabled)
	end
end

if gameplayActive then
	startWeatherDirector()
	startVisibilityOptimizations()
end

-- ===========================================================================
-- Server-relayed calm / normal / stormy preset switching
-- ===========================================================================
local function applyOceanPreset(presetName)
	if type(presetName) ~= "string" or presetName == "" then
		return
	end
	renderer:setPreset(presetName)
	local ws = renderer:getWaveSet()
	if ws ~= nil then
		waveSet = ws
	end
	-- Re-configure the sampler + foam/shore VFX for the rebuilt wave set.
	configureWaterSampler()
	if heroVfx ~= nil then
		heroVfx.WaveSet = waveSet
	end
	if shoreVfx ~= nil then
		shoreVfx:setWaveSet(waveSet)
	end
	if foamVfx ~= nil then
		foamVfx:setWaveSet(waveSet)
	end
	if stormFoley ~= nil then
		stormFoley:setPreset(presetName)
	end
	if storm ~= nil then
		pcall(function()
			storm:setPreset(WEATHER_FOR_PRESET[presetName] or "storm", 1.8)
		end)
	end
	if weatherDirector ~= nil then
		local stage = PRESET_TO_STAGE[presetName] or "FullStorm"
		pcall(function()
			weatherDirector:SetStormStage(stage, 8)
		end)
	end
	poolDebug:SetAttribute("OceanPreset", presetName)
end

do
	local presetEvent = ReplicatedStorage:FindFirstChild("StormOceanPresetChanged")
	if presetEvent == nil then
		local ok, found = pcall(function()
			return ReplicatedStorage:WaitForChild("StormOceanPresetChanged", 10)
		end)
		if ok then
			presetEvent = found
		end
	end
	if presetEvent ~= nil and presetEvent:IsA("RemoteEvent") then
		presetEvent.OnClientEvent:Connect(function(presetName)
			applyOceanPreset(presetName)
		end)
	end
	pcall(function()
		Workspace:GetAttributeChangedSignal("OceanPreset"):Connect(function()
			local name = Workspace:GetAttribute("OceanPreset")
			if type(name) == "string" and name ~= renderer:getPreset() then
				applyOceanPreset(name)
			end
		end)
	end)
end

-- ===========================================================================
-- Distant sunbreak glow behind the cloud gap (world -Z) -- dramatic storm light
-- ===========================================================================
local sunGlowPart = nil
do
	local old = Workspace:FindFirstChild("StormSunGlow")
	if old ~= nil then
		old:Destroy()
	end
	local ok = pcall(function()
		local part = Instance.new("Part")
		part.Name = "StormSunGlow"
		part.Anchored = true
		part.CanCollide = false
		part.CanQuery = false
		part.CanTouch = false
		part.CastShadow = false
		part.Transparency = 1
		part.Size = Vector3.new(1800, 820, 1)
		part.Parent = Workspace

		local gui = Instance.new("SurfaceGui")
		gui.Name = "GlowGui"
		gui.Face = Enum.NormalId.Front
		gui.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
		gui.PixelsPerStud = 1
		gui.LightInfluence = 0
		gui.Brightness = 1.35
		gui.AlwaysOnTop = false
		gui.Parent = part

		local img = Instance.new("ImageLabel")
		img.Name = "Glow"
		img.BackgroundTransparency = 1
		img.Size = UDim2.fromScale(1, 1)
		img.Image = "rbxassetid://90064942040717"
		img.ImageColor3 = Color3.fromRGB(255, 247, 234)
		img.ImageTransparency = 0.05
		img.ScaleType = Enum.ScaleType.Fit
		img.Parent = gui
		sunGlowPart = part
	end)
	if not ok then
		sunGlowPart = nil
	end
end

-- Aligned with StormOceanConfig.KeyLightDirection azimuth and the cloud gap.
local GAP_DIRECTION = Vector3.new(-0.42, 0.14, -0.76).Unit

local function updateSunGlow(cam)
	if sunGlowPart == nil or cam == nil then
		return
	end
	local camPos = cam.CFrame.Position
	local pos = camPos + GAP_DIRECTION * 3200
	sunGlowPart.CFrame = CFrame.lookAt(pos, camPos)
	sunGlowPart.LocalTransparencyModifier = if underwater then 1 else 0
end

-- ===========================================================================
-- Shore-break hero curls (storm palette) at the island windward shore
-- ===========================================================================
heroVfx = nil
if StormOceanConfig.HeroCurlsEnabled == true then
do
	local okMod, HeroMod = pcall(function()
		return require(sharedFolder:WaitForChild("OceanHeroVfx", 5))
	end)
	if okMod and HeroMod ~= nil then
		local P = StormOceanConfig.Palette
		local palette = {
			AbyssNavy = P.Band0Dark,
			DeepBlue = P.Band1Dark,
			MidBlue = P.Band2Dark,
			SkyCyan = P.Band3Dark,
			LightCyan = P.Band3Light,
			MintPale = P.FoamBody,
			DeepestNavy = Color3.fromRGB(2, 10, 16),
			FoamWhite = P.FoamBody,
			FoamCore = P.FoamBright or Color3.fromRGB(255, 255, 255),
			CausticWhite = Color3.fromRGB(246, 250, 252),
			MintHalo = P.FoamShadow or Color3.fromRGB(137, 148, 154),
		}
		local specs = {}
		for i, b in ipairs(StormOceanConfig.HeroBreakers or {}) do
			specs[i] = {
				pos = Vector3.new(b.X, 0, b.Z),
				yaw = b.Yaw,
				height = b.Height,
				width = b.Width,
				seed = b.Seed,
				lipEmitter = b.LipRate,
			}
		end
		local okNew = pcall(function()
			heroVfx = HeroMod.new(OceanWaves, { Palette = palette }, {
				folder = Workspace,
				waveSet = waveSet,
				textures = {
					droplet = "rbxassetid://74790050792819",
					sparkle = "rbxassetid://135809537874633",
				},
				specs = specs,
			})
			heroVfx:start()
		end)
		if not okNew then
			warn("[StormOceanClient] OceanHeroVfx failed")
			heroVfx = nil
		end
	end
end
end

-- ===========================================================================
-- Shore-break spray at island breaker points (driven by local crest height)
-- ===========================================================================
shoreVfx = nil
do
	local okMod, mod = pcall(function()
		return require(sharedFolder:WaitForChild("StormShoreVfx", 5))
	end)
	if okMod and mod ~= nil then
		local okNew = pcall(function()
			shoreVfx = mod.new(OceanWaves, {
				waveSet = waveSet,
				folder = Workspace,
				breakers = StormOceanConfig.HeroBreakers or {},
				rockFormations = StormOceanConfig.RockFormations or {},
				windDirection = Vector3.new(-0.88, 0, 0.47),
			})
			shoreVfx:start()
		end)
		if not okNew then
			shoreVfx = nil
		end
	end
end

-- Pooled surface-conforming elongated crest foam patches (StormFoamVfx).
-- Birth score > 0.58 from WaterSurfaceSampler FoamMask/Compression/Breaking +
-- wind factor; sparse, capped spawn rate, <=16 desktop / 10 mobile patches.
local ENABLE_FOAM_QUADS = true
do
	local okMod, mod = pcall(function()
		return require(sharedFolder:WaitForChild("StormFoamVfx", 5))
	end)
	if ENABLE_FOAM_QUADS and okMod and mod ~= nil then
		local okNew, errNew = pcall(function()
			foamVfx = mod.new(OceanWaves, {
				waveSet = waveSet,
				folder = Workspace,
				texture = V4_ASSETS.foamLace,
				config = StormOceanConfig,
				windDirection = Vector3.new(-0.88, 0, 0.47),
				mobile = isMobile,
				waterSampler = WaterSurfaceSampler,
			})
			foamVfx:start()
		end)
		if not okNew then
			warn("[StormOceanClient] StormFoamVfx failed: " .. tostring(errNew))
			foamVfx = nil
		end
	end
end

-- ===========================================================================
-- Underwater look: tint + small restrained bubbles + local light
-- ===========================================================================
local TINT_NAME = "StormOceanUnderwaterTint"
local bubbleVfx = BubbleVfx.new({
	rigParent = Workspace,
	textures = {
		bubble = "rbxassetid://131166863400033",
		bubbleFlipbook = "rbxassetid://109962190787377",
	},
	-- User feedback: fewer and much smaller bubbles than the prior pass.
	nearRate = 6,
	farRate = 2.5,
	maxLive = 16,
	rateScale = 0.7,
	lightEmission = 0.35,
	lightInfluence = 0.2,
})
bubbleVfx:start()

-- Wind-blown crest spray / spindrift near active breaking crests.
local stormSpray = nil
do
	local ok, mod = pcall(function()
		return require(sharedFolder:WaitForChild("StormSpray", 5))
	end)
	if ok and mod ~= nil then
		local ok2, err2 = pcall(function()
			stormSpray = mod.new({
				waveSet = waveSet,
				rigParent = Workspace,
				rateScale = if isMobile then 0.75 else 0.9,
				maxEmitters = if isMobile then 6 else 8,
				autoUpdate = false,
			})
			stormSpray:start()
		end)
		if not ok2 then
			warn("[StormOceanClient] StormSpray failed: " .. tostring(err2))
			stormSpray = nil
		end
	end
end

-- Boat wake rings + bow spray + impact splash bursts.
local boatVfx = nil
do
	local okMod, mod = pcall(function()
		return require(sharedFolder:WaitForChild("StormBoatVfx", 5))
	end)
	if okMod and mod ~= nil then
		local okNew = pcall(function()
			boatVfx = mod.new({ folder = Workspace })
			boatVfx:start()
		end)
		if not okNew then
			boatVfx = nil
		end
	end
end

local bubbleLight = Instance.new("PointLight")
bubbleLight.Name = "OceanUnderwaterFill"
bubbleLight.Color = Color3.fromRGB(120, 214, 246)
bubbleLight.Brightness = 2.2
bubbleLight.Range = 46
bubbleLight.Shadows = false
bubbleLight.Enabled = false
do
	local rig = bubbleVfx:getRig()
	if rig ~= nil then
		bubbleLight.Parent = rig
	end
end

local tintEffect = nil
underwater = false

local function ensureTint(cam)
	if cam == nil then
		return nil
	end
	local existing = cam:FindFirstChild(TINT_NAME)
	if existing ~= nil and existing:IsA("ColorCorrectionEffect") then
		tintEffect = existing
		return existing
	end
	local cc = Instance.new("ColorCorrectionEffect")
	cc.Name = TINT_NAME
	cc.Brightness = 0.06
	cc.Contrast = 0.08
	cc.Saturation = 0.06
	cc.TintColor = Color3.fromRGB(132, 176, 198)
	cc.Enabled = underwater
	cc.Parent = cam
	tintEffect = cc
	return cc
end

local function setUnderwaterState(isUnder)
	if isUnder == underwater then
		return
	end
	underwater = isUnder
	bubbleVfx:setUnderwater(isUnder)
	if stormSpray ~= nil then
		stormSpray:setUnderwater(isUnder)
	end
	if foamVfx ~= nil then
		foamVfx:setUnderwater(isUnder)
	end
	if bubbleLight ~= nil then
		bubbleLight.Enabled = isUnder
	end
	if tintEffect ~= nil then
		tintEffect.Enabled = isUnder
	end
end

-- ===========================================================================
-- Swimming relative to the dynamic ocean surface
-- ===========================================================================
local SWIM = {
	EnterDepth = 1.9,
	ExitDepth = 0.16,
	SurfaceEscapeDepth = 0.9,
	RestDepth = 1.1,
	Speed = 17.0,
	VerticalSpeed = 16.0,
	HorizontalResponse = 8.0,
	VerticalResponse = 12.0,
	BuoyancyStiffness = 10.0,
	MaxSinkSpeed = 20.0,
	MaxRiseSpeed = 28.0,
	ExitImpulse = 16,
	MaxDeltaTime = 0.05,
	JumpRequestHoldTime = 0.22,
}

local character = player.Character
local root = nil
local humanoid = nil
local swimming = false
local savedWalkSpeed, savedJumpPower, savedJumpHeight = nil, nil, nil
local swimDesired = Vector3.zero
local jumpRequestUntil = 0

local function onOceanTime(now)
	return now
end

local surfaceSampleScratch = {}
local function surfaceYAt(x, z, now)
	local cam = Workspace.CurrentCamera
	local wy = if cam ~= nil then cam.CFrame.Position.Y else 0
	local ok, y = pcall(function()
		local sample = WaterSurfaceSampler.sample(Vector3.new(x, wy, z), onOceanTime(now), surfaceSampleScratch)
		if sample ~= nil and sample.Valid ~= false then
			return sample.Height
		end
		return nil
	end)
	if ok and type(y) == "number" then
		return y
	end
	local ws = renderer:getWaveSet() or waveSet
	local ok2, y2 = pcall(function()
		return OceanWaves.getHeight(ws, x, z, onOceanTime(now))
	end)
	if ok2 and type(y2) == "number" then
		return y2
	end
	return 0
end

local function applySwimVelocity(now, dt, depth, upHeld)
	local cam = Workspace.CurrentCamera
	local forward = Vector3.new(0, 0, -1)
	local right = Vector3.new(1, 0, 0)
	if cam ~= nil then
		local look = cam.CFrame.LookVector
		local mag = math.sqrt(look.X * look.X + look.Z * look.Z)
		if mag > 1e-4 then
			forward = Vector3.new(look.X / mag, 0, look.Z / mag)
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
	local input = right * moveX + forward * moveZ
	if input.Magnitude <= 0.05 then
		local md = humanoid.MoveDirection
		if md.Magnitude > 0.05 then
			input = Vector3.new(md.X, 0, md.Z)
		end
	end
	if input.Magnitude > 1 then
		input = input.Unit
	end
	local targetX = input.X * SWIM.Speed
	local targetZ = input.Z * SWIM.Speed
	local downHeld = UserInputService:IsKeyDown(Enum.KeyCode.LeftControl) or UserInputService:IsKeyDown(Enum.KeyCode.C)
	local targetY
	if upHeld then
		targetY = SWIM.VerticalSpeed
	elseif downHeld then
		targetY = -SWIM.VerticalSpeed
	else
		targetY = math.clamp((depth - SWIM.RestDepth) * SWIM.BuoyancyStiffness, -SWIM.MaxSinkSpeed, SWIM.MaxRiseSpeed)
	end
	local alphaH = 1 - math.exp(-SWIM.HorizontalResponse * dt)
	local alphaV = 1 - math.exp(-SWIM.VerticalResponse * dt)
	swimDesired = Vector3.new(
		swimDesired.X + (targetX - swimDesired.X) * alphaH,
		swimDesired.Y + (targetY - swimDesired.Y) * alphaV,
		swimDesired.Z + (targetZ - swimDesired.Z) * alphaH
	)
	local gravityStep = Workspace.Gravity * dt
	root.AssemblyLinearVelocity = Vector3.new(swimDesired.X, swimDesired.Y + gravityStep, swimDesired.Z)
	root.AssemblyAngularVelocity = Vector3.new(0, root.AssemblyAngularVelocity.Y * 0.5, 0)
end

local function restoreHumanoid()
	if humanoid == nil or humanoid.Parent == nil then
		return
	end
	pcall(function()
		humanoid.WalkSpeed = savedWalkSpeed or 16
		humanoid.JumpPower = savedJumpPower or 50
		humanoid.JumpHeight = savedJumpHeight or 7.2
		humanoid:SetStateEnabled(Enum.HumanoidStateType.Jumping, true)
		humanoid:SetStateEnabled(Enum.HumanoidStateType.Swimming, true)
	end)
end

local function enterSwim()
	if swimming or humanoid == nil or root == nil then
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
	swimDesired = Vector3.new(math.clamp(v.X, -SWIM.Speed, SWIM.Speed), math.clamp(v.Y, -6, 4), math.clamp(v.Z, -SWIM.Speed, SWIM.Speed))
end

local function exitSwim(impulse)
	if not swimming then
		return
	end
	swimming = false
	restoreHumanoid()
	if impulse and root ~= nil and root.Parent ~= nil then
		local v = root.AssemblyLinearVelocity
		root.AssemblyLinearVelocity = Vector3.new(swimDesired.X, math.max(v.Y, SWIM.ExitImpulse), swimDesired.Z)
	end
	swimDesired = Vector3.zero
end

local function onCharacterAdded(char)
	if swimming then
		exitSwim(false)
	end
	character = char
	root = nil
	humanoid = nil
	swimming = false
	swimDesired = Vector3.zero
end

if player.Character ~= nil then
	character = player.Character
end
player.CharacterAdded:Connect(onCharacterAdded)
player.CharacterRemoving:Connect(function(char)
	if char == character then
		if swimming then
			exitSwim(false)
		end
		character = nil
		root = nil
		humanoid = nil
	end
end)
UserInputService.JumpRequest:Connect(function()
	jumpRequestUntil = Workspace:GetServerTimeNow() + SWIM.JumpRequestHoldTime
end)

local function updateSwim(now, rawDt)
	local dt = math.clamp(rawDt, 0, SWIM.MaxDeltaTime)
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
		if swimming then exitSwim(false) end
		return
	end

	local pos = root.Position
	local surfaceY = surfaceYAt(pos.X, pos.Z, now)
	local depth = surfaceY - pos.Y

	if not swimming then
		if depth > SWIM.EnterDepth and not humanoid.Sit and not humanoid.PlatformStand then
			enterSwim()
		end
		return
	end

	if depth < SWIM.ExitDepth then
		exitSwim(false)
		return
	end

	local upHeld = UserInputService:IsKeyDown(Enum.KeyCode.Space) or now <= jumpRequestUntil
	if upHeld and depth < SWIM.SurfaceEscapeDepth then
		exitSwim(true)
		return
	end

	applySwimVelocity(now, dt, depth, upHeld)
end

local function updateUnderwater(now, cam)
	if cam == nil then
		return
	end
	local camPos = cam.CFrame.Position
	local surf = surfaceYAt(camPos.X, camPos.Z, now)
	local isUnder = camPos.Y < surf - 0.08
	if tintEffect == nil or tintEffect.Parent ~= cam then
		ensureTint(cam)
		if tintEffect ~= nil then
			tintEffect.Enabled = underwater
		end
	end
	setUnderwaterState(isUnder)
end

-- ===========================================================================
-- Localized storm foley: rock/wave impacts, boat creaks/rigging/wake, gust spray
-- ===========================================================================
local function startFoley()
	if stormFoley ~= nil then
		return
	end
	local okMod, mod = pcall(function()
		return require(sharedFolder:WaitForChild("StormFoley", 5))
	end)
	if okMod and mod ~= nil then
		local assets = nil
		local ov = sharedFolder:FindFirstChild("StormAudioAssetOverrides")
		if ov ~= nil then
			local okOv, res = pcall(require, ov)
			if okOv and type(res) == "table" then
				assets = res
			end
		end
		local okNew, errNew = pcall(function()
			stormFoley = mod.new({
				assets = assets,
				surfaceHeightFn = surfaceYAt,
				preset = renderer:getPreset(),
				seed = 20261221,
			})
			stormFoley:start()
		end)
		if not okNew then
			warn("[StormOceanClient] StormFoley failed: " .. tostring(errNew))
			stormFoley = nil
		end
	end
end
if gameplayActive then
	startFoley()
end

-- ===========================================================================
-- Voyage handoff from the title menu (ReplicatedFirst.HandoffSignals)
-- ===========================================================================
local function onVoyageStarted()
	if gameplayActive then
		return
	end
	gameplayActive = true
	renderer.Paused = false
	Workspace:SetAttribute("StormMenuActive", false)
	startStormWeather()
	startWeatherDirector()
	startVisibilityOptimizations()
	startFoley()
	poolDebug:SetAttribute("GameplayActive", true)
end

if not gameplayActive then
	task.spawn(function()
		local handoff = ReplicatedFirst:WaitForChild("HandoffSignals", 30)
		if handoff == nil then
			onVoyageStarted()
			return
		end
		if handoff:GetAttribute("VoyageStarted") == true then
			onVoyageStarted()
			return
		end
		local ev = handoff:FindFirstChild("VoyageStarted")
		if ev ~= nil and ev:IsA("BindableEvent") then
			local done = false
			ev.Event:Connect(function()
				done = true
				onVoyageStarted()
			end)
			-- Safety: poll the mirrored attribute in case the event fired early.
			task.spawn(function()
				while not done do
					if handoff:GetAttribute("VoyageStarted") == true then
						done = true
						onVoyageStarted()
						break
					end
					task.wait(0.1)
				end
			end)
		else
			while handoff:GetAttribute("VoyageStarted") ~= true do
				task.wait(0.1)
			end
			onVoyageStarted()
		end
	end)
end

-- ===========================================================================
-- Loop + debug
-- ===========================================================================
local debugAccum = 0
local debugState = { key = "", particlesOff = false, savedSpec = nil, weatherPaused = false }
local cachedAnalysisWaveSet = nil
local cachedAnalysis = nil
local function getWaveAnalysis(ws)
	if ws == nil then
		return nil
	end
	if ws ~= cachedAnalysisWaveSet then
		local ok, result = pcall(WaveMath.Analyze, ws)
		cachedAnalysisWaveSet = ws
		cachedAnalysis = if ok then result else nil
	end
	return cachedAnalysis
end

local function attrEnabled(name)
	return Workspace:GetAttribute(name) ~= false
end

local function isRevealHidden(): boolean
	return Workspace:GetAttribute("LocalSkyOwner") == "WorldReveal" and Workspace:GetAttribute("WorldRevealed") ~= true
end

local function setRocksVisible(visible)
	if isRevealHidden() then
		visible = false
	end
	for _, rootName in ipairs({ "StormIsland", "StormRockFormations" }) do
		local root = Workspace:FindFirstChild(rootName)
		if root == nil then
			root = Workspace:FindFirstChild(rootName, true)
		end
		if root ~= nil then
			for _, d in ipairs(root:GetDescendants()) do
				if d:IsA("BasePart") then
					d.LocalTransparencyModifier = if visible then 0 else 1
				end
			end
		end
	end
end

local function setProxyDebug(show)
	local folder = Workspace:FindFirstChild("StormRockProxies")
	if folder ~= nil then
		for _, d in ipairs(folder:GetChildren()) do
			if d:IsA("BasePart") then
				d.Transparency = if show then 0.45 else 1
			end
		end
	end
end

local function applyDebugToggles()
	local albedo = attrEnabled("OceanDebugAlbedo")
	local normal = attrEnabled("OceanDebugNormal") and attrEnabled("OceanDebugNormalDetail")
	local roughness = attrEnabled("OceanDebugRoughness")
	local overlays = attrEnabled("OceanDebugOverlays")
	local foam = attrEnabled("OceanDebugFoam")
	local particles = attrEnabled("OceanDebugParticles") and attrEnabled("OceanDebugSprayParticles") and attrEnabled("OceanDebugSplashVfx")
	local reflections = attrEnabled("OceanDebugReflections")
	local waveGeo = attrEnabled("OceanDebugWaveGeometry") and attrEnabled("OceanDebugBaseWater")
	local rocks = attrEnabled("OceanDebugRocks")
	local obstacle = attrEnabled("OceanDebugObstacleInteraction")
	local proxies = Workspace:GetAttribute("OceanDebugProxies") == true
	local revealHidden = isRevealHidden()
	local key = table.concat({
		tostring(albedo), tostring(normal), tostring(roughness), tostring(overlays),
		tostring(foam), tostring(particles), tostring(reflections), tostring(waveGeo),
		tostring(rocks), tostring(obstacle), tostring(proxies), tostring(revealHidden),
	}, "|")
	if key == debugState.key then
		return
	end
	debugState.key = key
	local lod = renderer.LODs and renderer.LODs[1]
	local sa = lod and lod.overlay
	if sa ~= nil then
		pcall(function() sa.ColorMap = if albedo and overlays then V4_ASSETS.detail else "" end)
		pcall(function() sa.NormalMap = if normal then V4_ASSETS.normal else "" end)
		pcall(function() sa.RoughnessMap = if roughness then V4_ASSETS.roughness else "" end)
		pcall(function() sa.MetalnessMap = "" end) -- dielectric: non-metal
		pcall(function() sa.EmissiveMask = "" end)
	end
	renderer.DebugFoam = foam
	renderer.DebugFoamField = foam
	renderer.DebugOverlays = overlays
	renderer.DebugWaveGeometry = waveGeo
	renderer.DebugObstacleInteraction = obstacle
	if lod ~= nil and lod.meshPart ~= nil then
		lod.meshPart.LocalTransparencyModifier = if waveGeo and not revealHidden then 0 else 1
	end
	-- Note: OceanDebugProxies true shows collision proxies (debug only).
	setRocksVisible(rocks and not revealHidden)
	setProxyDebug(proxies)
	if foamVfx ~= nil then
		foamVfx:setEnabled(foam and particles)
		foamVfx:setObstacleEnabled(obstacle)
	end
	if shoreVfx ~= nil then
		shoreVfx:setEnabled(particles and obstacle)
	end
	if not particles and not debugState.particlesOff then
		debugState.particlesOff = true
		for _, folderName in ipairs({ "StormSprayRig", "StormShoreBreakers", "StormBoatVfx", "StormFoamVfx", "OceanBubbleVfxRig" }) do
			local f = Workspace:FindFirstChild(folderName)
			if f ~= nil then
				for _, d in ipairs(f:GetDescendants()) do
					if d:IsA("ParticleEmitter") then
						d.Enabled = false
					end
				end
			end
		end
	elseif particles and debugState.particlesOff then
		debugState.particlesOff = false
		for _, folderName in ipairs({ "StormSprayRig", "StormShoreBreakers", "StormBoatVfx", "StormFoamVfx", "OceanBubbleVfxRig" }) do
			local f = Workspace:FindFirstChild(folderName)
			if f ~= nil then
				for _, d in ipairs(f:GetDescendants()) do
					if d:IsA("ParticleEmitter") then
						d.Enabled = true
					end
				end
			end
		end
	end
	local light = game:GetService("Lighting")
	if not reflections then
		if debugState.savedSpec == nil then
			debugState.savedSpec = light.EnvironmentSpecularScale
		end
		light.EnvironmentSpecularScale = 0
	elseif debugState.savedSpec ~= nil then
		light.EnvironmentSpecularScale = debugState.savedSpec
		debugState.savedSpec = nil
	end
end

applyDebugToggles()

local cameraSwellLift = 0
local lastGuardTime = 0
local CAMERA_BASE_CLEARANCE = 2.4
local CAMERA_CREST_CLEARANCE = 2.6
local CAMERA_ROOT_DIVE_DEPTH = 4.5
local cameraGuardSamples = {}
for i = 1, 5 do
	cameraGuardSamples[i] = { 0, 0, 0 }
end

local function guardGameplayCamera()
	if not gameplayActive then
		cameraSwellLift = 0
		return
	end
	local cam = Workspace.CurrentCamera
	if cam == nil or cam.CameraType == Enum.CameraType.Scriptable then
		return
	end
	local now = Workspace:GetServerTimeNow()
	local cf = cam.CFrame
	local cp = cf.Position

	-- Deliberate diving (root well below the surface) keeps the underwater
	-- view. Otherwise the camera must look OVER the storm swells, not sit in a
	-- trough with a 15-stud crest wall directly ahead.
	local deepDive = false
	local rootX, rootZ, rootY
	if root ~= nil and root.Parent ~= nil then
		local rp = root.Position
		rootX, rootY, rootZ = rp.X, rp.Y, rp.Z
		local rootSurf = surfaceYAt(rootX, rootZ, now)
		deepDive = (rootSurf - rootY) > CAMERA_ROOT_DIVE_DEPTH
	end

	local guardY = surfaceYAt(cp.X, cp.Z, now) + CAMERA_BASE_CLEARANCE
	if root ~= nil and root.Parent ~= nil then
		local look = cf.LookVector
		local fx, fz = look.X, look.Z
		local fm = math.sqrt(fx * fx + fz * fz)
		if fm > 1e-4 then
			fx, fz = fx / fm, fz / fm
		else
			fx, fz = 0, -1
		end
		-- Reuse preallocated sample buffers: root, two points ahead along the
		-- view ray and two lateral points, clearing nearby crests without
		-- forcing the camera far up into a steep downward view.
		local samples = cameraGuardSamples
		samples[1][1], samples[1][2], samples[1][3] = rootX, rootZ, 1.4
		samples[2][1], samples[2][2], samples[2][3] = cp.X + fx * 16, cp.Z + fz * 16, CAMERA_CREST_CLEARANCE
		samples[3][1], samples[3][2], samples[3][3] = cp.X + fx * 38, cp.Z + fz * 38, 2.0
		samples[4][1], samples[4][2], samples[4][3] = cp.X - fz * 18, cp.Z + fx * 18, CAMERA_CREST_CLEARANCE
		samples[5][1], samples[5][2], samples[5][3] = cp.X + fz * 18, cp.Z - fx * 18, CAMERA_CREST_CLEARANCE
		for i = 1, 5 do
			local sample = samples[i]
			local sy = surfaceYAt(sample[1], sample[2], now) + sample[3]
			if sy > guardY then
				guardY = sy
			end
		end
	end

	local desiredLift = if deepDive then 0 else math.max(0, guardY - cp.Y)
	local dt = math.clamp(now - lastGuardTime, 0, 0.1)
	lastGuardTime = now
	if desiredLift >= cameraSwellLift then
		cameraSwellLift = desiredLift -- lift immediately so a crest never clips the lens
	else
		cameraSwellLift += (desiredLift - cameraSwellLift) * math.clamp(dt * 2.4, 0, 1)
	end
	if cameraSwellLift > 0.02 then
		cam.CFrame = cf + Vector3.new(0, cameraSwellLift, 0)
	end
end

RunService:BindToRenderStep("StormOceanCameraWaterGuard", Enum.RenderPriority.Camera.Value + 1, guardGameplayCamera)

RunService.RenderStepped:Connect(function(dt)
	local now = Workspace:GetServerTimeNow()
	local pauseSwim = Workspace:GetAttribute("OceanDebugPauseSwim") == true
	if not pauseSwim then
		updateSwim(now, dt)
	end
	local cam = Workspace.CurrentCamera
	if not pauseSwim then
		updateUnderwater(now, cam)
		if gameplayActive then
			updateSunGlow(cam)
		elseif sunGlowPart ~= nil then
			sunGlowPart.LocalTransparencyModifier = 1
		end
	end
	local currentWaveSet = renderer:getWaveSet() or waveSet
	local pauseSpray = Workspace:GetAttribute("OceanDebugPauseSpray") == true or not gameplayActive
	if stormSpray ~= nil and not pauseSpray then
		stormSpray:update(dt, currentWaveSet, cam)
	end
	local pauseFoamVfx = Workspace:GetAttribute("OceanDebugPauseFoamVfx") == true or not gameplayActive
	if foamVfx ~= nil and not pauseFoamVfx then
		foamVfx:update(dt, currentWaveSet, cam)
	end
	if shoreVfx ~= nil then
		shoreVfx:setEnabled(gameplayActive and Workspace:GetAttribute("OceanDebugPauseShore") ~= true)
	end
	local pauseFoley = Workspace:GetAttribute("OceanDebugPauseFoley") == true or not gameplayActive
	if stormFoley ~= nil then
		if pauseFoley and stormFoley._debugPaused ~= true then
			pcall(function() stormFoley:stop() end)
			stormFoley._debugPaused = true
		elseif not pauseFoley and stormFoley._debugPaused == true then
			pcall(function() stormFoley:start() end)
			stormFoley._debugPaused = false
		end
	end
	local pauseWeather = Workspace:GetAttribute("OceanDebugPauseWeather") == true
	if storm ~= nil then
		if pauseWeather and debugState.weatherPaused ~= true then
			pcall(function() storm:stop() end)
			debugState.weatherPaused = true
		elseif not pauseWeather and debugState.weatherPaused == true then
			pcall(function() storm:start() end)
			debugState.weatherPaused = false
		end
	end
	if heroVfx ~= nil and gameplayActive then
		heroVfx:update(now, dt)
	end

	debugAccum += dt
	if debugAccum >= (StormOceanConfig.Debug.PublishInterval or 0.2) then
		debugAccum = 0
		applyDebugToggles()
		local stats = renderer:getStats()
		local camPos = if cam ~= nil then cam.CFrame.Position else Vector3.zero
		local surf = surfaceYAt(camPos.X, camPos.Z, now)
		poolDebug:SetAttribute("SurfaceHeight", surf)
		poolDebug:SetAttribute("Swimming", swimming)
		poolDebug:SetAttribute("Underwater", underwater)
		poolDebug:SetAttribute("CameraSwellLift", cameraSwellLift)
		poolDebug:SetAttribute("Fps", math.floor(stats.fps + 0.5))
		poolDebug:SetAttribute("UpdateMs", stats.updateMs)
		poolDebug:SetAttribute("NearMs", stats.updateMs)
		poolDebug:SetAttribute("GeoMs", stats.geoMs)
		poolDebug:SetAttribute("GeoLoopMs", stats.geoLoopMs)
		poolDebug:SetAttribute("GeoSlowMs", stats.geoSlowMs)
		poolDebug:SetAttribute("GeoBatchMs", stats.geoBatchMs)
		poolDebug:SetAttribute("GeoSlowCount", stats.geoSlowCount)
		poolDebug:SetAttribute("ShadeMs", stats.shadeMs)
		poolDebug:SetAttribute("ShadeStride", stats.shadeStride)
		poolDebug:SetAttribute("Vertices", stats.totalVertices)
		poolDebug:SetAttribute("Triangles", stats.totalTriangles)
		poolDebug:SetAttribute("WaveCount", stats.waveCount)
		poolDebug:SetAttribute("BaseWaves", stats.baseWaves)
		poolDebug:SetAttribute("PacketWaves", stats.packetWaves)
		poolDebug:SetAttribute("WaveHs", stats.hs)
		poolDebug:SetAttribute("TotalAmp", stats.totalAmp)
		poolDebug:SetAttribute("FoamAvg", stats.foamAvg)
		local troughBound = -(stats.totalAmp + (StormOceanConfig.CoverageSafetyMargin or 28))
		local floorY = StormOceanConfig.OceanFloorY or -150
		poolDebug:SetAttribute("WaveTroughBound", troughBound)
		poolDebug:SetAttribute("OceanFloorY", floorY)
		poolDebug:SetAttribute("CoverageOk", floorY <= troughBound)
		poolDebug:SetAttribute("BubbleMode", "restrained-small")
		poolDebug:SetAttribute("CrestSpray", stormSpray ~= nil)
		poolDebug:SetAttribute("SunGlow", sunGlowPart ~= nil)
		poolDebug:SetAttribute("HeroVfx", heroVfx ~= nil)
		poolDebug:SetAttribute("ShoreVfx", shoreVfx ~= nil)
		poolDebug:SetAttribute("FoamVfx", foamVfx ~= nil)
		poolDebug:SetAttribute("Foley", stormFoley ~= nil)
		poolDebug:SetAttribute("BoatVfx", boatVfx ~= nil)
		poolDebug:SetAttribute("OceanPreset", renderer:getPreset())
		poolDebug:SetAttribute("CausticOverlay", overlayTemplate ~= nil)
		-- Sampler / foam / wave-timing parity QA attrs.
		local wsNow = renderer:getWaveSet() or waveSet
		local analysis = getWaveAnalysis(wsNow)
		local samplerCfg = WaterSurfaceSampler.getConfig()
		local shipPos = nil
		local shipModel = Workspace:FindFirstChild("ExistingShip")
		if shipModel ~= nil and shipModel:IsA("Model") and shipModel.PrimaryPart ~= nil then
			shipPos = shipModel.PrimaryPart.Position
		elseif root ~= nil and root.Parent ~= nil then
			shipPos = root.Position
		elseif cam ~= nil then
			shipPos = cam.CFrame.Position
		else
			shipPos = Vector3.zero
		end
		local regionAtShip = WaterSurfaceSampler.getRegionBlend(shipPos)
		local foamStats = if foamVfx ~= nil then foamVfx:getStats() else nil
		local samplerReport = WaterSurfaceSampler.sample(shipPos, now, surfaceSampleScratch)
		poolDebug:SetAttribute("WaveTimeScale", if wsNow ~= nil and wsNow.config ~= nil then wsNow.config.timeScale or 1 else 1)
		poolDebug:SetAttribute("WavePeriodDominant", if analysis ~= nil then analysis.DominantPeriod else 0)
		poolDebug:SetAttribute("WavePeakPeriod", if analysis ~= nil then analysis.PeakPeriod else 0)
		poolDebug:SetAttribute("WaveComponentCount", if analysis ~= nil then analysis.ComponentCount else 0)
		poolDebug:SetAttribute("WaveBudget", if analysis ~= nil then analysis.Budget else 0)
		poolDebug:SetAttribute("FoamPatchesActive", if foamStats ~= nil then (foamStats.ActivePatches or foamStats.Active or 0) else 0)
		poolDebug:SetAttribute("FoamPatchesMax", if foamStats ~= nil then (foamStats.MaxPatches or 0) else 0)
		poolDebug:SetAttribute("RegionBlendAtShip", regionAtShip)
		poolDebug:SetAttribute("RegionBlendAtCamera", WaterSurfaceSampler.getRegionBlend(camPos))
		poolDebug:SetAttribute("SamplerConfigured", samplerCfg.configured == true)
		poolDebug:SetAttribute("SamplerGateFromPart", samplerGateFromPart)
		poolDebug:SetAttribute("SamplerRegionBlend", WaterSurfaceSampler.getRegionBlend(Vector3.new(camPos.X, 0, camPos.Z)))
		poolDebug:SetAttribute("SamplerValid", samplerReport.Valid == true)
		poolDebug:SetAttribute("SamplerSampleHeight", samplerReport.Height)
		poolDebug:SetAttribute("SamplerWavePhase", WaterSurfaceSampler.getWavePhase(now))
		poolDebug:SetAttribute("WaveDebugMode", Workspace:GetAttribute("WaveDebugMode") or "Off")
		if vfxCuller ~= nil then
			local cullerStats = vfxCuller:getStats()
			poolDebug:SetAttribute("DecorVfxTracked", cullerStats.tracked)
			poolDebug:SetAttribute("DecorVfxCulled", cullerStats.culled)
			poolDebug:SetAttribute("DecorVfxUpdateMs", cullerStats.lastUpdateMs)
			poolDebug:SetAttribute("DecorVfxUpdates", cullerStats.updates)
		end
		if weatherDirector ~= nil then
			local profile = weatherDirector:GetCurrentVisibilityProfile()
			poolDebug:SetAttribute("StormWeatherStage", profile.Stage)
			poolDebug:SetAttribute("StormWeatherSeaState", profile.SeaState)
			poolDebug:SetAttribute("StormVisibilityFar", profile.FarVisibilityStuds)
			poolDebug:SetAttribute("StormVisibilityDecorEnable", profile.DecorativeVfxEnableDistance)
		end
	end
end)

task.spawn(function()
	task.wait(1.0)
	local report = renderer:verifySampler(48)
	poolDebug:SetAttribute("SamplerOk", report.ok == true)
	poolDebug:SetAttribute("SamplerMaxPosErr", report.maxPosErr or -1)
	poolDebug:SetAttribute("SamplerMaxNormalErr", report.maxNormalErr or -1)
	poolDebug:SetAttribute("SamplerMaxJErr", report.maxJErr or -1)
	if report.ok ~= true then
		warn("[StormOceanClient] sampler verification failed: " .. tostring(report.maxPosErr) .. " / " .. tostring(report.maxNormalErr))
	end
end)
