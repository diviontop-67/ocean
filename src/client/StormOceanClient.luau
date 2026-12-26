--!nonstrict
-- The explicit V1.2 place never starts this legacy gameplay owner.
if game:GetService("Workspace"):GetAttribute("TT_GameplayExperience") == "SubmarineV12" then return end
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

-- Publish initial camera immersion state immediately (before any WaitForChild
-- yields) so downstream consumers (UnderwaterClient, UnderwaterAudio,
-- UnderwaterVisibility, StormAudio) never observe nil. A nil
-- OceanCameraUnderwater used to be treated as underwater by UnderwaterClient.
Workspace:SetAttribute("OceanCameraUnderwater", false)
Workspace:SetAttribute("OceanCameraDepth", 0)
Workspace:SetAttribute("OceanCameraInCave", false)
Workspace:SetAttribute("StormIndoorFactor", 0)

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
local WaterLensDroplets = require(sharedFolder:WaitForChild("WaterLensDroplets", 10))

-- Coherent storm wind drift direction (+Z, toward the player) from shared config.
local stormWindAngle = tonumber(StormOceanConfig.WindDirection) or (math.pi * 0.5)
local stormWindDir = Vector3.new(math.cos(stormWindAngle), 0, math.sin(stormWindAngle))

local isMobile = (UserInputService.TouchEnabled and not UserInputService.KeyboardEnabled)
	or Workspace:GetAttribute("StormForceMobile") == true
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

