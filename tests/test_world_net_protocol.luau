-- Pure Lune tests for WorldNetProtocol (Part XII snapshot/sequence contract).
-- Run: lune run tests/test_world_net_protocol.luau

local roblox = require("@lune/roblox")
Vector3 = roblox.Vector3
Vector2 = roblox.Vector2
Color3 = roblox.Color3
CFrame = roblox.CFrame

local Protocol = require("../src/shared/WorldNetProtocol")

local passed, failed = 0, 0
local function check(cond, msg)
	if cond then
		passed += 1
	else
		failed += 1
		print("FAIL: " .. msg)
	end
end

-- Sequence ordering / wrap ----------------------------------------------------
check(Protocol.isNewerSequence(2, 1), "2 newer than 1")
check(not Protocol.isNewerSequence(1, 2), "1 not newer than 2")
check(not Protocol.isNewerSequence(1, 1), "equal not newer")
check(Protocol.isNewerSequence(0, 4294967295), "wrap 0 newer than max")
check(Protocol.isNewerSequence(5, 4294967294), "wrap small delta newer")
check(not Protocol.isNewerSequence(2147483648, 0), "half-range ambiguity rejected")
check(Protocol.isNewerSequence(2147483647, 0), "half-range minus one accepted")
for _, bad in ipairs({ 0 / 0, math.huge, -math.huge, -1, 1.5, "3", nil }) do
	check(not Protocol.isUInt32(bad), "invalid uint32 rejected: " .. tostring(bad))
	check(not Protocol.isNewerSequence(bad, 1), "invalid sequence rejected: " .. tostring(bad))
end

-- Session / revision / nonce ------------------------------------------------
check(Protocol.sanitizeSessionId("voyage-123") == "voyage-123", "valid session accepted")
check(Protocol.sanitizeSessionId("") == nil, "empty session rejected")
check(Protocol.sanitizeSessionId(string.rep("a", 65)) == nil, "overlong session rejected")
check(Protocol.sanitizeRevision(0) == 0 and Protocol.sanitizeRevision(4294967295) == 4294967295,
	"uint32 revisions accepted")
check(Protocol.sanitizeRevision(-1) == nil, "negative revision rejected")
check(Protocol.sanitizeNonce(0) == 0 and Protocol.sanitizeNonce(2147483647) == 2147483647,
	"nonce bounds")
check(Protocol.sanitizeNonce(2147483648) == nil, "nonce max rejected")

-- Snapshot fixtures -----------------------------------------------------------
local function makeSnapshot(overrides)
	local snap = {
		Protocol = 1,
		SessionId = "session-a",
		SnapshotSequence = 1,
		StateRevision = 0,
		ServerTime = 1234567890.5,
		Voyage = { Phase = "ActiveVoyage", PhaseRevision = 3, StartedAt = 1234567800, Seed = 194205 },
		Ocean = {
			ConfigVersion = 1, Seed = 74021, Epoch = 1234567800, Preset = "stormy",
			PresetRevision = 1, SeaState = "VeryRough", SeaStateRevision = 7, WindRevision = 2,
		},
		Weather = {
			Stage = "FullStorm", Revision = 7, StartTime = 1234567800, Duration = 12,
			TargetStage = "Squall", GlobalWind = Vector3.new(51, 0, -23), GustPhase = 0.37,
		},
		WorldEvents = {},
	}
	if overrides ~= nil then
		for k, v in pairs(overrides) do
			snap[k] = v
		end
	end
	return snap
end

local ok, reason = Protocol.validateSnapshot(makeSnapshot(), "session-a")
check(ok and reason == "Ok", "valid snapshot accepted")
ok, reason = Protocol.validateSnapshot(makeSnapshot(), "session-b")
check(not ok and reason == "WrongSession", "snapshot wrong session rejected")
ok, reason = Protocol.validateSnapshot(makeSnapshot({ Protocol = 2 }))
check(not ok and reason == "ProtocolMismatch", "protocol mismatch rejected")
ok, reason = Protocol.validateSnapshot(makeSnapshot({ SessionId = "" }))
check(not ok and reason == "InvalidSessionId", "empty session snapshot rejected")
ok, reason = Protocol.validateSnapshot(makeSnapshot({ SnapshotSequence = -1 }))
check(not ok and reason == "InvalidSnapshotSequence", "negative snapshot sequence rejected")
ok, reason = Protocol.validateSnapshot(makeSnapshot({ ServerTime = 0 / 0 }))
check(not ok and reason == "InvalidServerTime", "NaN server time rejected")
for _, field in ipairs({ "Voyage", "Ocean", "Weather", "WorldEvents" }) do
	local bad = makeSnapshot()
	bad[field] = nil
	ok, reason = Protocol.validateSnapshot(bad)
	check(not ok, "missing section rejected: " .. field)
end
local snap = makeSnapshot()
snap.Weather.GlobalWind = { X = 1, Y = 0, Z = 0 }
ok, reason = Protocol.validateSnapshot(snap)
check(not ok and reason == "InvalidWeatherWind", "non-Vector3 wind rejected")
snap = makeSnapshot()
snap.Voyage.Seed = math.huge
ok, reason = Protocol.validateSnapshot(snap)
check(not ok and reason == "InvalidVoyageSeed", "infinite voyage seed rejected")
snap = makeSnapshot()
snap.Ocean.Epoch = 0 / 0
ok, reason = Protocol.validateSnapshot(snap)
check(not ok and reason == "InvalidOceanEpoch", "NaN ocean epoch rejected")

