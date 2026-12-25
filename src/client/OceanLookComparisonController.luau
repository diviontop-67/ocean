--!nonstrict
--[[
OceanLookComparisonController - development/QA-only Studio comparison lab for
the three Revision 4 ocean looks (NorthAtlanticV6, AbyssalGlass,
WindCombedSteel) and the existing weather stages.

Local-only: creates NO RemoteEvents and never mutates server/gameplay state.
- Production players never see the panel unless Workspace.EnableOceanLookLab
  is explicitly set true.
- Studio sessions show it by default (Workspace.EnableOceanLookLab=false hides).
- Look selection calls renderer:setLook(id); stage selection calls the existing
  StormWeatherDirector:SetStormStage (no second weather state machine).
- Capture Comparison records deterministic metadata (JSON) into
  Workspace/PoolDebug attributes and the output log. The actual screenshot is
  saved by the tester; profiles, templates, maps and sampler outputs are not
  fabricated.
]]

local Lighting = game:GetService("Lighting")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")

local OceanLookComparisonController = {}
OceanLookComparisonController.__index = OceanLookComparisonController

OceanLookComparisonController.Looks = table.freeze({
	{ Id = "NorthAtlanticV6", Label = "North Atlantic V6" },
	{ Id = "AbyssalGlass", Label = "Abyssal Glass" },
	{ Id = "WindCombedSteel", Label = "Wind-Combed Steel" },
	{ Id = "Caustic", Label = "Caustic" },
})

OceanLookComparisonController.Stages = table.freeze({
	{ Id = "Lull", Label = "Lull" },
	{ Id = "StormBuilding", Label = "Storm Building" },
	{ Id = "FullStorm", Label = "Full Storm" },
	{ Id = "Squall", Label = "Squall" },
	{ Id = "EyeRelief", Label = "Eye Relief" },
})

local PAL = {
	Parchment = Color3.fromRGB(216, 200, 164),
	ParchmentDim = Color3.fromRGB(180, 162, 130),
	Ink = Color3.fromRGB(38, 31, 24),
	DarkWood = Color3.fromRGB(32, 25, 22),
	Wood = Color3.fromRGB(66, 47, 37),
	Brass = Color3.fromRGB(201, 158, 82),
	Gold = Color3.fromRGB(222, 187, 112),
	Red = Color3.fromRGB(202, 82, 68),
	Green = Color3.fromRGB(128, 168, 118),
	DimText = Color3.fromRGB(168, 150, 122),
}

local function finiteNumber(value, fallback)
	if type(value) ~= "number" or value ~= value or value == math.huge or value == -math.huge then
		return fallback
	end
	return value
end

local function vectorToTable(v)
	if typeof(v) == "Vector3" then
		return { X = v.X, Y = v.Y, Z = v.Z }
	end
	return { X = 0, Y = 0, Z = 0 }
end

local function cframeToTable(cf)
	if typeof(cf) ~= "CFrame" then
		return nil
	end
	local p = cf.Position
	local lv = cf.LookVector
	local uv = cf.UpVector
	return {
		Position = vectorToTable(p),
		LookVector = vectorToTable(lv),
		UpVector = vectorToTable(uv),
	}
end

local function isoTime()
	local ok, value = pcall(function()
		return DateTime.now():FormatISO8601()
	end)
	if ok and type(value) == "string" and value ~= "" then
		return value
	end
	local okOs, fallback = pcall(function()
		return os.date("!%Y-%m-%dT%H:%M:%SZ")
	end)
	if okOs and type(fallback) == "string" then
		return fallback
	end
	return ""
end

local function readQualityTier()
	local override = Workspace:GetAttribute("StormQualityTier")
	if override == "low" or override == "medium" or override == "high" then
		return override
	end
	local touchOnly = UserInputService.TouchEnabled and not UserInputService.KeyboardEnabled
	return if touchOnly then "medium" else "high"
end

local function makeButton(parent, name, text, pos, size, accent)
	local b = Instance.new("TextButton")
	b.Name = name
	b.AutoButtonColor = true
	b.BackgroundColor3 = if accent then PAL.Brass else PAL.Wood
	b.BorderSizePixel = 0
	b.TextColor3 = if accent then PAL.Ink else PAL.Parchment
	b.Font = Enum.Font.GothamBold
	b.TextSize = 12
	b.Text = text
	b.Position = pos
	b.Size = size
	b.Parent = parent
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0, 6)
	corner.Parent = b
	local stroke = Instance.new("UIStroke")
	stroke.Color = PAL.Brass
	stroke.Thickness = 1
	stroke.Transparency = if accent then 0.35 else 0.6
	stroke.Parent = b
	return b
