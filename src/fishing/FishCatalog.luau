--!nonstrict
--[[
FishCatalog - server-side fish species definitions and deterministic selection.

Never accepts a species from a client payload. Callers pass only the zone and
depth computed server-side plus the server-chosen bait key; the species is
rolled from the catalog tables here using a caller-supplied RNG.

Pure data + pure functions (no Instance access, no globals).
]]

local function requireSibling(name)
	local ok, mod = pcall(function()
		if script ~= nil and script.Parent ~= nil then
			return script.Parent:FindFirstChild(name)
		end
		return nil
	end)
	if ok and mod ~= nil then
		local okReq, required = pcall(require, mod)
		if okReq and required ~= nil then
			return required
		end
	end
	local ok2, mod2 = pcall(function()
		return require("./" .. name)
	end)
	if ok2 and mod2 ~= nil then
		return mod2
	end
	local ok3, mod3 = pcall(function()
		return require("./" .. name .. ".luau")
	end)
	if ok3 and mod3 ~= nil then
		return mod3
	end
	return nil
end

local FishingConfig = requireSibling("FishingConfig")

local FishCatalog = {}

local WEATHER_MODIFIERS = {
	Clear = {},
	Rain = { Cod = 1.15, Anglerfish = 1.2 },
	Storm = { Anglerfish = 1.35, Ling = 1.2, Cod = 1.1 },
	Fog = { Ling = 1.3, Anglerfish = 1.15 },
}

local TIME_MODIFIERS = {
	Dawn = { Mackerel = 1.25, Herring = 1.2 },
	Day = { Herring = 1.1, Mackerel = 1.1 },
	Dusk = { Mackerel = 1.3, Cod = 1.15 },
	Night = { Anglerfish = 1.4, Ling = 1.25 },
}

-- FishShoal ambient event: an unusual gathering near the surface shifts the
-- mix toward deeper/rarer species without removing common fish entirely.
local SHOAL_MODIFIERS = {
	Herring = 0.9,
	Mackerel = 1.2,
	Cod = 1.3,
	Ling = 1.45,
	Anglerfish = 1.55,
}

-- Ordered list is the deterministic roll order (pairs is never relied on).
local SPECIES_ORDER = { "Herring", "Mackerel", "Cod", "Ling", "Anglerfish", "ReefFish", "LongBass", "LargemouthBass", "Koi" }

