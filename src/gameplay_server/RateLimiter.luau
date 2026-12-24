--!strict
--[[
RateLimiter - per-player token/window buckets for remote-event hardening.
]]

local RateLimiter = {}
RateLimiter.__index = RateLimiter

function RateLimiter.new(windowSeconds: number, maxCalls: number)
	return setmetatable({
		Window = math.max(0.05, tonumber(windowSeconds) or 1),
		MaxCalls = math.max(1, math.floor(tonumber(maxCalls) or 1)),
		Buckets = {},
	}, RateLimiter)
end

function RateLimiter:Allow(key: any, now: number?): boolean
	local t = if type(now) == "number" then now else os.clock()
	local bucket = self.Buckets[key]
	if bucket == nil or t - bucket.Start >= self.Window then
		self.Buckets[key] = { Start = t, Count = 1 }
		return true
	end
	if bucket.Count >= self.MaxCalls then
		return false
	end
	bucket.Count += 1
	return true
end

function RateLimiter:Remove(key: any): ()
	self.Buckets[key] = nil
end

function RateLimiter:Clear(): ()
	table.clear(self.Buckets)
end

return RateLimiter
