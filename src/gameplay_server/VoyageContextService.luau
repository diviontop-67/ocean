--!strict
--[[
VoyageContextService - gameplay-layer session context and phase state machine.
Consumes validated VoyageMode / VoyageSessionId attributes from the existing
voyage backend; never creates lobbies or teleports. ActiveVoyage starts only
when the ship intro reaches NormalSailing.
]]

local Players = game:GetService("Players")
local Workspace = game:GetService("Workspace")
local HttpService = game:GetService("HttpService")

local ServiceUtil = script.Parent and require(script.Parent:WaitForChild("ServiceUtil")) or nil
local VoyageRules = if ServiceUtil ~= nil then ServiceUtil.requireShared("VoyageRules") else nil

local VoyageContextService = {}
VoyageContextService.__index = VoyageContextService

local PHASES = {
	AwaitingValidatedPlayers = true,
	TunnelPreparation = true,
	Departing = true,
	ActiveVoyage = true,
	MonsterEncounter = true,
	ReturningToTunnel = true,
	Debrief = true,
	RescuedAfterShipLoss = true,
	Aborted = true,
	Closed = true,
}

local function canTransition(fromPhase: string, toPhase: string): boolean
	if fromPhase == toPhase then
		return true
	end
	if type(VoyageRules) == "table" and type(VoyageRules.CanTransition) == "function" then
		return VoyageRules.CanTransition(fromPhase, toPhase) == true
	end
	local allowed = {
		AwaitingValidatedPlayers = { TunnelPreparation = true, Aborted = true },
		TunnelPreparation = { Departing = true, Aborted = true },
		Departing = { ActiveVoyage = true, Aborted = true },
		ActiveVoyage = { MonsterEncounter = true, ReturningToTunnel = true, RescuedAfterShipLoss = true, Aborted = true },
		MonsterEncounter = { ActiveVoyage = true, ReturningToTunnel = true, RescuedAfterShipLoss = true, Aborted = true },
		ReturningToTunnel = { Debrief = true, RescuedAfterShipLoss = true, Aborted = true },
		RescuedAfterShipLoss = { Debrief = true, Aborted = true },
		Debrief = { Closed = true, Aborted = true },
		Aborted = { Closed = true },
		Closed = {},
	}
	return allowed[fromPhase] ~= nil and allowed[fromPhase][toPhase] == true
end

function VoyageContextService.new(opts: any?)
	opts = if type(opts) == "table" then opts else {}
	local self = setmetatable({}, VoyageContextService)
	self.Phase = "AwaitingValidatedPlayers"
	self.PhaseRevision = 0
	self.SessionId = nil
	self.Seed = nil
	self.Players = {}
	self.StartedAt = nil
	self.EndedAt = nil
	self.OnPhaseChanged = opts.onPhaseChanged
	self.OnPlayerAccepted = opts.onPlayerAccepted
	self.OnSessionEnded = opts.onSessionEnded
	self.CleanupRegistry = opts.cleanupRegistry
	self.Connections = {}
	self.Started = false
	self.ReturnCommitted = false
	return self
end

function VoyageContextService:SetPhase(nextPhase: string): boolean
	if type(nextPhase) ~= "string" or not PHASES[nextPhase] then
		return false
	end
	if self.Phase == nextPhase then
		return true
	end
	if not canTransition(self.Phase, nextPhase) then
		warn(string.format("[VoyageContextService] invalid transition %s -> %s", self.Phase, nextPhase))
		return false
	end
	local previous = self.Phase
	self.Phase = nextPhase
	self.PhaseRevision = ((self.PhaseRevision or 0) + 1) % 4294967296
	pcall(function()
		Workspace:SetAttribute("TT_VoyagePhase", nextPhase)
		Workspace:SetAttribute("TT_VoyagePhaseRevision", self.PhaseRevision)
	end)
	if self.OnPhaseChanged ~= nil then
		pcall(self.OnPhaseChanged, nextPhase, previous, self)
	end
	return true
end

function VoyageContextService:_ensureSeed()
	if self.Seed ~= nil then
		return
	end
	local ok, guid = pcall(function()
		return HttpService:GenerateGUID(false)
	end)
	local text = if ok and type(guid) == "string" then guid else tostring(os.clock()) .. tostring(os.time())
	local seed = 0
	for i = 1, #text do
		seed = (seed * 31 + string.byte(text, i)) % 2147483647
	end
	if seed <= 0 then
		seed = math.max(1, math.floor(os.clock() * 100000) % 2147483647)
	end
	self.Seed = seed
	pcall(function()
		Workspace:SetAttribute("TT_VoyageSeed", seed)
	end)
end

