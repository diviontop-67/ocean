--!nonstrict
--[[
FishingInventory - pure schema-Version-1 fishing inventory transforms.

No DataStore or Instance access: FishingService owns persistence
(DataStore "TempestTideFishing_v1" + UpdateAsync pcall) and calls these pure
helpers to migrate/validate/sanitize saved data and to apply catch/bait/rod
changes as immutable transforms.

Inventory schema (Version = 1):
{
  Version = 1,
  Catches = {
    { CatchId, Species, DisplayName, Rarity, Weight, Quality?, Rod?, Bait?, CaughtAt },
  }, -- bounded to Limits.MaxInventoryItems (60)
  Best = { [SpeciesKey] = { Weight, CatchId, CaughtAt } },
  Baits = { Worm = n, Herring = n, Squid = n }, -- non-negative integers
  RodsOwned = { Basic = true, Reinforced = bool, Stormbound = bool },
  EquippedRod = "Basic",
  EquippedBait = "Worm",
  Stats = { TotalCatches = n, TotalWeight = n },
}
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
local FishCatalog = requireSibling("FishCatalog")
local FishingMath = requireSibling("FishingMath")

local FishingInventory = {}

local VERSION = (FishingConfig and FishingConfig.Version) or 1
local MAX_BAIT_STACK = 999

local function isFiniteNumber(v)
	return type(v) == "number" and v == v and v ~= math.huge and v ~= -math.huge
end

local function roundWeight(weight)
	if not isFiniteNumber(weight) then
		return 0
	end
	return math.floor(weight * 100 + 0.5) / 100
end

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

--- Generate a CatchId. Deterministic when rng + now are supplied; falls back
-- to os.time/clock when omitted. Format: C_<base36 ms>_<hex>.
function FishingInventory.generateCatchId(rng, now)
	local millis
	if isFiniteNumber(now) then
		millis = math.floor(now * 1000)
	else
		local clock = (os and os.clock) and os.clock() or 0
		millis = math.floor(((os and os.time and os.time()) or 0) * 1000 + clock * 1000) % 4294967296
	end
	local roll = nextRandom(rng)
	local randomPart
	if roll ~= nil then
		randomPart = math.floor(roll * 0xFFFFFF + 0.5)
	else
		local clock = (os and os.clock) and os.clock() or 0
		randomPart = math.floor((clock * 1000003) % 0xFFFFFF)
	end
	millis = math.max(0, millis)
	local id = string.format("C_%x_%06x", millis, randomPart)
	if #id > ((FishingConfig and FishingConfig.Limits.MaxCatchIdLength) or 48) then
		id = string.sub(id, 1, 48)
	end
	return id
end

--- True when value looks like a persisted CatchId (delegates to FishingMath).
function FishingInventory.isValidCatchId(value)
	if FishingMath ~= nil and FishingMath.isValidCatchId ~= nil then
		return FishingMath.isValidCatchId(value)
	end
	return type(value) == "string" and #value >= 6 and #value <= 48 and string.match(value, "^[%w_%-]+$") ~= nil
end

--- Fresh default inventory for a new profile.
function FishingInventory.createDefault()
	local baits = {}
	for _, baitKey in ipairs(FishingConfig.BaitOrder) do
		local starter = FishingConfig.StarterBaits and FishingConfig.StarterBaits[baitKey] or 0
		baits[baitKey] = math.max(0, math.floor(isFiniteNumber(starter) and starter or 0))
	end
	local rodsOwned = {}
	for _, rodKey in ipairs(FishingConfig.RodOrder) do
		rodsOwned[rodKey] = rodKey == "Basic"
	end
	return {
		Version = VERSION,
		Catches = {},
		Best = {},
		Baits = baits,
		RodsOwned = rodsOwned,
		EquippedRod = "Basic",
		EquippedBait = "Worm",
		Stats = {
			TotalCatches = 0,
			TotalWeight = 0,
		},
	}
end

--- Structural validation for the current schema. Returns (ok, reason).
function FishingInventory.validate(data)
	if FishingMath ~= nil and FishingMath.validateInventory ~= nil then
		return FishingMath.validateInventory(data, nil, FishCatalog)
	end
	return false, "validator_unavailable"
end

--- Normalize one catch entry to a clean record, or nil when invalid.
-- Never trusts extra fields; DisplayName/Rarity come from the catalog.
function FishingInventory.sanitizeCatch(entry)
	if type(entry) ~= "table" then
		return nil
	end
	if not FishingInventory.isValidCatchId(entry.CatchId) then
		return nil
	end
	local species = FishCatalog.Get(entry.Species)
	if species == nil then
		return nil
	end
	local maxWeight = (FishingConfig.Limits.MaxWeightKg or 50)
	local weight = entry.Weight
	if not isFiniteNumber(weight) or weight <= 0 or weight > maxWeight then
		return nil
	end
	local roundedWeight = roundWeight(weight)
	if roundedWeight <= 0 or roundedWeight > maxWeight then
		return nil
	end
	local caughtAt = entry.CaughtAt
	if not isFiniteNumber(caughtAt) or caughtAt < 0 then
		return nil
	end
	local quality = entry.Quality
	if quality ~= nil and type(quality) ~= "string" then
		quality = nil
	end
	if quality ~= nil and #quality > 24 then
		quality = string.sub(quality, 1, 24)
	end
	local rod = entry.Rod
	if rod ~= nil and not FishingConfig.isValidRod(rod) then
		rod = nil
	end
	local bait = entry.Bait
	if bait ~= nil and not FishingConfig.isValidBait(bait) then
		bait = nil
	end
	local clean = {
		CatchId = entry.CatchId,
		Species = species.Key,
		DisplayName = species.DisplayName,
		Rarity = species.Rarity,
		Weight = roundedWeight,
		CaughtAt = caughtAt,
	}
	if quality ~= nil then
		clean.Quality = quality
	end
	if rod ~= nil then
		clean.Rod = rod
	end
	if bait ~= nil then
		clean.Bait = bait
	end
	return clean
end

local function recomputeDerived(inv, existingBest)
	local best = {}
	if type(existingBest) == "table" then
		for speciesKey, record in pairs(existingBest) do
			local species = FishCatalog.Get(speciesKey)
			if species ~= nil and type(record) == "table" then
				local weight = record.Weight
				if isFiniteNumber(weight) and weight > 0 and weight <= (FishingConfig.Limits.MaxWeightKg or 50) then
					best[speciesKey] = {
						Weight = roundWeight(weight),
						CatchId = FishingInventory.isValidCatchId(record.CatchId) and record.CatchId or "",
						CaughtAt = isFiniteNumber(record.CaughtAt) and record.CaughtAt or 0,
					}
				end
			end
		end
	end
	local totalWeight = 0
	for _, entry in ipairs(inv.Catches) do
		totalWeight += entry.Weight
		local current = best[entry.Species]
		if current == nil or entry.Weight > current.Weight then
			best[entry.Species] = {
				Weight = entry.Weight,
				CatchId = entry.CatchId,
				CaughtAt = entry.CaughtAt,
			}
		end
	end
	inv.Best = best
	inv.Stats = {
		TotalCatches = #inv.Catches,
		TotalWeight = roundWeight(totalWeight),
	}
	return inv
end

--- Defensive sanitize: drops invalid catches/baits/rods, enforces bounds,
-- recomputes Best/Stats from the retained catches. Always returns a valid
-- Version-1 inventory. Never errors on malformed input.
function FishingInventory.sanitize(data)
	if type(data) ~= "table" then
		return FishingInventory.createDefault()
	end
	local maxItems = FishingConfig.Limits.MaxInventoryItems or 60
	local out = {
		Version = VERSION,
		Catches = {},
		Best = {},
		Baits = {},
		RodsOwned = {},
		EquippedRod = "Basic",
		EquippedBait = "Worm",
		Stats = { TotalCatches = 0, TotalWeight = 0 },
	}

	local seenIds = {}
	local rawCatches = data.Catches
	if type(rawCatches) == "table" then
		for _, entry in ipairs(rawCatches) do
			if #out.Catches >= maxItems then
				break
			end
			local clean = FishingInventory.sanitizeCatch(entry)
			if clean ~= nil and not seenIds[clean.CatchId] then
				seenIds[clean.CatchId] = true
				table.insert(out.Catches, clean)
			end
		end
	end

	for _, baitKey in ipairs(FishingConfig.BaitOrder) do
		local count = 0
		if type(data.Baits) == "table" and isFiniteNumber(data.Baits[baitKey]) then
			count = math.floor(math.clamp(data.Baits[baitKey], 0, MAX_BAIT_STACK))
		end
		out.Baits[baitKey] = count
	end

	if type(data.RodsOwned) == "table" then
		for _, rodKey in ipairs(FishingConfig.RodOrder) do
			if data.RodsOwned[rodKey] == true then
				out.RodsOwned[rodKey] = true
			elseif data.RodsOwned[rodKey] ~= nil then
				out.RodsOwned[rodKey] = false
			else
				out.RodsOwned[rodKey] = rodKey == "Basic"
			end
		end
	else
		for _, rodKey in ipairs(FishingConfig.RodOrder) do
			out.RodsOwned[rodKey] = rodKey == "Basic"
		end
	end
	-- The starter rod is always owned, even if saved data says otherwise.
	out.RodsOwned.Basic = true
	if data.EquippedRod ~= nil and FishingConfig.isValidRod(data.EquippedRod) and out.RodsOwned[data.EquippedRod] == true then
		out.EquippedRod = data.EquippedRod
	end
	if data.EquippedBait ~= nil and FishingConfig.isValidBait(data.EquippedBait) then
		out.EquippedBait = data.EquippedBait
	end
	return recomputeDerived(out, data.Best)
end

--- Migrate any legacy/partial saved table to the current schema. Handles:
-- nil/non-table -> default; bare array of catches; Version 0/nil with
-- Inventory/Catches/Items and Bait/Baits/Rods fields.
function FishingInventory.migrate(data)
	if type(data) ~= "table" then
		return FishingInventory.createDefault()
	end
	if data.Version == VERSION and type(data.Catches) == "table" then
		return FishingInventory.sanitize(data)
	end
	local legacy = {
		Catches = {},
		Best = {},
		Baits = {},
		RodsOwned = {},
		EquippedRod = data.EquippedRod,
		EquippedBait = data.EquippedBait,
	}
	local sourceCatches = data.Catches or data.Inventory or data.Items
	if type(sourceCatches) ~= "table" then
		-- bare array of catches
		sourceCatches = data
	end
	for _, entry in ipairs(sourceCatches) do
		local catch = entry
		if type(entry) == "table" and entry.Species == nil then
			catch = {
				CatchId = entry.CatchId or entry.Id or entry.id,
				Species = entry.SpeciesKey or entry.species or entry.Fish,
				Weight = entry.Weight or entry.weight,
				CaughtAt = entry.CaughtAt or entry.caughtAt or entry.Timestamp or 0,
				Quality = entry.Quality or entry.quality,
				Rod = entry.Rod or entry.rod,
				Bait = entry.Bait or entry.bait,
			}
		end
		if type(catch) == "table" and catch.CatchId == nil and catch.Species ~= nil and isFiniteNumber(catch.Weight) then
			local caughtAt = isFiniteNumber(catch.CaughtAt) and catch.CaughtAt or 0
			local generated = FishingInventory.generateCatchId(nil, caughtAt)
			catch = {
				CatchId = generated .. string.format("_%03d", #legacy.Catches + 1),
				Species = catch.Species,
				Weight = catch.Weight,
				CaughtAt = caughtAt,
				Quality = catch.Quality,
				Rod = catch.Rod,
				Bait = catch.Bait,
			}
		end
		table.insert(legacy.Catches, catch)
	end
	local sourceBest = data.Best or data.Records or data.BestCatches
	if type(sourceBest) == "table" then
		legacy.Best = sourceBest
	end
	local sourceBaits = data.Baits or data.Bait or data.BaitInventory
	if type(sourceBaits) == "table" then
		legacy.Baits = sourceBaits
	end
	local sourceRods = data.RodsOwned or data.Rods or data.OwnedRods
	if type(sourceRods) == "table" then
		for key, value in pairs(sourceRods) do
			legacy.RodsOwned[key] = value == true
		end
	end
	return FishingInventory.sanitize(legacy)
end

--- Server entry point for decoded saved data (DataStore JSON decoded to a
-- table or nil). Always returns a valid inventory.
function FishingInventory.deserialize(raw)
	if type(raw) == "table" then
		return FishingInventory.migrate(raw)
	end
	return FishingInventory.createDefault()
end

--- Pure: return a new inventory with Best updated when `catch` beats the
-- stored best for its species. Does not mutate `inv` or `catch`.
function FishingInventory.recordBest(inv, catch)
	local base = FishingInventory.sanitize(inv)
	if type(catch) ~= "table" then
		return base
	end
	local species = FishCatalog.Get(catch.Species)
	local weight = catch.Weight
	if species == nil or not isFiniteNumber(weight) or weight <= 0 then
		return base
	end
	if weight > (FishingConfig.Limits.MaxWeightKg or 50) then
		return base
	end
	local current = base.Best[species.Key]
	if current == nil or weight > current.Weight then
		base.Best[species.Key] = {
			Weight = roundWeight(weight),
			CatchId = FishingInventory.isValidCatchId(catch.CatchId) and catch.CatchId or "",
			CaughtAt = isFiniteNumber(catch.CaughtAt) and catch.CaughtAt or 0,
		}
		base.Stats.TotalCatches = #base.Catches
	end
	return base
end

--- Pure: validate + append a catch. Returns (newInventory, ok, reason, cleanCatch).
-- Rejects invalid species/weight/id, duplicate CatchId (idempotent retries),
-- and full inventories (<= Limits.MaxInventoryItems). Recomputes Best/Stats.
function FishingInventory.addCatch(inv, catch)
	local base = FishingInventory.sanitize(inv)
	local maxItems = FishingConfig.Limits.MaxInventoryItems or 60
	if type(catch) ~= "table" then
		return base, false, "catch_not_table"
	end
	if not FishingInventory.isValidCatchId(catch.CatchId) then
		return base, false, "invalid_catch_id"
	end
	for _, existing in ipairs(base.Catches) do
		if existing.CatchId == catch.CatchId then
			return base, false, "duplicate_catch_id"
		end
	end
	local clean = FishingInventory.sanitizeCatch(catch)
	if clean == nil then
		if FishCatalog.Get(catch.Species) == nil then
			return base, false, "invalid_species"
		end
		if not isFiniteNumber(catch.Weight) or catch.Weight <= 0 then
			return base, false, "invalid_weight"
		end
		if not isFiniteNumber(catch.CaughtAt) or catch.CaughtAt < 0 then
			return base, false, "invalid_caught_at"
		end
		return base, false, "invalid_catch"
	end
	if #base.Catches >= maxItems then
		return base, false, "inventory_full"
	end
	table.insert(base.Catches, clean)
	recomputeDerived(base, base.Best)
	-- preserve computed record for Best even if catch weight rounds
	local current = base.Best[clean.Species]
	if current == nil or clean.Weight > current.Weight then
		base.Best[clean.Species] = {
			Weight = clean.Weight,
			CatchId = clean.CatchId,
			CaughtAt = clean.CaughtAt,
		}
	end
	return base, true, "ok", clean
end

FishingInventory.grantCatch = FishingInventory.addCatch

--- Pure: count of a bait key in the inventory (0 for invalid keys).
function FishingInventory.getBaitCount(inv, baitKey)
	if type(inv) ~= "table" or type(inv.Baits) ~= "table" or not FishingConfig.isValidBait(baitKey) then
		return 0
	end
	local count = inv.Baits[baitKey]
	if not isFiniteNumber(count) or count < 0 then
		return 0
	end
	return math.floor(count)
end

--- Pure: add bait. Returns (newInventory, ok, reason).
function FishingInventory.addBait(inv, baitKey, count)
	local base = FishingInventory.sanitize(inv)
	if not FishingConfig.isValidBait(baitKey) then
		return base, false, "invalid_bait"
	end
	if not isFiniteNumber(count) or count <= 0 then
		return base, false, "invalid_count"
	end
	local amount = math.floor(count)
	if amount <= 0 then
		return base, false, "invalid_count"
	end
	base.Baits[baitKey] = math.min(MAX_BAIT_STACK, FishingInventory.getBaitCount(base, baitKey) + amount)
	return base, true, "ok"
end

--- Pure: consume bait (default 1). Returns (newInventory, ok, reason).
function FishingInventory.consumeBait(inv, baitKey, count)
	local base = FishingInventory.sanitize(inv)
	if not FishingConfig.isValidBait(baitKey) then
		return base, false, "invalid_bait"
	end
	local amount = 1
	if count ~= nil then
		if not isFiniteNumber(count) or count <= 0 then
			return base, false, "invalid_count"
		end
		amount = math.floor(count)
		if amount <= 0 then
			return base, false, "invalid_count"
		end
	end
	local have = FishingInventory.getBaitCount(base, baitKey)
	if have < amount then
		return base, false, "insufficient_bait"
	end
	base.Baits[baitKey] = have - amount
	return base, true, "ok"
end

function FishingInventory.ownsRod(inv, rodKey)
	if type(inv) ~= "table" or type(inv.RodsOwned) ~= "table" or not FishingConfig.isValidRod(rodKey) then
		return false
	end
	return inv.RodsOwned[rodKey] == true
end

--- Pure: equip an owned rod. Returns (newInventory, ok, reason).
function FishingInventory.equipRod(inv, rodKey)
	local base = FishingInventory.sanitize(inv)
	if not FishingConfig.isValidRod(rodKey) then
		return base, false, "invalid_rod"
	end
	if base.RodsOwned[rodKey] ~= true then
		return base, false, "rod_not_owned"
	end
	base.EquippedRod = rodKey
	return base, true, "ok"
end

--- Pure: equip a bait that the player currently has in stock.
-- Returns (newInventory, ok, reason).
function FishingInventory.equipBait(inv, baitKey)
	local base = FishingInventory.sanitize(inv)
	if not FishingConfig.isValidBait(baitKey) then
		return base, false, "invalid_bait"
	end
	if FishingInventory.getBaitCount(base, baitKey) <= 0 then
		return base, false, "no_bait_available"
	end
	base.EquippedBait = baitKey
	return base, true, "ok"
end

--- Pure: grant rod ownership (e.g. reward/unlock). Returns (newInventory, ok, reason).
function FishingInventory.grantRod(inv, rodKey)
	local base = FishingInventory.sanitize(inv)
	if not FishingConfig.isValidRod(rodKey) then
		return base, false, "invalid_rod"
	end
	base.RodsOwned[rodKey] = true
	return base, true, "ok"
end

function FishingInventory.readCatch(inv, catchId)
	if type(inv) ~= "table" or type(inv.Catches) ~= "table" or type(catchId) ~= "string" then
		return nil
	end
	for _, entry in ipairs(inv.Catches) do
		if entry.CatchId == catchId then
			return entry
		end
	end
	return nil
end

--- Returns a shallow copy of the catch list (callers may sort/filter it).
function FishingInventory.listCatches(inv)
	local out = {}
	if type(inv) ~= "table" or type(inv.Catches) ~= "table" then
		return out
	end
	for index, entry in ipairs(inv.Catches) do
		out[index] = entry
	end
	return out
end

function FishingInventory.getBest(inv, speciesKey)
	if type(inv) ~= "table" or type(inv.Best) ~= "table" then
		return nil
	end
	return inv.Best[speciesKey]
end

return FishingInventory
