--!strict
--[[
CookingService - one shared shipboard cooker slot (GalleyCooker) with a
30-second cook cycle. Idle -> Cooking (raw fish reserved from Inventory) ->
Ready (server clock reaches FinishAt, no inventory mutation) -> Idle on owner
claim (cooked fish granted) or lifecycle settlement. No queue, no burning.
All state transitions are synchronous and guarded by a unique CookId so late
timers or stale requests can never touch a newer cook.
]]

local Players: any = nil
local Workspace: any = nil
local TaskLib: any = nil
local IS_ROBLOX = false

pcall(function()
	Players = game:GetService("Players")
	IS_ROBLOX = Players ~= nil
end)
pcall(function()
	Workspace = game:GetService("Workspace")
end)
pcall(function()
	TaskLib = task
end)

local function defaultNow(): number
	if Workspace ~= nil then
		return Workspace:GetServerTimeNow()
	end
	return os.clock()
end

local function defaultSchedule(delaySeconds: number, callback: () -> ())
	if TaskLib ~= nil and type(TaskLib.delay) == "function" then
		TaskLib.delay(delaySeconds, callback)
	end
end

local function resolveRules(ctx: any): any
	if ctx ~= nil and ctx.CookingRules ~= nil then
		return ctx.CookingRules
	end
	if IS_ROBLOX and ctx ~= nil and ctx.ServiceUtil ~= nil and type(ctx.ServiceUtil.requireShared) == "function" then
		local ok, result = pcall(function()
			return ctx.ServiceUtil.requireShared("CookingRules")
		end)
		if ok and result ~= nil then
			return result
		end
	end
	local requireFn: any = require
	local ok, result = pcall(requireFn, "../gameplay_shared/CookingRules")
	if ok and result ~= nil then
		return result
	end
	error("CookingService requires CookingRules")
end

local CookingService = {}
CookingService.__index = CookingService

function CookingService.new(ctx: any, opts: any?)
	local self = setmetatable({}, CookingService)
	self.Ctx = ctx or {}
	self.Opts = opts or {}
	self.Rules = resolveRules(self.Ctx)
	self.Now = if self.Opts.now ~= nil then self.Opts.now else defaultNow
	self.Schedule = if self.Opts.schedule ~= nil then self.Opts.schedule else defaultSchedule
	self.StationId = self.Rules.StationId
	self.CookSeconds = self.Rules.CookSeconds
	self.GraceSeconds = self.Rules.GraceSeconds
	self.RateLimitSeconds = tonumber(self.Opts.rateLimitSeconds) or self.Rules.RateLimitSeconds
	self.State = "Idle"
	self.ActiveCook = nil
	self.Revision = 0
	self.LastRequest = {}
	self.Connections = {}
	self.Started = false
	return self
end

function CookingService:_now(): number
	return self.Now()
end

function CookingService:_isValidPlayer(player: any): boolean
	if player == nil then
		return false
	end
	if type(self.Opts.isValidPlayer) == "function" then
		local ok, result = pcall(self.Opts.isValidPlayer, player)
		return ok and result == true
	end
	return Players ~= nil and player.Parent == Players
end

function CookingService:_nearCooker(player: any): boolean
	if type(self.Opts.isNearCooker) == "function" then
		local ok, near = pcall(self.Opts.isNearCooker, player)
		return ok and near == true
	end
	if self.Ctx.Stations ~= nil then
		-- Explicit secure helm-panel access (Rev3 39.3): the server verifies
		-- the alive Humanoid is seated in the active ship's HelmSeat and that
		-- GalleyCooker is helm-panel allowlisted. Never trusts a client flag.
		local seatedFn = self.Ctx.Stations.isPlayerSeatedAtHelm or self.Ctx.Stations.IsHelmSeated
		if type(seatedFn) == "function" then
			local ok, seated = pcall(seatedFn, self.Ctx.Stations, player, self.StationId)
			if ok and seated == true then
				return true
			end
		end
	end
	if self.Ctx.Stations ~= nil and type(self.Ctx.Stations.IsNearStation) == "function" then
		local ok, near = pcall(function()
			return self.Ctx.Stations:IsNearStation(player, self.StationId)
		end)
		if ok and near == true then
			return true
		end
	end
	if Workspace == nil then
		return false
	end
	for _, inst in ipairs(Workspace:GetDescendants()) do
		if inst:IsA("BasePart") and inst:GetAttribute("StationId") == self.StationId then
			local util = self.Ctx.ServiceUtil
			local root = util ~= nil and type(util.getCharacterRoot) == "function" and util.getCharacterRoot(player) or nil
			if root ~= nil and (root.Position - inst.Position).Magnitude <= 16 then
				return true
			end
		end
	end
	return false
