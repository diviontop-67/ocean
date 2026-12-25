--!strict
--[[
VoyageSettlementService - detects tunnel return overlap and ship-loss rescue,
then settles rewards exactly once per VoyageSessionId using SettlementRules in
the same profile mutation as Marks/XP. Frozen retry payload; debrief fires only
after successful profile writes.
]]

local Players = game:GetService("Players")
local Workspace = game:GetService("Workspace")
local CollectionService = game:GetService("CollectionService")
local RunService = game:GetService("RunService")

local VoyageSettlementService = {}
VoyageSettlementService.__index = VoyageSettlementService

function VoyageSettlementService.new(ctx: any)
	local self = setmetatable({}, VoyageSettlementService)
	self.Ctx = ctx
	self.StateBySession = {}
	self.Frozen = {}
	self.RetryCounts = {}
	self.Connection = nil
	self.CheckAccum = 0
	self.Rescuing = false
	return self
end

function VoyageSettlementService:_getReturnZone(): BasePart?
	for _, inst in ipairs(CollectionService:GetTagged("TT_TunnelReturnZone")) do
		if inst:IsA("BasePart") and inst:IsDescendantOf(Workspace) then
			return inst
		end
	end
	return nil
end

function VoyageSettlementService:_shipInReturnZone(): boolean
	local root = self.Ctx.ServiceUtil ~= nil and self.Ctx.ServiceUtil.getShipRoot() or nil
	local zone = self:_getReturnZone()
	if root == nil or zone == nil then
		return false
	end
	local localPos = zone.CFrame:PointToObjectSpace(root.Position)
	local half = zone.Size * 0.5
	local inside = math.abs(localPos.X) <= half.X and math.abs(localPos.Y) <= half.Y and math.abs(localPos.Z) <= half.Z
	if not inside then
		return false
	end
	local ok, vel = pcall(function()
		return root.AssemblyLinearVelocity
	end)
	if ok and typeof(vel) == "Vector3" then
		local speed = Vector3.new(vel.X, 0, vel.Z).Magnitude
		local limit = tonumber(zone:GetAttribute("SpeedLimit")) or 14
		if speed > limit then
			return false
		end
	end
	-- Stern must be inside/near the zone; imported/placeholder ships use stern ref if present.
	local ship = self.Ctx.ServiceUtil.getShipModel()
	local stern = ship ~= nil and ship:FindFirstChild("SternRef", true) or nil
	if stern ~= nil and stern:IsA("BasePart") then
		local sp = zone.CFrame:PointToObjectSpace(stern.Position)
		if math.abs(sp.X) > half.X + 4 or math.abs(sp.Z) > half.Z + 4 then
			return false
		end
	end
	return true
end

function VoyageSettlementService:_crew(sessionId: string): { Player }
	return self.Ctx.ServiceUtil ~= nil and self.Ctx.ServiceUtil.getCrewPlayersInSession(sessionId) or {}
end

function VoyageSettlementService:_fireDebrief(sessionId: string, payload: any)
	-- Persist the bounded voyage logbook summary once per settled session.
	if self.Ctx ~= nil and self.Ctx.VoyageLogbook ~= nil and type(self.Ctx.VoyageLogbook.RecordDebrief) == "function" then
		pcall(function()
			self.Ctx.VoyageLogbook:RecordDebrief(sessionId, payload)
		end)
	end
	for _, player in ipairs(self:_crew(sessionId)) do
		if player.Parent == Players and self.Ctx.Remotes ~= nil and self.Ctx.Remotes.VoyageDebrief ~= nil then
			pcall(function()
				self.Ctx.Remotes.VoyageDebrief:FireClient(player, payload)
			end)
		end
	end
end

