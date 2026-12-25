-- Pure + service-integration validation for the underwater survey/dive loop.
-- Run: lune run tests/test_underwater_survey.luau

script = {}

local fakePlayers = {}
local connectedPlayers = {}
function fakePlayers:GetPlayers()
	return connectedPlayers
end

local NOW = 1000
local fakeWorkspace = {}
function fakeWorkspace:GetServerTimeNow()
	return NOW
end

game = {
	GetService = function(_, name)
		if name == "Players" then
			return fakePlayers
		elseif name == "Workspace" then
			return fakeWorkspace
		elseif name == "RunService" then
			return { IsStudio = function()
				return true
			end }
		end
		return {}
	end,
}

local UnderwaterConfig = require("../src/underwater/UnderwaterConfig")
local LanternReefConfig = require("../src/gameplay_shared/LanternReefConfig")
local ItemCatalog = require("../src/gameplay_shared/ItemCatalog")
local ProfileSchema = require("../src/gameplay_shared/ProfileSchema")
local ProfileAdapter = require("../src/gameplay_server/ProfileAdapter")
local Rules = require("../src/gameplay_shared/UnderwaterSurveyRules")
local UnderwaterSurveyService = require("../src/gameplay_server/UnderwaterSurveyService")
local UnderwaterSurveyClient = require("../src/gameplay_client/UnderwaterSurveyClient")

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
local function deepEqual(a, b)
	if a == b then
		return true
	end
	if type(a) ~= "table" or type(b) ~= "table" then
		return false
	end
	for k, v in pairs(a) do
		if not deepEqual(v, b[k]) then
			return false
		end
	end
	for k in pairs(b) do
		if a[k] == nil then
			return false
		end
	end
	return true
end

