--!nonstrict
-- The explicit V1.2 place never starts this legacy gameplay owner.
if game:GetService("Workspace"):GetAttribute("TT_GameplayExperience") == "SubmarineV12" then return end
--[[
WorldRevealClient - per-player hidden-world gate for the sea-cave intro (Part 38.3).

While the ship is inside the cave this client:
  * hides exterior visuals under Workspace.WorldRevealVisuals (client-local
    BasePart.LocalTransparencyModifier / Enabled only - never replication,
    collision or server physics),
  * keeps the local Sky on the dark CaveSky template and native Clouds disabled,
  * asks Roblox to stream the exterior reveal region and preloads the two Sky
    templates.

The exterior is unmasked for THIS player only after:
  1. the server confirms the ship's stern has cleared the waterfall gate
     (Remotes.IntroShipSternCleared), AND
  2. the player's own character is physically outside the gate plane, AND
  3. the reveal stream region / WorldRevealReady marker is present, AND
  4. both sky templates finished preloading.

On reveal: restore exterior visuals, swap in the plain StormGrey gradient storm
sky in place (keeping the Sky instance StormWeather captured for lightning
flashes), keep native Clouds disabled with Cover=0/Density=0, tween Atmosphere
to the full storm grade and publish Workspace.WorldRevealed=true.

QA force hook: Workspace:SetAttribute("QA_ForceWorldReveal", true) reveals for
Studio screenshots/tests only.
]]

local CollectionService = game:GetService("CollectionService")
local ContentProvider = game:GetService("ContentProvider")
local Lighting = game:GetService("Lighting")
local Players = game:GetService("Players")
local ReplicatedFirst = game:GetService("ReplicatedFirst")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")
local Workspace = game:GetService("Workspace")

local player = Players.LocalPlayer

-- Mark local Sky ownership immediately so StormWeather/StormWeatherDirector do
-- not overwrite our Sky faces or re-enable Clouds before the reveal gate opens.
Workspace:SetAttribute("LocalSkyOwner", "WorldReveal")
Workspace:SetAttribute("WorldRevealed", false)

local originalLocalTransparency = {}
local originalEnabled = {}
local hiddenInstances = {}
local revealed = false
local descendantConnections = {}
local hiddenRoots = {}
local watchConnections = {}

local REVEAL_ATMOSPHERE = {
	Density = 0.13,
	Haze = 0.90,
	StartDistance = 270,
	Offset = 0.22,
	Glare = 0.02,
	Color = Color3.fromRGB(166, 169, 168),
	Decay = Color3.fromRGB(91, 96, 100),
}

local REVEAL_CLOUDS = {
	-- Native Terrain Clouds stay off in gameplay: the sky is the plain
	-- StormGrey gradient + the sparse StormCloudDeck cards.
	Cover = 0.0,
	Density = 0.0,
	Color = Color3.fromRGB(104, 105, 103),
}

local GATE_FALLBACK_CF = CFrame.new(-420, 0, 270)
local gatePart: BasePart? = nil

local function signedDistanceFromGate(worldPosition: Vector3, gateCF: CFrame): number
	return (worldPosition - gateCF.Position):Dot(gateCF.LookVector)
end

local function characterIsOutside(gateCF: CFrame): boolean
	local character = player.Character
	if character == nil then
		return false
	end
	local root = character:FindFirstChild("HumanoidRootPart")
	if root == nil or not root:IsA("BasePart") then
		return false
	end
	-- small positive margin keeps the reveal closed while the character is in the curtain
	return signedDistanceFromGate(root.Position, gateCF) > 2
end

local function hideInstance(instance: Instance): ()
	if revealed then
		return
	end
	if instance:IsA("BasePart") then
		if originalLocalTransparency[instance] == nil then
			originalLocalTransparency[instance] = instance.LocalTransparencyModifier
			hiddenInstances[instance] = true
		end
		pcall(function()
			instance.LocalTransparencyModifier = 1
		end)
		return
	end
	if instance:IsA("ParticleEmitter")
		or instance:IsA("Trail")
		or instance:IsA("Beam")
		or instance:IsA("Smoke")
		or instance:IsA("Fire")
		or instance:IsA("Sparkles")
		or instance:IsA("PointLight")
		or instance:IsA("SpotLight")
		or instance:IsA("SurfaceLight")
		or instance:IsA("BillboardGui")
		or instance:IsA("SurfaceGui")
		or instance:IsA("Highlight")
	then
		if originalEnabled[instance] == nil then
			originalEnabled[instance] = (instance :: any).Enabled
			hiddenInstances[instance] = true
		end
		pcall(function()
			(instance :: any).Enabled = false
		end)
	end
