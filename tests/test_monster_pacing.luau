-- Pure Lune validation for monster encounter pacing, telegraph rules and
-- deterministic service integration (Kraken / Abyssal Serpent).
-- Run: lune run tests/test_monster_pacing.luau

script = {}

local roblox = require("@lune/roblox")
Vector3 = roblox.Vector3
Vector2 = roblox.Vector2
Color3 = roblox.Color3
CFrame = roblox.CFrame

local MonsterEncounterService = require("../src/gameplay_server/MonsterEncounterService")
local MonsterCatalog = require("../src/gameplay_shared/MonsterCatalog")
local VoyageRules = require("../src/gameplay_shared/VoyageRules")
local Rules = require("../src/gameplay_shared/MonsterEncounterRules")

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
local function finiteNumber(value)
	return type(value) == "number" and value == value and value ~= math.huge and value ~= -math.huge
end

-- Pure species pacing ----------------------------------------------------------
do
	local kraken = MonsterCatalog.Get("Kraken")
	local serpent = MonsterCatalog.Get("AbyssalSerpent")
	check(kraken ~= nil and serpent ~= nil, "catalog has both species")
	check(type(kraken.Objective) == "string" and kraken.Objective ~= "", "kraken has clear objective")
	check(type(serpent.Objective) == "string" and serpent.Objective ~= "", "serpent has clear objective")
	check(kraken.Objective ~= serpent.Objective, "objectives are species distinct")
	check(kraken.RetreatBehavior ~= serpent.RetreatBehavior, "retreat behavior is species distinct")
	check(type(kraken.CounterplayHint) == "string" and type(serpent.CounterplayHint) == "string", "counterplay hints authored")

	check(near(Rules.TelegraphDuration(kraken, true), 3.75), "kraken solo telegraph 1.25x")
	check(near(Rules.TelegraphDuration(serpent, true), 3.25), "serpent solo telegraph 1.25x")
	check(near(Rules.TelegraphDuration(kraken, false), 3.0), "kraken crew telegraph base")
	check(near(Rules.TelegraphDuration(serpent, false), 2.6), "serpent crew telegraph base")
	check(Rules.TelegraphDuration(serpent, false) < Rules.TelegraphDuration(kraken, false), "serpent winds up faster than kraken")

	check(near(Rules.CounterplaySeconds(kraken, true), 6.25), "kraken solo counterplay window")
	check(near(Rules.CounterplaySeconds(serpent, true), 5.625), "serpent solo counterplay window")
	check(Rules.CounterplaySeconds(kraken, false) >= Rules.MinCounterplaySeconds, "kraken counterplay floor")
	check(Rules.CounterplaySeconds(serpent, false) >= Rules.MinCounterplaySeconds, "serpent counterplay floor")
	check(Rules.CounterplaySeconds({ VulnerableSeconds = 0.2 }, false) == Rules.MinCounterplaySeconds, "tiny vulnerable window clamped to fair floor")

	check(near(Rules.ApproachDuration(kraken), 6.0), "kraken approach = interval - telegraph")
	check(near(Rules.ApproachDuration(serpent), 5.4), "serpent approach = interval - telegraph")
	check(Rules.ApproachDuration({ AttackInterval = 1.0, TelegraphSeconds = 1.0 }) == Rules.MinApproachSeconds, "approach floor enforced")
	check(near(Rules.RetreatDuration(kraken), 4.0), "retreat duration preserved")

	check(Rules.MaxAttackCycles(1) == 3, "solo max cycles 3")
	check(Rules.MaxAttackCycles(2) == 4, "duo max cycles 4")
	check(Rules.MaxAttackCycles(3) == 5, "trio max cycles capped 5")
	check(Rules.MaxAttackCycles(4) == 5, "full crew max cycles capped 5")
	check(Rules.MaxAttackCycles(nil) == 3, "nil crew safely defaults solo")

	check(near(Rules.AttackDamage(kraken, true), 16 * 0.8), "kraken solo attack damage scaled")
	check(near(Rules.AttackDamage(kraken, false), 16), "kraken crew attack damage base")
	check(near(Rules.AttackDamage(serpent, true), 14 * 0.8), "serpent solo attack damage scaled")

	local pod = Rules.Pacing(nil, true)
	for key, value in pairs(pod) do
		check(finiteNumber(value), "nil spec pacing finite: " .. key)
	end
end

