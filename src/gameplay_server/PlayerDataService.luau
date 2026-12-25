--!strict
--[[
PlayerDataService - persistent player profile store with DataStore session
lease, schema reconciliation, autosave, PlayerRemoving / BindToClose saves and
Studio-safe in-memory fallback. Services never touch DataStore directly; they
go through ProfileAdapter.
]]

local Players = game:GetService("Players")
local DataStoreService = game:GetService("DataStoreService")
local HttpService = game:GetService("HttpService")
local RunService = game:GetService("RunService")

local ServiceUtil = script.Parent and require(script.Parent:WaitForChild("ServiceUtil")) or nil
local ProfileSchema = if ServiceUtil ~= nil then ServiceUtil.requireShared("ProfileSchema") else nil

local PlayerDataService = {}
PlayerDataService.__index = PlayerDataService

local DEFAULT_STORE = "TempestTide_Player_v1"
local LEASE_SECONDS = 120
local MAX_RETRIES = 3
local RETRY_BACKOFF = 1.5
local AUTOSAVE_SECONDS = 90

local function waitAttempt(attempt: number): ()
	if attempt <= 1 then
		return
	end
	task.wait(RETRY_BACKOFF * (attempt - 1))
end

function PlayerDataService.new(opts: any?)
	opts = if type(opts) == "table" then opts else {}
	local self = setmetatable({}, PlayerDataService)
	self.StoreName = tostring(opts.storeName or DEFAULT_STORE)
	self.UseStudioDataStore = opts.useStudioDataStore == true
	self.Profiles = {}
	self.Store = nil
	self.MemoryStore = {}
	self.StudioMock = RunService:IsStudio() and not self.UseStudioDataStore
	self.Connections = {}
	self.Allowed = false
	if not self.StudioMock then
		local ok, store = pcall(function()
			return DataStoreService:GetDataStore(self.StoreName)
		end)
		if ok and store ~= nil then
			self.Store = store
		else
			warn("[PlayerDataService] DataStore unavailable: " .. tostring(store))
		end
	end
	return self
end

local function defaultProfile(): { [string]: any }
	if type(ProfileSchema) == "table" and type(ProfileSchema.Default) == "function" then
		return ProfileSchema.Default()
	end
	return { SchemaVersion = 2, Marks = 0, CaptainXP = 0, RankXP = 0, CaptainRank = 1, Refits = {}, PurchasedRefits = {}, Atlas = { DiscoveredPlaces = {}, DiscoveredFish = {}, SeenMonsters = {}, EncounterOutcomes = {} }, Bestiary = {}, TutorialSeen = {}, ProcessedSettlements = {}, ProcessedSettlementOrder = {}, LifetimeStats = {} }
end

local function reconcile(data: any): { [string]: any }
	if type(ProfileSchema) == "table" and type(ProfileSchema.Reconcile) == "function" then
		return ProfileSchema.Reconcile(data)
	end
	local out = defaultProfile()
	if type(data) == "table" then
		for k, v in pairs(data) do
			out[k] = v
		end
	end
	return out
end

function PlayerDataService:_setUnavailable(player: Player, reason: string, expectedEntry: any?)
	local existing = self.Profiles[player]
	if expectedEntry ~= nil and existing ~= nil and existing ~= expectedEntry then
		-- A newer load/entry owns this player; never poison it from an old attempt.
		return
	end
	local entry = if existing ~= nil then existing else {}
	entry.Data = nil
	entry.Available = false
	entry.Dirty = false
	entry.Token = nil
	entry.Key = entry.Key or ("User_" .. tostring(player.UserId))
	entry.Reason = reason
	entry.Loaded = true
	entry.Loading = false
	entry.LastLoadAttempt = os.clock()
	entry.LastSaveAt = os.clock()
	self.Profiles[player] = entry
	pcall(function()
		player:SetAttribute("ProfileLoaded", false)
		player:SetAttribute("ProfileAvailable", false)
		player:SetAttribute("ProfileError", reason)
	end)
end

