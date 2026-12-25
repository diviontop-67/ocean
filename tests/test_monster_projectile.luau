-- Pure Lune validation for server-authoritative monster harpoon projectiles,
-- encounter state replication, phase reconstruction and reward idempotency.
-- Run: C:/Users/divya/.rokit/tool-storage/lune-org/lune/0.11.0/lune.exe run tests/test_monster_projectile.luau

script = {}

local roblox = require("@lune/roblox")
Vector3 = roblox.Vector3
Vector2 = roblox.Vector2
Color3 = roblox.Color3
CFrame = roblox.CFrame

local MonsterEncounterService = require("../src/gameplay_server/MonsterEncounterService")
local MonsterVisualController = require("../src/gameplay_client/MonsterVisualController")
local MonsterCatalog = require("../src/gameplay_shared/MonsterCatalog")
local VoyageRules = require("../src/gameplay_shared/VoyageRules")

local passed, failed = 0, 0
local function check(cond, msg)
	if cond then
		passed += 1
	else
		failed += 1
		print("FAIL: " .. msg)
	end
end
local function near(a, b, eps)
	return type(a) == "number" and type(b) == "number" and math.abs(a - b) <= (eps or 1e-6)
end

-- Pure analytic helpers --------------------------------------------------------
do
	local S = MonsterEncounterService.SegmentSphere
	local o = Vector3.new(0, 0, 0)
	local d = Vector3.new(1, 0, 0)
	check(near(S(o, d, 50, Vector3.new(10, 0, 0), 2), 8), "segment hits sphere at near surface")
	check(S(o, d, 50, Vector3.new(10, 3, 0), 2) == nil, "segment misses sphere off-axis")
	check(S(o, d, 50, Vector3.new(-10, 0, 0), 2) == nil, "segment ignores sphere behind origin")
	check(S(o, d, 5, Vector3.new(10, 0, 0), 2) == nil, "segment rejects hit beyond max range")
	check(S(o, Vector3.new(0, 0, 0), 50, Vector3.new(10, 0, 0), 2) == nil, "zero direction rejected")
	check(S(o, d, 50, Vector3.new(10, 0, 0), 2, 9) == nil, "minDistance skips earlier intersection")
	local inside = S(Vector3.new(9, 0, 0), d, 50, Vector3.new(10, 0, 0), 2)
	check(inside ~= nil and near(inside, 0), "origin inside sphere returns zero distance")
	local normalized = S(o, Vector3.new(5, 0, 0), 50, Vector3.new(10, 0, 0), 2)
	check(normalized ~= nil and near(normalized, 8), "segment distance invariant to input scale")

	local E = MonsterEncounterService.ExtractAimDirection
	check(E(nil) == nil, "nil aim rejected")
	check(E(Vector3.new(0, 0, 0)) == nil, "zero aim rejected")
	check(E(Vector3.new(0 / 0, 0, 0)) == nil, "NaN aim rejected")
	check(E({ X = math.huge, Y = 0, Z = -1 }) == nil, "infinite aim rejected")
	check(E("down") == nil, "string aim rejected")
	local unit = E(Vector3.new(0, 0, -7))
	check(unit ~= nil and near(unit.Magnitude, 1, 1e-5) and near(unit.Z, -1), "vector aim normalized")
	local tableAim = E({ X = 0, Y = 0, Z = -3, Hit = true, Damage = 99999, Health = 0 })
	check(tableAim ~= nil and near(tableAim.Z, -1) and tableAim.Damage == nil, "table aim keeps only bounded direction")
end

