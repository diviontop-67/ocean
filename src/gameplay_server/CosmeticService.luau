--!strict
--[[
CosmeticService - server-authoritative cosmetic unlocks and equip slots.
Every mutation runs through ProfileAdapter:Mutate so a cosmetic is never
reported as unlocked or equipped until the profile write succeeds. Validates
catalogue IDs against ShipCosmeticCatalog, derives achievements from profile
lifetime stats/atlas, syncs ProgressionUnlockCatalog unlocks, and persists
only catalogue IDs (never client-supplied asset IDs). Calls into client
presentation only with sanitized state snapshots.
]]

local Players: any = nil
local TaskClass: any = nil
pcall(function()
	Players = game:GetService("Players")
end)
pcall(function()
	TaskClass = task
end)

local CosmeticService = {}
CosmeticService.__index = CosmeticService

local function requireShared(ctx: any, key: string, name: string): any
	if type(ctx) == "table" and ctx[key] ~= nil then
		return ctx[key]
	end
	if type(ctx) == "table" and ctx.ServiceUtil ~= nil and type(ctx.ServiceUtil.requireShared) == "function" then
		local ok, mod = pcall(ctx.ServiceUtil.requireShared, name)
		if ok and mod ~= nil then
			return mod
		end
	end
	for _, path in ipairs({ "../gameplay_shared/" .. name, "./../gameplay_shared/" .. name, "./" .. name }) do
		local ok, mod = pcall(require, path)
		if ok and mod ~= nil then
			return mod
		end
	end
	return nil
end

function CosmeticService.new(ctx: any)
	local self = setmetatable({}, CosmeticService)
	self.Ctx = if type(ctx) == "table" then ctx else {}
	self.Catalog = requireShared(self.Ctx, "ShipCosmeticCatalog", "ShipCosmeticCatalog")
	self.Rules = requireShared(self.Ctx, "CosmeticRules", "CosmeticRules")
	self.UnlockCatalog = requireShared(self.Ctx, "ProgressionUnlockCatalog", "ProgressionUnlockCatalog")
	self.LastRequest = {}
	self.Connection = nil
	return self
end

function CosmeticService:_validPlayer(player: any): boolean
	if player == nil then
		return false
	end
	if Players ~= nil and player.Parent ~= Players then
		return false
	end
	return true
end

function CosmeticService:_profile(player: any): any?
	local adapter = self.Ctx.ProfileAdapter
	if adapter == nil or type(adapter.Get) ~= "function" then
		return nil
	end
	return adapter:Get(player)
end

function CosmeticService:_emit(player: any, profile: any)
	local adapter = self.Ctx.ProfileAdapter
	if adapter ~= nil and type(adapter._mirror) == "function" then
		pcall(function()
			adapter:_mirror(player, profile)
		end)
	end
	local remotes = self.Ctx.Remotes
	if type(remotes) ~= "table" then
		return
	end
	if remotes.ProfileUpdate ~= nil and self.Ctx.Progression ~= nil and type(self.Ctx.Progression.PublicProfile) == "function" then
		local payload = self.Ctx.Progression:PublicProfile(profile)
		pcall(function()
			remotes.ProfileUpdate:FireClient(player, payload)
		end)
	end
	if remotes.CosmeticState ~= nil then
		local state = self:GetState(player)
		if state ~= nil then
			pcall(function()
				remotes.CosmeticState:FireClient(player, state)
			end)
		end
	end
end

function CosmeticService:_fireResult(player: any, payload: any)
	local remotes = self.Ctx.Remotes
	if type(remotes) == "table" and remotes.CosmeticResult ~= nil then
		pcall(function()
			remotes.CosmeticResult:FireClient(player, payload)
		end)
	end
end

function CosmeticService:_markDirty(player: any)
	local adapter = self.Ctx.ProfileAdapter
	if adapter ~= nil and type(adapter.MarkDirty) == "function" then
		pcall(function()
			adapter:MarkDirty(player)
		end)
	end
end