function PlayerDataService:_loadEnvelope(player: Player): (boolean, any)
	local key = "User_" .. tostring(player.UserId)
	if self.StudioMock then
		local data = self.MemoryStore[key]
		if data == nil then
			data = defaultProfile()
			self.MemoryStore[key] = data
		end
		return true, {
			Data = data,
			SessionLock = { Token = "studio-" .. tostring(player.UserId), JobId = game.JobId, ExpiresAt = os.time() + 86400 },
		}
	end
	if self.Store == nil then
		return false, "DataStoreUnavailable"
	end
	local token = HttpService:GenerateGUID(false)
	for attempt = 1, MAX_RETRIES do
		waitAttempt(attempt)
		local now = os.time()
		local ok, envelope = pcall(function()
			return self.Store:UpdateAsync(key, function(old)
				old = if type(old) == "table" then old else {}
				local lock = old.SessionLock
				if type(lock) == "table" and type(lock.ExpiresAt) == "number" and lock.ExpiresAt > now and lock.Token ~= token then
					return nil
				end
				local nextEnvelope = {}
				for k, v in pairs(old) do
					nextEnvelope[k] = v
				end
				nextEnvelope.Data = reconcile(old.Data)
				nextEnvelope.SessionLock = {
					Token = token,
					JobId = game.JobId,
					ExpiresAt = now + LEASE_SECONDS,
				}
				return nextEnvelope
			end)
		end)
		if ok and type(envelope) == "table" and type(envelope.SessionLock) == "table" and envelope.SessionLock.Token == token then
			return true, envelope
		end
	end
	return false, "ProfileLockedOrUnavailable"
end

function PlayerDataService:Load(player: Player): boolean
	if player == nil or player.Parent == nil then
		return false
	end
	local existing = self.Profiles[player]
	if existing ~= nil then
		if existing.Loading == true then
			-- Single-flight: duplicate PlayerAdded/bootstrap/request loads must
			-- never race their own DataStore lease token.
			return false
		end
		if existing.Loaded == true and existing.Available == true then
			return true
		end
		if existing.Loaded == true and existing.Available ~= true and os.clock() - (existing.LastLoadAttempt or 0) < 2 then
			return false
		end
	end
	local entry = {
		Data = nil,
		Available = false,
		Dirty = false,
		Token = nil,
		Key = "User_" .. tostring(player.UserId),
		Loaded = false,
		Loading = true,
		LastLoadAttempt = os.clock(),
		LastSaveAt = os.clock(),
		LastLeaseAt = os.clock(),
		Revision = 0,
		Saving = false,
	}
	self.Profiles[player] = entry
	local ok, envelope = self:_loadEnvelope(player)
	if self.Profiles[player] ~= entry then
		-- Player removed or entry replaced while yielding.
		return false
	end
	if not ok or type(envelope) ~= "table" then
		entry.Loading = false
		self:_setUnavailable(player, tostring(envelope or "ProfileLoadFailed"), entry)
		return false
	end
	entry.Data = reconcile(envelope.Data)
	entry.Available = true
	entry.Loaded = true
	entry.Loading = false
	entry.Token = if type(envelope.SessionLock) == "table" then envelope.SessionLock.Token else nil
	entry.Dirty = false
	entry.LastSaveAt = os.clock()
	entry.LastLeaseAt = os.clock()
	entry.StudioMock = self.StudioMock
	if self.StudioMock then
		self.MemoryStore[entry.Key] = entry.Data
	end
	pcall(function()
		player:SetAttribute("ProfileLoaded", true)
		player:SetAttribute("ProfileAvailable", true)
		player:SetAttribute("ProfileError", nil)
	end)
	return true
end

function PlayerDataService:Get(player: Player): { [string]: any }?
	local entry = self.Profiles[player]
	if entry == nil or entry.Available ~= true then
		return nil
	end
	return entry.Data
end

function PlayerDataService:IsAvailable(player: Player): boolean
	local entry = self.Profiles[player]
	return entry ~= nil and entry.Available == true and entry.Data ~= nil
end

function PlayerDataService:MarkDirty(player: Player): ()
	local entry = self.Profiles[player]
	if entry ~= nil and entry.Available == true then
		entry.Dirty = true
		entry.Revision = (entry.Revision or 0) + 1
		if entry.StudioMock then
			self.MemoryStore[entry.Key] = entry.Data
		end
	end
