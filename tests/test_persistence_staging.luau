-- Profile schema migration / staging-reconciliation tests (pure Lune).
local ProfileSchema = require("../src/gameplay_shared/ProfileSchema")
local ShipCosmeticCatalog = require("../src/gameplay_shared/ShipCosmeticCatalog")
local ProgressionUnlockCatalog = require("../src/gameplay_shared/ProgressionUnlockCatalog")
local VoyageLogbook = require("../src/gameplay_shared/VoyageLogbook")

local passed, failed = 0, 0
local function check(cond, msg)
	if cond then
		passed += 1
	else
		failed += 1
		print("FAIL: " .. msg)
	end
end

local function deepEqual(a, b, path)
	path = path or "root"
	if type(a) ~= type(b) then
		return false, path .. " type"
	end
	if type(a) ~= "table" then
		if a == b then return true end
		if type(a) == "number" and type(b) == "number" and a ~= a and b ~= b then return true end
		return false, path .. " value"
	end
	for k, v in pairs(a) do
		local ok, why = deepEqual(v, b[k], path .. "." .. tostring(k))
		if not ok then return false, why end
	end
	for k in pairs(b) do
		if a[k] == nil then return false, path .. "." .. tostring(k) .. " missing" end
	end
	return true
end

local defaults = ProfileSchema.Default()
check(defaults.SchemaVersion == 3, "default schema version 3")
check(defaults.Marks == 0 and defaults.CaptainXP == 0 and defaults.CaptainRank == 1, "core defaults")
check(type(defaults.Atlas.DiscoveredPlaces) == "table", "atlas defaults")
check(type(defaults.LifetimeStats) == "table", "lifetime stats defaults")
check(type(defaults.Bestiary.Kraken) == "table" and type(defaults.Bestiary.AbyssalSerpent) == "table", "bestiary defaults")
check(type(defaults.UnlockedCosmetics) == "table" and type(defaults.EquippedCosmetics) == "table", "cosmetic defaults")
check(type(defaults.ProgressionUnlocks) == "table" and type(defaults.VoyageLogbook) == "table", "unlock/logbook defaults")

-- Version-2 shaped fixture (real fields, no v3 cosmetic/logbook fields).
local v2 = {
	SchemaVersion = 2,
	Marks = 1234,
	CaptainXP = 780,
	RankXP = 700,
	CaptainRank = 4,
	Refits = { HullReinforcement = 2, SailHandling = 1, HarpoonWinch = 0 },
	PurchasedRefits = { HullReinforcement = 2, SailHandling = 1, HarpoonWinch = 0 },
	Atlas = {
		DiscoveredPlaces = { StartingTunnel = true, BrokenFleet = true, LanternHouse = false },
		DiscoveredFish = { Cod = true, Tuna = true },
		SeenMonsters = { Kraken = true },
		EncounterOutcomes = { DrivenOff = 2 },
	},
	Bestiary = {
		Kraken = { Seen = true, Encounters = 3, Wins = 2, Escaped = 1, DrivenOff = 1, Defeated = 0 },
		AbyssalSerpent = { Seen = false, Encounters = 0, Wins = 0, Escaped = 0, DrivenOff = 0, Defeated = 0 },
	},
	TutorialSeen = { Helm = true },
	ProcessedSettlements = { ["S1"] = true, ["S2"] = true },
	ProcessedSettlementOrder = { "S1", "S2" },
	SpecimensCollected = 4,
	TrapSpecimen = { Kraken = { Count = 2, LastCollectedAt = 1700000000 } },
	LifetimeStats = { VoyagesCompleted = 7, FishCaught = 21, MonstersDrivenOff = 1 },
	LifetimeVoyages = 7,
}