-- Pure client phase mapping ----------------------------------------------------
do
	local M = MonsterVisualController
	local p, beat = M.mapPhaseProgress("Approaching", 100, 10, 102)
	check(near(p, 0.2) and beat == "reveal", "approaching start maps to reveal beat")
	p, beat = M.mapPhaseProgress("Approaching", 100, 10, 105)
	check(near(p, 0.5) and beat == "approach", "approaching mid maps to approach beat")
	p, beat = M.mapPhaseProgress("Foreshadowing", 100, 7, 102)
	check(beat == "clue", "foreshadowing maps to clue beat")
	p, beat = M.mapPhaseProgress("Attacking", 100, 5, 102)
	check(near(p, 0.4) and beat == "telegraph", "attacking early maps to telegraph beat")
	p, beat = M.mapPhaseProgress("Attacking", 100, 5, 104.5)
	check(near(p, 0.9) and beat == "attack", "attacking late maps to attack beat")
	p, beat = M.mapPhaseProgress("VulnerableWindow", 100, 5, 102.5)
	check(near(p, 0.5) and beat == "vulnerable", "vulnerable window beat")
	p, beat = M.mapPhaseProgress("Resolved", 100, 4, 102)
	check(near(p, 0.5) and beat == "retreat", "resolved maps to retreat beat")
	p, beat = M.mapPhaseProgress("Cooldown", 100, 0, 105)
	check(beat == "idle", "cooldown maps to idle beat")
	p, beat = M.mapPhaseProgress(nil, nil, nil, nil)
	check(p == 0 and beat == "idle", "nil state maps safely to idle")
	p = M.mapPhaseProgress("VulnerableWindow", 100, 0, 50)
	check(p == 0, "negative elapsed clamps to zero progress")
	p = M.mapPhaseProgress("VulnerableWindow", 100, 10, 500)
	check(p == 1, "progress clamps to one")

	local opts = { Seed = 4242, AttackSide = "PORT", AttackIndex = 2, MonsterId = "Kraken" }
	local a = M.mapVisualState("VulnerableWindow", 0.5, opts)
	local b = M.mapVisualState("VulnerableWindow", 0.5, opts)
	check(a.Vulnerable == 1 and a.Glow > 0.5, "vulnerable visual exposes glow")
	check(a.SideSign == -1, "port attack side sign")
	check(a.Sway == b.Sway and a.Glow == b.Glow and a.Bob == b.Bob and a.Roll == b.Roll, "visual state deterministic for same inputs")
	local c = M.mapVisualState("VulnerableWindow", 0.5, { Seed = 99, AttackSide = "PORT", AttackIndex = 2, MonsterId = "Kraken" })
	check(a.Glow ~= c.Glow or a.Sway ~= c.Sway, "visual state varies with seed")
	local tel = M.mapVisualState("Attacking", 0.3, opts)
	check(tel.Telegraph == 1 and tel.Lunge < 0 and tel.AttackKick == 0, "telegraph pulls back before lunge")
	local atk = M.mapVisualState("Attacking", 0.95, opts)
	check(atk.AttackKick > 0 and atk.Lunge > 0.5, "attack beat kicks forward")
	local retreat = M.mapVisualState("Resolved", 0.5, opts)
	check(near(retreat.Retreat, 0.5) and near(retreat.Rise, 0.5), "retreat rises down with progress")
end

-- Override proxy construction/cleanup so tests never touch Roblox Instance APIs.
local function installProxyOverrides(svc)
	svc._buildProxy = function(self, monsterId)
		self.ProxyModel = nil
		self.ProxyParts = {}
		self.ProxyKind = if monsterId == "Kraken" then "Kraken" else "Serpent"
	end
	svc._cleanupProxy = function(self)
		self.ProxyModel = nil
		self.ProxyParts = {}
		self.ProxyKind = nil
	end
end