end

local function isPanelAllowed(opts)
	if type(opts) == "table" and opts.forceEnabled == true then
		return true
	end
	local attr = Workspace:GetAttribute("EnableOceanLookLab")
	if attr == true then
		return true
	end
	if attr == false then
		return false
	end
	return RunService:IsStudio() == true
end

function OceanLookComparisonController.new(deps)
	local self = setmetatable({}, OceanLookComparisonController)
	self.Deps = if type(deps) == "table" then deps else {}
	self.Renderer = self.Deps.renderer
	self.PlayerGui = self.Deps.playerGui
	self.GetWeatherDirector = self.Deps.getWeatherDirector
	self.Started = false
	self.Destroyed = false
	self.Gui = nil
	self.LookButtons = {}
	self.StageButtons = {}
	self.ActiveLookLabel = nil
	self.WarningLabel = nil
	self.StageLabel = nil
	self.StatusLabel = nil
	self.Connections = {}
	self.Accum = 0
	self.CurrentStage = tostring(Workspace:GetAttribute("StormWeatherStage") or "FullStorm")
	self.InitialStage = self.CurrentStage
	self.LastRecord = nil
	return self
end

function OceanLookComparisonController:_resolveWeatherDirector()
	local getter = self.GetWeatherDirector
	if type(getter) == "function" then
		local ok, director = pcall(getter)
		if ok and type(director) == "table" then
			return director
		end
	end
	return nil
end

