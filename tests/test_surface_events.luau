-- Pure Lune validation for Revision 2 surface events:
--   * SurfaceMotionMath pose signs (bow/starboard), clamps, smoothing, drift
--     determinism, finite-edge inputs
--   * SeaEventDirector EventStarted/EventRecovered/EventExpired payloads,
--     snapshot delivery, visual keys, removal notices, unchanged loot flow
-- Run: lune run tests/test_surface_events.luau

local roblox = require("@lune/roblox")
Vector3 = roblox.Vector3
CFrame = roblox.CFrame
Color3 = roblox.Color3
Enum = roblox.Enum

local SurfaceMotionMath = require("../src/shared/SurfaceMotionMath")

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
local function isFinite(v)
	return type(v) == "number" and v == v and v ~= math.huge and v ~= -math.huge
end
local function near(a, b, eps)
	return isFinite(a) and isFinite(b) and math.abs(a - b) <= (eps or 1e-6)
end
local function finiteVec(v)
	return v ~= nil and isFinite(v.X) and isFinite(v.Y) and isFinite(v.Z)
end
local function finiteCFrame(cf)
	if typeof(cf) ~= "CFrame" then
		return false
	end
	for _, value in ipairs({
		cf.X, cf.Y, cf.Z,
		cf.RightVector.X, cf.RightVector.Y, cf.RightVector.Z,
		cf.UpVector.X, cf.UpVector.Y, cf.UpVector.Z,
		cf.LookVector.X, cf.LookVector.Y, cf.LookVector.Z,
	}) do
		if not isFinite(value) then
			return false
		end
	end
	return true
end

-- SurfaceMotionMath: pose signs ------------------------------------------------
local function makeProbes(yaw, halfLength, halfBeam)
	local forward = Vector3.new(-math.sin(yaw), 0, -math.cos(yaw))
	local right = Vector3.new(math.cos(yaw), 0, -math.sin(yaw))
	return {
		Bow = forward * halfLength,
		Stern = -forward * halfLength,
		Port = -right * halfBeam,
		Starboard = right * halfBeam,
	}
end

local probesZero = makeProbes(0, 3, 1.5)
local bowHigher = SurfaceMotionMath.solveFloatPose(
	Vector3.new(10, 1, -4),
	0,
	probesZero,
	{ Bow = { Height = 2.0 }, Stern = { Height = 0.2 }, Port = { Height = 0.5 }, Starboard = { Height = 0.5 } },
	6,
	3,
	0.25
)
check(bowHigher.Pitch > 0, "bow-higher -> positive pitch (bow rises)")
check(bowHigher.Roll == 0, "bow-higher with level sides -> zero roll")
local bowDir = bowHigher.CFrame:VectorToWorldSpace(Vector3.new(0, 0, -1))
check(bowDir.Y > 0, "bow-higher -> CFrame -Z (bow) rises")
check(near(bowHigher.Position.X, 10) and near(bowHigher.Position.Z, -4), "pose preserves center XZ")
check(near(bowHigher.Position.Y, 0.8 + 0.25, 1e-6), "waterlineOffset added to sampled mean height")

local starHigher = SurfaceMotionMath.solveFloatPose(
	Vector3.new(0, 0, 0),
	0,
	probesZero,
	{ Bow = { Height = 0.4 }, Stern = { Height = 0.4 }, Port = { Height = 0 }, Starboard = { Height = 2.0 } },
	6,
	3,
	0
)
check(starHigher.Roll > 0, "starboard-higher -> positive roll (starboard rises)")
check(starHigher.Pitch == 0, "starboard-higher with level ends -> zero pitch")
local starDir = starHigher.CFrame:VectorToWorldSpace(Vector3.new(1, 0, 0))
check(starDir.Y > 0, "starboard-higher -> CFrame +X (starboard) rises")

local portHigher = SurfaceMotionMath.solveFloatPose(
	Vector3.new(0, 0, 0),
	0,
	probesZero,
	{ Bow = 0.4, Stern = 0.4, Port = 2.0, Starboard = 0 },
	6,
	3,
	0
)
check(portHigher.Roll < 0, "port-higher -> negative roll (starboard dips)")