function CosmeticService:GetState(player: any): any
	local profile = self:_profile(player)
	if profile == nil or self.Catalog == nil or self.Rules == nil then
		return { Available = false, EquippedCosmetics = {}, UnlockedCosmetics = {}, Cosmetics = {}, Order = {}, Progression = {} }
	end
	local normalized = self.Rules.NormalizeState(profile)
	local context = self.Rules.BuildContext(profile)
	local resolver = self.Ctx.CosmeticAssetResolver
	local items = {}
	for _, cosmeticId in ipairs(self.Catalog.Order) do
		local def = self.Catalog.Get(cosmeticId)
		if def ~= nil then
			local equippedSlot = normalized.EquippedCosmetics[def.Slot]
			table.insert(items, {
				Id = def.Id,
				Slot = def.Slot,
				DisplayName = def.DisplayName,
				Description = def.Description,
				Rarity = def.Rarity,
				AssetKey = def.AssetKey,
				IconKey = def.IconKey,
				Unlock = {
					Type = def.Unlock.Type,
					Rank = def.Unlock.Rank,
					Key = def.Unlock.Key,
					Count = def.Unlock.Count,
				},
				Unlocked = normalized.UnlockedCosmetics[cosmeticId] == true,
				Eligible = self.Catalog.MeetsUnlockCondition(cosmeticId, context) == true,
				Equipped = equippedSlot == cosmeticId,
				Ready = self.Rules.IsAssetReady(cosmeticId, resolver),
			})
		end
	end
	local progression = {}
	if self.UnlockCatalog ~= nil then
		for _, unlockId in ipairs(self.UnlockCatalog.Order) do
			local def = self.UnlockCatalog.Get(unlockId)
			if def ~= nil then
				table.insert(progression, {
					Id = def.Id,
					Category = def.Category,
					DisplayName = def.DisplayName,
					Description = def.Description,
					Effect = { Key = def.Effect.Key, Value = def.Effect.Value },
					Requirement = {
						Type = def.Requirement.Type,
						Rank = def.Requirement.Rank,
						Key = def.Requirement.Key,
						Count = def.Requirement.Count,
					},
					Prerequisite = def.Prerequisite,
					Unlocked = normalized.ProgressionUnlocks[unlockId] == true,
					Eligible = self.UnlockCatalog.MeetsRequirement(unlockId, context) == true,
				})
			end
		end
	end
	return {
		Available = true,
		Rank = context.Rank,
		SlotOrder = table.clone(self.Catalog.SlotOrder),
		UnlockedCosmetics = normalized.UnlockedCosmetics,
		EquippedCosmetics = normalized.EquippedCosmetics,
		ProgressionUnlocks = normalized.ProgressionUnlocks,
		Cosmetics = items,
		Progression = progression,
	}
end

function CosmeticService:SendState(player: any)
	if not self:_validPlayer(player) then
		return
	end
	local remotes = self.Ctx.Remotes
	if type(remotes) ~= "table" or remotes.CosmeticState == nil then
		return
	end
	local state = self:GetState(player)
	pcall(function()
		remotes.CosmeticState:FireClient(player, state)
	end)
end

-- Grants every cosmetic and progression unlock whose requirement is met by
-- the persisted profile. Never reports success unless the mutation succeeds.
function CosmeticService:UnlockEligible(player: any): (boolean, any)
	if not self:_validPlayer(player) then
		return false, "PlayerUnavailable"
	end
	local adapter = self.Ctx.ProfileAdapter
	if adapter == nil or type(adapter.Mutate) ~= "function" or self.Rules == nil then
		return false, "ProfileUnavailable"
	end
	local ok, result = adapter:Mutate(player, function(profile)
		local applied = self.Rules.ApplyUnlocks(profile)
		return profile, applied
	end)
	if not ok or type(result) ~= "table" then
		return false, "ProfileUnavailable"
	end
	local profile = self:_profile(player)
	if profile ~= nil then
		self:_emit(player, profile)
	end
	if self.Ctx.Analytics ~= nil and type(self.Ctx.Analytics.Log) == "function" then
		for _, cosmeticId in ipairs(result.NewCosmetics or {}) do
			pcall(function()
				self.Ctx.Analytics.Log(player, "CosmeticUnlocked", cosmeticId)
			end)
		end
		for _, unlockId in ipairs(result.NewProgressionUnlocks or {}) do
			pcall(function()
				self.Ctx.Analytics.Log(player, "ProgressionUnlocked", unlockId)
			end)
		end
	end
	return true, result
