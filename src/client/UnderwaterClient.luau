--!nonstrict
-- The explicit V1.2 place never starts this legacy gameplay owner.
if game:GetService("Workspace"):GetAttribute("TT_GameplayExperience") == "SubmarineV12" then return end
--[[
UnderwaterClient - client boot for the underwater world.

Waits for ReplicatedStorage.UnderwaterShared and Workspace.UnderwaterWorld, then:
  - builds the UnderwaterVisibilityController (depth-based silt/plankton/light
    shafts; it never creates a ColorCorrectionEffect, ScreenGui or bubbles -
    StormOceanClient owns the single underwater tint/bubble look);
  - builds UnderwaterFaunaDirector from UnderwaterConfig zones + the server
    world seed and the habitat module (getZones if present), passing the
    generated UnderwaterAssetManifest and pre-imported fish templates from
    ReplicatedStorage.TempestTideAssets.Underwater (LOD1 on mobile);
  - drives both bounded on RenderStepped: fauna interpolation every frame with
    a clamped dt, visibility at ~10 Hz, culling ~5 Hz inside the director;
  - connects OceanSwim dive state (Workspace.OceanSwimDebug attrs) by mirroring
    Diving/Ascending/Depth onto the world folder and feeding the diver position
    to the fauna (flee + regroup);
  - disables all underwater visuals while the title menu is active
    (Workspace.StormMenuActive), while outside the underwater camera state
    (Workspace.OceanCameraUnderwater == false) or inside the tunnel/cave
    corridor;
  - cleans up connections/instances when the world disappears or the script is
    removed; publishes UnderwaterClient* QA attributes on the world folder.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")

local player = Players.LocalPlayer

local function waitFor(parent, name, timeout)
	local existing = parent:FindFirstChild(name)
	if existing ~= nil then
		return existing
	end
	local ok, result = pcall(function()
		return parent:WaitForChild(name, timeout)
	end)
	if ok then
		return result
	end
	return nil
end

local shared = waitFor(ReplicatedStorage, "UnderwaterShared", 30)
if shared == nil then
	warn("[UnderwaterClient] ReplicatedStorage.UnderwaterShared missing; underwater client disabled")
	return
end

local world = waitFor(Workspace, "UnderwaterWorld", 30)
if world == nil then
	warn("[UnderwaterClient] Workspace.UnderwaterWorld missing; underwater client disabled")
	return
end

local function requireModule(name, timeout)
	local module = waitFor(shared, name, timeout or 8)
	if module == nil then
		return nil
	end
	local ok, result = pcall(require, module)
	if not ok then
		warn("[UnderwaterClient] require " .. name .. " failed: " .. tostring(result))
		return nil
	end
	return result
end

local Config = requireModule("UnderwaterConfig", 10)
local VisibilityController = requireModule("UnderwaterVisibilityController", 6)
local FaunaDirector = requireModule("UnderwaterFaunaDirector", 10)
local HabitatBuilder = requireModule("UnderwaterHabitatBuilder", 4)

-- Generated manifest module (25 logical keys / 34 GLBs) + pre-imported fish
-- templates under ReplicatedStorage.TempestTideAssets.Underwater. Both are
-- optional: missing module/templates degrade to procedural fish visuals.
local manifest = requireModule("UnderwaterAssetManifest", 8)
local assetTemplates = {}
local templateFolder = nil
if manifest ~= nil and type(manifest.resolveTemplates) == "function" then
	local ok, templates, folder = pcall(function()
		return manifest.resolveTemplates({})
	end)
	if ok and type(templates) == "table" then
		assetTemplates = templates
		templateFolder = folder
	end
end
if templateFolder == nil then
	pcall(function()
		local root = ReplicatedStorage:FindFirstChild("TempestTideAssets")
		local folder = if root ~= nil then root:FindFirstChild("Underwater") else nil
		if folder ~= nil then
			templateFolder = folder
			for _, child in ipairs(folder:GetChildren()) do
				if (child:IsA("Model") or child:IsA("MeshPart")) and assetTemplates[child.Name] == nil then
					assetTemplates[child.Name] = child
				end
			end
		end
	end)
end
local templateCount = 0
for key, value in pairs(assetTemplates) do
	if type(key) == "string" and typeof(value) == "Instance" then
		templateCount += 1
	end
end

local isMobile = (UserInputService.TouchEnabled and not UserInputService.KeyboardEnabled)
	or Workspace:GetAttribute("StormForceMobile") == true
local tier = if isMobile then "Mobile" else "Desktop"
local quality = if isMobile then "mobile" else "desktop"

-- Tunnel / cave corridor exclusion (XZ box + cave surface caveat).
local caveBox = nil
if Config ~= nil and type(Config.Exclusions) == "table" then
	for _, region in ipairs(Config.Exclusions) do
		if type(region) == "table" and region.Kind == "box" and region.Id == "TunnelShipCorridor" then
			caveBox = region
			break
		end
	end
end

local function isInCave(pos)
	-- StormOceanClient publishes the authoritative cave/indoor state at
	-- startup (false in open sea, true inside tunnel/cave). Trust it whenever
	-- present so the ship spawn / open water is never misclassified as cave.
	local caveAttr = Workspace:GetAttribute("OceanCameraInCave")
	if caveAttr ~= nil then
		return caveAttr == true
	end
	-- Legacy fallback (only when OceanCameraInCave is not published): the
	-- config exclusion box covers the tunnel/cave corridor.
	if caveBox ~= nil then
		if pos.X >= caveBox.MinX and pos.X <= caveBox.MaxX and pos.Z >= caveBox.MinZ and pos.Z <= caveBox.MaxZ then
			return true
		end
	end
	-- Tight tunnel-interior fallback: strictly inside the arch along the
	-- tunnel axis (origin at the back wall, extends toward -Z by Length) and
	-- within a narrow arch width/height. Does NOT include the wide ship
	-- corridor or open water near the portal.
	local tunnel = Workspace:FindFirstChild("Tunnel")
	if tunnel ~= nil then
		local origin = tunnel:GetAttribute("TunnelOrigin")
		local length = tunnel:GetAttribute("TunnelLength")
		if typeof(origin) == "Vector3" and type(length) == "number" and length > 0 then
			local dx = pos.X - origin.X
			local dz = pos.Z - origin.Z
			local dy = pos.Y - origin.Y
			if dz <= 0 and dz > -length and math.abs(dx) <= 12 and dy >= -1 and dy <= 18 then
				return true
			end
		end
	end
	return false
end

local function evaluateGating(camPos)
	local menuActive = Workspace:GetAttribute("StormMenuActive") == true
	local cave = isInCave(camPos)
	local camUnderwater = Workspace:GetAttribute("OceanCameraUnderwater")
	-- Underwater visuals/fauna require an EXPLICIT OceanCameraUnderwater=true
	-- (nil/false = above water / not yet resolved -> inactive).
	local active = not menuActive and not cave and camUnderwater == true
	local reason
	if menuActive then
		reason = "Menu"
	elseif cave then
		reason = "Cave"
	elseif camUnderwater ~= true then
		reason = "AboveWater"
	else
		reason = "Underwater"
	end
	return active, reason, menuActive, cave, camUnderwater
end

local function getDiverPosition()
	local character = player.Character
	if character == nil then
		return nil
	end
	local root = character:FindFirstChild("HumanoidRootPart")
	if root ~= nil then
		return root.Position
	end
	return nil
end

local function getDiverRootAndHumanoid()
	local character = player.Character
	if character == nil then
		return nil, nil
	end
	return character:FindFirstChild("HumanoidRootPart"), character:FindFirstChildOfClass("Humanoid")
end

-- Visibility controller (particles / light shafts; no tint, no ScreenGui).
local visibility = nil
if VisibilityController ~= nil and type(VisibilityController.new) == "function" then
	local ok, controller = pcall(function()
		return VisibilityController.new({
			workspace = Workspace,
			camera = Workspace.CurrentCamera,
			enabled = true,
			quality = quality,
		})
	end)
	if ok and controller ~= nil then
		visibility = controller
	else
		warn("[UnderwaterClient] visibility controller failed: " .. tostring(controller))
	end
end

-- Fauna director (schools from deterministic zone/species seeds).
local director = nil
if FaunaDirector ~= nil and type(FaunaDirector.new) == "function" then
	local ok, result = pcall(function()
		return FaunaDirector.new({
			world = world,
			config = Config or {},
			habitat = HabitatBuilder,
			manifest = manifest,
			assetTemplates = assetTemplates,
			assetFolder = templateFolder,
			tier = tier,
			diverProvider = getDiverPosition,
		})
	end)
	if ok and result ~= nil then
		director = result
		pcall(function()
			director:start()
		end)
	else
		warn("[UnderwaterClient] fauna director failed: " .. tostring(result))
	end
end

-- State ---------------------------------------------------------------------
local running = true
local lastClock = os.clock()
local visibilityAccumulator = 0
local clientActive = true
local lastWasActive = true
local updateMs = 0
local attrAccumulator = 0
local swimMirrorAccumulator = 0
local lastSwimState = nil
local swimState = "Idle"
local connections = {}

local function setSwimMirror(diveState)
	local diving = diveState == "Diving"
	local ascending = diveState == "Ascending"
	local root = getDiverPosition()
	local depth = 0
	local debugFolder = Workspace:FindFirstChild("OceanSwimDebug")
	if debugFolder ~= nil then
		depth = tonumber(debugFolder:GetAttribute("Depth")) or 0
	end
	world:SetAttribute("UnderwaterDiverDiveState", diveState)
	world:SetAttribute("UnderwaterDiverDiving", diving)
	world:SetAttribute("UnderwaterDiverAscending", ascending)
	world:SetAttribute("UnderwaterDiverDepth", depth)
	world:SetAttribute("UnderwaterDiverHasRoot", root ~= nil)
	if visibility ~= nil and type(visibility.setDiveState) == "function" then
		pcall(function()
			visibility:setDiveState(diveState)
		end)
	end
end

local function readSwimState()
	local debugFolder = Workspace:FindFirstChild("OceanSwimDebug")
	if debugFolder == nil then
		return "Idle"
	end
	if debugFolder:GetAttribute("Diving") == true then
		return "Diving"
	end
	if debugFolder:GetAttribute("Ascending") == true then
		return "Ascending"
	end
	if debugFolder:GetAttribute("Swimming") == true then
		return "Swimming"
	end
	return "Idle"
end

local function publishClientAttrs(active, reason, inMenu, inCave)
	world:SetAttribute("UnderwaterClientReady", true)
	world:SetAttribute("UnderwaterClientActive", active)
	world:SetAttribute("UnderwaterClientReason", reason)
	world:SetAttribute("UnderwaterClientInMenu", inMenu)
	world:SetAttribute("UnderwaterClientInCave", inCave)
	world:SetAttribute("UnderwaterClientSwimState", swimState)
	world:SetAttribute("UnderwaterClientUpdateMs", updateMs)
	world:SetAttribute("UnderwaterClientVisibilityOk", visibility ~= nil)
	world:SetAttribute("UnderwaterClientFaunaOk", director ~= nil)
	world:SetAttribute("UnderwaterClientTier", tier)
	world:SetAttribute("UnderwaterClientMobile", isMobile)
	world:SetAttribute("UnderwaterClientManifest", manifest ~= nil)
	world:SetAttribute("UnderwaterClientManifestKeys", if manifest ~= nil and type(manifest.Keys) == "table" then #manifest.Keys else 0)
	world:SetAttribute("UnderwaterClientTemplatesFound", templateCount)
	world:SetAttribute("UnderwaterClientTemplateFolder", if templateFolder ~= nil then templateFolder:GetFullName() else "")
end

local function onRenderStepped()
	if not running then
		return
	end
	if world.Parent == nil then
		-- World was cleaned up server-side; tear down.
		running = false
		return
	end
	local t0 = os.clock()
	local now = t0
	local dt = math.clamp(now - lastClock, 0, 0.1)
	lastClock = now

	local cam = Workspace.CurrentCamera
	local camPos = if cam ~= nil then cam.CFrame.Position else Vector3.zero
	local active, reason, menuActive, cave = evaluateGating(camPos)

	-- OceanSwim dive state connection (mirrored attrs + diver depth). Update on
	-- state change or at 4 Hz, not every frame.
	swimState = readSwimState()
	swimMirrorAccumulator += dt
	if swimState ~= lastSwimState or swimMirrorAccumulator >= 0.25 then
		swimMirrorAccumulator = 0
		lastSwimState = swimState
		setSwimMirror(swimState)
	end

	if active ~= clientActive or active ~= lastWasActive then
		clientActive = active
		lastWasActive = active
		if director ~= nil then
			pcall(function()
				director:setActive(active)
			end)
		end
		if visibility ~= nil then
			pcall(function()
				visibility:setEnabled(active)
			end)
		end
		publishClientAttrs(active, reason, menuActive, cave)
	end

	if active then
		if director ~= nil then
			pcall(function()
				director:update(dt, camPos)
			end)
		end
		-- Visibility controller is internal 10Hz-ish; update bounded at 10 Hz.
		visibilityAccumulator += dt
		if visibilityAccumulator >= 0.1 then
			if visibility ~= nil then
				pcall(function()
					visibility:update(visibilityAccumulator)
				end)
			end
			visibilityAccumulator = 0
		end
	else
		-- While disabled, observe attrs at 2 Hz so QA attrs stay truthful
		-- without doing any work at 60 Hz.
		if visibility ~= nil then
			visibilityAccumulator += dt
			if visibilityAccumulator >= 0.5 then
				pcall(function()
					visibility:update(visibilityAccumulator)
				end)
				visibilityAccumulator = 0
			end
		end
	end

	updateMs = (os.clock() - t0) * 1000
	-- Periodic QA publish (2 Hz) so state/updateMs stay fresh.
	attrAccumulator += dt
	if attrAccumulator >= 0.5 then
		attrAccumulator = 0
		publishClientAttrs(active, reason, menuActive, cave)
	end
end

connections[#connections + 1] = RunService.RenderStepped:Connect(onRenderStepped)

-- Cleanup -------------------------------------------------------------------
local cleanedUp = false
local function cleanup()
	if cleanedUp then
		return
	end
	cleanedUp = true
	running = false
	for i = 1, #connections do
		pcall(function()
			connections[i]:Disconnect()
		end)
	end
	connections = {}
	if director ~= nil then
		pcall(function()
			director:stop()
		end)
		pcall(function()
			director:destroy()
		end)
		director = nil
	end
	if visibility ~= nil then
		pcall(function()
			visibility:destroy()
		end)
		visibility = nil
	end
	if world ~= nil and world.Parent ~= nil then
		pcall(function()
			world:SetAttribute("UnderwaterClientReady", false)
			world:SetAttribute("UnderwaterClientActive", false)
		end)
	end
end

connections[#connections + 1] = world.AncestryChanged:Connect(function()
	if world.Parent == nil then
		cleanup()
	end
end)

pcall(function()
	script.Destroying:Connect(cleanup)
end)

do
	local cam = Workspace.CurrentCamera
	local camPos = if cam ~= nil then cam.CFrame.Position else Vector3.zero
	local active, reason, menuActive, cave = evaluateGating(camPos)
	clientActive = active
	lastWasActive = active
	if director ~= nil then
		pcall(function()
			director:setActive(active)
		end)
	end
	if visibility ~= nil then
		pcall(function()
			visibility:setEnabled(active)
		end)
	end
	publishClientAttrs(active, reason, menuActive, cave)
end
-- Prime the visibility controller once so its folder/attrs exist immediately.
if visibility ~= nil then
	pcall(function()
		visibility:update(0.016)
	end)
end
