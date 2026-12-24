-- Pure Lune validation for the pre-model gameplay foundation.
-- Run: lune run tests/test_gameplay_rules.luau

script = {}

local roblox = require("@lune/roblox")
Vector3 = roblox.Vector3
Vector2 = roblox.Vector2
Color3 = roblox.Color3

local HungerRules = require("../src/gameplay_shared/HungerRules")
local RefitRules = require("../src/gameplay_shared/RefitRules")
local RefitCatalog = require("../src/gameplay_shared/RefitCatalog")
local CargoRules = require("../src/gameplay_shared/CargoRules")
local SettlementRules = require("../src/gameplay_shared/SettlementRules")
local VoyageRules = require("../src/gameplay_shared/VoyageRules")
local NavigationMath = require("../src/gameplay_shared/NavigationMath")
local ProfileSchema = require("../src/gameplay_shared/ProfileSchema")
local SalvageLootTables = require("../src/gameplay_shared/SalvageLootTables")
local MonsterCatalog = require("../src/gameplay_shared/MonsterCatalog")
local POICatalog = require("../src/gameplay_shared/POICatalog")
local ItemCatalog = require("../src/gameplay_shared/ItemCatalog")
local CrewSignalCatalog = require("../src/gameplay_shared/CrewSignalCatalog")
local TutorialCatalog = require("../src/gameplay_shared/TutorialCatalog")
local GameConfig = require("../src/gameplay_shared/GameConfig")
local SessionCleanup = require("../src/gameplay_server/SessionCleanup")

local passed, failed = 0, 0
local function check(cond, msg)
	if cond then
		passed += 1
	else
		failed += 1
		print("FAIL: " .. msg)
	end
end
local function near(a, b, eps)
	return type(a) == "number" and type(b) == "number" and math.abs(a - b) <= (eps or 1e-6)
end

-- Hunger -----------------------------------------------------------------------
check(HungerRules.Clamp(0 / 0) == 100, "hunger NaN defaults to 100")
check(HungerRules.Clamp(-20) == 0, "hunger clamps low")
check(HungerRules.Clamp(150) == 100, "hunger clamps high")
check(near(HungerRules.Drain(100, 60), 97.5), "hunger drains 2.5 per minute")
check(HungerRules.Drain(100, -10) == 100, "negative drain duration ignored")
check(HungerRules.GetRarityRestore("Common") == 20, "common restores 20")
check(HungerRules.GetRarityRestore("Uncommon") == 35, "uncommon restores 35")
check(HungerRules.GetRarityRestore("Rare") == 55, "rare restores 55")
check(HungerRules.GetRarityRestore("Epic") == 75, "epic restores 75")
check(HungerRules.GetRarityRestore("Legendary") == 100, "legendary restores 100")
check(HungerRules.GetRarityRestore("Mystery") == 0, "unknown rarity restores 0")
check(HungerRules.RestoreForRarity(90, "Rare") == 100, "restore caps at 100")
check(HungerRules.Restore(10, 20) == 30, "restore adds")

