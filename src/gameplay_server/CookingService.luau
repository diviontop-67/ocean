--!strict
--[[
CookingService - one shipboard cooker slot, one raw fish -> one cooked fish of
the same rarity after 8 seconds; eating restores hunger only by rarity. All
requests are validated against phase, distance to the GalleyCooker station,
inventory ownership and rate limits.
]]

local Players = game:GetService("Players")
local Workspace = game:GetService("Workspace")

local CookingService = {}
CookingService.__index = CookingService

local COOK_SECONDS = 8

function CookingService.new(ctx: any)
	local self = setmetatable({}, CookingService)
	self.Ctx = ctx
	self.ActiveCook = nil
	self.Token = 0
	self.LastRequest = {}
	self.Connection = nil
	return self
end

function CookingService:Start()
	if self.Connection ~= nil then
		return
	end
	local remotes = self.Ctx.Remotes
	if remotes ~= nil then
		if remotes.RequestCookFish ~= nil then
			remotes.RequestCookFish.OnServerEvent:Connect(function(player, fishItemId)
				if type(fishItemId) ~= "string" or #fishItemId < 1 or #fishItemId > 64 then
					return
				end
				pcall(function()
					self:RequestCook(player, fishItemId)
				end)
			end)
		end
		if remotes.RequestEatFish ~= nil then
			remotes.RequestEatFish.OnServerEvent:Connect(function(player, cookedItemId)
				if type(cookedItemId) ~= "string" or #cookedItemId < 1 or #cookedItemId > 64 then
					return
				end
				pcall(function()
					self:RequestEat(player, cookedItemId)
				end)
			end)
		end
	end
end

function CookingService:_fireState(payload: any)
	local remotes = self.Ctx.Remotes
	if remotes == nil or remotes.CookingState == nil then
		return
	end
	for _, player in ipairs(Players:GetPlayers()) do
		if self.Ctx.ServiceUtil ~= nil and self.Ctx.ServiceUtil.getPlayerSessionId(player) ~= nil then
			pcall(function()
				remotes.CookingState:FireClient(player, payload)
			end)
		end
	end
end

function CookingService:_nearCooker(player: Player): boolean
	if self.Ctx.Stations ~= nil and type(self.Ctx.Stations.IsNearStation) == "function" then
		local ok, near = pcall(function()
			return self.Ctx.Stations:IsNearStation(player, "GalleyCooker")
		end)
		if ok and near == true then
			return true
		end
	end
	-- Fallback distance check to tagged GalleyCooker marker.
	for _, inst in ipairs(Workspace:GetDescendants()) do
		if inst:IsA("BasePart") and inst:GetAttribute("StationId") == "GalleyCooker" then
			local root = self.Ctx.ServiceUtil ~= nil and self.Ctx.ServiceUtil.getCharacterRoot(player) or nil
			if root ~= nil and (root.Position - inst.Position).Magnitude <= 16 then
				return true
			end
		end
	end
	return false
end

function CookingService:_rateAllowed(player: Player, key: string): boolean
	local now = os.clock()
	local perPlayer = self.LastRequest[player]
	if perPlayer == nil then
		perPlayer = {}
		self.LastRequest[player] = perPlayer
	end
	if now - (perPlayer[key] or 0) < 0.35 then
		return false
	end
	perPlayer[key] = now
	return true
end

