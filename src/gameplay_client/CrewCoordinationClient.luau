--!strict
--[[
CrewCoordinationClient - read-only client mirror of CrewCoordinationService
state (roles, station occupancy, shared waypoints, compact 3-row task board,
contributions) plus typed request helpers for the optional
CrewCoordinationRequest remote. Sends only allowlisted action tables; server
validates session, role, station access and rate limits. Never mutates local
authoritative state optimistically and never records contributions or rewards.
]]

local Workspace: any = nil
pcall(function()
	Workspace = game:GetService("Workspace")
end)

local CrewCoordinationClient = {}
CrewCoordinationClient.__index = CrewCoordinationClient

local MaxMembers = 8
local MaxWaypoints = 8
local MaxTasks = 3
local MaxContributions = 8
local MaxOccupancy = 12
local MaxLabelLength = 48
local MaxNameLength = 32
local MaxRoleLength = 24
local ActionCooldownSeconds = 0.2

local ClientActions = {
	SetRole = true,
	ClearRole = true,
	SetWaypoint = true,
	ClearWaypoint = true,
	AcquireStation = true,
	RenewStation = true,
	ReleaseStation = true,
	RequestSnapshot = true,
}

local function isFiniteNumber(value: any): boolean
	return type(value) == "number" and value == value and value ~= math.huge and value ~= -math.huge
end

local function isPositiveInteger(value: any): boolean
	return isFiniteNumber(value) and value == math.floor(value) and value > 0
end

local function sanitizeString(value: any, maxLength: number): string?
	if type(value) ~= "string" then
		return nil
	end
	local trimmed = string.match(value, "^%s*(.-)%s*$")
	if trimmed == nil or trimmed == "" then
		return nil
	end
	trimmed = string.gsub(trimmed, "[%c]", " ")
	if #trimmed > maxLength then
		trimmed = string.sub(trimmed, 1, maxLength)
	end
	return trimmed
end

local function sanitizePosition(position: any): { X: number, Y: number, Z: number }?
	if type(position) ~= "table" then
		return nil
	end
	local x, y, z = tonumber(position.X), tonumber(position.Y), tonumber(position.Z)
	if not isFiniteNumber(x) or not isFiniteNumber(y) or not isFiniteNumber(z) then
		return nil
	end
	return { X = x, Y = y, Z = z }
end

local function cloneTable(source: any): any
	if type(source) ~= "table" then
		return source
	end
	local out = {}
	for key, value in pairs(source) do
		if type(value) == "table" then
			out[key] = cloneTable(value)
		else
			out[key] = value
		end
	end
	return out
end

local function sanitizeTask(raw: any): any?
	if type(raw) ~= "table" then
		return nil
	end
	local taskId = sanitizeString(raw.TaskId, 32)
	local title = sanitizeString(raw.Title, 64)
	if taskId == nil or title == nil then
		return nil
	end
	local status = sanitizeString(raw.Status, 16) or "Active"
	if status ~= "Active" and status ~= "Done" and status ~= "Failed" and status ~= "Expired" then
		return nil
	end
	return {
		TaskId = taskId,
		Kind = sanitizeString(raw.Kind, 16) or "Objective",
		Title = title,
		Body = sanitizeString(raw.Body, 120) or "",
		Progress = if isFiniteNumber(raw.Progress) then math.max(0, math.floor(raw.Progress)) else 0,
		Target = if isFiniteNumber(raw.Target) and raw.Target > 0 then math.floor(raw.Target) else nil,
		Status = status,
		Priority = if isFiniteNumber(raw.Priority) then math.clamp(math.floor(raw.Priority), 1, 3) else 2,
		POIId = sanitizeString(raw.POIId, 32),
		ObjectiveInstanceId = sanitizeString(raw.ObjectiveInstanceId, 64),
		ExpiresAt = if isFiniteNumber(raw.ExpiresAt) then raw.ExpiresAt else nil,
		Revision = if isFiniteNumber(raw.Revision) then math.floor(raw.Revision) else 0,
	}
