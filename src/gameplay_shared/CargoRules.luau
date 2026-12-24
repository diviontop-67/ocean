--!strict
--[[
CargoRules - pure shared voyage cargo manifest math. Server CargoService wraps
one instance per voyage session; tests can exercise this module directly.
]]

local function requireSibling(name: string): any
	if script ~= nil and script.Parent ~= nil then
		local ok, mod = pcall(function()
			return require(script.Parent:FindFirstChild(name))
		end)
		if ok and mod ~= nil then
			return mod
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
	if ok3 then
		return mod3
	end
	return nil
end

local ItemCatalog = requireSibling("ItemCatalog")

local CargoRules = {}
CargoRules.__index = CargoRules

local FALLBACK_ITEMS = {
	ScrapWood = { UnitWeight = 4, UnitMarks = 8 },
	ScrapMetal = { UnitWeight = 5, UnitMarks = 15 },
	OldRope = { UnitWeight = 2, UnitMarks = 6 },
	RecoveredCompass = { UnitWeight = 1, UnitMarks = 22 },
	SilverRelic = { UnitWeight = 1, UnitMarks = 40 },
	CaptainLogPage = { UnitWeight = 1, UnitMarks = 18 },
	TradeGoods = { UnitWeight = 8, UnitMarks = 28 },
	RareRelic = { UnitWeight = 1, UnitMarks = 40 },
}

local function itemsTable(): { [string]: any }
	if type(ItemCatalog) == "table" and type(ItemCatalog.Items) == "table" then
		return ItemCatalog.Items
	end
	return FALLBACK_ITEMS
end

function CargoRules.New(maxUnits: number?)
	local cap = math.max(1, math.floor(tonumber(maxUnits) or 100))
	return setmetatable({
		MaxUnits = cap,
		UsedUnits = 0,
		Items = {},
		Banked = false,
		BankedMarks = 0,
	}, CargoRules)
end

function CargoRules.ItemSpec(itemId: string): any
	return itemsTable()[itemId]
end

function CargoRules.Add(self: any, itemId: string, count: number): (boolean, string?)
	local spec = CargoRules.ItemSpec(itemId)
	local n = math.floor(tonumber(count) or 0)
	if spec == nil or n <= 0 or self.Banked then
		return false, "InvalidItem"
	end
	local weight = math.max(0, tonumber(spec.UnitWeight) or 0) * n
	if self.UsedUnits + weight > self.MaxUnits then
		return false, "CargoFull"
	end
	self.Items[itemId] = (self.Items[itemId] or 0) + n
	self.UsedUnits += weight
	return true, nil
end

function CargoRules.AddItems(self: any, items: { [string]: number }): (boolean, string?)
	if type(items) ~= "table" then
		return false, "InvalidItems"
	end
	local pending: { [string]: number } = {}
	local totalWeight = 0
	for itemId, rawCount in pairs(items) do
		local spec = CargoRules.ItemSpec(itemId)
		local count = math.floor(tonumber(rawCount) or 0)
		if spec == nil or count <= 0 then
			return false, "InvalidItem"
		end
		totalWeight += math.max(0, tonumber(spec.UnitWeight) or 0) * count
		pending[itemId] = count
	end
	if self.Banked or self.UsedUnits + totalWeight > self.MaxUnits then
		return false, "CargoFull"
	end
	for itemId, count in pairs(pending) do
		self.Items[itemId] = (self.Items[itemId] or 0) + count
	end
	self.UsedUnits += totalWeight
	return true, nil
end

function CargoRules.GetSummary(self: any)
	local marks = 0
	for itemId, count in pairs(self.Items) do
		local spec = CargoRules.ItemSpec(itemId)
		if spec ~= nil then
			marks += math.max(0, tonumber(spec.UnitMarks) or 0) * (tonumber(count) or 0)
		end
	end
	local summaryItems = {}
	for itemId, count in pairs(self.Items) do
		summaryItems[itemId] = count
	end
	return {
		UsedUnits = self.UsedUnits,
		MaxUnits = self.MaxUnits,
		EstimatedMarks = marks,
		Items = summaryItems,
		Banked = self.Banked,
	}
end

function CargoRules.CalculateBankedRewards(self: any)
	local summary = CargoRules.GetSummary(self)
	return {
		Marks = summary.EstimatedMarks,
		CaptainXP = math.floor(summary.EstimatedMarks / 25),
	}
end

function CargoRules.Bank(self: any): (boolean, number)
	if self.Banked then
		return false, 0
	end
	local summary = CargoRules.GetSummary(self)
	self.Banked = true
	self.BankedMarks = summary.EstimatedMarks
	self.Items = {}
	self.UsedUnits = 0
	return true, summary.EstimatedMarks
end

function CargoRules.Lose(self: any): boolean
	if self.Banked then
		return false
	end
	self.Banked = true
	self.Items = {}
	self.UsedUnits = 0
	self.BankedMarks = 0
	return true
end

return table.freeze(CargoRules)
