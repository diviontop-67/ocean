--!strict
--[[
CrewSignalService - allowlisted crew callout relay scoped to the same voyage
session. No free text; client sends only a signal id. Position is derived on
the server from the player's character or ship root.
]]

local Players = game:GetService("Players")
local Workspace = game:GetService("Workspace")

local CrewSignalService = {}
CrewSignalService.__index = CrewSignalService

function CrewSignalService.new(ctx: any)
	local self = setmetatable({}, CrewSignalService)
	self.Ctx = ctx
	self.Catalog = ctx.CrewSignalCatalog
	self.Cooldowns = {}
	self.Recent = {}
	self.Rate = ctx.RateLimiterNew and ctx.RateLimiterNew(10, 8) or nil
	return self
end

function CrewSignalService:_position(player: Player): Vector3?
	local root = self.Ctx.ServiceUtil ~= nil and self.Ctx.ServiceUtil.getCharacterRoot(player) or nil
	local shipRoot = self.Ctx.ServiceUtil ~= nil and self.Ctx.ServiceUtil.getShipRoot() or nil
	if root ~= nil and shipRoot ~= nil then
		if (root.Position - shipRoot.Position).Magnitude <= 90 then
			return root.Position
		end
		return shipRoot.Position
	end
	if root ~= nil then
		return root.Position
	end
	if shipRoot ~= nil then
		return shipRoot.Position
	end
	return nil
end

function CrewSignalService:_rateAllowed(player: Player, signalId: string, now: number): boolean
	local bySignal = self.Cooldowns[player.UserId]
	if bySignal == nil then
		bySignal = {}
		self.Cooldowns[player.UserId] = bySignal
	end
	local entry = self.Catalog.Signals[signalId]
	if entry == nil then
		return false
	end
	if now - (bySignal[signalId] or -math.huge) < entry.Cooldown then
		return false
	end
	local times = self.Recent[player.UserId]
	if times == nil then
		times = {}
		self.Recent[player.UserId] = times
	end
	local kept = {}
	for _, t in ipairs(times) do
		if now - t < 10 then
			table.insert(kept, t)
		end
	end
	if #kept >= 5 then
		self.Recent[player.UserId] = kept
		return false
	end
	table.insert(kept, now)
	self.Recent[player.UserId] = kept
	bySignal[signalId] = now
	return true
end

function CrewSignalService:HandleRequest(player: Player, signalId: any): boolean
	if player == nil or player.Parent ~= Players then
		return false
	end
	if type(signalId) ~= "string" or #signalId < 1 or #signalId > 32 then
		return false
	end
	if self.Catalog == nil or self.Catalog.Signals[signalId] == nil then
		return false
	end
	if self.Ctx.ServiceUtil == nil then
		return false
	end
	local sessionId = self.Ctx.ServiceUtil.getPlayerSessionId(player)
	if sessionId == nil or Workspace:GetAttribute("VoyageRuntimeMode") ~= "Game" then
		return false
	end
	local phase = self.Ctx.Voyage ~= nil and self.Ctx.Voyage.Phase or "AwaitingValidatedPlayers"
	if phase ~= "ActiveVoyage" and phase ~= "MonsterEncounter" and phase ~= "ReturningToTunnel" then
		return false
	end
	local now = Workspace:GetServerTimeNow()
	if not self:_rateAllowed(player, signalId, now) then
		return false
	end
	local position = self:_position(player)
	if position == nil then
		return false
	end
	local payload = {
		SignalId = signalId,
		SenderUserId = player.UserId,
		SenderDisplayName = string.sub(player.DisplayName, 1, 50),
		WorldPosition = position,
		ExpiresAt = now + 4,
	}
	local sent = 0
	for _, recipient in ipairs(self.Ctx.ServiceUtil.getCrewPlayersInSession(sessionId)) do
		if self.Ctx.Remotes ~= nil and self.Ctx.Remotes.CrewSignalBroadcast ~= nil then
			pcall(function()
				self.Ctx.Remotes.CrewSignalBroadcast:FireClient(recipient, payload)
			end)
			sent += 1
		end
	end
	if self.Ctx.ServiceUtil ~= nil then
		self.Ctx.ServiceUtil.incrementCounter("QA_CrewSignalsSent", 1)
	end
	return sent > 0
end

function CrewSignalService:Start()
	if self.Ctx.Remotes ~= nil and self.Ctx.Remotes.CrewSignalRequest ~= nil then
		self.Ctx.Remotes.CrewSignalRequest.OnServerEvent:Connect(function(player, signalId)
			if type(signalId) ~= "string" or #signalId < 1 or #signalId > 32 then
				return
			end
			pcall(function()
				self:HandleRequest(player, signalId)
			end)
		end)
	end
end

function CrewSignalService:RemovePlayer(player: Player)
	self.Cooldowns[player.UserId] = nil
	self.Recent[player.UserId] = nil
end

function CrewSignalService:Stop()
	table.clear(self.Cooldowns)
	table.clear(self.Recent)
end

return CrewSignalService