-- Rotated yaw: world probes + bow higher keeps local bow up.
local yawRot = math.pi * 0.5
local rotProbes = makeProbes(yawRot, 3, 1.5)
local rotPose = SurfaceMotionMath.solveFloatPose(
	Vector3.new(0, 0, 0),
	yawRot,
	rotProbes,
	{ Bow = { Height = 1.5 }, Stern = { Height = 0.5 }, Port = { Height = 0.8 }, Starboard = { Height = 1.1 } },
	6,
	3,
	0
)
local rotBow = rotPose.CFrame:VectorToWorldSpace(Vector3.new(0, 0, -1))
local rotStar = rotPose.CFrame:VectorToWorldSpace(Vector3.new(1, 0, 0))
check(rotPose.Pitch > 0 and rotBow.Y > 0, "rotated yaw: bow-higher still raises world bow")
check(rotPose.Roll > 0 and rotStar.Y > 0, "rotated yaw: starboard-higher still raises world starboard")

-- Clamps hold for extreme water deltas.
local clamped = SurfaceMotionMath.solveFloatPose(
	Vector3.new(0, 0, 0),
	0,
	probesZero,
	{ Bow = { Height = 1000 }, Stern = { Height = -1000 }, Port = { Height = -1000 }, Starboard = { Height = 1000 } },
	6,
	3,
	0
)
check(math.abs(clamped.Pitch) <= SurfaceMotionMath.MAX_PITCH + 1e-9, "pitch clamped to MAX_PITCH")
check(math.abs(clamped.Roll) <= SurfaceMotionMath.MAX_ROLL + 1e-9, "roll clamped to MAX_ROLL")
check(finiteCFrame(clamped.CFrame), "clamped pose is finite")

-- Default probes from length/beam when probes/samples are sparse.
local sparse = SurfaceMotionMath.solveFloatPose(
	Vector3.new(0, 0, 0),
	0,
	nil,
	{ bow = 1.0, stern = -1.0 },
	4,
	2,
	0
)
check(sparse.Pitch > 0 and sparse.Roll == 0, "lowercase sample keys + default probes work")

-- Finite edge inputs never produce NaN/inf.
local edge = SurfaceMotionMath.solveFloatPose(
	Vector3.new(0 / 0, math.huge, -math.huge),
	math.huge,
	{ Bow = Vector3.new(0 / 0, 0, 0), Stern = "bad", Port = { X = math.huge, Y = 0, Z = 0 } },
	{ Bow = { Height = 0 / 0 }, Stern = { Height = math.huge }, Port = "bad", Starboard = -math.huge },
	-5,
	math.huge,
	math.huge
)
check(finiteCFrame(edge.CFrame), "edge pose CFrame finite")
check(finiteVec(edge.Position), "edge pose Position finite")
check(isFinite(edge.Pitch) and isFinite(edge.Roll) and isFinite(edge.Yaw) and isFinite(edge.WaterHeight), "edge pose angles finite")
check(math.abs(edge.Pitch) <= SurfaceMotionMath.MAX_PITCH and math.abs(edge.Roll) <= SurfaceMotionMath.MAX_ROLL, "edge pose angles clamped")

-- SurfaceMotionMath: deterministic drift ---------------------------------------
local wind = Vector3.new(-3.0, 0, 1.5)
local current = Vector3.new(0.15, 0, 0.05)
local d1 = SurfaceMotionMath.deterministicDrift(4242, 12.5, wind, 0.25, current, 0.8)
local d2 = SurfaceMotionMath.deterministicDrift(4242, 12.5, wind, 0.25, current, 0.8)
check(finiteVec(d1), "drift finite")
check(near(d1.X, d2.X, 0) and near(d1.Z, d2.Z, 0) and d1.Y == 0, "drift deterministic for same seed/elapsed")
local dOtherSeed = SurfaceMotionMath.deterministicDrift(4243, 12.5, wind, 0.25, current, 0.8)
check(not near(d1.X, dOtherSeed.X, 1e-9) or not near(d1.Z, dOtherSeed.Z, 1e-9), "different seed changes wander drift")
local dString = SurfaceMotionMath.deterministicDrift("Event_7", 12.5, wind, 0.25, current, 0.8)
local dString2 = SurfaceMotionMath.deterministicDrift("Event_7", 12.5, wind, 0.25, current, 0.8)
check(finiteVec(dString) and near(dString.X, dString2.X, 0) and near(dString.Z, dString2.Z, 0), "string seed deterministic and finite")