end

local function sanitizeWaypoint(raw: any): any?
	if type(raw) ~= "table" then
		return nil
	end
	local position = sanitizePosition(raw.Position)
	if position == nil then
		return nil
	end
	local ownerId = raw.OwnerUserId
	if not isPositiveInteger(ownerId) then
		return nil
	end
	return {
		WaypointId = sanitizeString(raw.WaypointId, 48) or ("WP_" .. tostring(ownerId)),
		OwnerUserId = ownerId,
		Label = sanitizeString(raw.Label, MaxLabelLength) or "Crew waypoint",
		Position = position,
		POIId = sanitizeString(raw.POIId, 32),
		ObjectiveId = sanitizeString(raw.ObjectiveId, 48),
		CreatedAt = if isFiniteNumber(raw.CreatedAt) then raw.CreatedAt else 0,
		ExpiresAt = if isFiniteNumber(raw.ExpiresAt) then raw.ExpiresAt else 0,
	}
end

local function sanitizeOccupancy(raw: any): any?
	if type(raw) ~= "table" then
		return nil
	end
	local stationId = sanitizeString(raw.StationId, 48)
	local userId = raw.UserId
	if stationId == nil or not isPositiveInteger(userId) then
		return nil
	end
	return {
		StationId = stationId,
		StationLabel = sanitizeString(raw.StationLabel or raw.DisplayName, 48) or stationId,
		UserId = userId,
		OccupantName = sanitizeString(raw.OccupantName, MaxNameLength) or ("Crew " .. tostring(userId)),
		RoleShortLabel = sanitizeString(raw.RoleShortLabel, 12),
		Label = sanitizeString(raw.Label, 64) or (string.upper(stationId) .. " — occupied"),
		Generation = if isPositiveInteger(raw.Generation) then raw.Generation else 0,
		ExpiresAt = if isFiniteNumber(raw.ExpiresAt) then raw.ExpiresAt else 0,
		AllowsAssistants = raw.AllowsAssistants == true,
	}
end