end

function CookingService:_currentPhase(): string
	local voyage = self.Ctx.Voyage
	if voyage ~= nil and type(voyage.Phase) == "string" then
		return voyage.Phase
	end
	return "AwaitingValidatedPlayers"
end

function CookingService:_crewPlayers(): { any }
	if type(self.Opts.getCrewPlayers) == "function" then
		local ok, result = pcall(self.Opts.getCrewPlayers)
		if ok and type(result) == "table" then
			return result
		end
	end
	local util = self.Ctx.ServiceUtil
	local voyage = self.Ctx.Voyage
	if util ~= nil and type(util.getCrewPlayersInSession) == "function" and voyage ~= nil then
		local ok, result = pcall(function()
			return util.getCrewPlayersInSession(voyage.SessionId)
		end)
		if ok and type(result) == "table" then
			return result
		end
	end
	if Players ~= nil then
		return Players:GetPlayers()
	end
	return {}
end

function CookingService:_fireClient(player: any, payload: any): boolean
	if not self:_isValidPlayer(player) then
		return false
	end
	local remotes = self.Ctx.Remotes
	local remote = remotes ~= nil and remotes.CookingState or nil
	if remote == nil then
		return false
	end
	local ok = pcall(function()
		remote:FireClient(player, payload)
	end)
	return ok
end

function CookingService:_fireEat(player: any, payload: any)
	if not self:_isValidPlayer(player) then
		return
	end
	local remotes = self.Ctx.Remotes
	if remotes == nil or remotes.EatResult == nil then
		return
	end
	pcall(function()
		remotes.EatResult:FireClient(player, payload)
	end)
end

function CookingService:_broadcast(payload: any)
	for _, player in ipairs(self:_crewPlayers()) do
		if self:_isValidPlayer(player) then
			self:_fireClient(player, payload)
		end
	end
end

function CookingService:_rejectionCookId(requestedCookId: any?): string?
	if self.ActiveCook ~= nil then
		return self.ActiveCook.CookId
	end
	if self.Rules.IsValidId(requestedCookId) then
		return requestedCookId
	end
	return nil
end

function CookingService:_reject(player: any, reason: string, requestedCookId: any?): boolean
	local payload = self.Rules.Rejection(self.State, reason, self:_rejectionCookId(requestedCookId), self.Revision)
	self:_fireClient(player, payload)
	return false
end

function CookingService:_rateAllowed(player: any, key: string): boolean
	local now = self:_now()
	local userId = player.UserId
	local perUser = self.LastRequest[userId]
	if perUser == nil then
		perUser = {}
		self.LastRequest[userId] = perUser
	end
	local last = perUser[key]
	if type(last) == "number" and now - last < self.RateLimitSeconds then
		return false
	end
	perUser[key] = now
	return true
end

function CookingService:_schedule(delaySeconds: number, callback: () -> ())
	pcall(self.Schedule, math.max(0, delaySeconds), callback)
end

function CookingService:_snapshot(event: string?, extra: any?): any
	local active = self.ActiveCook
	if active == nil then
		return self.Rules.IdleSnapshot(self.Revision, event, extra)
	end
	local state = if self.State == "Ready" then "Ready" else "Cooking"
	return self.Rules.CookSnapshot(state, active, self.Revision, event, extra)
end

function CookingService:GetSnapshot(): any
	return self:_snapshot(nil, nil)
end

function CookingService:_transitionReady(): boolean
	local active = self.ActiveCook
	if active == nil or self.State ~= "Cooking" then
		return false
	end
	self.State = "Ready"
	self.Revision += 1
	if self.Ctx.AudioEvent ~= nil then
		pcall(self.Ctx.AudioEvent, "Cooking.Complete")
	end
	self:_broadcast(self:_snapshot("Ready", nil))
	return true
end

function CookingService:_scheduleFinish(cookId: string)
	self:_schedule(self.CookSeconds, function()
		self:_onFinishTimer(cookId)
	end)
end