local dZero = SurfaceMotionMath.deterministicDrift(4242, 0, wind, 0.25, current, 0.8)
check(near(dZero.X, 0, 0) and near(dZero.Z, 0, 0) and dZero.Y == 0, "drift is zero at elapsed 0 (including wander)")

local linear = SurfaceMotionMath.deterministicDrift(7, 4, Vector3.new(2, 0, -1), 0.5, Vector3.new(0.2, 0, 0.1), 0)
check(near(linear.X, (2 * 0.5 + 0.2) * 4, 1e-5), "linear wind+current drift X")
check(near(linear.Z, (-1 * 0.5 + 0.1) * 4, 1e-5), "linear wind+current drift Z")

local localWander = SurfaceMotionMath.deterministicDrift(99, 100, Vector3.new(0, 0, 0), 0, Vector3.new(0, 0, 0), 0.5)
check(finiteVec(localWander) and math.abs(localWander.X) <= 1.0 + 1e-9 and math.abs(localWander.Z) <= 1.0 + 1e-9, "wander stays bounded by wanderAmp")
check(localWander.Y == 0, "wander is XZ only")

local driftEdge = SurfaceMotionMath.deterministicDrift(0 / 0, math.huge, Vector3.new(math.huge, 0, -math.huge), math.huge, nil, math.huge)
check(finiteVec(driftEdge), "drift edge inputs finite")
local driftEdge2 = SurfaceMotionMath.deterministicDrift(-math.huge, -100, "bad", 0 / 0, { X = math.huge, Y = 0, Z = 0 }, -5)
check(finiteVec(driftEdge2), "drift bad-type inputs finite")
local driftNeg = SurfaceMotionMath.deterministicDrift(5, -10, wind, 0.25, current, 0.8)
check(near(driftNeg.X, 0, 0) and near(driftNeg.Z, 0, 0), "negative elapsed clamps to zero drift")

-- SurfaceMotionMath: smoothing alpha -------------------------------------------
check(SurfaceMotionMath.smoothPoseAlpha(0, 4) == 0, "smooth alpha dt=0 -> 0")
check(SurfaceMotionMath.smoothPoseAlpha(0.05, 0) == 0, "smooth alpha response=0 -> 0")
check(SurfaceMotionMath.smoothPoseAlpha(-1, 4) == 0, "smooth alpha negative dt -> 0")
check(SurfaceMotionMath.smoothPoseAlpha(0.05, -4) == 0, "smooth alpha negative response -> 0")
local aSmall = SurfaceMotionMath.smoothPoseAlpha(0.05, 4)
local aLarge = SurfaceMotionMath.smoothPoseAlpha(0.2, 4)
check(aSmall > 0 and aSmall < 1, "smooth alpha in (0,1)")
check(aLarge > aSmall, "larger dt -> larger alpha")
check(near(aSmall, 1 - math.exp(-0.05 * 4), 1e-9), "smooth alpha matches 1-exp(-dt*response)")
for _, pair in ipairs({
	{ 0 / 0, 0 / 0 },
	{ math.huge, 4 },
	{ 0.05, math.huge },
	{ math.huge, math.huge },
	{ 1e308, 1e308 },
}) do
	local a = SurfaceMotionMath.smoothPoseAlpha(pair[1], pair[2])
	check(isFinite(a) and a >= 0 and a <= 1, "smooth alpha finite edge in [0,1]")
end

-- SeaEventDirector harness ------------------------------------------------------
local clock = 1000.0
local attributes = {}
local workspaceMock = {}
function workspaceMock:GetServerTimeNow()
	return clock
