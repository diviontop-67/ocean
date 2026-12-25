--!strict
--[[
StationLeaseService - short server-time station leases for shared ship
stations (helm, trap winch, cooker slot, chart interaction, etc.). Leases are
session-scoped, generation-tagged, expire automatically and can be renewed or
released by the holder only. Pure state + callbacks; no remotes and no ship
physics. Visible occupancy is derived from active leases. A new helm holder
receives a monotonic lease generation so stale pilot packets can be rejected.
]]

local StationLeaseService = {}
StationLeaseService.__index = StationLeaseService

StationLeaseService.DefaultLeaseSeconds = 6
StationLeaseService.MinLeaseSeconds = 1
StationLeaseService.MaxLeaseSeconds = 15
StationLeaseService.RenewCooldownSeconds = 0.25
StationLeaseService.MaxDisplayNameLength = 32
StationLeaseService.MaxSessionIdLength = 64

local VIRTUAL_STATIONS = {
	TrapWinch = { Id = "TrapWinch", DisplayName = "Trap Winch", ShortLabel = "WINCH", TTLSeconds = 5, Exclusive = true, AllowsAssistants = false },
	CookerSlot = { Id = "CookerSlot", DisplayName = "Cooker Slot", ShortLabel = "COOKER", TTLSeconds = 5, Exclusive = true, AllowsAssistants = false },
	ChartTable = { Id = "ChartTable", DisplayName = "Chart Table", ShortLabel = "CHART", TTLSeconds = 5, Exclusive = true, AllowsAssistants = false },
}

local EXCLUSIVE_STATIONS = {
	Helm = true,
	TrapWinch = true,
	CookerSlot = true,
	ChartTable = true,
	HarpoonPort = true,
	HarpoonStarboard = true,
}

local STATION_SHORT_LABELS = {
	Helm = "HELM",
	BilgePump = "PUMP",
	AnchorWindlass = "ANCHOR",
	ForeSailTrim = "FORE SAIL",
	MainSailTrim = "MAIN SAIL",
	RepairPointPort = "REPAIR P",
	RepairPointStarboard = "REPAIR S",
	HarpoonPort = "HARPOON P",
	HarpoonStarboard = "HARPOON S",
	TrapWinch = "TRAP WINCH",
	CookerSlot = "COOKER",
	ChartTable = "CHART",
}

local function isFiniteNumber(value: any): boolean
	return type(value) == "number" and value == value and value ~= math.huge and value ~= -math.huge
end

local function isPositiveInteger(value: any): boolean
	return isFiniteNumber(value) and value == math.floor(value) and value > 0
end

local function isNonEmptyString(value: any, maxLength: number?): boolean
	if type(value) ~= "string" or #value < 1 then
		return false
	end
	if maxLength ~= nil and #value > maxLength then
		return false
	end
	return true
end

local function sanitizeName(value: any, fallback: string): string
	if type(value) ~= "string" then
		return fallback
	end
	local trimmed = string.match(value, "^%s*(.-)%s*$")
	if trimmed == nil or trimmed == "" then
		return fallback
	end
	trimmed = string.gsub(trimmed, "[%c]", " ")
	if #trimmed > StationLeaseService.MaxDisplayNameLength then
		trimmed = string.sub(trimmed, 1, StationLeaseService.MaxDisplayNameLength)
	end
	return trimmed
end

function StationLeaseService.new(ctx: any?)
	local self = setmetatable({}, StationLeaseService)
	self.Ctx = if type(ctx) == "table" then ctx else {}
	self.Leases = {}
	self.Generations = {}
	self.Releases = {}
	self.HelmGeneration = 0
	self.LeaseSeconds = math.clamp(
		tonumber(self.Ctx.StationLeaseSeconds) or StationLeaseService.DefaultLeaseSeconds,
		StationLeaseService.MinLeaseSeconds,
		StationLeaseService.MaxLeaseSeconds
	)
	self.Stations = {}
	self.StationOrder = {}
	self:_registerStations()
	return self
end

