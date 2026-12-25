--!strict
--[[
UnderwaterSurveyService - server-authoritative underwater survey/dive loop
for Lantern Reef and the Drowned Wreck Pocket. Placement is deterministic per
session seed; the server owns dive state, safety evaluation, interaction
validation (phase, session, ship safety, depth, zone, range), completion
dedupe and reward whitelist mutation. Client sends intent only and receives
sanitized snapshots. Never rewrites UnderwaterServer/fauna; uses shared
UnderwaterConfig zones and UnderwaterSurveyRules.
]]

local Players: any = nil
local Workspace: any = nil
pcall(function()
	Players = game:GetService("Players")
end)
pcall(function()
	Workspace = game:GetService("Workspace")
end)

local UnderwaterSurveyService = {}
UnderwaterSurveyService.__index = UnderwaterSurveyService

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
	for _, path in ipairs({
		"../gameplay_shared/" .. name,
		"./../gameplay_shared/" .. name,
		"../underwater/" .. name,
		"./../underwater/" .. name,
		"./" .. name,
	}) do
		local ok, mod = pcall(require, path)
		if ok and mod ~= nil then
			return mod
		end
	end
	return nil
end

local function getAttribute(instance: any, name: string): any
	if instance == nil then
		return nil
	end
	if type(instance.GetAttribute) == "function" then
		local ok, value = pcall(instance.GetAttribute, instance, name)
		if ok then
			return value
		end
	end
	if type(instance.Attributes) == "table" then
		return instance.Attributes[name]
	end
	return nil
end

local function readPosition(instance: any): any?
	if instance == nil then
		return nil
	end
	local pos = instance.Position
	if pos ~= nil and type(pos.X) == "number" and pos.X == pos.X and type(pos.Z) == "number" and pos.Z == pos.Z then
		return pos
	end
	return nil
end

local function readHorizontalSpeed(root: any): number
	if root == nil then
		return 0
	end
	local ok, vel = pcall(function()
		return root.AssemblyLinearVelocity
	end)
	if ok and vel ~= nil and type(vel.X) == "number" and type(vel.Z) == "number" and vel.X == vel.X and vel.Z == vel.Z then
		return math.sqrt(vel.X * vel.X + vel.Z * vel.Z)
	end
	return 0
end

local function isFiniteNumber(value: any): boolean
	return type(value) == "number" and value == value and value ~= math.huge and value ~= -math.huge
end

local function isFiniteInteger(value: any): boolean
	return isFiniteNumber(value) and value == math.floor(value)
end

function UnderwaterSurveyService.new(ctx: any)
	local self = setmetatable({}, UnderwaterSurveyService)
	self.Ctx = if type(ctx) == "table" then ctx else {}
	self.Rules = requireShared(self.Ctx, "UnderwaterSurveyRules", "UnderwaterSurveyRules")
	self.Logbook = requireShared(self.Ctx, "VoyageLogbook", "VoyageLogbook")
	self.Sessions = {}
	self.LastRequest = {}
	self.Connection = nil
	return self
end

function UnderwaterSurveyService:_now(): number
	if Workspace ~= nil and type(Workspace.GetServerTimeNow) == "function" then
		local ok, now = pcall(function()
			return Workspace:GetServerTimeNow()
		end)
		if ok and isFiniteNumber(now) then
			return now
		end
	end
	return os.clock()
end

function UnderwaterSurveyService:_validPlayer(player: any): boolean
	if player == nil then
		return false
	end
	if Players ~= nil and player.Parent ~= Players then
		return false
	end
	return true
end

function UnderwaterSurveyService:_voyage(): any?
	return self.Ctx.Voyage
end

function UnderwaterSurveyService:_sessionOf(player: any): string?
	local util = self.Ctx.ServiceUtil
	if util ~= nil and type(util.getPlayerSessionId) == "function" then
		local ok, sessionId = pcall(util.getPlayerSessionId, player)
		if ok then
			if type(sessionId) == "string" and #sessionId > 0 and #sessionId <= 64 then
				return sessionId
			end
			-- Authoritative lookup rejected this player (not in Game/voyage mode).
			return nil
		end
	end
	local attr = getAttribute(player, "VoyageSessionId")
	if type(attr) == "string" and #attr > 0 and #attr <= 64 then
		return attr
	end
	local voyage = self:_voyage()
	if voyage ~= nil and type(voyage.SessionId) == "string" and #voyage.SessionId > 0 and #voyage.SessionId <= 64 then
		return voyage.SessionId
	end
	return nil