local function sanitizeCrewState(raw: any): any
	local out = {
		Members = {},
		Roles = {},
		RoleLabels = {},
		Waypoints = {},
		Tasks = {},
		AllActiveTasks = {},
		Contributions = {},
		DisconnectedCount = 0,
	}
	if type(raw) ~= "table" then
		return out
	end
	if type(raw.Members) == "table" then
		for _, member in ipairs(raw.Members) do
			if #out.Members >= MaxMembers then
				break
			end
			if type(member) == "table" and isPositiveInteger(member.UserId) then
				table.insert(out.Members, {
					UserId = member.UserId,
					DisplayName = sanitizeString(member.DisplayName, MaxNameLength) or ("Crew " .. tostring(member.UserId)),
					JoinedAt = if isFiniteNumber(member.JoinedAt) then member.JoinedAt else 0,
				})
			end
		end
	end
	if type(raw.Roles) == "table" then
		for userId, assignment in pairs(raw.Roles) do
			if isPositiveInteger(userId) and type(assignment) == "table" then
				local roleId = sanitizeString(assignment.RoleId, MaxRoleLength)
				if roleId ~= nil then
					out.Roles[userId] = {
						UserId = userId,
						RoleId = roleId,
						AssignedAt = if isFiniteNumber(assignment.AssignedAt) then assignment.AssignedAt else 0,
						Source = sanitizeString(assignment.Source, 16) or "Suggested",
						Revision = if isFiniteNumber(assignment.Revision) then math.floor(assignment.Revision) else 0,
					}
				end
			end
		end
	end
	if type(raw.RoleLabels) == "table" then
		for userId, label in pairs(raw.RoleLabels) do
			if isPositiveInteger(userId) and type(label) == "table" then
				out.RoleLabels[userId] = {
					RoleId = sanitizeString(label.RoleId, MaxRoleLength),
					DisplayName = sanitizeString(label.DisplayName, MaxNameLength),
					ShortLabel = sanitizeString(label.ShortLabel, 8),
				}
			end
		end
	end
	if type(raw.Waypoints) == "table" then
		for _, waypoint in ipairs(raw.Waypoints) do
			if #out.Waypoints >= MaxWaypoints then
				break
			end
			local sanitized = sanitizeWaypoint(waypoint)
			if sanitized ~= nil then
				table.insert(out.Waypoints, sanitized)
			end
		end
	end
	if type(raw.Tasks) == "table" then
		for _, task in ipairs(raw.Tasks) do
			if #out.Tasks >= MaxTasks then
				break
			end
			local sanitized = sanitizeTask(task)
			if sanitized ~= nil then
				table.insert(out.Tasks, sanitized)
			end
		end
	end
	if type(raw.AllActiveTasks) == "table" then
		for _, task in ipairs(raw.AllActiveTasks) do
			local sanitized = sanitizeTask(task)
			if sanitized ~= nil and #out.AllActiveTasks < 12 then
				table.insert(out.AllActiveTasks, sanitized)
			end
		end
	end
	if type(raw.Contributions) == "table" then
		for _, contribution in ipairs(raw.Contributions) do
			if #out.Contributions >= MaxContributions then
				break
			end
			if type(contribution) == "table" and isPositiveInteger(contribution.UserId) then
				local totals = {}
				if type(contribution.Totals) == "table" then
					for kind, amount in pairs(contribution.Totals) do
						if type(kind) == "string" and #kind <= 32 and isFiniteNumber(amount) then
							totals[string.sub(kind, 1, 32)] = math.max(0, math.floor(amount))
						end
					end
				end
				table.insert(out.Contributions, {
					UserId = contribution.UserId,
					DisplayName = sanitizeString(contribution.DisplayName, MaxNameLength) or ("Crew " .. tostring(contribution.UserId)),
					Count = if isFiniteNumber(contribution.Count) then math.max(0, math.floor(contribution.Count)) else 0,
					Totals = totals,
					LastAt = if isFiniteNumber(contribution.LastAt) then contribution.LastAt else 0,
				})
			end
		end
	end
	if isFiniteNumber(raw.DisconnectedCount) then
		out.DisconnectedCount = math.max(0, math.floor(raw.DisconnectedCount))
	end
	return out
end

function CrewCoordinationClient.new(remotes: any, shared: any?, opts: any?)
	if type(remotes) == "table" and remotes.Remotes ~= nil then
		opts = remotes
		remotes = opts.Remotes
		shared = opts.Shared or shared
	end
	local self = setmetatable({}, CrewCoordinationClient)
	self.Remotes = if type(remotes) == "table" then remotes else {}
	self.Shared = if type(shared) == "table" then shared else {}
	self.Options = if type(opts) == "table" then opts else {}
	self.CrewRoleCatalog = self.Shared.CrewRoleCatalog
	self.State = {
		SessionId = nil,
		Revision = -1,
		BoardRevision = -1,
		ServerTime = 0,
		HelmGeneration = 0,
		Crew = sanitizeCrewState(nil),
		Occupancy = {},
		OccupancyById = {},
		StationSummary = {},
	}
	self.LastRequestAt = -math.huge
	self.PendingRequests = {}
	self.Connections = {}
	self.Panel = nil
	self.PanelRows = {}
	self:_bind()
	if self.Options.Gui ~= nil then
		pcall(function()
			self:CreatePanel(self.Options.Gui, self.Options.Coordinator)
		end)
	end
	return self
end