local SPECIES = {
	Herring = {
		Key = "Herring",
		DisplayName = "North Sea Herring",
		Rarity = "Common",
		RarityWeight = 1.0,
		BaseWeight = 1.0,
		Habitat = { "ShallowKelp", "RockyReef" },
		DepthMin = 5,
		DepthMax = 38,
		Tags = { "Baitfish", "Pelagic", "Fast" },
		WeightMin = 0.2,
		WeightMax = 0.8,
		BiteMin = 2.5,
		BiteMax = 5.0,
		Pull = 0.65,
		Stamina = 12,
		EscapeSeconds = 22,
		ModelKey = "Fish_Herring_A",
		ZoneBias = { ShallowKelp = 1.25, RockyReef = 0.8 },
		BaitAffinity = { Worm = 0.8, Herring = 0.6, Squid = 0.5 },
	},
	Mackerel = {
		Key = "Mackerel",
		DisplayName = "Atlantic Mackerel",
		Rarity = "Common",
		RarityWeight = 0.9,
		BaseWeight = 0.9,
		Habitat = { "ShallowKelp", "RockyReef" },
		DepthMin = 0,
		DepthMax = 42,
		Tags = { "Baitfish", "Pelagic", "Fast" },
		WeightMin = 0.3,
		WeightMax = 1.2,
		BiteMin = 2.0,
		BiteMax = 4.5,
		Pull = 0.8,
		Stamina = 15,
		EscapeSeconds = 25,
		ModelKey = "Fish_Mackerel_A",
		ZoneBias = { ShallowKelp = 1.1, RockyReef = 0.95 },
		BaitAffinity = { Worm = 0.6, Herring = 1.4, Squid = 0.9 },
	},
	Cod = {
		Key = "Cod",
		DisplayName = "Atlantic Cod",
		Rarity = "Uncommon",
		RarityWeight = 0.55,
		BaseWeight = 0.55,
		Habitat = { "RockyReef", "DeepWreck" },
		DepthMin = 25,
		DepthMax = 78,
		Tags = { "Bottom", "Predator" },
		WeightMin = 1.5,
		WeightMax = 8.0,
		BiteMin = 3.0,
		BiteMax = 6.5,
		Pull = 1.1,
		Stamina = 22,
		EscapeSeconds = 30,
		ModelKey = "Fish_Cod_A",
		ZoneBias = { RockyReef = 1.2, DeepWreck = 1.0 },
		BaitAffinity = { Worm = 1.3, Herring = 1.2, Squid = 1.1 },
	},
	Ling = {
		Key = "Ling",
		DisplayName = "Common Ling",
		Rarity = "Rare",
		RarityWeight = 0.28,
		BaseWeight = 0.28,
		Habitat = { "RockyReef", "DeepWreck" },
		DepthMin = 45,
		DepthMax = 132,
		Tags = { "Bottom", "Predator", "Deep" },
		WeightMin = 3.0,
		WeightMax = 15.0,
		BiteMin = 4.0,
		BiteMax = 8.0,
		Pull = 1.35,
		Stamina = 32,
		EscapeSeconds = 38,
		ModelKey = "Fish_Ling_A",
		ZoneBias = { RockyReef = 0.7, DeepWreck = 1.35 },
		BaitAffinity = { Worm = 1.2, Herring = 0.9, Squid = 1.3 },
	},
	Anglerfish = {
		Key = "Anglerfish",
		DisplayName = "Anglerfish",
		Rarity = "Epic",
		RarityWeight = 0.1,
		BaseWeight = 0.1,
		Habitat = { "DeepWreck" },
		DepthMin = 60,
		DepthMax = 140,
		Tags = { "Bottom", "Deep", "Predator", "Lure" },
		WeightMin = 2.0,
		WeightMax = 9.0,
		BiteMin = 5.0,
		BiteMax = 9.0,
		Pull = 1.6,
		Stamina = 40,
		EscapeSeconds = 45,
		ModelKey = "Fish_Anglerfish_A",
		ZoneBias = { DeepWreck = 1.4 },
		BaitAffinity = { Worm = 1.1, Herring = 0.7, Squid = 1.5 },
	},
	-- Harbor-shallow / brackish sanctuary species (new imported models).
	ReefFish = {
		Key = "ReefFish",
		DisplayName = "Reef Fish",
		Rarity = "Common",
		RarityWeight = 0.9,
		BaseWeight = 0.30,
		Habitat = { "ShallowKelp", "RockyReef" },
		DepthMin = 2,
		DepthMax = 28,
		Tags = { "Reef", "Pelagic", "Schooling" },
		WeightMin = 0.3,
		WeightMax = 2.0,
		BiteMin = 2.2,
		BiteMax = 4.6,
		Pull = 0.8,
		Stamina = 14,
		EscapeSeconds = 24,
		ModelKey = "Fish_ReefFish_A",
		ZoneBias = { ShallowKelp = 1.1, RockyReef = 1.0 },
		BaitAffinity = { Worm = 1.2, Herring = 1.0, Squid = 0.7 },
	},
	LongBass = {
		Key = "LongBass",
		DisplayName = "Long Bass",
		Rarity = "Uncommon",
		RarityWeight = 0.45,
		BaseWeight = 0.22,
		Habitat = { "ShallowKelp", "RockyReef" },
		DepthMin = 4,
		DepthMax = 40,
		Tags = { "Reef", "Predator", "Fast" },
		WeightMin = 0.8,
		WeightMax = 4.5,
		BiteMin = 2.8,
		BiteMax = 5.4,
		Pull = 1.1,
		Stamina = 24,
		EscapeSeconds = 30,
		ModelKey = "Fish_LongBass_A",
		ZoneBias = { ShallowKelp = 0.9, RockyReef = 1.0 },
		BaitAffinity = { Worm = 1.0, Herring = 1.3, Squid = 0.8 },
	},
	LargemouthBass = {
		Key = "LargemouthBass",
		DisplayName = "Largemouth Bass",
		Rarity = "Uncommon",
		RarityWeight = 0.38,
		BaseWeight = 0.20,
		Habitat = { "ShallowKelp" },
		DepthMin = 2,
		DepthMax = 16,
		Tags = { "Reef", "Predator", "Sheltered" },
		WeightMin = 0.7,
		WeightMax = 5.5,
		BiteMin = 3.0,
		BiteMax = 5.8,
		Pull = 1.25,
		Stamina = 26,
		EscapeSeconds = 32,
		ModelKey = "Fish_LargemouthBass_A",
		ZoneBias = { ShallowKelp = 0.95 },
		BaitAffinity = { Worm = 1.35, Herring = 1.1, Squid = 0.5 },
	},
	Koi = {
		Key = "Koi",
		DisplayName = "Koi",
		Rarity = "Rare",
		RarityWeight = 0.1,
		BaseWeight = 0.07,
		Habitat = { "ShallowKelp" },
		DepthMin = 1,
		DepthMax = 8,
		Tags = { "Reef", "Sheltered", "Rare" },
		WeightMin = 0.5,
		WeightMax = 3.5,
		BiteMin = 4.2,
		BiteMax = 7.5,
		Pull = 0.95,
		Stamina = 30,
		EscapeSeconds = 36,
		ModelKey = "Fish_Koi_A",
		ZoneBias = { ShallowKelp = 1.2 },
		BaitAffinity = { Worm = 1.2, Herring = 0.8, Squid = 0.4 },
	},
}

