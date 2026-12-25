-- Pure Lune validation for OceanWaveEvents event schema, energy scoring and
-- audio/event throttling:
--   * EventKinds whitelist
--   * sanitizeEvent finite checks, normalization and 0..1 clamps
--   * computeEnergy impact/compression/breaking score
--   * newThrottle per-key cooldowns, per-kind rate/concurrency caps, invalid
--     rejection and reset
-- Run: lune run tests/test_ocean_event_audio.luau

local roblox = require("@lune/roblox")
Vector3 = roblox.Vector3
Vector2 = roblox.Vector2
CFrame = roblox.CFrame
Color3 = roblox.Color3
NumberRange = roblox.NumberRange

local Events = require("../src/shared/OceanWaveEvents")

local passed = 0
local failed = 0
local function check(cond, msg)
	if cond then
		passed += 1
	else
		failed += 1
		print("FAIL: " .. msg)
	end
end
local function finite(v)
	return type(v) == "number" and v == v and v ~= math.huge and v ~= -math.huge
end
local function near(a, b, eps)
	return finite(a) and finite(b) and math.abs(a - b) <= (eps or 1e-6)
end
local function finiteVec(v)
	return typeof(v) == "Vector3" and finite(v.X) and finite(v.Y) and finite(v.Z)
end
local function nearVec(a, b, eps)
	return finiteVec(a) and finiteVec(b) and (a - b).Magnitude <= (eps or 1e-5)
end