end

function CosmeticService:UnlockCosmetic(player: any, cosmeticId: any): (boolean, any)
	if not self:_validPlayer(player) then
		return false, "PlayerUnavailable"
	end
	if self.Catalog == nil or self.Rules == nil then
		return false, "CosmeticCatalogUnavailable"
	end
	local def = self.Catalog.Get(cosmeticId)
	if def == nil then
		return false, "UnknownCosmetic"
	end
	local adapter = self.Ctx.ProfileAdapter
	if adapter == nil or type(adapter.Mutate) ~= "function" then
		return false, "ProfileUnavailable"
	end
	local ok, result = adapter:Mutate(player, function(profile)
		self.Rules.NormalizeState(profile)
		if type(profile.UnlockedCosmetics) ~= "table" then
			profile.UnlockedCosmetics = {}
		end
		if profile.UnlockedCosmetics[def.Id] == true then
			return profile, {
				Success = true,
				CosmeticId = def.Id,
				AlreadyUnlocked = true,
				NewlyUnlocked = {},
				NewProgressionUnlocks = {},
			}
		end
		local context = self.Rules.BuildContext(profile)
		if not self.Catalog.MeetsUnlockCondition(def.Id, context) then
			return profile, { Success = false, Reason = "Cosmetic is locked: " .. tostring(def.Id) }
		end
		local applied = self.Rules.ApplyUnlocks(profile)
		if profile.UnlockedCosmetics[def.Id] ~= true then
			return profile, { Success = false, Reason = "Cosmetic is locked: " .. tostring(def.Id) }
		end
		return profile, {
			Success = true,
			CosmeticId = def.Id,
			AlreadyUnlocked = false,
			NewlyUnlocked = applied.NewCosmetics,
			NewProgressionUnlocks = applied.NewProgressionUnlocks,
		}
	end)
	if not ok or type(result) ~= "table" then
		return false, "ProfileUnavailable"
	end
	if result.Success ~= true then
		return false, tostring(result.Reason or "UnlockFailed")
	end
	self:_markDirty(player)
	local profile = self:_profile(player)
	if profile ~= nil then
		self:_emit(player, profile)
	end
	if not result.AlreadyUnlocked and self.Ctx.Analytics ~= nil and type(self.Ctx.Analytics.Log) == "function" then
		pcall(function()
			self.Ctx.Analytics.Log(player, "CosmeticUnlocked", def.Id)
		end)
	end
	return true, result
end

function CosmeticService:EquipCosmetic(player: any, cosmeticId: any): (boolean, any)
	if not self:_validPlayer(player) then
		return false, "PlayerUnavailable"
	end
	if self.Catalog == nil or self.Rules == nil then
		return false, "CosmeticCatalogUnavailable"
	end
	local def = self.Catalog.Get(cosmeticId)
	if def == nil then
		return false, "UnknownCosmetic"
	end
	local adapter = self.Ctx.ProfileAdapter
	if adapter == nil or type(adapter.Mutate) ~= "function" then
		return false, "ProfileUnavailable"
	end
	local resolver = self.Ctx.CosmeticAssetResolver
	local ok, result = adapter:Mutate(player, function(profile)
		local applied, detail = self.Rules.ResolveEquip(profile, def.Id, { AssetResolver = resolver })
		if not applied then
			return profile, { Success = false, Reason = tostring(detail or "EquipFailed") }
		end
		detail.Success = true
		return profile, detail
	end)
	if not ok or type(result) ~= "table" then
		return false, "ProfileUnavailable"
	end
	if result.Success ~= true then
		return false, tostring(result.Reason or "EquipFailed")
	end
	self:_markDirty(player)
	local profile = self:_profile(player)
	if profile ~= nil then
		self:_emit(player, profile)
	end
	if self.Ctx.Analytics ~= nil and type(self.Ctx.Analytics.Log) == "function" then
		pcall(function()
			self.Ctx.Analytics.Log(player, "CosmeticEquipped", def.Id)
		end)
	end
	return true, result
