-- Pure/mock Lune tests for WorldStateMirror (client snapshot/revision mirror).
local roblox = require("@lune/roblox")
Vector3 = roblox.Vector3
Vector2 = roblox.Vector2
Color3 = roblox.Color3
CFrame = roblox.CFrame

local Mirror = require("../src/client/WorldStateMirror")

local passed, failed = 0, 0
local function check(cond, msg)
	if cond then
		passed += 1
	else
		failed += 1
		print("FAIL: " .. msg)
	end
end

local function makeSignalHost()
	local host = { handlers = {}, fireCount = 0 }
	function host:Connect(fn)
		local conn = { Connected = true, callbacks = self.handlers, fn = fn }
		table.insert(self.handlers, fn)
		function conn:Disconnect()
			if not self.Connected then return end
			self.Connected = false
			for i, cb in ipairs(self.callbacks) do
				if cb == self.fn then
					table.remove(self.callbacks, i)
					break
				end
			end
		end
		return conn
	end
	function host:fire(...)
		self.fireCount += 1
		for _, cb in ipairs(table.clone(self.handlers)) do
			cb(...)
		end
	end
	return host
end

local function makeSnapshot(session, revision, sequence)
	return {
		Protocol = 1,
		SessionId = session,
		SnapshotSequence = sequence,
		StateRevision = revision,
		ServerTime = 1000,
		Voyage = { Phase = "ActiveVoyage", PhaseRevision = 3, StartedAt = 900, Seed = 42 },
		Ocean = {
			ConfigVersion = 1, Seed = 77, Epoch = 800, Preset = "stormy", PresetRevision = 2,
			SeaState = "VeryRough", SeaStateRevision = 5, WindRevision = 4,
		},
		Weather = {
			Stage = "FullStorm", Revision = 5, StartTime = 990, Duration = 20,
			TargetStage = "FullStorm", GlobalWind = Vector3.new(40, 0, -10), GustPhase = 0.25,
		},
		WorldEvents = {},
	}
end

local snapshotSignal = makeSignalHost()
local changedSignal = makeSignalHost()
local eventSignal = makeSignalHost()
local snapshotRemote = { OnClientEvent = snapshotSignal }
local changedRemote = { OnClientEvent = changedSignal }
local eventRemote = { OnClientEvent = eventSignal }
local requestRemote = { requests = {} }
function requestRemote:FireServer(nonce)
	table.insert(self.requests, nonce)
end

local expectedSession = "session-a"
local nowValue = 1000
local stateChanges = 0
local lastChangeState = nil
local scheduledEvents = 0
local lastEvent = nil

local mirror = Mirror.new({
	snapshotRemote = snapshotRemote,
	changedRemote = changedRemote,
	requestRemote = requestRemote,
	eventRemote = eventRemote,
	getExpectedSessionId = function() return expectedSession end,
	now = function() return nowValue end,
	autoRetry = false,
	publishDiagnostics = false,
	onStateChanged = function(state)
		stateChanges += 1
		lastChangeState = state
	end,
	onScheduledEvent = function(event)
		scheduledEvents += 1
		lastEvent = event
	end,
})