function VoyageSettlementService:_buildFrozen(sessionId: string, outcome: string)
	local cargoResult = if outcome == "Returned" and self.Ctx.Cargo ~= nil
		then self.Ctx.Cargo:CalculateBankedRewards(sessionId)
		else { Marks = 0, CaptainXP = 0 }
	local rewardsCfg = self.Ctx.ProgressionConfig and self.Ctx.ProgressionConfig.Rewards or {}
	local completionXP = if outcome == "Returned" then (rewardsCfg.VoyageReturnedXP or 50) else (rewardsCfg.VoyageLostXP or 10)
	local cargoSummary = if self.Ctx.Cargo ~= nil then self.Ctx.Cargo:GetSummary(sessionId) else { UsedUnits = 0, MaxUnits = 100, EstimatedMarks = 0, Items = {} }
	local monsterOutcome = self.Ctx.Monsters ~= nil and self.Ctx.Monsters:GetLastOutcome() or nil
	local fishTotals = if self.Ctx.Inventory ~= nil and type(self.Ctx.Inventory.GetSessionTotals) == "function"
		then self.Ctx.Inventory:GetSessionTotals()
		else { Caught = 0, Cooked = 0 }
	local discoveries = if self.Ctx.Progression ~= nil and type(self.Ctx.Progression.GetVoyageDiscoveries) == "function"
		then self.Ctx.Progression:GetVoyageDiscoveries(sessionId)
		else { Places = {}, Fish = {}, Monsters = {} }
	local rankBefore = nil
	if self.Ctx.ProfileAdapter ~= nil then
		for _, player in ipairs(self:_crew(sessionId)) do
			local profile = self.Ctx.ProfileAdapter:Get(player)
			if type(profile) == "table" then
				rankBefore = tonumber(profile.CaptainRank) or 1
				break
			end
		end
	end
	return {
		SessionId = sessionId,
		Outcome = outcome,
		Rewards = {
			Marks = math.max(0, math.floor(tonumber(cargoResult.Marks) or 0)),
			CaptainXP = completionXP + math.max(0, math.floor(tonumber(cargoResult.CaptainXP) or 0)),
		},
		CargoSummary = cargoSummary,
		MonsterOutcome = monsterOutcome or "None",
		FishCaught = math.max(0, math.floor(tonumber(fishTotals.Caught) or 0)),
		FishCooked = math.max(0, math.floor(tonumber(fishTotals.Cooked) or 0)),
		NewDiscoveries = discoveries,
		CaptainRankBefore = rankBefore,
		CreatedAt = Workspace:GetServerTimeNow(),
	}
end

function VoyageSettlementService:_applyOnce(sessionId: string, frozen: any): (boolean, any)
	local adapter = self.Ctx.ProfileAdapter
	local rules = self.Ctx.SettlementRules
	if adapter == nil or rules == nil then
		return false, "Settlement unavailable."
	end
	local crew = self:_crew(sessionId)
	local results = {}
	local allSucceeded = true
	for _, player in ipairs(crew) do
		if player.Parent == Players then
			local ok, result = adapter:Mutate(player, function(profile)
				local applied, detail = rules.Apply(profile, sessionId, frozen.Rewards, frozen.Outcome)
				if not applied and tostring(detail) ~= "Already settled." then
					return profile, { Success = false, Detail = detail }
				end
				return profile, {
					Success = true,
					AppliedNow = applied,
					Detail = detail,
					Marks = profile.Marks,
					CaptainXP = profile.CaptainXP,
					CaptainRank = profile.CaptainRank,
				}
			end)
			local detail = if type(result) == "table" then result else { Success = false }
			results[player.UserId] = detail
			if not ok or detail.Success ~= true then
				allSucceeded = false
			end
		end
	end
	return allSucceeded, results
end