function StationLeaseService:_addStation(spec: any): ()
	local id = spec.Id
	if not isNonEmptyString(id, 48) or self.Stations[id] ~= nil then
		return
	end
	local entry = {
		Id = id,
		DisplayName = sanitizeName(spec.DisplayName, id),
		ShortLabel = sanitizeName(spec.ShortLabel or STATION_SHORT_LABELS[id] or spec.DisplayName, id),
		TTLSeconds = math.clamp(
			tonumber(spec.TTLSeconds) or self.LeaseSeconds,
			StationLeaseService.MinLeaseSeconds,
			StationLeaseService.MaxLeaseSeconds
		),
		Exclusive = spec.Exclusive == true or EXCLUSIVE_STATIONS[id] == true,
		AllowsAssistants = spec.AllowsAssistants ~= false and EXCLUSIVE_STATIONS[id] ~= true,
	}
	table.freeze(entry)
	self.Stations[id] = entry
	table.insert(self.StationOrder, id)
end

function StationLeaseService:_registerStations()
	local catalog = self.Ctx.StationCatalog
	if type(catalog) == "table" then
		local entries = {}
		for key, spec in pairs(catalog) do
			if type(key) == "string" and type(spec) == "table" and type(key) ~= "Id" then
				if type(spec.Id) == "string" or type(spec.Type) == "string" then
					local id = if type(spec.Id) == "string" then spec.Id else key
					table.insert(entries, {
						Id = id,
						DisplayName = spec.DisplayName or id,
						ShortLabel = if type(spec.ShortLabel) == "string" then spec.ShortLabel else nil,
						TTLSeconds = if type(spec.LeaseSeconds) == "number" then spec.LeaseSeconds else nil,
					})
				end
			end
		end
		table.sort(entries, function(a, b)
			return a.Id < b.Id
		end)
		for _, entry in ipairs(entries) do
			self:_addStation(entry)
		end
	end
	local virtualOrder = { "TrapWinch", "CookerSlot", "ChartTable" }
	for _, id in ipairs(virtualOrder) do
		self:_addStation(VIRTUAL_STATIONS[id])
	end
	-- Always support the core ship stations even if a partial catalog was
	-- injected in a test or during early boot.
	for _, id in ipairs({ "Helm", "BilgePump", "AnchorWindlass", "ForeSailTrim", "MainSailTrim", "RepairPointPort", "RepairPointStarboard", "HarpoonPort", "HarpoonStarboard" }) do
		if self.Stations[id] == nil then
			self:_addStation({ Id = id, DisplayName = id, ShortLabel = STATION_SHORT_LABELS[id] or id })
		end
	end
	table.sort(self.StationOrder)
end

function StationLeaseService:_now(now: any): number
	if isFiniteNumber(now) then
		return now
	end
	local clock = self.Ctx.Now
	if type(clock) == "function" then
		local ok, value = pcall(clock)
		if ok and isFiniteNumber(value) then
			return value
		end
	end
	return os.clock()
end

function StationLeaseService:_notify(event: string, lease: any?, reason: string?)
	local callback = self.Ctx.OnStationLeaseChanged or self.OnStationLeaseChanged
	if type(callback) == "function" then
		local ok, err = pcall(callback, event, if lease ~= nil then self:_cloneLease(lease) else nil, reason)
		if not ok then
			warn("[StationLeaseService] OnStationLeaseChanged failed: " .. tostring(err))
		end
	end
	if lease ~= nil and lease.StationId == "Helm" then
		local helmCallback = self.Ctx.OnHelmLeaseChanged or self.OnHelmLeaseChanged
		if type(helmCallback) == "function" then
			local holder = if event == "Released" or event == "Expired" or event == "PlayerRemoving" or event == "Reset" then nil else lease.UserId
			pcall(helmCallback, event, holder, lease.Generation, reason)
		end
	end
end

