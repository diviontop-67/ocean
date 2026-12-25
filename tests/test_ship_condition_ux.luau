-- Pure Lune validation for ship condition presentation helpers, chart decision
-- hints, onboarding catalog and ShipDamageService snapshot publishing.
-- Run: lune run tests/test_ship_condition_ux.luau

script = {}

local roblox = require("@lune/roblox")
Vector3 = roblox.Vector3
Vector2 = roblox.Vector2
Color3 = roblox.Color3
CFrame = roblox.CFrame

local ShipConditionRules = require("../src/gameplay_shared/ShipConditionRules")
local NavigationChartRules = require("../src/gameplay_shared/NavigationChartRules")
local TutorialCatalog = require("../src/gameplay_shared/TutorialCatalog")
local POICatalog = require("../src/gameplay_shared/POICatalog")
local ShipDamageService = require("../src/gameplay_server/ShipDamageService")

local passed, failed = 0, 0
local function check(cond, msg)
	if cond then
		passed += 1
	else
		failed += 1
		print("FAIL: " .. msg)
	end
end

-- ShipConditionRules -----------------------------------------------------------
do
	local R = ShipConditionRules
	check(R.HullState(100) == "Intact", "full hull intact")
	check(R.HullState(76) == "Intact", "76 hull intact")
	check(R.HullState(75) == "Damaged", "75 hull damaged")
	check(R.HullState(51) == "Damaged", "51 hull damaged")
	check(R.HullState(50) == "Strained", "50 hull strained")
	check(R.HullState(26) == "Strained", "26 hull strained")
	check(R.HullState(25) == "Breached", "25 hull breached")
	check(R.HullState(0) == "Foundering", "zero hull foundering")
	check(R.HullState(0 / 0) == "Intact", "NaN hull defaults intact")
	check(R.HullState(999) == "Intact", "over-max hull clamps")

	check(R.BilgeState(0) == "Dry" and R.BilgeState(9) == "Dry", "bilge dry below 10")
	check(R.BilgeState(10) == "Low" and R.BilgeState(39) == "Low", "bilge low 10..39")
	check(R.BilgeState(40) == "Rising" and R.BilgeState(69) == "Rising", "bilge rising 40..69")
	check(R.BilgeState(70) == "Flooding" and R.BilgeState(99) == "Flooding", "bilge flooding 70..99")
	check(R.BilgeState(100) == "Overflow", "bilge overflow at 100")
	check(R.BilgeState(-5) == "Dry", "negative bilge clamps dry")

	check(R.IsCritical(25, 0) == true, "hull 25 critical")
	check(R.IsCritical(26, 0) == false, "hull 26 not critical")
	check(R.IsCritical(100, 70) == true, "bilge 70 critical")
	check(R.IsCritical(100, 69) == false, "bilge 69 not critical")

	local arrayLeaks = {
		{ ZoneId = "MidPort", Severity = 0.6, IsPatched = false },
		{ ZoneId = "BowStarboard", Severity = 0.3, IsPatched = false },
		{ ZoneId = "AftPort", Severity = 0, IsPatched = true },
	}
	local summary = R.LeakSummary(arrayLeaks)
	check(summary.Total == 3, "array leak total")
	check(summary.UnpatchedCount == 2 and summary.PatchedCount == 1, "array unpatched/patched counts")
	check(summary.Unpatched[1] == "BowStarboard" and summary.Unpatched[2] == "MidPort", "unpatched zones sorted")
	check(summary.WorstZone == "MidPort", "worst zone selected by severity")
	check(summary.ZoneText == "bow starboard, mid port", "localized zone text")
	check(summary.PortAffected == true and summary.StarboardAffected == true, "both sides affected")

	local mapLeaks = {
		MidStarboard = { Severity = 0.5, IsPatched = false },
	}
	local mapSummary = R.LeakSummary(mapLeaks)
	check(mapSummary.UnpatchedCount == 1 and mapSummary.Unpatched[1] == "MidStarboard", "server map leaks understood")
	check(mapSummary.StarboardAffected == true and mapSummary.PortAffected == false, "map side flags")
	check(R.LeakSummary(nil).UnpatchedCount == 0, "nil leaks safe")

	check(R.RepairPointFor("MidPort") == "RepairPointPort", "port repair point mapping")
	check(R.RepairPointFor("BowStarboard") == "RepairPointStarboard", "starboard repair point mapping")
	check(R.RepairPointFor("Unknown") == nil, "unknown zone has no repair point")
	check(R.ZoneLabel("AftPort") == "aft port", "zone label localized")

	local bothPrompt = R.RepairPrompt(arrayLeaks)
	check(bothPrompt ~= nil and string.find(bothPrompt, "bow starboard, mid port", 1, true) ~= nil, "prompt names localized zones")
	check(bothPrompt ~= nil and string.find(bothPrompt, "port or starboard repair point", 1, true) ~= nil, "prompt points to both repair sides")
	local portPrompt = R.RepairPrompt({ { ZoneId = "MidPort", Severity = 0.4, IsPatched = false } })
	check(portPrompt ~= nil and string.find(portPrompt, "port repair point", 1, true) ~= nil, "port-only prompt")
	check(R.RepairPrompt({}) == nil, "no leak no prompt")

	check(R.RepairHint({ HullHealth = 70, BilgeWater = 50, Leaks = { { ZoneId = "MidPort", Severity = 0.4 } } }) == bothPrompt or string.find(tostring(R.RepairHint({ HullHealth = 70, BilgeWater = 50, Leaks = { { ZoneId = "MidPort", Severity = 0.4 } } })), "mid port", 1, true) ~= nil, "leak hint takes priority over bilge")
	check(string.find(tostring(R.RepairHint({ HullHealth = 100, BilgeWater = 50, Leaks = {} })), "pump the bilge", 1, true) ~= nil, "bilge pump hint when no leaks")
	check(string.find(tostring(R.RepairHint({ HullHealth = 100, BilgeWater = 5, Leaks = {} })), "Minor water", 1, true) ~= nil, "minor bilge hint")
	check(string.find(tostring(R.RepairHint({ HullHealth = 100, BilgeWater = 80, Leaks = {} })), "immediately", 1, true) ~= nil, "flooding hint urgent")
	check(R.RepairHint({ HullHealth = 100, BilgeWater = 0, Leaks = {} }) == nil, "clean ship has no repair hint")

	local secureDeck = R.DeckStatus(true, 80)
	check(secureDeck.HatchSecured == true and secureDeck.Risk == false and secureDeck.HighRisk == false, "secured hatch safe")
	local openDeck = R.DeckStatus(false, 10)
	check(openDeck.Risk == true and openDeck.HighRisk == false, "open hatch risk without high bilge")
	local floodedDeck = R.DeckStatus(false, 50)
	check(floodedDeck.HighRisk == true and string.find(floodedDeck.Text, "downflooding", 1, true) ~= nil, "open hatch with water is high downflood risk")

	local clean = R.Summarize({ HullHealth = 100, BilgeWater = 0, Leaks = {}, HatchesSecured = true })
	check(clean.StatusText == "HULL 100 · BILGE 0", "default status text preserves compact style")
	check(clean.Critical == false and clean.RepairHint == nil, "clean summary no warning")
	check(clean.DeckRisk == false and clean.DeckHighRisk == false, "clean hatch secured")
	local damaged = R.Summarize({ HullHealth = 62, BilgeWater = 45, Leaks = { { ZoneId = "MidPort", Severity = 0.7, IsPatched = false } }, HatchesSecured = false })
	check(damaged.HullState == "Damaged" and damaged.BilgeState == "Rising", "damaged summary states")
	check(damaged.StatusText == "HULL 62 DAMAGED · BILGE 45 RISING", "degraded status text names bands")
	check(damaged.Critical == false, "62/45 not critical")
	check(damaged.UnpatchedCount == 1 and damaged.WorstZone == "MidPort", "summary exposes leak zone")
	check(damaged.DeckRisk == true and damaged.RepairHint ~= nil, "summary exposes deck risk and helper")
