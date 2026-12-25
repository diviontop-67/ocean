-- Server-side integration validation for Broken Fleet trap actions, bait
-- reservation/rollback, route restraint, cleanup and counters.
-- Run: C:/Users/divya/.rokit/tool-storage/lune-org/lune/0.11.0/lune.exe run tests/test_trap_server.luau

script = {}

local roblox = require("@lune/roblox")
Vector3 = roblox.Vector3
Vector2 = roblox.Vector2
Color3 = roblox.Color3
CFrame = roblox.CFrame

local MonsterEncounterService = require("../src/gameplay_server/MonsterEncounterService")
local MonsterCatalog = require("../src/gameplay_shared/MonsterCatalog")
local VoyageRules = require("../src/gameplay_shared/VoyageRules")
local POICatalog = require("../src/gameplay_shared/POICatalog")
local TrapRules = require("../src/gameplay_shared/BrokenFleetTrapRules")
local ProfileSchema = require("../src/gameplay_shared/ProfileSchema")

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

-- Pure route helper ------------------------------------------------------------
do
	local route = {
		A = Vector3.new(0, 0, 0),
		B = Vector3.new(10, 0, 10),
		Center = Vector3.new(10, 0, 30),
	}
	local p0 = MonsterEncounterService.EvaluateTrapRoute(route, 0)
	check(p0 ~= nil and (p0 - route.A).Magnitude < 1e-5, "route starts at approach A")
	local pHalf = MonsterEncounterService.EvaluateTrapRoute(route, 0.5)
	check(pHalf ~= nil and (pHalf - route.B).Magnitude < 1e-5, "route mid at approach B")
	local p1 = MonsterEncounterService.EvaluateTrapRoute(route, 1)
	check(p1 ~= nil and (p1 - route.Center).Magnitude < 1e-5, "route ends at trap center")
	local pQuarter = MonsterEncounterService.EvaluateTrapRoute(route, 0.25)
	local pMidAB = route.A:Lerp(route.B, 0.5)
	check(pQuarter ~= nil and (pQuarter - pMidAB).Magnitude < 1e-5, "eased quarter point between A and B")
	check(MonsterEncounterService.EvaluateTrapRoute(nil, 0.5) == nil, "nil route safe")
end