function CrewCoordinationClient:_bind()
	local remotes = self.Remotes
	if remotes.CrewCoordinationState ~= nil and remotes.CrewCoordinationState.OnClientEvent ~= nil then
		pcall(function()
			table.insert(self.Connections, remotes.CrewCoordinationState.OnClientEvent:Connect(function(payload)
				self:ApplySnapshot(payload)
			end))
		end)
	end
	if remotes.VoyagePhaseChanged ~= nil and remotes.VoyagePhaseChanged.OnClientEvent ~= nil then
		pcall(function()
			table.insert(self.Connections, remotes.VoyagePhaseChanged.OnClientEvent:Connect(function(payload)
				if type(payload) == "table" and (payload.Phase == "Closed" or payload.Phase == "Aborted") then
					self:Clear("VoyageEnded")
				end
			end))
		end)
	end
end

function CrewCoordinationClient:ApplySnapshot(payload: any): boolean
	if type(payload) ~= "table" or payload.Available == false then
		return false
	end
	local sessionId = sanitizeString(payload.SessionId, 64)
	if sessionId == nil then
		return false
	end
	local revision = if isFiniteNumber(payload.Revision) then math.floor(payload.Revision) else 0
	if sessionId == self.State.SessionId and revision < self.State.Revision then
		return false
	end
	local occupancy = {}
	local occupancyById = {}
	if type(payload.Occupancy) == "table" then
		for _, raw in ipairs(payload.Occupancy) do
			if #occupancy >= MaxOccupancy then
				break
			end
			local entry = sanitizeOccupancy(raw)
			if entry ~= nil and occupancyById[entry.StationId] == nil then
				table.insert(occupancy, entry)
				occupancyById[entry.StationId] = entry
			end
		end
	end
	local stationSummary = {}
	if type(payload.StationSummary) == "table" then
		for stationId, raw in pairs(payload.StationSummary) do
			if type(stationId) == "string" and #stationId <= 48 and type(raw) == "table" then
				stationSummary[stationId] = {
					StationId = stationId,
					DisplayName = sanitizeString(raw.DisplayName, 48) or stationId,
					Occupied = raw.Occupied == true,
					Label = sanitizeString(raw.Label, 64) or string.upper(stationId),
					UserId = if isPositiveInteger(raw.UserId) then raw.UserId else nil,
					OccupantName = sanitizeString(raw.OccupantName, MaxNameLength),
					RoleShortLabel = sanitizeString(raw.RoleShortLabel, 12),
					Generation = if isPositiveInteger(raw.Generation) then raw.Generation else 0,
					ExpiresAt = if isFiniteNumber(raw.ExpiresAt) then raw.ExpiresAt else nil,
					AllowsAssistants = raw.AllowsAssistants == true,
				}
			end
		end
	end
	self.State = {
		SessionId = sessionId,
		Revision = revision,
		BoardRevision = if isFiniteNumber(payload.BoardRevision) then math.floor(payload.BoardRevision) else 0,
		ServerTime = if isFiniteNumber(payload.ServerTime) then payload.ServerTime else 0,
		HelmGeneration = if isPositiveInteger(payload.HelmGeneration) then payload.HelmGeneration else 0,
		Crew = sanitizeCrewState(payload.Crew),
		Occupancy = occupancy,
		OccupancyById = occupancyById,
		StationSummary = stationSummary,
	}
	if type(self.Options.OnStateChanged) == "function" then
		pcall(self.Options.OnStateChanged, self:GetState())
	end
	self:_updatePanel()
	return true
end

function CrewCoordinationClient:Clear(reason: any?): ()
	self.State = {
		SessionId = nil,
		Revision = -1,
		BoardRevision = -1,
		ServerTime = 0,
		HelmGeneration = 0,
		Crew = sanitizeCrewState(nil),
		Occupancy = {},
		OccupancyById = {},
		StationSummary = {},
	}
	self.PendingRequests = {}
	self.LastReason = tostring(reason or "Cleared")
	if type(self.Options.OnStateChanged) == "function" then
		pcall(self.Options.OnStateChanged, self:GetState())
	end
	self:_updatePanel()