-- EventKinds whitelist -------------------------------------------------------
local expectedKinds = {
	"CrestBreak",
	"WaveSlap",
	"RockImpact",
	"HullImpact",
	"BowSplash",
	"SternWake",
	"SideWash",
	"RainImpact",
	"CharacterEntry",
	"SwimStroke",
	"BubblePlume",
	"WaterfallImpact",
	"DebrisSplash",
	"SurfaceLull",
}
check(#Events.EventKinds == 14, "EventKinds has 14 entries")
check(#Events.EventKinds == #expectedKinds, "EventKinds count matches spec")
for index, kind in ipairs(expectedKinds) do
	check(Events.EventKinds[index] == kind, "EventKinds order/name at " .. tostring(index))
	check(Events.EventKinds[kind] == true, "EventKinds named entry " .. kind)
	check(Events.isValidEventKind(kind) == true, "isValidEventKind accepts " .. kind)
end
check(Events.isValidEventKind("NotARealKind") == false, "isValidEventKind rejects unknown")
check(Events.isValidEventKind("") == false, "isValidEventKind rejects empty")
check(Events.isValidEventKind(nil) == false, "isValidEventKind rejects nil")
check(Events.isValidEventKind(42) == false, "isValidEventKind rejects number")
check(Events.isValidEventKind("crestbreak") == false, "isValidEventKind is case-sensitive")

-- sanitizeEvent --------------------------------------------------------------
local raw = {
	Sequence = 7.9,
	Time = 12.5,
	Kind = "HullImpact",
	Position = Vector3.new(1, 2, 3),
	Normal = Vector3.new(0, 2, 0),
	Energy = 2.5,
	Compression = -0.4,
	Breaking = 0 / 0,
	WaterVelocity = Vector3.new(0, 1, 0),
	SourceVelocity = Vector3.new(3, -4, 5),
	SourceId = "hull-bow",
	Seed = 1234.9,
}
local sanitized, reason = Events.sanitizeEvent(raw)
check(sanitized ~= nil and reason == nil, "sanitizeEvent accepts valid event")
check(sanitized.Sequence == 7, "Sequence floored")
check(sanitized.Time == 12.5, "Time preserved")
check(sanitized.Kind == "HullImpact", "Kind preserved")
check(nearVec(sanitized.Position, Vector3.new(1, 2, 3)), "Position preserved")
check(nearVec(sanitized.Normal, Vector3.new(0, 1, 0)), "Normal normalized")
check(near(sanitized.Normal.Magnitude, 1), "Normal unit length")
check(sanitized.Energy == 1, "Energy clamps above 1")
check(sanitized.Compression == 0, "Compression clamps below 0")
check(sanitized.Breaking == 0, "Breaking NaN -> 0")
check(nearVec(sanitized.WaterVelocity, Vector3.new(0, 1, 0)), "WaterVelocity preserved")
check(nearVec(sanitized.SourceVelocity, Vector3.new(3, -4, 5)), "SourceVelocity preserved")
check(sanitized.SourceId == "hull-bow", "SourceId preserved")
check(sanitized.Seed == 1234, "Seed floored")
check(raw.Energy == 2.5 and raw.Sequence == 7.9, "sanitizeEvent does not mutate raw")

-- Defaults for missing / invalid fields
local minimal = Events.sanitizeEvent({ Kind = "CrestBreak" })
check(minimal ~= nil, "minimal event accepted")
check(minimal.Sequence == 0, "missing Sequence -> 0")
check(minimal.Time == 0, "missing Time -> 0")
check(nearVec(minimal.Position, Vector3.new(0, 0, 0)), "missing Position -> zero")
check(nearVec(minimal.Normal, Vector3.new(0, 1, 0)), "missing Normal -> up")
check(minimal.Energy == 0 and minimal.Compression == 0 and minimal.Breaking == 0, "missing scores -> 0")
check(minimal.SourceId == "", "missing SourceId -> empty string")
check(minimal.Seed == 0, "missing Seed -> 0")
check(nearVec(minimal.WaterVelocity, Vector3.new(0, 0, 0)), "missing WaterVelocity -> zero")
check(nearVec(minimal.SourceVelocity, Vector3.new(0, 0, 0)), "missing SourceVelocity -> zero")

local invalidVec = Events.sanitizeEvent({
	Kind = "WaveSlap",
	Position = Vector3.new(0 / 0, 1, 2),
	Normal = Vector3.new(0, 0, 0),
	WaterVelocity = Vector3.new(math.huge, 0, 0),
	SourceVelocity = "bad",
})
check(invalidVec ~= nil, "invalid vectors still produce sanitized event")
check(nearVec(invalidVec.Position, Vector3.new(0, 0, 0)), "NaN Position -> zero")
check(nearVec(invalidVec.Normal, Vector3.new(0, 1, 0)), "zero Normal -> up")
check(nearVec(invalidVec.WaterVelocity, Vector3.new(0, 0, 0)), "inf Velocity -> zero")
check(nearVec(invalidVec.SourceVelocity, Vector3.new(0, 0, 0)), "non-Vector SourceVelocity -> zero")

local tableVec = Events.sanitizeEvent({
	Kind = "RockImpact",
	Position = { X = 4, Y = 5, Z = 6 },
	Normal = { x = 1, y = 0, z = 0 },
})
check(tableVec ~= nil and nearVec(tableVec.Position, Vector3.new(4, 5, 6)), "table vector Position accepted")
check(nearVec(tableVec.Normal, Vector3.new(1, 0, 0)), "table vector Normal normalized")

local clampEvents = Events.sanitizeEvent({
	Kind = "CrestBreak",
	Energy = 0.4,
	Compression = 1.5,
	Breaking = 0.8,
	Sequence = -4,
	Time = -2,
	Seed = 0 / 0,
	SourceId = 42,
})
check(clampEvents.Sequence == 0, "negative Sequence -> 0")
check(clampEvents.Time == 0, "negative Time -> 0")
check(clampEvents.Energy == 0.4, "Energy within range preserved")
check(clampEvents.Compression == 1, "Compression clamps to 1")
check(clampEvents.Breaking == 0.8, "Breaking within range preserved")
check(clampEvents.Seed == 0, "NaN Seed -> 0")
check(clampEvents.SourceId == "42", "numeric SourceId normalized to string")

local longId = string.rep("x", 100)
local longSanitized = Events.sanitizeEvent({ Kind = "SternWake", SourceId = longId })
check(#longSanitized.SourceId == 64, "SourceId truncated to 64 chars")

-- Rejections
local badTable, badTableReason = Events.sanitizeEvent("not a table")
check(badTable == nil and type(badTableReason) == "string", "non-table event rejected with reason")
local badKind, badKindReason = Events.sanitizeEvent({ Kind = "Flood" })
check(badKind == nil and type(badKindReason) == "string", "unknown Kind rejected with reason")
check(Events.sanitizeEvent({ Kind = 5 }) == nil, "numeric Kind rejected")
check(Events.sanitizeEvent({ Kind = "crestbreak" }) == nil, "lowercase Kind rejected")
check(Events.sanitizeEvent({}) == nil, "missing Kind rejected")
check(Events.sanitizeEvent(nil) == nil, "nil event rejected")

-- computeEnergy --------------------------------------------------------------
check(Events.computeEnergy(nil) == 0, "nil context -> 0 energy")
check(Events.computeEnergy({}) == 0, "empty context -> 0 energy")

-- Pure normal impact: source moving down into water at 10 studs/s, normal up.
local downImpact = Events.computeEnergy({
	SourceVelocity = Vector3.new(0, -10, 0),
	Normal = Vector3.new(0, 1, 0),
	ImpactSpeedScale = 20,
})
check(near(downImpact, 0.55 * 0.5, 1e-6), "impact energy uses relative normal speed * 0.55")
local upImpact = Events.computeEnergy({
	SourceVelocity = Vector3.new(0, 10, 0),
	Normal = Vector3.new(0, 1, 0),
	ImpactSpeedScale = 20,
})
check(near(upImpact, downImpact, 1e-6), "impact speed is sign-independent (abs dot)")

local waterSlap = Events.computeEnergy({
	WaterVelocity = Vector3.new(0, 8, 0),
	SourceVelocity = Vector3.new(0, 0, 0),
	Normal = Vector3.new(0, 1, 0),
	ImpactSpeedScale = 20,
})
check(near(waterSlap, 0.55 * 0.4, 1e-6), "relative velocity subtracts water velocity")

local combinedRel = Events.computeEnergy({
	WaterVelocity = Vector3.new(0, 5, 0),
	SourceVelocity = Vector3.new(0, -5, 0),
	Normal = Vector3.new(0, 1, 0),
	ImpactSpeedScale = 20,
})
check(near(combinedRel, 0.55 * 0.5, 1e-6), "source and water velocities combine relatively")

local tangentOnly = Events.computeEnergy({
	SourceVelocity = Vector3.new(10, 0, 0),
	Normal = Vector3.new(0, 1, 0),
	ImpactSpeedScale = 20,
})
check(tangentOnly == 0, "tangential velocity has zero normal impact")

local diagonalNormal = Events.computeEnergy({
	SourceVelocity = Vector3.new(0, -10, 0),
	Normal = Vector3.new(0.6, 0.8, 0),
	ImpactSpeedScale = 20,
})
check(near(diagonalNormal, 0.55 * 0.4, 1e-6), "dot with normalized arbitrary normal")

check(near(Events.computeEnergy({ ImpactSpeed = 10, Normal = Vector3.new(0, 1, 0) }), 0.55 * 0.5, 1e-6), "explicit ImpactSpeed accepted")
check(near(Events.computeEnergy({ RelativeVelocity = Vector3.new(0, -20, 0), Normal = Vector3.new(0, 1, 0) }), 0.55, 1e-6), "RelativeVelocity accepted")

local compressionEnergy = Events.computeEnergy({ Compression = 1 })
check(near(compressionEnergy, 0.25, 1e-6), "compression alone contributes 0.25")
local breakingEnergy = Events.computeEnergy({ Breaking = 1 })
check(near(breakingEnergy, 0.20, 1e-6), "breaking alone contributes 0.20")
local breakerScoreEnergy = Events.computeEnergy({ BreakerScore = 0.5 })
check(near(breakerScoreEnergy, 0.10, 1e-6), "BreakerScore alias contributes")
local combinedEnergy = Events.computeEnergy({
	SourceVelocity = Vector3.new(0, -20, 0),
	Normal = Vector3.new(0, 1, 0),
	Compression = 1,
	Breaking = 1,
})
check(near(combinedEnergy, 1, 1e-6), "max impact+compression+breaking -> 1")
check(Events.computeEnergy({
	SourceVelocity = Vector3.new(0, -500, 0),
	Normal = Vector3.new(0, 1, 0),
	Compression = 5,
	Breaking = 5,
}) == 1, "energy clamps to 1")
check(Events.computeEnergy({ SourceVelocity = Vector3.new(0, 0 / 0, 0), Normal = Vector3.new(0, 1, 0) }) == 0, "NaN velocity -> finite 0")
check(finite(Events.computeEnergy({ SourceVelocity = Vector3.new(0, -10, 0), Normal = Vector3.new(0, 0, 0), Compression = 0.5 })), "zero normal falls back finite")
check(near(Events.computeEnergy({ ImpactSpeed = 10, ImpactSpeedScale = 0 }), 0.55 * 0.5, 1e-6), "invalid ImpactSpeedScale falls back 20")
check(Events.computeEnergy({ Compression = -3 }) == 0, "negative compression clamps to 0")
check(Events.computeEnergy({ Breaking = 99 }) == 0.20, "breaking clamps to 1")
check(Events.computeEnergy(Events.sanitizeEvent({ Kind = "HullImpact", SourceVelocity = Vector3.new(0, -10, 0), Normal = Vector3.new(0, 1, 0) })) > 0, "computeEnergy works on sanitized event")

local energyLow = Events.computeEnergy({ SourceVelocity = Vector3.new(0, -4, 0), Normal = Vector3.new(0, 1, 0), Compression = 0.2 })
local energyHigh = Events.computeEnergy({ SourceVelocity = Vector3.new(0, -14, 0), Normal = Vector3.new(0, 1, 0), Compression = 0.8 })
check(energyHigh > energyLow, "energy monotonic in impact/compression")

-- Throttle: invalid rejection -------------------------------------------------
local rejectThrottle = Events.newThrottle({ cooldown = 0, maxPerKind = 10, maxActivePerKind = 10 })
local ok, event, rejectReason = rejectThrottle:tryAccept("bad", 0)
check(ok == false and event == nil and rejectReason == "event must be a table", "throttle rejects non-table")
ok, event, rejectReason = rejectThrottle:tryAccept({ Kind = "Nope" }, 0)
check(ok == false and event == nil and rejectReason == "invalid Kind", "throttle rejects unknown kind")
check(rejectThrottle.accepted == 0, "invalid events not accepted")
check(rejectThrottle.invalid == 2, "invalid counter increments")
check(rejectThrottle.rejected == 2, "invalid increments rejected")
check(rejectThrottle.lastReason == "invalid Kind", "lastReason recorded")
check(rejectThrottle:accept({ Kind = "WaveSlap", SourceId = "s1" }, 0) == true, "valid event accepted after rejection")

-- Throttle: per-key cooldown --------------------------------------------------
local cd = Events.newThrottle({
	cooldown = 0.2,
	maxPerKind = 100,
	maxActivePerKind = 100,
	rateWindow = 10,
	activeWindow = 10,
})
local evHull = { Kind = "WaveSlap", SourceId = "hull", Time = 1.0 }
ok, event = cd:tryAccept(evHull, 1.0)
check(ok == true and event ~= nil and event.Kind == "WaveSlap", "first event accepted")
ok, _, rejectReason = cd:tryAccept(evHull, 1.1)
check(ok == false and rejectReason == "key_cooldown", "same key inside cooldown rejected")
ok, _, rejectReason = cd:tryAccept(evHull, 1.199)
check(ok == false and rejectReason == "key_cooldown", "just before cooldown rejected")
ok = cd:accept(evHull, 1.2)
check(ok == true, "event exactly at cooldown boundary accepted")
ok = cd:accept({ Kind = "HullImpact", SourceId = "hull" }, 1.25)
check(ok == true, "different kind same source has separate key cooldown")
ok = cd:accept({ Kind = "WaveSlap", SourceId = "rock" }, 1.25)
check(ok == true, "different source same kind has separate key cooldown")
check(cd.accepted == 4, "accepted counter tracks four accepted events")
check(cd.rejected == 2, "rejected counter tracks cooldown rejections")

-- Per-kind cooldown override and cooldown-by-key table
local kindCd = Events.newThrottle({
	cooldown = 0,
	cooldownByKind = { WaveSlap = 0.5 },
	maxPerKind = 100,
	maxActivePerKind = 100,
})
check(kindCd:accept({ Kind = "WaveSlap", SourceId = "a" }, 0) == true, "kindCd first WaveSlap accepted")
check(kindCd:accept({ Kind = "WaveSlap", SourceId = "a" }, 0.1) == false, "cooldownByKind applies to matching key")
check(kindCd:accept({ Kind = "WaveSlap", SourceId = "b" }, 0.1) == true, "cooldownByKind leaves other key separate")
check(kindCd:accept({ Kind = "CrestBreak", SourceId = "a" }, 0.1) == true, "other kind unaffected by cooldownByKind")
check(kindCd:accept({ Kind = "WaveSlap", SourceId = "a" }, 0.5) == true, "cooldownByKind expires at boundary")

local keyCd = Events.newThrottle({
	cooldown = 0,
	cooldownByKey = { ["ship|WaveSlap"] = 1.0 },
	maxPerKind = 100,
	maxActivePerKind = 100,
})
local keyEv = { Kind = "WaveSlap", SourceId = "ship" }
check(keyCd:accept(keyEv, 0) == true, "keyCd accepts")
check(keyCd:accept(keyEv, 0.5) == false, "cooldownByKey blocks matching key")
check(keyCd:accept({ Kind = "WaveSlap", SourceId = "other" }, 0.5) == true, "cooldownByKey leaves other key")
check(keyCd:accept(keyEv, 1.0) == true, "cooldownByKey expires")

local customKey = Events.newThrottle({
	cooldown = 0.5,
	keyFunction = function(e)
		return "shared"
	end,
	maxPerKind = 100,
	maxActivePerKind = 100,
})
check(customKey:accept({ Kind = "WaveSlap", SourceId = "a" }, 0) == true, "custom key first accepted")
check(customKey:accept({ Kind = "HullImpact", SourceId = "b" }, 0.1) == false, "custom key shares cooldown")

-- Throttle: per-kind rate cap ------------------------------------------------
local rate = Events.newThrottle({
	cooldown = 0,
	rateWindow = 1.0,
	maxPerKind = 2,
	maxActivePerKind = 100,
	activeWindow = 10,
})
local rateEv = function(source, time)
	return { Kind = "RainImpact", SourceId = source, Time = time }
end
check(rate:accept(rateEv("a", 0.0), 0.0) == true, "rate event 1 accepted")
check(rate:accept(rateEv("b", 0.2), 0.2) == true, "rate event 2 accepted")
ok, _, rejectReason = rate:tryAccept(rateEv("c", 0.4), 0.4)
check(ok == false and rejectReason == "kind_rate", "third event inside window rejected by kind rate")
check(rate:accept(rateEv("d", 0.99), 0.99) == false, "still inside window at 0.99")
check(rate:accept(rateEv("e", 1.0), 1.0) == true, "event at exactly window expiry accepted after pruning t=0")
check(rate:accept(rateEv("f", 1.1), 1.1) == false, "window now contains t=0.2 and t=1.0")
check(rate:accept(rateEv("g", 1.2), 1.2) == true, "oldest event t=0.2 expired at 1.2")

-- Global rate cap across kinds
local globalRate = Events.newThrottle({
	cooldown = 0,
	maxPerKind = 100,
	maxActivePerKind = 100,
	maxPerWindowGlobal = 1,
	rateWindow = 2,
})
check(globalRate:accept({ Kind = "WaveSlap", SourceId = "a" }, 0) == true, "global rate first accepted")
ok, _, rejectReason = globalRate:tryAccept({ Kind = "HullImpact", SourceId = "b" }, 0.1)
check(ok == false and rejectReason == "global_rate", "global rate rejects second kind")
check(globalRate:accept({ Kind = "HullImpact", SourceId = "b" }, 2.0) == true, "global rate window expires")

-- Throttle: concurrency cap --------------------------------------------------
local conc = Events.newThrottle({
	cooldown = 0,
	maxPerKind = 100,
	activeWindow = 0.5,
	maxActivePerKind = 2,
	rateWindow = 10,
})
check(conc:accept({ Kind = "BowSplash", SourceId = "a" }, 0.0) == true, "concurrency event 1 active")
check(conc:accept({ Kind = "BowSplash", SourceId = "b" }, 0.1) == true, "concurrency event 2 active")
ok, _, rejectReason = conc:tryAccept({ Kind = "BowSplash", SourceId = "c" }, 0.2)
check(ok == false and rejectReason == "kind_concurrency", "third concurrent event rejected")
check(conc:accept({ Kind = "HullImpact", SourceId = "c" }, 0.2) == true, "other kind has separate concurrency cap")
check(conc:accept({ Kind = "BowSplash", SourceId = "d" }, 0.5) == true, "t=0 event expired at 0.5, slot free")
check(conc:accept({ Kind = "BowSplash", SourceId = "e" }, 0.7) == true, "t=0.1 expired at 0.7, slot free")
check(conc:accept({ Kind = "BowSplash", SourceId = "f" }, 0.75) == false, "active window holds t=0.5 and t=0.7")
check(conc:accept({ Kind = "BowSplash", SourceId = "g" }, 1.0) == true, "t=0.5 expired at 1.0")

-- Global concurrency cap
local globalConc = Events.newThrottle({
	cooldown = 0,
	maxPerKind = 100,
	maxActivePerKind = 100,
	activeWindow = 1.0,
	maxActive = 1,
})
check(globalConc:accept({ Kind = "WaveSlap", SourceId = "a" }, 0) == true, "global concurrency first accepted")
ok, _, rejectReason = globalConc:tryAccept({ Kind = "HullImpact", SourceId = "b" }, 0.2)
check(ok == false and rejectReason == "global_concurrency", "global concurrency rejects second")
check(globalConc:accept({ Kind = "HullImpact", SourceId = "b" }, 1.0) == true, "global concurrency expires")

-- Per-key rate cap
local keyRate = Events.newThrottle({
	cooldown = 0,
	maxPerKind = 100,
	maxActivePerKind = 100,
	maxPerKey = 1,
	keyWindow = 1.0,
	activeWindow = 10,
	rateWindow = 10,
})
check(keyRate:accept({ Kind = "WaveSlap", SourceId = "a" }, 0.0) == true, "keyRate first accepted")
ok, _, rejectReason = keyRate:tryAccept({ Kind = "WaveSlap", SourceId = "a" }, 0.2)
check(ok == false and rejectReason == "key_rate", "keyRate rejects same key inside window")
check(keyRate:accept({ Kind = "WaveSlap", SourceId = "b" }, 0.2) == true, "keyRate allows other key")
check(keyRate:accept({ Kind = "WaveSlap", SourceId = "a" }, 1.0) == true, "keyRate expires")

-- Per-kind limits table
local kindTable = Events.newThrottle({
	cooldown = 0,
	maxPerKind = 10,
	maxActivePerKind = 10,
	kinds = {
		WaveSlap = { cooldown = 0.4, maxPerWindow = 2, rateWindow = 2, maxActivePerKind = 1, activeWindow = 0.3 },
	},
})
check(kindTable:accept({ Kind = "WaveSlap", SourceId = "a" }, 0) == true, "kindTable first accepted")
check(kindTable:accept({ Kind = "WaveSlap", SourceId = "b" }, 0.1) == false, "kindTable concurrency cap 1 blocks other key")
check(kindTable:accept({ Kind = "WaveSlap", SourceId = "a" }, 0.25) == false, "kindTable cooldown blocks same key")
check(kindTable:accept({ Kind = "WaveSlap", SourceId = "a" }, 0.31) == false, "kindTable cooldown still active at 0.31")
check(kindTable:accept({ Kind = "WaveSlap", SourceId = "a" }, 0.4) == true, "kindTable concurrency expires after activeWindow")
check(kindTable:accept({ Kind = "WaveSlap", SourceId = "b" }, 0.5) == false, "kindTable activeWindow blocks overlapping event")
ok, _, rejectReason = kindTable:tryAccept({ Kind = "WaveSlap", SourceId = "c" }, 0.7)
check(ok == false and rejectReason == "kind_rate", "kindTable rate window blocks third event")
check(kindTable:accept({ Kind = "WaveSlap", SourceId = "b" }, 2.1) == true, "kindTable accepts after rate window and cooldown expire")

-- Defaults, event timestamp fallback, aliases, reset
local defaultThrottle = Events.newThrottle()
check(defaultThrottle:accept({ Kind = "SternWake", SourceId = "s" }, 0) == true, "default throttle accepts first")
check(defaultThrottle:accept({ Kind = "SternWake", SourceId = "s" }, 0.01) == false, "default cooldown rejects quick repeat")
check(defaultThrottle.accepted == 1 and defaultThrottle.rejected == 1, "default counters")

local timeFallback = Events.newThrottle({ cooldown = 1, maxPerKind = 10, maxActivePerKind = 10 })
check(timeFallback:accept({ Kind = "DebrisSplash", SourceId = "d", Time = 5 }) == true, "uses event.Time when now omitted")
check(timeFallback:accept({ Kind = "DebrisSplash", SourceId = "d", Time = 5.5 }) == false, "event.Time cooldown works")
check(timeFallback.allow(timeFallback, { Kind = "DebrisSplash", SourceId = "d", Time = 6 }) == true, "allow alias works")

local acceptThrottle = Events.newThrottle({ cooldown = 0, maxPerKind = 10, maxActivePerKind = 10 })
local acceptedOk, acceptedEvent = acceptThrottle:accept({ Kind = "SwimStroke", SourceId = "hero", Energy = 5 }, 1)
check(acceptedOk == true and acceptedEvent ~= nil, "accept returns normalized event second")
check(acceptedEvent.Energy == 1, "accepted event is sanitized/clamped")
check(acceptThrottle.shouldAccept(acceptThrottle, { Kind = "SwimStroke", SourceId = "hero" }, 2) == true, "shouldAccept alias works")
acceptThrottle:reset()
check(acceptThrottle.accepted == 0 and acceptThrottle.rejected == 0 and acceptThrottle.lastReason == nil, "reset clears counters")
check(acceptThrottle:accept({ Kind = "SwimStroke", SourceId = "hero" }, 2) == true, "reset clears state so event accepted")

-- Invalid options fall back safely.
local badOpts = Events.newThrottle("bad")
check(badOpts:accept({ Kind = "SurfaceLull", SourceId = "s" }, 0) == true, "non-table opts fallback works")
local nanOpts = Events.newThrottle({ cooldown = 0 / 0, maxPerKind = 0 / 0, maxActivePerKind = 0 / 0, rateWindow = -1 })
check(nanOpts:accept({ Kind = "SurfaceLull", SourceId = "s" }, 0) == true, "NaN opts fallback works")
check(finite(nanOpts.accepted), "counters finite")

-- StormFoleyConfig typed-event mapping, queue caps, rain accumulation ----------
local FoleyConfig = require("../src/audio/StormFoleyConfig")

check(type(FoleyConfig.resolveOceanEvent) == "function", "resolveOceanEvent exported")
check(type(FoleyConfig.validateOceanEventFields) == "function", "validateOceanEventFields exported")
check(type(FoleyConfig.newOceanEventQueue) == "function", "newOceanEventQueue exported")
check(type(FoleyConfig.newRainAccumulator) == "function", "newRainAccumulator exported")

-- Every EventKinds entry resolves: mapped to an existing foley category or an
-- explicit Skip entry (BubblePlume / SurfaceLull owned by other audio systems).
local mappedKinds, skippedKinds = 0, 0
for _, kind in ipairs(expectedKinds) do
	local mapping = FoleyConfig.resolveOceanEvent(kind)
	check(mapping ~= nil, "foley mapping resolves " .. kind)
	if mapping ~= nil then
		if mapping.Skip then
			skippedKinds += 1
			check(mapping.Category == nil, "skip mapping has no category " .. kind)
		else
			mappedKinds += 1
			check(type(mapping.Category) == "string", "mapping category string " .. kind)
			check(FoleyConfig.Categories[mapping.Category] ~= nil, "mapping uses existing category " .. kind)
			check(mapping.Key == nil, "no new asset key invented for " .. kind)
		end
	end
end
check(mappedKinds == 12 and skippedKinds == 2, "12 mapped + 2 skipped event kinds")
check(FoleyConfig.resolveOceanEvent("Nope") == nil, "unknown event kind -> nil")
check(FoleyConfig.resolveOceanEvent(nil) == nil, "nil event kind -> nil")
check(FoleyConfig.resolveBoatOwner("wake", true) == "shipAudio", "existing ship ownership contract preserved")

-- Strict field validation rejects NaN/inf and malformed vectors.
check(FoleyConfig.validateOceanEventFields({ Kind = "CrestBreak" }) == true, "minimal valid event passes")
check(FoleyConfig.validateOceanEventFields("bad") == false, "non-table rejected")
check(FoleyConfig.validateOceanEventFields({ Kind = 5 }) == false, "non-string kind rejected")
check(FoleyConfig.validateOceanEventFields({ Kind = "CrestBreak", Energy = 0 / 0 }) == false, "NaN energy rejected")
check(FoleyConfig.validateOceanEventFields({ Kind = "CrestBreak", Time = math.huge }) == false, "inf time rejected")
check(FoleyConfig.validateOceanEventFields({ Kind = "CrestBreak", Position = Vector3.new(0 / 0, 0, 0) }) == false,
	"NaN position rejected")
check(FoleyConfig.validateOceanEventFields({ Kind = "CrestBreak", Normal = "bad" }) == false, "malformed normal rejected")
check(FoleyConfig.validateOceanEventFields({ Kind = "CrestBreak", WaterVelocity = { x = 1, y = 0, z = 0 } }) == true,
	"finite table vector accepted")
check(FoleyConfig.validateOceanEventFields({ Kind = "CrestBreak", SourceVelocity = { X = math.huge, Y = 0, Z = 0 } }) == false,
	"inf table vector rejected")
check(FoleyConfig.validateOceanEventFields({ Kind = "CrestBreak", SourceId = 42 }) == true, "numeric SourceId accepted")

-- Bounded FIFO queue: cap, drop-oldest, drain limit and clear.
local q = FoleyConfig.newOceanEventQueue({ capacity = 3 })
check(q.capacity == 3 and q:size() == 0, "queue capacity + empty")
for i = 1, 5 do
	check(q:push(i) == true, "queue accepts item " .. i)
end
check(q:size() == 3 and q.dropped == 2 and q.queued == 5, "queue caps at capacity and counts drops")
local drained = {}
local handled = q:drain(2, function(item)
	drained[#drained + 1] = item
end)
check(handled == 2 and drained[1] == 3 and drained[2] == 4, "queue is FIFO and drain respects limit")
check(q:size() == 1 and q:peek() == 5, "queue keeps newest after drop-oldest")
check(q:pop() == 5 and q:pop() == nil, "queue pop empties and returns nil")
local qReject = FoleyConfig.newOceanEventQueue({ capacity = 2, dropOldest = false })
check(qReject:push("a") == true and qReject:push("b") == true, "no-drop queue fills")
check(qReject:push("c") == false and qReject:size() == 2 and qReject.dropped == 1, "no-drop queue rejects overflow")
check(qReject:pop() == "a", "no-drop queue preserves oldest")
qReject:clear()
check(qReject:size() == 0, "queue clear empties")
local qZero = FoleyConfig.newOceanEventQueue({ capacity = 0 })
check(qZero:push("x") == false and qZero.dropped == 1, "capacity 0 rejects")
local qNaN = FoleyConfig.newOceanEventQueue({ capacity = 0 / 0 })
check(qNaN.capacity == 32, "invalid capacity falls back to 32")
check(FoleyConfig.newOceanEventQueue(nil):push("x") == true, "nil opts default queue accepts")
check(FoleyConfig.newOceanEventQueue({ capacity = 4 }):push(nil) == false, "nil item not queued")

-- Rain accumulation: bounded, deterministic pulses.
local rainAcc = FoleyConfig.newRainAccumulator({ Interval = 1.0, MaxPulsesPerUpdate = 1, MaxAccumulated = 0.75 })
check(rainAcc:update(0.25, 0) == 0, "zero rain -> no pulse")
check(rainAcc:update(0.25, 1.0) == 0 and near(rainAcc.Accumulator, 0.25), "rain accumulates fractionally")
check(rainAcc:update(0.25, 1.0) == 0 and near(rainAcc.Accumulator, 0.5), "rain accumulation continues")
check(rainAcc:update(0.25, 1.0) == 0 and near(rainAcc.Accumulator, 0.75), "third quarter accumulates fractionally")
check(rainAcc:update(0.25, 1.0) == 1 and near(rainAcc.Accumulator, 0.0), "rain pulse at threshold")
check(rainAcc:update(0.5, 3.0) == 1, "lag spike emits at most MaxPulsesPerUpdate")
check(rainAcc.Accumulator <= 0.75 + 1e-9, "leftover rain accumulation bounded")
check(rainAcc.TotalPulses == 2 and rainAcc.WeightedRain > 0, "rain counters accumulate")
check(rainAcc:update(-1, 0 / 0) == 0 and finite(rainAcc.Accumulator), "rain accumulator edge inputs safe")
rainAcc:reset()
check(rainAcc.TotalPulses == 0 and rainAcc.Accumulator == 0, "rain accumulator reset")

-- Environment gain/pitch shaping (existing env attrs only).
local openGain = FoleyConfig.computeEnvironmentGain(1.0, { indoor = 0, underwater = 0, pressure = 0.5, rain = 1 })
local indoorGain = FoleyConfig.computeEnvironmentGain(1.0, { indoor = 1, underwater = 0, pressure = 0.5, rain = 1 })
local underGain = FoleyConfig.computeEnvironmentGain(1.0, { indoor = 0, underwater = true, pressure = 0.5, rain = 1 })
local loudGain = FoleyConfig.computeEnvironmentGain(1.0, { indoor = 0, underwater = 0, pressure = 1, rain = 1 })
check(indoorGain < openGain and underGain < openGain, "indoor + underwater attenuate one-shots")
check(loudGain > openGain, "higher sea pressure lifts impact body")
check(FoleyConfig.computeEnvironmentPitch(1.0, { underwater = true }) < 1.0, "underwater lowers one-shot pitch")
check(FoleyConfig.computeEnvironmentPitch(1.0, { indoor = 1 }) < 1.0, "indoor lowers one-shot pitch")
check(FoleyConfig.computeEnvironmentGain(99, { indoor = 1, underwater = 1 }) <= 2, "gain clamps at 2")
check(FoleyConfig.computeEnvironmentGain(0 / 0, nil) == 0, "NaN gain safe")
check(FoleyConfig.computeEnvironmentPitch(math.huge, nil) == 1, "inf pitch safe")

local dryRainGain = FoleyConfig.computeEventGain("RainImpact", { Energy = 0.8 }, { rain = 0 })
local wetRainGain = FoleyConfig.computeEventGain("RainImpact", { Energy = 0.8 }, { rain = 1 })
check(wetRainGain > dryRainGain, "rain-gated event scales with rain exposure")
check(FoleyConfig.computeEventGain("SurfaceLull", { Energy = 1 }, {}) == 0, "skip kind has zero event gain")
check(FoleyConfig.computeEventGain("BubblePlume", { Energy = 1 }, {}) == 0, "bubble kind has zero event gain")
local lowEnergyGain = FoleyConfig.computeEventGain("CrestBreak", { Energy = 0.1, Breaking = 0.1, Compression = 0.1 }, {})
local highEnergyGain = FoleyConfig.computeEventGain("CrestBreak", { Energy = 1, Breaking = 1, Compression = 1 }, {})
check(highEnergyGain > lowEnergyGain and highEnergyGain <= 2, "event gain scales with energy and stays bounded")
check(finite(FoleyConfig.computeEventPitch("CrestBreak", { Energy = 1 }, { underwater = true })), "event pitch finite")

-- Pressure from existing attrs only (gust factor, wind speed, sea state).
local calmPressure = FoleyConfig.computePressureFactor({ gustFactor = 0.1, windSpeed = 6, seaState = "calm" })
local normPressure = FoleyConfig.computePressureFactor({ gustFactor = 0.5, windSpeed = 20, seaState = "normal" })
local stormPressure = FoleyConfig.computePressureFactor({ gustFactor = 1, windSpeed = 40, seaState = "FullStorm" })
check(stormPressure > normPressure and normPressure > calmPressure, "pressure rises with sea energy attrs")
check(stormPressure <= 1 and calmPressure >= 0 and normPressure > 0, "pressure in 0..1")
check(finite(FoleyConfig.computePressureFactor({ gustFactor = 0 / 0, windSpeed = math.huge, seaState = 7 })), "pressure edge safe")
check(FoleyConfig.computePressureFactor(nil) > 0, "pressure defaults finite")

print(string.format("test_ocean_event_audio: %d passed, %d failed", passed, failed))
if failed > 0 then
	error(string.format("test_ocean_event_audio failed: %d", failed))
end
