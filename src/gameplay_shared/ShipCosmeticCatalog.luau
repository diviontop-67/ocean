--!strict
--[[
ShipCosmeticCatalog - display-only cosmetic definitions for the ship, lantern,
chart and captain title. Every cosmetic belongs to exactly one equip slot and
is earned permanently through a rank or an achievement. Pure data plus
validation and equip-slot helpers; no Services and no live state.
]]

local Slots = {
	SailTrim = { Id = "SailTrim", DisplayName = "Sail Trim" },
	HullStripe = { Id = "HullStripe", DisplayName = "Hull Stripe" },
	Pennant = { Id = "Pennant", DisplayName = "Pennant" },
	LanternTint = { Id = "LanternTint", DisplayName = "Lantern Tint" },
	ChartStamp = { Id = "ChartStamp", DisplayName = "Chart Stamp" },
	CaptainTitle = { Id = "CaptainTitle", DisplayName = "Captain Title" },
}

local SlotOrder = {
	"SailTrim",
	"HullStripe",
	"Pennant",
	"LanternTint",
	"ChartStamp",
	"CaptainTitle",
}

local RarityDisplay = {
	Common = { Id = "Common", DisplayName = "Common", Color = "Neutral" },
	Uncommon = { Id = "Uncommon", DisplayName = "Uncommon", Color = "Good" },
	Rare = { Id = "Rare", DisplayName = "Rare", Color = "Action" },
	Epic = { Id = "Epic", DisplayName = "Epic", Color = "Highlight" },
	Legendary = { Id = "Legendary", DisplayName = "Legendary", Color = "Warning" },
}

local RarityOrder = { "Common", "Uncommon", "Rare", "Epic", "Legendary" }

local UnlockTypes = {
	Rank = true,
	Achievement = true,
}

local AchievementKeys = {
	VoyagesReturned = true,
	VoyagesCompleted = true,
	FishCaught = true,
	MonstersDefeated = true,
	BrokenFleetDiscovered = true,
	LanternHouseDiscovered = true,
}

local MaxRank = 10
local MaxAssetKeyLength = 80
local MaxIdLength = 48

