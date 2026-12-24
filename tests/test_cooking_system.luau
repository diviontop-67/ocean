-- Lune validation for the 30-second shared cooker contract.
-- Run: C:/Users/divya/.rokit/tool-storage/lune-org/lune/0.11.0/lune.exe run tests/test_cooking_system.luau

script = {}

local InventoryService = require("../src/gameplay_server/InventoryService")
local CookingService = require("../src/gameplay_server/CookingService")
local CookingRules = require("../src/gameplay_shared/CookingRules")
local HungerRules = require("../src/gameplay_shared/HungerRules")

local passed, failed = 0, 0
local function check(cond, msg)
	if cond then
		passed += 1
	else
		failed += 1
		print("FAIL: " .. msg)
	end
end

local function makeEvent()
	local event = { Handlers = {} }
	function event:Connect(fn)
		table.insert(self.Handlers, fn)
		return {
			Disconnect = function()
				self.Disconnected = true
			end,
		}
	end
	function event:Fire(...)
		for _, fn in ipairs(self.Handlers) do
			fn(...)
		end
	end
	return event
end

local function newWorld(config)
	config = config or {}
	local world = {
		Clock = 1000,
		Jobs = {},
		Players = {},
		Sent = {},
		EatSent = {},
		InventorySent = {},
		HungerValue = 20,
	}

	local cookingRemote = {
		FireClient = function(_self, player, payload)
			table.insert(world.Sent, { Player = player, Payload = payload })
		end,
	}
	local eatRemote = {
		FireClient = function(_self, player, payload)
			table.insert(world.EatSent, { Player = player, Payload = payload })
		end,
	}
	local inventoryRemote = {
		FireClient = function(_self, player, summary)
			table.insert(world.InventorySent, { Player = player, Payload = summary })
		end,
	}
	local remotes = {
		CookingState = cookingRemote,
		EatResult = eatRemote,
		InventoryUpdate = inventoryRemote,
		RequestCookFish = { OnServerEvent = makeEvent() },
		RequestClaimCookedFish = { OnServerEvent = makeEvent() },
		RequestCookingState = { OnServerEvent = makeEvent() },
		RequestEatFish = { OnServerEvent = makeEvent() },
	}

	function world:AddPlayer(userId, name, near)
		local player = {
			UserId = userId,
			Name = name,
			Online = true,
			NearCooker = near ~= false,
			Parent = nil,
			Attributes = {},
		}
		function player:SetAttribute(key, value)
			self.Attributes[key] = value
		end
		table.insert(self.Players, player)
		return player
	end

	local ctx = {
		CookingRules = CookingRules,
		HungerRules = HungerRules,
		Voyage = { Phase = config.Phase or "ActiveVoyage", SessionId = "test-session" },
		Remotes = remotes,
		Progression = {
			Marked = {},
			MarkFishCooked = function(self, player)
				self.Marked[player.UserId] = (self.Marked[player.UserId] or 0) + 1
			end,
		},
		Hunger = {
			Get = function(_self, _player)
				return world.HungerValue
			end,
			RestoreForRarity = function(_self, _player, rarity)
				world.HungerValue = math.min(100, world.HungerValue + HungerRules.GetRarityRestore(rarity))
				return world.HungerValue
			end,
		},
	}
	world.Ctx = ctx
	world.Inventory = InventoryService.new(ctx)
	ctx.Inventory = world.Inventory

	local opts = {
		now = function()
			return world.Clock
		end,
		schedule = function(delay, callback)
			table.insert(world.Jobs, {
				At = world.Clock + delay,
				Fn = callback,
				Ran = false,
			})
		end,
		isValidPlayer = function(player)
			return player ~= nil and player.Online == true
		end,
		isNearCooker = function(player)
			return player ~= nil and player.NearCooker == true
		end,
		getCrewPlayers = function()
			local crew = {}
			for _, player in ipairs(world.Players) do
				if player.Online then
					table.insert(crew, player)
				end
			end
			return crew
		end,
	}
	world.Opts = opts
	world.Service = CookingService.new(ctx, opts)

	function world:AddRaw(player, itemId, species, rarity, weight)
		self.Inventory:ReturnRawFish(player, {
			ItemId = itemId,
			CatchId = "catch_" .. tostring(itemId),
			SpeciesId = species or "Herring",
			DisplayName = species or "Herring",
			Rarity = rarity or "Common",
			WeightKg = weight or 1.5,
		})
	end

	function world:RawCount(player)
		local raw = self.Inventory:GetRawFish(player)
		return #raw
	end

	function world:CookedCount(player)
		local cooked = self.Inventory:GetCookedFish(player)
		return #cooked
	end

	function world:RunDue()
		local guard = 0
		while guard < 1000 do
			guard += 1
			local nextJob = nil
			for _, job in ipairs(self.Jobs) do
				if not job.Ran and job.At <= self.Clock then
					if nextJob == nil or job.At < nextJob.At then
						nextJob = job
					end
				end
			end
			if nextJob == nil then
				break
			end
			nextJob.Ran = true
			nextJob.Fn()
		end
	end

	function world:Advance(seconds, runTimers)
		self.Clock += seconds
		if runTimers then
			self:RunDue()
		end
	end

	function world:SentTo(player)
		local out = {}
		for _, entry in ipairs(self.Sent) do
			if entry.Player == player then
				table.insert(out, entry.Payload)
			end
		end
		return out
	end

	function world:CountSent(player)
		local count = 0
		for _, entry in ipairs(self.Sent) do
			if entry.Player == player then
				count += 1
			end
		end
		return count
	end

	function world:LastSent(player)
		for i = #self.Sent, 1, -1 do
			local entry = self.Sent[i]
			if entry.Player == player then
				return entry.Payload
			end
		end
		return nil
	end

	function world:CountEvent(name, player)
		local count = 0
		for _, entry in ipairs(self.Sent) do
			if entry.Payload.Event == name and (player == nil or entry.Player == player) then
				count += 1
			end
		end
		return count
	end

	return world