end

function UnderwaterSurveyService:_characterRoot(player: any): any?
	local util = self.Ctx.ServiceUtil
	if util ~= nil and type(util.getCharacterRoot) == "function" then
		local ok, root = pcall(util.getCharacterRoot, player)
		if ok and root ~= nil then
			return root
		end
	end
	local char = player ~= nil and player.Character or nil
	if char ~= nil then
		if type(char.FindFirstChild) == "function" then
			local ok, hrp = pcall(function()
				return char:FindFirstChild("HumanoidRootPart")
			end)
			if ok and hrp ~= nil then
				return hrp
			end
		end
		if char.PrimaryPart ~= nil then
			return char.PrimaryPart
		end
	end
	return nil
end

function UnderwaterSurveyService:_shipRoot(): any?
	local util = self.Ctx.ServiceUtil
	if util ~= nil and type(util.getShipRoot) == "function" then
		local ok, root = pcall(util.getShipRoot)
		if ok then
			return root
		end
	end
	return nil
end

function UnderwaterSurveyService:_shipSafety(zoneId: string): (boolean, string?)
	local root = self:_shipRoot()
	if root == nil then
		return false, "ShipUnavailable"
	end
	local pos = readPosition(root)
	if pos == nil then
		return false, "ShipUnavailable"
	end
	local anchorState = getAttribute(root, "TT_AnchorState")
	local anchored = anchorState == "Deployed" or getAttribute(root, "TT_AnchorHolding") == true
	local speed = readHorizontalSpeed(root)
	local ok, reason = self.Rules.EvaluateShipSafety(zoneId, pos.X, pos.Z, speed, anchored)
	return ok == true, reason
end

function UnderwaterSurveyService:_emitProfile(player: any, profile: any)
	local adapter = self.Ctx.ProfileAdapter
	if adapter ~= nil and type(adapter._mirror) == "function" then
		pcall(function()
			adapter:_mirror(player, profile)
		end)
	end
	local remotes = self.Ctx.Remotes
	if type(remotes) == "table" and remotes.ProfileUpdate ~= nil then
		local payload = nil
		if self.Ctx.Progression ~= nil and type(self.Ctx.Progression.PublicProfile) == "function" then
			payload = self.Ctx.Progression:PublicProfile(profile)
		end
		if payload ~= nil then
			pcall(function()
				remotes.ProfileUpdate:FireClient(player, payload)
			end)
		end
	end
end

function UnderwaterSurveyService:_fireResult(player: any, payload: any)
	local remotes = self.Ctx.Remotes
	if type(remotes) == "table" and remotes.UnderwaterSurveyResult ~= nil then
		pcall(function()
			remotes.UnderwaterSurveyResult:FireClient(player, payload)
		end)
	end
end

function UnderwaterSurveyService:ResetForVoyage(sessionId: any, voyageSeed: any?): any?
	if self.Rules == nil or type(sessionId) ~= "string" or #sessionId == 0 or #sessionId > 64 then
		return nil
	end
	local offset = if isFiniteInteger(voyageSeed) then voyageSeed % 1000000
		elseif isFiniteNumber(voyageSeed) then math.floor(voyageSeed) % 1000000
		else 0
	local session: any = {
		SessionId = sessionId,
		SeedOffset = offset,
		TargetsByZone = {},
		TargetsById = {},
		TargetList = {},
		Completed = {},
		Dives = {},
		StartedAt = self:_now(),
	}
	for _, zoneId in ipairs(self.Rules.DiveZoneOrder) do
		local targets = self.Rules.GenerateTargets(zoneId, { SeedOffset = offset })
		session.TargetsByZone[zoneId] = targets
		for _, target in ipairs(targets) do
			session.TargetsById[target.Id] = target
			table.insert(session.TargetList, target)
		end
	end
	self.Sessions[sessionId] = session
	return session
end

function UnderwaterSurveyService:ClearSession(sessionId: any)
	if type(sessionId) == "string" then
		self.Sessions[sessionId] = nil
	end
end