end
function workspaceMock:SetAttribute(name, value)
	attributes[name] = value
end
function workspaceMock:GetAttribute(name)
	return attributes[name]
end
function workspaceMock:FindFirstChild(_name)
	return nil
end

local function makeRng(seed)
	local state = math.floor(math.abs(tonumber(seed) or 1)) % 2147483647
	if state <= 0 then
		state = 1
	end
	local function nextFloat()
		state = (state * 48271) % 2147483647
		return state / 2147483647
	end
	local rng = {}
	function rng:NextNumber(minValue, maxValue)
		local a = tonumber(minValue) or 0
		local b = tonumber(maxValue) or 1
		return a + (b - a) * nextFloat()
	end
	function rng:NextInteger(minValue, maxValue)
		local a = math.floor(tonumber(minValue) or 1)
		local b = math.floor(tonumber(maxValue) or 1)
		if b < a then
			a, b = b, a
		end
		local value = a + math.floor(nextFloat() * (b - a + 1))
		if value > b then
			value = b
		end
		return value
	end
	return rng
end
Random = { new = makeRng }
Instance = {
	new = function(className)
		return { ClassName = className, Destroy = function() end }
	end,
}

local testPlayer = { UserId = 1, Name = "Tester" }
local snapshotPlayer = { UserId = 2, Name = "Snapshot" }
local fired = {}
local remote = {}
function remote:FireClient(player, payload)
	table.insert(fired, { Player = player, Payload = payload })
end

local function makeSignal()
	local handlers = {}
	local signal = {}
	function signal:Connect(callback)
		table.insert(handlers, callback)
		local connection = {}
		function connection:Disconnect()
			for index = #handlers, 1, -1 do
				if handlers[index] == callback then
					table.remove(handlers, index)
				end
			end
		end
		return connection
	end
	function signal:Fire(...)
		local snapshot = table.clone(handlers)
		for _, callback in ipairs(snapshot) do
			callback(...)
		end
	end
	return signal
end
local heartbeatSignal = makeSignal()
local requestStateRemote = { OnServerEvent = makeSignal() }
function requestStateRemote:IsA(className)
	return className == "RemoteEvent"
end

local shipRoot = { Position = Vector3.new(0, 1, 0) }
local cargoShouldSucceed = true
local cargoMessage = "Added to ship cargo."
local cargoCalls = {}
local cargo = {}
function cargo:AddItemsToVoyage(sessionId, loot, playerRef)
	table.insert(cargoCalls, { SessionId = sessionId, Loot = loot, Player = playerRef })
	return cargoShouldSucceed, cargoMessage
end
local rollCalls = {}
local salvageLoot = {}
function salvageLoot.Roll(lootTable, _rng, items)
	table.insert(rollCalls, { LootTable = lootTable, Items = items })
	return { ScrapWood = 2 }
end
local serviceUtil = {}
function serviceUtil.getShipRoot()
	return shipRoot
end
function serviceUtil.getCrewPlayersInSession(_sessionId)
	return { testPlayer }
end
function serviceUtil.incrementCounter(_name, _amount) end
function serviceUtil.setDebugAttribute(_name, _value) end

local ctx = {
	GameConfig = {
		Timings = {
			AmbientMaxPerVoyage = 3,
			AmbientFirstMin = 75,
			AmbientFirstMax = 115,
			AmbientNextMin = 80,
			AmbientNextMax = 140,
		},
		MapBounds = { MinX = -950, MaxX = 750, MinZ = -650, MaxZ = 950 },
		Tunnel = { PortalCenter = Vector3.new(-420, 0, 270) },
	},
	Remotes = { SeaEventNotice = remote, RequestGameplayState = requestStateRemote },
	ServiceUtil = serviceUtil,
	Cargo = cargo,
	SalvageLootTables = salvageLoot,
	ItemCatalog = { Items = { ScrapWood = { Id = "ScrapWood" } } },
	Voyage = { Phase = "ActiveVoyage" },
	Monsters = { IsEncounterActive = function()
		return false
	end },
}
game = {
	GetService = function(_, name)
		if name == "Workspace" then
			return workspaceMock
		elseif name == "Players" then
			return {}
		elseif name == "RunService" then
			return { Heartbeat = heartbeatSignal }
		end
		return {}
	end,
}