function StationLeaseService:_bumpGeneration(stationId: string): number
	local nextGeneration = ((self.Generations[stationId] or 0) + 1) % 4294967296
	if nextGeneration == 0 then
		nextGeneration = 1
	end
	self.Generations[stationId] = nextGeneration
	if stationId == "Helm" then
		self.HelmGeneration = nextGeneration
	end
	return nextGeneration
end

function StationLeaseService:_cloneLease(lease: any): any
	return {
		StationId = lease.StationId,
		StationLabel = lease.StationLabel,
		StationShortLabel = lease.StationShortLabel,
		UserId = lease.UserId,
		DisplayName = lease.DisplayName,
		SessionId = lease.SessionId,
		Generation = lease.Generation,
		AcquiredAt = lease.AcquiredAt,
		ExpiresAt = lease.ExpiresAt,
		RenewedAt = lease.RenewedAt,
		RenewCount = lease.RenewCount,
		TTLSeconds = lease.TTLSeconds,
		AllowsAssistants = lease.AllowsAssistants,
		Exclusive = lease.Exclusive,
		RoleId = lease.RoleId,
		RoleShortLabel = lease.RoleShortLabel,
		Revision = lease.Revision,
	}
end

function StationLeaseService:_recordRelease(lease: any, reason: string, now: number): ()
	self.Releases[lease.StationId] = {
		StationId = lease.StationId,
		UserId = lease.UserId,
		SessionId = lease.SessionId,
		Generation = lease.Generation,
		Reason = reason,
		At = now,
	}
end

function StationLeaseService:_expireStation(stationId: string, now: number): any?
	local lease = self.Leases[stationId]
	if lease == nil then
		return nil
	end
	if now < lease.ExpiresAt then
		return nil
	end
	self.Leases[stationId] = nil
	self:_bumpGeneration(stationId)
	self:_recordRelease(lease, "Expired", now)
	self:_notify("Expired", lease, "Expired")
	return lease
end

function StationLeaseService:GetStation(stationId: any): any?
	if type(stationId) ~= "string" then
		return nil
	end
	return self.Stations[stationId]
end

function StationLeaseService:ResolveStationId(value: any): string?
	if type(value) ~= "string" then
		return nil
	end
	if self.Stations[value] ~= nil then
		return value
	end
	for _, id in ipairs(self.StationOrder) do
		local entry = self.Stations[id]
		if entry ~= nil and string.lower(entry.DisplayName) == string.lower(value) then
			return id
		end
	end
	return nil
end

function StationLeaseService:Acquire(sessionId: any, stationId: any, userId: any, now: any, opts: any): (boolean, any)
	local timestamp = self:_now(now)
	local options = if type(opts) == "table" then opts else {}
	if not isNonEmptyString(sessionId, StationLeaseService.MaxSessionIdLength) then
		return false, "InvalidSession"
	end
	local canonicalStation = self:ResolveStationId(stationId)
	if canonicalStation == nil then
		return false, "UnknownStation"
	end
	if not isPositiveInteger(userId) then
		return false, "InvalidUser"
	end
	local station = self.Stations[canonicalStation]
	local previousLease = self.Leases[canonicalStation]
	local previousHolder = if previousLease ~= nil then previousLease.UserId else nil
	self:_expireStation(canonicalStation, timestamp)
	local existing = self.Leases[canonicalStation]
	if existing ~= nil then
		if existing.UserId == userId and existing.SessionId == sessionId then
			return false, "AlreadyHeld"
		end
		return false, "StationOccupied"
	end
	local validateUser = options.ValidateUser or self.Ctx.ValidateUser
	if type(validateUser) == "function" then
		local ok, valid = pcall(validateUser, sessionId, userId, canonicalStation)
		if not ok or valid == false then
			return false, "NotCrewMember"
		end
	end
	local ttl = math.clamp(
		tonumber(options.TTLSeconds) or station.TTLSeconds or self.LeaseSeconds,
		StationLeaseService.MinLeaseSeconds,
		StationLeaseService.MaxLeaseSeconds
	)
	local generation = self:_bumpGeneration(canonicalStation)
	local roleId = if type(options.RoleId) == "string" and #options.RoleId <= 32 then options.RoleId else nil
	local roleShort = if type(options.RoleShortLabel) == "string" and #options.RoleShortLabel <= 12 then options.RoleShortLabel else nil
	local displayName = sanitizeName(options.DisplayName, "Crew " .. tostring(userId))
	local lease = {
		StationId = canonicalStation,
		StationLabel = station.DisplayName,
		StationShortLabel = station.ShortLabel,
		UserId = userId,
		DisplayName = displayName,
		SessionId = sessionId,
		Generation = generation,
		AcquiredAt = timestamp,
		ExpiresAt = timestamp + ttl,
		RenewedAt = timestamp,
		RenewCount = 0,
		TTLSeconds = ttl,
		AllowsAssistants = station.AllowsAssistants == true,
		Exclusive = station.Exclusive == true,
		RoleId = roleId,
		RoleShortLabel = roleShort,
		Revision = 1,
	}
	self.Leases[canonicalStation] = lease
	if canonicalStation == "Helm" then
		local transferCallback = self.Ctx.OnHelmTransfer or self.OnHelmTransfer
		if type(transferCallback) == "function" then
			pcall(transferCallback, previousHolder, userId, generation, lease.SessionId)
		end
	end
	self:_notify("Acquired", lease, nil)
	return true, self:_cloneLease(lease)
