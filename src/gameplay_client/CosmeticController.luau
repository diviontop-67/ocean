--!strict
--[[
CosmeticController - read-only client presentation of equipped ship
cosmetics. Applies visuals only when a real template asset exists and a real
ship surface is present; it never fabricates placeholder art, never writes
profile state and never requests rewards/unlocks. Profile equipment arrives
from the server (CosmeticState remote or ProfileUpdate snapshot); this module
only mirrors it onto existing visuals and can restore them on reset.
]]

local ReplicatedStorage: any = nil
pcall(function()
	ReplicatedStorage = game:GetService("ReplicatedStorage")
end)

local function requireSibling(name: string): any
	if script ~= nil and script.Parent ~= nil then
		local ok, mod = pcall(function()
			return require(script.Parent:FindFirstChild(name))
		end)
		if ok and mod ~= nil then
			return mod
		end
	end
	-- Roblox live layout: client modules live in ReplicatedStorage.GameplayClient
	-- while shared rules/catalogs live in ReplicatedStorage.GameplayShared.
	pcall(function()
		local rs = game:GetService("ReplicatedStorage")
		local shared = rs:FindFirstChild("GameplayShared")
		local mod = shared and shared:FindFirstChild(name)
		if mod ~= nil then
			local ok, result = pcall(require, mod)
			if ok and result ~= nil then
				return result
			end
		end
	end)
	for _, path in ipairs({ "./" .. name, "./" .. name .. ".luau", "../gameplay_shared/" .. name }) do
		local ok, mod = pcall(require, path)
		if ok and mod ~= nil then
			return mod
		end
	end
	return nil
end

local ShipCosmeticCatalog = requireSibling("ShipCosmeticCatalog")

local CosmeticController = {}
CosmeticController.__index = CosmeticController

local TEXT_SLOTS = {
	CaptainTitle = true,
	ChartStamp = true,
}

local function getChildren(instance: any): { any }
	if instance == nil then
		return {}
	end
	if type(instance.GetChildren) == "function" then
		local ok, children = pcall(instance.GetChildren, instance)
		if ok and type(children) == "table" then
			return children
		end
	end
	if type(instance.Children) == "table" then
		return instance.Children
	end
	return {}
end

local function getAttribute(instance: any, name: string): any
	if instance == nil then
		return nil
	end
	if type(instance.GetAttribute) == "function" then
		local ok, value = pcall(instance.GetAttribute, instance, name)
		if ok then
			return value
		end
	end
	if type(instance.Attributes) == "table" then
		return instance.Attributes[name]
	end
	return nil
end

local function isTextSurface(instance: any): boolean
	if instance == nil then
		return false
	end
	if type(instance.IsA) == "function" then
		for _, className in ipairs({ "TextLabel", "TextButton", "TextBox" }) do
			local ok, result = pcall(instance.IsA, instance, className)
			if ok and result == true then
				return true
			end
		end
	end
	if type(instance.ClassName) == "string" then
		return instance.ClassName == "TextLabel" or instance.ClassName == "TextButton" or instance.ClassName == "TextBox"
	end
	return false
end

local function findDescendantBy(instance: any, predicate: (any) -> boolean, depth: number?): any?
	if instance == nil then
		return nil
	end
	local maxDepth = depth or 6
	local function walk(node: any, level: number): any?
		for _, child in ipairs(getChildren(node)) do
			if predicate(child) then
				return child
			end
			if level < maxDepth then
				local found = walk(child, level + 1)
				if found ~= nil then
					return found
				end
			end
		end
		return nil
	end
	return walk(instance, 0)
end

local function destroyInstance(instance: any)
	if instance == nil then
		return
	end
	if type(instance.Destroy) == "function" then
		pcall(instance.Destroy, instance)
		return
	end
	pcall(function()
		instance.Parent = nil
	end)
end

local function cloneInstance(instance: any): any?
	if instance == nil then
		return nil
	end
	if type(instance.Clone) == "function" then
		local ok, copy = pcall(instance.Clone, instance)
		if ok then
			return copy
		end
	end
	return nil