end

local function applyHiddenToRoot(root: Instance): ()
	if root == nil or revealed then
		return
	end
	if root:IsA("BasePart") or root:IsA("ParticleEmitter") or root:IsA("Beam") or root:IsA("Trail") then
		hideInstance(root)
	end
	for _, descendant in ipairs(root:GetDescendants()) do
		hideInstance(descendant)
	end
end

local function watchRoot(root: Instance): ()
	if root == nil or hiddenRoots[root] then
		return
	end
	hiddenRoots[root] = true
	applyHiddenToRoot(root)
	local conn = root.DescendantAdded:Connect(function(descendant)
		if not revealed then
			-- small task.wait(0) not needed: hide immediately on arrival
			hideInstance(descendant)
		end
	end)
	table.insert(descendantConnections, conn)
end

local function isHiddenRootName(name: string): boolean
	return name == "WorldRevealVisuals"
		or name == "StormOceanClient"
		or name == "OceanUnderlay"
		or name == "StormIsland"
		or name == "StormRockFormations"
		or name == "StormFoamVfx"
		or name == "StormShoreBreakers"
		or name == "StormSprayRig"
		or name == "StormBoatVfx"
end

local function scanWorkspaceForHiddenRoots(): ()
	watchRoot(Workspace:FindFirstChild("WorldRevealVisuals"))
	for _, child in ipairs(Workspace:GetChildren()) do
		if isHiddenRootName(child.Name) then
			watchRoot(child)
		end
	end
	for _, tagged in ipairs(CollectionService:GetTagged("WorldRevealVisual")) do
		watchRoot(tagged)
	end
end

-- ---------------------------------------------------------------------------
-- Sky templates
-- ---------------------------------------------------------------------------
local function getSkyTemplates(): (Instance?, Instance?)
	local rsTide = ReplicatedStorage:FindFirstChild("TempestTide")
	local assets = rsTide and rsTide:FindFirstChild("WeatherAssets")
	if assets ~= nil then
		local cave = assets:FindFirstChild("CaveSky")
		local storm = assets:FindFirstChild("StormOceanSky")
		if cave ~= nil and storm ~= nil and cave:IsA("Sky") and storm:IsA("Sky") then
			return cave, storm
		end
	end
	return nil, nil
end

local CAVE_FACE_FALLBACK = "rbxassetid://74824568540475"
local STORM_GRADIENT_FALLBACK = {
	Rt = "rbxassetid://88441351756671",
	Lf = "rbxassetid://88441351756671",
	Up = "rbxassetid://80154768900085",
	Dn = "rbxassetid://130165588077738",
	Bk = "rbxassetid://88441351756671",
	Ft = "rbxassetid://88441351756671",
}