end

function CrewCoordinationClient:GetState(): any
	return cloneTable(self.State)
end

function CrewCoordinationClient:GetMembers(): { any }
	return cloneTable(self.State.Crew.Members)
end

function CrewCoordinationClient:GetRoles(): { [number]: any }
	return cloneTable(self.State.Crew.Roles)
end

function CrewCoordinationClient:GetRoleFor(userId: any): any?
	if not isPositiveInteger(userId) then
		return nil
	end
	local assignment = self.State.Crew.Roles[userId]
	if assignment == nil then
		return nil
	end
	local label = self.State.Crew.RoleLabels[userId]
	return {
		UserId = userId,
		RoleId = assignment.RoleId,
		DisplayName = if label ~= nil then label.DisplayName else assignment.RoleId,
		ShortLabel = if label ~= nil then label.ShortLabel else nil,
		Source = assignment.Source,
	}
end

function CrewCoordinationClient:GetTaskRows(): { any }
	return cloneTable(self.State.Crew.Tasks)
end

function CrewCoordinationClient:GetWaypoints(): { any }
	return cloneTable(self.State.Crew.Waypoints)
end

function CrewCoordinationClient:GetContributions(): { any }
	return cloneTable(self.State.Crew.Contributions)
end

function CrewCoordinationClient:GetOccupancy(): { any }
	return cloneTable(self.State.Occupancy)
end

function CrewCoordinationClient:GetOccupancyFor(stationId: any): any?
	if type(stationId) ~= "string" then
		return nil
	end
	local entry = self.State.OccupancyById[stationId]
	if entry ~= nil then
		return cloneTable(entry)
	end
	local summary = self.State.StationSummary[stationId]
	if summary ~= nil and summary.Occupied then
		return cloneTable(summary)
	end
	return nil
end

function CrewCoordinationClient:GetOccupancyLabel(stationId: any): string
	local entry = self:GetOccupancyFor(stationId)
	if entry ~= nil then
		return tostring(entry.Label or (string.upper(tostring(stationId)) .. " — occupied"))
	end
	if type(stationId) == "string" then
		return string.upper(stationId) .. " — free"
	end
	return "STATION — free"
end

function CrewCoordinationClient:_send(action: string, fields: any?): boolean
	if ClientActions[action] ~= true then
		return false
	end
	local remote = self.Remotes.CrewCoordinationRequest
	if remote == nil then
		return false
	end
	local payload: any = { Action = action }
	if type(fields) == "table" then
		for key, value in pairs(fields) do
			payload[key] = value
		end
	end
	local ok = pcall(function()
		remote:FireServer(payload)
	end)
	if ok then
		self.LastRequestAt = os.clock()
	end
	return ok
end

function CrewCoordinationClient:_throttled(action: string, fields: any?): boolean
	local now = os.clock()
	if now - self.LastRequestAt < ActionCooldownSeconds then
		return false
	end
	return self:_send(action, fields)
end

function CrewCoordinationClient:RequestSnapshot(): boolean
	if self:_send("RequestSnapshot", nil) then
		return true
	end
	if self.Remotes.RequestGameplayState ~= nil and os.clock() - self.LastRequestAt >= ActionCooldownSeconds then
		local ok = pcall(function()
			self.Remotes.RequestGameplayState:FireServer()
		end)
		if ok then
			self.LastRequestAt = os.clock()
		end
		return ok
	end
	return false
end

function CrewCoordinationClient:SetRole(roleId: any): boolean
	if type(roleId) ~= "string" or #roleId < 1 or #roleId > MaxRoleLength then
		return false
	end
	return self:_throttled("SetRole", { RoleId = roleId })
end

function CrewCoordinationClient:ClearRole(): boolean
	return self:_throttled("ClearRole", nil)
end