end

local function parentInstance(instance: any, parent: any): boolean
	if instance == nil or parent == nil then
		return false
	end
	local ok = pcall(function()
		instance.Parent = parent
	end)
	return ok
end

local function setAttribute(instance: any, name: string, value: any)
	if instance == nil then
		return
	end
	if type(instance.SetAttribute) == "function" then
		pcall(instance.SetAttribute, instance, name, value)
	elseif type(instance.Attributes) == "table" then
		instance.Attributes[name] = value
	end
end

function CosmeticController.new(ctx: any?)
	ctx = if type(ctx) == "table" then ctx else {}
	local self = setmetatable({}, CosmeticController)
	self.Ctx = ctx
	self.Catalog = if ctx.CosmeticCatalog ~= nil then ctx.CosmeticCatalog else ShipCosmeticCatalog
	self.State = nil
	self.Applied = {}
	self.Missing = {}
	self.TextOriginals = {}
	return self
end

function CosmeticController:SetShipModel(model: any)
	self.Ctx.ShipModel = model
end

function CosmeticController:_getShipModel(): any?
	local model = self.Ctx.ShipModel
	if type(model) == "function" then
		local ok, result = pcall(model)
		if ok then
			return result
		end
		return nil
	end
	return model
end

-- Resolve a real template instance for a cosmetic. No resolver / no template
-- returns nil: the controller then leaves the ship untouched.
function CosmeticController:ResolveTemplate(cosmetic: any): any?
	if type(cosmetic) ~= "table" then
		return nil
	end
	if type(self.Ctx.ResolveTemplate) == "function" then
		local ok, result = pcall(self.Ctx.ResolveTemplate, cosmetic)
		if ok and result ~= nil then
			return result
		end
		return nil
	end
	local root = self.Ctx.TemplateRoot
	if root == nil and ReplicatedStorage ~= nil then
		local ok, assets = pcall(function()
			return ReplicatedStorage:FindFirstChild("TempestTideAssets")
		end)
		if ok and assets ~= nil then
			local ok2, cosmetics = pcall(function()
				return assets:FindFirstChild("Cosmetics")
			end)
			if ok2 then
				root = cosmetics
			end
		end
	end
	if root == nil then
		return nil
	end
	local assetKey = cosmetic.AssetKey
	if type(assetKey) ~= "string" or #assetKey == 0 then
		return nil
	end
	local cursor = root
	for segment in string.gmatch(assetKey, "[^/]+") do
		if segment == "cosmetics" and cursor == root then
			-- Root may already point at the Cosmetics folder.
			continue
		end
		local nextNode = nil
		if type(cursor.FindFirstChild) == "function" then
			local ok, child = pcall(cursor.FindFirstChild, cursor, segment)
			if ok then
				nextNode = child
			end
		elseif type(cursor.Children) == "table" then
			for _, child in ipairs(cursor.Children) do
				if child.Name == segment then
					nextNode = child
					break
				end
			end
		end
		if nextNode == nil then
			return nil
		end
		cursor = nextNode
	end
	if cursor ~= root and cursor ~= nil then
		return cursor
	end
	return nil
end

function CosmeticController:_findSurface(slot: string): any?
	if slot == nil then
		return nil
	end
	if type(self.Ctx.GetSurface) == "function" then
		local ok, surface = pcall(self.Ctx.GetSurface, slot)
		if ok and surface ~= nil then
			return surface
		end
	end
	if type(self.Ctx.Surfaces) == "table" and self.Ctx.Surfaces[slot] ~= nil then
		return self.Ctx.Surfaces[slot]
	end
	local ship = self:_getShipModel()
	if ship == nil then
		return nil
	end
	local prefixed = "Cosmetic_" .. slot
	local direct = findDescendantBy(ship, function(child)
		return child ~= nil and (child.Name == slot or child.Name == prefixed)
	end)
	if direct ~= nil then
		return direct
	end
	return findDescendantBy(ship, function(child)
		return getAttribute(child, "CosmeticSlot") == slot
	end)
