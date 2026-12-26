--!nonstrict
-- The explicit V1.2 place never starts this legacy gameplay owner.
if game:GetService("Workspace"):GetAttribute("TT_GameplayExperience") == "SubmarineV12" then return end
--[[
StormOceanServer - authoritative storm-sea gameplay server.

- Shares StormWaveSet (4-band storm spectrum + rogue packet + island bathymetry)
  with client renderer/swimming/VFX and exposes StormOceanVerify for height
  parity checks.
- Builds StormIsland from the shared StormRockFormationCatalog entry (authored
  SeaStack_* template when available under ReplicatedStorage.TempestTideAssets
  .Landmarks, otherwise anchored, rotated Slate rock blocks plus dark slate
  base pillars reaching the seabed) and the 12 catalog offshore outcrops.
  Visual rocks live under Workspace.WorldRevealVisuals (ExteriorIslands /
  ExteriorRockSilhouettes); invisible collision proxies stay in
  Workspace.StormRockProxies so collision is unaffected while the reveal
  visuals are locally hidden or swapped.
- Relays preset changes (calm / normal / stormy) to all clients and publishes
  Workspace attribute StormOceanPresetName.
- Keeps the legacy StormBoatImpact RemoteEvent for compatibility (the boat is
  owned by the ship systems: ShipAssemblySetup + Ship*Controller).
]]

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local ServerScriptService = game:GetService("ServerScriptService")
local Workspace = game:GetService("Workspace")

local shared = ReplicatedStorage:WaitForChild("OceanShared", 30)
if shared == nil then
	warn("[StormOceanServer] OceanShared missing")
	return
end
local OceanWaves = require(shared:WaitForChild("OceanWaves"))
local Config = require(shared:WaitForChild("StormOceanConfig"))
local StormWaveSet = require(shared:WaitForChild("StormWaveSet"))
local StormRockFormationCatalog = require(shared:WaitForChild("StormRockFormationCatalog"))

local VALID_PRESETS = { calm = true, normal = true, stormy = true }
local currentPreset = Config.WavePreset or "stormy"

-- Canonical wave-state singleton (OceanStateProvider) owns seed/epoch/preset
-- revision and supplies the same server wave set to ship physics. Fall back to
-- a visibly diagnosed local build only when the provider module is absent.
local stateProvider = nil
do
	local okProv, providerModule = pcall(function()
		return require(ServerScriptService:WaitForChild("OceanStateProvider", 15))
	end)
	if okProv and type(providerModule) == "table" and type(providerModule.getDefault) == "function" then
		local okCreate, provider, err = pcall(function()
			return providerModule.getDefault({
				oceanWaves = OceanWaves,
				config = Config,
				stormWaveSet = StormWaveSet,
				workspace = Workspace,
				preset = currentPreset,
			})
		end)
		if okCreate and provider ~= nil then
			stateProvider = provider
		else
			warn("[StormOceanServer] OceanStateProvider init failed: " .. tostring(if okCreate then err else provider))
		end
	else
		warn("[StormOceanServer] OceanStateProvider unavailable: " .. tostring(providerModule))
	end
end
local waveSet = if stateProvider ~= nil then stateProvider:getWaveSet() else StormWaveSet.create(OceanWaves, Config, currentPreset)
if stateProvider == nil then
	Workspace:SetAttribute("OceanProviderFallback", true)
end
-- Studio-only debug mutation flag. Production clients can never change the
-- global preset via the legacy remote (the weather director owns stage state).
if RunService:IsStudio() then
	Workspace:SetAttribute("OceanPresetDebugAllowed", true)
end
if stateProvider == nil then
	Workspace:SetAttribute("StormOceanPresetName", currentPreset)
end

-- Remotes ---------------------------------------------------------------------
local function ensure(parent, className, name)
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

local presetRequest = ensure(ReplicatedStorage, "RemoteEvent", "StormOceanPreset")
local presetChanged = ensure(ReplicatedStorage, "RemoteEvent", "StormOceanPresetChanged")
local verifyFunc = ensure(ReplicatedStorage, "RemoteFunction", "StormOceanVerify")
local boatImpact = ensure(ReplicatedStorage, "RemoteEvent", "StormBoatImpact") -- legacy compat, unused by the new ship systems

