--!strict
--[[
TutorialService - contextual first-voyage tips (not quests). Shows a known tip
once per profile, rate-limited; dismissal persists TutorialSeen via the single
ProfileAdapter. Triggers come only from trusted server gameplay events.
]]

local Players = game:GetService("Players")
local Workspace = game:GetService("Workspace")

local TutorialService = {}
TutorialService.__index = TutorialService

function TutorialService.new(ctx: any)
	local self = setmetatable({}, TutorialService)
	self.Ctx = ctx
	self.Catalog = ctx.TutorialCatalog
	self.LastCue = {}
	self.ActiveTip = {}
	self.DismissRate = {}
	return self
end

function TutorialService:_isSeen(profile: any, tipId: string): boolean
	return type(profile) == "table" and type(profile.TutorialSeen) == "table" and profile.TutorialSeen[tipId] == true
end

function TutorialService:Show(player: Player, tipId: string): boolean
	if player == nil or player.Parent ~= Players then
		return false
	end
	local catalog = self.Catalog
	local tip = catalog ~= nil and catalog.Tips and catalog.Tips[tipId] or nil
	if tip == nil then
		return false
	end
	local adapter = self.Ctx.ProfileAdapter
	if adapter == nil then
		return false
	end
	local profile = adapter:Get(player)
	if profile == nil or self:_isSeen(profile, tipId) then
		return false
	end
	local now = os.clock()
	if now - (self.LastCue[player] or 0) < 7 then
		return false
	end
	if self.ActiveTip[player] ~= nil and Workspace:GetServerTimeNow() < (self.ActiveTip[player].ExpiresAt or 0) then
		return false
	end
	self.LastCue[player] = now
	local expiresAt = Workspace:GetServerTimeNow() + 10
	self.ActiveTip[player] = { TipId = tipId, ExpiresAt = expiresAt }
	if self.Ctx.Remotes ~= nil and self.Ctx.Remotes.TutorialCue ~= nil then
		pcall(function()
			self.Ctx.Remotes.TutorialCue:FireClient(player, {
				TipId = tipId,
				Title = tip.Title,
				Body = tip.Body,
				ExpiresAt = expiresAt,
			})
		end)
	end
	if self.Ctx.ServiceUtil ~= nil then
		self.Ctx.ServiceUtil.incrementCounter("QA_TutorialCuesShown", 1)
	end
	return true
end

--- Re-send an unexpired active cue to a late-joining/reloading client. Safe to
--- call repeatedly; returns true only when a cue is actually emitted.
function TutorialService:ResendActive(player: Player): boolean
	if player == nil or player.Parent ~= Players then
		return false
	end
	local active = self.ActiveTip[player]
	if type(active) ~= "table" or type(active.TipId) ~= "string" then
		return false
	end
	if Workspace:GetServerTimeNow() >= (tonumber(active.ExpiresAt) or 0) then
		self.ActiveTip[player] = nil
		return false
	end
	local catalog = self.Catalog
	local tip = catalog ~= nil and catalog.Tips and catalog.Tips[active.TipId] or nil
	if tip == nil then
		return false
	end
	if self.Ctx.Remotes ~= nil and self.Ctx.Remotes.TutorialCue ~= nil then
		pcall(function()
			self.Ctx.Remotes.TutorialCue:FireClient(player, {
				TipId = active.TipId,
				Title = tip.Title,
				Body = tip.Body,
				ExpiresAt = active.ExpiresAt,
				Resent = true,
			})
		end)
		return true
	end
	return false
end

function TutorialService:Dismiss(player: Player, tipId: string): boolean
	if player == nil or player.Parent ~= Players or type(tipId) ~= "string" or #tipId < 1 or #tipId > 48 then
		return false
	end
	local catalog = self.Catalog
	if catalog == nil or catalog.Tips[tipId] == nil then
		return false
	end
	local now = os.clock()
	if now - (self.DismissRate[player] or 0) < 0.25 then
		return false
	end
	self.DismissRate[player] = now
	local adapter = self.Ctx.ProfileAdapter
	if adapter == nil then
		return false
	end
	local ok = adapter:Mutate(player, function(profile)
		profile.TutorialSeen = type(profile.TutorialSeen) == "table" and profile.TutorialSeen or {}
		profile.TutorialSeen[tipId] = true
		return profile, true
	end)
	if ok then
		adapter:MarkDirty(player)
		if self.ActiveTip[player] ~= nil and self.ActiveTip[player].TipId == tipId then
			self.ActiveTip[player] = nil
		end
	end
	return ok
end

function TutorialService:Start()
	if self.Ctx.Remotes ~= nil and self.Ctx.Remotes.TutorialDismiss ~= nil then
		self.Ctx.Remotes.TutorialDismiss.OnServerEvent:Connect(function(player, tipId)
			if type(tipId) ~= "string" or #tipId < 1 or #tipId > 48 then
				return
			end
			pcall(function()
				self:Dismiss(player, tipId)
			end)
		end)
	end
end

function TutorialService:RemovePlayer(player: Player)
	self.LastCue[player] = nil
	self.ActiveTip[player] = nil
	self.DismissRate[player] = nil
end

function TutorialService:Stop()
	table.clear(self.LastCue)
	table.clear(self.ActiveTip)
	table.clear(self.DismissRate)
end

return TutorialService