local function makeRemote()
	local remote = { Fired = {} }
	function remote:FireClient(player, payload)
		table.insert(self.Fired, { Player = player, Payload = payload })
	end
	function remote:Last()
		return self.Fired[#self.Fired]
	end
	return remote
end

-- 1. Config integration and reward whitelist ----------------------------------
do
	check(#Rules.DiveZoneOrder == 2 and Rules.DiveZoneOrder[1] == "LanternReef" and Rules.DiveZoneOrder[2] == "DeepWreck", "two authored dive zones ordered")
	for _, zoneId in ipairs(Rules.DiveZoneOrder) do
		check(Rules.IsDiveZone(zoneId), "dive zone enabled: " .. zoneId)
		check(UnderwaterConfig.getZone(zoneId) ~= nil, "dive zone exists in UnderwaterConfig: " .. zoneId)
		local def = Rules.GetDiveZone(zoneId)
		check(def.TargetCount >= 3, "dive zone has a small set of targets: " .. zoneId)
		check(def.InteractRadius > 0 and def.ApproachRadius > 0, "dive zone radii positive: " .. zoneId)
		for _, typeId in ipairs(def.AllowedTypes) do
			check(Rules.IsObjectiveType(typeId), "allowed objective type defined: " .. zoneId .. "." .. typeId)
		end
	end
	check(Rules.GetDiveZone("ShallowKelp") == nil and not Rules.IsDiveZone("ShallowKelp"), "non-authoured zone not dive enabled")
	check(Rules.IsObjectiveType("SurveyMarker") and Rules.IsObjectiveType("SpeciesScan") and Rules.IsObjectiveType("SalvageCache") and Rules.IsObjectiveType("EvidenceRecover"), "objective types defined")
	check(not Rules.IsObjectiveType("FreeLoot"), "unknown objective type rejected")
	check(Rules.MeanWaterLevel == UnderwaterConfig.MeanWaterLevel, "mean water level follows UnderwaterConfig")

	check(Rules.ValidateReward({ Marks = 20, CaptainXP = 30 }) == true, "valid reward accepted")
	check(Rules.ValidateReward({ Marks = 20, Items = { "CaptainLogPage" } }) == true, "valid item reward accepted")
	check(Rules.ValidateReward({ Gold = 10 }) == false, "unknown reward key rejected")
	check(Rules.ValidateReward({ Marks = -5 }) == false, "negative reward rejected")
	check(Rules.ValidateReward({ Marks = 1.5 }) == false, "fractional reward rejected")
	check(Rules.ValidateReward({ Marks = 9999 }) == false, "oversized reward rejected")
	check(Rules.ValidateReward({ Items = { "NotAnItem" } }) == false, "unlisted reward item rejected")
	check(Rules.ValidateReward({ Items = { "CaptainLogPage", "RecoveredCompass", "OldRope", "ScrapMetal" } }) == false, "too many reward items rejected")
	check(Rules.ValidateReward({}) == false, "empty reward rejected")
	check(Rules.ValidateReward("bad") == false, "non-table reward rejected")

	local markerReward = Rules.GetReward({ Id = "x", Type = "SurveyMarker" })
	check(markerReward ~= nil and markerReward.Marks == 10 and markerReward.CaptainXP == 20 and #markerReward.Items == 0, "survey marker reward is fixed whitelist")
	local cacheReward = Rules.GetReward({ Id = "x", Type = "SalvageCache", ItemId = "RecoveredCompass" })
	check(cacheReward ~= nil and cacheReward.Items[1] == "RecoveredCompass", "salvage cache reward includes whitelisted item")
	local badCacheReward = Rules.GetReward({ Id = "x", Type = "SalvageCache", ItemId = "FakeItem" })
	check(badCacheReward ~= nil and #badCacheReward.Items == 0, "unlisted target item is dropped from reward")
	check(Rules.GetReward({ Id = "x", Type = "FreeLoot" }) == nil, "unknown target type has no reward")
	check(Rules.GetReward(nil) == nil, "nil target has no reward")
	check(Rules.GetRewardItem("CaptainLogPage") ~= nil and Rules.GetRewardItem("NotAnItem") == nil, "reward item lookup follows ItemCatalog")
	check(LanternReefConfig.Seed == UnderwaterConfig.getZone("LanternReef").Seed, "Lantern Reef zone integrates LanternReefConfig seed")
end

-- 2. Deterministic placement --------------------------------------------------
do
	local targetsA = Rules.GenerateTargets("LanternReef")
	local targetsB = Rules.GenerateTargets("LanternReef")
	check(#targetsA == Rules.GetDiveZone("LanternReef").TargetCount, "Lantern Reef target count")
	check(deepEqual(targetsA, targetsB), "same seed produces identical targets")
	local layoutA = Rules.Layout("LanternReef")
	local layoutB = Rules.Layout("LanternReef")
	check(layoutA ~= nil and layoutA.Seed == layoutB.Seed, "layout seed stable")
	local offsetTargets = Rules.GenerateTargets("LanternReef", { SeedOffset = 12345 })
	check(not deepEqual(targetsA, offsetTargets), "seed offset changes layout")
	local deepA = Rules.GenerateTargets("DeepWreck")
	local deepB = Rules.GenerateTargets("DeepWreck", { SeedOffset = 0 })
	check(#deepA == Rules.GetDiveZone("DeepWreck").TargetCount, "DeepWreck target count")
	check(deepEqual(deepA, deepB), "DeepWreck layout deterministic with zero offset")

	check(#Rules.GenerateTargets("NotAZone") == 0, "unknown zone produces no targets")
	check(Rules.Layout("NotAZone") == nil, "layout for unknown zone nil")
	check(#Rules.GenerateTargets("LanternReef", { Count = 99 }) == 8, "count override clamped")
	check(#Rules.GenerateTargets("LanternReef", { Count = 2, SeedOffset = 5 }) == 2, "count override respected")
	check(deepEqual(Rules.GenerateTargets("LanternReef", { SeedOffset = 0 / 0 }), targetsA), "NaN offset falls back to zero")

	for _, zoneId in ipairs(Rules.DiveZoneOrder) do
		local zone = UnderwaterConfig.getZone(zoneId)
		local def = Rules.GetDiveZone(zoneId)
		local targets = Rules.GenerateTargets(zoneId)
		local ids = {}
		local names = {}
		local typesSeen = {}
		local minSpacing = def.MinTargetSpacing
		for i, target in ipairs(targets) do
			check(type(target.Id) == "string" and #target.Id > 0 and ids[target.Id] == nil, "target id unique: " .. tostring(target.Id))
			ids[target.Id] = true
			check(type(target.Name) == "string" and string.find(target.Name, zoneId, 1, true) == 1 and names[target.Name] == nil, "target name stable/prefixed: " .. tostring(target.Name))
			names[target.Name] = true
			check(target.ZoneId == zoneId and target.Index == i, "target zone/index match")
			check(table.find(def.AllowedTypes, target.Type) ~= nil, "target type allowed in zone: " .. tostring(target.Type))
			typesSeen[target.Type] = true
			check(UnderwaterConfig.isInZoneBounds(zone, target.X, target.Z, 2), "target inside zone bounds")
			local excluded = UnderwaterConfig.isExcluded(target.X, target.Z, 2)
			check(not excluded, "target outside placement exclusions")
			check(target.Depth >= zone.MinDepth and target.Depth <= zone.TargetDepth + 8 + 1e-6, "target depth in zone band")
			check(near(target.Y, Rules.MeanWaterLevel - target.Depth), "target Y derives from depth")
			check(target.Radius == def.InteractRadius, "target carries interact radius")
			local typeDef = Rules.GetObjectiveType(target.Type)
			if target.Type == "SpeciesScan" then
				check(target.Species ~= nil and table.find(zone.Species, target.Species) ~= nil, "species scan target picks zone species")
			else
				check(target.Species == nil, "non-scan target has no species")
			end
			if typeDef.ItemReward == true then
				check(target.ItemId ~= nil and table.find(def.ItemIds, target.ItemId) ~= nil and ItemCatalog.Get(target.ItemId) ~= nil, "item target uses zone item whitelist")
			else
				check(target.ItemId == nil, "non-item target has no item")
			end
			for j = 1, i - 1 do
				local other = targets[j]
				local dx = target.X - other.X
				local dz = target.Z - other.Z
				check(math.sqrt(dx * dx + dz * dz) >= minSpacing - 1e-6, "targets respect min spacing")
			end
		end
		for _, typeId in ipairs(def.AllowedTypes) do
			check(typesSeen[typeId] == true, "zone layout covers each allowed type: " .. zoneId .. "." .. typeId)
		end
	end

	-- DeepWreck depth/unbounded band sanity.
	for _, target in ipairs(deepA) do
		local zone = UnderwaterConfig.getZone("DeepWreck")
		check(target.Depth >= zone.MinDepth and target.Depth <= 95, "DeepWreck target depth within authored band")
		check(target.Depth <= Rules.DeepHardDepth, "DeepWreck targets above hard depth cap")
	end
	check(Rules.GetTargetById(targetsA, targetsA[1].Id) == targetsA[1], "GetTargetById finds target")
	check(Rules.GetTargetById(targetsA, "Missing") == nil, "GetTargetById missing returns nil")
	check(Rules.GetTargetById(nil, "x") == nil, "GetTargetById nil list safe")
	local cloned = Rules.CloneTarget(targetsA[1])
	check(cloned ~= nil and cloned.Id == targetsA[1].Id and cloned.X == targetsA[1].X and cloned.Completed == nil, "CloneTarget returns plain copy")
	check(Rules.CloneTarget(nil) == nil, "CloneTarget nil safe")
	local summary = Rules.GetObjectiveSummary(targetsA, { [targetsA[1].Id] = true })
	check(summary.Total == #targetsA and summary.Completed == 1 and summary.Remaining == #targetsA - 1, "objective summary counts completed")
	check(summary.ByType[targetsA[1].Type].Completed == 1, "objective summary buckets by type")
	check(Rules.GetObjectiveSummary(nil, nil).Total == 0, "objective summary nil safe")
end

-- 3. Dive safety hooks --------------------------------------------------------
do
	check(not Rules.StartDive(nil, "LanternReef", 100), "StartDive rejects nil player")
	check(not Rules.StartDive("p1", "ShallowKelp", 100), "StartDive rejects non-dive zone")
	check(not Rules.StartDive("p1", "LanternReef", 0 / 0), "StartDive rejects NaN time")
	local started, dive = Rules.StartDive("p1", "LanternReef", 100)
	check(started and dive.ZoneId == "LanternReef" and dive.StartedAt == 100 and dive.MaxSeconds == Rules.MaxDiveSeconds, "StartDive creates generous timer")

	local safe = Rules.EvaluateDive(dive, 100, 8, -100, 150)
	check(safe.Valid and safe.Status == "Safe" and near(safe.RemainingSeconds, 150) and not safe.Warning and not safe.ForceSurface and safe.Lethal == false, "fresh shallow dive is safe")
	local warning = Rules.EvaluateDive(dive, 100 + 120, 8, -100, 150)
	check(warning.Status == "Warning" and warning.Warning and not warning.Expired and not warning.ForceSurface and warning.RemainingSeconds <= Rules.WarningRemainingSeconds, "low remaining time warns before expiry")
	local critical = Rules.EvaluateDive(dive, 100 + 136, 8, -100, 150)
	check(critical.Status == "Critical" and critical.Critical and not critical.Expired and not critical.ForceSurface, "critical remaining time warns strongly")
	local expired = Rules.EvaluateDive(dive, 100 + 151, 8, -100, 150)
	check(expired.Expired and expired.ForceSurface and expired.SelfRecover and expired.Lethal == false and expired.RemainingSeconds == 0, "expired dive self-recovers, never lethal")
	local tooDeep = Rules.EvaluateDive(dive, 110, 20, -100, 150)
	check(tooDeep.Status == "TooDeep" and tooDeep.ForceSurface and not tooDeep.DepthOk and tooDeep.Lethal == false, "too deep in shallow zone triggers safe recovery")
	local deepDive = select(2, Rules.StartDive(7, "DeepWreck", 100))
	local deepOk = Rules.EvaluateDive(deepDive, 110, 90, -140, -270)
	check(deepOk.Status == "Safe" and deepOk.DepthOk, "DeepWreck dive at target depth safe")
	local deepTooDeep = Rules.EvaluateDive(deepDive, 110, 140, -140, -270)
	check(deepTooDeep.Status == "TooDeep" and deepTooDeep.ForceSurface, "DeepWreck hard depth cap triggers recovery")
	local outside = Rules.EvaluateDive(dive, 110, 8, 500, 500)
	check(outside.Status == "OutsideZone" and not outside.InZone and outside.Warning and not outside.ForceSurface, "drifting outside zone warns without forcing")
	local surfacing = Rules.EvaluateDive(dive, 110, 0, -100, 150)
	check(surfacing.Valid and surfacing.Status == "Safe", "surface depth allowed")
	local noDepth = Rules.EvaluateDive(dive, 110)
	check(noDepth.Valid and noDepth.Status == "Safe", "time-only safety evaluation valid")

	check(Rules.EvaluateDive(nil, 100).Status == "Invalid", "nil dive invalid")
	check(Rules.EvaluateDive({ ZoneId = "Bogus", StartedAt = 0, MaxSeconds = 10 }, 5).Valid == false, "unknown dive zone invalid")
	check(Rules.EvaluateDive(dive, 0 / 0).Valid == false, "NaN time invalid")
	check(Rules.EvaluateDive(dive, 110, 0 / 0).Reason == "InvalidDepth", "NaN depth invalid")
	check(Rules.EvaluateDive(dive, 110, -10).Reason == "InvalidDepth", "negative depth invalid")
	check(Rules.EvaluateDive(dive, 110, 8, 0 / 0, 150).Reason == "InvalidPosition", "NaN position invalid")
	check(Rules.EvaluateDive(dive, 110, 8, -100, nil).Valid == false, "partial position invalid")
	check(Rules.GetSafetyMessage("Warning") ~= "" and Rules.GetSafetyMessage("Safe") == "" and Rules.GetSafetyMessage("Bogus") == "", "safety messages mapped")

	-- Ship safety + zone selection.
	check(Rules.EvaluateShipSafety("LanternReef", -100, 150, 8, true) == true, "anchored ship safe at zone center")
	local movingOk, movingReason = Rules.EvaluateShipSafety("LanternReef", -100, 150, 8, false)
	check(not movingOk and movingReason == "ShipUnderway", "moving unanchored ship rejected")
	check(Rules.EvaluateShipSafety("LanternReef", -100, 150, 2, false) == true, "slow unanchored ship safe")
	local farOk, farReason = Rules.EvaluateShipSafety("LanternReef", 500, 500, 0, true)
	check(not farOk and farReason == "ShipOutsideApproachZone", "ship far from zone rejected")
	check(Rules.EvaluateShipSafety("Bogus", -100, 150, 0, true) == false, "unknown zone ship safety rejected")
	check(Rules.EvaluateShipSafety("LanternReef", 0 / 0, 150, 0, true) == false, "NaN ship position rejected")
	check(Rules.EvaluateShipSafety("LanternReef", -100, 150, 0 / 0, true) == false, "NaN ship speed rejected")
	check(Rules.SelectDiveZone(-100, 150) == "LanternReef", "zone selection picks Lantern Reef")
	check(Rules.SelectDiveZone(-140, -270) == "DeepWreck", "zone selection picks DeepWreck")
	check(Rules.SelectDiveZone(900, 900) == nil, "zone selection nil far away")
	check(Rules.SelectDiveZone(0 / 0, 0) == nil, "zone selection nil for NaN")

	-- Interaction validation.
	local target = Rules.GenerateTargets("LanternReef")[1]
	local context = { Phase = "ActiveVoyage", SessionId = "sess-1", ShipSafe = true, CompletedTargets = {}, Now = 110 }
	local request = { Dive = dive, PlayerDepth = target.Depth, PlayerX = target.X, PlayerZ = target.Z }
	check(Rules.ValidateInteraction(request, target, context) == true, "valid interaction accepted")
	local badPhase = table.clone(context)
	badPhase.Phase = "Debrief"
	local okBadPhase, badPhaseReason = Rules.ValidateInteraction(request, target, badPhase)
	check(not okBadPhase and badPhaseReason == "InvalidPhase", "debrief phase interaction rejected")
	for _, phase in ipairs({ "TunnelPreparation", "ReturningToTunnel", "Closed", "RescuedAfterShipLoss", "" }) do
		local c = table.clone(context)
		c.Phase = phase
		local ok = Rules.ValidateInteraction(request, target, c)
		check(not ok, "invalid phase rejected: " .. phase)
	end
	local noSession = table.clone(context)
	noSession.SessionId = ""
	check(select(2, Rules.ValidateInteraction(request, target, noSession)) == "InvalidSession", "missing session rejected")
	local unsafeShip = table.clone(context)
	unsafeShip.ShipSafe = false
	check(select(2, Rules.ValidateInteraction(request, target, unsafeShip)) == "ShipNotSafe", "unsafe ship rejected")
	local completed = table.clone(context)
	completed.CompletedTargets = { [target.Id] = true }
	check(select(2, Rules.ValidateInteraction(request, target, completed)) == "AlreadyCompleted", "completed target rejected")
	local wrongZoneReq = { Dive = dive, PlayerDepth = 8, PlayerX = -140, PlayerZ = -270 }
	check(select(2, Rules.ValidateInteraction(wrongZoneReq, { Id = "d", ZoneId = "DeepWreck", Type = "SurveyMarker", X = -140, Z = -270, Depth = 70 }, context)) == "WrongZone", "wrong dive zone rejected")
	local farTarget = {
		Id = "far_target",
		ZoneId = target.ZoneId,
		Type = target.Type,
		X = -100 + 12,
		Y = target.Y,
		Z = 150,
		Depth = target.Depth,
		Radius = target.Radius,
	}
	local farReq = { Dive = dive, PlayerDepth = target.Depth, PlayerX = -100, PlayerZ = 150 }
	local farOk2, farReason2 = Rules.ValidateInteraction(farReq, farTarget, context)
	check(not farOk2 and farReason2 == "OutOfRange", "out-of-range interaction rejected")
	local expiredReq = { Dive = dive, PlayerDepth = target.Depth, PlayerX = target.X, PlayerZ = target.Z }
	local expiredCtx = table.clone(context)
	expiredCtx.Now = 100 + Rules.MaxDiveSeconds + 1
	check(select(2, Rules.ValidateInteraction(expiredReq, target, expiredCtx)) == "DiveExpired", "expired dive interaction rejected")
	local deepReq = { Dive = dive, PlayerDepth = 30, PlayerX = target.X, PlayerZ = target.Z }
	check(select(2, Rules.ValidateInteraction(deepReq, target, context)) == "TooDeep", "too-deep interaction rejected")
	local outsidePos = { Dive = dive, PlayerDepth = target.Depth, PlayerX = 300, PlayerZ = 300 }
	check(select(2, Rules.ValidateInteraction("bad", target, context)) == "InvalidRequest", "non-table request rejected")
	check(select(2, Rules.ValidateInteraction(outsidePos, target, context)) == "OutsideZone", "outside-zone interaction rejected")
	check(select(2, Rules.ValidateInteraction(request, { Id = "", ZoneId = "LanternReef" }, context)) == "InvalidTarget", "invalid target rejected")
	check(select(2, Rules.ValidateInteraction(request, nil, context)) == "InvalidRequest", "nil target rejected")
	check(select(2, Rules.ValidateInteraction(request, target, nil)) == "InvalidRequest", "nil context rejected")
	local nanReq = { Dive = dive, PlayerDepth = target.Depth, PlayerX = 0 / 0, PlayerZ = target.Z }
	check(select(2, Rules.ValidateInteraction(nanReq, target, context)) == "InvalidPosition", "NaN request position rejected")
	local badCompleted = table.clone(context)
	badCompleted.CompletedTargets = nil
	check(select(2, Rules.ValidateInteraction(request, target, badCompleted)) == "InvalidRequest", "missing completed set rejected")

	-- Payload allowlist.
	check(Rules.SanitizeRequest({ Action = "Interact", TargetId = "LanternReef_Survey_01" }) ~= nil, "valid interact payload accepted")
	check(Rules.SanitizeRequest({ Action = "BeginDive" }) ~= nil and Rules.SanitizeRequest({ Action = "BeginDive", ZoneId = "DeepWreck" }) ~= nil, "valid BeginDive payloads accepted")
	check(Rules.SanitizeRequest({ Action = "EndDive" }) ~= nil and Rules.SanitizeRequest({ Action = "State" }) ~= nil, "valid EndDive/State payloads accepted")
	check(Rules.SanitizeRequest({ Action = "BeginDive", ZoneId = "Bogus" }) == nil, "BeginDive invalid zone rejected")
	check(Rules.SanitizeRequest({ Action = "Interact" }) == nil, "Interact missing target rejected")
	check(Rules.SanitizeRequest({ Action = "Interact", TargetId = "x", ZoneId = "LanternReef" }) == nil, "Interact with zone rejected")
	check(Rules.SanitizeRequest({ Action = "Interact", TargetId = string.rep("a", 65) }) == nil, "overlong target id rejected")
	check(Rules.SanitizeRequest({ Action = "EndDive", TargetId = "x" }) == nil, "EndDive extra field rejected")
	check(Rules.SanitizeRequest({ Action = "GrantReward", TargetId = "x" }) == nil, "unknown action rejected")
	check(Rules.SanitizeRequest({ Action = "State", Extra = true }) == nil, "extra payload field rejected")
	check(Rules.SanitizeRequest("bad") == nil, "non-table payload rejected")
	check(Rules.CompletionKey("sess", "target") == "sess:target", "completion key built")
	check(Rules.CompletionKey("", "target") == nil and Rules.CompletionKey("sess", nil) == nil, "completion key validates inputs")
end

-- 4. Service integration with mock profile/voyage/world -----------------------
do
	connectedPlayers = {}
	local profiles = {}
	local data = {}
	function data:Load(player)
		if profiles[player] == nil then
			profiles[player] = ProfileSchema.Reconcile({ Marks = 10, CaptainXP = 0 })
		end
		return true
	end
	function data:Get(player)
		return profiles[player]
	end
	function data:Mutate(player, callback)
		if profiles[player] == nil then
			return false, "ProfileUnavailable"
		end
		local ok, nextProfile, result = pcall(callback, profiles[player])
		if not ok then
			return false, "MutationFailed"
		end
		if type(nextProfile) == "table" then
			profiles[player] = nextProfile
		end
		return true, result
	end
	function data:MarkDirty(player) end
	function data:Save(player)
		return true
	end
	local adapter = ProfileAdapter.new(data)

	local shipRoot = {
		Position = { X = -100, Y = 0, Z = 150 },
		AssemblyLinearVelocity = { X = 0, Y = 0, Z = 0 },
		Attributes = { TT_AnchorState = "Raised" },
	}
	function shipRoot:GetAttribute(key)
		return self.Attributes[key]
	end
	function shipRoot:SetAttribute(key, value)
		self.Attributes[key] = value
	end
	local charRoot = { Position = { X = -100, Y = -8, Z = 150 } }
	local player = { UserId = 5001, Name = "Diver", Parent = fakePlayers, Attributes = {}, Character = nil }
	function player:SetAttribute(key, value)
		self.Attributes[key] = value
	end
	function player:GetAttribute(key)
		return self.Attributes[key]
	end
	table.insert(connectedPlayers, player)
	adapter:Load(player)

	local voyage = { SessionId = "sess-survey", Phase = "ActiveVoyage", Seed = 4242 }
	local serviceUtil = {
		getPlayerSessionId = function(p)
			if p == player then
				return voyage.SessionId
			end
			return nil
		end,
		getCharacterRoot = function(p)
			if p == player then
				return charRoot
			end
			return nil
		end,
		getShipRoot = function()
			return shipRoot
		end,
		getCrewPlayersInSession = function(sessionId)
			if sessionId == voyage.SessionId then
				return { player }
			end
			return {}
		end,
	}
	local remotes = {
		UnderwaterSurveyState = makeRemote(),
		UnderwaterSurveyResult = makeRemote(),
		ProfileUpdate = makeRemote(),
		UnderwaterSurveyRequest = { OnServerEvent = { Connect = function()
			return { Disconnect = function() end }
		end } },
	}
	local analyticsLogs = {}
	local forceSurfaceCalls = {}
	local surveyHooks = {}
	local ctx = {
		ProfileAdapter = adapter,
		ProfileSchema = ProfileSchema,
		Voyage = voyage,
		ServiceUtil = serviceUtil,
		Remotes = remotes,
		Analytics = {
			Log = function(p, eventName, value)
				table.insert(analyticsLogs, { Event = eventName, Value = value })
			end,
		},
		Progression = {
			PublicProfile = function(_, profile)
				return { Marks = profile.Marks, CaptainXP = profile.CaptainXP, CaptainRank = profile.CaptainRank }
			end,
		},
		OnForceSurface = function(p, safety)
			table.insert(forceSurfaceCalls, { Player = p, Safety = safety })
		end,
		OnSurveyCompleted = function(sessionId, target, p, reward)
			table.insert(surveyHooks, { SessionId = sessionId, TargetId = target.Id, Player = p, Reward = reward })
		end,
	}
	local service = UnderwaterSurveyService.new(ctx)

	-- Deterministic session layout + snapshot.
	NOW = 1000
	local session = service:ResetForVoyage("sess-survey", 4242)
	check(session ~= nil, "ResetForVoyage creates session")
	local allTargets = service:GetTargets("sess-survey")
	check(#allTargets == 9, "session has 9 targets across both dive zones")
	for _, target in ipairs(allTargets) do
		check(target.Completed == false, "fresh target not completed")
	end
	local snapshot = service:GetSnapshot("sess-survey", player)
	check(snapshot ~= nil and #snapshot.Zones == 2 and snapshot.ObjectiveSummary.Total == 9 and snapshot.ObjectiveSummary.Completed == 0, "snapshot lists zones and summary")
	check(service:GetTargets("sess-survey", "LanternReef")[1].Id == Rules.GenerateTargets("LanternReef", { SeedOffset = 4242 })[1].Id, "service targets match deterministic rules")
	local sessionAgain = service:ResetForVoyage("sess-survey", 4242)
	check(deepEqual(sessionAgain.TargetsByZone.LanternReef, session.TargetsByZone.LanternReef), "reset with same seed reproduces targets")
	check(not deepEqual(Rules.GenerateTargets("LanternReef", { SeedOffset = 999 }), Rules.GenerateTargets("LanternReef", { SeedOffset = 4242 })), "different voyage seed changes placement")

	-- BeginDive validation.
	local okDive, diveInfo = service:BeginDive(player, "LanternReef")
	check(okDive == true and diveInfo.ZoneId == "LanternReef" and diveInfo.Dive.MaxSeconds == Rules.MaxDiveSeconds, "BeginDive starts Lantern Reef dive")
	local okDiveAuto, diveAuto = service:BeginDive(player, nil)
	check(okDiveAuto == true and diveAuto.ZoneId == "LanternReef", "BeginDive auto-selects zone from ship position")
	check(service:EndDive(player) == true, "EndDive clears active dive")
	check(service:BeginDive(player, "ShallowKelp") == false, "BeginDive rejects non-dive zone")
	service:EndDive(player)
	voyage.Phase = "Debrief"
	local okPhase, phaseReason = service:BeginDive(player, "LanternReef")
	check(not okPhase and phaseReason == "InvalidPhase", "BeginDive blocked in debrief phase")
	voyage.Phase = "ActiveVoyage"
	shipRoot.AssemblyLinearVelocity = { X = 12, Y = 0, Z = 0 }
	local okMoving, movingReason = service:BeginDive(player, "LanternReef")
	check(not okMoving and movingReason == "ShipUnderway", "BeginDive blocked while ship underway")
	shipRoot.Attributes.TT_AnchorState = "Deployed"
	local okAnchored = service:BeginDive(player, "LanternReef")
	check(okAnchored == true, "BeginDive allowed while anchored")
	service:EndDive(player)
	shipRoot.Attributes.TT_AnchorState = "Raised"
	shipRoot.AssemblyLinearVelocity = { X = 0, Y = 0, Z = 0 }
	shipRoot.Position = { X = 500, Y = 0, Z = 500 }
	charRoot.Position = { X = 500, Y = -8, Z = 500 }
	local okFarShip, farShipReason = service:BeginDive(player, "LanternReef")
	check(not okFarShip and farShipReason == "ShipOutsideApproachZone", "BeginDive blocked outside approach zone")
	local okNoZone, noZoneReason = service:BeginDive(player, nil)
	check(not okNoZone and noZoneReason == "NoSurveyZoneNearby", "BeginDive with no nearby zone rejected")
	shipRoot.Position = { X = -100, Y = 0, Z = 150 }
	charRoot.Position = { X = -100, Y = -8, Z = 150 }

	-- Interaction success + persistence.
	NOW = 1010
	service:BeginDive(player, "LanternReef")
	local lanternTargets = service:GetTargets("sess-survey", "LanternReef")
	local target = lanternTargets[1]
	charRoot.Position = { X = target.X, Y = Rules.MeanWaterLevel - target.Depth, Z = target.Z }
	local beforeProfile = profiles[player]
	local marksBefore = beforeProfile.Marks
	local okInteract, result = service:RequestInteract(player, target.Id)
	check(okInteract == true and result.TargetId == target.Id and result.Reward.Marks > 0 and result.Reward.CaptainXP > 0, "valid interaction grants whitelisted reward")
	check(profiles[player].Marks == marksBefore + result.Reward.Marks, "Marks applied to profile")
	check(profiles[player].CaptainXP == result.Reward.CaptainXP and profiles[player].CaptainRank == ProfileSchema.GetRank(result.Reward.CaptainXP), "XP/rank applied to profile")
	check(profiles[player].Atlas.SurveyCompletions.LanternReef == 1, "Atlas survey completion recorded")
	check(profiles[player].LifetimeStats.SurveysCompleted == 1, "Lifetime survey counter recorded")
	local logEntry = profiles[player].VoyageLogbook[1]
	check(logEntry ~= nil and logEntry.SessionId == "sess-survey" and logEntry.NotableEvents[1].Type == "SurveyCompleted", "survey recorded as logbook notable event")
	check(remotes.ProfileUpdate:Last() ~= nil and remotes.ProfileUpdate:Last().Payload.Marks == profiles[player].Marks, "ProfileUpdate emitted")
	check(remotes.UnderwaterSurveyState:Last() ~= nil, "SurveyState emitted on completion")
	check(#surveyHooks == 1 and surveyHooks[1].TargetId == target.Id, "OnSurveyCompleted hook fired")
	check(#analyticsLogs == 1 and analyticsLogs[1].Event == "SurveyCompleted", "analytics logged survey completion")
	local afterTargets = service:GetTargets("sess-survey", "LanternReef")
	for _, t in ipairs(afterTargets) do
		check(t.Completed == (t.Id == target.Id), "completed flag reflected in targets")
	end
	NOW = 1012
	local okAgain, againReason = service:RequestInteract(player, target.Id)
	check(not okAgain and againReason == "AlreadyCompleted", "completed target cannot be rewarded twice")
	check(profiles[player].Marks == marksBefore + result.Reward.Marks, "duplicate interaction does not change Marks")

	-- Interaction validation failures.
	local target2 = lanternTargets[2]
	local farTarget2 = lanternTargets[2]
	for _, candidate in ipairs(lanternTargets) do
		if candidate.Id ~= target.Id then
			local dx = candidate.X - UnderwaterConfig.getZone("LanternReef").Center.X
			local dz = candidate.Z - UnderwaterConfig.getZone("LanternReef").Center.Z
			if dx * dx + dz * dz > (Rules.GetDiveZone("LanternReef").InteractRadius + 3) ^ 2 then
				farTarget2 = candidate
				break
			end
		end
	end
	NOW = 1014
	local lanternCenter = UnderwaterConfig.getZone("LanternReef").Center
	charRoot.Position = { X = lanternCenter.X, Y = Rules.MeanWaterLevel - farTarget2.Depth, Z = lanternCenter.Z }
	local okRange, rangeReason = service:RequestInteract(player, farTarget2.Id)
	check(not okRange and rangeReason == "OutOfRange", "out-of-range interaction rejected")
	check(profiles[player].Atlas.SurveyCompletions.LanternReef == 1, "failed interaction leaves profile unchanged")
	NOW = 1016
	charRoot.Position = { X = target2.X, Y = Rules.MeanWaterLevel - target2.Depth, Z = target2.Z }
	voyage.Phase = "ReturningToTunnel"
	local okBadPhase, badPhaseReason = service:RequestInteract(player, target2.Id)
	check(not okBadPhase and badPhaseReason == "InvalidPhase", "interaction blocked in returning phase")
	voyage.Phase = "ActiveVoyage"
	shipRoot.AssemblyLinearVelocity = { X = 10, Y = 0, Z = 0 }
	NOW = 1017
	local okShip, shipReason = service:RequestInteract(player, target2.Id)
	check(not okShip and shipReason == "ShipUnderway", "interaction blocked while ship underway")
	shipRoot.AssemblyLinearVelocity = { X = 0, Y = 0, Z = 0 }
	NOW = 1018
	local okUnknown, unknownReason = service:RequestInteract(player, "MissingTarget")
	check(not okUnknown and unknownReason == "UnknownTarget", "unknown target rejected")
	NOW = 1020
	local okBadId = service:RequestInteract(player, nil)
	check(not okBadId, "nil target rejected")
	NOW = 1022
	local okRollback, rollbackReason
	profiles[player] = nil
	okRollback, rollbackReason = service:RequestInteract(player, target2.Id)
	check(not okRollback and rollbackReason == "ProfileUnavailable", "profile failure rejects interaction")
	profiles[player] = beforeProfile
	local rolledBack = service:GetTargets("sess-survey", "LanternReef")[2]
	check(rolledBack.Completed == false, "failed profile mutation rolls back completion")
	NOW = 1024
	service:EndDive(player)
	local okNotDiving, notDivingReason = service:RequestInteract(player, target2.Id)
	check(not okNotDiving and notDivingReason == "NotDiving", "interaction requires active dive")

	-- Safety expiry + self-recovery (never lethal).
	NOW = 1100
	service:BeginDive(player, "LanternReef")
	NOW = 1100 + 100
	local safeNow = service:GetDiveSafety(player)
	check(safeNow ~= nil and safeNow.Status == "Safe" and safeNow.Lethal == false, "active dive safety safe")
	NOW = 1100 + 130
	local warningNow = service:GetDiveSafety(player)
	check(warningNow ~= nil and warningNow.Status == "Warning" and warningNow.Warning, "dive safety warns before expiry")
	NOW = 1100 + Rules.MaxDiveSeconds + 5
	local expiredNow = service:GetDiveSafety(player)
	check(expiredNow ~= nil and expiredNow.Expired and expiredNow.ForceSurface and expiredNow.Ended == true and expiredNow.Lethal == false, "expired dive self-recovers")
	check(#forceSurfaceCalls == 1 and forceSurfaceCalls[1].Player == player, "force-surface hook fired once")
	check(service:GetDiveSafety(player) == nil, "ended dive no longer active")
	check(profiles[player].Marks == marksBefore + result.Reward.Marks, "expiry never alters rewards or kills")

	-- Too deep recovery.
	NOW = 2000
	service:BeginDive(player, "LanternReef")
	charRoot.Position = { X = -100, Y = Rules.MeanWaterLevel - 40, Z = 150 }
	NOW = 2010
	local deepSafety = service:GetDiveSafety(player)
	check(deepSafety ~= nil and deepSafety.Status == "TooDeep" and deepSafety.ForceSurface and deepSafety.Ended == true and deepSafety.Lethal == false, "too-deep dive self-recovers")
	check(#forceSurfaceCalls == 2, "force-surface hook fired for depth recovery")
	charRoot.Position = { X = -100, Y = -8, Z = 150 }

	-- DeepWreck zone interaction + item reward + logbook/state.
	NOW = 3000
	shipRoot.Position = { X = -140, Y = 0, Z = -270 }
	shipRoot.Attributes.TT_AnchorState = "Deployed"
	shipRoot.AssemblyLinearVelocity = { X = 0, Y = 0, Z = 0 }
	local okDeepDive, deepDiveInfo = service:BeginDive(player, "DeepWreck")
	check(okDeepDive == true and deepDiveInfo.ZoneId == "DeepWreck", "DeepWreck dive starts")
	local deepTargets = service:GetTargets("sess-survey", "DeepWreck")
	local itemTarget = nil
	for _, t in ipairs(deepTargets) do
		if t.ItemId ~= nil then
			itemTarget = t
			break
		end
	end
	check(itemTarget ~= nil and ItemCatalog.Get(itemTarget.ItemId) ~= nil, "DeepWreck layout has a whitelisted item target")
	charRoot.Position = { X = itemTarget.X, Y = Rules.MeanWaterLevel - itemTarget.Depth, Z = itemTarget.Z }
	NOW = 3010
	local okDeepInteract, deepResult = service:RequestInteract(player, itemTarget.Id)
	check(okDeepInteract == true and deepResult.Reward.Items[1] == itemTarget.ItemId, "DeepWreck interaction returns whitelisted item reward")
	check(profiles[player].Atlas.SurveyCompletions.DeepWreck == 1 and profiles[player].Atlas.SurveyCompletions.LanternReef == 1, "both zone completions tracked")
	check(profiles[player].VoyageLogbook[1].NotableEvents[1].Type == "SurveyCompleted", "deep survey event recorded in logbook")
	service:EndDive(player)

	-- Remote action path + payload validation.
	service.LastRequest[player] = nil
	NOW = 4000
	local handledBad = service:RequestAction(player, { Action = "GrantReward", TargetId = "x" })
	check(handledBad == false and remotes.UnderwaterSurveyResult:Last().Payload.Success == false, "invalid remote payload rejected")
	local handledState = service:RequestAction(player, { Action = "State" })
	check(handledState == true and remotes.UnderwaterSurveyResult:Last().Payload.Snapshot ~= nil, "State action returns snapshot")
	local handledBegin = service:RequestAction(player, { Action = "BeginDive", ZoneId = "DeepWreck" })
	check(handledBegin == true and remotes.UnderwaterSurveyResult:Last().Payload.Dive ~= nil, "BeginDive action succeeds")
	local okEndAction = service:RequestAction(player, { Action = "EndDive" })
	check(okEndAction == true, "EndDive action succeeds")
	check(service:RequestAction(player, "bad") == false, "non-table remote payload rejected")
	service:RemovePlayer(player)
	check(service:GetDiveSafety(player) == nil, "RemovePlayer clears dive state")
	service:Stop()

	-- Client presentation model.
	local client = UnderwaterSurveyClient.new()
	check(client:SetSnapshot(snapshot) == true, "client accepts snapshot")
	check(client:SetSnapshot("bad") == false, "client rejects invalid snapshot")
	check(#client:GetMarkers() == 9, "client exposes all survey markers")
	for _, marker in ipairs(client:GetMarkers()) do
		check(marker.Reward == nil, "client markers never carry reward data")
		check(type(marker.Label) == "string" and #marker.Label > 0, "marker has display label")
	end
	local clientSummary = client:GetObjectiveSummary()
	check(clientSummary.Total == 9, "client objective summary total")
	local zoneSummary = client:GetObjectiveSummary("LanternReef")
	check(zoneSummary.Total == 4, "client zone objective summary")
	check(#client:GetMarkers("DeepWreck") == 5, "client filters markers by zone")

	local clientDiveOk, clientDive = Rules.StartDive("5001", "LanternReef", 100)
	check(clientDiveOk, "client safety test dive created")
	local diveSnapshot = {
		SessionId = "sess-client",
		Phase = "ActiveVoyage",
		ServerTime = 100,
		Zones = snapshot.Zones,
		Dive = clientDive,
	}
	check(client:SetSnapshot(diveSnapshot), "client accepts dive snapshot")
	check(client:UpdateSafety(100 + 125, 8, -100, 150).Status == "Warning", "client safety warns on low time")
	local hud = client:GetSafetyHud()
	check(hud.Visible and hud.Warning and hud.Message ~= "" and hud.SelfRecover == false, "client safety HUD reflects warning")
	local expiredSafety = client:UpdateSafety(100 + 200, 8, -100, 150)
	check(expiredSafety.Expired and expiredSafety.SelfRecover and expiredSafety.Lethal == false, "client safety expiry never lethal")
	check(client:UpdateSafety(120, 8, -100, 150).Status == "Safe", "client safety recovers to safe reading")

	local waypoint = client:GetWaypoint({ X = -100, Y = -8, Z = 150 }, { X = -100, Y = 0, Z = 150 })
	check(waypoint ~= nil and waypoint.Target == "Ship" and near(waypoint.Depth, 8) and near(waypoint.Distance, 8) and waypoint.Direction.Y > 0, "client tether waypoint points back to ship")
	local surfaceWaypoint = client:GetWaypoint({ X = 0, Y = -6, Z = 0 })
	check(surfaceWaypoint ~= nil and surfaceWaypoint.Target == "Surface" and near(surfaceWaypoint.Distance, 6), "client waypoint falls back to surface")
	check(client:GetWaypoint(nil) == nil and client:GetWaypoint("bad") == nil, "client waypoint rejects invalid position")

	local divePrompt = client:GetDivePrompt({ X = -100, Y = 0, Z = 150 }, 0, false)
	check(divePrompt.Visible and divePrompt.Enabled and divePrompt.ZoneId == "LanternReef" and divePrompt.Label == "DIVE", "client offers DIVE prompt at safe reef approach")
	local movingPrompt = client:GetDivePrompt({ X = -100, Y = 0, Z = 150 }, 12, false)
	check(movingPrompt.Visible and not movingPrompt.Enabled and movingPrompt.Reason == "ShipUnderway", "client disables DIVE while underway")
	check(client:GetDivePrompt({ X = 900, Y = 0, Z = 900 }, 0, true).Visible == false, "client hides DIVE far from zones")

	-- Interaction prompt near an incomplete target (client snapshot from service before completion? refresh from service).
	local freshSnapshot = service:GetSnapshot("sess-survey", player)
	client:SetSnapshot(freshSnapshot)
	local remainingTarget = nil
	for _, t in ipairs(client:GetTargets("LanternReef")) do
		if t.Completed ~= true then
			remainingTarget = t
			break
		end
	end
	check(remainingTarget ~= nil, "incomplete target remains for client prompt test")
	client:SetSnapshot({
		SessionId = "sess-client",
		Phase = "ActiveVoyage",
		ServerTime = 100,
		Zones = snapshot.Zones,
		Dive = { PlayerId = "5001", ZoneId = "LanternReef", StartedAt = 100, MaxSeconds = Rules.MaxDiveSeconds },
	})
	client:UpdateSafety(105, remainingTarget.Depth, remainingTarget.X, remainingTarget.Z)
	local prompt = client:GetInteractionPrompt(remainingTarget.Depth, remainingTarget.X, remainingTarget.Z)
	check(prompt.Visible and prompt.TargetId == remainingTarget.Id and prompt.Label ~= nil, "client shows interaction prompt near target")
	local farPrompt = client:GetInteractionPrompt(remainingTarget.Depth, remainingTarget.X + 40, remainingTarget.Z)
	check(farPrompt.Visible == false, "client hides prompt out of range")
	check(client:GetInteractionPrompt(remainingTarget.Depth, remainingTarget.X, remainingTarget.Z).Visible == true, "client prompt uses fresh distance")
	local tick = client:Tick(105, remainingTarget.Depth, remainingTarget.X, remainingTarget.Z, { X = -100, Y = -8, Z = 150 }, { X = -100, Y = 0, Z = 150 })
	check(tick.Safety ~= nil and tick.Waypoint ~= nil and tick.SafetyHud ~= nil and tick.ObjectiveSummary.Total == 9, "client Tick composes safety/waypoint/summary")
	client:Reset()
	check(client:GetObjectiveSummary().Total == 0 and client:GetSafetyHud() == nil, "client Reset clears snapshot and HUD")
end

print(string.format("test_underwater_survey: %d passed, %d failed", passed, failed))
if failed > 0 then
	error(string.format("%d underwater survey checks failed", failed))
end
