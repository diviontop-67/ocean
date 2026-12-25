-- Pure Lune checks for the TEMPEST TIDE fishing core:
-- FishingConfig, FishCatalog, FishingMath, FishingInventory.
-- Run: lune run tests/test_fishing_system.luau

local FishingConfig = require("../src/fishing/FishingConfig")
local FishCatalog = require("../src/fishing/FishCatalog")
local FishingMath = require("../src/fishing/FishingMath")
local FishingInventory = require("../src/fishing/FishingInventory")

local passed = 0
local function check(cond, label)
	if not cond then
		error("FAIL: " .. label, 2)
	end
	passed += 1
end

local function approx(a, b, tol, label)
	if type(a) ~= "number" or a ~= a or math.abs(a - b) > tol then
		error(string.format("%s: expected %.6f, got %s", label, b, tostring(a)), 2)
	end
	passed += 1
end

local function finite(n)
	return type(n) == "number" and n == n and n ~= math.huge and n ~= -math.huge
end

-- Shared NaN sentinel used across all test blocks (0/0 produces NaN).
local nanSteer = 0 / 0

local function seededRng(seed)
	local state = seed % 4294967296
	return function()
		state = (state * 1664525 + 1013904223) % 4294967296
		return state / 4294967296
	end
end

local function makeCatch(id, species, weight, caughtAt)
	return {
		CatchId = id,
		Species = species,
		Weight = weight,
		CaughtAt = caughtAt or 100,
		Quality = "Good",
		Rod = "Basic",
		Bait = "Worm",
	}
end

-- 1. Config ---------------------------------------------------------------------
do
check(FishingConfig.Version == 1, "Config.Version == 1")
check(FishingConfig.DataStoreName == "TempestTideFishing_v1", "DataStore name")
check(FishingConfig.Limits.MaxInventoryItems == 60, "max inventory 60")
check(FishingConfig.Limits.MaxCastDistance == 95, "basic cast max 95")
check(FishingConfig.Limits.MaxCastOriginDistance == 14, "cast origin <= 14")
check(FishingConfig.Limits.BasicCastMaxShipSpeed == 8, "basic ship speed 8")
check(FishingConfig.Limits.CastCooldown == 2.5, "cast cooldown 2.5")
check(FishingConfig.Limits.HookWindow == 0.85, "hook window 0.85")
check(FishingConfig.Limits.HookGrace <= 0.15, "hook grace <= 0.15")
check(FishingConfig.Limits.MaxActionRequestsPerSecond == 12, "action rate 12/s")
check(FishingConfig.Limits.FightTickRate == 10, "fight tick 10Hz")

for _, rodKey in ipairs({ "Basic", "Reinforced", "Stormbound" }) do
	local rod = FishingConfig.Rods[rodKey]
	check(rod ~= nil, "rod exists: " .. rodKey)
	check(rod.MaxCast > 0 and rod.MaxTension > 0, "rod positive: " .. rodKey)
	check(rod.ReelTensionRate > 0 and rod.EaseRecoveryRate > 0, "rod tension rates: " .. rodKey)
	check(rod.ProgressRate > 0 and rod.ControlResponse > 0, "rod progress/control: " .. rodKey)
end
check(FishingConfig.Rods.Basic.MaxCast == FishingConfig.Limits.MaxCastDistance, "basic rod max cast matches limit")
check(FishingConfig.Rods.Reinforced.MaxTension > FishingConfig.Rods.Basic.MaxTension, "reinforced stronger")
check(FishingConfig.Rods.Stormbound.MaxTension > FishingConfig.Rods.Reinforced.MaxTension, "stormbound stronger")
for _, baitKey in ipairs({ "Worm", "Herring", "Squid" }) do
	check(FishingConfig.Baits[baitKey] ~= nil, "bait exists: " .. baitKey)
	check(type(FishingConfig.Baits[baitKey].DisplayName) == "string", "bait display name")
end
check(FishingConfig.ActionWhitelist.Reel == true and FishingConfig.ActionWhitelist.Ease == true and FishingConfig.ActionWhitelist.Idle == true, "action whitelist")
check(FishingConfig.ActionWhitelist.Spear == nil and FishingConfig.ActionWhitelist.reel == nil, "action whitelist strict")
check(FishingConfig.States.Idle == "Idle" and FishingConfig.States.BiteWindow == "BiteWindow" and FishingConfig.States.LineSnapped == "LineSnapped", "states")
check(FishingConfig.States.Fighting == "Fighting" and FishingConfig.States.Escaped == "Escaped" and FishingConfig.States.Caught == "Caught", "states terminal")
check(FishingConfig.Remotes.CastRequest == "FishingCastRequest", "remote CastRequest")
check(FishingConfig.Remotes.HookRequest == "FishingHookRequest", "remote HookRequest")
check(FishingConfig.Remotes.Action == "FishingAction", "remote Action")
check(FishingConfig.Remotes.State == "FishingState", "remote State")
check(FishingConfig.Remotes.FightUpdate == "FishingFightUpdate", "remote FightUpdate")
check(FishingConfig.Remotes.CatchResult == "FishingCatchResult", "remote CatchResult")
check(FishingConfig.Remotes.Cancel == "FishingCancel", "remote Cancel")
check(FishingConfig.REMOTES == FishingConfig.Remotes, "REMOTES alias")
check(FishingConfig.RemotesRoot.Root == "TempestTide" and FishingConfig.RemotesRoot.Folder == "Remotes", "remote folder")
check(FishingConfig.isValidZone("ShallowKelp") and FishingConfig.isValidZone("DeepWreck") and not FishingConfig.isValidZone("Cave"), "zones")
check(FishingConfig.CaveFishingAllowed == false, "cave fishing disabled")

end

