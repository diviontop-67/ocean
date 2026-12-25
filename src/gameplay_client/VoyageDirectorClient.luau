--!strict
--[[
VoyageDirectorClient - read-only client mirror of server objective state.
Listens to the optional VoyageObjectiveState RemoteEvent and mirrors
SeaEventNotice notification fields; never decides progress, completion,
rewards or objective selection. Provides a compact HUD model (up to three
rows: current objective/progress, waypoint, latest notice). All state comes
from the server snapshot.
]]

local Workspace: any = nil
pcall(function()
	Workspace = game:GetService("Workspace")
end)

local VoyageDirectorClient = {}
VoyageDirectorClient.__index = VoyageDirectorClient

local MaxObjectives = 12
local MaxTitleLength = 64
local MaxDescriptionLength = 200
local MaxNoticeLength = 96
local NoticeKinds = {
	ObjectiveOffered = true,
	ObjectiveAccepted = true,
	ObjectiveProgress = true,
	ObjectiveCompleted = true,
	ObjectiveExpired = true,
	ObjectiveFailed = true,
}

local ActiveStates = { Offered = true, Active = true }
local TerminalStates = { Completed = true, Expired = true, Failed = true }

local function isFiniteNumber(value: any): boolean
	return type(value) == "number" and value == value and value ~= math.huge and value ~= -math.huge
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

local function sanitizeWaypoint(waypoint: any): any?
	if type(waypoint) ~= "table" then
		return nil
	end
	local position = sanitizePosition(waypoint.Position)
	if position == nil then
		return nil
	end
	return {
		POIId = sanitizeString(waypoint.POIId, 32),
		WaypointKey = sanitizeString(waypoint.WaypointKey, 48),
		EventId = sanitizeString(waypoint.EventId, 64),
		Position = position,
		Radius = if isFiniteNumber(waypoint.Radius) and waypoint.Radius > 0 and waypoint.Radius <= 2000 then waypoint.Radius else 60,
	}
end

local function sanitizeObjective(raw: any): any?
	if type(raw) ~= "table" then
		return nil
	end
	local instanceId = sanitizeString(raw.ObjectiveInstanceId, 64)
	local objectiveId = sanitizeString(raw.ObjectiveId, 48)
	local state = raw.State
	if instanceId == nil or objectiveId == nil then
		return nil
	end
	if type(state) ~= "string" or (ActiveStates[state] ~= true and TerminalStates[state] ~= true) then
		return nil
	end
	local progress = if isFiniteNumber(raw.Progress) then math.max(0, math.floor(raw.Progress)) else 0
	local target = if isFiniteNumber(raw.Target) and raw.Target > 0 then math.floor(raw.Target) else 1
	local contributors = {}
	if type(raw.Contributors) == "table" then
		for userId, entry in pairs(raw.Contributors) do
			if type(userId) == "number" and isFiniteNumber(userId) and type(entry) == "table" then
				table.insert(contributors, {
					UserId = userId,
					DisplayName = sanitizeString(entry.DisplayName, 32) or ("Crew " .. tostring(userId)),
					Total = if isFiniteNumber(entry.Total) then math.max(0, math.floor(entry.Total)) else 0,
				})
			end
		end
		table.sort(contributors, function(a, b)
			return a.UserId < b.UserId
		end)
	end
	return {
		ObjectiveInstanceId = instanceId,
		ObjectiveId = objectiveId,
		State = state,
		Category = sanitizeString(raw.Category, 24) or "Exploration",
		DisplayName = sanitizeString(raw.DisplayName, MaxTitleLength) or objectiveId,
		Description = sanitizeString(raw.Description, MaxDescriptionLength) or "",
		VisualCue = sanitizeString(raw.VisualCue, 32),
		CompletionRule = sanitizeString(raw.CompletionRule, 48),
		Primary = raw.Primary == true,
		StartedAt = if isFiniteNumber(raw.StartedAt) then raw.StartedAt else 0,
		ExpiresAt = if isFiniteNumber(raw.ExpiresAt) then raw.ExpiresAt else 0,
		AcceptedAt = if isFiniteNumber(raw.AcceptedAt) then raw.AcceptedAt else nil,
		CompletedAt = if isFiniteNumber(raw.CompletedAt) then raw.CompletedAt else nil,
		Revision = if isFiniteNumber(raw.Revision) then math.floor(raw.Revision) else 0,
		Progress = progress,
		Target = target,
		Contributors = contributors,
		RewardClaimed = raw.RewardClaimed == true,
		TerminalReason = sanitizeString(raw.TerminalReason, 64),
		Waypoint = sanitizeWaypoint(raw.Waypoint),
	}
