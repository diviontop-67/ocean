--!strict
--[[
CrewTaskBoard - pure crew operating model shared rules and state for one
voyage session: member roster, suggested/assigned roles (CrewRoleCatalog),
shared waypoints, compact task board rows, validated contribution records and
disconnect/reconnect recovery. No Roblox services, Instances, remotes or
rewards. Positions are plain { X, Y, Z } numbers so Lune tests can drive it.
]]

local CrewRoleCatalog: any = nil
pcall(function()
	local target = nil
	if script ~= nil and script.Parent ~= nil and type(script.Parent.FindFirstChild) == "function" then
		target = script.Parent:FindFirstChild("CrewRoleCatalog")
	end
	if target ~= nil then
		CrewRoleCatalog = require(target)
	else
		CrewRoleCatalog = require("./CrewRoleCatalog")
	end
end)

local CrewTaskBoard = {}
CrewTaskBoard.__index = CrewTaskBoard

local MaxDisplayNameLength = 32
local MaxLabelLength = 48
local MaxWaypointTtlSeconds = 300
local MinWaypointTtlSeconds = 5
local DefaultWaypointTtlSeconds = 90
local MaxTasks = 12
local VisibleTaskRows = 3
local MaxTaskTitleLength = 64
local MaxTaskBodyLength = 120
local MaxTaskIdLength = 32
local MaxRefIdLength = 96
local MaxContributionAmount = 100
local MaxContributionLog = 64
local DefaultDisconnectGraceSeconds = 120
local MaxDisconnectGraceSeconds = 600
local MinDisconnectGraceSeconds = 5

local RolePriorityDefault = { "Helmsman", "Engineer", "Lookout", "Deckhand" }
local RolePriorityCriticalHull = { "Engineer", "Helmsman", "Lookout", "Deckhand" }
local RolePriorityMonster = { "Lookout", "Helmsman", "Engineer", "Deckhand" }

local TaskKinds = table.freeze({
	Objective = table.freeze({ Id = "Objective", Priority = 1 }),
	Ship = table.freeze({ Id = "Ship", Priority = 2 }),
	Opportunity = table.freeze({ Id = "Opportunity", Priority = 3 }),
})

local TaskStatuses = table.freeze({
	Active = true,
	Done = true,
	Failed = true,
	Expired = true,
})

local ContributionKinds = table.freeze({
	LeakRepaired = true,
	BilgePumped = true,
	CargoRecovered = true,
	SalvageRecovered = true,
	POIDiscovered = true,
	FishLanded = true,
	ObjectiveProgress = true,
	TrapSpecimen = true,
	MonsterHarpoon = true,
	StormPassage = true,
})

local function isFiniteNumber(value: any): boolean
	return type(value) == "number" and value == value and value ~= math.huge and value ~= -math.huge
end

local function isFiniteInteger(value: any): boolean
	return isFiniteNumber(value) and value == math.floor(value)
end

local function isPositiveUserId(value: any): boolean
	return isFiniteInteger(value) and value > 0
end

local function sanitizeText(value: any, maxLength: number): string?
	if type(value) ~= "string" then
		return nil
	end
	local trimmed = string.match(value, "^%s*(.-)%s*$")
	if trimmed == nil then
		trimmed = ""
	end
	trimmed = string.gsub(trimmed, "[%c]", " ")
	if #trimmed < 1 or #trimmed > maxLength then
		return nil
	end
	return trimmed
end

local function normalizePosition(position: any): { X: number, Y: number, Z: number }?
	if type(position) ~= "table" and typeof ~= nil and typeof(position) == "Vector3" then
		position = { X = position.X, Y = position.Y, Z = position.Z }
	end
	if type(position) ~= "table" then
		return nil
	end
	local x, y, z = tonumber(position.X), tonumber(position.Y), tonumber(position.Z)
	if not isFiniteNumber(x) or not isFiniteNumber(y) or not isFiniteNumber(z) then
		return nil
	end
	return { X = x, Y = y, Z = z }
end

local function copyPosition(position: any): { X: number, Y: number, Z: number }
	return { X = position.X, Y = position.Y, Z = position.Z }
end

