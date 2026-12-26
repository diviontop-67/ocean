--!strict
-- The explicit V1.2 place never starts this legacy gameplay owner.
if game:GetService("Workspace"):GetAttribute("TT_GameplayExperience") == "SubmarineV12" then return end
--[[
GameplayClient - single client bootstrap for the pre-model gameplay HUD and
additional systems. Waits for the menu handoff, creates the shared HUD
coordinator singleton and child modules (overlay, navigation chart, crew ping
wheel, contextual tutorial guide), requests authoritative initial state once,
and ticks the client UI on Heartbeat. No second ship/input/camera writer.
]]

local Players = game:GetService("Players")
local ReplicatedFirst = game:GetService("ReplicatedFirst")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local player = Players.LocalPlayer
local playerGui = player:WaitForChild("PlayerGui", 30)

local function hasMenuStack(): boolean
	return ReplicatedFirst:FindFirstChild("Menu") ~= nil or ReplicatedFirst:FindFirstChild("MenuBoot") ~= nil
end

local function waitForGameStart()
	local hasMenu = hasMenuStack()
	if not hasMenu then
		local probeStart = os.clock()
		while not hasMenu and os.clock() - probeStart < 5 do
			if Workspace:GetAttribute("StormMenuActive") == true then
				hasMenu = true
				break
			end
			task.wait(0.1)
			hasMenu = hasMenuStack()
		end
	end
	if not hasMenu then
		while Workspace:GetAttribute("StormMenuActive") == true do
			task.wait(0.1)
		end
		return
	end
	local handoff = ReplicatedFirst:FindFirstChild("HandoffSignals")
	while handoff == nil do
		handoff = ReplicatedFirst:WaitForChild("HandoffSignals", 30)
		if handoff == nil then
			task.wait(0.25)
		end
	end
	while handoff:GetAttribute("VoyageStarted") ~= true or Workspace:GetAttribute("StormMenuActive") == true do
		task.wait(0.1)
	end
end

waitForGameStart()

local clientFolder = ReplicatedStorage:WaitForChild("GameplayClient", 25)
local sharedFolder = ReplicatedStorage:WaitForChild("GameplayShared", 20)
local tempestTide = ReplicatedStorage:WaitForChild("TempestTide", 20)
local remotesFolder = tempestTide ~= nil and tempestTide:WaitForChild("Remotes", 20) or nil
if clientFolder == nil or sharedFolder == nil or remotesFolder == nil then
	warn("[GameplayClient] required folders missing; gameplay HUD not started")
	return
end

local function safeRequire(folder: Instance, name: string): any
	if folder == nil then
		return nil
	end
	local mod = folder:WaitForChild(name, 12)
	if mod == nil then
		warn("[GameplayClient] missing module " .. name)
		return nil
	end
	local ok, res = pcall(require, mod)
	if not ok then
		warn(string.format("[GameplayClient] require %s failed: %s", name, tostring(res)))
		return nil
	end
	return res
end

local fishingFolder = ReplicatedStorage:FindFirstChild("FishingShared") or ReplicatedStorage:WaitForChild("FishingShared", 10)

-- Temporary game-mode HUD/UI disable (user request: no UI while playing the
-- actual game; title menu unaffected). The loading screen keeps running.
local HUD_SWITCH = safeRequire(clientFolder, "GameHudSwitch")

-- Independent 3D fishing rod holder pickup/held visual (no ScreenGui).
local ROD_CONTROLLER = safeRequire(clientFolder, "FishingRodController")
if ROD_CONTROLLER ~= nil and type(ROD_CONTROLLER.new) == "function" then
	local okRod, rodCtrl = pcall(function()
		return ROD_CONTROLLER.new()
	end)
	if okRod and rodCtrl ~= nil and type(rodCtrl.start) == "function" then
		pcall(function()
			rodCtrl:start()
		end)
	end
end

if HUD_SWITCH ~= nil and type(HUD_SWITCH.start) == "function" then
	pcall(function()
		HUD_SWITCH.start()
	end)
end

