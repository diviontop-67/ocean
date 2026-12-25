--!strict
--[[
VoyageLogbookService - persists the bounded voyage debrief history on player
profiles through ProfileAdapter. Records completed voyages, objective results
and notable events (e.g. underwater survey completions) as compact summaries;
the settlement remains the only authority for rewards. Bounded to
VoyageLogbook.MaxEntries entries and MaxNotableEvents events per voyage.
]]

local Players: any = nil
pcall(function()
	Players = game:GetService("Players")
end)

local VoyageLogbookService = {}
VoyageLogbookService.__index = VoyageLogbookService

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

function VoyageLogbookService.new(ctx: any)
	local self = setmetatable({}, VoyageLogbookService)
	self.Ctx = if type(ctx) == "table" then ctx else {}
	self.Logbook = requireShared(self.Ctx, "VoyageLogbook", "VoyageLogbook")
	self.LastRequest = {}
	return self
end

function VoyageLogbookService:_validPlayer(player: any): boolean
	if player == nil then
		return false
	end
	if Players ~= nil and player.Parent ~= Players then
		return false
	end
	return true
end

function VoyageLogbookService:_emit(player: any, profile: any)
	local adapter = self.Ctx.ProfileAdapter
	if adapter ~= nil and type(adapter._mirror) == "function" then
		pcall(function()
			adapter:_mirror(player, profile)
		end)
	end
	local remotes = self.Ctx.Remotes
	if type(remotes) == "table" and remotes.ProfileUpdate ~= nil and self.Ctx.Progression ~= nil and type(self.Ctx.Progression.PublicProfile) == "function" then
		local payload = self.Ctx.Progression:PublicProfile(profile)
		pcall(function()
			remotes.ProfileUpdate:FireClient(player, payload)
		end)
	end
	if type(remotes) == "table" and remotes.VoyageLogbookState ~= nil then
		local logbook = self:GetLogbook(player)
		pcall(function()
			remotes.VoyageLogbookState:FireClient(player, { VoyageLogbook = logbook })
		end)
	end
end

function VoyageLogbookService:GetLogbook(player: any): { any }
	if self.Logbook == nil then
		return {}
	end
	local adapter = self.Ctx.ProfileAdapter
	local profile = if adapter ~= nil and type(adapter.Get) == "function" then adapter:Get(player) else nil
	if type(profile) ~= "table" then
		return {}
	end
	return self.Logbook.Reconcile(profile.VoyageLogbook)
end

function VoyageLogbookService:SendLogbook(player: any): ()
	if not self:_validPlayer(player) then
		return
	end
	local remotes = self.Ctx.Remotes
	if type(remotes) ~= "table" or remotes.VoyageLogbookState == nil then
		return
	end
	local logbook = self:GetLogbook(player)
	pcall(function()
		remotes.VoyageLogbookState:FireClient(player, { VoyageLogbook = logbook })
	end)
end

function VoyageLogbookService:RecordVoyage(player: any, summary: any): boolean
	if not self:_validPlayer(player) or self.Logbook == nil then
		return false
	end
	local adapter = self.Ctx.ProfileAdapter
	if adapter == nil or type(adapter.Mutate) ~= "function" then
		return false
	end
	local entry = self.Logbook.BuildSummary(summary)
	if entry == nil then
		return false
	end
	local ok, updated = adapter:Mutate(player, function(profile)
		profile.VoyageLogbook = self.Logbook.Merge(profile.VoyageLogbook, entry)
		return profile, self.Logbook.Find(profile.VoyageLogbook, entry.SessionId)
	end)
	if not ok then
		return false
	end
	if type(adapter.MarkDirty) == "function" then
		pcall(function()
			adapter:MarkDirty(player)
		end)
	end
	local profile = if type(adapter.Get) == "function" then adapter:Get(player) else nil
	if type(profile) == "table" then
		self:_emit(player, profile)
	end
	return updated ~= nil
end

function VoyageLogbookService:RecordVoyageForSession(sessionId: any, summary: any): number
	if type(sessionId) ~= "string" or sessionId == "" or self.Logbook == nil then
		return 0
	end
	local base = if type(summary) == "table" then table.clone(summary) else {}
	base.SessionId = sessionId
	local entry = self.Logbook.BuildSummary(base)
	if entry == nil then
		return 0
	end
	local crew = {}
	if self.Ctx.ServiceUtil ~= nil and type(self.Ctx.ServiceUtil.getCrewPlayersInSession) == "function" then
		crew = self.Ctx.ServiceUtil.getCrewPlayersInSession(sessionId) or {}
	end
	if #crew == 0 and self.Ctx.ProfileAdapter ~= nil then
		-- Fall back to currently connected players if the crew lookup is absent.
		local list = if Players ~= nil and type(Players.GetPlayers) == "function" then Players:GetPlayers() else {}
		for _, candidate in ipairs(list) do
			local sessionAttr = nil
			pcall(function()
				sessionAttr = candidate:GetAttribute("VoyageSessionId")
			end)
			if sessionAttr == sessionId then
				table.insert(crew, candidate)
			end
		end
	end
	local recorded = 0
	for _, player in ipairs(crew) do
		if self:RecordVoyage(player, entry) then
			recorded += 1
		end
	end
	return recorded
