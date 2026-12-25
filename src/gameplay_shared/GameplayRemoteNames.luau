--!strict
--[[
GameplayRemoteNames - single source of truth for the shared Remotes folder
(ReplicatedStorage.TempestTide.Remotes). Existing ship/voyage/fishing remotes
are not renamed.
]]

return table.freeze({
	-- Crew signals
	CrewSignalRequest = "CrewSignalRequest",
	CrewSignalBroadcast = "CrewSignalBroadcast",

	-- Tutorial cues
	TutorialCue = "TutorialCue",
	TutorialDismiss = "TutorialDismiss",

	-- Refits
	RequestRefitPurchase = "RequestRefitPurchase",
	RefitPurchaseResult = "RefitPurchaseResult",
	RequestRefitInfo = "RequestRefitInfo",
	RefitState = "RefitState",

	-- Salvage nodes
	RequestSalvageSearch = "RequestSalvageSearch",
	SalvageSearchState = "SalvageSearchState",
	SalvageSearchResult = "SalvageSearchResult",

	-- Settlement / debrief
	VoyageDebrief = "VoyageDebrief",
	RequestContinueVoyage = "RequestContinueVoyage",

	-- Stations / ship systems
	RequestStationAction = "RequestStationAction",
	StationState = "StationState",
	StationResult = "StationResult",
	ShipCondition = "ShipCondition",
	AnchorRequest = "AnchorRequest",
	AnchorState = "AnchorState",
	HarpoonRequest = "HarpoonRequest",
	HarpoonResult = "HarpoonResult",

	-- Broken Fleet environmental trap
	BrokenFleetTrapRequest = "BrokenFleetTrapRequest",
	BrokenFleetTrapState = "BrokenFleetTrapState",
	BrokenFleetTrapResult = "BrokenFleetTrapResult",

	-- Hunger / inventory / cooking
	HungerUpdate = "HungerUpdate",
	InventoryUpdate = "InventoryUpdate",
	CookingState = "CookingState",
	RequestCookFish = "RequestCookFish",
	RequestClaimCookedFish = "RequestClaimCookedFish",
	RequestCookingState = "RequestCookingState",
	RequestEatFish = "RequestEatFish",
	EatResult = "EatResult",

	-- Cargo / progression / profile / phase / events
	RequestGameplayState = "RequestGameplayState",
	CargoUpdate = "CargoUpdate",
	ProfileUpdate = "ProfileUpdate",
	VoyagePhaseChanged = "VoyagePhaseChanged",
	SeaEventNotice = "SeaEventNotice",
	MonsterNotice = "MonsterNotice",
	StationPrompt = "StationPrompt",
	GameplayAudioEvent = "GameplayAudioEvent",

	-- Voyage objectives / crew coordination
	VoyageObjectiveState = "VoyageObjectiveState",
	VoyageObjectiveRequest = "VoyageObjectiveRequest",
	VoyageObjectiveResult = "VoyageObjectiveResult",
	CrewCoordinationState = "CrewCoordinationState",
	CrewCoordinationRequest = "CrewCoordinationRequest",

	-- Cosmetics / progression / logbook / underwater survey
	CosmeticRequest = "CosmeticRequest",
	CosmeticState = "CosmeticState",
	CosmeticResult = "CosmeticResult",
	VoyageLogbookState = "VoyageLogbookState",
	UnderwaterSurveyRequest = "UnderwaterSurveyRequest",
	UnderwaterSurveyState = "UnderwaterSurveyState",
	UnderwaterSurveyResult = "UnderwaterSurveyResult",

	-- Fishing (owned by existing FishingService; listed for documentation only)
	FishingCastRequest = "FishingCastRequest",
	FishingHookRequest = "FishingHookRequest",
	FishingAction = "FishingAction",
	FishingCancel = "FishingCancel",
	FishingState = "FishingState",
	FishingFightUpdate = "FishingFightUpdate",
	FishingCatchResult = "FishingCatchResult",
})