end

function StationLeaseService:Renew(sessionId: any, stationId: any, userId: any, now: any, generation: any, opts: any): (boolean, any)
	local timestamp = self:_now(now)
	local options = if type(opts) == "table" then opts else {}
	if not isNonEmptyString(sessionId, StationLeaseService.MaxSessionIdLength) then
		return false, "InvalidSession"
	end
	local canonicalStation = self:ResolveStationId(stationId)
	if canonicalStation == nil then
		return false, "UnknownStation"
	end
	if not isPositiveInteger(userId) then
		return false, "InvalidUser"
	end
	if generation ~= nil and not isPositiveInteger(generation) then
		return false, "InvalidGeneration"
	end
	local expired = self:_expireStation(canonicalStation, timestamp)
	if expired ~= nil then
		return false, "LeaseExpired"
	end
	local lease = self.Leases[canonicalStation]
	if lease == nil then
		return false, "NoLease"
	end
	if lease.SessionId ~= sessionId then
		return false, "WrongSession"
	end
	if lease.UserId ~= userId then
		return false, "NotHolder"
	end
	if generation ~= nil and lease.Generation ~= generation then
		return false, "StaleGeneration"
	end
	if options.ForceRenew ~= true and timestamp - lease.RenewedAt < StationLeaseService.RenewCooldownSeconds then
		return false, "RenewTooSoon"
	end
	lease.ExpiresAt = timestamp + lease.TTLSeconds
	lease.RenewedAt = timestamp
	lease.RenewCount += 1
	lease.Revision = (lease.Revision + 1) % 4294967296
	self:_notify("Renewed", lease, nil)
	return true, self:_cloneLease(lease)
end

function StationLeaseService:Release(sessionId: any, stationId: any, userId: any, now: any, generation: any, reason: any): (boolean, string?)
	local timestamp = self:_now(now)
	if not isNonEmptyString(sessionId, StationLeaseService.MaxSessionIdLength) then
		return false, "InvalidSession"
	end
	local canonicalStation = self:ResolveStationId(stationId)
	if canonicalStation == nil then
		return false, "UnknownStation"
	end
	if not isPositiveInteger(userId) then
		return false, "InvalidUser"
	end
	if generation ~= nil and not isPositiveInteger(generation) then
		return false, "InvalidGeneration"
	end
	local expired = self:_expireStation(canonicalStation, timestamp)
	if expired ~= nil then
		return false, "LeaseExpired"
	end
	local lease = self.Leases[canonicalStation]
	if lease == nil then
		return false, "NoLease"
	end
	if lease.SessionId ~= sessionId then
		return false, "WrongSession"
	end
	if lease.UserId ~= userId then
		return false, "NotHolder"
	end
	if generation ~= nil and lease.Generation ~= generation then
		return false, "StaleGeneration"
	end
	local releaseReason = if type(reason) == "string" and #reason <= 32 then reason else "Released"
	self.Leases[canonicalStation] = nil
	self:_bumpGeneration(canonicalStation)
	self:_recordRelease(lease, releaseReason, timestamp)
	self:_notify("Released", lease, releaseReason)
	return true, nil