end

function CosmeticService:UnequipCosmetic(player: any, slot: any): (boolean, any)
	if not self:_validPlayer(player) then
		return false, "PlayerUnavailable"
	end
	if self.Catalog == nil or self.Rules == nil then
		return false, "CosmeticCatalogUnavailable"
	end
	if not self.Catalog.IsValidSlot(slot) then
		return false, "UnknownSlot"
	end
	local adapter = self.Ctx.ProfileAdapter
	if adapter == nil or type(adapter.Mutate) ~= "function" then
		return false, "ProfileUnavailable"
	end
	local ok, result = adapter:Mutate(player, function(profile)
		local applied, detail = self.Rules.ResolveUnequip(profile, slot)
		if not applied then
			return profile, { Success = false, Reason = tostring(detail or "UnequipFailed") }
		end
		detail.Success = true
		return profile, detail
	end)
	if not ok or type(result) ~= "table" then
		return false, "ProfileUnavailable"
	end
	if result.Success ~= true then
		return false, tostring(result.Reason or "UnequipFailed")
	end
	self:_markDirty(player)
	local profile = self:_profile(player)
	if profile ~= nil then
		self:_emit(player, profile)
	end
	if self.Ctx.Analytics ~= nil and type(self.Ctx.Analytics.Log) == "function" then
		pcall(function()
			self.Ctx.Analytics.Log(player, "CosmeticUnequipped", tostring(slot))
		end)
	end
	return true, result
end

-- Remote entry point with strict payload allowlist + per-player rate limit.
function CosmeticService:RequestAction(player: any, payload: any): boolean
	if not self:_validPlayer(player) then
		return false
	end
	local now = os.clock()
	if now - (self.LastRequest[player] or -math.huge) < 0.25 then
		return false
	end
	self.LastRequest[player] = now
	local clean = if self.Rules ~= nil then self.Rules.SanitizePayload(payload) else nil
	if clean == nil then
		self:_fireResult(player, { Success = false, Action = "Invalid", Reason = "InvalidRequest" })
		return false
	end
	if clean.Action == "Equip" then
		local ok, detail = self:EquipCosmetic(player, clean.CosmeticId)
		if ok then
			self:_fireResult(player, {
				Success = true,
				Action = "Equip",
				CosmeticId = clean.CosmeticId,
				Slot = clean.Slot,
				PreviousId = if type(detail) == "table" then detail.PreviousId else nil,
				EquippedCosmetics = if type(detail) == "table" then detail.Equipped else nil,
			})
			return true
		end
		self:_fireResult(player, { Success = false, Action = "Equip", CosmeticId = clean.CosmeticId, Reason = tostring(detail) })
		return false
	end
	local ok, detail = self:UnequipCosmetic(player, clean.Slot)
	if ok then
		self:_fireResult(player, {
			Success = true,
			Action = "Unequip",
			Slot = clean.Slot,
			RemovedId = if type(detail) == "table" then detail.RemovedId else nil,
			EquippedCosmetics = if type(detail) == "table" then detail.Equipped else nil,
		})
		return true
	end
	self:_fireResult(player, { Success = false, Action = "Unequip", Slot = clean.Slot, Reason = tostring(detail) })
	return false
end

function CosmeticService:Start()
	local remotes = self.Ctx.Remotes
	if type(remotes) ~= "table" or remotes.CosmeticRequest == nil then
		return
	end
	self.Connection = remotes.CosmeticRequest.OnServerEvent:Connect(function(player: any, payload: any)
		if not self:_validPlayer(player) or type(payload) ~= "table" then
			return
		end
		pcall(function()
			self:RequestAction(player, payload)
		end)
	end)
end

function CosmeticService:RemovePlayer(player: any)
	self.LastRequest[player] = nil
end

function CosmeticService:Stop()
	if self.Connection ~= nil then
		pcall(function()
			self.Connection:Disconnect()
		end)
		self.Connection = nil
	end
	self.LastRequest = {}
end

return CosmeticService