-- World event validation ------------------------------------------------------
local event = {
	EventId = 1042, SessionId = "session-a", Seed = 239014, Type = "RogueWaveTelegraph",
	StartTime = 1234567890, Position = Vector3.new(120, 0, -340),
	Direction = Vector3.new(-0.8, 0, 0.6), Intensity = 0.82, Duration = 11, Revision = 29,
}
ok, reason = Protocol.validateWorldEvent(event, "session-a")
check(ok, "valid world event accepted")
ok, reason = Protocol.validateWorldEvent(event, "session-b")
check(not ok and reason == "WrongSession", "world event wrong session rejected")
local badEvent = table.clone(event)
badEvent.Seed = 0 / 0
ok, reason = Protocol.validateWorldEvent(badEvent, "session-a")
check(not ok and reason == "InvalidEventSeed", "NaN event seed rejected")
badEvent = table.clone(event)
badEvent.SessionId = nil
ok, reason = Protocol.validateWorldEvent(badEvent, "session-a")
check(not ok and reason == "MissingEventSessionId", "event missing session rejected")
snap = makeSnapshot()
snap.WorldEvents = { event }
ok, reason = Protocol.validateSnapshot(snap, "session-a")
check(ok, "snapshot with valid world event accepted")

-- Changed packet validation / revision classification ------------------------
local change = {
	Protocol = 1, SessionId = "session-a", StateRevision = 1,
	ServerTime = 1234567891, Kind = "Weather", Payload = { Stage = "Squall" },
}
ok, reason = Protocol.validateChanged(change, "session-a")
check(ok, "valid changed packet accepted")
ok, reason = Protocol.validateChanged(change, "session-b")
check(not ok and reason == "WrongSession", "changed wrong session rejected")
check(Protocol.classifyRevision(1, 0) == "accept", "next revision accepted")
check(Protocol.classifyRevision(0, 0) == "duplicate", "equal revision duplicate")
check(Protocol.classifyRevision(1, 2) == "duplicate", "older revision duplicate")
check(Protocol.classifyRevision(4, 0) == "gap", "skipped revision gap")
check(Protocol.classifyRevision(-1, 0) == "reject", "invalid revision rejected")

-- Mirror applySnapshot / applyChanged ---------------------------------------
local mirror = { Ready = false, SessionId = nil, Revision = -1, State = nil }
ok, reason = Protocol.applySnapshot(mirror, makeSnapshot(), "session-a")
check(ok and mirror.Ready and mirror.SessionId == "session-a" and mirror.Revision == 0,
	"applySnapshot initializes mirror")
ok, reason = Protocol.applyChanged(mirror, change)
check(ok and mirror.Revision == 1 and mirror.State.Weather.Stage == "Squall",
	"applyChanged accepts exact next revision")
ok, reason = Protocol.applyChanged(mirror, change)
check(not ok and reason == "DuplicateRevision", "duplicate change ignored")
local gap = table.clone(change)
gap.StateRevision = 3
ok, reason = Protocol.applyChanged(mirror, gap)
check(not ok and reason == "RevisionGap", "revision gap rejected")
local older = table.clone(change)
older.StateRevision = 0
ok, reason = Protocol.applyChanged(mirror, older)
check(not ok and reason == "DuplicateRevision", "older change ignored")
local nextRev = table.clone(change)
nextRev.StateRevision = 2
nextRev.Kind = "Ocean"
nextRev.Payload = { Preset = "calm" }
ok, reason = Protocol.applyChanged(mirror, nextRev)
check(ok and mirror.Revision == 2 and mirror.State.Ocean.Preset == "calm",
	"mirror preserves durable sections")

local staleMirror = { Ready = true, SessionId = "session-a", Revision = 5, SnapshotSequence = 10, State = makeSnapshot() }
ok, reason = Protocol.applySnapshot(staleMirror, makeSnapshot({ SnapshotSequence = 12, StateRevision = 4 }), "session-a")
check(not ok and reason == "StaleRevision", "delayed older snapshot rejected")
local dupMirror = { Ready = true, SessionId = "session-a", Revision = 5, SnapshotSequence = 10, State = makeSnapshot() }
ok, reason = Protocol.applySnapshot(dupMirror, makeSnapshot({ SnapshotSequence = 10, StateRevision = 5 }), "session-a")
check(not ok and reason == "DuplicateSnapshot", "duplicate snapshot rejected")
local newerMirror = { Ready = true, SessionId = "session-a", Revision = 5, SnapshotSequence = 10, State = makeSnapshot() }
ok, reason = Protocol.applySnapshot(newerMirror, makeSnapshot({ SnapshotSequence = 11, StateRevision = 6 }), "session-a")
check(ok and newerMirror.Revision == 6 and newerMirror.SnapshotSequence == 11, "newer resync snapshot accepted")

check(math.abs(Protocol.weatherProgress(100, 10, 105) - 0.5) < 1e-9, "weather progress midpoint")
check(Protocol.weatherProgress(100, 0, 101) == 1, "zero duration weather instant")
check(Protocol.weatherProgress(100, 10, 200) == 1, "weather progress clamp high")
check(Protocol.weatherProgress(100, 10, 90) == 0, "weather progress clamp low")
check(Protocol.weatherProgress(0 / 0, 10, 100) == 1, "NaN start weather safe")

print(string.format("test_world_net_protocol: %d passed, %d failed", passed, failed))
if failed > 0 then
	error(string.format("%d checks failed", failed))
end