local function resolveCatalog(self: any): any
	return self.Catalog or CrewRoleCatalog
end

function CrewTaskBoard.new(sessionId: string?, catalog: any?)
	local self = setmetatable({}, CrewTaskBoard)
	self.Catalog = catalog or CrewRoleCatalog
	self.SessionId = nil
	self.Revision = 0
	self.Members = {}
	self.Roles = {}
	self.SuggestedRoles = {}
	self.Waypoints = {}
	self.Tasks = {}
	self.TaskOrder = {}
	self.Contributions = {}
	self.ContributionLog = {}
	self.ContributionKeys = {}
	self.Disconnected = {}
	self.MemberCounter = 0
	if type(sessionId) == "string" and #sessionId >= 1 and #sessionId <= 64 then
		self.SessionId = sessionId
	end
	return self
end

function CrewTaskBoard:_bumpRevision()
	self.Revision = ((self.Revision or 0) + 1) % 4294967296
	return self.Revision
end

function CrewTaskBoard:_now(now: any): number
	if isFiniteNumber(now) then
		return now
	end
	return os.clock()
end

function CrewTaskBoard:Reset(sessionId: string?)
	if sessionId ~= nil then
		if type(sessionId) ~= "string" or #sessionId < 1 or #sessionId > 64 then
			return false
		end
		self.SessionId = sessionId
	else
		self.SessionId = nil
	end
	table.clear(self.Members)
	table.clear(self.Roles)
	table.clear(self.SuggestedRoles)
	table.clear(self.Waypoints)
	table.clear(self.Tasks)
	table.clear(self.TaskOrder)
	table.clear(self.Contributions)
	table.clear(self.ContributionLog)
	table.clear(self.ContributionKeys)
	table.clear(self.Disconnected)
	self.MemberCounter = 0
	self:_bumpRevision()
	return true
end

function CrewTaskBoard:GetSessionId(): string?
	return self.SessionId
end

function CrewTaskBoard:GetRevision(): number
	return self.Revision
end

function CrewTaskBoard:IsMember(userId: any): boolean
	return isPositiveUserId(userId) and self.Members[userId] ~= nil
end

function CrewTaskBoard:_sortedMemberIds(): { number }
	local ids = {}
	for userId in pairs(self.Members) do
		table.insert(ids, userId)
	end
	table.sort(ids, function(a, b)
		return a < b
	end)
	return ids
end

function CrewTaskBoard:_rolePriority(context: any): { string }
	if type(context) == "table" then
		if context.CriticalHull == true then
			return RolePriorityCriticalHull
		end
		if context.MonsterActive == true then
			return RolePriorityMonster
		end
	end
	return RolePriorityDefault
end

-- Recompute deterministic role suggestions for the remaining crew. Explicit
-- role assignments (Source == "Player") are preserved; suggested roles are
-- reassigned in canonical role-priority order by ascending UserId.
function CrewTaskBoard:ComputeRoleSuggestions(context: any, now: any): { [number]: string }
	local catalog = resolveCatalog(self)
	local timestamp = self:_now(now)
	local priority = self:_rolePriority(context)
	local ids = self:_sortedMemberIds()
	local used = {}
	local explicit = {}
	for _, userId in ipairs(ids) do
		local assignment = self.Roles[userId]
		if assignment ~= nil and assignment.Explicit == true and catalog.IsValidRole(assignment.RoleId) then
			explicit[userId] = assignment.RoleId
			used[assignment.RoleId] = (used[assignment.RoleId] or 0) + 1
		end
	end
	local suggestions = {}
	for _, userId in ipairs(ids) do
		if explicit[userId] ~= nil then
			suggestions[userId] = explicit[userId]
		else
			local chosen: string? = nil
			for _, roleId in ipairs(priority) do
				if used[roleId] == nil then
					chosen = roleId
					break
				end
			end
			if chosen == nil then
				chosen = "Deckhand"
			end
			used[chosen] = (used[chosen] or 0) + 1
			suggestions[userId] = chosen
		end
	end
	-- Apply suggestions as non-explicit role records so the snapshot always
	-- carries one valid role per crew member.
	for _, userId in ipairs(ids) do
		local assignment = self.Roles[userId]
		if assignment == nil or assignment.Explicit ~= true then
			local roleId = suggestions[userId]
			if roleId ~= nil then
				local changed = assignment == nil or assignment.RoleId ~= roleId or assignment.Source ~= "Suggested"
				if changed then
					self.Roles[userId] = {
						UserId = userId,
						RoleId = roleId,
						AssignedAt = if assignment ~= nil then assignment.AssignedAt else timestamp,
						Source = "Suggested",
						Revision = ((assignment ~= nil and assignment.Revision or 0) + 1),
						Explicit = false,
					}
				end
			end
		end
	end
	table.clear(self.SuggestedRoles)
	for userId, roleId in pairs(suggestions) do
		self.SuggestedRoles[userId] = roleId
	end
	return table.clone(self.SuggestedRoles)