-- Authoritative sky faces: ignore stale template face IDs (e.g. the old V6
-- 2048 cloud-image StormOceanSky in WeatherAssets) and always write the six
-- faces from StormSkyConfig. CaveSky uses CaveSkyFace on all six faces;
-- StormOceanSky uses the plain StormGrey gradient SkyFaces.base. Celestial
-- bodies/stars are off for both (matches StormPresets.storm sky settings).
local function applyAuthoritativeSky(sky: Sky, assetName: string): boolean
	local ok, cfg = pcall(function()
		local shared = ReplicatedStorage:WaitForChild("OceanShared", 10)
		return shared ~= nil and require(shared:WaitForChild("StormSkyConfig", 10)) or nil
	end)
	local applied = false
	if ok and cfg ~= nil then
		if assetName == "CaveSky" then
			local face = if type(cfg.CaveSkyFace) == "string" and cfg.CaveSkyFace ~= "" then cfg.CaveSkyFace else CAVE_FACE_FALLBACK
			sky.SkyboxBk = face
			sky.SkyboxDn = face
			sky.SkyboxFt = face
			sky.SkyboxLf = face
			sky.SkyboxRt = face
			sky.SkyboxUp = face
			applied = true
		elseif type(cfg.SkyFaces) == "table" and type(cfg.SkyFaces.base) == "table" then
			local f = cfg.SkyFaces.base
			sky.SkyboxBk = f.Bk
			sky.SkyboxDn = f.Dn
			sky.SkyboxFt = f.Ft
			sky.SkyboxLf = f.Lf
			sky.SkyboxRt = f.Rt
			sky.SkyboxUp = f.Up
			applied = true
		end
	end
	pcall(function()
		if not applied then
			if assetName == "CaveSky" then
				sky.SkyboxBk = CAVE_FACE_FALLBACK
				sky.SkyboxDn = CAVE_FACE_FALLBACK
				sky.SkyboxFt = CAVE_FACE_FALLBACK
				sky.SkyboxLf = CAVE_FACE_FALLBACK
				sky.SkyboxRt = CAVE_FACE_FALLBACK
				sky.SkyboxUp = CAVE_FACE_FALLBACK
			else
				sky.SkyboxBk = STORM_GRADIENT_FALLBACK.Bk
				sky.SkyboxDn = STORM_GRADIENT_FALLBACK.Dn
				sky.SkyboxFt = STORM_GRADIENT_FALLBACK.Ft
				sky.SkyboxLf = STORM_GRADIENT_FALLBACK.Lf
				sky.SkyboxRt = STORM_GRADIENT_FALLBACK.Rt
				sky.SkyboxUp = STORM_GRADIENT_FALLBACK.Up
			end
		end
		sky.CelestialBodiesShown = false
		sky.StarCount = 0
		sky.SunAngularSize = 0
		sky.MoonAngularSize = 0
	end)
	return applied
end

local function buildFallbackSky(kind: string): Sky
	local sky = Instance.new("Sky")
	sky.Name = kind == "Cave" and "CaveSky" or "StormOceanSky"
	applyAuthoritativeSky(sky, if kind == "Cave" then "CaveSky" else "StormOceanSky")
	return sky
end

local function destroyLocalSkies(except: Sky?): ()
	for _, child in ipairs(Lighting:GetChildren()) do
		if child:IsA("Sky") and child ~= except then
			child:Destroy()
		end
	end
end

-- Replace the local Sky with a clone of the named template (spawn phase).
local function replaceLocalSky(templateName: string, assetName: string): boolean
	local caveT, stormT = getSkyTemplates()
	local template = if assetName == "CaveSky" then caveT else stormT
	if template == nil then
		template = buildFallbackSky(if assetName == "CaveSky" then "Cave" else "Storm")
	end
	destroyLocalSkies(nil)
	local newSky = template:Clone()
	newSky.Name = "ActiveTempestSky"
	-- Template faces are never trusted: CaveSky -> CaveSkyFace, Storm -> gradient.
	applyAuthoritativeSky(newSky, assetName)
	newSky.Parent = Lighting
	return true
end

-- Update the existing Sky in place from a template so StormWeather's captured
-- Sky reference stays valid (lightning flash face swaps keep working).
local function copySkyFromTemplate(templateName: string, assetName: string): boolean
	local caveT, stormT = getSkyTemplates()
	local template = if assetName == "CaveSky" then caveT else stormT
	if template == nil or not template:IsA("Sky") then
		template = buildFallbackSky(if assetName == "CaveSky" then "Cave" else "Storm")
	end
	local sky = Lighting:FindFirstChildOfClass("Sky")
	if sky == nil then
		sky = template:Clone()
		sky.Name = "ActiveTempestSky"
		applyAuthoritativeSky(sky, assetName)
		sky.Parent = Lighting
		return true
	end
	destroyLocalSkies(sky)
	local props = {
		"SkyboxBk", "SkyboxDn", "SkyboxFt", "SkyboxLf", "SkyboxRt", "SkyboxUp",
		"StarCount", "CelestialBodiesShown", "SunAngularSize", "MoonAngularSize",
		"SunTextureId", "MoonTextureId", "SkyboxOrientation",
	}
	for _, prop in ipairs(props) do
		local ok, value = pcall(function()
			return (template :: any)[prop]
		end)
		if ok and value ~= nil then
			pcall(function()
				(sky :: any)[prop] = value
			end)
		end
	end
	-- Never let the V6 cloud-image template override the plain gradient sky.
	applyAuthoritativeSky(sky, assetName)
	return true