function CrewCoordinationClient:SetWaypoint(input: any): boolean
	if type(input) ~= "table" then
		return false
	end
	local position = sanitizePosition(input.Position)
	if position == nil then
		return false
	end
	local label = sanitizeString(input.Label or "Crew waypoint", MaxLabelLength)
	if label == nil then
		return false
	end
	local fields: any = { Label = label, Position = position }
	if type(input.POIId) == "string" and #input.POIId <= 32 then
		fields.POIId = input.POIId
	end
	if type(input.ObjectiveId) == "string" and #input.ObjectiveId <= 48 then
		fields.ObjectiveId = input.ObjectiveId
	end
	if isFiniteNumber(input.TTLSeconds) then
		fields.TTLSeconds = math.clamp(input.TTLSeconds, 5, 300)
	end
	return self:_throttled("SetWaypoint", fields)
end

function CrewCoordinationClient:ClearWaypoint(): boolean
	return self:_throttled("ClearWaypoint", nil)
end

function CrewCoordinationClient:AcquireStation(stationId: any): boolean
	if type(stationId) ~= "string" or #stationId < 1 or #stationId > 48 then
		return false
	end
	return self:_throttled("AcquireStation", { StationId = stationId })
end

function CrewCoordinationClient:RenewStation(stationId: any, generation: any?): boolean
	if type(stationId) ~= "string" or #stationId < 1 or #stationId > 48 then
		return false
	end
	if generation ~= nil and not isPositiveInteger(generation) then
		return false
	end
	return self:_throttled("RenewStation", { StationId = stationId, Generation = generation })
end