local lastVerifyAt = setmetatable({}, { __mode = "k" })
verifyFunc.OnServerInvoke = function(player, x, z)
	if player == nil then
		return { ok = false }
	end
	local nowClock = os.clock()
	local lastAt = lastVerifyAt[player]
	if lastAt ~= nil and nowClock - lastAt < 0.05 then
		return { ok = false, reason = "RateLimited" }
	end
	lastVerifyAt[player] = nowClock
	if type(x) ~= "number" or type(z) ~= "number" then
		return { ok = false }
	end
	if x ~= x or z ~= z or math.abs(x) > 5000 or math.abs(z) > 5000 then
		return { ok = false }
	end
	local t = Workspace:GetServerTimeNow()
	local h = OceanWaves.getHeight(waveSet, x, z, t)
	local n = OceanWaves.getNormal(waveSet, x, z, t)
	local identity = if stateProvider ~= nil then stateProvider:getIdentity() else nil
	return {
		ok = true,
		t = t,
		x = x,
		z = z,
		height = h,
		normal = { n.X, n.Y, n.Z },
		preset = currentPreset,
		hs = waveSet.spectrumHs or 0,
		seed = if identity ~= nil then identity.Seed else waveSet.seed,
		epoch = if identity ~= nil then identity.Epoch else waveSet.referenceTime,
		configVersion = if identity ~= nil then identity.ConfigVersion else waveSet.configVersion,
		presetRevision = if identity ~= nil then identity.PresetRevision else waveSet.presetRevision,
		stateVersion = waveSet._stateVersion or 0,
		bankHash = if stateProvider ~= nil then stateProvider:getBankHash() else nil,
	}
end

local lastRequest = {}
presetRequest.OnServerEvent:Connect(function(player, presetName)
	-- Only the explicit server-configured Studio debug route may mutate the
	-- global preset via this legacy remote. Production weather changes go
	-- through the authoritative StormWeatherDirector server API only.
	if not RunService:IsStudio() or Workspace:GetAttribute("OceanPresetDebugAllowed") ~= true then
		return
	end
	if type(presetName) ~= "string" or not VALID_PRESETS[presetName] then
		return
	end
	local now = os.clock()
	if lastRequest[player] ~= nil and now - lastRequest[player] < 0.3 then
		return
	end
	lastRequest[player] = now
	if presetName == currentPreset then
		presetChanged:FireClient(player, currentPreset)
		return
	end
	if stateProvider ~= nil then
		if not stateProvider:setPreset(presetName) then
			return
		end
		waveSet = stateProvider:getWaveSet()
	else
		waveSet = StormWaveSet.create(OceanWaves, Config, presetName)
		Workspace:SetAttribute("StormOceanPresetName", presetName)
	end
	currentPreset = presetName
	local debugFolder = Workspace:FindFirstChild("PoolDebug")
	if debugFolder ~= nil then
		debugFolder:SetAttribute("OceanPreset", presetName)
	end
	presetChanged:FireAllClients(presetName)
	print("[StormOceanServer] preset -> " .. presetName)
end)
Players.PlayerRemoving:Connect(function(player)
	lastRequest[player] = nil
end)

-- Small part helpers ----------------------------------------------------------
local function makeRockBlock(parent, name, size, cframe, color, castShadow)
	local p = Instance.new("Part")
	p.Name = name
	p.Size = size
	p.CFrame = cframe
	p.Color = color
	p.Material = Enum.Material.Slate
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	p.Anchored = true
	-- Visual blocks do not collide; collision lives in StormRockProxies.
	p.CanCollide = false
	p.CanTouch = false
	p.CanQuery = false
	p.CastShadow = castShadow == true
	p.Parent = parent
	return p
end

local function makeProxy(parent, name, size, cframe, key)
	local p = Instance.new("Part")
	p.Name = name
	p.Size = size
	p.CFrame = cframe
	p.Transparency = 1
	p.Anchored = true
	p.CanCollide = true
	p.CanTouch = false
	p.CanQuery = true
	p.CastShadow = false
	p.Material = Enum.Material.SmoothPlastic
	p.Color = Color3.fromRGB(255, 0, 200)
	if key ~= nil then
		p:SetAttribute("FormationKey", key)
	end
	p.Parent = parent
	return p
end