function CookingService:_onFinishTimer(cookId: string)
	local active = self.ActiveCook
	if active == nil or active.CookId ~= cookId then
		return
	end
	if self.State ~= "Cooking" then
		return
	end
	local now = self:_now()
	if now >= active.FinishAt then
		self:_transitionReady()
		return
	end
	local remaining = active.FinishAt - now
	self:_schedule(remaining, function()
		self:_onFinishTimer(cookId)
	end)
end

function CookingService:_scheduleGrace(cookId: string, delaySeconds: number)
	self:_schedule(delaySeconds, function()
		self:_onGraceTimer(cookId)
	end)
end

function CookingService:_isOwnerAway(active: any): boolean
	if not self:_isValidPlayer(active.Owner) then
		return true
	end
	if not self:_nearCooker(active.Owner) then
		return true
	end
	return false
end

function CookingService:_publishSettled(active: any, reason: string, cooked: any?)
	self.Revision += 1
	local extra: any = { Reason = reason }
	if cooked ~= nil then
		extra.CookedFish = cooked
	end
	self:_broadcast(self.Rules.CookSnapshot("Idle", active, self.Revision, "Settled", extra))
end

function CookingService:_markCooked(player: any, cooked: any?)
	if player == nil or cooked == nil then
		return
	end
	if self.Ctx.Progression ~= nil then
		pcall(function()
			self.Ctx.Progression:MarkFishCooked(player)
		end)
	end
end

-- Unfinished -> raw fish returned to owner; finished -> cooked fish granted.
-- The slot is cleared before touching inventory so settlement runs exactly once.
function CookingService:_settleActive(reason: string): boolean
	local active = self.ActiveCook
	if active == nil then
		return false
	end
	self.ActiveCook = nil
	self.State = "Idle"
	local now = self:_now()
	local cooked = nil
	local inventory = self.Ctx.Inventory
	if self:_isValidPlayer(active.Owner) and inventory ~= nil then
		if now >= active.FinishAt then
			if type(inventory.AddCookedFish) == "function" then
				cooked = inventory:AddCookedFish(active.Owner, active.Fish)
			end
			if cooked == nil and type(inventory.ReturnRawFish) == "function" then
				inventory:ReturnRawFish(active.Owner, active.Fish)
			end
		elseif type(inventory.ReturnRawFish) == "function" then
			inventory:ReturnRawFish(active.Owner, active.Fish)
		end
	end
	if cooked ~= nil then
		self:_markCooked(active.Owner, cooked)
	end
	self:_publishSettled(active, reason, cooked)
	return true
end

function CookingService:_settleReadyOwnerAway(active: any): boolean
	if active == nil or self.ActiveCook ~= active or self.State ~= "Ready" then
		return false
	end
	local inventory = self.Ctx.Inventory
	local ownerValid = self:_isValidPlayer(active.Owner)
	local cooked = nil
	if ownerValid then
		if inventory == nil or type(inventory.AddCookedFish) ~= "function" then
			return false
		end
		cooked = inventory:AddCookedFish(active.Owner, active.Fish)
		if cooked == nil then
			-- Inventory full: keep Ready so the fish is never lost or duplicated.
			return false
		end
	end
	self.ActiveCook = nil
	self.State = "Idle"
	if cooked ~= nil then
		self:_markCooked(active.Owner, cooked)
	end
	self:_publishSettled(active, "OwnerAway", cooked)
	return true
end

function CookingService:_onGraceTimer(cookId: string)
	local active = self.ActiveCook
	if active == nil or active.CookId ~= cookId then
		return
	end
	local now = self:_now()
	if self.State == "Cooking" then
		if now >= active.FinishAt then
			self:_transitionReady()
		else
			self:_scheduleGrace(cookId, active.FinishAt + self.GraceSeconds - now)
			return
		end
	end
	active = self.ActiveCook
	if active == nil or active.CookId ~= cookId or self.State ~= "Ready" then
		return
	end
	local graceEndsAt = active.FinishAt + self.GraceSeconds
	if now < graceEndsAt then
		self:_scheduleGrace(cookId, graceEndsAt - now)
		return
	end
	if self:_isOwnerAway(active) and self:_settleReadyOwnerAway(active) then
		return
	end
	self:_scheduleGrace(cookId, self.Rules.GraceRecheckSeconds)
end

