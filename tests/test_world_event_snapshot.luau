-- Pure Lune tests for WorldEventSnapshotProvider (Part XII late-join events).
-- Run: lune run tests/test_world_event_snapshot.luau

local roblox = require("@lune/roblox")
Vector3 = roblox.Vector3
Vector2 = roblox.Vector2
Color3 = roblox.Color3
CFrame = roblox.CFrame

local Provider = require("../src/gameplay_server/WorldEventSnapshotProvider")

local passed, failed = 0, 0
local function check(cond, msg)
	if cond then
		passed += 1
	else
		failed += 1
		print("FAIL: " .. msg)
	end
end

local function eventIds(events)
	local ids = {}
	for _, event in ipairs(events) do
		ids[#ids + 1] = tostring(event.EventId)
	end
	return table.concat(ids, ",")
end

local function reset()
	Provider.clearSources()
end

-- 1. Empty snapshot + session validation ---------------------------------------
reset()
check(#Provider.getSourceNames() == 0, "empty: no sources registered")
local events, reason = Provider.buildSnapshot("session-empty")
check(type(events) == "table" and #events == 0 and reason == nil, "empty: returns empty table and nil reason")
events, reason = Provider.buildSnapshot(nil)
check(events == nil and reason == "InvalidSessionId", "empty: nil session rejected")
events, reason = Provider.buildSnapshot("")
check(events == nil and reason == "InvalidSessionId", "empty: empty session rejected")
events, reason = Provider.buildSnapshot(string.rep("x", 65))
check(events == nil and reason == "InvalidSessionId", "empty: overlong session rejected")

-- 2. Valid monster source --------------------------------------------------------
reset()
local monsterState = {
	EncounterId = "enc-1",
	MonsterId = "Kraken",
	Seed = 123,
	EncounterStartTime = 1000,
	Origin = Vector3.new(1, 2, 3),
}
local monsterService = {
	IsEncounterActive = function()
		return true
	end,
	_statePayload = function()
		return monsterState
	end,
}
check(Provider.registerSource("Monsters", Provider.monsterSource(monsterService)) == true, "monster: source registers")
local names = Provider.getSourceNames()
check(#names == 1 and names[1] == "Monsters", "monster: source listed in names")
events, reason = Provider.buildSnapshot("session-a")
check(type(events) == "table" and #events == 1 and reason == nil, "monster: one ongoing event")
local m = events and events[1]
check(m ~= nil and m.EventId == "enc-1", "monster: EventId preserved")
check(m ~= nil and m.SessionId == "session-a", "monster: SessionId populated from active session")
check(m ~= nil and m.Type == "MonsterEncounter", "monster: Type is MonsterEncounter")
check(m ~= nil and m.Seed == 123, "monster: Seed preserved")
check(m ~= nil and m.StartTime == 1000, "monster: StartTime uses encounter start time")
check(m ~= nil and m.Position == Vector3.new(1, 2, 3), "monster: Position preserved")
check(m ~= nil and m.Intensity == 1 and m.Duration == nil, "monster: ongoing event has Intensity and no Duration")

reset()
Provider.registerSource("Monsters", Provider.monsterSource({
	IsEncounterActive = function()
		return true
	end,
	_statePayload = function()
		return {
			MonsterId = "AbyssalSerpent",
			Seed = 7,
			StartTime = 55,
			Origin = Vector3.new(0, 0, 0),
		}
	end,
}))
events, reason = Provider.buildSnapshot("session-a")
check(events ~= nil and #events == 1 and events[1].EventId == "monster-AbyssalSerpent", "monster: fallback EventId from MonsterId")
check(events ~= nil and events[1].StartTime == 55, "monster: StartTime falls back to state.StartTime")

reset()
Provider.registerSource("Monsters", Provider.monsterSource({
	IsEncounterActive = function()
		return false
	end,
	_statePayload = function()
		return monsterState
	end,
}))
events, reason = Provider.buildSnapshot("session-a")
check(events ~= nil and #events == 0 and reason == nil, "monster: inactive encounter contributes nothing")

reset()
Provider.registerSource("Monsters", Provider.monsterSource({
	IsEncounterActive = function()
		error("probe failed")
	end,
	_statePayload = function()
		return monsterState
	end,
}))
events, reason = Provider.buildSnapshot("session-a")
check(events ~= nil and #events == 0 and reason == nil, "monster: throwing IsEncounterActive treated as inactive")

reset()
Provider.registerSource("Monsters", Provider.monsterSource({
	IsEncounterActive = function()
		return true
	end,
	_statePayload = function()
		return "not-a-table"
	end,
}))
events, reason = Provider.buildSnapshot("session-a")
check(events ~= nil and #events == 0 and reason == nil, "monster: non-table state payload contributes nothing")

reset()
Provider.registerSource("Monsters", Provider.monsterSource(nil))
events, reason = Provider.buildSnapshot("session-a")
check(events ~= nil and #events == 0 and reason == nil, "monster: nil service contributes nothing")

-- 3. Valid sea-event source ------------------------------------------------------
reset()
local director = {
	ActiveEvents = {
		{
			EventId = "Event_1",
			EventType = "FloatingCargo",
			Seed = 11,
			SpawnTime = 500,
			ExpiresAt = 650,
			Position = Vector3.new(10, 1, 20),
		},
		{
			EventId = "Event_2",
			EventType = "FishShoal",
			Seed = 22,
			SpawnTime = 400,
			ExpiresAt = 520,
			Position = Vector3.new(-5, 1, 8),
		},
		{ EventId = "malformed-no-type" },
	},
}
check(Provider.registerSource("SeaEvents", Provider.seaEventsSource(director)) == true, "sea: source registers")
events, reason = Provider.buildSnapshot("session-a")
check(type(events) == "table" and #events == 2 and reason == nil, "sea: two live events, malformed entry skipped")
check(eventIds(events or {}) == "Event_2,Event_1", "sea: events sorted by StartTime")
local seaFirst = events and events[1]
local seaSecond = events and events[2]
check(seaFirst ~= nil and seaFirst.EventId == "Event_2" and seaFirst.Type == "SeaEvent:FishShoal", "sea: fish shoal type")
check(seaFirst ~= nil and seaFirst.Seed == 22 and seaFirst.StartTime == 400, "sea: fish shoal identity fields")
check(seaFirst ~= nil and seaFirst.Duration == 120 and seaFirst.Intensity == 1, "sea: fish shoal duration from expiry")
check(seaFirst ~= nil and seaFirst.SessionId == "session-a" and seaFirst.Position == Vector3.new(-5, 1, 8), "sea: session and position populated")
check(seaSecond ~= nil and seaSecond.EventId == "Event_1" and seaSecond.Type == "SeaEvent:FloatingCargo", "sea: floating cargo type")
check(seaSecond ~= nil and seaSecond.Duration == 150 and seaSecond.Seed == 11, "sea: floating cargo duration and seed")

director.ActiveEvents = {}
events, reason = Provider.buildSnapshot("session-a")
check(events ~= nil and #events == 0 and reason == nil, "sea: no live events returns empty array")
director.ActiveEvents = {}
events, reason = Provider.buildSnapshot("session-a")
check(events ~= nil and #events == 0, "sea: repeat build remains empty")
director.ActiveEvents = "broken"
events, reason = Provider.buildSnapshot("session-a")
check(events ~= nil and #events == 0 and reason == nil, "sea: non-table ActiveEvents contributes nothing")
reset()
Provider.registerSource("SeaEvents", Provider.seaEventsSource(nil))
events, reason = Provider.buildSnapshot("session-a")
check(events ~= nil and #events == 0 and reason == nil, "sea: nil director contributes nothing")

reset()
Provider.registerSource("SeaEvents", Provider.seaEventsSource({
	ActiveEvents = {
		{ EventId = "only-malformed" },
	},
}))
events, reason = Provider.buildSnapshot("session-a")
check(events ~= nil and #events == 0 and reason == nil, "sea: all malformed entries skipped")

-- 4. Source failure fail-closed + invalid event rejection ------------------------
reset()
Provider.registerSource("Exploding", function()
	error("source blew up")
end)
events, reason = Provider.buildSnapshot("session-a")
check(events == nil and reason == "SourceFailed:Exploding", "fail-closed: throwing source rejects snapshot")

reset()
Provider.registerSource("NotTable", function()
	return "oops"
end)
events, reason = Provider.buildSnapshot("session-a")
check(events == nil and reason == "SourceInvalid:NotTable", "fail-closed: non-table source result rejected")

reset()
Provider.registerSource("NilSource", function()
	return nil
end)
events, reason = Provider.buildSnapshot("session-a")
check(events == nil and reason == "SourceInvalid:NilSource", "fail-closed: nil source result rejected")

local function expectInvalid(sourceName, descriptor, expectedReason, label)
	reset()
	Provider.registerSource(sourceName, function()
		return { descriptor }
	end)
	local result, why = Provider.buildSnapshot("session-a")
	check(result == nil and why == "InvalidEvent:" .. sourceName .. ":" .. expectedReason, label)
end

expectInvalid("BadId", { EventId = "", Type = "X", Seed = 1, StartTime = 0 }, "InvalidEventId", "invalid: empty EventId rejected")
expectInvalid("BadType", { EventId = "e1", Seed = 1, StartTime = 0 }, "InvalidEventType", "invalid: missing Type rejected")
expectInvalid("BadSeed", { EventId = "e1", Type = "X", Seed = 0 / 0, StartTime = 0 }, "InvalidEventSeed", "invalid: NaN Seed rejected")
expectInvalid("BadStart", { EventId = "e1", Type = "X", Seed = 1, StartTime = "soon" }, "InvalidEventStartTime", "invalid: string StartTime rejected")
expectInvalid("BadPos", { EventId = "e1", Type = "X", Seed = 1, StartTime = 0, Position = "here" }, "InvalidEventPosition", "invalid: non-vector Position rejected")
expectInvalid("BadDir", { EventId = "e1", Type = "X", Seed = 1, StartTime = 0, Direction = 5 }, "InvalidEventDirection", "invalid: non-vector Direction rejected")
expectInvalid("BadInt", { EventId = "e1", Type = "X", Seed = 1, StartTime = 0, Intensity = 3 }, "InvalidEventIntensity", "invalid: out-of-range Intensity rejected")
expectInvalid("BadDur", { EventId = "e1", Type = "X", Seed = 1, StartTime = 0, Duration = -1 }, "InvalidEventDuration", "invalid: negative Duration rejected")
expectInvalid("BadRev", { EventId = "e1", Type = "X", Seed = 1, StartTime = 0, Revision = -2 }, "InvalidEventRevision", "invalid: negative Revision rejected")

reset()
Provider.registerSource("Good", function()
	return { { EventId = "good-1", Type = "SeaEvent:DistressLight", Seed = 3, StartTime = 10 } }
end)
Provider.registerSource("Bad", function()
	return { { EventId = "bad-1", Type = "SeaEvent:FishShoal", Seed = 0 / 0, StartTime = 10 } }
end)
events, reason = Provider.buildSnapshot("session-a")
check(events == nil and reason == "InvalidEvent:Bad:InvalidEventSeed", "fail-closed: one invalid source rejects whole snapshot")
Provider.unregisterSource("Bad")
events, reason = Provider.buildSnapshot("session-a")
check(events ~= nil and #events == 1 and events[1].EventId == "good-1" and reason == nil, "fail-closed: recovers after invalid source unregisters")

-- 5. Duplicate EventId dedupe ---------------------------------------------------
reset()
Provider.registerSource("Dupes", function()
	return {
		{ EventId = "dup-1", Type = "SeaEvent:FloatingCargo", Seed = 1, StartTime = 300, Position = Vector3.new(1, 0, 0) },
		{ EventId = "dup-1", Type = "SeaEvent:FishShoal", Seed = 2, StartTime = 100, Position = Vector3.new(2, 0, 0) },
		{ EventId = "dup-2", Type = "SeaEvent:DistressLight", Seed = 3, StartTime = 200, Position = Vector3.new(3, 0, 0) },
	}
end)
events, reason = Provider.buildSnapshot("session-a")
check(events ~= nil and #events == 2 and reason == nil, "dedupe: duplicate EventId collapsed")
local firstByTime = events and events[1]
local secondByTime = events and events[2]
check(firstByTime ~= nil and firstByTime.EventId == "dup-2" and firstByTime.StartTime == 200, "dedupe: unique event retained and sorted")
check(secondByTime ~= nil and secondByTime.EventId == "dup-1" and secondByTime.Seed == 1 and secondByTime.StartTime == 300, "dedupe: first occurrence of duplicate wins")

reset()
Provider.registerSource("SourceA", function()
	return { { EventId = "shared", Type = "MonsterEncounter", Seed = 1, StartTime = 100 } }
end)
Provider.registerSource("SourceB", function()
	return { { EventId = "shared", Type = "SeaEvent:FishShoal", Seed = 2, StartTime = 50 } }
end)
events, reason = Provider.buildSnapshot("session-a")
check(events ~= nil and #events == 1 and events[1].EventId == "shared" and reason == nil, "dedupe: duplicate across sources collapsed")

reset()
Provider.registerSource("Multi", function()
	return {
		{ EventId = "m-1", Type = "SeaEvent:FishShoal", Seed = 1, StartTime = 1 },
		{ EventId = "m-2", Type = "SeaEvent:FishShoal", Seed = 2, StartTime = 2 },
		{ EventId = "m-3", Type = "SeaEvent:FishShoal", Seed = 3, StartTime = 3 },
	}
end)
events, reason = Provider.buildSnapshot("session-a")
check(events ~= nil and #events == 3 and reason == nil, "dedupe: all distinct EventIds retained")

-- 6. Deterministic sort ----------------------------------------------------------
reset()
Provider.registerSource("Unsorted", function()
	return {
		{ EventId = "b", Type = "SeaEvent:FishShoal", Seed = 1, StartTime = 100 },
		{ EventId = "d", Type = "SeaEvent:FishShoal", Seed = 2, StartTime = 200 },
		{ EventId = "a", Type = "SeaEvent:FishShoal", Seed = 3, StartTime = 100 },
		{ EventId = "c", Type = "SeaEvent:FishShoal", Seed = 4, StartTime = 50 },
	}
end)
events, reason = Provider.buildSnapshot("session-a")
check(events ~= nil and #events == 4 and reason == nil, "sort: all events returned")
check(events ~= nil and eventIds(events) == "c,a,b,d", "sort: deterministic StartTime then EventId order")
local firstOrder = eventIds(events or {})
local repeatEvents, repeatReason = Provider.buildSnapshot("session-a")
check(repeatEvents ~= nil and repeatReason == nil and eventIds(repeatEvents) == firstOrder, "sort: repeated build yields identical order")

reset()
Provider.registerSource("Monsters", Provider.monsterSource({
	IsEncounterActive = function()
		return true
	end,
	_statePayload = function()
		return { EncounterId = "enc-z", MonsterId = "Kraken", Seed = 5, EncounterStartTime = 200, Origin = Vector3.new(0, 0, 0) }
	end,
}))
Provider.registerSource("SeaEvents", Provider.seaEventsSource({
	ActiveEvents = {
		{
			EventId = "Event_z",
			EventType = "DistressLight",
			Seed = 6,
			SpawnTime = 100,
			ExpiresAt = 250,
			Position = Vector3.new(4, 0, 4),
		},
	},
}))
events, reason = Provider.buildSnapshot("session-a")
check(events ~= nil and reason == nil and eventIds(events) == "Event_z,enc-z", "sort: combined sources sorted by StartTime")
local combinedFirst = eventIds(events or {})
local secondBuild, secondReason = Provider.buildSnapshot("session-a")
check(secondBuild ~= nil and secondReason == nil and eventIds(secondBuild) == combinedFirst, "sort: combined sources deterministic across builds")
check(Provider.unregisterSource("Monsters") == true and Provider.unregisterSource("SeaEvents") == true, "cleanup: unregister sources")
check(Provider.unregisterSource("Monsters") == false, "cleanup: unregister missing source returns false")

print(string.format("test_world_event_snapshot: %d passed, %d failed", passed, failed))
if failed > 0 then
	error(string.format("%d world event snapshot checks failed", failed))
end
