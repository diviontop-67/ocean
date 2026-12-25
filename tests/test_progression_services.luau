-- Pure + profile-adapter validation for cosmetics, unlock sync, profile
-- migration v3, the voyage logbook and the read-only cosmetic controller.
-- Run: lune run tests/test_progression_services.luau

script = {}

local fakePlayers = {}
local connectedPlayers = {}
function fakePlayers:GetPlayers()
	return connectedPlayers
end
function fakePlayers:GetPlayerByUserId(userId)
	for _, player in ipairs(connectedPlayers) do
		if player.UserId == userId then
			return player
		end
	end
	return nil
end

game = {
	GetService = function(_, name)
		if name == "Players" then
			return fakePlayers
		elseif name == "RunService" then
			return { IsStudio = function()
				return true
			end }
		end
		return {}
	end,
}

local ProfileSchema = require("../src/gameplay_shared/ProfileSchema")
local ShipCosmeticCatalog = require("../src/gameplay_shared/ShipCosmeticCatalog")
local ProgressionUnlockCatalog = require("../src/gameplay_shared/ProgressionUnlockCatalog")
local CosmeticRules = require("../src/gameplay_shared/CosmeticRules")
local VoyageLogbook = require("../src/gameplay_shared/VoyageLogbook")
local ProfileAdapter = require("../src/gameplay_server/ProfileAdapter")
local CosmeticService = require("../src/gameplay_server/CosmeticService")
local VoyageLogbookService = require("../src/gameplay_server/VoyageLogbookService")
local CosmeticController = require("../src/gameplay_client/CosmeticController")

local passed, failed = 0, 0
local function check(cond, msg)
	if cond then
		passed += 1
	else
		failed += 1
		print("FAIL: " .. msg)
	end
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

local function cosmeticSlotCount(equipped)
	local count = 0
	for slot, id in pairs(equipped) do
		local def = ShipCosmeticCatalog.Get(id)
		if def ~= nil and def.Slot == slot then
			count += 1
		end
	end
	return count
end

local function makeHarness(opts)
	opts = opts or {}
	connectedPlayers = {}
	local profiles = {}
	local data = {}
	function data:Load(player)
		if profiles[player] == nil then
			profiles[player] = ProfileSchema.Reconcile(opts.initialProfile or {})
		end
		return true
	end
	function data:Get(player)
		return profiles[player]
	end
	function data:IsAvailable(player)
		return profiles[player] ~= nil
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
	function data:Release(player)
		profiles[player] = nil
	end

	local adapter = ProfileAdapter.new(data)
	local remotes = {
		CosmeticState = makeRemote(),
		CosmeticResult = makeRemote(),
		CosmeticRequest = { OnServerEvent = { Connect = function()
			return { Disconnect = function() end }
		end } },
		VoyageLogbookState = makeRemote(),
		ProfileUpdate = makeRemote(),
	}
	local logs = {}
	local analytics = {
		Log = function(player, eventName, value)
			table.insert(logs, { Event = eventName, Value = value })
		end,
	}
	local ctx = {
		ProfileAdapter = adapter,
		Remotes = remotes,
		Analytics = analytics,
		ProfileSchema = ProfileSchema,
		CosmeticAssetResolver = opts.AssetResolver,
	}
	local service = CosmeticService.new(ctx)
	local logbookService = VoyageLogbookService.new(ctx)
	local player = {
		UserId = opts.userId or 9001,
		Name = "Tester",
		Parent = fakePlayers,
		Attributes = {},
	}
	function player:SetAttribute(key, value)
		self.Attributes[key] = value
	end
	function player:GetAttribute(key)
		return self.Attributes[key]
	end
	table.insert(connectedPlayers, player)
	adapter:Load(player)
	return {
		player = player,
		profiles = profiles,
		data = data,
		adapter = adapter,
		remotes = remotes,
		logs = logs,
		service = service,
		logbookService = logbookService,
		profile = function()
			return profiles[player]
		end,
	}
end