function OceanLookComparisonController:_buildUi()
	if self.Gui ~= nil and self.Gui.Parent ~= nil then
		return
	end
	local playerGui = self.PlayerGui
	if playerGui == nil then
		local player = Players.LocalPlayer
		if player == nil then
			return
		end
		playerGui = player:WaitForChild("PlayerGui", 10)
		self.PlayerGui = playerGui
	end
	if playerGui == nil then
		return
	end

	local gui = Instance.new("ScreenGui")
	gui.Name = "OceanLookLabGui"
	gui.DisplayOrder = 120
	gui.ResetOnSpawn = false
	gui.IgnoreGuiInset = true
	gui.Enabled = isPanelAllowed(self.Deps)
	gui.Parent = playerGui
	self.Gui = gui

	local lookCount = #OceanLookComparisonController.Looks
	local stageLabelY = 48 + lookCount * 31 + 6
	local stageButtonY = stageLabelY + 19
	local actionY = stageButtonY + 66
	local frame = Instance.new("Frame")
	frame.Name = "Panel"
	frame.BackgroundColor3 = PAL.DarkWood
	frame.BackgroundTransparency = 0.08
	frame.BorderSizePixel = 0
	frame.Position = UDim2.new(0, 12, 0, 150)
	frame.Size = UDim2.new(0, 308, 0, 271 + lookCount * 31)
	frame.Parent = gui
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0, 10)
	corner.Parent = frame
	local stroke = Instance.new("UIStroke")
	stroke.Color = PAL.Brass
	stroke.Thickness = 1.5
	stroke.Transparency = 0.25
	stroke.Parent = frame

	local title = Instance.new("TextLabel")
	title.Name = "Title"
	title.BackgroundTransparency = 1
	title.Position = UDim2.new(0, 12, 0, 7)
	title.Size = UDim2.new(1, -24, 0, 20)
	title.Font = Enum.Font.GothamBold
	title.TextSize = 13
	title.TextXAlignment = Enum.TextXAlignment.Left
	title.TextColor3 = PAL.Gold
	title.Text = "OCEAN LOOK LAB  ·  DEV"
	title.Parent = frame

	self.ActiveLookLabel = Instance.new("TextLabel")
	self.ActiveLookLabel.Name = "ActiveLook"
	self.ActiveLookLabel.BackgroundTransparency = 1
	self.ActiveLookLabel.Position = UDim2.new(0, 12, 0, 28)
	self.ActiveLookLabel.Size = UDim2.new(1, -24, 0, 16)
	self.ActiveLookLabel.Font = Enum.Font.Gotham
	self.ActiveLookLabel.TextSize = 11
	self.ActiveLookLabel.TextXAlignment = Enum.TextXAlignment.Left
	self.ActiveLookLabel.TextColor3 = PAL.Parchment
	self.ActiveLookLabel.Text = "Look: NorthAtlanticV6"
	self.ActiveLookLabel.Parent = frame

	local lookY = 48
	for i, look in ipairs(OceanLookComparisonController.Looks) do
		local btn = makeButton(
			frame,
			"Look_" .. look.Id,
			look.Label,
			UDim2.new(0, 12, 0, lookY + (i - 1) * 31),
			UDim2.new(1, -24, 0, 27),
			look.Id == "NorthAtlanticV6"
		)
		btn:SetAttribute("LookId", look.Id)
		btn.Activated:Connect(function()
			self:selectLook(look.Id)
		end)
		self.LookButtons[look.Id] = btn
	end

	self.StageLabel = Instance.new("TextLabel")
	self.StageLabel.Name = "StageLabel"
	self.StageLabel.BackgroundTransparency = 1
	self.StageLabel.Position = UDim2.new(0, 12, 0, stageLabelY)
	self.StageLabel.Size = UDim2.new(1, -24, 0, 15)
	self.StageLabel.Font = Enum.Font.GothamBold
	self.StageLabel.TextSize = 10
	self.StageLabel.TextXAlignment = Enum.TextXAlignment.Left
	self.StageLabel.TextColor3 = PAL.DimText
	self.StageLabel.Text = "STAGE  ·  " .. string.upper(self.CurrentStage)
	self.StageLabel.Parent = frame

	local stageOrder = { "Lull", "FullStorm", "Squall", "EyeRelief" }
	for i, stageId in ipairs(stageOrder) do
		local label = stageId
		for _, s in ipairs(OceanLookComparisonController.Stages) do
			if s.Id == stageId then
				label = s.Label
				break
			end
		end
		local col = (i - 1) % 2
		local row = math.floor((i - 1) / 2)
		local btn = makeButton(
			frame,
			"Stage_" .. stageId,
			label,
			UDim2.new(0, 12 + col * 144, 0, stageButtonY + row * 30),
			UDim2.new(0, 140, 0, 26),
			false
		)
		btn:SetAttribute("StageId", stageId)
		btn.Activated:Connect(function()
			self:setStage(stageId)
		end)
		self.StageButtons[stageId] = btn
	end

	local capture = makeButton(frame, "CaptureComparison", "CAPTURE COMPARISON", UDim2.new(0, 12, 0, actionY), UDim2.new(0, 170, 0, 28), true)
	capture.Activated:Connect(function()
		self:captureComparison()
	end)
	local reset = makeButton(frame, "ResetLab", "RESET V6", UDim2.new(1, -118, 0, actionY), UDim2.new(0, 106, 0, 28), false)
	reset.Activated:Connect(function()
		self:reset()
	end)

	self.StatusLabel = Instance.new("TextLabel")
	self.StatusLabel.Name = "Status"
	self.StatusLabel.BackgroundTransparency = 1
	self.StatusLabel.Position = UDim2.new(0, 12, 0, actionY + 32)
	self.StatusLabel.Size = UDim2.new(1, -24, 0, 14)
	self.StatusLabel.Font = Enum.Font.Gotham
	self.StatusLabel.TextSize = 10
	self.StatusLabel.TextXAlignment = Enum.TextXAlignment.Left
	self.StatusLabel.TextColor3 = PAL.DimText
	self.StatusLabel.Text = "Ready"
	self.StatusLabel.Parent = frame

	self.WarningLabel = Instance.new("TextLabel")
	self.WarningLabel.Name = "Warning"
	self.WarningLabel.BackgroundTransparency = 1
	self.WarningLabel.Position = UDim2.new(0, 12, 0, actionY + 48)
	self.WarningLabel.Size = UDim2.new(1, -24, 0, 16)
	self.WarningLabel.Font = Enum.Font.GothamBold
	self.WarningLabel.TextSize = 10
	self.WarningLabel.TextXAlignment = Enum.TextXAlignment.Left
	self.WarningLabel.TextColor3 = PAL.Red
	self.WarningLabel.Text = ""
	self.WarningLabel.Parent = frame

	self:_refreshLabels()
end