local Cosmetics = {
	SailTrim_WeatheredCanvas = {
		Id = "SailTrim_WeatheredCanvas",
		Slot = "SailTrim",
		DisplayName = "Weathered Canvas",
		Description = "Plain patched canvas for a working ship.",
		Rarity = "Common",
		AssetKey = "cosmetics/sail_trim/weathered_canvas",
		IconKey = "cosmetics/icons/sail_trim_weathered_canvas",
		Unlock = { Type = "Rank", Rank = 1 },
	},
	SailTrim_Stormwoven = {
		Id = "SailTrim_Stormwoven",
		Slot = "SailTrim",
		DisplayName = "Stormwoven Trim",
		Description = "Dark blue cloth bound along the leech.",
		Rarity = "Rare",
		AssetKey = "cosmetics/sail_trim/stormwoven",
		IconKey = "cosmetics/icons/sail_trim_stormwoven",
		Unlock = { Type = "Rank", Rank = 4 },
	},
	HullStripe_CopperWake = {
		Id = "HullStripe_CopperWake",
		Slot = "HullStripe",
		DisplayName = "Copper Wake",
		Description = "A warm copper line along the hull strakes.",
		Rarity = "Uncommon",
		AssetKey = "cosmetics/hull_stripe/copper_wake",
		IconKey = "cosmetics/icons/hull_stripe_copper_wake",
		Unlock = { Type = "Rank", Rank = 2 },
	},
	HullStripe_AbyssalBlack = {
		Id = "HullStripe_AbyssalBlack",
		Slot = "HullStripe",
		DisplayName = "Abyssal Black",
		Description = "Pitch-dark paint earned by facing a monster.",
		Rarity = "Epic",
		AssetKey = "cosmetics/hull_stripe/abyssal_black",
		IconKey = "cosmetics/icons/hull_stripe_abyssal_black",
		Unlock = { Type = "Achievement", Key = "MonstersDefeated", Count = 1 },
	},
	Pennant_FirstVoyage = {
		Id = "Pennant_FirstVoyage",
		Slot = "Pennant",
		DisplayName = "First Voyage Pennant",
		Description = "A small pennant flown after the first safe return.",
		Rarity = "Uncommon",
		AssetKey = "cosmetics/pennant/first_voyage",
		Unlock = { Type = "Achievement", Key = "VoyagesReturned", Count = 1 },
	},
	Pennant_StormSkip = {
		Id = "Pennant_StormSkip",
		Slot = "Pennant",
		DisplayName = "Storm Skipper Pennant",
		Description = "A forked pennant for crews that weather the squalls.",
		Rarity = "Rare",
		AssetKey = "cosmetics/pennant/storm_skip",
		Unlock = { Type = "Rank", Rank = 5 },
	},
	LanternTint_AmberWatch = {
		Id = "LanternTint_AmberWatch",
		Slot = "LanternTint",
		DisplayName = "Amber Watch",
		Description = "Warm amber glass for the deck lanterns.",
		Rarity = "Uncommon",
		AssetKey = "cosmetics/lantern_tint/amber_watch",
		IconKey = "cosmetics/icons/lantern_tint_amber_watch",
		Unlock = { Type = "Rank", Rank = 3 },
	},
	LanternTint_LanternGreen = {
		Id = "LanternTint_LanternGreen",
		Slot = "LanternTint",
		DisplayName = "Lantern House Green",
		Description = "Sea-green glass matching the old Lantern House.",
		Rarity = "Rare",
		AssetKey = "cosmetics/lantern_tint/lantern_green",
		IconKey = "cosmetics/icons/lantern_tint_lantern_green",
		Unlock = { Type = "Achievement", Key = "LanternHouseDiscovered", Count = 1 },
	},
	ChartStamp_FleetCartographer = {
		Id = "ChartStamp_FleetCartographer",
		Slot = "ChartStamp",
		DisplayName = "Fleet Cartographer",
		Description = "A chart stamp awarded for charting the Broken Fleet.",
		Rarity = "Rare",
		AssetKey = "cosmetics/chart_stamp/fleet_cartographer",
		IconKey = "cosmetics/icons/chart_stamp_fleet_cartographer",
		Unlock = { Type = "Achievement", Key = "BrokenFleetDiscovered", Count = 1 },
	},
	ChartStamp_TempestRoute = {
		Id = "ChartStamp_TempestRoute",
		Slot = "ChartStamp",
		DisplayName = "Tempest Route",
		Description = "An ornate stamp for a well-travelled captain.",
		Rarity = "Epic",
		AssetKey = "cosmetics/chart_stamp/tempest_route",
		Unlock = { Type = "Rank", Rank = 7 },
	},
	CaptainTitle_OldSalt = {
		Id = "CaptainTitle_OldSalt",
		Slot = "CaptainTitle",
		DisplayName = "Old Salt",
		Description = "A modest title for a captain still learning the sea.",
		Rarity = "Common",
		AssetKey = "cosmetics/captain_title/old_salt",
		Unlock = { Type = "Rank", Rank = 1 },
	},
	CaptainTitle_StormSkipper = {
		Id = "CaptainTitle_StormSkipper",
		Slot = "CaptainTitle",
		DisplayName = "Storm Skipper",
		Description = "A title for captains who cross the squall line.",
		Rarity = "Epic",
		AssetKey = "cosmetics/captain_title/storm_skipper",
		Unlock = { Type = "Rank", Rank = 7 },
	},
	CaptainTitle_MasterMariner = {
		Id = "CaptainTitle_MasterMariner",
		Slot = "CaptainTitle",
		DisplayName = "Master Mariner",
		Description = "The highest seafaring title shown on the roster.",
		Rarity = "Legendary",
		AssetKey = "cosmetics/captain_title/master_mariner",
		Unlock = { Type = "Rank", Rank = 8 },
	},
}