-- Deterministic sides and variation --------------------------------------------
do
	local sideA = Rules.AttackSide(4242, 1)
	local sideB = Rules.AttackSide(4242, 1)
	check(sideA == sideB, "attack side deterministic for seed + index")
	check(sideA == "PORT" or sideA == "STARBOARD", "attack side is PORT or STARBOARD")
	check(Rules.AttackSide(4242, 2) == Rules.AttackSide(4242, 2), "second attack side deterministic")
	local seen = {}
	for seed = 1, 40 do
		for index = 1, 4 do
			local side = Rules.AttackSide(seed, index)
			check(side == "PORT" or side == "STARBOARD", "bounded side for seed " .. seed)
			seen[side] = true
		end
	end
	check(seen.PORT == true and seen.STARBOARD == true, "both sides occur across seeds")
	check(Rules.AttackSide(0 / 0, 0 / 0) == "PORT" or Rules.AttackSide(0 / 0, 0 / 0) == "STARBOARD", "NaN seed safe")
	check(Rules.AttackSide(math.huge, math.huge) == "PORT" or Rules.AttackSide(math.huge, math.huge) == "STARBOARD", "infinite seed safe")

	local clueA = Rules.ClueVariant("Kraken", 77, 1)
	local clueB = Rules.ClueVariant("Kraken", 77, 1)
	check(clueA.Id == clueB.Id and clueA.Title == clueB.Title, "species clue variant deterministic")
	local snakeClue = Rules.ClueVariant("AbyssalSerpent", 77, 1)
	check(type(snakeClue.Id) == "string" and type(snakeClue.Body) == "string", "serpent clue variant populated")
	local genericClue = Rules.ClueVariant(nil, 99, 1)
	check(type(genericClue.Id) == "string" and genericClue.Title ~= "", "generic pre-reveal clue variant")

	local appA = Rules.ApproachVariant("Kraken", 555, 1)
	local appB = Rules.ApproachVariant("Kraken", 555, 1)
	check(appA.Id == appB.Id and appA.RevealText == appB.RevealText, "approach variant deterministic")
	local serpentApp = Rules.ApproachVariant("AbyssalSerpent", 555, 1)
	check(type(serpentApp.Id) == "string" and type(serpentApp.RevealText) == "string", "serpent approach variant populated")

	local krakenWarn = Rules.TelegraphWarning("Kraken", MonsterCatalog.Get("Kraken"), "PORT", true)
	local serpentWarn = Rules.TelegraphWarning("AbyssalSerpent", MonsterCatalog.Get("AbyssalSerpent"), "STARBOARD", false)
	check(krakenWarn.Side == "PORT" and string.find(krakenWarn.Title, "PORT", 1, true) ~= nil, "kraken warning names side")
	check(serpentWarn.Side == "STARBOARD" and string.find(serpentWarn.Title, "STARBOARD", 1, true) ~= nil, "serpent warning names side")
	check(krakenWarn.Title ~= serpentWarn.Title, "telegraph titles species distinct")
	check(near(krakenWarn.TelegraphSeconds, 3.75), "warning exposes windup duration")
	check(type(krakenWarn.Counterplay) == "string" and krakenWarn.Counterplay ~= "", "warning exposes counterplay hint")
	check(type(krakenWarn.Objective) == "string" and krakenWarn.Objective ~= "", "warning exposes objective")
	local badSide = Rules.TelegraphWarning("Kraken", MonsterCatalog.Get("Kraken"), "LEFT", false)
	check(badSide.Side == "STARBOARD", "invalid side coerced to safe default")

	local vNotice = Rules.VulnerableNotice("Kraken", MonsterCatalog.Get("Kraken"), true)
	check(vNotice.Title == "Weak point exposed!", "vulnerable notice title preserved")
	check(not string.find(vNotice.Body, "serpent", 1, true), "kraken vulnerable copy not serpent copy")
	local vSerpent = Rules.VulnerableNotice("AbyssalSerpent", MonsterCatalog.Get("AbyssalSerpent"), false)
	check(string.find(vSerpent.Body, "serpent", 1, true) ~= nil, "serpent vulnerable copy species specific")

	local dCopy = Rules.OutcomeCopy("Kraken", MonsterCatalog.Get("Kraken"), "Defeated")
	check(dCopy.Title == "Monster defeated!" and dCopy.Outcome == "Defeated", "defeated outcome copy")
	local eCopy = Rules.OutcomeCopy("Kraken", MonsterCatalog.Get("Kraken"), "Escaped")
	check(eCopy.Title == "You escaped the monster" and eCopy.Outcome == "Escaped", "escaped outcome copy")
	local bogus = Rules.OutcomeCopy("Kraken", MonsterCatalog.Get("Kraken"), "Unknown")
	check(bogus.Outcome == "DrivenOff", "unknown outcome coerced to DrivenOff")
end