end

function VoyageDirectorClient.new(remotes: any, shared: any?, opts: any?)
	if type(remotes) == "table" and remotes.Remotes ~= nil then
		opts = remotes
		remotes = opts.Remotes
		shared = opts.Shared or shared
	end
	local self = setmetatable({}, VoyageDirectorClient)
	self.Remotes = if type(remotes) == "table" then remotes else {}
	self.Shared = if type(shared) == "table" then shared else {}
	self.Options = if type(opts) == "table" then opts else {}
	self.POICatalog = self.Shared.POICatalog
	self.State = {
		SessionId = nil,
		Revision = -1,
		ServerTime = 0,
		PrimaryInstanceId = nil,
		ActiveCount = 0,
		MaxConcurrentOffers = 2,
		Objectives = {},
		ByInstanceId = {},
	}
	self.LastNotice = nil
	self.LastStateRequestAt = -math.huge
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

function VoyageDirectorClient:_bind()
	local remotes = self.Remotes
	if remotes.VoyageObjectiveState ~= nil and remotes.VoyageObjectiveState.OnClientEvent ~= nil then
		local ok = pcall(function()
			table.insert(self.Connections, remotes.VoyageObjectiveState.OnClientEvent:Connect(function(payload)
				self:ApplySnapshot(payload)
			end))
		end)
		if not ok then
			-- Ignore non-RemoteEvent stubs.
		end
	end
	if remotes.SeaEventNotice ~= nil and remotes.SeaEventNotice.OnClientEvent ~= nil then
		pcall(function()
			table.insert(self.Connections, remotes.SeaEventNotice.OnClientEvent:Connect(function(payload)
				self:HandleSeaEventNotice(payload)
			end))
		end)
	end
	if remotes.VoyagePhaseChanged ~= nil and remotes.VoyagePhaseChanged.OnClientEvent ~= nil then
		pcall(function()
			table.insert(self.Connections, remotes.VoyagePhaseChanged.OnClientEvent:Connect(function(payload)
				if type(payload) == "table" and type(payload.Phase) == "string" then
					self.LastPhase = payload.Phase
					if payload.Phase == "Closed" or payload.Phase == "Aborted" then
						self:Clear("VoyageEnded")
					end
				end
			end))
		end)
	end
end

function VoyageDirectorClient:ApplySnapshot(payload: any): boolean
	if type(payload) ~= "table" then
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
	local objectives = {}
	local byInstanceId = {}
	local rawObjectives = if type(payload.Objectives) == "table" then payload.Objectives else {}
	for _, raw in ipairs(rawObjectives) do
		if #objectives >= MaxObjectives then
			break
		end
		local objective = sanitizeObjective(raw)
		if objective ~= nil and byInstanceId[objective.ObjectiveInstanceId] == nil then
			table.insert(objectives, objective)
			byInstanceId[objective.ObjectiveInstanceId] = objective
		end
	end
	table.sort(objectives, function(a, b)
		if a.StartedAt ~= b.StartedAt then
			return a.StartedAt < b.StartedAt
		end
		return a.ObjectiveInstanceId < b.ObjectiveInstanceId
	end)
	local activeCount = 0
	for _, objective in ipairs(objectives) do
		if ActiveStates[objective.State] == true then
			activeCount += 1
		end
	end
	local primaryId = sanitizeString(payload.PrimaryInstanceId, 64)
	if primaryId ~= nil and byInstanceId[primaryId] == nil then
		primaryId = nil
	end
	self.State = {
		SessionId = sessionId,
		Revision = revision,
		ServerTime = if isFiniteNumber(payload.ServerTime) then payload.ServerTime else 0,
		PrimaryInstanceId = primaryId,
		ActiveCount = activeCount,
		MaxConcurrentOffers = if isFiniteNumber(payload.MaxConcurrentOffers) then math.floor(payload.MaxConcurrentOffers) else 2,
		Objectives = objectives,
		ByInstanceId = byInstanceId,
	}
	if type(self.Options.OnStateChanged) == "function" then
		pcall(self.Options.OnStateChanged, self:GetState())
	end
	self:_updatePanel()
	return true