-- Dark slate rock palette: wet basalt at the waterline, dark mid-slope slate.
local ROCK_PALETTE = {
	Wet = Color3.fromRGB(32, 42, 50),
	Dark = Color3.fromRGB(44, 57, 67),
	Mid = Color3.fromRGB(62, 78, 88),
	WetMid = Color3.fromRGB(68, 86, 98),
}

-- Palette lookup for procedural greybox fallback rocks (catalog Palette key).
local function paletteColor(name: string?)
	if name == "WetMid" then
		return ROCK_PALETTE.WetMid
	elseif name == "Wet" then
		return ROCK_PALETTE.Wet
	elseif name == "Mid" then
		return ROCK_PALETTE.Mid
	end
	return ROCK_PALETTE.Dark
end

-- Seabed floor Y shared with the client abyss underlay.
local FLOOR_Y = Config.OceanFloorY or -150

-- Procedural greybox fallback layout for the main island: offsets relative to
-- the StormRockFormationCatalog island entry at (X, Z). Used only when no
-- authored SeaStack template is available under TempestTideAssets.Landmarks.
-- StormIsland block specs (dx, cy, dz, sx, sy, sz, rx, ry, rz, color).
-- Chunky angular blocks only: no thin peaks or outer radial crag rings.
local ISLAND_FALLBACK_BLOCKS = {
	-- Core cluster rising from the sea.
	{ 0.0, 1.8, 0.0, 13.0, 6.0, 11.0, 0, 18, 4, ROCK_PALETTE.Dark },
	{ -1.6, 4.0, -0.5, 5.8, 6.8, 5.4, -8, 22, 12, ROCK_PALETTE.Mid },
	{ 0.9, 6.1, 0.5, 4.8, 4.0, 4.6, -14, 28, -16, ROCK_PALETTE.Mid },
	{ 2.6, 3.2, -1.4, 5.8, 5.8, 5.0, 12, -28, -10, ROCK_PALETTE.Mid },
	{ -5.2, 2.5, 2.4, 5.4, 5.0, 4.8, -10, 35, 16, ROCK_PALETTE.Dark },
	{ 0.2, 2.1, 4.2, 6.2, 4.8, 5.2, 14, -12, 6, ROCK_PALETTE.Dark },
	{ -6.2, 1.4, -3.4, 6.6, 4.2, 5.8, -12, 20, -18, ROCK_PALETTE.Dark },
	{ 6.2, 1.5, -3.6, 7.0, 4.6, 6.0, 16, -22, 12, ROCK_PALETTE.Mid },
	{ 3.4, 1.2, 5.6, 6.0, 4.0, 5.4, 18, -10, -16, ROCK_PALETTE.Dark },
	{ -3.6, 1.1, 5.8, 5.8, 3.8, 5.2, -16, 24, 14, ROCK_PALETTE.Mid },
	-- A few low shore boulders inside the ~12 stud island radius.
	{ 8.4, 1.0, 1.8, 5.4, 3.2, 4.8, -14, 40, 22, ROCK_PALETTE.WetMid },
	{ 0.6, 0.8, 8.2, 4.8, 2.8, 4.4, 10, -18, 8, ROCK_PALETTE.Wet },
	{ 1.8, 0.9, -7.6, 5.2, 3.2, 4.8, 20, 12, -10, ROCK_PALETTE.Dark },
	{ -8.4, 0.7, -0.2, 4.4, 2.6, 4.0, 6, -30, 18, ROCK_PALETTE.Wet },
}

-- Procedural fallback island base blocks (dx, dz, sx, sz, topY, bottomY,
-- rx, ry, rz, color). Chunky rotated pillars overlap each other from the
-- island underside down to the seabed floor at FLOOR_Y (bottoms extend 2-4
-- studs below the floor plane).
local ISLAND_FALLBACK_BASE_ROCKS = {
	{ 0.0, 0.0, 15.5, 13.5, 0.8, -26.0, 4, -14, -6, ROCK_PALETTE.Dark },
	{ -0.8, 0.6, 12.5, 11.5, -17.0, FLOOR_Y - 2, 0, 24, 0, ROCK_PALETTE.Mid },
	{ 0.5, -0.5, 16.0, 14.0, -112.0, FLOOR_Y - 4, 0, -18, 0, ROCK_PALETTE.Dark },
	{ -5.4, 1.6, 8.5, 9.0, -0.5, FLOOR_Y - 2, 0, 38, 0, ROCK_PALETTE.Dark },
	{ 5.0, -2.0, 9.0, 8.0, 0.0, FLOOR_Y - 2, 0, -32, 0, ROCK_PALETTE.WetMid },
}