-- 2. FishCatalog ----------------------------------------------------------------
do
local speciesKeys = { "Herring", "Cod", "Ling", "Mackerel", "Anglerfish", "ReefFish", "LongBass", "LargemouthBass", "Koi" }
local manifestKeys = {
	Herring = "Fish_Herring_A",
	Cod = "Fish_Cod_A",
	Ling = "Fish_Ling_A",
	Mackerel = "Fish_Mackerel_A",
	Anglerfish = "Fish_Anglerfish_A",
	ReefFish = "Fish_ReefFish_A",
	LongBass = "Fish_LongBass_A",
	LargemouthBass = "Fish_LargemouthBass_A",
	Koi = "Fish_Koi_A",
}
local rarities = {
	Herring = "Common",
	Mackerel = "Common",
	Cod = "Uncommon",
	Ling = "Rare",
	Anglerfish = "Epic",
	ReefFish = "Common",
	LongBass = "Uncommon",
	LargemouthBass = "Uncommon",
	Koi = "Rare",
}
for _, key in ipairs(speciesKeys) do
	local species = FishCatalog.Get(key)
	check(species ~= nil, "species exists: " .. key)
	check(species.Key == key, "species key: " .. key)
	check(type(species.DisplayName) == "string" and #species.DisplayName > 0, "display name: " .. key)
	check(species.Rarity == rarities[key], "rarity: " .. key)
	check(type(species.Habitat) == "table" and #species.Habitat > 0, "habitat: " .. key)
	check(type(species.Tags) == "table" and #species.Tags > 0, "tags: " .. key)
	check(finite(species.WeightMin) and finite(species.WeightMax) and species.WeightMin > 0 and species.WeightMax > species.WeightMin, "weights: " .. key)
	check(finite(species.BiteMin) and finite(species.BiteMax) and species.BiteMax > species.BiteMin and species.BiteMin > 0, "bite window: " .. key)
	check(finite(species.Pull) and species.Pull > 0, "pull: " .. key)
	check(finite(species.Stamina) and species.Stamina > 0, "stamina: " .. key)
	check(finite(species.EscapeSeconds) and species.EscapeSeconds > 0, "escape seconds: " .. key)
	check(species.ModelKey == manifestKeys[key], "model key: " .. key)
	for _, zoneKey in ipairs(species.Habitat) do
		check(FishingConfig.isValidZone(zoneKey), "habitat zone valid: " .. key .. " " .. zoneKey)
	end
end
check(#FishCatalog.GetAll() == 9, "catalog has 9 species")
check(#FishCatalog.GetKeys() == 9, "catalog key list matches species count")
check(FishCatalog.Get("Shark") == nil and FishCatalog.Get(nil) == nil and FishCatalog.Get(42) == nil, "unknown species nil")

check(FishCatalog.zoneForDepth(0) == "ShallowKelp", "zone depth 0")
check(FishCatalog.zoneForDepth(29.9) == "ShallowKelp", "zone depth 29.9")
check(FishCatalog.zoneForDepth(30) == "RockyReef", "zone depth 30")
check(FishCatalog.zoneForDepth(59.9) == "RockyReef", "zone depth 59.9")
check(FishCatalog.zoneForDepth(60) == "DeepWreck", "zone depth 60")
check(FishCatalog.zoneForDepth(139) == "DeepWreck", "zone depth 139")
check(FishCatalog.zoneForDepth(140) == nil, "zone depth 140 out of range")
check(FishCatalog.zoneForDepth(-1) == nil, "zone depth -1 invalid")
check(FishCatalog.zoneForDepth(0 / 0) == nil, "zone depth NaN invalid")

local herring = FishCatalog.Get("Herring")
local angler = FishCatalog.Get("Anglerfish")
local cod = FishCatalog.Get("Cod")

-- weight roll determinism + range
local w1 = FishCatalog.rollWeight(herring, function() return 0.5 end)
local w2 = FishCatalog.rollWeight("Herring", function() return 0.5 end)
check(w1 == w2, "rollWeight deterministic")
approx(w1, (0.2 + 0.8) / 2, 0.011, "rollWeight midpoint")
check(FishCatalog.rollWeight("Herring", function() return 0 end) == 0.2, "rollWeight min")
approx(FishCatalog.rollWeight("Herring", function() return 0.9999 end), 0.8, 0.011, "rollWeight max")
check(FishCatalog.rollWeight("Nope", function() return 0.5 end) == nil, "rollWeight unknown nil")
local bite1 = FishCatalog.rollBiteDelay("Cod", function() return 0.25 end)
approx(bite1, 3.0 + 0.25 * 3.5, 1e-9, "bite delay deterministic")
check(FishCatalog.rollBiteDelay("Nope", function() return 0 end) == nil, "bite delay unknown nil")

-- eligibility: shallow water never yields deep species, regardless of bait
local allowedShallow = { Herring = true, Mackerel = true, ReefFish = true, LongBass = true, LargemouthBass = true }
local rngShallow = seededRng(7)
for i = 1, 80 do
	local species = FishCatalog.selectEligibleSpecies("ShallowKelp", 15, "Squid", rngShallow)
	check(species ~= nil and allowedShallow[species.Key] == true, "shallow species only " .. tostring(species and species.Key))
end
-- Koi is a rare sheltered-shallows catch only in the top few studs.
local allowedKoiBand = { Herring = true, Mackerel = true, ReefFish = true, LongBass = true, LargemouthBass = true, Koi = true }
local rngKoi = seededRng(11)
local sawKoi = false
for i = 1, 120 do
	local species = FishCatalog.selectEligibleSpecies("ShallowKelp", 5, "Worm", rngKoi)
	check(species ~= nil and allowedKoiBand[species.Key] == true, "shallow top-band species only " .. tostring(species and species.Key))
	if species ~= nil and species.Key == "Koi" then
		sawKoi = true
	end
end
check(sawKoi, "Koi is catchable in sheltered shallow water")
check(FishCatalog.speciesWeight("Koi", "ShallowKelp", 12, "Worm") == 0, "Koi not eligible below shallow band")
check(FishCatalog.speciesWeight("LargemouthBass", "RockyReef", 35, "Worm") == 0, "Largemouth Bass sheltered shallow only")
local wReef = FishCatalog.speciesWeight("ReefFish", "ShallowKelp", 15, "Worm")
local wLongBass = FishCatalog.speciesWeight("LongBass", "ShallowKelp", 15, "Worm")
local wLargemouth = FishCatalog.speciesWeight("LargemouthBass", "ShallowKelp", 15, "Worm")
check(wReef > 0 and wLongBass > 0 and wLargemouth > 0, "new shallow species eligible")
check(FishCatalog.speciesWeight("LongBass", "ShallowKelp", 15, "Herring") > FishCatalog.speciesWeight("LongBass", "ShallowKelp", 15, "Squid"), "Long Bass prefers small fish bait")
check(FishCatalog.speciesWeight("LargemouthBass", "ShallowKelp", 10, "Worm") > FishCatalog.speciesWeight("LargemouthBass", "ShallowKelp", 10, "Squid"), "Largemouth Bass prefers worm")
check(FishCatalog.rollWeight("LongBass", function() return 0.5 end) == 2.65, "Long Bass weight roll deterministic")
check(FishCatalog.rollWeight("Koi", function() return 0.9999 end) <= 3.5, "Koi weight within range")
-- deep wreck 90m: Cod's DepthMax (78) makes Ling/Anglerfish the only eligible
local zeroRng = function() return 0 end
local firstDeep = FishCatalog.selectEligibleSpecies("DeepWreck", 90, "Squid", zeroRng)
check(firstDeep ~= nil and firstDeep.Key == "Ling", "roll 0 picks first eligible deep species (Ling)")
local lastDeep = FishCatalog.selectEligibleSpecies("DeepWreck", 90, "Squid", function() return 0.9999999 end)
check(lastDeep ~= nil and lastDeep.Key == "Anglerfish", "roll near 1 picks last eligible deep species")
local rngDeep = seededRng(99)
for i = 1, 80 do
	local species = FishCatalog.selectEligibleSpecies("DeepWreck", 90, "Worm", rngDeep)
	check(species ~= nil and (species.Key == "Ling" or species.Key == "Anglerfish"), "deep species only")
end
-- invalid inputs
check(FishCatalog.selectEligibleSpecies("Cave", 10, "Worm", zeroRng) == nil, "invalid zone nil")
check(FishCatalog.selectEligibleSpecies("ShallowKelp", 200, "Worm", zeroRng) == nil, "depth outside zone nil")
check(FishCatalog.selectEligibleSpecies("ShallowKelp", -5, "Worm", zeroRng) == nil, "negative depth nil")
check(FishCatalog.selectEligibleSpecies("ShallowKelp", 0 / 0, "Worm", zeroRng) == nil, "NaN depth nil")
check(FishCatalog.selectEligibleSpecies("ShallowKelp", math.huge, "Worm", zeroRng) == nil, "inf depth nil")
check(FishCatalog.selectEligibleSpecies("ShallowKelp", 15, "Worm", nil) == nil, "missing rng nil")
check(FishCatalog.selectEligibleSpecies(nil, 15, "Worm", zeroRng) == nil, "nil zone nil")
-- rng object with :Next() also accepted
local rngObject = { Next = function() return 0.5 end }
check(FishCatalog.selectEligibleSpecies("ShallowKelp", 15, "Herring", rngObject) ~= nil, "rng object accepted")

-- bait tag modifiers
local wAnglerSquid = FishCatalog.speciesWeight(angler, "DeepWreck", 90, "Squid")
local wAnglerWorm = FishCatalog.speciesWeight(angler, "DeepWreck", 90, "Worm")
local wAnglerHerring = FishCatalog.speciesWeight(angler, "DeepWreck", 90, "Herring")
check(wAnglerSquid > wAnglerWorm and wAnglerWorm > wAnglerHerring, "anglerfish prefers squid > worm > herring bait")
local wCodReef = FishCatalog.speciesWeight(cod, "RockyReef", 45, "Worm")
local wCodDeep = FishCatalog.speciesWeight(cod, "DeepWreck", 20, "Worm")
check(wCodDeep == 0, "cod above depth range ineligible")
check(wCodReef > 0, "cod eligible on rocky reef")
check(FishCatalog.speciesWeight(angler, "ShallowKelp", 15, "Squid") == 0, "anglerfish not eligible shallow")
check(FishCatalog.speciesWeight(angler, "DeepWreck", 20, "Squid") == 0, "anglerfish not eligible above depth")
-- weather / time optional modifiers
local baseAngler = FishCatalog.speciesWeight(angler, "DeepWreck", 90, "Squid", nil)
local nightAngler = FishCatalog.speciesWeight(angler, "DeepWreck", 90, "Squid", { TimeOfDay = "Night" })
local dayAngler = FishCatalog.speciesWeight(angler, "DeepWreck", 90, "Squid", { TimeOfDay = "Day" })
local stormAngler = FishCatalog.speciesWeight(angler, "DeepWreck", 90, "Squid", { Weather = "Storm", TimeOfDay = "Night" })
check(nightAngler > dayAngler, "night boosts anglerfish")
check(stormAngler > nightAngler, "storm + night stacks")
check(baseAngler == dayAngler, "day has no modifier")
local shoalAngler = FishCatalog.speciesWeight(angler, "DeepWreck", 90, "Squid", { FishShoal = true })
local shoalHerring = FishCatalog.speciesWeight(FishCatalog.Get("Herring"), "ShallowKelp", 15, "Worm", { FishShoal = true })
local baseHerring = FishCatalog.speciesWeight(FishCatalog.Get("Herring"), "ShallowKelp", 15, "Worm", nil)
check(shoalAngler > baseAngler, "fish shoal boosts rare deep species")
check(shoalHerring < baseHerring, "fish shoal shifts mix away from common baitfish")
local speciesWithOpts = FishCatalog.selectEligibleSpecies("DeepWreck", 90, "Squid", zeroRng, { Weather = "Storm", TimeOfDay = "Night" })
check(speciesWithOpts ~= nil and speciesWithOpts.Key == "Ling", "opts accepted by selector")
-- Lantern Reef region bonus is applied server-side through opts only.
local reefCfg = require("../src/gameplay_shared/LanternReefConfig")
check(reefCfg.IsInReef(reefCfg.CenterX, reefCfg.CenterZ, 0), "reef center inside region")
check(not reefCfg.IsInReef(reefCfg.CenterX + 50, reefCfg.CenterZ, 0), "reef exterior outside region")
check(reefCfg.SpeciesMultiplier("Koi") > 1 and reefCfg.SpeciesMultiplier("Cod") == 1, "reef bonus table favors reef species")
local baseReef = FishCatalog.speciesWeight("ReefFish", "ShallowKelp", 6, "Worm", nil)
local boostedReef = FishCatalog.speciesWeight("ReefFish", "ShallowKelp", 6, "Worm", { LanternReef = true, ReefSpeciesBonus = reefCfg.FishingBonus })
local boostedKoi = FishCatalog.speciesWeight("Koi", "ShallowKelp", 6, "Worm", { LanternReef = true, ReefSpeciesBonus = reefCfg.FishingBonus })
local baseKoi = FishCatalog.speciesWeight("Koi", "ShallowKelp", 6, "Worm", nil)
check(boostedReef > baseReef and boostedKoi > baseKoi, "Lantern Reef opts boost reef species")
check(FishCatalog.speciesWeight("ReefFish", "ShallowKelp", 6, "Worm", { LanternReef = true, ReefSpeciesBonus = { ReefFish = 0 / 0 } }) == baseReef, "invalid reef bonus safely ignored")
local reefRoll = FishCatalog.selectEligibleSpecies("ShallowKelp", 6, "Worm", seededRng(31), { LanternReef = true, ReefSpeciesBonus = reefCfg.FishingBonus })
check(reefRoll ~= nil and allowedKoiBand[reefRoll.Key] == true, "reef selector returns eligible species")
-- same seeded rng -> same species sequence
local seqA = {}
local seqB = {}
local rngA = seededRng(1234)
local rngB = seededRng(1234)
for i = 1, 20 do
	seqA[i] = FishCatalog.selectEligibleSpecies("RockyReef", 45, "Herring", rngA).Key
	seqB[i] = FishCatalog.selectEligibleSpecies("RockyReef", 45, "Herring", rngB).Key
end
local same = true
for i = 1, 20 do
	if seqA[i] ~= seqB[i] then
		same = false
	end
end
check(same, "selectEligibleSpecies deterministic for identical seed")
-- selector has no client-species parameter: passing one instead of rng is ignored
check(FishCatalog.selectEligibleSpecies("ShallowKelp", 15, "Worm", { Species = "Anglerfish" }) == nil, "client species object cannot be used as rng")
check(FishCatalog.selectEligibleSpecies("ShallowKelp", 15, "Worm", "Anglerfish") == nil, "client species string cannot be used as rng")

end

-- 3. FishingMath validation -----------------------------------------------------
do
check(FishingMath.isFinite(1) and not FishingMath.isFinite(0 / 0) and not FishingMath.isFinite(math.huge) and not FishingMath.isFinite(-math.huge) and not FishingMath.isFinite("1") and not FishingMath.isFinite(nil), "isFinite")

-- validateSteer
local s1, ok1 = FishingMath.validateSteer(0.4)
check(ok1 and s1 == 0.4, "steer 0.4 valid")
local s2, ok2 = FishingMath.validateSteer(-3)
check(ok2 and s2 == -1, "steer clamped low")
local s3, ok3 = FishingMath.validateSteer(3)
check(ok3 and s3 == 1, "steer clamped high")
local s4, ok4 = FishingMath.validateSteer(nanSteer)
check(not ok4 and s4 == 0, "NaN steer rejected -> 0")
local s5, ok5 = FishingMath.validateSteer(math.huge)
check(not ok5 and s5 == 0, "+inf steer rejected -> 0")
local s6, ok6 = FishingMath.validateSteer(-math.huge)
check(not ok6 and s6 == 0, "-inf steer rejected -> 0")
local s7, ok7 = FishingMath.validateSteer(nil)
check(not ok7 and s7 == 0, "nil steer rejected -> 0")
local s8, ok8 = FishingMath.validateSteer("0.5")
check(not ok8 and s8 == 0, "string steer rejected -> 0")

-- validateActionPayload
local sessionId = "sess_ABC12345"
check(FishingMath.isValidSessionId(sessionId), "valid session id")
check(not FishingMath.isValidSessionId(nil), "nil session id")
check(not FishingMath.isValidSessionId(12345678), "numeric session id")
check(not FishingMath.isValidSessionId("short"), "short session id")
check(not FishingMath.isValidSessionId("bad session!"), "illegal session id chars")
check(not FishingMath.isValidSessionId(string.rep("a", 65)), "overlong session id")
check(FishingMath.isValidSessionId(string.rep("a", 64)), "max length session id")

local okP, p = FishingMath.validateActionPayload({ SessionId = sessionId, Action = "Reel", Steer = 0.25 })
check(okP and type(p) == "table", "valid payload accepted")
check(p.SessionId == sessionId and p.Action == "Reel" and p.Steer == 0.25, "payload sanitized fields")
okP, p = FishingMath.validateActionPayload({ SessionId = sessionId, Action = "Ease" })
check(okP and p.Steer == 0, "missing steer defaults 0")
okP, p = FishingMath.validateActionPayload({ SessionId = sessionId, Action = "Idle", Steer = -9 })
check(okP and p.Steer == -1, "steer clamped in payload")
okP, p = FishingMath.validateActionPayload({ SessionId = sessionId, Action = "Reel", Steer = nanSteer })
check(not okP and p == "invalid_steer", "NaN steer payload rejected")
okP, p = FishingMath.validateActionPayload({ SessionId = sessionId, Action = "Reel", Steer = math.huge })
check(not okP and p == "invalid_steer", "inf steer payload rejected")
okP, p = FishingMath.validateActionPayload({ SessionId = sessionId, Action = "Reel", Steer = -math.huge })
check(not okP and p == "invalid_steer", "-inf steer payload rejected")

-- malformed payloads
okP, p = FishingMath.validateActionPayload(nil)
check(not okP, "nil payload rejected")
okP, p = FishingMath.validateActionPayload("Reel")
check(not okP, "string payload rejected")
okP, p = FishingMath.validateActionPayload(42)
check(not okP, "number payload rejected")
okP, p = FishingMath.validateActionPayload(true)
check(not okP, "boolean payload rejected")
okP, p = FishingMath.validateActionPayload({ Action = "Reel" })
check(not okP and p == "invalid_session_id", "missing session id rejected")
okP, p = FishingMath.validateActionPayload({ SessionId = "bad id!", Action = "Reel" })
check(not okP and p == "invalid_session_id", "bad session id rejected")
okP, p = FishingMath.validateActionPayload({ SessionId = "sess_OTHER999", Action = "Reel" }, sessionId)
check(not okP and p == "session_mismatch", "session mismatch rejected")
okP, p = FishingMath.validateActionPayload({ SessionId = sessionId, Action = "Reel" }, sessionId)
check(okP, "matching session accepted")
okP, p = FishingMath.validateActionPayload({ SessionId = sessionId })
check(not okP and p == "invalid_action", "missing action rejected")
for _, badAction in ipairs({ "Spear", "reel", "REEL", "Cast", "", nil, 5, true }) do
	okP, p = FishingMath.validateActionPayload({ SessionId = sessionId, Action = badAction })
	check(not okP and p == "invalid_action", "invalid action rejected: " .. tostring(badAction))
end
for _, forbidden in ipairs({ "Species", "Weight", "Progress", "Caught", "Reward", "Fish", "Tension" }) do
	local payload = { SessionId = sessionId, Action = "Reel", Steer = 0 }
	payload[forbidden] = "Anglerfish"
	okP, p = FishingMath.validateActionPayload(payload)
	check(not okP and p == "unexpected_field:" .. forbidden, "forbidden field rejected: " .. forbidden)
end

-- validateHookTiming
local biteAt = 1000.0
local hOk, hReason = FishingMath.validateHookTiming(1000.85, biteAt)
check(hOk and hReason == "ok", "hook at end of 0.85 window accepted")
hOk, hReason = FishingMath.validateHookTiming(biteAt, biteAt)
check(hOk and hReason == "ok", "hook at biteAt accepted")
hOk, hReason = FishingMath.validateHookTiming(biteAt + 0.4, biteAt)
check(hOk and hReason == "ok", "hook mid window accepted")
hOk, hReason = FishingMath.validateHookTiming(biteAt + 0.999, biteAt)
check(hOk and hReason == "ok", "hook inside grace accepted")
hOk, hReason = FishingMath.validateHookTiming(biteAt + 0.9999, biteAt)
check(hOk and hReason == "ok", "hook just inside window+grace accepted")
hOk, hReason = FishingMath.validateHookTiming(biteAt + 1.001, biteAt)
check(not hOk and hReason == "late", "hook past grace late")
hOk, hReason = FishingMath.validateHookTiming(biteAt - 0.01, biteAt)
check(not hOk and hReason == "early", "hook early rejected")
hOk, hReason = FishingMath.validateHookTiming(biteAt - 1, biteAt)
check(not hOk and hReason == "early", "hook very early rejected")
-- grace can never exceed 0.15 even when caller passes a larger value
hOk, hReason = FishingMath.validateHookTiming(biteAt + 0.9999, biteAt, 0.85, 5)
check(hOk, "over-large grace capped at 0.15 (inside boundary ok)")
hOk, hReason = FishingMath.validateHookTiming(biteAt + 1.1, biteAt, 0.85, 5)
check(not hOk and hReason == "late", "over-large grace capped at 0.15 (1.1 late)")
hOk, hReason = FishingMath.validateHookTiming(nanSteer, biteAt)
check(not hOk and hReason == "invalid", "NaN hook time invalid")
hOk, hReason = FishingMath.validateHookTiming(1001, nanSteer)
check(not hOk and hReason == "invalid", "NaN biteAt invalid")
hOk, hReason = FishingMath.validateHookTiming(math.huge, biteAt)
check(not hOk and hReason == "invalid", "inf hook time invalid")

end

-- 4. Fight spec / state ---------------------------------------------------------
do
local spec = FishingMath.buildFishSpec("Herring", 0.5, "Basic", function() return 0.5 end)
check(spec ~= nil, "buildFishSpec valid")
check(spec.SpeciesKey == "Herring" and spec.RodKey == "Basic", "spec identity")
check(spec.Weight == 0.5 and spec.MaxTension == 100, "spec weight/max tension")
check(finite(spec.Pull) and spec.Pull > 0, "spec pull finite positive")
check(FishingMath.buildFishSpec("Shark", 1, "Basic") == nil, "unknown species spec nil")
check(FishingMath.buildFishSpec("Herring", 0.5, "Wooden") == nil, "unknown rod spec nil")
check(FishingMath.buildFishSpec("Herring", nanSteer, "Basic") == nil, "NaN weight spec nil")
check(FishingMath.buildFishSpec("Herring", math.huge, "Basic") == nil, "inf weight spec nil")
local clampedSpec = FishingMath.buildFishSpec("Herring", 999, "Basic")
check(clampedSpec.Weight == 0.8, "forged heavy weight clamped to species max")
check(FishingMath.buildFishSpec("Herring", 0.5, "Stormbound", nil) ~= nil, "spec without rng deterministic fallback")
local specA = FishingMath.buildFishSpec("Ling", 8, "Reinforced", function() return 0.42 end)
local specB = FishingMath.buildFishSpec("Ling", 8, "Reinforced", function() return 0.42 end)
check(specA.RngState == specB.RngState and specA.InitialNextSurge == specB.InitialNextSurge, "spec RNG deterministic")

local fresh = FishingMath.newFightState(spec, 500)
check(fresh.Progress == 0 and fresh.Tension == 0, "fresh progress/tension 0")
check(fresh.Stamina == spec.Stamina and fresh.TimeLeft == spec.EscapeSeconds, "fresh stamina/time")
check(fresh.Status == "Fighting" and not fresh.Caught and not fresh.Snapped and not fresh.Escaped, "fresh status fighting")
check(fresh.SpeciesKey == "Herring" and not FishingMath.isTerminal(fresh), "fresh not terminal")

-- sustained reel grows tension; output state pure; no NaN
local state = fresh
local snapshotTension = state.Tension
local reelState = state
for i = 1, 5 do
	reelState = FishingMath.step(reelState, { Action = "Reel", Steer = reelState.FishDirection }, spec, 0.1)
	check(reelState.Tension >= 0 and reelState.Tension <= spec.MaxTension, "tension bounds during reel")
	check(reelState.Progress >= 0 and reelState.Progress <= 1, "progress bounds during reel")
	check(finite(reelState.Tension) and finite(reelState.Progress) and finite(reelState.Stamina), "finite during reel")
end
check(state.Tension == snapshotTension and state.Elapsed == 0, "step does not mutate input state")
check(reelState.Tension > snapshotTension, "sustained reel grows tension")
check(reelState.Progress > 0, "sustained reel grows progress")
check(reelState.Stamina < spec.Stamina, "sustained reel drains stamina")

-- steering alignment: matching fish direction adds less tension than fighting it
local steerState = FishingMath.newFightState(spec)
steerState.FishDirection = 1
steerState.DirectionTarget = 1
steerState.DirectionChangeTimer = 99
steerState.SurgeTimer = 99
local aligned = FishingMath.step(steerState, { Action = "Reel", Steer = 1 }, spec, 0.1)
local misaligned = FishingMath.step(steerState, { Action = "Reel", Steer = -1 }, spec, 0.1)
check(misaligned.Tension > aligned.Tension, "mis-steering increases tension")
check(misaligned.Progress < aligned.Progress, "mis-steering slows progress")

-- easing decreases tension and decays progress slightly
local eased = FishingMath.step(reelState, { Action = "Ease", Steer = 0 }, spec, 0.1)
check(eased.Tension < reelState.Tension, "ease decreases tension")
check(eased.Progress <= reelState.Progress, "ease does not advance progress")
local idleState = FishingMath.step(eased, { Action = "Idle", Steer = 0 }, spec, 0.1)
check(idleState.Tension >= eased.Tension, "idle lets fish pull tension up")
check(finite(idleState.Tension), "idle tension finite")

-- dt clamping and invalid dt
local dtBig = FishingMath.step(fresh, { Action = "Reel", Steer = 0 }, spec, 10)
local dtCap = FishingMath.step(fresh, { Action = "Reel", Steer = 0 }, spec, FishingConfig.Limits.FightMaxStepDt)
approx(dtBig.Elapsed, FishingConfig.Limits.FightMaxStepDt, 1e-9, "dt clamped to FightMaxStepDt")
approx(dtBig.Tension, dtCap.Tension, 1e-9, "oversized dt equivalent to clamped dt")
local dtNaN = FishingMath.step(fresh, { Action = "Reel" }, spec, nanSteer)
check(dtNaN.Elapsed == 0 and dtNaN.Tension == 0, "NaN dt ignored")
local dtNeg = FishingMath.step(fresh, { Action = "Reel" }, spec, -1)
check(dtNeg.Elapsed == 0, "negative dt ignored")
check(FishingMath.step(nil, { Action = "Reel" }, spec, 0.1) == nil, "nil state safe")
check(FishingMath.step(fresh, nil, spec, 0.1) ~= nil, "nil input safe")

-- malformed input action treated as Idle, never enables cheat actions
local cheatInput = {
	Action = "Explode",
	Steer = nanSteer,
	Progress = 1,
	Caught = true,
	Snapped = false,
	Species = "Anglerfish",
	Weight = 100,
}
local cheatState = FishingMath.step(fresh, cheatInput, spec, 0.1)
check(not cheatState.Caught and not cheatState.Snapped and not cheatState.Escaped, "unknown action cannot force outcome")
check(cheatState.SpeciesKey == "Herring", "client species cannot change fight species")
check(cheatState.Progress < 0.01, "client progress ignored")
check(cheatState.Tension < 1, "NaN steer safely neutralized")
check(finite(cheatState.Tension) and finite(cheatState.Progress) and finite(cheatState.Stamina), "cheat input leaves finite state")
-- idle action with injected fields cannot finish the fight
local idleCheat = FishingMath.step(fresh, { Action = "Idle", Progress = 1, Caught = true, Species = "Anglerfish" }, spec, 0.5)
check(not idleCheat.Caught and idleCheat.SpeciesKey == "Herring" and idleCheat.Progress == 0, "idle action cannot force catch")

-- corrupted state sanitized to finite bounded values
local corrupted = FishingMath.newFightState(spec)
corrupted.Progress = nanSteer
corrupted.Tension = math.huge
corrupted.Stamina = -5
corrupted.TimeLeft = nanSteer
corrupted.FishDirection = 99
local repaired = FishingMath.step(corrupted, { Action = "Ease", Steer = 0 }, spec, 0.1)
check(finite(repaired.Progress) and repaired.Progress >= 0 and repaired.Progress <= 1, "corrupt progress repaired")
check(finite(repaired.Tension) and repaired.Tension >= 0 and repaired.Tension <= spec.MaxTension, "corrupt tension repaired")
check(repaired.Stamina == 0 and repaired.Exhausted == true, "negative stamina clamped to exhausted")
check(finite(repaired.TimeLeft) and repaired.TimeLeft > 0, "corrupt timeLeft repaired (not instant escape)")
check(repaired.FishDirection >= -1 and repaired.FishDirection <= 1, "fish direction clamped")

-- scheduled surges and direction changes occur during a 12s ease-only run
local drift = FishingMath.newFightState(spec)
local sawSurge = false
local sawDirectionChange = false
local initialDirTarget = drift.DirectionTarget
for i = 1, 120 do
	drift = FishingMath.step(drift, { Action = "Ease", Steer = 0 }, spec, 0.1)
	if drift.SurgeLeft > 0 then
		sawSurge = true
	end
	if drift.DirectionTarget ~= initialDirTarget then
		sawDirectionChange = true
	end
	check(drift.Tension >= 0 and drift.Tension <= spec.MaxTension, "ease tension stays bounded")
	check(finite(drift.TimeLeft) and drift.TimeLeft >= 0, "ease time finite")
end
check(sawSurge, "scheduled surge fires within 12s")
check(sawDirectionChange, "scheduled direction change fires within 12s")
check(not drift.Escaped and not drift.Caught and not drift.Snapped, "ease-only 12s not terminal for herring")

-- line snap: Basic rod vs Anglerfish while holding Reel
local snapSpec = FishingMath.buildFishSpec("Anglerfish", 5, "Basic", function() return 0.3 end)
check(snapSpec ~= nil, "anglerfish spec")
local snapState = FishingMath.newFightState(snapSpec)
local snapSteps = 0
while not FishingMath.isTerminal(snapState) and snapSteps < 100 do
	snapState = FishingMath.step(snapState, { Action = "Reel", Steer = 0 }, snapSpec, 0.1)
	snapSteps += 1
end
check(snapState.Snapped == true and snapState.Status == "LineSnapped", "sustained reel on heavy fish snaps line")
check(snapState.Caught == false and snapState.Escaped == false, "snap is exclusive outcome")
check(snapState.Tension == snapSpec.MaxTension, "snapped tension equals max")
check(snapState.Progress < 1, "snap happens before catch")
local afterSnap = FishingMath.step(snapState, { Action = "Ease", Steer = 0 }, snapSpec, 0.1)
check(afterSnap.Snapped == true and afterSnap.Tension == snapSpec.MaxTension and afterSnap.Elapsed == snapState.Elapsed, "terminal snap is frozen")

-- escape: idle until EscapeSeconds elapses
local escapeState = FishingMath.newFightState(spec)
local escapeSteps = 0
while not FishingMath.isTerminal(escapeState) and escapeSteps < 400 do
	escapeState = FishingMath.step(escapeState, { Action = "Idle", Steer = 0 }, spec, 0.1)
	escapeSteps += 1
end
check(escapeState.Escaped == true and escapeState.Status == "Escaped", "idle fish escapes on timer")
check(escapeState.Caught == false and escapeState.Snapped == false, "escape is exclusive outcome")
check(escapeState.TimeLeft == 0, "escaped timeLeft 0")
check(escapeState.Elapsed >= spec.EscapeSeconds - 0.101 and escapeState.Elapsed <= spec.EscapeSeconds + 0.101, "escape occurs at EscapeSeconds")

-- stamina exhaustion
local exhaustSpec = FishingMath.buildFishSpec("Cod", 4, "Reinforced", function() return 0.2 end)
exhaustSpec.Stamina = 1.5
local exhaustState = FishingMath.newFightState(exhaustSpec)
for i = 1, 20 do
	if not FishingMath.isTerminal(exhaustState) then
		exhaustState = FishingMath.step(exhaustState, { Action = "Reel", Steer = exhaustState.FishDirection }, exhaustSpec, 0.1)
	end
end
check(exhaustState.Stamina == 0 and exhaustState.Exhausted == true, "stamina drains to 0 and flags exhausted")
check(not exhaustState.Snapped and not exhaustState.Escaped, "exhaustion alone is not terminal")
check(exhaustState.Progress > 0 and exhaustState.Progress <= 1, "exhausted fish still progresses toward catch")

-- progress bounds across a long mixed fight (no NaN, never exceeds [0,1])
local mixState = FishingMath.newFightState(spec)
local actions = { "Reel", "Reel", "Ease", "Idle", "Reel", "Ease" }
for i = 1, 500 do
	if FishingMath.isTerminal(mixState) then
		break
	end
	local action = actions[(i % #actions) + 1]
	mixState = FishingMath.step(mixState, { Action = action, Steer = ((i % 7) - 3) / 3 }, spec, 0.1)
	check(mixState.Progress >= 0 and mixState.Progress <= 1, "mixed progress bounded")
	check(mixState.Tension >= 0 and mixState.Tension <= spec.MaxTension, "mixed tension bounded")
	check(mixState.Stamina >= 0 and mixState.Stamina <= spec.Stamina, "mixed stamina bounded")
	check(finite(mixState.Progress) and finite(mixState.Tension) and finite(mixState.Stamina) and finite(mixState.TimeLeft), "mixed state finite")
end

-- success only from server fight state: player policy lands a herring on a stormbound rod
local successSpec = FishingMath.buildFishSpec("Herring", 0.5, "Stormbound", function() return 0.7 end)
check(successSpec ~= nil, "success spec")
local caughtState = FishingMath.newFightState(successSpec)
local caughtSteps = 0
while not FishingMath.isTerminal(caughtState) and caughtSteps < 600 do
	local action = "Reel"
	if caughtState.Tension > 0.65 * caughtState.MaxTension then
		action = "Ease"
	end
	caughtState = FishingMath.step(caughtState, { Action = action, Steer = caughtState.FishDirection }, successSpec, 0.1)
	caughtSteps += 1
end
check(FishingMath.isTerminal(caughtState), "fight reaches terminal state")
check(caughtState.Caught == true and caughtState.Status == "Caught", "progress 1 catches fish")
check(caughtState.Progress == 1, "caught progress is 1")
check(caughtState.Snapped == false and caughtState.Escaped == false, "caught is exclusive outcome")
check(caughtState.SpeciesKey == "Herring" and successSpec.Weight == 0.5, "catch identity comes from server spec only")
local afterCaught = FishingMath.step(caughtState, { Action = "Reel", Steer = 0 }, successSpec, 0.1)
check(afterCaught.Caught == true and afterCaught.Progress == 1 and afterCaught.Elapsed == caughtState.Elapsed, "terminal catch is frozen")

-- determinism
local detA = FishingMath.newFightState(specA)
local detB = FishingMath.newFightState(specB)
local detInputs = { "Reel", "Reel", "Ease", "Idle", "Reel" }
for i = 1, 60 do
	local input = { Action = detInputs[(i % #detInputs) + 1], Steer = (((i * 3) % 11) - 5) / 5 }
	detA = FishingMath.step(detA, input, specA, 0.1)
	detB = FishingMath.step(detB, input, specB, 0.1)
end
local detEqual = true
for _, field in ipairs({ "Progress", "Tension", "Stamina", "TimeLeft", "Elapsed", "FishDirection", "DirectionTarget", "SurgeLeft", "RngState" }) do
	if detA[field] ~= detB[field] then
		detEqual = false
	end
end
check(detEqual, "step deterministic for identical spec/inputs")
check(detA.Status == detB.Status, "step deterministic status")
check(finite(detA.RngState), "rng state finite")

end

-- 5. FishingInventory -----------------------------------------------------------
do
local inv = FishingInventory.createDefault()
local validDefault, defaultReason = FishingInventory.validate(inv)
check(validDefault and defaultReason == "ok", "default inventory valid: " .. tostring(defaultReason))
check(inv.Version == 1, "default inventory version 1")
check(#inv.Catches == 0, "default inventory empty")
check(FishingInventory.ownsRod(inv, "Basic") and not FishingInventory.ownsRod(inv, "Reinforced"), "default owns basic only")
check(FishingInventory.getBaitCount(inv, "Worm") == 5, "starter worm bait")
check(inv.EquippedRod == "Basic" and inv.EquippedBait == "Worm", "default equipment")

-- validation failures
local okV, reasonV = FishingInventory.validate(nil)
check(not okV, "validate nil inventory fails")
okV = FishingInventory.validate(42)
check(not okV, "validate non-table inventory fails")
local bad = FishingInventory.createDefault()
bad.Version = 2
okV, reasonV = FishingInventory.validate(bad)
check(not okV and reasonV == "invalid_version", "validate wrong version fails")
bad = FishingInventory.createDefault()
bad.Catches = { makeCatch("C_1_000001", "Shark", 1, 10) }
okV, reasonV = FishingInventory.validate(bad)
check(not okV and string.find(reasonV, "invalid_species") ~= nil, "validate unknown species fails")
bad = FishingInventory.createDefault()
bad.Catches = { makeCatch("C_1_000001", "Herring", nanSteer, 10) }
okV = FishingInventory.validate(bad)
check(not okV, "validate NaN weight fails")
bad = FishingInventory.createDefault()
bad.Catches = { makeCatch("C_1_000001", "Herring", 999, 10) }
okV = FishingInventory.validate(bad)
check(not okV, "validate overweight catch fails")
bad = FishingInventory.createDefault()
bad.Catches = { makeCatch("bad id!", "Herring", 0.5, 10) }
okV = FishingInventory.validate(bad)
check(not okV, "validate bad catch id fails")
bad = FishingInventory.createDefault()
bad.Catches = { makeCatch("C_1_000001", "Herring", 0.5, -5) }
okV = FishingInventory.validate(bad)
check(not okV, "validate negative caughtAt fails")
bad = FishingInventory.createDefault()
bad.Catches = {}
for i = 1, 61 do
	bad.Catches[i] = makeCatch(string.format("C_%06d", i), "Herring", 0.5, 10)
end
okV, reasonV = FishingInventory.validate(bad)
check(not okV and reasonV == "inventory_full", "validate >60 catches fails")
bad = FishingInventory.createDefault()
bad.Baits.Worm = -1
okV = FishingInventory.validate(bad)
check(not okV, "validate negative bait fails")
bad = FishingInventory.createDefault()
bad.Baits.Worm = 1.5
okV = FishingInventory.validate(bad)
check(not okV, "validate fractional bait fails")
bad = FishingInventory.createDefault()
bad.Baits.Bread = 3
okV = FishingInventory.validate(bad)
check(not okV, "validate unknown bait key fails")
bad = FishingInventory.createDefault()
bad.EquippedRod = "Reinforced"
okV, reasonV = FishingInventory.validate(bad)
check(not okV and reasonV == "equipped_rod_not_owned", "validate unowned equipped rod fails")
bad = FishingInventory.createDefault()
bad.RodsOwned.Basic = false
okV, reasonV = FishingInventory.validate(bad)
check(not okV, "validate no owned rod fails")
bad = FishingInventory.createDefault()
bad.Stats.TotalWeight = nanSteer
okV = FishingInventory.validate(bad)
check(not okV, "validate NaN stats fails")

-- sanitize repairs hostile/legacy saved data
local dirty = {
	Version = 99,
	Catches = {
		{
			CatchId = "C_clean_0001",
			Species = "Herring",
			DisplayName = "Forged Mega Fish",
			Rarity = "Mythic",
			Weight = 0.55,
			CaughtAt = 50,
			Quality = "Perfect",
			Rod = "Basic",
			Bait = "Worm",
			Extra = "injected",
		},
		makeCatch("C_nan_000001", "Cod", nanSteer, 60),
		makeCatch("C_bad_000001", "Shark", 2, 70),
		makeCatch("x", "Cod", 2, 70),
		makeCatch("C_clean_0001", "Cod", 2, 80), -- duplicate id
		"not a catch",
	},
	Baits = { Worm = -5, Herring = 2.9, Squid = 5000, Bread = 4 },
	RodsOwned = { Basic = false, Reinforced = "yes", Stormbound = true, Laser = true },
	EquippedRod = "Laser",
	EquippedBait = "Bread",
	Best = { Herring = { Weight = 9999, CatchId = "x", CaughtAt = 0 }, Shark = { Weight = 5 } },
	Stats = { TotalCatches = 999, TotalWeight = 12345 },
}
local clean = FishingInventory.sanitize(dirty)
local cleanValid, cleanReason = FishingInventory.validate(clean)
check(cleanValid and cleanReason == "ok", "sanitized inventory valid: " .. tostring(cleanReason))
check(clean.Version == 1, "sanitize forces version 1")
check(#clean.Catches == 1, "sanitize drops invalid/duplicate catches")
local cleanCatch = clean.Catches[1]
check(cleanCatch.CatchId == "C_clean_0001" and cleanCatch.Species == "Herring", "sanitize keeps valid catch")
check(cleanCatch.DisplayName == "North Sea Herring" and cleanCatch.Rarity == "Common", "sanitize ignores forged display/rarity")
check(cleanCatch.Extra == nil, "sanitize strips extra fields")
check(cleanCatch.Quality == "Perfect" and cleanCatch.Rod == "Basic" and cleanCatch.Bait == "Worm", "sanitize keeps valid optional fields")
check(clean.Baits.Worm == 0 and clean.Baits.Herring == 2 and clean.Baits.Squid == 999, "sanitize clamps baits")
check(clean.Baits.Bread == nil, "sanitize drops unknown baits")
check(clean.RodsOwned.Basic == true and clean.RodsOwned.Stormbound == true and clean.RodsOwned.Reinforced == false, "sanitize rods")
check(clean.RodsOwned.Laser == nil, "sanitize drops unknown rods")
check(clean.EquippedRod == "Basic" and clean.EquippedBait == "Worm", "sanitize resets invalid equipment")
check(clean.Stats.TotalCatches == 1, "sanitize recomputes total catches")
approx(clean.Stats.TotalWeight, 0.55, 1e-9, "sanitize recomputes total weight")
check(clean.Best.Herring ~= nil and clean.Best.Herring.Weight == 0.55, "sanitize recomputes best from valid catches")
check(clean.Best.Shark == nil, "sanitize drops unknown best species")
check(FishingInventory.sanitize("garbage").Version == 1, "sanitize non-table returns default")
check(#FishingInventory.sanitize(nil).Catches == 0, "sanitize nil returns default")
local revalid, reReason = FishingInventory.validate(FishingInventory.sanitize(clean))
check(revalid and reReason == "ok", "sanitize is idempotent")

-- CatchId generation/validation
local idA = FishingInventory.generateCatchId(function() return 0.25 end, 1234.5)
local idB = FishingInventory.generateCatchId(function() return 0.25 end, 1234.5)
local idC = FishingInventory.generateCatchId(function() return 0.25 end, 1234.75)
check(idA == idB, "generateCatchId deterministic")
check(idA ~= idC, "generateCatchId changes with time")
check(FishingInventory.isValidCatchId(idA), "generated catch id valid")
check(FishingInventory.isValidCatchId(FishingInventory.generateCatchId()), "default generated catch id valid")
check(not FishingInventory.isValidCatchId("short"), "short catch id invalid")
check(not FishingInventory.isValidCatchId("bad id with spaces"), "space catch id invalid")
check(not FishingInventory.isValidCatchId("bad!id!12345"), "symbol catch id invalid")
check(not FishingInventory.isValidCatchId(nil) and not FishingInventory.isValidCatchId(123456), "non-string catch id invalid")
check(not FishingInventory.isValidCatchId(string.rep("a", 49)), "overlong catch id invalid")

-- addCatch pure transforms
local baseInv = FishingInventory.createDefault()
local newInv, added, addReason, cleanRecord = FishingInventory.addCatch(baseInv, makeCatch("C_000001", "Herring", 0.512, 200))
check(added and addReason == "ok" and newInv ~= nil, "addCatch succeeds")
check(#baseInv.Catches == 0, "addCatch does not mutate input inventory")
check(#newInv.Catches == 1 and newInv.Catches[1].Weight == 0.51, "addCatch appends cleaned record")
check(cleanRecord ~= nil and cleanRecord.CatchId == "C_000001" and cleanRecord.CaughtAt == 200, "addCatch returns clean record")
check(cleanRecord.Rod == "Basic" and cleanRecord.Bait == "Worm", "addCatch keeps valid rod/bait")
check(newInv.Best.Herring ~= nil and newInv.Best.Herring.Weight == 0.51, "addCatch updates best")
check(newInv.Stats.TotalCatches == 1, "addCatch updates stats count")
approx(newInv.Stats.TotalWeight, 0.51, 1e-9, "addCatch updates stats weight")
local newInvValid, newInvReason = FishingInventory.validate(newInv)
check(newInvValid and newInvReason == "ok", "inventory after addCatch valid")

local dupInv, dupOk, dupReason = FishingInventory.addCatch(newInv, makeCatch("C_000001", "Cod", 3, 300))
check(not dupOk and dupReason == "duplicate_catch_id" and #dupInv.Catches == 1, "addCatch rejects duplicate id")
local badInv1, badOk1, badReason1 = FishingInventory.addCatch(baseInv, makeCatch("C_000002", "Shark", 3, 300))
check(not badOk1 and badReason1 == "invalid_species", "addCatch rejects unknown species")
local badInv2, badOk2, badReason2 = FishingInventory.addCatch(baseInv, makeCatch("C_000003", "Cod", nanSteer, 300))
check(not badOk2 and badReason2 == "invalid_weight", "addCatch rejects NaN weight")
local badInv3, badOk3, badReason3 = FishingInventory.addCatch(baseInv, makeCatch("C_000004", "Cod", math.huge, 300))
check(not badOk3 and badReason3 == "invalid_weight", "addCatch rejects inf weight")
local badInv4, badOk4, badReason4 = FishingInventory.addCatch(baseInv, makeCatch("C_000005", "Cod", 3, -1))
check(not badOk4 and badReason4 == "invalid_caught_at", "addCatch rejects negative CaughtAt")
local badInv5, badOk5, badReason5 = FishingInventory.addCatch(baseInv, { CatchId = "short", Species = "Cod", Weight = 3, CaughtAt = 1 })
check(not badOk5 and badReason5 == "invalid_catch_id", "addCatch rejects bad catch id")
local badInv6, badOk6 = FishingInventory.addCatch(baseInv, "nope")
check(not badOk6, "addCatch rejects non-table")
check(baseInv.Stats.TotalCatches == 0 and #baseInv.Catches == 0, "failed addCatch leaves default untouched")

-- forged catch fields are sanitized not trusted
local forgedInv = FishingInventory.addCatch(baseInv, {
	CatchId = "C_forged_01",
	Species = "Cod",
	DisplayName = "Whale",
	Rarity = "Mythic",
	Weight = 4.237,
	CaughtAt = 400,
	Reward = 1000000,
})
check(forgedInv.Catches[1].DisplayName == "Atlantic Cod", "catch display name from catalog")
check(forgedInv.Catches[1].Rarity == "Uncommon", "catch rarity from catalog")
check(forgedInv.Catches[1].Weight == 4.24, "catch weight rounded")
check(forgedInv.Catches[1].Reward == nil, "catch reward field ignored")

-- inventory bound <= 60
local bounded = FishingInventory.createDefault()
for i = 1, 60 do
	local nextInv, okAdd, reasonAdd = FishingInventory.addCatch(bounded, makeCatch(string.format("C_%06d", i), "Herring", 0.5, i))
	if not okAdd then
		error(string.format("FAIL: addCatch #%d rejected: %s", i, tostring(reasonAdd)))
	end
	bounded = nextInv
end
check(#bounded.Catches == 60, "inventory accepts exactly 60 catches")
local fullInv, fullOk, fullReason = FishingInventory.addCatch(bounded, makeCatch("C_999999", "Herring", 0.5, 999))
check(not fullOk and fullReason == "inventory_full", "61st catch rejected inventory_full")
check(#fullInv.Catches == 60 and #bounded.Catches == 60, "full inventory unchanged")

-- recordBest pure
local bestBase = FishingInventory.addCatch(baseInv, makeCatch("C_010001", "Herring", 0.5, 100))
local lowerBest = FishingInventory.recordBest(bestBase, makeCatch("C_010002", "Herring", 0.4, 200))
check(lowerBest.Best.Herring.Weight == 0.5 and lowerBest.Best.Herring.CatchId == "C_010001", "recordBest ignores lighter catch")
check(bestBase.Best.Herring.CatchId == "C_010001", "recordBest does not mutate input")
local higherBest = FishingInventory.recordBest(bestBase, makeCatch("C_010003", "Herring", 0.75, 300))
check(higherBest.Best.Herring.Weight == 0.75 and higherBest.Best.Herring.CatchId == "C_010003", "recordBest updates heavier catch")
check(bestBase.Best.Herring.Weight == 0.5, "recordBest leaves original best intact")
check(FishingInventory.recordBest(bestBase, nil).Best.Herring.Weight == 0.5, "recordBest nil catch safe")

-- grantCatch alias
check(FishingInventory.grantCatch == FishingInventory.addCatch, "grantCatch aliases addCatch")

-- bait helpers (pure)
local baitBase = FishingInventory.createDefault()
local afterAdd, baitOk, baitReason = FishingInventory.addBait(baitBase, "Squid", 3)
check(baitOk and baitReason == "ok" and FishingInventory.getBaitCount(afterAdd, "Squid") == 3, "addBait adds")
check(FishingInventory.getBaitCount(baitBase, "Squid") == 0, "addBait pure")
local capped, capOk = FishingInventory.addBait(baitBase, "Worm", 5000)
check(capOk and FishingInventory.getBaitCount(capped, "Worm") == 999, "addBait caps at 999")
local noBait, nbOk, nbReason = FishingInventory.addBait(baitBase, "Bread", 1)
check(not nbOk and nbReason == "invalid_bait", "addBait rejects unknown bait")
local nanBait, nanOk = FishingInventory.addBait(baitBase, "Worm", nanSteer)
check(not nanOk, "addBait rejects NaN count")
local negBait, negOk = FishingInventory.addBait(baitBase, "Worm", -2)
check(not negOk, "addBait rejects negative count")
local consumed, consOk, consReason = FishingInventory.consumeBait(baitBase, "Worm", 2)
check(consOk and consReason == "ok" and FishingInventory.getBaitCount(consumed, "Worm") == 3, "consumeBait decrements")
check(FishingInventory.getBaitCount(baitBase, "Worm") == 5, "consumeBait pure")
local consumed1 = FishingInventory.consumeBait(baitBase, "Worm")
check(FishingInventory.getBaitCount(consumed1, "Worm") == 4, "consumeBait default count 1")
local tooMany, tmOk, tmReason = FishingInventory.consumeBait(baitBase, "Squid", 1)
check(not tmOk and tmReason == "insufficient_bait" and FishingInventory.getBaitCount(tooMany, "Squid") == 0, "consumeBait insufficient rejected")
local badBait, bbOk, bbReason = FishingInventory.consumeBait(baitBase, "Bread", 1)
check(not bbOk and bbReason == "invalid_bait", "consumeBait unknown bait rejected")
local zeroConsume, zcOk = FishingInventory.consumeBait(baitBase, "Worm", 0)
check(not zcOk, "consumeBait zero count rejected")
local nanConsume, ncOk = FishingInventory.consumeBait(baitBase, "Worm", nanSteer)
check(not ncOk, "consumeBait NaN rejected")

-- equipment helpers
local eqRod, eqRodOk, eqRodReason = FishingInventory.equipRod(baitBase, "Reinforced")
check(not eqRodOk and eqRodReason == "rod_not_owned" and eqRod.EquippedRod == "Basic", "equipRod rejects unowned rod")
local badEqRod, berOk, berReason = FishingInventory.equipRod(baitBase, "Laser")
check(not berOk and berReason == "invalid_rod", "equipRod rejects unknown rod")
local granted, grantOk = FishingInventory.grantRod(baitBase, "Reinforced")
check(grantOk and FishingInventory.ownsRod(granted, "Reinforced"), "grantRod unlocks rod")
local equipped, eqOk = FishingInventory.equipRod(granted, "Reinforced")
check(eqOk and equipped.EquippedRod == "Reinforced" and granted.EquippedRod == "Basic", "equipRod equip pure")
local eqBaitNo, ebnOk, ebnReason = FishingInventory.equipBait(baitBase, "Squid")
check(not ebnOk and ebnReason == "no_bait_available", "equipBait rejects empty stock")
local withSquid = FishingInventory.addBait(baitBase, "Squid", 1)
local eqBait, ebyOk = FishingInventory.equipBait(withSquid, "Squid")
check(ebyOk and eqBait.EquippedBait == "Squid" and withSquid.EquippedBait == "Worm", "equipBait equips in-stock bait")
local badEqBait, bebOk, bebReason = FishingInventory.equipBait(baitBase, "Bread")
check(not bebOk and bebReason == "invalid_bait", "equipBait rejects unknown bait")

-- read/list helpers
local found = FishingInventory.readCatch(newInv, "C_000001")
check(found ~= nil and found.Species == "Herring", "readCatch finds catch")
check(FishingInventory.readCatch(newInv, "C_missing") == nil, "readCatch missing nil")
check(FishingInventory.readCatch(nil, "C_000001") == nil, "readCatch nil inventory safe")
local listed = FishingInventory.listCatches(newInv)
check(#listed == 1 and listed[1] == newInv.Catches[1], "listCatches returns catches")
check(#FishingInventory.listCatches(nil) == 0, "listCatches nil safe")
local listedCopy = FishingInventory.listCatches(newInv)
table.remove(listedCopy)
check(#newInv.Catches == 1, "listCatches returns a copy array")
check(FishingInventory.getBest(newInv, "Herring") ~= nil and FishingInventory.getBest(newInv, "Cod") == nil, "getBest")

-- migration: nil / bare legacy array / Version 0 object
local migratedNil = FishingInventory.migrate(nil)
check(FishingInventory.validate(migratedNil) and #migratedNil.Catches == 0, "migrate nil -> default")
local bareLegacy = {
	{ CatchId = "C_legacy_01", Species = "Herring", Weight = 0.6, CaughtAt = 10 },
	{ Species = "Ling", Weight = 5.25, CaughtAt = 20 },
}
local migratedBare = FishingInventory.migrate(bareLegacy)
check(migratedBare.Version == 1, "migrate bare array version")
check(#migratedBare.Catches == 2, "migrate bare array keeps both catches")
check(FishingInventory.isValidCatchId(migratedBare.Catches[2].CatchId), "migrate generates missing catch id")
check(migratedBare.Catches[2].Species == "Ling" and migratedBare.Catches[2].Weight == 5.25, "migrated legacy catch data")
local legacyV0 = {
	Version = 0,
	Inventory = {
		{ Id = "C_old_0001", SpeciesKey = "Cod", Weight = 4.2, Timestamp = 100 },
	},
	Bait = { Worm = 3, Herring = 1 },
	Rods = { Basic = true, Reinforced = true },
	EquippedRod = "Reinforced",
	EquippedBait = "Herring",
}
local migratedV0 = FishingInventory.migrate(legacyV0)
local mvOk, mvReason = FishingInventory.validate(migratedV0)
check(mvOk and mvReason == "ok", "migrated v0 inventory valid: " .. tostring(mvReason))
check(migratedV0.Version == 1, "migrate v0 sets version 1")
check(#migratedV0.Catches == 1 and migratedV0.Catches[1].CatchId == "C_old_0001", "migrate v0 catches")
check(migratedV0.Catches[1].Species == "Cod" and migratedV0.Catches[1].Weight == 4.2, "migrate v0 catch fields")
check(FishingInventory.getBaitCount(migratedV0, "Worm") == 3, "migrate v0 baits")
check(migratedV0.EquippedRod == "Reinforced" and migratedV0.EquippedBait == "Herring", "migrate v0 equipment")
check(FishingInventory.ownsRod(migratedV0, "Reinforced"), "migrate v0 rods owned")
local migratedTwice = FishingInventory.migrate(migratedV0)
check(#migratedTwice.Catches == 1 and migratedTwice.Catches[1].CatchId == "C_old_0001", "migrate idempotent")
check(migratedTwice.Best.Cod ~= nil and migratedTwice.Best.Cod.Weight == 4.2, "migrated best computed")
check(FishingInventory.validate(migratedTwice), "migrate twice still valid")

-- deserialize + persistence round-trip
local roundTripSource = FishingInventory.consumeBait(newInv, "Worm", 1)
roundTripSource = FishingInventory.equipRod(FishingInventory.grantRod(roundTripSource, "Stormbound"), "Stormbound")
local restored = FishingInventory.deserialize(roundTripSource)
check(FishingInventory.validate(restored), "deserialize roundtrip valid")
check(#restored.Catches == 1 and restored.Catches[1].CatchId == "C_000001" and restored.Catches[1].Weight == 0.51, "deserialize keeps catches")
check(FishingInventory.getBaitCount(restored, "Worm") == 4, "deserialize keeps baits")
check(restored.EquippedRod == "Stormbound" and FishingInventory.ownsRod(restored, "Stormbound"), "deserialize keeps equipment")
check(restored.Best.Herring ~= nil and restored.Best.Herring.Weight == 0.51, "deserialize keeps best")
local restoredFromGarbage = FishingInventory.deserialize("not a table")
check(restoredFromGarbage.Version == 1 and #restoredFromGarbage.Catches == 0, "deserialize garbage -> default")
local corruptedSave = FishingInventory.deserialize({ Version = 1, Catches = "bad", Baits = 5 })
check(FishingInventory.validate(corruptedSave), "deserialize repairs corrupted save")

end

do
	-- Roblox Random instances expose NextNumber(), not Next(); the selection
	-- and catch-id helpers must accept that interface.
	local robloxRandomLike = {
		NextNumber = function(_self)
			return 0.5
		end,
	}
	local species, totalWeight = FishCatalog.selectEligibleSpecies("ShallowKelp", 12, "Worm", robloxRandomLike, { Weather = "Storm", TimeOfDay = "Night" })
	check(species ~= nil and totalWeight > 0, "selectEligibleSpecies supports Roblox Random:NextNumber objects")
	local catchId = FishingInventory.generateCatchId(robloxRandomLike, 123.456)
	check(type(catchId) == "string" and string.sub(catchId, 1, 2) == "C_", "generateCatchId supports Roblox Random:NextNumber objects")
end

print(string.format("Fishing core checks: OK (%d assertions)", passed))
print("ALL FISHING CORE CHECKS PASSED")