-- Fake world -------------------------------------------------------------------
local function makeWorld(config)
	local cfg = config or {}
	local world = {
		Now = 1000,
		Elapsed = 0,
		Players = {},
		Sent = {},
		Awards = {},
		Counters = {},
		Debug = {},
		NearStation = true,
	}
	local root = {
		Position = Vector3.new(0, 0, 0),
		CFrame = CFrame.new(0, 0, 0),
		Attributes = {},
	}
	function root:SetAttribute(key, value)
		self.Attributes[key] = value
	end
	function root:GetAttribute(key)
		return self.Attributes[key]
	end
	world.Root = root
	local remotes = {
		MonsterNotice = {
			FireClient = function(_self, player, payload)
				table.insert(world.Sent, { Channel = "Notice", Player = player, Payload = payload })
			end,
		},
		HarpoonResult = {
			FireClient = function(_self, player, payload)
				table.insert(world.Sent, { Channel = "Harpoon", Player = player, Payload = payload })
			end,
		},
	}
	world.Remotes = remotes
	function world:AddPlayer(userId, name)
		local player = {
			UserId = userId,
			Name = name,
			Online = true,
			Attributes = {},
		}
		function player:SetAttribute(k, v)
			self.Attributes[k] = v
		end
		function player:GetAttribute(k)
			return self.Attributes[k]
		end
		player.Character = {
			FindFirstChildOfClass = function(_char, className)
				if className == "Humanoid" then
					return { Health = 100 }
				end
				return nil
			end,
		}
		table.insert(self.Players, player)
		return player
	end
	local ctx = {
		MonsterCatalog = MonsterCatalog,
		VoyageRules = VoyageRules,
		Voyage = {
			Phase = "ActiveVoyage",
			SessionId = "sess-test",
			GetElapsed = function()
				return world.Elapsed
			end,
			BeginMonsterEncounter = function() end,
			ResolveMonsterEncounter = function() end,
		},
		Remotes = remotes,
		Analytics = {
			Log = function() end,
			LogFunnel = function() end,
		},
		ServiceUtil = {
			getCrewPlayersInSession = function(_sid)
				local out = {}
				for _, p in ipairs(world.Players) do
					if p.Online then
						table.insert(out, p)
					end
				end
				return out
			end,
			countCrewPlayers = function()
				local count = 0
				for _, p in ipairs(world.Players) do
					if p.Online then
						count += 1
					end
				end
				return math.max(1, count)
			end,
			getShipRoot = function()
				return root
			end,
			setDebugAttribute = function(name, value)
				world.Debug[name] = value
			end,
			incrementCounter = function(name, amount)
				world.Counters[name] = (world.Counters[name] or 0) + (amount or 1)
			end,
			getPlayerSessionId = function(player)
				if player ~= nil and player.Online then
					return "sess-test"
				end
				return nil
			end,
		},
		Stations = {
			IsNearStation = function(_self, player, stationId)
				if world.NearStation == false then
					return false
				end
				if world.NearStationByStation ~= nil then
					return world.NearStationByStation[stationId] == true
				end
				return player ~= nil and player.Online == true
			end,
			GetStationMarker = function(_self, stationId)
				if world.Markers ~= nil then
					return world.Markers[stationId]
				end
				return nil
			end,
		},
		Progression = {
			AwardMonsterOutcome = function(_self, player, monsterId, outcome, rewards)
				table.insert(world.Awards, {
					Player = player,
					MonsterId = monsterId,
					Outcome = outcome,
					Rewards = rewards,
				})
				return true
			end,
		},
		IsValidPlayer = function(player)
			return player ~= nil and player.Online == true
		end,
		BrokenFleetTrapRules = cfg.TrapRules,
	}
	local svc = MonsterEncounterService.new(ctx)
	svc.Now = function()
		return world.Now
	end
	installProxyOverrides(svc)
	world.Ctx = ctx
	world.Svc = svc
	function world:AddAwardsCount()
		return #self.Awards
	end
	function world:Notices(kind)
		local out = {}
		for _, entry in ipairs(self.Sent) do
			if entry.Channel == "Notice" and (kind == nil or entry.Payload.Kind == kind) then
				table.insert(out, entry)
			end
		end
		return out
	end
	function world:HarpoonResults(player)
		local out = {}
		for _, entry in ipairs(self.Sent) do
			if entry.Channel == "Harpoon" and (player == nil or entry.Player == player) then
				table.insert(out, entry.Payload)
			end
		end
		return out
	end
	return world
end

local function advanceToVulnerable(world)
	local svc = world.Svc
	svc:Step(0.1)
	if svc.Phase ~= "Approaching" then
		return false
	end
	world.Now += 2.5
	svc:Step(0.1)
	if svc.Phase ~= "Attacking" then
		return false
	end
	local telegraph = (tonumber(svc.Spec.TelegraphSeconds) or 3.0) * (if svc.SoloEncounter then 1.25 else 1.0)
	world.Now += telegraph
	svc:Step(0.1)
	return svc.Phase == "VulnerableWindow"
end

-- Schedule: guaranteed first + ~15% second --------------------------------
do
	local twos = 0
	for seed = 1, 2000 do
		local plan = VoyageRules.BuildEncounterPlan(seed)
		if plan.GuaranteedCount ~= 1 then
			check(false, "first monster must be guaranteed for seed " .. tostring(seed))
		end
		if plan.PlannedCount == 2 then
			twos += 1
		end
	end
	check(twos > 200 and twos < 400, "second monster chance ~15% over 2000 seeds (got " .. tostring(twos) .. ")")
end

