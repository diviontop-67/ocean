-- Pure Lune validation for voyage objective and crew role catalogs.
-- Run: lune run tests/test_voyage_objectives.luau

local VoyageObjectiveCatalog = require("../src/gameplay_shared/VoyageObjectiveCatalog")
local CrewRoleCatalog = require("../src/gameplay_shared/CrewRoleCatalog")
local CrewSignalCatalog = require("../src/gameplay_shared/CrewSignalCatalog")

local passed, failed = 0, 0
local function check(cond, msg)
	if cond then
		passed += 1
	else
		failed += 1
		print("FAIL: " .. msg)
	end
end

-- Objective catalog structure --------------------------------------------------
check(#VoyageObjectiveCatalog.Order >= 6, "objective catalog has at least six entries")
local requiredObjectives = {
	"InvestigateDistressSignal",
	"WreckEvidence",
	"ReefSurvey",
	"UnusualCatch",
	"MonsterTrail",
	"StormCrossing",
}
for _, objectiveId in ipairs(requiredObjectives) do
	local definition = VoyageObjectiveCatalog.Get(objectiveId)
	check(definition ~= nil and definition.Id == objectiveId, "required objective present: " .. objectiveId)
	check(VoyageObjectiveCatalog.IsValidObjectiveId(objectiveId), "valid id helper for " .. objectiveId)
end
for _, category in ipairs({ "Exploration", "Salvage", "Fishing", "Survival", "Monster", "Recovery" }) do
	check(VoyageObjectiveCatalog.IsValidCategory(category), "category defined: " .. category)
end
for _, state in ipairs({ "Offered", "Active", "Completed", "Expired", "Failed" }) do
	check(VoyageObjectiveCatalog.IsValidState(state), "state defined: " .. state)
end
check(#VoyageObjectiveCatalog.CategoryOrder == 6, "six objective categories ordered")
check(#VoyageObjectiveCatalog.StateOrder == 5, "five objective states ordered")

local allOk, errors = VoyageObjectiveCatalog.ValidateAll()
check(allOk and #errors == 0, "catalog ValidateAll succeeds")
for _, objectiveId in ipairs(VoyageObjectiveCatalog.Order) do
	local definition = VoyageObjectiveCatalog.Get(objectiveId)
	local ok, reason = VoyageObjectiveCatalog.ValidateDefinition(definition)
	check(ok, "definition valid: " .. objectiveId .. (reason and (" (" .. reason .. ")") or ""))
	local rewardsOk, rewardsReason = VoyageObjectiveCatalog.ValidateRewards(definition.Rewards)
	check(rewardsOk, "rewards valid: " .. objectiveId .. (rewardsReason and (" (" .. rewardsReason .. ")") or ""))
	check(VoyageObjectiveCatalog.IsValidVisualCue(definition.VisualCue), "visual cue allowlisted: " .. objectiveId)
	for key, amount in pairs(definition.Rewards) do
		check(VoyageObjectiveCatalog.IsValidRewardKey(key), "reward key allowlisted: " .. objectiveId .. "." .. key)
		check(type(amount) == "number" and amount > 0 and amount == math.floor(amount), "reward amount positive integer: " .. objectiveId .. "." .. key)
	end
end

-- Reward and cue whitelist -----------------------------------------------------
check(VoyageObjectiveCatalog.IsValidRewardKey("Marks"), "Marks reward key allowlisted")
check(VoyageObjectiveCatalog.IsValidRewardKey("CaptainXP"), "CaptainXP reward key allowlisted")
check(VoyageObjectiveCatalog.IsValidRewardKey("AtlasXP"), "AtlasXP reward key allowlisted")
check(not VoyageObjectiveCatalog.IsValidRewardKey("Gold"), "unknown reward key rejected")
check(not VoyageObjectiveCatalog.IsValidRewardKey("__index"), "metatable reward key rejected")
check(not VoyageObjectiveCatalog.ValidateRewards({ Gold = 10 }), "unknown reward key fails validation")
check(not VoyageObjectiveCatalog.ValidateRewards({ Marks = 0 }), "zero reward rejected")
check(not VoyageObjectiveCatalog.ValidateRewards({ Marks = -5 }), "negative reward rejected")
check(not VoyageObjectiveCatalog.ValidateRewards({ Marks = 1.5 }), "fractional reward rejected")
check(not VoyageObjectiveCatalog.ValidateRewards({}), "empty rewards rejected")
check(not VoyageObjectiveCatalog.ValidateRewards("bad"), "non-table rewards rejected")
check(VoyageObjectiveCatalog.IsValidVisualCue("DistressFlare"), "DistressFlare cue allowlisted")
check(VoyageObjectiveCatalog.IsValidVisualCue("StormFront"), "StormFront cue allowlisted")
check(not VoyageObjectiveCatalog.IsValidVisualCue("FreeTextCue"), "unknown visual cue rejected")
check(not VoyageObjectiveCatalog.IsValidVisualCue(nil), "nil visual cue rejected")

-- Objective definition validation ----------------------------------------------
local badDefinition = {
	Id = "InvestigateDistressSignal",
	Category = "Exploration",
	DisplayName = "Bad",
	Description = "Bad objective",
	Rewards = { Marks = 10 },
	VisualCue = "FakeCue",
}
check(not VoyageObjectiveCatalog.ValidateDefinition(badDefinition), "definition with non-allowlisted cue rejected")
local badCategory = table.clone(badDefinition)
badCategory.VisualCue = "DistressFlare"
badCategory.Category = "UnknownCategory"
check(not VoyageObjectiveCatalog.ValidateDefinition(badCategory), "definition with unknown category rejected")
local badId = table.clone(badDefinition)
badId.VisualCue = "DistressFlare"
badId.Id = "NotRegistered"
check(not VoyageObjectiveCatalog.ValidateDefinition(badId), "definition with unregistered id rejected")
local badRank = table.clone(badDefinition)
badRank.VisualCue = "DistressFlare"
badRank.MinRank = 11
check(not VoyageObjectiveCatalog.ValidateDefinition(badRank), "definition with out-of-range MinRank rejected")
check(VoyageObjectiveCatalog.Get("MissingObjective") == nil, "unknown objective lookup returns nil")
check(not VoyageObjectiveCatalog.IsValidObjectiveId("MissingObjective"), "unknown objective id rejected")

-- State transitions ------------------------------------------------------------
check(VoyageObjectiveCatalog.CanTransition("Offered", "Active"), "Offered -> Active allowed")
check(VoyageObjectiveCatalog.CanTransition("Offered", "Expired"), "Offered -> Expired allowed")
check(VoyageObjectiveCatalog.CanTransition("Offered", "Failed"), "Offered -> Failed allowed")
check(not VoyageObjectiveCatalog.CanTransition("Offered", "Completed"), "Offered -> Completed rejected")
check(VoyageObjectiveCatalog.CanTransition("Active", "Completed"), "Active -> Completed allowed")
check(VoyageObjectiveCatalog.CanTransition("Active", "Expired"), "Active -> Expired allowed")
check(VoyageObjectiveCatalog.CanTransition("Active", "Failed"), "Active -> Failed allowed")
check(not VoyageObjectiveCatalog.CanTransition("Active", "Offered"), "Active -> Offered rejected")
for _, terminal in ipairs({ "Completed", "Expired", "Failed" }) do
	check(VoyageObjectiveCatalog.IsTerminalState(terminal), terminal .. " is terminal")
	for _, target in ipairs({ "Offered", "Active", "Completed", "Expired", "Failed" }) do
		if target ~= terminal then
			check(not VoyageObjectiveCatalog.CanTransition(terminal, target), terminal .. " -> " .. target .. " rejected")
		end
	end
end
check(not VoyageObjectiveCatalog.IsTerminalState("Offered"), "Offered is not terminal")
check(not VoyageObjectiveCatalog.IsTerminalState("Active"), "Active is not terminal")
check(not VoyageObjectiveCatalog.CanTransition("Offered", "Bogus"), "transition to unknown state rejected")
check(not VoyageObjectiveCatalog.CanTransition("Bogus", "Active"), "transition from unknown state rejected")

-- Category queries -------------------------------------------------------------
local exploration = VoyageObjectiveCatalog.GetByCategory("Exploration")
local explorationIds = {}
for _, definition in ipairs(exploration) do
	explorationIds[definition.Id] = true
end
check(explorationIds.InvestigateDistressSignal == true and explorationIds.ReefSurvey == true, "Exploration category contains survey objectives")
local recovery = VoyageObjectiveCatalog.GetByCategory("Recovery")
check(#recovery >= 1 and recovery[1].Category == "Recovery", "Recovery category populated")
check(#VoyageObjectiveCatalog.GetByCategory("Unknown") == 0, "unknown category returns empty list")
local rank1 = VoyageObjectiveCatalog.GetByMinRank(1)
local rank2 = VoyageObjectiveCatalog.GetByMinRank(2)
check(#rank2 > #rank1, "higher rank exposes more objectives")
check(#rank2 == #VoyageObjectiveCatalog.Order, "rank 2 exposes all authored objectives")

-- Immutability -----------------------------------------------------------------
local frozeDefinition = pcall(function()
	VoyageObjectiveCatalog.Objectives.InvestigateDistressSignal.DisplayName = "Mutated"
end)
check(not frozeDefinition, "objective definitions are frozen")
local frozeOrder = pcall(function()
	table.insert(VoyageObjectiveCatalog.Order, "Injected")
end)
check(not frozeOrder, "objective order is frozen")
local frozeRewards = pcall(function()
	VoyageObjectiveCatalog.Objectives.InvestigateDistressSignal.Rewards.Marks = 9999
end)
check(not frozeRewards, "objective rewards are frozen")

-- Crew role catalog ------------------------------------------------------------
for _, roleId in ipairs({ "Helmsman", "Engineer", "Lookout", "Deckhand" }) do
	local role = CrewRoleCatalog.Get(roleId)
	check(role ~= nil and role.Id == roleId, "crew role present: " .. roleId)
	check(CrewRoleCatalog.IsValidRole(roleId), "crew role valid: " .. roleId)
	check(type(role.DisplayName) == "string" and #role.DisplayName > 0, "crew role display name: " .. roleId)
	check(type(role.Description) == "string" and #role.Description > 0, "crew role description: " .. roleId)
	check(#role.AllowedSuggestions > 0, "crew role has allowed suggestions: " .. roleId)
	for _, signalId in ipairs(role.AllowedSuggestions) do
		check(CrewSignalCatalog.Signals[signalId] ~= nil, "role suggestion exists in CrewSignalCatalog: " .. roleId .. "." .. signalId)
		check(CrewRoleCatalog.ValidateSuggestion(roleId, signalId), "role suggestion validates: " .. roleId .. "." .. signalId)
	end
end
local rolesOk, roleErrors = CrewRoleCatalog.ValidateAll()
check(rolesOk and #roleErrors == 0, "crew role catalog ValidateAll succeeds")
check(CrewRoleCatalog.NormalizeRoleId(" HELMSMAN ") == "Helmsman", "role normalization trims and lowercases")
check(CrewRoleCatalog.NormalizeRoleId("deck-hand") == "Deckhand", "role normalization strips punctuation")
check(CrewRoleCatalog.NormalizeRoleId("lookout") == "Lookout", "role normalization accepts lower-case id")
check(CrewRoleCatalog.NormalizeRoleId("Captain") == nil, "unknown role normalization returns nil")
check(CrewRoleCatalog.NormalizeRoleId(nil) == nil, "nil role normalization returns nil")
check(not CrewRoleCatalog.ValidateRole("Captain"), "unknown role rejected")
check(CrewRoleCatalog.IsSuggestionAllowed("Engineer", "RepairNeeded"), "Engineer may suggest RepairNeeded")
check(CrewRoleCatalog.IsSuggestionAllowed("Engineer", "PumpBilge"), "Engineer may suggest PumpBilge")
check(not CrewRoleCatalog.IsSuggestionAllowed("Engineer", "MonsterSighted"), "Engineer may not suggest MonsterSighted")
check(not CrewRoleCatalog.IsSuggestionAllowed("Engineer", "FreeText"), "unknown signal suggestion rejected")
check(not CrewRoleCatalog.IsSuggestionAllowed("UnknownRole", "RepairNeeded"), "unknown role suggestion rejected")
check(CrewRoleCatalog.GetAllowedSuggestions("UnknownRole") ~= nil, "unknown role allowed suggestions returns empty table")
check(#CrewRoleCatalog.GetAllowedSuggestions("UnknownRole") == 0, "unknown role has no allowed suggestions")
local rolesForWreck = CrewRoleCatalog.GetRolesForSignal("WreckHere")
local wreckLookout, wreckDeckhand = false, false
for _, roleId in ipairs(rolesForWreck) do
	if roleId == "Lookout" then
		wreckLookout = true
	end
	if roleId == "Deckhand" then
		wreckDeckhand = true
	end
end
check(wreckLookout and wreckDeckhand, "WreckHere allowed for Lookout and Deckhand")
local frozeRole = pcall(function()
	CrewRoleCatalog.Roles.Engineer.AllowedSuggestions[1] = "MonsterSighted"
end)
check(not frozeRole, "crew role suggestions are frozen")

print(string.format("test_voyage_objectives: %d passed, %d failed", passed, failed))
if failed > 0 then
	error(string.format("%d voyage objective checks failed", failed))
end