function VoyageSettlementService:_finalize(sessionId: string, frozen: any, playerResults: any)
	local outcome = frozen.Outcome
	if outcome == "Returned" then
		if self.Ctx.Cargo ~= nil then
			self.Ctx.Cargo:MarkBanked(sessionId)
		end
		if self.Ctx.Voyage ~= nil then
			self.Ctx.Voyage:CompleteReturn()
		end
	else
		if self.Ctx.Cargo ~= nil then
			self.Ctx.Cargo:DiscardUnbanked(sessionId)
		end
		self:_rescueShipToTunnel()
		if self.Ctx.Voyage ~= nil then
			if self.Ctx.Voyage.Phase ~= "RescuedAfterShipLoss" then
				self.Ctx.Voyage:BeginRescue()
			end
			if self.Ctx.Voyage.Phase == "RescuedAfterShipLoss" then
				self.Ctx.Voyage:SetPhase("Debrief")
			end
		end
	end
	self.StateBySession[sessionId] = "Settled"
	local payload = {
		SessionId = sessionId,
		Outcome = outcome,
		MarksEarned = frozen.Rewards.Marks,
		CaptainXPEarned = frozen.Rewards.CaptainXP,
		CargoSummary = frozen.CargoSummary,
		MonsterOutcome = frozen.MonsterOutcome,
		FishCaught = frozen.FishCaught or 0,
		FishCooked = frozen.FishCooked or 0,
		NewDiscoveries = frozen.NewDiscoveries,
		CaptainRankBefore = frozen.CaptainRankBefore,
		Players = playerResults,
		ServerTime = Workspace:GetServerTimeNow(),
	}
	self:_fireDebrief(sessionId, payload)
	self.Frozen[sessionId] = nil
	if self.Ctx.Analytics ~= nil then
		local crewNow = self:_crew(sessionId)
		local primary = crewNow[1]
		self.Ctx.Analytics.Log(primary, if outcome == "Returned" then "VoyageReturned" else "VoyageLost", 1)
		if outcome == "Returned" then
			for _, p in ipairs(crewNow) do
				self.Ctx.Analytics.LogFunnel(p, "FirstReturn")
			end
		end
	end
	if self.Ctx.ServiceUtil ~= nil then
		self.Ctx.ServiceUtil.incrementCounter(if outcome == "Returned" then "QA_SettlementsReturned" else "QA_SettlementsLost", 1)
		self.Ctx.ServiceUtil.setDebugAttribute("LastSettlementOutcome", outcome)
		self.Ctx.ServiceUtil.setDebugAttribute("LastSettlementSession", sessionId)
	end
	if self.Ctx.CleanupRegistry ~= nil then
		-- Let the debrief replicate first; cleanup session-scoped gameplay state.
		task.delay(0.2, function()
			pcall(function()
				self.Ctx.CleanupRegistry:Run(sessionId)
			end)
		end)
	end
	if self.Ctx.Tutorial ~= nil then
		for _, player in ipairs(self:_crew(sessionId)) do
			pcall(function()
				self.Ctx.Tutorial:Show(player, "Return")
			end)
		end
	end
end

function VoyageSettlementService:Settle(sessionId: string, outcome: string): boolean
	if type(sessionId) ~= "string" or sessionId == "" then
		return false
	end
	local state = self.StateBySession[sessionId]
	if state == "Settling" or state == "Settled" or state == "Failed" then
		return false
	end
	local frozen = self.Frozen[sessionId]
	if frozen == nil then
		frozen = self:_buildFrozen(sessionId, outcome)
		self.Frozen[sessionId] = frozen
	end
	self.StateBySession[sessionId] = "Settling"
	local applyOk, applySucceeded, results = pcall(self._applyOnce, self, sessionId, frozen)
	local ok = applyOk and applySucceeded == true
	if not applyOk then
		warn("[VoyageSettlementService] apply failed for " .. sessionId .. ": " .. tostring(results))
	end
	if ok then
		local finalOk, finalErr = pcall(self._finalize, self, sessionId, frozen, results)
		if finalOk then
			return true
		end
		warn("[VoyageSettlementService] finalize failed for " .. sessionId .. ": " .. tostring(finalErr))
	end
	-- RetryPending: frozen payload stays identical across retries.
	self.StateBySession[sessionId] = "RetryPending"
	local attempt = (self.RetryCounts[sessionId] or 0) + 1
	self.RetryCounts[sessionId] = attempt
	local maxRetries = (self.Ctx.GameConfig and self.Ctx.GameConfig.Limits.SettlementRetryLimit) or 3
	if attempt > maxRetries then
		warn("[VoyageSettlementService] settlement retry limit reached for " .. sessionId)
		self.StateBySession[sessionId] = "Failed"
		if self.Ctx.Voyage ~= nil and self.Ctx.Voyage.Phase == "ReturningToTunnel" then
			pcall(function()
				self.Ctx.Voyage:CompleteReturn()
			end)
		end
		if self.Ctx.CleanupRegistry ~= nil then
			task.delay(0.2, function()
				pcall(function()
					self.Ctx.CleanupRegistry:Run(sessionId)
				end)
			end)
		end
		self:_fireDebrief(sessionId, {
			SessionId = sessionId,
			Outcome = "SaveFailed",
			Message = "Reward saving failed; cargo was not banked. Please rejoin or contact support.",
			ServerTime = Workspace:GetServerTimeNow(),
		})
		return false
	end
	task.delay(1.5 * attempt, function()
		if self.StateBySession[sessionId] == "RetryPending" then
			self:Settle(sessionId, outcome)
		end
	end)
	return false
end