end

function StationLeaseService:Validate(sessionId: any, stationId: any, userId: any, generation: any, now: any): (boolean, string?)
	local timestamp = self:_now(now)
	local canonicalStation = self:ResolveStationId(stationId)
	if canonicalStation == nil then
		return false, "UnknownStation"
	end
	if not isPositiveInteger(userId) then
		return false, "InvalidUser"
	end
	if generation ~= nil and not isPositiveInteger(generation) then
		return false, "InvalidGeneration"
	end
	self:_expireStation(canonicalStation, timestamp)
	local lease = self.Leases[canonicalStation]
	if lease == nil then
		return false, "NoLease"
	end
	if lease.SessionId ~= sessionId then
		return false, "WrongSession"
	end
	if lease.UserId ~= userId then
		return false, "NotHolder"
	end
	if generation ~= nil and lease.Generation ~= generation then
		return false, "StaleGeneration"
	end
	return true, nil
end

function StationLeaseService:ValidateHelmEpoch(sessionId: any, userId: any, generation: any, now: any): (boolean, string?)
	if not isPositiveInteger(generation) then
		return false, "InvalidGeneration"
	end
	return self:Validate(sessionId, "Helm", userId, generation, now)
end

function StationLeaseService:GetLease(stationId: any, now: any): any?
	local canonicalStation = self:ResolveStationId(stationId)
	if canonicalStation == nil then
		return nil
	end
	self:_expireStation(canonicalStation, self:_now(now))
	local lease = self.Leases[canonicalStation]
	if lease == nil then
		return nil
	end
	return self:_cloneLease(lease)
end

function StationLeaseService:GetOccupant(stationId: any, now: any): number?
	local lease = self:GetLease(stationId, now)
	return if lease ~= nil then lease.UserId else nil
end

function StationLeaseService:IsStationAvailable(stationId: any, now: any): boolean
	local canonicalStation = self:ResolveStationId(stationId)
	if canonicalStation == nil then
		return false
	end
	self:_expireStation(canonicalStation, self:_now(now))
	return self.Leases[canonicalStation] == nil
end

function StationLeaseService:GetLeasesForUser(userId: any, now: any): { any }
	local out = {}
	if not isPositiveInteger(userId) then
		return out
	end
	local timestamp = self:_now(now)
	-- Expire all first so iteration never returns stale leases.
	for _, stationId in ipairs(self.StationOrder) do
		self:_expireStation(stationId, timestamp)
	end
	for _, stationId in ipairs(self.StationOrder) do
		local lease = self.Leases[stationId]
		if lease ~= nil and lease.UserId == userId then
			table.insert(out, self:_cloneLease(lease))
		end
	end
	return out
end

function StationLeaseService:GetLeaseCount(now: any): number
	local timestamp = self:_now(now)
	for _, stationId in ipairs(self.StationOrder) do
		self:_expireStation(stationId, timestamp)
	end
	local count = 0
	for _ in pairs(self.Leases) do
		count += 1
	end
	return count
end

function StationLeaseService:_occupancyLabel(lease: any): string
	local stationLabel = string.upper(tostring(lease.StationShortLabel or lease.StationLabel or lease.StationId))
	local role = if type(lease.RoleShortLabel) == "string" and #lease.RoleShortLabel > 0
		then string.lower(lease.RoleShortLabel)
		else "occupied"
	return stationLabel .. " — " .. role
end