function UnderwaterSurveyService:_ensureSession(sessionId: string): any
	local session = self.Sessions[sessionId]
	if session ~= nil then
		return session
	end
	local voyage = self:_voyage()
	local seed = if voyage ~= nil then voyage.Seed else 0
	return self:ResetForVoyage(sessionId, seed)
end

function UnderwaterSurveyService:GetTargets(sessionId: any, zoneId: any?): { any }
	if self.Rules == nil or type(sessionId) ~= "string" or #sessionId == 0 then
		return {}
	end
	local session = self:_ensureSession(sessionId)
	local source: { any }
	if zoneId ~= nil then
		if not self.Rules.IsDiveZone(zoneId) then
			return {}
		end
		source = session.TargetsByZone[zoneId] or {}
	else
		source = session.TargetList
	end
	local out = {}
	for _, target in ipairs(source) do
		local copy = self.Rules.CloneTarget(target)
		if copy ~= nil then
			copy.Completed = session.Completed[target.Id] == true
			table.insert(out, copy)
		end
	end
	return out
end

function UnderwaterSurveyService:GetSnapshot(sessionId: any, player: any?): any
	if self.Rules == nil or type(sessionId) ~= "string" or #sessionId == 0 then
		return nil
	end
	local session = self:_ensureSession(sessionId)
	local zones = {}
	local total = 0
	local completed = 0
	for _, zoneId in ipairs(self.Rules.DiveZoneOrder) do
		local def = self.Rules.GetDiveZone(zoneId)
		local zoneTargets = session.TargetsByZone[zoneId] or {}
		local summary = self.Rules.GetObjectiveSummary(zoneTargets, session.Completed)
		total += summary.Total
		completed += summary.Completed
		table.insert(zones, {
			ZoneId = zoneId,
			DisplayName = if def ~= nil then def.DisplayName else zoneId,
			Targets = self:GetTargets(sessionId, zoneId),
			Summary = summary,
		})
	end
	local dive = if player ~= nil then session.Dives[player] else nil
	local diveCopy = nil
	if type(dive) == "table" then
		diveCopy = {
			PlayerId = dive.PlayerId,
			ZoneId = dive.ZoneId,
			StartedAt = dive.StartedAt,
			MaxSeconds = dive.MaxSeconds,
		}
	end
	local voyage = self:_voyage()
	return {
		SessionId = sessionId,
		Phase = if voyage ~= nil then voyage.Phase else nil,
		MeanWaterLevel = self.Rules.MeanWaterLevel,
		Zones = zones,
		ZoneOrder = table.clone(self.Rules.DiveZoneOrder),
		ObjectiveSummary = { Total = total, Completed = completed, Remaining = total - completed },
		Dive = diveCopy,
		ServerTime = self:_now(),
	}
end

function UnderwaterSurveyService:SendState(player: any): ()
	if not self:_validPlayer(player) then
		return
	end
	local sessionId = self:_sessionOf(player)
	if sessionId == nil then
		return
	end
	local snapshot = self:GetSnapshot(sessionId, player)
	if snapshot == nil then
		return
	end
	local remotes = self.Ctx.Remotes
	if type(remotes) == "table" and remotes.UnderwaterSurveyState ~= nil then
		pcall(function()
			remotes.UnderwaterSurveyState:FireClient(player, snapshot)
		end)
	end
end

