--!strict
--[[
VoyageLogbook - pure rules for the bounded voyage debrief history stored on a
player profile. Each entry is a compact summary (no item arrays, no model
data): session id, outcome, duration, POIs, objective results, fish
discoveries, monster outcome, cargo banked/lost, ship damage and crew roster,
plus a bounded list of notable events. The settlement remains the only
authority that decides rewards; this module never writes profiles.
]]

local Logbook = {}

Logbook.MaxEntries = 25
Logbook.MaxNotableEvents = 12
Logbook.MaxObjectives = 12
Logbook.MaxPOIs = 12
Logbook.MaxFish = 16
Logbook.MaxCrew = 8
Logbook.MaxSessionIdLength = 64
Logbook.MaxIdLength = 48
Logbook.MaxLabelLength = 96

Logbook.Outcomes = table.freeze({
	Returned = true,
	Lost = true,
	Aborted = true,
	InProgress = true,
})

Logbook.ObjectiveStates = table.freeze({
	Offered = true,
	Active = true,
	Completed = true,
	Expired = true,
	Failed = true,
})

local function isFiniteNumber(value: any): boolean
	return type(value) == "number" and value == value and value ~= math.huge and value ~= -math.huge
end

local function cleanString(value: any, maxLength: number): string?
	if type(value) ~= "string" then
		return nil
	end
	local trimmed = string.match(value, "^%s*(.-)%s*$") or value
	if #trimmed == 0 or #trimmed > maxLength then
		return nil
	end
	return trimmed
end

local function cleanInt(value: any, fallback: number, minValue: number, maxValue: number): number
	local n = tonumber(value)
	if not isFiniteNumber(n) then
		return fallback
	end
	n = math.floor(n)
	if n < minValue then
		return minValue
	end
	if n > maxValue then
		return maxValue
	end
	return n
end

local function uniqueStrings(raw: any, maxCount: number, maxLength: number): { string }
	local out = {}
	if type(raw) ~= "table" then
		return out
	end
	local seen = {}
	for _, value in ipairs(raw) do
		local clean = cleanString(value, maxLength)
		if clean ~= nil and not seen[clean] then
			seen[clean] = true
			table.insert(out, clean)
			if #out >= maxCount then
				break
			end
		end
	end
	return out
end

local function sanitizeObjectives(raw: any): { any }
	local out = {}
	if type(raw) ~= "table" then
		return out
	end
	local indexById = {}
	for _, item in ipairs(raw) do
		if type(item) == "table" then
			local id = cleanString(item.Id, Logbook.MaxIdLength)
			local state = if type(item.State) == "string" and Logbook.ObjectiveStates[item.State] then item.State else "Completed"
			if id ~= nil then
				local entry = { Id = id, State = state }
				if indexById[id] ~= nil then
					out[indexById[id]] = entry
				else
					indexById[id] = #out + 1
					table.insert(out, entry)
				end
			end
		end
	end
	if #out > Logbook.MaxObjectives then
		local trimmed = {}
		for i = #out - Logbook.MaxObjectives + 1, #out do
			table.insert(trimmed, out[i])
		end
		out = trimmed
	end
	return out
end

local function sanitizeEvents(raw: any): { any }
	local out = {}
	if type(raw) ~= "table" then
		return out
	end
	for _, item in ipairs(raw) do
		if type(item) == "table" then
			local eventType = cleanString(item.Type, 32)
			local detail = cleanString(item.Detail, Logbook.MaxLabelLength)
			if eventType ~= nil then
				table.insert(out, {
					Type = eventType,
					Detail = if detail ~= nil then detail else "",
					At = cleanInt(item.At, 0, 0, 9007199254740991),
				})
			end
		elseif type(item) == "string" then
			local detail = cleanString(item, Logbook.MaxLabelLength)
			if detail ~= nil then
				table.insert(out, { Type = "Note", Detail = detail, At = 0 })
			end
		end
	end
	if #out > Logbook.MaxNotableEvents then
		local trimmed = {}
		for i = #out - Logbook.MaxNotableEvents + 1, #out do
			table.insert(trimmed, out[i])
		end
		out = trimmed
	end
	return out
end

local function defaultEntry(sessionId: string): any
	return {
		SessionId = sessionId,
		VoyageSeed = 0,
		Outcome = "InProgress",
		DurationSeconds = 0,
		POIsVisited = {},
		Objectives = {},
		FishDiscovered = {},
		MonsterOutcome = "None",
		CargoBanked = 0,
		CargoLost = 0,
		ShipDamage = { HullLost = 0, Leaks = 0 },
		Crew = {},
		NotableEvents = {},
		CompletedAt = 0,
	}
end

