--!strict
--[[
GameplayHudCoordinator - client-only singleton layout/priority contract shared
by ShipHud, FishingClient, GameplayOverlay, RefitPanel, Chart, PingWheel and
Debrief. No server remotes; local listeners only.
]]

local Players = game:GetService("Players")

local PRIORITY = {
	None = 0,
	IdleFishingHint = 10,
	Creel = 20,
	CatchCard = 30,
	FishingMinigame = 40,
	CriticalWarning = 50,
}

local Coordinator = {}
Coordinator.__index = Coordinator
Coordinator.Priority = PRIORITY

local sharedInstance = nil

function Coordinator.new()
	return setmetatable({
		active = {},
		listeners = {},
		version = 0,
	}, Coordinator)
end

function Coordinator.shared(): any
	if sharedInstance == nil then
		sharedInstance = Coordinator.new()
	end
	return sharedInstance
end

function Coordinator:set(name: string, enabled: boolean): ()
	if type(name) ~= "string" or name == "" then
		return
	end
	local nextValue = enabled == true
	if (self.active[name] == true) == nextValue then
		return
	end
	self.active[name] = nextValue
	self.version += 1
	local state = self:getState()
	for _, callback in ipairs(self.listeners) do
		pcall(callback, state)
	end
	-- Publish compact state for decoupled scripts (ShipHud/FishingClient fallback).
	pcall(function()
		local player = Players.LocalPlayer
		local pg = player and player:FindFirstChildOfClass("PlayerGui")
		if pg ~= nil then
			pg:SetAttribute("HudFishingMinigame", state.FishingMinigame)
			pg:SetAttribute("HudCreelOpen", state.Creel)
			pg:SetAttribute("HudCatchCard", state.CatchCard)
			pg:SetAttribute("HudIdleFishingHint", state.IdleFishingHint)
			pg:SetAttribute("HudCompact", state.CompactShipHud)
			pg:SetAttribute("HudOverlayMask", state.OverlayMask)
		end
	end)
end

function Coordinator:toggle(name: string, enabled: boolean?): boolean
	local current = self.active[name] == true
	local nextValue = if enabled == nil then not current else enabled == true
	self:set(name, nextValue)
	return nextValue
end

function Coordinator:get(name: string): boolean
	return self.active[name] == true
end

function Coordinator:getState()
	local naming = {
		Fishing = self.active.FishingMinigame == true or self.active.Fishing == true,
		FishingMinigame = self.active.FishingMinigame == true or self.active.Fishing == true,
		Creel = self.active.Creel == true,
		CatchCard = self.active.CatchCard == true,
		IdleFishingHint = self.active.IdleFishingHint == true,
		Critical = self.active.CriticalWarning == true,
		RefitPanel = self.active.RefitPanel == true,
		Chart = self.active.Chart == true,
		PingWheel = self.active.PingWheel == true,
		Debrief = self.active.Debrief == true,
		CookingPanel = self.active.CookingPanel == true,
		ShipSystemsPanel = self.active.ShipSystemsPanel == true,
		Readiness = self.active.Readiness == true,
		CompactShipHud = self.active.FishingMinigame == true or self.active.Fishing == true or self.active.Creel == true or self.active.RefitPanel == true or self.active.Chart == true or self.active.Debrief == true or self.active.CookingPanel == true or self.active.ShipSystemsPanel == true,
		HideIdleHint = self.active.FishingMinigame == true or self.active.Fishing == true or self.active.Creel == true or self.active.CatchCard == true or self.active.Chart == true or self.active.RefitPanel == true or self.active.Debrief == true or self.active.CookingPanel == true or self.active.ShipSystemsPanel == true,
		ModalOpen = self.active.RefitPanel == true or self.active.Chart == true or self.active.Debrief == true or self.active.PingWheel == true or self.active.CookingPanel == true or self.active.ShipSystemsPanel == true,
		OverlayMask = self.active.FishingMinigame == true or self.active.Fishing == true or self.active.Creel == true or self.active.CatchCard == true or self.active.CriticalWarning == true or self.active.RefitPanel == true or self.active.Chart == true or self.active.PingWheel == true or self.active.Debrief == true or self.active.CookingPanel == true or self.active.ShipSystemsPanel == true,
	}
	return naming
end

function Coordinator:subscribe(callback: (any) -> any): () -> ()
	if type(callback) ~= "function" then
		return function() end
	end
	table.insert(self.listeners, callback)
	pcall(callback, self:getState())
	return function()
		for i, cb in ipairs(self.listeners) do
			if cb == callback then
				table.remove(self.listeners, i)
				break
			end
		end
	end
end

function Coordinator:clear()
	for name in pairs(self.active) do
		self.active[name] = false
	end
	self.version += 1
	local state = self:getState()
	for _, callback in ipairs(self.listeners) do
		pcall(callback, state)
	end
end

return Coordinator