end

function VoyageLogbookService:RecordObjective(player: any, sessionId: any, objective: any): boolean
	if not self:_validPlayer(player) or self.Logbook == nil then
		return false
	end
	local adapter = self.Ctx.ProfileAdapter
	if adapter == nil or type(adapter.Mutate) ~= "function" then
		return false
	end
	local ok, changed = adapter:Mutate(player, function(profile)
		profile.VoyageLogbook = self.Logbook.RecordObjective(profile.VoyageLogbook, sessionId, objective)
		return profile, true
	end)
	if not ok or changed ~= true then
		return false
	end
	local profile = if type(adapter.Get) == "function" then adapter:Get(player) else nil
	if type(profile) == "table" then
		self:_emit(player, profile)
	end
	return true
end

function VoyageLogbookService:RecordNotableEvent(player: any, sessionId: any, event: any): boolean
	if not self:_validPlayer(player) or self.Logbook == nil then
		return false
	end
	local adapter = self.Ctx.ProfileAdapter
	if adapter == nil or type(adapter.Mutate) ~= "function" then
		return false
	end
	local ok, changed = adapter:Mutate(player, function(profile)
		profile.VoyageLogbook = self.Logbook.RecordNotableEvent(profile.VoyageLogbook, sessionId, event)
		return profile, true
	end)
	if not ok or changed ~= true then
		return false
	end
	local profile = if type(adapter.Get) == "function" then adapter:Get(player) else nil
	if type(profile) == "table" then
		self:_emit(player, profile)
	end
	return true
end

-- Convenience for wiring after a successful VoyageSettlementService settle.
-- Extra fields (DurationSeconds, Objectives, ShipDamage, Crew) override the
-- debrief payload while rewards still come from the settlement payload.
function VoyageLogbookService:RecordDebrief(sessionId: any, payload: any, extra: any?): number
	if type(sessionId) ~= "string" or sessionId == "" or type(payload) ~= "table" then
		return 0
	end
	local discoveries = if type(payload.NewDiscoveries) == "table" then payload.NewDiscoveries else {}
	local cargo = if type(payload.CargoSummary) == "table" then payload.CargoSummary else {}
	local outcome = if payload.Outcome == "Returned" then "Returned" elseif payload.Outcome == "Lost" then "Lost" else "Aborted"
	local summary: any = {
		SessionId = sessionId,
		VoyageSeed = payload.VoyageSeed or payload.Seed or 0,
		Outcome = outcome,
		DurationSeconds = payload.DurationSeconds or 0,
		POIsVisited = discoveries.Places,
		Objectives = payload.Objectives or payload.ObjectiveResults,
		FishDiscovered = discoveries.Fish,
		MonsterOutcome = payload.MonsterOutcome or "None",
		CargoBanked = if outcome == "Returned" then (payload.MarksEarned or cargo.Marks or 0) else 0,
		CargoLost = if outcome == "Lost" then (payload.MarksLost or cargo.Marks or 0) else 0,
		ShipDamage = payload.ShipDamage,
		Crew = payload.Crew,
		NotableEvents = payload.NotableEvents,
		CompletedAt = payload.ServerTime or payload.CompletedAt or 0,
	}
	if type(extra) == "table" then
		for key, value in pairs(extra) do
			if key ~= "SessionId" and key ~= "Force" then
				summary[key] = value
			end
		end
	end
	if summary.Crew == nil and self.Ctx.ServiceUtil ~= nil and type(self.Ctx.ServiceUtil.getCrewPlayersInSession) == "function" then
		local names = {}
		for _, player in ipairs(self.Ctx.ServiceUtil.getCrewPlayersInSession(sessionId) or {}) do
			if type(player.Name) == "string" then
				table.insert(names, player.Name)
			end
		end
		summary.Crew = names
	end
	return self:RecordVoyageForSession(sessionId, summary)
end

function VoyageLogbookService:RemovePlayer(player: any)
	self.LastRequest[player] = nil
end

function VoyageLogbookService:Stop()
	self.LastRequest = {}
end

return VoyageLogbookService