function Logbook.SanitizeEntry(raw: any): any?
	if type(raw) ~= "table" then
		return nil
	end
	local sessionId = cleanString(raw.SessionId, Logbook.MaxSessionIdLength)
	if sessionId == nil then
		return nil
	end
	local outcome = if type(raw.Outcome) == "string" and Logbook.Outcomes[raw.Outcome] then raw.Outcome else "InProgress"
	local monsterOutcome = cleanString(raw.MonsterOutcome, 32) or "None"
	local damageRaw = if type(raw.ShipDamage) == "table" then raw.ShipDamage else {}
	local damage = {
		HullLost = cleanInt(damageRaw.HullLost, 0, 0, 100),
		Leaks = cleanInt(damageRaw.Leaks, 0, 0, 50),
	}
	return {
		SessionId = sessionId,
		VoyageSeed = cleanInt(raw.VoyageSeed, 0, -2147483648, 2147483647),
		Outcome = outcome,
		DurationSeconds = cleanInt(raw.DurationSeconds, 0, 0, 86400),
		POIsVisited = uniqueStrings(raw.POIsVisited, Logbook.MaxPOIs, Logbook.MaxIdLength),
		Objectives = sanitizeObjectives(raw.Objectives),
		FishDiscovered = uniqueStrings(raw.FishDiscovered, Logbook.MaxFish, Logbook.MaxIdLength),
		MonsterOutcome = monsterOutcome,
		CargoBanked = cleanInt(raw.CargoBanked, 0, 0, 1000000000),
		CargoLost = cleanInt(raw.CargoLost, 0, 0, 1000000000),
		ShipDamage = damage,
		Crew = uniqueStrings(raw.Crew, Logbook.MaxCrew, 32),
		NotableEvents = sanitizeEvents(raw.NotableEvents),
		CompletedAt = cleanInt(raw.CompletedAt, 0, 0, 9007199254740991),
	}
end

function Logbook.Reconcile(raw: any): { any }
	local out = {}
	if type(raw) ~= "table" then
		return out
	end
	local indexBySession = {}
	for _, item in ipairs(raw) do
		local clean = Logbook.SanitizeEntry(item)
		if clean ~= nil then
			local existingIndex = indexBySession[clean.SessionId]
			if existingIndex ~= nil then
				out[existingIndex] = clean
			else
				indexBySession[clean.SessionId] = #out + 1
				table.insert(out, clean)
			end
		end
	end
	if #out > Logbook.MaxEntries then
		local trimmed = {}
		for i = #out - Logbook.MaxEntries + 1, #out do
			table.insert(trimmed, out[i])
		end
		out = trimmed
	end
	return out
end

function Logbook.Find(logbook: any, sessionId: any): any?
	if type(logbook) ~= "table" or type(sessionId) ~= "string" or sessionId == "" then
		return nil
	end
	for _, entry in ipairs(logbook) do
		if type(entry) == "table" and entry.SessionId == sessionId then
			return entry
		end
	end
	return nil
end

function Logbook.Count(logbook: any): number
	if type(logbook) ~= "table" then
		return 0
	end
	local count = 0
	for _, entry in ipairs(logbook) do
		if type(entry) == "table" then
			count += 1
		end
	end
	return count
end

-- Upsert by SessionId: an existing session entry is replaced in place (so an
-- InProgress entry becomes the completed debrief), new sessions append at the
-- end and the oldest entries are trimmed to MaxEntries. Never mutates input.
function Logbook.Append(logbook: any, rawEntry: any): (any, boolean)
	local clean = Logbook.SanitizeEntry(rawEntry)
	if clean == nil then
		return Logbook.Reconcile(logbook), false
	end
	local out = Logbook.Reconcile(logbook)
	local replaced = false
	for index, entry in ipairs(out) do
		if entry.SessionId == clean.SessionId then
			out[index] = clean
			replaced = true
			break
		end
	end
	if not replaced then
		table.insert(out, clean)
		if #out > Logbook.MaxEntries then
			local trimmed = {}
			for i = #out - Logbook.MaxEntries + 1, #out do
				table.insert(trimmed, out[i])
			end
			out = trimmed
		end
	end
	return out, not replaced
end