local shared = {
	GameConfig = safeRequire(sharedFolder, "GameConfig"),
	GameplayRemoteNames = safeRequire(sharedFolder, "GameplayRemoteNames"),
	NavigationMath = safeRequire(sharedFolder, "NavigationMath"),
	POICatalog = safeRequire(sharedFolder, "POICatalog"),
	StationCatalog = safeRequire(sharedFolder, "StationCatalog"),
	CrewSignalCatalog = safeRequire(sharedFolder, "CrewSignalCatalog"),
	TutorialCatalog = safeRequire(sharedFolder, "TutorialCatalog"),
	RefitCatalog = safeRequire(sharedFolder, "RefitCatalog"),
	RefitRules = safeRequire(sharedFolder, "RefitRules"),
	FishCatalog = safeRequire(fishingFolder or sharedFolder, "FishCatalog"),
	MonsterCatalog = safeRequire(sharedFolder, "MonsterCatalog"),
	VoyageObjectiveCatalog = safeRequire(sharedFolder, "VoyageObjectiveCatalog"),
	VoyagePacingConfig = safeRequire(sharedFolder, "VoyagePacingConfig"),
	CrewRoleCatalog = safeRequire(sharedFolder, "CrewRoleCatalog"),
	ShipCosmeticCatalog = safeRequire(sharedFolder, "ShipCosmeticCatalog"),
	VoyageLogbook = safeRequire(sharedFolder, "VoyageLogbook"),
	UnderwaterSurveyRules = safeRequire(sharedFolder, "UnderwaterSurveyRules"),
}
local CoordinatorModule = safeRequire(clientFolder, "GameplayHudCoordinator")
local OverlayModule = safeRequire(clientFolder, "GameplayOverlay")
local NavigationModule = safeRequire(clientFolder, "NavigationHUD")
local CrewSignalModule = safeRequire(clientFolder, "CrewSignalClient")
local GuideModule = safeRequire(clientFolder, "ContextualGuide")
local VoyageDirectorClientModule = safeRequire(clientFolder, "VoyageDirectorClient")
local CrewCoordinationClientModule = safeRequire(clientFolder, "CrewCoordinationClient")
local CosmeticControllerModule = safeRequire(clientFolder, "CosmeticController")
local UnderwaterSurveyClientModule = safeRequire(clientFolder, "UnderwaterSurveyClient")
if CoordinatorModule == nil or OverlayModule == nil then
	warn("[GameplayClient] coordinator/overlay unavailable; HUD not started")
	return
end
local coordinator = CoordinatorModule.shared()

-- Build keyed remote table from shared names. Wait once (bounded) for the
-- server bootstrap readiness signal / primary remote instead of blocking up to
-- 8 s per missing name; then map everything available and report missing once.
local remotes: { [string]: RemoteEvent } = {}
local names = shared.GameplayRemoteNames or {}
local waitStart = os.clock()
local remotesReady = false
while os.clock() - waitStart < 20 do
	local dbg = Workspace:FindFirstChild("PoolDebug")
	local bootstrapReady = Workspace:GetAttribute("GameplayBootstrapReady") == true
		or (dbg ~= nil and dbg:GetAttribute("GameplayBootstrapReady") == true)
	if bootstrapReady and remotesFolder:FindFirstChild("RequestGameplayState") ~= nil then
		remotesReady = true
		break
	end
	if remotesFolder:FindFirstChild("RequestGameplayState") ~= nil then
		-- Give the rest of the bootstrap pass one beat to finish creating remotes.
		task.wait(0.2)
		remotesReady = true
		break
	end
	task.wait(0.2)
end
local missingRemotes = {}
for key, remoteName in pairs(names) do
	if type(remoteName) == "string" and remoteName ~= "" then
		local remote = remotesFolder:FindFirstChild(remoteName)
		if remote ~= nil and remote:IsA("RemoteEvent") then
			remotes[key] = remote
		else
			table.insert(missingRemotes, remoteName)
		end
	end
end
if not remotesReady and #missingRemotes > 0 then
	warn("[GameplayClient] gameplay bootstrap/remotes not ready; missing: " .. table.concat(missingRemotes, ", "))
end

local overlay = OverlayModule.new(player, playerGui, remotes, coordinator, shared)
local navigation = NavigationModule ~= nil and NavigationModule.new(overlay.Gui, player, coordinator, shared, function(placeId: string): boolean
	local profile = overlay.State ~= nil and overlay.State.Profile or nil
	if type(profile) ~= "table" or type(profile.Atlas) ~= "table" then
		return false
	end
	local places = profile.Atlas.DiscoveredPlaces
	return type(places) == "table" and places[placeId] == true
end) or nil
if navigation ~= nil then
	overlay.Hooks.OpenChart = function()
		navigation:Toggle()
	end
end
local crewSignals = CrewSignalModule ~= nil and CrewSignalModule.new(overlay.Gui, remotes, coordinator, shared, function(title, body, kind)
	overlay:ShowToast(title, body, kind)
end) or nil
local guide = GuideModule ~= nil and GuideModule.new(overlay.Gui, remotes, player) or nil

