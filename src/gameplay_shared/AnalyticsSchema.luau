--!strict
--[[
AnalyticsSchema - pure, bounded event/funnel contract for GameplayAnalytics.
No services or Instances. Every allowed event has an explicit counter name and
numeric ceiling; the Log API only accepts a finite numeric value (never strings,
tables, chat or locations), so no PII can be attached by callers.
]]

local AnalyticsSchema = {}

AnalyticsSchema.MaxValue = 1000000
AnalyticsSchema.MaxEventNameLength = 48

local Events = {
	-- Voyage lifecycle --------------------------------------------------------
	VoyageStarted = { Counter = "QA_VoyagesStarted", Max = 10, Category = "Voyage" },
	VoyageStart = { Counter = "QA_VoyageStarts", Max = 4, Category = "Voyage", ValueHint = "crew size band 1..4" },
	VoyageReturned = { Counter = "QA_VoyagesReturned", Max = 10, Category = "Voyage" },
	VoyageLost = { Counter = "QA_VoyagesLost", Max = 10, Category = "Voyage" },
	TunnelCleared = { Counter = "QA_TunnelCleared", Max = 10, Category = "Voyage" },
	DisconnectDuringVoyage = { Counter = "QA_DisconnectsDuringVoyage", Max = 1, Category = "Voyage" },
	ReconnectToVoyage = { Counter = "QA_ReconnectsToVoyage", Max = 1, Category = "Voyage" },

	-- Objectives / exploration -------------------------------------------------
	ObjectiveStarted = { Counter = "QA_ObjectivesStarted", Max = 100, Category = "Objective" },
	ObjectiveCompleted = { Counter = "QA_ObjectivesCompleted", Max = 100, Category = "Objective" },
	ObjectiveFailed = { Counter = "QA_ObjectivesFailed", Max = 100, Category = "Objective" },
	POIDiscovered = { Counter = "QA_POIsDiscovered", Max = 100, Category = "Exploration" },
	FirstPOIDiscovery = { Counter = "QA_FirstPOI", Max = 1, Category = "Exploration" },
	FirstSalvage = { Counter = "QA_FirstSalvage", Max = 1, Category = "Salvage" },
	SalvageStarted = { Counter = "QA_SalvageStarted", Max = 1000, Category = "Salvage" },
	SalvageCompleted = { Counter = "QA_SalvageCompleted", Max = 100, Category = "Salvage" },

	-- Fishing / cooking / refit ------------------------------------------------
	FirstFishCaught = { Counter = "QA_FishCaught", Max = 1, Category = "Fishing" },
	FirstFishCooked = { Counter = "QA_FishCooked", Max = 1, Category = "Cooking" },
	RefitPurchased = { Counter = "QA_RefitsPurchased", Max = 10, Category = "Progression", ValueHint = "new level" },
	RefitShopOpened = { Counter = "QA_RefitShopOpened", Max = 10, Category = "Progression" },

	-- Ship / helm / anchor -----------------------------------------------------
	ShipBoarded = { Counter = "QA_ShipBoarded", Max = 10, Category = "Ship" },
	FirstHelmControl = { Counter = "QA_FirstHelmControl", Max = 1, Category = "Ship" },
	FirstHelmInput = { Counter = "QA_FirstHelmInput", Max = 1, Category = "Ship" },
	ShipDamaged = { Counter = "QA_ShipDamaged", Max = 1000, Category = "Ship", ValueHint = "rounded damage" },
	ShipLeakSealed = { Counter = "QA_ShipLeaksSealed", Max = 1000, Category = "Ship" },
	ShipRepairCompleted = { Counter = "QA_ShipRepairsCompleted", Max = 1000, Category = "Ship" },
	BilgePumped = { Counter = "QA_BilgePumped", Max = 100, Category = "Ship", ValueHint = "bilge water removed" },
	ShipCritical = { Counter = "QA_ShipCritical", Max = 100, Category = "Ship" },
	AnchorChanged = { Counter = "QA_AnchorChanged", Max = 5, Category = "Ship", ValueHint = "AnchorStateCode" },

	-- Monsters -----------------------------------------------------------------
	MajorMonsterSpawned = { Counter = "QA_MonstersSpawned", Max = 2, Category = "Monster" },
	MajorEncounterStarted = { Counter = "QA_MajorEncountersStarted", Max = 4, Category = "Monster", ValueHint = "crew size band" },
	FirstMonsterClue = { Counter = "QA_FirstMonsterClue", Max = 2, Category = "Monster" },
	MajorMonsterResolved = { Counter = "QA_MonstersResolved", Max = 2, Category = "Monster" },
	MajorEncounterOutcome = { Counter = "QA_MajorEncounterOutcomes", Max = 5, Category = "Monster", ValueHint = "OutcomeCode" },

	-- Crew / onboarding / cosmetics / settings ---------------------------------
	PlayerOverboard = { Counter = "QA_PlayerOverboard", Max = 100, Category = "Crew" },
	CrewRescueCompleted = { Counter = "QA_CrewRescueCompleted", Max = 100, Category = "Crew" },
	TutorialStepCompleted = { Counter = "QA_TutorialStepCompleted", Max = 100, Category = "Onboarding" },
	TutorialDismissed = { Counter = "QA_TutorialDismissed", Max = 100, Category = "Onboarding" },
	CosmeticUnlocked = { Counter = "QA_CosmeticsUnlocked", Max = 1000, Category = "Cosmetics" },
	CosmeticEquipped = { Counter = "QA_CosmeticsEquipped", Max = 1000, Category = "Cosmetics" },
	SettingChanged = { Counter = "QA_SettingChanged", Max = 16, Category = "Settings", ValueHint = "SettingCode" },
}