-- StormRevealLandmark: exterior rock/island assets that the lightning client
-- may subtly light during a nearby flash. Only visual exterior assets under
-- WorldRevealVisuals are tagged; cave geometry, ship parts and collision
-- proxies (Workspace.StormRockProxies) are never tagged.
local REVEAL_LANDMARK_TAG = "StormRevealLandmark"

local function tagRevealLandmark(asset: Instance, minDistance: number, maxDistance: number, priority: number, cooldown: number): boolean
	if asset == nil or not (asset:IsA("Model") or asset:IsA("BasePart")) then
		return false
	end
	asset:SetAttribute("RevealMinDistance", minDistance)
	asset:SetAttribute("RevealMaxDistance", maxDistance)
	asset:SetAttribute("RevealPriority", priority)
	asset:SetAttribute("RevealCooldown", cooldown)
	CollectionService:AddTag(asset, REVEAL_LANDMARK_TAG)
	return true
end

local function makeVerticalRock(parent, name, x, z, width, depth, topY, bottomY, rxDeg, yawDeg, rzDeg, color, castShadow)
	local height = topY - bottomY
	local cf = CFrame.new(x, (topY + bottomY) * 0.5, z)
		* CFrame.Angles(math.rad(rxDeg), math.rad(yawDeg), math.rad(rzDeg))
	return makeRockBlock(parent, name, Vector3.new(width, height, depth), cf, color, castShadow)
end

-- Authored sea-stack templates ------------------------------------------------
-- User-authored SeaStack_* models live under
-- ReplicatedStorage.TempestTideAssets.Landmarks. Templates are cloned and
-- sanitized into decorative visuals only; collision stays in StormRockProxies.
-- When a template is missing the procedural slate-block builder is used.

local TEMPLATE_FOLDER_NAME = "TempestTideAssets"
local TEMPLATE_SUBFOLDER_NAME = "Landmarks"

local function getLandmarksFolder(): Instance?
	local assets = ReplicatedStorage:FindFirstChild(TEMPLATE_FOLDER_NAME)
	if assets == nil then
		return nil
	end
	return assets:FindFirstChild(TEMPLATE_SUBFOLDER_NAME)
end

local function findVisualTemplate(formation: any): (Instance?, string?)
	local landmarks = getLandmarksFolder()
	if landmarks == nil then
		return nil, nil
	end
	for _, name in ipairs(StormRockFormationCatalog.getTemplateCandidates(formation)) do
		local template = landmarks:FindFirstChild(name)
		if template ~= nil and (template:IsA("Model") or template:IsA("BasePart")) then
			return template, name
		end
	end
	return nil, nil
end

local function countVisibleTemplateParts(root: Instance): number
	local visible = 0
	local function visit(inst: Instance)
		if inst:IsA("BasePart") then
			local size = inst.Size
			local finite = size.X == size.X and size.Y == size.Y and size.Z == size.Z
				and math.abs(size.X) < math.huge and math.abs(size.Y) < math.huge and math.abs(size.Z) < math.huge
			if finite and size.X > 0 and size.Y > 0 and size.Z > 0 and inst.Transparency < 0.999 then
				visible += 1
			end
		end
	end
	if root:IsA("BasePart") then
		visit(root)
	end
	for _, descendant in ipairs(root:GetDescendants()) do
		visit(descendant)
	end
	return visible
end

local function sanitizeTemplatePart(part: BasePart)
	part.Anchored = true
	part.CanCollide = false
	part.CanTouch = false
	part.CanQuery = false
	part.Massless = true
	part.CastShadow = false
end

local function sanitizeTemplateClone(clone: Instance)
	if clone:IsA("BasePart") then
		sanitizeTemplatePart(clone)
	end
	for _, descendant in ipairs(clone:GetDescendants()) do
		if descendant:IsA("BasePart") then
			sanitizeTemplatePart(descendant)
		elseif descendant:IsA("Script") or descendant:IsA("LocalScript") or descendant:IsA("ModuleScript") then
			pcall(function()
				descendant:Destroy()
			end)
		elseif descendant:IsA("PointLight") or descendant:IsA("SpotLight") or descendant:IsA("SurfaceLight") then
			pcall(function()
				descendant.Enabled = false
			end)
		end
	end
