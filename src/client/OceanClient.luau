--!nonstrict
-- OceanClient - local bootstrap for the stylized ocean.
-- Requires shared modules from ReplicatedStorage.OceanShared and starts the
-- EditableMesh ocean renderer, lighting baseline and (later) storm weather.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Lighting = game:GetService("Lighting")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local sharedFolder = ReplicatedStorage:WaitForChild("OceanShared", 30)
if sharedFolder == nil then
	warn("OceanClient: ReplicatedStorage.OceanShared not found")
	return
end
local OceanWaves = require(sharedFolder:WaitForChild("OceanWaves"))
local OceanConfig = require(sharedFolder:WaitForChild("OceanConfig"))
local OceanRenderer = require(sharedFolder:WaitForChild("OceanRenderer"))
local OceanFoamOverlay = require(sharedFolder:WaitForChild("OceanFoamOverlay"))
local OceanHeroVfx = require(sharedFolder:WaitForChild("OceanHeroVfx"))
local OceanSwim = require(sharedFolder:WaitForChild("OceanSwim"))

local STORM_TEXTURES = {
	rain = "rbxassetid://96239191594774",
	rainFar = "rbxassetid://113339478225988",
	splash = "rbxassetid://109512877850536",
	cloudBank = "rbxassetid://71368917371298",
	cloudPuff = "rbxassetid://83362860536706",
	cloudWisp = "rbxassetid://88772608438825",
	cloudCeiling = "rbxassetid://93518808035413",
	skySide = "rbxassetid://111007674202049",
	skyUp = "rbxassetid://112852532990929",
	skyDown = "rbxassetid://82608104020955",
	lightningCore = "rbxassetid://140500783287783",
	lightningGlow = "rbxassetid://110529699924620",
}
local PRESET_TO_WEATHER = { calm = "calm", normal = "overcast", stormy = "storm" }
local DEFAULT_PRESET = "stormy"

local function getOrCreate(className, name, parent)
	local existing = parent:FindFirstChild(name)
	if existing ~= nil and existing.ClassName == className then
		return existing
	end
	if existing ~= nil then
		existing:Destroy()
	end
	local inst = Instance.new(className)
	inst.Name = name
	inst.Parent = parent
	return inst
end

local function applyLightingBaseline()
	local b = OceanConfig.LightingBaseline
	pcall(function()
		Lighting.LightingStyle = Enum.LightingStyle.Soft
	end)
	pcall(function()
		Lighting.PrioritizeLightingQuality = true
	end)
	Lighting.ClockTime = b.ClockTime
	Lighting.GeographicLatitude = b.GeographicLatitude
	Lighting.Brightness = b.Brightness
	Lighting.Ambient = b.Ambient
	Lighting.OutdoorAmbient = b.OutdoorAmbient
	Lighting.EnvironmentDiffuseScale = b.EnvironmentDiffuseScale
	Lighting.EnvironmentSpecularScale = b.EnvironmentSpecularScale
	Lighting.ExposureCompensation = b.ExposureCompensation
	Lighting.GlobalShadows = b.GlobalShadows
	pcall(function()
		Lighting.ShadowSoftness = b.ShadowSoftness
	end)

	local atmosphere = getOrCreate("Atmosphere", "OceanAtmosphere", Lighting)
	atmosphere.Density = b.AtmosphereDensity
	atmosphere.Offset = b.AtmosphereOffset
	atmosphere.Haze = b.AtmosphereHaze
	atmosphere.Glare = b.AtmosphereGlare
	atmosphere.Color = b.AtmosphereColor
	atmosphere.Decay = b.AtmosphereDecay

	local bloom = getOrCreate("BloomEffect", "OceanBloom", Lighting)
	bloom.Intensity = b.BloomIntensity
	bloom.Size = b.BloomSize
	bloom.Threshold = b.BloomThreshold
	bloom.Enabled = true

	local cc = getOrCreate("ColorCorrectionEffect", "OceanColorCorrection", Lighting)
	cc.Brightness = b.ColorCorrectionBrightness
	cc.Contrast = b.ColorCorrectionContrast
	cc.Saturation = b.ColorCorrectionSaturation
	cc.TintColor = b.ColorCorrectionTint
	cc.Enabled = true

	local sunRays = Lighting:FindFirstChildOfClass("SunRaysEffect")
	if sunRays ~= nil then
		sunRays.Intensity = b.SunRaysIntensity
		sunRays.Spread = b.SunRaysSpread
		sunRays.Enabled = true
	end
	local dof = Lighting:FindFirstChildOfClass("DepthOfFieldEffect")
	if dof ~= nil then
		dof.Enabled = false
	end
	local sky = Lighting:FindFirstChildOfClass("Sky")
	if sky ~= nil then
		-- Keep the default sky but soften it into the illustrative palette.
		sky.StarCount = 0
	end