local FUNNEL_STEPS = {
	TunnelSpawn = 1,
	BoardedShip = 2,
	ClearedTunnel = 3,
	FirstHelmControl = 4,
	FirstDiscovery = 5,
	FirstMonsterEncounter = 6,
	FirstReturn = 7,
}

local OUTCOME_CODES = {
	Defeated = 1,
	DrivenOff = 2,
	Escaped = 3,
	Trapped = 4,
}

local ANCHOR_STATE_CODES = {
	Raised = 1,
	Lowering = 2,
	Deployed = 3,
	Dragging = 4,
	Raising = 5,
}

local SETTING_CODES = {
	Sensitivity = 1,
	CameraInvert = 2,
	Vibration = 3,
	ReducedMotion = 4,
	AudioMaster = 5,
	AudioMusic = 6,
	AudioSfx = 7,
	GraphicsQuality = 8,
	MoveSensitivity = 1,
	CameraInvertY = 2,
}

local function finite(value: any): number?
	local n = tonumber(value)
	if n == nil or n ~= n or n == math.huge or n == -math.huge then
		return nil
	end
	return n
end

function AnalyticsSchema.IsAllowedEvent(eventName: any): boolean
	return type(eventName) == "string" and Events[eventName] ~= nil
end

function AnalyticsSchema.GetEvent(eventName: any): any
	if type(eventName) ~= "string" then
		return nil
	end
	return Events[eventName]
end

function AnalyticsSchema.CounterFor(eventName: any): string?
	local def = AnalyticsSchema.GetEvent(eventName)
	return if def ~= nil then def.Counter else nil
end

function AnalyticsSchema.CounterByName(): { [string]: string }
	local out = {}
	for name, def in pairs(Events) do
		out[name] = def.Counter
	end
	return out
end

function AnalyticsSchema.FunnelStep(stepName: any): number?
	if type(stepName) ~= "string" then
		return nil
	end
	return FUNNEL_STEPS[stepName]
end

function AnalyticsSchema.FunnelStepNames(): { string }
	local out = {}
	for name in pairs(FUNNEL_STEPS) do
		table.insert(out, name)
	end
	table.sort(out)
	return out
end