-- Merge a partial summary into an existing session entry without dropping
-- notable events / objective results collected during the voyage.
function Logbook.Merge(logbook: any, rawEntry: any): (any, boolean)
	local clean = Logbook.SanitizeEntry(rawEntry)
	if clean == nil then
		return Logbook.Reconcile(logbook), false
	end
	local existing = Logbook.Find(Logbook.Reconcile(logbook), clean.SessionId)
	if existing ~= nil then
		if #clean.Objectives == 0 then
			clean.Objectives = sanitizeObjectives(existing.Objectives)
		end
		if #clean.POIsVisited == 0 then
			clean.POIsVisited = uniqueStrings(existing.POIsVisited, Logbook.MaxPOIs, Logbook.MaxIdLength)
		end
		if #clean.FishDiscovered == 0 then
			clean.FishDiscovered = uniqueStrings(existing.FishDiscovered, Logbook.MaxFish, Logbook.MaxIdLength)
		end
		if #clean.NotableEvents == 0 then
			clean.NotableEvents = sanitizeEvents(existing.NotableEvents)
		elseif #existing.NotableEvents > 0 then
			local merged = {}
			for _, event in ipairs(existing.NotableEvents) do
				table.insert(merged, event)
			end
			for _, event in ipairs(clean.NotableEvents) do
				table.insert(merged, event)
			end
			clean.NotableEvents = sanitizeEvents(merged)
		end
		if clean.Crew and #clean.Crew == 0 then
			clean.Crew = uniqueStrings(existing.Crew, Logbook.MaxCrew, 32)
		end
	end
	return Logbook.Append(logbook, clean)
end

function Logbook.RecordObjective(logbook: any, sessionId: any, objective: any): (any, boolean)
	local sid = cleanString(sessionId, Logbook.MaxSessionIdLength)
	if sid == nil or type(objective) ~= "table" then
		return Logbook.Reconcile(logbook), false
	end
	local cleanObjective = sanitizeObjectives({ objective })[1]
	if cleanObjective == nil then
		return Logbook.Reconcile(logbook), false
	end
	local out = Logbook.Reconcile(logbook)
	local entry = nil
	for _, candidate in ipairs(out) do
		if candidate.SessionId == sid then
			entry = candidate
			break
		end
	end
	if entry == nil then
		entry = defaultEntry(sid)
		entry.CompletedAt = cleanInt(objective.At, 0, 0, 9007199254740991)
		table.insert(out, entry)
		if #out > Logbook.MaxEntries then
			table.remove(out, 1)
		end
	end
	local existing = sanitizeObjectives(entry.Objectives)
	local found = false
	for _, item in ipairs(existing) do
		if item.Id == cleanObjective.Id then
			item.State = cleanObjective.State
			found = true
			break
		end
	end
	if not found then
		table.insert(existing, cleanObjective)
	end
	entry.Objectives = sanitizeObjectives(existing)
	return out, true
end

function Logbook.RecordNotableEvent(logbook: any, sessionId: any, event: any): (any, boolean)
	local sid = cleanString(sessionId, Logbook.MaxSessionIdLength)
	if sid == nil or type(event) ~= "table" then
		return Logbook.Reconcile(logbook), false
	end
	local cleanEvent = sanitizeEvents({ event })[1]
	if cleanEvent == nil then
		return Logbook.Reconcile(logbook), false
	end
	local out = Logbook.Reconcile(logbook)
	local entry = nil
	for _, candidate in ipairs(out) do
		if candidate.SessionId == sid then
			entry = candidate
			break
		end
	end
	if entry == nil then
		entry = defaultEntry(sid)
		entry.CompletedAt = cleanEvent.At
		table.insert(out, entry)
		if #out > Logbook.MaxEntries then
			table.remove(out, 1)
		end
	end
	local events = sanitizeEvents(entry.NotableEvents)
	table.insert(events, cleanEvent)
	entry.NotableEvents = sanitizeEvents(events)
	return out, true
end

-- Build a compact logbook entry from a settlement/debrief context. Only
-- allowlisted fields are copied; reward truth stays in the settlement.
function Logbook.BuildSummary(context: any): any?
	if type(context) ~= "table" then
		return nil
	end
	local damage = type(context.ShipDamage) == "table" and context.ShipDamage or {}
	return Logbook.SanitizeEntry({
		SessionId = context.SessionId,
		VoyageSeed = context.VoyageSeed or context.Seed or 0,
		Outcome = context.Outcome or "InProgress",
		DurationSeconds = context.DurationSeconds or context.ElapsedSeconds or 0,
		POIsVisited = context.POIsVisited or context.Places or {},
		Objectives = context.Objectives or context.ObjectiveResults or {},
		FishDiscovered = context.FishDiscovered or context.Fish or {},
		MonsterOutcome = context.MonsterOutcome or "None",
		CargoBanked = context.CargoBanked or context.MarksBanked or 0,
		CargoLost = context.CargoLost or context.MarksLost or 0,
		ShipDamage = { HullLost = damage.HullLost or damage.Hull or 0, Leaks = damage.Leaks or 0 },
		Crew = context.Crew or context.CrewRoster or {},
		NotableEvents = context.NotableEvents or {},
		CompletedAt = context.CompletedAt or context.At or 0,
	})
end

return table.freeze(Logbook)