-- Reveal payload/attributes extended state -------------------------------------
local w1 = makeWorld()
w1:AddPlayer(101, "Avery")
w1:AddPlayer(102, "Blake")
local svc1 = w1.Svc
svc1:ResetForVoyage("sess-test", 12345)
check(svc1:ForceRevealNow("Kraken") == true, "first guaranteed reveal succeeds")
check(svc1.EncounterId ~= nil, "encounter id assigned")
local attrs1 = w1.Root.Attributes
check(attrs1.TT_MonsterActive == true, "TT_MonsterActive attribute set")
check(attrs1.TT_MonsterId == "Kraken", "TT_MonsterId attribute set")
check(attrs1.TT_MonsterPhase == "Approaching", "TT_MonsterPhase attribute set")
check(attrs1.TT_MonsterEncounterId == svc1.EncounterId, "TT_MonsterEncounterId attribute set")
check(attrs1.TT_MonsterStartTime == w1.Now, "TT_MonsterStartTime attribute is phase start")
check(near(attrs1.TT_MonsterPhaseDuration, 2.5), "TT_MonsterPhaseDuration attribute set")
check(attrs1.TT_MonsterOrigin ~= nil and attrs1.TT_MonsterOrigin.Magnitude == 0, "TT_MonsterOrigin attribute set")
check(type(attrs1.TT_MonsterSeed) == "number" and attrs1.TT_MonsterSeed == svc1.EncounterSeed, "TT_MonsterSeed attribute set")
check(attrs1.TT_MonsterAttackIndex == 0, "TT_MonsterAttackIndex starts at zero")
check(attrs1.TT_MonsterAttackSide == nil, "no attack side during approach")
local revealNotices = w1:Notices("Reveal")
check(#revealNotices == 2, "reveal notice delivered to both crew")
check(revealNotices[1] ~= nil and revealNotices[1].Payload.EncounterId == svc1.EncounterId, "reveal notice carries EncounterId")
check(revealNotices[1] ~= nil and revealNotices[1].Payload.Seed == svc1.EncounterSeed, "reveal notice carries Seed")
local stateNotices = w1:Notices("State")
check(#stateNotices >= 2, "state notice delivered to crew")
local lastState = stateNotices[#stateNotices]
if lastState ~= nil and lastState.Payload ~= nil then
	local s = lastState.Payload
	check(s.MonsterId == "Kraken" and s.Phase == "Approaching", "state payload carries monster/phase")
	check(type(s.StartTime) == "number" and type(s.PhaseDuration) == "number", "state payload carries timing")
	check(s.Origin ~= nil and s.Seed ~= nil, "state payload carries origin/seed")
	check(s.AttackSide == nil and s.AttackIndex == 0, "state payload carries attack side/index")
else
	check(false, "state payload missing")
end

-- Segment/sphere hit validation against analytic vulnerable weak point ---------
check(advanceToVulnerable(w1), "encounter reaches VulnerableWindow")
local attrsVuln = w1.Root.Attributes
check(attrsVuln.TT_MonsterPhase == "VulnerableWindow", "vulnerable phase attribute")
check(attrsVuln.TT_MonsterVulnerable == true, "vulnerable flag attribute")
check(attrsVuln.TT_MonsterAttackIndex == 1, "attack index increments on strike")
check(attrsVuln.TT_MonsterAttackSide == "PORT" or attrsVuln.TT_MonsterAttackSide == "STARBOARD", "attack side published")
local hitboxes = svc1:GetHitboxes(w1.Now)
check(#hitboxes >= 2 and hitboxes[1].Kind == "weakpoint", "vulnerable hitboxes expose weak point first")
local origin1 = svc1:_stationOrigin("HarpoonPort")
check(origin1 ~= nil and near(origin1.X, -11) and near(origin1.Y, 6) and near(origin1.Z, -4), "harpoon origin derived from station/ship")

local p1 = w1.Players[1]
local weak = hitboxes[1]
local aimToWeak = (weak.Center - origin1).Unit
local healthBefore = svc1.Health
local okHit, msgHit = svc1:FireHarpoon(p1, "HarpoonPort", aimToWeak)
check(okHit == true, "vulnerable weak-point shot hits: " .. tostring(msgHit))
check(svc1.Health == healthBefore - (tonumber(svc1.Spec.HarpoonDamage) or 24), "server applies catalog harpoon damage")
check(attrsVuln.TT_MonsterHealth == svc1.Health, "health attribute updated after hit")
local results = w1:HarpoonResults()
check(#results >= 2, "harpoon hit broadcast to crew")
local hitPayload = results[#results]
check(hitPayload.Success == true and hitPayload.Event == "HarpoonHit" and hitPayload.HitKind == "WeakPoint", "hit payload event/kind")
check(hitPayload.Damage == (tonumber(svc1.Spec.HarpoonDamage) or 24), "hit payload damage matches server value")
check(type(hitPayload.Recoil) == "table" and hitPayload.Recoil.StationId == "HarpoonPort" and hitPayload.Recoil.ShotId ~= nil, "recoil event included")
check(type(hitPayload.Tether) == "table" and hitPayload.Tether.From ~= nil and hitPayload.Tether.To ~= nil, "tether/beam visual state included")
check(hitPayload.Range ~= nil and hitPayload.Range > 0, "hit range reported")
check(svc1:GetTelemetry().Hits == 1 and svc1:GetTelemetry().Shots == 1, "telemetry counts shot and hit")
check(svc1:GetTelemetry().LastHitRange > 0 and svc1:GetTelemetry().LastShotAt == w1.Now, "telemetry records hit range/time")
check(w1.Debug.HarpoonLastHitRange ~= nil and w1.Debug.HarpoonLastShotTime == w1.Now, "debug telemetry attributes written")
check(svc1:GetTelemetry().LastInvalidReason == nil, "no invalid telemetry on valid hit")

-- Cooldown rejection -----------------------------------------------------------
local healthAfterHit = svc1.Health
local okCool, msgCool = svc1:FireHarpoon(p1, "HarpoonPort", aimToWeak)
check(okCool == false and msgCool == "Harpoon reloading.", "second shot during cooldown rejected")
check(svc1.Health == healthAfterHit, "cooldown rejection applies no damage")
check(svc1:GetTelemetry().Invalid == 1 and svc1:GetTelemetry().LastInvalidReason == "cooldown", "cooldown rejection telemetry")
w1.Now += (tonumber(svc1.Spec.HarpoonCooldown) or 1.1) + 0.05
local okHit2 = svc1:FireHarpoon(p1, "HarpoonPort", aimToWeak)
check(okHit2 == true, "shot allowed after cooldown elapses")

-- Range and angle rejection with deterministic debug hitboxes -----------------
do
	local w2 = makeWorld()
	w2:AddPlayer(201, "Casey")
	local svc2 = w2.Svc
	svc2:ResetForVoyage("sess-test", 777)
	svc2:ForceRevealNow("Kraken")
	check(advanceToVulnerable(w2), "second world reaches vulnerable window")
	local player2 = w2.Players[1]
	local origin2 = svc2:_stationOrigin("HarpoonStarboard")
	local health2 = svc2.Health

	svc2.DebugHitboxes = { { Center = origin2 + Vector3.new(0, 0, -40), Radius = 2, Kind = "weakpoint", Weight = 1 } }
	local okAngle, msgAngle = svc2:FireHarpoon(player2, "HarpoonStarboard", Vector3.new(1, 0, 0))
	check(okAngle == false and msgAngle == "Not aimed at the weak point.", "angle outside cone rejected")
	check(svc2.Health == health2, "angle rejection applies no damage")
	check(svc2:GetTelemetry().Invalid == 1 and svc2:GetTelemetry().LastInvalidReason == "angle", "angle rejection telemetry")
	check(svc2.LastHarpoonAt[player2.UserId] == nil, "angle rejection does not consume cooldown")

	w2.Now += 2
	svc2.DebugHitboxes = { { Center = origin2 + Vector3.new(0, 0, -200), Radius = 3, Kind = "weakpoint", Weight = 1 } }
	local okRange, msgRange = svc2:FireHarpoon(player2, "HarpoonStarboard", Vector3.new(0, 0, -1))
	check(okRange == false and msgRange == "Out of range.", "range beyond max rejected")
	check(svc2.Health == health2, "range rejection applies no damage")
	check(svc2:GetTelemetry().Invalid == 2 and svc2:GetTelemetry().LastInvalidReason == "range", "range rejection telemetry")
	check(svc2:GetTelemetry().Shots == 0, "rejected shots do not count as fired")

	-- Within angle cone but segment misses the sphere -> miss (shot consumed).
	w2.Now += 2
	svc2.DebugHitboxes = { { Center = origin2 + Vector3.new(0, 0, -40), Radius = 2, Kind = "weakpoint", Weight = 1 } }
	local offAim = Vector3.new(math.sin(math.rad(20)), 0, -math.cos(math.rad(20)))
	local okMiss, msgMiss = svc2:FireHarpoon(player2, "HarpoonStarboard", offAim)
	check(okMiss == false and msgMiss == "Harpoon missed.", "segment miss within angle cone rejected as miss")
	check(svc2:GetTelemetry().Misses == 1 and svc2:GetTelemetry().Shots == 1, "miss telemetry counted")
	check(svc2.Health == health2, "miss applies no damage")
	check(svc2.LastHarpoonAt[player2.UserId] == w2.Now, "miss consumes cooldown")

	-- Client hit claims in the aim table are ignored; server derives damage.
	w2.Now += 2
	local okClient, msgClient = svc2:FireHarpoon(player2, "HarpoonStarboard", {
		X = 0,
		Y = 0,
		Z = -1,
		Hit = true,
		Damage = 99999,
		Health = 0,
		Kill = true,
		Reward = 1000000,
	})
	check(okClient == true, "valid aim table accepted: " .. tostring(msgClient))
	check(svc2.Health == health2 - (tonumber(svc2.Spec.HarpoonDamage) or 24), "client-claimed damage/hit ignored")
	local lastResult = w2:HarpoonResults()
	local payload = lastResult[#lastResult]
	check(payload.Damage == (tonumber(svc2.Spec.HarpoonDamage) or 24), "result damage uses server catalog value")
	check(payload.Health == svc2.Health and payload.Health > 0, "monster not killed by client claim")

	-- Helm is a valid launcher origin as well.
	w2.Now += 2
	local helmOrigin = svc2:_stationOrigin("Helm")
	check(helmOrigin ~= nil and helmOrigin.Z > origin2.Z, "helm origin derived from helm station")
	local helmTarget = origin2 + Vector3.new(0, 0, -40)
	local okHelm, msgHelm = svc2:FireHarpoon(player2, "Helm", (helmTarget - helmOrigin).Unit)
	check(okHelm == true, "helm allows harpoon shot: " .. tostring(msgHelm))

	-- Station proximity / session / station validation.
	w2.Now += 2
	w2.NearStation = false
	local okNear, msgNear = svc2:FireHarpoon(player2, "HarpoonStarboard", Vector3.new(0, 0, -1))
	check(okNear == false and string.find(msgNear, "Too far", 1, true) ~= nil, "distant player rejected")
	w2.NearStation = true
	local okBadStation, msgBadStation = svc2:FireHarpoon(player2, "GalleyCooker", Vector3.new(0, 0, -1))
	check(okBadStation == false and msgBadStation == "Use a harpoon launcher or the helm.", "non-launcher station rejected")

	-- Invalid aim payload rejected.
	w2.Now += 2
	local okBadAim, msgBadAim = svc2:FireHarpoon(player2, "HarpoonStarboard", "not-a-vector")
	check(okBadAim == false and msgBadAim == "Invalid aim.", "malformed aim rejected")
end

-- Outside vulnerable window deflects / no damage -------------------------------
do
	local w3 = makeWorld()
	w3:AddPlayer(301, "Drew")
	local svc3 = w3.Svc
	svc3:ResetForVoyage("sess-test", 4242)
	svc3:ForceRevealNow("Kraken")
	local player3 = w3.Players[1]
	local origin3 = svc3:_stationOrigin("HarpoonPort")
	local boxes3 = svc3:GetHitboxes(w3.Now)
	local body = boxes3[1]
	check(body ~= nil and body.Kind == "body", "approach phase exposes body hitbox only")
	local aimBody = (body.Center - origin3).Unit
	local health3 = svc3.Health
	local okDeflect, msgDeflect = svc3:FireHarpoon(player3, "HarpoonPort", aimBody)
	check(okDeflect == false and string.find(msgDeflect, "deflect", 1, true) ~= nil, "outside vulnerable window deflects shot")
	check(svc3.Health == health3, "deflect applies no damage")
	check(svc3:GetTelemetry().Glances == 1 and svc3:GetTelemetry().Hits == 0, "deflect telemetry counted as glance")
	local res3 = w3:HarpoonResults(player3)
	check(res3[#res3] ~= nil and res3[#res3].Event == "Deflect" and res3[#res3].Damage == 0, "deflect result carries zero damage")

	check(advanceToVulnerable(w3), "third world reaches vulnerable window")
	w3.Now += 2
	local boxes3v = svc3:GetHitboxes(w3.Now)
	check(boxes3v[1].Kind == "weakpoint", "vulnerable weak point now exposed")
	local aimWeak = (boxes3v[1].Center - origin3).Unit
	local okAfter = svc3:FireHarpoon(player3, "HarpoonPort", aimWeak)
	check(okAfter == true, "shot hits once window opens")
	check(svc3.Health < health3, "damage applied after window opens")
end

-- Optional environmental trap route (absent-safe) -----------------------------
do
	local wNoTrap = makeWorld()
	wNoTrap:AddPlayer(401, "Emery")
	wNoTrap.Svc:ResetForVoyage("sess-test", 555)
	check(wNoTrap.Svc:ForceRevealNow("Kraken") == true, "encounter runs without trap rules")
	check(advanceToVulnerable(wNoTrap), "no-trap world reaches vulnerable")
	local originN = wNoTrap.Svc:_stationOrigin("HarpoonPort")
	local boxN = wNoTrap.Svc:GetHitboxes(wNoTrap.Now)
	check(wNoTrap.Svc:FireHarpoon(wNoTrap.Players[1], "HarpoonPort", (boxN[1].Center - originN).Unit) == true, "trap absence does not break harpoon route")

	local trapFired = false
	local trapRules = {
		ResolveShot = function(_self, params)
			local pos = params.Origin + params.Direction * 20
			trapFired = true
			return {
				Hit = true,
				TrapId = "FleetTrap_1",
				Position = pos,
				Distance = 20,
				Damage = 30,
				Message = "Broken Fleet trap hit!",
			}
		end,
	}
	local wTrap = makeWorld({ TrapRules = trapRules })
	wTrap:AddPlayer(402, "Finley")
	wTrap.Svc:ResetForVoyage("sess-test", 555)
	wTrap.Svc:ForceRevealNow("Kraken")
	check(advanceToVulnerable(wTrap), "trap world reaches vulnerable")
	local trapPlayer = wTrap.Players[1]
	local trapOrigin = wTrap.Svc:_stationOrigin("HarpoonPort")
	local trapHealth = wTrap.Svc.Health
	local okTrap, msgTrap = wTrap.Svc:FireHarpoon(trapPlayer, "HarpoonPort", Vector3.new(0, 0, -1))
	check(okTrap == true and trapFired == true, "trap hook route triggers when present: " .. tostring(msgTrap))
	check(wTrap.Svc.Health == trapHealth - 30, "trap damage applied server-side")
	check(wTrap.Svc:GetTelemetry().TrapHits == 1, "trap telemetry counted")
	local trapRes = wTrap:HarpoonResults(trapPlayer)
	check(trapRes[#trapRes] ~= nil and trapRes[#trapRes].Event == "TrapHit" and trapRes[#trapRes].TrapId == "FleetTrap_1", "trap result payload")
end

-- Guaranteed first + second spawn schedule gating -----------------------------
do
	local seed2 = nil
	for s = 1, 1000 do
		if VoyageRules.BuildEncounterPlan(s).PlannedCount == 2 then
			seed2 = s
			break
		end
	end
	check(seed2 ~= nil, "found a seed with planned second monster")
	local wS = makeWorld()
	wS:AddPlayer(501, "Gale")
	wS:AddPlayer(502, "Harper")
	local svcS = wS.Svc
	svcS:ResetForVoyage("sess-test", seed2)
	check(svcS:HasPendingGuaranteedAppearance() == true, "first appearance pending at voyage start")
	check(svcS:ForceGuaranteedAppearance() == true, "guaranteed first appearance works")
	check(svcS.SpawnedCount == 1 and svcS.Active == true, "first monster spawned")
	check(svcS:ForceRevealNow("Kraken") == false, "cannot spawn a second while first is active")
	check(svcS:ForceResolve("DrivenOff") == true, "first encounter resolves")
	check(svcS.Phase == "Resolved" and svcS.Active == false, "resolved phase set")
	check(svcS.SecondReadyAt ~= nil, "second cooldown scheduled")
	local readyAt = svcS.SecondReadyAt
	wS.Elapsed = readyAt - 1
	svcS:Step(0.1)
	check(svcS.SpawnedCount == 1, "second monster does not spawn before cooldown")
	wS.Elapsed = readyAt
	svcS:Step(0.1)
	check(svcS.SpawnedCount == 2 and svcS.Active == true, "second monster spawns after cooldown")
	check(svcS.EncounterId ~= nil and string.find(svcS.EncounterId, "-M2", 1, true) ~= nil, "second encounter id distinct")
	check(svcS:ForceResolve("DrivenOff") == true, "second encounter resolves")
	wS.Elapsed = readyAt + 500
	svcS:Step(0.1)
	check(svcS.SpawnedCount == 2, "never spawns more than two major monsters")
end

-- Reward idempotency -----------------------------------------------------------
do
	local wR = makeWorld()
	local r1 = wR:AddPlayer(601, "Indy")
	local r2 = wR:AddPlayer(602, "Jules")
	local svcR = wR.Svc
	svcR:ResetForVoyage("sess-test", 12345)
	svcR:ForceRevealNow("Kraken")
	check(svcR:ForceResolve("Defeated") == true, "first resolve awards outcome")
	check(#wR.Awards == 2, "crew each awarded once")
	check(wR.Awards[1].Player == r1 or wR.Awards[1].Player == r2, "award targets crew")
	check(wR.Awards[1].Outcome == "Defeated" and wR.Awards[1].MonsterId == "Kraken", "award outcome/monster")
	check(svcR:ForceResolve("Defeated") == false, "duplicate resolve rejected")
	check(#wR.Awards == 2, "second resolve grants no extra rewards")
	svcR:_resolve("Escaped")
	check(#wR.Awards == 2, "direct duplicate _resolve grants no extra rewards")
	check(svcR:GetLastOutcome() == "Defeated", "last outcome preserved")
	local resolvedNotices = wR:Notices("Resolved")
	check(#resolvedNotices == 2, "resolved notice delivered once per crew member")
	-- Health floor and attributes on defeat
	check(wR.Root.Attributes.TT_MonsterActive == false and wR.Root.Attributes.TT_MonsterVulnerable == false, "inactive/vulnerable attrs cleared on resolve")
end

-- Late-join deterministic phase reconstruction from replicated attributes ------
do
	local wL = makeWorld()
	wL:AddPlayer(701, "Kai")
	local svcL = wL.Svc
	svcL:ResetForVoyage("sess-test", 9090)
	svcL:ForceRevealNow("AbyssalSerpent")
	check(advanceToVulnerable(wL), "serpent reaches vulnerable window")
	local attrs = wL.Root.Attributes
	local startTime = attrs.TT_MonsterStartTime
	local duration = attrs.TT_MonsterPhaseDuration
	local nowMid = startTime + duration * 0.5
	local progress, beat = MonsterVisualController.mapPhaseProgress(attrs.TT_MonsterPhase, startTime, duration, nowMid)
	check(near(progress, 0.5) and beat == "vulnerable", "late-join reconstructs vulnerable progress from attributes")
	local visual = MonsterVisualController.mapVisualState(attrs.TT_MonsterPhase, progress, {
		Seed = attrs.TT_MonsterSeed,
		AttackSide = attrs.TT_MonsterAttackSide,
		AttackIndex = attrs.TT_MonsterAttackIndex,
		MonsterId = attrs.TT_MonsterId,
	})
	check(visual.Vulnerable == 1 and visual.Glow > 0.5, "late-join visual state matches vulnerable beat")
	local visualLate = MonsterVisualController.mapVisualState(attrs.TT_MonsterPhase, progress, {
		Seed = attrs.TT_MonsterSeed,
		AttackSide = attrs.TT_MonsterAttackSide,
		AttackIndex = attrs.TT_MonsterAttackIndex,
		MonsterId = attrs.TT_MonsterId,
	})
	check(visual.Glow == visualLate.Glow and visual.Sway == visualLate.Sway, "late-join deterministic pose for same server time")

	svcL:ForceResolve("DrivenOff")
	local attrsDone = wL.Root.Attributes
	local p0, beat0 = MonsterVisualController.mapPhaseProgress(attrsDone.TT_MonsterPhase, attrsDone.TT_MonsterStartTime, attrsDone.TT_MonsterPhaseDuration, attrsDone.TT_MonsterStartTime)
	check(beat0 == "retreat" and p0 == 0, "resolved attrs reconstruct retreat beat start")
	local pMid, beatMid = MonsterVisualController.mapPhaseProgress(attrsDone.TT_MonsterPhase, attrsDone.TT_MonsterStartTime, attrsDone.TT_MonsterPhaseDuration, attrsDone.TT_MonsterStartTime + attrsDone.TT_MonsterPhaseDuration * 0.5)
	local retreatVisual = MonsterVisualController.mapVisualState(attrsDone.TT_MonsterPhase, pMid, {
		Seed = attrsDone.TT_MonsterSeed,
		AttackSide = attrsDone.TT_MonsterAttackSide,
		AttackIndex = attrsDone.TT_MonsterAttackIndex,
		MonsterId = attrsDone.TT_MonsterId,
	})
	check(beatMid == "retreat" and near(retreatVisual.Retreat, 0.5), "resolved attrs reconstruct retreat mid-progress")
end

print(string.format("test_monster_projectile: %d passed, %d failed", passed, failed))
if failed > 0 then
	error(string.format("%d monster projectile checks failed", failed))
end
