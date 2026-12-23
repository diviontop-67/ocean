--!nonstrict
--[[
ShipInputValidator - pure helm input validation, clamping and rate limiting.

The server never trusts client values:
  * payload must be a table with finite numeric fields (NaN/inf rejected)
  * Throttle / Rudder / SailTrim clamped to [-1, 1], Brake to [0, 1]
  * optional Mode whitelist "Assist" | "SailOnly" (default "Assist");
    any other value rejects the payload
  * rate limited per player (default 15 messages / second sliding window)
  * only the current helm operator may send HelmInput

Pure module (no Instance/global access) so Lune tests require it directly.
]]

local ShipInputValidator = {}

ShipInputValidator.Limits = {
	Throttle = { Min = -1, Max = 1, Default = 0 },
	Rudder = { Min = -1, Max = 1, Default = 0 },
	SailTrim = { Min = -1, Max = 1, Default = 0 },
	Brake = { Min = 0, Max = 1, Default = 0 },
}

ShipInputValidator.DefaultMode = "Assist"
ShipInputValidator.ModeWhitelist = {
	Assist = true,
	SailOnly = true,
}

local function isFiniteNumber(v)
	return type(v) == "number" and v == v and v ~= math.huge and v ~= -math.huge
end

--- Validate a Mode value against the whitelist. Nil selects the default.
-- Returns the normalized mode string, or nil if the mode is not allowed.
function ShipInputValidator.sanitizeMode(value)
	if value == nil then
		return ShipInputValidator.DefaultMode
	end
	if type(value) ~= "string" then
		return nil
	end
	if ShipInputValidator.ModeWhitelist[value] ~= true then
		return nil
	end
	return value
end

--- Validate and clamp a raw payload. Returns a fresh normalized table or nil if
-- the payload is malformed (non-table, non-finite numeric field, or an
-- unsupported Mode value).
function ShipInputValidator.sanitize(raw)
	if type(raw) ~= "table" then
		return nil
	end
	local limits = ShipInputValidator.Limits
	for key, lim in pairs(limits) do
		local v = raw[key]
		if v ~= nil then
			if not isFiniteNumber(v) then
				return nil
			end
		end
	end
	local mode = ShipInputValidator.sanitizeMode(raw.Mode)
	if mode == nil then
		return nil
	end
	local out = {}
	for key, lim in pairs(limits) do
		local v = raw[key]
		if not isFiniteNumber(v) then
			v = lim.Default
		end
		out[key] = math.clamp(v, lim.Min, lim.Max)
	end
	out.Mode = mode
	return out
end

--- Convenience: clamp a single value, returning fallback for non-finite input.
function ShipInputValidator.clampField(key, value)
	local lim = ShipInputValidator.Limits[key]
	if lim == nil then
		return 0
	end
	if not isFiniteNumber(value) then
		return lim.Default
	end
	return math.clamp(value, lim.Min, lim.Max)
end

--- Sliding-window rate limiter. Usage:
--   local limiter = ShipInputValidator.newRateLimiter(15, 1.0)
--   if limiter:allow(player, os.clock()) then ... end
function ShipInputValidator.newRateLimiter(maxPerSecond, windowSeconds)
	local self = {
		max = maxPerSecond or 15,
		window = windowSeconds or 1.0,
		buckets = {},
	}
	function self:allow(player, now)
		local key = player
		now = now or os.clock()
		local bucket = self.buckets[key]
		if bucket == nil then
			bucket = { times = {}, head = 1, count = 0 }
			self.buckets[key] = bucket
		end
		-- Drop entries older than the window.
		local cutoff = now - self.window
		while bucket.count > 0 do
			local idx = bucket.head
			local oldest = bucket.times[idx]
			if oldest ~= nil and oldest <= cutoff then
				bucket.times[idx] = nil
				bucket.head = idx % self.max + 1
				bucket.count -= 1
			else
				break
			end
		end
		if bucket.count >= self.max then
			return false
		end
		-- Circular buffer slot reuse.
		local tailIdx = bucket.head + bucket.count
		if tailIdx > self.max then
			tailIdx = tailIdx - self.max
		end
		bucket.times[tailIdx] = now
		bucket.count += 1
		return true
	end
	function self:clear(player)
		if player == nil then
			self.buckets = {}
		else
			self.buckets[player] = nil
		end
	end
	return self
end

--- True only when `player` matches the current helm operator (non-nil).
function ShipInputValidator.isHelmOperator(player, helmPlayer)
	return player ~= nil and helmPlayer ~= nil and player == helmPlayer
end

--- Smooth a scalar toward a target with an exponential response (dt seconds).
function ShipInputValidator.approach(current, target, sharpness, dt)
	if dt <= 0 then
		return current
	end
	local alpha = 1 - math.exp(-sharpness * dt)
	if alpha ~= alpha then
		return target
	end
	return current + (target - current) * alpha
end

return ShipInputValidator