end

function CrewTaskBoard:AddMember(userId: any, displayName: any, now: any): (boolean, string?)
	if not isPositiveUserId(userId) then
		return false, "InvalidUserId"
	end
	if self.Members[userId] ~= nil then
		return true, nil
	end
	local name = sanitizeText(displayName, MaxDisplayNameLength) or ("Crew " .. tostring(userId))
	local timestamp = self:_now(now)
	self.Members[userId] = {
		UserId = userId,
		DisplayName = name,
		JoinedAt = timestamp,
	}
	if self.Disconnected[userId] ~= nil then
		self.Disconnected[userId] = nil
	end
	self.MemberCounter += 1
	self:ComputeRoleSuggestions(nil, timestamp)
	self:_bumpRevision()
	return true, nil
end

-- Remove a member on disconnect/leave: clears role + personal waypoint, keeps
-- a bounded recovery record so the same user can reconnect without creating a
-- phantom duplicate slot.
function CrewTaskBoard:RemoveMember(userId: any, now: any, graceSeconds: any): (boolean, any?)
	if not isPositiveUserId(userId) or self.Members[userId] == nil then
		return false, nil
	end
	local timestamp = self:_now(now)
	local grace = if isFiniteNumber(graceSeconds)
		then math.clamp(graceSeconds, MinDisconnectGraceSeconds, MaxDisconnectGraceSeconds)
		else DefaultDisconnectGraceSeconds
	local member = self.Members[userId]
	local previousRole = self.Roles[userId]
	self.Disconnected[userId] = {
		UserId = userId,
		DisplayName = member.DisplayName,
		RoleId = previousRole ~= nil and previousRole.RoleId or nil,
		RoleSource = previousRole ~= nil and previousRole.Source or nil,
		LastSeenAt = timestamp,
		GraceUntil = timestamp + grace,
		SessionId = self.SessionId,
	}
	self.Members[userId] = nil
	self.Roles[userId] = nil
	self.SuggestedRoles[userId] = nil
	self.Waypoints[userId] = nil
	local suggestions = self:ComputeRoleSuggestions(nil, timestamp)
	self:_bumpRevision()
	return true, {
		UserId = userId,
		GraceUntil = timestamp + grace,
		SuggestedRoles = suggestions,
	}
end

function CrewTaskBoard:ReconnectMember(userId: any, displayName: any, now: any): (boolean, string?, any?)
	if not isPositiveUserId(userId) then
		return false, "InvalidUserId", nil
	end
	local timestamp = self:_now(now)
	if self.Members[userId] ~= nil then
		return true, nil, self:GetSnapshot(timestamp)
	end
	local record = self.Disconnected[userId]
	if record == nil then
		return false, "UnknownMember", nil
	end
	if timestamp > record.GraceUntil then
		self.Disconnected[userId] = nil
		self:_bumpRevision()
		return false, "GraceExpired", nil
	end
	self.Disconnected[userId] = nil
	local name = sanitizeText(displayName, MaxDisplayNameLength) or record.DisplayName
	self.Members[userId] = {
		UserId = userId,
		DisplayName = name,
		JoinedAt = timestamp,
	}
	self.MemberCounter += 1
	-- Restore previous role when it is still valid and not explicitly held by
	-- another crew member; otherwise rely on fresh suggestions.
	local restoredRole: string? = nil
	local catalog = resolveCatalog(self)
	if type(record.RoleId) == "string" and catalog.IsValidRole(record.RoleId) then
		local roleTaken = false
		for otherId, assignment in pairs(self.Roles) do
			if otherId ~= userId and assignment.Explicit == true and assignment.RoleId == record.RoleId then
				roleTaken = true
				break
			end
		end
		if not roleTaken then
			restoredRole = record.RoleId
		end
	end
	if restoredRole ~= nil then
		local explicit = record.RoleSource == "Player"
		self.Roles[userId] = {
			UserId = userId,
			RoleId = restoredRole,
			AssignedAt = timestamp,
			Source = if explicit then "Player" else "Restored",
			Revision = 1,
			Explicit = explicit,
		}
	end
	self:ComputeRoleSuggestions(nil, timestamp)
	self:_bumpRevision()
	return true, nil, self:GetSnapshot(timestamp)