function CrewCoordinationClient:ReleaseStation(stationId: any?): boolean
	if stationId ~= nil and (type(stationId) ~= "string" or #stationId < 1 or #stationId > 48) then
		return false
	end
	return self:_throttled("ReleaseStation", { StationId = stationId })
end

-- Serializable HUD model: up to three task rows + visible occupancy labels.
function CrewCoordinationClient:GetHudModel(): any
	local rows = {}
	for _, task in ipairs(self.State.Crew.Tasks) do
		if #rows >= 3 then
			break
		end
		local text = task.Title
		if task.Target ~= nil then
			text = string.format("%s (%d/%d)", task.Title, task.Progress, math.max(1, task.Target))
		elseif task.Body ~= "" then
			text = task.Title .. " · " .. task.Body
		end
		table.insert(rows, {
			Kind = task.Kind,
			TaskId = task.TaskId,
			Title = task.Title,
			Text = text,
			Progress = task.Progress,
			Target = task.Target,
			Status = task.Status,
		})
	end
	local occupancyLabels = {}
	for _, entry in ipairs(self.State.Occupancy) do
		table.insert(occupancyLabels, {
			StationId = entry.StationId,
			Label = entry.Label,
			UserId = entry.UserId,
			Generation = entry.Generation,
		})
	end
	return {
		SessionId = self.State.SessionId,
		Revision = self.State.Revision,
		Rows = rows,
		Occupancy = occupancyLabels,
		Waypoints = cloneTable(self.State.Crew.Waypoints),
		Visible = #rows > 0 or #occupancyLabels > 0,
	}
end

function CrewCoordinationClient:CreatePanel(gui: any, coordinator: any?): any?
	if gui == nil then
		return nil
	end
	if self.Panel ~= nil and self.Panel.Parent ~= nil then
		return self.Panel
	end
	local okCreate, panel = pcall(function()
		local frame = Instance.new("Frame")
		frame.Name = "CrewTaskBoardHud"
		frame.AnchorPoint = Vector2.new(1, 0)
		frame.Position = UDim2.new(1, -12, 0, 182)
		frame.Size = UDim2.new(0, 240, 0, 0)
		frame.AutomaticSize = Enum.AutomaticSize.Y
		frame.BackgroundColor3 = Color3.fromRGB(36, 27, 24)
		frame.BackgroundTransparency = 0.14
		frame.BorderSizePixel = 0
		frame.Visible = false
		frame.Parent = gui
		local corner = Instance.new("UICorner")
		corner.CornerRadius = UDim.new(0, 8)
		corner.Parent = frame
		local layout = Instance.new("UIListLayout")
		layout.Padding = UDim.new(0, 2)
		layout.Parent = frame
		local header = Instance.new("TextLabel")
		header.BackgroundTransparency = 1
		header.Size = UDim2.new(1, -12, 0, 18)
		header.Font = Enum.Font.Garamond
		header.TextSize = 12
		header.TextColor3 = Color3.fromRGB(201, 158, 82)
		header.TextXAlignment = Enum.TextXAlignment.Left
		header.Text = "CREW BOARD"
		header.Parent = frame
		local rows = {}
		for index = 1, 3 do
			local label = Instance.new("TextLabel")
			label.Name = "Row" .. tostring(index)
			label.BackgroundTransparency = 1
			label.Size = UDim2.new(1, -12, 0, 18)
			label.Font = Enum.Font.Garamond
			label.TextSize = 12
			label.TextColor3 = Color3.fromRGB(216, 200, 164)
			label.TextXAlignment = Enum.TextXAlignment.Left
			label.TextTruncate = Enum.TextTruncate.AtEnd
			label.Text = ""
			label.Parent = frame
			rows[index] = label
		end
		local occupancyLabel = Instance.new("TextLabel")
		occupancyLabel.Name = "Occupancy"
		occupancyLabel.BackgroundTransparency = 1
		occupancyLabel.Size = UDim2.new(1, -12, 0, 16)
		occupancyLabel.Font = Enum.Font.Garamond
		occupancyLabel.TextSize = 11
		occupancyLabel.TextColor3 = Color3.fromRGB(170, 160, 138)
		occupancyLabel.TextXAlignment = Enum.TextXAlignment.Left
		occupancyLabel.Text = ""
		occupancyLabel.Parent = frame
		return { Frame = frame, Rows = rows, Occupancy = occupancyLabel }
	end)
	if not okCreate or panel == nil then
		return nil
	end
	self.Panel = panel.Frame
	self.PanelRows = panel.Rows
	self.PanelOccupancy = panel.Occupancy
	self.Coordinator = coordinator
	self:_updatePanel()
	return self.Panel
end

function CrewCoordinationClient:_updatePanel(): ()
	if self.Panel == nil or self.Panel.Parent == nil then
		return
	end
	local model = self:GetHudModel()
	local hasRows = #model.Rows > 0
	self.Panel.Visible = model.Visible
	for index, label in ipairs(self.PanelRows) do
		local row = model.Rows[index]
		label.Text = if row ~= nil then tostring(row.Text or "") else ""
		label.Visible = row ~= nil
	end
	local occupancyParts = {}
	for index = 1, math.min(#model.Occupancy, 3) do
		table.insert(occupancyParts, model.Occupancy[index].Label)
	end
	if self.PanelOccupancy ~= nil then
		self.PanelOccupancy.Text = table.concat(occupancyParts, "  ·  ")
		self.PanelOccupancy.Visible = #occupancyParts > 0
	end
	if self.Coordinator ~= nil and type(self.Coordinator.set) == "function" then
		pcall(self.Coordinator.set, self.Coordinator, "CrewTaskBoard", model.Visible or hasRows)
	end
end

function CrewCoordinationClient:Update(): ()
	self:_updatePanel()
end

function CrewCoordinationClient:Destroy(): ()
	for _, connection in ipairs(self.Connections) do
		pcall(function()
			connection:Disconnect()
		end)
	end
	table.clear(self.Connections)
	if self.Panel ~= nil then
		pcall(function()
			self.Panel:Destroy()
		end)
		self.Panel = nil
	end
	self.PanelRows = {}
	self.PanelOccupancy = nil
end

return CrewCoordinationClient