end

local function scaleTemplateClone(clone: Instance, factor: number)
	if math.abs(factor - 1) < 0.001 then
		return
	end
	if clone:IsA("Model") then
		pcall(function()
			clone:ScaleTo(clone:GetScale() * factor)
		end)
	elseif clone:IsA("BasePart") then
		clone.Size = clone.Size * factor
	end
end

-- Fit the authored template to the catalog footprint/height and place it at
-- the catalog (X, Z, Yaw) with its base embedded by WaterlineHeight.
local function placeTemplateClone(clone: Instance, formation: any)
	local targetWidth = tonumber(formation.Width) or (tonumber(formation.Radius) or 6) / 0.8
	local targetDepth = tonumber(formation.Depth) or targetWidth
	local waterline = tonumber(formation.WaterlineHeight) or 1.5
	local peak = tonumber(formation.PeakHeight) or tonumber(formation.TopY) or 8
	local targetHeight = peak + waterline

	local boxCf, size = nil, nil
	if clone:IsA("Model") then
		boxCf, size = clone:GetBoundingBox()
	else
		boxCf, size = (clone :: BasePart).CFrame, (clone :: BasePart).Size
	end
	if size.X > 0 and size.Y > 0 and size.Z > 0 then
		local sx = targetWidth / size.X
		local sz = targetDepth / size.Z
		local sy = targetHeight / size.Y
		local factor = math.clamp(math.min(sx, sz, sy), 0.25, 4)
		scaleTemplateClone(clone, factor)
		if clone:IsA("Model") then
			boxCf, size = clone:GetBoundingBox()
		else
			boxCf, size = (clone :: BasePart).CFrame, (clone :: BasePart).Size
		end
	end

	local yaw = math.rad(tonumber(formation.Yaw) or 0)
	local targetCenter = Vector3.new(formation.X, -waterline + size.Y * 0.5, formation.Z)
	local transform = CFrame.new(targetCenter) * CFrame.Angles(0, yaw, 0) * CFrame.new(-boxCf.Position)
	if clone:IsA("Model") then
		clone:PivotTo(transform * clone:GetPivot())
	else
		(clone :: BasePart).CFrame = transform * (clone :: BasePart).CFrame
	end
end

-- Clone + sanitize the matching SeaStack_* template as a decorative formation
-- model. Returns nil when no usable template exists (procedural fallback).
local function tryBuildTemplateVisual(formation: any): (Model?, string?)
	local template, templateName = findVisualTemplate(formation)
	if template == nil then
		return nil, nil
	end
	if countVisibleTemplateParts(template) == 0 then
		return nil, nil
	end
	local ok, result = pcall(function()
		local clone = template:Clone()
		sanitizeTemplateClone(clone)
		local model: Model
		if clone:IsA("Model") then
			model = clone
		else
			model = Instance.new("Model")
			clone.Parent = model
			model.PrimaryPart = clone
		end
		model.Name = formation.Key
		placeTemplateClone(model, formation)
		if model.PrimaryPart == nil then
			for _, descendant in ipairs(model:GetDescendants()) do
				if descendant:IsA("BasePart") then
					model.PrimaryPart = descendant
					break
				end
			end
		end
		model:SetAttribute("FormationKey", formation.Key)
		model:SetAttribute("VisualAssetKey", formation.VisualAssetKey)
		model:SetAttribute("TemplateName", templateName)
		model:SetAttribute("VisualSource", "Template")
		return model
	end)
	if not ok or result == nil then
		warn("[StormOceanServer] failed to build template visual for " .. tostring(formation.Key) .. ": " .. tostring(result))
		return nil, nil
	end
	return result, templateName
end