function UnderwaterSurveyService:BeginDive(player: any, zoneId: any?): (boolean, any)
	if not self:_validPlayer(player) then
		return false, "PlayerUnavailable"
	end
	if self.Rules == nil then
		return false, "SurveyRulesUnavailable"
	end
	local voyage = self:_voyage()
	if voyage == nil or voyage.Phase ~= "ActiveVoyage" then
		return false, "InvalidPhase"
	end
	local sessionId = self:_sessionOf(player)
	if sessionId == nil then
		return false, "NotInVoyage"
	end
	local session = self:_ensureSession(sessionId)
	local chosenZone = zoneId
	if chosenZone == nil then
		local root = self:_shipRoot()
		local pos = readPosition(root)
		if pos ~= nil then
			chosenZone = self.Rules.SelectDiveZone(pos.X, pos.Z)
		end
		if chosenZone == nil then
			local charRoot = self:_characterRoot(player)
			local charPos = readPosition(charRoot)
			if charPos ~= nil then
				chosenZone = self.Rules.SelectDiveZone(charPos.X, charPos.Z)
			end
		end
		if chosenZone == nil then
			return false, "NoSurveyZoneNearby"
		end
	end
	if not self.Rules.IsDiveZone(chosenZone) then
		return false, "InvalidZone"
	end
	local shipOk, shipReason = self:_shipSafety(chosenZone)
	if not shipOk then
		return false, tostring(shipReason or "ShipNotSafe")
	end
	local started, diveOrReason = self.Rules.StartDive(player.UserId or tostring(player), chosenZone, self:_now())
	if not started then
		return false, tostring(diveOrReason or "DiveStartFailed")
	end
	session.Dives[player] = diveOrReason
	return true, {
		ZoneId = chosenZone,
		Dive = {
			PlayerId = diveOrReason.PlayerId,
			ZoneId = diveOrReason.ZoneId,
			StartedAt = diveOrReason.StartedAt,
			MaxSeconds = diveOrReason.MaxSeconds,
		},
		Targets = self:GetTargets(sessionId, chosenZone),
	}
end

function UnderwaterSurveyService:GetDiveSafety(player: any): any?
	if self.Rules == nil or not self:_validPlayer(player) then
		return nil
	end
	local sessionId = self:_sessionOf(player)
	if sessionId == nil then
		return nil
	end
	local session = self.Sessions[sessionId]
	if session == nil then
		return nil
	end
	local dive = session.Dives[player]
	if dive == nil then
		return nil
	end
	local now = self:_now()
	local depth = nil
	local x = nil
	local z = nil
	local root = self:_characterRoot(player)
	local pos = readPosition(root)
	if pos ~= nil then
		depth = math.max(0, self.Rules.MeanWaterLevel - pos.Y)
		x = pos.X
		z = pos.Z
	end
	local safety = self.Rules.EvaluateDive(dive, now, depth, x, z)
	safety.ZoneId = dive.ZoneId
	safety.ServerTime = now
	if safety.Valid == true and safety.ForceSurface == true then
		session.Dives[player] = nil
		safety.Ended = true
		if type(self.Ctx.OnForceSurface) == "function" then
			pcall(self.Ctx.OnForceSurface, player, safety)
		end
	end
	return safety
end

function UnderwaterSurveyService:EndDive(player: any): boolean
	if not self:_validPlayer(player) then
		return false
	end
	local sessionId = self:_sessionOf(player)
	if sessionId == nil then
		return false
	end
	local session = self.Sessions[sessionId]
	if session == nil or session.Dives[player] == nil then
		return false
	end
	session.Dives[player] = nil
	return true
end

