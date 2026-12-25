--!strict
--[[
ProgressionUnlockCatalog - permanent quality-of-life and progression unlocks.
Each unlock is earned by captain rank or an achievement and may require an
earlier unlock. Pure data plus requirement/validation helpers; no Services
and no live state.
]]

local Categories = {
	QualityOfLife = {
		Id = "QualityOfLife",
		DisplayName = "Quality of Life",
		Description = "Permanent conveniences that reduce busywork aboard.",
	},
	Progression = {
		Id = "Progression",
		DisplayName = "Progression",
		Description = "Permanent milestones that expand what the ship can do.",
	},
}

local CategoryOrder = { "QualityOfLife", "Progression" }

local RequirementTypes = {
	Rank = true,
	Achievement = true,
}

local AchievementKeys = {
	VoyagesReturned = true,
	VoyagesCompleted = true,
	FishCaught = true,
	MonstersDefeated = true,
	BrokenFleetDiscovered = true,
	LanternHouseDiscovered = true,
}

local EffectKeyAllowlist = {
	BilgePumpSpeed = true,
	CookedFishStack = true,
	CargoStackBonus = true,
	WreckChartIntel = true,
	LanternRangeBonus = true,
	SalvageLedger = true,
	StormDriveRetention = true,
	CaptainTitleAccess = true,
}

local MaxRank = 10
local MaxEffectValue = 100

local Unlocks = {
	QuickBilgeKit = {
		Id = "QuickBilgeKit",
		Category = "QualityOfLife",
		DisplayName = "Quick Bilge Kit",
		Description = "A maintained pump kit makes bilge pumping 15% faster.",
		Requirement = { Type = "Rank", Rank = 2 },
		Effect = { Key = "BilgePumpSpeed", Value = 1.15 },
	},
	GalleyRack = {
		Id = "GalleyRack",
		Category = "QualityOfLife",
		DisplayName = "Galley Rack",
		Description = "Cooked fish can be stacked up to five per slot.",
		Requirement = { Type = "Rank", Rank = 2 },
		Effect = { Key = "CookedFishStack", Value = 5 },
	},
	LanternKeeper = {
		Id = "LanternKeeper",
		Category = "QualityOfLife",
		DisplayName = "Lantern Keeper",
		Description = "Charted lantern marks stay bright on the ship chart.",
		Requirement = { Type = "Achievement", Key = "LanternHouseDiscovered", Count = 1 },
		Effect = { Key = "LanternRangeBonus", Value = 1.1 },
	},
	ReinforcedLocker = {
		Id = "ReinforcedLocker",
		Category = "QualityOfLife",
		DisplayName = "Reinforced Locker",
		Description = "Braced lockers allow one extra salvage stack in the hold.",
		Requirement = { Type = "Rank", Rank = 4 },
		Effect = { Key = "CargoStackBonus", Value = 1 },
	},
	FleetResearcher = {
		Id = "FleetResearcher",
		Category = "Progression",
		DisplayName = "Fleet Researcher",
		Description = "Wreck evidence from the Broken Fleet is marked on the chart.",
		Requirement = { Type = "Achievement", Key = "BrokenFleetDiscovered", Count = 1 },
		Effect = { Key = "WreckChartIntel", Value = 1 },
	},
	ChartRoom = {
		Id = "ChartRoom",
		Category = "Progression",
		DisplayName = "Chart Room",
		Description = "A proper chart table keeps every discovered mark in view.",
		Requirement = { Type = "Rank", Rank = 5 },
		Prerequisite = "FleetResearcher",
		Effect = { Key = "WreckChartIntel", Value = 2 },
	},
	SalvageLedger = {
		Id = "SalvageLedger",
		Category = "Progression",
		DisplayName = "Salvage Ledger",
		Description = "Tracks salvage value haul by haul in the captain's log.",
		Requirement = { Type = "Rank", Rank = 6 },
		Effect = { Key = "SalvageLedger", Value = 1 },
	},
	StormRigging = {
		Id = "StormRigging",
		Category = "Progression",
		DisplayName = "Storm Rigging",
		Description = "Reefed sails keep 90% of their drive in heavy weather.",
		Requirement = { Type = "Rank", Rank = 7 },
		Prerequisite = "QuickBilgeKit",
		Effect = { Key = "StormDriveRetention", Value = 0.9 },
	},
	MasterVoyager = {
		Id = "MasterVoyager",
		Category = "Progression",
		DisplayName = "Master Voyager",
		Description = "Recognises a captain who has mastered every crossing.",
		Requirement = { Type = "Rank", Rank = 10 },
		Prerequisite = "StormRigging",
		Effect = { Key = "CaptainTitleAccess", Value = 1 },
	},
}

local UnlockOrder = {
	"QuickBilgeKit",
	"GalleyRack",
	"LanternKeeper",
	"ReinforcedLocker",
	"FleetResearcher",
	"ChartRoom",
	"SalvageLedger",
	"StormRigging",
	"MasterVoyager",
}

