-- Pure + server-side Lune validation for crew coordination: CrewTaskBoard
-- roles/waypoints/tasks/contributions/recovery, StationLeaseService
-- expiry/renew/release/occupancy and CrewCoordinationService integration
-- (session reset, disconnect/reconnect, helm epoch, request validation).
-- Run: lune run tests/test_crew_coordination.luau

script = {}

local CrewRoleCatalog = require("../src/gameplay_shared/CrewRoleCatalog")
local CrewTaskBoard = require("../src/gameplay_shared/CrewTaskBoard")
local StationLeaseService = require("../src/gameplay_server/StationLeaseService")
local CrewCoordinationService = require("../src/gameplay_server/CrewCoordinationService")

local passed, failed = 0, 0
local function check(cond, msg)
	if cond then
		passed += 1
	else
		failed += 1
		print("FAIL: " .. msg)
	end
end

local function makeRemote(name)
	local remote = { Name = name, Calls = {}, ServerCalls = {} }
	function remote:FireClient(player, payload)
		table.insert(self.Calls, { Player = player, Payload = payload })
	end
	function remote:FireServer(...)
		table.insert(self.ServerCalls, { ... })
	end
	return remote
end

local function makePlayers(count, sessionId, startId)
	local players = {}
	for index = 1, count do
		players[index] = {
			UserId = (startId or 100) + index,
			DisplayName = "Crew " .. tostring(index),
			SessionId = sessionId or "sess-1",
		}
	end
	return players
end

