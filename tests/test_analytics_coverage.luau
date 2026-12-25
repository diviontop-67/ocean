-- Pure Lune validation for AnalyticsSchema coverage/bounds and GameplayAnalytics
-- allowlist, counter mapping and studio-safe logging behaviour.
-- Run: lune run tests/test_analytics_coverage.luau

local AnalyticsSchema = require("../src/gameplay_shared/AnalyticsSchema")
local GameplayAnalytics = require("../src/gameplay_server/GameplayAnalytics")

local passed, failed = 0, 0
local function check(cond, msg)
	if cond then
		passed += 1
	else
		failed += 1
		print("FAIL: " .. msg)
	end
end

-- Schema integrity --------------------------------------------------------------
do
	local ok, errors = AnalyticsSchema.Validate()
	check(ok and #errors == 0, "schema validates cleanly" .. (errors[1] and (" (" .. tostring(errors[1]) .. ")") or ""))
	local seen = {}
	for name, def in pairs(AnalyticsSchema.Events) do
		check(type(def.Counter) == "string" and def.Counter ~= "", "counter present: " .. name)
		check(string.sub(def.Counter, 1, 3) == "QA_", "counter uses QA_ prefix: " .. name)
		check(seen[def.Counter] == nil, "counter unique: " .. def.Counter)
		seen[def.Counter] = name
		check(type(def.Max) == "number" and def.Max > 0 and def.Max <= AnalyticsSchema.MaxValue, "bounded cap: " .. name)
		check(type(def.Category) == "string" and def.Category ~= "", "category present: " .. name)
		for key in pairs(def) do
			check(key == "Counter" or key == "Max" or key == "Category" or key == "ValueHint", "no payload-like metadata key: " .. name .. "." .. tostring(key))
		end
	end
	check(#AnalyticsSchema.FunnelStepNames() == 7, "seven existing funnel steps preserved")
end

-- Required product coverage -----------------------------------------------------
do
	local required = {
		"VoyageStarted",
		"VoyageStart",
		"VoyageReturned",
		"VoyageLost",
		"TunnelCleared",
		"DisconnectDuringVoyage",
		"ReconnectToVoyage",
		"ObjectiveStarted",
		"ObjectiveCompleted",
		"ObjectiveFailed",
		"POIDiscovered",
		"FirstPOIDiscovery",
		"FirstSalvage",
		"SalvageStarted",
		"SalvageCompleted",
		"ShipDamaged",
		"ShipRepairCompleted",
		"ShipLeakSealed",
		"BilgePumped",
		"ShipCritical",
		"AnchorChanged",
		"MajorMonsterSpawned",
		"MajorEncounterStarted",
		"FirstMonsterClue",
		"MajorMonsterResolved",
		"MajorEncounterOutcome",
		"CosmeticUnlocked",
		"CosmeticEquipped",
		"SettingChanged",
		"TutorialStepCompleted",
		"TutorialDismissed",
		"FirstHelmInput",
		"PlayerOverboard",
		"CrewRescueCompleted",
		"ShipBoarded",
		"FirstHelmControl",
		"FirstFishCaught",
		"FirstFishCooked",
		"RefitPurchased",
		"RefitShopOpened",
	}
	for _, eventName in ipairs(required) do
		check(AnalyticsSchema.IsAllowedEvent(eventName), "required event allowed: " .. eventName)
		check(AnalyticsSchema.CounterFor(eventName) ~= nil, "required event has counter: " .. eventName)
	end
	check(AnalyticsSchema.IsAllowedEvent("NotARealEvent") == false, "unknown event rejected")
	check(AnalyticsSchema.IsAllowedEvent(nil) == false, "nil event rejected")
	check(AnalyticsSchema.IsAllowedEvent(123) == false, "numeric event rejected")
end

-- Existing counter names preserved for dashboards -------------------------------
do
	check(AnalyticsSchema.CounterFor("VoyageStarted") == "QA_VoyagesStarted", "VoyageStarted counter preserved")
	check(AnalyticsSchema.CounterFor("VoyageReturned") == "QA_VoyagesReturned", "VoyageReturned counter preserved")
	check(AnalyticsSchema.CounterFor("VoyageLost") == "QA_VoyagesLost", "VoyageLost counter preserved")
	check(AnalyticsSchema.CounterFor("MajorMonsterSpawned") == "QA_MonstersSpawned", "monster spawned counter preserved")
	check(AnalyticsSchema.CounterFor("MajorMonsterResolved") == "QA_MonstersResolved", "monster resolved counter preserved")
	check(AnalyticsSchema.CounterFor("POIDiscovered") == "QA_POIsDiscovered", "POI counter preserved")
	check(AnalyticsSchema.CounterFor("FirstFishCaught") == "QA_FishCaught", "fish caught counter preserved")
	check(AnalyticsSchema.CounterFor("RefitPurchased") == "QA_RefitsPurchased", "refit counter preserved")
	check(AnalyticsSchema.CounterFor("ShipBoarded") == "QA_ShipBoarded", "ship boarded counter preserved")
	check(AnalyticsSchema.CounterFor("FirstHelmControl") == "QA_FirstHelmControl", "helm counter preserved")
end

-- Numeric-only bounds (no PII) --------------------------------------------------
do
	check(AnalyticsSchema.SanitizeValue("VoyageStart", 3) == 3, "crew band value preserved")
	check(AnalyticsSchema.SanitizeValue("VoyageStart", 99) == 4, "crew band capped at 4")
	check(AnalyticsSchema.SanitizeValue("MajorEncounterOutcome", 3) == 3, "outcome code preserved")
	check(AnalyticsSchema.SanitizeValue("MajorEncounterOutcome", 99) == 5, "outcome code capped")
	check(AnalyticsSchema.SanitizeValue("SettingChanged", 8) == 8, "setting code preserved")
	check(AnalyticsSchema.SanitizeValue("SettingChanged", 99) == 16, "setting code capped")
	check(AnalyticsSchema.SanitizeValue("VoyageStarted", -5) == 0, "negative values clamp to zero")
	check(AnalyticsSchema.SanitizeValue("ShipDamaged", 12.4) == 12, "fractional values round")
	check(AnalyticsSchema.SanitizeValue("VoyageStarted", 0 / 0) == nil, "NaN value dropped")
	check(AnalyticsSchema.SanitizeValue("VoyageStarted", math.huge) == nil, "infinite value dropped")
	check(AnalyticsSchema.SanitizeValue("VoyageStarted", "player text") == nil, "string value rejected")
	check(AnalyticsSchema.SanitizeValue("VoyageStarted", { Chat = "secret" }) == nil, "table payload rejected")
	check(AnalyticsSchema.SanitizeValue("UnknownEvent", 1) == nil, "unknown event value rejected")

	check(AnalyticsSchema.CrewSizeBand(1) == 1, "crew band 1")
	check(AnalyticsSchema.CrewSizeBand(2) == 2, "crew band 2")
	check(AnalyticsSchema.CrewSizeBand(10) == 4, "crew band capped 4")
	check(AnalyticsSchema.CrewSizeBand(0) == 1, "crew band floor 1")
	check(AnalyticsSchema.CrewSizeBand(0 / 0) == 1, "crew band NaN safe")

	check(AnalyticsSchema.OutcomeCode("Defeated") == 1, "outcome code defeated")
	check(AnalyticsSchema.OutcomeCode("DrivenOff") == 2, "outcome code driven off")
	check(AnalyticsSchema.OutcomeCode("Escaped") == 3, "outcome code escaped")
	check(AnalyticsSchema.OutcomeCode("Trapped") == 4, "outcome code trapped")
	check(AnalyticsSchema.OutcomeCode("Bogus") == 2, "unknown outcome defaults driven off")

	check(AnalyticsSchema.AnchorStateCode("Raised") == 1, "anchor raised code")
	check(AnalyticsSchema.AnchorStateCode("Deployed") == 3, "anchor deployed code")
	check(AnalyticsSchema.AnchorStateCode("Dragging") == 4, "anchor dragging code")
	check(AnalyticsSchema.AnchorStateCode("Weird") == 1, "unknown anchor state defaults raised")

	check(AnalyticsSchema.SettingCode("Sensitivity") == 1, "sensitivity setting code")
	check(AnalyticsSchema.SettingCode("ReducedMotion") == 4, "reduced motion setting code")
	check(AnalyticsSchema.SettingCode("AudioSfx") == 7, "audio sfx setting code")
	check(AnalyticsSchema.SettingCode("Unknown") == nil, "unknown setting rejected")
	check(AnalyticsSchema.SettingCode(nil) == nil, "nil setting rejected")
end

-- Funnel steps ------------------------------------------------------------------
do
	check(AnalyticsSchema.FunnelStep("TunnelSpawn") == 1, "TunnelSpawn step 1")
	check(AnalyticsSchema.FunnelStep("BoardedShip") == 2, "BoardedShip step 2")
	check(AnalyticsSchema.FunnelStep("ClearedTunnel") == 3, "ClearedTunnel step 3")
	check(AnalyticsSchema.FunnelStep("FirstHelmControl") == 4, "FirstHelmControl step 4")
	check(AnalyticsSchema.FunnelStep("FirstDiscovery") == 5, "FirstDiscovery step 5")
	check(AnalyticsSchema.FunnelStep("FirstMonsterEncounter") == 6, "FirstMonsterEncounter step 6")
	check(AnalyticsSchema.FunnelStep("FirstReturn") == 7, "FirstReturn step 7")
	check(AnalyticsSchema.FunnelStep("BogusStep") == nil, "unknown funnel step rejected")
	check(AnalyticsSchema.FunnelStep(nil) == nil, "nil funnel step rejected")
	local names = AnalyticsSchema.FunnelStepNames()
	table.sort(names)
	check(names[1] == "BoardedShip" and names[#names] == "TunnelSpawn", "funnel names sorted complete")
end

-- GameplayAnalytics integration (studio/Lune-safe shadow counters) -------------
do
	check(GameplayAnalytics.IsAllowedEvent("VoyageStart") == true, "analytics exposes schema allowlist")
	check(GameplayAnalytics.IsAllowedEvent("Bogus") == false, "analytics rejects unknown events")

	local beforeUnknown = GameplayAnalytics.GetCounter("QA_VoyagesStarted")
	check(GameplayAnalytics.Log(nil, "Bogus", 1) == false, "unknown event returns false")
	check(GameplayAnalytics.GetCounter("QA_VoyagesStarted") == beforeUnknown, "unknown event increments nothing")

	local beforeStart = GameplayAnalytics.GetCounter("QA_VoyageStarts")
	local result = GameplayAnalytics.Log(nil, "VoyageStart", 3)
	check(result == false, "Lune/studio-like Log never claims platform write")
	check(GameplayAnalytics.GetCounter("QA_VoyageStarts") == beforeStart + 1, "VoyageStart increments bounded counter")

	local beforeFish = GameplayAnalytics.GetCounter("QA_FishCaught")
	GameplayAnalytics.Log(nil, "FirstFishCaught", 1)
	check(GameplayAnalytics.GetCounter("QA_FishCaught") == beforeFish + 1, "existing FirstFishCaught counter retained")

	local beforeFunnel = GameplayAnalytics.GetCounter("QA_Funnel_ClearedTunnel")
	check(GameplayAnalytics.LogFunnel(nil, "ClearedTunnel") == false, "funnel studio-like returns false")
	check(GameplayAnalytics.GetCounter("QA_Funnel_ClearedTunnel") == beforeFunnel + 1, "funnel shadow counter increments")
	local beforeBogus = GameplayAnalytics.GetCounter("QA_Funnel_Bogus")
	check(GameplayAnalytics.LogFunnel(nil, "Bogus") == false, "unknown funnel rejected")
	check(GameplayAnalytics.GetCounter("QA_Funnel_Bogus") == beforeBogus, "unknown funnel increments nothing")

	local beforeIncrement = GameplayAnalytics.GetCounter("QA_TestMetric")
	check(GameplayAnalytics.Increment("QA_TestMetric", 4) == true, "generic increment accepts bounded name")
	check(GameplayAnalytics.GetCounter("QA_TestMetric") == beforeIncrement + 4, "generic increment adds delta")
	check(GameplayAnalytics.Increment("", 1) == false, "empty metric name rejected")
	check(GameplayAnalytics.Increment(string.rep("a", 65), 1) == false, "overlong metric name rejected")

	local beforeNaN = GameplayAnalytics.GetCounter("QA_TestMetric")
	GameplayAnalytics.Increment("QA_TestMetric", 0 / 0)
	check(GameplayAnalytics.GetCounter("QA_TestMetric") == beforeNaN + 1, "non-finite increment delta defaults to 1")
end

print(string.format("test_analytics_coverage: %d passed, %d failed", passed, failed))
if failed > 0 then
	error(string.format("%d analytics coverage checks failed", failed))
end
