--!strict
--[[
VoyageObjectiveCatalog - immutable data definitions for optional voyage
objectives. Pure data and validation helpers only; no runtime or Services.
Runtime state lives outside this module (one objective instance per active
offer) and may only move along state transitions validated here.
]]

local CategoryMeta = {
	Exploration = {
		Id = "Exploration",
		DisplayName = "Exploration",
		Description = "Chart unknown water and follow leads on the horizon.",
	},
	Salvage = {
		Id = "Salvage",
		DisplayName = "Salvage",
		Description = "Search wrecks and recover what the sea left behind.",
	},
	Fishing = {
		Id = "Fishing",
		DisplayName = "Fishing",
		Description = "Read the water and land an unusual catch.",
	},
	Survival = {
		Id = "Survival",
		DisplayName = "Survival",
		Description = "Keep the ship and crew together through rough weather.",
	},
	Monster = {
		Id = "Monster",
		DisplayName = "Monster",
		Description = "Track and respond to a major threat at sea.",
	},
	Recovery = {
		Id = "Recovery",
		DisplayName = "Recovery",
		Description = "Reclaim lost cargo or rescue a drifting beacon.",
	},
}

local CategoryOrder = {
	"Exploration",
	"Salvage",
	"Fishing",
	"Survival",
	"Monster",
	"Recovery",
}

local States = {
	Offered = {
		Id = "Offered",
		Terminal = false,
		Description = "Objective has been offered to the crew and awaits acceptance.",
	},
	Active = {
		Id = "Active",
		Terminal = false,
		Description = "Objective is accepted and its window is running.",
	},
	Completed = {
		Id = "Completed",
		Terminal = true,
		Description = "Objective conditions were met before expiry.",
	},
	Expired = {
		Id = "Expired",
		Terminal = true,
		Description = "Objective window elapsed without completion.",
	},
	Failed = {
		Id = "Failed",
		Terminal = true,
		Description = "Objective was abandoned or invalidated by voyage events.",
	},
}

local StateOrder = { "Offered", "Active", "Completed", "Expired", "Failed" }

local AllowedStateTransitions = {
	Offered = { Active = true, Expired = true, Failed = true },
	Active = { Completed = true, Expired = true, Failed = true },
	Completed = {},
	Expired = {},
	Failed = {},
}

local RewardKeyAllowlist = {
	Marks = true,
	CaptainXP = true,
	AtlasXP = true,
}

local RewardKeyOrder = { "Marks", "CaptainXP", "AtlasXP" }

local VisualCueAllowlist = {
	DistressFlare = true,
	WreckMarker = true,
	ReefMarker = true,
	FishSplash = true,
	MonsterWake = true,
	StormFront = true,
	FlotsamMarker = true,
}

local MaxDescriptionLength = 160
local MaxDisplayNameLength = 48
local MaxRewardAmount = 500