function StationLeaseService:GetVisibleOccupancy(sessionId: any, now: any): { any }
	local timestamp = self:_now(now)
	local out = {}
	for _, stationId in ipairs(self.StationOrder) do
		self:_expireStation(stationId, timestamp)
		local lease = self.Leases[stationId]
		if lease ~= nil and (sessionId == nil or lease.SessionId == sessionId) then
			table.insert(out, {
				StationId = lease.StationId,
				StationLabel = lease.StationLabel,
				DisplayName = lease.StationLabel,
				UserId = lease.UserId,
				OccupantName = lease.DisplayName,
				SessionId = lease.SessionId,
				Generation = lease.Generation,
				AllowsAssistants = lease.AllowsAssistants,
				RoleId = lease.RoleId,
				RoleShortLabel = lease.RoleShortLabel,
				Label = self:_occupancyLabel(lease),
				ExpiresAt = lease.ExpiresAt,
				Revision = lease.Revision,
			})
		end
	end
	return out
end

function StationLeaseService:GetSummary(sessionId: any, now: any): { [string]: any }
	local timestamp = self:_now(now)
	local summary = {}
	for _, stationId in ipairs(self.StationOrder) do
		self:_expireStation(stationId, timestamp)
		local station = self.Stations[stationId]
		local lease = self.Leases[stationId]
		local occupied = lease ~= nil and (sessionId == nil or lease.SessionId == sessionId)
		summary[stationId] = {
			StationId = stationId,
			DisplayName = station.DisplayName,
			Occupied = occupied,
			Label = if occupied then self:_occupancyLabel(lease) else string.upper(tostring(station.ShortLabel or station.DisplayName)) .. " — free",
			UserId = if occupied then lease.UserId else nil,
			OccupantName = if occupied then lease.DisplayName else nil,
			RoleShortLabel = if occupied then lease.RoleShortLabel else nil,
			Generation = if occupied then lease.Generation else (self.Generations[stationId] or 0),
			ExpiresAt = if occupied then lease.ExpiresAt else nil,
			AllowsAssistants = station.AllowsAssistants == true,
		}
	end
	return summary
end

function StationLeaseService:Expire(now: any): { any }
	local timestamp = self:_now(now)
	local expired = {}
	for _, stationId in ipairs(self.StationOrder) do
		local lease = self:_expireStation(stationId, timestamp)
		if lease ~= nil then
			table.insert(expired, self:_cloneLease(lease))
		end
	end
	return expired
end

function StationLeaseService:RemovePlayer(userId: any, now: any): number
	if not isPositiveInteger(userId) then
		return 0
	end
	local timestamp = self:_now(now)
	local released = 0
	for _, stationId in ipairs(self.StationOrder) do
		local lease = self.Leases[stationId]
		if lease ~= nil and lease.UserId == userId then
			self.Leases[stationId] = nil
			self:_bumpGeneration(stationId)
			self:_recordRelease(lease, "PlayerRemoving", timestamp)
			self:_notify("PlayerRemoving", lease, "PlayerRemoving")
			released += 1
		end
	end
	return released
end

function StationLeaseService:ResetForVoyage(sessionId: any, now: any): number
	local timestamp = self:_now(now)
	local cleared = 0
	for _, stationId in ipairs(self.StationOrder) do
		local lease = self.Leases[stationId]
		if lease ~= nil and (sessionId == nil or lease.SessionId == sessionId) then
			self.Leases[stationId] = nil
			self:_bumpGeneration(stationId)
			self:_recordRelease(lease, "Reset", timestamp)
			self:_notify("Reset", lease, "Reset")
			cleared += 1
		end
	end
	if sessionId == nil then
		table.clear(self.Releases)
		table.clear(self.Leases)
		-- Generations stay monotonic across voyages so a stale helm packet
		-- from the previous session can never match a fresh lease.
		for _, stationId in ipairs(self.StationOrder) do
			self:_bumpGeneration(stationId)
		end
	end
	return cleared
end

function StationLeaseService:Stop(): ()
	for _, stationId in ipairs(self.StationOrder) do
		self.Leases[stationId] = nil
		self:_bumpGeneration(stationId)
	end
	table.clear(self.Releases)
end

return StationLeaseService