for _, category in pairs(Categories) do
	table.freeze(category)
end
for _, unlock in pairs(Unlocks) do
	table.freeze(unlock.Requirement)
	table.freeze(unlock.Effect)
	table.freeze(unlock)
end

local Catalog = {}

Catalog.Categories = table.freeze(Categories)
Catalog.CategoryOrder = table.freeze(CategoryOrder)
Catalog.RequirementTypes = table.freeze(RequirementTypes)
Catalog.AchievementKeys = table.freeze(AchievementKeys)
Catalog.EffectKeyAllowlist = table.freeze(EffectKeyAllowlist)
Catalog.Unlocks = table.freeze(Unlocks)
Catalog.Order = table.freeze(UnlockOrder)
Catalog.MaxRank = MaxRank
Catalog.MaxEffectValue = MaxEffectValue

local function isFiniteNumber(value: any): boolean
	return type(value) == "number" and value == value and value ~= math.huge and value ~= -math.huge
end

local function isFiniteInteger(value: any): boolean
	return isFiniteNumber(value) and value == math.floor(value)
end

function Catalog.IsValidId(unlockId: any): boolean
	return type(unlockId) == "string" and Unlocks[unlockId] ~= nil
end

function Catalog.Get(unlockId: string)
	if type(unlockId) ~= "string" then
		return nil
	end
	return Unlocks[unlockId]
end

function Catalog.IsValidCategory(category: any): boolean
	return type(category) == "string" and Categories[category] ~= nil
end

function Catalog.IsValidRequirementType(requirementType: any): boolean
	return type(requirementType) == "string" and RequirementTypes[requirementType] == true
end

function Catalog.IsAchievementKey(key: any): boolean
	return type(key) == "string" and AchievementKeys[key] == true
end

function Catalog.IsValidEffectKey(key: any): boolean
	return type(key) == "string" and EffectKeyAllowlist[key] == true
end

function Catalog.SanitizeContext(context: any): { Rank: number, Achievements: { [string]: number } }
	local out = { Rank = 1, Achievements = {} }
	if type(context) ~= "table" then
		return out
	end
	local rank = if isFiniteInteger(context.Rank) then math.clamp(context.Rank, 1, MaxRank) else 1
	out.Rank = rank
	if type(context.Achievements) == "table" then
		for key, count in pairs(context.Achievements) do
			if type(key) == "string" then
				local n = tonumber(count)
				if isFiniteNumber(n) then
					out.Achievements[key] = math.max(0, math.floor(n))
				end
			end
		end
	end
	return out
end

function Catalog.MeetsRequirement(unlockId: string, context: any): boolean
	local unlock = Catalog.Get(unlockId)
	if unlock == nil then
		return false
	end
	local clean = Catalog.SanitizeContext(context)
	local requirement = unlock.Requirement
	if requirement.Type == "Rank" then
		return clean.Rank >= requirement.Rank
	end
	if requirement.Type == "Achievement" then
		local count = clean.Achievements[requirement.Key] or 0
		return count >= requirement.Count
	end
	return false
end

function Catalog.PrerequisitesMet(unlockId: string, unlockedSet: any): boolean
	local unlock = Catalog.Get(unlockId)
	if unlock == nil then
		return false
	end
	if unlock.Prerequisite == nil then
		return true
	end
	if type(unlockedSet) ~= "table" then
		return false
	end
	return unlockedSet[unlock.Prerequisite] == true
end

function Catalog.CanUnlock(unlockId: string, context: any, unlockedSet: any?): (boolean, string?)
	local unlock = Catalog.Get(unlockId)
	if unlock == nil then
		return false, "Unknown unlock id: " .. tostring(unlockId)
	end
	if type(unlockedSet) == "table" and unlockedSet[unlockId] == true then
		return false, "Unlock already earned: " .. tostring(unlockId)
	end
	if not Catalog.MeetsRequirement(unlockId, context) then
		return false, "Requirement not met for unlock: " .. tostring(unlockId)
	end
	if not Catalog.PrerequisitesMet(unlockId, unlockedSet) then
		return false, "Prerequisite not earned for unlock: " .. tostring(unlockId)
	end
	return true, nil
end

function Catalog.Unlock(unlockId: string, context: any, unlockedSet: any?): (boolean, any)
	local ok, reason = Catalog.CanUnlock(unlockId, context, unlockedSet)
	if not ok then
		return false, reason
	end
	local nextSet = {}
	if unlockedSet ~= nil then
		if type(unlockedSet) ~= "table" then
			return false, "Unlocked set must be a table."
		end
		for id, value in pairs(unlockedSet) do
			if Catalog.IsValidId(id) and value == true then
				nextSet[id] = true
			end
		end
	end
	nextSet[unlockId] = true
	return true, nextSet