function OceanLookComparisonController:_refreshLabels()
	local renderer = self.Renderer
	local active = "NorthAtlanticV6"
	if renderer ~= nil then
		active = tostring(renderer.ActiveLookId or renderer.LookId or Workspace:GetAttribute("OceanLookActive") or "NorthAtlanticV6")
	end
	if self.ActiveLookLabel ~= nil then
		local applied = renderer ~= nil and tostring(renderer._lookTemplateApplied or "") or ""
		local requested = renderer ~= nil and tostring(renderer._lookTemplateRequested or active) or active
		local suffix = if applied ~= "" and applied ~= requested then "  (fallback: " .. applied .. ")" else ""
		self.ActiveLookLabel.Text = string.format("Look: %s  ·  stage: %s%s", active, self.CurrentStage, suffix)
	end
	if self.StageLabel ~= nil then
		self.StageLabel.Text = "STAGE  ·  " .. string.upper(self.CurrentStage)
	end
	for lookId, btn in pairs(self.LookButtons) do
		btn.BackgroundColor3 = if lookId == active then PAL.Brass else PAL.Wood
		btn.TextColor3 = if lookId == active then PAL.Ink else PAL.Parchment
	end
	for stageId, btn in pairs(self.StageButtons) do
		btn.BackgroundColor3 = if stageId == self.CurrentStage then PAL.Brass else PAL.Wood
		btn.TextColor3 = if stageId == self.CurrentStage then PAL.Ink else PAL.Parchment
	end
	if self.WarningLabel ~= nil then
		local missing = renderer ~= nil and renderer._lookTemplateMissing == true
		local fallback = renderer ~= nil and renderer._lookTemplateFallback == true
		local text = ""
		if missing then
			text = "PBR template missing — V6 appearance fallback active"
		elseif fallback then
			text = "PBR template missing for selected look — V6 fallback active"
		end
		self.WarningLabel.Text = text
	end
end

function OceanLookComparisonController:_setStatus(text)
	if self.StatusLabel ~= nil then
		self.StatusLabel.Text = tostring(text or "")
	end
end

function OceanLookComparisonController:selectLook(lookId)
	local renderer = self.Renderer
	if renderer == nil or type(renderer.setLook) ~= "function" then
		self:_setStatus("renderer unavailable")
		return false, "renderer unavailable"
	end
	local ok, reason = renderer:setLook(lookId)
	if ok then
		self:_setStatus("Look switched: " .. tostring(lookId))
	else
		self:_setStatus("Look rejected: " .. tostring(reason))
	end
	self:_refreshLabels()
	return ok, reason
end

function OceanLookComparisonController:setStage(stageId)
	if type(stageId) ~= "string" or stageId == "" then
		return false, "invalid stage"
	end
	local director = self:_resolveWeatherDirector()
	if director == nil or type(director.SetStormStage) ~= "function" then
		self:_setStatus("weather director unavailable")
		return false, "weather director unavailable"
	end
	local ok, accepted = pcall(function()
		return director:SetStormStage(stageId, 3)
	end)
	if ok and accepted ~= false then
		self.CurrentStage = stageId
		self:_setStatus("Stage requested: " .. stageId)
		self:_refreshLabels()
		return true
	end
	self:_setStatus("Stage request failed: " .. stageId)
	return false
end