local function buildOutcrop(parentFolder: Instance, proxyFolder: Instance, index: number, formation: any): string
	local key = formation.Key
	local x = formation.X
	local z = formation.Z
	local width = formation.Width
	local depth = formation.Depth
	local topY = formation.TopY or formation.PeakHeight
	local yaw = formation.Yaw or 0
	local baseColor = paletteColor(formation.Palette)
	local side = if index % 2 == 0 then 1 else -1

	-- Crown offsets are shared by the procedural fallback and the Peak proxy so
	-- collision never follows which visual path was chosen.
	local crownBaseY = 0.5
	local crownH = topY - crownBaseY
	local crownOffX = side * width * 0.06
	local crownOffZ = -side * depth * 0.05

	local model: Model
	local visualSource: string
	local templateModel, templateName = tryBuildTemplateVisual(formation)
	if templateModel ~= nil then
		model = templateModel
		visualSource = "Template"
	else
		model = Instance.new("Model")
		model.Name = key

		-- Seabed foot, main shaft from floor to just above waterline, tilted collar.
		local footTop = -88 + (index % 4) * 6
		makeVerticalRock(model, "BaseFoot", x, z, width * 1.45, depth * 1.45, footTop, FLOOR_Y - 3, 0, yaw + 21, 0, ROCK_PALETTE.Wet, false)

		local shaftTop = 2.5 + (index % 3) * 0.5
		makeVerticalRock(model, "BaseShaft", x, z, width, depth, shaftTop, FLOOR_Y - 2, 0, yaw - 12, 0, baseColor, false)

		local collarH = 36
		local collarY = shaftTop + 0.5 - collarH * 0.5
		local collarCf = CFrame.new(x, collarY, z) * CFrame.Angles(math.rad(4), math.rad(yaw + 27), math.rad(-5))
		makeRockBlock(model, "WaterlineCollar", Vector3.new(width * 1.15, collarH, depth * 1.15), collarCf, ROCK_PALETTE.Mid, true)

		-- Chunky crown blocks above the waterline (no thin spikes).
		local crownCf = CFrame.new(x + crownOffX, crownBaseY + crownH * 0.5, z + crownOffZ)
			* CFrame.Angles(math.rad(side * (7 + (index % 4) * 2)), math.rad(yaw + 25), math.rad(side * (8 + (index % 3) * 2)))
		local crown = makeRockBlock(model, "Crown", Vector3.new(width * 0.86, crownH, depth * 0.86), crownCf, baseColor, true)
		model.PrimaryPart = crown

		local secondBase = -1.5
		local secondTop = math.max(3.8, topY * 0.68)
		local secondH = secondTop - secondBase
		local secondCf = CFrame.new(x - side * width * 0.38, secondBase + secondH * 0.5, z + side * depth * 0.34)
			* CFrame.Angles(math.rad(-side * (8 + (index % 3) * 2)), math.rad(yaw - 36), math.rad(side * 9))
		makeRockBlock(model, "CrownB", Vector3.new(width * 0.58, secondH, depth * 0.58), secondCf,
			if index % 2 == 0 then ROCK_PALETTE.WetMid else ROCK_PALETTE.Mid, true)

		-- Low shore boulder on the opposite side of the crown cluster.
		local shoreH = 3.6 + (index % 3) * 0.5
		local shoreTop = 2.0 + (index % 2) * 0.6
		local shoreCf = CFrame.new(x + side * width * 0.5, shoreTop - shoreH * 0.5, z - side * depth * 0.42)
			* CFrame.Angles(math.rad(side * 8), math.rad(yaw + 52), math.rad(-side * 8))
		makeRockBlock(model, "ShoreBoulder", Vector3.new(width * 0.58, shoreH, depth * 0.58), shoreCf, ROCK_PALETTE.Wet, false)
		visualSource = "Procedural"
	end

	model:SetAttribute("VisualSource", visualSource)
	if templateName ~= nil then
		model:SetAttribute("TemplateName", templateName)
	end
	model.Parent = parentFolder
	-- Exterior landmark reveal metadata (subtle lightning-side lighting only).
	tagRevealLandmark(model, formation.RevealMinDistance, formation.RevealMaxDistance, formation.RevealPriority, formation.RevealCooldown)

	-- Surface collision proxies (visual blocks stay non-colliding).
	makeProxy(proxyFolder, "Proxy_" .. key .. "_Body", Vector3.new(width * 1.6, 14, depth * 1.6),
		CFrame.new(x, 1.5, z) * CFrame.Angles(0, math.rad(yaw - 12), 0), key)
	makeProxy(proxyFolder, "Proxy_" .. key .. "_Peak", Vector3.new(width * 0.86, crownH + 2.5, depth * 0.86),
		CFrame.new(x + crownOffX, crownBaseY + crownH * 0.5, z + crownOffZ) * CFrame.Angles(0, math.rad(yaw + 25), 0), key)
	return visualSource