local Objectives = {
	InvestigateDistressSignal = {
		Id = "InvestigateDistressSignal",
		Category = "Exploration",
		DisplayName = "Investigate Distress Signal",
		Description = "A signal flare burns over open water. Close on it before it fades.",
		Rewards = { CaptainXP = 40, Marks = 15 },
		VisualCue = "DistressFlare",
		MinRank = 1,
	},
	WreckEvidence = {
		Id = "WreckEvidence",
		Category = "Salvage",
		DisplayName = "Wreck Evidence",
		Description = "Mark the broken timbers and bring back proof of the wreck.",
		Rewards = { Marks = 30, CaptainXP = 30 },
		VisualCue = "WreckMarker",
		MinRank = 1,
	},
	ReefSurvey = {
		Id = "ReefSurvey",
		Category = "Exploration",
		DisplayName = "Reef Survey",
		Description = "Circle the reef and record its bearing for the ship's chart.",
		Rewards = { CaptainXP = 35, AtlasXP = 10 },
		VisualCue = "ReefMarker",
		MinRank = 1,
	},
	UnusualCatch = {
		Id = "UnusualCatch",
		Category = "Fishing",
		DisplayName = "Unusual Catch",
		Description = "Something rare is breaking the surface. Land it from the rail.",
		Rewards = { CaptainXP = 25, Marks = 10 },
		VisualCue = "FishSplash",
		MinRank = 1,
	},
	MonsterTrail = {
		Id = "MonsterTrail",
		Category = "Monster",
		DisplayName = "Monster Trail",
		Description = "A wake is moving against the swell. Track it and report what you see.",
		Rewards = { CaptainXP = 50 },
		VisualCue = "MonsterWake",
		MinRank = 2,
	},
	StormCrossing = {
		Id = "StormCrossing",
		Category = "Survival",
		DisplayName = "Storm Crossing",
		Description = "Hold course through the squall line and bring the ship out intact.",
		Rewards = { CaptainXP = 45, Marks = 20 },
		VisualCue = "StormFront",
		MinRank = 2,
	},
	RecoverDriftingCargo = {
		Id = "RecoverDriftingCargo",
		Category = "Recovery",
		DisplayName = "Recover Drifting Cargo",
		Description = "A crate of lost supplies is drifting. Haul it aboard before it sinks.",
		Rewards = { Marks = 25, CaptainXP = 20 },
		VisualCue = "FlotsamMarker",
		MinRank = 1,
	},
}

local ObjectiveOrder = {
	"InvestigateDistressSignal",
	"WreckEvidence",
	"ReefSurvey",
	"UnusualCatch",
	"MonsterTrail",
	"StormCrossing",
	"RecoverDriftingCargo",
}

local function isFiniteInteger(value: any): boolean
	return type(value) == "number" and value == value and value ~= math.huge and value ~= -math.huge and value == math.floor(value)
end

local function isNonEmptyString(value: any, maxLength: number?): boolean
	if type(value) ~= "string" or #value == 0 then
		return false
	end
	if maxLength ~= nil and #value > maxLength then
		return false
	end
	return true
end

for _, category in pairs(CategoryMeta) do
	table.freeze(category)
end
for _, state in pairs(States) do
	table.freeze(state)
end
for _, definition in pairs(Objectives) do
	table.freeze(definition.Rewards)
	table.freeze(definition)
end

local Catalog = {}

Catalog.Categories = table.freeze(CategoryMeta)
Catalog.CategoryOrder = table.freeze(CategoryOrder)
Catalog.States = table.freeze(States)
Catalog.StateOrder = table.freeze(StateOrder)
Catalog.Objectives = table.freeze(Objectives)
Catalog.Order = table.freeze(ObjectiveOrder)
Catalog.RewardKeyAllowlist = table.freeze(RewardKeyAllowlist)
Catalog.RewardKeyOrder = table.freeze(RewardKeyOrder)
Catalog.VisualCueAllowlist = table.freeze(VisualCueAllowlist)
Catalog.MaxDescriptionLength = MaxDescriptionLength
Catalog.MaxDisplayNameLength = MaxDisplayNameLength
Catalog.MaxRewardAmount = MaxRewardAmount

function Catalog.Get(objectiveId: string)
	if type(objectiveId) ~= "string" then
		return nil
	end
	return Objectives[objectiveId]
end

function Catalog.IsValidObjectiveId(objectiveId: string): boolean
	return type(objectiveId) == "string" and Objectives[objectiveId] ~= nil
end

function Catalog.IsValidCategory(category: string): boolean
	return type(category) == "string" and CategoryMeta[category] ~= nil
end

function Catalog.IsValidState(state: string): boolean
	return type(state) == "string" and States[state] ~= nil
end

function Catalog.IsTerminalState(state: string): boolean
	local entry = if type(state) == "string" then States[state] else nil
	return entry ~= nil and entry.Terminal == true
end

function Catalog.IsValidRewardKey(rewardKey: string): boolean
	return type(rewardKey) == "string" and RewardKeyAllowlist[rewardKey] == true
end