function UnderwaterSurveyService:RequestInteract(player: any, targetId: any): (boolean, any)
	if not self:_validPlayer(player) then
		return false, "PlayerUnavailable"
	end
	if self.Rules == nil then
		return false, "SurveyRulesUnavailable"
	end
	if type(targetId) ~= "string" or #targetId == 0 or #targetId > 64 then
		return false, "InvalidTarget"
	end
	local now = self:_now()
	if now - (self.LastRequest[player] or -math.huge) < 0.35 then
		return false, "RateLimited"
	end
	self.LastRequest[player] = now
	local voyage = self:_voyage()
	if voyage == nil or voyage.Phase ~= "ActiveVoyage" then
		return false, "InvalidPhase"
	end
	local sessionId = self:_sessionOf(player)
	if sessionId == nil then
		return false, "NotInVoyage"
	end
	local session = self:_ensureSession(sessionId)
	local target = session.TargetsById[targetId]
	if target == nil then
		return false, "UnknownTarget"
	end
	local dive = session.Dives[player]
	if dive == nil then
		return false, "NotDiving"
	end
	local root = self:_characterRoot(player)
	local pos = readPosition(root)
	if pos == nil then
		return false, "NoCharacter"
	end
	local shipOk, shipReason = self:_shipSafety(target.ZoneId)
	if not shipOk then
		return false, tostring(shipReason or "ShipNotSafe")
	end
	local playerDepth = math.max(0, self.Rules.MeanWaterLevel - (pos.Y or self.Rules.MeanWaterLevel))
	local request = {
		Dive = dive,
		PlayerDepth = playerDepth,
		PlayerX = pos.X,
		PlayerZ = pos.Z,
	}
	local context = {
		Phase = voyage.Phase,
		SessionId = sessionId,
		ShipSafe = shipOk,
		CompletedTargets = session.Completed,
		Now = now,
	}
	local allowed, reason = self.Rules.ValidateInteraction(request, target, context)
	if not allowed then
		if reason == "DiveExpired" or reason == "TooDeep" then
			session.Dives[player] = nil
		end
		return false, tostring(reason or "InvalidInteraction")
	end
	local reward = self.Rules.GetReward(target)
	if reward == nil then
		return false, "RewardUnavailable"
	end
	local adapter = self.Ctx.ProfileAdapter
	if adapter == nil or type(adapter.Mutate) ~= "function" then
		return false, "ProfileUnavailable"
	end
	-- Mark completed for this session before yielding; roll back if the write fails.
	session.Completed[target.Id] = true
	local schema = self.Ctx.ProfileSchema
	local logbookEvents = self.Ctx.VoyageLogbook == nil and self.Logbook ~= nil
	local profileOk, result = adapter:Mutate(player, function(profile)
		profile.Marks = math.max(0, math.floor(tonumber(profile.Marks) or 0)) + (reward.Marks or 0)
		local xp = math.max(0, math.floor(tonumber(profile.CaptainXP or profile.RankXP) or 0)) + (reward.CaptainXP or 0)
		profile.CaptainXP = xp
		profile.RankXP = xp
		if schema ~= nil and type(schema.GetRank) == "function" then
			profile.CaptainRank = schema.GetRank(xp)
		elseif self.Ctx.Progression ~= nil and type(self.Ctx.Progression._rankFor) == "function" then
			profile.CaptainRank = self.Ctx.Progression:_rankFor(xp)
		end
		profile.Atlas = if type(profile.Atlas) == "table" then profile.Atlas else {}
		profile.Atlas.SurveyCompletions = if type(profile.Atlas.SurveyCompletions) == "table" then profile.Atlas.SurveyCompletions else {}
		local current = math.max(0, math.floor(tonumber(profile.Atlas.SurveyCompletions[target.ZoneId]) or 0))
		profile.Atlas.SurveyCompletions[target.ZoneId] = math.clamp(current + 1, 0, 999)
		profile.LifetimeStats = if type(profile.LifetimeStats) == "table" then profile.LifetimeStats else {}
		profile.LifetimeStats.SurveysCompleted = math.clamp(math.max(0, math.floor(tonumber(profile.LifetimeStats.SurveysCompleted) or 0)) + 1, 0, 999999)
		if logbookEvents then
			profile.VoyageLogbook = self.Logbook.RecordNotableEvent(profile.VoyageLogbook, sessionId, {
				Type = "SurveyCompleted",
				Detail = tostring(target.Type) .. ":" .. tostring(target.Id),
				At = math.floor(now),
			})
		end
		return profile, {
			Marks = profile.Marks,
			CaptainXP = xp,
			CaptainRank = profile.CaptainRank,
			Items = reward.Items,
		}
	end)
	if not profileOk then
		session.Completed[target.Id] = nil
		return false, "ProfileUnavailable"
	end
	if type(adapter.MarkDirty) == "function" then
		pcall(function()
			adapter:MarkDirty(player)
		end)
	end
	local profile = if type(adapter.Get) == "function" then adapter:Get(player) else nil
	if type(profile) == "table" then
		self:_emitProfile(player, profile)
	end
	if self.Ctx.VoyageLogbook ~= nil and type(self.Ctx.VoyageLogbook.RecordNotableEvent) == "function" then
		pcall(function()
			self.Ctx.VoyageLogbook:RecordNotableEvent(player, sessionId, {
				Type = "SurveyCompleted",
				Detail = tostring(target.Type) .. ":" .. tostring(target.Id),
				At = math.floor(now),
			})
		end)
	end
	if type(self.Ctx.OnSurveyCompleted) == "function" then
		pcall(self.Ctx.OnSurveyCompleted, sessionId, target, player, reward)
	end
	if self.Ctx.Analytics ~= nil and type(self.Ctx.Analytics.Log) == "function" then
		pcall(function()
			self.Ctx.Analytics.Log(player, "SurveyCompleted", 1)
		end)
	end
	local summary = self.Rules.GetObjectiveSummary(session.TargetsByZone[target.ZoneId] or {}, session.Completed)
	local payload = {
		Success = true,
		TargetId = target.Id,
		Type = target.Type,
		ZoneId = target.ZoneId,
		Species = target.Species,
		Reward = reward,
		Profile = result,
		ZoneSummary = summary,
	}
	self:SendState(player)
	return true, payload