end

-- User-facing copy / catalog guidance ------------------------------------------
do
	local ok, errors = TutorialCatalog.Validate()
	check(ok and #errors == 0, "tutorial catalog validates")
	check(TutorialCatalog.IsValid("TunnelSpawn") and TutorialCatalog.IsValid("Chart") and TutorialCatalog.IsValid("Settlement"), "new onboarding tips present")
	check(TutorialCatalog.Get("Helm") ~= nil and TutorialCatalog.Get("Repair") ~= nil, "existing tips preserved")
	check(TutorialCatalog.Get("Missing") == nil, "missing tip returns nil")
	check(TutorialCatalog.IsValid(nil) == false, "nil tip id invalid")
	for _, tipId in ipairs(TutorialCatalog.Order) do
		local tip = TutorialCatalog.Get(tipId)
		check(tip ~= nil and type(tip.Hint) == "string" and tip.Hint ~= "", "tip has concrete action hint: " .. tipId)
	end
	check(string.find(TutorialCatalog.Get("Chart").Hint, "CHART", 1, true) ~= nil, "chart hint names real control")
	check(string.find(TutorialCatalog.Get("Repair").Hint, "PUMP", 1, true) ~= nil, "repair hint names real control")
	check(string.find(TutorialCatalog.Get("Settlement").Body, "refit", 1, true) ~= nil, "settlement tip explains refit")
end

-- Chart decision rules ---------------------------------------------------------
do
	local R = NavigationChartRules
	check(R.CategoryFor({ Id = "BrokenFleet" }, POICatalog) == "Wreck Field", "POI catalog category lookup")
	check(R.CategoryFor({ Id = "LanternHouse" }, POICatalog) == "Landmark", "lighthouse category")
	check(R.CategoryFor({ Id = "StartingTunnel" }, POICatalog) == "Home Port", "base category")
	check(R.CategoryFor({ Id = "Reef1", Hazard = true, HazardLevel = "High" }) == "Hazard", "hazard marker category")
	check(R.CategoryFor({ Id = "X", Category = "Salvage" }) == "Salvage", "custom category preserved")
	check(R.CategoryFor({ Id = "X" }) == "Point of Interest", "default category")
	check(R.HazardLevel({ Hazard = true }) == "High", "hazard flag level")
	check(R.HazardLevel({ HazardLevel = "Medium" }) == "Medium", "explicit hazard level")
	check(R.HazardLevel({ Hazard = false, HazardLevel = "High" }) == nil, "explicit false hazard wins")
	check(R.HazardLevel({ Category = "Reef" }) == "Medium", "reef category implies hazard")
	check(R.HazardLevel({}) == nil, "plain marker not hazard")

	local shipPos = Vector3.new(0, 0, 0)
	local north = R.Describe({ Id = "N", Name = "North Rock", Position = Vector3.new(0, 0, -100) }, shipPos, 0, POICatalog)
	check(north ~= nil and math.abs(north.BearingDeg) < 1e-6, "north marker bearing 0")
	check(math.abs(north.RelativeDeg) < 1e-6 and north.Direction == "ahead", "north marker relative ahead")
	check(north.DistanceStuds > 99.9 and north.DistanceStuds < 100.1, "flat distance computed")
	check(north.CourseHint == "On course — hold heading", "ahead course hint")
	check(north.DisplayLabel == "North Rock · Point of Interest", "display label combines name/category")

	local east = R.Describe({ Id = "E", Name = "Reef", Position = Vector3.new(100, 0, 0), Hazard = true }, shipPos, 0)
	check(math.abs(east.BearingDeg - 90) < 1e-6, "east marker bearing 90")
	check(math.abs(east.RelativeDeg - 90) < 1e-6 and east.Direction == "right", "east marker right")
	check(string.find(east.CourseHint, "starboard", 1, true) ~= nil and string.find(east.CourseHint, "90", 1, true) ~= nil, "east course hint starboard degrees")
	check(east.Hazard == true and string.find(east.DisplayLabel, "! ", 1, true) == 1, "hazard display label prefixed")
	check(east.DisplayLabel ~= north.DisplayLabel, "hazard label distinct")

	local west = R.Describe({ Id = "W", Name = "West Rock", Position = Vector3.new(-80, 0, 0) }, shipPos, 0)
	check(west.Direction == "left" and string.find(west.CourseHint, "port", 1, true) ~= nil, "west marker port hint")
	local south = R.Describe({ Id = "S", Name = "South", Position = Vector3.new(0, 0, 120) }, shipPos, 0)
	check(math.abs(south.BearingDeg - 180) < 1e-6 and south.Direction == "astern", "south marker astern")

	local lines = R.DescribeLines(east)
	check(#lines >= 6, "hazard describe lines include detail")
	local joined = R.DescribeText(east)
	check(string.find(joined, "HAZARD", 1, true) ~= nil and string.find(joined, "Warning", 1, true) ~= nil, "hazard text includes explicit warning")
	check(string.find(R.LegendText(), "Red", 1, true) ~= nil and string.find(R.LegendText(), "hazard", 1, true) ~= nil, "legend explains hazard color + text")

	local markers = {
		Far = { Id = "Far", Name = "Far Wreck", Position = Vector3.new(0, 0, -300) },
		Near = { Id = "Near", Name = "Near Wreck", Position = Vector3.new(0, 0, -50) },
	}
	local nearest = R.PickTarget(markers, shipPos, 0, nil)
	check(nearest ~= nil and nearest.Id == "Near", "nearest landmark selected without waypoint")
	local chosen = R.PickTarget(markers, shipPos, 0, "Far")
	check(chosen ~= nil and chosen.Id == "Far", "explicit waypoint overrides nearest")
	local readout = R.ReadoutText(markers, shipPos, 0, nil)
	check(string.find(readout, "Near Wreck", 1, true) ~= nil and string.find(readout, "nearest known", 1, true) ~= nil, "readout explains nearest fallback")
	check(string.find(R.ReadoutText({}, shipPos, 0, nil), "No landmarks", 1, true) ~= nil, "empty chart readout")

	local eventLine = R.EventLine({ Id = "Shoal", Name = "Shoal event", Position = Vector3.new(0, 0, -60), ExpiresAt = 200 }, shipPos, 0, 150)
	check(eventLine ~= nil and eventLine.RemainingSeconds == 50 and string.find(tostring(eventLine.ExpiryText), "50", 1, true) ~= nil, "active event bearing + approximate expiry")
	check(R.EventLine(nil, shipPos, 0, 0) == nil, "nil event safe")
end

-- ShipDamageService publishes derived state + analytics ------------------------
do
	local root = {
		Position = Vector3.new(0, 0, 0),
		Attributes = {},
	}
	function root:SetAttribute(key, value)
		self.Attributes[key] = value
	end
	function root:GetAttribute(key)
		return self.Attributes[key]
	end
	local fireCount = 0
	local lastPayload = nil
	local logs = {}
	local debug = {}
	local ctx = {
		Voyage = { Phase = "ActiveVoyage", SessionId = "sess-cond" },
		ServiceUtil = {
			getShipRoot = function()
				return root
			end,
			getCrewPlayersInSession = function()
				return { { UserId = 1, Name = "A" } }
			end,
			setDebugAttribute = function(name, value)
				debug[name] = value
			end,
		},
		Remotes = {
			ShipCondition = {
				FireClient = function(_self, _player, payload)
					fireCount += 1
					lastPayload = payload
				end,
			},
		},
		Analytics = {
			Log = function(_player, name, value)
				table.insert(logs, { Name = name, Value = value })
			end,
		},
	}
	root:SetAttribute("TT_HatchesSecured", false)
	local svc = ShipDamageService.new(ctx)
	svc:ResetForVoyage()
	root:SetAttribute("TT_HatchesSecured", false)
	svc:TakeDamage(30, "MidPort", 0.6)
	check(lastPayload ~= nil and lastPayload.HullHealth == 70, "damage publishes hull health")
	check(lastPayload.HullState == "Damaged", "payload includes hull state")
	check(lastPayload.UnpatchedCount == 1 and lastPayload.WorstZone == "MidPort", "payload includes unpatched leak zone")
	check(lastPayload.ZoneText == "mid port", "payload includes localized zone text")
	check(lastPayload.RepairHint ~= nil and string.find(lastPayload.RepairHint, "port repair point", 1, true) ~= nil, "payload includes repair hint")
	check(lastPayload.DeckRisk == true and lastPayload.DeckHighRisk == false, "open hatch risk reported")
	check(root.Attributes.ShipHullState == "Damaged", "root ShipHullState attribute")
	check(root.Attributes.ShipUnpatchedLeaks == 1, "root unpatched leak attribute")
	check(root.Attributes.ShipLeakZones == "mid port", "root localized leak zones attribute")
	check(root.Attributes.ShipRepairHint == lastPayload.RepairHint, "root repair hint attribute")
	check(root.Attributes.ShipDeckRisk == true, "root deck risk attribute")
	check(fireCount >= 1, "condition payload fired to crew")

	svc:AddBilgeWater(75)
	check(lastPayload.BilgeWater == 75 and lastPayload.BilgeState == "Flooding", "bilge flooding reported")
	check(lastPayload.Critical == true, "flooding critical")
	check(root.Attributes.ShipBilgeState == "Flooding" and root.Attributes.ShipCritical == true, "root bilge/critical attributes")

	check(svc:RepairWorstLeakForSide("Port", 1) == "MidPort", "worst port leak repaired")
	check(lastPayload.UnpatchedCount == 0 and lastPayload.RepairHint ~= nil, "repair clears leak hint")
	check(string.find(lastPayload.RepairHint, "pump the bilge", 1, true) ~= nil, "flooding pump hint after repair")
	local pump = svc:PumpBurst(30)
	check(pump == 30 and lastPayload.BilgeWater == 45, "pump removes bilge water")
	check(lastPayload.BilgeState == "Rising" and lastPayload.Critical == false, "bilge within rising band")

	local function countLogs(name)
		local n = 0
		for _, entry in ipairs(logs) do
			if entry.Name == name then
				n += 1
			end
		end
		return n
	end
	check(countLogs("ShipDamaged") == 1, "ShipDamaged analytics logged")
	check(countLogs("ShipRepairCompleted") == 1, "ShipRepairCompleted analytics logged")
	check(countLogs("ShipLeakSealed") == 1, "ShipLeakSealed analytics logged")
	check(countLogs("BilgePumped") == 1, "BilgePumped analytics logged")

	-- Critical state logs once per episode via Step.
	svc:TakeDamage(50, nil, nil)
	check(lastPayload.HullHealth == 20 and lastPayload.HullState == "Breached", "hull breach reported")
	svc:Step(0.1)
	svc:Step(0.1)
	check(countLogs("ShipCritical") == 1, "ShipCritical logged once per critical episode")
	svc:PumpBurst(40)
	svc:Step(0.1)
	check(countLogs("ShipCritical") == 1, "critical still latched while hull breached")
	svc:ResetForVoyage()
	check(lastPayload.HullHealth == 100 and lastPayload.BilgeWater == 0, "reset restores clean snapshot")
	check(lastPayload.HullState == "Intact" and lastPayload.BilgeState == "Dry", "reset clean states")
	local snap = svc:GetConditionSnapshot()
	check(snap.HullHealth == 100 and snap.StatusText == "HULL 100 · BILGE 0", "snapshot helper matches publication")

	-- Secured hatch removes deck risk.
	root:SetAttribute("TT_HatchesSecured", true)
	local beforeFinalDamage = countLogs("ShipDamaged")
	svc:TakeDamage(5, "BowStarboard", 0.4)
	check(lastPayload.DeckRisk == false and lastPayload.DeckHighRisk == false, "secured hatch clears deck risk")
	check(countLogs("ShipDamaged") == beforeFinalDamage + 1, "another damage logs again")
end

print(string.format("test_ship_condition_ux: %d passed, %d failed", passed, failed))
if failed > 0 then
	error(string.format("%d ship condition UX checks failed", failed))
end
