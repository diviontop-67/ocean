--!nonstrict
--[[
WorldEventSnapshotProvider - server-only aggregator for persistent/ongoing
world events included in the canonical world snapshot (Part XII 31.3/31.5).

This module owns no gameplay state. Existing server services register
read-only source callbacks (monster encounter, ambient sea events, rare-wave
telegraphs, hazards). A source returns an array of event descriptors in the
WorldNetProtocol shape:

  {
    EventId, SessionId, Type, Seed, StartTime,
    Position?, Direction?, Intensity?, Duration?, Revision?
  }

Expired one-shot events must not be returned. `buildSnapshot` fails closed
(returns nil + reason) if any registered source throws, so the authority
withholds NetStateReady rather than publishing an incomplete world snapshot.
]]

local WorldNetProtocol = nil
do
	local ok, mod = pcall(function()
		if game ~= nil then
			local rs = game:GetService("ReplicatedStorage")
			local shared = rs:FindFirstChild("OceanShared")
			if shared ~= nil then
				local found = shared:FindFirstChild("WorldNetProtocol")
				if found ~= nil then
					return require(found)
				end
			end
		end
		return nil
	end)
	if ok and type(mod) == "table" then
		WorldNetProtocol = mod
	end
end
if WorldNetProtocol == nil then
	local ok, mod = pcall(require, "../shared/WorldNetProtocol")
	if ok then
		WorldNetProtocol = mod
	end
end

local WorldEventSnapshotProvider = {}

local sources: { [string]: (string) -> any } = {}

--- Register/replace a read-only event source. `sourceName` is diagnostic; the
--- callback receives the active canonical session id and returns an array.
function WorldEventSnapshotProvider.registerSource(sourceName: string, provider: any): boolean
	if type(sourceName) ~= "string" or sourceName == "" or type(provider) ~= "function" then
		return false
	end
	sources[sourceName] = provider
	return true
end

function WorldEventSnapshotProvider.unregisterSource(sourceName: string): boolean
	if type(sourceName) ~= "string" or sources[sourceName] == nil then
		return false
	end
	sources[sourceName] = nil
	return true
end

function WorldEventSnapshotProvider.clearSources(): ()
	table.clear(sources)
end

function WorldEventSnapshotProvider.getSourceNames(): { string }
	local names = {}
	for name in pairs(sources) do
		names[#names + 1] = name
	end
	table.sort(names)
	return names
end

local function normalizeEvent(raw: any, sessionId: string): any?
	if type(raw) ~= "table" then
		return nil
	end
	local event = {
		EventId = raw.EventId,
		SessionId = sessionId,
		Type = raw.Type,
		Seed = raw.Seed,
		StartTime = raw.StartTime,
		Position = raw.Position,
		Direction = raw.Direction,
		Intensity = raw.Intensity,
		Duration = raw.Duration,
		Revision = raw.Revision,
	}
	-- Drop keys that are absent so optional validation stays exact (nil is fine).
	for k, v in pairs(event) do
		if v == nil then
			event[k] = nil
		end
	end
	if WorldNetProtocol ~= nil then
		local ok, reason = WorldNetProtocol.validateWorldEvent(event, sessionId)
		if not ok then
			return nil, reason
		end
	end
	return event
end

--- Build the persistent WorldEvents array for `sessionId`. All current sources
--- are queried on demand. Returns (events, nil) on success, or (nil, reason)
--- on failure so the authority can fail closed.
function WorldEventSnapshotProvider.buildSnapshot(sessionId: any): (any?, string?)
	if type(sessionId) ~= "string" or #sessionId < 1 or #sessionId > 64 then
		return nil, "InvalidSessionId"
	end
	if WorldNetProtocol ~= nil and WorldNetProtocol.sanitizeSessionId(sessionId) == nil then
		return nil, "InvalidSessionId"
	end
	local out = {}
	local seen = {}
	for name, provider in pairs(sources) do
		local ok, result = pcall(provider, sessionId)
		if not ok then
			return nil, "SourceFailed:" .. tostring(name)
		end
		if type(result) ~= "table" then
			return nil, "SourceInvalid:" .. tostring(name)
		end
		for _, raw in ipairs(result) do
			local normalized, reason = normalizeEvent(raw, sessionId)
			if normalized == nil then
				return nil, "InvalidEvent:" .. tostring(name) .. ":" .. tostring(reason)
			end
			if seen[normalized.EventId] == nil then
				seen[normalized.EventId] = true
				out[#out + 1] = normalized
			end
		end
	end
	table.sort(out, function(a, b)
		local ta = tonumber(a.StartTime) or 0
		local tb = tonumber(b.StartTime) or 0
		if ta ~= tb then
			return ta < tb
		end
		return tostring(a.EventId) < tostring(b.EventId)
	end)
	return out, nil
end

--- Convenience adapter: build the monster-encounter descriptor array from an
--- existing MonsterEncounterService instance (no state mutation).
function WorldEventSnapshotProvider.monsterSource(service: any): (string) -> any
	return function(sessionId: string)
		if service == nil then
			return {}
		end
		local active = false
		if type(service.IsEncounterActive) == "function" then
			local ok, value = pcall(service.IsEncounterActive, service)
			active = ok and value == true
		end
		if not active then
			return {}
		end
		local state = nil
		if type(service._statePayload) == "function" then
			local ok, payload = pcall(service._statePayload, service)
			if ok then
				state = payload
			end
		end
		if type(state) ~= "table" then
			return {}
		end
		local eventId = state.EncounterId
		if eventId == nil or eventId == "" then
			eventId = "monster-" .. tostring(state.MonsterId or "encounter")
		end
		return {
			{
				EventId = eventId,
				Type = "MonsterEncounter",
				Seed = tonumber(state.Seed) or tonumber(state.EncounterSeed) or 1,
				StartTime = tonumber(state.EncounterStartTime) or tonumber(state.StartTime) or 0,
				Position = state.Origin,
				Intensity = 1,
				-- Ongoing until the service ends it; snapshot start time lets a
				-- late joiner reconstruct elapsed presentation phase.
			},
		}
	end
end

--- Convenience adapter: build ambient sea-event descriptors from the live
--- SeaEventDirector.ActiveEvents list (expired/recovered entries are excluded).
function WorldEventSnapshotProvider.seaEventsSource(director: any): (string) -> any
	return function(_sessionId: string)
		if director == nil or type(director.ActiveEvents) ~= "table" then
			return {}
		end
		local out = {}
		for _, entry in ipairs(director.ActiveEvents) do
			if type(entry) == "table" and entry.EventId ~= nil and entry.EventType ~= nil then
				local startTime = tonumber(entry.SpawnTime) or 0
				local expiresAt = tonumber(entry.ExpiresAt) or startTime
				out[#out + 1] = {
					EventId = entry.EventId,
					Type = "SeaEvent:" .. tostring(entry.EventType),
					Seed = tonumber(entry.Seed) or 1,
					StartTime = startTime,
					Position = entry.Position,
					Duration = math.max(0, expiresAt - startTime),
					Intensity = 1,
				}
			end
		end
		return out
	end
end

return WorldEventSnapshotProvider
