--!strict
--[[
RefitService - tunnel refit counter transaction layer. Purchases are allowed
only at the tagged TT_TunnelRefitPoint in the tunnel safe zone while the ship
is moored / not underway, use the single ProfileAdapter + RefitRules, debit
Marks once and publish RefitPurchaseResult / RefitState.
]]

local Players = game:GetService("Players")
local Workspace = game:GetService("Workspace")
local CollectionService = game:GetService("CollectionService")

local RefitService = {}
RefitService.__index = RefitService

function RefitService.new(ctx: any)
	local self = setmetatable({}, RefitService)
	self.Ctx = ctx
	self.Catalog = ctx.RefitCatalog
	self.Rules = ctx.RefitRules
	self.LastRequest = {}
	self.LastInfo = {}
	self.LastShopLog = {}
	return self
end

function RefitService:_getPoint(): BasePart?
	for _, inst in ipairs(CollectionService:GetTagged("TT_TunnelRefitPoint")) do
		if inst:IsA("BasePart") and inst:IsDescendantOf(Workspace) then
			return inst
		end
	end
	return nil
end

function RefitService:_isMooringSafe(): boolean
	local root = self.Ctx.ServiceUtil ~= nil and self.Ctx.ServiceUtil.getShipRoot() or nil
	local phase = self.Ctx.Voyage ~= nil and self.Ctx.Voyage.Phase or "AwaitingValidatedPlayers"
	-- Refits are a tunnel/dock interaction; blocked while the voyage is active
	-- or the ship is underway/returning. The docked Closed state is produced by
	-- the Debrief CONTINUE step.
	local dockedPhase = phase == "TunnelPreparation" or phase == "Departing"
		or phase == "Debrief" or phase == "Closed"
	if not dockedPhase then
		return false
	end
	local config = self.Ctx.GameConfig
	local tunnel = config and config.Tunnel or nil
	local refitPos = tunnel and tunnel.RefitPointPosition or Vector3.new(-420, 2, 372)
	if root == nil then
		return true
	end
	local inSafeZone = root.Position.Z >= ((tunnel and tunnel.SafeZoneMinZ) or 285)
		and (root.Position - refitPos).Magnitude <= 130
	if not inSafeZone then
		return false
	end
	local ok, vel = pcall(function()
		return root.AssemblyLinearVelocity
	end)
	local speed = 0
	if ok and typeof(vel) == "Vector3" then
		speed = Vector3.new(vel.X, 0, vel.Z).Magnitude
	end
	return speed <= 5.0
end

function RefitService:_validAtCounter(player: Player): (boolean, string?)
	if player == nil or player.Parent ~= Players then
		return false, "PlayerUnavailable"
	end
	if self.Ctx.ServiceUtil == nil or self.Ctx.ServiceUtil.getPlayerSessionId(player) == nil then
		return false, "NotInVoyage"
	end
	if not self:_isMooringSafe() then
		return false, "Cannot refit while underway."
	end
	local hrp = self.Ctx.ServiceUtil.getCharacterRoot(player)
	local point = self:_getPoint()
	if hrp == nil or point == nil then
		return false, "Refit counter unavailable."
	end
	local maxDistance = (self.Ctx.GameConfig and self.Ctx.GameConfig.Limits.RefitPointMaxDistance) or 16
	if (hrp.Position - point.Position).Magnitude > maxDistance + 2 then
		return false, "Move closer to the refit counter."
	end
	return true, nil
end

function RefitService:_buildState(player: Player): any
	local profile = self.Ctx.ProfileAdapter ~= nil and self.Ctx.ProfileAdapter:Get(player) or {}
	local refits = {}
	local order = self.Catalog ~= nil and self.Catalog.Order or {}
	for _, id in ipairs(order) do
		local spec = self.Catalog.Refits[id]
		refits[id] = {
			Level = self.Rules ~= nil and self.Rules.CurrentLevel(profile, id) or 0,
			DisplayName = spec and spec.DisplayName or id,
			MaxLevel = spec and spec.MaxLevel or 0,
			Costs = spec and spec.Costs or {},
			RankRequired = spec and spec.RankRequired or {},
			Description = spec and spec.Description or "",
		}
	end
	return {
		Marks = tonumber(profile.Marks) or 0,
		CaptainXP = tonumber(profile.CaptainXP or profile.RankXP) or 0,
		CaptainRank = tonumber(profile.CaptainRank) or 1,
		Refits = refits,
		Order = order,
		CanPurchase = self:_isMooringSafe(),
	}
end

function RefitService:SendState(player: Player)
	if player == nil or player.Parent ~= Players then
		return
	end
	if self.Ctx.Remotes ~= nil and self.Ctx.Remotes.RefitState ~= nil then
		local state = self:_buildState(player)
		pcall(function()
			self.Ctx.Remotes.RefitState:FireClient(player, state)
		end)
	end
end