end

function CrewTaskBoard:SuggestRoles(context: any, now: any): { [number]: string }
	return self:ComputeRoleSuggestions(context, now)
end

function CrewTaskBoard:SetRole(userId: any, roleId: any, now: any, source: any): (boolean, string?)
	if not self:IsMember(userId) then
		return false, "NotCrewMember"
	end
	local catalog = resolveCatalog(self)
	local canonical = catalog.NormalizeRoleId(roleId)
	if canonical == nil then
		return false, "UnknownRole"
	end
	local previous = self.Roles[userId]
	local nextRevision = if previous ~= nil then previous.Revision + 1 else 1
	self.Roles[userId] = {
		UserId = userId,
		RoleId = canonical,
		AssignedAt = self:_now(now),
		Source = if source == "Host" or source == "Player" then source else "Player",
		Revision = nextRevision,
		Explicit = true,
	}
	self:ComputeRoleSuggestions(nil, self:_now(now))
	self:_bumpRevision()
	return true, nil
end

function CrewTaskBoard:ClearRole(userId: any, now: any): (boolean, string?)
	if not self:IsMember(userId) then
		return false, "NotCrewMember"
	end
	self.Roles[userId] = nil
	self:ComputeRoleSuggestions(nil, self:_now(now))
	self:_bumpRevision()
	return true, nil
end

function CrewTaskBoard:GetRoleAssignment(userId: any): any?
	local assignment = self.Roles[userId]
	if assignment == nil then
		return nil
	end
	return table.clone(assignment)
end

function CrewTaskBoard:GetRoleLabels(): { [number]: any }
	local catalog = resolveCatalog(self)
	local labels = {}
	for userId, assignment in pairs(self.Roles) do
		local role = catalog.Get(assignment.RoleId)
		labels[userId] = {
			RoleId = assignment.RoleId,
			DisplayName = role ~= nil and role.DisplayName or assignment.RoleId,
			ShortLabel = role ~= nil and role.ShortLabel or "CREW",
		}
	end
	return labels
end

function CrewTaskBoard:SetWaypoint(userId: any, input: any, now: any): (boolean, any?, string?)
	if not self:IsMember(userId) then
		return false, nil, "NotCrewMember"
	end
	if type(input) ~= "table" then
		return false, nil, "InvalidWaypoint"
	end
	local position = normalizePosition(input.Position)
	if position == nil then
		return false, nil, "InvalidPosition"
	end
	local label = sanitizeText(input.Label or "Crew waypoint", MaxLabelLength)
	if label == nil then
		return false, nil, "InvalidLabel"
	end
	local ttl = if isFiniteNumber(input.TTLSeconds)
		then math.clamp(input.TTLSeconds, MinWaypointTtlSeconds, MaxWaypointTtlSeconds)
		else DefaultWaypointTtlSeconds
	local timestamp = self:_now(now or input.Now)
	local waypointId = "WP_" .. tostring(userId)
	local previous = self.Waypoints[userId]
	local waypoint = {
		WaypointId = waypointId,
		OwnerUserId = userId,
		Label = label,
		Position = copyPosition(position),
		POIId = if type(input.POIId) == "string" and #input.POIId <= 32 then input.POIId else nil,
		ObjectiveId = if type(input.ObjectiveId) == "string" and #input.ObjectiveId <= 48 then input.ObjectiveId else nil,
		CreatedAt = timestamp,
		ExpiresAt = timestamp + ttl,
		Revision = if previous ~= nil then previous.Revision + 1 else 1,
	}
	self.Waypoints[userId] = waypoint
	self:_bumpRevision()
	return true, self:_cloneWaypoint(waypoint), nil
