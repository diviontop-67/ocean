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

function PlayerDataService:_setUnavailable(player: Player, reason: string)
	self.Profiles[player] = {
		Data = nil,
		Available = false,
		Dirty = false,
		Token = nil,
		Key = "User_" .. tostring(player.UserId),
		Reason = reason,
		Loaded = true,
		LastSaveAt = os.clock(),
	}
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
	if existing ~= nil and existing.Loaded == true then
		return existing.Available == true
	end
	local entry = {
		Data = nil,
		Available = false,
		Dirty = false,
		Token = nil,
		Key = "User_" .. tostring(player.UserId),
		Loaded = false,
		LastSaveAt = os.clock(),
	}
	self.Profiles[player] = entry
	local ok, envelope = self:_loadEnvelope(player)
	if not ok or type(envelope) ~= "table" then
		self:_setUnavailable(player, tostring(envelope or "ProfileLoadFailed"))
		return false
	end
	entry.Data = reconcile(envelope.Data)
	entry.Available = true
	entry.Loaded = true
	entry.Token = if type(envelope.SessionLock) == "table" then envelope.SessionLock.Token else nil
	entry.Dirty = false
	entry.LastSaveAt = os.clock()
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
	if entry.StudioMock then
		self.MemoryStore[entry.Key] = entry.Data
	end
	return true, result
end

function PlayerDataService:Save(player: Player, release: boolean?): boolean
	local entry = self.Profiles[player]
	if entry == nil or entry.Available ~= true or entry.Data == nil then
		return false
	end
	if entry.StudioMock then
		self.MemoryStore[entry.Key] = entry.Data
		entry.Dirty = false
		entry.LastSaveAt = os.clock()
		if release == true then
			self.Profiles[player] = nil
		end
		return true
	end
	if self.Store == nil then
		return false
	end
	local token = entry.Token
	if token == nil then
		return false
	end
	local snapshot = reconcile(entry.Data)
	local now = os.time()
	for attempt = 1, MAX_RETRIES do
		waitAttempt(attempt)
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
			entry.Dirty = false
			entry.LastSaveAt = os.clock()
			if release == true then
				self.Profiles[player] = nil
			end
			return true
		end
	end
	warn(string.format("[PlayerDataService] save failed for %s", tostring(player.Name)))
	return false
end

function PlayerDataService:Release(player: Player): boolean
	local ok = self:Save(player, true)
	local entry = self.Profiles[player]
	if entry ~= nil and (entry.Available ~= true or entry.StudioMock) then
		self.Profiles[player] = nil
	end
	return ok
end

function PlayerDataService:SaveAll(release: boolean?): ()
	for player in pairs(self.Profiles) do
		if player.Parent == Players then
			local ok, err = pcall(function()
				self:Save(player, release)
			end)
			if not ok then
				warn("[PlayerDataService] SaveAll failed: " .. tostring(err))
			end
		else
			self.Profiles[player] = nil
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
	local hb = RunService.Heartbeat:Connect(function()
		local now = os.clock()
		if now - lastAutosave < AUTOSAVE_SECONDS then
			return
		end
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
	end)
	table.insert(self.Connections, hb)
	local closeConn = game.BindToClose(function()
		self:SaveAll(true)
	end)
	self.CloseConnection = closeConn
end

function PlayerDataService:Stop(): ()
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