end

-- Pure rules -------------------------------------------------------------------
check(CookingRules.CookSeconds == 30, "rules: cook seconds is 30")
check(CookingRules.GraceSeconds == 180, "rules: absent-owner grace is 180s")
check(CookingRules.StationId == "GalleyCooker", "rules: station id")
check(CookingRules.IsActivePhase("ActiveVoyage") and CookingRules.IsActivePhase("MonsterEncounter"), "rules: active phases accepted")
check(not CookingRules.IsActivePhase("TunnelPreparation") and not CookingRules.IsActivePhase("Debrief") and not CookingRules.IsActivePhase(nil), "rules: inactive phases rejected")
check(CookingRules.IsReady(30, 30) and not CookingRules.IsReady(29.99, 30), "rules: ready boundary")
check(CookingRules.IsGraceElapsed(210, 30) and not CookingRules.IsGraceElapsed(209.99, 30), "rules: grace boundary")

-- Placement reserves exactly one raw fish --------------------------------------
do
	local w = newWorld()
	local p = w:AddPlayer(101, "Avery", true)
	w:AddRaw(p, "raw_1", "Tuna", "Rare", 4.2)
	w:AddRaw(p, "raw_2", "Herring", "Common", 1.1)
	check(w.Inventory:FindRawFish(p, "raw_1") ~= nil, "setup: raw_1 exists")
	local ok = w.Service:RequestCook(p, "raw_1")
	check(ok == true, "valid placement accepted")
	check(w:RawCount(p) == 1, "placement reserves exactly one raw fish")
	check(w.Inventory:FindRawFish(p, "raw_1") == nil and w.Inventory:FindRawFish(p, "raw_2") ~= nil, "reserved raw_1 removed, raw_2 kept")
	check(w:CookedCount(p) == 0, "placement grants no cooked fish")
	local snap = w.Service:GetSnapshot()
	check(snap.State == "Cooking", "placement snapshot state cooking")
	check(snap.StationId == "GalleyCooker", "snapshot station id")
	check(snap.CookOwner == 101 and snap.CookOwnerName == "Avery", "snapshot owner fields")
	check(snap.SpeciesId == "Tuna" and snap.DisplayName == "Tuna" and snap.FishRarity == "Rare" and snap.WeightKg == 4.2, "snapshot fish fields")
	check(snap.StartedAt == 1000 and snap.FinishAt == 1030 and snap.CookSeconds == 30, "placement starts a 30s window")
	check(snap.Revision == 1, "placement revision increments to 1")
	check(type(snap.CookId) == "string" and #snap.CookId > 0, "placement assigns cook id")
	local placed = w:LastSent(p)
	check(placed ~= nil and placed.Event == "Placed" and placed.State == "Cooking", "placed event broadcast")
	check(w:CountSent(p) == 1 and w:CountSent(p) == w:CountEvent("Placed"), "placed broadcast once")
end

-- Invalid / foreign raw ids rejected without mutation ---------------------------
do
	local w = newWorld()
	local p = w:AddPlayer(101, "Avery", true)
	local other = w:AddPlayer(202, "Blake", true)
	w:AddRaw(p, "raw_1", "Tuna", "Rare", 4.2)
	w:AddRaw(other, "foreign_1", "Cod", "Common", 2.0)
	local before = #w.Sent
	local ok = w.Service:RequestCook(p, "missing_1")
	check(not ok, "missing raw id rejected")
	local rej = w:LastSent(p)
	check(rej ~= nil and rej.Event == "Rejected" and rej.Reason == "FishNotFound" and rej.State == "Idle" and rej.Revision == 0, "missing id rejection payload")
	check(#w.Sent == before + 1 and w:CountSent(p) == before + 1, "missing id rejection sent only to requester")
	check(w:RawCount(p) == 1 and w:RawCount(other) == 1, "missing id mutates nothing")
	w:Advance(1.0, false)
	ok = w.Service:RequestCook(p, "foreign_1")
	check(not ok, "foreign raw id rejected")
	local rej2 = w:LastSent(p)
	check(rej2 ~= nil and rej2.Event == "Rejected" and rej2.Reason == "FishNotFound", "foreign id rejection code")
	check(w:RawCount(p) == 1 and w:RawCount(other) == 1 and w.Inventory:FindRawFish(other, "foreign_1") ~= nil, "foreign rejection mutates nothing")
	local snap = w.Service:GetSnapshot()
	check(snap.State == "Idle" and snap.Revision == 0, "state stays idle after rejected placements")
end

-- Outside cooker rejected -------------------------------------------------------
do
	local w = newWorld()
	local p = w:AddPlayer(101, "Avery", true)
	local other = w:AddPlayer(202, "Blake", true)
	w:AddRaw(p, "raw_1")
	p.NearCooker = false
	local before = #w.Sent
	local ok = w.Service:RequestCook(p, "raw_1")
	check(not ok, "placement far from cooker rejected")
	local rej = w:LastSent(p)
	check(rej ~= nil and rej.Event == "Rejected" and rej.Reason == "TooFar" and rej.State == "Idle", "too far rejection payload")
	check(#w.Sent == before + 1 and w:CountSent(other) == 0, "too far rejection sent only to requester")
	check(w:RawCount(p) == 1, "too far keeps raw fish")
	p.NearCooker = true
	ok = w.Service:RequestCook(p, "raw_1")
	check(ok == true, "placement accepted after returning to cooker")
end

-- Invalid phase rejected --------------------------------------------------------
do
	local w = newWorld()
	local p = w:AddPlayer(101, "Avery", true)
	w:AddRaw(p, "raw_1")
	w.Ctx.Voyage.Phase = "TunnelPreparation"
	local ok = w.Service:RequestCook(p, "raw_1")
	check(not ok, "placement rejected outside active phases")
	local rej = w:LastSent(p)
	check(rej ~= nil and rej.Event == "Rejected" and rej.Reason == "NotAtSea" and rej.State == "Idle", "not at sea rejection payload")
	check(w:RawCount(p) == 1, "invalid phase keeps raw fish")
	w.Ctx.Voyage.Phase = "MonsterEncounter"
	ok = w.Service:RequestCook(p, "raw_1")
	check(ok == true, "placement accepted during monster encounter")
	local cookId = w.Service:GetSnapshot().CookId
	w:Advance(30, true)
	check(w.Service:GetSnapshot().State == "Ready", "monster encounter cook ready at 30s")
	w.Ctx.Voyage.Phase = "Debrief"
	local claimOk = w.Service:RequestClaimCooked(p, cookId)
	check(not claimOk and w:LastSent(p).Reason == "NotAtSea", "claim rejected outside active phases")
	check(w:CookedCount(p) == 0 and w.Service:GetSnapshot().State == "Ready", "not-at-sea claim keeps ready slot")
	w.Service:CancelForVoyageEnd()
	check(w:CookedCount(p) == 1 and w.Service:GetSnapshot().State == "Idle", "voyage-end settlement grants cooked after invalid-phase claim")
end

-- Second placement while busy rejected -----------------------------------------
do
	local w = newWorld()
	local p = w:AddPlayer(101, "Avery", true)
	local q = w:AddPlayer(202, "Blake", true)
	w:AddRaw(p, "raw_1")
	w:AddRaw(p, "raw_2")
	w:AddRaw(q, "raw_q")
	check(w.Service:RequestCook(p, "raw_1"), "first placement succeeds")
	local snap = w.Service:GetSnapshot()
	local cookId = snap.CookId
	local revision = snap.Revision
	local ok = w.Service:RequestCook(p, "raw_2")
	check(not ok, "second same-player placement rejected while busy")
	local rej = w:LastSent(p)
	check(rej ~= nil and rej.Event == "Rejected" and rej.Reason == "CookerBusy" and rej.State == "Cooking" and rej.CookId == cookId and rej.Revision == revision, "busy rejection payload")
	check(w:RawCount(p) == 1 and w.Inventory:FindRawFish(p, "raw_2") ~= nil, "busy rejection leaves second raw fish intact")
	local ok2 = w.Service:RequestCook(q, "raw_q")
	check(not ok2 and w:LastSent(q).Reason == "CookerBusy", "other player placement rejected while busy")
	check(w:RawCount(q) == 1, "other player raw fish intact")
end

-- Claim boundary: 29.99 rejected, 30.00 accepted (late timer) -------------------
do
	local w = newWorld()
	local p = w:AddPlayer(101, "Avery", true)
	w:AddRaw(p, "raw_1", "Tuna", "Epic", 5.5)
	check(w.Service:RequestCook(p, "raw_1"), "place for claim boundary test")
	local cookId = w.Service:GetSnapshot().CookId
	w:Advance(29.99, false)
	local before = #w.Sent
	local ok = w.Service:RequestClaimCooked(p, cookId)
	check(not ok, "claim at 29.99 rejected")
	local rej = w:LastSent(p)
	check(rej ~= nil and rej.Event == "Rejected" and rej.Reason == "NotReady" and rej.State == "Cooking" and rej.CookId == cookId and rej.Revision == 1, "not ready rejection payload")
	check(#w.Sent == before + 1 and w:CookedCount(p) == 0, "29.99 claim grants nothing and replies only to requester")
	local snap299 = w.Service:GetSnapshot()
	check(snap299.State == "Cooking" and snap299.Revision == 1, "state still cooking at 29.99")
	w:Advance(0.01, false) -- 1030.00; finish timer deliberately not run
	local okAt30 = w.Service:RequestClaimCooked(p, cookId)
	check(okAt30 == true, "claim at 30.00 accepted even with late timer callback")
	check(w:CookedCount(p) == 1 and w:RawCount(p) == 0, "claim moves reserved fish into cooked inventory")
	local snap = w.Service:GetSnapshot()
	check(snap.State == "Idle" and snap.CookId == nil and snap.Revision == 3, "claim clears slot and advances revision")
	local claimed = nil
	for i = #w.Sent, 1, -1 do
		local payload = w.Sent[i].Payload
		if payload.Event == "Claimed" then
			claimed = payload
			break
		end
	end
	check(claimed ~= nil and claimed.State == "Idle" and claimed.ActorUserId == 101 and claimed.CookedFish ~= nil and claimed.CookedFish.Rarity == "Epic", "claimed event carries actor and cooked fish")
	check(w:CountEvent("Ready", p) == 1, "late claim emits ready transition first")
	w:RunDue()
	check(w.Service:GetSnapshot().State == "Idle" and w:CookedCount(p) == 1, "late finish timer after claim is a no-op")
end

-- Waiting past 30s: Ready without automatic inventory mutation -----------------
do
	local w = newWorld()
	local p = w:AddPlayer(101, "Avery", true)
	w:AddRaw(p, "raw_1", "Tuna", "Rare", 4.2)
	check(w.Service:RequestCook(p, "raw_1"), "place for wait test")
	local cookId = w.Service:GetSnapshot().CookId
	w:Advance(30, true)
	local snap = w.Service:GetSnapshot()
	check(snap.State == "Ready" and snap.CookId == cookId and snap.Revision == 2, "timer moves cooking to ready")
	check(w:CookedCount(p) == 0 and w:RawCount(p) == 0, "ready does not mutate inventory")
	local readyPayload = w:LastSent(p)
	check(readyPayload.Event == "Ready" and readyPayload.State == "Ready" and readyPayload.FinishAt == 1030 and readyPayload.CookSeconds == 30, "ready snapshot broadcast on transition")
	w:Advance(60, true)
	check(w.Service:GetSnapshot().State == "Ready" and w:CookedCount(p) == 0, "waiting past finish keeps ready with no reward")
	check(w.Service:RequestClaimCooked(p, cookId) == true and w:CookedCount(p) == 1, "owner claim after waiting grants one cooked fish")
end

-- Another player cannot claim ---------------------------------------------------
do
	local w = newWorld()
	local owner = w:AddPlayer(101, "Avery", true)
	local other = w:AddPlayer(202, "Blake", true)
	w:AddRaw(owner, "raw_1", "Tuna", "Rare", 4)
	check(w.Service:RequestCook(owner, "raw_1"), "place for not-owner test")
	local cookId = w.Service:GetSnapshot().CookId
	w:Advance(31, true)
	local ownerSentBefore = w:CountSent(owner)
	local otherSentBefore = w:CountSent(other)
	local ok = w.Service:RequestClaimCooked(other, cookId)
	check(not ok, "non-owner claim rejected")
	local rej = w:LastSent(other)
	check(rej ~= nil and rej.Event == "Rejected" and rej.Reason == "NotOwner" and rej.State == "Ready" and rej.CookId == cookId and rej.Revision == 2, "not owner rejection payload")
	check(w:CountSent(owner) == ownerSentBefore and w:CountSent(other) == otherSentBefore + 1, "not-owner rejection sent only to requester")
	check(w:CookedCount(other) == 0 and w:CookedCount(owner) == 0, "non-owner rejection grants nothing")
	local snap = w.Service:GetSnapshot()
	check(snap.State == "Ready" and snap.CookOwner == 101, "slot remains ready for owner")
	check(w.Service:RequestClaimCooked(owner, cookId) == true and w:CookedCount(owner) == 1, "owner can claim after foreign attempt")
end

-- Double claim yields exactly one cooked fish ----------------------------------
do
	local w = newWorld()
	local p = w:AddPlayer(101, "Avery", true)
	w:AddRaw(p, "raw_1", "Tuna", "Rare", 4)
	check(w.Service:RequestCook(p, "raw_1"), "place for double claim test")
	local cookId = w.Service:GetSnapshot().CookId
	w:Advance(30, true)
	check(w.Service:RequestClaimCooked(p, cookId) == true, "first claim succeeds")
	check(w:CookedCount(p) == 1, "first claim grants one cooked fish")
	local sentBefore = #w.Sent
	local second = w.Service:RequestClaimCooked(p, cookId)
	check(not second, "second claim rejected")
	local rej = w:LastSent(p)
	check(rej ~= nil and rej.Event == "Rejected" and rej.Reason == "StaleCook" and rej.State == "Idle" and rej.Revision == 3, "double claim stale rejection payload")
	check(w:CookedCount(p) == 1 and #w.Sent == sentBefore + 1, "double claim cannot duplicate fish")
end

-- Inventory full retains Ready and later claim works ---------------------------
do
	local w = newWorld()
	local p = w:AddPlayer(101, "Avery", true)
	w.Inventory.MaxCooked = 1
	local seed = w.Inventory:AddCookedFish(p, {
		SpeciesId = "Cod",
		DisplayName = "Cod",
		Rarity = "Common",
		WeightKg = 1,
	})
	check(seed ~= nil and w:CookedCount(p) == 1 and w.Inventory:CanAddCookedFish(p) == false, "setup: cooked capacity full")
	w:AddRaw(p, "raw_1", "Tuna", "Epic", 5)
	check(w.Service:RequestCook(p, "raw_1"), "place with full cooked inventory")
	local cookId = w.Service:GetSnapshot().CookId
	w:Advance(30, false) -- timer late; claim transitions Ready before capacity check
	local ok = w.Service:RequestClaimCooked(p, cookId)
	check(not ok, "claim rejected when cooked inventory full")
	local rej = w:LastSent(p)
	check(rej ~= nil and rej.Event == "Rejected" and rej.Reason == "InventoryFull" and rej.State == "Ready" and rej.CookId == cookId and rej.Revision == 2, "inventory full rejection keeps ready state")
	local snap = w.Service:GetSnapshot()
	check(snap.State == "Ready" and snap.CookOwner == 101, "ready slot retained after inventory full")
	check(w:CookedCount(p) == 1 and w:RawCount(p) == 0, "inventory full neither grants cooked nor returns raw")
	local consumed = w.Inventory:ConsumeCookedFish(p, seed.ItemId)
	check(consumed ~= nil and w:CookedCount(p) == 0, "consuming existing cooked frees capacity")
	check(w.Service:RequestClaimCooked(p, cookId) == true, "later claim succeeds after capacity frees")
	local cooked = w.Inventory:GetCookedFish(p)
	check(#cooked == 1 and cooked[1].Rarity == "Epic", "retained ready fish claimed with original rarity")
	check(w.Inventory:CanAddCookedFish(p) == false, "capacity guard still enforced after claim")
	w.Inventory.MaxCooked = nil
	check(w.Inventory:CanAddCookedFish(p) == true, "unlimited is the default cooking capacity")
end

-- Walk away / return preserves countdown and owner -----------------------------
do
	local w = newWorld()
	local p = w:AddPlayer(101, "Avery", true)
	w:AddRaw(p, "raw_1", "Tuna", "Rare", 4)
	check(w.Service:RequestCook(p, "raw_1"), "place for walk-away test")
	local cookId = w.Service:GetSnapshot().CookId
	local finishAt = w.Service:GetSnapshot().FinishAt
	w:Advance(10, false)
	p.NearCooker = false
	local farClaim = w.Service:RequestClaimCooked(p, cookId)
	check(not farClaim and w:LastSent(p).Reason == "TooFar", "claim while away rejected")
	local snapAway = w.Service:GetSnapshot()
	check(snapAway.State == "Cooking" and snapAway.FinishAt == finishAt and snapAway.CookOwner == 101, "walking away preserves countdown and owner")
	w:Advance(25, true)
	check(w.Service:GetSnapshot().State == "Ready", "cook readies while owner is away")
	farClaim = w.Service:RequestClaimCooked(p, cookId)
	check(not farClaim and w:LastSent(p).Reason == "TooFar", "claim while away after finish rejected")
	check(w:CookedCount(p) == 0 and w.Service:GetSnapshot().State == "Ready", "away claim keeps ready slot")
	p.NearCooker = true
	check(w.Service:RequestClaimCooked(p, cookId) == true, "returning owner claims ready fish")
	check(w:CookedCount(p) == 1, "returning owner receives cooked fish")
end

-- Respawn preserves owner by userId --------------------------------------------
do
	local w = newWorld()
	local p = w:AddPlayer(101, "Avery", true)
	w:AddRaw(p, "raw_1", "Tuna", "Rare", 4)
	check(w.Service:RequestCook(p, "raw_1"), "place for respawn test")
	local cookId = w.Service:GetSnapshot().CookId
	check(w.Inventory:ReserveRawFish(p, "raw_1") == nil, "raw fish cannot be retrieved while cooking")
	w:Advance(31, true)
	local respawned = {
		UserId = 101,
		Name = "Avery",
		Online = true,
		NearCooker = true,
		Parent = nil,
		Attributes = {},
	}
	function respawned:SetAttribute(key, value)
		self.Attributes[key] = value
	end
	local other = w:AddPlayer(202, "Blake", true)
	local foreign = w.Service:RequestClaimCooked(other, cookId)
	check(not foreign and w:LastSent(other).Reason == "NotOwner", "different user id still not owner")
	local ok = w.Service:RequestClaimCooked(respawned, cookId)
	check(ok == true, "same user id claim after respawn succeeds")
	check(w.Service:GetSnapshot().State == "Idle" and w:CookedCount(p) == 1, "owner identity preserved by user id")
	local cooked = w.Inventory:GetCookedFish(p)
	check(#cooked == 1 and cooked[1].SpeciesId == "Tuna" and cooked[1].Rarity == "Rare", "respawn claim credits owner inventory")
end

-- Disconnect settles raw/cooked and releases -----------------------------------
do
	local w = newWorld()
	local p = w:AddPlayer(101, "Avery", true)
	local other = w:AddPlayer(202, "Blake", true)
	w:AddRaw(p, "raw_1", "Tuna", "Rare", 4)
	check(w.Service:RequestCook(p, "raw_1"), "place for disconnect test")
	local cookId = w.Service:GetSnapshot().CookId
	w:Advance(10, false)
	w.Service:RemovePlayer(p)
	local snap = w.Service:GetSnapshot()
	check(snap.State == "Idle" and snap.CookId == nil, "disconnect during cooking releases slot")
	check(w:RawCount(p) == 1 and w.Inventory:FindRawFish(p, "raw_1") ~= nil, "disconnect during cooking returns raw fish")
	check(w:CookedCount(p) == 0, "disconnect during cooking grants no cooked fish")
	local settled = nil
	for _, entry in ipairs(w.Sent) do
		if entry.Payload.Event == "Settled" and entry.Payload.Reason == "Disconnected" then
			settled = entry.Payload
		end
	end
	check(settled ~= nil and settled.State == "Idle" and settled.CookId == cookId and settled.CookedFish == nil, "disconnect settlement broadcast")
	local sentAfter = #w.Sent
	w.Service:RemovePlayer(p)
	w:Advance(25, true)
	check(w:RawCount(p) == 1 and #w.Sent == sentAfter, "disconnect settlement runs once and stale timer is inert")
	w:Advance(1.0, false)
	w:AddRaw(p, "raw_2", "Cod", "Common", 2)
	check(w.Service:RequestCook(p, "raw_2"), "place second cook for ready disconnect")
	w:Advance(30, true)
	check(w.Service:GetSnapshot().State == "Ready", "second cook ready at disconnect")
	w.Service:RemovePlayer(p)
	check(w.Service:GetSnapshot().State == "Idle" and w:CookedCount(p) == 1, "disconnect while ready settles cooked fish")
	local gone = w:AddPlayer(303, "Casey", true)
	w:AddRaw(gone, "raw_g", "Cod", "Rare", 2)
	check(w.Service:RequestCook(gone, "raw_g"), "place third cook for absent disconnect")
	gone.Online = false
	w.Service:RemovePlayer(gone)
	check(w.Service:GetSnapshot().State == "Idle", "absent-owner disconnect releases slot safely")
	local lastOther = w:LastSent(other)
	check(lastOther ~= nil and lastOther.Event == "Settled" and lastOther.Reason == "Disconnected", "absent disconnect broadcasts settled to remaining crew")
end

-- Voyage end settles occupied slot exactly once --------------------------------
do
	local w = newWorld()
	local p = w:AddPlayer(101, "Avery", true)
	w:AddRaw(p, "raw_1", "Tuna", "Epic", 5)
	check(w.Service:RequestCook(p, "raw_1"), "place for unfinished voyage-end settlement")
	w:Advance(10, false)
	w.Service:CancelForVoyageEnd()
	check(w.Service:GetSnapshot().State == "Idle", "voyage end unfinished releases slot")
	check(w:RawCount(p) == 1 and w:CookedCount(p) == 0, "voyage end unfinished returns raw fish")
	local settled = w:LastSent(p)
	check(settled.Event == "Settled" and settled.State == "Idle" and settled.Reason == "VoyageEnded" and settled.CookedFish == nil, "unfinished voyage settlement payload")
	local rawCountAfter = w:RawCount(p)
	local sentAfter = #w.Sent
	w.Service:CancelForVoyageEnd()
	check(w:RawCount(p) == rawCountAfter and #w.Sent == sentAfter, "voyage end settlement runs once")
	w:Advance(1.0, false)
	w:AddRaw(p, "raw_2", "Tuna", "Epic", 5)
	check(w.Service:RequestCook(p, "raw_2"), "place for finished voyage-end settlement")
	w:Advance(35, true)
	check(w.Service:GetSnapshot().State == "Ready", "voyage end cook ready")
	w.Service:CancelForVoyageEnd()
	check(w.Service:GetSnapshot().State == "Idle" and w:CookedCount(p) == 1, "voyage end finished grants cooked fish")
	local settled2 = w:LastSent(p)
	check(settled2.Event == "Settled" and settled2.Reason == "VoyageEnded" and settled2.CookedFish ~= nil and settled2.CookedFish.Rarity == "Epic", "finished voyage settlement carries cooked fish")
	sentAfter = #w.Sent
	w.Service:CancelForVoyageEnd()
	check(w:CookedCount(p) == 1 and #w.Sent == sentAfter, "finished voyage settlement runs once")
	w:Advance(1.0, false)
	w:AddRaw(p, "raw_3", "Cod", "Common", 2)
	check(w.Service:RequestCook(p, "raw_3"), "place before Stop")
	w.Service:Stop()
	local cookedAfterStop = w:CookedCount(p)
	local rawAfterStop = w:RawCount(p)
	sentAfter = #w.Sent
	w.Service:Stop()
	w.Service:CancelForVoyageEnd()
	check(w:CookedCount(p) == cookedAfterStop and w:RawCount(p) == rawAfterStop and #w.Sent == sentAfter, "Stop settles once and is idempotent")
end

-- Stale delayed callbacks cannot complete a newer cook -------------------------
do
	local w = newWorld()
	local p = w:AddPlayer(101, "Avery", true)
	w:AddRaw(p, "raw_1", "Tuna", "Rare", 4)
	w:AddRaw(p, "raw_2", "Cod", "Epic", 3)
	check(w.Service:RequestCook(p, "raw_1"), "place first cook for stale timer test")
	local cook1 = w.Service:GetSnapshot().CookId
	w:Advance(30, false)
	check(w.Service:RequestClaimCooked(p, cook1) == true, "claim first cook before its timer fires")
	check(w:CookedCount(p) == 1, "first cook claimed once")
	check(w.Service:RequestCook(p, "raw_2"), "place second cook in new cycle")
	local snap2 = w.Service:GetSnapshot()
	check(snap2.State == "Cooking" and snap2.CookId ~= cook1 and snap2.FinishAt == 1060 and snap2.Revision == 4, "new cycle has independent cook id and window")
	local rev2 = snap2.Revision
	local sentBefore = #w.Sent
	w:RunDue() -- cook1 finish timer fires while cook2 is active
	local snapAfterStale = w.Service:GetSnapshot()
	check(snapAfterStale.State == "Cooking" and snapAfterStale.CookId == snap2.CookId and snapAfterStale.Revision == rev2, "stale finish timer cannot complete newer cook")
	check(#w.Sent == sentBefore and w:CookedCount(p) == 1, "stale timer emits no event or reward")
	local staleClaim = w.Service:RequestClaimCooked(p, cook1)
	local staleRej = w:LastSent(p)
	check(not staleClaim and staleRej.Reason == "StaleCook" and staleRej.State == "Cooking" and staleRej.CookId == snap2.CookId, "stale claim rejected against current cook")
	local snapStill = w.Service:GetSnapshot()
	check(snapStill.State == "Cooking" and snapStill.Revision == rev2, "stale claim affects nothing")
	w:Advance(30, true)
	check(w.Service:GetSnapshot().State == "Ready" and w.Service:GetSnapshot().CookId == snap2.CookId, "second cook becomes ready on its own timer")
	check(w.Service:RequestClaimCooked(p, snap2.CookId) == true and w:CookedCount(p) == 2, "second cook claims independently")
	local cooked = w.Inventory:GetCookedFish(p)
	check(cooked[2].Rarity == "Epic", "second cooked fish keeps its rarity")
end

-- Two simultaneous placements: only one succeeds --------------------------------
do
	local w = newWorld()
	local p = w:AddPlayer(101, "Avery", true)
	local q = w:AddPlayer(202, "Blake", true)
	w:AddRaw(p, "raw_p", "Tuna", "Rare", 4)
	w:AddRaw(q, "raw_q", "Cod", "Common", 2)
	local first = w.Service:RequestCook(p, "raw_p")
	local second = w.Service:RequestCook(q, "raw_q")
	check(first == true and second == false, "two simultaneous placements accept exactly one")
	check(w:LastSent(q).Reason == "CookerBusy", "losing simultaneous placement gets busy rejection")
	check(w:RawCount(p) + w:RawCount(q) == 1, "exactly one raw fish reserved")
	check(w.Inventory:FindRawFish(q, "raw_q") ~= nil and w.Inventory:FindRawFish(p, "raw_p") == nil, "winner keeps reservation, loser keeps raw fish")
	check(w.Service:GetSnapshot().CookOwner == 101, "winner owns the slot")
end

-- Claim then next placement is a fresh 30s cycle -------------------------------
do
	local w = newWorld()
	local p = w:AddPlayer(101, "Avery", true)
	w:AddRaw(p, "raw_1", "Tuna", "Rare", 4)
	w:AddRaw(p, "raw_2", "Cod", "Legendary", 2)
	check(w.Service:RequestCook(p, "raw_1"), "cycle 1 placement")
	local cook1 = w.Service:GetSnapshot().CookId
	w:Advance(30, true)
	check(w.Service:RequestClaimCooked(p, cook1) == true, "cycle 1 claim")
	check(w.Service:RequestCook(p, "raw_2"), "cycle 2 placement immediately after claim")
	local snap = w.Service:GetSnapshot()
	check(snap.State == "Cooking" and snap.CookId ~= cook1 and snap.StartedAt == 1030 and snap.FinishAt == 1060, "cycle 2 has a fresh 30s window")
	w:Advance(29.99, false)
	check(w.Service:RequestClaimCooked(p, snap.CookId) == false and w:LastSent(p).Reason == "NotReady", "cycle 2 rejects claim before 30s")
	w:Advance(0.01, false)
	check(w.Service:RequestClaimCooked(p, snap.CookId) == true, "cycle 2 claims at 30s")
	local cooked = w.Inventory:GetCookedFish(p)
	check(#cooked == 2 and cooked[1].Rarity == "Rare" and cooked[2].Rarity == "Legendary", "both cooked fish retain their rarities")
end

-- Absent-owner 180s grace settles once -----------------------------------------
do
	local w = newWorld()
	local p = w:AddPlayer(101, "Avery", true)
	local other = w:AddPlayer(202, "Blake", true)
	w:AddRaw(p, "raw_1", "Tuna", "Epic", 5)
	check(w.Service:RequestCook(p, "raw_1"), "place for grace test")
	local cookId = w.Service:GetSnapshot().CookId
	w:Advance(30, true)
	check(w.Service:GetSnapshot().State == "Ready", "grace test cook ready")
	p.NearCooker = false
	w:Advance(179, false) -- clock 1209
	w.Service:Step()
	check(w.Service:GetSnapshot().State == "Ready" and w:CookedCount(p) == 0, "grace not elapsed at finish + 179")
	w:Advance(1, false) -- clock 1210
	check(w:CountEvent("Settled") == 0, "no settlement before grace")
	w.Service:Step()
	check(w.Service:GetSnapshot().State == "Idle" and w.Service:GetSnapshot().CookId == nil, "OwnerAway grace releases slot")
	check(w:CookedCount(p) == 1, "OwnerAway grace settles cooked into owner inventory")
	local settled = nil
	for _, entry in ipairs(w.Sent) do
		if entry.Payload.Event == "Settled" and entry.Payload.Reason == "OwnerAway" then
			settled = entry.Payload
		end
	end
	check(settled ~= nil and settled.State == "Idle" and settled.CookId == cookId and settled.CookedFish ~= nil and settled.CookedFish.Rarity == "Epic", "OwnerAway settlement payload")
	w:RunDue()
	w.Service:Step(1400)
	check(w:CookedCount(p) == 1 and w:CountEvent("Settled", p) == 1 and w:CountEvent("Settled", other) == 1, "OwnerAway grace settles exactly once")
	local otherLast = w:LastSent(other)
	check(otherLast ~= nil and otherLast.Event == "Settled" and otherLast.Reason == "OwnerAway", "OwnerAway settlement broadcast to crew")
	w:Advance(1.0, false)
	w:AddRaw(other, "raw_o", "Cod", "Common", 2)
	check(w.Service:RequestCook(other, "raw_o"), "new owner places after grace settlement")
	local newerId = w.Service:GetSnapshot().CookId
	w.Service:Step(1220)
	local snapNewer = w.Service:GetSnapshot()
	check(snapNewer.CookId == newerId and snapNewer.State == "Cooking", "grace logic never affects newer cook")
	w.Service:CancelForVoyageEnd()
	-- Present owner keeps the slot; leaving after grace settles it later.
	local w2 = newWorld()
	local p2 = w2:AddPlayer(111, "Avery", true)
	w2:AddRaw(p2, "raw_a", "Tuna", "Rare", 3)
	check(w2.Service:RequestCook(p2, "raw_a"), "place for present owner grace test")
	w2:Advance(30, true)
	w2:Advance(180, true)
	check(w2.Service:GetSnapshot().State == "Ready" and w2:CookedCount(p2) == 0, "present owner blocks OwnerAway settlement")
	p2.NearCooker = false
	w2:Advance(10, false)
	w2.Service:Step()
	check(w2.Service:GetSnapshot().State == "Idle" and w2:CookedCount(p2) == 1, "owner leaving after grace settles cooked")
end

-- Eating preserves rarity restore and existing error behavior ------------------
do
	local w = newWorld()
	local p = w:AddPlayer(101, "Avery", true)
	w.HungerValue = 20
	w:AddRaw(p, "raw_1", "Tuna", "Rare", 4)
	check(w.Service:RequestCook(p, "raw_1"), "place for eat test")
	local cookId = w.Service:GetSnapshot().CookId
	w:Advance(30, true)
	check(w.Service:RequestClaimCooked(p, cookId) == true, "claim cooked for eat test")
	local cooked = w.Inventory:GetCookedFish(p)
	check(#cooked == 1, "one cooked fish available")
	local itemId = cooked[1].ItemId
	local ok = w.Service:RequestEat(p, itemId)
	check(ok == true, "eat succeeds")
	check(w.HungerValue == 75, "rare cooked fish restores 55 hunger")
	local eatResult = w.EatSent[#w.EatSent]
	check(eatResult ~= nil and eatResult.Player == p and eatResult.Payload.Success == true and eatResult.Payload.Restored == 55 and eatResult.Payload.Hunger == 75 and eatResult.Payload.Rarity == "Rare" and eatResult.Payload.SpeciesId == "Tuna", "eat result payload")
	check(w:CookedCount(p) == 0, "eaten fish consumed")
	w:Advance(1.0, false)
	ok = w.Service:RequestEat(p, itemId)
	local missingResult = w.EatSent[#w.EatSent]
	check(not ok and missingResult.Payload.Success == false and missingResult.Payload.Reason == "CookedFishNotFound", "eating consumed id reports CookedFishNotFound")
	w:Advance(1.0, false)
	local second = w.Inventory:AddCookedFish(p, {
		SpeciesId = "Tuna",
		DisplayName = "Tuna",
		Rarity = "Epic",
		WeightKg = 4,
	})
	check(second ~= nil, "setup: second cooked fish")
	w.HungerValue = 100
	ok = w.Service:RequestEat(p, second.ItemId)
	local fullResult = w.EatSent[#w.EatSent]
	check(not ok and fullResult.Payload.Success == false and fullResult.Payload.Reason == "AlreadyFull", "eating at full hunger reports AlreadyFull")
	check(w:CookedCount(p) == 1, "AlreadyFull keeps cooked fish")
end

-- Remote wiring and RequestCookingState reply ----------------------------------
do
	local w = newWorld()
	local p = w:AddPlayer(101, "Avery", true)
	w:AddRaw(p, "raw_1", "Tuna", "Rare", 4)
	w.Service:Start()
	local remotes = w.Ctx.Remotes
	remotes.RequestCookingState.OnServerEvent:Fire(p)
	local idleReply = w:LastSent(p)
	check(idleReply ~= nil and idleReply.State == "Idle" and idleReply.StationId == "GalleyCooker" and idleReply.CookSeconds == 30 and idleReply.Revision == 0 and idleReply.Event == nil, "RequestCookingState replies idle snapshot to caller")
	remotes.RequestCookFish.OnServerEvent:Fire(p, "raw_1")
	check(w.Service:GetSnapshot().State == "Cooking", "RequestCookFish remote places fish")
	local cookId = w.Service:GetSnapshot().CookId
	w:Advance(30, true)
	local sentBefore = #w.Sent
	remotes.RequestCookingState.OnServerEvent:Fire(p)
	check(#w.Sent == sentBefore + 1 and w:LastSent(p).State == "Ready" and w:LastSent(p).CookId == cookId, "RequestCookingState replies ready snapshot")
	local invalidBefore = #w.Sent
	remotes.RequestClaimCookedFish.OnServerEvent:Fire(p, nil)
	check(#w.Sent == invalidBefore + 1 and w:LastSent(p).Event == "Rejected" and w:LastSent(p).Reason == "InvalidCook", "malformed claim payload rejected as InvalidCook")
	remotes.RequestClaimCookedFish.OnServerEvent:Fire(p, cookId)
	check(w.Service:GetSnapshot().State == "Idle" and w:CookedCount(p) == 1, "RequestClaimCookedFish remote claims cooked fish")
	w.Service:Stop()
end

print(string.format("test_cooking_system: %d passed, %d failed", passed, failed))
if failed > 0 then
	error(string.format("%d cooking system checks failed", failed))
end