-- Read-only mirrors/controllers for objectives, crew coordination, cosmetics
-- and underwater survey (no authority; server owns all state/rewards).
local voyageDirectorClient = nil
if VoyageDirectorClientModule ~= nil and type(VoyageDirectorClientModule.new) == "function" then
	local ok, instance = pcall(function()
		return VoyageDirectorClientModule.new(remotes, shared, { Gui = overlay.Gui, Coordinator = coordinator })
	end)
	if ok and instance ~= nil then
		voyageDirectorClient = instance
		pcall(function()
			if type(instance.RequestSnapshot) == "function" then
				instance:RequestSnapshot()
			end
		end)
	end
end
local crewCoordinationClient = nil
if CrewCoordinationClientModule ~= nil and type(CrewCoordinationClientModule.new) == "function" then
	local ok, instance = pcall(function()
		return CrewCoordinationClientModule.new(remotes, shared, { Gui = overlay.Gui, Coordinator = coordinator })
	end)
	if ok and instance ~= nil then
		crewCoordinationClient = instance
		pcall(function()
			if type(instance.RequestSnapshot) == "function" then
				instance:RequestSnapshot()
			end
		end)
	end
end
local cosmeticController = nil
if CosmeticControllerModule ~= nil and type(CosmeticControllerModule.new) == "function" then
	local ok, instance = pcall(function()
		return CosmeticControllerModule.new({
			ShipModel = function()
				return Workspace:FindFirstChild("ExistingShip") or Workspace:FindFirstChild("ShipVisualModel")
			end,
		})
	end)
	if ok and instance ~= nil then
		cosmeticController = instance
		if remotes.CosmeticState ~= nil then
			pcall(function()
				remotes.CosmeticState.OnClientEvent:Connect(function(state)
					if type(state) == "table" and type(cosmeticController.HandleState) == "function" then
						pcall(function()
							cosmeticController:HandleState(state)
						end)
					end
				end)
			end)
		end
		if remotes.ProfileUpdate ~= nil then
			pcall(function()
				remotes.ProfileUpdate.OnClientEvent:Connect(function(profile)
					if type(profile) == "table" and type(profile.EquippedCosmetics) == "table" and type(cosmeticController.ApplyProfile) == "function" then
						pcall(function()
							cosmeticController:ApplyProfile(profile)
						end)
					end
				end)
			end)
		end
	end
end
local underwaterSurveyClient = nil
if UnderwaterSurveyClientModule ~= nil and type(UnderwaterSurveyClientModule.new) == "function" then
	local ok, instance = pcall(function()
		return UnderwaterSurveyClientModule.new({})
	end)
	if ok and instance ~= nil then
		underwaterSurveyClient = instance
		if remotes.UnderwaterSurveyState ~= nil then
			pcall(function()
				remotes.UnderwaterSurveyState.OnClientEvent:Connect(function(snapshot)
					if type(underwaterSurveyClient.SetSnapshot) == "function" then
						pcall(function()
							underwaterSurveyClient:SetSnapshot(snapshot)
						end)
					end
				end)
			end)
		end
		if remotes.UnderwaterSurveyResult ~= nil then
			pcall(function()
				remotes.UnderwaterSurveyResult.OnClientEvent:Connect(function(payload)
					if type(payload) == "table" and payload.Action == "State" and type(payload.Snapshot) == "table" then
						pcall(function()
							underwaterSurveyClient:SetSnapshot(payload.Snapshot)
						end)
					end
				end)
			end)
		end
		if remotes.UnderwaterSurveyRequest ~= nil then
			pcall(function()
				remotes.UnderwaterSurveyRequest:FireServer({ Action = "State" })
			end)
		end
	end
end

-- 3D visual controllers (independent of ScreenGui visibility): static props,
-- mechanical rigs (wheel/compass/repair box), anchor chain/windlass, monster
-- hero presentation and pooled green-water deck visuals. Each controller
-- polls for Workspace.ExistingShip and is duplicate-safe / cleanup-safe.
local startedVisualControllers = {}
local function startClientVisualModule(moduleName, factory)
	local mod = safeRequire(clientFolder, moduleName)
	if mod == nil then
		return nil
	end
	local ok, instance = pcall(function()
		return factory(mod)
	end)
	if ok and instance ~= nil then
		startedVisualControllers[moduleName] = instance
		pcall(function()
			playerGui:SetAttribute(moduleName .. "Started", true)
		end)
		return instance
	end
	warn(string.format("[GameplayClient] %s failed: %s", moduleName, tostring(instance)))
	return nil
end