end

function CrewTaskBoard:_cloneWaypoint(waypoint: any): any
	return {
		WaypointId = waypoint.WaypointId,
		OwnerUserId = waypoint.OwnerUserId,
		Label = waypoint.Label,
		Position = copyPosition(waypoint.Position),
		POIId = waypoint.POIId,
		ObjectiveId = waypoint.ObjectiveId,
		CreatedAt = waypoint.CreatedAt,
		ExpiresAt = waypoint.ExpiresAt,
		Revision = waypoint.Revision,
	}
end

function CrewTaskBoard:ClearWaypoint(userId: any, waypointId: any): boolean
	if not isPositiveUserId(userId) then
		return false
	end
	local existing = self.Waypoints[userId]
	if existing == nil then
		return false
	end
	if waypointId ~= nil and existing.WaypointId ~= waypointId then
		return false
	end
	self.Waypoints[userId] = nil
	self:_bumpRevision()
	return true
end

function CrewTaskBoard:GetWaypoints(now: any): { any }
	local timestamp = self:_now(now)
	local out = {}
	for _, waypoint in pairs(self.Waypoints) do
		if timestamp < waypoint.ExpiresAt then
			table.insert(out, self:_cloneWaypoint(waypoint))
		end
	end
	table.sort(out, function(a, b)
		if a.CreatedAt ~= b.CreatedAt then
			return a.CreatedAt < b.CreatedAt
		end
		return a.WaypointId < b.WaypointId
	end)
	return out
end

function CrewTaskBoard:UpsertTask(taskId: any, task: any, now: any): (boolean, any?, string?)
	if type(taskId) ~= "string" or #taskId < 1 or #taskId > MaxTaskIdLength then
		return false, nil, "InvalidTaskId"
	end
	if type(task) ~= "table" then
		return false, nil, "InvalidTask"
	end
	local kind = TaskKinds[task.Kind]
	if kind == nil then
		return false, nil, "InvalidTaskKind"
	end
	local title = sanitizeText(task.Title, MaxTaskTitleLength)
	if title == nil then
		return false, nil, "InvalidTaskTitle"
	end
	local body = ""
	if task.Body ~= nil then
		body = sanitizeText(task.Body, MaxTaskBodyLength) or ""
	end
	local status = if task.Status == nil then "Active" else task.Status
	if TaskStatuses[status] ~= true then
		return false, nil, "InvalidTaskStatus"
	end
	local progress = if task.Progress == nil then 0 else task.Progress
	local target = task.Target
	if not isFiniteNumber(progress) or progress < 0 then
		return false, nil, "InvalidTaskProgress"
	end
	if target ~= nil and (not isFiniteNumber(target) or target <= 0) then
		return false, nil, "InvalidTaskTarget"
	end
	local timestamp = self:_now(now)
	local previous = self.Tasks[taskId]
	if previous == nil and next(self.Tasks) ~= nil then
		local count = 0
		for _ in pairs(self.Tasks) do
			count += 1
		end
		if count >= MaxTasks then
			return false, nil, "TaskBoardFull"
		end
	end
	local expiresAt = task.ExpiresAt
	if expiresAt ~= nil and not isFiniteNumber(expiresAt) then
		return false, nil, "InvalidTaskExpiry"
	end
	local priority = if isFiniteInteger(task.Priority) then math.clamp(task.Priority, 1, 3) else kind.Priority
	local record = {
		TaskId = taskId,
		Kind = kind.Id,
		Title = title,
		Body = body,
		Progress = progress,
		Target = if target ~= nil then math.max(progress, target) else nil,
		Status = status,
		Priority = priority,
		POIId = if type(task.POIId) == "string" and #task.POIId <= 32 then task.POIId else nil,
		ObjectiveInstanceId = if type(task.ObjectiveInstanceId) == "string" and #task.ObjectiveInstanceId <= 64
			then task.ObjectiveInstanceId
			else nil,
		CreatedAt = if previous ~= nil then previous.CreatedAt else timestamp,
		UpdatedAt = timestamp,
		ExpiresAt = expiresAt,
		Revision = if previous ~= nil then previous.Revision + 1 else 1,
	}
	self.Tasks[taskId] = record
	local orderIndex = table.find(self.TaskOrder, taskId)
	if orderIndex == nil then
		table.insert(self.TaskOrder, taskId)
	end
	self:_bumpRevision()
	return true, table.clone(record), nil