end

applyLightingBaseline()

local overlayTemplate = ReplicatedStorage:FindFirstChild("OceanOverlayAppearance")
local renderer = OceanRenderer.new(OceanWaves, OceanConfig, {
	preset = DEFAULT_PRESET,
	showDebug = true,
	texturePeriod = 170,
	overlayAppearanceTemplate = overlayTemplate,
})
renderer:start()

local foamOverlay = nil
if renderer.LODs[1] ~= nil then
	foamOverlay = OceanFoamOverlay.new(renderer.LODs[1], OceanConfig, {
		folder = renderer.Folder,
		rimLevel = 0.48,
		crackLevel = 0.72,
		rimWidth = 0.38,
		crackWidth = 0.12,
		updateInterval = 0.18,
	})
end

local heroVfx = nil
local okHero, heroModule = pcall(function()
	return OceanHeroVfx.new(OceanWaves, OceanConfig, {
		folder = renderer.Folder,
		waveSet = renderer:getWaveSet(),
		textures = {
			droplet = "rbxassetid://74790050792819",
			sparkle = "rbxassetid://135809537874633",
		},
	})
end)
if okHero and heroModule ~= nil then
	local okStart, err = pcall(function()
		heroModule:start()
	end)
	if okStart then
		heroVfx = heroModule
		print("[Ocean] Hero VFX started: " .. tostring(#heroVfx.Heroes) .. " curls")
	else
		warn("[Ocean] Hero VFX start failed: " .. tostring(err))
	end
else
	warn("[Ocean] Hero VFX unavailable: " .. tostring(heroModule))
end

renderer.OnAfterUpdate = function(_, time, dt)
	if foamOverlay ~= nil then
		foamOverlay:update(time - renderer.DisplayEpoch)
	end
	if heroVfx ~= nil then
		heroVfx:update(time, dt)
	end
end

-- Storm sky / clouds / lightning / rain (client cosmetic, deterministic schedule).
local storm = nil
do
	local ok, StormWeather = pcall(function()
		return require(sharedFolder:WaitForChild("OceanWeather", 10))
	end)
	if ok and StormWeather ~= nil then
		local okNew, controller = pcall(function()
			return StormWeather.new(Workspace, {
				preset = PRESET_TO_WEATHER[DEFAULT_PRESET] or "storm",
				seed = 314159,
				transitionTime = 2.4,
				autoUpdate = true,
				seaLevel = 0,
				quality = "high",
				textures = STORM_TEXTURES,
			})
		end)
		if okNew and controller ~= nil then
			local okStart, startResult = pcall(function()
				return controller:start()
			end)
			if okStart and startResult ~= false then
				storm = controller
				print("[Ocean] StormWeather started preset=" .. tostring(controller:getPreset()))
			else
				warn("[Ocean] StormWeather start failed: " .. tostring(startResult))
			end
		else
			warn("[Ocean] StormWeather.new failed: " .. tostring(controller))
		end
	else
		warn("[Ocean] StormWeather module unavailable: " .. tostring(StormWeather))
	end
end

-- Custom swimming + underwater look (uses the shared getHeight field).
local swimController = nil
do
	local okSwim, swimOrErr = pcall(function()
		local controller = OceanSwim.new(OceanWaves, OceanConfig, {
			waveSet = renderer:getWaveSet(),
			dropletTexture = "rbxassetid://74790050792819",
		})
		controller:start()
		return controller
	end)
	if okSwim then
		swimController = swimOrErr
	else
		warn("[Ocean] OceanSwim failed: " .. tostring(swimOrErr))
	end
end

local debugFolder = Workspace:FindFirstChild("OceanDebug")
if debugFolder ~= nil then
	debugFolder:Destroy()
end
debugFolder = Instance.new("Folder")
debugFolder.Name = "OceanDebug"
debugFolder:SetAttribute("Preset", renderer.PresetName)
debugFolder:SetAttribute("RequestedPreset", renderer.PresetName)
debugFolder:SetAttribute("UpdateMs", 0)
debugFolder:SetAttribute("LastMs", 0)
debugFolder:SetAttribute("Vertices", 0)
debugFolder:SetAttribute("Triangles", 0)
debugFolder:SetAttribute("NearVerts", 0)
debugFolder:SetAttribute("NearTris", 0)
debugFolder:SetAttribute("Lods", 0)
debugFolder:SetAttribute("Fps", 0)
debugFolder:SetAttribute("NearSize", 0)
debugFolder:SetAttribute("WaveCount", 0)
debugFolder:SetAttribute("SamplerOk", false)
debugFolder:SetAttribute("SamplerPosErr", 0)
debugFolder:SetAttribute("WeatherPreset", if storm ~= nil then storm:getPreset() else "none")
debugFolder:SetAttribute("WeatherOn", storm ~= nil and storm:isRunning())
debugFolder:SetAttribute("NearMs", 0)
debugFolder:SetAttribute("MidMs", 0)
debugFolder:SetAttribute("FarMs", 0)
debugFolder:SetAttribute("FoamStrips", 0)
debugFolder:SetAttribute("FoamCells", 0)
debugFolder:SetAttribute("FoamRim", 0)
debugFolder:SetAttribute("FoamCrack", 0)
debugFolder:SetAttribute("FoamMax", 0)
debugFolder:SetAttribute("FoamAvg", 0)
debugFolder:SetAttribute("FoamHigh", 0)
debugFolder:SetAttribute("FoamMs", 0)
debugFolder:SetAttribute("HeroCount", 0)
debugFolder.Parent = Workspace

local samplerReport = renderer:verifySampler(60)
debugFolder:SetAttribute("SamplerOk", samplerReport.ok == true)
debugFolder:SetAttribute("SamplerPosErr", samplerReport.maxPosErr or -1)
print(string.format(
	"[Ocean] sampler verify ok=%s maxPosErr=%.3g maxNormalErr=%.3g maxJErr=%.3g maxFoamErr=%.3g waves=%d",
	tostring(samplerReport.ok),
	samplerReport.maxPosErr or -1,
	samplerReport.maxNormalErr or -1,
	samplerReport.maxJErr or -1,
	samplerReport.maxFoamErr or -1,
	samplerReport.waveCount or 0
))
if samplerReport.worst ~= nil then
	local w = samplerReport.worst
	print(string.format(
		"[Ocean] sampler worst wx=%.2f wz=%.2f depth=%.2f refY=%.3f fastY=%.3f refX=%.3f fastX=%.3f refZ=%.3f fastZ=%.3f",
		w.wx, w.wz, w.depth, w.refY, w.fastY, w.refX, w.fastX, w.refZ, w.fastZ
	))
end

local function publishStats()
	local s = renderer:getStats()
	debugFolder:SetAttribute("UpdateMs", s.updateMs)
	debugFolder:SetAttribute("LastMs", s.lastUpdateMs)
	debugFolder:SetAttribute("Vertices", s.totalVertices)
	debugFolder:SetAttribute("Triangles", s.totalTriangles)
	debugFolder:SetAttribute("NearVerts", s.nearVertices)
	debugFolder:SetAttribute("NearTris", s.nearTriangles)
	debugFolder:SetAttribute("Lods", s.lodCount)
	debugFolder:SetAttribute("Preset", s.preset)
	debugFolder:SetAttribute("Fps", s.fps)
	debugFolder:SetAttribute("NearSize", s.nearSize)
	debugFolder:SetAttribute("WaveCount", s.waveCount)
	debugFolder:SetAttribute("NearMs", s.nearMs)
	debugFolder:SetAttribute("MidMs", s.midMs)
	debugFolder:SetAttribute("FarMs", s.farMs)
	if foamOverlay ~= nil then
		debugFolder:SetAttribute("FoamStrips", foamOverlay.Strips)
		debugFolder:SetAttribute("FoamCells", foamOverlay.Stats.foamCells)
		debugFolder:SetAttribute("FoamRim", foamOverlay.Stats.rimStrips)
		debugFolder:SetAttribute("FoamCrack", foamOverlay.Stats.crackStrips)
		debugFolder:SetAttribute("FoamMax", foamOverlay.Stats.foamMax or 0)
		debugFolder:SetAttribute("FoamAvg", foamOverlay.Stats.foamAvg or 0)
		debugFolder:SetAttribute("FoamHigh", foamOverlay.Stats.foamHigh or 0)
		debugFolder:SetAttribute("FoamMs", foamOverlay.LastMs or 0)
	end
	if heroVfx ~= nil then
		debugFolder:SetAttribute("HeroCount", #heroVfx.Heroes)
	end
end
publishStats()

local presetEvent = ReplicatedStorage:FindFirstChild("OceanPresetChanged")

local function applyRequestedPreset(requested)
	if type(requested) ~= "string" then
		return
	end
	renderer:setPreset(requested)
	debugFolder:SetAttribute("Preset", renderer.PresetName)
	if storm ~= nil then
		storm:setPreset(PRESET_TO_WEATHER[requested] or "storm")
		debugFolder:SetAttribute("WeatherPreset", storm:getPreset())
	end
	if presetEvent ~= nil and presetEvent:IsA("RemoteEvent") then
		presetEvent:FireServer(requested)
	end
end

task.spawn(function()
	local ev = ReplicatedStorage:WaitForChild("OceanPresetChanged", 12)
	if ev ~= nil and ev:IsA("RemoteEvent") then
		presetEvent = ev
		task.wait(0.4)
		ev:FireServer(renderer.PresetName)
	end
end)

debugFolder:GetAttributeChangedSignal("RequestedPreset"):Connect(function()
	applyRequestedPreset(debugFolder:GetAttribute("RequestedPreset"))
end)

debugFolder:SetAttribute("TriggerLightning", false)
debugFolder:GetAttributeChangedSignal("TriggerLightning"):Connect(function()
	if storm ~= nil then
		task.spawn(function()
			for i = 1, 6 do
				if storm ~= nil then
					storm:triggerLightning()
				end
				task.wait(0.55)
			end
		end)
	end
	debugFolder:SetAttribute("TriggerLightning", false)
end)

task.spawn(function()
	while renderer.Running do
		task.wait(0.25)
		if renderer.Running then
			publishStats()
		end
	end
end)

local startupStats = renderer:getStats()
print(string.format(
	"[Ocean] OceanClient ready: preset=%s verts=%d tris=%d lods=%d nearSize=%d waves=%d",
	startupStats.preset, startupStats.totalVertices, startupStats.totalTriangles,
	startupStats.lodCount, startupStats.nearSize, startupStats.waveCount
))