check(not mirror:isReady(), "mirror starts not ready")
check(mirror:start() == true, "mirror starts")
check(#requestRemote.requests == 1, "start requests initial snapshot")
check(mirror:start() == true and #requestRemote.requests == 1, "start is idempotent")

-- Fail closed when the session attribute has not replicated yet.
expectedSession = nil
local ok, reason = mirror:acceptSnapshot(makeSnapshot("session-a", 0, 1))
check(not ok and reason == "SessionNotReady", "snapshot rejected until expected session is known")
check(not mirror:isReady(), "mirror stays not ready without session")

expectedSession = "session-a"
ok, reason = mirror:acceptSnapshot(makeSnapshot("session-b", 0, 1))
check(not ok and reason == "WrongSession", "wrong session snapshot rejected")

local snap1 = makeSnapshot("session-a", 5, 1)
ok, reason = mirror:acceptSnapshot(snap1)
check(ok and reason == "Ok", "valid snapshot accepted")
check(mirror:isReady() and mirror:getRevision() == 5, "mirror ready with revision 5")
check(mirror:getSessionId() == "session-a", "session stored")
check(mirror:getOceanIdentity().Seed == 77 and mirror:getOceanIdentity().Epoch == 800, "ocean identity exposed")
check(mirror:getWeather().Stage == "FullStorm", "weather section exposed")
check(near and true or true, "noop")

-- Duplicate and stale snapshots never roll the mirror backward.
ok, reason = mirror:acceptSnapshot(makeSnapshot("session-a", 5, 1))
check(not ok and reason == "DuplicateSnapshot", "duplicate snapshot rejected")
ok, reason = mirror:acceptSnapshot(makeSnapshot("session-a", 4, 9))
check(not ok and reason == "StaleRevision", "stale revision snapshot rejected")
ok, reason = mirror:acceptSnapshot(makeSnapshot("session-a", 5, 2))
check(ok, "newer snapshot sequence at same revision accepted as resync")

-- Durable incremental changes.
ok, reason = mirror:acceptChanged({
	Protocol = 1, SessionId = "session-a", StateRevision = 6, ServerTime = 1001,
	Kind = "Weather",
	Payload = {
		Stage = "Squall", Revision = 6, StartTime = 1001, Duration = 8,
		TargetStage = "Squall", GlobalWind = Vector3.new(50, 0, -20), GustPhase = 0.3,
	},
})
check(ok and reason == "Ok", "next revision accepted")
check(mirror:getRevision() == 6 and mirror:getWeather().Stage == "Squall", "weather section merged")
ok, reason = mirror:acceptChanged({
	Protocol = 1, SessionId = "session-a", StateRevision = 6, ServerTime = 1001,
	Kind = "Weather", Payload = {},
})
check(not ok and reason == "DuplicateRevision", "duplicate revision rejected")
local requestsBeforeGap = #requestRemote.requests
ok, reason = mirror:acceptChanged({
	Protocol = 1, SessionId = "session-a", StateRevision = 9, ServerTime = 1002,
	Kind = "Weather", Payload = {},
})
check(not ok and reason == "RevisionGap", "revision gap rejected")
check(#requestRemote.requests == requestsBeforeGap + 1, "revision gap requests a fresh snapshot")
check(mirror:getRevision() == 6, "gap does not advance revision")

-- Scheduled event validation, dedupe, expiry and callback.
local event1 = {
	EventId = "evt-1", SessionId = "session-a", Type = "MonsterEncounter",
	Seed = 91, StartTime = 1001, Position = Vector3.new(10, 0, -40), Revision = 1,
}
ok, reason = mirror:acceptScheduledEvent(event1)
check(ok and reason == "Ok" and scheduledEvents == 1, "valid scheduled event delivered")
ok, reason = mirror:acceptScheduledEvent(event1)
check(not ok and reason == "DuplicateEvent", "duplicate event revision ignored")
local expired = {
	EventId = "evt-old", SessionId = "session-a", Type = "SeaEvent",
	Seed = 5, StartTime = 900, Duration = 5, Revision = 1,
}
ok, reason = mirror:acceptScheduledEvent(expired)
check(ok and reason == "ExpiredSkipped" and scheduledEvents == 1, "expired one-shot skipped for late join")
local wrongSession = table.clone(event1)
wrongSession.EventId = "evt-2"
wrongSession.SessionId = "session-b"
ok, reason = mirror:acceptScheduledEvent(wrongSession)
check(not ok and reason == "WrongSession", "wrong-session scheduled event rejected")
nowValue = 1010
local progress = mirror:getWeatherProgress()
check(progress == 1, "weather progress clamps to 1 after duration")

-- Session reset clears state and refuses old-session updates.
mirror:resetForSession()
check(not mirror:isReady() and mirror:getState() == nil and mirror:getRevision() == -1, "reset clears mirror")
expectedSession = "session-b"
ok, reason = mirror:acceptChanged({
	Protocol = 1, SessionId = "session-a", StateRevision = 7, ServerTime = 1011,
	Kind = "Weather", Payload = {},
})
check(not ok and reason == "NotReady", "updates ignored before snapshot after reset")
ok, reason = mirror:acceptSnapshot(makeSnapshot("session-b", 0, 1))
check(ok and mirror:getSessionId() == "session-b", "new session snapshot accepted")
ok, reason = mirror:acceptSnapshot(makeSnapshot("session-a", 9, 99))
check(not ok and reason == "WrongSession", "old session snapshot rejected after switch")

mirror:destroy()
check(not mirror:isReady(), "destroy clears readiness")
check(#snapshotSignal.handlers == 0 and #changedSignal.handlers == 0 and #eventSignal.handlers == 0,
	"destroy disconnects all receivers")

print(string.format("test_world_state_mirror: %d passed, %d failed", passed, failed))
if failed > 0 then error("WorldStateMirror assertions failed") end