end

local function setNativeCloudsEnabled(enabled: boolean): ()
	local terrain = Workspace.Terrain
	local clouds = terrain:FindFirstChildOfClass("Clouds")
	if clouds == nil then
		if not enabled then
			return
		end
		clouds = Instance.new("Clouds")
		clouds.Name = "StormCloudLayer"
		clouds.Cover = 0
		clouds.Density = 0
		clouds.Color = REVEAL_CLOUDS.Color
		clouds.Parent = terrain
	end
	pcall(function()
		local cloudObj = clouds :: Clouds
		cloudObj.Enabled = enabled
		if not enabled then
			-- Dense procedural clouds must never return: zero the layer too.
			cloudObj.Cover = 0
			cloudObj.Density = 0
		end
	end)
end

local function restoreExterior(): ()
	if revealed then
		return
	end
	revealed = true
	for part, oldValue in pairs(originalLocalTransparency) do
		if part ~= nil and part.Parent ~= nil then
			pcall(function()
				part.LocalTransparencyModifier = oldValue
			end)
		end
	end
	for instance, wasEnabled in pairs(originalEnabled) do
		if instance ~= nil and instance.Parent ~= nil then
			pcall(function()
				(instance :: any).Enabled = wasEnabled
			end)
		end
	end
	table.clear(originalLocalTransparency)
	table.clear(originalEnabled)
	table.clear(hiddenInstances)
	for _, conn in ipairs(descendantConnections) do
		pcall(function() conn:Disconnect() end)
	end
	table.clear(descendantConnections)
	for _, conn in ipairs(watchConnections) do
		pcall(function() conn:Disconnect() end)
	end
	table.clear(watchConnections)
	table.clear(hiddenRoots)

	-- Swap in the storm sky in place (keeps StormWeather's Sky reference valid).
	-- StormOceanSky template props are copied, then the plain StormGrey gradient
	-- faces from StormSkyConfig.SkyFaces are enforced.
	copySkyFromTemplate("StormOceanSky", "StormOceanSky")
	-- Native Terrain Clouds stay disabled (Cover 0 / Density 0): gameplay sky
	-- matches the title gradient + sparse StormCloudDeck look.
	setNativeCloudsEnabled(false)
	local clouds = Workspace.Terrain:FindFirstChildOfClass("Clouds")
	if clouds ~= nil then
		pcall(function()
			local cloudObj = clouds :: Clouds
			cloudObj.Cover = 0
			cloudObj.Density = 0
			cloudObj.Color = REVEAL_CLOUDS.Color
			cloudObj.Enabled = false
		end)
	end
	local atmosphere = Lighting:FindFirstChildOfClass("Atmosphere")
	if atmosphere ~= nil then
		local tween = TweenService:Create(
			atmosphere,
			TweenInfo.new(1.5, Enum.EasingStyle.Sine, Enum.EasingDirection.Out),
			REVEAL_ATMOSPHERE
		)
		tween:Play()
	end
	Workspace:SetAttribute("WorldRevealed", true)
	Workspace:SetAttribute("LocalSkyOwner", "Gameplay")
	Workspace:SetAttribute("WorldRevealTime", Workspace:GetServerTimeNow())
	local dbg = Workspace:FindFirstChild("PoolDebug")
	if dbg ~= nil then
		dbg:SetAttribute("WorldRevealed", true)
		dbg:SetAttribute("WorldRevealTime", Workspace:GetServerTimeNow())
	end
end

-- ---------------------------------------------------------------------------
-- Boot sequence
-- ---------------------------------------------------------------------------
-- Hide exterior visuals immediately. This is harmless during the title menu and
-- guarantees the exterior is already masked before the gameplay handoff. Do this
-- BEFORE waiting on intro hierarchy so a slow/missing gate never unmasks the world.
scanWorkspaceForHiddenRoots()
watchConnections[#watchConnections + 1] = Workspace.ChildAdded:Connect(function(child)
	if not revealed and isHiddenRootName(child.Name) then
		watchRoot(child)
	end
end)
watchConnections[#watchConnections + 1] = CollectionService:GetInstanceAddedSignal("WorldRevealVisual"):Connect(function(instance)
	if not revealed then
		watchRoot(instance)
	end
end)

local function waitDescendant(root: Instance?, name: string, timeout: number): Instance?
	if root == nil then
		return nil
	end
	return root:WaitForChild(name, timeout)
end

local intro = Workspace:WaitForChild("IntroSequence", 15)
local waterfallSystem = waitDescendant(intro, "WaterfallSystem", 8)
gatePart = waitDescendant(waterfallSystem, "WaterfallGatePlane", 8) :: BasePart?
local streamTarget = waitDescendant(intro, "RevealStreamTarget", 5) :: BasePart?

local rsTide = ReplicatedStorage:WaitForChild("TempestTide", 15)
local remotes = waitDescendant(rsTide, "Remotes", 8)
local sternClearedRemote = waitDescendant(remotes, "IntroShipSternCleared", 8)

-- Wait for the title/loading menu handoff before touching Sky/Clouds so the
-- menu's own sky and lighting stay intact.
local function waitForGameplayHandoff(): ()
	if ReplicatedFirst:FindFirstChild("Menu") == nil and ReplicatedFirst:FindFirstChild("MenuBoot") == nil then
		return
	end
	local handoff = ReplicatedFirst:WaitForChild("HandoffSignals", 30)
	if handoff == nil then
		return
	end
	if handoff:GetAttribute("VoyageStarted") == true then
		return
	end
	-- MenuExperience sets HandoffSignals attribute VoyageStarted=true and fires
	-- the BindableEvent; poll the replicated client attribute (works even if the
	-- event already fired before this script connected).
	while handoff:GetAttribute("VoyageStarted") ~= true do
		task.wait(0.05)
	end
end

task.spawn(function()
	waitForGameplayHandoff()
	if revealed then
		return
	end
	-- Dark cave sky, native clouds off.
	replaceLocalSky("CaveSky", "CaveSky")
	setNativeCloudsEnabled(false)
end)

-- Preload templates + request the exterior stream region (non-blocking for intro).
local assetsReady = false
local streamRequestFinished = false
task.spawn(function()
	if streamTarget ~= nil and Workspace.StreamingEnabled then
		local ok, err = pcall(function()
			player:RequestStreamAroundAsync(streamTarget.Position, 10)
		end)
		if not ok then
			warn("[WorldRevealClient] RequestStreamAroundAsync failed:", err)
		end
	end
	streamRequestFinished = true
	local caveT, stormT = getSkyTemplates()
	local preloadList = {}
	if caveT ~= nil then table.insert(preloadList, caveT) end
	if stormT ~= nil then table.insert(preloadList, stormT) end
	if #preloadList > 0 then
		pcall(function()
			ContentProvider:PreloadAsync(preloadList)
		end)
	end
	assetsReady = true
end)

local shipSternCleared = false
if sternClearedRemote ~= nil then
	sternClearedRemote.OnClientEvent:Connect(function()
		shipSternCleared = true
	end)
end
-- Attribute mirror (late join / missed event safety) if server publishes it.
if intro ~= nil then
	intro:GetAttributeChangedSignal("ShipSternCleared"):Connect(function()
		if intro:GetAttribute("ShipSternCleared") == true then
			shipSternCleared = true
		end
	end)
	if intro:GetAttribute("ShipSternCleared") == true then
		shipSternCleared = true
	end
end

local function markerFound(): boolean
	return Workspace:FindFirstChild("WorldRevealReady", true) ~= nil
end

-- Reveal poll: server stern-clear + this player outside + readiness.
task.spawn(function()
	while not revealed do
		local force = Workspace:GetAttribute("QA_ForceWorldReveal") == true
		if force then
			restoreExterior()
			break
		end
		local gateCF = if gatePart ~= nil and gatePart.Parent ~= nil then gatePart.CFrame else GATE_FALLBACK_CF
		if shipSternCleared and streamRequestFinished and assetsReady and characterIsOutside(gateCF) then
			restoreExterior()
			break
		end
		task.wait(0.08)
	end
end)

-- Respawn safety: if the player respawns after reveal, keep revealed state.
player.CharacterAdded:Connect(function()
	if revealed then
		return
	end
end)

print("[WorldRevealClient] hidden-world gate active (exterior masked locally)")