end

local function ensureWorldRevealVisuals()
	local visuals = Workspace:FindFirstChild("WorldRevealVisuals")
	if visuals == nil then
		visuals = Instance.new("Folder")
		visuals.Name = "WorldRevealVisuals"
		visuals.Parent = Workspace
	end
	return visuals
end

local function buildRockWorld()
	local visuals = ensureWorldRevealVisuals()
	local oldIslands = visuals:FindFirstChild("ExteriorIslands")
	if oldIslands ~= nil then oldIslands:Destroy() end
	local oldSilhouettes = visuals:FindFirstChild("ExteriorRockSilhouettes")
	if oldSilhouettes ~= nil then oldSilhouettes:Destroy() end
	-- Legacy top-level containers from older builds.
	local oldIsland = Workspace:FindFirstChild("StormIsland")
	if oldIsland ~= nil then oldIsland:Destroy() end
	local oldFormations = Workspace:FindFirstChild("StormRockFormations")
	if oldFormations ~= nil then oldFormations:Destroy() end
	local oldProxies = Workspace:FindFirstChild("StormRockProxies")
	if oldProxies ~= nil then oldProxies:Destroy() end

	-- Invisible simplified collision proxies live separately from the visual
	-- blocks (visual parts: CanCollide/CanTouch/CanQuery = false).
	local proxyFolder = Instance.new("Folder")
	proxyFolder.Name = "StormRockProxies"
	proxyFolder.Parent = Workspace

	-- Visual rocks live under WorldRevealVisuals so the client can hide them
	-- during the cave intro without touching collision.
	local islandsFolder = Instance.new("Folder")
	islandsFolder.Name = "ExteriorIslands"
	islandsFolder.Parent = visuals
	local silhouettesFolder = Instance.new("Folder")
	silhouettesFolder.Name = "ExteriorRockSilhouettes"
	silhouettesFolder.Parent = visuals

	local island = Config.Island
	local islandEntry = StormRockFormationCatalog.getIsland()
	if island == nil or island.Enabled == false or islandEntry == nil then
		if islandEntry == nil then
			warn("[StormOceanServer] StormRockFormationCatalog missing island entry; rock world skipped")
		end
		proxyFolder:SetAttribute("RockProxyCount", 0)
		proxyFolder:SetAttribute("RockVisualTemplateCount", 0)
		proxyFolder:SetAttribute("RockVisualProceduralCount", 0)
		proxyFolder:SetAttribute("RockVisualCount", 0)
		visuals:SetAttribute("RockVisualTemplateCount", 0)
		visuals:SetAttribute("RockVisualProceduralCount", 0)
		visuals:SetAttribute("RockVisualCount", 0)
		visuals:SetAttribute("RevealLandmarkCount", 0)
		return 0
	end
	if island.X ~= islandEntry.X or island.Z ~= islandEntry.Z then
		warn(string.format(
			"[StormOceanServer] StormOceanConfig.Island (%s,%s) differs from StormRockFormationCatalog (%s,%s); using catalog",
			tostring(island.X), tostring(island.Z), tostring(islandEntry.X), tostring(islandEntry.Z)
		))
	end
	-- Positions, radii, proxy extents and reveal metadata all come from the
	-- shared catalog; Config.Island only gates whether the island is enabled.
	local mainX = islandEntry.X
	local mainZ = islandEntry.Z
	local visualSources = {}
	local templateCount = 0
	local proceduralCount = 0

	-- Main island: authored SeaStack template when available, otherwise the
	-- restored StormIsland cluster of 14 anchored, rotated Slate blocks at
	-- catalog-relative offsets (chunky faceted core + low shore boulders).
	local model: Model
	local islandTemplateModel = tryBuildTemplateVisual(islandEntry)
	if islandTemplateModel ~= nil then
		model = islandTemplateModel
		model.Name = "StormIsland"
		visualSources[islandEntry.Key] = "Template"
		templateCount += 1
	else
		model = Instance.new("Model")
		model.Name = "StormIsland"
		for i, spec in ipairs(ISLAND_FALLBACK_BLOCKS) do
			local cf = CFrame.new(mainX + spec[1], spec[2], mainZ + spec[3])
				* CFrame.Angles(math.rad(spec[7]), math.rad(spec[8]), math.rad(spec[9]))
			local size = Vector3.new(spec[4], spec[5], spec[6])
			local part = makeRockBlock(model, "Rock_" .. tostring(i), size, cf, spec[10], spec[5] > 4.5)
			if i == 1 then
				model.PrimaryPart = part
			end
		end

		-- Dark slate base pillars connecting the island underside to the seabed.
		for i, spec in ipairs(ISLAND_FALLBACK_BASE_ROCKS) do
			makeVerticalRock(model, "Base_" .. tostring(i), mainX + spec[1], mainZ + spec[2],
				spec[3], spec[4], spec[5], spec[6], spec[7], spec[8], spec[9], spec[10], false)
		end
		model:SetAttribute("VisualSource", "Procedural")
		model:SetAttribute("FormationKey", islandEntry.Key)
		model:SetAttribute("VisualAssetKey", islandEntry.VisualAssetKey)
		visualSources[islandEntry.Key] = "Procedural"
		proceduralCount += 1
	end

	-- Simple convex collision proxies approximating the original cluster:
	-- footprint ~25 x 22 studs, rotated peak top ~10.2 studs above sea level.
	-- These never depend on whether the visual is a template or greybox.
	makeProxy(proxyFolder, "Proxy_StormIslandMain_Base", Vector3.new(22, 8, 20), CFrame.new(mainX, 1, mainZ), islandEntry.Key)
	makeProxy(proxyFolder, "Proxy_StormIslandMain_Peak", Vector3.new(7, 7, 6), CFrame.new(mainX - 2.4, 6.5, mainZ + 0.1), islandEntry.Key)
	makeProxy(proxyFolder, "Proxy_StormIslandMain_Shoulder", Vector3.new(10, 4, 10), CFrame.new(mainX + 6.5, 2, mainZ - 2), islandEntry.Key)

	model.Parent = islandsFolder
	tagRevealLandmark(model, islandEntry.RevealMinDistance, islandEntry.RevealMaxDistance, islandEntry.RevealPriority, islandEntry.RevealCooldown)

	-- Deterministic offshore rock outcrops from the shared catalog.
	local outcrops = StormRockFormationCatalog.getOutcrops()
	for i, formation in ipairs(outcrops) do
		local source = buildOutcrop(silhouettesFolder, proxyFolder, i, formation)
		visualSources[formation.Key] = source
		if source == "Template" then
			templateCount += 1
		else
			proceduralCount += 1
		end
	end

	local proxyCount = 3 + #outcrops * 2
	proxyFolder:SetAttribute("RockProxyCount", proxyCount)
	visuals:SetAttribute("RevealLandmarkCount", 1 + #outcrops)

	-- Honest QA publication: AssetReady_<FormationKey> is true only when an
	-- authored SeaStack_* template was actually cloned into the world.
	for key, source in pairs(visualSources) do
		local ready = source == "Template"
		proxyFolder:SetAttribute("AssetReady_" .. key, ready)
		proxyFolder:SetAttribute("RockVisualSource_" .. key, source)
		visuals:SetAttribute("AssetReady_" .. key, ready)
		visuals:SetAttribute("RockVisualSource_" .. key, source)
	end
	for _, target in ipairs({ proxyFolder, visuals }) do
		target:SetAttribute("RockVisualTemplateCount", templateCount)
		target:SetAttribute("RockVisualProceduralCount", proceduralCount)
		target:SetAttribute("RockVisualCount", templateCount + proceduralCount)
		target:SetAttribute("AssetReadyCount", templateCount)
		target:SetAttribute("AssetMissingCount", proceduralCount)
	end
	return proxyCount
end

-- Boot ------------------------------------------------------------------------
local proxyCount = buildRockWorld() or 0

local debugFolder = Workspace:FindFirstChild("PoolDebug")
if debugFolder == nil then
	debugFolder = Instance.new("Folder")
	debugFolder.Name = "PoolDebug"
	debugFolder.Parent = Workspace
end
debugFolder:SetAttribute("OceanPreset", currentPreset)
debugFolder:SetAttribute("RockProxies", proxyCount)
debugFolder:SetAttribute("RockProxyCount", proxyCount)
print(string.format("[StormOceanServer] rock world built: %d collision proxies, preset=%s", proxyCount, currentPreset))