end

function UnderwaterSurveyService:RequestAction(player: any, payload: any): boolean
	if not self:_validPlayer(player) or type(payload) ~= "table" then
		return false
	end
	if self.Rules == nil then
		return false
	end
	local clean = self.Rules.SanitizeRequest(payload)
	if clean == nil then
		self:_fireResult(player, { Success = false, Action = "Invalid", Reason = "InvalidRequest" })
		return false
	end
	if clean.Action == "State" then
		local sessionId = self:_sessionOf(player)
		local snapshot = if sessionId ~= nil then self:GetSnapshot(sessionId, player) else nil
		-- Single reply on UnderwaterSurveyResult (client also listens to it);
		-- no duplicate UnderwaterSurveyState push for the same request.
		self:_fireResult(player, { Success = snapshot ~= nil, Action = "State", Snapshot = snapshot })
		return snapshot ~= nil
	end
	if clean.Action == "EndDive" then
		local ended = self:EndDive(player)
		self:_fireResult(player, { Success = ended, Action = "EndDive", Reason = if ended then nil else "NotDiving" })
		self:SendState(player)
		return ended
	end
	if clean.Action == "BeginDive" then
		local ok, detail = self:BeginDive(player, clean.ZoneId)
		if ok then
			self:_fireResult(player, { Success = true, Action = "BeginDive", ZoneId = detail.ZoneId, Dive = detail.Dive, Targets = detail.Targets })
			self:SendState(player)
			return true
		end
		self:_fireResult(player, { Success = false, Action = "BeginDive", Reason = tostring(detail) })
		return false
	end
	if clean.Action == "Interact" then
		local ok, detail = self:RequestInteract(player, clean.TargetId)
		if ok then
			self:_fireResult(player, {
				Success = true,
				Action = "Interact",
				TargetId = detail.TargetId,
				Type = detail.Type,
				ZoneId = detail.ZoneId,
				Species = detail.Species,
				Reward = detail.Reward,
				Profile = detail.Profile,
				ZoneSummary = detail.ZoneSummary,
			})
			return true
		end
		self:_fireResult(player, { Success = false, Action = "Interact", TargetId = clean.TargetId, Reason = tostring(detail) })
		return false
	end
	self:_fireResult(player, { Success = false, Action = tostring(clean.Action), Reason = "UnsupportedAction" })
	return false
end

function UnderwaterSurveyService:Start()
	local remotes = self.Ctx.Remotes
	if type(remotes) ~= "table" or remotes.UnderwaterSurveyRequest == nil then
		return
	end
	self.RequestRate = setmetatable({}, { __mode = "k" })
	self.Connection = remotes.UnderwaterSurveyRequest.OnServerEvent:Connect(function(player: any, payload: any)
		if not self:_validPlayer(player) or type(payload) ~= "table" then
			return
		end
		-- Receiver-side limit BEFORE payload sanitization/key iteration.
		local nowClock = os.clock()
		local lastAt = self.RequestRate[player]
		if lastAt ~= nil and nowClock - lastAt < 0.1 then
			return
		end
		self.RequestRate[player] = nowClock
		if type(payload.Action) ~= "string" or #payload.Action > 24 then
			return
		end
		pcall(function()
			self:RequestAction(player, payload)
		end)
	end)
end

function UnderwaterSurveyService:RemovePlayer(player: any)
	self.LastRequest[player] = nil
	for _, session in pairs(self.Sessions) do
		if type(session) == "table" and type(session.Dives) == "table" then
			session.Dives[player] = nil
		end
	end
end

function UnderwaterSurveyService:Stop()
	if self.Connection ~= nil then
		pcall(function()
			self.Connection:Disconnect()
		end)
		self.Connection = nil
	end
	self.LastRequest = {}
end

return UnderwaterSurveyService