-- Refit rules ------------------------------------------------------------------
check(RefitRules.GetRank(0) == 1, "rank 1 at 0 XP")
check(RefitRules.GetRank(100) == 2, "rank 2 at 100 XP")
check(RefitRules.GetRank(250) == 3, "rank 3 at 250 XP")
check(RefitRules.GetRank(99999) == 10, "rank capped at 10")
local p1 = ProfileSchema.Reconcile({ Marks = 150, CaptainXP = 120 })
local ok1, r1 = RefitRules.Purchase(p1, "HullReinforcement")
check(ok1 and r1 and r1.NewLevel == 1 and p1.Marks == 50, "refit purchase debits Marks and increments level")
check(p1.PurchasedRefits.HullReinforcement == 1, "refit level stored")
local ok2, r2 = RefitRules.Purchase(p1, "HullReinforcement")
check(not ok2 and r2 == "Not enough Marks.", "refit rejects insufficient Marks")
local p2 = ProfileSchema.Reconcile({ Marks = 1000, CaptainXP = 0 })
local ok3, r3 = RefitRules.Purchase(p2, "HullReinforcement")
check(ok3 and r3.NewLevel == 1, "rank 1 can buy level 1")
check(RefitRules.CurrentLevel(p2, "HullReinforcement") == 1, "current level helper")
check(RefitRules.Purchase(ProfileSchema.Reconcile({ Marks = 1000, CaptainXP = 0 }), "BadRefit") == false, "unknown refit rejected")
check(RefitCatalog.Refits.HullReinforcement.MaxLevel == 3, "three refit levels")
check(#RefitCatalog.Order == 3, "three refit lines")

-- Cargo ------------------------------------------------------------------------
local cargo = CargoRules.New(100)
local cOk, cReason = CargoRules.Add(cargo, "ScrapWood", 2)
check(cOk and cargo.UsedUnits == 8, "cargo add tracks unit weight")
check(CargoRules.Add(cargo, "Bogus", 1) == false and cReason == nil, "cargo rejects unknown item")
local sum = CargoRules.GetSummary(cargo)
check(sum.EstimatedMarks == 16, "cargo summary marks")
check(CargoRules.Add(cargo, "BadItem", 1) == false, "cargo rejects invalid id")
local cFull = CargoRules.Add(cargo, "TradeGoods", 20)
check(not cFull and CargoRules.GetSummary(cargo).UsedUnits == 8, "cargo rejects full hold atomically")
local addOk = CargoRules.AddItems(cargo, { ScrapMetal = 1, OldRope = 1 })
check(addOk and cargo.UsedUnits == 8 + 5 + 2, "cargo AddItems batches")
local bankOk, bankMarks = CargoRules.Bank(cargo)
check(bankOk and bankMarks == 16 + 15 + 6, "cargo banks estimated marks")
check(CargoRules.Bank(cargo) == false, "cargo cannot bank twice")
check(CargoRules.Add(cargo, "ScrapWood", 1) == false, "banked cargo rejects new items")
local cargo2 = CargoRules.New(10)
CargoRules.Add(cargo2, "ScrapWood", 1)
CargoRules.Lose(cargo2)
check(cargo2.UsedUnits == 0 and cargo2.Banked == true, "cargo loss clears unbanked manifest")

-- Settlement idempotency -------------------------------------------------------
local profile = ProfileSchema.Reconcile({ Marks = 10, CaptainXP = 0 })
local first, detail1 = SettlementRules.Apply(profile, "session-1", { Marks = 25, CaptainXP = 50 }, "Returned")
check(first and profile.Marks == 35 and profile.CaptainXP == 50, "first settlement applies rewards")
check(profile.LifetimeStats.VoyagesReturned == 1, "settlement records returned voyage")
local second, detail2 = SettlementRules.Apply(profile, "session-1", { Marks = 25, CaptainXP = 50 }, "Returned")
check(second == false and detail2 == "Already settled.", "duplicate settlement rejected")
check(profile.Marks == 35 and profile.CaptainXP == 50, "duplicate settlement changes nothing")
local lostOk = SettlementRules.Apply(profile, "session-2", { Marks = 0, CaptainXP = 10 }, "Lost")
check(lostOk and profile.Marks == 35 and profile.CaptainXP == 60 and profile.LifetimeStats.VoyagesLost == 1, "lost settlement grants only completion XP")
for i = 1, 60 do
	SettlementRules.Apply(profile, "s-" .. tostring(i), { Marks = 0, CaptainXP = 0 }, "Returned")
end
local countSettlements = 0
for _ in pairs(profile.ProcessedSettlements) do
	countSettlements += 1
end
check(countSettlements <= 50, "processed settlement history bounded")

-- Voyage rules -----------------------------------------------------------------
local phases = VoyageRules.Phases
check(VoyageRules.CanTransition(phases.AwaitingValidatedPlayers, phases.TunnelPreparation), "awaiting -> tunnel prep")
check(VoyageRules.CanTransition(phases.TunnelPreparation, phases.Departing), "tunnel prep -> departing")
check(VoyageRules.CanTransition(phases.Departing, phases.ActiveVoyage), "departing -> active")
check(VoyageRules.CanTransition(phases.ActiveVoyage, phases.MonsterEncounter), "active -> monster")
check(VoyageRules.CanTransition(phases.MonsterEncounter, phases.ActiveVoyage), "monster -> active")
check(VoyageRules.CanTransition(phases.ActiveVoyage, phases.ReturningToTunnel), "active -> returning")
check(VoyageRules.CanTransition(phases.ReturningToTunnel, phases.Debrief), "returning -> debrief")
check(VoyageRules.CanTransition(phases.Debrief, phases.Closed), "debrief -> closed")
check(not VoyageRules.CanTransition(phases.ActiveVoyage, phases.Closed), "active cannot jump closed")
check(not VoyageRules.CanTransition(phases.Closed, phases.ActiveVoyage), "closed cannot reopen")
check(VoyageRules.HungerDrainsInPhase("ActiveVoyage"), "hunger drains active")
check(not VoyageRules.HungerDrainsInPhase("TunnelPreparation"), "hunger paused in tunnel")
local plan = VoyageRules.BuildEncounterPlan(12345)
check(plan.GuaranteedCount == 1, "first monster guaranteed")
check(plan.PlannedCount >= 1 and plan.PlannedCount <= 2, "planned count 1 or 2")
check(plan.FirstRevealAt > plan.FirstClueAt, "reveal after clue")
check(plan.SpawnedCount == 0, "plan starts unspawned")
local twos = 0
for seed = 1, 1000 do
	local p = VoyageRules.BuildEncounterPlan(seed)
	if p.PlannedCount == 2 then
		twos += 1
	end
	if p.PlannedCount > 2 then
		check(false, "monster plan exceeded max 2")
	end
end
check(twos > 90 and twos < 210, "second monster chance roughly 15% (" .. tostring(twos) .. "/1000)")

-- Navigation math --------------------------------------------------------------
check(near(NavigationMath.headingDegrees(Vector3.new(0, 0, -1)), 0), "north heading 0")
check(near(NavigationMath.headingDegrees(Vector3.new(1, 0, 0)), 90), "east heading 90")
check(near(NavigationMath.headingDegrees(Vector3.new(0, 0, 1)), 180), "south heading 180")
check(near(NavigationMath.headingDegrees(Vector3.new(-1, 0, 0)), 270), "west heading 270")
check(NavigationMath.cardinal(0) == "N", "cardinal N")
check(NavigationMath.cardinal(90) == "E", "cardinal E")
check(NavigationMath.cardinal(225) == "SW", "cardinal SW")
check(near(NavigationMath.distanceStuds(Vector3.new(0, 5, 0), Vector3.new(3, 9, 4)), 5), "flat distance")
check(near(NavigationMath.bearingDegrees(Vector3.new(0, 0, 0), Vector3.new(10, 0, 0)), 90), "bearing east 90")
check(near(NavigationMath.relativeBearing(350, 10), 20), "relative bearing wraps")
check(NavigationMath.shouldShowMarker("Always", false, false) == true, "Always marker visible")
check(NavigationMath.shouldShowMarker("AfterSighting", false, false) == false, "AfterSighting hidden before sighting")
check(NavigationMath.shouldShowMarker("AfterSighting", false, true) == true, "AfterSighting visible after local sighting")
check(NavigationMath.shouldShowMarker("AfterSighting", true, false) == true, "AfterSighting visible after Atlas discovery")
check(NavigationMath.shouldShowMarker("AfterDiscovery", false, true) == false, "AfterDiscovery ignores local sighting")
check(NavigationMath.shouldShowMarker("AfterDiscovery", true, false) == true, "AfterDiscovery visible after discovery")
local chart = NavigationMath.worldToChart(Vector3.new(-100, 0, 150), GameConfig.MapBounds)
check(chart.X >= 0 and chart.X <= 1 and chart.Y >= 0 and chart.Y <= 1, "chart position normalized")
local back = NavigationMath.chartToWorld(Vector2.new(chart.X, chart.Y), GameConfig.MapBounds)
check(math.abs(back.X + 100) < 0.01 and math.abs(back.Z - 150) < 0.01, "chart round-trip")

-- Catalogs / loot --------------------------------------------------------------
local common = SalvageLootTables.Get("WreckCommon")
check(type(common) == "table" and #common >= 3, "wreck common loot table")
local seedState = 7
local rng = {
	NextNumber = function(_self, a, b)
		seedState = (seedState * 16807) % 2147483647
		local unit = (seedState - 1) / 2147483646
		if a == nil then
			return unit
		end
		return (a or 0) + ((b or 0) - (a or 0)) * unit
	end,
}
rng.NextInteger = function(self, a, b)
	return math.floor(self:NextNumber(a, (b or a) + 0.999999))
end
local loot = SalvageLootTables.Roll("WreckCommon", rng, ItemCatalog.Items)
local lootCount = 0
for itemId, count in pairs(loot) do
	lootCount += 1
	check(ItemCatalog.Items[itemId] ~= nil and count >= 1, "rolled loot item exists in catalog")
end
check(lootCount == 1, "weighted roll selects one item entry")
check(SalvageLootTables.Roll("Missing", rng, ItemCatalog.Items) ~= nil and next(SalvageLootTables.Roll("Missing", rng, ItemCatalog.Items)) == nil, "unknown loot table yields empty")
check(MonsterCatalog.HealthFor("Kraken", 1) < MonsterCatalog.HealthFor("Kraken", 4), "monster health scales with crew")
check(MonsterCatalog.HealthFor("Kraken", 4) <= MonsterCatalog.Get("Kraken").MaxHealth, "monster health capped")
local pickSeen = {}
for seed = 1, 60 do
	local pick = MonsterCatalog.Pick(seed, 1)
	check(pick == "Kraken" or pick == "AbyssalSerpent", "monster pick returns roster species")
	check(MonsterCatalog.Pick(seed, 1) == pick, "monster pick deterministic for seed")
	pickSeen[pick] = true
end
check(pickSeen.Kraken and pickSeen.AbyssalSerpent, "seeded monster pick reaches both species")
check(MonsterCatalog.Get("Kraken").AttackStyle == "Grapple" and MonsterCatalog.Get("AbyssalSerpent").AttackStyle == "Pass", "distinct monster attack styles")
check(MonsterCatalog.Get("Kraken").LeakZones.Port == "MidPort" and MonsterCatalog.Get("Kraken").LeakZones.Starboard == "MidStarboard", "kraken grapple zones")
check(MonsterCatalog.Get("AbyssalSerpent").LeakZones.Port == "BowPort" and MonsterCatalog.Get("AbyssalSerpent").LeakZones.Starboard == "BowStarboard", "serpent pass zones")
check(POICatalog.Places.BrokenFleet ~= nil and POICatalog.Places.LanternHouse ~= nil and POICatalog.Places.StartingTunnel ~= nil, "three POIs defined")
check(#CrewSignalCatalog.Order >= 8, "crew signal allowlist populated")
check(CrewSignalCatalog.Signals.MonsterSighted.Cooldown >= 1, "crew signal cooldown present")
check(TutorialCatalog.Tips.Helm ~= nil and TutorialCatalog.Tips.WreckAnchor ~= nil, "tutorial tips populated")

-- Profile schema ---------------------------------------------------------------
local fresh = ProfileSchema.Reconcile(nil)
check(fresh.Marks == 0 and fresh.CaptainRank == 1, "fresh profile defaults")
check(fresh.Atlas.DiscoveredPlaces.StartingTunnel == true, "starting tunnel default discovered")
local dirty = ProfileSchema.Reconcile({ Marks = -50, CaptainXP = 420, Refits = { HullReinforcement = 99 }, TutorialSeen = { Helm = true } })
check(dirty.Marks == 0 and dirty.RankedCheck == nil, "negative marks clamped")
check(dirty.Refits.HullReinforcement == 3 and dirty.PurchasedRefits.HullReinforcement == 3, "refit levels clamped and mirrored")
check(dirty.CaptainRank == 3, "rank reconciled from XP")
check(dirty.TutorialSeen.Helm == true, "tutorial seen preserved")

-- SessionCleanup ---------------------------------------------------------------
local cleanup = SessionCleanup.new()
local cleanupRuns = {}
cleanup:Register("sess-1", "Events", function() cleanupRuns.Events = (cleanupRuns.Events or 0) + 1 end)
cleanup:Register("sess-1", "Events", function() cleanupRuns.Events2 = (cleanupRuns.Events2 or 0) + 1 end)
cleanup:Register("sess-1", "Monsters", function() cleanupRuns.Monsters = (cleanupRuns.Monsters or 0) + 1 end)
cleanup:Unregister("sess-2", "Missing")
cleanup:Run("sess-1")
check(cleanupRuns.Events == nil and cleanupRuns.Events2 == 1 and cleanupRuns.Monsters == 1, "cleanup runs latest callbacks once")
cleanup:Run("sess-1")
check(cleanupRuns.Events2 == 1, "cleanup callbacks cleared after run")
local cleanup2 = SessionCleanup.new()
local unregistered = false
cleanup2:Register("s", "A", function() unregistered = true end)
cleanup2:Unregister("s", "A")
cleanup2:Run("s")
check(unregistered == false, "unregistered cleanup does not run")

print(string.format("test_gameplay_rules: %d passed, %d failed", passed, failed))
if failed > 0 then
	error(string.format("%d gameplay rule checks failed", failed))
end