end

function VoyageDirectorClient:Clear(reason: any?): ()
	self.State = {
		SessionId = nil,
		Revision = -1,
		ServerTime = 0,
		PrimaryInstanceId = nil,
		ActiveCount = 0,
		MaxConcurrentOffers = 2,
		Objectives = {},
		ByInstanceId = {},
	}
	self.LastNotice = {
		Kind = "ObjectiveCleared",
		Title = "Objectives cleared",
		Body = tostring(reason or "Session ended."),
		At = os.clock(),
	}
	if type(self.Options.OnStateChanged) == "function" then
		pcall(self.Options.OnStateChanged, self:GetState())
	end
	self:_updatePanel()
end

function VoyageDirectorClient:HandleSeaEventNotice(payload: any): boolean
	if type(payload) ~= "table" then
		return false
	end
	local kind = payload.Kind
	if type(kind) ~= "string" or NoticeKinds[kind] ~= true then
		return false
	end
	local notice = {
		Kind = kind,
		Title = sanitizeString(payload.Title, MaxTitleLength) or "Objective",
		Body = sanitizeString(payload.Body, MaxDescriptionLength) or "",
		ObjectiveId = sanitizeString(payload.ObjectiveId, 48),
		ObjectiveInstanceId = sanitizeString(payload.ObjectiveInstanceId, 64),
		State = sanitizeString(payload.State, 16),
		Progress = if isFiniteNumber(payload.Progress) then math.max(0, math.floor(payload.Progress)) else nil,
		Target = if isFiniteNumber(payload.Target) then math.max(1, math.floor(payload.Target)) else nil,
		ExpiresAt = if isFiniteNumber(payload.ExpiresAt) then payload.ExpiresAt else nil,
		VisualCue = sanitizeString(payload.VisualCue, 32),
		At = if Workspace ~= nil and type(Workspace.GetServerTimeNow) == "function" then Workspace:GetServerTimeNow() else os.clock(),
	}
	self.LastNotice = notice
	if type(self.Options.OnNotification) == "function" then
		pcall(self.Options.OnNotification, notice)
	end
	-- If the dedicated snapshot push is not available, ask the server for a
	-- fresh snapshot through the existing state request remote (throttled).
	if self.Remotes.VoyageObjectiveState == nil and self.Remotes.RequestGameplayState ~= nil then
		local now = os.clock()
		if now - self.LastStateRequestAt >= 2 then
			self.LastStateRequestAt = now
			pcall(function()
				self.Remotes.RequestGameplayState:FireServer()
			end)
		end
	end
	self:_updatePanel()
	return true
end

function VoyageDirectorClient:RequestSnapshot(): boolean
	if self.Remotes.VoyageObjectiveRequest ~= nil then
		local ok = pcall(function()
			self.Remotes.VoyageObjectiveRequest:FireServer({ Action = "RequestSnapshot" })
		end)
		if ok then
			return true
		end
	end
	if self.Remotes.RequestGameplayState ~= nil then
		local now = os.clock()
		if now - self.LastStateRequestAt < 0.5 then
			return false
		end
		self.LastStateRequestAt = now
		local ok = pcall(function()
			self.Remotes.RequestGameplayState:FireServer()
		end)
		return ok
	end
	return false
end