function OceanLookComparisonController:buildCaptureRecord()
	local renderer = self.Renderer
	local cam = Workspace.CurrentCamera
	local stats = nil
	if renderer ~= nil and type(renderer.getStats) == "function" then
		local ok, value = pcall(function()
			return renderer:getStats()
		end)
		if ok and type(value) == "table" then
			stats = value
		end
	end
	local viewport = if cam ~= nil and cam.ViewportSize ~= nil then cam.ViewportSize else Vector2.zero
	local lighting = Lighting
	local template = nil
	if renderer ~= nil then
		template = renderer._lookTemplateApplied or renderer._lookTemplateRequested
	end
	local record = {
		Schema = "tempest_tide.ocean_look_comparison.v1",
		TimestampUtc = isoTime(),
		ServerTime = Workspace:GetServerTimeNow(),
		LookId = if renderer ~= nil then tostring(renderer.ActiveLookId or renderer.LookId or "NorthAtlanticV6") else "NorthAtlanticV6",
		Stage = tostring(Workspace:GetAttribute("StormWeatherStage") or self.CurrentStage or "FullStorm"),
		SeaState = tostring(Workspace:GetAttribute("StormWeatherSeaState") or ""),
		WaveStateVersion = finiteNumber(Workspace:GetAttribute("StormWeatherStateVersion"), 0),
		LightingPreset = tostring(Workspace:GetAttribute("StormPreset") or "storm"),
		WavePreset = if renderer ~= nil and type(renderer.getPreset) == "function" then tostring(renderer:getPreset()) else "stormy",
		Lighting = {
			ClockTime = finiteNumber(lighting.ClockTime, 0),
			Brightness = finiteNumber(lighting.Brightness, 0),
			ExposureCompensation = finiteNumber(lighting.ExposureCompensation, 0),
			EnvironmentSpecularScale = finiteNumber(lighting.EnvironmentSpecularScale, 0),
			EnvironmentDiffuseScale = finiteNumber(lighting.EnvironmentDiffuseScale, 0),
			GlobalShadows = lighting.GlobalShadows == true,
		},
		GlobalWind = vectorToTable(Workspace.GlobalWind),
		CameraCFrame = cframeToTable(cam ~= nil and cam.CFrame or nil),
		ViewportSize = { X = viewport.X, Y = viewport.Y },
		QualityTier = readQualityTier(),
		OceanFaceCount = if stats ~= nil then finiteNumber(stats.oceanFaceCount, 0) else 0,
		GridCells = if stats ~= nil then finiteNumber(stats.gridCells, 0) else 0,
		TemplateRequested = if renderer ~= nil then renderer._lookTemplateRequested else nil,
		TemplateApplied = template,
		TemplateMissing = renderer ~= nil and renderer._lookTemplateMissing == true or false,
		TemplateFallback = renderer ~= nil and renderer._lookTemplateFallback == true or false,
		TemplateMaps = renderer ~= nil and renderer._lookTemplateMaps or nil,
		SamplerOk = if renderer ~= nil then Workspace:GetAttribute("SamplerOk") else nil,
		PoolDebug = {
			ActiveStageProfile = Workspace:GetAttribute("ActiveStageProfile"),
			OceanLookActive = Workspace:GetAttribute("OceanLookActive"),
		},
	}
	return record
end

function OceanLookComparisonController:captureComparison()
	local record = self:buildCaptureRecord()
	self.LastRecord = record
	local json = ""
	local ok, encoded = pcall(function()
		return game:GetService("HttpService"):JSONEncode(record)
	end)
	if ok and type(encoded) == "string" then
		json = encoded
	end
	pcall(function()
		Workspace:SetAttribute("OceanComparisonRecord", json)
	end)
	local poolDebug = Workspace:FindFirstChild("PoolDebug")
	if poolDebug ~= nil then
		pcall(function()
			poolDebug:SetAttribute("OceanComparisonRecord", json)
			poolDebug:SetAttribute("OceanComparisonLook", record.LookId)
			poolDebug:SetAttribute("OceanComparisonStage", record.Stage)
			poolDebug:SetAttribute("OceanComparisonTime", record.ServerTime)
		end)
	end
	if json ~= "" then
		print("[OceanLookLab] " .. json)
	end
	self:_setStatus("Capture recorded (save screenshot separately)")
	return record
end

function OceanLookComparisonController:reset()
	self:selectLook("NorthAtlanticV6")
	if self.InitialStage ~= nil and self.InitialStage ~= "" then
		self:setStage(self.InitialStage)
	end
	self:_setStatus("Reset to NorthAtlanticV6 / " .. tostring(self.InitialStage))
end

function OceanLookComparisonController:start()
	if self.Started or self.Destroyed then
		return self
	end
	self.Started = true
	self:_buildUi()
	if self.Gui ~= nil then
		self.Gui.Enabled = isPanelAllowed(self.Deps)
	end
	table.insert(self.Connections, RunService.Heartbeat:Connect(function(dt)
		self.Accum += math.clamp(dt, 0, 0.25)
		if self.Accum < 0.4 then
			return
		end
		self.Accum = 0
		local stageAttr = Workspace:GetAttribute("StormWeatherStage")
		if type(stageAttr) == "string" and stageAttr ~= "" then
			self.CurrentStage = stageAttr
		end
		if self.Gui ~= nil then
			self.Gui.Enabled = isPanelAllowed(self.Deps)
		end
		self:_refreshLabels()
	end))
	self:_refreshLabels()
	return self
end

function OceanLookComparisonController:stop()
	for _, connection in ipairs(self.Connections) do
		pcall(function()
			connection:Disconnect()
		end)
	end
	table.clear(self.Connections)
	if self.Gui ~= nil then
		pcall(function()
			self.Gui:Destroy()
		end)
		self.Gui = nil
	end
	self.Started = false
end

function OceanLookComparisonController:destroy()
	if self.Destroyed then
		return
	end
	self:stop()
	self.Destroyed = true
end

OceanLookComparisonController.Destroy = OceanLookComparisonController.destroy

return OceanLookComparisonController
