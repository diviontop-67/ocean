--!strict
-- The explicit V1.2 place never starts this legacy gameplay owner.
if game:GetService("Workspace"):GetAttribute("TT_GameplayExperience") == "SubmarineV12" then return end
--[[
GameplayBootstrap - single server entry point for the pre-model gameplay
foundation and additional systems. Reuses existing ship / voyage / fishing /
ocean systems; owns no second lobby, teleporter, ocean renderer, weather
director, ship bootstrap or camera writer. Creates shared remotes + bindable
hooks, constructs all services with one GameplayContext, wires lifecycle and
exposes Studio-only QA hooks on ServerScriptService.TT_GameplayQAHook.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")
local Workspace = game:GetService("Workspace")
local CollectionService = game:GetService("CollectionService")

local folder = script.Parent
local function req(name: string): any
	local mod = folder:WaitForChild(name, 15)
	if mod == nil then
		warn("[GameplayBootstrap] missing module " .. name)
		return nil
	end
	local ok, result = pcall(require, mod)
	if not ok then
		warn(string.format("[GameplayBootstrap] require %s failed: %s", name, tostring(result)))
		return nil
	end
	return result
end

local ServiceUtil = req("ServiceUtil")
if ServiceUtil == nil then
	return
end
local RateLimiter = req("RateLimiter")
local SessionCleanupModule = req("SessionCleanup")
local GameplayAnalytics = req("GameplayAnalytics")
local PlayerDataServiceModule = req("PlayerDataService")
local ProfileAdapterModule = req("ProfileAdapter")
local VoyageContextServiceModule = req("VoyageContextService")
local HungerServiceModule = req("HungerService")
local InventoryServiceModule = req("InventoryService")
local CookingServiceModule = req("CookingService")
local CargoServiceModule = req("CargoService")
local ProgressionServiceModule = req("ProgressionService")
local TutorialServiceModule = req("TutorialService")
local CrewSignalServiceModule = req("CrewSignalService")
local RefitServiceModule = req("RefitService")
local ShipDamageServiceModule = req("ShipDamageService")
local AnchorServiceModule = req("AnchorService")
local ShipStationServiceModule = req("ShipStationService")
local POIServiceModule = req("POIService")
local SalvageNodeServiceModule = req("SalvageNodeService")
local SeaEventDirectorModule = req("SeaEventDirector")
local MonsterEncounterServiceModule = req("MonsterEncounterService")
local VoyageSettlementServiceModule = req("VoyageSettlementService")
local GreyboxWorld = req("GreyboxWorld")
local VoyageObjectiveServiceModule = req("VoyageObjectiveService")
local VoyageDirectorModule = req("VoyageDirector")
local CrewCoordinationServiceModule = req("CrewCoordinationService")
local CosmeticServiceModule = req("CosmeticService")
local VoyageLogbookServiceModule = req("VoyageLogbookService")
local UnderwaterSurveyServiceModule = req("UnderwaterSurveyService")

-- Ship-shared systems live in ReplicatedStorage.ShipShared.
local ShipDeckWaterControllerModule = nil
do
	local shipShared = ReplicatedStorage:FindFirstChild("ShipShared") or ReplicatedStorage:WaitForChild("ShipShared", 15)
	if shipShared ~= nil then
		local mod = shipShared:FindFirstChild("ShipDeckWaterController") or shipShared:WaitForChild("ShipDeckWaterController", 10)
		if mod ~= nil then
			local ok, res = pcall(require, mod)
			if ok then
				ShipDeckWaterControllerModule = res
			else
				warn("[GameplayBootstrap] require ShipDeckWaterController failed: " .. tostring(res))
			end
		end
	end
end

-- Shared pure modules ---------------------------------------------------------
local GameplayShared = ReplicatedStorage:WaitForChild("GameplayShared", 20)
local function shared(name: string): any
	if GameplayShared == nil then
		return ServiceUtil.requireShared(name)
	end
	local mod = GameplayShared:FindFirstChild(name) or GameplayShared:WaitForChild(name, 10)
	if mod == nil then
		warn("[GameplayBootstrap] missing GameplayShared." .. name)
		return nil
	end
	local ok, result = pcall(require, mod)
	if not ok then
		warn(string.format("[GameplayBootstrap] require GameplayShared.%s failed: %s", name, tostring(result)))
		return nil
	end
	return result
end

local GameConfig = shared("GameConfig")
local RemoteNames = shared("GameplayRemoteNames")
local POICatalog = shared("POICatalog")
local StationCatalog = shared("StationCatalog")
local ItemCatalog = shared("ItemCatalog")
local RefitCatalog = shared("RefitCatalog")
local RefitRules = shared("RefitRules")
local SalvageLootTables = shared("SalvageLootTables")
local HungerRules = shared("HungerRules")
local CookingRules = shared("CookingRules")
local ProgressionConfig = shared("ProgressionConfig")
local ProfileSchema = shared("ProfileSchema")
local SettlementRules = shared("SettlementRules")
local VoyageRules = shared("VoyageRules")
local CargoRules = shared("CargoRules")
local MonsterCatalog = shared("MonsterCatalog")
local BrokenFleetTrapRules = shared("BrokenFleetTrapRules")
local TutorialCatalog = shared("TutorialCatalog")
local CrewSignalCatalog = shared("CrewSignalCatalog")
local VoyageObjectiveCatalog = shared("VoyageObjectiveCatalog")
local VoyagePacingConfig = shared("VoyagePacingConfig")
local CrewRoleCatalog = shared("CrewRoleCatalog")

-- Remote + bindable folders ---------------------------------------------------
local tide = ServiceUtil.ensureFolder(ReplicatedStorage, "TempestTide")
local Remotes = ServiceUtil.ensureFolder(tide, "Remotes")
local GameplayEvents = ServiceUtil.ensureFolder(tide, "GameplayEvents")
local remotes: { [string]: RemoteEvent } = {}
if RemoteNames ~= nil then
	for key, remoteName in pairs(RemoteNames) do
		if type(remoteName) == "string" and remoteName ~= "" then
			-- Fishing remotes are owned by existing FishingService; ensure idempotently too.
			remotes[key] = ServiceUtil.ensureRemoteEvent(Remotes, remoteName) :: RemoteEvent
		end
	end
end
-- Preserve existing ship/voyage remotes names in the same folder.
for _, name in ipairs({
	"HelmInput",
	"IntroStateChanged",
	"IntroShipSternCleared",
	"WaterfallLensEvent",
	"ShipIntroReady",
	"ShipBowImpact",
	"ShipHullImpact",
	"ShipSternClear",
}) do
	if Remotes:FindFirstChild(name) == nil then
		ServiceUtil.ensureRemoteEvent(Remotes, name)
	end
end
local fishingCaughtEvent = ServiceUtil.ensureBindableEvent(GameplayEvents, "FishingCaught")
local profileChangedEvent = ServiceUtil.ensureBindableEvent(GameplayEvents, "ProfileChanged")
ServiceUtil.ensureBindableEvent(GameplayEvents, "GameplayAudioRequest")

-- Context ---------------------------------------------------------------------
local ctx: any = {
	GameConfig = GameConfig,
	POICatalog = POICatalog,
	StationCatalog = StationCatalog,
	ItemCatalog = ItemCatalog,
	RefitCatalog = RefitCatalog,
	RefitRules = RefitRules,
	SalvageLootTables = SalvageLootTables,
	HungerRules = HungerRules,
	CookingRules = CookingRules,
	ProgressionConfig = ProgressionConfig,
	ProfileSchema = ProfileSchema,
	SettlementRules = SettlementRules,
	VoyageRules = VoyageRules,
	CargoRules = CargoRules,
	MonsterCatalog = MonsterCatalog,
	BrokenFleetTrapRules = BrokenFleetTrapRules,
	TutorialCatalog = TutorialCatalog,
	CrewSignalCatalog = CrewSignalCatalog,
	VoyageObjectiveCatalog = VoyageObjectiveCatalog,
	VoyagePacingConfig = VoyagePacingConfig,
	CrewRoleCatalog = CrewRoleCatalog,
	-- Objectives are automatic voyage guidance (not a contract board): offered
	-- objectives become Active immediately so server/world events can progress.
	AutoAcceptObjectives = true,
	Remotes = remotes,
	Events = GameplayEvents,
	ServiceUtil = ServiceUtil,
}
ctx.RateLimiterNew = function(windowSeconds: number, maxCalls: number)
	return RateLimiter and RateLimiter.new(windowSeconds, maxCalls) or nil
end

-- Objective rewards route atomically through ProfileAdapter:Mutate (never
-- direct DataStore writes). Transaction shape comes from VoyageObjectiveService;
-- each contributor receives their own copy of the allowlisted Marks/XP rewards.
ctx.ObjectiveRewardRouter = function(transaction: any): boolean
	if type(transaction) ~= "table" or type(transaction.Rewards) ~= "table" then
		return false
	end
	local adapter = if type(ctx.ProfileAdapter) == "table" then ctx.ProfileAdapter else nil
	if adapter == nil or type(adapter.Mutate) ~= "function" then
		return false
	end
	local rewards = transaction.Rewards
	local marks = math.max(0, math.floor(tonumber(rewards.Marks) or 0))
	local xp = math.max(0, math.floor(tonumber(rewards.CaptainXP) or 0))
		+ math.max(0, math.floor(tonumber(rewards.AtlasXP) or 0))
	local contributors = if type(transaction.Contributors) == "table" then transaction.Contributors else {}
	local hasContributor = false
	for _ in pairs(contributors) do
		hasContributor = true
		break
	end
	if not hasContributor and ctx.ServiceUtil ~= nil and type(ctx.ServiceUtil.getCrewPlayersInSession) == "function" then
		for _, crewPlayer in ipairs(ctx.ServiceUtil.getCrewPlayersInSession(transaction.SessionId) or {}) do
			local uid = tonumber(crewPlayer.UserId)
			if uid ~= nil and uid > 0 then
				contributors[uid] = {
					UserId = uid,
					DisplayName = tostring(crewPlayer.DisplayName or crewPlayer.Name or ("Crew " .. tostring(uid))),
					Total = 1,
					Contributions = {},
				}
				hasContributor = true
			end
		end
	end
	local awarded = 0
	for userId, contributor in pairs(contributors) do
		local target = nil
		for _, player in ipairs(Players:GetPlayers()) do
			if player.UserId == contributor.UserId or player.UserId == tonumber(userId) then
				target = player
				break
			end
		end
		if target ~= nil and adapter:Get(target) ~= nil then
			local ok, result = adapter:Mutate(target, function(profile: any)
				if type(profile) ~= "table" then
					return false, "InvalidProfile"
				end
				local schema = if type(ctx.ProfileSchema) == "table" then ctx.ProfileSchema else ProfileSchema
				profile.Marks = math.max(0, math.floor(tonumber(profile.Marks) or 0)) + marks
				local totalXP = math.max(0, math.floor(tonumber(profile.CaptainXP) or 0)) + xp
				profile.CaptainXP = totalXP
				profile.RankXP = totalXP
				if schema ~= nil and type(schema.GetRank) == "function" then
					profile.CaptainRank = schema.GetRank(totalXP)
				end
				return true, profile
			end)
			if ok then
				awarded += 1
				if ctx.Cargo ~= nil and type(ctx.Cargo.GetSummary) == "function" then
					-- Cargo summary is derived from profile on read; no extra write.
				end
			end
		end
	end
	return awarded > 0
end

local cleanupRegistry = SessionCleanupModule and SessionCleanupModule.new() or nil
ctx.CleanupRegistry = cleanupRegistry
ctx.Analytics = GameplayAnalytics
if GameplayAnalytics ~= nil and type(GameplayAnalytics.Init) == "function" then
	pcall(GameplayAnalytics.Init)
end

-- Profile layer ---------------------------------------------------------------
local dataService = PlayerDataServiceModule and PlayerDataServiceModule.new({ storeName = "TempestTide_Player_v1" }) or nil
ctx.PlayerData = dataService
local profileAdapter = dataService and ProfileAdapterModule and ProfileAdapterModule.new(dataService) or nil
ctx.ProfileAdapter = profileAdapter

local function buildProfilePayload(profile: any): any
	if type(profile) ~= "table" then
		return nil
	end
	if ctx.Progression ~= nil and type(ctx.Progression.PublicProfile) == "function" then
		local ok, payload = pcall(function()
			return ctx.Progression:PublicProfile(profile)
		end)
		if ok and type(payload) == "table" then
			return payload
		end
	end
	return {
		Marks = profile.Marks,
		CaptainXP = profile.CaptainXP or profile.RankXP,
		CaptainRank = profile.CaptainRank,
		Refits = profile.PurchasedRefits or {},
		Atlas = profile.Atlas,
		Bestiary = profile.Bestiary,
		LifetimeStats = profile.LifetimeStats,
		SpecimensCollected = profile.SpecimensCollected or 0,
		TrapSpecimen = profile.TrapSpecimen or {},
		UnlockedCosmetics = profile.UnlockedCosmetics or {},
		EquippedCosmetics = profile.EquippedCosmetics or {},
		ProgressionUnlocks = profile.ProgressionUnlocks or {},
		VoyageLogbook = profile.VoyageLogbook or {},
	}
end

local function sendInitialState(player: Player)
	if player == nil or player.Parent ~= Players then
		return
	end
	local profile = profileAdapter ~= nil and profileAdapter:Get(player) or nil
	if profile ~= nil and remotes.ProfileUpdate ~= nil then
		local payload = buildProfilePayload(profile)
		if payload ~= nil then
			pcall(function()
				remotes.ProfileUpdate:FireClient(player, payload)
			end)
		end
	end
	if ctx.Hunger ~= nil and remotes.HungerUpdate ~= nil then
		pcall(function()
			remotes.HungerUpdate:FireClient(player, ctx.Hunger:Get(player))
		end)
	end
	if ctx.Inventory ~= nil and remotes.InventoryUpdate ~= nil then
		pcall(function()
			remotes.InventoryUpdate:FireClient(player, ctx.Inventory:Summary(player))
		end)
	end
	if ctx.Cargo ~= nil and remotes.CargoUpdate ~= nil then
		pcall(function()
			remotes.CargoUpdate:FireClient(player, ctx.Cargo:GetSummary())
		end)
	end
	if ctx.Refit ~= nil then
		ctx.Refit:SendState(player)
	end
	if ctx.Cosmetics ~= nil and type(ctx.Cosmetics.SendState) == "function" then
		pcall(function()
			ctx.Cosmetics:SendState(player)
		end)
	end
	if ctx.VoyageLogbook ~= nil and type(ctx.VoyageLogbook.SendLogbook) == "function" then
		pcall(function()
			ctx.VoyageLogbook:SendLogbook(player)
		end)
	end
	if ctx.UnderwaterSurvey ~= nil and type(ctx.UnderwaterSurvey.SendState) == "function" then
		pcall(function()
			ctx.UnderwaterSurvey:SendState(player)
		end)
	end
	if ctx.Tutorial ~= nil and type(ctx.Tutorial.ResendActive) == "function" then
		pcall(function()
			ctx.Tutorial:ResendActive(player)
		end)
	end
	if ctx.ShipDamage ~= nil then
		-- ShipDamage publishes global condition on its own cadence.
	end
end

-- Helm first-control analytics + contextual Helm tip tracking.
local firstHelmControl: { [Player]: boolean } = {}
local helmTipShown: { [Player]: boolean } = {}
local lastHelmTipAttempt: { [Player]: number } = {}
local lastStateRequestAt: { [number]: number } = {}

-- Docked/debrief hold: keep the hull at the tunnel/return point while the crew
-- reads the debrief or refits, instead of letting default sail trim drift away.
local function applyShipMoored(moored: boolean)
	local root = ServiceUtil.getShipRoot()
	if root == nil then
		return
	end
	pcall(function()
		root:SetAttribute("TT_Moored", moored == true)
		if moored == true then
			root.AssemblyLinearVelocity = Vector3.zero
			root.AssemblyAngularVelocity = Vector3.zero
		end
	end)
end

-- Services --------------------------------------------------------------------
local voyage = VoyageContextServiceModule and VoyageContextServiceModule.new({
	cleanupRegistry = cleanupRegistry,
	onPhaseChanged = function(nextPhase: string, previousPhase: string, selfCtx: any)
		if nextPhase == "Debrief" or nextPhase == "RescuedAfterShipLoss" or nextPhase == "Closed" then
			applyShipMoored(true)
		elseif nextPhase == "TunnelPreparation" or nextPhase == "Departing" or nextPhase == "ActiveVoyage" or nextPhase == "MonsterEncounter" or nextPhase == "ReturningToTunnel" then
			applyShipMoored(false)
		end
		if remotes.VoyagePhaseChanged ~= nil then
			local sessionId = selfCtx ~= nil and selfCtx.SessionId or nil
			for _, player in ipairs(ServiceUtil.getCrewPlayersInSession(sessionId)) do
				pcall(function()
					remotes.VoyagePhaseChanged:FireClient(player, { Phase = nextPhase, Previous = previousPhase })
				end)
			end
		end
		if nextPhase == "ActiveVoyage" and previousPhase ~= "MonsterEncounter" then
			local sessionId = selfCtx ~= nil and selfCtx.SessionId or nil
			local seed = selfCtx ~= nil and selfCtx.Seed or 1
			if ctx.Cooking ~= nil then
				ctx.Cooking:CancelForVoyageEnd()
			end
			if ctx.Hunger ~= nil then
				ctx.Hunger:ResetForVoyage()
			end
			if ctx.Inventory ~= nil then
				ctx.Inventory:ClearAll()
			end
			if ctx.Cargo ~= nil then
				ctx.Cargo:GetSummary(sessionId)
			end
			if ctx.Salvage ~= nil then
				ctx.Salvage:ResetSession(sessionId)
			end
			if ctx.Events ~= nil then
				ctx.Events:ResetForVoyage(sessionId, seed)
			end
			if ctx.Monsters ~= nil then
				ctx.Monsters:ResetForVoyage(sessionId, seed)
			end
			if ctx.ShipDamage ~= nil then
				ctx.ShipDamage:ResetForVoyage()
			end
			if ctx.DeckWater ~= nil then
				pcall(function()
					ctx.DeckWater:reset()
				end)
			end
			if ctx.Anchor ~= nil then
				ctx.Anchor:SetState("Raised")
			end
			if ctx.Settlement ~= nil then
				ctx.Settlement:ResetSession(sessionId)
			end
			if ctx.UnderwaterSurvey ~= nil and type(ctx.UnderwaterSurvey.ResetForVoyage) == "function" then
				pcall(function()
					ctx.UnderwaterSurvey:ResetForVoyage(sessionId, seed)
				end)
			end
			if ctx.Cosmetics ~= nil and type(ctx.Cosmetics.UnlockEligible) == "function" then
				for _, crewPlayer in ipairs(ServiceUtil.getCrewPlayersInSession(sessionId)) do
					pcall(function()
						ctx.Cosmetics:UnlockEligible(crewPlayer)
					end)
				end
			end
			if ctx.Refit ~= nil then
				ctx.Refit:ApplyProfileRefitsToShip(nil)
			end
			if ctx.Progression ~= nil and type(ctx.Progression.ResetVoyageTracking) == "function" then
				ctx.Progression:ResetVoyageTracking(sessionId)
			end
			if ctx.Analytics ~= nil then
				local crew = ServiceUtil.getCrewPlayersInSession(sessionId)
				ctx.Analytics.Log(crew[1], "VoyageStarted", 1)
				for _, p in ipairs(crew) do
					ctx.Analytics.LogFunnel(p, "ClearedTunnel")
				end
			end
			pcall(ctx.AudioEvent, "Voyage.DepartureCleared")
			if cleanupRegistry ~= nil and type(sessionId) == "string" then
				local function registerCleanup(key: string, callback: () -> ())
					cleanupRegistry:Register(sessionId, key, function()
						if ctx.Voyage ~= nil and ctx.Voyage.SessionId ~= sessionId then
							return
						end
						callback()
					end)
				end
				registerCleanup("Events", function()
					if ctx.Events ~= nil then
						ctx.Events:CleanupAll()
					end
				end)
				registerCleanup("Monsters", function()
					if ctx.Monsters ~= nil then
						ctx.Monsters:ResetForVoyage(nil, 1)
					end
				end)
				registerCleanup("Salvage", function()
					if ctx.Salvage ~= nil then
						ctx.Salvage:ResetSession(nil)
					end
				end)
				registerCleanup("Cooking", function()
					-- Settle the cooker before inventory is wiped so a finished fish
					-- is granted once and an unfinished raw fish is returned first.
					if ctx.Cooking ~= nil then
						ctx.Cooking:CancelForVoyageEnd()
					end
					if ctx.Inventory ~= nil then
						ctx.Inventory:ClearAll()
					end
				end)
				registerCleanup("Cargo", function()
					if ctx.Cargo ~= nil then
						ctx.Cargo:CleanupSession(sessionId)
					end
				end)
				registerCleanup("POI", function()
					if ctx.POI ~= nil then
						ctx.POI:ClearAnnouncements()
					end
				end)
				registerCleanup("Progression", function()
					if ctx.Progression ~= nil and type(ctx.Progression.ResetVoyageTracking) == "function" then
						ctx.Progression:ResetVoyageTracking(nil)
					end
				end)
			end
		elseif nextPhase == "Debrief" or nextPhase == "Aborted" or nextPhase == "Closed" then
			if ctx.Cooking ~= nil then
				ctx.Cooking:CancelForVoyageEnd()
			end
			if ctx.Events ~= nil then
				ctx.Events:CleanupAll()
			end
			if ctx.UnderwaterSurvey ~= nil and type(ctx.UnderwaterSurvey.ClearSession) == "function" then
				local activeSession = selfCtx ~= nil and selfCtx.SessionId or nil
				pcall(function()
					ctx.UnderwaterSurvey:ClearSession(activeSession)
				end)
			end
		end
		-- Returning to the tunnel immediately precedes settlement summaries
		-- (FishCooked), so settle the cooker before they are built.
		if nextPhase == "ReturningToTunnel" and ctx.Cooking ~= nil then
			ctx.Cooking:CancelForVoyageEnd()
		end
	end,
	onPlayerAccepted = function(player: Player, voyageCtx: any)
		task.spawn(function()
			if profileAdapter ~= nil then
				-- Wait for PlayerDataService's single-flight load (started on join)
				-- instead of racing a second DataStore lease for the same player.
				for _ = 1, 50 do
					if profileAdapter:Get(player) ~= nil then
						break
					end
					pcall(function()
						profileAdapter:Load(player)
					end)
					task.wait(0.2)
				end
			end
			if ctx.Cosmetics ~= nil and type(ctx.Cosmetics.UnlockEligible) == "function" then
				pcall(function()
					ctx.Cosmetics:UnlockEligible(player)
				end)
			end
			if ctx.CrewCoord ~= nil and type(ctx.CrewCoord.AddPlayer) == "function" then
				pcall(function()
					ctx.CrewCoord:AddPlayer(player)
				end)
			end
			if ctx.Hunger ~= nil then
				ctx.Hunger:AddPlayer(player, false)
			end
			if ctx.Salvage ~= nil then
				-- no-op; per-node state is server registry
			end
			sendInitialState(player)
			if ctx.Tutorial ~= nil then
				ctx.Tutorial:Show(player, "TunnelBoarding")
			end
			if ctx.Analytics ~= nil then
				ctx.Analytics.Log(player, "ShipBoarded", 1)
				ctx.Analytics.LogFunnel(player, "TunnelSpawn")
				ctx.Analytics.LogFunnel(player, "BoardedShip")
			end
		end)
	end,
	onPlayerRemoved = function(player: Player, voyageCtx: any)
		if ctx.Hunger ~= nil then
			ctx.Hunger:RemovePlayer(player)
		end
		if ctx.Cooking ~= nil then
			ctx.Cooking:RemovePlayer(player)
		end
		if ctx.Tutorial ~= nil then
			ctx.Tutorial:RemovePlayer(player)
		end
		if ctx.Cosmetics ~= nil and type(ctx.Cosmetics.RemovePlayer) == "function" then
			pcall(function()
				ctx.Cosmetics:RemovePlayer(player)
			end)
		end
		if ctx.VoyageLogbook ~= nil and type(ctx.VoyageLogbook.RemovePlayer) == "function" then
			pcall(function()
				ctx.VoyageLogbook:RemovePlayer(player)
			end)
		end
		if ctx.UnderwaterSurvey ~= nil and type(ctx.UnderwaterSurvey.RemovePlayer) == "function" then
			pcall(function()
				ctx.UnderwaterSurvey:RemovePlayer(player)
			end)
		end
		if ctx.CrewCoord ~= nil and type(ctx.CrewCoord.RemovePlayer) == "function" then
			pcall(function()
				ctx.CrewCoord:RemovePlayer(player)
			end)
		end
		if ctx.CrewSignal ~= nil then
			ctx.CrewSignal:RemovePlayer(player)
		end
		if ctx.Refit ~= nil then
			ctx.Refit:RemovePlayer(player)
		end
		if ctx.Stations ~= nil then
			ctx.Stations:RemovePlayer(player)
		end
		if ctx.Salvage ~= nil then
			ctx.Salvage:RemovePlayer(player)
		end
		if ctx.Monsters ~= nil then
			ctx.Monsters:RemovePlayer(player)
		end
		if ctx.Anchor ~= nil then
			ctx.Anchor:RemovePlayer(player)
		end
		if ctx.POI ~= nil then
			ctx.POI:RemovePlayer(player)
		end
		if ctx.Inventory ~= nil then
			ctx.Inventory:ClearPlayer(player)
		end
		if ctx.Analytics ~= nil then
			ctx.Analytics.RemovePlayer(player)
		end
		firstHelmControl[player] = nil
		helmTipShown[player] = nil
		lastHelmTipAttempt[player] = nil
		if lastStateRequestAt ~= nil then
			lastStateRequestAt[player.UserId] = nil
		end
	end,
}) or nil
ctx.Voyage = voyage

ctx.Cargo = CargoServiceModule and CargoServiceModule.new(ctx) or nil
ctx.Progression = ProgressionServiceModule and ProgressionServiceModule.new(ctx) or nil
ctx.Hunger = HungerServiceModule and HungerServiceModule.new(ctx) or nil
ctx.Inventory = InventoryServiceModule and InventoryServiceModule.new(ctx) or nil
ctx.Cooking = CookingServiceModule and CookingServiceModule.new(ctx) or nil
ctx.Tutorial = TutorialServiceModule and TutorialServiceModule.new(ctx) or nil
ctx.CrewSignal = CrewSignalServiceModule and CrewSignalServiceModule.new(ctx) or nil
ctx.Refit = RefitServiceModule and RefitServiceModule.new(ctx) or nil
ctx.ShipDamage = ShipDamageServiceModule and ShipDamageServiceModule.new(ctx) or nil
ctx.DeckWater = nil
ctx.Anchor = AnchorServiceModule and AnchorServiceModule.new(ctx) or nil
ctx.Stations = ShipStationServiceModule and ShipStationServiceModule.new(ctx) or nil
ctx.POI = POIServiceModule and POIServiceModule.new(ctx) or nil
ctx.Salvage = SalvageNodeServiceModule and SalvageNodeServiceModule.new(ctx) or nil
ctx.Events = SeaEventDirectorModule and SeaEventDirectorModule.new(ctx) or nil
ctx.Monsters = MonsterEncounterServiceModule and MonsterEncounterServiceModule.new(ctx) or nil
ctx.Settlement = VoyageSettlementServiceModule and VoyageSettlementServiceModule.new(ctx) or nil
ctx.VoyageLogbook = VoyageLogbookServiceModule and VoyageLogbookServiceModule.new(ctx) or nil
ctx.Cosmetics = CosmeticServiceModule and CosmeticServiceModule.new(ctx) or nil
ctx.Objectives = VoyageObjectiveServiceModule and VoyageObjectiveServiceModule.new(ctx) or nil
ctx.CrewCoord = CrewCoordinationServiceModule and CrewCoordinationServiceModule.new(ctx) or nil
ctx.VoyageDirector = VoyageDirectorModule and VoyageDirectorModule.new(ctx) or nil
ctx.UnderwaterSurvey = UnderwaterSurveyServiceModule and UnderwaterSurveyServiceModule.new(ctx) or nil

-- Optional objective request route: RequestSnapshot / AcceptObjective only.
if remotes.VoyageObjectiveRequest ~= nil and ctx.Objectives ~= nil then
	local objectiveRequestAt = setmetatable({}, { __mode = "k" })
	remotes.VoyageObjectiveRequest.OnServerEvent:Connect(function(player: Player, payload: any)
		if player == nil or player.Parent ~= Players or ctx.Objectives == nil then
			return
		end
		local nowClock = os.clock()
		local lastAt = objectiveRequestAt[player]
		if lastAt ~= nil and nowClock - lastAt < 0.35 then
			return
		end
		objectiveRequestAt[player] = nowClock
		if payload == nil then
			pcall(function()
				ctx.Objectives:SendSnapshot(player)
			end)
			return
		end
		if type(payload) ~= "table" then
			return
		end
		local action = payload.Action
		if action == "RequestSnapshot" then
			pcall(function()
				ctx.Objectives:SendSnapshot(player)
			end)
		elseif action == "AcceptObjective" and type(payload.ObjectiveInstanceId) == "string" and #payload.ObjectiveInstanceId <= 64 then
			local ok, result = pcall(function()
				return ctx.Objectives:AcceptObjective(player, payload.ObjectiveInstanceId)
			end)
			if remotes.VoyageObjectiveResult ~= nil then
				pcall(function()
					remotes.VoyageObjectiveResult:FireClient(player, {
						Accepted = ok == true and result ~= false,
						ObjectiveInstanceId = payload.ObjectiveInstanceId,
					})
				end)
			end
		end
	end)
end
if remotes.CosmeticRequest ~= nil and ctx.Cosmetics ~= nil then
	-- CosmeticService:Start connects its own validated handler.
end

-- Persistent world-event snapshot sources (Part XII). Services live for the
-- whole server, so sources stay registered across voyages; a missing provider
-- must never block boot.
local VoyageHealthSnapshotModule = req("VoyageHealthSnapshot")
local WorldEventSnapshotProviderModule = req("WorldEventSnapshotProvider")
if WorldEventSnapshotProviderModule ~= nil then
	if ctx.Monsters ~= nil then
		WorldEventSnapshotProviderModule.registerSource("Monsters", WorldEventSnapshotProviderModule.monsterSource(ctx.Monsters))
	end
	if ctx.Events ~= nil then
		WorldEventSnapshotProviderModule.registerSource("SeaEvents", WorldEventSnapshotProviderModule.seaEventsSource(ctx.Events))
	end
end

ctx.onShipLost = function(reason: string?)
	if ctx.Cooking ~= nil then
		pcall(function()
			ctx.Cooking:CancelForVoyageEnd()
		end)
	end
	if ctx.Settlement ~= nil then
		pcall(function()
			ctx.Settlement:HandleShipLost(reason)
		end)
	end
end
ctx.AudioEvent = function(eventName: string)
	-- Semantic audio event hook: fire the one-shot event name to clients so the
	-- existing ShipAudioController router can map it onto owned ship/water
	-- one-shots without creating duplicate global weather/ocean beds.
	if ServiceUtil ~= nil then
		ServiceUtil.setDebugAttribute("TT_LastAudioEvent", eventName)
	end
	if remotes.GameplayAudioEvent ~= nil then
		pcall(function()
			remotes.GameplayAudioEvent:FireAllClients(eventName)
		end)
	end
end
local gameplayAudioRequest = GameplayEvents:FindFirstChild("GameplayAudioRequest")
if gameplayAudioRequest ~= nil and gameplayAudioRequest:IsA("BindableEvent") then
	gameplayAudioRequest.Event:Connect(function(eventName)
		if type(eventName) == "string" and #eventName >= 1 and #eventName <= 64 then
			pcall(ctx.AudioEvent, eventName)
		end
	end)
end
ctx.MonsterProxyFolder = nil

-- Greybox landmarks / POI + station markers ------------------------------------
if GreyboxWorld ~= nil then
	pcall(function()
		GreyboxWorld.Build(ctx)
	end)
end
local monsterFolder = Workspace:FindFirstChild("MonsterEncounter")
if monsterFolder ~= nil and monsterFolder:IsA("Folder") then
	ctx.MonsterProxyFolder = monsterFolder
end

-- Profile event wiring --------------------------------------------------------
if profileAdapter ~= nil then
	profileAdapter:Subscribe(function(player: Player, profile: any)
		pcall(function()
			profileChangedEvent:Fire(player.UserId, profile)
		end)
		if player ~= nil and player.Parent == Players and remotes.ProfileUpdate ~= nil then
			local payload = buildProfilePayload(profile)
			if payload ~= nil then
				pcall(function()
					remotes.ProfileUpdate:FireClient(player, payload)
				end)
			end
		end
		if ctx.Refit ~= nil then
			pcall(function()
				ctx.Refit:ApplyProfileRefitsToShip(player)
			end)
		end
	end)
end

if fishingCaughtEvent ~= nil then
	fishingCaughtEvent.Event:Connect(function(userId, catch)
		if ctx.Inventory ~= nil then
			pcall(function()
				ctx.Inventory:AddRawFishFromCatch(userId, catch)
			end)
		end
	end)
end

-- Start services --------------------------------------------------------------
if dataService ~= nil then
	pcall(function()
		dataService:Start()
	end)
end
if ctx.Hunger ~= nil then
	pcall(function()
		ctx.Hunger:Start()
	end)
end
if ctx.Cooking ~= nil then
	pcall(function()
		ctx.Cooking:Start()
	end)
end
if ctx.Tutorial ~= nil then
	pcall(function()
		ctx.Tutorial:Start()
	end)
end
if ctx.CrewSignal ~= nil then
	pcall(function()
		ctx.CrewSignal:Start()
	end)
end
if ctx.Refit ~= nil then
	pcall(function()
		ctx.Refit:Start()
	end)
end
if ctx.ShipDamage ~= nil then
	pcall(function()
		ctx.ShipDamage:Start()
	end)
end
-- Server-owned deck water / green-water simulation (single sampler and ship root).
if ShipDeckWaterControllerModule ~= nil and ctx.ShipDamage ~= nil then
	task.spawn(function()
		local shipModel = Workspace:WaitForChild("ExistingShip", 25)
		if shipModel == nil then
			return
		end
		local root = shipModel.PrimaryPart or shipModel:FindFirstChild("ShipRoot")
		if root == nil then
			return
		end
		local ok, controller = pcall(ShipDeckWaterControllerModule.new, { root = root, model = shipModel }, {
			shipDamage = ctx.ShipDamage,
			getShipDamage = function()
				return ctx.ShipDamage
			end,
		})
		if not ok or controller == nil then
			warn("[GameplayBootstrap] ShipDeckWaterController.new failed: " .. tostring(controller))
			return
		end
		ctx.DeckWater = controller
		local okStart, err = pcall(function()
			controller:start()
		end)
		if not okStart then
			warn("[GameplayBootstrap] ShipDeckWaterController:start failed: " .. tostring(err))
		end
	end)
end
if ctx.Anchor ~= nil then
	pcall(function()
		ctx.Anchor:Start()
	end)
end
if ctx.Stations ~= nil then
	pcall(function()
		ctx.Stations:Start()
	end)
end
if ctx.POI ~= nil then
	pcall(function()
		ctx.POI:Start()
	end)
end
if ctx.Salvage ~= nil then
	pcall(function()
		ctx.Salvage:Start()
	end)
end
if ctx.Events ~= nil then
	pcall(function()
		ctx.Events:Start()
	end)
end
if ctx.Monsters ~= nil then
	pcall(function()
		ctx.Monsters:Start()
	end)
end
if ctx.Settlement ~= nil then
	pcall(function()
		ctx.Settlement:Start()
	end)
end
if ctx.Cosmetics ~= nil then
	pcall(function()
		ctx.Cosmetics:Start()
	end)
end
if ctx.Objectives ~= nil then
	pcall(function()
		ctx.Objectives:Start()
	end)
end
if ctx.CrewCoord ~= nil then
	pcall(function()
		ctx.CrewCoord:Start()
	end)
end
if ctx.VoyageDirector ~= nil then
	pcall(function()
		ctx.VoyageDirector:Start()
	end)
end
if ctx.UnderwaterSurvey ~= nil then
	pcall(function()
		ctx.UnderwaterSurvey:Start()
	end)
end
if voyage ~= nil then
	pcall(function()
		voyage:Start()
	end)
end

-- Allowlisted multiplayer QA record (Part XIV 14.1): server-only, 2 s cadence.
if VoyageHealthSnapshotModule ~= nil and type(VoyageHealthSnapshotModule.publish) == "function" then
	task.spawn(function()
		while true do
			local dbg = Workspace:FindFirstChild("PoolDebug")
			local helmUserId = if dbg ~= nil then tonumber(dbg:GetAttribute("ShipHelmUserId")) else nil
			pcall(VoyageHealthSnapshotModule.publish, Workspace, {
				Ctx = ctx,
				Players = Players,
				Workspace = Workspace,
				HelmUserId = helmUserId,
				ShipAuthority = "server",
			})
			if ctx.Objectives ~= nil and type(ctx.Objectives.FlushPendingRewards) == "function" then
				pcall(function()
					ctx.Objectives:FlushPendingRewards()
				end)
			end
			task.wait(2)
		end
	end)
end

-- Ensure profiles + initial state for players already present.
for _, player in ipairs(Players:GetPlayers()) do
	task.spawn(function()
		if profileAdapter ~= nil then
			pcall(function()
				profileAdapter:Load(player)
			end)
		end
		sendInitialState(player)
		if ServiceUtil.getPlayerSessionId(player) ~= nil and ctx.Hunger ~= nil then
			ctx.Hunger:AddPlayer(player, false)
		end
	end)
end
table.insert(voyage and voyage.Connections or {}, Players.PlayerAdded:Connect(function(player)
	task.spawn(function()
		if profileAdapter ~= nil then
			pcall(function()
				profileAdapter:Load(player)
			end)
		end
		sendInitialState(player)
	end)
end))

-- Periodic ship refit application / station marker ensure.
local shipSyncAccum = 0
local shipSyncConn = nil
if ctx.Stations ~= nil then
	shipSyncConn = game:GetService("RunService").Heartbeat:Connect(function(dt)
		shipSyncAccum += math.clamp(dt, 0, 0.5)
		if shipSyncAccum < 2 then
			return
		end
		shipSyncAccum = 0
		if ServiceUtil.getShipRoot() ~= nil then
			if ctx.Refit ~= nil then
				local phase = ctx.Voyage ~= nil and ctx.Voyage.Phase or "AwaitingValidatedPlayers"
				if phase ~= "ActiveVoyage" and phase ~= "MonsterEncounter" and phase ~= "ReturningToTunnel" then
					pcall(function()
						ctx.Refit:ApplyProfileRefitsToShip(nil)
					end)
				end
			end
			if ctx.Stations ~= nil and (ctx.Stations.MarkersFolder == nil or ctx.Stations.MarkersFolder.Parent == nil) then
				pcall(function()
					ctx.Stations:EnsureMarkers()
				end)
			end
		end
	end)
end

if remotes.RequestContinueVoyage ~= nil then
	local HttpService = game:GetService("HttpService")
	local lastContinueAt: { [number]: number } = {}
	remotes.RequestContinueVoyage.OnServerEvent:Connect(function(player)
		local now = os.clock()
		if now - (lastContinueAt[player.UserId] or 0) < 1.0 then
			return
		end
		lastContinueAt[player.UserId] = now
		pcall(function()
			if ctx.Voyage == nil then
				return
			end
			if ctx.Voyage.Phase ~= "Debrief" and ctx.Voyage.Phase ~= "Closed" then
				return
			end
			if ServiceUtil.getPlayerSessionId(player) == nil then
				return
			end
			-- In a multi-player crew, only the current helm/captain may dismiss the
			-- dock/refit window or launch the next voyage for everyone.
			local crewPlayers = if type(ctx.Voyage.SessionId) == "string"
				then ServiceUtil.getCrewPlayersInSession(ctx.Voyage.SessionId)
				else {}
			if #crewPlayers > 1 then
				local dbg = Workspace:FindFirstChild("PoolDebug")
				local helmUserId = if dbg ~= nil then tonumber(dbg:GetAttribute("ShipHelmUserId")) else nil
				if helmUserId == nil or player.UserId ~= helmUserId then
					return
				end
			end
			if ctx.Voyage.Phase == "Debrief" then
				-- First press dismisses debrief and docks the ship in the tunnel:
				-- crew can step onto the tunnel dock and buy refits with Marks.
				ctx.Voyage:SetPhase("Closed")
				if ctx.ShipDamage ~= nil then
					pcall(function()
						ctx.ShipDamage:ResetForVoyage()
					end)
				end
				if ctx.Anchor ~= nil then
					pcall(function()
						ctx.Anchor:SetState("Deployed")
					end)
				end
				local shipRoot = ServiceUtil.getShipRoot()
				if shipRoot ~= nil then
					pcall(function()
						shipRoot.AssemblyLinearVelocity = Vector3.zero
						shipRoot.AssemblyAngularVelocity = Vector3.zero
					end)
				end
				return
			end
			local oldSession = ctx.Voyage.SessionId
			local crew = if type(oldSession) == "string" then ServiceUtil.getCrewPlayersInSession(oldSession) else {}
			if #crew == 0 then
				crew = { player }
			end
			if cleanupRegistry ~= nil and type(oldSession) == "string" then
				cleanupRegistry:Run(oldSession)
			end
			local newSessionId = HttpService:GenerateGUID(false)
			local startPos = Vector3.new(-420, 4.5, 220)
			local startCF = CFrame.new(startPos)
			local root = ServiceUtil.getShipRoot()
			if root ~= nil then
				pcall(function()
					root.AssemblyLinearVelocity = Vector3.zero
					root.AssemblyAngularVelocity = Vector3.zero
					root:SetAttribute("TT_HatchesSecured", true)
					local ship = ServiceUtil.getShipModel()
					if ship ~= nil then
						ship:PivotTo(startCF)
					end
					root.CFrame = startCF
				end)
			end
			for _, crewPlayer in ipairs(crew) do
				if crewPlayer.Parent == Players then
					pcall(function()
						local char = crewPlayer.Character
						local humanoid = char and char:FindFirstChildOfClass("Humanoid")
						if humanoid ~= nil and humanoid.Health > 0 then
							humanoid.Health = humanoid.MaxHealth
						end
						local hrp = char and char:FindFirstChild("HumanoidRootPart")
						if hrp ~= nil and hrp:IsA("BasePart") then
							hrp.CFrame = startCF * CFrame.new(0, 1.5, 6)
						end
					end)
				end
			end
			ctx.Voyage:BeginNextVoyage(newSessionId)
		end)
	end)
end

if remotes.RequestGameplayState ~= nil then
	remotes.RequestGameplayState.OnServerEvent:Connect(function(player)
		local now = os.clock()
		if now - (lastStateRequestAt[player.UserId] or 0) < 0.25 then
			return
		end
		lastStateRequestAt[player.UserId] = now
		pcall(function()
			if ctx.ProfileAdapter ~= nil and ctx.ProfileAdapter:Get(player) == nil then
				-- Never yield a client remote handler on DataStore; queue one
				-- background load then send state when ready.
				task.spawn(function()
					pcall(function()
						ctx.ProfileAdapter:Load(player)
					end)
					if player.Parent == Players then
						pcall(sendInitialState, player)
					end
				end)
			else
				sendInitialState(player)
			end
			if ctx.Voyage ~= nil and remotes.VoyagePhaseChanged ~= nil then
				remotes.VoyagePhaseChanged:FireClient(player, { Phase = ctx.Voyage.Phase, Previous = ctx.Voyage.Phase })
			end
			if ctx.Hunger ~= nil then
				ctx.Hunger:AddPlayer(player, false)
			end
			if ctx.ShipDamage ~= nil then
				ctx.ShipDamage.Dirty = true
				ctx.ShipDamage:_publish()
			end
			if ctx.Anchor ~= nil then
				ctx.Anchor:_publish()
			end
			if ctx.Refit ~= nil then
				ctx.Refit:SendState(player)
			end
			if ctx.Tutorial ~= nil and type(ctx.Tutorial.ResendActive) == "function" then
				pcall(function()
					ctx.Tutorial:ResendActive(player)
				end)
			end
			if ctx.Objectives ~= nil and type(ctx.Objectives.FlushPendingRewards) == "function" then
				pcall(function()
					ctx.Objectives:FlushPendingRewards()
				end)
			end
		end)
	end)
end

-- First helm control analytics + Helm tip, validated against the real seat.
if remotes.HelmInput ~= nil then
	remotes.HelmInput.OnServerEvent:Connect(function(player, payload)
		if type(payload) ~= "table" then
			return
		end
		local ship = ServiceUtil.getShipModel()
		local seats = ship ~= nil and ship:FindFirstChild("Seats") or nil
		local helmSeat = seats ~= nil and seats:FindFirstChild("HelmSeat") or nil
		local char = player.Character
		local humanoid = char ~= nil and char:FindFirstChildOfClass("Humanoid") or nil
		if helmSeat == nil or not helmSeat:IsA("Seat") or humanoid == nil or helmSeat.Occupant ~= humanoid then
			return
		end
		local throttle = tonumber(payload.Throttle) or 0
		local rudder = tonumber(payload.Rudder) or 0
		local trim = tonumber(payload.SailTrim) or 0
		local brake = tonumber(payload.Brake) or 0
		if throttle == 0 and rudder == 0 and trim == 0 and brake == 0 then
			return
		end
		if not firstHelmControl[player] then
			firstHelmControl[player] = true
			if ctx.Analytics ~= nil then
				ctx.Analytics.Log(player, "FirstHelmControl", 1)
				ctx.Analytics.LogFunnel(player, "FirstHelmControl")
			end
		end
		if not helmTipShown[player] and ctx.Tutorial ~= nil then
			local profile = profileAdapter ~= nil and profileAdapter:Get(player) or nil
			if type(profile) == "table" and type(profile.TutorialSeen) == "table" and profile.TutorialSeen.Helm == true then
				helmTipShown[player] = true
			else
				local now = os.clock()
				if now - (lastHelmTipAttempt[player] or 0) >= 1.0 then
					lastHelmTipAttempt[player] = now
					if ctx.Tutorial:Show(player, "Helm") then
						helmTipShown[player] = true
					end
				end
			end
		end
	end)
end

-- Studio / server QA hook (server-only BindableEvent, never a RemoteEvent).
local qaHook = ServiceUtil.ensureBindableEvent(ServerScriptService, "TT_GameplayQAHook")
local function setQA(name: string, value: any)
	pcall(function()
		ServiceUtil.setDebugAttribute(name, value)
	end)
end
local function movePlayerTo(player: Player, position: Vector3)
	local root = ServiceUtil.getCharacterRoot(player)
	if root ~= nil then
		pcall(function()
			root.CFrame = CFrame.new(position + Vector3.new(0, 4, 0))
		end)
	end
end
local function firstCrewPlayer(payload: any): Player?
	if type(payload) == "table" then
		local uid = tonumber(payload.UserId)
		if uid ~= nil then
			local p = Players:GetPlayerByUserId(uid)
			if p ~= nil then
				return p
			end
		end
	end
	for _, player in ipairs(Players:GetPlayers()) do
		if ServiceUtil.getPlayerSessionId(player) ~= nil then
			return player
		end
	end
	return Players:GetPlayers()[1]
end

qaHook.Event:Connect(function(action, payload)
	if type(action) ~= "string" then
		return
	end
	local ok, err = pcall(function()
		if action == "ForceMonsterClue" then
			if ctx.Monsters ~= nil then
				ctx.Monsters:ForceClue()
			end
		elseif action == "ForceMonsterReveal" then
			local id = if type(payload) == "table" then payload.MonsterId else payload
			if ctx.Monsters ~= nil then
				ctx.Monsters:ForceRevealNow(if type(id) == "string" then id else nil)
			end
		elseif action == "ForceMonsterResolve" then
			local outcome = if type(payload) == "table" then payload.Outcome else payload
			if ctx.Monsters ~= nil then
				ctx.Monsters:ForceResolve(if type(outcome) == "string" then outcome else "DrivenOff")
			end
		elseif action == "ForceEvent" then
			local eventType = if type(payload) == "table" then payload.EventType else payload
			if ctx.Events ~= nil then
				ctx.Events:ForceSpawn(if type(eventType) == "string" then eventType else nil)
			end
		elseif action == "ForceReturnSettlement" then
			if ctx.Settlement ~= nil then
				ctx.Settlement:ForceSettle("Returned")
			end
		elseif action == "ForceShipLoss" then
			if ctx.Settlement ~= nil then
				ctx.Settlement:HandleShipLost("QA")
			end
		elseif action == "GrantRawFish" then
			local player = firstCrewPlayer(payload)
			local speciesId = if type(payload) == "table" and type(payload.Species) == "string" then payload.Species else "Herring"
			local rarity = if type(payload) == "table" and type(payload.Rarity) == "string" then payload.Rarity else "Rare"
			if player ~= nil and ctx.Inventory ~= nil then
				ctx.Inventory:AddRawFishFromCatch(player.UserId, {
					CatchId = "qa_" .. tostring(os.clock()),
					Species = speciesId,
					DisplayName = speciesId,
					Rarity = rarity,
					Weight = 3.2,
				})
			end
		elseif action == "AddMarks" then
			local player = firstCrewPlayer(payload)
			local amount = if type(payload) == "table" and tonumber(payload.Amount) ~= nil then tonumber(payload.Amount) else 200
			if player ~= nil and ctx.Progression ~= nil then
				ctx.Progression:GrantMarks(player, amount, "QA")
			end
		elseif action == "ForcePOI" then
			local placeId = if type(payload) == "table" then payload.POIId else payload
			local sessionId = voyage ~= nil and voyage.SessionId or nil
			for _, player in ipairs(ServiceUtil.getCrewPlayersInSession(sessionId)) do
				if ctx.Progression ~= nil and type(placeId) == "string" then
					ctx.Progression:AwardDiscovery(player, placeId)
				end
			end
		elseif action == "ForceHunger" then
			local player = firstCrewPlayer(payload)
			local value = if type(payload) == "table" and tonumber(payload.Value) ~= nil then tonumber(payload.Value) else 30
			if player ~= nil and ctx.Hunger ~= nil then
				ctx.Hunger:Set(player, value)
			end
		elseif action == "TeleportShipToReturnZone" then
			local root = ServiceUtil.getShipRoot()
			local config = ctx.GameConfig
			local pos = if config ~= nil and config.Tunnel ~= nil then config.Tunnel.ReturnZonePosition else Vector3.new(-420, 6, 322)
			if root ~= nil then
				pcall(function()
					root.AssemblyLinearVelocity = Vector3.zero
					root.AssemblyAngularVelocity = Vector3.zero
					local ship = ServiceUtil.getShipModel()
					local cf = CFrame.new(pos - Vector3.new(0, 3, 0))
					if ship ~= nil then
						ship:PivotTo(cf)
					end
					root.CFrame = cf
				end)
			end
		elseif action == "TeleportPlayerToRefit" then
			local player = firstCrewPlayer(payload)
			local config = ctx.GameConfig
			local pos = if config ~= nil and config.Tunnel ~= nil then config.Tunnel.ReturnZonePosition else Vector3.new(-420, 6, 322)
			local refitPos = if config ~= nil and config.Tunnel ~= nil then config.Tunnel.RefitPointPosition else Vector3.new(-420, 2, 372)
			local root = ServiceUtil.getShipRoot()
			if root ~= nil then
				pcall(function()
					root.AssemblyLinearVelocity = Vector3.zero
					root.AssemblyAngularVelocity = Vector3.zero
					local ship = ServiceUtil.getShipModel()
					local shipCF = CFrame.new(pos + Vector3.new(0, -4, 0))
					if ship ~= nil then
						ship:PivotTo(shipCF)
					end
					root.CFrame = shipCF
				end)
			end
			if player ~= nil then
				movePlayerTo(player, refitPos)
			end
		elseif action == "TeleportPlayerToWreck" then
			local player = firstCrewPlayer(payload)
			local pos = if POICatalog ~= nil and POICatalog.Places.BrokenFleet ~= nil then POICatalog.Places.BrokenFleet.Position else Vector3.new(150, 2, 110)
			local shipRoot = ServiceUtil.getShipRoot()
			if shipRoot ~= nil then
				pcall(function()
					shipRoot.CFrame = CFrame.new(pos + Vector3.new(0, 4, 0))
				end)
			end
			if player ~= nil then
				movePlayerTo(player, pos)
			end
		elseif action == "TeleportShipToOpenOcean" then
			local root = ServiceUtil.getShipRoot()
			if root ~= nil then
				pcall(function()
					local cf = CFrame.new(-380, 0, -20)
					local ship = ServiceUtil.getShipModel()
					if ship ~= nil then
						ship:PivotTo(cf)
					end
					root.CFrame = cf
					root.AssemblyLinearVelocity = Vector3.zero
				end)
			end
		elseif action == "SetAnchor" then
			local state = if type(payload) == "table" then payload.State else payload
			if ctx.Anchor ~= nil and type(state) == "string" then
				ctx.Anchor:SetState(state)
			end
		elseif action == "DamageShip" then
			local amount = if type(payload) == "table" and tonumber(payload.Amount) ~= nil then tonumber(payload.Amount) else 20
			local zone = if type(payload) == "table" and type(payload.ZoneId) == "string" then payload.ZoneId else "MidPort"
			if ctx.ShipDamage ~= nil then
				ctx.ShipDamage:TakeDamage(amount, zone, 0.5)
			end
		elseif action == "GetDebugState" then
			local root = ServiceUtil.getShipRoot()
			local state = {
				Phase = voyage and voyage.Phase or "none",
				SessionId = voyage and voyage.SessionId or "none",
				MonsterActive = ctx.Monsters ~= nil and ctx.Monsters:IsEncounterActive() or false,
				MonsterOutcome = ctx.Monsters ~= nil and ctx.Monsters:GetLastOutcome() or "none",
				Anchor = ctx.Anchor ~= nil and ctx.Anchor:GetState() or "none",
				ShipPos = root and tostring(root.Position) or "none",
				Cargo = ctx.Cargo and ctx.Cargo:GetSummary() or nil,
				Settlement = ctx.Settlement and ctx.Settlement.StateBySession or nil,
			}
			setQA("QA_LastState", string.format(
				"phase=%s session=%s monster=%s/%s anchor=%s ship=%s cargoUsed=%s",
				tostring(state.Phase), tostring(state.SessionId), tostring(state.MonsterActive), tostring(state.MonsterOutcome),
				tostring(state.Anchor), tostring(state.ShipPos), tostring(state.Cargo and state.Cargo.UsedUnits)
			))
			if ctx.Cooking ~= nil then
				local cookingSnapshot = ctx.Cooking:GetSnapshot()
				setQA("QA_CookingState", string.format(
					"state=%s cookId=%s owner=%s finishAt=%s revision=%s",
					tostring(cookingSnapshot.State), tostring(cookingSnapshot.CookId),
					tostring(cookingSnapshot.CookOwner), tostring(cookingSnapshot.FinishAt),
					tostring(cookingSnapshot.Revision)
				))
			end
		end
	end)
	if not ok then
		warn("[GameplayBootstrap] QA hook failed: " .. tostring(err))
		setQA("QA_LastHookError", tostring(err))
	end
	setQA("QA_LastHookAction", action)
end)

ServiceUtil.setDebugAttribute("GameplayBootstrapReady", true)
ServiceUtil.setDebugAttribute("TT_GameplayServices", "Voyage/Profile/Hunger/Inventory/Cooking/Cargo/Progression/POI/Salvage/Events/Monsters/Stations/Damage/Anchor/Refit/Tutorial/CrewSignal/Settlement")
print("[GameplayBootstrap] ready (Phase=" .. ServiceUtil.getVoyagePhase() .. ")")

return nil