-- Sends an allowlisted accept request only when the lead wires the optional
-- VoyageObjectiveRequest remote; the server still validates everything.
function VoyageDirectorClient:RequestAccept(objectiveInstanceId: any): boolean
	if type(objectiveInstanceId) ~= "string" or #objectiveInstanceId < 1 or #objectiveInstanceId > 64 then
		return false
	end
	if self.Remotes.VoyageObjectiveRequest == nil then
		return false
	end
	local ok = pcall(function()
		self.Remotes.VoyageObjectiveRequest:FireServer({
			Action = "AcceptObjective",
			ObjectiveInstanceId = objectiveInstanceId,
		})
	end)
	return ok
end

function VoyageDirectorClient:GetState(): any
	return cloneTable(self.State)
end

function VoyageDirectorClient:GetObjective(instanceId: any): any?
	local objective = if type(instanceId) == "string" then self.State.ByInstanceId[instanceId] else nil
	return if objective ~= nil then cloneTable(objective) else nil
end

function VoyageDirectorClient:GetObjectives(): { any }
	local out = {}
	for _, objective in ipairs(self.State.Objectives) do
		table.insert(out, cloneTable(objective))
	end
	return out
end

function VoyageDirectorClient:GetActiveObjectives(): { any }
	local out = {}
	for _, objective in ipairs(self.State.Objectives) do
		if ActiveStates[objective.State] == true then
			table.insert(out, cloneTable(objective))
		end
	end
	return out
end

function VoyageDirectorClient:GetPrimaryObjective(): any?
	local primaryId = self.State.PrimaryInstanceId
	if primaryId ~= nil then
		local primary = self.State.ByInstanceId[primaryId]
		if primary ~= nil then
			return cloneTable(primary)
		end
	end
	for _, objective in ipairs(self.State.Objectives) do
		if objective.Primary == true and ActiveStates[objective.State] == true then
			return cloneTable(objective)
		end
	end
	return nil
end

function VoyageDirectorClient:GetObjectiveForWaypoint(waypointObjectiveId: any): any?
	if type(waypointObjectiveId) ~= "string" then
		return nil
	end
	for _, objective in ipairs(self.State.Objectives) do
		if objective.ObjectiveId == waypointObjectiveId and ActiveStates[objective.State] == true then
			return cloneTable(objective)
		end
	end
	return nil
end

-- Resolve the authoritative waypoint for an objective: the server-bound event
-- waypoint when present, otherwise the POICatalog manifest binding.
function VoyageDirectorClient:GetObjectiveWaypoint(objective: any): any?
	if type(objective) ~= "table" then
		return nil
	end
	if type(objective.Waypoint) == "table" and sanitizePosition(objective.Waypoint.Position) ~= nil then
		return cloneTable(objective.Waypoint)
	end
	if self.POICatalog ~= nil and type(self.POICatalog.GetObjectiveWaypoint) == "function" then
		local binding = self.POICatalog.GetObjectiveWaypoint(objective.ObjectiveId)
		if binding ~= nil then
			local plainPosition = if type(binding.Position) == "table"
				then sanitizePosition(binding.Position)
				elseif binding.Position ~= nil and typeof ~= nil and typeof(binding.Position) == "Vector3"
					then { X = binding.Position.X, Y = binding.Position.Y, Z = binding.Position.Z }
					else nil
			if plainPosition ~= nil then
				return {
					POIId = binding.POIId,
					WaypointKey = binding.WaypointKey,
					Position = plainPosition,
					Radius = binding.Radius,
				}
			end
		end
	end
	return nil
end