-- Rock formation catalog: single source of truth for StormIslandMain + the 12
-- offshore outcrops (mirrored from StormOceanServer.buildRockWorld). Falls
-- back to StormOceanConfig.RockFormations if the catalog has not replicated.
local rockFormationCatalog = nil
do
	local ok, mod = pcall(function()
		return require(sharedFolder:WaitForChild("StormRockFormationCatalog", 5))
	end)
	if ok and type(mod) == "table" and type(mod.Formations) == "table" then
		rockFormationCatalog = mod.Formations
		poolDebug:SetAttribute("RockFormationCatalogCount", #mod.Formations)
	else
		poolDebug:SetAttribute("RockFormationCatalogCount", 0)
	end
end

-- ===========================================================================
-- Renderer
-- ===========================================================================
local overlayTemplate = ReplicatedStorage:FindFirstChild(StormOceanConfig.CausticOverlay.TemplateName)

-- Revision 4: pre-authored SurfaceAppearance templates configured in Studio
-- under ReplicatedStorage.TT_OceanLooks (sync_storm_ocean.sh). Missing
-- templates are reported honestly; V6 remains the fallback appearance.
local lookAppearanceTemplates = {}
local lookTemplatesFolder = ReplicatedStorage:FindFirstChild("TT_OceanLooks")
for _, lookId in ipairs({ "NorthAtlanticV6", "AbyssalGlass", "WindCombedSteel", "Caustic" }) do
	local template = lookTemplatesFolder ~= nil and lookTemplatesFolder:FindFirstChild(lookId) or nil
	if template ~= nil and template:IsA("SurfaceAppearance") then
		lookAppearanceTemplates[lookId] = template
	end
end
if lookAppearanceTemplates.NorthAtlanticV6 == nil and overlayTemplate ~= nil and overlayTemplate:IsA("SurfaceAppearance") then
	lookAppearanceTemplates.NorthAtlanticV6 = overlayTemplate
end

local lookTemplateCount = 0
for _ in pairs(lookAppearanceTemplates) do
	lookTemplateCount += 1
end
if poolDebug ~= nil then
	poolDebug:SetAttribute("OceanLookTemplates", lookTemplateCount)
end

local renderer = StormOceanRenderer.new(OceanWaves, StormOceanConfig, {
	mobile = isMobile,
	overlayAppearanceTemplate = overlayTemplate,
	lookAppearanceTemplates = lookAppearanceTemplates,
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
local GATE_TRANSITION_LENGTH = tonumber(GATE_FALLBACK_REGION.TransitionLength) or 20
local GATE_CAVE_WATER_Y = tonumber(GATE_FALLBACK_REGION.CaveWaterY) or 0
local GATE_CORRIDOR_HALF = tonumber(GATE_FALLBACK_REGION.CaveCorridorHalfWidth)
local GATE_CORRIDOR_OUTER = tonumber(GATE_FALLBACK_REGION.CaveCorridorOuterHalfWidth)
local GATE_CORRIDOR_LENGTH = tonumber(GATE_FALLBACK_REGION.CaveCorridorLength)
local samplerGateFromPart = false

-- Canonical gate state (single source of truth for sampler + renderer).
local gateState = {
	version = 0,
	cframe = nil,
	position = GATE_FALLBACK_POSITION,
	look = GATE_FALLBACK_LOOK,
	transitionLength = GATE_TRANSITION_LENGTH,
	caveWaterY = GATE_CAVE_WATER_Y,
	corridorHalfWidth = GATE_CORRIDOR_HALF,
	corridorOuterHalfWidth = GATE_CORRIDOR_OUTER,
	corridorLength = GATE_CORRIDOR_LENGTH,
	fromPart = false,
	part = nil,
}
local gateResolverStopped = false
local gateRootConnections = {}
local gatePartConnections = {}

local function disconnectGateList(list)
	for i = #list, 1, -1 do
		local conn = list[i]
		if conn ~= nil then
			pcall(function()
				conn:Disconnect()
			end)
			list[i] = nil
		end
	end
end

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

local function readCanonicalGate()
	local part = findGatePart()
	if part ~= nil then
		local cf = part.CFrame
		local look = cf.LookVector
		if look.Magnitude > 1e-6 then
			look = look.Unit
		else
			look = GATE_FALLBACK_LOOK
		end
		return {
			part = part,
			cframe = cf,
			position = cf.Position,
			look = look,
			transitionLength = GATE_TRANSITION_LENGTH,
			caveWaterY = GATE_CAVE_WATER_Y,
			corridorHalfWidth = GATE_CORRIDOR_HALF,
			corridorOuterHalfWidth = GATE_CORRIDOR_OUTER,
			corridorLength = GATE_CORRIDOR_LENGTH,
			fromPart = true,
		}
	end
	-- Fallback: StormOceanConfig.OceanRegion contract constants.
	local region = StormOceanConfig.OceanRegion or {}
	return {
		part = nil,
		cframe = nil,
		position = region.GatePosition or GATE_FALLBACK_POSITION,
		look = region.GateLook or GATE_FALLBACK_LOOK,
		transitionLength = tonumber(region.TransitionLength) or GATE_TRANSITION_LENGTH,
		caveWaterY = tonumber(region.CaveWaterY) or GATE_CAVE_WATER_Y,
		corridorHalfWidth = tonumber(region.CaveCorridorHalfWidth),
		corridorOuterHalfWidth = tonumber(region.CaveCorridorOuterHalfWidth),
		corridorLength = tonumber(region.CaveCorridorLength),
		fromPart = false,
	}
end

local function configureWaterSampler()
	local ws = renderer:getWaveSet() or waveSet
	if ws == nil then
		return false
	end
	local options = {
		waveSet = ws,
		caveWaterY = gateState.caveWaterY,
		transitionLength = gateState.transitionLength,
		meanWaterLevel = 0,
		currentVelocity = WaterSurfaceSampler.getCurrentVelocity(),
		corridorHalfWidth = gateState.corridorHalfWidth,
		corridorOuterHalfWidth = gateState.corridorOuterHalfWidth,
		corridorLength = gateState.corridorLength,
	}
	if gateState.cframe ~= nil then
		options.gateCFrame = gateState.cframe
	else
		options.gatePosition = gateState.position
		options.gateLook = gateState.look
	end
	WaterSurfaceSampler.configure(options)
	samplerGateFromPart = gateState.fromPart
	-- Keep the renderer's region block in lockstep with the canonical gate.
	if renderer ~= nil then
		pcall(function()
			renderer.Region = {
				Position = gateState.position,
				Look = gateState.look,
				Transition = gateState.transitionLength,
				CaveWaterY = gateState.caveWaterY,
				FromPart = gateState.fromPart,
				CorridorHalfWidth = gateState.corridorHalfWidth,
				CorridorOuterHalfWidth = gateState.corridorOuterHalfWidth,
				CorridorLength = gateState.corridorLength,
			}
		end)
	end
	return true
end

local refreshCanonicalGate

local function watchGatePart(part)
	disconnectGateList(gatePartConnections)
	if part == nil or gateResolverStopped then
		return
	end
	local function onPartChanged()
		refreshCanonicalGate(false)
	end
	gatePartConnections[#gatePartConnections + 1] = part:GetPropertyChangedSignal("CFrame"):Connect(onPartChanged)
	gatePartConnections[#gatePartConnections + 1] = part:GetPropertyChangedSignal("Size"):Connect(onPartChanged)
	gatePartConnections[#gatePartConnections + 1] = part:GetPropertyChangedSignal("Parent"):Connect(onPartChanged)
	gatePartConnections[#gatePartConnections + 1] = part.AncestryChanged:Connect(onPartChanged)
end

refreshCanonicalGate = function(force)
	if gateResolverStopped then
		return false
	end
	local nextGate = readCanonicalGate()
	local changed = force == true
		or gateState.fromPart ~= nextGate.fromPart
		or (gateState.position - nextGate.position).Magnitude > 1e-4
		or (gateState.look - nextGate.look).Magnitude > 1e-5
		or math.abs(gateState.transitionLength - nextGate.transitionLength) > 1e-6
		or math.abs(gateState.caveWaterY - nextGate.caveWaterY) > 1e-6
		or gateState.cframe ~= nextGate.cframe
		or gateState.part ~= nextGate.part
	if nextGate.part ~= gateState.part then
		gateState.part = nextGate.part
		watchGatePart(nextGate.part)
	end
	if not changed then
		return false
	end
	gateState.cframe = nextGate.cframe
	gateState.position = nextGate.position
	gateState.look = nextGate.look
	gateState.transitionLength = nextGate.transitionLength
	gateState.caveWaterY = nextGate.caveWaterY
	gateState.corridorHalfWidth = nextGate.corridorHalfWidth
	gateState.corridorOuterHalfWidth = nextGate.corridorOuterHalfWidth
	gateState.corridorLength = nextGate.corridorLength
	gateState.fromPart = nextGate.fromPart
	gateState.version += 1
	configureWaterSampler()
	if poolDebug ~= nil then
		poolDebug:SetAttribute("GateVersion", gateState.version)
		poolDebug:SetAttribute("GateSource", if gateState.fromPart then "WaterfallGatePlane" else "Fallback")
		poolDebug:SetAttribute("GatePosition", gateState.position)
		poolDebug:SetAttribute("GateLook", gateState.look)
		poolDebug:SetAttribute("GateTransitionLength", gateState.transitionLength)
		poolDebug:SetAttribute("GateCaveWaterY", gateState.caveWaterY)
	end
	return true
end

local function stopGateResolver()
	if gateResolverStopped then
		return
	end
	gateResolverStopped = true
	disconnectGateList(gateRootConnections)
	disconnectGateList(gatePartConnections)
	gateState.part = nil
end

-- Persistent listeners: streamed-in/removed gate part, CFrame/Size/Ancestry.
refreshCanonicalGate(true)
gateRootConnections[#gateRootConnections + 1] = Workspace.DescendantAdded:Connect(function(inst)
	if gateResolverStopped then
		return
	end
	if inst ~= nil and inst.Name == "WaterfallGatePlane" then
		refreshCanonicalGate(false)
	end
end)
gateRootConnections[#gateRootConnections + 1] = Workspace.DescendantRemoving:Connect(function(inst)
	if gateResolverStopped then
		return
	end
	if inst ~= nil and inst.Name == "WaterfallGatePlane" then
		-- Re-resolve after the removal has actually completed.
		task.defer(function()
			refreshCanonicalGate(false)
		end)
	end
end)
pcall(function()
	game:BindToClose(function()
		stopGateResolver()
	end)
end)
if player ~= nil then
	pcall(function()
		player.AncestryChanged:Connect(function(_, parent)
			if parent == nil then
				stopGateResolver()
			end
		end)
	end)
end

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
-- Canonical world-state mirror (Part XII): single client view of the server's
-- session/seed/epoch/weather/revision timeline. The mirror connects first,
-- requests a snapshot, fails closed until the session is confirmed, and drives
-- local ocean reconstruction from authoritative inputs only (no mesh stream).
-- ===========================================================================
local worldStateMirror = nil
local function startWorldStateMirror()
	if worldStateMirror ~= nil then
		return
	end
	local okMod, MirrorMod = pcall(function()
		return require(sharedFolder:WaitForChild("WorldStateMirror", 10))
	end)
	if not okMod or type(MirrorMod) ~= "table" or type(MirrorMod.new) ~= "function" then
		if poolDebug ~= nil then
			poolDebug:SetAttribute("WorldStateMirrorAvailable", false)
		end
		return
	end
	local tide = ReplicatedStorage:FindFirstChild("TempestTide")
	local remotes = tide ~= nil and tide:FindFirstChild("Remotes") or nil
	if remotes == nil then
		if poolDebug ~= nil then
			poolDebug:SetAttribute("WorldStateMirrorAvailable", false)
		end
		return
	end
	local snapRemote = remotes:FindFirstChild("WorldStateSnapshot")
	local changedRemote = remotes:FindFirstChild("WorldStateChanged")
	local requestRemote = remotes:FindFirstChild("WorldStateSnapshotRequest")
	local eventRemote = remotes:FindFirstChild("WorldEventScheduled")
	if snapRemote == nil or changedRemote == nil or requestRemote == nil then
		if poolDebug ~= nil then
			poolDebug:SetAttribute("WorldStateMirrorAvailable", false)
		end
		return
	end
	local function applyAuthoritativeOcean(state)
		local ocean = if type(state) == "table" then state.Ocean else nil
		if type(ocean) ~= "table" then
			return
		end
		local applied = false
		if type(renderer.applyOceanIdentity) == "function" then
			local okApply = pcall(function()
				renderer:applyOceanIdentity(ocean)
			end)
			applied = okApply
		end
		local ws = renderer:getWaveSet() or waveSet
		if ws ~= nil then
			waveSet = ws
			pcall(configureWaterSampler)
			if heroVfx ~= nil and heroVfx.WaveSet ~= nil then
				heroVfx.WaveSet = waveSet
			end
			if shoreVfx ~= nil and type(shoreVfx.setWaveSet) == "function" then
				pcall(function() shoreVfx:setWaveSet(waveSet) end)
			end
			if foamVfx ~= nil and type(foamVfx.setWaveSet) == "function" then
				pcall(function() foamVfx:setWaveSet(waveSet) end)
			end
		end
		if poolDebug ~= nil then
			pcall(function()
				poolDebug:SetAttribute("OceanCanonicalSeed", ocean.Seed)
				poolDebug:SetAttribute("OceanCanonicalEpoch", ocean.Epoch)
				poolDebug:SetAttribute("OceanCanonicalPreset", ocean.Preset)
				poolDebug:SetAttribute("OceanCanonicalPresetRevision", ocean.PresetRevision)
				poolDebug:SetAttribute("OceanCanonicalConfigVersion", ocean.ConfigVersion)
				poolDebug:SetAttribute("OceanCanonicalIdentityApplied", applied)
			end)
		end
	end
	local okNew, mirror = pcall(function()
		return MirrorMod.new({
			snapshotRemote = snapRemote,
			changedRemote = changedRemote,
			requestRemote = requestRemote,
			eventRemote = eventRemote,
			onStateChanged = function(state)
				if type(state) ~= "table" then
					return
				end
				applyAuthoritativeOcean(state)
				-- Server authority confirmed: prevent the weather client from
				-- falling back to an independent random cycle.
				if weatherDirector ~= nil then
					if type(weatherDirector._syncFromAttributes) == "function" then
						pcall(function()
							weatherDirector:_syncFromAttributes()
						end)
					end
					weatherDirector._serverAuthoritative = true
				end
				if poolDebug ~= nil then
					pcall(function()
						poolDebug:SetAttribute("WorldStateMirrorReady", true)
						poolDebug:SetAttribute("WorldStateRevision", worldStateMirror ~= nil and worldStateMirror:getRevision() or nil)
						poolDebug:SetAttribute("WorldStateSessionId", worldStateMirror ~= nil and worldStateMirror:getSessionId() or nil)
					end)
				end
			end,
			onScheduledEvent = function(event)
				if poolDebug ~= nil then
					pcall(function()
						poolDebug:SetAttribute("WorldEventScheduledLastId", event.EventId)
						poolDebug:SetAttribute("WorldEventScheduledLastType", event.Type)
						poolDebug:SetAttribute("WorldEventScheduledLastStart", event.StartTime)
					end)
				end
			end,
		})
	end)
	if not okNew or mirror == nil then
		if poolDebug ~= nil then
			poolDebug:SetAttribute("WorldStateMirrorAvailable", false)
		end
		return
	end
	worldStateMirror = mirror
	pcall(function()
		mirror:start()
	end)
	if poolDebug ~= nil then
		poolDebug:SetAttribute("WorldStateMirrorAvailable", true)
	end
end

-- Optional hero reflection prototype (feature-flagged `OceanHeroReflections`,
-- fail-safe environment/specular fallback only; never creates ViewportFrames
-- or broken mirror geometry). Disabled by default.
local oceanReflectionController = nil
local function startOceanReflectionController()
	if oceanReflectionController ~= nil then
		return
	end
	local okMod, Mod = pcall(function()
		return require(sharedFolder:WaitForChild("OceanReflectionController", 8))
	end)
	if not okMod or type(Mod) ~= "table" or type(Mod.new) ~= "function" then
		return
	end
	local okNew, instance = pcall(function()
		return Mod.new({
			player = player,
			workspace = Workspace,
			waveSampler = WaterSurfaceSampler,
			renderer = renderer,
		})
	end)
	if okNew and instance ~= nil and type(instance.start) == "function" then
		local okStart, status = pcall(function()
			return instance:start()
		end)
		if okStart then
			oceanReflectionController = instance
			if poolDebug ~= nil then
				pcall(function()
					poolDebug:SetAttribute("OceanReflectionPrototype", tostring(status))
				end)
			end
		end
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
	startWorldStateMirror()
	startOceanReflectionController()
	startVisibilityOptimizations()
end

-- ===========================================================================
-- Server-relayed calm / normal / stormy preset switching
-- ===========================================================================
local function applyOceanPreset(presetName)
	if type(presetName) ~= "string" or presetName == "" then
		return
	end
	-- Legacy server-relayed preset is a Studio debug path. Never bounce a
	-- received broadcast back into StormWeatherDirector: the director owns the
	-- shared stage timeline and clients mirror it without mutating authority.
	-- Apply only local visual ocean presentation for the requested preset.
	renderer:setPreset(presetName)
	local ws = renderer:getWaveSet()
	if ws ~= nil then
		waveSet = ws
	end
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
				rockFormations = rockFormationCatalog or StormOceanConfig.RockFormations or {},
				windDirection = stormWindDir,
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
				rockFormations = rockFormationCatalog or StormOceanConfig.RockFormations or {},
				windDirection = stormWindDir,
				mobile = isMobile,
				waterSampler = WaterSurfaceSampler,
			})
			foamVfx:start()
			-- Look-specific foam patch opacity/spawn multipliers (Abyssal Glass,
			-- Wind-Combed Steel, NorthAtlantic V6). Synced to renderer look.
			local function applyFoamLookStyle()
				if foamVfx == nil or type(foamVfx.setLookStyle) ~= "function" then
					return
				end
				local lookId = Workspace:GetAttribute("OceanLookActive")
				if type(lookId) ~= "string" or lookId == "" then
					lookId = "NorthAtlanticV6"
				end
				pcall(function()
					foamVfx:setLookStyle(lookId)
				end)
			end
			applyFoamLookStyle()
			pcall(function()
				Workspace:GetAttributeChangedSignal("OceanLookActive"):Connect(applyFoamLookStyle)
			end)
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
				windDirection = stormWindDir,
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
-- Single wake owner contract (visuals overhaul): ShipWakeController owns the
-- active textured stern wake and bow/side spray. Keep the legacy adapter module
-- available as a fallback, but do not start it alongside ShipWakeController.
local ENABLE_LEGACY_BOAT_VFX = false
local boatVfx = nil
if ENABLE_LEGACY_BOAT_VFX then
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

local TINT_ON = {
	Brightness = 0.06,
	Contrast = 0.08,
	Saturation = 0.06,
	TintColor = Color3.fromRGB(132, 176, 198),
}
local TINT_OFF_COLOR = Color3.fromRGB(255, 255, 255)
local UNDERWATER_HYSTERESIS = {
	enterDepth = 0.25, -- enter when camera below surface - 0.25
	exitDepth = 0.12, -- exit when camera above surface + 0.12
	hold = 0.10, -- hold candidate state for 0.10s
	FadeRate = 6.0, -- tint smoothing speed (1/s)
	BubbleFadeTime = 0.35, -- BubbleVfx smooth fade-out/in duration
}
local underwaterState = {
	underwater = false,
	pendingTarget = nil,
	pendingTime = 0,
	hold = UNDERWATER_HYSTERESIS.hold,
	enterDepth = UNDERWATER_HYSTERESIS.enterDepth,
	exitDepth = UNDERWATER_HYSTERESIS.exitDepth,
}
local tintAlpha = 0
local cameraDepth = 0
local cameraDepthPublished = 0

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
	cc.Brightness = 0
	cc.Contrast = 0
	cc.Saturation = 0
	cc.TintColor = TINT_OFF_COLOR
	cc.Enabled = false
	cc.Parent = cam
	tintEffect = cc
	return cc
end

local function applyTintAlpha(alpha)
	local cc = tintEffect
	if cc == nil or cc.Parent == nil then
		return
	end
	if Workspace:GetAttribute("OceanDebugColorCorrection") == false then
		cc.Enabled = false
		return
	end
	alpha = math.clamp(alpha, 0, 1)
	cc.Brightness = TINT_ON.Brightness * alpha
	cc.Contrast = TINT_ON.Contrast * alpha
	cc.Saturation = TINT_ON.Saturation * alpha
	cc.TintColor = TINT_OFF_COLOR:Lerp(TINT_ON.TintColor, alpha)
	if alpha <= 0.002 then
		cc.Enabled = false
	else
		cc.Enabled = true
	end
end

local function setUnderwaterState(isUnder)
	if isUnder == underwater then
		return
	end
	underwater = isUnder
	Workspace:SetAttribute("OceanCameraUnderwater", isUnder)
	if bubbleVfx ~= nil then
		pcall(function()
			bubbleVfx:setUnderwater(isUnder, UNDERWATER_HYSTERESIS.BubbleFadeTime)
		end)
		if isUnder then
			-- Entry burst: small camera-space pop, pooled emitter (no GUI).
			pcall(function()
				bubbleVfx:emitBurst(nil, 7)
			end)
		end
	end
	if stormSpray ~= nil then
		stormSpray:setUnderwater(isUnder)
	end
	if foamVfx ~= nil then
		foamVfx:setUnderwater(isUnder)
	end
	if bubbleLight ~= nil and isUnder then
		bubbleLight.Enabled = true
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

local function updateUnderwater(now, cam, dt)
	if cam == nil then
		return
	end
	local step = math.clamp(tonumber(dt) or 0, 0, 0.1)
	local camPos = cam.CFrame.Position
	local surf = surfaceYAt(camPos.X, camPos.Z, now)
	local isUnder, depth = WaterLensDroplets.stepUnderwaterHysteresis(underwaterState, surf, camPos.Y, step)
	cameraDepth = depth
	if math.abs(cameraDepth - cameraDepthPublished) > 0.005 or isUnder ~= underwater then
		cameraDepthPublished = cameraDepth
		Workspace:SetAttribute("OceanCameraDepth", cameraDepth)
	end
	setUnderwaterState(isUnder)
	if tintEffect == nil or tintEffect.Parent ~= cam then
		ensureTint(cam)
	end
	-- Smooth tint fade (no chatter; ColorCorrection stays the single instance).
	local targetAlpha = if underwater then 1 else 0
	local k = 1 - math.exp(-UNDERWATER_HYSTERESIS.FadeRate * step)
	tintAlpha += (targetAlpha - tintAlpha) * k
	if math.abs(tintAlpha - targetAlpha) < 0.003 then
		tintAlpha = targetAlpha
	end
	applyTintAlpha(tintAlpha)
	if bubbleLight ~= nil then
		local shouldLight = underwater or tintAlpha > 0.02
		if bubbleLight.Enabled ~= shouldLight then
			bubbleLight.Enabled = shouldLight
		end
		if shouldLight then
			bubbleLight.Brightness = 2.2 * math.clamp(0.55 + 0.45 * tintAlpha, 0, 1)
		end
	end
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
-- Immersion environment: cave indoor probe, underwater/tint feed, 8 Hz
-- snapshot to lens / StormAudio / StormFoley, surface splash events
-- ===========================================================================
local ENV_INTERVAL = 0.125 -- 8 Hz snapshot (contract: 5-10 Hz)
local envAccum = 0
local indoorFactor = 0
local indoorPublished = nil
local cavePublished = false
local foleyEnvRef = nil
local foleyEnvIndoors = nil
local stormAudioModule = nil
local stormAudioRef = nil
-- VFX wind handoff state (heading change threshold: 3 degrees).
local VFX_WIND_DOT_THRESHOLD = math.cos(math.rad(3))
local lastVfxWindX, lastVfxWindZ = nil, nil

local function getTunnelInfo()
	local tun = Workspace:FindFirstChild("Tunnel")
	if tun == nil then
		return nil
	end
	local origin = tun:GetAttribute("TunnelOrigin")
	if typeof(origin) ~= "Vector3" then
		local gatePos = tun:GetAttribute("GatePosition")
		if typeof(gatePos) == "Vector3" then
			local portalZ = tonumber(tun:GetAttribute("PortalZ"))
			if portalZ ~= nil then
				origin = Vector3.new(gatePos.X, gatePos.Y, gatePos.Z - portalZ)
			else
				origin = Vector3.new(gatePos.X, gatePos.Y, gatePos.Z + (tonumber(tun:GetAttribute("TunnelLength")) or 200))
			end
		end
	end
	if typeof(origin) ~= "Vector3" then
		return nil
	end
	local length = tonumber(tun:GetAttribute("TunnelLength")) or 200
	local clearWidth = tonumber(tun:GetAttribute("TunnelClearWidth"))
		or tonumber(tun:GetAttribute("RequiredClearWidth"))
		or (tonumber(tun:GetAttribute("PortalHalfWidth")) or 30) * 2
	local clearHeight = tonumber(tun:GetAttribute("TunnelClearHeight"))
		or tonumber(tun:GetAttribute("RequiredClearHeight"))
		or tonumber(tun:GetAttribute("PortalHeight"))
		or 58
	return {
		model = tun,
		origin = origin,
		length = length,
		clearWidth = clearWidth,
		clearHeight = clearHeight,
		axis = tun:GetAttribute("TunnelAxis") or "-Z",
	}
end

local function updateIndoor(now, cam, dt)
	local target = 0
	if cam ~= nil then
		local info = getTunnelInfo()
		if info ~= nil then
			target = WaterLensDroplets.computeIndoorFactor(cam.CFrame.Position, info)
		end
	end
	local step = math.clamp(tonumber(dt) or 0, 0, 0.1)
	local k = 1 - math.exp(-3.5 * step)
	indoorFactor = math.clamp(indoorFactor + (target - indoorFactor) * k, 0, 1)
	if math.abs(indoorFactor - target) < 0.003 then
		indoorFactor = target
	end
	if indoorPublished == nil or math.abs(indoorFactor - indoorPublished) > 0.004 then
		indoorPublished = indoorFactor
		Workspace:SetAttribute("StormIndoorFactor", indoorFactor)
	end
	local indoors = indoorFactor > 0.5
	if indoors ~= cavePublished then
		cavePublished = indoors
		Workspace:SetAttribute("OceanCameraInCave", indoors)
	end
	local foley = stormFoley
	if foley ~= nil and type(foley.setEnvironment) == "function" then
		if foleyEnvRef ~= foley or foleyEnvIndoors ~= indoors then
			foleyEnvRef = foley
			foleyEnvIndoors = indoors
			pcall(function()
				foley:setEnvironment(indoors, if indoors then "Tunnel" else nil)
			end)
		end
	end
end

-- Resolve the active StormAudio controller exposed by AudioAgent's module.
local function resolveStormAudio()
	if stormAudioRef ~= nil then
		return stormAudioRef
	end
	if stormAudioModule == nil then
		local mod = sharedFolder:FindFirstChild("StormAudio")
		if mod == nil or not mod:IsA("ModuleScript") then
			return nil
		end
		local ok, res = pcall(require, mod)
		if not ok or type(res) ~= "table" then
			return nil
		end
		stormAudioModule = res
	end
	local m = stormAudioModule
	local getter = m.getActiveInstance or m.GetActiveInstance or m.getActive
	if type(getter) == "function" then
		local ok, inst = pcall(getter)
		if ok and type(inst) == "table" and type(inst.setEnvironment) == "function" then
			stormAudioRef = inst
			return inst
		end
	end
	for _, key in ipairs({ "_activeInstance", "ActiveInstance", "CurrentInstance", "activeInstance" }) do
		local inst = m[key]
		if type(inst) == "table" and type(inst.setEnvironment) == "function" then
			stormAudioRef = inst
			return inst
		end
	end
	if type(m.setEnvironment) == "function" then
		-- Module-table facade to the active StormAudio instance.
		return m
	end
	return nil
end

local function readEnvironment()
	local rawFactor = Workspace:GetAttribute("StormRainFactor")
	if type(rawFactor) ~= "number" then
		rawFactor = Workspace:GetAttribute("StormRainCycleFactor")
	end
	local intensity = Workspace:GetAttribute("StormWeatherRainIntensity")
	if type(intensity) ~= "number" then
		intensity = Workspace:GetAttribute("StormRainIntensity")
	end
	if type(intensity) ~= "number" then
		intensity = if type(rawFactor) == "number" then 1.0 else 0.0
	end
	if type(rawFactor) ~= "number" then
		rawFactor = math.clamp(intensity / 1.7, 0, 1)
	end
	local wind = nil
	local okWind, gw = pcall(function()
		return Workspace.GlobalWind
	end)
	if okWind and typeof(gw) == "Vector3" and gw.Magnitude > 1e-3 then
		wind = gw
	else
		local wx = Workspace:GetAttribute("StormWindX")
		local wy = Workspace:GetAttribute("StormWindY")
		local wz = Workspace:GetAttribute("StormWindZ")
		if type(wx) == "number" and type(wz) == "number" then
			wind = Vector3.new(wx, tonumber(wy) or 0, wz)
		else
			local angle = Workspace:GetAttribute("StormWindDir")
			if type(angle) ~= "number" then
				angle = tonumber(StormOceanConfig.WindDirection)
			end
			local speed = Workspace:GetAttribute("StormWindSpeed")
			if type(speed) ~= "number" then
				speed = tonumber(StormOceanConfig.WindSpeed) or 0
			end
			if angle ~= nil then
				wind = Vector3.new(math.cos(angle) * speed, 0, math.sin(angle) * speed)
			else
				wind = Vector3.new(0, 0, 0)
			end
		end
	end
	local shelterAttr = Workspace:GetAttribute("StormShelterFactor")
	local shelter = math.max(indoorFactor, if type(shelterAttr) == "number" then math.clamp(shelterAttr, 0, 1) else 0)
	return {
		rainFactor = math.clamp(tonumber(rawFactor) or 0, 0, 1),
		rainIntensity = math.clamp(tonumber(intensity) or 0, 0, 3),
		shelter = math.clamp(shelter, 0, 1),
		underwater = underwater,
		wind = wind,
	}
end

local function runEnvironmentSnapshot()
	local env = readEnvironment()
	if WaterLensDroplets ~= nil then
		WaterLensDroplets.setEnvironment(env)
	end
	-- Wind heading handoff to ocean VFX on the same 8 Hz snapshot (no second
	-- weather loop). Only call setters when the normalized GlobalWind heading
	-- changes by >= 3 degrees; each VFX module smooths over ~1-3 s itself.
	if typeof(env.wind) == "Vector3" then
		local wx, wz = env.wind.X, env.wind.Z
		local wmag = math.sqrt(wx * wx + wz * wz)
		if wmag > 1e-3 then
			local nx, nz = wx / wmag, wz / wmag
			local lastX, lastZ = lastVfxWindX, lastVfxWindZ
			if lastX == nil or (nx * lastX + nz * lastZ) < VFX_WIND_DOT_THRESHOLD then
				lastVfxWindX, lastVfxWindZ = nx, nz
				local windVec = Vector3.new(nx, 0, nz)
				if type(renderer) == "table" and type(renderer.setWindDirection) == "function" then
					pcall(function() renderer:setWindDirection(windVec) end)
				end
				if foamVfx ~= nil and type(foamVfx.setWindDirection) == "function" then
					pcall(function() foamVfx:setWindDirection(windVec) end)
				end
				if stormSpray ~= nil and type(stormSpray.setWindDirection) == "function" then
					pcall(function() stormSpray:setWindDirection(windVec) end)
				end
				if shoreVfx ~= nil and type(shoreVfx.setWindDirection) == "function" then
					pcall(function() shoreVfx:setWindDirection(windVec) end)
				end
			end
		end
	end
	local audio = resolveStormAudio()
	if audio ~= nil and type(audio.setEnvironment) == "function" then
		local exposure = WaterLensDroplets.computeExposure(env.rainFactor, env.rainIntensity, 0, env.underwater)
		pcall(function()
			audio:setEnvironment({
				underwater = env.underwater,
				indoorFactor = indoorFactor,
				rainExposure = exposure,
				intensity = env.rainIntensity,
			})
		end)
	end
end

-- ===========================================================================
-- Voyage handoff from the title menu (ReplicatedFirst.HandoffSignals)
-- ===========================================================================
local oceanLookLab = nil
local function startOceanLookLab()
	if oceanLookLab ~= nil then
		return
	end
	local ok, mod = pcall(function()
		return require(sharedFolder:WaitForChild("OceanLookComparisonController", 8))
	end)
	if not ok or type(mod) ~= "table" or type(mod.new) ~= "function" then
		poolDebug:SetAttribute("OceanLookLabAvailable", false)
		return
	end
	local playerGui = if player ~= nil then player:WaitForChild("PlayerGui", 10) else nil
	local okNew, instance = pcall(function()
		return mod.new({
			renderer = renderer,
			playerGui = playerGui,
			getWeatherDirector = function()
				return weatherDirector
			end,
			forceEnabled = Workspace:GetAttribute("EnableOceanLookLab") == true,
		})
	end)
	if not okNew or instance == nil or type(instance.start) ~= "function" then
		poolDebug:SetAttribute("OceanLookLabAvailable", false)
		warn("[StormOceanClient] OceanLookComparisonController failed: " .. tostring(instance))
		return
	end
	local okStart, err = pcall(function()
		instance:start()
	end)
	if okStart then
		oceanLookLab = instance
		poolDebug:SetAttribute("OceanLookLabAvailable", true)
	else
		warn("[StormOceanClient] OceanLookComparisonController start failed: " .. tostring(err))
	end
end

local surfaceLife = nil
local function startSurfaceLife()
	if surfaceLife ~= nil then
		return
	end
	local ok, mod = pcall(function()
		return require(sharedFolder:WaitForChild("SurfaceLifeDirector", 8))
	end)
	if not ok or type(mod) ~= "table" or type(mod.new) ~= "function" then
		poolDebug:SetAttribute("SurfaceLifeAvailable", false)
		return
	end
	local okNew, instance = pcall(function()
		return mod.new({
			quality = quality,
			mobile = isMobile,
		})
	end)
	if not okNew or instance == nil or type(instance.start) ~= "function" then
		poolDebug:SetAttribute("SurfaceLifeAvailable", false)
		warn("[StormOceanClient] SurfaceLifeDirector failed: " .. tostring(instance))
		return
	end
	local okStart, err = pcall(function()
		instance:start()
	end)
	if okStart then
		surfaceLife = instance
		poolDebug:SetAttribute("SurfaceLifeAvailable", true)
	else
		warn("[StormOceanClient] SurfaceLifeDirector start failed: " .. tostring(err))
		poolDebug:SetAttribute("SurfaceLifeAvailable", false)
	end
end

-- Direct gameplay boot (no ReplicatedFirst menu gate): onVoyageStarted is
-- never invoked, so start the post-handoff-only directors here once.
if gameplayActive then
	startOceanLookLab()
	startSurfaceLife()
end

local function onVoyageStarted()
	if gameplayActive then
		return
	end
	gameplayActive = true
	renderer.Paused = false
	Workspace:SetAttribute("StormMenuActive", false)
	startStormWeather()
	startWeatherDirector()
	startWorldStateMirror()
	startOceanReflectionController()
	startOceanLookLab()
	startSurfaceLife()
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
local debugState = { key = "", particlesOff = false, savedSpec = nil, weatherPaused = false, ccOff = false, ccSaved = nil }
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
	local probes = Workspace:GetAttribute("OceanDebugProxies") == true
	local specular = Workspace:GetAttribute("OceanDebugSpecular") ~= false
	local colorCorrection = Workspace:GetAttribute("OceanDebugColorCorrection") ~= false
	local revealHidden = isRevealHidden()
	local key = table.concat({
		tostring(albedo), tostring(normal), tostring(roughness), tostring(overlays),
		tostring(foam), tostring(particles), tostring(reflections), tostring(waveGeo),
		tostring(rocks), tostring(obstacle), tostring(proxies), tostring(revealHidden),
		tostring(specular), tostring(colorCorrection),
	}, "|")
	if key == debugState.key then
		return
	end
	debugState.key = key
	local lod = renderer.LODs and renderer.LODs[1]
	-- SurfaceAppearance maps are pre-authored per look template in Studio and
	-- most map properties are not script-writable at runtime. Debug toggles
	-- only hide/show geometry/material flags; they never rewrite the active
	-- template's ColorMap/NormalMap/RoughnessMap.
	renderer.DebugFoam = foam
	renderer.DebugFoamField = foam
	renderer.DebugOverlays = overlays
	renderer.DebugWaveGeometry = waveGeo
	renderer.DebugObstacleInteraction = obstacle
	renderer.DebugSpecular = specular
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
	-- Material A/B isolation: OceanDebugColorCorrection=false disables every
	-- ColorCorrectionEffect (Lighting storm grade + camera tint) without
	-- changing the weather owner's values, and restores them on re-enable.
	if not colorCorrection then
		if not debugState.ccOff then
			debugState.ccOff = true
			debugState.ccSaved = {}
			local function capture(root)
				if root == nil then
					return
				end
				for _, d in ipairs(root:GetDescendants()) do
					if d:IsA("ColorCorrectionEffect") then
						table.insert(debugState.ccSaved, { inst = d, enabled = d.Enabled })
						d.Enabled = false
					end
				end
			end
			capture(light)
			capture(Workspace.CurrentCamera)
		end
	elseif debugState.ccOff then
		for _, saved in ipairs(debugState.ccSaved or {}) do
			if saved.inst ~= nil and saved.inst.Parent ~= nil then
				pcall(function()
					saved.inst.Enabled = saved.enabled
				end)
			end
		end
		debugState.ccOff = false
		debugState.ccSaved = nil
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

-- Typed ocean-event producer (Part IX/XIV): samples a handful of points near
-- ship/camera and forwards only meaningful breaking/compression events to all
-- existing consumers (foam/shore/spray/foley). Consumers own their bounded
-- queues; the throttle caps global bursts so this never becomes a second VFX
-- or audio scheduler.
local oceanEventsModule = nil
do
	local okEv, mod = pcall(function()
		return require(sharedFolder:WaitForChild("OceanWaveEvents", 5))
	end)
	if okEv and type(mod) == "table" then
		oceanEventsModule = mod
	end
end
local oceanEventSequence = 0
local oceanEventAccum = 0
local oceanEventThrottle = nil
if oceanEventsModule ~= nil and type(oceanEventsModule.newThrottle) == "function" then
	local okTh, throttle = pcall(oceanEventsModule.newThrottle, {
		perKeyCooldown = 0.25,
		maxPerKindPerSecond = 6,
		maxActivePerKind = 3,
		maxActiveWindow = 0.35,
	})
	if okTh then
		oceanEventThrottle = throttle
	end
end
local oceanEventScratch = {}

local function dispatchOceanEvent(event)
	if type(event) ~= "table" then
		return
	end
	local targets = { foamVfx, shoreVfx, stormSpray, stormFoley }
	for i = 1, #targets do
		local target = targets[i]
		if target ~= nil then
			if type(target.submitOceanEvent) == "function" then
				pcall(function()
					target:submitOceanEvent(event)
				end)
			elseif type(target.consumeOceanEvent) == "function" then
				pcall(function()
					target:consumeOceanEvent(event)
				end)
			end
		end
	end
end

local function produceOceanEvents(now, dt, cam)
	if oceanEventsModule == nil or not gameplayActive then
		return
	end
	if Workspace:GetAttribute("OceanDebugPauseSpray") == true then
		return
	end
	oceanEventAccum += math.clamp(tonumber(dt) or 0, 0, 0.25)
	if oceanEventAccum < 0.12 then
		return
	end
	oceanEventAccum %= 0.12
	local currentWaveSet = renderer:getWaveSet() or waveSet
	if currentWaveSet == nil then
		return
	end
	local shipRoot = root
	local basePos = if shipRoot ~= nil and shipRoot.Parent ~= nil
		then shipRoot.Position
		elseif cam ~= nil then cam.CFrame.Position - Vector3.new(0, 4, 0)
		else Vector3.zero
	local forward = if cam ~= nil then Vector3.new(cam.CFrame.LookVector.X, 0, cam.CFrame.LookVector.Z) else Vector3.new(0, 0, -1)
	if forward.Magnitude < 1e-3 then forward = Vector3.new(0, 0, -1) else forward = forward.Unit end
	local right = Vector3.new(-forward.Z, 0, forward.X)
	local offsets = {
		Vector3.new(0, 0, 0),
		forward * 16,
		-forward * 14,
		right * 15,
		-right * 15,
		forward * 30 + right * 12,
	}
	local emitted = 0
	for i = 1, #offsets do
		if emitted >= 2 then
			break
		end
		local p = basePos + offsets[i]
		local sample = WaterSurfaceSampler.sample(Vector3.new(p.X, 0, p.Z), now, oceanEventScratch)
		if type(sample) == "table" and sample.Valid ~= false then
			local breaking = math.clamp(tonumber(sample.Breaking) or 0, 0, 1)
			local compression = math.clamp(tonumber(sample.Compression) or 0, 0, 1)
			local foamMask = math.clamp(tonumber(sample.FoamMask) or 0, 0, 1)
			local score = math.max(breaking, compression * 0.85, foamMask * 0.7)
			if score >= 0.52 then
				oceanEventSequence += 1
				local waterVel = sample.Velocity
				if typeof(waterVel) ~= "Vector3" then
					waterVel = Vector3.zero
				end
				local height = tonumber(sample.Height) or 0
				local normal = sample.Normal
				if typeof(normal) ~= "Vector3" then
					normal = Vector3.yAxis
				end
				local pos = Vector3.new(p.X, height, p.Z)
				local energy = oceanEventsModule.computeEnergy({
					Normal = normal,
					WaterVelocity = waterVel,
					SourceVelocity = Vector3.zero,
					Compression = compression,
					Breaking = breaking,
				})
				local raw = {
					Sequence = oceanEventSequence,
					Time = now,
					Kind = "CrestBreak",
					Position = pos,
					Normal = normal,
					Energy = energy,
					Compression = compression,
					Breaking = breaking,
					WaterVelocity = waterVel,
					SourceVelocity = Vector3.zero,
					SourceId = "ocean-producer-" .. tostring(i),
					Seed = math.floor((now * 1000 + i * 37) % 2147483647),
				}
				local event = oceanEventsModule.sanitizeEvent(raw)
				if event ~= nil then
					local accepted = true
					if oceanEventThrottle ~= nil then
						local okT, allowed = pcall(oceanEventThrottle.tryAccept, oceanEventThrottle, event, now)
						accepted = okT and allowed == true
					end
					if accepted then
						dispatchOceanEvent(event)
						emitted += 1
					end
				end
			end
		end
	end
end

RunService.RenderStepped:Connect(function(dt)
	local now = Workspace:GetServerTimeNow()
	local pauseSwim = Workspace:GetAttribute("OceanDebugPauseSwim") == true
	if not pauseSwim then
		updateSwim(now, dt)
	end
	local cam = Workspace.CurrentCamera
	if not pauseSwim then
		updateUnderwater(now, cam, dt)
		if gameplayActive then
			updateIndoor(now, cam, dt)
			envAccum += dt
			if envAccum >= ENV_INTERVAL then
				envAccum = 0
				runEnvironmentSnapshot()
			end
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
	produceOceanEvents(now, dt, cam)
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
		poolDebug:SetAttribute("CameraDepth", cameraDepth)
		poolDebug:SetAttribute("CameraUnderwater", underwater)
		poolDebug:SetAttribute("IndoorFactor", indoorFactor)
		poolDebug:SetAttribute("CameraSwellLift", cameraSwellLift)
		poolDebug:SetAttribute("Fps", math.floor(stats.fps + 0.5))
		poolDebug:SetAttribute("UpdateMs", stats.updateMs)
		poolDebug:SetAttribute("NearMs", stats.nearMs or 0)
		poolDebug:SetAttribute("GeoMs", stats.geoMs)
		poolDebug:SetAttribute("GeoChunkMs", stats.geoChunkMs or stats.geoMs or 0)
		poolDebug:SetAttribute("GeoSnapshotMs", stats.geoSnapshotMs or stats.snapshotMs or 0)
		poolDebug:SetAttribute("GeoLoopMs", stats.geoLoopMs)
		poolDebug:SetAttribute("GeoSlowMs", stats.geoSlowMs)
		poolDebug:SetAttribute("GeoBatchMs", stats.geoBatchMs)
		poolDebug:SetAttribute("GeoSlowCount", stats.geoSlowCount)
		poolDebug:SetAttribute("ShadeMs", stats.shadeMs)
		poolDebug:SetAttribute("ShadeStride", stats.shadeStride)
		poolDebug:SetAttribute("UvMs", stats.uvMs or 0)
		poolDebug:SetAttribute("ShadeHz", stats.shadeHz or 0)
		poolDebug:SetAttribute("UvHz", stats.uvHz or 0)
		poolDebug:SetAttribute("SnapshotHz", stats.snapshotHz or 0)
		poolDebug:SetAttribute("SnapshotFrames", stats.snapshotFrames or 0)
		poolDebug:SetAttribute("SnapshotTime", stats.snapshotTime or 0)
		poolDebug:SetAttribute("SnapshotCommitTime", stats.snapshotCommitTime or 0)
		poolDebug:SetAttribute("SimulationSampleTime", stats.simulationSampleTime or 0)
		poolDebug:SetAttribute("SnapshotLeadMs", stats.snapshotLeadMs or 0)
		poolDebug:SetAttribute("OceanHoleFaces", stats.oceanHoleFaces or 0)
		poolDebug:SetAttribute("OceanFaceCount", stats.oceanFaceCount or stats.totalTriangles or 0)
		poolDebug:SetAttribute("CavePoolFound", stats.cavePoolFound == true)
		poolDebug:SetAttribute("CaveMaskVersion", stats.caveMaskVersion or 0)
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