startClientVisualModule("ShipPropAssemblyController", function(mod)
	return mod.new({ AutoStart = true })
end)
startClientVisualModule("ShipPropRigController", function(mod)
	return mod.new(player, playerGui, { AutoStart = true })
end)
startClientVisualModule("ShipAnchorVisualController", function(mod)
	return mod.new(player, playerGui, { AutoStart = true })
end)
startClientVisualModule("MonsterVisualController", function(mod)
	if type(mod.start) == "function" then
		return mod.start(player, playerGui, remotes, { shared = shared })
	end
	local instance = mod.new(player, playerGui, remotes, { shared = shared })
	instance:Start()
	return instance
end)
do
	local shipShared = ReplicatedStorage:FindFirstChild("ShipShared")
	local deckVfxModule = shipShared ~= nil and shipShared:FindFirstChild("ShipDeckWaterVfx") or nil
	if deckVfxModule ~= nil then
		local okReq, mod = pcall(require, deckVfxModule)
		if okReq and type(mod) == "table" and type(mod.new) == "function" then
			local okNew, instance = pcall(function()
				return mod.new(nil, {})
			end)
			if okNew and instance ~= nil then
				local okStart, err = pcall(function()
					instance:start()
				end)
				if okStart then
					startedVisualControllers.ShipDeckWaterVfx = instance
				else
					warn("[GameplayClient] ShipDeckWaterVfx start failed: " .. tostring(err))
				end
			end
		end
	end
end

-- Cosmetic ambient sea-event visuals (template/fallback clones + float motion).
-- Guarded and idempotent: missing module/shared math leaves gameplay untouched.
local SurfaceEventModule = safeRequire(clientFolder, "SurfaceEventPresentation")
local surfaceEvents = nil
if SurfaceEventModule ~= nil and type(SurfaceEventModule.new) == "function" then
	local okNew, instance = pcall(function()
		return SurfaceEventModule.new(remotes, shared)
	end)
	if okNew and instance ~= nil and type(instance.start) == "function" then
		local okStart, startErr = pcall(function()
			instance:start()
		end)
		if okStart then
			surfaceEvents = instance
		else
			warn("[GameplayClient] SurfaceEventPresentation start failed: " .. tostring(startErr))
		end
	elseif not okNew then
		warn("[GameplayClient] SurfaceEventPresentation new failed: " .. tostring(instance))
	end
end

-- Request authoritative initial state now that all handlers are connected.
if remotes.RequestGameplayState ~= nil then
	pcall(function()
		remotes.RequestGameplayState:FireServer()
	end)
end

pcall(function()
	overlay.Gui:SetAttribute("GameplayClientReady", true)
	playerGui:SetAttribute("GameplayClientReady", true)
end)

local accumulator = 0
local connection = RunService.Heartbeat:Connect(function(dt)
	local step = math.clamp(dt, 0, 0.25)
	accumulator += step
	if accumulator < 0.05 then
		return
	end
	accumulator = 0
	pcall(function()
		overlay:Update(step)
	end)
	if navigation ~= nil then
		pcall(function()
			navigation:Update()
		end)
	end
	if crewSignals ~= nil then
		pcall(function()
			crewSignals:Update()
		end)
	end
	if guide ~= nil then
		pcall(function()
			guide:Update()
		end)
	end
	if voyageDirectorClient ~= nil then
		pcall(function()
			voyageDirectorClient:Update()
		end)
	end
	if crewCoordinationClient ~= nil then
		pcall(function()
			crewCoordinationClient:Update()
		end)
	end
	if underwaterSurveyClient ~= nil then
		pcall(function()
			local now = Workspace:GetServerTimeNow()
			local character = player.Character
			local hrp = character ~= nil and character:FindFirstChild("HumanoidRootPart") or nil
			local playerPos = if hrp ~= nil and hrp:IsA("BasePart") then hrp.Position else nil
			local ship = Workspace:FindFirstChild("ExistingShip") or Workspace:FindFirstChild("ShipVisualModel")
			local shipRoot = ship ~= nil and ship:FindFirstChild("ShipRoot", true) or nil
			local shipPos = if shipRoot ~= nil and shipRoot:IsA("BasePart") then shipRoot.Position else nil
			local tick = underwaterSurveyClient:Tick(
				now,
				nil,
				if playerPos ~= nil then playerPos.X else nil,
				if playerPos ~= nil then playerPos.Z else nil,
				playerPos,
				shipPos
			)
			if type(tick) == "table" then
				playerGui:SetAttribute("UnderwaterSurveySafety", tick.Safety ~= nil and tostring(tick.Safety.Status or tick.Safety.Level or "") or "")
				playerGui:SetAttribute("UnderwaterSurveyPrompt", tick.InteractionPrompt ~= nil and tostring(tick.InteractionPrompt.Prompt or tick.InteractionPrompt.Text or "") or "")
			end
		end)
	end
end)

player.CharacterRemoving:Connect(function()
	-- Keep HUD alive across respawns; state refreshes via remote/attrs.
end)

return nil
