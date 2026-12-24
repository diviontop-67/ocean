--!strict
--[[
HungerService - server-authoritative 0..100 player hunger. Starts at 100 for
each voyage; drains only during ActiveVoyage / MonsterEncounter at 2.5/min;
cooked fish restores only by rarity; never damages at 0.
]]

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")

local HungerService = {}
HungerService.__index = HungerService

function HungerService.new(ctx: any)
	local self = setmetatable({}, HungerService)
	self.Ctx = ctx
	self.HungerRules = ctx.HungerRules
	self.Values = {}
	self.Accumulator = 0
	self.Connection = nil
	return self
end

function HungerService:_fire(player: Player, value: number)
	pcall(function()
		player:SetAttribute("Hunger", value)
	end)
	if self.Ctx.Remotes ~= nil and self.Ctx.Remotes.HungerUpdate ~= nil and player.Parent == Players then
		pcall(function()
			self.Ctx.Remotes.HungerUpdate:FireClient(player, value)
		end)
	end
end

function HungerService:AddPlayer(player: Player, resetValue: boolean?)
	if player == nil then
		return
	end
	if resetValue == true or self.Values[player] == nil then
		self.Values[player] = self.HungerRules.Maximum
		self:_fire(player, self.Values[player])
	end
end

function HungerService:RemovePlayer(player: Player)
	self.Values[player] = nil
end

function HungerService:ResetForVoyage()
	for _, player in ipairs(Players:GetPlayers()) do
		self.Values[player] = self.HungerRules.Maximum
		self:_fire(player, self.HungerRules.Maximum)
	end
end

function HungerService:Get(player: Player): number
	if player == nil then
		return self.HungerRules.Maximum
	end
	return self.Values[player] or self.HungerRules.Maximum
end

function HungerService:Set(player: Player, value: number): number
	if player == nil then
		return self.HungerRules.Maximum
	end
	local nextValue = self.HungerRules.Clamp(tonumber(value) or self.HungerRules.Maximum)
	self.Values[player] = nextValue
	self:_fire(player, nextValue)
	return nextValue
end

function HungerService:Restore(player: Player, amount: number): number
	local current = self:Get(player)
	local nextValue = self.HungerRules.Restore(current, amount)
	self.Values[player] = nextValue
	self:_fire(player, nextValue)
	return nextValue
end

function HungerService:RestoreForRarity(player: Player, rarity: string): number
	local amount = self.HungerRules.GetRarityRestore(rarity)
	return self:Restore(player, amount)
end

function HungerService:Step(dt: number)
	local phase = self.Ctx.Voyage ~= nil and self.Ctx.Voyage.Phase or "AwaitingValidatedPlayers"
	local drains = (phase == "ActiveVoyage" or phase == "MonsterEncounter")
		and (self.Ctx.VoyageRules == nil or self.Ctx.VoyageRules.HungerDrainsInPhase(phase))
	if not drains then
		return
	end
	local safeDt = math.clamp(tonumber(dt) or 0, 0, 1)
	self.Accumulator += safeDt
	if self.Accumulator < 1 then
		return
	end
	local step = self.Accumulator
	self.Accumulator = 0
	for player, current in pairs(self.Values) do
		if player.Parent == Players then
			local nextValue = self.HungerRules.Drain(current, step)
			if math.abs(nextValue - current) >= 0.05 then
				self.Values[player] = nextValue
				self:_fire(player, nextValue)
				if current >= 50 and nextValue < 50 and self.Ctx.Tutorial ~= nil then
					pcall(function()
						self.Ctx.Tutorial:Show(player, "Hunger")
					end)
				end
			end
		else
			self.Values[player] = nil
		end
	end
end

function HungerService:Start()
	if self.Connection ~= nil then
		return
	end
	for _, player in ipairs(Players:GetPlayers()) do
		self:AddPlayer(player, false)
	end
	self.Connection = RunService.Heartbeat:Connect(function(dt)
		self:Step(dt)
	end)
end

function HungerService:Stop()
	if self.Connection ~= nil then
		pcall(function()
			self.Connection:Disconnect()
		end)
		self.Connection = nil
	end
	table.clear(self.Values)
end

return HungerService