-- Service integration: deterministic timeline + analytics ----------------------
local function makeWorld(crewCount)
	local world = {
		Now = 1000,
		Elapsed = 0,
		Players = {},
		Sent = {},
		Logs = {},
		Damage = {},
		Counters = {},
		Debug = {},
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
	for i = 1, (crewCount or 1) do
		local player = {
			UserId = 900 + i,
			Name = "Crew" .. tostring(i),
			Online = true,
		}
		player.Character = {
			FindFirstChildOfClass = function(_char, className)
				if className == "Humanoid" then
					return { Health = 100 }
				end
				return nil
			end,
		}
		table.insert(world.Players, player)
	end
	world.ShipDamage = {
		TakeDamage = function(_self, amount, zoneId, severity)
			table.insert(world.Damage, { Amount = amount, ZoneId = zoneId, Severity = severity })
		end,
	}
	local ctx = {
		MonsterCatalog = MonsterCatalog,
		VoyageRules = VoyageRules,
		Voyage = {
			Phase = "ActiveVoyage",
			SessionId = "sess-pacing",
			GetElapsed = function()
				return world.Elapsed
			end,
			BeginMonsterEncounter = function() end,
			ResolveMonsterEncounter = function() end,
		},
		Remotes = remotes,
		ShipDamage = world.ShipDamage,
		Analytics = {
			Log = function(_player, name, value)
				table.insert(world.Logs, { Name = name, Value = value })
			end,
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
				return if player ~= nil and player.Online then "sess-pacing" else nil
			end,
		},
		Stations = {
			IsNearStation = function()
				return true
			end,
		},
		Progression = {
			AwardMonsterOutcome = function() return true end,
		},
		IsValidPlayer = function(player)
			return player ~= nil and player.Online == true
		end,
	}
	local svc = MonsterEncounterService.new(ctx)
	svc.Now = function()
		return world.Now
	end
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
	world.Ctx = ctx
	world.Svc = svc
	function world:Notices(kind)
		local out = {}
		for _, entry in ipairs(self.Sent) do
			if entry.Channel == "Notice" and (kind == nil or entry.Payload.Kind == kind) then
				table.insert(out, entry)
			end
		end
		return out
	end
	function world:LogsNamed(name)
		local out = {}
		for _, entry in ipairs(self.Logs) do
			if entry.Name == name then
				table.insert(out, entry)
			end
		end
		return out
	end
	return world
end

do
	local w = makeWorld(1)
	local svc = w.Svc
	svc:ResetForVoyage("sess-pacing", 12345)

	-- Clue is deterministic and logs FirstMonsterClue exactly once.
	svc:ForceClue()
	svc:ForceClue()
	check(#w:Notices("Clue") == 1, "clue notice delivered once")
	check(#w:LogsNamed("FirstMonsterClue") == 1, "FirstMonsterClue logged once")
	check(svc.Phase == "Foreshadowing", "clue enters foreshadowing")

	check(svc:ForceRevealNow("Kraken") == true, "kraken reveal succeeds")
	local reveal = w:Notices("Reveal")[1]
	check(reveal ~= nil and reveal.Payload.Objective ~= nil and reveal.Payload.Objective ~= "", "reveal notice carries objective")
	check(reveal ~= nil and type(reveal.Payload.Variant) == "string", "reveal notice carries deterministic variant")
	check(svc.Phase == "Approaching" and near(svc.PhaseDuration, 2.5), "reveal enters approaching 2.5s")
	check(w.Root.Attributes.TT_MonsterObjective == MonsterCatalog.Get("Kraken").Objective, "objective published to ship attribute")
	check(#w:LogsNamed("MajorEncounterStarted") == 1, "MajorEncounterStarted logged on reveal")
	check(w:LogsNamed("MajorEncounterStarted")[1].Value == 1, "solo crew band logged as 1")

	-- Approaching -> deterministic telegraph windup.
	svc:Step(0.1)
	check(svc.Phase == "Approaching", "still approaching before timer")
	w.Now += 2.5
	svc:Step(0.1)
	check(svc.Phase == "Attacking", "approach expires into telegraph")
	local expectedSide = Rules.AttackSide(svc.EncounterSeed, 1)
	check(near(svc.PhaseDuration, 3.75), "solo telegraph duration = 3.75s")
	check(svc.PendingSide == expectedSide, "attack side deterministic from encounter seed + index")
	local warnings = w:Notices("AttackWarning")
	local warning = warnings[#warnings]
	check(warning ~= nil, "attack warning notice sent")
	if warning ~= nil then
		check(warning.Payload.Side == expectedSide, "warning carries side")
		check(warning.Payload.AttackIndex == 1, "warning carries attack index")
		check(near(warning.Payload.TelegraphSeconds, 3.75), "warning carries windup duration")
		check(type(warning.Payload.Counterplay) == "string" and warning.Payload.Counterplay ~= "", "warning carries counterplay")
		check(warning.Payload.Objective == MonsterCatalog.Get("Kraken").Objective, "warning carries objective")
		check(string.find(warning.Payload.Title, expectedSide, 1, true) ~= nil, "warning title names attacked side")
	end
	local state = svc:_statePayload()
	check(state.WindupSeconds ~= nil and near(state.WindupSeconds, 3.75), "state payload exposes windup duration")
	check(state.CounterplaySeconds ~= nil and near(state.CounterplaySeconds, 6.25), "state payload exposes counterplay window")

	-- Telegraph -> attack lands exactly once at the end of windup.
	w.Now += 3.74
	svc:Step(0.1)
	check(svc.Phase == "Attacking", "no damage before telegraph completes")
	check(#w.Damage == 0, "no hull damage during windup")
	w.Now += 0.02
	svc:Step(0.1)
	check(svc.Phase == "VulnerableWindow", "telegraph expires into vulnerable window")
	check(#w.Damage == 1, "attack applies exactly one damage event")
	local hit = w.Damage[1]
	check(hit ~= nil and near(hit.Amount, 16 * 0.8), "solo attack damage uses solo multiplier")
	local expectedZone = if expectedSide == "PORT" then "MidPort" else "MidStarboard"
	check(hit ~= nil and hit.ZoneId == expectedZone, "damage zone matches telegraphed side")
	check(near(svc.PhaseDuration, 6.25), "vulnerable window length fair and scaled")
	local vuln = w:Notices("Vulnerable")[1]
	check(vuln ~= nil and vuln.Payload.CounterplaySeconds ~= nil and near(vuln.Payload.CounterplaySeconds, 6.25), "vulnerable notice exposes window seconds")

	-- Vulnerable -> next approach uses rules-derived approach duration.
	svc:Step(0.1)
	w.Now += 6.25
	svc:Step(0.1)
	check(svc.Phase == "Approaching", "vulnerable expiry returns to approaching")
	check(near(svc.PhaseDuration, 6.0), "next approach duration = interval - telegraph")

	-- Second telegraph uses deterministic index-2 side.
	w.Now += 6.0
	svc:Step(0.1)
	check(svc.Phase == "Attacking", "second approach enters telegraph")
	check(svc.AttackIndex == 2, "attack index increments")
	check(svc.PendingSide == Rules.AttackSide(svc.EncounterSeed, 2), "second side deterministic for index 2")

	-- Resolve outcome analytics code once.
	check(svc:ForceResolve("Defeated") == true, "force resolve defeated")
	local outcomes = w:LogsNamed("MajorEncounterOutcome")
	check(#outcomes == 1 and outcomes[1].Value == 1, "defeated outcome logged with code 1")
	check(#w:LogsNamed("MajorMonsterResolved") == 1, "existing MajorMonsterResolved retained")
	svc:ForceResolve("DrivenOff")
	check(#w:LogsNamed("MajorEncounterOutcome") == 1, "duplicate resolve does not double-log outcome")
	local resolved = w:Notices("Resolved")
	check(#resolved == 1 and resolved[1].Payload.Title == "Monster defeated!", "resolved notice uses outcome copy")

	-- Crew size changes pacing + analytics band.
	local w4 = makeWorld(4)
	local svc4 = w4.Svc
	svc4:ResetForVoyage("sess-pacing", 2222)
	svc4:ForceRevealNow("AbyssalSerpent")
	check(svc4.MaxAttackCycles == 5, "four-crew cycles capped at 5")
	check(w4:LogsNamed("MajorEncounterStarted")[1].Value == 4, "crew band 4 logged")
	svc4:Step(0.1)
	w4.Now += 2.5
	svc4:Step(0.1)
	check(svc4.Phase == "Attacking", "serpent reaches crew telegraph")
	check(near(svc4.PhaseDuration, 2.6), "crew serpent telegraph base 2.6s")
	check(svc4.PendingSide == Rules.AttackSide(svc4.EncounterSeed, 1), "serpent side deterministic")

	-- Alive-time escape still resolves and logs escaped code 3.
	local wEsc = makeWorld(1)
	local svcEsc = wEsc.Svc
	svcEsc:ResetForVoyage("sess-pacing", 333)
	svcEsc:ForceRevealNow("AbyssalSerpent")
	svcEsc:ForceResolve("Escaped")
	local escLogs = wEsc:LogsNamed("MajorEncounterOutcome")
	check(#escLogs == 1 and escLogs[1].Value == 3, "escaped outcome code 3")
end

print(string.format("test_monster_pacing: %d passed, %d failed", passed, failed))
if failed > 0 then
	error(string.format("%d monster pacing checks failed", failed))
end