local SeaEventDirector = require("../src/gameplay_server/SeaEventDirector")
local director = SeaEventDirector.new(ctx)
local fakeFolder = { Name = "AmbientEvents" }
local partDestroyCount = 0
director._spawnPosition = function()
	return Vector3.new(10, 1, 20)
end
director._eventFolder = function()
	return fakeFolder
end
director._part = function(_, _parent, name)
	return {
		Name = name,
		Destroy = function()
			partDestroyCount += 1
		end,
	}
end
director:ResetForVoyage("sess-1", 4242)

local function lastFired()
	return fired[#fired]
end
local function payloadsOfKind(kind)
	local out = {}
	for _, item in ipairs(fired) do
		if item.Payload ~= nil and item.Payload.Kind == kind then
			table.insert(out, item)
		end
	end
	return out
end
local function countFired()
	return #fired
end

-- Spawn FloatingCargo and verify EventStarted payload ---------------------------
local spawned, spawnType = director:ForceSpawn("FloatingCargo")
check(spawned == true and spawnType == "FloatingCargo", "ForceSpawn FloatingCargo succeeds")
local startEvent = lastFired()
check(startEvent ~= nil and startEvent.Player == testPlayer, "EventStarted broadcast to crew")
local startPayload = startEvent.Payload
check(startPayload.Kind == "EventStarted", "spawn payload Kind == EventStarted")
check(startPayload.EventId == "Event_1", "payload carries EventId")
check(startPayload.EventType == "FloatingCargo", "payload carries EventType")
check(startPayload.VisualKey == "Surface_CargoRaft_A", "FloatingCargo visual key")
check(type(startPayload.Seed) == "number" and isFinite(startPayload.Seed) and startPayload.Seed > 0, "payload carries finite Seed")
check(startPayload.SpawnTime == clock, "SpawnTime equals spawn clock")
check(near(startPayload.ExpiresAt, clock + 150), "FloatingCargo lifetime preserved (150 s)")
check(type(startPayload.InitialYaw) == "number" and isFinite(startPayload.InitialYaw), "payload carries InitialYaw")
check(finiteVec(startPayload.InitialDrift) and startPayload.InitialDrift.Y == 0 and startPayload.InitialDrift.Magnitude > 0, "payload carries finite InitialDrift")
check(startPayload.Title == "Floating cargo sighted" and startPayload.Body == "Steer close to recover drifting salvage.", "FloatingCargo Title/Body preserved")
check(startPayload.WorldPosition == Vector3.new(10, 1, 20), "WorldPosition preserved")
check(startPayload.Snapshot == nil, "live EventStarted is not marked Snapshot")

-- Snapshot to a specific player -------------------------------------------------
local beforeSnapshot = countFired()
local sentCount = director:SendActiveEventsToPlayer(snapshotPlayer)
check(sentCount == 1, "SendActiveEventsToPlayer sends one live event")
check(countFired() == beforeSnapshot + 1, "snapshot fires only to target player")
local snap = lastFired()
check(snap.Player == snapshotPlayer, "snapshot addressed to requested player")
check(snap.Payload.Kind == "EventStarted" and snap.Payload.Snapshot == true, "snapshot payload Kind/flag")
check(snap.Payload.EventId == startPayload.EventId, "snapshot repeats EventId")
check(snap.Payload.VisualKey == startPayload.VisualKey and snap.Payload.Seed == startPayload.Seed, "snapshot repeats visual key/seed")
check(near(snap.Payload.ExpiresAt, startPayload.ExpiresAt), "snapshot repeats ExpiresAt")
local duplicateSnapshotCount = director:SendActiveEventsToPlayer(snapshotPlayer)
check(duplicateSnapshotCount == 0 and countFired() == beforeSnapshot + 1, "duplicate snapshot within throttle window suppressed")

-- Recovery: same radius/loot rules, EventRecovered payload -----------------------
shipRoot.Position = Vector3.new(10, 1, 25) -- 5 studs away (< 32)
cargoShouldSucceed = true
cargoMessage = "Added to ship cargo."
local beforeRecover = countFired()
director:Step(0.05)
local recoverFired = lastFired()
check(countFired() == beforeRecover + 1, "recovery emits one notice")
check(recoverFired.Payload.Kind == "EventRecovered", "recovery payload Kind == EventRecovered")
check(recoverFired.Payload.EventId == "Event_1", "recovery payload carries EventId")
check(recoverFired.Payload.EventType == "FloatingCargo", "recovery payload carries EventType")
check(recoverFired.Payload.VisualKey == "Surface_CargoRaft_A", "recovery payload carries VisualKey")
check(recoverFired.Payload.Title == "Salvage recovered", "recovery Title preserved")
check(recoverFired.Payload.Body == "Added to ship cargo.", "recovery Body preserved")
check(recoverFired.Payload.Loot ~= nil and recoverFired.Payload.Loot.ScrapWood == 2, "recovery Loot preserved")
check(near(recoverFired.Payload.ExpiresAt, clock + 4), "recovery ExpiresAt = now + 4 preserved")
check(recoverFired.Payload.WorldPosition == Vector3.new(10, 1, 20), "recovery WorldPosition preserved")
check(#rollCalls == 1 and rollCalls[1].LootTable == "AmbientCargo", "AmbientCargo loot table unchanged")
check(#cargoCalls == 1 and cargoCalls[1].SessionId == "sess-1" and cargoCalls[1].Loot.ScrapWood == 2, "cargo grant call unchanged")
check(#director.ActiveEvents == 0, "recovered event removed from active list")

-- Cargo full: legacy toast kind retained, event still cleaned up like before ---
shipRoot.Position = Vector3.new(0, 1, 0)
check(director:ForceSpawn("DistressLight") == true, "ForceSpawn DistressLight succeeds")
local distressStart = lastFired().Payload
check(distressStart.VisualKey == "Surface_DistressLifeboat_A", "DistressLight visual key")
check(distressStart.Title == "Distress light" and distressStart.Body == "A flare burns in the distance.", "DistressLight Title/Body preserved")
check(near(distressStart.ExpiresAt, distressStart.SpawnTime + 150), "DistressLight lifetime preserved (150 s)")
shipRoot.Position = Vector3.new(10, 1, 22)
cargoShouldSucceed = false
cargoMessage = "Cargo full."
director:Step(0.05)
local blocked = lastFired().Payload
check(blocked.Kind == "EventExpired" and blocked.Title == "No room for salvage" and blocked.Body == "Cargo full.", "cargo full keeps legacy toast text under EventExpired")
check(blocked.Reason == "CargoFull" and blocked.EventId == distressStart.EventId, "cargo full removal notice carries EventId/Reason")
check(#director.ActiveEvents == 0, "cargo full resolves the event like before")
cargoShouldSucceed = true

-- Expiry: EventExpired removal notice -------------------------------------------
shipRoot.Position = Vector3.new(0, 1, 0)
check(director:ForceSpawn("DistressLight") == true, "ForceSpawn DistressLight for expiry")
local expiringStart = lastFired().Payload
local distressId = expiringStart.EventId
clock += 200
local beforeExpire = countFired()
director:Step(0.05)
local expired = lastFired()
check(countFired() == beforeExpire + 1, "expiry emits one removal notice")
check(expired.Payload.Kind == "EventExpired", "expiry payload Kind == EventExpired")
check(expired.Payload.EventId == distressId and expired.Payload.EventType == "DistressLight", "expiry payload identity")
check(expired.Payload.VisualKey == "Surface_DistressLifeboat_A", "expiry payload VisualKey")
check(expired.Payload.Reason == "Expired", "expiry Reason == Expired")
check(type(expired.Payload.Title) == "string" and type(expired.Payload.Body) == "string", "expiry keeps Title/Body fields")
check(expired.Payload.WorldPosition == Vector3.new(10, 1, 20), "expiry WorldPosition preserved")
check(#director.ActiveEvents == 0, "expired event removed")
check(partDestroyCount >= 2, "expired server parts destroyed")

-- FishShoal key + expiry + workspace attribute -----------------------------------
check(director:ForceSpawn("FishShoal") == true, "ForceSpawn FishShoal succeeds")
local shoalStart = lastFired().Payload
check(shoalStart.VisualKey == "FishShoal_A", "FishShoal visual key")
check(shoalStart.Title == "Unusual fish shoal" and shoalStart.Body == "Fish are gathering near the surface.", "FishShoal Title/Body preserved")
check(near(shoalStart.ExpiresAt, shoalStart.SpawnTime + 120), "FishShoal lifetime preserved (120 s)")
check(attributes.TT_FishShoalActive == true, "FishShoal sets workspace active attribute")
local shoalId = shoalStart.EventId
clock += 130
director:Step(0.05)
local shoalExpired = lastFired().Payload
check(shoalExpired.Kind == "EventExpired" and shoalExpired.EventId == shoalId and shoalExpired.VisualKey == "FishShoal_A", "FishShoal expiry removal notice")
check(attributes.TT_FishShoalActive == false, "FishShoal expiry clears workspace active attribute")

-- Reset sends removal notice + optional VisualKey override -----------------------
check(director:ForceSpawn("DistressLight") == true, "ForceSpawn for reset test")
local resetId = lastFired().Payload.EventId
local beforeReset = countFired()
director:ResetForVoyage("sess-2", 999)
local resetNotices = {}
for index = beforeReset + 1, countFired() do
	table.insert(resetNotices, fired[index].Payload)
end
check(#resetNotices == 1, "voyage reset emits removal notice for active event")
check(resetNotices[1].Kind == "EventExpired" and resetNotices[1].EventId == resetId and resetNotices[1].Reason == "Reset", "reset removal notice shape")
check(#director.ActiveEvents == 0, "reset clears active events")

ctx.GameConfig.AmbientEvents = {
	FloatingCargo = { VisualKey = "Surface_CargoRaft_Custom" },
}
check(director:ForceSpawn("FloatingCargo") == true, "ForceSpawn with VisualKey override")
local overridePayload = lastFired().Payload
check(overridePayload.VisualKey == "Surface_CargoRaft_Custom", "optional per-type VisualKey override honored")
ctx.GameConfig.AmbientEvents = nil
director:CleanupAll("Reset")
check(lastFired().Payload.Kind == "EventExpired" and lastFired().Payload.Reason == "Reset", "CleanupAll emits removal notice")

-- Start(): RequestGameplayState auto-snapshot hook + throttling + Stop cleanup ---
check(director:ForceSpawn("FloatingCargo") == true, "ForceSpawn for Start hook test")
local hookEventId = lastFired().Payload.EventId
local beforeHook = countFired()
director:Start()
requestStateRemote.OnServerEvent:Fire(snapshotPlayer)
check(countFired() == beforeHook + 1, "RequestGameplayState auto-sends snapshot")
check(lastFired().Player == snapshotPlayer and lastFired().Payload.Kind == "EventStarted" and lastFired().Payload.Snapshot == true, "auto snapshot payload shape")
check(lastFired().Payload.EventId == hookEventId, "auto snapshot carries active EventId")
requestStateRemote.OnServerEvent:Fire(snapshotPlayer)
check(countFired() == beforeHook + 1, "auto snapshot throttled against immediate duplicate")
local beforeStop = countFired()
director:Stop()
check(lastFired().Payload.Kind == "EventExpired" and lastFired().Payload.Reason == "Stop", "Stop emits removal notice")
check(countFired() == beforeStop + 1, "Stop emits exactly one removal notice")
requestStateRemote.OnServerEvent:Fire(snapshotPlayer)
check(countFired() == beforeStop + 1, "Stop disconnects RequestGameplayState snapshot hook")
check(#director.ActiveEvents == 0, "Stop clears active events")

print(string.format("test_surface_events: %d passed, %d failed", passed, failed))
if failed > 0 then
	error(string.format("%d checks failed", failed))
end