-- 1. CosmeticRules pure validation --------------------------------------------
do
	local profile = ProfileSchema.Reconcile({})
	check(CosmeticRules.AchievementCounts(profile).VoyagesReturned == 0, "fresh profile has no voyage achievement")
	local ctx = CosmeticRules.BuildContext(profile)
	check(ctx.Rank == 1, "fresh profile context rank 1")
	check(CosmeticRules.MeetsCosmeticRequirement(profile, "SailTrim_WeatheredCanvas"), "rank 1 cosmetic requirement met")
	check(not CosmeticRules.MeetsCosmeticRequirement(profile, "SailTrim_Stormwoven"), "rank 4 cosmetic requirement not met at rank 1")
	check(not CosmeticRules.MeetsCosmeticRequirement(profile, "MissingCosmetic"), "unknown cosmetic requirement false")

	local canLocked, lockedReason = CosmeticRules.CanEquip(profile, "SailTrim_Stormwoven")
	check(not canLocked and type(lockedReason) == "string", "CanEquip rejects locked cosmetic with reason")
	local canUnknown = CosmeticRules.CanEquip(profile, "MissingCosmetic")
	check(not canUnknown, "CanEquip rejects unknown cosmetic")
	local canMissingProfile = CosmeticRules.CanEquip("bad", "SailTrim_WeatheredCanvas")
	check(not canMissingProfile, "CanEquip rejects non-table profile")
	local canNotReady = CosmeticRules.CanEquip(profile, "SailTrim_WeatheredCanvas", { AssetReady = false })
	check(not canNotReady, "CanEquip rejects asset not ready")
	local canResolver = CosmeticRules.CanEquip(profile, "SailTrim_WeatheredCanvas", { AssetResolver = function()
		return false
	end })
	check(not canResolver, "CanEquip rejects resolver returning false")

	local equipOk, equipDetail = CosmeticRules.ResolveEquip(profile, "SailTrim_WeatheredCanvas")
	check(equipOk and equipDetail.Slot == "SailTrim" and equipDetail.PreviousId == nil, "ResolveEquip equips fresh slot")
	check(profile.EquippedCosmetics.SailTrim == "SailTrim_WeatheredCanvas", "ResolveEquip writes slot")
	check(profile.UnlockedCosmetics.SailTrim_WeatheredCanvas == true, "ResolveEquip records eligible unlock atomically")
	check(profile.UnlockedCosmetics.CaptainTitle_OldSalt == true, "ResolveEquip syncs other eligible rank 1 cosmetic")
	local againOk, againDetail = CosmeticRules.ResolveEquip(profile, "SailTrim_WeatheredCanvas")
	check(againOk and againDetail.AlreadyEquipped == true, "ResolveEquip reports already equipped")

	profile.CaptainXP = 700
	profile.CaptainRank = 5
	local conflictOk, conflictDetail = CosmeticRules.ResolveEquip(profile, "SailTrim_Stormwoven")
	check(conflictOk and conflictDetail.PreviousId == "SailTrim_WeatheredCanvas", "same-slot equip reports previous cosmetic")
	check(profile.EquippedCosmetics.SailTrim == "SailTrim_Stormwoven", "same-slot equip replaces old cosmetic")
	local stripeOk = CosmeticRules.ResolveEquip(profile, "HullStripe_CopperWake")
	check(stripeOk and profile.EquippedCosmetics.SailTrim == "SailTrim_Stormwoven" and profile.EquippedCosmetics.HullStripe == "HullStripe_CopperWake", "equipping another slot preserves existing slot")
	check(cosmeticSlotCount(profile.EquippedCosmetics) == 2, "never two cosmetics in one slot")
	local unequipOk, unequipDetail = CosmeticRules.ResolveUnequip(profile, "SailTrim")
	check(unequipOk and unequipDetail.RemovedId == "SailTrim_Stormwoven" and profile.EquippedCosmetics.SailTrim == nil, "unequip clears slot")
	check(profile.EquippedCosmetics.HullStripe == "HullStripe_CopperWake", "unequip preserves other slots")
	local unequipEmpty = CosmeticRules.ResolveUnequip(profile, "SailTrim")
	check(not unequipEmpty, "unequip empty slot rejected")
	local unequipBadSlot = CosmeticRules.ResolveUnequip(profile, "BogusSlot")
	check(not unequipBadSlot, "unequip unknown slot rejected")

	-- Achievement unlocks derive from lifetime stats + atlas.
	profile.LifetimeStats.VoyagesReturned = 1
	profile.LifetimeStats.MonstersDefeated = 2
	profile.Atlas.DiscoveredPlaces.LanternHouse = true
	profile.Atlas.DiscoveredPlaces.BrokenFleet = true
	local achOk, achDetail = CosmeticRules.ResolveEquip(profile, "Pennant_FirstVoyage")
	check(achOk and profile.EquippedCosmetics.Pennant == "Pennant_FirstVoyage", "achievement cosmetic equips once achievement earned")
	check(achDetail.NewlyUnlocked ~= nil, "achievement equip reports unlocked list")
	local lockedAchievement = CosmeticRules.ResolveEquip(ProfileSchema.Reconcile({}), "ChartStamp_FleetCartographer")
	check(not lockedAchievement, "achievement cosmetic rejected before discovery")
	local trail = { NewCosmetics = {}, NewProgressionUnlocks = {} }
	local dirty = ProfileSchema.Reconcile({ CaptainXP = 1350 })
	dirty.LifetimeStats.VoyagesReturned = 1
	dirty.Atlas.DiscoveredPlaces.LanternHouse = true
	dirty.Atlas.DiscoveredPlaces.BrokenFleet = true
	trail = CosmeticRules.EvaluateUnlocks(dirty)
	local newC = {}
	for _, id in ipairs(trail.NewCosmetics) do
		newC[id] = true
	end
	check(newC.SailTrim_WeatheredCanvas and newC.SailTrim_Stormwoven and newC.Pennant_FirstVoyage and newC.ChartStamp_FleetCartographer, "EvaluateUnlocks finds all eligible cosmetics")
	local newP = {}
	for _, id in ipairs(trail.NewProgressionUnlocks) do
		newP[id] = true
	end
	check(newP.QuickBilgeKit and newP.GalleyRack and newP.LanternKeeper and newP.ReinforcedLocker and newP.FleetResearcher and newP.ChartRoom and newP.SalvageLedger and newP.StormRigging, "EvaluateUnlocks syncs progression unlock chain")
	check(newP.MasterVoyager == nil, "rank 10 progression unlock not granted at lower rank")
	check(dirty.UnlockedCosmetics.SailTrim_Stormwoven == nil, "EvaluateUnlocks does not mutate profile unlocks")

	-- Strict payloads.
	check(CosmeticRules.SanitizePayload({ Action = "Equip", CosmeticId = "SailTrim_WeatheredCanvas" }) ~= nil, "valid equip payload accepted")
	check(CosmeticRules.SanitizePayload({ Action = "Unequip", Slot = "SailTrim" }) ~= nil, "valid unequip payload accepted")
	check(CosmeticRules.SanitizePayload({ Action = "Equip", CosmeticId = "Missing" }) == nil, "unknown cosmetic payload rejected")
	check(CosmeticRules.SanitizePayload({ Action = "Equip", CosmeticId = "SailTrim_WeatheredCanvas", Slot = "SailTrim" }) == nil, "client-supplied slot on equip rejected")
	check(CosmeticRules.SanitizePayload({ Action = "Unequip", Slot = "SailTrim", CosmeticId = "SailTrim_WeatheredCanvas" }) == nil, "client-supplied cosmetic on unequip rejected")
	check(CosmeticRules.SanitizePayload({ Action = "Unequip", Slot = "Bogus" }) == nil, "unknown slot payload rejected")
	check(CosmeticRules.SanitizePayload({ Action = "Grant", CosmeticId = "SailTrim_WeatheredCanvas" }) == nil, "unknown action payload rejected")
	check(CosmeticRules.SanitizePayload({ Action = "Equip", CosmeticId = "SailTrim_WeatheredCanvas", Extra = 1 }) == nil, "extra payload field rejected")
	check(CosmeticRules.SanitizePayload("bad") == nil, "non-table payload rejected")