-- Serializable HUD model (max three rows): current objective, waypoint, and
-- latest notification. No UI assumptions; Overlay or the optional panel renders.
function VoyageDirectorClient:GetHudModel(): any
	local rows = {}
	local primary = self:GetPrimaryObjective()
	local active = self:GetActiveObjectives()
	local current = primary or active[1]
	if current ~= nil then
		local prefix = if current.State == "Offered" then "OFFERED" else "OBJECTIVE"
		table.insert(rows, {
			Kind = "Objective",
			ObjectiveInstanceId = current.ObjectiveInstanceId,
			ObjectiveId = current.ObjectiveId,
			Title = current.DisplayName,
			Text = string.format("%s: %s (%d/%d)", prefix, current.DisplayName, current.Progress, current.Target),
			Progress = current.Progress,
			Target = current.Target,
			State = current.State,
			ExpiresAt = current.ExpiresAt,
		})
		local waypoint = self:GetObjectiveWaypoint(current)
		if waypoint ~= nil then
			table.insert(rows, {
				Kind = "Waypoint",
				ObjectiveInstanceId = current.ObjectiveInstanceId,
				POIId = waypoint.POIId,
				WaypointKey = waypoint.WaypointKey,
				Position = waypoint.Position,
				Radius = waypoint.Radius,
				Text = if waypoint.POIId ~= nil then "Chart: " .. tostring(waypoint.POIId) else "Chart waypoint active",
			})
		end
	end
	if self.LastNotice ~= nil and #rows < 3 then
		table.insert(rows, {
			Kind = "Notice",
			NoticeKind = self.LastNotice.Kind,
			Title = self.LastNotice.Title,
			Text = self.LastNotice.Body ~= "" and self.LastNotice.Body or self.LastNotice.Title,
			At = self.LastNotice.At,
		})
	end
	return {
		SessionId = self.State.SessionId,
		Revision = self.State.Revision,
		ActiveCount = self.State.ActiveCount,
		Rows = rows,
		Visible = #rows > 0,
	}
end

function VoyageDirectorClient:CreatePanel(gui: any, coordinator: any?): any?
	if gui == nil or type(gui.FindFirstChild) ~= "function" and type(gui) ~= "table" and (typeof == nil or typeof(gui) ~= "Instance") then
		return nil
	end
	if self.Panel ~= nil and self.Panel.Parent ~= nil then
		return self.Panel
	end
	local okCreate, panel = pcall(function()
		local frame = Instance.new("Frame")
		frame.Name = "VoyageDirectorHud"
		frame.AnchorPoint = Vector2.new(0.5, 0)
		frame.Position = UDim2.new(0.5, 0, 0, 16)
		frame.Size = UDim2.new(0, 340, 0, 0)
		frame.AutomaticSize = Enum.AutomaticSize.Y
		frame.BackgroundColor3 = Color3.fromRGB(36, 27, 24)
		frame.BackgroundTransparency = 0.12
		frame.BorderSizePixel = 0
		frame.Visible = false
		frame.Parent = gui
		local corner = Instance.new("UICorner")
		corner.CornerRadius = UDim.new(0, 8)
		corner.Parent = frame
		local layout = Instance.new("UIListLayout")
		layout.Padding = UDim.new(0, 2)
		layout.Parent = frame
		local rows = {}
		for index = 1, 3 do
			local label = Instance.new("TextLabel")
			label.Name = "Row" .. tostring(index)
			label.BackgroundTransparency = 1
			label.Size = UDim2.new(1, -16, 0, 20)
			label.Font = Enum.Font.Garamond
			label.TextSize = 13
			label.TextColor3 = Color3.fromRGB(214, 179, 108)
			label.TextXAlignment = Enum.TextXAlignment.Left
			label.Text = ""
			label.Parent = frame
			rows[index] = label
		end
		return { Frame = frame, Rows = rows }
	end)
	if not okCreate or panel == nil then
		return nil
	end
	self.Panel = panel.Frame
	self.PanelRows = panel.Rows
	self.Coordinator = coordinator
	self:_updatePanel()
	return self.Panel
end

function VoyageDirectorClient:_updatePanel(): ()
	if self.Panel == nil or self.Panel.Parent == nil then
		return
	end
	local model = self:GetHudModel()
	self.Panel.Visible = model.Visible
	for index, label in ipairs(self.PanelRows) do
		local row = model.Rows[index]
		label.Text = if row ~= nil then tostring(row.Text or "") else ""
		label.Visible = row ~= nil
	end
	if self.Coordinator ~= nil and type(self.Coordinator.set) == "function" then
		pcall(self.Coordinator.set, self.Coordinator, "ObjectiveBoard", model.Visible)
	end
end

function VoyageDirectorClient:Update(): ()
	self:_updatePanel()
end

function VoyageDirectorClient:Destroy(): ()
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
end

return VoyageDirectorClient