function VoyageContextService:_acceptPlayer(player: Player): boolean
	if player == nil or player.Parent ~= Players then
		return false
	end
	if player:GetAttribute("VoyageMode") ~= "Game" then
		return false
	end
	local sessionId = player:GetAttribute("VoyageSessionId")
	if type(sessionId) ~= "string" or #sessionId < 1 or #sessionId > 64 then
		-- Older Studio solo handoffs may omit id; synthesize from Player only in Studio.
		if game:GetService("RunService"):IsStudio() then
			sessionId = "studio-" .. tostring(player.UserId) .. "-" .. tostring(os.time())
			pcall(function()
				player:SetAttribute("VoyageSessionId", sessionId)
			end)
		else
			warn("[VoyageContextService] Game player missing VoyageSessionId", player.UserId)
			return false
		end
	end
	if self.SessionId ~= nil and self.SessionId ~= sessionId then
		warn("[VoyageContextService] mixed session ids in one server", tostring(self.SessionId), tostring(sessionId))
		return false
	end
	local already = self.Players[player] == true
	self.SessionId = sessionId
	self.Players[player] = true
	pcall(function()
		Workspace:SetAttribute("TT_VoyageSessionId", sessionId)
	end)
	self:_ensureSeed()
	pcall(function()
		Workspace:SetAttribute("TT_VoyageSeed", self.Seed)
		Workspace:SetAttribute("TT_VoyagePhaseRevision", self.PhaseRevision or 0)
	end)
	if not already and self.OnPlayerAccepted ~= nil then
		pcall(self.OnPlayerAccepted, player, self)
	end
	if self.Phase == "AwaitingValidatedPlayers" then
		self:SetPhase("TunnelPreparation")
	end
	self:CheckNormalSailing()
	return true
end

function VoyageContextService:CheckNormalSailing(): ()
	if Workspace:GetAttribute("ShipIntroState") ~= "NormalSailing" then
		return
	end
	if self.Phase == "TunnelPreparation" then
		self:SetPhase("Departing")
	end
	if self.Phase == "Departing" then
		self.StartedAt = Workspace:GetServerTimeNow()
		-- Publish the start timestamp before the durable phase revision so any
		-- snapshot triggered by the phase attribute sees a complete voyage block.
		pcall(function()
			Workspace:SetAttribute("TT_VoyageStartedAt", self.StartedAt)
		end)
		if not self:SetPhase("ActiveVoyage") then
			self.StartedAt = nil
			pcall(function()
				Workspace:SetAttribute("TT_VoyageStartedAt", nil)
			end)
		end
	end
end

function VoyageContextService:Start(): ()
	if self.Started then
		return
	end
	self.Started = true
	pcall(function()
		Workspace:SetAttribute("TT_VoyagePhase", self.Phase)
		Workspace:SetAttribute("TT_VoyagePhaseRevision", self.PhaseRevision or 0)
	end)
	local function watchPlayer(player: Player)
		self:_acceptPlayer(player)
		table.insert(self.Connections, player:GetAttributeChangedSignal("VoyageMode"):Connect(function()
			self:_acceptPlayer(player)
		end))
		table.insert(self.Connections, player:GetAttributeChangedSignal("VoyageSessionId"):Connect(function()
			self:_acceptPlayer(player)
		end))
	end
	for _, player in ipairs(Players:GetPlayers()) do
		watchPlayer(player)
	end
	table.insert(self.Connections, Players.PlayerAdded:Connect(watchPlayer))
	table.insert(self.Connections, Players.PlayerRemoving:Connect(function(player)
		self.Players[player] = nil
		if self.OnPlayerRemoved ~= nil then
			pcall(self.OnPlayerRemoved, player, self)
		end
		if next(self.Players) == nil and self.Phase ~= "Closed" and self.Phase ~= "AwaitingValidatedPlayers" then
			-- All players left: run cleanup without banking cargo.
			if self.CleanupRegistry ~= nil and self.SessionId ~= nil then
				pcall(function()
					self.CleanupRegistry:Run(self.SessionId)
				end)
			end
			if self.OnSessionEnded ~= nil then
				pcall(self.OnSessionEnded, "AllPlayersLeft", self)
			end
			if self.Phase ~= "Closed" then
				self.Phase = "AwaitingValidatedPlayers"
				self.PhaseRevision = 0
				pcall(function()
					Workspace:SetAttribute("TT_VoyagePhase", self.Phase)
					Workspace:SetAttribute("TT_VoyagePhaseRevision", 0)
					Workspace:SetAttribute("TT_VoyageSeed", nil)
				end)
				if self.OnPhaseChanged ~= nil then
					pcall(self.OnPhaseChanged, self.Phase, "Previous", self)
				end
			end
			self.SessionId = nil
			self.Seed = nil
			self.StartedAt = nil
			self.ReturnCommitted = false
		end
	end))
	table.insert(self.Connections, Workspace:GetAttributeChangedSignal("ShipIntroState"):Connect(function()
		self:CheckNormalSailing()
	end))
	table.insert(self.Connections, Workspace:GetAttributeChangedSignal("VoyageRuntimeMode"):Connect(function()
		for _, player in ipairs(Players:GetPlayers()) do
			self:_acceptPlayer(player)
		end
	end))
	self:CheckNormalSailing()