end

function Catalog.GetUnlockedAtRank(rank: number): { any }
	local matches = {}
	local rankCap = if isFiniteInteger(rank) then math.clamp(rank, 1, MaxRank) else 1
	for _, unlockId in ipairs(UnlockOrder) do
		local unlock = Unlocks[unlockId]
		if unlock ~= nil and unlock.Requirement.Type == "Rank" and unlock.Requirement.Rank <= rankCap then
			table.insert(matches, unlock)
		end
	end
	return matches
end

function Catalog.GetByCategory(category: string): { any }
	local matches = {}
	if not Catalog.IsValidCategory(category) then
		return matches
	end
	for _, unlockId in ipairs(UnlockOrder) do
		local unlock = Unlocks[unlockId]
		if unlock ~= nil and unlock.Category == category then
			table.insert(matches, unlock)
		end
	end
	return matches
end

function Catalog.ValidateRequirement(requirement: any): (boolean, string?)
	if type(requirement) ~= "table" then
		return false, "Requirement must be a table."
	end
	if not Catalog.IsValidRequirementType(requirement.Type) then
		return false, "Requirement Type is invalid: " .. tostring(requirement.Type)
	end
	if requirement.Type == "Rank" then
		if not isFiniteInteger(requirement.Rank) or requirement.Rank < 1 or requirement.Rank > MaxRank then
			return false, "Requirement Rank must be an integer between 1 and " .. tostring(MaxRank)
		end
	elseif requirement.Type == "Achievement" then
		if not Catalog.IsAchievementKey(requirement.Key) then
			return false, "Requirement Achievement key is not allowlisted: " .. tostring(requirement.Key)
		end
		if not isFiniteInteger(requirement.Count) or requirement.Count < 1 then
			return false, "Requirement Count must be a positive integer."
		end
	end
	return true, nil
end

function Catalog.ValidateEffect(effect: any): (boolean, string?)
	if type(effect) ~= "table" then
		return false, "Effect must be a table."
	end
	if not Catalog.IsValidEffectKey(effect.Key) then
		return false, "Effect Key is not allowlisted: " .. tostring(effect.Key)
	end
	if not isFiniteNumber(effect.Value) or effect.Value <= 0 or effect.Value > MaxEffectValue then
		return false, "Effect Value is invalid for key: " .. tostring(effect.Key)
	end
	return true, nil
end

function Catalog.ValidateDefinition(definition: any): (boolean, string?)
	if type(definition) ~= "table" then
		return false, "Unlock definition must be a table."
	end
	if not Catalog.IsValidId(definition.Id) then
		return false, "Unlock Id is not registered: " .. tostring(definition.Id)
	end
	if not Catalog.IsValidCategory(definition.Category) then
		return false, "Unlock Category is invalid: " .. tostring(definition.Category)
	end
	if type(definition.DisplayName) ~= "string" or #definition.DisplayName == 0 or #definition.DisplayName > 48 then
		return false, "Unlock DisplayName is missing or too long."
	end
	if type(definition.Description) ~= "string" or #definition.Description == 0 or #definition.Description > 160 then
		return false, "Unlock Description is missing or too long."
	end
	local requirementOk, requirementReason = Catalog.ValidateRequirement(definition.Requirement)
	if not requirementOk then
		return false, requirementReason
	end
	local effectOk, effectReason = Catalog.ValidateEffect(definition.Effect)
	if not effectOk then
		return false, effectReason
	end
	if definition.Prerequisite ~= nil then
		if not Catalog.IsValidId(definition.Prerequisite) then
			return false, "Unlock Prerequisite is not registered: " .. tostring(definition.Prerequisite)
		end
		if definition.Prerequisite == definition.Id then
			return false, "Unlock cannot require itself: " .. tostring(definition.Id)
		end
	end
	return true, nil
end

function Catalog.ValidateAll(): (boolean, { string })
	local errors = {}
	for _, unlockId in ipairs(UnlockOrder) do
		local unlock = Unlocks[unlockId]
		if unlock == nil then
			table.insert(errors, "Missing unlock definition: " .. unlockId)
		else
			local ok, reason = Catalog.ValidateDefinition(unlock)
			if not ok then
				table.insert(errors, tostring(reason))
			end
			if unlock.Id ~= unlockId then
				table.insert(errors, "Unlock key mismatch for " .. unlockId)
			end
			-- Prerequisite chains must terminate without a cycle.
			local visited = { [unlockId] = true }
			local cursor = unlock.Prerequisite
			while cursor ~= nil do
				if visited[cursor] then
					table.insert(errors, "Prerequisite cycle involving " .. unlockId)
					break
				end
				visited[cursor] = true
				local parent = Unlocks[cursor]
				cursor = if parent ~= nil then parent.Prerequisite else nil
			end
		end
	end
	return #errors == 0, errors
end

return table.freeze(Catalog)