function CookingService:RequestCook(player: Player, fishItemId: any): boolean
	if player == nil or player.Parent ~= Players then
		return false
	end
	if type(fishItemId) ~= "string" or #fishItemId < 1 or #fishItemId > 64 then
		return false
	end
	if not self:_rateAllowed(player, "cook") then
		return false
	end
	local phase = self.Ctx.Voyage ~= nil and self.Ctx.Voyage.Phase or "AwaitingValidatedPlayers"
	if phase ~= "ActiveVoyage" and phase ~= "MonsterEncounter" then
		self:_fireState({ State = "Rejected", Reason = "NotAtSea" })
		return false
	end
	if not self:_nearCooker(player) then
		local r = self.Ctx.Remotes
		if r ~= nil and r.CookingState ~= nil then
			pcall(function()
				r.CookingState:FireClient(player, { State = "Rejected", Reason = "TooFar" })
			end)
		end
		return false
	end
	if self.ActiveCook ~= nil then
		if self.Ctx.Remotes ~= nil and self.Ctx.Remotes.CookingState ~= nil then
			pcall(function()
				self.Ctx.Remotes.CookingState:FireClient(player, { State = "Rejected", Reason = "CookerBusy" })
			end)
		end
		return false
	end
	local inventory = self.Ctx.Inventory
	if inventory == nil then
		return false
	end
	local reserved = inventory:ReserveRawFish(player, fishItemId)
	if reserved == nil then
		if self.Ctx.Remotes ~= nil and self.Ctx.Remotes.CookingState ~= nil then
			pcall(function()
				self.Ctx.Remotes.CookingState:FireClient(player, { State = "Rejected", Reason = "FishNotFound" })
			end)
		end
		return false
	end
	if self.Ctx.Tutorial ~= nil then
		pcall(function()
			self.Ctx.Tutorial:Show(player, "Cooking")
		end)
	end

	self.Token += 1
	local token = self.Token
	local finishAt = Workspace:GetServerTimeNow() + COOK_SECONDS
	self.ActiveCook = {
		Token = token,
		Player = player,
		Fish = reserved,
		FinishAt = finishAt,
	}
	self:_fireState({
		State = "Cooking",
		CookSeconds = COOK_SECONDS,
		FinishAt = finishAt,
		CookOwner = player.UserId,
		FishRarity = reserved.Rarity,
		SpeciesId = reserved.SpeciesId,
	})
	task.delay(COOK_SECONDS, function()
		local active = self.ActiveCook
		if active == nil or active.Token ~= token then
			return
		end
		self.ActiveCook = nil
		local cookPlayer = active.Player
		if cookPlayer == nil or cookPlayer.Parent ~= Players then
			return
		end
		local phaseNow = self.Ctx.Voyage ~= nil and self.Ctx.Voyage.Phase or "Closed"
		if phaseNow == "Debrief" or phaseNow == "Closed" or phaseNow == "Aborted" then
			inventory:ReturnRawFish(cookPlayer, active.Fish)
			self:_fireState({ State = "Idle" })
			return
		end
		local cooked = inventory:AddCookedFish(cookPlayer, active.Fish)
		if cooked == nil then
			inventory:ReturnRawFish(cookPlayer, active.Fish)
			self:_fireState({ State = "Idle" })
			return
		end
		if self.Ctx.Progression ~= nil then
			pcall(function()
				self.Ctx.Progression:MarkFishCooked(cookPlayer)
			end)
		end
		self:_fireState({
			State = "Complete",
			CookOwner = cookPlayer.UserId,
			FishRarity = cooked.Rarity,
			SpeciesId = cooked.SpeciesId,
			CookedFish = cooked,
		})
	end)
	return true
end

function CookingService:RequestEat(player: Player, cookedItemId: any): boolean
	if player == nil or player.Parent ~= Players then
		return false
	end
	if type(cookedItemId) ~= "string" or #cookedItemId < 1 or #cookedItemId > 64 then
		return false
	end
	if not self:_rateAllowed(player, "eat") then
		return false
	end
	local inventory = self.Ctx.Inventory
	local hunger = self.Ctx.Hunger
	if inventory == nil or hunger == nil then
		return false
	end
	local entry = inventory:FindCookedFish(player, cookedItemId)
	if entry == nil then
		if self.Ctx.Remotes ~= nil and self.Ctx.Remotes.EatResult ~= nil then
			pcall(function()
				self.Ctx.Remotes.EatResult:FireClient(player, { Success = false, Reason = "CookedFishNotFound" })
			end)
		end
		return false
	end
	local restore = self.Ctx.HungerRules and self.Ctx.HungerRules.GetRarityRestore(entry.Rarity) or 0
	if restore <= 0 then
		return false
	end
	if hunger:Get(player) >= 100 then
		if self.Ctx.Remotes ~= nil and self.Ctx.Remotes.EatResult ~= nil then
			pcall(function()
				self.Ctx.Remotes.EatResult:FireClient(player, { Success = false, Reason = "AlreadyFull" })
			end)
		end
		return false
	end
	local consumed = inventory:ConsumeCookedFish(player, cookedItemId)
	if consumed == nil then
		return false
	end
	local newHunger = hunger:RestoreForRarity(player, consumed.Rarity)
	if self.Ctx.Remotes ~= nil and self.Ctx.Remotes.EatResult ~= nil then
		pcall(function()
			self.Ctx.Remotes.EatResult:FireClient(player, {
				Success = true,
				Restored = restore,
				Hunger = newHunger,
				Rarity = consumed.Rarity,
				SpeciesId = consumed.SpeciesId,
			})
		end)
	end
	return true
end

function CookingService:CancelForVoyageEnd()
	local active = self.ActiveCook
	if active == nil then
		return
	end
	self.ActiveCook = nil
	if active.Player ~= nil and active.Player.Parent == Players and self.Ctx.Inventory ~= nil then
		self.Ctx.Inventory:ReturnRawFish(active.Player, active.Fish)
	end
	self:_fireState({ State = "Idle" })
end

function CookingService:RemovePlayer(player: Player)
	if self.ActiveCook ~= nil and self.ActiveCook.Player == player then
		self:CancelForVoyageEnd()
	end
	self.LastRequest[player] = nil
end

function CookingService:Stop()
	self:CancelForVoyageEnd()
	self.Connection = nil
end

return CookingService