function VoyageSettlementService:_rescueShipToTunnel()
	local root = self.Ctx.ServiceUtil ~= nil and self.Ctx.ServiceUtil.getShipRoot() or nil
	if root == nil then
		return
	end
	local config = self.Ctx.GameConfig
	local spawn = if config ~= nil and config.Tunnel ~= nil then config.Tunnel.Spawn else Vector3.new(-420, 0.5, 398)
	local ok, cf = pcall(function()
		return CFrame.new(spawn)
	end)
	if ok then
		pcall(function()
			root.AssemblyLinearVelocity = Vector3.zero
			root.AssemblyAngularVelocity = Vector3.zero
			if self.Ctx.ServiceUtil.getShipModel() ~= nil then
				self.Ctx.ServiceUtil.getShipModel():PivotTo(cf)
			end
			root.CFrame = cf
		end)
	end
end

function VoyageSettlementService:HandleShipLost(reason: string?)
	local sessionId = self.Ctx.Voyage ~= nil and self.Ctx.Voyage.SessionId or nil
	if type(sessionId) ~= "string" then
		return false
	end
	if self.StateBySession[sessionId] == "Settling" or self.StateBySession[sessionId] == "Settled" then
		return false
	end
	if self.Ctx.Voyage ~= nil then
		if self.Ctx.Voyage.Phase ~= "ReturningToTunnel" and self.Ctx.Voyage.Phase ~= "Debrief" then
			self.Ctx.Voyage:BeginReturn()
		end
	end
	if self.Ctx.Monsters ~= nil and self.Ctx.Monsters:IsEncounterActive() then
		pcall(function()
			self.Ctx.Monsters:ForceResolve("Escaped")
		end)
	end
	return self:Settle(sessionId, "Lost")
end

function VoyageSettlementService:CheckReturn()
	local voyage = self.Ctx.Voyage
	if voyage == nil or voyage.SessionId == nil then
		return
	end
	local phase = voyage.Phase
	if phase ~= "ActiveVoyage" and phase ~= "MonsterEncounter" and phase ~= "ReturningToTunnel" then
		return
	end
	if not self:_shipInReturnZone() then
		return
	end
	if self.StateBySession[voyage.SessionId] == "Settling" or self.StateBySession[voyage.SessionId] == "Settled" or self.StateBySession[voyage.SessionId] == "Failed" then
		return
	end
	-- Guaranteed major encounter: if the crew reaches the tunnel before the
	-- first monster has appeared, reveal it immediately and wait for the
	-- encounter to resolve before banking/returning. Never silently skip it.
	local monsters = self.Ctx.Monsters
	if monsters ~= nil and (phase == "ActiveVoyage" or phase == "MonsterEncounter") then
		if type(monsters.HasPendingGuaranteedAppearance) == "function" and monsters:HasPendingGuaranteedAppearance() then
			monsters:ForceGuaranteedAppearance()
			return
		end
		if phase == "MonsterEncounter" and monsters:IsEncounterActive() then
			return
		end
	end
	if voyage.Phase ~= "ReturningToTunnel" then
		voyage:BeginReturn()
	end
	if self.Ctx.Tutorial ~= nil then
		for _, player in ipairs(self:_crew(voyage.SessionId)) do
			pcall(function()
				self.Ctx.Tutorial:Show(player, "Return")
			end)
		end
	end
	self:Settle(voyage.SessionId, "Returned")
end

function VoyageSettlementService:ForceSettle(outcome: string?): boolean
	local sessionId = self.Ctx.Voyage ~= nil and self.Ctx.Voyage.SessionId or nil
	if type(sessionId) ~= "string" then
		return false
	end
	local chosen = if outcome == "Lost" then "Lost" else "Returned"
	if chosen == "Returned" and self.Ctx.Voyage ~= nil then
		if self.Ctx.Voyage.Phase ~= "ReturningToTunnel" then
			self.Ctx.Voyage:BeginReturn()
		end
	end
	return self:Settle(sessionId, chosen)
end

function VoyageSettlementService:ResetSession(sessionId: string?)
	if type(sessionId) == "string" then
		self.StateBySession[sessionId] = nil
		self.Frozen[sessionId] = nil
		self.RetryCounts[sessionId] = nil
	end
end

function VoyageSettlementService:Start()
	if self.Connection ~= nil then
		return
	end
	self.Connection = RunService.Heartbeat:Connect(function(dt)
		self.CheckAccum += math.clamp(dt, 0, 0.5)
		if self.CheckAccum < 0.2 then
			return
		end
		self.CheckAccum = 0
		pcall(function()
			self:CheckReturn()
		end)
	end)
end

function VoyageSettlementService:Stop()
	if self.Connection ~= nil then
		pcall(function()
			self.Connection:Disconnect()
		end)
		self.Connection = nil
	end
end

return VoyageSettlementService
