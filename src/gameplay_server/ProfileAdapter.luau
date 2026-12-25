--!strict
--[[
ProfileAdapter - the single thin profile mutation layer for all gameplay
services. Exposes Get / Mutate / MarkDirty / Save plus player attribute mirrors
and change subscribers.
]]

local Players = game:GetService("Players")
local ServiceUtil = script.Parent and require(script.Parent:WaitForChild("ServiceUtil")) or nil

local ProfileAdapter = {}
ProfileAdapter.__index = ProfileAdapter

function ProfileAdapter.new(dataService: any)
	local self = setmetatable({}, ProfileAdapter)
	self.Data = dataService
	self.Subscribers = {}
	return self
end

function ProfileAdapter:_mirror(player: Player, profile: any)
	if player == nil or player.Parent ~= Players or type(profile) ~= "table" then
		return
	end
	local refits = if type(profile.PurchasedRefits) == "table" then profile.PurchasedRefits else (if type(profile.Refits) == "table" then profile.Refits else {})
	local equipped = if type(profile.EquippedCosmetics) == "table" then profile.EquippedCosmetics else {}
	pcall(function()
		player:SetAttribute("Marks", math.max(0, math.floor(tonumber(profile.Marks) or 0)))
		player:SetAttribute("CaptainRank", math.max(1, math.floor(tonumber(profile.CaptainRank) or 1)))
		player:SetAttribute("CaptainXP", math.max(0, math.floor(tonumber(profile.CaptainXP or profile.RankXP) or 0)))
		player:SetAttribute("RefitHullLevel", math.max(0, math.floor(tonumber(refits.HullReinforcement) or 0)))
		player:SetAttribute("RefitSailLevel", math.max(0, math.floor(tonumber(refits.SailHandling) or 0)))
		player:SetAttribute("RefitWinchLevel", math.max(0, math.floor(tonumber(refits.HarpoonWinch) or 0)))
		for _, slot in ipairs({ "SailTrim", "HullStripe", "Pennant", "LanternTint", "ChartStamp", "CaptainTitle" }) do
			local cosmeticId = equipped[slot]
			player:SetAttribute("EquippedCosmetic_" .. slot, if type(cosmeticId) == "string" then cosmeticId else nil)
		end
		player:SetAttribute("VoyageLogbookCount", if type(profile.VoyageLogbook) == "table" then #profile.VoyageLogbook else 0)
	end)
end

function ProfileAdapter:Subscribe(callback: (Player, any) -> ()): () -> ()
	if type(callback) ~= "function" then
		return function() end
	end
	table.insert(self.Subscribers, callback)
	return function()
		for i, cb in ipairs(self.Subscribers) do
			if cb == callback then
				table.remove(self.Subscribers, i)
				break
			end
		end
	end
end

function ProfileAdapter:_notify(player: Player, profile: any)
	self:_mirror(player, profile)
	for _, callback in ipairs(self.Subscribers) do
		pcall(callback, player, profile)
	end
end

function ProfileAdapter:Load(player: Player): boolean
	local ok = false
	if self.Data ~= nil then
		ok = self.Data:Load(player) == true
	end
	local profile = self:Get(player)
	if profile ~= nil then
		self:_notify(player, profile)
	end
	return ok
end

function ProfileAdapter:Get(player: Player): { [string]: any }?
	if self.Data == nil then
		return nil
	end
	local profile = self.Data:Get(player)
	if profile ~= nil then
		self:_mirror(player, profile)
	end
	return profile
end

function ProfileAdapter:Mutate(player: Player, callback: (any) -> (any, any)): (boolean, any)
	if self.Data == nil then
		return false, "ProfileUnavailable"
	end
	local ok, result = self.Data:Mutate(player, callback)
	if ok then
		local profile = self.Data:Get(player)
		if profile ~= nil then
			self:_notify(player, profile)
		end
	end
	return ok, result
end

function ProfileAdapter:MarkDirty(player: Player): ()
	if self.Data ~= nil then
		self.Data:MarkDirty(player)
	end
	local profile = self:Get(player)
	if profile ~= nil then
		self:_mirror(player, profile)
	end
end

function ProfileAdapter:Save(player: Player): boolean
	if self.Data == nil then
		return false
	end
	return self.Data:Save(player, false) == true
end

function ProfileAdapter:Release(player: Player): ()
	if self.Data ~= nil then
		self.Data:Release(player)
	end
end

function ProfileAdapter:IsAvailable(player: Player): boolean
	if self.Data == nil then
		return false
	end
	return self.Data:IsAvailable(player) == true
end

return ProfileAdapter