end

function VoyageContextService:BeginNextVoyage(newSessionId: string): boolean
	if self.Phase ~= "Debrief" and self.Phase ~= "Closed" then
		return false
	end
	if type(newSessionId) ~= "string" or #newSessionId < 1 or #newSessionId > 64 then
		return false
	end
	if self.Phase == "Debrief" then
		self:SetPhase("Closed")
	end
	self.Phase = "AwaitingValidatedPlayers"
	self.PhaseRevision = 0
	self.SessionId = newSessionId
	self.Seed = nil
	self.Players = {}
	self.StartedAt = nil
	self.EndedAt = nil
	self.ReturnCommitted = false
	pcall(function()
		Workspace:SetAttribute("TT_VoyagePhase", self.Phase)
		Workspace:SetAttribute("TT_VoyagePhaseRevision", 0)
		Workspace:SetAttribute("TT_VoyageSeed", nil)
		Workspace:SetAttribute("TT_VoyageStartedAt", nil)
		Workspace:SetAttribute("TT_VoyageSessionId", newSessionId)
	end)
	for _, player in ipairs(Players:GetPlayers()) do
		if player:GetAttribute("VoyageMode") == "Game" then
			pcall(function()
				player:SetAttribute("VoyageSessionId", newSessionId)
			end)
			self:_acceptPlayer(player)
		end
	end
	return self.SessionId == newSessionId
end

function VoyageContextService:GetElapsed(): number
	if self.StartedAt == nil then
		return 0
	end
	return math.max(0, Workspace:GetServerTimeNow() - self.StartedAt)
end

function VoyageContextService:BeginMonsterEncounter(): boolean
	if self.Phase ~= "ActiveVoyage" then
		return false
	end
	return self:SetPhase("MonsterEncounter")
end

function VoyageContextService:ResolveMonsterEncounter(): boolean
	if self.Phase ~= "MonsterEncounter" then
		return false
	end
	return self:SetPhase("ActiveVoyage")
end

function VoyageContextService:BeginReturn(): boolean
	if self.Phase ~= "ActiveVoyage" and self.Phase ~= "MonsterEncounter" then
		return false
	end
	self.ReturnCommitted = true
	return self:SetPhase("ReturningToTunnel")
end

function VoyageContextService:CompleteReturn(): boolean
	if self.Phase ~= "ReturningToTunnel" then
		-- Allow direct ActiveVoyage -> Return path when return zone confirmed.
		if self.Phase == "ActiveVoyage" or self.Phase == "MonsterEncounter" then
			self:BeginReturn()
		end
	end
	if self.Phase ~= "ReturningToTunnel" then
		return false
	end
	self.EndedAt = Workspace:GetServerTimeNow()
	return self:SetPhase("Debrief")
end

function VoyageContextService:BeginRescue(): boolean
	if self.Phase ~= "ActiveVoyage" and self.Phase ~= "MonsterEncounter" and self.Phase ~= "ReturningToTunnel" then
		return false
	end
	self.EndedAt = Workspace:GetServerTimeNow()
	return self:SetPhase("RescuedAfterShipLoss")
end

function VoyageContextService:Abort(reason: string?): boolean
	if self.Phase == "Closed" or self.Phase == "Aborted" then
		return false
	end
	self.EndedAt = Workspace:GetServerTimeNow()
	local ok = false
	if canTransition(self.Phase, "Aborted") then
		ok = self:SetPhase("Aborted")
	else
		self.Phase = "Aborted"
		self.PhaseRevision = ((self.PhaseRevision or 0) + 1) % 4294967296
		pcall(function()
			Workspace:SetAttribute("TT_VoyagePhase", "Aborted")
			Workspace:SetAttribute("TT_VoyagePhaseRevision", self.PhaseRevision)
		end)
		if self.OnPhaseChanged ~= nil then
			pcall(self.OnPhaseChanged, "Aborted", self.Phase, self)
		end
		ok = true
	end
	if self.OnSessionEnded ~= nil then
		pcall(self.OnSessionEnded, reason or "Aborted", self)
	end
	return ok
end

function VoyageContextService:Close(): ()
	if self.Phase == "Debrief" or self.Phase == "Aborted" or self.Phase == "RescuedAfterShipLoss" then
		self:SetPhase("Closed")
	end
	for _, c in ipairs(self.Connections) do
		pcall(function()
			c:Disconnect()
		end)
	end
	table.clear(self.Connections)
end

return VoyageContextService