end

function PlayerDataService:Mutate(player: Player, callback: (any) -> (any, any)): (boolean, any)
	local entry = self.Profiles[player]
	if entry == nil or entry.Available ~= true or entry.Data == nil then
		return false, "ProfileUnavailable"
	end
	if type(callback) ~= "function" then
		return false, "InvalidCallback"
	end
	local ok, changedProfile, result = pcall(callback, entry.Data)
	if not ok then
		warn("[PlayerDataService] Mutate callback failed: " .. tostring(changedProfile))
		return false, "MutationFailed"
	end
	if changedProfile ~= nil and type(changedProfile) == "table" then
		entry.Data = changedProfile
	end
	entry.Dirty = true
	entry.Revision = (entry.Revision or 0) + 1
	if entry.StudioMock then
		self.MemoryStore[entry.Key] = entry.Data
	end
	return true, result
end

function PlayerDataService:Save(player: Player, release: boolean?, pass: number?): boolean
	local passIndex = tonumber(pass) or 1
	local entry = self.Profiles[player]
	if entry == nil or entry.Available ~= true or entry.Data == nil then
		return false
	end
	if entry.StudioMock then
		self.MemoryStore[entry.Key] = entry.Data
		entry.Dirty = false
		entry.LastSaveAt = os.clock()
		entry.LastLeaseAt = os.clock()
		if release == true then
			self.Profiles[player] = nil
		end
		return true
	end
	-- Serialize writes per profile so an older snapshot can never land after a
	-- newer one (mutations may happen while UpdateAsync yields).
	while entry.Saving == true do
		task.wait(0.05)
		entry = self.Profiles[player]
		if entry == nil or entry.Available ~= true or entry.Data == nil then
			return false
		end
	end
	if self.Store == nil then
		return false
	end
	local token = entry.Token
	if token == nil then
		return false
	end
	entry.Saving = true
	local revisionAtSave = entry.Revision or 0
	local snapshot = reconcile(entry.Data)
	local success = false
	for attempt = 1, MAX_RETRIES do
		waitAttempt(attempt)
		local now = os.time()
		local ok, result = pcall(function()
			return self.Store:UpdateAsync(entry.Key, function(old)
				if type(old) ~= "table" or type(old.SessionLock) ~= "table" then
					return nil
				end
				if old.SessionLock.Token ~= token then
					return nil
				end
				local nextEnvelope = {}
				for k, v in pairs(old) do
					nextEnvelope[k] = v
				end
				nextEnvelope.Data = snapshot
				if release == true then
					nextEnvelope.SessionLock = nil
				else
					nextEnvelope.SessionLock = {
						Token = token,
						JobId = game.JobId,
						ExpiresAt = now + LEASE_SECONDS,
					}
				end
				return nextEnvelope
			end)
		end)
		if ok and type(result) == "table" then
			success = true
			break
		end
	end
	entry.Saving = false
	if success then
		entry.LastSaveAt = os.clock()
		entry.LastLeaseAt = os.clock()
		if (entry.Revision or 0) == revisionAtSave then
			entry.Dirty = false
			if release == true then
				self.Profiles[player] = nil
			end
		else
			-- A mutation landed while the async write was in flight; keep dirty
			-- so the next autosave/checkpoint writes the newer revision.
			entry.Dirty = true
			if release == true then
				if passIndex < 3 then
					return self:Save(player, true, passIndex + 1)
				end
				warn(string.format("[PlayerDataService] profile for %s kept after repeated mid-save mutations", tostring(player.Name)))
				return false
			end
		end
		return true
	end
	warn(string.format("[PlayerDataService] save failed for %s", tostring(player.Name)))
	return false
end

