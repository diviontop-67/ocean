--!strict
--[[
ShipInputLease - pure server-side helm input ordering / epoch / lease state.

Independent of Roblox services so it can be unit tested with Lune and injected
into ShipSystemServer. The server owns the epoch; clients echo the epoch and a
wrapping 32-bit sequence in each UnreliableRemoteEvent packet. A fresh valid
sample renews the lease; silence beyond `leaseSeconds` or an explicit reliable
release invalidates the epoch and returns neutral controls.

No CFrame, velocity or force writes live here.
]]

local MOD = 4294967296
local HALF = 2147483648
local MAX_UINT32 = 4294967295

local ShipInputValidator = nil
do
	local ok, mod = pcall(function()
		if script ~= nil and script.Parent ~= nil then
			local found = script.Parent:FindFirstChild("ShipInputValidator")
			if found ~= nil then
				return require(found)
			end
		end
		return require("./ShipInputValidator")
	end)
	if ok and type(mod) == "table" then
		ShipInputValidator = mod
	end
end

local ShipInputLease = {}
ShipInputLease.__index = ShipInputLease

ShipInputLease.Modulus = MOD
ShipInputLease.Half = HALF
ShipInputLease.DefaultLeaseSeconds = 0.35
ShipInputLease.DefaultMaxRate = 25

local NEUTRAL = table.freeze({
	Throttle = 0,
	Rudder = 0,
	SailTrim = 0,
	Brake = 0,
	Mode = "Assist",
})

local function isFinite(value: any): boolean
	return type(value) == "number"
		and value == value
		and value ~= math.huge
		and value ~= -math.huge
end

local function isUInt32(value: any): boolean
	return isFinite(value) and value >= 0 and value <= MAX_UINT32 and value == math.floor(value)
end

local function newerSequence(candidate: number, previous: number?): boolean
	if previous == nil then
		return true
	end
	local delta = (candidate - previous) % MOD
	return delta > 0 and delta < HALF
end

local function copyTable(source: any): any
	local out = {}
	if type(source) == "table" then
		for k, v in pairs(source) do
			out[k] = v
		end
	end
	return out
end

function ShipInputLease.neutral(): any
	return copyTable(NEUTRAL)
end

function ShipInputLease.new(opts: any?)
	opts = if type(opts) == "table" then opts else {}
	local self = setmetatable({}, ShipInputLease)
	self.MaxRate = math.max(1, math.floor(tonumber(opts.maxRate) or ShipInputLease.DefaultMaxRate))
	self.LeaseSeconds = math.max(0.05, tonumber(opts.leaseSeconds) or ShipInputLease.DefaultLeaseSeconds)
	self.Sanitizer = opts.sanitizer or (if ShipInputValidator ~= nil then ShipInputValidator.sanitize else nil)
	self.CurrentHelm = nil
	self.Epoch = 0
	self.Sequence = nil
	self.ReceivedAt = nil
	self.RateWindowAt = -math.huge
	self.RateCount = 0
	self.Stats = {
		Accepted = 0,
		Rejected = 0,
		StaleSequence = 0,
		StaleEpoch = 0,
		NotHelm = 0,
		RateLimited = 0,
		LeaseExpiries = 0,
		Releases = 0,
		EpochsIssued = 0,
	}
	return self
end

function ShipInputLease:_bumpEpoch(): number
	self.Epoch = (self.Epoch + 1) % MOD
	self.EpochsIssued = self.Stats.EpochsIssued + 1
	self.Stats.EpochsIssued = self.EpochsIssued
	return self.Epoch
end

--- Set/confirm the server-observed helm occupant. Changing the occupant bumps
--- the epoch and clears sequence/lease state. Returns the current epoch.
function ShipInputLease:setHelm(playerKey: any): number
	if playerKey ~= nil and playerKey == self.CurrentHelm then
		return self.Epoch
	end
	self.CurrentHelm = playerKey
	self.Sequence = nil
	self.ReceivedAt = nil
	self.RateWindowAt = -math.huge
	self.RateCount = 0
	return self:_bumpEpoch()
end

--- Clear helm authority and invalidate all in-flight packets.
function ShipInputLease:clearHelm(): number
	self.CurrentHelm = nil
	self.Sequence = nil
	self.ReceivedAt = nil
	self.RateWindowAt = -math.huge
	self.RateCount = 0
	return self:_bumpEpoch()
end

--- Re-issue a fresh epoch to the current helm occupant (lease expiry/release).
--- Existing in-flight packets from the old epoch become invalid; controls stay
--- neutral until a fresh packet with the new epoch/sequence arrives.
function ShipInputLease:reissueEpoch(): number
	self.Sequence = nil
	self.ReceivedAt = nil
	self.RateWindowAt = -math.huge
	self.RateCount = 0
	return self:_bumpEpoch()