end

function CrewTaskBoard:RemoveTask(taskId: any): boolean
	if type(taskId) ~= "string" or self.Tasks[taskId] == nil then
		return false
	end
	self.Tasks[taskId] = nil
	local index = table.find(self.TaskOrder, taskId)
	if index ~= nil then
		table.remove(self.TaskOrder, index)
	end
	self:_bumpRevision()
	return true
end

function CrewTaskBoard:GetAllActiveTasks(now: any): { any }
	local timestamp = self:_now(now)
	local out = {}
	for _, taskId in ipairs(self.TaskOrder) do
		local task = self.Tasks[taskId]
		if task ~= nil and task.Status == "Active" and (task.ExpiresAt == nil or timestamp < task.ExpiresAt) then
			table.insert(out, table.clone(task))
		end
	end
	table.sort(out, function(a, b)
		if a.Priority ~= b.Priority then
			return a.Priority < b.Priority
		end
		if a.CreatedAt ~= b.CreatedAt then
			return a.CreatedAt < b.CreatedAt
		end
		return a.TaskId < b.TaskId
	end)
	return out
end

-- Compact 3-row task board: current objective, critical ship task, next
-- optional opportunity (sorted by priority).
function CrewTaskBoard:GetTaskBoard(now: any): { any }
	local active = self:GetAllActiveTasks(now)
	local rows = {}
	for index = 1, math.min(#active, VisibleTaskRows) do
		table.insert(rows, active[index])
	end
	return rows
end

function CrewTaskBoard:RecordContribution(userId: any, kind: any, amount: any, refId: any, now: any): (boolean, string?, any?)
	if not self:IsMember(userId) then
		return false, "NotCrewMember", nil
	end
	if type(kind) ~= "string" or ContributionKinds[kind] ~= true then
		return false, "InvalidContributionKind", nil
	end
	local increment = if amount == nil then 1 else amount
	if not isFiniteInteger(increment) or increment < 1 or increment > MaxContributionAmount then
		return false, "InvalidContributionAmount", nil
	end
	if refId ~= nil then
		if type(refId) ~= "string" or #refId < 1 or #refId > MaxRefIdLength then
			return false, "InvalidContributionRef", nil
		end
		local key = tostring(userId) .. ":" .. kind .. ":" .. refId
		if self.ContributionKeys[key] == true then
			return false, "DuplicateContribution", nil
		end
		self.ContributionKeys[key] = true
	end
	local timestamp = self:_now(now)
	local member = self.Members[userId]
	local record = self.Contributions[userId]
	if record == nil then
		record = {
			UserId = userId,
			DisplayName = if member ~= nil then member.DisplayName else tostring(userId),
			Totals = {},
			Count = 0,
			LastAt = timestamp,
		}
		self.Contributions[userId] = record
	end
	record.Totals[kind] = (record.Totals[kind] or 0) + increment
	record.Count += 1
	record.LastAt = timestamp
	table.insert(self.ContributionLog, {
		UserId = userId,
		Kind = kind,
		Amount = increment,
		RefId = refId,
		At = timestamp,
	})
	while #self.ContributionLog > MaxContributionLog do
		table.remove(self.ContributionLog, 1)
	end
	self:_bumpRevision()
	return true, nil, {
		UserId = userId,
		Kind = kind,
		Amount = increment,
		Total = record.Totals[kind],
	}
end

function CrewTaskBoard:GetContributions(): { any }
	local out = {}
	for _, record in pairs(self.Contributions) do
		local totals = {}
		for kind, amount in pairs(record.Totals) do
			totals[kind] = amount
		end
		table.insert(out, {
			UserId = record.UserId,
			DisplayName = record.DisplayName,
			Totals = totals,
			Count = record.Count,
			LastAt = record.LastAt,
		})
	end
	table.sort(out, function(a, b)
		return a.UserId < b.UserId
	end)
	return out
end

function CrewTaskBoard:Tick(now: any): any
	local timestamp = self:_now(now)
	local changed = false
	local expiredWaypoints = 0
	for userId, waypoint in pairs(self.Waypoints) do
		if timestamp >= waypoint.ExpiresAt then
			self.Waypoints[userId] = nil
			expiredWaypoints += 1
			changed = true
		end
	end
	local expiredTasks = 0
	for taskId, task in pairs(self.Tasks) do
		if task.Status == "Active" and task.ExpiresAt ~= nil and timestamp >= task.ExpiresAt then
			task.Status = "Expired"
			task.Revision += 1
			expiredTasks += 1
			changed = true
		end
	end
	local expiredDisconnected = 0
	for userId, record in pairs(self.Disconnected) do
		if timestamp > record.GraceUntil then
			self.Disconnected[userId] = nil
			expiredDisconnected += 1
			changed = true
		end
	end
	if changed then
		self:_bumpRevision()
	end
	return {
		ExpiredWaypoints = expiredWaypoints,
		ExpiredTasks = expiredTasks,
		ExpiredDisconnected = expiredDisconnected,
	}
end

function CrewTaskBoard:RemovePlayer(userId: any, now: any, graceSeconds: any): (boolean, any?)
	return self:RemoveMember(userId, now, graceSeconds)
end

function CrewTaskBoard:GetMemberList(): { any }
	local out = {}
	for _, userId in ipairs(self:_sortedMemberIds()) do
		local member = self.Members[userId]
		table.insert(out, {
			UserId = member.UserId,
			DisplayName = member.DisplayName,
			JoinedAt = member.JoinedAt,
		})
	end
	return out
end

function CrewTaskBoard:GetDisconnectedRecord(userId: any): any?
	local record = self.Disconnected[userId]
	if record == nil then
		return nil
	end
	return table.clone(record)
end

function CrewTaskBoard:GetSnapshot(now: any): any
	local timestamp = self:_now(now)
	local members = self:GetMemberList()
	local roles = {}
	for userId, assignment in pairs(self.Roles) do
		roles[userId] = table.clone(assignment)
	end
	local suggested = {}
	for userId, roleId in pairs(self.SuggestedRoles) do
		suggested[userId] = roleId
	end
	local disconnectedCount = 0
	for _ in pairs(self.Disconnected) do
		disconnectedCount += 1
	end
	return {
		SessionId = self.SessionId,
		Revision = self.Revision,
		Members = members,
		Roles = roles,
		SuggestedRoles = suggested,
		RoleLabels = self:GetRoleLabels(),
		Waypoints = self:GetWaypoints(timestamp),
		Tasks = self:GetTaskBoard(timestamp),
		AllActiveTasks = self:GetAllActiveTasks(timestamp),
		Contributions = self:GetContributions(),
		DisconnectedCount = disconnectedCount,
	}
end

CrewTaskBoard.TaskKinds = TaskKinds
CrewTaskBoard.TaskStatuses = TaskStatuses
CrewTaskBoard.ContributionKinds = ContributionKinds
CrewTaskBoard.Limits = table.freeze({
	MaxWaypointTtlSeconds = MaxWaypointTtlSeconds,
	MinWaypointTtlSeconds = MinWaypointTtlSeconds,
	DefaultWaypointTtlSeconds = DefaultWaypointTtlSeconds,
	VisibleTaskRows = VisibleTaskRows,
	MaxTasks = MaxTasks,
	MaxContributionAmount = MaxContributionAmount,
	DefaultDisconnectGraceSeconds = DefaultDisconnectGraceSeconds,
})

return table.freeze(CrewTaskBoard)