-- Extend the DataStore session lease without rewriting profile data. Needs to
-- run well inside LEASE_SECONDS while a player stays connected, even when idle.
function PlayerDataService:RenewLease(player: Player): boolean
	local entry = self.Profiles[player]
	if entry == nil or entry.Available ~= true or entry.StudioMock == true or self.Store == nil or entry.Token == nil then
		return false
	end
	if entry.Saving == true then
		return false
	end
	local token = entry.Token
	local ok, result = pcall(function()
		return self.Store:UpdateAsync(entry.Key, function(old)
			if type(old) ~= "table" or type(old.SessionLock) ~= "table" then
				return nil
			end
			if old.SessionLock.Token ~= token then
				return nil
			end
			local nextEnvelope = {}
			for k, v in pairs(old) do
				nextEnvelope[k] = v
			end
			nextEnvelope.SessionLock = {
				Token = token,
				JobId = game.JobId,
				ExpiresAt = os.time() + LEASE_SECONDS,
			}
			return nextEnvelope
		end)
	end)
	if ok and type(result) == "table" then
		entry.LastLeaseAt = os.clock()
		return true
	end
	warn(string.format("[PlayerDataService] lease renewal failed for %s", tostring(player.Name)))
	return false
end

function PlayerDataService:Release(player: Player): boolean
	-- On save failure keep the dirty entry in self.Profiles so SaveAll/BindToClose
	-- can retry; only a successful release removes it (Save handles that).
	local ok = self:Save(player, true)
	if ok then
		local entry = self.Profiles[player]
		if entry ~= nil and entry.StudioMock == true and entry.Dirty ~= true then
			self.Profiles[player] = nil
		end
	end
	return ok
end

function PlayerDataService:SaveAll(release: boolean?): ()
	for player, entry in pairs(self.Profiles) do
		if entry ~= nil and (entry.Dirty == true or release == true or player.Parent == Players) then
			local ok, err = pcall(function()
				self:Save(player, release)
			end)
			if not ok then
				warn("[PlayerDataService] SaveAll failed: " .. tostring(err))
			end
		end
	end
end

function PlayerDataService:Start(): ()
	if #self.Connections > 0 then
		return
	end
	local added = Players.PlayerAdded:Connect(function(player)
		task.spawn(function()
			pcall(function()
				self:Load(player)
			end)
		end)
	end)
	table.insert(self.Connections, added)
	local removing = Players.PlayerRemoving:Connect(function(player)
		pcall(function()
			self:Release(player)
		end)
	end)
	table.insert(self.Connections, removing)
	for _, player in ipairs(Players:GetPlayers()) do
		task.spawn(function()
			pcall(function()
				self:Load(player)
			end)
		end)
	end
	local lastAutosave = os.clock()
	local renewAccum = 0
	local RENEW_CHECK_SECONDS = 5
	local RENEW_EVERY_SECONDS = 45
	local hb = RunService.Heartbeat:Connect(function(dt)
		local now = os.clock()
		renewAccum += math.clamp(tonumber(dt) or 0, 0, 1)
		if renewAccum >= RENEW_CHECK_SECONDS then
			renewAccum = 0
			for player, entry in pairs(self.Profiles) do
				if player.Parent == Players
					and entry.Available == true
					and entry.StudioMock ~= true
					and entry.Token ~= nil
					and entry.Saving ~= true
					and now - (entry.LastLeaseAttempt or entry.LastLeaseAt or 0) >= RENEW_EVERY_SECONDS
				then
					entry.LastLeaseAttempt = now
					task.spawn(function()
						pcall(function()
							self:RenewLease(player)
						end)
					end)
				end
			end
		end
		if now - lastAutosave >= AUTOSAVE_SECONDS then
			lastAutosave = now
			for player, entry in pairs(self.Profiles) do
				if player.Parent == Players and entry.Available == true and entry.Dirty == true then
					task.spawn(function()
						pcall(function()
							self:Save(player, false)
						end)
					end)
				end
			end
		end
	end)
	table.insert(self.Connections, hb)
	local closeConn = game.BindToClose(function()
		self:SaveAll(true)
	end)
	self.CloseConnection = closeConn
end

function PlayerDataService:Stop(): ()
	pcall(function()
		self:SaveAll(true)
	end)
	for _, c in ipairs(self.Connections) do
		pcall(function()
			c:Disconnect()
		end)
	end
	table.clear(self.Connections)
	if self.CloseConnection ~= nil then
		pcall(function()
			self.CloseConnection:Disconnect()
		end)
		self.CloseConnection = nil
	end
end

return PlayerDataService