--- Bounded numeric value for an allowed event (nil = omit value).
function AnalyticsSchema.SanitizeValue(eventName: any, value: any): number?
	local def = AnalyticsSchema.GetEvent(eventName)
	if def == nil then
		return nil
	end
	local n = finite(value)
	if n == nil then
		return nil
	end
	local cap = finite(def.Max) or AnalyticsSchema.MaxValue
	return math.clamp(math.floor(n + 0.5), 0, cap)
end

function AnalyticsSchema.CrewSizeBand(count: any): number
	local n = finite(count) or 1
	return math.clamp(math.floor(n), 1, 4)
end

function AnalyticsSchema.OutcomeCode(outcome: any): number
	if type(outcome) == "string" and OUTCOME_CODES[outcome] ~= nil then
		return OUTCOME_CODES[outcome]
	end
	return OUTCOME_CODES.DrivenOff
end

function AnalyticsSchema.AnchorStateCode(state: any): number
	if type(state) == "string" and ANCHOR_STATE_CODES[state] ~= nil then
		return ANCHOR_STATE_CODES[state]
	end
	return ANCHOR_STATE_CODES.Raised
end

function AnalyticsSchema.SettingCode(name: any): number?
	if type(name) ~= "string" then
		return nil
	end
	return SETTING_CODES[name]
end

--- Validates the static schema (unique counters, positive caps, funnel order).
function AnalyticsSchema.Validate(): (boolean, { string })
	local errors = {}
	local seenCounters: { [string]: string } = {}
	for name, def in pairs(Events) do
		if type(name) ~= "string" or #name < 1 or #name > AnalyticsSchema.MaxEventNameLength then
			table.insert(errors, "invalid event name: " .. tostring(name))
		elseif type(def.Counter) ~= "string" or def.Counter == "" then
			table.insert(errors, "missing counter: " .. name)
		elseif seenCounters[def.Counter] ~= nil then
			table.insert(errors, "duplicate counter: " .. def.Counter .. " (" .. seenCounters[def.Counter] .. "," .. name .. ")")
		else
			seenCounters[def.Counter] = name
		end
		local cap = finite(def.Max)
		if cap == nil or cap <= 0 or cap > AnalyticsSchema.MaxValue then
			table.insert(errors, "invalid cap: " .. tostring(name))
		end
	end
	local seenSteps: { [number]: string } = {}
	local stepCount = 0
	for stepName, step in pairs(FUNNEL_STEPS) do
		if type(step) ~= "number" or step ~= step or step < 1 then
			table.insert(errors, "invalid funnel step: " .. tostring(stepName))
		elseif seenSteps[step] ~= nil then
			table.insert(errors, "duplicate funnel step: " .. tostring(stepName))
		else
			seenSteps[step] = stepName
			stepCount += 1
		end
	end
	for i = 1, stepCount do
		if seenSteps[i] == nil then
			table.insert(errors, "funnel step gap at " .. tostring(i))
		end
	end
	return #errors == 0, errors
end

return table.freeze({
	MaxValue = AnalyticsSchema.MaxValue,
	MaxEventNameLength = AnalyticsSchema.MaxEventNameLength,
	Events = table.freeze(Events),
	FunnelSteps = table.freeze(FUNNEL_STEPS),
	OutcomeCodes = table.freeze(OUTCOME_CODES),
	AnchorStateCodes = table.freeze(ANCHOR_STATE_CODES),
	SettingCodes = table.freeze(SETTING_CODES),
	IsAllowedEvent = AnalyticsSchema.IsAllowedEvent,
	GetEvent = AnalyticsSchema.GetEvent,
	CounterFor = AnalyticsSchema.CounterFor,
	CounterByName = AnalyticsSchema.CounterByName,
	FunnelStep = AnalyticsSchema.FunnelStep,
	FunnelStepNames = AnalyticsSchema.FunnelStepNames,
	SanitizeValue = AnalyticsSchema.SanitizeValue,
	CrewSizeBand = AnalyticsSchema.CrewSizeBand,
	OutcomeCode = AnalyticsSchema.OutcomeCode,
	AnchorStateCode = AnalyticsSchema.AnchorStateCode,
	SettingCode = AnalyticsSchema.SettingCode,
	Validate = AnalyticsSchema.Validate,
})