local CosmeticOrder = {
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

for _, slot in pairs(Slots) do
	table.freeze(slot)
end
for _, rarity in pairs(RarityDisplay) do
	table.freeze(rarity)
end
for _, cosmetic in pairs(Cosmetics) do
	table.freeze(cosmetic.Unlock)
	table.freeze(cosmetic)
end

local Catalog = {}

Catalog.Slots = table.freeze(Slots)
Catalog.SlotOrder = table.freeze(SlotOrder)
Catalog.Rarities = table.freeze(RarityDisplay)
Catalog.RarityOrder = table.freeze(RarityOrder)
Catalog.UnlockTypes = table.freeze(UnlockTypes)
Catalog.AchievementKeys = table.freeze(AchievementKeys)
Catalog.Cosmetics = table.freeze(Cosmetics)
Catalog.Order = table.freeze(CosmeticOrder)
Catalog.MaxRank = MaxRank
Catalog.MaxAssetKeyLength = MaxAssetKeyLength
Catalog.MaxIdLength = MaxIdLength

local function isFiniteInteger(value: any): boolean
	return type(value) == "number" and value == value and value ~= math.huge and value ~= -math.huge and value == math.floor(value)
end

function Catalog.IsValidId(cosmeticId: any): boolean
	return type(cosmeticId) == "string" and Cosmetics[cosmeticId] ~= nil
end

function Catalog.Get(cosmeticId: string)
	if type(cosmeticId) ~= "string" then
		return nil
	end
	return Cosmetics[cosmeticId]
end

function Catalog.IsValidSlot(slot: any): boolean
	return type(slot) == "string" and Slots[slot] ~= nil
end

function Catalog.IsValidRarity(rarity: any): boolean
	return type(rarity) == "string" and RarityDisplay[rarity] ~= nil
end

function Catalog.IsValidUnlockType(unlockType: any): boolean
	return type(unlockType) == "string" and UnlockTypes[unlockType] == true
end

function Catalog.IsAchievementKey(key: any): boolean
	return type(key) == "string" and AchievementKeys[key] == true
end

function Catalog.GetBySlot(slot: string): { any }
	local matches = {}
	if not Catalog.IsValidSlot(slot) then
		return matches
	end
	for _, cosmeticId in ipairs(CosmeticOrder) do
		local cosmetic = Cosmetics[cosmeticId]
		if cosmetic ~= nil and cosmetic.Slot == slot then
			table.insert(matches, cosmetic)
		end
	end
	return matches
end

function Catalog.SanitizeContext(context: any): { Rank: number, Achievements: { [string]: number } }
	local out = { Rank = 1, Achievements = {} }
	if type(context) ~= "table" then
		return out
	end
	local rank = if isFiniteInteger(context.Rank) then math.clamp(context.Rank, 1, MaxRank) else 1
	out.Rank = rank
	if type(context.Achievements) == "table" then
		for key, count in pairs(context.Achievements) do
			if type(key) == "string" then
				local n = tonumber(count)
				if n ~= nil and n == n and n ~= math.huge and n ~= -math.huge then
					out.Achievements[key] = math.max(0, math.floor(n))
				end
			end
		end
	end
	return out
end

function Catalog.ValidateDefinition(definition: any): (boolean, string?)
	if type(definition) ~= "table" then
		return false, "Cosmetic definition must be a table."
	end
	if not Catalog.IsValidId(definition.Id) then
		return false, "Cosmetic Id is not registered: " .. tostring(definition.Id)
	end
	if not Catalog.IsValidSlot(definition.Slot) then
		return false, "Cosmetic Slot is invalid: " .. tostring(definition.Slot)
	end
	if type(definition.DisplayName) ~= "string" or #definition.DisplayName == 0 or #definition.DisplayName > 48 then
		return false, "Cosmetic DisplayName is missing or too long."
	end
	if type(definition.Description) ~= "string" or #definition.Description == 0 or #definition.Description > 160 then
		return false, "Cosmetic Description is missing or too long."
	end
	if not Catalog.IsValidRarity(definition.Rarity) then
		return false, "Cosmetic Rarity is invalid: " .. tostring(definition.Rarity)
	end
	if type(definition.AssetKey) ~= "string" or #definition.AssetKey == 0 or #definition.AssetKey > MaxAssetKeyLength then
		return false, "Cosmetic AssetKey is missing or too long."
	end
	if definition.IconKey ~= nil and (type(definition.IconKey) ~= "string" or #definition.IconKey == 0) then
		return false, "Cosmetic IconKey must be a non-empty string when present."
	end
	local unlock = definition.Unlock
	if type(unlock) ~= "table" then
		return false, "Cosmetic Unlock is required."
	end
	if not Catalog.IsValidUnlockType(unlock.Type) then
		return false, "Cosmetic Unlock Type is invalid: " .. tostring(unlock.Type)
	end
	if unlock.Type == "Rank" then
		if not isFiniteInteger(unlock.Rank) or unlock.Rank < 1 or unlock.Rank > MaxRank then
			return false, "Cosmetic Rank unlock must be an integer between 1 and " .. tostring(MaxRank)
		end
	elseif unlock.Type == "Achievement" then
		if not Catalog.IsAchievementKey(unlock.Key) then
			return false, "Cosmetic Achievement key is not allowlisted: " .. tostring(unlock.Key)
		end
		if not isFiniteInteger(unlock.Count) or unlock.Count < 1 then
			return false, "Cosmetic Achievement Count must be a positive integer."
		end
	end
	return true, nil
end

function Catalog.ValidateAll(): (boolean, { string })
	local errors = {}
	local seenAssets = {}
	local seenIcons = {}
	for _, cosmeticId in ipairs(CosmeticOrder) do
		local cosmetic = Cosmetics[cosmeticId]
		if cosmetic == nil then
			table.insert(errors, "Missing cosmetic definition: " .. cosmeticId)
		else
			local ok, reason = Catalog.ValidateDefinition(cosmetic)
			if not ok then
				table.insert(errors, tostring(reason))
			end
			if cosmetic.Id ~= cosmeticId then
				table.insert(errors, "Cosmetic key mismatch for " .. cosmeticId)
			end
			if type(cosmetic.AssetKey) == "string" then
				if seenAssets[cosmetic.AssetKey] then
					table.insert(errors, "Duplicate AssetKey: " .. cosmetic.AssetKey)
				end
				seenAssets[cosmetic.AssetKey] = true
			end
			if type(cosmetic.IconKey) == "string" then
				if seenIcons[cosmetic.IconKey] then
					table.insert(errors, "Duplicate IconKey: " .. cosmetic.IconKey)
				end
				seenIcons[cosmetic.IconKey] = true
			end
		end
	end
	return #errors == 0, errors
end

function Catalog.MeetsUnlockCondition(cosmeticId: string, context: any): boolean
	local cosmetic = Catalog.Get(cosmeticId)
	if cosmetic == nil then
		return false
	end
	local clean = Catalog.SanitizeContext(context)
	local unlock = cosmetic.Unlock
	if unlock.Type == "Rank" then
		return clean.Rank >= unlock.Rank
	end
	if unlock.Type == "Achievement" then
		local count = clean.Achievements[unlock.Key] or 0
		return count >= unlock.Count
	end
	return false
end

function Catalog.ValidateSlotBinding(slot: string, cosmeticId: string): (boolean, string?)
	if not Catalog.IsValidSlot(slot) then
		return false, "Unknown cosmetic slot: " .. tostring(slot)
	end
	local cosmetic = Catalog.Get(cosmeticId)
	if cosmetic == nil then
		return false, "Unknown cosmetic id: " .. tostring(cosmeticId)
	end
	if cosmetic.Slot ~= slot then
		return false, "Cosmetic " .. tostring(cosmeticId) .. " belongs to slot " .. tostring(cosmetic.Slot) .. ", not " .. tostring(slot)
	end
	return true, nil
end

function Catalog.CanEquip(slot: string, cosmeticId: string, context: any): (boolean, string?)
	local bindingOk, bindingReason = Catalog.ValidateSlotBinding(slot, cosmeticId)
	if not bindingOk then
		return false, bindingReason
	end
	if type(context) ~= "table" then
		return false, "Unlock context is required."
	end
	if not Catalog.MeetsUnlockCondition(cosmeticId, context) then
		return false, "Cosmetic is locked: " .. tostring(cosmeticId)
	end
	return true, nil
end

function Catalog.Equip(equipped: any, cosmeticId: string, context: any): (boolean, any)
	local cosmetic = Catalog.Get(cosmeticId)
	if cosmetic == nil then
		return false, "Unknown cosmetic id: " .. tostring(cosmeticId)
	end
	local slotOk, slotReason = Catalog.CanEquip(cosmetic.Slot, cosmeticId, context)
	if not slotOk then
		return false, slotReason
	end
	local nextEquipped = {}
	if equipped ~= nil then
		if type(equipped) ~= "table" then
			return false, "Equipped table must be a table."
		end
		for slot, id in pairs(equipped) do
			if Catalog.IsValidSlot(slot) and Catalog.IsValidId(id) then
				nextEquipped[slot] = id
			end
		end
	end
	nextEquipped[cosmetic.Slot] = cosmeticId
	return true, nextEquipped
end

function Catalog.NormalizeEquipped(equipped: any, context: any?): { [string]: string }
	local clean = {}
	if type(equipped) ~= "table" then
		return clean
	end
	for _, slot in ipairs(SlotOrder) do
		local cosmeticId = equipped[slot]
		if Catalog.ValidateSlotBinding(slot, cosmeticId) then
			if context == nil or Catalog.MeetsUnlockCondition(cosmeticId, context) then
				clean[slot] = cosmeticId
			end
		end
	end
	return clean
end

return table.freeze(Catalog)