end

-- Helper defined above.

-- 2. CosmeticService equip/unlock validation + persistence --------------------
do
	local h = makeHarness()
	local player = h.player
	local state = h.service:GetState(player)
	check(state.Available == true and #state.Cosmetics == #ShipCosmeticCatalog.Order, "GetState lists full catalog")
	check(state.EquippedCosmetics.SailTrim == nil, "fresh state has nothing equipped")
	check(#state.Progression == #ProgressionUnlockCatalog.Order, "GetState lists progression unlocks")
	for _, item in ipairs(state.Cosmetics) do
		check(item.AssetId == nil, "state never exposes raw asset ids")
		check(item.Ready == true, "no resolver configured marks ready")
	end

	local okUnknown, reasonUnknown = h.service:EquipCosmetic(player, "MissingCosmetic")
	check(not okUnknown and reasonUnknown == "UnknownCosmetic", "EquipCosmetic rejects unknown id")
	local okNil = h.service:EquipCosmetic(player, nil)
	check(not okNil, "EquipCosmetic rejects nil id")
	local okLocked, reasonLocked = h.service:EquipCosmetic(player, "HullStripe_AbyssalBlack")
	check(not okLocked and type(reasonLocked) == "string", "EquipCosmetic rejects locked achievement cosmetic")
	check(h.profile().UnlockedCosmetics.HullStripe_AbyssalBlack == nil, "rejected equip does not unlock cosmetic")
	check(h.profile().EquippedCosmetics.HullStripe == nil, "rejected equip does not change slots")

	local okEquip, detailEquip = h.service:EquipCosmetic(player, "SailTrim_WeatheredCanvas")
	check(okEquip == true and detailEquip.Slot == "SailTrim", "EquipCosmetic succeeds for eligible rank 1 cosmetic")
	check(h.profile().EquippedCosmetics.SailTrim == "SailTrim_WeatheredCanvas", "equipped cosmetic persisted to profile")
	check(h.profile().UnlockedCosmetics.SailTrim_WeatheredCanvas == true, "unlock persisted with equip")
	check(player:GetAttribute("EquippedCosmetic_SailTrim") == "SailTrim_WeatheredCanvas", "ProfileAdapter mirrors equipped attribute")
	check(h.remotes.CosmeticState:Last() ~= nil and h.remotes.CosmeticState:Last().Payload.EquippedCosmetics.SailTrim == "SailTrim_WeatheredCanvas", "CosmeticState remote emitted")
	check(#h.logs > 0, "analytics logged equip")

	-- Raise rank and replace same slot without disturbing other slots.
	h.adapter:Mutate(player, function(profile)
		profile.CaptainXP = 700
		profile.RankXP = 700
		profile.CaptainRank = 5
		return profile, true
	end)
	local okStripe = h.service:EquipCosmetic(player, "HullStripe_CopperWake")
	check(okStripe, "rank 2 stripe equips at rank 5")
	local okReplace, replaceDetail = h.service:EquipCosmetic(player, "SailTrim_Stormwoven")
	check(okReplace and replaceDetail.PreviousId == "SailTrim_WeatheredCanvas", "same-slot equip replaces previous")
	check(h.profile().EquippedCosmetics.SailTrim == "SailTrim_Stormwoven", "slot conflict resolves to new cosmetic")
	check(h.profile().EquippedCosmetics.HullStripe == "HullStripe_CopperWake", "slot conflict preserves other slots")
	check(cosmeticSlotCount(h.profile().EquippedCosmetics) == 2, "profile has one cosmetic per slot")

	local okUnlock = h.service:UnlockCosmetic(player, "SailTrim_Stormwoven")
	check(okUnlock == true, "UnlockCosmetic accepts already-unlocked")
	local okUnlockLocked, unlockLockedReason = h.service:UnlockCosmetic(player, "CaptainTitle_MasterMariner")
	check(not okUnlockLocked and type(unlockLockedReason) == "string", "UnlockCosmetic rejects locked high-rank cosmetic")
	check(h.profile().UnlockedCosmetics.CaptainTitle_MasterMariner == nil, "locked unlock not recorded")

	local okUnequip, unequipDetail = h.service:UnequipCosmetic(player, "SailTrim")
	check(okUnequip and unequipDetail.RemovedId == "SailTrim_Stormwoven", "UnequipCosmetic clears slot")
	check(h.profile().EquippedCosmetics.SailTrim == nil, "unequip persisted")
	check(player:GetAttribute("EquippedCosmetic_SailTrim") == nil, "unequip clears mirrored attribute")
	check(h.profile().EquippedCosmetics.HullStripe == "HullStripe_CopperWake", "unequip keeps other slots")
	local okUnequipAgain = h.service:UnequipCosmetic(player, "SailTrim")
	check(not okUnequipAgain, "unequip empty slot rejected")
	local okUnequipBad = h.service:UnequipCosmetic(player, "Bogus")
	check(not okUnequipBad, "unequip unknown slot rejected")

	-- Achievement unlock via profile stats, then equip.
	h.adapter:Mutate(player, function(profile)
		profile.LifetimeStats.VoyagesReturned = 1
		profile.Atlas.DiscoveredPlaces.LanternHouse = true
		return profile, true
	end)
	local okPennant = h.service:EquipCosmetic(player, "Pennant_FirstVoyage")
	check(okPennant, "achievement cosmetic equips after lifetime stat set")
	local okTint = h.service:UnlockCosmetic(player, "LanternTint_LanternGreen")
	check(okTint and h.profile().UnlockedCosmetics.LanternTint_LanternGreen == true, "lantern achievement unlock recorded")
	h.adapter:Mutate(player, function(profile)
		profile.Atlas.DiscoveredPlaces.BrokenFleet = true
		return profile, true
	end)
	local unlockEligibleOk, eligibleResult = h.service:UnlockEligible(player)
	check(unlockEligibleOk and h.profile().ProgressionUnlocks.QuickBilgeKit == true and h.profile().ProgressionUnlocks.LanternKeeper == true, "UnlockEligible syncs progression unlocks")
	check(#eligibleResult.NewCosmetics >= 1, "UnlockEligible reports newly eligible cosmetics")

	-- RequestAction remote path + rate limit.
	h.service.LastRequest[player] = nil
	local handledInvalid = h.service:RequestAction(player, { Action = "Equip", CosmeticId = "SailTrim_WeatheredCanvas", Extra = true })
	check(handledInvalid == false and h.remotes.CosmeticResult:Last() ~= nil and h.remotes.CosmeticResult:Last().Payload.Success == false, "RequestAction rejects invalid client payload")
	local secondImmediate = h.service:RequestAction(player, { Action = "Unequip", Slot = "HullStripe" })
	check(secondImmediate == false, "RequestAction rate-limits immediate repeat")
	h.service.LastRequest[player] = nil
	local handledUnequip = h.service:RequestAction(player, { Action = "Unequip", Slot = "HullStripe" })
	check(handledUnequip == true and h.profile().EquippedCosmetics.HullStripe == nil, "RequestAction handles valid unequip")
	check(h.remotes.CosmeticResult:Last().Payload.Success == true, "RequestAction fires success result")

	-- Wrong parent player rejected.
	local stranger = { UserId = 9999, Name = "Stranger", Parent = {}, Attributes = {} }
	function stranger:SetAttribute(k, v)
		self.Attributes[k] = v
	end
	function stranger:GetAttribute(k)
		return self.Attributes[k]
	end
	local okStranger = h.service:EquipCosmetic(stranger, "SailTrim_WeatheredCanvas")
	check(not okStranger, "service rejects player not parented to Players")
end

-- 3. Asset readiness gating ----------------------------------------------------
do
	local resolverResult = false
	local h = makeHarness({ AssetResolver = function()
		return resolverResult
	end })
	local player = h.player
	local okEquipReady = h.service:EquipCosmetic(player, "SailTrim_WeatheredCanvas")
	check(not okEquipReady and type(okEquipReady) == "boolean", "equip blocked while asset resolver reports missing")
	check(h.profile().EquippedCosmetics.SailTrim == nil, "blocked asset equip leaves slot empty")
	local okUnlockWhileMissing = h.service:UnlockCosmetic(player, "SailTrim_WeatheredCanvas")
	check(okUnlockWhileMissing and h.profile().UnlockedCosmetics.SailTrim_WeatheredCanvas == true, "unlock may be recorded while asset missing")
	local state = h.service:GetState(player)
	local found = nil
	for _, item in ipairs(state.Cosmetics) do
		if item.Id == "SailTrim_WeatheredCanvas" then
			found = item
		end
	end
	check(found ~= nil and found.Ready == false, "state marks asset not ready")
	resolverResult = true
	local okEquipNow = h.service:EquipCosmetic(player, "SailTrim_WeatheredCanvas")
	check(okEquipNow == true, "equip succeeds once asset ready")
end

-- 4. Profile schema migration v3 idempotency -----------------------------------
do
	local legacy = {
		SchemaVersion = 2,
		Marks = 321,
		CaptainXP = 480,
		RankXP = 480,
		Refits = { HullReinforcement = 2, SailHandling = 1 },
		TutorialSeen = { Helm = true },
		Atlas = {
			DiscoveredPlaces = { StartingTunnel = true, BrokenFleet = true, LanternHouse = false },
			DiscoveredFish = { Koi = true },
			SeenMonsters = { Kraken = true },
			EncounterOutcomes = { Kraken = "DrivenOff" },
		},
		Bestiary = { Kraken = { Seen = true, Encounters = 3, Wins = 2, Escaped = 0, DrivenOff = 1, Defeated = 1 } },
		LifetimeStats = { VoyagesCompleted = 4, VoyagesReturned = 3, FishCaught = 12, MonstersDefeated = 1 },
		UnlockedCosmetics = { "SailTrim_Stormwoven", "MissingCosmetic", 42, "HullStripe_CopperWake" },
		EquippedCosmetics = {
			SailTrim = "HullStripe_CopperWake",
			HullStripe = "HullStripe_CopperWake",
			Pennant = "MissingCosmetic",
			UnknownSlot = "SailTrim_Stormwoven",
		},
		ProgressionUnlocks = { QuickBilgeKit = true, BogusUnlock = true },
		VoyageLogbook = {},
		LegacyField = "keep-me",
	}
	local once = ProfileSchema.Reconcile(legacy)
	local twice = ProfileSchema.Reconcile(once)
	check(once.SchemaVersion == 3 and twice.SchemaVersion == 3, "schema migrates to version 3")
	check(deepEqual(once, twice), "schema reconcile is idempotent")
	check(once.Marks == 321 and once.CaptainXP == 480, "legacy economy fields preserved")
	check(once.Refits.HullReinforcement == 2 and once.PurchasedRefits.HullReinforcement == 2, "refits preserved/mirrored")
	check(once.Atlas.DiscoveredPlaces.BrokenFleet == true and once.Atlas.DiscoveredFish.Koi == true, "atlas discoveries preserved")
	check(once.Bestiary.Kraken.Encounters == 3 and once.TutorialSeen.Helm == true, "bestiary and tutorial preserved")
	check(once.LegacyField == "keep-me", "unknown legacy field preserved")
	check(once.UnlockedCosmetics.SailTrim_Stormwoven == true and once.UnlockedCosmetics.HullStripe_CopperWake == true, "legacy cosmetic list migrated to set")
	check(once.UnlockedCosmetics.MissingCosmetic == nil, "unknown cosmetic id dropped from unlocks")
	check(once.EquippedCosmetics.HullStripe == "HullStripe_CopperWake", "valid equipped slot preserved")
	check(once.EquippedCosmetics.SailTrim == nil and once.EquippedCosmetics.Pennant == nil and once.EquippedCosmetics.UnknownSlot == nil, "mismatched/unknown equipped entries dropped")
	check(once.ProgressionUnlocks.QuickBilgeKit == true and once.ProgressionUnlocks.BogusUnlock == nil, "progression unlock set normalized")
	check(type(once.VoyageLogbook) == "table" and type(once.Atlas.SurveyCompletions) == "table", "new logbook and survey fields defaulted")
	check(once.LifetimeStats.SurveysCompleted == 0, "survey lifetime stat defaulted")
	check(once.CaptainRank == ProfileSchema.GetRank(480), "rank stays derived from XP")

	local surveyDirty = ProfileSchema.Reconcile({
		Atlas = { SurveyCompletions = { LanternReef = 2, DeepWreck = true, Bad = -4, ["x"] = "oops" } },
		VoyageLogbook = { { SessionId = "" }, { SessionId = "s1", Outcome = "Returned" } },
	})
	check(surveyDirty.Atlas.SurveyCompletions.LanternReef == 2 and surveyDirty.Atlas.SurveyCompletions.DeepWreck == 1, "survey completions normalized")
	check(surveyDirty.Atlas.SurveyCompletions.Bad == 0 and surveyDirty.Atlas.SurveyCompletions.x == nil, "invalid survey completion entries sanitized")
	check(#surveyDirty.VoyageLogbook == 1 and surveyDirty.VoyageLogbook[1].SessionId == "s1", "logbook entries sanitized during reconcile")

	local mirrorPlayer = {
		UserId = 7777,
		Name = "Migrator",
		Parent = fakePlayers,
		Attributes = {},
	}
	function mirrorPlayer:SetAttribute(key, value)
		self.Attributes[key] = value
	end
	function mirrorPlayer:GetAttribute(key)
		return self.Attributes[key]
	end
	table.insert(connectedPlayers, mirrorPlayer)
	local profiles = { [mirrorPlayer] = once }
	local data = {
		Load = function(_, player)
			return profiles[player] ~= nil
		end,
		Get = function(_, player)
			return profiles[player]
		end,
	}
	local adapter = ProfileAdapter.new(data)
	adapter:Load(mirrorPlayer)
	check(mirrorPlayer:GetAttribute("EquippedCosmetic_HullStripe") == "HullStripe_CopperWake", "ProfileAdapter mirrors migrated equipped cosmetic")
	check(mirrorPlayer:GetAttribute("EquippedCosmetic_SailTrim") == nil, "ProfileAdapter mirror clears invalid slot")
	check(mirrorPlayer:GetAttribute("VoyageLogbookCount") == 0, "ProfileAdapter mirrors logbook count")
end

-- 5. VoyageLogbook pure bounds ------------------------------------------------
do
	check(VoyageLogbook.SanitizeEntry(nil) == nil, "nil logbook entry rejected")
	check(VoyageLogbook.SanitizeEntry({ SessionId = "" }) == nil, "empty session id entry rejected")
	check(VoyageLogbook.SanitizeEntry({ SessionId = string.rep("a", 65) }) == nil, "overlong session id entry rejected")
	local clean = VoyageLogbook.SanitizeEntry({
		SessionId = "sess-1",
		Outcome = "Bogus",
		DurationSeconds = -10,
		CargoBanked = -5,
		ShipDamage = { HullLost = 500, Leaks = -2 },
		POIsVisited = { "BrokenFleet", "BrokenFleet", "LanternHouse" },
		Objectives = { { Id = "ReefSurvey", State = "Completed" }, { Id = "ReefSurvey", State = "Failed" }, { Id = "", State = "Completed" } },
		FishDiscovered = { "Koi", 42 },
		MonsterOutcome = string.rep("x", 40),
		NotableEvents = { { Type = "A", Detail = "d", At = -1 }, "plain note", { Type = "", Detail = "bad" } },
	})
	check(clean ~= nil and clean.SessionId == "sess-1", "valid logbook entry sanitized")
	check(clean.Outcome == "InProgress" and clean.DurationSeconds == 0 and clean.CargoBanked == 0, "invalid outcome and negative numbers normalized")
	check(clean.ShipDamage.HullLost == 100 and clean.ShipDamage.Leaks == 0, "ship damage clamped")
	check(#clean.POIsVisited == 2 and #clean.FishDiscovered == 1, "lists deduplicated/filtered")
	check(#clean.Objectives == 1 and clean.Objectives[1].State == "Failed", "duplicate objective keeps latest state")
	check(clean.MonsterOutcome == "None", "overlong monster outcome falls back to None")
	check(#clean.NotableEvents == 2, "notable events sanitized")

	local logbook = {}
	for i = 1, 40 do
		logbook = VoyageLogbook.Append(logbook, {
			SessionId = "s-" .. tostring(i),
			Outcome = "Returned",
			DurationSeconds = i,
			CargoBanked = i * 10,
			CompletedAt = i,
		})
	end
	check(#logbook == VoyageLogbook.MaxEntries, "logbook bounded to MaxEntries")
	check(logbook[1].SessionId == "s-16" and logbook[#logbook].SessionId == "s-40", "logbook trims oldest entries")
	local again, added = VoyageLogbook.Append(logbook, { SessionId = "s-40", Outcome = "Returned", CargoBanked = 999 })
	check(added == false and #again == #logbook and again[#again].CargoBanked == 999, "upsert replaces same session without growing")
	check(logbook[#logbook].CargoBanked == 400, "Append does not mutate input logbook")

	-- Record objective / notable event merge and bounds.
	local lb = {}
	for i = 1, 20 do
		lb, _ = VoyageLogbook.RecordNotableEvent(lb, "sess-events", { Type = "SurveyCompleted", Detail = "event " .. tostring(i), At = i })
	end
	check(#lb == 1 and #lb[1].NotableEvents == VoyageLogbook.MaxNotableEvents, "notable events bounded per voyage")
	check(lb[1].NotableEvents[1].Detail == "event 9" and lb[1].NotableEvents[12].Detail == "event 20", "notable events keep newest")
	lb, _ = VoyageLogbook.RecordObjective(lb, "sess-events", { Id = "ReefSurvey", State = "Active" })
	lb, _ = VoyageLogbook.RecordObjective(lb, "sess-events", { Id = "ReefSurvey", State = "Completed" })
	check(#lb[1].Objectives == 1 and lb[1].Objectives[1].State == "Completed", "objective result updates in place")
	local merged, _ = VoyageLogbook.Merge(lb, { SessionId = "sess-events", Outcome = "Returned", CargoBanked = 50, CompletedAt = 99 })
	check(merged[1].Outcome == "Returned" and merged[1].CargoBanked == 50, "settlement summary merges into in-progress entry")
	check(#merged[1].NotableEvents == VoyageLogbook.MaxNotableEvents and #merged[1].Objectives == 1, "merge preserves notable events and objectives")
	check(VoyageLogbook.BuildSummary(nil) == nil, "BuildSummary rejects nil")
	local fromCtx = VoyageLogbook.BuildSummary({ SessionId = "sess-ctx", Outcome = "Lost", Places = { "LanternHouse" }, Fish = { "Koi" }, MarksLost = 70, ShipDamage = { Hull = 25, Leaks = 1 }, CrewRoster = { "A", "B" } })
	check(fromCtx ~= nil and fromCtx.Outcome == "Lost" and fromCtx.CargoLost == 70 and fromCtx.ShipDamage.HullLost == 25 and #fromCtx.Crew == 2, "BuildSummary maps context fields")
	local bounded = ProfileSchema.Reconcile({ VoyageLogbook = (function()
		local list = {}
		for i = 1, 30 do
			list[i] = { SessionId = "m-" .. tostring(i), Outcome = "Returned" }
		end
		return list
	end)() }).VoyageLogbook
	check(#bounded == VoyageLogbook.MaxEntries and bounded[1].SessionId == "m-6", "ProfileSchema trims overlong logbook")
end

-- 6. VoyageLogbookService persistence -----------------------------------------
do
	local h = makeHarness()
	local player = h.player
	local service = h.logbookService
	local recorded = service:RecordVoyage(player, {
		SessionId = "voyage-1",
		Outcome = "Returned",
		DurationSeconds = 600,
		POIsVisited = { "LanternHouse", "BrokenFleet" },
		Objectives = { { Id = "ReefSurvey", State = "Completed" } },
		FishDiscovered = { "Koi" },
		MonsterOutcome = "DrivenOff",
		CargoBanked = 120,
		ShipDamage = { HullLost = 15, Leaks = 2 },
		Crew = { "Tester", "Mate" },
		CompletedAt = 1000,
	})
	check(recorded == true, "RecordVoyage persists entry")
	check(#h.profile().VoyageLogbook == 1 and h.profile().VoyageLogbook[1].SessionId == "voyage-1", "logbook entry stored on profile")
	check(h.profile().VoyageLogbook[1].Objectives[1].State == "Completed", "objective results stored")
	check(player:GetAttribute("VoyageLogbookCount") == 1, "logbook count mirrored")
	check(h.remotes.VoyageLogbookState:Last() ~= nil, "logbook state remote emitted")

	check(service:RecordObjective(player, "voyage-1", { Id = "StormCrossing", State = "Completed" }) == true, "RecordObjective stores result")
	check(#h.profile().VoyageLogbook[1].Objectives == 2, "objective appended to voyage entry")
	check(service:RecordNotableEvent(player, "voyage-1", { Type = "SurveyCompleted", Detail = "LanternReef_Survey_01:SurveyMarker", At = 1234 }) == true, "RecordNotableEvent stores event")
	check(#h.profile().VoyageLogbook[1].NotableEvents == 1, "notable event appended")

	local crewMate = {
		UserId = 9002,
		Name = "Mate",
		Parent = fakePlayers,
		Attributes = {},
	}
	function crewMate:SetAttribute(key, value)
		self.Attributes[key] = value
	end
	function crewMate:GetAttribute(key)
		return self.Attributes[key]
	end
	h.profiles[crewMate] = ProfileSchema.Reconcile({})
	h.adapter:Load(crewMate)
	table.insert(connectedPlayers, crewMate)
	service.Ctx.ServiceUtil = {
		getCrewPlayersInSession = function(sessionId)
			if sessionId == "voyage-crew" or sessionId == "voyage-settle" then
				return { player, crewMate }
			end
			return {}
		end,
	}
	local count = service:RecordVoyageForSession("voyage-crew", { Outcome = "Returned", CargoBanked = 40, Crew = { "Tester", "Mate" } })
	check(count == 2, "RecordVoyageForSession records for full crew")
	check(#h.profile().VoyageLogbook == 2 and #h.profiles[crewMate].VoyageLogbook == 1, "both crew profiles updated")
	local debriefCount = service:RecordDebrief("voyage-settle", {
		Outcome = "Returned",
		MarksEarned = 90,
		MonsterOutcome = "Defeated",
		NewDiscoveries = { Places = { "LanternHouse" }, Fish = { "Koi" } },
		CargoSummary = { Marks = 90 },
		ServerTime = 5000,
	}, { SessionId = "voyage-settle", DurationSeconds = 420, Objectives = { { Id = "ReefSurvey", State = "Completed" } }, ShipDamage = { HullLost = 10, Leaks = 1 }, Crew = { "Tester" } })
	check(debriefCount == 2, "RecordDebrief records for crew players")
	local debriefEntry = VoyageLogbook.Find(h.profile().VoyageLogbook, "voyage-settle")
	check(debriefEntry ~= nil and debriefEntry.CargoBanked == 90 and debriefEntry.MonsterOutcome == "Defeated", "debrief summary mapped")
	check(debriefEntry.DurationSeconds == 420 and debriefEntry.Objectives[1].Id == "ReefSurvey", "debrief extras applied")

	for i = 1, 35 do
		service:RecordVoyage(player, { SessionId = "bulk-" .. tostring(i), Outcome = "Returned", CargoBanked = i })
	end
	check(#h.profile().VoyageLogbook == VoyageLogbook.MaxEntries, "service keeps logbook bounded")
	check(VoyageLogbook.Find(h.profile().VoyageLogbook, "bulk-35") ~= nil and VoyageLogbook.Find(h.profile().VoyageLogbook, "bulk-1") == nil, "service trims oldest entries")
	check(service:RecordVoyage(player, { SessionId = "" }) == false, "invalid summary rejected")
	check(service:RecordVoyage({ Parent = {} }, { SessionId = "x" }) == false, "invalid player rejected")
end

-- 7. CosmeticController read-only presentation --------------------------------
do
	local function makeTemplate(name)
		local template = { Name = name, Attributes = {}, Destroyed = false, Cloned = 0 }
		function template:Clone()
			self.Cloned += 1
			local copy = { Name = name, Attributes = {}, Destroyed = false, Parent = nil, IsClone = true }
			function copy:SetAttribute(k, v)
				self.Attributes[k] = v
			end
			function copy:Destroy()
				self.Destroyed = true
				local parent = rawget(self, "Parent")
				if type(parent) == "table" and type(parent.Children) == "table" then
					for i, child in ipairs(parent.Children) do
						if child == self then
							table.remove(parent.Children, i)
							break
						end
					end
				end
				rawset(self, "Parent", nil)
			end
			setmetatable(copy, {
				__newindex = function(target, key, value)
					rawset(target, key, value)
					if key == "Parent" and type(value) == "table" and type(value.Children) == "table" then
						table.insert(value.Children, target)
					end
				end,
			})
			return copy
		end
		return template
	end
	local function makeSurface(name, attrs)
		local surface = { Name = name, Attributes = attrs or {}, Children = {} }
		function surface:GetAttribute(key)
			return self.Attributes[key]
		end
		function surface:SetAttribute(key, value)
			self.Attributes[key] = value
		end
		function surface:GetChildren()
			return self.Children
		end
		return surface
	end
	local ship = { Name = "Ship", Children = {} }
	local sailSurface = makeSurface("Sail", { CosmeticSlot = "SailTrim" })
	local stripeSurface = makeSurface("Hull", { CosmeticSlot = "HullStripe" })
	local titleSurface = { Name = "CaptainTitle", ClassName = "TextLabel", Text = "Captain", Children = {}, Attributes = {} }
	function titleSurface:IsA(className)
		return className == "TextLabel"
	end
	function titleSurface:GetChildren()
		return self.Children
	end
	function titleSurface:GetAttribute(key)
		return self.Attributes[key]
	end
	table.insert(ship.Children, sailSurface)
	table.insert(ship.Children, stripeSurface)
	table.insert(ship.Children, titleSurface)

	local state = {
		EquippedCosmetics = {
			SailTrim = "SailTrim_Stormwoven",
			HullStripe = "HullStripe_CopperWake",
			CaptainTitle = "CaptainTitle_OldSalt",
		},
	}
	local expectedState = {
		EquippedCosmetics = {
			SailTrim = "SailTrim_Stormwoven",
			HullStripe = "HullStripe_CopperWake",
			CaptainTitle = "CaptainTitle_OldSalt",
		},
	}

	-- No templates/real assets: no fake art, ship untouched.
	local controller = CosmeticController.new({ ShipModel = ship, ResolveTemplate = function()
		return nil
	end })
	local report = controller:ApplyState(state)
	check(report.Modified == true, "title text applies even when template assets are missing")
	check(report.Missing.SailTrim == "SailTrim_Stormwoven" and report.Missing.HullStripe == "HullStripe_CopperWake", "missing templates reported")
	check(report.Applied.SailTrim == nil and report.Applied.HullStripe == nil, "nothing falsely reported applied for template slots")
	check(#sailSurface.Children == 0, "no placeholder art attached without template")
	check(titleSurface.Text == "Old Salt", "captain title text applied from catalog display name")
	check(report.Applied.CaptainTitle == "CaptainTitle_OldSalt", "title text reported applied")
	check(deepEqual(state, expectedState), "ApplyState never mutates the state table")

	controller:Reset()
	check(titleSurface.Text == "Captain", "Reset restores original title text")

	-- Real templates exist: cloned onto matching surfaces, then restored.
	local sailTemplate = makeTemplate("StormwovenSail")
	local stripeTemplate = makeTemplate("CopperStripe")
	local realController = CosmeticController.new({
		ShipModel = ship,
		ResolveTemplate = function(cosmetic)
			if cosmetic.Id == "SailTrim_Stormwoven" then
				return sailTemplate
			elseif cosmetic.Id == "HullStripe_CopperWake" then
				return stripeTemplate
			end
			return nil
		end,
	})
	local realReport = realController:ApplyState(state)
	check(realReport.Modified == true and realReport.Applied.SailTrim == "SailTrim_Stormwoven", "template cosmetic applied when asset exists")
	check(#sailSurface.Children == 1 and sailSurface.Children[1].IsClone == true, "real template cloned onto surface")
	check(sailSurface.Children[1].Attributes.CosmeticId == "SailTrim_Stormwoven", "applied clone tagged with catalogue id")
	check(sailSurface.Children[1].Attributes.CosmeticSlot == "SailTrim", "applied clone tagged with slot")
	check(#stripeSurface.Children == 1 and stripeTemplate.Cloned == 1, "second slot template cloned")
	check(titleSurface.Text == "Old Salt", "text slot still applies alongside templates")
	check(deepEqual(state.EquippedCosmetics, {
		SailTrim = "SailTrim_Stormwoven",
		HullStripe = "HullStripe_CopperWake",
		CaptainTitle = "CaptainTitle_OldSalt",
	}), "controller never mutates state payload")
	local applied = realController:GetApplied()
	check(applied.SailTrim == "SailTrim_Stormwoven" and applied.HullStripe == "HullStripe_CopperWake" and applied.CaptainTitle == "CaptainTitle_OldSalt", "GetApplied reports applied slots")

	-- Switching cosmetics resets old clone before applying new.
	local switched = realController:ApplyState({ EquippedCosmetics = { SailTrim = "SailTrim_WeatheredCanvas" } })
	check(switched.Applied.SailTrim == nil and switched.Missing.SailTrim == "SailTrim_WeatheredCanvas", "missing replacement reported")
	check(#sailSurface.Children == 0, "old clone removed when slot changes")
	check(#stripeSurface.Children == 0 and titleSurface.Text == "Captain", "removed slots restored")
	realController:Reset()
	check(#sailSurface.Children == 0, "Reset leaves no attachments")

	-- Read-only ApplyProfile: normalizes and ignores dirty entries without writing.
	local dirtyProfile = {
		EquippedCosmetics = {
			SailTrim = "HullStripe_CopperWake",
			HullStripe = "HullStripe_CopperWake",
			Bogus = "SailTrim_Stormwoven",
		},
	}
	local before = deepEqual(dirtyProfile, {
		EquippedCosmetics = {
			SailTrim = "HullStripe_CopperWake",
			HullStripe = "HullStripe_CopperWake",
			Bogus = "SailTrim_Stormwoven",
		},
	})
	local profileReport = realController:ApplyProfile(dirtyProfile)
	check(profileReport.Equipped.SailTrim == nil and profileReport.Equipped.Bogus == nil, "dirty profile equipped entries normalized")
	check(profileReport.Equipped.HullStripe == "HullStripe_CopperWake", "valid equipped entry applied")
	check(before and deepEqual(dirtyProfile, {
		EquippedCosmetics = {
			SailTrim = "HullStripe_CopperWake",
			HullStripe = "HullStripe_CopperWake",
			Bogus = "SailTrim_Stormwoven",
		},
	}), "ApplyProfile never writes the profile table")
end

print(string.format("test_progression_services: %d passed, %d failed", passed, failed))
if failed > 0 then
	error(string.format("%d progression service checks failed", failed))
end