end

function ShipInputLease:removePlayer(playerKey: any): boolean
	if self.CurrentHelm == playerKey and playerKey ~= nil then
		self:clearHelm()
		return true
	end
	return false
end

function ShipInputLease:getEpoch(): number
	return self.Epoch
end

function ShipInputLease:getCurrentHelm(): any
	return self.CurrentHelm
end

function ShipInputLease:getSequence(): number?
	return self.Sequence
end

function ShipInputLease:isCurrent(playerKey: any): boolean
	return playerKey ~= nil and self.CurrentHelm == playerKey
end

function ShipInputLease:getLeaseAge(nowClock: number): number?
	if self.ReceivedAt == nil or not isFinite(nowClock) then
		return nil
	end
	return math.max(0, nowClock - self.ReceivedAt)
end

function ShipInputLease:getStats(): any
	return copyTable(self.Stats)
end

--- Accept one continuous helm sample. `validContext` must be the server's
--- own session/seat/operator check result (never a client-supplied flag).
-- Returns ok, reason, cleanControls. cleanControls is nil on rejection.
function ShipInputLease:accept(playerKey: any, payload: any, validContext: boolean, nowClock: number): (boolean, string, any?)
	if self.CurrentHelm == nil or playerKey == nil or playerKey ~= self.CurrentHelm then
		self.Stats.NotHelm += 1
		self.Stats.Rejected += 1
		return false, "NotHelm", nil
	end
	if validContext ~= true then
		self.Stats.Rejected += 1
		return false, "InvalidContext", nil
	end
	if type(payload) ~= "table" then
		self.Stats.Rejected += 1
		return false, "InvalidPayload", nil
	end
	local epoch = payload.InputEpoch
	if not isUInt32(epoch) or epoch ~= self.Epoch then
		self.Stats.StaleEpoch += 1
		self.Stats.Rejected += 1
		return false, "StaleEpoch", nil
	end
	local sequence = payload.Sequence
	if not isUInt32(sequence) then
		self.Stats.Rejected += 1
		return false, "InvalidSequence", nil
	end
	if not newerSequence(sequence, self.Sequence) then
		self.Stats.StaleSequence += 1
		self.Stats.Rejected += 1
		return false, "StaleSequence", nil
	end
	if not isFinite(nowClock) then
		self.Stats.Rejected += 1
		return false, "InvalidClock", nil
	end
	-- Per-second receiver-side sanity limit.
	if nowClock - self.RateWindowAt >= 1.0 then
		self.RateWindowAt = nowClock
		self.RateCount = 0
	end
	if self.RateCount >= self.MaxRate then
		self.Stats.RateLimited += 1
		self.Stats.Rejected += 1
		return false, "RateLimited", nil
	end
	self.RateCount += 1
	local sanitize = self.Sanitizer
	if type(sanitize) ~= "function" then
		self.Stats.Rejected += 1
		return false, "SanitizerUnavailable", nil
	end
	local clean = sanitize(payload)
	if clean == nil then
		self.Stats.Rejected += 1
		return false, "InvalidPayload", nil
	end
	self.Sequence = sequence
	self.ReceivedAt = nowClock
	self.Stats.Accepted += 1
	return true, "Ok", clean
end

--- Explicit reliable release. Only the current helm with the current epoch
--- may release. Re-issues an epoch so older unreliable packets cannot revive
--- controls after release.
function ShipInputLease:release(playerKey: any, epoch: any): (boolean, string, number?)
	if self.CurrentHelm == nil or playerKey ~= self.CurrentHelm then
		self.Stats.NotHelm += 1
		return false, "NotHelm", nil
	end
	if not isUInt32(epoch) or epoch ~= self.Epoch then
		self.Stats.StaleEpoch += 1
		return false, "StaleEpoch", nil
	end
	local nextEpoch = self:reissueEpoch()
	self.Stats.Releases += 1
	return true, "Released", nextEpoch
end

--- Lease watchdog. Returns expired, playerKey, newEpoch.
function ShipInputLease:tick(nowClock: number): (boolean, any?, number?)
	if self.CurrentHelm == nil or self.ReceivedAt == nil or not isFinite(nowClock) then
		return false, nil, nil
	end
	if nowClock - self.ReceivedAt > self.LeaseSeconds then
		local newEpoch = self:reissueEpoch()
		self.Stats.LeaseExpiries += 1
		return true, self.CurrentHelm, newEpoch
	end
	return false, nil, nil
end

return ShipInputLease