-- Deterministic clock pump used by timers and tests. Advances any due state
-- transitions (Cooking -> Ready, Ready -> OwnerAway after grace) once.
function CookingService:Step(now: number?): any
	local currentNow = if type(now) == "number" then now else self:_now()
	local active = self.ActiveCook
	if active ~= nil then
		if self.State == "Cooking" and currentNow >= active.FinishAt then
			self:_transitionReady()
			active = self.ActiveCook
		end
		if active ~= nil
			and self.State == "Ready"
			and self.Rules.IsGraceElapsed(currentNow, active.FinishAt)
			and self:_isOwnerAway(active)
		then
			self:_settleReadyOwnerAway(active)
		end
	end
	return self:_snapshot(nil, nil)
end

function CookingService:Start()
	if self.Started then
		return
	end
	self.Started = true
	local remotes = self.Ctx.Remotes
	if remotes == nil then
		return
	end
	local function addConnection(connection: any)
		if connection ~= nil then
			table.insert(self.Connections, connection)
		end
	end
	if remotes.RequestCookFish ~= nil then
		addConnection(remotes.RequestCookFish.OnServerEvent:Connect(function(player, fishItemId)
			if type(fishItemId) ~= "string" or #fishItemId < 1 or #fishItemId > 64 or not self.Rules.IsValidId(fishItemId) then
				pcall(function()
					self:_reject(player, self.Rules.Reasons.InvalidCook)
				end)
				return
			end
			pcall(function()
				self:RequestCook(player, fishItemId)
			end)
		end))
	end
	if remotes.RequestClaimCookedFish ~= nil then
		addConnection(remotes.RequestClaimCookedFish.OnServerEvent:Connect(function(player, cookId)
			if type(cookId) ~= "string" or #cookId < 1 or #cookId > 64 or not self.Rules.IsValidId(cookId) then
				pcall(function()
					self:_reject(player, self.Rules.Reasons.InvalidCook)
				end)
				return
			end
			pcall(function()
				self:RequestClaimCooked(player, cookId)
			end)
		end))
	end
	if remotes.RequestCookingState ~= nil then
		addConnection(remotes.RequestCookingState.OnServerEvent:Connect(function(player)
			pcall(function()
				self:RequestCookingState(player)
			end)
		end))
	end
	if remotes.RequestEatFish ~= nil then
		addConnection(remotes.RequestEatFish.OnServerEvent:Connect(function(player, cookedItemId)
			if type(cookedItemId) ~= "string" or #cookedItemId < 1 or #cookedItemId > 64 then
				return
			end
			pcall(function()
				self:RequestEat(player, cookedItemId)
			end)
		end))
	end
end

function CookingService:RequestCook(player: any, fishItemId: any): boolean
	if not self:_isValidPlayer(player) then
		return false
	end
	if not self.Rules.IsValidId(fishItemId) then
		return self:_reject(player, self.Rules.Reasons.InvalidCook)
	end
	if not self.Rules.IsActivePhase(self:_currentPhase()) then
		return self:_reject(player, self.Rules.Reasons.NotAtSea)
	end
	if self.ActiveCook ~= nil then
		return self:_reject(player, self.Rules.Reasons.CookerBusy)
	end
	if not self:_nearCooker(player) then
		return self:_reject(player, self.Rules.Reasons.TooFar)
	end
	if not self:_rateAllowed(player, "cook") then
		return self:_reject(player, self.Rules.Reasons.RateLimited)
	end
	local inventory = self.Ctx.Inventory
	if inventory == nil or type(inventory.ReserveRawFish) ~= "function" then
		return self:_reject(player, self.Rules.Reasons.FishNotFound)
	end
	local reserved = inventory:ReserveRawFish(player, fishItemId)
	if reserved == nil or type(reserved) ~= "table" then
		return self:_reject(player, self.Rules.Reasons.FishNotFound)
	end

	local now = self:_now()
	local revision = self.Revision + 1
	local cookId = self.Rules.MakeCookId(player.UserId, revision)
	local finishAt = now + self.CookSeconds
	self.ActiveCook = {
		CookId = cookId,
		Owner = player,
		OwnerUserId = player.UserId,
		OwnerName = tostring(player.Name or tostring(player.UserId)),
		Fish = reserved,
		StartedAt = now,
		FinishAt = finishAt,
	}
	self.State = "Cooking"
	self.Revision = revision
	if self.Ctx.AudioEvent ~= nil then
		pcall(self.Ctx.AudioEvent, "Cooking.Start")
	end

	if self.Ctx.Tutorial ~= nil then
		pcall(function()
			self.Ctx.Tutorial:Show(player, "Cooking")
		end)
	end

	self:_broadcast(self:_snapshot("Placed", nil))
	self:_scheduleFinish(cookId)
	self:_scheduleGrace(cookId, self.CookSeconds + self.GraceSeconds)
	return true