function Catalog.IsValidVisualCue(cue: string): boolean
	return type(cue) == "string" and VisualCueAllowlist[cue] == true
end

function Catalog.CanTransition(fromState: string, toState: string): boolean
	if not Catalog.IsValidState(fromState) or not Catalog.IsValidState(toState) then
		return false
	end
	if fromState == toState then
		return true
	end
	local allowed = AllowedStateTransitions[fromState]
	return allowed ~= nil and allowed[toState] == true
end

function Catalog.ValidateRewards(rewards: any): (boolean, string?)
	if type(rewards) ~= "table" then
		return false, "Rewards must be a table."
	end
	local count = 0
	for key, amount in pairs(rewards) do
		count += 1
		if not Catalog.IsValidRewardKey(key) then
			return false, "Reward key is not allowlisted: " .. tostring(key)
		end
		if not isFiniteInteger(amount) or amount <= 0 or amount > MaxRewardAmount then
			return false, "Reward amount is invalid for key: " .. tostring(key)
		end
	end
	if count == 0 then
		return false, "Rewards must contain at least one entry."
	end
	return true, nil
end

function Catalog.ValidateDefinition(definition: any): (boolean, string?)
	if type(definition) ~= "table" then
		return false, "Objective definition must be a table."
	end
	if not isNonEmptyString(definition.Id, 48) then
		return false, "Objective Id is missing or too long."
	end
	if Objectives[definition.Id] == nil then
		return false, "Objective Id is not registered in the catalog: " .. tostring(definition.Id)
	end
	if not Catalog.IsValidCategory(definition.Category) then
		return false, "Objective Category is invalid: " .. tostring(definition.Category)
	end
	if not isNonEmptyString(definition.DisplayName, MaxDisplayNameLength) then
		return false, "Objective DisplayName is missing or too long."
	end
	if not isNonEmptyString(definition.Description, MaxDescriptionLength) then
		return false, "Objective Description is missing or too long."
	end
	if not Catalog.IsValidVisualCue(definition.VisualCue) then
		return false, "Objective VisualCue is not allowlisted: " .. tostring(definition.VisualCue)
	end
	local rewardsOk, rewardsReason = Catalog.ValidateRewards(definition.Rewards)
	if not rewardsOk then
		return false, rewardsReason
	end
	if definition.MinRank ~= nil then
		if not isFiniteInteger(definition.MinRank) or definition.MinRank < 1 or definition.MinRank > 10 then
			return false, "Objective MinRank must be an integer between 1 and 10."
		end
	end
	return true, nil
end

function Catalog.ValidateAll(): (boolean, { string })
	local errors = {}
	for _, objectiveId in ipairs(ObjectiveOrder) do
		local definition = Objectives[objectiveId]
		if definition == nil then
			table.insert(errors, "Missing objective definition: " .. objectiveId)
		else
			local ok, reason = Catalog.ValidateDefinition(definition)
			if not ok then
				table.insert(errors, tostring(reason))
			end
			if definition.Id ~= objectiveId then
				table.insert(errors, "Objective key mismatch for " .. objectiveId)
			end
		end
	end
	return #errors == 0, errors
end

function Catalog.GetByCategory(category: string): { any }
	local matches = {}
	if not Catalog.IsValidCategory(category) then
		return matches
	end
	for _, objectiveId in ipairs(ObjectiveOrder) do
		local definition = Objectives[objectiveId]
		if definition ~= nil and definition.Category == category then
			table.insert(matches, definition)
		end
	end
	return matches
end

function Catalog.GetByMinRank(maxRank: number): { any }
	local rankCap = if isFiniteInteger(maxRank) then maxRank else 1
	local matches = {}
	for _, objectiveId in ipairs(ObjectiveOrder) do
		local definition = Objectives[objectiveId]
		if definition ~= nil and (definition.MinRank or 1) <= rankCap then
			table.insert(matches, definition)
		end
	end
	return matches
end

return table.freeze(Catalog)