-- Minimal fake inventory + fake world -----------------------------------------
local function makeWorld(config)
	local cfg = config or {}
	local world
	world = {
		Now = 1000,
		Elapsed = 0,
		Players = {},
		Sent = {},
		Counters = {},
		Debug = {},
		Raw = {},
		Returned = {},
		Awards = {},
		Specimens = {},
		AwardCalls = 0,
		CanUseTrap = true,
		AccessDeniedReason = "NotInRange",
		AccessCalls = 0,
		CanUseTrapAction = function(_self, _player, action)
			world.AccessCalls += 1
			if not world.CanUseTrap then
				return false, world.AccessDeniedReason, { AtHelm = false, NearTrapMarker = false }
			end
			return true, "Ok", { AtHelm = true, NearTrapMarker = false, Action = action }
		end,
	}
	local root = {
		Position = Vector3.new(150, 2, 110),
		CFrame = CFrame.new(150, 2, 110),
		Attributes = {},
	}
	function root:SetAttribute(k, v)
		self.Attributes[k] = v
	end
	function root:GetAttribute(k)
		return self.Attributes[k]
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
		BrokenFleetTrapState = {
			FireClient = function(_self, player, payload)
				table.insert(world.Sent, { Channel = "TrapState", Player = player, Payload = payload })
			end,
		},
		BrokenFleetTrapResult = {
			FireClient = function(_self, player, payload)
				table.insert(world.Sent, { Channel = "TrapResult", Player = player, Payload = payload })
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
					return { Health = world.HumanoidHealth or 100 }
				end
				return nil
			end,
		}
		table.insert(self.Players, player)
		return player
	end
	function world:TrapResults(player)
		local out = {}
		for _, entry in ipairs(self.Sent) do
			if entry.Channel == "TrapResult" and (player == nil or entry.Player == player) then
				table.insert(out, entry.Payload)
			end
		end
		return out
	end
	function world:LastTrapResult(player)
		local list = self:TrapResults(player)
		return list[#list]
	end

	local inventory = {
		GetRawFish = function(_self, player)
			local list = world.Raw[player] or {}
			local out = {}
			for _, entry in ipairs(list) do
				table.insert(out, table.clone(entry))
			end
			return out
		end,
		FindRawFish = function(_self, player, itemId)
			for i, entry in ipairs(world.Raw[player] or {}) do
				if entry.ItemId == itemId then
					return table.clone(entry), i
				end
			end
			return nil, nil
		end,
		ReserveRawFish = function(_self, player, itemId)
			local list = world.Raw[player] or {}
			for i, entry in ipairs(list) do
				if entry.ItemId == itemId then
					table.remove(list, i)
					return table.clone(entry)
				end
			end
			return nil
		end,
		ReturnRawFish = function(_self, player, reserved)
			local list = world.Raw[player]
			if list == nil then
				list = {}
				world.Raw[player] = list
			end
			table.insert(list, table.clone(reserved))
			table.insert(world.Returned, { Player = player, Item = reserved })
			return true
		end,
	}
	local progression = {
		AwardMonsterOutcome = function(_self, player, monsterId, outcome, rewards)
			table.insert(world.Awards, { Player = player, MonsterId = monsterId, Outcome = outcome })
			return true
		end,
		AwardTrapSpecimen = function(_self, player, monsterId, bonusMarks)
			world.AwardCalls += 1
			table.insert(world.Specimens, { Player = player, MonsterId = monsterId, Bonus = bonusMarks })
			return true, math.clamp(tonumber(bonusMarks) or 10, 0, 50)
		end,
	}
	local ctx = {
		MonsterCatalog = MonsterCatalog,
		VoyageRules = VoyageRules,
		POICatalog = POICatalog,
		BrokenFleetTrapRules = TrapRules,
		Inventory = cfg.NoInventory and nil or inventory,
		Voyage = {
			Phase = "ActiveVoyage",
			SessionId = "sess-trap",
			GetElapsed = function()
				return world.Elapsed
			end,
			BeginMonsterEncounter = function(self)
				self.Phase = "MonsterEncounter"
			end,
			ResolveMonsterEncounter = function(self)
				self.Phase = "ActiveVoyage"
			end,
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
				return world.Counters[name]
			end,
			getPlayerSessionId = function(player)
				if player ~= nil and player.Online and (player.SessionId == nil or player.SessionId == "sess-trap") then
					return "sess-trap"
				end
				return nil
			end,
		},
		Stations = cfg.NoStations and nil or {
			CanUseTrapAction = function(_self, player, action)
				return world.CanUseTrapAction(world, player, action)
			end,
		},
		Progression = progression,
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
	world.Inventory = inventory
	return world
end

local function stepSvc(world, dt, count)
	for _ = 1, (count or 1) do
		world.Now += dt
		world.Svc:Step(dt)
	end
end

local function addFish(world, player, itemId)
	world.Raw[player] = world.Raw[player] or {}
	table.insert(world.Raw[player], {
		ItemId = itemId,
		SpeciesId = "Herring",
		DisplayName = "Herring",
		Rarity = "Common",
		Category = "RawFish",
	})
end

-- 1. Availability, helm validation, non-crew, bait reserve/rollback ------------
do
	local world = makeWorld()
	local p1 = world:AddPlayer(101, "Avery")
	local p2 = world:AddPlayer(102, "Blake")
	p2.SessionId = "sess-other"
	local svc = world.Svc
	svc:ResetForVoyage("sess-trap", 12345)
	check(svc.TrapState ~= nil and svc.TrapState.State == "Unavailable", "trap starts unavailable")
	check(svc.TrapState.SessionId == "sess-trap", "trap binds session id")

	-- Far ship: unavailable.
	world.Root.Position = Vector3.new(0, 0, 0)
	stepSvc(world, 0.1)
	check(svc.TrapState.State == "Unavailable", "trap unavailable far from Broken Fleet")
	local okFar, reasonFar = svc:TrapAction(p1, "DeployLure")
	check(not okFar and reasonFar == "NotNearBrokenFleet", "deploy rejected far from Broken Fleet: " .. tostring(reasonFar))

	-- Near Broken Fleet + clue in progress -> Ready.
	world.Root.Position = Vector3.new(150, 2, 110)
	svc:ForceClue()
	stepSvc(world, 0.3)
	check(svc.TrapState.State == "Ready", "trap Ready during clue near Broken Fleet, got " .. tostring(svc.TrapState.State))
	check(world.Root:GetAttribute("TrapState") == "Ready", "TrapState attribute published")
	check(world.Root:GetAttribute("TrapRouteActive") == false, "TrapRouteActive false while Ready")

	-- Non-crew rejected before inventory use.
	local okNonCrew, reasonNonCrew = svc:TrapAction(p2, "DeployLure")
	check(not okNonCrew and reasonNonCrew == "NotCrew", "non-crew rejected: " .. tostring(reasonNonCrew))

	-- Access denied by station/helm check.
	world.CanUseTrap = false
	local okDenied, reasonDenied = svc:TrapAction(p1, "DeployLure")
	check(not okDenied and reasonDenied == "NotInRange", "helm/marker denial surfaced: " .. tostring(reasonDenied))
	world.CanUseTrap = true

	-- Invalid bait id while owning raw fish -> no emergency lure, no consumption.
	addFish(world, p1, "fish_1_1")
	world.Now += 1
	local okBadBait, reasonBadBait = svc:TrapAction(p1, "DeployLure", { BaitItemId = "fish_bogus" })
	check(not okBadBait and reasonBadBait == "NoBait", "invalid explicit bait rejected: " .. tostring(reasonBadBait))
	check(#(world.Raw[p1] or {}) == 1, "invalid bait leaves raw fish untouched")

	-- Valid bait consumes exactly one fish.
	world.Now += 1
	local okDeploy, reasonDeploy = svc:TrapAction(p1, "DeployLure", { BaitItemId = "fish_1_1" })
	check(okDeploy and reasonDeploy == "Ok", "lure deployed with valid raw fish: " .. tostring(reasonDeploy))
	check(#(world.Raw[p1] or {}) == 0, "lure consumed exactly one raw fish")
	check(svc.TrapState.State == "LureDeployed" and svc.TrapState.LureBaitItemId == "fish_1_1", "trap LureDeployed with bait id")
	local lastRes = world:LastTrapResult(p1)
	check(lastRes ~= nil and lastRes.Success == true and lastRes.Action == "DeployLure" and lastRes.State == "LureDeployed", "trap result payload on deploy")

	-- Retry deploy with another fish: rule rejects, reserved fish rolled back.
	addFish(world, p1, "fish_1_2")
	world.Now += 1
	local okRetry, reasonRetry = svc:TrapAction(p1, "DeployLure", { BaitItemId = "fish_1_2" })
	check(not okRetry and reasonRetry == "InvalidState", "retry deploy rejected: " .. tostring(reasonRetry))
	check(#(world.Raw[p1] or {}) == 1 and (#world.Returned == 1), "reserved bait rolled back on rule failure")
	check(svc.TrapState.LureBaitItemId == "fish_1_1", "lure bait id not overwritten by rejected retry")

	-- Client progress/state fields in payload are ignored; trap action still uses rules.
	world.Now += 1
	check(svc:TrapAction(p1, "DeleteEverything", { TensionProgress = 100, Success = true }) == false, "unknown action rejected")

	-- Lure expiry fails trap and releases ready cooldown later.
	world.Now += TrapRules.LureDurationSeconds + 1
	stepSvc(world, 0.1)
	check(svc.TrapState.State == "Failed" and svc.TrapState.FailureReason == "LureExpired", "lure expiry fails trap: " .. tostring(svc.TrapState.State) .. "/" .. tostring(svc.TrapState.FailureReason))
	check(world.Counters.QA_TrapFailures ~= nil and world.Counters.QA_TrapFailures >= 1, "QA_TrapFailures incremented")
	check(world.Counters.QA_TrapAttempts ~= nil and world.Counters.QA_TrapAttempts >= 1, "QA_TrapAttempts incremented")
	check(world.Counters.QA_TrapSuccesses ~= nil and world.Counters.QA_TrapSuccesses >= 1, "QA_TrapSuccesses incremented")

	-- Emergency lure allowed when the player has zero raw fish (consumes nothing).
	stepSvc(world, 2, 40) -- through terminal + cooldown + Ready
	check(svc.TrapState.State == "Ready", "trap returns to Ready after cooldown, got " .. tostring(svc.TrapState.State))
	world.Raw[p1] = {}
	world.Now += 1
	local okEmergency = svc:TrapAction(p1, "DeployLure")
	check(okEmergency and svc.TrapState.State == "LureDeployed", "emergency lure deploy with no raw fish")
	check(svc.TrapState.EmergencyLure == true and svc.TrapState.LureBaitItemId == nil, "emergency lure flagged non-consuming")
	check(#(world.Raw[p1] or {}) == 0 and #world.Returned == 1, "emergency lure consumed nothing")
end

-- 2. Full Kraken trap flow: path -> chain -> tension -> restrained -> specimen --
do
	local world = makeWorld()
	local p1 = world:AddPlayer(201, "Emery")
	local svc = world.Svc
	svc:ResetForVoyage("sess-trap", 555)
	svc:ForceClue()
	stepSvc(world, 0.2)
	addFish(world, p1, "fish_201_1")
	check(svc:TrapAction(p1, "DeployLure") == true, "flow: lure deployed")
	check(svc:ForceRevealNow("Kraken") == true, "flow: kraken revealed")
	stepSvc(world, 0.2)
	check(svc.TrapState.State == "MonsterApproaching", "flow: lure redirects active monster, got " .. tostring(svc.TrapState.State))
	check(world.Root:GetAttribute("TrapRouteActive") == true, "flow: TrapRouteActive true while approaching")
	local posEarly = world.Root:GetAttribute("TrapMonsterPosition")
	check(typeof(posEarly) == "Vector3", "flow: TrapMonsterPosition published")
	local route = svc:_getTrapRoute()
	check(route ~= nil and typeof(route.Center) == "Vector3", "flow: route from POICatalog fallback")
	-- Advance along deterministic approach (5s) but check intermediate point.
	stepSvc(world, 2.0)
	check(svc.TrapState.State == "MonsterApproaching", "flow: still approaching mid route")
	local posMid = world.Root:GetAttribute("TrapMonsterPosition")
	check(typeof(posMid) == "Vector3" and (posMid - posEarly).Magnitude > 1, "flow: monster position follows route")
	-- Encounter attack cycle suppressed: still phase Approaching (not Attacking) even though 2.5s passed.
	check(svc.Phase == "Approaching", "flow: normal attack cycle frozen during trap, phase=" .. tostring(svc.Phase))

	stepSvc(world, 3.2)
	check(svc.TrapState.State == "TrapWindow", "flow: monster reaches trap window, got " .. tostring(svc.TrapState.State))
	check(world.Root:GetAttribute("TrapMonsterPosition") ~= nil, "flow: monster position still tracked at center")

	-- Raise both chains sequentially (solo helm), with cooldown spacing.
	world.Now += 1
	check(svc:TrapAction(p1, "RaisePortChain") == true, "flow: raise port chain")
	world.Now += 1
	check(svc:TrapAction(p1, "RaiseStarboardChain") == true, "flow: raise starboard chain")
	check(svc.TrapState.State == "Tensioning" and svc.TrapState.PortChainReady and svc.TrapState.StarboardChainReady, "flow: both chains -> Tensioning")
	check(world.Root:GetAttribute("TrapPortChainReady") == true and world.Root:GetAttribute("TrapStarboardChainReady") == true, "flow: chain attrs published")

	-- Tension cannot be set by client payload.
	world.Now += 1
	check(svc:TrapAction(p1, "WinchTensionStart", { TensionProgress = 100, State = "Restrained", Hit = true }) == true, "flow: winch start")
	check(svc.TrapState.TensionProgress == 0, "flow: client progress ignored")
	-- Tend winch: 10/s -> 80 threshold in 8s.
	for _ = 1, 75 do
		stepSvc(world, 0.1)
	end
	check(svc.TrapState.State == "Tensioning" or svc.TrapState.State == "Restrained", "flow: tension building")
	stepSvc(world, 1.0)
	check(svc.TrapState.State == "Restrained", "flow: tension reaches hold threshold -> Restrained, got " .. tostring(svc.TrapState.State) .. " tension=" .. tostring(svc.TrapState.TensionProgress))
	check(world.Root:GetAttribute("TrapWeakPointPosition") ~= nil, "flow: TrapWeakPointPosition published while restrained")
	check(svc:_isTrapHolding() == true, "flow: trap holds monster while restrained")

	-- Disconnect cleanup while operating: operators already cleared on Restrained, so test in Tensioning handled in block 3.
	stepSvc(world, 1.1)
	check(svc.TrapState.State == "SpecimenWindow", "flow: Restrained -> SpecimenWindow, got " .. tostring(svc.TrapState.State))
	check(world.Counters.QA_TrapSuccesses >= 4, "flow: successes counted")

	-- Collect specimen once -> award once + DrivenOff resolution.
	world.Now += 1
	local okSpec, reasonSpec = svc:TrapAction(p1, "CollectSpecimen")
	check(okSpec and reasonSpec == "Ok", "flow: collect specimen ok: " .. tostring(reasonSpec))
	check(world.AwardCalls == 1 and #world.Specimens == 1, "flow: AwardTrapSpecimen called once per crew")
	check(world.Specimens[1].MonsterId == "Kraken" and world.Specimens[1].Bonus == 10, "flow: specimen awarded for Kraken with bounded bonus")
	check(svc.Active == false and svc.LastOutcome == "DrivenOff", "flow: encounter resolved DrivenOff")
	check(svc.TrapState.State == "Resolved" and svc.TrapState.TrapUsedThisVoyage == true and svc.TrapState.SpecimenCollected == true, "flow: trap Resolved + used this voyage")
	check(#world.Awards == 1 and world.Awards[1].Outcome == "DrivenOff", "flow: existing DrivenOff reward path preserved once")
	check(world.Root:GetAttribute("TrapRouteActive") == false, "flow: route inactive after resolve")
	-- Re-collect rejected (state terminal / already collected).
	world.Now += 1
	local okAgain = svc:TrapAction(p1, "CollectSpecimen")
	check(okAgain == false and world.AwardCalls == 1, "flow: repeat CollectSpecimen rejected without second award")

	-- Cooldown -> Unavailable because used this voyage; lure cannot be redeployed.
	stepSvc(world, 1.0, 80)
	check(svc.TrapState.State == "Unavailable" and svc.TrapState.FailureReason == "TrapUsedThisVoyage", "flow: used trap -> Unavailable, got " .. tostring(svc.TrapState.State))
	world.Now += 1
	local okReuse, reasonReuse = svc:TrapAction(p1, "DeployLure")
	check(not okReuse and reasonReuse == "TrapUsedThisVoyage", "flow: cannot reuse trap same voyage: " .. tostring(reasonReuse))
end

-- 3. Solo serpent flow path, disconnect cleanup, release, only one specimen ----
do
	local world = makeWorld()
	local p1 = world:AddPlayer(301, "Finley")
	local p2 = world:AddPlayer(302, "Gale")
	local svc = world.Svc
	svc:ResetForVoyage("sess-trap", 777)
	stepSvc(world, 0.2)
	check(svc.TrapState.State == "Unavailable", "serpent: no clue/encounter -> unavailable")
	check(svc:ForceRevealNow("AbyssalSerpent") == true, "serpent: revealed")
	stepSvc(world, 0.2)
	check(svc.TrapState.State == "Ready", "serpent: active encounter near Broken Fleet -> Ready, got " .. tostring(svc.TrapState.State))
	addFish(world, p1, "fish_301_1")
	check(svc:TrapAction(p1, "DeployLure") == true, "serpent: lure deployed during active encounter")
	stepSvc(world, 0.2)
	check(svc.TrapState.State == "MonsterApproaching", "serpent: approaching, got " .. tostring(svc.TrapState.State))
	stepSvc(world, 5.2)
	check(svc.TrapState.State == "TrapWindow", "serpent: trap window, got " .. tostring(svc.TrapState.State))
	world.Now += 1
	check(svc:TrapAction(p1, "RaiseStarboardChain") == true, "serpent: starboard chain first")
	check(svc.TrapState.State == "StarboardChainRaised" and svc.TrapState.PortChainReady == false, "serpent: partial chain state")
	world.Now += 1
	check(svc:TrapAction(p1, "RaisePortChain") == true, "serpent: port chain second")
	check(svc.TrapState.State == "Tensioning", "serpent: both chains -> Tensioning")
	world.Now += 1
	check(svc:TrapAction(p1, "WinchTensionStart") == true, "serpent: p1 winch start")
	world.Now += 0.1
	check(svc:TrapAction(p2, "WinchTensionStart") == true, "serpent: p2 winch start")
	check(svc.TrapRules.countOperators(svc.TrapState) == 2, "serpent: two operators counted")
	check(svc.TrapAction(p1, "WinchTensionStart") == false, "serpent: duplicate operator rejected")
	-- Disconnect while operating.
	svc:RemovePlayer(p1)
	check(svc.TrapState.WinchOperators[tostring(p1.UserId)] == nil, "serpent: disconnected operator removed")
	check(world.Counters.QA_TrapDisconnectCleanup == 1, "serpent: disconnect cleanup counter")
	check(svc.TrapRules.countOperators(svc.TrapState) == 1, "serpent: remaining operator counted")

	-- Release trap resumes normal encounter.
	world.Now += 1
	local okRelease = svc:TrapAction(p2, "ReleaseTrap")
	check(okRelease and svc.TrapState.State == "Escaped" and svc.TrapState.FailureReason == "ReleasedByCrew", "serpent: ReleaseTrap -> Escaped")
	check(svc.Active == true and svc.Phase ~= "Resolved", "serpent: encounter stays active after release")
	check(svc:_isTrapHolding() == false, "serpent: route no longer holds monster")
	check(#world.Specimens == 0, "serpent: no specimen awarded on release")
	-- Normal encounter can resolve afterwards (one DrivenOff award per crew member).
	check(svc:ForceResolve("DrivenOff") == true, "serpent: normal resolve still works")
	local driveOffs = 0
	for _, award in ipairs(world.Awards) do
		if award.Outcome == "DrivenOff" then
			driveOffs += 1
		end
	end
	check(driveOffs == 2 and #world.Awards == 2, "serpent: single normal award per crew member")
end

-- 4. Failed trap resumes normal attack cycle; ship left area; monster resolved --
do
	local world = makeWorld()
	local p1 = world:AddPlayer(401, "Harper")
	local svc = world.Svc
	svc:ResetForVoyage("sess-trap", 888)
	svc:ForceRevealNow("Kraken")
	stepSvc(world, 0.2)
	addFish(world, p1, "fish_401_1")
	check(svc:TrapAction(p1, "DeployLure") == true, "fail: lure deployed")
	stepSvc(world, 0.2)
	check(svc.TrapState.State == "MonsterApproaching", "fail: approaching")
	-- Ship leaves Broken Fleet radius before monster reaches trap.
	world.Root.Position = Vector3.new(0, 0, 0)
	stepSvc(world, 0.2)
	check(svc.TrapState.State == "Failed" and svc.TrapState.FailureReason == "ShipLeftArea", "fail: ship left area fails trap: " .. tostring(svc.TrapState.State) .. "/" .. tostring(svc.TrapState.FailureReason))
	check(svc:_isTrapHolding() == false, "fail: monster returns to normal behaviour")
	-- Normal attack cycle resumes: advance past Approaching.
	stepSvc(world, 3.0)
	check(svc.Phase == "Attacking", "fail: normal attack cycle resumes after trap fails, phase=" .. tostring(svc.Phase))
	check(world.Root:GetAttribute("TrapRouteActive") == false, "fail: route active attr cleared")

	-- Reset and test monster resolved while trap active.
	svc:ResetForVoyage("sess-trap", 889)
	world.Root.Position = Vector3.new(150, 2, 110)
	stepSvc(world, 0.2)
	svc:ForceRevealNow("Kraken")
	stepSvc(world, 0.2)
	addFish(world, p1, "fish_401_2")
	world.Now += 1
	check(svc:TrapAction(p1, "DeployLure") == true, "resolved: lure deployed")
	stepSvc(world, 0.2)
	check(svc.TrapState.State == "MonsterApproaching", "resolved: approaching")
	svc:ForceResolve("Defeated")
	check(svc.Active == false and svc.TrapState.State == "Failed" and svc.TrapState.FailureReason == "MonsterResolved", "resolved: trap cleaned when monster resolved: " .. tostring(svc.TrapState.State) .. "/" .. tostring(svc.TrapState.FailureReason))
	check(svc:_isTrapHolding() == false, "resolved: holding cleared")

	-- Aborted voyage phase cleans trap and proxy.
	svc:ResetForVoyage("sess-trap", 890)
	stepSvc(world, 0.2)
	svc:ForceRevealNow("Kraken")
	stepSvc(world, 0.2)
	addFish(world, p1, "fish_401_3")
	world.Now += 1
	check(svc:TrapAction(p1, "DeployLure") == true, "aborted: lure deployed")
	stepSvc(world, 0.2)
	world.Ctx.Voyage.Phase = "Aborted"
	stepSvc(world, 0.1)
	check(svc.TrapState.State == "Failed" and svc.TrapState.FailureReason == "Aborted", "aborted: trap failed/cleaned: " .. tostring(svc.TrapState.State) .. "/" .. tostring(svc.TrapState.FailureReason))
	check(svc.Active == false, "aborted: encounter deactivated")
end

-- 5. ProfileSchema + bounded specimen fields ----------------------------------
do
	local profile = ProfileSchema.Reconcile({ Marks = 5 })
	check(profile.SpecimensCollected == 0 and type(profile.TrapSpecimen) == "table", "profile default specimen fields")
	check(profile.LifetimeStats.TrapSpecimens == 0, "profile default TrapSpecimens stat")
	profile.SpecimensCollected = 42
	profile.TrapSpecimen.Kraken = { Count = 2, LastCollectedAt = 123 }
	local again = ProfileSchema.Reconcile(profile)
	check(again.SpecimensCollected == 42 and again.TrapSpecimen.Kraken.Count == 2 and again.TrapSpecimen.Kraken.LastCollectedAt == 123, "profile reconcile preserves specimen fields")
	local dirty = ProfileSchema.Reconcile({ SpecimensCollected = -5, TrapSpecimen = { Kraken = { Count = -2 } } })
	check(dirty.SpecimensCollected == 0 and dirty.TrapSpecimen.Kraken.Count == 0, "profile reconcile clamps negative specimen values")
end

print(string.format("test_trap_server: %d passed, %d failed", passed, failed))
if failed > 0 then
	error(string.format("%d trap server checks failed", failed))
end
