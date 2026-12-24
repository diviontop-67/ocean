--!strict
--[[
InventoryService - session-only personal raw/cooked fish inventory used by the
galley cooker and eating. Raw fish arrive from existing FishingService catch
events; cooked fish preserve rarity. Everything clears at voyage end.
]]

local Players: any = nil
pcall(function()
	Players = game:GetService("Players")
end)

local InventoryService = {}
InventoryService.__index = InventoryService

function InventoryService.new(ctx: any)
	local self = setmetatable({}, InventoryService)
	self.Ctx = ctx
	self.Raw = {}
	self.Cooked = {}
	self.NextItemId = 1
	self.SessionCaught = 0
	self.SessionCooked = 0
	-- Optional cooked-slot cap (nil = unlimited, the normal-play default).
	self.MaxCooked = nil
	return self
end

function InventoryService:GetSessionTotals()
	return { Caught = self.SessionCaught, Cooked = self.SessionCooked }
end

function InventoryService:_bucket(player: Player, cooked: boolean)
	local source = if cooked then self.Cooked else self.Raw
	local bucket = source[player]
	if bucket == nil then
		bucket = {}
		source[player] = bucket
	end
	return bucket
end

function InventoryService:_publish(player: Player)
	if player == nil or player.Parent ~= Players then
		return
	end
	local summary = self:Summary(player)
	pcall(function()
		player:SetAttribute("RawFishCount", #summary.Raw)
		player:SetAttribute("CookedFishCount", #summary.Cooked)
	end)
	if self.Ctx.Remotes ~= nil and self.Ctx.Remotes.InventoryUpdate ~= nil then
		pcall(function()
			self.Ctx.Remotes.InventoryUpdate:FireClient(player, summary)
		end)
	end
end

function InventoryService:Summary(player: Player)
	local raw, cooked = {}, {}
	for _, entry in ipairs(self.Raw[player] or {}) do
		table.insert(raw, table.clone(entry))
	end
	for _, entry in ipairs(self.Cooked[player] or {}) do
		table.insert(cooked, table.clone(entry))
	end
	return { Raw = raw, Cooked = cooked }
end

function InventoryService:AddRawFishFromCatch(userId: number, catch: any): boolean
	if type(userId) ~= "number" or type(catch) ~= "table" then
		return false
	end
	local player = Players:GetPlayerByUserId(userId)
	if player == nil or player.Parent ~= Players then
		return false
	end
	local bucket = self:_bucket(player, false)
	local catchId = tostring(catch.CatchId or "")
	if catchId ~= "" then
		for _, entry in ipairs(bucket) do
			if entry.CatchId == catchId then
				return false
			end
		end
	end
	self.NextItemId += 1
	local itemId = "fish_" .. tostring(userId) .. "_" .. tostring(self.NextItemId)
	local species = tostring(catch.Species or catch.SpeciesId or catch.Key or "Unknown")
	local displayName = tostring(catch.DisplayName or species)
	local rarity = tostring(catch.Rarity or "Common")
	local weight = tonumber(catch.Weight or catch.WeightKg) or 1
	table.insert(bucket, {
		ItemId = itemId,
		CatchId = catchId,
		SpeciesId = species,
		DisplayName = displayName,
		Rarity = rarity,
		WeightKg = weight,
		Category = "RawFish",
		AddedAt = os.time(),
	})
	self.SessionCaught += 1
	self:_publish(player)
	-- Atlas discovery / first catch analytics + tutorial.
	if self.Ctx.Progression ~= nil then
		pcall(function()
			self.Ctx.Progression:RecordFishDiscovery(player, species)
		end)
	end
	if self.Ctx.Tutorial ~= nil then
		pcall(function()
			self.Ctx.Tutorial:Show(player, "Fishing")
		end)
	end
	return true
end

function InventoryService:GetRawFish(player: Player)
	return self.Raw[player] or {}
end

function InventoryService:GetCookedFish(player: Player)
	return self.Cooked[player] or {}
end

function InventoryService:FindRawFish(player: Player, itemId: string)
	for index, entry in ipairs(self.Raw[player] or {}) do
		if entry.ItemId == itemId then
			return entry, index
		end
	end
	return nil, nil
end

function InventoryService:FindCookedFish(player: Player, itemId: string)
	for index, entry in ipairs(self.Cooked[player] or {}) do
		if entry.ItemId == itemId then
			return entry, index
		end
	end
	return nil, nil
end

function InventoryService:ReserveRawFish(player: Player, itemId: string)
	local entry, index = self:FindRawFish(player, itemId)
	if entry == nil or index == nil then
		return nil
	end
	table.remove(self.Raw[player], index)
	self:_publish(player)
	return table.clone(entry)
end

function InventoryService:ReturnRawFish(player: Player, reserved: any)
	if player == nil or player.Parent ~= Players or type(reserved) ~= "table" then
		return false
	end
	local bucket = self:_bucket(player, false)
	table.insert(bucket, {
		ItemId = tostring(reserved.ItemId or ("fish_return_" .. tostring(self.NextItemId))),
		CatchId = tostring(reserved.CatchId or ""),
		SpeciesId = tostring(reserved.SpeciesId or "Unknown"),
		DisplayName = tostring(reserved.DisplayName or reserved.SpeciesId or "Fish"),
		Rarity = tostring(reserved.Rarity or "Common"),
		WeightKg = tonumber(reserved.WeightKg) or 1,
		Category = "RawFish",
		AddedAt = os.time(),
	})
	self:_publish(player)
	return true
end

function InventoryService:CanAddCookedFish(player: Player): boolean
	if player == nil then
		return false
	end
	if self.MaxCooked == nil then
		return true
	end
	return #(self.Cooked[player] or {}) < self.MaxCooked
end

function InventoryService:AddCookedFish(player: Player, reserved: any)
	if player == nil or player.Parent ~= Players or type(reserved) ~= "table" then
		return nil
	end
	if not self:CanAddCookedFish(player) then
		return nil
	end
	self.NextItemId += 1
	local entry = {
		ItemId = "cooked_" .. tostring(player.UserId) .. "_" .. tostring(self.NextItemId),
		CatchId = tostring(reserved.CatchId or ""),
		SpeciesId = tostring(reserved.SpeciesId or "Unknown"),
		DisplayName = tostring(reserved.DisplayName or reserved.SpeciesId or "Fish"),
		Rarity = tostring(reserved.Rarity or "Common"),
		WeightKg = tonumber(reserved.WeightKg) or 1,
		Category = "CookedFish",
		AddedAt = os.time(),
	}
	table.insert(self:_bucket(player, true), entry)
	self.SessionCooked += 1
	self:_publish(player)
	return table.clone(entry)
end

function InventoryService:ConsumeCookedFish(player: Player, itemId: string)
	local entry, index = self:FindCookedFish(player, itemId)
	if entry == nil or index == nil then
		return nil
	end
	table.remove(self.Cooked[player], index)
	self:_publish(player)
	return table.clone(entry)
end

function InventoryService:ClearPlayer(player: Player)
	self.Raw[player] = nil
	self.Cooked[player] = nil
	self:_publish(player)
end

function InventoryService:ClearAll()
	local affected = {}
	for player in pairs(self.Raw) do
		affected[player] = true
	end
	for player in pairs(self.Cooked) do
		affected[player] = true
	end
	table.clear(self.Raw)
	table.clear(self.Cooked)
	self.SessionCaught = 0
	self.SessionCooked = 0
	for player in pairs(affected) do
		self:_publish(player)
	end
end

return InventoryService