end

function CookingService:RequestClaimCooked(player: any, cookId: any): boolean
	if not self:_isValidPlayer(player) then
		return false
	end
	if not self.Rules.IsValidId(cookId) then
		return self:_reject(player, self.Rules.Reasons.InvalidCook)
	end
	if not self.Rules.IsActivePhase(self:_currentPhase()) then
		return self:_reject(player, self.Rules.Reasons.NotAtSea, cookId)
	end
	if not self:_nearCooker(player) then
		return self:_reject(player, self.Rules.Reasons.TooFar, cookId)
	end
	local active = self.ActiveCook
	if active == nil or active.CookId ~= cookId then
		return self:_reject(player, self.Rules.Reasons.StaleCook, cookId)
	end
	if player.UserId ~= active.OwnerUserId then
		return self:_reject(player, self.Rules.Reasons.NotOwner, cookId)
	end
	local now = self:_now()
	if now < active.FinishAt then
		return self:_reject(player, self.Rules.Reasons.NotReady, cookId)
	end
	if self.State == "Cooking" then
		self:_transitionReady()
	end
	active = self.ActiveCook
	if active == nil or active.CookId ~= cookId or self.State ~= "Ready" then
		return self:_reject(player, self.Rules.Reasons.StaleCook, cookId)
	end
	local inventory = self.Ctx.Inventory
	local cooked = nil
	if inventory ~= nil and type(inventory.AddCookedFish) == "function" then
		cooked = inventory:AddCookedFish(active.Owner, active.Fish)
	end
	if cooked == nil then
		return self:_reject(player, self.Rules.Reasons.InventoryFull, cookId)
	end
	self.ActiveCook = nil
	self.State = "Idle"
	self.Revision += 1
	self:_markCooked(active.Owner, cooked)
	self:_broadcast(self.Rules.CookSnapshot("Idle", active, self.Revision, "Claimed", {
		ActorUserId = player.UserId,
		CookedFish = cooked,
	}))
	return true
end

function CookingService:RequestCookingState(player: any)
	if not self:_isValidPlayer(player) then
		return false
	end
	self:Step(self:_now())
	self:_fireClient(player, self:_snapshot(nil, nil))
	return true
end

function CookingService:RequestEat(player: any, cookedItemId: any): boolean
	if player == nil or not self:_isValidPlayer(player) then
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
		self:_fireEat(player, { Success = false, Reason = "CookedFishNotFound" })
		return false
	end
	local restore = self.Ctx.HungerRules and self.Ctx.HungerRules.GetRarityRestore(entry.Rarity) or 0
	if restore <= 0 then
		return false
	end
	if hunger:Get(player) >= 100 then
		self:_fireEat(player, { Success = false, Reason = "AlreadyFull" })
		return false
	end
	local consumed = inventory:ConsumeCookedFish(player, cookedItemId)
	if consumed == nil then
		return false
	end
	local newHunger = hunger:RestoreForRarity(player, consumed.Rarity)
	self:_fireEat(player, {
		Success = true,
		Restored = restore,
		Hunger = newHunger,
		Rarity = consumed.Rarity,
		SpeciesId = consumed.SpeciesId,
	})
	return true
end

function CookingService:CancelForVoyageEnd()
	if self.ActiveCook == nil then
		return
	end
	self:_settleActive("VoyageEnded")
end

function CookingService:RemovePlayer(player: any)
	if player == nil then
		return
	end
	local userId = player.UserId
	if type(userId) == "number" then
		self.LastRequest[userId] = nil
	end
	local active = self.ActiveCook
	if active == nil or (active.Owner ~= player and active.OwnerUserId ~= userId) then
		return
	end
	self:_settleActive("Disconnected")
end

function CookingService:Stop()
	if self.ActiveCook ~= nil then
		self:CancelForVoyageEnd()
	end
	for _, connection in ipairs(self.Connections) do
		pcall(function()
			if connection ~= nil and connection.Disconnect ~= nil then
				connection:Disconnect()
			end
		end)
	end
	table.clear(self.Connections)
	self.Started = false
end

return CookingService