local migrated = ProfileSchema.Reconcile(v2)
local migrated2 = ProfileSchema.Reconcile(migrated)
check(migrated.SchemaVersion == 3, "v2 migrates to v3")
check(migrated.Marks == 1234 and migrated.CaptainXP == 780 and migrated.RankXP == 780, "marks/xp preserved")
check(migrated.CaptainRank == ProfileSchema.GetRank(780), "rank recomputed from XP")
check(migrated.Refits.HullReinforcement == 2 and migrated.Refits.SailHandling == 1, "refits preserved")
check(migrated.Atlas.DiscoveredPlaces.BrokenFleet == true and migrated.Atlas.DiscoveredFish.Tuna == true, "atlas preserved")
check(migrated.Bestiary.Kraken.Encounters == 3 and migrated.Bestiary.Kraken.Wins == 2, "bestiary preserved")
check(migrated.Bestiary.AbyssalSerpent.Seen == false, "second bestiary entry preserved/defaulted")
check(migrated.SpecimensCollected == 4 and migrated.TrapSpecimen.Kraken.Count == 2, "specimens preserved")
check(migrated.LifetimeStats.FishCaught == 21 and migrated.LifetimeVoyages == 7, "lifetime stats preserved")
check(migrated.TutorialSeen.Helm == true, "tutorial flags preserved")
check(migrated.ProcessedSettlements.S1 == true and migrated.ProcessedSettlementOrder[1] == "S1", "settlement ledger preserved")
check(type(migrated.UnlockedCosmetics) == "table" and type(migrated.EquippedCosmetics) == "table"
	and type(migrated.ProgressionUnlocks) == "table" and type(migrated.VoyageLogbook) == "table",
	"v3 fields added during migration")
check(deepEqual(migrated, migrated2), "Reconcile is idempotent on migrated profile")

-- Malformed/partial v2 shapes are sanitized, never crash.
local dirty = {
	SchemaVersion = 1,
	Marks = 0 / 0,
	CaptainXP = -50,
	RankXP = math.huge,
	Refits = { HullReinforcement = 99, SailHandling = -4, HarpoonWinch = "bad" },
	PurchasedRefits = "bad",
	Atlas = { DiscoveredPlaces = "bad", SurveyCompletions = { ZoneA = 3, [""] = true, [string.rep("x", 80)] = true } },
	Bestiary = { Kraken = { Seen = "yes", Encounters = -3, Wins = 0 / 0 } },
	TutorialSeen = { Helm = 1 },
	ProcessedSettlements = { good = true, bad = false, [1] = true },
	ProcessedSettlementOrder = { "good", "good", 5, "missing" },
	SpecimensCollected = 99999,
	TrapSpecimen = { Kraken = { Count = -5, LastCollectedAt = 0 / 0 }, bad = 3 },
	LifetimeStats = { FishCaught = -9, MonstersDefeated = 0 / 0 },
	UnlockedCosmetics = { "NotARealCosmetic", 5 },
	EquippedCosmetics = { BadSlot = "NotARealCosmetic" },
	ProgressionUnlocks = { "NotARealUnlock" },
	VoyageLogbook = "bad",
}
local cleaned = ProfileSchema.Reconcile(dirty)
check(cleaned.SchemaVersion == 3, "dirty profile still migrates")
check(cleaned.Marks == 0 and cleaned.CaptainXP == 0 and cleaned.CaptainRank == 1, "NaN/negative currency sanitized")
check(cleaned.Refits.HullReinforcement == 3 and cleaned.Refits.SailHandling == 0 and cleaned.Refits.HarpoonWinch == 0,
	"refit levels clamped")
check(cleaned.PurchasedRefits.HullReinforcement == 3 and cleaned.PurchasedRefits.SailHandling == 0, "purchased refits reconciled")
check(cleaned.Atlas.DiscoveredPlaces.StartingTunnel == true and cleaned.Atlas.DiscoveredPlaces.BrokenFleet == false,
	"bad atlas replaced with defaults")
