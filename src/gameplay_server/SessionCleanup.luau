--!strict
--[[
SessionCleanup - central registry of voyage-session cleanup callbacks. Services
register cleanup once per session; disconnecting all players runs callbacks
without banking cargo.
]]

local SessionCleanup = {}
SessionCleanup.__index = SessionCleanup

function SessionCleanup.new()
	return setmetatable({ Callbacks = {} }, SessionCleanup)
end

function SessionCleanup:Register(sessionId: string, key: string, callback: () -> ()): ()
	if type(sessionId) ~= "string" or sessionId == "" then
		return
	end
	if type(key) ~= "string" or key == "" or type(callback) ~= "function" then
		return
	end
	self.Callbacks[sessionId] = self.Callbacks[sessionId] or {}
	self.Callbacks[sessionId][key] = callback
end

function SessionCleanup:Unregister(sessionId: string, key: string): ()
	local bucket = self.Callbacks[sessionId]
	if bucket ~= nil then
		bucket[key] = nil
		if next(bucket) == nil then
			self.Callbacks[sessionId] = nil
		end
	end
end

function SessionCleanup:Run(sessionId: string): ()
	local callbacks = self.Callbacks[sessionId]
	if callbacks == nil then
		return
	end
	self.Callbacks[sessionId] = nil
	for key, callback in pairs(callbacks) do
		local ok, err = pcall(callback)
		if not ok then
			warn(string.format("[SessionCleanup] %s failed: %s", tostring(key), tostring(err)))
		end
	end
end

return SessionCleanup