-- Pure CrewTaskBoard ----------------------------------------------------------
do
	local board = CrewTaskBoard.new(nil, CrewRoleCatalog)
	check(board:Reset("sess-1") == true, "board reset with valid session")
	check(board:Reset(string.rep("a", 65)) == false, "board reset rejects oversized session")
	board:Reset("sess-1")
	check(board:GetSessionId() == "sess-1", "board session stored")

	-- Invalid member ids rejected.
	check(board:AddMember(0, "Zero") == false, "zero user id rejected")
	check(board:AddMember(-5, "Neg") == false, "negative user id rejected")
	check(board:AddMember(1.5, "Float") == false, "fractional user id rejected")
	check(board:AddMember("101", "String") == false, "string user id rejected")
	check(board:AddMember(0 / 0, "NaN") == false, "NaN user id rejected")
	check(#board:GetMemberList() == 0, "invalid members not added")

	local now = 1000
	for index = 1, 4 do
		local ok = board:AddMember(100 + index, "Crew " .. tostring(index), now)
		check(ok == true, "member added: " .. tostring(100 + index))
	end
	check(#board:GetMemberList() == 4, "four crew members registered")
	check(board:AddMember(101, "Dup", now) == true and #board:GetMemberList() == 4, "duplicate add does not create a second slot")

	-- Deterministic role suggestions follow CrewRoleCatalog order.
	local expectedRoles = { "Helmsman", "Engineer", "Lookout", "Deckhand" }
	for index, userId in ipairs({ 101, 102, 103, 104 }) do
		local assignment = board:GetRoleAssignment(userId)
		check(assignment ~= nil, "role suggestion exists for " .. tostring(userId))
		check(assignment ~= nil and assignment.RoleId == expectedRoles[index], "role suggestion order for " .. tostring(userId))
		check(assignment ~= nil and CrewRoleCatalog.IsValidRole(assignment.RoleId), "suggested role valid in catalog: " .. tostring(userId))
		check(assignment ~= nil and assignment.Source == "Suggested" and assignment.Explicit == false, "auto role is suggested not explicit")
	end
	local suggestions = board.SuggestedRoles
	check(suggestions[101] == "Helmsman" and suggestions[104] == "Deckhand", "suggestion table matches assignments")

	-- Explicit role set / validation.
	local setOk, setReason = board:SetRole(102, "Engineer", 1001, "Player")
	check(setOk and setReason == nil, "explicit role set")
	local assignment102 = board:GetRoleAssignment(102)
	check(assignment102.RoleId == "Engineer" and assignment102.Source == "Player" and assignment102.Explicit == true, "explicit role record")
	check(assignment102.AssignedAt == 1001 and assignment102.Revision == 2, "role assignment timestamp/revision")
	check(board:SetRole(102, "BogusRole", 1002, "Player") == false, "unknown role rejected")
	check(board:SetRole(102, nil, 1002, "Player") == false, "nil role rejected")
	check(board:SetRole(999, "Lookout", 1002, "Player") == false, "non-member role rejected")
	check(board:SetRole(102, "engineer", 1003, "Player") == true, "role id normalized")
	check(board:GetRoleAssignment(102).AssignedAt == 1003 and board:GetRoleAssignment(102).Revision == 3, "role revision increments")

	-- Clear role re-suggests deterministically.
	check(board:ClearRole(102, 1004) == true, "clear explicit role")
	check(board:GetRoleAssignment(102).RoleId == "Engineer" and board:GetRoleAssignment(102).Source == "Suggested", "cleared role returns to suggestion")
	check(board:ClearRole(999, 1004) == false, "clear role for non-member rejected")

	-- Determinism: identical operations on a fresh board produce identical roles.
	local board2 = CrewTaskBoard.new("sess-1", CrewRoleCatalog)
	for index = 1, 4 do
		board2:AddMember(100 + index, "Crew " .. tostring(index), now)
	end
	for userId = 101, 104 do
		check(board:GetRoleAssignment(userId).RoleId == board2:GetRoleAssignment(userId).RoleId, "role suggestions deterministic for " .. tostring(userId))
	end

	-- Waypoints: validation, shared visibility, expiry, clear.
	check(board:SetWaypoint(999, { Position = { X = 1, Y = 0, Z = 2 } }, 1010) == false, "waypoint for non-member rejected")
	check(board:SetWaypoint(101, { Position = "bad" }, 1010) == false, "waypoint invalid position rejected")
	check(board:SetWaypoint(101, { Position = { X = 0 / 0, Y = 0, Z = 0 } }, 1010) == false, "waypoint NaN position rejected")
	check(board:SetWaypoint(101, { Position = { X = 1, Y = 0, Z = 2 }, Label = "" }, 1010) == false, "waypoint empty label rejected")
	check(board:SetWaypoint(101, { Position = { X = 1, Y = 0, Z = 2 }, Label = string.rep("x", 80) }, 1010) == false, "waypoint oversized label rejected")
	local wpOk, wp = board:SetWaypoint(101, { Position = { X = 10, Y = 2, Z = 20 }, Label = "Wreck clue", TTLSeconds = 60, POIId = "BrokenFleet", ObjectiveId = "WreckEvidence" }, 1010)
	check(wpOk and wp ~= nil, "waypoint created")
	check(wp.OwnerUserId == 101 and wp.Label == "Wreck clue" and wp.ExpiresAt == 1070, "waypoint fields and expiry")
	check(wp.Position.X == 10 and wp.Position.Z == 20 and wp.POIId == "BrokenFleet", "waypoint position/binding stored")
	check(board:SetWaypoint(102, { Position = { X = -5, Y = 1, Z = 7 }, Label = "Reef", TTLSeconds = 30 }, 1010) == true, "second crew waypoint created")
	local waypoints = board:GetWaypoints(1020)
	check(#waypoints == 2, "all shared waypoints visible to crew")
	check(waypoints[1].WaypointId == "WP_101" and waypoints[2].WaypointId == "WP_102", "waypoints sorted deterministically")
	check(board:ClearWaypoint(101, "WP_wrong") == false, "clear waypoint wrong id rejected")
	check(board:ClearWaypoint(101) == true, "owner clears waypoint")
	check(board:ClearWaypoint(101) == false, "clearing missing waypoint returns false")
	check(#board:GetWaypoints(1020) == 1, "cleared waypoint removed")
	board:Tick(1071)
	check(#board:GetWaypoints(1071) == 0, "waypoint expires at TTL")

	-- Task board: validation, max 3 visible rows, expiry.
	check(board:UpsertTask("", { Kind = "Objective", Title = "Bad" }, 1100) == false, "empty task id rejected")
	check(board:UpsertTask("t-bad", { Kind = "Bogus", Title = "Bad" }, 1100) == false, "unknown task kind rejected")
	check(board:UpsertTask("t-bad", { Kind = "Objective", Title = "" }, 1100) == false, "empty task title rejected")
	check(board:UpsertTask("t-bad", { Kind = "Objective", Title = "X", Status = "Weird" }, 1100) == false, "unknown task status rejected")
	check(board:UpsertTask("t-bad", { Kind = "Objective", Title = "X", Progress = -1 }, 1100) == false, "negative task progress rejected")
	check(board:UpsertTask("t-bad", { Kind = "Objective", Title = "X", Target = 0 }, 1100) == false, "zero task target rejected")
	check(board:UpsertTask("t-bad", { Kind = "Objective", Title = "X", ExpiresAt = "soon" }, 1100) == false, "invalid task expiry rejected")
	check(board:UpsertTask("Obj_1", { Kind = "Objective", Title = "Wreck Evidence", Progress = 1, Target = 3, ObjectiveInstanceId = "OBJ-1" }, 1100) == true, "objective task added")
	check(board:UpsertTask("Ship_1", { Kind = "Ship", Title = "Patch leak", Priority = 2 }, 1101) == true, "ship task added")
	check(board:UpsertTask("Opt_1", { Kind = "Opportunity", Title = "Distress light", ExpiresAt = 1200 }, 1102) == true, "opportunity task added")
	check(board:UpsertTask("Obj_2", { Kind = "Objective", Title = "Second objective" }, 1103) == true, "fourth task stored")
	local rows = board:GetTaskBoard(1110)
	check(#rows == 3, "task board shows at most three rows")
	check(rows[1].TaskId == "Obj_1" and rows[2].TaskId == "Obj_2" and rows[3].TaskId == "Ship_1", "task board sorted by priority then creation")
	check(#board:GetAllActiveTasks(1110) == 4, "all active tasks kept beyond visible rows")
	check(board:UpsertTask("Obj_1", { Kind = "Objective", Title = "Wreck Evidence", Progress = 3, Target = 3, Status = "Done" }, 1111) == true, "task can be marked done")
	local rowsAfter = board:GetTaskBoard(1112)
	check(#rowsAfter == 3 and rowsAfter[1].TaskId == "Obj_2", "done task removed from active board")
	board:Tick(1201)
	local rowsExpired = board:GetTaskBoard(1201)
	check(#rowsExpired == 2, "expired opportunity task removed from active board")
	check(board:RemoveTask("Obj_2") == true and board:RemoveTask("Obj_2") == false, "task remove idempotent")

	-- Contributions: validated, deduped refs, totals.
	check(board:RecordContribution(999, "LeakRepaired", 1, "r1", 1300) == false, "contribution for non-member rejected")
	check(board:RecordContribution(101, "BogusKind", 1, "r1", 1300) == false, "unknown contribution kind rejected")
	check(board:RecordContribution(101, "LeakRepaired", 0, "r1", 1300) == false, "zero contribution rejected")
	check(board:RecordContribution(101, "LeakRepaired", 101, "r1", 1300) == false, "oversized contribution rejected")
	check(board:RecordContribution(101, "LeakRepaired", 1.5, "r1", 1300) == false, "fractional contribution rejected")
	check(board:RecordContribution(101, "LeakRepaired", 1, "", 1300) == false, "empty contribution ref rejected")
	local c1Ok, c1Reason, c1 = board:RecordContribution(101, "LeakRepaired", 2, "leak-1", 1300)
	check(c1Ok and c1Reason == nil and c1.Total == 2, "valid contribution recorded")
end
-- Contribution dedupe semantics (refs are per-user).
do
	local board = CrewTaskBoard.new("sess-1", CrewRoleCatalog)
	board:AddMember(101, "A", 1000)
	board:AddMember(102, "B", 1000)
	check(board:RecordContribution(101, "LeakRepaired", 2, "leak-1", 1300) == true, "first contribution ref accepted")
	local dupOk, dupReason = board:RecordContribution(101, "LeakRepaired", 1, "leak-1", 1301)
	check(not dupOk and dupReason == "DuplicateContribution", "same user + ref deduped")
	check(board:RecordContribution(102, "LeakRepaired", 1, "leak-1", 1301) == true, "refs are per-user")
	check(board:RecordContribution(101, "LeakRepaired", 1, "leak-2", 1302) == true, "different ref accumulates")
	check(board:RecordContribution(101, "CargoRecovered", 1, "cargo-1", 1303) == true, "different kind accumulates")
	local contributions = board:GetContributions()
	check(#contributions == 2 and contributions[1].UserId == 101, "contributions sorted by user id")
	check(contributions[1].Totals.LeakRepaired == 3 and contributions[1].Totals.CargoRecovered == 1, "contribution totals accumulated")
	check(contributions[1].Count == 3, "contribution count tracked")
end

-- Disconnect / reconnect recovery on the pure board ---------------------------
do
	local board = CrewTaskBoard.new("sess-1", CrewRoleCatalog)
	for index = 1, 4 do
		board:AddMember(100 + index, "Crew " .. tostring(index), 1000)
	end
	board:SetRole(102, "Engineer", 1001, "Player")
	check(board:SetWaypoint(101, { Position = { X = 5, Y = 0, Z = 5 }, Label = "Mine" }, 1002) == true, "member waypoint before disconnect")
	board:RecordContribution(101, "POIDiscovered", 1, "BrokenFleet", 1003)

	local removedOk, info = board:RemoveMember(101, 1010)
	check(removedOk and info ~= nil and info.GraceUntil == 1010 + CrewTaskBoard.Limits.DefaultDisconnectGraceSeconds, "disconnect keeps grace window")
	check(not board:IsMember(101), "disconnected member removed from active crew")
	check(board:GetRoleAssignment(101) == nil, "disconnected role cleared")
	check(#board:GetWaypoints(1011) == 0, "disconnected personal waypoint cleared")
	check(board:GetDisconnectedRecord(101) ~= nil, "disconnected record retained")
	check(#board:GetContributions() == 1, "contributions retained through disconnect")
	local remainingRoles = {}
	for _, userId in ipairs({ 102, 103, 104 }) do
		local assignment = board:GetRoleAssignment(userId)
		check(assignment ~= nil and CrewRoleCatalog.IsValidRole(assignment.RoleId), "remaining crew keeps valid role: " .. tostring(userId))
		check(remainingRoles[assignment.RoleId] == nil, "remaining suggestions unique: " .. tostring(userId))
		remainingRoles[assignment.RoleId] = true
	end

	local reconnectOk, reconnectReason, snapshot = board:ReconnectMember(101, "Crew 1", 1020)
	check(reconnectOk and reconnectReason == nil, "reconnect within grace succeeds")
	check(board:IsMember(101) and #board:GetMemberList() == 4, "reconnect restores member without duplicate slot")
	check(snapshot ~= nil and #snapshot.Members == 4, "reconnect returns fresh snapshot")
	check(board:GetRoleAssignment(101) ~= nil and CrewRoleCatalog.IsValidRole(board:GetRoleAssignment(101).RoleId), "reconnect restores/suggests a valid role")
	check(board:GetDisconnectedRecord(101) == nil, "reconnect clears disconnected record")
	local reconnectAgain = board:ReconnectMember(101, "Crew 1", 1021)
	check(reconnectAgain == true and #board:GetMemberList() == 4, "second reconnect is idempotent")
	check(board:ReconnectMember(555, "Unknown", 1021) == false, "reconnect unknown user rejected")

	-- Explicit role restored if free.
	board:RemoveMember(103, 2000)
	local restoreOk = board:ReconnectMember(103, "Crew 3", 2001)
	check(restoreOk, "second member reconnect within grace")
	check(board:GetRoleAssignment(103) ~= nil, "restored member has role")

	-- Grace expiry.
	board:RemoveMember(104, 2000)
	local expiredOk, expiredReason = board:ReconnectMember(104, "Crew 4", 2000 + CrewTaskBoard.Limits.DefaultDisconnectGraceSeconds + 1)
	check(not expiredOk and expiredReason == "GraceExpired", "reconnect after grace rejected")
	check(board:GetDisconnectedRecord(104) == nil, "expired disconnect record dropped")
	check(not board:IsMember(104), "expired reconnect does not create phantom slot")

	-- Tick purges expired disconnect records.
	board:RemoveMember(103, 3000)
	local tickInfo = board:Tick(3000 + CrewTaskBoard.Limits.DefaultDisconnectGraceSeconds + 5)
	check(tickInfo.ExpiredDisconnected >= 1 and board:GetDisconnectedRecord(103) == nil, "tick purges expired disconnect records")

	-- New session resets all transient state.
	board:SetWaypoint(102, { Position = { X = 1, Y = 1, Z = 1 }, Label = "Old" }, 3100)
	board:UpsertTask("Obj_1", { Kind = "Objective", Title = "Old" }, 3100)
	check(board:Reset("sess-2") == true, "board reset for new session")
	check(board:GetSessionId() == "sess-2", "new session id stored")
	check(#board:GetMemberList() == 0 and #board:GetWaypoints(3100) == 0 and #board:GetTaskBoard(3100) == 0, "new session clears members/waypoints/tasks")
	check(#board:GetContributions() == 0, "new session clears contribution records")
end

-- StationLeaseService ---------------------------------------------------------
do
	local stationCatalog = {
		Helm = { Id = "Helm", DisplayName = "Ship's Wheel", Type = "Helm" },
		BilgePump = { Id = "BilgePump", DisplayName = "Bilge Pump", Type = "BilgePump" },
	}
	local leases = StationLeaseService.new({ StationCatalog = stationCatalog })
	check(leases:GetStation("Helm") ~= nil and leases:GetStation("BilgePump") ~= nil, "station catalog entries registered")
	check(leases:GetStation("TrapWinch") ~= nil and leases:GetStation("CookerSlot") ~= nil and leases:GetStation("ChartTable") ~= nil, "virtual shared stations registered")
	check(leases:GetStation("Bogus") == nil, "unknown station lookup nil")
	check(leases:ResolveStationId("Helm") == "Helm", "station id resolves")
	check(leases:ResolveStationId("Ship's Wheel") == "Helm", "station display name resolves")
	check(leases:ResolveStationId("Nope") == nil, "unknown station name does not resolve")

	-- Invalid inputs.
	local a1 = leases:Acquire("", "Helm", 101, 1000)
	check(a1 == false, "lease rejects empty session")
	check(select(2, leases:Acquire("sess-1", "Bogus", 101, 1000)) == "UnknownStation", "lease rejects unknown station")
	check(select(2, leases:Acquire("sess-1", "Helm", 0, 1000)) == "InvalidUser", "lease rejects zero user")
	check(select(2, leases:Acquire("sess-1", "Helm", 1.5, 1000)) == "InvalidUser", "lease rejects fractional user")
	check(leases:Renew("sess-1", "Helm", 101, 1000) == false, "renew with no lease rejected")
	check(leases:Release("sess-1", "Helm", 101, 1000) == false, "release with no lease rejected")

	-- Acquire helm.
	local ok1, lease1 = leases:Acquire("sess-1", "Helm", 101, 1000, { DisplayName = "Crew 1", RoleId = "Helmsman", RoleShortLabel = "Helmsman" })
	check(ok1 and lease1 ~= nil, "helm lease acquired")
	check(lease1.StationId == "Helm" and lease1.UserId == 101 and lease1.SessionId == "sess-1", "lease identity fields")
	check(lease1.Generation == 1, "first lease generation is 1")
	check(lease1.AcquiredAt == 1000 and lease1.RenewedAt == 1000, "acquire timestamps")
	check(lease1.ExpiresAt == 1000 + lease1.TTLSeconds, "lease expiry uses ttl")
	check(lease1.AllowsAssistants == false and lease1.Exclusive == true, "helm is exclusive")
	check(lease1.DisplayName == "Crew 1" and lease1.RoleId == "Helmsman", "lease carries occupant/role")
	check(select(2, leases:Acquire("sess-1", "Helm", 101, 1001)) == "AlreadyHeld", "duplicate helm lease request rejected")
	check(select(2, leases:Acquire("sess-1", "Helm", 102, 1001)) == "StationOccupied", "second user helm lease rejected")
	local occupant = leases:GetOccupant("Helm", 1001)
	check(occupant == 101, "occupant lookup")
	check(leases:IsStationAvailable("Helm", 1001) == false, "occupied station unavailable")
	check(leases:IsStationAvailable("BilgePump", 1001) == true, "free station available")

	-- Validate / helm epoch.
	check(leases:Validate("sess-1", "Helm", 101, 1, 1001) == true, "valid helm epoch accepted")
	local okEpoch, epochReason = leases:ValidateHelmEpoch("sess-1", 101, 1, 1001)
	check(okEpoch and epochReason == nil, "ValidateHelmEpoch accepts holder generation")
	local badEpoch, badEpochReason = leases:ValidateHelmEpoch("sess-1", 101, 99, 1001)
	check(not badEpoch and badEpochReason == "StaleGeneration", "stale helm epoch rejected")
	check(leases:ValidateHelmEpoch("sess-1", 101, 1.5, 1001) == false, "fractional epoch rejected")
	check(select(2, leases:Validate("sess-1", "Helm", 102, nil, 1001)) == "NotHolder", "non-holder validation rejected")

	-- Renew semantics.
	check(select(2, leases:Renew("other", "Helm", 101, 1002, 1)) == "WrongSession", "renew wrong session rejected")
	check(select(2, leases:Renew("sess-1", "Helm", 102, 1002, 1)) == "NotHolder", "renew non-holder rejected")
	check(select(2, leases:Renew("sess-1", "Helm", 101, 1002, 99)) == "StaleGeneration", "renew stale generation rejected")
	check(select(2, leases:Renew("sess-1", "Helm", 101, 1000.1, 1)) == "RenewTooSoon", "renew spam rejected")
	local renewOk, renewed = leases:Renew("sess-1", "Helm", 101, 1002, 1)
	check(renewOk and renewed ~= nil, "holder renew succeeds")
	check(renewed.ExpiresAt == 1002 + renewed.TTLSeconds and renewed.RenewCount == 1 and renewed.Revision == 2, "renew extends expiry and bumps revision")
	check(renewed.Generation == 1, "renew keeps generation")

	-- Release semantics + stale generation.
	check(select(2, leases:Release("sess-1", "Helm", 102, 1003)) == "NotHolder", "release by non-holder rejected")
	check(select(2, leases:Release("sess-1", "Helm", 101, 1003, 5)) == "StaleGeneration", "release with stale generation rejected")
	local releaseOk = leases:Release("sess-1", "Helm", 101, 1003)
	check(releaseOk == true, "holder release succeeds")
	check(leases:GetLease("Helm", 1003) == nil, "lease cleared after release")
	check(leases:ValidateHelmEpoch("sess-1", 101, 1, 1003) == false, "old helm epoch rejected after release")
	local oldEpochAfterRelease = select(1, leases:Validate("sess-1", "Helm", 101, 1, 1003))
	check(oldEpochAfterRelease == false, "validation fails once lease released")

	-- Reacquire after expiry (reclaimable) + generation increments.
	local ok2, lease2 = leases:Acquire("sess-1", "Helm", 102, 1100, { DisplayName = "Crew 2", RoleShortLabel = "Helmsman" })
	check(ok2 and lease2.Generation > 1, "new lease gets higher generation")
	check(leases:ValidateHelmEpoch("sess-1", 102, lease2.Generation, 1100) == true, "new helm epoch valid")
	check(leases:ValidateHelmEpoch("sess-1", 102, 1, 1100) == false, "old generation rejected for new holder")
	local expiryTime = lease2.ExpiresAt
	check(lease2.TTLSeconds >= StationLeaseService.MinLeaseSeconds, "lease ttl in bounds")
	local expired = leases:Expire(expiryTime + 0.1)
	check(#expired == 1 and expired[1].UserId == 102, "expired lease reported")
	check(leases:GetLease("Helm", expiryTime + 0.1) == nil, "expired lease auto-cleared")
	check(select(2, leases:Renew("sess-1", "Helm", 102, expiryTime + 0.2)) == "NoLease", "expired holder cannot renew")
	local ok3, lease3 = leases:Acquire("sess-1", "Helm", 103, expiryTime + 0.3, { DisplayName = "Crew 3" })
	check(ok3 and lease3.Generation > lease2.Generation, "expired station reclaimable with fresh generation")
	check(leases:ValidateHelmEpoch("sess-1", 102, lease2.Generation, expiryTime + 0.3) == false, "stale holder rejected after reclaim")

	-- Visible occupancy labels + assistants + disconnect clear.
	leases:ResetForVoyage("sess-1", expiryTime + 1)
	local pumpOk, pumpLease = leases:Acquire("sess-1", "BilgePump", 102, 1300, { DisplayName = "Crew 2", RoleId = "Engineer", RoleShortLabel = "Engineer" })
	check(pumpOk and pumpLease ~= nil, "pump lease acquired")
	check(pumpLease.AllowsAssistants == true and pumpLease.Exclusive == false, "non-exclusive station allows assistants")
	local helmOk = leases:Acquire("sess-1", "Helm", 101, 1300, { DisplayName = "Crew 1", RoleId = "Helmsman", RoleShortLabel = "Helmsman" })
	check(helmOk, "helm reacquired for occupancy test")
	local occupancy = leases:GetVisibleOccupancy("sess-1", 1301)
	local occByStation = {}
	for _, entry in ipairs(occupancy) do
		occByStation[entry.StationId] = entry
	end
	check(occByStation.Helm ~= nil and occByStation.Helm.Label == "HELM — helmsman", "helm occupancy label")
	check(occByStation.BilgePump ~= nil and occByStation.BilgePump.Label == "PUMP — engineer", "pump occupancy label")
	check(#leases:GetVisibleOccupancy("other-session", 1301) == 0, "occupancy scoped to session")
	local pumpLeaseNoRole = leases:ResetForVoyage("sess-1", 1302)
	check(pumpLeaseNoRole >= 2, "reset releases session leases")
	check(#leases:GetVisibleOccupancy("sess-1", 1302) == 0, "occupancy empty after reset")
	leases:Acquire("sess-1", "BilgePump", 102, 1400, { DisplayName = "Crew 2" })
	local occNoRole = leases:GetVisibleOccupancy("sess-1", 1401)
	check(#occNoRole == 1 and occNoRole[1].Label == "PUMP — occupied", "occupancy label without role")
	local summary = leases:GetSummary("sess-1", 1401)
	check(summary.BilgePump.Occupied == true and summary.BilgePump.Label == "PUMP — occupied", "summary reports occupied station")
	check(summary.Helm.Occupied == false and string.find(summary.Helm.Label, "— free") ~= nil, "summary reports free station")
	local removedCount = leases:RemovePlayer(102, 1402)
	check(removedCount == 1 and leases:GetLease("BilgePump", 1402) == nil, "disconnect clears all user leases")
	check(leases:RemovePlayer(0, 1402) == 0, "invalid disconnect user returns zero")

	-- Reset keeps generations monotonic across sessions.
	local beforeResetGen = leases.Generations.Helm or 0
	leases:ResetForVoyage(nil, 1500)
	local afterOk, afterLease = leases:Acquire("sess-2", "Helm", 104, 1500, { DisplayName = "Crew 4" })
	check(afterOk and afterLease.Generation > beforeResetGen, "reset keeps generation monotonic to reject stale packets")
	leases:Stop()
	check(leases:GetLease("Helm", 1500) == nil, "stop clears leases")
end

-- CrewCoordinationService integration -----------------------------------------
local function makeCoordWorld(opts)
	local options = opts or {}
	local sessionId = options.SessionId or "sess-1"
	local state = {
		Now = options.Now or 1000,
		Players = makePlayers(options.CrewSize or 4, sessionId),
		Seated = {},
		Near = {},
	}
	local ctx = {
		Now = function()
			return state.Now
		end,
		CrewRoleCatalog = CrewRoleCatalog,
		CrewTaskBoardModule = CrewTaskBoard,
		StationLeaseServiceModule = StationLeaseService,
		AutoTick = false,
		AutoBindPlayers = false,
		AutoBindVoyage = false,
		Remotes = {
			CrewCoordinationState = makeRemote("CrewCoordinationState"),
			CrewCoordinationRequest = makeRemote("CrewCoordinationRequest"),
			RequestGameplayState = makeRemote("RequestGameplayState"),
		},
	}
	ctx.ServiceUtil = {
		getPlayerSessionId = function(player)
			if type(player) ~= "table" then
				return nil
			end
			return player.SessionId
		end,
		getCrewPlayersInSession = function(sid)
			local out = {}
			for _, player in ipairs(state.Players) do
				if player.SessionId == sid then
					table.insert(out, player)
				end
			end
			return out
		end,
	}
	ctx.Stations = {
		IsHelmSeated = function(_self, player)
			return state.Seated[player.UserId] == true
		end,
		IsNearStationPhysical = function(_self, player, stationId)
			local near = state.Near[player.UserId]
			return near ~= nil and near[stationId] == true
		end,
	}
	local service = CrewCoordinationService.new(ctx)
	return {
		state = state,
		ctx = ctx,
		service = service,
		remotes = ctx.Remotes,
	}
end

do
	-- Missing configuration never crashes.
	local empty = CrewCoordinationService.new({})
	check(empty:ResetForVoyage("sess-1") == false, "service without config returns false")
	check(select(1, empty:SetRole({ UserId = 1, SessionId = "s" }, "Lookout")) == false, "service without config rejects role set")

	local world = makeCoordWorld()
	local service = world.service
	local state = world.state
	local player1, player2, player3, player4 = table.unpack(state.Players)
	check(service:ResetForVoyage("sess-1") == true, "crew coordination reset for voyage")
	local snap = service:GetSnapshot(1000)
	check(snap.Available == true and snap.SessionId == "sess-1", "snapshot identifies session")
	check(#snap.Crew.Members == 4, "reset seeds roster from validated crew")
	check(snap.Crew.Roles[player1.UserId] ~= nil and snap.Crew.Roles[player4.UserId] ~= nil, "reset assigns suggestions to all crew")
	check(#world.remotes.CrewCoordinationState.Calls >= 4, "state broadcast after reset")

	-- Role validation + suggestion.
	check(select(2, service:SetRole(player1, "Captain")) == "UnknownRole", "unknown role rejected through service")
	check(select(1, service:SetRole(player1, "Engineer")) == true, "valid role set through service")
	check(service:GetSnapshot(1000).Crew.Roles[player1.UserId].RoleId == "Engineer", "role reflected in snapshot")
	check(service:SuggestRoleForSignal(player1, "RepairNeeded") == "Engineer", "role suggestion for signal prefers matching role")
	local signalRole = service:SuggestRoleForSignal(player2, "MonsterSighted")
	check(signalRole == "Lookout" or signalRole == "Deckhand" or signalRole == "Helmsman", "signal role suggestion uses catalog")

	-- Waypoints + tasks + contributions.
	check(service:SetWaypoint(player1, { Label = "Wreck", Position = { X = 150, Y = 2, Z = 110 }, POIId = "BrokenFleet" }) == true, "shared waypoint set")
	check(#service:GetWaypoints(1000) == 1 and service:GetWaypoints(1000)[1].Label == "Wreck", "waypoint visible in service")
	check(service:ClearWaypoint(player1) == true and #service:GetWaypoints(1000) == 0, "waypoint cleared")
	check(service:SetWaypoint(player2, { Label = "Keep", Position = { X = 1, Y = 2, Z = 3 } }) == true, "second waypoint set")

	local objective = {
		ObjectiveInstanceId = "OBJ-1",
		DisplayName = "Wreck Evidence",
		ObjectiveId = "WreckEvidence",
		State = "Active",
		Progress = 1,
		Target = 3,
		ExpiresAt = 1500,
		Revision = 2,
	}
	check(service:SyncObjectiveTask(objective) == true, "objective synced to crew board")
	local rows = service:GetTaskBoard(1000)
	check(#rows == 1 and rows[1].Kind == "Objective" and rows[1].Progress == 1 and rows[1].Target == 3, "objective task row present")
	objective.Progress = 3
	objective.State = "Completed"
	objective.Revision = 4
	check(service:SyncObjectiveTask(objective) == true, "completed objective synced")
	check(#service:GetTaskBoard(1000) == 0, "completed objective removed from active task board")

	check(service:RecordContribution(player1, "SalvageRecovered", 1, "node-1") == true, "server contribution recorded")
	check(service:RecordContribution(player1, "SalvageRecovered", 1, "node-1") == false, "duplicate contribution rejected")
	check(service:RecordContribution({ UserId = 999, SessionId = "sess-1" }, "SalvageRecovered", 1, "node-2") == false, "outsider contribution rejected")
	check(service:RecordContribution(nil, "SalvageRecovered", 1, "node-2") == false, "nil actor contribution rejected")
	check(#service:GetContributions() >= 1, "contribution visible in snapshot")

	-- Station leases through the service: validation, labels, helm epoch.
	world.state.Seated[player1.UserId] = false
	check(select(2, service:RequestStationLease(player1, "Helm")) == "NotSeatedAtHelm", "helm lease requires physical seat")
	world.state.Seated[player1.UserId] = true
	local helmOk, helmLease = service:RequestStationLease(player1, "Helm")
	check(helmOk and helmLease ~= nil, "seated helm lease acquired")
	check(helmLease.Generation >= 1 and helmLease.StationId == "Helm", "helm lease generation/station")
	check(select(2, service:RequestStationLease(player1, "Helm")) == "AlreadyHeld", "duplicate helm lease request rejected")
	world.state.Seated[player2.UserId] = true
	check(select(2, service:RequestStationLease(player2, "Helm")) == "StationOccupied", "second user helm request rejected")
	check(service:ValidateHelmEpoch(player1, helmLease.Generation) == true, "current helm epoch accepted")
	check(service:ValidateHelmEpoch(player1, helmLease.Generation + 5) == false, "stale helm epoch rejected")
	local occupancy = service:GetStationOccupancy(1000)
	local helmEntry = nil
	for _, entry in ipairs(occupancy) do
		if entry.StationId == "Helm" then
			helmEntry = entry
		end
	end
	check(helmEntry ~= nil and helmEntry.Label == "HELM — engineer", "helm occupancy label includes role")

	-- Another station requires proximity.
	world.state.Near[player2.UserId] = { BilgePump = false }
	check(select(2, service:RequestStationLease(player2, "BilgePump")) == "NotNearStation", "station lease requires proximity")
	world.state.Near[player2.UserId] = { BilgePump = true }
	local pumpOk, pumpLease = service:RequestStationLease(player2, "BilgePump")
	check(pumpOk and pumpLease ~= nil, "near station lease acquired")
	check(service:GetStationOccupancy(1000)[2] ~= nil or #service:GetStationOccupancy(1000) == 2, "two occupancy entries visible")
	check(service:RenewStationLease(player2, "BilgePump", pumpLease.Generation, { Now = 1002 }) == true, "lease renewal through service")
	check(service:ReleaseStationLease(player2, "BilgePump", { Now = 1003 }) == true, "lease release through service")
	check(service:GetStationOccupancy(1003)[1] ~= nil and #service:GetStationOccupancy(1003) == 1, "released station removed from occupancy")

	-- Contribution and roster preserved through disconnect; lease cleared.
	local contributionSnapshotBefore = service:GetSnapshot(1000).Crew.Contributions
	local removedOk = service:RemovePlayer(player1, { Now = 1010 })
	check(removedOk == true, "disconnect handling succeeds")
	check(#service:GetSnapshot(1010).Crew.Members == 3, "disconnected member left active roster")
	check(service:GetStationOccupancy(1010)[1] == nil or service:GetStationOccupancy(1010)[1].StationId ~= "Helm", "disconnect clears helm lease")
	check(service:GetHelmOccupant(1010) == nil, "helm occupant cleared")
	check(#service:GetWaypoints(1010) >= 1, "other crew waypoint preserved through disconnect")
	check(#service:GetContributions() == #contributionSnapshotBefore, "contribution records retained through disconnect")
	local remainingRoles = service:GetSnapshot(1010).Crew.Roles
	local seenRoles = {}
	for userId, assignment in pairs(remainingRoles) do
		check(assignment.RoleId ~= nil and CrewRoleCatalog.IsValidRole(assignment.RoleId), "remaining member role valid: " .. tostring(userId))
		check(seenRoles[assignment.RoleId] == nil, "remaining role suggestions unique: " .. tostring(userId))
		seenRoles[assignment.RoleId] = true
	end

	local reconnectOk, reconnectSnap = service:ReconnectPlayer(player1, { Now = 1030 })
	check(reconnectOk == true and reconnectSnap ~= nil, "reconnect within grace succeeds")
	check(#service:GetSnapshot(1030).Crew.Members == 4, "reconnect restores roster slot once")
	check(service:GetSnapshot(1030).Crew.Roles[player1.UserId].RoleId == "Engineer", "explicit role restored on reconnect")

	-- Grace expiry blocks reconnect and remembered stale rejoin.
	service:RemovePlayer(player4, { Now = 1100 })
	state.Now = 1100 + CrewCoordinationService.DisconnectGraceSeconds + 5
	local lateOk, lateReason = service:ReconnectPlayer(player4)
	check(lateOk == false and lateReason == "GraceExpired", "reconnect after grace rejected")
	local lateAddOk, lateAddReason = service:AddPlayer(player4)
	check(lateAddOk == false and lateAddReason == "SessionExpired", "expired reconnect cannot create phantom slot")
	check(#service:GetSnapshot(state.Now).Crew.Members == 3, "roster stays at three after expired reconnect")

	-- Helm seat sync: new seated user auto-acquires with fresh generation; leaving releases.
	state.Seated[player1.UserId] = false
	state.Seated[player2.UserId] = true
	local beforeGen = service.Leases.HelmGeneration
	service:Step(0.5, state.Now)
	local helmAfterSync = service.Leases:GetLease("Helm", state.Now)
	check(helmAfterSync ~= nil and helmAfterSync.UserId == player2.UserId, "step auto-acquires helm for seated crew")
	check(helmAfterSync ~= nil and helmAfterSync.Generation > beforeGen, "helm transfer bumps generation")
	check(service:ValidateHelmEpoch(player2, helmAfterSync.Generation, { Now = state.Now }) == true, "new helm holder epoch valid")
	local oldEpochValue = if beforeGen > 0 then beforeGen else 1
	check(service:ValidateHelmEpoch(player2, oldEpochValue, { Now = state.Now }) == false, "old helm epoch rejected after transfer")
	local oldGen = helmAfterSync.Generation
	state.Seated[player2.UserId] = false
	service:Step(0.5, state.Now)
	check(service:GetStationOccupancy(state.Now)[1] == nil, "leaving helm seat releases lease")
	check(service:ValidateHelmEpoch(player2, oldGen, { Now = state.Now }) == false, "epoch invalid after leaving helm")
	check(service.Leases.HelmGeneration > oldGen, "generation advances on release")

	-- Remote handler validation + allowlist.
	check(service:HandleRequest(player2, nil) == false, "remote nil payload rejected")
	check(select(2, service:HandleRequest(player2, "bad")) == "InvalidPayload", "remote non-table payload rejected")
	check(select(2, service:HandleRequest(player2, { Action = "GrantRewards" })) == "UnknownAction", "remote unknown action rejected")
	check(select(2, service:HandleRequest(player2, { Action = "RecordContribution", Kind = "POIDiscovered", Amount = 1 })) == "UnknownAction", "remote contribution injection rejected")
	check(select(2, service:HandleRequest(player2, { Action = "SetRole", RoleId = 5 })) == "InvalidRole", "remote non-string role rejected")
	check(select(2, service:HandleRequest(player2, { Action = "SetRole", RoleId = string.rep("x", 40) })) == "InvalidRole", "remote oversized role rejected")
	local badWpOk, badWpReason = service:HandleRequest(player2, { Action = "SetWaypoint", Position = { X = 0 / 0, Y = 0, Z = 0 }, Label = "x" })
	check(badWpOk == false and badWpReason == "InvalidWaypoint", "remote NaN waypoint rejected")
	local goodWpOk = service:HandleRequest(player2, { Action = "SetWaypoint", Position = { X = 5, Y = 0, Z = 6 }, Label = "Chart ping" })
	check(goodWpOk == true, "remote valid waypoint accepted")
	local goodRoleOk = service:HandleRequest(player2, { Action = "SetRole", RoleId = "Lookout" })
	check(goodRoleOk == true and service:GetSnapshot(state.Now).Crew.Roles[player2.UserId].RoleId == "Lookout", "remote valid role accepted")
	check(select(2, service:HandleRequest(player2, { Action = "AcquireStation", StationId = "TrapWinch" })) == "NotNearStation", "remote station request validated against proximity")
	local snapshotBefore = service:GetSnapshot(state.Now).Revision
	local snapOk = service:HandleRequest(player2, { Action = "RequestSnapshot" })
	check(snapOk == true, "remote snapshot request accepted")
	check(service:GetSnapshot(state.Now).Revision >= snapshotBefore, "snapshot request does not mutate state")

	-- New session/voyage reset clears transient state and keeps generations monotonic.
	service:ResetForVoyage("sess-1", 2222)
	local fresh = service:GetSnapshot(state.Now)
	check(#fresh.Crew.Waypoints == 0 and #fresh.Crew.Tasks == 0, "new voyage clears waypoints/tasks")
	check(#fresh.Crew.Contributions == 0, "new voyage clears contributions")
	check(#fresh.Occupancy == 0, "new voyage clears station occupancy")
	check(#fresh.Crew.Members == 4, "new voyage reseeds validated crew roster")

	-- Stop cleans up safely.
	service:Stop()
	check(service.SessionId == nil and service.Leases:GetLease("Helm", state.Now) == nil, "stop clears service and leases")
end

-- Rate limiting and deterministic snapshots through service --------------------
do
	local world = makeCoordWorld({ Now = 2000 })
	local service = world.service
	service:ResetForVoyage("sess-1")
	local player = world.state.Players[1]
	local allowed = 0
	local limited = 0
	for _ = 1, 25 do
		local ok, reason = service:HandleRequest(player, { Action = "RequestSnapshot" })
		if ok then
			allowed += 1
		elseif reason == "RateLimited" then
			limited += 1
		end
	end
	check(allowed <= 20 and limited >= 1, "remote requests are rate limited")
	check(allowed >= 1, "some remote requests allowed before limit")

	local worldA = makeCoordWorld({ Now = 3000 })
	local worldB = makeCoordWorld({ Now = 3000 })
	worldA.service:ResetForVoyage("sess-1")
	worldB.service:ResetForVoyage("sess-1")
	worldA.service:SetRole(worldA.state.Players[1], "Lookout")
	worldB.service:SetRole(worldB.state.Players[1], "Lookout")
	worldA.service:RemovePlayer(worldA.state.Players[2], { Now = 3010 })
	worldB.service:RemovePlayer(worldB.state.Players[2], { Now = 3010 })
	local rolesA = worldA.service:GetSnapshot(3010).Crew.Roles
	local rolesB = worldB.service:GetSnapshot(3010).Crew.Roles
	local same = true
	for userId, assignment in pairs(rolesA) do
		if rolesB[userId] == nil or rolesB[userId].RoleId ~= assignment.RoleId then
			same = false
		end
	end
	check(same, "role reassignment after leave is deterministic")
	check(#worldA.service:GetSnapshot(3010).Crew.Members == 3, "deterministic world roster size")
end

print(string.format("test_crew_coordination: %d passed, %d failed", passed, failed))
if failed > 0 then
	error(string.format("%d crew coordination checks failed", failed))
end