function RefitService:RequestPurchase(player: Player, refitId: any): boolean
	if player == nil or player.Parent ~= Players then
		return false
	end
	if type(refitId) ~= "string" or #refitId < 1 or #refitId > 48 then
		return false
	end
	if self.Catalog == nil or self.Catalog.Refits[refitId] == nil then
		if self.Ctx.Remotes ~= nil and self.Ctx.Remotes.RefitPurchaseResult ~= nil then
			pcall(function()
				self.Ctx.Remotes.RefitPurchaseResult:FireClient(player, { Success = false, RefitId = refitId, Message = "Unknown refit." })
			end)
		end
		return false
	end
	local now = os.clock()
	if now - (self.LastRequest[player] or 0) < 0.5 then
		return false
	end
	self.LastRequest[player] = now
	local allowed, reason = self:_validAtCounter(player)
	if not allowed then
		if self.Ctx.Remotes ~= nil and self.Ctx.Remotes.RefitPurchaseResult ~= nil then
			pcall(function()
				self.Ctx.Remotes.RefitPurchaseResult:FireClient(player, { Success = false, RefitId = refitId, Message = tostring(reason or "Unavailable") })
			end)
		end
		return false
	end
	local adapter = self.Ctx.ProfileAdapter
	if adapter == nil then
		return false
	end
	local purchaseResult: any = nil
	local ok, result = adapter:Mutate(player, function(profile)
		local changed, detail = self.Rules.Purchase(profile, refitId, self.Catalog.Refits)
		if not changed then
			return profile, { Success = false, Message = tostring(detail) }
		end
		-- Apply next-voyage ship refit attributes; live physics is not mutated here.
		local root = self.Ctx.ServiceUtil ~= nil and self.Ctx.ServiceUtil.getShipRoot() or nil
		if root ~= nil and type(detail) == "table" and type(detail.ShipAttribute) == "string" then
			pcall(function()
				root:SetAttribute(detail.ShipAttribute, detail.NewLevel)
			end)
		end
		return profile, { Success = true, Data = detail }
	end)
	if not ok then
		if self.Ctx.Remotes ~= nil and self.Ctx.Remotes.RefitPurchaseResult ~= nil then
			pcall(function()
				self.Ctx.Remotes.RefitPurchaseResult:FireClient(player, { Success = false, RefitId = refitId, Message = "Profile unavailable. Try again." })
			end)
		end
		return false
	end
	purchaseResult = result
	if type(purchaseResult) ~= "table" or purchaseResult.Success ~= true then
		if self.Ctx.Remotes ~= nil and self.Ctx.Remotes.RefitPurchaseResult ~= nil then
			pcall(function()
				self.Ctx.Remotes.RefitPurchaseResult:FireClient(player, {
					Success = false,
					RefitId = refitId,
					Message = if type(purchaseResult) == "table" then tostring(purchaseResult.Message or "Purchase failed.") else "Purchase failed.",
				})
			end)
		end
		return false
	end
	local data = purchaseResult.Data
	adapter:MarkDirty(player)
	if self.Ctx.Remotes ~= nil and self.Ctx.Remotes.RefitPurchaseResult ~= nil then
		pcall(function()
			self.Ctx.Remotes.RefitPurchaseResult:FireClient(player, {
				Success = true,
				RefitId = refitId,
				NewLevel = data.NewLevel,
				Marks = data.Marks,
				ShipAttribute = data.ShipAttribute,
				Message = "Refit installed for the next voyage.",
			})
		end)
	end
	self:SendState(player)
	if self.Ctx.Analytics ~= nil then
		self.Ctx.Analytics.Log(player, "RefitPurchased", data.NewLevel or 1)
	end
	-- SailTrim tutorial is triggered by the sail-trim station action, not refit purchase.
	task.spawn(function()
		pcall(function()
			adapter:Save(player)
		end)
	end)
	return true
end

function RefitService:ApplyProfileRefitsToShip(player: Player?)
	local root = self.Ctx.ServiceUtil ~= nil and self.Ctx.ServiceUtil.getShipRoot() or nil
	if root == nil then
		return
	end
	local adapter = self.Ctx.ProfileAdapter
	if adapter == nil then
		return
	end
	local profile = player ~= nil and adapter:Get(player) or nil
	if profile == nil then
		for _, candidate in ipairs(Players:GetPlayers()) do
			if self.Ctx.ServiceUtil.getPlayerSessionId(candidate) ~= nil then
				profile = adapter:Get(candidate)
				if profile ~= nil then
					break
				end
			end
		end
	end
	if profile == nil then
		return
	end
	local refits = type(profile.PurchasedRefits) == "table" and profile.PurchasedRefits or {}
	pcall(function()
		root:SetAttribute("Refit_HullLevel", math.clamp(math.floor(tonumber(refits.HullReinforcement) or 0), 0, 3))
		root:SetAttribute("Refit_SailLevel", math.clamp(math.floor(tonumber(refits.SailHandling) or 0), 0, 3))
		root:SetAttribute("Refit_WinchLevel", math.clamp(math.floor(tonumber(refits.HarpoonWinch) or 0), 0, 3))
	end)
end

function RefitService:Start()
	if self.Ctx.Remotes ~= nil then
		if self.Ctx.Remotes.RequestRefitPurchase ~= nil then
			self.Ctx.Remotes.RequestRefitPurchase.OnServerEvent:Connect(function(player, refitId)
				if type(refitId) ~= "string" or #refitId < 1 or #refitId > 48 then
					return
				end
				pcall(function()
					self:RequestPurchase(player, refitId)
				end)
			end)
		end
		if self.Ctx.Remotes.RequestRefitInfo ~= nil then
			self.Ctx.Remotes.RequestRefitInfo.OnServerEvent:Connect(function(player)
				local now = os.clock()
				if now - (self.LastInfo[player] or 0) < 0.4 then
					return
				end
				self.LastInfo[player] = now
				pcall(function()
					if self.Ctx.Analytics ~= nil and now - (self.LastShopLog[player] or -math.huge) >= 5 then
						self.LastShopLog[player] = now
						self.Ctx.Analytics.Log(player, "RefitShopOpened", 1)
					end
					self:SendState(player)
				end)
			end)
		end
	end
end

function RefitService:RemovePlayer(player: Player)
	self.LastRequest[player] = nil
	self.LastInfo[player] = nil
	self.LastShopLog[player] = nil
end

return RefitService