end

function CosmeticController:_normalizeEquipped(source: any): { [string]: string }
	if self.Catalog == nil then
		return {}
	end
	if type(source) ~= "table" then
		return {}
	end
	local raw = source
	if type(source.EquippedCosmetics) == "table" then
		raw = source.EquippedCosmetics
	end
	return self.Catalog.NormalizeEquipped(raw)
end

function CosmeticController:Reset(): ()
	for _, entry in pairs(self.Applied) do
		if type(entry) == "table" and entry.Attachment ~= nil then
			destroyInstance(entry.Attachment)
		end
	end
	for surface, original in pairs(self.TextOriginals) do
		if surface ~= nil then
			pcall(function()
				surface.Text = original
			end)
		end
	end
	self.Applied = {}
	self.Missing = {}
	self.TextOriginals = {}
end

-- Applies a server state snapshot. Returns a report; never writes state.
function CosmeticController:ApplyState(state: any): any
	if self.Catalog == nil or type(state) ~= "table" then
		return { Applied = {}, Missing = {}, Equipped = {}, Modified = false }
	end
	local equipped = self:_normalizeEquipped(state)
	self:Reset()
	self.State = state
	local applied = {}
	local missing = {}
	local modified = 0
	for _, slot in ipairs(self.Catalog.SlotOrder) do
		local cosmeticId = equipped[slot]
		if cosmeticId ~= nil then
			local cosmetic = self.Catalog.Get(cosmeticId)
			if cosmetic ~= nil then
				if TEXT_SLOTS[slot] == true then
					local surface = self:_findSurface(slot)
					if surface ~= nil and isTextSurface(surface) then
						if self.TextOriginals[surface] == nil then
							self.TextOriginals[surface] = surface.Text
						end
						pcall(function()
							surface.Text = cosmetic.DisplayName
						end)
						applied[slot] = cosmeticId
						self.Applied[slot] = { Id = cosmeticId, Surface = surface, Kind = "Text" }
						modified += 1
					else
						missing[slot] = cosmeticId
					end
				else
					local template = self:ResolveTemplate(cosmetic)
					local surface = self:_findSurface(slot)
					if template ~= nil and surface ~= nil then
						local attachment = cloneInstance(template)
						if attachment ~= nil and parentInstance(attachment, surface) then
							setAttribute(attachment, "CosmeticId", cosmeticId)
							setAttribute(attachment, "CosmeticSlot", slot)
							setAttribute(attachment, "CosmeticAssetKey", cosmetic.AssetKey)
							applied[slot] = cosmeticId
							self.Applied[slot] = { Id = cosmeticId, Attachment = attachment, Surface = surface, Kind = "Template" }
							modified += 1
						else
							missing[slot] = cosmeticId
						end
					else
						missing[slot] = cosmeticId
					end
				end
			end
		end
	end
	self.Missing = missing
	return {
		Applied = applied,
		Missing = missing,
		Equipped = equipped,
		Modified = modified > 0,
	}
end

function CosmeticController:HandleState(state: any): any
	return self:ApplyState(state)
end

-- Read-only convenience for ProfileUpdate snapshots.
function CosmeticController:ApplyProfile(profile: any): any
	if type(profile) ~= "table" then
		return { Applied = {}, Missing = {}, Equipped = {}, Modified = false }
	end
	return self:ApplyState({ EquippedCosmetics = if type(profile.EquippedCosmetics) == "table" then profile.EquippedCosmetics else {} })
end

function CosmeticController:GetApplied(): { [string]: string }
	local out = {}
	for slot, entry in pairs(self.Applied) do
		if type(entry) == "table" and type(entry.Id) == "string" then
			out[slot] = entry.Id
		end
	end
	return out
end

function CosmeticController:GetMissing(): { [string]: string }
	local out = {}
	for slot, cosmeticId in pairs(self.Missing) do
		out[slot] = cosmeticId
	end
	return out
end

return CosmeticController
