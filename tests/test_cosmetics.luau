-- Pure Lune validation for ship cosmetics and permanent progression unlocks.
-- Run: lune run tests/test_cosmetics.luau

local ShipCosmeticCatalog = require("../src/gameplay_shared/ShipCosmeticCatalog")
local ProgressionUnlockCatalog = require("../src/gameplay_shared/ProgressionUnlockCatalog")

local passed, failed = 0, 0
local function check(cond, msg)
	if cond then
		passed += 1
	else
		failed += 1
		print("FAIL: " .. msg)
	end
end

local Cosmetics = ShipCosmeticCatalog

-- Cosmetic catalog validation --------------------------------------------------
local allOk, errors = Cosmetics.ValidateAll()
check(allOk and #errors == 0, "cosmetic catalog ValidateAll succeeds")
check(#Cosmetics.Order >= 9, "cosmetic catalog populated")
for _, slot in ipairs({ "SailTrim", "HullStripe", "Pennant", "LanternTint", "ChartStamp", "CaptainTitle" }) do
	check(Cosmetics.IsValidSlot(slot), "cosmetic slot defined: " .. slot)
	local list = Cosmetics.GetBySlot(slot)
	check(#list >= 1, "cosmetic slot populated: " .. slot)
	for _, cosmetic in ipairs(list) do
		check(cosmetic.Slot == slot, "slot query returns matching slot: " .. cosmetic.Id)
		check(Cosmetics.IsValidRarity(cosmetic.Rarity), "rarity valid: " .. cosmetic.Id)
		check(type(cosmetic.AssetKey) == "string" and #cosmetic.AssetKey > 0, "asset key present: " .. cosmetic.Id)
		check(type(cosmetic.DisplayName) == "string" and #cosmetic.DisplayName > 0, "display name present: " .. cosmetic.Id)
	end
end
check(#Cosmetics.GetBySlot("UnknownSlot") == 0, "unknown slot query returns empty")
for _, cosmeticId in ipairs(Cosmetics.Order) do
	local def = Cosmetics.Get(cosmeticId)
	check(def ~= nil and def.Id == cosmeticId, "cosmetic definition present: " .. cosmeticId)
	local ok, reason = Cosmetics.ValidateDefinition(def)
	check(ok, "cosmetic definition valid: " .. cosmeticId .. (reason and (" (" .. reason .. ")") or ""))
	check(
		def.Unlock.Type == "Rank" or def.Unlock.Type == "Achievement",
		"cosmetic uses rank or achievement unlock: " .. cosmeticId
	)
	if def.Unlock.Type == "Rank" then
		check(def.Unlock.Rank >= 1 and def.Unlock.Rank <= Cosmetics.MaxRank, "rank unlock in range: " .. cosmeticId)
	else
		check(Cosmetics.IsAchievementKey(def.Unlock.Key), "achievement key allowlisted: " .. cosmeticId)
		check(def.Unlock.Count >= 1, "achievement count positive: " .. cosmeticId)
	end
end
local expectedIds = {
	"SailTrim_WeatheredCanvas",
	"SailTrim_Stormwoven",
	"HullStripe_CopperWake",
	"HullStripe_AbyssalBlack",
	"Pennant_FirstVoyage",
	"Pennant_StormSkip",
	"LanternTint_AmberWatch",
	"LanternTint_LanternGreen",
	"ChartStamp_FleetCartographer",
	"ChartStamp_TempestRoute",
	"CaptainTitle_OldSalt",
	"CaptainTitle_StormSkipper",
	"CaptainTitle_MasterMariner",
}
for _, cosmeticId in ipairs(expectedIds) do
	check(Cosmetics.IsValidId(cosmeticId) and Cosmetics.Get(cosmeticId) ~= nil, "authored cosmetic present: " .. cosmeticId)
end
check(#Cosmetics.RarityOrder == 5, "five display rarities")
check(Cosmetics.IsValidRarity("Common") and Cosmetics.IsValidRarity("Legendary"), "known rarities accepted")
check(not Cosmetics.IsValidRarity("Mythic"), "unknown rarity rejected")
check(not Cosmetics.IsValidUnlockType("Purchase"), "purchase unlock type rejected")
check(not Cosmetics.IsAchievementKey("Likes"), "unknown achievement key rejected")

local baseCosmetic = Cosmetics.Get("SailTrim_WeatheredCanvas")
local badSlot = table.clone(baseCosmetic)
badSlot.Slot = "BadSlot"
check(not Cosmetics.ValidateDefinition(badSlot), "cosmetic with unknown slot rejected")
local badRarity = table.clone(baseCosmetic)
badRarity.Rarity = "Ultra"
check(not Cosmetics.ValidateDefinition(badRarity), "cosmetic with unknown rarity rejected")
local badRank = table.clone(baseCosmetic)
badRank.Unlock = { Type = "Rank", Rank = 0 }
check(not Cosmetics.ValidateDefinition(badRank), "cosmetic with rank 0 rejected")
local badRankHigh = table.clone(baseCosmetic)
badRankHigh.Unlock = { Type = "Rank", Rank = 11 }
check(not Cosmetics.ValidateDefinition(badRankHigh), "cosmetic with rank above max rejected")
local badAchievement = table.clone(baseCosmetic)
badAchievement.Unlock = { Type = "Achievement", Key = "UnknownAchievement", Count = 1 }
check(not Cosmetics.ValidateDefinition(badAchievement), "cosmetic with unknown achievement key rejected")
local badCount = table.clone(baseCosmetic)
badCount.Unlock = { Type = "Achievement", Key = "VoyagesReturned", Count = 0 }
check(not Cosmetics.ValidateDefinition(badCount), "cosmetic with zero achievement count rejected")
local badAsset = table.clone(baseCosmetic)
badAsset.AssetKey = ""
check(not Cosmetics.ValidateDefinition(badAsset), "cosmetic with empty asset key rejected")
local badIcon = table.clone(baseCosmetic)
badIcon.IconKey = ""
check(not Cosmetics.ValidateDefinition(badIcon), "cosmetic with empty icon key rejected")

-- Unknown ID rejection ---------------------------------------------------------
check(Cosmetics.Get("MissingCosmetic") == nil, "unknown cosmetic lookup returns nil")
check(not Cosmetics.IsValidId("MissingCosmetic"), "unknown cosmetic id rejected")
check(not Cosmetics.IsValidId(nil), "nil cosmetic id rejected")
check(not Cosmetics.MeetsUnlockCondition("MissingCosmetic", { Rank = 10 }), "unknown cosmetic never meets unlock")
local bindingOk, bindingReason = Cosmetics.ValidateSlotBinding("SailTrim", "MissingCosmetic")
check(not bindingOk and type(bindingReason) == "string", "unknown cosmetic binding rejected with reason")
local equipUnknownOk, equipUnknownReason = Cosmetics.CanEquip("SailTrim", "MissingCosmetic", { Rank = 10 })
check(not equipUnknownOk and type(equipUnknownReason) == "string", "CanEquip rejects unknown cosmetic")
local equippingUnknown, equippingUnknownReason = Cosmetics.Equip({}, "MissingCosmetic", { Rank = 10 })
check(not equippingUnknown and type(equippingUnknownReason) == "string", "Equip rejects unknown cosmetic")

-- Equip slot rules -------------------------------------------------------------
check(Cosmetics.ValidateSlotBinding("SailTrim", "SailTrim_Stormwoven"), "matching slot binding accepted")
local mismatchOk, mismatchReason = Cosmetics.ValidateSlotBinding("HullStripe", "SailTrim_Stormwoven")
check(not mismatchOk and type(mismatchReason) == "string", "mismatched slot binding rejected")
check(not Cosmetics.ValidateSlotBinding("UnknownSlot", "SailTrim_Stormwoven"), "unknown slot binding rejected")

local lowRankContext = { Rank = 1, Achievements = {} }
local midRankContext = { Rank = 4, Achievements = {} }
local highRankContext = { Rank = 10, Achievements = { VoyagesReturned = 1, BrokenFleetDiscovered = 1, MonstersDefeated = 1 } }

check(Cosmetics.MeetsUnlockCondition("SailTrim_WeatheredCanvas", lowRankContext), "rank 1 cosmetic unlocks at rank 1")
check(not Cosmetics.MeetsUnlockCondition("SailTrim_Stormwoven", lowRankContext), "rank 4 cosmetic locked at rank 1")
check(Cosmetics.MeetsUnlockCondition("SailTrim_Stormwoven", midRankContext), "rank 4 cosmetic unlocks at rank 4")
check(not Cosmetics.MeetsUnlockCondition("Pennant_FirstVoyage", midRankContext), "achievement cosmetic locked without achievement")
check(Cosmetics.MeetsUnlockCondition("Pennant_FirstVoyage", highRankContext), "achievement cosmetic unlocks with achievement")
check(Cosmetics.MeetsUnlockCondition("Pennant_FirstVoyage", { Achievements = { VoyagesReturned = 5 } }), "achievement count above threshold unlocks")

local wrongSlotOk, wrongSlotReason = Cosmetics.CanEquip("HullStripe", "SailTrim_WeatheredCanvas", highRankContext)
check(not wrongSlotOk and type(wrongSlotReason) == "string", "CanEquip rejects cosmetic in wrong slot")
local lockedOk, lockedReason = Cosmetics.CanEquip("SailTrim", "SailTrim_Stormwoven", lowRankContext)
check(not lockedOk and type(lockedReason) == "string", "CanEquip rejects locked cosmetic")
local unlockedOk, unlockedReason = Cosmetics.CanEquip("SailTrim", "SailTrim_Stormwoven", midRankContext)
check(unlockedOk and unlockedReason == nil, "CanEquip accepts unlocked cosmetic in matching slot")
local noContextOk = Cosmetics.CanEquip("SailTrim", "SailTrim_WeatheredCanvas", nil)
check(not noContextOk, "CanEquip rejects missing unlock context")

local startEquipped = {}
local equipOk1, equipped1 = Cosmetics.Equip(startEquipped, "SailTrim_WeatheredCanvas", lowRankContext)
check(equipOk1 and type(equipped1) == "table" and equipped1.SailTrim == "SailTrim_WeatheredCanvas", "Equip places cosmetic in its slot")
check(next(startEquipped) == nil, "Equip does not mutate the input table")
local equipOk2, equipped2 = Cosmetics.Equip(equipped1, "SailTrim_Stormwoven", midRankContext)
check(equipOk2 and equipped2.SailTrim == "SailTrim_Stormwoven" and equipped1.SailTrim == "SailTrim_WeatheredCanvas", "Equip replaces same-slot cosmetic without mutating previous table")
local equipOk3, equipped3 = Cosmetics.Equip(equipped2, "HullStripe_CopperWake", highRankContext)
check(equipOk3 and equipped3.SailTrim == "SailTrim_Stormwoven" and equipped3.HullStripe == "HullStripe_CopperWake", "Equip preserves other slots")
local equipLockedOk, _ = Cosmetics.Equip(equipped3, "HullStripe_AbyssalBlack", midRankContext)
check(not equipLockedOk, "Equip rejects locked cosmetic")
local equipAchievementOk, equipped4 = Cosmetics.Equip(equipped3, "Pennant_FirstVoyage", { Achievements = { VoyagesReturned = 1 } })
check(equipAchievementOk and equipped4.Pennant == "Pennant_FirstVoyage", "Equip accepts achievement-unlocked cosmetic")
local equipBadTableOk = Cosmetics.Equip("bad", "SailTrim_WeatheredCanvas", highRankContext)
check(not equipBadTableOk, "Equip rejects non-table equipped state")

local dirtyEquipped = {
	SailTrim = "HullStripe_CopperWake",
	HullStripe = "HullStripe_CopperWake",
	Pennant = "MissingCosmetic",
	ChartStamp = "ChartStamp_FleetCartographer",
	Bogus = "SailTrim_WeatheredCanvas",
}
local normalized = Cosmetics.NormalizeEquipped(dirtyEquipped)
check(normalized.SailTrim == nil and normalized.Pennant == nil and normalized.Bogus == nil, "normalization drops mismatched and unknown entries")
check(normalized.HullStripe == "HullStripe_CopperWake", "normalization keeps valid binding")
check(normalized.ChartStamp == "ChartStamp_FleetCartographer", "normalization keeps achievement cosmetic without context")
local normalizedLocked = Cosmetics.NormalizeEquipped(dirtyEquipped, lowRankContext)
check(normalizedLocked.ChartStamp == nil, "normalization with context drops locked entries")
check(normalizedLocked.HullStripe == nil, "normalization with low rank drops rank-gated entries")
local normalizedHigh = Cosmetics.NormalizeEquipped(dirtyEquipped, highRankContext)
check(normalizedHigh.ChartStamp == "ChartStamp_FleetCartographer" and normalizedHigh.HullStripe == "HullStripe_CopperWake", "normalization with context keeps unlocked entries")

local frozeCosmetic = pcall(function()
	Cosmetics.Cosmetics.SailTrim_WeatheredCanvas.DisplayName = "Mutated"
end)
check(not frozeCosmetic, "cosmetic definitions are frozen")
local frozeSlot = pcall(function()
	Cosmetics.Slots.SailTrim.DisplayName = "Mutated"
end)
check(not frozeSlot, "cosmetic slots are frozen")

-- Progression unlock catalog ---------------------------------------------------
local Unlocks = ProgressionUnlockCatalog
local unlockAllOk, unlockErrors = Unlocks.ValidateAll()
check(unlockAllOk and #unlockErrors == 0, "progression unlock catalog ValidateAll succeeds")
check(#Unlocks.Order >= 7, "progression unlock catalog populated")
check(Unlocks.IsValidCategory("QualityOfLife") and Unlocks.IsValidCategory("Progression"), "unlock categories defined")
check(#Unlocks.GetByCategory("QualityOfLife") >= 1, "QualityOfLife unlocks present")
check(#Unlocks.GetByCategory("Progression") >= 1, "Progression unlocks present")
check(#Unlocks.GetByCategory("Unknown") == 0, "unknown unlock category returns empty")
for _, unlockId in ipairs(Unlocks.Order) do
	local def = Unlocks.Get(unlockId)
	check(def ~= nil and def.Id == unlockId, "unlock definition present: " .. unlockId)
	local ok, reason = Unlocks.ValidateDefinition(def)
	check(ok, "unlock definition valid: " .. unlockId .. (reason and (" (" .. reason .. ")") or ""))
	check(Unlocks.IsValidEffectKey(def.Effect.Key), "effect key allowlisted: " .. unlockId)
end

local baseUnlock = Unlocks.Get("QuickBilgeKit")
local badCategory = table.clone(baseUnlock)
badCategory.Category = "Unknown"
check(not Unlocks.ValidateDefinition(badCategory), "unlock with unknown category rejected")
local badRequirementRank = table.clone(baseUnlock)
badRequirementRank.Requirement = { Type = "Rank", Rank = 11 }
check(not Unlocks.ValidateDefinition(badRequirementRank), "unlock with rank above max rejected")
local badRequirementKey = table.clone(baseUnlock)
badRequirementKey.Requirement = { Type = "Achievement", Key = "UnknownAchievement", Count = 1 }
check(not Unlocks.ValidateDefinition(badRequirementKey), "unlock with unknown achievement key rejected")
local badEffectKey = table.clone(baseUnlock)
badEffectKey.Effect = { Key = "FreeGold", Value = 1 }
check(not Unlocks.ValidateDefinition(badEffectKey), "unlock with unknown effect key rejected")
local badEffectValue = table.clone(baseUnlock)
badEffectValue.Effect = { Key = "BilgePumpSpeed", Value = -1 }
check(not Unlocks.ValidateDefinition(badEffectValue), "unlock with negative effect value rejected")
local badPrereq = table.clone(baseUnlock)
badPrereq.Prerequisite = "MissingUnlock"
check(not Unlocks.ValidateDefinition(badPrereq), "unlock with unknown prerequisite rejected")
local selfPrereq = table.clone(baseUnlock)
selfPrereq.Prerequisite = "QuickBilgeKit"
check(not Unlocks.ValidateDefinition(selfPrereq), "unlock with self prerequisite rejected")
check(Unlocks.Get("MissingUnlock") == nil, "unknown unlock lookup returns nil")
check(not Unlocks.CanUnlock("MissingUnlock", { Rank = 10 }, {}), "CanUnlock rejects unknown unlock")

check(not Unlocks.MeetsRequirement("QuickBilgeKit", { Rank = 1 }), "rank 2 unlock locked at rank 1")
check(Unlocks.MeetsRequirement("QuickBilgeKit", { Rank = 2 }), "rank 2 unlock met at rank 2")
check(not Unlocks.MeetsRequirement("LanternKeeper", { Rank = 10 }), "achievement unlock ignores rank")
check(Unlocks.MeetsRequirement("LanternKeeper", { Rank = 1, Achievements = { LanternHouseDiscovered = 1 } }), "achievement unlock met by achievement")
check(Unlocks.SanitizeContext({ Rank = 99 }).Rank == 10, "rank context sanitizes to max")
check(Unlocks.SanitizeContext("bad").Rank == 1, "invalid context defaults to rank 1")

local canEarnQuick, earnReason = Unlocks.CanUnlock("QuickBilgeKit", { Rank = 2 }, {})
check(canEarnQuick and earnReason == nil, "CanUnlock allows earned unlock")
local canEarnAgain = Unlocks.CanUnlock("QuickBilgeKit", { Rank = 2 }, { QuickBilgeKit = true })
check(not canEarnAgain, "CanUnlock rejects already earned unlock")
local canEarnLow = Unlocks.CanUnlock("QuickBilgeKit", { Rank = 1 }, {})
check(not canEarnLow, "CanUnlock rejects unmet rank requirement")
local canEarnChartNoPrereq = Unlocks.CanUnlock("ChartRoom", { Rank = 5 }, {})
check(not canEarnChartNoPrereq, "CanUnlock rejects missing prerequisite")
local canEarnChart = Unlocks.CanUnlock("ChartRoom", { Rank = 5 }, { FleetResearcher = true })
check(canEarnChart, "CanUnlock accepts met requirement and prerequisite")

local earnOk, earnedSet = Unlocks.Unlock("QuickBilgeKit", { Rank = 2 }, {})
check(earnOk and type(earnedSet) == "table" and earnedSet.QuickBilgeKit == true, "Unlock returns new unlocked set")
local earnedAgainOk, earnedAgainReason = Unlocks.Unlock("QuickBilgeKit", { Rank = 2 }, earnedSet)
check(not earnedAgainOk and type(earnedAgainReason) == "string", "Unlock rejects duplicate earn")
local earnStormNoPrereq = Unlocks.Unlock("StormRigging", { Rank = 7 }, {})
check(not earnStormNoPrereq, "Storm rigging requires QuickBilgeKit")
local earnStormOk, stormSet = Unlocks.Unlock("StormRigging", { Rank = 7 }, earnedSet)
check(earnStormOk and stormSet.QuickBilgeKit == true and stormSet.StormRigging == true, "prerequisite chain unlocks in order")
check(not Unlocks.Unlock("MasterVoyager", { Rank = 9 }, stormSet), "MasterVoyager requires rank 10")
local masteryOk, masterySet = Unlocks.Unlock("MasterVoyager", { Rank = 10 }, stormSet)
check(masteryOk and masterySet.MasterVoyager == true and masterySet.QuickBilgeKit == true, "MasterVoyager unlocks at rank 10 with prerequisite")

local rank1Unlocks = Unlocks.GetUnlockedAtRank(1)
local rank2Unlocks = Unlocks.GetUnlockedAtRank(2)
local rank10Unlocks = Unlocks.GetUnlockedAtRank(10)
check(#rank1Unlocks == 0, "no rank unlocks at rank 1")
check(#rank2Unlocks == 2, "two rank unlocks at rank 2")
check(#rank10Unlocks < #Unlocks.Order, "achievement-only unlocks are not listed by rank")
local frozeUnlock = pcall(function()
	Unlocks.Unlocks.QuickBilgeKit.DisplayName = "Mutated"
end)
check(not frozeUnlock, "unlock definitions are frozen")

print(string.format("test_cosmetics: %d passed, %d failed", passed, failed))
if failed > 0 then
	error(string.format("%d cosmetic and unlock checks failed", failed))
end