check(cleaned.Atlas.SurveyCompletions.ZoneA == 3, "valid survey completion preserved")
check(cleaned.Atlas.SurveyCompletions[""] == nil and cleaned.Atlas.SurveyCompletions[string.rep("x", 80)] == nil, "invalid survey zone dropped")
check(cleaned.Bestiary.Kraken.Seen == false and cleaned.Bestiary.Kraken.Encounters == 0, "bad bestiary sanitized")
check(cleaned.Bestiary.Kraken.Wins == 0, "NaN bestiary sanitized")
check(cleaned.TutorialSeen.Helm == false, "non-boolean tutorial flag normalized")
check(cleaned.ProcessedSettlements.good == true and cleaned.ProcessedSettlements.bad == nil, "only true settlement receipts kept")
check(#cleaned.ProcessedSettlementOrder == 1 and cleaned.ProcessedSettlementOrder[1] == "good", "settlement order deduped/cleaned")
check(cleaned.SpecimensCollected == 999, "specimen count bounded")
check(cleaned.TrapSpecimen.Kraken ~= nil and cleaned.TrapSpecimen.Kraken.Count == 0, "bad trap specimen count clamped")
check(cleaned.TrapSpecimen.bad == nil, "invalid trap specimen entry dropped")
check(cleaned.LifetimeStats.FishCaught == 0 and cleaned.LifetimeStats.MonstersDefeated == 0, "negative/NaN lifetime stats sanitized")
check(next(cleaned.UnlockedCosmetics) == nil, "invalid cosmetics dropped")
check(next(cleaned.EquippedCosmetics) == nil, "invalid equipped cosmetics dropped")
check(next(cleaned.ProgressionUnlocks) == nil, "invalid unlocks dropped")
check(type(cleaned.VoyageLogbook) == "table", "bad logbook replaced")
check(deepEqual(cleaned, ProfileSchema.Reconcile(cleaned)), "cleaned profile reconcile idempotent")

-- Bounded settlement history keeps the newest 50 receipts.
local many = { SchemaVersion = 2, ProcessedSettlements = {}, ProcessedSettlementOrder = {} }
for i = 1, 80 do
	local id = string.format("Case-%03d", i)
	many.ProcessedSettlements[id] = true
	table.insert(many.ProcessedSettlementOrder, id)
end
local bounded = ProfileSchema.Reconcile(many)
check(#bounded.ProcessedSettlementOrder == 50, "settlement history bounded to 50")
check(bounded.ProcessedSettlementOrder[1] == "Case-031" and bounded.ProcessedSettlementOrder[50] == "Case-080",
	"newest settlement receipts kept")
check(bounded.ProcessedSettlements["Case-001"] == nil and bounded.ProcessedSettlements["Case-080"] == true,
	"processed map matches bounded order")

-- Valid catalog IDs survive reconciliation and logbook is bounded.
local cosmeticId = ShipCosmeticCatalog.Cosmetics[1] and ShipCosmeticCatalog.Cosmetics[1].Id
if cosmeticId == nil then
	for _, def in pairs(ShipCosmeticCatalog.Cosmetics) do cosmeticId = def.Id break end
end
local unlockId = nil
for _, def in pairs(ProgressionUnlockCatalog.Unlocks) do unlockId = def.Id break end
check(type(cosmeticId) == "string" and type(unlockId) == "string", "catalog test ids available")
local withIds = ProfileSchema.Reconcile({
	SchemaVersion = 3,
	UnlockedCosmetics = { [cosmeticId] = true },
	ProgressionUnlocks = { [unlockId] = true },
})
check(withIds.UnlockedCosmetics[cosmeticId] == true, "valid cosmetic id preserved")
check(withIds.ProgressionUnlocks[unlockId] == true, "valid unlock id preserved")

local entries = {}
for i = 1, 60 do
	entries[i] = {
		SessionId = "session-" .. tostring(i),
		Outcome = "Returned",
		EndedAt = 1000 + i,
		DurationSeconds = 300,
		MarksEarned = 10,
		CaptainXPEarned = 5,
		CargoBanked = 1,
		CargoLost = 0,
		HullIntegrity = 0.8,
		NotableEvents = { "EventA", "EventB" },
	}
end
local log = VoyageLogbook.Reconcile(entries)
check(type(log) == "table" and #log == VoyageLogbook.MaxEntries, "logbook entries bounded to MaxEntries")
check(log[1].SessionId == "session-36" and log[#log].SessionId == "session-60", "logbook keeps newest entries")
check(deepEqual(log, VoyageLogbook.Reconcile(log)), "logbook reconcile idempotent")

print(string.format("test_persistence_staging: %d passed, %d failed", passed, failed))
if failed > 0 then error("Persistence staging assertions failed") end