FishCatalog.Order = SPECIES_ORDER
FishCatalog.Species = SPECIES

local function isFiniteNumber(v)
	return type(v) == "number" and v == v and v ~= math.huge and v ~= -math.huge
end

--- Resolve a caller random source into a [0,1) float. Accepts either a
-- function or a Random-like object with :Next(). Returns nil if unusable.
local function nextRandom(rng)
	if type(rng) == "function" then
		local ok, value = pcall(rng)
		if ok and isFiniteNumber(value) then
			return math.clamp(value, 0, 0.999999999)
		end
		return nil
	end
	if type(rng) == "table" or type(rng) == "userdata" then
		-- Roblox Random instances expose NextNumber(); Lune mocks use Next().
		local ok, value = pcall(function()
			return rng:NextNumber()
		end)
		if (not ok or not isFiniteNumber(value)) then
			ok, value = pcall(function()
				return rng:Next()
			end)
		end
		if ok and isFiniteNumber(value) then
			return math.clamp(value, 0, 0.999999999)
		end
	end
	return nil
end

FishCatalog.nextRandom = nextRandom

--- Returns the species record for a key, or nil for unknown keys.
function FishCatalog.Get(key)
	if type(key) ~= "string" then
		return nil
	end
	return SPECIES[key]
end

--- Ordered array of every species record (catalog order).
function FishCatalog.GetAll()
	local out = table.create(#SPECIES_ORDER)
	for index, key in ipairs(SPECIES_ORDER) do
		out[index] = SPECIES[key]
	end
	return out
end

function FishCatalog.GetKeys()
	local out = table.create(#SPECIES_ORDER)
	for index, key in ipairs(SPECIES_ORDER) do
		out[index] = key
	end
	return out
end

--- Returns the zone key whose [MinDepth, MaxDepth) range contains depth.
function FishCatalog.zoneForDepth(depth)
	if not isFiniteNumber(depth) then
		return nil
	end
	if FishingConfig ~= nil then
		for _, zoneKey in ipairs(FishingConfig.ZoneOrder) do
			local zone = FishingConfig.Zones[zoneKey]
			if zone ~= nil and depth >= zone.MinDepth and depth < zone.MaxDepth then
				return zoneKey
			end
		end
	end
	return nil
end

--- Resolve a species record or catalog key to the canonical record.
-- Returns nil for unknown keys/tables.
function FishCatalog.Resolve(speciesOrKey)
	if type(speciesOrKey) == "string" then
		return SPECIES[speciesOrKey]
	end
	if type(speciesOrKey) == "table" then
		if type(speciesOrKey.Key) == "string" and SPECIES[speciesOrKey.Key] ~= nil then
			return SPECIES[speciesOrKey.Key]
		end
		if isFiniteNumber(speciesOrKey.WeightMin) and isFiniteNumber(speciesOrKey.WeightMax) and type(speciesOrKey.Pull) == "number" then
			return speciesOrKey
		end
	end
	return nil
end

--- Deterministic weight roll for a species record (or key). rng is a function
-- returning [0,1) or a Random-like object. Returns nil for unknown species.
function FishCatalog.rollWeight(speciesOrKey, rng)
	local species = FishCatalog.Resolve(speciesOrKey)
	if species == nil then
		return nil
	end
	local roll = nextRandom(rng)
	if roll == nil then
		return nil
	end
	local weight = species.WeightMin + (species.WeightMax - species.WeightMin) * roll
	-- two decimal places keeps saved/displayed weights tidy and deterministic
	return math.floor(weight * 100 + 0.5) / 100
end

--- Deterministic bite delay in seconds for a species (BiteMin..BiteMax).
function FishCatalog.rollBiteDelay(speciesOrKey, rng)
	local species = FishCatalog.Resolve(speciesOrKey)
	if species == nil then
		return nil
	end
	local roll = nextRandom(rng)
	if roll == nil then
		return nil
	end
	return species.BiteMin + (species.BiteMax - species.BiteMin) * roll
end

--- Pure eligibility/modifier weight for a species given server-side context.
-- Returns 0 when the species is not eligible.
function FishCatalog.speciesWeight(speciesOrKey, zone, depth, baitKey, opts)
	local species = FishCatalog.Resolve(speciesOrKey)
	if species == nil or not isFiniteNumber(depth) then
		return 0
	end
	if opts ~= nil and opts.AllowCave and zone == "Cave" then
		-- no cave species are defined; eligibility falls through to habitat check
	end
	local habitat = species.Habitat
	local inHabitat = false
	for _, zoneKey in ipairs(habitat) do
		if zoneKey == zone then
			inHabitat = true
			break
		end
	end
	if not inHabitat then
		return 0
	end
	if depth < species.DepthMin or depth > species.DepthMax then
		return 0
	end

	local weight = species.BaseWeight or 1
	if species.ZoneBias ~= nil and species.ZoneBias[zone] ~= nil then
		weight *= species.ZoneBias[zone]
	end
	if type(baitKey) == "string" and species.BaitAffinity ~= nil and species.BaitAffinity[baitKey] ~= nil then
		weight *= species.BaitAffinity[baitKey]
	end
	if opts ~= nil then
		if opts.LanternReef == true then
			local reefBonus = opts.ReefSpeciesBonus
			if type(reefBonus) == "table" and reefBonus[species.Key] ~= nil then
				local mult = tonumber(reefBonus[species.Key])
				if mult ~= nil and mult >= 0 and isFiniteNumber(mult) then
					weight *= mult
				end
			end
		end
		local weatherTable = WEATHER_MODIFIERS[opts.Weather]
		if weatherTable ~= nil and weatherTable[species.Key] ~= nil then
			weight *= weatherTable[species.Key]
		end
		local timeTable = TIME_MODIFIERS[opts.TimeOfDay]
		if timeTable ~= nil and timeTable[species.Key] ~= nil then
			weight *= timeTable[species.Key]
		end
		if opts.FishShoal == true and SHOAL_MODIFIERS[species.Key] ~= nil then
			weight *= SHOAL_MODIFIERS[species.Key]
		end
	end
	if weight < 0 or not isFiniteNumber(weight) then
		return 0
	end
	return weight
end

--- Deterministically pick an eligible species for the given server-side zone,
-- depth and bait. rng is a function returning [0,1) or a Random-like object
-- with :Next(). opts may carry { Weather, TimeOfDay }.
-- Returns (speciesRecord, totalWeight) or (nil, 0) when nothing is eligible.
-- The signature deliberately has no client payload/species argument.
function FishCatalog.selectEligibleSpecies(zone, depth, baitKey, rng, opts)
	if FishingConfig == nil or not FishingConfig.isValidZone(zone) then
		return nil, 0
	end
	if not isFiniteNumber(depth) then
		return nil, 0
	end
	local zoneCfg = FishingConfig.Zones[zone]
	if depth < zoneCfg.MinDepth or depth > zoneCfg.MaxDepth then
		return nil, 0
	end
	local roll = nextRandom(rng)
	if roll == nil then
		return nil, 0
	end

	local totalWeight = 0
	local weights = table.create(#SPECIES_ORDER, 0)
	for index, key in ipairs(SPECIES_ORDER) do
		local weight = FishCatalog.speciesWeight(SPECIES[key], zone, depth, baitKey, opts)
		weights[index] = weight
		totalWeight += weight
	end
	if totalWeight <= 0 or not isFiniteNumber(totalWeight) then
		return nil, 0
	end

	local target = roll * totalWeight
	local cumulative = 0
	local chosenIndex = #SPECIES_ORDER
	for index, weight in ipairs(weights) do
		cumulative += weight
		if target < cumulative then
			chosenIndex = index
			break
		end
	end
	return SPECIES[SPECIES_ORDER[chosenIndex]], totalWeight
end

return FishCatalog
